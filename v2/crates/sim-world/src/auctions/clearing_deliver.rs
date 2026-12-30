//! Post-clearing auction payment legs, rollback, item delivery, and lot-result recording.
//!
//! Extracted from `clearing_settle.rs` to keep every module well below the 780 LOC cap.

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, PersonId, SectId, gmath};
use sim_state::{FeeLotKey, Holder, MoneyCause, WorldDb};

use crate::economy::{
    ManualLeakSpec, arm_manual_leak, cargo_capacity, cargo_weight, item_stack_weight, market_id,
};

use super::clear_consigned_flags;
use super::clearing::{self, LotSettlement};
use super::pool::{self, CLAIM_OWNER_PREFIX, claim_owner};
use super::reconcile_player_refunds;

pub(super) fn pay_holder_to(
    db: &mut WorldDb,
    from: Option<&Holder>,
    to: Option<&Holder>,
    amount: i64,
    cause: &str,
) -> f64 {
    if amount <= 0 {
        return 0.0;
    }
    let Some(f) = from else {
        return 0.0;
    };
    match to {
        None => db
            .ledger
            .burn(
                f,
                amount as f64,
                &MoneyCause::Custom("auction_fee_lost".to_owned()),
            )
            .unwrap_or(0.0),
        Some(t) if f == t => 0.0,
        Some(t) => db
            .ledger
            .transfer(f, t, amount as f64, &MoneyCause::Moved(cause.to_owned()))
            .unwrap_or(0.0),
    }
}

pub(super) fn credit_sect_fee(
    db: &mut WorldDb,
    fee_target: Option<&Holder>,
    holder_id: &str,
    amt: f64,
) {
    if amt <= 0.0 {
        return;
    }
    if matches!(fee_target, Some(Holder::Sect(_)))
        && let Ok(sid) = holder_id.parse::<SectId>()
        && let Some(s) = db.sects.get_mut(sid)
    {
        s.auction_fee_income = Some(s.auction_fee_income.unwrap_or(0.0) + amt);
    }
}

pub(super) fn handle_unsold_item(
    db: &mut WorldDb,
    place_id: &str,
    item_id_s: &str,
    consignor_s: &str,
    is_player_consignor: bool,
    player_present: bool,
    player_id: Option<PersonId>,
) -> String {
    let Ok(iid) = item_id_s.parse::<ItemId>() else {
        return "removed".to_owned();
    };
    if db.items.get(iid).is_none() {
        return "removed".to_owned();
    }
    clear_consigned_flags(db, iid);
    if consignor_s.is_empty() {
        let is_pawn = db
            .items
            .get(iid)
            .and_then(|it| it.extras.get("pavilion_source"))
            .and_then(Value::as_str)
            .is_some_and(|s| s == "pawn" || s == "pawned");
        if is_pawn {
            if let Some(it) = db.items.get_mut(iid) {
                let prev = it
                    .extras
                    .get("auction_unsold_count")
                    .and_then(Value::as_i64)
                    .unwrap_or(0);
                it.extras
                    .insert("auction_unsold_count".to_owned(), json!(prev + 1));
            }
            let _ = db.set_item_owner(iid, Some(crate::economy::vault_owner(place_id)));
            return "vault".to_owned();
        }
        let _ = db.remove_item(iid);
        return "removed".to_owned();
    }
    if is_player_consignor && let Some(pid) = player_id {
        return deliver_to_player(db, pid, place_id, iid, player_present);
    }
    let alive = consignor_s
        .parse::<PersonId>()
        .ok()
        .and_then(|p| db.people.get(p))
        .is_some_and(|p| p.alive);
    if alive {
        let _ = db.set_item_owner(iid, Some(consignor_s.to_owned()));
        "npc_inventory".to_owned()
    } else {
        let _ = db.set_item_owner(iid, Some(place_id.to_owned()));
        if let Some(it) = db.items.get_mut(iid) {
            it.lost = Some(true);
        }
        "lost".to_owned()
    }
}

pub(super) struct SoldItemCtx<'a> {
    pub(super) place_id: &'a str,
    pub(super) item_id_s: &'a str,
    pub(super) consignor_s: &'a str,
    pub(super) winner_id: &'a str,
    pub(super) market_sect_id: &'a str,
    pub(super) s_abs: i64,
    pub(super) is_player_winner: bool,
    pub(super) player_id: Option<PersonId>,
    pub(super) player_present: bool,
}

pub(super) fn handle_sold_item(db: &mut WorldDb, ctx: &SoldItemCtx<'_>) -> String {
    let Ok(iid) = ctx.item_id_s.parse::<ItemId>() else {
        return "npc_inventory".to_owned();
    };
    clear_consigned_flags(db, iid);
    let (sect_owner_id, item_name) = match db.items.get_mut(iid) {
        Some(it) => {
            it.auction_bought_s = Some(ctx.s_abs);
            if it.kind.as_deref() == Some("cong_phap") {
                it.market_bought = Some(true);
            }
            if !ctx.market_sect_id.is_empty() {
                it.origin_market = Some(market_id(ctx.market_sect_id));
            }
            (
                it.extras
                    .get("sect_owner_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                it.name.clone().unwrap_or_else(|| it.id.clone()),
            )
        }
        None => return "npc_inventory".to_owned(),
    };
    let is_forb_here = db
        .items
        .get(iid)
        .is_some_and(|it| crate::economy::outbound::is_forbidden_manual_here(db, it, ctx.place_id));
    if !sect_owner_id.is_empty() && !is_forb_here && !ctx.consignor_s.is_empty() {
        arm_manual_leak(
            db,
            &ManualLeakSpec {
                sect_owner_id: &sect_owner_id,
                seller_id: ctx.consignor_s,
                buyer_id: ctx.winner_id,
                place_id: ctx.place_id,
                item_id: ctx.item_id_s,
                item_name: &item_name,
                year: ctx.s_abs.div_euclid(4) as i32,
                season: gmath::posmod(ctx.s_abs, 4) as u32,
                channel: "auction",
            },
        );
    }
    if ctx.is_player_winner
        && let Some(pid) = ctx.player_id
    {
        return deliver_to_player(db, pid, ctx.place_id, iid, ctx.player_present);
    }
    let _ = db.set_item_owner(iid, Some(ctx.winner_id.to_owned()));
    if let Ok(w_pid) = ctx.winner_id.parse::<PersonId>() {
        super::pool_visitors::maybe_auto_equip_npc_item(db, w_pid, iid);
        // T-073: Feed NPC auction acquisitions of cultivation/treasure lots into S2 catalyst.
        if let Some(it) = db.items.get(iid) {
            let kind = it.kind.as_deref().unwrap_or("");
            let rarity = it.rarity.unwrap_or(0);
            let is_named = it.named.as_deref().is_some_and(|s| !s.is_empty());
            if matches!(
                kind,
                "pill" | "cong_phap" | "manual" | "artifact" | "treasure"
            ) || rarity >= 2
                || is_named
            {
                let bonus = if is_named || rarity >= 3 {
                    0.14
                } else if kind == "pill" || kind == "cong_phap" || kind == "manual" {
                    0.10
                } else {
                    0.07
                };
                let _ = crate::demographics::grant_breakthrough_catalyst(
                    db,
                    w_pid,
                    bonus,
                    10.0,
                    10,
                    "auction_win",
                );
            }
        }
    }
    "npc_inventory".to_owned()
}

pub(super) fn deliver_to_player(
    db: &mut WorldDb,
    pid: PersonId,
    place_id: &str,
    iid: ItemId,
    present: bool,
) -> String {
    let wt = db.items.get(iid).map_or(0, item_stack_weight);
    let fits = present && (wt == 0 || cargo_weight(db, pid) + wt <= cargo_capacity(db, pid));
    let pid_s = pid.to_string();
    if fits {
        let _ = db.set_item_owner(iid, Some(pid_s));
        "inventory".to_owned()
    } else {
        let _ = db.set_item_owner(iid, Some(claim_owner(place_id, &pid_s)));
        "claim_box".to_owned()
    }
}

pub(super) fn record_lot_result(
    db: &mut WorldDb,
    aid: AuctionId,
    lot_idx: usize,
    res: &LotSettlement,
) {
    if let Some(auc) = db.auctions.get_mut(aid) {
        if let Some(obj) = auc.lots.get_mut(lot_idx).and_then(Value::as_object_mut) {
            obj.insert("status".to_owned(), Value::String(res.status.clone()));
            obj.insert("hammer".to_owned(), json!(res.hammer));
            obj.insert("winner_id".to_owned(), Value::String(res.winner_id.clone()));
            obj.insert("fee_eff".to_owned(), json!(res.fee_eff));
            obj.insert("seller_net".to_owned(), json!(res.seller_net));
            obj.insert("p_part".to_owned(), json!(res.p_part));
            obj.insert("s_part".to_owned(), json!(res.s_part));
            obj.insert("legs".to_owned(), json!(res.legs));
            obj.insert("delivery".to_owned(), Value::String(res.delivery.clone()));
        }
        auc.resolved_lots.push(json!({
            "lot_id": res.lot_id,
            "item_id": res.item_id,
            "status": res.status,
            "hammer": res.hammer,
            "fee_eff": res.fee_eff,
            "seller_net": res.seller_net,
            "legs": res.legs,
            "winner_id": res.winner_id,
            "delivery": res.delivery,
        }));
    }
}

/// Returns non-destroyed items in `person_id`'s Claim Box at `place_id`.
#[must_use]
pub fn claim_box_items(db: &WorldDb, place_id: &str, person_id: &str) -> Vec<ItemId> {
    let owner = claim_owner(place_id, person_id);
    db.items_by_owner(&owner)
        .iter()
        .copied()
        .filter(|&iid| {
            db.items
                .get(iid)
                .is_some_and(|it| it.extras.get("destroyed_year").is_none_or(Value::is_null))
        })
        .collect()
}

/// Collects items from `"claim:<place_id>:<person_id>"` into inventory (respecting carry capacity;
/// skips cargo cap when `add_wt == 0`, `RC6-03-P3-01`).
pub fn collect_claim_box(
    db: &mut WorldDb,
    person_id: PersonId,
    place_id: &str,
    requested: &[ItemId],
) -> Result<Vec<ItemId>, &'static str> {
    let loc = db
        .people
        .get(person_id)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    if loc != place_id {
        return Err("wrong_place");
    }
    let person_key = person_id.to_string();
    let avail = claim_box_items(db, place_id, &person_key);
    if avail.is_empty() {
        return Err("claim_box_empty");
    }
    let wanted: Vec<ItemId> = if requested.is_empty() {
        avail
    } else {
        let mut dedup: Vec<ItemId> = Vec::with_capacity(requested.len());
        for &id in requested {
            if !avail.contains(&id) {
                return Err("item_not_in_claim_box");
            }
            if !dedup.contains(&id) {
                dedup.push(id);
            }
        }
        dedup
    };
    let add_wt: i64 = wanted
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .map(item_stack_weight)
        .sum();
    if add_wt > 0 && cargo_weight(db, person_id) + add_wt > cargo_capacity(db, person_id) {
        return Err("cargo_full");
    }
    for &iid in &wanted {
        let _ = db.set_item_owner(iid, Some(person_key.clone()));
    }
    Ok(wanted)
}

fn current_clock_abs_season(db: &WorldDb) -> Option<i64> {
    let clk = db.world.w_clock.as_ref()?;
    let year = clk.get("year").and_then(Value::as_i64);
    let season_i = clk.get("season_i").and_then(Value::as_i64);
    let season = clk.get("season").and_then(Value::as_i64);
    match (season, season_i, year) {
        (Some(s), Some(_), Some(y)) if s < 4 && y > 0 => Some(y * 4 + s.clamp(0, 3)),
        (Some(s), Some(_), _) => Some(s.max(0)),
        (Some(s), None, _) if s >= 4 => Some(s.max(0)),
        (Some(s), None, Some(y)) => Some(y * 4 + s.clamp(0, 3)),
        (Some(s), None, None) => Some(s.max(0)),
        (None, Some(si), Some(y)) => Some(y * 4 + si.clamp(0, 3)),
        (None, Some(si), None) => Some(si.max(0)),
        _ => None,
    }
}

/// Pre-detach / pre-death cleanup: cancels all pending consigned lots and sweeps Claim Boxes.
///
/// MUST be called strictly BEFORE `db.ledger.migrate_player(...)`!
pub fn cleanup_for_detach(db: &mut WorldDb, person_id: PersonId) -> i64 {
    let mut refunded = reconcile_player_refunds(db, person_id);
    let pid_str = person_id.to_string();
    // `RC15-3A-P0-01` (`IC-W15-M2-03`): resolve active live auctions ONLY when detaching the player,
    // never on unrelated non-player NPC death, and stamp current `w_clock` `abs_season`.
    let is_detaching_player = db.ledger.player_id() == Some(person_id)
        || db.people.get(person_id).is_some_and(|p| p.is_player);
    if is_detaching_player {
        let clock_s_abs = current_clock_abs_season(db);
        let mut active_open: Vec<(String, AuctionId, i64)> = db
            .auctions
            .iter()
            .filter(|(_, a)| {
                a.status == "open"
                    && a.live_state
                        .as_ref()
                        .and_then(|ls| ls.get("active"))
                        .and_then(Value::as_bool)
                        .unwrap_or(false)
            })
            .map(|(id, a)| (a.id.clone(), id, a.fire_season))
            .collect();
        active_open.sort_by(|a, b| a.0.cmp(&b.0));
        for (_, aid, fire_s) in active_open {
            let s_abs = clock_s_abs.unwrap_or(fire_s);
            let _ = clearing::resolve_auction_npc_only(db, aid, s_abs, Some(person_id), false);
        }
    }

    let auc_ids: Vec<AuctionId> = db
        .auctions
        .iter()
        .filter(|(_, a)| a.status == "announced" || a.status == "open")
        .map(|(id, _)| id)
        .collect();
    for aid in auc_ids {
        let (auc_id_str, market_sid, holder_sid, lots) = match db.auctions.get(aid) {
            Some(a) => (
                a.id.clone(),
                a.market_sect_id.clone(),
                a.holder_sect_id.clone(),
                a.lots.clone(),
            ),
            None => continue,
        };
        let mut updated = lots;
        let mut changed = false;
        for lot in &mut updated {
            if lot.get("consignor_id").and_then(Value::as_str) != Some(pid_str.as_str())
                || lot
                    .get("status")
                    .and_then(Value::as_str)
                    .unwrap_or("pending")
                    != "pending"
            {
                continue;
            }
            let lot_id = lot
                .get("lot_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            let rfee = lot
                .get("reserved_listing_fee")
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let escrow_held = lot
                .get("escrow_held")
                .and_then(Value::as_bool)
                .unwrap_or(false);
            if rfee > 0 {
                if escrow_held {
                    let fk = FeeLotKey(format!("{auc_id_str}:{lot_id}"));
                    let Ok(hold) = db.ledger.release_fee(&fk) else {
                        continue;
                    };
                    refunded += hold.whole_stones;
                } else {
                    refunded += pool::refund_person_deposit_scoped(
                        db,
                        person_id,
                        rfee,
                        &market_sid,
                        &holder_sid,
                    );
                }
            }
            if let Some(iid_s) = lot.get("item_id").and_then(Value::as_str)
                && let Ok(iid) = iid_s.parse::<ItemId>()
            {
                clear_consigned_flags(db, iid);
                let _ = db.set_item_owner(iid, Some(pid_str.clone()));
            }
            if let Some(obj) = lot.as_object_mut() {
                obj.insert("reserved_listing_fee".to_owned(), json!(0));
                obj.insert("escrow_held".to_owned(), json!(false));
                obj.insert("status".to_owned(), Value::String("cancelled".to_owned()));
            }
            changed = true;
        }
        if changed && let Some(auc) = db.auctions.get_mut(aid) {
            auc.lots = updated;
        }
    }

    // Sweep all `"claim:*:<person_id>"` items back to `person_id`.
    let suffix = format!(":{pid_str}");
    let claim_items: Vec<ItemId> = db
        .items
        .iter()
        .filter(|(_, it)| {
            it.owner_id
                .as_deref()
                .is_some_and(|o| o.starts_with(CLAIM_OWNER_PREFIX) && o.ends_with(&suffix))
        })
        .map(|(id, _)| id)
        .collect();
    for iid in claim_items {
        let _ = db.set_item_owner(iid, Some(pid_str.clone()));
    }
    refunded += reconcile_player_refunds(db, person_id);
    refunded
}
