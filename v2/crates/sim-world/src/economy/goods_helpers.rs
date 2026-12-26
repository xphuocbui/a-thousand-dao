//! Helper loaders and market-class normalization extracted from `goods.rs` (`<= 780` LOC).

use serde_json::Value;
use sim_core::OrdMap;
use sim_data::{DataVal, MarketRecord};

use super::goods::{class_unit_value, goods_catalogue, is_crafted_class};
use super::world_economy::kind_of_class;

pub(super) fn load_creature_pool(
    cfg: &OrdMap<String, DataVal>,
    keys: &[&str],
    level_key: &str,
    default_level: i64,
    values: &[f64],
    default_value: f64,
) -> Vec<(String, String, i64, f64)> {
    for k in keys {
        let Some(DataVal::Map(m)) = cfg.get(&(*k).to_owned()) else {
            continue;
        };
        let mut out = Vec::with_capacity(m.len());
        for (sp, dv) in m.iter() {
            let name = dv
                .get("name")
                .and_then(DataVal::as_str)
                .unwrap_or(sp)
                .to_owned();
            let lv = dv
                .get(level_key)
                .and_then(DataVal::as_i64)
                .unwrap_or(default_level)
                .max(1);
            let val = values
                .get((lv as usize).saturating_sub(1))
                .copied()
                .unwrap_or(default_value);
            out.push((sp.clone(), name, lv, val));
        }
        if !out.is_empty() {
            return out;
        }
    }
    Vec::new()
}

pub(super) fn f64_list(dv: Option<&DataVal>) -> Vec<f64> {
    match dv {
        Some(DataVal::List(items)) => items.iter().filter_map(DataVal::as_f64).collect(),
        _ => Vec::new(),
    }
}

/// Removes crafted classes from `markets["classes"]` (their only home is `markets["crafted"]`)
/// and adds any raw class the catalogue sells that the seed left out.
pub(super) fn normalize_market_classes(m: &mut MarketRecord) -> bool {
    let Some(classes) = m.fields.get_mut("classes").and_then(Value::as_object_mut) else {
        return false;
    };
    let shadows: Vec<String> = classes
        .keys()
        .filter(|c| is_crafted_class(c))
        .cloned()
        .collect();
    for c in &shadows {
        classes.remove(c);
    }
    let mut grew = false;
    if let Some(cat) = goods_catalogue() {
        for cid in cat.raw_classes() {
            if !classes.contains_key(&cid) {
                let kind = kind_of_class(&cid);
                classes.insert(
                    cid,
                    serde_json::json!({"kind": kind, "p": 1.0, "s": 0.0, "bs": 0.0, "d_scale": 1.0}),
                );
                grew = true;
            }
        }
    }
    for (cid, cv) in classes.iter_mut() {
        if let (Some(v), Some(obj)) = (class_unit_value(cid), cv.as_object_mut()) {
            obj.insert("v_ref".to_owned(), serde_json::json!(v));
        }
    }
    grew
}
