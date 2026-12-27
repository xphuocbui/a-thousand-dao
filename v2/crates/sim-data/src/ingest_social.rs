//! Full ingestion helpers for quests, NPC interactions, dialogue lines,
//! agency, emergent arcs, relationships, and dynamic ages.

use serde_json::Value;
use sim_core::{OrdMap, SimResult};

use crate::def_id::Interner;
use crate::defs_social::{
    ArcFamilyDef, ArcVariantDef, BondLineDef, DynamicAgesDef, InteractionVerbDef, NpcAgencyDef,
    NpcDialogueLinesDef, NpcEmergentArcsDef, NpcInteractionsDef, NpcRelationshipsDef,
    QuestOutcomeDef, QuestRulesDef, QuestStageDef, QuestTemplateDef, RegionalRumourDef,
    WorldFlagLineDef,
};
use crate::ingest_util::{
    opt_bool, opt_dataval, opt_dataval_map, opt_dataval_vec, opt_nonneg_f32, opt_opt_bool,
    opt_opt_dataval, opt_opt_f64, opt_opt_i32, opt_opt_u32, opt_u32_vec, parse_f64_map_clean,
    parse_str_map, parse_text_and_lines, strip_doc_omit_map,
};
use crate::registry::GameData;
use crate::registry_ingest::{
    opt_f64, opt_nonneg_f64, opt_str, opt_str_vec, opt_u32, req_array, req_non_empty_str,
    req_object, req_strict_u32,
};

/// Parses `quest_templates.json` (`225` templates).
pub fn ingest_quest_templates(data: &mut GameData, value: &Value) -> SimResult<()> {
    let arr = req_array(value, "templates", "quest_templates")?;
    data.quest_templates = Interner::with_capacity(arr.len());
    const STAGE_OMIT: &[&str] = &[
        "kind",
        "title",
        "text",
        "window",
        "seasons",
        "place_slot",
        "target_slot",
        "item_class",
        "quality_min",
        "target_level",
        "deliver_share",
    ];
    for t in arr {
        let id = req_non_empty_str(t, "id", "quest_templates.templates")?;
        let stages = t
            .get("stages")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .map(|st| {
                        let (text, text_lines) = parse_text_and_lines(st, "text");
                        QuestStageDef {
                            kind: opt_str(st, "kind"),
                            title: opt_str(st, "title"),
                            text,
                            text_lines,
                            window: opt_opt_i32(st, "window"),
                            seasons: opt_opt_i32(st, "seasons"),
                            place_slot: opt_str(st, "place_slot"),
                            target_slot: opt_str(st, "target_slot"),
                            item_class: opt_str(st, "item_class"),
                            quality_min: opt_opt_u32(st, "quality_min"),
                            target_level: opt_opt_u32(st, "target_level"),
                            deliver_share: opt_opt_f64(st, "deliver_share"),
                            extra: strip_doc_omit_map(st, STAGE_OMIT),
                        }
                    })
                    .collect()
            })
            .unwrap_or_default();
        let outcomes = t
            .get("outcomes")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .map(|o| QuestOutcomeDef {
                        on: opt_str(o, "on"),
                        role: opt_str(o, "role"),
                        effect: opt_str(o, "effect"),
                        amount: opt_opt_f64(o, "amount"),
                        amount_share: opt_opt_f64(o, "amount_share"),
                    })
                    .collect()
            })
            .unwrap_or_default();
        let weight = opt_nonneg_f32(
            t,
            "weight",
            1.0,
            &format!("quest_templates.templates['{id}']"),
        )?;
        data.quest_templates.try_intern_unique(
            id.clone(),
            QuestTemplateDef {
                id,
                name: opt_str(t, "name"),
                tier: opt_str(t, "tier"),
                offer_kinds: opt_str_vec(t, "offer_kinds"),
                fact_kinds: opt_str_vec(t, "fact_kinds"),
                place_kinds: opt_str_vec(t, "place_kinds"),
                realm_min: opt_u32(t, "realm_min"),
                realm_max: opt_u32(t, "realm_max"),
                weight,
                requires_sect_war: opt_bool(t, "requires_sect_war"),
                stake_text: opt_str(t, "stake_text"),
                offer_text: opt_str_vec(t, "offer_text"),
                slots: opt_dataval_map(t, "slots"),
                params: opt_dataval_map(t, "params"),
                stages,
                rare_reward: opt_opt_dataval(t, "rare_reward"),
                outcomes,
            },
            "quest_templates.templates",
        )?;
    }
    Ok(())
}

/// Parses `quest_rules.json`.
#[must_use]
pub fn parse_quest_rules(value: &Value) -> QuestRulesDef {
    QuestRulesDef {
        config: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `npc_interactions.json` (`36` verbs).
pub fn parse_npc_interactions(value: &Value) -> SimResult<NpcInteractionsDef> {
    let arr = req_array(value, "verbs", "npc_interactions")?;
    let mut verbs = Interner::with_capacity(arr.len());
    for v in arr {
        let id = req_non_empty_str(v, "id", "npc_interactions.verbs")?;
        verbs.try_intern_unique(
            id.clone(),
            InteractionVerbDef {
                id,
                name: opt_str(v, "name"),
                name_vi: opt_str(v, "name_vi"),
                group: opt_str(v, "group"),
                trait_hook: opt_str(v, "trait_hook"),
                source_trait: opt_str(v, "source_trait"),
                side: opt_str(v, "side"),
                time: opt_f64(v, "time"),
                cooldown: opt_u32(v, "cooldown"),
                always_accept: opt_bool(v, "always_accept"),
                bypass_season_limit: opt_bool(v, "bypass_season_limit"),
                confirm: opt_bool(v, "confirm"),
                param_kind: opt_str(v, "param_kind"),
                b_v: opt_f64(v, "b_v"),
                sub_b_v: opt_f64(v, "sub_b_v"),
                sub_b_v_map: parse_f64_map_clean(v.get("sub_b_v")),
                g_v: opt_f64(v, "g_v"),
                tags: opt_str_vec(v, "tags"),
                flag_mods: opt_dataval_map(v, "flag_mods"),
                requirements: opt_dataval_vec(v, "requirements"),
                show_greyed_on_req_fail: opt_bool(v, "show_greyed_on_req_fail"),
                required_results: opt_str_vec(v, "required_results"),
                accept_effects: opt_dataval_vec(v, "accept_effects"),
                refuse_effects: opt_dataval_vec(v, "refuse_effects"),
            },
            "npc_interactions.verbs",
        )?;
    }
    Ok(NpcInteractionsDef {
        knobs: opt_dataval_map(value, "knobs"),
        allowed_conditions: opt_str_vec(value, "allowed_conditions"),
        allowed_effects: opt_str_vec(value, "allowed_effects"),
        interaction_events: opt_str_vec(value, "interaction_events"),
        clan_ripple: parse_f64_map_clean(value.get("clan_ripple")),
        verbs,
    })
}

/// Parses `npc_dialogue_lines.json` (typed dialogue address, line, flag, and bond lookup tables).
#[must_use]
pub fn parse_npc_dialogue_lines(value: &Value) -> NpcDialogueLinesDef {
    let mut address_table = OrdMap::new();
    if let Some(obj) = value.get("address_table").and_then(Value::as_object) {
        for (k, v) in obj {
            address_table.insert(k.clone(), parse_str_map(Some(v)));
        }
    }
    let person_lines = parse_nested_str_vec_map(value.get("person_lines"));
    let lines = parse_nested_str_vec_map(value.get("lines"));
    let world_flag_lines = value
        .get("world_flag_lines")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|w| WorldFlagLineDef {
                    id: opt_str(w, "id"),
                    verbs: opt_str_vec(w, "verbs"),
                    results: opt_str_vec(w, "results"),
                    requires_flags: opt_str_vec(w, "requires_flags"),
                    forbidden_flags: opt_str_vec(w, "forbidden_flags"),
                    sect_keys: opt_str_vec(w, "sect_keys"),
                    region_ids: opt_u32_vec(w, "region_ids"),
                    tones: opt_str_vec(w, "tones"),
                    exclude_cast_keys: opt_str_vec(w, "exclude_cast_keys"),
                    text: opt_str(w, "text"),
                })
                .collect()
        })
        .unwrap_or_default();
    let bond_lines = value
        .get("bond_lines")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|b| BondLineDef {
                    id: opt_str(b, "id"),
                    target_cast_key: opt_str(b, "target_cast_key"),
                    tie_kinds: opt_str_vec(b, "tie_kinds"),
                    speaker_sect_keys: opt_str_vec(b, "speaker_sect_keys"),
                    verbs: opt_str_vec(b, "verbs"),
                    results: opt_str_vec(b, "results"),
                    text: opt_str(b, "text"),
                })
                .collect()
        })
        .unwrap_or_default();
    let regional_rumours = value
        .get("regional_rumours")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|r| RegionalRumourDef {
                    id: opt_str(r, "id"),
                    region_id: opt_u32(r, "region_id"),
                    sect_key: opt_str(r, "sect_key"),
                    place_cid: opt_opt_u32(r, "place_cid"),
                    story_id: opt_str(r, "story_id"),
                    requires_flags: opt_str_vec(r, "requires_flags"),
                    forbidden_flags: opt_str_vec(r, "forbidden_flags"),
                    text: opt_str(r, "text"),
                })
                .collect()
        })
        .unwrap_or_default();
    NpcDialogueLinesDef {
        tones: opt_str_vec(value, "tones"),
        tone_by_trait: parse_str_map(value.get("tone_by_trait")),
        address_table,
        supported_tokens: opt_str_vec(value, "supported_tokens"),
        person_lines,
        lines,
        world_flag_lines,
        bond_lines,
        regional_rumours,
    }
}

fn parse_nested_str_vec_map(
    value: Option<&Value>,
) -> OrdMap<String, OrdMap<String, OrdMap<String, Vec<String>>>> {
    let mut out = OrdMap::new();
    let Some(level1) = value.and_then(Value::as_object) else {
        return out;
    };
    for (k1, v1) in level1 {
        let mut m2 = OrdMap::new();
        if let Some(level2) = v1.as_object() {
            for (k2, v2) in level2 {
                let mut m3 = OrdMap::new();
                if let Some(level3) = v2.as_object() {
                    for (k3, v3) in level3 {
                        let list = v3
                            .as_array()
                            .map(|a| {
                                a.iter()
                                    .filter_map(Value::as_str)
                                    .map(str::to_owned)
                                    .collect()
                            })
                            .unwrap_or_default();
                        m3.insert(k3.clone(), list);
                    }
                } else if let Some(arr) = v2.as_array() {
                    let list = arr
                        .iter()
                        .filter_map(Value::as_str)
                        .map(str::to_owned)
                        .collect();
                    m3.insert("generic".to_owned(), list);
                }
                m2.insert(k2.clone(), m3);
            }
        }
        out.insert(k1.clone(), m2);
    }
    out
}

/// Parses `npc_agency.json`, validating required container shapes.
pub fn parse_npc_agency(value: &Value) -> SimResult<NpcAgencyDef> {
    let version = req_strict_u32(value, "version", "npc_agency")?;
    let ambitions_arr = req_array(value, "ambitions", "npc_agency")?;
    let milestone_kinds = match value.get("milestone_kinds") {
        None => Vec::new(),
        Some(_) => req_array(value, "milestone_kinds", "npc_agency")?
            .iter()
            .map(crate::data_val::DataVal::from_json)
            .collect(),
    };
    Ok(NpcAgencyDef {
        version,
        config: strip_doc_omit_map(
            value,
            &["schema_version", "version", "milestone_kinds", "ambitions"],
        ),
        milestone_kinds,
        ambitions: ambitions_arr
            .iter()
            .map(crate::data_val::DataVal::from_json)
            .collect(),
    })
}

/// Parses `npc_emergent_arcs.json` (`21` config knobs, `8` families).
pub fn parse_npc_emergent_arcs(value: &Value) -> SimResult<NpcEmergentArcsDef> {
    let version = req_strict_u32(value, "version", "npc_emergent_arcs")?;
    let config_obj = req_object(value, "config", "npc_emergent_arcs")?;
    let mut config = OrdMap::new();
    for (k, v) in config_obj {
        if !k.starts_with('_') {
            config.insert(k.clone(), crate::data_val::DataVal::from_json_strip_docs(v));
        }
    }
    let arr = req_array(value, "families", "npc_emergent_arcs")?;
    let mut families = Interner::with_capacity(arr.len());
    for f in arr {
        let id = req_non_empty_str(f, "id", "npc_emergent_arcs.families")?;
        let variants = f
            .get("variants")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .map(|v| {
                        let (fallback, fallback_spec) = match v.get("fallback") {
                            Some(Value::Bool(b)) => (*b, None),
                            Some(obj @ Value::Object(map)) => (
                                !map.is_empty(),
                                Some(crate::data_val::DataVal::from_json(obj)),
                            ),
                            _ => (false, None),
                        };
                        ArcVariantDef {
                            id: opt_str(v, "id"),
                            title_key: opt_str(v, "title_key"),
                            fallback,
                            fallback_spec,
                            stages: opt_dataval_vec(v, "stages"),
                        }
                    })
                    .collect()
            })
            .unwrap_or_default();
        let raw_lethal = opt_str(f, "default_lethal_cause");
        let default_lethal_cause = if raw_lethal.is_empty() {
            "duel".to_owned()
        } else {
            raw_lethal
        };
        let base_weight = opt_nonneg_f64(
            f,
            "base_weight",
            1.0,
            &format!("npc_emergent_arcs.families['{id}']"),
        )?;
        families.try_intern_unique(
            id.clone(),
            ArcFamilyDef {
                id,
                name_key: opt_str(f, "name_key"),
                desc_key: opt_str(f, "desc_key"),
                base_weight,
                target_share: opt_f64(f, "target_share"),
                roles: opt_dataval(f, "roles"),
                min_realm: opt_u32(f, "min_realm"),
                requires_tie_or_hostility: opt_opt_bool(f, "requires_tie_or_hostility"),
                allows_same_sect: opt_opt_bool(f, "allows_same_sect"),
                is_romance: opt_bool(f, "is_romance"),
                respects_celibate: opt_bool(f, "respects_celibate"),
                prefers_sect_member: opt_bool(f, "prefers_sect_member"),
                default_lethal_cause,
                ripple_targets: opt_dataval(f, "ripple_targets"),
                variants,
            },
            "npc_emergent_arcs.families",
        )?;
    }
    Ok(NpcEmergentArcsDef {
        version,
        config,
        families,
    })
}

/// Parses `npc_relationships.json`.
#[must_use]
pub fn parse_npc_relationships(value: &Value) -> NpcRelationshipsDef {
    NpcRelationshipsDef {
        config: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `dynamic_ages.json`, validating required container shapes.
pub fn parse_dynamic_ages(value: &Value) -> SimResult<DynamicAgesDef> {
    let version = req_strict_u32(value, "version", "dynamic_ages")?;
    let archetypes_arr = req_array(value, "archetypes", "dynamic_ages")?;
    Ok(DynamicAgesDef {
        version,
        initial_era_id: opt_str(value, "initial_era_id"),
        archetypes: archetypes_arr
            .iter()
            .map(crate::data_val::DataVal::from_json)
            .collect(),
        config: strip_doc_omit_map(
            value,
            &["schema_version", "version", "initial_era_id", "archetypes"],
        ),
    })
}
