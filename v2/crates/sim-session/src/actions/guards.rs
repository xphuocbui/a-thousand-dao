//! Centralized action guard: life/observer gates, modal precedence, and full-season stacking
//! (`RC14-5A-01`, `RC15-5A-01`, `RC15-5A-03`, `RC15-5A-21`).

use sim_api::{Command, Reply};
use sim_state::SessionState;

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

/// Canonical open-modal kinds in v1 precedence order (`game_session.gd:1075-1093`, `RC15-5A-01`).
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
enum ModalKind {
    Perk,
    WayGlimpse,
    TribulationReward,
    Mercy,
    Event,
}

/// Returns the modal a closer command resolves, if `command` is a modal closer.
const fn closer_modal_kind(command: &Command) -> Option<ModalKind> {
    match command {
        Command::CommitPerk { .. } => Some(ModalKind::Perk),
        Command::WayApply { .. } | Command::WayGlimpse { .. } => Some(ModalKind::WayGlimpse),
        Command::ChooseTribulationReward { .. } => Some(ModalKind::TribulationReward),
        Command::ChooseMercy { .. } => Some(ModalKind::Mercy),
        Command::ResolveEventChoice { .. } => Some(ModalKind::Event),
        _ => None,
    }
}

/// Lists every currently open modal kind in precedence order.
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
    if has_pending_value(&session.pending_mercy) {
        out.push(ModalKind::Mercy);
    }
    if crate::actions::story::has_real_pending_event(&session.pending_event) {
        out.push(ModalKind::Event);
    }
    out
}

/// Wire refusal for an open modal blocking another command.
fn modal_refusal(kind: ModalKind) -> Reply {
    match kind {
        ModalKind::Perk => err("perk_pick_waiting", "Claim your pending perk first."),
        ModalKind::WayGlimpse => err(
            "way_glimpse_waiting",
            "Resolve your pending Way glimpse first.",
        ),
        ModalKind::TribulationReward => err(
            "tribulation_reward_waiting",
            "Claim your tribulation reward first.",
        ),
        ModalKind::Mercy => err("mercy_waiting", "Choose mercy outcome first."),
        ModalKind::Event => err("event_waiting", "event_waiting"),
    }
}

fn command_guard_class(command: &Command) -> GuardClass {
    match command {
        Command::SetObserverMode { .. }
        | Command::ObserverWatch { .. }
        | Command::ObserverPinReplay { .. }
        | Command::SetStorytellerRules { .. }
        | Command::SetRetreatWakePrefs { .. } => GuardClass::Bypass,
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
        | Command::LearnManual { .. }
        | Command::DiscardBoundArtifact { .. } => GuardClass::ZeroTimeLoadout,
        // RC15-5A-03: live dispatcher op names (v1 `_guard(false)`); `take_residence` and
        // `apply_plant_plan` spend time / mutate and stay `SeasonSpending`.
        Command::AbodeOp { op, .. }
            if matches!(
                op.trim(),
                "abode_sleep" | "harvest_and_replant" | "set_work_order"
            ) =>
        {
            GuardClass::ZeroTimeLoadout
        }
        Command::CraftAction { action, .. } if matches!(action.trim(), "plant" | "harvest") => {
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
        Command::TalismanOp { op, .. }
            if matches!(
                op.trim(),
                "slot_phu_bao"
                    | "unslot_talisman"
                    | "set_phu_bao_safety_latch"
                    | "set_phu_bao_blind_auto_arm"
                    | "toggle_utility_talisman"
                    | "clear_slot"
            ) =>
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

/// Modal precedence guard (`RC15-5A-01`, `RC15-5A-03`). A closer passes when no strictly
/// higher-priority modal is open (`Mercy` and `Event` never block each other's closers, so
/// coexisting modals always drain); other commands are refused by the highest blocking modal.
fn modal_guard(command: &Command, class: GuardClass, open: &[ModalKind]) -> Option<Reply> {
    if let Some(kind) = closer_modal_kind(command)
        && open.contains(&kind)
    {
        return open
            .iter()
            .copied()
            .find(|&k| k < kind && !(k == ModalKind::Mercy && kind == ModalKind::Event))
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
            ModalKind::Perk | ModalKind::WayGlimpse | ModalKind::TribulationReward => true,
            ModalKind::Event => class == GuardClass::SeasonSpending,
            ModalKind::Mercy => matches!(class, GuardClass::SeasonSpending | GuardClass::FightPrep),
        })
        .map(modal_refusal)
}
