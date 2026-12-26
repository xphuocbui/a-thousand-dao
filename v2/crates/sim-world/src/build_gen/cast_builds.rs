//! Authored cast build helpers and `RootState` extraction from [`PersonRecord`].

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId};
use sim_data::PersonRecord;
use sim_rules::dao::RootState;
use sim_state::WorldDb;

/// Authored build preset applied to named cast cultivators during bootstrap.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct CastBuildEntry {
    pub cast_key: String,
    pub canonical_dao: Option<String>,
    pub main_tech: Option<String>,
    pub aux_tech: Vec<String>,
    pub elements: OrdMap<String, f64>,
    pub variants: OrdMap<String, f64>,
    pub open_tree_nodes: Vec<u32>,
    pub capabilities: Vec<u32>,
}

/// Extracts a pure [`RootState`] (`elements`, `variants`, `road`) from a [`PersonRecord`].
#[must_use]
pub fn extract_root_state(person: &PersonRecord) -> RootState {
    let mut root = RootState::default();
    let Some(Value::Object(lc)) = person.linh_can.as_ref() else {
        return root;
    };
    copy_f64_map(lc.get("elements"), &mut root.elements);
    copy_f64_map(lc.get("variants"), &mut root.variants);
    copy_f64_map(lc.get("road"), &mut root.road);
    root
}

/// Applies an authored [`CastBuildEntry`] onto `person_id` in `db`.
pub fn apply_cast_build_to_person(
    db: &mut WorldDb,
    person_id: PersonId,
    entry: &CastBuildEntry,
) -> bool {
    let Some(person) = db.people.get_mut(person_id) else {
        return false;
    };
    person.cast_key = Some(entry.cast_key.clone());
    if entry.canonical_dao.is_some() {
        person.canonical_dao.clone_from(&entry.canonical_dao);
    }
    if entry.main_tech.is_some() {
        person.main_tech.clone_from(&entry.main_tech);
    }
    if !entry.aux_tech.is_empty() {
        person.aux_tech.clone_from(&entry.aux_tech);
    }
    let mut lc = match person.linh_can.take() {
        Some(Value::Object(m)) => m,
        _ => serde_json::Map::new(),
    };
    if !entry.elements.is_empty() {
        let mut els = serde_json::Map::new();
        for (k, &v) in entry.elements.iter() {
            els.insert(k.clone(), Value::from(v));
        }
        lc.insert("elements".to_owned(), Value::Object(els));
    } else if !lc.contains_key("elements") {
        lc.insert("elements".to_owned(), json!({}));
    }
    if !entry.variants.is_empty() {
        let mut vars = serde_json::Map::new();
        for (k, &v) in entry.variants.iter() {
            vars.insert(k.clone(), Value::from(v));
        }
        lc.insert("variants".to_owned(), Value::Object(vars));
    } else if !lc.contains_key("variants") {
        lc.insert("variants".to_owned(), json!({}));
    }
    if !lc.contains_key("road") {
        lc.insert("road".to_owned(), json!({}));
    }
    person.linh_can = Some(Value::Object(lc));
    person.tree_nodes.clone_from(&entry.open_tree_nodes);
    if !entry.capabilities.is_empty() {
        person.capabilities = Some(Value::Array(
            entry.capabilities.iter().map(|&c| json!(c)).collect(),
        ));
    }
    person.build_source = Some("cast_build".to_owned());
    db.mark_hook_dirty(person_id);
    true
}

fn copy_f64_map(src: Option<&Value>, dst: &mut OrdMap<String, f64>) {
    let Some(Value::Object(map)) = src else {
        return;
    };
    for (k, v) in map {
        if let Some(n) = v.as_f64() {
            dst.insert(k.clone(), n);
        }
    }
}
