//! Active-war list, truce, relation, and warscore helpers for `sects::wars`.

use serde_json::{Map, Value};
use sim_core::SectId;
use sim_state::WorldDb;

use super::WarRecord;

/// Default truce duration in seasons matching `assets/data/sects_members.json:truce_seasons`.
pub const DEFAULT_TRUCE_SEASONS: i64 = 15;

pub(super) fn year_hint(war: &WarRecord) -> i32 {
    war.started_year
}

pub(super) fn set_relation_pair(db: &mut WorldDb, a: SectId, b: SectId, rel: &str) {
    let bs = b.to_string();
    let as_ = a.to_string();
    let update_side = |s: &mut sim_data::SectRecord, other: &str| {
        let mut m = match s.relation.take() {
            Some(Value::Object(m)) => m,
            _ => Map::new(),
        };
        m.insert(other.to_owned(), Value::String(rel.to_owned()));
        s.relation = Some(Value::Object(m));
        if rel == "truce" {
            let mut tr = match s.truce.take() {
                Some(Value::Object(tm)) => tm,
                _ => Map::new(),
            };
            tr.insert(other.to_owned(), Value::from(DEFAULT_TRUCE_SEASONS));
            s.truce = Some(Value::Object(tr));
        } else if let Some(Value::Object(tm)) = s.truce.as_mut() {
            tm.remove(other);
        }
    };
    if let Some(sa) = db.sects.get_mut(a) {
        update_side(sa, &bs);
    }
    if let Some(sb) = db.sects.get_mut(b) {
        update_side(sb, &as_);
    }
}

pub(super) fn push_sect_war(s: &mut sim_data::SectRecord, opp: &str) {
    let mut arr = match s.wars.take() {
        Some(Value::Array(a)) => a,
        _ => Vec::new(),
    };
    if !arr.iter().any(|v| v.as_str() == Some(opp)) {
        arr.push(Value::String(opp.to_owned()));
    }
    s.wars = Some(Value::Array(arr));
}

pub(crate) fn remove_sect_war(s: &mut sim_data::SectRecord, opp: &str) {
    if let Some(Value::Array(arr)) = s.wars.as_mut() {
        arr.retain(|v| v.as_str() != Some(opp));
    }
}

pub(super) fn has_active_war(db: &WorldDb, a: SectId, b: SectId) -> bool {
    let (as_, bs) = (a.to_string(), b.to_string());
    db.world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|v| {
                let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
                (wa == as_ && wd == bs) || (wa == bs && wd == as_)
            })
        })
}

/// Returns `true` iff `sid` is currently at war with ANY sect (`sect_politics.gd:7093`, `RC3B-P1-07`).
pub(super) fn is_sect_at_war(db: &WorldDb, sid: SectId) -> bool {
    let sid_s = sid.to_string();
    let in_world_wars = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|v| {
                let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
                let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
                wa == sid_s || wd == sid_s
            })
        });
    if in_world_wars {
        return true;
    }
    db.sects
        .get(sid)
        .and_then(|s| s.wars.as_ref())
        .is_some_and(|w| match w {
            Value::Array(arr) => !arr.is_empty(),
            Value::Object(map) => !map.is_empty(),
            _ => false,
        })
}

pub(crate) fn remove_active_war(db: &mut WorldDb, a: SectId, b: SectId) {
    let (as_, bs) = (a.to_string(), b.to_string());
    if let Some(sa) = db.sects.get_mut(a) {
        remove_sect_war(sa, &bs);
    }
    if let Some(sb) = db.sects.get_mut(b) {
        remove_sect_war(sb, &as_);
    }
    let Some(wm) = db.world.w_wars.as_mut() else {
        return;
    };
    if let Some(Value::Array(arr)) = wm.get_mut("wars") {
        arr.retain(|v| {
            let wa = v.get("a").and_then(Value::as_str).unwrap_or("");
            let wd = v.get("d").and_then(Value::as_str).unwrap_or("");
            !((wa == as_ && wd == bs) || (wa == bs && wd == as_))
        });
    }
}

pub(super) fn shift_warscore(db: &mut WorldDb, actor: SectId, target: SectId, delta: i64) -> bool {
    let (as_, ts) = (actor.to_string(), target.to_string());
    let Some(wm) = db.world.w_wars.as_mut() else {
        return false;
    };
    let Some(Value::Array(arr)) = wm.get_mut("wars") else {
        return false;
    };
    for v in arr.iter_mut() {
        let Some(obj) = v.as_object_mut() else {
            continue;
        };
        let wa = obj.get("a").and_then(Value::as_str).unwrap_or("");
        let wd = obj.get("d").and_then(Value::as_str).unwrap_or("");
        if wa == as_ && wd == ts {
            let cur = obj
                .get("warscore")
                .or_else(|| obj.get("ws"))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let thresh = obj
                .get("goal_threshold")
                .or_else(|| obj.get("threshold"))
                .and_then(Value::as_i64)
                .unwrap_or(100)
                .max(1);
            obj.insert(
                "warscore".to_owned(),
                Value::from((cur + delta).clamp(-thresh, thresh)),
            );
            return true;
        }
        if wa == ts && wd == as_ {
            let cur = obj
                .get("warscore")
                .or_else(|| obj.get("ws"))
                .and_then(Value::as_i64)
                .unwrap_or(0);
            let thresh = obj
                .get("goal_threshold")
                .or_else(|| obj.get("threshold"))
                .and_then(Value::as_i64)
                .unwrap_or(100)
                .max(1);
            obj.insert(
                "warscore".to_owned(),
                Value::from((cur - delta).clamp(-thresh, thresh)),
            );
            return true;
        }
    }
    false
}
