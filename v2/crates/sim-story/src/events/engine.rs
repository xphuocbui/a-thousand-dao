//! Runtime EventEngine orchestrator implementing `S8_event_engine`.
//!
//! Enforces **Mutation Bug #4 (`64b8fa496`)**: follow-ups bound to a dead or missing `other`
//! NPC (unless `allow_dead_other` is explicitly `true`) are cancelled and removed in
//! `on_season_start`, `drain_queue`, and `check_hook_followups` before they can fire.

use serde_json::Value;
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, gmath};
use sim_data::{EventFollowupRecord, EventRecord, EventStoryRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::TickCtx;

use crate::events::conditions::{evaluate_condition, has_flag_active, scan_cond_realm_min};
use crate::events::resolver::{ResolveOutcome, resolve_choice_with_gd};
pub use crate::events::stories::{
    EventEngineConfig, REALM_MATCHED_PULSE_WEIGHT_MULT, S8EventSeasonResult, StartStoryRequest,
    StoryStartResult,
};
use crate::events::stories::{
    EventTemplate, LiveEvent, TemplateLibrary, build_env, can_pair_dao_lu, count_season_events,
    find_stage, materialize_event, template_offers_dao_lu,
};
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
            .max(scan_cond_realm_min(&tpl.conditions, false));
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
        self.last_warnings.clear();
        db.event_store.expire_flags(abs_season);
        let mut lines = Vec::new();
        let mut dead_cancelled = 0usize;
        let mut stories_closed = 0usize;

        let due_list: Vec<EventFollowupRecord> = db
            .event_store
            .followups
            .values()
            .filter(|fu| fu.root_id == root_id && fu.hook.is_empty() && fu.due_season <= abs_season)
            .cloned()
            .collect();

        for fu in due_list {
            let wait_s = if fu.wait_seasons > 0 {
                fu.wait_seasons
            } else {
                self.config.default_wait_seasons
            };
            if (abs_season - fu.due_season) >= wait_s {
                db.event_store.remove_followup(&fu.id);
                lines.push(format!(
                    "Follow-up '{}' expired after waiting {wait_s} seasons.",
                    fu.event_id
                ));
                continue;
            }
            let Some(tpl) = self.templates.get_event(&fu.event_id) else {
                db.event_store.remove_followup(&fu.id);
                continue;
            };
            if is_followup_other_dead(db, &fu, tpl.allow_dead_other) {
                db.event_store.remove_followup(&fu.id);
                dead_cancelled += 1;
                lines.push(format!(
                    "Follow-up '{}' cancelled because the bound character died.",
                    fu.event_id
                ));
                continue;
            }
            let env = build_env(
                db,
                root_id,
                &followup_other_id(&fu),
                None,
                year,
                season,
                abs_season,
            );
            if !evaluate_condition(&tpl.conditions, &env, db) {
                continue;
            }
            self.enqueue_item(
                db,
                QueuedEvent {
                    priority: PRIO_FOLLOWUP,
                    kind: "followup".to_owned(),
                    followup_id: fu.id,
                    story_instance_id: String::new(),
                    hook_id: String::new(),
                    event_id: fu.event_id,
                    scheduled_at: fu.scheduled_at,
                    year,
                    season,
                },
            );
        }

        let active: Vec<EventStoryRecord> = db
            .event_store
            .active_stories()
            .into_iter()
            .filter(|s| s.root_id == root_id && !s.is_quest)
            .cloned()
            .collect();

        for srec in active {
            let Some(st_def) = self.templates.get_story(&srec.story_id).cloned() else {
                continue;
            };
            let failed_flag = st_def.fail_flags.iter().any(|ff| {
                has_flag_active(db, root_id, ff, abs_season)
                    || has_flag_active(db, &srec.id, ff, abs_season)
                    || has_flag_active(db, "world", ff, abs_season)
            });
            if failed_flag {
                self.end_story(db, &srec.id, "failed", year, season, abs_season);
                stories_closed += 1;
                lines.push(format!("Story '{}' failed.", srec.name));
                continue;
            }
            let mut scope_dead = false;
            for req_sc in &st_def.required_living_scopes {
                let sc_pid = srec
                    .scopes
                    .get(req_sc)
                    .and_then(Value::as_str)
                    .unwrap_or("");
                if !sc_pid.is_empty() && !pid_is_alive(db, sc_pid) {
                    if let Some(death_stage) = st_def.on_scope_death.get(req_sc)
                        && !death_stage.is_empty()
                    {
                        self.advance_story(db, &srec.id, death_stage);
                    } else {
                        self.end_story(db, &srec.id, "failed", year, season, abs_season);
                        stories_closed += 1;
                        lines.push(format!("Story '{}' failed after scope death.", srec.name));
                        scope_dead = true;
                    }
                    break;
                }
            }
            if scope_dead {
                continue;
            }
            let timeout_s = if srec.timeout_seasons > 0 {
                srec.timeout_seasons
            } else {
                st_def.timeout_seasons
            };
            if timeout_s > 0 && (abs_season - srec.started_season) >= timeout_s {
                self.end_story(db, &srec.id, "timed_out", year, season, abs_season);
                stories_closed += 1;
                lines.push(format!("Story '{}' timed out.", srec.name));
                continue;
            }
            if srec.stage.is_empty() || srec.stage_fired == srec.stage {
                continue;
            }
            let Some(stg) = find_stage(&st_def, &srec.stage) else {
                continue;
            };
            if stg.event_id.is_empty() {
                continue;
            }
            let other_id = srec
                .scopes
                .get("other")
                .and_then(Value::as_str)
                .unwrap_or("");
            let env = build_env(
                db,
                root_id,
                other_id,
                Some(&srec.id),
                year,
                season,
                abs_season,
            );
            if !evaluate_condition(&stg.conditions, &env, db) {
                continue;
            }
            self.enqueue_item(
                db,
                QueuedEvent {
                    priority: PRIO_FOLLOWUP,
                    kind: "story".to_owned(),
                    followup_id: String::new(),
                    story_instance_id: srec.id,
                    hook_id: String::new(),
                    event_id: stg.event_id.clone(),
                    scheduled_at: srec.started_season,
                    year,
                    season,
                },
            );
        }
        (lines, dead_cancelled, stories_closed)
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
        let year = ctx.year;
        let season = ctx.season;
        let abs_season = ctx.abs_season;
        let candidates: Vec<EventFollowupRecord> = db
            .event_store
            .followups
            .values()
            .filter(|fu| fu.root_id == root_id && fu.hook == hook_id)
            .cloned()
            .collect();
        let mut queued = 0usize;
        for fu in candidates {
            if !fu.hook_place_id.is_empty() && fu.hook_place_id != place_id {
                continue;
            }
            let Some(tpl) = self.templates.get_event(&fu.event_id) else {
                db.event_store.remove_followup(&fu.id);
                continue;
            };
            if is_followup_other_dead(db, &fu, tpl.allow_dead_other) {
                db.event_store.remove_followup(&fu.id);
                continue;
            }
            let env = build_env(
                db,
                root_id,
                &followup_other_id(&fu),
                None,
                year,
                season,
                abs_season,
            );
            if !evaluate_condition(&tpl.conditions, &env, db) {
                continue;
            }
            self.enqueue_item(
                db,
                QueuedEvent {
                    priority: PRIO_FOLLOWUP,
                    kind: "followup".to_owned(),
                    followup_id: fu.id,
                    story_instance_id: String::new(),
                    hook_id: hook_id.to_owned(),
                    event_id: fu.event_id,
                    scheduled_at: fu.scheduled_at,
                    year,
                    season,
                },
            );
            queued += 1;
        }
        queued
    }

    /// Pops and materializes the highest-priority pending event from `event_meta["queue"]`.
    pub fn drain_queue(
        &mut self,
        db: &mut WorldDb,
        root_id: &str,
        year: i32,
        season: u32,
        abs_season: i64,
    ) -> Option<LiveEvent> {
        let _ = abs_season;
        if self.busy {
            return None;
        }
        let mut items = load_queue(db);
        if items.is_empty() {
            return None;
        }
        items.sort_by(|a, b| {
            a.priority
                .cmp(&b.priority)
                .then_with(|| a.scheduled_at.cmp(&b.scheduled_at))
                .then_with(|| a.event_id.cmp(&b.event_id))
        });
        if count_season_events(db, root_id, year, season)
            >= self.config.player_events_per_season_max
        {
            save_queue(db, &[]);
            return None;
        }
        while !items.is_empty() {
            let entry = items.remove(0);
            save_queue(db, &items);
            match entry.kind.as_str() {
                "followup" => {
                    let Some(fu) = db.event_store.followups.get(&entry.followup_id).cloned() else {
                        continue;
                    };
                    let Some(tpl) = self.templates.get_event(&fu.event_id).cloned() else {
                        db.event_store.remove_followup(&fu.id);
                        continue;
                    };
                    if is_followup_other_dead(db, &fu, tpl.allow_dead_other) {
                        db.event_store.remove_followup(&fu.id);
                        continue;
                    }
                    let other_id = followup_other_id(&fu);
                    if template_offers_dao_lu(&tpl) && !can_pair_dao_lu(db, root_id, &other_id) {
                        db.event_store.remove_followup(&fu.id);
                        continue;
                    }
                    let ev = materialize_event(db, &tpl, root_id, &other_id, "", "followup", "");
                    db.event_store.remove_followup(&fu.id);
                    return Some(ev);
                }
                "story" => {
                    let Some(mut srec) = db
                        .event_store
                        .stories
                        .get(&entry.story_instance_id)
                        .cloned()
                    else {
                        continue;
                    };
                    if srec.status != "active" {
                        continue;
                    }
                    let Some(tpl) = self.templates.get_event(&entry.event_id).cloned() else {
                        continue;
                    };
                    let other_id = srec
                        .scopes
                        .get("other")
                        .and_then(Value::as_str)
                        .unwrap_or("")
                        .to_owned();
                    let ev = materialize_event(
                        db,
                        &tpl,
                        &srec.root_id,
                        &other_id,
                        &srec.id,
                        "story",
                        &srec.stage,
                    );
                    srec.stage_fired = srec.stage.clone();
                    db.event_store.stories.insert(srec.id.clone(), srec);
                    return Some(ev);
                }
                _ => {
                    let Some(tpl) = self.templates.get_event(&entry.event_id).cloned() else {
                        continue;
                    };
                    return Some(materialize_event(
                        db,
                        &tpl,
                        root_id,
                        "",
                        "",
                        &entry.kind,
                        &entry.hook_id,
                    ));
                }
            }
        }
        None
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
                        news: Some(true),
                        people,
                        places,
                        ..EventRecord::default()
                    },
                );
            }
            for sid in &out.start_stories {
                let mut scopes = OrdMap::new();
                if !event.npc_id.is_empty() {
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
                    self.advance_story(db, &event.story_instance_id, next_stage);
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
                } else if let Some(srec) = db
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

    /// Starts a new story arc instance honoring `once_per_world`, active caps, and priority displacement.
    pub fn start_story(
        &mut self,
        db: &mut WorldDb,
        req: &StartStoryRequest<'_>,
    ) -> StoryStartResult {
        let st_def = if req.is_quest {
            None
        } else {
            let Some(def) = self.templates.get_story(req.story_id).cloned() else {
                self.last_warnings
                    .push(format!("unknown story '{}'", req.story_id));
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
            self.config.stories_active_max_player
        } else {
            self.config.stories_active_max_npc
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
                self.end_story(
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
        let mut scope_map = serde_json::Map::new();
        for (k, v) in req.scopes.iter() {
            scope_map.insert(k.clone(), Value::String(v.clone()));
        }
        let first_stage = st_def
            .as_ref()
            .and_then(|d| d.stages.first())
            .map_or_else(|| "stage_0".to_owned(), |s| s.id.clone());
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
            variables: Value::Object(serde_json::Map::new()),
            extras: OrdMap::new(),
        };
        db.event_store.stories.insert(inst_id.clone(), rec);
        StoryStartResult {
            ok: true,
            instance_id: inst_id,
            reason: String::new(),
        }
    }

    /// Moves an active story instance to `next_stage`, clearing `stage_fired`.
    pub fn advance_story(&mut self, db: &mut WorldDb, instance_id: &str, next_stage: &str) -> bool {
        let Some(rec) = db.event_store.stories.get_mut(&instance_id.to_owned()) else {
            return false;
        };
        if rec.status != "active" {
            return false;
        }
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
        let rec = db.event_store.stories.get_mut(&instance_id.to_owned())?;
        rec.status = status.to_owned();
        rec.ended_season = Some(abs_season);
        let story_name = rec.name.clone();
        let root_id = rec.root_id.clone();
        let eid = EventId::from_u32(db.alloc_id("events"))?;
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("story_end".to_owned()),
                kind: Some(status.to_owned()),
                text: format!("{story_name} ({status})"),
                people: vec![Value::String(root_id)],
                ..EventRecord::default()
            },
        );
        Some(eid)
    }

    fn enqueue_item(&self, db: &mut WorldDb, item: QueuedEvent) {
        let mut q = load_queue(db);
        let dup = q.iter().any(|existing| {
            existing.kind == item.kind
                && existing.followup_id == item.followup_id
                && existing.story_instance_id == item.story_instance_id
                && existing.event_id == item.event_id
        });
        if !dup {
            q.push(item);
            save_queue(db, &q);
        }
    }
}

/// Pipeline hook `S8_event_engine`: runs follow-up/story housekeeping and NPC pulse rolls.
pub fn tick_s8_event_engine(
    db: &mut WorldDb,
    engine: &mut EventEngine,
    rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
) -> S8EventSeasonResult {
    let mut res = S8EventSeasonResult::default();
    let mut seen = OrdMap::<String, ()>::new();
    for fu in db.event_store.followups.values() {
        if !fu.root_id.is_empty() {
            seen.insert(fu.root_id.clone(), ());
        }
    }
    for st in db.event_store.active_stories() {
        if !st.root_id.is_empty() && !st.is_quest {
            seen.insert(st.root_id.clone(), ());
        }
    }
    let mut root_ids: Vec<String> = seen.keys().cloned().collect();
    root_ids.sort();
    for root_id in root_ids {
        let (_, dead_c, closed_c) =
            engine.on_season_start(db, &root_id, ctx.year, ctx.season, ctx.abs_season);
        res.dead_followups_cancelled += dead_c;
        res.stories_closed += closed_c;
    }
    if let Some(player_id) = ctx.player_id
        && !ctx.observer_only
    {
        let already = seen.contains_key(&player_id.to_string());
        let (dc, cc) =
            crate::events::pulse::deliver_player_event(db, engine, player_id, rng, ctx, already);
        res.dead_followups_cancelled += dc;
        res.stories_closed += cc;
    }
    let (eids, entries) = crate::events::validator::roll_npc_events(db, engine, rng, ctx);
    res.event_ids.extend(eids);
    ctx.news.extend(entries);
    res
}
