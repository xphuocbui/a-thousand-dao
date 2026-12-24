//! `S8_3_agency` (ADR-0017: zero `session.rng` draws) and `S10b_dynamic_ages`.
//!
//! [`tick_s8_3_agency`] statically accepts NO `&mut GodotPcg32` parameter — every stochastic
//! choice uses a local FNV-1a keyed [`sim_core::GodotPcg32`] stream over canonically sorted IDs.

pub mod ambition;
pub mod arcs;
pub mod colocation;
pub mod dynamic_ages;
pub mod milestones;
pub mod tier_cadence;
pub mod travel;

use sim_core::{EventId, PersonId};
use sim_data::GameData;
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, TickCtx};

pub use ambition::{
    AmbitionDef, GOAL_CULTIVATE_DILIGENTLY, default_ambitions, p_migrate, p_sect_admit,
    score_ambitions, select_ambition,
};
pub use arcs::{
    ArcDuelOutcome, ArcDuelRequest, ArcRecord, ArcTickResult, NpcArcEngine,
    is_protected_sworn_sibling_pair, resolve_arc_duel,
};
pub use colocation::{ColocationResult, resolve_colocations};
pub use dynamic_ages::{
    ARCHETYPE_IDS, DynamicAgesConfig, DynamicAgesSeasonStats, EraScoreInput, RuinDelveResult,
    RuinFormResult, S10bCollectResult, S10bSpringResult, SeasonStatsInput, accumulate_season,
    active_era_modifier, collect_season_stats_and_ht_falls, compute_coalition_friction,
    compute_power_score, downsample_annual_series, era_transition_margin, evaluate_era_scores,
    form_ruin, resolve_ruin_delve, tick_annual_spring,
};
pub use milestones::{
    MilestoneResult, cast_quiet_trigger_prob, distinct_mem_kinds_count, effective_ms_lull_start,
    is_cast_low_diversity, milestone_mem_already_seen, milestone_next_wait_season,
    pick_rel_lull_kind, step_milestones,
};
pub use tier_cadence::{
    DEFAULT_CADENCES, DEFAULT_DEMOTE_IDLE_SEASONS, DEFAULT_UPSET_THRESHOLD, STATE_IDLE,
    STATE_IN_ARC, STATE_PURSUING_LOCAL, STATE_TRAVELING, TOP_RATING_FLOOR_CUTOFF, agent_phase_id,
    derived_floor, effective_tier, is_dao_bond_blocked, is_upset_promotion, normalize_rank,
    promote_agent, should_demote, should_eval_agent,
};
pub use travel::{
    DEFAULT_MAX_TRAVEL_SEASONS, TravelCostMatrix, TravelStepResult, clear_travel, launch_travel,
    step_travelers,
};

/// Tuning configuration for [`tick_s8_3_agency`].
#[derive(Debug, Clone)]
pub struct AgencyConfig {
    /// Cadence per tier (`[tier0, tier1, tier2]`).
    pub cadences: [i64; 3],
    /// Seasons of inactivity before soft-demoting `sticky_tier` by `1`.
    pub demote_idle_seasons: i64,
    /// Pre-duel win probability ceiling for upset promotion (`0.35`).
    pub upset_threshold: f64,
    /// Maximum travel duration in seasons (`12`).
    pub max_travel_seasons: i64,
    /// Maximum co-location encounters resolved per season.
    pub max_encounters_per_season: usize,
    /// Maximum concurrent emergent arcs (`80`).
    pub arc_hard_max: usize,
    /// Ambition definitions scored via Formula B.
    pub ambitions: Vec<AmbitionDef>,
}

impl Default for AgencyConfig {
    fn default() -> Self {
        Self {
            cadences: DEFAULT_CADENCES,
            demote_idle_seasons: DEFAULT_DEMOTE_IDLE_SEASONS,
            upset_threshold: DEFAULT_UPSET_THRESHOLD,
            max_travel_seasons: DEFAULT_MAX_TRAVEL_SEASONS,
            max_encounters_per_season: 12,
            arc_hard_max: 80,
            ambitions: default_ambitions(),
        }
    }
}

/// Summary metrics emitted by [`tick_s8_3_agency`].
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct AgencyTickResult {
    /// Count of travelers who arrived this season.
    pub arrived_count: usize,
    /// Count of agents who launched travel this season.
    pub traveled_started: usize,
    /// Count of agents evaluated this season under Formula A.
    pub evaluated_count: usize,
    /// Count of co-location encounters resolved.
    pub encounters: usize,
    /// Count of duels resolved across co-location and arcs.
    pub duels: usize,
    /// Count of lethal deaths triggered by agency/arcs.
    pub deaths: usize,
    /// Count of milestones started.
    pub milestones_started: usize,
    /// Count of milestones resolved.
    pub milestones_resolved: usize,
    /// Event IDs logged during `S8_3_agency`.
    pub event_ids: Vec<EventId>,
}

/// Executes one season of `S8_3_agency`.
///
/// **ADR-0017 invariant (enforced at compile time):** this function accepts NO
/// `&mut GodotPcg32` `session.rng` reference. Every roll uses a local FNV-1a keyed stream
/// derived strictly from `(ctx.seed, ctx.abs_season, sorted entity IDs)`.
pub fn tick_s8_3_agency(
    db: &mut WorldDb,
    _gd: &GameData,
    claims: &mut ActorClaims,
    cfg: &AgencyConfig,
    ctx: &mut TickCtx,
) -> AgencyTickResult {
    let mut res = AgencyTickResult::default();
    let matrix = TravelCostMatrix::from_db(db);

    // 1. Step all in-transit travelers first.
    let tr_res = step_travelers(db, &matrix, ctx.abs_season);
    res.arrived_count = tr_res.arrived.len();

    // 2. Collect living eligible cultivators in canonical ascending numeric ID order.
    let mut living: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.alive && !p.is_beast && !p.is_player)
        })
        .collect();
    living.sort_by(|a, b| a.cmp_numeric(*b));

    let has_places = !db.places.is_empty();
    let all_places: Vec<String> = if has_places {
        let mut pls: Vec<String> = db.places.iter().map(|(_, p)| p.id.clone()).collect();
        pls.sort();
        pls
    } else {
        Vec::new()
    };

    // 3. Evaluate due cultivators under Formula A, B, E, J.
    for pid in living {
        let (floor_tier, eff_tier, eval_due, should_soft_demote, chosen_goal, start_travel_dest) = {
            let Some(person) = db.people.get(pid) else {
                continue;
            };
            let floor = derived_floor(person, db);
            let eff = effective_tier(person, floor);
            let due = should_eval_agent(person, eff, ctx.abs_season, cfg.cadences);
            let demote = should_demote(person, floor, ctx.abs_season, cfg.demote_idle_seasons);
            if !due && !demote {
                continue;
            }
            let pid_str = pid.to_string();
            let scores = score_ambitions(
                person,
                eff,
                ctx.abs_season,
                &cfg.ambitions,
                db.ledger.person_balance(pid),
                false,
            );
            let goal = select_ambition(&scores, &pid_str, ctx.abs_season, ctx.seed, false);
            let dest = if due
                && goal != GOAL_CULTIVATE_DILIGENTLY
                && !all_places.is_empty()
                && !claims.is_claimed(pid, None)
                && matches!(
                    goal.as_str(),
                    "explore_secret_realm"
                        | "seek_treasure"
                        | "trade_or_auction"
                        | "wander_for_fate"
                ) {
                let h = sim_core::fnv1a_32_str(&format!(
                    "agency_dest:{}:{}:{}",
                    ctx.seed, ctx.abs_season, pid_str
                )) as usize;
                let candidate = &all_places[h % all_places.len()];
                if person.location_id.as_deref() != Some(candidate.as_str()) {
                    Some(candidate.clone())
                } else {
                    None
                }
            } else {
                None
            };
            (floor, eff, due, demote, goal, dest)
        };

        if eval_due {
            res.evaluated_count += 1;
        }
        if should_soft_demote {
            tier_cadence::apply_soft_demotion(db, pid, floor_tier);
        }
        if !eval_due {
            continue;
        }

        // Zero-byte idle Tier-2 omission: drop `agent` when cultivating with no travel/arc/cooldowns.
        if chosen_goal == GOAL_CULTIVATE_DILIGENTLY && eff_tier >= 2 {
            let can_clear = db.people.get(pid).is_some_and(|p| {
                p.agent
                    .as_ref()
                    .and_then(serde_json::Value::as_object)
                    .is_none_or(|ag| {
                        ag.get("travel").is_none()
                            && ag
                                .get("arc_id")
                                .and_then(serde_json::Value::as_str)
                                .is_none_or(str::is_empty)
                            && ag
                                .get("goal_cooldowns")
                                .and_then(serde_json::Value::as_object)
                                .is_none_or(serde_json::Map::is_empty)
                    })
            });
            if can_clear && let Some(p) = db.people.get_mut(pid) {
                p.agent = None;
            }
            continue;
        }

        if let Some(dest) = start_travel_dest {
            if launch_travel(
                db,
                pid,
                &dest,
                &chosen_goal,
                &matrix,
                ctx.abs_season,
                cfg.max_travel_seasons,
            ) {
                res.traveled_started += 1;
            }
        } else {
            let mut agent_obj = db
                .people
                .get(pid)
                .and_then(|p| p.agent.as_ref())
                .and_then(serde_json::Value::as_object)
                .cloned()
                .unwrap_or_default();
            agent_obj.insert(
                "tier".to_owned(),
                serde_json::Value::Number(i64::from(eff_tier).into()),
            );
            agent_obj
                .entry("sticky_tier".to_owned())
                .or_insert_with(|| serde_json::Value::Number(2.into()));
            agent_obj.insert(
                "state".to_owned(),
                serde_json::Value::String(if chosen_goal == GOAL_CULTIVATE_DILIGENTLY {
                    STATE_IDLE.to_owned()
                } else {
                    STATE_PURSUING_LOCAL.to_owned()
                }),
            );
            agent_obj.insert(
                "ambitions".to_owned(),
                serde_json::json!([{ "id": chosen_goal, "started_season": ctx.abs_season }]),
            );
            if let Some(p) = db.people.get_mut(pid) {
                p.agent = Some(serde_json::Value::Object(agent_obj));
            }
        }
    }

    // 4. Co-location encounters (sworn-sibling lethal safety enforced).
    let coloc = resolve_colocations(db, cfg.max_encounters_per_season, ctx);
    res.encounters = coloc.encounters;
    res.duels += coloc.duels;
    res.deaths += coloc.deaths;
    res.event_ids.extend(coloc.event_ids);

    // 5. Emergent multi-stage NPC arcs (sworn-sibling non-lethal duel guard enforced).
    let mut arc_engine = NpcArcEngine::new(cfg.arc_hard_max, cfg.upset_threshold);
    let arc_res = arc_engine.tick_season(db, claims, ctx);
    res.duels += arc_res.duels;
    res.deaths += arc_res.deaths;
    res.event_ids.extend(arc_res.event_ids);

    // 6. Notable/Special-Cast milestones.
    let ms_res = step_milestones(db, ctx);
    res.milestones_started = ms_res.started;
    res.milestones_resolved = ms_res.resolved;
    res.event_ids.extend(ms_res.event_ids);

    res
}
