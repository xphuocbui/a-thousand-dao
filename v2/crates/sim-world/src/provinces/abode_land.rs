//! Shared Cave Abode & MapWorks element-share and density helpers (`T-045` / `RC-034`).
//!
//! Feeds Layer-2 (`qi_channel`, `spirit_grove`, `sect_array`) and active Layer-1
//! (`private_spring`, `focus_array`, `tended_abode`) works into cultivation land affinity
//! (`compute_land_match_mult`), stacked density, and Formula G herb growth (`d_eff` + shares),
//! preserving uncapped scaling (`scale-without-caps.md`).

use serde_json::Value;
use sim_core::{OrdMap, gmath};
use sim_data::{DataVal, GameData, PlaceRecord};

use super::cave_abode::{home_array_density, work_def};

const BASE_ELEMENTS: [&str; 5] = ["kim", "moc", "thuy", "hoa", "tho"];

/// Strips any `:element` suffix from a stored work key (`"qi_channel:hoa"` -> `"qi_channel"`).
#[must_use]
pub fn work_base_id(wid: &str) -> &str {
    wid.split(':').next().unwrap_or(wid)
}

/// Returns `true` when `wid` (or its base ID / `w:<base_id>`) is listed as dormant on the
/// place's abode/residence record or on `dormant_extra` (`person.extras["dormant_works"]`).
#[must_use]
pub fn is_layer1_work_dormant(
    qi: Option<&Value>,
    pid_str: &str,
    dormant_extra: Option<&Value>,
    wid: &str,
) -> bool {
    let base_id = work_base_id(wid);
    let w_key = format!("w:{base_id}");
    let w_full = format!("w:{wid}");
    let list_has = |v: Option<&Value>| -> bool {
        v.and_then(Value::as_array).is_some_and(|arr| {
            arr.iter()
                .filter_map(Value::as_str)
                .any(|d| d == wid || d == base_id || d == w_key || d == w_full)
        })
    };
    list_has(
        qi.and_then(|q| q.get("abode"))
            .and_then(|a| a.get("dormant")),
    ) || list_has(
        qi.and_then(|q| q.get("residences"))
            .and_then(|r| r.get(pid_str))
            .and_then(|rec| rec.get("dormant")),
    ) || list_has(dormant_extra)
}

fn resolve_share_work_element(wid: &str, entry: &Value) -> Option<String> {
    if let Some(el) = entry
        .get("element")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
    {
        return Some(el.to_owned());
    }
    wid.split_once(':')
        .map(|(_, el)| el.trim())
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}

fn active_work_level(entry: &Value) -> f64 {
    entry
        .get("level")
        .and_then(Value::as_f64)
        .or_else(|| entry.as_f64())
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(0.0)
}

fn add_map(map: &mut OrdMap<String, f64>, key: String, delta: f64) {
    if delta == 0.0 || !delta.is_finite() {
        return;
    }
    if let Some(slot) = map.get_mut(&key) {
        *slot += delta;
    } else {
        map.insert(key, delta);
    }
}

/// Computes `(layer2_pushes, layer1_pushes)` in share points for all active `stat == "share"`
/// works (`qi_channel` on layer 2; `private_spring` & `focus_array` on layer 1).
///
/// Uncapped per `scale-without-caps.md` and `travel-map.md` Formula B.
#[must_use]
pub fn share_work_pushes(
    gd: &GameData,
    place: &PlaceRecord,
    person_id: Option<&str>,
    dormant_extra: Option<&Value>,
) -> (OrdMap<String, f64>, OrdMap<String, f64>) {
    let mut l2_out: OrdMap<String, f64> = OrdMap::new();
    let mut l1_out: OrdMap<String, f64> = OrdMap::new();
    let Some(qi) = place.qi.as_ref() else {
        return (l2_out, l1_out);
    };
    if let Some(l2) = qi.get("layer2").and_then(Value::as_object) {
        for (wid, entry) in l2 {
            let base_id = work_base_id(wid);
            let Some(def) = work_def(gd, base_id) else {
                continue;
            };
            if def.get("stat").and_then(DataVal::as_str) != Some("share") {
                continue;
            }
            let lv = active_work_level(entry);
            let per = def
                .get("per_level")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            if lv <= 0.0 || per <= 0.0 {
                continue;
            }
            if let Some(elem) = resolve_share_work_element(wid, entry) {
                add_map(&mut l2_out, elem, per * lv);
            }
        }
    }
    if let Some(pid_str) = person_id.filter(|s| !s.is_empty())
        && let Some(mine) = qi
            .get("layer1")
            .and_then(|l1| l1.get(pid_str))
            .and_then(Value::as_object)
    {
        for (wid, entry) in mine {
            if wid == "formations" {
                continue;
            }
            if entry.get("left").and_then(Value::as_bool) == Some(true)
                || is_layer1_work_dormant(Some(qi), pid_str, dormant_extra, wid)
            {
                continue;
            }
            let base_id = work_base_id(wid);
            let Some(def) = work_def(gd, base_id) else {
                continue;
            };
            if def.get("stat").and_then(DataVal::as_str) != Some("share") {
                continue;
            }
            let lv = active_work_level(entry);
            let per = def
                .get("per_level")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0);
            if lv <= 0.0 || per <= 0.0 {
                continue;
            }
            if let Some(elem) = resolve_share_work_element(wid, entry) {
                add_map(&mut l1_out, elem, per * lv);
            }
        }
    }
    (l2_out, l1_out)
}

/// Smoothly damped, strictly monotonic, uncapped density bonus from `stat == "share"` works
/// (`qi_channel`, `private_spring`, `focus_array`).
///
/// Returns `0.0` when `share_pts <= 0.0` so places without share works see zero drift.
#[must_use]
pub fn damped_share_density(share_pts: f64) -> f64 {
    if !share_pts.is_finite() || share_pts <= 0.0 {
        return 0.0;
    }
    0.15 * gmath::ln(1.0 + share_pts / 15.0)
}

/// Returns `(layer2_share_density, layer1_share_density)` damped ambient density bonuses for
/// active `qi_channel` (layer 2) and `private_spring` / `focus_array` (layer 1).
#[must_use]
pub fn share_works_density_bonus(
    gd: &GameData,
    place: &PlaceRecord,
    person_id: Option<&str>,
    dormant_extra: Option<&Value>,
) -> (f64, f64) {
    let (l2, l1) = share_work_pushes(gd, place, person_id, dormant_extra);
    let l2_pts: f64 = l2.values().copied().sum();
    let l1_pts: f64 = l1.values().copied().sum();
    (damped_share_density(l2_pts), damped_share_density(l1_pts))
}

/// Computes effective `(base_shares, variant_shares)` combining raw `qi.shares`/`qi.variants`,
/// optional active `layer3` pushes, Layer-2 share works (`qi_channel`), and active Layer-1 share
/// works (`private_spring`, `focus_array`) without renormalizing (`travel-map.md` Formula B).
#[must_use]
pub fn effective_element_shares(
    gd: &GameData,
    place: &PlaceRecord,
    person_id: Option<&str>,
    dormant_extra: Option<&Value>,
    include_layer3: bool,
) -> (OrdMap<String, f64>, OrdMap<String, f64>) {
    let mut base: OrdMap<String, f64> = OrdMap::new();
    let mut variants: OrdMap<String, f64> = OrdMap::new();
    let Some(qi) = place.qi.as_ref().and_then(Value::as_object) else {
        return (base, variants);
    };
    if let Some(sh) = qi.get("shares").and_then(Value::as_object) {
        for (e, v) in sh {
            if let Some(val) = v.as_f64().filter(|x| x.is_finite()) {
                base.insert(e.clone(), val);
            }
        }
    }
    if let Some(vr) = qi.get("variants").and_then(Value::as_object) {
        for (e, v) in vr {
            if let Some(val) = v.as_f64().filter(|x| x.is_finite()) {
                variants.insert(e.clone(), val);
            }
        }
    }
    let apply_push = |base: &mut OrdMap<String, f64>,
                      variants: &mut OrdMap<String, f64>,
                      elem: &str,
                      delta: f64| {
        let is_base = base.contains_key(elem) || BASE_ELEMENTS.contains(&elem);
        if is_base {
            add_map(base, elem.to_owned(), delta);
        } else {
            add_map(variants, elem.to_owned(), delta);
        }
    };
    if include_layer3 && let Some(arr) = qi.get("layer3").and_then(Value::as_array) {
        for item in arr {
            if item.get("active").and_then(Value::as_bool) != Some(true) {
                continue;
            }
            if let Some(push) = item.get("push").and_then(Value::as_object) {
                for (e, v) in push {
                    if let Some(pv) = v.as_f64().filter(|x| x.is_finite() && *x != 0.0) {
                        apply_push(&mut base, &mut variants, e, pv);
                    }
                }
            }
        }
    }
    let (l2_pushes, l1_pushes) = share_work_pushes(gd, place, person_id, dormant_extra);
    for (e, pv) in l2_pushes.iter().chain(l1_pushes.iter()) {
        apply_push(&mut base, &mut variants, e, *pv);
    }
    (base, variants)
}

/// Computes effective density `d_eff` for Formula G herb fit & herb aging, folding in:
/// - base `land_density` (`place.density`),
/// - active Layer-3 `dD` (capped by `density_cap_l3`),
/// - Layer-2 density works (`spirit_grove`, `sect_array`) + damped `qi_channel` share density,
/// - active Layer-1 density works (`tended_abode`) + damped `private_spring` / `focus_array`
///   share density + `home_array_density` (when `person_id` is supplied).
#[must_use]
pub fn herb_effective_density(
    gd: &GameData,
    place: &PlaceRecord,
    person_id: Option<&str>,
    dormant_extra: Option<&Value>,
) -> f64 {
    let qi = place.qi.as_ref().and_then(Value::as_object);
    let base_d = qi
        .and_then(|q| q.get("land_density"))
        .and_then(Value::as_f64)
        .or(place.density)
        .unwrap_or(1.0);
    let l3_cap = gd
        .world_map_config
        .match_rules
        .get("density_cap_l3")
        .and_then(DataVal::as_f64)
        .unwrap_or(1.0);
    let l3_d = qi
        .and_then(|q| q.get("layer3"))
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter(|it| it.get("active").and_then(Value::as_bool) == Some(true))
        .filter_map(|it| it.get("dD").and_then(Value::as_f64))
        .sum::<f64>()
        .min(l3_cap);

    let density_per = |wid: &str| -> f64 {
        work_def(gd, work_base_id(wid))
            .filter(|w| w.get("stat").and_then(DataVal::as_str) == Some("density"))
            .and_then(|w| w.get("per_level").and_then(DataVal::as_f64))
            .unwrap_or(0.0)
    };
    let l2_works_d: f64 = qi
        .and_then(|q| q.get("layer2"))
        .and_then(Value::as_object)
        .into_iter()
        .flatten()
        .map(|(wid, entry)| density_per(wid) * active_work_level(entry))
        .sum();
    let l1_works_d: f64 = person_id
        .filter(|s| !s.is_empty())
        .and_then(|pid_str| {
            let mine = qi?.get("layer1")?.get(pid_str)?.as_object()?;
            let mut sum = 0.0_f64;
            for (wid, entry) in mine {
                if wid == "formations"
                    || entry.get("left").and_then(Value::as_bool) == Some(true)
                    || is_layer1_work_dormant(place.qi.as_ref(), pid_str, dormant_extra, wid)
                {
                    continue;
                }
                sum += density_per(wid) * active_work_level(entry);
            }
            Some(sum)
        })
        .unwrap_or(0.0);
    let home_arr_d = if person_id.is_some() {
        home_array_density(place)
    } else {
        0.0
    };
    let (l2_share_d, l1_share_d) = share_works_density_bonus(gd, place, person_id, dormant_extra);
    (base_d + l3_d + l2_works_d + l2_share_d + l1_works_d + l1_share_d + home_arr_d).max(0.0)
}
