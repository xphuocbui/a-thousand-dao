//! Ratings panel compilation, matchmade pair jobs, and Step 7 scheduling split from
//! `ticker/gd_bridge_ratings.rs` so every production file stays `<= 780` LOC (`RC-W5AR8-03`).

use std::collections::BTreeSet;

use sim_combat::ranking::{PanelJobIn, PanelKnobs};
use sim_core::PersonId;
use sim_data::{GameData, RatingRecord};
use sim_state::{SessionState, WorldDb};
use sim_world::rating_bg_compile::{PairJob, RatingBudgetConfig, SeasonBatchInput};

use super::gd_bridge_ratings::{
    resolve_rating_budget_cfg, select_live_ratings_batch_ids_with_dirty,
};
use super::{CachedRatingsEnv, build_static_ratings_ladder};
use crate::ticker::WorldTickerRuntime;
use crate::views::fight::fight_compile::{
    CompileGraphs, compile_person_profile_with_env_for_ranking, get_or_compile_combat_env_arc,
};

/// Reads the `PanelKnobs` from `combat_rankings.json` (`16/64/8/4/32`, `RC15-5B-05`).
#[must_use]
pub(crate) fn panel_knobs_from_gd(gd: &GameData) -> PanelKnobs {
    let cfg = &gd.combat_rankings.config;
    let int = |k: &str, d: i32| {
        cfg.get(k)
            .and_then(sim_data::DataVal::as_i64)
            .map_or(d, |v| v.clamp(1, i64::from(i32::MAX)) as i32)
    };
    PanelKnobs {
        warm_step: int("warm_step", 16),
        cold_step: int("cold_step", 64),
        probe_fights: int("probe_fights", 8),
        coarse_probe_fights: int("coarse_probe_fights", 4),
        coarse_bracket: int("coarse_bracket", 32),
        prior_games: cfg
            .get("prior_games")
            .and_then(sim_data::DataVal::as_f64)
            .unwrap_or(1.0),
    }
}

/// `observer_mode.json:ratings.observer_provisional_coarse_below_realm` (default `2`).
#[must_use]
pub(crate) fn provisional_coarse_below_realm(gd: &GameData) -> i64 {
    gd.observer_mode
        .ratings
        .get("observer_provisional_coarse_below_realm")
        .and_then(sim_data::DataVal::as_i64)
        .unwrap_or(2)
}

/// Nearest ladder rung `k` for `rating` on `realm` (`rating_batch` warm-start seed).
#[must_use]
pub(crate) fn nearest_rung(
    ladder: &sim_combat::ranking::LadderData,
    realm: usize,
    rating: f64,
) -> i32 {
    let row = ladder.ladder_row(realm);
    let best = row
        .iter()
        .enumerate()
        .min_by(|a, b| (a.1 - rating).abs().total_cmp(&(b.1 - rating).abs()))
        .map_or(0, |(i, _)| i);
    ladder.k_min + best as i32
}

/// Per-fighter `(coarse, warm, start_k)` for one panel job (`RC15-5B-05`/`-06` shared logic).
#[must_use]
pub(crate) fn panel_mode(
    ladder: &sim_combat::ranking::LadderData,
    rec: Option<&RatingRecord>,
    realm: usize,
    coarse: bool,
) -> (bool, bool, i32) {
    let warm = !coarse
        && rec.is_some_and(|r| {
            r.realm == Some(realm as i64) && (r.base.is_some() || r.prev.is_some())
        });
    let start_k = match rec {
        Some(r) if warm => {
            let cur = r
                .base
                .map_or_else(|| r.prev.unwrap_or(0.0), |b| b + r.offset.unwrap_or(0.0));
            nearest_rung(ladder, realm, cur)
        }
        _ => 0,
    };
    (coarse, warm, start_k)
}

/// Builds matchmade per-realm pair jobs from `combat_rankings.json:match_fights/match_window`,
/// capped at `cap` jobs so live ticks stay fast (`RC15-5B-05`).
#[must_use]
pub(crate) fn matchmade_pair_jobs(
    gd: &GameData,
    panel_jobs: &[PanelJobIn],
    cap: usize,
) -> Vec<PairJob> {
    let cfg = &gd.combat_rankings.config;
    let per_realm: Vec<i64> = cfg
        .get("match_fights")
        .and_then(sim_data::DataVal::as_list)
        .map(|l| l.iter().filter_map(sim_data::DataVal::as_i64).collect())
        .unwrap_or_else(|| vec![2, 4, 4, 0, 0]);
    let window = cfg
        .get("match_window")
        .and_then(sim_data::DataVal::as_i64)
        .map_or(5, |v| v.max(1) as usize);
    let mut out: Vec<PairJob> = Vec::new();
    let mut seen = BTreeSet::new();
    for (realm, &fights) in per_realm.iter().enumerate() {
        let idxs: Vec<usize> = (0..panel_jobs.len())
            .filter(|&i| panel_jobs[i].realm == realm)
            .collect();
        let n = idxs.len();
        let m = usize::try_from(fights.max(0)).unwrap_or(0).min(window);
        if n < 2 || m == 0 {
            continue;
        }
        for (pos, &a) in idxs.iter().enumerate() {
            for off in 1..=m.min(n - 1) {
                let b = idxs[(pos + off) % n];
                let (lo, hi) = (a.min(b), a.max(b));
                if out.len() >= cap || !seen.insert((lo, hi)) {
                    continue;
                }
                out.push(PairJob {
                    lo_id: panel_jobs[lo].id.clone(),
                    hi_id: panel_jobs[hi].id.clone(),
                    a_idx: lo,
                    b_idx: hi,
                    duel_idx: 0,
                    as_a: true,
                });
            }
        }
    }
    out
}

/// Builds an amortized live `T-1` ratings batch by compiling REAL living `WorldDb` fighters
/// through `compile_person_profile_with_env_for_ranking(..., true)` (`RC14-5B-06`, `RC14-5B-29`).
pub(crate) fn build_live_ratings_batch(
    db: &WorldDb,
    gd: &GameData,
    chosen: &[PersonId],
    cached: CachedRatingsEnv<'_>,
    seed: u64,
    abs_s: i64,
) -> Option<SeasonBatchInput> {
    if chosen.is_empty() {
        return None;
    }
    let fallback_env;
    let (k, lib) = match cached.combat_env {
        Some(pair) => pair,
        None => {
            fallback_env = get_or_compile_combat_env_arc(gd).ok()?;
            (fallback_env.0.as_ref(), fallback_env.1.as_ref())
        }
    };
    let graphs = CompileGraphs {
        dao_graph: cached.dao_graph,
        mastery_idx: cached.mastery_idx,
        way_catalog: cached.way_catalog,
        equip_config: cached.equip_config,
        cong_phap_config: cached.cong_phap_config,
        trait_effects: cached.trait_effects,
        ..CompileGraphs::default()
    };
    let ladder = match cached.ladder {
        Some(l) => l.clone(),
        None => build_static_ratings_ladder(gd)?,
    };
    let below = provisional_coarse_below_realm(gd);
    let mut profiles = Vec::with_capacity(chosen.len());
    let mut panel_jobs = Vec::with_capacity(chosen.len());
    for &pid in chosen {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let Ok(prof) = compile_person_profile_with_env_for_ranking(p, db, gd, k, lib, graphs, true)
        else {
            continue;
        };
        let r = prof.realm.min(4);
        let coarse = cached.observer_mode && !p.is_player && (r as i64) < below;
        let (coarse, warm, start_k) =
            panel_mode(&ladder, db.ratings.get(&pid.to_string()), r, coarse);
        panel_jobs.push(PanelJobIn {
            profile: prof.clone(),
            id: pid.to_string(),
            realm: r,
            warm,
            start_k,
            coarse,
            counts: Vec::new(),
        });
        profiles.push(prof);
    }
    if profiles.is_empty() {
        return None;
    }
    let (live_budget, _) = resolve_rating_budget_cfg(gd, cached.observer_mode);
    let pair_jobs = matchmade_pair_jobs(gd, &panel_jobs, (live_budget / 100).clamp(16, 256));
    Some(SeasonBatchInput {
        season: abs_s,
        game_seed: seed as i64,
        constants: k.clone(),
        ladder,
        profiles,
        pair_jobs,
        panel_jobs,
        knobs: panel_knobs_from_gd(gd),
        budget: RatingBudgetConfig {
            live_budget,
            stress_budget: live_budget.max(6_000),
        },
        stress_mode: false,
    })
}

/// Inputs for [`run_step7_ratings`].
pub(crate) struct Step7RatingsArgs<'a> {
    pub db: &'a mut WorldDb,
    pub gd: &'a GameData,
    pub session: &'a mut SessionState,
    pub runtime: &'a mut WorldTickerRuntime,
    pub seed: u64,
    pub cur_abs: i64,
    pub period: u32,
    pub observer_only: bool,
    pub dirty_for_ratings: &'a BTreeSet<u32>,
}

/// Executes Step 7 T-1 lag ratings batch scheduling (`ticker/mod.rs` extraction, `<= 780` LOC).
pub(crate) fn run_step7_ratings(args: Step7RatingsArgs<'_>) {
    let Step7RatingsArgs {
        db,
        gd,
        session,
        runtime,
        seed,
        cur_abs,
        period,
        observer_only,
        dirty_for_ratings,
    } = args;
    let (_, panel_share) = resolve_rating_budget_cfg(gd, observer_only);
    runtime.rating_service.set_panel_budget_share(panel_share);
    // R2-03 N23 / R2-05 P1-8: include ALL living non-beast fighters (player & cast first).
    let mut panel_ids: Vec<PersonId> = db
        .living()
        .iter()
        .copied()
        .filter(|&pid| db.people.get(pid).is_some_and(|p| p.alive && !p.is_beast))
        .collect();
    panel_ids.sort_by(|&a, &b| {
        let prio = |id: PersonId| {
            db.people.get(id).map_or(2u8, |p| {
                if p.is_player {
                    0
                } else if p.cast_key.is_some() {
                    1
                } else {
                    2
                }
            })
        };
        prio(a).cmp(&prio(b)).then_with(|| a.cmp_numeric(b))
    });
    runtime.last_panel_ids = panel_ids;
    let batch_ids = select_live_ratings_batch_ids_with_dirty(
        db,
        gd,
        &runtime.last_panel_ids,
        cur_abs,
        period,
        observer_only,
        dirty_for_ratings,
    );
    if !batch_ids.is_empty() {
        crate::ticker::runtime::ensure_way_catalog_for_people(runtime, gd, db, &batch_ids);
    }
    let env = CachedRatingsEnv {
        combat_env: runtime
            .cached_combat_env
            .as_ref()
            .map(|(k, lib)| (k.as_ref(), lib.as_ref())),
        ladder: runtime.cached_ratings_ladder.as_deref(),
        dao_graph: runtime.graph_cache.dao_graph(),
        mastery_idx: runtime.graph_cache.mastery_index(),
        way_catalog: runtime.graph_cache.way_catalog_if_loaded(),
        equip_config: runtime.graph_cache.equip_config(),
        cong_phap_config: runtime.graph_cache.cong_phap_config(),
        trait_effects: runtime.graph_cache.trait_effects(),
        observer_mode: observer_only,
    };
    if let Some(batch) = build_live_ratings_batch(db, gd, &batch_ids, env, seed, cur_abs) {
        let live_b = batch.budget.live_budget as i64;
        let panel_b = ((batch.budget.live_budget as f64) * panel_share).round() as i64;
        runtime
            .rating_service
            .start_ratings_batch_with_db(db, &batch);
        let mut exported = runtime.rating_service.export_pending_batch();
        exported.budget = live_b;
        exported.panel_budget = panel_b;
        session.rating_pending = exported;
    }
}
