//! Full ingestion helpers for stories, events, hooks, templates, cultivation,
//! budgets, scripted world events, and cast life events.

use serde_json::Value;
use sim_core::{OrdMap, SimError, SimResult};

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
    opt_opt_dataval, opt_opt_f64, opt_opt_i32, opt_str_or_vec_non_empty, opt_u32_vec,
    parse_f64_map_clean, parse_text_and_lines, strip_doc_map, strip_doc_omit_map,
};
use crate::registry::GameData;
use crate::registry_ingest::{
    opt_nonneg_f64, opt_str, opt_str_vec, opt_u32, req_array, req_non_empty_str, req_u32,
};

fn opt_strict_u32(value: &Value, field: &str, default: u32, ctx: &str) -> SimResult<u32> {
    match value.get(field) {
        None | Some(Value::Null) => Ok(default),
        Some(_) => req_u32(value, field, ctx),
    }
}

fn opt_strict_i32(value: &Value, field: &str, default: i32, ctx: &str) -> SimResult<i32> {
    match value.get(field) {
        None | Some(Value::Null) => Ok(default),
        Some(raw) => {
            if let Some(i) = raw.as_i64() {
                return i32::try_from(i).map_err(|_| SimError::Invariant {
                    reason: format!("'{ctx}' field '{field}' overflows i32: {i}"),
                });
            }
            if let Some(f) = raw.as_f64()
                && f.is_finite()
                && f.fract() == 0.0
                && f >= f64::from(i32::MIN)
                && f <= f64::from(i32::MAX)
            {
                return Ok(f as i32);
            }
            Err(SimError::Invariant {
                reason: format!("'{ctx}' field '{field}' must be an integer i32"),
            })
        }
    }
}

fn opt_strict_bool(value: &Value, field: &str, default: bool, ctx: &str) -> SimResult<bool> {
    match value.get(field) {
        None | Some(Value::Null) => Ok(default),
        Some(Value::Bool(b)) => Ok(*b),
        Some(_) => Err(SimError::Invariant {
            reason: format!("'{ctx}' field '{field}' must be a boolean"),
        }),
    }
}

fn parse_story_budget_mult(story: &Value, id: &str) -> SimResult<f64> {
    match story.get("budget_mult") {
        None | Some(Value::Null) => Ok(1.5),
        Some(raw) => match raw.as_f64() {
            Some(v) if v.is_finite() && v > 0.0 => Ok(v),
            _ => Err(SimError::Invariant {
                reason: format!(
                    "events_stories.stories['{id}'].budget_mult must be a finite number > 0"
                ),
            }),
        },
    }
}

fn parse_story_items_max(story: &Value, id: &str) -> SimResult<i32> {
    match story.get("items_max") {
        None | Some(Value::Null) => Ok(2),
        Some(raw) => {
            if let Some(u) = raw.as_u64() {
                return i32::try_from(u).map_err(|_| SimError::Invariant {
                    reason: format!("events_stories.stories['{id}'].items_max overflows i32: {u}"),
                });
            }
            if let Some(f) = raw.as_f64()
                && f.is_finite()
                && f.fract() == 0.0
                && f >= 0.0
                && f <= f64::from(i32::MAX)
            {
                return Ok(f as i32);
            }
            Err(SimError::Invariant {
                reason: format!(
                    "events_stories.stories['{id}'].items_max must be an exact integer >= 0"
                ),
            })
        }
    }
}

/// Parses `events_stories.json` (`342` stories, `1,112` events) WITH full stages, choices,
/// checks, conditions, effects, outcomes, titles, prose, logs, scopes, and variables.
pub fn ingest_events_stories_full(data: &mut GameData, value: &Value) -> SimResult<()> {
    let stories = req_array(value, "stories", "events_stories")?;
    data.stories = Interner::with_capacity(stories.len());
    for s in stories {
        let id = req_non_empty_str(s, "id", "events_stories.stories")?;
        let stages: Vec<StoryStageDef> = s
            .get("stages")
            .and_then(Value::as_array)
            .map(|arr| arr.iter().map(parse_story_stage).collect())
            .unwrap_or_default();
        let stage_count = u16::try_from(stages.len()).unwrap_or(u16::MAX);
        let budget_mult = parse_story_budget_mult(s, &id)?;
        let items_max = parse_story_items_max(s, &id)?;
        data.stories.try_intern_unique(
            id.clone(),
            StoryDef {
                id,
                name: opt_str(s, "name"),
                priority: opt_bool(s, "priority"),
                once_per_world: opt_bool(s, "once_per_world"),
                npc_capable: opt_bool(s, "npc_capable"),
                timeout_seasons: opt_i32(s, "timeout_seasons"),
                stage_count,
                budget_mult,
                items_max,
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
            "events_stories.stories",
        )?;
    }

    let events = req_array(value, "events", "events_stories")?;
    data.story_events = Interner::with_capacity(events.len());
    for e in events {
        let id = req_non_empty_str(e, "id", "events_stories.events")?;
        let choices = parse_choices(e.get("choices"));
        let choice_count = u8::try_from(choices.len()).unwrap_or(u8::MAX);
        let weight = opt_nonneg_f64(e, "weight", 1.0, &format!("events_stories.events['{id}']"))?;
        data.story_events.try_intern_unique(
            id.clone(),
            StoryEventDef {
                id,
                kind: opt_str(e, "kind"),
                story_id: opt_str(e, "story_id"),
                weight: weight as f32,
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
            "events_stories.events",
        )?;
    }
    Ok(())
}

/// Parses `events_hooks.json` (`16` hook configs, `915` event templates).
pub fn parse_events_hooks(value: &Value) -> SimResult<EventsHooksDef> {
    let hooks = opt_dataval_map(value, "hooks");
    let arr = req_array(value, "templates", "events_hooks")?;
    let mut templates = Interner::with_capacity(arr.len());
    for t in arr {
        let id = req_non_empty_str(t, "id", "events_hooks.templates")?;
        let tpl = parse_event_template(t, id.clone(), "events_hooks.templates")?;
        templates.try_intern_unique(id, tpl, "events_hooks.templates")?;
    }
    Ok(EventsHooksDef { hooks, templates })
}

/// Parses `events_templates.json` (`224` random/pulse event templates).
pub fn parse_events_templates(value: &Value) -> SimResult<EventsTemplatesDef> {
    let random_event_chance = parse_f64_map_clean(value.get("random_event_chance"));
    let arr = req_array(value, "templates", "events_templates")?;
    let mut templates = Interner::with_capacity(arr.len());
    for t in arr {
        let id = req_non_empty_str(t, "id", "events_templates.templates")?;
        let tpl = parse_event_template(t, id.clone(), "events_templates.templates")?;
        templates.try_intern_unique(id, tpl, "events_templates.templates")?;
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
        let id = req_non_empty_str(t, "id", "events_cultivation.templates")?;
        let tpl = parse_event_template(t, id.clone(), "events_cultivation.templates")?;
        templates.try_intern_unique(id, tpl, "events_cultivation.templates")?;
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
        let id = req_non_empty_str(e, "id", "world_scripted_events.events")?;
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
        let fallback_actors = opt_str_or_vec_non_empty(e, "fallback_actor");
        data.scripted_events.try_intern_unique(
            id.clone(),
            ScriptedEventDef {
                id,
                year: opt_i32(e, "year"),
                season: opt_u32(e, "season"),
                cast_key: opt_str(e, "cast_key"),
                fallback_actor: fallback_actors.first().cloned().unwrap_or_default(),
                fallback_actors,
                sect: opt_str(e, "sect"),
                requires_alive: opt_str_vec(e, "requires_alive"),
                legacy_title_vi: opt_str(e, "legacy_title_vi"),
                legacy_title_en: opt_str(e, "legacy_title_en"),
                legacy_summary_vi: opt_str(e, "legacy_summary_vi"),
                legacy_summary_en: opt_str(e, "legacy_summary_en"),
                branches,
            },
            "world_scripted_events.events",
        )?;
    }
    Ok(())
}

/// Parses `cast_life_events.json` (featured cast, timed arrivals, courtship arcs, and scenarios).
pub fn parse_cast_life_events(value: &Value) -> SimResult<CastLifeEventsDef> {
    const TA_OMIT: &[&str] = &[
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
    let ta_arr = req_array(value, "timed_arrivals", "cast_life_events")?;
    let mut seen_ta: OrdMap<String, ()> = OrdMap::new();
    let mut timed_arrivals = Vec::with_capacity(ta_arr.len());
    for a in ta_arr {
        let cast_key = req_non_empty_str(a, "cast_key", "cast_life_events.timed_arrivals")?;
        if seen_ta.contains_key(&cast_key) {
            return Err(SimError::Invariant {
                reason: format!(
                    "duplicate cast_key '{cast_key}' in 'cast_life_events.timed_arrivals'"
                ),
            });
        }
        seen_ta.insert(cast_key.clone(), ());
        timed_arrivals.push(TimedArrivalDef {
            cast_key,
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
            fields: strip_doc_omit_map(a, TA_OMIT),
        });
    }

    let ca_arr = req_array(value, "courtship_arcs", "cast_life_events")?;
    let mut seen_ca: OrdMap<String, ()> = OrdMap::new();
    let mut courtship_arcs = Vec::with_capacity(ca_arr.len());
    for arc in ca_arr {
        let id = req_non_empty_str(arc, "id", "cast_life_events.courtship_arcs")?;
        if seen_ca.contains_key(&id) {
            return Err(SimError::Invariant {
                reason: format!("duplicate id '{id}' in 'cast_life_events.courtship_arcs'"),
            });
        }
        seen_ca.insert(id.clone(), ());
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
                        min_seasons_since_prev: opt_opt_i32(st, "min_seasons_since_prev"),
                        requires_flags: opt_str_vec(st, "requires_flags"),
                        requires_any_flags: opt_str_vec(st, "requires_any_flags"),
                        forbidden_flags: opt_str_vec(st, "forbidden_flags"),
                        branches: opt_dataval_vec(st, "branches"),
                    })
                    .collect()
            })
            .unwrap_or_default();
        courtship_arcs.push(CourtshipArcDef {
            id,
            pairing_type: opt_str(arc, "pairing_type"),
            title_vi: opt_str(arc, "title_vi"),
            title_en: opt_str(arc, "title_en"),
            actor_a: opt_str(arc, "actor_a"),
            actor_b: opt_str(arc, "actor_b"),
            sect_a: opt_str(arc, "sect_a"),
            sect_b: opt_str(arc, "sect_b"),
            protected_romance_flags: opt_str_vec(arc, "protected_romance_flags"),
            stages,
        });
    }

    let arr = req_array(value, "scenarios", "cast_life_events")?;
    let mut scenarios = Interner::with_capacity(arr.len());
    const OUTCOME_OMIT: &[&str] = &[
        "id",
        "weight",
        "headline_vi",
        "headline_en",
        "text_vi",
        "text_en",
    ];
    for s in arr {
        let id = req_non_empty_str(s, "id", "cast_life_events.scenarios")?;
        let sc_ctx = format!("cast_life_events.scenarios['{id}']");
        let year_min = opt_strict_i32(s, "year_min", 0, &sc_ctx)?;
        let year_max = opt_strict_i32(s, "year_max", 0, &sc_ctx)?;
        if year_min > 0 && year_max > 0 && year_min > year_max {
            return Err(SimError::Invariant {
                reason: format!("{sc_ctx} has year_min ({year_min}) > year_max ({year_max})"),
            });
        }
        let cooldown_seasons = opt_strict_i32(s, "cooldown_seasons", 0, &sc_ctx)?;
        let max_fires = opt_strict_u32(s, "max_fires", 1, &sc_ctx)?;
        let season = opt_strict_i32(s, "season", -1, &sc_ctx)?;
        if !(-1..=3).contains(&season) {
            return Err(SimError::Invariant {
                reason: format!("{sc_ctx}.season {season} outside -1..=3"),
            });
        }
        let same_sect = opt_strict_bool(s, "same_sect", false, &sc_ctx)?;
        let once_per_pair = opt_strict_bool(s, "once_per_pair", false, &sc_ctx)?;
        let outcomes = match s.get("outcomes") {
            None | Some(Value::Null) => Vec::new(),
            Some(raw) => {
                let list = raw.as_array().ok_or_else(|| SimError::Invariant {
                    reason: format!("{sc_ctx}.outcomes must be an array"),
                })?;
                let mut out = Vec::with_capacity(list.len());
                for (o_idx, o) in list.iter().enumerate() {
                    let o_ctx = format!("{sc_ctx}.outcomes[{o_idx}]");
                    let weight = opt_nonneg_f64(o, "weight", 1.0, &o_ctx)?;
                    out.push(ScenarioOutcomeDef {
                        id: opt_str(o, "id"),
                        weight,
                        headline_vi: opt_str(o, "headline_vi"),
                        headline_en: opt_str(o, "headline_en"),
                        text_vi: opt_str(o, "text_vi"),
                        text_en: opt_str(o, "text_en"),
                        effects: strip_doc_omit_map(o, OUTCOME_OMIT),
                    });
                }
                out
            }
        };
        scenarios.try_intern_unique(
            id.clone(),
            CastLifeScenarioDef {
                id,
                category: opt_str(s, "category"),
                year_min,
                year_max,
                cooldown_seasons,
                max_fires,
                requires_flags: opt_str_vec(s, "requires_flags"),
                forbidden_flags: opt_str_vec(s, "forbidden_flags"),
                requires_sect_war: opt_bool(s, "requires_sect_war"),
                requires_market_shock: opt_bool(s, "requires_market_shock"),
                same_region: opt_bool(s, "same_region"),
                same_sect,
                season,
                once_per_pair,
                regions: opt_u32_vec(s, "regions"),
                actors: opt_dataval_vec(s, "actors"),
                outcomes,
            },
            "cast_life_events.scenarios",
        )?;
    }

    Ok(CastLifeEventsDef {
        max_scenarios_per_season: opt_strict_u32(
            value,
            "max_scenarios_per_season",
            4,
            "cast_life_events",
        )?,
        max_courtships_per_season: opt_strict_u32(
            value,
            "max_courtships_per_season",
            2,
            "cast_life_events",
        )?,
        featured_cast: opt_str_vec(value, "featured_cast"),
        timed_arrivals,
        courtship_arcs,
        scenarios,
    })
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

fn parse_event_template(value: &Value, id: String, ctx: &str) -> SimResult<EventTemplateDef> {
    const MAPPED_KEYS: &[&str] = &[
        "schema_version",
        "id",
        "kind",
        "hook",
        "npc_capable",
        "weight",
        "weight_mods",
        "cooldown_seasons",
        "once",
        "once_per_life",
        "once_per_world",
        "newsworthy",
        "place_kinds",
        "place_types",
        "conditions",
        "npc",
        "tags",
        "cast_keys",
        "situation",
        "mercy_choice",
        "requires_realm_min",
        "secret_realm_name",
        "secret_realm_phase",
        "secret_realm_slot",
        "title",
        "text",
        "log",
        "choices",
    ];
    let weight = opt_nonneg_f64(value, "weight", 1.0, &format!("{ctx}['{id}']"))?;
    let mut extra_requires = OrdMap::new();
    if let Some(obj) = value.as_object() {
        for (k, v) in obj {
            if !k.starts_with('_') && !MAPPED_KEYS.contains(&k.as_str()) && !v.is_null() {
                extra_requires.insert(k.clone(), DataVal::from_json(v));
            }
        }
    }
    let (text, text_lines) = parse_text_and_lines(value, "text");
    let cooldown_seasons_opt = opt_opt_i32(value, "cooldown_seasons");
    Ok(EventTemplateDef {
        id,
        kind: opt_str(value, "kind"),
        hook: opt_str(value, "hook"),
        npc_capable: opt_bool(value, "npc_capable"),
        weight: weight as f32,
        weight_mods: opt_dataval_vec(value, "weight_mods"),
        cooldown_seasons: cooldown_seasons_opt.unwrap_or(0),
        cooldown_seasons_opt,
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
    })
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
