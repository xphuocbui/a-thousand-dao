//! Conversion helpers between `sim_api::FrontendBlock` and `sim_state::FrontendState`.

use serde_json::{Value, json};
use sim_api::{
    AutoPauseConfig, FocusBaselineDto, FrontendBlock, OutlinerPinDto, TravelerFilter, TravelerScope,
};
use sim_state::{AutoPauseState, FrontendState};

/// Maximum number of pinned outliner items persisted in the ADR-0007 frontend block.
pub const OUTLINER_PINS_MAX: usize = 12;

/// Valid risk-band tokens for `focus_baselines` (matching v1 `game_session.gd:898`).
const VALID_RISK_BANDS: &[&str] = &["none", "low", "medium", "high", "can_kill"];

/// Canonical allowed map lenses covering v1 oracle (`game_session.gd:55-67`), `apps/web`
/// (`map_palettes.ts`), and Contract #6 slugs.
const ALLOWED_MAP_LENSES: &[&str] = &[
    // v1 oracle FRONTEND_MAP_LENSES
    "sect_realms",
    "live_dramas",
    "titans_relics",
    "legacy_ruins",
    "terrain",
    "development",
    "goods",
    "diplomatic_war",
    "market_auctions",
    "qi_danger",
    // apps/web MAP_LENSES
    "geography",
    "qi_density",
    "population",
    "tax_base",
    "great_projects",
    "danger_beasts",
    "trade_routes",
    "diplomatic",
    // Contract #6 canonical aliases
    "wars",
    "trade",
    "danger",
    "sects",
    "biomes",
    "calamity",
];

fn is_valid_risk_band(band: &str) -> bool {
    VALID_RISK_BANDS.contains(&band)
}

/// Converts persisted `sim_state::FrontendState` into wire `sim_api::FrontendBlock`.
#[must_use]
pub fn frontend_state_to_block(state: &FrontendState) -> FrontendBlock {
    let default = FrontendBlock::default();
    let mut outliner_pins = Vec::new();
    let mut outliner_pins_structured = Vec::new();
    for v in &state.outliner_pins {
        if outliner_pins.len() >= OUTLINER_PINS_MAX {
            break;
        }
        match v {
            Value::String(s) => outliner_pins.push(s.clone()),
            Value::Object(obj) => {
                let id = obj
                    .get("id")
                    .or_else(|| obj.get("pid"))
                    .or_else(|| obj.get("person_id"))
                    .and_then(Value::as_str)
                    .unwrap_or("");
                let kind = obj.get("kind").and_then(Value::as_str).unwrap_or("person");
                if !id.is_empty() {
                    outliner_pins.push(id.to_owned());
                    outliner_pins_structured.push(OutlinerPinDto {
                        kind: kind.to_owned(),
                        id: id.to_owned(),
                    });
                }
            }
            _ => {}
        }
    }
    let mut focus_baselines = std::collections::BTreeMap::new();
    let mut focus_baselines_structured = std::collections::BTreeMap::new();
    for (k, v) in state.focus_baselines.iter() {
        match v {
            Value::String(s) if is_valid_risk_band(s) => {
                focus_baselines.insert(k.clone(), s.clone());
            }
            Value::Object(obj) => {
                let band = obj.get("risk_band").and_then(Value::as_str).unwrap_or("");
                if is_valid_risk_band(band) {
                    focus_baselines.insert(k.clone(), band.to_owned());
                    focus_baselines_structured.insert(
                        k.clone(),
                        FocusBaselineDto {
                            risk_band: band.to_owned(),
                        },
                    );
                }
            }
            _ => {}
        }
    }
    let first_steps_done: Vec<String> = state
        .first_steps_done
        .iter()
        .filter(|&(_, &v)| v)
        .map(|(k, _)| k.clone())
        .collect();
    let parse_scope = |key: &str, fallback: TravelerScope| -> TravelerScope {
        match state.map_traveler_filter.get(key).map(String::as_str) {
            Some("off") => TravelerScope::Off,
            Some("watched") => TravelerScope::Watched,
            Some("all") => TravelerScope::All,
            Some("arc_leads") => TravelerScope::ArcLeads,
            Some("elites") => TravelerScope::Elites,
            _ => fallback,
        }
    };
    let ap = &state.observer_auto_pause;
    FrontendBlock {
        outliner_pins,
        focus_baselines,
        outliner_pins_structured,
        focus_baselines_structured,
        first_steps_dismissed: state.first_steps_dismissed,
        first_steps_done,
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
        last_seen_news_id: state
            .last_seen_news_id
            .clone()
            .filter(|s| !s.trim().is_empty()),
    }
}

/// Converts wire `sim_api::FrontendBlock` into persisted `sim_state::FrontendState`.
#[must_use]
pub fn frontend_block_to_state(block: &FrontendBlock) -> FrontendState {
    let mut outliner_pins = Vec::with_capacity(
        (block.outliner_pins_structured.len() + block.outliner_pins.len()).min(OUTLINER_PINS_MAX),
    );
    let mut seen_ids = std::collections::BTreeSet::new();
    let allow_ids: Option<std::collections::BTreeSet<&str>> =
        if !block.outliner_pins.is_empty() && !block.outliner_pins_structured.is_empty() {
            Some(block.outliner_pins.iter().map(String::as_str).collect())
        } else {
            None
        };
    for pin in &block.outliner_pins_structured {
        if outliner_pins.len() >= OUTLINER_PINS_MAX {
            break;
        }
        if !pin.id.is_empty()
            && allow_ids
                .as_ref()
                .is_none_or(|set| set.contains(pin.id.as_str()))
            && seen_ids.insert(pin.id.clone())
        {
            outliner_pins.push(json!({"kind": pin.kind, "id": pin.id}));
        }
    }
    for id in &block.outliner_pins {
        if outliner_pins.len() >= OUTLINER_PINS_MAX {
            break;
        }
        if !id.is_empty() && seen_ids.insert(id.clone()) {
            outliner_pins.push(Value::String(id.clone()));
        }
    }
    outliner_pins.truncate(OUTLINER_PINS_MAX);

    // RC14-5A-48 (`IC-W14-M1-02`): `focus_baselines_structured` overwrites `focus_baselines`
    // on matching keys (matching `sim-api/src/frontend_block.rs:149-150`).
    let mut focus_baselines = sim_core::OrdMap::new();
    for (k, v) in &block.focus_baselines {
        if is_valid_risk_band(v) {
            focus_baselines.insert(k.clone(), Value::String(v.clone()));
        }
    }
    for (k, dto) in &block.focus_baselines_structured {
        if is_valid_risk_band(&dto.risk_band) {
            focus_baselines.insert(k.clone(), json!({"risk_band": dto.risk_band}));
        }
    }
    let mut first_steps_done = sim_core::OrdMap::new();
    for key in &block.first_steps_done {
        if !key.is_empty() {
            first_steps_done.insert(key.clone(), true);
        }
    }
    let scope_str = |s: TravelerScope| -> String {
        match s {
            TravelerScope::Off => "off".to_owned(),
            TravelerScope::Watched => "watched".to_owned(),
            TravelerScope::All => "all".to_owned(),
            TravelerScope::ArcLeads => "arc_leads".to_owned(),
            TravelerScope::Elites => "elites".to_owned(),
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
    // RC5A-P1-24: v1 FRONTEND_OBSERVER_SPEEDS = ["1x", "4x", "10x"] (reject/normalize "2x").
    let speed = match block.observer_last_run_speed.as_str() {
        "1x" | "4x" | "10x" => block.observer_last_run_speed.clone(),
        _ => "1x".to_owned(),
    };
    let preset = match ap.preset.as_str() {
        "quiet" | "story" | "everything" | "custom" => ap.preset.clone(),
        _ => "story".to_owned(),
    };
    let raw_lens = block.observer_map_lens.trim();
    let observer_map_lens = if ALLOWED_MAP_LENSES.contains(&raw_lens) {
        raw_lens.to_owned()
    } else {
        "sect_realms".to_owned()
    };
    // RC5A-P1-24: Never clobber explicit boolean trigger overrides on `"quiet"` preset.
    let (era_shift, great_power_shift, watched_betrayal, watched_milestone) = (
        ap.era_shift,
        ap.great_power_shift,
        ap.watched_betrayal,
        ap.watched_milestone,
    );
    FrontendState {
        outliner_pins,
        focus_baselines,
        once_per_bottleneck: block.once_per_bottleneck,
        once_per_lifespan: block.once_per_lifespan,
        observer_last_run_speed: speed,
        observer_auto_pause: AutoPauseState {
            watched_npc_death: ap.watched_npc_death,
            watched_npc_duel: ap.watched_npc_duel,
            world_realm_ascension_hoa_than_plus: ap.world_realm_ascension_hoa_than_plus,
            watched_sect_war_or_treaty: ap.watched_sect_war_or_treaty,
            watched_sect_succession_or_rebellion: ap.watched_sect_succession_or_rebellion,
            world_catastrophe_or_cycle: ap.world_catastrophe_or_cycle,
            watched_betrayal,
            watched_npc_arc_climax: ap.watched_npc_arc_climax,
            watched_milestone,
            watched_npc_realm_breakthrough: ap.watched_npc_realm_breakthrough,
            watched_npc_major_bond: ap.watched_npc_major_bond,
            watched_arc_stage_advance: ap.watched_arc_stage_advance,
            world_artifact_forged_or_claimed: ap.world_artifact_forged_or_claimed,
            world_era_change: ap.world_era_change,
            run_until_target_reached: ap.run_until_target_reached,
            era_shift,
            great_power_shift,
            preset,
            spoiler_safe_duels: ap.spoiler_safe_duels,
        },
        observer_drawer_open: block.observer_drawer_open,
        map_traveler_filter,
        observer_map_lens,
        first_steps_dismissed: block.first_steps_dismissed,
        first_steps_done,
        worldgen_news_floor_id: None,
        last_seen_news_id: block
            .last_seen_news_id
            .clone()
            .filter(|s| !s.trim().is_empty()),
    }
}

/// Converts `block` while preserving existing dict pins/baselines when a legacy client omits
/// the structured fields. Explicit `first_steps_*` values are respected (reversible).
#[must_use]
pub fn merge_frontend_block(block: &FrontendBlock, existing: &FrontendState) -> FrontendState {
    let mut next = frontend_block_to_state(block);
    // RC5A-P1-24: Prevent dual-field resurrection when a client clears the last pin or baseline
    // in the flat list/map while leaving the mirrored structured collection unchanged.
    let existing_pin_ids: Vec<&str> = existing
        .outliner_pins
        .iter()
        .filter_map(|v| {
            v.as_str().or_else(|| {
                v.as_object().and_then(|o| {
                    o.get("id")
                        .or_else(|| o.get("pid"))
                        .or_else(|| o.get("person_id"))
                        .and_then(Value::as_str)
                })
            })
        })
        .collect();
    if !existing_pin_ids.is_empty() && block.outliner_pins.is_empty() {
        let struct_ids: Vec<&str> = block
            .outliner_pins_structured
            .iter()
            .map(|p| p.id.as_str())
            .collect();
        if struct_ids == existing_pin_ids {
            next.outliner_pins.clear();
        }
    }
    // RC15-5A-65: an empty raw map alongside a populated structured map is the normal wire shape;
    // keep the structured baselines (merged over the stored objects below) instead of wiping them.
    if block.outliner_pins_structured.is_empty() && !block.outliner_pins.is_empty() {
        let mut by_id = std::collections::BTreeMap::new();
        for v in &existing.outliner_pins {
            if let Some(obj) = v.as_object()
                && let Some(id) = obj
                    .get("id")
                    .or_else(|| obj.get("pid"))
                    .or_else(|| obj.get("person_id"))
                    .and_then(Value::as_str)
            {
                by_id.insert(id.to_owned(), v.clone());
            }
        }
        for slot in &mut next.outliner_pins {
            if let Some(id) = slot.as_str()
                && let Some(orig) = by_id.get(id)
            {
                *slot = orig.clone();
            }
        }
    }
    if !next.focus_baselines.is_empty() {
        for (k, v) in next.focus_baselines.iter_mut() {
            let new_band = v
                .as_str()
                .or_else(|| v.get("risk_band").and_then(Value::as_str))
                .map(str::to_owned);
            if let Some(orig) = existing.focus_baselines.get(k)
                && orig.is_object()
                && let Some(new_band) = new_band
            {
                let mut merged = orig.clone();
                if let Some(obj) = merged.as_object_mut()
                    && is_valid_risk_band(&new_band)
                {
                    obj.insert("risk_band".to_owned(), Value::String(new_band));
                }
                *v = merged;
            }
        }
    }
    // RC-W5AR6-03: preserve immutable Turn-1 worldgen news floor and keep last-seen cursor
    // when an unrelated frontend update omits it.
    next.worldgen_news_floor_id = existing.worldgen_news_floor_id.clone();
    next.last_seen_news_id = block
        .last_seen_news_id
        .clone()
        .filter(|s| !s.trim().is_empty())
        .or_else(|| existing.last_seen_news_id.clone());
    next
}
