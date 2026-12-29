//! Command dispatch handlers extracted from `host.rs`.

use std::sync::Arc;

use serde_json::Value;
use sim_api::{Command, Reply, U64Str, WireError};
use sim_core::PersonId;

use crate::actions::guards::{highest_open_modal, modal_blocker_code_msg};
use crate::actions::{ActionCtx, handle_wave3_command};
use crate::god_mode;
use crate::host::{SimHost, WIRE_PROTOCOL_VERSION};
use crate::host_frontend::merge_frontend_block;
use crate::lifecycle;
use crate::ticker::SeasonOutcome;
use crate::views::fight as v_fight;

#[path = "host_turn_verbs.rs"]
mod host_turn_verbs;

/// Maximum cached practice fight playbacks kept in `SimHost::practice_fights` (`RC5A-P3-01`).
const MAX_PRACTICE_FIGHTS: usize = 32;

impl SimHost {
    pub(crate) fn handle_command(&mut self, command: Command) -> Reply {
        match command {
            Command::Ping { nonce } => Reply::Pong {
                protocol: WIRE_PROTOCOL_VERSION.to_owned(),
                nonce,
                state_hash: U64Str::from_u64(self.state_hash()),
            },
            Command::PassSeason { observer_only } => {
                // RC14-5A-26 / RC16-5A-02: Non-detached observer peek (`observer_mode == true`
                // while `player_id` is still non-empty) must NEVER advance the world silently;
                // only truly detached Observer (`player_id.is_empty()`) steps in observer mode.
                let detached_observer = self.session.player_id.trim().is_empty();
                if !detached_observer {
                    if self.observer_mode {
                        return err(
                            "observer_peek_only",
                            "Observer peek on a living playthrough cannot advance time; detach to observer or return to mortal play.",
                        );
                    }
                    if observer_only {
                        return err(
                            "not_observer_mode",
                            "PassSeason observer_only requires observer mode.",
                        );
                    }
                    if let Some(refused) = self.check_embodied_mortal_ready() {
                        return refused;
                    }
                    if let Some(blocked) = self.pending_blocker_reply() {
                        return blocked;
                    }
                    // `mortal_pre_tick` scales passive cultivation by remaining `1.0 - season_time_used`.
                    let out = self.step_with_observer(false, "cultivate", None);
                    return self.outcome_to_season_report(out);
                }
                let out = self.step_with_observer(true, "cultivate", None);
                self.outcome_to_season_report(out)
            }
            Command::RunTurnVerb {
                verb,
                count,
                target_id,
                route_posture,
                travel_talismans,
                manual_material_ids,
                catalyst_id,
            } => {
                self.apply_turn_verb_travel_opts(
                    route_posture.as_deref(),
                    travel_talismans.as_deref(),
                );
                self.handle_run_turn_verb(
                    verb,
                    count,
                    target_id.as_deref(),
                    manual_material_ids.as_deref(),
                    catalyst_id.as_deref(),
                )
            }
            Command::SetFrontendBlock { frontend } | Command::UpdateFrontend { frontend } => {
                // ADR-0007: updating frontend preferences MUST NOT change sim_hash.
                self.session.frontend = merge_frontend_block(&frontend, &self.session.frontend);
                self.frontend =
                    crate::host_frontend::frontend_state_to_block(&self.session.frontend);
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
                playthrough_mode,
                birth_mode,
                tribulation_enabled,
                gender,
                fighter_preset,
                portrait_key,
                custom_talents,
                custom_purities,
                custom_variants,
            } => lifecycle::handle_new_game_with_opts(
                self,
                lifecycle::NewGameRequest {
                    seed: &seed,
                    name,
                    origin_id,
                    root_id,
                    observer_start,
                    storyteller_preset,
                    playthrough_mode,
                    birth_mode,
                    tribulation_enabled,
                    gender,
                    fighter_preset,
                    portrait_key,
                    custom_talents: custom_talents.map(|b| *b),
                    custom_purities: custom_purities.map(|b| *b),
                    custom_variants: custom_variants.map(|b| *b),
                },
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
                params,
            } => god_mode::handle_god_mode_op_full(
                self,
                &god_mode::GodModeArgs {
                    op: &op,
                    target_id: target_id.as_deref(),
                    secondary_id: secondary_id.as_deref(),
                    amount,
                    text: text.as_deref(),
                    flag,
                    params: params.as_ref(),
                },
            ),
            Command::RunStorySeed { seed_id, target_id } => {
                god_mode::handle_run_story_seed_full(self, &seed_id, target_id.as_deref())
            }
            Command::RollbackDivineCheckpoint => god_mode::handle_rollback_divine_checkpoint(self),
            Command::SaveDivineCheckpoint { label } => {
                god_mode::handle_save_divine_checkpoint(self, label)
            }
            Command::RollbackDivineCheckpointSlot { slot } => {
                god_mode::handle_rollback_divine_checkpoint_slot(self, slot)
            }
            Command::DeleteDivineCheckpointSlot { slot } => {
                god_mode::handle_delete_divine_checkpoint_slot(self, slot)
            }
            Command::ReplaySpectatorFight { replay_id } => {
                let reply = lifecycle::handle_replay_spectator_fight(self, &replay_id);
                if matches!(reply, Reply::FightPlayback(_)) {
                    crate::ticker::helpers_cycles::unlock_observer_milestone(
                        &mut self.db,
                        "spectated_duel",
                    );
                }
                reply
            }
            Command::AttemptBreakthrough {
                pill_item_id,
                use_talisman,
                burn_life,
                confirm_bare,
            } => self.handle_attempt_breakthrough(
                pill_item_id,
                use_talisman,
                burn_life,
                confirm_bare,
            ),
            Command::ChooseTribulationReward { reward_id } => {
                self.handle_choose_tribulation_reward(reward_id)
            }
            Command::AbodeOp {
                op,
                place_id,
                work_id,
                herb_id,
                plot_index,
                seasons,
            } => {
                if op.trim() == "open_abode" {
                    return self.run_open_abode_cmd(place_id.as_deref(), seasons.unwrap_or(0));
                }
                let is_formation_build = op.trim() == "formation_build";
                let is_build_work = op.trim() == "build_work";
                let reply = self.dispatch_domain_command(Command::AbodeOp {
                    op,
                    place_id,
                    work_id,
                    herb_id,
                    plot_index,
                    seasons,
                });
                // RC16-5A-07: permanent multi-season works advance their remaining seasons cleanly.
                if is_build_work
                    && let Reply::ActionAck {
                        action,
                        message,
                        audio_cues,
                        ..
                    } = reply
                {
                    let extra_s = self
                        .session
                        .player_id
                        .parse::<PersonId>()
                        .ok()
                        .and_then(|pid| self.db.people.get_mut(pid))
                        .and_then(|p| p.extras.shift_remove("pending_build_work_seasons"))
                        .and_then(|v| v.as_u64())
                        .unwrap_or(0);
                    for _ in 0..extra_s {
                        if self.session.life_over || self.pending_blocker_kind().is_some() {
                            break;
                        }
                        let _ = self.step_with_observer(false, "", None);
                    }
                    self.recompute_sim_hash();
                    return Reply::ActionAck {
                        action,
                        message,
                        state_hash: U64Str::from_u64(self.sim_hash()),
                        audio_cues,
                    };
                }
                // v1 `game_session.gd:6263`: formation_build advances 1 idle season on success.
                if is_formation_build
                    && let Reply::ActionAck {
                        action,
                        message,
                        audio_cues,
                        ..
                    } = reply
                {
                    if !self.session.life_over && self.pending_blocker_reply().is_none() {
                        let _ = self.step_with_observer(false, "", None);
                    }
                    self.recompute_sim_hash();
                    return Reply::ActionAck {
                        action,
                        message,
                        state_hash: U64Str::from_u64(self.sim_hash()),
                        audio_cues,
                    };
                }
                reply
            }
            Command::MeditateHeartDemon => {
                let reply = self.dispatch_domain_command(Command::MeditateHeartDemon);
                // v1 GS:2401: meditating spends an idle season (`""`, +0 tu_vi).
                if matches!(reply, Reply::ActionAck { .. })
                    && !self.session.life_over
                    && self.pending_blocker_kind().is_none()
                {
                    let _ = self.step_with_observer(false, "", None);
                    // RC15-5A-21: refresh the hash after the idle season.
                    self.recompute_sim_hash();
                    if let Reply::ActionAck {
                        action,
                        message,
                        audio_cues,
                        ..
                    } = reply
                    {
                        return Reply::ActionAck {
                            action,
                            message,
                            state_hash: U64Str::from_u64(self.sim_hash()),
                            audio_cues,
                        };
                    }
                }
                reply
            }
            Command::AttemptAscension => {
                let reply = self.dispatch_domain_command(Command::AttemptAscension);
                if let Reply::ActionAck {
                    action,
                    message,
                    audio_cues,
                    ..
                } = reply
                {
                    if self.pending_blocker_kind().is_none() {
                        self.fire_tribulation_end_if_completed();
                    }
                    self.recompute_sim_hash();
                    return Reply::ActionAck {
                        action,
                        message,
                        state_hash: U64Str::from_u64(self.sim_hash()),
                        audio_cues,
                    };
                }
                reply
            }
            Command::SetRetreatWakePrefs {
                wake_on_event,
                wake_on_season_cap,
                max_seasons,
                wake_quest_deadline,
                wake_heart_demon,
                wake_watched_auction,
                wake_upkeep_shortfall,
                wake_open_secret_realm,
                wake_ripe_herb,
            } => {
                let clamped = max_seasons.clamp(1, 200);
                self.dispatch_domain_command(Command::SetRetreatWakePrefs {
                    wake_on_event,
                    wake_on_season_cap,
                    max_seasons: clamped,
                    wake_quest_deadline,
                    wake_heart_demon,
                    wake_watched_auction,
                    wake_upkeep_shortfall,
                    wake_open_secret_realm,
                    wake_ripe_herb,
                })
            }
            Command::WorldMiscOp { ref op, .. }
                if matches!(op.trim(), "retire_peacefully" | "end_playthrough") =>
            {
                lifecycle::handle_end_playthrough(self, op.trim() == "retire_peacefully")
            }
            other => self.dispatch_with_focus_rollover(other),
        }
    }

    fn handle_attempt_breakthrough(
        &mut self,
        pill_item_id: Option<String>,
        use_talisman: bool,
        burn_life: Option<bool>,
        confirm_bare: Option<bool>,
    ) -> Reply {
        let reply = self.dispatch_domain_command(Command::AttemptBreakthrough {
            pill_item_id,
            use_talisman,
            burn_life,
            confirm_bare,
        });
        if let Reply::ActionAck {
            action,
            message,
            audio_cues,
            ..
        } = reply
        {
            let succeeded = message.starts_with("succeeded");
            let modal_open = self.pending_blocker_kind().is_some();
            if !self.session.life_over {
                if modal_open {
                    // Defer idle season + breakthrough/realm_enter hooks until reward modal closes.
                    if let Ok(pid) = self.session.player_id.parse::<PersonId>()
                        && let Some(p) = self.db.people.get_mut(pid)
                    {
                        p.extras.insert(
                            "pending_breakthrough_followup".to_owned(),
                            Value::String(
                                if succeeded { "succeeded" } else { "failed" }.to_owned(),
                            ),
                        );
                    }
                } else {
                    self.run_breakthrough_followup(succeeded);
                }
            }
            self.recompute_sim_hash();
            return Reply::ActionAck {
                action,
                message,
                state_hash: U64Str::from_u64(self.sim_hash()),
                audio_cues,
            };
        }
        reply
    }

    fn handle_choose_tribulation_reward(&mut self, reward_id: String) -> Reply {
        let reply = self.dispatch_domain_command(Command::ChooseTribulationReward { reward_id });
        if let Reply::ActionAck { action, message, audio_cues, .. } = reply {
            self.drain_pending_breakthrough_followup();
            self.recompute_sim_hash();
            return Reply::ActionAck {
                action,
                message,
                state_hash: U64Str::from_u64(self.sim_hash()),
                audio_cues,
            };
        }
        reply
    }

    fn drain_pending_breakthrough_followup(&mut self) {
        if self.session.life_over || self.pending_blocker_kind().is_some() {
            return;
        }
        let pending = self.session.player_id.parse::<PersonId>().ok()
            .and_then(|pid| self.db.people.get_mut(pid))
            .and_then(|p| p.extras.shift_remove("pending_breakthrough_followup"));
        if let Some(tag) = pending.as_ref().and_then(Value::as_str) {
            self.run_breakthrough_followup(tag == "succeeded");
        } else {
            self.drain_pending_breakthrough_hooks();
        }
    }

    fn run_breakthrough_followup(&mut self, succeeded: bool) {
        let mut hooks: Vec<Value> = Vec::new();
        if let Ok(pid) = self.session.player_id.parse::<PersonId>()
            && let Some(p) = self.db.people.get_mut(pid)
        {
            if p.extras.shift_remove("tribulation_completed").is_some() {
                hooks.push(Value::String("on_tribulation_end".to_owned()));
            }
            hooks.push(Value::String("on_breakthrough".to_owned()));
            if succeeded {
                hooks.push(Value::String("on_realm_enter".to_owned()));
            }
            p.extras.insert("pending_breakthrough_hooks".to_owned(), Value::Array(hooks));
        }
        let _ = self.step_with_observer(false, "", None);
        self.drain_pending_breakthrough_hooks();
    }

    fn drain_pending_breakthrough_hooks(&mut self) {
        while !self.session.life_over && self.pending_blocker_kind().is_none() {
            let next_hook = self.session.player_id.parse::<PersonId>().ok()
                .and_then(|pid| self.db.people.get_mut(pid))
                .and_then(|p| {
                    let mut arr = p.extras.get("pending_breakthrough_hooks")
                        .and_then(Value::as_array).cloned().unwrap_or_default();
                    if arr.is_empty() {
                        p.extras.shift_remove("pending_breakthrough_hooks");
                        return None;
                    }
                    let first = arr.remove(0);
                    if arr.is_empty() {
                        p.extras.shift_remove("pending_breakthrough_hooks");
                    } else {
                        p.extras.insert("pending_breakthrough_hooks".to_owned(), Value::Array(arr));
                    }
                    first.as_str().map(str::to_owned)
                });
            let Some(hook_id) = next_hook else { break };
            self.fire_player_hook(&hook_id, "");
        }
    }

    fn fire_tribulation_end_if_completed(&mut self) {
        let completed = self.session.player_id.parse::<PersonId>().ok()
            .and_then(|pid| self.db.people.get_mut(pid))
            .and_then(|p| p.extras.shift_remove("tribulation_completed")).is_some();
        if completed && !self.session.life_over {
            self.fire_player_hook("on_tribulation_end", "");
        }
    }

    pub(crate) fn fire_player_hook(&mut self, hook_id: &str, npc_id: &str) {
        if self.observer_mode || self.session.life_over {
            return;
        }
        let Ok(pid) = self.session.player_id.parse::<PersonId>() else {
            return;
        };
        let Some(ee) = self.ticker_rt.event_engine.as_mut() else {
            return;
        };
        let tctx = sim_world::TickCtx {
            year: self.year,
            season: self.season,
            abs_season: i64::from(self.year) * 4 + i64::from(self.season),
            seed: self.seed,
            player_id: Some(pid),
            observer_only: self.observer_mode,
            news: Vec::new(),
        };
        if sim_story::events::pulse::drain_player_hooks(
            &mut self.db,
            ee,
            pid,
            hook_id,
            npc_id,
            &tctx,
        )
        .is_some()
            && highest_open_modal(&self.session, &self.db).is_none()
            && let Some(ev) = sim_story::events::pulse::deliver_pending_event(&self.db)
        {
            self.session.pending_event = ev;
        }
    }

    pub(crate) fn dispatch_domain_command(&mut self, command: Command) -> Reply {
        let modal_closer = matches!(
            command,
            Command::WayApply { .. }
                | Command::ResolveEventChoice { .. }
                | Command::ChooseMercy { .. }
                | Command::CommitPerk { .. }
        );
        let is_succeed_life = matches!(command, Command::SucceedLife { .. });
        let post_hook: Option<(&'static str, String)> = match &command {
            Command::JoinSect { .. } => Some(("on_join_sect", String::new())),
            Command::LeaveSect { .. } => Some(("on_leave_sect", String::new())),
            Command::SectPromote { target_id }
                if target_id.is_none()
                    || target_id.as_deref() == Some(self.session.player_id.as_str()) =>
            {
                Some(("on_rank_change", String::new()))
            }
            Command::InteractNpc {
                target_id, verb, ..
            } if matches!(verb.as_str(), "greet" | "talk" | "chat") => {
                Some(("on_talk", target_id.clone()))
            }
            _ => None,
        };
        let needs_way_catalog = matches!(
            command,
            Command::WayGlimpse { .. }
                | Command::WayApply { .. }
                | Command::WayUnallocate { .. }
                | Command::UseItem { .. }
        );
        let gd_arc = self.game_data.clone();
        let cache_arc = Arc::clone(&self.graph_cache);
        let template_lib = self.ticker_rt.event_engine.as_ref().map(|e| &e.templates);
        let known_replay_ids: Vec<String> = self
            .practice_fights
            .keys()
            .cloned()
            .chain(self.last_fight.as_ref().map(|f| f.fight_id.clone()))
            .collect();
        let mut ctx = ActionCtx {
            year: self.year,
            season: self.season,
            seed: self.seed,
            locale: &self.settings.locale,
            rng: &mut self.rng,
            session: &mut self.session,
            db: &mut self.db,
            game_data: gd_arc.as_deref(),
            template_lib,
            dao_graph: cache_arc.dao_graph(),
            mastery_idx: cache_arc.mastery_index(),
            way_catalog: if needs_way_catalog {
                cache_arc.way_catalog()
            } else {
                cache_arc.way_catalog_if_loaded()
            },
            observer_mode: &mut self.observer_mode,
            storyteller_preset: &mut self.storyteller_preset,
            storyteller_overrides: &mut self.storyteller_overrides,
            watched_targets: &mut self.watched_targets,
            pinned_replays: &mut self.pinned_replays,
            active_diagram_preset: &mut self.active_diagram_preset,
            known_replay_ids,
            claims: Some(&mut self.ticker_rt.claims),
        };
        let mut reply = handle_wave3_command(command, &mut ctx);
        if self.session.pending_perk_offer.is_empty() || is_succeed_life {
            self.perk_offer_resumed_from_load = false;
        }
        let pending_fight_end = self
            .session
            .player_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| self.db.people.get_mut(pid))
            .and_then(|p| p.extras.shift_remove("pending_fight_end_hook"))
            .is_some();
        let pending_discover = self
            .session
            .player_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| self.db.people.get_mut(pid))
            .and_then(|p| p.extras.shift_remove("pending_discover_hook"))
            .is_some();
        if matches!(reply, Reply::ActionAck { .. }) {
            if is_succeed_life {
                self.frontend =
                    crate::host_frontend::frontend_state_to_block(&self.session.frontend);
            }
            if let Some((hook_id, npc_id)) = post_hook {
                self.fire_player_hook(hook_id, &npc_id);
            }
            if pending_discover && self.pending_blocker_kind().is_none() {
                self.fire_player_hook("on_discover", "");
            }
            if modal_closer {
                self.drain_pending_breakthrough_followup();
            }
        }
        if pending_fight_end && !self.session.life_over && self.pending_blocker_kind().is_none() {
            self.fire_player_hook("on_fight_end", "");
        }
        // RC5A-P1-13: Always recompute `sim_hash` even on `Reply::Error` (e.g. `lost_challenge`
        // mutating cooldown/vitality/standing) so `cached_sim_hash` can never go stale.
        self.recompute_sim_hash();
        if let Reply::ActionAck { state_hash, .. } = &mut reply {
            *state_hash = U64Str::from_u64(self.sim_hash());
        }
        reply
    }

    pub(crate) fn pending_blocker_kind(&self) -> Option<String> {
        self.pending_blocker().map(|(code, _)| code.to_owned())
    }

    /// Canonical blocker in v1 order (`IC-W16-M3-INT-01`, `RC16-5A-01`): delegates directly to
    /// [`highest_open_modal`] so `guards.rs`, `host_commands.rs`, and `views` never diverge.
    fn pending_blocker(&self) -> Option<(&'static str, &'static str)> {
        highest_open_modal(&self.session, &self.db).map(modal_blocker_code_msg)
    }

    pub(crate) fn pending_blocker_reply(&self) -> Option<Reply> {
        self.pending_blocker().map(|(code, msg)| err(code, msg))
    }

    /// Embodied-mortal liveness gate shared by `step` and `PassSeason` (`RC15-5A-10`): refuses
    /// `no_player` for a missing/invalid player record and `life_over` for an ended or dead life.
    pub(crate) fn check_embodied_mortal_ready(&self) -> Option<Reply> {
        if self.session.life_over || self.session.playthrough_status == "ended" {
            return Some(err("life_over", "Your life has ended."));
        }
        let person = self
            .session
            .player_id
            .trim()
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| self.db.people.get(pid));
        match person {
            None => Some(err("no_player", "No active embodied player character.")),
            Some(p) if !p.alive => Some(err("life_over", "Your life has ended.")),
            Some(_) => None,
        }
    }

    pub(crate) fn outcome_to_season_report(&self, out: SeasonOutcome) -> Reply {
        Reply::SeasonReport {
            year: out.year,
            season: out.season,
            rng_state: U64Str::from_u64(out.rng_state),
            state_hash: U64Str::from_u64(self.sim_hash()),
            money_gap: out.money_gap,
            blocker: out.blocker,
            highlights: out.highlights,
            audio_cues: out.audio_cues,
            observer_pause_events: out.observer_pause_events,
        }
    }

    fn handle_run_practice_fight(&mut self, opponent_id: Option<&str>, seed: &U64Str) -> Reply {
        if self.observer_mode {
            return err("observer_mode", "Action disabled while in observer mode.");
        }
        if let Some(refused) = self.check_embodied_mortal_ready() {
            return refused;
        }
        if let Some(blocked) = self.pending_blocker_reply() {
            return blocked;
        }
        let Ok(player_pid) = self.session.player_id.trim().parse::<PersonId>() else {
            return err("no_player", "No active embodied player character.");
        };
        if crate::host_graph_cache::player_has_blocking_multi_job(&self.db, player_pid) {
            return err(
                "multi_action_active",
                "Finish or cancel the active multi-season action before starting a practice fight.",
            );
        }
        let Some(gd) = self.game_data.as_deref() else {
            return err(
                "game_data_not_loaded",
                "RunPracticeFight requires loaded GameData",
            );
        };
        let Ok(seed_u64) = seed.to_u64() else {
            return err(
                "invalid_seed",
                format!("Invalid practice fight seed '{}'.", seed.0),
            );
        };
        let (clean_opp, opp_needs_ways) =
            match crate::host_graph_cache::validate_practice_opponent(opponent_id, player_pid, &self.db)
            {
                Ok(v) => v,
                Err((code, msg)) => return err(code, msg),
            };
        let load_ways = opp_needs_ways
            || self
                .db
                .people
                .get(player_pid)
                .is_some_and(|p| p.way_nodes_open.is_some());
        let graphs = self
            .graph_cache
            .compile_graphs(load_ways, Some(self.beasts_cache.get_or_build(&self.db)));
        let fight_id = format!("practice_{}", self.next_fight_seq);
        match v_fight::run_live_practice_fight_with_graphs(
            fight_id.clone(),
            clean_opp,
            seed_u64,
            &self.session,
            &self.db,
            gd,
            graphs,
        ) {
            Ok(playback) => {
                self.next_fight_seq = self.next_fight_seq.saturating_add(1);
                while self.practice_fights.len() >= MAX_PRACTICE_FIGHTS {
                    let Some(oldest) = self.practice_fights.keys().next().cloned() else {
                        break;
                    };
                    let _ = self.practice_fights.shift_remove(&oldest);
                }
                self.practice_fights.insert(fight_id, playback.clone());
                self.last_fight = Some(playback.clone());
                Reply::FightPlayback(playback)
            }
            Err(msg) => err("fight_failed", msg),
        }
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
