//! Runtime EventEngine orchestrator implementing `S8_event_engine`.
//!
//! Enforces **Mutation Bug #4 (`64b8fa496`)**: follow-ups bound to a dead or missing `other`
//! NPC (unless `allow_dead_other` is explicitly `true`) are cancelled and removed in
//! `on_season_start`, `drain_queue`, and `check_hook_followups` before they can fire.

use serde_json::Value;
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, gmath};
use sim_data::{EventRecord, EventStoryRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

use crate::events::resolver::{ResolveOutcome, resolve_choice_with_gd};
pub use crate::events::stories::{
    EventEngineConfig, REALM_MATCHED_PULSE_WEIGHT_MULT, S8EventSeasonResult, StartStoryRequest,
    StoryStartResult,
};
use crate::events::stories::{EventTemplate, LiveEvent, TemplateLibrary, find_stage};
pub use crate::events::validator::{
    QueuedEvent, S8ClaimsPrepassResult, cleanup_stale_actor_claims, followup_other_id,
    is_followup_other_dead, load_queue, pid_is_alive, save_queue, tick_s8_claims_prepass,
};
/// Queue priority for due follow-ups and queued story stages (highest).
pub const PRIO_FOLLOWUP: i64 = 0;
/// Queue priority for raised game-moment hooks.
pub const PRIO_HOOK: i64 = 1;
/// Queue priority for seasonal pulse events (lowest).
pub const PRIO_PULSE: i64 = 2;
/// Minimum seclusion duration in seasons before a post-seclusion emergence beat may fire.
pub const POST_SECLUSION_MIN_SEASONS: i64 = 12;
/// Cooldown in seasons between post-seclusion emergence beats.
pub const POST_SECLUSION_COOLDOWN_SEASONS: i64 = 12;
/// Core event engine mirroring `event_engine.gd`.
#[derive(Debug, Clone)]
pub struct EventEngine {
    pub templates: TemplateLibrary,
    pub config: EventEngineConfig,
    pub busy: bool,
    pub last_warnings: Vec<String>,
}

impl EventEngine {
    /// Creates an [`EventEngine`] from a template library and config.
    #[must_use]
    pub fn new(templates: TemplateLibrary, config: EventEngineConfig) -> Self {
        Self {
            templates,
            config,
            busy: false,
            last_warnings: Vec::new(),
        }
    }

    /// Computes player seasonal pulse probability (Formulas A, `event_engine.gd:99-111`):
    /// `clamp(p_base + p_danger * danger + explore_bonus + b_cd, 0.0, 1.0)`.
    #[must_use]
    pub fn pulse_chance(
        &self,
        danger: f64,
        explore_bonus: f64,
        edge_on: bool,
        co_duyen_left: i64,
        at_bottleneck: bool,
        co_duyen_pct: f64,
    ) -> f64 {
        let mut b_cd = 0.0;
        if edge_on && co_duyen_left > 0 && at_bottleneck {
            b_cd = self.config.co_duyen_bottleneck_bonus * (1.0 + co_duyen_pct / 100.0).max(0.0);
        }
        gmath::clamp_f64(
            self.config.pulse_base + self.config.pulse_per_danger * danger + explore_bonus + b_cd,
            0.0,
            1.0,
        )
    }

    /// Computes realm-matched pulse weight multiplier (`3.0` when `1 <= tpl_realm_min <= player_realm`).
    #[must_use]
    pub fn pulse_realm_weight_multiplier(&self, tpl: &EventTemplate, player_realm: i64) -> f64 {
        if player_realm <= 0 {
            return 1.0;
        }
        let tpl_rmin = tpl
            .requires_realm_min
            .max(crate::events::conditions::scan_cond_realm_min(
                &tpl.conditions,
                false,
            ));
        if tpl_rmin >= 1 && tpl_rmin <= player_realm {
            self.config.realm_matched_pulse_weight_mult
        } else {
            1.0
        }
    }

    /// Runs start-of-season housekeeping: expires flags, cancels due follow-ups bound to dead NPCs
    /// (Mutation Bug #4), enqueues eligible follow-ups, and advances/expires active stories.
    pub fn on_season_start(
        &mut self,
        db: &mut WorldDb,
        root_id: &str,
        year: i32,
        season: u32,
        abs_season: i64,
    ) -> (Vec<String>, usize, usize) {
        crate::events::housekeeping::on_season_start_impl(
            self, db, root_id, year, season, abs_season,
        )
    }

    /// Checks and queues hook-triggered follow-ups, refusing dead bound NPCs.
    pub fn check_hook_followups(
        &mut self,
        db: &mut WorldDb,
        root_id: &str,
        hook_id: &str,
        place_id: &str,
        ctx: &TickCtx,
    ) -> usize {
        crate::events::housekeeping::check_hook_followups_impl(
            self, db, root_id, hook_id, place_id, ctx,
        )
    }

    /// Pops and materializes the highest-priority pending event for `root_id` from `event_meta["queue"]`.
    pub fn drain_queue(
        &mut self,
        db: &mut WorldDb,
        root_id: &str,
        year: i32,
        season: u32,
        abs_season: i64,
    ) -> Option<LiveEvent> {
        crate::events::engine_queue::drain_queue_impl(self, db, root_id, year, season, abs_season)
    }

    /// Resolves `choice_index` under the non-nesting `busy` guard, writes a chronicle row, and
    /// applies requested story transitions.
    pub fn resolve_event(
        &mut self,
        db: &mut WorldDb,
        rng: &mut GodotPcg32,
        event: &LiveEvent,
        choice_index: usize,
        ctx: &TickCtx,
    ) -> ResolveOutcome {
        self.resolve_event_with_gd(db, None, rng, event, choice_index, ctx)
    }

    /// Resolves `choice_index` passing optional `GameData` into `resolve_choice_with_gd`.
    pub fn resolve_event_with_gd(
        &mut self,
        db: &mut WorldDb,
        gd: Option<&sim_data::GameData>,
        rng: &mut GodotPcg32,
        event: &LiveEvent,
        choice_index: usize,
        ctx: &TickCtx,
    ) -> ResolveOutcome {
        let (year, season, abs_season) = (ctx.year, ctx.season, ctx.abs_season);
        self.busy = true;
        let out = resolve_choice_with_gd(db, gd, rng, event, choice_index, year, abs_season);
        if !out.blocked {
            let mut people = vec![Value::String(event.root_id.clone())];
            if !event.npc_id.is_empty() {
                people.push(Value::String(event.npc_id.clone()));
            }
            if !event.story_anchor_id.is_empty()
                && event.story_anchor_id != event.npc_id
                && event.story_anchor_id != event.root_id
            {
                people.push(Value::String(event.story_anchor_id.clone()));
            }
            let places = if event.place_id.is_empty() {
                Vec::new()
            } else {
                vec![Value::String(event.place_id.clone())]
            };
            if let Some(eid) = EventId::from_u32(db.alloc_id("events")) {
                let text = if event.log.is_empty() {
                    format!(
                        "{} — {}",
                        event.title,
                        if out.success { "ok" } else { "fail" }
                    )
                } else {
                    event.log.clone()
                };
                db.upsert_event(
                    eid,
                    EventRecord {
                        id: eid.to_string(),
                        year: i64::from(year),
                        season: i64::from(season),
                        event_type: Some("story".to_owned()),
                        kind: Some(event.source.clone()),
                        text,
                        news: Some(event.newsworthy),
                        people,
                        places,
                        ..EventRecord::default()
                    },
                );
            }
            for sid in &out.start_stories {
                if event.source == "npc"
                    && !self.templates.get_story(sid).is_some_and(|s| s.npc_capable)
                {
                    continue;
                }
                let mut scopes = OrdMap::new();
                let anchor_ck = self
                    .templates
                    .get_story(sid)
                    .and_then(|s| s.scope_specs.get("other"))
                    .and_then(|v| {
                        (v.get("mode").and_then(Value::as_str) == Some("cast_key"))
                            .then(|| v.get("key").and_then(Value::as_str))
                            .flatten()
                    });
                let npc_matches_ck = anchor_ck.is_none_or(|want| {
                    crate::events::materialize::person_by_str(db, &event.npc_id)
                        .and_then(|p| p.cast_key.as_deref())
                        == Some(want)
                });
                if !event.npc_id.is_empty() && npc_matches_ck {
                    scopes.insert("other".to_owned(), event.npc_id.clone());
                }
                let _ = self.start_story(
                    db,
                    &StartStoryRequest {
                        story_id: sid,
                        root_id: &event.root_id,
                        scopes: &scopes,
                        is_quest: false,
                        year,
                        season,
                        abs_season,
                    },
                );
            }
            if !event.story_instance_id.is_empty() {
                for next_stage in &out.advance_stages {
                    if self.advance_story(db, &event.story_instance_id, next_stage)
                        && let Some(r) = db.event_store.stories.get_mut(&event.story_instance_id)
                    {
                        r.extras.insert(
                            "stage_entered_season".to_owned(),
                            Value::Number(abs_season.into()),
                        );
                    }
                }
                if let Some(status) = out.end_story_status.as_deref() {
                    self.end_story(
                        db,
                        &event.story_instance_id,
                        status,
                        year,
                        season,
                        abs_season,
                    );
                } else if out.advance_stages.is_empty()
                    && let Some(srec) = db
                        .event_store
                        .stories
                        .get(&event.story_instance_id)
                        .cloned()
                    && srec.status == "active"
                    && !srec.is_quest
                    && let Some(st_def) = self.templates.get_story(&srec.story_id).cloned()
                    && let Some(stg) = find_stage(&st_def, &event.story_stage)
                    && !stg.end_status.is_empty()
                {
                    self.end_story(db, &srec.id, &stg.end_status, year, season, abs_season);
                }
            }
        }
        self.busy = false;
        out
    }

    /// Starts a new story arc instance without cloning [`EventEngine`] (shared with NPC loop).
    pub(super) fn start_story_ref(
        templates: &TemplateLibrary,
        config: &EventEngineConfig,
        warnings: &mut Vec<String>,
        db: &mut WorldDb,
        req: &StartStoryRequest<'_>,
    ) -> StoryStartResult {
        let st_def = if req.is_quest {
            None
        } else {
            let Some(def) = templates.get_story(req.story_id).cloned() else {
                warnings.push(format!("unknown story '{}'", req.story_id));
                return StoryStartResult {
                    ok: false,
                    instance_id: String::new(),
                    reason: "unknown_story".to_owned(),
                };
            };
            Some(def)
        };
        if let Some(def) = st_def.as_ref()
            && def.once_per_world
            && db
                .event_store
                .stories
                .values()
                .any(|s| s.story_id == req.story_id)
        {
            return StoryStartResult {
                ok: false,
                instance_id: String::new(),
                reason: "once_per_world".to_owned(),
            };
        }
        let is_player = req
            .root_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| db.people.get(pid))
            .is_some_and(|p| p.is_player);
        let max_st = if is_player {
            config.stories_active_max_player
        } else {
            config.stories_active_max_npc
        };
        if let Some(def) = st_def.as_ref() {
            let active: Vec<EventStoryRecord> = db
                .event_store
                .active_stories()
                .into_iter()
                .filter(|s| s.root_id == req.root_id && !s.is_quest)
                .cloned()
                .collect();
            if active.len() >= max_st {
                if !def.priority {
                    return StoryStartResult {
                        ok: false,
                        instance_id: String::new(),
                        reason: "story_cap_full".to_owned(),
                    };
                }
                let Some(victim) = active.iter().find(|s| !s.priority) else {
                    return StoryStartResult {
                        ok: false,
                        instance_id: String::new(),
                        reason: "all_priority".to_owned(),
                    };
                };
                Self::end_story_ref(
                    templates,
                    db,
                    &victim.id,
                    "timed_out",
                    req.year,
                    req.season,
                    req.abs_season,
                );
            }
        }
        let raw_id = db.alloc_id("event_stories");
        let inst_id = format!("a{raw_id}");
        let scope_map = crate::events::story_helpers::resolve_story_scopes(
            db,
            st_def.as_ref(),
            req.scopes,
            req.root_id,
        );
        let variables =
            crate::events::story_helpers::seed_story_vars(db, st_def.as_ref(), &inst_id);
        let first_stage = st_def
            .as_ref()
            .and_then(|d| d.stages.first())
            .map_or_else(|| "stage_0".to_owned(), |s| s.id.clone());
        let facts = &crate::data_cache::story_data().facts;
        let def_mult = st_def.as_ref().map_or(0.0, |d| d.budget_mult);
        let budget_mult = if def_mult > 0.0 {
            def_mult
        } else {
            facts.budget_number("chain_budgets", "m_story_max", 3.0)
        };
        let def_items = st_def.as_ref().map_or(0, |d| d.items_max);
        let items_max = if def_items > 0 {
            def_items
        } else {
            facts.budget_number("chain_budgets", "story_items_max", 4.0) as i64
        };
        let mut extras = OrdMap::new();
        extras.insert("budget_mult".to_owned(), serde_json::json!(budget_mult));
        extras.insert("items_max".to_owned(), serde_json::json!(items_max));
        extras.insert("stones_granted".to_owned(), serde_json::json!(0.0));
        extras.insert("items_granted".to_owned(), serde_json::json!(0));
        let rec = EventStoryRecord {
            id: inst_id.clone(),
            story_id: req.story_id.to_owned(),
            name: st_def
                .as_ref()
                .map_or_else(|| req.story_id.to_owned(), |d| d.name.clone()),
            root_id: req.root_id.to_owned(),
            status: "active".to_owned(),
            is_quest: req.is_quest,
            priority: st_def.as_ref().is_some_and(|d| d.priority),
            stage: first_stage,
            stage_fired: String::new(),
            started_season: req.abs_season,
            ended_season: None,
            timeout_seasons: st_def.as_ref().map_or(0, |d| d.timeout_seasons),
            chain_id: format!("ch_{raw_id}"),
            scopes: Value::Object(scope_map),
            variables,
            extras,
        };
        db.event_store.stories.insert(inst_id.clone(), rec);
        StoryStartResult {
            ok: true,
            instance_id: inst_id,
            reason: String::new(),
        }
    }

    /// Starts a new story arc instance honoring `once_per_world`, active caps, and priority displacement.
    pub fn start_story(
        &mut self,
        db: &mut WorldDb,
        req: &StartStoryRequest<'_>,
    ) -> StoryStartResult {
        Self::start_story_ref(
            &self.templates,
            &self.config,
            &mut self.last_warnings,
            db,
            req,
        )
    }

    /// Moves an active story instance to `next_stage`, clearing `stage_fired`.
    pub fn advance_story(&mut self, db: &mut WorldDb, instance_id: &str, next_stage: &str) -> bool {
        let Some((status, story_id)) = db
            .event_store
            .stories
            .get(&instance_id.to_owned())
            .map(|r| (r.status.clone(), r.story_id.clone()))
        else {
            return false;
        };
        if status != "active" {
            return false;
        }
        if let Some(def) = self.templates.get_story(&story_id)
            && !def.stages.is_empty()
            && find_stage(def, next_stage).is_none()
        {
            return false;
        }
        let Some(rec) = db.event_store.stories.get_mut(&instance_id.to_owned()) else {
            return false;
        };
        rec.stage = next_stage.to_owned();
        rec.stage_fired.clear();
        true
    }

    /// Ends a story instance with `status` (`"done"`, `"failed"`, `"timed_out"`) and logs an event.
    pub fn end_story(
        &mut self,
        db: &mut WorldDb,
        instance_id: &str,
        status: &str,
        year: i32,
        season: u32,
        abs_season: i64,
    ) -> Option<EventId> {
        Self::end_story_ref(
            &self.templates,
            db,
            instance_id,
            status,
            year,
            season,
            abs_season,
        )
    }

    fn end_story_ref(
        templates: &TemplateLibrary,
        db: &mut WorldDb,
        instance_id: &str,
        status: &str,
        year: i32,
        season: u32,
        abs_season: i64,
    ) -> Option<EventId> {
        let (story_id, story_name, root_id, other_id) = {
            let rec = db.event_store.stories.get_mut(&instance_id.to_owned())?;
            rec.status = status.to_owned();
            rec.ended_season = Some(abs_season);
            let other = rec
                .scopes
                .get("other")
                .and_then(Value::as_str)
                .unwrap_or("")
                .to_owned();
            (
                rec.story_id.clone(),
                rec.name.clone(),
                rec.root_id.clone(),
                other,
            )
        };
        let text = crate::events::story_helpers::render_story_end_log(
            db,
            templates.get_story(&story_id),
            &story_name,
            &root_id,
            status,
        );
        let eid = EventId::from_u32(db.alloc_id("events"))?;
        let mut people = vec![Value::String(root_id.clone())];
        if !other_id.is_empty() && other_id != root_id {
            people.push(Value::String(other_id));
        }
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("story_end".to_owned()),
                kind: Some(status.to_owned()),
                text,
                people,
                ..EventRecord::default()
            },
        );
        Some(eid)
    }

    pub(super) fn enqueue_item(&self, db: &mut WorldDb, item: QueuedEvent) {
        crate::events::engine_queue::enqueue_item_impl(db, item);
    }
}

/// Pipeline hook `S8_event_engine`: re-exported from [`crate::events::pulse`].
pub use crate::events::pulse::tick_s8_event_engine;
