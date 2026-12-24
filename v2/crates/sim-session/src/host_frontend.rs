//! Conversion helpers between `sim_api::FrontendBlock` and `sim_state::FrontendState`.

use serde_json::Value;
use sim_api::{AutoPauseConfig, FrontendBlock, TravelerFilter, TravelerScope};
use sim_state::{AutoPauseState, FrontendState};

/// Converts persisted `sim_state::FrontendState` into wire `sim_api::FrontendBlock`.
#[must_use]
pub fn frontend_state_to_block(state: &FrontendState) -> FrontendBlock {
    let default = FrontendBlock::default();
    let outliner_pins = state
        .outliner_pins
        .iter()
        .filter_map(|v| v.as_str().map(str::to_owned))
        .collect();
    let mut focus_baselines = std::collections::BTreeMap::new();
    for (k, v) in state.focus_baselines.iter() {
        let mapped = match v {
            Value::String(s) => s.clone(),
            other => other.to_string(),
        };
        focus_baselines.insert(k.clone(), mapped);
    }
    let parse_scope = |key: &str, fallback: TravelerScope| -> TravelerScope {
        match state
            .map_traveler_filter
            .get(&key.to_owned())
            .map(String::as_str)
        {
            Some("off") => TravelerScope::Off,
            Some("watched") => TravelerScope::Watched,
            Some("all") => TravelerScope::All,
            _ => fallback,
        }
    };
    let ap = &state.observer_auto_pause;
    FrontendBlock {
        outliner_pins,
        focus_baselines,
        once_per_bottleneck: state.once_per_bottleneck,
        once_per_lifespan: state.once_per_lifespan,
        observer_last_run_speed: if state.observer_last_run_speed.is_empty() {
            default.observer_last_run_speed
        } else {
            state.observer_last_run_speed.clone()
        },
        observer_auto_pause: AutoPauseConfig {
            watched_npc_death: ap.watched_npc_death,
            watched_npc_duel: ap.watched_npc_duel,
            world_realm_ascension_hoa_than_plus: ap.world_realm_ascension_hoa_than_plus,
            watched_sect_war_or_treaty: ap.watched_sect_war_or_treaty,
            watched_sect_succession_or_rebellion: ap.watched_sect_succession_or_rebellion,
            world_catastrophe_or_cycle: ap.world_catastrophe_or_cycle,
            watched_betrayal: ap.watched_betrayal,
            watched_npc_arc_climax: ap.watched_npc_arc_climax,
            watched_milestone: ap.watched_milestone,
            watched_npc_realm_breakthrough: ap.watched_npc_realm_breakthrough,
            watched_npc_major_bond: ap.watched_npc_major_bond,
            watched_arc_stage_advance: ap.watched_arc_stage_advance,
            world_artifact_forged_or_claimed: ap.world_artifact_forged_or_claimed,
            world_era_change: ap.world_era_change,
            run_until_target_reached: ap.run_until_target_reached,
            era_shift: ap.era_shift,
            great_power_shift: ap.great_power_shift,
            preset: if ap.preset.is_empty() {
                default.observer_auto_pause.preset
            } else {
                ap.preset.clone()
            },
            spoiler_safe_duels: ap.spoiler_safe_duels,
        },
        observer_drawer_open: state.observer_drawer_open,
        map_traveler_filter: TravelerFilter {
            mortal: parse_scope("mortal", default.map_traveler_filter.mortal),
            observer: parse_scope("observer", default.map_traveler_filter.observer),
        },
        observer_map_lens: if state.observer_map_lens.is_empty() {
            default.observer_map_lens
        } else {
            state.observer_map_lens.clone()
        },
    }
}

/// Converts wire `sim_api::FrontendBlock` into persisted `sim_state::FrontendState`.
#[must_use]
pub fn frontend_block_to_state(block: &FrontendBlock) -> FrontendState {
    let outliner_pins = block
        .outliner_pins
        .iter()
        .cloned()
        .map(Value::String)
        .collect();
    let mut focus_baselines = sim_core::OrdMap::new();
    for (k, v) in &block.focus_baselines {
        focus_baselines.insert(k.clone(), Value::String(v.clone()));
    }
    let scope_str = |s: TravelerScope| -> String {
        match s {
            TravelerScope::Off => "off".to_owned(),
            TravelerScope::Watched => "watched".to_owned(),
            TravelerScope::All => "all".to_owned(),
        }
    };
    let mut map_traveler_filter = sim_core::OrdMap::new();
    map_traveler_filter.insert(
        "mortal".to_owned(),
        scope_str(block.map_traveler_filter.mortal),
    );
    map_traveler_filter.insert(
        "observer".to_owned(),
        scope_str(block.map_traveler_filter.observer),
    );
    let ap = &block.observer_auto_pause;
    FrontendState {
        outliner_pins,
        focus_baselines,
        once_per_bottleneck: block.once_per_bottleneck,
        once_per_lifespan: block.once_per_lifespan,
        observer_last_run_speed: block.observer_last_run_speed.clone(),
        observer_auto_pause: AutoPauseState {
            watched_npc_death: ap.watched_npc_death,
            watched_npc_duel: ap.watched_npc_duel,
            world_realm_ascension_hoa_than_plus: ap.world_realm_ascension_hoa_than_plus,
            watched_sect_war_or_treaty: ap.watched_sect_war_or_treaty,
            watched_sect_succession_or_rebellion: ap.watched_sect_succession_or_rebellion,
            world_catastrophe_or_cycle: ap.world_catastrophe_or_cycle,
            watched_betrayal: ap.watched_betrayal,
            watched_npc_arc_climax: ap.watched_npc_arc_climax,
            watched_milestone: ap.watched_milestone,
            watched_npc_realm_breakthrough: ap.watched_npc_realm_breakthrough,
            watched_npc_major_bond: ap.watched_npc_major_bond,
            watched_arc_stage_advance: ap.watched_arc_stage_advance,
            world_artifact_forged_or_claimed: ap.world_artifact_forged_or_claimed,
            world_era_change: ap.world_era_change,
            run_until_target_reached: ap.run_until_target_reached,
            era_shift: ap.era_shift,
            great_power_shift: ap.great_power_shift,
            preset: ap.preset.clone(),
            spoiler_safe_duels: ap.spoiler_safe_duels,
        },
        observer_drawer_open: block.observer_drawer_open,
        map_traveler_filter,
        observer_map_lens: block.observer_map_lens.clone(),
        ..FrontendState::default()
    }
}
