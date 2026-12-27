//! Pre-fight belt pill, Situational Insight (`si`), and Dao prep-choice DTO helpers
//! split from `views/fight.rs` (`<= 780` LOC, `IC-W16-M1-03`).

use std::collections::BTreeSet;

use serde_json::Value;
use sim_api::{DiagramArtPoolDto, PrepChoiceDto};
use sim_data::{DataVal, GameData, PersonRecord};
use sim_rules::dao::way::DaoWayCatalog;
use sim_state::WorldDb;

use super::super::dao::way_state_from_person;
use super::super::humanize_stat_or_art_label;
use super::CompileGraphs;

pub(super) fn collect_armed_belt_pills(person: &PersonRecord) -> Vec<String> {
    let multi: Vec<String> = person
        .extras
        .get("combat_belt_pills")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .collect();
    if !multi.is_empty() {
        return multi;
    }
    person
        .extras
        .get("combat_belt_pill")
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(|s| vec![s.to_owned()])
        .unwrap_or_default()
}

fn format_prep_value(val: &Value) -> String {
    match val {
        Value::String(s) => s.clone(),
        Value::Number(n) => n.to_string(),
        Value::Bool(b) => b.to_string(),
        Value::Array(arr) => arr
            .iter()
            .filter_map(|v| {
                v.as_str()
                    .map(str::to_owned)
                    .or_else(|| v.as_i64().map(|n| n.to_string()))
            })
            .collect::<Vec<_>>()
            .join(","),
        _ => String::new(),
    }
}

fn format_prep_dataval(val: &DataVal) -> String {
    if let Some(s) = val.as_str() {
        s.to_owned()
    } else if let Some(n) = val.as_i64() {
        n.to_string()
    } else if let Some(b) = val.as_bool() {
        b.to_string()
    } else if let Some(arr) = val.as_list() {
        arr.iter()
            .filter_map(|v| {
                v.as_str()
                    .map(str::to_owned)
                    .or_else(|| v.as_i64().map(|n| n.to_string()))
            })
            .collect::<Vec<_>>()
            .join(",")
    } else {
        String::new()
    }
}

pub(super) fn build_si_and_prep_choices(
    person: &PersonRecord,
    db: &WorldDb,
    gd: Option<&GameData>,
    graphs: CompileGraphs<'_>,
    art_pool: &[DiagramArtPoolDto],
    si_chosen_tag: Option<&str>,
) -> (Vec<String>, Vec<PrepChoiceDto>) {
    let Some(data) = gd else {
        return (
            si_chosen_tag
                .map(|s| vec![s.to_owned()])
                .unwrap_or_default(),
            Vec::new(),
        );
    };
    let owned_wc = (graphs.way_catalog.is_none()
        && person.way_nodes_open.is_some()
        && !data.dao_ways.is_empty())
    .then(|| DaoWayCatalog::from_game_data_unchecked(data));
    let wc_ref = graphs.way_catalog.or(owned_wc.as_ref());
    let held: Vec<String> = wc_ref
        .map(|wc| {
            let state = way_state_from_person(person, db);
            sim_rules::dao::way::held_effects(wc, &state)
        })
        .unwrap_or_default();
    let has_effect = |e: Option<&str>| e.is_some_and(|name| held.iter().any(|h| h == name));

    let has_si = has_effect(Some("Forget the Self"))
        || has_effect(Some("Master of One Thing, Nothing Else"))
        || si_chosen_tag.is_some();
    let si_available_tags = if has_si {
        let mut tags: BTreeSet<String> = BTreeSet::new();
        for a in art_pool {
            if let Some(def) = data.combat_arts.get_by_key(&a.art_id) {
                for t in &def.tags {
                    let trimmed = t.trim();
                    if !trimmed.is_empty() {
                        tags.insert(trimmed.to_owned());
                    }
                }
            }
        }
        if let Some(chosen) = si_chosen_tag {
            tags.insert(chosen.to_owned());
        }
        tags.into_iter().collect()
    } else {
        Vec::new()
    };

    let presets_obj = person
        .prep_choice_presets
        .as_ref()
        .and_then(Value::as_object);
    let mut prep_choices = Vec::new();
    for d in &data.dao_prep_choices {
        let Some(slot) = d
            .get("id")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty())
        else {
            continue;
        };
        let req = d
            .get("requires_effect")
            .and_then(DataVal::as_str)
            .filter(|s| !s.is_empty());
        let forced = person
            .extras
            .get(&format!("prep_unlocked:{slot}"))
            .and_then(Value::as_bool)
            .unwrap_or(false);
        if !forced && req.is_some() && !has_effect(req) {
            continue;
        }
        let text = |k: &str| d.get(k).and_then(DataVal::as_str).filter(|s| !s.is_empty());
        let num = |k: &str| d.get(k).and_then(DataVal::as_i64);
        let raised = has_effect(text("cap_raise_effect"))
            || d.get("cap_raise_effects")
                .and_then(DataVal::as_list)
                .is_some_and(|l| l.iter().any(|e| has_effect(e.as_str())))
            || (slot == "vuc_rules" && has_effect(Some("Within My Domain, I Decide")));
        let mode = text("mode").unwrap_or("single").to_owned();
        let min = num("min").unwrap_or(0);
        let mut max = num("max").unwrap_or(0);
        let mut max_picks = num("max_picks").unwrap_or(1);
        if raised && let Some(cap) = num("cap_raise_to").or_else(|| num("cap_raise_max")) {
            if mode == "int_range" {
                max = max.max(cap);
            } else {
                max_picks = max_picks.max(cap);
            }
        }
        let options: Vec<String> = d
            .get("options")
            .and_then(DataVal::as_list)
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        let selected_choice = presets_obj
            .and_then(|m| m.get(slot))
            .or_else(|| person.extras.get(&format!("prep_choice_preset:{slot}")))
            .map(format_prep_value)
            .or_else(|| d.get("default").map(format_prep_dataval))
            .unwrap_or_default();
        let label = text("label")
            .or(req)
            .map(str::to_owned)
            .unwrap_or_else(|| humanize_stat_or_art_label(slot));
        prep_choices.push(PrepChoiceDto {
            effect_id: slot.to_owned(),
            label,
            mode,
            min: min.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
            max: max.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
            max_picks: max_picks.max(0).min(i64::from(u32::MAX)) as u32,
            selected_choice,
            options,
        });
    }

    (si_available_tags, prep_choices)
}
