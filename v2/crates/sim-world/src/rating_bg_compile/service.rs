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

    /// Commits the pending `T-1` batch ratings into `db.ratings` (only for living people)
    /// and returns the rolled season if any.
    pub fn roll_ratings_into_db(
        &mut self,
        db: &mut WorldDb,
        panel_ids: &[PersonId],
    ) -> Option<i64> {
        let res = self.pending_result.take()?;
        let rolled_season = self.pending_season.take()?;
        for (pid, panel) in panel_ids.iter().zip(res.panel_outputs.iter()) {
            if !panel.completed {
                continue;
            }
            if db.people.get(*pid).is_none_or(|p| !p.alive) {
                continue;
            }
            let prev = self.active_ratings.get(pid).copied();
            let realm = db.people.get(*pid).map(|p| p.realm_index);
            self.active_ratings.insert(*pid, panel.base);
            db.ratings.insert(
                pid.to_string(),
                RatingRecord {
                    id: pid.to_string(),
                    base: Some(panel.base),
                    offset: Some(0.0),
                    n: Some(i64::from(panel.fights)),
                    state: Some("ok".to_owned()),
                    realm,
                    prev,
                    prev_realm: realm,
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
        .and_then(|tp| tp.get("khi_van"))
        .and_then(serde_json::Value::as_f64)
        .map_or(5000_i64, |v| gmath::round(v * 100.0) as i64);
    let age_q = gmath::round(person.age * 4.0) as i64;
    let dan_q = gmath::round(person.dan_doc * 100.0) as i64;
    let tam_q = gmath::round(person.tam_ma * 100.0) as i64;
    let vit_q = gmath::round(person.vitality * 1000.0) as i64;
    format!(
        "{}|{}|{}|{}|{}|{}",
        person.realm_index, kv_q, dan_q, tam_q, age_q, vit_q
    )
}
