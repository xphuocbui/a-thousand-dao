//! Immutable ladder data, Bradley-Terry MLE solver, and panel walk state machine.
//!
//! Companion module to [`crate::ranking`], re-exported there so callers keep
//! the `sim_combat::ranking::*` namespace.

use std::sync::{Arc, OnceLock};

use sim_core::gmath;

use crate::types::Profile;

fn default_rung_profile() -> &'static Arc<Profile> {
    static DEFAULT: OnceLock<Arc<Profile>> = OnceLock::new();
    DEFAULT.get_or_init(|| Arc::new(Profile::default()))
}

/// Scales a baseline profile to ladder rung multiplier `g`.
#[must_use]
pub fn scale_profile_rung(base: &Profile, g: f64) -> Profile {
    let mut out = base.clone();
    if !g.is_finite() || g <= 0.0 {
        return out;
    }
    out.stage_mult *= g;
    out.n_body *= g;
    out.n_qi *= g;
    out.block /= g;
    out.body_block /= g;
    out
}

/// Immutable pre-scaled ladder rungs for all realms.
#[derive(Debug, Clone)]
pub struct LadderData {
    pub k_min: i32,
    pub k_max: i32,
    pub rung_div: i32,
    pub ladders: Vec<Vec<f64>>,
    pub rungs: Vec<Vec<Arc<Profile>>>,
}

impl LadderData {
    /// Returns the number of realms in the ladder.
    #[must_use]
    pub fn realm_count(&self) -> usize {
        self.ladders.len()
    }

    /// Borrows the pre-scaled rung profile for `(realm, k)`, clamping both indices safely.
    #[must_use]
    pub fn rung_profile(&self, realm: usize, k: i32) -> &Profile {
        let Some(row) = self
            .rungs
            .get(realm.min(self.rungs.len().saturating_sub(1)))
            .filter(|r| !r.is_empty())
        else {
            return default_rung_profile().as_ref();
        };
        let hi_k = self.k_max.max(self.k_min);
        let idx = (i64::from(k.clamp(self.k_min, hi_k)) - i64::from(self.k_min)).max(0) as usize;
        row[idx.min(row.len() - 1)].as_ref()
    }

    /// Clones the shared `Arc<Profile>` handle for `(realm, k)`, clamping both indices safely.
    #[must_use]
    pub fn rung_profile_arc(&self, realm: usize, k: i32) -> Arc<Profile> {
        let Some(row) = self
            .rungs
            .get(realm.min(self.rungs.len().saturating_sub(1)))
            .filter(|r| !r.is_empty())
        else {
            return Arc::clone(default_rung_profile());
        };
        let hi_k = self.k_max.max(self.k_min);
        let idx = (i64::from(k.clamp(self.k_min, hi_k)) - i64::from(self.k_min)).max(0) as usize;
        Arc::clone(&row[idx.min(row.len() - 1)])
    }

    /// Borrows the Elo ladder row for `realm`, or `&[]` when out of range.
    #[must_use]
    pub fn ladder_row(&self, realm: usize) -> &[f64] {
        self.ladders.get(realm).map_or(&[], Vec::as_slice)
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
    let n_rungs = (i64::from(k_max) - i64::from(k_min) + 1) as usize;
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
            if !g.is_finite() || g <= 0.0 {
                return Err(format!(
                    "ladder rung multiplier non-finite or <= 0 at k={rk}"
                ));
            }
            row.push(Arc::new(scale_profile_rung(base, g)));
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
    if ladder_row.is_empty() {
        return (lo + hi) * 0.5;
    }
    let max_idx = (ladder_row.len() - 1) as i64;
    let mut want = prior * 0.5;
    for p in probes {
        want += p.score;
    }
    for _ in 0..BISECT_STEPS {
        let mid = (lo + hi) * 0.5;
        let mut got = prior * expected_score(mid, start_rating);
        for p in probes {
            let idx = (i64::from(p.k) - i64::from(k_min)).clamp(0, max_idx) as usize;
            got += f64::from(p.fights) * expected_score(mid, ladder_row[idx]);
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
    /// Initializes a walk at `start_k` (clamped to `[k_min, k_max]`, with `step, bracket_stop, fights >= 1`).
    #[must_use]
    pub const fn new(
        k_min: i32,
        k_max: i32,
        start_k: i32,
        step: i32,
        bracket_stop: i32,
        fights: i32,
    ) -> Self {
        let hi = if k_max < k_min { k_min } else { k_max };
        let cur_k = if start_k < k_min {
            k_min
        } else if start_k > hi {
            hi
        } else {
            start_k
        };
        Self {
            phase: WalkPhase::Init,
            k_min,
            k_max: hi,
            step: if step < 1 { 1 } else { step },
            bracket_stop: if bracket_stop < 1 { 1 } else { bracket_stop },
            fights: if fights < 1 { 1 } else { fights },
            cur_k,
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
        v.clamp(self.k_min, self.k_max.max(self.k_min))
    }

    fn next_bisect_mid(&self) -> Option<i32> {
        if i64::from(self.last_loss) - i64::from(self.last_win) <= i64::from(self.bracket_stop) {
            return None;
        }
        let mid =
            gmath::floori((f64::from(self.last_win) + f64::from(self.last_loss)) * 0.5) as i32;
        (mid > self.last_win && mid < self.last_loss).then_some(self.clamp_k(mid))
    }

    fn enter_bisect(&mut self) {
        if self.has_win
            && self.has_loss
            && self.last_loss > self.last_win
            && let Some(mid) = self.next_bisect_mid()
        {
            self.phase = WalkPhase::Bisect;
            self.cur_k = mid;
        } else {
            self.phase = WalkPhase::Done;
        }
    }

    fn advance_step(&mut self, won: bool) {
        let nk = self.clamp_k(if won {
            self.cur_k.saturating_add(self.step)
        } else {
            self.cur_k.saturating_sub(self.step)
        });
        if nk == self.cur_k {
            self.enter_bisect();
        } else {
            self.cur_k = nk;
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
                self.advance_step(won);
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
                self.step = self.step.saturating_mul(2);
                self.advance_step(won);
            }
            WalkPhase::Bisect => {
                if won {
                    self.last_win = self.cur_k;
                } else {
                    self.last_loss = self.cur_k;
                }
                if let Some(mid) = self.next_bisect_mid() {
                    self.cur_k = mid;
                } else {
                    self.phase = WalkPhase::Done;
                }
            }
            WalkPhase::Done => {}
        }
    }
}
