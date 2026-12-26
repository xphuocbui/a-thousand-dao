//! Scoped auction deposit refunds and deferred pending-refund queue (`_pending_auction_refund`).
//!
//! Mirrors `PENDING_REFUND_KEY` in `market_auctions.gd:15` and `reconcile_player_refunds` in
//! `market_auctions_clearing.gd:1270-1331`.

use serde_json::{Value, json};
use sim_core::{PersonId, SectId, gmath};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};

use super::pool::active_holder_and_market_sect;

/// Deferred auction refund key queued on `person.extras` when a refund source cannot pay now.
pub const PENDING_REFUND_KEY: &str = "_pending_auction_refund";
/// Legacy v2 key drained alongside [`PENDING_REFUND_KEY`] on read for save compatibility.
const LEGACY_PENDING_REFUND_KEY: &str = "_pending_auc_refund";
/// Explicit fallback stash key accepted only for unscoped/legacy refunds.
const REFUND_SRC_STASH: &str = "__auction_refund_src";

#[derive(Debug, Clone)]
pub(crate) struct PendingRefundEntry {
    pub(crate) amount: i64,
    pub(crate) market_sect_id: String,
    pub(crate) holder_sect_id: String,
    pub(crate) allow_stash_fallback: bool,
}

/// Refunds a non-escrow deposit strictly from the owning auction's own market pool or holding sect
/// (zero cross-holder raiding!). Unfunded refunds record scoped entries under [`PENDING_REFUND_KEY`].
pub(crate) fn refund_person_deposit_scoped(
    db: &mut WorldDb,
    person_id: PersonId,
    amount: i64,
    market_sect_id: &str,
    holder_sect_id: &str,
) -> i64 {
    refund_person_deposit_inner(db, person_id, amount, market_sect_id, holder_sect_id, false)
}

/// Unscoped refund entrypoint: resolves the person's current location's active
/// `(holder_sect_id, market_sect_id)` (plus explicit `__auction_refund_src` stash fallback)
/// without raiding unrelated markets or sects. Unpaid remainders are queued on [`PENDING_REFUND_KEY`].
pub fn refund_person_deposit(db: &mut WorldDb, person_id: PersonId, amount: i64) -> i64 {
    if amount <= 0 {
        return 0;
    }
    let place_id = db
        .people
        .get(person_id)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("")
        .to_owned();
    let (holder_sect_id, market_sect_id) = if place_id.is_empty() {
        (String::new(), String::new())
    } else {
        active_holder_and_market_sect(db, &place_id)
    };
    refund_person_deposit_inner(
        db,
        person_id,
        amount,
        &market_sect_id,
        &holder_sect_id,
        true,
    )
}

/// Pops all queued entries under [`PENDING_REFUND_KEY`] and legacy `"_pending_auc_refund"`.
pub(crate) fn take_pending_refund_entries(
    db: &mut WorldDb,
    person_id: PersonId,
) -> Vec<PendingRefundEntry> {
    let mut out = Vec::new();
    let Some(p) = db.people.get_mut(person_id) else {
        return out;
    };
    for key in [PENDING_REFUND_KEY, LEGACY_PENDING_REFUND_KEY] {
        let Some(val) = p.extras.shift_remove(&key.to_owned()) else {
            continue;
        };
        parse_pending_value(val, &mut out);
    }
    out
}

fn parse_pending_value(val: Value, out: &mut Vec<PendingRefundEntry>) {
    match val {
        Value::Number(n) => {
            if let Some(amt) = n.as_i64().filter(|&a| a > 0) {
                out.push(PendingRefundEntry {
                    amount: amt,
                    market_sect_id: String::new(),
                    holder_sect_id: String::new(),
                    allow_stash_fallback: true,
                });
            }
        }
        Value::Array(items) => {
            for item in items {
                let Some(obj) = item.as_object() else {
                    continue;
                };
                let amt = obj.get("amount").and_then(Value::as_i64).unwrap_or(0);
                if amt <= 0 {
                    continue;
                }
                let ms = obj
                    .get("market_sect_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let hs = obj
                    .get("holder_sect_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let has_scope = !ms.is_empty() || !hs.is_empty();
                out.push(PendingRefundEntry {
                    amount: amt,
                    market_sect_id: ms,
                    holder_sect_id: hs,
                    allow_stash_fallback: !has_scope,
                });
            }
        }
        _ => {}
    }
}

pub(crate) fn refund_person_deposit_inner(
    db: &mut WorldDb,
    person_id: PersonId,
    amount: i64,
    market_sect_id: &str,
    holder_sect_id: &str,
    allow_stash_fallback: bool,
) -> i64 {
    if amount <= 0 {
        return 0;
    }
    let want = amount as f64;
    let is_player = db.ledger.player_id() == Some(person_id);
    // Hard invariant (`RC3A-P0-02`): dead non-player NPCs MUST NEVER receive refunded stones or pending refunds.
    if !is_player && !db.people.get(person_id).is_some_and(|p| p.alive) {
        return 0;
    }
    let source = find_scoped_refund_source(
        db,
        market_sect_id,
        holder_sect_id,
        want,
        is_player,
        allow_stash_fallback,
    );
    let Some((src, pay_amt)) = source else {
        queue_pending_refund(db, person_id, amount, market_sect_id, holder_sect_id);
        return 0;
    };
    let dest = if is_player {
        Holder::Player
    } else {
        Holder::Npc(person_id)
    };
    match db.ledger.transfer(
        &src,
        &dest,
        pay_amt,
        &MoneyCause::Custom("auction_refund".to_owned()),
    ) {
        Ok(moved) => {
            let paid = gmath::floori(moved + 1e-6);
            if paid < amount {
                queue_pending_refund(db, person_id, amount - paid, market_sect_id, holder_sect_id);
            }
            paid
        }
        Err(_) => {
            queue_pending_refund(db, person_id, amount, market_sect_id, holder_sect_id);
            0
        }
    }
}

fn queue_pending_refund(
    db: &mut WorldDb,
    person_id: PersonId,
    amount: i64,
    market_sect_id: &str,
    holder_sect_id: &str,
) {
    if amount <= 0 {
        return;
    }
    let Some(p) = db.people.get_mut(person_id) else {
        return;
    };
    let mut entries: Vec<PendingRefundEntry> = Vec::new();
    for key in [PENDING_REFUND_KEY, LEGACY_PENDING_REFUND_KEY] {
        if let Some(prev) = p.extras.shift_remove(&key.to_owned()) {
            parse_pending_value(prev, &mut entries);
        }
    }
    if let Some(existing) = entries
        .iter_mut()
        .find(|e| e.market_sect_id == market_sect_id && e.holder_sect_id == holder_sect_id)
    {
        existing.amount = existing.amount.saturating_add(amount);
    } else {
        entries.push(PendingRefundEntry {
            amount,
            market_sect_id: market_sect_id.to_owned(),
            holder_sect_id: holder_sect_id.to_owned(),
            allow_stash_fallback: market_sect_id.is_empty() && holder_sect_id.is_empty(),
        });
    }
    let serialized: Vec<Value> = entries
        .into_iter()
        .map(|e| {
            json!({
                "amount": e.amount,
                "market_sect_id": e.market_sect_id,
                "holder_sect_id": e.holder_sect_id,
            })
        })
        .collect();
    p.extras
        .insert(PENDING_REFUND_KEY.to_owned(), Value::Array(serialized));
}

fn find_scoped_refund_source(
    db: &WorldDb,
    market_sect_id: &str,
    holder_sect_id: &str,
    want: f64,
    exact_whole_stones: bool,
    allow_stash_fallback: bool,
) -> Option<(Holder, f64)> {
    let available_of = |avail: f64| -> f64 {
        let clamped = avail.max(0.0).min(want);
        if exact_whole_stones {
            gmath::floori(clamped) as f64
        } else {
            clamped
        }
    };
    let mut best_partial: Option<(Holder, f64)> = None;
    let mut consider = |h: Holder, avail: f64| -> Option<(Holder, f64)> {
        let pay = available_of(avail);
        if pay + 1e-6 >= want {
            return Some((h, pay));
        }
        if pay >= 1.0 && best_partial.as_ref().is_none_or(|b| pay > b.1) {
            best_partial = Some((h, pay));
        }
        None
    };
    if !market_sect_id.is_empty() {
        let mkey = MarketKey(market_sect_id.to_owned());
        let floor = db.ledger.pool_reserve_floor(&mkey).max(0.0);
        let h = Holder::Pool(mkey);
        let avail = db.ledger.balance(&h) - floor;
        if let Some(full) = consider(h, avail) {
            return Some(full);
        }
    }
    if !holder_sect_id.is_empty()
        && let Ok(sid) = holder_sect_id.parse::<SectId>()
        && db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref() == Some("active"))
    {
        let h = Holder::Sect(sid);
        let avail = db.ledger.balance(&h);
        if let Some(full) = consider(h, avail) {
            return Some(full);
        }
    }
    if allow_stash_fallback {
        let h = Holder::Stash(MarketKey(REFUND_SRC_STASH.to_owned()));
        let avail = db.ledger.balance(&h);
        if let Some(full) = consider(h, avail) {
            return Some(full);
        }
    }
    best_partial
}
