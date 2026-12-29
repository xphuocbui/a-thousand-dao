//! Watch-retained snapshot, Summer expired event-state cleanup, archived-event projection,
//! and Winter auction pruning.

use serde_json::{Map, Value};
use sim_core::{AuctionId, OrdMap, PersonId, SectId};
use sim_state::WorldDb;

use crate::auctions::CLAIM_OWNER_PREFIX;

const EXPIRED_FOLLOWUP_GRACE_SEASONS: i64 = 40;
const EXPIRED_PACING_KEEP_SEASONS: i64 = 200;
const EXPIRED_SEASON_COUNTS_KEEP: i64 = 8;
const CLOSED_LOANS_RETAIN_CAP: usize = 256;
const ARCHIVED_WARS_RETAIN_CAP: usize = 256;
const QUEST_META_SPENT_FACTS_CAP: usize = 512;

/// Allowlisted `data` keys copied into observer `archived_events` (`world_ticker_pruning.gd:1603-1635`, `RC3B-P3-10`).
const ARCHIVED_EVENT_DATA_KEYS: &[&str] = &[
    "prose",
    "kind",
    "outcome",
    "arc_id",
    "family",
    "stage",
    "lineage_id",
    "text_key",
    "text_params",
    "a",
    "b",
    "winner",
    "loser",
    "lead_a",
    "lead_b",
    "person_id",
    "place",
    "place_id",
    "sect_id",
    "lethal",
    "upset",
    "tie_kind",
    "fallback_reason",
    "lineage_parts",
    "name_parts",
];

/// Transient Spring S11 watch-retained telemetry snapshot (`RC3B-P3-01`: never persisted into `db.world.extras`).
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct WatchRetainedSnapshot {
    pub year: i32,
    pub news_keep_years: i64,
    pub agency_keep_years: i64,
    pub retain_full_years: i64,
    pub events_count: usize,
    pub retained_dead_strangers: Vec<String>,
}

/// Computes the transient Spring S11 watch-retained snapshot without mutating persisted `db.world.extras`
/// (`world_ticker.gd:2595-2656`, `RC3B-P3-01`, `RC16-3B-P1-07`).
#[must_use]
pub fn record_s11_watch_retained(
    db: &WorldDb,
    year: i32,
    _player_id: Option<PersonId>,
    news_keep_years: i64,
    agency_keep_years: i64,
    retain_full_years: i64,
) -> WatchRetainedSnapshot {
    let watched = super::collect_watched_ids(db);
    record_s11_watch_retained_with_watched(
        db,
        year,
        news_keep_years,
        agency_keep_years,
        retain_full_years,
        &watched,
    )
}

pub(crate) fn record_s11_watch_retained_with_watched(
    db: &WorldDb,
    year: i32,
    news_keep_years: i64,
    agency_keep_years: i64,
    retain_full_years: i64,
    watched: &super::PersonIdSet,
) -> WatchRetainedSnapshot {
    let mut retained_dead_strangers = Vec::new();
    if !crate::pruning::is_readonly_observer_mode(db) && retain_full_years > 0 {
        let cur_y = i64::from(year);
        for (pid, p) in db.people.iter() {
            if p.alive || p.compacted == Some(true) || p.cast_compacted == Some(true) || p.is_player
            {
                continue;
            }
            let dy = p
                .death_year
                .or_else(|| p.extras.get("died_year").and_then(Value::as_i64));
            if dy.is_none_or(|y| cur_y - y <= retain_full_years) {
                continue;
            }
            let ps = pid.to_string();
            if p.observer_watched == Some(true) || watched.contains(&ps) {
                retained_dead_strangers.push(ps);
            }
        }
        retained_dead_strangers.sort();
    }
    WatchRetainedSnapshot {
        year,
        news_keep_years,
        agency_keep_years,
        retain_full_years,
        events_count: db.events.len(),
        retained_dead_strangers,
    }
}

/// Projects `ev` into a bounded archived-event snapshot matching `world_ticker_pruning.gd:1603-1635`
/// (`RC3B-P3-10`): keeps only allowlisted `data` keys and omits empty optional fields.
pub(super) fn make_archived_event_snapshot(ev: &sim_data::EventRecord, ev_type: &str) -> Value {
    let mut obj = Map::new();
    obj.insert("id".to_owned(), Value::String(ev.id.clone()));
    obj.insert("year".to_owned(), Value::from(ev.year));
    obj.insert("season".to_owned(), Value::from(ev.season));
    obj.insert("type".to_owned(), Value::String(ev_type.to_owned()));
    if !ev.text.is_empty() {
        obj.insert("text".to_owned(), Value::String(ev.text.clone()));
    }
    if !ev.people.is_empty() {
        obj.insert("people".to_owned(), Value::Array(ev.people.clone()));
    }
    if !ev.places.is_empty() {
        obj.insert("places".to_owned(), Value::Array(ev.places.clone()));
    }
    if let Some(Value::Array(sects)) = ev.extras.get("sects")
        && !sects.is_empty()
    {
        obj.insert("sects".to_owned(), Value::Array(sects.clone()));
    }
    if !ev.items.is_empty() {
        obj.insert("items".to_owned(), Value::Array(ev.items.clone()));
    }
    if let Some(Value::Object(src_data)) = ev.data.as_ref() {
        let mut proj = Map::new();
        for &k in ARCHIVED_EVENT_DATA_KEYS {
            if let Some(v) = src_data.get(k) {
                proj.insert(k.to_owned(), v.clone());
            }
        }
        if !proj.is_empty() {
            obj.insert("data".to_owned(), Value::Object(proj));
        }
    }
    Value::Object(obj)
}

fn is_protected_person(p: &sim_data::PersonRecord) -> bool {
    p.is_player
        || ["prior_player", "prior_life", "was_player", "divine_touched"]
            .iter()
            .any(|k| p.extras.get(*k).and_then(Value::as_bool) == Some(true))
}

/// Summer S11 cleanup for expired/dead-root `event_followups`, expired/dead-NPC `event_flags`,
/// and dead-NPC `standing` rows.
pub fn prune_expired_event_state(
    db: &mut WorldDb,
    abs_season: i64,
    player_id: Option<PersonId>,
) -> usize {
    let mut pruned = 0usize;
    let player_str = player_id.map(|p| p.to_string()).unwrap_or_default();

    // 1. Expired event flags via EventStore helper.
    pruned += db.event_store.expire_flags(abs_season);

    // 2. Dead-NPC scoped event flags (exempt player, prior lives, divine-touched).
    let dead_flags: Vec<String> = db
        .event_store
        .flags
        .iter()
        .filter_map(|(k, rec)| {
            let sc = rec.scope_id.trim();
            if sc.is_empty() || sc == "world" || sc == player_str {
                return None;
            }
            let pid = sc.parse::<PersonId>().ok()?;
            let dead = db
                .people
                .get(pid)
                .is_none_or(|p| !p.alive && !is_protected_person(p));
            dead.then(|| k.clone())
        })
        .collect();
    for k in dead_flags {
        let _ = db.event_store.remove_flag(&k);
        pruned += 1;
    }

    // 3. Expired / dead-root event follow-ups (exempt player, prior lives, divine-touched).
    let stale_fu: Vec<String> = db
        .event_store
        .followups
        .iter()
        .filter_map(|(k, fu)| {
            let root = fu.root_id.trim();
            if !root.is_empty() && root == player_str {
                return None;
            }
            let dead_root = if !root.is_empty() {
                root.parse::<PersonId>().ok().is_some_and(|pid| {
                    db.people
                        .get(pid)
                        .is_none_or(|p| !p.alive && !is_protected_person(p))
                })
            } else {
                false
            };
            let overdue =
                fu.due_season >= 0 && abs_season > fu.due_season + EXPIRED_FOLLOWUP_GRACE_SEASONS;
            (dead_root || overdue).then(|| k.clone())
        })
        .collect();
    for k in stale_fu {
        let _ = db.event_store.remove_followup(&k);
        pruned += 1;
    }

    // 4. Dead-NPC standing rows (exempt player, prior lives, divine-touched).
    let dead_standing: Vec<String> = db
        .standing
        .iter()
        .filter_map(|(k, row)| {
            let p_str = row.person.trim();
            if p_str.is_empty() || p_str == player_str {
                return None;
            }
            let dead = p_str.parse::<PersonId>().ok().is_none_or(|pid| {
                db.people
                    .get(pid)
                    .is_none_or(|p| !p.alive && !is_protected_person(p))
            });
            dead.then(|| k.clone())
        })
        .collect();
    for k in dead_standing {
        db.standing.shift_remove(&k);
        pruned += 1;
    }

    // 5. Expired/dead-NPC `event_meta["pacing"]` entries (`v1:world_ticker_pruning.gd:2151-2218`).
    let mut lf_drop: Vec<String> = Vec::new();
    let mut fl_drop: Vec<String> = Vec::new();
    let mut sc_drop: Vec<String> = Vec::new();
    if let Some(pacing) = db.event_store.meta.get(&"pacing".to_owned()) {
        if let Some(Value::Object(lf)) = pacing.fields.get("last_fired") {
            for (k, v) in lf {
                let pp = k.split_once('|').map_or("", |(p, _)| p);
                if !pp.is_empty() && pp == player_str {
                    continue;
                }
                let last_s = v.as_i64().unwrap_or(0);
                let stale = abs_season - last_s > EXPIRED_PACING_KEEP_SEASONS;
                let dead_pref = !stale
                    && !pp.is_empty()
                    && pp.parse::<PersonId>().ok().is_some_and(|pid| {
                        db.people
                            .get(pid)
                            .is_none_or(|p| !p.alive && !is_protected_person(p))
                    });
                if stale || dead_pref {
                    lf_drop.push(k.clone());
                }
            }
        }
        if let Some(Value::Object(fl)) = pacing.fields.get("fired_life") {
            for k in fl.keys() {
                let pp = k.split_once('|').map_or("", |(p, _)| p);
                if !pp.is_empty() && pp == player_str {
                    continue;
                }
                let dead_pref = !pp.is_empty()
                    && pp.parse::<PersonId>().ok().is_some_and(|pid| {
                        db.people
                            .get(pid)
                            .is_none_or(|p| !p.alive && !is_protected_person(p))
                    });
                if dead_pref {
                    fl_drop.push(k.clone());
                }
            }
        }
        if let Some(Value::Object(sc)) = pacing.fields.get("season_counts") {
            for k in sc.keys() {
                let season_part = k.rsplit_once('|').map_or(k.as_str(), |(_, s)| s);
                if let Ok(sk) = season_part.parse::<i64>()
                    && sk < abs_season - EXPIRED_SEASON_COUNTS_KEEP
                {
                    sc_drop.push(k.clone());
                }
            }
        }
    }
    if (!lf_drop.is_empty() || !fl_drop.is_empty() || !sc_drop.is_empty())
        && let Some(pacing) = db.event_store.meta.get_mut(&"pacing".to_owned())
    {
        if !lf_drop.is_empty()
            && let Some(Value::Object(lf)) = pacing.fields.get_mut("last_fired")
        {
            for k in lf_drop {
                lf.remove(&k);
                pruned += 1;
            }
        }
        if !fl_drop.is_empty()
            && let Some(Value::Object(fl)) = pacing.fields.get_mut("fired_life")
        {
            for k in fl_drop {
                fl.remove(&k);
                pruned += 1;
            }
        }
        if !sc_drop.is_empty()
            && let Some(Value::Object(sc)) = pacing.fields.get_mut("season_counts")
        {
            for k in sc_drop {
                sc.remove(&k);
                pruned += 1;
            }
        }
    }

    // 6. Prune expired, dead-actor, or orphaned-arc claims from `w_npc_arcs["actor_claims"]`
    // (`RC-109`, `RC-W3R5-08`).
    let mut expired_claims: Vec<String> = Vec::new();
    let active_arc_ids = crate::pruning::collect_active_arc_ids(db);
    if let Some(Value::Object(claims)) = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
    {
        for (pid_s, entry) in claims {
            let expired = !crate::pruning::is_active_actor_claim(entry, abs_season);
            let dead = !expired
                && pid_s != &player_str
                && pid_s.parse::<PersonId>().ok().is_some_and(|pid| {
                    db.people
                        .get(pid)
                        .is_none_or(|p| !p.alive && !is_protected_person(p))
                });
            let orphaned_arc = !expired
                && !dead
                && entry
                    .get("owner")
                    .and_then(Value::as_str)
                    .is_some_and(|o| o == "arc")
                && entry
                    .get("ref_id")
                    .and_then(Value::as_str)
                    .map(str::trim)
                    .is_some_and(|rid| !rid.is_empty() && !active_arc_ids.contains_key(rid));
            if expired || dead || orphaned_arc {
                expired_claims.push(pid_s.clone());
            }
        }
    }
    if !expired_claims.is_empty()
        && let Some(Value::Object(claims)) = db
            .world
            .w_npc_arcs
            .as_mut()
            .and_then(|m| m.get_mut("actor_claims"))
    {
        for k in expired_claims {
            claims.remove(&k);
            pruned += 1;
        }
    }

    // 7. Bound closed loans in `world.extras["w_loans"]["items"]` while keeping all open/overdue.
    if let Some(Value::Array(items)) = db
        .world
        .extras
        .get_mut("w_loans")
        .and_then(|m| m.get_mut("items"))
    {
        let closed_count = items
            .iter()
            .filter(|v| {
                !matches!(
                    v.get("status").and_then(Value::as_str).unwrap_or("open"),
                    "open" | "overdue"
                )
            })
            .count();
        if closed_count > CLOSED_LOANS_RETAIN_CAP {
            let mut to_drop = closed_count - CLOSED_LOANS_RETAIN_CAP;
            items.retain(|v| {
                let is_open = matches!(
                    v.get("status").and_then(Value::as_str).unwrap_or("open"),
                    "open" | "overdue"
                );
                if !is_open && to_drop > 0 {
                    to_drop -= 1;
                    pruned += 1;
                    false
                } else {
                    true
                }
            });
        }
    }

    // 8. Prune stale ended/forced-truce rows from `w_wars["wars"]`, dead-sect pairs from
    // `w_wars["truce_count"]`, and cap legacy archive arrays (`RC-W3R5-04`).
    // Never truncates `w_world_ledgers["wars"]` (consumed by World Legends & Dynamic Ages).
    let mut live_sect_ids: OrdMap<String, ()> = OrdMap::new();
    for (sid, sc) in db.sects.iter() {
        let inactive = matches!(sc.status.as_deref(), Some("fallen" | "shattered"))
            || matches!(sc.state.as_deref(), Some("fallen" | "shattered"));
        if !inactive {
            live_sect_ids.insert(sid.to_string(), ());
        }
    }
    if let Some(wars_map) = db.world.w_wars.as_mut() {
        if let Some(Value::Array(active_wars)) = wars_map.get_mut("wars") {
            let before = active_wars.len();
            active_wars.retain(|v| {
                let ended = v.get("status").and_then(Value::as_str) == Some("ended");
                let forced = v.get("_forced_truce").and_then(Value::as_bool) == Some(true);
                !(ended || forced)
            });
            pruned += before.saturating_sub(active_wars.len());
        }
        if let Some(Value::Object(tc)) = wars_map.get_mut("truce_count") {
            let before = tc.len();
            tc.retain(|pair_key, _| {
                let Some((a, b)) = pair_key.split_once('|') else {
                    return true;
                };
                let is_live =
                    |s: &str| s.parse::<SectId>().is_err() || live_sect_ids.contains_key(s);
                is_live(a) && is_live(b)
            });
            pruned += before.saturating_sub(tc.len());
        }
        for hist_key in ["ended", "history", "past_wars"] {
            if let Some(Value::Array(arr)) = wars_map.get_mut(hist_key)
                && arr.len() > ARCHIVED_WARS_RETAIN_CAP
            {
                let drop_n = arr.len() - ARCHIVED_WARS_RETAIN_CAP;
                arr.drain(..drop_n);
                pruned += drop_n;
            }
        }
    }

    // 9. Prune flat expired `cd:*` & `offers_count_*|<season>` keys in `w_quest_meta`, plus
    // chronological FIFO eviction on `spent_facts` overflow (`RC-W3R5-01`).
    if let Some(qm) = db.world.extras.get_mut("w_quest_meta") {
        let mut flat_drop: Vec<String> = Vec::new();
        for (k, v) in qm.iter() {
            if k.starts_with("cd:") {
                if v.as_i64().is_some_and(|until| until <= abs_season) {
                    flat_drop.push(k.clone());
                }
            } else if k.starts_with("offers_count_")
                && k.rsplit_once('|')
                    .and_then(|(_, s)| s.parse::<i64>().ok())
                    .is_some_and(|s| s < abs_season)
            {
                flat_drop.push(k.clone());
            }
        }
        for k in flat_drop {
            qm.shift_remove(&k);
            pruned += 1;
        }
        for cd_key in ["cooldowns", "reoffer_cooldowns"] {
            if let Some(Value::Object(cds)) = qm.get_mut(cd_key) {
                let before = cds.len();
                cds.retain(|_, v| v.as_i64().is_none_or(|until| until > abs_season));
                pruned += before.saturating_sub(cds.len());
            }
        }
        let has_order = qm.get("spent_facts_order").is_some();
        let existing_order: Vec<String> = qm
            .get("spent_facts_order")
            .and_then(Value::as_array)
            .map(|arr| {
                arr.iter()
                    .filter_map(|v| v.as_str().map(str::to_owned))
                    .collect()
            })
            .unwrap_or_default();
        let mut compacted_order: Option<Vec<String>> = None;
        if let Some(Value::Object(sf)) = qm.get_mut("spent_facts")
            && sf.len() > QUEST_META_SPENT_FACTS_CAP
        {
            let mut order: Vec<String> = Vec::with_capacity(existing_order.len());
            let mut tracked: OrdMap<String, ()> = OrdMap::new();
            for k in existing_order {
                if sf.contains_key(&k) && !tracked.contains_key(&k) {
                    tracked.insert(k.clone(), ());
                    order.push(k);
                }
            }
            // Phase 1: evict untracked legacy keys before chronologically tracked entries.
            if sf.len() > QUEST_META_SPENT_FACTS_CAP {
                let need = sf.len() - QUEST_META_SPENT_FACTS_CAP;
                let legacy_drop: Vec<String> = sf
                    .keys()
                    .filter(|k| !tracked.contains_key(k.as_str()))
                    .take(need)
                    .cloned()
                    .collect();
                for k in legacy_drop {
                    sf.remove(&k);
                    pruned += 1;
                }
            }
            // Phase 2: FIFO chronological eviction from the front of `spent_facts_order`.
            let mut front_dropped = 0_usize;
            while sf.len() > QUEST_META_SPENT_FACTS_CAP && front_dropped < order.len() {
                if sf.remove(&order[front_dropped]).is_some() {
                    pruned += 1;
                }
                front_dropped += 1;
            }
            if has_order {
                compacted_order = Some(order.split_off(front_dropped));
            }
        }
        if let Some(kept) = compacted_order {
            qm.insert(
                "spent_facts_order".to_owned(),
                Value::Array(kept.into_iter().map(Value::String).collect()),
            );
        }
    }

    pruned
}

/// Winter S11 pass: prunes settled/cancelled auctions older than `retention_seasons`,
/// protecting auctions referenced by any active Claim Box.
pub fn prune_old_auctions(db: &mut WorldDb, abs_season: i64, retention_seasons: i64) -> usize {
    if db.auctions.is_empty() {
        return 0;
    }
    let retention = retention_seasons.max(0);
    let mut claim_places: OrdMap<String, ()> = OrdMap::new();
    let mut claim_items: OrdMap<String, ()> = OrdMap::new();
    for (_, it) in db.items.iter() {
        let Some(owner) = it.owner_id.as_deref() else {
            continue;
        };
        if let Some(rest) = owner.strip_prefix(CLAIM_OWNER_PREFIX)
            && let Some(colon) = rest.rfind(':')
        {
            claim_places.insert(rest[..colon].to_owned(), ());
            claim_items.insert(it.id.clone(), ());
        }
    }

    let mut to_remove: Vec<AuctionId> = Vec::new();
    for (aid, auc) in db.auctions.iter() {
        if auc.status != "settled" && auc.status != "cancelled" {
            continue;
        }
        let ref_s = auc.settled_season.unwrap_or(auc.fire_season);
        if ref_s < 0 || abs_season <= ref_s + retention {
            continue;
        }
        if claim_places.contains_key(&auc.place_id) {
            continue;
        }
        let has_claimed_lot = auc.lots.iter().any(|l| {
            l.get("item_id")
                .and_then(Value::as_str)
                .is_some_and(|iid| claim_items.contains_key(iid))
        });
        if !has_claimed_lot {
            to_remove.push(aid);
        }
    }

    let count = to_remove.len();
    for aid in to_remove {
        let _ = db.remove_auction(aid);
    }
    count
}

/// Sorts, deduplicates, merges, and trims `archived_events` in `w_observer_state`, retaining
/// the **newest** `cap` snapshots in `(year, season, id)` ascending order (`RC6-03-P1-35`).
pub(super) fn archive_watched_events(db: &mut WorldDb, mut incoming: Vec<Value>, cap: usize) {
    if incoming.is_empty() {
        return;
    }
    let cmp_ev = |a: &Value, b: &Value| {
        let ya = a.get("year").and_then(Value::as_i64).unwrap_or(0);
        let yb = b.get("year").and_then(Value::as_i64).unwrap_or(0);
        let sa = a.get("season").and_then(Value::as_i64).unwrap_or(0);
        let sb = b.get("season").and_then(Value::as_i64).unwrap_or(0);
        let ia = a.get("id").and_then(Value::as_str).unwrap_or("");
        let ib = b.get("id").and_then(Value::as_str).unwrap_or("");
        ya.cmp(&yb)
            .then_with(|| sa.cmp(&sb))
            .then_with(|| ia.cmp(ib))
    };
    incoming.sort_by(cmp_ev);
    let obs = db.world.w_observer_state.get_or_insert_with(OrdMap::new);
    let mut existing = match obs.get("archived_events") {
        Some(Value::Array(arr)) => arr.clone(),
        _ => Vec::new(),
    };
    let mut seen: OrdMap<String, ()> = OrdMap::new();
    let mut merged: Vec<Value> = Vec::with_capacity(existing.len() + incoming.len());
    for v in existing.drain(..).chain(incoming) {
        let id_s = v.get("id").and_then(Value::as_str).unwrap_or("").to_owned();
        if id_s.is_empty() || seen.contains_key(&id_s) {
            continue;
        }
        seen.insert(id_s, ());
        merged.push(v);
    }
    merged.sort_by(cmp_ev);
    if merged.len() > cap {
        let start = merged.len() - cap;
        merged = merged.drain(start..).collect();
    }
    obs.insert("archived_events".to_owned(), Value::Array(merged));
}
