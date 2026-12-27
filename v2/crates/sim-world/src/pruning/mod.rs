//! Four-season staggered `S11_prune` world garbage collection (Lane 3A-1).
//!
//! Staggered strictly by `season % 4` matching `world_ticker.gd:1699-1775`:
//! - Spring (`0`): dead-stranger stubbing (`compacted = true`), event pruning, watch-retained snapshot.
//! - Summer (`1`): dead/unowned mundane item GC & `prune_expired_event_state`.
//! - Autumn (`2`): living-NPC item clutter 4-bucket shard (`posmod(year, 4)`).
//! - Winter (`3`): dead-cast compaction (**defers non-cast strangers to Spring!**) & old auction pruning.

pub mod dead_strangers;
pub mod events_auctions;
pub mod items_clutter;

use sim_core::{IdKey, PersonId, gmath};
use sim_data::{DataVal, GameData};
use sim_state::WorldDb;

use crate::demographics::s2_people::fast_parse_person_id;

pub use dead_strangers::{
    DEAD_CAST_RETAIN_YEARS, S11_SHARD_BUCKETS, S11_SHARD_MIN_SIZE, compact_dead_cast_records,
    compact_dead_cast_records_protected, compact_dead_strangers, pid_shard_bucket,
};
use dead_strangers::{compact_dead_cast_records_bits, compact_dead_strangers_bits};
pub use events_auctions::{
    WatchRetainedSnapshot, prune_expired_event_state, prune_old_auctions, prune_old_events,
    record_s11_watch_retained,
};
pub use items_clutter::{
    LIVING_CAST_UNEQUIPPED_CAP, LIVING_NPC_UNEQUIPPED_CAP, compact_living_npc_item_clutter,
    gc_mundane_dead_and_unowned_items,
};

/// Tuning parameters for `S11_prune`.
#[derive(Debug, Clone, Copy)]
pub struct PruneConfig {
    pub retain_full_years: i64,
    pub news_keep_years: i64,
    pub npc_agency_keep_years: i64,
    pub lost_decay_years: i64,
    pub settled_auction_retention_seasons: i64,
}

impl Default for PruneConfig {
    fn default() -> Self {
        Self {
            retain_full_years: 10,
            news_keep_years: 50,
            npc_agency_keep_years: 10,
            lost_decay_years: 30,
            settled_auction_retention_seasons: 8,
        }
    }
}

impl PruneConfig {
    /// Loads `S11_prune` retention windows from loaded [`GameData`] (`RC6-03-P3-12`).
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        let mut cfg = Self::default();
        if let Some(tick) = gd.world_generation.sections.get("tick") {
            if let Some(v) = tick.get("retain_full_years").and_then(DataVal::as_i64) {
                cfg.retain_full_years = v.max(1);
            }
            if let Some(v) = tick.get("news_keep_years").and_then(DataVal::as_i64) {
                cfg.news_keep_years = v.max(0);
            }
            if let Some(v) = tick.get("npc_agency_keep_years").and_then(DataVal::as_i64) {
                cfg.npc_agency_keep_years = v.max(1);
            }
            if let Some(v) = tick
                .get("settled_auction_retention_seasons")
                .and_then(DataVal::as_i64)
            {
                cfg.settled_auction_retention_seasons = v.max(0);
            }
        }
        if let Some(v) = gd
            .npc_agency
            .config
            .get("npc_agency_keep_years")
            .and_then(DataVal::as_i64)
        {
            cfg.npc_agency_keep_years = v.max(1);
        }
        if gd.items_rarity.lost_decay_years > 0 {
            cfg.lost_decay_years = i64::from(gd.items_rarity.lost_decay_years).max(1);
        }
        if let Some(v) = gd
            .economy
            .sections
            .get("auction")
            .and_then(|a| a.get("settled_retention_seasons"))
            .and_then(DataVal::as_i64)
        {
            cfg.settled_auction_retention_seasons = v.max(0);
        }
        cfg
    }
}

/// Counts emitted by one seasonal `S11_prune` pass.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct PruneReport {
    pub season_bucket: u32,
    pub compacted_strangers: usize,
    pub compacted_cast: usize,
    pub pruned_events: usize,
    pub pruned_event_state: usize,
    pub gc_items: usize,
    pub clutter_removed: usize,
    pub pruned_auctions: usize,
    pub watch_retained_recorded: bool,
    pub watch_retained_events_count: usize,
}

const CLOSED_QUEST_STATUSES: &[&str] = &[
    "done",
    "failed",
    "expired",
    "completed",
    "abandoned",
    "cancelled",
];

const PRIOR_PLAYER_LIST_KEYS: &[&str] = &["prior_player_ids", "prior_lives", "lives"];
const PROTECTED_WORLD_EXTRA_KEYS: &[&str] = &["w_codex", "w_lives", "codex"];
const PAST_TIE_ID_KEYS: &[&str] = &[
    "id",
    "person_id",
    "npc_id",
    "other",
    "player_id",
    "other_id",
];
const QUEST_PERSON_KEYS: &[&str] = &[
    "giver_id",
    "issuer_id",
    "player_id",
    "target_id",
    "npc_id",
    "offerer_id",
    "root_id",
];

pub(crate) fn mark_pid_bit(bits: &mut [bool], pid: PersonId) {
    let idx = pid.get() as usize;
    if idx < bits.len() {
        bits[idx] = true;
    }
}

/// Returns `true` when the world is running in read-only observer mode (`ADR-0002` / `ADR-0017`,
/// `IC-W16-M2-04`): Spring `S11` dead-stranger compaction and `dao_lineages::enforce_cap` MUST NOT
/// branch simulation-state mutations on observer watch flags or watchlists when this is `true`.
#[must_use]
pub fn is_readonly_observer_mode(db: &WorldDb) -> bool {
    let Some(obs) = db.world.w_observer_state.as_ref() else {
        return false;
    };
    if obs
        .get("readonly_observer")
        .and_then(serde_json::Value::as_bool)
        == Some(true)
    {
        return true;
    }
    matches!(
        obs.get("session_mode").and_then(serde_json::Value::as_str),
        Some("OBSERVER_READONLY" | "POST_DEATH_OBSERVER")
    )
}

pub(crate) fn extract_pid_from_val(v: &serde_json::Value) -> Option<PersonId> {
    if let Some(s) = v.as_str() {
        return fast_parse_person_id(s);
    }
    for k in PAST_TIE_ID_KEYS {
        if let Some(s) = v.get(k).and_then(serde_json::Value::as_str)
            && let Some(pid) = fast_parse_person_id(s)
        {
            return Some(pid);
        }
    }
    for k in ["pid", "target_id"] {
        if let Some(s) = v.get(k).and_then(serde_json::Value::as_str)
            && let Some(pid) = fast_parse_person_id(s)
        {
            return Some(pid);
        }
    }
    None
}

pub(crate) fn collect_person_ids_recursive(v: &serde_json::Value, out: &mut [bool]) {
    match v {
        serde_json::Value::String(s) => {
            if s.starts_with('p')
                && let Some(pid) = fast_parse_person_id(s)
            {
                mark_pid_bit(out, pid);
            }
        }
        serde_json::Value::Array(arr) => {
            for item in arr {
                collect_person_ids_recursive(item, out);
            }
        }
        serde_json::Value::Object(map) => {
            for (k, val) in map {
                if k.starts_with('p')
                    && let Some(pid) = fast_parse_person_id(k)
                {
                    mark_pid_bit(out, pid);
                }
                collect_person_ids_recursive(val, out);
            }
        }
        _ => {}
    }
}

pub(crate) fn collect_world_ledger_person_bits(db: &WorldDb) -> Vec<bool> {
    let mut out = vec![false; db.people.next_id() as usize + 1];
    if let Some(wl) = db.world.w_world_ledgers.as_ref() {
        for v in wl.values() {
            collect_person_ids_recursive(v, &mut out);
        }
    }
    out
}

fn mark_met_list(db: &WorldDb, pid: PersonId, out: &mut [bool]) {
    if let Some(pp) = db.people.get(pid) {
        for mv in &pp.met_list {
            if let Some(mp) = mv.as_str().and_then(fast_parse_person_id) {
                mark_pid_bit(out, mp);
            }
        }
    }
}

fn mark_scopes_value(scopes: Option<&serde_json::Value>, out: &mut [bool]) {
    let Some(serde_json::Value::Object(map)) = scopes else {
        return;
    };
    for v in map.values() {
        if let Some(pid) = extract_pid_from_val(v) {
            mark_pid_bit(out, pid);
        }
    }
}

fn collect_world_prior_and_past_ties(
    wrec: &sim_core::OrdMap<String, serde_json::Value>,
    out: &mut [bool],
    prior_for_met: &mut Vec<PersonId>,
) {
    if let Some(ld) = wrec
        .get("last_death_player_id")
        .and_then(extract_pid_from_val)
    {
        mark_pid_bit(out, ld);
        prior_for_met.push(ld);
    }
    for &pk in PRIOR_PLAYER_LIST_KEYS {
        if let Some(serde_json::Value::Array(arr)) = wrec.get(pk) {
            for entry in arr {
                if let Some(pid) = extract_pid_from_val(entry) {
                    mark_pid_bit(out, pid);
                    prior_for_met.push(pid);
                }
            }
        }
    }
    if let Some(serde_json::Value::Array(arr)) = wrec.get("past_ties") {
        for entry in arr {
            if let Some(pid) = extract_pid_from_val(entry) {
                mark_pid_bit(out, pid);
            }
        }
    }
}

pub(crate) fn collect_non_watch_protected_entity_bits(
    db: &WorldDb,
    player_id: Option<PersonId>,
    include_world_ledgers: bool,
) -> Vec<bool> {
    let mut protected = vec![false; db.people.next_id() as usize + 1];
    let mut prior_for_met: Vec<PersonId> = Vec::new();
    if let Some(pl) = player_id {
        mark_pid_bit(&mut protected, pl);
        mark_met_list(db, pl, &mut protected);
    }
    for (pid, p) in db.people.iter() {
        let is_prior = (!p.alive && p.is_player && Some(pid) != player_id)
            || (!p.extras.is_empty()
                && ["prior_player", "prior_life", "was_player"]
                    .iter()
                    .any(|k| p.extras.get(*k).and_then(serde_json::Value::as_bool) == Some(true)));
        if is_prior {
            mark_pid_bit(&mut protected, pid);
            prior_for_met.push(pid);
        }
    }
    if let Some(wm) = db.world.w_meta.as_ref() {
        collect_world_prior_and_past_ties(wm, &mut protected, &mut prior_for_met);
    }
    for &wk in PROTECTED_WORLD_EXTRA_KEYS {
        if let Some(wrec) = db.world.extras.get(wk) {
            collect_world_prior_and_past_ties(wrec, &mut protected, &mut prior_for_met);
        }
    }
    for pid in prior_for_met {
        mark_met_list(db, pid, &mut protected);
    }
    // Open quests excluding closed statuses, scanning all 7 participant keys + `scopes` (`RC6-03-P2-34`).
    for (_, q) in db.quests.iter() {
        let status = q
            .fields
            .get("status")
            .or_else(|| q.fields.get("state"))
            .and_then(serde_json::Value::as_str)
            .unwrap_or("");
        if CLOSED_QUEST_STATUSES.contains(&status) {
            continue;
        }
        for &k in QUEST_PERSON_KEYS {
            if let Some(pid) = q
                .fields
                .get(k)
                .and_then(serde_json::Value::as_str)
                .and_then(fast_parse_person_id)
            {
                mark_pid_bit(&mut protected, pid);
            }
        }
        mark_scopes_value(q.fields.get("scopes"), &mut protected);
    }
    // Active `event_stories` (`root_id` and `scopes`) and non-world `event_flags` (`RC6-03-P2-33`).
    for st in db.event_store.active_stories() {
        if let Some(pid) = fast_parse_person_id(&st.root_id) {
            mark_pid_bit(&mut protected, pid);
        }
        mark_scopes_value(Some(&st.scopes), &mut protected);
    }
    for fl in db.event_store.flags.values() {
        let sc = fl.scope_id.trim();
        if !sc.is_empty()
            && sc != "world"
            && let Some(pid) = fast_parse_person_id(sc)
        {
            mark_pid_bit(&mut protected, pid);
        }
    }
    if include_world_ledgers && let Some(wl) = db.world.w_world_ledgers.as_ref() {
        for v in wl.values() {
            collect_person_ids_recursive(v, &mut protected);
        }
    }
    protected
}

fn collect_pids_from_watch_container(v: &serde_json::Value, out: &mut [bool]) {
    match v {
        serde_json::Value::Array(arr) => {
            for item in arr {
                if let Some(pid) = extract_pid_from_val(item) {
                    mark_pid_bit(out, pid);
                }
            }
        }
        serde_json::Value::Object(map) => {
            for (k, val) in map {
                if let Some(pid) = fast_parse_person_id(k) {
                    mark_pid_bit(out, pid);
                }
                if let Some(pid) = extract_pid_from_val(val) {
                    mark_pid_bit(out, pid);
                }
            }
        }
        _ => {}
    }
}

fn collect_protected_people_bits(
    db: &WorldDb,
    player_id: Option<PersonId>,
    include_chronicle_and_ledgers: bool,
    include_watchlist: bool,
) -> Vec<bool> {
    let mut protected =
        collect_non_watch_protected_entity_bits(db, player_id, include_chronicle_and_ledgers);
    // Active auction consignors & Claim Box owners.
    for (_, auc) in db.auctions.iter() {
        if auc.status != "announced" && auc.status != "open" {
            continue;
        }
        for lot in &auc.lots {
            if lot
                .get("status")
                .and_then(serde_json::Value::as_str)
                .unwrap_or("pending")
                == "pending"
                && let Some(pid) = lot
                    .get("consignor_id")
                    .and_then(serde_json::Value::as_str)
                    .and_then(fast_parse_person_id)
            {
                mark_pid_bit(&mut protected, pid);
            }
        }
    }
    for (_, it) in db.items.iter() {
        if let Some(rest) = it
            .owner_id
            .as_deref()
            .and_then(|o| o.strip_prefix(crate::auctions::CLAIM_OWNER_PREFIX))
            && let Some(colon) = rest.rfind(':')
            && let Some(pid) = fast_parse_person_id(&rest[colon + 1..])
        {
            mark_pid_bit(&mut protected, pid);
        }
    }
    // Observer watchlists & memorials apply ONLY to Spring (`include_watchlist == true`).
    // Winter dead-cast compaction MUST NEVER read `w_observer_state` or `observer_watched`
    // (`ADR-0002` / `ADR-0017`, `RC6_03:SUB-FP-01`).
    if include_watchlist {
        if let Some(wm) = db.world.w_meta.as_ref()
            && let Some(arr) = wm.get("watch_ids").and_then(serde_json::Value::as_array)
        {
            for v in arr {
                if let Some(pid) = extract_pid_from_val(v) {
                    mark_pid_bit(&mut protected, pid);
                }
            }
        }
        if let Some(obs) = db.world.w_observer_state.as_ref() {
            for lk in ["watched_targets", "watchlist_npcs", "memorials"] {
                if let Some(v) = obs.get(lk) {
                    collect_pids_from_watch_container(v, &mut protected);
                }
            }
        }
    }
    // Active NPC arcs (scan BOTH v2 `w_npc_arcs["arcs"]` and v1 `w_npc_arcs["active"]` + `actor_claims`).
    if let Some(arcs_map) = db.world.w_npc_arcs.as_ref() {
        for lk in ["arcs", "active"] {
            if let Some(serde_json::Value::Array(arr)) = arcs_map.get(lk) {
                for ad in arr {
                    if let Some(roles) = ad.get("roles").and_then(serde_json::Value::as_object) {
                        for rv in roles.values() {
                            if let Some(pid) = extract_pid_from_val(rv) {
                                mark_pid_bit(&mut protected, pid);
                            }
                        }
                    }
                    if let Some(actors) = ad.get("actor_ids").and_then(serde_json::Value::as_array)
                    {
                        for av in actors {
                            if let Some(pid) = extract_pid_from_val(av) {
                                mark_pid_bit(&mut protected, pid);
                            }
                        }
                    }
                    for k in ["target_id", "lead_a", "lead_b"] {
                        if let Some(t) = ad.get(k).and_then(extract_pid_from_val) {
                            mark_pid_bit(&mut protected, t);
                        }
                    }
                }
            }
        }
        if let Some(serde_json::Value::Object(claims)) = arcs_map.get("actor_claims") {
            for k in claims.keys() {
                if let Some(pid) = fast_parse_person_id(k) {
                    mark_pid_bit(&mut protected, pid);
                }
            }
        }
    }
    // Chronicle/biography event participants apply only to Spring stranger stubbing;
    // Winter dead-cast compaction checks blockers directly so non-cast slimming runs.
    if include_chronicle_and_ledgers {
        let player_str = player_id.map(|p| p.to_string()).unwrap_or_default();
        for (_, ev) in db.events.iter() {
            if events_auctions::is_chronicle_or_bio_blocker(ev, &player_str) {
                for pv in &ev.people {
                    if let Some(pid) = extract_pid_from_val(pv) {
                        mark_pid_bit(&mut protected, pid);
                    }
                }
                if let Some(data) = ev.data.as_ref().and_then(serde_json::Value::as_object) {
                    for &dk in events_auctions::EVENT_ACTOR_DATA_KEYS {
                        if let Some(pid) = data.get(dk).and_then(extract_pid_from_val) {
                            mark_pid_bit(&mut protected, pid);
                        }
                    }
                }
            }
        }
    }
    protected
}

/// Executes the staggered `S11_prune` pass for `season % 4`.
pub fn s11_prune(
    db: &mut WorldDb,
    year: i32,
    season: u32,
    abs_season: i64,
    player_id: Option<PersonId>,
    cfg: &PruneConfig,
) -> PruneReport {
    let bucket = season % 4;
    let mut report = PruneReport {
        season_bucket: bucket,
        ..PruneReport::default()
    };
    let include_watchlist = !is_readonly_observer_mode(db);
    let protected: Vec<bool> = if bucket == 0 {
        collect_protected_people_bits(db, player_id, true, include_watchlist)
    } else if bucket == 3 {
        collect_protected_people_bits(db, player_id, false, false)
    } else {
        Vec::new()
    };

    match bucket {
        0 => {
            // Spring (0): dead-stranger stubbing, event pruning, watch-retained snapshot.
            report.compacted_strangers =
                compact_dead_strangers_bits(db, year, player_id, cfg.retain_full_years, &protected);
            report.pruned_events = prune_old_events(
                db,
                year,
                player_id,
                cfg.news_keep_years,
                cfg.npc_agency_keep_years,
            );
            let snap = record_s11_watch_retained(
                db,
                year,
                player_id,
                cfg.news_keep_years,
                cfg.npc_agency_keep_years,
                cfg.retain_full_years,
            );
            report.watch_retained_recorded = true;
            report.watch_retained_events_count = snap.events_count;
        }
        1 => {
            // Summer (1): dead/unowned mundane item GC & expired event-state cleanup.
            report.gc_items = gc_mundane_dead_and_unowned_items(db, year, cfg.lost_decay_years);
            report.pruned_event_state = prune_expired_event_state(db, abs_season, player_id);
        }
        2 => {
            // Autumn (2): living-NPC item clutter 4-bucket shard (`posmod(year, 4)`).
            let clutter_shard = gmath::posmod(i64::from(year), S11_SHARD_BUCKETS as i64) as usize;
            report.clutter_removed = compact_living_npc_item_clutter(
                db,
                player_id,
                LIVING_NPC_UNEQUIPPED_CAP,
                LIVING_CAST_UNEQUIPPED_CAP,
                Some(clutter_shard),
                S11_SHARD_BUCKETS,
            );
        }
        _ => {
            // Winter (3): dead-cast compaction (defers unblocked non-cast strangers to Spring!) & old auction pruning.
            let use_cast_shard = db
                .people
                .iter()
                .filter(|(_, p)| {
                    !p.alive && p.compacted != Some(true) && p.cast_compacted != Some(true)
                })
                .nth(S11_SHARD_MIN_SIZE - 1)
                .is_some();
            let cast_shard = if use_cast_shard {
                Some(gmath::posmod(i64::from(year), S11_SHARD_BUCKETS as i64) as usize)
            } else {
                None
            };
            let retain_cast = cfg.retain_full_years.max(DEAD_CAST_RETAIN_YEARS);
            report.compacted_cast = compact_dead_cast_records_bits(
                db,
                year,
                player_id,
                retain_cast,
                cast_shard,
                if cast_shard.is_some() {
                    S11_SHARD_BUCKETS
                } else {
                    1
                },
                &protected,
            );
            report.pruned_auctions =
                prune_old_auctions(db, abs_season, cfg.settled_auction_retention_seasons);
        }
    }

    report
}
