//! Normalization, validation, and JSON extraction helpers for `import_tables.rs`.

use serde_json::{Map, Value};
use sim_core::{IdKey, MAX_TABLE_ID, OrdMap, SimError, SimResult, Table};

/// Rejects record IDs above [`MAX_TABLE_ID`] before touching dense ledger/table vectors.
pub(super) fn check_id_bound(key: &str, raw: u32) -> SimResult<()> {
    if raw > MAX_TABLE_ID {
        return Err(SimError::SaveCorrupt {
            reason: format!("record id {key} exceeds {MAX_TABLE_ID}"),
        });
    }
    Ok(())
}

/// Ensures every typed table record's embedded `id` matches its map key.
pub(super) fn check_record_id(table: &str, key: &str, rec_id: &str) -> SimResult<()> {
    if rec_id.is_empty() || rec_id != key {
        return Err(SimError::SaveCorrupt {
            reason: format!("{table}[{key}].id '{rec_id}' does not match key '{key}'"),
        });
    }
    Ok(())
}

/// Ensures any present `"id"` field on an untyped table row is a string matching `key`.
pub(super) fn check_optional_id_str(
    table: &str,
    key: &str,
    id_val: Option<&Value>,
) -> SimResult<()> {
    let Some(val) = id_val else {
        return Ok(());
    };
    match val.as_str() {
        Some(s) if s == key => Ok(()),
        Some(s) => Err(SimError::SaveCorrupt {
            reason: format!("{table}[{key}].id '{s}' does not match key '{key}'"),
        }),
        None => Err(SimError::SaveCorrupt {
            reason: format!("{table}[{key}].id must be a string matching key '{key}', got {val}"),
        }),
    }
}

/// Unpacks 11-element arrays in `w_world_ledgers["eras"]` into 14-key era objects,
/// matching v1 `WorldDB._hydrate_world_ledgers_eras` (`world_db.gd:7685-7715`).
pub(super) fn hydrate_world_ledgers_eras(wl: &mut OrdMap<String, Value>) {
    let Some(Value::Array(eras)) = wl.get_mut("eras") else {
        return;
    };
    let as_int = |v: &Value| -> i64 {
        v.as_i64()
            .or_else(|| {
                v.as_f64()
                    .filter(|f| {
                        f.is_finite()
                            && *f == f.trunc()
                            && *f >= (i64::MIN as f64)
                            && *f < 9_223_372_036_854_775_808.0
                    })
                    .map(|f| f as i64)
            })
            .unwrap_or(0)
    };
    let as_str_owned = |v: &Value| -> String {
        match v {
            Value::Null => String::new(),
            Value::String(s) => s.clone(),
            other => other.to_string(),
        }
    };
    for slot in eras.iter_mut() {
        let Some(a) = slot.as_array() else {
            continue;
        };
        if a.len() != 11 {
            continue;
        }
        let eid = as_str_owned(&a[1]);
        let mut obj = Map::new();
        obj.insert("seq".to_owned(), Value::Number(as_int(&a[0]).into()));
        obj.insert("era_id".to_owned(), Value::String(eid.clone()));
        obj.insert(
            "source_id".to_owned(),
            Value::String(format!("npc_arc:{eid}")),
        );
        obj.insert("kind".to_owned(), Value::String("arc_resolved".to_owned()));
        obj.insert("year".to_owned(), Value::Number(as_int(&a[2]).into()));
        obj.insert("season".to_owned(), Value::Number(as_int(&a[3]).into()));
        obj.insert("start_year".to_owned(), Value::Number(as_int(&a[4]).into()));
        obj.insert("end_year".to_owned(), Value::Number(as_int(&a[5]).into()));
        obj.insert("people".to_owned(), a[6].clone());
        obj.insert("sects".to_owned(), a[7].clone());
        obj.insert("places".to_owned(), a[8].clone());
        obj.insert("event_id".to_owned(), Value::String(as_str_owned(&a[9])));
        obj.insert("tier".to_owned(), Value::String("emergent_arc".to_owned()));
        obj.insert("cause_ref".to_owned(), Value::String(as_str_owned(&a[10])));
        *slot = Value::Object(obj);
    }
}

/// Remaps v1 `markets.{classes,crafted}[*]` (`stock -> s`, `s -> supply_last`, copying `d -> d_last`).
pub(crate) fn normalize_v1_market_classes(fields: &mut OrdMap<String, Value>) {
    for bucket in ["classes", "crafted"] {
        let Some(Value::Object(entries)) = fields.get_mut(bucket) else {
            continue;
        };
        for val in entries.values_mut() {
            let Some(obj) = val.as_object_mut() else {
                continue;
            };
            if obj.contains_key("stock") && !obj.contains_key("supply_last") {
                let stock = obj.remove("stock");
                let old_s = obj.remove("s");
                if let Some(st) = stock {
                    obj.insert("s".to_owned(), st);
                }
                if let Some(s) = old_s {
                    obj.insert("supply_last".to_owned(), s);
                }
                if !obj.contains_key("d_last")
                    && let Some(d) = obj.get("d").cloned()
                {
                    obj.insert("d_last".to_owned(), d);
                }
            }
        }
    }
}

/// Normalizes legacy v1 `provinces.buildings` arrays into keyed objects without dropping duplicates.
pub(super) fn normalize_v1_province_buildings(obj: &mut Map<String, Value>) {
    let Some(Value::Array(arr)) = obj.get_mut("buildings") else {
        return;
    };
    let mut out = Map::new();
    for (idx, mut entry) in std::mem::take(arr).into_iter().enumerate() {
        let Some(bobj) = entry.as_object_mut() else {
            out.insert(format!("_row_{idx}"), entry);
            continue;
        };
        if !bobj.contains_key("ruined")
            && bobj.get("state").and_then(Value::as_str) == Some("ruined")
        {
            bobj.insert("ruined".to_owned(), Value::Bool(true));
        }
        let base_key = bobj
            .get("kind")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map_or_else(|| format!("_row_{idx}"), str::to_owned);
        let key = if !out.contains_key(&base_key) {
            base_key
        } else if let Some(bid) = bobj
            .get("id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty() && !out.contains_key(*s))
        {
            bid.to_owned()
        } else {
            (2_usize..)
                .map(|n| format!("{base_key}#{n}"))
                .find(|c| !out.contains_key(c))
                .unwrap_or_else(|| format!("_row_{idx}"))
        };
        out.insert(key, entry);
    }
    obj.insert("buildings".to_owned(), Value::Object(out));
}

/// Inserts an imported row, rejecting IDs beyond the table ceiling.
pub(super) fn insert_row<Id: IdKey, T>(
    table: &mut Table<Id, T>,
    key: &str,
    id: Id,
    rec: T,
) -> SimResult<()> {
    table
        .try_insert_with_id(id, rec)
        .map(|_| ())
        .map_err(|_| SimError::SaveCorrupt {
            reason: format!("record id {key} exceeds {MAX_TABLE_ID}"),
        })
}

pub(super) fn obj_to_ordmap(val: Value, path: &str) -> SimResult<OrdMap<String, Value>> {
    let Value::Object(map) = val else {
        return Err(SimError::SaveCorrupt {
            reason: format!("{path} must be an object"),
        });
    };
    let mut out = OrdMap::new();
    for (k, v) in map {
        out.insert(k, v);
    }
    Ok(out)
}

/// Reads a stone amount. Godot omits zero balances, so a missing key is `0.0`;
/// anything present must be a number or the money would vanish unnoticed.
pub(super) fn currency(val: Option<&Value>, path: &str) -> SimResult<f64> {
    let Some(v) = val else {
        return Ok(0.0);
    };
    v.as_f64().ok_or_else(|| SimError::SaveCorrupt {
        reason: format!("{path} must be a number, got {v}"),
    })
}

pub(super) fn currency_map(val: Option<&Value>, path: &str) -> SimResult<OrdMap<String, f64>> {
    let mut out = OrdMap::new();
    match val {
        None => {}
        Some(Value::Object(map)) => {
            for (k, v) in map {
                out.insert(k.clone(), currency(Some(v), &format!("{path}.{k}"))?);
            }
        }
        Some(_) => {
            return Err(SimError::SaveCorrupt {
                reason: format!("{path} must be an object"),
            });
        }
    }
    Ok(out)
}
