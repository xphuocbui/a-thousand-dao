//! Exact Rust port of `native/fight_core/src/build_compiler.hpp::compile_build_file`.

use std::collections::BTreeSet;

use serde_json::Value;
use sim_core::OrdMap;

use super::build_diagram::apply_diagram_payload;
pub(crate) use super::build_finalize::bind_all_indices;
use super::build_finalize::{
    apply_art_tag_grants, apply_sets, compute_build_counts, expand_arts, finalize_profile,
};
use super::build_helpers::{
    compute_lib_count, effect_has_disable_full_set, lib_effect_disables_full_set,
    parse_stack_dicts, parse_ward_and_body,
};
use super::build_stages::{
    apply_art_guards_and_plain_order, apply_pill_tech_layers_phu_bao, apply_prep_choices,
    apply_unscoped_to_scope, parse_build_free_slots, validate_free_slots_and_art_caps,
};
use super::library::{
    CompiledEffect, LibItemEntry, LibWard, LibraryData, StaticModKind, StaticModLine,
    parse_lib_ward, parse_modifier_lines,
};
use super::pack_expr::{j_bool, j_i64};
use super::raw_expr::{compile_raw_counter, compile_raw_effect, compile_raw_state};
use super::{index_of_name, split_effect_short, to_ascii_lower};
use crate::types::{
    ArtDef, Constants, CounterDef, EffectDef, MAXEL, MeterDef, ModKeyId, Profile, StateDef,
    TAG_NONE, VerbId, fnv1a_64_nz, index_effects, life_key_hash,
};

pub(super) struct BuildState {
    pub(super) realm: usize,
    pub(super) bonus_slots: i32,
    pub(super) base_x: [f64; 5],
    pub(super) base_m: f64,
    pub(super) has_n_body: bool,
    pub(super) n_body: f64,
    pub(super) has_n_qi: bool,
    pub(super) n_qi: f64,
    pub(super) pool_pct_init: bool,
    pub(super) pool_base_body: f64,
    pub(super) pool_base_qi: f64,
    pub(super) pool_pct_body: f64,
    pub(super) pool_pct_qi: f64,
    pub(super) pool_more_body: f64,
    pub(super) pool_more_qi: f64,
    pub(super) ward_ws_base: Option<f64>,
    pub(super) ward_we: Option<f64>,
    pub(super) ward_payload: Option<f64>,
    pub(super) ward_drain_base: Option<f64>,
    pub(super) ward_block: Option<f64>,
    pub(super) ward_shield_prep_pts: f64,
    pub(super) ward_layers: Option<[f64; 4]>,
    pub(super) body_present: bool,
    pub(super) body_block: f64,
    pub(super) body_resistance: f64,
    pub(super) body_shield: f64,
    pub(super) body_layers: Option<[f64; 4]>,
    pub(super) divine_sense: Option<f64>,
    pub(super) stage_mult: Option<f64>,
    pub(super) reserved: f64,
    pub(super) no_ward: bool,
    pub(super) no_healing: bool,
    pub(super) no_pills: bool,
    pub(super) no_talismans: bool,
    pub(super) no_fire: bool,
    pub(super) no_curses: bool,
    pub(super) max_arts_override: Option<i32>,
    pub(super) close_rules: super::build_vows::CloseCombatRules,
    pub(super) diagram_always: bool,
    pub(super) stack_eff: [[f64; 3]; MAXEL + 1],
    pub(super) has_stack_eff: bool,
    pub(super) stack_dur: [[f64; 3]; MAXEL + 1],
    pub(super) has_stack_dur: bool,
    pub(super) purity: [f64; MAXEL],
    pub(super) purity_pos: [bool; MAXEL],
    pub(super) stack_alias_mask: [u32; MAXEL],
    pub(super) only_tags: Vec<i32>,
    pub(super) extra_wards: Vec<LibWard>,
    pub(super) arts: Vec<ArtDef>,
    pub(super) alt_arts: Vec<ArtDef>,
    pub(super) effects: Vec<EffectDef>,
    pub(super) have_eff_hashes: BTreeSet<u64>,
    pub(super) counters: Vec<CounterDef>,
    pub(super) counter_idx: OrdMap<u64, i32>,
    pub(super) states: Vec<StateDef>,
    pub(super) state_idx: OrdMap<u64, i32>,
    pub(super) state_start_idx: i32,
    pub(super) state_start_indices: Vec<usize>,
    pub(super) meters: Vec<MeterDef>,
    pub(super) meter_idx: OrdMap<u64, i32>,
    pub(super) lib_done: Vec<String>,
    pub(super) src_eff_lower: Vec<String>,
    pub(super) free_slots: OrdMap<String, i32>,
    pub(super) free_slots_cd_rules: OrdMap<String, Vec<(i32, f64)>>,
    pub(super) body_as_l3: bool,
    pub(super) unscoped_to_scope: f64,
    pub(super) disable_full_set: bool,
    pub(super) incomplete_sets: i32,
    pub(super) weapon_count: i32,
    pub(super) sword_count: i32,
    pub(super) art_tag_grants: Vec<super::library::ArtTagGrantRule>,
    pub(super) life_extra: Vec<(i32, f64)>,
    pub(super) life_add: Vec<(i32, f64)>,
}

impl BuildState {
    pub(super) fn new(lib: &LibraryData) -> Self {
        Self {
            realm: 0,
            bonus_slots: 0,
            base_x: [0.0; 5],
            base_m: 1.0,
            has_n_body: false,
            n_body: lib.file_n_body,
            has_n_qi: false,
            n_qi: lib.file_n_qi,
            pool_pct_init: false,
            pool_base_body: lib.file_n_body,
            pool_base_qi: lib.file_n_qi,
            pool_pct_body: 0.0,
            pool_pct_qi: 0.0,
            pool_more_body: 1.0,
            pool_more_qi: 1.0,
            ward_ws_base: None,
            ward_we: None,
            ward_payload: None,
            ward_drain_base: None,
            ward_block: None,
            ward_shield_prep_pts: 0.0,
            ward_layers: None,
            body_present: false,
            body_block: 0.0,
            body_resistance: 0.0,
            body_shield: 0.0,
            body_layers: None,
            divine_sense: None,
            stage_mult: None,
            reserved: 0.0,
            no_ward: false,
            no_healing: false,
            no_pills: false,
            no_talismans: false,
            no_fire: false,
            no_curses: false,
            max_arts_override: None,
            close_rules: super::build_vows::CloseCombatRules::default(),
            diagram_always: false,
            stack_eff: [[0.0; 3]; MAXEL + 1],
            has_stack_eff: false,
            stack_dur: [[0.0; 3]; MAXEL + 1],
            has_stack_dur: false,
            purity: [0.0; MAXEL],
            purity_pos: [false; MAXEL],
            stack_alias_mask: [0; MAXEL],
            only_tags: Vec::new(),
            extra_wards: Vec::new(),
            arts: Vec::new(),
            alt_arts: Vec::new(),
            effects: Vec::new(),
            have_eff_hashes: BTreeSet::new(),
            counters: Vec::new(),
            counter_idx: OrdMap::new(),
            states: Vec::new(),
            state_idx: OrdMap::new(),
            state_start_idx: -1,
            state_start_indices: Vec::new(),
            meters: Vec::new(),
            meter_idx: OrdMap::new(),
            lib_done: Vec::new(),
            src_eff_lower: Vec::new(),
            free_slots: OrdMap::new(),
            free_slots_cd_rules: OrdMap::new(),
            body_as_l3: false,
            unscoped_to_scope: 0.0,
            disable_full_set: false,
            incomplete_sets: 0,
            weapon_count: 0,
            sword_count: 0,
            art_tag_grants: Vec::new(),
            life_extra: Vec::new(),
            life_add: Vec::new(),
        }
    }

    pub(super) fn at_realm_d(v: &[f64], r: usize) -> f64 {
        if v.is_empty() {
            0.0
        } else {
            v[r.min(v.len() - 1)]
        }
    }

    pub(super) fn apply_static_lines(&mut self, lib: &LibraryData, lines: &[StaticModLine]) {
        if lines.is_empty() {
            return;
        }
        if !self.pool_pct_init {
            self.pool_pct_init = true;
            self.pool_base_body = if self.has_n_body {
                self.n_body
            } else {
                lib.file_n_body
            };
            self.pool_base_qi = if self.has_n_qi {
                self.n_qi
            } else {
                lib.file_n_qi
            };
        }
        for ln in lines {
            match ln.kind {
                StaticModKind::KhiHuyet => {
                    self.pool_pct_body += ln.val;
                    self.n_body = self.pool_base_body * (1.0 + self.pool_pct_body / 100.0);
                    self.has_n_body = true;
                }
                StaticModKind::LinhLuc => {
                    self.pool_pct_qi += ln.val;
                    self.n_qi = self.pool_base_qi * (1.0 + self.pool_pct_qi / 100.0);
                    self.has_n_qi = true;
                }
                StaticModKind::BodyShield => {
                    self.body_present = true;
                    self.body_shield += ln.val / 100.0;
                }
                StaticModKind::Defense => {
                    let ws = self
                        .ward_ws_base
                        .unwrap_or_else(|| Self::at_realm_d(&lib.typical_ws, self.realm));
                    if self.ward_we.is_none() {
                        self.ward_we = Some(ws);
                    }
                    self.ward_ws_base = Some(ws + ln.val);
                }
                StaticModKind::WardEff => {
                    let ws = self
                        .ward_ws_base
                        .unwrap_or_else(|| Self::at_realm_d(&lib.typical_ws, self.realm));
                    let we = self.ward_we.unwrap_or(ws);
                    self.ward_we = Some(we + ln.val);
                }
                StaticModKind::ThanThuc => {
                    self.divine_sense =
                        Some(self.divine_sense.unwrap_or(1.0) * (1.0 + ln.val / 100.0));
                }
                StaticModKind::StackEff => {
                    self.stack_eff[ln.el_idx][ln.kind_idx] += ln.val;
                    self.has_stack_eff = true;
                }
                StaticModKind::StackDur => {
                    self.stack_dur[ln.el_idx][ln.kind_idx] += ln.val;
                    self.has_stack_dur = true;
                }
                StaticModKind::LifeSkill => {
                    if let Some((_, v)) = self.life_add.iter_mut().find(|(k, _)| *k == ln.life_key)
                    {
                        *v += ln.val;
                    } else {
                        self.life_add.push((ln.life_key, ln.val));
                    }
                }
            }
        }
    }

    pub(super) fn push_effect(&mut self, e: EffectDef) {
        self.have_eff_hashes.insert(e.id_hash);
        self.effects.push(e);
    }

    pub(super) fn add_counter_dedup(&mut self, c: CounterDef) {
        if !self.counter_idx.contains_key(&c.id_hash) {
            self.counter_idx
                .insert(c.id_hash, self.counters.len() as i32);
            self.counters.push(c);
        }
    }

    pub(super) fn add_state_dedup(&mut self, st: StateDef, is_start: bool) {
        if !self.state_idx.contains_key(&st.id_hash) {
            let idx = self.states.len() as i32;
            self.state_idx.insert(st.id_hash, idx);
            self.states.push(st);
            if is_start {
                if self.state_start_idx < 0 {
                    self.state_start_idx = idx;
                }
                self.state_start_indices.push(idx as usize);
            }
        }
    }

    pub(super) fn has_own_override(&self, short_lower: &str) -> bool {
        self.src_eff_lower.iter().any(|x| x.contains(short_lower))
    }

    pub(super) fn max_art_slots(&self, lib: &LibraryData) -> i32 {
        if lib.slots_by_realm.is_empty() {
            return self.bonus_slots.max(1);
        }
        let r = self.realm.min(lib.slots_by_realm.len() - 1);
        (lib.slots_by_realm[r] + self.bonus_slots).max(1)
    }

    pub(super) fn add_library_effect(
        &mut self,
        lib: &LibraryData,
        name: &str,
        worn: &[Option<&LibItemEntry>],
        counts: &OrdMap<String, f64>,
        apply_lines: bool,
    ) -> Result<(), String> {
        let Some(CompiledEffect::Active(le)) = lib.effects.get(name) else {
            // Absent or CompiledEffect::Inert (all 633 not_run: true entries) -> strictly skipped.
            return Ok(());
        };
        if apply_lines {
            self.apply_static_lines(lib, &le.lines_static);
            if let Some(lp) = le.lines_passive.as_deref() {
                self.push_effect(lp.clone());
            }
        }
        self.pool_more_body *= le.pool_more_body;
        self.pool_more_qi *= le.pool_more_qi;
        for (el, tgts) in &le.stack_alias {
            for &t in tgts {
                if *el < MAXEL && t < 32 {
                    self.stack_alias_mask[*el] |= 1_u32 << (t as u32);
                }
            }
        }
        if le.no_ward {
            self.no_ward = true;
        }
        if le.diagram_always {
            self.diagram_always = true;
        }
        if le.only_tag != TAG_NONE {
            self.only_tags.push(le.only_tag);
        }

        let n = le
            .count_spec
            .as_deref()
            .map_or(1.0, |cs| compute_lib_count(cs, worn, counts));
        let mut added_hashes = Vec::new();
        for rec in &le.records {
            if self.have_eff_hashes.contains(&rec.def.id_hash) {
                continue;
            }
            if n > 0.0 || rec.fixed {
                let mut e = rec.def.clone();
                if n != 1.0 && !rec.fixed {
                    for (ai, act) in e.actions.iter_mut().enumerate() {
                        if act.verb != VerbId::Mod {
                            continue;
                        }
                        for (mi, kv) in act.mod_entries.iter_mut().enumerate() {
                            if rec
                                .bool_mod_pos
                                .iter()
                                .any(|&(ba, bm)| ba == ai && bm == mi)
                            {
                                continue;
                            }
                            kv.val *= n;
                            if kv.key == ModKeyId::CostRed && kv.val.abs() > 1.0 {
                                return Err(format!(
                                    "Effect {}: scaled cost_red out of range",
                                    e.id
                                ));
                            }
                            if kv.key == ModKeyId::NextArtCost {
                                act.next_art_cost = kv.val;
                            } else if kv.key == ModKeyId::SoulReflect {
                                act.soul_reflect = kv.val;
                            } else if kv.key == ModKeyId::CurseReflect {
                                act.curse_reflect = kv.val;
                            }
                        }
                    }
                }
                added_hashes.push(e.id_hash);
                self.effects.push(e);
            }
        }
        self.have_eff_hashes.extend(added_hashes);
        for c in &le.counters {
            self.add_counter_dedup(c.clone());
        }
        for (st, is_s) in &le.states {
            self.add_state_dedup(st.clone(), *is_s);
        }
        self.apply_static_lines(lib, &le.static_lines);
        self.reserved += le.reserve;
        if let Some(fs) = le.free_slots.as_deref() {
            for (fk, &fv) in fs.iter() {
                let cur = self.free_slots.get(fk).copied().unwrap_or(0);
                self.free_slots.insert(fk.clone(), cur + fv);
                match self.free_slots_cd_rules.get_mut(fk) {
                    Some(rules) => rules.push((fv, le.free_slots_min_cd)),
                    None => {
                        self.free_slots_cd_rules
                            .insert(fk.clone(), vec![(fv, le.free_slots_min_cd)]);
                    }
                }
            }
        }
        if le.unscoped_to_scope > 0.0 {
            self.unscoped_to_scope = le.unscoped_to_scope;
        }
        if le.body_as_l3 {
            self.body_as_l3 = true;
        }
        if le.disable_full_set {
            self.disable_full_set = true;
        }
        if le.is_sky_array {
            let h = life_key_hash("carried_ground_share");
            if let Some((_, v)) = self.life_extra.iter_mut().find(|(k, _)| *k == h) {
                *v = 1.0;
            } else {
                self.life_extra.push((h, 1.0));
            }
        }
        for rule in &le.art_tag_grants {
            self.art_tag_grants.push(rule.clone());
        }
        if let Some(cr) = le.close_rules.as_deref() {
            self.close_rules.merge(cr);
        }
        if le.is_pptb {
            let h = fnv1a_64_nz("playing_past_the_break");
            if !self.meter_idx.contains_key(&h) {
                self.meter_idx.insert(h, self.meters.len() as i32);
                self.meters.push(MeterDef {
                    id: "playing_past_the_break".to_owned(),
                    id_hash: h,
                    start: 0.0,
                    p: 0.25,
                });
            }
        }
        Ok(())
    }
}

/// Compiles a build-file JSON object into an immutable, indexed [`Profile`].
pub fn compile_build_json(k: &Constants, lib: &LibraryData, d: &Value) -> Result<Profile, String> {
    let Some(d_obj) = d.as_object() else {
        return Err("build_file must be a Dictionary".to_owned());
    };
    let who = d_obj
        .get("name")
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or("character");
    for ks in d_obj.keys() {
        if !super::build_helpers::is_allowed_build_key(ks) {
            return Err(format!("{who}: field {ks} is not compiled for a Character"));
        }
    }
    let mut st = BuildState::new(lib);
    let max_r = k.max_realm();
    let realm_i = j_i64(d, "realm", 0);
    if max_r < 0 || realm_i < 0 || realm_i > i64::from(max_r) {
        return Err(format!("{who}: realm {realm_i} is not 0-{max_r}"));
    }
    st.realm = realm_i as usize;
    let Some(layers_arr) = d_obj.get("layers").and_then(Value::as_array) else {
        return Err(format!("{who}: \"layers\" is required"));
    };
    if !d_obj.get("arts").is_some_and(Value::is_array) {
        return Err(format!("{who}: \"arts\" is required"));
    }
    for (i, e) in layers_arr.iter().enumerate().take(5) {
        st.base_x[i] = e.as_f64().unwrap_or(0.0);
    }
    st.base_m = lib.offence_m(&st.base_x);
    st.bonus_slots = j_i64(d, "bonus_slots", 0) as i32;
    if let Some(v) = d.get("n_body").and_then(Value::as_f64) {
        if !v.is_finite() || v <= 0.0 {
            return Err(format!("{who}: n_body must be finite and > 0 (got {v})"));
        }
        st.has_n_body = true;
        st.n_body = v;
    }
    if let Some(v) = d.get("n_qi").and_then(Value::as_f64) {
        if !v.is_finite() || v <= 0.0 {
            return Err(format!("{who}: n_qi must be finite and > 0 (got {v})"));
        }
        st.has_n_qi = true;
        st.n_qi = v;
    }
    if let Some(v) = d.get("divine_sense").and_then(Value::as_f64) {
        st.divine_sense = Some(v);
    }
    if let Some(v) = d.get("stage_mult").and_then(Value::as_f64) {
        st.stage_mult = Some(v);
    }
    st.reserved = d.get("reserved").and_then(Value::as_f64).unwrap_or(0.0);
    st.no_ward = j_bool(d, "no_ward", false);
    st.diagram_always = j_bool(d, "diagram_always", false);
    parse_ward_and_body(who, d, &mut st)?;

    if let Some(pur) = d.get("purity").and_then(Value::as_object) {
        for (el_s, pv) in pur {
            let ei = if el_s.is_empty() {
                -1
            } else {
                index_of_name(&k.el_names, el_s)
            };
            if ei < 0 {
                return Err(format!("{who}.purity: unknown field {el_s}"));
            }
            let v = pv.as_f64().unwrap_or(0.0);
            st.purity[ei as usize] = v;
            if v > 0.0 {
                st.purity_pos[ei as usize] = true;
            }
        }
    }
    parse_stack_dicts(k, who, d, &mut st)?;
    if let Some(arr) = d.get("counters").and_then(Value::as_array) {
        for cv in arr {
            st.add_counter_dedup(compile_raw_counter(cv)?);
        }
    }
    if let Some(arr) = d.get("states").and_then(Value::as_array) {
        for sv in arr {
            let (sd, is_s) = compile_raw_state(k, sv)?;
            st.add_state_dedup(sd, is_s);
        }
    }
    if let Some(arr) = d.get("effects").and_then(Value::as_array) {
        for ev in arr {
            let (ef, _) = compile_raw_effect(k, &lib.event_alias, ev, None)?;
            if ef.id.starts_with("eff:") {
                st.src_eff_lower.push(to_ascii_lower(&ef.id));
            }
            st.push_effect(ef);
        }
    }
    if let Some(md) = d.get("meters").and_then(Value::as_object) {
        for (mid, mv) in md {
            let h = fnv1a_64_nz(mid);
            st.meter_idx.insert(h, st.meters.len() as i32);
            st.meters.push(MeterDef {
                id: mid.clone(),
                id_hash: h,
                start: mv.get("start").and_then(Value::as_f64).unwrap_or(0.0),
                p: mv.get("p").and_then(Value::as_f64).unwrap_or(0.0),
            });
        }
    }
    if let Some(arr) = d.get("wards").and_then(Value::as_array) {
        for wv in arr {
            let lw = parse_lib_ward(k, wv, None)?;
            if lw.has_fields {
                st.extra_wards.push(lw);
            }
        }
    }
    expand_arts(k, lib, d, "arts", true, &mut st)?;
    if d.get("alt_arts").is_some_and(Value::is_array) {
        expand_arts(k, lib, d, "alt_arts", false, &mut st)?;
    }
    parse_build_free_slots(d, &mut st)?;
    if let Some(mods) = d.get("modifiers") {
        let (sl, p_eff) = parse_modifier_lines(k, lib, mods, "tech:character")?;
        st.apply_static_lines(lib, &sl);
        if let Some(pe) = p_eff {
            st.push_effect(pe);
        }
    }
    let mut worn_ids: Vec<String> = d
        .get("items")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    if super::build_vows::has_no_extra_artifacts_vow(k, lib, d) && worn_ids.len() > 1 {
        worn_ids.truncate(1);
    }
    let worn_ptrs: Vec<Option<&LibItemEntry>> =
        worn_ids.iter().map(|id| lib.items.get(id)).collect();
    let empty_counts: OrdMap<String, f64> = OrdMap::new();

    let has_worn_gear = j_bool(d, "has_worn_gear", false) || !worn_ids.is_empty();
    if !has_worn_gear {
        let has_body_as_l3 = ["tech_effects", "tree_effects"].iter().any(|key| {
            d.get(*key).and_then(Value::as_array).is_some_and(|arr| {
                arr.iter().any(|ev| {
                    let sh = split_effect_short(ev.as_str().unwrap_or(""));
                    matches!(
                        lib.effects.get(sh),
                        Some(CompiledEffect::Active(le)) if le.body_as_l3
                    )
                })
            })
        });
        if has_body_as_l3 {
            st.lib_done.push("Flesh Beats Treasure".to_owned());
        }
    }

    if let Some(arr) = d.get("tech_effects").and_then(Value::as_array) {
        for ev in arr {
            let tshort = split_effect_short(ev.as_str().unwrap_or(""));
            if tshort.is_empty()
                || st.has_own_override(&to_ascii_lower(tshort))
                || st.lib_done.iter().any(|x| x == tshort)
            {
                continue;
            }
            st.lib_done.push(tshort.to_owned());
            st.add_library_effect(lib, tshort, &worn_ptrs, &empty_counts, true)?;
        }
    }
    for (i, iid) in worn_ids.iter().enumerate() {
        let Some(it) = worn_ptrs[i] else {
            return Err(format!("items: '{iid}' not found"));
        };
        st.apply_static_lines(lib, &it.static_lines);
        if let Some(p) = &it.passive {
            st.push_effect(p.clone());
        }
        st.extra_wards.extend(it.wards.iter().cloned());
        st.reserved += it.reserve_total;
        st.apply_static_lines(lib, &it.reserve_static_lines);
        for rp in &it.reserve_passives {
            st.push_effect(rp.clone());
        }
        for (ei, sh) in it.effect_shorts.iter().enumerate() {
            if st.has_own_override(&it.effect_shorts_lower[ei])
                || st.lib_done.iter().any(|x| x == sh)
            {
                continue;
            }
            st.lib_done.push(sh.clone());
            st.add_library_effect(lib, sh, &worn_ptrs, &empty_counts, true)?;
        }
    }
    if !st.disable_full_set && st.effects.iter().any(effect_has_disable_full_set) {
        st.disable_full_set = true;
    }
    if !st.disable_full_set
        && let Some(arr) = d.get("tree_effects").and_then(Value::as_array)
    {
        for ev in arr {
            let sh = split_effect_short(ev.as_str().unwrap_or(""));
            if lib_effect_disables_full_set(lib, sh) {
                st.disable_full_set = true;
                break;
            }
        }
    }
    apply_sets(lib, &worn_ids, &worn_ptrs, &empty_counts, &mut st)?;
    let counts = compute_build_counts(d, &worn_ptrs, &mut st, lib);
    if let Some(arr) = d.get("tree_effects").and_then(Value::as_array) {
        let on_sheet = j_bool(d, "tree_lines_on_sheet", false);
        for ev in arr {
            let sh = split_effect_short(ev.as_str().unwrap_or(""));
            if sh.is_empty() || st.lib_done.iter().any(|x| x == sh) {
                continue;
            }
            st.lib_done.push(sh.to_owned());
            st.add_library_effect(lib, sh, &worn_ptrs, &counts, !on_sheet)?;
        }
    }
    if st.pool_more_body != 1.0 {
        st.n_body = (if st.has_n_body {
            st.n_body
        } else {
            lib.file_n_body
        }) * st.pool_more_body;
        st.has_n_body = true;
    }
    if st.pool_more_qi != 1.0 {
        st.n_qi = (if st.has_n_qi { st.n_qi } else { lib.file_n_qi }) * st.pool_more_qi;
        st.has_n_qi = true;
    }
    apply_art_tag_grants(k, &mut st);
    for req_tid in st.only_tags.clone() {
        st.arts.retain(|a| a.base.tags.contains(&req_tid));
    }
    let bl3_pts = if !k.body_as_l3_pts.is_empty() {
        &k.body_as_l3_pts
    } else {
        &lib.body_as_l3_pts
    };
    if st.body_as_l3 && !has_worn_gear && !bl3_pts.is_empty() {
        let floor = BuildState::at_realm_d(bl3_pts, st.realm);
        if st.base_x[2] < floor {
            st.base_x[2] = floor;
            st.base_m = lib.offence_m(&st.base_x);
        }
    } else {
        st.body_as_l3 = false;
    }
    apply_prep_choices(k, lib, d, &mut st);
    super::build_vows::enforce_thien_vows_on_state(k, lib, d, &mut st);
    super::build_vows::enforce_close_combat_rules(k, &mut st);
    let ord_arts = validate_free_slots_and_art_caps(k, lib, &st)?;
    apply_unscoped_to_scope(k, d, &mut st);
    apply_art_guards_and_plain_order(k, d, &mut st)?;
    let mut p = finalize_profile(k, lib, d, st, &counts, ord_arts)?;
    let mut pb_ready_cd = apply_pill_tech_layers_phu_bao(k, d, &mut p)?;
    if let Some(diag_v) = d.get("diagram").filter(|v| !v.is_null()) {
        apply_diagram_payload(k, lib, &mut p, &mut pb_ready_cd, diag_v)?;
    }
    bind_all_indices(k, &mut p)?;
    index_effects(k, &mut p);
    p.has_art_guards = p
        .arts
        .iter()
        .chain(p.alt_arts.iter())
        .any(|a| !a.guards.is_empty());
    p.has_art_steps_or_empower = p
        .arts
        .iter()
        .chain(p.alt_arts.iter())
        .any(|a| !a.steps.is_empty() || !a.empower.is_empty());
    p.has_art_movements = p
        .arts
        .iter()
        .chain(p.alt_arts.iter())
        .any(|a| !a.movements.is_empty());
    p.has_soul_art = p
        .arts
        .iter()
        .chain(p.alt_arts.iter())
        .any(|a| a.base.soul_pct > 0.0 || a.base.soul_part > 0.0 || a.base.dtype == k.dt_soul);
    p.has_phu_bao_conds =
        p.phu_bao.present && (!p.phu_bao.guards.is_empty() || !p.phu_bao.gate_conds.is_empty());
    p.shrink_to_fit();
    Ok(p)
}
