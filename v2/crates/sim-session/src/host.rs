//! Synchronous bytes-in/bytes-out [`SimHost`] shared by WASM, N-API, and CLI.

use std::collections::BTreeMap;
use std::sync::Arc;

use sim_api::{
    Command, FightPlaybackView, FrontendBlock, MapSnapshotView, Reply, SettingsView, TooltipView,
    WireError, WireRequest,
};
use sim_core::{GodotPcg32, OrdMap};
use sim_data::GameData;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::DaoWayCatalog;
use sim_state::{SessionState, WorldDb};
use sim_story::events::{EventEngine, EventEngineConfig, stories::TemplateLibrary};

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
    pub(crate) cached_dao_graph: Option<Arc<DaoDoGraph>>,
    pub(crate) cached_mastery_index: Option<Arc<MasteryIndex>>,
    pub(crate) cached_way_catalog: Option<Arc<DaoWayCatalog>>,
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
    pub(crate) ticker_rt: WorldTickerRuntime,
    pub(crate) cached_sim_hash: u64,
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
            cached_dao_graph: self.cached_dao_graph.clone(),
            cached_mastery_index: self.cached_mastery_index.clone(),
            cached_way_catalog: self.cached_way_catalog.clone(),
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
            ticker_rt: self.ticker_rt.clone(),
            cached_sim_hash: self.cached_sim_hash,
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
        crate::god_mode::clear_checkpoints_for_host(self.host_uid);
        crate::views::combat_benchmark::clear_benchmark_cache_for_host(self.host_uid);
        crate::lifecycle::clear_slots_for_host(self.host_uid);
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

        let mut host = Self {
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
            cached_dao_graph: None,
            cached_mastery_index: None,
            cached_way_catalog: None,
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
            ticker_rt: WorldTickerRuntime::default(),
            cached_sim_hash: 0,
        };
        host.recompute_sim_hash();
        host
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
        crate::god_mode::clear_checkpoints_for_host(self.host_uid);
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
        let ee = self
            .ticker_rt
            .event_engine
            .take()
            .map(|e| EventEngine::new(e.templates, EventEngineConfig::default()));
        self.ticker_rt = WorldTickerRuntime::default();
        self.ticker_rt.event_engine = ee;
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

    /// Attaches loaded static [`GameData`] definitions and precomputes Dao/Mastery/Way/Event engines.
    pub fn attach_game_data(&mut self, mut data: Arc<GameData>) {
        crate::views::combat_benchmark::clear_benchmark_cache_for_host(self.host_uid);
        if !data.dao_do_map.nodes.is_empty() {
            if let Ok(graph) = DaoDoGraph::from_map(&data.dao_do_map) {
                let mi = MasteryIndex::build(&graph, &data.dao_do_masteries);
                self.cached_mastery_index = Some(Arc::new(mi));
                self.cached_dao_graph = Some(Arc::new(graph));
            }
        } else {
            self.cached_dao_graph = None;
            self.cached_mastery_index = None;
        }
        // Build `cached_way_catalog` lazily on demand instead of eagerly duplicating
        // all 301 Ways (44,599 nodes / 60,251 edges) at startup.
        self.cached_way_catalog = None;
        self.ticker_rt.share_host_graphs(
            self.cached_dao_graph.clone(),
            self.cached_mastery_index.clone(),
            self.cached_way_catalog.clone(),
        );
        let lib = TemplateLibrary::from_game_data(&data);
        self.ticker_rt.event_engine = Some(EventEngine::new(lib, EventEngineConfig::default()));
        // When sole owner, drop the 8 event/story tables already cloned into `TemplateLibrary`
        // (saves ~45-55 MiB in desktop/WASM single-host builds; `active_files` stays intact).
        if let Some(gd_mut) = Arc::get_mut(&mut data) {
            gd_mut.release_template_library_duplicates();
        }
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
        self.ticker_rt.share_host_graphs(
            self.cached_dao_graph.clone(),
            self.cached_mastery_index.clone(),
            self.cached_way_catalog.clone(),
        );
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
    pub fn db_mut(&mut self) -> &mut WorldDb {
        &mut self.db
    }

    /// Read-only access to the live [`SessionState`] envelope.
    #[must_use]
    pub fn session(&self) -> &SessionState {
        &self.session
    }

    /// Mutable access to the live [`SessionState`] envelope (for tests/CLI benchmarks).
    pub fn session_mut(&mut self) -> &mut SessionState {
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
        let reply = match serde_json::from_slice::<WireRequest>(bytes) {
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
        };
        serialize_reply(&reply)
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
        self.recompute_sim_hash();
        out
    }

    /// Deterministic 64-bit simulation state hash (strictly excludes `FrontendBlock`, ADR-0007).
    #[must_use]
    pub const fn sim_hash(&self) -> u64 {
        self.cached_sim_hash
    }

    /// Alias of [`Self::sim_hash`] used by existing wire handshake payloads.
    #[must_use]
    pub const fn state_hash(&self) -> u64 {
        self.sim_hash()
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
