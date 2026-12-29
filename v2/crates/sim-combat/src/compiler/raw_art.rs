//! Raw authored JSON compilers for effects, counters, states, overrides, and arts.

use serde_json::Value;
use sim_core::OrdMap;

use super::pack_action::unpack_override_field;
use super::pack_expr::{
    j_bool, j_f64, j_i64, j_str, j_strings, unpack_raw_status_spec, val_as_f64_or_bool,
};
use super::raw_expr::{
    compile_raw_action, compile_raw_cond, compile_raw_conds, validate_mod_share_bounds,
};
use super::vocab::{compile_raw_read, parse_event_id, parse_mod_key};
use super::{index_of_name, req_vocab_idx};
use crate::types::{
    ArtBase, ArtDef, ArtEmpowerDef, ArtMovementDef, ArtOverrideDef, ArtStepDef, Constants,
    CounterDef, DT_LEAST_RESISTED, EffectDef, EventId, ModKV, ModKeyId, OverrideFieldKind,
    OverrideOp, Pool, ScaleDef, StateDef, TAG_NONE, apply_override, fnv1a_64_nz, rebuild_art_ctx,
};

fn is_allowed_effect_key(key: &str, allow_fixed: bool) -> bool {
    matches!(
        key,
        "id" | "on"
            | "filter"
            | "if"
            | "scale"
            | "limit"
            | "chance"
            | "held"
            | "do"
            | "name"
            | "text"
            | "source"
    ) || (allow_fixed && key == "fixed")
}

pub fn compile_raw_effect(
    k: &Constants,
    event_alias: &OrdMap<String, EventId>,
    ed: &Value,
    mut bool_mod_pos_out: Option<&mut Vec<(usize, usize)>>,
) -> Result<(EffectDef, bool), String> {
    let Some(ed_obj) = ed.as_object() else {
        return Err("effect entry must be a Dictionary".to_owned());
    };
    let eid = j_str(ed, "id");
    if eid.is_empty() {
        return Err("an Effect has no id".to_owned());
    }
    let allow_fixed = bool_mod_pos_out.is_some();
    for ks in ed_obj.keys() {
        if !is_allowed_effect_key(ks, allow_fixed) {
            return Err(format!("Effect {eid}: unknown Effect field {ks}"));
        }
    }
    let fixed = j_bool(ed, "fixed", false);
    let on_s = j_str(ed, "on");
    let on = event_alias
        .get(on_s)
        .copied()
        .or_else(|| parse_event_id(on_s))
        .ok_or_else(|| format!("Effect {eid}: event {on_s} is not in the engine"))?;
    let mut out = EffectDef {
        id: eid.to_owned(),
        id_hash: fnv1a_64_nz(eid),
        on,
        chance: j_f64(ed, "chance", 1.0),
        ..EffectDef::default()
    };
    if let Some(fv) = ed.get("filter").filter(|x| x.is_object()) {
        out.filter = Some(Box::new(super::pack_expr::unpack_filter(k, fv)?));
    }
    if let Some(iv) = ed.get("if").filter(|x| x.is_array()) {
        out.conds = compile_raw_conds(k, iv)?;
    }
    if let Some(sc) = ed.get("scale").filter(|x| x.is_object()) {
        let read = compile_raw_read(k, j_str(sc, "read"))?;
        let per = j_f64(sc, "per", 1.0);
        if per == 0.0 {
            return Err(format!("Effect {eid}: scale per cannot be 0"));
        }
        out.has_scale = true;
        out.scale = Some(Box::new(ScaleDef {
            read,
            per,
            do_floor: j_bool(sc, "floor", true),
            has_cap: sc.get("cap").is_some_and(|v| !v.is_null()),
            cap: j_f64(sc, "cap", 0.0),
        }));
    }
    if let Some(lim) = ed.get("limit").filter(|x| x.is_object()) {
        if let Some(lobj) = lim.as_object() {
            for lk in lobj.keys() {
                if !matches!(
                    lk.as_str(),
                    "per_fight" | "per_pulse" | "cooldown" | "per_firing" | "scale_per_pulse"
                ) {
                    return Err(format!("Effect {eid}: unknown limit key '{lk}'"));
                }
            }
        }
        if lim.get("per_fight").is_some_and(|x| !x.is_null()) {
            out.per_fight = j_i64(lim, "per_fight", -1) as i32;
        }
        if lim.get("per_pulse").is_some_and(|x| !x.is_null()) {
            out.per_pulse = j_i64(lim, "per_pulse", -1) as i32;
        }
        if lim.get("cooldown").is_some_and(|x| !x.is_null()) {
            out.cooldown = j_f64(lim, "cooldown", -1.0);
        }
        if lim.get("per_firing").is_some_and(|x| !x.is_null()) {
            out.per_firing = j_i64(lim, "per_firing", -1) as i32;
        }
        if lim.get("scale_per_pulse").is_some_and(|x| !x.is_null()) {
            out.scale_per_pulse = j_f64(lim, "scale_per_pulse", -1.0);
        }
    }
    if let Some(held) = ed.get("held").filter(|x| x.is_object()) {
        out.held = true;
        let hu_s = j_str(held, "until");
        out.held_until = event_alias
            .get(hu_s)
            .copied()
            .or_else(|| parse_event_id(hu_s))
            .filter(|&e| e != EventId::Always)
            .ok_or_else(|| format!("Effect {eid}: bad held_until {hu_s}"))?;
        if let Some(cv) = held.get("cap").filter(|x| !x.is_null()) {
            out.held_cap = cv.as_f64().unwrap_or(-1.0);
        }
    }
    if let Some(arr) = ed.get("do").and_then(Value::as_array) {
        out.actions.reserve_exact(arr.len());
        for av in arr {
            let mut bpos = Vec::new();
            let mut act = compile_raw_action(
                k,
                av,
                if bool_mod_pos_out.is_some() {
                    Some(&mut bpos)
                } else {
                    None
                },
            )?;
            if out.on == EventId::Always {
                act.temp_mod_filt = None;
                act.next_cost_filt = None;
            }
            let aidx = out.actions.len();
            if let Some(ref mut dst) = bool_mod_pos_out {
                for mi in bpos {
                    dst.push((aidx, mi));
                }
            }
            out.actions.push(act);
        }
    }
    Ok((out, fixed))
}

/// Compiles a raw counter definition JSON.
pub fn compile_raw_counter(cd: &Value) -> Result<CounterDef, String> {
    let id = j_str(cd, "id");
    if id.is_empty() {
        return Err("counter has no id".to_owned());
    }
    let has_cap = cd.get("cap").is_some_and(|v| !v.is_null());
    let cap = if has_cap { j_f64(cd, "cap", 0.0) } else { 0.0 };
    let (has_upkeep, upkeep_is_qi, upkeep_per_stack) =
        match cd.get("upkeep").and_then(Value::as_object) {
            Some(up) if !up.is_empty() => {
                let pool_s = up.get("pool").and_then(Value::as_str).unwrap_or("qi");
                let is_qi = match pool_s {
                    "qi" => true,
                    "hp" => false,
                    other => return Err(format!("counter {id}: unknown upkeep pool '{other}'")),
                };
                (
                    true,
                    is_qi,
                    j_f64(cd.get("upkeep").unwrap_or(&Value::Null), "per_stack", 0.0),
                )
            }
            _ => (false, false, 0.0),
        };
    Ok(CounterDef {
        id: id.to_owned(),
        id_hash: fnv1a_64_nz(id),
        cap,
        cap_int: cap as i32,
        has_cap,
        decay_per_pulse: j_f64(cd, "decay_per_pulse", 0.0),
        decay_share: j_f64(cd, "decay_share", 0.0),
        each_for: j_f64(cd, "each_for", 0.0),
        growing: j_bool(cd, "growing", false),
        has_upkeep,
        upkeep_is_qi,
        upkeep_per_stack,
    })
}

/// Compiles a raw state definition JSON, returning `(state, is_start)`.
pub fn compile_raw_state(k: &Constants, sd: &Value) -> Result<(StateDef, bool), String> {
    let id = j_str(sd, "id");
    if id.is_empty() {
        return Err("state has no id".to_owned());
    }
    let is_start = j_bool(sd, "start", false);
    let mut st = StateDef {
        id: id.to_owned(),
        id_hash: fnv1a_64_nz(id),
        ..StateDef::default()
    };
    if let Some(tv) = sd.get("tags").filter(|x| !x.is_null()) {
        for tg in j_strings(tv)? {
            let tid = k.intern_tag(&tg);
            if tid != TAG_NONE {
                st.tags.push(tid);
                if tid == k.tag_composed {
                    st.is_composed = true;
                } else if tid == k.tag_pressing {
                    st.is_pressing = true;
                } else if tid == k.tag_field {
                    st.is_field = true;
                }
            }
        }
    }
    if let Some(sm) = sd.get("mods").and_then(Value::as_object) {
        for (ks, mv) in sm {
            let mk = parse_mod_key(ks).ok_or_else(|| format!("state {id}: unknown mod {ks}"))?;
            let v = val_as_f64_or_bool(mv);
            validate_mod_share_bounds(mk, v).map_err(|e| format!("state {id}: {e}"))?;
            if mk == ModKeyId::ShieldNoWear && v > 0.0 {
                return Err(format!(
                    "state {id}: permanent shield_no_wear is not allowed in states; use shield_decay_rate"
                ));
            }
            st.mods.push(ModKV { key: mk, val: v });
            let ki = mk as usize;
            st.mod_mask[ki >> 6] |= 1_u64 << (ki & 63);
        }
    }
    if let Some(sv) = sd.get("suppress").filter(|x| !x.is_null()) {
        for aid in j_strings(sv)? {
            st.suppress_art_hashes.push(fnv1a_64_nz(&aid));
        }
    }
    let ov_el = j_str(sd, "override_element");
    if !ov_el.is_empty() {
        st.override_element = req_vocab_idx(
            &k.el_names,
            ov_el,
            &format!("state {id}: unknown override_element"),
        )?;
    }
    let sg = j_str(sd, "stance_group");
    if !sg.is_empty() {
        st.stance_group_hash = fnv1a_64_nz(sg);
    }
    if let Some(cw) = sd.get("coexists_with").filter(|x| !x.is_null()) {
        if let Some(b) = cw.as_bool() {
            st.coexists_any = b;
        } else if let Some(s) = cw.as_str() {
            if s == "*" || s == "any" {
                st.coexists_any = true;
            } else if !s.is_empty() {
                st.coexists_with_hashes.push(fnv1a_64_nz(s));
            }
        } else if let Some(arr) = cw.as_array() {
            for e in arr {
                if let Some(s) = e.as_str() {
                    if s == "*" || s == "any" {
                        st.coexists_any = true;
                    } else if !s.is_empty() {
                        st.coexists_with_hashes.push(fnv1a_64_nz(s));
                    }
                }
            }
        }
    }
    Ok((st, is_start))
}

/// Compiles a raw override dict used in `steps` or `empower`.
pub fn compile_raw_override(
    k: &Constants,
    spec: &Value,
    is_step: bool,
) -> Result<ArtOverrideDef, String> {
    let mut ov = ArtOverrideDef::default();
    let Some(obj) = spec.as_object() else {
        return Ok(ov);
    };
    for (ks, val) in obj {
        if (is_step && matches!(ks.as_str(), "unlock" | "pay" | "hp_cost"))
            || (!is_step && matches!(ks.as_str(), "if" | "pay"))
        {
            continue;
        }
        if ks == "c_mult" {
            ov.has_c_mult = true;
            ov.c_mult = val.as_f64().unwrap_or(1.0);
        } else if ks == "add_statuses" {
            if let Some(arr) = val.as_array() {
                for elem in arr {
                    ov.add_statuses.push(unpack_raw_status_spec(k, elem)?);
                }
            }
        } else if ks == "statuses" {
            let mut sts = Vec::new();
            if let Some(arr) = val.as_array() {
                for elem in arr {
                    sts.push(unpack_raw_status_spec(k, elem)?);
                }
            }
            ov.ops.push(OverrideOp {
                kind: OverrideFieldKind::Statuses,
                statuses: sts,
                ..OverrideOp::default()
            });
        } else {
            ov.ops.push(unpack_override_field(k, ks, val)?);
        }
    }
    Ok(ov)
}

/// Enforces compile-time R11 `soul_part`, `charges`, and `talisman_tier` bounds
/// matching `build_compiler.hpp:2269-2327`.
pub(super) fn validate_art_bounds(k: &Constants, base: &ArtBase) -> Result<(), String> {
    if base.charges < 1 {
        return Err(format!("{}: charges must be at least 1", base.id));
    }
    if base.soul_part > 0.30 + 1e-9 {
        return Err(format!("{}: added Soul part is over 0.30 (R11)", base.id));
    }
    if base.talisman_tier < -1 || (k.max_realm() >= 0 && base.talisman_tier > k.max_realm()) {
        return Err(format!("{}: talisman_tier out of range", base.id));
    }
    Ok(())
}

/// Context options for [`compile_raw_art_json`].
pub struct RawArtOpts<'a> {
    pub default_id: &'a str,
    pub default_mov_counter: &'a str,
    pub scope_element: &'a OrdMap<String, i32>,
    pub cost_scale: f64,
    pub file_cost_share: f64,
    pub file_cooldown: f64,
    pub base_x: Option<&'a [f64; 5]>,
    pub base_m: f64,
}

/// Compiles a raw authored art JSON entry (used by both `library.rs` and `build_compile.rs`).
pub fn compile_raw_art_json(
    k: &Constants,
    ad: &Value,
    opts: &RawArtOpts<'_>,
    offence_m_fn: impl Fn(&[f64; 5]) -> f64,
) -> Result<(ArtDef, f64, f64, bool), String> {
    let RawArtOpts {
        default_id,
        default_mov_counter,
        scope_element,
        cost_scale,
        file_cost_share,
        file_cooldown,
        base_x,
        base_m,
    } = *opts;
    let id = ad.get("id").and_then(Value::as_str).unwrap_or(default_id);
    let el_s = j_str(ad, "element");
    let mut element = index_of_name(&k.el_names, el_s);
    if element < 0 && !el_s.is_empty() {
        element = scope_element
            .get(&el_s.to_ascii_lowercase())
            .copied()
            .unwrap_or(-1);
    }
    if element < 0 {
        return Err(format!("{id}: element '{el_s}' invalid"));
    }
    let kind_s = ad
        .get("kind")
        .or_else(|| ad.get("dtype"))
        .and_then(Value::as_str)
        .unwrap_or("phys");
    let dtype = index_of_name(&k.dt_names, kind_s);
    if dtype < 0 {
        return Err(format!("{id}: dtype '{kind_s}' invalid"));
    }
    let raw_c_art = ad
        .get("c_art")
        .or_else(|| ad.get("c"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let raw_cost_share = j_f64(ad, "cost_share", file_cost_share);
    let mut m_mult = 1.0;
    let mut has_x = false;
    if let (Some(bx), Some(xv)) = (base_x, ad.get("x").filter(|x| !x.is_null()))
        && base_m > 0.0
        && let Some(arr) = xv.as_array()
    {
        has_x = true;
        let mut mx = *bx;
        for (j, slot) in mx.iter_mut().enumerate() {
            *slot += arr.get(j).and_then(Value::as_f64).unwrap_or(0.0);
        }
        m_mult = offence_m_fn(&mx) / base_m;
    }
    let (buff_n, buff_dur) = read_pair(ad.get("buff"));
    let (debuff_n, debuff_dur) = read_pair(ad.get("debuff"));
    let soul_pct = j_f64(ad, "soul_pct", 0.0);
    let is_talisman = j_bool(ad, "is_talisman", false);
    let pool = match ad.get("pool").and_then(Value::as_str).unwrap_or("qi") {
        "qi" => Pool::Qi,
        "tam_ma" => Pool::TamMa,
        "than_thuc" => Pool::ThanThuc,
        other => return Err(format!("{id}: unknown pool {other}")),
    };
    let (convert_share, convert_to) = match ad.get("convert").and_then(Value::as_object) {
        Some(cv) => {
            let sh = cv.get("share").and_then(Value::as_f64).unwrap_or(0.0);
            if sh != 0.0 {
                let cto = cv.get("to").and_then(Value::as_str).unwrap_or("");
                let dt_to = if cto == "least_resisted" {
                    DT_LEAST_RESISTED
                } else {
                    req_vocab_idx(
                        &k.dt_names,
                        cto,
                        &format!("{id}: convert to is not a damage type"),
                    )?
                };
                (sh, dt_to)
            } else {
                (0.0, -1)
            }
        }
        None => (0.0, -1),
    };
    let mut extra_elements_mask = 0_u32;
    if let Some(arr) = ad.get("extra_elements").and_then(Value::as_array) {
        for ev in arr {
            if let Some(es) = ev.as_str().filter(|s| !s.is_empty()) {
                let eel = index_of_name(&k.el_names, es);
                if !(0..32).contains(&eel) {
                    return Err(format!("{id}: unknown extra_element '{es}'"));
                }
                extra_elements_mask |= 1_u32 << (eel as u32);
            }
        }
    }
    let mut tags = Vec::new();
    let mut has_talisman_tag = false;
    let mut is_movement = false;
    if let Some(arr) = ad.get("tags").and_then(Value::as_array) {
        for tv in arr {
            if let Some(ts) = tv.as_str() {
                let tid = k.intern_tag(ts);
                if tid != TAG_NONE {
                    tags.push(tid);
                    if tid == k.tag_talisman {
                        has_talisman_tag = true;
                    }
                    if tid == k.tag_movement {
                        is_movement = true;
                    }
                }
            }
        }
    }
    let is_common_rolled = j_bool(ad, "is_common_rolled", false);
    if is_common_rolled && element > 0 && (element as usize) < k.el_names.len() {
        let en = k.el_names[element as usize].clone();
        let el_tid = k.intern_tag(&en);
        if el_tid != TAG_NONE && !tags.contains(&el_tid) {
            tags.push(el_tid);
        }
    }
    let mut art = ArtDef {
        base: ArtBase {
            id: id.to_owned(),
            id_hash: fnv1a_64_nz(id),
            group: j_str(ad, "group").to_owned(),
            group_hash: fnv1a_64_nz(j_str(ad, "group")),
            c: if soul_pct != 0.0 { 0.0 } else { raw_c_art },
            cost: if is_talisman {
                0.0
            } else {
                raw_cost_share / cost_scale
            },
            cd: j_f64(ad, "cooldown", file_cooldown),
            element,
            extra_elements_mask,
            dtype,
            m_mult,
            charges: j_i64(ad, "charges", 1) as i32,
            heal: j_f64(ad, "c_heal", 0.0),
            qi_restore: j_f64(ad, "qi_restore", 0.0),
            hp_cost: j_f64(ad, "hp_cost", 0.0),
            bypass: j_f64(ad, "bypass", 0.0),
            convert_share,
            convert_to,
            buff_n,
            buff_dur,
            debuff_n,
            debuff_dur,
            cleanse: j_i64(ad, "cleanse", 0) as i32,
            soul_pct,
            soul_part: j_f64(ad, "soul_part", 0.0),
            escape: j_f64(ad, "escape", 0.0),
            pool,
            tags,
            is_talisman,
            talisman_tier: j_i64(ad, "talisman_tier", -1) as i32,
            talisman_stock: j_i64(ad, "talisman_stock", -1) as i32,
            talisman_ward_s: j_f64(ad, "talisman_ward_s", 0.0),
            talisman_ward_dur: j_f64(ad, "talisman_ward_dur", 0.0),
            talisman_cleanse_share: j_f64(ad, "talisman_cleanse_share", 0.0),
            talisman_cleanse_curses: j_i64(ad, "talisman_cleanse_curses", 0) as i32,
            talisman_template: j_str(ad, "talisman_template").to_owned(),
            talisman_free_slot: j_bool(ad, "talisman_free_slot", false),
            talisman_cost_cd_mult: j_f64(ad, "talisman_cost_cd_mult", 1.0),
            free_slot_kind: j_str(ad, "free_slot_kind").to_owned(),
            is_common_rolled,
            has_user_guard: j_bool(ad, "has_user_guard", false),
            has_talisman_tag,
            is_movement,
            movement_counter_idx: -1,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    validate_art_bounds(k, &art.base)?;
    if let Some(arr) = ad.get("split").and_then(Value::as_array) {
        for e in arr {
            art.base.split.push(e.as_f64().unwrap_or(0.0));
        }
    }
    if let Some(sts) = ad.get("statuses").and_then(Value::as_array) {
        for elem in sts {
            art.base.statuses.push(unpack_raw_status_spec(k, elem)?);
        }
    }
    if let Some(gs) = ad.get("guards").and_then(Value::as_array) {
        for g in gs {
            art.guards.push(compile_raw_cond(k, g)?);
        }
    }
    rebuild_art_ctx(&mut art, k);
    if let Some(mvs) = ad.get("movements").and_then(Value::as_array) {
        for mvd in mvs {
            let mut actions = Vec::new();
            if let Some(do_arr) = mvd.get("do").and_then(Value::as_array) {
                for av in do_arr {
                    actions.push(compile_raw_action(k, av, None)?);
                }
            }
            let meid = format!("{}-movement", art.base.id);
            let pseudo_effect = EffectDef {
                id_hash: fnv1a_64_nz(&meid),
                id: meid,
                on: EventId::ArtFired,
                ..EffectDef::default()
            };
            art.movements.push(ArtMovementDef {
                n: j_i64(mvd, "n", 0) as i32,
                actions,
                pseudo_effect,
            });
        }
    }
    let mut mc = j_str(ad, "movement_counter").to_owned();
    if !art.movements.is_empty() && mc.is_empty() && !default_mov_counter.is_empty() {
        mc = default_mov_counter.to_owned();
    }
    art.base.movement_counter_hash = if mc.is_empty() { 0 } else { fnv1a_64_nz(&mc) };
    art.base.movement_counter = mc;
    if let Some(steps) = ad.get("steps").and_then(Value::as_array) {
        for sd in steps {
            let conds = sd
                .get("unlock")
                .map_or_else(|| Ok(Vec::new()), |u| compile_raw_conds(k, u))?;
            let mut pay = Vec::new();
            if let Some(pa) = sd.get("pay").and_then(Value::as_array) {
                for pv in pa {
                    pay.push(compile_raw_action(k, pv, None)?);
                }
            }
            let peid = format!("{}-step", art.base.id);
            let pay_effect = EffectDef {
                id_hash: fnv1a_64_nz(&peid),
                id: peid,
                on: EventId::ArtFired,
                ..EffectDef::default()
            };
            let ov = compile_raw_override(k, sd, true)?;
            let mut step_art = art.copy_for_firing();
            apply_override(&mut step_art, &ov, k);
            art.steps.push(ArtStepDef {
                conds,
                art: Some(Box::new(step_art)),
                hp_cost: j_f64(sd, "hp_cost", 0.0),
                pay,
                pay_effect,
            });
        }
    }
    if let Some(emps) = ad.get("empower").and_then(Value::as_array) {
        for ed in emps {
            let conds = ed
                .get("if")
                .map_or_else(|| Ok(Vec::new()), |u| compile_raw_conds(k, u))?;
            let mut pay = Vec::new();
            if let Some(pa) = ed.get("pay").and_then(Value::as_array) {
                for pv in pa {
                    pay.push(compile_raw_action(k, pv, None)?);
                }
            }
            let peid = format!("{}-empower", art.base.id);
            let pay_effect = EffectDef {
                id_hash: fnv1a_64_nz(&peid),
                id: peid,
                on: EventId::ArtFired,
                ..EffectDef::default()
            };
            let ov = compile_raw_override(k, ed, false)?;
            art.empower.push(ArtEmpowerDef {
                conds,
                ov,
                pay,
                pay_effect,
            });
        }
    }
    Ok((art, raw_c_art, raw_cost_share, has_x))
}

fn read_pair(v: Option<&Value>) -> (f64, f64) {
    let Some(arr) = v.and_then(Value::as_array) else {
        return (0.0, -1.0);
    };
    let n = arr.first().and_then(Value::as_f64).unwrap_or(0.0);
    let d = arr.get(1).and_then(Value::as_f64).unwrap_or(-1.0);
    (n, d)
}
