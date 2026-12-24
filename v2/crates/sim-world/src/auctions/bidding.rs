//! Auction creation, finalist selection, and player-attended turn-stepped English bidding.
//!
//! Mirrors `src/gameplay/economy/market_auctions_bidding.gd` and bidding verbs in `market_auctions_clearing.gd`.

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{AuctionId, GodotPcg32, OrdMap, PersonId, PlaceId, fnv1a_64_str, gmath};
use sim_data::AuctionRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use crate::economy::{economy_config, npc_cash_max};

use super::bidding_lots::{populate_auction_lots, read_budgets_from_ls, step_one_npc_response};
use super::pool::{
    active_holder_and_market_sect, auction_owner, bid_step, init_sect_auction_budgets,
    regional_bidder_pool, sweep_dead_npc_lots,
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
    let lots = populate_auction_lots(
        db,
        place_id,
        &auc_id_str,
        &owner_key,
        is_great_seat,
        n_lots,
        &mut local_rng,
    );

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
            sealed_screen: is_great_seat,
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
                "log": [],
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

/// Submits a player bid during turn-stepped English bidding, stepping one NPC counter-bid
/// before settling (never settles on the 1st bid if any NPC finalist can raise).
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
    let (
        lot_idx,
        reserve,
        leader_id,
        current_bid,
        consignor_id,
        passed,
        mut bidders,
        mut budgets,
        lot_val,
        mut log,
    ) = {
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
        let b_vec: Vec<Finalist> = ls
            .get("bidders")
            .cloned()
            .and_then(|v| serde_json::from_value(v).ok())
            .unwrap_or_default();
        let b_rem = read_budgets_from_ls(ls);
        let log_arr = ls
            .get("log")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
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
            b_vec,
            b_rem,
            lot.clone(),
            log_arr,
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

    let mut cur_leader = pid_str.clone();
    let mut cur_bid = bid_amount;
    log.push(json!({
        "bidder_id": pid_str,
        "amount": bid_amount,
        "all_in": bid_amount == max_affordable && !leader_id.is_empty() && bid_amount < min_raise,
    }));

    // Step one NPC counter-response before settling.
    if let Some((npc_id, next_bid, is_spite)) =
        step_one_npc_response(db, &mut bidders, &lot_val, reserve, &cur_leader, cur_bid)
    {
        cur_leader = npc_id.clone();
        cur_bid = next_bid;
        log.push(json!({
            "bidder_id": npc_id,
            "amount": next_bid,
            "spite_bid": is_spite,
        }));
        if let Some(auc) = db.auctions.get_mut(aid)
            && let Some(ls) = auc.live_state.as_mut().and_then(Value::as_object_mut)
        {
            ls.insert("leader_id".to_owned(), Value::String(cur_leader.clone()));
            ls.insert("current_bid".to_owned(), json!(cur_bid));
            ls.insert(
                "bidders".to_owned(),
                serde_json::to_value(&bidders).unwrap_or_else(|_| json!([])),
            );
            ls.insert("log".to_owned(), Value::Array(log));
        }
        return BidOutcome {
            ok: true,
            reason: String::new(),
            lot_settled: false,
            leader_id: cur_leader,
            current_bid: cur_bid,
        };
    }

    let winner = Finalist {
        npc_id: pid_str.clone(),
        sect_id: String::new(),
        cash_max: max_affordable,
        wtp_eff: cur_bid,
        passed: false,
    };
    let settled = super::clearing::settle_lot(
        db,
        aid,
        lot_idx,
        Some(&winner),
        cur_bid,
        &mut super::clearing::LotSettleCtx {
            s_abs,
            sect_budgets_rem: &mut budgets,
            player_id: Some(player_id),
            player_present: true,
        },
    );
    write_budgets_to_ls(db, aid, &budgets);
    advance_live_lot(db, aid, lot_idx + 1, s_abs);
    BidOutcome {
        ok: true,
        reason: String::new(),
        lot_settled: true,
        leader_id: settled.winner_id,
        current_bid: settled.hammer,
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

/// Submits a Proxy Max Bid: iteratively steps the **minimum valid raise** up to `max_bid`
/// (NEVER charges full `max_bid` against a lower reserve!).
pub fn auction_proxy_bid(
    db: &mut WorldDb,
    player_id: PersonId,
    auction_id: &str,
    max_bid: i64,
    s_abs: i64,
) -> BidOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return BidOutcome::fail("unknown_auction");
    };
    let avail = gmath::floori(db.ledger.person_balance(player_id).max(0.0));
    if max_bid > avail {
        return BidOutcome::fail("insufficient_stones");
    }
    let pid_str = player_id.to_string();
    let mut last_res = BidOutcome::fail("not_entered");
    for _ in 0..1000 {
        let (reserve, cur_leader, cur_bid, active) = match db.auctions.get(aid) {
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
                    .unwrap_or(1)
                    .max(1);
                (
                    res,
                    ls.get("leader_id")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned(),
                    ls.get("current_bid").and_then(Value::as_i64).unwrap_or(0),
                    ls.get("active").and_then(Value::as_bool).unwrap_or(false),
                )
            }
            None => return BidOutcome::fail("unknown_auction"),
        };
        if !active {
            break;
        }
        if cur_leader == pid_str {
            break;
        }
        let next_min = if cur_leader.is_empty() {
            reserve
        } else {
            cur_bid + bid_step(cur_bid)
        };
        let bid_amt = if next_min <= max_bid {
            next_min
        } else if !cur_leader.is_empty() && max_bid == avail && cur_bid < avail && avail < next_min
        {
            avail
        } else {
            if last_res.reason == "not_entered" {
                return BidOutcome::fail("proxy_below_min");
            }
            break;
        };
        last_res = auction_bid(db, player_id, auction_id, bid_amt, s_abs);
        if !last_res.ok || last_res.lot_settled {
            return last_res;
        }
    }
    last_res
}

/// Passes on the active lot, finishing active English bidding via NPC responses and persisting `sect_budgets_rem`.
pub fn auction_pass(
    db: &mut WorldDb,
    player_id: PersonId,
    auction_id: &str,
    s_abs: i64,
) -> BidOutcome {
    let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
        return BidOutcome::fail("unknown_auction");
    };
    let (lot_idx, reserve, mut bidders, mut budgets, mut cur_leader, mut cur_bid, lot_val) =
        match db.auctions.get(aid) {
            Some(auc) => {
                let Some(ls) = auc.live_state.as_ref().and_then(Value::as_object) else {
                    return BidOutcome::fail("not_entered");
                };
                let idx = ls.get("lot_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
                let lot = auc.lots.get(idx).cloned().unwrap_or(Value::Null);
                let res = lot
                    .get("reserve")
                    .and_then(Value::as_i64)
                    .unwrap_or(1)
                    .max(1);
                let b: Vec<Finalist> = ls
                    .get("bidders")
                    .cloned()
                    .and_then(|v| serde_json::from_value(v).ok())
                    .unwrap_or_default();
                let b_rem = read_budgets_from_ls(ls);
                let lid = ls
                    .get("leader_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                let cb = ls.get("current_bid").and_then(Value::as_i64).unwrap_or(0);
                (idx, res, b, b_rem, lid, cb, lot)
            }
            None => return BidOutcome::fail("unknown_auction"),
        };
    let pid_str = player_id.to_string();
    let (winner, hammer) = if cur_leader.is_empty() && cur_bid <= 0 {
        clear_npc_only(&bidders, reserve)
    } else {
        for _ in 0..10_000 {
            if let Some((nid, next_b, _)) =
                step_one_npc_response(db, &mut bidders, &lot_val, reserve, &cur_leader, cur_bid)
            {
                cur_leader = nid;
                cur_bid = next_b;
            } else {
                break;
            }
        }
        let win = if cur_leader == pid_str {
            Some(Finalist {
                npc_id: pid_str,
                sect_id: String::new(),
                cash_max: gmath::floori(db.ledger.person_balance(player_id).max(0.0)),
                wtp_eff: cur_bid,
                passed: false,
            })
        } else {
            bidders.iter().find(|f| f.npc_id == cur_leader).cloned()
        };
        (win, cur_bid)
    };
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
    write_budgets_to_ls(db, aid, &budgets);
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

fn write_budgets_to_ls(db: &mut WorldDb, aid: AuctionId, budgets: &OrdMap<String, i64>) {
    let b_json: serde_json::Map<String, Value> = budgets
        .iter()
        .map(|(k, &v)| (k.clone(), json!(v)))
        .collect();
    if let Some(auc) = db.auctions.get_mut(aid)
        && let Some(ls) = auc.live_state.as_mut().and_then(Value::as_object_mut)
    {
        ls.insert("sect_budgets_rem".to_owned(), Value::Object(b_json));
    }
}

fn advance_live_lot(db: &mut WorldDb, aid: AuctionId, mut next_idx: usize, s_abs: i64) {
    let (auc_clone, budgets) = match db.auctions.get(aid) {
        Some(a) => {
            let b = a
                .live_state
                .as_ref()
                .and_then(Value::as_object)
                .map(read_budgets_from_ls)
                .unwrap_or_default();
            (a.clone(), b)
        }
        None => return,
    };
    while next_idx < auc_clone.lots.len()
        && auc_clone.lots[next_idx]
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("pending")
            != "pending"
    {
        next_idx += 1;
    }
    if next_idx >= auc_clone.lots.len() {
        if let Some(auc) = db.auctions.get_mut(aid) {
            auc.status = "settled".to_owned();
            auc.settled_season = Some(s_abs);
            auc.live_state =
                Some(json!({ "active": false, "lot_idx": auc_clone.lots.len(), "bidders": [] }));
        }
        return;
    }
    let next_lot = &auc_clone.lots[next_idx];
    let fins = select_lot_finalists(db, &auc_clone, next_lot, &budgets);
    let fins_json = serde_json::to_value(&fins).unwrap_or_else(|_| json!([]));
    if let Some(auc) = db.auctions.get_mut(aid)
        && let Some(ls) = auc.live_state.as_mut().and_then(Value::as_object_mut)
    {
        ls.insert("lot_idx".to_owned(), json!(next_idx));
        ls.insert("leader_id".to_owned(), json!(""));
        ls.insert("current_bid".to_owned(), json!(0));
        ls.insert("player_passed".to_owned(), json!(false));
        ls.insert("bidders".to_owned(), fins_json);
        ls.insert("log".to_owned(), json!([]));
    }
}
