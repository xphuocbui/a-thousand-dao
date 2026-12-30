//! *Vạn Bảo Lâu* Treasure Pavilion desk: instant Tier-2 Pawn, Phù Bảo collector sale,
//! and Showcase buy. Yearly curation and F16 manual leaks live in [`super::pavilion_curate`].
//!
//! Mirrors `src/gameplay/economy/market_pavilion.gd`.

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId, PlaceId, gmath};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};

use super::economy_config;
pub use super::market_eval::showcase_buy_price;
use super::market_eval::{
    cargo_capacity, cargo_weight, is_non_fungible, is_t2_low_grade_junk, item_weight_unit,
    items_stack_compatible, pawn_offer_raw, split_single_unit, v_appraised,
};
use super::market_ops::{
    MarketTradeOutcome, market_access_check, market_for_place, place_demand, sold_at,
};
use super::outbound::{
    is_destroyed, is_forbidden_manual_here, refund_departed_item_tree, release_outbound_refs,
    validate_outbound_item,
};
pub use super::pavilion_curate::{
    ManualLeakSpec, arm_manual_leak, curate_showcase_yearly, rotate_black_market_shadow_lots,
    tick_manual_leaks,
};

/// Owner prefix for a settlement's Showcase pedestals.
pub const SHOWCASE_PREFIX: &str = "showcase:";
/// Owner prefix for a settlement's FIFO regional Pavilion vault.
pub const VAULT_PREFIX: &str = "vault:";

/// Returns `"showcase:<place_id>"`.
#[must_use]
pub fn showcase_owner(place_id: &str) -> String {
    format!("{SHOWCASE_PREFIX}{place_id}")
}

/// Returns `"vault:<place_id>"`.
#[must_use]
pub fn vault_owner(place_id: &str) -> String {
    format!("{VAULT_PREFIX}{place_id}")
}

/// Pawns one unit (`qty == 1` split) of `item_id` at the Treasure Pavilion, refusing unconfirmed
/// pool shortfalls (`RC6-03-P2-10`). Use [`pawn_item_desk_confirmed`] with `accept_shortfall: true`
/// after explicit player confirmation.
pub fn pawn_item_desk(
    db: &mut WorldDb,
    seller_id: PersonId,
    place_id: &str,
    item_id: ItemId,
    year: i32,
    season: u32,
) -> MarketTradeOutcome {
    pawn_item_desk_confirmed(db, seller_id, place_id, item_id, year, season, false)
}

/// Pawns one unit (`qty == 1` split) of `item_id` at the Treasure Pavilion with explicit
/// `accept_shortfall` confirmation (`RC6-03-P2-10`, `RC6-03-P0-03`).
///
/// When pool headroom or season cap is strictly below `offer` and `!accept_shortfall`, returns
/// `MarketTradeOutcome { ok: false, reason: "pool_shortfall", total_stones: payout, qty: 0 }`
/// without mutating item ownership or balances.
pub fn pawn_item_desk_confirmed(
    db: &mut WorldDb,
    seller_id: PersonId,
    place_id: &str,
    item_id: ItemId,
    year: i32,
    season: u32,
    accept_shortfall: bool,
) -> MarketTradeOutcome {
    let Some((alive, seller_loc, seller_sect)) = db.people.get(seller_id).map(|p| {
        (
            p.alive,
            p.location_id.as_deref().unwrap_or(""),
            p.sect_id.clone(),
        )
    }) else {
        return fail_outcome("no_player");
    };
    if !alive {
        return fail_outcome("dead");
    }
    if seller_loc != place_id {
        return fail_outcome("wrong_place");
    }
    let access = market_access_check(db, place_id, seller_sect.as_deref());
    if !access.ok {
        return access;
    }
    if let Err(reason) = validate_outbound_item(db, seller_id, place_id, item_id, true) {
        return fail_outcome(&reason);
    }
    let seller_key = seller_id.to_string();
    let (non_fungible, low_junk, is_phu_bao, sect_owner, is_forbidden_outside, item_name) = {
        let Some(it) = db.items.get(item_id) else {
            return fail_outcome("item_not_found");
        };
        let s_owner = it
            .extras
            .get("sect_owner_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let forb_out = !s_owner.is_empty() && !is_forbidden_manual_here(db, it, place_id);
        (
            is_non_fungible(it),
            is_t2_low_grade_junk(it),
            it.is_phu_bao == Some(true),
            s_owner,
            forb_out,
            it.name.clone().unwrap_or_else(|| it.id.clone()),
        )
    };
    if !non_fungible {
        return fail_outcome("not_tier2");
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return fail_outcome("no_market");
    };
    let place_snap = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))
        .cloned();

    let cfg = economy_config();
    let offer = match db.items.get(item_id) {
        Some(it) if is_phu_bao => {
            let v = v_appraised(it);
            if v <= 0 {
                0
            } else {
                // F4 read-only `talisman4` slippage (no self-slippage).
                let slip = place_demand(db, &mkey, place_id, "talisman4").map_or(1.0, |dp| {
                    let eps = cfg.classes.eps.get("talisman").copied().unwrap_or(0.7);
                    let q_sold = sold_at(db, &mkey, place_id, "talisman4");
                    gmath::pow(1.0 + q_sold / dp.max(1.0), -eps)
                });
                gmath::floori((v as f64) * cfg.shop.phu_bao_collector_ratio * slip).max(1)
            }
        }
        Some(it) => pawn_offer_raw(it, is_forbidden_outside),
        None => return fail_outcome("item_not_found"),
    };
    if offer <= 0 {
        return fail_outcome("spent_item");
    }
    let pool_key = MarketKey(msid.clone());
    let pool_holder = Holder::Pool(pool_key.clone());
    let pool_bal = db.ledger.balance(&pool_holder);
    let floor = db.ledger.pool_reserve_floor(&pool_key).max(0.0);
    let (pool_start, paid_season) = db.markets.get(&mkey).map_or((pool_bal, 0.0), |m| {
        // Only fall back to `pool_bal` when `pool_start_of_season` is absent (never override explicit 0.0).
        let start = m
            .fields
            .get("pool_start_of_season")
            .and_then(Value::as_f64)
            .unwrap_or(pool_bal);
        let paid = m
            .fields
            .get("player")
            .and_then(|p| p.get("pawn_paid_season"))
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        (start, paid)
    });
    let season_cap = if pool_start >= 1.0 {
        (pool_start * cfg.appraisal.pawn_season_pool_frac)
            .floor()
            .max(1.0)
    } else {
        0.0
    };
    let cap_rem = if is_phu_bao {
        f64::INFINITY
    } else {
        (season_cap - paid_season).max(0.0)
    };
    if !is_phu_bao && cap_rem < 1.0 {
        return fail_outcome("pawn_cap_exhausted");
    }
    let spendable = (pool_bal - floor).max(0.0);
    let payout = gmath::floori((offer as f64).min(cap_rem).min(spendable));
    if payout <= 0 {
        return fail_outcome("pool_shortfall");
    }
    if payout < offer && !accept_shortfall {
        return MarketTradeOutcome {
            ok: false,
            reason: "pool_shortfall".to_owned(),
            total_stones: payout,
            qty: 0,
        };
    }

    // Split strictly BEFORE transferring payout so failed splits never leak spirit stones!
    let Some(single_id) = split_single_unit(db, item_id) else {
        return fail_outcome("split_failed");
    };
    let was_split = single_id != item_id;
    let seller_holder = if db.ledger.player_id() == Some(seller_id) {
        Holder::Player
    } else {
        Holder::Npc(seller_id)
    };
    let cause = if is_phu_bao {
        MoneyCause::Moved("phu_bao_sell".to_owned())
    } else {
        MoneyCause::Moved("pavilion_pawn".to_owned())
    };
    let moved = match db
        .ledger
        .transfer(&pool_holder, &seller_holder, payout as f64, &cause)
    {
        Ok(m) if m > 0.0 => gmath::floori(m + 1e-6),
        _ => {
            if was_split {
                let _ = db.remove_item(single_id);
                if let Some(orig) = db.items.get_mut(item_id) {
                    orig.qty = Some(orig.qty.unwrap_or(0.0) + 1.0);
                }
            }
            return fail_outcome("pool_shortfall");
        }
    };
    if !is_phu_bao && let Some(m) = db.markets.get_mut(&mkey) {
        let mut pl_obj = m
            .fields
            .get("player")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        let prev = pl_obj
            .get("pawn_paid_season")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        pl_obj.insert("pawn_paid_season".to_owned(), json!(prev + (moved as f64)));
        m.fields.insert("player".to_owned(), Value::Object(pl_obj));
    }
    if !was_split {
        release_outbound_refs(db, seller_id, single_id);
        refund_departed_item_tree(db, seller_id, single_id);
    }

    if is_phu_bao || is_forbidden_outside || low_junk {
        // Phù Bảo, forbidden manuals, and T2 low-grade junk NEVER enter Showcase/Vault.
        let _ = db.set_item_owner(single_id, None);
        if let Some(it) = db.items.get_mut(single_id) {
            it.extras
                .insert("destroyed_year".to_owned(), json!(i64::from(year)));
            it.extras.insert(
                "pavilion_source".to_owned(),
                Value::String(
                    if is_phu_bao {
                        "phu_bao_collector"
                    } else if is_forbidden_outside {
                        "black_market"
                    } else {
                        "dropped_junk"
                    }
                    .to_owned(),
                ),
            );
        }
        if is_forbidden_outside {
            arm_manual_leak(
                db,
                &ManualLeakSpec {
                    sect_owner_id: &sect_owner,
                    seller_id: &seller_key,
                    buyer_id: "",
                    place_id,
                    item_id: &single_id.to_string(),
                    item_name: &item_name,
                    year,
                    season,
                    channel: "pawn",
                },
            );
        }
    } else {
        let max_slots = place_snap.as_ref().map_or(0, max_showcase_slots_for_place);
        let sc_owner = showcase_owner(place_id);
        let sc_count = db
            .items_by_owner(&sc_owner)
            .iter()
            .filter(|&&iid| db.items.get(iid).is_some_and(|it| !is_destroyed(it)))
            .count();
        let dest = if max_slots > 0 && sc_count < max_slots {
            sc_owner
        } else {
            let v_place = if max_slots > 0 {
                place_id.to_owned()
            } else {
                resolve_vault_dest(db, &mkey, place_id)
            };
            let seq = next_vault_seq(db, &v_place);
            if let Some(it) = db.items.get_mut(single_id) {
                it.extras.insert("vault_seq".to_owned(), json!(seq));
            }
            vault_owner(&v_place)
        };
        if let Some(it) = db.items.get_mut(single_id) {
            it.extras.insert(
                "pavilion_source".to_owned(),
                Value::String("pawned".to_owned()),
            );
            it.extras
                .insert("pawned_year".to_owned(), json!(i64::from(year)));
            it.extras
                .insert("pawned_from".to_owned(), Value::String(place_id.to_owned()));
            if max_slots > 0 && sc_count < max_slots {
                it.extras
                    .insert("showcase_year".to_owned(), json!(i64::from(year)));
            }
        }
        let _ = db.set_item_owner(single_id, Some(dest));
    }

    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: moved,
        qty: 1,
    }
}

fn resolve_vault_dest(db: &WorldDb, mkey: &str, place_id: &str) -> String {
    let market_opt = db.markets.get(&mkey.to_owned());
    if let Some(m) = market_opt {
        for field_key in ["primary_market_place_id", "hub_place_id"] {
            if let Some(cand) = m
                .fields
                .get(field_key)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                && let Some(pl) =
                    parse_prefixed_id::<PlaceId>("l", cand).and_then(|id| db.places.get(id))
            {
                let has_slots = max_showcase_slots_for_place(pl) > 0;
                if (field_key == "primary_market_place_id" && has_slots)
                    || (pl.market == Some(true) && has_slots)
                {
                    return cand.to_owned();
                }
            }
        }
    }
    let regs: Vec<String> = market_opt
        .and_then(|m| match m.fields.get("regions") {
            Some(Value::Object(obj)) => Some(obj.keys().cloned().collect()),
            Some(Value::Array(arr)) => Some(
                arr.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect(),
            ),
            _ => None,
        })
        .unwrap_or_default();
    let pick_best = |restrict_regs: bool| -> Option<String> {
        let mut best: Option<(u8, String)> = None;
        for (_, p) in db.places.iter() {
            if p.market != Some(true) {
                continue;
            }
            if restrict_regs
                && !p
                    .region_id
                    .as_deref()
                    .is_some_and(|r| regs.iter().any(|x| x == r))
            {
                continue;
            }
            let rk = match effective_showcase_kind(p) {
                Some("great_seat") => 2,
                Some("city" | "market") => 1,
                _ => 0,
            };
            if rk > 0
                && best
                    .as_ref()
                    .is_none_or(|(br, bid)| rk > *br || (rk == *br && p.id < *bid))
            {
                best = Some((rk, p.id.clone()));
            }
        }
        best.map(|(_, id)| id)
    };
    if let Some(id) = pick_best(true) {
        return id;
    }
    if let Some(m) = market_opt
        && let Some(prim) = m
            .fields
            .get("primary_market_place_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
    {
        return prim.to_owned();
    }
    pick_best(false).unwrap_or_else(|| place_id.to_owned())
}

fn next_vault_seq(db: &WorldDb, place_id: &str) -> i64 {
    let v_owner = vault_owner(place_id);
    db.items_by_owner(&v_owner)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter_map(|it| it.extras.get("vault_seq").and_then(Value::as_i64))
        .max()
        .unwrap_or(0)
        + 1
}

pub(super) fn effective_showcase_kind(place: &sim_data::PlaceRecord) -> Option<&'static str> {
    match place.kind.as_deref() {
        Some("great_seat") => Some("great_seat"),
        Some("city") => Some("city"),
        Some("market") => crate::auctions::pool::grand_venue_cfg_for_place(place)
            .map(|gv| if gv.flagship { "great_seat" } else { "market" }),
        _ => None,
    }
}

pub(super) fn max_showcase_slots_for_place(place: &sim_data::PlaceRecord) -> usize {
    match effective_showcase_kind(place) {
        Some(kind) => max_showcase_slots(kind),
        None => 0,
    }
}

pub(super) fn max_showcase_slots(place_kind: &str) -> usize {
    let slots = &economy_config().showcase.slots;
    if let Some(sc) = slots.get(&place_kind.to_owned()) {
        return sc.counts.iter().copied().max().unwrap_or(0);
    }
    if place_kind == "market" {
        return slots
            .get("city")
            .and_then(|sc| sc.counts.iter().copied().max())
            .unwrap_or(2)
            .max(1);
    }
    if !slots.is_empty() {
        return 0;
    }
    match place_kind {
        "great_seat" => 4,
        "city" => 2,
        _ => 0,
    }
}

/// Transfers `item_id` to `owner_id`, merging into a matching stackable inventory entry if one
/// exists, and returns the live surviving [`ItemId`] (`RC6-03-P1-14`).
pub(super) fn transfer_or_merge_received(
    db: &mut WorldDb,
    owner_id: PersonId,
    item_id: ItemId,
) -> ItemId {
    let owner_key = owner_id.to_string();
    let merge_target = db.items.get(item_id).and_then(|src| {
        if matches!(
            src.kind.as_deref(),
            Some("artifact" | "storage" | "cong_phap" | "beast_egg" | "insect_brood" | "treasure")
        ) || src.is_phu_bao == Some(true)
            || src.bound == Some(true)
            || src.unique == Some(true)
            || src.named.as_deref().is_some_and(|s| !s.is_empty())
        {
            return None;
        }
        db.items_by_owner(&owner_key)
            .iter()
            .copied()
            .find(|&cand_id| {
                cand_id != item_id
                    && db
                        .items
                        .get(cand_id)
                        .is_some_and(|dst| items_stack_compatible(dst, src))
            })
    });
    if let Some(dst_id) = merge_target {
        let add_qty = db.items.get(item_id).map_or(1.0, |s| s.qty.unwrap_or(1.0));
        if let Some(dst) = db.items.get_mut(dst_id) {
            dst.qty = Some(dst.qty.unwrap_or(1.0) + add_qty);
        }
        let _ = db.remove_item(item_id);
        dst_id
    } else {
        let _ = db.set_item_owner(item_id, Some(owner_key));
        item_id
    }
}

/// Buys a curated Showcase lot into `buyer_id`'s inventory (100% paid to `pool:<market_sect>`).
pub fn buy_showcase(
    db: &mut WorldDb,
    buyer_id: PersonId,
    place_id: &str,
    item_id: ItemId,
) -> MarketTradeOutcome {
    let Some((alive, buyer_loc, buyer_sect)) = db.people.get(buyer_id).map(|p| {
        (
            p.alive,
            p.location_id.as_deref().unwrap_or(""),
            p.sect_id.clone(),
        )
    }) else {
        return fail_outcome("no_player");
    };
    if !alive {
        return fail_outcome("dead");
    }
    if buyer_loc != place_id {
        return fail_outcome("wrong_place");
    }
    let access = market_access_check(db, place_id, buyer_sect.as_deref());
    if !access.ok {
        return access;
    }
    let sc_owner = showcase_owner(place_id);
    let (valid, forbidden, price, wt, item_kind) = match db.items.get(item_id) {
        Some(it) if !is_destroyed(it) && it.owner_id.as_deref() == Some(sc_owner.as_str()) => (
            true,
            is_forbidden_manual_here(db, it, place_id),
            showcase_buy_price(it),
            item_weight_unit(it),
            it.kind.clone().unwrap_or_default(),
        ),
        _ => (false, false, 0, 0, String::new()),
    };
    if !valid {
        return fail_outcome("item_not_in_showcase");
    }
    if forbidden {
        return fail_outcome("forbidden_sect_manual");
    }
    if wt > 0 && cargo_weight(db, buyer_id) + wt > cargo_capacity(db, buyer_id) {
        return fail_outcome("cargo_full");
    }
    let Some((mkey, msid)) = market_for_place(db, place_id) else {
        return fail_outcome("no_market");
    };
    let buyer_holder = if db.ledger.player_id() == Some(buyer_id) {
        Holder::Player
    } else {
        Holder::Npc(buyer_id)
    };
    if db.ledger.balance(&buyer_holder) < (price as f64) {
        return fail_outcome("insufficient_stones");
    }
    if db
        .ledger
        .transfer(
            &buyer_holder,
            &Holder::Pool(MarketKey(msid)),
            price as f64,
            &MoneyCause::Moved("showcase_buy".to_owned()),
        )
        .is_err()
    {
        return fail_outcome("ledger_error");
    }
    if let Some(it) = db.items.get_mut(item_id) {
        for k in [
            "pavilion_source",
            "pawned_year",
            "pawned_from",
            "showcase_year",
            "vault_seq",
        ] {
            it.extras.shift_remove(k);
        }
        it.origin_market = Some(mkey.clone());
        // Stamp provenance (`RC6-03-P2-09`) on blueprints/manuals/patterns/techniques.
        if matches!(
            item_kind.as_str(),
            "artifact_blueprint" | "diagram_manual" | "talisman_pattern" | "cong_phap"
        ) {
            it.extras
                .insert("shelf_origin".to_owned(), Value::Bool(true));
        }
        if item_kind == "cong_phap" {
            it.market_bought = Some(true);
        }
    }
    let _ = transfer_or_merge_received(db, buyer_id, item_id);
    if let Some(m) = db.markets.get_mut(&mkey) {
        let prev = m
            .fields
            .get("turnover_player")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        m.fields
            .insert("turnover_player".to_owned(), json!(prev + (price as f64)));
    }
    MarketTradeOutcome {
        ok: true,
        reason: String::new(),
        total_stones: price,
        qty: 1,
    }
}

fn fail_outcome(reason: &str) -> MarketTradeOutcome {
    MarketTradeOutcome {
        ok: false,
        reason: reason.to_owned(),
        total_stones: 0,
        qty: 0,
    }
}
