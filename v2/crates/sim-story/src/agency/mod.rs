//! `S8_3_agency` (ADR-0017: zero `session.rng` draws) and `S10b_dynamic_ages`.
//!
//! [`tick_s8_3_agency`] statically accepts NO `&mut GodotPcg32` parameter — every stochastic
//! choice uses a local FNV-1a keyed [`sim_core::GodotPcg32`] stream over canonically sorted IDs.

pub mod ambition;
pub mod ambition_pull;
pub mod arcs;
pub mod avenge;
pub mod colocation;
pub mod config_loader;
pub mod dao_lineages;
pub mod dynamic_ages;
pub(crate) mod dynamic_ages_series;
pub mod milestones;
pub mod tier_cadence;
mod tier_sync;
pub mod travel;
mod travel_targets;

use sim_core::{EventId, PersonId};
use sim_data::GameData;
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, TickCtx};

pub use ambition::{
    AmbitionDef, AmbitionWorldContext, GOAL_CULTIVATE_DILIGENTLY, default_ambitions, p_migrate,
    p_sect_admit, score_ambitions, score_ambitions_with_context, select_ambition,
};
pub use arcs::{
    ArcDuelOutcome, ArcDuelRequest, ArcRecord, ArcTickResult, NpcArcEngine, Stage4Spec,
    hydrate_claims_from_db, is_protected_close_bond_pair, is_protected_sworn_sibling_pair,
    preview_arc_loser_fatal_prob, resolve_arc_duel, stage4_spec_for_family,
};
pub use avenge::{AvengeResolution, AvengeTarget, find_avenge_target, resolve_avenge_milestone};
pub use colocation::{
    ColocationConfig, ColocationResult, resolve_colocations, resolve_colocations_with_cfg,
    resolve_colocations_with_claims,
};
pub use dynamic_ages::{
    ARCHETYPE_IDS, DynamicAgesConfig, DynamicAgesSeasonStats, EraScoreInput, RuinDelveResult,
    RuinFormResult, S10bCollectResult, S10bSpringResult, SeasonStatsInput, accumulate_season,
    active_era_modifier, avg_world_qi_ratio, collect_season_stats_and_ht_falls,
    collect_season_stats_and_ht_falls_with_cfg, compute_coalition_friction, compute_power_score,
    count_deduped_active_crises, downsample_annual_series, era_transition_margin,
    evaluate_era_scores, form_ruin, resolve_ruin_delve, tick_annual_spring,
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
    /// Maximum candidate pairs kept per place shortlist (`16`, `RC4B-P2-23`).
    pub max_coloc_shortlist: usize,
    /// Maximum co-location encounters resolved per place per season.
    pub max_coloc_per_place: usize,
    /// Maximum co-location encounters resolved per season (`64`, `RC4B-P3-10`).
    pub max_encounters_per_season: usize,
    /// Maximum concurrent emergent arcs (`80`).
    pub arc_hard_max: usize,
    /// Maximum organic arcs seeded per season (`6`).
    pub arc_max_new_per_season: usize,
    /// Warmup cap permitting faster initial seeding (`10`).
    pub arc_warmup_cap: usize,
    /// Minimum milestone duration in seasons (`3`).
    pub milestone_dur_min: i64,
    /// Maximum milestone duration in seasons (`6`).
    pub milestone_dur_max: i64,
    /// Maximum seasons an emergent arc may remain on one stage (`12`/`16`).
    pub arc_stage_max_seasons: i64,
    /// Maximum closed emergent arcs retained in `w_npc_arcs` (`64`).
    pub arc_recent_closed_cap: usize,
    /// Base advancement probability per season for emergent arc stages.
    pub arc_base_advance: f64,
    /// Per-stage advancement probabilities (`[s1, s2, s3, s4]`, `RC04-P2-16`).
    pub arc_base_advance_by_stage: [f64; 4],
    /// Base fatal duel probability for non-protected emergent arc duels.
    pub arc_base_fatal_prob: f64,
    /// Per-cause base fatality rates (`duel`, `vendetta_ambush`, ... `RC04-P2-16`).
    pub arc_base_fatal_by_kind: sim_core::OrdMap<String, f64>,
    /// Realm-indexed escape bonus (`[r0..=r4]`, `RC04-P2-16`).
    pub arc_realm_escape: [f64; 5],
    /// Early-game named-cast fatality buffer tuning (`RC04-P2-16`).
    pub arc_cast_early_buffer_max: f64,
    pub arc_cast_early_buffer_end_year: i32,
    pub arc_cast_early_buffer_span_years: f64,
    /// Co-location encounter probability per visited place slot (`npc_agency.json`, `RC04-P2-16`).
    pub coloc_encounter_chance: f64,
    /// Per-hook base trigger probabilities (`coloc_base_hook_prob`, `RC4B-P2-23`).
    pub coloc_base_hook_prob: sim_core::OrdMap<String, f64>,
    /// Co-location outcome weights (`lethal`, `spar`, `bond`, `trade`, `RC04-P2-16`).
    pub coloc_outcome_weights: sim_core::OrdMap<String, f64>,
    /// Hook-specific co-location outcome weights (`coloc_outcome_weights_by_hook`, `RC4B-P2-23`).
    pub coloc_outcome_weights_by_hook: sim_core::OrdMap<String, sim_core::OrdMap<String, f64>>,
    /// Ambition definitions scored via Formula B.
    pub ambitions: Vec<AmbitionDef>,
}

impl Default for AgencyConfig {
    fn default() -> Self {
        let mut arc_base_fatal_by_kind = sim_core::OrdMap::new();
        arc_base_fatal_by_kind.insert("duel".to_owned(), 0.12);
        arc_base_fatal_by_kind.insert("vendetta_ambush".to_owned(), 0.28);
        arc_base_fatal_by_kind.insert("secret_realm_trap".to_owned(), 0.18);
        arc_base_fatal_by_kind.insert("war_front".to_owned(), 0.15);
        arc_base_fatal_by_kind.insert("extreme_execution".to_owned(), 0.50);
        let mut coloc_outcome_weights = sim_core::OrdMap::new();
        coloc_outcome_weights.insert("lethal".to_owned(), 0.12);
        coloc_outcome_weights.insert("spar".to_owned(), 0.34);
        coloc_outcome_weights.insert("bond".to_owned(), 0.28);
        coloc_outcome_weights.insert("trade".to_owned(), 0.26);
        let mut coloc_base_hook_prob = sim_core::OrdMap::new();
        for (k, v) in [
            ("blood_feud", 0.80),
            ("war_enemy", 0.65),
            ("relic_contest", 0.60),
            ("rival", 0.45),
            ("courtship", 0.35),
            ("sect_duty", 0.32),
            ("trade", 0.30),
            ("fate", 0.25),
        ] {
            coloc_base_hook_prob.insert(k.to_owned(), v);
        }
        Self {
            cadences: DEFAULT_CADENCES,
            demote_idle_seasons: DEFAULT_DEMOTE_IDLE_SEASONS,
            upset_threshold: DEFAULT_UPSET_THRESHOLD,
            max_travel_seasons: DEFAULT_MAX_TRAVEL_SEASONS,
            max_coloc_shortlist: colocation::DEFAULT_MAX_SHORTLIST,
            max_coloc_per_place: 3,
            max_encounters_per_season: 64,
            arc_hard_max: 80,
            arc_max_new_per_season: 6,
            arc_warmup_cap: 10,
            milestone_dur_min: milestones::DEFAULT_MILESTONE_DUR_MIN,
            milestone_dur_max: milestones::DEFAULT_MILESTONE_DUR_MAX,
            arc_stage_max_seasons: 16,
            arc_recent_closed_cap: 64,
            arc_base_advance: 0.60,
            arc_base_advance_by_stage: [0.45, 0.40, 0.35, 0.60],
            arc_base_fatal_prob: 0.28,
            arc_base_fatal_by_kind,
            arc_realm_escape: [0.0, 0.10, 0.22, 0.35, 0.45],
            arc_cast_early_buffer_max: 0.30,
            arc_cast_early_buffer_end_year: 1230,
            arc_cast_early_buffer_span_years: 30.0,
            coloc_encounter_chance: 0.40,
            coloc_base_hook_prob,
            coloc_outcome_weights,
            coloc_outcome_weights_by_hook: sim_core::OrdMap::new(),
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
    gd: &GameData,
    claims: &mut ActorClaims,
    cfg: &AgencyConfig,
    ctx: &mut TickCtx,
) -> AgencyTickResult {
    // Apply real `npc_agency.json` and `npc_emergent_arcs.json` knobs when `gd` is populated.
    let live_cfg_holder;
    let active_cfg: &AgencyConfig =
        if !gd.npc_agency.ambitions.is_empty() || !gd.npc_agency.config.is_empty() {
            live_cfg_holder = config_loader::agency_config_from_game_data(gd);
            &live_cfg_holder
        } else {
            cfg
        };
    let live_matrix = (!gd.travel_rules.speed.is_empty())
        .then(|| TravelCostMatrix::from_db_with_rules(db, &gd.travel_rules));
    tick_s8_3_agency_with_matrix(db, claims, active_cfg, live_matrix.as_ref(), ctx)
}

/// Pre-configured variant of [`tick_s8_3_agency`] accepting an already-loaded [`AgencyConfig`]
/// so `WorldTicker` avoids reparsing `npc_agency.json` every season.
pub fn tick_s8_3_agency_cached(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    active_cfg: &AgencyConfig,
    ctx: &mut TickCtx,
) -> AgencyTickResult {
    tick_s8_3_agency_with_matrix(db, claims, active_cfg, None, ctx)
}

/// Variant of [`tick_s8_3_agency_cached`] reusing a precomputed [`TravelCostMatrix`]
/// (zero per-season 705-place JSON tile matrix rebuilds).
pub fn tick_s8_3_agency_with_matrix(
    db: &mut WorldDb,
    claims: &mut ActorClaims,
    active_cfg: &AgencyConfig,
    cached_matrix: Option<&TravelCostMatrix>,
    ctx: &mut TickCtx,
) -> AgencyTickResult {
    let mut res = AgencyTickResult::default();
    // Defense-in-depth post-load/rollback claim hydration (`IC-W14-M1-03`, `RC4B-P1-05`).
    if claims.is_empty() && arcs::has_persisted_claims_or_active_arcs(db) {
        hydrate_claims_from_db(db, claims, ctx.abs_season);
    }
    let owned_matrix;
    let matrix = match cached_matrix {
        Some(m) => m,
        None => {
            owned_matrix = TravelCostMatrix::from_db(db);
            &owned_matrix
        }
    };

    // 0. Collect God Mode `relic_lure` place IDs only when a lure has been dropped.
    let has_relic_lure = db
        .world
        .w_meta
        .as_ref()
        .and_then(|m| m.get("has_relic_lure"))
        .and_then(serde_json::Value::as_bool)
        .unwrap_or(false);
    let relic_lure_places: Vec<String> = if has_relic_lure {
        db.items
            .iter()
            .filter_map(|(_, it)| {
                let is_lure = it
                    .extras
                    .get("relic_lure")
                    .and_then(serde_json::Value::as_bool)
                    .unwrap_or(false);
                if is_lure {
                    it.extras
                        .get("place_id")
                        .and_then(serde_json::Value::as_str)
                        .filter(|pl_s| {
                            crate::data_cache::parse_place_id_any(pl_s)
                                .and_then(|id| db.places.get(id))
                                .is_some_and(|pl| {
                                    !pl.hidden.unwrap_or(false)
                                        && pl
                                            .open
                                            .as_ref()
                                            .and_then(serde_json::Value::as_bool)
                                            .unwrap_or(true)
                                })
                        })
                        .map(str::to_owned)
                } else {
                    None
                }
            })
            .collect()
    } else {
        Vec::new()
    };

    // 1. Single cache-warm pass over living cultivators: sort once, then collect
    //    travel arrivals, due evals, forced/eligible arc entries, and milestone candidates.
    let mut living: Vec<PersonId> = db.living().to_vec();
    if !living.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
        living.sort_by(|a, b| a.cmp_numeric(*b));
    }

    let floor_sets = tier_cadence::collect_floor_sets(db, ctx.player_id);

    let mut sorted_ambitions: Vec<&AmbitionDef> = active_cfg.ambitions.iter().collect();
    sorted_ambitions.sort_by(|a, b| a.id.cmp(&b.id));

    let mut arrivals: Vec<(PersonId, String, String)> = Vec::new();
    let mut legacy_travel_norms: Vec<(PersonId, String, i64)> = Vec::new();
    let mut forced_arcs: Vec<(PersonId, String)> = Vec::new();
    let mut eligible_arc_pool: Vec<PersonId> = Vec::with_capacity(living.len());
    let mut milestone_candidates: Vec<(PersonId, bool, i64)> = Vec::new();
    let world_pull = ambition_pull::WorldPullSnapshot::from_db(db);
    let target_pools = travel_targets::TravelTargetPools::from_db(db, &world_pull);
    let tie_masks = ambition_pull::collect_tie_masks(db);

    struct PendingEval<'a> {
        pid: PersonId,
        floor_tier: i32,
        eff_tier: i32,
        eval_due: bool,
        should_soft_demote: bool,
        chosen_goal: &'a str,
        cooldown_seasons: i64,
        start_travel: Option<(String, i64)>,
    }
    let mut pending_evals: Vec<PendingEval<'_>> = Vec::with_capacity(living.len() / 3 + 16);
    let reloc_protected_set = collect_reloc_protected(db, ctx.player_id);

    for &pid in &living {
        let Some(person) = db.people.get(pid) else {
            continue;
        };
        if !person.alive || person.is_beast || person.is_player {
            continue;
        }
        let ag = person.agent.as_ref().and_then(serde_json::Value::as_object);
        let mut arriving_now = false;
        if let Some(travel) = ag
            .and_then(|m| m.get("travel"))
            .and_then(serde_json::Value::as_object)
        {
            let (dest, arrive, needs_norm) =
                travel::read_travel_dest_and_arrive(travel, ctx.abs_season);
            if arrive <= ctx.abs_season {
                let goal_id = travel
                    .get("goal_id")
                    .and_then(serde_json::Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                arrivals.push((pid, dest, goal_id));
                arriving_now = true;
            } else {
                if needs_norm {
                    legacy_travel_norms.push((pid, dest, arrive));
                }
                // Skip in-transit NPCs so they are never rerouted or have `state` overwritten mid-journey (R2-06 P1-17).
                continue;
            }
        }
        if !person.extras.is_empty()
            && let Some(fam) = person
                .extras
                .get("forced_arc_family")
                .and_then(serde_json::Value::as_str)
                .filter(|s| !s.is_empty())
        {
            forced_arcs.push((pid, fam.to_owned()));
        }
        if !claims.is_claimed(pid, None) {
            eligible_arc_pool.push(pid);
        }
        let is_sc = person.cast_key.as_deref().is_some_and(|s| !s.is_empty());
        let has_active_ms = ag
            .and_then(|m| m.get("milestone"))
            .is_some_and(serde_json::Value::is_object);
        if has_active_ms {
            milestone_candidates.push((pid, is_sc, -1));
        } else if is_sc || person.realm_index >= 3 {
            let last_n = ag
                .and_then(|m| m.get("last_notable_season"))
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(-1);
            if milestones::is_milestone_due(person, pid, is_sc, last_n, ctx.abs_season, ctx.seed) {
                milestone_candidates.push((pid, is_sc, last_n));
            }
        }
        // Skip eval/travel on arrival ticks so newly arrived NPCs never plan from stale origin.
        if arriving_now {
            continue;
        }

        let floor = tier_cadence::derived_floor_fast(person, pid, &floor_sets);
        let sticky = ag
            .and_then(|m| m.get("sticky_tier"))
            .and_then(serde_json::Value::as_i64)
            .unwrap_or(2)
            .clamp(0, 2) as i32;
        let eff = floor.clamp(0, 2).min(sticky);
        let promoted_now = ag
            .and_then(|m| m.get("promoted_season"))
            .and_then(serde_json::Value::as_i64)
            == Some(ctx.abs_season);
        let cad = active_cfg.cadences[eff.clamp(0, 2) as usize].max(1);
        let eval_due = promoted_now
            || sim_core::gmath::posmod(
                ctx.abs_season + i64::from(tier_cadence::agent_phase_id_u32(pid.as_u32())),
                cad,
            ) == 0;
        let demote = if sticky >= 2 || sticky >= floor.clamp(0, 2) {
            false
        } else {
            let last_notable = ag
                .and_then(|m| m.get("last_notable_season"))
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(-1);
            last_notable >= 0
                && (ctx.abs_season - last_notable) >= active_cfg.demote_idle_seasons.max(1)
        };
        if !eval_due && !demote {
            continue;
        }
        if !eval_due {
            pending_evals.push(PendingEval {
                pid,
                floor_tier: floor,
                eff_tier: eff,
                eval_due: false,
                should_soft_demote: demote,
                chosen_goal: GOAL_CULTIVATE_DILIGENTLY,
                cooldown_seasons: 0,
                start_travel: None,
            });
            continue;
        }
        let reloc_prot = reloc_protected_set.contains_key(&pid);
        let picked = ambition::select_ambition_fast_with_travel(
            person,
            &sorted_ambitions,
            ambition::AmbitionSelectCtx {
                tier: eff,
                abs_season: ctx.abs_season,
                purse_stones: db.ledger.person_balance(pid),
                pid_str: &person.id,
                game_seed: ctx.seed,
                reloc_protected: reloc_prot,
                tie_mask: tie_masks.get(&pid).copied().unwrap_or(0),
                world_pull: Some(&world_pull),
            },
        );
        let goal = picked.id;
        let wants_travel = goal != GOAL_CULTIVATE_DILIGENTLY
            && !claims.is_claimed(pid, None)
            && picked.requires_travel;
        let dest = if wants_travel {
            target_pools
                .pick_destination(
                    db,
                    &travel_targets::DestPickCtx {
                        person,
                        pid,
                        goal,
                        pull: &world_pull,
                        relic_lures: &relic_lure_places,
                        seed: ctx.seed,
                        abs_season: ctx.abs_season,
                    },
                )
                .and_then(|cand_str| {
                    let origin = person.location_id.as_deref().unwrap_or("");
                    if cand_str.is_empty() || origin == cand_str {
                        return None;
                    }
                    matrix
                        .eta_seasons(
                            origin,
                            &cand_str,
                            person.realm_index,
                            active_cfg.max_travel_seasons,
                        )
                        .map(|eta| (cand_str, eta.clamp(1, active_cfg.max_travel_seasons.max(1))))
                })
        } else {
            None
        };
        pending_evals.push(PendingEval {
            pid,
            floor_tier: floor,
            eff_tier: eff,
            eval_due: true,
            should_soft_demote: demote,
            chosen_goal: goal,
            cooldown_seasons: picked.cooldown_seasons,
            start_travel: dest,
        });
    }

    // 2. Commit travel arrivals and normalize any legacy v1 travelers (`RC4B-P1-16`).
    for (pid, dest, arrive) in legacy_travel_norms {
        travel::normalize_legacy_travel_in_place(db, pid, &dest, arrive);
    }
    res.arrived_count = arrivals.len();
    for (pid, dest, goal_id) in arrivals {
        let mut arrived_sr_delve = false;
        if let Some(pl_id) = dest
            .strip_prefix("pl")
            .or_else(|| dest.strip_prefix('l'))
            .and_then(|s| s.parse::<u32>().ok())
            .and_then(sim_core::PlaceId::from_u32)
            && let Some(pl) = db.places.get(pl_id)
        {
            arrived_sr_delve =
                pl.kind.as_deref() == Some("secret_realm") && goal_id == "explore_secret_realm";
            let _ = db.set_person_location(pid, Some(pl_id));
        }
        if arrived_sr_delve {
            let _ = sim_world::demographics::grant_breakthrough_catalyst(
                db,
                pid,
                0.08,
                10.0,
                10,
                "secret_realm_delve",
            );
        }
        clear_travel(db, pid);
    }

    // 3. Apply due evaluations, soft demotions, and travel launches.
    for ev in pending_evals {
        let PendingEval {
            pid,
            floor_tier,
            mut eff_tier,
            eval_due,
            should_soft_demote,
            chosen_goal,
            cooldown_seasons,
            start_travel,
        } = ev;

        let Some(p) = db.people.get_mut(pid) else {
            continue;
        };
        if eval_due {
            res.evaluated_count += 1;
            tier_sync::prune_expired_goal_cooldowns(p, ctx.abs_season);
            // Honor God Mode `blessed_bloodline` cultivation bonus with bottleneck cap (`RC15-4B-P2-09`).
            if !p.extras.is_empty()
                && let Some(bb) = p.extras.get("blessed_bloodline")
            {
                let bonus = bb
                    .get("cult_bonus")
                    .and_then(serde_json::Value::as_f64)
                    .unwrap_or(0.15)
                    .clamp(0.0, 2.0);
                let delta = 10.0 * bonus * (1.0 + p.realm_index.max(0) as f64);
                let default_gd = GameData::default();
                let cached_gd = crate::data_cache::get_cached_story_data();
                let gd_ref = cached_gd.as_ref().map_or(&default_gd, |c| &c.facts.rules);
                let step = sim_rules::cultivation::rules::tu_vi_step_plan(p, gd_ref, delta);
                p.level = step.level;
                p.stage = step.stage;
                p.tu_vi = step.tu_vi;
                p.level_peak = p.level_peak.max(p.level);
            }
        }
        if should_soft_demote {
            eff_tier = tier_sync::apply_soft_demotion(p, floor_tier, ctx.abs_season);
        }
        if !eval_due {
            continue;
        }

        // Zero-byte idle Tier-2 omission (`RC15-4B-P2-09`): drop `agent` when clean, otherwise
        // still reset `state = STATE_IDLE` and clear stale `ambitions`.
        if chosen_goal == GOAL_CULTIVATE_DILIGENTLY && eff_tier >= 2 {
            let can_clear = p
                .agent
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
                        && ag
                            .get("last_notable_season")
                            .and_then(serde_json::Value::as_i64)
                            .is_none_or(|v| v < 0)
                        && ag
                            .get("promoted_season")
                            .and_then(serde_json::Value::as_i64)
                            .is_none_or(|v| v < 0)
                });
            if can_clear {
                p.agent = None;
            } else {
                tier_sync::reset_idle_agent_state(p);
            }
            continue;
        }

        if tier_sync::apply_eval_state(
            p,
            eff_tier,
            chosen_goal,
            cooldown_seasons,
            start_travel,
            ctx.abs_season,
        ) {
            res.traveled_started += 1;
        }
    }

    // 4. Co-location encounters (non-arc claims exclusion, shortlist/hook weights, escape mitigation).
    let coloc_cfg = colocation::ColocationConfig {
        max_encounters: active_cfg.max_encounters_per_season,
        per_place_cap: active_cfg.max_coloc_per_place,
        max_shortlist: active_cfg.max_coloc_shortlist,
        encounter_chance: active_cfg.coloc_encounter_chance,
        upset_threshold: active_cfg.upset_threshold,
        base_hook_prob: &active_cfg.coloc_base_hook_prob,
        outcome_weights: &active_cfg.coloc_outcome_weights,
        outcome_weights_by_hook: &active_cfg.coloc_outcome_weights_by_hook,
        base_fatal_by_kind: &active_cfg.arc_base_fatal_by_kind,
        realm_escape: active_cfg.arc_realm_escape,
    };
    let coloc = colocation::resolve_colocations_with_claims(db, &coloc_cfg, Some(claims), ctx);
    res.encounters = coloc.encounters;
    res.duels += coloc.duels;
    res.deaths += coloc.deaths;
    res.event_ids.extend(coloc.event_ids);

    // 5. Emergent multi-stage NPC arcs (honors `forced_arc_family` & `npc_emergent_arcs.json`).
    let mut arc_engine = NpcArcEngine::new(active_cfg.arc_hard_max, active_cfg.upset_threshold)
        .with_tuning(
            active_cfg.arc_stage_max_seasons,
            active_cfg.arc_recent_closed_cap,
            active_cfg.arc_base_advance,
            active_cfg.arc_base_fatal_prob,
        )
        .with_stage_and_mortality(
            active_cfg.arc_base_advance_by_stage,
            active_cfg.arc_base_fatal_by_kind.clone(),
            active_cfg.arc_realm_escape,
            active_cfg.arc_cast_early_buffer_max,
            active_cfg.arc_cast_early_buffer_end_year,
            active_cfg.arc_cast_early_buffer_span_years,
        )
        .with_seeding_caps(active_cfg.arc_max_new_per_season, active_cfg.arc_warmup_cap);
    let arc_res =
        arc_engine.tick_season_precollected(db, forced_arcs, &mut eligible_arc_pool, claims, ctx);
    res.duels += arc_res.duels;
    res.deaths += arc_res.deaths;
    res.event_ids.extend(arc_res.event_ids);

    // 6. Notable/Special-Cast milestones (multi-season duration + ActorClaims lock, `RC6-04-P2-30`).
    let mut ms_res = MilestoneResult::default();
    milestones::step_milestones_precollected(
        db,
        milestone_candidates,
        claims,
        (active_cfg.milestone_dur_min, active_cfg.milestone_dur_max),
        ctx,
        &mut ms_res,
    );
    res.milestones_started = ms_res.started;
    res.milestones_resolved = ms_res.resolved;
    res.event_ids.extend(ms_res.event_ids);

    res
}

fn collect_reloc_protected(
    db: &WorldDb,
    player_id: Option<PersonId>,
) -> sim_core::OrdMap<PersonId, ()> {
    let mut out = sim_core::OrdMap::new();
    let Some(pl_pid) = player_id else {
        return out;
    };
    let pl_str = pl_pid.to_string();
    for &tid in db.ties_by_person(pl_pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let Some(other) = sim_world::ties::ties_ops::other_endpoint(tie, pl_pid) else {
            continue;
        };
        let strong_pin = tie
            .pin
            .as_ref()
            .and_then(serde_json::Value::as_object)
            .is_some_and(|m| {
                m.get("dao_lu").and_then(serde_json::Value::as_bool) == Some(true)
                    || m.get("ket_nghia").and_then(serde_json::Value::as_bool) == Some(true)
                    || m.get("companion").and_then(serde_json::Value::as_bool) == Some(true)
                    || m.get("kin").and_then(serde_json::Value::as_bool) == Some(true)
                    || m.get("su_do")
                        .and_then(serde_json::Value::as_str)
                        .is_some_and(|s| !s.is_empty())
            });
        if strong_pin {
            out.insert(other, ());
        }
    }
    for (_, q) in db.quests.iter() {
        let st = q
            .fields
            .get("status")
            .or_else(|| q.fields.get("state"))
            .and_then(serde_json::Value::as_str)
            .unwrap_or("");
        if !matches!(st, "active" | "accepted" | "open" | "orphaned") {
            continue;
        }
        let q_pl = q
            .fields
            .get("player_id")
            .and_then(serde_json::Value::as_str)
            .unwrap_or("");
        if !q_pl.is_empty() && q_pl != pl_str {
            continue;
        }
        for key in ["issuer_id", "target_id", "adversary_id"] {
            if let Some(pid) = q
                .fields
                .get(key)
                .and_then(serde_json::Value::as_str)
                .and_then(|s| s.parse::<PersonId>().ok())
            {
                out.insert(pid, ());
            }
        }
    }
    for st in db.event_store.active_stories() {
        if let Some(obj) = st.scopes.as_object() {
            for val in obj.values() {
                if let Some(pid) = val.as_str().and_then(|s| s.parse::<PersonId>().ok()) {
                    out.insert(pid, ());
                }
            }
        }
    }
    out
}
