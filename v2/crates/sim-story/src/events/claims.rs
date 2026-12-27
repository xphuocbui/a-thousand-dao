//! Actor claim synchronization (`ActorClaims` <-> `w_npc_arcs.actor_claims`, `IC-W14-M1-03`)
//! and persisted event queue types extracted from `events::validator` (`<= 780` LOC).

use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_data::EventMetaRecord;
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, TickCtx};

const ACTOR_CLAIM_OWNERS: &[&str] = &["cast_life", "scripted", "evergreen", "arc", "milestone"];

/// Owned serializable hook payload stored on queued `"hook"` entries (`RC4A-P2-02`).
#[derive(Debug, Default, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct QueuedHookPayload {
    /// Incoming secret realm name, if any.
    #[serde(default)]
    pub secret_realm_name: String,
    /// Incoming secret realm phase, if any.
    #[serde(default)]
    pub secret_realm_phase: String,
    /// Incoming secret realm slot, if any.
    #[serde(default)]
    pub secret_realm_slot: String,
    /// Whether an `on_leave_sect` hook is a desertion or hostile departure.
    #[serde(default)]
    pub hostile_leave: Option<bool>,
}

impl QueuedHookPayload {
    /// Constructs an owned snapshot from a borrowed [`crate::events::gates::HookGatePayload`].
    #[must_use]
    pub fn from_borrowed(hp: &crate::events::gates::HookGatePayload<'_>) -> Self {
        Self {
            secret_realm_name: hp.secret_realm_name.to_owned(),
            secret_realm_phase: hp.secret_realm_phase.to_owned(),
            secret_realm_slot: hp.secret_realm_slot.to_owned(),
            hostile_leave: hp.hostile_leave,
        }
    }

    /// Borrows this payload with `hook_id` as a [`crate::events::gates::HookGatePayload`].
    #[must_use]
    pub fn as_gate_payload<'a>(
        &'a self,
        hook_id: &'a str,
    ) -> crate::events::gates::HookGatePayload<'a> {
        crate::events::gates::HookGatePayload {
            hook_id,
            secret_realm_name: &self.secret_realm_name,
            secret_realm_phase: &self.secret_realm_phase,
            secret_realm_slot: &self.secret_realm_slot,
            hostile_leave: self.hostile_leave,
        }
    }
}

/// Persisted queue item stored inside `db.event_store.meta["queue"]`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QueuedEvent {
    /// Priority tier (`0` follow-up, `1` hook, `2` pulse).
    pub priority: i64,
    /// Entry kind (`"followup"`, `"story"`, `"hook"`, `"pulse"`).
    pub kind: String,
    /// Owning root actor ID (`""` only for legacy pre-fix queue rows).
    #[serde(default)]
    pub root_id: String,
    /// Follow-up record ID when `kind == "followup"`.
    pub followup_id: String,
    /// Story instance ID when `kind == "story"`.
    pub story_instance_id: String,
    /// Hook slug when `kind == "hook"`.
    pub hook_id: String,
    /// Optional counterpart NPC ID when `kind == "hook"`.
    #[serde(default)]
    pub npc_id: String,
    /// Optional hook gate payload preserved across busy-queue deferral (`RC4A-P2-02`).
    #[serde(default)]
    pub hook_payload: Option<QueuedHookPayload>,
    /// Target event template ID.
    pub event_id: String,
    /// Scheduled absolute season for deterministic FIFO tie-breaking.
    pub scheduled_at: i64,
    /// Target year.
    pub year: i32,
    /// Target season index.
    pub season: u32,
}

/// Result summary for `S8_claims_prepass`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8ClaimsPrepassResult {
    /// Number of stale, dead, malformed, or player entries purged from `actor_claims`.
    pub cleaned_stale: usize,
}

/// Removes expired, malformed, missing, dead, player, or orphaned-arc entries from `w_npc_arcs.actor_claims`,
/// preserving legacy `"ref"`-only rows by mirroring `"ref"` into `"ref_id"` (`RC15-4A-P1-09`).
pub fn cleanup_stale_actor_claims(db: &mut WorldDb, abs_season: i64) -> usize {
    let mut active_arc_ids: OrdMap<String, ()> = OrdMap::new();
    if let Some(arcs_rec) = db.world.w_npc_arcs.as_ref() {
        for key in ["active", "arcs"] {
            if let Some(arr) = arcs_rec.get(key).and_then(Value::as_array) {
                for item in arr {
                    let st = item.get("state").and_then(Value::as_str).unwrap_or("");
                    if !matches!(st, "SEEDED" | "STAGE_ACTIVE") {
                        continue;
                    }
                    if let Some(aid) = item
                        .get("arc_id")
                        .or_else(|| item.get("id"))
                        .and_then(Value::as_str)
                        .map(str::trim)
                        .filter(|s| !s.is_empty())
                    {
                        active_arc_ids.insert(aid.to_owned(), ());
                    }
                }
            }
        }
    }
    let Some(arcs_rec) = db.world.w_npc_arcs.as_mut() else {
        return 0;
    };
    let Some(claims_obj) = arcs_rec
        .get_mut("actor_claims")
        .and_then(Value::as_object_mut)
    else {
        return 0;
    };
    let mut to_remove = Vec::new();
    let mut normalize_refs: Vec<(String, String)> = Vec::new();
    for (pid, entry) in claims_obj.iter() {
        let Some(obj) = entry.as_object() else {
            to_remove.push(pid.clone());
            continue;
        };
        let until_s = obj
            .get("until_season")
            .and_then(json_season_i64)
            .unwrap_or(-1);
        let owner = obj.get("owner").and_then(Value::as_str).unwrap_or("");
        let has_ref_id = obj
            .get("ref_id")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.trim().is_empty());
        let ref_id = obj
            .get("ref_id")
            .or_else(|| obj.get("ref"))
            .and_then(Value::as_str)
            .map(str::trim)
            .unwrap_or("");
        let orphaned_arc = owner == "arc" && !active_arc_ids.contains_key(ref_id);
        if until_s < abs_season
            || !ACTOR_CLAIM_OWNERS.contains(&owner)
            || ref_id.is_empty()
            || orphaned_arc
        {
            to_remove.push(pid.clone());
            continue;
        }
        let valid_npc = pid
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            .is_some_and(|p| p.alive && !p.is_player);
        if !valid_npc {
            to_remove.push(pid.clone());
            continue;
        }
        if !has_ref_id {
            normalize_refs.push((pid.clone(), ref_id.to_owned()));
        }
    }
    for key in &to_remove {
        claims_obj.remove(key);
    }
    for (pid, ref_s) in normalize_refs {
        if let Some(obj) = claims_obj.get_mut(&pid).and_then(Value::as_object_mut) {
            obj.insert("ref_id".to_owned(), Value::String(ref_s));
        }
    }
    to_remove.len()
}

fn json_season_i64(val: &Value) -> Option<i64> {
    val.as_i64()
        .or_else(|| val.as_f64().filter(|f| f.is_finite()).map(|f| f as i64))
}

/// Returns `true` when a persisted `w_npc_arcs["actor_claims"]` entry has an explicit
/// `until_season >= abs_season` (missing `until_season` is expired, matching cleanup; `RC16-4A-P2-07`).
#[must_use]
pub(crate) fn is_persisted_claim_active(entry: &Value, abs_season: i64) -> bool {
    entry
        .get("until_season")
        .and_then(json_season_i64)
        .is_some_and(|u| u >= abs_season)
}

/// Returns `true` when `pid` is actively claimed in EITHER `ActorClaims` OR persisted
/// `db.world.w_npc_arcs["actor_claims"]` by a holder other than `allow_ref` (`IC-W15-M2-06`).
#[must_use]
pub fn is_actor_claimed_synced(
    db: &WorldDb,
    claims: &ActorClaims,
    pid: PersonId,
    allow_ref: Option<&str>,
    abs_season: i64,
) -> bool {
    if claims.is_claimed_at(pid, allow_ref, abs_season) {
        return true;
    }
    let Some(claims_obj) = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
    else {
        return false;
    };
    let mut buf = [0_u8; 16];
    let pid_s = crate::story_facts::fmt_pid_stack(pid, &mut buf);
    let Some(entry) = claims_obj.get(pid_s) else {
        return false;
    };
    if !is_persisted_claim_active(entry, abs_season) {
        return false;
    }
    let holder_ref = entry
        .get("ref_id")
        .or_else(|| entry.get("ref"))
        .or_else(|| entry.get("owner"))
        .and_then(Value::as_str)
        .unwrap_or("");
    allow_ref.is_none_or(|a| holder_ref != a)
}

/// Atomically claims `pid` in BOTH in-memory `ActorClaims` and persisted
/// `db.world.w_npc_arcs["actor_claims"]` using canonical `{"owner", "ref_id", "until_season"}`.
pub fn try_claim_actor_synced(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    pid: PersonId,
    owner: &str,
    ref_id: &str,
    until_season: i64,
    abs_season: i64,
) -> bool {
    let ref_trim = ref_id.trim();
    if ref_trim.is_empty()
        || !ACTOR_CLAIM_OWNERS.contains(&owner)
        || until_season < abs_season
        || !db.people.get(pid).is_some_and(|p| p.alive && !p.is_player)
    {
        return false;
    }
    if is_actor_claimed_synced(db, claims, pid, Some(ref_trim), abs_season) {
        return false;
    }
    if !claims.try_claim_at(pid, ref_trim, until_season, abs_season) {
        return false;
    }
    let arcs = db.world.w_npc_arcs.get_or_insert_with(OrdMap::new);
    if !matches!(arcs.get("actor_claims"), Some(Value::Object(_))) {
        arcs.insert(
            "actor_claims".to_owned(),
            Value::Object(serde_json::Map::new()),
        );
    }
    if let Some(Value::Object(map)) = arcs.get_mut("actor_claims") {
        map.insert(
            pid.to_string(),
            json!({
                "owner": owner,
                "ref_id": ref_trim,
                "until_season": until_season,
            }),
        );
    }
    true
}

/// Releases `pid`'s claim from BOTH `ActorClaims` and persisted `w_npc_arcs["actor_claims"]`
/// when owned by `allow_ref` (or unconditionally when `allow_ref` is `None`).
pub fn release_actor_claim_synced(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    pid: PersonId,
    allow_ref: Option<&str>,
) {
    claims.release(pid, allow_ref);
    let Some(claims_obj) = db
        .world
        .w_npc_arcs
        .as_mut()
        .and_then(|m| m.get_mut("actor_claims"))
        .and_then(Value::as_object_mut)
    else {
        return;
    };
    let pid_s = pid.to_string();
    let should_remove = match allow_ref {
        None => true,
        Some(want) => claims_obj.get(&pid_s).is_some_and(|e| {
            let cur = e
                .get("ref_id")
                .or_else(|| e.get("ref"))
                .or_else(|| e.get("owner"))
                .and_then(Value::as_str)
                .unwrap_or("");
            cur == want
        }),
    };
    if should_remove {
        claims_obj.remove(&pid_s);
    }
}

/// Pipeline hook `S8_claims_prepass`: cleans stale claims in `w_npc_arcs` and unconditionally
/// reconciles in-memory `ActorClaims` against persisted `w_npc_arcs.actor_claims`, active arcs,
/// and milestones (evicting dead, player, expired, and DB-released claims; `IC-W15-M2-06`).
pub fn tick_s8_claims_prepass(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    ctx: &TickCtx,
) -> S8ClaimsPrepassResult {
    let cleaned_db = cleanup_stale_actor_claims(db, ctx.abs_season);
    let cleaned_mem = claims.cleanup_stale(ctx.abs_season);
    let before_reconcile = claims.len();
    crate::agency::hydrate_claims_from_db(db, claims, ctx.abs_season);
    let evicted_mem = before_reconcile.saturating_sub(claims.len());
    S8ClaimsPrepassResult {
        cleaned_stale: cleaned_db + cleaned_mem + evicted_mem,
    }
}

/// Reads the persisted event queue from `db.event_store.meta["queue"]`.
#[must_use]
pub fn load_queue(db: &WorldDb) -> Vec<QueuedEvent> {
    let Some(val) = db
        .event_store
        .meta
        .get("queue")
        .and_then(|r| r.fields.get("items"))
    else {
        return Vec::new();
    };
    if val.as_array().is_some_and(Vec::is_empty) {
        return Vec::new();
    }
    serde_json::from_value(val.clone()).unwrap_or_default()
}

/// Persists `items` into `db.event_store.meta["queue"]`.
pub fn save_queue(db: &mut WorldDb, items: &[QueuedEvent]) {
    let mut fields = OrdMap::new();
    if let Ok(val) = serde_json::to_value(items) {
        fields.insert("items".to_owned(), val);
    }
    db.event_store.meta.insert(
        "queue".to_owned(),
        EventMetaRecord {
            id: "queue".to_owned(),
            fields,
        },
    );
}
