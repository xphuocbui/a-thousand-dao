//! `S8_3_agency` (ADR-0017: zero `session.rng` draws) and `S10b_dynamic_ages`.
//!
//! [`tick_s8_3_agency`] statically accepts NO `&mut GodotPcg32` parameter — every stochastic
//! choice uses a local FNV-1a keyed [`sim_core::GodotPcg32`] stream over canonically sorted IDs.

pub mod ambition;
pub mod arcs;
pub mod colocation;
pub mod config_loader;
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
    tick_s8_3_agency_cached(db, claims, active_cfg, ctx)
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

    let mut named_owners = vec![false; db.people.next_id() as usize + 1];
    for &iid in db.items_by_named() {
        if let Some(owner) = db.items.get(iid).and_then(|it| it.owner_id.as_deref())
            && let Ok(pid) = owner.parse::<PersonId>()
        {
            let idx = pid.as_u32() as usize;
            if idx < named_owners.len() {
                named_owners[idx] = true;
            }
        }
    }

    let mut sorted_ambitions: Vec<&AmbitionDef> = active_cfg.ambitions.iter().collect();
    sorted_ambitions.sort_by(|a, b| a.id.cmp(&b.id));

    let mut all_places: Vec<sim_core::PlaceId> = Vec::new();
    let mut all_places_loaded = false;
    let mut arrivals: Vec<(PersonId, String)> = Vec::new();
    let mut forced_arcs: Vec<(PersonId, String)> = Vec::new();
    let mut eligible_arc_pool: Vec<PersonId> = Vec::with_capacity(living.len());
    let mut milestone_candidates: Vec<(PersonId, bool, i64)> = Vec::new();

    struct PendingEval<'a> {
        pid: PersonId,
        floor_tier: i32,
        eff_tier: i32,
        eval_due: bool,
        should_soft_demote: bool,
        chosen_goal: &'a str,
        start_travel: Option<(String, i64)>,
    }
    let mut pending_evals: Vec<PendingEval<'_>> = Vec::with_capacity(living.len() / 3 + 16);

    for &pid in &living {
        let Some(person) = db.people.get(pid) else {
            continue;
        };
        if !person.alive || person.is_beast || person.is_player {
            continue;
        }
        let ag = person.agent.as_ref().and_then(serde_json::Value::as_object);
        if let Some(travel) = ag
            .and_then(|m| m.get("travel"))
            .and_then(serde_json::Value::as_object)
        {
            let arrive = travel
                .get("arrive_season")
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(i64::MAX);
            if arrive <= ctx.abs_season {
                let dest = travel
                    .get("dest")
                    .and_then(serde_json::Value::as_str)
                    .unwrap_or("")
                    .to_owned();
                arrivals.push((pid, dest));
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
        if is_sc || person.realm_index >= 3 {
            let last_n = ag
                .and_then(|m| m.get("last_notable_season"))
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(-1);
            let salt = pid
                .as_u32()
                .wrapping_mul(0x9E37_79B1)
                .wrapping_add((last_n.max(0) as u32).wrapping_mul(0x85EB_CA6B));
            let salt = salt ^ (salt >> 15);
            let target_wait = 15_i64 + i64::from(salt % 9);
            let due_ms = if last_n < 0 {
                (ctx.abs_season + i64::from(pid.as_u32())).rem_euclid(target_wait) == 0
            } else {
                ctx.abs_season - last_n >= target_wait
            };
            if due_ms {
                milestone_candidates.push((pid, is_sc, last_n));
            }
        }

        let floor = tier_cadence::derived_floor_fast(person, pid, &named_owners);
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
                ctx.abs_season + i64::from(tier_cadence::agent_phase_id(&person.id)),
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
                start_travel: None,
            });
            continue;
        }
        let goal = ambition::select_ambition_fast(
            person,
            eff,
            ctx.abs_season,
            &sorted_ambitions,
            db.ledger.person_balance(pid),
            &person.id,
            ctx.seed,
        );
        let wants_travel = goal != GOAL_CULTIVATE_DILIGENTLY
            && !claims.is_claimed(pid, None)
            && matches!(
                goal,
                "explore_secret_realm" | "seek_treasure" | "trade_or_auction" | "wander_for_fate"
            );
        let dest = if wants_travel {
            if !all_places_loaded {
                all_places = db.places.iter().map(|(id, _)| id).collect();
                if !all_places.is_sorted_by(|a, b| a.cmp_numeric(*b).is_le()) {
                    all_places.sort_by(|a, b| a.cmp_numeric(*b));
                }
                all_places_loaded = true;
            }
            if !all_places.is_empty() {
                let mut h = sim_core::rng::FNV1A_32_OFFSET_BASIS;
                h = sim_core::rng::fnv1a_32_continue(h, b"agency_dest:");
                h = ambition::hash_u64_dec(h, ctx.seed);
                h = sim_core::rng::fnv1a_32_continue(h, b":");
                h = ambition::hash_i64_dec(h, ctx.abs_season);
                h = sim_core::rng::fnv1a_32_continue(h, b":");
                h = sim_core::rng::fnv1a_32_continue(h, person.id.as_bytes());
                let cand_str = if !relic_lure_places.is_empty() && goal == "seek_treasure" {
                    relic_lure_places[(h as usize) % relic_lure_places.len()].as_str()
                } else {
                    let cand_id = all_places[(h as usize) % all_places.len()];
                    db.places.get(cand_id).map_or("", |p| p.id.as_str())
                };
                if !cand_str.is_empty() && person.location_id.as_deref() != Some(cand_str) {
                    let origin = person.location_id.as_deref().unwrap_or("");
                    matrix
                        .eta_seasons(
                            origin,
                            cand_str,
                            person.realm_index,
                            active_cfg.max_travel_seasons,
                        )
                        .map(|eta| {
                            (
                                cand_str.to_owned(),
                                eta.clamp(1, active_cfg.max_travel_seasons.max(1)),
                            )
                        })
                } else {
                    None
                }
            } else {
                None
            }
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
            start_travel: dest,
        });
    }

    // 2. Commit travel arrivals first (exact original ordering relative to `launch_travel`).
    res.arrived_count = arrivals.len();
    for (pid, dest) in arrivals {
        if let Some(pl_id) = dest
            .strip_prefix("pl")
            .or_else(|| dest.strip_prefix('l'))
            .and_then(|s| s.parse::<u32>().ok())
            .and_then(sim_core::PlaceId::from_u32)
        {
            let _ = db.set_person_location(pid, Some(pl_id));
        }
        clear_travel(db, pid);
    }

    // 3. Apply due evaluations, soft demotions, and travel launches.
    for ev in pending_evals {
        let PendingEval {
            pid,
            floor_tier,
            eff_tier,
            eval_due,
            should_soft_demote,
            chosen_goal,
            start_travel,
        } = ev;

        let Some(p) = db.people.get_mut(pid) else {
            continue;
        };
        if eval_due {
            res.evaluated_count += 1;
            // Honor God Mode `blessed_bloodline` cultivation bonus on evaluated living cultivators.
            if !p.extras.is_empty()
                && let Some(bb) = p.extras.get("blessed_bloodline")
            {
                let bonus = bb
                    .get("cult_bonus")
                    .and_then(serde_json::Value::as_f64)
                    .unwrap_or(0.15);
                p.tu_vi += 10.0 * bonus * (1.0 + p.realm_index.max(0) as f64);
            }
        }
        if should_soft_demote
            && let Some(ag) = p.agent.as_mut().and_then(serde_json::Value::as_object_mut)
        {
            let floor_c = floor_tier.clamp(0, 2);
            let cur = ag
                .get("sticky_tier")
                .and_then(serde_json::Value::as_i64)
                .unwrap_or(2)
                .clamp(0, 2) as i32;
            let next = (cur + 1).min(floor_c).min(2);
            ag.insert(
                "sticky_tier".to_owned(),
                serde_json::Value::Number(i64::from(next).into()),
            );
            ag.insert(
                "tier".to_owned(),
                serde_json::Value::Number(i64::from(next).into()),
            );
        }
        if !eval_due {
            continue;
        }

        // Zero-byte idle Tier-2 omission: drop `agent` when cultivating with no travel/arc/cooldowns.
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
                });
            if can_clear {
                p.agent = None;
            }
            continue;
        }

        if let Some((dest, eta)) = start_travel {
            if p.alive && !p.is_player && !p.is_beast {
                let origin = p.location_id.clone().unwrap_or_default();
                let ag_val = p
                    .agent
                    .get_or_insert_with(|| serde_json::Value::Object(serde_json::Map::new()));
                if let Some(ag) = ag_val.as_object_mut() {
                    ag.insert(
                        "state".to_owned(),
                        serde_json::Value::String(STATE_TRAVELING.to_owned()),
                    );
                    ag.insert(
                        "travel".to_owned(),
                        serde_json::json!({
                            "origin": origin,
                            "dest": dest,
                            "goal_id": chosen_goal,
                            "depart_season": ctx.abs_season,
                            "arrive_season": ctx.abs_season + eta,
                        }),
                    );
                    res.traveled_started += 1;
                }
            }
        } else {
            let state_str = if chosen_goal == GOAL_CULTIVATE_DILIGENTLY {
                STATE_IDLE
            } else {
                STATE_PURSUING_LOCAL
            };
            let agent_val = p
                .agent
                .get_or_insert_with(|| serde_json::Value::Object(serde_json::Map::new()));
            if let Some(agent_obj) = agent_val.as_object_mut() {
                if agent_obj.get("tier").and_then(serde_json::Value::as_i64)
                    != Some(i64::from(eff_tier))
                {
                    agent_obj.insert(
                        "tier".to_owned(),
                        serde_json::Value::Number(i64::from(eff_tier).into()),
                    );
                }
                if !agent_obj.contains_key("sticky_tier") {
                    agent_obj.insert(
                        "sticky_tier".to_owned(),
                        serde_json::Value::Number(2.into()),
                    );
                }
                if agent_obj.get("state").and_then(serde_json::Value::as_str) != Some(state_str) {
                    agent_obj.insert(
                        "state".to_owned(),
                        serde_json::Value::String(state_str.to_owned()),
                    );
                }
                let mut reused_amb = false;
                if let Some(serde_json::Value::Array(arr)) = agent_obj.get_mut("ambitions")
                    && arr.len() == 1
                    && let Some(entry) = arr[0].as_object_mut()
                {
                    reused_amb = true;
                    if entry.get("id").and_then(serde_json::Value::as_str) != Some(chosen_goal) {
                        entry.insert(
                            "id".to_owned(),
                            serde_json::Value::String(chosen_goal.to_owned()),
                        );
                        entry.insert(
                            "started_season".to_owned(),
                            serde_json::Value::Number(ctx.abs_season.into()),
                        );
                    }
                }
                if !reused_amb {
                    let mut entry = serde_json::Map::with_capacity(2);
                    entry.insert(
                        "id".to_owned(),
                        serde_json::Value::String(chosen_goal.to_owned()),
                    );
                    entry.insert(
                        "started_season".to_owned(),
                        serde_json::Value::Number(ctx.abs_season.into()),
                    );
                    agent_obj.insert(
                        "ambitions".to_owned(),
                        serde_json::Value::Array(vec![serde_json::Value::Object(entry)]),
                    );
                }
            }
        }
    }

    // 4. Co-location encounters (sworn-sibling lethal safety enforced).
    let coloc = resolve_colocations(db, active_cfg.max_encounters_per_season, ctx);
    res.encounters = coloc.encounters;
    res.duels += coloc.duels;
    res.deaths += coloc.deaths;
    res.event_ids.extend(coloc.event_ids);

    // 5. Emergent multi-stage NPC arcs (honors `forced_arc_family` & `npc_emergent_arcs.json`).
    let mut arc_engine = NpcArcEngine::new(active_cfg.arc_hard_max, active_cfg.upset_threshold);
    let arc_res =
        arc_engine.tick_season_precollected(db, forced_arcs, &mut eligible_arc_pool, claims, ctx);
    res.duels += arc_res.duels;
    res.deaths += arc_res.deaths;
    res.event_ids.extend(arc_res.event_ids);

    // 6. Notable/Special-Cast milestones.
    let mut ms_res = MilestoneResult::default();
    milestones::step_milestones_precollected(db, milestone_candidates, ctx, &mut ms_res);
    res.milestones_started = ms_res.started;
    res.milestones_resolved = ms_res.resolved;
    res.event_ids.extend(ms_res.event_ids);

    res
}
