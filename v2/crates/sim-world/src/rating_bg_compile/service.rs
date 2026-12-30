//! `T-1` lag background rating compile service managing snapshots and rolling results into `WorldDb`.
//!
//! Mirrors `src/gameplay/combat/ranking/rating_bg_compile.gd` and `rating_service.gd`. Never reads
//! live `WorldDb` from worker threads; all snapshots are cloned up front on the main thread.

use sim_combat::ranking::expected_score;
use sim_core::{OrdMap, PersonId, gmath};
use sim_data::records_world::RatingSeedsRecord;
use sim_data::{DataVal, PersonRecord, RatingRecord};
use sim_state::WorldDb;

pub use crate::rating_bg_compile::ephemeral_key::{
    build_ephemeral_key, build_ephemeral_key_at_season, build_ephemeral_key_with_db,
    build_rating_sig, build_rating_sig_at_season,
};
use crate::rating_bg_compile::season_batch::{
    DEFAULT_PANEL_BUDGET_SHARE, PanelSnapshotMeta, RatingBudgetConfig, SeasonBatchInput,
    SeasonBatchResult, run_season_batch_with_meta,
};

/// Default Elo constants mirroring `assets/data/combat_rankings.json`.
pub const RATING_K0: f64 = 48.0;
pub const RATING_K_MIN: f64 = 16.0;
pub const RATING_N_HALF: f64 = 10.0;
pub const RATING_OFFSET_CAP: f64 = 200.0;
pub const RATING_OFFSET_KEEP: f64 = 0.5;
pub const RATING_DATA_VERSION: &str = "f1ed872cbcf8b3be";

fn snap_01(v: f64) -> f64 {
    gmath::round(v * 10.0) / 10.0
}

struct PendingPanel<'a> {
    pid: PersonId,
    panel: &'a sim_combat::ranking::PanelJobOut,
    is_coarse: bool,
    snap_realm: Option<i64>,
    snap_sig: Option<&'a str>,
    snap_panels: Option<i64>,
}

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
#[derive(Debug, Clone)]
pub struct RatingBgService {
    enabled: bool,
    budget: RatingBudgetConfig,
    panel_budget_share: f64,
    data_version: String,
    k_0: f64,
    k_min: f64,
    n_half: f64,
    offset_cap: f64,
    offset_keep: f64,
    prev_synced: bool,
    prev_table_count: usize,
    prev_dirty: OrdMap<String, ()>,
    pending_season: Option<i64>,
    pending_result: Option<SeasonBatchResult>,
    active_ratings: OrdMap<PersonId, f64>,
}

impl Default for RatingBgService {
    fn default() -> Self {
        Self::new(false, RatingBudgetConfig::default())
    }
}

impl RatingBgService {
    /// Creates a new service with configurable `live_budget` (`2,400`) and `stress_budget` (`6,000`).
    #[must_use]
    pub fn new(enabled: bool, budget: RatingBudgetConfig) -> Self {
        Self {
            enabled,
            budget,
            panel_budget_share: DEFAULT_PANEL_BUDGET_SHARE,
            data_version: RATING_DATA_VERSION.to_owned(),
            k_0: RATING_K0,
            k_min: RATING_K_MIN,
            n_half: RATING_N_HALF,
            offset_cap: RATING_OFFSET_CAP,
            offset_keep: RATING_OFFSET_KEEP,
            prev_synced: false,
            prev_table_count: 0,
            prev_dirty: OrdMap::new(),
            pending_season: None,
            pending_result: None,
            active_ratings: OrdMap::new(),
        }
    }

    /// Retires `pid` from active ratings and clears any pending batch entry (`RC-W4R4-04`).
    pub fn retire_person(&mut self, pid: PersonId) {
        self.active_ratings.shift_remove(&pid);
        if let Some(res) = self.pending_result.as_mut() {
            let pid_s = pid.to_string();
            for (i, ppid) in res.panel_ids.iter().enumerate() {
                if ppid == &pid_s
                    && let Some(out) = res.panel_outputs.get_mut(i)
                {
                    out.completed = false;
                }
            }
        }
    }

    /// Mirrors an out-of-band `db.ratings` mutation (e.g. Mortal Challenge for Rank) into
    /// `active_ratings` and marks `prev_dirty` so the next `snapshot_prev` refreshes deltas
    /// (`RC-W5AR8-01`).
    pub fn sync_person_from_db(&mut self, db: &WorldDb, pid: PersonId) {
        let key = pid.to_string();
        if let Some(rec) = db.ratings.get(&key) {
            if rec.state.as_deref() == Some("gone") {
                self.active_ratings.shift_remove(&pid);
            } else if let Some(base) = rec.base {
                self.active_ratings
                    .insert(pid, snap_01(base + rec.offset.unwrap_or(0.0)));
            }
            self.prev_dirty.insert(key, ());
        }
    }

    /// Configures `data_version`, `panel_budget_share`, and Elo knobs (`K_0`, `K_min`, `n_half`,
    /// `offset_cap`, `offset_keep`) from `gd.combat_rankings` (`RC6-03-P2-37`).
    pub fn configure_from_gd(&mut self, gd: &sim_data::GameData) {
        if !gd.combat_rankings.data_version.is_empty() {
            self.data_version = gd.combat_rankings.data_version.clone();
        }
        let cfg = &gd.combat_rankings.config;
        if let Some(share) = cfg.get("panel_budget_share").and_then(DataVal::as_f64)
            && share.is_finite()
        {
            self.panel_budget_share = share.clamp(0.0, 1.0);
        }
        if let Some(v) = cfg.get("K_0").and_then(DataVal::as_f64)
            && v.is_finite()
            && v > 0.0
        {
            self.k_0 = v;
        }
        if let Some(v) = cfg.get("K_min").and_then(DataVal::as_f64)
            && v.is_finite()
            && v >= 0.0
        {
            self.k_min = v;
        }
        if let Some(v) = cfg.get("n_half").and_then(DataVal::as_f64)
            && v.is_finite()
            && v > 0.0
        {
            self.n_half = v;
        }
        if let Some(v) = cfg.get("offset_cap").and_then(DataVal::as_f64)
            && v.is_finite()
            && v >= 0.0
        {
            self.offset_cap = v;
        }
        if let Some(v) = cfg.get("offset_keep").and_then(DataVal::as_f64)
            && v.is_finite()
        {
            self.offset_keep = v.clamp(0.0, 1.0);
        }
    }

    /// Overrides the stamped rating data version string.
    pub fn set_data_version(&mut self, version: &str) {
        if !version.is_empty() {
            self.data_version = version.to_owned();
        }
    }

    /// Overrides the configured `panel_budget_share` (`0.0..=1.0`, explicit `0.0` disables panels).
    pub fn set_panel_budget_share(&mut self, share: f64) {
        if share.is_finite() {
            self.panel_budget_share = share.clamp(0.0, 1.0);
        }
    }

    /// Returns the configured `panel_budget_share` (`0.0..=1.0`).
    #[must_use]
    pub const fn panel_budget_share(&self) -> f64 {
        self.panel_budget_share
    }

    /// Returns the active Elo tuning tuple `(K_0, K_min, n_half, offset_cap, offset_keep)`.
    #[must_use]
    pub const fn elo_knobs(&self) -> (f64, f64, f64, f64, f64) {
        (
            self.k_0,
            self.k_min,
            self.n_half,
            self.offset_cap,
            self.offset_keep,
        )
    }

    /// Returns the active rating data version string.
    #[must_use]
    pub fn data_version(&self) -> &str {
        if self.data_version.is_empty() {
            RATING_DATA_VERSION
        } else {
            &self.data_version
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

    /// Reads the last committed rating for `pid`, hydrating from `db.ratings` if absent in memory.
    #[must_use]
    pub fn rating_of_in_db(&self, db: &WorldDb, pid: PersonId) -> f64 {
        self.active_ratings
            .get(&pid)
            .copied()
            .or_else(|| {
                db.ratings
                    .get(&pid.to_string())
                    .filter(|r| r.state.as_deref() != Some("gone"))
                    .and_then(|r| r.base.map(|b| b + r.offset.unwrap_or(0.0)))
            })
            .unwrap_or(1000.0)
    }

    /// Builds an immutable snapshot plan of living non-beast fighters up to `live_budget`,
    /// prioritizing player and cast fighters before rotating remaining NPCs deterministically
    /// by `season` (`RC15-3B-P1-08`).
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
        let mut priority: Vec<(u8, PersonId)> = Vec::new();
        let mut others: Vec<PersonId> = Vec::new();
        for &pid in db.living() {
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            if !p.alive || p.is_beast {
                continue;
            }
            if p.is_player {
                priority.push((0, pid));
            } else if p.cast_key.as_deref().is_some_and(|k| !k.is_empty()) {
                priority.push((1, pid));
            } else {
                others.push(pid);
            }
        }
        priority.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp_numeric(b.1)));
        others.sort_by(|a, b| a.cmp_numeric(*b));
        let rem = cap.saturating_sub(priority.len());
        if others.len() > rem && rem > 0 {
            let start = (season.max(0) as usize).saturating_mul(rem) % others.len();
            others.rotate_left(start);
        }
        let mut living: Vec<PersonId> = priority.into_iter().map(|(_, pid)| pid).collect();
        living.extend(others);
        living.truncate(cap);
        let entries = living
            .into_iter()
            .filter_map(|pid| {
                let p = db.people.get(pid)?;
                Some(SnapshotEntry {
                    id: pid,
                    realm_index: p.realm_index,
                    ephemeral_key: build_ephemeral_key_at_season(p, Some(db), Some(season)),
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

    /// Captures snapshot-time `(sig, realm, panels_before)` metadata for every panel job in `input`.
    #[must_use]
    pub fn capture_panel_snapshot_meta(
        db: &WorldDb,
        input: &SeasonBatchInput,
    ) -> OrdMap<String, PanelSnapshotMeta> {
        let mut meta = OrdMap::new();
        for job in &input.panel_jobs {
            let Ok(pid) = job.id.parse::<PersonId>() else {
                continue;
            };
            let Some(p) = db.people.get(pid) else {
                continue;
            };
            let sig = build_rating_sig_at_season(p, Some(db), Some(input.season));
            let panels_before = db.ratings.get(&job.id).and_then(|r| r.panels).unwrap_or(0);
            meta.insert(
                job.id.clone(),
                PanelSnapshotMeta {
                    sig,
                    realm: p.realm_index,
                    panels_before,
                },
            );
        }
        meta
    }

    /// Exports the pending `T-1` ratings batch into [`sim_state::RatingBatchState`] for save
    /// persistence (`IC-W14-M1-03`, zero TTD2 schema bump).
    #[must_use]
    pub fn export_pending_batch(&self) -> sim_state::RatingBatchState {
        super::persist::export_batch_state(self.pending_season, self.pending_result.as_ref())
    }

    /// Restores a pending `T-1` ratings batch from [`sim_state::RatingBatchState`] after load or
    /// rollback (`IC-W15-M2-04`), clearing stale `active_ratings` and resetting `prev_synced`.
    pub fn restore_pending_batch(&mut self, batch: &sim_state::RatingBatchState) {
        self.prev_synced = false;
        self.prev_dirty.clear();
        self.active_ratings.clear();
        if let Some((season, res)) = super::persist::restore_batch_state(batch) {
            self.pending_season = Some(season);
            self.pending_result = Some(res);
        } else {
            self.pending_season = None;
            self.pending_result = None;
        }
    }

    /// Hydrates in-memory `active_ratings` from persisted non-`"gone"` `db.ratings` entries
    /// (`IC-W15-M2-04`, called after load/rollback).
    pub fn hydrate_active_ratings_from_db(&mut self, db: &WorldDb) {
        self.active_ratings.clear();
        for (k, rec) in db.ratings.iter() {
            if k == "~season" || rec.state.as_deref() == Some("gone") {
                continue;
            }
            if let Ok(pid) = k.parse::<PersonId>()
                && let Some(base) = rec.base
            {
                self.active_ratings
                    .insert(pid, snap_01(base + rec.offset.unwrap_or(0.0)));
            }
        }
    }

    /// Starts (and computes) a `T-1` lag ratings batch for `input` without `WorldDb` snapshot
    /// metadata. Live callers MUST prefer [`Self::start_ratings_batch_with_db`] (`IC-W14-M3-03`).
    pub fn start_ratings_batch(&mut self, input: &SeasonBatchInput) {
        self.start_ratings_batch_with_meta(input, &OrdMap::new());
    }

    /// Starts a `T-1` lag ratings batch capturing snapshot-time `(sig, realm, panels_before)` from `db`
    /// so `roll_ratings_into_db` strictly enforces `T-1` lag invariance (`IC-M2-13`, `RC6-03-P1-40`).
    pub fn start_ratings_batch_with_db(&mut self, db: &WorldDb, input: &SeasonBatchInput) {
        if !self.enabled {
            return;
        }
        let meta = Self::capture_panel_snapshot_meta(db, input);
        self.start_ratings_batch_with_meta(input, &meta);
    }

    /// Starts a `T-1` lag ratings batch using explicit snapshot-time `panel_meta` (`IC-M2-13`).
    pub fn start_ratings_batch_with_meta(
        &mut self,
        input: &SeasonBatchInput,
        panel_meta: &OrdMap<String, PanelSnapshotMeta>,
    ) {
        if !self.enabled {
            return;
        }
        let share = self.panel_budget_share.clamp(0.0, 1.0);
        let result = run_season_batch_with_meta(input, share, panel_meta);
        self.pending_season = Some(input.season);
        self.pending_result = Some(result);
    }

    fn k_factor_for(&self, n: i64) -> f64 {
        (self.k_0 / (1.0 + (n.max(0) as f64) / self.n_half.max(1e-9))).max(self.k_min)
    }

    /// Snapshots `prev` / `prev_realm` before applying a non-empty rating batch (`rating_service.gd:2009-2039`),
    /// resetting stale deltas on previously-dirty untouched fighters (`RC6-03-P2-37`).
    fn snapshot_prev(&mut self, db: &mut WorldDb) {
        let cur_cnt = db.ratings.len();
        if !self.prev_synced || cur_cnt != self.prev_table_count {
            for (rid, rec) in db.ratings.iter_mut() {
                if rid == "~season" {
                    continue;
                }
                if let Some(base) = rec.base {
                    rec.prev = Some(snap_01(base + rec.offset.unwrap_or(0.0)));
                }
                if let Some(r) = rec.realm {
                    rec.prev_realm = Some(r);
                }
            }
            self.prev_synced = true;
            self.prev_dirty.clear();
            self.prev_table_count = cur_cnt;
        } else if !self.prev_dirty.is_empty() {
            let dirty_keys: Vec<String> = self.prev_dirty.keys().cloned().collect();
            for rid in dirty_keys {
                if rid == "~season" {
                    continue;
                }
                if let Some(rec) = db.ratings.get_mut(&rid) {
                    if let Some(base) = rec.base {
                        rec.prev = Some(snap_01(base + rec.offset.unwrap_or(0.0)));
                    }
                    if let Some(r) = rec.realm {
                        rec.prev_realm = Some(r);
                    }
                }
            }
            self.prev_dirty.clear();
            self.prev_table_count = cur_cnt;
        }
    }

    /// Commits the pending `T-1` batch ratings into `db.ratings` preserving `~season.kd_ids`/
    /// `kd_year` and fighter `seeds`/`extras`, resetting stale `prev`/`prev_realm` deltas on
    /// untouched fighters (`RC6-03-P2-37`), rejecting realm/`panels_before`/`gone` mismatches and
    /// stamping snapshot-time `sig` (`RC6-03-P1-40`), and marking dead fighters `"gone"`.
    pub fn roll_ratings_into_db(
        &mut self,
        db: &mut WorldDb,
        panel_ids: &[PersonId],
    ) -> Option<i64> {
        let res = self.pending_result.take()?;
        let rolled_season = self.pending_season.take()?;
        let version_s = self.data_version().to_owned();
        let mut panels_to_apply: Vec<PendingPanel<'_>> =
            Vec::with_capacity(res.panel_outputs.len());
        if res.panel_ids.len() == res.panel_outputs.len() {
            for (idx, (id_s, panel)) in res
                .panel_ids
                .iter()
                .zip(res.panel_outputs.iter())
                .enumerate()
            {
                if let Ok(pid) = id_s.parse::<PersonId>() {
                    panels_to_apply.push(PendingPanel {
                        pid,
                        panel,
                        is_coarse: res.panel_coarse.get(idx).copied().unwrap_or(false),
                        snap_realm: res.panel_realms.get(idx).copied(),
                        snap_sig: res.panel_sigs.get(idx).map(String::as_str),
                        snap_panels: res.panel_panels_before.get(idx).copied(),
                    });
                }
            }
        } else {
            for (idx, (pid, panel)) in panel_ids.iter().zip(res.panel_outputs.iter()).enumerate() {
                panels_to_apply.push(PendingPanel {
                    pid: *pid,
                    panel,
                    is_coarse: res.panel_coarse.get(idx).copied().unwrap_or(false),
                    snap_realm: res.panel_realms.get(idx).copied(),
                    snap_sig: res.panel_sigs.get(idx).map(String::as_str),
                    snap_panels: res.panel_panels_before.get(idx).copied(),
                });
            }
        }

        let has_rating_work =
            panels_to_apply.iter().any(|p| p.panel.completed) || !res.pair_ids.is_empty();
        if has_rating_work {
            if self.prev_synced {
                for pp in &panels_to_apply {
                    if pp.panel.completed {
                        self.prev_dirty.insert(pp.pid.to_string(), ());
                    }
                }
                for (lo_s, hi_s) in &res.pair_ids {
                    self.prev_dirty.insert(lo_s.clone(), ());
                    self.prev_dirty.insert(hi_s.clone(), ());
                }
            }
            self.snapshot_prev(db);
        }

        // Mark any tracked or previously-saved dead fighter `"gone"`.
        let mut gone_keys = Vec::new();
        for &pid in self.active_ratings.keys() {
            if db.people.get(pid).is_none_or(|p| !p.alive) {
                gone_keys.push((Some(pid), pid.to_string()));
            }
        }
        for (k, rec) in db.ratings.iter() {
            if k == "~season" || rec.state.as_deref() == Some("gone") {
                continue;
            }
            if let Ok(pid) = k.parse::<PersonId>()
                && db.people.get(pid).is_none_or(|p| !p.alive)
            {
                gone_keys.push((Some(pid), k.clone()));
            }
        }
        for (pid_opt, k) in gone_keys {
            if let Some(pid) = pid_opt {
                self.active_ratings.shift_remove(&pid);
            }
            if let Some(rec) = db.ratings.get_mut(&k) {
                rec.state = Some("gone".to_owned());
            }
        }

        for pp in panels_to_apply {
            let PendingPanel {
                pid,
                panel,
                is_coarse,
                snap_realm: snap_realm_opt,
                snap_sig: snap_sig_opt,
                snap_panels: snap_panels_opt,
            } = pp;
            if !panel.completed {
                continue;
            }
            let pid_s = pid.to_string();
            let Some(person_snap) = db.people.get(pid).filter(|p| p.alive).cloned() else {
                self.active_ratings.shift_remove(&pid);
                if let Some(rec) = db.ratings.get_mut(&pid_s) {
                    rec.state = Some("gone".to_owned());
                }
                continue;
            };
            // `IC-M2-13` / `RC6-03-P1-40`: enforce realm, `gone`, and `panels_before` guards.
            let existing_rec = db.ratings.get(&pid_s);
            if existing_rec.and_then(|r| r.state.as_deref()) == Some("gone") {
                continue;
            }
            if let Some(snap_r) = snap_realm_opt {
                if person_snap.realm_index != snap_r {
                    continue;
                }
                if existing_rec
                    .and_then(|r| r.realm)
                    .is_some_and(|rr| rr > snap_r)
                {
                    continue;
                }
            }
            if let Some(expected_panels) = snap_panels_opt
                && expected_panels >= 0
                && existing_rec.and_then(|r| r.panels).unwrap_or(0) != expected_panels
            {
                continue;
            }
            // Stamp snapshot-time `sig` (never live commit-time `sig` when snapshotted).
            let sig = snap_sig_opt
                .filter(|s| !s.is_empty())
                .map(str::to_owned)
                .unwrap_or_else(|| {
                    build_rating_sig_at_season(&person_snap, Some(db), Some(rolled_season))
                });
            let new_base = snap_01(panel.base);
            let realm = Some(snap_realm_opt.unwrap_or(person_snap.realm_index));
            if !db.ratings.contains_key(&pid_s) {
                db.ratings.insert(
                    pid_s.clone(),
                    RatingRecord {
                        id: pid_s.clone(),
                        prev_realm: Some(person_snap.realm_index),
                        ..RatingRecord::default()
                    },
                );
            }
            let Some(rec) = db.ratings.get_mut(&pid_s) else {
                continue;
            };
            let had_base = rec.base.is_some() && rec.state.as_deref() != Some("provisional");
            let prior_offset = rec.offset.unwrap_or(0.0);
            let prior_n = rec.n.unwrap_or(0);
            let prior_panels = rec.panels.unwrap_or(0);
            let keep = self.offset_keep;
            let (new_offset, new_n) = if had_base || prior_offset != 0.0 {
                (
                    snap_01(prior_offset * keep),
                    gmath::floor((prior_n.max(0) as f64) * keep) as i64,
                )
            } else {
                (0.0, prior_n.max(0))
            };
            rec.base = Some(new_base);
            rec.offset = Some(new_offset);
            rec.n = Some(new_n);
            rec.state = Some(if is_coarse { "stale" } else { "rated" }.to_owned());
            rec.realm = realm;
            rec.sig = Some(sig);
            rec.version = Some(version_s.clone());
            rec.panels = Some(prior_panels + 1);
            let mut seed_counts: OrdMap<String, i64> = OrdMap::new();
            for &(rk, cnt) in &panel.counts {
                seed_counts.insert(rk.to_string(), i64::from(cnt));
            }
            rec.seeds = Some(RatingSeedsRecord {
                season: rolled_season,
                counts: seed_counts,
            });
            self.active_ratings
                .insert(pid, snap_01(new_base + new_offset));
            self.prev_dirty.insert(pid_s, ());
        }

        // Apply canonical pair-fight Elo updates into both fighters' offsets (`v1:rating_service.gd:1990-2003`).
        for ((lo_s, hi_s), &score_a) in res.pair_ids.iter().zip(res.pair_scores.iter()) {
            if lo_s == hi_s || !(0.0..=1.0).contains(&score_a) {
                continue;
            }
            let (Ok(lo_pid), Ok(hi_pid)) = (lo_s.parse::<PersonId>(), hi_s.parse::<PersonId>())
            else {
                continue;
            };
            if db.people.get(lo_pid).is_none_or(|p| !p.alive)
                || db.people.get(hi_pid).is_none_or(|p| !p.alive)
            {
                continue;
            }
            let (Some(ra_rec), Some(rb_rec)) = (db.ratings.get(lo_s), db.ratings.get(hi_s)) else {
                continue;
            };
            if ra_rec.state.as_deref() == Some("gone") || rb_rec.state.as_deref() == Some("gone") {
                continue;
            }
            let base_a = ra_rec.base.unwrap_or(1000.0);
            let off_a = ra_rec.offset.unwrap_or(0.0);
            let n_a = ra_rec.n.unwrap_or(0);
            let base_b = rb_rec.base.unwrap_or(1000.0);
            let off_b = rb_rec.offset.unwrap_or(0.0);
            let n_b = rb_rec.n.unwrap_or(0);
            let ea = expected_score(base_a + off_a, base_b + off_b);
            let ka = self.k_factor_for(n_a);
            let kb = self.k_factor_for(n_b);
            let cap = self.offset_cap;
            let new_off_a = snap_01((off_a + ka * (score_a - ea)).clamp(-cap, cap));
            let new_off_b = snap_01((off_b + kb * ((1.0 - score_a) - (1.0 - ea))).clamp(-cap, cap));
            if let Some(rec) = db.ratings.get_mut(lo_s) {
                rec.offset = Some(new_off_a);
                rec.n = Some(n_a + 1);
            }
            if let Some(rec) = db.ratings.get_mut(hi_s) {
                rec.offset = Some(new_off_b);
                rec.n = Some(n_b + 1);
            }
            self.active_ratings
                .insert(lo_pid, snap_01(base_a + new_off_a));
            self.active_ratings
                .insert(hi_pid, snap_01(base_b + new_off_b));
            self.prev_dirty.insert(lo_s.clone(), ());
            self.prev_dirty.insert(hi_s.clone(), ());
        }
        if !db.ratings.contains_key("~season") {
            db.ratings.insert(
                "~season".to_owned(),
                RatingRecord {
                    id: "~season".to_owned(),
                    ..RatingRecord::default()
                },
            );
        }
        if let Some(season_rec) = db.ratings.get_mut("~season") {
            season_rec.n = Some(rolled_season);
            season_rec.sig = Some(res.digest_hex);
        }
        if has_rating_work {
            self.prev_table_count = db.ratings.len();
        }
        Some(rolled_season)
    }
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
        // Seed prior realm + offset for p10 so prev_realm stays 2 and offset decays via offset_keep.
        db.ratings.insert(
            "p10".to_owned(),
            RatingRecord {
                id: "p10".to_owned(),
                base: Some(1200.0),
                offset: Some(40.0),
                n: Some(10),
                state: Some("rated".to_owned()),
                realm: Some(2),
                ..RatingRecord::default()
            },
        );
        let mut svc = RatingBgService::new(true, RatingBudgetConfig::default());
        svc.pending_season = Some(4801);
        // Lexicographic order from `run_season_batch`: ["p10", "p2"].
        svc.pending_result = Some(SeasonBatchResult {
            season: 4801,
            pair_scores: vec![1.0],
            pair_ids: vec![("p10".to_owned(), "p2".to_owned())],
            pair_score_fold: 1.0,
            panel_ids: vec!["p10".to_owned(), "p2".to_owned()],
            panel_coarse: vec![false, false],
            panel_realms: vec![3, 1],
            panel_sigs: vec!["sig_p10_t0".to_owned(), "sig_p2_t0".to_owned()],
            panel_panels_before: vec![0, 0],
            panel_max_fights: vec![12, 10],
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
        assert_eq!(db.ratings.get("p10").and_then(|r| r.panels), Some(1));
        assert_eq!(
            db.ratings.get("p10").and_then(|r| r.sig.as_deref()),
            Some("sig_p10_t0")
        );
        assert_eq!(
            db.ratings.get("p10").and_then(|r| r.version.as_deref()),
            Some(RATING_DATA_VERSION)
        );
        assert!(db.ratings.get("p10").and_then(|r| r.offset).unwrap_or(0.0) > 20.0);
        assert!(db.ratings.get("p2").and_then(|r| r.offset).unwrap_or(0.0) < 0.0);
        assert_eq!(
            svc.rating_of(p10),
            snap_01(
                db.ratings.get("p10").and_then(|r| r.base).unwrap_or(0.0)
                    + db.ratings.get("p10").and_then(|r| r.offset).unwrap_or(0.0)
            )
        );
        assert_eq!(db.ratings.get("p2").and_then(|r| r.base), Some(910.0));
    }
}
