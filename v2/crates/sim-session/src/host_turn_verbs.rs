//! Multi-season `Command::RunTurnVerb` execution extracted from `host_commands.rs`.

use serde_json::Value;
use sim_api::{Reply, TurnVerb};
use sim_core::{PersonId, PlaceId};
use sim_state::parse_prefixed_id;

use crate::host::SimHost;
use crate::ticker::turn_verbs::{
    evaluate_wake_stop_reason, exec_draw_talisman_turn_verb, exec_explore_lead_verb,
    exec_mission_contract_verb, player_has_active_travel, player_has_ripe_herb,
    start_travel_turn_verb,
};

#[path = "host_turn_verbs_digest.rs"]
mod host_turn_verbs_digest;
#[path = "host_turn_verbs_receipt.rs"]
mod host_turn_verbs_receipt;
#[path = "host_turn_verbs_rollover.rs"]
mod host_turn_verbs_rollover;
use host_turn_verbs_digest::SeclusionTracker;
use host_turn_verbs_receipt::{
    current_year_mission_count, exec_sectless_bounty_mission_with_mult, mission_max_per_year,
    verb_err,
};

impl SimHost {
    pub(crate) fn handle_run_turn_verb(
        &mut self,
        verb: TurnVerb,
        count: u32,
        target_id: Option<&str>,
        manual_material_ids: Option<&[String]>,
        catalyst_id: Option<&str>,
    ) -> Reply {
        // RC16-5A-01 (`IC-W16-M3-INT-01`): canonical precedence `observer_mode` / `life_over` /
        // `highest_open_modal` (no early `pending_event` bypass ahead of death/observer/perks).
        if self.observer_mode {
            return verb_err(
                "observer_mode",
                "Turn verbs are disabled while in observer mode.",
            );
        }
        if let Some(blocked) = self.pending_blocker_reply() {
            return blocked;
        }
        let Ok(player_pid) = self.session.player_id.parse::<PersonId>() else {
            return verb_err("no_player", "No active embodied player character.");
        };
        let Some(mut player_snap) = self.db.people.get(player_pid).cloned() else {
            return verb_err("no_player", "No active embodied player character.");
        };
        if !player_snap.alive {
            return verb_err("life_over", "Your life has ended.");
        }
        // RC5A-P1-01 / T-050: Reject full-season turn verbs when season time has already been
        // spent unless the player explicitly opted in to Roll into Next Season.
        let mut rolled_to: Option<(i32, u32)> = None;
        let mut rollover_tracker: Option<SeclusionTracker> = None;
        if !matches!(verb, TurnVerb::Cultivate) {
            let spent = player_snap
                .season_time_used
                .unwrap_or(self.session.season_time_used);
            let opt_in =
                crate::actions::turn_cult::focus_rollover_opted_in(&self.session, &player_snap);
            match crate::actions::turn_cult::evaluate_focus_rollover(spent, 1.0, opt_in) {
                crate::actions::turn_cult::FocusBudgetDecision::Fits { .. } => {}
                crate::actions::turn_cult::FocusBudgetDecision::Refuse { .. } => {
                    return verb_err(
                        "season_spent",
                        "Not enough season time remaining this season; pass the season first.",
                    );
                }
                crate::actions::turn_cult::FocusBudgetDecision::RollNextSeason { .. } => {
                    if let Err((code, msg)) = self.preflight_turn_verb_for_rollover(
                        verb,
                        player_pid,
                        &player_snap,
                        target_id,
                        manual_material_ids,
                        catalyst_id,
                    ) {
                        return verb_err(code, msg);
                    }
                    match host_turn_verbs_rollover::step_focus_rollover_with_digest(
                        self, verb, player_pid, target_id,
                    ) {
                        Ok((trk, stamp)) => {
                            rollover_tracker = Some(trk);
                            rolled_to = Some(stamp);
                        }
                        Err(early) => return *early,
                    }
                    let Some(refreshed) = self.db.people.get(player_pid).cloned() else {
                        return host_turn_verbs_rollover::annotate_rollover_err(
                            verb_err("no_player", "No active embodied player character."),
                            rolled_to,
                        );
                    };
                    player_snap = refreshed;
                }
            }
        }
        let r_err = |code: &str, msg: String| {
            host_turn_verbs_rollover::annotate_rollover_err(verb_err(code, msg), rolled_to)
        };

        let mut max_steps = count.clamp(1, 400);
        let mut sectless_bounty = false;
        let mut last_craft_outcome: Option<sim_api::CraftOutcomeDto> = None;
        let mut last_lead_receipt =
            crate::ticker::turn_verbs::turn_leads::TurnVerbLeadReceipt::default();
        let mode = match verb {
            TurnVerb::Cultivate => {
                max_steps = host_turn_verbs_receipt::cultivate_max_steps(self, count, target_id);
                "cultivate"
            }
            TurnVerb::ClosedDoor => "closed_door",
            TurnVerb::Explore => {
                if let Err((code, msg)) =
                    crate::ticker::turn_verbs::turn_leads::validate_explore_target(
                        self,
                        player_pid,
                        target_id,
                        rolled_to.is_some(),
                    )
                {
                    return r_err(code, msg);
                }
                "explore"
            }
            TurnVerb::Mission => {
                // RC5A-P1-01: Evaluate bounty boards independently of sect membership so sectless
                // wanderers can work town/market bounty boards, and pre-check annual cap/standing.
                let loc = player_snap.location_id.as_deref().unwrap_or("");
                let pl_opt =
                    parse_prefixed_id::<PlaceId>("l", loc).and_then(|lid| self.db.places.get(lid));
                let has_bounty = pl_opt.is_some_and(|pl| pl.bounties == Some(true));
                let active_sect = player_snap.parsed_sect_id().and_then(|sid| {
                    self.db
                        .sects
                        .get(sid)
                        .filter(|s| s.status.as_deref() == Some("active"))
                        .map(|s| (sid, s))
                });
                let at_sect_site = active_sect.is_some_and(|(sid, _)| {
                    sim_world::sects::members::is_at_sect_seat_or_hall(&self.db, sid, loc)
                });
                if !at_sect_site && !has_bounty {
                    return r_err(
                        "not_at_mission_site",
                        "No work here: go to your sect's headquarters or a bounty board.".into(),
                    );
                }
                if current_year_mission_count(self, player_pid) >= mission_max_per_year(self) {
                    return r_err(
                        "mission_cap_reached",
                        "You have already completed the maximum missions this year.".into(),
                    );
                }
                if let Some((sid, _)) = active_sect {
                    let st_key = sim_world::sects::members::standing_key(sid, player_pid);
                    let hostile = self
                        .db
                        .standing
                        .get(&st_key)
                        .is_some_and(|st| st.standing < -10.0);
                    if !at_sect_site || hostile {
                        if !has_bounty {
                            return r_err(
                                "hostile_standing",
                                "Your sect standing is too low to accept sect missions.".into(),
                            );
                        }
                        sectless_bounty = true;
                    }
                } else {
                    sectless_bounty = true;
                }
                if let Err((code, msg)) =
                    crate::ticker::turn_verbs::turn_leads::validate_mission_target(
                        self,
                        player_pid,
                        target_id,
                        rolled_to.is_some(),
                        false,
                    )
                {
                    return r_err(code, msg);
                }
                "mission"
            }
            TurnVerb::Travel => {
                let Some(dest) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return r_err("invalid_place", "Travel requires target_id.".into());
                };
                let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", dest) else {
                    return r_err("invalid_place", format!("No place '{dest}'."));
                };
                let Some(dest_pl) = self.db.places.get(pl_id) else {
                    return r_err("invalid_place", format!("No place '{dest}'."));
                };
                // RC15-5A-26: hidden / undiscovered places are not travel targets.
                if !crate::views::is_place_visible(
                    dest_pl,
                    Some(&self.session),
                    &self.db,
                    self.observer_mode,
                ) {
                    return r_err(
                        "unknown_place",
                        "You have not heard of such a place.".into(),
                    );
                }
                if player_snap.location_id.as_deref() == Some(dest) {
                    return r_err("already_there", "You are already at this location.".into());
                }
                match start_travel_turn_verb(self, pl_id) {
                    Ok(seas) => max_steps = max_steps.max(seas.min(12)),
                    Err((code, msg)) => return r_err(code, msg),
                }
                "travel"
            }
            TurnVerb::DrawTalisman => {
                let Some(tpl) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return r_err("unknown_talisman", "unknown talisman ''".to_owned());
                };
                match exec_draw_talisman_turn_verb(self, tpl, manual_material_ids, catalyst_id) {
                    Ok(co) => last_craft_outcome = Some(co),
                    Err((code, msg)) => return r_err(code, msg),
                }
                "draw_talisman"
            }
            TurnVerb::RetreatUntilRipe => {
                let Some(recipe) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return r_err("unknown_recipe", "unknown_recipe".into());
                };
                let valid = !recipe.starts_with("__")
                    && self.game_data.as_ref().is_some_and(|gd| {
                        gd.combat_items.get_by_key(recipe).is_some()
                            || gd.items_recipes.recipes.get_by_key(recipe).is_some()
                            || gd.items_herbs.herbs.get_by_key(recipe).is_some()
                    });
                if !valid {
                    return r_err("unknown_recipe", "unknown_recipe".into());
                }
                // RC5A-P2-06 / T-047: Do not burn a season if a matching herb is already ripe,
                // unless opt-in herb batching is enabled and the full recipe batch is not yet ready.
                let auto_batch = crate::actions::abode_beasts::auto_harvest_replant_enabled(
                    &self.session,
                    self.db.people.get(player_pid),
                );
                let batch_already_ready = auto_batch
                    && crate::actions::abode_beasts::player_has_recipe_herb_batch(
                        &self.db,
                        self.game_data.as_deref(),
                        player_pid,
                        target_id,
                    );
                if batch_already_ready || (!auto_batch && player_has_ripe_herb(self, target_id)) {
                    return r_err(
                        "already_ripe",
                        "A matching herb is already ripe to harvest.".into(),
                    );
                }
                // RC14-5A-23 & RC14-5A-38: Drop `SettingsView` fallback (ADR-0007) and always clamp
                // `RetreatUntilRipe` to `1..=200` regardless of `wake_on_cap`.
                let cap_raw = player_snap
                    .extras
                    .get("retreat_max_seasons")
                    .and_then(Value::as_u64)
                    .or_else(|| {
                        self.session
                            .knowledge
                            .get("retreat_max_seasons")
                            .and_then(Value::as_u64)
                    })
                    .unwrap_or(20);
                let cap = cap_raw.clamp(1, 200) as u32;
                max_steps = if count <= 1 { cap } else { max_steps.min(cap) };
                "closed_door"
            }
        };

        let mut seclusion =
            rollover_tracker.unwrap_or_else(|| SeclusionTracker::start(self, player_pid, verb));
        let mut last = None;
        let mut seasons_elapsed: u32 = 0;
        let mut auto_herb_harvested: u32 = 0;
        let mut auto_herb_replanted: u32 = 0;
        let mut stop_reason: &'static str = "completed";
        for step_idx in 0..max_steps {
            match verb {
                TurnVerb::Explore => {
                    let rec = exec_explore_lead_verb(
                        self,
                        if step_idx == 0 { target_id } else { None },
                        rolled_to.is_some(),
                    );
                    if rec.fight_id.is_some()
                        || rec.way_mastery_way_id.is_some()
                        || rec.selected_target_id.is_some()
                    {
                        last_lead_receipt = rec;
                    }
                }
                TurnVerb::Mission => {
                    if step_idx > 0
                        && current_year_mission_count(self, player_pid)
                            >= mission_max_per_year(self)
                    {
                        stop_reason = "mission_cap";
                        break;
                    }
                    let before_cnt = current_year_mission_count(self, player_pid);
                    match exec_mission_contract_verb(
                        self,
                        if step_idx == 0 { target_id } else { None },
                        sectless_bounty,
                        rolled_to.is_some(),
                        exec_sectless_bounty_mission_with_mult,
                    ) {
                        Ok(rec) if current_year_mission_count(self, player_pid) > before_cnt => {
                            if rec.fight_id.is_some()
                                || rec.way_mastery_way_id.is_some()
                                || rec.selected_target_id.is_some()
                            {
                                last_lead_receipt = rec;
                            }
                        }
                        _ => {
                            stop_reason = "mission_cap";
                            break;
                        }
                    }
                }
                TurnVerb::DrawTalisman if step_idx > 0 => {
                    if let Some(tpl) = target_id.filter(|s| !s.trim().is_empty()) {
                        match exec_draw_talisman_turn_verb(
                            self,
                            tpl,
                            manual_material_ids,
                            catalyst_id,
                        ) {
                            Ok(co) => last_craft_outcome = Some(co),
                            Err(_) => {
                                stop_reason = "craft_halted";
                                break;
                            }
                        }
                    }
                }
                _ => {}
            }
            let wake_pre = host_turn_verbs_receipt::snapshot_wake_pre(self, player_pid);
            let step_pre = seclusion.step_pre(self);
            let mut out = self.step_with_observer(false, mode, None);
            seasons_elapsed += 1;
            let wake_reason = if matches!(
                verb,
                TurnVerb::Cultivate | TurnVerb::ClosedDoor | TurnVerb::RetreatUntilRipe
            ) && (max_steps > 1
                || (matches!(verb, TurnVerb::Cultivate)
                    && crate::ticker::turn_verbs::is_open_cultivate_sentinel(target_id)))
            {
                evaluate_wake_stop_reason(
                    self,
                    player_pid,
                    verb,
                    target_id,
                    host_turn_verbs_receipt::wake_signals(wake_pre, &out),
                )
            } else {
                None
            };
            let auto_batch_on = matches!(verb, TurnVerb::ClosedDoor | TurnVerb::RetreatUntilRipe)
                && crate::actions::abode_beasts::auto_harvest_replant_enabled(
                    &self.session,
                    self.db.people.get(player_pid),
                );
            let herb_batch_stop = if auto_batch_on && !out.died && out.blocker.is_none() {
                crate::actions::abode_beasts::step_retreat_auto_herb_batch(
                    self,
                    player_pid,
                    target_id,
                    &mut auto_herb_harvested,
                    &mut auto_herb_replanted,
                )
                .batch_ready
            } else {
                false
            };
            let ripe_stop = matches!(verb, TurnVerb::RetreatUntilRipe)
                && !auto_batch_on
                && player_has_ripe_herb(self, target_id);
            let arrived_stop = matches!(verb, TurnVerb::Travel) && !player_has_active_travel(self);
            let step_stop = if out.died || self.session.life_over {
                Some("life_over")
            } else if out.blocker.is_some() {
                Some("modal_blocker")
            } else if let Some(r) = wake_reason {
                Some(r)
            } else if herb_batch_stop {
                Some("herb_batch_ready")
            } else if ripe_stop {
                Some("ripe_herb")
            } else if arrived_stop {
                Some("travel_arrived")
            } else {
                None
            };
            if let Some(sr) = step_stop {
                stop_reason = sr;
            }
            seclusion.record_step(self, step_pre, &out, step_stop);
            let done = out.blocker.is_some()
                || out.died
                || wake_reason.is_some()
                || herb_batch_stop
                || ripe_stop
                || arrived_stop;
            if matches!(verb, TurnVerb::Explore) && !out.died && out.blocker.is_none() {
                let at_secret_realm = self
                    .db
                    .people
                    .get(player_pid)
                    .and_then(|p| p.location_id.as_deref())
                    .and_then(|loc| parse_prefixed_id::<PlaceId>("l", loc))
                    .and_then(|lid| self.db.places.get(lid))
                    .is_some_and(|pl| {
                        matches!(
                            pl.kind.as_deref().or(pl.place_type.as_deref()),
                            Some("secret_realm" | "bi_canh" | "secret")
                        ) || pl.extras.get("secret_realm").and_then(Value::as_bool) == Some(true)
                    });
                self.fire_player_hook("on_explore", "");
                if at_secret_realm && self.pending_blocker_kind().is_none() {
                    self.fire_player_hook("on_secret_realm", "");
                }
                if let Some(blk) = crate::ticker::helpers::detect_blocker(
                    &self.session,
                    &self.db,
                    crate::views::resolve_person_id(None, &self.session, &self.db),
                ) {
                    out.blocker = Some(blk);
                    stop_reason = "modal_blocker";
                    self.recompute_sim_hash();
                    last = Some(out);
                    break;
                }
                self.recompute_sim_hash();
            }
            // RC16-5A-31: fire `"on_travel_stretch"` on intermediate travel legs.
            if !done
                && matches!(verb, TurnVerb::Travel)
                && player_has_active_travel(self)
                && !out.died
                && out.blocker.is_none()
            {
                self.fire_player_hook("on_travel_stretch", "");
                if let Some(blk) = crate::ticker::helpers::detect_blocker(
                    &self.session,
                    &self.db,
                    crate::views::resolve_person_id(None, &self.session, &self.db),
                ) {
                    out.blocker = Some(blk);
                    stop_reason = "modal_blocker";
                    self.recompute_sim_hash();
                    last = Some(out);
                    break;
                }
                self.recompute_sim_hash();
            }
            if done {
                // RC5A-P2-06: Guard `on_arrive` on `out.blocker.is_none()` so arrival never clobbers
                // an already-open modal blocker.
                if matches!(verb, TurnVerb::Travel)
                    && !player_has_active_travel(self)
                    && !out.died
                    && out.blocker.is_none()
                {
                    let arrived_secret_realm = self
                        .db
                        .people
                        .get(player_pid)
                        .and_then(|p| p.location_id.as_deref())
                        .and_then(|loc| parse_prefixed_id::<PlaceId>("l", loc))
                        .and_then(|lid| self.db.places.get(lid))
                        .is_some_and(|pl| {
                            matches!(
                                pl.kind.as_deref().or(pl.place_type.as_deref()),
                                Some("secret_realm" | "bi_canh" | "secret")
                            ) || pl.extras.get("secret_realm").and_then(Value::as_bool)
                                == Some(true)
                        });
                    self.fire_player_hook("on_arrive", "");
                    if arrived_secret_realm && self.pending_blocker_kind().is_none() {
                        self.fire_player_hook("on_secret_realm", "");
                    }
                    if let Some(blk) = crate::ticker::helpers::detect_blocker(
                        &self.session,
                        &self.db,
                        crate::views::resolve_person_id(None, &self.session, &self.db),
                    ) {
                        out.blocker = Some(blk);
                        stop_reason = "modal_blocker";
                    }
                    self.recompute_sim_hash();
                }
                last = Some(out);
                break;
            }
            last = Some(out);
        }
        let rolled_seasons = u32::from(rolled_to.is_some());
        match last {
            Some(out) => {
                let blk_kind = out.blocker.as_ref().map(|b| b.kind.as_str());
                let digest_pair = seclusion.finalize(
                    self,
                    seasons_elapsed + rolled_seasons,
                    stop_reason,
                    blk_kind,
                );
                let mut rep = host_turn_verbs_receipt::attach_report_receipt(
                    self.outcome_to_season_report(out),
                    verb,
                    seasons_elapsed + rolled_seasons,
                    max_steps + rolled_seasons,
                    stop_reason,
                    last_craft_outcome,
                    digest_pair,
                );
                if let Reply::SeasonReport {
                    turn_receipt: Some(ref mut tr),
                    ..
                } = rep
                {
                    tr.fight_id = last_lead_receipt.fight_id;
                    tr.way_mastery_way_id = last_lead_receipt.way_mastery_way_id;
                    tr.selected_target_id = last_lead_receipt.selected_target_id;
                }
                rep
            }
            None => verb_err("no_step", "no season executed"),
        }
    }

    /// RC16-5A-06: Validates `open_abode` -> steps `travel_seasons` (aborting with 0 LT spent and
    /// old home intact on any blocker/death) -> commits abode -> steps `1` idle digging season.
    pub(super) fn run_open_abode_cmd(&mut self, place_id: Option<&str>, seasons: u32) -> Reply {
        if self.observer_mode {
            return verb_err("observer_mode", "Action disabled while in observer mode.");
        }
        if let Some(blocked) = self.pending_blocker_reply() {
            return blocked;
        }
        let Ok(pid) = self.session.player_id.trim().parse::<PersonId>() else {
            return verb_err("no_player", "no active character");
        };
        let plan = {
            let gd_arc = self.game_data.clone();
            let cache_arc = std::sync::Arc::clone(&self.graph_cache);
            let template_lib = self.ticker_rt.event_engine.as_ref().map(|e| &e.templates);
            let ctx = crate::actions::ActionCtx {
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
                way_catalog: cache_arc.way_catalog_if_loaded(),
                observer_mode: &mut self.observer_mode,
                storyteller_preset: &mut self.storyteller_preset,
                storyteller_overrides: &mut self.storyteller_overrides,
                watched_targets: &mut self.watched_targets,
                pinned_replays: &mut self.pinned_replays,
                active_diagram_preset: &mut self.active_diagram_preset,
                known_replay_ids: Vec::new(),
                claims: Some(&mut self.ticker_rt.claims),
            };
            match crate::actions::abode_beasts::validate_open_abode(pid, place_id, seasons, &ctx) {
                Ok(p) => p,
                Err(r) => return *r,
            }
        };
        for _ in 0..plan.travel_seasons {
            let _ = self.step_with_observer(false, "", None);
            if self.session.life_over || self.pending_blocker_kind().is_some() {
                self.recompute_sim_hash();
                let mut reply = crate::actions::ack(
                    "open_abode",
                    "travel interrupted before reaching the abode site (no LT spent)".to_owned(),
                );
                if let Reply::ActionAck { state_hash, .. } = &mut reply {
                    *state_hash = sim_api::U64Str::from_u64(self.sim_hash());
                }
                return reply;
            }
        }
        let mut reply = {
            let gd_arc = self.game_data.clone();
            let cache_arc = std::sync::Arc::clone(&self.graph_cache);
            let template_lib = self.ticker_rt.event_engine.as_ref().map(|e| &e.templates);
            let mut ctx = crate::actions::ActionCtx {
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
                way_catalog: cache_arc.way_catalog_if_loaded(),
                observer_mode: &mut self.observer_mode,
                storyteller_preset: &mut self.storyteller_preset,
                storyteller_overrides: &mut self.storyteller_overrides,
                watched_targets: &mut self.watched_targets,
                pinned_replays: &mut self.pinned_replays,
                active_diagram_preset: &mut self.active_diagram_preset,
                known_replay_ids: Vec::new(),
                claims: Some(&mut self.ticker_rt.claims),
            };
            crate::actions::abode_beasts::commit_open_abode(pid, &plan, false, &mut ctx)
        };
        if matches!(reply, Reply::ActionAck { .. })
            && !self.session.life_over
            && self.pending_blocker_kind().is_none()
        {
            let _ = self.step_with_observer(false, "", None);
        }
        self.recompute_sim_hash();
        if let Reply::ActionAck { state_hash, .. } = &mut reply {
            *state_hash = sim_api::U64Str::from_u64(self.sim_hash());
        }
        reply
    }
}
