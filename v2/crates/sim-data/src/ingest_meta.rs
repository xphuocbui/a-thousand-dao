//! Ingestion helpers for sects, travel, session rules, traits metadata,
//! combat rules/rankings/reference fighters, cast ratings, Dao Do capabilities,
//! achievements, codex, economy, l10n, province/abode/work/resource/project configs,
//! full observer_mode, and presentation configs.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

use crate::def_id::Interner;
use crate::defs::{ObserverModeDef, TraitDef};
use crate::defs_meta::{
    AchievementCategoryDef, AchievementDef, CastRatingEntryDef, CastRatingsDef, CodexBookDef,
    CombatRankingsDef, CombatReferenceFightersDef, CombatRulesDef, DaoDoCapabilityDef,
    EconomyConfigDef, L10nConfigDef, MetaAchievementsDef, MetaCodexDef, PresentationConfigsDef,
    SectsMembersDef, SectsTeachingDef, SessionActionsDef, SessionAdvisorDef, TraitsMetaDef,
    TravelRulesDef,
};
use crate::defs_world::{
    CaveAbodeDef, GreatProjectKindDef, GreatProjectsDef, MapResourcesDef, MapWorksDef,
    ProvinceBuildingsDef, StartingGreatProjectDef,
};
use crate::ingest_util::{
    opt_bool, opt_dataval, opt_dataval_map, opt_dataval_map_ordered, opt_dataval_vec, opt_f64_vec,
    opt_opt_nonneg_f32, opt_str_or_vec_non_empty, opt_u32_vec, parse_f64_map_clean, parse_i32_map,
    parse_str_map, parse_str_vec_map, strip_doc_omit_map, strip_doc_omit_map_ordered,
};
use crate::loader::OrderedKeyTree;
use crate::registry::GameData;
use crate::registry_ingest::{
    opt_f64, opt_str, opt_str_vec, opt_u32, req_array, req_non_empty_str, req_object,
    req_strict_u32, req_u32,
};

/// Parses `traits.json` across all list categories WITH full modifiers, exclusions,
/// weights, and metadata tables.
pub fn ingest_traits_full(data: &mut GameData, value: &Value) -> SimResult<()> {
    const CATEGORIES: &[&str] = &[
        "personality",
        "callings",
        "fate",
        "gained",
        "upbringing",
        "talent",
        "path",
        "lifestyle",
        "health",
        "coping",
    ];
    for cat in CATEGORIES {
        let arr = req_array(value, cat, "traits")?;
        for t in arr {
            let id = req_non_empty_str(t, "id", &format!("traits.{cat}"))?;
            let key = format!("{cat}:{id}");
            let opposed = opt_str_or_vec_non_empty(t, "opposed");
            let tags = opt_dataval(t, "tags");
            let fields = strip_doc_omit_map(t, &["id", "name", "name_vi", "weight"]);
            let weight = opt_opt_nonneg_f32(t, "weight", &format!("traits.{cat}['{id}']"))?;
            let def_id = data.traits.try_intern_unique(
                key,
                TraitDef {
                    id: id.clone(),
                    category: (*cat).to_owned(),
                    name: opt_str(t, "name"),
                    name_vi: opt_str(t, "name_vi"),
                    weight,
                    boon: opt_dataval_vec(t, "boon"),
                    cost: opt_dataval_vec(t, "cost"),
                    rows: opt_dataval_vec(t, "rows"),
                    tags,
                    regard: opt_dataval_map(t, "regard"),
                    pulls: opt_dataval_map(t, "pulls"),
                    opens: opt_str_vec(t, "opens"),
                    likes: opt_str_vec(t, "likes"),
                    dislikes: opt_str_vec(t, "dislikes"),
                    opposed,
                    fields,
                },
                "traits",
            )?;
            if !data.traits.alias(id.clone(), def_id) {
                return Err(SimError::Invariant {
                    reason: format!("duplicate bare trait id '{id}' in 'traits'"),
                });
            }
        }
    }
    let opposed_v2 = value
        .get("opposed_v2")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|pair| {
                    pair.as_array()
                        .map(|p| {
                            p.iter()
                                .filter_map(Value::as_str)
                                .map(str::to_owned)
                                .collect()
                        })
                        .unwrap_or_default()
                })
                .collect()
        })
        .unwrap_or_default();
    const OMIT: &[&str] = &[
        "schema_version",
        "personality",
        "callings",
        "fate",
        "gained",
        "upbringing",
        "talent",
        "path",
        "lifestyle",
        "health",
        "coping",
        "calling_weights",
        "retired_fates",
        "opposed_v2",
        "path_root_bonds",
        "policy_hooks",
        "verb_hooks",
    ];
    data.traits_meta = TraitsMetaDef {
        calling_weights: opt_dataval_map(value, "calling_weights"),
        retired_fates: opt_dataval_map(value, "retired_fates"),
        opposed_v2,
        path_root_bonds: opt_dataval_map(value, "path_root_bonds"),
        policy_hooks: opt_dataval_map(value, "policy_hooks"),
        verb_hooks: opt_dataval_vec(value, "verb_hooks"),
        config: strip_doc_omit_map(value, OMIT),
    };
    Ok(())
}

/// Parses `observer_mode.json` completely (IDs + full clock/ratings/caps/interventions/rules).
#[must_use]
pub fn parse_observer_mode_full(value: &Value) -> ObserverModeDef {
    let ids_of = |key: &str| -> Vec<String> {
        value
            .get(key)
            .and_then(Value::as_array)
            .map(|a| {
                a.iter()
                    .filter_map(|item| item.get("id").and_then(Value::as_str).map(str::to_owned))
                    .collect()
            })
            .unwrap_or_default()
    };
    let presets = opt_dataval_map(value, "presets");
    let preset_ids = presets.iter().map(|(k, _)| k.clone()).collect();
    let auto_pause_catalog = opt_dataval_vec(value, "auto_pause_catalog");
    let auto_pause_catalog_count = auto_pause_catalog.len();
    ObserverModeDef {
        era_boundary_ids: ids_of("era_boundaries"),
        god_mode_op_ids: ids_of("god_mode_ops"),
        preset_ids,
        journal_milestone_ids: ids_of("journal_milestones"),
        story_seed_ids: ids_of("story_seeds"),
        auto_pause_catalog_count,
        clock: opt_dataval_map(value, "clock"),
        ratings: opt_dataval_map(value, "ratings"),
        caps: opt_dataval_map(value, "caps"),
        era_boundaries: opt_dataval_vec(value, "era_boundaries"),
        auto_pause_catalog,
        presets,
        story_filters: opt_dataval_map(value, "story_filters"),
        interventions: opt_dataval_map(value, "interventions"),
        god_mode_ops: opt_dataval_vec(value, "god_mode_ops"),
        storyteller_rules: opt_dataval_map(value, "storyteller_rules"),
        story_seeds: opt_dataval_vec(value, "story_seeds"),
        journal_milestones: opt_dataval_vec(value, "journal_milestones"),
    }
}

/// Parses `sects_members.json`.
#[must_use]
pub fn parse_sects_members(value: &Value) -> SectsMembersDef {
    let mut archetype_dials = OrdMap::new();
    if let Some(obj) = value.get("archetype_dials").and_then(Value::as_object) {
        for (k, v) in obj {
            archetype_dials.insert(k.clone(), parse_i32_map(Some(v)));
        }
    }
    let mut rank_titles = OrdMap::new();
    if let Some(obj) = value.get("rank_titles").and_then(Value::as_object) {
        for (k, v) in obj {
            rank_titles.insert(k.clone(), parse_str_map(Some(v)));
        }
    }
    SectsMembersDef {
        sect_archetypes: parse_str_map(value.get("sect_archetypes")),
        archetype_dials,
        rank_names: parse_str_map(value.get("rank_names")),
        rank_titles,
        config: strip_doc_omit_map(
            value,
            &[
                "schema_version",
                "sect_archetypes",
                "archetype_dials",
                "rank_names",
                "rank_titles",
            ],
        ),
    }
}

/// Parses `sects_teaching.json`.
#[must_use]
pub fn parse_sects_teaching(value: &Value) -> SectsTeachingDef {
    let cost_contribution = value
        .get("cost_contribution")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|v| v.as_i64().and_then(|n| i32::try_from(n).ok()))
                .collect()
        })
        .unwrap_or_default();
    let mut sects = OrdMap::new();
    if let Some(obj) = value.get("sects").and_then(Value::as_object) {
        for (k, v) in obj {
            sects.insert(k.clone(), opt_dataval_vec_direct(v));
        }
    }
    let mut cong_phap = OrdMap::new();
    if let Some(obj) = value.get("cong_phap").and_then(Value::as_object) {
        for (k, v) in obj {
            cong_phap.insert(k.clone(), opt_dataval_vec_direct(v));
        }
    }
    SectsTeachingDef {
        cost_contribution,
        manual: opt_dataval_map(value, "manual"),
        manual_only: opt_str_vec(value, "manual_only"),
        special: opt_str_vec(value, "special"),
        sects,
        cong_phap,
    }
}

/// Parses `travel_rules.json`.
#[must_use]
pub fn parse_travel_rules(value: &Value) -> TravelRulesDef {
    TravelRulesDef {
        speed: opt_dataval_map(value, "speed"),
        biome_cost: parse_f64_map_clean(value.get("biome_cost")),
        mode_factor: parse_f64_map_clean(value.get("mode_factor")),
        hazard_per_season: opt_f64_vec(value, "hazard_per_season"),
        config: strip_doc_omit_map(
            value,
            &[
                "schema_version",
                "speed",
                "biome_cost",
                "mode_factor",
                "hazard_per_season",
            ],
        ),
    }
}

/// Parses `session_actions.json`.
#[must_use]
pub fn parse_session_actions(value: &Value) -> SessionActionsDef {
    SessionActionsDef {
        sections: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `session_advisor.json`.
#[must_use]
pub fn parse_session_advisor(value: &Value) -> SessionAdvisorDef {
    SessionAdvisorDef {
        config: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `combat_rules.json`.
#[must_use]
pub fn parse_combat_rules(value: &Value) -> CombatRulesDef {
    CombatRulesDef {
        advisor_min_ehp_ratio: opt_f64(value, "advisor_min_ehp_ratio"),
        power: parse_f64_map_clean(value.get("power")),
        fighter_pools: opt_dataval_map(value, "fighter_pools"),
        fighter_gear: opt_dataval_map(value, "fighter_gear"),
        fight_engine: opt_dataval_map(value, "fight_engine"),
        duel: opt_dataval_map(value, "duel"),
        beast: opt_dataval_map(value, "beast"),
    }
}

/// Parses `combat_rankings.json`.
#[must_use]
pub fn parse_combat_rankings(value: &Value) -> CombatRankingsDef {
    let ladders = value
        .get("ladders")
        .and_then(Value::as_array)
        .map(|outer| {
            outer
                .iter()
                .map(|row| {
                    row.as_array()
                        .map(|r| r.iter().filter_map(Value::as_f64).collect())
                        .unwrap_or_default()
                })
                .collect()
        })
        .unwrap_or_default();
    CombatRankingsDef {
        data_version: opt_str(value, "data_version"),
        health_elo: opt_f64(value, "health_elo"),
        anchors: opt_f64_vec(value, "anchors"),
        ladders,
        config: strip_doc_omit_map(
            value,
            &[
                "schema_version",
                "data_version",
                "health_elo",
                "anchors",
                "ladders",
            ],
        ),
    }
}

/// Parses `combat_reference_fighters.json`.
#[must_use]
pub fn parse_combat_reference_fighters(value: &Value) -> CombatReferenceFightersDef {
    let mut fighters = OrdMap::new();
    if let Some(obj) = value.get("fighters").and_then(Value::as_object) {
        for (k, v) in obj {
            fighters.insert(k.clone(), opt_dataval_vec_direct(v));
        }
    }
    CombatReferenceFightersDef { fighters }
}

/// Parses `cast_ratings.json` (`1,895` precomputed entries) strictly, failing closed on
/// malformed entry shapes or non-numeric/out-of-range fields.
pub fn parse_cast_ratings(value: &Value) -> SimResult<CastRatingsDef> {
    let entries_obj = req_object(value, "entries", "cast_ratings")?;
    let mut entries = OrdMap::new();
    for (k, v) in entries_obj {
        if !v.is_object() {
            return Err(SimError::Invariant {
                reason: format!("cast_ratings.entries['{k}'] must be a JSON object"),
            });
        }
        let ctx = format!("cast_ratings.entries['{k}']");
        let base = v
            .get("base")
            .and_then(Value::as_f64)
            .filter(|x| x.is_finite())
            .ok_or_else(|| SimError::Invariant {
                reason: format!("{ctx}.base must be a finite number"),
            })?;
        let fights = req_u32(v, "fights", &ctx)?;
        let realm = req_u32(v, "realm", &ctx)?;
        if realm > 4 {
            return Err(SimError::Invariant {
                reason: format!("{ctx}.realm {realm} out of 0..=4"),
            });
        }
        let sig = req_non_empty_str(v, "sig", &ctx)?;
        entries.insert(
            k.clone(),
            CastRatingEntryDef {
                base,
                fights,
                realm,
                sig,
            },
        );
    }
    Ok(CastRatingsDef {
        schema_version: req_strict_u32(value, "schema_version", "cast_ratings")?,
        data_version: opt_str(value, "data_version"),
        asset_digest: opt_str(value, "asset_digest"),
        computed_asset_digest: String::new(),
        world_history_version: opt_str(value, "world_history_version"),
        world_data_version: req_strict_u32(value, "world_data_version", "cast_ratings")?,
        count: req_u32(value, "count", "cast_ratings")?,
        beast_count: req_u32(value, "beast_count", "cast_ratings")?,
        cast_count: req_u32(value, "cast_count", "cast_ratings")?,
        precompute_seed: opt_u32(value, "precompute_seed"),
        entries,
    })
}

/// Parses `dao_do_capabilities.json` (`25` capabilities).
pub fn ingest_dao_do_capabilities(data: &mut GameData, value: &Value) -> SimResult<()> {
    let arr = req_array(value, "capabilities", "dao_do_capabilities")?;
    data.dao_do_capabilities = Interner::with_capacity(arr.len());
    for c in arr {
        let id = req_u32(c, "id", "dao_do_capabilities.capabilities")?;
        data.dao_do_capabilities.try_intern_unique(
            id.to_string(),
            DaoDoCapabilityDef {
                id,
                name: opt_str(c, "name"),
                name_en: opt_str(c, "name_en"),
                tier: opt_str(c, "tier"),
                npc_effect: opt_dataval_map(c, "npc_effect"),
                params: opt_dataval_map(c, "params"),
                desc: opt_str(c, "desc"),
                incompatible: opt_u32_vec(c, "incompatible"),
                mutually_exclusive_with: opt_u32_vec(c, "mutually_exclusive_with"),
            },
            "dao_do_capabilities.capabilities",
        )?;
    }
    Ok(())
}

/// Parses `meta_achievements.json` (`6` categories, `50` achievements).
pub fn parse_meta_achievements(value: &Value) -> SimResult<MetaAchievementsDef> {
    let categories = value
        .get("categories")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|c| AchievementCategoryDef {
                    id: opt_str(c, "id"),
                    name: opt_str(c, "name"),
                })
                .collect()
        })
        .unwrap_or_default();
    let arr = req_array(value, "achievements", "meta_achievements")?;
    let mut achievements = Interner::with_capacity(arr.len());
    for a in arr {
        let id = req_non_empty_str(a, "id", "meta_achievements.achievements")?;
        achievements.try_intern_unique(
            id.clone(),
            AchievementDef {
                id,
                category: opt_str(a, "category"),
                name: opt_str(a, "name"),
                desc: opt_str(a, "desc"),
                condition: opt_dataval_map(a, "condition"),
                one_life: opt_bool(a, "one_life"),
                requires_tribulation: opt_bool(a, "requires_tribulation"),
            },
            "meta_achievements.achievements",
        )?;
    }
    Ok(MetaAchievementsDef {
        categories,
        achievements,
    })
}

/// Parses `meta_codex.json`.
#[must_use]
pub fn parse_meta_codex(value: &Value) -> MetaCodexDef {
    let books = value
        .get("books")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|b| CodexBookDef {
                    id: opt_str(b, "id"),
                    name: opt_str(b, "name"),
                    seen_when: opt_str(b, "seen_when"),
                    known_when: opt_str(b, "known_when"),
                    effect: opt_str(b, "effect"),
                    counts_for_karma: opt_bool(b, "counts_for_karma"),
                    has_known_tier: opt_bool(b, "has_known_tier"),
                })
                .collect()
        })
        .unwrap_or_default();
    MetaCodexDef {
        realm_karma: opt_u32_vec(value, "realm_karma"),
        heir_cost: opt_u32_vec(value, "heir_cost"),
        books,
        config: strip_doc_omit_map(
            value,
            &["schema_version", "realm_karma", "heir_cost", "books"],
        ),
    }
}

/// Parses `economy.json` (replaces `include_str!` in `sim-world`).
#[must_use]
pub fn parse_economy_config(value: &Value) -> EconomyConfigDef {
    EconomyConfigDef {
        sections: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `l10n_config.json`.
#[must_use]
pub fn parse_l10n_config(value: &Value) -> L10nConfigDef {
    L10nConfigDef {
        default_fallback_locale: opt_str(value, "default_fallback_locale"),
        enabled_locales: opt_str_vec(value, "enabled_locales"),
        config: strip_doc_omit_map(
            value,
            &[
                "schema_version",
                "default_fallback_locale",
                "enabled_locales",
            ],
        ),
    }
}

/// Parses `map_resources.json` (replaces `include_str!` in `sim-world`).
#[must_use]
pub fn parse_map_resources(value: &Value) -> MapResourcesDef {
    MapResourcesDef {
        config: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `map_works.json` (replaces `include_str!` in `sim-world`).
#[must_use]
pub fn parse_map_works(value: &Value, order: Option<&OrderedKeyTree>) -> MapWorksDef {
    MapWorksDef {
        works: opt_dataval_map_ordered(value, order, "works"),
        config: strip_doc_omit_map_ordered(value, order, &["schema_version", "works"]),
    }
}

/// Parses `province_buildings.json` (replaces `include_str!` in `sim-world`).
#[must_use]
pub fn parse_province_buildings(
    value: &Value,
    order: Option<&OrderedKeyTree>,
) -> ProvinceBuildingsDef {
    ProvinceBuildingsDef {
        kinds: opt_dataval_map_ordered(value, order, "kinds"),
        config: strip_doc_omit_map_ordered(value, order, &["schema_version", "kinds"]),
    }
}

/// Parses `cave_abode.json` (replaces `include_str!` in `sim-world`).
#[must_use]
pub fn parse_cave_abode(value: &Value) -> CaveAbodeDef {
    CaveAbodeDef {
        config: strip_doc_omit_map(value, &["schema_version"]),
    }
}

/// Parses `great_projects.json` with full 2–5 stage perk catalogue (replaces `include_str!`).
pub fn parse_great_projects(value: &Value) -> SimResult<GreatProjectsDef> {
    let obj = req_object(value, "kinds", "great_projects")?;
    let mut kinds = Interner::with_capacity(obj.len());
    const K_OMIT: &[&str] = &[
        "key", "name", "name_en", "name_vi", "desc", "desc_en", "desc_vi", "stages", "perk",
    ];
    for (k, v) in obj {
        if !v.is_object() {
            return Err(SimError::Invariant {
                reason: format!("great_projects.kinds['{k}'] must be a JSON object"),
            });
        }
        kinds.try_intern_unique(
            k.clone(),
            GreatProjectKindDef {
                key: opt_str(v, "key"),
                name: opt_str(v, "name"),
                name_en: opt_str(v, "name_en"),
                name_vi: opt_str(v, "name_vi"),
                desc: opt_str(v, "desc"),
                desc_en: opt_str(v, "desc_en"),
                desc_vi: opt_str(v, "desc_vi"),
                stages: opt_dataval_vec(v, "stages"),
                perk: opt_dataval(v, "perk"),
                fields: strip_doc_omit_map(v, K_OMIT),
            },
            "great_projects.kinds",
        )?;
    }
    let starting_projects = value
        .get("starting_projects")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|p| StartingGreatProjectDef {
                    continent_id: opt_u32(p, "continent_id"),
                    kind: opt_str(p, "kind"),
                    stage: opt_u32(p, "stage"),
                    founder_sect_key: opt_str(p, "founder_sect_key"),
                    custom_name_en: opt_str(p, "custom_name_en"),
                    custom_name_vi: opt_str(p, "custom_name_vi"),
                    lore_en: opt_str(p, "lore_en"),
                    lore_vi: opt_str(p, "lore_vi"),
                })
                .collect()
        })
        .unwrap_or_default();
    Ok(GreatProjectsDef {
        constants: opt_dataval_map(value, "constants"),
        kind_order: opt_str_vec(value, "kind_order"),
        kinds,
        place_overrides: parse_str_vec_map(value.get("place_overrides")),
        starting_projects,
    })
}

/// Stores one presentation/UI/audio config stem into [`PresentationConfigsDef`].
pub fn ingest_presentation(
    dst: &mut PresentationConfigsDef,
    stem: &str,
    value: &Value,
    order: Option<&OrderedKeyTree>,
) {
    let cleaned = strip_doc_omit_map_ordered(value, order, &["schema_version"]);
    match stem {
        "audio_config" => dst.audio_config = cleaned,
        "dao_do_edge_styles" => dst.dao_do_edge_styles = cleaned,
        "dao_do_halos" => dst.dao_do_halos = cleaned,
        "sfx_recipes" => dst.sfx_recipes = cleaned,
        "tile_biome_art" => dst.tile_biome_art = cleaned,
        "ui_hud" => dst.ui_hud = cleaned,
        "ui_symbols" => dst.ui_symbols = cleaned,
        "ui_terms" => dst.ui_terms = cleaned,
        "ui_windows" => dst.ui_windows = cleaned,
        _ => {}
    }
}

fn opt_dataval_vec_direct(v: &Value) -> Vec<crate::data_val::DataVal> {
    v.as_array()
        .map(|a| a.iter().map(crate::data_val::DataVal::from_json).collect())
        .unwrap_or_default()
}
