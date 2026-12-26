//! Breakthrough-herb and item-potency condition helpers extracted from
//! `events::conditions_custom` so every file stays well below 780 LOC.

use serde_json::Value;
use sim_data::{DataVal, PersonRecord};
use sim_state::WorldDb;

use crate::story_facts::StoryFacts;

/// Herb still missing from the recipe of the next realm's breakthrough pill (matching v1
/// `EventConditions.needs_breakthrough_herb` at `event_conditions.gd:470-515`).
///
/// - For strict main herbs (`ing.extra.contains_key("herb")`), checks `template_id == herb`,
///   `age >= min_age`, and summed `qty >= ing.qty`.
/// - For elemental value entries (non-herb entries), sums `herb_value_gd(template, age) * qty`
///   across owned herbs matching `ing.element` against `ing.value`, returning the basic herb
///   for that element instead of an empty string.
#[must_use]
pub fn missing_breakthrough_herb(
    facts: &StoryFacts,
    db: &WorldDb,
    person: &PersonRecord,
) -> Option<String> {
    let next = usize::try_from(person.realm_index + 1).ok()?;
    let tag = facts
        .rules
        .realms
        .iter()
        .nth(next)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|r| r.get("item_tag"))
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())?;
    let recipe = facts
        .rules
        .items_recipes
        .recipes
        .iter()
        .map(|(_, _, r)| r)
        .find(|r| r.effect.get("tag").and_then(DataVal::as_str) == Some(tag) || r.id == tag)?;
    let owned: Vec<(&str, f64, f64)> = db
        .items_by_owner(&person.id)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| it.kind.as_deref() == Some("herb") && !it.lost.unwrap_or(false))
        .filter_map(|it| {
            let key = it
                .template_id
                .as_deref()
                .or_else(|| it.template.as_ref().and_then(Value::as_str))?;
            let qty = it.qty.unwrap_or(1.0);
            (qty > 0.0).then_some((key, it.age.unwrap_or(0.0), qty))
        })
        .collect();
    recipe.ingredients.iter().find_map(|ing| {
        if !ing.extra.contains_key("herb") {
            let el = ing.element.as_str();
            if el.is_empty() {
                return None;
            }
            let held_val: f64 = owned
                .iter()
                .filter(|(h, _, _)| {
                    facts
                        .rules
                        .items_herbs
                        .herbs
                        .get_by_key(h)
                        .is_some_and(|d| d.element == el || d.elements.iter().any(|e| e == el))
                })
                .map(|(h, age, qty)| {
                    sim_rules::crafting::herbs::herb_value_gd(&facts.rules, h, *age).unwrap_or(0.0)
                        * *qty
                })
                .sum();
            if held_val + 1e-9 < ing.value {
                let basic = (!ing.usual.is_empty())
                    .then(|| ing.usual.clone())
                    .or_else(|| basic_herb_for_element(facts, el));
                return basic.filter(|s| !s.is_empty());
            }
            return None;
        }
        let want_herb = ing
            .extra
            .get("herb")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())?;
        let min_age = ing
            .extra
            .get("min_age")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        let need_qty = ing
            .extra
            .get("qty")
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0)
            .max(1.0);
        let held_qty: f64 = owned
            .iter()
            .filter(|(h, age, _)| *h == want_herb && *age + 1e-9 >= min_age)
            .map(|(_, _, q)| *q)
            .sum();
        (held_qty + 1e-6 < need_qty).then(|| want_herb.to_owned())
    })
}

fn basic_herb_for_element(facts: &StoryFacts, element: &str) -> Option<String> {
    let mut best: Option<(u32, f64, String)> = None;
    for (_, key, def) in facts.rules.items_herbs.herbs.iter() {
        let matches = def.element == element || def.elements.iter().any(|e| e == element);
        if !matches || key.is_empty() {
            continue;
        }
        let score = (def.rarity, def.base_value);
        if best.as_ref().is_none_or(|(r, bv, _)| score < (*r, *bv)) {
            best = Some((def.rarity, def.base_value, key.to_owned()));
        }
    }
    best.map(|(_, _, k)| k)
}

/// Evaluates `way_state` (`"glimpsed"` / `"keystoned"` / `"mastered"`) matching `dao_way.gd:1340`.
pub(super) fn way_state_of(
    p: &PersonRecord,
    env: &crate::events::conditions::ConditionEnv<'_>,
    way_id: &str,
) -> &'static str {
    let open_nodes: Vec<i64> = p
        .way_nodes_open
        .as_ref()
        .and_then(|m| m.get(way_id))
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter_map(crate::story_facts::json_i64)
                .collect()
        })
        .unwrap_or_default();
    let Some(wdef) = env
        .data
        .as_ref()
        .and_then(|d| d.facts.rules.dao_ways.get_by_key(way_id))
    else {
        return if open_nodes.len() >= 10 {
            "mastered"
        } else if open_nodes.len() >= 5 {
            "keystoned"
        } else {
            "glimpsed"
        };
    };
    if wdef.nodes.is_empty() {
        return "glimpsed";
    }
    let start_id = i64::from(wdef.start_id);
    let is_open = |nid: i64| nid == start_id || open_nodes.contains(&nid);
    let mut has_capstone = false;
    let mut all_open = true;
    for nd in &wdef.nodes {
        let nid = i64::from(nd.local_id);
        if is_open(nid) {
            if nd.kind_name == "capstone" || nd.kind == "K" {
                has_capstone = true;
            }
        } else {
            all_open = false;
        }
    }
    if all_open {
        "mastered"
    } else if has_capstone {
        "keystoned"
    } else {
        "glimpsed"
    }
}

/// Checks `player_has_way` condition across `"glimpsed"|"opened"|"keystoned"|"deep"|"mastered"`.
pub(super) fn eval_player_has_way(
    payload: &Value,
    p: &PersonRecord,
    env: &crate::events::conditions::ConditionEnv<'_>,
) -> bool {
    let mut way_id = payload
        .get("way_id")
        .or_else(|| payload.get("way"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let want_bool = match payload.get("value") {
        Some(Value::String(s)) if !s.is_empty() => {
            if way_id.is_empty() {
                way_id = s.as_str();
            }
            true
        }
        Some(Value::Bool(b)) => *b,
        _ => payload
            .get("value")
            .and_then(Value::as_bool)
            .unwrap_or(true),
    };
    let category = payload
        .get("category")
        .and_then(Value::as_str)
        .unwrap_or("");
    let state = payload.get("state").and_then(Value::as_str).unwrap_or("");
    let min_count = payload
        .get("min_count")
        .and_then(crate::story_facts::json_i64)
        .unwrap_or(1)
        .max(1);
    let ways = crate::story_facts::ways_of(p);
    let count = ways
        .iter()
        .filter(|w| {
            let id_ok = way_id.is_empty() || w.as_str() == way_id;
            let cat_ok = category.is_empty()
                || env.data.as_ref().is_some_and(|d| {
                    d.facts
                        .ways
                        .get(w.as_str())
                        .is_some_and(|f| f.category == category)
                });
            let st_ok = if state.is_empty() {
                true
            } else {
                let st = way_state_of(p, env, w.as_str());
                let open_cnt = p
                    .way_nodes_open
                    .as_ref()
                    .and_then(|m| m.get(w.as_str()))
                    .and_then(Value::as_array)
                    .map_or(0, Vec::len);
                match state {
                    "glimpsed" => st == "glimpsed",
                    "opened" => open_cnt > 0 || st != "glimpsed",
                    "keystoned" => st == "keystoned",
                    "deep" => matches!(st, "keystoned" | "mastered") || open_cnt >= 5,
                    "mastered" => st == "mastered",
                    other => st == other,
                }
            };
            id_ok && cat_ok && st_ok
        })
        .count() as i64;
    let pending_glimpse = state == "glimpsed"
        && count < min_count
        && p.extras.get("pending_dao_glimpse").is_some_and(|g| {
            way_id.is_empty()
                || g.get("way_id").and_then(Value::as_str) == Some(way_id)
                || g.get("preferred_ways")
                    .and_then(Value::as_array)
                    .is_some_and(|a| a.iter().any(|v| v.as_str() == Some(way_id)))
        });
    (count >= min_count || pending_glimpse) == want_bool
}
