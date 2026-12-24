//! Periodic and player auctions (`S0_auctions`, `S7b_auctions`, Lane 3A-1).
//!
//! Mirrors `market_auctions*.gd` with strict per-lot escrow release and reserve re-check at settle.

pub mod bidding;
pub mod clearing;
mod clearing_settle;
pub mod pool;

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, PersonId, gmath};
use sim_state::{FeeLotKey, Holder, WorldDb, parse_prefixed_id};

use crate::economy::{
    cargo_capacity, cargo_weight, economy_config, is_non_fungible, is_t2_low_grade_junk,
    item_weight_unit, split_single_unit, v_appraised,
};

pub use bidding::{
    BidOutcome, Finalist, auction_bid, auction_enter, auction_jump_bid, auction_leave,
    auction_pass, auction_proxy_bid, clear_npc_only, compute_jump_bid, create_announced_auction,
    select_lot_finalists,
};
pub use clearing::{
    AuctionResolveReport, AuctionTickReport, LotSettleCtx, LotSettlement,
    auto_resolve_open_auctions, resolve_auction_npc_only, settle_lot, tick_world_season,
};
pub use pool::{
    AUCTION_OWNER_PREFIX, AuctionNewsSpec, CLAIM_OWNER_PREFIX, PENDING_REFUND_KEY,
    active_holder_and_market_sect, auction_has_player_lot, auction_owner, bid_step, claim_owner,
    effective_stagger_mod, house_reserve_of, init_sect_auction_budgets, is_scheduled_season,
    is_venue_closed, listing_fee_of, log_auction_news, next_fire_season, npc_reserve_of,
    player_reserve_max_of, refund_person_deposit, regional_bidder_pool, s_spend_paused_regions,
    sweep_dead_npc_lots,
};

/// Outcome of consigning or cancelling a player auction lot.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ConsignOutcome {
    pub ok: bool,
    pub reason: String,
    pub auction_id: String,
    pub lot_id: String,
    pub item_id: String,
    pub v_appraised: i64,
    pub reserve: i64,
    pub listing_fee: i64,
    pub refund: i64,
}

impl ConsignOutcome {
    fn fail(reason: &str) -> Self {
        Self {
            ok: false,
            reason: reason.to_owned(),
            auction_id: String::new(),
            lot_id: String::new(),
            item_id: String::new(),
            v_appraised: 0,
            reserve: 0,
            listing_fee: 0,
            refund: 0,
        }
    }
}

/// Consigns one unit (`qty == 1` atomic split) of `item_id` to an announced auction.
///
/// Enforces:
/// - `consign_max_lots = 2` pending lots per consignor
/// - `T-1` cutoff (`status == "announced" && s_abs < fire_season`)
/// - `listing_fee = max(1, floor(0.02 * v_app))`
/// - `player_reserve ∈ [listing_fee, max(listing_fee, floor(10 * v_app))]`
/// - Places `listing_fee` into `MoneyLedger::hold_fee` (`FeeLotKey("<auction_id>:<lot_id>")`)
pub fn consign_auction_item(
    db: &mut WorldDb,
    consignor_id: PersonId,
    place_id: &str,
    auction_id: &str,
    item_id: ItemId,
    player_reserve: i64,
    s_abs: i64,
) -> ConsignOutcome {
    if db.markets.is_empty() {
        return ConsignOutcome::fail("off_continent");
    }
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return ConsignOutcome::fail("unknown_auction");
    };
    let consignor_str = consignor_id.to_string();
    let max_lots = economy_config().auction.consign_max_lots.max(1);
    let (auc_place, status, fire_s, cur_lots, next_seq) = {
        let Some(auc) = db.auctions.get(aid) else {
            return ConsignOutcome::fail("unknown_auction");
        };
        let count = auc
            .lots
            .iter()
            .filter(|l| {
                l.get("consignor_id").and_then(Value::as_str) == Some(consignor_str.as_str())
                    && l.get("status").and_then(Value::as_str).unwrap_or("pending") == "pending"
            })
            .count();
        (
            auc.place_id.clone(),
            auc.status.clone(),
            auc.fire_season,
            count,
            auc._next_lot_seq.max(auc.lots.len() as i64),
        )
    };
    if auc_place != place_id {
        return ConsignOutcome::fail("wrong_place");
    }
    if status != "announced" || s_abs >= fire_s {
        return ConsignOutcome::fail("consign_closed");
    }
    if cur_lots >= max_lots {
        return ConsignOutcome::fail("consign_limit_reached");
    }

    let (owned, tier2, junk, v_app) = {
        let Some(it) = db.items.get(item_id) else {
            return ConsignOutcome::fail("item_not_found");
        };
        (
            it.owner_id.as_deref() == Some(consignor_str.as_str()),
            is_non_fungible(it),
            is_t2_low_grade_junk(it),
            v_appraised(it),
        )
    };
    if !owned {
        return ConsignOutcome::fail("not_owned");
    }
    if !tier2 {
        return ConsignOutcome::fail("not_tier2");
    }
    if junk {
        return ConsignOutcome::fail("t2_low_grade_junk");
    }

    let fee = listing_fee_of(v_app);
    let max_res = player_reserve_max_of(v_app);
    if player_reserve < fee || player_reserve > max_res {
        return ConsignOutcome::fail("invalid_reserve");
    }

    let payer = if db.ledger.player_id() == Some(consignor_id) {
        Holder::Player
    } else {
        Holder::Npc(consignor_id)
    };
    if db.ledger.balance(&payer) + 1e-9 < (fee as f64) {
        return ConsignOutcome::fail("insufficient_stones");
    }

    let lot_num = next_seq + 1;
    let lot_id = format!("lot_{lot_num}");
    let fee_key = FeeLotKey(format!("{auction_id}:{lot_id}"));
    if db.ledger.hold_fee(fee_key, &payer, fee).is_err() {
        return ConsignOutcome::fail("escrow_hold_failed");
    }

    let Some(lot_item_id) = split_single_unit(db, item_id) else {
        return ConsignOutcome::fail("split_failed");
    };
    let lot_item_str = lot_item_id.to_string();
    if let Some(it) = db.items.get_mut(lot_item_id) {
        it.consigned = Some(true);
        it.consignor_id = Some(consignor_str.clone());
        it.consigned_auction_id = Some(auction_id.to_owned());
    }
    let _ = db.set_item_owner(lot_item_id, Some(auction_owner(auction_id)));

    let consignor_sect = db
        .people
        .get(consignor_id)
        .and_then(|p| p.sect_id.clone())
        .unwrap_or_default();
    if let Some(auc) = db.auctions.get_mut(aid) {
        auc._next_lot_seq = lot_num;
        auc.lots.push(json!({
            "lot_id": lot_id,
            "item_id": lot_item_str,
            "consignor_id": consignor_str,
            "consignor_sect_id": consignor_sect,
            "source": if db.ledger.player_id() == Some(consignor_id) { "player" } else { "npc" },
            "v_appraised": v_app,
            "reserve": player_reserve,
            "listing_fee": fee,
            "reserved_listing_fee": fee,
            "escrow_held": true,
            "hammer": 0,
            "winner_id": "",
            "status": "pending",
        }));
    }

    ConsignOutcome {
        ok: true,
        reason: String::new(),
        auction_id: auction_id.to_owned(),
        lot_id,
        item_id: lot_item_str,
        v_appraised: v_app,
        reserve: player_reserve,
        listing_fee: fee,
        refund: 0,
    }
}

/// Cancels a pending consignment before the auction opens (`0` penalty, releases escrow fee).
pub fn cancel_consignment(
    db: &mut WorldDb,
    consignor_id: PersonId,
    auction_id: &str,
    item_id: &str,
) -> ConsignOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return ConsignOutcome::fail("unknown_auction");
    };
    let consignor_str = consignor_id.to_string();
    let (status, removed_lot) = {
        let Some(auc) = db.auctions.get_mut(aid) else {
            return ConsignOutcome::fail("unknown_auction");
        };
        if auc.status != "announced" {
            return ConsignOutcome::fail("auction_already_open");
        }
        let pos = auc.lots.iter().position(|l| {
            l.get("item_id").and_then(Value::as_str) == Some(item_id)
                && l.get("consignor_id").and_then(Value::as_str) == Some(consignor_str.as_str())
                && l.get("status").and_then(Value::as_str).unwrap_or("pending") == "pending"
        });
        let Some(idx) = pos else {
            return ConsignOutcome::fail("lot_not_found");
        };
        (auc.status.clone(), auc.lots.remove(idx))
    };
    let _ = status;

    let lot_id = removed_lot
        .get("lot_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let rfee = removed_lot
        .get("reserved_listing_fee")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let escrow_held = removed_lot
        .get("escrow_held")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let mut refunded = 0i64;
    if rfee > 0 {
        if escrow_held {
            let fee_key = FeeLotKey(format!("{auction_id}:{lot_id}"));
            if let Ok(hold) = db.ledger.release_fee(&fee_key) {
                refunded = hold.whole_stones;
            }
        } else {
            refunded = refund_person_deposit(db, consignor_id, rfee);
        }
    }
    if let Ok(iid) = item_id.parse::<ItemId>() {
        clear_consigned_flags(db, iid);
        let _ = db.set_item_owner(iid, Some(consignor_str));
        db.rebuild_indices();
    }

    ConsignOutcome {
        ok: true,
        reason: String::new(),
        auction_id: auction_id.to_owned(),
        lot_id,
        item_id: item_id.to_owned(),
        v_appraised: 0,
        reserve: 0,
        listing_fee: 0,
        refund: refunded,
    }
}

/// Cancels an entire `"announced"` or `"open"` auction, releasing all pending escrow fees and returning items.
pub fn cancel_auction(db: &mut WorldDb, auction_id: &str, reason: &str) -> (i64, Vec<String>) {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return (0, Vec::new());
    };
    let (place_id, lots_snapshot) = {
        let Some(auc) = db.auctions.get(aid) else {
            return (0, Vec::new());
        };
        if auc.status == "settled" || auc.status == "cancelled" {
            return (0, Vec::new());
        }
        (auc.place_id.clone(), auc.lots.clone())
    };

    let mut total_refund = 0i64;
    let mut returned = Vec::new();
    let mut updated_lots = lots_snapshot;

    for lot in &mut updated_lots {
        if lot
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
        let cid = lot
            .get("consignor_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let iid_s = lot
            .get("item_id")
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

        if rfee > 0 && !cid.is_empty() {
            if escrow_held {
                let fk = FeeLotKey(format!("{auction_id}:{lot_id}"));
                if let Ok(hold) = db.ledger.release_fee(&fk) {
                    total_refund += hold.whole_stones;
                }
            } else if let Ok(cpid) = cid.parse::<PersonId>() {
                total_refund += refund_person_deposit(db, cpid, rfee);
            }
            if let Some(obj) = lot.as_object_mut() {
                obj.insert("reserved_listing_fee".to_owned(), json!(0));
                obj.insert("escrow_held".to_owned(), json!(false));
            }
        }
        if let Ok(iid) = iid_s.parse::<ItemId>() {
            clear_consigned_flags(db, iid);
            if cid.is_empty() {
                let from_pawn = db
                    .items
                    .get(iid)
                    .and_then(|it| it.extras.get(&"pavilion_source".to_owned()))
                    .and_then(Value::as_str)
                    .is_some_and(|s| s == "pawn" || s == "pawned");
                if from_pawn {
                    let _ = db.set_item_owner(iid, Some(crate::economy::vault_owner(&place_id)));
                } else {
                    let _ = db.remove_item(iid);
                }
            } else if let Ok(cpid) = cid.parse::<PersonId>() {
                let is_player_c = db.ledger.player_id() == Some(cpid);
                let alive = db.people.get(cpid).is_some_and(|p| p.alive);
                let loc = db.people.get(cpid).and_then(|p| p.location_id.clone());
                if is_player_c {
                    let dest = if loc.as_deref() == Some(place_id.as_str()) {
                        cid.clone()
                    } else {
                        claim_owner(&place_id, &cid)
                    };
                    let _ = db.set_item_owner(iid, Some(dest));
                } else if alive {
                    let _ = db.set_item_owner(iid, Some(cid.clone()));
                } else {
                    let _ = db.set_item_owner(iid, Some(place_id.clone()));
                    if let Some(it) = db.items.get_mut(iid) {
                        it.lost = Some(true);
                    }
                }
                returned.push(iid_s);
            }
        }
        if let Some(obj) = lot.as_object_mut() {
            obj.insert("status".to_owned(), Value::String("cancelled".to_owned()));
        }
    }

    if let Some(auc) = db.auctions.get_mut(aid) {
        auc.lots = updated_lots;
        auc.status = "cancelled".to_owned();
        auc.live_state = Some(json!({}));
        auc.extras
            .insert("cancel_reason".to_owned(), Value::String(reason.to_owned()));
    }
    if !returned.is_empty() {
        db.rebuild_indices();
    }
    (total_refund, returned)
}

/// Drains deferred auction refunds queued on `person_id` into `MoneyLedger`.
pub fn reconcile_player_refunds(db: &mut WorldDb, person_id: PersonId) -> i64 {
    let delta = db
        .people
        .get_mut(person_id)
        .and_then(|p| p.extras.shift_remove(&PENDING_REFUND_KEY.to_owned()))
        .and_then(|v| v.as_i64())
        .unwrap_or(0)
        .max(0);
    if delta > 0 {
        let holder = if db.ledger.player_id() == Some(person_id) {
            Holder::Player
        } else {
            Holder::Npc(person_id)
        };
        let _ = db.ledger.mint(
            &holder,
            delta as f64,
            &sim_state::MoneyCause::Custom("auction_refund_reconcile".to_owned()),
        );
    }
    delta
}

/// Returns non-destroyed items in `person_id`'s Claim Box at `place_id`.
#[must_use]
pub fn claim_box_items(db: &WorldDb, place_id: &str, person_id: &str) -> Vec<ItemId> {
    let owner = claim_owner(place_id, person_id);
    db.items_by_owner(&owner)
        .iter()
        .copied()
        .filter(|&iid| {
            db.items.get(iid).is_some_and(|it| {
                it.extras
                    .get(&"destroyed_year".to_owned())
                    .is_none_or(Value::is_null)
            })
        })
        .collect()
}

/// Collects items from `"claim:<place_id>:<person_id>"` into inventory (respecting carry capacity).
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
        for &id in requested {
            if !avail.contains(&id) {
                return Err("item_not_in_claim_box");
            }
        }
        requested.to_vec()
    };
    let add_wt: i64 = wanted
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .map(|it| item_weight_unit(it) * gmath::floori(it.qty.unwrap_or(1.0)).max(1))
        .sum();
    if cargo_weight(db, person_id) + add_wt > cargo_capacity(db, person_id) {
        return Err("cargo_full");
    }
    for &iid in &wanted {
        let _ = db.set_item_owner(iid, Some(person_key.clone()));
    }
    Ok(wanted)
}

/// Pre-detach / pre-death cleanup: cancels all pending consigned lots and sweeps Claim Boxes.
///
/// MUST be called strictly BEFORE `db.ledger.migrate_player(...)`!
pub fn cleanup_for_detach(db: &mut WorldDb, person_id: PersonId) -> i64 {
    let mut refunded = reconcile_player_refunds(db, person_id);
    let pid_str = person_id.to_string();
    let auc_ids: Vec<AuctionId> = db
        .auctions
        .iter()
        .filter(|(_, a)| a.status == "announced" || a.status == "open")
        .map(|(id, _)| id)
        .collect();
    for aid in auc_ids {
        let (auc_id_str, lots) = match db.auctions.get(aid) {
            Some(a) => (a.id.clone(), a.lots.clone()),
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
                    if let Ok(hold) = db.ledger.release_fee(&fk) {
                        refunded += hold.whole_stones;
                    }
                } else {
                    refunded += refund_person_deposit(db, person_id, rfee);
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
    db.rebuild_indices();
    refunded
}

pub(crate) fn clear_consigned_flags(db: &mut WorldDb, iid: ItemId) {
    if let Some(it) = db.items.get_mut(iid) {
        it.consigned = None;
        it.consignor_id = None;
        it.consigned_auction_id = None;
    }
}
