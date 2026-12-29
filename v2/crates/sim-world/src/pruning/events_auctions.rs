//! Spring event pruning, watch-retained snapshot, Summer expired event-state cleanup,
//! and Winter settled/cancelled auction pruning.
//!
//! Mirrors `world_ticker_pruning.gd` and `world_ticker.gd:1728-1770`.

use serde_json::Value;
use sim_core::{EventId, IdKey, OrdMap, PersonId};
use sim_state::WorldDb;

use crate::demographics::s2_people::fast_parse_person_id;

#[path = "events_auctions_aux.rs"]
mod aux;
pub(crate) use aux::record_s11_watch_retained_with_watched;
pub use aux::{
    WatchRetainedSnapshot, prune_expired_event_state, prune_old_auctions, record_s11_watch_retained,
};

const FAST_PRUNE_AGENCY_EVENTS: &[&str] = &[
    "npc_agency",
    "arc_seeded",
    "arc_stage",
    "arc_stage_advance",
    "arc_duel",
    "arc_climax",
    "arc_resolved",
    "arc_aborted",
    "arc_fallback",
    "arc_fallback_resolved",
    "coloc_duel",
    "npc_agency_death",
    "tie_formed",
    "tie_end",
    "npc_event",
    "province_blight",
    "province_raid",
    "province_beast_tide",
    "sect_works",
    "tick_item_decay",
    "milestone_intent",
    "milestone_outcome",
    "trait_shift",
    "lineage_founded",
];

const EXPIRING_NEWS_EVENT_TYPES: &[&str] = &[
    "npc_event",
    "auction_announced",
    "auction_settled",
    "tie_end",
    "sect_feud",
    "sect_pact",
    "sect_treaty_signed",
    "sect_war_battle",
];

const PROTECTED_EVENT_TYPES: &[&str] = &[
    "realm_breakthrough",
    "tribulation",
    "codex_milestone",
    "sect_founded",
    "sect_fallen",
    "sect_shattered",
    "npc_dao_way",
    "dao_glimpse",
    "dao_capstone",
    "dynamic_era_shift",
    "great_power_shift",
    "ruin_formed",
    "era_dao_congress",
    "era_apex_cultivator",
    "era_spirit_vein_surge",
    "era_frontier_omen",
    "cast_life",
    "cast_arrival",
];
const EXPIRED_NON_NEWS_TICK_EVENTS: &[&str] = &[
    "tick_death",
    "tick_duel_kill",
    "tick_duel",
    "tick_npc_marriage",
    "tick_item_decay",
];
const SHORT_RETENTION_LIFE_EVENTS: &[&str] =
    &["milestone_outcome", "trait_shift", "lineage_founded"];
const ARCHIVED_EVENTS_CAP: usize = 256;

fn is_truthy_json(v: Option<&Value>) -> bool {
    match v {
        Some(Value::Bool(b)) => *b,
        Some(Value::Number(n)) => n.as_f64().is_some_and(|f| f != 0.0),
        Some(Value::String(s)) => !s.is_empty(),
        Some(Value::Array(a)) => !a.is_empty(),
        Some(Value::Object(m)) => !m.is_empty(),
        _ => false,
    }
}

fn is_protected_person(p: &sim_data::PersonRecord) -> bool {
    if p.is_player {
        return true;
    }
    if p.extras.is_empty() {
        return false;
    }
    ["prior_player", "prior_life", "was_player", "divine_touched"]
        .iter()
        .any(|k| p.extras.get(*k).and_then(Value::as_bool) == Some(true))
}

pub(crate) const EVENT_ACTOR_DATA_KEYS: &[&str] = &[
    "actor_id",
    "subject_id",
    "target_id",
    "lead_a",
    "lead_b",
    "person_id",
    "killer_id",
    "victim_id",
    "winner",
    "loser",
];

fn is_expiring_rel_lull_cast_life(
    ev_type: &str,
    data: Option<&serde_json::Map<String, Value>>,
) -> bool {
    if ev_type != "cast_life" {
        return false;
    }
    let Some(d) = data else {
        return false;
    };
    if !is_truthy_json(d.get("rel_lull_kind")) {
        return false;
    }
    !(is_truthy_json(d.get("tier"))
        || is_truthy_json(d.get("authored"))
        || is_truthy_json(d.get("scripted"))
        || is_truthy_json(d.get("chronicle"))
        || is_truthy_json(d.get("secret"))
        || is_truthy_json(d.get("divine"))
        || is_truthy_json(d.get("id"))
        || is_truthy_json(d.get("milestone"))
        || is_truthy_json(d.get("milestone_id"))
        || is_truthy_json(d.get("fact")))
}

/// Dedicated dead-person compaction blocker predicate matching `world_pruning_fast.gd:143-184`
/// (`RC3B-P1-10`). Separates dead-person blocking from Spring event retention so routine
/// `realm_breakthrough`/`tribulation`/`cast_life`/`era_*` or `ev.year < 1200` do not block
/// ordinary dead strangers from Spring stubbing, while player-participating events do block.
pub(crate) fn is_chronicle_or_bio_blocker(ev: &sim_data::EventRecord, player_id_str: &str) -> bool {
    let ev_type = ev.event_type.as_deref().unwrap_or("");
    if matches!(
        ev_type,
        "chronicle" | "hidden" | "biography" | "divine_intervention"
    ) {
        return true;
    }
    if !player_id_str.is_empty() && ev.people.iter().any(|v| v.as_str() == Some(player_id_str)) {
        return true;
    }
    let data = ev.data.as_ref().and_then(Value::as_object);
    let has_flag = |k: &str| data.is_some_and(|d| is_truthy_json(d.get(k)));
    if has_flag("chronicle")
        || has_flag("authored")
        || has_flag("secret")
        || has_flag("biography")
        || has_flag("divine")
        || has_flag("milestone")
        || has_flag("milestone_id")
        || has_flag("fact")
        || has_flag("scripted")
    {
        return true;
    }
    let is_fe = FAST_PRUNE_AGENCY_EVENTS.contains(&ev_type)
        || EXPIRING_NEWS_EVENT_TYPES.contains(&ev_type)
        || EXPIRED_NON_NEWS_TICK_EVENTS.contains(&ev_type)
        || is_expiring_rel_lull_cast_life(ev_type, data);
    if is_fe {
        has_flag("tier") || has_flag("id")
    } else {
        data.is_some_and(|d| d.contains_key("tier") || d.contains_key("id"))
    }
}

fn is_protected_history_event(
    ev: &sim_data::EventRecord,
    ev_type: &str,
    is_agency_or_lull: bool,
) -> bool {
    let data = ev.data.as_ref().and_then(Value::as_object);
    let has_data_flag = |k: &str| data.is_some_and(|d| is_truthy_json(d.get(k)));
    // `dao_lu` `tie_end` events are permanently immortal (both `part` and `has_pin + tie_kind`).
    if ev_type == "tie_end"
        && data.is_some_and(|d| {
            d.get("part").and_then(Value::as_str) == Some("dao_lu")
                || (is_truthy_json(d.get("has_pin"))
                    && d.get("tie_kind").and_then(Value::as_str) == Some("dao_lu"))
        })
    {
        return true;
    }
    // Mirror `world_ticker_pruning.gd:391, 1906-1934` (`RC3B-P1-10`):
    // `_is_truthy` on `"authored"|"tier"|"id"|"milestone_id"` inside fast-prune agency /
    // `cast_life` rel-lulls; key presence `contains_key` on non-agency events.
    if is_agency_or_lull {
        return has_data_flag("chronicle")
            || has_data_flag("authored")
            || has_data_flag("secret")
            || has_data_flag("divine")
            || has_data_flag("biography")
            || has_data_flag("tier")
            || has_data_flag("id")
            || has_data_flag("milestone")
            || has_data_flag("milestone_id")
            || has_data_flag("fact")
            || has_data_flag("scripted");
    }
    if matches!(
        ev_type,
        "chronicle" | "hidden" | "biography" | "divine_intervention"
    ) || ev_type.starts_with("era_")
        || PROTECTED_EVENT_TYPES.contains(&ev_type)
        || ev.year < 1200
    {
        return true;
    }
    has_data_flag("chronicle")
        || has_data_flag("authored")
        || has_data_flag("secret")
        || has_data_flag("biography")
        || has_data_flag("divine")
        || has_data_flag("milestone")
        || has_data_flag("fact")
        || has_data_flag("scripted")
        || data.is_some_and(|d| {
            d.contains_key("tier") || d.contains_key("id") || d.contains_key("milestone_id")
        })
}

fn fast_parse_event_id(s: &str) -> Option<EventId> {
    let bytes = s.as_bytes();
    if bytes.first() != Some(&b'e') || bytes.len() < 2 {
        return s.parse::<EventId>().ok();
    }
    let mut n: u32 = 0;
    for &b in &bytes[1..] {
        let d = b.wrapping_sub(b'0');
        if d > 9 {
            return s.parse::<EventId>().ok();
        }
        n = n.checked_mul(10)?.checked_add(u32::from(d))?;
    }
    EventId::from_u32(n)
}

struct EventIdSet {
    bits: Vec<bool>,
    extra: OrdMap<String, ()>,
}

impl EventIdSet {
    fn new(max_eid: usize) -> Self {
        Self {
            bits: vec![false; max_eid],
            extra: OrdMap::new(),
        }
    }

    fn insert(&mut self, s: &str) {
        if let Some(eid) = fast_parse_event_id(s) {
            let idx = eid.get() as usize;
            if idx < self.bits.len() {
                self.bits[idx] = true;
                return;
            }
        }
        self.extra.insert(s.to_owned(), ());
    }

    fn contains(&self, eid: EventId, id_str: &str) -> bool {
        self.bits.get(eid.get() as usize).copied().unwrap_or(false)
            || (!self.extra.is_empty() && self.extra.contains_key(id_str))
    }
}

pub(crate) struct PersonIdSet {
    bits: Vec<bool>,
    extra: OrdMap<String, ()>,
}

impl PersonIdSet {
    fn new(max_pid: usize) -> Self {
        Self {
            bits: vec![false; max_pid],
            extra: OrdMap::new(),
        }
    }

    fn insert(&mut self, s: &str) {
        if let Some(pid) = fast_parse_person_id(s) {
            let idx = pid.get() as usize;
            if idx < self.bits.len() {
                self.bits[idx] = true;
                return;
            }
        }
        self.extra.insert(s.to_owned(), ());
    }

    fn contains(&self, s: &str) -> bool {
        if let Some(pid) = fast_parse_person_id(s)
            && let Some(&b) = self.bits.get(pid.get() as usize)
        {
            return b || (!self.extra.is_empty() && self.extra.contains_key(s));
        }
        !self.extra.is_empty() && self.extra.contains_key(s)
    }
}

fn record_eid(dst: &mut EventIdSet, v: Option<&Value>) {
    if let Some(s) = v.and_then(Value::as_str).filter(|s| !s.is_empty()) {
        dst.insert(s);
    }
}

fn collect_cause_eids(v: Option<&Value>, dst: &mut EventIdSet) {
    let Some(obj) = v.and_then(Value::as_object) else {
        return;
    };
    if let Some(c) = obj.get("cause") {
        record_eid(dst, c.get("event"));
    }
    if let Some(d) = obj.get("death") {
        record_eid(dst, d.get("event"));
    }
}

fn collect_tie_cause_eids(tie: &sim_data::TieRecord, dst: &mut EventIdSet) {
    if let Some(Value::Object(feud)) = tie.feud.as_ref() {
        for holder_val in feud.values() {
            collect_cause_eids(Some(holder_val), dst);
        }
    }
    if let Some(Value::Object(soft)) = tie.soft.as_ref() {
        collect_cause_eids(tie.soft.as_ref(), dst);
        if let Some(Value::Object(dir)) = soft.get("dir") {
            for holder_val in dir.values() {
                collect_cause_eids(Some(holder_val), dst);
            }
        }
    }
    collect_cause_eids(tie.debt.as_ref(), dst);
    if let Some(Value::Object(pin)) = tie.pin.as_ref() {
        for part_val in pin.values() {
            collect_cause_eids(Some(part_val), dst);
        }
    }
    if let Some(Value::Array(hist)) = tie.extras.get("history") {
        for h in hist {
            record_eid(dst, h.get("event"));
        }
    }
}

fn collect_arc_eids(arc: &Value, dst: &mut EventIdSet) {
    let Some(obj) = arc.as_object() else {
        return;
    };
    for ak in ["event_ids", "events", "stage_events"] {
        if let Some(Value::Array(arr)) = obj.get(ak) {
            for ev_v in arr {
                record_eid(dst, Some(ev_v));
            }
        }
    }
    for sk in [
        "seed_event_id",
        "climax_event_id",
        "cause_ref",
        "last_event_id",
    ] {
        record_eid(dst, obj.get(sk));
    }
}

pub(crate) fn collect_watched_ids(db: &WorldDb) -> PersonIdSet {
    let mut out = PersonIdSet::new(db.people.next_id() as usize + 1);
    let push_container = |v: &Value, dst: &mut PersonIdSet| match v {
        Value::Array(arr) => {
            for item in arr {
                if let Some(s) = item.as_str().filter(|s| !s.is_empty()) {
                    dst.insert(s);
                } else {
                    for k in ["pid", "person_id", "id", "target_id"] {
                        if let Some(s) = item
                            .get(k)
                            .and_then(Value::as_str)
                            .filter(|s| !s.is_empty())
                        {
                            dst.insert(s);
                        }
                    }
                }
            }
        }
        Value::Object(map) => {
            for (k, val) in map {
                if !k.is_empty() {
                    dst.insert(k);
                }
                if let Some(s) = val.as_str().filter(|s| !s.is_empty()) {
                    dst.insert(s);
                }
            }
        }
        _ => {}
    };
    if let Some(obs) = db.world.w_observer_state.as_ref() {
        for lk in ["watched_targets", "watchlist_npcs", "memorials"] {
            if let Some(v) = obs.get(lk) {
                push_container(v, &mut out);
            }
        }
    }
    if let Some(wm) = db.world.w_meta.as_ref()
        && let Some(v) = wm.get("watch_ids")
    {
        push_container(v, &mut out);
    }
    out
}

fn is_person_watched(db: &WorldDb, spid: &str, watched: &PersonIdSet) -> bool {
    if spid.is_empty() {
        return false;
    }
    if watched.contains(spid) {
        return true;
    }
    fast_parse_person_id(spid)
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.observer_watched == Some(true))
}

fn event_actor_matches(ev: &sim_data::EventRecord, mut pred: impl FnMut(&str) -> bool) -> bool {
    for v in &ev.people {
        if let Some(s) = v.as_str().filter(|s| !s.is_empty())
            && pred(s)
        {
            return true;
        }
    }
    if let Some(data) = ev.data.as_ref().and_then(Value::as_object) {
        for &dk in EVENT_ACTOR_DATA_KEYS {
            if let Some(s) = data
                .get(dk)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                && pred(s)
            {
                return true;
            }
        }
    }
    false
}

fn event_has_watched_participant(
    db: &WorldDb,
    ev: &sim_data::EventRecord,
    watched: &PersonIdSet,
) -> bool {
    event_actor_matches(ev, |s| is_person_watched(db, s, watched))
}

fn is_event_exempt_without_watch(
    db: &WorldDb,
    ev: &sim_data::EventRecord,
    ev_type: &str,
    is_agency_or_expiring: bool,
    protected_entity_bits: &[bool],
    active_arc_ids: &OrdMap<String, ()>,
) -> bool {
    let data = ev.data.as_ref().and_then(Value::as_object);
    if is_agency_or_expiring {
        let arc_id_s = data
            .and_then(|d| d.get("arc_id"))
            .and_then(Value::as_str)
            .unwrap_or("");
        if data.is_some_and(|d| is_truthy_json(d.get("divine")))
            || (!arc_id_s.is_empty() && active_arc_ids.contains_key(arc_id_s))
        {
            return true;
        }
        return event_actor_matches(ev, |spid| {
            let Some(pid) = fast_parse_person_id(spid) else {
                return false;
            };
            db.people.get(pid).is_some_and(|p| {
                p.is_player
                    || (!p.extras.is_empty()
                        && ["prior_player", "prior_life", "was_player"]
                            .iter()
                            .any(|k| p.extras.get(*k).and_then(Value::as_bool) == Some(true)))
            })
        });
    }
    ev_type == "quest"
        || event_actor_matches(ev, |spid| {
            let Some(pid) = fast_parse_person_id(spid) else {
                return false;
            };
            if protected_entity_bits
                .get(pid.get() as usize)
                .copied()
                .unwrap_or(false)
            {
                return true;
            }
            db.people.get(pid).is_some_and(|p| {
                is_protected_person(p)
                    || p.has_ledger_or_biography_milestone == Some(true)
                    || p.cast_key.as_deref().is_some_and(|s| !s.is_empty())
                    || p.extras.get("fixed").and_then(Value::as_bool) == Some(true)
                    || p.met_player == Some(true)
                    || p.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0) != 0
            })
        })
}

/// Spring S11 pass: prunes aged non-news events (and routine agency events past retention windows),
/// honoring full `is_immortal_news`, `_is_event_exempt_without_watch`, and newest-256 watched
/// archiving into `db.world.w_observer_state["archived_events"]` (`RC6-03-P1-35`).
pub fn prune_old_events(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    keep_years: i64,
    npc_agency_keep_years: i64,
) -> usize {
    let protected_entity_bits =
        crate::pruning::collect_non_watch_protected_entity_bits(db, player_id, true);
    let watched = collect_watched_ids(db);
    prune_old_events_with_ctx(
        db,
        year,
        player_id,
        keep_years,
        npc_agency_keep_years,
        &protected_entity_bits,
        &watched,
    )
}

pub(crate) fn prune_old_events_with_ctx(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    keep_years: i64,
    npc_agency_keep_years: i64,
    protected_entity_bits: &[bool],
    watched: &PersonIdSet,
) -> usize {
    let cur_y = i64::from(year);
    let pid_str = player_id.map(|p| p.to_string()).unwrap_or_default();
    let eff_agency = npc_agency_keep_years.max(1);
    let cutoff_year = cur_y - keep_years;
    let agency_cutoff_year = cur_y - eff_agency;
    let mut protected_eids = EventIdSet::new(db.events.next_id() as usize + 1);
    for (_, tie) in db.ties.iter() {
        collect_tie_cause_eids(tie, &mut protected_eids);
    }
    let mut active_arc_ids: OrdMap<String, ()> = OrdMap::new();
    if let Some(arcs_map) = db.world.w_npc_arcs.as_ref() {
        for key in ["arcs", "active"] {
            if let Some(Value::Array(arr)) = arcs_map.get(key) {
                for arc in arr {
                    if !crate::pruning::is_active_npc_arc(arc) {
                        continue;
                    }
                    collect_arc_eids(arc, &mut protected_eids);
                    if let Some(aid) = arc
                        .get("id")
                        .or_else(|| arc.get("arc_id"))
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                    {
                        active_arc_ids.insert(aid.to_owned(), ());
                    }
                }
            }
        }
        for (k, v) in arcs_map.iter() {
            if matches!(
                k.as_str(),
                "arcs"
                    | "active"
                    | "closed"
                    | "recent_closed"
                    | "history"
                    | "actor_claims"
                    | "pair_cooldowns"
            ) {
                continue;
            }
            if crate::pruning::is_active_npc_arc(v) {
                collect_arc_eids(v, &mut protected_eids);
            }
        }
    }
    let mut to_remove: Vec<EventId> = Vec::new();
    let mut archived: Vec<Value> = Vec::new();
    for (eid, ev) in db.events.iter() {
        if protected_eids.contains(eid, &ev.id) {
            continue;
        }
        let ev_type = ev.event_type.as_deref().unwrap_or("");
        let data = ev.data.as_ref().and_then(Value::as_object);
        let involves_player =
            !pid_str.is_empty() && event_actor_matches(ev, |s| s == pid_str.as_str());
        if involves_player {
            continue;
        }
        let is_agency = FAST_PRUNE_AGENCY_EVENTS.contains(&ev_type);
        let is_rel_lull = is_expiring_rel_lull_cast_life(ev_type, data);
        let is_expiring_news = EXPIRING_NEWS_EVENT_TYPES.contains(&ev_type);
        let is_expired_tick = EXPIRED_NON_NEWS_TICK_EVENTS.contains(&ev_type);
        let lethal_or_upset =
            data.is_some_and(|d| is_truthy_json(d.get("lethal")) || is_truthy_json(d.get("upset")));

        // 1. Retention age window check (`world_ticker_pruning.gd:1438-1458`).
        let past_age = if ev_type == "milestone_intent" {
            ev.year < cur_y - 1
        } else if SHORT_RETENTION_LIFE_EVENTS.contains(&ev_type)
            || (ev_type == "coloc_duel" && !lethal_or_upset)
        {
            ev.year < cur_y - eff_agency.min(2)
        } else if is_agency {
            ev.year < agency_cutoff_year
        } else {
            keep_years > 0 && ev.year < cutoff_year
        };
        if !past_age {
            continue;
        }

        // 2. Immortal `news` check (`world_ticker_pruning.gd:1459-1475`).
        let news_v = data.and_then(|d| d.get("news"));
        let mut is_immortal_news = ev.news == Some(true) || is_truthy_json(news_v);
        if is_immortal_news {
            if ev_type == "tie_end" {
                let is_dao_lu_end = data.is_some_and(|d| {
                    d.get("part").and_then(Value::as_str) == Some("dao_lu")
                        || (is_truthy_json(d.get("has_pin"))
                            && d.get("tie_kind").and_then(Value::as_str) == Some("dao_lu"))
                });
                if is_dao_lu_end {
                    continue;
                }
                if keep_years > 0 && ev.year < cutoff_year {
                    is_immortal_news = false;
                } else if let Some(Value::String(ns)) = news_v {
                    let ns_low = ns.trim().to_ascii_lowercase();
                    if ns_low.is_empty() || ns_low == "evicted" || ns_low == "faded" {
                        is_immortal_news = false;
                    }
                }
            } else if ev_type == "npc_event" {
                let npc_ev_cutoff = if keep_years > 0 {
                    cur_y - keep_years.min(20)
                } else {
                    agency_cutoff_year
                };
                if ev.year < npc_ev_cutoff {
                    is_immortal_news = false;
                }
            } else if is_expiring_news && keep_years > 0 && ev.year < cutoff_year {
                is_immortal_news = false;
            }
        }
        if is_immortal_news || is_protected_history_event(ev, ev_type, is_agency || is_rel_lull) {
            continue;
        }

        // 3. Participant / entity exemption check (`world_ticker_pruning.gd:1509-1573`).
        let fast_or_expiring = is_agency || is_expiring_news || is_expired_tick || is_rel_lull;
        if is_event_exempt_without_watch(
            db,
            ev,
            ev_type,
            fast_or_expiring,
            protected_entity_bits,
            &active_arc_ids,
        ) {
            continue;
        }

        if event_has_watched_participant(db, ev, watched) {
            archived.push(aux::make_archived_event_snapshot(ev, ev_type));
        }
        to_remove.push(eid);
    }
    aux::archive_watched_events(db, archived, ARCHIVED_EVENTS_CAP);
    let count = to_remove.len();
    for eid in to_remove {
        let _ = db.remove_event(eid);
    }
    count
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn authored_and_pre_1200_history_never_pruned() {
        let mut db = WorldDb::new();
        let e1 = EventId::from_u32(1).unwrap_or_else(|| unreachable!());
        let e2 = EventId::from_u32(2).unwrap_or_else(|| unreachable!());
        let e3 = EventId::from_u32(3).unwrap_or_else(|| unreachable!());
        db.upsert_event(
            e1,
            sim_data::EventRecord {
                id: "e1".to_owned(),
                year: 950,
                event_type: Some("history".to_owned()),
                news: Some(false),
                data: Some(json!({"authored": true})),
                ..sim_data::EventRecord::default()
            },
        );
        db.upsert_event(
            e2,
            sim_data::EventRecord {
                id: "e2".to_owned(),
                year: 1180,
                event_type: Some("founding".to_owned()),
                news: Some(false),
                ..sim_data::EventRecord::default()
            },
        );
        db.upsert_event(
            e3,
            sim_data::EventRecord {
                id: "e3".to_owned(),
                year: 1200,
                event_type: Some("npc_agency".to_owned()),
                news: Some(false),
                ..sim_data::EventRecord::default()
            },
        );
        let pruned = prune_old_events(&mut db, 1240, None, 10, 5);
        assert_eq!(pruned, 1);
        assert!(db.events.get(e1).is_some());
        assert!(db.events.get(e2).is_some());
        assert!(db.events.get(e3).is_none());
    }
}
