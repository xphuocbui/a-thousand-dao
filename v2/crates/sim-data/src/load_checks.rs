//! Whole-bundle checks for [`crate::GameData::load`]: which stems must be present, and what every
//! file must look like before it is typed. Mirrors v1 `DataRegistry.load_dir`.

use serde_json::Value;
use sim_core::{SimError, SimResult};

/// Stems a bundle cannot run without: every active stem except the three that gameplay never
/// reads (`services_llm`, `events_prompts`, `combat_rating_workers`).
pub const REQUIRED_STEMS: &[&str] = &[
    "audio_config",
    "cast_life_events",
    "cast_ratings",
    "cave_abode",
    "character_attributes",
    "character_edges",
    "character_elements",
    "character_stat_labels",
    "combat_effects",
    "combat_engine",
    "combat_library",
    "combat_rankings",
    "combat_reference_fighters",
    "combat_rules",
    "crafting_diagrams",
    "crafting_formations",
    "crafting_refining",
    "crafting_talismans",
    "creatures_linh_thu",
    "creatures_linh_trung",
    "cultivation_realms",
    "dao",
    "dao_do_capabilities",
    "dao_do_edge_styles",
    "dao_do_halos",
    "dao_do_map",
    "dao_do_masteries",
    "dao_do_side_trees",
    "dao_do_tree",
    "dynamic_ages",
    "economy",
    "events_budgets",
    "events_cultivation",
    "events_hooks",
    "events_stories",
    "events_templates",
    "glossary",
    "great_projects",
    "items_artifacts",
    "items_cong_phap",
    "items_herbs",
    "items_materials",
    "items_named",
    "items_rarity",
    "items_recipes",
    "items_sets",
    "items_treasures",
    "l10n_config",
    "map_resources",
    "map_works",
    "meta_achievements",
    "meta_codex",
    "npc_agency",
    "npc_dialogue_lines",
    "npc_emergent_arcs",
    "npc_interactions",
    "npc_relationships",
    "observer_mode",
    "province_buildings",
    "provinces",
    "quest_rules",
    "quest_templates",
    "sects_members",
    "sects_teaching",
    "session_actions",
    "session_advisor",
    "sfx_recipes",
    "tile_biome_art",
    "traits",
    "travel_rules",
    "tribulation_bosses",
    "tribulation_rules",
    "ui_hud",
    "ui_symbols",
    "ui_terms",
    "ui_windows",
    "vfx_recipes",
    "world_continent",
    "world_generation",
    "world_history",
    "world_map",
    "world_names",
    "world_place_lore",
    "world_provinces",
    "world_scripted_events",
];

/// Rejects a file whose root is not an object or whose `schema_version` is not an integer `>= 1`.
pub(crate) fn check_file_shape(stem: &str, value: &Value) -> SimResult<()> {
    if !value.is_object() {
        return Err(SimError::Invariant {
            reason: format!("data file '{stem}' must have a JSON object at its root"),
        });
    }
    check_version(stem, value, "schema_version")?;
    match stem {
        "provinces" => check_version(stem, value, "provinces_version"),
        "world_history" => check_version(stem, value, "world_data_version"),
        _ => Ok(()),
    }
}

fn check_version(stem: &str, value: &Value, field: &str) -> SimResult<()> {
    if value
        .get(field)
        .and_then(Value::as_u64)
        .and_then(|v| u32::try_from(v).ok())
        .unwrap_or(0)
        >= 1
    {
        return Ok(());
    }
    Err(SimError::Invariant {
        reason: format!("data file '{stem}' needs an integer {field} >= 1"),
    })
}

/// Rejects a bundle that lacks any of [`REQUIRED_STEMS`], naming every missing one.
pub(crate) fn check_required_stems(is_loaded: impl Fn(&str) -> bool) -> SimResult<()> {
    let missing: Vec<&str> = REQUIRED_STEMS
        .iter()
        .copied()
        .filter(|stem| !is_loaded(stem))
        .collect();
    if missing.is_empty() {
        return Ok(());
    }
    Err(SimError::Invariant {
        reason: format!("missing required data files: {}", missing.join(", ")),
    })
}

/// Validates `cast_ratings` header metadata, version alignment, digest format, and entry counts
/// against `world_history` and `combat_rankings`.
///
/// Note: this check validates header metadata and 16-hex format **only** — it does not recompute
/// v1's SHA-256 content digest (`rating_service.gd:2043-2113`) because raw `serde_json::Value`
/// trees are dropped post-ingest and `sim-data` carries no `sha2` dependency. Unlike v1 (which
/// disables the precomputed cache on mismatch), v2 fails closed on invalid headers.
pub(crate) fn check_cast_ratings_digest(
    cr: &crate::defs_meta::CastRatingsDef,
    wh_data_version: &str,
    wh_world_data_version: u32,
    cr_data_version: &str,
    rankings_data_version: &str,
) -> SimResult<()> {
    if cr.schema_version != 1 {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.schema_version must be 1, got {}",
                cr.schema_version
            ),
        });
    }
    let cr_wh_version = cr.world_history_version.as_str();
    let cr_world_data_version = cr.world_data_version;
    if cr_wh_version.is_empty() || wh_data_version.is_empty() || cr_wh_version != wh_data_version {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.world_history_version '{cr_wh_version}' does not match world_history.data_version '{wh_data_version}'"
            ),
        });
    }
    if cr_world_data_version == 0 || cr_world_data_version != wh_world_data_version {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.world_data_version '{cr_world_data_version}' does not match world_history.world_data_version '{wh_world_data_version}'"
            ),
        });
    }
    if cr_data_version.is_empty()
        || rankings_data_version.is_empty()
        || cr_data_version != rankings_data_version
    {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.data_version '{cr_data_version}' does not match combat_rankings.data_version '{rankings_data_version}'"
            ),
        });
    }
    let digest_ok = cr.asset_digest.len() == 16
        && cr
            .asset_digest
            .bytes()
            .all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'));
    if !digest_ok {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.asset_digest '{}' must be 16 lowercase hex characters",
                cr.asset_digest
            ),
        });
    }
    if cr.count as usize != cr.entries.len() {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.count {} does not match entries.len() {}",
                cr.count,
                cr.entries.len()
            ),
        });
    }
    if cr.cast_count.checked_add(cr.beast_count) != Some(cr.count) {
        return Err(SimError::Invariant {
            reason: format!(
                "cast_ratings.cast_count {} + beast_count {} != count {}",
                cr.cast_count, cr.beast_count, cr.count
            ),
        });
    }
    for (key, entry) in cr.entries.iter() {
        if !entry.base.is_finite() {
            return Err(SimError::Invariant {
                reason: format!("cast_ratings.entries['{key}'].base must be finite"),
            });
        }
        if entry.realm > 4 {
            return Err(SimError::Invariant {
                reason: format!(
                    "cast_ratings.entries['{key}'].realm {} out of 0..=4",
                    entry.realm
                ),
            });
        }
        if entry.sig.is_empty() {
            return Err(SimError::Invariant {
                reason: format!("cast_ratings.entries['{key}'].sig must be non-empty"),
            });
        }
    }
    Ok(())
}

/// Validates version, container shape, cross-field ordering, and numeric range invariants for
/// `npc_agency`, `npc_emergent_arcs`, and `dynamic_ages` (fail-closed compared to v1's
/// clamp-with-warn in `game_data.gd:805-1164`).
pub(crate) fn check_social_and_ages_configs(
    agency: &crate::defs_social::NpcAgencyDef,
    arcs: &crate::defs_social::NpcEmergentArcsDef,
    ages: &crate::defs_social::DynamicAgesDef,
) -> SimResult<()> {
    use crate::data_val::DataVal;
    use sim_core::OrdMap;

    let check_ver = |stem: &str, ver: u32| -> SimResult<()> {
        if !(1..=999).contains(&ver) {
            return Err(SimError::Invariant {
                reason: format!("{stem}.version must be in 1..=999, got {ver}"),
            });
        }
        Ok(())
    };
    check_ver("npc_agency", agency.version)?;
    check_ver("npc_emergent_arcs", arcs.version)?;
    check_ver("dynamic_ages", ages.version)?;

    let as_f64 = |v: &DataVal| -> Option<f64> {
        match v {
            DataVal::Int(i) => Some(*i as f64),
            DataVal::Float(f) => f.is_finite().then_some(*f),
            _ => None,
        }
    };
    let check_range =
        |ctx: &str, val: Option<&DataVal>, lo: f64, hi: f64| -> SimResult<Option<f64>> {
            let Some(dv) = val else {
                return Ok(None);
            };
            let num = as_f64(dv).ok_or_else(|| SimError::Invariant {
                reason: format!("{ctx} must be a finite number"),
            })?;
            if num < lo || num > hi {
                return Err(SimError::Invariant {
                    reason: format!("{ctx}={num} outside [{lo}, {hi}]"),
                });
            }
            Ok(Some(num))
        };

    let check_req_range = |ctx: &str, val: Option<&DataVal>, lo: f64, hi: f64| -> SimResult<f64> {
        let Some(num) = check_range(ctx, val, lo, hi)? else {
            return Err(SimError::Invariant {
                reason: format!("{ctx} is required"),
            });
        };
        Ok(num)
    };

    let mut validated_bounds: OrdMap<String, (f64, f64)> = OrdMap::new();
    let bounds = agency
        .config
        .get("tier_cadence_bounds")
        .ok_or_else(|| SimError::Invariant {
            reason: "npc_agency.tier_cadence_bounds is required".to_owned(),
        })?;
    {
        let map = bounds.as_map().ok_or_else(|| SimError::Invariant {
            reason: "npc_agency.tier_cadence_bounds must be an object".to_owned(),
        })?;
        for (tier, pair) in map.iter() {
            let list = pair.as_list().ok_or_else(|| SimError::Invariant {
                reason: format!("npc_agency.tier_cadence_bounds['{tier}'] must be a pair"),
            })?;
            if list.len() != 2 {
                return Err(SimError::Invariant {
                    reason: format!(
                        "npc_agency.tier_cadence_bounds['{tier}'] needs exactly 2 elements"
                    ),
                });
            }
            let lo = as_f64(&list[0]).ok_or_else(|| SimError::Invariant {
                reason: format!("npc_agency.tier_cadence_bounds['{tier}'][0] must be finite"),
            })?;
            let hi = as_f64(&list[1]).ok_or_else(|| SimError::Invariant {
                reason: format!("npc_agency.tier_cadence_bounds['{tier}'][1] must be finite"),
            })?;
            if lo < 1.0 || hi > 12.0 || lo > hi {
                return Err(SimError::Invariant {
                    reason: format!(
                        "npc_agency.tier_cadence_bounds['{tier}']=[{lo}, {hi}] outside 1..=12"
                    ),
                });
            }
            validated_bounds.insert(tier.clone(), (lo, hi));
        }
    }
    let cadence = agency
        .config
        .get("tier_cadence")
        .ok_or_else(|| SimError::Invariant {
            reason: "npc_agency.tier_cadence is required".to_owned(),
        })?;
    {
        let map = cadence.as_map().ok_or_else(|| SimError::Invariant {
            reason: "npc_agency.tier_cadence must be an object".to_owned(),
        })?;
        for (tier, dv) in map.iter() {
            let num = as_f64(dv).ok_or_else(|| SimError::Invariant {
                reason: format!("npc_agency.tier_cadence['{tier}'] must be a finite number"),
            })?;
            if !(1.0..=12.0).contains(&num) {
                return Err(SimError::Invariant {
                    reason: format!("npc_agency.tier_cadence['{tier}']={num} outside [1, 12]"),
                });
            }
            if let Some(&(lo, hi)) = validated_bounds.get(tier)
                && (num < lo || num > hi)
            {
                return Err(SimError::Invariant {
                    reason: format!(
                        "npc_agency.tier_cadence['{tier}']={num} outside bounds [{lo}, {hi}]"
                    ),
                });
            }
        }
    }

    if agency.ambitions.is_empty() {
        return Err(SimError::Invariant {
            reason: "npc_agency.ambitions must not be empty".to_owned(),
        });
    }
    let mut seen_ambitions: OrdMap<String, ()> = OrdMap::new();
    for (idx, amb) in agency.ambitions.iter().enumerate() {
        let Some(amb_map) = amb.as_map() else {
            return Err(SimError::Invariant {
                reason: format!("npc_agency.ambitions[{idx}] must be an object"),
            });
        };
        let id = amb_map
            .get("id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| SimError::Invariant {
                reason: format!("npc_agency.ambitions[{idx}] missing non-empty id"),
            })?;
        if seen_ambitions.contains_key(id) {
            return Err(SimError::Invariant {
                reason: format!("duplicate ambition id '{id}' in npc_agency.ambitions"),
            });
        }
        seen_ambitions.insert(id.to_owned(), ());
        let r_min = check_range(
            &format!("npc_agency.ambitions['{id}'].realm_min"),
            amb_map.get("realm_min"),
            0.0,
            4.0,
        )?;
        let r_max = check_range(
            &format!("npc_agency.ambitions['{id}'].realm_max"),
            amb_map.get("realm_max"),
            0.0,
            4.0,
        )?;
        if let (Some(lo), Some(hi)) = (r_min, r_max)
            && lo > hi
        {
            return Err(SimError::Invariant {
                reason: format!("npc_agency.ambitions['{id}'] realm_min ({lo}) > realm_max ({hi})"),
            });
        }
    }

    if arcs.families.is_empty() {
        return Err(SimError::Invariant {
            reason: "npc_emergent_arcs.families must not be empty".to_owned(),
        });
    }
    let b_min = check_req_range(
        "npc_emergent_arcs.config.arc_band_min",
        arcs.config.get("arc_band_min"),
        1.0,
        1_000.0,
    )?;
    let target = check_req_range(
        "npc_emergent_arcs.config.arc_target",
        arcs.config.get("arc_target"),
        1.0,
        1_000.0,
    )?;
    let h_max = check_req_range(
        "npc_emergent_arcs.config.arc_hard_max",
        arcs.config.get("arc_hard_max"),
        1.0,
        1_000.0,
    )?;
    if b_min > target {
        return Err(SimError::Invariant {
            reason: format!(
                "npc_emergent_arcs.config.arc_band_min ({b_min}) > arc_target ({target})"
            ),
        });
    }
    if target > h_max {
        return Err(SimError::Invariant {
            reason: format!(
                "npc_emergent_arcs.config.arc_target ({target}) > arc_hard_max ({h_max})"
            ),
        });
    }

    let adv_floor = check_req_range(
        "npc_emergent_arcs.config.advance_floor",
        arcs.config.get("advance_floor"),
        0.05,
        0.50,
    )?;
    let adv_cap = check_req_range(
        "npc_emergent_arcs.config.advance_cap",
        arcs.config.get("advance_cap"),
        0.05,
        1.0,
    )?;
    if adv_cap < adv_floor {
        return Err(SimError::Invariant {
            reason: format!(
                "npc_emergent_arcs.config.advance_cap ({adv_cap}) < advance_floor ({adv_floor})"
            ),
        });
    }
    let mort_dv = arcs
        .config
        .get("mortality")
        .ok_or_else(|| SimError::Invariant {
            reason: "npc_emergent_arcs.config.mortality is required".to_owned(),
        })?;
    {
        let mort = mort_dv.as_map().ok_or_else(|| SimError::Invariant {
            reason: "npc_emergent_arcs.config.mortality must be an object".to_owned(),
        })?;
        let esc_floor = check_range(
            "npc_emergent_arcs.config.mortality.escape_floor",
            mort.get("escape_floor"),
            -0.50,
            0.0,
        )?;
        let esc_cap = check_range(
            "npc_emergent_arcs.config.mortality.escape_cap",
            mort.get("escape_cap"),
            0.50,
            0.95,
        )?;
        if let (Some(lo), Some(hi)) = (esc_floor, esc_cap)
            && hi < lo
        {
            return Err(SimError::Invariant {
                reason: format!(
                    "npc_emergent_arcs.config.mortality.escape_cap ({hi}) < escape_floor ({lo})"
                ),
            });
        }
        let fatal_floor = check_range(
            "npc_emergent_arcs.config.mortality.fatal_floor",
            mort.get("fatal_floor"),
            0.01,
            0.20,
        )?;
        let fatal_cap = check_range(
            "npc_emergent_arcs.config.mortality.fatal_cap",
            mort.get("fatal_cap"),
            0.01,
            0.95,
        )?;
        if let (Some(lo), Some(hi)) = (fatal_floor, fatal_cap)
            && hi < lo
        {
            return Err(SimError::Invariant {
                reason: format!(
                    "npc_emergent_arcs.config.mortality.fatal_cap ({hi}) < fatal_floor ({lo})"
                ),
            });
        }
    }

    let era_min_years = check_req_range(
        "dynamic_ages.era_min_years",
        ages.config.get("era_min_years"),
        1.0,
        500.0,
    )?;
    let era_soft_min_years = check_req_range(
        "dynamic_ages.era_soft_min_years",
        ages.config.get("era_soft_min_years"),
        1.0,
        500.0,
    )?;
    let era_max_years = check_req_range(
        "dynamic_ages.era_max_years",
        ages.config.get("era_max_years"),
        1.0,
        1_000.0,
    )?;
    if era_min_years > era_soft_min_years {
        return Err(SimError::Invariant {
            reason: format!(
                "dynamic_ages.era_min_years ({era_min_years}) > era_soft_min_years ({era_soft_min_years})"
            ),
        });
    }
    if era_soft_min_years >= era_max_years {
        return Err(SimError::Invariant {
            reason: format!(
                "dynamic_ages.era_soft_min_years ({era_soft_min_years}) >= era_max_years ({era_max_years})"
            ),
        });
    }
    let era_margin_lo = check_req_range(
        "dynamic_ages.era_margin_lo",
        ages.config.get("era_margin_lo"),
        0.0,
        1.0,
    )?;
    let era_margin_hi = check_req_range(
        "dynamic_ages.era_margin_hi",
        ages.config.get("era_margin_hi"),
        0.0,
        1.0,
    )?;
    if era_margin_lo > era_margin_hi {
        return Err(SimError::Invariant {
            reason: format!(
                "dynamic_ages.era_margin_lo ({era_margin_lo}) > era_margin_hi ({era_margin_hi})"
            ),
        });
    }

    if ages.archetypes.is_empty() {
        return Err(SimError::Invariant {
            reason: "dynamic_ages.archetypes must not be empty".to_owned(),
        });
    }
    let era_cap = check_range(
        "dynamic_ages.era_modifier_cap",
        ages.config.get("era_modifier_cap"),
        0.05,
        0.20,
    )?
    .unwrap_or(0.20);
    let mod_lo = 1.0 - era_cap - 1e-12;
    let mod_hi = 1.0 + era_cap + 1e-12;
    let mut seen_archetypes: OrdMap<String, ()> = OrdMap::new();
    for (idx, arch) in ages.archetypes.iter().enumerate() {
        let Some(arch_map) = arch.as_map() else {
            return Err(SimError::Invariant {
                reason: format!("dynamic_ages.archetypes[{idx}] must be an object"),
            });
        };
        let arch_id = arch_map
            .get("id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| SimError::Invariant {
                reason: format!("dynamic_ages.archetypes[{idx}] missing non-empty id"),
            })?;
        if seen_archetypes.contains_key(arch_id) {
            return Err(SimError::Invariant {
                reason: format!("duplicate archetype id '{arch_id}' in dynamic_ages.archetypes"),
            });
        }
        seen_archetypes.insert(arch_id.to_owned(), ());
        if let Some(mods_dv) = arch_map.get("modifiers") {
            let mods = mods_dv.as_map().ok_or_else(|| SimError::Invariant {
                reason: "dynamic_ages.archetypes[*].modifiers must be an object".to_owned(),
            })?;
            for (mk, mv) in mods.iter() {
                let num = as_f64(mv).ok_or_else(|| SimError::Invariant {
                    reason: format!(
                        "dynamic_ages archetype modifier '{mk}' must be a finite number"
                    ),
                })?;
                if num < mod_lo || num > mod_hi {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "dynamic_ages archetype modifier '{mk}'={num} outside [{}, {}] (era_modifier_cap={era_cap})",
                            1.0 - era_cap,
                            1.0 + era_cap
                        ),
                    });
                }
            }
        }
    }
    if ages.initial_era_id.is_empty() || !seen_archetypes.contains_key(&ages.initial_era_id) {
        return Err(SimError::Invariant {
            reason: format!(
                "dynamic_ages.initial_era_id '{}' must match a defined archetype id",
                ages.initial_era_id
            ),
        });
    }
    let pw_dv = ages
        .config
        .get("power_weights")
        .ok_or_else(|| SimError::Invariant {
            reason: "dynamic_ages.power_weights is required".to_owned(),
        })?;
    {
        let pw = pw_dv.as_map().ok_or_else(|| SimError::Invariant {
            reason: "dynamic_ages.power_weights must be an object".to_owned(),
        })?;
        for key in ["w_realms", "w_treasury", "w_territory", "w_prestige"] {
            check_req_range(
                &format!("dynamic_ages.power_weights.{key}"),
                pw.get(key),
                0.1,
                10.0,
            )?;
        }
    }
    Ok(())
}
