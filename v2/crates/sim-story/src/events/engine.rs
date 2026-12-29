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
                let rec = build_resolved_event_record(
                    eid,
                    event,
                    gd,
                    out.success,
                    (year, season),
                    people,
                    places,
                );
                db.upsert_event(eid, rec);
            }
            let root_dead = out.root_lethal
                || event
                    .root_id
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|id| db.people.get(id))
                    .is_some_and(|p| !p.alive);
            if !root_dead {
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
            }
            if !event.story_instance_id.is_empty() {
                if out.free_exit && out.advance_stages.is_empty() && out.end_story_status.is_none()
                {
                    if let Some(r) = db.event_store.stories.get_mut(&event.story_instance_id) {
                        r.stage_fired.clear();
                    }
                } else {
                    if !root_dead {
                        for next_stage in &out.advance_stages {
                            if self.advance_story(db, &event.story_instance_id, next_stage)
                                && let Some(r) =
                                    db.event_store.stories.get_mut(&event.story_instance_id)
                            {
                                r.extras.insert(
                                    "stage_entered_season".to_owned(),
                                    Value::Number(abs_season.into()),
                                );
                            }
                        }
                    }
                    if let Some(status) = out.end_story_status.as_deref() {
                        if !root_dead || status != "done" {
                            self.end_story(
                                db,
                                &event.story_instance_id,
                                status,
                                year,
                                season,
                                abs_season,
                            );
                        }
                    } else if !root_dead {
                        close_story_if_terminal_stage(
                            db,
                            &self.templates,
                            &event.story_instance_id,
                            &event.story_stage,
                            &out,
                            (year, season, abs_season),
                        );
                    }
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

    /// Applies post-resolve story transitions (`start_stories`, `free_exit` recovery,
    /// `advance_stages` + optional zero-wait chaining, and `end_story` / terminal stage closure)
    /// for interactive session resolution (`T-062`).
    pub fn finish_player_story_resolve(
        &mut self,
        db: &mut WorldDb,
        live: &LiveEvent,
        out: &ResolveOutcome,
        time: (i32, u32, i64),
        allow_zero_wait_chain: bool,
    ) -> Option<LiveEvent> {
        crate::events::engine_queue::finish_player_story_resolve_impl(
            self,
            db,
            live,
            out,
            time,
            allow_zero_wait_chain,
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
        let bundle = crate::events::story_helpers::render_story_end_log_bilingual(
            db,
            templates.get_story(&story_id),
            &story_id,
            &story_name,
            &root_id,
            &other_id,
            status,
        );
        let eid = EventId::from_u32(db.alloc_id("events"))?;
        let mut people = vec![Value::String(root_id.clone())];
        if !other_id.is_empty() && other_id != root_id {
            people.push(Value::String(other_id));
        }
        let mut tp = OrdMap::new();
        tp.insert("vi".to_owned(), Value::String(bundle.text_vi));
        tp.insert("en".to_owned(), Value::String(bundle.text_en.clone()));
        let mut data_map = serde_json::Map::new();
        data_map.insert("story_id".to_owned(), Value::String(story_id.clone()));
        data_map.insert(
            "story_instance_id".to_owned(),
            Value::String(instance_id.to_owned()),
        );
        data_map.insert("status".to_owned(), Value::String(status.to_owned()));
        data_map.insert(
            "l10n_domain".to_owned(),
            Value::String("events_stories".to_owned()),
        );
        data_map.insert("l10n_id".to_owned(), Value::String(story_id));
        data_map.insert("l10n_field".to_owned(), Value::String(bundle.l10n_field));
        data_map.insert("l10n_subs".to_owned(), Value::Object(bundle.l10n_subs));
        db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(year),
                season: i64::from(season),
                event_type: Some("story_end".to_owned()),
                kind: Some(status.to_owned()),
                text: bundle.text_en,
                text_params: Some(tp),
                people,
                data: Some(Value::Object(data_map)),
                ..EventRecord::default()
            },
        );
        Some(eid)
    }

    pub(super) fn enqueue_item(&self, db: &mut WorldDb, item: QueuedEvent) {
        crate::events::engine_queue::enqueue_item_impl(db, item);
    }
}

/// Closes `story_instance_id` using `stg.end_status` when the resolved stage is terminal
/// (`out.advance_stages.is_empty() && out.end_story_status.is_none()`), mirroring
/// [`EventEngine::resolve_event_with_gd`] (`IC-W17-M2-05`).
///
/// `time` carries `(year, season, abs_season)`. Returns `true` if closed.
pub fn close_story_if_terminal_stage(
    db: &mut WorldDb,
    lib: &TemplateLibrary,
    story_instance_id: &str,
    story_stage: &str,
    out: &ResolveOutcome,
    time: (i32, u32, i64),
) -> bool {
    if story_instance_id.is_empty()
        || !out.advance_stages.is_empty()
        || out.end_story_status.is_some()
    {
        return false;
    }
    let Some(srec) = db.event_store.stories.get(story_instance_id).cloned() else {
        return false;
    };
    if srec.status != "active" || srec.is_quest {
        return false;
    }
    let Some(st_def) = lib.get_story(&srec.story_id) else {
        return false;
    };
    let stage_id = if story_stage.is_empty() {
        srec.stage.as_str()
    } else {
        story_stage
    };
    let Some(stg) = find_stage(st_def, stage_id) else {
        return false;
    };
    if stg.end_status.is_empty() {
        return false;
    }
    let (year, season, abs_season) = time;
    EventEngine::end_story_ref(lib, db, &srec.id, &stg.end_status, year, season, abs_season);
    true
}

/// Pipeline hook `S8_event_engine`: re-exported from [`crate::events::pulse`].
pub use crate::events::pulse::tick_s8_event_engine;

fn build_resolved_event_record(
    eid: EventId,
    event: &LiveEvent,
    gd: Option<&sim_data::GameData>,
    success: bool,
    time: (i32, u32),
    people: Vec<Value>,
    places: Vec<Value>,
) -> EventRecord {
    let (year, season) = time;
    let cached = crate::data_cache::story_data();
    let store = match gd {
        Some(g) if g.l10n_overlays.loaded_domain_count() > 0 => g.l10n_overlays.as_ref(),
        _ => cached.l10n_overlays.as_ref(),
    };
    let mut live_en = event.clone();
    crate::events::l10n_overlay::localize_live_event_with_store(&mut live_en, store, "en");
    let mut live_vi = event.clone();
    crate::events::l10n_overlay::localize_live_event_with_store(&mut live_vi, store, "vi");

    let log_en = live_en.log.trim();
    let log_vi = live_vi.log.trim();
    let line_en = if !log_en.is_empty() {
        log_en.to_owned()
    } else {
        format!(
            "{} — {}",
            live_en.title.trim(),
            if success { "succeeded" } else { "failed" }
        )
    };
    let line_vi = if !log_vi.is_empty() {
        log_vi.to_owned()
    } else {
        format!(
            "{} — {}",
            live_vi.title.trim(),
            if success {
                "thành công"
            } else {
                "thất bại"
            }
        )
    };

    let mut tp = OrdMap::new();
    tp.insert("vi".to_owned(), Value::String(line_vi));
    tp.insert("en".to_owned(), Value::String(line_en.clone()));
    if event.template_id.starts_with("qev_") {
        let mut live_zh = event.clone();
        crate::events::l10n_overlay::localize_live_event_with_store(&mut live_zh, store, "zh_CN");
        let zh_title = live_zh.title.trim();
        if !zh_title.is_empty() && zh_title != live_vi.title.trim() {
            tp.insert(
                "zh_CN".to_owned(),
                Value::String(format!(
                    "{zh_title} — {}",
                    if success { "成功" } else { "失败" }
                )),
            );
        }
    }

    let mut data_map = serde_json::Map::new();
    data_map.insert("success".to_owned(), Value::Bool(success));
    if !event.template_id.trim().is_empty() {
        let l10n_dom = crate::events::l10n_overlay::event_l10n_domain_in_store(
            &event.source_domain,
            &event.template_id,
            store,
        )
        .unwrap_or(if event.source_domain.is_empty() {
            "events_templates"
        } else {
            event.source_domain.as_str()
        });
        let l10n_field = if !log_en.is_empty() || !log_vi.is_empty() {
            "log"
        } else {
            "title"
        };
        let mut l10n_subs = serde_json::Map::new();
        for (k, v) in event.subs.iter() {
            l10n_subs.insert(k.clone(), Value::String(v.clone()));
        }
        data_map.insert(
            "template_id".to_owned(),
            Value::String(event.template_id.clone()),
        );
        data_map.insert("l10n_domain".to_owned(), Value::String(l10n_dom.to_owned()));
        data_map.insert(
            "l10n_id".to_owned(),
            Value::String(event.template_id.clone()),
        );
        data_map.insert(
            "l10n_field".to_owned(),
            Value::String(l10n_field.to_owned()),
        );
        data_map.insert("l10n_subs".to_owned(), Value::Object(l10n_subs));
    }

    let ev_type = if event.source == "npc" {
        "npc_event"
    } else {
        "story"
    };
    EventRecord {
        id: eid.to_string(),
        year: i64::from(year),
        season: i64::from(season),
        event_type: Some(ev_type.to_owned()),
        kind: Some(event.source.clone()),
        text: line_en,
        text_params: Some(tp),
        news: Some(event.newsworthy),
        people,
        places,
        data: Some(Value::Object(data_map)),
        ..EventRecord::default()
    }
}
