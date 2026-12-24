//! Synchronous bytes-in/bytes-out [`SimHost`] shared by WASM, N-API, and CLI.

use std::collections::BTreeMap;
use std::sync::Arc;

use sim_api::{
    Command, DaoDoTopologyView, FightPlaybackView, FrontendBlock, MapSnapshotView, Reply,
    SettingsView, TooltipView, TurnVerb, U64Str, WireError, WireRequest,
};
use sim_core::rng::fnv1a_64_continue;
use sim_core::{GodotPcg32, IdKey, OrdMap, PersonId, SectId};
use sim_data::{GameData, MemoryAssetSource};
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::DaoWayCatalog;
use sim_state::{Holder, SessionState, WorldDb, import_godot_json_save};
use sim_story::events::{EventEngine, EventEngineConfig, stories::TemplateLibrary};

use crate::actions::{ActionCtx, handle_wave3_command};
use crate::host_frontend::{frontend_block_to_state, frontend_state_to_block};
use crate::host_views::{build_map_snapshot, build_tooltip_detail};
use crate::save::{SaveMeta, SavePayload, decode_base64, encode_base64};
use crate::save_world::{WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use crate::ticker::{
    SeasonAdvance, SeasonOutcome, StepObserver, WorldTickerRuntime, execute_season,
};
use crate::views::{dao as v_dao, fight as v_fight};

/// Protocol version echoed in [`Reply::Pong`].
pub const WIRE_PROTOCOL_VERSION: &str = "v2-wave1";

/// Maximum province rows returned in a single paginated [`ViewReq::ProvinceList`] call.
pub const MAX_PROVINCE_LIST_LIMIT: u32 = 1_000;

/// Synchronous simulation host with zero threads and zero filesystem access.
#[derive(Debug, Clone)]
pub struct SimHost {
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
    pub(crate) cached_dao_topology: Option<Arc<DaoDoTopologyView>>,
    pub(crate) last_fight: Option<FightPlaybackView>,
    pub(crate) practice_fights: OrdMap<String, FightPlaybackView>,
    pub(crate) next_fight_seq: u32,
    pub(crate) observer_mode: bool,
    pub(crate) storyteller_preset: String,
    pub(crate) storyteller_overrides: BTreeMap<String, String>,
    pub(crate) watched_targets: OrdMap<String, String>,
    pub(crate) pinned_replays: Vec<String>,
    pub(crate) active_diagram_preset: String,
    pub(crate) ticker_rt: WorldTickerRuntime,
    pub(crate) cached_sim_hash: u64,
}

impl Default for SimHost {
    fn default() -> Self {
        Self::new(20_261_223)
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
            cached_dao_topology: None,
            last_fight: None,
            practice_fights: OrdMap::new(),
            next_fight_seq: 1,
            observer_mode: false,
            storyteller_preset: "story".to_owned(),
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

    /// Attaches loaded static [`GameData`] definitions and precomputes Dao/Mastery/Way/Event engines.
    pub fn attach_game_data(&mut self, data: Arc<GameData>) {
        if !data.dao_do_map.nodes.is_empty() {
            if let Ok(graph) = DaoDoGraph::from_map(&data.dao_do_map) {
                let mi = MasteryIndex::build(&graph, &data.dao_do_masteries);
                self.cached_mastery_index = Some(Arc::new(mi));
                self.cached_dao_graph = Some(Arc::new(graph));
            }
            self.cached_dao_topology = Some(Arc::new(v_dao::build_dao_do_topology(&data)));
        } else {
            self.cached_dao_graph = None;
            self.cached_mastery_index = None;
            self.cached_dao_topology = None;
        }
        if !data.dao_ways.is_empty() {
            self.cached_way_catalog =
                Some(Arc::new(DaoWayCatalog::from_game_data_unchecked(&data)));
        } else {
            self.cached_way_catalog = None;
        }
        let lib = TemplateLibrary::from_game_data(&data);
        self.ticker_rt.event_engine = Some(EventEngine::new(lib, EventEngineConfig::default()));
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
        self.observer_mode = observer_mode;
        self.db = db;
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

    /// Read-only access to the current [`SettingsView`].
    #[must_use]
    pub const fn settings(&self) -> &SettingsView {
        &self.settings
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
            Ok(WireRequest::Command { command, .. }) => self.handle_command(command),
            Ok(WireRequest::View { view, .. }) => self.dispatch_view(view),
            Err(err) => Reply::Error {
                error: WireError {
                    code: "bad_request".to_owned(),
                    message: err.to_string(),
                },
            },
        };
        serialize_reply(&reply)
    }

    /// Advances the simulation by one full 32-hook season and returns `Reply::HudSummary`
    /// (required by `wasm_worker.ts` and desktop `sim-process.js`).
    pub fn step(&mut self) -> Vec<u8> {
        let observer = self.observer_mode || self.session.player_id.is_empty();
        let out = self.step_with_observer(observer, "cultivate", None);
        let reply = Reply::HudSummary {
            season: out.season,
            seed: U64Str::from_u64(self.seed),
            rng_state: U64Str::from_u64(out.rng_state),
            state_hash: U64Str::from_u64(self.sim_hash()),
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

    fn handle_command(&mut self, command: Command) -> Reply {
        match command {
            Command::Ping { nonce } => Reply::Pong {
                protocol: WIRE_PROTOCOL_VERSION.to_owned(),
                nonce,
                state_hash: U64Str::from_u64(self.state_hash()),
            },
            Command::PassSeason { observer_only } => {
                let out = self.step_with_observer(observer_only, "cultivate", None);
                self.outcome_to_season_report(out)
            }
            Command::RunTurnVerb {
                verb,
                count,
                target_id,
            } => self.handle_run_turn_verb(verb, count, target_id.as_deref()),
            Command::SetFrontendBlock { frontend } | Command::UpdateFrontend { frontend } => {
                // ADR-0007: updating frontend preferences MUST NOT change sim_hash.
                self.session.frontend = frontend_block_to_state(&frontend);
                self.frontend = frontend;
                Reply::FrontendState {
                    frontend: self.frontend.clone(),
                }
            }
            Command::SaveSnapshot => self.handle_save_snapshot(),
            Command::ImportGodotJson { json } => self.handle_import_godot_json(&json),
            Command::LoadGameDataFiles { files } => self.handle_load_game_data_files(files),
            Command::LoadTtd2 { base64_bytes } => self.handle_load_ttd2(&base64_bytes),
            Command::UpdateSettings { settings } => {
                // ADR-0007: updating presentation/audio/tooltip settings MUST NOT change sim_hash.
                self.settings.apply_patch(settings);
                Reply::Settings(self.settings.clone())
            }
            Command::RunPracticeFight { opponent_id, seed } => {
                self.handle_run_practice_fight(opponent_id.as_deref(), &seed)
            }
            other => {
                let gd_arc = self.game_data.clone();
                let dao_arc = self.cached_dao_graph.clone();
                let mi_arc = self.cached_mastery_index.clone();
                let way_arc = self.cached_way_catalog.clone();
                let mut ctx = ActionCtx {
                    year: self.year,
                    season: self.season,
                    seed: self.seed,
                    rng: &mut self.rng,
                    session: &mut self.session,
                    db: &mut self.db,
                    game_data: gd_arc.as_deref(),
                    dao_graph: dao_arc.as_deref(),
                    mastery_idx: mi_arc.as_deref(),
                    way_catalog: way_arc.as_deref(),
                    observer_mode: &mut self.observer_mode,
                    storyteller_preset: &mut self.storyteller_preset,
                    storyteller_overrides: &mut self.storyteller_overrides,
                    watched_targets: &mut self.watched_targets,
                    pinned_replays: &mut self.pinned_replays,
                    active_diagram_preset: &mut self.active_diagram_preset,
                };
                let mut reply = handle_wave3_command(other, &mut ctx);
                if matches!(reply, Reply::ActionAck { .. }) {
                    self.recompute_sim_hash();
                    if let Reply::ActionAck { state_hash, .. } = &mut reply {
                        *state_hash = U64Str::from_u64(self.sim_hash());
                    }
                }
                reply
            }
        }
    }

    fn handle_run_turn_verb(
        &mut self,
        verb: TurnVerb,
        count: u32,
        target_id: Option<&str>,
    ) -> Reply {
        if !self.session.pending_event.is_null() {
            return Reply::Error {
                error: WireError {
                    code: "event_waiting".to_owned(),
                    message: "event_waiting".to_owned(),
                },
            };
        }
        let mode = match verb {
            TurnVerb::Cultivate => "cultivate",
            TurnVerb::ClosedDoor => "closed_door",
            TurnVerb::Explore => "explore",
            TurnVerb::Mission => {
                let in_sect = self
                    .session
                    .player_id
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|pid| self.db.people.get(pid))
                    .and_then(|p| p.parsed_sect_id())
                    .is_some();
                if !in_sect {
                    return Reply::Error {
                        error: WireError {
                            code: "no_sect".to_owned(),
                            message: "No work here: go to your sect's headquarters.".to_owned(),
                        },
                    };
                }
                "mission"
            }
            TurnVerb::Travel => {
                let Some(dest) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return Reply::Error {
                        error: WireError {
                            code: "invalid_place".to_owned(),
                            message: "Travel requires target_id.".to_owned(),
                        },
                    };
                };
                let Some(pl_id) = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", dest)
                else {
                    return Reply::Error {
                        error: WireError {
                            code: "invalid_place".to_owned(),
                            message: format!("No place '{dest}'."),
                        },
                    };
                };
                if self.db.places.get(pl_id).is_none() {
                    return Reply::Error {
                        error: WireError {
                            code: "invalid_place".to_owned(),
                            message: format!("No place '{dest}'."),
                        },
                    };
                }
                if let Ok(pid) = self.session.player_id.parse::<PersonId>() {
                    let _ = self.db.set_person_location(pid, Some(pl_id));
                }
                "travel"
            }
            TurnVerb::DrawTalisman => {
                let Some(tpl) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return Reply::Error {
                        error: WireError {
                            code: "unknown_talisman".to_owned(),
                            message: "unknown talisman ''".to_owned(),
                        },
                    };
                };
                let valid = self
                    .game_data
                    .as_ref()
                    .is_some_and(|gd| gd.crafting_talismans.talismans.get_by_key(tpl).is_some());
                if !valid {
                    return Reply::Error {
                        error: WireError {
                            code: "unknown_talisman".to_owned(),
                            message: format!("unknown talisman '{tpl}'"),
                        },
                    };
                }
                "draw_talisman"
            }
            TurnVerb::RetreatUntilRipe => {
                let Some(recipe) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return Reply::Error {
                        error: WireError {
                            code: "unknown_recipe".to_owned(),
                            message: "unknown_recipe".to_owned(),
                        },
                    };
                };
                let valid = !recipe.starts_with("__")
                    && self
                        .game_data
                        .as_ref()
                        .is_some_and(|gd| gd.combat_items.get_by_key(recipe).is_some());
                if !valid {
                    return Reply::Error {
                        error: WireError {
                            code: "unknown_recipe".to_owned(),
                            message: "unknown_recipe".to_owned(),
                        },
                    };
                }
                "closed_door"
            }
        };

        let steps = count.clamp(1, 400);
        let mut last = self.step_with_observer(false, mode, None);
        for _ in 1..steps {
            if last.blocker.is_some() || last.died {
                break;
            }
            last = self.step_with_observer(false, mode, None);
        }
        self.outcome_to_season_report(last)
    }

    fn outcome_to_season_report(&self, out: SeasonOutcome) -> Reply {
        Reply::SeasonReport {
            year: out.year,
            season: out.season,
            rng_state: U64Str::from_u64(out.rng_state),
            state_hash: U64Str::from_u64(self.sim_hash()),
            money_gap: out.money_gap,
            blocker: out.blocker,
            highlights: out.highlights,
            audio_cues: out.audio_cues,
        }
    }

    fn handle_load_game_data_files(&mut self, files: BTreeMap<String, String>) -> Reply {
        let mut src = MemoryAssetSource::new();
        for (path, text) in files {
            src.insert(path, text.into_bytes());
        }
        match GameData::load(&src) {
            Ok(data) => {
                let count = data.active_file_count();
                self.attach_game_data(Arc::new(data));
                Reply::ActionAck {
                    action: "load_game_data_files".to_owned(),
                    message: format!("loaded {count} JSON stem(s)"),
                    state_hash: U64Str::from_u64(self.sim_hash()),
                    audio_cues: Vec::new(),
                }
            }
            Err(err) => Reply::Error {
                error: WireError {
                    code: "data_load_failed".to_owned(),
                    message: err.to_string(),
                },
            },
        }
    }

    fn handle_run_practice_fight(&mut self, opponent_id: Option<&str>, seed: &U64Str) -> Reply {
        let Some(gd) = self.game_data.as_deref() else {
            return Reply::Error {
                error: WireError {
                    code: "game_data_not_loaded".to_owned(),
                    message: "RunPracticeFight requires loaded GameData".to_owned(),
                },
            };
        };
        let seed_u64 = seed.to_u64().unwrap_or(self.seed);
        let fight_id = format!("practice_{}", self.next_fight_seq);
        self.next_fight_seq = self.next_fight_seq.saturating_add(1);
        match v_fight::run_live_practice_fight(
            fight_id.clone(),
            opponent_id,
            seed_u64,
            &self.session,
            &self.db,
            gd,
        ) {
            Ok(playback) => {
                self.practice_fights.insert(fight_id, playback.clone());
                self.last_fight = Some(playback.clone());
                Reply::FightPlayback(playback)
            }
            Err(msg) => Reply::Error {
                error: WireError {
                    code: "fight_failed".to_owned(),
                    message: msg,
                },
            },
        }
    }

    fn handle_save_snapshot(&mut self) -> Reply {
        let meta = SaveMeta {
            schema_version: 1,
            season: self.season,
            seed: self.seed.to_string(),
            label: format!("Year {} Season {}", self.year, self.season),
        };
        let input = WorldSaveInput {
            year: self.year,
            season: self.season,
            seed: self.seed,
            rng_state: self.rng.state(),
            frontend: &self.frontend,
            session: &self.session,
            db: &self.db,
        };
        match encode_world_ttd2(&meta, &input) {
            Ok(archive) => {
                let raw_len = if archive.len() >= 14 {
                    u32::from_le_bytes([archive[10], archive[11], archive[12], archive[13]])
                } else {
                    0
                };
                Reply::SaveSnapshot {
                    ttd2_base64: encode_base64(&archive),
                    raw_len,
                }
            }
            Err(err) => Reply::Error {
                error: WireError {
                    code: "save_failed".to_owned(),
                    message: err.to_string(),
                },
            },
        }
    }

    fn handle_import_godot_json(&mut self, json: &str) -> Reply {
        let imported = match import_godot_json_save(json.as_bytes()) {
            Ok(data) => data,
            Err(err) => {
                return Reply::Error {
                    error: WireError {
                        code: "import_failed".to_owned(),
                        message: err.to_string(),
                    },
                };
            }
        };

        let seed = imported
            .session
            .seed
            .parse::<u64>()
            .or_else(|_| imported.session.rng_seed.parse::<u64>())
            .unwrap_or(self.seed);
        let year = i32::try_from(imported.session.year).unwrap_or(0);
        let season = u32::try_from(imported.session.season.max(0)).unwrap_or(0);
        let default_inc = GodotPcg32::from_seed(0).inc();
        let rng = match imported.session.rng_state.parse::<u64>() {
            Ok(state) => GodotPcg32::from_raw(state, default_inc),
            Err(_) => GodotPcg32::from_seed(seed),
        };
        let frontend = frontend_state_to_block(&imported.session.frontend);

        self.seed = seed;
        self.year = year;
        self.season = season;
        self.rng = rng;
        self.frontend = frontend;
        self.observer_mode = imported.session.playthrough_mode == "observer";
        self.session = imported.session;
        self.db = imported.db;
        self.recompute_sim_hash();

        Reply::WorldSummary(self.world_summary())
    }

    fn handle_load_ttd2(&mut self, base64_bytes: &str) -> Reply {
        let archive = match decode_base64(base64_bytes) {
            Ok(bytes) => bytes,
            Err(err) => {
                return Reply::Error {
                    error: WireError {
                        code: "load_failed".to_owned(),
                        message: err.to_string(),
                    },
                };
            }
        };
        let (_meta, loaded) = match decode_world_ttd2(&archive) {
            Ok(res) => res,
            Err(err) => {
                return Reply::Error {
                    error: WireError {
                        code: "load_failed".to_owned(),
                        message: err.to_string(),
                    },
                };
            }
        };

        let default_inc = GodotPcg32::from_seed(0).inc();
        self.year = loaded.year;
        self.season = loaded.season;
        self.seed = loaded.seed;
        self.rng = GodotPcg32::from_raw(loaded.rng_state, default_inc);
        self.frontend = loaded.frontend;
        self.observer_mode = loaded.session.playthrough_mode == "observer";
        self.session = loaded.session;
        self.db = loaded.db;
        self.recompute_sim_hash();

        Reply::WorldSummary(self.world_summary())
    }

    pub(crate) fn recompute_sim_hash(&mut self) {
        let mut h = sim_core::rng::FNV1A_64_OFFSET_BASIS;
        h = fnv1a_64_continue(h, &self.seed.to_le_bytes());
        h = fnv1a_64_continue(h, &self.year.to_le_bytes());
        h = fnv1a_64_continue(h, &self.season.to_le_bytes());
        h = fnv1a_64_continue(h, &self.rng.state().to_le_bytes());
        h = fnv1a_64_continue(h, self.session.player_id.as_bytes());
        h = fnv1a_64_continue(h, &(self.db.people.len() as u64).to_le_bytes());
        h = fnv1a_64_continue(h, &(self.db.living().len() as u64).to_le_bytes());
        h = fnv1a_64_continue(h, &(self.db.items.len() as u64).to_le_bytes());
        h = fnv1a_64_continue(h, &(self.db.sects.len() as u64).to_le_bytes());
        h = fnv1a_64_continue(h, &(self.db.provinces.len() as u64).to_le_bytes());
        h = fnv1a_64_continue(h, &(self.db.places.len() as u64).to_le_bytes());
        h = fnv1a_64_continue(h, &(self.db.ties.len() as u64).to_le_bytes());
        h = fnv1a_64_continue(h, &(self.db.events.len() as u64).to_le_bytes());

        let player_bal = self.db.ledger.balance(&Holder::Player);
        let people_order: Vec<PersonId> = self.db.people.iter().map(|(id, _)| id).collect();
        let sect_order: Vec<SectId> = self.db.sects.iter().map(|(id, _)| id).collect();
        let total_m = self.db.ledger.total_m(&people_order, &sect_order);
        let gap = self.db.ledger.ledger_gap(&people_order, &sect_order);
        h = fnv1a_64_continue(h, &player_bal.to_bits().to_le_bytes());
        h = fnv1a_64_continue(h, &total_m.to_bits().to_le_bytes());
        h = fnv1a_64_continue(h, &gap.to_bits().to_le_bytes());

        for &pid in self.db.living() {
            h = fnv1a_64_continue(h, &pid.get().to_le_bytes());
        }
        for (prov_id, prov) in self.db.provinces.iter() {
            h = fnv1a_64_continue(h, &prov_id.get().to_le_bytes());
            h = fnv1a_64_continue(h, &prov.population.unwrap_or(0.0).to_bits().to_le_bytes());
        }
        for (sect_id, _) in self.db.sects.iter() {
            h = fnv1a_64_continue(h, &sect_id.get().to_le_bytes());
        }

        // ADR-0007 invariant: `self.frontend` and `self.session.frontend` are NEVER mixed in.
        self.cached_sim_hash = h;
    }
}

fn serialize_reply(reply: &Reply) -> Vec<u8> {
    serde_json::to_vec(reply).unwrap_or_else(|_| {
        br#"{"kind":"sim_fault","reason":"reply serialization failed"}"#.to_vec()
    })
}

#[cfg(test)]
mod tests {
    use std::path::PathBuf;

    use sim_api::{SettingsPatch, ViewReq};
    use sim_data::FsAssetSource;

    use super::*;

    fn y200_fixture_json() -> String {
        use std::io::Read;

        let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
        let mut file = std::fs::File::open(&path).expect("open y200_prestate.json");
        let mut text = String::new();
        file.read_to_string(&mut text)
            .expect("read y200_prestate.json");
        text
    }

    #[test]
    fn adr_0007_update_frontend_keeps_sim_hash_invariant() {
        let mut host = SimHost::new(42);
        let initial_hash = host.sim_hash();
        let next_fe = FrontendBlock {
            observer_map_lens: "qi_density".to_owned(),
            observer_drawer_open: true,
            outliner_pins: vec!["p100".to_owned()],
            ..FrontendBlock::default()
        };

        let req = serde_json::to_vec(&WireRequest::Command {
            command: Command::UpdateFrontend {
                frontend: next_fe.clone(),
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize request");
        let reply: Reply = serde_json::from_slice(&host.post(&req)).expect("decode reply");
        assert!(matches!(reply, Reply::FrontendState { frontend } if frontend == next_fe));
        assert_eq!(host.sim_hash(), initial_hash);
    }

    #[test]
    fn y200_import_save_ttd2_load_roundtrip_preserves_counts_ledger_and_hash() {
        let json = y200_fixture_json();
        let mut host = SimHost::new(1);

        let import_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::ImportGodotJson { json },
            locale: Some("en".to_owned()),
        })
        .expect("serialize import");
        let imported = match serde_json::from_slice::<Reply>(&host.post(&import_req))
            .expect("decode import reply")
        {
            Reply::WorldSummary(s) => s,
            other => panic!("expected WorldSummary after import, got {other:?}"),
        };

        assert_eq!(imported.living_count, 5_112);
        assert_eq!(imported.province_count, 705);
        assert_eq!(imported.sect_count, 61);
        assert!(imported.money_ledger_gap.abs() < 1e-5);

        let save_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::SaveSnapshot,
            locale: Some("en".to_owned()),
        })
        .expect("serialize save");
        let (b64, raw_len) = match serde_json::from_slice::<Reply>(&host.post(&save_req))
            .expect("decode save reply")
        {
            Reply::SaveSnapshot {
                ttd2_base64,
                raw_len,
            } => (ttd2_base64, raw_len),
            other => panic!("expected SaveSnapshot reply, got {other:?}"),
        };
        assert!(raw_len > 0);

        let mut fresh = SimHost::new(999_999);
        let load_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::LoadTtd2 { base64_bytes: b64 },
            locale: Some("en".to_owned()),
        })
        .expect("serialize load");
        let reloaded = match serde_json::from_slice::<Reply>(&fresh.post(&load_req))
            .expect("decode load reply")
        {
            Reply::WorldSummary(s) => s,
            other => panic!("expected WorldSummary after load, got {other:?}"),
        };

        assert_eq!(reloaded.living_count, 5_112);
        assert_eq!(reloaded.sect_count, 61);
        assert_eq!(reloaded.province_count, 705);
        assert!(reloaded.money_ledger_gap.abs() < 1e-5);
        assert_eq!(reloaded.sim_hash, imported.sim_hash);
    }

    #[test]
    fn province_list_returns_real_paginated_rows() {
        let mut host = SimHost::new(1);
        let import_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::ImportGodotJson {
                json: y200_fixture_json(),
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize import");
        let _ = host.post(&import_req);

        let page_req = serde_json::to_vec(&WireRequest::View {
            view: ViewReq::ProvinceList {
                offset: 0,
                limit: 10,
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize page request");
        match serde_json::from_slice::<Reply>(&host.post(&page_req)).expect("decode page") {
            Reply::ProvinceList(page) => {
                assert_eq!(page.total, 705);
                assert_eq!(page.rows.len(), 10);
                assert_eq!(page.rows[0].id, "v1");
            }
            other => panic!("expected ProvinceList reply, got {other:?}"),
        }
    }

    #[test]
    fn wave2_map_snapshot_tooltip_settings_and_pass_season() {
        let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = Arc::new(GameData::load(&FsAssetSource::new(data_dir, None)).expect("load gd"));

        let mut host = SimHost::new(77);
        host.attach_game_data(gd);

        let import_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::ImportGodotJson {
                json: y200_fixture_json(),
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize import");
        let _ = host.post(&import_req);

        let hash_before = host.sim_hash();
        let set_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::UpdateSettings {
                settings: SettingsPatch {
                    locale: Some("vi".to_owned()),
                    audio_master: Some(150),
                    tooltip_depth_max: Some(9),
                    colorblind: Some(true),
                    fighter_style: Some("chibi".to_owned()),
                    ..SettingsPatch::default()
                },
            },
            locale: Some("vi".to_owned()),
        })
        .expect("serialize update settings");
        assert!(matches!(
            serde_json::from_slice::<Reply>(&host.post(&set_req)).expect("decode settings"),
            Reply::Settings(s) if s.locale == "vi" && s.colorblind
        ));
        assert_eq!(host.sim_hash(), hash_before);

        let season_before = host.world_summary().season;
        let pass_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::PassSeason {
                observer_only: true,
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize pass season");
        match serde_json::from_slice::<Reply>(&host.post(&pass_req)).expect("decode pass season") {
            Reply::SeasonReport {
                season,
                money_gap,
                audio_cues,
                ..
            } => {
                assert_eq!(season, (season_before + 1) % 4);
                assert!(money_gap.abs() < 1e-5);
                assert!(!audio_cues.is_empty());
                assert_ne!(host.sim_hash(), hash_before);
            }
            other => panic!("expected SeasonReport, got {other:?}"),
        }
    }
}
