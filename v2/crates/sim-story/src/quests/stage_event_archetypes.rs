//! Parameterized choice archetypes for quest `"event"` stages (`T-062` / `RC-033`,
//! `RC-W2D-01`, `RC-W2D-02`, `F-06`).
//!
//! Replaces bare single-button `"Proceed"` stubs across all `269/269` authored quest
//! `"event"` stages with 3 distinct, theme-matched choices carrying real stat/combat
//! checks and realm/tier-scaled rewards while always retaining a zero-cost safe path.
//! Base strings are Vietnamese (matching `quest_templates.json` and `story_ack_l10n.rs`),
//! with full trilingual (`vi` / `en` / `zh_CN`) view/toast overlay helpers.

use serde_json::{Map, Value, json};

use crate::events::l10n_overlay::{is_vi_locale, is_zh_locale};
use crate::events::stories::{ChoiceOutcome, EventCheck, EventChoice, EventEffect, LiveEvent};

#[path = "stage_event_archetype_texts.rs"]
mod texts;
use texts::{
    ArchetypeChoiceText, SAFE_FALLBACK_EN, SAFE_FALLBACK_VI, SAFE_FALLBACK_ZH, archetype_table,
};

/// Canonical quest `"event"` stage choice archetype IDs bound in `quest_templates.json`.
pub const QUEST_STAGE_ARCHETYPES: &[&str] = &[
    "qev_arch_skill_check",
    "qev_arch_bargain",
    "qev_arch_ambush",
    "qev_arch_investigate",
    "qev_arch_ally_aid",
];

/// Returns `true` when `event_id` names one of the parameterized quest stage archetypes.
#[must_use]
pub fn is_quest_stage_archetype(event_id: &str) -> bool {
    QUEST_STAGE_ARCHETYPES.contains(&event_id)
}

fn safe_fallback_for_locale(locale: &str) -> &'static str {
    if is_vi_locale(locale) {
        SAFE_FALLBACK_VI
    } else if is_zh_locale(locale) {
        SAFE_FALLBACK_ZH
    } else {
        SAFE_FALLBACK_EN
    }
}

/// Applies trilingual localization to an archetype quest stage [`LiveEvent`] (`RC-W2D-02`).
/// Returns `true` when `ev.template_id` is one of `QUEST_STAGE_ARCHETYPES`.
pub(crate) fn localize_archetype_live(
    ev: &mut LiveEvent,
    locale: &str,
    rendered_text: Option<&str>,
) -> bool {
    let Some(table) = archetype_table(&ev.template_id) else {
        return false;
    };
    let fb_safe = safe_fallback_for_locale(locale);
    for ch in &mut ev.choices {
        let slot = ch.orig_idx;
        let Some(spec) = table.get(slot) else {
            continue;
        };
        ch.label = spec.label.pick(locale).to_owned();
        if slot == 2 {
            if let Some(txt) = rendered_text.filter(|s| !s.trim().is_empty()) {
                ch.on_success.text = txt.to_owned();
            } else if !is_vi_locale(locale)
                || ch.on_success.text.trim().is_empty()
                || ch.on_success.text == SAFE_FALLBACK_EN
            {
                ch.on_success.text = fb_safe.to_owned();
            }
        } else {
            let succ = spec.succ.pick(locale);
            if !succ.is_empty() {
                ch.on_success.text = succ.to_owned();
            }
            let fail = spec.fail.pick(locale);
            if !fail.is_empty() {
                ch.on_failure.text = fail.to_owned();
            }
            let empty = spec.succ_empty.pick(locale);
            if !empty.is_empty() {
                ch.success_empty_text = empty.to_owned();
            }
        }
    }
    true
}

/// Applies trilingual localization to a serialized archetype quest stage JSON payload (`RC-W2D-02`).
/// Returns `true` when `ev_obj` identifies one of `QUEST_STAGE_ARCHETYPES`.
pub(crate) fn localize_archetype_json(
    ev_obj: &mut Map<String, Value>,
    locale: &str,
    rendered_text: Option<&str>,
) -> bool {
    let arch_id = ev_obj
        .get("template_id")
        .or_else(|| ev_obj.get("event_id"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let Some(table) = archetype_table(arch_id) else {
        return false;
    };
    let fb_safe = safe_fallback_for_locale(locale);
    let Some(Value::Array(arr)) = ev_obj.get_mut("choices") else {
        return true;
    };
    for (idx, item) in arr.iter_mut().enumerate() {
        let Some(ch_obj) = item.as_object_mut() else {
            continue;
        };
        let slot = ch_obj
            .get("orig_idx")
            .and_then(Value::as_u64)
            .map_or(idx, |u| u as usize);
        let Some(spec) = table.get(slot) else {
            continue;
        };
        ch_obj.insert(
            "label".to_owned(),
            Value::String(spec.label.pick(locale).to_owned()),
        );
        if slot == 2 {
            if let Some(succ) = ch_obj.get_mut("on_success").and_then(Value::as_object_mut) {
                let cur = succ.get("text").and_then(Value::as_str).unwrap_or("");
                if let Some(txt) = rendered_text.filter(|s| !s.trim().is_empty()) {
                    succ.insert("text".to_owned(), Value::String(txt.to_owned()));
                } else if !is_vi_locale(locale) || cur.trim().is_empty() || cur == SAFE_FALLBACK_EN
                {
                    succ.insert("text".to_owned(), Value::String(fb_safe.to_owned()));
                }
            }
        } else {
            let s_txt = spec.succ.pick(locale);
            if !s_txt.is_empty()
                && let Some(succ) = ch_obj.get_mut("on_success").and_then(Value::as_object_mut)
            {
                succ.insert("text".to_owned(), Value::String(s_txt.to_owned()));
            }
            let f_txt = spec.fail.pick(locale);
            if !f_txt.is_empty()
                && let Some(fail) = ch_obj.get_mut("on_failure").and_then(Value::as_object_mut)
            {
                fail.insert("text".to_owned(), Value::String(f_txt.to_owned()));
            }
            let e_txt = spec.succ_empty.pick(locale);
            if !e_txt.is_empty() {
                ch_obj.insert(
                    "success_empty_text".to_owned(),
                    Value::String(e_txt.to_owned()),
                );
            }
        }
    }
    true
}

fn tier_difficulty(tier: &str) -> f64 {
    match tier {
        "errand" => 42.0,
        "ordinary" => 50.0,
        "major" => 58.0,
        "legendary" => 66.0,
        _ => 48.0,
    }
}

fn realm_tu_vi_bonus(realm_index: i64, tier: &str) -> f64 {
    const BASE: [f64; 5] = [10.0, 38.0, 150.0, 620.0, 2_400.0];
    let base = BASE[realm_index.clamp(0, 4) as usize];
    let mult = match tier {
        "errand" => 0.6,
        "ordinary" => 1.0,
        "major" => 1.5,
        "legendary" => 2.2,
        _ => 1.0,
    };
    (base * mult).round().max(5.0)
}

fn rel_effect(amount: i64) -> EventEffect {
    EventEffect::Custom {
        effect_type: "relationship".to_owned(),
        payload: json!({ "npc": "event_npc", "amount": amount }),
    }
}

fn standing_effect(sect_id: &str, amount: i64) -> Option<EventEffect> {
    (!sect_id.is_empty()).then(|| EventEffect::Custom {
        effect_type: "sect_standing".to_owned(),
        payload: json!({ "sect": sect_id, "amount": amount }),
    })
}

fn lt_budget_effect(lo: f64, hi: f64) -> EventEffect {
    EventEffect::Custom {
        effect_type: "linh_thach_budget".to_owned(),
        payload: json!({ "lo": lo, "hi": hi, "source": "commons" }),
    }
}

fn injury_effect(pct: i64) -> EventEffect {
    EventEffect::Custom {
        effect_type: "khi_huyet_loss_pct".to_owned(),
        payload: json!({ "amount": pct }),
    }
}

fn stat_check(stat: &str, difficulty: f64) -> EventCheck {
    EventCheck::Stat {
        stat: stat.to_owned(),
        difficulty,
        evade: false,
        evade_kind: String::new(),
    }
}

struct ChoiceSpec<'a> {
    idx: usize,
    text: &'a ArchetypeChoiceText,
    tags: &'a [&'a str],
    check: EventCheck,
    succ_override: Option<String>,
    succ_effects: Vec<EventEffect>,
    fail_effects: Vec<EventEffect>,
}

fn mk_choice(spec: ChoiceSpec<'_>) -> EventChoice {
    EventChoice {
        id: format!("choice_{}", spec.idx),
        label: spec.text.label.vi.to_owned(),
        orig_idx: spec.idx,
        tags: spec.tags.iter().map(|s| (*s).to_owned()).collect(),
        check: spec.check,
        on_success: ChoiceOutcome {
            text: spec
                .succ_override
                .unwrap_or_else(|| spec.text.succ.vi.to_owned()),
            effects: spec.succ_effects,
        },
        on_failure: ChoiceOutcome {
            text: spec.text.fail.vi.to_owned(),
            effects: spec.fail_effects,
        },
        success_empty_text: spec.text.succ_empty.vi.to_owned(),
        ..EventChoice::default()
    }
}

/// Builds parameterized choices for a quest stage archetype (`T-062` / `RC-033`), or falls
/// back to the single-button `"Proceed"` stub strictly for unannotated synthetic test stages.
#[must_use]
pub(crate) fn build_quest_stage_choices(
    authored_ev_id: Option<&str>,
    realm_index: i64,
    tier: &str,
    sect_id: &str,
    stage_text: &str,
) -> Vec<EventChoice> {
    if let Some(choices) = authored_ev_id
        .and_then(|key| build_archetype_choices(key, realm_index, tier, sect_id, stage_text))
    {
        return choices;
    }
    vec![EventChoice {
        id: "choice_0".to_owned(),
        label: "Proceed".to_owned(),
        orig_idx: 0,
        on_success: ChoiceOutcome {
            text: stage_text.to_owned(),
            effects: Vec::new(),
        },
        ..EventChoice::default()
    }]
}

/// Builds 3 parameterized choices (base Vietnamese, localized via [`localize_archetype_live`]
/// and [`localize_archetype_json`]) for a quest stage archetype (`T-062` / `RC-W2D-01..02`).
#[must_use]
pub(crate) fn build_archetype_choices(
    archetype: &str,
    realm_index: i64,
    tier: &str,
    sect_id: &str,
    stage_text: &str,
) -> Option<Vec<EventChoice>> {
    let table = archetype_table(archetype)?;
    let diff = tier_difficulty(tier);
    let tv = realm_tu_vi_bonus(realm_index, tier);
    let safe_summary = if stage_text.trim().is_empty() {
        SAFE_FALLBACK_VI.to_owned()
    } else {
        stage_text.to_owned()
    };

    let choices = match archetype {
        "qev_arch_skill_check" => vec![
            mk_choice(ChoiceSpec {
                idx: 0,
                text: &table[0],
                tags: &["diligent", "scholarly"],
                check: stat_check("ngo_tinh", diff),
                succ_override: None,
                succ_effects: vec![EventEffect::TuViDelta { amount: tv }, rel_effect(4)],
                fail_effects: vec![EventEffect::TamMaDelta { amount: 2.0 }],
            }),
            mk_choice(ChoiceSpec {
                idx: 1,
                text: &table[1],
                tags: &["bold", "steadfast"],
                check: stat_check("dao_tam", diff),
                succ_override: None,
                succ_effects: vec![
                    EventEffect::TuViDelta {
                        amount: (tv * 0.75).round().max(4.0),
                    },
                    EventEffect::TamMaDelta { amount: -2.0 },
                ],
                fail_effects: vec![injury_effect(5)],
            }),
            mk_choice(ChoiceSpec {
                idx: 2,
                text: &table[2],
                tags: &["cautious"],
                check: EventCheck::None,
                succ_override: Some(safe_summary),
                succ_effects: Vec::new(),
                fail_effects: Vec::new(),
            }),
        ],
        "qev_arch_bargain" => {
            let mut c1_succ = vec![EventEffect::TuViDelta {
                amount: (tv * 0.6).round().max(4.0),
            }];
            if let Some(st) = standing_effect(sect_id, 3) {
                c1_succ.push(st);
            }
            vec![
                mk_choice(ChoiceSpec {
                    idx: 0,
                    text: &table[0],
                    tags: &["social", "pragmatic"],
                    check: stat_check("mi_luc", diff),
                    succ_override: None,
                    succ_effects: vec![lt_budget_effect(0.08, 0.14), rel_effect(6)],
                    fail_effects: vec![rel_effect(-3)],
                }),
                mk_choice(ChoiceSpec {
                    idx: 1,
                    text: &table[1],
                    tags: &["cautious", "scholarly"],
                    check: stat_check("ngo_tinh", diff),
                    succ_override: None,
                    succ_effects: c1_succ,
                    fail_effects: vec![rel_effect(-2)],
                }),
                mk_choice(ChoiceSpec {
                    idx: 2,
                    text: &table[2],
                    tags: &["just", "cautious"],
                    check: EventCheck::None,
                    succ_override: Some(safe_summary),
                    succ_effects: vec![rel_effect(2)],
                    fail_effects: Vec::new(),
                }),
            ]
        }
        "qev_arch_ambush" => {
            let mut c1_succ = vec![EventEffect::TuViDelta {
                amount: (tv * 0.85).round().max(5.0),
            }];
            if let Some(st) = standing_effect(sect_id, 3) {
                c1_succ.push(st);
            }
            vec![
                mk_choice(ChoiceSpec {
                    idx: 0,
                    text: &table[0],
                    tags: &["bold", "martial"],
                    // `RC-W2D-01`: always use synthetic realm-matched ambush odds so quest
                    // ambush stages never duel or blame the quest's own friendly issuer.
                    check: EventCheck::Combat {
                        enemy_id: "synthetic".to_owned(),
                        base_prob: 0.62,
                        situation: "ambush".to_owned(),
                        mercy_allowed: false,
                        no_heal: false,
                    },
                    succ_override: None,
                    succ_effects: vec![
                        EventEffect::TuViDelta { amount: tv },
                        lt_budget_effect(0.10, 0.16),
                    ],
                    fail_effects: vec![injury_effect(8)],
                }),
                mk_choice(ChoiceSpec {
                    idx: 1,
                    text: &table[1],
                    tags: &["cautious", "tactical"],
                    check: stat_check("than_hon", diff),
                    succ_override: None,
                    succ_effects: c1_succ,
                    fail_effects: vec![injury_effect(5)],
                }),
                mk_choice(ChoiceSpec {
                    idx: 2,
                    text: &table[2],
                    tags: &["cautious"],
                    check: EventCheck::None,
                    succ_override: Some(safe_summary),
                    succ_effects: Vec::new(),
                    fail_effects: Vec::new(),
                }),
            ]
        }
        "qev_arch_investigate" => {
            let mut c1_succ = vec![EventEffect::TuViDelta {
                amount: (tv * 0.75).round().max(4.0),
            }];
            if let Some(st) = standing_effect(sect_id, 4) {
                c1_succ.push(st);
            }
            vec![
                mk_choice(ChoiceSpec {
                    idx: 0,
                    text: &table[0],
                    tags: &["scholarly", "cautious"],
                    check: stat_check("than_hon", diff),
                    succ_override: None,
                    succ_effects: vec![EventEffect::TuViDelta { amount: tv }, rel_effect(5)],
                    fail_effects: vec![EventEffect::TamMaDelta { amount: 2.0 }],
                }),
                mk_choice(ChoiceSpec {
                    idx: 1,
                    text: &table[1],
                    tags: &["diligent", "just"],
                    check: stat_check("ngo_tinh", diff),
                    succ_override: None,
                    succ_effects: c1_succ,
                    fail_effects: vec![rel_effect(-2)],
                }),
                mk_choice(ChoiceSpec {
                    idx: 2,
                    text: &table[2],
                    tags: &["cautious"],
                    check: EventCheck::None,
                    succ_override: Some(safe_summary),
                    succ_effects: Vec::new(),
                    fail_effects: Vec::new(),
                }),
            ]
        }
        "qev_arch_ally_aid" => {
            let mut c0_succ = vec![rel_effect(8)];
            if let Some(st) = standing_effect(sect_id, 4) {
                c0_succ.push(st);
            }
            vec![
                mk_choice(ChoiceSpec {
                    idx: 0,
                    text: &table[0],
                    tags: &["social", "just"],
                    check: stat_check("mi_luc", diff),
                    succ_override: None,
                    succ_effects: c0_succ,
                    fail_effects: vec![rel_effect(2)],
                }),
                mk_choice(ChoiceSpec {
                    idx: 1,
                    text: &table[1],
                    tags: &["just", "bold"],
                    check: stat_check("dao_tam", diff),
                    succ_override: None,
                    succ_effects: vec![
                        EventEffect::TuViDelta {
                            amount: (tv * 0.8).round().max(4.0),
                        },
                        rel_effect(6),
                    ],
                    fail_effects: vec![EventEffect::TamMaDelta { amount: 1.0 }],
                }),
                mk_choice(ChoiceSpec {
                    idx: 2,
                    text: &table[2],
                    tags: &["cautious"],
                    check: EventCheck::None,
                    succ_override: Some(safe_summary),
                    succ_effects: vec![rel_effect(2)],
                    fail_effects: Vec::new(),
                }),
            ]
        }
        _ => return None,
    };
    Some(choices)
}
