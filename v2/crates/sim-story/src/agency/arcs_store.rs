//! Persistence layer for `w_npc_arcs` supporting both canonical Y200 `"active"` schema
//! (`arc_id`, `variant_id`, `roles.{lead_a,lead_b}`, `stage_entered_season`) and legacy v2
//! `"arcs"` saves (`IC-M2-05`, `RC6-04-P1-44`).

use serde_json::{Map, Value, json};
use sim_core::{OrdMap, PersonId};
use sim_state::WorldDb;
use sim_world::tick_ctx::ActorClaims;

use super::{ArcRecord, CLAIM_OWNER, arcs_seed};

/// Shared filter deciding whether a legacy `w_npc_arcs["arcs"]` row may be loaded or migrated
/// when canonical `w_npc_arcs["active"]` is present (`RC16-4B-P2-13`).
fn should_migrate_legacy_arc(has_active_key: bool, obj: &Map<String, Value>) -> bool {
    !has_active_key || obj.get("divine").and_then(Value::as_bool) == Some(true)
}

/// Batched persistence payload passed to [`apply_arc_updates`].
pub(super) struct ArcUpdateBatch {
    pub dirty_updates: Vec<ArcRecord>,
    pub new_arcs: Vec<ArcRecord>,
    pub claim_writes: Vec<(String, String, i64)>,
    pub claim_clears: Vec<(String, String)>,
    pub fallback_reasons: OrdMap<String, String>,
    pub recent_closed_cap: usize,
    pub abs_season: i64,
    pub pair_cooldown_seasons: i64,
}

/// Parses one JSON arc object in either Y200 (`arc_id`, `roles.{lead_a,lead_b}`,
/// `stage_entered_season`) or legacy v2 (`id`, `lead_a`, `lead_b`, `stage_started_season`) form.
fn parse_arc_record(obj: &Map<String, Value>) -> Option<ArcRecord> {
    let state = obj.get("state").and_then(Value::as_str).unwrap_or("");
    if state != "SEEDED" && state != "STAGE_ACTIVE" {
        return None;
    }
    let id = obj
        .get("arc_id")
        .or_else(|| obj.get("id"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    if id.is_empty() {
        return None;
    }
    let family = obj
        .get("family")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let variant_id = obj
        .get("variant_id")
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let roles = obj.get("roles").and_then(Value::as_object);
    let lead_a = roles
        .and_then(|r| r.get("lead_a"))
        .or_else(|| obj.get("lead_a"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let lead_b = roles
        .and_then(|r| r.get("lead_b"))
        .or_else(|| obj.get("lead_b"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let stage = obj.get("stage").and_then(Value::as_u64).unwrap_or(1) as u32;
    let stage_started_season = obj
        .get("stage_entered_season")
        .or_else(|| obj.get("stage_started_season"))
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let next_eligible_season = obj.get("next_eligible_season").and_then(Value::as_i64);
    Some(ArcRecord {
        id,
        family,
        variant_id,
        state: state.to_owned(),
        lead_a,
        lead_b,
        stage,
        stage_started_season,
        next_eligible_season,
    })
}

fn read_i64_any(v: &Value) -> Option<i64> {
    v.as_i64()
        .or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f as i64))
}

/// Hydrates in-memory [`ActorClaims`] from persisted `WorldDb` sources (`IC-W14-M1-03`, `RC4B-P1-05`):
/// 1. All non-expired valid entries in `w_npc_arcs["actor_claims"]`,
/// 2. All leads of active arcs in `w_npc_arcs["active"]` (and legacy `"arcs"`),
/// 3. All living non-player NPCs holding an active `agent["milestone"]`.
///
/// Clears stale in-memory claims first so post-load / post-rollback hydration is an exact mirror.
pub fn hydrate_claims_from_db(db: &WorldDb, claims: &mut ActorClaims, abs_season: i64) -> usize {
    claims.clear();
    // 1. Canonical persisted `w_npc_arcs["actor_claims"]`.
    if let Some(ac) = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
    {
        for (pid_str, entry) in ac {
            let Some(obj) = entry.as_object() else {
                continue;
            };
            let until_s = obj.get("until_season").and_then(read_i64_any).unwrap_or(-1);
            if until_s < abs_season {
                continue;
            }
            let owner = obj.get("owner").and_then(Value::as_str).unwrap_or("");
            let ref_id = obj
                .get("ref_id")
                .and_then(Value::as_str)
                .map(str::trim)
                .unwrap_or("");
            let key = if !ref_id.is_empty() { ref_id } else { owner };
            if key.is_empty() {
                continue;
            }
            if let Ok(pid) = pid_str.parse::<PersonId>()
                && db.people.get(pid).is_some_and(|p| p.alive && !p.is_player)
            {
                claims.upsert_from_db(pid, key, until_s);
            }
        }
    }
    // 2. Active arc leads (ensuring Y200 / legacy saves without `actor_claims` stay protected).
    for arc in load_active_arcs(db) {
        let expires = (arc.stage_started_season + 16).max(abs_season + 1);
        for lead in [&arc.lead_a, &arc.lead_b] {
            if let Ok(pid) = lead.parse::<PersonId>()
                && db.people.get(pid).is_some_and(|p| p.alive && !p.is_player)
                && !claims.is_claimed(pid, None)
            {
                claims.upsert_from_db(pid, &arc.id, expires);
            }
        }
    }
    // 3. Active multi-season milestones stored on `person.agent["milestone"]`.
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast || p.is_player {
            continue;
        }
        if let Some(ms) = p
            .agent
            .as_ref()
            .and_then(|v| v.get("milestone"))
            .and_then(Value::as_object)
        {
            let finish = ms
                .get("finish_season")
                .and_then(read_i64_any)
                .unwrap_or(abs_season);
            if finish >= abs_season && !claims.is_claimed(pid, None) {
                claims.upsert_from_db(
                    pid,
                    crate::agency::milestones::MILESTONE_CLAIM_OWNER,
                    finish,
                );
            }
        }
    }
    claims.len()
}

/// Returns `true` when `db` has persisted `actor_claims`, active arcs, or active milestones.
pub(crate) fn has_persisted_claims_or_active_arcs(db: &WorldDb) -> bool {
    if let Some(arcs) = db.world.w_npc_arcs.as_ref() {
        if arcs
            .get("actor_claims")
            .and_then(Value::as_object)
            .is_some_and(|m| !m.is_empty())
        {
            return true;
        }
        if arcs
            .get("active")
            .and_then(Value::as_array)
            .is_some_and(|a| !a.is_empty())
        {
            return true;
        }
        if arcs.get("arcs").and_then(Value::as_array).is_some_and(|a| {
            a.iter().any(|v| {
                matches!(
                    v.get("state").and_then(Value::as_str),
                    Some("SEEDED" | "STAGE_ACTIVE")
                )
            })
        }) {
            return true;
        }
    }
    db.living().iter().any(|&pid| {
        db.people.get(pid).is_some_and(|p| {
            p.alive
                && !p.is_player
                && p.agent
                    .as_ref()
                    .and_then(|v| v.get("milestone"))
                    .is_some_and(Value::is_object)
        })
    })
}

/// Synchronizes a single claim entry into `w_npc_arcs["actor_claims"]` (`IC-W14-M1-03`).
pub(crate) fn sync_persisted_actor_claim(
    db: &mut WorldDb,
    pid: PersonId,
    owner_kind: &str,
    ref_id: &str,
    until_season: i64,
) {
    let map = db.world.w_npc_arcs.get_or_insert_with(OrdMap::new);
    if !matches!(map.get("actor_claims"), Some(Value::Object(_))) {
        map.insert("actor_claims".to_owned(), Value::Object(Map::new()));
    }
    if let Some(Value::Object(ac)) = map.get_mut("actor_claims") {
        ac.insert(
            pid.to_string(),
            json!({
                "owner": owner_kind,
                "ref_id": ref_id,
                "until_season": until_season,
            }),
        );
    }
}

/// Removes a persisted claim entry from `w_npc_arcs["actor_claims"]` when owned by `expected_ref`
/// (or unconditionally when `expected_ref` is `None`).
pub(crate) fn clear_persisted_actor_claim(
    db: &mut WorldDb,
    pid: PersonId,
    expected_ref: Option<&str>,
) {
    let Some(Value::Object(ac)) = db
        .world
        .w_npc_arcs
        .as_mut()
        .and_then(|m| m.get_mut("actor_claims"))
    else {
        return;
    };
    let pid_s = pid.to_string();
    let should_remove = match (ac.get(&pid_s), expected_ref) {
        (Some(entry), Some(want)) => {
            let cur_ref = entry.get("ref_id").and_then(Value::as_str).unwrap_or("");
            let cur_owner = entry.get("owner").and_then(Value::as_str).unwrap_or("");
            cur_ref == want || cur_owner == want
        }
        (Some(_), None) => true,
        (None, _) => false,
    };
    if should_remove {
        ac.remove(&pid_s);
    }
}

/// Loads all active (`SEEDED` / `STAGE_ACTIVE`) arcs from `w_npc_arcs["active"]` (canonical Y200)
/// with fallback to legacy `w_npc_arcs["arcs"]`.
pub(super) fn load_active_arcs(db: &WorldDb) -> Vec<ArcRecord> {
    let Some(map) = db.world.w_npc_arcs.as_ref() else {
        return Vec::new();
    };
    let mut seen: OrdMap<String, ()> = OrdMap::new();
    let mut closed: OrdMap<String, ()> = OrdMap::new();
    if let Some(arr) = map.get("recent_closed_ids").and_then(Value::as_array) {
        for v in arr {
            if let Some(id) = v.as_str() {
                closed.insert(id.to_owned(), ());
            }
        }
    }
    let mut out = Vec::new();
    let has_active_key = map.get("active").is_some_and(Value::is_array);
    if let Some(arr) = map.get("active").and_then(Value::as_array) {
        for val in arr {
            if let Some(obj) = val.as_object()
                && let Some(rec) = parse_arc_record(obj)
                && !seen.contains_key(&rec.id)
            {
                seen.insert(rec.id.clone(), ());
                out.push(rec);
            }
        }
    }
    if let Some(arr) = map.get("arcs").and_then(Value::as_array) {
        for val in arr {
            let Some(obj) = val.as_object() else {
                continue;
            };
            if !should_migrate_legacy_arc(has_active_key, obj) {
                continue;
            }
            if let Some(rec) = parse_arc_record(obj)
                && !seen.contains_key(&rec.id)
                && !closed.contains_key(&rec.id)
            {
                seen.insert(rec.id.clone(), ());
                out.push(rec);
            }
        }
    }
    out
}

/// Serializes an [`ArcRecord`] into the canonical Y200 `"active"` JSON shape, preserving any
/// extra Y200 fields (`place_id`, `seeded_season`, `next_eligible_season`, `cause_ref`, etc.)
/// carried by `existing`.
fn to_canonical_active_json(arc: &ArcRecord, existing: Option<&Map<String, Value>>) -> Value {
    let mut obj = existing.cloned().unwrap_or_default();
    obj.insert("arc_id".to_owned(), Value::String(arc.id.clone()));
    obj.insert("family".to_owned(), Value::String(arc.family.clone()));
    obj.insert(
        "variant_id".to_owned(),
        Value::String(arc.variant_id.clone()),
    );
    obj.insert("stage".to_owned(), json!(arc.stage));
    obj.insert("state".to_owned(), Value::String(arc.state.clone()));
    let mut roles = obj
        .get("roles")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    roles.insert("lead_a".to_owned(), Value::String(arc.lead_a.clone()));
    roles.insert("lead_b".to_owned(), Value::String(arc.lead_b.clone()));
    obj.insert("roles".to_owned(), Value::Object(roles));
    obj.insert(
        "stage_entered_season".to_owned(),
        json!(arc.stage_started_season),
    );
    if let Some(ne) = arc.next_eligible_season {
        obj.insert("next_eligible_season".to_owned(), json!(ne));
    }
    Value::Object(obj)
}

/// Serializes an [`ArcRecord`] into legacy-readable mirror shape for `"arcs"` consumers.
fn to_legacy_mirror_json(arc: &ArcRecord, fallback_reason: Option<&str>) -> Value {
    let mut obj = Map::new();
    obj.insert("id".to_owned(), Value::String(arc.id.clone()));
    obj.insert("arc_id".to_owned(), Value::String(arc.id.clone()));
    obj.insert("family".to_owned(), Value::String(arc.family.clone()));
    obj.insert(
        "variant_id".to_owned(),
        Value::String(arc.variant_id.clone()),
    );
    obj.insert("state".to_owned(), Value::String(arc.state.clone()));
    obj.insert("lead_a".to_owned(), Value::String(arc.lead_a.clone()));
    obj.insert("lead_b".to_owned(), Value::String(arc.lead_b.clone()));
    obj.insert("stage".to_owned(), json!(arc.stage));
    obj.insert(
        "stage_started_season".to_owned(),
        json!(arc.stage_started_season),
    );
    if let Some(reason) = fallback_reason.filter(|s| !s.is_empty()) {
        obj.insert(
            "fallback_reason".to_owned(),
            Value::String(reason.to_owned()),
        );
    }
    Value::Object(obj)
}

/// Persists updated/newly seeded arcs to canonical `w_npc_arcs["active"]`, maintains
/// `"recent_closed_ids"`, lifetime timeout counters (`IC-W15-M3-01`), `"pair_cooldowns"`
/// (`RC16-4B-P2-14`), compatibility `"arcs"` mirror, and ownership-checked `"actor_claims"`
/// (`RC15-4B-P0-01`, `RC16-4B-P1-09`, `RC16-4B-P2-13`).
pub(super) fn apply_arc_updates(db: &mut WorldDb, batch: ArcUpdateBatch) {
    let ArcUpdateBatch {
        dirty_updates,
        new_arcs,
        claim_writes,
        claim_clears,
        fallback_reasons,
        recent_closed_cap,
        abs_season,
        pair_cooldown_seasons,
    } = batch;
    let cap = recent_closed_cap.max(1);
    let map = db.world.w_npc_arcs.get_or_insert_with(OrdMap::new);
    let has_active_key = map.get("active").is_some_and(Value::is_array);

    // Index existing active entries by `arc_id` so extra Y200 metadata survives updates.
    let mut active_by_id: OrdMap<String, Map<String, Value>> = OrdMap::new();
    if let Some(arr) = map.get("active").and_then(Value::as_array) {
        for v in arr {
            if let Some(obj) = v.as_object()
                && let Some(id) = obj
                    .get("arc_id")
                    .or_else(|| obj.get("id"))
                    .and_then(Value::as_str)
                && !id.is_empty()
            {
                active_by_id.insert(id.to_owned(), obj.clone());
            }
        }
    }

    let mut closed_ids: Vec<String> = map
        .get("recent_closed_ids")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();

    let mut legacy_closed: Vec<Value> = map
        .get("arcs")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter(|v| {
                    let st = v.get("state").and_then(Value::as_str).unwrap_or("");
                    st != "SEEDED" && st != "STAGE_ACTIVE"
                })
                .cloned()
                .collect()
        })
        .unwrap_or_default();

    let mut closed_total = map
        .get("closed_total")
        .and_then(read_i64_any)
        .unwrap_or(0)
        .max(0) as u64;
    let mut fallback_timeout_total = map
        .get("fallback_timeout_total")
        .and_then(read_i64_any)
        .unwrap_or(0)
        .max(0) as u64;
    let mut newly_closed_pairs: Vec<(PersonId, PersonId)> = Vec::new();

    let mut updated_ids: OrdMap<String, ()> = OrdMap::new();
    for arc in dirty_updates {
        updated_ids.insert(arc.id.clone(), ());
        let is_active = arc.state == "SEEDED" || arc.state == "STAGE_ACTIVE";
        if is_active {
            let prev = active_by_id.get(&arc.id).cloned();
            if let Value::Object(obj) = to_canonical_active_json(&arc, prev.as_ref()) {
                active_by_id.insert(arc.id, obj);
            }
        } else {
            let reason = fallback_reasons.get(&arc.id).map(String::as_str);
            active_by_id.shift_remove(&arc.id);
            if let (Ok(pa), Ok(pb)) = (
                arc.lead_a.parse::<PersonId>(),
                arc.lead_b.parse::<PersonId>(),
            ) {
                newly_closed_pairs.push((pa, pb));
            }
            if !closed_ids.iter().any(|s| s == &arc.id) {
                closed_ids.push(arc.id.clone());
                closed_total += 1;
                if arc.state == "FALLBACK_RESOLVED" && reason == Some("timeout") {
                    fallback_timeout_total += 1;
                }
            }
            legacy_closed.push(to_legacy_mirror_json(&arc, reason));
        }
    }

    for arc in new_arcs {
        let is_active = arc.state == "SEEDED" || arc.state == "STAGE_ACTIVE";
        if is_active {
            if let Value::Object(obj) = to_canonical_active_json(&arc, None) {
                active_by_id.insert(arc.id, obj);
            }
        } else {
            let reason = fallback_reasons.get(&arc.id).map(String::as_str);
            if let (Ok(pa), Ok(pb)) = (
                arc.lead_a.parse::<PersonId>(),
                arc.lead_b.parse::<PersonId>(),
            ) {
                newly_closed_pairs.push((pa, pb));
            }
            if !closed_ids.iter().any(|s| s == &arc.id) {
                closed_ids.push(arc.id.clone());
                closed_total += 1;
                if arc.state == "FALLBACK_RESOLVED" && reason == Some("timeout") {
                    fallback_timeout_total += 1;
                }
            }
            legacy_closed.push(to_legacy_mirror_json(&arc, reason));
        }
    }

    // Preserve only eligible legacy active entries (`RC16-4B-P2-13`: match `load_active_arcs`).
    if let Some(arr) = map.get("arcs").and_then(Value::as_array) {
        for v in arr {
            if let Some(obj) = v.as_object()
                && should_migrate_legacy_arc(has_active_key, obj)
                && let Some(rec) = parse_arc_record(obj)
                && !updated_ids.contains_key(&rec.id)
                && !active_by_id.contains_key(&rec.id)
                && !closed_ids.iter().any(|s| s == &rec.id)
                && let Value::Object(canon) = to_canonical_active_json(&rec, Some(obj))
            {
                active_by_id.insert(rec.id, canon);
            }
        }
    }

    if closed_ids.len() > cap {
        let drop_n = closed_ids.len() - cap;
        closed_ids.drain(0..drop_n);
    }
    if legacy_closed.len() > cap {
        let drop_n = legacy_closed.len() - cap;
        legacy_closed.drain(0..drop_n);
    }

    let mut active_arr: Vec<Value> = Vec::with_capacity(active_by_id.len());
    let mut legacy_arr: Vec<Value> = Vec::with_capacity(active_by_id.len() + legacy_closed.len());
    for (_, obj) in active_by_id.iter() {
        if let Some(rec) = parse_arc_record(obj) {
            legacy_arr.push(to_legacy_mirror_json(&rec, None));
        }
        active_arr.push(Value::Object(obj.clone()));
    }
    legacy_arr.extend(legacy_closed);

    map.insert("active".to_owned(), Value::Array(active_arr));
    map.insert("arcs".to_owned(), Value::Array(legacy_arr));
    map.insert(
        "recent_closed_ids".to_owned(),
        Value::Array(closed_ids.into_iter().map(Value::String).collect()),
    );
    map.insert("closed_total".to_owned(), json!(closed_total));
    map.insert(
        "fallback_timeout_total".to_owned(),
        json!(fallback_timeout_total),
    );

    if !newly_closed_pairs.is_empty() {
        let mut cd_map = map
            .get("pair_cooldowns")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        cd_map.retain(|_, v| read_i64_any(v).is_some_and(|u| u > abs_season));
        let cd_until = abs_season + pair_cooldown_seasons.max(1);
        for (pa, pb) in newly_closed_pairs {
            cd_map.insert(arcs_seed::pair_cooldown_key(pa, pb), json!(cd_until));
        }
        map.insert("pair_cooldowns".to_owned(), Value::Object(cd_map));
    }

    if !claim_writes.is_empty() || !claim_clears.is_empty() {
        let mut ac = map
            .get("actor_claims")
            .and_then(Value::as_object)
            .cloned()
            .unwrap_or_default();
        for (pid, closed_arc_id) in claim_clears {
            let matches_closed = ac.get(&pid).is_some_and(|entry| {
                let cur_ref = entry.get("ref_id").and_then(Value::as_str).unwrap_or("");
                let cur_owner = entry.get("owner").and_then(Value::as_str).unwrap_or("");
                cur_ref == closed_arc_id || (cur_ref.is_empty() && cur_owner == CLAIM_OWNER)
            });
            if matches_closed {
                ac.remove(&pid);
            }
        }
        for (pid, arc_id, until) in claim_writes {
            // `RC16-4B-P1-09`: never overwrite an active claim owned by another subsystem or arc.
            let blocked_by_other = ac.get(&pid).is_some_and(|entry| {
                let cur_until = entry
                    .get("until_season")
                    .and_then(read_i64_any)
                    .unwrap_or(-1);
                if cur_until < abs_season {
                    return false;
                }
                let cur_ref = entry.get("ref_id").and_then(Value::as_str).unwrap_or("");
                let cur_owner = entry.get("owner").and_then(Value::as_str).unwrap_or("");
                !(cur_ref == arc_id || (cur_ref.is_empty() && cur_owner == CLAIM_OWNER))
            });
            if !blocked_by_other {
                ac.insert(
                    pid,
                    json!({ "owner": CLAIM_OWNER, "ref_id": arc_id, "until_season": until }),
                );
            }
        }
        map.insert("actor_claims".to_owned(), Value::Object(ac));
    }
}

/// Checks if `(pid_a, pid_b)` has a pending `ket_nghia` pin in `w_tie_queue` (`RC6-04-P2-26`).
pub(super) fn has_pending_ket_nghia_tie(db: &WorldDb, pid_a: PersonId, pid_b: PersonId) -> bool {
    let Some(queue_rec) = db.world.w_tie_queue.as_ref() else {
        return false;
    };
    let mut a_buf = [0_u8; 16];
    let mut b_buf = [0_u8; 16];
    let a_str = crate::story_facts::fmt_pid_stack(pid_a, &mut a_buf);
    let b_str = crate::story_facts::fmt_pid_stack(pid_b, &mut b_buf);
    for key in ["queue", "items", "ops"] {
        let Some(arr) = queue_rec.get(&key.to_owned()).and_then(Value::as_array) else {
            continue;
        };
        for entry in arr {
            let Some(obj) = entry.as_object() else {
                continue;
            };
            let payload = obj.get("payload").and_then(Value::as_object);
            let qa = obj
                .get("a")
                .or_else(|| payload.and_then(|p| p.get("a")))
                .and_then(Value::as_str)
                .unwrap_or("");
            let qb = obj
                .get("b")
                .or_else(|| payload.and_then(|p| p.get("b")))
                .and_then(Value::as_str)
                .unwrap_or("");
            if !((qa == a_str && qb == b_str) || (qa == b_str && qb == a_str)) {
                continue;
            }
            let pk = obj
                .get("pk")
                .or_else(|| payload.and_then(|p| p.get("pk")))
                .and_then(Value::as_str)
                .unwrap_or("");
            let op = obj.get("op").and_then(Value::as_str).unwrap_or("");
            if pk == "ket_nghia" || op == "pin_ket_nghia" {
                return true;
            }
        }
    }
    false
}
