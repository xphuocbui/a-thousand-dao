//! Transactional Divine Checkpoint staging, rollback, and monotonic state revision tracking.
//!
//! Enforces Mutation Bug #11 (`7923300e9`) and `RC14-5B-03`: every mutating divine operation or
//! story seed stages a deep pre-intervention snapshot (`WorldDb`, `MoneyLedger`, `SessionState`,
//! and host runtime state), restores verbatim on `Err` without overwriting the prior valid Divine
//! Checkpoint, and commits only on `Ok`. On rollback or error restore, [`reset_and_hydrate_ticker_rt`]
//! calls `WorldTickerRuntime::hydrate_after_load` (`RC14-5B-16`, `IC-W14-M1-03`).

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};

use serde_json::Value;
use sim_api::{FightPlaybackView, Reply, U64Str, WireError};
use sim_core::{GodotPcg32, OrdMap};
use sim_state::{SessionState, WorldDb};

use crate::SimHost;
use crate::ticker::WorldTickerRuntime;

/// Session baseline key storing the active in-memory divine checkpoint handle ID.
pub(super) const CHECKPOINT_TOKEN_KEY: &str = "__divine_checkpoint_id";
/// Session baseline key storing the last divine operation summary string.
pub(super) const LAST_OP_SUMMARY_KEY: &str = "__divine_last_op_summary";

/// Deep pre-intervention snapshot enabling exact Mutation Bug #11 rollback.
#[derive(Debug, Clone)]
pub struct DivineCheckpoint {
    year: i32,
    season: u32,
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
    decree_label: String,
}

static NEXT_HOST_UID: AtomicU64 = AtomicU64::new(1);
static NEXT_CHECKPOINT_ID: AtomicU64 = AtomicU64::new(1);

/// Allocates a process-unique session/host ID so Divine Checkpoints never hijack across saves.
pub(crate) fn alloc_host_uid() -> u64 {
    NEXT_HOST_UID.fetch_add(1, Ordering::Relaxed)
}

fn checkpoint_store() -> &'static Mutex<BTreeMap<(u64, u64), DivineCheckpoint>> {
    static STORE: OnceLock<Mutex<BTreeMap<(u64, u64), DivineCheckpoint>>> = OnceLock::new();
    STORE.get_or_init(|| Mutex::new(BTreeMap::new()))
}

/// Strips any persisted Divine Checkpoint metadata when loading a save (`S12-P0-01`, `RC5B-P0-01`).
pub(crate) fn strip_checkpoint_token(session: &mut SessionState) {
    session
        .heir_baselines
        .shift_remove(&CHECKPOINT_TOKEN_KEY.to_owned());
    session
        .heir_baselines
        .shift_remove(&LAST_OP_SUMMARY_KEY.to_owned());
}

pub(super) fn read_checkpoint_token(session: &SessionState) -> Option<u64> {
    session
        .heir_baselines
        .get(&CHECKPOINT_TOKEN_KEY.to_owned())
        .and_then(Value::as_u64)
}

/// Returns `true` when `(host_uid, token)` references a live in-memory divine checkpoint.
#[must_use]
pub fn has_divine_checkpoint(host_uid: u64, session: &SessionState) -> bool {
    let Some(token) = read_checkpoint_token(session) else {
        return false;
    };
    checkpoint_store()
        .lock()
        .map(|g| g.contains_key(&(host_uid, token)))
        .unwrap_or(false)
}

/// Returns `(year, decree_label)` for the active in-memory divine checkpoint (`IC-W16-M3-INT-03`).
#[must_use]
pub(crate) fn checkpoint_meta(host_uid: u64, session: &SessionState) -> Option<(i32, String)> {
    let token = read_checkpoint_token(session)?;
    checkpoint_store()
        .lock()
        .ok()?
        .get(&(host_uid, token))
        .map(|snap| (snap.year, snap.decree_label.clone()))
}

/// Evicts all in-memory divine checkpoints belonging to `host_uid` (call on NewGame/load/drop).
pub(crate) fn clear_checkpoints_for_host(host_uid: u64) {
    if let Ok(mut store) = checkpoint_store().lock() {
        store.retain(|&(h, _), _| h != host_uid);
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
pub(super) fn stage_divine_checkpoint(host: &mut SimHost, decree_label: &str) -> DivineCheckpoint {
    let mut clean_session = host.session.clone();
    strip_checkpoint_token(&mut clean_session);
    let prev_hash = host.cached_sim_hash;
    let saved_session = std::mem::replace(&mut host.session, clean_session.clone());
    host.recompute_sim_hash();
    let clean_sim_hash = host.sim_hash();
    host.session = saved_session;
    host.cached_sim_hash = prev_hash;

    DivineCheckpoint {
        year: host.year,
        season: host.season,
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
        decree_label: decree_label.to_owned(),
    }
}

/// Commits a staged checkpoint ONLY after an intervention succeeds, replacing any prior token.
pub(super) fn commit_divine_checkpoint(host: &mut SimHost, snap: DivineCheckpoint) {
    let prev_token = read_checkpoint_token(&host.session);
    let token = NEXT_CHECKPOINT_ID.fetch_add(1, Ordering::Relaxed);
    if let Ok(mut store) = checkpoint_store().lock() {
        if let Some(old) = prev_token {
            store.remove(&(host.host_uid, old));
        }
        store.insert((host.host_uid, token), snap);
    }
    host.session
        .heir_baselines
        .insert(CHECKPOINT_TOKEN_KEY.to_owned(), Value::from(token));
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
    if let Some(tok) = prev_token {
        host.session
            .heir_baselines
            .insert(CHECKPOINT_TOKEN_KEY.to_owned(), Value::from(tok));
    }
    if let Some(sum) = prev_summary {
        host.session
            .heir_baselines
            .insert(LAST_OP_SUMMARY_KEY.to_owned(), sum);
    }
    host.db = snap.db;
    host.cached_sim_hash = prev_hash;
    reset_and_hydrate_ticker_rt(host);
}

pub(super) fn reset_and_hydrate_ticker_rt(host: &mut SimHost) {
    let ee = host.ticker_rt.event_engine.take().map(|e| {
        // RC15-5B-36: keep the host's prior `EventEngineConfig` across rollback/reset.
        sim_story::events::EventEngine::new(e.templates, e.config)
    });
    host.ticker_rt = WorldTickerRuntime::default();
    host.ticker_rt.event_engine = ee;
    host.ticker_rt.share_host_graphs(
        host.cached_dao_graph.clone(),
        host.cached_mastery_index.clone(),
        host.cached_way_catalog.clone(),
    );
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

/// Captures a deep pre-intervention [`DivineCheckpoint`] for `host` (replacing any older token
/// owned by this session so memory stays bounded to one checkpoint per host).
pub fn capture_divine_checkpoint(host: &mut SimHost, decree_label: &str) {
    let snap = stage_divine_checkpoint(host, decree_label);
    commit_divine_checkpoint(host, snap);
}

/// Restores the last divine checkpoint snapshot, rebuilds indices, clears every cached
/// index/rating/replay/pending slot, and verifies `WorldDb::audit()` + Formula H.
pub fn handle_rollback_divine_checkpoint(host: &mut SimHost) -> Reply {
    match restore_latest_checkpoint(host) {
        Ok((label, restored_hash)) => Reply::ActionAck {
            action: "rollback_divine_checkpoint".to_owned(),
            message: format!("Rolled back divine checkpoint '{label}'"),
            state_hash: U64Str::from_u64(restored_hash),
            audio_cues: Vec::new(),
        },
        Err((code, msg)) => Reply::Error {
            error: WireError {
                code: code.to_owned(),
                message: msg,
            },
        },
    }
}

/// Internal rollback helper returning `(decree_label, restored_sim_hash)`.
/// Peeks and validates integrity on the restored snapshot BEFORE evicting the checkpoint token (`RC05-P2-14`).
fn restore_latest_checkpoint(host: &mut SimHost) -> Result<(String, u64), (&'static str, String)> {
    let Some(token) = read_checkpoint_token(&host.session) else {
        return Err(("no_checkpoint", "No divine checkpoint stored.".to_owned()));
    };
    let snap = checkpoint_store()
        .lock()
        .map_err(|_| {
            (
                "checkpoint_lock_error",
                "Checkpoint store lock poisoned.".to_owned(),
            )
        })?
        .get(&(host.host_uid, token))
        .cloned();
    let Some(snap) = snap else {
        host.session
            .heir_baselines
            .shift_remove(&CHECKPOINT_TOKEN_KEY.to_owned());
        return Err(("no_checkpoint", "No divine checkpoint stored.".to_owned()));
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
    let was_cheated = host.session.cheated;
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
    let prev_hash = host.cached_sim_hash;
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
        host.cached_sim_hash = prev_hash;
        return Err((
            "checkpoint_hash_mismatch",
            format!("Restored sim_hash {got_hash} != captured {}", snap.sim_hash),
        ));
    }

    // Never un-taint `cheated` on rollback.
    if was_cheated && !host.session.cheated {
        host.session.cheated = true;
    }
    // RC15-5B-12: `state_revision` is monotonic across rollback (`max(prev, restored) + 1`).
    crate::ticker::helpers_state::write_state_revision(
        &mut host.db,
        prev_rev.max(restored_rev).saturating_add(1),
    );
    host.recompute_sim_hash();
    // RC14-5B-16 (`IC-W14-M1-03`): preserve `TemplateLibrary`, re-share graphs, and hydrate
    // `GameData` caches, `ActorClaims`, and pending Winter `RatingBatchState` immediately.
    reset_and_hydrate_ticker_rt(host);
    if let Ok(mut store) = checkpoint_store().lock() {
        store.remove(&(host.host_uid, token));
    }
    Ok((snap.decree_label, host.sim_hash()))
}
