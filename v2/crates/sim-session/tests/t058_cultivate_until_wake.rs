//! Wave 4A `T-058` regression tests: "Cultivate Until Something Matters" open multi-season
//! `TurnVerb::Cultivate` loop keeping random events ON (`mode == "cultivate"`) and cleanly
//! stopping with a structured `TurnLoopReceiptDto` on:
//! 1. Breakthrough bottleneck (`"breakthrough_bottleneck"`)
//! 2. Critical health / fresh injury (`"critical_health"`)
//! 3. Low lifespan warning (`"low_lifespan"`)
//! 4. Ripe planted herb (`"ripe_herb"`)
//! 5. Pending modal / random event blocker (`"modal_blocker"`)
//! 6. Normal completion when nothing interrupts (`"completed"`).

use std::error::Error;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnLoopReceiptDto, TurnVerb, WireRequest};
use sim_core::{ItemId, PersonId, PlaceId, RegionId};
use sim_data::{FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, RegionRecord};
use sim_session::SimHost;
use sim_session::actions::turn_cult::{FOCUS_ROLLOVER_EXTRA_KEY, FOCUS_ROLLOVER_PREF_KEY};
use sim_state::{Holder, MarketKey};

type Res = Result<(), Box<dyn Error>>;

fn load_gd() -> Result<Arc<GameData>, Box<dyn Error>> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let src = FsAssetSource::new(manifest_dir.join("../../../assets/data"), None);
    Ok(Arc::new(GameData::load(&src)?))
}

fn send(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn mk_host(seed: u64, gd: Arc<GameData>) -> Result<(SimHost, PersonId), Box<dyn Error>> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let nz = NonZeroU32::MIN;
    let reg: RegionRecord =
        serde_json::from_str(r#"{"id":"r1","name":"Thanh Châu","continent_id":1}"#)?;
    host.db_mut().regions.insert_with_id(RegionId::new(nz), reg);
    let pl: PlaceRecord = serde_json::from_str(
        r#"{"id":"l1","name":"Bạch Vân Trấn","region_id":"r1","kind":"town","type":"tran","danger":1,"tile":[10,10],"qi":{"density":1.2,"shares":{"moc":0.4,"hoa":0.3,"tho":0.3}}}"#,
    )?;
    host.db_mut().places.insert_with_id(PlaceId::new(nz), pl);
    let pid = PersonId::new(nz);
    let p1: PersonRecord = serde_json::from_str(
        r#"{"id":"p1","name":"Lâm Phong","alive":true,"is_player":true,"realm_index":0,"level":2,"level_peak":2,"age":20.0,"vitality":1.0,"location_id":"l1","home_id":"l1","tam_ma":2.0,"thien_phu":{"ngo_tinh":65,"can_cot":65,"than_hon":65,"khi_van":60,"dao_tam":65,"mi_luc":60,"nghi_luc":60},"linh_can":{"elements":{"moc":60,"hoa":60},"variants":{},"road":{}}}"#,
    )?;
    host.db_mut().upsert_person(pid, p1);
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().ledger.seed_balance(&Holder::Player, 5_000.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    host.db_mut().ledger.begin_season(&[pid], &[]);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l1"]));
    Ok((host, pid))
}

fn run_cultivate(
    host: &mut SimHost,
    count: u32,
    target_id: Option<&str>,
) -> Result<(i32, TurnLoopReceiptDto), Box<dyn Error>> {
    let s0 = host.year() * 4 + host.season() as i32;
    let rep = send(
        host,
        Command::RunTurnVerb {
            verb: TurnVerb::Cultivate,
            count,
            target_id: target_id.map(str::to_owned),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let elapsed = (host.year() * 4 + host.season() as i32) - s0;
    match rep {
        Reply::SeasonReport {
            turn_receipt: Some(tr),
            ..
        } => Ok((elapsed, tr)),
        other => Err(format!("expected SeasonReport with turn_receipt, got {other:?}").into()),
    }
}

#[test]
fn t058_cultivate_stops_on_breakthrough_bottleneck_and_keeps_events_on() -> Res {
    let gd = load_gd()?;
    // Seed 58_006 has no season-1 random event, isolating the bottleneck stop while keeping
    // full `S8_event_engine` active (`random_events_enabled == true`, `mode == "cultivate"`).
    let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
    // Place cultivator at LK 10 bottleneck (`at_bottleneck`).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 0;
        p.level = 10;
        p.level_peak = 10;
        p.tu_vi = 99_999.0;
    }
    let (elapsed, tr) = run_cultivate(&mut host, 0, Some("until_something_matters"))?;
    assert_eq!(tr.verb, "cultivate");
    assert!(
        tr.random_events_enabled,
        "Cultivate Until Something Matters MUST keep random events ON"
    );
    assert_eq!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.extras.get("last_turn_mode"))
            .and_then(Value::as_str),
        Some("cultivate"),
        "must advance in 'cultivate' mode, never 'closed_door'"
    );
    assert_eq!(
        tr.requested_seasons, 40,
        "open sentinel with count=0 must honor session_actions.cultivate.max_seasons_per_command (40)"
    );
    assert_eq!(elapsed, 1, "must stop immediately on bottleneck season");
    assert_eq!(tr.seasons_elapsed, 1);
    assert_eq!(
        tr.stop_reason, "breakthrough_bottleneck",
        "unexpected receipt: {tr:?}"
    );
    assert!(!tr.summary.is_empty());
    Ok(())
}

#[test]
fn t058_cultivate_stops_on_critical_health_and_fresh_injury() -> Res {
    let gd = load_gd()?;
    // Case A: Critical vitality (`<= 0.35` even after +0.25 seasonal natural recovery).
    let (mut host_a, pid_a) = mk_host(58_006, Arc::clone(&gd))?;
    if let Some(p) = host_a.db_mut().people.get_mut(pid_a) {
        p.vitality = 0.05;
    }
    let (elapsed_a, tr_a) = run_cultivate(&mut host_a, 20, Some("until_something_matters"))?;
    assert_eq!(elapsed_a, 1);
    assert_eq!(tr_a.seasons_elapsed, 1);
    assert_eq!(
        tr_a.stop_reason, "critical_health",
        "unexpected receipt: {tr_a:?}"
    );
    assert!(tr_a.random_events_enabled);

    // Case B: Fresh injury inflicted during the season (`pending_mission_injury` lowers vitality).
    let (mut host_b, pid_b) = mk_host(58_006, Arc::clone(&gd))?;
    if let Some(p) = host_b.db_mut().people.get_mut(pid_b) {
        p.vitality = 0.70;
        p.extras
            .insert("pending_mission_injury".to_owned(), json!(0.30));
    }
    let (elapsed_b, tr_b) = run_cultivate(&mut host_b, 20, Some("until_something_matters"))?;
    assert_eq!(elapsed_b, 1);
    assert_eq!(tr_b.seasons_elapsed, 1);
    assert_eq!(
        tr_b.stop_reason, "critical_health",
        "unexpected receipt: {tr_b:?}"
    );
    Ok(())
}

#[test]
fn t058_cultivate_stops_on_low_lifespan_warning() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(58_004, Arc::clone(&gd))?;
    // LK lifespan max is ~100–120y; setting age to 116.0 leaves <= 5 years remaining without dying.
    let max_life = host
        .db()
        .people
        .get(pid)
        .map(|p| {
            let sh = sim_rules::character::stat_sheet::StatSheet::new(&gd, true, false);
            sim_rules::character::rules::lifespan_max(p, &gd, &sh).total
        })
        .unwrap_or(110.0);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.age = (max_life - 4.0).max(80.0);
    }
    let (elapsed, tr) = run_cultivate(&mut host, 20, Some("until_something_matters"))?;
    assert_eq!(elapsed, 1);
    assert_eq!(tr.seasons_elapsed, 1);
    assert_eq!(tr.stop_reason, "low_lifespan");
    assert!(tr.random_events_enabled);
    Ok(())
}

#[test]
fn t058_cultivate_stops_on_ripe_herb() -> Res {
    let gd = load_gd()?;
    let (mut host, _pid) = mk_host(58_006, Arc::clone(&gd))?;
    // Pick a known herb and plant it in plot 0 just shy of maturity so it ripens cleanly.
    let (herb_id, mature_years) = gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, h)| (k.to_owned(), h.mature_years.max(1.0)))
        .ok_or("no herbs in GameData")?;
    let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc herb")?;
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some(herb_id),
            name: Some("Linh Thảo".to_owned()),
            plot: Some(json!(0)),
            age: Some(mature_years),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let (elapsed, tr) = run_cultivate(&mut host, 20, Some("until_something_matters"))?;
    assert_eq!(
        elapsed, 1,
        "must wake immediately once planted herb is ripe"
    );
    assert_eq!(tr.seasons_elapsed, 1);
    assert_eq!(tr.stop_reason, "ripe_herb", "unexpected receipt: {tr:?}");
    assert!(tr.random_events_enabled);
    Ok(())
}

#[test]
fn t058_cultivate_stops_on_modal_blocker_and_completes_when_clear() -> Res {
    let gd = load_gd()?;
    // 1. Clean uninterrupted 4-season cultivate finishes with `stop_reason == "completed"`.
    let (mut host_ok, _pid) = mk_host(58_006, Arc::clone(&gd))?;
    // Disable optional wake prefs that don't apply so only clean completion occurs.
    let (elapsed_ok, tr_ok) = run_cultivate(&mut host_ok, 4, None)?;
    assert_eq!(tr_ok.verb, "cultivate");
    assert_eq!(tr_ok.requested_seasons, 4);
    assert!(tr_ok.random_events_enabled);
    if tr_ok.stop_reason == "completed" {
        assert_eq!(elapsed_ok, 4);
        assert_eq!(tr_ok.seasons_elapsed, 4);
        assert!(tr_ok.blocker_kind.is_none());
    } else {
        // If a genuine random event fired during those 4 seasons, that ALSO proves random events
        // stayed ON and stopped cleanly on `modal_blocker`!
        assert_eq!(tr_ok.stop_reason, "modal_blocker");
        assert!(tr_ok.blocker_kind.is_some());
        assert!((1..=4).contains(&elapsed_ok));
    }

    // 2. Live random event fires during open Cultivate (random events ON!) and halts cleanly
    //    with `stop_reason == "modal_blocker"` and `blocker_kind == Some("event")`.
    let (mut host_ev, _pid_ev) = mk_host(58_001, Arc::clone(&gd))?;
    let (elapsed_ev, tr_ev) = run_cultivate(&mut host_ev, 0, Some("until_something_matters"))?;
    assert!(tr_ev.random_events_enabled);
    assert_eq!(tr_ev.requested_seasons, 40);
    assert_eq!(tr_ev.stop_reason, "modal_blocker");
    assert_eq!(tr_ev.blocker_kind.as_deref(), Some("event"));
    assert_eq!(elapsed_ev as u32, tr_ev.seasons_elapsed);
    assert!((1..=40).contains(&elapsed_ev));

    // 3. Pre-existing pending modal blocker refuses starting a new open cultivate loop.
    let (mut host_blk, _pid2) = mk_host(58_007, Arc::clone(&gd))?;
    host_blk.session_mut().pending_event = json!({
        "id": "ev_test_blocker",
        "title": "Dao Insight",
        "choices": [{ "id": "c1", "label": "Continue" }]
    });
    // Pre-existing blocker refuses starting a new verb (`pending_blocker_reply`).
    let pre_rep = send(
        &mut host_blk,
        Command::RunTurnVerb {
            verb: TurnVerb::Cultivate,
            count: 10,
            target_id: Some("until_something_matters".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(
        matches!(pre_rep, Reply::Error { .. }),
        "existing pending blocker must block starting Cultivate, got {pre_rep:?}"
    );
    Ok(())
}

fn run_verb_receipt(
    host: &mut SimHost,
    verb: TurnVerb,
    count: u32,
    target_id: Option<&str>,
) -> Result<(i32, TurnLoopReceiptDto), Box<dyn Error>> {
    let s0 = host.year() * 4 + host.season() as i32;
    let rep = send(
        host,
        Command::RunTurnVerb {
            verb,
            count,
            target_id: target_id.map(str::to_owned),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let elapsed = (host.year() * 4 + host.season() as i32) - s0;
    match rep {
        Reply::SeasonReport {
            turn_receipt: Some(tr),
            ..
        } => Ok((elapsed, tr)),
        other => Err(format!("expected SeasonReport with turn_receipt, got {other:?}").into()),
    }
}

#[test]
fn t058_retreat_until_ripe_and_closed_door_do_not_abort_at_bottleneck_or_healing() -> Res {
    let gd = load_gd()?;
    let (herb_id, mature_years) = gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, h)| (k.to_owned(), h.mature_years.max(1.0)))
        .ok_or("no herbs in GameData")?;

    // Case A1: RetreatUntilRipe at LK Lv.10 bottleneck with default prefs MUST NOT abort at season 1;
    // it must run until the herb ripens (~3 seasons) and stop with `"ripe_herb"`.
    {
        let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.realm_index = 0;
            p.level = 10;
            p.level_peak = 10;
            p.tu_vi = 99_999.0;
        }
        let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc herb")?;
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("herb".to_owned()),
                template_id: Some(herb_id.clone()),
                name: Some("Linh Thảo".to_owned()),
                plot: Some(json!(0)),
                age: Some((mature_years - 0.60).max(0.0)),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        let (elapsed, tr) = run_verb_receipt(
            &mut host,
            TurnVerb::RetreatUntilRipe,
            20,
            Some(herb_id.as_str()),
        )?;
        assert!(
            elapsed >= 2,
            "RetreatUntilRipe at bottleneck must NOT abort at season 1 (elapsed={elapsed}, tr={tr:?})"
        );
        assert_eq!(tr.stop_reason, "ripe_herb");
        assert_eq!(tr.seasons_elapsed, elapsed as u32);
    }

    // Case A2: RetreatUntilRipe with `wake_on_event: false, wake_ripe_herb: Some(true)` at bottleneck.
    {
        let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.realm_index = 0;
            p.level = 10;
            p.level_peak = 10;
            p.tu_vi = 99_999.0;
        }
        let pref_rep = send(
            &mut host,
            Command::SetRetreatWakePrefs {
                wake_on_event: false,
                wake_on_season_cap: true,
                max_seasons: 20,
                wake_quest_deadline: Some(false),
                wake_heart_demon: Some(false),
                wake_watched_auction: Some(false),
                wake_upkeep_shortfall: Some(false),
                wake_open_secret_realm: Some(false),
                wake_ripe_herb: Some(true),
            },
        )?;
        assert!(matches!(pref_rep, Reply::ActionAck { .. }));
        let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc herb")?;
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("herb".to_owned()),
                template_id: Some(herb_id.clone()),
                name: Some("Linh Thảo".to_owned()),
                plot: Some(json!(0)),
                age: Some((mature_years - 0.60).max(0.0)),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        let (elapsed, tr) = run_verb_receipt(
            &mut host,
            TurnVerb::RetreatUntilRipe,
            20,
            Some(herb_id.as_str()),
        )?;
        assert!(elapsed >= 2, "expected >= 2 seasons, got {elapsed}");
        assert_eq!(tr.stop_reason, "ripe_herb");
        assert_eq!(tr.seasons_elapsed, elapsed as u32);
    }

    // Case B: ClosedDoor(4) at LK Lv.10 bottleneck + low vitality (0.05) MUST run all 4 seasons.
    {
        let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.realm_index = 0;
            p.level = 10;
            p.level_peak = 10;
            p.tu_vi = 99_999.0;
            p.vitality = 0.05;
        }
        let (elapsed, tr) = run_verb_receipt(&mut host, TurnVerb::ClosedDoor, 4, None)?;
        assert_eq!(
            elapsed, 4,
            "ClosedDoor(4) while healing at bottleneck must complete all 4 seasons (tr={tr:?})"
        );
        assert_eq!(tr.seasons_elapsed, 4);
        assert_eq!(tr.stop_reason, "completed");
    }
    Ok(())
}

#[test]
fn t058_cultivate_enforces_session_actions_max_seasons_per_command() -> Res {
    let gd = load_gd()?;
    for target in [Some("until_something_matters"), None] {
        let (mut host, _pid) = mk_host(58_006, Arc::clone(&gd))?;
        let (elapsed, tr) = run_cultivate(&mut host, 200, target)?;
        assert_eq!(
            tr.requested_seasons, 40,
            "Cultivate(200, {target:?}) must clamp requested_seasons to max_seasons_per_command (40)"
        );
        assert!(
            (1..=40).contains(&elapsed),
            "Cultivate(200, {target:?}) elapsed {elapsed} exceeded cap 40"
        );
        assert_eq!(tr.seasons_elapsed, elapsed as u32);
    }
    Ok(())
}

#[test]
fn t058_single_cultivate_and_injured_this_season_reset() -> Res {
    let gd = load_gd()?;
    // Part A: single-season Cultivate(1, None) at LK Lv.10 bottleneck reports `"completed"`,
    // not `"breakthrough_bottleneck"`.
    {
        let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.realm_index = 0;
            p.level = 10;
            p.level_peak = 10;
            p.tu_vi = 99_999.0;
        }
        let (elapsed, tr) = run_cultivate(&mut host, 1, None)?;
        assert_eq!(elapsed, 1);
        assert_eq!(tr.seasons_elapsed, 1);
        assert_eq!(
            tr.stop_reason, "completed",
            "single-season Cultivate(1, None) must report 'completed', got {tr:?}"
        );
    }

    // Part B: `mortal_pre_tick` resets `injured_this_season: Some(true)` -> `Some(false)` at the
    // start of the next season so open Cultivate does not falsely wake `"critical_health"` while
    // recovering above 0.35 vitality.
    {
        let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.vitality = 0.70;
            p.extras
                .insert("pending_mission_injury".to_owned(), json!(0.30));
        }
        let (e1, _) = run_cultivate(&mut host, 1, None)?;
        assert_eq!(e1, 1);
        let p_after_s1 = host.db().people.get(pid).ok_or("missing p1")?;
        assert_eq!(
            p_after_s1.injured_this_season,
            Some(true),
            "pending_mission_injury must set injured_this_season=Some(true) on season 1"
        );
        assert!(
            p_after_s1.vitality > 0.50,
            "vitality after season 1 should be > 0.50, got {}",
            p_after_s1.vitality
        );

        let (e2, tr2) = run_cultivate(&mut host, 2, Some("until_something_matters"))?;
        assert!(e2 >= 1);
        assert_ne!(
            tr2.stop_reason, "critical_health",
            "season 2 must reset injured_this_season and not falsely wake critical_health: {tr2:?}"
        );
        assert_eq!(
            host.db()
                .people
                .get(pid)
                .and_then(|p| p.injured_this_season),
            Some(false),
            "injured_this_season must be reset to Some(false) on subsequent clean season"
        );
    }
    Ok(())
}

#[test]
fn t058_rollover_receipt_and_life_over_blocker_kind() -> Res {
    let gd = load_gd()?;
    let (herb_id, mature_years) = gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, h)| (k.to_owned(), h.mature_years.max(1.0)))
        .ok_or("no herbs in GameData")?;

    // Part A: T-050 focus rollover early exit on RetreatUntilRipe ripe herb emits turn_receipt.
    {
        let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
        host.session_mut()
            .retreat_wake_prefs
            .insert(FOCUS_ROLLOVER_PREF_KEY.to_owned(), true);
        host.session_mut().season_time_used = 0.6;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.season_time_used = Some(0.6);
            p.extras
                .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), json!(true));
        }
        let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("alloc herb")?;
        host.db_mut().upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("herb".to_owned()),
                template_id: Some(herb_id.clone()),
                name: Some("Linh Thảo".to_owned()),
                plot: Some(json!(0)),
                age: Some((mature_years - 0.15).max(0.0)),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        let (elapsed, tr) = run_verb_receipt(
            &mut host,
            TurnVerb::RetreatUntilRipe,
            10,
            Some(herb_id.as_str()),
        )?;
        assert_eq!(elapsed, 1);
        assert_eq!(tr.stop_reason, "ripe_herb");
        assert_eq!(tr.seasons_elapsed, 1);
        assert_eq!(tr.requested_seasons, 1);
    }

    // Part B: T-050 focus rollover + ClosedDoor(1) counts rollover season in seasons_elapsed & requested_seasons.
    {
        let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
        host.session_mut()
            .retreat_wake_prefs
            .insert(FOCUS_ROLLOVER_PREF_KEY.to_owned(), true);
        host.session_mut().season_time_used = 0.6;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.season_time_used = Some(0.6);
            p.extras
                .insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), json!(true));
        }
        let (elapsed, tr) = run_verb_receipt(&mut host, TurnVerb::ClosedDoor, 1, None)?;
        assert_eq!(elapsed, 2);
        assert_eq!(tr.seasons_elapsed, 2);
        assert_eq!(tr.requested_seasons, 2);
        assert_eq!(tr.stop_reason, "completed");
    }

    // Part C: `life_over` during Cultivate always leaves `blocker_kind == None`.
    {
        let (mut host, pid) = mk_host(58_006, Arc::clone(&gd))?;
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.realm_index = 0;
            p.level = 1;
            p.level_peak = 1;
            p.age = 150.0;
        }
        let (elapsed, tr) = run_cultivate(&mut host, 4, Some("until_something_matters"))?;
        assert!(host.session().life_over);
        assert_eq!(elapsed, 1);
        assert_eq!(tr.stop_reason, "life_over");
        assert_eq!(
            tr.blocker_kind, None,
            "life_over stop must never attach a stale blocker_kind"
        );
    }
    Ok(())
}
