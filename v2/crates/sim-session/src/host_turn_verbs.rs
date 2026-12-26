//! Multi-season `Command::RunTurnVerb` execution extracted from `host_commands.rs`.

use serde_json::{Value, json};
use sim_api::{Reply, TurnVerb, WireError};
use sim_core::{PersonId, PlaceId};
use sim_data::DataVal;
use sim_state::{Holder, MarketKey, MoneyCause, parse_prefixed_id};

use crate::actions::story::has_real_pending_event;
use crate::host::SimHost;
use crate::ticker::turn_verbs::{
    exec_draw_talisman_turn_verb, exec_explore_turn_verb, exec_mission_turn_verb,
    player_has_active_travel, player_has_ripe_herb, start_travel_turn_verb,
};

fn verb_err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}

fn mission_max_per_year(host: &SimHost) -> i64 {
    host.game_data
        .as_deref()
        .and_then(|gd| {
            gd.session_actions
                .sections
                .get("mission")?
                .get("max_per_year")?
                .as_i64()
        })
        .unwrap_or(4)
        .max(1)
}

fn current_year_mission_count(host: &SimHost, pid: PersonId) -> i64 {
    let (prev_yr, prev_cnt) = host.db.people.get(pid).map_or((-1, 0), |p| {
        (
            p.extras
                .get("mission_year")
                .and_then(Value::as_i64)
                .unwrap_or(-1),
            p.extras
                .get("mission_count_year")
                .and_then(Value::as_i64)
                .unwrap_or(0),
        )
    });
    if prev_yr == i64::from(host.year) {
        prev_cnt
    } else {
        0
    }
}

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
    // RC14-5A-37: Strictly local market key (never fall back to an unrelated world market)
    // and scale by `CharacterRules::mission_income`.
    let pool_key = parse_prefixed_id::<PlaceId>("l", &loc)
        .and_then(|lid| host.db.places.get(lid))
        .and_then(|pl| {
            pl.sect_id.clone().or_else(|| {
                pl.region_id
                    .as_deref()
                    .and_then(|rid| parse_prefixed_id::<sim_core::RegionId>("r", rid))
                    .and_then(|r| host.db.regions.get(r))
                    .and_then(|reg| {
                        reg.holder
                            .as_ref()
                            .and_then(Value::as_str)
                            .map(str::to_owned)
                    })
            })
        })
        .filter(|s| !s.is_empty() && host.db.markets.contains_key(&format!("mk:{s}")));
    let income_mult = host.game_data.as_deref().map_or(1.0, |gd| {
        let graphs = crate::views::fight::fight_compile::CompileGraphs {
            dao_graph: host.cached_dao_graph.as_deref(),
            mastery_idx: host.cached_mastery_index.as_deref(),
            way_catalog: host.cached_way_catalog.as_deref(),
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
        let loss = (loss_pct / 100.0).clamp(0.05, 0.5);
        p.vitality = (p.vitality - loss).max(0.1);
        p.injured_seasons = Some(p.injured_seasons.unwrap_or(0).max(1));
        p.injured_this_season = Some(true);
    }
    true
}

impl SimHost {
    pub(crate) fn handle_run_turn_verb(
        &mut self,
        verb: TurnVerb,
        count: u32,
        target_id: Option<&str>,
    ) -> Reply {
        if has_real_pending_event(&self.session.pending_event) {
            return verb_err("event_waiting", "event_waiting");
        }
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
        let Some(player_snap) = self.db.people.get(player_pid).cloned() else {
            return verb_err("no_player", "No active embodied player character.");
        };
        if !player_snap.alive {
            return verb_err("life_over", "Your life has ended.");
        }
        // RC5A-P1-01: Reject full-season turn verbs when season time has already been spent.
        if !matches!(verb, TurnVerb::Cultivate) {
            let spent = player_snap
                .season_time_used
                .unwrap_or(self.session.season_time_used);
            if spent > 1e-9 {
                return verb_err(
                    "season_spent",
                    "Not enough season time remaining this season; pass the season first.",
                );
            }
        }

        let mut max_steps = count.clamp(1, 400);
        let mut sectless_bounty = false;
        let mode = match verb {
            TurnVerb::Cultivate => "cultivate",
            TurnVerb::ClosedDoor => "closed_door",
            TurnVerb::Explore => {
                if let Some(t) = target_id.map(str::trim).filter(|s| !s.is_empty()) {
                    let cur_loc = player_snap.location_id.as_deref().unwrap_or("");
                    if t != cur_loc {
                        return verb_err(
                            "not_at_place",
                            "Travel to that location before exploring it.",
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
                    return verb_err(
                        "not_at_mission_site",
                        "No work here: go to your sect's headquarters or a bounty board.",
                    );
                }
                if current_year_mission_count(self, player_pid) >= mission_max_per_year(self) {
                    return verb_err(
                        "mission_cap_reached",
                        "You have already completed the maximum missions this year.",
                    );
                }
                if let Some((sid, _)) = active_sect {
                    let st_key = sim_world::sects::members::standing_key(sid, player_pid);
                    let hostile = self
                        .db
                        .standing
                        .get(&st_key)
                        .is_some_and(|st| st.standing < -10.0);
                    if hostile {
                        if !has_bounty {
                            return verb_err(
                                "hostile_standing",
                                "Your sect standing is too low to accept sect missions.",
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
                    return verb_err("invalid_place", "Travel requires target_id.");
                };
                let Some(pl_id) = parse_prefixed_id::<PlaceId>("l", dest) else {
                    return verb_err("invalid_place", format!("No place '{dest}'."));
                };
                let Some(dest_pl) = self.db.places.get(pl_id) else {
                    return verb_err("invalid_place", format!("No place '{dest}'."));
                };
                // RC15-5A-26: hidden / undiscovered places are not travel targets.
                if !crate::views::is_place_visible(
                    dest_pl,
                    Some(&self.session),
                    &self.db,
                    self.observer_mode,
                ) {
                    return verb_err("unknown_place", "You have not heard of such a place.");
                }
                if player_snap.location_id.as_deref() == Some(dest) {
                    return verb_err("already_there", "You are already at this location.");
                }
                match start_travel_turn_verb(self, pl_id) {
                    Ok(seas) => max_steps = max_steps.max(seas.min(12)),
                    Err((code, msg)) => return verb_err(code, msg),
                }
                "travel"
            }
            TurnVerb::DrawTalisman => {
                let Some(tpl) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return verb_err("unknown_talisman", "unknown talisman ''");
                };
                if let Err((code, msg)) = exec_draw_talisman_turn_verb(self, tpl) {
                    return verb_err(code, msg);
                }
                "draw_talisman"
            }
            TurnVerb::RetreatUntilRipe => {
                let Some(recipe) = target_id.filter(|s| !s.trim().is_empty()) else {
                    return verb_err("unknown_recipe", "unknown_recipe");
                };
                let valid = !recipe.starts_with("__")
                    && self.game_data.as_ref().is_some_and(|gd| {
                        gd.combat_items.get_by_key(recipe).is_some()
                            || gd.items_recipes.recipes.get_by_key(recipe).is_some()
                            || gd.items_herbs.herbs.get_by_key(recipe).is_some()
                    });
                if !valid {
                    return verb_err("unknown_recipe", "unknown_recipe");
                }
                // RC5A-P2-06: Do not burn a season if a matching herb is already ripe.
                if player_has_ripe_herb(self, target_id) {
                    return verb_err(
                        "already_ripe",
                        "A matching herb is already ripe to harvest.",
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
        for step_idx in 0..max_steps {
            match verb {
                TurnVerb::Explore => exec_explore_turn_verb(self),
                TurnVerb::Mission => {
                    if step_idx > 0
                        && current_year_mission_count(self, player_pid)
                            >= mission_max_per_year(self)
                    {
                        break;
                    }
                    if sectless_bounty {
                        if !exec_sectless_bounty_mission(self) {
                            break;
                        }
                    } else {
                        let before_cnt = current_year_mission_count(self, player_pid);
                        exec_mission_turn_verb(self);
                        if current_year_mission_count(self, player_pid) <= before_cnt {
                            break;
                        }
                    }
                }
                TurnVerb::DrawTalisman if step_idx > 0 => {
                    if let Some(tpl) = target_id.filter(|s| !s.trim().is_empty())
                        && exec_draw_talisman_turn_verb(self, tpl).is_err()
                    {
                        break;
                    }
                }
                _ => {}
            }
            let mut out = self.step_with_observer(false, mode, None);
            let done = out.blocker.is_some()
                || out.died
                || (matches!(verb, TurnVerb::RetreatUntilRipe)
                    && player_has_ripe_herb(self, target_id))
                || (matches!(verb, TurnVerb::Travel) && !player_has_active_travel(self));
            if matches!(verb, TurnVerb::Explore) && !out.died && out.blocker.is_none() {
                self.fire_player_hook("on_explore", "");
                if let Some(blk) = crate::ticker::helpers::detect_blocker(
                    &self.session,
                    &self.db,
                    crate::views::resolve_person_id(None, &self.session, &self.db),
                ) {
                    out.blocker = Some(blk);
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
                    self.fire_player_hook("on_arrive", "");
                    if let Some(blk) = crate::ticker::helpers::detect_blocker(
                        &self.session,
                        &self.db,
                        crate::views::resolve_person_id(None, &self.session, &self.db),
                    ) {
                        out.blocker = Some(blk);
                    }
                    self.recompute_sim_hash();
                }
                last = Some(out);
                break;
            }
            last = Some(out);
        }
        match last {
            Some(out) => self.outcome_to_season_report(out),
            None => verb_err("no_step", "no season executed"),
        }
    }
}
