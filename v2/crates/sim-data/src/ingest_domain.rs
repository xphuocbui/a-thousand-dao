//! Ingestion helpers for items sets, character configs, crafting, tribulations, creatures, and glossary.

use serde_json::Value;
use sim_core::OrdMap;

use crate::data_val::DataVal;
use crate::def_id::Interner;
use crate::defs::{
    CharacterAttributesDef, CharacterEdgesDef, CharacterElementsDef, CharacterStatLabelsDef,
    CraftingDiagramsDef, CraftingFormationsDef, CraftingRefiningDef, CraftingTalismansDef,
    CreaturesConfigDef, CultivationRealmsMetaDef, DiagramDef, FormationDef, GlossaryMetaDef,
    GlossaryTermDef, ItemSetBonusDef, ItemSetDef, ItemSetsDef, StatLabelDef, TalismanDef,
    TribulationBossDef, TribulationRulesDef,
};
use crate::ingest_combat::{json_arr_to_dataval_vec, json_obj_to_dataval_map, parse_f64_map};
use crate::ingest_dao::parse_scoped_mods;
use crate::ingest_util::{opt_bool, opt_dataval_map, parse_str_map, parse_str_vec_map};
use crate::registry::GameData;
use crate::registry_ingest::{opt_f64, opt_str, opt_str_vec, opt_u32};

/// Parses `items_sets.json` (`173` sets).
#[must_use]
pub fn parse_items_sets(value: &Value) -> ItemSetsDef {
    let set_bonus_min_pieces = value
        .get("constants")
        .map_or(2, |c| opt_u32(c, "set_bonus_min_pieces"));
    let mut sets = Interner::new();
    let mut stories = OrdMap::new();
    if let Some(arr) = value.get("sets").and_then(Value::as_array) {
        sets = Interner::with_capacity(arr.len());
        for s in arr {
            let id = opt_str(s, "id");
            if id.is_empty() {
                continue;
            }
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
            sets.intern(
                id.clone(),
                ItemSetDef {
                    id,
                    name: opt_str(s, "name"),
                    pieces: opt_str_vec(s, "pieces"),
                    bonuses,
                },
            );
        }
    }
    ItemSetsDef {
        set_bonus_min_pieces,
        sets,
        stories,
    }
}

/// Parses `character_attributes.json`.
#[must_use]
pub fn parse_character_attributes(value: &Value) -> CharacterAttributesDef {
    CharacterAttributesDef {
        sections: json_obj_to_dataval_map(value),
        bonus_curves: parse_f64_map(value.get("bonus_curves")),
        bonus_ceilings: parse_f64_map(value.get("bonus_ceilings")),
    }
}

/// Parses `character_elements.json`.
#[must_use]
pub fn parse_character_elements(value: &Value) -> CharacterElementsDef {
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
            .map(json_obj_to_dataval_map)
            .unwrap_or_default(),
        tiers,
        element_effects: parse_f64_map(value.get("element_effects")),
        variants: json_arr_to_dataval_vec(value.get("variants")),
        variant_effects,
    }
}

/// Parses `character_stat_labels.json`.
#[must_use]
pub fn parse_character_stat_labels(value: &Value) -> CharacterStatLabelsDef {
    let mut labels = OrdMap::new();
    if let Some(obj) = value.get("labels").and_then(Value::as_object) {
        for (k, v) in obj {
            labels.insert(
                k.clone(),
                StatLabelDef {
                    key: k.clone(),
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
    let mut extras = OrdMap::new();
    if let Some(obj) = value.as_object() {
        for (k, v) in obj {
            if k != "labels"
                && k != "precision_by_unit"
                && k != "precision_overrides"
                && !k.starts_with('_')
            {
                extras.insert(k.clone(), DataVal::from_json(v));
            }
        }
    }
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
        sections: json_obj_to_dataval_map(value),
    }
}

/// Captures non-`realms` tuning tables from `cultivation_realms.json`.
#[must_use]
pub fn parse_cultivation_realms_meta(value: &Value) -> CultivationRealmsMetaDef {
    let mut sections = OrdMap::new();
    if let Some(obj) = value.as_object() {
        for (k, v) in obj {
            if k != "realms" && !k.starts_with('_') {
                sections.insert(k.clone(), DataVal::from_json(v));
            }
        }
    }
    CultivationRealmsMetaDef { sections }
}

/// Parses `crafting_diagrams.json` (`50` diagrams).
#[must_use]
pub fn parse_crafting_diagrams(value: &Value) -> CraftingDiagramsDef {
    let mut diagrams = Interner::new();
    if let Some(arr) = value.get("diagrams").and_then(Value::as_array) {
        diagrams = Interner::with_capacity(arr.len());
        for d in arr {
            let id = opt_str(d, "id");
            if id.is_empty() {
                continue;
            }
            diagrams.intern(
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
            );
        }
    }
    CraftingDiagramsDef {
        config: omit_key_map(value, "diagrams"),
        diagrams,
    }
}

/// Parses `crafting_formations.json` (`12` formations).
#[must_use]
pub fn parse_crafting_formations(value: &Value) -> CraftingFormationsDef {
    let mut formations = Interner::new();
    if let Some(arr) = value.get("formations").and_then(Value::as_array) {
        formations = Interner::with_capacity(arr.len());
        for f in arr {
            let id = opt_str(f, "id");
            if id.is_empty() {
                continue;
            }
            formations.intern(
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
            );
        }
    }
    CraftingFormationsDef {
        config: omit_key_map(value, "formations"),
        formations,
    }
}

/// Parses `crafting_refining.json`.
#[must_use]
pub fn parse_crafting_refining(value: &Value) -> CraftingRefiningDef {
    CraftingRefiningDef {
        config: json_obj_to_dataval_map(value),
    }
}

/// Parses `crafting_talismans.json` (`12` talismans + `phu_bao` rules).
#[must_use]
pub fn parse_crafting_talismans(value: &Value) -> CraftingTalismansDef {
    let mut talismans = Interner::new();
    if let Some(arr) = value.get("talismans").and_then(Value::as_array) {
        talismans = Interner::with_capacity(arr.len());
        for t in arr {
            let id = opt_str(t, "id");
            if id.is_empty() {
                continue;
            }
            talismans.intern(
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
            );
        }
    }
    CraftingTalismansDef {
        config: omit_key_map(value, "talismans"),
        talismans,
    }
}

/// Parses `tribulation_rules.json`.
#[must_use]
pub fn parse_tribulation_rules(value: &Value) -> TribulationRulesDef {
    TribulationRulesDef {
        config: json_obj_to_dataval_map(value),
    }
}

/// Parses `tribulation_bosses.json` (`23` bosses).
pub fn ingest_tribulation_bosses(data: &mut GameData, value: &Value) {
    if let Some(arr) = value.get("bosses").and_then(Value::as_array) {
        data.tribulation_bosses = Interner::with_capacity(arr.len());
        for b in arr {
            let id = opt_str(b, "id");
            if id.is_empty() {
                continue;
            }
            data.tribulation_bosses.intern(
                id.clone(),
                TribulationBossDef {
                    id,
                    name: opt_str(b, "name"),
                    main_kind: opt_str(b, "main_kind"),
                    weight: opt_f64(b, "weight"),
                    boss_pool_mult: opt_f64(b, "boss_pool_mult"),
                    fields: json_obj_to_dataval_map(b),
                },
            );
        }
    }
}

/// Parses `creatures_linh_thu.json` or `creatures_linh_trung.json`.
#[must_use]
pub fn parse_creatures_config(value: &Value) -> CreaturesConfigDef {
    CreaturesConfigDef {
        config: json_obj_to_dataval_map(value),
    }
}

/// Parses `glossary.json` (`84` terms + top-level tiers, collision rules, exemptions).
pub fn ingest_glossary(data: &mut GameData, value: &Value) {
    data.glossary_meta = GlossaryMetaDef {
        tiers: opt_dataval_map(value, "tiers"),
        collision_rules: parse_str_map(value.get("collision_rules")),
        exemptions: parse_str_vec_map(value.get("exemptions")),
    };
    if let Some(arr) = value.get("terms").and_then(Value::as_array) {
        data.glossary = Interner::with_capacity(arr.len());
        for t in arr {
            let id = opt_str(t, "id");
            if id.is_empty() {
                continue;
            }
            data.glossary.intern(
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
            );
        }
    }
}

fn omit_key_map(value: &Value, omit: &str) -> OrdMap<String, DataVal> {
    let mut out = OrdMap::new();
    if let Some(obj) = value.as_object() {
        for (k, v) in obj {
            if k != omit && !k.starts_with('_') {
                out.insert(k.clone(), DataVal::from_json(v));
            }
        }
    }
    out
}
