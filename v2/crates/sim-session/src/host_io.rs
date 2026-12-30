//! Save/load, Godot JSON import, and game-data loading helpers extracted from `host_commands.rs`.

use std::collections::BTreeMap;
use std::sync::Arc;

use sim_api::{Reply, WireError};
use sim_core::GodotPcg32;
use sim_data::{GameData, MemoryAssetSource};

use crate::host::SimHost;
use crate::host_frontend::merge_frontend_block;
use crate::save::{SaveMeta, decode_base64, encode_base64};
use crate::save_world::{WorldSaveInput, decode_world_ttd2, encode_world_ttd2};

pub(crate) use sim_state::parse_godot_u64;

/// Loads EN/`zh_CN` dialogue overlays from `source` and merges non-empty tables without wiping
/// already-loaded overlays when `source` lacks `l10n/{en,zh_CN}/npc_dialogue_lines.json`.
pub(crate) fn load_and_merge_dialogue_overlays(
    source: &dyn sim_data::AssetSource,
) -> Result<(), String> {
    let mut loader = sim_data::L10nOverlayLoader::new();
    let overlays =
        sim_rules::text::DialogueOverlays::load(source, &mut loader).map_err(|e| e.to_string())?;
    attach_non_empty_dialogue_overlays(overlays);
    Ok(())
}

/// Merges non-empty sides of `overlays` into the shared story dialogue cache.
pub(crate) fn attach_non_empty_dialogue_overlays(overlays: sim_rules::text::DialogueOverlays) {
    if overlays.en.is_none() && overlays.zh_cn.is_none() {
        return;
    }
    let existing = sim_story::data_cache::get_dialogue_overlays();
    let mut merged = (*existing).clone();
    if overlays.en.is_some() {
        merged.en = overlays.en;
        merged.en_meta = overlays.en_meta;
    }
    if overlays.zh_cn.is_some() {
        merged.zh_cn = overlays.zh_cn;
        merged.zh_meta = overlays.zh_meta;
    }
    sim_story::data_cache::install_dialogue_overlays(merged);
}

impl SimHost {
    /// Imports a Godot v3 JSON save directly from bytes into this host.
    ///
    /// # Errors
    /// Returns an error message if parsing or importing fails.
    pub fn import_godot_json_bytes(
        &mut self,
        bytes: &[u8],
    ) -> Result<sim_api::WorldSummaryView, String> {
        let imported = sim_state::import_godot_json_save(bytes).map_err(|e| e.to_string())?;
        let seed = parse_godot_u64(&imported.session.seed)
            .or_else(|| parse_godot_u64(&imported.session.rng_seed))
            .unwrap_or(self.seed);
        let default_inc = GodotPcg32::from_seed(0).inc();
        let rng = parse_godot_u64(&imported.session.rng_state).map_or_else(
            || GodotPcg32::from_seed(seed),
            |s| GodotPcg32::from_raw(s, default_inc),
        );
        self.reset_transient_host_state();
        self.seed = seed;
        self.year = i32::try_from(imported.session.year).unwrap_or(0);
        self.season = u32::try_from(imported.session.season.max(0)).unwrap_or(0);
        self.rng = rng;
        self.frontend = crate::host_frontend::frontend_state_to_block(&imported.session.frontend);
        self.session = imported.session;
        self.session.seed = seed.to_string();
        self.session.rng_state = self.rng.state().to_string();
        crate::god_mode::strip_checkpoint_token(&mut self.session);
        self.db = imported.db;
        self.post_load_normalize();
        Ok(self.world_summary())
    }

    /// Decodes and restores a raw binary `TTD2` world archive directly without base64 overhead.
    ///
    /// # Errors
    /// Returns an error message if verification or decoding fails.
    pub fn load_ttd2_bytes(&mut self, archive: &[u8]) -> Result<sim_api::WorldSummaryView, String> {
        let (_meta, loaded) = decode_world_ttd2(archive).map_err(|e| e.to_string())?;

        self.reset_transient_host_state();
        let default_inc = GodotPcg32::from_seed(0).inc();
        self.year = loaded.year;
        self.season = loaded.season;
        self.seed = loaded.seed;
        self.rng = GodotPcg32::from_raw(loaded.rng_state, default_inc);
        self.frontend = loaded.frontend;
        self.session = loaded.session;
        self.session.year = i64::from(loaded.year);
        self.session.season = i64::from(loaded.season);
        self.session.seed = loaded.seed.to_string();
        self.session.rng_state = loaded.rng_state.to_string();
        self.session.frontend = merge_frontend_block(&self.frontend, &self.session.frontend);
        self.frontend = crate::host_frontend::frontend_state_to_block(&self.session.frontend);
        crate::god_mode::strip_checkpoint_token(&mut self.session);
        self.db = loaded.db;
        self.post_load_normalize();

        Ok(self.world_summary())
    }

    /// Shared post-load normalization for both `import_godot_json_bytes` and `load_ttd2_bytes`
    /// (`RC5A-P0-12` `share_host_graphs`, `RC5A-P1-04` observer/shell pending-event hygiene,
    /// `RC5A-P1-21` observer watchlist hydration, and `seed_investment` parity).
    pub(crate) fn post_load_normalize(&mut self) {
        self.restore_persisted_host_fields();
        self.ticker_rt
            .share_host_cache(std::sync::Arc::clone(&self.graph_cache));
        self.sync_storyteller_and_observer_from_loaded();
        // RC14-5A-23 (`IC-W14-M1-03`): Hydrate ActorClaims, pending ratings batch, and GameData caches.
        self.ticker_rt
            .hydrate_after_load(&self.db, &self.session, self.game_data.as_deref());
        if let Some(gd) = self.game_data.as_deref() {
            let sect_cfg = sim_world::sects::economy::SectEconomyConfig::from_game_data(gd);
            sim_world::sects::economy::seed_investment(&sect_cfg, &mut self.db);
        }
        if let Some(pid) = crate::actions::parse_person_id(&self.session.player_id) {
            // RC16-5A-07: hydrate `abode_work_levels`/`abode_works` from v1 `place.qi["layer1"]`.
            crate::actions::abode_beasts::sync_person_home_works(&mut self.db, pid);
        }
        if !crate::actions::story::has_real_pending_event(&self.session.pending_event) {
            self.session.pending_event = serde_json::Value::Null;
        }
        let is_observer_or_ended =
            self.observer_mode || self.session.player_id.is_empty() || self.session.life_over;
        if is_observer_or_ended {
            // Never leak a queued world pending_event onto an observer or detached save.
            if self.observer_mode || self.session.player_id.is_empty() {
                self.session.pending_event = serde_json::Value::Null;
            }
        } else if crate::actions::guards::highest_open_modal(&self.session, &self.db).is_none()
            && let Some(ev) = sim_story::events::pulse::deliver_pending_event(&self.db)
            && crate::actions::story::has_real_pending_event(&ev)
        {
            self.session.pending_event = ev;
        }
        self.perk_offer_resumed_from_load = !self.session.pending_perk_offer.is_empty();
        self.recompute_sim_hash();
    }

    pub(crate) fn handle_load_game_data_files(&mut self, files: BTreeMap<String, String>) -> Reply {
        let mut src = MemoryAssetSource::new();
        for (path, text) in files {
            src.insert(path, text.into_bytes());
        }
        match GameData::load(&src) {
            Ok(data) => {
                if let Err(e) = load_and_merge_dialogue_overlays(&src) {
                    return io_err("data_load_failed", e);
                }
                let count = data.active_file_count();
                self.attach_game_data(Arc::new(data));
                Reply::ActionAck {
                    action: "load_game_data_files".to_owned(),
                    message: format!("loaded {count} JSON stem(s)"),
                    state_hash: sim_api::U64Str::from_u64(self.sim_hash()),
                    audio_cues: Vec::new(),
                    craft_outcome: None,
                }
            }
            Err(e) => io_err("data_load_failed", e.to_string()),
        }
    }

    /// Encodes live host state into a verified binary `TTD2` archive plus its header `raw_len`.
    ///
    /// Shared by `Command::SaveSnapshot` and `Command::SaveToSlot` (`T-126`) so both paths
    /// synchronize persisted host fields, normalize absent `pending_event` to `{}`, and strip
    /// `__divine_*` checkpoint keys while leaving live `SessionState` and `sim_hash()` invariant.
    pub(crate) fn encode_ttd2_snapshot(&mut self, label: String) -> Result<(Vec<u8>, u32), String> {
        self.sync_persisted_host_fields();
        let meta = SaveMeta {
            schema_version: 1,
            year: self.year,
            season: self.season,
            seed: self.seed.to_string(),
            label,
        };
        // RC15-5B-37: persist "no pending event" as the v1 `{}` shape (`y200_prestate.json`),
        // preserving the exact pre-save `pending_event` value so `sim_hash()` stays invariant (`RC-W4R6-06`).
        let no_event = !crate::actions::story::has_real_pending_event(&self.session.pending_event);
        let prev_pending_event = no_event
            .then(|| std::mem::replace(&mut self.session.pending_event, serde_json::json!({})));
        // A#9: strip `__divine_*` keys during TTD2 serialization while preserving live checkpoints.
        let saved_cp_keys = crate::god_mode::take_divine_checkpoint_keys(&mut self.session);
        let input = WorldSaveInput {
            year: self.year,
            season: self.season,
            seed: self.seed,
            rng_state: self.rng.state(),
            frontend: &self.frontend,
            session: &self.session,
            db: &self.db,
        };
        let encoded = encode_world_ttd2(&meta, &input);
        crate::god_mode::restore_divine_checkpoint_keys(&mut self.session, saved_cp_keys);
        if let Some(prev) = prev_pending_event {
            self.session.pending_event = prev;
        }
        let archive = encoded.map_err(|e| e.to_string())?;
        let raw_len = if archive.len() >= 14 {
            u32::from_le_bytes([archive[10], archive[11], archive[12], archive[13]])
        } else {
            0
        };
        Ok((archive, raw_len))
    }

    pub(crate) fn handle_save_snapshot(&mut self) -> Reply {
        let label = format!("Year {} Season {}", self.year, self.season);
        match self.encode_ttd2_snapshot(label) {
            Ok((archive, raw_len)) => Reply::SaveSnapshot {
                ttd2_base64: encode_base64(&archive),
                raw_len,
            },
            Err(e) => io_err("save_failed", e),
        }
    }

    pub(crate) fn handle_import_godot_json(&mut self, json: &str) -> Reply {
        match self.import_godot_json_bytes(json.as_bytes()) {
            Ok(summary) => Reply::WorldSummary(summary),
            Err(msg) => io_err("import_failed", msg),
        }
    }

    pub(crate) fn handle_load_ttd2(&mut self, base64_bytes: &str) -> Reply {
        let archive = match decode_base64(base64_bytes) {
            Ok(bytes) => bytes,
            Err(e) => return io_err("load_failed", e.to_string()),
        };
        match self.load_ttd2_bytes(&archive) {
            Ok(summary) => Reply::WorldSummary(summary),
            Err(msg) => io_err("load_failed", msg),
        }
    }
}

fn io_err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}
