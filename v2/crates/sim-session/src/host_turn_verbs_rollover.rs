//! Opt-in next-season focus-rollover preflight and snapshot dry-run dispatch extracted from
//! `host_turn_verbs.rs` (`T-050`, keeping `host_turn_verbs.rs <= 780` LOC).

use sim_api::{Command, Reply, TurnVerb};
use sim_core::{PersonId, PlaceId};
use sim_state::parse_prefixed_id;

use super::host_turn_verbs_digest::SeclusionTracker;
use super::host_turn_verbs_receipt::attach_report_receipt;
use super::{current_year_mission_count, mission_max_per_year};
use crate::actions::turn_cult::{
    FocusBudgetDecision, consume_focus_rollover_once, evaluate_focus_rollover,
    focus_rollover_opted_in,
};
use crate::actions::{ActionCtx, handle_wave3_command};
use crate::host::SimHost;
use crate::ticker::turn_verbs::{player_has_ripe_herb, preflight_draw_talisman_turn_verb};

/// Executes the `T-050` focus-rollover step while tracking it inside `SeclusionTracker`
/// (`RC-W5AR6-07`), returning `Err(early_reply)` on terminal/blocker/ripe exits.
pub(super) fn step_focus_rollover_with_digest(
    host: &mut SimHost,
    verb: TurnVerb,
    player_pid: PersonId,
    target_id: Option<&str>,
) -> Result<(SeclusionTracker, (i32, u32)), Box<Reply>> {
    let mut tracker = SeclusionTracker::start(host, player_pid, verb);
    let step_pre = tracker.step_pre(host);
    let roll_out = host.step_with_observer(false, "cultivate", None);
    let consumed = host
        .db
        .people
        .get_mut(player_pid)
        .is_some_and(consume_focus_rollover_once);
    if consumed {
        host.recompute_sim_hash();
    }
    let early_stop = if roll_out.died || host.session.life_over {
        Some("life_over")
    } else if roll_out.blocker.is_some() {
        Some("modal_blocker")
    } else if matches!(verb, TurnVerb::RetreatUntilRipe)
        && !crate::actions::abode_beasts::auto_harvest_replant_enabled(
            &host.session,
            host.db.people.get(player_pid),
        )
        && player_has_ripe_herb(host, target_id)
    {
        Some("ripe_herb")
    } else {
        None
    };
    tracker.record_step(host, step_pre, &roll_out, early_stop);
    if let Some(stop) = early_stop {
        let blk_kind = roll_out.blocker.as_ref().map(|b| b.kind.as_str());
        let digest_pair = tracker.finalize(host, 1, stop, blk_kind);
        return Err(Box::new(attach_report_receipt(
            host.outcome_to_season_report(roll_out),
            verb,
            1,
            1,
            stop,
            None,
            digest_pair,
        )));
    }
    Ok((tracker, (host.year, host.season)))
}

/// Annotates a post-rollover `Reply::Error` message with the rolled calendar date while
/// preserving its canonical error `code` (`T050-P2-01`).
pub(super) fn annotate_rollover_err(reply: Reply, rolled_to: Option<(i32, u32)>) -> Reply {
    let Some((y, s)) = rolled_to else {
        return reply;
    };
    match reply {
        Reply::Error { mut error } => {
            error.message = format!(
                "Rolled to Year {y} Season {s}, then failed: {}",
                error.message
            );
            Reply::Error { error }
        }
        other => other,
    }
}

/// Returns the season cost of a rollover-eligible crafting/refining command, or `None` for
/// non-eligible / zero-time / fight-prep / invalid-qty commands (`T050-P1-04`, `T050-P2-02`).
fn eligible_rollover_cost(command: &Command, person: &sim_data::PersonRecord) -> Option<f64> {
    match command {
        Command::RefiningOp { op, .. }
            if matches!(
                op.trim(),
                "custom_forge"
                    | "named_forge"
                    | "tier_raise"
                    | "commission_tier_raise"
                    | "temper_affixes"
                    | "elevate_grade"
                    | "reattune_masterwork_art"
                    | "attune_natal"
                    | "nurture"
                    | "multi_step"
            ) =>
        {
            Some(1.0)
        }
        Command::CraftAction { action, .. } if action.trim() == "tier_raise" => Some(1.0),
        Command::CraftAction { action, qty, .. } if action.trim() == "craft" => {
            let has_cap10 = sim_rules::dao::person_capabilities(person).contains(&10);
            let (max_brews, brew_cost) = if has_cap10 { (2_u32, 0.5) } else { (1, 1.0) };
            if *qty == 0 || *qty > max_brews {
                return None;
            }
            Some(brew_cost * f64::from(*qty))
        }
        _ => None,
    }
}

impl SimHost {
    /// Read-only precondition check before rolling the remaining season for a turn verb (`T-050`).
    pub(super) fn preflight_turn_verb_for_rollover(
        &self,
        verb: TurnVerb,
        player_pid: PersonId,
        player_snap: &sim_data::PersonRecord,
        target_id: Option<&str>,
        manual_material_ids: Option<&[String]>,
        catalyst_id: Option<&str>,
    ) -> Result<(), (&'static str, String)> {
        let loc = player_snap.location_id.as_deref().unwrap_or("");
        match verb {
            TurnVerb::Cultivate | TurnVerb::ClosedDoor => Ok(()),
            TurnVerb::Explore => crate::ticker::turn_verbs::turn_leads::validate_explore_target(
                self, player_pid, target_id, false,
            ),
            TurnVerb::Mission => {
                let has_bounty = parse_prefixed_id::<PlaceId>("l", loc)
                    .and_then(|lid| self.db.places.get(lid))
                    .is_some_and(|pl| pl.bounties == Some(true));
                let active_sect = player_snap.parsed_sect_id().and_then(|sid| {
                    self.db
                        .sects
                        .get(sid)
                        .filter(|s| s.status.as_deref() == Some("active"))
                        .map(|_| sid)
                });
                let at_sect = active_sect.is_some_and(|sid| {
                    sim_world::sects::members::is_at_sect_seat_or_hall(&self.db, sid, loc)
                });
                if !at_sect && !has_bounty {
                    return Err((
                        "not_at_mission_site",
                        "No work here: go to your sect's headquarters or a bounty board."
                            .to_owned(),
                    ));
                }
                let spy = self
                    .game_data
                    .as_deref()
                    .and_then(|d| {
                        d.cultivation_realms_meta
                            .sections
                            .get("cultivation")
                            .and_then(|s| s.as_map())
                            .and_then(|m| m.get("seasons_per_year"))
                            .and_then(sim_data::DataVal::as_i64)
                    })
                    .and_then(|v| u32::try_from(v.max(1)).ok())
                    .unwrap_or(4);
                if self.season.saturating_add(1) < spy
                    && current_year_mission_count(self, player_pid) >= mission_max_per_year(self)
                {
                    return Err((
                        "mission_cap_reached",
                        "You have already completed the maximum missions this year.".to_owned(),
                    ));
                }
                if let Some(sid) = active_sect {
                    let st_key = sim_world::sects::members::standing_key(sid, player_pid);
                    let hostile = self
                        .db
                        .standing
                        .get(&st_key)
                        .is_some_and(|st| st.standing < -10.0);
                    if hostile && !has_bounty {
                        return Err((
                            "hostile_standing",
                            "Your sect standing is too low to accept sect missions.".to_owned(),
                        ));
                    }
                }
                crate::ticker::turn_verbs::turn_leads::validate_mission_target(
                    self,
                    player_pid,
                    target_id,
                    false,
                    self.season.saturating_add(1) >= spy,
                )
            }
            TurnVerb::Travel => {
                let dest = target_id
                    .filter(|s| !s.trim().is_empty())
                    .ok_or(("invalid_place", "Travel requires target_id.".to_owned()))?;
                let pl_id = parse_prefixed_id::<PlaceId>("l", dest)
                    .ok_or(("invalid_place", format!("No place '{dest}'.")))?;
                let dest_pl = self
                    .db
                    .places
                    .get(pl_id)
                    .ok_or(("invalid_place", format!("No place '{dest}'.")))?;
                if !crate::views::is_place_visible(
                    dest_pl,
                    Some(&self.session),
                    &self.db,
                    self.observer_mode,
                ) {
                    return Err((
                        "unknown_place",
                        "You have not heard of such a place.".to_owned(),
                    ));
                }
                if loc == dest {
                    return Err((
                        "already_there",
                        "You are already at this location.".to_owned(),
                    ));
                }
                if let Some(prev) = player_snap.extras.get("travel_job").and_then(|j| {
                    (j.get("seasons_left")?.as_i64()? > 0).then(|| j.get("dest_id")?.as_str())?
                }) && prev != dest
                {
                    return Err((
                        "travel_in_progress",
                        format!("Already traveling to {prev}."),
                    ));
                }
                Ok(())
            }
            TurnVerb::DrawTalisman => {
                let raw = target_id
                    .filter(|s| !s.trim().is_empty())
                    .ok_or(("unknown_talisman", "unknown talisman ''".to_owned()))?;
                preflight_draw_talisman_turn_verb(self, raw, manual_material_ids, catalyst_id)
            }
            TurnVerb::RetreatUntilRipe => {
                let recipe = target_id
                    .filter(|s| !s.trim().is_empty())
                    .ok_or(("unknown_recipe", "unknown_recipe".to_owned()))?;
                let valid = !recipe.starts_with("__")
                    && self.game_data.as_ref().is_some_and(|gd| {
                        gd.combat_items.get_by_key(recipe).is_some()
                            || gd.items_recipes.recipes.get_by_key(recipe).is_some()
                            || gd.items_herbs.herbs.get_by_key(recipe).is_some()
                    });
                if !valid {
                    return Err(("unknown_recipe", "unknown_recipe".to_owned()));
                }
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
                    return Err((
                        "already_ripe",
                        "A matching herb is already ripe to harvest.".to_owned(),
                    ));
                }
                Ok(())
            }
        }
    }

    /// Dispatches domain commands with optional opt-in next-season focus rollover via Snapshot
    /// Dry-Run Preflight across all 10 1-season `RefiningOp` verbs and `CraftAction` (`craft` &
    /// `tier_raise`, honoring Cap #10 `0.5 * qty`) (`T-050`, `T050-P1-04`, `T050-P2-02`).
    ///
    /// Non-eligible, zero-time, fight-prep, dead, observer, non-opted-in, and fitting commands
    /// bypass immediately with zero cloning and exact canonical guard precedence.
    pub(crate) fn dispatch_with_focus_rollover(&mut self, command: Command) -> Reply {
        let probe_pid = if self.observer_mode || self.session.life_over {
            None
        } else {
            self.session
                .player_id
                .trim()
                .parse::<PersonId>()
                .ok()
                .filter(|&pid| {
                    let Some(p) = self.db.people.get(pid) else {
                        return false;
                    };
                    if !p.alive || !(p.is_player || self.db.ledger.player_id() == Some(pid)) {
                        return false;
                    }
                    let Some(cost) = eligible_rollover_cost(&command, p) else {
                        return false;
                    };
                    let spent = p.season_time_used.unwrap_or(self.session.season_time_used);
                    let opt_in = focus_rollover_opted_in(&self.session, p);
                    matches!(
                        evaluate_focus_rollover(spent, cost, opt_in),
                        FocusBudgetDecision::RollNextSeason { .. }
                    )
                })
        };
        let Some(pid) = probe_pid else {
            return self.dispatch_domain_command(command);
        };

        // Snapshot dry-run preflight on cloned `(db, session, rng)` with full next-season budget.
        let mut probe_db = self.db.clone();
        let mut probe_session = self.session.clone();
        let mut probe_rng = self.rng;
        probe_session.season_time_used = 0.0;
        if let Some(p) = probe_db.people.get_mut(pid) {
            p.season_time_used = Some(0.0);
        }
        let mut probe_obs = self.observer_mode;
        let mut probe_preset = self.storyteller_preset.clone();
        let mut probe_ov = self.storyteller_overrides.clone();
        let mut probe_watched = self.watched_targets.clone();
        let mut probe_pinned = self.pinned_replays.clone();
        let mut probe_diag = self.active_diagram_preset.clone();
        let gd_arc = self.game_data.clone();
        let cache_arc = std::sync::Arc::clone(&self.graph_cache);
        let template_lib = self.ticker_rt.event_engine.as_ref().map(|e| &e.templates);
        let mut probe_ctx = ActionCtx {
            year: self.year,
            season: self.season,
            seed: self.seed,
            locale: &self.settings.locale,
            rng: &mut probe_rng,
            session: &mut probe_session,
            db: &mut probe_db,
            game_data: gd_arc.as_deref(),
            template_lib,
            dao_graph: cache_arc.dao_graph(),
            mastery_idx: cache_arc.mastery_index(),
            way_catalog: cache_arc.way_catalog_if_loaded(),
            observer_mode: &mut probe_obs,
            storyteller_preset: &mut probe_preset,
            storyteller_overrides: &mut probe_ov,
            watched_targets: &mut probe_watched,
            pinned_replays: &mut probe_pinned,
            active_diagram_preset: &mut probe_diag,
            known_replay_ids: Vec::new(),
            claims: None,
        };
        let probe_reply = handle_wave3_command(command.clone(), &mut probe_ctx);
        if matches!(probe_reply, Reply::Error { .. }) {
            return probe_reply;
        }
        drop(probe_ctx);

        // Preflight passed: roll remaining season cleanly, consume one-shot & refresh hash.
        let roll_out = self.step_with_observer(false, "cultivate", None);
        let consumed = self
            .db
            .people
            .get_mut(pid)
            .is_some_and(consume_focus_rollover_once);
        if consumed {
            self.recompute_sim_hash();
        }
        if roll_out.died || self.session.life_over || roll_out.blocker.is_some() {
            return self.outcome_to_season_report(roll_out);
        }
        let rolled_to = Some((self.year, self.season));
        annotate_rollover_err(self.dispatch_domain_command(command), rolled_to)
    }
}
