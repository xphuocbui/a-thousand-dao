//! Converts typed `sim_data` story, event, hook, pulse, and cultivation definitions
//! into full runtime [`StoryTemplate`], [`EventTemplate`], [`Condition`], and [`EventEffect`] trees.

use sim_core::OrdMap;
use sim_data::{
    DataVal, EventCheckDef, EventChoiceDef, EventOutcomeDef, EventTemplateDef, GameData, StoryDef,
    StoryEventDef,
};

use crate::events::conditions::Condition;
pub use crate::events::convert_effects::{convert_condition, convert_effect, dataval_to_json};
use crate::events::convert_effects::{dv_i64, dv_str, dv_str_list, json_map};
use crate::events::gates::{EventGates, NpcSpec, WeightMod};
use crate::events::stories::{
    ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventTemplate, StoryStage, StoryStart,
    StoryTemplate, TemplateLibrary,
};

/// Cooldown used when neither the template nor `events_budgets.json` authors one.
const DEFAULT_COOLDOWN_SEASONS: i64 = 8;

/// Populates a [`TemplateLibrary`] from ALL `GameData` event registries:
/// - `342` authored stories (`gd.stories`)
/// - `1,112` authored story events (`gd.story_events`)
/// - `915` hook event templates (`gd.events_hooks`)
/// - `224` random/pulse event templates (`gd.events_templates`)
/// - `12` cultivation event templates (`gd.events_cultivation`)
/// - `events_budgets` (`gd.events_budgets`)
#[must_use]
pub fn populate_template_library(gd: &GameData) -> TemplateLibrary {
    let mut lib = TemplateLibrary {
        budgets: gd.events_budgets.clone(),
        ..TemplateLibrary::default()
    };

    let default_cooldown = default_cooldown_seasons(gd);

    for (_, id_key, s) in gd.stories.iter() {
        lib.stories.insert(id_key.to_owned(), convert_story(s));
    }
    for (_, id_key, e) in gd.story_events.iter() {
        lib.events.insert(id_key.to_owned(), convert_story_event(e));
    }
    for (_, id_key, t) in gd.events_hooks.templates.iter() {
        let tpl = convert_with_cooldown(t, "events_hooks", default_cooldown);
        if !t.hook.is_empty() {
            lib.register_hook(&t.hook, id_key);
        }
        lib.hook_events.insert(id_key.to_owned(), tpl);
    }
    for (_, id_key, t) in gd.events_templates.templates.iter() {
        // Mirror v1 `LEGACY_DEDICATED_HOOKS`: never leak pulse templates into `on_talk`/`interaction`.
        if !t.hook.is_empty() && !matches!(t.hook.as_str(), "on_talk" | "interaction") {
            lib.register_hook(&t.hook, id_key);
        }
        lib.pulse_events.insert(
            id_key.to_owned(),
            convert_with_cooldown(t, "events_templates", default_cooldown),
        );
    }
    for (_, id_key, t) in gd.events_cultivation.templates.iter() {
        lib.cultivation_events.insert(
            id_key.to_owned(),
            convert_with_cooldown(t, "events_cultivation", default_cooldown),
        );
    }

    lib
}

/// `events_budgets.json["pacing"]["default_cooldown_seasons"]`, or `8` when absent.
fn default_cooldown_seasons(gd: &GameData) -> i64 {
    gd.events_budgets
        .config
        .get("pacing")
        .and_then(|p| p.get("default_cooldown_seasons"))
        .and_then(DataVal::as_i64)
        .filter(|n| *n > 0)
        .unwrap_or(DEFAULT_COOLDOWN_SEASONS)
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
            wait_seasons: i64::from(st.wait_seasons.unwrap_or(0).max(0)),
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
        budget_mult: s.budget_mult,
        items_max: i64::from(s.items_max),
        fail_flags: s.fail_flags.clone(),
        required_living_scopes: s.required_living_scopes.clone(),
        on_scope_death,
        stages,
        end_logs,
        start: StoryStart {
            mode: dv_str(&s.start, "mode"),
            hook: dv_str(&s.start, "hook"),
            secondary_hooks: dv_str_list(s.start.get("secondary_hooks")),
            conditions: s
                .start
                .get("conditions")
                .map_or(Condition::Always, convert_condition),
        },
        scope_specs: json_map(&s.scopes),
        variables: json_map(&s.variables),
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
    // Prefer `scopes["other"]` over `e.npc`, keeping cast metadata when `scopes.other` spawns `new`.
    let scope_other = e.scopes.get("other");
    let npc_src = scope_other.unwrap_or(&e.npc);
    let mut npc_spec = parse_npc_spec(npc_src);
    if scope_other.is_some() {
        let base_npc = parse_npc_spec(&e.npc);
        if npc_spec.name.is_empty() {
            npc_spec.name = base_npc.name;
        }
        if npc_spec.gender.is_empty() {
            npc_spec.gender = base_npc.gender;
        }
    }
    let gates = EventGates {
        place_kinds: e.place_kinds.clone(),
        npc: npc_spec,
        ..EventGates::default()
    };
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
        npc_capable: e.npc_capable.unwrap_or(false),
        cooldown_seasons: 0,
        once_per_life: false,
        once_per_world: false,
        conditions: Condition::Always,
        gates,
        choices,
    }
}

fn parse_npc_spec(v: &DataVal) -> NpcSpec {
    let mode = match v {
        DataVal::Bool(true) => "existing_any".to_owned(),
        DataVal::Str(s) => s.clone(),
        other => dv_str(other, "mode"),
    };
    NpcSpec {
        mode,
        archetype: dv_str(v, "archetype"),
        realm_offset: v.get("realm_offset").and_then(dv_i64).unwrap_or(0),
        cast_key: match dv_str(v, "key") {
            k if k.is_empty() => dv_str(v, "cast_key"),
            k => k,
        },
        name: dv_str(v, "name"),
        gender: dv_str(v, "gender"),
    }
}

/// Converts a single [`EventTemplateDef`] (hook/pulse/cultivation) into a full runtime [`EventTemplate`].
#[must_use]
pub fn convert_event_template(t: &EventTemplateDef, domain: &str) -> EventTemplate {
    convert_with_cooldown(t, domain, DEFAULT_COOLDOWN_SEASONS)
}

fn convert_with_cooldown(
    t: &EventTemplateDef,
    domain: &str,
    default_cooldown: i64,
) -> EventTemplate {
    let choices: Vec<EventChoice> = t
        .choices
        .iter()
        .enumerate()
        .map(|(idx, ch)| convert_choice(ch, idx))
        .collect();
    let requires_realm_min = t.requires_realm_min.as_ref().and_then(dv_i64).unwrap_or(0);
    let offers_dao_lu =
        gate_flag(t, "requires_dao_lu_eligible") || choices.iter().any(choice_has_dao_lu);
    // Prefer `cooldown_seasons_opt` so explicit 0 stays 0 while absent takes the pacing default.
    let cooldown_seasons = match t.cooldown_seasons_opt {
        Some(n) => i64::from(n.max(0)),
        None if t.cooldown_seasons > 0 => i64::from(t.cooldown_seasons),
        None => default_cooldown,
    };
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
        text: if t.text.is_empty() {
            t.text_lines.join("\n\n")
        } else {
            t.text.clone()
        },
        log: t.log.clone(),
        weight: f64::from(t.weight).max(0.0),
        requires_realm_min,
        allow_dead_other: gate_flag(t, "allow_dead_other"),
        offers_dao_lu,
        npc_capable: t.npc_capable,
        cooldown_seasons,
        once_per_life: t.once_per_life || t.once,
        once_per_world: t.once_per_world,
        conditions: convert_condition(&t.conditions),
        gates: convert_gates(t),
        choices,
    }
}

fn gate_flag(t: &EventTemplateDef, key: &str) -> bool {
    t.extra_requires
        .get(key)
        .and_then(DataVal::as_bool)
        .unwrap_or(false)
}

fn convert_gates(t: &EventTemplateDef) -> EventGates {
    EventGates {
        hook: t.hook.clone(),
        situation: t.situation.clone(),
        newsworthy: t.newsworthy,
        place_kinds: t.place_kinds.clone(),
        place_types: t.place_types.clone(),
        tags: t.tags.clone(),
        cast_keys: t.cast_keys.clone(),
        npc: parse_npc_spec(&t.npc),
        weight_mods: t
            .weight_mods
            .iter()
            .map(|m| WeightMod {
                conditions: m
                    .get("conditions")
                    .map_or(Condition::Always, convert_condition),
                factor: m.get("factor").and_then(DataVal::as_f64).unwrap_or(1.0),
            })
            .collect(),
        requires_sect: gate_flag(t, "requires_sect"),
        requires_edge: gate_flag(t, "requires_edge"),
        requires_bottleneck: gate_flag(t, "requires_bottleneck"),
        requires_capped: gate_flag(t, "requires_capped"),
        requires_tam_ma: t
            .extra_requires
            .get("requires_tam_ma")
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0),
        requires_past_ties: gate_flag(t, "requires_past_ties"),
        requires_deserted_or_hostile: gate_flag(t, "requires_deserted_or_hostile"),
        requires_npc_flags: dv_str_list(t.extra_requires.get("requires_npc_flags")),
        secret_realm_name: t.secret_realm_name.clone(),
        secret_realm_phase: t.secret_realm_phase.clone(),
        secret_realm_slot: t.secret_realm_slot.clone(),
        mercy_choice: match t.mercy_choice.as_ref() {
            None | Some(DataVal::Null) => false,
            Some(v) => v.as_bool().unwrap_or(true),
        },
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
            .any(|e| match e {
                EventEffect::OfferDaoLu => true,
                EventEffect::TieOp { op, .. } => matches!(op.as_str(), "pin_dao_lu" | "dao_lu"),
                _ => false,
            })
}

fn convert_choice(ch: &EventChoiceDef, idx: usize) -> EventChoice {
    let mut stone_cost = 0.0;
    let mut stone_cost_source = String::new();
    let mut stone_cost_sect = String::new();
    let mut cost_idx = None;
    for (ei, eff) in ch.always.iter().enumerate() {
        let ty = eff.get("type").and_then(DataVal::as_str).unwrap_or("");
        if ty == "linh_thach"
            && let Some(amt) = eff.get("amount").and_then(DataVal::as_f64)
            && amt < 0.0
        {
            stone_cost = -amt;
            stone_cost_source = eff
                .get("source")
                .and_then(DataVal::as_str)
                .unwrap_or("event_cost")
                .to_owned();
            stone_cost_sect = eff
                .get("sect")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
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
        .chain(ch.failure.iter().flat_map(|f| f.effects.iter()))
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
        stone_cost_source,
        stone_cost_sect,
        check: convert_check(&ch.check, &ch.label),
        always,
        on_success,
        on_failure,
        show_conditions: show_cond,
        visible_when_locked: ch.visible_when_locked,
        lock_hint_vi: ch.lock_hint_vi.clone(),
        lock_hint_en: ch.lock_hint_en.clone(),
        success_empty_text: ch.success.empty_text.clone(),
        failure_empty_text: ch
            .failure
            .as_ref()
            .map_or_else(String::new, |f| f.empty_text.clone()),
        tags: ch
            .tags
            .iter()
            .chain(ch.personality_tags.iter())
            .cloned()
            .collect(),
    }
}

fn is_dao_lu_effect_val(v: &DataVal) -> bool {
    let ty = v.get("type").and_then(DataVal::as_str).unwrap_or("");
    matches!(ty, "pin_dao_lu" | "add_dao_lu" | "marry")
        || (matches!(ty, "tie_add" | "tie_strengthen")
            && v.get("kind").and_then(DataVal::as_str) == Some("dao_lu"))
}

fn fold_vi_ascii_lower(raw: &str) -> String {
    let mut out = String::with_capacity(raw.len());
    for ch in raw.chars() {
        let mapped = match ch {
            'a'..='z' | '0'..='9' | ' ' | '_' | '-' => ch,
            'A'..='Z' => ch.to_ascii_lowercase(),
            'à' | 'á' | 'ả' | 'ã' | 'ạ' | 'ă' | 'ằ' | 'ắ' | 'ẳ' | 'ẵ' | 'ặ' | 'â' | 'ầ' | 'ấ'
            | 'ẩ' | 'ẫ' | 'ậ' | 'À' | 'Á' | 'Ả' | 'Ã' | 'Ạ' | 'Ă' | 'Ằ' | 'Ắ' | 'Ẳ' | 'Ẵ' | 'Ặ'
            | 'Â' | 'Ầ' | 'Ấ' | 'Ẩ' | 'Ẫ' | 'Ậ' => 'a',
            'đ' | 'Đ' => 'd',
            'è' | 'é' | 'ẻ' | 'ẽ' | 'ẹ' | 'ê' | 'ề' | 'ế' | 'ể' | 'ễ' | 'ệ' | 'È' | 'É' | 'Ẻ'
            | 'Ẽ' | 'Ẹ' | 'Ê' | 'Ề' | 'Ế' | 'Ể' | 'Ễ' | 'Ệ' => 'e',
            'ì' | 'í' | 'ỉ' | 'ĩ' | 'ị' | 'Ì' | 'Í' | 'Ỉ' | 'Ĩ' | 'Ị' => 'i',
            'ò' | 'ó' | 'ỏ' | 'õ' | 'ọ' | 'ô' | 'ồ' | 'ố' | 'ổ' | 'ỗ' | 'ộ' | 'ơ' | 'ờ' | 'ớ'
            | 'ở' | 'ỡ' | 'ợ' | 'Ò' | 'Ó' | 'Ỏ' | 'Õ' | 'Ọ' | 'Ô' | 'Ồ' | 'Ố' | 'Ổ' | 'Ỗ' | 'Ộ'
            | 'Ơ' | 'Ờ' | 'Ớ' | 'Ở' | 'Ỡ' | 'Ợ' => 'o',
            'ù' | 'ú' | 'ủ' | 'ũ' | 'ụ' | 'ư' | 'ừ' | 'ứ' | 'ử' | 'ữ' | 'ự' | 'Ù' | 'Ú' | 'Ủ'
            | 'Ũ' | 'Ụ' | 'Ư' | 'Ừ' | 'Ứ' | 'Ử' | 'Ữ' | 'Ự' => 'u',
            'ỳ' | 'ý' | 'ỷ' | 'ỹ' | 'ỵ' | 'Ỳ' | 'Ý' | 'Ỷ' | 'Ỹ' | 'Ỵ' => 'y',
            _ => ' ',
        };
        out.push(mapped);
    }
    out
}

fn convert_check(chk: &EventCheckDef, choice_label: &str) -> EventCheck {
    match chk.check_type.as_str() {
        "stat" => {
            let flag = |k: &str| chk.extra.get(k).and_then(DataVal::as_bool).unwrap_or(false);
            let is_hide = flag("hide") || flag("stealth") || flag("sneak");
            let is_flee = flag("flee");
            let is_evade = flag("evade");
            let explicit_kind = chk
                .extra
                .get("evade_kind")
                .or_else(|| chk.extra.get("check_kind"))
                .or_else(|| chk.extra.get("kind"))
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .trim()
                .to_ascii_lowercase();
            let evade_kind = if matches!(explicit_kind.as_str(), "flee" | "escape" | "run") {
                "flee".to_owned()
            } else if matches!(
                explicit_kind.as_str(),
                "hide" | "sneak" | "stealth" | "conceal"
            ) {
                "hide".to_owned()
            } else if !explicit_kind.is_empty() {
                explicit_kind
            } else if is_flee {
                "flee".to_owned()
            } else if is_hide {
                "hide".to_owned()
            } else if is_evade {
                let folded = fold_vi_ascii_lower(choice_label);
                let is_hide_lbl = [
                    "an minh",
                    "lan tranh",
                    "lang le",
                    "len ",
                    " len",
                    "hide",
                    "sneak",
                    "stealth",
                    "conceal",
                ]
                .iter()
                .any(|kw| folded.contains(kw));
                if is_hide_lbl {
                    "hide".to_owned()
                } else if ["bo chay", "chay", "thoat", "flee", "escape", "run"]
                    .iter()
                    .any(|kw| folded.contains(kw))
                {
                    "flee".to_owned()
                } else {
                    "evade".to_owned()
                }
            } else {
                String::new()
            };
            EventCheck::Stat {
                stat: chk.stat.clone(),
                difficulty: chk.difficulty.unwrap_or(50.0),
                evade: is_evade,
                evade_kind,
            }
        }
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
            let flag = |key: &str| {
                chk.extra
                    .get(key)
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false)
            };
            EventCheck::Combat {
                enemy_id,
                base_prob,
                situation: chk
                    .extra
                    .get("situation")
                    .and_then(DataVal::as_str)
                    .unwrap_or("")
                    .to_owned(),
                mercy_allowed: flag("mercy_allowed"),
                no_heal: flag("no_heal"),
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
    let mut effects: Vec<EventEffect> = o.effects.iter().filter_map(convert_effect).collect();
    let has_bp = effects.iter().any(|e| {
        matches!(
            e,
            EventEffect::Custom { effect_type, .. } if effect_type == "build_piece"
        )
    });
    if !has_bp && let Some(piece) = o.build_piece.as_ref().filter(|b| b.as_map().is_some()) {
        // Mirror v1 `event_resolver.gd:864-877`: run `build_piece` after authored effects if absent.
        effects.push(EventEffect::Custom {
            effect_type: "build_piece".to_owned(),
            payload: dataval_to_json(piece),
        });
    }
    ChoiceOutcome {
        text: o.text.clone(),
        effects,
    }
}
