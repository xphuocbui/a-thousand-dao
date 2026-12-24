//! Real fighter ratings compilation & fight-batch helpers extracted from `soak_runner.rs`.
//!
//! Compiles real living `WorldDb` fighters (or `gd.world_history` authored cast for standalone
//! CLI runs) rather than 5 synthetic realm profiles, keeping 1T == NT bit-identical.

use serde::{Deserialize, Serialize};
use serde_json::Value;
use sim_combat::compiler::{compile_sim_build_json, constants_from_game_data};
use sim_combat::engine::Fight;
use sim_combat::ranking::{LadderData, PanelJobIn, PanelKnobs, build_ladder_data};
use sim_combat::types::{FightOptions, Profile};
use sim_core::{PersonId, SimError, SimResult};
use sim_data::{GameData, PersonRecord};
use sim_state::WorldDb;
use sim_world::rating_bg_compile::{
    PairJob, RatingBudgetConfig, SeasonBatchInput, run_batch_with_threads,
};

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

/// Converts a real [`PersonRecord`] into a combat [`Profile`] honoring realm, stage, stats, tree,
/// techniques, vitality, and Dao/trait bonuses.
pub(crate) fn profile_from_person(p: &PersonRecord) -> Profile {
    let r = p.realm_index.clamp(0, 4) as usize;
    let mult = f64::from((r + 1) as u32);
    let stage_mult = 1.0 + 0.14 * (p.stage.clamp(0, 3) as f64);
    let tp = p.thien_phu.as_ref();
    let can_cot = tp.map_or(50.0, |t| t.can_cot);
    let than_hon = tp.map_or(50.0, |t| t.than_hon);
    let ngo_tinh = tp.map_or(50.0, |t| t.ngo_tinh);
    let tree_bonus = 1.0 + (p.tree_nodes.len() as f64 * 0.015).min(0.6);
    let tech_bonus = 1.0 + (p.techniques.len() as f64 * 0.05).min(0.35);
    let vit = p.vitality.clamp(0.2, 1.0);
    let m_base = 3.6 * mult * (0.75 + can_cot / 200.0) * tree_bonus * tech_bonus * vit;
    Profile {
        realm: r,
        m: m_base.max(1.0),
        n_body: (1.2 + can_cot / 100.0) * mult,
        n_qi: (1.2 + than_hon / 100.0) * mult,
        ward_pts: (300.0 + than_hon * 2.5) * mult * tree_bonus,
        drain: (0.65 + (100.0 - ngo_tinh).max(0.0) * 0.004).clamp(0.45, 1.15),
        block: (12.0 + can_cot * 0.12).clamp(6.0, 38.0),
        stage_mult,
        ..Profile::default()
    }
}

/// Builds a deterministic ratings batch from **real living `WorldDb` fighters** up to `budget_cap`.
pub(crate) fn build_ratings_batch_from_db(
    db: &WorldDb,
    gd: &GameData,
    ref_fighters_json: Option<&Value>,
    rankings_json: Option<&Value>,
    budget_cap: u32,
    sample_limit: usize,
) -> SimResult<(SeasonBatchInput, String)> {
    let mut k = constants_from_game_data(gd).map_err(|reason| SimError::Invariant { reason })?;
    let (ladder, data_version) =
        build_ladder_and_version(gd, &mut k, ref_fighters_json, rankings_json, false)?;

    // Gather real living non-beast fighters (prioritizing cast & higher realms deterministically).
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

    let mut profiles = Vec::with_capacity(candidates.len());
    let mut panel_jobs = Vec::with_capacity(candidates.len());
    for (_, pid) in candidates {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        let prof = profile_from_person(p);
        let r = prof.realm;
        panel_jobs.push(PanelJobIn {
            profile: prof.clone(),
            id: pid.to_string(),
            realm: r,
            warm: db.ratings.contains_key(&pid.to_string()),
            start_k: 0,
            coarse: true,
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
            knobs: PanelKnobs {
                warm_step: 4,
                cold_step: 8,
                probe_fights: 1,
                coarse_probe_fights: 1,
                coarse_bracket: 2,
                prior_games: 1.0,
            },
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
    let mut k = constants_from_game_data(gd).map_err(|reason| SimError::Invariant { reason })?;
    let (ladder, data_version) =
        build_ladder_and_version(gd, &mut k, ref_fighters_json, rankings_json, full_ladder)?;

    let mut profiles = Vec::new();
    let mut panel_jobs = Vec::new();
    for (_, _, hp) in gd.world_history.people.iter() {
        if !hp.alive {
            continue;
        }
        if panel_jobs.len() >= (budget_cap as usize).min(240) {
            break;
        }
        let r = match hp.realm.as_str() {
            "truc_co" => 1,
            "ket_dan" => 2,
            "nguyen_anh" => 3,
            "hoa_than" => 4,
            _ => 0,
        };
        let mult = f64::from((r + 1) as u32);
        let stage_mult = 1.0 + 0.14 * f64::from(hp.stage.min(3));
        let prof = Profile {
            realm: r,
            m: 3.8 * mult,
            n_body: 1.4 * mult,
            n_qi: 1.4 * mult,
            ward_pts: 360.0 * mult,
            drain: 0.8,
            block: 16.0,
            stage_mult,
            ..Profile::default()
        };
        panel_jobs.push(PanelJobIn {
            profile: prof.clone(),
            id: hp.key.clone(),
            realm: r,
            warm: false,
            start_k: 0,
            coarse: true,
            counts: Vec::new(),
        });
        profiles.push(prof);
    }

    if profiles.is_empty() {
        // Synthetic fallback strictly when GameData has zero authored history (empty test bundle).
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
    }

    let mut pair_jobs = Vec::new();
    for i in 0..profiles.len().min(64) {
        let j = (i + 1) % profiles.len();
        if i == j {
            continue;
        }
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
            knobs: PanelKnobs {
                warm_step: 4,
                cold_step: 8,
                probe_fights: 2,
                coarse_probe_fights: 2,
                coarse_bracket: 4,
                prior_games: 1.0,
            },
            budget: RatingBudgetConfig {
                live_budget: budget_cap as usize,
                stress_budget: (budget_cap as usize).max(6_000),
            },
            stress_mode: budget_cap >= 6_000,
        },
        data_version,
    ))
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
    } else if !gd.combat_rankings.ladders.is_empty() && gd.combat_rankings.ladders.len() >= n_realms
    {
        let first_len = gd.combat_rankings.ladders[0].len();
        let half = ((first_len.saturating_sub(1)) / 2) as i32;
        let win = if full_ladder { half } else { half.min(16) };
        let start_off = (half - win) as usize;
        let take_len = (win * 2 + 1) as usize;
        for row in gd.combat_rankings.ladders.iter().take(n_realms) {
            ladders.push(row.iter().skip(start_off).take(take_len).copied().collect());
        }
        (-win, win, 32)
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
    let mut k = constants_from_game_data(gd).map_err(|reason| SimError::Invariant { reason })?;
    let mut compiled: Vec<(String, u64, FightOptions, Profile, Profile)> =
        Vec::with_capacity(requests.len());
    for req in requests {
        let pa = compile_sim_build_json(&mut k, &req.fighter_a)
            .map_err(|reason| SimError::Invariant { reason })?;
        let pb = compile_sim_build_json(&mut k, &req.fighter_b)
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
        let out: Vec<FightBatchResult> = std::thread::scope(|s| {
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
                if let Ok(part) = h.join() {
                    merged.extend(part);
                }
            }
            merged
        });
        return Ok(out);
    }

    let _ = parallel;
    Ok(compiled.iter().map(exec_one).collect())
}
