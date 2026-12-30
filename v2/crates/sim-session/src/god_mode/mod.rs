//! Sandbox God Mode, Story Seeds, and Divine Checkpoint rollback (Wave 4 Lane 4B).
//!
//! Enforces Mutation Bug #11 (`7923300e9`): every mutating divine operation or story seed
//! captures a deep pre-intervention snapshot (`WorldDb` + `MoneyLedger` + `SessionState` +
//! host runtime state) before committing. [`handle_rollback_divine_checkpoint`] restores the
//! exact snapshot, rebuilds indices, clears every transient cache/pending slot, and verifies
//! `WorldDb::audit()` and Formula H `|ledger_gap()| < 1e-5`.

pub(crate) mod checkpoint;
pub(crate) mod display;
mod ops_npc;
mod ops_world;
mod seeds;

use serde_json::Value;
use sim_api::{Reply, StorySeedDto, U64Str, WireError};
use sim_core::{EventId, IdKey, PersonId, PlaceId, SectId};
use sim_state::{Holder, parse_prefixed_id};

use crate::SimHost;

pub use self::checkpoint::{
    DIVINE_CHECKPOINT_MIN_INTERVAL_SEASONS, DivineCheckpoint, MAX_DIVINE_CHECKPOINT_SLOTS,
    capture_divine_checkpoint, checkpoint_cooldown_remaining, current_state_revision,
    handle_delete_divine_checkpoint_slot, handle_rollback_divine_checkpoint,
    handle_rollback_divine_checkpoint_slot, handle_save_divine_checkpoint, has_divine_checkpoint,
    last_op_summary, list_divine_checkpoints,
};
use self::checkpoint::{
    LAST_OP_SUMMARY_KEY, bump_state_revision, commit_divine_checkpoint, read_checkpoint_token,
    restore_staged_checkpoint, stage_divine_checkpoint,
};
pub(crate) use self::checkpoint::{
    alloc_host_uid, checkpoint_cooldown_remaining_from, list_divine_checkpoints_from,
    restore_divine_checkpoint_keys, strip_checkpoint_token, take_divine_checkpoint_keys,
};
pub(crate) use crate::lifecycle::is_sandbox_authorized;

/// Canonical list of all supported `god_mode_op` verbs.
pub const GOD_MODE_OPS: &[&str] = &[
    // Sculpt NPC (12)
    "grant_stones",
    "drain_stones",
    "grant_dao_points",
    "grant_mastery_points",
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
    /// Optional structured key-value parameters for Creative Forge ops (`element`, `purse`, `sect_id`, `trait_id`, `alignment`, ...).
    pub params: Option<&'a std::collections::BTreeMap<String, String>>,
}

/// Returns metadata descriptors for all 10 curated narrative story seeds (English).
#[must_use]
pub fn story_seed_catalog() -> Vec<StorySeedDto> {
    seeds::story_seed_catalog()
}

/// Returns locale-aware metadata descriptors for all 10 curated narrative story seeds (`en`, `vi`, `zh_CN`).
#[must_use]
pub fn story_seed_catalog_localized(locale: &str) -> Vec<StorySeedDto> {
    seeds::story_seed_catalog_localized(locale)
}

/// Stamps `divine_touched = true` on a person so `S11_prune` protects sculpted NPCs (`RC14-5B-27`).
pub(super) fn mark_person_divine_touched(host: &mut SimHost, pid: PersonId) {
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras
            .insert("divine_touched".to_owned(), Value::Bool(true));
    }
}

/// Stamps `divine_touched = true` on an item so `S11_prune` protects divine items (`RC14-5B-27`).
pub(super) fn mark_item_divine_touched(host: &mut SimHost, iid: sim_core::ItemId) {
    if let Some(it) = host.db.items.get_mut(iid) {
        it.extras
            .insert("divine_touched".to_owned(), Value::Bool(true));
    }
}

/// Stamps `divine_touched = true` on a sect (`RC14-5B-27`).
pub(super) fn mark_sect_divine_touched(host: &mut SimHost, sid: SectId) {
    if let Some(s) = host.db.sects.get_mut(sid) {
        s.extras
            .insert("divine_touched".to_owned(), Value::Bool(true));
    }
}

/// Auto-pins an actor (living cultivator, active sect, or emergent arc) touched by a divine
/// decree or story seed onto the Observer watchlist with **2-star VIP priority** (`T-080`).
/// Respects watchlist caps silently so a full watchlist never blocks a decree.
pub(crate) fn auto_pin_actor(host: &mut SimHost, kind: &str, id: &str) {
    let clean = id.trim();
    if clean.is_empty() {
        return;
    }
    let norm_kind = match kind {
        "person" | "npc" => "person",
        "sect" => "sect",
        "arc" => "arc",
        _ => return,
    };
    let (valid, cap_key, fallback_cap, list_key) = match norm_kind {
        "person" => (
            clean
                .parse::<PersonId>()
                .ok()
                .and_then(|pid| host.db.people.get(pid))
                .is_some_and(|p| {
                    p.alive
                        && !p.is_beast
                        && p.extras.get("ascended").and_then(Value::as_bool) != Some(true)
                }),
            "watchlist_npcs",
            32_usize,
            "watchlist_npcs",
        ),
        "sect" => (
            clean
                .parse::<SectId>()
                .ok()
                .and_then(|sid| host.db.sects.get(sid))
                .is_some_and(|s| s.status.as_deref() != Some("fallen") && s.fell_year.is_none()),
            "watchlist_sects",
            8_usize,
            "watchlist_sects",
        ),
        "arc" => (true, "watchlist_arcs", 16_usize, "watchlist_arcs"),
        _ => return,
    };
    if !valid {
        return;
    }
    if !host.watched_targets.contains_key(clean) {
        let cap = host
            .game_data
            .as_deref()
            .and_then(|gd| gd.observer_mode.caps.get(cap_key))
            .and_then(sim_data::DataVal::as_i64)
            .map_or(fallback_cap, |v| v.max(1) as usize);
        let count = host
            .watched_targets
            .values()
            .filter(|k| k.as_str() == norm_kind)
            .count();
        if count >= cap {
            return;
        }
        host.watched_targets
            .insert(clean.to_owned(), norm_kind.to_owned());
    }
    if norm_kind == "person"
        && let Ok(pid) = clean.parse::<PersonId>()
        && let Some(p) = host.db.people.get_mut(pid)
    {
        p.observer_watched = Some(true);
    }
    let obs = host
        .db
        .world
        .w_observer_state
        .get_or_insert_with(sim_core::OrdMap::new);
    obs.insert(
        "id".to_owned(),
        Value::String("w_observer_state".to_owned()),
    );
    let mut wt = obs
        .get("watched_targets")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    wt.insert(clean.to_owned(), Value::String(norm_kind.to_owned()));
    obs.insert("watched_targets".to_owned(), Value::Object(wt));
    let mut arr = obs
        .get(list_key)
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if !arr.iter().any(|v| v.as_str() == Some(clean)) {
        arr.push(Value::String(clean.to_owned()));
    }
    obs.insert(list_key.to_owned(), Value::Array(arr));
    let mut stars = obs
        .get("watchlist_stars")
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    stars.insert(clean.to_owned(), serde_json::json!(2));
    obs.insert("watchlist_stars".to_owned(), Value::Object(stars));
}

fn auto_pin_for_god_op(host: &mut SimHost, args: &GodModeArgs<'_>) {
    for raw in [args.target_id, args.secondary_id].into_iter().flatten() {
        let s = raw.trim();
        if s.starts_with('p') && s.parse::<PersonId>().is_ok() {
            auto_pin_actor(host, "person", s);
        } else if s.starts_with('s') && s.parse::<SectId>().is_ok() {
            auto_pin_actor(host, "sect", s);
        }
    }
}

/// Outcome of a validated divine operation or story seed (`RC16-5B-11`): only `Applied`
/// commits the staged undo checkpoint, bumps `state_revision`, and updates `LAST_OP_SUMMARY_KEY`.
pub(super) enum GodOpOutcome {
    Applied(String),
    NoOp(String),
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

/// Full typed dispatcher for all 27 `god_mode_op` verbs.
pub fn handle_god_mode_op_full(host: &mut SimHost, args: &GodModeArgs<'_>) -> Reply {
    let op = args.op.trim();
    if !GOD_MODE_OPS.contains(&op) {
        return err("unknown_god_op", format!("Unknown god_mode_op '{op}'"));
    }
    if !crate::lifecycle::is_sandbox_authorized(&host.session, &host.db) {
        return err(
            "needs_sandbox_consent",
            "Enable Sandbox mode before invoking divine operations.",
        );
    }
    if !host.observer_mode
        && !host.session.player_id.is_empty()
        && let Some(blocker) = crate::ticker::helpers::detect_blocker(
            &host.session,
            &host.db,
            host.db.ledger.player_id(),
        )
    {
        return err(
            "pending_blocker",
            format!(
                "Resolve '{}' before invoking divine operations.",
                blocker.title
            ),
        );
    }
    if let Some(a) = args.amount
        && !a.is_finite()
    {
        return err("invalid_amount", "amount must be finite");
    }
    if is_stale_revision_request(host, args.text) {
        return err("stale_target", "State revision mismatch; refresh first.");
    }
    // RC14-5B-03 & RC16-5B-11: transactional staging — commit checkpoint only on `Applied`.
    let target_pre_realm = args
        .target_id
        .and_then(|s| s.trim().parse::<PersonId>().ok())
        .and_then(|pid| host.db.people.get(pid))
        .map(|p| p.realm_index);
    let prev_token = read_checkpoint_token(&host.session);
    let prev_summary = host
        .session
        .heir_baselines
        .get(&LAST_OP_SUMMARY_KEY.to_owned())
        .cloned();
    let prev_hash = host.sim_hash();
    let staged = stage_divine_checkpoint(host, op, op);
    match dispatch_god_op_unchecked(host, args) {
        Ok(GodOpOutcome::Applied(raw_msg)) => {
            let msg = display::scrub_raw_tokens(
                &raw_msg,
                &host.db,
                host.game_data.as_deref(),
                &host.settings.locale,
            );
            let _ = commit_divine_checkpoint(host, staged, false);
            bump_state_revision(host);
            host.session.cheated = true;
            host.session
                .heir_baselines
                .insert(LAST_OP_SUMMARY_KEY.to_owned(), Value::String(msg.clone()));
            unlock_god_op_milestones(host, op, args.text, target_pre_realm);
            host.recompute_sim_hash();
            Reply::ActionAck {
                action: format!("god_mode:{op}"),
                message: msg,
                state_hash: U64Str::from_u64(host.sim_hash()),
                audio_cues: Vec::new(),
                craft_outcome: None,
            }
        }
        Ok(GodOpOutcome::NoOp(raw_msg)) => {
            let msg = display::scrub_raw_tokens(
                &raw_msg,
                &host.db,
                host.game_data.as_deref(),
                &host.settings.locale,
            );
            drop(staged);
            Reply::ActionAck {
                action: format!("god_mode:{op}"),
                message: msg,
                state_hash: U64Str::from_u64(host.sim_hash()),
                audio_cues: Vec::new(),
                craft_outcome: None,
            }
        }
        Err((code, message)) => {
            restore_staged_checkpoint(host, staged, prev_token, prev_summary, prev_hash);
            err(code, message)
        }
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
    if !crate::lifecycle::is_sandbox_authorized(&host.session, &host.db) {
        return err(
            "needs_sandbox_consent",
            "Enable Sandbox mode before running story seeds.",
        );
    }
    if !host.observer_mode
        && !host.session.player_id.is_empty()
        && let Some(blocker) = crate::ticker::helpers::detect_blocker(
            &host.session,
            &host.db,
            host.db.ledger.player_id(),
        )
    {
        return err(
            "pending_blocker",
            format!("Resolve '{}' before running story seeds.", blocker.title),
        );
    }
    let prev_token = read_checkpoint_token(&host.session);
    let prev_summary = host
        .session
        .heir_baselines
        .get(&LAST_OP_SUMMARY_KEY.to_owned())
        .cloned();
    let prev_hash = host.sim_hash();
    let staged = stage_divine_checkpoint(host, &format!("seed:{clean}"), clean);
    match seeds::execute_story_seed(host, clean, target_id) {
        Ok(GodOpOutcome::Applied(raw_summary)) => {
            let summary = display::scrub_raw_tokens(
                &raw_summary,
                &host.db,
                host.game_data.as_deref(),
                &host.settings.locale,
            );
            let _ = commit_divine_checkpoint(host, staged, false);
            bump_state_revision(host);
            host.session.cheated = true;
            host.session.heir_baselines.insert(
                LAST_OP_SUMMARY_KEY.to_owned(),
                Value::String(summary.clone()),
            );
            unlock_story_seed_milestones(host, clean);
            host.recompute_sim_hash();
            Reply::ActionAck {
                action: format!("story_seed:{clean}"),
                message: summary,
                state_hash: U64Str::from_u64(host.sim_hash()),
                audio_cues: Vec::new(),
                craft_outcome: None,
            }
        }
        Ok(GodOpOutcome::NoOp(raw_summary)) => {
            let summary = display::scrub_raw_tokens(
                &raw_summary,
                &host.db,
                host.game_data.as_deref(),
                &host.settings.locale,
            );
            drop(staged);
            Reply::ActionAck {
                action: format!("story_seed:{clean}"),
                message: summary,
                state_hash: U64Str::from_u64(host.sim_hash()),
                audio_cues: Vec::new(),
                craft_outcome: None,
            }
        }
        Err((code, message)) => {
            restore_staged_checkpoint(host, staged, prev_token, prev_summary, prev_hash);
            err(code, message)
        }
    }
}

fn unlock_god_op_milestones(
    host: &mut SimHost,
    op: &str,
    text: Option<&str>,
    target_pre_realm: Option<i64>,
) {
    use crate::ticker::helpers_cycles::unlock_observer_milestone_at;
    let (y, s) = (Some(host.year), Some(host.season));
    unlock_observer_milestone_at(&mut host.db, "first_divine_intervention", y, s, None);
    match op {
        "edit_sect_politics" if text.is_some_and(|t| t.to_ascii_lowercase().contains("war")) => {
            unlock_observer_milestone_at(&mut host.db, "sparked_great_war", y, s, None);
        }
        "advance_realm" | "grant_technique" if target_pre_realm.is_some_and(|r| r <= 1) => {
            unlock_observer_milestone_at(&mut host.db, "anointed_underdog", y, s, None);
        }
        "shift_land_qi" => {
            unlock_observer_milestone_at(&mut host.db, "shifted_dragon_vein", y, s, None);
        }
        "found_sect" | "shatter_sect" => {
            unlock_observer_milestone_at(&mut host.db, "rebuilt_dynasty", y, s, None);
        }
        "drop_relic_lure" | "transfer_artifact" => {
            unlock_observer_milestone_at(&mut host.db, "chronicled_artifact", y, s, None);
        }
        _ => {}
    }
}

fn unlock_story_seed_milestones(host: &mut SimHost, seed_id: &str) {
    use crate::ticker::helpers_cycles::unlock_observer_milestone_at;
    let (y, s) = (Some(host.year), Some(host.season));
    unlock_observer_milestone_at(&mut host.db, "first_divine_intervention", y, s, None);
    match seed_id {
        "spark_great_war" | "spark_coalition" | "sect_schism" | "great_war" => {
            unlock_observer_milestone_at(&mut host.db, "sparked_great_war", y, s, None);
        }
        "anoint_underdog" => {
            unlock_observer_milestone_at(&mut host.db, "anointed_underdog", y, s, None);
        }
        "rise_of_new_dynasty" => {
            unlock_observer_milestone_at(&mut host.db, "rebuilt_dynasty", y, s, None);
            unlock_observer_milestone_at(&mut host.db, "shifted_dragon_vein", y, s, None);
        }
        "shatter_the_hegemon" => {
            unlock_observer_milestone_at(&mut host.db, "rebuilt_dynasty", y, s, None);
        }
        "ancient_relic_awakening" | "relic_bloodbath" | "drop_relic_lure" | "relic_scramble" => {
            unlock_observer_milestone_at(&mut host.db, "chronicled_artifact", y, s, None);
        }
        _ => {}
    }
}

pub(super) fn dispatch_god_op_unchecked(
    host: &mut SimHost,
    args: &GodModeArgs<'_>,
) -> Result<GodOpOutcome, (&'static str, String)> {
    let res = match args.op.trim() {
        "grant_stones"
        | "drain_stones"
        | "grant_dao_points"
        | "grant_mastery_points"
        | "spawn_item"
        | "transfer_artifact"
        | "advance_realm"
        | "grant_technique"
        | "restore_vitality"
        | "adjust_lifespan"
        | "edit_trait"
        | "trigger_tribulation" => ops_npc::exec_npc_op(host, args),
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
        | "bless_bloodline" => ops_world::exec_world_op(host, args).map(GodOpOutcome::Applied),
        other => Err(("unknown_god_op", format!("Unknown god_mode_op '{other}'"))),
    };
    if matches!(res, Ok(GodOpOutcome::Applied(_))) {
        auto_pin_for_god_op(host, args);
    }
    host.beasts_cache.invalidate();
    res
}

fn is_stale_revision_request(host: &SimHost, text: Option<&str>) -> bool {
    let Some(raw) = text.map(str::trim) else {
        return false;
    };
    if raw == "stale_target" || raw == "expected_state_revision:-1" {
        return true;
    }
    if let Some(rest) = raw.strip_prefix("expected_state_revision:") {
        // RC15-5B-31: a malformed revision suffix is rejected as stale, never silently accepted.
        return match rest.trim().parse::<i64>() {
            Ok(v) => v != current_state_revision(host),
            Err(_) => true,
        };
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
        Some(p) if p.extras.get("ascended").and_then(Value::as_bool) == Some(true) => Err((
            "already_ascended",
            format!("Person '{pid}' has already ascended beyond the mortal realm."),
        )),
        Some(p) if !p.alive => Err(("dead_person", format!("Person '{pid}' is deceased."))),
        Some(p) if p.is_beast => Err((
            "target_is_beast",
            format!("Target '{pid}' is a Spirit Beast."),
        )),
        Some(_) => Ok(pid),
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
    let spy = host
        .game_data
        .as_deref()
        .and_then(|d| {
            d.cultivation_realms_meta
                .sections
                .get("cultivation")
                .and_then(sim_data::DataVal::as_map)
                .and_then(|m| m.get("seasons_per_year"))
                .and_then(sim_data::DataVal::as_i64)
        })
        .unwrap_or(4)
        .max(1);
    i64::from(host.year) * spy + i64::from(host.season)
}

pub(super) fn log_divine_event(
    host: &mut SimHost,
    kind: &str,
    actors: Vec<String>,
    text: String,
    place_id: Option<String>,
) {
    log_divine_event_with_data(host, kind, actors, text, place_id, None);
}

pub(super) fn log_divine_event_with_data(
    host: &mut SimHost,
    kind: &str,
    actors: Vec<String>,
    text: String,
    place_id: Option<String>,
    data: Option<Value>,
) {
    let raw = host.db.alloc_id("events");
    let Some(eid) = EventId::from_u32(raw) else {
        return;
    };
    let mut rec = sim_data::EventRecord {
        id: eid.to_string(),
        year: i64::from(host.year),
        season: i64::from(host.season),
        event_type: Some(kind.to_owned()),
        kind: Some(kind.to_owned()),
        text,
        people: actors.into_iter().map(Value::String).collect(),
        data,
        news: Some(true),
        ..sim_data::EventRecord::default()
    };
    if let Some(pid_s) = place_id {
        rec.places.push(Value::String(pid_s.clone()));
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
