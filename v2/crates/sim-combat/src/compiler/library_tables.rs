//! Library ward parsing, set loading, and condition JSON conversion.

use serde_json::{Map, Value};
use sim_data::{DataVal, GameData};

use super::constants::data_val_to_json;
use super::library::{
    CompiledEffect, LibEffectBody, LibSetBonus, LibSetEntry, LibWard, LibraryData,
    parse_modifier_lines,
};
use super::raw_expr::compile_raw_effect;
use super::{index_of_name, split_effect_short};
use crate::types::{Constants, WardModel, fnv1a_64_nz};

pub fn parse_lib_ward(
    k: &Constants,
    wd: &Value,
    own_slot_override: Option<bool>,
) -> Result<LibWard, String> {
    let mut out = LibWard {
        own_slot: own_slot_override
            .unwrap_or_else(|| wd.get("own_slot").and_then(Value::as_bool).unwrap_or(false)),
        cooldown: 5.0,
        up: 3.0,
        ..LibWard::default()
    };
    if !wd.is_object() {
        return Ok(out);
    }
    let Some(fv) = wd.get("fields").filter(|x| x.is_object()) else {
        return Ok(out);
    };
    let model_s = fv.get("model").and_then(Value::as_str).unwrap_or("");
    out.model = match model_s {
        "drain" => WardModel::Drain,
        "per_hit" => WardModel::PerHit,
        "reserved" => WardModel::Reserved,
        "cast" => WardModel::Cast,
        _ => {
            return Err(format!(
                "ward model {model_s} is not drain, per_hit, reserved or cast"
            ));
        }
    };
    out.has_fields = true;
    if let Some(pay) = fv.get("payload").and_then(Value::as_object) {
        for (nm, pv) in pay {
            if nm == "all" {
                out.payload_all = pv.as_f64().unwrap_or(0.0);
            } else {
                let dt = index_of_name(&k.dt_names, nm);
                if dt < 0 {
                    return Err(format!("ward payload unknown dtype: {nm}"));
                }
                out.payload[dt as usize] = pv.as_f64().unwrap_or(0.0);
            }
        }
    }
    out.block = fv.get("block").and_then(Value::as_f64).unwrap_or(0.0);
    out.shield = fv.get("shield").and_then(Value::as_f64).unwrap_or(0.0);
    if let Some(cv) = fv.get("cost") {
        out.has_cost = true;
        out.cost = cv.as_f64().unwrap_or(0.0);
    }
    out.drain_base = fv.get("drain_base").and_then(Value::as_f64).unwrap_or(0.0);
    out.reserve = fv.get("reserve").and_then(Value::as_f64).unwrap_or(0.0);
    out.cooldown = fv.get("cooldown").and_then(Value::as_f64).unwrap_or(5.0);
    out.up = fv.get("up").and_then(Value::as_f64).unwrap_or(3.0);
    out.evade = fv.get("evade").and_then(Value::as_f64).unwrap_or(0.0);
    Ok(out)
}

pub(crate) fn cond_def_to_json(c: &sim_data::EffectCondDef) -> Value {
    if !c.any.is_empty() {
        return serde_json::json!({ "any": c.any.iter().map(cond_def_to_json).collect::<Vec<_>>() });
    }
    let mut obj = Map::new();
    if let Some(r) = &c.read {
        obj.insert("read".to_owned(), Value::from(r.as_str()));
    }
    if let Some(o) = &c.op {
        obj.insert("op".to_owned(), Value::from(o.as_str()));
    }
    if let Some(v) = &c.value {
        obj.insert("value".to_owned(), data_val_to_json(v));
    }
    Value::Object(obj)
}

pub(crate) fn load_sets(k: &Constants, gd: &GameData, lib: &mut LibraryData) -> Result<(), String> {
    for (_, _, s) in gd.items_sets.sets.iter() {
        let mut bonuses = Vec::new();
        for b in &s.bonuses {
            let mut sb = LibSetBonus {
                has_pieces: b.pieces > 0,
                pieces: if b.pieces > 0 {
                    b.pieces as i32
                } else {
                    lib.set_bonus_min_pieces
                },
                ..LibSetBonus::default()
            };
            let mv = b
                .fields
                .get("modifiers")
                .map(data_val_to_json)
                .unwrap_or_else(|| {
                    Value::Array(b.mods.iter().map(|m| {
                    serde_json::json!({ "key": m.stat, "value": m.value, "scope": m.scope })
                }).collect())
                });
            if mv.is_array() {
                let (sl, p) = parse_modifier_lines(k, lib, &mv, &format!("set:{}", s.id))?;
                sb.static_lines = sl;
                sb.passive = p;
            }
            if let Some(rec) = b
                .fields
                .get("record")
                .map(data_val_to_json)
                .filter(Value::is_object)
            {
                let (mut def, _) = compile_raw_effect(k, &lib.event_alias, &rec, None)
                    .map_err(|e| format!("set '{}' bonus record: {e}", s.id))?;
                let eff_need = if sb.has_pieces {
                    sb.pieces
                } else {
                    s.pieces.len() as i32
                };
                def.id = if eff_need == s.pieces.len() as i32 {
                    format!("set:{}:full", s.id)
                } else {
                    format!("set:{}:{eff_need}", s.id)
                };
                def.id_hash = fnv1a_64_nz(&def.id);
                sb.inline_record = Some(def);
            } else if let Some(ef) = b.fields.get("effect").and_then(DataVal::as_str) {
                sb.effect_short = Some(split_effect_short(ef).to_owned());
            }
            bonuses.push(sb);
        }
        lib.sets.push(LibSetEntry {
            id: s.id.clone(),
            pieces: s.pieces.clone(),
            bonuses,
        });
    }
    Ok(())
}

impl LibEffectBody {
    /// Releases spare capacity on all nested vectors, strings, maps, and boxed records.
    pub fn shrink_to_fit(&mut self) {
        self.lines_static.shrink_to_fit();
        if let Some(lp) = self.lines_passive.as_deref_mut() {
            lp.shrink_to_fit();
        }
        for (_, targets) in &mut self.stack_alias {
            targets.shrink_to_fit();
        }
        self.stack_alias.shrink_to_fit();
        if let Some(cs) = self.count_spec.as_deref_mut() {
            cs.of.shrink_to_fit();
            cs.role.shrink_to_fit();
            cs.art_tag.shrink_to_fit();
        }
        for r in &mut self.records {
            r.def.shrink_to_fit();
            r.bool_mod_pos.shrink_to_fit();
        }
        self.records.shrink_to_fit();
        for c in &mut self.counters {
            c.shrink_to_fit();
        }
        self.counters.shrink_to_fit();
        for (st, _) in &mut self.states {
            st.shrink_to_fit();
        }
        self.states.shrink_to_fit();
        self.static_lines.shrink_to_fit();
        if let Some(fs) = self.free_slots.as_deref_mut() {
            fs.shrink_to_fit();
        }
        for g in &mut self.art_tag_grants {
            g.add_tags.shrink_to_fit();
        }
        self.art_tag_grants.shrink_to_fit();
    }
}

impl LibraryData {
    /// Releases spare capacity across every map, vector, string, and compiled entry.
    pub fn shrink_to_fit(&mut self) {
        self.typical_ws.shrink_to_fit();
        self.typical_block.shrink_to_fit();
        self.slots_by_realm.shrink_to_fit();
        self.ward_slots_by_realm.shrink_to_fit();
        self.body_as_l3_pts.shrink_to_fit();
        for (_, ps) in self.prep_choices.iter_mut() {
            for s in &mut ps.allowed_situations {
                s.shrink_to_fit();
            }
            ps.allowed_situations.shrink_to_fit();
            ps.life_val_key.shrink_to_fit();
            ps.option_life_vals.shrink_to_fit();
            for (_, v) in ps.option_mods.iter_mut() {
                v.shrink_to_fit();
            }
            ps.option_mods.shrink_to_fit();
            ps.per_pick_mods.shrink_to_fit();
            ps.easy_trial_effect.shrink_to_fit();
            ps.sets_life_value.shrink_to_fit();
        }
        self.prep_choices.shrink_to_fit();
        self.passive_mods.shrink_to_fit();
        self.static_mods.shrink_to_fit();
        for s in &mut self.out_of_fight {
            s.shrink_to_fit();
        }
        self.out_of_fight.shrink_to_fit();
        self.scope_element.shrink_to_fit();
        self.scope_dtype.shrink_to_fit();
        self.event_alias.shrink_to_fit();
        for (_, entry) in self.arts.iter_mut() {
            entry.art.shrink_to_fit();
            entry.req_root_has.shrink_to_fit();
            entry.req_root_lacks.shrink_to_fit();
            for e in &mut entry.effects {
                e.shrink_to_fit();
            }
            entry.effects.shrink_to_fit();
            for c in &mut entry.counters {
                c.shrink_to_fit();
            }
            entry.counters.shrink_to_fit();
            for (st, _) in &mut entry.states {
                st.shrink_to_fit();
            }
            entry.states.shrink_to_fit();
        }
        self.arts.shrink_to_fit();
        for (_, it) in self.items.iter_mut() {
            it.role.shrink_to_fit();
            for tags in &mut it.art_tags {
                for t in tags.iter_mut() {
                    t.shrink_to_fit();
                }
                tags.shrink_to_fit();
            }
            it.art_tags.shrink_to_fit();
            it.static_lines.shrink_to_fit();
            if let Some(p) = &mut it.passive {
                p.shrink_to_fit();
            }
            it.wards.shrink_to_fit();
            it.reserve_static_lines.shrink_to_fit();
            for rp in &mut it.reserve_passives {
                rp.shrink_to_fit();
            }
            it.reserve_passives.shrink_to_fit();
            for s in &mut it.effect_shorts {
                s.shrink_to_fit();
            }
            it.effect_shorts.shrink_to_fit();
            for s in &mut it.effect_shorts_lower {
                s.shrink_to_fit();
            }
            it.effect_shorts_lower.shrink_to_fit();
        }
        self.items.shrink_to_fit();
        for (_, ef) in self.effects.iter_mut() {
            if let CompiledEffect::Active(body) = ef {
                body.shrink_to_fit();
            }
        }
        self.effects.shrink_to_fit();
        for se in &mut self.sets {
            se.id.shrink_to_fit();
            for pc in &mut se.pieces {
                pc.shrink_to_fit();
            }
            se.pieces.shrink_to_fit();
            for b in &mut se.bonuses {
                b.static_lines.shrink_to_fit();
                if let Some(p) = &mut b.passive {
                    p.shrink_to_fit();
                }
                if let Some(ir) = &mut b.inline_record {
                    ir.shrink_to_fit();
                }
                if let Some(s) = &mut b.effect_short {
                    s.shrink_to_fit();
                }
            }
            se.bonuses.shrink_to_fit();
        }
        self.sets.shrink_to_fit();
    }
}
