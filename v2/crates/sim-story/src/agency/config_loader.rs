//! Data-driven configuration loaders for `npc_agency.json`, `npc_emergent_arcs.json`,
//! and `dynamic_ages.json`.

use sim_data::{DataVal, GameData};

use crate::agency::AgencyConfig;
use crate::agency::ambition::{AmbitionDef, default_ambitions};
use crate::agency::dynamic_ages::DynamicAgesConfig;
use crate::agency::tier_cadence::{
    DEFAULT_CADENCES, DEFAULT_DEMOTE_IDLE_SEASONS, DEFAULT_UPSET_THRESHOLD,
};
use crate::agency::travel::DEFAULT_MAX_TRAVEL_SEASONS;

/// Builds an [`AgencyConfig`] directly from `gd.npc_agency` and `gd.npc_emergent_arcs`.
#[must_use]
pub fn agency_config_from_game_data(gd: &GameData) -> AgencyConfig {
    let mut cfg = AgencyConfig::default();
    let ag = &gd.npc_agency.config;
    if let Some(cad_map) = ag.get(&"tier_cadence".to_owned()).and_then(DataVal::as_map) {
        for (i, slot) in cfg.cadences.iter_mut().enumerate() {
            let k = i.to_string();
            if let Some(v) = cad_map.get(&k).and_then(DataVal::as_i64) {
                *slot = v.max(1);
            }
        }
    }
    if let Some(v) = ag
        .get(&"demote_idle_seasons".to_owned())
        .and_then(DataVal::as_i64)
    {
        cfg.demote_idle_seasons = v.max(1);
    }
    if let Some(v) = ag
        .get(&"upset_chance_threshold".to_owned())
        .and_then(DataVal::as_f64)
    {
        cfg.upset_threshold = v.clamp(0.05, 0.95);
    }
    if let Some(v) = ag
        .get(&"max_npc_travel_seasons".to_owned())
        .and_then(DataVal::as_i64)
    {
        cfg.max_travel_seasons = v.max(1);
    }
    if let Some(v) = ag
        .get(&"max_coloc_encounters_per_place".to_owned())
        .and_then(DataVal::as_i64)
    {
        cfg.max_encounters_per_season = (v.max(1) as usize) * 4;
    }
    if let Some(v) = gd
        .npc_emergent_arcs
        .config
        .get(&"arc_hard_max".to_owned())
        .and_then(DataVal::as_i64)
    {
        cfg.arc_hard_max = v.clamp(1, 256) as usize;
    }
    if !gd.npc_agency.ambitions.is_empty() {
        let mut parsed = Vec::with_capacity(gd.npc_agency.ambitions.len());
        for amb in &gd.npc_agency.ambitions {
            let Some(id) = amb.get("id").and_then(DataVal::as_str) else {
                continue;
            };
            let base_weight = amb
                .get("base_weight")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.5);
            let realm_min = amb.get("realm_min").and_then(DataVal::as_i64).unwrap_or(0);
            let realm_max = amb.get("realm_max").and_then(DataVal::as_i64).unwrap_or(4);
            let mut tier_gates = [1.0, 1.0, 1.0];
            if let Some(tg) = amb.get("tier_gates").and_then(DataVal::as_map) {
                for (i, slot) in tier_gates.iter_mut().enumerate() {
                    if let Some(g) = tg.get(&i.to_string()).and_then(DataVal::as_f64) {
                        *slot = g.max(0.0);
                    }
                }
            }
            parsed.push(AmbitionDef {
                id: id.to_owned(),
                base_weight,
                realm_min,
                realm_max,
                tier_gates,
                requires_travel: amb
                    .get("requires_travel")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false),
                is_relocation: amb
                    .get("is_relocation")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false),
            });
        }
        if !parsed.is_empty() {
            cfg.ambitions = parsed;
        }
    }
    if cfg.cadences == [0; 3] {
        cfg.cadences = DEFAULT_CADENCES;
    }
    if cfg.demote_idle_seasons <= 0 {
        cfg.demote_idle_seasons = DEFAULT_DEMOTE_IDLE_SEASONS;
    }
    if cfg.upset_threshold <= 0.0 {
        cfg.upset_threshold = DEFAULT_UPSET_THRESHOLD;
    }
    if cfg.max_travel_seasons <= 0 {
        cfg.max_travel_seasons = DEFAULT_MAX_TRAVEL_SEASONS;
    }
    if cfg.ambitions.is_empty() {
        cfg.ambitions = default_ambitions();
    }
    cfg
}

/// Builds a [`DynamicAgesConfig`] directly from `gd.dynamic_ages.config`.
#[must_use]
pub fn dynamic_ages_config_from_game_data(gd: &GameData) -> DynamicAgesConfig {
    let mut cfg = DynamicAgesConfig::default();
    let m = &gd.dynamic_ages.config;
    let i_of = |k: &str| m.get(&k.to_owned()).and_then(DataVal::as_i64);
    let f_of = |k: &str| m.get(&k.to_owned()).and_then(DataVal::as_f64);
    if let Some(v) = i_of("era_min_years") {
        cfg.era_min_years = v as i32;
    }
    if let Some(v) = i_of("era_soft_min_years") {
        cfg.era_soft_min_years = v as i32;
    }
    if let Some(v) = i_of("era_max_years") {
        cfg.era_max_years = v as i32;
    }
    if let Some(v) = f_of("era_margin_hi") {
        cfg.era_margin_hi = v;
    }
    if let Some(v) = f_of("era_margin_lo") {
        cfg.era_margin_lo = v;
    }
    if let Some(v) = f_of("era_score_floor") {
        cfg.era_score_floor = v;
    }
    if let Some(v) = f_of("era_repeat_penalty") {
        cfg.era_repeat_penalty = v;
    }
    if let Some(v) = f_of("era_modifier_cap") {
        cfg.era_modifier_cap = v;
    }
    if let Some(v) = i_of("great_power_slots") {
        cfg.great_power_slots = v.max(1) as usize;
    }
    if let Some(v) = i_of("great_sect_global_cap") {
        cfg.great_sect_global_cap = v.max(1) as usize;
    }
    if let Some(v) = f_of("promote_score_floor") {
        cfg.promote_score_floor = v;
    }
    if let Some(v) = i_of("promote_min_members") {
        cfg.promote_min_members = v.max(1) as usize;
    }
    if let Some(v) = i_of("promote_sustain_years") {
        cfg.promote_sustain_years = v.max(1) as u32;
    }
    if let Some(v) = f_of("demote_score_ratio") {
        cfg.demote_score_ratio = v;
    }
    if let Some(v) = i_of("demote_min_members") {
        cfg.demote_min_members = v.max(1) as usize;
    }
    if let Some(v) = i_of("demote_sustain_years") {
        cfg.demote_sustain_years = v.max(1) as u32;
    }
    if let Some(v) = f_of("hegemony_ratio_threshold") {
        cfg.hegemony_ratio_threshold = v;
    }
    if let Some(v) = f_of("coalition_friction_slope") {
        cfg.coalition_friction_slope = v;
    }
    if let Some(v) = i_of("coalition_friction_cap") {
        cfg.coalition_friction_cap = v.max(0);
    }
    if let Some(v) = f_of("coalition_pact_bonus") {
        cfg.coalition_pact_bonus = v;
    }
    if let Some(v) = f_of("ruin_delve_cap") {
        cfg.ruin_delve_cap = v;
    }
    if let Some(v) = f_of("ruin_pool_salvage_cap") {
        cfg.ruin_pool_salvage_cap = v;
    }
    if let Some(v) = i_of("annual_series_recent_annual_years") {
        cfg.annual_series_recent_years = v.max(1) as usize;
    }
    if let Some(v) = i_of("annual_series_max_points") {
        cfg.annual_series_max_points = v.max(1) as usize;
    }
    if let Some(v) = f_of("gdp_baseline") {
        cfg.gdp_baseline = v.max(1.0);
    }
    if let Some(v) = f_of("auc_baseline") {
        cfg.auc_baseline = v.max(1.0);
    }
    cfg
}

impl AgencyConfig {
    /// Builds an [`AgencyConfig`] from `gd.npc_agency` and `gd.npc_emergent_arcs`.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        agency_config_from_game_data(gd)
    }
}

impl DynamicAgesConfig {
    /// Builds a [`DynamicAgesConfig`] from `gd.dynamic_ages`.
    #[must_use]
    pub fn from_game_data(gd: &GameData) -> Self {
        dynamic_ages_config_from_game_data(gd)
    }
}
