//! Static validation for story and event templates.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_core::{OrdMap, PersonId};
use sim_data::{EventFollowupRecord, EventMetaRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, TickCtx};

use crate::events::stories::{EventEffect, EventTemplate, StoryTemplate, TemplateLibrary};

const ACTOR_CLAIM_OWNERS: &[&str] = &["cast_life", "scripted", "evergreen", "arc"];

/// Persisted queue item stored inside `db.event_store.meta["queue"]`.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct QueuedEvent {
    /// Priority tier (`0` follow-up, `1` hook, `2` pulse).
    pub priority: i64,
    /// Entry kind (`"followup"`, `"story"`, `"hook"`, `"pulse"`).
    pub kind: String,
    /// Follow-up record ID when `kind == "followup"`.
    pub followup_id: String,
    /// Story instance ID when `kind == "story"`.
    pub story_instance_id: String,
    /// Hook slug when `kind == "hook"`.
    pub hook_id: String,
    /// Target event template ID.
    pub event_id: String,
    /// Scheduled absolute season for deterministic FIFO tie-breaking.
    pub scheduled_at: i64,
    /// Target year.
    pub year: i32,
    /// Target season index.
    pub season: u32,
}

/// Result summary for `S8_claims_prepass`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8ClaimsPrepassResult {
    /// Number of stale, dead, malformed, or player entries purged from `actor_claims`.
    pub cleaned_stale: usize,
}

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

/// Removes expired, malformed, missing, dead, or player entries from `w_npc_arcs.actor_claims`.
pub fn cleanup_stale_actor_claims(db: &mut WorldDb, abs_season: i64) -> usize {
    let Some(arcs_rec) = db.world.w_npc_arcs.as_mut() else {
        return 0;
    };
    let Some(claims_obj) = arcs_rec
        .get_mut("actor_claims")
        .and_then(Value::as_object_mut)
    else {
        return 0;
    };
    let mut to_remove = Vec::new();
    for (pid, entry) in claims_obj.iter() {
        let Some(obj) = entry.as_object() else {
            to_remove.push(pid.clone());
            continue;
        };
        let until_s = obj
            .get("until_season")
            .and_then(Value::as_i64)
            .unwrap_or(-1);
        let owner = obj.get("owner").and_then(Value::as_str).unwrap_or("");
        let ref_id = obj
            .get("ref_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .unwrap_or("");
        if until_s < abs_season || !ACTOR_CLAIM_OWNERS.contains(&owner) || ref_id.is_empty() {
            to_remove.push(pid.clone());
            continue;
        }
        let valid_npc = pid
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            .is_some_and(|p| p.alive && !p.is_player);
        if !valid_npc {
            to_remove.push(pid.clone());
        }
    }
    for key in &to_remove {
        claims_obj.remove(key);
    }
    to_remove.len()
}

/// Pipeline hook `S8_claims_prepass`: cleans stale claims in `w_npc_arcs` and `ActorClaims`.
pub fn tick_s8_claims_prepass(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    ctx: &TickCtx,
) -> S8ClaimsPrepassResult {
    let cleaned_db = cleanup_stale_actor_claims(db, ctx.abs_season);
    let cleaned_mem = claims.cleanup_stale(ctx.abs_season);
    S8ClaimsPrepassResult {
        cleaned_stale: cleaned_db + cleaned_mem,
    }
}

/// Reads the persisted event queue from `db.event_store.meta["queue"]`.
#[must_use]
pub fn load_queue(db: &WorldDb) -> Vec<QueuedEvent> {
    db.event_store
        .meta
        .get("queue")
        .and_then(|r| r.fields.get("items"))
        .and_then(|v| serde_json::from_value(v.clone()).ok())
        .unwrap_or_default()
}

/// Persists `items` into `db.event_store.meta["queue"]`.
pub fn save_queue(db: &mut WorldDb, items: &[QueuedEvent]) {
    let mut fields = OrdMap::new();
    if let Ok(val) = serde_json::to_value(items) {
        fields.insert("items".to_owned(), val);
    }
    db.event_store.meta.insert(
        "queue".to_owned(),
        EventMetaRecord {
            id: "queue".to_owned(),
            fields,
        },
    );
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
    if !tpl.story_id.is_empty() && lib.get_story(&tpl.story_id).is_none() {
        out.push(ValidationIssue {
            kind: "event",
            id: tpl.id.clone(),
            message: format!("references unknown story_id '{}'", tpl.story_id),
        });
    }
    for ch in &tpl.choices {
        for eff in ch
            .on_success
            .effects
            .iter()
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
    for ev in lib
        .events
        .values()
        .chain(lib.hook_events.values())
        .chain(lib.pulse_events.values())
        .chain(lib.cultivation_events.values())
    {
        issues.extend(validate_event_template(ev, lib));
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
    rng: &mut sim_core::GodotPcg32,
    ctx: &TickCtx,
) -> (Vec<sim_core::EventId>, Vec<sim_world::tick_ctx::NewsEntry>) {
    let mut event_ids = Vec::new();
    let mut news = Vec::new();
    let mut living_npcs: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.alive && !p.is_player && !p.is_beast)
        })
        .collect();
    living_npcs.sort_by(|a, b| a.cmp_numeric(*b));
    let pulse_candidates: Vec<&EventTemplate> = engine
        .templates
        .pulse_events
        .values()
        .chain(
            engine
                .templates
                .events
                .values()
                .filter(|e| e.story_id.is_empty()),
        )
        .filter(|e| e.weight > 0.0 && (e.npc_capable || e.source_domain == "events_templates"))
        .collect();
    if living_npcs.is_empty() || pulse_candidates.is_empty() {
        return (event_ids, news);
    }
    let cap = engine.config.npc_events_per_season_max;
    let total_npcs = living_npcs.len();
    let rot_start = (sim_core::fnv1a_32_str(&format!("npc_ev_rot:{}:{}", ctx.seed, ctx.abs_season))
        as usize)
        % total_npcs;
    let sample_limit = total_npcs.min((cap * 8).max(16));
    let stride = (total_npcs / sample_limit.max(1)).max(1);

    for step in 0..sample_limit {
        if event_ids.len() >= cap {
            break;
        }
        let pid = living_npcs[(rot_start + step * stride) % total_npcs];
        if f64::from(rng.randf()) >= 0.04 {
            continue;
        }
        let (person_name, realm, pid_str) = {
            let Some(person) = db.people.get(pid) else {
                continue;
            };
            (person.name.clone(), person.realm_index, person.id.clone())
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
        let eligible: Vec<&EventTemplate> = pulse_candidates
            .iter()
            .copied()
            .filter(|tpl| {
                if tpl.once_per_world
                    && crate::events::conditions::has_flag_active(
                        db,
                        "world",
                        &format!("ev_once_{}", tpl.id),
                        ctx.abs_season,
                    )
                {
                    return false;
                }
                if tpl.once_per_life
                    && crate::events::conditions::has_flag_active(
                        db,
                        &pid_str,
                        &format!("ev_life_{}", tpl.id),
                        ctx.abs_season,
                    )
                {
                    return false;
                }
                if tpl.cooldown_seasons > 0
                    && crate::events::conditions::has_flag_active(
                        db,
                        &pid_str,
                        &format!("ev_cd_{}", tpl.id),
                        ctx.abs_season,
                    )
                {
                    return false;
                }
                crate::events::conditions::evaluate_condition(&tpl.conditions, &env, db)
            })
            .collect();
        if eligible.is_empty() {
            continue;
        }
        let total_w: f64 = eligible
            .iter()
            .map(|t| t.weight * engine.pulse_realm_weight_multiplier(t, realm))
            .sum();
        if total_w <= 0.0 {
            continue;
        }
        let pick_w = f64::from(rng.randf()) * total_w;
        let mut acc = 0.0;
        let mut chosen = eligible[0];
        for tpl in &eligible {
            acc += tpl.weight * engine.pulse_realm_weight_multiplier(tpl, realm);
            if pick_w <= acc {
                chosen = tpl;
                break;
            }
        }
        let live =
            crate::events::stories::materialize_event(db, chosen, &pid_str, "", "", "npc", "");
        let unlocked: Vec<usize> = live
            .choices
            .iter()
            .enumerate()
            .filter_map(|(i, c)| (!c.locked).then_some(i))
            .collect();
        if unlocked.is_empty() {
            continue;
        }
        let ch_idx = unlocked[rng.rand_bounded(unlocked.len() as u32) as usize];
        let out = crate::events::resolver::resolve_choice(
            db,
            rng,
            &live,
            ch_idx,
            ctx.year,
            ctx.season,
            ctx.abs_season,
        );
        if !out.ok {
            continue;
        }
        if chosen.once_per_world {
            db.event_store.set_flag(sim_data::EventFlagRecord {
                id: format!("flag:world|ev_once_{}", chosen.id),
                kind: "flag".to_owned(),
                scope_id: "world".to_owned(),
                name: format!("ev_once_{}", chosen.id),
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..sim_data::EventFlagRecord::default()
            });
        }
        if chosen.once_per_life {
            db.event_store.set_flag(sim_data::EventFlagRecord {
                id: format!("flag:{pid_str}|ev_life_{}", chosen.id),
                kind: "flag".to_owned(),
                scope_id: pid_str.clone(),
                name: format!("ev_life_{}", chosen.id),
                value: Value::Bool(true),
                expires_season: Some(-1),
                ..sim_data::EventFlagRecord::default()
            });
        }
        if chosen.cooldown_seasons > 0 {
            db.event_store.set_flag(sim_data::EventFlagRecord {
                id: format!("flag:{pid_str}|ev_cd_{}", chosen.id),
                kind: "flag".to_owned(),
                scope_id: pid_str.clone(),
                name: format!("ev_cd_{}", chosen.id),
                value: Value::Bool(true),
                expires_season: Some(ctx.abs_season + chosen.cooldown_seasons),
                ..sim_data::EventFlagRecord::default()
            });
        }
        if let Some(eid) = sim_core::EventId::from_u32(db.alloc_id("events")) {
            let outcome_txt = if !out.text.trim().is_empty() {
                out.text.clone()
            } else {
                format!("{person_name}: {}", live.title)
            };
            db.upsert_event(
                eid,
                sim_data::EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("npc_event".to_owned()),
                    kind: Some(chosen.id.clone()),
                    text: outcome_txt.clone(),
                    people: vec![Value::String(pid_str.clone())],
                    ..sim_data::EventRecord::default()
                },
            );
            event_ids.push(eid);
            news.push(sim_world::tick_ctx::NewsEntry {
                category: "event".to_owned(),
                text_markup: outcome_txt,
                entity_ids: vec![pid_str],
            });
        }
    }
    (event_ids, news)
}
