//! Bulk low-grade T2 junk Pavilion Desk pawn handler (`T-051`, `RC-W6AR5-05`).

use serde_json::Value;
use sim_api::Reply;
use sim_core::ItemId;
use sim_state::{Holder, MarketKey};
use sim_world::economy::market_eval::{is_t2_low_grade_junk, pawn_offer_raw};
use sim_world::economy::outbound::{is_forbidden_manual_here, protected_item_ids};
use sim_world::economy::pavilion::pawn_item_desk;
use sim_world::economy::{economy_config, market_access_check};

use super::economy_herbs::is_player_at;
use super::resolve_market_place;
use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::character::market_for_place_readonly;
use crate::views::{equipped_slot_map, resolve_person_id};

/// Pawns all eligible unequipped low-grade T2 junk items (or an explicit validated subset)
/// atomically at the active player's current Pavilion Desk (`T-051`, `RC-W6AR5-05`).
pub fn pawn_junk_bulk(
    market_id: &str,
    item_ids: Option<&[String]>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(place_id) = resolve_market_place(ctx, pid, market_id) else {
        return err("no_market", "no_market");
    };
    if !is_player_at(ctx, pid, &place_id) {
        return err(
            "not_at_market",
            "You must be at the Pavilion Desk here to bulk-pawn junk items.",
        );
    }
    if let Err(r) = crate::actions::dao::check_righteous_sect_trade_for_place(pid, &place_id, ctx) {
        return *r;
    }
    let Some(person_snap) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let access = market_access_check(ctx.db, &place_id, person_snap.sect_id.as_deref());
    if !access.ok {
        return err(&access.reason, &access.reason);
    }
    let Some((mkey, msid)) = market_for_place_readonly(ctx.db, &place_id) else {
        return err("no_market", "no_market");
    };

    let p_str = pid.to_string();
    let eq_ids: Vec<String> = equipped_slot_map(&person_snap).values().cloned().collect();
    let protected = protected_item_ids(&person_snap);
    let is_base_junk = |it: &sim_data::ItemRecord| -> bool {
        it.owner_id.as_deref() == Some(p_str.as_str())
            && it.qty.unwrap_or(1.0) > 0.0
            && it.lost != Some(true)
            && it.bound != Some(true)
            && it.reserved != Some(true)
            && it.consigned != Some(true)
            && it.extras.get("destroyed_year").is_none_or(Value::is_null)
            && !eq_ids.iter().any(|id| id == &it.id)
            && !protected.iter().any(|id| id == &it.id)
            && is_t2_low_grade_junk(it)
    };

    let mut candidates: Vec<ItemId> = Vec::new();
    if let Some(explicit) = item_ids.filter(|ids| !ids.is_empty()) {
        for raw in explicit {
            let Some(iid) = parse_item_id(raw) else {
                return err("invalid_item", format!("Invalid item ID '{raw}'."));
            };
            if candidates.contains(&iid) {
                continue;
            }
            let Some(it) = ctx.db.items.get(iid) else {
                return err("not_owned", format!("Item '{raw}' not found."));
            };
            if is_forbidden_manual_here(ctx.db, it, &place_id) {
                return err(
                    "forbidden_sect_manual",
                    "Cannot pawn this sect's own stamped item inside its territory.",
                );
            }
            if !is_base_junk(it) {
                return err(
                    "not_junk",
                    format!("Item '{raw}' is not an eligible unequipped low-grade junk item."),
                );
            }
            candidates.push(iid);
        }
    } else {
        candidates = ctx
            .db
            .items_by_owner(&p_str)
            .iter()
            .copied()
            .filter(|&iid| {
                ctx.db.items.get(iid).is_some_and(|it| {
                    is_base_junk(it) && !is_forbidden_manual_here(ctx.db, it, &place_id)
                })
            })
            .collect();
        candidates.sort_by_key(|id| id.as_u32());
    }

    if candidates.is_empty() {
        return err(
            "no_junk_to_pawn",
            "No eligible low-grade junk items available to pawn.",
        );
    }

    // Atomic upfront preflight for seasonal pawn cap and market pool headroom (`pavilion.rs:150-175`).
    let total_offer: i64 = candidates
        .iter()
        .filter_map(|&iid| ctx.db.items.get(iid))
        .map(|it| {
            let s_owner = it
                .extras
                .get("sect_owner_id")
                .and_then(Value::as_str)
                .unwrap_or("");
            let forb_out = !s_owner.is_empty() && !is_forbidden_manual_here(ctx.db, it, &place_id);
            pawn_offer_raw(it, forb_out).max(0)
        })
        .sum();
    if total_offer <= 0 {
        return err("spent_item", "Selected junk items have no pawn value.");
    }
    let cfg = economy_config();
    let pool_key = MarketKey(msid);
    let pool_bal = ctx.db.ledger.balance(&Holder::Pool(pool_key.clone()));
    let floor = ctx.db.ledger.pool_reserve_floor(&pool_key).max(0.0);
    let (pool_start, paid_season) = ctx.db.markets.get(&mkey).map_or((pool_bal, 0.0), |m| {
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
    let cap_rem = (season_cap - paid_season).max(0.0);
    if cap_rem < 1.0 {
        return err("pawn_cap_exhausted", "pawn_cap_exhausted");
    }
    let spendable = (pool_bal - floor).max(0.0);
    if (total_offer as f64) > cap_rem + 1e-9 || (total_offer as f64) > spendable + 1e-9 {
        return err("pool_shortfall", "pool_shortfall");
    }

    let mut pawned_count = 0_u32;
    let mut skipped_count = 0_u32;
    let mut total_stones = 0_i64;
    let mut last_err = String::new();
    for iid in candidates {
        let out = pawn_item_desk(ctx.db, pid, &place_id, iid, ctx.year, ctx.season);
        if out.ok {
            pawned_count = pawned_count.saturating_add(1);
            total_stones = total_stones.saturating_add(out.total_stones);
        } else {
            skipped_count = skipped_count.saturating_add(1);
            last_err = out.reason;
        }
    }
    if pawned_count == 0 {
        let code = if last_err.is_empty() {
            "pawn_failed"
        } else {
            last_err.as_str()
        };
        return err(code, code);
    }
    ack(
        "pawn_junk_bulk",
        format!(
            "pawned {pawned_count} junk item(s) for {total_stones} LT (skipped {skipped_count})"
        ),
    )
}
