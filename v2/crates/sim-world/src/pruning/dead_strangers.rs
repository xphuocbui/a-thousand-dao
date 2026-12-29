//! Dead-stranger stubbing (Spring) and dead-cast record slimming (Winter).
//!
//! Mirrors `src/gameplay/world/world_ticker_pruning.gd`:
//! **CRITICAL:** `compact_dead_cast_records` defers unblocked non-cast dead strangers to Spring
//! so Winter NEVER stamps `cast_compacted = true` before Spring can stub `compacted = true`.

use serde_json::{Value, json};
use sim_core::{IdKey, OrdMap, PersonId, fnv1a_32_str};
use sim_data::PersonRecord;
use sim_state::{Holder, WorldDb};

use crate::demographics::s2_people::fast_parse_person_id;

/// Default cast/history retention window in years.
pub const DEAD_CAST_RETAIN_YEARS: i64 = 20;
/// Maximum memories kept on a slimmed dead cast record.
pub const DEAD_CAST_MAX_MEMORIES: usize = 8;
/// Deterministic annual shard bucket count (`posmod(year, 4)`).
pub const S11_SHARD_BUCKETS: usize = 4;
/// Minimum uncompacted record count before sharding activates.
pub const S11_SHARD_MIN_SIZE: usize = 64;

/// Deterministic O(1) shard bucket in `[0, shard_count - 1]` for a person ID string.
#[must_use]
pub fn pid_shard_bucket(pid: &str, shard_count: usize) -> usize {
    if shard_count <= 1 || pid.is_empty() {
        return 0;
    }
    if let Some(rest) = pid.strip_prefix('p')
        && !rest.is_empty()
        && rest.bytes().all(|b| b.is_ascii_digit())
        && let Ok(num) = rest.parse::<usize>()
    {
        return num % shard_count;
    }
    (fnv1a_32_str(pid) as usize) % shard_count
}

const STUB_KEEP_EXTRA_KEYS: &[&str] = &[
    "cast_id",
    "fixed",
    "realm",
    "peak_realm_index",
    "died_year",
    "death_season",
    "died_season",
    "killer_id",
    "killer",
    "heir_id",
    "heir",
    "death_place_id",
];

const DEAD_CAST_STRIP_EXTRA_KEYS: &[&str] = &[
    "max_tu_vi",
    "milestone_cult_bonus",
    "milestone_forged",
    "natal_seasons",
];

/// Spring S11 pass: stubs eligible dead strangers (`compacted = true`) and drops their ratings.
pub fn compact_dead_strangers(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    retain_full_years: i64,
    protected_ids: &OrdMap<PersonId, ()>,
) -> usize {
    compact_dead_strangers_impl(db, year, player_id, retain_full_years, |pid| {
        protected_ids.get(&pid).is_some()
    })
}

pub(crate) fn compact_dead_strangers_bits(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    retain_full_years: i64,
    protected_bits: &[bool],
) -> usize {
    compact_dead_strangers_impl(db, year, player_id, retain_full_years, |pid| {
        protected_bits
            .get(pid.get() as usize)
            .copied()
            .unwrap_or(false)
    })
}

fn collect_event_and_beast_ref_bits(db: &WorldDb) -> Vec<bool> {
    let mut bits = vec![false; db.people.next_id() as usize + 1];
    for (_, ev) in db.events.iter() {
        for pv in &ev.people {
            if let Some(pid) = crate::pruning::extract_pid_from_val(pv) {
                crate::pruning::mark_pid_bit(&mut bits, pid);
            }
        }
        if let Some(data) = ev.data.as_ref().and_then(Value::as_object) {
            for &dk in crate::pruning::events_auctions::EVENT_ACTOR_DATA_KEYS {
                if let Some(pid) = data.get(dk).and_then(crate::pruning::extract_pid_from_val) {
                    crate::pruning::mark_pid_bit(&mut bits, pid);
                }
            }
        }
    }
    for fu in db.event_store.followups.values() {
        if let Some(pid) = fast_parse_person_id(fu.root_id.trim()) {
            crate::pruning::mark_pid_bit(&mut bits, pid);
        }
        crate::pruning::collect_person_ids_recursive(&fu.scopes, &mut bits);
    }
    for row in db.standing.values() {
        if let Some(pid) = fast_parse_person_id(row.person.trim()) {
            crate::pruning::mark_pid_bit(&mut bits, pid);
        }
    }
    for (_, p) in db.people.iter() {
        for bv in &p.beasts {
            if let Some(pid) = crate::pruning::extract_pid_from_val(bv) {
                crate::pruning::mark_pid_bit(&mut bits, pid);
            }
        }
        for rel in [
            p.parent_id.as_deref(),
            p.co_parent_id.as_deref(),
            p.master_id.as_deref(),
        ] {
            if let Some(pid) = rel.and_then(fast_parse_person_id) {
                crate::pruning::mark_pid_bit(&mut bits, pid);
            }
        }
    }
    bits
}

fn compact_dead_strangers_impl(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    retain_full_years: i64,
    is_protected: impl Fn(PersonId) -> bool,
) -> usize {
    if retain_full_years <= 0 {
        return 0;
    }
    let cur_y = i64::from(year);
    let readonly_obs = crate::pruning::is_readonly_observer_mode(db);
    let ref_bits = collect_event_and_beast_ref_bits(db);
    let mut to_stub: Vec<PersonId> = Vec::new();
    let mut to_remove_beasts: Vec<PersonId> = Vec::new();
    for (pid, p) in db.people.iter() {
        if p.alive
            || p.cast_compacted == Some(true)
            || p.is_player
            || Some(pid) == player_id
            || (!readonly_obs && p.observer_watched == Some(true))
            || is_protected(pid)
            || is_prior_or_divine(p)
            || is_cast_or_history(p)
            || p.met_player == Some(true)
            || has_durable_milestones(p)
            || attitude_nonzero(p)
            || p.agent
                .as_ref()
                .and_then(|a| a.get("arc_id"))
                .and_then(Value::as_str)
                .is_some_and(|s| !s.trim().is_empty())
        {
            continue;
        }
        let Some(dy) = death_year_of(p) else {
            continue;
        };
        if cur_y - dy <= retain_full_years {
            continue;
        }
        if !db.ties_by_person(pid).is_empty() {
            continue;
        }
        let pidx = pid.get() as usize;
        if p.is_beast
            && p.owner_id.as_deref().is_none_or(str::is_empty)
            && !ref_bits.get(pidx).copied().unwrap_or(false)
            && db.ledger.balance(&Holder::Npc(pid)) == 0.0
            && !db.ledger.has_escrow_for_payer(&p.id)
            && db.items_by_owner(&p.id).is_empty()
        {
            to_remove_beasts.push(pid);
            continue;
        }
        if p.compacted == Some(true) {
            continue;
        }
        to_stub.push(pid);
    }

    let mut count = 0_usize;
    for pid in to_remove_beasts {
        if db.remove_person(pid).ok().flatten().is_some() {
            db.ratings.shift_remove(&pid.to_string());
            count += 1;
        }
    }
    count += to_stub.len();
    for pid in to_stub {
        if let Some(old) = db.people.get(pid).cloned() {
            let mut kept_extras = OrdMap::new();
            for &ek in STUB_KEEP_EXTRA_KEYS {
                if let Some(v) = old.extras.get(ek) {
                    kept_extras.insert(ek.to_owned(), v.clone());
                }
            }
            let stub = PersonRecord {
                id: old.id,
                name: old.name,
                alive: false,
                gender: old.gender,
                is_beast: old.is_beast,
                nickname: old.nickname,
                species: old.species,
                family_id: old.family_id,
                clan_id: old.clan_id,
                cast_key: old.cast_key,
                realm_index: old.realm_index,
                stage: old.stage,
                sect_id: old.sect_id,
                sect_rank: old.sect_rank,
                authored_rank: old.authored_rank,
                age: old.age,
                born_year: old.born_year,
                birthplace: old.birthplace,
                death_year: old.death_year,
                death_cause: old.death_cause,
                location_id: old.location_id,
                home_id: old.home_id,
                created_by: old.created_by,
                parent_id: old.parent_id,
                co_parent_id: old.co_parent_id,
                master_id: old.master_id,
                dao_lineage_id: old.dao_lineage_id,
                su_mon_lineage_id: old.su_mon_lineage_id,
                breakthrough_ages: old.breakthrough_ages,
                hoa_than_root_tier: old.hoa_than_root_tier,
                ever_joined_sect: old.ever_joined_sect,
                player_milestones: old.player_milestones,
                has_ledger_or_biography_milestone: old.has_ledger_or_biography_milestone,
                compacted: Some(true),
                extras: kept_extras,
                ..PersonRecord::default()
            };
            db.upsert_person(pid, stub);
            db.ratings.shift_remove(&pid.to_string());
        }
    }
    count
}

/// Winter S11 pass: slims eligible dead cast/history records (`cast_compacted = true`).
///
/// **Unblocked non-cast dead strangers are strictly DEFERRED to Spring `compact_dead_strangers`**
/// so Winter never stamps `cast_compacted = true` before Spring can stub `compacted = true`.
pub fn compact_dead_cast_records(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    retain_cast_years: i64,
    shard_idx: Option<usize>,
    shard_count: usize,
) -> usize {
    let empty: OrdMap<PersonId, ()> = OrdMap::new();
    compact_dead_cast_records_protected(
        db,
        year,
        player_id,
        retain_cast_years,
        shard_idx,
        shard_count,
        &empty,
    )
}

/// Winter S11 pass with explicit protected-person exemptions (consignors, Claim Boxes, arcs, quests).
pub fn compact_dead_cast_records_protected(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    retain_cast_years: i64,
    shard_idx: Option<usize>,
    shard_count: usize,
    protected_ids: &OrdMap<PersonId, ()>,
) -> usize {
    compact_dead_cast_records_impl(
        db,
        year,
        player_id,
        retain_cast_years,
        shard_idx,
        shard_count,
        |pid| protected_ids.get(&pid).is_some(),
    )
}

pub(crate) fn compact_dead_cast_records_bits(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    retain_cast_years: i64,
    shard_idx: Option<usize>,
    shard_count: usize,
    protected_bits: &[bool],
) -> usize {
    compact_dead_cast_records_impl(
        db,
        year,
        player_id,
        retain_cast_years,
        shard_idx,
        shard_count,
        |pid| {
            protected_bits
                .get(pid.get() as usize)
                .copied()
                .unwrap_or(false)
        },
    )
}

fn compact_dead_cast_records_impl(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    retain_cast_years: i64,
    shard_idx: Option<usize>,
    shard_count: usize,
    is_protected: impl Fn(PersonId) -> bool,
) -> usize {
    if retain_cast_years <= 0 {
        return 0;
    }
    let cur_y = i64::from(year);
    // CRITICAL ADR-0002/0017 (`RC6_03:SUB-FP-01`): Winter `compact_dead_cast_records` MUST NEVER
    // read `p.observer_watched` or `w_observer_state`. Blockers use protected history events,
    // recursive `w_world_ledgers`, and dead-to-dead ties (`world_ticker_pruning.gd:1271-1295`).
    let player_str = player_id.map(|p| p.to_string()).unwrap_or_default();
    let mut blocked_event_bits = vec![false; db.people.next_id() as usize + 1];
    for (_, ev) in db.events.iter() {
        if crate::pruning::events_auctions::is_chronicle_or_bio_blocker(ev, &player_str) {
            for pv in &ev.people {
                if let Some(pid) = pv.as_str().and_then(fast_parse_person_id)
                    && (pid.get() as usize) < blocked_event_bits.len()
                {
                    blocked_event_bits[pid.get() as usize] = true;
                }
            }
            if let Some(data) = ev.data.as_ref().and_then(Value::as_object) {
                for &dk in crate::pruning::events_auctions::EVENT_ACTOR_DATA_KEYS {
                    if let Some(pid) = data
                        .get(dk)
                        .and_then(Value::as_str)
                        .and_then(fast_parse_person_id)
                        && (pid.get() as usize) < blocked_event_bits.len()
                    {
                        blocked_event_bits[pid.get() as usize] = true;
                    }
                }
            }
        }
    }
    let ledger_raw_bits = crate::pruning::collect_world_ledger_person_bits(db);
    let mut to_slim: Vec<(PersonId, bool, bool)> = Vec::new();
    for (pid, p) in db.people.iter() {
        if p.alive
            || p.compacted == Some(true)
            || p.cast_compacted == Some(true)
            || p.is_player
            || Some(pid) == player_id
        {
            continue;
        }
        if let Some(s_idx) = shard_idx
            && shard_count > 1
            && pid_shard_bucket(&p.id, shard_count) != s_idx
        {
            continue;
        }
        if is_protected(pid)
            || is_prior_or_divine(p)
            || p.met_player == Some(true)
            || attitude_nonzero(p)
            || p.agent
                .as_ref()
                .and_then(|a| a.get("arc_id"))
                .and_then(Value::as_str)
                .is_some_and(|s| !s.trim().is_empty())
        {
            continue;
        }
        let has_pl_ms = p
            .player_milestones
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty());
        let is_bio_only = p.has_ledger_or_biography_milestone == Some(true)
            && p.hoa_than_root_tier.unwrap_or(0) <= 0
            && !has_pl_ms;
        let is_true_cast = is_cast_or_history(p);
        let is_long_dead_noncast =
            !is_true_cast && !is_bio_only && p.hoa_than_root_tier.unwrap_or(0) <= 0 && !has_pl_ms;

        if !(is_true_cast || is_bio_only || is_long_dead_noncast) {
            continue;
        }
        let Some(dy) = death_year_of(p) else {
            continue;
        };
        let eff_retain = if is_bio_only {
            retain_cast_years.min(10)
        } else {
            retain_cast_years
        };
        if cur_y - dy <= eff_retain {
            continue;
        }
        let live_tie = has_living_tie(db, pid);
        if live_tie {
            continue;
        }
        // Defer unblocked non-cast dead strangers to Spring `compact_dead_strangers`,
        // but slim event-, world-ledger-, or dead-tie-blocked non-cast dead records in Winter!
        let pidx = pid.get() as usize;
        let has_blocker = blocked_event_bits.get(pidx).copied().unwrap_or(false)
            || ledger_raw_bits.get(pidx).copied().unwrap_or(false)
            || !db.ties_by_person(pid).is_empty();
        if is_long_dead_noncast && !has_blocker {
            continue;
        }
        to_slim.push((pid, is_true_cast, is_long_dead_noncast));
    }

    let count = to_slim.len();
    for (pid, is_true_cast, is_long_dead_noncast) in to_slim {
        if let Some(p) = db.people.get_mut(pid) {
            strip_heavy_dead_cast_fields(p, is_true_cast, is_long_dead_noncast);
            p.cast_compacted = Some(true);
        }
        db.ratings.shift_remove(&pid.to_string());
    }
    count
}

fn strip_heavy_dead_cast_fields(
    p: &mut PersonRecord,
    is_true_cast: bool,
    is_long_dead_noncast: bool,
) {
    p.techniques = OrdMap::new();
    p.main_tech = None;
    p.aux_tech.clear();
    p.second_tech = None;
    p.tree_nodes.clear();
    p.tree_points = None;
    p.tree_baseline = None;
    p.side_tree_ranks = None;
    p.capabilities = None;
    p.way_nodes_open = None;
    p.diagram = None;
    p.diagram_preset_foreseen = None;
    p.diagram_preset_ambush = None;
    p.known_diagrams.clear();
    p.known_blueprints.clear();
    p.known_talisman_patterns.clear();
    p.linh_can = None;
    p.thien_phu = None;
    p.npc_traits = None;
    p.traits.clear();
    p.tie_rows.clear();
    p.agent = None;
    p.skills = None;
    p.formations = None;
    p.beasts.clear();
    p.insect_colonies = None;
    p.equipped = None;
    p.equip_slots = None;
    p.talisman_pouch = None;
    p.slotted_talismans = None;
    p.slotted_phu_bao = None;
    p.sealing_job = None;
    p.pill_uses = None;
    p.visited = None;
    p.bt_fate = None;
    p.stone_boost = None;
    p.estate_at_death = None;
    p.power = None;
    p.tu_vi = 0.0;
    p.attempt_log.clear();
    p.met_list.clear();
    p.wants = None;
    p.secret = None;
    p.secrets = None;
    p.natal_item_id = None;
    p.natal_paused = None;
    p.natal_base_seasons = None;
    p.natal_anchor_season = None;
    p.natal_seasons = None;
    p.vitality = 0.0;
    p.home_id = None;
    p.dan_doc = 0.0;
    p.tam_ma = 0.0;
    p.lifespan_bonus = 0.0;
    p.level_peak = 0;
    p.dao_do_masteries = None;
    p.bare_attempts = 0;
    p.failed_pills = 0;
    p.talisman_used = None;
    p.has_insight = None;
    p.cap_used = None;
    p.fight_meters = None;
    p.interaction_buffs = None;
    p.tribulation_buffs = None;
    p.quest_boons = None;
    p.active_visits = None;
    p.interaction_flags = None;
    p.heart_demon_used = None;
    p.season_time_used = None;
    p.last_talk_season = None;
    p.blink_year = None;
    p.quest_gain_total_w = None;
    p.milestone_founded_clan = None;
    p.last_trait_shift_season = None;
    p.quest_tree_points_used = None;
    p.gp_st_season = None;
    p.gp_st_raw_used = None;
    p.gp_access_toggles = None;
    p.sealing_exhaustion_seasons = 0;
    for &ek in DEAD_CAST_STRIP_EXTRA_KEYS {
        p.extras.shift_remove(ek);
    }
    if is_true_cast {
        if p.memories.len() > DEAD_CAST_MAX_MEMORIES {
            let start = p.memories.len() - DEAD_CAST_MAX_MEMORIES;
            p.memories = p.memories.drain(start..).collect();
        }
        p.memories = p
            .memories
            .iter()
            .filter_map(|m| {
                let obj = m.as_object()?;
                let mut sm = serde_json::Map::new();
                sm.insert(
                    "yr".to_owned(),
                    json!(
                        obj.get("yr")
                            .or_else(|| obj.get("year"))
                            .and_then(Value::as_i64)
                            .unwrap_or(0)
                    ),
                );
                sm.insert(
                    "s".to_owned(),
                    json!(
                        obj.get("s")
                            .or_else(|| obj.get("season"))
                            .and_then(Value::as_i64)
                            .unwrap_or(0)
                    ),
                );
                sm.insert(
                    "kind".to_owned(),
                    json!(obj.get("kind").and_then(Value::as_str).unwrap_or("")),
                );
                if let Some(rid) = obj
                    .get("ref_id")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
                {
                    sm.insert("ref_id".to_owned(), json!(rid));
                }
                if let Some(pd) = obj.get("params").and_then(Value::as_object) {
                    let mut kept_p = serde_json::Map::new();
                    if let Some(cn) = pd
                        .get("created_name")
                        .and_then(Value::as_str)
                        .filter(|s| !s.is_empty())
                    {
                        kept_p.insert("created_name".to_owned(), json!(cn));
                    }
                    if let Some(np) = pd
                        .get("name_parts")
                        .and_then(Value::as_object)
                        .filter(|o| !o.is_empty())
                    {
                        kept_p.insert("name_parts".to_owned(), Value::Object(np.clone()));
                    }
                    if let Some(lp) = pd
                        .get("lineage_parts")
                        .and_then(Value::as_object)
                        .filter(|o| !o.is_empty())
                    {
                        kept_p.insert("lineage_parts".to_owned(), Value::Object(lp.clone()));
                    }
                    if !kept_p.is_empty() {
                        sm.insert("params".to_owned(), Value::Object(kept_p));
                    }
                }
                Some(Value::Object(sm))
            })
            .collect();
    } else {
        p.memories.clear();
        if is_long_dead_noncast {
            p.life_ledger.clear();
        }
    }
}

fn is_prior_or_divine(p: &PersonRecord) -> bool {
    if p.extras.is_empty() {
        return false;
    }
    ["prior_player", "prior_life", "was_player", "divine_touched"]
        .iter()
        .any(|k| p.extras.get(*k).and_then(Value::as_bool) == Some(true))
}

fn is_cast_or_history(p: &PersonRecord) -> bool {
    if p.cast_key.as_deref().is_some_and(|s| !s.is_empty())
        || matches!(p.created_by.as_deref(), Some("cast") | Some("history"))
    {
        return true;
    }
    if p.extras.is_empty() {
        return false;
    }
    p.extras.get("fixed").and_then(Value::as_bool) == Some(true)
        || p.extras.get("history").and_then(Value::as_bool) == Some(true)
}

fn has_durable_milestones(p: &PersonRecord) -> bool {
    p.has_ledger_or_biography_milestone == Some(true)
        || p.hoa_than_root_tier.unwrap_or(0) > 0
        || p.player_milestones
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty())
}

fn attitude_nonzero(p: &PersonRecord) -> bool {
    p.attitude.as_ref().and_then(Value::as_i64).unwrap_or(0) != 0
}

fn death_year_of(p: &PersonRecord) -> Option<i64> {
    p.death_year
        .or_else(|| p.extras.get("died_year").and_then(Value::as_i64))
}

fn has_living_tie(db: &WorldDb, pid: PersonId) -> bool {
    db.ties_by_person(pid).iter().any(|&tid| {
        let Some(t) = db.ties.get(tid) else {
            return false;
        };
        let other = match fast_parse_person_id(&t.a) {
            Some(pa) if pa == pid => &t.b,
            _ => &t.a,
        };
        fast_parse_person_id(other)
            .and_then(|op| db.people.get(op))
            .is_some_and(|op| op.alive)
    })
}
