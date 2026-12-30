//! Multi-season `Command::RunTurnVerb` execution extracted from `host_commands.rs`.

use serde_json::{Value, json};
use sim_api::{Reply, TurnVerb};
use sim_core::{PersonId, PlaceId};
use sim_data::DataVal;
use sim_state::{Holder, MarketKey, MoneyCause, parse_prefixed_id};

use crate::host::SimHost;
use crate::ticker::turn_verbs::{
    evaluate_wake_stop_reason, exec_draw_talisman_turn_verb, exec_explore_turn_verb,
    exec_mission_turn_verb, player_has_active_travel, player_has_ripe_herb, start_travel_turn_verb,
};

#[path = "host_turn_verbs_receipt.rs"]
mod host_turn_verbs_receipt;
#[path = "host_turn_verbs_rollover.rs"]
mod host_turn_verbs_rollover;
use host_turn_verbs_receipt::{current_year_mission_count, mission_max_per_year, verb_err};

/// Pays a sectless wanderer (or visitor at a bounty board) from the local market pool (`RC5A-P1-01`).
/// Returns `true` iff a mission was executed (guards against burning seasons past cap, `RC14-5A-14`).
fn exec_sectless_bounty_mission(host: &mut SimHost) -> bool {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return false;
    };
    let max_per_year = mission_max_per_year(host);
    let cur_cnt = current_year_mission_count(host, pid);
    if cur_cnt >= max_per_year {
        return false;
    }
    let max_r = host
        .game_data
        .as_deref()
        .map_or(4_usize, |gd| gd.realms.len().saturating_sub(1));
    let Some(person_snap) = host.db.people.get(pid).cloned() else {
        return false;
    };
    let realm_idx = (person_snap.realm_index.max(0) as usize).min(max_r);
    let loc = person_snap.location_id.clone().unwrap_or_default();
    let scales = [1.0, 8.0, 60.0, 400.0, 3_000.0];
    let (base_income, scale, injury_p, loss_pct) = host
        .game_data
        .as_deref()
        .and_then(|gd| {
            let m = gd.session_actions.sections.get("mission")?;
            let slug = gd
                .realms
                .iter()
                .nth(realm_idx)
                .map(|(_, _, r)| r.id.as_str())
                .unwrap_or("luyen_khi");
            Some((
                m.get("bounty_base_income")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(8.0),
                m.get("income_realm_scale")
                    .and_then(|s| s.get(slug))
                    .and_then(DataVal::as_f64)
                    .unwrap_or(scales[realm_idx]),
                m.get("injury_chance")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(0.1),
                m.get("injury_khi_huyet_loss_pct")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(20.0),
            ))
        })
        .unwrap_or((8.0, scales[realm_idx], 0.1, 20.0));
    // RC14-5A-37 / RC17-5A-02: Strictly local market key (never fall back to an unrelated world
    // market), filtering non-empty sect/holder IDs before falling back to `market_of_region`.
    let has_market = |s: &str| !s.is_empty() && host.db.markets.contains_key(&format!("mk:{s}"));
    let pool_key = parse_prefixed_id::<PlaceId>("l", &loc)
        .and_then(|lid| host.db.places.get(lid))
        .and_then(|pl| {
            pl.sect_id
                .as_deref()
                .filter(|s| has_market(s))
                .map(str::to_owned)
                .or_else(|| {
                    pl.holder
                        .as_ref()
                        .and_then(Value::as_str)
                        .filter(|s| has_market(s))
                        .map(str::to_owned)
                })
                .or_else(|| {
                    let rid = pl.region_id.as_deref().filter(|s| !s.is_empty())?;
                    let reg_holder = parse_prefixed_id::<sim_core::RegionId>("r", rid)
                        .and_then(|r| host.db.regions.get(r))
                        .and_then(|reg| reg.holder.as_ref().and_then(Value::as_str))
                        .filter(|s| has_market(s))
                        .map(str::to_owned);
                    if reg_holder.is_some() {
                        return reg_holder;
                    }
                    let mk_id = sim_world::economy::market_of_region(&host.db, rid);
                    if let Some(ms) = mk_id.strip_prefix("mk:")
                        && host.db.markets.contains_key(&mk_id)
                    {
                        return Some(ms.to_owned());
                    }
                    host.db
                        .markets
                        .iter()
                        .find(|(_, m)| match m.fields.get("regions") {
                            Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(rid)),
                            Some(Value::Object(map)) => map.contains_key(rid),
                            _ => false,
                        })
                        .and_then(|(k, _)| k.strip_prefix("mk:").map(str::to_owned))
                })
        });
    let income_mult = host.game_data.as_deref().map_or(1.0, |gd| {
        let cache_arc = std::sync::Arc::clone(&host.graph_cache);
        let graphs = crate::views::fight::fight_compile::CompileGraphs {
            dao_graph: cache_arc.dao_graph(),
            mastery_idx: cache_arc.mastery_index(),
            way_catalog: cache_arc.way_catalog_if_loaded(),
            ..Default::default()
        };
        let sheet = crate::views::fight::fight_compile::build_full_sheet(
            &person_snap,
            &host.db,
            gd,
            graphs,
        );
        let lc = sim_rules::character::LinhCan::from_person(&person_snap);
        sim_rules::character::mission_income(&lc, gd, &sheet)
            .total
            .max(0.0)
    });
    let want_pay = base_income * scale * income_mult;
    if let Some(mk) = pool_key {
        let holder = Holder::Pool(MarketKey(mk));
        let pay = want_pay.min(host.db.ledger.balance(&holder).max(0.0));
        if pay > 0.0 {
            let _ = host.db.ledger.transfer(
                &holder,
                &Holder::Player,
                pay,
                &MoneyCause::Moved("bounty_mission".to_owned()),
            );
        }
    }
    if let Some(p) = host.db.people.get_mut(pid) {
        p.extras
            .insert("mission_year".to_owned(), json!(i64::from(host.year)));
        p.extras
            .insert("mission_count_year".to_owned(), json!(cur_cnt + 1));
    }
    if f64::from(host.rng.randf()) < injury_p
        && let Some(p) = host.db.people.get_mut(pid)
    {
        // RC16-5A-26 (`IC-W16-M3-INT-02`): defer vitality loss via `pending_mission_injury`
        // so `mortal_pre_tick` applies it AFTER `+0.25` natural recovery instead of erasing it.
        let loss = (loss_pct / 100.0).clamp(0.05, 0.5);
        let prev = p
            .extras
            .get("pending_mission_injury")
            .and_then(Value::as_f64)
            .unwrap_or(0.0);
        p.extras
            .insert("pending_mission_injury".to_owned(), json!(prev + loss));
    }
    true
}

impl SimHost {
    pub(crate) fn apply_turn_verb_travel_opts(
        &mut self,
        route_posture: Option<&str>,
        travel_talismans: Option<&[String]>,
    ) {
        let Ok(pid) = self.session.player_id.parse::<PersonId>() else {
            return;
        };
        let mut mutated = false;
        if let Some(p) = self.db.people.get_mut(pid) {
            if let Some(posture) = route_posture.map(str::trim).filter(|s| !s.is_empty()) {
                p.extras.insert(
                    "travel_route_posture".to_owned(),
                    Value::String(posture.to_owned()),
                );
                mutated = true;
            }
            if let Some(talis) = travel_talismans {
                let vals: Vec<Value> = talis.iter().map(|s| Value::String(s.clone())).collect();
                p.extras
                    .insert("travel_talismans".to_owned(), Value::Array(vals));
                let has_speed = talis.iter().any(|s| s == "suc_dia" || s == "than_hanh");
                let has_conceal = talis.iter().any(|s| s == "an_than" || s == "an_khi");
                if has_speed {
                    p.extras
                        .insert("utility_talisman:travel".to_owned(), Value::Bool(true));
                } else {
                    p.extras.shift_remove("utility_talisman:travel");
                    p.extras.shift_remove("utility_talisman_item:travel");
                }
                if has_conceal {
                    p.extras
                        .insert("utility_talisman:conceal".to_owned(), Value::Bool(true));
                } else {
                    p.extras.shift_remove("utility_talisman:conceal");
                    p.extras.shift_remove("utility_talisman_item:conceal");
                }
                mutated = true;
            }
        }
        if mutated {
            self.recompute_sim_hash();
        }
    }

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
                    let roll_out = self.step_with_observer(false, "cultivate", None);
                    let consumed = self
                        .db
                        .people
                        .get_mut(player_pid)
                        .is_some_and(crate::actions::turn_cult::consume_focus_rollover_once);
                    if consumed {
                        self.recompute_sim_hash();
                    }
                    if roll_out.died || self.session.life_over || roll_out.blocker.is_some() {
                        let stop = if roll_out.died || self.session.life_over {
                            "life_over"
                        } else {
                            "modal_blocker"
                        };
                        return host_turn_verbs_receipt::attach_report_receipt(
                            self.outcome_to_season_report(roll_out),
                            verb,
                            1,
                            1,
                            stop,
                            None,
                        );
                    }
                    if matches!(verb, TurnVerb::RetreatUntilRipe)
                        && player_has_ripe_herb(self, target_id)
                    {
                        return host_turn_verbs_receipt::attach_report_receipt(
                            self.outcome_to_season_report(roll_out),
                            verb,
                            1,
                            1,
                            "ripe_herb",
                            None,
                        );
                    }
                    rolled_to = Some((self.year, self.season));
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
        let mode = match verb {
            TurnVerb::Cultivate => {
                max_steps = host_turn_verbs_receipt::cultivate_max_steps(self, count, target_id);
                "cultivate"
            }
            TurnVerb::ClosedDoor => "closed_door",
            TurnVerb::Explore => {
                if let Some(t) = target_id.map(str::trim).filter(|s| !s.is_empty()) {
                    let cur_loc = player_snap.location_id.as_deref().unwrap_or("");
                    if t != cur_loc {
                        return r_err(
                            "not_at_place",
                            "Travel to that location before exploring it.".into(),
                        );
                    }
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
                // RC5A-P2-06: Do not burn a season if a matching herb is already ripe.
                if player_has_ripe_herb(self, target_id) {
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

        let mut last = None;
        let mut seasons_elapsed: u32 = 0;
        let mut stop_reason: &'static str = "completed";
        for step_idx in 0..max_steps {
            match verb {
                TurnVerb::Explore => exec_explore_turn_verb(self),
                TurnVerb::Mission => {
                    if step_idx > 0
                        && current_year_mission_count(self, player_pid)
                            >= mission_max_per_year(self)
                    {
                        stop_reason = "mission_cap";
                        break;
                    }
                    if sectless_bounty {
                        if !exec_sectless_bounty_mission(self) {
                            stop_reason = "mission_cap";
                            break;
                        }
                    } else {
                        let before_cnt = current_year_mission_count(self, player_pid);
                        if exec_mission_turn_verb(self).is_err()
                            || current_year_mission_count(self, player_pid) <= before_cnt
                        {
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
            let ripe_stop =
                matches!(verb, TurnVerb::RetreatUntilRipe) && player_has_ripe_herb(self, target_id);
            let arrived_stop = matches!(verb, TurnVerb::Travel) && !player_has_active_travel(self);
            if out.died || self.session.life_over {
                stop_reason = "life_over";
            } else if out.blocker.is_some() {
                stop_reason = "modal_blocker";
            } else if let Some(r) = wake_reason {
                stop_reason = r;
            } else if ripe_stop {
                stop_reason = "ripe_herb";
            } else if arrived_stop {
                stop_reason = "travel_arrived";
            }
            let done = out.blocker.is_some()
                || out.died
                || wake_reason.is_some()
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
            Some(out) => host_turn_verbs_receipt::attach_report_receipt(
                self.outcome_to_season_report(out),
                verb,
                seasons_elapsed + rolled_seasons,
                max_steps + rolled_seasons,
                stop_reason,
                last_craft_outcome,
            ),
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
