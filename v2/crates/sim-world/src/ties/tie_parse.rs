//! Queue draining and typed [`TieOp`] parsing for `ties::tie_tick`.

use serde_json::{Map, Value, json};
use sim_core::PersonId;
use sim_state::WorldDb;

use super::TieOp;
use crate::ties::ties_ops::TiesConfig;

pub(super) fn drain_queue(db: &mut WorldDb, cfg: &TiesConfig) -> Vec<TieOp> {
    let Some(queue_map) = db.world.w_tie_queue.as_mut() else {
        return Vec::new();
    };
    let mut raw_entries = Vec::new();
    for key in ["items", "queue"] {
        if let Some(Value::Array(arr)) = queue_map.get_mut(&key.to_owned()) {
            raw_entries.append(arr);
        }
    }
    raw_entries
        .iter()
        .filter_map(|v| parse_tie_op(v, cfg))
        .collect()
}

fn parse_tie_op(val: &Value, cfg: &TiesConfig) -> Option<TieOp> {
    let obj = val.as_object()?;
    let raw_kind = obj
        .get("kind")
        .or_else(|| obj.get("op"))
        .and_then(Value::as_str)?;
    let payload = obj.get("payload").and_then(Value::as_object).unwrap_or(obj);
    let parse_pid = |m: &Map<String, Value>, k: &str| -> Option<PersonId> {
        m.get(k)
            .or_else(|| obj.get(k))
            .and_then(Value::as_str)
            .and_then(|s| s.parse().ok())
    };
    let str_or = |k: &str, d: &str| -> String {
        payload
            .get(k)
            .or_else(|| obj.get(k))
            .and_then(Value::as_str)
            .unwrap_or(d)
            .to_owned()
    };
    let delta_opt = || -> Option<i64> {
        payload
            .get("delta")
            .or_else(|| payload.get("s"))
            .or_else(|| obj.get("delta"))
            .or_else(|| obj.get("s"))
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f.round() as i64)))
    };
    let (kind, kind_suffix) = if let Some(pk) = raw_kind.strip_prefix("pin_") {
        ("pinned", Some(pk))
    } else if let Some(sk) = raw_kind.strip_prefix("soft_") {
        ("soft", Some(sk))
    } else {
        (raw_kind, None)
    };
    match kind {
        "death" => Some(TieOp::Death {
            dead: parse_pid(payload, "dead").or_else(|| parse_pid(obj, "a"))?,
            killer: if payload.contains_key("killer") {
                payload
                    .get("killer")
                    .and_then(Value::as_str)
                    .and_then(|s| (!s.is_empty()).then(|| s.parse().ok()).flatten())
            } else {
                parse_pid(obj, "b")
            },
            known: payload
                .get("known")
                .or_else(|| obj.get("known"))
                .and_then(Value::as_bool)
                .unwrap_or(true),
            place: str_or("place", ""),
            cause: str_or("cause", ""),
            event_id: str_or("event", ""),
        }),
        "betrayal" => Some(TieOp::Betrayal {
            betrayed: parse_pid(payload, "betrayed").or_else(|| parse_pid(obj, "a"))?,
            betrayer: parse_pid(payload, "betrayer").or_else(|| parse_pid(obj, "b"))?,
            delta_enmity: delta_opt(),
            cause: payload
                .get("cause")
                .cloned()
                .unwrap_or_else(|| json!({"kind": "betrayal"})),
        }),
        "end" => Some(TieOp::End {
            a: parse_pid(payload, "a").or_else(|| parse_pid(obj, "a"))?,
            b: parse_pid(payload, "b").or_else(|| parse_pid(obj, "b"))?,
            reason: str_or("reason", "parted"),
        }),
        "repay" => Some(TieOp::Repay {
            debtor: parse_pid(payload, "debtor").or_else(|| parse_pid(obj, "a"))?,
            creditor: parse_pid(payload, "creditor").or_else(|| parse_pid(obj, "b"))?,
        }),
        "notability" => Some(TieOp::Notability {
            pid: parse_pid(payload, "pid").or_else(|| parse_pid(obj, "a"))?,
        }),
        "soft" => {
            let raw_sk = kind_suffix
                .map(str::to_owned)
                .unwrap_or_else(|| str_or("sk", "friend"));
            let sk = match raw_sk.as_str() {
                "grudge" => "enmity".to_owned(),
                "acquaintance" | "bond" => "friend".to_owned(),
                _ => raw_sk,
            };
            let delta = delta_opt().unwrap_or(match sk.as_str() {
                "enmity" => cfg.inherit_enmity,
                "rival" => cfg.delta_close_fight_rival,
                _ => cfg.delta_repay_friend,
            });
            let flag = |k: &str| -> bool {
                payload
                    .get(k)
                    .or_else(|| obj.get(k))
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
            };
            Some(TieOp::Soft {
                holder: parse_pid(payload, "holder").or_else(|| parse_pid(obj, "a"))?,
                other: parse_pid(payload, "other").or_else(|| parse_pid(obj, "b"))?,
                sk,
                delta,
                deed: flag("deed"),
                floor: flag("floor"),
                outside_cap: flag("outside_cap"),
                cause: payload.get("cause").cloned().unwrap_or_else(|| json!({})),
            })
        }
        "debt" => Some(TieOp::Debt {
            debtor: parse_pid(payload, "debtor").or_else(|| parse_pid(obj, "a"))?,
            creditor: parse_pid(payload, "creditor").or_else(|| parse_pid(obj, "b"))?,
            delta: delta_opt().unwrap_or(0),
            cause: payload.get("cause").cloned().unwrap_or_else(|| json!({})),
        }),
        "pinned" => {
            let pk = kind_suffix
                .map(str::to_owned)
                .unwrap_or_else(|| str_or("pk", ""));
            if !matches!(
                pk.as_str(),
                "kin" | "su_do" | "ket_nghia" | "dao_lu" | "companion"
            ) {
                return None;
            }
            let opts_obj = payload.get("opts").and_then(Value::as_object);
            let bool_opt = |k: &str| -> bool {
                payload
                    .get(k)
                    .or_else(|| opts_obj.and_then(|o| o.get(k)))
                    .or_else(|| obj.get(k))
                    .and_then(Value::as_bool)
                    .unwrap_or(false)
            };
            Some(TieOp::Pinned {
                a: parse_pid(payload, "a").or_else(|| parse_pid(obj, "a"))?,
                b: parse_pid(payload, "b").or_else(|| parse_pid(obj, "b"))?,
                pk,
                allow_taboo: bool_opt("allow_taboo"),
                authored: bool_opt("authored"),
                allow_vow_break: bool_opt("allow_vow_break") || bool_opt("allow_vow_override"),
            })
        }
        _ => None,
    }
}
