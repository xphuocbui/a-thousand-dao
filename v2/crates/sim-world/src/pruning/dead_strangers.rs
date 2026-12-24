//! Dead-stranger stubbing (Spring) and dead-cast record slimming (Winter).
//!
//! Mirrors `src/gameplay/world/world_ticker_pruning.gd`:
//! **CRITICAL:** `compact_dead_cast_records` defers unblocked non-cast dead strangers to Spring
//! so Winter NEVER stamps `cast_compacted = true` before Spring can stub `compacted = true`.

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, fnv1a_32_str};
use sim_data::PersonRecord;
use sim_state::WorldDb;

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

/// Spring S11 pass: stubs eligible dead strangers (`compacted = true`) and drops their ratings.
pub fn compact_dead_strangers(
    db: &mut WorldDb,
    year: i32,
    player_id: Option<PersonId>,
    retain_full_years: i64,
    protected_ids: &OrdMap<PersonId, ()>,
) -> usize {
    if retain_full_years <= 0 {
        return 0;
    }
    let cur_y = i64::from(year);
    let mut to_stub: Vec<PersonId> = Vec::new();
    for (pid, p) in db.people.iter() {
        if p.alive
            || p.compacted == Some(true)
            || p.cast_compacted == Some(true)
            || p.is_player
            || Some(pid) == player_id
            || protected_ids.get(&pid).is_some()
            || is_prior_or_divine(p)
            || is_cast_or_history(p)
            || p.met_player == Some(true)
            || has_durable_milestones(p)
            || attitude_nonzero(p)
        {
            continue;
        }
        let Some(dy) = death_year_of(p) else {
            continue;
        };
        if cur_y - dy <= retain_full_years {
            continue;
        }
        if has_living_tie(db, pid) {
            continue;
        }
        to_stub.push(pid);
    }

    let count = to_stub.len();
    for pid in to_stub {
        if let Some(old) = db.people.get(pid).cloned() {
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
                breakthrough_ages: old.breakthrough_ages,
                hoa_than_root_tier: old.hoa_than_root_tier,
                ever_joined_sect: old.ever_joined_sect,
                player_milestones: old.player_milestones,
                has_ledger_or_biography_milestone: old.has_ledger_or_biography_milestone,
                compacted: Some(true),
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
    if retain_cast_years <= 0 {
        return 0;
    }
    let cur_y = i64::from(year);
    let mut to_slim: Vec<(PersonId, bool)> = Vec::new();
    for (pid, p) in db.people.iter() {
        if let Some(s_idx) = shard_idx
            && shard_count > 1
            && pid_shard_bucket(&p.id, shard_count) != s_idx
        {
            continue;
        }
        if p.alive
            || p.compacted == Some(true)
            || p.cast_compacted == Some(true)
            || p.is_player
            || Some(pid) == player_id
            || is_prior_or_divine(p)
            || p.met_player == Some(true)
            || attitude_nonzero(p)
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
        // Defer any unblocked non-cast dead stranger to Spring `compact_dead_strangers`!
        if is_long_dead_noncast && !has_living_tie(db, pid) {
            continue;
        }
        if has_living_tie(db, pid) {
            continue;
        }
        to_slim.push((pid, is_true_cast));
    }

    let count = to_slim.len();
    for (pid, is_true_cast) in to_slim {
        if let Some(p) = db.people.get_mut(pid) {
            strip_heavy_dead_cast_fields(p, is_true_cast);
            p.cast_compacted = Some(true);
        }
        db.ratings.shift_remove(&pid.to_string());
    }
    count
}

fn strip_heavy_dead_cast_fields(p: &mut PersonRecord, is_true_cast: bool) {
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
                Some(json!({
                    "yr": obj.get("yr").and_then(Value::as_i64).unwrap_or(0),
                    "s": obj.get("s").and_then(Value::as_i64).unwrap_or(0),
                    "kind": obj.get("kind").and_then(Value::as_str).unwrap_or(""),
                }))
            })
            .collect();
    } else {
        p.memories.clear();
        p.life_ledger.clear();
    }
}

fn is_prior_or_divine(p: &PersonRecord) -> bool {
    if p.extras.is_empty() {
        return false;
    }
    ["prior_player", "prior_life", "was_player", "divine_touched"]
        .iter()
        .any(|k| p.extras.get(&(*k).to_owned()).and_then(Value::as_bool) == Some(true))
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
    p.extras.get(&"fixed".to_owned()).and_then(Value::as_bool) == Some(true)
        || p.extras.get(&"history".to_owned()).and_then(Value::as_bool) == Some(true)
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
    p.death_year.or_else(|| {
        p.extras
            .get(&"died_year".to_owned())
            .and_then(Value::as_i64)
    })
}

fn has_living_tie(db: &WorldDb, pid: PersonId) -> bool {
    db.ties_by_person(pid).iter().any(|&tid| {
        let Some(t) = db.ties.get(tid) else {
            return false;
        };
        let other = match t.a.parse::<PersonId>().ok() {
            Some(pa) if pa == pid => &t.b,
            _ => &t.a,
        };
        other
            .parse::<PersonId>()
            .ok()
            .and_then(|op| db.people.get(op))
            .is_some_and(|op| op.alive)
    })
}
