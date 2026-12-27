//! Condition and effect conversion helpers extracted from `events::convert` to stay `<= 780` LOC.

use serde_json::Value;
use sim_core::OrdMap;
use sim_data::DataVal;

use crate::events::conditions::Condition;
use crate::events::stories::{EventEffect, FollowupSpec};
use crate::story_facts::json_i64;

/// Converts a single polymorphic `DataVal` condition tree into [`Condition`].
#[must_use]
pub fn convert_condition(dv: &DataVal) -> Condition {
    let Some(map) = dv.as_map() else {
        return Condition::Always;
    };
    if map.is_empty() {
        return Condition::Always;
    }
    let cond_type = map.get("type").and_then(DataVal::as_str).unwrap_or("");
    let children = || -> Vec<Condition> {
        map.get("conditions")
            .or_else(|| map.get("items"))
            .and_then(DataVal::as_list)
            .map(|arr| arr.iter().map(convert_condition).collect())
            .unwrap_or_default()
    };
    // Typed variants read the root actor; anything scoped elsewhere or inverted keeps its payload.
    let on_root = matches!(
        map.get("scope").and_then(DataVal::as_str),
        None | Some("" | "root" | "player")
    ) && !map.contains_key("cast_key");
    let number = map
        .get("value")
        .or_else(|| map.get("realm"))
        .and_then(dv_i64);
    let flag_false = map.get("value").and_then(DataVal::as_bool) == Some(false);
    match (cond_type, number) {
        ("", _) => Condition::Always,
        ("all", _) => Condition::All { items: children() },
        ("any", _) => Condition::Any { items: children() },
        ("not", _) => Condition::Not {
            item: Box::new(
                map.get("item")
                    .or_else(|| map.get("cond"))
                    .or_else(|| map.get("condition"))
                    .map_or(Condition::Always, convert_condition),
            ),
        },
        ("realm_min", Some(value)) if on_root => Condition::MinRealm { value },
        ("realm_max", Some(value)) if on_root => Condition::MaxRealm { value },
        ("has_flag", _) if !flag_false => Condition::HasFlag {
            flag: str_field(map, "flag"),
            scope: Some(str_field_or(map, "scope", "root")),
        },
        ("linh_thach_min", _) if on_root => Condition::MinStones {
            amount: map
                .get("value")
                .or_else(|| map.get("amount"))
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0),
        },
        (other, _) => Condition::Custom {
            cond_type: other.to_owned(),
            payload: dataval_to_json(dv),
        },
    }
}

/// Converts a single `DataVal` effect object into an executable [`EventEffect`].
#[must_use]
pub fn convert_effect(dv: &DataVal) -> Option<EventEffect> {
    let map = dv.as_map()?;
    let ty = map.get("type").and_then(DataVal::as_str)?;
    match ty {
        "linh_thach" => {
            let source = str_field_or(map, "source", "event_reward");
            let sect = str_field(map, "sect");
            if let Some(amt) = map.get("amount").and_then(DataVal::as_f64) {
                if !sect.is_empty()
                    || matches!(
                        source.as_str(),
                        "other_purse" | "sect" | "commons" | "victim" | "stash"
                    )
                {
                    Some(EventEffect::Custom {
                        effect_type: "linh_thach_routed".to_owned(),
                        payload: serde_json::json!({
                            "amount": amt,
                            "source": source,
                            "sect": sect,
                        }),
                    })
                } else {
                    Some(EventEffect::StonesDelta {
                        amount: amt,
                        cause: source,
                    })
                }
            } else {
                let (lo, hi) = parse_frac_range(map.get("budget_frac"));
                Some(EventEffect::Custom {
                    effect_type: "linh_thach_budget".to_owned(),
                    payload: serde_json::json!({
                        "lo": lo,
                        "hi": hi,
                        "source": source,
                        "sect": sect,
                    }),
                })
            }
        }
        "tu_vi" => {
            if let Some(amt) = map.get("amount").and_then(DataVal::as_f64) {
                Some(EventEffect::TuViDelta { amount: amt })
            } else {
                let (lo, hi) = parse_frac_range(map.get("budget_frac"));
                Some(EventEffect::Custom {
                    effect_type: "tu_vi_budget".to_owned(),
                    payload: serde_json::json!({ "lo": lo, "hi": hi }),
                })
            }
        }
        "tam_ma" => Some(EventEffect::TamMaDelta {
            amount: map.get("amount").and_then(DataVal::as_f64).unwrap_or(0.0),
        }),
        "set_flag" => Some(EventEffect::SetFlag {
            scope: str_field_or(map, "scope", "root"),
            name: str_field(map, "flag"),
            value: map.get("value").and_then(DataVal::as_bool).unwrap_or(true),
            ttl_seasons: map.get("expires_seasons").and_then(DataVal::as_i64),
        }),
        "clear_flag" => Some(EventEffect::ClearFlag {
            scope: str_field_or(map, "scope", "root"),
            name: str_field(map, "flag"),
        }),
        "var_add" => Some(EventEffect::AddVar {
            scope: str_field_or(map, "scope", "story"),
            name: str_field(map, "var"),
            delta: map.get("amount").and_then(dv_i64).unwrap_or(1),
            min: i64::MIN / 4,
            max: i64::MAX / 4,
        }),
        "story_stage" => Some(EventEffect::AdvanceStory {
            next_stage: str_field(map, "stage"),
        }),
        "story_end" => Some(EventEffect::EndStory {
            status: str_field_or(map, "status", "done"),
        }),
        "story_start" => Some(EventEffect::StartStory {
            story_id: str_field(map, "story_id"),
        }),
        "schedule_followup" => {
            let (delay_min, delay_max) = match map.get("delay_seasons").or_else(|| map.get("delay"))
            {
                Some(DataVal::List(list)) => {
                    let lo = list.first().and_then(DataVal::as_i64).unwrap_or(1);
                    let hi = list.get(1).and_then(DataVal::as_i64).unwrap_or(lo);
                    (lo.max(0), hi.max(lo.max(0)))
                }
                Some(dv_int) => {
                    let d = dv_int.as_i64().unwrap_or(1).max(0);
                    (d, d)
                }
                None => (1, 1),
            };
            Some(EventEffect::ScheduleFollowup {
                spec: FollowupSpec {
                    event_id: str_field(map, "event_id"),
                    delay_seasons: delay_min,
                    delay_max_seasons: delay_max,
                    target_root: str_field(map, "target_root"),
                    wait_seasons: map
                        .get("wait_seasons")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(4),
                    hook: str_field(map, "hook"),
                    hook_place_id: str_field(map, "hook_place_id"),
                    allow_dead_other: map
                        .get("allow_dead_other")
                        .and_then(DataVal::as_bool)
                        .unwrap_or(false),
                },
            })
        }
        "pin_dao_lu" | "add_dao_lu" | "marry" => Some(EventEffect::OfferDaoLu),
        "tie_add" | "tie_strengthen" => {
            let kind = str_field(map, "kind");
            let op = match kind.as_str() {
                "dao_lu" => "pin_dao_lu".to_owned(),
                "ket_nghia" => "pin_ket_nghia".to_owned(),
                "su_do" => "pin_su_do".to_owned(),
                "kin" => "pin_kin".to_owned(),
                "debt" => "debt".to_owned(),
                other => format!("soft_{other}"),
            };
            // Preserve `"other"` so story anchor resolution stays distinct from stage cameo `npc_id`.
            let raw_npc = opt_str_field(map, "npc_id")
                .or_else(|| opt_str_field(map, "npc"))
                .or_else(|| opt_str_field(map, "other"))
                .filter(|s| !matches!(s.as_str(), "event_npc" | "npc"));
            Some(EventEffect::TieOp {
                op,
                other_id: raw_npc,
                strength: map
                    .get("delta")
                    .or_else(|| map.get("amount"))
                    .and_then(DataVal::as_i64)
                    .unwrap_or(10),
                holder: str_field_or(map, "holder", "npc"),
                authored: map
                    .get("authored")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false),
                allow_vow_break: map
                    .get("allow_vow_break")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false),
            })
        }
        "tie_weaken" => {
            let kind = str_field_or(map, "kind", "friend");
            let op = match kind.as_str() {
                "debt" => "debt".to_owned(),
                other => format!("soft_{other}"),
            };
            let raw_npc = opt_str_field(map, "npc_id")
                .or_else(|| opt_str_field(map, "npc"))
                .or_else(|| opt_str_field(map, "other"))
                .filter(|s| !matches!(s.as_str(), "event_npc" | "npc"));
            let mag = map
                .get("delta")
                .or_else(|| map.get("amount"))
                .and_then(DataVal::as_i64)
                .unwrap_or(20)
                .abs();
            Some(EventEffect::TieOp {
                op,
                other_id: raw_npc,
                strength: -mag,
                holder: str_field_or(map, "holder", "npc"),
                authored: map
                    .get("authored")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false),
                allow_vow_break: false,
            })
        }
        "tie_end" | "trait_trigger" => Some(EventEffect::Custom {
            effect_type: ty.to_owned(),
            payload: dataval_to_json(dv),
        }),
        other => Some(EventEffect::Custom {
            effect_type: other.to_owned(),
            payload: dataval_to_json(dv),
        }),
    }
}

/// Converts a [`DataVal`] tree into a [`serde_json::Value`].
#[must_use]
pub fn dataval_to_json(dv: &DataVal) -> Value {
    match dv {
        DataVal::Null => Value::Null,
        DataVal::Bool(b) => Value::Bool(*b),
        DataVal::Int(i) => Value::Number((*i).into()),
        DataVal::Float(f) => serde_json::Number::from_f64(*f).map_or(Value::Null, Value::Number),
        DataVal::Str(s) => Value::String(s.clone()),
        DataVal::List(items) => Value::Array(items.iter().map(dataval_to_json).collect()),
        DataVal::Map(m) => {
            let mut obj = serde_json::Map::new();
            for (k, v) in m.iter() {
                obj.insert(k.clone(), dataval_to_json(v));
            }
            Value::Object(obj)
        }
    }
}

/// Reads an integer authored as a number or a numeric string.
pub(super) fn dv_i64(v: &DataVal) -> Option<i64> {
    json_i64(&dataval_to_json(v))
}

pub(super) fn dv_str(v: &DataVal, key: &str) -> String {
    v.get(key)
        .and_then(DataVal::as_str)
        .unwrap_or("")
        .trim()
        .to_owned()
}

pub(super) fn dv_str_list(v: Option<&DataVal>) -> Vec<String> {
    match v {
        Some(DataVal::Str(s)) if !s.is_empty() => vec![s.clone()],
        Some(DataVal::List(l)) => l
            .iter()
            .filter_map(DataVal::as_str)
            .map(str::to_owned)
            .collect(),
        _ => Vec::new(),
    }
}

/// Converts an ordered [`DataVal`] map into an ordered JSON map.
pub(super) fn json_map(m: &OrdMap<String, DataVal>) -> OrdMap<String, Value> {
    let mut out = OrdMap::new();
    for (k, val) in m.iter() {
        out.insert(k.clone(), dataval_to_json(val));
    }
    out
}

fn parse_frac_range(dv: Option<&DataVal>) -> (f64, f64) {
    if let Some(DataVal::List(list)) = dv {
        let a = list.first().and_then(DataVal::as_f64).unwrap_or(0.15);
        let b = list.get(1).and_then(DataVal::as_f64).unwrap_or(a);
        (a.min(b), a.max(b))
    } else if let Some(f) = dv.and_then(DataVal::as_f64) {
        (f, f)
    } else {
        (0.15, 0.25)
    }
}

pub(super) fn str_field(map: &OrdMap<String, DataVal>, key: &str) -> String {
    map.get(&key.to_owned())
        .and_then(DataVal::as_str)
        .unwrap_or("")
        .to_owned()
}

pub(super) fn str_field_or(map: &OrdMap<String, DataVal>, key: &str, default: &str) -> String {
    map.get(&key.to_owned())
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(default)
        .to_owned()
}

fn opt_str_field(map: &OrdMap<String, DataVal>, key: &str) -> Option<String> {
    map.get(&key.to_owned())
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}
