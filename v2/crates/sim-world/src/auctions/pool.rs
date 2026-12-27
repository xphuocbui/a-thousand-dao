//! Auction scheduling, fee formulas, venue health checks, bidder pools, and deposit refunds.
//!
//! Mirrors `src/gameplay/economy/market_auctions_pool.gd`.

use serde_json::{Map, Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, SectId, gmath};
use sim_state::{FeeLotKey, Holder, WorldDb, parse_prefixed_id};

use crate::bilingual::{BilingualEvent, log_bilingual};
use crate::economy::{economy_config, market_of_region, npc_cash_max};

pub(crate) use super::pool_refund::refund_person_deposit_scoped;
pub use super::pool_refund::{PENDING_REFUND_KEY, refund_person_deposit};

/// Item owner prefix for lots held by an active auction.
pub const AUCTION_OWNER_PREFIX: &str = "auction:";
/// Item owner prefix for a player's non-decaying Place Claim Box.
pub const CLAIM_OWNER_PREFIX: &str = "claim:";

/// Owner key for items held in escrow by `auction_id`.
#[must_use]
pub fn auction_owner(auction_id: &str) -> String {
    format!("{AUCTION_OWNER_PREFIX}{auction_id}")
}

/// Owner key for `person_id`'s Claim Box at `place_id`.
#[must_use]
pub fn claim_owner(place_id: &str, person_id: &str) -> String {
    format!("{CLAIM_OWNER_PREFIX}{place_id}:{person_id}")
}

/// Effective auction stagger modulus: `16` when `auction_mult ≈ 1.0`, else `max(4, round(16 / auction_mult))`.
#[must_use]
pub fn effective_stagger_mod(auction_mult: f64) -> i64 {
    let base = economy_config().auction.stagger_mod.max(1);
    if (auction_mult - 1.0).abs() < 1e-5 {
        base
    } else {
        gmath::round((base as f64) / auction_mult.max(0.01)).max(4.0) as i64
    }
}

fn schedule_phase(place_id: &str, m: i64) -> i64 {
    if m <= 1 {
        return 0;
    }
    let hi = (m.min(i64::from(i32::MAX)) - 1) as i32;
    i64::from(GodotPcg32::keyed_str(&format!("auc_sched:{place_id}")).randi_range(0, hi))
}

/// True when `place_id` is scheduled to fire an auction on absolute season `s_abs`.
#[must_use]
pub fn is_scheduled_season(place_id: &str, s_abs: i64, stagger_mod: i64) -> bool {
    let m = stagger_mod.max(1);
    let phase = schedule_phase(place_id, m);
    gmath::posmod(s_abs + phase, m) == 0
}

/// Next absolute season `>= s_abs` when `place_id` hosts an auction.
#[must_use]
pub fn next_fire_season(place_id: &str, s_abs: i64, stagger_mod: i64) -> i64 {
    let m = stagger_mod.max(1);
    let phase = schedule_phase(place_id, m);
    let rem = gmath::posmod(s_abs + phase, m);
    if rem == 0 { s_abs } else { s_abs + (m - rem) }
}

/// Minimum bid step `max(bid_step_min, ceil(bid_step_rate * bid - 1e-9))`.
#[must_use]
pub fn bid_step(bid: i64) -> i64 {
    let cfg = &economy_config().auction;
    let rate_step = gmath::ceili(cfg.bid_step_rate * (bid.max(0) as f64) - 1e-9);
    cfg.bid_step_min.max(1).max(rate_step)
}

/// Player listing fee deposit `max(1, floor(listing_fee_rate * v_appraised))` (`2%` default).
#[must_use]
pub fn listing_fee_of(v_app: i64) -> i64 {
    let rate = economy_config().auction.listing_fee_rate;
    gmath::floori(rate * (v_app.max(1) as f64)).max(1)
}

/// House lot reserve `max(1, ceil(house_reserve_mult * v_appraised - 1e-6))`.
#[must_use]
pub fn house_reserve_of(v_app: i64) -> i64 {
    let mult = economy_config().auction.house_reserve_mult;
    gmath::ceili(mult * (v_app.max(1) as f64) - 1e-6).max(1)
}

/// NPC consignment reserve `max(1, ceil(npc_reserve_mult * v_appraised - 1e-6))`.
#[must_use]
pub fn npc_reserve_of(v_app: i64) -> i64 {
    let mult = economy_config().auction.npc_reserve_mult;
    gmath::ceili(mult * (v_app.max(1) as f64) - 1e-6).max(1)
}

/// Maximum allowed player reserve `max(listing_fee, floor(player_reserve_max_mult * v_appraised))`.
#[must_use]
pub fn player_reserve_max_of(v_app: i64) -> i64 {
    let max_mult = economy_config().auction.player_reserve_max_mult;
    listing_fee_of(v_app).max(gmath::floori(max_mult * (v_app.max(1) as f64)))
}

/// Looks up `(grand_venue_id, specialty_categories, sealed_screen)` for `place` from `economy.json`,
/// matching `continent_id`, then numeric `id`, then case-insensitive `name` (`market_auctions.gd:287-333`).
pub(crate) fn grand_venue_for_place(
    place: &sim_data::PlaceRecord,
) -> Option<(i64, Vec<String>, bool)> {
    let venues = &economy_config().grand_auctions.venues;
    if venues.is_empty() {
        return None;
    }
    let mut best_idx = usize::MAX;
    let p_cid = place.continent_id.filter(|&c| c >= 0);
    if let Some(cid) = p_cid
        && let Some((idx, _)) = venues.iter().enumerate().find(|(_, v)| v.place_id == cid)
    {
        best_idx = idx;
    }
    if let Some(pid_num) = place
        .id
        .strip_prefix('l')
        .unwrap_or(&place.id)
        .trim()
        .parse::<i64>()
        .ok()
        .filter(|&n| n >= 0 && Some(n) != p_cid)
        && let Some((idx, _)) = venues
            .iter()
            .enumerate()
            .find(|(_, v)| v.place_id == pid_num)
        && idx < best_idx
    {
        best_idx = idx;
    }
    if best_idx > 0 {
        let p_name_l = place.name.trim().to_lowercase();
        if !p_name_l.is_empty()
            && let Some((idx, _)) = venues
                .iter()
                .enumerate()
                .find(|(_, v)| v.place_name.trim().to_lowercase() == p_name_l)
            && idx < best_idx
        {
            best_idx = idx;
        }
    }
    let venue = venues.get(best_idx)?;
    let sealed = venue.flagship || venue.co_host_sect == "thien_bao";
    Some((venue.place_id, venue.specialty_categories.clone(), sealed))
}

/// Returns regions whose Great Seat currently holds an `"announced"` auction (pausing `s_spend` for realm >= 2).
#[must_use]
pub fn s_spend_paused_regions(db: &WorldDb) -> OrdMap<String, ()> {
    let mut out = OrdMap::new();
    for (_, auc) in db.auctions.iter() {
        if auc.status == "announced" && auc.is_great_seat && !auc.region_id.is_empty() {
            out.insert(auc.region_id.clone(), ());
        }
    }
    out
}

/// Resolves `(holder_sect_id, market_sect_id)` for `place_id` (empty strings if fallen/missing).
#[must_use]
pub fn active_holder_and_market_sect(db: &WorldDb, place_id: &str) -> (String, String) {
    let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", place_id) else {
        return (String::new(), String::new());
    };
    let Some(place) = db.places.get(pl_id) else {
        return (String::new(), String::new());
    };
    let holder_raw = place.holder.as_ref().and_then(Value::as_str).unwrap_or("");
    let holder_active = !holder_raw.is_empty()
        && holder_raw
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref() == Some("active"));
    let holder_id = if holder_active {
        holder_raw.to_owned()
    } else {
        String::new()
    };

    let mkt_sect = place
        .region_id
        .as_deref()
        .map(|rid| market_of_region(db, rid))
        .and_then(|mk| {
            db.markets
                .get(&mk)
                .and_then(|m| m.fields.get("sect_id"))
                .and_then(Value::as_str)
                .map(str::to_owned)
        })
        .unwrap_or_default();
    let market_active = !mkt_sect.is_empty()
        && mkt_sect
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref() == Some("active"));
    let market_sect_id = if market_active {
        mkt_sect
    } else {
        String::new()
    };
    (holder_id, market_sect_id)
}

fn sect_is_active(db: &WorldDb, sid_s: &str) -> bool {
    sid_s
        .parse::<SectId>()
        .ok()
        .and_then(|sid| db.sects.get(sid))
        .is_some_and(|s| s.status.as_deref() == Some("active"))
}

fn place_explicitly_closed(place: &sim_data::PlaceRecord) -> bool {
    place.extras.get("closed").and_then(Value::as_bool) == Some(true)
        || place.extras.get("destroyed").and_then(Value::as_bool) == Some(true)
        || place
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
}

/// True when a venue is closed, matching v1 `market_auctions.gd:411-440`:
/// checks `holder`/`sect_id` first, else regional `market_sect_id`, else `false` (open).
#[must_use]
pub fn is_venue_closed(db: &WorldDb, place_id: &str) -> bool {
    let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", place_id) else {
        return true;
    };
    let Some(place) = db.places.get(pl_id) else {
        return true;
    };
    if place_explicitly_closed(place) {
        return true;
    }
    for sid_opt in [
        place.holder.as_ref().and_then(Value::as_str),
        place.sect_id.as_deref(),
    ] {
        if let Some(sid_s) = sid_opt.filter(|s| !s.is_empty()) {
            return !sect_is_active(db, sid_s);
        }
    }
    if let Some(rid) = place.region_id.as_deref() {
        let mk = market_of_region(db, rid);
        if let Some(msid) = db
            .markets
            .get(&mk)
            .and_then(|m| m.fields.get("sect_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            return !sect_is_active(db, msid);
        }
    }
    false
}

/// True when `auc` contains any pending lot consigned by `player_id`.
#[must_use]
pub fn auction_has_player_lot(auc: &sim_data::AuctionRecord, player_id: Option<PersonId>) -> bool {
    let Some(pid) = player_id else {
        return false;
    };
    let pid_str = pid.to_string();
    auc.lots.iter().any(|l| {
        l.get("consignor_id").and_then(Value::as_str) == Some(pid_str.as_str())
            && l.get("status").and_then(Value::as_str).unwrap_or("pending") == "pending"
    })
}

/// Initializes per-sect surplus auction support budgets at Great Seats (`market_auctions_pool.gd`).
#[must_use]
pub fn init_sect_auction_budgets(db: &WorldDb, is_great_seat: bool) -> OrdMap<String, i64> {
    let mut out = OrdMap::new();
    if !is_great_seat {
        return out;
    }
    let cfg = economy_config();
    let frac = cfg.auction.sect_support_frac;
    // Match v1 `market_auctions_pool.gd`: `reserve_mult` (`8x`), not `1.0 + reserve_mult` (`9x`).
    let rmult = cfg.money.reserve_mult;
    let stipends = db.ledger.stipends_by_sect();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active")
            || matches!(s.state.as_deref(), Some("strained" | "collapsing"))
        {
            continue;
        }
        let sid_s = sid.to_string();
        let tr = db.ledger.balance(&Holder::Sect(sid));
        let stip = stipends.get(&sid_s).copied().unwrap_or(0.0);
        let cost = s.cash_costs.as_ref().and_then(Value::as_f64).unwrap_or(0.0);
        let surplus = (tr - rmult * (stip + cost)).max(0.0);
        let budget = gmath::floori(surplus * frac);
        if budget > 0 {
            out.insert(sid_s, budget);
        }
    }
    out
}

/// Collects candidate living NPC bidders across the venue's market regions sorted deterministically by cash desc then ID asc.
#[must_use]
pub fn regional_bidder_pool(
    db: &WorldDb,
    region_id: &str,
    exclude_id: Option<PersonId>,
) -> Vec<PersonId> {
    let mkt_regs = market_regions_for(db, region_id);
    let mut pool: Vec<(PersonId, i64)> = Vec::new();
    for &pid in db.living() {
        if Some(pid) == exclude_id {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast {
            continue;
        }
        let p_reg = p
            .location_id
            .as_deref()
            .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
            .and_then(|pl| db.places.get(pl))
            .and_then(|pl| pl.region_id.as_deref())
            .unwrap_or("");
        if !region_id.is_empty() && !mkt_regs.iter().any(|r| r == p_reg) {
            continue;
        }
        let cash = npc_cash_max(db, p);
        let is_elder = matches!(p.sect_rank.as_deref(), Some("truong_lao" | "tong_chu"))
            && p.sect_id.as_deref().is_some_and(|s| !s.is_empty());
        if cash > 0 || is_elder {
            pool.push((pid, cash));
        }
    }
    pool.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp_lex(b.0)));
    pool.into_iter().map(|(pid, _)| pid).collect()
}

pub(super) fn market_regions_for(db: &WorldDb, region_id: &str) -> Vec<String> {
    if region_id.is_empty() {
        return Vec::new();
    }
    let mk = market_of_region(db, region_id);
    if !mk.is_empty()
        && let Some(rec) = db.markets.get(&mk)
    {
        let regs: Vec<String> = match rec.fields.get("regions") {
            Some(Value::Object(m)) => m.keys().cloned().collect(),
            Some(Value::Array(arr)) => arr
                .iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect(),
            _ => Vec::new(),
        };
        if !regs.is_empty() {
            return regs;
        }
    }
    vec![region_id.to_owned()]
}

/// Builds a per-market sorted bidder pool in one pass over `db.living()` using dense place lookups.
/// Appends continent-wide Great-Seat visitors strictly iff `is_great_seat == true` (`RC16-3A-P1-04`).
pub(crate) fn build_region_bidder_pool_for(
    db: &WorldDb,
    region_id: &str,
    is_great_seat: bool,
    market_sect_id: &str,
) -> Vec<(PersonId, i64)> {
    let mkt_regs = market_regions_for(db, region_id);
    let mut match_place = vec![false; db.places.next_id() as usize + 1];
    if !region_id.is_empty() {
        for (pl_id, pl) in db.places.iter() {
            if pl
                .region_id
                .as_deref()
                .is_some_and(|r| mkt_regs.iter().any(|mr| mr == r))
            {
                let idx = pl_id.as_u32() as usize;
                if idx < match_place.len() {
                    match_place[idx] = true;
                }
            }
        }
    }
    let reserves = crate::economy::reserve_by_realm();
    let max_rl = reserves.len().saturating_sub(1);
    let mut pool: Vec<(PersonId, i64)> = Vec::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast {
            continue;
        }
        if !region_id.is_empty() {
            let ok = p
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                .and_then(|pl| match_place.get(pl.as_u32() as usize).copied())
                .unwrap_or(false);
            if !ok {
                continue;
            }
        }
        let bal = db.ledger.person_balance(pid);
        let idx = (p.realm_index.max(0) as usize).min(max_rl);
        let reserve = reserves.get(idx).copied().unwrap_or(0.0);
        let cash = gmath::floori((bal - reserve).max(0.0)).max(0);
        let is_elder = matches!(p.sect_rank.as_deref(), Some("truong_lao" | "tong_chu"))
            && p.sect_id.as_deref().is_some_and(|s| !s.is_empty());
        if cash > 0 || is_elder {
            pool.push((pid, cash));
        }
    }
    pool.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp_lex(b.0)));
    if is_great_seat && !region_id.is_empty() {
        let msid_opt = (!market_sect_id.is_empty()).then_some(market_sect_id);
        super::pool_visitors::append_great_seat_visitors(db, region_id, msid_opt, &mut pool);
    }
    pool
}

/// Builds a fast `region_id -> raw_market_sect_id` lookup table once per tick.
pub(crate) fn build_region_market_sect_map(db: &WorldDb) -> OrdMap<String, String> {
    let mut out = OrdMap::new();
    for mk in crate::economy::sorted_market_keys(db) {
        let Some(rec) = db.markets.get(&mk) else {
            continue;
        };
        let msid = rec
            .fields
            .get("sect_id")
            .and_then(Value::as_str)
            .unwrap_or("");
        if msid.is_empty() {
            continue;
        }
        match rec.fields.get("regions") {
            Some(Value::Object(m)) => {
                for r in m.keys() {
                    if !out.contains_key(r) {
                        out.insert(r.clone(), msid.to_owned());
                    }
                }
            }
            Some(Value::Array(arr)) => {
                for rv in arr {
                    if let Some(r) = rv.as_str() {
                        let key = r.to_owned();
                        if !out.contains_key(&key) {
                            out.insert(key, msid.to_owned());
                        }
                    }
                }
            }
            _ => {}
        }
    }
    out
}

/// Fast venue-closed check matching v1 `market_auctions.gd:411-440`.
pub(crate) fn is_venue_closed_fast(
    db: &WorldDb,
    place: &sim_data::PlaceRecord,
    region_market_sects: &OrdMap<String, String>,
) -> bool {
    if place_explicitly_closed(place) {
        return true;
    }
    for sid_opt in [
        place.holder.as_ref().and_then(Value::as_str),
        place.sect_id.as_deref(),
    ] {
        if let Some(sid_s) = sid_opt.filter(|s| !s.is_empty()) {
            return !sect_is_active(db, sid_s);
        }
    }
    if let Some(rid) = place.region_id.as_deref()
        && let Some(msid) = region_market_sects.get(&rid.to_owned())
    {
        return !sect_is_active(db, msid);
    }
    false
}

/// Immediately settles any stray ledger balance on a dead non-player NPC so escrow release
/// never breaches `dead_non_player_lt_nz == 0` (`RC3A-P0-02`, `IC-W14-M2-07`).
pub(super) fn settle_dead_npc_balance_if_needed(db: &mut WorldDb, pid: PersonId) {
    if db.ledger.player_id() == Some(pid) {
        return;
    }
    if db.people.get(pid).is_some_and(|p| p.alive) {
        return;
    }
    if db.ledger.balance(&Holder::Npc(pid)) > 0.0 {
        let _ = crate::economy::settle_death(db, economy_config(), pid, None, false);
    }
}

struct LotDepositRelease<'a> {
    auc_id: &'a str,
    lot_id: &'a str,
    cid_s: &'a str,
    rfee: i64,
    escrow_held: bool,
    market_sid: &'a str,
    holder_sid: &'a str,
}

/// Releases a lot's `FeeLotKey` escrow (immediately settling dead non-player purses through
/// `economy::settle_death`) or refunds a legacy non-escrow deposit strictly for living/player
/// consignors (`RC3A-P0-02`, `IC-W14-M2-07`).
fn release_or_settle_lot_deposit(db: &mut WorldDb, req: &LotDepositRelease<'_>) -> bool {
    if req.rfee <= 0 {
        return true;
    }
    let cpid = req.cid_s.parse::<PersonId>().ok();
    if req.escrow_held {
        let fk = FeeLotKey(format!("{}:{}", req.auc_id, req.lot_id));
        let Ok(hold) = db.ledger.release_fee(&fk) else {
            return false;
        };
        let payer_pid = if hold.payer == "player" {
            None
        } else {
            hold.payer.parse::<PersonId>().ok().or(cpid)
        };
        if let Some(pid) = payer_pid {
            settle_dead_npc_balance_if_needed(db, pid);
        }
        return true;
    }
    if let Some(pid) = cpid {
        let is_player = db.ledger.player_id() == Some(pid);
        let alive = db.people.get(pid).is_some_and(|p| p.alive);
        if is_player || alive {
            let _ = refund_person_deposit_scoped(db, pid, req.rfee, req.market_sid, req.holder_sid);
        }
    }
    true
}

/// Cancels pending lots belonging to dead NPC consignors or destroyed items inside `aid`,
/// releasing any held `FeeLotKey` escrow and settling dead-NPC purses before clearing lot flags.
pub fn sweep_dead_npc_lots(db: &mut WorldDb, aid: sim_core::AuctionId) -> usize {
    let (auc_id_s, place_id, market_sid, holder_sid, lots) = match db.auctions.get(aid) {
        Some(a) => (
            a.id.clone(),
            a.place_id.clone(),
            a.market_sect_id.clone(),
            a.holder_sect_id.clone(),
            a.lots.clone(),
        ),
        None => return 0,
    };
    let mut updated = lots;
    let mut swept = 0usize;
    for lot in &mut updated {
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
        let iid_s = lot
            .get("item_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let cid_s = lot
            .get("consignor_id")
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
        let item_destroyed = iid_s.parse::<ItemId>().ok().is_none_or(|iid| {
            db.items.get(iid).is_none_or(|it| {
                it.extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
            })
        });
        if item_destroyed {
            let released = release_or_settle_lot_deposit(
                db,
                &LotDepositRelease {
                    auc_id: &auc_id_s,
                    lot_id: &lot_id,
                    cid_s: &cid_s,
                    rfee,
                    escrow_held,
                    market_sid: &market_sid,
                    holder_sid: &holder_sid,
                },
            );
            if released {
                if let Some(obj) = lot.as_object_mut() {
                    obj.insert("status".to_owned(), Value::String("cancelled".to_owned()));
                    obj.insert("reserved_listing_fee".to_owned(), json!(0));
                    obj.insert("escrow_held".to_owned(), json!(false));
                }
                swept += 1;
            }
            continue;
        }
        if cid_s.is_empty() {
            continue;
        }
        let consignor_alive = cid_s
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .is_some_and(|p| p.alive);
        if !consignor_alive {
            let released = release_or_settle_lot_deposit(
                db,
                &LotDepositRelease {
                    auc_id: &auc_id_s,
                    lot_id: &lot_id,
                    cid_s: &cid_s,
                    rfee,
                    escrow_held,
                    market_sid: &market_sid,
                    holder_sid: &holder_sid,
                },
            );
            if released {
                if let Some(obj) = lot.as_object_mut() {
                    obj.insert("status".to_owned(), Value::String("cancelled".to_owned()));
                    obj.insert("reserved_listing_fee".to_owned(), json!(0));
                    obj.insert("escrow_held".to_owned(), json!(false));
                }
                if let Ok(iid) = iid_s.parse::<ItemId>() {
                    super::clear_consigned_flags(db, iid);
                    let _ = db.set_item_owner(iid, Some(place_id.clone()));
                    if let Some(it) = db.items.get_mut(iid) {
                        it.lost = Some(true);
                    }
                }
                swept += 1;
            }
        }
    }
    if swept > 0
        && let Some(auc) = db.auctions.get_mut(aid)
    {
        auc.lots = updated;
    }
    swept
}

/// Parameters for recording an auction news event.
#[derive(Debug, Clone, Copy)]
pub struct AuctionNewsSpec<'a> {
    pub year: i32,
    pub season: u32,
    pub ev_type: &'a str,
    pub auc_id: &'a str,
    pub place_id: &'a str,
    pub place_name: &'a str,
    pub fire_season: i64,
    pub text: &'a str,
}

/// Logs a bilingual auction news `EventRecord` in `db.events`.
pub fn log_auction_news(db: &mut WorldDb, spec: &AuctionNewsSpec<'_>) {
    log_auction_news_with_data(db, spec, &[]);
}

/// Logs a bilingual auction news `EventRecord` with extra `data` fields (e.g. `total_hammer`
/// on `auction_settled`, `IC-W14-M2-06`).
pub(crate) fn log_auction_news_with_data(
    db: &mut WorldDb,
    spec: &AuctionNewsSpec<'_>,
    extra: &[(&str, Value)],
) {
    let vi = match spec.ev_type {
        "auction_announced" => format!("{} công bố Đấu Giá Hội sắp khai mạc.", spec.place_name),
        "auction_opened" => format!("Đấu Giá Hội tại {} đã khai mạc mùa này.", spec.place_name),
        "auction_settled" => format!("Đấu Giá Hội tại {} đã bế mạc.", spec.place_name),
        "auction_cancelled" => format!(
            "Đấu Giá Hội tại {} bị hủy bỏ sau biến cố tông môn.",
            spec.place_name
        ),
        _ => spec.text.to_owned(),
    };
    let mut data = Map::new();
    data.insert("news".to_owned(), json!(true));
    data.insert("auction_id".to_owned(), json!(spec.auc_id));
    data.insert("place_id".to_owned(), json!(spec.place_id));
    data.insert("fire_season".to_owned(), json!(spec.fire_season));
    for (k, v) in extra {
        data.insert((*k).to_owned(), v.clone());
    }
    data.insert(
        "text_key".to_owned(),
        json!(format!("news.{}", spec.ev_type)),
    );
    data.insert(
        "text_params".to_owned(),
        json!({
            "place": spec.place_name,
            "auction_id": spec.auc_id,
            "fire_season": spec.fire_season,
        }),
    );
    let _ = log_bilingual(
        db,
        BilingualEvent {
            year: i64::from(spec.year),
            season: i64::from(spec.season),
            event_type: spec.ev_type.to_owned(),
            en: spec.text.to_owned(),
            vi,
            places: if spec.place_id.is_empty() {
                Vec::new()
            } else {
                vec![spec.place_id.to_owned()]
            },
            data,
            news: true,
            ..BilingualEvent::default()
        },
    );
}
