//! Command dispatch handlers extracted from `host.rs` to keep `host.rs <= 700` non-test LOC.

use std::collections::BTreeMap;
use std::sync::Arc;

use sim_api::{Command, Reply, TurnVerb, U64Str, WireError};
use sim_core::{GodotPcg32, PersonId, PlaceId};
use sim_data::{GameData, MemoryAssetSource};
use sim_state::{import_godot_json_save, parse_prefixed_id};

use crate::ticker::turn_verbs::{
    exec_draw_talisman_turn_verb, exec_explore_turn_verb, exec_mission_turn_verb,
    player_has_active_travel, player_has_ripe_herb, start_travel_turn_verb,
};

use crate::actions::{ActionCtx, handle_wave3_command};
use crate::god_mode;
use crate::host::{SimHost, WIRE_PROTOCOL_VERSION};
use crate::host_frontend::{frontend_block_to_state, frontend_state_to_block};
use crate::lifecycle;
use crate::save::{SaveMeta, decode_base64, encode_base64};
use crate::save_world::{WorldSaveInput, decode_world_ttd2, encode_world_ttd2};
use crate::ticker::SeasonOutcome;
use crate::views::fight as v_fight;

impl SimHost {
    pub(crate) fn handle_command(&mut self, command: Command) -> Reply {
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
            Command::NewGame {
                seed,
                name,
                origin_id,
                root_id,
                observer_start,
                storyteller_preset,
            } => lifecycle::handle_new_game(
                self,
                &seed,
                name,
                origin_id,
                root_id,
                observer_start,
                storyteller_preset,
            ),
            Command::SaveToSlot { slot_id, label } => {
                lifecycle::handle_save_to_slot(self, &slot_id, &label)
            }
            Command::LoadFromSlot { slot_id } => lifecycle::handle_load_from_slot(&slot_id),
            Command::DeleteSaveSlot { slot_id } => {
                lifecycle::handle_delete_save_slot(self, &slot_id)
            }
            Command::EndPlaythrough { retire_peacefully } => {
                lifecycle::handle_end_playthrough(self, retire_peacefully)
            }
            Command::PossessNpc { person_id } => lifecycle::handle_possess_npc(self, &person_id),
            Command::EnableSandboxMode => lifecycle::handle_enable_sandbox_mode(self),
            Command::FinalizeSandboxDeath => lifecycle::handle_finalize_sandbox_death(self),
            Command::GodModeOp {
                op,
                target_id,
                secondary_id,
                amount,
                text,
                flag,
            } => god_mode::handle_god_mode_op_full(
                self,
                &god_mode::GodModeArgs {
                    op: &op,
                    target_id: target_id.as_deref(),
                    secondary_id: secondary_id.as_deref(),
                    amount,
                    text: text.as_deref(),
                    flag,
                },
            ),
            Command::RunStorySeed { seed_id, target_id } => {
                god_mode::handle_run_story_seed_full(self, &seed_id, target_id.as_deref())
            }
            Command::RollbackDivineCheckpoint => god_mode::handle_rollback_divine_checkpoint(self),
            Command::ReplaySpectatorFight { replay_id } => {
                lifecycle::handle_replay_spectator_fight(self, &replay_id)
            }
            other => self.dispatch_domain_command(other),
        }
    }

    fn dispatch_domain_command(&mut self, command: Command) -> Reply {
        let gd_arc = self.game_data.clone();
        let dao_arc = self.cached_dao_graph.clone();
        let mi_arc = self.cached_mastery_index.clone();
        let way_arc = self.cached_way_catalog.clone();
        let mut ctx = ActionCtx {
            year: self.year,
            season: self.season,
            seed: self.seed,
            locale: &self.settings.locale,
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
        let mut reply = handle_wave3_command(command, &mut ctx);
        if matches!(reply, Reply::ActionAck { .. }) {
            self.recompute_sim_hash();
            if let Reply::ActionAck { state_hash, .. } = &mut reply {
                *state_hash = U64Str::from_u64(self.sim_hash());
            }
        }
        reply
    }

    fn handle_run_turn_verb(
        &mut self,
        verb: TurnVerb,
        count: u32,
        target_id: Option<&str>,
    ) -> Reply {
        if !self.session.pending_event.is_null() {
            return err("event_waiting", "event_waiting");
        }
        let mut max_steps = count.clamp(1, 400);
        let mode = match verb {
            TurnVerb::Cultivate => "cultivate",
            TurnVerb::ClosedDoor => "closed_door",
            TurnVerb::Explore => {
                exec_explore_turn_verb(self);
                "explore"
            }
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
                    return err("no_sect", "No work here: go to your sect's headquarters.");
                }
                exec_mission_turn_verb(self);
                "mission"
            }
            TurnVerb::Travel => {
                let Some(dest) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return err("invalid_place", "Travel requires target_id.");
                };
                let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", dest) else {
                    return err("invalid_place", format!("No place '{dest}'."));
                };
                if self.db.places.get(pl_id).is_none() {
                    return err("invalid_place", format!("No place '{dest}'."));
                }
                max_steps = max_steps.max(start_travel_turn_verb(self, pl_id).min(12));
                "travel"
            }
            TurnVerb::DrawTalisman => {
                let Some(tpl) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return err("unknown_talisman", "unknown talisman ''");
                };
                if let Err((code, msg)) = exec_draw_talisman_turn_verb(self, tpl) {
                    return err(code, msg);
                }
                "draw_talisman"
            }
            TurnVerb::RetreatUntilRipe => {
                let Some(recipe) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return err("unknown_recipe", "unknown_recipe");
                };
                let valid = !recipe.starts_with("__")
                    && self.game_data.as_ref().is_some_and(|gd| {
                        gd.combat_items.get_by_key(recipe).is_some()
                            || gd.items_recipes.recipes.get_by_key(recipe).is_some()
                            || gd.items_herbs.herbs.get_by_key(recipe).is_some()
                    });
                if !valid {
                    return err("unknown_recipe", "unknown_recipe");
                }
                let cap = self
                    .session
                    .player_id
                    .parse::<PersonId>()
                    .ok()
                    .and_then(|pid| self.db.people.get(pid))
                    .and_then(|p| p.extras.get(&"retreat_max_seasons".to_owned()))
                    .and_then(serde_json::Value::as_u64)
                    .map_or(40, |v| (v as u32).clamp(1, 200));
                max_steps = max_steps.max(cap);
                "closed_door"
            }
        };

        let mut last = self.step_with_observer(false, mode, None);
        for _ in 1..max_steps {
            if last.blocker.is_some() || last.died {
                break;
            }
            if matches!(verb, TurnVerb::RetreatUntilRipe) && player_has_ripe_herb(self) {
                break;
            }
            if matches!(verb, TurnVerb::Travel) && !player_has_active_travel(self) {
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
            Err(e) => err("data_load_failed", e.to_string()),
        }
    }

    fn handle_run_practice_fight(&mut self, opponent_id: Option<&str>, seed: &U64Str) -> Reply {
        let Some(gd) = self.game_data.as_deref() else {
            return err(
                "game_data_not_loaded",
                "RunPracticeFight requires loaded GameData",
            );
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
            Err(msg) => err("fight_failed", msg),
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
            Err(e) => err("save_failed", e.to_string()),
        }
    }

    fn handle_import_godot_json(&mut self, json: &str) -> Reply {
        let imported = match import_godot_json_save(json.as_bytes()) {
            Ok(data) => data,
            Err(e) => return err("import_failed", e.to_string()),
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
            Err(e) => return err("load_failed", e.to_string()),
        };
        let (_meta, loaded) = match decode_world_ttd2(&archive) {
            Ok(res) => res,
            Err(e) => return err("load_failed", e.to_string()),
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
}

fn err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}
