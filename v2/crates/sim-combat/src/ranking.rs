//! Exact pure-Rust port of `native/fight_core/src/rating_batch.hpp`.
//!
//! Uses `rayon` behind `#[cfg(feature = "parallel")]` with indexed slot outputs
//! and fixed-order summation so 1T, 2T, and 16T runs are bit-identical, and
//! compiles cleanly on `wasm32-unknown-unknown` without `parallel`.

use sim_core::gmath;

use crate::engine::Fight;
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
    let a_hp_frac = (end_a.hp / end_a.hp_max.max(1.0)).clamp(0.0, 1.0);
    let b_hp_frac = (end_b.hp / end_b.hp_max.max(1.0)).clamp(0.0, 1.0);
    MirrorOut {
        win_code,
        a_hp_frac,
        b_hp_frac,
    }
}

/// Scales a baseline profile to ladder rung multiplier `g`.
#[must_use]
pub fn scale_profile_rung(base: &Profile, g: f64) -> Profile {
    let mut out = base.clone();
    out.stage_mult *= g;
    out.n_body *= g;
    out.n_qi *= g;
    out.block /= g;
    out.body_block /= g;
    out.natal_patch.can_patch = false;
    out
}

/// Immutable pre-scaled ladder rungs for all realms.
#[derive(Debug, Clone)]
pub struct LadderData {
    pub k_min: i32,
    pub k_max: i32,
    pub rung_div: i32,
    pub ladders: Vec<Vec<f64>>,
    pub rungs: Vec<Vec<Profile>>,
}

impl LadderData {
    /// Returns the number of realms in the ladder.
    #[must_use]
    pub fn realm_count(&self) -> usize {
        self.ladders.len()
    }

    /// Borrows the pre-scaled rung profile for `(realm, k)`.
    #[must_use]
    pub fn rung_profile(&self, realm: usize, k: i32) -> &Profile {
        &self.rungs[realm][(k - self.k_min) as usize]
    }

    /// Borrows the Elo ladder row for `realm`.
    #[must_use]
    pub fn ladder_row(&self, realm: usize) -> &[f64] {
        &self.ladders[realm]
    }
}

/// Builds immutable pre-scaled [`LadderData`].
pub fn build_ladder_data(
    typical_profiles: &[&Profile],
    ladders: Vec<Vec<f64>>,
    k_min: i32,
    k_max: i32,
    rung_div: i32,
) -> Result<LadderData, String> {
    if k_min > k_max {
        return Err("k_min must be <= k_max".to_owned());
    }
    if rung_div <= 0 {
        return Err("rung_div must be >= 1".to_owned());
    }
    if typical_profiles.is_empty() || typical_profiles.len() != ladders.len() {
        return Err("typical_profiles and ladders size mismatch".to_owned());
    }
    let n_rungs = (k_max - k_min + 1) as usize;
    for row in &ladders {
        if row.len() != n_rungs {
            return Err("ladder row size mismatch".to_owned());
        }
    }
    let denom = 2.0 * f64::from(rung_div);
    let mut rungs = Vec::with_capacity(typical_profiles.len());
    for base in typical_profiles {
        let mut row = Vec::with_capacity(n_rungs);
        for rk in k_min..=k_max {
            let g = gmath::pow(2.0, f64::from(rk) / denom);
            row.push(scale_profile_rung(base, g));
        }
        rungs.push(row);
    }
    Ok(LadderData {
        k_min,
        k_max,
        rung_div,
        ladders,
        rungs,
    })
}

/// Bradley-Terry / Elo expected score.
#[must_use]
pub fn expected_score(ra: f64, rb: f64) -> f64 {
    1.0 / (1.0 + gmath::pow(10.0, (rb - ra) / 400.0))
}

/// Single rung probe summary.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct PanelProbeOut {
    pub k: i32,
    pub fights: i32,
    pub score: f64,
}

/// Knobs governing panel search step sizes and probe counts.
#[derive(Debug, Clone, Copy)]
pub struct PanelKnobs {
    pub warm_step: i32,
    pub cold_step: i32,
    pub probe_fights: i32,
    pub coarse_probe_fights: i32,
    pub coarse_bracket: i32,
    pub prior_games: f64,
}

impl Default for PanelKnobs {
    fn default() -> Self {
        Self {
            warm_step: 16,
            cold_step: 64,
            probe_fights: 8,
            coarse_probe_fights: 4,
            coarse_bracket: 32,
            prior_games: 1.0,
        }
    }
}

/// Input job for one fighter panel rating search.
#[derive(Debug, Clone)]
pub struct PanelJobIn {
    pub profile: Profile,
    pub id: String,
    pub realm: usize,
    pub warm: bool,
    pub start_k: i32,
    pub coarse: bool,
    pub counts: Vec<(i32, i32)>,
}

/// Output result for one fighter panel rating search.
#[derive(Debug, Default, Clone, PartialEq)]
pub struct PanelJobOut {
    pub completed: bool,
    pub base: f64,
    pub fights: i32,
    pub probes: Vec<PanelProbeOut>,
    pub counts: Vec<(i32, i32)>,
}

fn rung_count_mut(counts: &mut Vec<(i32, i32)>, rk: i32) -> &mut i32 {
    if let Some(pos) = counts.iter().position(|&(k0, _)| k0 == rk) {
        return &mut counts[pos].1;
    }
    counts.push((rk, 0));
    let last = counts.len() - 1;
    &mut counts[last].1
}

/// Exact 60-step bisection MLE solver with NO majority early-exit (`rating_batch.hpp::solve_base`).
#[must_use]
pub fn solve_base(
    probes: &[PanelProbeOut],
    start_rating: f64,
    ladder_row: &[f64],
    k_min: i32,
    prior: f64,
) -> f64 {
    const BISECT_STEPS: usize = 60;
    let mut lo = ladder_row.first().copied().unwrap_or(0.0) - 2000.0;
    let mut hi = ladder_row.last().copied().unwrap_or(0.0) + 2000.0;
    let mut want = prior * 0.5;
    for p in probes {
        want += p.score;
    }
    for _ in 0..BISECT_STEPS {
        let mid = (lo + hi) * 0.5;
        let mut got = prior * expected_score(mid, start_rating);
        for p in probes {
            got += f64::from(p.fights) * expected_score(mid, ladder_row[(p.k - k_min) as usize]);
        }
        if got < want {
            lo = mid;
        } else {
            hi = mid;
        }
    }
    (lo + hi) * 0.5
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum WalkPhase {
    Init,
    Step,
    Bisect,
    Done,
}

/// Exact state machine matching `rating_batch.hpp::PanelWalkState`.
#[derive(Debug, Clone, Copy)]
pub struct PanelWalkState {
    phase: WalkPhase,
    k_min: i32,
    k_max: i32,
    step: i32,
    bracket_stop: i32,
    pub fights: i32,
    pub cur_k: i32,
    has_win: bool,
    has_loss: bool,
    last_win: i32,
    last_loss: i32,
}

impl PanelWalkState {
    /// Initializes a walk at `start_k`.
    #[must_use]
    pub const fn new(
        k_min: i32,
        k_max: i32,
        start_k: i32,
        step: i32,
        bracket_stop: i32,
        fights: i32,
    ) -> Self {
        Self {
            phase: WalkPhase::Init,
            k_min,
            k_max,
            step,
            bracket_stop,
            fights,
            cur_k: start_k,
            has_win: false,
            has_loss: false,
            last_win: 0,
            last_loss: 0,
        }
    }

    /// Returns `true` when the walk has terminated.
    #[must_use]
    pub const fn done(&self) -> bool {
        matches!(self.phase, WalkPhase::Done)
    }

    fn clamp_k(&self, v: i32) -> i32 {
        v.clamp(self.k_min, self.k_max)
    }

    fn enter_bisect(&mut self) {
        if self.has_win
            && self.has_loss
            && self.last_loss > self.last_win
            && (self.last_loss - self.last_win > self.bracket_stop)
        {
            self.phase = WalkPhase::Bisect;
            self.cur_k = gmath::floori(f64::from(self.last_win + self.last_loss) * 0.5) as i32;
        } else {
            self.phase = WalkPhase::Done;
        }
    }

    /// Advances the walk using the exact summed `score` over all `fights`.
    pub fn advance(&mut self, score: f64) {
        let won = score > (f64::from(self.fights) * 0.5);
        match self.phase {
            WalkPhase::Init => {
                if won {
                    self.has_win = true;
                    self.last_win = self.cur_k;
                } else {
                    self.has_loss = true;
                    self.last_loss = self.cur_k;
                }
                self.phase = WalkPhase::Step;
                let nk = self.clamp_k(self.cur_k + if won { self.step } else { -self.step });
                if nk == self.cur_k {
                    self.enter_bisect();
                } else {
                    self.cur_k = nk;
                }
            }
            WalkPhase::Step => {
                if won {
                    if !self.has_win || self.cur_k > self.last_win {
                        self.has_win = true;
                        self.last_win = self.cur_k;
                    }
                } else if !self.has_loss || self.cur_k < self.last_loss {
                    self.has_loss = true;
                    self.last_loss = self.cur_k;
                }
                if (self.has_win && self.has_loss && self.last_loss > self.last_win)
                    || self.cur_k == self.k_min
                    || self.cur_k == self.k_max
                {
                    self.enter_bisect();
                    return;
                }
                self.step *= 2;
                let nk = self.clamp_k(self.cur_k + if won { self.step } else { -self.step });
                if nk == self.cur_k {
                    self.enter_bisect();
                } else {
                    self.cur_k = nk;
                }
            }
            WalkPhase::Bisect => {
                if won {
                    self.last_win = self.cur_k;
                } else {
                    self.last_loss = self.cur_k;
                }
                if self.last_loss - self.last_win > self.bracket_stop {
                    self.cur_k =
                        gmath::floori(f64::from(self.last_win + self.last_loss) * 0.5) as i32;
                } else {
                    self.phase = WalkPhase::Done;
                }
            }
            WalkPhase::Done => {}
        }
    }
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
    let n = a_idx.len();
    let eval_with = |f: &mut Fight, i: usize| -> f64 {
        let side_a = as_a[i];
        let (pa, pb) = if side_a {
            (&profiles[a_idx[i]], &profiles[b_idx[i]])
        } else {
            (&profiles[b_idx[i]], &profiles[a_idx[i]])
        };
        f.init(pa, pb, seeds[i], &FightOptions::default());
        let res = f.run();
        fight_score_from_result(&res, side_a)
    };
    #[cfg(feature = "parallel")]
    {
        use rayon::prelude::*;
        (0..n)
            .into_par_iter()
            .map_init(|| Box::new(Fight::new(k.clone())), |f, i| eval_with(f, i))
            .collect()
    }
    #[cfg(not(feature = "parallel"))]
    {
        let mut f = Box::new(Fight::new(k.clone()));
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
    let n = a_idx.len();
    let eval_with = |f: &mut Fight, i: usize| -> MirrorOut {
        let sw = swap_sides[i];
        let (pa, pb) = if sw {
            (&profiles[b_idx[i]], &profiles[a_idx[i]])
        } else {
            (&profiles[a_idx[i]], &profiles[b_idx[i]])
        };
        f.init(pa, pb, seeds[i], &FightOptions::default());
        let res = f.run();
        mirror_from_fight(&res, sw)
    };
    #[cfg(feature = "parallel")]
    {
        use rayon::prelude::*;
        (0..n)
            .into_par_iter()
            .map_init(|| Box::new(Fight::new(k.clone())), |f, i| eval_with(f, i))
            .collect()
    }
    #[cfg(not(feature = "parallel"))]
    {
        let mut f = Box::new(Fight::new(k.clone()));
        (0..n).map(|i| eval_with(&mut f, i)).collect()
    }
}

/// Runs a batch of panel rating searches; parallel execution writes indexed slots
/// and folds every probe's score in strict fight index order (1T == 2T == 16T bit-identical).
pub fn run_panels_batch(
    k: &Constants,
    ladder: &LadderData,
    jobs: &[PanelJobIn],
    knobs: &PanelKnobs,
    game_seed: i64,
    season: i64,
) -> Vec<PanelJobOut> {
    let eval_panel = |job: &PanelJobIn| -> PanelJobOut {
        let step0 = if job.warm {
            knobs.warm_step
        } else {
            knobs.cold_step
        };
        let fights = if job.coarse {
            knobs.coarse_probe_fights
        } else {
            knobs.probe_fights
        };
        let stop = if job.coarse { knobs.coarse_bracket } else { 1 };
        let mut walk =
            PanelWalkState::new(ladder.k_min, ladder.k_max, job.start_k, step0, stop, fights);
        let mut counts = job.counts.clone();
        let mut probes = Vec::with_capacity(16);
        let mut total_fights = 0;
        let opt = FightOptions::default();
        while !walk.done() {
            let rk = walk.cur_k;
            let rung = ladder.rung_profile(job.realm, rk);
            let base_seed = panel_probe_base_seed(game_seed, season, &job.id, job.realm as i32, rk);
            let idx0 = *rung_count_mut(&mut counts, rk);
            let run_fight_with = |f: &mut Fight, i: i32| -> f64 {
                let as_a = (i % 2) == 0;
                let (pa, pb) = if as_a {
                    (&job.profile, rung)
                } else {
                    (rung, &job.profile)
                };
                let seed = (base_seed + i64::from(idx0 + i)) as u64;
                f.init(pa, pb, seed, &opt);
                let res = f.run();
                fight_score_from_result(&res, as_a)
            };
            #[cfg(feature = "parallel")]
            let slot_scores: Vec<f64> = {
                use rayon::prelude::*;
                (0..fights)
                    .into_par_iter()
                    .map_init(
                        || Box::new(Fight::new(k.clone())),
                        |f, i| run_fight_with(f, i),
                    )
                    .collect()
            };
            #[cfg(not(feature = "parallel"))]
            let slot_scores: Vec<f64> = {
                let mut f = Box::new(Fight::new(k.clone()));
                (0..fights).map(|i| run_fight_with(&mut f, i)).collect()
            };
            let mut s = 0.0;
            for sc in slot_scores {
                s += sc;
            }
            *rung_count_mut(&mut counts, rk) = idx0 + fights;
            probes.push(PanelProbeOut {
                k: rk,
                fights,
                score: s,
            });
            total_fights += fights;
            walk.advance(s);
        }
        let lad = ladder.ladder_row(job.realm);
        let start_rating = lad[(job.start_k - ladder.k_min) as usize];
        let base = solve_base(&probes, start_rating, lad, ladder.k_min, knobs.prior_games);
        PanelJobOut {
            completed: true,
            base,
            fights: total_fights,
            probes,
            counts,
        }
    };
    #[cfg(feature = "parallel")]
    {
        use rayon::prelude::*;
        jobs.par_iter().map(eval_panel).collect()
    }
    #[cfg(not(feature = "parallel"))]
    {
        jobs.iter().map(eval_panel).collect()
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
    let mut f = Box::new(Fight::new(k.clone()));
    let opt = FightOptions::default();
    jobs.iter()
        .map(|job| {
            let step0 = if job.warm {
                knobs.warm_step
            } else {
                knobs.cold_step
            };
            let fights = if job.coarse {
                knobs.coarse_probe_fights
            } else {
                knobs.probe_fights
            };
            let stop = if job.coarse { knobs.coarse_bracket } else { 1 };
            let mut walk =
                PanelWalkState::new(ladder.k_min, ladder.k_max, job.start_k, step0, stop, fights);
            let mut counts = job.counts.clone();
            let mut probes = Vec::with_capacity(16);
            let mut total_fights = 0;
            while !walk.done() {
                let rk = walk.cur_k;
                let rung = ladder.rung_profile(job.realm, rk);
                let base_seed =
                    panel_probe_base_seed(game_seed, season, &job.id, job.realm as i32, rk);
                let idx0 = *rung_count_mut(&mut counts, rk);
                let mut s = 0.0;
                for i in 0..fights {
                    let as_a = (i % 2) == 0;
                    let (pa, pb) = if as_a {
                        (&job.profile, rung)
                    } else {
                        (rung, &job.profile)
                    };
                    let seed = (base_seed + i64::from(idx0 + i)) as u64;
                    f.init(pa, pb, seed, &opt);
                    let res = f.run();
                    s += fight_score_from_result(&res, as_a);
                }
                *rung_count_mut(&mut counts, rk) = idx0 + fights;
                probes.push(PanelProbeOut {
                    k: rk,
                    fights,
                    score: s,
                });
                total_fights += fights;
                walk.advance(s);
            }
            let lad = ladder.ladder_row(job.realm);
            let start_rating = lad[(job.start_k - ladder.k_min) as usize];
            let base = solve_base(&probes, start_rating, lad, ladder.k_min, knobs.prior_games);
            PanelJobOut {
                completed: true,
                base,
                fights: total_fights,
                probes,
                counts,
            }
        })
        .collect()
}
