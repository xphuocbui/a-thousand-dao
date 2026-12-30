//! Barter tier-1, black-market shadow lots, fencing, and collector payout helpers.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::DataVal;
use sim_state::{Holder, MoneyCause};
use sim_world::economy::market_eval::{
    cargo_capacity, cargo_weight, is_item_unique, is_non_fungible, item_weight_unit, v_appraised,
};

use crate::actions::{
    ActionCtx, ack, can_alloc_table_ids, err, parse_item_id, parse_person_id, parse_place_id,
};

use super::MAX_SAFE_INT_F64;

#[path = "world_misc_auction_helpers.rs"]
mod helpers;
pub(super) use helpers::{SimpleItemSpec, grant_simple_item, resolve_local_market_key};
use helpers::{
    apply_scandal_roll, black_market_hub_params, build_shadow_named_item, is_at_black_market,
    pay_from_local_market_pool,
};

fn tier1_unit_price(
    ctx: &ActionCtx<'_>,
    npc_id: PersonId,
    n_att: i64,
    item_snap: &sim_data::ItemRecord,
    is_buy: bool,
) -> Option<f64> {
    let tpl = crate::actions::item_template_id(item_snap);
    if tpl == "linh_thach_khoang" {
        return Some(if is_buy { 9.0 } else { 7.0 });
    }
    let appraised = v_appraised(item_snap);
    if appraised <= 0 {
        return None;
    }
    let is_raw = matches!(
        item_snap.kind.as_deref(),
        Some("material" | "ore" | "herb" | "beast_material")
    );
    if is_raw {
        let raw_mult = if is_buy { 1.10 } else { 0.90 };
        return Some(((appraised as f64) * raw_mult).round().max(1.0));
    }
    let ask_mult = ctx
        .game_data
        .and_then(|gd| gd.economy.sections.get("appraisal"))
        .and_then(|a| a.get("ask_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(1.25);
    let eff_markup = (ask_mult - (n_att.clamp(-20, 100) as f64) * 0.002).clamp(1.05, 1.50);
    let base_buy = ((appraised as f64) * eff_markup)
        .ceil()
        .max(appraised as f64);
    let base_sell = ((appraised as f64) * (2.0 - eff_markup).clamp(0.55, 0.95))
        .floor()
        .max(1.0);
    let haggled =
        ctx.db.people.get(npc_id).is_some_and(|n| {
            sim_story::interaction::is_npc_haggled_this_season(n, ctx.abs_season())
        });
    if haggled {
        let q = sim_story::interaction::haggle_quote(&sim_story::interaction::HaggleQuoteReq {
            base_buy: base_buy.round().max(1.0) as i64,
            base_sell: base_sell.round().max(1.0) as i64,
            haggled: true,
            exempt: false,
            item_kind: item_snap.kind.as_deref().unwrap_or("material"),
            item_rarity: item_snap.rarity.unwrap_or(1),
            median_rarity: 2.0,
            attitude: n_att,
        });
        Some(q.map_or(if is_buy { base_buy } else { base_sell }, |r| {
            (if is_buy { r.buy } else { r.sell } as f64).max(1.0)
        }))
    } else {
        Some(if is_buy { base_buy } else { base_sell })
    }
}

pub(super) fn op_barter_tier1(
    pid: PersonId,
    npc_raw: &str,
    item_raw: Option<&str>,
    qty_opt: Option<f64>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(npc_id) = parse_person_id(npc_raw) else {
        return err("invalid_npc", "invalid_npc");
    };
    if npc_id == pid {
        return err("invalid_npc", "Cannot barter with yourself.");
    }
    let p_loc = ctx.db.people.get(pid).and_then(|p| p.location_id.clone());
    let Some((n_loc, n_name, n_alive, n_beast, n_att)) = ctx.db.people.get(npc_id).map(|p| {
        let att = p.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0);
        (
            p.location_id.clone(),
            p.name.clone(),
            p.alive,
            p.is_beast,
            att,
        )
    }) else {
        return err("invalid_npc", "invalid_npc");
    };
    if !n_alive || n_beast {
        return err("invalid_npc", "Cannot barter with a dead person or beast.");
    }
    if p_loc != n_loc {
        return err("not_colocated", format!("{n_name} is not here."));
    }
    if n_att < -20 {
        return err(
            "hostile_npc",
            format!("{n_name} refuses to barter with you."),
        );
    }
    let npc_protected = ctx
        .db
        .people
        .get(npc_id)
        .map(|p| sim_world::economy::outbound::protected_item_ids_in_db(ctx.db, p))
        .unwrap_or_default();
    let npc_str = npc_id.to_string();
    let req_iid = item_raw.and_then(parse_item_id);
    if item_raw.is_some() && req_iid.is_none() {
        return err("no_barter_stock", "Requested tier-1 item not found.");
    }
    let mut saw_tier2_only = false;
    let is_eligible_tier1 = |it: &sim_data::ItemRecord, saw_t2: &mut bool| -> bool {
        let basic_ok = it.bound != Some(true)
            && it.reserved != Some(true)
            && it.consigned != Some(true)
            && it.lost != Some(true)
            && it.qty.unwrap_or(1.0) > 0.0
            && it
                .plot
                .as_ref()
                .and_then(Value::as_f64)
                .is_none_or(|pl| pl < 0.0)
            && it.extras.get("destroyed_year").is_none_or(Value::is_null)
            && !npc_protected.contains(&it.id);
        if !basic_ok {
            return false;
        }
        if is_non_fungible(it)
            || is_item_unique(it)
            || it.named.as_deref().is_some_and(|s| !s.is_empty())
            || it.tier.unwrap_or(0) > 1
        {
            *saw_t2 = true;
            return false;
        }
        true
    };
    let Some(iid) = (if let Some(target_iid) = req_iid {
        ctx.db
            .items
            .get(target_iid)
            .filter(|it| {
                it.owner_id.as_deref() == Some(npc_str.as_str())
                    && is_eligible_tier1(it, &mut saw_tier2_only)
            })
            .map(|_| target_iid)
    } else {
        ctx.db.items_by_owner(&npc_str).iter().copied().find(|&id| {
            ctx.db
                .items
                .get(id)
                .is_some_and(|it| is_eligible_tier1(it, &mut saw_tier2_only))
        })
    }) else {
        return if saw_tier2_only {
            err(
                "not_tier1",
                format!(
                    "{n_name} only carries Tier-2/unique treasures; use Tier-2 barter instead."
                ),
            )
        } else {
            err(
                "no_barter_stock",
                format!("{n_name} has no tier-1 item to barter."),
            )
        };
    };
    let Some(item_snap) = ctx.db.items.get(iid).cloned() else {
        return err("no_barter_stock", "Barter item unavailable.");
    };
    let avail = item_snap.qty.unwrap_or(1.0).max(1.0);
    let qty = match qty_opt {
        Some(q) if !q.is_finite() || q < 1.0 || q > MAX_SAFE_INT_F64 => {
            return err(
                "invalid_qty",
                "Barter quantity must be a finite positive integer.",
            );
        }
        Some(q) => q.floor().clamp(1.0, avail),
        None => 1.0,
    };
    let unit_wt = item_weight_unit(&item_snap);
    let add_wt = unit_wt.saturating_mul(qty.round() as i64);
    let cur_wt = cargo_weight(ctx.db, pid);
    let cap_wt = cargo_capacity(ctx.db, pid);
    if cap_wt > 0 && cur_wt + add_wt > cap_wt {
        return err(
            "cargo_full",
            format!("Not enough cargo space ({cur_wt}/{cap_wt})."),
        );
    }
    let Some(unit_price) = tier1_unit_price(ctx, npc_id, n_att, &item_snap, true) else {
        return err("worthless_item", "Item cannot be appraised for barter.");
    };
    let total = (qty * unit_price).round().max(1.0);
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) < total {
        return err("insufficient_stones", "insufficient stones for barter");
    }
    if qty + 1e-6 >= avail {
        if let Err(e) = ctx.db.ledger.transfer(
            &payer,
            &Holder::Npc(npc_id),
            total,
            &MoneyCause::Moved("barter_tier1".to_owned()),
        ) {
            return err("ledger_error", e.to_string());
        }
        sim_world::economy::outbound::release_outbound_refs(ctx.db, npc_id, iid);
        let _ = ctx.db.set_item_owner(iid, Some(pid.to_string()));
    } else if let Some(mut snap) = ctx.db.items.get(iid).cloned() {
        let Some(new_id) = ItemId::from_u32(ctx.db.alloc_id("items")) else {
            return err("alloc_failed", "item ID allocation failed");
        };
        if let Err(e) = ctx.db.ledger.transfer(
            &payer,
            &Holder::Npc(npc_id),
            total,
            &MoneyCause::Moved("barter_tier1".to_owned()),
        ) {
            return err("ledger_error", e.to_string());
        }
        if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(avail - qty);
        }
        snap.id = new_id.to_string();
        snap.owner_id = Some(pid.to_string());
        snap.qty = Some(qty);
        ctx.db.upsert_item(new_id, snap);
    }
    ack(
        "barter_tier1",
        format!("bartered {qty:.0} tier-1 item(s) with {n_name} for {total:.0} LT"),
    )
}

pub(super) fn op_barter_tier1_sell(
    pid: PersonId,
    npc_raw: &str,
    item_raw: Option<&str>,
    qty_opt: Option<f64>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(npc_id) = parse_person_id(npc_raw) else {
        return err("invalid_npc", "invalid_npc");
    };
    if npc_id == pid {
        return err("invalid_npc", "Cannot barter with yourself.");
    }
    let p_loc = ctx.db.people.get(pid).and_then(|p| p.location_id.clone());
    let Some((n_loc, n_name, n_alive, n_beast, n_att)) = ctx.db.people.get(npc_id).map(|p| {
        let att = p.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0);
        (
            p.location_id.clone(),
            p.name.clone(),
            p.alive,
            p.is_beast,
            att,
        )
    }) else {
        return err("invalid_npc", "invalid_npc");
    };
    if !n_alive || n_beast {
        return err("invalid_npc", "Cannot barter with a dead person or beast.");
    }
    if p_loc != n_loc {
        return err("not_colocated", format!("{n_name} is not here."));
    }
    if n_att < -20 {
        return err(
            "hostile_npc",
            format!("{n_name} refuses to barter with you."),
        );
    }
    let Some(iid) = item_raw.and_then(parse_item_id) else {
        return err("not_owned", "Specify a valid Tier-1 item to sell.");
    };
    let loc_s = p_loc.unwrap_or_default();
    if let Err(reason) = sim_world::economy::validate_outbound_item(ctx.db, pid, &loc_s, iid, true)
    {
        return err(&reason, reason.clone());
    }
    let Some(item_snap) = ctx.db.items.get(iid).cloned() else {
        return err("not_owned", "Item not found.");
    };
    if is_non_fungible(&item_snap)
        || is_item_unique(&item_snap)
        || item_snap.named.as_deref().is_some_and(|s| !s.is_empty())
        || item_snap.tier.unwrap_or(0) > 1
    {
        return err(
            "not_tier1",
            "Only fungible Tier-1 goods can be sold via Tier-1 barter.",
        );
    }
    let avail = item_snap.qty.unwrap_or(1.0).max(1.0);
    let qty = match qty_opt {
        Some(q) if !q.is_finite() || q < 1.0 || q > MAX_SAFE_INT_F64 => {
            return err("invalid_qty", "Quantity must be a finite positive integer.");
        }
        Some(q) => q.floor().clamp(1.0, avail),
        None => 1.0,
    };
    let Some(unit_price) = tier1_unit_price(ctx, npc_id, n_att, &item_snap, false) else {
        return err("worthless_item", "Item cannot be appraised for barter.");
    };
    let total = (qty * unit_price).round().max(1.0);
    let npc_holder = Holder::Npc(npc_id);
    if ctx.db.ledger.balance(&npc_holder) + 1e-9 < total {
        return err(
            "npc_insufficient_stones",
            format!("{n_name} lacks {total:.0} LT to buy this item."),
        );
    }
    let player_holder = ctx.holder_of(pid);
    if qty + 1e-6 >= avail {
        if let Err(e) = ctx.db.ledger.transfer(
            &npc_holder,
            &player_holder,
            total,
            &MoneyCause::Moved("barter_tier1_sell".to_owned()),
        ) {
            return err("ledger_error", e.to_string());
        }
        sim_world::economy::outbound::release_outbound_refs(ctx.db, pid, iid);
        let _ = ctx.db.set_item_owner(iid, Some(npc_id.to_string()));
    } else if let Some(mut snap) = ctx.db.items.get(iid).cloned() {
        let Some(new_id) = ItemId::from_u32(ctx.db.alloc_id("items")) else {
            return err("alloc_failed", "item ID allocation failed");
        };
        if let Err(e) = ctx.db.ledger.transfer(
            &npc_holder,
            &player_holder,
            total,
            &MoneyCause::Moved("barter_tier1_sell".to_owned()),
        ) {
            return err("ledger_error", e.to_string());
        }
        if let Some(it) = ctx.db.items.get_mut(iid) {
            it.qty = Some(avail - qty);
        }
        snap.id = new_id.to_string();
        snap.owner_id = Some(npc_id.to_string());
        snap.qty = Some(qty);
        ctx.db.upsert_item(new_id, snap);
    }
    ack(
        "barter_tier1_sell",
        format!("sold {qty:.0} tier-1 item(s) to {n_name} for {total:.0} LT"),
    )
}

pub(super) fn op_fence_shadow_item(
    pid: PersonId,
    lot_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if !is_at_black_market(ctx, pid) {
        return err("not_black_market", "not_black_market");
    }
    let Some(iid) = lot_id.and_then(parse_item_id) else {
        return err("not_owned", "not_owned");
    };
    let loc_s = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    if let Err(reason) = sim_world::economy::validate_outbound_item(ctx.db, pid, &loc_s, iid, false)
    {
        return err(&reason, reason.clone());
    }
    let Some(snap) = ctx.db.items.get(iid).cloned() else {
        return err("not_owned", "not_owned");
    };
    let is_hot = snap
        .extras
        .get("sect_owner_id")
        .and_then(Value::as_str)
        .is_some_and(|s| !s.is_empty())
        || snap
            .extras
            .get("contraband_tag")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty())
        || snap
            .extras
            .get("contraband_tags")
            .and_then(Value::as_array)
            .is_some_and(|a| !a.is_empty());
    if !is_non_fungible(&snap) && !is_hot {
        return err(
            "fungible_item",
            "The shadow broker only fences non-fungible gear, stolen sect goods, or contraband.",
        );
    }
    let v_app = v_appraised(&snap).max(snap.value.unwrap_or(0.0).floor() as i64);
    if v_app <= 0 {
        return err(
            "worthless_item",
            "The shadow broker refuses a worthless item.",
        );
    }
    let (ratio, cap_frac, base_risk, per_stack, heat_cap, sov_key) =
        black_market_hub_params(ctx, &loc_s);
    let Some(mk_key) = resolve_local_market_key(ctx, pid, sov_key.as_deref()) else {
        return err(
            "no_market_pool",
            "No local black-market reserve pool is available here.",
        );
    };
    let offer_raw = ((v_app as f64) * ratio).floor().max(1.0);
    let pool = Holder::Pool(mk_key.clone());
    let floor = ctx.db.ledger.pool_reserve_floor(&mk_key);
    let pool_bal = ctx.db.ledger.balance(&pool);
    let mk_id = format!("mk:{}", mk_key.0);
    let (pool_start, paid_so_far) = ctx.db.markets.get(&mk_id).map_or((pool_bal, 0.0), |m| {
        let start = m
            .fields
            .get("pool_start_of_season")
            .and_then(Value::as_f64)
            .filter(|&v| v >= 1.0)
            .unwrap_or(pool_bal);
        let paid = m
            .fields
            .get("player")
            .and_then(|p| p.get("fence_paid_season"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        (start, paid)
    });
    let season_cap = (cap_frac.clamp(0.01, 1.0) * pool_start).floor().max(0.0);
    let cap_rem = (season_cap - paid_so_far).max(0.0);
    let spendable = (pool_bal - floor).floor().max(0.0);
    let pool_avail = spendable.min(cap_rem);
    if pool_avail < 1.0 {
        return if spendable >= 1.0 {
            err(
                "fence_season_cap",
                "The shadow broker's purse is dry this season.",
            )
        } else {
            err(
                "insufficient_market_pool",
                "Local market pool lacks spirit stones above its reserve floor.",
            )
        };
    }
    let payout = pool_avail.min(offer_raw);
    let payee = ctx.holder_of(pid);
    if let Err(e) = ctx.db.ledger.transfer(
        &pool,
        &payee,
        payout,
        &MoneyCause::Moved("black_market_fence".to_owned()),
    ) {
        return err("ledger_error", e.to_string());
    }
    if let Some(m) = ctx.db.markets.get_mut(&mk_id) {
        let mut p_obj = m
            .fields
            .get("player")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        p_obj.insert("fence_paid_season".to_owned(), json!(paid_so_far + payout));
        m.fields.insert("player".to_owned(), Value::Object(p_obj));
    }
    let stack_qty = snap.qty.unwrap_or(1.0);
    if stack_qty <= 1.0 + 1e-6 {
        sim_world::economy::outbound::release_outbound_refs(ctx.db, pid, iid);
        let id_str = iid.to_string();
        if let Some(p) = ctx.db.people.get_mut(pid) {
            let mut ranks = crate::actions::dao::parse_side_tree_ranks(p);
            let mut pts = p.tree_points.unwrap_or(0).max(0) as u32;
            let refund = sim_rules::dao::side_tree::refund_item_tree(&mut ranks, &mut pts, &id_str);
            if refund.removed {
                p.side_tree_ranks = Some(crate::actions::dao::encode_side_tree_ranks(&ranks));
                p.tree_points = Some(i64::from(pts));
            }
        }
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(stack_qty - 1.0);
    }
    let busted = apply_scandal_roll(ctx, pid, sov_key.as_deref(), base_risk, per_stack, heat_cap);
    let tag = if busted { " (spotted!)" } else { "" };
    ack(
        "fence_shadow_item",
        format!("fenced {} for {payout:.0} LT{tag}", lot_id.unwrap_or("")),
    )
}

pub(super) fn op_buy_shadow_lot(
    pid: PersonId,
    lot_id: Option<&str>,
    bid_lt: Option<f64>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    if !is_at_black_market(ctx, pid) {
        return err("not_black_market", "not_black_market");
    }
    let lot_key = lot_id.unwrap_or("").trim();
    if lot_key.is_empty() {
        return err("lot_not_found", "lot_not_found");
    }
    let Some(lot) = ctx
        .db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("shadow_lots"))
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter()
                .find(|v| v.get("id").and_then(Value::as_str) == Some(lot_key))
        })
        .cloned()
    else {
        return err(
            "lot_not_found",
            format!("Black market lot '{lot_key}' not found."),
        );
    };
    let loc_s = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    if lot.get("sold").and_then(Value::as_bool) == Some(true) {
        return err(
            "lot_sold",
            format!("Black market lot '{lot_key}' is already sold."),
        );
    }
    // RC5A-P2-10: Require shadow lot's `place_id` to match caller's current hub location.
    let lot_place = lot
        .get("place_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .unwrap_or("");
    if !lot_place.is_empty() && lot_place != loc_s {
        return err(
            "wrong_hub",
            format!("Black market lot '{lot_key}' is offered at '{lot_place}', not '{loc_s}'."),
        );
    }
    let Some(reserve) = lot
        .get("price")
        .and_then(Value::as_f64)
        .filter(|&p| p.is_finite() && p > 0.0 && p <= MAX_SAFE_INT_F64)
    else {
        return err(
            "invalid_lot",
            format!("Lot '{lot_key}' has no valid reserve price."),
        );
    };
    let cost = match bid_lt {
        Some(bid)
            if !bid.is_finite() || bid < 1.0 || bid > MAX_SAFE_INT_F64 || bid + 1e-6 < reserve =>
        {
            return err(
                "bid_too_low",
                format!("Lot '{lot_key}' requires at least {reserve:.0} LT."),
            );
        }
        Some(bid) => bid.max(reserve).round(),
        None => reserve.round(),
    };
    let cur_wt = cargo_weight(ctx.db, pid);
    let cap_wt = cargo_capacity(ctx.db, pid);
    if cap_wt > 0 && cur_wt + 1 > cap_wt {
        return err(
            "cargo_full",
            format!("Not enough cargo space ({cur_wt}/{cap_wt})."),
        );
    }
    let payer = ctx.holder_of(pid);
    if ctx.db.ledger.balance(&payer) < cost {
        return err("insufficient_stones", "insufficient stones for shadow lot");
    }
    let lot_item_id = lot.get("item_id").and_then(Value::as_str).unwrap_or("");
    let real_iid = parse_item_id(lot_item_id).filter(|&id| {
        ctx.db.items.get(id).is_some_and(|it| {
            it.extras.get("destroyed_year").is_none_or(Value::is_null)
                && (it.owner_id.as_deref() == Some("black_market")
                    || it.lost == Some(true)
                    || it.owner_id.is_none())
        })
    });
    let named_def = (!lot_item_id.is_empty())
        .then(|| {
            ctx.game_data
                .and_then(|gd| gd.named_items.get_by_key(lot_item_id))
        })
        .flatten();
    if real_iid.is_none()
        && let Some(n) = named_def
        && n.unique
        && ctx
            .db
            .items
            .iter()
            .any(|(_, it)| it.named.as_deref() == Some(n.id.as_str()))
    {
        return err(
            "unique_exists",
            "This unique relic already exists in the world.",
        );
    }
    if real_iid.is_none() && named_def.is_none() {
        return err(
            "lot_item_missing",
            format!("Backing item for lot '{lot_key}' is unavailable."),
        );
    }
    if real_iid.is_none() && !can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    let (_, _, base_risk, per_stack, heat_cap, sov_key) = black_market_hub_params(ctx, &loc_s);
    if let Some(mk_key) = resolve_local_market_key(ctx, pid, sov_key.as_deref()) {
        if let Err(e) = ctx.db.ledger.transfer(
            &payer,
            &Holder::Pool(mk_key),
            cost,
            &MoneyCause::Moved("black_market_buy".to_owned()),
        ) {
            return err("ledger_error", e.to_string());
        }
    } else if let Err(e) = ctx.db.ledger.burn(
        &payer,
        cost,
        &MoneyCause::Custom("buy_shadow_lot".to_owned()),
    ) {
        return err("ledger_error", e.to_string());
    }
    if let Some(ledgers) = ctx.db.world.w_world_ledgers.as_mut()
        && let Some(Value::Array(arr)) = ledgers.get_mut("shadow_lots")
    {
        arr.retain(|v| v.get("id").and_then(Value::as_str) != Some(lot_key));
    }
    let lot_maker = lot
        .get("maker_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned);
    if let Some(iid) = real_iid {
        if let Some(it) = ctx.db.items.get_mut(iid) {
            it.lost = Some(false);
            it.extras.shift_remove("shadow_rotation");
            it.extras.shift_remove("shadow_year");
            it.extras.shift_remove("shadow_place_id");
            it.extras
                .insert("shadow_origin".to_owned(), Value::Bool(true));
            if it.maker_id.as_deref().is_none_or(str::is_empty) {
                it.maker_id = lot_maker.or_else(|| {
                    it.extras.shift_remove("maker_id").and_then(|v| {
                        v.as_str()
                            .map(str::trim)
                            .filter(|s| !s.is_empty())
                            .map(str::to_owned)
                    })
                });
            }
        }
        let _ = ctx.db.set_item_owner(iid, Some(pid.to_string()));
        crate::codex_discovery::record_codex_item_ids(ctx.session, ctx.db, &[iid]);
    } else if let Some(n) = named_def {
        let tier0 = lot
            .get("tier")
            .and_then(Value::as_i64)
            .unwrap_or_else(|| i64::from(n.grade.saturating_sub(1)))
            .clamp(0, 4);
        if let Some(iid) = ItemId::from_u32(ctx.db.alloc_id("items")) {
            let rec = build_shadow_named_item(ctx.game_data, iid, n, tier0, pid, cost, lot_maker);
            ctx.db.upsert_item(iid, rec);
            crate::codex_discovery::record_codex_item_ids(ctx.session, ctx.db, &[iid]);
        }
    }
    let _ = apply_scandal_roll(ctx, pid, sov_key.as_deref(), base_risk, per_stack, heat_cap);
    ack(
        "buy_shadow_lot",
        format!("bought shadow lot {lot_key} for {cost:.0} LT"),
    )
}

pub(super) fn op_sell_phu_bao(
    pid: PersonId,
    lot_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = lot_id.unwrap_or("");
    let Some(iid) = parse_item_id(raw) else {
        return err("not_owned", "not_owned");
    };
    let loc_s = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let at_market = parse_place_id(&loc_s)
        .and_then(|lid| ctx.db.places.get(lid))
        .is_some_and(|pl| pl.market == Some(true) || pl.kind.as_deref() == Some("black_market"));
    if !at_market {
        return err(
            "not_at_market",
            "Visit a market collector to sell a Phù Bảo.",
        );
    }
    if let Err(reason) = sim_world::economy::validate_outbound_item(ctx.db, pid, &loc_s, iid, false)
    {
        return err(&reason, reason.clone());
    }
    let Some(snap) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| it.is_phu_bao == Some(true))
        .cloned()
    else {
        return err("not_phu_bao", "not_phu_bao");
    };
    // `v_appraised` ALREADY prorates Phù Bảo by `charges / max_charges` (no double scaling or `.max(50)`).
    let v_pb = v_appraised(&snap);
    if v_pb <= 0 {
        return err("phu_bao_spent", "A spent Phù Bảo has no collector value.");
    }
    let ratio = ctx
        .game_data
        .and_then(|gd| gd.economy.sections.get("shop"))
        .and_then(|s| s.get("phu_bao_collector_ratio"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.6);
    let payout = ((v_pb as f64) * ratio).floor().max(1.0);
    let payee = ctx.holder_of(pid);
    if let Err(r) = pay_from_local_market_pool(ctx, pid, &payee, payout, "sell_phu_bao_collector") {
        return *r;
    }
    let stack_qty = snap.qty.unwrap_or(1.0);
    if stack_qty <= 1.0 + 1e-6 {
        sim_world::economy::outbound::release_outbound_refs(ctx.db, pid, iid);
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(stack_qty - 1.0);
    }
    ack(
        "sell_phu_bao_collector",
        format!("sold Phù Bảo {raw} for {payout:.0} LT"),
    )
}
