//! Authoritative player Spirit Herb (`linh thao`) seasonal aging (`RC16-5B-02`).
//!
//! Mirrors oracle `herb_field.gd:220-255`, `herb_fit.gd:100-172`, and
//! `great_projects_perks.gd:651-665`:
//! - Unbounded aging for active planted plots (`0 <= plot < plot_count`) — zero `mature + 16` cap.
//! - Unplanted inventory herbs (`plot: None` or `plot < 0`) never age as planted; only Cap #12
//!   ages them at `years * cap12_rate`.
//! - Frozen plots (`plot >= plot_count`) do not grow.
//! - Multiplies by `HerbFit.growth * private_field_age_mult(linh_dien)` and applies Spirit Garden
//!   (`#6496`) one-time `+1` season ripening bonus (`spirit_garden_applied`).

use serde_json::Value;
use sim_core::{PersonId, PlaceId};
use sim_data::{DataVal, GameData, HerbDef, PersonRecord, PlaceRecord};
use sim_rules::character::LinhCan;
use sim_rules::character::rules::field_plots;
use sim_rules::character::stat_sheet::StatSheet;
use sim_state::{WorldDb, parse_prefixed_id};
use sim_world::provinces::{a_cap, check_gp_access, effective_stage, is_gp_complete_active};

/// Parses a planted plot index (`>= 0`). Returns `None` for unplanted `None`, `Null`, or `-1`.
#[must_use]
pub(crate) fn parse_plot_index(val: Option<&Value>) -> Option<usize> {
    let v = val?;
    let raw = v
        .as_u64()
        .or_else(|| v.as_i64().and_then(|n| u64::try_from(n).ok()))
        .or_else(|| {
            v.as_f64()
                .filter(|f| f.is_finite() && *f >= 0.0)
                .map(|f| f.floor() as u64)
        })?;
    usize::try_from(raw).ok()
}

fn climate_band(x: f64, ideal: f64, tol: f64, fall: f64) -> f64 {
    let excess = ((x - ideal).abs() - tol).max(0.0);
    (1.0 - excess / fall.max(1e-6)).clamp(0.0, 1.0)
}

/// Computes Formula G `HerbFit.fit(...).growth` (`herb_fit.gd:100-172`).
/// Places without `qi` or climate (`temp_c`/`rain_mm`) fall back to `1.0`.
#[must_use]
pub(crate) fn herb_fit_growth(
    gd: &GameData,
    hdef: &HerbDef,
    place_opt: Option<&PlaceRecord>,
) -> f64 {
    let Some(place) = place_opt else {
        return 1.0;
    };
    let (Some(temp_c), Some(rain_mm)) = (place.temp_c, place.rain_mm) else {
        return 1.0;
    };
    let Some(qi) = place.qi.as_ref().and_then(Value::as_object) else {
        return 1.0;
    };
    if qi.is_empty() || hdef.temp_tol <= 0.0 && hdef.rain_tol <= 0.0 && hdef.temp_ideal == 0.0 {
        return 1.0;
    }
    let cfg = &gd.items_herbs.fit;
    let cfg_f = |k: &str, d: f64| {
        cfg.get(&k.to_owned())
            .and_then(DataVal::as_f64)
            .unwrap_or(d)
    };
    let e_floor = cfg_f("elem_floor", 0.3);
    let s_full_base = cfg_f("elem_full_share", 40.0).max(1e-6);
    let s_full_var = cfg_f("elem_full_share_variant", 20.0).max(1e-6);
    let fall = cfg_f("fall", 30.0).max(1e-6);
    let g_max = cfg_f("growth_max", 1.2).max(0.0);

    let shares = qi.get("shares").and_then(Value::as_object);
    let variants = qi.get("variants").and_then(Value::as_object);
    let l3_items = qi.get("layer3").and_then(Value::as_array);
    let l3_cap = gd
        .world_map_config
        .match_rules
        .get("density_cap_l3")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let l3_d: f64 = l3_items
        .into_iter()
        .flatten()
        .filter(|it| it.get("active").and_then(Value::as_bool) == Some(true))
        .filter_map(|it| it.get("dD").and_then(Value::as_f64))
        .sum::<f64>()
        .min(l3_cap);

    let els: Vec<&str> = if !hdef.elements.is_empty() {
        hdef.elements.iter().map(String::as_str).collect()
    } else if !hdef.element.is_empty() {
        vec![hdef.element.as_str()]
    } else {
        Vec::new()
    };
    let mut f_e = -1.0_f64;
    for el in &els {
        let is_base = shares.is_some_and(|s| s.contains_key(*el));
        let mut sh_v = if is_base {
            shares
                .and_then(|s| s.get(*el))
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
        } else {
            variants
                .and_then(|v| v.get(*el))
                .and_then(Value::as_f64)
                .unwrap_or(0.0)
        };
        if let Some(arr) = l3_items {
            for item in arr {
                if item.get("active").and_then(Value::as_bool) == Some(true)
                    && let Some(pv) = item
                        .get("push")
                        .and_then(|p| p.get(*el))
                        .and_then(Value::as_f64)
                {
                    sh_v += pv;
                }
            }
        }
        let denom = if is_base { s_full_base } else { s_full_var };
        let fe_c = e_floor + (1.0 - e_floor) * (sh_v / denom).clamp(0.0, 1.0);
        if fe_c > f_e {
            f_e = fe_c;
        }
    }
    if f_e < 0.0 {
        f_e = e_floor;
    }

    let ci = &gd.world_map_config.climate_index;
    let pair = |k: &str, d0: f64, d1: f64| {
        ci.get(&k.to_owned())
            .and_then(DataVal::as_list)
            .filter(|l| l.len() >= 2)
            .map_or((d0, d1), |l| {
                (l[0].as_f64().unwrap_or(d0), l[1].as_f64().unwrap_or(d1))
            })
    };
    let (t0, t1) = pair("t_c", -20.0, 30.0);
    let (r0, r1) = pair("r_mm", 0.0, 4000.0);
    let cl_t = ((temp_c - t0) / (t1 - t0).max(1e-6) * 100.0).clamp(0.0, 100.0);
    let cl_r = ((rain_mm - r0) / (r1 - r0).max(1e-6) * 100.0).clamp(0.0, 100.0);
    let f_t = climate_band(cl_t, hdef.temp_ideal, hdef.temp_tol, fall);
    let f_r = climate_band(cl_r, hdef.rain_ideal, hdef.rain_tol, fall);

    let needs = cfg
        .get(&"density_need_by_rarity".to_owned())
        .and_then(DataVal::as_list);
    let r_idx = (hdef.rarity as usize).min(6);
    let d_need = needs
        .and_then(|l| l.get(r_idx).or_else(|| l.last()))
        .and_then(DataVal::as_f64)
        .unwrap_or([0.0, 0.0, 0.0, 1.0, 1.2, 1.5, 1.8][r_idx]);
    let base_d = qi
        .get("land_density")
        .and_then(Value::as_f64)
        .or(place.density)
        .unwrap_or(1.0);
    let d_eff = (base_d + l3_d).max(0.0);
    let f_d = if d_need <= 0.0 {
        1.0
    } else {
        let ratio = (d_eff / d_need).clamp(0.0, 1.0);
        ratio * ratio
    };
    let fit = (f_e * f_t * f_r * f_d).clamp(0.0, 1.0);
    (g_max * fit).max(0.0)
}

/// Returns completed `linh_dien` Century Terrace Microclimate private-field aging multiplier
/// (`great_projects_perks.gd:651-665`).
#[must_use]
pub(crate) fn private_field_age_mult(
    gd: &GameData,
    db: &WorldDb,
    actor_id: PersonId,
    home_id: &str,
) -> f64 {
    if home_id.is_empty() {
        return 1.0;
    }
    let Some(rec) = db
        .great_projects
        .get(&home_id.to_owned())
        .or_else(|| db.great_projects.values().find(|r| r.place_id == home_id))
    else {
        return 1.0;
    };
    if rec.kind != "linh_dien"
        || !is_gp_complete_active(rec)
        || effective_stage(rec) <= 0
        || check_gp_access(db, rec, actor_id).is_err()
    {
        return 1.0;
    }
    let perk = gd
        .great_projects
        .kinds
        .get_by_key("linh_dien")
        .map(|d| &d.perk);
    let m = perk
        .and_then(|pk| pk.get("field_age_m"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.10);
    let c = perk
        .and_then(|pk| pk.get("field_age_c"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.50);
    1.0 + a_cap(m, c, rec.refinement.max(0) as f64)
}

fn has_spirit_garden(person: &PersonRecord, sheet: Option<&StatSheet>) -> bool {
    person.tree_nodes.contains(&6496)
        || sheet.is_some_and(|s| s.has_flag("spirit_garden"))
        || person
            .extras
            .get("has_spirit_garden")
            .and_then(Value::as_bool)
            == Some(true)
}

/// Steps all player item-backed herbs for one season (`RC16-5B-02`, oracle `herb_field.gd:220-255`).
pub(super) fn step_player_herb_growth(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    player_id: PersonId,
    sheet: Option<&StatSheet>,
    growth_mult: f64,
    spy: u32,
) {
    let Some(person) = db.people.get(player_id).cloned() else {
        return;
    };
    let mult = growth_mult.max(0.0);
    let spy_f = f64::from(spy.max(1));
    let years = mult / spy_f;
    let home_id = person.home_id.as_deref().unwrap_or("");
    let home_place = parse_prefixed_id::<PlaceId>("l", home_id)
        .and_then(|lid| db.places.get(lid))
        .cloned();
    let max_plots: usize = match (gd, sheet) {
        (Some(d), Some(sh)) => {
            let base = d
                .session_actions
                .sections
                .get("field")
                .and_then(|f| f.get("base_plots"))
                .and_then(DataVal::as_i64)
                .unwrap_or(3)
                .max(1);
            let lc = LinhCan::from_person(&person);
            field_plots(&lc, d, sh, base).total.floor().max(1.0) as usize
        }
        _ => 16,
    };
    let has_sg = mult > 0.0 && has_spirit_garden(&person, sheet);
    let gp_age_mult = gd.map_or(1.0, |d| private_field_age_mult(d, db, player_id, home_id));
    let caps = sim_rules::dao::person_capabilities(&person);
    let cap12_rate = if caps.contains(&12) {
        gd.map_or(0.25, |d| {
            sim_rules::dao::capability_param_f64(d, 12, "rate", 0.25)
        })
        .max(0.0)
    } else {
        0.0
    };

    let pid_s = player_id.to_string();
    let owned_iids: Vec<sim_core::ItemId> = db.items_by_owner(&pid_s).to_vec();
    for iid in owned_iids {
        let Some(it) = db.items.get_mut(iid) else {
            continue;
        };
        if it.kind.as_deref() != Some("herb")
            || it.lost == Some(true)
            || it
                .extras
                .get("destroyed_year")
                .is_some_and(|v| !v.is_null())
        {
            continue;
        }
        if let Some(plot_idx) = parse_plot_index(it.plot.as_ref()) {
            // Spirit Herbs Rule 3: frozen out-of-range plots do not grow.
            if plot_idx >= max_plots {
                continue;
            }
            let fg = gd
                .and_then(|d| {
                    it.template_id
                        .as_deref()
                        .and_then(|tid| d.items_herbs.herbs.get_by_key(tid))
                        .map(|hdef| herb_fit_growth(d, hdef, home_place.as_ref()))
                })
                .unwrap_or(1.0);
            let sg_used = it
                .extras
                .get("spirit_garden_applied")
                .and_then(Value::as_bool)
                == Some(true);
            let eff_years = if has_sg && fg > 0.0 && !sg_used {
                it.extras
                    .insert("spirit_garden_applied".to_owned(), Value::Bool(true));
                (2.0 / spy_f) * mult
            } else {
                years
            };
            let cur_age = it.age.unwrap_or(0.0);
            // RC16-5B-02: unbounded aging (zero `mature_y + 16.0` ceiling).
            it.age = Some(cur_age + eff_years * fg * gp_age_mult);
        } else if cap12_rate > 0.0 && years > 0.0 {
            let cur_age = it.age.unwrap_or(0.0);
            it.age = Some(cur_age + years * cap12_rate);
        }
    }
}
