//! Command dispatch handlers extracted from `host.rs`.

use std::sync::Arc;

use serde_json::Value;
use sim_api::{Command, Reply, U64Str, WireError};
use sim_core::PersonId;

use crate::actions::abode_beasts::ABODE_TRIP_KEY;
use crate::actions::story::has_real_pending_event;
use crate::actions::{ActionCtx, handle_wave3_command, has_pending_value};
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
                // RC14-5A-26: Never allow an embodied mortal session to bypass aging/blockers
                // via `observer_only: true`.
                let embodied_mortal = !self.observer_mode && !self.session.player_id.is_empty();
                if observer_only && embodied_mortal {
                    return err(
                        "not_observer_mode",
                        "PassSeason observer_only requires observer mode.",
                    );
                }
                let eff_observer = !embodied_mortal;
                if !eff_observer {
                    if let Some(refused) = self.check_embodied_mortal_ready() {
                        return refused;
                    }
                    if let Some(blocked) = self.pending_blocker_reply() {
                        return blocked;
                    }
                }
                // `mortal_pre_tick` scales passive cultivation by remaining `1.0 - season_time_used`.
                let out = self.step_with_observer(eff_observer, "cultivate", None);
                self.outcome_to_season_report(out)
            }
            Command::RunTurnVerb {
                verb,
                count,
                target_id,
            } => self.handle_run_turn_verb(verb, count, target_id.as_deref()),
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
            Command::AttemptBreakthrough {
                pill_item_id,
                use_talisman,
                burn_life,
            } => self.handle_attempt_breakthrough(pill_item_id, use_talisman, burn_life),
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
                let is_formation_build = op.trim() == "formation_build";
                let is_open_abode = op.trim() == "open_abode";
                let reply = self.dispatch_domain_command(Command::AbodeOp {
                    op,
                    place_id,
                    work_id,
                    herb_id,
                    plot_index,
                    seasons,
                });
                if is_open_abode && matches!(reply, Reply::ActionAck { .. }) {
                    return self.pass_abode_trip(reply);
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
            } => {
                let clamped = max_seasons.clamp(1, 200);
                self.dispatch_domain_command(Command::SetRetreatWakePrefs {
                    wake_on_event,
                    wake_on_season_cap,
                    max_seasons: clamped,
                })
            }
            Command::WorldMiscOp { ref op, .. }
                if matches!(op.trim(), "retire_peacefully" | "end_playthrough") =>
            {
                let retire = op.trim() == "retire_peacefully";
                if retire && self.observer_mode {
                    return err("observer_mode", "Action disabled while in observer mode.");
                }
                let reply = crate::lifecycle::handle_end_playthrough(self, retire);
                if matches!(reply, Reply::ActionAck { .. }) {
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
            other => self.dispatch_domain_command(other),
        }
    }

    fn handle_attempt_breakthrough(
        &mut self,
        pill_item_id: Option<String>,
        use_talisman: bool,
        burn_life: Option<bool>,
    ) -> Reply {
        let reply = self.dispatch_domain_command(Command::AttemptBreakthrough {
            pill_item_id,
            use_talisman,
            burn_life,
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
        if let Reply::ActionAck {
            action,
            message,
            audio_cues,
            ..
        } = reply
        {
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

    /// Drains any deferred post-breakthrough idle season & story hooks once all modal blockers
    /// have cleared (`RC5A-P1-02`: prevents `"way"` tribulation rewards from orphaning followup).
    fn drain_pending_breakthrough_followup(&mut self) {
        if self.session.life_over || self.pending_blocker_kind().is_some() {
            return;
        }
        let pending = self
            .session
            .player_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| self.db.people.get_mut(pid))
            .and_then(|p| p.extras.shift_remove("pending_breakthrough_followup"));
        if let Some(tag) = pending.as_ref().and_then(Value::as_str) {
            self.run_breakthrough_followup(tag == "succeeded");
        }
    }

    fn run_breakthrough_followup(&mut self, succeeded: bool) {
        let _ = self.step_with_observer(false, "", None);
        if !self.session.life_over && self.pending_blocker_kind().is_none() {
            self.fire_tribulation_end_if_completed();
            self.fire_player_hook("on_breakthrough", "");
            if succeeded {
                self.fire_player_hook("on_realm_enter", "");
            }
        }
    }

    /// Raises `on_tribulation_end` once per completed, survived tribulation run (`RC15-5A-53`);
    /// `turn_cult_trib` stamps the one-shot `tribulation_completed` marker on the player.
    fn fire_tribulation_end_if_completed(&mut self) {
        let completed = self
            .session
            .player_id
            .parse::<PersonId>()
            .ok()
            .and_then(|pid| self.db.people.get_mut(pid))
            .and_then(|p| p.extras.shift_remove("tribulation_completed"))
            .is_some();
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
            && !has_real_pending_event(&self.session.pending_event)
            && let Some(ev) = sim_story::events::pulse::deliver_pending_event(&self.db)
        {
            self.session.pending_event = ev;
        }
    }

    fn dispatch_domain_command(&mut self, command: Command) -> Reply {
        let modal_closer = matches!(
            command,
            Command::WayApply { .. }
                | Command::ResolveEventChoice { .. }
                | Command::ChooseMercy { .. }
                | Command::CommitPerk { .. }
        );
        let post_hook: Option<(&'static str, String)> = match &command {
            Command::JoinSect { .. } => Some(("on_join_sect", String::new())),
            Command::CraftAction { action, .. } if action == "craft" => {
                Some(("on_craft", String::new()))
            }
            Command::MarketTrade { .. } => Some(("on_market_trade", String::new())),
            Command::InteractNpc {
                target_id, verb, ..
            } if matches!(verb.as_str(), "greet" | "talk" | "chat") => {
                Some(("on_greet", target_id.clone()))
            }
            _ => None,
        };
        if matches!(
            command,
            Command::WayGlimpse { .. }
                | Command::WayApply { .. }
                | Command::WayUnallocate { .. }
                | Command::UseItem { .. }
        ) && self.cached_way_catalog.is_none()
            && let Some(gd) = self.game_data.as_deref()
            && !gd.dao_ways.is_empty()
        {
            self.cached_way_catalog = Some(Arc::new(
                sim_rules::dao::way::DaoWayCatalog::from_game_data_unchecked(gd),
            ));
        }
        let gd_arc = self.game_data.clone();
        let dao_arc = self.cached_dao_graph.clone();
        let mi_arc = self.cached_mastery_index.clone();
        let way_arc = self.cached_way_catalog.clone();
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
            dao_graph: dao_arc.as_deref(),
            mastery_idx: mi_arc.as_deref(),
            way_catalog: way_arc.as_deref(),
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
        if matches!(reply, Reply::ActionAck { .. }) {
            if let Some((hook_id, npc_id)) = post_hook {
                self.fire_player_hook(hook_id, &npc_id);
            }
            if modal_closer {
                self.drain_pending_breakthrough_followup();
            }
        }
        // RC5A-P1-13: Always recompute `sim_hash` even on `Reply::Error` (e.g. `lost_challenge`
        // mutating cooldown/vitality/standing) so `cached_sim_hash` can never go stale.
        self.recompute_sim_hash();
        if let Reply::ActionAck { state_hash, .. } = &mut reply {
            *state_hash = U64Str::from_u64(self.sim_hash());
        }
        reply
    }

    /// RC15-5A-28: passes the travel seasons of a successful `open_abode`, then books the season's
    /// digging work. Death or a pending decision on the road ends the passing early.
    fn pass_abode_trip(&mut self, reply: Reply) -> Reply {
        let Ok(pid) = self.session.player_id.parse::<PersonId>() else {
            return reply;
        };
        let trip = self
            .db
            .people
            .get_mut(pid)
            .and_then(|p| p.extras.shift_remove(ABODE_TRIP_KEY))
            .and_then(|v| v.as_u64())
            .unwrap_or(0);
        for _ in 0..trip {
            if self.session.life_over || self.pending_blocker_kind().is_some() {
                break;
            }
            let _ = self.step_with_observer(false, "", None);
        }
        if !self.session.life_over && self.session.player_id == pid.to_string() {
            self.session.season_time_used = 1.0;
            if let Some(p) = self.db.people.get_mut(pid) {
                p.season_time_used = Some(1.0);
            }
        }
        self.recompute_sim_hash();
        match reply {
            Reply::ActionAck {
                action,
                message,
                audio_cues,
                ..
            } => Reply::ActionAck {
                action,
                message,
                state_hash: U64Str::from_u64(self.sim_hash()),
                audio_cues,
            },
            other => other,
        }
    }

    pub(crate) fn pending_blocker_kind(&self) -> Option<String> {
        self.pending_blocker().map(|(code, _)| code.to_owned())
    }

    /// Canonical blocker in v1 order `[life_over, perk_pick_waiting, way_glimpse_waiting,
    /// tribulation_reward_waiting, event_waiting, mercy_waiting]` (`RC15-5A-60`): the single source
    /// for both [`Self::pending_blocker_kind`] and [`Self::pending_blocker_reply`].
    fn pending_blocker(&self) -> Option<(&'static str, &'static str)> {
        let s = &self.session;
        if s.life_over {
            Some(("life_over", "Your life has ended."))
        } else if !s.pending_perk_offer.is_empty() {
            Some(("perk_pick_waiting", "Claim your pending perk first."))
        } else if has_pending_value(&s.pending_way_glimpse) {
            Some((
                "way_glimpse_waiting",
                "Resolve your pending Way glimpse first.",
            ))
        } else if has_pending_value(&s.pending_tribulation_reward) {
            Some((
                "tribulation_reward_waiting",
                "Claim your tribulation reward first.",
            ))
        } else if has_real_pending_event(&s.pending_event) {
            Some(("event_waiting", "event_waiting"))
        } else if has_pending_value(&s.pending_mercy) {
            Some(("mercy_waiting", "Choose mercy outcome first."))
        } else {
            None
        }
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
                // RC5A-P3-01: Bound `practice_fights` cache to prevent unbounded growth.
                while self.practice_fights.len() >= MAX_PRACTICE_FIGHTS {
                    let oldest = self.practice_fights.keys().next().cloned();
                    let Some(oldest) = oldest else {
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
