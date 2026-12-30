//! Idempotent player death world-effects settlement (`IC-16(6)`, `RC5A-P0-11`).
//!
//! Hosted in `actions/turn_cult_death.rs` and re-exported from `crate::actions::turn_cult`
//! so `actions::observer`, `actions::story`, `actions::turn_cult`, `lifecycle`, and
//! `ticker::helpers_player` share one canonical, idempotent settlement seam.

use serde_json::{Value, json};
use sim_core::{EventId, PersonId, PlaceId};
use sim_data::{DataVal, EventRecord, GameData};
use sim_state::{Holder, MoneyCause, WorldDb, parse_prefixed_id};
use sim_world::economy::{EconomyConfig, economy_config, economy_config_from_gd};
use sim_world::ties::TiesConfig;

use crate::actions::ActionCtx;
use crate::ticker::helpers::helpers_player::credit_player_death_karma_checked;

/// Arguments for [`settle_player_death_world_effects`] (locked cross-lane seam `#139`/`#140`).
pub(crate) struct PlayerDeathSettlement<'a> {
    pub db: &'a mut WorldDb,
    pub gd: Option<&'a GameData>,
    pub pid: PersonId,
    pub year: i32,
    pub season: u32,
    pub cause: &'a str,
    pub killer_id: Option<PersonId>,
    pub defer_for_continue_heir: bool,
    pub ties_cfg: Option<&'a TiesConfig>,
    pub econ_cfg: Option<&'a EconomyConfig>,
}

/// Settles all world-side effects of a player's death idempotently.
///
/// Safe to invoke first at [`end_player_life`] (possibly with `defer_for_continue_heir = true`
/// in Continue mode) and again at detach / `end_playthrough` / `finalize_sandbox_death` with
/// `defer_for_continue_heir = false`. Guarantees `dead_non_player_lt_nz == 0` once finalized.
pub(crate) fn settle_player_death_world_effects(args: PlayerDeathSettlement<'_>) {
    let PlayerDeathSettlement {
        db,
        gd,
        pid,
        year,
        season,
        cause,
        killer_id,
        defer_for_continue_heir,
        ties_cfg,
        econ_cfg,
    } = args;

    let pid_str = pid.to_string();

    // 1. Cancel sealing job & auction detach cleanup.
    let _ = crate::actions::refining::cancel_sealing_job_inner(db, pid);
    if let Some(p) = db.people.get_mut(pid) {
        p.sealing_job = None;
    }
    let _ = sim_world::auctions::cleanup_for_detach(db, pid);

    // 2. Ensure dead status is mirrored in WorldDb indices.
    let _ = db.set_person_alive(pid, false);

    // 3. Sect departure & leadership succession (idempotent: skipped once `sect_id` is cleared).
    let active_sect_info = db.people.get(pid).and_then(|p| {
        let sid = p.parsed_sect_id()?;
        let sect = db.sects.get(sid)?;
        if !sim_world::sects::is_sect_active(sect) {
            return None;
        }
        let was_leader = sect.leader_id.as_deref() == Some(pid_str.as_str());
        Some((sid, p.sect_rank.clone(), was_leader))
    });
    if let Some((sid, prev_rank, was_leader)) = active_sect_info {
        let succ_cause = if cause.is_empty() {
            "leader_death"
        } else {
            cause
        };
        if was_leader {
            let _ = sim_world::sects::succession::force_succession(
                db, sid, None, succ_cause, year, season,
            );
        }
        let _ = sim_world::sects::members::leave_sect(db, sid, pid, true);
        if let Some(p) = db.people.get_mut(pid) {
            p.last_sect_id = Some(sid.to_string());
            if prev_rank.is_some() {
                p.last_sect_rank = prev_rank;
            }
        }
        let leader_missing = db.sects.get(sid).is_some_and(|s| {
            sim_world::sects::is_sect_active(s)
                && s.leader_id
                    .as_deref()
                    .is_none_or(|l| l.is_empty() || l == pid_str.as_str())
        });
        if leader_missing {
            let _ = sim_world::sects::succession::force_succession(
                db, sid, None, succ_cause, year, season,
            );
        }
    }

    // 4. GreatProjects `on_player_death`: mark owned ground project unpaid & clear access toggle.
    let home_id = db
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone())
        .filter(|s| !s.is_empty());
    if let Some(ref hid) = home_id {
        let place_hidden = parse_prefixed_id::<PlaceId>("l", hid)
            .and_then(|lid| db.places.get(lid))
            .and_then(|pl| pl.hidden)
            .unwrap_or(false);
        // IC-W15-M2-03: only upkept project kinds owe upkeep, so only they can lapse unpaid.
        let upkept = db.great_projects.get(hid).is_some_and(|gp| {
            gd.is_none_or(|gd| {
                gd.great_projects
                    .kinds
                    .get_by_key(&gp.kind)
                    .and_then(|k| k.fields.get("upkept"))
                    .and_then(DataVal::as_bool)
                    .unwrap_or(true)
            })
        });
        let marked_gp = if let Some(gp) = db.great_projects.get_mut(hid) {
            if upkept
                && gp.owner_player_id.as_deref() == Some(pid_str.as_str())
                && gp.stage >= 1
                && !place_hidden
            {
                gp.pending_upkeep = Some(json!(-1));
                true
            } else {
                false
            }
        } else {
            false
        };
        if marked_gp
            && let Some(p) = db.people.get_mut(pid)
            && let Some(toggles) = p.gp_access_toggles.as_mut().and_then(Value::as_object_mut)
        {
            toggles.remove(hid);
        }
    }

    // 5. Final estate, beast release, and Cave Abode ruin when not deferred for a Continue heir.
    if !defer_for_continue_heir {
        // Release all beasts owned by `pid` (both `p.beasts` references and `owner_id` back-links).
        let mut owned_beasts: Vec<PersonId> = db
            .people
            .get(pid)
            .map(|p| {
                p.beasts
                    .iter()
                    .filter_map(|v| v.as_str()?.parse::<PersonId>().ok())
                    .collect()
            })
            .unwrap_or_default();
        for (bid, rec) in db.people.iter() {
            if rec.is_beast
                && rec.owner_id.as_deref() == Some(pid_str.as_str())
                && !owned_beasts.contains(&bid)
            {
                owned_beasts.push(bid);
            }
        }
        if let Some(p) = db.people.get_mut(pid) {
            p.beasts.clear();
        }
        for bid in owned_beasts {
            if let Some(b) = db.people.get_mut(bid) {
                b.owner_id = None;
                b.active_in_combat = Some(false);
            }
        }

        // Cave Abode ruin (idempotent once state == "ruin").
        if let Some(ref hid) = home_id
            && let Some(lid) = parse_prefixed_id::<PlaceId>("l", hid)
            && let Some(place) = db.places.get_mut(lid)
        {
            let should_ruin = place
                .qi
                .as_ref()
                .and_then(|q| q.get("abode"))
                .is_some_and(|ab| {
                    ab.get("owner").and_then(Value::as_str) == Some(pid_str.as_str())
                        && ab.get("state").and_then(Value::as_str) != Some("ruin")
                });
            if should_ruin {
                if let Some(qi) = place.qi.as_mut().and_then(Value::as_object_mut) {
                    if let Some(ab) = qi.get_mut("abode").and_then(Value::as_object_mut) {
                        ab.insert("state".to_owned(), Value::String("ruin".to_owned()));
                        ab.insert("unpaid".to_owned(), json!(0));
                        ab.insert("pending".to_owned(), json!(0));
                        ab.insert("dormant".to_owned(), json!([]));
                    }
                    if let Some(my_works) = qi
                        .get_mut("layer1")
                        .and_then(Value::as_object_mut)
                        .and_then(|l1| l1.get_mut(&pid_str))
                        .and_then(Value::as_object_mut)
                    {
                        for work_v in my_works.values_mut() {
                            if let Some(w_obj) = work_v.as_object_mut() {
                                w_obj.insert("left".to_owned(), Value::Bool(true));
                            }
                        }
                    }
                }
                place.owner_key = None;
            }
        }

        // Formula H `settle_death` BEFORE any `switch_player(None)` + remainder burn guarantee.
        let owned_ecfg;
        let ecfg = match econ_cfg {
            Some(c) => c,
            None => match gd {
                Some(d) => {
                    owned_ecfg = economy_config_from_gd(d);
                    &owned_ecfg
                }
                None => economy_config(),
            },
        };
        let _ = sim_world::economy::settle_death(db, ecfg, pid, None, false);
        let heirless = MoneyCause::Custom("heirless".to_owned());
        if db.ledger.player_id() == Some(pid) {
            // RC14-5A-22 (`IC-W14-M1-04`): settle sub-stone fractional dust before whole-stone burn
            // so `switch_player(None)` never strands `< 1.0` LT on a dead NPC (`dead_non_player_lt_nz == 0`).
            let _ = db
                .ledger
                .settle_player_fractional_remainder(None, &heirless);
            let rem_player = db.ledger.balance(&Holder::Player);
            if rem_player > 0.0 {
                let _ = db.ledger.burn(&Holder::Player, rem_player, &heirless);
            }
        }
        let rem_npc = db.ledger.balance(&Holder::Npc(pid));
        if rem_npc > 0.0 {
            let _ = db.ledger.burn(&Holder::Npc(pid), rem_npc, &heirless);
        }
    }

    // 6. `S8b_ties` death op + immediate flush (guarded by `_death_ties_flushed`).
    let already_flushed = db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("_death_ties_flushed"))
        .and_then(Value::as_bool)
        == Some(true);
    if !already_flushed {
        let loc_s = db
            .people
            .get(pid)
            .and_then(|p| p.location_id.clone())
            .unwrap_or_default();
        if let Some(p) = db.people.get_mut(pid) {
            p.extras
                .insert("_death_ties_flushed".to_owned(), Value::Bool(true));
        }
        let killer_str = killer_id.map(|k| k.to_string()).unwrap_or_default();
        let abs_s = i64::from(year) * 4 + i64::from(season);
        let owned_tcfg;
        let tcfg = match ties_cfg {
            Some(c) => c,
            None => {
                owned_tcfg = gd.map(TiesConfig::from_game_data).unwrap_or_default();
                &owned_tcfg
            }
        };
        // `RC-W2C-02`: transition living spouses (including same-season marriages queued in
        // `w_tie_queue`) before enqueueing `death` and flushing `S8b_ties`.
        let _ = sim_world::ties::apply_widow_transition(db, pid, year);
        sim_world::ties::enqueue_tie_op(
            db,
            "death",
            pid,
            killer_id.unwrap_or(pid),
            json!({
                "cause": cause,
                "place": loc_s,
                "killer": killer_str,
                "known": killer_id.is_some(),
            }),
        );
        let _ = sim_world::ties::tie_tick::run_s8b_ties(db, tcfg, abs_s);
        // IC-W16-M2-07: promote next Dao Lineage heir when the player dies.
        let _ = sim_story::agency::dao_lineages::on_person_death(db, pid);
    }
}

/// Shared end-of-life transition used by tribulation, ascension, breakthrough backlash,
/// and lethal story outcomes (`R2-03 N2`, `S11-P0-1`, `R2-06 P0-C / P1-23`, `RC5A-P0-11`).
pub(crate) fn end_player_life(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    cause: String,
    killer: Option<&str>,
    event_type: &str,
    ascended: bool,
) {
    let was_life_over = ctx.session.life_over;
    let estate = ctx.db.ledger.balance(&ctx.holder_of(pid)).max(0.0);
    let killer_clean = killer.map(str::trim).filter(|s| !s.is_empty());
    let killer_id = killer_clean.and_then(|s| s.parse::<PersonId>().ok());
    if event_type == "player_event_death" {
        let abs_season = i64::from(ctx.year) * 4 + i64::from(ctx.season);
        crate::actions::combat_settle_life::pop_fatal_event_duel_scar(
            ctx.db, pid, killer_id, abs_season,
        );
    }
    let snap = ctx.db.people.get(pid).cloned();
    ctx.db.mutate_person(pid, |p| {
        p.alive = false;
        p.vitality = if ascended { p.vitality } else { 0.0 };
        p.death_cause = Some(cause.clone());
        p.death_year = Some(i64::from(ctx.year));
        p.estate_at_death = Some(json!(estate));
        p.extras
            .insert("death_season".to_owned(), json!(ctx.season));
        if let Some(k) = killer_clean {
            p.extras
                .insert("last_death_killer".to_owned(), Value::String(k.to_owned()));
        }
        if ascended {
            p.extras.insert("ascended".to_owned(), Value::Bool(true));
            p.extras.insert(
                "ending_kind".to_owned(),
                Value::String("ascension".to_owned()),
            );
            // Mirror v1 `session_succession.gd:178` & `game_session.gd:9414`: record ascension milestones.
            let mut ms = p
                .player_milestones
                .as_ref()
                .and_then(Value::as_object)
                .cloned()
                .unwrap_or_default();
            ms.insert("ascended_upper_realm".to_owned(), Value::Bool(true));
            ms.insert("player_ascended".to_owned(), Value::Bool(true));
            p.player_milestones = Some(Value::Object(ms));
        }
    });

    let defer_for_continue_heir = ctx.session.playthrough_mode == "continue";
    settle_player_death_world_effects(PlayerDeathSettlement {
        db: ctx.db,
        gd: ctx.game_data,
        pid,
        year: ctx.year,
        season: ctx.season,
        cause: &cause,
        killer_id,
        defer_for_continue_heir,
        ties_cfg: None,
        econ_cfg: None,
    });

    ctx.session.life_over = true;
    ctx.session.epitaph.clone_from(&cause);
    ctx.session.pending_event = Value::Null;
    sim_story::events::pulse::clear_pending_event(ctx.db);
    ctx.session.pending_meta = Value::Null;
    ctx.session.pending_mercy = Value::Null;
    ctx.session.pending_perk_offer.clear();
    ctx.session.pending_perk_context.clear();
    ctx.session.pending_way_glimpse = Value::Null;
    ctx.session.pending_tribulation_reward = Value::Null;
    ctx.session.playthrough_status = if ctx.session.playthrough_mode == "continue" {
        "succession".to_owned()
    } else {
        "ended".to_owned()
    };

    if !was_life_over {
        if let Some(person) = snap.as_ref() {
            credit_player_death_karma_checked(ctx.db, ctx.game_data, ctx.session, person, ascended);
        }
        if let Some(eid) = EventId::from_u32(ctx.db.alloc_id("events")) {
            ctx.db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some(event_type.to_owned()),
                    text: cause,
                    news: Some(true),
                    people: vec![Value::String(pid.to_string())],
                    ..EventRecord::default()
                },
            );
        }
    }
    ctx.db.rebuild_indices();
}
