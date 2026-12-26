//! Helper routines for [`super::sim_build`]: stack tables, misc profile fields,
//! and deduplicated state/counter compilation.

use serde_json::{Map, Value};
use sim_core::gmath;

use super::index_of_name;
use super::pack_expr::{j_bool, j_f64, j_i64, j_str, j_strings, val_as_i64};
use super::raw_expr::{compile_raw_conds, compile_raw_counter, compile_raw_state};
use crate::types::{
    Constants, MeterDef, PhuBaoDef, PhuBaoPart, Profile, TAG_NONE, TechLayerDef, fnv1a_64_nz,
    life_key_hash,
};

fn stack_pct(tab: Option<&Map<String, Value>>, el: &str, kind: &str) -> f64 {
    let Some(t) = tab else { return 0.0 };
    let mut tot = 0.0;
    for key in [
        format!("{el}|{kind}"),
        format!("{el}|*"),
        format!("*|{kind}"),
        "*|*".to_owned(),
    ] {
        if let Some(v) = t.get(&key).and_then(Value::as_f64) {
            tot += v;
        }
    }
    tot
}

/// Compiles `states` and `counters` arrays into `p`, deduplicating by `id_hash`
/// (first entry wins, matching [`super::build_compile`]).
pub(super) fn compile_states_and_counters_dedup(
    k: &Constants,
    d: &Value,
    p: &mut Profile,
) -> Result<(), String> {
    if let Some(states) = d.get("states").and_then(Value::as_array) {
        for sv in states {
            let (sd, is_start) = compile_raw_state(k, sv)?;
            if p.states
                .iter()
                .any(|existing| existing.id_hash == sd.id_hash)
            {
                continue;
            }
            let idx = p.states.len();
            p.states.push(sd);
            if is_start {
                if p.state_start_idx < 0 {
                    p.state_start_idx = idx as i32;
                }
                p.state_start_indices.push(idx);
            }
        }
    }
    if let Some(counters) = d.get("counters").and_then(Value::as_array) {
        for cv in counters {
            if cv
                .get("id")
                .and_then(Value::as_str)
                .is_some_and(|s| !s.is_empty())
            {
                let cd = compile_raw_counter(cv)?;
                if p.counter_defs
                    .iter()
                    .any(|existing| existing.id_hash == cd.id_hash)
                {
                    continue;
                }
                p.counter_defs.push(cd);
            }
        }
    }
    Ok(())
}

/// Compiles `purity`, `stack_eff`, `stack_dur`, and `stack_alias` tables into `p`.
pub(super) fn compile_stack_tables(
    k: &Constants,
    d: &Value,
    p: &mut Profile,
) -> Result<(), String> {
    let purity = d.get("purity").and_then(Value::as_object);
    let stack_eff = d.get("stack_eff").and_then(Value::as_object);
    let stack_dur = d.get("stack_dur").and_then(Value::as_object);

    if let Some(pur) = purity {
        for el_s in pur.keys() {
            if index_of_name(&k.el_names, el_s) < 0 {
                return Err(format!("sim_build: purity unknown element '{el_s}'"));
            }
        }
    }
    for (ki, kind) in ["buff", "debuff"].iter().enumerate() {
        for e in 0..k.nel {
            let el_name = &k.el_names[e];
            let mut pur = purity
                .and_then(|m| m.get(el_name))
                .and_then(Value::as_f64)
                .unwrap_or(0.0);
            if e as i32 == k.el_water && k.el_ice >= 0 {
                pur += k.water_ice_share
                    * purity
                        .and_then(|m| m.get(&k.el_names[k.el_ice as usize]))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
            } else if e as i32 == k.el_ice && k.el_water >= 0 {
                pur += k.water_ice_share
                    * purity
                        .and_then(|m| m.get(&k.el_names[k.el_water as usize]))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
            }
            let extra = stack_pct(stack_eff, el_name, kind);
            p.stack_power[ki][e] = (1.0 + k.purity_stack_power * pur) * (1.0 + extra / 100.0);
        }
    }
    if let Some(sd) = stack_dur.filter(|m| !m.is_empty()) {
        p.stack_dur_has = true;
        for (ki, kind) in ["buff", "debuff"].iter().enumerate() {
            for e in 0..k.nel {
                p.stack_dur_pct[ki][e] = stack_pct(Some(sd), &k.el_names[e], kind);
            }
        }
    }
    if let Some(al) = d.get("stack_alias").and_then(Value::as_object) {
        for (el_s, lst) in al {
            let e = index_of_name(&k.el_names, el_s);
            if e < 0 {
                return Err(format!("sim_build: stack_alias unknown element '{el_s}'"));
            }
            if let Some(arr) = lst.as_array() {
                for ev in arr {
                    let es2 = ev.as_str().unwrap_or("");
                    let e2 = index_of_name(&k.el_names, es2);
                    if e2 < 0 {
                        return Err(format!("sim_build: stack_alias unknown element '{es2}'"));
                    }
                    p.alias[e as usize].push(e2 as usize);
                    p.has_alias = true;
                }
            }
        }
    }
    Ok(())
}

/// Compiles `tech_layers`, `tags`, `life`, `meters`, `pill`, and `phu_bao` into `p`.
pub(super) fn compile_misc_fields(k: &Constants, d: &Value, p: &mut Profile) -> Result<(), String> {
    if let Some(td) = d.get("tech_layers").and_then(Value::as_object) {
        for (tid, tv) in td {
            p.tech_layers.push(TechLayerDef {
                id_hash: fnv1a_64_nz(tid),
                layer: tv.as_f64().unwrap_or(0.0),
            });
        }
    }
    if let Some(tv) = d.get("tags").and_then(Value::as_array) {
        for elem in tv {
            if let Some(ts) = elem.as_str().filter(|s| !s.is_empty()) {
                let tid = k.intern_tag(ts);
                if tid != TAG_NONE {
                    p.tags.push(tid);
                }
            }
        }
    }
    if let Some(ld) = d.get("life").and_then(Value::as_object) {
        for (lk, lv) in ld {
            p.life.push((life_key_hash(lk), lv.as_f64().unwrap_or(0.0)));
        }
    }
    if let Some(md) = d.get("meters").and_then(Value::as_object) {
        for (mid, mv) in md {
            p.meters.push(MeterDef {
                id: mid.clone(),
                id_hash: fnv1a_64_nz(mid),
                start: j_f64(mv, "start", 0.0),
                p: j_f64(mv, "p", 0.0),
            });
        }
    }
    if let Some(_pd) = d
        .get("pill")
        .and_then(Value::as_object)
        .filter(|o| !o.is_empty())
    {
        let pv = d.get("pill").unwrap_or(&Value::Null);
        let pcount = j_i64(pv, "count", 1) as i32;
        if pcount > 0 {
            let pel = j_str(pv, "element");
            let smoke_el = if pel == "water" {
                k.el_ice
            } else if pel.is_empty() {
                k.el_wood
            } else {
                index_of_name(&k.el_names, pel)
            };
            if smoke_el < 0 {
                return Err(format!("pill unknown element: {pel}"));
            }
            p.has_pill = true;
            p.pill_smoke_el = smoke_el;
            p.pill_grade = j_i64(pv, "grade", 1) as i32;
            p.pill_count = pcount;
            p.pill_fail = j_f64(pv, "fail", 0.0);
        } else {
            p.has_pill = false;
            p.pill_count = 0;
        }
    }
    if let Some(pb) = d
        .get("phu_bao")
        .filter(|x| x.is_object() && !x.as_object().is_some_and(Map::is_empty))
    {
        let tier = j_i64(pb, "tier", 2) as i32;
        let pb_id = pb
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or("phu_bao")
            .to_owned();
        if tier < 0 || (k.max_realm() >= 0 && tier > k.max_realm()) {
            return Err(format!("phu_bao {pb_id}: tier out of range"));
        }
        let mut pbd = PhuBaoDef {
            present: true,
            id: pb_id,
            tier,
            c_pb: j_f64(pb, "c_pb", 3.0),
            m_pb: pb
                .get("M_pb")
                .and_then(Value::as_f64)
                .unwrap_or_else(|| j_f64(pb, "m_pb", 45.0)),
            armed: j_bool(pb, "armed", false),
            unarmed_reason: pb
                .get("unarmed_reason")
                .and_then(Value::as_str)
                .unwrap_or("Safety Latch SAFE")
                .to_owned(),
            ready_cd_ms: pb
                .get("ready_cd_ms")
                .filter(|v| !v.is_null())
                .and_then(val_as_i64)
                .unwrap_or_else(|| gmath::ms(j_f64(pb, "ready_cd", 2.5))),
            windup_ms: j_i64(pb, "windup_ms", 0),
            qi_share: j_f64(pb, "qi_share", 0.0),
            blood_ratio: j_f64(pb, "blood_ratio", 0.50),
            uses_per_fight: j_i64(pb, "uses_per_fight", 1) as i32,
            neg_dmg_mult: j_f64(pb, "neg_dmg_mult", 1.0),
            ..PhuBaoDef::default()
        };
        pbd.id_hash = fnv1a_64_nz(&pbd.id);
        let dt_s = pb.get("dtype").and_then(Value::as_str).unwrap_or("phys");
        let dt = index_of_name(&k.dt_names, dt_s);
        if dt < 0 {
            return Err(format!("phu_bao {}: unknown dtype '{dt_s}'", pbd.id));
        }
        let el_s = j_str(pb, "element");
        let el = index_of_name(&k.el_names, el_s);
        if el < 0 {
            return Err(format!("phu_bao {}: unknown element '{el_s}'", pbd.id));
        }
        if let Some(pts) = pb
            .get("parts")
            .and_then(Value::as_array)
            .filter(|a| !a.is_empty())
        {
            for pt in pts {
                let elems = pt
                    .as_array()
                    .filter(|a| a.len() >= 3)
                    .ok_or_else(|| format!("phu_bao {}: malformed parts entry", pbd.id))?;
                let dt_p_s = elems[1].as_str().unwrap_or("");
                let el_p_s = elems[2].as_str().unwrap_or("");
                let dtype = index_of_name(&k.dt_names, dt_p_s);
                let element = index_of_name(&k.el_names, el_p_s);
                if dtype < 0 || element < 0 {
                    return Err(format!(
                        "phu_bao {}: part unknown dtype '{dt_p_s}' or element '{el_p_s}'",
                        pbd.id
                    ));
                }
                pbd.parts.push(PhuBaoPart {
                    share: elems[0].as_f64().unwrap_or(0.0),
                    dtype,
                    element,
                });
            }
        } else {
            pbd.parts.push(PhuBaoPart {
                share: 1.0,
                dtype: dt,
                element: el,
            });
        }
        if let Some(tv) = pb.get("tags").filter(|x| !x.is_null()) {
            for ts in j_strings(tv)? {
                let tid = k.intern_tag(&ts);
                if tid != TAG_NONE {
                    pbd.tags.push(tid);
                }
            }
        } else {
            pbd.tags.push(k.intern_tag("talisman"));
            pbd.tags.push(k.intern_tag("hit"));
        }
        if let Some(gs) = pb.get("guards").filter(|x| !x.is_null()) {
            pbd.guards = compile_raw_conds(k, gs)?;
        }
        if let Some(gcs) = pb.get("gate_conds").filter(|x| !x.is_null()) {
            pbd.gate_conds = compile_raw_conds(k, gcs)?;
        }
        p.has_phu_bao_conds = !pbd.guards.is_empty() || !pbd.gate_conds.is_empty();
        p.phu_bao = pbd;
    }
    Ok(())
}
