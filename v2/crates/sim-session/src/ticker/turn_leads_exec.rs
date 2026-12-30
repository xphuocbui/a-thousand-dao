//! Execution helpers for actionable `mission()` contracts, `explore()` guarded loot/leads,
//! and live duel playback capture (`T-060`). Split from `turn_leads.rs` (`<= 780` LOC).

use serde_json::{Value, json};
use sim_api::{FightPlaybackView, MissionContractDto};
use sim_combat::types::{Constants, FightResult, Profile};
use sim_core::{EventId, ItemId, PersonId, PlaceId};
use sim_data::{EventRecord, GameData, ItemRecord, PersonRecord};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb, parse_prefixed_id};
use sim_world::sects::members::change_standing;

use super::validate::{
    is_guarded_cache_on_cooldown, match_contract_for_target, match_lead_for_target,
    mission_cap_and_count,
};
use super::{
    EXTRA_GUARDED_CACHE_COOLDOWNS, GUARDED_CACHE_COOLDOWN_SEASONS, TurnVerbLeadReceipt,
    award_first_win_way_mastery, build_local_mission_contracts, make_and_record_duel_meta,
};
use crate::SimHost;
use crate::actions::combat_settle::{
    ExecutedDuel, PlayerDuelSpec, run_and_settle_friendly_spar, run_and_settle_player_duel,
};
use crate::views::fight::fight_sample_spar::{
    PlaybackBuildArgs, build_playback_from_result, is_recording_trib_playbacks,
    push_recorded_trib_playback,
};

/// Share of the normal injury vitality loss taken by a spar's loser (`interaction_service.gd`).
const SPAR_LOSS_SHARE: f64 = 0.50;

/// Non-lethal spar loss (`RC15-5A-51`, AC-NI-17): the loser drops half the normal injury share of
/// vitality, never below the vitality floor.
pub(crate) fn apply_spar_loss(db: &mut WorldDb, gd: &GameData, loser: PersonId) {
    let loss_pct = gd
        .session_actions
        .sections
        .get("mission")
        .and_then(|m| m.get("injury_khi_huyet_loss_pct")?.as_f64())
        .unwrap_or(20.0);
    if let Some(p) = db.people.get_mut(loser) {
        let floor = sim_rules::character::rules::vitality_floor(gd).min(p.vitality);
        p.vitality = (p.vitality - loss_pct / 100.0 * SPAR_LOSS_SHARE).max(floor);
    }
}

/// Bundled inputs for [`capture_live_duel_playback`] (zero `#[allow(clippy::too_many_arguments)]`).
pub(crate) struct LiveDuelCaptureArgs<'a> {
    pub fight_id: &'a str,
    pub seed: u64,
    pub res: &'a FightResult,
    pub a_rec: &'a PersonRecord,
    pub b_rec: &'a PersonRecord,
    pub pa: &'a Profile,
    pub pb: &'a Profile,
    pub k: &'a Constants,
    pub db: &'a WorldDb,
    pub gd: &'a GameData,
}

/// Captures a live [`FightPlaybackView`] from a compiled 1v1 duel and forwards it to the active
/// `TribPlaybackScope` when recording (`T-060`).
pub(crate) fn capture_live_duel_playback(args: LiveDuelCaptureArgs<'_>) -> FightPlaybackView {
    let pb_view = build_playback_from_result(PlaybackBuildArgs {
        fight_id: args.fight_id.to_owned(),
        seed: args.seed,
        res: args.res,
        a_rec: args.a_rec,
        b_rec: args.b_rec,
        pa: args.pa,
        pb: args.pb,
        k: args.k,
        db: args.db,
        gd: args.gd,
        tribulation_boss_id: None,
        ironman_lethal: false,
        lang: crate::views::Lang::En,
    });
    if is_recording_trib_playbacks() {
        push_recorded_trib_playback(pb_view.clone());
    }
    pb_view
}

/// Bundled inputs for [`finish_friendly_spar_outcome`].
pub(crate) struct FriendlySparArgs<'a> {
    pub pid: PersonId,
    pub npc_id: PersonId,
    pub npc_name: &'a str,
    pub year: i32,
    pub season: u32,
    pub duel: &'a ExecutedDuel,
}

/// Settles friendly spar replay + first-win-per-Way mastery and builds the ack toast (`T-060`).
pub(crate) fn finish_friendly_spar_outcome(
    db: &mut WorldDb,
    session: &mut sim_state::SessionState,
    gd: &GameData,
    args: FriendlySparArgs<'_>,
) -> String {
    let _ = make_and_record_duel_meta(
        db,
        session,
        &args.duel.fight_id,
        args.npc_id,
        args.duel.player_won,
        args.duel.result.t_ms as i32,
        "spar",
    );
    apply_spar_loss(
        db,
        gd,
        if args.duel.player_won {
            args.npc_id
        } else {
            args.pid
        },
    );
    if args.duel.player_won {
        let _ = sim_story::quests::stages::on_defeat_npc(db, args.pid, args.npc_id);
        match award_first_win_way_mastery(
            db,
            Some(gd),
            args.pid,
            args.npc_id,
            args.year,
            args.season,
        ) {
            Some((_, wname)) => format!(
                "You prevailed in a friendly spar with {} and gained first-win mastery over {wname}.",
                args.npc_name
            ),
            None => format!("You prevailed in a friendly spar with {}.", args.npc_name),
        }
    } else {
        format!("{} got the better of you in the spar.", args.npc_name)
    }
}

/// Executes a selected local mission contract (`target_id`) with pre-combat validation,
/// zero-payout defeat handling, and Way mastery (`T-060` / `RC-W6AR2-05/06/08`).
pub(crate) fn exec_mission_contract_verb(
    host: &mut SimHost,
    target_id: Option<&str>,
    sectless_bounty: bool,
    allow_prev_season: bool,
    run_sectless_bounty: fn(&mut SimHost, f64) -> bool,
) -> Result<TurnVerbLeadReceipt, (&'static str, &'static str)> {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return Err(("no_player", "No active embodied player character."));
    };
    let (cur_cnt, max_per_year) = mission_cap_and_count(host, pid);
    if cur_cnt >= max_per_year {
        return Err((
            "mission_cap_reached",
            "Maximum missions completed this year.",
        ));
    }
    if !sectless_bounty {
        let Some(sid) = host.db.people.get(pid).and_then(|p| {
            let sid = p.parsed_sect_id()?;
            host.db
                .sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref() == Some("active"))
                .then_some(sid)
        }) else {
            return Err((
                "no_active_sect",
                "No active sect membership for sect mission.",
            ));
        };
        let st_key = sim_world::sects::members::standing_key(sid, pid);
        if host
            .db
            .standing
            .get(&st_key)
            .is_some_and(|st| st.standing < -10.0)
        {
            return Err((
                "hostile_standing",
                "Your sect standing is too low to accept sect missions.",
            ));
        }
    }

    let chosen = match target_id.map(str::trim).filter(|s| !s.is_empty()) {
        Some(tid) => Some(
            match_contract_for_target(host, pid, tid, allow_prev_season, false)
                .map_err(|(code, _)| (code, "Selected mission contract is unavailable."))?,
        ),
        None => build_local_mission_contracts(
            &host.db,
            host.game_data.as_deref(),
            pid,
            host.year,
            host.season,
        )
        .into_iter()
        .next(),
    };

    let mut receipt = TurnVerbLeadReceipt {
        selected_target_id: chosen.as_ref().map(|c| c.contract_id.clone()),
        ..TurnVerbLeadReceipt::default()
    };

    let is_combat_contract = chosen
        .as_ref()
        .is_some_and(|c| matches!(c.kind.as_str(), "way_spar" | "rogue_hunt"));
    let mut combat_won = false;
    if is_combat_contract {
        if let Some(ref contract) = chosen
            && let Some(opp_s) = contract.adversary_id.as_deref()
            && let Ok(opp_pid) = opp_s.parse::<PersonId>()
            && host.db.people.get(opp_pid).is_some_and(|p| p.alive)
            && let Some(gd) = host.game_data.clone()
        {
            let is_spar = contract.kind == "way_spar";
            let seed_tag = if is_spar {
                "mission_spar"
            } else {
                "mission_duel"
            };
            if let Some((won, fid, mastered)) =
                run_lead_combat(host, &gd, pid, opp_pid, is_spar, seed_tag)
            {
                combat_won = won;
                receipt.fight_id = Some(fid);
                receipt.way_mastery_way_id = mastered;
            }
        }
        if !combat_won {
            // RC-W6AR2-08: Combat defeat pays 0 LT / 0 standing / 0 contrib, spends annual cap
            // so `host_turn_verbs` steps cleanly (never `no_step`), and defers rogue_hunt injury.
            let loss_pct = host
                .game_data
                .as_deref()
                .and_then(|gd| {
                    gd.session_actions
                        .sections
                        .get("mission")?
                        .get("injury_khi_huyet_loss_pct")?
                        .as_f64()
                })
                .unwrap_or(20.0);
            let is_rogue = chosen.as_ref().is_some_and(|c| c.kind == "rogue_hunt");
            if let Some(p) = host.db.people.get_mut(pid) {
                p.extras
                    .insert("mission_year".to_owned(), json!(i64::from(host.year)));
                p.extras
                    .insert("mission_count_year".to_owned(), json!(cur_cnt + 1));
                if is_rogue {
                    let loss = (loss_pct * 0.01).clamp(0.05, 0.50);
                    let prev = p
                        .extras
                        .get("pending_mission_injury")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    p.extras
                        .insert("pending_mission_injury".to_owned(), json!(prev + loss));
                }
            }
            return Ok(receipt);
        }
    }

    let injury_mult = match chosen.as_ref().map(|c| c.kind.as_str()) {
        Some("sect_escort" | "patrol_bounty") => 0.7,
        Some("way_spar") => 0.0,
        Some("rogue_hunt") => 1.6,
        _ => 1.0,
    };
    if sectless_bounty {
        if !run_sectless_bounty(host, injury_mult) {
            return Err((
                "mission_cap_reached",
                "Maximum missions completed this year.",
            ));
        }
    } else {
        crate::ticker::turn_verbs::exec_mission_turn_verb_with_mult(host, injury_mult)?;
    }

    if combat_won
        && let Some(ref contract) = chosen
        && matches!(contract.kind.as_str(), "way_spar" | "rogue_hunt")
    {
        pay_contract_bonus(host, pid, sectless_bounty, contract);
    }
    Ok(receipt)
}

/// Executes a selected exploration lead (`target_id`) including guarded loot & Way spar (`T-060`).
pub(crate) fn exec_explore_lead_verb(
    host: &mut SimHost,
    target_id: Option<&str>,
    allow_prev_season: bool,
) -> TurnVerbLeadReceipt {
    let Ok(pid) = host.session.player_id.parse::<PersonId>() else {
        return TurnVerbLeadReceipt::default();
    };
    let Some(lead_id) = target_id.map(str::trim).filter(|s| s.starts_with("lead:")) else {
        crate::ticker::turn_verbs::exec_explore_turn_verb(host);
        return TurnVerbLeadReceipt::default();
    };
    let Ok(lead) = match_lead_for_target(host, pid, lead_id, allow_prev_season) else {
        crate::ticker::turn_verbs::exec_explore_turn_verb(host);
        return TurnVerbLeadReceipt::default();
    };

    let mut receipt = TurnVerbLeadReceipt {
        selected_target_id: Some(lead.lead_id.clone()),
        ..TurnVerbLeadReceipt::default()
    };
    let abs_s = i64::from(host.year) * 4 + i64::from(host.season);
    match lead.kind.as_str() {
        "guarded_cache" | "way_spar_trial" => {
            let is_spar = lead.kind == "way_spar_trial";
            let mut player_won = false;
            let mut fought = false;
            if let Some(opp_s) = lead.adversary_id.as_deref()
                && let Ok(opp_pid) = opp_s.parse::<PersonId>()
                && host.db.people.get(opp_pid).is_some_and(|p| p.alive)
                && let Some(gd) = host.game_data.clone()
            {
                let tag = if is_spar {
                    "explore_spar"
                } else {
                    "explore_guard"
                };
                if let Some((won, fid, mastered)) =
                    run_lead_combat(host, &gd, pid, opp_pid, is_spar, tag)
                {
                    fought = true;
                    player_won = won;
                    receipt.fight_id = Some(fid);
                    receipt.way_mastery_way_id = mastered;
                }
            }
            if !is_spar && fought {
                let on_cd = host
                    .db
                    .people
                    .get(pid)
                    .is_some_and(|p| is_guarded_cache_on_cooldown(p, &lead.place_id, abs_s));
                if player_won && !on_cd {
                    grant_guarded_cache_loot(host, pid, &lead.place_id, lead.reward_lt_est);
                    stamp_guarded_cache_cooldown(host, pid, &lead.place_id, abs_s);
                } else if !player_won && let Some(p) = host.db.people.get_mut(pid) {
                    let prev = p
                        .extras
                        .get("pending_mission_injury")
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    p.extras
                        .insert("pending_mission_injury".to_owned(), json!(prev + 0.12));
                }
            }
        }
        "ruin_delve" => {
            let cfg = host
                .game_data
                .as_deref()
                .map(sim_story::agency::config_loader::dynamic_ages_config_from_game_data)
                .unwrap_or_default();
            let mk = local_pool_market_key(host, pid);
            let res = sim_story::agency::resolve_ruin_delve(
                &mut host.db,
                &lead.place_id,
                pid,
                mk.as_deref(),
                lead.reward_lt_est.max(20.0),
                &cfg,
            );
            if !res.ok {
                crate::ticker::turn_verbs::exec_explore_turn_verb(host);
            }
        }
        _ => crate::ticker::turn_verbs::exec_explore_turn_verb(host),
    }
    receipt
}

fn stamp_guarded_cache_cooldown(host: &mut SimHost, pid: PersonId, place_id: &str, abs_s: i64) {
    let Some(p) = host.db.people.get_mut(pid) else {
        return;
    };
    let mut map = p
        .extras
        .get(EXTRA_GUARDED_CACHE_COOLDOWNS)
        .and_then(Value::as_object)
        .cloned()
        .unwrap_or_default();
    map.retain(|_, v| v.as_i64().is_some_and(|n| n > abs_s));
    map.insert(
        place_id.to_owned(),
        json!(abs_s + GUARDED_CACHE_COOLDOWN_SEASONS),
    );
    p.extras
        .insert(EXTRA_GUARDED_CACHE_COOLDOWNS.to_owned(), Value::Object(map));
}

fn run_lead_combat(
    host: &mut SimHost,
    gd: &GameData,
    pid: PersonId,
    opp_pid: PersonId,
    is_spar: bool,
    seed_tag: &str,
) -> Option<(bool, String, Option<String>)> {
    let abs_s = i64::from(host.year) * 4 + i64::from(host.season);
    let load_ways = host
        .db
        .people
        .get(pid)
        .is_some_and(|p| p.way_nodes_open.is_some());
    let graphs = host.graph_cache.compile_graphs(load_ways, None);
    let spec = PlayerDuelSpec {
        player_pid: pid,
        opponent_pid: opp_pid,
        situation: "foreseen",
        no_heal: false,
        pure_arena: false,
        save_meters: !is_spar,
        mark_fight_end_hook: true,
        seed_tag,
        ground_tags: &[],
    };
    let duel = if is_spar {
        run_and_settle_friendly_spar(&mut host.db, gd, graphs, host.seed, abs_s, &spec)?
    } else {
        run_and_settle_player_duel(&mut host.db, gd, graphs, host.seed, abs_s, &spec)?
    };
    let _ = make_and_record_duel_meta(
        &host.db,
        &mut host.session,
        &duel.fight_id,
        opp_pid,
        duel.player_won,
        duel.result.t_ms as i32,
        seed_tag,
    );
    if let Some(pb) = duel.playback {
        host.store_fight_playback(pb);
    }
    if is_spar {
        apply_spar_loss(
            &mut host.db,
            gd,
            if duel.player_won { opp_pid } else { pid },
        );
    }
    let mut mastered = None;
    if duel.player_won {
        let _ = sim_story::quests::stages::on_defeat_npc(&mut host.db, pid, opp_pid);
        if let Some((wid, _)) = award_first_win_way_mastery(
            &mut host.db,
            Some(gd),
            pid,
            opp_pid,
            host.year,
            host.season,
        ) {
            mastered = Some(wid);
        }
    }
    Some((duel.player_won, duel.fight_id, mastered))
}

fn pay_contract_bonus(
    host: &mut SimHost,
    pid: PersonId,
    sectless_bounty: bool,
    contract: &MissionContractDto,
) {
    let extra_mult = if contract.kind == "rogue_hunt" {
        0.45
    } else {
        0.20
    };
    let bonus_lt = (contract.reward_lt * (extra_mult / (1.0 + extra_mult))).max(0.0);
    if bonus_lt <= 0.0 {
        return;
    }
    if !sectless_bounty && let Some(sid) = host.db.people.get(pid).and_then(|p| p.parsed_sect_id())
    {
        let pay = bonus_lt.min(host.db.ledger.balance(&Holder::Sect(sid)).max(0.0));
        if pay > 0.0 {
            let _ = host.db.ledger.transfer(
                &Holder::Sect(sid),
                &Holder::Player,
                pay,
                &MoneyCause::Moved("mission_contract_bonus".to_owned()),
            );
        }
        let r_idx = host
            .db
            .people
            .get(pid)
            .map_or(0.0, |p| p.realm_index.clamp(0, 4) as f64);
        let base_ct = 10.0 + r_idx * 5.0;
        let st_d = if contract.kind == "rogue_hunt" {
            2.0
        } else {
            1.0
        };
        let ct_d = (contract.contrib_gain - base_ct).max(0.0);
        let _ = change_standing(&mut host.db, sid, pid, st_d, ct_d);
    } else if let Some(mk) = local_pool_market_key(host, pid) {
        let holder = Holder::Pool(MarketKey(mk));
        let pay = bonus_lt.min(host.db.ledger.balance(&holder).max(0.0));
        if pay > 0.0 {
            let _ = host.db.ledger.transfer(
                &holder,
                &Holder::Player,
                pay,
                &MoneyCause::Moved("bounty_contract_bonus".to_owned()),
            );
        }
    }
}

fn grant_guarded_cache_loot(host: &mut SimHost, pid: PersonId, place_s: &str, est_lt: f64) {
    if let Some(lid) = parse_prefixed_id::<PlaceId>("l", place_s) {
        let herb_id = host
            .db
            .places
            .get(lid)
            .and_then(|pl| pl.herb_site.as_ref()?.main_herb.clone())
            .filter(|s| !s.is_empty())
            .or_else(|| {
                host.game_data.as_deref().and_then(|gd| {
                    gd.items_herbs
                        .herbs
                        .iter()
                        .next()
                        .map(|(_, _, h)| h.id.clone())
                })
            })
            .unwrap_or_else(|| "ngung_khi_thao".to_owned());
        let (name, val, mature) = host
            .game_data
            .as_deref()
            .and_then(|gd| gd.items_herbs.herbs.get_by_key(&herb_id))
            .map_or_else(
                || (herb_id.clone(), 16.0, 10.0),
                |h| {
                    (
                        h.name.clone(),
                        h.base_value.max(1.0),
                        h.mature_years.max(1.0),
                    )
                },
            );
        if let Some(iid) = ItemId::from_u32(host.db.alloc_id("items")) {
            host.db.upsert_item(
                iid,
                ItemRecord {
                    id: iid.to_string(),
                    template_id: Some(herb_id.clone()),
                    name: Some(name),
                    kind: Some("herb".to_owned()),
                    owner_id: Some(pid.to_string()),
                    qty: Some(2.0),
                    age: Some((mature * 2.0 * 10.0).round() / 10.0),
                    value: Some(val),
                    ..ItemRecord::default()
                },
            );
            crate::codex_discovery::note_herb(&mut host.session, &host.db, &herb_id, "seen");
        }
    }
    if est_lt > 0.0
        && let Some(mk) = local_pool_market_key(host, pid)
    {
        let mkey = MarketKey(mk);
        let floor = host.db.ledger.pool_reserve_floor(&mkey);
        let _ = host.db.ledger.transfer_above_floor(
            &Holder::Pool(mkey),
            &Holder::Player,
            est_lt,
            floor,
            &MoneyCause::Moved("explore_guarded_cache".to_owned()),
        );
    }
    if let Some(eid) = EventId::from_u32(host.db.alloc_id("events")) {
        host.db.upsert_event(
            eid,
            EventRecord {
                id: eid.to_string(),
                year: i64::from(host.year),
                season: i64::from(host.season),
                event_type: Some("explore_guarded_cache".to_owned()),
                text: format!("Overcame the guardian and claimed a spirit cache at {place_s}."),
                news: Some(true),
                people: vec![Value::String(pid.to_string())],
                places: vec![Value::String(place_s.to_owned())],
                ..EventRecord::default()
            },
        );
    }
}

fn local_pool_market_key(host: &SimHost, pid: PersonId) -> Option<String> {
    let loc = host.db.people.get(pid)?.location_id.as_deref()?;
    let lid = parse_prefixed_id::<PlaceId>("l", loc)?;
    let pl = host.db.places.get(lid)?;
    let has_mk = |s: &str| !s.is_empty() && host.db.markets.contains_key(&format!("mk:{s}"));
    pl.sect_id
        .as_deref()
        .filter(|s| has_mk(s))
        .map(str::to_owned)
        .or_else(|| {
            pl.holder
                .as_ref()
                .and_then(Value::as_str)
                .filter(|s| has_mk(s))
                .map(str::to_owned)
        })
        .or_else(|| {
            let rid = pl.region_id.as_deref().filter(|s| !s.is_empty())?;
            let mk = sim_world::economy::market_of_region(&host.db, rid);
            host.db
                .markets
                .contains_key(&mk)
                .then(|| mk.strip_prefix("mk:").unwrap_or(&mk).to_owned())
        })
}

/// Combat pill-belt capacity: `1 + free_slots.pill` from the sheet, held effects, and worn named items.
pub(crate) fn belt_capacity_for_person(
    person: &PersonRecord,
    db: &WorldDb,
    gd: &GameData,
    sheet: &sim_rules::character::stat_sheet::StatSheet,
) -> usize {
    let mut names: Vec<&str> = sheet.held_effects().iter().map(String::as_str).collect();
    for raw in crate::views::equipped_slot_map(person).values() {
        let effects = crate::actions::parse_item_id(raw)
            .and_then(|iid| db.items.get(iid))
            .filter(|it| crate::actions::combat_settle::is_free_stock(it, &person.id))
            .and_then(|it| gd.combat_items.get_by_key(it.named.as_deref()?));
        if let Some(cit) = effects {
            names.extend(cit.effects.iter().filter_map(sim_data::DataVal::as_str));
        }
    }
    let mut seen: Vec<&str> = Vec::new();
    let mut extra = sim_core::gmath::floori(sheet.total("free_slots_pill")).max(0);
    for raw in names {
        let short = raw.split(" (").next().unwrap_or(raw);
        if seen.contains(&short) {
            continue;
        }
        seen.push(short);
        if let Some(ed) = gd.combat_effects.get_by_key(short).filter(|e| !e.not_run) {
            extra += ed
                .free_slots
                .iter()
                .filter(|(k, _)| k.as_str() == "pill")
                .map(|(_, &n)| (n as i64).max(0))
                .sum::<i64>();
        }
    }
    1 + usize::try_from(extra).unwrap_or(0)
}
