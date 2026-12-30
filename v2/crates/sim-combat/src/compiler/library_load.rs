//! GameData loaders for arts, items, and effects into [`LibraryData`].

use serde_json::{Map, Value};
use sim_data::{DataVal, GameData};

use super::build_vows::CloseCombatRules;
use super::constants::data_val_to_json;
use super::library::{
    ArtTagGrantRule, CompiledEffect, LibArtEntry, LibCountSpec, LibEffectBody, LibEffectRecord,
    LibItemEntry, LibraryData, parse_lib_ward, parse_modifier_lines, parse_modifier_lines_iter,
};
use super::library_tables::cond_def_to_json;
use super::raw_expr::{
    compile_raw_art_json, compile_raw_counter, compile_raw_effect, compile_raw_state,
};
use super::{index_of_name, split_effect_short, to_ascii_lower};
use crate::types::{Constants, TAG_NONE};

pub(super) fn load_arts(k: &Constants, gd: &GameData, lib: &mut LibraryData) -> Result<(), String> {
    let cost_scale = lib.cost_scale;
    let file_cost_share = lib.file_cost_share;
    let file_cooldown = lib.file_cooldown;
    let layer_caps = lib.layer_caps;
    let l1_soft = lib.l1_soft;
    let file_l1_floor = lib.file_l1_floor;
    let offence_m =
        |x: &[f64; 5]| super::library::compute_offence_m(x, &layer_caps, &l1_soft, file_l1_floor);
    let scope_el = &lib.scope_element;
    let event_alias = &lib.event_alias;
    let arts_out = &mut lib.arts;
    for (_, _, ad) in gd.combat_arts.iter() {
        let mut obj = Map::new();
        for (fk, fv) in ad.fields.iter() {
            obj.insert(fk.clone(), data_val_to_json(fv));
        }
        obj.entry("id".to_owned())
            .or_insert_with(|| Value::from(ad.id.as_str()));
        obj.entry("element".to_owned())
            .or_insert_with(|| Value::from(ad.element.as_str()));
        obj.entry("kind".to_owned())
            .or_insert_with(|| Value::from(ad.kind.as_str()));
        obj.entry("group".to_owned())
            .or_insert_with(|| Value::from(ad.group.as_str()));
        if ad.cooldown != 0.0 {
            obj.entry("cooldown".to_owned())
                .or_insert_with(|| Value::from(f64::from(ad.cooldown)));
        }
        if ad.cost_share != 0.0 {
            obj.entry("cost_share".to_owned())
                .or_insert_with(|| Value::from(f64::from(ad.cost_share)));
        }
        if !ad.tags.is_empty() {
            obj.entry("tags".to_owned()).or_insert_with(|| {
                Value::Array(ad.tags.iter().cloned().map(Value::from).collect())
            });
        }
        let val = Value::Object(obj);
        let (mut req_root_has, mut req_root_lacks) = (Vec::new(), Vec::new());
        if let Some(req) = val.get("requires").and_then(Value::as_object) {
            for (rk, dst) in [
                ("root_has", &mut req_root_has),
                ("root_lacks", &mut req_root_lacks),
            ] {
                match req.get(rk) {
                    Some(Value::String(s)) => dst.push(index_of_name(&k.el_names, s)),
                    Some(Value::Array(a)) => {
                        for e in a {
                            if let Some(s) = e.as_str() {
                                dst.push(index_of_name(&k.el_names, s));
                            }
                        }
                    }
                    _ => {}
                }
            }
        }
        let mut counters = Vec::new();
        let mut first_cid = String::new();
        if let Some(arr) = val.get("counters").and_then(Value::as_array) {
            for cv in arr {
                let c = compile_raw_counter(cv)?;
                if first_cid.is_empty() {
                    first_cid = c.id.clone();
                }
                counters.push(c);
            }
        }
        let mut states = Vec::new();
        if let Some(arr) = val.get("states").and_then(Value::as_array) {
            for sv in arr {
                states.push(compile_raw_state(k, sv)?);
            }
        }
        let mut effects = Vec::new();
        if let Some(arr) = val.get("effects").and_then(Value::as_array) {
            for ev in arr {
                effects.push(compile_raw_effect(k, event_alias, ev, None)?.0);
            }
        }
        let (art, raw_c_art, raw_cost_share, _) = compile_raw_art_json(
            k,
            &val,
            &super::raw_expr::RawArtOpts {
                default_id: &ad.id,
                default_mov_counter: &first_cid,
                scope_element: scope_el,
                cost_scale,
                file_cost_share,
                file_cooldown,
                base_x: None,
                base_m: 0.0,
            },
            offence_m,
        )?;
        arts_out.insert(
            ad.id.clone(),
            LibArtEntry {
                art,
                raw_c_art,
                raw_cost_share,
                req_root_has,
                req_root_lacks,
                effects,
                counters,
                states,
            },
        );
    }
    Ok(())
}

pub(super) fn load_items(
    k: &Constants,
    gd: &GameData,
    lib: &mut LibraryData,
) -> Result<(), String> {
    for (_, _, it) in gd.combat_items.iter() {
        let is_armour = it.role == "body_gear";
        let (static_lines, passive) = parse_modifier_lines_iter(
            k,
            lib,
            it.modifiers
                .iter()
                .map(|m| (m.key.as_str(), m.value, m.scope.as_slice())),
            &format!("item:{}", it.id),
        )?;
        let mut wards = Vec::new();
        for w in &it.wards {
            if w.fields.is_empty() {
                continue;
            }
            let mut fobj = Map::new();
            for (fk, fv) in w.fields.iter() {
                fobj.insert(fk.clone(), data_val_to_json(fv));
            }
            let lw = parse_lib_ward(
                k,
                &Value::Object(Map::from_iter([("fields".to_owned(), Value::Object(fobj))])),
                Some(is_armour),
            )
            .map_err(|e| format!("item {}: {e}", it.id))?;
            if lw.has_fields {
                wards.push(lw);
            }
        }
        let (mut reserve_total, mut reserve_static_lines, mut reserve_passives) =
            (0.0, Vec::new(), Vec::new());
        for ra in &it.reserve_arts {
            let rv = data_val_to_json(ra);
            reserve_total += rv.get("reserve").and_then(Value::as_f64).unwrap_or(0.0);
            let rid = rv.get("id").and_then(Value::as_str).unwrap_or("");
            if let Some(gv) = rv.get("grants") {
                let (mut sl, rp) =
                    parse_modifier_lines(k, lib, gv, &format!("reserve:{}:{rid}", it.id))?;
                reserve_static_lines.append(&mut sl);
                if let Some(p) = rp {
                    reserve_passives.push(p);
                }
            }
        }
        let mut effect_shorts = Vec::new();
        let mut effect_shorts_lower = Vec::new();
        for ef in &it.effects {
            if let Some(s) = ef.as_str() {
                let sh = split_effect_short(s).to_owned();
                effect_shorts_lower.push(to_ascii_lower(&sh));
                effect_shorts.push(sh);
            }
        }
        let art_tags = if !it.art_tags_groups.is_empty() {
            it.art_tags_groups.clone()
        } else if !it.art_tags.is_empty() {
            vec![it.art_tags.clone()]
        } else {
            Vec::new()
        };
        lib.items.insert(
            it.id.clone(),
            LibItemEntry {
                role: it.role.clone(),
                art_tags,
                static_lines,
                passive,
                wards,
                reserve_total,
                reserve_static_lines,
                reserve_passives,
                effect_shorts,
                effect_shorts_lower,
            },
        );
    }
    Ok(())
}

/// Compiles all authored combat effects from [`GameData::combat_effects`].
pub(super) fn load_effects(
    k: &Constants,
    gd: &GameData,
    lib: &mut LibraryData,
) -> Result<(), String> {
    for (_, _, ef) in gd.combat_effects.iter() {
        if ef.not_run || ef.not_run_reason.as_ref().is_some_and(|s| !s.is_empty()) {
            lib.effects.insert(ef.key.clone(), CompiledEffect::Inert);
            continue;
        }
        let mut body = LibEffectBody {
            pool_more_body: ef.pool_more.get("n_body").copied().unwrap_or(1.0),
            pool_more_qi: ef.pool_more.get("n_qi").copied().unwrap_or(1.0),
            no_ward: ef.no_ward,
            diagram_always: ef.diagram_always,
            only_tag: ef
                .only_tag
                .as_deref()
                .filter(|s| !s.is_empty())
                .map_or(TAG_NONE, |s| k.intern_tag(s)),
            reserve: ef.reserve.as_ref().and_then(DataVal::as_f64).unwrap_or(0.0),
            is_pptb: ef.key == "Playing Past the Break",
            is_sky_array: ef.key == "The Sky Is Your Array",
            count_spec: ef.count.as_ref().map(|c| {
                Box::new(LibCountSpec {
                    has_of: c.of.is_some(),
                    of: c.of.clone().unwrap_or_default(),
                    has_cap: c.cap.is_some(),
                    cap: c.cap.unwrap_or(0.0),
                    has_exact: c.exact.is_some(),
                    exact_val: c.exact.unwrap_or(0.0),
                    has_role: c.role.is_some(),
                    role: c.role.clone().unwrap_or_default(),
                    art_tag: c.art_tag.clone().unwrap_or_default(),
                    minus: c.minus,
                })
            }),
            free_slots_min_cd: ef.free_slots_min_cd.unwrap_or(0.0),
            body_as_l3: ef.body_as_l3,
            unscoped_to_scope: ef
                .unscoped_to_scope
                .as_ref()
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0),
            carried_ground: ef.carried_ground,
            disable_full_set: ef.disable_full_set,
            ..LibEffectBody::default()
        };
        let close_stat_iter = ef
            .closes
            .as_ref()
            .into_iter()
            .flat_map(|c| c.stat_mods.iter())
            .filter(|cl| {
                !ef.lines.iter().chain(ef.static_mods.iter()).any(|ex| {
                    ex.key == cl.key && (ex.value - cl.value).abs() <= 1e-9 && ex.scope == cl.scope
                })
            });
        let (sl, lp) = parse_modifier_lines_iter(
            k,
            lib,
            ef.lines
                .iter()
                .chain(close_stat_iter)
                .map(|l| (l.key.as_str(), l.value, l.scope.as_slice())),
            &format!("lines:{}", ef.key),
        )?;
        body.lines_static = sl;
        body.lines_passive = lp.map(Box::new);
        if let Some(cl) = ef.closes.as_ref() {
            let cr = &cl.combat_rules;
            let opt_usize = |key: &str| {
                cr.get(key)
                    .and_then(DataVal::as_i64)
                    .filter(|&v| v >= 0)
                    .map(|v| v as usize)
            };
            let flag = |key: &str| cr.get(key).and_then(DataVal::as_bool).unwrap_or(false);
            let str_list = |key: &str| -> Vec<String> {
                cr.get(key)
                    .and_then(DataVal::as_list)
                    .map(|arr| {
                        arr.iter()
                            .filter_map(DataVal::as_str)
                            .map(|s| s.trim().to_ascii_lowercase())
                            .filter(|s| !s.is_empty())
                            .collect()
                    })
                    .unwrap_or_default()
            };
            let rules = CloseCombatRules {
                max_arts: opt_usize("max_arts"),
                max_damaging_arts: opt_usize("max_damaging_arts"),
                max_sword_arts: opt_usize("max_sword_arts"),
                max_non_feint_arts: opt_usize("max_non_feint_arts"),
                no_soul_arts: flag("no_soul_arts"),
                no_slow_arts: flag("no_slow_arts"),
                no_quick_arts: flag("no_quick_arts"),
                no_talismans: flag("no_talismans"),
                no_escape: flag("no_escape"),
                max_wards: opt_usize("max_wards"),
                no_companions: flag("no_companions"),
                forbid_elements: str_list("forbid_elements"),
                forbid_dtypes: str_list("forbid_dtypes"),
                only_talisman_ward_escape: flag("only_talisman_ward_escape"),
                only_curse_silence: flag("only_curse_silence"),
            };
            if rules.any() {
                body.close_rules = Some(Box::new(rules));
            }
        }
        if !ef.static_mods.is_empty() {
            body.static_lines = parse_modifier_lines_iter(
                k,
                lib,
                ef.static_mods
                    .iter()
                    .map(|l| (l.key.as_str(), l.value, l.scope.as_slice())),
                &format!("static:{}", ef.key),
            )?
            .0;
        }
        for (el_n, tgts) in ef.stack_alias.iter() {
            let ei = index_of_name(&k.el_names, el_n);
            if ei >= 0 {
                let mut tvec = Vec::with_capacity(tgts.len());
                for t in tgts {
                    let ti = index_of_name(&k.el_names, t);
                    if ti >= 0 {
                        tvec.push(ti as usize);
                    }
                }
                body.stack_alias.push((ei as usize, tvec));
            }
        }
        if !ef.free_slots.is_empty() {
            let mut fs = sim_core::OrdMap::with_capacity(ef.free_slots.len());
            for (fk, &fv) in ef.free_slots.iter() {
                fs.insert(fk.clone(), fv as i32);
            }
            body.free_slots = Some(Box::new(fs));
        }
        for atg in &ef.art_tag_grant {
            if atg.if_tag.is_empty() {
                continue;
            }
            let if_element = {
                let e = index_of_name(&k.el_names, &atg.if_tag);
                if e >= 0 {
                    e
                } else {
                    lib.scope_element.get(&atg.if_tag).copied().unwrap_or(-1)
                }
            };
            let add_tags = atg
                .add_tags
                .iter()
                .filter(|s| !s.is_empty())
                .map(|s| k.intern_tag(s))
                .filter(|&t| t != TAG_NONE)
                .collect();
            let also_element = atg
                .also_element
                .as_deref()
                .filter(|s| !s.is_empty())
                .map_or(-1, |s| {
                    let e = index_of_name(&k.el_names, s);
                    if e >= 0 {
                        e
                    } else {
                        lib.scope_element.get(s).copied().unwrap_or(-1)
                    }
                });
            body.art_tag_grants.push(ArtTagGrantRule {
                if_tag_id: k.intern_tag(&atg.if_tag),
                if_element,
                add_tags,
                also_element,
            });
        }
        for cd in &ef.counters {
            let mut obj = Map::new();
            obj.insert("id".to_owned(), Value::from(cd.id.as_str()));
            if let Some(c) = cd.cap {
                obj.insert("cap".to_owned(), Value::from(c));
            }
            if let Some(dpp) = cd.decay_per_pulse {
                obj.insert("decay_per_pulse".to_owned(), Value::from(dpp));
            }
            if let Some(ds) = cd.decay_share {
                obj.insert("decay_share".to_owned(), Value::from(ds));
            }
            if let Some(ef_v) = cd.each_for {
                obj.insert("each_for".to_owned(), Value::from(ef_v));
            }
            if let Some(g) = &cd.growing {
                obj.insert("growing".to_owned(), data_val_to_json(g));
            }
            if let Some(u) = &cd.upkeep {
                obj.insert("upkeep".to_owned(), data_val_to_json(u));
            }
            let c = compile_raw_counter(&Value::Object(obj))
                .map_err(|e| format!("effect '{}' counter '{}': {e}", ef.key, cd.id))?;
            body.counters.push(c);
        }
        for sd in &ef.states {
            let mut obj = Map::new();
            obj.insert("id".to_owned(), Value::from(sd.id.as_str()));
            obj.insert("start".to_owned(), Value::from(sd.start));
            if let Some(oe) = &sd.override_element {
                obj.insert("override_element".to_owned(), Value::from(oe.as_str()));
            }
            if let Some(sg) = &sd.stance_group {
                obj.insert("stance_group".to_owned(), Value::from(sg.as_str()));
            }
            if !sd.mods.is_empty() {
                let mut merged = Map::new();
                for md in &sd.mods {
                    if let Value::Object(m) = data_val_to_json(md) {
                        merged.extend(m);
                    }
                }
                if !merged.is_empty() {
                    obj.insert("mods".to_owned(), Value::Object(merged));
                }
            }
            let st = compile_raw_state(k, &Value::Object(obj))
                .map_err(|e| format!("effect '{}' state '{}': {e}", ef.key, sd.id))?;
            body.states.push(st);
        }
        for rec in &ef.records {
            let mut robj = Map::new();
            robj.insert("id".to_owned(), Value::from(rec.id.as_str()));
            robj.insert("on".to_owned(), Value::from(rec.on.as_str()));
            if let Some(f) = &rec.filter {
                let mut fobj = Map::new();
                if let Some(x) = &f.art_id {
                    fobj.insert("art_id".to_owned(), Value::from(x.as_str()));
                }
                if !f.not_art_id.is_empty() {
                    let val = if f.not_art_id.len() == 1 {
                        Value::from(f.not_art_id[0].as_str())
                    } else {
                        Value::Array(f.not_art_id.iter().cloned().map(Value::from).collect())
                    };
                    fobj.insert("not_art_id".to_owned(), val);
                }
                if let Some(x) = &f.dtype {
                    fobj.insert("dtype".to_owned(), Value::from(x.as_str()));
                }
                if let Some(x) = &f.element {
                    fobj.insert("element".to_owned(), Value::from(x.as_str()));
                }
                if let Some(x) = &f.group {
                    fobj.insert("group".to_owned(), Value::from(x.as_str()));
                }
                if let Some(x) = f.is_crit {
                    fobj.insert("is_crit".to_owned(), Value::from(x));
                }
                if let Some(x) = &f.kind {
                    fobj.insert("kind".to_owned(), Value::from(x.as_str()));
                }
                if let Some(x) = &f.source {
                    fobj.insert("source".to_owned(), Value::from(x.as_str()));
                }
                if !f.status.is_empty() {
                    let val = if f.status.len() == 1 {
                        Value::from(f.status[0].as_str())
                    } else {
                        Value::Array(f.status.iter().cloned().map(Value::from).collect())
                    };
                    fobj.insert("status".to_owned(), val);
                }
                if !f.tags.is_empty() {
                    fobj.insert(
                        "tags".to_owned(),
                        Value::Array(f.tags.iter().cloned().map(Value::from).collect()),
                    );
                }
                if !f.not_tags.is_empty() {
                    fobj.insert(
                        "not_tags".to_owned(),
                        Value::Array(f.not_tags.iter().cloned().map(Value::from).collect()),
                    );
                }
                robj.insert("filter".to_owned(), Value::Object(fobj));
            }
            if !rec.conds.is_empty() {
                robj.insert(
                    "if".to_owned(),
                    Value::Array(rec.conds.iter().map(cond_def_to_json).collect()),
                );
            }
            if let Some(ch) = &rec.chance {
                robj.insert("chance".to_owned(), data_val_to_json(ch));
            }
            if let Some(lm) = &rec.limit {
                robj.insert("limit".to_owned(), data_val_to_json(lm));
            }
            if let Some(sc) = &rec.scale {
                robj.insert("scale".to_owned(), data_val_to_json(sc));
            }
            if let Some(fx) = &rec.fixed {
                robj.insert("fixed".to_owned(), data_val_to_json(fx));
            }
            if let Some(hd) = &rec.held {
                robj.insert("held".to_owned(), data_val_to_json(hd));
            }
            robj.insert(
                "do".to_owned(),
                Value::Array(
                    rec.actions
                        .iter()
                        .map(|a| {
                            Value::Object(Map::from_iter([(
                                a.verb.clone(),
                                data_val_to_json(&a.payload),
                            )]))
                        })
                        .collect(),
                ),
            );
            let mut bpos = Vec::new();
            let (def, fixed) =
                compile_raw_effect(k, &lib.event_alias, &Value::Object(robj), Some(&mut bpos))
                    .map_err(|e| format!("effect '{}' record '{}': {e}", ef.key, rec.id))?;
            body.records.push(LibEffectRecord {
                def,
                fixed,
                bool_mod_pos: bpos,
            });
        }
        lib.effects
            .insert(ef.key.clone(), CompiledEffect::Active(Box::new(body)));
    }
    Ok(())
}
