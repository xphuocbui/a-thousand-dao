//! Declarative top-level shape validation for the 47 infallible `REQUIRED_STEMS`
//! (`38` gameplay/rules + `9` presentation), ensuring empty `{"schema_version": 1}`
//! stubs or wrong-typed primary containers fail closed during [`crate::GameData::load`].

use serde_json::Value;
use sim_core::{SimError, SimResult};

#[derive(Clone, Copy)]
enum JsonKind {
    Object,
    Array,
    Str,
    Number,
    Bool,
}

impl JsonKind {
    const fn label(self) -> &'static str {
        match self {
            Self::Object => "object",
            Self::Array => "array",
            Self::Str => "string",
            Self::Number => "finite number",
            Self::Bool => "boolean",
        }
    }

    fn matches(self, val: &Value) -> bool {
        match self {
            Self::Object => val.is_object(),
            Self::Array => val.is_array(),
            Self::Str => val.is_string(),
            Self::Number => val.as_f64().is_some_and(f64::is_finite),
            Self::Bool => val.is_boolean(),
        }
    }
}

use JsonKind::{Array, Bool, Number, Object, Str};

fn required_fields(stem: &str) -> &'static [(&'static str, JsonKind)] {
    match stem {
        "provinces" => &[
            ("provinces_version", Number),
            ("shape_file", Str),
            ("province_ids_file", Str),
            ("base_slots", Object),
            ("population", Object),
            ("access", Object),
            ("events", Object),
            ("economy_reads_provinces", Bool),
        ],
        "world_names" => &[
            ("surnames", Array),
            ("given_male", Array),
            ("given_female", Array),
            ("sect_first", Array),
            ("sect_suffix", Array),
            ("regions", Array),
            ("place_words", Array),
            ("traits", Array),
        ],
        "world_generation" => &[
            ("calendar_name", Str),
            ("season_names", Array),
            ("place_types", Array),
            ("realm_distribution", Array),
            ("archetypes", Array),
            ("npc_builds", Object),
            ("history", Object),
            ("evergreen_cycles", Object),
        ],
        "world_map" => &[
            ("land", Object),
            ("match", Object),
            ("climate_index", Object),
        ],
        "combat_engine" => &[
            ("K", Object),
            ("U", Array),
            ("SUPP", Array),
            ("BLOCK_UNIT", Array),
            ("BUFF", Object),
            ("DEBUFF", Object),
            ("STATUS", Object),
            ("TICK_TYPE", Object),
            ("ELEM_TYPE", Object),
            ("EVENTS", Array),
            ("MOD_KEYS", Array),
            ("ACTIONS", Array),
            ("CHARACTER_MODS", Object),
            ("PREP_CHOICES", Object),
        ],
        "combat_rules" => &[
            ("advisor_min_ehp_ratio", Number),
            ("power", Object),
            ("fighter_pools", Object),
            ("fighter_gear", Object),
            ("fight_engine", Object),
            ("duel", Object),
            ("beast", Object),
        ],
        "combat_rankings" => &[
            ("data_version", Str),
            ("health_elo", Number),
            ("anchors", Array),
            ("ladders", Array),
            ("enabled", Bool),
        ],
        "combat_reference_fighters" => &[("fighters", Object)],
        "dao_do_tree" => &[
            ("name", Str),
            ("road_purity", Number),
            ("purity_price", Number),
            ("tree_breakthrough_k", Number),
            ("cap_realm_min", Number),
            ("chaos_gate_purity", Number),
            ("w_target", Number),
            ("start_targets", Object),
            ("sword_bases", Array),
        ],
        "dao_do_masteries" => &[
            ("budget_by_realm", Array),
            ("allow_reallocate", Bool),
            ("reallocate_cost_lt_by_realm", Array),
            ("npc_use", Bool),
            ("npc_budget_by_realm", Array),
            ("classification", Object),
            ("groups", Object),
        ],
        "dao_do_side_trees" => &[
            ("tech_bindings", Object),
            ("item_bindings", Object),
            ("item_family_templates", Object),
            ("item_base_templates", Object),
            ("free_mastery_allowance", Object),
            ("respec_cost_lt_by_realm", Array),
            ("templates", Object),
        ],
        "items_artifacts" => &[
            ("grades", Array),
            ("tiers", Array),
            ("bases", Array),
            ("affixes", Array),
            ("equip", Object),
            ("named", Object),
            ("affix_tier_scale", Array),
        ],
        "items_rarity" => &[
            ("rarity_max", Number),
            ("kind_offset", Object),
            ("pill_band_edges", Array),
            ("lost_decay_years", Number),
            ("lost_decay_rarity_max", Number),
        ],
        "crafting_refining" => &[
            ("skill", Str),
            ("difficulty", Array),
            ("min_level", Array),
            ("min_rarity", Array),
            ("v_mat", Array),
            ("xp_base", Array),
            ("f4_element_affixes", Object),
            ("f4_kind_affixes", Object),
            ("op_xp_mult", Object),
        ],
        "character_attributes" => &[
            ("thien_phu", Array),
            ("roll", Object),
            ("grade_bands", Array),
            ("linh_can", Object),
            ("element_count_curve", Object),
            ("derived", Object),
            ("bonus_curves", Object),
            ("start", Object),
            ("origins", Array),
        ],
        "character_elements" => &[
            ("cycle", Array),
            ("elements", Object),
            ("tiers", Object),
            ("element_effects", Object),
            ("variants", Array),
            ("variant_effects", Object),
        ],
        "character_stat_labels" => &[
            ("labels", Object),
            ("precision_by_unit", Object),
            ("precision_overrides", Object),
        ],
        "character_edges" => &[
            ("perks", Array),
            ("player", Object),
            ("co_duyen", Object),
            ("npc", Object),
        ],
        "tribulation_rules" => &[
            ("tribulation_enabled", Bool),
            ("wave_count", Number),
            ("targets", Object),
            ("baseline_ref", Object),
            ("stat_power_weights", Object),
            ("tribulation_steps", Array),
        ],
        "creatures_linh_thu" => &[
            ("skill", Str),
            ("tame", Object),
            ("feed_lt_by_season", Array),
            ("loyalty", Object),
            ("beast_families", Object),
            ("family_inference_order", Array),
        ],
        "creatures_linh_trung" => &[
            ("skill", Str),
            ("unit_load", Array),
            ("n_ref", Array),
            ("feed_per_ref", Array),
            ("species", Object),
        ],
        "events_budgets" => &[
            ("max_choices", Number),
            ("min_choices", Number),
            ("per_realm", Object),
            ("allowed_kinds", Array),
            ("allowed_hooks", Array),
            ("allowed_conditions", Array),
            ("allowed_effect_types", Array),
        ],
        "quest_rules" => &[
            ("tiers", Object),
            ("tier_order", Array),
            ("offer_kinds", Array),
            ("stage_kinds", Array),
            ("allowed_outcome_effects", Object),
        ],
        "npc_dialogue_lines" => &[
            ("tones", Array),
            ("tone_by_trait", Object),
            ("address_table", Object),
            ("supported_tokens", Array),
            ("person_lines", Object),
            ("lines", Object),
            ("world_flag_lines", Array),
            ("bond_lines", Array),
            ("regional_rumours", Array),
        ],
        "npc_relationships" => &[
            ("pin", Object),
            ("soft", Object),
            ("debt", Object),
            ("rate", Object),
            ("delta", Object),
            ("errands_max", Array),
        ],
        "sects_members" => &[
            ("standing_events", Object),
            ("default_dials", Object),
            ("archetype_dials", Object),
            ("sect_archetypes", Object),
            ("rank_names", Object),
            ("rank_titles", Object),
            ("economy", Object),
            ("politics", Object),
        ],
        "sects_teaching" => &[
            ("cost_contribution", Array),
            ("manual", Object),
            ("manual_only", Array),
            ("special", Array),
            ("sects", Object),
            ("cong_phap", Object),
        ],
        "economy" => &[
            ("money", Object),
            ("classes", Object),
            ("access", Object),
            ("supply", Object),
            ("demand", Object),
            ("price", Object),
            ("shop", Object),
            ("auction", Object),
        ],
        "cave_abode" => &[
            ("slots_by_grade", Array),
            ("grade_cost_frac", Object),
            ("upkeep_frac", Array),
            ("top_grade_by_realm", Array),
        ],
        "map_resources" => &[
            ("site_kinds", Array),
            ("ore_by_element", Object),
            ("site_grade_value", Object),
            ("unit_value", Object),
            ("herb_ground", Object),
            ("resource_kind", Object),
        ],
        "map_works" => &[
            ("works", Object),
            ("prebuilt_density", Object),
            ("settled_kinds", Array),
            ("max_grade", Object),
            ("sects", Object),
        ],
        "province_buildings" => &[
            ("ruin_seasons", Number),
            ("start_enabled", Bool),
            ("kinds", Object),
            ("start", Object),
            ("good_building", Object),
        ],
        "travel_rules" => &[
            ("speed", Object),
            ("biome_cost", Object),
            ("mode_factor", Object),
            ("hazard_per_season", Array),
            ("teleport", Object),
            ("search", Object),
        ],
        "session_actions" => &[
            ("field", Object),
            ("mission", Object),
            ("market", Object),
            ("talk", Object),
            ("closed_door", Object),
            ("pill", Object),
            ("explore", Object),
            ("sect", Object),
            ("cultivate", Object),
            ("discovery", Object),
            ("home_place_types", Array),
        ],
        "session_advisor" => &[
            ("lifespan_warn_share", Number),
            ("menu", Object),
            ("combat_preview", Object),
            ("risk_bands", Object),
            ("onboarding", Object),
        ],
        "observer_mode" => &[
            ("clock", Object),
            ("ratings", Object),
            ("caps", Object),
            ("era_boundaries", Array),
            ("auto_pause_catalog", Array),
            ("presets", Object),
            ("interventions", Object),
            ("god_mode_ops", Array),
            ("story_seeds", Array),
            ("journal_milestones", Array),
        ],
        "meta_codex" => &[
            ("realm_karma", Array),
            ("heir_cost", Array),
            ("modes", Array),
            ("playthrough_statuses", Array),
            ("books", Array),
        ],
        "l10n_config" => &[
            ("default_fallback_locale", Str),
            ("enabled_locales", Array),
            ("strict_missing_markers", Bool),
            ("typography", Object),
            ("ci_gates", Object),
            ("locale_profiles", Object),
        ],
        "audio_config" => &[
            ("buses", Array),
            ("supported_extensions", Array),
            ("music", Object),
            ("ambience", Object),
            ("sfx", Object),
            ("ui", Object),
        ],
        "dao_do_edge_styles" => &[("colors", Object), ("arcs", Object)],
        "dao_do_halos" => &[
            ("awakening_pulse", Str),
            ("by_node_id", Object),
            ("by_mastery_group", Object),
            ("by_border_area", Object),
            ("notable_by_stat_family", Object),
            ("by_area_fallback", Object),
        ],
        "sfx_recipes" => &[
            ("arts", Object),
            ("wards", Object),
            ("special", Object),
            ("companions", Object),
            ("talismans", Object),
            ("tribulation_bosses", Object),
        ],
        "tile_biome_art" => &[
            ("installed_at", Str),
            ("default", Array),
            ("biomes", Object),
            ("tiles", Array),
        ],
        "ui_hud" => &[
            ("topbar", Object),
            ("compact_below", Array),
            ("attitude_bands", Array),
            ("link_styles", Object),
            ("tooltips", Object),
            ("greybox", Object),
            ("fight_screen", Object),
            ("theme", Object),
        ],
        "ui_symbols" => &[
            ("symbols", Object),
            ("cb_variants", Object),
            ("term_icons", Object),
            ("ornaments", Object),
        ],
        "ui_terms" => &[
            ("terms", Object),
            ("wiki", Object),
            ("social_status", Object),
        ],
        "ui_windows" => &[
            ("widths", Object),
            ("codex", Object),
            ("sect", Object),
            ("menu", Object),
            ("settings", Object),
            ("rarity_words", Object),
            ("saves", Object),
        ],
        _ => &[],
    }
}

/// Verifies presence and exact JSON container/scalar types for every required field
/// on the 47 infallible `REQUIRED_STEMS` before parsing.
pub(crate) fn check_stem_shape(stem: &str, value: &Value) -> SimResult<()> {
    for &(field, kind) in required_fields(stem) {
        let Some(raw) = value.get(field) else {
            return Err(SimError::Invariant {
                reason: format!("'{stem}' missing required {} field '{field}'", kind.label()),
            });
        };
        if !kind.matches(raw) {
            return Err(SimError::Invariant {
                reason: format!("'{stem}' field '{field}' must be a {}", kind.label()),
            });
        }
    }
    Ok(())
}
