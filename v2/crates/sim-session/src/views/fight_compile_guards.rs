//! Per-art guard expression parser and JSON collector split from `fight_compile_gear.rs`.

use serde_json::{Value, json};
use sim_data::PersonRecord;

/// Splits `s` on ASCII keyword `kw` case-insensitively and trims each segment.
fn split_guard_kw<'a>(s: &'a str, kw: &str) -> Vec<&'a str> {
    let bytes = s.as_bytes();
    let klen = kw.len();
    let (mut parts, mut start, mut i) = (Vec::new(), 0, 0);
    while i + klen <= bytes.len() {
        if bytes[i..i + klen].eq_ignore_ascii_case(kw.as_bytes()) {
            parts.push(s[start..i].trim());
            i += klen;
            start = i;
        } else {
            i += 1;
        }
    }
    parts.push(s[start..].trim());
    parts
}

/// Parses one v1 predicate clause (`own.hp_share<=0.50`, `foe.hp_share<=0.35`, `fight.time>=10`).
fn parse_guard_clause(clause: &str) -> Option<Value> {
    let trimmed = clause.trim();
    if trimmed.is_empty() || trimmed.len() > 64 {
        return None;
    }
    let (lhs, op, rhs) = ["<=", ">=", "==", "<", ">"].iter().find_map(|&op| {
        trimmed
            .split_once(op)
            .map(|(l, r)| (l.trim(), op, r.trim()))
    })?;
    let read = match lhs.to_ascii_lowercase().as_str() {
        "own.hp_share" => "own.hp_share",
        "own.qi_share" => "own.qi_share",
        "foe.hp_share" => "foe.hp_share",
        "foe.qi_share" => "foe.qi_share",
        "own.ward_share" => "own.ward_share",
        "foe.ward_share" => "foe.ward_share",
        "own.cleansable" => "own.cleansable",
        "foe.cleansable" => "foe.cleansable",
        "fight.time" | "time" => "time",
        _ => return None,
    };
    let raw = rhs
        .trim_end_matches(['%', 's', 'S'])
        .trim()
        .parse::<f64>()
        .ok()
        .filter(|v| v.is_finite())?;
    let value = if rhs.ends_with('%') || (read.ends_with("_share") && raw > 1.0) {
        raw / 100.0
    } else {
        raw
    };
    Some(json!({"read": read, "op": op, "value": value}))
}

fn parse_guard_expr(mode: &str) -> Option<Vec<Value>> {
    if mode.is_empty() || mode.len() > 192 {
        return None;
    }
    let (mut out, mut total) = (Vec::new(), 0usize);
    for and_part in split_guard_kw(mode, " AND ") {
        let or_parts = split_guard_kw(and_part, " OR ");
        let mut parsed = Vec::with_capacity(or_parts.len());
        for c in or_parts {
            parsed.push(parse_guard_clause(c)?);
            total += 1;
            if total > 4 {
                return None;
            }
        }
        out.push(if parsed.len() == 1 {
            parsed.pop()?
        } else {
            json!({"any": parsed})
        });
    }
    (!out.is_empty()).then_some(out)
}

/// Parses one guard mode slug or v1 predicate expression (`AND`/`OR`) into canonical `sim-combat`
/// condition objects (`RC505-P2-14`). `"hp_lt_*"` emits strict `"<"` and `"manual"` emits an
/// unsatisfiable guard so manual arts never auto-fire.
#[must_use]
pub(in super::super) fn parse_guard_mode_conds(mode: &str) -> Option<Vec<Value>> {
    let mode = mode.trim();
    let (read, op, value) = match mode {
        "manual" => ("time", ">=", 1.0e9),
        "hp_lt_50" => ("own.hp_share", "<", 0.50),
        "hp_le_50" => ("own.hp_share", "<=", 0.50),
        "hp_le_30" => ("own.hp_share", "<=", 0.30),
        "hp_lt_25" => ("own.hp_share", "<", 0.25),
        "hp_le_25" => ("own.hp_share", "<=", 0.25),
        "qi_ge_25" => ("own.qi_share", ">=", 0.25),
        "qi_ge_40" => ("own.qi_share", ">=", 0.40),
        "qi_ge_65" => ("own.qi_share", ">=", 0.65),
        "foe_hp_le_35" => ("foe.hp_share", "<=", 0.35),
        "cleanse_any" => ("own.cleansable", ">", 0.0),
        "after_6s" => ("time", ">=", 6.0),
        _ => return parse_guard_expr(mode),
    };
    Some(vec![json!({"read": read, "op": op, "value": value})])
}

/// Per-art guard mode: user `guard:<art_id>` extra, else imported v1
/// `interaction_flags["art_guards"][<art_id>]` (string mode slug OR `Value::Array` condition
/// list mapped to `"custom"`, `RC15-5C-12`, `RC16-5C-04`, `fighter_compiler.gd:1259-1270`).
#[must_use]
pub(crate) fn art_guard_mode(person: &PersonRecord, art_id: &str) -> Option<String> {
    if let Some(s) = person
        .extras
        .get(&format!("guard:{art_id}"))
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
    {
        return Some(s.to_owned());
    }
    let raw = person
        .interaction_flags
        .as_ref()
        .and_then(|f| f.get("art_guards"))
        .and_then(|g| g.get(art_id))?;
    if let Some(s) = raw.as_str().filter(|s| !s.is_empty()) {
        return Some(s.to_owned());
    }
    if raw.as_array().is_some_and(|arr| !arr.is_empty()) {
        return Some("custom".to_owned());
    }
    None
}

/// Collects per-art guard entries into the `art_guards` JSON map when any exist, preserving
/// imported v1 `Value::Array` condition-dict lists verbatim (`RC16-5C-04`).
#[must_use]
pub(crate) fn collect_art_guards_json(person: &PersonRecord) -> Value {
    let mut guards = serde_json::Map::new();
    let mut ids: Vec<String> = person
        .extras
        .keys()
        .filter_map(|k| k.strip_prefix("guard:").map(str::to_owned))
        .collect();
    let if_guards = person
        .interaction_flags
        .as_ref()
        .and_then(|f| f.get("art_guards"))
        .and_then(Value::as_object);
    if let Some(m) = if_guards {
        ids.extend(m.keys().cloned());
    }
    ids.sort();
    ids.dedup();
    for aid in ids {
        if let Some(mode) = person
            .extras
            .get(&format!("guard:{aid}"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            if mode != "auto"
                && let Some(conds) = parse_guard_mode_conds(mode)
            {
                guards.insert(aid, Value::Array(conds));
            }
            continue;
        }
        if let Some(raw) = if_guards.and_then(|m| m.get(&aid)) {
            if let Some(arr) = raw.as_array().filter(|a| !a.is_empty()) {
                guards.insert(aid, Value::Array(arr.clone()));
            } else if let Some(mode) = raw.as_str().filter(|s| !s.is_empty() && *s != "auto")
                && let Some(conds) = parse_guard_mode_conds(mode)
            {
                guards.insert(aid, Value::Array(conds));
            }
        }
    }
    Value::Object(guards)
}
