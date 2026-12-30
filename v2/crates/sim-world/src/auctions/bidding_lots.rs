//! Lot generation (vault carryover + diverse category weights) and live NPC response stepping
//! for `auctions::bidding`.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, gmath};
use sim_state::WorldDb;

use crate::economy::{economy_config, npc_cash_max};

use super::bidding::Finalist;
pub(super) use super::house_lots::PopulateLotsCtx;
use super::pool::{bid_step, regional_bidder_pool};

/// Delegates lot generation to [`super::house_lots::populate_auction_lots`] (FIFO vault carryover
/// plus template-backed house lots honoring `house_category_weights` and grand-venue specialties).
pub(super) fn populate_auction_lots(
    db: &mut WorldDb,
    ctx: &PopulateLotsCtx<'_>,
    local_rng: &mut GodotPcg32,
) -> Vec<Value> {
    super::house_lots::populate_auction_lots(db, ctx, local_rng)
}

/// Removes dead/beast NPC bidders and clears any dead leader from an active lot (`RC16-3A-P1-03`).
pub(super) fn prune_dead_live_bidders(
    db: &WorldDb,
    bidders: &mut Vec<Finalist>,
    player_id: Option<PersonId>,
    leader_id: &mut String,
    current_bid: &mut i64,
) {
    let pid_str = player_id.map(|p| p.to_string()).unwrap_or_default();
    let is_living_bidder = |id: &str| {
        if !pid_str.is_empty() && id == pid_str {
            return player_id
                .and_then(|p| db.people.get(p))
                .is_none_or(|p| p.alive);
        }
        id.parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .is_some_and(|p| p.alive && !p.is_beast)
    };
    bidders.retain(|f| is_living_bidder(&f.npc_id));
    if !leader_id.is_empty() && !is_living_bidder(leader_id) {
        leader_id.clear();
        *current_bid = 0;
    }
}

/// Steps one deterministic NPC counter-bid response honoring feud spite bid caps.
pub(super) fn step_one_npc_response(
    db: &WorldDb,
    bidders: &mut [Finalist],
    lot: &Value,
    reserve: i64,
    leader_id: &str,
    current_bid: i64,
) -> Option<(String, i64, bool)> {
    let spite_cap = economy_config().auction.feud_spite_bid_cap;
    let v_app = lot
        .get("v_appraised")
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1);
    let leader_is_player = leader_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.is_player);
    let min_raise = current_bid
        + if leader_id.is_empty() {
            0
        } else {
            bid_step(current_bid)
        };
    let mut best_bid = -1_i64;
    let mut best_id = String::new();
    let mut best_spite = false;
    for b in bidders.iter() {
        if b.npc_id.is_empty() || b.npc_id == leader_id || b.passed {
            continue;
        }
        if !b
            .npc_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .is_some_and(|p| p.alive && !p.is_beast)
        {
            continue;
        }
        let eff_limit = if leader_is_player && npc_has_feud_with(db, &b.npc_id, leader_id) {
            let spite_val = gmath::floori((v_app as f64) * spite_cap).max(1);
            b.wtp_eff.max(spite_val.min(b.cash_max.max(0)))
        } else {
            b.wtp_eff
        };
        let proposed = if leader_id.is_empty() {
            if eff_limit >= reserve { reserve } else { -1 }
        } else if eff_limit >= min_raise {
            min_raise
        } else if eff_limit > current_bid {
            eff_limit
        } else {
            -1
        };
        if proposed >= 0
            && (proposed > best_bid
                || (proposed == best_bid && (best_id.is_empty() || b.npc_id < best_id)))
        {
            best_bid = proposed;
            best_id = b.npc_id.clone();
            best_spite = proposed > b.wtp_eff;
        }
    }
    if best_bid < 0 {
        None
    } else {
        Some((best_id, best_bid, best_spite))
    }
}

fn npc_has_feud_with(db: &WorldDb, npc_id: &str, target_id: &str) -> bool {
    let (Ok(np), Ok(_tp)) = (npc_id.parse::<PersonId>(), target_id.parse::<PersonId>()) else {
        return false;
    };
    for &tid in db.ties_by_person(np) {
        if let Some(rec) = db.ties.get(tid)
            && ((rec.a == npc_id && rec.b == target_id) || (rec.b == npc_id && rec.a == target_id))
            && rec
                .feud
                .as_ref()
                .and_then(Value::as_object)
                .is_some_and(|f| f.contains_key(npc_id))
        {
            return true;
        }
    }
    false
}

pub(super) type OpenLotState = (
    usize,
    i64,
    Vec<Finalist>,
    OrdMap<String, i64>,
    String,
    i64,
    Value,
);

/// Validates `status == "open"`, player location, `live_state.active`, `lot.status == "pending"`,
/// and `!player_passed` before reading active lot bidding state.
pub(super) fn read_open_lot(
    db: &WorldDb,
    aid: sim_core::AuctionId,
    player_id: PersonId,
    allow_passed: bool,
) -> Result<OpenLotState, &'static str> {
    let auc = db.auctions.get(aid).ok_or("unknown_auction")?;
    if auc.status != "open" {
        return Err("auction_not_open");
    }
    let loc = db
        .people
        .get(player_id)
        .and_then(|p| p.location_id.as_deref())
        .unwrap_or("");
    if loc != auc.place_id {
        return Err("wrong_place");
    }
    let ls = auc
        .live_state
        .as_ref()
        .and_then(Value::as_object)
        .ok_or("not_entered")?;
    if !ls.get("active").and_then(Value::as_bool).unwrap_or(false) {
        return Err("not_entered");
    }
    if !allow_passed
        && ls
            .get("player_passed")
            .and_then(Value::as_bool)
            .unwrap_or(false)
    {
        return Err("already_passed");
    }
    let idx = ls.get("lot_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
    let lot = auc.lots.get(idx).ok_or("lot_closed")?;
    if lot
        .get("status")
        .and_then(Value::as_str)
        .unwrap_or("pending")
        != "pending"
    {
        return Err("lot_closed");
    }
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
    Ok((idx, res, b, b_rem, lid, cb, lot.clone()))
}

/// Extracts active pending lot state for `auction_leave` (ignoring location/entered checks).
pub(super) fn read_active_lot_for_leave(
    db: &WorldDb,
    aid: sim_core::AuctionId,
) -> Result<Option<OpenLotState>, &'static str> {
    let auc = db.auctions.get(aid).ok_or("unknown_auction")?;
    if auc.status != "open" {
        return Err("auction_not_open");
    }
    Ok(auc
        .live_state
        .as_ref()
        .and_then(Value::as_object)
        .filter(|ls| ls.get("active").and_then(Value::as_bool).unwrap_or(false))
        .and_then(|ls| {
            let idx = ls.get("lot_idx").and_then(Value::as_u64).unwrap_or(0) as usize;
            let lot = auc.lots.get(idx)?;
            if lot
                .get("status")
                .and_then(Value::as_str)
                .unwrap_or("pending")
                != "pending"
            {
                return None;
            }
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
            Some((idx, res, b, b_rem, lid, cb, lot.clone()))
        }))
}

pub(super) fn finish_active_lot(
    db: &WorldDb,
    player_id: Option<PersonId>,
    bidders: &mut [Finalist],
    lot_val: &Value,
    reserve: i64,
    mut cur_leader: String,
    mut cur_bid: i64,
) -> (Option<Finalist>, i64) {
    if cur_leader.is_empty() && cur_bid <= 0 {
        return super::bidding::clear_npc_only(bidders, reserve);
    }
    for _ in 0..10_000 {
        if let Some((nid, next_b, _)) =
            step_one_npc_response(db, bidders, lot_val, reserve, &cur_leader, cur_bid)
        {
            cur_leader = nid;
            cur_bid = next_b;
        } else {
            break;
        }
    }
    let win = if let Some(pid) = player_id
        && cur_leader == pid.to_string()
    {
        Some(Finalist {
            npc_id: cur_leader,
            sect_id: String::new(),
            cash_max: gmath::floori(db.ledger.person_balance(pid).max(0.0)),
            wtp_eff: cur_bid,
            passed: false,
        })
    } else {
        bidders.iter().find(|f| f.npc_id == cur_leader).cloned()
    };
    (win, cur_bid)
}

pub(super) fn read_budgets_from_ls(ls: &serde_json::Map<String, Value>) -> OrdMap<String, i64> {
    let mut out = OrdMap::new();
    if let Some(map) = ls.get("sect_budgets_rem").and_then(Value::as_object) {
        for (k, v) in map {
            if let Some(n) = v.as_i64() {
                out.insert(k.clone(), n);
            }
        }
    }
    out
}

pub(super) fn write_budgets_to_ls(
    db: &mut WorldDb,
    aid: sim_core::AuctionId,
    budgets: &OrdMap<String, i64>,
) {
    let b_json: serde_json::Map<String, Value> = budgets
        .iter()
        .map(|(k, &v)| (k.clone(), json!(v)))
        .collect();
    if let Some(ls) = db
        .auctions
        .get_mut(aid)
        .and_then(|a| a.live_state.as_mut())
        .and_then(Value::as_object_mut)
    {
        ls.insert("sect_budgets_rem".to_owned(), Value::Object(b_json));
    }
}

pub(super) fn advance_live_lot(
    db: &mut WorldDb,
    aid: sim_core::AuctionId,
    mut next_idx: usize,
    s_abs: i64,
) {
    let Some((auc_clone, budgets)) = db.auctions.get(aid).map(|a| {
        let b = a
            .live_state
            .as_ref()
            .and_then(Value::as_object)
            .map(read_budgets_from_ls)
            .unwrap_or_default();
        (a.clone(), b)
    }) else {
        return;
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
        let budgets_json: serde_json::Map<String, Value> = budgets
            .iter()
            .map(|(k, &v)| (k.clone(), json!(v)))
            .collect();
        if let Some(auc) = db.auctions.get_mut(aid) {
            let total_h: i64 = auc
                .lots
                .iter()
                .map(|l| l.get("hammer").and_then(Value::as_i64).unwrap_or(0))
                .sum();
            auc.status = "settled".to_owned();
            auc.settled_season = Some(s_abs);
            auc.extras.insert("settled_season".to_owned(), json!(s_abs));
            auc.extras.insert("total_hammer".to_owned(), json!(total_h));
            auc.live_state = Some(json!({
                "active": false,
                "lot_idx": auc_clone.lots.len(),
                "sect_budgets_rem": Value::Object(budgets_json),
                "bidders": [],
            }));
        }
        return;
    }
    let mut fins =
        super::bidding::select_lot_finalists(db, &auc_clone, &auc_clone.lots[next_idx], &budgets);
    append_feud_rivals(
        db,
        &auc_clone.region_id,
        &auc_clone.lots[next_idx],
        &mut fins,
    );
    let fins_json = serde_json::to_value(fins).unwrap_or_else(|_| json!([]));
    if let Some(ls) = db
        .auctions
        .get_mut(aid)
        .and_then(|a| a.live_state.as_mut())
        .and_then(Value::as_object_mut)
    {
        ls.insert("lot_idx".to_owned(), json!(next_idx));
        ls.insert("leader_id".to_owned(), json!(""));
        ls.insert("current_bid".to_owned(), json!(0));
        ls.insert("player_passed".to_owned(), json!(false));
        ls.insert("bidders".to_owned(), fins_json);
        ls.insert("log".to_owned(), json!([]));
    }
}

/// Appends up to 2 regional feud rivals against the active player outside the top-K cash pool
/// (matching v1 `market_auctions_bidding.gd:836-874`).
fn append_feud_rivals(db: &WorldDb, region_id: &str, lot: &Value, finalists: &mut Vec<Finalist>) {
    let Some(player_id) = db.ledger.player_id() else {
        return;
    };
    let pid_str = player_id.to_string();
    let consignor_id = lot
        .get("consignor_id")
        .and_then(Value::as_str)
        .unwrap_or("");
    let reserve = lot
        .get("reserve")
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1);
    let v_app = lot
        .get("v_appraised")
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1);
    let spite_cap = economy_config().auction.feud_spite_bid_cap;
    let spite_max = gmath::floori((v_app as f64) * spite_cap).max(1);
    if spite_max < reserve {
        return;
    }
    let consignor_pid = consignor_id.parse::<PersonId>().ok();
    let mut added = 0usize;
    for npc_pid in regional_bidder_pool(db, region_id, consignor_pid) {
        if added >= 2 {
            break;
        }
        if npc_pid == player_id {
            continue;
        }
        let nid = npc_pid.to_string();
        if finalists.iter().any(|f| f.npc_id == nid) {
            continue;
        }
        if !npc_has_feud_with(db, &nid, &pid_str) {
            continue;
        }
        let Some(npc) = db.people.get(npc_pid) else {
            continue;
        };
        let cash_max = npc_cash_max(db, npc);
        if spite_max.min(cash_max) < reserve {
            continue;
        }
        finalists.push(Finalist {
            npc_id: nid,
            sect_id: String::new(),
            cash_max,
            wtp_eff: 0,
            passed: false,
        });
        added += 1;
    }
}

/// Outcome of multi-lot skipping to the next starred lot (`T-041`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SkipStarredOutcome {
    pub ok: bool,
    pub reason: String,
    pub skipped_lots: usize,
    pub landed_lot_id: String,
}

impl SkipStarredOutcome {
    fn fail(reason: &str) -> Self {
        Self {
            ok: false,
            reason: reason.to_owned(),
            skipped_lots: 0,
            landed_lot_id: String::new(),
        }
    }
}

fn lot_canonical_id(lot: &Value, idx: usize) -> String {
    lot.get("lot_id")
        .or_else(|| lot.get("id"))
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .unwrap_or_else(|| format!("lot_{}", idx + 1))
}

fn is_lot_sweepable(db: &WorldDb, lv: &Value) -> bool {
    let iid_s = lv.get("item_id").and_then(Value::as_str).unwrap_or("");
    let item_dead = iid_s.parse::<ItemId>().ok().is_none_or(|iid| {
        db.items.get(iid).is_none_or(|it| {
            it.extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
        })
    });
    if item_dead {
        return true;
    }
    let cid_s = lv.get("consignor_id").and_then(Value::as_str).unwrap_or("");
    if cid_s.is_empty() {
        return false;
    }
    !cid_s
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.alive)
}

fn lot_matches_starred(auc_id: &str, lot: &Value, idx: usize, starred: &[String]) -> bool {
    let lid = lot_canonical_id(lot, idx);
    let iid = lot
        .get("item_id")
        .and_then(Value::as_str)
        .map(str::trim)
        .unwrap_or("");
    let full = format!("{auc_id}:{lid}");
    let comp = format!(
        "{lid}:{}",
        if iid.is_empty() {
            idx.to_string()
        } else {
            iid.to_owned()
        }
    );
    starred.iter().any(|raw| {
        let s = raw.trim();
        let stripped = s.strip_prefix(&format!("{auc_id}:")).unwrap_or(s);
        s == lid || s == full || s == comp || stripped == lid || stripped == comp
    })
}

/// Multi-lot skip helper: passes unstarred pending lots via [`super::bidding::auction_pass`]
/// until the live lot lands on the next starred pending lot (`T-041`). Refuses without mutating
/// when no upcoming live starred lot exists after the active live lot (`RC-W5AR4-06`).
pub fn auction_skip_to_next_starred(
    db: &mut WorldDb,
    player_id: PersonId,
    auction_id: &str,
    starred_lot_ids: &[String],
    s_abs: i64,
) -> SkipStarredOutcome {
    let Some(aid) = sim_state::parse_prefixed_id::<sim_core::AuctionId>("c", auction_id) else {
        return SkipStarredOutcome::fail("unknown_auction");
    };
    let (cur_idx, target_idx) = match read_open_lot(db, aid, player_id, false) {
        Ok((idx, ..)) => {
            let Some(auc) = db.auctions.get(aid) else {
                return SkipStarredOutcome::fail("unknown_auction");
            };
            let next_star = auc
                .lots
                .iter()
                .enumerate()
                .skip(idx + 1)
                .find_map(|(i, lv)| {
                    let pending = lv
                        .get("status")
                        .and_then(Value::as_str)
                        .unwrap_or("pending")
                        == "pending";
                    (pending
                        && !is_lot_sweepable(db, lv)
                        && lot_matches_starred(&auc.id, lv, i, starred_lot_ids))
                    .then_some(i)
                });
            match next_star {
                Some(ti) => (idx, ti),
                None => return SkipStarredOutcome::fail("no_starred_lot"),
            }
        }
        Err(reason) => return SkipStarredOutcome::fail(reason),
    };
    let max_steps = target_idx.saturating_sub(cur_idx).max(1);
    for skipped in 1..=max_steps {
        let out = super::bidding::auction_pass(db, player_id, auction_id, s_abs);
        if !out.ok {
            return SkipStarredOutcome::fail(&out.reason);
        }
        let landed = db.auctions.get(aid).and_then(|auc| {
            let ls = auc.live_state.as_ref()?.as_object()?;
            if !ls.get("active").and_then(Value::as_bool).unwrap_or(false) {
                return None;
            }
            let live_i = ls.get("lot_idx").and_then(Value::as_u64)? as usize;
            let lv = auc.lots.get(live_i)?;
            (!is_lot_sweepable(db, lv) && lot_matches_starred(&auc.id, lv, live_i, starred_lot_ids))
                .then(|| lot_canonical_id(lv, live_i))
        });
        if let Some(landed_lot_id) = landed {
            return SkipStarredOutcome {
                ok: true,
                reason: String::new(),
                skipped_lots: skipped,
                landed_lot_id,
            };
        }
        let still_active = db.auctions.get(aid).is_some_and(|auc| {
            auc.live_state
                .as_ref()
                .and_then(|ls| ls.get("active"))
                .and_then(Value::as_bool)
                .unwrap_or(false)
        });
        if !still_active {
            return SkipStarredOutcome::fail("auction_closed");
        }
    }
    let active = db.auctions.get(aid).is_some_and(|auc| {
        auc.live_state
            .as_ref()
            .and_then(|ls| ls.get("active"))
            .and_then(Value::as_bool)
            .unwrap_or(false)
    });
    SkipStarredOutcome::fail(if active {
        "no_starred_lot"
    } else {
        "auction_closed"
    })
}

#[cfg(test)]
mod tests {
    use super::super::bidding::{
        auction_bid, auction_enter, auction_proxy_bid, create_announced_auction,
    };
    use super::*;
    use sim_core::{AuctionId, PlaceId, RegionId, SectId};
    use sim_data::{MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord};
    use sim_state::{Holder, MarketKey};

    #[test]
    fn english_counter_bid_proxy_min_raise_and_next_lot_bidders() {
        let mut db = WorldDb::new();
        let r1: RegionId = "r1".parse().unwrap_or_else(|_| unreachable!());
        let s1: SectId = "s1".parse().unwrap_or_else(|_| unreachable!());
        let l1 = PlaceId::from_u32(1).unwrap_or_else(|| unreachable!());
        let p1 = PersonId::from_u32(1).unwrap_or_else(|| unreachable!());
        let p2 = PersonId::from_u32(2).unwrap_or_else(|| unreachable!());
        db.regions.insert_with_id(
            r1,
            RegionRecord {
                id: "r1".to_owned(),
                holder: Some(json!("s1")),
                ..RegionRecord::default()
            },
        );
        db.places.insert_with_id(
            l1,
            PlaceRecord {
                id: "l1".to_owned(),
                kind: Some("city".to_owned()),
                region_id: Some("r1".to_owned()),
                holder: Some(json!("s1")),
                market: Some(true),
                ..PlaceRecord::default()
            },
        );
        db.upsert_sect(
            s1,
            SectRecord {
                id: "s1".to_owned(),
                status: Some("active".to_owned()),
                ..SectRecord::default()
            },
        );
        db.upsert_person(
            p1,
            PersonRecord {
                id: "p1".to_owned(),
                alive: true,
                is_player: true,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        db.upsert_person(
            p2,
            PersonRecord {
                id: "p2".to_owned(),
                alive: true,
                is_player: false,
                realm_index: 2,
                location_id: Some("l1".to_owned()),
                ..PersonRecord::default()
            },
        );
        let mut mf = OrdMap::new();
        mf.insert("id".to_owned(), json!("mk:s1"));
        mf.insert("sect_id".to_owned(), json!("s1"));
        mf.insert("regions".to_owned(), json!(["r1"]));
        db.markets.insert(
            "mk:s1".to_owned(),
            MarketRecord {
                id: "mk:s1".to_owned(),
                fields: mf,
            },
        );
        db.ledger.set_player_id_raw(Some(p1));
        db.ledger.seed_balance(&Holder::Player, 50_000.0);
        db.ledger.seed_balance(&Holder::Npc(p2), 20_000.0);
        db.ledger
            .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 10_000.0);
        db.next_ids.insert("items".to_owned(), 10);
        db.next_ids.insert("auctions".to_owned(), 10);

        let auc_id = create_announced_auction(&mut db, "l1", 10, 14, 4, 11).unwrap_or_default();
        assert!(!auc_id.is_empty());
        let aid: AuctionId =
            sim_state::parse_prefixed_id("c", &auc_id).unwrap_or_else(|| unreachable!());
        let (reserve0, v_app0) = {
            let auc = db.auctions.get_mut(aid);
            assert!(auc.is_some());
            if let Some(a) = auc {
                a.status = "open".to_owned();
                if let Some(obj) = a.lots[0].as_object_mut() {
                    obj.insert("v_appraised".to_owned(), json!(600));
                    obj.insert("reserve".to_owned(), json!(500));
                }
                if a.lots.len() > 1
                    && let Some(obj) = a.lots[1].as_object_mut()
                {
                    obj.insert("consignor_id".to_owned(), json!("p2"));
                }
                (500_i64, 600_i64)
            } else {
                (500_i64, 600_i64)
            }
        };
        let _ = v_app0;

        assert!(auction_enter(&mut db, p1, &auc_id).ok);
        // 1st bid at reserve MUST trigger NPC counter-bid rather than settling immediately!
        let r1_bid = auction_bid(&mut db, p1, &auc_id, reserve0, 14);
        assert!(r1_bid.ok);
        assert!(!r1_bid.lot_settled);
        assert_eq!(r1_bid.leader_id, "p2");
        assert!(r1_bid.current_bid > reserve0);

        // Proxy bid of 20,000 must win by min-raise above p2's WTP cap (~810), NOT 20,000!
        let prx = auction_proxy_bid(&mut db, p1, &auc_id, 20_000, 14);
        assert!(prx.ok);
        assert!(prx.lot_settled);
        assert!(prx.current_bid < 2_000, "paid {}", prx.current_bid);

        // Lot 1 consigned by p2 MUST exclude p2 when `advance_live_lot` recomputes bidders!
        let lot1_bidders = db
            .auctions
            .get(aid)
            .and_then(|a| a.live_state.as_ref())
            .and_then(|ls| ls.get("bidders"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        assert!(
            lot1_bidders
                .iter()
                .all(|b| b.get("npc_id").and_then(Value::as_str) != Some("p2"))
        );
    }
}
