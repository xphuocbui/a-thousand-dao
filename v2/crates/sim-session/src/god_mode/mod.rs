//! Sandbox God Mode, Story Seeds, and Divine Checkpoint rollback (Wave 4 Lane 4B).
//!
//! Enforces Mutation Bug #11 (`7923300e9`): every mutating divine operation or story seed
//! captures a deep pre-intervention snapshot (`WorldDb` + `MoneyLedger` + `SessionState` +
//! host runtime state) before committing. [`handle_rollback_divine_checkpoint`] restores the
//! exact snapshot, rebuilds indices, clears every transient cache/pending slot, and verifies
//! `WorldDb::audit()` and Formula H `|ledger_gap()| < 1e-5`.

mod ops_npc;
mod ops_world;
mod seeds;

use std::collections::BTreeMap;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Mutex, OnceLock};

use serde_json::Value;
use sim_api::{FightPlaybackView, Reply, StorySeedDto, U64Str, WireError};
use sim_core::{EventId, GodotPcg32, IdKey, OrdMap, PersonId, PlaceId, SectId};
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

use crate::SimHost;
use crate::ticker::WorldTickerRuntime;

/// Session baseline key storing the active in-memory divine checkpoint handle ID.
const CHECKPOINT_TOKEN_KEY: &str = "__divine_checkpoint_id";
/// Session baseline key storing the last divine operation summary string.
const LAST_OP_SUMMARY_KEY: &str = "__divine_last_op_summary";

/// Canonical list of all 25 supported `god_mode_op` verbs.
pub const GOD_MODE_OPS: &[&str] = &[
    // Sculpt NPC (10)
    "grant_stones",
    "drain_stones",
    "spawn_item",
    "transfer_artifact",
    "advance_realm",
    "grant_technique",
    "restore_vitality",
    "adjust_lifespan",
    "edit_trait",
    "trigger_tribulation",
    // Weave Fate (5)
    "trigger_event",
    "trigger_arc",
    "edit_tie",
    "relocate_npc",
    "force_duel",
    // World & Sects (4)
    "trigger_world_cycle",
    "shift_land_qi",
    "edit_sect_politics",
    "edit_sect_treasury",
    // Creative Forge (6)
    "set_storyteller_rules",
    "create_cultivator",
    "drop_relic_lure",
    "found_sect",
    "shatter_sect",
    "bless_bloodline",
];

/// Valid `trigger_world_cycle` cycle identifiers matching `god_mode_ops.gd`.
pub const VALID_CYCLE_IDS: &[&str] = &[
    "secret_realm",
    "beast_tide",
    "demonic_incursion",
    "grand_gathering",
    "grand_auction",
    "sect_tournament",
    "prodigy_wave",
];

/// Valid `edit_tie` tie kind identifiers matching `god_mode_ops.gd`.
pub const VALID_TIE_KINDS: &[&str] = &[
    "dao_lu",
    "ket_nghia",
    "su_do",
    "feud",
    "enmity",
    "rival",
    "friend",
    "clear",
];

/// Valid `edit_sect_politics` action identifiers matching `god_mode_ops.gd`.
pub const VALID_SECT_POLITICS_ACTIONS: &[&str] = &[
    "set_relation",
    "force_succession",
    "force_rebellion",
    "set_vassal_loyalty",
];

/// Valid `edit_sect_politics` relation values matching `god_mode_ops.gd`.
pub const VALID_SECT_RELATIONS: &[&str] = &["war", "peace", "pact", "feud", "truce"];

/// Parameter bundle for [`handle_god_mode_op_full`].
#[derive(Debug, Clone, Default)]
pub struct GodModeArgs<'a> {
    /// Divine verb from [`GOD_MODE_OPS`].
    pub op: &'a str,
    /// Primary target entity ID (person, sect, place, or item).
    pub target_id: Option<&'a str>,
    /// Secondary target entity ID (other person, destination place, other sect, or item).
    pub secondary_id: Option<&'a str>,
    /// Numeric scalar argument (stones, realm index, delta years, qi mult, loyalty).
    pub amount: Option<f64>,
    /// Text token argument (template ID, trait ID, cycle ID, preset, relation, name).
    pub text: Option<&'a str>,
    /// Boolean flag argument (add/remove trait, reset qi, etc.).
    pub flag: Option<bool>,
}

/// Deep pre-intervention snapshot enabling exact Mutation Bug #11 rollback.
#[derive(Debug, Clone)]
pub struct DivineCheckpoint {
    year: i32,
    season: u32,
    seed: u64,
    rng_state: u64,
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

static NEXT_CHECKPOINT_ID: AtomicU64 = AtomicU64::new(1);

fn checkpoint_store() -> &'static Mutex<BTreeMap<u64, DivineCheckpoint>> {
    static STORE: OnceLock<Mutex<BTreeMap<u64, DivineCheckpoint>>> = OnceLock::new();
    STORE.get_or_init(|| Mutex::new(BTreeMap::new()))
}

fn read_checkpoint_token(session: &SessionState) -> Option<u64> {
    session
        .heir_baselines
        .get(&CHECKPOINT_TOKEN_KEY.to_owned())
        .and_then(Value::as_u64)
}

/// Returns `true` when `session` references a live in-memory divine checkpoint.
#[must_use]
pub fn has_divine_checkpoint(session: &SessionState) -> bool {
    let Some(token) = read_checkpoint_token(session) else {
        return false;
    };
    checkpoint_store()
        .lock()
        .map(|g| g.contains_key(&token))
        .unwrap_or(false)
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

/// Returns metadata descriptors for all 10 curated narrative story seeds.
#[must_use]
pub fn story_seed_catalog() -> Vec<StorySeedDto> {
    seeds::story_seed_catalog()
}

/// Captures a deep pre-intervention [`DivineCheckpoint`] for `host` (replacing any older token
/// owned by this session so memory stays bounded to one checkpoint per host).
pub fn capture_divine_checkpoint(host: &mut SimHost, decree_label: &str) {
    let prev_token = read_checkpoint_token(&host.session);
    // Store clean pre-intervention session without the checkpoint token inside the snapshot itself.
    let mut clean_session = host.session.clone();
    clean_session
        .heir_baselines
        .shift_remove(&CHECKPOINT_TOKEN_KEY.to_owned());
    clean_session
        .heir_baselines
        .shift_remove(&LAST_OP_SUMMARY_KEY.to_owned());

    let snap = DivineCheckpoint {
        year: host.year,
        season: host.season,
        seed: host.seed,
        rng_state: host.rng.state(),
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
        sim_hash: host.sim_hash(),
        decree_label: decree_label.to_owned(),
    };
    let token = NEXT_CHECKPOINT_ID.fetch_add(1, Ordering::Relaxed);
    if let Ok(mut store) = checkpoint_store().lock() {
        if let Some(old) = prev_token {
            store.remove(&old);
        }
        store.insert(token, snap);
    }
    host.session
        .heir_baselines
        .insert(CHECKPOINT_TOKEN_KEY.to_owned(), Value::from(token));
}

/// Legacy single-arg entrypoint invoked by `host_commands.rs`.
pub fn handle_god_mode_op(host: &mut SimHost, op: &str) -> Reply {
    handle_god_mode_op_full(
        host,
        &GodModeArgs {
            op,
            ..GodModeArgs::default()
        },
    )
}

/// Full typed dispatcher for all 25 `god_mode_op` verbs.
pub fn handle_god_mode_op_full(host: &mut SimHost, args: &GodModeArgs<'_>) -> Reply {
    let op = args.op.trim();
    if !GOD_MODE_OPS.contains(&op) {
        return err("unknown_god_op", format!("Unknown god_mode_op '{op}'"));
    }
    if host.session.playthrough_mode != "sandbox" {
        return err(
            "needs_sandbox_consent",
            "Enable Sandbox mode before invoking divine operations.",
        );
    }
    if is_stale_revision_request(args.text) {
        return err("stale_target", "State revision mismatch; refresh first.");
    }
    match dispatch_god_op_unchecked(host, args, true) {
        Ok(msg) => {
            host.session
                .heir_baselines
                .insert(LAST_OP_SUMMARY_KEY.to_owned(), Value::String(msg.clone()));
            host.recompute_sim_hash();
            Reply::ActionAck {
                action: format!("god_mode:{op}"),
                message: msg,
                state_hash: U64Str::from_u64(host.sim_hash()),
                audio_cues: Vec::new(),
            }
        }
        Err((code, message)) => err(code, message),
    }
}

/// Legacy single-arg entrypoint invoked by `host_commands.rs`.
pub fn handle_run_story_seed(host: &mut SimHost, seed_id: &str) -> Reply {
    handle_run_story_seed_full(host, seed_id, None)
}

/// Full typed dispatcher for all 10 curated narrative story seeds.
pub fn handle_run_story_seed_full(
    host: &mut SimHost,
    seed_id: &str,
    target_id: Option<&str>,
) -> Reply {
    let clean = seed_id.trim();
    if !seeds::story_seed_catalog()
        .iter()
        .any(|s| s.seed_id == clean)
    {
        return err(
            "unknown_story_seed",
            format!("Unknown story seed '{clean}'"),
        );
    }
    if host.session.playthrough_mode != "sandbox" {
        return err(
            "needs_sandbox_consent",
            "Enable Sandbox mode before running story seeds.",
        );
    }
    capture_divine_checkpoint(host, &format!("seed:{clean}"));
    match seeds::execute_story_seed(host, clean, target_id) {
        Ok(summary) => {
            host.session.heir_baselines.insert(
                LAST_OP_SUMMARY_KEY.to_owned(),
                Value::String(summary.clone()),
            );
            host.recompute_sim_hash();
            Reply::ActionAck {
                action: format!("story_seed:{clean}"),
                message: summary,
                state_hash: U64Str::from_u64(host.sim_hash()),
                audio_cues: Vec::new(),
            }
        }
        Err((code, message)) => {
            let _ = restore_latest_checkpoint(host);
            err(code, message)
        }
    }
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
        Err((code, msg)) => err(code, msg),
    }
}

/// Internal rollback helper returning `(decree_label, restored_sim_hash)`.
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
        .remove(&token);
    let Some(snap) = snap else {
        host.session
            .heir_baselines
            .shift_remove(&CHECKPOINT_TOKEN_KEY.to_owned());
        return Err(("no_checkpoint", "No divine checkpoint stored.".to_owned()));
    };

    let default_inc = GodotPcg32::from_seed(0).inc();
    host.year = snap.year;
    host.season = snap.season;
    host.seed = snap.seed;
    host.rng = GodotPcg32::from_raw(snap.rng_state, default_inc);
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
    host.db = snap.db;

    // Purge every derived secondary index, transient rating/claim/event cache, and recompute hash.
    host.db.rebuild_indices();
    let prev_engine = host.ticker_rt.event_engine.take();
    host.ticker_rt = WorldTickerRuntime {
        event_engine: prev_engine,
        ..WorldTickerRuntime::default()
    };
    host.recompute_sim_hash();

    if let Err(e) = host.db.audit() {
        return Err((
            "checkpoint_audit_failed",
            format!("WorldDb audit failed after rollback: {e}"),
        ));
    }
    let gap = host.db.ledger_gap();
    if gap.abs() >= 1e-5 {
        return Err((
            "checkpoint_ledger_gap",
            format!("MoneyLedger gap out of bounds after rollback: {gap:.12e}"),
        ));
    }
    let _ = snap.sim_hash;
    Ok((snap.decree_label, host.sim_hash()))
}

pub(super) fn dispatch_god_op_unchecked(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
    take_checkpoint: bool,
) -> Result<String, (&'static str, String)> {
    match args.op.trim() {
        "grant_stones"
        | "drain_stones"
        | "spawn_item"
        | "transfer_artifact"
        | "advance_realm"
        | "grant_technique"
        | "restore_vitality"
        | "adjust_lifespan"
        | "edit_trait"
        | "trigger_tribulation" => ops_npc::exec_npc_op(host, args, take_checkpoint),
        "trigger_event"
        | "trigger_arc"
        | "edit_tie"
        | "relocate_npc"
        | "force_duel"
        | "trigger_world_cycle"
        | "shift_land_qi"
        | "edit_sect_politics"
        | "edit_sect_treasury"
        | "set_storyteller_rules"
        | "create_cultivator"
        | "drop_relic_lure"
        | "found_sect"
        | "shatter_sect"
        | "bless_bloodline" => ops_world::exec_world_op(host, args, take_checkpoint),
        other => Err(("unknown_god_op", format!("Unknown god_mode_op '{other}'"))),
    }
}

fn is_stale_revision_request(text: Option<&str>) -> bool {
    let Some(raw) = text.map(str::trim) else {
        return false;
    };
    if raw == "stale_target" || raw == "expected_state_revision:-1" {
        return true;
    }
    if let Some(rest) = raw.strip_prefix("expected_state_revision:")
        && let Ok(v) = rest.trim().parse::<i64>()
    {
        return v < 0;
    }
    false
}

pub(super) fn parse_person(raw: Option<&str>) -> Result<PersonId, (&'static str, String)> {
    let s = raw.map(str::trim).unwrap_or("");
    if s.is_empty() {
        return Err(("unknown_person", "Missing person_id.".to_owned()));
    }
    s.parse::<PersonId>()
        .map_err(|_| ("unknown_person", format!("Unknown person '{s}'.")))
}

pub(super) fn parse_living_person(
    host: &SimHost,
    raw: Option<&str>,
) -> Result<PersonId, (&'static str, String)> {
    let pid = parse_person(raw)?;
    match host.db.people.get(pid) {
        Some(p) if p.alive => Ok(pid),
        Some(_) => Err(("dead_person", format!("Person '{pid}' is deceased."))),
        None => Err(("unknown_person", format!("Unknown person '{pid}'."))),
    }
}

pub(super) fn parse_sect(
    host: &SimHost,
    raw: Option<&str>,
) -> Result<SectId, (&'static str, String)> {
    let s = raw.map(str::trim).unwrap_or("");
    let Ok(sid) = s.parse::<SectId>() else {
        return Err(("unknown_sect", format!("Unknown sect '{s}'.")));
    };
    if host.db.sects.get(sid).is_none() {
        return Err(("unknown_sect", format!("Unknown sect '{s}'.")));
    }
    Ok(sid)
}

pub(super) fn parse_place(
    host: &SimHost,
    raw: Option<&str>,
) -> Result<PlaceId, (&'static str, String)> {
    let s = raw.map(str::trim).unwrap_or("");
    let Some(lid) = parse_prefixed_id::<PlaceId>("l", s) else {
        return Err(("unknown_place", format!("Unknown place '{s}'.")));
    };
    if host.db.places.get(lid).is_none() {
        return Err(("unknown_place", format!("Unknown place '{s}'.")));
    }
    Ok(lid)
}

pub(super) fn holder_of(host: &SimHost, pid: PersonId) -> Holder {
    if host.db.ledger.player_id() == Some(pid) {
        Holder::Player
    } else {
        Holder::Npc(pid)
    }
}

pub(super) fn place_key(lid: PlaceId) -> String {
    format!("l{}", lid.get())
}

pub(super) fn abs_season(host: &SimHost) -> i64 {
    i64::from(host.year) * 4 + i64::from(host.season)
}

pub(super) fn log_divine_event(
    host: &mut SimHost,
    kind: &str,
    actors: Vec<String>,
    text: String,
    place_id: Option<String>,
) {
    let raw = host.db.alloc_id("events");
    let Some(eid) = EventId::from_raw(raw) else {
        return;
    };
    let mut rec = sim_data::EventRecord {
        id: eid.to_string(),
        year: i64::from(host.year),
        season: i64::from(host.season),
        kind: Some(kind.to_owned()),
        text,
        people: actors.into_iter().map(Value::String).collect(),
        news: Some(true),
        ..sim_data::EventRecord::default()
    };
    if let Some(pid_s) = place_id {
        rec.extras
            .insert("place_id".to_owned(), Value::String(pid_s));
    }
    host.db.events.insert_with_id(eid, rec);
}

fn err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}
