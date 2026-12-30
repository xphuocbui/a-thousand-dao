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
    if let Some(cad_map) = ag.get("tier_cadence").and_then(DataVal::as_map) {
        for (i, slot) in cfg.cadences.iter_mut().enumerate() {
            let k = i.to_string();
            if let Some(v) = cad_map.get(&k).and_then(DataVal::as_i64) {
                *slot = v.max(1);
            }
        }
    }
    if let Some(v) = ag.get("demote_idle_seasons").and_then(DataVal::as_i64) {
        cfg.demote_idle_seasons = v.max(1);
    }
    if let Some(v) = ag.get("upset_chance_threshold").and_then(DataVal::as_f64) {
        cfg.upset_threshold = v.clamp(0.05, 0.95);
    }
    if let Some(v) = ag.get("max_npc_travel_seasons").and_then(DataVal::as_i64) {
        cfg.max_travel_seasons = v.max(1);
    }
    if let Some(v) = ag.get("max_coloc_shortlist").and_then(DataVal::as_i64) {
        cfg.max_coloc_shortlist = v.max(1) as usize;
    }
    if let Some(v) = ag
        .get("max_coloc_encounters_per_place")
        .and_then(DataVal::as_i64)
    {
        cfg.max_coloc_per_place = v.max(1) as usize;
    }
    // `RC4B-P3-10`: do not artificially clamp global seasonal encounters to `per_place * 4` (`12`)
    // when `npc_agency.json` omits `max_coloc_encounters_per_season`.
    if let Some(v) = ag
        .get("max_coloc_encounters_per_season")
        .or_else(|| ag.get("max_encounters_per_season"))
        .and_then(DataVal::as_i64)
    {
        cfg.max_encounters_per_season = v.max(1) as usize;
    }
    if let Some(v) = ag.get("milestone_dur_min").and_then(DataVal::as_i64) {
        cfg.milestone_dur_min = v.max(1);
    }
    if let Some(v) = ag.get("milestone_dur_max").and_then(DataVal::as_i64) {
        cfg.milestone_dur_max = v.max(cfg.milestone_dur_min);
    }
    if let Some(v) = ag.get("coloc_encounter_chance").and_then(DataVal::as_f64) {
        cfg.coloc_encounter_chance = v.clamp(0.0, 1.0);
    }
    if let Some(bh) = ag.get("coloc_base_hook_prob").and_then(DataVal::as_map) {
        let mut hooks = sim_core::OrdMap::new();
        for (k, v) in bh.iter() {
            if let Some(fv) = v.as_f64() {
                hooks.insert(k.clone(), fv.clamp(0.0, 1.0));
            }
        }
        if !hooks.is_empty() {
            cfg.coloc_base_hook_prob = hooks;
        }
    }
    if let Some(ow) = ag.get("coloc_outcome_weights").and_then(DataVal::as_map) {
        let mut weights = sim_core::OrdMap::new();
        for (k, v) in ow.iter() {
            if let Some(fv) = v.as_f64() {
                weights.insert(k.clone(), fv.max(0.0));
            }
        }
        if !weights.is_empty() {
            cfg.coloc_outcome_weights = weights;
        }
    }
    if let Some(owh) = ag
        .get("coloc_outcome_weights_by_hook")
        .and_then(DataVal::as_map)
    {
        let mut by_hook = sim_core::OrdMap::new();
        for (hk, hv) in owh.iter() {
            if let Some(hm) = hv.as_map() {
                let mut inner = sim_core::OrdMap::new();
                for (ok, ov) in hm.iter() {
                    if let Some(fv) = ov.as_f64() {
                        inner.insert(ok.clone(), fv.max(0.0));
                    }
                }
                if !inner.is_empty() {
                    by_hook.insert(hk.clone(), inner);
                }
            }
        }
        if !by_hook.is_empty() {
            cfg.coloc_outcome_weights_by_hook = by_hook;
        }
    }
    let arc_cfg = &gd.npc_emergent_arcs.config;
    if let Some(v) = arc_cfg.get("arc_hard_max").and_then(DataVal::as_i64) {
        cfg.arc_hard_max = v.clamp(1, 256) as usize;
    }
    if let Some(v) = arc_cfg
        .get("max_new_arcs_per_season")
        .and_then(DataVal::as_i64)
    {
        cfg.arc_max_new_per_season = v.clamp(1, 64) as usize;
    }
    if let Some(v) = arc_cfg.get("arc_warmup_cap").and_then(DataVal::as_i64) {
        cfg.arc_warmup_cap = v.clamp(1, 128) as usize;
    }
    if let Some(v) = arc_cfg.get("stage_max_seasons").and_then(DataVal::as_i64) {
        cfg.arc_stage_max_seasons = v.max(4);
    }
    if let Some(v) = arc_cfg.get("recent_closed_cap").and_then(DataVal::as_i64) {
        cfg.arc_recent_closed_cap = v.clamp(8, 256) as usize;
    }
    if let Some(ba) = arc_cfg.get("base_advance").and_then(DataVal::as_map) {
        for (i, slot) in cfg.arc_base_advance_by_stage.iter_mut().enumerate() {
            if let Some(v) = ba.get(&(i + 1).to_string()).and_then(DataVal::as_f64) {
                *slot = v.clamp(0.05, 1.0);
            }
        }
        if let Some(v) = ba
            .get("4")
            .or_else(|| ba.get("3"))
            .and_then(DataVal::as_f64)
        {
            cfg.arc_base_advance = v.clamp(0.05, 1.0);
        }
    }
    if let Some(mort) = arc_cfg.get("mortality").and_then(DataVal::as_map) {
        if let Some(bf) = mort.get("base_fatal").and_then(DataVal::as_map) {
            for (k, v) in bf.iter() {
                if let Some(fv) = v.as_f64() {
                    cfg.arc_base_fatal_by_kind
                        .insert(k.clone(), fv.clamp(0.0, 1.0));
                }
            }
            if let Some(v) = bf
                .get("vendetta_ambush")
                .or_else(|| bf.get("duel"))
                .and_then(DataVal::as_f64)
            {
                cfg.arc_base_fatal_prob = v.clamp(0.0, 1.0);
            }
        }
        if let Some(re) = mort.get("realm_escape").and_then(DataVal::as_map) {
            for (i, slot) in cfg.arc_realm_escape.iter_mut().enumerate() {
                if let Some(v) = re.get(&i.to_string()).and_then(DataVal::as_f64) {
                    *slot = v.clamp(0.0, 1.0);
                }
            }
        }
        if let Some(v) = mort.get("cast_early_buffer_max").and_then(DataVal::as_f64) {
            cfg.arc_cast_early_buffer_max = v.clamp(0.0, 1.0);
        }
        if let Some(v) = mort
            .get("cast_early_buffer_end_year")
            .and_then(DataVal::as_i64)
        {
            cfg.arc_cast_early_buffer_end_year = v as i32;
        }
        if let Some(v) = mort
            .get("cast_early_buffer_span_years")
            .and_then(DataVal::as_f64)
        {
            cfg.arc_cast_early_buffer_span_years = v.max(1.0);
        }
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
            let mut trait_weights = sim_core::OrdMap::new();
            if let Some(tw) = amb.get("trait_weights").and_then(DataVal::as_map) {
                for (k, v) in tw.iter() {
                    if let Some(fv) = v.as_f64() {
                        trait_weights.insert(k.clone(), fv);
                    }
                }
            }
            parsed.push(AmbitionDef {
                id: id.to_owned(),
                base_weight,
                calm_base_weight: amb
                    .get("calm_base_weight")
                    .and_then(DataVal::as_f64)
                    .filter(|v| v.is_finite() && *v > 0.0),
                hotspot_base_weight: amb
                    .get("hotspot_base_weight")
                    .and_then(DataVal::as_f64)
                    .filter(|v| v.is_finite() && *v > 0.0),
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
                cooldown_seasons: amb
                    .get("cooldown_seasons")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0)
                    .max(0),
                ttl_seasons: amb
                    .get("ttl_seasons")
                    .and_then(DataVal::as_i64)
                    .unwrap_or(0)
                    .max(0),
                is_fallback: amb
                    .get("is_fallback")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false),
                trait_weights,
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

/// Builds a [`DynamicAgesConfig`] directly from `gd.dynamic_ages.config` & `archetypes`.
#[must_use]
pub fn dynamic_ages_config_from_game_data(gd: &GameData) -> DynamicAgesConfig {
    dynamic_ages_config_from_def(&gd.dynamic_ages)
}

/// Builds a [`DynamicAgesConfig`] directly from a [`sim_data::DynamicAgesDef`].
#[must_use]
pub fn dynamic_ages_config_from_def(def: &sim_data::DynamicAgesDef) -> DynamicAgesConfig {
    let mut cfg = DynamicAgesConfig::default();
    let m = &def.config;
    let i_of = |k: &str| m.get(&k.to_owned()).and_then(DataVal::as_i64);
    let f_of = |k: &str| m.get(&k.to_owned()).and_then(DataVal::as_f64);
    for arch in &def.archetypes {
        let Some(aid) = arch.get("id").and_then(DataVal::as_str) else {
            continue;
        };
        let Some(mods) = arch.get("modifiers").and_then(DataVal::as_map) else {
            continue;
        };
        let mut out = sim_core::OrdMap::new();
        for (k, v) in mods.iter() {
            if let Some(fv) = v.as_f64() {
                out.insert(k.clone(), fv);
            }
        }
        cfg.era_modifiers.insert(aid.to_owned(), out);
    }
    if let Some(v) = i_of("era_min_years") {
        cfg.era_min_years = v as i32;
    }
    if let Some(v) = i_of("era_soft_min_years") {
        cfg.era_soft_min_years = v as i32;
    }
    if let Some(v) = i_of("era_soft_jitter_min") {
        cfg.era_soft_jitter_min = v as i32;
    }
    if let Some(v) = i_of("era_soft_jitter_max") {
        cfg.era_soft_jitter_max = v as i32;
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
    if let Some(v) = f_of("era_recent_penalty") {
        cfg.era_recent_penalty = v;
    }
    if let Some(v) = f_of("era_fatigue_max") {
        cfg.era_fatigue_max = v;
    }
    if let Some(v) = i_of("era_late_fatigue_start_years") {
        cfg.era_late_fatigue_start_years = v as i32;
    }
    if let Some(v) = f_of("era_late_fatigue_per_year") {
        cfg.era_late_fatigue_per_year = v;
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
    if let Some(v) = i_of("gp_reentry_cooldown_seasons") {
        cfg.gp_reentry_cooldown_seasons = v.max(0);
    }
    if let Some(v) = f_of("gp_entry_hysteresis_margin") {
        cfg.gp_entry_hysteresis_margin = v.max(0.0);
    }
    if let Some(v) = f_of("promote_rank6_beat_mult") {
        cfg.promote_rank6_beat_mult = v.max(1.0);
    }
    if let Some(v) = i_of("promotion_shatter_grace_seasons") {
        cfg.promotion_shatter_grace_seasons = v.max(0);
    }
    if let Some(v) = i_of("ruin_map_cap") {
        cfg.ruin_map_cap = v.max(1) as usize;
    }
    if let Some(v) = i_of("ruin_ledger_cap") {
        cfg.ruin_ledger_cap = v.max(1) as usize;
    }
    if let Some(v) = i_of("ruin_per_place_cap") {
        cfg.ruin_per_place_cap = v.max(1) as usize;
    }
    if let Some(v) = f_of("promote_score_ratio") {
        cfg.promote_score_ratio = v.max(0.0);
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
    if let Some(ho) = m.get("hegemon_overextension").and_then(DataVal::as_map) {
        if let Some(v) = ho.get("ratio_threshold").and_then(DataVal::as_f64) {
            cfg.hegemon_overext_ratio = v;
        }
        if let Some(v) = ho.get("region_share_threshold").and_then(DataVal::as_f64) {
            cfg.hegemon_overext_region_share = v;
        }
        if let Some(v) = ho.get("tenure_years_threshold").and_then(DataVal::as_i64) {
            cfg.hegemon_overext_tenure_years = v.max(0);
        }
        if let Some(v) = ho.get("extra_coalition_friction").and_then(DataVal::as_f64) {
            cfg.hegemon_overext_extra_friction = v.max(0.0);
        }
        if let Some(v) = ho
            .get("coalition_friction_cap_overext")
            .and_then(DataVal::as_f64)
        {
            cfg.hegemon_overext_friction_cap = v.max(0.0).round() as i64;
        }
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
