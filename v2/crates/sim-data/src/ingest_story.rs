//! Full ingestion helpers for stories, events, hooks, templates, cultivation,
//! budgets, scripted world events, and cast life events.

use serde_json::Value;
use sim_core::{OrdMap, SimResult};

use crate::data_val::DataVal;
use crate::def_id::Interner;
use crate::defs::{StoryDef, StoryEventDef};
use crate::defs_story::{
    CastLifeEventsDef, CastLifeScenarioDef, CourtshipArcDef, CourtshipStageDef, EventCheckDef,
    EventChoiceDef, EventOutcomeDef, EventTemplateDef, EventsBudgetsDef, EventsCultivationDef,
    EventsHooksDef, EventsTemplatesDef, ScenarioOutcomeDef, ScriptedBranchDef, ScriptedEventDef,
    StoryStageDef, TimedArrivalDef,
};
use crate::ingest_util::{
    opt_bool, opt_dataval, opt_dataval_map, opt_dataval_vec, opt_i32, opt_opt_bool,
    opt_opt_dataval, opt_opt_f64, opt_opt_i32, opt_u32_vec, parse_f64_map_clean,
    parse_text_and_lines, strip_doc_map, strip_doc_omit_map,
};
use crate::registry::GameData;
use crate::registry_ingest::{opt_f64, opt_str, opt_str_vec, opt_u32, req_array};

/// Parses `events_stories.json` (`342` stories, `1,112` events) WITH full stages, choices,
/// checks, conditions, effects, outcomes, titles, prose, logs, scopes, and variables.
pub fn ingest_events_stories_full(data: &mut GameData, value: &Value) -> SimResult<()> {
    let stories = req_array(value, "stories", "events_stories")?;
    data.stories = Interner::with_capacity(stories.len());
    for s in stories {
        let id = opt_str(s, "id");
        if id.is_empty() {
            continue;
        }
        let stages: Vec<StoryStageDef> = s
            .get("stages")
            .and_then(Value::as_array)
            .map(|arr| arr.iter().map(parse_story_stage).collect())
            .unwrap_or_default();
        let stage_count = u16::try_from(stages.len()).unwrap_or(u16::MAX);
        data.stories.intern(
            id.clone(),
            StoryDef {
                id,
                name: opt_str(s, "name"),
                priority: opt_bool(s, "priority"),
                once_per_world: opt_bool(s, "once_per_world"),
                npc_capable: opt_bool(s, "npc_capable"),
                timeout_seasons: opt_i32(s, "timeout_seasons"),
                stage_count,
                budget_mult: opt_opt_f64(s, "budget_mult").unwrap_or(1.0) as f32,
                items_max: opt_opt_i32(s, "items_max").unwrap_or(0),
                start: opt_dataval(s, "start"),
                scopes: opt_dataval_map(s, "scopes"),
                variables: opt_dataval_map(s, "variables"),
                stages,
                fail_flags: opt_str_vec(s, "fail_flags"),
                required_living_scopes: opt_str_vec(s, "required_living_scopes"),
                on_scope_death: opt_opt_dataval(s, "on_scope_death"),
                log_done: opt_str(s, "log_done"),
                log_failed: opt_str(s, "log_failed"),
                log_timeout: opt_str(s, "log_timeout"),
            },
        );
    }

    let events = req_array(value, "events", "events_stories")?;
    data.story_events = Interner::with_capacity(events.len());
    for e in events {
        let id = opt_str(e, "id");
        if id.is_empty() {
            continue;
        }
        let choices = parse_choices(e.get("choices"));
        let choice_count = u8::try_from(choices.len()).unwrap_or(u8::MAX);
        data.story_events.intern(
            id.clone(),
            StoryEventDef {
                id,
                kind: opt_str(e, "kind"),
                story_id: opt_str(e, "story_id"),
                weight: opt_f64(e, "weight") as f32,
                choice_count,
                npc_capable: opt_opt_bool(e, "npc_capable"),
                place_kinds: opt_str_vec(e, "place_kinds"),
                npc: opt_dataval(e, "npc"),
                scopes: opt_dataval_map(e, "scopes"),
                title: opt_str(e, "title"),
                text: opt_str(e, "text"),
                log: opt_str(e, "log"),
                choices,
            },
        );
    }
    Ok(())
}

/// Parses `events_hooks.json` (`16` hook configs, `915` event templates).
pub fn parse_events_hooks(value: &Value) -> SimResult<EventsHooksDef> {
    let hooks = opt_dataval_map(value, "hooks");
    let arr = req_array(value, "templates", "events_hooks")?;
    let mut templates = Interner::with_capacity(arr.len());
    for t in arr {
        let id = opt_str(t, "id");
        if id.is_empty() {
            continue;
        }
        templates.intern(id.clone(), parse_event_template(t, id));
    }
    Ok(EventsHooksDef { hooks, templates })
}

/// Parses `events_templates.json` (`224` random/pulse event templates).
pub fn parse_events_templates(value: &Value) -> SimResult<EventsTemplatesDef> {
    let random_event_chance = parse_f64_map_clean(value.get("random_event_chance"));
    let arr = req_array(value, "templates", "events_templates")?;
    let mut templates = Interner::with_capacity(arr.len());
    for t in arr {
        let id = opt_str(t, "id");
        if id.is_empty() {
            continue;
        }
        templates.intern(id.clone(), parse_event_template(t, id));
    }
    Ok(EventsTemplatesDef {
        random_event_chance,
        templates,
    })
}

/// Parses `events_cultivation.json` (`1` cultivation event template).
pub fn parse_events_cultivation(value: &Value) -> SimResult<EventsCultivationDef> {
    let arr = req_array(value, "templates", "events_cultivation")?;
    let mut templates = Interner::with_capacity(arr.len());
    for t in arr {
        let id = opt_str(t, "id");
        if id.is_empty() {
            continue;
        }
        templates.intern(id.clone(), parse_event_template(t, id));
    }
    Ok(EventsCultivationDef { templates })
}

/// Parses `events_budgets.json`.
#[must_use]
pub fn parse_events_budgets(value: &Value) -> EventsBudgetsDef {
    let mut per_realm = OrdMap::new();
    if let Some(obj) = value.get("per_realm").and_then(Value::as_object) {
        for (k, v) in obj {
            per_realm.insert(k.clone(), strip_doc_map(v));
        }
    }
    const ALLOWED_KEYS: &[&str] = &[
        "allowed_kinds",
        "allowed_hooks",
        "allowed_place_kinds",
        "allowed_conditions",
        "allowed_check_stats",
        "player_only_effects",
        "allowed_effect_types",
        "allowed_money_sources",
        "allowed_choice_tags",
        "item_effect_types",
        "co_duyen_effects",
    ];
    let mut allowed_lists = OrdMap::new();
    for key in ALLOWED_KEYS {
        if value.get(*key).is_some() {
            allowed_lists.insert((*key).to_owned(), opt_str_vec(value, key));
        }
    }
    const OMIT: &[&str] = &[
        "schema_version",
        "max_choices",
        "min_choices",
        "max_effects_per_outcome",
        "max_title_chars",
        "max_text_chars",
        "max_name_chars",
        "companion_drops_per_outcome_max",
        "default_artifact_grade_offset",
        "default_cong_phap_tier_offset",
        "per_realm",
        "allowed_kinds",
        "allowed_hooks",
        "allowed_place_kinds",
        "allowed_conditions",
        "allowed_check_stats",
        "player_only_effects",
        "allowed_effect_types",
        "allowed_money_sources",
        "allowed_choice_tags",
        "item_effect_types",
        "co_duyen_effects",
    ];
    EventsBudgetsDef {
        max_choices: opt_u32(value, "max_choices"),
        min_choices: opt_u32(value, "min_choices"),
        max_effects_per_outcome: opt_u32(value, "max_effects_per_outcome"),
        max_title_chars: opt_u32(value, "max_title_chars"),
        max_text_chars: opt_u32(value, "max_text_chars"),
        max_name_chars: opt_u32(value, "max_name_chars"),
        companion_drops_per_outcome_max: opt_u32(value, "companion_drops_per_outcome_max"),
        default_artifact_grade_offset: opt_i32(value, "default_artifact_grade_offset"),
        default_cong_phap_tier_offset: opt_i32(value, "default_cong_phap_tier_offset"),
        per_realm,
        allowed_lists,
        config: strip_doc_omit_map(value, OMIT),
    }
}

/// Parses `world_scripted_events.json` (`256` scripted world events).
pub fn ingest_scripted_events(data: &mut GameData, value: &Value) -> SimResult<()> {
    let arr = req_array(value, "events", "world_scripted_events")?;
    data.scripted_events = Interner::with_capacity(arr.len());
    for e in arr {
        let id = opt_str(e, "id");
        if id.is_empty() {
            continue;
        }
        let branches = e
            .get("branches")
            .and_then(Value::as_array)
            .map(|list| {
                list.iter()
                    .map(|b| ScriptedBranchDef {
                        branch_id: opt_str(b, "branch_id"),
                        requires_flags: opt_str_vec(b, "requires_flags"),
                        forbidden_flags: opt_str_vec(b, "forbidden_flags"),
                        headline_vi: opt_str(b, "headline_vi"),
                        headline_en: opt_str(b, "headline_en"),
                        mutations: opt_dataval_map(b, "mutations"),
                        chronicle: opt_opt_dataval(b, "chronicle"),
                        pact_fallback: opt_opt_dataval(b, "pact_fallback"),
                    })
                    .collect()
            })
            .unwrap_or_default();
        data.scripted_events.intern(
            id.clone(),
            ScriptedEventDef {
                id,
                year: opt_i32(e, "year"),
                season: opt_u32(e, "season"),
                cast_key: opt_str(e, "cast_key"),
                fallback_actor: opt_str(e, "fallback_actor"),
                sect: opt_str(e, "sect"),
                requires_alive: opt_str_vec(e, "requires_alive"),
                legacy_title_vi: opt_str(e, "legacy_title_vi"),
                legacy_title_en: opt_str(e, "legacy_title_en"),
                legacy_summary_vi: opt_str(e, "legacy_summary_vi"),
                legacy_summary_en: opt_str(e, "legacy_summary_en"),
                branches,
            },
        );
    }
    Ok(())
}

/// Parses `cast_life_events.json` (`246` cast profiles, `16` arrivals, `12` courtships, `154` scenarios).
#[must_use]
pub fn parse_cast_life_events(value: &Value) -> CastLifeEventsDef {
    let timed_arrivals = value
        .get("timed_arrivals")
        .and_then(Value::as_array)
        .map(|arr| {
            const OMIT: &[&str] = &[
                "cast_key",
                "name",
                "name_en",
                "gender",
                "romanceable",
                "born_offset_years",
                "realm",
                "stage",
                "sect",
                "rank",
                "home",
            ];
            arr.iter()
                .map(|a| TimedArrivalDef {
                    cast_key: opt_str(a, "cast_key"),
                    name: opt_str(a, "name"),
                    name_en: opt_str(a, "name_en"),
                    gender: opt_str(a, "gender"),
                    romanceable: opt_bool(a, "romanceable"),
                    born_offset_years: opt_i32(a, "born_offset_years"),
                    realm: opt_str(a, "realm"),
                    stage: opt_u32(a, "stage"),
                    sect: opt_str(a, "sect"),
                    rank: opt_str(a, "rank"),
                    home: opt_dataval(a, "home"),
                    fields: strip_doc_omit_map(a, OMIT),
                })
                .collect()
        })
        .unwrap_or_default();

    let courtship_arcs = value
        .get("courtship_arcs")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .map(|arc| {
                    let stages = arc
                        .get("stages")
                        .and_then(Value::as_array)
                        .map(|list| {
                            list.iter()
                                .map(|st| CourtshipStageDef {
                                    stage: opt_dataval(st, "stage"),
                                    name_vi: opt_str(st, "name_vi"),
                                    name_en: opt_str(st, "name_en"),
                                    min_year: opt_opt_i32(st, "min_year"),
                                    min_friend: opt_opt_i32(st, "min_friend"),
                                    min_seasons_since_prev: opt_opt_i32(
                                        st,
                                        "min_seasons_since_prev",
                                    ),
                                    requires_flags: opt_str_vec(st, "requires_flags"),
                                    requires_any_flags: opt_str_vec(st, "requires_any_flags"),
                                    forbidden_flags: opt_str_vec(st, "forbidden_flags"),
                                    branches: opt_dataval_vec(st, "branches"),
                                })
                                .collect()
                        })
                        .unwrap_or_default();
                    CourtshipArcDef {
                        id: opt_str(arc, "id"),
                        pairing_type: opt_str(arc, "pairing_type"),
                        title_vi: opt_str(arc, "title_vi"),
                        title_en: opt_str(arc, "title_en"),
                        actor_a: opt_str(arc, "actor_a"),
                        actor_b: opt_str(arc, "actor_b"),
                        sect_a: opt_str(arc, "sect_a"),
                        sect_b: opt_str(arc, "sect_b"),
                        protected_romance_flags: opt_str_vec(arc, "protected_romance_flags"),
                        stages,
                    }
                })
                .collect()
        })
        .unwrap_or_default();

    let mut scenarios = Interner::new();
    if let Some(arr) = value.get("scenarios").and_then(Value::as_array) {
        scenarios = Interner::with_capacity(arr.len());
        const OUTCOME_OMIT: &[&str] = &[
            "id",
            "weight",
            "headline_vi",
            "headline_en",
            "text_vi",
            "text_en",
        ];
        for s in arr {
            let id = opt_str(s, "id");
            if id.is_empty() {
                continue;
            }
            let outcomes = s
                .get("outcomes")
                .and_then(Value::as_array)
                .map(|list| {
                    list.iter()
                        .map(|o| ScenarioOutcomeDef {
                            id: opt_str(o, "id"),
                            weight: opt_f64(o, "weight"),
                            headline_vi: opt_str(o, "headline_vi"),
                            headline_en: opt_str(o, "headline_en"),
                            text_vi: opt_str(o, "text_vi"),
                            text_en: opt_str(o, "text_en"),
                            effects: strip_doc_omit_map(o, OUTCOME_OMIT),
                        })
                        .collect()
                })
                .unwrap_or_default();
            scenarios.intern(
                id.clone(),
                CastLifeScenarioDef {
                    id,
                    category: opt_str(s, "category"),
                    year_min: opt_i32(s, "year_min"),
                    year_max: opt_i32(s, "year_max"),
                    cooldown_seasons: opt_i32(s, "cooldown_seasons"),
                    max_fires: opt_u32(s, "max_fires"),
                    requires_flags: opt_str_vec(s, "requires_flags"),
                    forbidden_flags: opt_str_vec(s, "forbidden_flags"),
                    requires_sect_war: opt_bool(s, "requires_sect_war"),
                    requires_market_shock: opt_bool(s, "requires_market_shock"),
                    same_region: opt_bool(s, "same_region"),
                    regions: opt_u32_vec(s, "regions"),
                    actors: opt_dataval_vec(s, "actors"),
                    outcomes,
                },
            );
        }
    }

    CastLifeEventsDef {
        max_scenarios_per_season: opt_u32(value, "max_scenarios_per_season"),
        max_courtships_per_season: opt_u32(value, "max_courtships_per_season"),
        featured_cast: opt_str_vec(value, "featured_cast"),
        timed_arrivals,
        courtship_arcs,
        scenarios,
    }
}

fn parse_story_stage(value: &Value) -> StoryStageDef {
    StoryStageDef {
        id: opt_str(value, "id"),
        event_id: opt_str(value, "event_id"),
        wait_seasons: opt_opt_i32(value, "wait_seasons"),
        conditions: opt_dataval(value, "conditions"),
        end: opt_opt_dataval(value, "end"),
    }
}

fn parse_event_template(value: &Value, id: String) -> EventTemplateDef {
    const EXTRA_REQ_KEYS: &[&str] = &[
        "requires_capped",
        "requires_dao_lu_eligible",
        "requires_deserted_or_hostile",
        "requires_bottleneck",
        "requires_edge",
        "requires_npc_flags",
        "requires_past_ties",
        "requires_sect",
        "requires_tam_ma",
    ];
    let mut extra_requires = OrdMap::new();
    for k in EXTRA_REQ_KEYS {
        if let Some(v) = value.get(*k)
            && !v.is_null()
        {
            extra_requires.insert((*k).to_owned(), DataVal::from_json(v));
        }
    }
    let (text, text_lines) = parse_text_and_lines(value, "text");
    EventTemplateDef {
        id,
        kind: opt_str(value, "kind"),
        hook: opt_str(value, "hook"),
        npc_capable: opt_bool(value, "npc_capable"),
        weight: opt_f64(value, "weight") as f32,
        weight_mods: opt_dataval_vec(value, "weight_mods"),
        cooldown_seasons: opt_i32(value, "cooldown_seasons"),
        once: opt_bool(value, "once"),
        once_per_life: opt_bool(value, "once_per_life"),
        once_per_world: opt_bool(value, "once_per_world"),
        newsworthy: opt_bool(value, "newsworthy"),
        place_kinds: opt_str_vec(value, "place_kinds"),
        place_types: opt_str_vec(value, "place_types"),
        conditions: opt_dataval(value, "conditions"),
        npc: opt_dataval(value, "npc"),
        tags: opt_str_vec(value, "tags"),
        cast_keys: opt_str_vec(value, "cast_keys"),
        situation: opt_str(value, "situation"),
        mercy_choice: opt_opt_dataval(value, "mercy_choice"),
        requires_realm_min: opt_opt_dataval(value, "requires_realm_min"),
        secret_realm_name: opt_str(value, "secret_realm_name"),
        secret_realm_phase: opt_str(value, "secret_realm_phase"),
        secret_realm_slot: opt_str(value, "secret_realm_slot"),
        extra_requires,
        title: opt_str(value, "title"),
        text,
        text_lines,
        log: opt_str(value, "log"),
        choices: parse_choices(value.get("choices")),
    }
}

fn parse_choices(value: Option<&Value>) -> Vec<EventChoiceDef> {
    value
        .and_then(Value::as_array)
        .map(|arr| arr.iter().map(parse_choice).collect())
        .unwrap_or_default()
}

fn parse_choice(c: &Value) -> EventChoiceDef {
    let check = c
        .get("check")
        .map(|chk| EventCheckDef {
            check_type: opt_str(chk, "type"),
            stat: opt_str(chk, "stat"),
            difficulty: opt_opt_f64(chk, "difficulty"),
            extra: strip_doc_omit_map(chk, &["type", "stat", "difficulty"]),
        })
        .unwrap_or_default();
    let success = c.get("success").map(parse_outcome).unwrap_or_default();
    let failure = c.get("failure").filter(|v| !v.is_null()).map(parse_outcome);
    EventChoiceDef {
        label: opt_str(c, "label"),
        tags: opt_str_vec(c, "tags"),
        personality_tags: opt_str_vec(c, "personality_tags"),
        trait_badge: opt_str(c, "trait_badge"),
        check,
        show_conditions: opt_dataval(c, "show_conditions"),
        visible_when_locked: opt_bool(c, "visible_when_locked"),
        lock_hint_vi: opt_str(c, "lock_hint_vi"),
        lock_hint_en: opt_str(c, "lock_hint_en"),
        always: opt_dataval_vec(c, "always"),
        success,
        failure,
    }
}

fn parse_outcome(v: &Value) -> EventOutcomeDef {
    EventOutcomeDef {
        text: opt_str(v, "text"),
        effects: opt_dataval_vec(v, "effects"),
        build_piece: opt_opt_dataval(v, "build_piece"),
        empty_text: opt_str(v, "empty_text"),
    }
}
