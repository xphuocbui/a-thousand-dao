//! Auction creation, finalist selection, and player-attended turn-stepped English bidding.
//!
//! Mirrors `src/gameplay/economy/market_auctions_bidding.gd` and bidding verbs in `market_auctions_clearing.gd`.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{AuctionId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, fnv1a_64_str, gmath};
use sim_data::{AuctionRecord, ItemRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::economy::{economy_config, npc_cash_max};

use super::pool::{
    active_holder_and_market_sect, auction_owner, bid_step, house_reserve_of,
    init_sect_auction_budgets, regional_bidder_pool, sweep_dead_npc_lots,
};

/// Single finalist bidder prepared for a lot.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Finalist {
    pub npc_id: String,
    pub sect_id: String,
    pub cash_max: i64,
    pub wtp_eff: i64,
    pub passed: bool,
}

/// Outcome of a turn-stepped English bidding command (`enter`, `bid`, `jump`, `proxy`, `pass`, `leave`).
#[derive(Debug, Clone, PartialEq)]
pub struct BidOutcome {
    pub ok: bool,
    pub reason: String,
    pub lot_settled: bool,
    pub leader_id: String,
    pub current_bid: i64,
}

impl BidOutcome {
    fn fail(reason: &str) -> Self {
        Self {
            ok: false,
            reason: reason.to_owned(),
            lot_settled: false,
            leader_id: String::new(),
            current_bid: 0,
        }
    }
}

/// Computes Jump Bid target (`+jump_pct`, e.g., `0.15` or `0.30`).
#[must_use]
pub fn compute_jump_bid(current_bid: i64, reserve: i64, leader_id: &str, jump_pct: f64) -> i64 {
    if leader_id.is_empty() {
        let boosted = gmath::ceili((reserve as f64) * (1.0 + jump_pct.max(0.0)));
        return boosted.max(reserve);
    }
    let min_raise = current_bid + bid_step(current_bid);
    let boosted = gmath::ceili((current_bid as f64) * (1.0 + jump_pct.max(0.0)));
    boosted.max(min_raise)
}

/// Pure NPC-only second-price English clearing (`Formula F8`):
/// - Unsold if no finalist has `wtp_eff >= reserve`
/// - 1 eligible bidder -> `hammer = reserve`
/// - >= 2 eligible bidders -> `hammer = min(wtp_1, max(reserve, wtp_2 + bid_step(wtp_2)))`
#[must_use]
pub fn clear_npc_only(finalists: &[Finalist], reserve: i64) -> (Option<Finalist>, i64) {
    let mut elig: Vec<&Finalist> = finalists
        .iter()
        .filter(|f| f.wtp_eff >= reserve && !f.passed)
        .collect();
    if elig.is_empty() {
        return (None, 0);
    }
    elig.sort_by(|a, b| {
        b.wtp_eff
            .cmp(&a.wtp_eff)
            .then_with(|| a.npc_id.cmp(&b.npc_id))
    });
    let first = elig[0];
    if elig.len() == 1 {
        return (Some(first.clone()), reserve);
    }
    let wtp2 = elig[1].wtp_eff;
    let hammer = first.wtp_eff.min(reserve.max(wtp2 + bid_step(wtp2)));
    (Some(first.clone()), hammer)
}

/// Selects up to `K_bidders` deterministic finalists for `lot` inside `auc`.
#[must_use]
pub fn select_lot_finalists(
    db: &WorldDb,
    auc: &AuctionRecord,
    lot: &Value,
    sect_budgets_rem: &OrdMap<String, i64>,
) -> Vec<Finalist> {
    let candidates = regional_bidder_pool(db, &auc.region_id, None);
    let pairs: Vec<(PersonId, i64)> = candidates
        .into_iter()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            Some((pid, npc_cash_max(db, p)))
        })
        .collect();
    select_lot_finalists_from_pool(db, lot, &pairs, sect_budgets_rem)
}

/// Selects up to `K_bidders` finalists from a precomputed sorted `(PersonId, cash_max)` pool.
pub(crate) fn select_lot_finalists_from_pool(
    db: &WorldDb,
    lot: &Value,
    sorted_pool: &[(PersonId, i64)],
    sect_budgets_rem: &OrdMap<String, i64>,
) -> Vec<Finalist> {
    let cfg = &economy_config();
    let k_max = cfg.auction.k_bidders.max(1);
    let bid_cap = cfg.appraisal.auction_bid_cap;
    let consignor_id = lot
        .get("consignor_id")
        .and_then(Value::as_str)
        .and_then(|s| s.parse::<PersonId>().ok());
    let v_app = lot
        .get("v_appraised")
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1);
    let wtp_cap = gmath::floori((v_app as f64) * bid_cap);
    let mut finalists = Vec::with_capacity(k_max);
    for &(pid, cash_max) in sorted_pool {
        if Some(pid) == consignor_id {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let sect_id = p.sect_id.as_deref().unwrap_or("");
        let sect_support = if sect_id.is_empty() {
            0
        } else {
            sect_budgets_rem
                .get(&sect_id.to_owned())
                .copied()
                .unwrap_or(0)
        };
        let wtp_eff = wtp_cap.min(cash_max.saturating_add(sect_support));
        if wtp_eff > 0 {
            finalists.push(Finalist {
                npc_id: pid.to_string(),
                sect_id: sect_id.to_owned(),
                cash_max,
                wtp_eff,
                passed: false,
            });
            if finalists.len() >= k_max {
                break;
            }
        }
    }
    finalists
}

/// Announces a new staggered periodic auction at `place_id` for `target_fire_season`.
pub fn create_announced_auction(
    db: &mut WorldDb,
    place_id: &str,
    s_abs: i64,
    target_fire: i64,
    spy: i64,
    game_seed: u64,
) -> Option<String> {
    let pl_id = parse_prefixed_id::<PlaceId>("l", place_id)?;
    let (place_name, place_kind, region_id, is_great_seat) = {
        let p = db.places.get(pl_id)?;
        let kind = p.kind.clone().unwrap_or_else(|| "market".to_owned());
        (
            p.name.clone(),
            kind.clone(),
            p.region_id.clone().unwrap_or_default(),
            kind == "great_seat",
        )
    };
    let (holder_id, market_sect_id) = active_holder_and_market_sect(db, place_id);
    if holder_id.is_empty() && market_sect_id.is_empty() {
        return None;
    }

    let raw_aid = db.alloc_id("auctions");
    let aid = AuctionId::from_u32(raw_aid)?;
    let auc_id_str = format!("c{raw_aid}");
    let cfg = &economy_config().auction;
    let mut local_rng = GodotPcg32::from_seed(fnv1a_64_str(&format!(
        "auc_lots:{game_seed}:{place_id}:{target_fire}"
    )));
    let span = cfg
        .max_lots
        .saturating_sub(cfg.min_lots)
        .saturating_add(1)
        .max(1) as u32;
    let n_lots = cfg.min_lots + (local_rng.next_u32() % span) as usize;
    let owner_key = auction_owner(&auc_id_str);
    let mut lots = Vec::with_capacity(n_lots);

    for seq in 1..=n_lots {
        let raw_iid = db.alloc_id("items");
        let Some(iid) = ItemId::from_u32(raw_iid) else {
            break;
        };
        let v_app = 200 + (local_rng.next_u32() % 800) as i64;
        let item_id_str = iid.to_string();
        db.upsert_item(
            iid,
            ItemRecord {
                id: item_id_str.clone(),
                owner_id: Some(owner_key.clone()),
                kind: Some("artifact".to_owned()),
                name: Some(format!("House Treasure #{seq}")),
                tier: Some(2),
                grade: Some(2),
                value: Some(v_app as f64),
                v_q0: Some(v_app as f64),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        lots.push(json!({
            "lot_id": format!("lot_{seq}"),
            "item_id": item_id_str,
            "consignor_id": "",
            "consignor_sect_id": "",
            "source": "house",
            "v_appraised": v_app,
            "reserve": house_reserve_of(v_app),
            "listing_fee": 0,
            "reserved_listing_fee": 0,
            "escrow_held": false,
            "hammer": 0,
            "winner_id": "",
            "status": "pending",
        }));
    }

    let spy_eff = spy.max(1);
    db.upsert_auction(
        aid,
        AuctionRecord {
            id: auc_id_str.clone(),
            year: target_fire / spy_eff,
            season: gmath::posmod(target_fire, spy_eff),
            status: "announced".to_owned(),
            announce_season: s_abs,
            fire_season: target_fire,
            settled_season: None,
            place_id: place_id.to_owned(),
            place_kind,
            place_name,
            region_id,
            market_sect_id,
            holder_sect_id: holder_id,
            grand_venue_id: -1,
            is_great_seat,
            sealed_screen: false,
            specialty_categories: Vec::new(),
            _next_lot_seq: lots.len() as i64,
            eval_cache: None,
            live_state: Some(json!({})),
            lots,
            resolved_lots: Vec::new(),
            extras: OrdMap::new(),
        },
    );
    Some(auc_id_str)
}

/// Enters an `"open"` auction for turn-stepped English bidding.
pub fn auction_enter(db: &mut WorldDb, player_id: PersonId, auction_id: &str) -> BidOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return BidOutcome::fail("unknown_auction");
    };
    let Some((status, place_id, is_gs)) = db
        .auctions
        .get(aid)
        .map(|a| (a.status.clone(), a.place_id.clone(), a.is_great_seat))
    else {
        return BidOutcome::fail("unknown_auction");
    };
    if status != "open" {
        return BidOutcome::fail("auction_not_open");
    }
    let player_loc = db
        .people
        .get(player_id)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    if player_loc != place_id {
        return BidOutcome::fail("wrong_place");
    }
    sweep_dead_npc_lots(db, aid);
    let budgets = init_sect_auction_budgets(db, is_gs);
    let budgets_json = serde_json::to_value(
        budgets
            .iter()
            .map(|(k, &v)| (k.clone(), json!(v)))
            .collect::<serde_json::Map<String, Value>>(),
    )
    .unwrap_or_else(|_| json!({}));
    let (already, first_lot, auc_clone) = match db.auctions.get(aid) {
        Some(auc) => {
            let act = auc
                .live_state
                .as_ref()
                .and_then(|ls| ls.get("active"))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            (
                act,
                auc.lots.first().cloned().unwrap_or(Value::Null),
                auc.clone(),
            )
        }
        None => return BidOutcome::fail("unknown_auction"),
    };
    if !already {
        let fins = if first_lot.is_null() {
            Vec::new()
        } else {
            select_lot_finalists(db, &auc_clone, &first_lot, &budgets)
        };
        let fins_json = serde_json::to_value(&fins).unwrap_or_else(|_| json!([]));
        if let Some(a_mut) = db.auctions.get_mut(aid) {
            a_mut.live_state = Some(json!({
                "active": true,
                "lot_idx": 0,
                "sect_budgets_rem": budgets_json,
                "leader_id": "",
                "current_bid": 0,
                "player_passed": false,
                "bidders": fins_json,
            }));
        }
    }
    BidOutcome {
        ok: true,
        reason: String::new(),
        lot_settled: false,
        leader_id: String::new(),
        current_bid: 0,
    }
}

/// Submits a player bid during turn-stepped English bidding.
pub fn auction_bid(
    db: &mut WorldDb,
    player_id: PersonId,
    auction_id: &str,
    bid_amount: i64,
    s_abs: i64,
) -> BidOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return BidOutcome::fail("unknown_auction");
    };
    let pid_str = player_id.to_string();
    let max_affordable = gmath::floori(db.ledger.person_balance(player_id).max(0.0));
    if bid_amount > max_affordable {
        return BidOutcome::fail("insufficient_stones");
    }
    let (lot_idx, reserve, leader_id, current_bid, consignor_id, passed) = {
        let Some(auc) = db.auctions.get(aid) else {
            return BidOutcome::fail("unknown_auction");
        };
        let Some(ls) = auc.live_state.as_ref().and_then(Value::as_object) else {
            return BidOutcome::fail("not_entered");
        };
        if !ls.get("active").and_then(Value::as_bool).unwrap_or(false) {
            return BidOutcome::fail("not_entered");
        }
        let idx = ls.get("lot_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
        let Some(lot) = auc.lots.get(idx) else {
            return BidOutcome::fail("lot_closed");
        };
        (
            idx,
            lot.get("reserve")
                .and_then(Value::as_i64)
                .unwrap_or(1)
                .max(1),
            ls.get("leader_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
            ls.get("current_bid").and_then(Value::as_i64).unwrap_or(0),
            lot.get("consignor_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned(),
            ls.get("player_passed")
                .and_then(Value::as_bool)
                .unwrap_or(false),
        )
    };
    if consignor_id == pid_str {
        return BidOutcome::fail("consignor_cannot_bid");
    }
    if passed {
        return BidOutcome::fail("already_passed");
    }
    let min_raise = current_bid
        + if leader_id.is_empty() {
            0
        } else {
            bid_step(current_bid)
        };
    if leader_id.is_empty() {
        if bid_amount < reserve {
            return BidOutcome::fail("below_reserve");
        }
    } else {
        if leader_id == pid_str {
            return BidOutcome::fail("already_leader");
        }
        if bid_amount <= current_bid {
            return BidOutcome::fail("bid_too_low");
        }
        let is_all_in = bid_amount == max_affordable
            && current_bid < max_affordable
            && max_affordable < min_raise;
        if bid_amount < min_raise && !is_all_in {
            return BidOutcome::fail("illegal_partial_raise");
        }
    }

    if let Some(auc) = db.auctions.get_mut(aid)
        && let Some(ls) = auc.live_state.as_mut().and_then(Value::as_object_mut)
    {
        ls.insert("leader_id".to_owned(), Value::String(pid_str.clone()));
        ls.insert("current_bid".to_owned(), json!(bid_amount));
    }

    let winner = Finalist {
        npc_id: pid_str.clone(),
        sect_id: String::new(),
        cash_max: max_affordable,
        wtp_eff: bid_amount,
        passed: false,
    };
    let mut budgets = OrdMap::new();
    let settled = super::clearing::settle_lot(
        db,
        aid,
        lot_idx,
        Some(&winner),
        bid_amount,
        &mut super::clearing::LotSettleCtx {
            s_abs,
            sect_budgets_rem: &mut budgets,
            player_id: Some(player_id),
            player_present: true,
        },
    );
    let _ = settled;
    advance_live_lot(db, aid, lot_idx + 1, s_abs);
    BidOutcome {
        ok: true,
        reason: String::new(),
        lot_settled: true,
        leader_id: pid_str,
        current_bid: bid_amount,
    }
}

/// Submits a Jump Bid (`+jump_pct`).
pub fn auction_jump_bid(
    db: &mut WorldDb,
    player_id: PersonId,
    auction_id: &str,
    jump_pct: f64,
    s_abs: i64,
) -> BidOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return BidOutcome::fail("unknown_auction");
    };
    let (current_bid, reserve, leader_id) = match db.auctions.get(aid) {
        Some(auc) => {
            let ls = auc.live_state.as_ref().and_then(Value::as_object);
            let idx = ls
                .and_then(|o| o.get("lot_idx"))
                .and_then(Value::as_u64)
                .unwrap_or(0) as usize;
            let res = auc
                .lots
                .get(idx)
                .and_then(|l| l.get("reserve"))
                .and_then(Value::as_i64)
                .unwrap_or(1);
            let cur = ls
                .and_then(|o| o.get("current_bid"))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let lid = ls
                .and_then(|o| o.get("leader_id"))
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            (cur, res, lid)
        }
        None => return BidOutcome::fail("unknown_auction"),
    };
    let target = compute_jump_bid(current_bid, reserve, &leader_id, jump_pct);
    auction_bid(db, player_id, auction_id, target, s_abs)
}

/// Submits a Proxy Max Bid, stepping up to `max_bid`.
pub fn auction_proxy_bid(
    db: &mut WorldDb,
    player_id: PersonId,
    auction_id: &str,
    max_bid: i64,
    s_abs: i64,
) -> BidOutcome {
    let avail = gmath::floori(db.ledger.person_balance(player_id).max(0.0));
    if max_bid > avail {
        return BidOutcome::fail("insufficient_stones");
    }
    auction_bid(db, player_id, auction_id, max_bid, s_abs)
}

/// Passes on the active lot, resolving it via NPC-only clearing.
pub fn auction_pass(
    db: &mut WorldDb,
    player_id: PersonId,
    auction_id: &str,
    s_abs: i64,
) -> BidOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return BidOutcome::fail("unknown_auction");
    };
    let (lot_idx, reserve, bidders) = match db.auctions.get(aid) {
        Some(auc) => {
            let Some(ls) = auc.live_state.as_ref().and_then(Value::as_object) else {
                return BidOutcome::fail("not_entered");
            };
            let idx = ls.get("lot_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
            let res = auc
                .lots
                .get(idx)
                .and_then(|l| l.get("reserve"))
                .and_then(Value::as_i64)
                .unwrap_or(1);
            let b: Vec<Finalist> = ls
                .get("bidders")
                .cloned()
                .and_then(|v| serde_json::from_value(v).ok())
                .unwrap_or_default();
            (idx, res, b)
        }
        None => return BidOutcome::fail("unknown_auction"),
    };
    let (winner, hammer) = clear_npc_only(&bidders, reserve);
    let mut budgets = OrdMap::new();
    let settled = super::clearing::settle_lot(
        db,
        aid,
        lot_idx,
        winner.as_ref(),
        hammer,
        &mut super::clearing::LotSettleCtx {
            s_abs,
            sect_budgets_rem: &mut budgets,
            player_id: Some(player_id),
            player_present: true,
        },
    );
    let _ = settled;
    advance_live_lot(db, aid, lot_idx + 1, s_abs);
    BidOutcome {
        ok: true,
        reason: String::new(),
        lot_settled: true,
        leader_id: settled.winner_id,
        current_bid: settled.hammer,
    }
}

/// Leaves an open auction early, clearing remaining pending lots via NPC-only clearing.
pub fn auction_leave(
    db: &mut WorldDb,
    player_id: PersonId,
    auction_id: &str,
    s_abs: i64,
) -> BidOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return BidOutcome::fail("unknown_auction");
    };
    let _ = super::clearing::resolve_auction_npc_only(db, aid, s_abs, Some(player_id), false);
    BidOutcome {
        ok: true,
        reason: String::new(),
        lot_settled: true,
        leader_id: String::new(),
        current_bid: 0,
    }
}

fn advance_live_lot(db: &mut WorldDb, aid: AuctionId, next_idx: usize, s_abs: i64) {
    let total_lots = db.auctions.get(aid).map_or(0, |a| a.lots.len());
    if next_idx >= total_lots {
        if let Some(auc) = db.auctions.get_mut(aid) {
            auc.status = "settled".to_owned();
            auc.settled_season = Some(s_abs);
            auc.live_state = Some(json!({ "active": false, "lot_idx": total_lots }));
        }
        return;
    }
    if let Some(auc) = db.auctions.get_mut(aid)
        && let Some(ls) = auc.live_state.as_mut().and_then(Value::as_object_mut)
    {
        ls.insert("lot_idx".to_owned(), json!(next_idx));
        ls.insert("leader_id".to_owned(), json!(""));
        ls.insert("current_bid".to_owned(), json!(0));
        ls.insert("player_passed".to_owned(), json!(false));
    }
}
