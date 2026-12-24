//! `from_sim_build` profile compiler ported from `src/gameplay/combat/fight/fighter_profile_loader.gd`.

use serde_json::{Map, Value};
use sim_core::{OrdMap, gmath};

use super::build_compile::bind_all_indices;
use super::index_of_name;
use super::pack_expr::{j_bool, j_f64, j_i64, j_str, j_strings, unpack_status_spec};
use super::raw_expr::{
    compile_raw_conds, compile_raw_counter, compile_raw_effect, compile_raw_override,
    compile_raw_state,
};
use super::vocab::parse_mod_key;
use crate::types::{
    ArtBase, ArtDef, ArtEmpowerDef, ArtMovementDef, ArtStepDef, CompanionDef, Constants,
    DT_LEAST_RESISTED, EffectDef, EventId, MAX_LAYERS, MeterDef, ModKV, PhuBaoDef, PhuBaoPart,
    Pool, Profile, ShieldDef, TAG_NONE, TechLayerDef, WardDef, WardModel, apply_override,
    fnv1a_64_nz, index_effects, life_key_hash, rebuild_art_ctx,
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

/// Compiles a fighter dictionary in the GDScript `FighterProfileLoader.from_sim_build` format.
pub fn compile_sim_build_json(k: &mut Constants, d: &Value) -> Result<Profile, String> {
    if !d.is_object() {
        return Err("sim_build: expected JSON object".to_owned());
    }
    let realm = j_i64(d, "realm", -1);
    let max_r = k.max_realm();
    if realm < 0 || realm > i64::from(max_r) {
        return Err(format!("sim_build: realm {realm} is not 0-{max_r}"));
    }
    let mut p = Profile {
        realm: realm as usize,
        m: j_f64(d, "M", 0.0),
        n_body: j_f64(d, "n_body", 0.0),
        n_qi: j_f64(d, "n_qi", 0.0),
        ward_pts: j_f64(d, "ward_pts", 0.0),
        drain: j_f64(d, "drain", 0.0),
        block: j_f64(d, "block", 0.0),
        regen_bonus: j_f64(d, "regen_bonus", 0.0),
        hregen: j_f64(d, "hregen", 0.0),
        cost_red: j_f64(d, "cost_red", 0.0),
        gain_on_hit: j_f64(d, "gain_on_hit", 0.0),
        leech_qi: j_f64(d, "leech_qi", 0.0),
        leech_hp: j_f64(d, "leech_hp", 0.0),
        hp_pay: j_f64(d, "hp_pay", 0.0),
        healing: j_f64(d, "healing", 0.0),
        art_speed_pct: j_f64(d, "art_speed_pct", 0.0),
        basic_speed_pct: j_f64(d, "basic_speed_pct", 0.0),
        opening_haste_pct: j_f64(d, "opening_haste_pct", 0.0),
        basic_coef_add: j_f64(d, "basic_coef_add", 0.0),
        ward_layer: j_f64(d, "ward_layer", 0.0),
        body_pts: j_f64(d, "body_pts", 0.0),
        body_block: j_f64(d, "body_block", 0.0),
        bs_mult: j_f64(d, "bs_mult", 1.0),
        ward_bill_pct: j_f64(d, "ward_bill_pct", 0.0),
        reserved: j_f64(d, "reserved", 0.0),
        crit: j_f64(d, "crit", 0.0),
        crit_mult: j_f64(d, "crit_mult", 1.0),
        evade: j_f64(d, "evade", 0.0),
        acc: j_f64(d, "acc", 0.0),
        body_shield: j_f64(d, "body_shield", 0.0),
        cleanse_cost: j_f64(d, "cleanse_cost", 0.0),
        cleanse_share: j_f64(d, "cleanse_share", 0.0),
        divine_sense: j_f64(d, "divine_sense", 1.0),
        soul_res: j_f64(d, "soul_res", 0.0),
        x_soul: j_f64(d, "x_soul", 0.0),
        tam_ma: j_f64(d, "tam_ma", 0.0),
        timer_resist: j_f64(d, "timer_resist", 0.0),
        stage_mult: j_f64(d, "stage_mult", 1.0),
        cleanse_pulse: j_i64(d, "cleanse_pulse", 0) as i32,
        boss: j_bool(d, "boss", false),
        formation_standing: j_bool(d, "formation_standing", false),
        base_lifespan: j_f64(d, "base_lifespan", 0.0),
        refusals: j_i64(d, "refusals", 1) as i32,
        max_art_slots: j_i64(d, "max_art_slots", 0) as i32,
        weapon_count: j_i64(d, "weapon_count", 0) as i32,
        sword_count: j_i64(d, "sword_count", 0) as i32,
        incomplete_sets: j_i64(d, "incomplete_sets", 0) as i32,
        qi_max_bonus_pct: j_f64(d, "qi_max_bonus_pct", 0.0),
        untaught_variant_elem: -1,
        ..Profile::default()
    };

    let uv_s = j_str(d, "untaught_variant_elem");
    if !uv_s.is_empty() {
        let uel = index_of_name(&k.el_names, uv_s);
        if uel < 0 {
            return Err(format!("sim_build: unknown untaught_variant_elem '{uv_s}'"));
        }
        p.untaught_variant_elem = uel;
    }
    if let Some(res_obj) = d.get("resist").and_then(Value::as_object) {
        for (dt_s, rv) in res_obj {
            let dt = index_of_name(&k.dt_names, dt_s);
            if dt < 0 {
                return Err(format!("sim_build: unknown resist dtype '{dt_s}'"));
            }
            p.resist[dt as usize] = rv.as_f64().unwrap_or(0.0);
        }
    }
    if let Some(lv) = d.get("layers").and_then(Value::as_array)
        && lv.len() == MAX_LAYERS
    {
        p.has_layers = true;
        for (i, v) in lv.iter().enumerate() {
            p.layers[i] = v.as_f64().unwrap_or(0.0);
        }
    }

    compile_stack_tables(k, d, &mut p)?;
    compile_misc_fields(k, d, &mut p)?;

    if let Some(states) = d.get("states").and_then(Value::as_array) {
        for sv in states {
            let (sd, is_start) = compile_raw_state(k, sv)?;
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
            if let Some(cid) = cv
                .get("id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
            {
                let _ = cid;
                p.counter_defs.push(compile_raw_counter(cv)?);
            }
        }
    }

    let empty_alias: OrdMap<String, EventId> = OrdMap::new();
    if let Some(effs) = d.get("effects").and_then(Value::as_array) {
        for ev in effs {
            let (eff, _) = compile_raw_effect(k, &empty_alias, ev, None)?;
            p.effects.push(eff);
        }
    }

    if let Some(arts) = d.get("arts").and_then(Value::as_array) {
        for ad in arts {
            let art = compile_sim_art(k, ad, &mut p)?;
            p.arts.push(art);
        }
    }
    if let Some(alts) = d.get("alt_arts").and_then(Value::as_array) {
        for ad in alts {
            let art = compile_sim_art(k, ad, &mut p)?;
            p.alt_arts.push(art);
        }
    }
    if let Some(comps) = d.get("companions").and_then(Value::as_array) {
        for cd in comps {
            let dt_s = cd.get("dtype").and_then(Value::as_str).unwrap_or("phys");
            let dt = index_of_name(&k.dt_names, dt_s);
            if dt < 0 {
                return Err(format!("sim_build: companion unknown dtype '{dt_s}'"));
            }
            let mut tags = Vec::new();
            if let Some(tv) = cd.get("tags").and_then(Value::as_array) {
                for t in tv {
                    if let Some(ts) = t.as_str() {
                        let tid = k.intern_tag(ts);
                        if tid != TAG_NONE {
                            tags.push(tid);
                        }
                    }
                }
            }
            p.companions.push(CompanionDef {
                c: j_f64(cd, "c", 0.0),
                dtype: dt,
                cd: j_f64(cd, "cd", k.basic_cooldown),
                comp_id: j_str(cd, "comp_id").to_owned(),
                tags,
            });
        }
    }

    if let Some(shields) = d.get("shields").and_then(Value::as_array) {
        for sd in shields {
            let mut s = ShieldDef {
                size: j_f64(sd, "size", 0.0),
                standing: j_bool(sd, "standing", true),
                pieces: j_i64(sd, "pieces", 1) as i32,
                floor_share: j_f64(sd, "floor", 0.0),
                ..ShieldDef::default()
            };
            if let Some(stops) = sd.get("stops").and_then(Value::as_object) {
                for (nm, sv) in stops {
                    if nm == "ticks" {
                        s.has_ticks = true;
                        s.ticks = sv.as_f64().unwrap_or(0.0);
                    } else {
                        let dt = index_of_name(&k.dt_names, nm);
                        if dt < 0 {
                            return Err(format!("sim_build: shield unknown stop '{nm}'"));
                        }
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
            let model = match j_str(wd, "model") {
                "drain" => WardModel::Drain,
                "per_hit" => WardModel::PerHit,
                "reserved" => WardModel::Reserved,
                "cast" => WardModel::Cast,
                other => return Err(format!("sim_build: unknown ward model '{other}'")),
            };
            let mut w = WardDef {
                model,
                block: j_f64(wd, "block", 0.0),
                shield: j_f64(wd, "shield", 0.0),
                cost: j_f64(wd, "cost", 0.0),
                drain: j_f64(wd, "drain", 0.0),
                cooldown: j_f64(wd, "cooldown", 5.0),
                up: j_f64(wd, "up", 3.0),
                evade: j_f64(wd, "evade", 0.0),
                ..WardDef::default()
            };
            if let Some(pay) = wd.get("payload").and_then(Value::as_object) {
                for (nm, pv) in pay {
                    if nm == "all" {
                        w.payload_all = pv.as_f64().unwrap_or(0.0);
                    } else {
                        let dt = index_of_name(&k.dt_names, nm);
                        if dt < 0 {
                            return Err(format!("sim_build: ward unknown payload '{nm}'"));
                        }
                        w.payload[dt as usize] = pv.as_f64().unwrap_or(0.0);
                    }
                }
            }
            p.wards.push(w);
        }
    }

    bind_all_indices(k, &mut p)?;
    index_effects(k, &mut p);
    p.has_soul_art = p
        .arts
        .iter()
        .chain(p.alt_arts.iter())
        .any(|a| a.base.soul_pct > 0.0 || a.base.soul_part > 0.0 || a.base.dtype == k.dt_soul);
    let _ = (gmath::ms(0.0), parse_mod_key, ModKV::default());
    Ok(p)
}

fn compile_stack_tables(k: &Constants, d: &Value, p: &mut Profile) -> Result<(), String> {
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

fn compile_misc_fields(k: &mut Constants, d: &Value, p: &mut Profile) -> Result<(), String> {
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
            p.has_pill = true;
            p.pill_smoke_el = smoke_el;
            p.pill_grade = j_i64(pv, "grade", 1) as i32;
            p.pill_count = pcount;
            p.pill_fail = j_f64(pv, "fail", 0.0);
        }
    }
    if let Some(pb) = d
        .get("phu_bao")
        .filter(|x| x.is_object() && !x.as_object().is_some_and(Map::is_empty))
    {
        let mut pbd = PhuBaoDef {
            present: true,
            id: pb
                .get("id")
                .and_then(Value::as_str)
                .unwrap_or("phu_bao")
                .to_owned(),
            tier: j_i64(pb, "tier", 2) as i32,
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
                .and_then(Value::as_i64)
                .unwrap_or_else(|| gmath::ms(j_f64(pb, "ready_cd", 2.5))),
            windup_ms: j_i64(pb, "windup_ms", 0),
            qi_share: j_f64(pb, "qi_share", 0.0),
            blood_ratio: j_f64(pb, "blood_ratio", 0.50),
            uses_per_fight: j_i64(pb, "uses_per_fight", 1) as i32,
            neg_dmg_mult: j_f64(pb, "neg_dmg_mult", 1.0),
            ..PhuBaoDef::default()
        };
        pbd.id_hash = fnv1a_64_nz(&pbd.id);
        let dt = index_of_name(
            &k.dt_names,
            pb.get("dtype").and_then(Value::as_str).unwrap_or("phys"),
        );
        let el = index_of_name(&k.el_names, j_str(pb, "element"));
        if let Some(pts) = pb
            .get("parts")
            .and_then(Value::as_array)
            .filter(|a| !a.is_empty())
        {
            for pt in pts {
                if let Some(arr) = pt.as_array()
                    && arr.len() >= 3
                {
                    pbd.parts.push(PhuBaoPart {
                        share: arr[0].as_f64().unwrap_or(0.0),
                        dtype: index_of_name(&k.dt_names, arr[1].as_str().unwrap_or("")),
                        element: index_of_name(&k.el_names, arr[2].as_str().unwrap_or("")),
                    });
                }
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

fn compile_sim_art(k: &mut Constants, d: &Value, p: &mut Profile) -> Result<ArtDef, String> {
    let id = j_str(d, "name");
    let el_s = j_str(d, "element");
    let element = index_of_name(&k.el_names, el_s);
    if element < 0 {
        return Err(format!("sim_build art '{id}': unknown element '{el_s}'"));
    }
    let dt_s = d.get("dtype").and_then(Value::as_str).unwrap_or("phys");
    let dtype = index_of_name(&k.dt_names, dt_s);
    if dtype < 0 {
        return Err(format!("sim_build art '{id}': unknown dtype '{dt_s}'"));
    }
    let pool = match d.get("pool").and_then(Value::as_str).unwrap_or("qi") {
        "qi" => Pool::Qi,
        "tam_ma" => Pool::TamMa,
        "than_thuc" => Pool::ThanThuc,
        other => return Err(format!("sim_build art '{id}': unknown pool '{other}'")),
    };
    let (buff_n, buff_dur) = read_pair(d.get("buff"));
    let (debuff_n, debuff_dur) = read_pair(d.get("debuff"));
    let (convert_share, convert_to) = match d.get("convert").and_then(Value::as_object) {
        Some(cv) => {
            let sh = cv.get("share").and_then(Value::as_f64).unwrap_or(0.0);
            if sh != 0.0 {
                let cto = cv.get("to").and_then(Value::as_str).unwrap_or("");
                let dt_to = if cto == "least_resisted" {
                    DT_LEAST_RESISTED
                } else {
                    index_of_name(&k.dt_names, cto)
                };
                if dt_to == -1 {
                    return Err(format!("sim_build art '{id}': unknown convert.to '{cto}'"));
                }
                (sh, dt_to)
            } else {
                (0.0, -1)
            }
        }
        None => (0.0, -1),
    };
    let mut tags = Vec::new();
    let mut has_talisman_tag = false;
    let mut is_movement = false;
    if let Some(arr) = d.get("tags").and_then(Value::as_array) {
        for tv in arr {
            if let Some(ts) = tv.as_str().filter(|s| !s.is_empty()) {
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
    let mut extra_elements_mask = 0_u32;
    if let Some(arr) = d.get("extra_elements").and_then(Value::as_array) {
        for ev in arr {
            if let Some(es) = ev.as_str().filter(|s| !s.is_empty()) {
                let eel = index_of_name(&k.el_names, es);
                if eel < 0 {
                    return Err(format!(
                        "sim_build art '{id}': unknown extra_element '{es}'"
                    ));
                }
                if eel < 32 {
                    extra_elements_mask |= 1_u32 << (eel as u32);
                }
            }
        }
    }
    let mc = j_str(d, "movement_counter").to_owned();
    let mut art = ArtDef {
        base: ArtBase {
            id: id.to_owned(),
            id_hash: fnv1a_64_nz(id),
            group: j_str(d, "group").to_owned(),
            group_hash: fnv1a_64_nz(j_str(d, "group")),
            c: j_f64(d, "c", 0.0),
            cost: j_f64(d, "cost", 0.0),
            cd: j_f64(d, "cd", 0.0),
            element,
            extra_elements_mask,
            dtype,
            m_mult: j_f64(d, "m_mult", 1.0),
            charges: j_i64(d, "charges", 1).max(1) as i32,
            heal: j_f64(d, "heal", 0.0),
            qi_restore: j_f64(d, "qi_restore", 0.0),
            hp_cost: j_f64(d, "hp_cost", 0.0),
            bypass: j_f64(d, "bypass", 0.0),
            convert_share,
            convert_to,
            buff_n,
            buff_dur,
            debuff_n,
            debuff_dur,
            cleanse: j_i64(d, "cleanse", 0) as i32,
            soul_pct: j_f64(d, "soul_pct", 0.0),
            soul_part: j_f64(d, "soul_part", 0.0),
            escape: j_f64(d, "escape", 0.0),
            pool,
            tags,
            is_talisman: j_bool(d, "is_talisman", false),
            talisman_tier: j_i64(d, "talisman_tier", -1) as i32,
            talisman_stock: j_i64(d, "talisman_stock", -1) as i32,
            talisman_ward_s: j_f64(d, "talisman_ward_s", 0.0),
            talisman_ward_dur: j_f64(d, "talisman_ward_dur", 0.0),
            talisman_cleanse_share: j_f64(d, "talisman_cleanse_share", 0.0),
            talisman_cleanse_curses: j_i64(d, "talisman_cleanse_curses", 0) as i32,
            talisman_template: j_str(d, "talisman_template").to_owned(),
            talisman_free_slot: j_bool(d, "talisman_free_slot", false),
            talisman_cost_cd_mult: j_f64(d, "talisman_cost_cd_mult", 1.0),
            free_slot_kind: j_str(d, "free_slot_kind").to_owned(),
            is_common_rolled: j_bool(d, "is_common_rolled", false),
            has_user_guard: j_bool(d, "has_user_guard", false),
            has_talisman_tag,
            is_movement,
            movement_counter_hash: if mc.is_empty() { 0 } else { fnv1a_64_nz(&mc) },
            movement_counter: mc,
            movement_counter_idx: -1,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    if let Some(sp) = d.get("split").and_then(Value::as_array) {
        for v in sp {
            art.base.split.push(v.as_f64().unwrap_or(0.0));
        }
    }
    if let Some(sts) = d.get("statuses").and_then(Value::as_array) {
        for elem in sts {
            art.base.statuses.push(unpack_status_spec(k, elem, true)?);
        }
    }
    if let Some(gs) = d.get("guards").filter(|x| !x.is_null()) {
        art.guards = compile_raw_conds(k, gs)?;
        if !art.guards.is_empty() {
            p.has_art_guards = true;
        }
    }
    rebuild_art_ctx(&mut art, k);

    let empty_alias: OrdMap<String, EventId> = OrdMap::new();
    if let Some(mvs) = d.get("movements").and_then(Value::as_array) {
        for mvd in mvs {
            let mut actions = Vec::new();
            if let Some(do_arr) = mvd.get("do").and_then(Value::as_array) {
                let pseudo = serde_json::json!({
                    "id": format!("{id}-movement"),
                    "on": "art_fired",
                    "do": do_arr,
                });
                actions = compile_raw_effect(k, &empty_alias, &pseudo, None)?
                    .0
                    .actions;
            }
            let meid = format!("{id}-movement");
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
        if !art.movements.is_empty() {
            p.has_art_movements = true;
        }
    }
    if let Some(steps) = d.get("steps").and_then(Value::as_array) {
        for sd in steps {
            let conds = sd
                .get("unlock")
                .map_or_else(|| Ok(Vec::new()), |u| compile_raw_conds(k, u))?;
            let pay = match sd.get("pay").and_then(Value::as_array) {
                Some(pa) if !pa.is_empty() => {
                    let pseudo = serde_json::json!({
                        "id": format!("{id}-step"),
                        "on": "art_fired",
                        "do": pa,
                    });
                    compile_raw_effect(k, &empty_alias, &pseudo, None)?
                        .0
                        .actions
                }
                _ => Vec::new(),
            };
            let peid = format!("{id}-step");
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
        if !art.steps.is_empty() {
            p.has_art_steps_or_empower = true;
        }
    }
    if let Some(emps) = d.get("empower").and_then(Value::as_array) {
        for ed in emps {
            let conds = ed
                .get("if")
                .map_or_else(|| Ok(Vec::new()), |u| compile_raw_conds(k, u))?;
            let pay = match ed.get("pay").and_then(Value::as_array) {
                Some(pa) if !pa.is_empty() => {
                    let pseudo = serde_json::json!({
                        "id": format!("{id}-empower"),
                        "on": "art_fired",
                        "do": pa,
                    });
                    compile_raw_effect(k, &empty_alias, &pseudo, None)?
                        .0
                        .actions
                }
                _ => Vec::new(),
            };
            let peid = format!("{id}-empower");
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
        if !art.empower.is_empty() {
            p.has_art_steps_or_empower = true;
        }
    }
    Ok(art)
}

fn read_pair(v: Option<&Value>) -> (f64, f64) {
    let Some(arr) = v.and_then(Value::as_array) else {
        return (0.0, -1.0);
    };
    let n = arr.first().and_then(Value::as_f64).unwrap_or(0.0);
    let d = arr
        .get(1)
        .and_then(|x| if x.is_null() { None } else { x.as_f64() })
        .unwrap_or(-1.0);
    (n, d)
}
