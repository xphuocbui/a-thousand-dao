//! Synchronous bytes-in/bytes-out [`SimHost`] shared by WASM, N-API, and CLI.

use std::collections::BTreeMap;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};

use sim_api::{
    Command, FightPlaybackView, FrontendBlock, MapSnapshotView, Reply, SaveSlotDto, SettingsView,
    TooltipView, WireError, WireRequest,
};
use sim_core::{GodotPcg32, OrdMap, PersonId};
use sim_data::GameData;
use sim_state::{SessionState, WorldDb};
use sim_story::events::{EventEngine, EventEngineConfig, stories::TemplateLibrary};

use crate::host_graph_cache::{BeastsByOwnerCache, HostGraphCache};
use crate::host_views::{build_map_snapshot, build_tooltip_detail};
use crate::save::SavePayload;
use crate::ticker::{
    SeasonAdvance, SeasonOutcome, StepObserver, WorldTickerRuntime, execute_season,
};

#[path = "host_hash.rs"]
mod host_hash;
#[path = "host_io.rs"]
mod host_io;
#[cfg(test)]
#[path = "host_tests.rs"]
mod host_tests;

/// Protocol version echoed in [`Reply::Pong`].
pub const WIRE_PROTOCOL_VERSION: &str = "v2-wave1";

/// Maximum province rows returned in a single paginated [`ViewReq::ProvinceList`] call.
pub const MAX_PROVINCE_LIST_LIMIT: u32 = 1_000;

/// Synchronous simulation host with zero threads and zero filesystem access.
#[derive(Debug)]
pub struct SimHost {
    pub(crate) host_uid: u64,
    pub(crate) seed: u64,
    pub(crate) year: i32,
    pub(crate) season: u32,
    pub(crate) rng: GodotPcg32,
    pub(crate) frontend: FrontendBlock,
    pub(crate) settings: SettingsView,
    pub(crate) session: SessionState,
    pub(crate) db: WorldDb,
    pub(crate) game_data: Option<Arc<GameData>>,
    pub(crate) graph_cache: Arc<HostGraphCache>,
    pub(crate) beasts_cache: BeastsByOwnerCache,
    pub(crate) last_fight: Option<FightPlaybackView>,
    pub(crate) practice_fights: OrdMap<String, FightPlaybackView>,
    pub(crate) next_fight_seq: u32,
    pub(crate) observer_mode: bool,
    pub(crate) perk_offer_resumed_from_load: bool,
    pub(crate) storyteller_preset: String,
    pub(crate) storyteller_overrides: BTreeMap<String, String>,
    pub(crate) watched_targets: OrdMap<String, String>,
    pub(crate) pinned_replays: Vec<String>,
    pub(crate) active_diagram_preset: String,
    pub(crate) memory_slots: BTreeMap<String, SaveSlotDto>,
    pub(crate) divine_checkpoints: Vec<crate::god_mode::DivineCheckpoint>,
    pub(crate) ticker_rt: WorldTickerRuntime,
    pub(crate) cached_sim_hash: AtomicU64,
    pub(crate) sim_hash_dirty: AtomicBool,
    pub(crate) sim_hash_recomputes: AtomicU64,
}

impl Clone for SimHost {
    fn clone(&self) -> Self {
        let mut session = self.session.clone();
        crate::god_mode::strip_checkpoint_token(&mut session);
        Self {
            host_uid: crate::god_mode::alloc_host_uid(),
            seed: self.seed,
            year: self.year,
            season: self.season,
            rng: self.rng,
            frontend: self.frontend.clone(),
            settings: self.settings.clone(),
            session,
            db: self.db.clone(),
            game_data: self.game_data.clone(),
            graph_cache: Arc::clone(&self.graph_cache),
            beasts_cache: BeastsByOwnerCache::default(),
            last_fight: self.last_fight.clone(),
            practice_fights: self.practice_fights.clone(),
            next_fight_seq: self.next_fight_seq,
            observer_mode: self.observer_mode,
            perk_offer_resumed_from_load: self.perk_offer_resumed_from_load,
            storyteller_preset: self.storyteller_preset.clone(),
            storyteller_overrides: self.storyteller_overrides.clone(),
            watched_targets: self.watched_targets.clone(),
            pinned_replays: self.pinned_replays.clone(),
            active_diagram_preset: self.active_diagram_preset.clone(),
            memory_slots: BTreeMap::new(),
            divine_checkpoints: Vec::new(),
            ticker_rt: self.ticker_rt.clone(),
            cached_sim_hash: AtomicU64::new(self.cached_sim_hash.load(Ordering::Relaxed)),
            sim_hash_dirty: AtomicBool::new(self.sim_hash_dirty.load(Ordering::Relaxed)),
            sim_hash_recomputes: AtomicU64::new(0),
        }
    }
}

impl Default for SimHost {
    fn default() -> Self {
        Self::new(20_261_223)
    }
}

impl Drop for SimHost {
    fn drop(&mut self) {
        crate::views::combat_benchmark::clear_benchmark_cache_for_host(self.host_uid);
    }
}

impl SimHost {
    /// Creates a new deterministic host initialized from `seed`.
    #[must_use]
    pub fn new(seed: u64) -> Self {
        let rng = GodotPcg32::from_seed(seed);
        let session = SessionState {
            seed: seed.to_string(),
            season: 1,
            rng_state: rng.state().to_string(),
            ..SessionState::default()
        };

        Self {
            host_uid: crate::god_mode::alloc_host_uid(),
            seed,
            year: 0,
            season: 1,
            rng,
            frontend: FrontendBlock::default(),
            settings: SettingsView::default(),
            session,
            db: WorldDb::new(),
            game_data: None,
            graph_cache: Arc::new(HostGraphCache::empty()),
            beasts_cache: BeastsByOwnerCache::default(),
            last_fight: None,
            practice_fights: OrdMap::new(),
            next_fight_seq: 1,
            observer_mode: false,
            perk_offer_resumed_from_load: false,
            storyteller_preset: "standard".to_owned(),
            storyteller_overrides: BTreeMap::new(),
            watched_targets: OrdMap::new(),
            pinned_replays: Vec::new(),
            active_diagram_preset: "default".to_owned(),
            memory_slots: BTreeMap::new(),
            divine_checkpoints: Vec::new(),
            ticker_rt: WorldTickerRuntime::default(),
            cached_sim_hash: AtomicU64::new(0),
            sim_hash_dirty: AtomicBool::new(true),
            sim_hash_recomputes: AtomicU64::new(0),
        }
    }

    /// Installs non-empty EN / `zh_CN` dialogue overlays into the shared story data cache.
    pub fn attach_dialogue_overlays(&mut self, overlays: sim_rules::text::DialogueOverlays) {
        host_io::attach_non_empty_dialogue_overlays(overlays);
    }

    pub fn load_game_data_from_source(
        &mut self,
        source: &dyn sim_data::AssetSource,
    ) -> Result<usize, String> {
        let data = GameData::load(source).map_err(|e| e.to_string())?;
        host_io::load_and_merge_dialogue_overlays(source)?;
        let count = data.active_file_count();
        self.attach_game_data(Arc::new(data));
        Ok(count)
    }

    #[cfg(not(target_arch = "wasm32"))]
    pub fn load_game_data_dir(&mut self, dir: &std::path::Path) -> Result<usize, String> {
        self.load_game_data_from_source(&sim_data::FsAssetSource::new(dir.to_path_buf(), None))
    }

    /// Clears per-world transient checkpoints, ephemeral buffers, and seasonal runtime state
    /// without wiping per-host save-slot metadata (`RC16-5A-25`: slots clear only in `Drop`).
    pub(crate) fn reset_transient_host_state(&mut self) {
        self.divine_checkpoints.clear();
        crate::views::combat_benchmark::clear_benchmark_cache_for_host(self.host_uid);
        self.last_fight = None;
        self.perk_offer_resumed_from_load = false;
        self.practice_fights.clear();
        self.next_fight_seq = 1;
        self.watched_targets.clear();
        self.pinned_replays.clear();
        self.active_diagram_preset = "default".to_owned();
        self.storyteller_preset = "standard".to_owned();
        self.storyteller_overrides.clear();
        self.frontend = FrontendBlock::default();
        // IC-W15-M3-INT-04 / RC16-5A-25: never leak prior world's rating batches or mirrors.
        self.session.rating_pending = Default::default();
        self.session.rating_current = Default::default();
        self.session.rating_mirror_pending = serde_json::Value::Null;
        self.session.rating_mirror_current = serde_json::Value::Null;
        self.beasts_cache.invalidate();
        let ee = self
            .ticker_rt
            .event_engine
            .take()
            .map(|e| EventEngine::new(e.templates, EventEngineConfig::default()));
        self.ticker_rt = WorldTickerRuntime::default();
        self.ticker_rt.event_engine = ee;
        self.ticker_rt
            .share_host_cache(Arc::clone(&self.graph_cache));
    }

    /// Copies hashed host-level play state into `SessionState` before a save
    /// (`IC-W15-M3-03`, `RC15-5A-54`, `RC16-5A-35`).
    pub(crate) fn sync_persisted_host_fields(&mut self) {
        self.session.year = i64::from(self.year);
        self.session.season = i64::from(self.season);
        self.session
            .active_diagram_preset
            .clone_from(&self.active_diagram_preset);
        self.session.next_fight_seq = self.next_fight_seq.max(1);
    }

    /// Restores `active_diagram_preset` / `next_fight_seq` from the installed `SessionState`
    /// (defaults `"default"` and `1`; unknown presets fall back to `"default"`).
    pub(crate) fn restore_persisted_host_fields(&mut self) {
        let preset = self.session.active_diagram_preset.trim();
        self.active_diagram_preset = if matches!(preset, "default" | "foreseen" | "ambush") {
            preset.to_owned()
        } else {
            "default".to_owned()
        };
        self.next_fight_seq = self.session.next_fight_seq.max(1);
    }

    pub(crate) fn sync_storyteller_and_observer_from_loaded(&mut self) {
        use serde_json::Value;
        self.observer_mode = self.session.playthrough_mode == "observer"
            || self.session.playthrough_status == "observer"
            || self.session.playthrough_status == "ended"
            || (self.session.player_id.is_empty()
                && self.session.playthrough_status != "succession");
        let ledgers = self.db.world.w_world_ledgers.as_ref();
        let rules = self.db.world.w_storyteller_rules.as_ref();
        let raw_preset = ledgers
            .and_then(|l| l.get("storyteller_preset"))
            .or_else(|| rules.and_then(|r| r.get("preset")))
            .and_then(Value::as_str)
            .unwrap_or("standard");
        let norm = crate::ticker::helpers_cycles::normalize_storyteller_preset(raw_preset);
        self.storyteller_preset = norm.unwrap_or("standard").to_owned();
        let ov = ledgers.and_then(|l| l.get("storyteller_overrides"));
        self.storyteller_overrides = ov
            .and_then(Value::as_object)
            .map(|m| {
                m.iter()
                    .filter_map(|(k, v)| v.as_str().map(|s| (k.clone(), s.to_owned())))
                    .collect()
            })
            .unwrap_or_default();
        // RC5A-P1-21: Hydrate watched targets & pinned replays from `db.world.w_observer_state`
        // and legacy `PersonRecord.observer_watched` so TTD2/Godot loads preserve them cleanly.
        self.watched_targets.clear();
        self.pinned_replays.clear();
        if let Some(obs) = self.db.world.w_observer_state.as_ref() {
            if let Some(wt) = obs.get("watched_targets").and_then(Value::as_object) {
                for (k, v) in wt {
                    if let Some(kind) = v.as_str() {
                        let norm_kind = if kind == "npc" { "person" } else { kind };
                        if matches!(norm_kind, "person" | "sect" | "place" | "auction" | "arc") {
                            self.watched_targets.insert(k.clone(), norm_kind.to_owned());
                        }
                    }
                }
            }
            if let Some(pr) = obs.get("pinned_replays").and_then(Value::as_array) {
                for v in pr {
                    if let Some(rid) = v.as_str().map(str::trim).filter(|s| !s.is_empty())
                        && !self.pinned_replays.iter().any(|x| x == rid)
                    {
                        self.pinned_replays.push(rid.to_owned());
                    }
                }
            }
        }
        for (_, p) in self.db.people.iter() {
            if p.observer_watched == Some(true) && !self.watched_targets.contains_key(&p.id) {
                self.watched_targets
                    .insert(p.id.clone(), "person".to_owned());
            }
        }
    }

    /// Attaches loaded static [`GameData`] definitions and atomically replaces the unified
    /// [`HostGraphCache`] shared with [`WorldTickerRuntime`] (`T-125`, `RC-054`).
    pub fn attach_game_data(&mut self, mut data: Arc<GameData>) {
        crate::views::combat_benchmark::clear_benchmark_cache_for_host(self.host_uid);
        let lib = TemplateLibrary::from_game_data(&data);
        self.ticker_rt.event_engine = Some(EventEngine::new(lib, EventEngineConfig::default()));
        // When sole owner, drop the 8 event/story tables already cloned into `TemplateLibrary`
        // BEFORE cloning `data` into `HostGraphCache` (saves ~45-55 MiB in single-host builds).
        if let Some(gd_mut) = Arc::get_mut(&mut data) {
            gd_mut.release_template_library_duplicates();
        }
        let cache = Arc::new(HostGraphCache::from_game_data(Arc::clone(&data)));
        self.graph_cache = Arc::clone(&cache);
        self.ticker_rt.reset_for_game_data(cache);
        self.game_data = Some(data);
    }

    /// Installs a bootstrapped or restored [`WorldDb`] directly (used by step replay & tests).
    pub fn install_world_state(
        &mut self,
        year: i32,
        season: u32,
        seed: u64,
        rng_state: u64,
        db: WorldDb,
        observer_mode: bool,
    ) {
        self.reset_transient_host_state();
        self.restore_persisted_host_fields();
        let default_inc = GodotPcg32::from_seed(0).inc();
        self.year = year;
        self.season = season;
        self.seed = seed;
        self.rng = GodotPcg32::from_raw(rng_state, default_inc);
        self.session.year = i64::from(year);
        self.session.season = i64::from(season);
        self.session.seed = seed.to_string();
        self.session.rng_state = rng_state.to_string();
        self.session.player_id = db
            .ledger
            .player_id()
            .map(|pid| pid.to_string())
            .unwrap_or_default();
        crate::god_mode::strip_checkpoint_token(&mut self.session);
        self.observer_mode = observer_mode;
        self.db = db;
        if observer_mode {
            crate::ticker::helpers_state::sync_observer_session_mode(
                &mut self.db,
                &self.session,
                true,
            );
        }
        self.beasts_cache.invalidate();
        self.ticker_rt
            .share_host_cache(Arc::clone(&self.graph_cache));
        self.ticker_rt
            .hydrate_after_load(&self.db, &self.session, self.game_data.as_deref());
        self.recompute_sim_hash();
    }

    /// Returns the world seed.
    #[must_use]
    pub const fn seed(&self) -> u64 {
        self.seed
    }

    /// Returns the current calendar year.
    #[must_use]
    pub const fn year(&self) -> i32 {
        self.year
    }

    /// Returns the current season index (`0..=3`).
    #[must_use]
    pub const fn season(&self) -> u32 {
        self.season
    }

    /// Returns the current PCG32 state register.
    #[must_use]
    pub const fn rng_state(&self) -> u64 {
        self.rng.state()
    }

    /// Read-only access to the live authoritative [`WorldDb`].
    #[must_use]
    pub fn db(&self) -> &WorldDb {
        &self.db
    }

    /// Mutable access to the live authoritative [`WorldDb`] (for tests/CLI benchmarks).
    /// Invalidates the cached `beasts_by_owner` index and marks `sim_hash` dirty so subsequent
    /// reads never observe stale beasts or hashes.
    pub fn db_mut(&mut self) -> &mut WorldDb {
        self.beasts_cache.invalidate();
        self.mark_sim_hash_dirty();
        &mut self.db
    }

    /// Read-only access to the unified [`HostGraphCache`] shared with [`WorldTickerRuntime`].
    #[must_use]
    pub fn graph_cache(&self) -> &HostGraphCache {
        &self.graph_cache
    }

    /// Returns all living owned Spirit Beast IDs for `owner_id` in `O(1)` via the lazy host index.
    #[must_use]
    pub fn beasts_by_owner(&self, owner_id: &str) -> &[PersonId] {
        self.beasts_cache.get_or_build(&self.db).get(owner_id)
    }

    /// Read-only access to the live [`SessionState`] envelope.
    #[must_use]
    pub fn session(&self) -> &SessionState {
        &self.session
    }

    /// Mutable access to the live [`SessionState`] envelope (for tests/CLI benchmarks).
    /// Marks `sim_hash` dirty so any gameplay mutation is reflected on the next `sim_hash()` read.
    pub fn session_mut(&mut self) -> &mut SessionState {
        self.mark_sim_hash_dirty();
        &mut self.session
    }

    /// Read-only access to the current [`SettingsView`].
    #[must_use]
    pub const fn settings(&self) -> &SettingsView {
        &self.settings
    }

    /// Read-only access to the live ADR-0007 [`FrontendBlock`].
    #[must_use]
    pub const fn frontend(&self) -> &FrontendBlock {
        &self.frontend
    }

    /// Builds a live 705-province [`MapSnapshotView`] for `lens`.
    #[must_use]
    pub fn map_snapshot(&self, lens: &str) -> MapSnapshotView {
        build_map_snapshot(
            self.year,
            self.season,
            lens,
            &self.frontend,
            &self.session,
            &self.db,
            self.game_data.as_deref(),
        )
    }

    /// Builds a structured [`TooltipView`] for `key`.
    #[must_use]
    pub fn tooltip_detail(&self, key: &str) -> TooltipView {
        build_tooltip_detail(key, &self.settings, &self.db, self.game_data.as_deref())
    }

    /// Processes one UTF-8 JSON [`WireRequest`] and returns UTF-8 JSON [`Reply`].
    pub fn post(&mut self, bytes: &[u8]) -> Vec<u8> {
        let reply = self.dispatch_wire_bytes(bytes);
        serialize_reply(&reply)
    }

    /// Processes one UTF-8 JSON [`WireRequest`] and returns `(json_bytes, is_error)` for raw-bytes
    /// Worker/WASM fast paths without requiring JS `JSON.parse` just to inspect error status (`T-147`).
    pub fn post_with_status(&mut self, bytes: &[u8]) -> (Vec<u8>, bool) {
        let reply = self.dispatch_wire_bytes(bytes);
        let is_err = matches!(reply, Reply::Error { .. } | Reply::SimFault { .. });
        (serialize_reply(&reply), is_err)
    }

    /// Processes a read-only `View` [`WireRequest`] (or bare [`sim_api::ViewReq`]) over `&self`
    /// and returns `(json_bytes, is_error)` (`T-147` raw-bytes fast path).
    #[must_use]
    pub fn view_bytes_with_status(&self, bytes: &[u8]) -> (Vec<u8>, bool) {
        let reply = match serde_json::from_slice::<WireRequest>(bytes) {
            Ok(WireRequest::View { view, locale }) => {
                if !matches!(view, sim_api::ViewReq::Settings)
                    && locale.as_deref().is_some_and(|l| {
                        let t = l.trim();
                        matches!(t, "en" | "vi" | "zh_CN" | "en_PSEUDO")
                            && t != self.settings.locale
                    })
                {
                    Reply::Error {
                        error: WireError {
                            code: "locale_override_requires_post".to_owned(),
                            message: "Locale override on view_bytes requires post().".to_owned(),
                        },
                    }
                } else {
                    self.dispatch_view(view)
                }
            }
            Ok(WireRequest::Command { .. }) => Reply::Error {
                error: WireError {
                    code: "command_requires_post".to_owned(),
                    message: "Mutating commands must be dispatched via post().".to_owned(),
                },
            },
            Err(_) => match serde_json::from_slice::<sim_api::ViewReq>(bytes) {
                Ok(view) => self.dispatch_view(view),
                Err(err) => Reply::Error {
                    error: WireError {
                        code: "bad_request".to_owned(),
                        message: err.to_string(),
                    },
                },
            },
        };
        let is_err = matches!(reply, Reply::Error { .. } | Reply::SimFault { .. });
        (serialize_reply(&reply), is_err)
    }

    /// Processes a read-only `View` [`WireRequest`] (or bare [`sim_api::ViewReq`]) over `&self`
    /// and returns raw UTF-8 JSON [`Reply`] bytes (`T-147` raw-bytes fast path).
    #[must_use]
    pub fn view_bytes(&self, bytes: &[u8]) -> Vec<u8> {
        self.view_bytes_with_status(bytes).0
    }

    fn dispatch_wire_bytes(&mut self, bytes: &[u8]) -> Reply {
        match serde_json::from_slice::<WireRequest>(bytes) {
            Ok(WireRequest::Command { command, locale }) => {
                if matches!(command, Command::UpdateSettings { .. }) {
                    self.handle_command(command)
                } else {
                    self.with_request_locale(locale.as_deref(), |h| h.handle_command(command))
                }
            }
            Ok(WireRequest::View { view, locale }) => {
                if matches!(view, sim_api::ViewReq::Settings) {
                    self.dispatch_view(view)
                } else {
                    self.with_request_locale(locale.as_deref(), |h| h.dispatch_view(view))
                }
            }
            Err(err) => Reply::Error {
                error: WireError {
                    code: "bad_request".to_owned(),
                    message: err.to_string(),
                },
            },
        }
    }

    fn with_request_locale<R>(
        &mut self,
        locale: Option<&str>,
        f: impl FnOnce(&mut Self) -> R,
    ) -> R {
        let override_loc = locale
            .map(str::trim)
            .filter(|s| matches!(*s, "en" | "vi" | "zh_CN" | "en_PSEUDO"));
        let Some(loc) = override_loc else {
            return f(self);
        };
        let prev = std::mem::replace(&mut self.settings.locale, loc.to_owned());
        let out = f(self);
        self.settings.locale = prev;
        out
    }

    /// Advances the simulation by one full 32-hook season and returns `Reply::HudSummary`
    /// (required by `wasm_worker.ts` and desktop `sim-process.js`).
    pub fn step(&mut self) -> Vec<u8> {
        // RC16-5A-02: only a detached observer (`player_id.is_empty()`) may advance world-only
        // seasons; non-detached observer peek (`!player_id.is_empty() && observer_mode`) refuses.
        let detached_observer = self.session.player_id.trim().is_empty();
        if !detached_observer && self.observer_mode {
            return serialize_reply(&Reply::Error {
                error: WireError {
                    code: "observer_peek_only".to_owned(),
                    message: "Exit observer view or detach to advance seasons.".to_owned(),
                },
            });
        }
        if !detached_observer
            && let Some(blocked) = self
                .check_embodied_mortal_ready()
                .or_else(|| self.pending_blocker_reply())
        {
            return serialize_reply(&blocked);
        }
        let out = self.step_with_observer(detached_observer, "cultivate", None);
        let reply = Reply::HudSummary {
            season: out.season,
            seed: sim_api::U64Str::from_u64(self.seed),
            rng_state: sim_api::U64Str::from_u64(out.rng_state),
            state_hash: sim_api::U64Str::from_u64(self.sim_hash()),
            audio_cues: out.audio_cues,
        };
        serialize_reply(&reply)
    }

    /// Executes one complete 32-hook season pipeline with an optional [`StepObserver`].
    pub fn step_with_observer(
        &mut self,
        observer_only: bool,
        mode: &str,
        observer: Option<&mut dyn StepObserver>,
    ) -> SeasonOutcome {
        let gd_arc = self.game_data.clone();
        let out = execute_season(SeasonAdvance {
            year: &mut self.year,
            season: &mut self.season,
            seed: self.seed,
            rng: &mut self.rng,
            session: &mut self.session,
            db: &mut self.db,
            game_data: gd_arc.as_deref(),
            runtime: &mut self.ticker_rt,
            mode,
            observer_only,
            observer,
        });
        if observer_only
            && let Some(serde_json::Value::Object(wt)) = self
                .db
                .world
                .w_observer_state
                .as_ref()
                .and_then(|o| o.get("watched_targets"))
        {
            let mut synced = OrdMap::new();
            for (k, v) in wt {
                if !k.is_empty()
                    && let Some(kind) = v.as_str()
                    && !kind.is_empty()
                {
                    synced.insert(k.clone(), kind.to_owned());
                }
            }
            self.watched_targets = synced;
        }
        self.recompute_sim_hash();
        out
    }

    /// Deterministic 64-bit simulation state hash (strictly excludes `FrontendBlock`, ADR-0007).
    ///
    /// Lazily recomputes only when marked dirty by a simulation mutation (`T-147`), preserving
    /// 100% bit-exact parity with eager hashing.
    #[must_use]
    pub fn sim_hash(&self) -> u64 {
        if self.sim_hash_dirty.load(Ordering::Relaxed) {
            let h = self.compute_sim_hash_now();
            self.cached_sim_hash.store(h, Ordering::Relaxed);
            self.sim_hash_dirty.store(false, Ordering::Relaxed);
            self.sim_hash_recomputes.fetch_add(1, Ordering::Relaxed);
            h
        } else {
            self.cached_sim_hash.load(Ordering::Relaxed)
        }
    }

    /// Snapshots the cached `sim_hash` ONLY when already clean (`None` if dirty), allowing
    /// rollback guards to preserve cache state without forcing an eager full-table hash (`RC-W4R6-02`).
    #[must_use]
    pub(crate) fn snapshot_clean_sim_hash(&self) -> Option<u64> {
        (!self.sim_hash_dirty.load(Ordering::Relaxed))
            .then(|| self.cached_sim_hash.load(Ordering::Relaxed))
    }

    /// Restores a previously snapshotted `sim_hash` and clears the dirty flag (used by
    /// non-sim checkpoint bookkeeping that must leave `sim_hash()` bit-identical).
    pub(crate) fn restore_sim_hash(&self, h: u64) {
        self.cached_sim_hash.store(h, Ordering::Relaxed);
        self.sim_hash_dirty.store(false, Ordering::Relaxed);
    }

    /// Alias of [`Self::sim_hash`] used by existing wire handshake payloads.
    #[must_use]
    pub fn state_hash(&self) -> u64 {
        self.sim_hash()
    }

    /// Returns `true` when the cached `sim_hash` has been invalidated and awaits lazy recompute.
    #[must_use]
    pub fn sim_hash_dirty(&self) -> bool {
        self.sim_hash_dirty.load(Ordering::Relaxed)
    }

    /// Total number of full `sim_hash` table scans executed on this host instance (`T-147`).
    #[must_use]
    pub fn sim_hash_recompute_count(&self) -> u64 {
        self.sim_hash_recomputes.load(Ordering::Relaxed)
    }

    /// Computes a fresh uncached `sim_hash` directly for deterministic parity verification.
    #[must_use]
    pub fn compute_sim_hash_uncached(&self) -> u64 {
        self.compute_sim_hash_now()
    }

    /// Builds a legacy [`SavePayload`] skeleton snapshot from current header fields.
    #[must_use]
    pub fn save_payload(&self) -> SavePayload {
        SavePayload {
            season: self.season,
            seed: self.seed.to_string(),
            rng_state: self.rng.state().to_string(),
            def_strings: Vec::new(),
            frontend: self.frontend.clone(),
        }
    }
}

fn serialize_reply(reply: &Reply) -> Vec<u8> {
    serde_json::to_vec(reply).unwrap_or_else(|_| {
        br#"{"kind":"sim_fault","reason":"reply serialization failed"}"#.to_vec()
    })
}
