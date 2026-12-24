//! Auction scheduling, fee formulas, venue health checks, bidder pools, and deposit refunds.
//!
//! Mirrors `src/gameplay/economy/market_auctions_pool.gd`.

use serde_json::{Value, json};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, SectId, fnv1a_32_str, gmath};
use sim_data::EventRecord;
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};

use crate::economy::{economy_config, market_of_region, npc_cash_max};

/// Item owner prefix for lots held by an active auction.
pub const AUCTION_OWNER_PREFIX: &str = "auction:";
/// Item owner prefix for a player's non-decaying Place Claim Box.
pub const CLAIM_OWNER_PREFIX: &str = "claim:";
/// Deferred fallen-sect refund key queued on `person.extras`.
pub const PENDING_REFUND_KEY: &str = "_pending_auc_refund";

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

/// True when `place_id` is scheduled to fire an auction on absolute season `s_abs`.
#[must_use]
pub fn is_scheduled_season(place_id: &str, s_abs: i64, stagger_mod: i64) -> bool {
    let m = stagger_mod.max(1);
    let phase = i64::from(fnv1a_32_str(&format!("auc_sched:{place_id}"))) % m;
    gmath::posmod(s_abs + phase, m) == 0
}

/// Next absolute season `>= s_abs` when `place_id` hosts an auction.
#[must_use]
pub fn next_fire_season(place_id: &str, s_abs: i64, stagger_mod: i64) -> i64 {
    let m = stagger_mod.max(1);
    let phase = i64::from(fnv1a_32_str(&format!("auc_sched:{place_id}"))) % m;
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

/// True when a venue's holding sect has fallen (both holder and market sect inactive).
#[must_use]
pub fn is_venue_closed(db: &WorldDb, place_id: &str) -> bool {
    let (h, m) = active_holder_and_market_sect(db, place_id);
    h.is_empty() && m.is_empty()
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

/// Initializes per-sect surplus auction support budgets (`sect_support_frac * max(0, Tr - reserve)`).
#[must_use]
pub fn init_sect_auction_budgets(db: &WorldDb, is_great_seat: bool) -> OrdMap<String, i64> {
    let cfg = economy_config();
    let frac = cfg.auction.sect_support_frac * if is_great_seat { 1.5 } else { 1.0 };
    let rmult = 1.0 + cfg.money.reserve_mult;
    let stipends = db.ledger.stipends_by_sect();
    let mut out = OrdMap::new();
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() != Some("active") {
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

/// Collects candidate living NPC bidders in `region_id` sorted deterministically by cash desc then ID asc.
#[must_use]
pub fn regional_bidder_pool(
    db: &WorldDb,
    region_id: &str,
    exclude_id: Option<PersonId>,
) -> Vec<PersonId> {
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
        if !region_id.is_empty() && p_reg != region_id {
            continue;
        }
        let cash = npc_cash_max(db, p);
        if cash > 0 {
            pool.push((pid, cash));
        }
    }
    pool.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp_lex(b.0)));
    pool.into_iter().map(|(pid, _)| pid).collect()
}

/// Builds a per-region sorted bidder pool in one pass over `db.living()` using dense place lookups.
pub(crate) fn build_region_bidder_pool_for(db: &WorldDb, region_id: &str) -> Vec<(PersonId, i64)> {
    let mut match_place = vec![false; db.places.next_id() as usize + 1];
    if !region_id.is_empty() {
        for (pl_id, pl) in db.places.iter() {
            if pl.region_id.as_deref() == Some(region_id) {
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
        if cash > 0 {
            pool.push((pid, cash));
        }
    }
    pool.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp_lex(b.0)));
    pool
}

/// Builds a fast region_id -> active market_sect_id lookup table once per tick.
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
        let active = !msid.is_empty()
            && msid
                .parse::<SectId>()
                .ok()
                .and_then(|sid| db.sects.get(sid))
                .is_some_and(|s| s.status.as_deref() == Some("active"));
        if !active {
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

/// Fast venue-closed check using a precomputed `region_market_sects` table.
pub(crate) fn is_venue_closed_fast(
    db: &WorldDb,
    place: &sim_data::PlaceRecord,
    region_market_sects: &OrdMap<String, String>,
) -> bool {
    let holder_raw = place.holder.as_ref().and_then(Value::as_str).unwrap_or("");
    let holder_active = !holder_raw.is_empty()
        && holder_raw
            .parse::<SectId>()
            .ok()
            .and_then(|sid| db.sects.get(sid))
            .is_some_and(|s| s.status.as_deref() == Some("active"));
    if holder_active {
        return false;
    }
    !place
        .region_id
        .as_deref()
        .is_some_and(|rid| region_market_sects.contains_key(&rid.to_owned()))
}

/// Cancels pending lots belonging to dead NPC consignors or destroyed items inside `auc_id`.
pub fn sweep_dead_npc_lots(db: &mut WorldDb, aid: sim_core::AuctionId) -> usize {
    let (place_id, lots) = match db.auctions.get(aid) {
        Some(a) => (a.place_id.clone(), a.lots.clone()),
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
        let iid_s = lot
            .get("item_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let item_destroyed = iid_s.parse::<ItemId>().ok().is_none_or(|iid| {
            db.items.get(iid).is_none_or(|it| {
                it.extras
                    .get("destroyed_year")
                    .is_some_and(|v| !v.is_null())
            })
        });
        if item_destroyed {
            if let Some(obj) = lot.as_object_mut() {
                obj.insert("status".to_owned(), Value::String("cancelled".to_owned()));
            }
            swept += 1;
            continue;
        }
        let cid_s = lot
            .get("consignor_id")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if cid_s.is_empty() {
            continue;
        }
        let consignor_alive = cid_s
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .is_some_and(|p| p.alive);
        if !consignor_alive {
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
    if swept > 0
        && let Some(auc) = db.auctions.get_mut(aid)
    {
        auc.lots = updated;
    }
    swept
}

/// Refunds a non-escrow deposit to `person_id` from a real funded market pool or sect treasury
/// (NEVER from a phantom stash and NEVER via `mint()`), returning the actual moved amount.
pub fn refund_person_deposit(db: &mut WorldDb, person_id: PersonId, amount: i64) -> i64 {
    if amount <= 0 {
        return 0;
    }
    let want = amount as f64;
    let source = find_funded_refund_source(db, person_id, want);
    let Some(src) = source else {
        let marked_player = db.ledger.player_id() == Some(person_id)
            || db.people.get(person_id).is_some_and(|p| p.is_player);
        if marked_player && let Some(p) = db.people.get_mut(person_id) {
            let prev = p
                .extras
                .get(&PENDING_REFUND_KEY.to_owned())
                .and_then(Value::as_i64)
                .unwrap_or(0);
            p.extras
                .insert(PENDING_REFUND_KEY.to_owned(), json!(prev + amount));
        }
        return 0;
    };
    let dest = if db.ledger.player_id() == Some(person_id) {
        Holder::Player
    } else {
        Holder::Npc(person_id)
    };
    db.ledger
        .transfer(
            &src,
            &dest,
            want,
            &MoneyCause::Custom("auction_refund".to_owned()),
        )
        .map_or(0, |moved| gmath::floori(moved + 1e-6))
}

fn find_funded_refund_source(db: &WorldDb, person_id: PersonId, want: f64) -> Option<Holder> {
    if let Some(sid) = db.people.get(person_id).and_then(|p| p.parsed_sect_id()) {
        let h = Holder::Sect(sid);
        if db.ledger.balance(&h) + 1e-9 >= want {
            return Some(h);
        }
    }
    for (mk, m) in db.markets.iter() {
        if !mk.starts_with("mk:") {
            continue;
        }
        if let Some(msid) = m.fields.get("sect_id").and_then(Value::as_str)
            && !msid.is_empty()
        {
            let h = Holder::Pool(sim_state::MarketKey(msid.to_owned()));
            if db.ledger.balance(&h) + 1e-9 >= want {
                return Some(h);
            }
        }
    }
    for (sid, s) in db.sects.iter() {
        if s.status.as_deref() == Some("active") {
            let h = Holder::Sect(sid);
            if db.ledger.balance(&h) + 1e-9 >= want {
                return Some(h);
            }
        }
    }
    None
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

/// Logs an auction news `EventRecord` in `db.events`.
pub fn log_auction_news(db: &mut WorldDb, spec: &AuctionNewsSpec<'_>) {
    let raw = db.alloc_id("events");
    let Some(eid) = sim_core::EventId::from_u32(raw) else {
        return;
    };
    db.upsert_event(
        eid,
        EventRecord {
            id: eid.to_string(),
            year: i64::from(spec.year),
            season: i64::from(spec.season),
            event_type: Some(spec.ev_type.to_owned()),
            text: spec.text.to_owned(),
            news: Some(true),
            places: if spec.place_id.is_empty() {
                Vec::new()
            } else {
                vec![Value::String(spec.place_id.to_owned())]
            },
            data: Some(json!({
                "news": true,
                "auction_id": spec.auc_id,
                "place_id": spec.place_id,
                "fire_season": spec.fire_season,
                "text_key": format!("news.{}", spec.ev_type),
                "text_params": {
                    "place": spec.place_name,
                    "auction_id": spec.auc_id,
                    "fire_season": spec.fire_season,
                },
            })),
            ..EventRecord::default()
        },
    );
}
