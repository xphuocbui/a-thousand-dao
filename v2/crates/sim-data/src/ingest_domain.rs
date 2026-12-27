//! Ingestion helpers for items sets, character configs, crafting, tribulations, creatures, and glossary.

use serde_json::Value;
use sim_core::{OrdMap, SimResult};

use crate::def_id::Interner;
use crate::defs::{
    CharacterAttributesDef, CharacterEdgesDef, CharacterElementsDef, CharacterStatLabelsDef,
    CraftingDiagramsDef, CraftingFormationsDef, CraftingRefiningDef, CraftingTalismansDef,
    CreaturesConfigDef, CultivationRealmsMetaDef, DiagramDef, FormationDef, GlossaryMetaDef,
    GlossaryTermDef, ItemSetBonusDef, ItemSetDef, ItemSetsDef, StatLabelDef, TalismanDef,
    TribulationBossDef, TribulationRulesDef,
};
use crate::ingest_combat::{
    json_arr_to_dataval_vec, json_obj_to_dataval_map, json_obj_to_dataval_map_ordered,
    parse_f64_map,
};
use crate::ingest_dao::parse_scoped_mods;
use crate::ingest_util::{
    opt_bool, opt_dataval_map, opt_opt_u32, ordered_object_entries, parse_str_map,
    parse_str_vec_map, strip_doc_omit_map, strip_doc_omit_map_ordered,
};
use crate::loader::OrderedKeyTree;
use crate::registry::GameData;
use crate::registry_ingest::{
    opt_f64, opt_nonneg_f64, opt_str, opt_str_vec, opt_u32, req_array, req_non_empty_str,
};

/// Parses `items_sets.json` (`173` sets).
pub fn parse_items_sets(value: &Value) -> SimResult<ItemSetsDef> {
    let set_bonus_min_pieces = value
        .get("constants")
        .and_then(|c| opt_opt_u32(c, "set_bonus_min_pieces"))
        .unwrap_or(2);
    let arr = req_array(value, "sets", "items_sets")?;
    let mut sets = Interner::with_capacity(arr.len());
    let mut stories = OrdMap::new();
    for s in arr {
        let id = req_non_empty_str(s, "id", "items_sets.sets")?;
        let story = opt_str(s, "story");
        if !story.is_empty() {
            stories.insert(id.clone(), story);
        }
        let bonuses = s
            .get("bonuses")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .map(|b| ItemSetBonusDef {
                        pieces: opt_u32(b, "pieces"),
                        mods: parse_scoped_mods(b.get("modifiers").or_else(|| b.get("mods"))),
                        fields: json_obj_to_dataval_map(b),
                    })
                    .collect()
            })
            .unwrap_or_default();
        sets.try_intern_unique(
            id.clone(),
            ItemSetDef {
                id,
                name: opt_str(s, "name"),
                pieces: opt_str_vec(s, "pieces"),
                bonuses,
            },
            "items_sets.sets",
        )?;
    }
    Ok(ItemSetsDef {
        set_bonus_min_pieces,
        sets,
        stories,
    })
}

/// Parses `character_attributes.json`.
#[must_use]
pub fn parse_character_attributes(value: &Value) -> CharacterAttributesDef {
    CharacterAttributesDef {
        sections: strip_doc_omit_map(value, &["schema_version"]),
        bonus_curves: parse_f64_map(value.get("bonus_curves")),
        bonus_ceilings: parse_f64_map(value.get("bonus_ceilings")),
    }
}

/// Parses `character_elements.json`.
#[must_use]
pub fn parse_character_elements(
    value: &Value,
    order: Option<&OrderedKeyTree>,
) -> CharacterElementsDef {
    let mut tiers = OrdMap::new();
    if let Some(obj) = value.get("tiers").and_then(Value::as_object) {
        for (k, v) in obj {
            if let Some(s) = v.as_str() {
                tiers.insert(k.clone(), s.to_owned());
            }
        }
    }
    let mut variant_effects = OrdMap::new();
    if let Some(obj) = value.get("variant_effects").and_then(Value::as_object) {
        for (k, v) in obj {
            variant_effects.insert(k.clone(), json_arr_to_dataval_vec(Some(v)));
        }
    }
    CharacterElementsDef {
        cycle: opt_str_vec(value, "cycle"),
        elements: value
            .get("elements")
            .map(|v| json_obj_to_dataval_map_ordered(v, order.and_then(|o| o.get("elements"))))
            .unwrap_or_default(),
        tiers,
        element_effects: parse_f64_map(value.get("element_effects")),
        variants: json_arr_to_dataval_vec(value.get("variants")),
        variant_effects,
    }
}

/// Parses `character_stat_labels.json`.
#[must_use]
pub fn parse_character_stat_labels(
    value: &Value,
    order: Option<&OrderedKeyTree>,
) -> CharacterStatLabelsDef {
    let mut labels = OrdMap::new();
    if let Some(labels_val) = value.get("labels") {
        let labels_ord = order.and_then(|o| o.get("labels"));
        for (k, v, _) in ordered_object_entries(labels_val, labels_ord) {
            labels.insert(
                k.to_owned(),
                StatLabelDef {
                    key: k.to_owned(),
                    name: opt_str(v, "name"),
                    unit: opt_str(v, "unit"),
                    fight_only: v
                        .get("fight_only")
                        .and_then(Value::as_bool)
                        .unwrap_or(false),
                },
            );
        }
    }
    let extras = strip_doc_omit_map(
        value,
        &[
            "schema_version",
            "labels",
            "precision_by_unit",
            "precision_overrides",
        ],
    );
    CharacterStatLabelsDef {
        labels,
        precision_by_unit: parse_f64_map(value.get("precision_by_unit")),
        precision_overrides: parse_f64_map(value.get("precision_overrides")),
        extras,
    }
}

/// Parses `character_edges.json`.
#[must_use]
pub fn parse_character_edges(value: &Value) -> CharacterEdgesDef {
    CharacterEdgesDef {
        sections: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Captures non-`realms` tuning tables from `cultivation_realms.json`.
#[must_use]
pub fn parse_cultivation_realms_meta(value: &Value) -> CultivationRealmsMetaDef {
    CultivationRealmsMetaDef {
        sections: strip_doc_omit_map(value, &["schema_version", "realms"]),
    }
}

/// Parses `crafting_diagrams.json` (`50` diagrams).
pub fn parse_crafting_diagrams(value: &Value) -> SimResult<CraftingDiagramsDef> {
    let arr = req_array(value, "diagrams", "crafting_diagrams")?;
    let mut diagrams = Interner::with_capacity(arr.len());
    for d in arr {
        let id = req_non_empty_str(d, "id", "crafting_diagrams.diagrams")?;
        diagrams.try_intern_unique(
            id.clone(),
            DiagramDef {
                id,
                name: opt_str(d, "name"),
                name_vi: opt_str(d, "name_vi"),
                grade: opt_u32(d, "grade"),
                realm_min: opt_u32(d, "realm_min"),
                skill_min: opt_u32(d, "skill_min"),
                fields: json_obj_to_dataval_map(d),
            },
            "crafting_diagrams.diagrams",
        )?;
    }
    Ok(CraftingDiagramsDef {
        config: strip_doc_omit_map(value, &["schema_version", "diagrams"]),
        diagrams,
    })
}

/// Parses `crafting_formations.json` (`12` formations).
pub fn parse_crafting_formations(value: &Value) -> SimResult<CraftingFormationsDef> {
    let arr = req_array(value, "formations", "crafting_formations")?;
    let mut formations = Interner::with_capacity(arr.len());
    for f in arr {
        let id = req_non_empty_str(f, "id", "crafting_formations.formations")?;
        formations.try_intern_unique(
            id.clone(),
            FormationDef {
                id,
                name: opt_str(f, "name"),
                stat: opt_str(f, "stat"),
                per_level: opt_f64(f, "per_level"),
                applies: opt_str(f, "applies"),
                max_level: opt_u32(f, "max_level"),
                fields: json_obj_to_dataval_map(f),
            },
            "crafting_formations.formations",
        )?;
    }
    Ok(CraftingFormationsDef {
        config: strip_doc_omit_map(value, &["schema_version", "formations"]),
        formations,
    })
}

/// Parses `crafting_refining.json`.
#[must_use]
pub fn parse_crafting_refining(value: &Value) -> CraftingRefiningDef {
    CraftingRefiningDef {
        config: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `crafting_talismans.json` (`12` talismans + `phu_bao` rules).
pub fn parse_crafting_talismans(value: &Value) -> SimResult<CraftingTalismansDef> {
    let arr = req_array(value, "talismans", "crafting_talismans")?;
    let mut talismans = Interner::with_capacity(arr.len());
    for t in arr {
        let id = req_non_empty_str(t, "id", "crafting_talismans.talismans")?;
        talismans.try_intern_unique(
            id.clone(),
            TalismanDef {
                id,
                name: opt_str(t, "name"),
                name_en: opt_str(t, "name_en"),
                category: opt_str(t, "category"),
                use_kind: opt_str(t, "use"),
                element: opt_str(t, "element"),
                fields: json_obj_to_dataval_map(t),
            },
            "crafting_talismans.talismans",
        )?;
    }
    Ok(CraftingTalismansDef {
        config: strip_doc_omit_map(value, &["schema_version", "talismans"]),
        talismans,
    })
}

/// Parses `tribulation_rules.json`.
#[must_use]
pub fn parse_tribulation_rules(value: &Value) -> TribulationRulesDef {
    TribulationRulesDef {
        config: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `tribulation_bosses.json` (`23` bosses).
pub fn ingest_tribulation_bosses(data: &mut GameData, value: &Value) -> SimResult<()> {
    let arr = req_array(value, "bosses", "tribulation_bosses")?;
    data.tribulation_bosses = Interner::with_capacity(arr.len());
    for b in arr {
        let id = req_non_empty_str(b, "id", "tribulation_bosses.bosses")?;
        let weight = opt_nonneg_f64(
            b,
            "weight",
            1.0,
            &format!("tribulation_bosses.bosses['{id}']"),
        )?;
        data.tribulation_bosses.try_intern_unique(
            id.clone(),
            TribulationBossDef {
                id,
                name: opt_str(b, "name"),
                main_kind: opt_str(b, "main_kind"),
                weight,
                boss_pool_mult: opt_f64(b, "boss_pool_mult"),
                fields: json_obj_to_dataval_map(b),
            },
            "tribulation_bosses.bosses",
        )?;
    }
    Ok(())
}

/// Parses `creatures_linh_thu.json` or `creatures_linh_trung.json`.
#[must_use]
pub fn parse_creatures_config(value: &Value, order: Option<&OrderedKeyTree>) -> CreaturesConfigDef {
    CreaturesConfigDef {
        config: strip_doc_omit_map_ordered(value, order, &["schema_version"]),
    }
}

/// Parses `glossary.json` (`84` terms + top-level tiers, collision rules, exemptions).
pub fn ingest_glossary(data: &mut GameData, value: &Value) -> SimResult<()> {
    data.glossary_meta = GlossaryMetaDef {
        tiers: opt_dataval_map(value, "tiers"),
        collision_rules: parse_str_map(value.get("collision_rules")),
        exemptions: parse_str_vec_map(value.get("exemptions")),
    };
    let arr = req_array(value, "terms", "glossary")?;
    data.glossary = Interner::with_capacity(arr.len());
    for t in arr {
        let id = req_non_empty_str(t, "id", "glossary.terms")?;
        data.glossary.try_intern_unique(
            id.clone(),
            GlossaryTermDef {
                id,
                tier: opt_str(t, "tier"),
                en: opt_str(t, "en"),
                en_prose_case: opt_str(t, "en_prose_case"),
                vi: opt_str(t, "vi"),
                zh_cn: opt_str(t, "zh_cn"),
                zh_tw: opt_str(t, "zh_tw"),
                han_tu: opt_str(t, "han_tu"),
                en_rich_format: opt_str(t, "en_rich_format"),
                context_notes: opt_str(t, "context_notes"),
                forbidden_aliases: opt_str_vec(t, "forbidden_aliases"),
                wiki_enabled: opt_bool(t, "wiki_enabled"),
                wiki_summary_en: opt_str(t, "wiki_summary_en"),
                wiki_summary_vi: opt_str(t, "wiki_summary_vi"),
                wiki_body_en: opt_str(t, "wiki_body_en"),
                wiki_body_vi: opt_str(t, "wiki_body_vi"),
            },
            "glossary.terms",
        )?;
    }
    Ok(())
}
