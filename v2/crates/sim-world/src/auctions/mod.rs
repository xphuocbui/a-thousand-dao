//! Periodic and player auctions (`S0_auctions`, `S7b_auctions`, Lane 3A-1).
//!
//! Mirrors `market_auctions*.gd` with strict per-lot escrow release and reserve re-check at settle.

pub mod bidding;
mod bidding_lots;
mod bidding_wtp;
pub mod clearing;
mod clearing_deliver;
mod clearing_settle;
mod house_lots;
pub mod pool;
mod pool_refund;
pub(crate) mod pool_visitors;

use serde_json::{Value, json};
use sim_core::{AuctionId, ItemId, PersonId};
use sim_state::{FeeLotKey, Holder, WorldDb, parse_prefixed_id};

use crate::economy::{
    economy_config, is_non_fungible, is_t2_low_grade_junk, split_single_unit, v_appraised,
};

pub use bidding::{
    BidOutcome, Finalist, auction_bid, auction_enter, auction_jump_bid, auction_leave,
    auction_pass, auction_proxy_bid, clear_npc_only, compute_jump_bid, create_announced_auction,
    select_lot_finalists,
};
pub use bidding_lots::{SkipStarredOutcome, auction_skip_to_next_starred};
pub use clearing::{
    AuctionResolveReport, AuctionTickReport, LotSettleCtx, LotSettlement,
    auto_resolve_open_auctions, resolve_auction_npc_only, settle_lot, tick_world_season,
};
pub use clearing_deliver::{claim_box_items, cleanup_for_detach, collect_claim_box};
pub use pool::{
    AUCTION_OWNER_PREFIX, AuctionNewsSpec, CLAIM_OWNER_PREFIX, PENDING_REFUND_KEY,
    active_holder_and_market_sect, auction_has_player_lot, auction_owner, bid_step, claim_owner,
    effective_stagger_mod, grand_venue_cfg_for_place, grand_venue_for_place, house_reserve_of,
    init_sect_auction_budgets, is_grand_venue_place, is_grand_venue_scheduled_season,
    is_scheduled_season, is_venue_closed, listing_fee_of, log_auction_news, next_fire_season,
    npc_reserve_of, player_reserve_max_of, refund_person_deposit, regional_bidder_pool,
    s_spend_paused_regions, sweep_dead_npc_lots,
};
pub use pool_visitors::great_seat_bidder_pool;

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
    let Some(auc_place_id) = db.auctions.get(aid).map(|a| a.place_id.clone()) else {
        return ConsignOutcome::fail("unknown_auction");
    };
    let Some((alive, loc_ok)) = db.people.get(consignor_id).map(|p| {
        (
            p.alive,
            p.location_id.as_deref() == Some(auc_place_id.as_str()),
        )
    }) else {
        return ConsignOutcome::fail("no_player");
    };
    if !alive {
        return ConsignOutcome::fail("dead");
    }
    if !loc_ok {
        return ConsignOutcome::fail("wrong_place");
    }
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

    if let Err(reason) =
        crate::economy::validate_outbound_item(db, consignor_id, place_id, item_id, true)
    {
        return ConsignOutcome::fail(&reason);
    }
    let (tier2, junk, v_app) = {
        let Some(it) = db.items.get(item_id) else {
            return ConsignOutcome::fail("item_not_found");
        };
        (
            is_non_fungible(it),
            is_t2_low_grade_junk(it),
            v_appraised(it),
        )
    };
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

    // Split strictly BEFORE calling `hold_fee` so split failure never locks consignor escrow!
    let Some(lot_item_id) = split_single_unit(db, item_id) else {
        return ConsignOutcome::fail("split_failed");
    };
    let lot_num = next_seq + 1;
    let lot_id = format!("lot_{lot_num}");
    let fee_key = FeeLotKey(format!("{auction_id}:{lot_id}"));
    if db.ledger.hold_fee(fee_key, &payer, fee).is_err() {
        if lot_item_id != item_id {
            let _ = db.remove_item(lot_item_id);
            if let Some(orig) = db.items.get_mut(item_id) {
                orig.qty = Some(orig.qty.unwrap_or(1.0) + 1.0);
            }
        }
        return ConsignOutcome::fail("escrow_hold_failed");
    }
    let lot_item_str = lot_item_id.to_string();
    if lot_item_id == item_id {
        crate::economy::release_outbound_refs(db, consignor_id, lot_item_id);
        crate::economy::outbound::refund_departed_item_tree(db, consignor_id, lot_item_id);
    }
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
///
/// Matches the 4th argument against either `lot["item_id"]` (matching v1) or `lot["lot_id"]`
/// so both item-keyed and lot-keyed callers work cleanly.
pub fn cancel_consignment(
    db: &mut WorldDb,
    consignor_id: PersonId,
    auction_id: &str,
    item_or_lot_id: &str,
) -> ConsignOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return ConsignOutcome::fail("unknown_auction");
    };
    let Some(auc_place_id) = db.auctions.get(aid).map(|a| a.place_id.clone()) else {
        return ConsignOutcome::fail("unknown_auction");
    };
    let Some((alive, loc_ok)) = db.people.get(consignor_id).map(|p| {
        (
            p.alive,
            p.location_id.as_deref() == Some(auc_place_id.as_str()),
        )
    }) else {
        return ConsignOutcome::fail("no_player");
    };
    if !alive {
        return ConsignOutcome::fail("dead");
    }
    if !loc_ok {
        return ConsignOutcome::fail("wrong_place");
    }
    let consignor_str = consignor_id.to_string();
    let removed_lot = {
        let Some(auc) = db.auctions.get_mut(aid) else {
            return ConsignOutcome::fail("unknown_auction");
        };
        if auc.status != "announced" {
            return ConsignOutcome::fail("auction_already_open");
        }
        let m_sid = auc.market_sect_id.clone();
        let h_sid = auc.holder_sect_id.clone();
        let pos = auc.lots.iter().position(|l| {
            let matches_key = l.get("item_id").and_then(Value::as_str) == Some(item_or_lot_id)
                || l.get("lot_id").and_then(Value::as_str) == Some(item_or_lot_id);
            matches_key
                && l.get("consignor_id").and_then(Value::as_str) == Some(consignor_str.as_str())
                && l.get("status").and_then(Value::as_str).unwrap_or("pending") == "pending"
        });
        let Some(idx) = pos else {
            return ConsignOutcome::fail("lot_not_found");
        };
        let lot = auc.lots[idx].clone();
        let rfee = lot
            .get("reserved_listing_fee")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let escrow_held = lot
            .get("escrow_held")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        let lot_id = lot
            .get("lot_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if rfee > 0 && escrow_held {
            let fee_key = FeeLotKey(format!("{auction_id}:{lot_id}"));
            let Ok(hold) = db.ledger.release_fee(&fee_key) else {
                return ConsignOutcome::fail("escrow_release_failed");
            };
            if let Some(auc_m) = db.auctions.get_mut(aid) {
                auc_m.lots.remove(idx);
            }
            (lot, hold.whole_stones, m_sid, h_sid)
        } else {
            if let Some(auc_m) = db.auctions.get_mut(aid) {
                auc_m.lots.remove(idx);
            }
            (lot, 0, m_sid, h_sid)
        }
    };
    let (removed_lot, escrow_refunded, market_sid, holder_sid) = removed_lot;

    let lot_id = removed_lot
        .get("lot_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let actual_item_id = removed_lot
        .get("item_id")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(item_or_lot_id)
        .to_owned();
    let rfee = removed_lot
        .get("reserved_listing_fee")
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let escrow_held = removed_lot
        .get("escrow_held")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let refunded = if rfee > 0 && escrow_held {
        escrow_refunded
    } else if rfee > 0 {
        pool::refund_person_deposit_scoped(db, consignor_id, rfee, &market_sid, &holder_sid)
    } else {
        0
    };
    if let Ok(iid) = actual_item_id.parse::<ItemId>() {
        clear_consigned_flags(db, iid);
        let _ = db.set_item_owner(iid, Some(consignor_str));
    }

    ConsignOutcome {
        ok: true,
        reason: String::new(),
        auction_id: auction_id.to_owned(),
        lot_id,
        item_id: actual_item_id,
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
    let (place_id, market_sid, holder_sid, lots_snapshot) = {
        let Some(auc) = db.auctions.get(aid) else {
            return (0, Vec::new());
        };
        if auc.status == "settled" || auc.status == "cancelled" {
            return (0, Vec::new());
        }
        (
            auc.place_id.clone(),
            auc.market_sect_id.clone(),
            auc.holder_sect_id.clone(),
            auc.lots.clone(),
        )
    };

    let mut total_refund = 0i64;
    let mut returned = Vec::new();
    let mut updated_lots = lots_snapshot;

    // Phase 1 (`RC6-03-P2-19`): pre-validate non-escrow consignors and atomically release ALL
    // escrow holds BEFORE mutating any lot or item; roll back earlier releases if any fails.
    for lot in &updated_lots {
        if lot
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("pending")
            != "pending"
        {
            continue;
        }
        let cid = lot
            .get("consignor_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let rfee = lot
            .get("reserved_listing_fee")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let escrow_held = lot
            .get("escrow_held")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if rfee > 0 && !cid.is_empty() && !escrow_held && cid.parse::<PersonId>().is_err() {
            return (0, Vec::new());
        }
    }

    let mut released_escrows: Vec<(FeeLotKey, String, i64)> = Vec::new();
    for lot in &updated_lots {
        if lot
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("pending")
            != "pending"
        {
            continue;
        }
        let cid = lot
            .get("consignor_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        let rfee = lot
            .get("reserved_listing_fee")
            .and_then(Value::as_i64)
            .unwrap_or(0);
        let escrow_held = lot
            .get("escrow_held")
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if rfee > 0 && !cid.is_empty() && escrow_held {
            let lot_id = lot.get("lot_id").and_then(Value::as_str).unwrap_or("");
            let fk = FeeLotKey(format!("{auction_id}:{lot_id}"));
            match db.ledger.release_fee(&fk) {
                Ok(hold) => {
                    released_escrows.push((fk, hold.payer, hold.whole_stones));
                }
                Err(_) => {
                    for (rb_fk, rb_payer, rb_amt) in released_escrows.into_iter().rev() {
                        let holder = if rb_payer == "player" {
                            Some(Holder::Player)
                        } else {
                            rb_payer.parse::<PersonId>().ok().map(Holder::Npc)
                        };
                        if let Some(h) = holder {
                            let _ = db.ledger.hold_fee(rb_fk, &h, rb_amt);
                        }
                    }
                    return (0, Vec::new());
                }
            }
        }
    }
    for (_, payer, amt) in released_escrows {
        if payer == "player" {
            total_refund += amt;
        } else if let Ok(pid) = payer.parse::<PersonId>() {
            if db.ledger.player_id() == Some(pid) || db.people.get(pid).is_some_and(|p| p.alive) {
                total_refund += amt;
            } else {
                pool::settle_dead_npc_balance_if_needed(db, pid);
            }
        } else {
            total_refund += amt;
        }
    }

    // Phase 2: all escrows released cleanly — apply non-escrow refunds, item returns & lot cancels.
    for lot in &mut updated_lots {
        if lot
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("pending")
            != "pending"
        {
            continue;
        }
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
            if !escrow_held && let Ok(cpid) = cid.parse::<PersonId>() {
                total_refund +=
                    pool::refund_person_deposit_scoped(db, cpid, rfee, &market_sid, &holder_sid);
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
                    .and_then(|it| it.extras.get("pavilion_source"))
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
    (total_refund, returned)
}

/// Drains deferred auction refunds queued on `person_id` into `MoneyLedger`,
/// re-queuing only unpaid remainders.
pub fn reconcile_player_refunds(db: &mut WorldDb, person_id: PersonId) -> i64 {
    let entries = pool_refund::take_pending_refund_entries(db, person_id);
    let mut paid = 0i64;
    for entry in entries {
        if entry.allow_stash_fallback
            || (entry.market_sect_id.is_empty() && entry.holder_sect_id.is_empty())
        {
            paid += refund_person_deposit(db, person_id, entry.amount);
        } else {
            paid += pool_refund::refund_person_deposit_scoped(
                db,
                person_id,
                entry.amount,
                &entry.market_sect_id,
                &entry.holder_sect_id,
            );
        }
    }
    paid
}

pub(crate) fn clear_consigned_flags(db: &mut WorldDb, iid: ItemId) {
    if let Some(it) = db.items.get_mut(iid) {
        it.consigned = None;
        it.consignor_id = None;
        it.consigned_auction_id = None;
    }
}
