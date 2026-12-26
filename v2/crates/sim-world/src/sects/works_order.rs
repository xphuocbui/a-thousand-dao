//! Pinning check and order placement onto `prov.buildings` (`IC-W14-M2-02`, `RC3B-P2-12`).
//!
//! Extracted from `sects/works_eval.rs` to stay well under the 780-LOC cap.

use serde_json::{Map, Value, json};
use sim_data::ProvinceRecord;
use sim_state::WorldDb;

use super::WorkCandidate;

/// True iff `cand` matches `pinned_work_key` (`sect_works.gd:782-794`).
#[must_use]
pub fn matches_pinned_work(cand: &WorkCandidate, pinned_key: &str) -> bool {
    let key = pinned_key.trim();
    if key.is_empty() {
        return false;
    }
    if cand.kind == key || cand.track == key {
        return true;
    }
    !cand.province_str.is_empty()
        && (format!("{}:{}", cand.province_str, cand.kind) == key
            || format!("{}|{}", cand.province_str, cand.kind) == key)
}

fn next_building_id(prov: &mut ProvinceRecord) -> String {
    let n = prov
        .next_building
        .as_ref()
        .and_then(Value::as_i64)
        .unwrap_or(1)
        .max(1);
    prov.next_building = Some(Value::from(n + 1));
    format!("b{n}")
}

/// Applies `cand` onto `prov.buildings`: canonical `Value::Object` for `None`/`Object` layouts
/// (`IC-W14-M2-02`, `RC3B-P2-12`), preserving legacy `Array` only when already `Some(Value::Array)`.
pub fn place_work_order(db: &mut WorldDb, cand: &WorkCandidate) {
    let Some(prov) = db.provinces.get_mut(cand.province_id) else {
        return;
    };
    if !matches!(prov.buildings, Some(Value::Array(_))) {
        let map = match prov.buildings.as_mut() {
            Some(Value::Object(m)) => m,
            _ => {
                prov.buildings = Some(Value::Object(Map::new()));
                let Some(Value::Object(m)) = prov.buildings.as_mut() else {
                    return;
                };
                m
            }
        };
        if !cand.building_ref.is_empty()
            && let Some(Value::Object(b)) = map.get_mut(&cand.building_ref)
        {
            b.insert("target".to_owned(), Value::from(cand.level));
            b.insert("state".to_owned(), Value::String("building".to_owned()));
            b.insert("left".to_owned(), Value::from(cand.build_seasons));
            b.insert("unpaid".to_owned(), Value::from(0));
            b.insert("ruined".to_owned(), Value::Bool(false));
            if cand.is_repair {
                b.insert("level".to_owned(), Value::from(0));
            }
            return;
        }
        let mut insert_key = cand.kind.clone();
        if map.contains_key(&insert_key) {
            for n in 2_usize.. {
                let alt = format!("{}#{n}", cand.kind);
                if !map.contains_key(&alt) {
                    insert_key = alt;
                    break;
                }
            }
        }
        map.insert(
            insert_key,
            json!({
                "kind": cand.kind,
                "level": 0,
                "target": cand.level,
                "state": "building",
                "left": cand.build_seasons,
                "unpaid": 0,
                "ruined": false,
                "infra": cand.infra,
                "cap_b": cand.cap_b,
            }),
        );
        return;
    }
    let bid = if cand.building_ref.is_empty() {
        next_building_id(prov)
    } else {
        String::new()
    };
    let Some(Value::Array(arr)) = prov.buildings.as_mut() else {
        return;
    };
    if !cand.building_ref.is_empty() {
        let idx_match = cand
            .building_ref
            .strip_prefix('#')
            .and_then(|s| s.parse::<usize>().ok());
        for (idx, item) in arr.iter_mut().enumerate() {
            let Some(obj) = item.as_object_mut() else {
                continue;
            };
            let id_hit = obj.get("id").and_then(Value::as_str) == Some(cand.building_ref.as_str());
            if id_hit || idx_match == Some(idx) {
                obj.insert("target".to_owned(), Value::from(cand.level));
                obj.insert("state".to_owned(), Value::String("building".to_owned()));
                obj.insert("left".to_owned(), Value::from(cand.build_seasons));
                obj.insert("unpaid".to_owned(), Value::from(0));
                obj.insert("ruined".to_owned(), Value::Bool(false));
                if cand.is_repair {
                    obj.insert("level".to_owned(), Value::from(0));
                }
                return;
            }
        }
    }
    let mut obj = Map::new();
    obj.insert("id".to_owned(), Value::String(bid));
    obj.insert("kind".to_owned(), Value::String(cand.kind.clone()));
    obj.insert("level".to_owned(), Value::from(0));
    obj.insert("target".to_owned(), Value::from(cand.level));
    obj.insert("state".to_owned(), Value::String("building".to_owned()));
    obj.insert("left".to_owned(), Value::from(cand.build_seasons));
    obj.insert("unpaid".to_owned(), Value::from(0));
    obj.insert("ruined".to_owned(), Value::Bool(false));
    if cand.infra > 0.0 {
        obj.insert("infra".to_owned(), Value::from(cand.infra));
    }
    if cand.cap_b > 0.0 {
        obj.insert("cap_b".to_owned(), Value::from(cand.cap_b));
    }
    arr.push(Value::Object(obj));
}
