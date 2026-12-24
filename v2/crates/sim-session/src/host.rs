//! Synchronous bytes-in/bytes-out [`SimHost`] shared by WASM, N-API, and CLI.

use std::sync::Arc;

use serde_json::Value;
use sim_api::{
    AudioCue, AutoPauseConfig, Command, FrontendBlock, MapSnapshotView, ProvinceListView,
    ProvinceRow, Reply, SettingsView, TooltipView, TravelerFilter, TravelerScope, U64Str, ViewReq,
    WireError, WireRequest, WorldSummaryView,
};
use sim_core::rng::fnv1a_64_continue;
use sim_core::{GodotPcg32, IdKey, PersonId, SectId};
use sim_data::GameData;
use sim_state::{
    AutoPauseState, FrontendState, Holder, SessionState, WorldDb, import_godot_json_save,
    parse_prefixed_id,
};

use crate::host_views::{build_map_snapshot, build_tooltip_detail};
use crate::save::{SaveMeta, SavePayload, decode_base64, encode_base64};
use crate::save_world::{WorldSaveInput, decode_world_ttd2, encode_world_ttd2};

/// Protocol version echoed in [`Reply::Pong`].
pub const WIRE_PROTOCOL_VERSION: &str = "v2-wave1";

/// Maximum province rows returned in a single paginated [`ViewReq::ProvinceList`] call.
pub const MAX_PROVINCE_LIST_LIMIT: u32 = 1_000;

/// Synchronous simulation host with zero threads and zero filesystem access.
#[derive(Debug, Clone)]
pub struct SimHost {
    seed: u64,
    year: i32,
    season: u32,
    rng: GodotPcg32,
    frontend: FrontendBlock,
    settings: SettingsView,
    session: SessionState,
    db: WorldDb,
    game_data: Option<Arc<GameData>>,
    cached_sim_hash: u64,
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
            cached_sim_hash: 0,
        };
        host.recompute_sim_hash();
        host
    }

    /// Attaches loaded static [`GameData`] definitions to this host.
    pub fn attach_game_data(&mut self, data: Arc<GameData>) {
        self.game_data = Some(data);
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
            Ok(WireRequest::View { view, .. }) => self.handle_view(view),
            Err(err) => Reply::Error {
                error: WireError {
                    code: "bad_request".to_owned(),
                    message: err.to_string(),
                },
            },
        };
        serialize_reply(&reply)
    }

    /// Advances the simulation by one season and returns the summary reply.
    pub fn step(&mut self) -> Vec<u8> {
        let reply = self.advance_one_season(false);
        serialize_reply(&reply)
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

    /// Builds the live [`WorldSummaryView`] from current `SessionState`, `WorldDb`, and `MoneyLedger`.
    #[must_use]
    pub fn world_summary(&self) -> WorldSummaryView {
        let total_people = u32::try_from(self.db.people.len()).unwrap_or(u32::MAX);
        let living_count = u32::try_from(self.db.living().len()).unwrap_or(u32::MAX);
        let dead_count = total_people.saturating_sub(living_count);
        let player_id =
            (!self.session.player_id.is_empty()).then(|| self.session.player_id.clone());
        let active_json_count = self
            .game_data
            .as_ref()
            .and_then(|d| u32::try_from(d.active_file_count()).ok())
            .unwrap_or(0);

        WorldSummaryView {
            year: self.year,
            season: self.season,
            living_count,
            dead_count,
            total_people,
            item_count: u32::try_from(self.db.items.len()).unwrap_or(u32::MAX),
            sect_count: u32::try_from(self.db.sects.len()).unwrap_or(u32::MAX),
            province_count: u32::try_from(self.db.provinces.len()).unwrap_or(u32::MAX),
            place_count: u32::try_from(self.db.places.len()).unwrap_or(u32::MAX),
            tie_count: u32::try_from(self.db.ties.len()).unwrap_or(u32::MAX),
            event_count: u32::try_from(self.db.events.len()).unwrap_or(u32::MAX),
            player_id,
            player_balance: self.db.ledger.balance(&Holder::Player),
            money_ledger_gap: self.db.ledger_gap(),
            sim_hash: U64Str::from_u64(self.sim_hash()),
            frontend: self.frontend.clone(),
            data_loaded: self.game_data.is_some(),
            active_json_count,
        }
    }

    /// Builds a paginated [`ProvinceListView`] directly from `WorldDb::provinces`.
    #[must_use]
    pub fn province_list(&self, offset: u32, limit: u32) -> ProvinceListView {
        let total = u32::try_from(self.db.provinces.len()).unwrap_or(u32::MAX);
        let applied_limit = limit.min(MAX_PROVINCE_LIST_LIMIT);
        let start = offset as usize;
        let count = applied_limit as usize;

        let rows = self
            .db
            .provinces
            .iter()
            .skip(start)
            .take(count)
            .map(|(_id, prov)| {
                let seat_place = prov
                    .seat_place
                    .as_deref()
                    .and_then(|s| parse_prefixed_id("l", s))
                    .and_then(|pid| self.db.places.get(pid));
                let region = prov
                    .region_id
                    .parse()
                    .ok()
                    .and_then(|rid| self.db.regions.get(rid));

                let owner_sect_id = seat_place
                    .and_then(|p| non_empty_value_str(p.holder.as_ref()))
                    .or_else(|| seat_place.and_then(|p| non_empty_value_str(p.territory.as_ref())))
                    .or_else(|| {
                        seat_place.and_then(|p| p.sect_id.as_deref().and_then(non_empty_str))
                    })
                    .or_else(|| region.and_then(|r| non_empty_value_str(r.holder.as_ref())));

                let owner_sect_name = owner_sect_id
                    .as_deref()
                    .and_then(|sid| sid.parse::<SectId>().ok())
                    .and_then(|sid| self.db.sects.get(sid))
                    .map(|sect| sect.name.clone());

                let qi = seat_place
                    .and_then(|p| {
                        p.qi.as_ref()
                            .and_then(|q| q.get("land_density"))
                            .and_then(Value::as_f64)
                            .or(p.density)
                    })
                    .unwrap_or(0.0);

                ProvinceRow {
                    id: prov.id.clone(),
                    name: prov.name.clone(),
                    region_id: prov.region_id.clone(),
                    owner_sect_id,
                    owner_sect_name,
                    population: prov.population.unwrap_or(0.0),
                    tax_base: prov.production_total.unwrap_or(0.0),
                    qi,
                    place_count: u32::try_from(prov.places.len()).unwrap_or(u32::MAX),
                }
            })
            .collect();

        ProvinceListView {
            offset,
            limit: applied_limit,
            total,
            rows,
        }
    }

    fn handle_command(&mut self, command: Command) -> Reply {
        match command {
            Command::Ping { nonce } => Reply::Pong {
                protocol: WIRE_PROTOCOL_VERSION.to_owned(),
                nonce,
                state_hash: U64Str::from_u64(self.state_hash()),
            },
            Command::PassSeason { observer_only } => self.advance_one_season(observer_only),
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
            Command::LoadTtd2 { base64_bytes } => self.handle_load_ttd2(&base64_bytes),
            Command::UpdateSettings { settings } => {
                // ADR-0007: updating presentation/audio/tooltip settings MUST NOT change sim_hash.
                self.settings.apply_patch(settings);
                Reply::Settings(self.settings.clone())
            }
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
        self.session = loaded.session;
        self.db = loaded.db;
        self.recompute_sim_hash();

        Reply::WorldSummary(self.world_summary())
    }

    fn handle_view(&self, view: ViewReq) -> Reply {
        match view {
            ViewReq::HudSummary => Reply::HudSummary {
                season: self.season,
                seed: U64Str::from_u64(self.seed),
                rng_state: U64Str::from_u64(self.rng.state()),
                state_hash: U64Str::from_u64(self.state_hash()),
                audio_cues: Vec::new(),
            },
            ViewReq::FrontendState => Reply::FrontendState {
                frontend: self.frontend.clone(),
            },
            ViewReq::WorldSummary => Reply::WorldSummary(self.world_summary()),
            ViewReq::ProvinceList { offset, limit } => {
                Reply::ProvinceList(self.province_list(offset, limit))
            }
            ViewReq::MapSnapshot { lens } => Reply::MapSnapshot(self.map_snapshot(&lens)),
            ViewReq::TooltipDetail { key } => Reply::TooltipDetail(self.tooltip_detail(&key)),
            ViewReq::Settings => Reply::Settings(self.settings.clone()),
        }
    }

    fn advance_one_season(&mut self, _observer_only: bool) -> Reply {
        self.season = self.season.saturating_add(1);
        self.session.season = i64::from(self.season);
        let _ = self.rng.next_u32();
        self.session.rng_state = self.rng.state().to_string();
        self.recompute_sim_hash();
        Reply::HudSummary {
            season: self.season,
            seed: U64Str::from_u64(self.seed),
            rng_state: U64Str::from_u64(self.rng.state()),
            state_hash: U64Str::from_u64(self.state_hash()),
            audio_cues: vec![AudioCue::SeasonAdvance {
                season: self.season,
            }],
        }
    }

    fn recompute_sim_hash(&mut self) {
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

fn non_empty_str(s: &str) -> Option<String> {
    (!s.is_empty()).then(|| s.to_owned())
}

fn non_empty_value_str(v: Option<&Value>) -> Option<String> {
    v.and_then(Value::as_str).and_then(non_empty_str)
}

fn frontend_state_to_block(state: &FrontendState) -> FrontendBlock {
    let default = FrontendBlock::default();
    let outliner_pins = state
        .outliner_pins
        .iter()
        .filter_map(|v| v.as_str().map(str::to_owned))
        .collect();
    let mut focus_baselines = std::collections::BTreeMap::new();
    for (k, v) in state.focus_baselines.iter() {
        let mapped = match v {
            Value::String(s) => s.clone(),
            other => other.to_string(),
        };
        focus_baselines.insert(k.clone(), mapped);
    }
    let parse_scope = |key: &str, fallback: TravelerScope| -> TravelerScope {
        match state
            .map_traveler_filter
            .get(&key.to_owned())
            .map(String::as_str)
        {
            Some("off") => TravelerScope::Off,
            Some("watched") => TravelerScope::Watched,
            Some("all") => TravelerScope::All,
            _ => fallback,
        }
    };
    let ap = &state.observer_auto_pause;
    FrontendBlock {
        outliner_pins,
        focus_baselines,
        once_per_bottleneck: state.once_per_bottleneck,
        once_per_lifespan: state.once_per_lifespan,
        observer_last_run_speed: if state.observer_last_run_speed.is_empty() {
            default.observer_last_run_speed
        } else {
            state.observer_last_run_speed.clone()
        },
        observer_auto_pause: AutoPauseConfig {
            watched_npc_death: ap.watched_npc_death,
            watched_npc_duel: ap.watched_npc_duel,
            world_realm_ascension_hoa_than_plus: ap.world_realm_ascension_hoa_than_plus,
            watched_sect_war_or_treaty: ap.watched_sect_war_or_treaty,
            watched_sect_succession_or_rebellion: ap.watched_sect_succession_or_rebellion,
            world_catastrophe_or_cycle: ap.world_catastrophe_or_cycle,
            watched_betrayal: ap.watched_betrayal,
            watched_npc_arc_climax: ap.watched_npc_arc_climax,
            watched_milestone: ap.watched_milestone,
            watched_npc_realm_breakthrough: ap.watched_npc_realm_breakthrough,
            watched_npc_major_bond: ap.watched_npc_major_bond,
            watched_arc_stage_advance: ap.watched_arc_stage_advance,
            world_artifact_forged_or_claimed: ap.world_artifact_forged_or_claimed,
            world_era_change: ap.world_era_change,
            run_until_target_reached: ap.run_until_target_reached,
            era_shift: ap.era_shift,
            great_power_shift: ap.great_power_shift,
            preset: if ap.preset.is_empty() {
                default.observer_auto_pause.preset
            } else {
                ap.preset.clone()
            },
            spoiler_safe_duels: ap.spoiler_safe_duels,
        },
        observer_drawer_open: state.observer_drawer_open,
        map_traveler_filter: TravelerFilter {
            mortal: parse_scope("mortal", default.map_traveler_filter.mortal),
            observer: parse_scope("observer", default.map_traveler_filter.observer),
        },
        observer_map_lens: if state.observer_map_lens.is_empty() {
            default.observer_map_lens
        } else {
            state.observer_map_lens.clone()
        },
    }
}

fn frontend_block_to_state(block: &FrontendBlock) -> FrontendState {
    let outliner_pins = block
        .outliner_pins
        .iter()
        .cloned()
        .map(Value::String)
        .collect();
    let mut focus_baselines = sim_core::OrdMap::new();
    for (k, v) in &block.focus_baselines {
        focus_baselines.insert(k.clone(), Value::String(v.clone()));
    }
    let scope_str = |s: TravelerScope| -> String {
        match s {
            TravelerScope::Off => "off".to_owned(),
            TravelerScope::Watched => "watched".to_owned(),
            TravelerScope::All => "all".to_owned(),
        }
    };
    let mut map_traveler_filter = sim_core::OrdMap::new();
    map_traveler_filter.insert(
        "mortal".to_owned(),
        scope_str(block.map_traveler_filter.mortal),
    );
    map_traveler_filter.insert(
        "observer".to_owned(),
        scope_str(block.map_traveler_filter.observer),
    );
    let ap = &block.observer_auto_pause;
    FrontendState {
        outliner_pins,
        focus_baselines,
        once_per_bottleneck: block.once_per_bottleneck,
        once_per_lifespan: block.once_per_lifespan,
        observer_last_run_speed: block.observer_last_run_speed.clone(),
        observer_auto_pause: AutoPauseState {
            watched_npc_death: ap.watched_npc_death,
            watched_npc_duel: ap.watched_npc_duel,
            world_realm_ascension_hoa_than_plus: ap.world_realm_ascension_hoa_than_plus,
            watched_sect_war_or_treaty: ap.watched_sect_war_or_treaty,
            watched_sect_succession_or_rebellion: ap.watched_sect_succession_or_rebellion,
            world_catastrophe_or_cycle: ap.world_catastrophe_or_cycle,
            watched_betrayal: ap.watched_betrayal,
            watched_npc_arc_climax: ap.watched_npc_arc_climax,
            watched_milestone: ap.watched_milestone,
            watched_npc_realm_breakthrough: ap.watched_npc_realm_breakthrough,
            watched_npc_major_bond: ap.watched_npc_major_bond,
            watched_arc_stage_advance: ap.watched_arc_stage_advance,
            world_artifact_forged_or_claimed: ap.world_artifact_forged_or_claimed,
            world_era_change: ap.world_era_change,
            run_until_target_reached: ap.run_until_target_reached,
            era_shift: ap.era_shift,
            great_power_shift: ap.great_power_shift,
            preset: ap.preset.clone(),
            spoiler_safe_duels: ap.spoiler_safe_duels,
        },
        observer_drawer_open: block.observer_drawer_open,
        map_traveler_filter,
        observer_map_lens: block.observer_map_lens.clone(),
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

        let sum_req = serde_json::to_vec(&WireRequest::View {
            view: ViewReq::WorldSummary,
            locale: Some("en".to_owned()),
        })
        .expect("serialize summary request");
        let sum_reply: Reply =
            serde_json::from_slice(&host.post(&sum_req)).expect("decode summary reply");
        match sum_reply {
            Reply::WorldSummary(summary) => {
                assert_eq!(summary.sim_hash, U64Str::from_u64(initial_hash));
                assert_eq!(summary.frontend, next_fe);
            }
            other => panic!("expected WorldSummary reply, got {other:?}"),
        }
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
        let import_reply: Reply =
            serde_json::from_slice(&host.post(&import_req)).expect("decode import reply");
        let imported = match import_reply {
            Reply::WorldSummary(s) => s,
            other => panic!("expected WorldSummary after import, got {other:?}"),
        };

        assert_eq!(imported.living_count, 5_112);
        assert_eq!(imported.province_count, 705);
        assert_eq!(imported.sect_count, 61);
        assert!(imported.money_ledger_gap.abs() < 1e-5);

        // Save TTD2 snapshot.
        let save_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::SaveSnapshot,
            locale: Some("en".to_owned()),
        })
        .expect("serialize save");
        let save_reply: Reply =
            serde_json::from_slice(&host.post(&save_req)).expect("decode save reply");
        let (b64, raw_len) = match save_reply {
            Reply::SaveSnapshot {
                ttd2_base64,
                raw_len,
            } => (ttd2_base64, raw_len),
            other => panic!("expected SaveSnapshot reply, got {other:?}"),
        };
        assert!(raw_len > 0);

        // Update frontend on a second check to ensure sim_hash invariance holds on real Y200 data.
        let mut alt_fe = imported.frontend.clone();
        alt_fe.observer_map_lens = "population".to_owned();
        let fe_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::UpdateFrontend { frontend: alt_fe },
            locale: Some("en".to_owned()),
        })
        .expect("serialize frontend update");
        let _ = host.post(&fe_req);
        assert_eq!(U64Str::from_u64(host.sim_hash()), imported.sim_hash);

        // Load TTD2 snapshot into a fresh host and confirm exact parity.
        let mut fresh = SimHost::new(999_999);
        let load_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::LoadTtd2 { base64_bytes: b64 },
            locale: Some("en".to_owned()),
        })
        .expect("serialize load");
        let load_reply: Reply =
            serde_json::from_slice(&fresh.post(&load_req)).expect("decode load reply");
        let reloaded = match load_reply {
            Reply::WorldSummary(s) => s,
            other => panic!("expected WorldSummary after load, got {other:?}"),
        };

        assert_eq!(reloaded.living_count, 5_112);
        assert_eq!(reloaded.dead_count, imported.dead_count);
        assert_eq!(reloaded.total_people, imported.total_people);
        assert_eq!(reloaded.item_count, imported.item_count);
        assert_eq!(reloaded.sect_count, 61);
        assert_eq!(reloaded.province_count, 705);
        assert_eq!(reloaded.place_count, imported.place_count);
        assert_eq!(reloaded.tie_count, imported.tie_count);
        assert_eq!(reloaded.event_count, imported.event_count);
        assert_eq!(reloaded.player_id, imported.player_id);
        assert_eq!(reloaded.player_balance, imported.player_balance);
        assert!(reloaded.money_ledger_gap.abs() < 1e-5);
        assert_eq!(reloaded.sim_hash, imported.sim_hash);
    }

    #[test]
    fn province_list_returns_real_paginated_rows() {
        let json = y200_fixture_json();
        let mut host = SimHost::new(1);
        let import_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::ImportGodotJson { json },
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
        let reply: Reply = serde_json::from_slice(&host.post(&page_req)).expect("decode page");
        match reply {
            Reply::ProvinceList(page) => {
                assert_eq!(page.total, 705);
                assert_eq!(page.offset, 0);
                assert_eq!(page.limit, 10);
                assert_eq!(page.rows.len(), 10);
                assert_eq!(page.rows[0].id, "v1");
                assert!(!page.rows[0].name.is_empty());
                assert!(page.rows[0].owner_sect_id.is_some());
            }
            other => panic!("expected ProvinceList reply, got {other:?}"),
        }
    }

    #[test]
    fn load_ttd2_rejects_corrupt_base64_and_tampered_bytes() {
        let mut host = SimHost::new(1);
        let bad_b64 = serde_json::to_vec(&WireRequest::Command {
            command: Command::LoadTtd2 {
                base64_bytes: "!!!not-base64!!!".to_owned(),
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize bad b64");
        let reply: Reply = serde_json::from_slice(&host.post(&bad_b64)).expect("decode error");
        assert!(matches!(reply, Reply::Error { error } if error.code == "load_failed"));

        let save_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::SaveSnapshot,
            locale: Some("en".to_owned()),
        })
        .expect("serialize save");
        let save_reply: Reply =
            serde_json::from_slice(&host.post(&save_req)).expect("decode save reply");
        let mut raw = match save_reply {
            Reply::SaveSnapshot { ttd2_base64, .. } => {
                decode_base64(&ttd2_base64).expect("decode snapshot b64")
            }
            other => panic!("expected SaveSnapshot, got {other:?}"),
        };
        if let Some(last) = raw.last_mut() {
            *last ^= 0x01;
        }
        let tampered_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::LoadTtd2 {
                base64_bytes: encode_base64(&raw),
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize tampered load");
        let tampered_reply: Reply =
            serde_json::from_slice(&host.post(&tampered_req)).expect("decode tampered error");
        assert!(matches!(tampered_reply, Reply::Error { error } if error.code == "load_failed"));
    }

    #[test]
    fn wave2_map_snapshot_tooltip_settings_and_pass_season() {
        use sim_api::SettingsPatch;
        use sim_data::FsAssetSource;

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

        // Settings update preserves sim_hash (ADR-0007) and clamps bounds.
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
        let set_reply: Reply =
            serde_json::from_slice(&host.post(&set_req)).expect("decode settings reply");
        match set_reply {
            Reply::Settings(s) => {
                assert_eq!(s.locale, "vi");
                assert_eq!(s.audio_master, 100);
                assert_eq!(s.tooltip_depth_max, 5);
                assert!(s.colorblind);
                assert_eq!(s.fighter_style, "chibi");
            }
            other => panic!("expected Settings reply, got {other:?}"),
        }
        assert_eq!(host.sim_hash(), hash_before);

        let get_set_req = serde_json::to_vec(&WireRequest::View {
            view: ViewReq::Settings,
            locale: None,
        })
        .expect("serialize get settings");
        let get_set_reply: Reply =
            serde_json::from_slice(&host.post(&get_set_req)).expect("decode get settings");
        assert!(matches!(get_set_reply, Reply::Settings(s) if s.locale == "vi" && s.colorblind));

        // MapSnapshot returns 705 provinces, real places, player tile, and lens normalization.
        for lens in ["sect_realms", "qi_density", "population", "tax_base"] {
            let map_req = serde_json::to_vec(&WireRequest::View {
                view: ViewReq::MapSnapshot {
                    lens: lens.to_owned(),
                },
                locale: Some("en".to_owned()),
            })
            .expect("serialize map snapshot");
            let map_reply: Reply =
                serde_json::from_slice(&host.post(&map_req)).expect("decode map snapshot");
            match map_reply {
                Reply::MapSnapshot(snap) => {
                    assert_eq!(snap.lens, lens);
                    assert_eq!(snap.provinces.len(), 705);
                    assert_eq!(snap.provinces[0].id, 1);
                    assert!(!snap.places.is_empty());
                    assert!(snap.player_tile.is_some());
                    assert!(
                        snap.provinces
                            .iter()
                            .all(|p| (0.0..=1.0).contains(&p.metric_norm))
                    );
                }
                other => panic!("expected MapSnapshot reply, got {other:?}"),
            }
        }

        // TooltipDetail resolves province breakdown, glossary term, and combat effect.
        let prov_tip_req = serde_json::to_vec(&WireRequest::View {
            view: ViewReq::TooltipDetail {
                key: "prov:v1".to_owned(),
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize prov tooltip");
        match serde_json::from_slice::<Reply>(&host.post(&prov_tip_req)).expect("decode tip") {
            Reply::TooltipDetail(tip) => {
                assert_eq!(tip.key, "prov:v1");
                assert!(tip.body_markup.contains("[["));
                assert!(tip.breakdown.is_some());
            }
            other => panic!("expected TooltipDetail, got {other:?}"),
        }

        let gl_tip_req = serde_json::to_vec(&WireRequest::View {
            view: ViewReq::TooltipDetail {
                key: "dao_do".to_owned(),
            },
            locale: Some("vi".to_owned()),
        })
        .expect("serialize glossary tooltip");
        match serde_json::from_slice::<Reply>(&host.post(&gl_tip_req)).expect("decode gl tip") {
            Reply::TooltipDetail(tip) => {
                assert_eq!(tip.title, "Đạo Đồ");
                assert_eq!(tip.wiki_slug.as_deref(), Some("glossary/dao_do"));
            }
            other => panic!("expected TooltipDetail, got {other:?}"),
        }

        // PassSeason advances season and sim_hash cleanly.
        let season_before = host.world_summary().season;
        let pass_req = serde_json::to_vec(&WireRequest::Command {
            command: Command::PassSeason {
                observer_only: true,
            },
            locale: Some("en".to_owned()),
        })
        .expect("serialize pass season");
        match serde_json::from_slice::<Reply>(&host.post(&pass_req)).expect("decode pass season") {
            Reply::HudSummary {
                season, audio_cues, ..
            } => {
                assert_eq!(season, season_before + 1);
                assert!(!audio_cues.is_empty());
                assert_ne!(host.sim_hash(), hash_before);
            }
            other => panic!("expected HudSummary, got {other:?}"),
        }
    }
}
