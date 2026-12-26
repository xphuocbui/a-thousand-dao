//! Packed JSON [`Profile`] unpacker matching `native/fight_core/src/pack_common.hpp:3258-4634`.

use serde_json::Value;
use sim_core::{OrdMap, gmath};

use super::pack_art::{unpack_effects_list, unpack_full_art};
use super::pack_expr::{
    j_bool, j_f64, j_f64_req, j_i64, j_str, j_strings, unpack_cond, val_as_f64_or_bool, val_as_i64,
};
use super::vocab::parse_mod_key;
use super::{index_of_name, req_vocab_idx};
use crate::types::{
    CompanionDef, Constants, CounterDef, FeedDef, MAX_LAYERS, MeterDef, ModKV, PhuBaoDef,
    PhuBaoPart, Profile, ShieldDef, StateDef, TAG_NONE, TechLayerDef, WardDef, WardModel,
    fnv1a_64_nz, index_effects, life_key_hash,
};

/// Unpacks a packed fight-core JSON profile (`pack.profile_to_dict`) into [`Profile`].
pub fn unpack_profile_json(k: &Constants, d: &Value) -> Result<Profile, String> {
    if let Some(refused) = d.get("refused").and_then(Value::as_str) {
        return Err(format!("profile refused: {refused}"));
    }
    let realm_f = j_f64_req(d, "realm")?;
    let max_r = k.max_realm();
    if !realm_f.is_finite() || max_r < 0 || realm_f < 0.0 || (realm_f as i64) > i64::from(max_r) {
        return Err("realm out of range".to_owned());
    }
    let mut p = Profile {
        realm: realm_f as usize,
        m: j_f64_req(d, "m")?,
        n_body: j_f64_req(d, "n_body")?,
        n_qi: j_f64_req(d, "n_qi")?,
        crit: j_f64_req(d, "crit")?,
        crit_mult: j_f64_req(d, "crit_mult")?,
        evade: j_f64_req(d, "evade")?,
        acc: j_f64_req(d, "acc")?,
        body_shield: j_f64_req(d, "body_shield")?,
        ward_pts: j_f64_req(d, "ward_pts")?,
        ward_layer: j_f64_req(d, "ward_layer")?,
        drain: j_f64_req(d, "drain")?,
        block: j_f64_req(d, "block")?,
        body_pts: j_f64_req(d, "body_pts")?,
        body_block: j_f64_req(d, "body_block")?,
        bs_mult: j_f64_req(d, "bs_mult")?,
        regen_bonus: j_f64_req(d, "regen_bonus")?,
        hregen: j_f64_req(d, "hregen")?,
        healing: j_f64_req(d, "healing")?,
        cost_red: j_f64_req(d, "cost_red")?,
        hp_pay: j_f64_req(d, "hp_pay")?,
        gain_on_hit: j_f64_req(d, "gain_on_hit")?,
        leech_qi: j_f64_req(d, "leech_qi")?,
        leech_hp: j_f64_req(d, "leech_hp")?,
        reserved: j_f64_req(d, "reserved")?,
        stage_mult: j_f64_req(d, "stage_mult")?,
        art_speed_pct: j_f64_req(d, "art_speed_pct")?,
        basic_speed_pct: j_f64_req(d, "basic_speed_pct")?,
        opening_haste_pct: j_f64_req(d, "opening_haste_pct")?,
        ward_bill_pct: j_f64_req(d, "ward_bill_pct")?,
        cleanse_cost: j_f64_req(d, "cleanse_cost")?,
        cleanse_share: j_f64_req(d, "cleanse_share")?,
        divine_sense: j_f64_req(d, "divine_sense")?,
        soul_res: j_f64_req(d, "soul_res")?,
        x_soul: j_f64_req(d, "x_soul")?,
        tam_ma: j_f64_req(d, "tam_ma")?,
        timer_resist: j_f64_req(d, "timer_resist")?,
        basic_coef_add: j_f64_req(d, "basic_coef_add")?,
        cleanse_pulse: j_f64_req(d, "cleanse_pulse")? as i32,
        boss: j_bool(d, "boss", false),
        formation_standing: j_bool(d, "formation_standing", false),
        base_lifespan: j_f64(d, "base_lifespan", 0.0),
        has_batch_ended_listener: j_bool(d, "has_batch_ended_listener", false),
        refusals: j_i64(d, "refusals", 1) as i32,
        max_art_slots: j_i64(d, "max_art_slots", 0) as i32,
        weapon_count: j_i64(d, "weapon_count", 0) as i32,
        sword_count: j_i64(d, "sword_count", 0) as i32,
        incomplete_sets: j_i64(d, "incomplete_sets", 0) as i32,
        qi_max_bonus_pct: j_f64(d, "qi_max_bonus_pct", 0.0),
        untaught_variant_elem: -1,
        ..Profile::default()
    };
    if !p.ward_layer.is_finite() || p.ward_layer <= 0.0 {
        return Err(format!(
            "ward_layer must be finite and > 0 (got {})",
            p.ward_layer
        ));
    }
    if !p.n_body.is_finite() || p.n_body <= 0.0 {
        return Err(format!("n_body must be finite and > 0 (got {})", p.n_body));
    }
    if !p.n_qi.is_finite() || p.n_qi <= 0.0 {
        return Err(format!("n_qi must be finite and > 0 (got {})", p.n_qi));
    }
    if let Some(uv) = d.get("untaught_variant_elem").filter(|x| !x.is_null()) {
        if let Some(us) = uv.as_str().filter(|s| !s.is_empty()) {
            p.untaught_variant_elem =
                req_vocab_idx(&k.el_names, us, "untaught_variant_elem unknown element")?;
        } else if let Some(ui) = val_as_i64(uv) {
            if ui < 0 || (ui as usize) >= k.nel {
                return Err(format!("untaught_variant_elem index out of range: {ui}"));
            }
            p.untaught_variant_elem = ui as i32;
        }
    }

    let state_index = unpack_states(k, d, &mut p)?;
    let counter_index = unpack_counters(d, &mut p)?;

    if let Some(res_obj) = d.get("resist").and_then(Value::as_object) {
        for (rname, rv) in res_obj {
            let dt = index_of_name(&k.dt_names, rname);
            if dt < 0 {
                return Err(format!("resist unknown type: {rname}"));
            }
            p.resist[dt as usize] = rv.as_f64().unwrap_or(0.0);
        }
    }
    if let Some(lv) = d.get("layers").and_then(Value::as_array) {
        if lv.len() == MAX_LAYERS {
            p.has_layers = true;
            for (i, e) in lv.iter().enumerate() {
                p.layers[i] = e.as_f64().unwrap_or(0.0);
            }
        } else if !lv.is_empty() {
            return Err("layers must list 5 values".to_owned());
        }
    }
    if let Some(spw) = d.get("stack_power").and_then(Value::as_array) {
        for (ki, row) in p.stack_power.iter_mut().enumerate() {
            for (e, cell) in row.iter_mut().take(k.nel).enumerate() {
                if let Some(v) = spw.get(ki * k.nel + e).and_then(Value::as_f64) {
                    *cell = v;
                }
            }
        }
    }
    p.stack_dur_has = j_bool(d, "stack_dur_has", false);
    if p.stack_dur_has
        && let Some(sdp) = d.get("stack_dur_pct").and_then(Value::as_array)
    {
        for (ki, row) in p.stack_dur_pct.iter_mut().enumerate() {
            for (e, cell) in row.iter_mut().take(k.nel).enumerate() {
                if let Some(v) = sdp.get(ki * k.nel + e).and_then(Value::as_f64) {
                    *cell = v;
                }
            }
        }
    }
    if let Some(al) = d.get("stack_alias").and_then(Value::as_object) {
        for (el_name, lst) in al {
            let e = req_vocab_idx(&k.el_names, el_name, "stack_alias unknown element")?;
            if let Some(arr) = lst.as_array() {
                for elem in arr {
                    let e2_name = elem.as_str().unwrap_or("");
                    let e2 = req_vocab_idx(&k.el_names, e2_name, "stack_alias unknown element")?;
                    p.alias[e as usize].push(e2 as usize);
                    p.has_alias = true;
                }
            }
        }
    }
    unpack_shields_and_wards(k, d, &mut p)?;
    let meter_index = unpack_misc_profile(k, d, &mut p, &counter_index)?;

    if let Some(arts_arr) = d.get("arts").and_then(Value::as_array) {
        for ad in arts_arr {
            let art = unpack_full_art(k, ad, &counter_index, &state_index, &meter_index, &mut p)?;
            p.arts.push(art);
        }
    }
    if let Some(alt_arr) = d.get("alt_arts").and_then(Value::as_array) {
        for ad in alt_arr {
            let art = unpack_full_art(k, ad, &counter_index, &state_index, &meter_index, &mut p)?;
            p.alt_arts.push(art);
        }
    }
    if let Some(feeds) = d.get("feeds").and_then(Value::as_array) {
        for fe in feeds {
            let (from_i, to_i, ms) = if let Some(arr) = fe.as_array()
                && arr.len() >= 3
            {
                (
                    val_as_i64(&arr[0]).unwrap_or(-1),
                    val_as_i64(&arr[1]).unwrap_or(-1),
                    val_as_i64(&arr[2]).unwrap_or(0),
                )
            } else if fe.is_object() {
                (
                    fe.get("from")
                        .or_else(|| fe.get("from_slot"))
                        .and_then(val_as_i64)
                        .ok_or_else(|| "feed entry missing from/from_slot".to_owned())?,
                    fe.get("to")
                        .or_else(|| fe.get("to_slot"))
                        .and_then(val_as_i64)
                        .ok_or_else(|| "feed entry missing to/to_slot".to_owned())?,
                    j_i64(fe, "ms", 0),
                )
            } else {
                return Err("feed entry must be an Array or Dictionary".to_owned());
            };
            if from_i < 0
                || (from_i as usize) >= p.arts.len()
                || to_i < 0
                || (to_i as usize) >= p.arts.len()
            {
                return Err("feed slot out of range".to_owned());
            }
            p.feeds.push(FeedDef {
                from_slot: from_i as usize,
                to_slot: to_i as usize,
                ms,
            });
        }
    }
    if let Some(comps) = d.get("companions").and_then(Value::as_array) {
        for cd in comps {
            let dt_s = cd
                .get("dtype")
                .and_then(Value::as_str)
                .ok_or_else(|| "companion missing dtype".to_owned())?;
            let dtype = req_vocab_idx(&k.dt_names, dt_s, "companion unknown dtype")?;
            let mut tags = Vec::new();
            if let Some(tv) = cd.get("tags").filter(|x| !x.is_null()) {
                for ts in j_strings(tv)? {
                    let tid = k.intern_tag(&ts);
                    if tid != TAG_NONE {
                        tags.push(tid);
                    }
                }
            }
            p.companions.push(CompanionDef {
                c: j_f64(cd, "c", 0.0),
                dtype,
                cd: j_f64(cd, "cd", k.basic_cooldown),
                comp_id: j_str(cd, "comp_id").to_owned(),
                tags,
            });
        }
    }
    unpack_effects_list(k, d, &counter_index, &state_index, &meter_index, &mut p)?;
    index_effects(k, &mut p);
    p.has_soul_art = p
        .arts
        .iter()
        .chain(p.alt_arts.iter())
        .any(|a| a.base.soul_pct > 0.0 || a.base.soul_part > 0.0 || a.base.dtype == k.dt_soul);
    p.shrink_to_fit();
    Ok(p)
}

fn unpack_states(k: &Constants, d: &Value, p: &mut Profile) -> Result<OrdMap<String, i32>, String> {
    let mut state_index = OrdMap::new();
    let mut add_one = |sid: &str, sd: &Value| -> Result<(), String> {
        let mut st = StateDef {
            id: sid.to_owned(),
            id_hash: fnv1a_64_nz(sid),
            ..StateDef::default()
        };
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
                for ev in arr {
                    if let Some(s) = ev.as_str() {
                        if s == "*" || s == "any" {
                            st.coexists_any = true;
                        } else if !s.is_empty() {
                            st.coexists_with_hashes.push(fnv1a_64_nz(s));
                        }
                    }
                }
            }
        }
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
                let mk = parse_mod_key(ks)
                    .ok_or_else(|| format!("state {sid} unknown mod key: {ks}"))?;
                let v = val_as_f64_or_bool(mv);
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
                &format!("state {sid} unknown override_element"),
            )?;
        }
        let idx = p.states.len() as i32;
        state_index.insert(sid.to_owned(), idx);
        p.states.push(st);
        if j_bool(sd, "start", false) {
            if p.state_start_idx < 0 {
                p.state_start_idx = idx;
            }
            p.state_start_indices.push(idx as usize);
        }
        Ok(())
    };
    if let Some(st_v) = d.get("states").filter(|x| !x.is_null()) {
        if let Some(obj) = st_v.as_object() {
            for (sid, sd) in obj {
                add_one(sid, sd)?;
            }
        } else if let Some(arr) = st_v.as_array() {
            for elem in arr {
                add_one(j_str(elem, "id"), elem)?;
            }
        }
    }
    if let Some(ss) = d
        .get("state_start")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        let Some(&idx) = state_index.get(ss) else {
            return Err(format!("state_start names undefined state: {ss}"));
        };
        p.state_start_idx = idx;
    }
    Ok(state_index)
}

fn unpack_counters(d: &Value, p: &mut Profile) -> Result<OrdMap<String, i32>, String> {
    let mut counter_index = OrdMap::new();
    if let Some(cdefs) = d.get("counter_def").and_then(Value::as_object) {
        for (cid, cd) in cdefs {
            let has_cap = cd
                .get("has_cap")
                .and_then(Value::as_bool)
                .unwrap_or_else(|| cd.get("cap").is_some_and(|v| !v.is_null()));
            let cap = if has_cap { j_f64(cd, "cap", 0.0) } else { 0.0 };
            let (has_upkeep, upkeep_is_qi, upkeep_per_stack) =
                match cd.get("upkeep").and_then(Value::as_object) {
                    Some(up) if !up.is_empty() => {
                        let pool_s = up.get("pool").and_then(Value::as_str).unwrap_or("qi");
                        let is_qi = match pool_s {
                            "qi" => true,
                            "hp" => false,
                            other => {
                                return Err(format!("counter {cid} unknown upkeep pool: {other}"));
                            }
                        };
                        (
                            true,
                            is_qi,
                            j_f64(cd.get("upkeep").unwrap_or(&Value::Null), "per_stack", 0.0),
                        )
                    }
                    _ => (false, false, 0.0),
                };
            counter_index.insert(cid.clone(), p.counter_defs.len() as i32);
            p.counter_defs.push(CounterDef {
                id: cid.clone(),
                id_hash: fnv1a_64_nz(cid),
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
            });
        }
    }
    Ok(counter_index)
}

fn unpack_shields_and_wards(k: &Constants, d: &Value, p: &mut Profile) -> Result<(), String> {
    if let Some(shields) = d.get("shields").and_then(Value::as_array) {
        for sd in shields {
            let mut s = ShieldDef {
                size: j_f64(sd, "size", 0.0),
                standing: j_bool(sd, "standing", false),
                pieces: j_i64(sd, "pieces", 1) as i32,
                floor_share: j_f64(sd, "floor_share", 0.0),
                ..ShieldDef::default()
            };
            if let Some(stops) = sd.get("stops").and_then(Value::as_object) {
                for (nm, sv) in stops {
                    if nm == "ticks" {
                        s.has_ticks = true;
                        s.ticks = sv.as_f64().unwrap_or(0.0);
                    } else {
                        let dt = req_vocab_idx(&k.dt_names, nm, "shield stops unknown type")?;
                        s.has_stop[dt as usize] = true;
                        s.stops[dt as usize] = sv.as_f64().unwrap_or(0.0);
                    }
                }
            }
            p.shields.push(s);
        }
    }
    if let Some(wards) = d.get("wards").and_then(Value::as_array) {
        for wd in wards {
            let model = match j_i64(wd, "model", 0) {
                0 => WardModel::Drain,
                1 => WardModel::PerHit,
                2 => WardModel::Reserved,
                3 => WardModel::Cast,
                other => return Err(format!("ward unknown model: {other}")),
            };
            let mut w = WardDef {
                model,
                block: j_f64(wd, "block", 0.0),
                shield: j_f64(wd, "shield", 0.0),
                cost: j_f64(wd, "cost", 0.0),
                drain: j_f64(wd, "drain", 0.0),
                cooldown: j_f64(wd, "cooldown", 0.0),
                up: j_f64(wd, "up", 0.0),
                evade: j_f64(wd, "evade", 0.0),
                ..WardDef::default()
            };
            if let Some(pay) = wd.get("payload").and_then(Value::as_object) {
                for (nm, pv) in pay {
                    if nm == "all" {
                        w.payload_all = pv.as_f64().unwrap_or(0.0);
                    } else {
                        let dt = req_vocab_idx(&k.dt_names, nm, "ward payload unknown type")?;
                        w.payload[dt as usize] = pv.as_f64().unwrap_or(0.0);
                    }
                }
            }
            p.wards.push(w);
        }
    }
    Ok(())
}

fn unpack_misc_profile(
    k: &Constants,
    d: &Value,
    p: &mut Profile,
    counter_index: &OrdMap<String, i32>,
) -> Result<OrdMap<String, i32>, String> {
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
    let mut meter_index = OrdMap::new();
    if let Some(mdict) = d.get("meters").and_then(Value::as_object) {
        for (mid, md) in mdict {
            meter_index.insert(mid.clone(), p.meters.len() as i32);
            p.meters.push(MeterDef {
                id: mid.clone(),
                id_hash: fnv1a_64_nz(mid),
                start: j_f64(md, "start", 0.0),
                p: j_f64(md, "p", 0.0),
            });
        }
    }
    if let Some(tdict) = d.get("tech_layers").and_then(Value::as_object) {
        for (tid, tv) in tdict {
            p.tech_layers.push(TechLayerDef {
                id_hash: fnv1a_64_nz(tid),
                layer: val_as_i64(tv).unwrap_or(0) as f64,
            });
        }
    }
    if let Some(tv) = d.get("tags").filter(|x| !x.is_null()) {
        for ts in j_strings(tv)? {
            let tid = k.intern_tag(&ts);
            if tid != TAG_NONE {
                p.tags.push(tid);
            }
        }
    }
    if let Some(ldict) = d.get("life").and_then(Value::as_object) {
        for (lk, lv) in ldict {
            p.life.push((life_key_hash(lk), lv.as_f64().unwrap_or(0.0)));
        }
    }
    if let Some(pb) = d
        .get("phu_bao")
        .filter(|x| x.is_object() && !x.as_object().is_some_and(serde_json::Map::is_empty))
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
        if let Some(gs) = pb.get("guards").and_then(Value::as_array) {
            for g in gs {
                pbd.guards.push(unpack_cond(k, counter_index, g)?);
            }
        }
        if let Some(gcs) = pb.get("gate_conds").and_then(Value::as_array) {
            for g in gcs {
                pbd.gate_conds.push(unpack_cond(k, counter_index, g)?);
            }
        }
        p.has_phu_bao_conds = !pbd.guards.is_empty() || !pbd.gate_conds.is_empty();
        p.phu_bao = pbd;
    }
    Ok(meter_index)
}
