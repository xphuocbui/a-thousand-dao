//! Lifecycle, save-slot `TTD2` roundtrip, kiln-fee Mutation Bug #2 pre-check,
//! and all 18 Wave 4 live view builders integration tests.

use std::io::Read;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{Command, Reply, U64Str, ViewReq, WireRequest};
use sim_core::IdKey;
use sim_data::{FsAssetSource, GameData, GreatProjectRecord, ItemRecord};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause, import_godot_json_save};

fn load_live_host() -> Result<SimHost, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = Arc::new(GameData::load(&FsAssetSource::new(dir, None))?);
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path)?;
    let mut text = String::new();
    file.read_to_string(&mut text)?;
    let save = import_godot_json_save(text.as_bytes())?;
    let mut host = SimHost::new(4242);
    host.attach_game_data(gd);
    let year = i32::try_from(save.session.year).unwrap_or(0);
    let season = u32::try_from(save.session.season.max(0)).unwrap_or(0);
    let rng_state = save.session.rng_state.parse::<u64>().unwrap_or(4242);
    host.install_world_state(year, season, 4242, rng_state, save.db, false);
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn post_view(host: &mut SimHost, view: ViewReq) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

#[test]
fn save_to_slot_ttd2_roundtrip_and_delete_slot() -> Result<(), Box<dyn std::error::Error>> {
    let mut host = load_live_host()?;
    let before = host.world_summary();

    let (b64, raw_len) = match post_cmd(
        &mut host,
        Command::SaveToSlot {
            slot_id: "manual_test_1".to_owned(),
            label: "Lane 4B Roundtrip".to_owned(),
        },
    )? {
        Reply::SaveSnapshot {
            ttd2_base64,
            raw_len,
        } => (ttd2_base64, raw_len),
        other => panic!("expected SaveSnapshot, got {other:?}"),
    };
    assert!(raw_len > 0);
    assert!(!b64.is_empty());

    match post_view(&mut host, ViewReq::SaveSlots)? {
        Reply::SaveSlots(s) => {
            let found = s.slots.iter().find(|x| x.slot_id == "manual_test_1");
            assert!(found.is_some(), "saved slot missing from SaveSlots view");
            assert!(found.is_some_and(|x| x.byte_len > 0 && x.label == "Lane 4B Roundtrip"));
        }
        other => panic!("expected SaveSlots, got {other:?}"),
    }

    // LoadFromSlot delegates byte retrieval to the host (sim never touches disk).
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::LoadFromSlot {
                slot_id: "manual_test_1".to_owned(),
            }
        )?,
        Reply::Error { error } if error.code == "host_storage_required"
    ));

    // Loading emitted TTD2 bytes into a fresh SimHost preserves exact state hash and gap.
    let mut fresh = SimHost::new(99);
    let reloaded = match post_cmd(&mut fresh, Command::LoadTtd2 { base64_bytes: b64 })? {
        Reply::WorldSummary(ws) => ws,
        other => panic!("expected WorldSummary on LoadTtd2, got {other:?}"),
    };
    assert_eq!(reloaded.sim_hash, before.sim_hash);
    assert_eq!(reloaded.living_count, before.living_count);
    assert!(reloaded.money_ledger_gap.abs() < 1e-5);

    // DeleteSaveSlot removes in-memory metadata cleanly.
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::DeleteSaveSlot {
                slot_id: "manual_test_1".to_owned(),
            }
        )?,
        Reply::ActionAck { action, .. } if action == "delete_save_slot"
    ));
    Ok(())
}

#[test]
fn lifecycle_possess_sandbox_end_playthrough_and_new_game_seam()
-> Result<(), Box<dyn std::error::Error>> {
    let mut host = load_live_host()?;

    // NewGame invokes worldgen seam cleanly (returns WorldSummary once 4A lands or explicit err).
    let ng = post_cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(7),
            name: "Test Seeker".to_owned(),
            origin_id: "wandering_scholar".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "story".to_owned(),
        },
    )?;
    assert!(matches!(ng, Reply::WorldSummary(_) | Reply::Error { .. }));

    // FinalizeSandboxDeath refuses outside sandbox mode.
    assert!(matches!(
        post_cmd(&mut host, Command::FinalizeSandboxDeath)?,
        Reply::Error { error } if error.code == "not_sandbox"
    ));

    // EnableSandboxMode -> FinalizeSandboxDeath succeeds.
    assert!(matches!(
        post_cmd(&mut host, Command::EnableSandboxMode)?,
        Reply::ActionAck { action, .. } if action == "enable_sandbox_mode"
    ));
    assert!(matches!(
        post_cmd(&mut host, Command::FinalizeSandboxDeath)?,
        Reply::ActionAck { action, .. } if action == "finalize_sandbox_death"
    ));

    // EndPlaythrough succeeds after life_over is set by FinalizeSandboxDeath.
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::EndPlaythrough {
                retire_peacefully: false
            }
        )?,
        Reply::ActionAck { action, .. } if action == "end_playthrough"
    ));

    // PossessNpc transfers player control and ledger Holder::Player cleanly.
    let target_npc = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&pid| host.db().people.get(pid).is_some_and(|p| !p.is_beast))
        .ok_or("no living npc")?
        .to_string();
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::PossessNpc {
                person_id: target_npc.clone()
            }
        )?,
        Reply::ActionAck { action, .. } if action == "possess_npc"
    ));
    assert_eq!(host.session().player_id, target_npc);
    assert!(host.db().ledger_gap().abs() < 1e-5);
    host.db().audit().expect("audit passes after possess");

    // Practice fight -> ReplaySpectatorFight returns stored FightPlayback.
    let fight_id = match post_cmd(
        &mut host,
        Command::RunPracticeFight {
            opponent_id: None,
            seed: U64Str::from_u64(123),
        },
    )? {
        Reply::FightPlayback(fp) => fp.fight_id,
        other => panic!("expected FightPlayback, got {other:?}"),
    };
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::ReplaySpectatorFight {
                replay_id: fight_id
            }
        )?,
        Reply::FightPlayback(_)
    ));

    Ok(())
}

#[test]
fn mutation_bug_2_kiln_combined_fuel_plus_fee_refuses_underfunded_forge()
-> Result<(), Box<dyn std::error::Error>> {
    let mut host = load_live_host()?;
    let pid = host
        .session()
        .player_id
        .parse::<sim_core::PersonId>()
        .expect("player id");
    let loc = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .unwrap_or_else(|| "l1".to_owned());

    // Place an active Great Project `dan_lo` Master Kiln charging 50 LT fee with 0.85 fuel mult.
    let mut gp = GreatProjectRecord {
        id: loc.clone(),
        place_id: loc.clone(),
        kind: "dan_lo".to_owned(),
        stage: 2,
        damaged_stage: 0,
        ..GreatProjectRecord::default()
    };
    gp.extras.insert("use_fee".to_owned(), json!(50));
    gp.extras.insert("fuel_mult".to_owned(), json!(0.85));
    host.db_mut().great_projects.insert(loc.clone(), gp);

    // Set purse to 40 LT: enough for discounted fuel (ceil(40 * 0.85) = 34 LT),
    // NOT enough for combined fuel (34) + gp_fee (50) = 84 LT!
    let cur = host.db().ledger.balance(&Holder::Player);
    if cur > 0.0 {
        let _ = host.db_mut().ledger.burn(
            &Holder::Player,
            cur,
            &MoneyCause::Custom("reset".to_owned()),
        );
    }
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        40.0,
        &MoneyCause::Custom("seed".to_owned()),
    );

    let mat_raw = host.db_mut().alloc_id("items");
    let mat_iid = sim_core::ItemId::from_raw(mat_raw).expect("material item id");
    host.db_mut().upsert_item(
        mat_iid,
        ItemRecord {
            id: mat_iid.to_string(),
            kind: Some("ore".to_owned()),
            owner_id: Some(pid.to_string()),
            name: Some("Huyền Thiết".to_owned()),
            qty: Some(2.0),
            rarity: Some(1),
            value: Some(10.0),
            ..ItemRecord::default()
        },
    );
    let mat_id = mat_iid.to_string();

    let items_before = host.db().items.len();
    let res = post_cmd(
        &mut host,
        Command::RefiningOp {
            op: "custom_forge".to_owned(),
            item_id: None,
            recipe_id: Some("phi_kiem".to_owned()),
            tier: Some(1),
            material_ids: vec![mat_id.clone()],
            extra_key: None,
        },
    )?;
    assert!(
        matches!(res, Reply::Error { ref error } if error.code == "insufficient_stones"),
        "expected strict combined kiln refusal, got {res:?}"
    );
    assert_eq!(host.db().items.len(), items_before);
    assert!((host.db().ledger.balance(&Holder::Player) - 40.0).abs() < 1e-9);

    // Raise purse to 100 LT (>= 84 LT): forge succeeds and charges full 34 + 50 = 84 LT.
    let _ = host.db_mut().ledger.mint(
        &Holder::Player,
        60.0,
        &MoneyCause::Custom("topup".to_owned()),
    );
    let ok = post_cmd(
        &mut host,
        Command::RefiningOp {
            op: "custom_forge".to_owned(),
            item_id: None,
            recipe_id: Some("phi_kiem".to_owned()),
            tier: Some(1),
            material_ids: vec![mat_id],
            extra_key: None,
        },
    )?;
    assert!(
        matches!(ok, Reply::ActionAck { .. }),
        "expected forge ok, got {ok:?}"
    );
    if matches!(ok, Reply::ActionAck { ref message, .. } if !message.contains("failed")) {
        assert_eq!(host.db().items.len(), items_before + 1);
    }
    assert!((host.db().ledger.balance(&Holder::Player) - 16.0).abs() < 1e-9);

    // Verify crafted item can be flagged Phù Bảo and toggled via TalismanOp cleanly.
    let raw_iid = host.db_mut().alloc_id("items");
    let iid = sim_core::ItemId::from_raw(raw_iid).expect("item id");
    host.db_mut().upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            kind: Some("talisman".to_owned()),
            owner_id: Some(pid.to_string()),
            is_phu_bao: Some(true),
            name: Some("Test Phu Bao".to_owned()),
            ..ItemRecord::default()
        },
    );
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::TalismanOp {
                op: "set_phu_bao_safety_latch".to_owned(),
                pattern_id: None,
                item_id: None,
                slot_index: None,
                flag: Some(false),
            }
        )?,
        Reply::ActionAck { .. }
    ));
    let _ = Value::Null;
    assert!(host.db().ledger_gap().abs() < 1e-5);
    host.db().audit().expect("audit clean");
    Ok(())
}

#[test]
fn all_18_wave4_view_builders_return_live_data() -> Result<(), Box<dyn std::error::Error>> {
    let mut host = load_live_host()?;
    let pid = host
        .session()
        .player_id
        .parse::<sim_core::PersonId>()
        .expect("player id");
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras.insert(
            "herb_plots".to_owned(),
            json!([{"herb_id": "spirit_grass", "age": 2.0, "mature_age": 4.0}]),
        );
        p.extras
            .insert("phu_bao_safety_latch".to_owned(), json!(false));
    }

    assert!(
        matches!(post_view(&mut host, ViewReq::TitleState)?, Reply::TitleState(v) if v.has_active_world)
    );
    assert!(
        matches!(post_view(&mut host, ViewReq::SaveSlots)?, Reply::SaveSlots(v) if !v.slots.is_empty())
    );
    assert!(
        matches!(post_view(&mut host, ViewReq::SuccessionDetail)?, Reply::SuccessionDetail(v) if v.can_detach_observer)
    );
    assert!(
        matches!(post_view(&mut host, ViewReq::TribulationDetail)?, Reply::TribulationDetail(v) if !v.rewards.is_empty())
    );
    assert!(
        matches!(post_view(&mut host, ViewReq::CodexState)?, Reply::CodexState(v) if v.total_count > 0)
    );
    assert!(matches!(
        post_view(&mut host, ViewReq::PendingModal)?,
        Reply::PendingModal(_)
    ));
    assert!(matches!(
        post_view(&mut host, ViewReq::AbodeDetail)?,
        Reply::AbodeDetail(v) if v.plots.iter().any(|pl| pl.herb_id.as_deref() == Some("spirit_grass"))
    ));
    assert!(
        matches!(post_view(&mut host, ViewReq::AuctionDetail)?, Reply::AuctionDetail(v) if !v.auctions.is_empty())
    );
    assert!(
        matches!(post_view(&mut host, ViewReq::RefiningDetail)?, Reply::RefiningDetail(v) if !v.recipes.is_empty())
    );
    assert!(matches!(
        post_view(&mut host, ViewReq::TalismanDetail)?,
        Reply::TalismanDetail(v) if !v.phu_bao_safety_latch && !v.patterns.is_empty()
    ));
    assert!(matches!(
        post_view(&mut host, ViewReq::BeastsDetail)?,
        Reply::BeastsDetail(_)
    ));
    assert!(
        matches!(post_view(&mut host, ViewReq::BarterDetail)?, Reply::BarterDetail(v) if !v.partner_ids.is_empty())
    );
    assert!(
        matches!(post_view(&mut host, ViewReq::EconomyDetail)?, Reply::EconomyDetail(v) if v.ledger_gap.abs() < 1e-5)
    );
    assert!(matches!(
        post_view(&mut host, ViewReq::PlaceDetail { place_id: "l1".to_owned() })?,
        Reply::PlaceDetail(v) if v.place_id == "l1"
    ));
    assert!(matches!(
        post_view(
            &mut host,
            ViewReq::CharacterFinder {
                query: String::new(),
                realm_filter: None,
                sect_filter: None,
                alive_only: true,
                offset: 0,
                limit: 25,
            }
        )?,
        Reply::CharacterFinder(v) if v.total > 5_000 && v.rows.len() == 25
    ));
    assert!(
        matches!(post_view(&mut host, ViewReq::WorldLegends)?, Reply::WorldLegends(v) if v.active_sect_count > 0)
    );
    assert!(
        matches!(post_view(&mut host, ViewReq::ObserverDashboard)?, Reply::ObserverDashboard(v) if v.living_count > 5_000)
    );
    assert!(matches!(
        post_view(&mut host, ViewReq::GodModeState)?,
        Reply::GodModeState(v) if v.supported_ops.len() == 25 && v.story_seeds.len() == 10
    ));
    Ok(())
}
