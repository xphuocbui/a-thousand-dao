//! Full ingestion helpers for `items_named`, `items_artifacts`, `items_cong_phap`,
//! `items_herbs`, `items_materials`, `items_recipes`, `items_treasures`, and `items_rarity`.

use serde_json::Value;
use sim_core::{OrdMap, SimResult};

use crate::def_id::Interner;
use crate::defs_combat::{CombatModDef, CombatWardDef};
use crate::defs_items::{
    CongPhapTemplateDef, HerbDef, ItemsArtifactsDef, ItemsCongPhapDef, ItemsHerbsDef,
    ItemsRarityDef, ItemsRecipesDef, MaterialDef, NamedItemDef, RecipeDef, RecipeIngredientDef,
    TreasureDef,
};
use crate::ingest_util::{
    opt_bool, opt_dataval, opt_dataval_map, opt_dataval_vec, opt_f64_vec, opt_i32_vec, opt_opt_u32,
    parse_f64_map_clean, parse_i32_map, parse_str_vec_map, strip_doc_omit_map,
};
use crate::registry::GameData;
use crate::registry_ingest::{opt_f64, opt_str, opt_str_vec, opt_u32, req_array};

/// Parses `items_named.json` (`754` named relics/items).
pub fn ingest_items_named(data: &mut GameData, value: &Value) -> SimResult<()> {
    let arr = req_array(value, "named", "items_named")?;
    data.named_items = Interner::with_capacity(arr.len());
    for it in arr {
        let id = opt_str(it, "id");
        if id.is_empty() {
            continue;
        }
        let modifiers = it
            .get("modifiers")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .map(|m| CombatModDef {
                        key: opt_str(m, "key"),
                        value: opt_f64(m, "value"),
                        scope: opt_str_vec(m, "scope"),
                    })
                    .collect()
            })
            .unwrap_or_default();
        let wards = it
            .get("wards")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .map(|w| CombatWardDef {
                        id: opt_str(w, "id"),
                        name: opt_str(w, "name"),
                        fields: strip_doc_omit_map(w, &["id", "name", "not_run"]),
                        not_run: opt_str_vec(w, "not_run"),
                    })
                    .collect()
            })
            .unwrap_or_default();
        data.named_items.intern(
            id.clone(),
            NamedItemDef {
                id,
                name: opt_str(it, "name"),
                base: opt_str(it, "base"),
                grade: opt_u32(it, "grade"),
                element: opt_str(it, "element"),
                family: opt_str(it, "family"),
                slot: opt_str(it, "slot"),
                unique: opt_bool(it, "unique"),
                legendary_key: opt_str(it, "legendary_key"),
                holder: opt_str(it, "holder"),
                npc: opt_str(it, "npc"),
                place: opt_dataval(it, "place"),
                status: opt_str(it, "status"),
                lore: opt_str(it, "lore"),
                spawn_hint: opt_dataval(it, "spawn_hint"),
                exception: opt_dataval(it, "exception"),
                modifiers,
                effects: opt_dataval_vec(it, "effects"),
                arts: opt_dataval_vec(it, "arts"),
                wards,
                reserve_arts: opt_dataval_vec(it, "reserve_arts"),
                sources: opt_dataval_vec(it, "sources"),
            },
        );
    }
    Ok(())
}

/// Parses `items_artifacts.json`.
#[must_use]
pub fn parse_items_artifacts(value: &Value) -> ItemsArtifactsDef {
    ItemsArtifactsDef {
        grades: opt_dataval_vec(value, "grades"),
        tiers: opt_dataval_vec(value, "tiers"),
        bases: opt_dataval_vec(value, "bases"),
        affixes: opt_dataval_vec(value, "affixes"),
        element_chance: opt_f64(value, "element_chance"),
        element_match_bonus_pct: opt_f64(value, "element_match_bonus_pct"),
        equip: opt_dataval_map(value, "equip"),
        named: opt_dataval_map(value, "named"),
        affix_tier_scale: opt_f64_vec(value, "affix_tier_scale"),
    }
}

/// Parses `items_cong_phap.json`.
#[must_use]
pub fn parse_items_cong_phap(value: &Value) -> ItemsCongPhapDef {
    let mut templates = Interner::new();
    if let Some(arr) = value.get("templates").and_then(Value::as_array) {
        templates = Interner::with_capacity(arr.len());
        for t in arr {
            let id = opt_str(t, "id");
            if id.is_empty() {
                continue;
            }
            templates.intern(
                id.clone(),
                CongPhapTemplateDef {
                    id,
                    name: opt_str(t, "name"),
                    tier: opt_u32(t, "tier"),
                    tech_kind: opt_str(t, "tech_kind"),
                    names: opt_dataval(t, "names"),
                    layers: opt_dataval(t, "layers"),
                    bonuses: opt_dataval_vec(t, "bonuses"),
                    abilities: opt_dataval_vec(t, "abilities"),
                    seal_clusters: opt_dataval_vec(t, "seal_clusters"),
                    origin: opt_dataval(t, "origin"),
                    passives: opt_dataval_vec(t, "passives"),
                    effects: opt_dataval_vec(t, "effects"),
                    source: opt_str(t, "source"),
                    lore: opt_str(t, "lore"),
                    signature_sect: opt_str(t, "signature_sect"),
                    fallen_sect: opt_str(t, "fallen_sect"),
                    fallen_ruin: opt_opt_u32(t, "fallen_ruin"),
                },
            );
        }
    }
    const OMIT: &[&str] = &[
        "schema_version",
        "tiers",
        "element_prefixes",
        "suffixes",
        "bonus_pool",
        "harmony",
        "templates",
    ];
    ItemsCongPhapDef {
        tiers: opt_dataval_vec(value, "tiers"),
        element_prefixes: parse_str_vec_map(value.get("element_prefixes")),
        suffixes: opt_str_vec(value, "suffixes"),
        bonus_pool: opt_dataval_vec(value, "bonus_pool"),
        harmony: parse_f64_map_clean(value.get("harmony")),
        templates,
        config: strip_doc_omit_map(value, OMIT),
    }
}

/// Parses `items_herbs.json` (`28` herbs w/ growth, potency, fit, equivalent).
#[must_use]
pub fn parse_items_herbs(value: &Value) -> ItemsHerbsDef {
    let mut herbs = Interner::new();
    if let Some(arr) = value.get("herbs").and_then(Value::as_array) {
        herbs = Interner::with_capacity(arr.len());
        for h in arr {
            let id = opt_str(h, "id");
            if id.is_empty() {
                continue;
            }
            herbs.intern(
                id.clone(),
                HerbDef {
                    id,
                    name: opt_str(h, "name"),
                    element: opt_str(h, "element"),
                    elements: opt_str_vec(h, "elements"),
                    mature_years: opt_f64(h, "mature_years"),
                    base_value: opt_f64(h, "base_value"),
                    seed_price: opt_f64(h, "seed_price"),
                    rarity: opt_u32(h, "rarity"),
                    desc: opt_str(h, "desc"),
                    temp_ideal: opt_f64(h, "temp_ideal"),
                    temp_tol: opt_f64(h, "temp_tol"),
                    rain_ideal: opt_f64(h, "rain_ideal"),
                    rain_tol: opt_f64(h, "rain_tol"),
                },
            );
        }
    }
    ItemsHerbsDef {
        potency: opt_dataval_map(value, "potency"),
        fit: opt_dataval_map(value, "fit"),
        equivalent: opt_dataval_map(value, "equivalent"),
        herbs,
    }
}

/// Parses `items_materials.json` (`25` materials).
pub fn ingest_items_materials(data: &mut GameData, value: &Value) {
    if let Some(arr) = value.get("materials").and_then(Value::as_array) {
        data.items_materials = Interner::with_capacity(arr.len());
        for m in arr {
            let id = opt_str(m, "id");
            if id.is_empty() {
                continue;
            }
            data.items_materials.intern(
                id.clone(),
                MaterialDef {
                    id,
                    name: opt_str(m, "name"),
                    element: opt_str(m, "element"),
                    base_value: opt_f64(m, "base_value"),
                    rarity: opt_u32(m, "rarity"),
                    resource_kind: opt_str(m, "resource_kind"),
                    weight: opt_f64(m, "weight"),
                    desc: opt_str(m, "desc"),
                },
            );
        }
    }
}

/// Parses `items_recipes.json` (`35` alchemy recipes w/ ingredients, odds, outputs).
#[must_use]
pub fn parse_items_recipes(value: &Value) -> ItemsRecipesDef {
    let mut recipes = Interner::new();
    if let Some(arr) = value.get("recipes").and_then(Value::as_array) {
        recipes = Interner::with_capacity(arr.len());
        for r in arr {
            let id = opt_str(r, "id");
            if id.is_empty() {
                continue;
            }
            let ingredients = r
                .get("ingredients")
                .and_then(Value::as_array)
                .map(|list| {
                    list.iter()
                        .map(|ing| RecipeIngredientDef {
                            element: opt_str(ing, "element"),
                            value: opt_f64(ing, "value"),
                            usual: opt_str(ing, "usual"),
                            extra: strip_doc_omit_map(ing, &["element", "value", "usual"]),
                        })
                        .collect()
                })
                .unwrap_or_default();
            let combat_belt = r
                .get("combat_belt")
                .filter(|v| v.is_object())
                .map(|v| strip_doc_omit_map(v, &[]));
            recipes.intern(
                id.clone(),
                RecipeDef {
                    id,
                    name: opt_str(r, "name"),
                    ingredients,
                    difficulty: opt_f64(r, "difficulty"),
                    min_level: opt_u32(r, "min_level"),
                    yield_count: opt_u32(r, "yield"),
                    xp: opt_f64(r, "xp"),
                    toxicity: opt_f64(r, "toxicity"),
                    price: opt_f64(r, "price"),
                    effect: opt_dataval_map(r, "effect"),
                    combat_belt,
                    desc: opt_str(r, "desc"),
                },
            );
        }
    }
    ItemsRecipesDef {
        alchemy: opt_dataval_map(value, "alchemy"),
        recipes,
    }
}

/// Parses `items_treasures.json` (`14` treasures).
pub fn ingest_items_treasures(data: &mut GameData, value: &Value) {
    if let Some(arr) = value.get("treasures").and_then(Value::as_array) {
        data.items_treasures = Interner::with_capacity(arr.len());
        for t in arr {
            let id = opt_str(t, "id");
            if id.is_empty() {
                continue;
            }
            let effect: OrdMap<String, crate::data_val::DataVal> = opt_dataval_map(t, "effect");
            data.items_treasures.intern(
                id.clone(),
                TreasureDef {
                    id,
                    name: opt_str(t, "name"),
                    base_value: opt_f64(t, "base_value"),
                    rarity: opt_u32(t, "rarity"),
                    effect,
                    desc: opt_str(t, "desc"),
                },
            );
        }
    }
}

/// Parses `items_rarity.json` (replaces `include_str!` in `sim-world`).
#[must_use]
pub fn parse_items_rarity(value: &Value) -> ItemsRarityDef {
    ItemsRarityDef {
        rarity_max: opt_u32(value, "rarity_max"),
        kind_offset: parse_i32_map(value.get("kind_offset")),
        pill_band_edges: opt_i32_vec(value, "pill_band_edges"),
        lost_decay_years: opt_u32(value, "lost_decay_years"),
        lost_decay_rarity_max: opt_u32(value, "lost_decay_rarity_max"),
    }
}
