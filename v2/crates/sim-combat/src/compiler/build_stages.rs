//! Missing build-compiler stages ported from `native/fight_core/src/build_compiler.hpp`:
//! `free_slots` / `free_slots_min_cd` / slot caps, `prep_choices`, `unscoped_to_scope`,
//! `art_guards` / `plain_order`, and `pill` / `tech_layers` / `phu_bao`.

use serde_json::Value;
use sim_core::{OrdMap, gmath};

use super::build_compile::BuildState;
use super::index_of_name;
use super::library::LibraryData;
use super::pack_expr::{j_bool, j_f64, j_str};
use super::raw_expr::compile_raw_conds;
use super::vocab::{compile_raw_read, parse_raw_op};
use crate::types::{
    ActionDef, ArtDef, CondDef, Constants, EffectDef, EventId, ModKV, ModKeyId, PhuBaoDef,
    PhuBaoPart, PrepChoiceSpec, Profile, ReadKeyId, TAG_NONE, TechLayerDef, VerbId, fnv1a_64_nz,
    life_key_hash,
};

/// Returns `true` when `kind` is an allowed `free_slots` / `free_slot_kind` budget key.
pub(super) fn is_allowed_free_slot_kind(kind: &str) -> bool {
    matches!(
        kind,
        "talisman" | "artifact_active" | "escape" | "pill" | "feint" | "palm"
    )
}

/// Returns `true` when `art` qualifies for a free slot of `kind`.
fn art_matches_free_slot_kind(k: &Constants, art: &ArtDef, kind: &str) -> bool {
    if kind == "talisman" {
        return art.base.is_talisman || art.base.has_talisman_tag;
    }
    if kind == "escape" && art.base.escape > 0.0 {
        return true;
    }
    let tid = k.intern_tag(kind);
    tid != TAG_NONE && art.base.tags.contains(&tid)
}

/// Parses build-level `free_slots` budgets (`build_compiler.hpp:4955-4978`).
pub(super) fn parse_build_free_slots(d: &Value, st: &mut BuildState) -> Result<(), String> {
    let Some(fs_v) = d.get("free_slots").filter(|v| !v.is_null()) else {
        return Ok(());
    };
    let obj = fs_v
        .as_object()
        .ok_or_else(|| "free_slots must be a Dictionary".to_owned())?;
    for (fk, fv) in obj {
        if !is_allowed_free_slot_kind(fk) {
            return Err(format!("free_slots: unknown kind {fk}"));
        }
        let cnt = fv
            .as_i64()
            .or_else(|| fv.as_f64().map(|f| f as i64))
            .unwrap_or(0) as i32;
        if cnt > 0 {
            let cur = st.free_slots.get(fk).copied().unwrap_or(0);
            st.free_slots.insert(fk.clone(), cur + cnt);
            match st.free_slots_cd_rules.get_mut(fk) {
                Some(rules) => rules.push((cnt, 0.0)),
                None => {
                    st.free_slots_cd_rules.insert(fk.clone(), vec![(cnt, 0.0)]);
                }
            }
        }
    }
    Ok(())
}

/// Validates ordinary art slots, `free_slots` budgets, `free_slots_min_cd`, and `alt_arts`
/// (`build_compiler.hpp:5371-5453`). Returns the ordinary art count.
pub(super) fn validate_free_slots_and_art_caps(
    k: &Constants,
    lib: &LibraryData,
    st: &BuildState,
) -> Result<i32, String> {
    let max_art_slots = match st.max_arts_override {
        Some(cap) => st.max_art_slots(lib).min(cap).max(1),
        None => st.max_art_slots(lib),
    };
    let mut used_free_slots: OrdMap<String, i32> = OrdMap::new();
    let mut used_free_slot_cds: OrdMap<String, Vec<f64>> = OrdMap::new();
    let mut ord_arts = 0_i32;

    for a in &st.arts {
        if a.base.talisman_free_slot {
            continue;
        }
        if !a.base.free_slot_kind.is_empty() {
            let fsk = &a.base.free_slot_kind;
            if !is_allowed_free_slot_kind(fsk) {
                return Err(format!("art {} unknown free_slot_kind {fsk}", a.base.id));
            }
            if !art_matches_free_slot_kind(k, a, fsk) {
                return Err(format!(
                    "art {} does not match free_slot_kind {fsk}",
                    a.base.id
                ));
            }
            let used = used_free_slots.get(fsk).copied().unwrap_or(0) + 1;
            used_free_slots.insert(fsk.clone(), used);
            let budget = st.free_slots.get(fsk).copied().unwrap_or(0);
            if used > budget {
                return Err(format!(
                    "{used} free_slot_kind={fsk} arts exceed budget {budget}"
                ));
            }
            match used_free_slot_cds.get_mut(fsk) {
                Some(cds) => cds.push(a.base.cd),
                None => {
                    used_free_slot_cds.insert(fsk.clone(), vec![a.base.cd]);
                }
            }
            continue;
        }
        ord_arts += 1;
    }

    for (fsk, cds_ref) in used_free_slot_cds.iter() {
        let Some(rules) = st.free_slots_cd_rules.get(fsk) else {
            continue;
        };
        let mut thresholds = Vec::new();
        let mut has_min_cd = false;
        for &(cnt, min_cd) in rules {
            if min_cd > 0.0 {
                has_min_cd = true;
            }
            for _ in 0..cnt {
                thresholds.push(min_cd);
            }
        }
        if !has_min_cd || thresholds.len() < cds_ref.len() {
            continue;
        }
        let mut cds = cds_ref.clone();
        cds.sort_by(f64::total_cmp);
        thresholds.sort_by(f64::total_cmp);
        for (&art_cd, &req_cd) in cds.iter().zip(thresholds.iter()) {
            if art_cd + 1e-6 < req_cd {
                return Err(format!(
                    "free_slot_kind={fsk} art cooldown {art_cd:.2} below free_slots_min_cd {req_cd:.2}"
                ));
            }
        }
    }

    if ord_arts > max_art_slots {
        return Err(format!(
            "{ord_arts} arts in {max_art_slots} slots (slots_by_realm + bonus_slots)"
        ));
    }
    if !st.alt_arts.is_empty() {
        let alt_ord = st
            .alt_arts
            .iter()
            .filter(|a| !a.base.talisman_free_slot && a.base.free_slot_kind.is_empty())
            .count() as i32;
        if alt_ord > max_art_slots {
            return Err(format!(
                "{alt_ord} alt_arts in {max_art_slots} slots (slots_by_realm + bonus_slots)"
            ));
        }
    }
    Ok(ord_arts)
}

/// Applies situation-gated `prep_choices` (`build_compiler.hpp:5456-5611`).
pub(super) fn apply_prep_choices(k: &Constants, lib: &LibraryData, d: &Value, st: &mut BuildState) {
    let Some(prep_obj) = d
        .get("prep_choices")
        .and_then(Value::as_object)
        .filter(|m| !m.is_empty())
    else {
        return;
    };
    let situation = prep_obj
        .get("_situation")
        .and_then(Value::as_str)
        .unwrap_or("foreseen");

    let set_life = |st: &mut BuildState, key: &str, val: f64| {
        let h = life_key_hash(key);
        if let Some((_, slot)) = st.life_extra.iter_mut().find(|(k0, _)| *k0 == h) {
            *slot = val;
        } else {
            st.life_extra.push((h, val));
        }
    };
    let add_passive = |st: &mut BuildState, eid: String, mods: Vec<ModKV>| {
        let id_hash = fnv1a_64_nz(&eid);
        st.push_effect(EffectDef {
            id: eid,
            id_hash,
            on: EventId::Always,
            actions: vec![ActionDef {
                verb: VerbId::Mod,
                mod_entries: mods,
                ..ActionDef::default()
            }],
            ..EffectDef::default()
        });
    };
    let effective_max_picks = |spec: &PrepChoiceSpec, lib_done: &[String], fallback: i32| {
        if !spec.easy_trial_effect.is_empty()
            && spec.easy_trial_max_picks > 0
            && lib_done.iter().any(|x| x == &spec.easy_trial_effect)
        {
            spec.easy_trial_max_picks
        } else if spec.max_bonus_picks > 0 {
            spec.max_bonus_picks
        } else {
            fallback
        }
    };

    for (src_id, val) in prep_obj {
        if src_id == "_situation" || val.is_null() {
            continue;
        }
        let spec = k
            .prep_choices
            .get(src_id)
            .or_else(|| lib.prep_choices.get(src_id));
        if let Some(sp) = spec
            && !sp.allowed_situations.is_empty()
            && !sp.allowed_situations.iter().any(|s| s == situation)
        {
            continue;
        }
        match val {
            Value::String(sv) if !sv.is_empty() => {
                set_life(st, &format!("prep.{src_id}"), 1.0);
                set_life(st, &format!("prep.{src_id}.{sv}"), 1.0);
                set_life(st, &format!("prep.{src_id}.first.{sv}"), 1.0);
                if let Some(sp) = spec {
                    if let Some(&lv) = sp.option_life_vals.get(sv) {
                        set_life(st, &format!("prep.{src_id}.{}", sp.life_val_key), lv);
                    }
                    if let Some(mods) = sp.option_mods.get(sv)
                        && !mods.is_empty()
                    {
                        add_passive(st, format!("prep:{src_id}:{sv}"), mods.clone());
                    }
                }
            }
            Value::Array(arr) => {
                let mut unique: Vec<String> = Vec::new();
                for elem in arr {
                    if let Some(es) = elem.as_str()
                        && !es.is_empty()
                        && !unique.iter().any(|x| x == es)
                    {
                        set_life(st, &format!("prep.{src_id}.{es}"), 1.0);
                        unique.push(es.to_owned());
                    }
                }
                let cnt = unique.len() as i32;
                set_life(st, &format!("prep.{src_id}.count"), f64::from(cnt));
                if let Some(first) = unique.first() {
                    set_life(st, &format!("prep.{src_id}.first.{first}"), 1.0);
                }
                if let Some(second) = unique.get(1) {
                    set_life(st, &format!("prep.{src_id}.second.{second}"), 1.0);
                }
                if let Some(sp) = spec {
                    if sp.sets_life_value == "flag_nonzero" && cnt > 0 {
                        set_life(st, &format!("prep.{src_id}"), 1.0);
                    } else if sp.sets_life_value == "clamped_count" {
                        let max_t = effective_max_picks(sp, &st.lib_done, cnt);
                        set_life(
                            st,
                            &format!("prep.{src_id}"),
                            f64::from(cnt.clamp(0, max_t)),
                        );
                    }
                    for es in &unique {
                        if let Some(mods) = sp.option_mods.get(es)
                            && !mods.is_empty()
                        {
                            add_passive(st, format!("prep:{src_id}:{es}"), mods.clone());
                        }
                    }
                    if !sp.per_pick_mods.is_empty() && cnt > 0 {
                        let max_t = effective_max_picks(sp, &st.lib_done, cnt);
                        let capped = cnt.clamp(0, max_t);
                        if capped > 0 {
                            let scaled = sp
                                .per_pick_mods
                                .iter()
                                .map(|kv| ModKV {
                                    key: kv.key,
                                    val: kv.val * f64::from(capped),
                                })
                                .collect();
                            add_passive(st, format!("prep:{src_id}"), scaled);
                        }
                    }
                }
            }
            Value::Bool(b) => {
                set_life(st, &format!("prep.{src_id}"), if *b { 1.0 } else { 0.0 });
            }
            Value::Number(_) => {
                let mut nv = val.as_f64().unwrap_or(0.0);
                if let Some(sp) = spec {
                    if !sp.per_pick_mods.is_empty() || sp.sets_life_value == "clamped_count" {
                        let iv0 = (nv as i32).max(0);
                        let max_t = effective_max_picks(sp, &st.lib_done, iv0).max(0);
                        let iv = iv0.min(max_t);
                        nv = f64::from(iv);
                        if iv > 0 && !sp.per_pick_mods.is_empty() {
                            let scaled = sp
                                .per_pick_mods
                                .iter()
                                .map(|kv| ModKV {
                                    key: kv.key,
                                    val: kv.val * nv,
                                })
                                .collect();
                            add_passive(st, format!("prep:{src_id}"), scaled);
                        }
                    } else if sp.clamp_int_range {
                        let mut iv = nv as i32;
                        if sp.has_min && iv < sp.min_val {
                            iv = sp.min_val;
                        }
                        if sp.has_max && iv > sp.max_val {
                            iv = sp.max_val;
                        }
                        nv = f64::from(iv);
                    }
                }
                set_life(st, &format!("prep.{src_id}"), nv);
            }
            _ => {}
        }
    }
}

/// Applies `unscoped_to_scope` + `chosen_tag` (`build_compiler.hpp:5613-5650`).
pub(super) fn apply_unscoped_to_scope(k: &Constants, d: &Value, st: &mut BuildState) {
    let chosen_tag = j_str(d, "chosen_tag");
    if st.unscoped_to_scope <= 0.0 || chosen_tag.is_empty() {
        return;
    }
    let chosen_tid = k.intern_tag(chosen_tag);
    if chosen_tid == TAG_NONE {
        return;
    }
    let mult = st.unscoped_to_scope;
    for ef in &mut st.effects {
        if ef.on != EventId::Always || !ef.conds.is_empty() {
            continue;
        }
        let mut extra_acts = Vec::new();
        for act in &mut ef.actions {
            if act.verb != VerbId::Mod || act.mod_dur != 0.0 || !act.mod_filt_is_empty() {
                continue;
            }
            let mut kept = Vec::new();
            let mut moved = Vec::new();
            for kv in &act.mod_entries {
                if matches!(kv.key, ModKeyId::L1 | ModKeyId::L2) {
                    moved.push(ModKV {
                        key: kv.key,
                        val: kv.val * mult,
                    });
                } else {
                    kept.push(*kv);
                }
            }
            if !moved.is_empty() {
                act.mod_entries = kept;
                let mut sc_act = ActionDef {
                    verb: VerbId::Mod,
                    mod_entries: moved,
                    ..ActionDef::default()
                };
                let mf = sc_act.mod_filt_mut();
                mf.has_any = true;
                mf.has_tags = true;
                mf.tags.push(chosen_tid);
                extra_acts.push(sc_act);
            }
        }
        ef.actions.extend(extra_acts);
    }
}

/// Applies `art_guards` and `plain_order` (`build_compiler.hpp:5665-5800`).
pub(super) fn apply_art_guards_and_plain_order(
    k: &Constants,
    d: &Value,
    st: &mut BuildState,
) -> Result<(), String> {
    let is_regular = |a: &ArtDef| {
        !a.base.is_talisman && !a.base.talisman_free_slot && a.base.free_slot_kind.is_empty()
    };
    if let Some(ag_v) = d.get("art_guards").filter(|v| !v.is_null()) {
        let ag_obj = ag_v
            .as_object()
            .ok_or_else(|| "art_guards must be a Dictionary".to_owned())?;
        for (raw_aid, spec_v) in ag_obj {
            let aid = raw_aid.trim();
            let Some(arr) = spec_v.as_array() else {
                continue;
            };
            if aid.is_empty() || arr.is_empty() || arr.len() > 2 {
                continue;
            }
            let mut compiled = Vec::with_capacity(arr.len());
            let mut spec_ok = true;
            for cv in arr {
                let Some(co) = cv.as_object() else {
                    spec_ok = false;
                    break;
                };
                let (Some(rk_v), Some(op_v), Some(val_v)) = (
                    co.get("read").filter(|v| !v.is_null()),
                    co.get("op").filter(|v| !v.is_null()),
                    co.get("value").filter(|v| !v.is_null()),
                ) else {
                    spec_ok = false;
                    break;
                };
                if !val_v.is_number() || val_v.is_boolean() {
                    spec_ok = false;
                    break;
                }
                let rk_raw = rk_v.as_str().unwrap_or("").trim();
                let op_s = op_v.as_str().unwrap_or("").trim();
                if rk_raw.is_empty() || op_s.is_empty() {
                    spec_ok = false;
                    break;
                }
                let rk_norm = if rk_raw == "fight.time" {
                    "time"
                } else {
                    rk_raw
                };
                let (Ok(read), Some(op)) = (compile_raw_read(k, rk_norm), parse_raw_op(op_s))
                else {
                    spec_ok = false;
                    break;
                };
                if read.side == 0
                    && matches!(
                        read.key,
                        ReadKeyId::Counter | ReadKeyId::CounterHours | ReadKeyId::CounterThisHour
                    )
                    && !st.counter_idx.contains_key(&read.str_hash)
                {
                    spec_ok = false;
                    break;
                }
                compiled.push(CondDef {
                    read,
                    op,
                    value: val_v.as_f64().unwrap_or(0.0),
                    ..CondDef::default()
                });
            }
            if !spec_ok || compiled.is_empty() {
                continue;
            }
            for a in &mut st.arts {
                if is_regular(a) && a.base.id == aid {
                    a.guards.extend(compiled.iter().cloned());
                    a.base.has_user_guard = true;
                }
            }
        }
    }

    if let Some(po_v) = d.get("plain_order").filter(|v| !v.is_null()) {
        let arr = po_v
            .as_array()
            .ok_or_else(|| "plain_order must be an Array".to_owned())?;
        let mut rank: OrdMap<String, usize> = OrdMap::new();
        for ov in arr {
            let oid = ov.as_str().unwrap_or("").trim();
            if !oid.is_empty() && !rank.contains_key(oid) {
                let next = rank.len();
                rank.insert(oid.to_owned(), next);
            }
        }
        if !rank.is_empty() {
            let mut reg_slots = Vec::new();
            let mut matched_any = false;
            for (i, a) in st.arts.iter().enumerate() {
                if !is_regular(a) {
                    continue;
                }
                let rk = rank.get(&a.base.id).copied().unwrap_or(usize::MAX);
                if rk < usize::MAX {
                    matched_any = true;
                }
                reg_slots.push((i, rk));
            }
            if matched_any && reg_slots.len() > 1 {
                let mut ordered: Vec<(usize, usize, ArtDef)> = reg_slots
                    .iter()
                    .enumerate()
                    .map(|(ord, &(slot, rk))| (rk, ord, st.arts[slot].clone()))
                    .collect();
                ordered.sort_by_key(|(rk, ord, _)| (*rk, *ord));
                for ((slot, _), (_, _, art)) in reg_slots.iter().zip(ordered) {
                    st.arts[*slot] = art;
                }
            }
        }
    }
    Ok(())
}

/// Parses `pill`, `tech_layers`, and `phu_bao` onto `p` (`build_compiler.hpp:6090-6280`).
/// Returns `pb_ready_cd` in seconds for [`apply_diagram_payload`].
pub(super) fn apply_pill_tech_layers_phu_bao(
    k: &Constants,
    d: &Value,
    p: &mut Profile,
) -> Result<f64, String> {
    if let Some(pill_v) = d
        .get("pill")
        .and_then(Value::as_object)
        .filter(|m| !m.is_empty())
    {
        let pill_val = Value::Object(pill_v.clone());
        let pcount = j_f64(&pill_val, "count", 1.0) as i32;
        if pcount <= 0 {
            p.has_pill = false;
            p.pill_count = 0;
        } else {
            let pel = j_str(&pill_val, "element");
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
            p.pill_grade = j_f64(&pill_val, "grade", 1.0) as i32;
            p.pill_count = pcount;
            p.pill_fail = j_f64(&pill_val, "fail", 0.0);
        }
    }

    if let Some(tl_v) = d.get("tech_layers").and_then(Value::as_object) {
        for (tid, tv) in tl_v {
            p.tech_layers.push(TechLayerDef {
                id_hash: fnv1a_64_nz(tid),
                layer: tv
                    .as_i64()
                    .or_else(|| tv.as_f64().map(|f| f as i64))
                    .unwrap_or(0) as f64,
            });
        }
    }

    let mut pb_ready_cd = 2.5_f64;
    if let Some(pb_v) = d
        .get("phu_bao")
        .filter(|v| v.as_object().is_some_and(|m| !m.is_empty()))
    {
        let id = pb_v.get("id").and_then(Value::as_str).unwrap_or("phu_bao");
        let tier = j_f64(pb_v, "tier", 2.0) as i32;
        if tier < 0 || (k.max_realm() >= 0 && tier > k.max_realm()) {
            return Err(format!("phu_bao {id}: tier out of range"));
        }
        let m_pb = pb_v
            .get("M_pb")
            .and_then(Value::as_f64)
            .unwrap_or_else(|| j_f64(pb_v, "m_pb", 45.0));
        let dt_s = pb_v.get("dtype").and_then(Value::as_str).unwrap_or("phys");
        let pb_dtype = index_of_name(&k.dt_names, dt_s);
        if pb_dtype < 0 {
            return Err(format!("phu_bao {id}: unknown dtype {dt_s}"));
        }
        let el_s = j_str(pb_v, "element");
        let pb_element = index_of_name(&k.el_names, el_s);
        if pb_element < 0 {
            return Err(format!("phu_bao {id}: unknown element {el_s}"));
        }
        let mut pbd = PhuBaoDef {
            present: true,
            id: id.to_owned(),
            id_hash: fnv1a_64_nz(id),
            tier,
            c_pb: j_f64(pb_v, "c_pb", 3.0),
            m_pb,
            armed: j_bool(pb_v, "armed", false),
            unarmed_reason: pb_v
                .get("unarmed_reason")
                .and_then(Value::as_str)
                .unwrap_or("Safety Latch SAFE")
                .to_owned(),
            windup_ms: j_f64(pb_v, "windup_ms", 0.0) as i64,
            qi_share: j_f64(pb_v, "qi_share", 0.0),
            blood_ratio: j_f64(pb_v, "blood_ratio", 0.50),
            uses_per_fight: j_f64(pb_v, "uses_per_fight", 1.0) as i32,
            neg_dmg_mult: j_f64(pb_v, "neg_dmg_mult", 1.0),
            ..PhuBaoDef::default()
        };
        if let Some(pts) = pb_v
            .get("parts")
            .and_then(Value::as_array)
            .filter(|a| !a.is_empty())
        {
            for pt in pts {
                let elems = pt
                    .as_array()
                    .filter(|a| a.len() >= 3)
                    .ok_or_else(|| format!("phu_bao {id}: malformed parts entry"))?;
                let share = elems[0].as_f64().unwrap_or(0.0);
                let dtype = index_of_name(&k.dt_names, elems[1].as_str().unwrap_or(""));
                let element = index_of_name(&k.el_names, elems[2].as_str().unwrap_or(""));
                if dtype < 0 || element < 0 {
                    return Err(format!("phu_bao {id}: part unknown dtype or element"));
                }
                pbd.parts.push(PhuBaoPart {
                    share,
                    dtype,
                    element,
                });
            }
        } else {
            pbd.parts.push(PhuBaoPart {
                share: 1.0,
                dtype: pb_dtype,
                element: pb_element,
            });
        }
        if let Some(tv) = pb_v.get("tags").and_then(Value::as_array) {
            for t in tv {
                if let Some(ts) = t.as_str() {
                    let tid = k.intern_tag(ts);
                    if tid != TAG_NONE {
                        pbd.tags.push(tid);
                    }
                }
            }
        } else {
            pbd.tags.push(k.intern_tag("talisman"));
            pbd.tags.push(k.intern_tag("hit"));
        }
        pb_ready_cd = j_f64(pb_v, "ready_cd", 2.5);
        pbd.ready_cd_ms = pb_v
            .get("ready_cd_ms")
            .filter(|v| !v.is_null())
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
            .unwrap_or_else(|| gmath::ms(pb_ready_cd));
        if let Some(gs) = pb_v.get("guards").filter(|v| v.is_array()) {
            pbd.guards =
                compile_raw_conds(k, gs).map_err(|e| format!("phu_bao {id} guards: {e}"))?;
        }
        if let Some(gcs) = pb_v.get("gate_conds").filter(|v| v.is_array()) {
            pbd.gate_conds =
                compile_raw_conds(k, gcs).map_err(|e| format!("phu_bao {id} gate_conds: {e}"))?;
        }
        p.phu_bao = pbd;
    }
    super::build_vows::enforce_vow_flags_on_profile(k, p);
    Ok(pb_ready_cd)
}
