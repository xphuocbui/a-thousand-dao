//! Emergent multi-stage NPC arcs (`npc_arc_engine.gd` parity).
//!
//! **CRITICAL (Mutation Bug #8, `1fc51d585`):** Sworn siblings (`ket_nghia` active pin without
//! feud, OR pending `ket_nghia` in `w_tie_queue`) must NEVER kill each other in arc duels!
//! They are also excluded from hostile/spouse/same-sect rival partner pickers.

use serde::{Deserialize, Serialize};
use serde_json::{Map, Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId};
use sim_data::EventRecord;
use sim_state::WorldDb;
use sim_world::{
    demographics::{DeathRequest, npc_death_deferred},
    memories::record_memory,
    tick_ctx::{ActorClaims, NewsEntry, TickCtx},
};

use crate::agency::tier_cadence::{STATE_IDLE, STATE_IN_ARC, is_upset_promotion, promote_agent};

#[path = "arcs_climax.rs"]
mod arcs_climax;
#[path = "arcs_store.rs"]
mod arcs_store;
pub use arcs_climax::{
    Stage4Spec, is_protected_close_bond_pair, preview_arc_loser_fatal_prob, stage4_spec_for_family,
};
pub use arcs_store::hydrate_claims_from_db;
pub(crate) use arcs_store::{
    clear_persisted_actor_claim, has_persisted_claims_or_active_arcs, sync_persisted_actor_claim,
};

/// Canonical `ActorClaims` owner tag matching `NpcArcEngine`.
pub const CLAIM_OWNER: &str = "arc";

/// Canonical 8 emergent arc families matching `NpcArcEngine.FAMILIES`.
pub const ARC_FAMILIES: [&str; 8] = [
    "blood_vendetta",
    "forbidden_bond",
    "relic_scramble",
    "mentor_betrayal",
    "prodigy_rivalry",
    "sect_schism",
    "fallen_sect_revival",
    "hermit_inheritance",
];

/// Active multi-stage NPC arc record persisted under canonical `w_npc_arcs["active"]` (`IC-M2-05`).
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct ArcRecord {
    /// Arc ID (`"arc_<n>"`).
    pub id: String,
    /// Arc family slug from [`ARC_FAMILIES`].
    pub family: String,
    /// Authored variant ID (`"<family>_v1"..="<family>_v4"`, `RC6-04-P1-40`).
    #[serde(default)]
    pub variant_id: String,
    /// State (`"SEEDED"`, `"STAGE_ACTIVE"`, `"RESOLVED"`, `"FALLBACK_RESOLVED"`, `"ABORTED"`).
    pub state: String,
    /// Primary actor ID string.
    pub lead_a: String,
    /// Secondary actor ID string.
    pub lead_b: String,
    /// Current stage (`1..=4`).
    pub stage: u32,
    /// Season when the arc entered its current stage.
    pub stage_started_season: i64,
    /// Earliest season the next stage roll is eligible after per-stage cooldown (`RC4B-P2-25`).
    #[serde(default)]
    pub next_eligible_season: Option<i64>,
}

/// Request payload for [`resolve_arc_duel`].
#[derive(Debug, Clone)]
pub struct ArcDuelRequest {
    /// First combatant.
    pub lead_a: PersonId,
    /// Second combatant.
    pub lead_b: PersonId,
    /// True when the duel is explicitly non-lethal.
    pub is_nonlethal_spar: bool,
    /// Base fatality probability before protections (`0.0..=1.0`).
    pub base_fatal_prob: f64,
    /// Current calendar year.
    pub year: i32,
    /// Current season index.
    pub season: u32,
    /// Current absolute season.
    pub abs_season: i64,
    /// World seed for local FNV-1a RNG stream.
    pub seed: u64,
    /// Arc identifier for stream keying.
    pub arc_id: String,
    /// Pre-duel upset threshold (`0.35`).
    pub upset_threshold: f64,
}

/// Outcome returned by [`resolve_arc_duel`].
#[derive(Debug, Clone, PartialEq)]
pub struct ArcDuelOutcome {
    /// Winning combatant.
    pub winner: PersonId,
    /// Losing combatant.
    pub loser: PersonId,
    /// True when the duel killed `loser` (ALWAYS `false` for sworn siblings / player / spar).
    pub lethal: bool,
    /// True when sworn-sibling protection explicitly suppressed fatality (`1fc51d585`).
    pub blocked_by_sworn_bond: bool,
    /// True when winner beat `< upset_threshold` pre-duel odds.
    pub upset: bool,
}

/// Summary returned by [`NpcArcEngine::tick_season`].
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ArcTickResult {
    /// Number of active arcs stepped.
    pub stepped: usize,
    /// Number of duels resolved.
    pub duels: usize,
    /// Number of lethal arc kills.
    pub deaths: usize,
    /// Number of newly seeded arcs.
    pub seeded: usize,
    /// Event IDs logged during arc processing.
    pub event_ids: Vec<EventId>,
}

/// Emergent multi-stage NPC arc engine (zero `session.rng` draws).
#[derive(Debug, Clone)]
pub struct NpcArcEngine {
    /// Hard cap on concurrent active arcs (`80`).
    pub arc_hard_max: usize,
    /// Pre-duel win probability ceiling for upset promotion (`0.35`).
    pub upset_threshold: f64,
    /// Max seasons an arc may linger on a stage before fallback resolution (`16`).
    pub stage_max_seasons: i64,
    /// Maximum closed arcs retained in `w_npc_arcs` (`64`).
    pub recent_closed_cap: usize,
    /// Base per-season advancement probability (`0.30`).
    pub base_advance: f64,
    /// Explicit override replacing per-stage advancement rates when `Some` (`RC6-04-P3-12`).
    pub base_advance_override: Option<f64>,
    /// Per-stage advancement probabilities (`[s1, s2, s3, s4]`).
    pub base_advance_by_stage: [f64; 4],
    /// Maximum organic arcs seeded in a normal season (`npc_emergent_arcs.json`, default `6`).
    pub max_new_arcs_per_season: usize,
    /// Warmup cap permitting faster initial arc seeding while below cap (default `10`).
    pub arc_warmup_cap: usize,
    /// Base lethal probability on non-protected climax duels (`0.25`).
    pub base_fatal_prob: f64,
    /// Per-cause base fatality rates (`duel`, `vendetta_ambush`, ...).
    pub base_fatal_by_kind: OrdMap<String, f64>,
    /// Realm-indexed escape bonuses (`[r0..=r4]`).
    pub realm_escape: [f64; 5],
    /// Early-game named-cast fatality buffer settings.
    pub cast_early_buffer_max: f64,
    pub cast_early_buffer_end_year: i32,
    pub cast_early_buffer_span_years: f64,
}

impl NpcArcEngine {
    /// Creates an [`NpcArcEngine`].
    #[must_use]
    pub fn new(arc_hard_max: usize, upset_threshold: f64) -> Self {
        Self {
            arc_hard_max,
            upset_threshold,
            stage_max_seasons: 16,
            recent_closed_cap: 64,
            base_advance: 0.30,
            base_advance_override: None,
            base_advance_by_stage: [0.45, 0.40, 0.35, 0.60],
            max_new_arcs_per_season: 6,
            arc_warmup_cap: 10,
            base_fatal_prob: 0.25,
            base_fatal_by_kind: OrdMap::new(),
            realm_escape: [0.0, 0.10, 0.22, 0.35, 0.45],
            cast_early_buffer_max: 0.30,
            cast_early_buffer_end_year: 1230,
            cast_early_buffer_span_years: 30.0,
        }
    }

    /// Configures per-stage advancement rates and mortality parameters (`RC04-P2-16`).
    #[must_use]
    pub fn with_stage_and_mortality(
        mut self,
        base_advance_by_stage: [f64; 4],
        base_fatal_by_kind: OrdMap<String, f64>,
        realm_escape: [f64; 5],
        cast_early_buffer_max: f64,
        cast_early_buffer_end_year: i32,
        cast_early_buffer_span_years: f64,
    ) -> Self {
        self.base_advance_by_stage = base_advance_by_stage;
        self.base_advance_override = None;
        self.base_fatal_by_kind = base_fatal_by_kind;
        self.realm_escape = realm_escape;
        self.cast_early_buffer_max = cast_early_buffer_max;
        self.cast_early_buffer_end_year = cast_early_buffer_end_year;
        self.cast_early_buffer_span_years = cast_early_buffer_span_years;
        self
    }

    /// Configures organic seeding caps (`max_new_arcs_per_season`, `arc_warmup_cap`, `RC6-04-P1-44`).
    #[must_use]
    pub const fn with_seeding_caps(
        mut self,
        max_new_arcs_per_season: usize,
        arc_warmup_cap: usize,
    ) -> Self {
        self.max_new_arcs_per_season = max_new_arcs_per_season;
        self.arc_warmup_cap = arc_warmup_cap;
        self
    }

    /// Configures stage timeout, closed-arc retention cap, advancement override, and fatality odds.
    #[must_use]
    pub const fn with_tuning(
        mut self,
        stage_max_seasons: i64,
        recent_closed_cap: usize,
        base_advance: f64,
        base_fatal_prob: f64,
    ) -> Self {
        self.stage_max_seasons = stage_max_seasons;
        self.recent_closed_cap = recent_closed_cap;
        self.base_advance = base_advance;
        self.base_advance_override = Some(base_advance);
        self.base_fatal_prob = base_fatal_prob;
        self
    }

    /// Runs one season of emergent arc invalidation, stage advancement, duels, and seeding.
    pub fn tick_season(
        &mut self,
        db: &mut WorldDb,
        claims: &mut ActorClaims,
        ctx: &mut TickCtx,
    ) -> ArcTickResult {
        let living: Vec<PersonId> = db.living().to_vec();
        self.tick_season_for(db, &living, claims, ctx)
    }

    /// Variant of [`Self::tick_season`] reusing a caller-provided `living` slice.
    pub fn tick_season_for(
        &mut self,
        db: &mut WorldDb,
        living: &[PersonId],
        claims: &mut ActorClaims,
        ctx: &mut TickCtx,
    ) -> ArcTickResult {
        let mut forced_requests: Vec<(PersonId, String)> = Vec::new();
        let mut eligible_pool: Vec<PersonId> = Vec::with_capacity(256);
        for &pid in living {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            if !p.alive || p.is_beast || p.is_player {
                continue;
            }
            if !p.extras.is_empty()
                && let Some(fam) = p
                    .extras
                    .get("forced_arc_family")
                    .and_then(Value::as_str)
                    .filter(|s| !s.is_empty())
            {
                forced_requests.push((pid, fam.to_owned()));
            }
            if !claims.is_claimed(pid, None) {
                eligible_pool.push(pid);
            }
        }
        self.tick_season_precollected(db, forced_requests, &mut eligible_pool, claims, ctx)
    }

    pub(crate) fn tick_season_precollected(
        &mut self,
        db: &mut WorldDb,
        forced_requests: Vec<(PersonId, String)>,
        eligible_pool: &mut [PersonId],
        claims: &mut ActorClaims,
        ctx: &mut TickCtx,
    ) -> ArcTickResult {
        let mut res = ArcTickResult::default();
        let mut active_arcs: Vec<ArcRecord> = arcs_store::load_active_arcs(db);
        let initial_active_len = active_arcs.len();
        active_arcs.sort_by(|a, b| a.id.cmp(&b.id));
        let mut dirty_updates: Vec<ArcRecord> = Vec::new();
        let mut new_arcs: Vec<ArcRecord> = Vec::new();
        let mut claim_writes: Vec<(String, String, i64)> = Vec::new();
        let mut claim_clears: Vec<(String, String)> = Vec::new();
        let mut fallback_reasons: OrdMap<String, String> = OrdMap::new();
        let stage_timeout = self.stage_max_seasons.max(4);
        let fatal_prob = self.base_fatal_prob.clamp(0.0, 1.0);
        // Honor `w_storyteller_rules["arc_tempo_mult"]` (`clamp(0.5, 2.5)`, default `1.0`, `IC-M2-05`, `RC6-04-P1-43`).
        let arc_tempo_mult = db
            .world
            .w_storyteller_rules
            .as_ref()
            .and_then(|m| m.get("arc_tempo_mult"))
            .and_then(Value::as_f64)
            .filter(|v| v.is_finite() && *v > 0.0)
            .unwrap_or(1.0)
            .clamp(0.5, 2.5);

        for mut arc in active_arcs {
            if arc.variant_id.is_empty() {
                arc.variant_id =
                    arcs_climax::pick_variant_id_for_family(&arc.family, ctx.seed, &arc.id);
            }
            let pa_opt = arc.lead_a.parse::<PersonId>().ok();
            let pb_opt = arc.lead_b.parse::<PersonId>().ok();
            let (Some(pa), Some(pb)) = (pa_opt, pb_opt) else {
                if let Some(pa) = pa_opt {
                    claims.release(pa, Some(&arc.id));
                    set_agent_arc_id(db, pa, None);
                }
                if let Some(pb) = pb_opt {
                    claims.release(pb, Some(&arc.id));
                    set_agent_arc_id(db, pb, None);
                }
                arc.state = "FALLBACK_RESOLVED".to_owned();
                fallback_reasons.insert(arc.id.clone(), "actor_missing".to_owned());
                claim_clears.push((arc.lead_a.clone(), arc.id.clone()));
                claim_clears.push((arc.lead_b.clone(), arc.id.clone()));
                dirty_updates.push(arc);
                continue;
            };
            let pa_rec = db.people.get(pa);
            let pb_rec = db.people.get(pb);
            let any_missing = pa_rec.is_none() || pb_rec.is_none();
            let both_alive = pa_rec.is_some_and(|p| p.alive && !p.is_player)
                && pb_rec.is_some_and(|p| p.alive && !p.is_player);
            let timed_out = (ctx.abs_season - arc.stage_started_season) >= stage_timeout;
            if !both_alive || timed_out {
                let reason = if any_missing {
                    "actor_missing"
                } else if !both_alive {
                    "actor_dead"
                } else {
                    "timeout"
                };
                arc.state = "FALLBACK_RESOLVED".to_owned();
                fallback_reasons.insert(arc.id.clone(), reason.to_owned());
                release_arc_pair(db, claims, pa, pb, &arc.id, &mut claim_clears);
                dirty_updates.push(arc);
                continue;
            }
            let renewed_until = ctx.abs_season + stage_timeout;
            if arc
                .next_eligible_season
                .is_some_and(|ne| ctx.abs_season < ne)
            {
                renew_active_arc_pair(
                    db,
                    claims,
                    (pa, pb),
                    &arc.id,
                    renewed_until,
                    &mut claim_writes,
                );
                continue;
            }

            let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
            h = sim_core::rng::fnv1a_32_continue(h, b"arc_step:");
            h = sim_core::rng::fnv1a_32_continue(h, arc.id.as_bytes());
            h = sim_core::rng::fnv1a_32_continue(h, b":");
            h = crate::agency::ambition::hash_i64_dec(h, i64::from(ctx.year));
            h = sim_core::rng::fnv1a_32_continue(h, b":");
            h = crate::agency::ambition::hash_u64_dec(h, u64::from(ctx.season));
            let mut lrng = GodotPcg32::from_seed(ctx.seed ^ u64::from(h));
            let st_idx = (arc.stage.saturating_sub(1) as usize).min(3);
            let base_st_adv = self
                .base_advance_override
                .unwrap_or(self.base_advance_by_stage[st_idx])
                .clamp(0.05, 1.0);
            let st_adv = if (arc_tempo_mult - 1.0).abs() > f64::EPSILON {
                (base_st_adv * arc_tempo_mult).clamp(0.0, 0.95)
            } else {
                base_st_adv
            };
            if f64::from(lrng.randf()) >= st_adv {
                renew_active_arc_pair(
                    db,
                    claims,
                    (pa, pb),
                    &arc.id,
                    renewed_until,
                    &mut claim_writes,
                );
                continue;
            }

            res.stepped += 1;
            arc.state = "STAGE_ACTIVE".to_owned();
            arc.stage += 1;
            arc.stage_started_season = ctx.abs_season;

            let beat_spec = arcs_climax::stage_beat_spec(&arc.family, &arc.variant_id, arc.stage);
            arc.next_eligible_season = Some(ctx.abs_season + beat_spec.cooldown_seasons);
            let climax_in = arcs_climax::ClimaxInput {
                pa,
                pb,
                family: &arc.family,
                arc_id: &arc.id,
                year: ctx.year,
                season: ctx.season,
                abs_season: ctx.abs_season,
                seed: ctx.seed,
                upset_threshold: self.upset_threshold,
                base_fatal_default: fatal_prob,
                base_fatal_by_kind: &self.base_fatal_by_kind,
                realm_escape: self.realm_escape,
                early_buf_max: self.cast_early_buffer_max,
                early_buf_end_year: self.cast_early_buffer_end_year,
                early_buf_span_years: self.cast_early_buffer_span_years,
            };

            let duel_opt =
                if arc.stage >= 4 || beat_spec.has_duel || !beat_spec.tie_effect.is_empty() {
                    arcs_climax::resolve_stage_beat(db, &climax_in, &beat_spec, arc.stage)
                } else {
                    None
                };
            let (winner, loser, lethal, blocked_by_sworn) = match duel_opt {
                Some(ref d) => {
                    res.duels += 1;
                    res.deaths += usize::from(d.lethal);
                    (d.winner, d.loser, d.lethal, d.blocked_by_sworn_bond)
                }
                None => (pa, pb, false, false),
            };

            if arc.stage >= 4 || lethal {
                let raw_eid = db.alloc_id("events");
                if let Some(eid) = EventId::from_u32(raw_eid) {
                    let w_name = db
                        .people
                        .get(winner)
                        .map_or_else(|| winner.to_string(), |p| p.name.clone());
                    let l_name = db
                        .people
                        .get(loser)
                        .map_or_else(|| loser.to_string(), |p| p.name.clone());
                    let (text_vi, text) = sim_rules::text::ProseComposer::compose_arc_beat(
                        &arc.id,
                        &arc.family,
                        &w_name,
                        &l_name,
                        lethal,
                    );
                    let mut tp = OrdMap::new();
                    tp.insert("vi".to_owned(), Value::String(text_vi));
                    tp.insert("en".to_owned(), Value::String(text.clone()));
                    db.upsert_event(
                        eid,
                        EventRecord {
                            id: eid.to_string(),
                            year: i64::from(ctx.year),
                            season: i64::from(ctx.season),
                            event_type: Some("arc_climax".to_owned()),
                            kind: Some(arc.family.clone()),
                            text: text.clone(),
                            text_params: Some(tp),
                            news: Some(true),
                            people: vec![
                                Value::String(pa.to_string()),
                                Value::String(pb.to_string()),
                            ],
                            data: Some(json!({
                                "arc_id": arc.id,
                                "variant_id": arc.variant_id,
                                "winner": winner.to_string(),
                                "loser": loser.to_string(),
                                "lethal": lethal,
                                "blocked_by_sworn_bond": blocked_by_sworn,
                            })),
                            ..EventRecord::default()
                        },
                    );
                    res.event_ids.push(eid);
                    ctx.news.push(NewsEntry {
                        category: "arc".to_owned(),
                        text_markup: text,
                        entity_ids: vec![pa.to_string(), pb.to_string()],
                    });
                }
                arc.state = "RESOLVED".to_owned();
                release_arc_pair(db, claims, pa, pb, &arc.id, &mut claim_clears);
            } else {
                renew_active_arc_pair(
                    db,
                    claims,
                    (pa, pb),
                    &arc.id,
                    renewed_until,
                    &mut claim_writes,
                );
            }
            dirty_updates.push(arc);
        }

        let closed_this_season = dirty_updates
            .iter()
            .filter(|a| a.state != "SEEDED" && a.state != "STAGE_ACTIVE")
            .count();
        let mut active_total = initial_active_len.saturating_sub(closed_this_season);
        let claim_until = ctx.abs_season + stage_timeout;

        for (pa, fam) in forced_requests {
            if active_total >= self.arc_hard_max || claims.is_claimed(pa, None) {
                continue;
            }
            let Some(pb) =
                arcs_store::pick_forced_arc_partner(db, pa, &fam, eligible_pool, claims, ctx)
            else {
                continue;
            };
            let arc_id = format!("arc_forced_{}_{}", ctx.abs_season, pa.as_u32());
            let seeded = try_seed_arc_pair(
                db,
                claims,
                (pa, pb),
                (arc_id, fam),
                (ctx, claim_until),
                &mut claim_writes,
            );
            if let Some(rec) = seeded {
                if let Some(p) = db.people.get_mut(pa) {
                    p.extras.shift_remove("forced_arc_family");
                }
                new_arcs.push(rec);
                active_total += 1;
                res.seeded += 1;
            }
        }

        // Seed organic arcs up to `max_new_arcs_per_season` / `arc_warmup_cap` while below `arc_hard_max` (`RC6-04-P1-44`).
        let warmup_cap = self.arc_warmup_cap.max(self.max_new_arcs_per_season);
        let season_seed_cap = if active_total < warmup_cap {
            warmup_cap
        } else {
            self.max_new_arcs_per_season
        }
        .max(1);
        for seed_idx in 0..season_seed_cap {
            if active_total >= self.arc_hard_max {
                break;
            }
            let Some((pa, pb, fam)) =
                arcs_store::pick_new_arc_pair_from_pool(db, eligible_pool, claims, ctx, seed_idx)
            else {
                break;
            };
            let arc_id = format!("arc_{}_{}_{}", ctx.abs_season, pa.as_u32(), seed_idx);
            let seeded = try_seed_arc_pair(
                db,
                claims,
                (pa, pb),
                (arc_id, fam.to_owned()),
                (ctx, claim_until),
                &mut claim_writes,
            );
            if let Some(rec) = seeded {
                new_arcs.push(rec);
                active_total += 1;
                res.seeded += 1;
            }
        }

        if !dirty_updates.is_empty()
            || !new_arcs.is_empty()
            || !claim_writes.is_empty()
            || !claim_clears.is_empty()
        {
            arcs_store::apply_arc_updates(
                db,
                dirty_updates,
                new_arcs,
                claim_writes,
                claim_clears,
                fallback_reasons,
                self.recent_closed_cap,
            );
        }
        res
    }
}

/// Mutation Bug #8 (`1fc51d585`): returns `true` when `(pid_a, pid_b)` are active or pending
/// sworn siblings (`ket_nghia`) with no active `feud` record.
#[must_use]
pub fn is_protected_sworn_sibling_pair(db: &WorldDb, pid_a: PersonId, pid_b: PersonId) -> bool {
    if pid_a == pid_b {
        return false;
    }
    if arcs_store::has_pending_ket_nghia_tie(db, pid_a, pid_b) {
        return true;
    }
    let Some(tid) = db.tie_by_pair(pid_a, pid_b) else {
        return false;
    };
    let Some(tie) = db.ties.get(tid) else {
        return false;
    };
    let has_ket = tie
        .pin
        .as_ref()
        .and_then(Value::as_object)
        .is_some_and(|p| {
            p.get("ket_nghia")
                .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
        });
    has_ket
        && !tie
            .feud
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|f| !f.is_empty())
}

/// Resolves an emergent arc duel with strict Mutation Bug #8 protection:
/// sworn siblings (`ket_nghia` without active feud) can **NEVER** kill each other.
pub fn resolve_arc_duel(db: &mut WorldDb, req: &ArcDuelRequest) -> ArcDuelOutcome {
    let realm_a = db.people.get(req.lead_a).map_or(0, |p| p.realm_index);
    let realm_b = db.people.get(req.lead_b).map_or(0, |p| p.realm_index);
    let diff = (realm_a - realm_b) as f64;
    let chance_a = sim_core::gmath::clamp_f64(0.5 + 0.15 * diff, 0.10, 0.90);

    let mut lrng = GodotPcg32::keyed(
        req.seed,
        &format!("arc_duel:{}:{}:{}", req.arc_id, req.year, req.season),
    );
    let a_won = f64::from(lrng.randf()) < chance_a;
    let (winner, loser, winner_pre_chance) = if a_won {
        (req.lead_a, req.lead_b, chance_a)
    } else {
        (req.lead_b, req.lead_a, 1.0 - chance_a)
    };
    let upset = is_upset_promotion(winner_pre_chance, req.upset_threshold);
    if upset {
        promote_agent(db, winner, 1, req.abs_season, true);
    }

    let loser_is_player = db.people.get(loser).is_some_and(|p| p.is_player);
    let sworn_protected = is_protected_close_bond_pair(db, req.lead_a, req.lead_b);
    let wants_lethal = if req.is_nonlethal_spar || loser_is_player || sworn_protected {
        false
    } else {
        f64::from(lrng.randf()) < req.base_fatal_prob.clamp(0.0, 1.0)
    };

    // Only report `lethal: true` when `npc_death_deferred` actually succeeded (`IC-W15-M2-05`).
    let lethal = wants_lethal
        && npc_death_deferred(
            db,
            &DeathRequest {
                person_id: loser,
                year: req.year,
                season: req.season,
                cause: "arc_duel",
                cause_key: "arc_duel",
                killer: Some(winner),
                heir: None,
                next_player_id: None,
            },
        )
        .is_ok();
    for (actor, other, kind) in [(winner, loser, "duel_win"), (loser, winner, "duel_defeat")] {
        record_memory(
            db,
            actor,
            json!({ "yr": req.year, "kind": kind, "other_id": other.to_string(), "lethal": lethal }),
        );
    }

    ArcDuelOutcome {
        winner,
        loser,
        lethal,
        blocked_by_sworn_bond: sworn_protected && !req.is_nonlethal_spar && !loser_is_player,
        upset,
    }
}

fn try_seed_arc_pair(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    (pa, pb): (PersonId, PersonId),
    (arc_id, family): (String, String),
    (ctx, claim_until): (&TickCtx, i64),
    claim_writes: &mut Vec<(String, String, i64)>,
) -> Option<ArcRecord> {
    if !claims.try_claim(pa, &arc_id, claim_until) {
        return None;
    }
    if !claims.try_claim(pb, &arc_id, claim_until) {
        claims.release(pa, Some(&arc_id));
        return None;
    }
    let variant_id = arcs_climax::pick_variant_id_for_family(&family, ctx.seed, &arc_id);
    set_agent_arc_id(db, pa, Some(&arc_id));
    set_agent_arc_id(db, pb, Some(&arc_id));
    claim_writes.push((pa.to_string(), arc_id.clone(), claim_until));
    claim_writes.push((pb.to_string(), arc_id.clone(), claim_until));
    Some(ArcRecord {
        id: arc_id,
        family,
        variant_id,
        state: "SEEDED".to_owned(),
        lead_a: pa.to_string(),
        lead_b: pb.to_string(),
        stage: 1,
        stage_started_season: ctx.abs_season,
        next_eligible_season: None,
    })
}

fn renew_active_arc_pair(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    (pa, pb): (PersonId, PersonId),
    arc_id: &str,
    renewed_until: i64,
    claim_writes: &mut Vec<(String, String, i64)>,
) {
    for p in [pa, pb] {
        set_agent_arc_id(db, p, Some(arc_id));
        claims.upsert_from_db(p, arc_id, renewed_until);
        claim_writes.push((p.to_string(), arc_id.to_owned(), renewed_until));
    }
}

fn release_arc_pair(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    pa: PersonId,
    pb: PersonId,
    arc_id: &str,
    claim_clears: &mut Vec<(String, String)>,
) {
    for p in [pa, pb] {
        claims.release(p, Some(arc_id));
        set_agent_arc_id(db, p, None);
        claim_clears.push((p.to_string(), arc_id.to_owned()));
    }
}

fn set_agent_arc_id(db: &mut WorldDb, pid: PersonId, arc_id: Option<&str>) {
    let Some(p) = db.people.get_mut(pid) else {
        return;
    };
    match arc_id {
        Some(id) => {
            let ag = p.agent.get_or_insert_with(|| Value::Object(Map::new()));
            if let Some(obj) = ag.as_object_mut() {
                obj.insert("arc_id".to_owned(), Value::String(id.to_owned()));
                obj.insert("state".to_owned(), Value::String(STATE_IN_ARC.to_owned()));
            }
        }
        None => {
            if let Some(obj) = p.agent.as_mut().and_then(Value::as_object_mut) {
                obj.remove("arc_id");
                if obj.get("state").and_then(Value::as_str) == Some(STATE_IN_ARC) {
                    obj.insert("state".to_owned(), Value::String(STATE_IDLE.to_owned()));
                }
            }
        }
    }
}
