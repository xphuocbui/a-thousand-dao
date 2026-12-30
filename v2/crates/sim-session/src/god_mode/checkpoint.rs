//! Transactional Divine Checkpoint staging, multi-slot ring (1..=3), cooldown, rollback, and
//! monotonic state revision tracking.
//!
//! Enforces Mutation Bug #11 (`7923300e9`) and `RC14-5B-03`: every mutating divine operation or
//! story seed stages a deep pre-intervention snapshot (`WorldDb`, `MoneyLedger`, `SessionState`,
//! and host runtime state), restores verbatim on `Err` without overwriting the prior valid Divine
//! Checkpoint ring, and commits into up to 3 rotating 1-based slots on `Ok` honoring the 4-season
//! auto-capture cooldown (bypassed by manual saves and destructive decrees). On rollback or error
//! restore, [`reset_and_hydrate_ticker_rt`] calls `WorldTickerRuntime::hydrate_after_load`.

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};

use serde_json::Value;
use sim_api::{DivineCheckpointMetaDto, FightPlaybackView, Reply, U64Str, WireError};
use sim_core::{GodotPcg32, OrdMap};
use sim_state::{SessionState, WorldDb};

use crate::SimHost;
use crate::ticker::WorldTickerRuntime;

/// Maximum number of rotating server-side divine checkpoint slots (`observer_mode.json`).
pub const MAX_DIVINE_CHECKPOINT_SLOTS: usize = 3;
/// Minimum interval in seasons between automatic non-destructive divine checkpoints.
pub const DIVINE_CHECKPOINT_MIN_INTERVAL_SEASONS: i32 = 4;
/// Destructive decree reason slugs that bypass the auto-capture season cooldown.
const DESTRUCTIVE_DECREE_REASONS: &[&str] = &[
    "shatter_sect",
    "force_era_shift",
    "shatter_the_hegemon",
    "age_of_cataclysm",
    "spark_great_war",
    "spark_coalition",
    "heavenly_tribulation_storm",
];

/// Session baseline key storing the active in-memory divine checkpoint handle ID.
pub(super) const CHECKPOINT_TOKEN_KEY: &str = "__divine_checkpoint_id";
/// Session baseline key storing the last divine operation summary string.
pub(super) const LAST_OP_SUMMARY_KEY: &str = "__divine_last_op_summary";

/// Deep pre-intervention snapshot enabling exact Mutation Bug #11 rollback.
#[derive(Debug, Clone)]
pub struct DivineCheckpoint {
    slot: u8,
    token: u64,
    year: i32,
    season: u32,
    abs_season: i32,
    decree_label: String,
    reason: String,
    living_count: u32,
    seed: u64,
    rng_state: u64,
    rng_inc: u64,
    observer_mode: bool,
    storyteller_preset: String,
    storyteller_overrides: BTreeMap<String, String>,
    watched_targets: OrdMap<String, String>,
    pinned_replays: Vec<String>,
    active_diagram_preset: String,
    last_fight: Option<FightPlaybackView>,
    practice_fights: OrdMap<String, FightPlaybackView>,
    next_fight_seq: u32,
    session: SessionState,
    db: WorldDb,
    sim_hash: u64,
}

static NEXT_HOST_UID: AtomicU64 = AtomicU64::new(1);
static NEXT_CHECKPOINT_ID: AtomicU64 = AtomicU64::new(1);

/// Allocates a process-unique session/host ID so Divine Checkpoints never hijack across saves.
pub(crate) fn alloc_host_uid() -> u64 {
    NEXT_HOST_UID.fetch_add(1, Ordering::Relaxed)
}

fn checkpoint_store() -> &'static Mutex<BTreeMap<u64, Vec<DivineCheckpoint>>> {
    static STORE: OnceLock<Mutex<BTreeMap<u64, Vec<DivineCheckpoint>>>> = OnceLock::new();
    STORE.get_or_init(|| Mutex::new(BTreeMap::new()))
}

fn host_abs_season(host: &SimHost) -> i32 {
    host.year
        .saturating_mul(4)
        .saturating_add(i32::try_from(host.season).unwrap_or(0))
}

fn to_meta_dto(cp: &DivineCheckpoint) -> DivineCheckpointMetaDto {
    DivineCheckpointMetaDto {
        slot: cp.slot,
        checkpoint_id: cp.token.to_string(),
        year: cp.year,
        season: cp.season,
        abs_season: cp.abs_season,
        decree_label: cp.decree_label.clone(),
        reason: cp.reason.clone(),
        living_count: cp.living_count,
        state_hash: U64Str::from_u64(cp.sim_hash),
    }
}

/// Strips any persisted Divine Checkpoint metadata when loading a save (`S12-P0-01`, `RC5B-P0-01`).
pub(crate) fn strip_checkpoint_token(session: &mut SessionState) {
    let _ = take_divine_checkpoint_keys(session);
}

/// Temporarily removes `__divine_*` keys before `TTD2` serialization (`A#9`).
pub(crate) fn take_divine_checkpoint_keys(
    session: &mut SessionState,
) -> (Option<Value>, Option<Value>) {
    (
        session
            .heir_baselines
            .shift_remove(&CHECKPOINT_TOKEN_KEY.to_owned()),
        session
            .heir_baselines
            .shift_remove(&LAST_OP_SUMMARY_KEY.to_owned()),
    )
}

/// Restores previously stripped `__divine_*` keys after `TTD2` serialization (`A#9`).
pub(crate) fn restore_divine_checkpoint_keys(
    session: &mut SessionState,
    keys: (Option<Value>, Option<Value>),
) {
    if let Some(tok) = keys.0 {
        session
            .heir_baselines
            .insert(CHECKPOINT_TOKEN_KEY.to_owned(), tok);
    }
    if let Some(sum) = keys.1 {
        session
            .heir_baselines
            .insert(LAST_OP_SUMMARY_KEY.to_owned(), sum);
    }
}

pub(super) fn read_checkpoint_token(session: &SessionState) -> Option<u64> {
    session
        .heir_baselines
        .get(&CHECKPOINT_TOKEN_KEY.to_owned())
        .and_then(Value::as_u64)
}

fn sync_checkpoint_token(session: &mut SessionState, latest_token: Option<u64>) {
    match latest_token {
        Some(tok) => {
            session
                .heir_baselines
                .insert(CHECKPOINT_TOKEN_KEY.to_owned(), Value::from(tok));
        }
        None => {
            session
                .heir_baselines
                .shift_remove(&CHECKPOINT_TOKEN_KEY.to_owned());
        }
    }
}

/// Returns `true` when `(host_uid, token)` references a live in-memory divine checkpoint.
#[must_use]
pub fn has_divine_checkpoint(host_uid: u64, session: &SessionState) -> bool {
    let Some(token) = read_checkpoint_token(session) else {
        return false;
    };
    checkpoint_store()
        .lock()
        .map(|g| {
            g.get(&host_uid)
                .is_some_and(|ring| ring.iter().any(|cp| cp.token == token))
        })
        .unwrap_or(false)
}

/// Lists stored divine checkpoint metadata for `(host_uid, session)` sorted newest-first (cap 3).
#[must_use]
pub(crate) fn list_divine_checkpoints_for(
    host_uid: u64,
    session: &SessionState,
) -> Vec<DivineCheckpointMetaDto> {
    if read_checkpoint_token(session).is_none() {
        return Vec::new();
    }
    let Ok(store) = checkpoint_store().lock() else {
        return Vec::new();
    };
    store.get(&host_uid).map_or_else(Vec::new, |ring| {
        ring.iter()
            .rev()
            .take(MAX_DIVINE_CHECKPOINT_SLOTS)
            .map(to_meta_dto)
            .collect()
    })
}

/// Lists all stored divine checkpoints for `host` sorted newest-first, capped at 3 slots.
#[must_use]
pub fn list_divine_checkpoints(host: &SimHost) -> Vec<DivineCheckpointMetaDto> {
    list_divine_checkpoints_for(host.host_uid, &host.session)
}

/// Remaining seasons (`0..=4`) before the next non-destructive auto-checkpoint for `host_uid`.
#[must_use]
pub(crate) fn checkpoint_cooldown_remaining_for(
    host_uid: u64,
    session: &SessionState,
    cur_abs_season: i32,
) -> u32 {
    if read_checkpoint_token(session).is_none() {
        return 0;
    }
    let Ok(store) = checkpoint_store().lock() else {
        return 0;
    };
    let Some(latest) = store.get(&host_uid).and_then(|ring| ring.last()) else {
        return 0;
    };
    let elapsed = cur_abs_season.saturating_sub(latest.abs_season).max(0);
    (DIVINE_CHECKPOINT_MIN_INTERVAL_SEASONS - elapsed).max(0) as u32
}

/// Remaining seasons (`0..=4`) before the next non-destructive auto-checkpoint on `host`.
#[must_use]
pub fn checkpoint_cooldown_remaining(host: &SimHost) -> u32 {
    checkpoint_cooldown_remaining_for(host.host_uid, &host.session, host_abs_season(host))
}

/// Evicts all in-memory divine checkpoints belonging to `host_uid` (call on NewGame/load/drop).
pub(crate) fn clear_checkpoints_for_host(host_uid: u64) {
    if let Ok(mut store) = checkpoint_store().lock() {
        store.remove(&host_uid);
    }
}

/// Returns the last committed divine op summary recorded on `session`, if any.
#[must_use]
pub fn last_op_summary(session: &SessionState) -> Option<String> {
    session
        .heir_baselines
        .get(&LAST_OP_SUMMARY_KEY.to_owned())
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

/// Captures a staged pre-intervention [`DivineCheckpoint`] WITHOUT mutating `checkpoint_store()`,
/// `host.session.heir_baselines`, or `host.cached_sim_hash` (`RC14-5B-03`).
pub(super) fn stage_divine_checkpoint(
    host: &mut SimHost,
    decree_label: &str,
    reason: &str,
) -> DivineCheckpoint {
    let mut clean_session = host.session.clone();
    strip_checkpoint_token(&mut clean_session);
    let prev_hash = host.sim_hash();
    let saved_session = std::mem::replace(&mut host.session, clean_session.clone());
    host.recompute_sim_hash();
    let clean_sim_hash = host.sim_hash();
    host.session = saved_session;
    host.restore_sim_hash(prev_hash);

    DivineCheckpoint {
        slot: 0,
        token: 0,
        year: host.year,
        season: host.season,
        abs_season: host_abs_season(host),
        decree_label: decree_label.to_owned(),
        reason: reason.to_owned(),
        living_count: u32::try_from(host.db.living().len()).unwrap_or(u32::MAX),
        seed: host.seed,
        rng_state: host.rng.state(),
        rng_inc: host.rng.inc(),
        observer_mode: host.observer_mode,
        storyteller_preset: host.storyteller_preset.clone(),
        storyteller_overrides: host.storyteller_overrides.clone(),
        watched_targets: host.watched_targets.clone(),
        pinned_replays: host.pinned_replays.clone(),
        active_diagram_preset: host.active_diagram_preset.clone(),
        last_fight: host.last_fight.clone(),
        practice_fights: host.practice_fights.clone(),
        next_fight_seq: host.next_fight_seq,
        session: clean_session,
        db: host.db.clone(),
        sim_hash: clean_sim_hash,
    }
}

/// Commits a staged checkpoint into the next rotating 1..=3 slot when empty, `force == true`,
/// destructive decree, or `>= 4` seasons elapsed since the newest slot. Returns assigned slot.
pub(super) fn commit_divine_checkpoint(
    host: &mut SimHost,
    mut snap: DivineCheckpoint,
    force: bool,
) -> Option<u8> {
    let is_destructive = DESTRUCTIVE_DECREE_REASONS.contains(&snap.reason.as_str());
    let assigned = if let Ok(mut store) = checkpoint_store().lock() {
        let ring = store.entry(host.host_uid).or_default();
        let should_commit = ring.is_empty()
            || force
            || is_destructive
            || ring.last().is_some_and(|latest| {
                snap.abs_season.saturating_sub(latest.abs_season)
                    >= DIVINE_CHECKPOINT_MIN_INTERVAL_SEASONS
            });
        if !should_commit {
            return None;
        }
        let next_slot = ring.last().map_or(1_u8, |latest| {
            (latest.slot % (MAX_DIVINE_CHECKPOINT_SLOTS as u8)) + 1
        });
        let token = NEXT_CHECKPOINT_ID.fetch_add(1, Ordering::Relaxed);
        snap.slot = next_slot;
        snap.token = token;
        ring.retain(|cp| cp.slot != next_slot);
        ring.push(snap);
        while ring.len() > MAX_DIVINE_CHECKPOINT_SLOTS {
            ring.remove(0);
        }
        Some((next_slot, token))
    } else {
        None
    };
    if let Some((slot, token)) = assigned {
        sync_checkpoint_token(&mut host.session, Some(token));
        Some(slot)
    } else {
        None
    }
}

/// Restores `host` verbatim from a staged checkpoint on `Err`, preserving any prior valid
/// Divine Checkpoint token and hydrating runtime caches (`RC14-5B-03`, `RC14-5B-16`).
pub(super) fn restore_staged_checkpoint(
    host: &mut SimHost,
    mut snap: DivineCheckpoint,
    prev_token: Option<u64>,
    prev_summary: Option<Value>,
    prev_hash: u64,
) {
    snap.db.rebuild_indices();
    host.year = snap.year;
    host.season = snap.season;
    host.seed = snap.seed;
    host.rng = GodotPcg32::from_raw(snap.rng_state, snap.rng_inc);
    host.observer_mode = snap.observer_mode;
    host.storyteller_preset = snap.storyteller_preset;
    host.storyteller_overrides = snap.storyteller_overrides;
    host.watched_targets = snap.watched_targets;
    host.pinned_replays = snap.pinned_replays;
    host.active_diagram_preset = snap.active_diagram_preset;
    host.last_fight = snap.last_fight;
    host.practice_fights = snap.practice_fights;
    host.next_fight_seq = snap.next_fight_seq;
    host.session = snap.session;
    sync_checkpoint_token(&mut host.session, prev_token);
    if let Some(sum) = prev_summary {
        host.session
            .heir_baselines
            .insert(LAST_OP_SUMMARY_KEY.to_owned(), sum);
    }
    host.db = snap.db;
    host.restore_sim_hash(prev_hash);
    reset_and_hydrate_ticker_rt(host);
}

pub(super) fn reset_and_hydrate_ticker_rt(host: &mut SimHost) {
    let ee = host.ticker_rt.event_engine.take().map(|e| {
        // RC15-5B-36: keep the host's prior `EventEngineConfig` across rollback/reset.
        sim_story::events::EventEngine::new(e.templates, e.config)
    });
    host.beasts_cache.invalidate();
    host.ticker_rt = WorldTickerRuntime::default();
    host.ticker_rt.event_engine = ee;
    host.ticker_rt
        .share_host_cache(std::sync::Arc::clone(&host.graph_cache));
    host.ticker_rt
        .hydrate_after_load(&host.db, &host.session, host.game_data.as_deref());
}

/// Returns the current monotonic divine `state_revision` for `host` (`RC14-5B-25`).
#[must_use]
pub fn current_state_revision(host: &SimHost) -> i64 {
    crate::ticker::helpers_state::read_state_revision(&host.db)
}

pub(super) fn bump_state_revision(host: &mut SimHost) {
    crate::ticker::helpers_state::bump_state_revision(&mut host.db);
}

/// Captures a deep pre-intervention [`DivineCheckpoint`] into the next rotating slot (`force = true`).
pub fn capture_divine_checkpoint(host: &mut SimHost, decree_label: &str) {
    let snap = stage_divine_checkpoint(host, decree_label, "manual");
    let _ = commit_divine_checkpoint(host, snap, true);
}

fn check_sandbox_gate(host: &SimHost) -> Option<Reply> {
    if crate::god_mode::is_sandbox_authorized(&host.session, &host.db) {
        None
    } else {
        Some(Reply::Error {
            error: WireError {
                code: "needs_sandbox_consent".to_owned(),
                message: "Enable Sandbox mode before using divine checkpoints.".to_owned(),
            },
        })
    }
}

/// Manually saves a divine checkpoint into the next rotating 1..=3 slot without touching RNG or `sim_hash`.
pub fn handle_save_divine_checkpoint(host: &mut SimHost, label: Option<String>) -> Reply {
    if let Some(denied) = check_sandbox_gate(host) {
        return denied;
    }
    let clean_label = label
        .as_deref()
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .unwrap_or("Manual Checkpoint")
        .to_owned();
    let snap = stage_divine_checkpoint(host, &clean_label, "manual");
    match commit_divine_checkpoint(host, snap, true) {
        Some(slot) => Reply::ActionAck {
            action: "save_divine_checkpoint".to_owned(),
            message: format!("Saved divine checkpoint slot {slot}: '{clean_label}'"),
            state_hash: U64Str::from_u64(host.sim_hash()),
            audio_cues: Vec::new(),
            craft_outcome: None,
        },
        None => Reply::Error {
            error: WireError {
                code: "checkpoint_lock_error".to_owned(),
                message: "Checkpoint store lock poisoned.".to_owned(),
            },
        },
    }
}

/// Restores the newest divine checkpoint snapshot, rebuilds indices, clears every cached
/// index/rating/replay/pending slot, and verifies `WorldDb::audit()` + Formula H.
pub fn handle_rollback_divine_checkpoint(host: &mut SimHost) -> Reply {
    if let Some(denied) = check_sandbox_gate(host) {
        return denied;
    }
    match restore_checkpoint_by_slot(host, None) {
        Ok((_, label, restored_hash)) => Reply::ActionAck {
            action: "rollback_divine_checkpoint".to_owned(),
            message: format!("Rolled back divine checkpoint '{label}'"),
            state_hash: U64Str::from_u64(restored_hash),
            audio_cues: Vec::new(),
            craft_outcome: None,
        },
        Err((code, msg)) => Reply::Error {
            error: WireError {
                code: code.to_owned(),
                message: msg,
            },
        },
    }
}

/// Restores a specific divine checkpoint `slot` (`1..=3`) using full audit, Formula H, and hash verification.
pub fn handle_rollback_divine_checkpoint_slot(host: &mut SimHost, slot: u8) -> Reply {
    if let Some(denied) = check_sandbox_gate(host) {
        return denied;
    }
    match restore_checkpoint_by_slot(host, Some(slot)) {
        Ok((restored_slot, label, restored_hash)) => Reply::ActionAck {
            action: "rollback_divine_checkpoint_slot".to_owned(),
            message: format!("Rolled back divine checkpoint slot {restored_slot} ('{label}')"),
            state_hash: U64Str::from_u64(restored_hash),
            audio_cues: Vec::new(),
            craft_outcome: None,
        },
        Err((code, msg)) => Reply::Error {
            error: WireError {
                code: code.to_owned(),
                message: msg,
            },
        },
    }
}

/// Deletes a specific divine checkpoint `slot` (`1..=3`) and updates the latest active slot pointer.
pub fn handle_delete_divine_checkpoint_slot(host: &mut SimHost, slot: u8) -> Reply {
    if let Some(denied) = check_sandbox_gate(host) {
        return denied;
    }
    if !(1..=MAX_DIVINE_CHECKPOINT_SLOTS as u8).contains(&slot) {
        return Reply::Error {
            error: WireError {
                code: "invalid_checkpoint_slot".to_owned(),
                message: format!(
                    "Checkpoint slot {slot} must be in 1..={MAX_DIVINE_CHECKPOINT_SLOTS}."
                ),
            },
        };
    }
    let removed = if let Ok(mut store) = checkpoint_store().lock() {
        let Some(ring) = store.get_mut(&host.host_uid) else {
            return Reply::Error {
                error: WireError {
                    code: "no_checkpoint".to_owned(),
                    message: format!("No divine checkpoint stored in slot {slot}."),
                },
            };
        };
        let Some(pos) = ring.iter().rposition(|cp| cp.slot == slot) else {
            return Reply::Error {
                error: WireError {
                    code: "no_checkpoint".to_owned(),
                    message: format!("No divine checkpoint stored in slot {slot}."),
                },
            };
        };
        let label = ring.remove(pos).decree_label;
        let next_token = ring.last().map(|cp| cp.token);
        if ring.is_empty() {
            store.remove(&host.host_uid);
        }
        Ok((label, next_token))
    } else {
        Err("Checkpoint store lock poisoned.")
    };
    match removed {
        Ok((label, next_token)) => {
            sync_checkpoint_token(&mut host.session, next_token);
            Reply::ActionAck {
                action: "delete_divine_checkpoint_slot".to_owned(),
                message: format!("Deleted divine checkpoint slot {slot} ('{label}')"),
                state_hash: U64Str::from_u64(host.sim_hash()),
                audio_cues: Vec::new(),
                craft_outcome: None,
            }
        }
        Err(msg) => Reply::Error {
            error: WireError {
                code: "checkpoint_lock_error".to_owned(),
                message: msg.to_owned(),
            },
        },
    }
}

/// Shared rollback helper returning `(slot, decree_label, restored_sim_hash)`.
/// Validates integrity (`WorldDb::audit()`, Formula H, and exact `sim_hash`) BEFORE evicting the slot.
fn restore_checkpoint_by_slot(
    host: &mut SimHost,
    requested_slot: Option<u8>,
) -> Result<(u8, String, u64), (&'static str, String)> {
    if let Some(s) = requested_slot
        && !(1..=MAX_DIVINE_CHECKPOINT_SLOTS as u8).contains(&s)
    {
        return Err((
            "invalid_checkpoint_slot",
            format!("Checkpoint slot {s} must be in 1..={MAX_DIVINE_CHECKPOINT_SLOTS}."),
        ));
    }
    if read_checkpoint_token(&host.session).is_none() {
        return Err(("no_checkpoint", "No divine checkpoint stored.".to_owned()));
    }
    let snap = {
        let store = checkpoint_store().lock().map_err(|_| {
            (
                "checkpoint_lock_error",
                "Checkpoint store lock poisoned.".to_owned(),
            )
        })?;
        let ring = store.get(&host.host_uid);
        match (ring, requested_slot) {
            (Some(r), Some(s)) => r.iter().rfind(|cp| cp.slot == s).cloned(),
            (Some(r), None) => r.last().cloned(),
            (None, _) => None,
        }
    };
    let Some(snap) = snap else {
        if requested_slot.is_none() {
            sync_checkpoint_token(&mut host.session, None);
        }
        let msg = match requested_slot {
            Some(s) => format!("No divine checkpoint stored in slot {s}."),
            None => "No divine checkpoint stored.".to_owned(),
        };
        return Err(("no_checkpoint", msg));
    };

    let mut restored_db = snap.db.clone();
    restored_db.rebuild_indices();
    if let Err(e) = restored_db.audit() {
        return Err((
            "checkpoint_audit_failed",
            format!("WorldDb audit failed after rollback: {e}"),
        ));
    }
    let gap = restored_db.ledger_gap();
    if gap.abs() >= 1e-5 {
        return Err((
            "checkpoint_ledger_gap",
            format!("MoneyLedger gap out of bounds after rollback: {gap:.12e}"),
        ));
    }

    // Atomic candidate swap: verify post-restore hash BEFORE committing mutations (`RC5B-P0-01`).
    // Snapshot clean cache pre-swap so a failed rollback on a dirty host never caches `H(restored_db)` (`RC-W4R6-02`).
    let prev_clean_hash = host.snapshot_clean_sim_hash();
    let was_cheated = host.session.cheated;
    let was_sandbox_latched = crate::god_mode::is_sandbox_authorized(&host.session, &host.db);
    let prev_rev = crate::ticker::helpers_state::read_state_revision(&host.db);
    let restored_rev = crate::ticker::helpers_state::read_state_revision(&restored_db);
    let prev_year = std::mem::replace(&mut host.year, snap.year);
    let prev_season = std::mem::replace(&mut host.season, snap.season);
    let prev_seed = std::mem::replace(&mut host.seed, snap.seed);
    let prev_rng = std::mem::replace(
        &mut host.rng,
        GodotPcg32::from_raw(snap.rng_state, snap.rng_inc),
    );
    let prev_observer = std::mem::replace(&mut host.observer_mode, snap.observer_mode);
    let prev_preset = std::mem::replace(&mut host.storyteller_preset, snap.storyteller_preset);
    let prev_overrides =
        std::mem::replace(&mut host.storyteller_overrides, snap.storyteller_overrides);
    let prev_watched = std::mem::replace(&mut host.watched_targets, snap.watched_targets);
    let prev_pinned = std::mem::replace(&mut host.pinned_replays, snap.pinned_replays);
    let prev_diag = std::mem::replace(&mut host.active_diagram_preset, snap.active_diagram_preset);
    let prev_last_fight = std::mem::replace(&mut host.last_fight, snap.last_fight);
    let prev_practice = std::mem::replace(&mut host.practice_fights, snap.practice_fights);
    let prev_fight_seq = std::mem::replace(&mut host.next_fight_seq, snap.next_fight_seq);
    let prev_session = std::mem::replace(&mut host.session, snap.session);
    let prev_db = std::mem::replace(&mut host.db, restored_db);
    host.recompute_sim_hash();

    if host.sim_hash() != snap.sim_hash {
        let got_hash = host.sim_hash();
        host.year = prev_year;
        host.season = prev_season;
        host.seed = prev_seed;
        host.rng = prev_rng;
        host.observer_mode = prev_observer;
        host.storyteller_preset = prev_preset;
        host.storyteller_overrides = prev_overrides;
        host.watched_targets = prev_watched;
        host.pinned_replays = prev_pinned;
        host.active_diagram_preset = prev_diag;
        host.last_fight = prev_last_fight;
        host.practice_fights = prev_practice;
        host.next_fight_seq = prev_fight_seq;
        host.session = prev_session;
        host.db = prev_db;
        host.beasts_cache.invalidate();
        match prev_clean_hash {
            Some(h) => host.restore_sim_hash(h),
            None => host.recompute_sim_hash(),
        }
        return Err((
            "checkpoint_hash_mismatch",
            format!("Restored sim_hash {got_hash} != captured {}", snap.sim_hash),
        ));
    }

    // Never un-taint `cheated` or `sandbox_latched` on rollback (`A#3`).
    if (was_cheated || was_sandbox_latched)
        && (!host.session.cheated
            || host.session.playthrough_mode != "sandbox"
            || !crate::lifecycle::is_sandbox_latched(&host.db))
    {
        host.session.cheated = true;
        host.session.playthrough_mode = "sandbox".to_owned();
        crate::lifecycle::sync_observer_session_mode(
            &mut host.db,
            &host.session,
            host.observer_mode,
        );
    }
    // RC15-5B-12: `state_revision` is monotonic across rollback (`max(prev, restored) + 1`).
    crate::ticker::helpers_state::write_state_revision(
        &mut host.db,
        prev_rev.max(restored_rev).saturating_add(1),
    );
    host.recompute_sim_hash();
    reset_and_hydrate_ticker_rt(host);
    // A#10: purge cached combat benchmark entries so post-rollback queries recompute cleanly.
    crate::views::combat_benchmark::clear_benchmark_cache_for_host(host.host_uid);
    let next_latest_token = if let Ok(mut store) = checkpoint_store().lock() {
        if let Some(ring) = store.get_mut(&host.host_uid) {
            // A#1: remove `snap` and any future slots captured after `snap` in ring or timeline order.
            if let Some(pos) = ring.iter().rposition(|cp| cp.token == snap.token) {
                ring.truncate(pos);
            }
            ring.retain(|cp| cp.token != snap.token && cp.abs_season <= snap.abs_season);
            let next_tok = ring.last().map(|cp| cp.token);
            if ring.is_empty() {
                store.remove(&host.host_uid);
            }
            next_tok
        } else {
            None
        }
    } else {
        None
    };
    sync_checkpoint_token(&mut host.session, next_latest_token);
    Ok((snap.slot, snap.decree_label, host.sim_hash()))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn multi_slot_rotation_cooldown_manual_save_rollback_and_delete() {
        let mut host = SimHost::new(42);
        host.year = 1200;
        host.season = 0;
        host.session.year = 1200;
        host.session.season = 0;
        // A#3: unauthorized host is refused by all 4 divine checkpoint handlers.
        for rep in [
            handle_save_divine_checkpoint(&mut host, None),
            handle_rollback_divine_checkpoint(&mut host),
            handle_rollback_divine_checkpoint_slot(&mut host, 1),
            handle_delete_divine_checkpoint_slot(&mut host, 1),
        ] {
            assert!(matches!(rep, Reply::Error { error } if error.code == "needs_sandbox_consent"));
        }
        host.session.playthrough_mode = "sandbox".to_owned();
        host.recompute_sim_hash();

        // 1. First auto-commit -> slot 1; cooldown = 4. Non-destructive within 4 seasons skipped.
        let s1 = stage_divine_checkpoint(&mut host, "grant_stones", "grant_stones");
        assert_eq!(commit_divine_checkpoint(&mut host, s1, false), Some(1));
        assert_eq!(checkpoint_cooldown_remaining(&host), 4);
        host.season = 2;
        host.session.season = 2;
        assert_eq!(checkpoint_cooldown_remaining(&host), 2);
        let skip = stage_divine_checkpoint(&mut host, "grant_stones", "grant_stones");
        assert_eq!(commit_divine_checkpoint(&mut host, skip, false), None);

        // 2. Destructive decree bypasses cooldown -> slot 2; manual save -> slot 3 (sim_hash unchanged).
        let dest = stage_divine_checkpoint(&mut host, "shatter_sect", "shatter_sect");
        assert_eq!(commit_divine_checkpoint(&mut host, dest, false), Some(2));
        let before_save = host.sim_hash();
        let save_rep = handle_save_divine_checkpoint(&mut host, Some("Before War".to_owned()));
        assert!(
            matches!(save_rep, Reply::ActionAck { ref action, .. } if action == "save_divine_checkpoint")
        );
        assert_eq!(host.sim_hash(), before_save);
        assert_eq!(
            list_divine_checkpoints(&host)
                .iter()
                .map(|c| c.slot)
                .collect::<Vec<_>>(),
            vec![3, 2, 1]
        );

        // 3. After 4+ seasons, wrap -> slot 1 (evicting oldest slot 1). Delete slot 3 -> [slot 1 (Y1202), slot 2 (Y1200)].
        host.year = 1202;
        host.season = 0;
        host.session.year = 1202;
        host.session.season = 0;
        assert_eq!(checkpoint_cooldown_remaining(&host), 0);
        let wrap = stage_divine_checkpoint(&mut host, "shift_land_qi", "shift_land_qi");
        assert_eq!(commit_divine_checkpoint(&mut host, wrap, false), Some(1));
        assert!(matches!(
            handle_delete_divine_checkpoint_slot(&mut host, 3),
            Reply::ActionAck { .. }
        ));
        assert!(
            matches!(handle_delete_divine_checkpoint_slot(&mut host, 3), Reply::Error { error } if error.code == "no_checkpoint")
        );

        // 4. A#1 & A#3: Rolling back older slot 2 (Y1200 S2) evicts future slot 1 (Y1202 S0) and preserves sandbox latch.
        host.session.cheated = true;
        let rev_before = current_state_revision(&host);
        assert!(matches!(
            handle_rollback_divine_checkpoint_slot(&mut host, 2),
            Reply::ActionAck { .. }
        ));
        assert!(host.session.cheated && host.session.playthrough_mode == "sandbox");
        assert!(crate::ticker::helpers_state::is_sandbox_latched(&host.db));
        assert!(current_state_revision(&host) > rev_before);
        assert!(list_divine_checkpoints(&host).is_empty());
        assert_eq!(checkpoint_cooldown_remaining(&host), 0);

        // 5. A#1 middle-slot rollback keeps older slot 1 while evicting newer slot 3; A#4 all 7 destructive reasons bypass cooldown.
        for &(yr, sn, rsn) in &[
            (1200, 0, "manual"),
            (1201, 0, "manual"),
            (1202, 0, "manual"),
        ] {
            host.year = yr;
            host.season = sn;
            host.session.year = i64::from(yr);
            host.session.season = i64::from(sn);
            let st = stage_divine_checkpoint(&mut host, rsn, rsn);
            assert!(commit_divine_checkpoint(&mut host, st, true).is_some());
        }
        assert!(matches!(
            handle_rollback_divine_checkpoint_slot(&mut host, 2),
            Reply::ActionAck { .. }
        ));
        assert_eq!(
            list_divine_checkpoints(&host)
                .iter()
                .map(|c| c.slot)
                .collect::<Vec<_>>(),
            vec![1]
        );
        assert_eq!(checkpoint_cooldown_remaining(&host), 0);
        for reason in DESTRUCTIVE_DECREE_REASONS {
            let st = stage_divine_checkpoint(&mut host, reason, reason);
            assert!(
                commit_divine_checkpoint(&mut host, st, false).is_some(),
                "reason {reason} must bypass cooldown"
            );
        }
        assert_eq!(DESTRUCTIVE_DECREE_REASONS.len(), 7);
        // A#9: take/restore strips __divine_* keys without losing live checkpoints.
        let taken = take_divine_checkpoint_keys(&mut host.session);
        assert!(!has_divine_checkpoint(host.host_uid, &host.session));
        restore_divine_checkpoint_keys(&mut host.session, taken);
        assert!(has_divine_checkpoint(host.host_uid, &host.session));
    }

    #[test]
    fn t147_rc_w4r6_02_dirty_host_failed_rollback_does_not_poison_sim_hash() {
        let mut host = SimHost::new(147_002);
        host.session.playthrough_mode = "sandbox".to_owned();
        host.session.cheated = true;
        host.year = 1200;
        host.season = 1;
        host.session.year = 1200;
        host.session.season = 1;
        host.recompute_sim_hash();
        let h0 = host.sim_hash();

        let staged = stage_divine_checkpoint(&mut host, "manual", "s1");
        let slot = commit_divine_checkpoint(&mut host, staged, true).expect("checkpoint commit");
        assert_eq!(slot, 1);

        // Tamper stored checkpoint hash so `restore_checkpoint_by_slot` takes the mismatch path.
        if let Ok(mut guard) = checkpoint_store().lock()
            && let Some(snaps) = guard.get_mut(&host.host_uid)
            && let Some(snap) = snaps.iter_mut().find(|s| s.slot == 1)
        {
            snap.sim_hash ^= 1;
        }

        // Mutate live host and leave it DIRTY (do NOT call `host.sim_hash()`).
        host.year = 1205;
        host.session.year = 1205;
        host.recompute_sim_hash();
        assert!(host.sim_hash_dirty());

        let res = restore_checkpoint_by_slot(&mut host, Some(1));
        assert!(
            matches!(res, Err(("checkpoint_hash_mismatch", _))),
            "expected checkpoint_hash_mismatch, got {res:?}"
        );
        let uncached = host.compute_sim_hash_uncached();
        assert_eq!(
            host.sim_hash(),
            uncached,
            "failed rollback on a dirty host must not poison cached_sim_hash with H(restored_db)"
        );
        assert_ne!(host.sim_hash(), h0);
    }
}
