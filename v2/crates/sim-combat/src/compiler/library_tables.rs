//! Library ward parsing, set loading, and condition JSON conversion.

use serde_json::{Map, Value};
use sim_data::{DataVal, GameData};

use super::constants::data_val_to_json;
use super::library::{LibSetBonus, LibSetEntry, LibWard, LibraryData, parse_modifier_lines};
use super::raw_expr::compile_raw_effect;
use super::{index_of_name, split_effect_short};
use crate::types::{Constants, WardModel, fnv1a_64_nz};

pub fn parse_lib_ward(k: &Constants, wd: &Value, own_slot_override: Option<bool>) -> LibWard {
    let mut out = LibWard {
        own_slot: own_slot_override
            .unwrap_or_else(|| wd.get("own_slot").and_then(Value::as_bool).unwrap_or(false)),
        cooldown: 5.0,
        up: 3.0,
        ..LibWard::default()
    };
    let Some(fv) = wd.get("fields").filter(|x| x.is_object()) else {
        return out;
    };
    out.model = match fv.get("model").and_then(Value::as_str).unwrap_or("") {
        "drain" => WardModel::Drain,
        "per_hit" => WardModel::PerHit,
        "reserved" => WardModel::Reserved,
        "cast" => WardModel::Cast,
        _ => return out,
    };
    out.has_fields = true;
    if let Some(pay) = fv.get("payload").and_then(Value::as_object) {
        for (nm, pv) in pay {
            if nm == "all" {
                out.payload_all = pv.as_f64().unwrap_or(0.0);
            } else {
                let dt = index_of_name(&k.dt_names, nm);
                if dt >= 0 {
                    out.payload[dt as usize] = pv.as_f64().unwrap_or(0.0);
                }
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
    out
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

pub(crate) fn load_sets(
    k: &mut Constants,
    gd: &GameData,
    lib: &mut LibraryData,
) -> Result<(), String> {
    let event_alias = lib.event_alias.clone();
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
                .get(&"modifiers".to_owned())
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
                .get(&"record".to_owned())
                .map(data_val_to_json)
                .filter(Value::is_object)
            {
                if let Ok((mut def, _)) = compile_raw_effect(k, &event_alias, &rec, None) {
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
                }
            } else if let Some(ef) = b.fields.get(&"effect".to_owned()).and_then(DataVal::as_str) {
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
