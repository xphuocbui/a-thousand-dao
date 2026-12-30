//! Market trading, Pavilion pawn/showcase, barter, auctions, crafting, abode, and beast handlers.

use serde_json::Value;
use sim_api::Reply;
use sim_world::auctions::{
    auction_bid, auction_enter, auction_leave, auction_pass, cancel_consignment, collect_claim_box,
    consign_auction_item,
};
use sim_world::economy::barter::{BarterBoot, BarterEvalOptions, barter_commit_with_overrides};
use sim_world::economy::market_ops::{bulk_buy, bulk_sell};
use sim_world::economy::pavilion::{buy_showcase, pawn_item_desk};
use sim_world::provinces::cave_abode::claim_abode;

use crate::actions::{ActionCtx, ack, err, parse_item_id, parse_person_id, parse_place_id};
use crate::views::{Lang, resolve_person_id};

#[path = "economy_craft.rs"]
mod economy_craft;
#[path = "economy_herbs.rs"]
mod economy_herbs;
#[path = "economy_pawn.rs"]
mod economy_pawn;
#[path = "economy_talisman.rs"]
mod economy_talisman;
use economy_craft::{handle_craft, handle_tier_raise};
use economy_herbs::{
    handle_harvest_herb, handle_plant_herb, handle_set_beast_active, is_player_at,
};
pub use economy_pawn::pawn_junk_bulk;
pub(crate) use economy_talisman::handle_slot_talisman;

pub fn market_trade(
    market_id: &str,
    good_id: &str,
    side: &str,
    qty: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let place_id = resolve_market_place(ctx, pid, market_id);
    let Some(place_id) = place_id else {
        return err("no_market", format!("market '{market_id}' not found"));
    };
    let at = is_player_at(ctx, pid, &place_id);
    if let Err(r) = crate::actions::dao::check_market_access(pid, &place_id, at, 0, ctx) {
        return *r;
    }
    let trade_ok = if side == "sell" {
        if let Some(iid) = parse_item_id(good_id) {
            if let Err(reason) =
                sim_world::economy::validate_outbound_item(ctx.db, pid, &place_id, iid, true)
            {
                return err(&reason, reason.clone());
            }
            true
        } else {
            sim_world::economy::market_ops::is_tradeable_good(ctx.db, &place_id, good_id)
                || ctx.db.items_by_owner(&pid.to_string()).iter().any(|&iid| {
                    ctx.db.items.get(iid).is_some_and(|it| {
                        it.template_id.as_deref() == Some(good_id)
                            || it.extras.get("market_class").and_then(Value::as_str)
                                == Some(good_id)
                    })
                })
        }
    } else if side == "buy" {
        sim_world::economy::market_ops::is_tradeable_good(ctx.db, &place_id, good_id)
    } else {
        return err("invalid_side", format!("invalid side '{side}'"));
    };
    if !trade_ok {
        return err("not_for_sale", format!("good '{good_id}' not_for_sale"));
    }
    let display_name = resolve_market_trade_display_name(side, good_id, ctx);
    // R2-05 P0-5 / S19-P0-2: pass 0.0 so `market_ops` uses real catalogue/item prices (never 10.0).
    let out = match side {
        "buy" => bulk_buy(ctx.db, pid, &place_id, good_id, i64::from(qty), 0.0),
        "sell" => bulk_sell(ctx.db, pid, &place_id, good_id, i64::from(qty), 0.0),
        _ => return err("invalid_side", format!("invalid side '{side}'")),
    };
    if out.ok {
        if side == "buy" {
            ensure_bought_pill_tier(ctx.db, pid, good_id);
        }
        let msg = format_market_trade_ack(side, qty, &display_name, out.total_stones, ctx.locale);
        ack("market_trade", msg)
    } else {
        err(&out.reason, out.reason.clone())
    }
}

fn resolve_market_trade_display_name(side: &str, good_id: &str, ctx: &ActionCtx<'_>) -> String {
    if side == "sell"
        && let Some(iid) = parse_item_id(good_id)
        && let Some(it) = ctx.db.items.get(iid)
    {
        if let Some(n) = it.name.as_deref().map(str::trim).filter(|s| !s.is_empty()) {
            return n.to_owned();
        }
        if let Some(tpl) = it.template_id.as_deref().filter(|s| !s.is_empty()) {
            return crate::views::world::lookup_good_meta(tpl, tpl, ctx.game_data, ctx.locale).1;
        }
    }
    if good_id == sim_world::economy::goods::SPIRIT_STONE_ORE {
        return match Lang::of(ctx.locale) {
            Lang::Vi => "Linh Thạch Khoáng".to_owned(),
            Lang::Zh => "灵石矿".to_owned(),
            Lang::En => "Spirit Stone Ore".to_owned(),
        };
    }
    if let Some(cat) = sim_world::economy::goods::goods_catalogue()
        && let Some(spec) = cat.class_good(good_id).or_else(|| cat.good(good_id))
        && !spec.name.trim().is_empty()
    {
        return spec.name.clone();
    }
    crate::views::world::lookup_good_meta(good_id, good_id, ctx.game_data, ctx.locale).1
}

fn format_market_trade_ack(
    side: &str,
    qty: u32,
    display_name: &str,
    total_stones: i64,
    locale: &str,
) -> String {
    match (Lang::of(locale), side) {
        (Lang::Vi, "buy") => format!("Đã mua {qty}× {display_name} ({total_stones} LT)"),
        (Lang::Vi, _) => format!("Đã bán {qty}× {display_name} ({total_stones} LT)"),
        (Lang::Zh, "buy") => format!("购入 {qty}× {display_name}（{total_stones} 灵石）"),
        (Lang::Zh, _) => format!("售出 {qty}× {display_name}（{total_stones} 灵石）"),
        (Lang::En, "buy") => format!("Bought {qty}× {display_name} ({total_stones} LT)"),
        (Lang::En, _) => format!("Sold {qty}× {display_name} ({total_stones} LT)"),
    }
}

fn ensure_bought_pill_tier(db: &mut sim_state::WorldDb, pid: sim_core::PersonId, good_id: &str) {
    let spec = sim_world::economy::goods::goods_catalogue()
        .and_then(|c| c.class_good(good_id).or_else(|| c.good(good_id)));
    let is_pill = spec.is_some_and(|g| g.item_kind == "pill") || good_id.starts_with("pill");
    if !is_pill {
        return;
    }
    let expected_tier = spec
        .map(|g| g.tier.max(1))
        .or_else(|| {
            good_id
                .strip_prefix("pill")
                .and_then(|d| d.parse::<i64>().ok())
                .filter(|&t| t >= 1)
        })
        .unwrap_or(1);
    let want_tpl = spec.map(|g| g.template_id.as_str());
    let owner_key = pid.to_string();
    let owned: Vec<sim_core::ItemId> = db.items_by_owner(&owner_key).to_vec();
    for iid in owned {
        if let Some(it) = db.items.get_mut(iid)
            && it.kind.as_deref() == Some("pill")
            && it.tier.is_none_or(|t| t <= 0)
            && (want_tpl.is_some_and(|tpl| it.template_id.as_deref() == Some(tpl))
                || it.extras.get("market_class").and_then(Value::as_str) == Some(good_id))
        {
            it.tier = Some(expected_tier);
        }
    }
}

pub fn market_buy_showcase(market_id: &str, item_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_in_showcase", "not_in_showcase");
    };
    let Some(place_id) = resolve_market_place(ctx, pid, market_id) else {
        return err("no_market", "no_market");
    };
    let at = is_player_at(ctx, pid, &place_id);
    if let Err(r) = crate::actions::dao::check_market_access(pid, &place_id, at, 1, ctx) {
        return *r;
    }
    let out = buy_showcase(ctx.db, pid, &place_id, iid);
    if out.ok {
        crate::codex_discovery::record_codex_item_ids(ctx.session, ctx.db, &[iid]);
        ack(
            "market_buy_showcase",
            format!("bought showcase {item_id} for {} LT", out.total_stones),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn pawn_item(market_id: &str, item_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", "not_owned");
    };
    let Some(place_id) = resolve_market_place(ctx, pid, market_id) else {
        return err("no_market", "no_market");
    };
    let at = is_player_at(ctx, pid, &place_id);
    if let Err(r) = crate::actions::dao::check_market_access(pid, &place_id, at, 2, ctx) {
        return *r;
    }
    if let Some(it) = ctx.db.items.get(iid) {
        if it.lost == Some(true) {
            return err("not_owned", "That item is lost.");
        }
        if it.bound == Some(true) {
            return err("item_bound", "Bound items cannot be pawned.");
        }
        if it.reserved == Some(true) || it.consigned == Some(true) {
            return err(
                "item_locked",
                "Reserved or consigned items cannot be pawned.",
            );
        }
    }
    let out = pawn_item_desk(ctx.db, pid, &place_id, iid, ctx.year, ctx.season);
    if out.ok {
        ack(
            "pawn_item",
            format!("pawned {item_id} for {} LT", out.total_stones),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

const MAX_SAFE_LT_F64: f64 = 9_007_199_254_740_991.0;

fn parse_nonneg_lt(val: f64) -> Option<i64> {
    if !val.is_finite() || val < 0.0 || val > MAX_SAFE_LT_F64 || (val > 0.0 && val < 1.0) {
        return None;
    }
    Some(val.floor() as i64)
}

fn parse_positive_lt(val: f64) -> Option<i64> {
    if !val.is_finite() || val < 1.0 || val > MAX_SAFE_LT_F64 {
        return None;
    }
    Some(val.floor() as i64)
}

pub fn barter_commit_cmd(
    partner_id: &str,
    give_item_ids: &[String],
    take_item_ids: &[String],
    player_boot_lt: f64,
    npc_boot_lt: f64,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(npc_id) = parse_person_id(partner_id) else {
        return err("invalid_npc", format!("unknown partner '{partner_id}'"));
    };
    let (Some(p_boot), Some(n_boot)) = (
        parse_nonneg_lt(player_boot_lt),
        parse_nonneg_lt(npc_boot_lt),
    ) else {
        return err(
            "invalid_boot",
            "Barter spirit stone boot values must be finite whole amounts (0 or 1..=2^53-1).",
        );
    };
    let mut give = Vec::with_capacity(give_item_ids.len());
    for s in give_item_ids {
        let Some(id) = parse_item_id(s) else {
            return err("invalid_item", format!("Invalid offered item '{s}'."));
        };
        give.push(id);
    }
    let mut take = Vec::with_capacity(take_item_ids.len());
    for s in take_item_ids {
        let Some(id) = parse_item_id(s) else {
            return err("invalid_item", format!("Invalid requested item '{s}'."));
        };
        take.push(id);
    }
    let graphs = crate::views::fight::fight_compile::CompileGraphs {
        dao_graph: ctx.dao_graph,
        mastery_idx: ctx.mastery_idx,
        way_catalog: ctx.way_catalog,
        ..Default::default()
    };
    let overrides = ctx.game_data.map(|_| {
        use crate::views::barter_appraisal::{
            MirrorEvalInput, compute_mirror_eval_overrides_with_graphs,
        };
        compute_mirror_eval_overrides_with_graphs(
            ctx.db,
            ctx.game_data,
            graphs,
            MirrorEvalInput {
                seed: ctx.seed,
                player_id: Some(pid),
                partner_id,
                give_item_ids,
                take_item_ids,
            },
        )
        .0
    });
    let out = barter_commit_with_overrides(
        ctx.db,
        pid,
        npc_id,
        &give,
        &take,
        BarterBoot {
            player_boot: p_boot,
            npc_boot: n_boot,
        },
        BarterEvalOptions {
            eval_overrides: overrides.as_ref(),
            host_abs_season: Some(ctx.abs_season()),
        },
    );
    if out.ok {
        // RC5A-P1-11: ensure Đạo Đồ item side-tree points are refunded for every item leaving player.
        let pid_str = pid.to_string();
        for &iid in &give {
            let still_owned = ctx
                .db
                .items
                .get(iid)
                .is_some_and(|it| it.owner_id.as_deref() == Some(pid_str.as_str()));
            if !still_owned {
                sim_world::economy::outbound::refund_departed_item_tree(ctx.db, pid, iid);
            }
        }
        crate::codex_discovery::record_codex_item_ids(
            ctx.session,
            ctx.db,
            &out.transferred_to_player,
        );
        ack(
            "barter_commit",
            format!(
                "traded {} for {} item(s)",
                out.transferred_to_npc.len(),
                out.transferred_to_player.len()
            ),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_enter_cmd(auction_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let out = auction_enter(ctx.db, pid, auction_id);
    if out.ok {
        ack("auction_enter", format!("entered {auction_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_bid_cmd(
    auction_id: &str,
    lot_id: &str,
    bid_lt: f64,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(bid) = parse_positive_lt(bid_lt) else {
        return err("invalid_bid", "Bid must be a finite amount >= 1 LT.");
    };
    if !lot_id.trim().is_empty() && !matches_live_lot(ctx, auction_id, lot_id) {
        return err("wrong_lot", format!("Lot '{lot_id}' is not live."));
    }
    let out = auction_bid(ctx.db, pid, auction_id, bid, ctx.abs_season());
    if out.ok {
        return ack("auction_bid", format!("bid {bid} LT on {auction_id}"));
    }
    let msg = if out.reason == "already_leader" {
        "You are already the highest bidder on this lot."
    } else {
        &out.reason
    };
    err(&out.reason, msg)
}

pub fn auction_pass_cmd(auction_id: &str, lot_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if !lot_id.trim().is_empty() && !matches_live_lot(ctx, auction_id, lot_id) {
        return err("wrong_lot", format!("Lot '{lot_id}' is not live."));
    }
    let out = auction_pass(ctx.db, pid, auction_id, ctx.abs_season());
    if out.ok {
        ack("auction_pass", format!("passed lot on {auction_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_leave_cmd(auction_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let out = auction_leave(ctx.db, pid, auction_id, ctx.abs_season());
    if out.ok {
        ack("auction_leave", format!("left {auction_id}"))
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_consign_cmd(
    auction_id: &str,
    item_id: &str,
    reserve_lt: f64,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(reserve) = parse_positive_lt(reserve_lt) else {
        return err(
            "invalid_reserve",
            "Reserve price must be a finite amount of at least 1 LT (<= 2^53 - 1).",
        );
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("unknown_item", "unknown_item");
    };
    let place_id = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_default();
    let out = consign_auction_item(
        ctx.db,
        pid,
        &place_id,
        auction_id,
        iid,
        reserve,
        ctx.abs_season(),
    );
    if out.ok {
        ack(
            "auction_consign",
            format!(
                "consigned {item_id} lot={} fee={}",
                out.lot_id, out.listing_fee
            ),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub fn auction_cancel_consign_cmd(
    auction_id: &str,
    lot_id: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let out = cancel_consignment(ctx.db, pid, auction_id, lot_id);
    if out.ok {
        ack(
            "auction_cancel_consign",
            format!("cancelled lot {lot_id} on {auction_id}"),
        )
    } else {
        err(&out.reason, out.reason.clone())
    }
}

pub(crate) fn plant_herb_from_plan(
    pid: sim_core::PersonId,
    herb_id: &str,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    handle_plant_herb(pid, herb_id, None, None, ctx)
}

/// Returns `true` iff `it` sits in `player_id`'s claim box at `place_id` (not lost or destroyed),
/// shared across `collect_claim_box_cmd` (`5A`) and Market/Auction views (`5C`, `IC-W16-M3-INT-04`).
#[must_use]
pub(crate) fn is_item_claimable_at(
    it: &sim_data::ItemRecord,
    player_id: &str,
    place_id: &str,
) -> bool {
    if player_id.is_empty() || place_id.is_empty() {
        return false;
    }
    if it
        .extras
        .get("destroyed_year")
        .is_some_and(|v| !v.is_null())
        || it.lost == Some(true)
    {
        return false;
    }
    let Some(owner) = it.owner_id.as_deref() else {
        return false;
    };
    let local_bucket = format!("claim:{place_id}:{player_id}");
    if owner == local_bucket {
        return true;
    }
    let legacy_bucket = format!("claim:{player_id}");
    if owner == legacy_bucket {
        let place_tag = it
            .extras
            .get("claim_place_id")
            .or_else(|| it.extras.get("place_id"))
            .and_then(Value::as_str);
        return place_tag.is_none_or(|p| p.is_empty() || p == place_id);
    }
    false
}

pub fn collect_claim_box_cmd(
    auction_id: Option<&str>,
    item_ids: Option<&[String]>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let filter_ids: Vec<sim_core::ItemId> = item_ids
        .unwrap_or(&[])
        .iter()
        .filter_map(|s| parse_item_id(s))
        .collect();
    if let Some(raw) = auction_id.map(str::trim).filter(|s| !s.is_empty()) {
        let place_id = if raw.starts_with('l') {
            raw.to_owned()
        } else {
            sim_state::parse_prefixed_id::<sim_core::AuctionId>("c", raw)
                .and_then(|id| ctx.db.auctions.get(id))
                .map(|a| a.place_id.clone())
                .unwrap_or_default()
        };
        return match collect_claim_box(ctx.db, pid, &place_id, &filter_ids) {
            Ok(ids) => {
                crate::codex_discovery::record_codex_item_ids(ctx.session, ctx.db, &ids);
                ack(
                    "collect_claim_box",
                    format!("collected {} item(s)", ids.len()),
                )
            }
            Err(reason) => err(reason, reason),
        };
    }
    // IC-03 / RC5A-P0-08: collect ONLY local `claim:<loc>:<pid>` (and legacy `claim:<pid>` matching
    // current place) — never remote places; enforce real `item_weight_unit * qty` cargo weight.
    let loc = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("")
        .to_owned();
    if loc.is_empty() {
        return err("wrong_place", "No current place to collect claim box.");
    }
    let pid_str = pid.to_string();
    let local_bucket = format!("claim:{loc}:{pid_str}");
    let legacy_bucket = format!("claim:{pid_str}");
    let mut wanted: Vec<sim_core::ItemId> = ctx
        .db
        .items_by_owner(&local_bucket)
        .iter()
        .chain(ctx.db.items_by_owner(&legacy_bucket).iter())
        .copied()
        .filter(|&iid| {
            (filter_ids.is_empty() || filter_ids.contains(&iid))
                && ctx
                    .db
                    .items
                    .get(iid)
                    .is_some_and(|it| is_item_claimable_at(it, &pid_str, &loc))
        })
        .collect();
    if wanted.is_empty() {
        return err("claim_box_empty", "claim_box_empty");
    }
    wanted.sort_by_key(|id| id.as_u32());
    wanted.dedup();
    let add_wt: i64 = wanted
        .iter()
        .filter_map(|&iid| ctx.db.items.get(iid))
        .map(|it| {
            let uw = sim_world::economy::market_eval::item_weight_unit(it);
            if uw <= 0 {
                return 0;
            }
            let q = it.qty.map_or(1, |q| {
                if q > 0.0 {
                    sim_core::gmath::ceili(q).max(1)
                } else {
                    0
                }
            });
            uw.saturating_mul(q)
        })
        .sum();
    let cur_wt = sim_world::economy::market_eval::cargo_weight(ctx.db, pid);
    let cap_wt = sim_world::economy::market_eval::cargo_capacity(ctx.db, pid);
    if add_wt > 0 && cap_wt > 0 && cur_wt.saturating_add(add_wt) > cap_wt {
        return err("cargo_full", "cargo_full");
    }
    for &iid in &wanted {
        let _ = ctx.db.set_item_owner(iid, Some(pid_str.clone()));
    }
    crate::codex_discovery::record_codex_item_ids(ctx.session, ctx.db, &wanted);
    ack(
        "collect_claim_box",
        format!("collected {} item(s)", wanted.len()),
    )
}

/// Handles core crafting (`craft`, `slot_talisman`, `tier_raise`), abode (`claim_abode`,
/// `raise_abode`, `plant`, `harvest`), and beast (`set_beast_active`) verbs.
pub fn craft_action_cmd(
    action: &str,
    recipe_id: &str,
    qty: u32,
    target_item_id: Option<&str>,
    herb_picks: Option<&[String]>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match action {
        "craft" => {
            if qty == 0 {
                return err("invalid_qty", "Craft quantity must be at least 1.");
            }
            handle_craft(pid, recipe_id, qty, herb_picks, ctx)
        }
        "slot_talisman" => handle_slot_talisman(pid, recipe_id, target_item_id, ctx),
        "tier_raise" => handle_tier_raise(pid, target_item_id.unwrap_or(recipe_id), ctx),
        "claim_abode" => {
            if crate::actions::story::has_real_pending_event(&ctx.session.pending_event) {
                return err("event_waiting", crate::actions::guards::EVENT_WAITING_MSG);
            }
            let loc = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.location_id.clone())
                .unwrap_or_default();
            let place = if recipe_id.starts_with('l') {
                if recipe_id != loc {
                    return err(
                        "not_at_place",
                        "You must travel to that place to claim its abode.",
                    );
                }
                recipe_id.to_owned()
            } else {
                loc
            };
            let next_season = match crate::actions::check_season_budget(ctx, pid, 1.0) {
                Ok(v) => v,
                Err(r) => return *r,
            };
            match claim_abode(ctx.db, pid, &place) {
                Ok(fee) => {
                    crate::actions::abode_beasts::sync_person_home_works(ctx.db, pid);
                    crate::actions::commit_season_budget(ctx, pid, next_season);
                    ack(
                        "claim_abode",
                        format!("claimed abode at {place} (fee={fee})"),
                    )
                }
                Err(e) => err("abode_refused", e.to_string()),
            }
        }
        "raise_abode" => crate::actions::abode_beasts::op_raise_abode(pid, ctx),
        "plant" => {
            let plot_idx = target_item_id.and_then(|s| s.trim().parse::<usize>().ok());
            handle_plant_herb(pid, recipe_id, plot_idx, target_item_id, ctx)
        }
        "harvest" => handle_harvest_herb(pid, target_item_id.unwrap_or(recipe_id), ctx),
        "set_beast_active" => {
            handle_set_beast_active(pid, target_item_id.unwrap_or(recipe_id), qty > 0, ctx)
        }
        _ => err(
            "unknown_craft_action",
            format!("Unknown craft action '{action}'."),
        ),
    }
}

pub(crate) fn matches_live_lot(ctx: &ActionCtx<'_>, auction_id: &str, lot_id: &str) -> bool {
    let Some(aid) = sim_state::parse_prefixed_id::<sim_core::AuctionId>("c", auction_id) else {
        return false;
    };
    let Some(a) = ctx.db.auctions.get(aid) else {
        return false;
    };
    let Some(lv) = a.live_state.as_ref().and_then(Value::as_object) else {
        return false;
    };
    if !lv.get("active").and_then(Value::as_bool).unwrap_or(false) {
        return false;
    }
    let idx = lv.get("lot_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
    let Some(lot) = a.lots.get(idx) else {
        return false;
    };
    let target = lot_id.trim();
    let get_str = |k: &str| {
        lot.get(k)
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    };
    match get_str("lot_id").or_else(|| get_str("id")) {
        Some(id) => id == target,
        None => format!("lot_{}", idx + 1) == target,
    }
}

fn resolve_market_place(
    ctx: &ActionCtx<'_>,
    pid: sim_core::PersonId,
    market_id: &str,
) -> Option<String> {
    if market_id.starts_with('l') && parse_place_id(market_id).is_some() {
        return Some(market_id.to_owned());
    }
    let market_key = market_id.to_owned();
    let market = ctx.db.markets.get(&market_key)?;
    if let Some(loc_s) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        && let Some(pl) = parse_place_id(loc_s).and_then(|id| ctx.db.places.get(id))
        && (ctx.db.markets.contains_key(&loc_s.to_owned())
            || (pl.market == Some(true)
                && pl.region_id.as_deref().is_some_and(|rid| {
                    sim_world::economy::market_of_region(ctx.db, rid) == market_id
                })))
    {
        return Some(loc_s.to_owned());
    }
    let sid = market
        .fields
        .get("sect_id")
        .and_then(Value::as_str)?
        .parse::<sim_core::SectId>()
        .ok()?;
    ctx.db.sects.get(sid).and_then(|s| s.hq_place_id.clone())
}

#[cfg(test)]
#[path = "craft_econ_tests_b.rs"]
mod craft_econ_tests_b;
