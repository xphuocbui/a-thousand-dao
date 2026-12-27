//! Library art override applier ported from `native/fight_core/src/build_compiler.hpp:3900-4175`.

use serde_json::Value;

use super::index_of_name;
use super::library::{LibArtEntry, LibraryData};
use super::pack_expr::unpack_raw_status_spec;
use super::raw_expr::compile_raw_conds;
use crate::types::{
    ArtDef, Constants, DT_LEAST_RESISTED, Pool, TAG_NONE, fnv1a_64_nz, rebuild_art_ctx,
};

/// Applies authored overrides onto a cloned library [`ArtDef`], rejecting unknown keys and
/// keeping `has_talisman_tag` / `is_movement` and `ctx` synchronized.
pub(super) fn apply_lib_art_overrides(
    k: &Constants,
    lib: &LibraryData,
    la: &LibArtEntry,
    ad: &Value,
    base_x: &[f64; 5],
    base_m: f64,
    a: &mut ArtDef,
) -> Result<(), String> {
    let Some(obj) = ad.as_object() else {
        return Ok(());
    };
    let mut any_override = false;
    let mut base_changed = false;
    let mut cur_c_art = la.raw_c_art;
    let mut cur_cost_share = la.raw_cost_share;
    for (ks, val) in obj {
        if ks == "lib" {
            continue;
        }
        any_override = true;
        match ks.as_str() {
            "_comment" | "adapted_copy" | "steps" | "empower" | "movements" => continue,
            "id" => {
                let s = val.as_str().unwrap_or("");
                a.base.id = s.to_owned();
                a.base.id_hash = fnv1a_64_nz(s);
                base_changed = true;
            }
            "group" => {
                let s = val.as_str().unwrap_or("");
                a.base.group = s.to_owned();
                a.base.group_hash = fnv1a_64_nz(s);
                base_changed = true;
            }
            "c_art" => {
                cur_c_art = val.as_f64().unwrap_or(cur_c_art);
                a.base.c = cur_c_art;
                base_changed = true;
            }
            "cost_share" => {
                cur_cost_share = val.as_f64().unwrap_or(0.0);
                a.base.cost = cur_cost_share / lib.cost_scale;
                base_changed = true;
            }
            "cooldown" => {
                a.base.cd = val.as_f64().unwrap_or(a.base.cd);
                base_changed = true;
            }
            "element" => {
                let es = val.as_str().unwrap_or("");
                let mut el = index_of_name(&k.el_names, es);
                if el < 0 && !es.is_empty() {
                    el = lib
                        .scope_element
                        .get(&es.to_ascii_lowercase())
                        .copied()
                        .unwrap_or(-1);
                }
                if el < 0 {
                    return Err(format!(
                        "{}: element {es} is not an engine element",
                        a.base.id
                    ));
                }
                a.base.element = el;
                base_changed = true;
            }
            "kind" => {
                let kv = val.as_str().unwrap_or("");
                if kv != "phys" && kv != "elem" {
                    return Err(format!("{}: kind must be phys or elem", a.base.id));
                }
                a.base.dtype = index_of_name(&k.dt_names, kv);
                base_changed = true;
            }
            "x" => {
                if let Some(arr) = val.as_array()
                    && base_m > 0.0
                {
                    let mut mx = *base_x;
                    for (j, slot) in mx.iter_mut().enumerate() {
                        *slot += arr.get(j).and_then(Value::as_f64).unwrap_or(0.0);
                    }
                    a.base.m_mult = lib.offence_m(&mx) / base_m;
                }
                base_changed = true;
            }
            "buff" | "debuff" => {
                let (n, dur) = match val.as_array() {
                    Some(arr) => (
                        arr.first().and_then(Value::as_f64).unwrap_or(0.0),
                        arr.get(1)
                            .filter(|v| !v.is_null())
                            .and_then(Value::as_f64)
                            .unwrap_or(-1.0),
                    ),
                    None => (0.0, -1.0),
                };
                if ks == "buff" {
                    a.base.buff_n = n;
                    a.base.buff_dur = dur;
                } else {
                    a.base.debuff_n = n;
                    a.base.debuff_dur = dur;
                }
                base_changed = true;
            }
            "c_heal" => {
                a.base.heal = val.as_f64().unwrap_or(a.base.heal);
                base_changed = true;
            }
            "qi_restore" => {
                a.base.qi_restore = val.as_f64().unwrap_or(0.0);
                base_changed = true;
            }
            "cleanse" => {
                a.base.cleanse = val
                    .as_i64()
                    .or_else(|| val.as_f64().map(|f| f as i64))
                    .unwrap_or(0) as i32;
                base_changed = true;
            }
            "hp_cost" => {
                a.base.hp_cost = val.as_f64().unwrap_or(0.0);
                base_changed = true;
            }
            "bypass" => {
                a.base.bypass = val.as_f64().unwrap_or(0.0);
                base_changed = true;
            }
            "charges" => {
                let ch = val
                    .as_i64()
                    .or_else(|| val.as_f64().map(|f| f as i64))
                    .unwrap_or(0) as i32;
                if ch < 1 {
                    return Err(format!("{}: charges must be at least 1", a.base.id));
                }
                a.base.charges = ch;
                base_changed = true;
            }
            "soul_pct" => {
                a.base.soul_pct = val.as_f64().unwrap_or(0.0);
                base_changed = true;
            }
            "soul_part" => {
                let sp = val.as_f64().unwrap_or(0.0);
                if sp > 0.30 + 1e-9 {
                    return Err(format!("{}: added Soul part is over 0.30 (R11)", a.base.id));
                }
                a.base.soul_part = sp;
                base_changed = true;
            }
            "escape" => {
                a.base.escape = val.as_f64().unwrap_or(0.0);
                base_changed = true;
            }
            "pool" => {
                let ps = val.as_str().unwrap_or("");
                a.base.pool = match ps {
                    "qi" => Pool::Qi,
                    "tam_ma" => Pool::TamMa,
                    "than_thuc" => Pool::ThanThuc,
                    _ => return Err(format!("{}: unknown pool {ps}", a.base.id)),
                };
                base_changed = true;
            }
            "split" => {
                a.base.split.clear();
                if let Some(arr) = val.as_array() {
                    a.base.split = arr.iter().filter_map(Value::as_f64).collect();
                }
                base_changed = true;
            }
            "convert" => {
                a.base.convert_share = 0.0;
                a.base.convert_to = -1;
                if let Some(cv) = val.as_object() {
                    let sh = cv.get("share").and_then(Value::as_f64).unwrap_or(0.0);
                    a.base.convert_share = sh;
                    if sh != 0.0 {
                        let cto = cv.get("to").and_then(Value::as_str).unwrap_or("");
                        let dt = if cto == "least_resisted" {
                            DT_LEAST_RESISTED
                        } else {
                            index_of_name(&k.dt_names, cto)
                        };
                        if dt < 0 && dt != DT_LEAST_RESISTED {
                            return Err(format!(
                                "{}: convert to {cto} is not a damage type",
                                a.base.id
                            ));
                        }
                        a.base.convert_to = dt;
                    }
                }
                base_changed = true;
            }
            "tags" => {
                a.base.tags.clear();
                a.base.has_talisman_tag = false;
                a.base.is_movement = false;
                if let Some(arr) = val.as_array() {
                    for tv in arr {
                        if let Some(ts) = tv.as_str() {
                            let tid = k.intern_tag(ts);
                            if tid != TAG_NONE {
                                a.base.tags.push(tid);
                                if tid == k.tag_talisman {
                                    a.base.has_talisman_tag = true;
                                }
                                if tid == k.tag_movement {
                                    a.base.is_movement = true;
                                }
                            }
                        }
                    }
                }
                base_changed = true;
            }
            "statuses" => {
                a.base.statuses.clear();
                if let Some(arr) = val.as_array() {
                    for elem in arr {
                        a.base.statuses.push(unpack_raw_status_spec(k, elem)?);
                    }
                }
                base_changed = true;
            }
            "guards" => {
                a.guards = compile_raw_conds(k, val)?;
            }
            "movement_counter" => {
                let mc = val.as_str().unwrap_or("");
                a.base.movement_counter_hash = if mc.is_empty() { 0 } else { fnv1a_64_nz(mc) };
                a.base.movement_counter = mc.to_owned();
            }
            "extra_elements" => {
                a.base.extra_elements_mask = 0;
                if let Some(arr) = val.as_array() {
                    for ev in arr {
                        let es = ev.as_str().unwrap_or("");
                        if es.is_empty() {
                            continue;
                        }
                        let eel = index_of_name(&k.el_names, es);
                        if !(0..32).contains(&eel) {
                            return Err(format!(
                                "{}: extra_element {es} is not an engine element",
                                a.base.id
                            ));
                        }
                        a.base.extra_elements_mask |= 1_u32 << (eel as u32);
                    }
                }
                base_changed = true;
            }
            "is_common_rolled" => {
                a.base.is_common_rolled = val.as_bool().unwrap_or(false);
                base_changed = true;
            }
            "has_user_guard" => {
                a.base.has_user_guard = val.as_bool().unwrap_or(false);
                base_changed = true;
            }
            "free_slot_kind" => {
                a.base.free_slot_kind = val.as_str().unwrap_or("").to_owned();
                base_changed = true;
            }
            "is_talisman" => {
                a.base.is_talisman = val.as_bool().unwrap_or(false);
                base_changed = true;
            }
            "talisman_tier" => {
                let tt = val
                    .as_i64()
                    .or_else(|| val.as_f64().map(|f| f as i64))
                    .unwrap_or(-1) as i32;
                if tt < -1 || (k.max_realm() >= 0 && tt > k.max_realm()) {
                    return Err(format!("{}: talisman_tier out of range", a.base.id));
                }
                a.base.talisman_tier = tt;
                base_changed = true;
            }
            "talisman_stock" => {
                a.base.talisman_stock = val
                    .as_i64()
                    .or_else(|| val.as_f64().map(|f| f as i64))
                    .unwrap_or(-1) as i32;
                base_changed = true;
            }
            "talisman_ward_s" => {
                a.base.talisman_ward_s = val.as_f64().unwrap_or(0.0);
                base_changed = true;
            }
            "talisman_ward_dur" => {
                a.base.talisman_ward_dur = val.as_f64().unwrap_or(0.0);
                base_changed = true;
            }
            "talisman_cleanse_share" => {
                a.base.talisman_cleanse_share = val.as_f64().unwrap_or(0.0);
                base_changed = true;
            }
            "talisman_cleanse_curses" => {
                a.base.talisman_cleanse_curses = val
                    .as_i64()
                    .or_else(|| val.as_f64().map(|f| f as i64))
                    .unwrap_or(0) as i32;
                base_changed = true;
            }
            "talisman_template" => {
                a.base.talisman_template = val.as_str().unwrap_or("").to_owned();
                base_changed = true;
            }
            "talisman_free_slot" => {
                a.base.talisman_free_slot = val.as_bool().unwrap_or(false);
                base_changed = true;
            }
            "talisman_cost_cd_mult" => {
                a.base.talisman_cost_cd_mult = val.as_f64().unwrap_or(1.0);
                base_changed = true;
            }
            other => return Err(format!("art override: unknown field {other}")),
        }
    }
    if any_override && base_changed {
        a.base.c = if a.base.soul_pct != 0.0 {
            0.0
        } else {
            cur_c_art
        };
        a.base.cost = if a.base.is_talisman {
            0.0
        } else {
            cur_cost_share / lib.cost_scale
        };
        if a.base.is_common_rolled
            && a.base.element > 0
            && (a.base.element as usize) < k.el_names.len()
        {
            let el_name = k.el_names[a.base.element as usize].clone();
            let el_tid = k.intern_tag(&el_name);
            if el_tid != TAG_NONE && !a.base.tags.contains(&el_tid) {
                a.base.tags.push(el_tid);
            }
        }
        rebuild_art_ctx(a, k);
        let m_mult = a.base.m_mult;
        let cost = a.base.cost;
        let cd = a.base.cd;
        let element = a.base.element;
        let extra_elements_mask = a.base.extra_elements_mask;
        let is_common_rolled = a.base.is_common_rolled;
        let has_user_guard = a.base.has_user_guard;
        let group = a.base.group.clone();
        let group_hash = a.base.group_hash;
        let id = a.base.id.clone();
        let id_hash = a.base.id_hash;
        for step in &mut a.steps {
            if let Some(sub) = step.art.as_deref_mut() {
                sub.base.m_mult = m_mult;
                sub.base.cost = cost;
                sub.base.cd = cd;
                sub.base.element = element;
                sub.base.extra_elements_mask = extra_elements_mask;
                sub.base.is_common_rolled = is_common_rolled;
                sub.base.has_user_guard = has_user_guard;
                sub.base.group.clone_from(&group);
                sub.base.group_hash = group_hash;
                sub.base.id.clone_from(&id);
                sub.base.id_hash = id_hash;
                rebuild_art_ctx(sub, k);
            }
        }
    }
    Ok(())
}
