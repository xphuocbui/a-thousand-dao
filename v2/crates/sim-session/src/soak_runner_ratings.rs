//! Real fighter ratings compilation & fight-batch helpers extracted from `soak_runner.rs`.
//!
//! Compiles real living `WorldDb` fighters (or `gd.world_history` authored cast for standalone
//! CLI runs) rather than 5 synthetic realm profiles, keeping 1T == NT bit-identical.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_combat::compiler::{compile_sim_build_json, constants_from_game_data};
use sim_combat::engine::Fight;
use sim_combat::ranking::{LadderData, PanelJobIn, build_ladder_data};
use sim_combat::types::{FightOptions, Profile};
use sim_core::{PersonId, SimError, SimResult};
use sim_data::GameData;
use sim_rules::character::traits::effects_from_game_data as trait_effects_from_gd;
use sim_rules::cultivation::cong_phap::CongPhapConfig;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::DaoWayCatalog;
use sim_rules::items::EquipConfig;
use sim_state::WorldDb;
use sim_world::rating_bg_compile::{
    PairJob, RatingBudgetConfig, SeasonBatchInput, run_batch_with_threads,
};

use crate::views::fight::fight_compile::{
    CompileGraphs, compile_person_profile_with_env_for_ranking, get_or_compile_combat_env_arc,
};
use crate::worldgen::{WorldGenOptions, generate_world};

/// Reusable compiled graph & config cache kept across soak rating batches (`RC05-P2-13`).
pub struct SoakGraphCache {
    dao_graph: Option<DaoDoGraph>,
    mastery_idx: Option<MasteryIndex>,
    way_catalog: Option<DaoWayCatalog>,
    equip_config: EquipConfig,
    cong_phap_config: CongPhapConfig,
    trait_effects: Option<sim_rules::character::traits::TraitEffects>,
}

impl SoakGraphCache {
    /// Builds compiled graph caches from `gd` and initial `db`.
    #[must_use]
    pub fn build(gd: &GameData, db: &WorldDb) -> Self {
        let dao_graph = (!gd.dao_do_map.nodes.is_empty())
            .then(|| DaoDoGraph::from_map(&gd.dao_do_map).ok())
            .flatten();
        let mastery_idx = dao_graph
            .as_ref()
            .map(|g| MasteryIndex::build(g, &gd.dao_do_masteries));
        let needs_ways = !gd.dao_ways.is_empty()
            && db.living().iter().any(|&pid| {
                db.people
                    .get(pid)
                    .is_some_and(|p| p.way_nodes_open.is_some())
            });
        let way_catalog = needs_ways.then(|| DaoWayCatalog::from_game_data_unchecked(gd));
        Self {
            dao_graph,
            mastery_idx,
            way_catalog,
            equip_config: EquipConfig::from_game_data(gd),
            cong_phap_config: CongPhapConfig::from_game_data(gd),
            trait_effects: (!gd.traits.is_empty()).then(|| trait_effects_from_gd(gd)),
        }
    }

    /// Lazily constructs `way_catalog` once any sampled fighter opens Dao Way nodes (`RC5B-P1-14`).
    pub fn ensure_way_catalog(&mut self, gd: &GameData, db: &WorldDb, pids: &[PersonId]) {
        if self.way_catalog.is_some() || gd.dao_ways.is_empty() {
            return;
        }
        let needs_ways = pids.iter().any(|&pid| {
            db.people
                .get(pid)
                .is_some_and(|p| p.way_nodes_open.is_some())
        });
        if needs_ways {
            self.way_catalog = Some(DaoWayCatalog::from_game_data_unchecked(gd));
        }
    }

    /// Returns `true` when `way_catalog` is currently populated.
    #[must_use]
    pub fn has_way_catalog(&self) -> bool {
        self.way_catalog.is_some()
    }

    fn as_graphs(&self) -> CompileGraphs<'_> {
        CompileGraphs {
            dao_graph: self.dao_graph.as_ref(),
            mastery_idx: self.mastery_idx.as_ref(),
            way_catalog: self.way_catalog.as_ref(),
            equip_config: Some(&self.equip_config),
            cong_phap_config: Some(&self.cong_phap_config),
            trait_effects: self.trait_effects.as_ref(),
            ..CompileGraphs::default()
        }
    }
}

/// Ratings dump row emitted by [`run_cast_ratings`].
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CastRatingEntry {
    /// Fighter identifier.
    pub id: String,
    /// Cultivation realm index (`0..=4`).
    pub realm: usize,
    /// Measured Elo-like base rating.
    pub base: f64,
    /// Panel fights executed.
    pub fights: i32,
    /// Probe count.
    pub probes: usize,
}

/// Complete deterministic cast-ratings report emitted by [`run_cast_ratings`].
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct CastRatingsReport {
    /// Number of threads used.
    pub workers: usize,
    /// Active data version anchor.
    pub data_version: String,
    /// Canonical SHA-256 hex digest matching `SeasonBatchResult::digest_hex`.
    pub digest_hex: String,
    /// Total pair fights executed.
    pub pair_fights: usize,
    /// Total panel fights executed.
    pub panel_fights: i32,
    /// Rated fighter rows in canonical ID order.
    pub entries: Vec<CastRatingEntry>,
}

/// One fight request row accepted by [`run_fight_batch`].
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FightBatchRequest {
    /// Optional caller correlation ID.
    #[serde(default)]
    pub id: String,
    /// Fighter A `sim_build` JSON object.
    pub fighter_a: Value,
    /// Fighter B `sim_build` JSON object.
    pub fighter_b: Value,
    /// Fight PRNG seed.
    #[serde(default)]
    pub seed: u64,
    /// Optional `fixed_order` fight option.
    #[serde(default)]
    pub fixed_order: bool,
}

/// One fight outcome row emitted by [`run_fight_batch`].
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FightBatchResult {
    /// Caller correlation ID echoed back.
    pub id: String,
    /// Fight seed used.
    pub seed: u64,
    /// Winner index (`0 = A`, `1 = B`, `2 = draw`).
    pub winner: i32,
    /// Ending code (`0 = defeat`, `1 = escape`, `2 = timeout`).
    pub ending: i32,
    /// Elapsed fight time in seconds.
    pub time_s: f64,
    /// True if fight hit time limit.
    pub timed_out: bool,
    /// Fighter A ending HP fraction (`0..=1`).
    pub a_hp_frac: f64,
    /// Fighter B ending HP fraction (`0..=1`).
    pub b_hp_frac: f64,
    /// Fighter A ending Qi fraction (`0..=1`).
    pub a_qi_frac: f64,
    /// Fighter B ending Qi fraction (`0..=1`).
    pub b_qi_frac: f64,
}

/// Sizing & ladder options for [`build_ratings_batch_from_db_cached`].
#[derive(Debug, Clone, Copy)]
pub(crate) struct RatingsBatchOpts {
    pub(crate) budget_cap: u32,
    pub(crate) sample_limit: usize,
    pub(crate) full_ladder: bool,
}

/// Builds a deterministic ratings batch by compiling **real living `WorldDb` fighters**
/// through `compile_person_profile_with_env` using `Arc`-shared combat env (zero `LibraryData` clone).
pub(crate) fn build_ratings_batch_from_db_cached(
    db: &WorldDb,
    gd: &GameData,
    cached: Option<&mut SoakGraphCache>,
    ref_fighters_json: Option<&Value>,
    rankings_json: Option<&Value>,
    opts: RatingsBatchOpts,
) -> SimResult<(SeasonBatchInput, String)> {
    let RatingsBatchOpts {
        budget_cap,
        sample_limit,
        full_ladder,
    } = opts;
    let (k_arc, lib_arc) =
        get_or_compile_combat_env_arc(gd).map_err(|reason| SimError::Invariant { reason })?;
    let mut k = (*k_arc).clone();
    let lib = lib_arc.as_ref();
    let (ladder, data_version) =
        build_ladder_and_version(gd, &mut k, ref_fighters_json, rankings_json, full_ladder)?;

    let mut candidates: Vec<(i64, PersonId)> = db
        .living()
        .iter()
        .copied()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            if !p.alive || p.is_beast {
                return None;
            }
            let prio = p.realm_index * 100 + i64::from(p.cast_key.is_some()) * 50 + p.stage;
            Some((prio, pid))
        })
        .collect();
    candidates.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.1.cmp_numeric(b.1)));
    let take_n = sample_limit.min(budget_cap as usize).min(candidates.len());
    candidates.truncate(take_n);

    let cand_pids: Vec<PersonId> = candidates.iter().map(|&(_, pid)| pid).collect();
    let owned_cache;
    let graphs = match cached {
        Some(c) => {
            // RC5B-P1-14: lazily build `way_catalog` once any sampled fighter opens Dao Way nodes.
            c.ensure_way_catalog(gd, db, &cand_pids);
            c.as_graphs()
        }
        None => {
            owned_cache = SoakGraphCache::build(gd, db);
            owned_cache.as_graphs()
        }
    };

    let mut profiles = Vec::with_capacity(candidates.len());
    let mut panel_jobs = Vec::with_capacity(candidates.len());
    for (_, pid) in candidates {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let prof = compile_person_profile_with_env_for_ranking(p, db, gd, &k, lib, graphs, true)
            .map_err(|reason| SimError::Invariant {
                reason: format!("rating compile failed for {pid}: {reason}"),
            })?;
        let r = prof.realm.min(4);
        // RC15-5B-06: same shared coarse/warm/start_k logic as the live `gd_bridge` batch.
        let coarse = !p.is_player
            && (r as i64) < crate::ticker::gd_bridge::provisional_coarse_below_realm(gd);
        let (coarse, warm, start_k) = crate::ticker::gd_bridge::panel_mode(
            &ladder,
            db.ratings.get(&pid.to_string()),
            r,
            coarse,
        );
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

    let mut pair_jobs = Vec::new();
    let pair_cap = profiles.len().saturating_sub(1).min(budget_cap as usize);
    for i in 0..pair_cap {
        let j = (i + 1) % profiles.len();
        pair_jobs.push(PairJob {
            lo_id: panel_jobs[i].id.clone(),
            hi_id: panel_jobs[j].id.clone(),
            a_idx: i,
            b_idx: j,
            duel_idx: 0,
            as_a: true,
        });
    }

    Ok((
        SeasonBatchInput {
            season: 1,
            game_seed: 20_261_223,
            constants: k,
            ladder,
            profiles,
            pair_jobs,
            panel_jobs,
            knobs: crate::ticker::gd_bridge::panel_knobs_from_gd(gd),
            budget: RatingBudgetConfig {
                live_budget: budget_cap as usize,
                stress_budget: (budget_cap as usize).max(6_000),
            },
            stress_mode: budget_cap >= 6_000,
        },
        data_version,
    ))
}

/// Runs deterministic ratings calibration across `workers` threads (1T == NT bit-identical)
/// using real authored cast fighters from `gd.world_history` when available.
pub fn run_cast_ratings(
    gd: &GameData,
    ref_fighters_json: Option<&Value>,
    rankings_json: Option<&Value>,
    workers: usize,
) -> SimResult<CastRatingsReport> {
    let (batch, data_version) =
        build_ratings_batch_from_gd(gd, ref_fighters_json, rankings_json, 2_400, true)?;
    let res = run_batch_with_threads(&batch, workers.max(1));
    let mut entries = Vec::with_capacity(batch.panel_jobs.len());
    let mut panel_fights = 0i32;
    for (job, out) in batch.panel_jobs.iter().zip(res.panel_outputs.iter()) {
        panel_fights += out.fights;
        entries.push(CastRatingEntry {
            id: job.id.clone(),
            realm: job.realm,
            base: out.base,
            fights: out.fights,
            probes: out.probes.len(),
        });
    }
    Ok(CastRatingsReport {
        workers: workers.max(1),
        data_version,
        digest_hex: res.digest_hex,
        pair_fights: res.pair_scores.len(),
        panel_fights,
        entries,
    })
}

fn build_ratings_batch_from_gd(
    gd: &GameData,
    ref_fighters_json: Option<&Value>,
    rankings_json: Option<&Value>,
    budget_cap: u32,
    full_ladder: bool,
) -> SimResult<(SeasonBatchInput, String)> {
    // Compile REAL authored cast profiles via `generate_world` + `compile_person_profile_with_env`
    // (no synthetic 0-art loop and no `.min(240)` cap, `RC05-P1-38`).
    if !gd.world_history.people.is_empty()
        && !gd.places.is_empty()
        && !gd.provinces.is_empty()
        && !gd.sects.is_empty()
    {
        let opts = WorldGenOptions {
            observer_start: true,
            ..WorldGenOptions::default()
        };
        let (_session, db) = generate_world(gd, 20_261_223, &opts)?;
        return build_ratings_batch_from_db_cached(
            &db,
            gd,
            None,
            ref_fighters_json,
            rankings_json,
            RatingsBatchOpts {
                budget_cap,
                sample_limit: budget_cap as usize,
                full_ladder,
            },
        );
    }
    let mut k = constants_from_game_data(gd).map_err(|reason| SimError::Invariant { reason })?;
    let (ladder, data_version) =
        build_ladder_and_version(gd, &mut k, ref_fighters_json, rankings_json, full_ladder)?;

    let mut profiles = Vec::new();
    let mut panel_jobs = Vec::new();
    for r in 0..5usize {
        let mult = f64::from((r + 1) as u32);
        let prof = Profile {
            realm: r,
            m: 4.0 * mult,
            n_body: 1.5 * mult,
            n_qi: 1.5 * mult,
            ward_pts: 400.0 * mult,
            drain: 0.8,
            block: 18.0,
            stage_mult: 1.0,
            ..Profile::default()
        };
        panel_jobs.push(PanelJobIn {
            profile: prof.clone(),
            id: format!("cast_r{r}"),
            realm: r,
            warm: true,
            start_k: 0,
            coarse: true,
            counts: Vec::new(),
        });
        profiles.push(prof);
    }

    let mut pair_jobs = Vec::new();
    if profiles.len() >= 2 {
        for i in 0..profiles.len().min(64) {
            let j = (i + 1) % profiles.len();
            pair_jobs.push(PairJob {
                lo_id: panel_jobs[i].id.clone(),
                hi_id: panel_jobs[j].id.clone(),
                a_idx: i,
                b_idx: j,
                duel_idx: 0,
                as_a: true,
            });
        }
    }

    Ok((
        SeasonBatchInput {
            season: 1,
            game_seed: 20_261_223,
            constants: k,
            ladder,
            profiles,
            pair_jobs,
            panel_jobs,
            knobs: crate::ticker::gd_bridge::panel_knobs_from_gd(gd),
            budget: RatingBudgetConfig {
                live_budget: budget_cap as usize,
                stress_budget: (budget_cap as usize).max(6_000),
            },
            stress_mode: budget_cap >= 6_000,
        },
        data_version,
    ))
}

/// Static summary of the compiled ratings setup (full ladder, typical fighters, panel knobs).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RatingSetupSummary {
    /// Lowest and highest ladder rung `k`.
    pub k_range: (i32, i32),
    /// Compiled rung count per realm.
    pub rungs_per_realm: Vec<usize>,
    /// Combat-art count of each realm's rung-0 typical fighter.
    pub typical_arts: Vec<usize>,
    /// `(warm_step, cold_step, probe_fights, coarse_probe_fights, coarse_bracket)`.
    pub panel_knobs: (i32, i32, i32, i32, i32),
    /// Ratings data version anchor.
    pub data_version: String,
}

/// Compiles the full soak rating ladder from `gd` and reports its shape (`RC15-5B-06`).
///
/// # Errors
/// Returns [`SimError::Invariant`] when constants or a typical fighter fail to compile.
pub fn rating_setup_summary(gd: &GameData) -> SimResult<RatingSetupSummary> {
    let mut k = constants_from_game_data(gd).map_err(|reason| SimError::Invariant { reason })?;
    let (ladder, data_version) = build_ladder_and_version(gd, &mut k, None, None, true)?;
    let knobs = crate::ticker::gd_bridge::panel_knobs_from_gd(gd);
    Ok(RatingSetupSummary {
        k_range: (ladder.k_min, ladder.k_max),
        rungs_per_realm: ladder.rungs.iter().map(Vec::len).collect(),
        typical_arts: (0..ladder.rungs.len())
            .map(|realm| ladder.rung_profile(realm, 0).arts.len())
            .collect(),
        panel_knobs: (
            knobs.warm_step,
            knobs.cold_step,
            knobs.probe_fights,
            knobs.coarse_probe_fights,
            knobs.coarse_bracket,
        ),
        data_version,
    })
}

fn build_ladder_and_version(
    gd: &GameData,
    k: &mut sim_combat::types::Constants,
    ref_fighters_json: Option<&Value>,
    rankings_json: Option<&Value>,
    full_ladder: bool,
) -> SimResult<(LadderData, String)> {
    let mut typical_profiles: Vec<Profile> = Vec::with_capacity(5);
    if let Some(arr) = ref_fighters_json
        .and_then(|v| v.get("fighters"))
        .and_then(|v| v.get("typical"))
        .and_then(Value::as_array)
    {
        for entry in arr.iter().take(5) {
            let prof = compile_sim_build_json(k, entry)
                .map_err(|reason| SimError::Invariant { reason })?;
            typical_profiles.push(prof);
        }
    } else if let Some(typ) = gd
        .combat_reference_fighters
        .fighters
        .get("typical")
        .filter(|v| !v.is_empty())
    {
        // RC15-5B-06: reuse the real `combat_reference_fighters.json` typicals (like `gd_bridge`).
        for entry in typ.iter().take(5) {
            let val = sim_world::economy::data_val_to_json(entry);
            let prof =
                compile_sim_build_json(k, &val).map_err(|reason| SimError::Invariant { reason })?;
            typical_profiles.push(prof);
        }
    }
    if typical_profiles.is_empty() {
        for realm in 0..5usize {
            let mult = f64::from((realm + 1) as u32);
            typical_profiles.push(Profile {
                realm,
                m: 4.0 * mult,
                n_body: 1.5 * mult,
                n_qi: 1.5 * mult,
                ward_pts: 400.0 * mult,
                drain: 0.8,
                block: 18.0,
                stage_mult: 1.0,
                ..Profile::default()
            });
        }
    }

    let n_realms = typical_profiles.len();
    let data_version = rankings_json
        .and_then(|v| v.get("data_version"))
        .and_then(Value::as_str)
        .unwrap_or(&gd.w_meta.cast_ratings_data_version)
        .to_owned();

    let mut ladders: Vec<Vec<f64>> = Vec::with_capacity(n_realms);
    let (k_min, k_max, rung_div) = if let Some(arr) = rankings_json
        .and_then(|v| v.get("ladders"))
        .and_then(Value::as_array)
        .filter(|a| a.len() >= n_realms)
    {
        let first_len = arr[0].as_array().map_or(0, Vec::len);
        let r_div = rankings_json
            .and_then(|v| v.get("rung_div"))
            .and_then(Value::as_i64)
            .unwrap_or(32) as i32;
        if let (Some(k_lo), Some(k_hi)) = (
            rankings_json
                .and_then(|v| v.get("k_min"))
                .and_then(Value::as_i64),
            rankings_json
                .and_then(|v| v.get("k_max"))
                .and_then(Value::as_i64),
        ) && (k_hi - k_lo + 1) as usize == first_len
        {
            let (win_lo, win_hi) = if full_ladder {
                (k_lo, k_hi)
            } else {
                (k_lo.max(-16), k_hi.min(16))
            };
            let start_off = (win_lo - k_lo) as usize;
            let take_len = (win_hi - win_lo + 1) as usize;
            for row in arr.iter().take(n_realms) {
                ladders.push(
                    row.as_array()
                        .into_iter()
                        .flatten()
                        .skip(start_off)
                        .take(take_len)
                        .filter_map(Value::as_f64)
                        .collect(),
                );
            }
            (win_lo as i32, win_hi as i32, r_div.max(1))
        } else {
            (-16, 16, 16)
        }
    } else if let Some((sliced, lo, hi, r_div)) =
        crate::ticker::gd_bridge::slice_gd_combat_ladders(gd, n_realms, full_ladder)
    {
        ladders = sliced;
        (lo, hi, r_div)
    } else {
        (-16, 16, 16)
    };
    if ladders.len() != n_realms {
        ladders.clear();
        for r in 0..n_realms {
            let anchor = gd
                .combat_rankings
                .anchors
                .get(r)
                .copied()
                .unwrap_or(1000.0 + (r as f64) * 21_500.0);
            ladders.push(
                (k_min..=k_max)
                    .map(|rk| anchor + f64::from(rk) * 120.0)
                    .collect(),
            );
        }
    }

    let typ_refs: Vec<&Profile> = typical_profiles.iter().collect();
    let ladder = build_ladder_data(&typ_refs, ladders, k_min, k_max, rung_div)
        .map_err(|reason| SimError::Invariant { reason })?;
    Ok((ladder, data_version))
}

/// Compiles and executes a batch of fight requests using `sim_combat::engine::Fight`.
pub fn run_fight_batch(
    gd: &GameData,
    requests: &[FightBatchRequest],
    parallel: bool,
) -> SimResult<Vec<FightBatchResult>> {
    let k = constants_from_game_data(gd).map_err(|reason| SimError::Invariant { reason })?;
    let mut compiled: Vec<(String, u64, FightOptions, Profile, Profile)> =
        Vec::with_capacity(requests.len());
    for req in requests {
        let pa = compile_sim_build_json(&k, &req.fighter_a)
            .map_err(|reason| SimError::Invariant { reason })?;
        let pb = compile_sim_build_json(&k, &req.fighter_b)
            .map_err(|reason| SimError::Invariant { reason })?;
        let opt = FightOptions {
            fixed_order: req.fixed_order,
            ..FightOptions::default()
        };
        compiled.push((req.id.clone(), req.seed, opt, pa, pb));
    }

    let exec_one = |(id, seed, opt, pa, pb): &(String, u64, FightOptions, Profile, Profile)| {
        let mut f = Fight::new(k.clone());
        f.init(pa, pb, *seed, opt);
        let res = f.run();
        FightBatchResult {
            id: id.clone(),
            seed: *seed,
            winner: res.winner,
            ending: res.ending,
            time_s: (res.t_ms as f64) / 1000.0,
            timed_out: res.timed_out,
            a_hp_frac: (res.a_end.hp / res.a_end.hp_max.max(1.0)).clamp(0.0, 1.0),
            b_hp_frac: (res.b_end.hp / res.b_end.hp_max.max(1.0)).clamp(0.0, 1.0),
            a_qi_frac: (res.a_end.qi / res.a_end.qi_max.max(1.0)).clamp(0.0, 1.0),
            b_qi_frac: (res.b_end.qi / res.b_end.qi_max.max(1.0)).clamp(0.0, 1.0),
        }
    };

    #[cfg(feature = "parallel")]
    if parallel && compiled.len() > 1 {
        let out: SimResult<Vec<FightBatchResult>> = std::thread::scope(|s| {
            let n = std::thread::available_parallelism()
                .map_or(2, std::num::NonZeroUsize::get)
                .min(compiled.len());
            let chunk_sz = compiled.len().div_ceil(n);
            let handles: Vec<_> = compiled
                .chunks(chunk_sz)
                .map(|ch| s.spawn(move || ch.iter().map(exec_one).collect::<Vec<_>>()))
                .collect();
            let mut merged = Vec::with_capacity(compiled.len());
            for h in handles {
                let part = h.join().map_err(|_| SimError::Invariant {
                    reason: "run_fight_batch worker thread panicked".to_owned(),
                })?;
                merged.extend(part);
            }
            Ok(merged)
        });
        return out;
    }

    let _ = parallel;
    Ok(compiled.iter().map(exec_one).collect())
}
