//! Stacked spiritual density at a person's location (`RC15-5A-48`, oracle
//! `land_qi.gd::stacked_density` + `map_works.gd::density`).

use serde_json::Value;
use sim_core::{PlaceId, gmath};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::character::stat_sheet::StatSheet;
use sim_state::{WorldDb, parse_prefixed_id};
use sim_world::provinces::{
    effective_element_shares, effective_stage, herb_effective_density, is_gp_complete_active,
    share_works_density_bonus,
};

fn num(v: Option<&Value>) -> f64 {
    v.and_then(Value::as_f64).unwrap_or(0.0)
}

fn finite_positive(v: Option<&Value>) -> f64 {
    v.and_then(Value::as_f64)
        .filter(|x| x.is_finite() && *x > 0.0)
        .unwrap_or(1.0)
}

/// Density per level of `work_id` when it is a density work, else `0`.
fn density_per_level(gd: &GameData, work_id: &str) -> f64 {
    gd.map_works
        .works
        .get(&work_id.to_owned())
        .filter(|w| w.get("stat").and_then(DataVal::as_str) == Some("density"))
        .and_then(|w| w.get("per_level").and_then(DataVal::as_f64))
        .unwrap_or(0.0)
}

fn lists_work(v: Option<&Value>, work_id: &str) -> bool {
    v.and_then(Value::as_array).is_some_and(|a| {
        a.iter()
            .filter_map(Value::as_str)
            .any(|d| d.strip_prefix("w:").unwrap_or(d) == work_id)
    })
}

/// Full density `person` cultivates in at their current location (`person.location_id`).
pub(crate) fn stacked_density(
    db: &WorldDb,
    gd: &GameData,
    person: &PersonRecord,
    sheet: &StatSheet,
) -> f64 {
    stacked_density_at(db, gd, person, sheet, person.location_id.as_deref())
}

/// Full density `person` experiences at `target_place_id`: the land (times the divine and world
/// multipliers), blessed ground (layer 3), seat and Great Project works (layer 2), the person's
/// own works, arrays, and residence furnishing (layer 1), and sheet bonuses, held to the settled
/// cap on settled land (`F-13`: allows `AbodeDetailView` to evaluate home density while away).
pub(crate) fn stacked_density_at(
    db: &WorldDb,
    gd: &GameData,
    person: &PersonRecord,
    sheet: &StatSheet,
    target_place_id: Option<&str>,
) -> f64 {
    let arrays = sheet.total("home_array_density");
    let bonus = sheet.total("density_bonus");
    let loc = target_place_id.unwrap_or("");
    let Some(place) = parse_prefixed_id::<PlaceId>("l", loc).and_then(|pl| db.places.get(pl))
    else {
        return 1.0 + arrays + bonus;
    };
    let qi = place.qi.as_ref();
    let qi_get = |k: &str| qi.and_then(|q| q.get(k));
    let base = qi_get("land_density")
        .and_then(Value::as_f64)
        .or(place.density)
        .unwrap_or(1.0);
    let divine = place
        .extras
        .get("qi_mult_divine")
        .or_else(|| qi_get("qi_mult_divine"))
        .or_else(|| qi_get("divine_qi_mult"))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite())
        .unwrap_or(1.0)
        .clamp(0.25, 5.0);
    let world = finite_positive(
        db.world
            .w_storyteller_rules
            .as_ref()
            .and_then(|r| r.get("qi_mult")),
    ) * sim_story::agency::active_era_modifier(
        db,
        "qi_mult",
        &sim_story::agency::config_loader::dynamic_ages_config_from_game_data(gd),
    );
    let land = base * divine * world;

    // Layer 3: active blessed-ground items, within their own cap.
    let l3_cap = gd
        .world_map_config
        .match_rules
        .get("density_cap_l3")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let layer3: f64 = qi_get("layer3")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter(|it| it.get("active").and_then(Value::as_bool) == Some(true))
        .map(|it| num(it.get("dD")))
        .sum::<f64>()
        .min(l3_cap);

    // Layer 2: the ground's own works, the founder's array, shared works, and the Great Project.
    let seat = qi_get("seat_array")
        .filter(|a| a.get("broken").and_then(Value::as_bool) != Some(true))
        .map_or(0.0, |a| num(a.get("density")).max(0.0));
    let shared: f64 = qi_get("layer2")
        .and_then(Value::as_object)
        .into_iter()
        .flatten()
        .map(|(id, e)| density_per_level(gd, id) * num(e.get("level")))
        .sum();
    let project = db.great_projects.get(loc);
    let project_density = project.map_or(0.0, |rec| {
        let stage = effective_stage(rec);
        if stage <= 0 {
            return 0.0;
        }
        let reach = stage as f64 + gmath::ln(1.0 + rec.refinement.max(0) as f64);
        gd.great_projects
            .kinds
            .get_by_key(&rec.kind)
            .and_then(|k| k.fields.get("per_stage"))
            .map_or(0.0, |ps| {
                ["density_d2u", "density_d2p"]
                    .iter()
                    .filter_map(|k| ps.get(k).and_then(DataVal::as_f64))
                    .sum::<f64>()
                    * reach
            })
    });
    let (l2_share_d, l1_share_d) = share_works_density_bonus(
        gd,
        place,
        Some(&person.id),
        person.extras.get("dormant_works"),
    );
    let layer2 = num(qi_get("prebuilt")) + seat + shared + project_density + l2_share_d;

    // Layer 1: the person's own density works that are neither left behind nor dormant, their
    // home arrays, and the residence furnishing.
    let own_abode = qi_get("abode").filter(|a| {
        a.get("owner").and_then(Value::as_str) == Some(person.id.as_str())
            && matches!(
                a.get("state").and_then(Value::as_str).unwrap_or("open"),
                "open" | "claimed"
            )
    });
    let residence = qi_get("residences").and_then(|r| r.get(&person.id));
    let home_rec = own_abode.or(residence);
    let own_works: f64 = qi_get("layer1")
        .and_then(|l| l.get(&person.id))
        .and_then(Value::as_object)
        .into_iter()
        .flatten()
        .filter(|(id, e)| {
            e.get("left").and_then(Value::as_bool) != Some(true)
                && !lists_work(home_rec.and_then(|r| r.get("dormant")), id)
                && !lists_work(person.extras.get("dormant_works"), id)
        })
        .map(|(id, e)| density_per_level(gd, id) * num(e.get("level")))
        .sum::<f64>()
        + if home_rec.is_some() || person.home_id.as_deref() == Some(loc) {
            l1_share_d
        } else {
            0.0
        };
    let cfg_f = |k: &str, d: f64| {
        gd.map_works
            .config
            .get(k)
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let furnish =
        cfg_f("furnish_per_grade", 0.05) * num(residence.and_then(|r| r.get("grade"))).max(0.0);
    let raw = land + layer3 + layer2 + own_works + arrays + furnish + bonus;

    if qi_get("settled").and_then(Value::as_bool) != Some(true) {
        return raw;
    }
    let mut cap = cfg_f("settled_density_cap", 1.8);
    if let Some(rec) = project.filter(|r| r.kind == "tu_linh_dai_tran" && is_gp_complete_active(r))
    {
        let perk = gd
            .great_projects
            .kinds
            .get_by_key(&rec.kind)
            .map(|k| &k.perk);
        let perk_f = |k: &str, d: f64| {
            perk.and_then(|p| p.get(k))
                .and_then(DataVal::as_f64)
                .unwrap_or(d)
        };
        let z = perk_f("settled_density_cap_c", 0.5) * (1.0 + rec.refinement.max(0) as f64);
        cap += perk_f("settled_density_cap_m", 0.30) * z / (1.0 + z);
    }
    if divine > 1.0 || world > 1.0 {
        cap = cap.max(land);
    }
    raw.min(cap)
}

/// Result of Formula G climate/element/density fit for planting & aging a spirit herb
/// (`herb_fit.gd::fit`, `RC16-5A-03`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub(crate) struct HerbFitResult {
    pub fit: f64,
    pub growth: f64,
    pub plantable: bool,
}

/// Evaluates oracle `HerbFit.fit(gd, herb, place, db)` (`src/gameplay/world/herb_fit.gd:100-165`),
/// including Layer-2 (`qi_channel`, `spirit_grove`, `sect_array`) and optional Layer-1
/// (`private_spring`, `focus_array`, `tended_abode`) abode works (`T-045` / `RC-034`).
#[must_use]
pub(crate) fn herb_fit_at_place_for(
    gd: &GameData,
    hdef: &sim_data::HerbDef,
    place: &sim_data::PlaceRecord,
    db: &WorldDb,
    person: Option<&PersonRecord>,
) -> HerbFitResult {
    let qi = place.qi.as_ref().and_then(Value::as_object);
    let (Some(qi), Some(temp_c), Some(rain_mm)) = (qi, place.temp_c, place.rain_mm) else {
        return HerbFitResult {
            fit: -1.0,
            growth: 1.0,
            plantable: true,
        };
    };
    if qi.is_empty() || hdef.temp_tol <= 0.0 || hdef.rain_tol <= 0.0 {
        return HerbFitResult {
            fit: -1.0,
            growth: 1.0,
            plantable: true,
        };
    }
    let fit_cfg = &gd.items_herbs.fit;
    let cfg_f = |k: &str, d: f64| fit_cfg.get(k).and_then(DataVal::as_f64).unwrap_or(d);
    let ci = &gd.world_map_config.climate_index;
    let pair = |key: &str, d0: f64, d1: f64| -> (f64, f64) {
        ci.get(key)
            .and_then(DataVal::as_list)
            .and_then(|l| Some((l.first()?.as_f64()?, l.get(1)?.as_f64()?)))
            .filter(|(a, b)| (b - a).abs() > 1e-9)
            .unwrap_or((d0, d1))
    };
    let (t0, t1) = pair("t_c", -20.0, 30.0);
    let (r0, r1) = pair("r_mm", 0.0, 4000.0);
    let cl_t = ((temp_c - t0) / (t1 - t0) * 100.0).clamp(0.0, 100.0);
    let cl_r = ((rain_mm - r0) / (r1 - r0) * 100.0).clamp(0.0, 100.0);

    let e_floor = cfg_f("elem_floor", 0.3);
    let s_full_base = cfg_f("elem_full_share", 40.0).max(1e-6);
    let s_full_var = cfg_f("elem_full_share_variant", 20.0).max(1e-6);
    let pid_opt = person.map(|p| p.id.as_str());
    let dormant_opt = person.and_then(|p| p.extras.get("dormant_works"));
    let (eff_base, eff_vars) = effective_element_shares(gd, place, pid_opt, dormant_opt, true);
    let raw_shares = qi.get("shares").and_then(Value::as_object);

    let mut els: Vec<&str> = if !hdef.elements.is_empty() {
        hdef.elements.iter().map(String::as_str).collect()
    } else if !hdef.element.is_empty() {
        vec![hdef.element.as_str()]
    } else {
        Vec::new()
    };
    els.retain(|e| !e.is_empty());
    let mut f_e = -1.0_f64;
    for el in &els {
        let is_base = raw_shares.is_some_and(|m| m.contains_key(*el)) || eff_base.contains_key(*el);
        let sh_v = if is_base {
            eff_base.get(*el).copied().unwrap_or(0.0)
        } else {
            eff_vars.get(*el).copied().unwrap_or(0.0)
        };
        let s_full = if is_base { s_full_base } else { s_full_var };
        let cand = e_floor + (1.0 - e_floor) * (sh_v / s_full).min(1.0);
        if cand > f_e {
            f_e = cand;
        }
    }
    if f_e < 0.0 {
        f_e = e_floor;
    }

    let fall = cfg_f("fall", 30.0).max(1e-6);
    let band = |x: f64, ideal: f64, tol: f64| -> f64 {
        (1.0 - ((x - ideal).abs() - tol).max(0.0) / fall).clamp(0.0, 1.0)
    };
    let f_t = band(cl_t, hdef.temp_ideal, hdef.temp_tol);
    let f_r = band(cl_r, hdef.rain_ideal, hdef.rain_tol);

    let d_eff = herb_effective_density(gd, place, pid_opt, dormant_opt);
    let default_needs = [0.0, 0.0, 0.0, 1.0, 1.2, 1.5, 1.8];
    let r_idx = (hdef.rarity as usize).min(default_needs.len() - 1);
    let need = fit_cfg
        .get("density_need_by_rarity")
        .and_then(DataVal::as_list)
        .and_then(|l| {
            l.get((hdef.rarity as usize).min(l.len().saturating_sub(1)))?
                .as_f64()
        })
        .unwrap_or(default_needs[r_idx]);
    let f_d = if need <= 0.0 {
        1.0
    } else {
        let ratio = (d_eff / need).clamp(0.0, 1.0);
        ratio * ratio
    };

    let mut f = f_e * f_t * f_r * f_d;
    if let Some(gp) = db.great_projects.get(&place.id)
        && gp.kind == "linh_mach_cu"
        && is_gp_complete_active(gp)
    {
        let z = 0.25 * (1.0 + gp.refinement.max(0) as f64);
        f = (f + (1.0 - f) * (z / (1.0 + z))).clamp(0.0, 1.0);
    }
    let g_max = cfg_f("growth_max", 1.2);
    let plant_floor = cfg_f("plant_floor", 0.2);
    HerbFitResult {
        fit: f,
        growth: g_max * f,
        plantable: f + 1e-9 >= plant_floor,
    }
}
