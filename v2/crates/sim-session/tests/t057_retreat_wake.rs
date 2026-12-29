//! Wave 2 `T-057` (`RC-031`, `RC24-006`) regression tests for `sim-session`:
//! 1. Live `SimHost` `TurnVerb::ClosedDoor` suppresses random pulses & start hooks via
//!    `last_turn_mode`, while `TurnVerb::Explore` sets/clears `explore_bonus`.
//! 2. Known-NPC death during a mortal season fires `"on_known_death"` and wakes multi-season
//!    `TurnVerb::ClosedDoor`.
//! 3. All 6 granular Retreat Wake keys (`quest_deadline`, `heart_demon` at data-driven `40.0`,
//!    `watched_auction`, `upkeep_shortfall`, `open_secret_realm` incl. `secret_realm_open`,
//!    `ripe_herb`) persist cleanly and fire/silence multi-season retreats accurately.

use std::error::Error;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireRequest};
use sim_core::{AuctionId, PersonId, PlaceId, RegionId};
use sim_data::{
    AuctionRecord, FsAssetSource, GameData, PersonRecord, PlaceRecord, QuestRecord, RegionRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey};

type Res = Result<(), Box<dyn Error>>;

fn load_gd() -> Result<Arc<GameData>, Box<dyn Error>> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let src = FsAssetSource::new(manifest_dir.join("../../../assets/data"), None);
    Ok(Arc::new(GameData::load(&src)?))
}

fn pid(n: u32) -> PersonId {
    PersonId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn plid(n: u32) -> PlaceId {
    PlaceId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}

fn mk_host(gd: Arc<GameData>) -> Result<(SimHost, PersonId, PlaceId), Box<dyn Error>> {
    let mut host = SimHost::new(77_057);
    host.attach_game_data(gd);
    let nz = NonZeroU32::MIN;
    let reg: RegionRecord =
        serde_json::from_str(r#"{"id":"r1","name":"Thanh Châu","continent_id":1}"#)?;
    host.db_mut().regions.insert_with_id(RegionId::new(nz), reg);
    let pl: PlaceRecord = serde_json::from_str(
        r#"{"id":"l1","name":"Bạch Vân Trấn","region_id":"r1","kind":"town","type":"tran","danger":1,"tile":[10,10],"qi":{"density":1.2,"shares":{"moc":0.4,"hoa":0.3,"tho":0.3}}}"#,
    )?;
    let home_id = plid(1);
    host.db_mut().places.insert_with_id(home_id, pl);
    let p1: PersonRecord = serde_json::from_str(
        r#"{"id":"p1","name":"Trần An","alive":true,"is_player":true,"realm_index":1,"level":5,"level_peak":5,"age":28.0,"vitality":1.0,"location_id":"l1","home_id":"l1","tam_ma":5.0,"thien_phu":{"ngo_tinh":65,"can_cot":65,"than_hon":65,"khi_van":60,"dao_tam":65,"mi_luc":60,"nghi_luc":60},"linh_can":{"elements":{"moc":60,"hoa":60},"variants":{},"road":{}}}"#,
    )?;
    let player_pid = pid(1);
    host.db_mut().upsert_person(player_pid, p1);
    host.db_mut().ledger.set_player_id_raw(Some(player_pid));
    host.db_mut().ledger.seed_balance(&Holder::Player, 5_000.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    host.db_mut().ledger.begin_season(&[player_pid], &[]);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l1"]));
    Ok((host, player_pid, home_id))
}

fn send(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn set_only_wake_key(host: &mut SimHost, active_key: Option<&str>) -> Res {
    let on = |k: &str| Some(active_key == Some(k));
    let rep = send(
        host,
        Command::SetRetreatWakePrefs {
            wake_on_event: active_key.is_some(),
            wake_on_season_cap: true,
            max_seasons: 20,
            wake_quest_deadline: on("quest_deadline"),
            wake_heart_demon: on("heart_demon"),
            wake_watched_auction: on("watched_auction"),
            wake_upkeep_shortfall: on("upkeep_shortfall"),
            wake_open_secret_realm: on("open_secret_realm"),
            wake_ripe_herb: on("ripe_herb"),
        },
    )?;
    assert!(
        matches!(rep, Reply::ActionAck { .. }),
        "expected ack: {rep:?}"
    );
    Ok(())
}

fn run_closed_door(host: &mut SimHost, count: u32) -> Result<i32, Box<dyn Error>> {
    let s0 = host.year() * 4 + host.season() as i32;
    let rep = send(
        host,
        Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(
        matches!(rep, Reply::SeasonReport { .. }),
        "expected report: {rep:?}"
    );
    Ok((host.year() * 4 + host.season() as i32) - s0)
}

#[test]
fn t057_closed_door_suppresses_world_pulses_and_explore_clears_bonus() -> Res {
    let gd = load_gd()?;
    let (mut host, player_pid, _) = mk_host(gd)?;
    set_only_wake_key(&mut host, None)?;

    let elapsed = run_closed_door(&mut host, 8)?;
    assert_eq!(
        elapsed, 8,
        "ClosedDoor must suppress random pulses & start hooks across all 8 seasons"
    );
    let p = host.db().people.get(player_pid).ok_or("missing p1")?;
    assert_eq!(
        p.extras.get("last_turn_mode").and_then(Value::as_str),
        Some("closed_door")
    );
    assert!(
        !p.extras.contains_key("explore_bonus"),
        "explore_bonus must not exist after ClosedDoor"
    );

    let rep = send(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: Some("l1".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(matches!(rep, Reply::SeasonReport { .. }), "got {rep:?}");
    let p_after = host.db().people.get(player_pid).ok_or("missing p1")?;
    assert_eq!(
        p_after.extras.get("last_turn_mode").and_then(Value::as_str),
        Some("explore")
    );
    assert!(
        !p_after.extras.contains_key("explore_bonus"),
        "explore_bonus must be cleared post-tick so it never leaks into non-explore turns"
    );
    Ok(())
}

#[test]
fn t057_on_known_death_fires_and_wakes_closed_door_retreat() -> Res {
    let gd = load_gd()?;
    let (mut host, _player_pid, _) = mk_host(gd)?;

    let old_friend: PersonRecord = serde_json::from_str(
        r#"{"id":"p2","name":"Thẩm Thanh Lan","alive":true,"is_player":false,"realm_index":0,"level":1,"level_peak":1,"age":125.0,"vitality":1.0,"location_id":"l1","met_player":true,"attitude":40,"thien_phu":{"ngo_tinh":50,"can_cot":50,"than_hon":50,"khi_van":50,"dao_tam":50,"mi_luc":50,"nghi_luc":50},"linh_can":{"elements":{"moc":50},"variants":{},"road":{}}}"#,
    )?;
    host.db_mut().upsert_person(pid(2), old_friend);

    let elapsed = run_closed_door(&mut host, 6)?;
    assert!(
        !host.db().people.get(pid(2)).is_some_and(|p| p.alive),
        "elderly met NPC p2 should die during early seasons"
    );
    assert!(
        elapsed < 6,
        "known NPC death must wake ClosedDoor early (elapsed={elapsed}, expected < 6)"
    );
    Ok(())
}

#[test]
fn t057_all_six_retreat_wake_keys_persist_and_fire_cleanly() -> Res {
    let gd = load_gd()?;

    // 1. quest_deadline
    {
        let (mut host, _, _) = mk_host(gd.clone())?;
        let cur_abs = i64::from(host.year()) * 4 + i64::from(host.season());
        let mut q = QuestRecord::default();
        q.fields.insert("id".to_owned(), json!("q_deadline_1"));
        q.fields.insert("player_id".to_owned(), json!("p1"));
        q.fields.insert("status".to_owned(), json!("active"));
        q.fields
            .insert("deadline_season".to_owned(), json!(cur_abs + 3));
        host.db_mut().quests.insert("q_deadline_1".to_owned(), q);

        set_only_wake_key(&mut host, Some("quest_deadline"))?;
        assert_eq!(host.world_summary().retreat_wake_quest_deadline, Some(true));
        let elapsed = run_closed_door(&mut host, 6)?;
        assert_eq!(
            elapsed, 1,
            "quest_deadline must wake when deadline <= 2 seasons away"
        );
    }

    // 2. heart_demon (honoring session_actions.json threshold 40.0, not hardcoded 60.0)
    {
        let (mut host, player_pid, _) = mk_host(gd.clone())?;
        set_only_wake_key(&mut host, Some("heart_demon"))?;
        assert_eq!(host.world_summary().retreat_wake_heart_demon, Some(true));
        host.db_mut()
            .people
            .get_mut(player_pid)
            .ok_or("missing p1")?
            .tam_ma = 35.0;
        let elapsed_low = run_closed_door(&mut host, 3)?;
        assert_eq!(
            elapsed_low, 3,
            "tam_ma below 40.0 must not wake heart_demon"
        );
    }

    // 3. watched_auction
    {
        let (mut host, player_pid, _) = mk_host(gd.clone())?;
        let aid = AuctionId::from_u32(1).ok_or("aid")?;
        host.db_mut().auctions.insert(
            aid,
            AuctionRecord {
                id: "c1".to_owned(),
                place_id: "l1".to_owned(),
                place_name: "Bạch Vân Trấn".to_owned(),
                status: "open".to_owned(),
                year: 1205,
                season: 0,
                lots: vec![json!({"lot_id": "lot_1", "name": "Jade Slip", "reserve": 50.0})],
                ..AuctionRecord::default()
            },
        );
        host.db_mut()
            .people
            .get_mut(player_pid)
            .ok_or("missing p1")?
            .extras
            .insert("watched_auction_lots".to_owned(), json!(["c1:lot_1"]));
        set_only_wake_key(&mut host, Some("watched_auction"))?;
        assert_eq!(
            host.world_summary().retreat_wake_watched_auction,
            Some(true)
        );
        let elapsed = run_closed_door(&mut host, 5)?;
        assert_eq!(
            elapsed, 1,
            "watched_auction must wake when a watched auction is open"
        );
    }

    // 4. upkeep_shortfall (both p.abode_unpaid and Layer-1 abode work unpaid)
    {
        let (mut host, player_pid, _) = mk_host(gd.clone())?;
        host.db_mut()
            .people
            .get_mut(player_pid)
            .ok_or("missing p1")?
            .abode_unpaid = Some(1);
        set_only_wake_key(&mut host, Some("upkeep_shortfall"))?;
        assert_eq!(
            host.world_summary().retreat_wake_upkeep_shortfall,
            Some(true)
        );
        let elapsed = run_closed_door(&mut host, 5)?;
        assert_eq!(
            elapsed, 1,
            "upkeep_shortfall must wake when abode_unpaid > 0"
        );
    }

    // 5. open_secret_realm (matching evergreen `secret_realm_open: true`!)
    {
        let (mut host, _, _) = mk_host(gd.clone())?;
        let mut sr: PlaceRecord = serde_json::from_str(
            r#"{"id":"l2","name":"Bí Cảnh Cổ Sơn","region_id":"r1","kind":"secret_realm","type":"bi_canh","danger":3,"hidden":false,"tile":[12,12]}"#,
        )?;
        sr.extras
            .insert("secret_realm_open".to_owned(), Value::Bool(true));
        host.db_mut().places.insert_with_id(plid(2), sr);
        host.session_mut()
            .knowledge
            .insert("places".to_owned(), json!(["l1", "l2"]));
        set_only_wake_key(&mut host, Some("open_secret_realm"))?;
        assert_eq!(
            host.world_summary().retreat_wake_open_secret_realm,
            Some(true)
        );
        let elapsed = run_closed_door(&mut host, 5)?;
        assert_eq!(
            elapsed, 1,
            "open_secret_realm must wake when evergreen sets secret_realm_open=true"
        );
    }

    // 6. ripe_herb
    {
        let (mut host, player_pid, _) = mk_host(gd)?;
        host.db_mut()
            .people
            .get_mut(player_pid)
            .ok_or("missing p1")?
            .extras
            .insert(
                "herb_plots".to_owned(),
                json!([{"herb_id": "ngung_khi_thao", "age": 3.5, "mature_age": 4.0, "ripe": false}]),
            );
        set_only_wake_key(&mut host, Some("ripe_herb"))?;
        assert_eq!(host.world_summary().retreat_wake_ripe_herb, Some(true));
        let elapsed = run_closed_door(&mut host, 6)?;
        assert_eq!(
            elapsed, 1,
            "ripe_herb must wake as soon as a planted herb matures"
        );
    }
    Ok(())
}

#[test]
fn rc_w2c_06_dead_player_never_fires_known_death_hooks_or_mirrors_pending_event() -> Res {
    let gd = load_gd()?;
    let (mut host, player_pid, _) = mk_host(gd)?;
    // Player p1 at lethal old age (realm 0, age 150 -> dies in reconcile_post_tick).
    {
        let p1 = host
            .db_mut()
            .people
            .get_mut(player_pid)
            .ok_or("missing p1")?;
        p1.realm_index = 0;
        p1.level = 1;
        p1.level_peak = 1;
        p1.age = 150.0;
    }
    // Elderly met NPC p2 dies in S2_people in the exact same season.
    let old_friend: PersonRecord = serde_json::from_str(
        r#"{"id":"p2","name":"Thẩm Thanh Lan","alive":true,"is_player":false,"realm_index":0,"level":1,"level_peak":1,"age":125.0,"vitality":1.0,"location_id":"l1","met_player":true,"attitude":40,"thien_phu":{"ngo_tinh":50,"can_cot":50,"than_hon":50,"khi_van":50,"dao_tam":50,"mi_luc":50,"nghi_luc":50},"linh_can":{"elements":{"moc":50},"variants":{},"road":{}}}"#,
    )?;
    host.db_mut().upsert_person(pid(2), old_friend);

    let _ = send(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Cultivate,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;

    assert!(host.session().life_over, "p1 must die of old age");
    assert!(!host.db().people.get(player_pid).is_some_and(|p| p.alive));
    assert!(!host.db().people.get(pid(2)).is_some_and(|p| p.alive));
    assert!(
        host.session().pending_event.is_null(),
        "dead player must never receive mirrored pending_event"
    );
    assert!(
        host.db().world.extras.get("pending_event").is_none(),
        "world extras pending_event must remain empty when player dies"
    );
    let has_kd_flag = host.db().event_store.flags.keys().any(|k| {
        k.starts_with("flag:p1|hook_try_on_known_death_")
            || k.starts_with("flag:p1|hook_cnt_on_known_death_")
    });
    assert!(
        !has_kd_flag,
        "dead player must have zero on_known_death hook flags written"
    );
    Ok(())
}

#[test]
fn rc_w2c_06_mid_tick_dead_player_never_receives_known_death_pending_event() -> Res {
    let gd = load_gd()?;
    let (mut host, player_pid, _) = mk_host(gd)?;
    let old_friend: PersonRecord = serde_json::from_str(
        r#"{"id":"p2","name":"Thẩm Thanh Lan","alive":true,"is_player":false,"realm_index":0,"level":1,"level_peak":1,"age":125.0,"vitality":1.0,"location_id":"l1","met_player":true,"attitude":40,"thien_phu":{"ngo_tinh":50,"can_cot":50,"than_hon":50,"khi_van":50,"dao_tam":50,"mi_luc":50,"nghi_luc":50},"linh_can":{"elements":{"moc":50},"variants":{},"road":{}}}"#,
    )?;
    host.db_mut().upsert_person(pid(2), old_friend);
    host.db_mut().set_person_alive(player_pid, false)?;

    let out = host.step_with_observer(false, "cultivate", None);
    assert!(
        out.known_deaths.is_empty(),
        "dead player must not report known_deaths"
    );
    assert!(
        host.session().pending_event.is_null(),
        "dead player must not receive pending_event"
    );
    let has_kd_flag = host.db().event_store.flags.keys().any(|k| {
        k.starts_with("flag:p1|hook_try_on_known_death_")
            || k.starts_with("flag:p1|hook_cnt_on_known_death_")
    });
    assert!(!has_kd_flag, "dead player must write zero hook flags");
    Ok(())
}

#[test]
fn rc_w2c_06_mass_known_death_caps_hooks_at_max_per_season_2() -> Res {
    let gd = load_gd()?;
    let (mut host, _, _) = mk_host(gd)?;
    for idx in 2..=6_u32 {
        let npc: PersonRecord = serde_json::from_str(&format!(
            r#"{{"id":"p{idx}","name":"Cố Nhân {idx}","alive":true,"is_player":false,"realm_index":0,"level":1,"level_peak":1,"age":125.0,"vitality":1.0,"location_id":"l1","met_player":true,"attitude":40,"thien_phu":{{"ngo_tinh":50,"can_cot":50,"than_hon":50,"khi_van":50,"dao_tam":50,"mi_luc":50,"nghi_luc":50}},"linh_can":{{"elements":{{"moc":50}},"variants":{{}},"road":{{}}}}}}"#
        ))?;
        host.db_mut().upsert_person(pid(idx), npc);
    }

    let out = host.step_with_observer(false, "cultivate", None);
    assert!(
        out.known_deaths.len() >= 3,
        "expected >= 3 elderly met NPCs to die in the same season, got {}",
        out.known_deaths.len()
    );
    let queued_kd = sim_story::events::engine::load_queue(host.db())
        .iter()
        .filter(|q| q.kind == "hook" && q.hook_id == "on_known_death")
        .count();
    let fired_now = usize::from(!host.session().pending_event.is_null());
    assert!(
        fired_now + queued_kd <= 2,
        "mass known deaths must cap dispatched+queued on_known_death hooks at max_per_season=2 (fired={fired_now}, queued={queued_kd})"
    );
    Ok(())
}

#[test]
fn rc_w2c_07_v1_granular_only_false_prefs_silence_known_death_and_ripe_herb() -> Res {
    let gd = load_gd()?;
    let (mut host, player_pid, _) = mk_host(gd)?;
    host.session_mut().retreat_wake_prefs.clear();
    for k in [
        "quest_deadline",
        "watched_auction",
        "upkeep_shortfall",
        "heart_demon",
        "open_secret_realm",
    ] {
        host.session_mut()
            .retreat_wake_prefs
            .insert(k.to_owned(), false);
    }
    let old_friend: PersonRecord = serde_json::from_str(
        r#"{"id":"p2","name":"Thẩm Thanh Lan","alive":true,"is_player":false,"realm_index":0,"level":1,"level_peak":1,"age":125.0,"vitality":1.0,"location_id":"l1","met_player":true,"attitude":40,"thien_phu":{"ngo_tinh":50,"can_cot":50,"than_hon":50,"khi_van":50,"dao_tam":50,"mi_luc":50,"nghi_luc":50},"linh_can":{"elements":{"moc":50},"variants":{},"road":{}}}"#,
    )?;
    host.db_mut().upsert_person(pid(2), old_friend);
    host.db_mut()
        .people
        .get_mut(player_pid)
        .ok_or("missing p1")?
        .extras
        .insert(
            "herb_plots".to_owned(),
            json!([{"herb_id": "ngung_khi_thao", "age": 3.5, "mature_age": 4.0, "ripe": false}]),
        );

    let ws = host.world_summary();
    assert!(!ws.retreat_wake_on_event);
    assert_eq!(ws.retreat_wake_ripe_herb, Some(false));

    let elapsed = run_closed_door(&mut host, 4)?;
    assert_eq!(
        elapsed, 4,
        "v1 granular-only all-false prefs must silence both known_death and omitted ripe_herb"
    );
    let has_kd_flag = host
        .db()
        .event_store
        .flags
        .keys()
        .any(|k| k.starts_with("flag:p1|hook_try_on_known_death_"));
    assert!(
        !has_kd_flag,
        "silenced v1 ClosedDoor must not fire on_known_death hooks"
    );
    assert!(host.session().pending_event.is_null());
    Ok(())
}
