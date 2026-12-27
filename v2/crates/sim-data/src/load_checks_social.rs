//! Fail-closed validation for `npc_agency`, `npc_emergent_arcs`, and `dynamic_ages`,
//! aligned with oracle `src/gameplay/game_data.gd:809-1164`.

use sim_core::{OrdMap, SimError, SimResult};

use crate::data_val::DataVal;
use crate::defs_social::{DynamicAgesDef, NpcAgencyDef, NpcEmergentArcsDef};

fn as_finite_f64(v: &DataVal) -> Option<f64> {
    match v {
        DataVal::Int(i) => Some(*i as f64),
        DataVal::Float(f) => f.is_finite().then_some(*f),
        _ => None,
    }
}

fn as_exact_i64(v: &DataVal) -> Option<i64> {
    match v {
        DataVal::Int(i) => Some(*i),
        _ => None,
    }
}

fn check_opt_f64_range(
    ctx: &str,
    val: Option<&DataVal>,
    lo: f64,
    hi: f64,
) -> SimResult<Option<f64>> {
    let Some(dv) = val else {
        return Ok(None);
    };
    let num = as_finite_f64(dv).ok_or_else(|| SimError::Invariant {
        reason: format!("{ctx} must be a finite number"),
    })?;
    if num < lo || num > hi {
        return Err(SimError::Invariant {
            reason: format!("{ctx}={num} outside [{lo}, {hi}]"),
        });
    }
    Ok(Some(num))
}

fn check_req_f64_range(ctx: &str, val: Option<&DataVal>, lo: f64, hi: f64) -> SimResult<f64> {
    let Some(num) = check_opt_f64_range(ctx, val, lo, hi)? else {
        return Err(SimError::Invariant {
            reason: format!("{ctx} is required"),
        });
    };
    Ok(num)
}

fn check_opt_i64_range(
    ctx: &str,
    val: Option<&DataVal>,
    lo: i64,
    hi: i64,
) -> SimResult<Option<i64>> {
    let Some(dv) = val else {
        return Ok(None);
    };
    let num = as_exact_i64(dv).ok_or_else(|| SimError::Invariant {
        reason: format!("{ctx} must be an integer"),
    })?;
    if num < lo || num > hi {
        return Err(SimError::Invariant {
            reason: format!("{ctx}={num} outside [{lo}, {hi}]"),
        });
    }
    Ok(Some(num))
}

fn check_req_i64_range(ctx: &str, val: Option<&DataVal>, lo: i64, hi: i64) -> SimResult<i64> {
    let Some(num) = check_opt_i64_range(ctx, val, lo, hi)? else {
        return Err(SimError::Invariant {
            reason: format!("{ctx} is required"),
        });
    };
    Ok(num)
}

fn check_version(stem: &str, ver: u32) -> SimResult<()> {
    if !(1..=999).contains(&ver) {
        return Err(SimError::Invariant {
            reason: format!("{stem}.version must be in 1..=999, got {ver}"),
        });
    }
    Ok(())
}

/// Validates version, container shape, required tier keys, cross-field ordering, and numeric
/// range invariants for `npc_agency`, `npc_emergent_arcs`, and `dynamic_ages`.
pub(crate) fn check_social_and_ages_configs(
    agency: &NpcAgencyDef,
    arcs: &NpcEmergentArcsDef,
    ages: &DynamicAgesDef,
) -> SimResult<()> {
    check_npc_agency(agency)?;
    check_npc_emergent_arcs(arcs)?;
    check_dynamic_ages(ages)?;
    Ok(())
}

fn check_npc_agency(agency: &NpcAgencyDef) -> SimResult<()> {
    check_version("npc_agency", agency.version)?;
    const REQUIRED_TIERS: &[&str] = &["0", "1", "2"];

    let mut validated_bounds: OrdMap<String, (i64, i64)> = OrdMap::new();
    let bounds = agency
        .config
        .get("tier_cadence_bounds")
        .ok_or_else(|| SimError::Invariant {
            reason: "npc_agency.tier_cadence_bounds is required".to_owned(),
        })?;
    let bounds_map = bounds.as_map().ok_or_else(|| SimError::Invariant {
        reason: "npc_agency.tier_cadence_bounds must be an object".to_owned(),
    })?;
    for &req_tier in REQUIRED_TIERS {
        if !bounds_map.contains_key(req_tier) {
            return Err(SimError::Invariant {
                reason: format!(
                    "npc_agency.tier_cadence_bounds missing required tier '{req_tier}'"
                ),
            });
        }
    }
    for (tier, pair) in bounds_map.iter() {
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
        let lo = as_exact_i64(&list[0]).ok_or_else(|| SimError::Invariant {
            reason: format!("npc_agency.tier_cadence_bounds['{tier}'][0] must be an integer"),
        })?;
        let hi = as_exact_i64(&list[1]).ok_or_else(|| SimError::Invariant {
            reason: format!("npc_agency.tier_cadence_bounds['{tier}'][1] must be an integer"),
        })?;
        if lo < 1 || hi > 12 || lo > hi {
            return Err(SimError::Invariant {
                reason: format!(
                    "npc_agency.tier_cadence_bounds['{tier}']=[{lo}, {hi}] outside 1..=12"
                ),
            });
        }
        validated_bounds.insert(tier.clone(), (lo, hi));
    }

    let cadence = agency
        .config
        .get("tier_cadence")
        .ok_or_else(|| SimError::Invariant {
            reason: "npc_agency.tier_cadence is required".to_owned(),
        })?;
    let cadence_map = cadence.as_map().ok_or_else(|| SimError::Invariant {
        reason: "npc_agency.tier_cadence must be an object".to_owned(),
    })?;
    for &req_tier in REQUIRED_TIERS {
        if !cadence_map.contains_key(req_tier) {
            return Err(SimError::Invariant {
                reason: format!("npc_agency.tier_cadence missing required tier '{req_tier}'"),
            });
        }
    }
    for (tier, dv) in cadence_map.iter() {
        let num = as_exact_i64(dv).ok_or_else(|| SimError::Invariant {
            reason: format!("npc_agency.tier_cadence['{tier}'] must be an integer"),
        })?;
        if !(1..=12).contains(&num) {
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

    check_req_i64_range(
        "npc_agency.npc_agency_keep_years",
        agency.config.get("npc_agency_keep_years"),
        1,
        100,
    )?;
    check_req_i64_range(
        "npc_agency.demote_idle_seasons",
        agency.config.get("demote_idle_seasons"),
        40,
        200,
    )?;
    check_req_i64_range(
        "npc_agency.max_npc_travel_seasons",
        agency.config.get("max_npc_travel_seasons"),
        1,
        24,
    )?;
    check_req_i64_range(
        "npc_agency.max_coloc_shortlist",
        agency.config.get("max_coloc_shortlist"),
        8,
        32,
    )?;
    check_req_i64_range(
        "npc_agency.max_coloc_encounters_per_place",
        agency.config.get("max_coloc_encounters_per_place"),
        1,
        6,
    )?;
    check_req_f64_range(
        "npc_agency.upset_chance_threshold",
        agency.config.get("upset_chance_threshold"),
        0.20,
        0.45,
    )?;
    check_req_i64_range(
        "npc_agency.ambition_reveal_attitude",
        agency.config.get("ambition_reveal_attitude"),
        -100,
        100,
    )?;
    check_req_i64_range(
        "npc_agency.rumour_window_seasons",
        agency.config.get("rumour_window_seasons"),
        1,
        40,
    )?;
    check_req_f64_range(
        "npc_agency.coloc_encounter_chance",
        agency.config.get("coloc_encounter_chance"),
        0.0,
        1.0,
    )?;
    check_req_f64_range(
        "npc_agency.mortal_agency_scale",
        agency.config.get("mortal_agency_scale"),
        0.0,
        2.0,
    )?;

    let ranks = agency
        .config
        .get("senior_and_core_ranks")
        .and_then(DataVal::as_list)
        .ok_or_else(|| SimError::Invariant {
            reason: "npc_agency.senior_and_core_ranks must be a non-empty string array".to_owned(),
        })?;
    if ranks.is_empty()
        || ranks
            .iter()
            .any(|v| v.as_str().is_none_or(|s| s.trim().is_empty()))
    {
        return Err(SimError::Invariant {
            reason: "npc_agency.senior_and_core_ranks must contain only non-empty strings"
                .to_owned(),
        });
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
        check_opt_f64_range(
            &format!("npc_agency.ambitions['{id}'].base_weight"),
            amb_map.get("base_weight"),
            0.0,
            10.0,
        )?;
        check_opt_i64_range(
            &format!("npc_agency.ambitions['{id}'].cooldown_seasons"),
            amb_map.get("cooldown_seasons"),
            0,
            40,
        )?;
        check_opt_i64_range(
            &format!("npc_agency.ambitions['{id}'].ttl_seasons"),
            amb_map.get("ttl_seasons"),
            1,
            40,
        )?;
        let r_min = check_opt_i64_range(
            &format!("npc_agency.ambitions['{id}'].realm_min"),
            amb_map.get("realm_min"),
            0,
            4,
        )?;
        let r_max = check_opt_i64_range(
            &format!("npc_agency.ambitions['{id}'].realm_max"),
            amb_map.get("realm_max"),
            0,
            4,
        )?;
        if let (Some(lo), Some(hi)) = (r_min, r_max)
            && lo > hi
        {
            return Err(SimError::Invariant {
                reason: format!("npc_agency.ambitions['{id}'] realm_min ({lo}) > realm_max ({hi})"),
            });
        }
    }
    Ok(())
}

fn check_npc_emergent_arcs(arcs: &NpcEmergentArcsDef) -> SimResult<()> {
    check_version("npc_emergent_arcs", arcs.version)?;

    if arcs.families.is_empty() {
        return Err(SimError::Invariant {
            reason: "npc_emergent_arcs.families must not be empty".to_owned(),
        });
    }
    let h_max = check_req_f64_range(
        "npc_emergent_arcs.config.arc_hard_max",
        arcs.config.get("arc_hard_max"),
        10.0,
        200.0,
    )?;
    let target = check_req_f64_range(
        "npc_emergent_arcs.config.arc_target",
        arcs.config.get("arc_target"),
        1.0,
        h_max,
    )?;
    check_req_f64_range(
        "npc_emergent_arcs.config.arc_band_min",
        arcs.config.get("arc_band_min"),
        0.0,
        target,
    )?;

    let adv_floor = check_req_f64_range(
        "npc_emergent_arcs.config.advance_floor",
        arcs.config.get("advance_floor"),
        0.05,
        0.50,
    )?;
    let adv_cap = check_req_f64_range(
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
    let mort = mort_dv.as_map().ok_or_else(|| SimError::Invariant {
        reason: "npc_emergent_arcs.config.mortality must be an object".to_owned(),
    })?;
    let esc_floor = check_req_f64_range(
        "npc_emergent_arcs.config.mortality.escape_floor",
        mort.get("escape_floor"),
        -0.50,
        0.0,
    )?;
    let esc_cap = check_req_f64_range(
        "npc_emergent_arcs.config.mortality.escape_cap",
        mort.get("escape_cap"),
        0.50,
        0.95,
    )?;
    if esc_cap < esc_floor {
        return Err(SimError::Invariant {
            reason: format!(
                "npc_emergent_arcs.config.mortality.escape_cap ({esc_cap}) < escape_floor ({esc_floor})"
            ),
        });
    }
    let fatal_floor = check_req_f64_range(
        "npc_emergent_arcs.config.mortality.fatal_floor",
        mort.get("fatal_floor"),
        0.01,
        0.20,
    )?;
    let fatal_cap = check_req_f64_range(
        "npc_emergent_arcs.config.mortality.fatal_cap",
        mort.get("fatal_cap"),
        0.01,
        0.95,
    )?;
    if fatal_cap < fatal_floor {
        return Err(SimError::Invariant {
            reason: format!(
                "npc_emergent_arcs.config.mortality.fatal_cap ({fatal_cap}) < fatal_floor ({fatal_floor})"
            ),
        });
    }

    for (_, _, fam) in arcs.families.iter() {
        if !fam.base_weight.is_finite() || !(0.1..=5.0).contains(&fam.base_weight) {
            return Err(SimError::Invariant {
                reason: format!(
                    "npc_emergent_arcs.families['{}'].base_weight={} outside [0.1, 5.0]",
                    fam.id, fam.base_weight
                ),
            });
        }
        if !fam.target_share.is_finite() || !(0.05..=0.25).contains(&fam.target_share) {
            return Err(SimError::Invariant {
                reason: format!(
                    "npc_emergent_arcs.families['{}'].target_share={} outside [0.05, 0.25]",
                    fam.id, fam.target_share
                ),
            });
        }
        if fam.min_realm > 4 {
            return Err(SimError::Invariant {
                reason: format!(
                    "npc_emergent_arcs.families['{}'].min_realm={} outside 0..=4",
                    fam.id, fam.min_realm
                ),
            });
        }
    }
    Ok(())
}

fn check_dynamic_ages(ages: &DynamicAgesDef) -> SimResult<()> {
    check_version("dynamic_ages", ages.version)?;

    let era_min_years = check_req_i64_range(
        "dynamic_ages.era_min_years",
        ages.config.get("era_min_years"),
        20,
        50,
    )?;
    let era_soft_min_years = check_req_i64_range(
        "dynamic_ages.era_soft_min_years",
        ages.config.get("era_soft_min_years"),
        era_min_years,
        60,
    )?;
    let era_max_lo = (era_soft_min_years + 1).max(50);
    check_req_i64_range(
        "dynamic_ages.era_max_years",
        ages.config.get("era_max_years"),
        era_max_lo,
        120,
    )?;

    let era_margin_hi = check_req_f64_range(
        "dynamic_ages.era_margin_hi",
        ages.config.get("era_margin_hi"),
        0.0,
        0.60,
    )?;
    check_req_f64_range(
        "dynamic_ages.era_margin_lo",
        ages.config.get("era_margin_lo"),
        0.0,
        era_margin_hi,
    )?;

    if ages.archetypes.is_empty() {
        return Err(SimError::Invariant {
            reason: "dynamic_ages.archetypes must not be empty".to_owned(),
        });
    }
    let era_cap = check_opt_f64_range(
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
                let num = as_finite_f64(mv).ok_or_else(|| SimError::Invariant {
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
    let pw = pw_dv.as_map().ok_or_else(|| SimError::Invariant {
        reason: "dynamic_ages.power_weights must be an object".to_owned(),
    })?;
    for key in ["w_realms", "w_treasury", "w_territory", "w_prestige"] {
        check_req_f64_range(
            &format!("dynamic_ages.power_weights.{key}"),
            pw.get(key),
            0.1,
            10.0,
        )?;
    }
    let pr = pw
        .get("p_r")
        .and_then(DataVal::as_list)
        .ok_or_else(|| SimError::Invariant {
            reason: "dynamic_ages.power_weights.p_r must be a 5-element array".to_owned(),
        })?;
    if pr.len() != 5 {
        return Err(SimError::Invariant {
            reason: format!(
                "dynamic_ages.power_weights.p_r must have exactly 5 elements, got {}",
                pr.len()
            ),
        });
    }
    for (idx, item) in pr.iter().enumerate() {
        let num = as_finite_f64(item).ok_or_else(|| SimError::Invariant {
            reason: format!("dynamic_ages.power_weights.p_r[{idx}] must be a finite number"),
        })?;
        if num < 1.0 {
            return Err(SimError::Invariant {
                reason: format!("dynamic_ages.power_weights.p_r[{idx}]={num} must be >= 1.0"),
            });
        }
    }
    Ok(())
}
