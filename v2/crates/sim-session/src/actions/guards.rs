//! Centralized action guard: life/observer gates, modal precedence, and full-season stacking
//! (`RC14-5A-01`, `RC15-5A-01`, `RC15-5A-03`, `RC15-5A-21`).

use serde_json::Value;
use sim_api::{Command, Reply};
use sim_core::{PersonId, PlaceId};
use sim_state::{SessionState, WorldDb, parse_prefixed_id};

use super::{ActionCtx, err, has_pending_value, parse_person_id, strict_player_id};

/// Action modal-guard classification matching v1 `_guard` / `_guard_prep_context` (`RC14-5A-01`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum GuardClass {
    /// Observer / storyteller / wake-pref commands bypassing modal/death guards.
    Bypass,
    /// Zero-time character/loadout/abode commands allowed during pending events & mercy.
    ZeroTimeLoadout,
    /// Combat/formation/talisman prep commands allowed on foreseen-combat cards, blocked on mercy.
    FightPrep,
    /// Season-spending or world-mutating actions blocked by pending events & mercy.
    SeasonSpending,
    /// Modal-closing commands (`RC15-5A-01`): pass whenever their modal is the highest open one.
    ModalCloser,
}

/// Canonical open-modal kinds in exact oracle precedence order (`game_session.gd:1022-1049`,
/// `IC-W16-M3-INT-01`): `LifeOver > Perk > WayGlimpse > TribulationReward > Event > Mercy`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub(crate) enum ModalKind {
    LifeOver,
    Perk,
    WayGlimpse,
    TribulationReward,
    Event,
    Mercy,
}

/// Returns the single highest-priority open modal in canonical oracle order (`IC-W16-M3-INT-01`).
#[must_use]
pub(crate) fn highest_open_modal(session: &SessionState, db: &WorldDb) -> Option<ModalKind> {
    let player_dead = parse_person_id(&session.player_id)
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| !p.alive);
    if session.life_over
        || (session.playthrough_status == "ended" && !session.player_id.is_empty())
        || player_dead
    {
        return Some(ModalKind::LifeOver);
    }
    if !session.pending_perk_offer.is_empty() {
        return Some(ModalKind::Perk);
    }
    if has_pending_value(&session.pending_way_glimpse) {
        return Some(ModalKind::WayGlimpse);
    }
    if has_pending_value(&session.pending_tribulation_reward) {
        return Some(ModalKind::TribulationReward);
    }
    if crate::actions::story::has_real_pending_event(&session.pending_event) {
        return Some(ModalKind::Event);
    }
    if has_pending_value(&session.pending_mercy) {
        return Some(ModalKind::Mercy);
    }
    None
}

/// Returns the modal a closer command resolves, if `command` is a modal closer.
const fn closer_modal_kind(command: &Command) -> Option<ModalKind> {
    match command {
        Command::CommitPerk { .. } => Some(ModalKind::Perk),
        Command::WayApply { .. } | Command::WayGlimpse { .. } => Some(ModalKind::WayGlimpse),
        Command::ChooseTribulationReward { .. } => Some(ModalKind::TribulationReward),
        Command::ResolveEventChoice { .. } => Some(ModalKind::Event),
        Command::ChooseMercy { .. } => Some(ModalKind::Mercy),
        _ => None,
    }
}

/// Lists every currently open non-death modal kind in canonical oracle precedence order.
fn open_modal_kinds(session: &SessionState) -> Vec<ModalKind> {
    let mut out = Vec::with_capacity(5);
    if !session.pending_perk_offer.is_empty() {
        out.push(ModalKind::Perk);
    }
    if has_pending_value(&session.pending_way_glimpse) {
        out.push(ModalKind::WayGlimpse);
    }
    if has_pending_value(&session.pending_tribulation_reward) {
        out.push(ModalKind::TribulationReward);
    }
    if crate::actions::story::has_real_pending_event(&session.pending_event) {
        out.push(ModalKind::Event);
    }
    if has_pending_value(&session.pending_mercy) {
        out.push(ModalKind::Mercy);
    }
    out
}

/// Canonical player-facing refusal message when an event modal is waiting (`P1-S3`).
pub(crate) const EVENT_WAITING_MSG: &str =
    "Resolve the waiting event before taking another action.";

/// Syncs any non-hidden places newly added to `player.extras["revealed_places"]` into
/// `session.knowledge["places"]` so Fog-of-War updates immediately after `interact_npc` /
/// `call_favour` (`P1-ST27`).
pub(crate) fn sync_revealed_places_to_knowledge(
    db: &WorldDb,
    session: &mut SessionState,
    pid: PersonId,
) {
    let Some(player) = db.people.get(pid) else {
        return;
    };
    let revealed: Vec<String> = match player.extras.get("revealed_places") {
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
            .collect(),
        Some(Value::Object(m)) => m
            .iter()
            .filter(|(_, v)| *v != &Value::Bool(false))
            .map(|(k, _)| k.trim().to_owned())
            .filter(|s| !s.is_empty())
            .collect(),
        _ => return,
    };
    for pl_id in revealed {
        let is_hidden = parse_prefixed_id::<PlaceId>("l", &pl_id)
            .and_then(|lid| db.places.get(lid))
            .is_some_and(|pl| pl.hidden == Some(true));
        if is_hidden || crate::views::mortal_knows_place(session, &pl_id) {
            continue;
        }
        match session.knowledge.get_mut("places") {
            Some(Value::Object(m)) => {
                m.insert(pl_id, Value::Bool(true));
            }
            Some(Value::Array(arr)) => {
                if !arr.iter().any(|v| v.as_str() == Some(pl_id.as_str())) {
                    arr.push(Value::String(pl_id));
                }
            }
            _ => {
                session.knowledge.insert(
                    "places".to_owned(),
                    Value::Array(vec![Value::String(pl_id)]),
                );
            }
        }
    }
}

/// Canonical wire refusal `(code, message)` for an open modal (`IC-W16-M3-INT-01`).
#[must_use]
pub(crate) const fn modal_blocker_code_msg(kind: ModalKind) -> (&'static str, &'static str) {
    match kind {
        ModalKind::LifeOver => (
            "life_over",
            "Your life has ended; choose succession or end the playthrough.",
        ),
        ModalKind::Perk => ("perk_waiting", "Claim your pending perk first."),
        ModalKind::WayGlimpse => ("glimpse_waiting", "Resolve your pending Way glimpse first."),
        ModalKind::TribulationReward => (
            "tribulation_reward_waiting",
            "Claim your tribulation reward first.",
        ),
        ModalKind::Event => ("event_waiting", EVENT_WAITING_MSG),
        ModalKind::Mercy => ("mercy_waiting", "Choose mercy outcome first."),
    }
}

/// Wire refusal for an open modal blocking another command.
fn modal_refusal(kind: ModalKind) -> Reply {
    let (code, msg) = modal_blocker_code_msg(kind);
    err(code, msg)
}

fn command_guard_class(command: &Command) -> GuardClass {
    match command {
        Command::SetObserverMode { .. }
        | Command::ObserverWatch { .. }
        | Command::ObserverPinReplay { .. }
        | Command::SetStorytellerRules { .. }
        | Command::SetRetreatWakePrefs { .. }
        | Command::BirthIntoEvolvedEra { .. } => GuardClass::Bypass,
        // IC-W16-M1-10 (`RC16-5A-35`) & `T-080`: Observer HUD watch priority, Run Until, and refill dismiss work in Observer mode.
        Command::WorldMiscOp { op, .. }
            if matches!(
                op.trim(),
                "set_watch_star"
                    | "set_run_until"
                    | "set_run_until_cap"
                    | "clear_run_until"
                    | "dismiss_watchlist_refill"
            ) =>
        {
            GuardClass::Bypass
        }
        Command::CommitPerk { .. }
        | Command::WayApply { .. }
        | Command::WayGlimpse { .. }
        | Command::ChooseTribulationReward { .. }
        | Command::ChooseMercy { .. }
        | Command::ResolveEventChoice { .. } => GuardClass::ModalCloser,
        Command::EquipItem { .. }
        | Command::UnequipItem { .. }
        | Command::SetCongPhapSlot { .. }
        | Command::UseItem { .. }
        | Command::LearnManual { .. } => GuardClass::ZeroTimeLoadout,
        // RC15-5A-03 / RC16-5A-05 / T-047: live dispatcher op names only (v1 `_guard(false)`).
        Command::AbodeOp { op, .. }
            if matches!(
                op.trim(),
                "abode_sleep" | "harvest_and_replant" | "replant" | "set_auto_harvest_replant"
            ) =>
        {
            GuardClass::ZeroTimeLoadout
        }
        Command::CraftAction { action, .. } if matches!(action.trim(), "plant" | "harvest") => {
            GuardClass::ZeroTimeLoadout
        }
        Command::WorldMiscOp { op, .. } if op.trim() == "set_focus_rollover_opt_in" => {
            GuardClass::ZeroTimeLoadout
        }
        Command::CraftAction { action, .. } if action.trim() == "slot_talisman" => {
            GuardClass::FightPrep
        }
        Command::SetFightPrep { .. }
        | Command::SetDiagram { .. }
        | Command::SetDiagramLay { .. }
        | Command::PlaceDiagramArt { .. }
        | Command::SetArtGuard { .. } => GuardClass::FightPrep,
        // RC16-5A-05: foreseen-combat prep ops (`game_session.gd:5448,5826,5937,5976`).
        Command::WorldMiscOp { op, .. }
            if matches!(
                op.trim(),
                "set_combat_belt_pill"
                    | "set_prep_choice_preset"
                    | "apply_advisor_prep_preset"
                    | "set_si_chosen_tag"
            ) =>
        {
            GuardClass::FightPrep
        }
        // RC16-5A-05: only `toggle_utility_talisman` with context `"event"` is allowed during
        // `pending_event` (`game_session.gd:5081-5182`); `"set_phu_bao_blind_auto_arm"` and
        // `"set_talisman_guard"` stay `SeasonSpending` (`L5295, L5350`).
        Command::TalismanOp { op, pattern_id, .. }
            if op.trim() == "toggle_utility_talisman"
                && pattern_id.as_deref().map(str::trim) == Some("event") =>
        {
            GuardClass::FightPrep
        }
        Command::TalismanOp { op, .. }
            if matches!(op.trim(), "unslot_talisman" | "set_phu_bao_safety_latch") =>
        {
            GuardClass::FightPrep
        }
        _ => GuardClass::SeasonSpending,
    }
}

/// Centralized action guard matching v1 `game_session.gd:1075-1100,4891-4904` (`RC14-5A-01`).
pub(super) fn guard_wave3_command(command: &Command, ctx: &ActionCtx<'_>) -> Option<Reply> {
    let guard_class = command_guard_class(command);
    if guard_class == GuardClass::Bypass {
        return None;
    }
    let player_dead = ctx.session.life_over
        || (!*ctx.observer_mode
            && parse_person_id(&ctx.session.player_id)
                .and_then(|pid| ctx.db.people.get(pid))
                .is_some_and(|p| !p.alive));
    if player_dead {
        let allowed_dead = matches!(command, Command::SucceedLife { .. })
            || matches!(command, Command::WorldMiscOp { op, .. } if op.trim() == "end_playthrough");
        return if allowed_dead {
            None
        } else {
            Some(err(
                "life_over",
                "Your life has ended; choose succession or end the playthrough.",
            ))
        };
    }
    if *ctx.observer_mode {
        let allowed_observer = (matches!(command, Command::SucceedLife { .. })
            && crate::actions::observer::deferred_continue_succession_pid(ctx.session, ctx.db)
                .is_some())
            || matches!(
                command,
                Command::WorldMiscOp { op, .. }
                    if matches!(
                        op.trim(),
                        "reclaim_original_body"
                            | "finalize_deferred_succession"
                            | "return_to_god_view"
                    )
            );
        if allowed_observer {
            return None;
        }
        return Some(err(
            "observer_mode",
            "Action disabled while in observer mode.",
        ));
    }
    // RC5A-P0-10: Never allow empty/invalid/non-player `session.player_id` to reach mutating
    // handlers and hijack an arbitrary living NPC.
    let Some(player_pid) = strict_player_id(ctx) else {
        return Some(err("no_player", "No active embodied player character."));
    };
    if ctx.db.people.get(player_pid).is_none_or(|p| !p.alive) {
        return Some(err(
            "life_over",
            "Your life has ended; choose succession or end the playthrough.",
        ));
    }
    if let Some(refused) = modal_guard(command, guard_class, &open_modal_kinds(ctx.session)) {
        return Some(refused);
    }
    // RC15-5A-21: full-season acts that auto-step a calendar season must never stack on a
    // season already partly spent by buffered actions (build_work / craft / ...).
    let full_season_autostep = matches!(
        command,
        Command::MeditateHeartDemon | Command::AttemptBreakthrough { .. }
    ) || matches!(command, Command::AbodeOp { op, .. } if op.trim() == "formation_build");
    if full_season_autostep {
        let used = ctx
            .db
            .people
            .get(player_pid)
            .and_then(|p| p.season_time_used)
            .unwrap_or(ctx.session.season_time_used);
        if used > 1e-6 {
            return Some(err(
                "season_time_exhausted",
                "This takes a full season, and this season is already partly spent.",
            ));
        }
    }
    None
}

/// Modal precedence guard (`RC15-5A-01`, `RC15-5A-03`, `RC16-5A-01`). A closer passes when no
/// strictly higher-priority modal is open (`Event` and `Mercy` never block each other's closers,
/// so coexisting modals always drain); other commands are refused by the highest blocking modal.
fn modal_guard(command: &Command, class: GuardClass, open: &[ModalKind]) -> Option<Reply> {
    if let Some(kind) = closer_modal_kind(command)
        && open.contains(&kind)
    {
        return open
            .iter()
            .copied()
            .find(|&k| k < kind && !(k == ModalKind::Event && kind == ModalKind::Mercy))
            .map(modal_refusal);
    }
    // A closer whose modal is not open (e.g. `WayGlimpse` opening a fresh glimpse) is an ordinary
    // season-spending action and must never open a competing modal.
    let class = if class == GuardClass::ModalCloser {
        GuardClass::SeasonSpending
    } else {
        class
    };
    open.iter()
        .copied()
        .find(|&k| match k {
            ModalKind::LifeOver
            | ModalKind::Perk
            | ModalKind::WayGlimpse
            | ModalKind::TribulationReward => true,
            ModalKind::Event => class == GuardClass::SeasonSpending,
            ModalKind::Mercy => matches!(class, GuardClass::SeasonSpending | GuardClass::FightPrep),
        })
        .map(modal_refusal)
}
