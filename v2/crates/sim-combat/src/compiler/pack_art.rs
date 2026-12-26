//! Packed JSON unpackers for full [`ArtDef`] entries and effect lists.

use serde_json::Value;
use sim_core::OrdMap;

use super::pack_action::{unpack_action, unpack_art_base, unpack_override};
use super::pack_expr::{j_bool, j_f64, j_i64, j_str, unpack_cond, unpack_filter, unpack_scale};
use super::vocab::parse_event_id;
use crate::types::{
    ArtDef, ArtEmpowerDef, ArtMovementDef, ArtStepDef, Constants, EffectDef, EventId, Profile,
    apply_override, fnv1a_64_nz,
};

pub(super) fn unpack_full_art(
    k: &Constants,
    ad: &Value,
    counter_index: &OrdMap<String, i32>,
    state_index: &OrdMap<String, i32>,
    meter_index: &OrdMap<String, i32>,
    p: &mut Profile,
) -> Result<ArtDef, String> {
    let mut a = unpack_art_base(k, ad)?;
    if !a.base.movement_counter.is_empty() {
        a.base.movement_counter_idx = counter_index
            .get(&a.base.movement_counter)
            .copied()
            .unwrap_or(-1);
    }
    if let Some(mvs) = ad.get("movements").and_then(Value::as_array) {
        for mvd in mvs {
            let mut actions = Vec::new();
            if let Some(do_arr) = mvd
                .get("do")
                .or_else(|| mvd.get("actions"))
                .and_then(Value::as_array)
            {
                for av in do_arr {
                    actions.push(unpack_action(
                        k,
                        counter_index,
                        state_index,
                        meter_index,
                        av,
                    )?);
                }
            }
            let meid = mvd
                .get("effect_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map_or_else(|| format!("{}-movement", a.base.id), str::to_owned);
            let pseudo_effect = EffectDef {
                id_hash: fnv1a_64_nz(&meid),
                id: meid,
                on: EventId::ArtFired,
                ..EffectDef::default()
            };
            a.movements.push(ArtMovementDef {
                n: j_i64(mvd, "n", 0) as i32,
                actions,
                pseudo_effect,
            });
        }
        if !a.movements.is_empty() {
            p.has_art_movements = true;
        }
    }
    if let Some(gs) = ad.get("guards").and_then(Value::as_array) {
        for g in gs {
            a.guards.push(unpack_cond(k, counter_index, g)?);
        }
        if !a.guards.is_empty() {
            p.has_art_guards = true;
        }
    }
    if let Some(steps) = ad.get("steps").and_then(Value::as_array) {
        for sd in steps {
            let mut conds = Vec::new();
            if let Some(cv) = sd
                .get("conds")
                .or_else(|| sd.get("unlock"))
                .and_then(Value::as_array)
            {
                for c in cv {
                    conds.push(unpack_cond(k, counter_index, c)?);
                }
            }
            let mut pay = Vec::new();
            if let Some(pv) = sd.get("pay").and_then(Value::as_array) {
                for act_v in pv {
                    pay.push(unpack_action(
                        k,
                        counter_index,
                        state_index,
                        meter_index,
                        act_v,
                    )?);
                }
            }
            let peid = sd
                .get("pay_effect_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map_or_else(|| format!("{}-step", a.base.id), str::to_owned);
            let pay_effect = EffectDef {
                id_hash: fnv1a_64_nz(&peid),
                id: peid,
                on: EventId::ArtFired,
                ..EffectDef::default()
            };
            let step_art = if let Some(sa) = sd.get("art").filter(|x| x.is_object()) {
                unpack_art_base(k, sa)?
            } else if let Some(ovd) = sd
                .get("override")
                .or_else(|| sd.get("ov"))
                .filter(|x| x.is_object())
            {
                let ov = unpack_override(k, ovd)?;
                let mut cp = a.copy_for_firing();
                apply_override(&mut cp, &ov, k);
                cp
            } else {
                return Err(format!("art {} step missing art or override", a.base.id));
            };
            a.steps.push(ArtStepDef {
                conds,
                art: Some(Box::new(step_art)),
                hp_cost: j_f64(sd, "hp_cost", 0.0),
                pay,
                pay_effect,
            });
        }
        if !a.steps.is_empty() {
            p.has_art_steps_or_empower = true;
        }
    }
    if let Some(emps) = ad.get("empower").and_then(Value::as_array) {
        for ed in emps {
            let mut conds = Vec::new();
            if let Some(cv) = ed
                .get("conds")
                .or_else(|| ed.get("if"))
                .and_then(Value::as_array)
            {
                for c in cv {
                    conds.push(unpack_cond(k, counter_index, c)?);
                }
            }
            let mut pay = Vec::new();
            if let Some(pv) = ed.get("pay").and_then(Value::as_array) {
                for act_v in pv {
                    pay.push(unpack_action(
                        k,
                        counter_index,
                        state_index,
                        meter_index,
                        act_v,
                    )?);
                }
            }
            let peid = ed
                .get("pay_effect_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map_or_else(|| format!("{}-empower", a.base.id), str::to_owned);
            let pay_effect = EffectDef {
                id_hash: fnv1a_64_nz(&peid),
                id: peid,
                on: EventId::ArtFired,
                ..EffectDef::default()
            };
            let ovd = ed
                .get("override")
                .or_else(|| ed.get("ov"))
                .filter(|x| x.is_object())
                .ok_or_else(|| format!("art {} empower missing override", a.base.id))?;
            let ov = unpack_override(k, ovd)?;
            a.empower.push(ArtEmpowerDef {
                conds,
                ov,
                pay,
                pay_effect,
            });
        }
        if !a.empower.is_empty() {
            p.has_art_steps_or_empower = true;
        }
    }
    Ok(a)
}

pub(super) fn unpack_effects_list(
    k: &Constants,
    d: &Value,
    counter_index: &OrdMap<String, i32>,
    state_index: &OrdMap<String, i32>,
    meter_index: &OrdMap<String, i32>,
    p: &mut Profile,
) -> Result<(), String> {
    let Some(effs) = d.get("effects").and_then(Value::as_array) else {
        return Ok(());
    };
    let mut eid_to_idx: OrdMap<String, u32> = OrdMap::new();
    for ed in effs {
        let eid = ed
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| "effect missing id".to_owned())?;
        let on_s = ed
            .get("on")
            .and_then(Value::as_str)
            .ok_or_else(|| "effect missing on".to_owned())?;
        let on =
            parse_event_id(on_s).ok_or_else(|| format!("effect {eid}: unknown event {on_s}"))?;
        let eff_state_idx = match eid_to_idx.get(eid) {
            Some(&idx) => idx,
            None => {
                let idx = eid_to_idx.len() as u32;
                eid_to_idx.insert(eid.to_owned(), idx);
                idx
            }
        };
        let mut e = EffectDef {
            id: eid.to_owned(),
            id_hash: fnv1a_64_nz(eid),
            on,
            eff_state_idx: eff_state_idx as usize,
            per_fight: j_i64(ed, "per_fight", -1) as i32,
            per_pulse: j_i64(ed, "per_pulse", -1) as i32,
            cooldown: j_f64(ed, "cooldown", -1.0),
            per_firing: j_i64(ed, "per_firing", -1) as i32,
            scale_per_pulse: j_f64(ed, "scale_per_pulse", -1.0),
            chance: j_f64(ed, "chance", 1.0),
            held: j_bool(ed, "held", false),
            ..EffectDef::default()
        };
        if let Some(fv) = ed.get("filter").filter(|x| x.is_object()) {
            e.filter = Some(Box::new(unpack_filter(k, fv)?));
        }
        if let Some(cs) = ed.get("conds").and_then(Value::as_array) {
            e.conds.reserve_exact(cs.len());
            for cv in cs {
                e.conds.push(unpack_cond(k, counter_index, cv)?);
            }
        }
        let has_sc = ed
            .get("has_scale")
            .and_then(Value::as_bool)
            .unwrap_or_else(|| {
                ed.get("scale").is_some_and(|v| {
                    v.is_object() && !v.as_object().is_some_and(serde_json::Map::is_empty)
                })
            });
        if has_sc && let Some(sc_v) = ed.get("scale").filter(|x| x.is_object()) {
            e.scale = Some(Box::new(unpack_scale(k, counter_index, sc_v)?));
            e.has_scale = true;
        }
        if e.held {
            let hu_s = j_str(ed, "held_until");
            e.held_until = parse_event_id(hu_s)
                .filter(|&ev| ev != EventId::Always)
                .ok_or_else(|| format!("effect {eid}: bad held_until {hu_s}"))?;
            e.held_cap = j_f64(ed, "held_cap", -1.0);
        }
        if let Some(acts) = ed.get("actions").and_then(Value::as_array) {
            e.actions.reserve_exact(acts.len());
            for av in acts {
                let mut act = unpack_action(k, counter_index, state_index, meter_index, av)?;
                if e.on == EventId::Always {
                    act.temp_mod_filt = None;
                    act.next_cost_filt = None;
                }
                e.actions.push(act);
            }
        }
        p.effects.push(e);
    }
    p.n_unique_eids = eid_to_idx.len();
    Ok(())
}
