//! Exact pure-Rust port of `native/fight_core/src/rating_batch.hpp`.
//!
//! Uses `rayon` behind `#[cfg(feature = "parallel")]` with indexed slot outputs
//! and fixed-order summation so 1T, 2T, and 16T runs are bit-identical, and
//! compiles cleanly on `wasm32-unknown-unknown` without `parallel`.

use std::sync::Arc;

use crate::engine::Fight;
pub use crate::ranking_walk::*;
use crate::types::{Constants, FightOptions, FightResult, Profile};

/// Streaming 32-bit FNV-1a update helper matching `rating_batch.hpp`.
pub fn fnv1a_32_update(h: &mut u32, bytes: &[u8]) {
    for &b in bytes {
        *h = (*h ^ u32::from(b)).wrapping_mul(16_777_619);
    }
}

/// Streaming decimal `i64` FNV-1a update matching `rating_batch.hpp::fnv1a_32_update_i64`.
pub fn fnv1a_32_update_i64(h: &mut u32, v: i64) {
    let mut buf = [0_u8; 24];
    let mut pos = buf.len();
    let neg = v < 0;
    let mut uv = if neg { (-(v + 1)) as u64 + 1 } else { v as u64 };
    loop {
        pos -= 1;
        buf[pos] = b'0' + (uv % 10) as u8;
        uv /= 10;
        if uv == 0 {
            break;
        }
    }
    if neg {
        pos -= 1;
        buf[pos] = b'-';
    }
    fnv1a_32_update(h, &buf[pos..]);
}

/// Exact probe base seed (`"rankp:<game_seed>:<season>:<fid>:<realm>:<k>"`).
#[must_use]
pub fn panel_probe_base_seed(game_seed: i64, season: i64, fid: &str, realm: i32, k: i32) -> i64 {
    let mut h: u32 = 2_166_136_261;
    fnv1a_32_update(&mut h, b"rankp:");
    fnv1a_32_update_i64(&mut h, game_seed);
    h = (h ^ u32::from(b':')).wrapping_mul(16_777_619);
    fnv1a_32_update_i64(&mut h, season);
    h = (h ^ u32::from(b':')).wrapping_mul(16_777_619);
    fnv1a_32_update(&mut h, fid.as_bytes());
    h = (h ^ u32::from(b':')).wrapping_mul(16_777_619);
    fnv1a_32_update_i64(&mut h, i64::from(realm));
    h = (h ^ u32::from(b':')).wrapping_mul(16_777_619);
    fnv1a_32_update_i64(&mut h, i64::from(k));
    i64::from(h)
}

/// Exact pair seed prefix (`"rankf:<game_seed>:<season>:"`).
#[must_use]
pub fn pair_seed_prefix(game_seed: i64, season: i64) -> u32 {
    let mut h: u32 = 2_166_136_261;
    fnv1a_32_update(&mut h, b"rankf:");
    fnv1a_32_update_i64(&mut h, game_seed);
    h = (h ^ u32::from(b':')).wrapping_mul(16_777_619);
    fnv1a_32_update_i64(&mut h, season);
    h = (h ^ u32::from(b':')).wrapping_mul(16_777_619);
    h
}

/// Exact pair seed from prefix (`"<lo_id>:<hi_id>:<index>"`).
#[must_use]
pub fn pair_seed_from_prefix(prefix_h: u32, a_id: &str, b_id: &str, index: i32) -> i64 {
    let mut h = prefix_h;
    fnv1a_32_update(&mut h, a_id.as_bytes());
    h = (h ^ u32::from(b':')).wrapping_mul(16_777_619);
    fnv1a_32_update(&mut h, b_id.as_bytes());
    h = (h ^ u32::from(b':')).wrapping_mul(16_777_619);
    fnv1a_32_update_i64(&mut h, i64::from(index));
    i64::from(h)
}

/// Converts a [`FightResult`] into `[0.0, 0.5, 1.0]` for the caller side.
#[must_use]
pub const fn fight_score_from_result(res: &FightResult, as_a: bool) -> f64 {
    if res.timed_out || res.ending == 2 {
        return 0.5;
    }
    if res.winner == 0 {
        return if as_a { 1.0 } else { 0.0 };
    }
    if res.winner == 1 {
        return if as_a { 0.0 } else { 1.0 };
    }
    0.5
}

/// Mirror duel output in un-swapped `(A, B)` coordinates.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct MirrorOut {
    /// `0 = A`, `1 = B`, `2 = D`, `255 = skipped`.
    pub win_code: u8,
    pub a_hp_frac: f64,
    pub b_hp_frac: f64,
}

impl Default for MirrorOut {
    fn default() -> Self {
        Self {
            win_code: 255,
            a_hp_frac: 0.0,
            b_hp_frac: 0.0,
        }
    }
}

/// Extracts [`MirrorOut`] from a finished [`FightResult`].
#[must_use]
pub fn mirror_from_fight(res: &FightResult, swap_sides: bool) -> MirrorOut {
    let (end_a, end_b) = if swap_sides {
        (&res.b_end, &res.a_end)
    } else {
        (&res.a_end, &res.b_end)
    };
    let win_code = if swap_sides {
        match res.winner {
            0 => 1,
            1 => 0,
            _ => 2,
        }
    } else {
        match res.winner {
            1 => 1,
            0 => 0,
            _ => 2,
        }
    };
    let clamp01 = |v: f64| if v.is_nan() { 0.0 } else { v.clamp(0.0, 1.0) };
    let a_hp_frac = clamp01(end_a.hp / end_a.hp_max.max(1.0));
    let b_hp_frac = clamp01(end_b.hp / end_b.hp_max.max(1.0));
    MirrorOut {
        win_code,
        a_hp_frac,
        b_hp_frac,
    }
}

fn rung_count_mut(counts: &mut Vec<(i32, i32)>, rk: i32) -> &mut i32 {
    if let Some(pos) = counts.iter().position(|&(k0, _)| k0 == rk) {
        return &mut counts[pos].1;
    }
    counts.push((rk, 0));
    let last = counts.len() - 1;
    &mut counts[last].1
}

/// Runs a batch of paired fights with deterministic slot order.
pub fn run_pairs_batch(
    k: &Constants,
    profiles: &[Profile],
    a_idx: &[usize],
    b_idx: &[usize],
    seeds: &[u64],
    as_a: &[bool],
) -> Vec<f64> {
    run_pairs_batch_arc(&Arc::new(k.clone()), profiles, a_idx, b_idx, seeds, as_a)
}

/// Runs a batch of paired fights reusing an existing `Arc<Constants>`.
pub fn run_pairs_batch_arc(
    k: &Arc<Constants>,
    profiles: &[Profile],
    a_idx: &[usize],
    b_idx: &[usize],
    seeds: &[u64],
    as_a: &[bool],
) -> Vec<f64> {
    let n = a_idx
        .len()
        .min(b_idx.len())
        .min(seeds.len())
        .min(as_a.len());
    let mut slot_arcs: Vec<Option<Arc<Profile>>> = vec![None; profiles.len()];
    for i in 0..n {
        if let Some(p) = profiles.get(a_idx[i])
            && slot_arcs[a_idx[i]].is_none()
        {
            slot_arcs[a_idx[i]] = Some(Arc::new(p.clone()));
        }
        if let Some(p) = profiles.get(b_idx[i])
            && slot_arcs[b_idx[i]].is_none()
        {
            slot_arcs[b_idx[i]] = Some(Arc::new(p.clone()));
        }
    }
    let eval_with = |f: &mut Fight, i: usize| -> f64 {
        let (Some(Some(pa_raw)), Some(Some(pb_raw))) =
            (slot_arcs.get(a_idx[i]), slot_arcs.get(b_idx[i]))
        else {
            return 0.5;
        };
        let side_a = as_a[i];
        let (pa, pb) = if side_a {
            (Arc::clone(pa_raw), Arc::clone(pb_raw))
        } else {
            (Arc::clone(pb_raw), Arc::clone(pa_raw))
        };
        f.init_arc(pa, pb, seeds[i], &FightOptions::default());
        let res = f.run();
        fight_score_from_result(&res, side_a)
    };
    #[cfg(feature = "parallel")]
    {
        use rayon::prelude::*;
        (0..n)
            .into_par_iter()
            .map_init(
                || Box::new(Fight::new_arc(Arc::clone(k))),
                |f, i| eval_with(f, i),
            )
            .collect()
    }
    #[cfg(not(feature = "parallel"))]
    {
        let mut f = Box::new(Fight::new_arc(Arc::clone(k)));
        (0..n).map(|i| eval_with(&mut f, i)).collect()
    }
}

/// Runs a batch of mirror duels with deterministic slot order.
pub fn run_mirrors_batch(
    k: &Constants,
    profiles: &[Profile],
    a_idx: &[usize],
    b_idx: &[usize],
    seeds: &[u64],
    swap_sides: &[bool],
) -> Vec<MirrorOut> {
    run_mirrors_batch_arc(
        &Arc::new(k.clone()),
        profiles,
        a_idx,
        b_idx,
        seeds,
        swap_sides,
    )
}

/// Runs a batch of mirror duels reusing an existing `Arc<Constants>`.
pub fn run_mirrors_batch_arc(
    k: &Arc<Constants>,
    profiles: &[Profile],
    a_idx: &[usize],
    b_idx: &[usize],
    seeds: &[u64],
    swap_sides: &[bool],
) -> Vec<MirrorOut> {
    let n = a_idx
        .len()
        .min(b_idx.len())
        .min(seeds.len())
        .min(swap_sides.len());
    let mut slot_arcs: Vec<Option<Arc<Profile>>> = vec![None; profiles.len()];
    for i in 0..n {
        if let Some(p) = profiles.get(a_idx[i])
            && slot_arcs[a_idx[i]].is_none()
        {
            slot_arcs[a_idx[i]] = Some(Arc::new(p.clone()));
        }
        if let Some(p) = profiles.get(b_idx[i])
            && slot_arcs[b_idx[i]].is_none()
        {
            slot_arcs[b_idx[i]] = Some(Arc::new(p.clone()));
        }
    }
    let eval_with = |f: &mut Fight, i: usize| -> MirrorOut {
        let (Some(Some(pa_raw)), Some(Some(pb_raw))) =
            (slot_arcs.get(a_idx[i]), slot_arcs.get(b_idx[i]))
        else {
            return MirrorOut::default();
        };
        let sw = swap_sides[i];
        let (pa, pb) = if sw {
            (Arc::clone(pb_raw), Arc::clone(pa_raw))
        } else {
            (Arc::clone(pa_raw), Arc::clone(pb_raw))
        };
        f.init_arc(pa, pb, seeds[i], &FightOptions::default());
        let res = f.run();
        mirror_from_fight(&res, sw)
    };
    #[cfg(feature = "parallel")]
    {
        use rayon::prelude::*;
        (0..n)
            .into_par_iter()
            .map_init(
                || Box::new(Fight::new_arc(Arc::clone(k))),
                |f, i| eval_with(f, i),
            )
            .collect()
    }
    #[cfg(not(feature = "parallel"))]
    {
        let mut f = Box::new(Fight::new_arc(Arc::clone(k)));
        (0..n).map(|i| eval_with(&mut f, i)).collect()
    }
}

fn eval_panel_with<F>(
    ladder: &LadderData,
    job: &PanelJobIn,
    knobs: &PanelKnobs,
    game_seed: i64,
    season: i64,
    mut eval_probe: F,
) -> PanelJobOut
where
    F: FnMut(Arc<Profile>, i64, i32, i32) -> f64,
{
    if job.realm >= ladder.realm_count()
        || ladder.ladder_row(job.realm).is_empty()
        || ladder.rungs.get(job.realm).is_none_or(Vec::is_empty)
    {
        return PanelJobOut::default();
    }
    let lad = ladder.ladder_row(job.realm);
    let step0 = if job.warm {
        knobs.warm_step
    } else {
        knobs.cold_step
    };
    let raw_fights = if job.coarse {
        knobs.coarse_probe_fights
    } else {
        knobs.probe_fights
    };
    let stop = if job.coarse { knobs.coarse_bracket } else { 1 };
    let mut walk = PanelWalkState::new(
        ladder.k_min,
        ladder.k_max,
        job.start_k,
        step0,
        stop,
        raw_fights,
    );
    let fights = walk.fights;
    let walk_start_k = walk.cur_k;
    let mut counts = job.counts.clone();
    let mut probes = Vec::with_capacity(16);
    let mut total_fights = 0;
    while !walk.done() {
        let rk = walk.cur_k;
        let rung = ladder.rung_profile_arc(job.realm, rk);
        let base_seed = panel_probe_base_seed(game_seed, season, &job.id, job.realm as i32, rk);
        let idx0 = *rung_count_mut(&mut counts, rk);
        let s = eval_probe(rung, base_seed, idx0, fights);
        *rung_count_mut(&mut counts, rk) = idx0 + fights;
        probes.push(PanelProbeOut {
            k: rk,
            fights,
            score: s,
        });
        total_fights += fights;
        walk.advance(s);
    }
    let start_idx = (i64::from(walk_start_k) - i64::from(ladder.k_min))
        .clamp(0, (lad.len() - 1) as i64) as usize;
    let base = solve_base(
        &probes,
        lad[start_idx],
        lad,
        ladder.k_min,
        knobs.prior_games,
    );
    PanelJobOut {
        completed: true,
        base,
        fights: total_fights,
        probes,
        counts,
    }
}

fn eval_panel_serial(
    f: &mut Fight,
    ladder: &LadderData,
    job: &PanelJobIn,
    knobs: &PanelKnobs,
    game_seed: i64,
    season: i64,
    opt: &FightOptions,
) -> PanelJobOut {
    let job_prof = Arc::new(job.profile.clone());
    eval_panel_with(
        ladder,
        job,
        knobs,
        game_seed,
        season,
        |rung, base_seed, idx0, fights| {
            let mut s = 0.0;
            for i in 0..fights {
                let as_a = (i % 2) == 0;
                let (pa, pb) = if as_a {
                    (Arc::clone(&job_prof), Arc::clone(&rung))
                } else {
                    (Arc::clone(&rung), Arc::clone(&job_prof))
                };
                let seed = (base_seed + i64::from(idx0 + i)) as u64;
                f.init_arc(pa, pb, seed, opt);
                let res = f.run();
                s += fight_score_from_result(&res, as_a);
            }
            s
        },
    )
}

/// Runs a batch of panel rating searches; parallel execution writes indexed slots
/// and folds every probe's score in strict fight index order (1T == 2T == 16T bit-identical).
/// Parallelizes across jobs when `jobs.len() > 1` (reusing one `Fight` per worker) and
/// across probe fights only when `jobs.len() == 1` to avoid nested rayon pools.
pub fn run_panels_batch(
    k: &Constants,
    ladder: &LadderData,
    jobs: &[PanelJobIn],
    knobs: &PanelKnobs,
    game_seed: i64,
    season: i64,
) -> Vec<PanelJobOut> {
    run_panels_batch_arc(&Arc::new(k.clone()), ladder, jobs, knobs, game_seed, season)
}

/// Runs a batch of panel rating searches reusing an existing `Arc<Constants>`.
pub fn run_panels_batch_arc(
    k: &Arc<Constants>,
    ladder: &LadderData,
    jobs: &[PanelJobIn],
    knobs: &PanelKnobs,
    game_seed: i64,
    season: i64,
) -> Vec<PanelJobOut> {
    let opt = FightOptions::default();
    #[cfg(feature = "parallel")]
    {
        use rayon::prelude::*;
        if jobs.len() > 1 {
            jobs.par_iter()
                .map_init(
                    || Box::new(Fight::new_arc(Arc::clone(k))),
                    |f, job| eval_panel_serial(f, ladder, job, knobs, game_seed, season, &opt),
                )
                .collect()
        } else {
            jobs.iter()
                .map(|job| {
                    let job_prof = Arc::new(job.profile.clone());
                    let fights_per_probe = if job.coarse {
                        knobs.coarse_probe_fights
                    } else {
                        knobs.probe_fights
                    }
                    .max(1) as usize;
                    let mut pool: Vec<Box<Fight>> = (0..fights_per_probe)
                        .map(|_| Box::new(Fight::new_arc(Arc::clone(k))))
                        .collect();
                    eval_panel_with(
                        ladder,
                        job,
                        knobs,
                        game_seed,
                        season,
                        |rung, base_seed, idx0, fights| {
                            let n_f = (fights.max(0) as usize).min(pool.len());
                            let slot_scores: Vec<f64> = pool[..n_f]
                                .par_iter_mut()
                                .enumerate()
                                .map(|(idx, f)| {
                                    let i = idx as i32;
                                    let as_a = (i % 2) == 0;
                                    let (pa, pb) = if as_a {
                                        (Arc::clone(&job_prof), Arc::clone(&rung))
                                    } else {
                                        (Arc::clone(&rung), Arc::clone(&job_prof))
                                    };
                                    let seed = (base_seed + i64::from(idx0 + i)) as u64;
                                    f.init_arc(pa, pb, seed, &opt);
                                    let res = f.run();
                                    fight_score_from_result(&res, as_a)
                                })
                                .collect();
                            let mut s = 0.0;
                            for sc in slot_scores {
                                s += sc;
                            }
                            s
                        },
                    )
                })
                .collect()
        }
    }
    #[cfg(not(feature = "parallel"))]
    {
        let mut f = Box::new(Fight::new_arc(Arc::clone(k)));
        jobs.iter()
            .map(|job| eval_panel_serial(&mut f, ladder, job, knobs, game_seed, season, &opt))
            .collect()
    }
}

/// Serial reference implementation of [`run_panels_batch`] for determinism testing.
pub fn run_panels_serial(
    k: &Constants,
    ladder: &LadderData,
    jobs: &[PanelJobIn],
    knobs: &PanelKnobs,
    game_seed: i64,
    season: i64,
) -> Vec<PanelJobOut> {
    run_panels_serial_arc(&Arc::new(k.clone()), ladder, jobs, knobs, game_seed, season)
}

/// Serial reference implementation of [`run_panels_batch_arc`] reusing an existing `Arc<Constants>`.
pub fn run_panels_serial_arc(
    k: &Arc<Constants>,
    ladder: &LadderData,
    jobs: &[PanelJobIn],
    knobs: &PanelKnobs,
    game_seed: i64,
    season: i64,
) -> Vec<PanelJobOut> {
    let mut f = Box::new(Fight::new_arc(Arc::clone(k)));
    let opt = FightOptions::default();
    jobs.iter()
        .map(|job| eval_panel_serial(&mut f, ladder, job, knobs, game_seed, season, &opt))
        .collect()
}
