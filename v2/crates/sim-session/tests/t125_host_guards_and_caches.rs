//! Wave 3 `T-125` regression tests (`RC-053`, `RC-054`, `RC-055`):
//! - `SimHost` command guard holes (`EndPlaythrough`, `RunPracticeFight`, `SetObserverMode`)
//! - `sandbox_latched` & localized `GodModeStateView` story seeds parity
//! - Unified `HostGraphCache` (`OnceLock<Arc<DaoWayCatalog>>`, atomic `attach_game_data` reset)
//! - `BeastsByOwnerCache` zero-stale-cache invalidation & `pre_sheet` skip parity

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, U64Str, ViewReq, WireError, WireRequest};
use sim_core::{IdKey, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{FsAssetSource, GameData, PersonRecord, SectRecord};
use sim_session::SimHost;
use sim_session::host_graph_cache::BeastsByOwnerIndex;
use sim_session::views::fight::{CompileGraphs, build_full_sheet};
use sim_state::{Holder, MoneyCause};
use sim_story::events::{EventChoice, LiveEvent};

type Res = Result<(), String>;

fn gd() -> Result<Arc<GameData>, String> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    Ok(CELL.get_or_init(|| loaded).clone())
}

fn decode(bytes: &[u8]) -> Reply {
    serde_json::from_slice(bytes).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn view_locale(host: &mut SimHost, view: ViewReq, locale: &str) -> Reply {
    let req = WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    };
    decode(&host.post(&serde_json::to_vec(&req).unwrap_or_default()))
}

fn code_of(reply: &Reply) -> &str {
    match reply {
        Reply::Error { error } => error.code.as_str(),
        _ => "",
    }
}

#[track_caller]
fn assert_err(reply: &Reply, want: &str) {
    assert_eq!(
        code_of(reply),
        want,
        "expected Error({want}), got {reply:?}"
    );
}

#[track_caller]
fn assert_ack(reply: &Reply) {
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "expected ActionAck, got {reply:?}"
    );
}

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or(PersonId::new(NonZeroU32::MIN))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or(PlaceId::new(NonZeroU32::MIN))
}

fn host_with_people(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let place: sim_data::PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Home Peak", "kind": "abode", "density": 2.0, "tile": [50, 50],
        "qi": {"shares": {"moc": 40.0, "hoa": 30.0, "kim": 15.0, "thuy": 10.0, "tho": 5.0},
               "abode": {"owner": "p1", "grade": 2, "state": "open"}}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), place);
    for (n, name) in [(1, "Test Cultivator"), (2, "Sparring Partner")] {
        let rec: PersonRecord = serde_json::from_value(json!({
            "id": format!("p{n}"), "name": name, "alive": true, "is_player": n == 1,
            "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 1,
            "tu_vi": 10.0, "vitality": 1.0, "birth_mode": "thien_dinh",
            "location_id": "l1", "home_id": "l1", "abode_grade": 2, "tree_points": 5,
            "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0}},
            "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 60.0, "khi_van": 60.0,
                          "dao_tam": 60.0, "mi_luc": 50.0, "nghi_luc": 50.0}
        }))
        .map_err(|e| e.to_string())?;
        host.db_mut().upsert_person(pid(n), rec);
    }
    host.db_mut().ledger.set_player_id_raw(Some(pid(1)));
    host.db_mut().rebuild_indices();
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        10_000.0,
        &MoneyCause::Custom("t125".into()),
    );
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    Ok((host, g))
}

fn dummy_event() -> Value {
    serde_json::to_value(LiveEvent {
        template_id: "ev_t125".to_owned(),
        root_id: "p1".to_owned(),
        title: "Pending Crossroads".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Continue".to_owned(),
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    })
    .unwrap_or_default()
}

fn seed_modal(host: &mut SimHost, which: &str) {
    let s = host.session_mut();
    s.pending_perk_offer.clear();
    s.pending_way_glimpse = Value::Null;
    s.pending_tribulation_reward = Value::Null;
    s.pending_event = Value::Null;
    s.pending_mercy = Value::Null;
    match which {
        "perk" => s.pending_perk_offer = vec![json!({"offer_id": "o1", "options": ["dao_cot"]})],
        "way_glimpse" => s.pending_way_glimpse = json!({"slot_key": "1", "offer": ["w1"]}),
        "tribulation" => {
            s.pending_tribulation_reward = json!({"choices": [{"reward_id": "r1"}]});
        }
        "event" => s.pending_event = dummy_event(),
        "mercy" => s.pending_mercy = json!({"fight_id": "f1", "npc_id": "p2"}),
        _ => {}
    }
}

#[test]
fn t125_end_playthrough_enforces_observer_and_canonical_modal_guards() -> Res {
    let (mut host, g) = host_with_people(12501, 4)?;
    let lvl_cap = sim_rules::cultivation::ladder::level_cap(&g);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.level = lvl_cap;
        p.level_peak = lvl_cap;
    }

    // 1. Entering observer peek must block direct `Command::EndPlaythrough { retire_peacefully: true }`.
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    ));
    assert_err(
        &cmd(
            &mut host,
            Command::EndPlaythrough {
                retire_peacefully: true,
            },
        ),
        "observer_mode",
    );
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: false,
            detach: false,
        },
    ));

    // 2. Open modals must return canonical `guards::modal_blocker_code_msg` error codes.
    for (modal_kind, expected_code) in [
        ("perk", "perk_waiting"),
        ("way_glimpse", "glimpse_waiting"),
        ("tribulation", "tribulation_reward_waiting"),
        ("event", "event_waiting"),
        ("mercy", "mercy_waiting"),
    ] {
        seed_modal(&mut host, modal_kind);
        assert_err(
            &cmd(
                &mut host,
                Command::EndPlaythrough {
                    retire_peacefully: true,
                },
            ),
            expected_code,
        );
    }
    seed_modal(&mut host, "none");

    // 3. With no blockers at pinnacle in mortal mode, peaceful retirement succeeds cleanly.
    assert_ack(&cmd(
        &mut host,
        Command::EndPlaythrough {
            retire_peacefully: true,
        },
    ));
    assert!(host.session().life_over);
    Ok(())
}

#[test]
fn t125_practice_fight_enforces_guards_strict_seed_target_and_post_ok_seq() -> Res {
    let (mut host, _) = host_with_people(12502, 1)?;
    let run_fight = |h: &mut SimHost, opp: Option<&str>, seed: &str| {
        cmd(
            h,
            Command::RunPracticeFight {
                opponent_id: opp.map(str::to_owned),
                seed: U64Str(seed.to_owned()),
                opponent_tier: None,
                exclude_consumables: None,
            },
        )
    };

    // 1. Observer peek blocks RunPracticeFight.
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    ));
    assert_err(&run_fight(&mut host, None, "42"), "observer_mode");
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: false,
            detach: false,
        },
    ));

    // 2. All 5 pending modals block RunPracticeFight with canonical codes.
    for (modal_kind, expected_code) in [
        ("perk", "perk_waiting"),
        ("way_glimpse", "glimpse_waiting"),
        ("tribulation", "tribulation_reward_waiting"),
        ("event", "event_waiting"),
        ("mercy", "mercy_waiting"),
    ] {
        seed_modal(&mut host, modal_kind);
        assert_err(&run_fight(&mut host, None, "42"), expected_code);
    }
    seed_modal(&mut host, "none");

    // 3. Active non-sealing multi_job blocks RunPracticeFight.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.extras.insert(
            "multi_job".to_owned(),
            json!({"kind": "build_work", "rem": 2}),
        );
    }
    assert_err(&run_fight(&mut host, None, "42"), "multi_action_active");
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.extras.shift_remove("multi_job");
    }

    // 4. Invalid seed is strictly rejected (never falls back to self.seed).
    assert_err(&run_fight(&mut host, None, "not_a_u64"), "invalid_seed");
    assert_err(&run_fight(&mut host, None, "-7"), "invalid_seed");

    // 5. Invalid explicit opponent_id is strictly rejected (never falls back silently).
    assert_err(
        &run_fight(&mut host, Some("bad_id"), "42"),
        "invalid_target",
    );
    assert_err(&run_fight(&mut host, Some("p1"), "42"), "invalid_target");
    assert_err(&run_fight(&mut host, Some("p9999"), "42"), "not_found");
    let dead_rec: PersonRecord = serde_json::from_value(json!({
        "id": "p3", "name": "Fallen Foe", "alive": false, "age": 40.0,
        "realm_index": 1, "level": 10, "stage": 1, "location_id": "l1"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid(3), dead_rec);
    assert_err(&run_fight(&mut host, Some("p3"), "42"), "dead_target");

    // 6. Dead player blocks RunPracticeFight with `life_over`.
    host.session_mut().life_over = true;
    assert_err(&run_fight(&mut host, None, "42"), "life_over");
    host.session_mut().life_over = false;

    // 7. None of the failed attempts bumped `next_fight_seq`: first success MUST be `practice_1`!
    let first = run_fight(&mut host, Some("p2"), "42");
    match first {
        Reply::FightPlayback(fp) => {
            assert_eq!(fp.fight_id, "practice_1");
            assert_eq!(fp.seed, U64Str::from_u64(42));
        }
        other => return Err(format!("expected FightPlayback, got {other:?}")),
    }
    let second = run_fight(&mut host, Some("p2"), "43");
    match second {
        Reply::FightPlayback(fp) => assert_eq!(fp.fight_id, "practice_2"),
        other => return Err(format!("expected FightPlayback, got {other:?}")),
    }
    Ok(())
}

#[test]
fn t125_observer_mode_uses_canonical_modal_codes_and_blocks_dead_peek() -> Res {
    let (mut host, _) = host_with_people(12503, 1)?;
    let detach = Command::SetObserverMode {
        enabled: true,
        detach: true,
    };
    let peek = Command::SetObserverMode {
        enabled: true,
        detach: false,
    };

    // 1. Living peek & living detach report canonical modal codes matching `guards.rs`.
    for (modal_kind, expected_code) in [
        ("perk", "perk_waiting"),
        ("way_glimpse", "glimpse_waiting"),
        ("tribulation", "tribulation_reward_waiting"),
        ("event", "event_waiting"),
        ("mercy", "mercy_waiting"),
    ] {
        seed_modal(&mut host, modal_kind);
        assert_err(&cmd(&mut host, peek.clone()), expected_code);
        assert_err(&cmd(&mut host, detach.clone()), expected_code);
    }
    seed_modal(&mut host, "none");

    // 2. Dead player (`life_over == true`) CANNOT bypass LifeOver modal via observer peek.
    host.session_mut().life_over = true;
    let _ = host.db_mut().set_person_alive(pid(1), false);
    assert_err(&cmd(&mut host, peek), "life_over");

    // 3. Post-death detach (`detach == true`) still succeeds cleanly and clears `life_over`.
    assert_ack(&cmd(&mut host, detach));
    assert!(!host.session().life_over);
    assert!(host.session().player_id.is_empty());
    Ok(())
}

#[test]
fn t125_sandbox_latched_and_god_mode_story_seeds_locale_parity() -> Res {
    let (mut host, _) = host_with_people(12504, 1)?;
    // Playthrough mode is `"continue"` (NOT `"sandbox"`), while `w_observer_state["sandbox_latched"] = true`.
    host.session_mut().playthrough_mode = "continue".to_owned();
    let mut obs = OrdMap::new();
    obs.insert("sandbox_latched".to_owned(), Value::Bool(true));
    host.db_mut().world.w_observer_state = Some(obs);

    match view_locale(&mut host, ViewReq::ObserverDashboard, "en") {
        Reply::ObserverDashboard(v) => assert!(
            v.sandbox_enabled,
            "ObserverDashboard must honor sandbox_latched"
        ),
        other => return Err(format!("expected ObserverDashboard, got {other:?}")),
    }

    let seeds_en = match view_locale(&mut host, ViewReq::GodModeState, "en") {
        Reply::GodModeState(v) => {
            assert!(v.sandbox_enabled, "GodModeState must honor sandbox_latched");
            v.story_seeds
        }
        other => return Err(format!("expected GodModeState en, got {other:?}")),
    };
    let seeds_vi = match view_locale(&mut host, ViewReq::GodModeState, "vi") {
        Reply::GodModeState(v) => v.story_seeds,
        other => return Err(format!("expected GodModeState vi, got {other:?}")),
    };
    let seeds_zh = match view_locale(&mut host, ViewReq::GodModeState, "zh_CN") {
        Reply::GodModeState(v) => v.story_seeds,
        other => return Err(format!("expected GodModeState zh_CN, got {other:?}")),
    };
    assert!(!seeds_en.is_empty());
    assert_eq!(seeds_en.len(), seeds_vi.len());
    assert_eq!(seeds_en.len(), seeds_zh.len());
    assert_ne!(seeds_en[0].title, seeds_vi[0].title);
    assert_ne!(seeds_en[0].title, seeds_zh[0].title);
    assert_ne!(seeds_vi[0].title, seeds_zh[0].title);

    // SaveToSlot metadata must also record `sandbox_mode == Some(true)` when latched.
    let _ = cmd(
        &mut host,
        Command::SaveToSlot {
            slot_id: "t125_latched".to_owned(),
            label: "Latched".to_owned(),
        },
    );
    match view_locale(&mut host, ViewReq::SaveSlots, "en") {
        Reply::SaveSlots(s) => {
            let slot = s
                .slots
                .iter()
                .find(|x| x.slot_id == "t125_latched")
                .ok_or("missing t125_latched slot")?;
            assert_eq!(slot.sandbox_mode, Some(true));
        }
        other => return Err(format!("expected SaveSlots, got {other:?}")),
    }
    Ok(())
}

#[test]
fn t125_host_graph_cache_lazy_way_catalog_and_reattach_reset() -> Res {
    let (mut host, g1) = host_with_people(12505, 2)?;
    assert!(host.graph_cache().dao_graph().is_some());
    assert!(host.graph_cache().mastery_index().is_some());
    assert!(
        !host.graph_cache().way_catalog_loaded(),
        "DaoWayCatalog must remain strictly lazy at startup"
    );

    // Read-only view dispatch lazily initializes `DaoWayCatalog` once via `&self` OnceLock.
    let _ = view_locale(&mut host, ViewReq::DaoDoState { person_id: None }, "en");
    assert!(
        host.graph_cache().way_catalog_loaded(),
        "DaoDoState must populate the shared HostGraphCache OnceLock"
    );
    let first_ptr = host
        .graph_cache()
        .way_catalog()
        .map(std::ptr::from_ref)
        .ok_or("way catalog missing")?;
    let _ = view_locale(&mut host, ViewReq::DaoDoState { person_id: None }, "en");
    let second_ptr = host
        .graph_cache()
        .way_catalog()
        .map(std::ptr::from_ref)
        .ok_or("way catalog missing on second read")?;
    assert_eq!(
        first_ptr, second_ptr,
        "DaoWayCatalog must not rebuild per view"
    );

    // Re-attaching a fresh GameData atomically replaces HostGraphCache (zero stale pointers).
    let prev_gd_ptr = host.graph_cache().game_data_ptr();
    let g2 = Arc::new((*g1).clone());
    host.attach_game_data(g2);
    assert_ne!(host.graph_cache().game_data_ptr(), prev_gd_ptr);
    assert!(
        !host.graph_cache().way_catalog_loaded(),
        "re-attaching GameData must reset lazy OnceLock caches cleanly"
    );
    Ok(())
}

#[test]
fn t125_beasts_by_owner_invalidation_and_pre_sheet_skip_parity() -> Res {
    let (mut host, g) = host_with_people(12506, 2)?;
    assert!(host.beasts_by_owner("p1").is_empty());
    assert!(host.beasts_by_owner("p2").is_empty());

    // Insert a living Spirit Beast owned by `p1` while leaving `p1.beasts` empty.
    let beast: PersonRecord = serde_json::from_value(json!({
        "id": "p50", "name": "Azure Fox", "alive": true, "is_beast": true,
        "owner_id": "p1", "species": "linh_ho", "family_id": "linh_ho",
        "realm_index": 1, "stage": 1, "age": 12.0, "location_id": "l1",
        "loyalty": 85.0, "active_in_combat": true
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid(50), beast);

    // Cache invalidated by `db_mut()` -> immediately sees `p50`.
    assert_eq!(host.beasts_by_owner("p1"), &[pid(50)]);
    assert!(host.beasts_by_owner("p2").is_empty());
    match view_locale(&mut host, ViewReq::BeastsDetail, "en") {
        Reply::BeastsDetail(v) => {
            assert_eq!(v.beasts.len(), 1);
            assert_eq!(v.beasts[0].entity_id, "p50");
        }
        other => return Err(format!("expected BeastsDetail, got {other:?}")),
    }

    // `build_full_sheet` with indexed `beasts_by_owner` + `pre_sheet` skip matches unindexed baseline.
    let p1 = host.db().people.get(pid(1)).ok_or("p1 missing")?.clone();
    let idx = BeastsByOwnerIndex::build(host.db());
    let indexed_graphs = host.graph_cache().compile_graphs(false, Some(&idx));
    let sheet_indexed = build_full_sheet(&p1, host.db(), &g, indexed_graphs);
    let sheet_plain = build_full_sheet(&p1, host.db(), &g, CompileGraphs::default());
    for stat in ["max_hp", "atk", "def", "than_thuc", "cult_rate_pct"] {
        assert!(
            (sheet_indexed.total(stat) - sheet_plain.total(stat)).abs() < 1e-9,
            "stat '{stat}' drifted between indexed and unindexed sheet"
        );
    }

    // Killing the beast through `db_mut().set_person_alive` immediately invalidates the cache.
    let _ = host.db_mut().set_person_alive(pid(50), false);
    assert!(host.beasts_by_owner("p1").is_empty());
    match view_locale(&mut host, ViewReq::BeastsDetail, "en") {
        Reply::BeastsDetail(v) => {
            assert!(v.beasts.is_empty(), "dead beast must vanish immediately")
        }
        other => return Err(format!("expected BeastsDetail, got {other:?}")),
    }
    Ok(())
}

/// Mandatory 1:1 `P1` regression test (`RC-W3R3-01` / `T125-P1-01` + `RC-W3R3-05` + `RC-W3R5-06`):
/// verifies `beasts_cache` invalidates between multi-step `heavenly_tribulation_storm` ops, across
/// `restore_staged_checkpoint` rollback, detects in-place owner releases in `matches_db`, and
/// clears stale `bt_fate` on divine `advance_realm`.
#[test]
fn t125_beasts_cache_invalidates_across_tribulation_storm_and_staged_rollback() -> Res {
    let make_storm_host = |seed: u64, poison_p3_compile: bool| -> Result<SimHost, String> {
        let (mut host, g) = host_with_people(seed, 2)?;
        let hi = sim_rules::cultivation::ladder::band(&g, 2)[1];
        host.session_mut().playthrough_mode = "sandbox".to_owned();
        if let Some(p2) = host.db_mut().people.get_mut(pid(2)) {
            p2.vitality = 0.1;
            p2.beasts = vec![json!("p50")];
            p2.thien_phu = Some(
                serde_json::from_value(json!({
                    "ngo_tinh": 10.0, "can_cot": 10.0, "than_hon": 10.0, "khi_van": 10.0,
                    "dao_tam": 10.0, "mi_luc": 10.0, "nghi_luc": 10.0
                }))
                .map_err(|e| e.to_string())?,
            );
        }
        let mut p3_val = json!({
            "id": "p3", "name": "Second Victim", "alive": true, "is_player": false,
            "age": 40.0, "realm_index": 2, "level": hi, "level_peak": hi, "stage": 1,
            "tu_vi": 10.0, "vitality": 0.1, "location_id": "l1",
            "linh_can": {"elements": {"moc": 50.0}},
            "thien_phu": {"ngo_tinh": 10.0, "can_cot": 10.0, "than_hon": 10.0, "khi_van": 10.0,
                          "dao_tam": 10.0, "mi_luc": 10.0, "nghi_luc": 10.0}
        });
        if poison_p3_compile {
            p3_val["capabilities"] = json!([16, 17]);
        }
        let p3: PersonRecord = serde_json::from_value(p3_val).map_err(|e| e.to_string())?;
        host.db_mut().upsert_person(pid(3), p3);
        let beast: PersonRecord = serde_json::from_value(json!({
            "id": "p50", "name": "Storm Fox", "alive": true, "is_beast": true,
            "owner_id": "p2", "species": "linh_ho", "family_id": "linh_ho",
            "realm_index": 1, "stage": 1, "age": 10.0, "location_id": "l1",
            "loyalty": 80.0, "active_in_combat": true
        }))
        .map_err(|e| e.to_string())?;
        host.db_mut().upsert_person(pid(50), beast);
        let sect: SectRecord = serde_json::from_value(json!({
            "id": "s1", "key": "s1", "name": "Storm Sect", "status": "active", "hq_place_id": "l1"
        }))
        .map_err(|e| e.to_string())?;
        host.db_mut()
            .upsert_sect(SectId::from_raw(1).ok_or("s1")?, sect);
        Ok(host)
    };

    // 1. Intra-seed loop (`heavenly_tribulation_storm`): p2 dies in iter 1 (releasing p50), iter 2
    //    compiles p3 via `beasts_cache` without panicking on stale `living_len`.
    let mut host = make_storm_host(12511, false)?;
    assert_eq!(host.beasts_by_owner("p2"), &[pid(50)]);
    let storm_reply = cmd(
        &mut host,
        Command::RunStorySeed {
            seed_id: "heavenly_tribulation_storm".to_owned(),
            target_id: Some("p2".to_owned()),
        },
    );
    assert_ack(&storm_reply);
    assert!(
        !host.db().people.get(pid(2)).ok_or("p2 missing")?.alive,
        "bare vitality-0.1 p2 should die in Realm-2 tribulation"
    );
    assert!(host.beasts_by_owner("p2").is_empty());
    assert!(
        host.db()
            .people
            .get(pid(50))
            .ok_or("p50 missing")?
            .owner_id
            .is_none()
    );

    // 2. Staged rollback (`restore_staged_checkpoint`): iter 1 kills p2, iter 2 compiles p3
    //    (populating beasts_cache at N-1) and fails with `compile_failed`, rolling db back to N.
    let mut host2 = make_storm_host(12512, true)?;
    let rollback_reply = cmd(
        &mut host2,
        Command::RunStorySeed {
            seed_id: "heavenly_tribulation_storm".to_owned(),
            target_id: Some("p2".to_owned()),
        },
    );
    assert_err(&rollback_reply, "compile_failed");
    assert!(
        host2.db().people.get(pid(2)).ok_or("p2 missing")?.alive,
        "staged rollback must restore living p2"
    );
    assert_eq!(
        host2.beasts_by_owner("p2"),
        &[pid(50)],
        "beasts_cache must be invalidated on staged rollback so p50 reappears cleanly"
    );

    // 3. `BeastsByOwnerIndex::matches_db` must detect direct beast owner release (`T125-P2-03`).
    let idx = BeastsByOwnerIndex::build(host2.db());
    assert!(idx.matches_db(host2.db()));
    if let Some(b) = host2.db_mut().people.get_mut(pid(50)) {
        b.owner_id = None;
    }
    assert!(
        !idx.matches_db(host2.db()),
        "matches_db must catch beast owner release even when people/living counts are unchanged"
    );

    // 4. `RC-W3R5-06`: divine `advance_realm` clears stale typed & extras `bt_fate`.
    if let Some(p2) = host2.db_mut().people.get_mut(pid(2)) {
        p2.bt_fate = Some(sim_data::BtFateRecord::default());
        p2.extras.insert("bt_fate".to_owned(), json!({"roll": 0.1}));
    }
    assert_ack(&cmd(
        &mut host2,
        Command::GodModeOp {
            op: "advance_realm".to_owned(),
            target_id: Some("p2".to_owned()),
            secondary_id: None,
            amount: Some(3.0),
            text: None,
            flag: None,
            params: None,
        },
    ));
    let p2_after = host2.db().people.get(pid(2)).ok_or("p2 missing")?;
    assert_eq!(p2_after.realm_index, 3);
    assert!(p2_after.bt_fate.is_none());
    assert!(!p2_after.extras.contains_key("bt_fate"));
    Ok(())
}

/// Mandatory 1:1 `P1` regression test (`RC-W3R3-02` / `T125-P1-02`):
/// verifies all 6 host entrypoints + `WayApply` emit exact canonical Web/l10n modal blocker codes
/// (`perk_waiting`, `glimpse_waiting`, `tribulation_reward_waiting`, `event_waiting`, `mercy_waiting`).
#[test]
fn t125_canonical_modal_blocker_codes_match_web_and_l10n_contract() -> Res {
    let (mut host, g) = host_with_people(12513, 4)?;
    let lvl_cap = sim_rules::cultivation::ladder::level_cap(&g);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.level = lvl_cap;
        p.level_peak = lvl_cap;
    }

    for (modal_kind, expected) in [
        ("perk", "perk_waiting"),
        ("way_glimpse", "glimpse_waiting"),
        ("tribulation", "tribulation_reward_waiting"),
        ("event", "event_waiting"),
        ("mercy", "mercy_waiting"),
    ] {
        seed_modal(&mut host, modal_kind);
        let replies = [
            ("step", decode(&host.step())),
            (
                "pass_season",
                cmd(
                    &mut host,
                    Command::PassSeason {
                        observer_only: false,
                    },
                ),
            ),
            (
                "observer_peek",
                cmd(
                    &mut host,
                    Command::SetObserverMode {
                        enabled: true,
                        detach: false,
                    },
                ),
            ),
            (
                "observer_detach",
                cmd(
                    &mut host,
                    Command::SetObserverMode {
                        enabled: true,
                        detach: true,
                    },
                ),
            ),
            (
                "retire_peacefully",
                cmd(
                    &mut host,
                    Command::EndPlaythrough {
                        retire_peacefully: true,
                    },
                ),
            ),
            (
                "practice_fight",
                cmd(
                    &mut host,
                    Command::RunPracticeFight {
                        opponent_id: None,
                        seed: U64Str("42".to_owned()),
                        opponent_tier: None,
                        exclude_consumables: None,
                    },
                ),
            ),
        ];
        for (label, reply) in replies {
            let code = code_of(&reply);
            assert_eq!(
                code, expected,
                "{label} under {modal_kind} modal must return canonical '{expected}', got {reply:?}"
            );
            assert_ne!(code, "perk_pick_waiting");
            assert_ne!(code, "way_glimpse_waiting");
            assert_ne!(code, "pending_tribulation_reward");
        }
    }

    // Confirm `WayApply` on an already-unlocked Way while `pending_way_glimpse` is set matches `"glimpse_waiting"` (`dao.rs:686`).
    seed_modal(&mut host, "way_glimpse");
    let real_way = g
        .dao_ways
        .iter()
        .find(|(_, k, _)| *k != "w1")
        .map(|(_, k, _)| k.to_owned())
        .ok_or("missing real dao way in GameData")?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.ways_unlocked = Some(json!([real_way.clone()]));
    }
    let bad_way = cmd(
        &mut host,
        Command::WayApply {
            way_id: real_way,
            node_id: 0,
        },
    );
    assert_err(&bad_way, "glimpse_waiting");
    seed_modal(&mut host, "none");

    // Verify `ViewReq::TribulationDetail` works cleanly via cached `CompileGraphs` (`RC-W3R3-04`).
    match view_locale(&mut host, ViewReq::TribulationDetail, "en") {
        Reply::TribulationDetail(tv) => assert_eq!(tv.current_realm_index, 4),
        other => return Err(format!("expected TribulationDetail, got {other:?}")),
    }
    Ok(())
}
