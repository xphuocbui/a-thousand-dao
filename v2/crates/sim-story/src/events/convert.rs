//! Converts typed `sim_data` story, event, hook, pulse, and cultivation definitions
//! into full runtime [`StoryTemplate`], [`EventTemplate`], [`Condition`], and [`EventEffect`] trees.

use serde_json::Value;
use sim_core::OrdMap;
use sim_data::{
    DataVal, EventCheckDef, EventChoiceDef, EventOutcomeDef, EventTemplateDef, GameData, StoryDef,
    StoryEventDef,
};

use crate::events::conditions::Condition;
use crate::events::stories::{
    ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventTemplate, FollowupSpec, StoryStage,
    StoryTemplate, TemplateLibrary,
};

/// Populates a [`TemplateLibrary`] from ALL `GameData` event registries:
/// - `342` authored stories (`gd.stories`)
/// - `1,112` authored story events (`gd.story_events`)
/// - `915` hook event templates (`gd.events_hooks`)
/// - `224` random/pulse event templates (`gd.events_templates`)
/// - `1` cultivation event template (`gd.events_cultivation`)
/// - `events_budgets` (`gd.events_budgets`)
#[must_use]
pub fn populate_template_library(gd: &GameData) -> TemplateLibrary {
    let mut lib = TemplateLibrary {
        budgets: gd.events_budgets.clone(),
        ..TemplateLibrary::default()
    };

    for (_, id_key, s) in gd.stories.iter() {
        lib.stories.insert(id_key.to_owned(), convert_story(s));
    }
    for (_, id_key, e) in gd.story_events.iter() {
        lib.events.insert(id_key.to_owned(), convert_story_event(e));
    }
    for (_, id_key, t) in gd.events_hooks.templates.iter() {
        let tpl = convert_event_template(t, "events_hooks");
        if !t.hook.is_empty() {
            lib.register_hook(&t.hook, &tpl.id);
        }
        lib.hook_events.insert(id_key.to_owned(), tpl);
    }
    for (_, id_key, t) in gd.events_templates.templates.iter() {
        lib.pulse_events.insert(
            id_key.to_owned(),
            convert_event_template(t, "events_templates"),
        );
    }
    for (_, id_key, t) in gd.events_cultivation.templates.iter() {
        lib.cultivation_events.insert(
            id_key.to_owned(),
            convert_event_template(t, "events_cultivation"),
        );
    }

    lib
}

/// Converts a single [`StoryDef`] into a full runtime [`StoryTemplate`].
#[must_use]
pub fn convert_story(s: &StoryDef) -> StoryTemplate {
    let mut stages = Vec::with_capacity(s.stages.len());
    for st in &s.stages {
        let end_status = match st.end.as_ref() {
            Some(DataVal::Str(val)) => val.clone(),
            Some(DataVal::Bool(true)) => "done".to_owned(),
            _ => String::new(),
        };
        stages.push(StoryStage {
            id: st.id.clone(),
            event_id: st.event_id.clone(),
            conditions: convert_condition(&st.conditions),
            end_status,
        });
    }
    let mut on_scope_death = OrdMap::new();
    if let Some(DataVal::Map(m)) = s.on_scope_death.as_ref() {
        for (k, v) in m.iter() {
            if let Some(sv) = v.as_str() {
                on_scope_death.insert(k.clone(), sv.to_owned());
            }
        }
    }
    let mut end_logs = OrdMap::new();
    if !s.log_done.is_empty() {
        end_logs.insert("done".to_owned(), s.log_done.clone());
    }
    if !s.log_failed.is_empty() {
        end_logs.insert("failed".to_owned(), s.log_failed.clone());
    }
    if !s.log_timeout.is_empty() {
        end_logs.insert("timed_out".to_owned(), s.log_timeout.clone());
    }
    StoryTemplate {
        id: s.id.clone(),
        name: s.name.clone(),
        priority: s.priority,
        once_per_world: s.once_per_world,
        npc_capable: s.npc_capable,
        timeout_seasons: i64::from(s.timeout_seasons),
        fail_flags: s.fail_flags.clone(),
        required_living_scopes: s.required_living_scopes.clone(),
        on_scope_death,
        stages,
        end_logs,
    }
}

/// Converts a single [`StoryEventDef`] into a full runtime [`EventTemplate`].
#[must_use]
pub fn convert_story_event(e: &StoryEventDef) -> EventTemplate {
    let choices: Vec<EventChoice> = e
        .choices
        .iter()
        .enumerate()
        .map(|(idx, ch)| convert_choice(ch, idx))
        .collect();
    let offers_dao_lu = choices.iter().any(choice_has_dao_lu);
    EventTemplate {
        id: e.id.clone(),
        kind: if e.kind.is_empty() {
            "story".to_owned()
        } else {
            e.kind.clone()
        },
        story_id: e.story_id.clone(),
        source_domain: "events_stories".to_owned(),
        title: if e.title.is_empty() {
            e.id.clone()
        } else {
            e.title.clone()
        },
        text: e.text.clone(),
        log: e.log.clone(),
        weight: f64::from(e.weight).max(0.0),
        requires_realm_min: 0,
        allow_dead_other: false,
        offers_dao_lu,
        npc_capable: false,
        cooldown_seasons: 0,
        once_per_life: false,
        once_per_world: false,
        conditions: Condition::Always,
        choices,
    }
}

/// Converts a single [`EventTemplateDef`] (hook/pulse/cultivation) into a full runtime [`EventTemplate`].
#[must_use]
pub fn convert_event_template(t: &EventTemplateDef, domain: &str) -> EventTemplate {
    let choices: Vec<EventChoice> = t
        .choices
        .iter()
        .enumerate()
        .map(|(idx, ch)| convert_choice(ch, idx))
        .collect();
    let requires_realm_min = t
        .requires_realm_min
        .as_ref()
        .and_then(DataVal::as_i64)
        .unwrap_or(0);
    let allow_dead_other = t
        .extra_requires
        .get("allow_dead_other")
        .and_then(DataVal::as_bool)
        .unwrap_or(false);
    let offers_dao_lu = t
        .extra_requires
        .get("requires_dao_lu_eligible")
        .and_then(DataVal::as_bool)
        .unwrap_or(false)
        || choices.iter().any(choice_has_dao_lu);
    let cooldown_seasons = t
        .extra_requires
        .get("cooldown_seasons")
        .and_then(DataVal::as_i64)
        .unwrap_or(0);
    let once_per_life = t
        .extra_requires
        .get("once_per_life")
        .or_else(|| t.extra_requires.get("once"))
        .and_then(DataVal::as_bool)
        .unwrap_or(false);
    let once_per_world = t
        .extra_requires
        .get("once_per_world")
        .and_then(DataVal::as_bool)
        .unwrap_or(false);
    EventTemplate {
        id: t.id.clone(),
        kind: t.kind.clone(),
        story_id: String::new(),
        source_domain: domain.to_owned(),
        title: if t.title.is_empty() {
            t.id.clone()
        } else {
            t.title.clone()
        },
        text: t.text.clone(),
        log: t.log.clone(),
        weight: f64::from(t.weight).max(0.0),
        requires_realm_min,
        allow_dead_other,
        offers_dao_lu,
        npc_capable: t.npc_capable,
        cooldown_seasons,
        once_per_life,
        once_per_world,
        conditions: convert_condition(&t.conditions),
        choices,
    }
}

fn choice_has_dao_lu(ch: &EventChoice) -> bool {
    ch.offers_dao_lu
        || ch
            .on_success
            .effects
            .iter()
            .chain(ch.on_failure.effects.iter())
            .chain(ch.always.iter())
            .any(|e| matches!(e, EventEffect::OfferDaoLu))
}

fn convert_choice(ch: &EventChoiceDef, idx: usize) -> EventChoice {
    let mut stone_cost = 0.0;
    let mut cost_idx = None;
    for (ei, eff) in ch.always.iter().enumerate() {
        let ty = eff.get("type").and_then(DataVal::as_str).unwrap_or("");
        if ty == "linh_thach"
            && let Some(amt) = eff.get("amount").and_then(DataVal::as_f64)
            && amt < 0.0
        {
            stone_cost = -amt;
            cost_idx = Some(ei);
            break;
        }
    }
    // Omit the extracted negative linh_thach entry from `always` so stones are never charged twice (C04 P1-19).
    let always = ch
        .always
        .iter()
        .enumerate()
        .filter(|(ei, _)| Some(*ei) != cost_idx)
        .filter_map(|(_, eff)| convert_effect(eff))
        .collect();
    let on_success = convert_outcome(&ch.success);
    let on_failure = ch
        .failure
        .as_ref()
        .map_or_else(ChoiceOutcome::default, convert_outcome);
    let offers_dao_lu = ch
        .always
        .iter()
        .chain(ch.success.effects.iter())
        .any(is_dao_lu_effect_val);
    let show_cond = convert_condition(&ch.show_conditions);
    EventChoice {
        id: format!("choice_{idx}"),
        label: if ch.label.is_empty() {
            format!("choice_{idx}")
        } else {
            ch.label.clone()
        },
        orig_idx: idx,
        locked: false,
        offers_dao_lu,
        stone_cost,
        check: convert_check(&ch.check),
        always,
        on_success,
        on_failure,
        show_conditions: show_cond,
    }
}

fn is_dao_lu_effect_val(v: &DataVal) -> bool {
    let ty = v.get("type").and_then(DataVal::as_str).unwrap_or("");
    matches!(ty, "pin_dao_lu" | "add_dao_lu" | "marry")
        || (matches!(ty, "tie_add" | "tie_strengthen")
            && v.get("kind").and_then(DataVal::as_str) == Some("dao_lu"))
}

fn convert_check(chk: &EventCheckDef) -> EventCheck {
    match chk.check_type.as_str() {
        "stat" => EventCheck::Stat {
            stat: chk.stat.clone(),
            difficulty: chk.difficulty.unwrap_or(50.0),
        },
        "combat" => {
            let enemy_id = chk
                .extra
                .get("enemy")
                .or_else(|| chk.extra.get("enemy_id"))
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let base_prob = chk
                .extra
                .get("base_prob")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.55);
            EventCheck::Combat {
                enemy_id,
                base_prob,
            }
        }
        "realm" => EventCheck::RealmCheck {
            difficulty_realm: chk.difficulty.unwrap_or(0.0).round() as i64,
            base_prob: 0.6,
            per_realm_delta: 0.15,
        },
        "chance" => EventCheck::Chance {
            base_prob: chk.difficulty.unwrap_or(0.5),
        },
        _ => EventCheck::None,
    }
}

fn convert_outcome(o: &EventOutcomeDef) -> ChoiceOutcome {
    ChoiceOutcome {
        text: o.text.clone(),
        effects: o.effects.iter().filter_map(convert_effect).collect(),
    }
}

/// Converts a single polymorphic `DataVal` condition tree into [`Condition`].
#[must_use]
pub fn convert_condition(dv: &DataVal) -> Condition {
    let Some(map) = dv.as_map() else {
        return Condition::Always;
    };
    if map.is_empty() {
        return Condition::Always;
    }
    let cond_type = map.get("type").and_then(DataVal::as_str).unwrap_or("");
    match cond_type {
        "" => Condition::Always,
        "all" => Condition::All {
            items: map
                .get("conditions")
                .or_else(|| map.get("items"))
                .and_then(DataVal::as_list)
                .map(|arr| arr.iter().map(convert_condition).collect())
                .unwrap_or_default(),
        },
        "any" => Condition::Any {
            items: map
                .get("conditions")
                .or_else(|| map.get("items"))
                .and_then(DataVal::as_list)
                .map(|arr| arr.iter().map(convert_condition).collect())
                .unwrap_or_default(),
        },
        "not" => {
            let inner = map
                .get("condition")
                .or_else(|| map.get("item"))
                .map_or(Condition::Always, convert_condition);
            Condition::Not {
                item: Box::new(inner),
            }
        }
        "realm_min" => Condition::MinRealm {
            value: map
                .get("value")
                .or_else(|| map.get("realm"))
                .and_then(DataVal::as_i64)
                .unwrap_or(0),
        },
        "realm_max" => Condition::MaxRealm {
            value: map
                .get("value")
                .or_else(|| map.get("realm"))
                .and_then(DataVal::as_i64)
                .unwrap_or(4),
        },
        "has_flag" => Condition::HasFlag {
            flag: str_field(map, "flag"),
            scope: opt_str_field(map, "scope"),
        },
        "has_sect" => Condition::HasSect {
            sect_id: opt_str_field(map, "sect"),
        },
        "sect_id" => Condition::HasSect {
            sect_id: opt_str_field(map, "sect")
                .or_else(|| opt_str_field(map, "value"))
                .or_else(|| opt_str_field(map, "id")),
        },
        "linh_thach_min" => Condition::MinStones {
            amount: map
                .get("amount")
                .or_else(|| map.get("value"))
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0),
        },
        "age_min" => Condition::AgeRange {
            min: map
                .get("value")
                .or_else(|| map.get("min"))
                .and_then(DataVal::as_f64),
            max: None,
        },
        "attitude_min" => {
            if map.contains_key("cast_key") {
                Condition::Custom {
                    cond_type: "attitude_min".to_owned(),
                    payload: dataval_to_json(dv),
                }
            } else {
                Condition::MinAttitude {
                    value: map.get("value").and_then(DataVal::as_i64).unwrap_or(0),
                }
            }
        }
        "person_alive" => {
            if map.contains_key("cast_key") || map.contains_key("value") {
                Condition::Custom {
                    cond_type: "person_alive".to_owned(),
                    payload: dataval_to_json(dv),
                }
            } else {
                Condition::OtherAlive
            }
        }
        other => Condition::Custom {
            cond_type: other.to_owned(),
            payload: dataval_to_json(dv),
        },
    }
}

/// Converts a single `DataVal` effect object into an executable [`EventEffect`].
#[must_use]
pub fn convert_effect(dv: &DataVal) -> Option<EventEffect> {
    let map = dv.as_map()?;
    let ty = map.get("type").and_then(DataVal::as_str)?;
    match ty {
        "linh_thach" => {
            if let Some(amt) = map.get("amount").and_then(DataVal::as_f64) {
                Some(EventEffect::StonesDelta {
                    amount: amt,
                    cause: str_field_or(map, "source", "event_reward"),
                })
            } else {
                let (lo, hi) = parse_frac_range(map.get("budget_frac"));
                Some(EventEffect::Custom {
                    effect_type: "linh_thach_budget".to_owned(),
                    payload: serde_json::json!({
                        "lo": lo,
                        "hi": hi,
                        "source": str_field_or(map, "source", "event_reward"),
                    }),
                })
            }
        }
        "tu_vi" => {
            if let Some(amt) = map.get("amount").and_then(DataVal::as_f64) {
                Some(EventEffect::TuViDelta { amount: amt })
            } else {
                let (lo, hi) = parse_frac_range(map.get("budget_frac"));
                Some(EventEffect::Custom {
                    effect_type: "tu_vi_budget".to_owned(),
                    payload: serde_json::json!({ "lo": lo, "hi": hi }),
                })
            }
        }
        "tam_ma" => Some(EventEffect::TamMaDelta {
            amount: map.get("amount").and_then(DataVal::as_f64).unwrap_or(0.0),
        }),
        "set_flag" => Some(EventEffect::SetFlag {
            scope: str_field_or(map, "scope", "root"),
            name: str_field(map, "flag"),
            value: map.get("value").and_then(DataVal::as_bool).unwrap_or(true),
            ttl_seasons: map.get("expires_seasons").and_then(DataVal::as_i64),
        }),
        "clear_flag" => Some(EventEffect::ClearFlag {
            scope: str_field_or(map, "scope", "root"),
            name: str_field(map, "flag"),
        }),
        "var_add" => Some(EventEffect::AddVar {
            scope: str_field_or(map, "scope", "story"),
            name: str_field(map, "var"),
            delta: map.get("amount").and_then(DataVal::as_i64).unwrap_or(1),
            min: i64::MIN / 4,
            max: i64::MAX / 4,
        }),
        "story_stage" => Some(EventEffect::AdvanceStory {
            next_stage: str_field(map, "stage"),
        }),
        "story_end" => Some(EventEffect::EndStory {
            status: str_field_or(map, "status", "done"),
        }),
        "story_start" => Some(EventEffect::StartStory {
            story_id: str_field(map, "story_id"),
        }),
        "schedule_followup" => {
            let (delay_min, delay_max) = match map.get("delay_seasons").or_else(|| map.get("delay"))
            {
                Some(DataVal::List(list)) => {
                    let lo = list.first().and_then(DataVal::as_i64).unwrap_or(1);
                    let hi = list.get(1).and_then(DataVal::as_i64).unwrap_or(lo);
                    (lo.max(0), hi.max(lo.max(0)))
                }
                Some(dv_int) => {
                    let d = dv_int.as_i64().unwrap_or(1).max(0);
                    (d, d)
                }
                None => (1, 1),
            };
            Some(EventEffect::ScheduleFollowup {
                spec: FollowupSpec {
                    event_id: str_field(map, "event_id"),
                    delay_seasons: delay_min,
                    delay_max_seasons: delay_max,
                    target_root: str_field(map, "target_root"),
                    wait_seasons: map
                        .get("wait_seasons")
                        .and_then(DataVal::as_i64)
                        .unwrap_or(4),
                    hook: str_field(map, "hook"),
                    hook_place_id: str_field(map, "hook_place_id"),
                    allow_dead_other: map
                        .get("allow_dead_other")
                        .and_then(DataVal::as_bool)
                        .unwrap_or(false),
                },
            })
        }
        "pin_dao_lu" | "add_dao_lu" | "marry" => Some(EventEffect::OfferDaoLu),
        "tie_add" | "tie_strengthen" => {
            let kind = str_field(map, "kind");
            if kind == "dao_lu" {
                Some(EventEffect::OfferDaoLu)
            } else {
                let op = match kind.as_str() {
                    "ket_nghia" => "pin_ket_nghia".to_owned(),
                    "su_do" => "pin_su_do".to_owned(),
                    "debt" => "debt".to_owned(),
                    other => format!("soft_{other}"),
                };
                let raw_npc = opt_str_field(map, "npc_id")
                    .or_else(|| opt_str_field(map, "npc"))
                    .or_else(|| opt_str_field(map, "other"))
                    .filter(|s| s != "event_npc");
                Some(EventEffect::TieOp {
                    op,
                    other_id: raw_npc,
                    strength: map
                        .get("delta")
                        .or_else(|| map.get("amount"))
                        .and_then(DataVal::as_i64)
                        .unwrap_or(10),
                })
            }
        }
        other => Some(EventEffect::Custom {
            effect_type: other.to_owned(),
            payload: dataval_to_json(dv),
        }),
    }
}

/// Converts a [`DataVal`] tree into a [`serde_json::Value`].
#[must_use]
pub fn dataval_to_json(dv: &DataVal) -> Value {
    match dv {
        DataVal::Null => Value::Null,
        DataVal::Bool(b) => Value::Bool(*b),
        DataVal::Int(i) => Value::Number((*i).into()),
        DataVal::Float(f) => serde_json::Number::from_f64(*f).map_or(Value::Null, Value::Number),
        DataVal::Str(s) => Value::String(s.clone()),
        DataVal::List(items) => Value::Array(items.iter().map(dataval_to_json).collect()),
        DataVal::Map(m) => {
            let mut obj = serde_json::Map::new();
            for (k, v) in m.iter() {
                obj.insert(k.clone(), dataval_to_json(v));
            }
            Value::Object(obj)
        }
    }
}

fn parse_frac_range(dv: Option<&DataVal>) -> (f64, f64) {
    if let Some(DataVal::List(list)) = dv {
        let lo = list.first().and_then(DataVal::as_f64).unwrap_or(0.15);
        let hi = list.get(1).and_then(DataVal::as_f64).unwrap_or(lo);
        (lo, hi.max(lo))
    } else if let Some(f) = dv.and_then(DataVal::as_f64) {
        (f, f)
    } else {
        (0.15, 0.25)
    }
}

fn str_field(map: &OrdMap<String, DataVal>, key: &str) -> String {
    map.get(&key.to_owned())
        .and_then(DataVal::as_str)
        .unwrap_or("")
        .to_owned()
}

fn str_field_or(map: &OrdMap<String, DataVal>, key: &str, default: &str) -> String {
    map.get(&key.to_owned())
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
        .unwrap_or(default)
        .to_owned()
}

fn opt_str_field(map: &OrdMap<String, DataVal>, key: &str) -> Option<String> {
    map.get(&key.to_owned())
        .and_then(DataVal::as_str)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
}
