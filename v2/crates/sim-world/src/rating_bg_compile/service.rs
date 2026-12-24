//! `T-1` lag background rating compile service managing snapshots and rolling results into `WorldDb`.
//!
//! Mirrors `src/gameplay/combat/ranking/rating_bg_compile.gd`. Never reads live `WorldDb`
//! from worker threads; all snapshots are cloned up front on the main thread.

use sim_core::{OrdMap, PersonId, gmath};
use sim_data::{PersonRecord, RatingRecord};
use sim_state::WorldDb;

use crate::rating_bg_compile::season_batch::{
    RatingBudgetConfig, SeasonBatchInput, SeasonBatchResult, run_season_batch,
};

/// Minimal immutable snapshot of a fighter for off-thread compilation.
#[derive(Debug, Clone)]
pub struct SnapshotEntry {
    pub id: PersonId,
    pub realm_index: i64,
    pub ephemeral_key: String,
    pub record: PersonRecord,
}

/// Deferred compile plan attached to a single `T-1` lag season batch.
#[derive(Debug, Default, Clone)]
pub struct RatingCompilePlan {
    pub season: i64,
    pub entries: Vec<SnapshotEntry>,
    pub budget: RatingBudgetConfig,
}

/// Stateful `T-1` lag ratings service holding active committed ratings and pending batch state.
#[derive(Debug, Default, Clone)]
pub struct RatingBgService {
    enabled: bool,
    budget: RatingBudgetConfig,
    pending_season: Option<i64>,
    pending_result: Option<SeasonBatchResult>,
    active_ratings: OrdMap<PersonId, f64>,
}

impl RatingBgService {
    /// Creates a new service with configurable `live_budget` (`2,400`) and `stress_budget` (`6,000`).
    #[must_use]
    pub fn new(enabled: bool, budget: RatingBudgetConfig) -> Self {
        Self {
            enabled,
            budget,
            pending_season: None,
            pending_result: None,
            active_ratings: OrdMap::new(),
        }
    }

    /// Returns whether ratings are active.
    #[must_use]
    pub const fn is_enabled(&self) -> bool {
        self.enabled
    }

    /// Returns the configured live/stress budget.
    #[must_use]
    pub const fn budget(&self) -> RatingBudgetConfig {
        self.budget
    }

    /// Reads the last committed rating for `pid`, defaulting to `1000.0`.
    #[must_use]
    pub fn rating_of(&self, pid: PersonId) -> f64 {
        self.active_ratings.get(&pid).copied().unwrap_or(1000.0)
    }

    /// Builds an immutable snapshot plan of living non-beast fighters up to `live_budget`.
    #[must_use]
    pub fn snapshot_people_for_compile(
        &self,
        db: &WorldDb,
        season: i64,
        stress_mode: bool,
    ) -> RatingCompilePlan {
        let cap = if stress_mode {
            self.budget.stress_budget
        } else {
            self.budget.live_budget
        };
        let mut living: Vec<PersonId> = db
            .living()
            .iter()
            .copied()
            .filter(|&pid| db.people.get(pid).is_some_and(|p| p.alive && !p.is_beast))
            .collect();
        living.sort_by(|a, b| a.cmp_numeric(*b));
        living.truncate(cap);
        let entries = living
            .into_iter()
            .filter_map(|pid| {
                let p = db.people.get(pid)?;
                Some(SnapshotEntry {
                    id: pid,
                    realm_index: p.realm_index,
                    ephemeral_key: build_ephemeral_key(p),
                    record: p.clone(),
                })
            })
            .collect();
        RatingCompilePlan {
            season,
            entries,
            budget: self.budget,
        }
    }

    /// Starts (and computes) a `T-1` lag ratings batch for `input`.
    pub fn start_ratings_batch(&mut self, input: &SeasonBatchInput) {
        if !self.enabled {
            return;
        }
        let result = run_season_batch(input);
        self.pending_season = Some(input.season);
        self.pending_result = Some(result);
    }

    /// Commits the pending `T-1` batch ratings into `db.ratings` (keyed by each output's own
    /// `PersonId`, never zipped against a differently-sorted slice), preserving `prev_realm` and
    /// marking dead previously-rated fighters `"gone"`.
    pub fn roll_ratings_into_db(
        &mut self,
        db: &mut WorldDb,
        panel_ids: &[PersonId],
    ) -> Option<i64> {
        let res = self.pending_result.take()?;
        let rolled_season = self.pending_season.take()?;
        let mut pairs: Vec<(PersonId, &sim_combat::ranking::PanelJobOut)> =
            Vec::with_capacity(res.panel_outputs.len());
        if res.panel_ids.len() == res.panel_outputs.len() {
            for (id_s, panel) in res.panel_ids.iter().zip(res.panel_outputs.iter()) {
                if let Ok(pid) = id_s.parse::<PersonId>() {
                    pairs.push((pid, panel));
                }
            }
        } else {
            for (pid, panel) in panel_ids.iter().zip(res.panel_outputs.iter()) {
                pairs.push((*pid, panel));
            }
        }
        // Mark any tracked dead fighter `"gone"`.
        let mut gone_ids = Vec::new();
        for &pid in self.active_ratings.keys() {
            if db.people.get(pid).is_none_or(|p| !p.alive) {
                gone_ids.push(pid);
            }
        }
        for pid in gone_ids {
            self.active_ratings.shift_remove(&pid);
            let k = pid.to_string();
            if let Some(rec) = db.ratings.get_mut(&k) {
                rec.state = Some("gone".to_owned());
            }
        }
        for (pid, panel) in pairs {
            if !panel.completed {
                continue;
            }
            let pid_s = pid.to_string();
            if db.people.get(pid).is_none_or(|p| !p.alive) {
                self.active_ratings.shift_remove(&pid);
                if let Some(rec) = db.ratings.get_mut(&pid_s) {
                    rec.state = Some("gone".to_owned());
                }
                continue;
            }
            let prior = db.ratings.get(&pid_s);
            let prev = self
                .active_ratings
                .get(&pid)
                .copied()
                .or_else(|| prior.and_then(|r| r.base));
            let realm = db.people.get(pid).map(|p| p.realm_index);
            let prev_realm = prior.and_then(|r| r.realm).or(realm);
            self.active_ratings.insert(pid, panel.base);
            db.ratings.insert(
                pid_s.clone(),
                RatingRecord {
                    id: pid_s,
                    base: Some(panel.base),
                    offset: Some(0.0),
                    n: Some(i64::from(panel.fights)),
                    state: Some("ok".to_owned()),
                    realm,
                    prev,
                    prev_realm,
                    ..RatingRecord::default()
                },
            );
        }
        db.ratings.insert(
            "~season".to_owned(),
            RatingRecord {
                id: "~season".to_owned(),
                n: Some(rolled_season),
                sig: Some(res.digest_hex),
                ..RatingRecord::default()
            },
        );
        Some(rolled_season)
    }
}

/// Deterministic ephemeral key mirroring `RatingBgCompile.compile_ephemeral_parts_full`.
#[must_use]
pub fn build_ephemeral_key(person: &PersonRecord) -> String {
    let kv_q = person
        .thien_phu
        .as_ref()
        .map_or(5000_i64, |tp| gmath::round(tp.khi_van * 100.0) as i64);
    let age_q = gmath::round(person.age * 4.0) as i64;
    let dan_q = gmath::round(person.dan_doc * 100.0) as i64;
    let tam_q = gmath::round(person.tam_ma * 100.0) as i64;
    let vit_q = gmath::round(person.vitality * 1000.0) as i64;
    format!(
        "{}|{}|{}|{}|{}|{}",
        person.realm_index, kv_q, dan_q, tam_q, age_q, vit_q
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_combat::ranking::PanelJobOut;

    #[test]
    fn roll_ratings_matches_panel_ids_not_numeric_zip_and_preserves_prev_realm() {
        let mut db = WorldDb::new();
        let p2 = PersonId::from_u32(2).unwrap_or_else(|| unreachable!());
        let p10 = PersonId::from_u32(10).unwrap_or_else(|| unreachable!());
        for (pid, realm) in [(p2, 1_i64), (p10, 3_i64)] {
            db.upsert_person(
                pid,
                PersonRecord {
                    id: pid.to_string(),
                    alive: true,
                    realm_index: realm,
                    ..PersonRecord::default()
                },
            );
        }
        // Seed prior realm for p10 so prev_realm must stay 2 when p10 is now realm 3.
        db.ratings.insert(
            "p10".to_owned(),
            RatingRecord {
                id: "p10".to_owned(),
                base: Some(1200.0),
                realm: Some(2),
                ..RatingRecord::default()
            },
        );
        let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
        svc.pending_season = Some(4801);
        // Lexicographic order from `run_season_batch`: ["p10", "p2"].
        svc.pending_result = Some(SeasonBatchResult {
            season: 4801,
            pair_scores: Vec::new(),
            pair_score_fold: 0.0,
            panel_ids: vec!["p10".to_owned(), "p2".to_owned()],
            panel_outputs: vec![
                PanelJobOut {
                    completed: true,
                    base: 1750.0,
                    fights: 12,
                    probes: Vec::new(),
                    counts: Vec::new(),
                },
                PanelJobOut {
                    completed: true,
                    base: 910.0,
                    fights: 10,
                    probes: Vec::new(),
                    counts: Vec::new(),
                },
            ],
            digest_hex: "abc".to_owned(),
        });
        // Caller passes numeric order [p2, p10]; must STILL assign 1750 -> p10 and 910 -> p2!
        assert_eq!(svc.roll_ratings_into_db(&mut db, &[p2, p10]), Some(4801));
        assert_eq!(db.ratings.get("p10").and_then(|r| r.base), Some(1750.0));
        assert_eq!(db.ratings.get("p10").and_then(|r| r.prev_realm), Some(2));
        assert_eq!(db.ratings.get("p2").and_then(|r| r.base), Some(910.0));
    }
}
