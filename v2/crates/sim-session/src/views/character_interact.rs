//! Read-only `CharacterInteractDto` builder for `CharacterView` (`T-065`), delegating
//! all 37-verb prevalidation cleanly to `sim_story::interaction::preview_npc_interaction`.

use sim_api::{CharacterInteractDto, InteractFlagDto, InteractOpenLoanDto, InteractVerbDto};
use sim_core::PersonId;
use sim_data::{GameData, PersonRecord};
use sim_state::{SessionState, WorldDb};
use sim_story::interaction::{InteractPreviewReq, preview_npc_interaction};

use crate::views::resolve_abs_season;

/// Builds [`CharacterInteractDto`] when inspecting a living non-beast NPC in Mortal mode (`T-065`).
///
/// Returns `None` for self-inspection, Observer mode, dead NPCs, beasts, or when `GameData`
/// lacks loaded interaction verbs.
#[must_use]
pub(super) fn build_character_interact(
    person: &PersonRecord,
    session: &SessionState,
    observer_mode: bool,
    db: &WorldDb,
    gd: &GameData,
    locale: &str,
) -> Option<CharacterInteractDto> {
    if observer_mode
        || person.is_player
        || !person.alive
        || person.is_beast
        || session.player_id.is_empty()
        || gd.npc_interactions.verbs.is_empty()
    {
        return None;
    }
    let actor_id = session.player_id.parse::<PersonId>().ok()?;
    let npc_id = person.id.parse::<PersonId>().ok()?;
    if actor_id == npc_id {
        return None;
    }
    let abs_season = resolve_abs_season(session, db);
    let year = session.year.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32;
    let prev = preview_npc_interaction(&InteractPreviewReq {
        db,
        gd,
        actor_id,
        npc_id,
        year,
        abs_season,
        season_time_used: session.season_time_used,
        locale,
    })?;

    let actor_rec = db.people.get(actor_id);
    let power_of = |rec: &PersonRecord| {
        db.ratings
            .get(&rec.id)
            .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)).or(r.prev))
            .map(|raw| sim_rules::cultivation::ladder::rating_power_number(gd, raw) as f64)
            .or(rec.power)
    };
    let realm_gap_omen = actor_rec.map(|actor| {
        let ironman_lethal =
            crate::views::lifecycle::lifecycle_achievements::lifecycle_one_life::is_ironman_one_life_intact(
                actor, session, db,
            );
        crate::views::lifecycle::lifecycle_achievements::lifecycle_one_life::compute_realm_gap_omen(
            actor.realm_index,
            person.realm_index,
            power_of(actor),
            power_of(person),
            ironman_lethal,
            crate::views::Lang::of(locale),
        )
    });

    Some(CharacterInteractDto {
        npc_id: prev.npc_id,
        met: prev.met,
        here: prev.here,
        attitude: prev.attitude.clamp(-100, 100) as i32,
        attitude_band: prev.attitude_band,
        interactions_used: prev.interactions_used,
        interactions_max: prev.interactions_max,
        season_time_used: prev.season_time_used,
        season_time_left: prev.season_time_left,
        pending_event_blocks: prev.pending_event_blocks,
        player_stones: prev.player_stones,
        npc_stones: prev.npc_stones,
        haggled_this_season: prev.haggled_this_season,
        flags: prev
            .flags
            .into_iter()
            .map(|f| InteractFlagDto {
                key: f.key,
                label: f.label,
                expires_season: f
                    .expires_season
                    .map(|e| e.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32),
            })
            .collect(),
        open_loans: prev
            .open_loans
            .into_iter()
            .map(|l| InteractOpenLoanDto {
                loan_id: l.loan_id,
                amount_lt: l.amount_lt,
                status: l.status,
                due_season: l.due_season.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
                seasons_left: l
                    .seasons_left
                    .clamp(i64::from(i32::MIN), i64::from(i32::MAX))
                    as i32,
            })
            .collect(),
        callable_favours: prev.callable_favours,
        can_call_sworn_help: prev.can_call_sworn_help,
        sworn_help_reason: prev.sworn_help_reason,
        sworn_help_expected_lt: prev.sworn_help_expected_lt,
        can_co_reside_dao_lu: prev.can_co_reside_dao_lu,
        verbs: prev
            .verbs
            .into_iter()
            .map(|v| InteractVerbDto {
                id: v.id,
                name: v.name,
                group: v.group,
                visible: v.visible,
                enabled: v.enabled,
                disabled_reason: v.disabled_reason,
                cooldown_left: v.cooldown_left,
                time_cost: v.time_cost,
                bypass_season_limit: v.bypass_season_limit,
                always_accept: v.always_accept,
                confirm: v.confirm,
                param_kind: v.param_kind,
                trait_hook: v.trait_hook,
                accept_score: v.accept_score,
                likely_accept: v.likely_accept,
                f7_tam_ma_warning: v.f7_tam_ma_warning,
                loan_max_lt: v.loan_max_lt,
                wager_max_lt: v.wager_max_lt,
                options: v.options,
            })
            .collect(),
        realm_gap_omen,
    })
}
