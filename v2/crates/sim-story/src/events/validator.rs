//! Static validation for story and event templates.

use serde_json::Value;
use sim_core::{OrdMap, PersonId};
use sim_data::EventFollowupRecord;
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

pub use crate::events::claims::{
    QueuedEvent, QueuedHookPayload, S8ClaimsPrepassResult, cleanup_stale_actor_claims,
    is_actor_claimed_synced, load_queue, release_actor_claim_synced, save_queue,
    tick_s8_claims_prepass, try_claim_actor_synced,
};
use crate::events::stories::{EventEffect, EventTemplate, StoryTemplate, TemplateLibrary};

/// Extracts the bound `other` NPC ID from a follow-up (`scopes.other`, `other_id`, `bound_ids.other`).
#[must_use]
pub fn followup_other_id(fu: &EventFollowupRecord) -> String {
    if let Some(s) = fu.scopes.get("other").and_then(Value::as_str)
        && !s.is_empty()
    {
        return s.to_owned();
    }
    if let Some(s) = fu.extras.get("other_id").and_then(Value::as_str)
        && !s.is_empty()
    {
        return s.to_owned();
    }
    if let Some(s) = fu
        .extras
        .get("bound_ids")
        .and_then(|v| v.get("other"))
        .and_then(Value::as_str)
        && !s.is_empty()
    {
        return s.to_owned();
    }
    String::new()
}

/// Mutation Bug #4 (`64b8fa496`): returns `true` when `fu` targets a missing or dead `other` NPC
/// and neither the template nor the follow-up explicitly sets `allow_dead_other = true`.
#[must_use]
pub fn is_followup_other_dead(
    db: &WorldDb,
    fu: &EventFollowupRecord,
    template_allow_dead_other: bool,
) -> bool {
    if template_allow_dead_other {
        return false;
    }
    if fu
        .extras
        .get("allow_dead_other")
        .and_then(Value::as_bool)
        .unwrap_or(false)
    {
        return false;
    }
    let other_id = followup_other_id(fu);
    if other_id.is_empty() {
        return false;
    }
    !pid_is_alive(db, &other_id)
}

/// Returns `true` when `pid_str` parses to a living person in `db`.
#[must_use]
pub fn pid_is_alive(db: &WorldDb, pid_str: &str) -> bool {
    pid_str
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .is_some_and(|p| p.alive)
}

/// Structural validation issue discovered in a story or event template.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct ValidationIssue {
    /// Entity kind (`"event"` or `"story"`).
    pub kind: &'static str,
    /// Template ID.
    pub id: String,
    /// Concise error description.
    pub message: String,
}

/// Validates a single [`EventTemplate`].
#[must_use]
pub fn validate_event_template(tpl: &EventTemplate, lib: &TemplateLibrary) -> Vec<ValidationIssue> {
    let mut out = Vec::new();
    if tpl.id.trim().is_empty() {
        out.push(ValidationIssue {
            kind: "event",
            id: tpl.id.clone(),
            message: "empty event template id".to_owned(),
        });
    }
    if !tpl.weight.is_finite() || tpl.weight < 0.0 {
        out.push(ValidationIssue {
            kind: "event",
            id: tpl.id.clone(),
            message: format!("invalid event weight {}", tpl.weight),
        });
    }
    if tpl.cooldown_seasons < 0 {
        out.push(ValidationIssue {
            kind: "event",
            id: tpl.id.clone(),
            message: format!("negative cooldown_seasons {}", tpl.cooldown_seasons),
        });
    }
    if !tpl.story_id.is_empty() && lib.get_story(&tpl.story_id).is_none() {
        out.push(ValidationIssue {
            kind: "event",
            id: tpl.id.clone(),
            message: format!("references unknown story_id '{}'", tpl.story_id),
        });
    }
    for ch in &tpl.choices {
        for eff in ch
            .always
            .iter()
            .chain(ch.on_success.effects.iter())
            .chain(ch.on_failure.effects.iter())
        {
            match eff {
                EventEffect::ScheduleFollowup { spec } if !spec.event_id.is_empty() => {
                    if lib.get_event(&spec.event_id).is_none() {
                        out.push(ValidationIssue {
                            kind: "event",
                            id: tpl.id.clone(),
                            message: format!(
                                "follow-up references unknown event_id '{}'",
                                spec.event_id
                            ),
                        });
                    }
                }
                EventEffect::StartStory { story_id }
                    if !story_id.is_empty() && lib.get_story(story_id).is_none() =>
                {
                    out.push(ValidationIssue {
                        kind: "event",
                        id: tpl.id.clone(),
                        message: format!("start_story references unknown '{story_id}'"),
                    });
                }
                _ => {}
            }
        }
    }
    out
}

/// Validates a single [`StoryTemplate`].
#[must_use]
pub fn validate_story_template(
    story: &StoryTemplate,
    lib: &TemplateLibrary,
) -> Vec<ValidationIssue> {
    let mut out = Vec::new();
    if story.id.trim().is_empty() {
        out.push(ValidationIssue {
            kind: "story",
            id: story.id.clone(),
            message: "empty story template id".to_owned(),
        });
    }
    if story.timeout_seasons < 0 {
        out.push(ValidationIssue {
            kind: "story",
            id: story.id.clone(),
            message: format!("negative timeout_seasons {}", story.timeout_seasons),
        });
    }
    for stage in &story.stages {
        if !stage.event_id.is_empty() && lib.get_event(&stage.event_id).is_none() {
            out.push(ValidationIssue {
                kind: "story",
                id: story.id.clone(),
                message: format!(
                    "stage '{}' references unknown event_id '{}'",
                    stage.id, stage.event_id
                ),
            });
        }
    }
    out
}

/// Validates every story and event template across all 4 pools (`events`, `hook_events`,
/// `pulse_events`, `cultivation_events`).
#[must_use]
pub fn validate_library(lib: &TemplateLibrary) -> Vec<ValidationIssue> {
    let mut issues = Vec::new();
    for story in lib.stories.values() {
        issues.extend(validate_story_template(story, lib));
    }
    let mut seen_ids = OrdMap::<String, &'static str>::new();
    for (pool_name, pool_iter) in [
        (
            "events",
            Box::new(lib.events.values()) as Box<dyn Iterator<Item = &EventTemplate>>,
        ),
        ("hook_events", Box::new(lib.hook_events.values())),
        ("pulse_events", Box::new(lib.pulse_events.values())),
        (
            "cultivation_events",
            Box::new(lib.cultivation_events.values()),
        ),
    ] {
        for ev in pool_iter {
            if let Some(prev_pool) = seen_ids.get(&ev.id) {
                issues.push(ValidationIssue {
                    kind: "event",
                    id: ev.id.clone(),
                    message: format!(
                        "duplicate event id across pools '{prev_pool}' and '{pool_name}'"
                    ),
                });
            } else {
                seen_ids.insert(ev.id.clone(), pool_name);
            }
            issues.extend(validate_event_template(ev, lib));
        }
    }
    issues
}

/// Runs bounded off-screen NPC seasonal event rolls for `S8_event_engine`.
///
/// Samples living non-beast, non-player NPCs fairly across the ENTIRE world using a
/// deterministic FNV-1a season-rotated cursor (never stuck on the first 8 lowest IDs),
/// evaluates template `conditions` & `show_conditions`, honors `cooldown_seasons` /
/// `once_per_world` / `once_per_life`, picks an unlocked choice biased by NPC traits,
/// and executes real effects via [`crate::events::resolver::resolve_choice`].
pub fn roll_npc_events(
    db: &mut WorldDb,
    engine: &crate::events::engine::EventEngine,
    _rng: &mut sim_core::GodotPcg32,
    ctx: &TickCtx,
) -> (Vec<sim_core::EventId>, Vec<sim_world::tick_ctx::NewsEntry>) {
    let mut event_ids = Vec::new();
    let mut news = Vec::new();
    let mut living_npcs: Vec<PersonId> = Vec::with_capacity(db.living().len());
    for &pid in db.living() {
        if db
            .people
            .get(pid)
            .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
        {
            living_npcs.push(pid);
        }
    }
    if !living_npcs.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
        living_npcs.sort_by(|a, b| a.cmp_numeric(*b));
    }
    let story_rules = crate::data_cache::story_data();
    let p_npc0 = story_rules.facts.budget_number("npc_events", "p_npc0", 0.1);
    let cfg_cap = story_rules
        .facts
        .budget_number("npc_events", "npc_events_per_season_max", 40.0) as usize;
    let cfg_sample = story_rules
        .facts
        .budget_number("npc_events", "npc_sample_per_season", 200.0) as usize;
    let pulse_candidates: Vec<&EventTemplate> = engine
        .templates
        .pulse_pool()
        .filter(|e| {
            e.weight > 0.0
                && e.npc_capable
                && !e.gates.requires_edge
                && !e.gates.requires_bottleneck
                && !e.gates.requires_past_ties
                && !(e.once_per_world
                    && crate::events::gates::is_fired_world(db, &e.id, ctx.abs_season))
        })
        .collect();
    if living_npcs.is_empty() || pulse_candidates.is_empty() {
        return (event_ids, news);
    }
    let cap = if engine.config.npc_events_per_season_max > 0 {
        engine.config.npc_events_per_season_max.min(cfg_cap)
    } else {
        cfg_cap
    };
    let total_npcs = living_npcs.len();
    let mut rot_h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
    rot_h = sim_core::rng::fnv1a_32_continue(rot_h, b"npc_ev_rot:");
    rot_h = crate::agency::ambition::hash_u64_dec(rot_h, ctx.seed);
    rot_h = sim_core::rng::fnv1a_32_continue(rot_h, b":");
    rot_h = crate::agency::ambition::hash_i64_dec(rot_h, ctx.abs_season);
    let rot_start = (rot_h as usize) % total_npcs;
    let sample_limit = total_npcs.min(cfg_sample.max(cap * 2));
    let stride = (total_npcs / sample_limit.max(1)).max(1);

    for step in 0..sample_limit {
        if event_ids.len() >= cap {
            break;
        }
        let pid = living_npcs[(rot_start + step * stride) % total_npcs];
        let mut pid_buf = [0_u8; 16];
        let pid_bytes = crate::story_facts::fmt_pid_stack(pid, &mut pid_buf).as_bytes();
        let mut ev_h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
        ev_h = sim_core::rng::fnv1a_32_continue(ev_h, b"npc_ev:");
        ev_h = crate::agency::ambition::hash_i64_dec(ev_h, ctx.abs_season);
        ev_h = sim_core::rng::fnv1a_32_continue(ev_h, b":");
        ev_h = sim_core::rng::fnv1a_32_continue(ev_h, pid_bytes);
        let mut lrng = sim_core::GodotPcg32::from_seed(ctx.seed ^ u64::from(ev_h));
        if f64::from(lrng.randf()) >= p_npc0 {
            continue;
        }
        let (person_name, pid_str) = {
            let Some(person) = db.people.get(pid) else {
                continue;
            };
            (person.name.clone(), person.id.clone())
        };
        let env = crate::events::stories::build_env(
            db,
            &pid_str,
            "",
            None,
            ctx.year,
            ctx.season,
            ctx.abs_season,
        );
        let mut eligible: Vec<&EventTemplate> = Vec::new();
        let mut weights: Vec<f64> = Vec::new();
        for tpl in &pulse_candidates {
            if let Some(root) = env.root
                && !crate::events::binding::can_bind_ex(
                    db,
                    &tpl.gates.npc,
                    root,
                    "",
                    tpl.allow_dead_other,
                )
            {
                continue;
            }
            let w = crate::events::gates::eligible_weight(db, tpl, &env);
            if w > 0.0 {
                eligible.push(tpl);
                weights.push(w);
            }
        }
        let mut picked_live = None;
        let mut tries = 0usize;
        while !eligible.is_empty() && tries < 8 {
            tries += 1;
            let Some(idx) = crate::events::gates::weighted_index(&weights, f64::from(lrng.randf()))
            else {
                break;
            };
            let cand = eligible.remove(idx);
            weights.remove(idx);
            let Some(bound) = crate::events::binding::bind_npc_tracked(
                db,
                &cand.gates.npc,
                crate::events::binding::BindRequest {
                    root_id: &pid_str,
                    bound_npc: "",
                    allow_dead: cand.allow_dead_other,
                    year: ctx.year,
                },
                &mut lrng,
            ) else {
                continue;
            };
            let post_env = crate::events::stories::build_env(
                db,
                &pid_str,
                &bound.npc_id,
                None,
                ctx.year,
                ctx.season,
                ctx.abs_season,
            );
            if crate::events::gates::eligible_weight(db, cand, &post_env) <= 0.0 {
                crate::events::binding::rollback_bind(db, &bound);
                continue;
            }
            picked_live = Some((cand, bound));
            break;
        }
        let Some((chosen, bound)) = picked_live else {
            continue;
        };
        let npc_id = bound.npc_id.clone();
        let live =
            crate::events::stories::materialize_event(db, chosen, &pid_str, &npc_id, "", "npc", "");
        let npc_bal = db.ledger.person_balance(pid);
        let npc_person = db.people.get(pid);
        let unlocked: Vec<(usize, f64)> = live
            .choices
            .iter()
            .enumerate()
            .filter_map(|(i, c)| {
                if c.locked || (c.stone_cost > 0.0 && c.stone_cost > npc_bal) {
                    return None;
                }
                let bias = 1.0
                    + c.tags
                        .iter()
                        .filter(|t| {
                            npc_person.is_some_and(|p| crate::story_facts::person_has_trait(p, t))
                        })
                        .count() as f64;
                Some((i, bias))
            })
            .collect();
        if unlocked.is_empty() {
            crate::events::binding::rollback_bind(db, &bound);
            continue;
        }
        let uw: Vec<f64> = unlocked.iter().map(|(_, w)| *w).collect();
        let ch_pos =
            crate::events::gates::weighted_index(&uw, f64::from(lrng.randf())).unwrap_or(0);
        let ch_idx = unlocked[ch_pos].0;
        let out = crate::events::resolver::resolve_choice_with_gd(
            db,
            Some(&story_rules.facts.rules),
            &mut lrng,
            &live,
            ch_idx,
            ctx.year,
            ctx.abs_season,
        );
        if !out.ok {
            crate::events::binding::rollback_bind(db, &bound);
            continue;
        }
        for sid in &out.start_stories {
            if engine
                .templates
                .get_story(sid)
                .is_some_and(|s| s.npc_capable)
            {
                let mut scopes = OrdMap::new();
                let anchor_ck = engine
                    .templates
                    .get_story(sid)
                    .and_then(|s| s.scope_specs.get("other"))
                    .and_then(|v| {
                        (v.get("mode").and_then(Value::as_str) == Some("cast_key"))
                            .then(|| v.get("key").and_then(Value::as_str))
                            .flatten()
                    });
                let npc_matches_ck = anchor_ck.is_none_or(|want| {
                    crate::events::materialize::person_by_str(db, &npc_id)
                        .and_then(|p| p.cast_key.as_deref())
                        == Some(want)
                });
                if !npc_id.is_empty() && npc_matches_ck {
                    scopes.insert("other".to_owned(), npc_id.clone());
                }
                let mut warnings = Vec::new();
                let _ = crate::events::engine::EventEngine::start_story_ref(
                    &engine.templates,
                    &engine.config,
                    &mut warnings,
                    db,
                    &crate::events::stories::StartStoryRequest {
                        story_id: sid,
                        root_id: &pid_str,
                        scopes: &scopes,
                        is_quest: false,
                        year: ctx.year,
                        season: ctx.season,
                        abs_season: ctx.abs_season,
                    },
                );
            }
        }
        crate::events::gates::mark_template_fired(db, chosen, &pid_str, ctx.abs_season);
        if let Some(eid) = sim_core::EventId::from_u32(db.alloc_id("events")) {
            let other_name = if !npc_id.is_empty() {
                npc_id
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|id| db.people.get(id))
                    .map(|p| p.name.as_str())
                    .unwrap_or("")
            } else {
                ""
            };
            let mut live_en = live.clone();
            crate::events::l10n_overlay::localize_live_event_with_store(
                &mut live_en,
                &story_rules.l10n_overlays,
                "en",
            );
            let title_en = live_en.title.trim();
            let log_en = live_en.log.trim();
            let title_vi = live.title.trim();
            let log_vi = live.log.trim();
            let line_en = if !log_en.is_empty() {
                log_en.to_owned()
            } else if other_name.is_empty() {
                format!("{person_name} faced a minor turn of fortune: {title_en}.")
            } else {
                format!("{person_name} crossed paths with {other_name}: {title_en}.")
            };
            let line_vi = if !log_vi.is_empty() {
                log_vi.to_owned()
            } else if other_name.is_empty() {
                format!("{person_name} gặp phải cơ duyên: {title_vi}.")
            } else {
                format!("{person_name} chạm mặt {other_name}: {title_vi}.")
            };
            let mut tp = OrdMap::new();
            tp.insert("vi".to_owned(), Value::String(line_vi));
            tp.insert("en".to_owned(), Value::String(line_en.clone()));
            let l10n_dom = crate::events::l10n_overlay::event_l10n_domain_in_store(
                &live.source_domain,
                &chosen.id,
                &story_rules.l10n_overlays,
            )
            .unwrap_or("events_templates");
            let mut l10n_subs = serde_json::Map::new();
            for (k, v) in live.subs.iter() {
                l10n_subs.insert(k.clone(), Value::String(v.clone()));
            }
            let mut data_map = serde_json::Map::new();
            data_map.insert("template_id".to_owned(), Value::String(chosen.id.clone()));
            data_map.insert("l10n_domain".to_owned(), Value::String(l10n_dom.to_owned()));
            data_map.insert("l10n_id".to_owned(), Value::String(chosen.id.clone()));
            data_map.insert("l10n_field".to_owned(), Value::String("log".to_owned()));
            data_map.insert("l10n_subs".to_owned(), Value::Object(l10n_subs));
            let mut people = vec![Value::String(pid_str.clone())];
            if !npc_id.is_empty() {
                people.push(Value::String(npc_id));
            }
            db.upsert_event(
                eid,
                sim_data::EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("npc_event".to_owned()),
                    kind: Some(chosen.id.clone()),
                    text: line_en.clone(),
                    text_params: Some(tp),
                    news: Some(chosen.gates.newsworthy),
                    people,
                    data: Some(Value::Object(data_map)),
                    ..sim_data::EventRecord::default()
                },
            );
            event_ids.push(eid);
            if chosen.gates.newsworthy {
                news.push(sim_world::tick_ctx::NewsEntry {
                    category: "event".to_owned(),
                    text_markup: line_en,
                    entity_ids: vec![pid_str],
                });
            }
        }
    }
    (event_ids, news)
}
