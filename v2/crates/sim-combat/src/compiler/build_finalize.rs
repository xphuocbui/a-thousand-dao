//! Art expansion, override application, set bonuses, profile finalization, and index binding.

use serde_json::Value;
use sim_core::{OrdMap, gmath};

use super::build_compile::BuildState;
use super::build_overrides::apply_lib_art_overrides;
use super::index_of_name;
use super::library::{LibItemEntry, LibraryData};
use super::pack_expr::j_bool;
use super::raw_expr::compile_raw_art_json;
use crate::types::{
    ActionDef, Constants, MAX_CTX_TAGS, MAXEL, Profile, TAG_NONE, VerbId, WardDef, WardModel,
    life_key_hash, rebuild_art_ctx,
};

pub(super) fn expand_arts(
    k: &Constants,
    lib: &LibraryData,
    d: &Value,
    field: &str,
    add_extras: bool,
    st: &mut BuildState,
) -> Result<(), String> {
    let Some(arr) = d.get(field).and_then(Value::as_array) else {
        return Ok(());
    };
    for (idx, av) in arr.iter().enumerate() {
        if let Some(aid) = av.get("lib").and_then(Value::as_str) {
            let Some(la) = lib.arts.get(aid) else {
                return Err(format!("{field}: library art '{aid}' not found"));
            };
            let gate_fail = la
                .req_root_has
                .iter()
                .any(|&el| el < 0 || el as usize >= MAXEL || !st.purity_pos[el as usize])
                || la
                    .req_root_lacks
                    .iter()
                    .any(|&el| el >= 0 && (el as usize) < MAXEL && st.purity_pos[el as usize]);
            let adapted = j_bool(av, "adapted_copy", false);
            if gate_fail && !adapted {
                continue;
            }
            let mut art = la.art.clone();
            apply_lib_art_overrides(k, lib, la, av, &st.base_x, st.base_m, &mut art)?;
            if gate_fail && adapted {
                art.base.m_mult *= 0.90;
                art.base.heal *= 0.90;
                art.base.soul_pct *= 0.90;
                rebuild_art_ctx(&mut art, k);
            }
            if field == "arts" {
                st.arts.push(art);
            } else {
                st.alt_arts.push(art);
            }
            if add_extras {
                for ef in &la.effects {
                    st.push_effect(ef.clone());
                }
                for c in &la.counters {
                    st.add_counter_dedup(c.clone());
                }
                for (sd, is_s) in &la.states {
                    st.add_state_dedup(sd.clone(), *is_s);
                }
            }
        } else {
            let def_id = format!("art{}", idx + 1);
            let (art, _, _, _) = compile_raw_art_json(
                k,
                av,
                &super::raw_expr::RawArtOpts {
                    default_id: &def_id,
                    default_mov_counter: "",
                    scope_element: &lib.scope_element,
                    cost_scale: lib.cost_scale,
                    file_cost_share: lib.file_cost_share,
                    file_cooldown: lib.file_cooldown,
                    base_x: Some(&st.base_x),
                    base_m: st.base_m,
                },
                |x| lib.offence_m(x),
            )?;
            if field == "arts" {
                st.arts.push(art);
            } else {
                st.alt_arts.push(art);
            }
        }
    }
    Ok(())
}

pub(super) fn apply_sets(
    lib: &LibraryData,
    worn_ids: &[String],
    worn_ptrs: &[Option<&LibItemEntry>],
    empty_counts: &OrdMap<String, f64>,
    st: &mut BuildState,
) -> Result<(), String> {
    if worn_ids.is_empty() {
        return Ok(());
    }
    for se in &lib.sets {
        let n = se
            .pieces
            .iter()
            .filter(|pc| worn_ids.iter().any(|w| w == *pc))
            .count() as i32;
        if n <= 0 {
            continue;
        }
        let total = se.pieces.len() as i32;
        if n < total {
            st.incomplete_sets += 1;
        }
        for sb in &se.bonuses {
            let mod_need = if sb.has_pieces {
                sb.pieces
            } else {
                lib.set_bonus_min_pieces
            };
            if n >= mod_need && !(st.disable_full_set && mod_need >= total) {
                st.apply_static_lines(lib, &sb.static_lines);
                if let Some(p) = &sb.passive {
                    st.push_effect(p.clone());
                }
            }
            let eff_need = if sb.has_pieces { sb.pieces } else { total };
            if n >= eff_need && !(st.disable_full_set && eff_need >= total) {
                if let Some(rec) = &sb.inline_record {
                    st.push_effect(rec.clone());
                } else if let Some(sh) = &sb.effect_short {
                    st.add_library_effect(lib, sh, worn_ptrs, empty_counts, true)?;
                }
            }
        }
    }
    Ok(())
}

pub(super) fn compute_build_counts(
    d: &Value,
    worn_ptrs: &[Option<&LibItemEntry>],
    st: &mut BuildState,
    lib: &LibraryData,
) -> OrdMap<String, f64> {
    for it in worn_ptrs.iter().flatten() {
        if it.role == "weapon" {
            st.weapon_count += 1;
        }
        if it.art_tags.iter().any(|ts| ts.iter().any(|t| t == "sword")) {
            st.sword_count += 1;
        }
    }
    let mut counts = OrdMap::new();
    if let Some(obj) = d.get("counts").and_then(Value::as_object) {
        for (ck, cv) in obj {
            counts.insert(ck.clone(), cv.as_f64().unwrap_or(0.0));
        }
    }
    if !counts.contains_key("weapon_count") {
        counts.insert("weapon_count".to_owned(), f64::from(st.weapon_count));
    }
    if !counts.contains_key("sword_count") {
        let cs = counts
            .get("carried_sword")
            .copied()
            .unwrap_or(f64::from(st.sword_count));
        counts.insert("sword_count".to_owned(), cs);
    }
    if !counts.contains_key("incomplete_sets") {
        counts.insert(
            "incomplete_sets".to_owned(),
            f64::from(st.incomplete_sets.min(3)),
        );
    }
    if !counts.contains_key("active_art_count") {
        let ac = st.arts.iter().filter(|a| !a.base.is_common_rolled).count();
        counts.insert("active_art_count".to_owned(), ac as f64);
    }
    if !counts.contains_key("empty_art_slots") {
        let ord = st
            .arts
            .iter()
            .filter(|a| !a.base.talisman_free_slot && a.base.free_slot_kind.is_empty())
            .count() as i32;
        counts.insert(
            "empty_art_slots".to_owned(),
            f64::from((st.max_art_slots(lib) - ord).max(0)),
        );
    }
    if !counts.contains_key("art_elements") {
        let mut mask = 0_u32;
        for a in &st.arts {
            let el = a.base.element;
            if (0..32).contains(&el) {
                let bit = 1_u32 << (el as u32);
                if (lib.base_element_mask & bit) != 0 {
                    mask |= bit;
                }
            }
        }
        counts.insert("art_elements".to_owned(), f64::from(mask.count_ones()));
    }
    counts
}

pub(super) fn apply_art_tag_grants(k: &Constants, st: &mut BuildState) {
    if st.art_tag_grants.is_empty() {
        return;
    }
    let rules = st.art_tag_grants.clone();
    for vec in [&mut st.arts, &mut st.alt_arts] {
        for a in vec.iter_mut() {
            let mut changed = false;
            let mut newly_added_tags: Vec<i32> = Vec::new();
            for rule in &rules {
                let matched = (rule.if_tag_id != TAG_NONE && a.base.tags.contains(&rule.if_tag_id))
                    || (rule.if_element >= 0 && a.base.element == rule.if_element);
                if !matched {
                    continue;
                }
                for &tid in &rule.add_tags {
                    if tid != TAG_NONE
                        && !a.base.tags.contains(&tid)
                        && a.base.tags.len() < MAX_CTX_TAGS
                    {
                        a.base.tags.push(tid);
                        newly_added_tags.push(tid);
                        if tid == k.tag_talisman {
                            a.base.has_talisman_tag = true;
                        }
                        if tid == k.tag_movement {
                            a.base.is_movement = true;
                        }
                        changed = true;
                    }
                }
                if rule.also_element >= 0 && rule.also_element < 32 {
                    let bit = 1_u32 << (rule.also_element as u32);
                    if (a.base.extra_elements_mask & bit) == 0 {
                        a.base.extra_elements_mask |= bit;
                        changed = true;
                    }
                }
            }
            if changed {
                rebuild_art_ctx(a, k);
                let extra_mask = a.base.extra_elements_mask;
                for step in &mut a.steps {
                    if let Some(sub) = step.art.as_deref_mut() {
                        sub.base.extra_elements_mask |= extra_mask;
                        for &tid in &newly_added_tags {
                            if !sub.base.tags.contains(&tid) && sub.base.tags.len() < MAX_CTX_TAGS {
                                sub.base.tags.push(tid);
                                if tid == k.tag_talisman {
                                    sub.base.has_talisman_tag = true;
                                }
                                if tid == k.tag_movement {
                                    sub.base.is_movement = true;
                                }
                            }
                        }
                        rebuild_art_ctx(sub, k);
                    }
                }
            }
        }
    }
}

pub(super) fn finalize_profile(
    k: &Constants,
    lib: &LibraryData,
    d: &Value,
    st: BuildState,
    counts: &OrdMap<String, f64>,
    ord_arts: i32,
) -> Result<Profile, String> {
    let mut p = lib.build_defaults.clone();
    p.max_art_slots = match st.max_arts_override {
        Some(cap) => st.max_art_slots(lib).min(cap).max(1),
        None => st.max_art_slots(lib),
    };
    p.no_healing = st.no_healing;
    p.no_pills = st.no_pills;
    p.no_talismans = st.no_talismans;
    p.no_fire = st.no_fire;
    p.no_curses = st.no_curses;
    super::build_vows::enforce_vow_flags_on_profile(k, &mut p);
    p.realm = st.realm;
    p.m = st.base_m;
    p.crit = lib.file_crit[0].min(lib.crit_chance_cap);
    p.crit_mult = lib.file_crit[1].min(lib.crit_mult_cap);
    if st.has_n_body {
        p.n_body = st.n_body;
    }
    if st.has_n_qi {
        p.n_qi = st.n_qi;
    }
    let ws_base = st
        .ward_ws_base
        .unwrap_or_else(|| BuildState::at_realm_d(&lib.typical_ws, st.realm));
    let we_main = st.ward_we.unwrap_or(ws_base);
    let mut w_layers = st.ward_layers.unwrap_or(lib.file_ward_layers);
    let bl3_pts = if !k.body_as_l3_pts.is_empty() {
        &k.body_as_l3_pts
    } else {
        &lib.body_as_l3_pts
    };
    let body_l3_floor = if st.body_as_l3 && !bl3_pts.is_empty() {
        BuildState::at_realm_d(bl3_pts, st.realm)
    } else {
        0.0
    };
    if body_l3_floor > 0.0 {
        w_layers[1] = w_layers[1].max(body_l3_floor);
    }
    let m_w = lib.defence_layers(&w_layers);
    let ws_mult = (1.0 + ws_base / 100.0).max(lib.file_ws_floor) * m_w / lib.w_ref;
    let ws_shield_mult = if st.ward_shield_prep_pts > 0.0 {
        let mut wl_sh = w_layers;
        wl_sh[2] += st.ward_shield_prep_pts;
        (1.0 + ws_base / 100.0).max(lib.file_ws_floor) * lib.defence_layers(&wl_sh) / lib.w_ref
    } else {
        ws_mult
    };
    let eff_w = (1.0 + we_main / 100.0).max(lib.file_ws_floor);
    p.ward_pts = st.ward_payload.unwrap_or(lib.common_ward) * ws_mult;
    p.drain = st.ward_drain_base.unwrap_or(lib.file_drain_base) / lib.drain_44 / (ws_mult * eff_w);
    p.block = st
        .ward_block
        .unwrap_or_else(|| BuildState::at_realm_d(&lib.typical_block, st.realm));
    let mut xres = 0.0_f64;
    let ds = st.divine_sense.unwrap_or(1.0);
    let ds_bonus = (gmath::floor(ds / lib.ward_slot_sense_step) as i32).min(2);
    let base_ward_slots = if lib.ward_slots_by_realm.is_empty() {
        0
    } else {
        lib.ward_slots_by_realm[st.realm.min(lib.ward_slots_by_realm.len() - 1)]
    };
    let mut free_ward = base_ward_slots + ds_bonus - 1;
    let mut free_art = (p.max_art_slots - ord_arts).max(0);
    for lw in &st.extra_wards {
        if !lw.has_fields {
            continue;
        }
        if lw.own_slot {
            // armour's own slot
        } else if free_ward > 0 {
            free_ward -= 1;
        } else if free_art > 0 {
            free_art -= 1;
        } else {
            continue;
        }
        let mut w = WardDef {
            model: lw.model,
            payload_all: lw.payload_all * ws_mult,
            block: lw.block * ws_mult,
            shield: lw.shield * ws_shield_mult,
            cost: if lw.has_cost { lw.cost / eff_w } else { 0.0 },
            drain: if lw.model == WardModel::Drain {
                lw.drain_base / lib.drain_44 / (ws_mult * eff_w)
            } else {
                0.0
            },
            cooldown: lw.cooldown,
            up: lw.up,
            evade: lw.evade,
            ..WardDef::default()
        };
        if lw.model == WardModel::Reserved {
            xres += lw.reserve / eff_w;
        }
        for dt in 0..k.ndt {
            w.payload[dt] = lw.payload[dt] * ws_mult;
        }
        p.wards.push(w);
    }
    if st.body_present {
        let mut b_layers = st.body_layers.unwrap_or(lib.file_body_layers);
        if body_l3_floor > 0.0 {
            b_layers[1] = b_layers[1].max(body_l3_floor);
        }
        p.bs_mult = lib.defence_layers(&b_layers);
        p.body_block = st.body_block;
        p.body_pts = st.body_resistance;
        p.body_shield = st.body_shield;
    }
    p.cleanse_pulse = 0;
    p.cleanse_cost = 0.0;
    p.cleanse_share = 0.0;
    if let Some(ds) = st.divine_sense {
        p.divine_sense = ds;
    }
    if let Some(sm) = st.stage_mult {
        p.stage_mult = sm;
    }
    p.reserved = if st.no_ward {
        p.ward_pts = 0.0;
        p.drain = 0.0;
        p.wards.clear();
        gmath::clamp_f64(st.reserved, 0.0, lib.file_reserved_cap.max(0.0))
    } else {
        gmath::clamp_f64(st.reserved + xres, 0.0, lib.file_reserved_cap.max(0.0))
    };
    p.has_layers = true;
    p.layers = st.base_x;
    for ki in 0..2 {
        for e in 0..k.nel {
            let mut pur = st.purity[e];
            if e as i32 == k.el_water && k.el_ice >= 0 {
                pur += lib.water_ice_share * st.purity[k.el_ice as usize];
            } else if e as i32 == k.el_ice && k.el_water >= 0 {
                pur += lib.water_ice_share * st.purity[k.el_water as usize];
            }
            let extra = if st.has_stack_eff {
                st.stack_eff[e][ki]
                    + st.stack_eff[e][2]
                    + st.stack_eff[MAXEL][ki]
                    + st.stack_eff[MAXEL][2]
            } else {
                0.0
            };
            p.stack_power[ki][e] = (1.0 + lib.purity_stack_power * pur) * (1.0 + extra / 100.0);
        }
    }
    p.stack_dur_has = st.has_stack_dur;
    if p.stack_dur_has {
        for ki in 0..2 {
            for e in 0..k.nel {
                p.stack_dur_pct[ki][e] = st.stack_dur[e][ki]
                    + st.stack_dur[e][2]
                    + st.stack_dur[MAXEL][ki]
                    + st.stack_dur[MAXEL][2];
            }
        }
    }
    for e in 0..k.nel {
        if st.stack_alias_mask[e] != 0 {
            let mut targets: Vec<usize> = (0..k.nel)
                .filter(|&e2| (st.stack_alias_mask[e] & (1_u32 << (e2 as u32))) != 0)
                .collect();
            targets.sort_by(|&a, &b| k.el_names[a].cmp(&k.el_names[b]));
            p.alias[e] = targets;
            p.has_alias = true;
        }
    }
    if !st.close_rules.no_companions
        && let Some(comps) = d.get("companions").and_then(Value::as_array)
    {
        let mut beast_indices: Vec<usize> = Vec::new();
        let mut any_dr_applied = false;
        for cd in comps {
            let Some(cd_obj) = cd.as_object() else {
                return Err("companions: entry must be a Dictionary".to_owned());
            };
            for ck in cd_obj.keys() {
                if !matches!(
                    ck.as_str(),
                    "c" | "dtype"
                        | "cd"
                        | "tags"
                        | "comp_id"
                        | "comp_name"
                        | "comp_kind"
                        | "count"
                        | "share_dr_applied"
                ) {
                    return Err(format!("companions: unknown companion field {ck}"));
                }
            }
            let dt_s = cd.get("dtype").and_then(Value::as_str).unwrap_or("phys");
            let dt = index_of_name(&k.dt_names, dt_s);
            if dt < 0 {
                return Err(format!("companions: unknown dtype {dt_s}"));
            }
            if cd
                .get("share_dr_applied")
                .and_then(Value::as_bool)
                .unwrap_or(false)
            {
                any_dr_applied = true;
            }
            let mut is_beast = cd.get("comp_kind").and_then(Value::as_str) == Some("beast");
            let tags = cd
                .get("tags")
                .and_then(Value::as_array)
                .map(|a| {
                    a.iter()
                        .filter_map(Value::as_str)
                        .filter_map(|s| {
                            if s == "beast" {
                                is_beast = true;
                            }
                            let tid = k.intern_tag(s);
                            (tid != TAG_NONE).then_some(tid)
                        })
                        .collect()
                })
                .unwrap_or_default();
            if is_beast {
                beast_indices.push(p.companions.len());
            }
            p.companions.push(crate::types::CompanionDef {
                c: cd.get("c").and_then(Value::as_f64).unwrap_or(0.0),
                dtype: dt,
                cd: cd
                    .get("cd")
                    .and_then(Value::as_f64)
                    .unwrap_or(k.basic_cooldown),
                comp_id: cd
                    .get("comp_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .to_owned(),
                tags,
            });
        }
        if !any_dr_applied && beast_indices.len() >= 2 {
            const MULTI_BEAST_MULTS: [f64; 3] = [1.0, 0.75, 0.55];
            const MULTI_BEAST_FLOOR: f64 = 0.45;
            beast_indices.sort_by(|&lhs, &rhs| p.companions[rhs].c.total_cmp(&p.companions[lhs].c));
            for (bi, &idx) in beast_indices.iter().enumerate() {
                let mult = MULTI_BEAST_MULTS
                    .get(bi)
                    .copied()
                    .unwrap_or(MULTI_BEAST_FLOOR);
                p.companions[idx].c *= mult;
            }
        }
    }
    if let Some(max_c_v) = d.get("max_companions").filter(|v| !v.is_null()) {
        let max_c = max_c_v
            .as_i64()
            .or_else(|| max_c_v.as_f64().map(|f| f as i64))
            .unwrap_or(0) as i32;
        if (p.companions.len() as i32) > max_c {
            return Err(format!(
                "{} companions exceed max_companions {max_c}",
                p.companions.len()
            ));
        }
    }
    p.counter_defs = st.counters;
    p.states = st.states;
    p.state_start_idx = st.state_start_idx;
    p.state_start_indices = st.state_start_indices;
    p.meters = st.meters;
    p.arts = st.arts;
    p.alt_arts = st.alt_arts;
    p.effects = st.effects;
    p.diagram_always = st.diagram_always;
    p.weapon_count = counts.get("weapon_count").copied().unwrap_or(0.0) as i32;
    p.sword_count = counts.get("sword_count").copied().unwrap_or(0.0) as i32;
    p.incomplete_sets = counts
        .get("incomplete_sets")
        .copied()
        .unwrap_or(0.0)
        .clamp(0.0, 3.0) as i32;
    p.qi_max_bonus_pct = ((1.0 + st.pool_pct_qi / 100.0) * st.pool_more_qi - 1.0).max(0.0);
    p.untaught_variant_elem = -1;
    {
        const VARIANT_NAMES: [&str; 5] = ["ice", "thunder", "wind", "light", "dark"];
        let mut best_ve: i32 = -1;
        let mut best_pur = 0.0_f64;
        for e in 0..k.nel {
            if !VARIANT_NAMES.contains(&k.el_names[e].as_str()) || st.purity[e] <= 0.0 {
                continue;
            }
            let bit = if e < 32 { 1_u32 << (e as u32) } else { 0_u32 };
            let has_art = p.arts.iter().any(|a| {
                !a.base.is_common_rolled
                    && (a.base.element == e as i32
                        || (bit != 0 && (a.base.extra_elements_mask & bit) != 0))
            });
            if !has_art && st.purity[e] > best_pur {
                best_pur = st.purity[e];
                best_ve = e as i32;
            }
        }
        p.untaught_variant_elem = best_ve;
    }
    p.life.clear();
    if let Some(obj) = d.get("life").and_then(Value::as_object) {
        for (lk, lv) in obj {
            p.life.push((life_key_hash(lk), lv.as_f64().unwrap_or(0.0)));
        }
    }
    for (lh, lv) in st.life_add {
        if !p.life.iter().any(|(k0, _)| *k0 == lh) {
            p.life.push((lh, lv));
        }
    }
    for (lh, lv) in st.life_extra {
        if let Some((_, v)) = p.life.iter_mut().find(|(k0, _)| *k0 == lh) {
            *v = lv;
        } else {
            p.life.push((lh, lv));
        }
    }
    if let Some(arr) = d.get("tags").and_then(Value::as_array) {
        for tv in arr {
            if let Some(s) = tv.as_str() {
                let tid = k.intern_tag(s);
                if tid != TAG_NONE {
                    p.tags.push(tid);
                }
            }
        }
    }
    Ok(p)
}

pub(crate) fn bind_all_indices(_k: &Constants, p: &mut Profile) -> Result<(), String> {
    let mut cidx = OrdMap::new();
    for (i, c) in p.counter_defs.iter().enumerate() {
        cidx.insert(c.id_hash, i as i32);
    }
    let mut sidx = OrdMap::new();
    for (i, s) in p.states.iter().enumerate() {
        sidx.insert(s.id_hash, i as i32);
    }
    let mut midx = OrdMap::new();
    for (i, m) in p.meters.iter().enumerate() {
        midx.insert(m.id_hash, i as i32);
    }

    let bind_conds = |cs: &mut [crate::types::CondDef]| {
        fn rec(c: &mut crate::types::CondDef, cidx: &OrdMap<u64, i32>) {
            if c.is_any {
                for sub in &mut c.any {
                    rec(sub, cidx);
                }
            } else if c.read.side == 0
                && matches!(
                    c.read.key,
                    crate::types::ReadKeyId::Counter
                        | crate::types::ReadKeyId::CounterHours
                        | crate::types::ReadKeyId::CounterThisHour
                )
            {
                c.read.own_counter_idx = cidx.get(&c.read.str_hash).copied().unwrap_or(-1);
            }
        }
        for c in cs {
            rec(c, &cidx);
        }
    };
    fn bind_acts(
        acts: &mut [ActionDef],
        cidx: &OrdMap<u64, i32>,
        sidx: &OrdMap<u64, i32>,
        midx: &OrdMap<u64, i32>,
    ) -> Result<(), String> {
        for a in acts {
            match a.verb {
                VerbId::Counter if !a.side_foe && !a.by_growing => {
                    let &i = cidx
                        .get(&a.cid_hash)
                        .ok_or_else(|| "counter action targets undefined own counter".to_owned())?;
                    a.own_counter_idx = i;
                }
                VerbId::State if a.cid_hash != 0 => {
                    let &i = sidx
                        .get(&a.cid_hash)
                        .ok_or_else(|| "state action targets undefined state".to_owned())?;
                    a.state_idx = i;
                }
                VerbId::LastActWindow => {
                    if let Some(ws) = a.window_spec.as_deref_mut()
                        && ws.spend_hash != 0
                    {
                        ws.spend_counter_idx = cidx.get(&ws.spend_hash).copied().unwrap_or(-1);
                    }
                }
                VerbId::Meter => {
                    a.meter_idx = midx.get(&a.cid_hash).copied().unwrap_or(-1);
                    bind_acts(&mut a.then_actions, cidx, sidx, midx)?;
                    bind_acts(&mut a.otherwise_actions, cidx, sidx, midx)?;
                }
                VerbId::Consume => bind_acts(&mut a.then_actions, cidx, sidx, midx)?,
                _ => {}
            }
        }
        Ok(())
    }
    for vec in [&mut p.arts, &mut p.alt_arts] {
        for a in vec.iter_mut() {
            if !a.base.movement_counter.is_empty() {
                a.base.movement_counter_idx = cidx
                    .get(&a.base.movement_counter_hash)
                    .copied()
                    .unwrap_or(-1);
            }
            if !a.movements.is_empty()
                && (a.base.movement_counter_idx < 0
                    || p.counter_defs[a.base.movement_counter_idx as usize].each_for != 0.0)
            {
                return Err(format!(
                    "{}: movement_counter {} is not a plain counter of this fighter",
                    a.base.id, a.base.movement_counter
                ));
            }
            bind_conds(&mut a.guards);
            for mv in &mut a.movements {
                bind_acts(&mut mv.actions, &cidx, &sidx, &midx)
                    .map_err(|e| format!("{} movement: {e}", a.base.id))?;
            }
            for s in &mut a.steps {
                bind_conds(&mut s.conds);
                bind_acts(&mut s.pay, &cidx, &sidx, &midx)
                    .map_err(|e| format!("{} step: {e}", a.base.id))?;
            }
            for em in &mut a.empower {
                bind_conds(&mut em.conds);
                bind_acts(&mut em.pay, &cidx, &sidx, &midx)
                    .map_err(|e| format!("{} empower: {e}", a.base.id))?;
            }
        }
    }
    if p.phu_bao.present {
        bind_conds(&mut p.phu_bao.guards);
        bind_conds(&mut p.phu_bao.gate_conds);
    }
    let mut eid_to_idx: OrdMap<String, u32> = OrdMap::new();
    for e in &mut p.effects {
        let idx = match eid_to_idx.get(&e.id) {
            Some(&i) => i,
            None => {
                let i = eid_to_idx.len() as u32;
                eid_to_idx.insert(e.id.clone(), i);
                i
            }
        };
        e.eff_state_idx = idx as usize;
        bind_conds(&mut e.conds);
        if e.has_scale
            && let Some(sc) = e.scale.as_deref_mut()
            && sc.read.side == 0
            && matches!(
                sc.read.key,
                crate::types::ReadKeyId::Counter
                    | crate::types::ReadKeyId::CounterHours
                    | crate::types::ReadKeyId::CounterThisHour
            )
        {
            sc.read.own_counter_idx = cidx.get(&sc.read.str_hash).copied().unwrap_or(-1);
        }
        bind_acts(&mut e.actions, &cidx, &sidx, &midx).map_err(|err| format!("{}: {err}", e.id))?;
    }
    p.n_unique_eids = eid_to_idx.len();
    Ok(())
}
