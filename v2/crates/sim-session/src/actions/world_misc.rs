//! Extended auction, shadow market, barter tier-1, loadout presets, sect levers, clues & world ops.

use serde_json::Value;
use sim_api::Reply;
use sim_core::{AuctionId, PersonId};
use sim_state::parse_prefixed_id;
use sim_world::auctions::{auction_jump_bid, auction_proxy_bid, auction_skip_to_next_starred};

use crate::actions::{ActionCtx, ack, combat_settle, err, strict_player_id};

#[path = "world_misc_auction.rs"]
mod world_misc_auction;
#[path = "world_misc_ops.rs"]
mod world_misc_ops;
#[path = "world_misc_prep.rs"]
mod world_misc_prep;
#[path = "world_misc_rank_challenge.rs"]
pub(crate) mod world_misc_rank_challenge;
#[path = "world_misc_sect.rs"]
mod world_misc_sect;
#[path = "world_misc_travel.rs"]
mod world_misc_travel;
use world_misc_auction::{
    op_barter_tier1, op_barter_tier1_sell, op_buy_shadow_lot, op_fence_shadow_item, op_sell_phu_bao,
};
use world_misc_ops::{
    op_corroborate_clue, op_discard_clue, op_enter_tournament, op_quest_ask_work, op_scavenge_ruin,
    op_search, op_track_set_rumor,
};
use world_misc_prep::unlocked_prep_choice;
pub(crate) use world_misc_rank_challenge::handle_challenge_for_rank;
use world_misc_sect::{
    op_buy_sect_starter_companion, op_learn_sect_diagram, op_petition_thien_xu,
    op_pin_sovereign_priority, op_sect_lever_vassal,
};
use world_misc_travel::{op_blink, op_commission_gp, op_teleport, op_toggle_gp_access};

/// Largest exact integer representable in IEEE-754 `f64` (`2^53 - 1`, `RC5A-P2-09`).
pub(super) const MAX_SAFE_INT_F64: f64 = 9_007_199_254_740_991.0;

/// Dispatches all `Command::AuctionExtraOp` verbs.
pub fn handle_auction_extra_op(
    op: &str,
    auction_id: &str,
    lot_id: Option<&str>,
    bid_lt: Option<f64>,
    watch: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = strict_player_id(ctx) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "auction_proxy_bid" => {
            // RC5A-P2-09: Reject omitted, non-finite, `< 1.0`, or `> 2^53 - 1` proxy bids.
            let max_bid = match bid_lt {
                Some(v) if v.is_finite() && (1.0..=MAX_SAFE_INT_F64).contains(&v) => {
                    v.floor() as i64
                }
                Some(_) => {
                    return err(
                        "invalid_bid",
                        "Proxy bid must be a finite amount of at least 1 LT.",
                    );
                }
                None => return err("invalid_bid", "Proxy bid amount is required."),
            };
            if let Some(lid) = lot_id.map(str::trim).filter(|s| !s.is_empty())
                && !crate::actions::economy::matches_live_lot(ctx, auction_id, lid)
            {
                return err("wrong_lot", format!("Lot '{lid}' is not currently live."));
            }
            let out = auction_proxy_bid(ctx.db, pid, auction_id, max_bid, ctx.abs_season());
            if out.ok {
                ack(
                    "auction_proxy_bid",
                    format!("proxy bid {max_bid} LT on {auction_id}"),
                )
            } else if out.reason == "already_leader" {
                err(
                    "already_leader",
                    "You are already the highest bidder on this lot.",
                )
            } else {
                let reason = out.reason.clone();
                err(&reason, reason.clone())
            }
        }
        "auction_jump_bid" => {
            let jump_pct = match bid_lt {
                Some(v) if v.is_finite() && v > 0.0 && v <= MAX_SAFE_INT_F64 => v.clamp(0.05, 1.0),
                Some(_) => return err("invalid_bid", "Jump bid must be positive and finite."),
                None => 0.15,
            };
            if let Some(lid) = lot_id.map(str::trim).filter(|s| !s.is_empty())
                && !crate::actions::economy::matches_live_lot(ctx, auction_id, lid)
            {
                return err("wrong_lot", format!("Lot '{lid}' is not currently live."));
            }
            let out = auction_jump_bid(ctx.db, pid, auction_id, jump_pct, ctx.abs_season());
            if out.ok {
                ack(
                    "auction_jump_bid",
                    format!("jump bid +{jump_pct:.2} on {auction_id}"),
                )
            } else if out.reason == "already_leader" {
                err(
                    "already_leader",
                    "You are already the highest bidder on this lot.",
                )
            } else {
                let reason = out.reason.clone();
                err(&reason, reason.clone())
            }
        }
        "skip_to_next_starred" => {
            let mut starred: Vec<String> = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.extras.get("watched_auction_lots"))
                .map(|v| match v {
                    Value::Array(arr) => arr
                        .iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect(),
                    Value::Object(map) => map
                        .iter()
                        .filter(|(_, flag)| flag.as_bool() == Some(true))
                        .map(|(k, _)| k.clone())
                        .collect(),
                    _ => Vec::new(),
                })
                .unwrap_or_default();
            if let Some(raw_lots) = lot_id.map(str::trim).filter(|s| !s.is_empty()) {
                for tok in raw_lots
                    .split([',', ';'])
                    .map(str::trim)
                    .filter(|s| !s.is_empty())
                {
                    if !starred.iter().any(|s| s == tok) {
                        starred.push(tok.to_owned());
                    }
                }
            }
            let out =
                auction_skip_to_next_starred(ctx.db, pid, auction_id, &starred, ctx.abs_season());
            if out.ok {
                ack(
                    "skip_to_next_starred",
                    format!(
                        "skipped {} lot(s) to {} on {auction_id}",
                        out.skipped_lots, out.landed_lot_id
                    ),
                )
            } else {
                let reason = out.reason.clone();
                err(&reason, reason.clone())
            }
        }
        "watch_auction" => {
            let auc_trim = auction_id.trim();
            let lot_trim = lot_id.map(str::trim).filter(|s| !s.is_empty());
            let target_key = if !auc_trim.is_empty() {
                auc_trim
            } else {
                lot_trim.unwrap_or("")
            };
            let Some(aid) = parse_prefixed_id::<AuctionId>("c", target_key) else {
                return err("unknown_auction", "unknown_auction");
            };
            if ctx.db.auctions.get(aid).is_none() {
                return err("unknown_auction", "unknown_auction");
            }
            // Per-lot star toggle when both `auction_id` and `lot_id` are set: track cleanly without flipping session watch.
            if !auc_trim.is_empty()
                && let Some(lid) = lot_trim
            {
                let star_key = format!("{auc_trim}:{lid}");
                let currently_starred = ctx
                    .db
                    .people
                    .get(pid)
                    .and_then(|p| p.extras.get("watched_auction_lots"))
                    .is_some_and(|v| match v {
                        Value::Array(arr) => arr
                            .iter()
                            .any(|x| x.as_str() == Some(&star_key) || x.as_str() == Some(lid)),
                        Value::Object(map) => map
                            .get(&star_key)
                            .or_else(|| map.get(lid))
                            .and_then(Value::as_bool)
                            .unwrap_or(false),
                        _ => false,
                    });
                let next_star = if let Some(w) = watch {
                    w
                } else if let Some(v) = bid_lt {
                    v > 0.0
                } else {
                    !currently_starred
                };
                if let Some(p) = ctx.db.people.get_mut(pid) {
                    let mut list: Vec<String> = match p.extras.get("watched_auction_lots") {
                        Some(Value::Array(arr)) => arr
                            .iter()
                            .filter_map(Value::as_str)
                            .map(str::to_owned)
                            .collect(),
                        Some(Value::Object(map)) => map
                            .iter()
                            .filter(|(_, v)| v.as_bool() == Some(true))
                            .map(|(k, _)| k.clone())
                            .collect(),
                        _ => Vec::new(),
                    };
                    list.retain(|k| k != &star_key && k != lid);
                    if next_star {
                        list.push(star_key);
                    }
                    p.extras.insert(
                        "watched_auction_lots".to_owned(),
                        Value::Array(list.into_iter().map(Value::String).collect()),
                    );
                }
                return ack(
                    "watch_auction",
                    format!("lot {lid} star={next_star} on {auc_trim}"),
                );
            }
            let watched = watch
                .or_else(|| bid_lt.map(|v| v > 0.0))
                .unwrap_or_else(|| !ctx.watched_targets.contains_key(target_key));
            crate::actions::observer::observer_watch("auction", target_key, watched, ctx)
        }
        "barter_tier1" => {
            let auc_trim = auction_id.trim();
            let (partner_raw, item_opt) = if !auc_trim.is_empty() {
                (auc_trim, lot_id.map(str::trim).filter(|s| !s.is_empty()))
            } else {
                (lot_id.map(str::trim).unwrap_or(""), None)
            };
            op_barter_tier1(pid, partner_raw, item_opt, bid_lt, ctx)
        }
        "barter_tier1_sell" => {
            let auc_trim = auction_id.trim();
            let (partner_raw, item_opt) = if !auc_trim.is_empty() {
                (auc_trim, lot_id.map(str::trim).filter(|s| !s.is_empty()))
            } else {
                (lot_id.map(str::trim).unwrap_or(""), None)
            };
            op_barter_tier1_sell(pid, partner_raw, item_opt, bid_lt, ctx)
        }
        "fence_shadow_item" => op_fence_shadow_item(pid, lot_id, ctx),
        "buy_shadow_lot" => op_buy_shadow_lot(pid, lot_id, bid_lt, ctx),
        "sell_phu_bao_collector" => op_sell_phu_bao(pid, lot_id, ctx),
        other => err(
            "unknown_auction_extra_op",
            format!("Unknown auction/economy op '{other}'."),
        ),
    }
}

/// Dispatches all `Command::WorldMiscOp` verbs.
pub fn handle_world_misc_op(
    op: &str,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    flag: Option<bool>,
    use_treasury_copay: bool,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    // IC-W16-M1-10 (`RC16-5A-35`) & `T-080`: Observer HUD watch priority, Run Until, refill dismiss & debug flags work without an embodied player.
    if op.trim() == "set_watch_star" {
        return op_set_watch_star(target_id, aux_id, ctx);
    }
    if matches!(
        op.trim(),
        "set_run_until" | "set_run_until_cap" | "clear_run_until" | "dismiss_watchlist_refill"
    ) {
        return crate::actions::observer::handle_observer_pacing_misc_op(
            op, target_id, aux_id, flag, ctx,
        );
    }
    if matches!(
        op.trim(),
        "reclaim_original_body" | "return_to_god_view" | "finalize_deferred_succession"
    ) {
        return crate::actions::observer::handle_observer_reclaim_misc_op(op, ctx);
    }
    if op.trim() == "debug_flag" {
        return op_debug_flag(target_id, aux_id, flag, ctx);
    }
    let Some(pid) = strict_player_id(ctx) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "apply_advisor_prep_preset" => {
            let raw = target_id.map(str::trim).unwrap_or("");
            let preset = if raw.is_empty() { "foreseen" } else { raw };
            let canonical_slot = match preset {
                "foreseen" | "aggressive" | "tribulation" | "boss" => "foreseen",
                "ambush" | "defensive" => "ambush",
                "default" | "balanced" | "blind" => "default",
                _ => {
                    return err(
                        "invalid_preset",
                        format!("Unknown advisor prep preset '{preset}'."),
                    );
                }
            };
            // RC5A-P2-04: Route onto live `active_diagram_preset` and drop dead `advisor_prep_preset` extra.
            *ctx.active_diagram_preset = canonical_slot.to_owned();
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.shift_remove("advisor_prep_preset");
            }
            ack(
                op,
                format!("applied advisor prep preset '{canonical_slot}'"),
            )
        }
        "set_combat_belt_pill" => {
            combat_settle::arm_combat_belt(pid, target_id.map_or("", str::trim), op, ctx)
        }
        "set_si_chosen_tag" => {
            let tag = target_id.map(str::trim).unwrap_or("");
            if tag.starts_with("__") || tag.len() > 64 {
                return err("invalid_tag", format!("Invalid chosen tag '{tag}'."));
            }
            // RC16-5A-28 (`game_session.gd:5984-5987`): setting a non-empty tag requires
            // holding Dao Way effect `"Forget the Self"` (clearing with `""` always allowed).
            if !tag.is_empty()
                && let Some(gd) = ctx.game_data
            {
                let held = ctx.db.people.get(pid).is_some_and(|p| {
                    let sh = crate::views::fight::build_full_sheet(
                        p,
                        ctx.db,
                        gd,
                        crate::views::fight::CompileGraphs {
                            dao_graph: ctx.dao_graph,
                            mastery_idx: ctx.mastery_idx,
                            way_catalog: ctx.way_catalog,
                            ..crate::views::fight::CompileGraphs::default()
                        },
                    );
                    sh.has_held_effect("Forget the Self")
                });
                if !held {
                    return err("effect_not_held", "Requires Si Đạo node 'Forget the Self'.");
                }
            }
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.si_chosen_tag = (!tag.is_empty()).then(|| tag.to_owned());
                p.extras.shift_remove("si_chosen_tag");
            }
            ack(op, format!("set si_chosen_tag='{tag}'"))
        }
        "set_dao_focus_category" => op_set_dao_focus_category(pid, target_id, ctx),
        "reorder_plain_art" => op_reorder_plain_art(pid, target_id, aux_id, ctx),
        "set_plain_art_priority" => op_set_plain_art_priority(pid, target_id, ctx),
        "set_prep_choice_preset" => op_set_prep_choice(pid, target_id, aux_id, ctx),
        "buy_sect_starter_companion" => op_buy_sect_starter_companion(pid, target_id, aux_id, ctx),
        "learn_sect_diagram" => op_learn_sect_diagram(pid, target_id, ctx),
        "pin_sovereign_priority" => op_pin_sovereign_priority(pid, target_id, aux_id, ctx),
        "use_sect_lever_petition_thien_xu" => {
            op_petition_thien_xu(pid, aux_id.or(target_id), use_treasury_copay, ctx)
        }
        "use_sect_lever_vassal" => {
            op_sect_lever_vassal(pid, target_id, aux_id, use_treasury_copay, ctx)
        }
        "use_sovereign_treasury_copay" => {
            err("deprecated_standalone_copay", "deprecated_standalone_copay")
        }
        "blink" => op_blink(pid, target_id, ctx),
        "teleport" => op_teleport(pid, target_id, ctx),
        "commission_own_great_project" => op_commission_gp(pid, target_id, aux_id, ctx),
        "toggle_great_project_access" => op_toggle_gp_access(pid, target_id, flag, ctx),
        "corroborate_discovery_clue" => op_corroborate_clue(pid, target_id, aux_id, ctx),
        "discard_discovery_clue" => op_discard_clue(target_id, ctx),
        "track_set_rumor" => op_track_set_rumor(pid, target_id, ctx),
        "search" => op_search(pid, ctx),
        "scavenge_ruin" => op_scavenge_ruin(pid, target_id, ctx),
        "enter_evergreen_tournament" => op_enter_tournament(pid, ctx),
        "challenge_for_rank" => handle_challenge_for_rank(target_id.unwrap_or(""), ctx),
        "quest_ask_work" => op_quest_ask_work(pid, target_id, ctx),
        "set_focus_rollover_opt_in" => {
            let enabled = flag.unwrap_or(true);
            if target_id.map(str::trim) == Some("once") {
                crate::actions::turn_cult::set_focus_rollover_once(enabled, ctx)
            } else {
                crate::actions::turn_cult::set_focus_rollover_opt_in(enabled, ctx)
            }
        }
        "retire_peacefully" | "end_playthrough" => err(
            "route_via_host",
            "Playthrough lifecycle commands must execute through SimHost::handle_command.",
        ),
        other => err(
            "unknown_world_misc_op",
            format!("Unknown world misc op '{other}'."),
        ),
    }
}

/// Persists Observer HUD star priority (`1` or `2`) in `w_observer_state["watchlist_stars"]`
/// without altering `sim_hash` (`IC-W16-M1-10`, `RC16-5A-35`).
fn op_set_watch_star(
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let tid = target_id.map(str::trim).unwrap_or("");
    if tid.is_empty() || tid.len() > 64 || tid.starts_with("__") {
        return err("invalid_target", "Valid watch target ID required.");
    }
    let level: i64 = match aux_id.map(str::trim).unwrap_or("") {
        "1" => 1,
        "2" => 2,
        other => {
            return err(
                "invalid_star_level",
                format!("Watch star level must be '1' or '2' (got '{other}')."),
            );
        }
    };
    let obs = ctx
        .db
        .world
        .w_observer_state
        .get_or_insert_with(Default::default);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    let mut stars = obs
        .get("watchlist_stars")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    stars.insert(tid.to_owned(), serde_json::json!(level));
    obs.insert("watchlist_stars".to_owned(), Value::Object(stars));
    crate::ticker::helpers::bump_state_revision(ctx.db);
    ack("set_watch_star", format!("set star={level} on '{tid}'"))
}

/// Persists `p.extras["dao_focus_category"]` validated against live `gd.dao_ways` categories
/// (`IC-W16-M3-01`, `RC16-5A-11`). Passing `""` clears the focus category.
fn op_set_dao_focus_category(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let cat = target_id.map(str::trim).unwrap_or("");
    if !cat.is_empty() {
        if cat.starts_with("__") || cat.len() > 64 {
            return err(
                "invalid_category",
                format!("Invalid Dao focus category '{cat}'."),
            );
        }
        if let Some(gd) = ctx.game_data
            && !gd.dao_ways.is_empty()
            && !gd.dao_ways.iter().any(|(_, _, w)| w.category == cat)
        {
            return err(
                "invalid_category",
                format!("Unknown Dao focus category '{cat}'."),
            );
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        if cat.is_empty() {
            p.extras.shift_remove("dao_focus_category");
        } else {
            p.extras.insert(
                "dao_focus_category".to_owned(),
                Value::String(cat.to_owned()),
            );
        }
    }
    ack(
        "set_dao_focus_category",
        if cat.is_empty() {
            "cleared dao_focus_category".to_owned()
        } else {
            format!("set dao_focus_category='{cat}'")
        },
    )
}

fn op_reorder_plain_art(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let art_id = target_id.map(str::trim).unwrap_or("");
    if art_id.is_empty() {
        return err("art_not_in_pool", "art_not_in_pool");
    }
    // RC16-5A-16 (`IC-W16-M3-INT-05`): validate against compiled regular combat `ArtDef.id`s
    // (NOT `p.techniques` Công Pháp IDs, which have 0 overlap with `combat_library.json["arts"]`).
    let pool_ids: Vec<String> = {
        let Some(p) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        if let Some(gd) = ctx.game_data
            && !gd.combat_arts.is_empty()
        {
            let graphs = crate::views::fight::CompileGraphs {
                dao_graph: ctx.dao_graph,
                mastery_idx: ctx.mastery_idx,
                way_catalog: ctx.way_catalog,
                ..crate::views::fight::CompileGraphs::default()
            };
            crate::views::fight::fight_compile::regular_combat_art_ids_for_person(
                p, ctx.db, gd, graphs,
            )
            .into_iter()
            .map(|(id, _)| id)
            .collect()
        } else {
            p.techniques.keys().cloned().collect()
        }
    };
    if !pool_ids.iter().any(|id| id == art_id) {
        return err("art_not_in_pool", "art_not_in_pool");
    }
    let desired_idx = aux_id.and_then(|s| s.parse::<usize>().ok()).unwrap_or(0);
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut order: Vec<String> = p
            .extras
            .get("plain_art_order")
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(Value::as_str)
                    .filter(|s| pool_ids.iter().any(|pid_s| pid_s == s))
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        for id in &pool_ids {
            if !order.iter().any(|x| x == id) {
                order.push(id.clone());
            }
        }
        order.retain(|x| x != art_id);
        let pos = desired_idx.min(order.len());
        order.insert(pos, art_id.to_owned());
        p.extras.insert(
            "plain_art_order".to_owned(),
            Value::Array(order.into_iter().map(Value::String).collect()),
        );
    }
    ack("reorder_plain_art", format!("reordered art '{art_id}'"))
}

fn op_set_plain_art_priority(
    pid: PersonId,
    target_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let raw = target_id.map(str::trim).unwrap_or("");
    let requested: Vec<String> = raw
        .split([',', ';'])
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .collect();
    if requested.is_empty() {
        return err("art_not_in_pool", "No combat arts specified.");
    }
    let pool_ids: Vec<String> = {
        let Some(p) = ctx.db.people.get(pid) else {
            return err("no_player", "character missing");
        };
        if let Some(gd) = ctx.game_data
            && !gd.combat_arts.is_empty()
        {
            let graphs = crate::views::fight::CompileGraphs {
                dao_graph: ctx.dao_graph,
                mastery_idx: ctx.mastery_idx,
                way_catalog: ctx.way_catalog,
                ..crate::views::fight::CompileGraphs::default()
            };
            crate::views::fight::fight_compile::regular_combat_art_ids_for_person(
                p, ctx.db, gd, graphs,
            )
            .into_iter()
            .map(|(id, _)| id)
            .collect()
        } else {
            p.techniques.keys().cloned().collect()
        }
    };
    let mut order: Vec<String> = Vec::new();
    for id in &requested {
        if pool_ids.iter().any(|x| x == id) && !order.iter().any(|x| x == id) {
            order.push(id.clone());
        }
    }
    if order.is_empty() {
        return err(
            "art_not_in_pool",
            "None of the specified arts are in the pool.",
        );
    }
    for id in &pool_ids {
        if !order.iter().any(|x| x == id) {
            order.push(id.clone());
        }
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras.insert(
            "plain_art_order".to_owned(),
            Value::Array(order.into_iter().map(Value::String).collect()),
        );
    }
    ack(
        "set_plain_art_priority",
        format!("set plain art priority ({} arts)", requested.len()),
    )
}

fn op_debug_flag(
    target_id: Option<&str>,
    aux_id: Option<&str>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let key = target_id.map(str::trim).unwrap_or("");
    if key.is_empty() || key.len() > 64 || key.starts_with("__") {
        return err("invalid_flag", "Valid debug flag name required.");
    }
    let mut map = ctx
        .db
        .world
        .extras
        .get("debug_flags")
        .cloned()
        .unwrap_or_default();
    let val = if let Some(b) = flag {
        Value::Bool(b)
    } else if let Some(s) = aux_id.map(str::trim).filter(|s| !s.is_empty()) {
        match s.to_ascii_lowercase().as_str() {
            "true" | "on" | "1" => Value::Bool(true),
            "false" | "off" | "0" => Value::Bool(false),
            _ => Value::String(s.to_owned()),
        }
    } else {
        let cur = map.get(key).and_then(Value::as_bool).unwrap_or(false);
        Value::Bool(!cur)
    };
    map.insert(key.to_owned(), val.clone());
    ctx.db.world.extras.insert("debug_flags".to_owned(), map);
    ack("debug_flag", format!("debug_flag {key}={val}"))
}

fn op_set_prep_choice(
    pid: PersonId,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let slot = target_id.map(str::trim).unwrap_or("");
    let forced = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.extras.get(&format!("prep_unlocked:{slot}")))
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let spec = unlocked_prep_choice(ctx, pid, slot);
    if !forced && spec.is_none() {
        return err(
            "prep_not_unlocked",
            format!("Preparation choice '{slot}' is not unlocked."),
        );
    }
    let preset = aux_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("default");
    if preset.starts_with("__") || preset.len() > 64 {
        return err("invalid_preset", format!("Invalid prep preset '{preset}'."));
    }
    let value = match spec.as_ref().filter(|_| !forced) {
        Some(sp) => match sp.parse(preset) {
            Ok(v) => v,
            Err(why) => return err("invalid_preset", format!("Choice '{slot}': {why}.")),
        },
        None => Value::String(preset.to_owned()),
    };
    if let Some(p) = ctx.db.people.get_mut(pid) {
        let mut map = p
            .prep_choice_presets
            .as_ref()
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        map.insert(slot.to_owned(), value);
        p.prep_choice_presets = Some(Value::Object(map));
        p.extras.shift_remove(&format!("prep_choice_preset:{slot}"));
    }
    ack(
        "set_prep_choice_preset",
        format!("set prep preset '{slot}'"),
    )
}

pub(super) fn relocate_owned_beasts(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    dest: sim_core::PlaceId,
) {
    let beasts: Vec<PersonId> = ctx
        .db
        .people
        .get(pid)
        .map(|p| {
            p.beasts
                .iter()
                .filter_map(|v| v.as_str().and_then(|s| s.parse::<PersonId>().ok()))
                .collect()
        })
        .unwrap_or_default();
    for bid in beasts {
        if ctx.db.people.get(bid).is_some_and(|b| b.alive) {
            let _ = ctx.db.set_person_location(bid, Some(dest));
        }
    }
}
