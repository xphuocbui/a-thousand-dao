//! Wave 16 Sub-Lane `5A` regression tests, Part 1: Modal precedence, Observer peek/purity/detach,
//! Storyteller consent/whitelisting, Guard allowlist, Save slots & NewGame options, Bounty injury,
//! Watch stars, Tier-1 haggle, TTD2 clock sync, and AudioCue parity
//! (`RC16-5A-01, 02, 05, 15, 25, 26, 30, 32, 35`).

use std::collections::BTreeMap;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{
    AudioCue, Command, FrontendBlock, Reply, TurnVerb, U64Str, ViewReq, WireError, WireRequest,
};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId};
use sim_data::{FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, RegionRecord};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey, MoneyCause};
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

fn view(host: &mut SimHost, req_view: ViewReq) -> Reply {
    let req = WireRequest::View {
        view: req_view,
        locale: Some("en".to_owned()),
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
fn assert_ack(reply: &Reply) {
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "expected ActionAck, got {reply:?}"
    );
}

#[track_caller]
fn assert_err(reply: &Reply, want: &str) {
    assert_eq!(
        code_of(reply),
        want,
        "expected Error({want}), got {reply:?}"
    );
}

fn pid(n: u32) -> PersonId {
    PersonId::from_raw(n).unwrap_or(PersonId::new(NonZeroU32::MIN))
}
fn iid(n: u32) -> ItemId {
    ItemId::from_raw(n).unwrap_or(ItemId::new(NonZeroU32::MIN))
}
fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or(PlaceId::new(NonZeroU32::MIN))
}
fn rid(n: u32) -> RegionId {
    RegionId::from_raw(n).unwrap_or(RegionId::new(NonZeroU32::MIN))
}

fn host_with_player(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let reg: RegionRecord = serde_json::from_value(json!({
        "id": "r1", "name": "Central Vale", "places": ["l1"]
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().regions.insert(rid(1), reg);
    let mut mk_fields = OrdMap::new();
    mk_fields.insert("region_id".to_owned(), Value::String("r1".to_owned()));
    host.db_mut().markets.insert(
        "mk:r1".to_owned(),
        MarketRecord {
            id: "mk:r1".to_owned(),
            fields: mk_fields,
        },
    );
    let _ = host.db_mut().ledger.mint(
        &Holder::Pool(MarketKey("r1".to_owned())),
        50_000.0,
        &MoneyCause::Custom("init_pool".into()),
    );
    let pl: sim_data::PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Home Peak", "kind": "abode", "region_id": "r1",
        "density": 2.0, "tile": [50, 50], "bounties": true, "market": true,
        "qi": {"shares": {"moc": 40.0, "hoa": 30.0, "kim": 15.0, "thuy": 10.0, "tho": 5.0},
               "abode": {"owner": "p1", "grade": 2, "state": "open"}}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), pl);
    for (n, name) in [(1, "Test Cultivator"), (2, "Local Trader")] {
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
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Player, 10_000.0, &MoneyCause::Custom("t".into()));
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    Ok((host, g))
}

fn seed_dummy_event(host: &mut SimHost) {
    host.session_mut().pending_event = serde_json::to_value(LiveEvent {
        template_id: "ev_test".to_owned(),
        root_id: "p1".to_owned(),
        title: "Fork in the Path".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Continue".to_owned(),
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    })
    .unwrap_or_default();
}

#[test]
fn rc16_5a_01_modal_precedence_and_mutual_event_mercy_drain() -> Res {
    let (mut host, g) = host_with_player(101, 1)?;
    // Coexisting Event + Mercy: Mercy does NOT block Event, and Event does NOT block Mercy!
    seed_dummy_event(&mut host);
    host.session_mut().pending_mercy = json!({
        "fight_id": "f_mercy_1", "root_id": "p1", "npc_id": "p2", "reason": "duel"
    });
    // Event has higher precedence in PendingModal / PassSeason blocker, yet ChooseMercy is allowed!
    let pass_blk = cmd(
        &mut host,
        Command::PassSeason {
            observer_only: false,
        },
    );
    assert_err(&pass_blk, "event_waiting");
    let mercy_r = cmd(
        &mut host,
        Command::ChooseMercy {
            fight_id: "f_mercy_1".to_owned(),
            action: "spare".to_owned(),
        },
    );
    assert_ack(&mercy_r);
    assert!(host.session().pending_mercy.is_null());

    // Coexisting Perk + Event: Perk is higher than Event -> ResolveEventChoice blocked by Perk!
    let first_perk = g
        .character_edges
        .sections
        .get("perks")
        .and_then(sim_data::DataVal::as_list)
        .and_then(|l| l.first())
        .and_then(|e| e.get("id")?.as_str())
        .unwrap_or("iron_will")
        .to_owned();
    host.session_mut().pending_perk_offer = vec![json!({
        "offer_id": "o1", "root_id": "p1", "options": [first_perk.clone()]
    })];
    let ev_blocked = cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_test".to_owned(),
            choice_id: "c0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    );
    assert_err(&ev_blocked, "perk_waiting");
    // RunTurnVerb MUST also report `perk_waiting`, never `event_waiting` ahead of it.
    let tv_blocked = cmd(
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
    );
    assert_err(&tv_blocked, "perk_waiting");
    // Draining Perk unblocks Event!
    assert_ack(&cmd(
        &mut host,
        Command::CommitPerk {
            perk_id: first_perk,
        },
    ));
    assert_ack(&cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_test".to_owned(),
            choice_id: "c0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    ));
    Ok(())
}

#[test]
fn rc16_5a_02_non_detached_observer_peek_cannot_advance_time() -> Res {
    let (mut host, _) = host_with_player(102, 1)?;
    let before = (host.year(), host.season());
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    ));
    assert_eq!(host.session().player_id, "p1");
    assert_err(
        &cmd(
            &mut host,
            Command::PassSeason {
                observer_only: false,
            },
        ),
        "observer_peek_only",
    );
    assert_err(
        &cmd(
            &mut host,
            Command::PassSeason {
                observer_only: true,
            },
        ),
        "observer_peek_only",
    );
    let step_r = decode(&host.step());
    assert_err(&step_r, "observer_peek_only");
    assert_eq!((host.year(), host.season()), before);

    // Truly detached Observer advances cleanly.
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    ));
    assert!(host.session().player_id.is_empty());
    let rep = cmd(
        &mut host,
        Command::PassSeason {
            observer_only: true,
        },
    );
    assert!(matches!(rep, Reply::SeasonReport { .. }), "got {rep:?}");
    assert_ne!((host.year(), host.season()), before);
    Ok(())
}

#[test]
fn rc16_5a_05_event_guard_prep_ops_and_talisman_context() -> Res {
    let (mut host, g) = host_with_player(105, 1)?;
    // Seed a combat belt pill, a utility talisman, a bound artifact, and Forget the Self prep.
    let belt_recipe = g
        .items_recipes
        .recipes
        .iter()
        .find(|(_, _, r)| r.combat_belt.is_some())
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no combat belt pill recipe in GameData")?;
    let pill: ItemRecord = serde_json::from_value(json!({
        "id": "i10", "kind": "pill", "template_id": belt_recipe, "owner_id": "p1", "qty": 2.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(10), pill);
    let util_tal: ItemRecord = serde_json::from_value(json!({
        "id": "i11", "kind": "talisman", "template_id": "than_hanh", "owner_id": "p1", "qty": 2.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(11), util_tal);
    let bound_art: ItemRecord = serde_json::from_value(json!({
        "id": "i12", "kind": "artifact", "owner_id": "p1", "bound": true, "qty": 1.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(12), bound_art);
    let pb_item: ItemRecord = serde_json::from_value(json!({
        "id": "i13", "kind": "talisman", "template_id": "phu_bao", "is_phu_bao": true,
        "owner_id": "p1", "qty": 1.0, "tier": 1, "charges": 2.0, "max_charges": 2.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(13), pb_item);
    host.db_mut().rebuild_indices();
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.slotted_phu_bao = Some(json!({"item_id": "i13"}));
        p.extras
            .insert("prep_unlocked:opening_stance".to_owned(), Value::Bool(true));
    }
    seed_dummy_event(&mut host);

    // 4 WorldMiscOp FightPrep verbs + toggle_utility_talisman("event") + safety latch PASS under event.
    assert_ack(&cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "set_combat_belt_pill".to_owned(),
            target_id: Some("i10".to_owned()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    ));
    assert_ack(&cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "set_prep_choice_preset".to_owned(),
            target_id: Some("opening_stance".to_owned()),
            aux_id: Some("balanced".to_owned()),
            flag: None,
            use_treasury_copay: false,
        },
    ));
    assert_ack(&cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "apply_advisor_prep_preset".to_owned(),
            target_id: Some("foreseen".to_owned()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    ));
    assert_ack(&cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "set_si_chosen_tag".to_owned(),
            target_id: Some(String::new()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    ));
    assert_ack(&cmd(
        &mut host,
        Command::TalismanOp {
            op: "set_phu_bao_safety_latch".to_owned(),
            item_id: None,
            pattern_id: None,
            slot_index: None,
            flag: Some(true),
        },
    ));
    assert_ack(&cmd(
        &mut host,
        Command::TalismanOp {
            op: "toggle_utility_talisman".to_owned(),
            item_id: Some("i11".to_owned()),
            pattern_id: Some("event".to_owned()),
            slot_index: None,
            flag: Some(true),
        },
    ));

    // Blocked under pending_event: DiscardBoundArtifact, set_phu_bao_blind_auto_arm, set_talisman_guard,
    // and toggle_utility_talisman("breakthrough" | "travel").
    assert_err(
        &cmd(
            &mut host,
            Command::DiscardBoundArtifact {
                item_id: "i12".to_owned(),
            },
        ),
        "event_waiting",
    );
    assert_err(
        &cmd(
            &mut host,
            Command::TalismanOp {
                op: "set_phu_bao_blind_auto_arm".to_owned(),
                item_id: None,
                pattern_id: None,
                slot_index: None,
                flag: Some(true),
            },
        ),
        "event_waiting",
    );
    assert_err(
        &cmd(
            &mut host,
            Command::TalismanOp {
                op: "set_talisman_guard".to_owned(),
                item_id: Some("i11".to_owned()),
                pattern_id: Some("always".to_owned()),
                slot_index: Some(0),
                flag: None,
            },
        ),
        "event_waiting",
    );
    for ctx_name in ["breakthrough", "travel"] {
        assert_err(
            &cmd(
                &mut host,
                Command::TalismanOp {
                    op: "toggle_utility_talisman".to_owned(),
                    item_id: Some("i11".to_owned()),
                    pattern_id: Some(ctx_name.to_owned()),
                    slot_index: None,
                    flag: Some(true),
                },
            ),
            "event_waiting",
        );
    }

    // Static check: guards.rs must never list the 3 retired dead op strings.
    let guards_src = include_str!("../src/actions/guards.rs");
    for dead in ["\"set_work_order\"", "\"slot_phu_bao\"", "\"clear_slot\""] {
        assert!(
            !guards_src.contains(dead),
            "dead op {dead} still in guards.rs"
        );
    }
    Ok(())
}

#[test]
fn rc16_5a_15_observer_sim_hash_purity_and_v1_watchlist_unwatch_pruning() -> Res {
    let (mut host_a, _) = host_with_player(115, 1)?;
    let (mut host_b, _) = host_with_player(115, 1)?;
    for h in [&mut host_a, &mut host_b] {
        assert_ack(&cmd(
            h,
            Command::SetObserverMode {
                enabled: true,
                detach: true,
            },
        ));
    }
    assert_eq!(host_a.sim_hash(), host_b.sim_hash());

    // Host B watches NPCs, sets watch stars, and pins metadata while Host A stays untouched.
    assert_ack(&cmd(
        &mut host_b,
        Command::ObserverWatch {
            watch_kind: "person".to_owned(),
            target_id: "p2".to_owned(),
            watched: true,
        },
    ));
    assert_ack(&cmd(
        &mut host_b,
        Command::WorldMiscOp {
            op: "set_watch_star".to_owned(),
            target_id: Some("p2".to_owned()),
            aux_id: Some("2".to_owned()),
            flag: None,
            use_treasury_copay: false,
        },
    ));
    assert_eq!(
        host_a.sim_hash(),
        host_b.sim_hash(),
        "Read-Only Observer watch/star mutations must not alter sim_hash"
    );
    for _ in 0..8 {
        let _ = cmd(
            &mut host_a,
            Command::PassSeason {
                observer_only: true,
            },
        );
        let _ = cmd(
            &mut host_b,
            Command::PassSeason {
                observer_only: true,
            },
        );
    }
    assert_eq!(
        host_a.sim_hash(),
        host_b.sim_hash(),
        "Twin Read-Only Observer worlds must remain hash-identical across 8 seasons"
    );

    // Seed v1-imported watchlist_* + memorials, then unwatch -> assert all 4 arrays prune cleanly.
    let obs = host_b
        .db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(Default::default);
    obs.insert("watchlist_npcs".to_owned(), json!(["p2"]));
    obs.insert("watchlist_sects".to_owned(), json!(["s1"]));
    obs.insert("watchlist_arcs".to_owned(), json!(["arc_1"]));
    obs.insert(
        "memorials".to_owned(),
        json!([{"person_id": "p2", "name": "Local Trader"}]),
    );
    assert_ack(&cmd(
        &mut host_b,
        Command::ObserverWatch {
            watch_kind: "person".to_owned(),
            target_id: "p2".to_owned(),
            watched: false,
        },
    ));
    assert_ack(&cmd(
        &mut host_b,
        Command::ObserverWatch {
            watch_kind: "sect".to_owned(),
            target_id: "s1".to_owned(),
            watched: false,
        },
    ));
    assert_ack(&cmd(
        &mut host_b,
        Command::ObserverWatch {
            watch_kind: "arc".to_owned(),
            target_id: "arc_1".to_owned(),
            watched: false,
        },
    ));
    let obs_after = host_b
        .db()
        .world
        .w_observer_state
        .as_ref()
        .ok_or("w_observer_state missing")?;
    let still_has_p2 = obs_after
        .get("watchlist_npcs")
        .and_then(Value::as_array)
        .is_some_and(|arr| arr.iter().any(|v| v.as_str() == Some("p2")));
    assert!(
        !still_has_p2,
        "expected p2 pruned from watchlist_npcs after unwatch, got {obs_after:?}"
    );
    for key in ["watchlist_sects", "watchlist_arcs", "memorials"] {
        let empty = obs_after
            .get(key)
            .and_then(Value::as_array)
            .is_none_or(Vec::is_empty);
        assert!(
            empty,
            "expected {key} pruned after unwatch, got {obs_after:?}"
        );
    }
    Ok(())
}

#[test]
fn rc16_5a_25_save_slots_survive_load_rating_frontend_cleared_and_new_game_opts() -> Res {
    let (mut host, _) = host_with_player(125, 1)?;
    let save_rep = cmd(
        &mut host,
        Command::SaveToSlot {
            slot_id: "slot_1".to_owned(),
            label: "Checkpoint 1".to_owned(),
        },
    );
    let b64 = match save_rep {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}")),
    };
    host.session_mut().rating_current.budget = 99;
    let fb = FrontendBlock {
        observer_drawer_open: true,
        outliner_pins: vec!["p2".to_owned()],
        ..FrontendBlock::default()
    };
    let _ = cmd(&mut host, Command::UpdateFrontend { frontend: fb });

    let load_rep = cmd(&mut host, Command::LoadTtd2 { base64_bytes: b64 });
    assert!(
        matches!(load_rep, Reply::WorldSummary(_)),
        "got {load_rep:?}"
    );
    let slots_rep = view(&mut host, ViewReq::SaveSlots);
    match slots_rep {
        Reply::SaveSlots(sv) => {
            assert!(
                sv.slots.iter().any(|s| s.slot_id == "slot_1"),
                "expected slot_1 preserved across LoadTtd2, got {:?}",
                sv.slots
            );
        }
        other => return Err(format!("expected SaveSlots, got {other:?}")),
    }

    // NewGame clears prior rating_current & frontend drawer/pins and forwards all 4 additive fields.
    host.session_mut().rating_current.budget = 77;
    let ng = cmd(
        &mut host,
        Command::NewGame {
            seed: U64Str::from_u64(54321),
            name: "Linh Nhi".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start: false,
            storyteller_preset: "standard".to_owned(),
            playthrough_mode: Some("continue".to_owned()),
            birth_mode: Some("thien_dinh".to_owned()),
            tribulation_enabled: Some(false),
            gender: Some("female".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    );
    assert!(matches!(ng, Reply::WorldSummary(_)), "got {ng:?}");
    assert_eq!(host.session().rating_current.budget, 0);
    assert!(!host.frontend().observer_drawer_open);
    assert_eq!(host.session().playthrough_mode, "continue");
    assert!(!host.session().tribulation_enabled);
    let p_id: PersonId = host
        .session()
        .player_id
        .parse()
        .map_err(|_| "invalid new player id".to_owned())?;
    assert_eq!(
        host.db()
            .people
            .get(p_id)
            .and_then(|p| p.birth_mode.as_deref()),
        Some("thien_dinh")
    );
    assert_eq!(
        host.db().people.get(p_id).and_then(|p| p.gender.as_deref()),
        Some("female")
    );
    Ok(())
}

#[test]
fn rc16_5a_26_bounty_injury_persists_and_auto_pause_story_default() -> Res {
    assert!(
        !FrontendBlock::default()
            .observer_auto_pause
            .world_catastrophe_or_cycle,
        "story preset default must have world_catastrophe_or_cycle == false"
    );
    let mut saw_injury = false;
    for seed in 1_u64..80 {
        let (mut host, _) = host_with_player(seed, 0)?;
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.vitality = 1.0;
            p.sect_id = None;
        }
        let rep = cmd(
            &mut host,
            Command::RunTurnVerb {
                verb: TurnVerb::Mission,
                count: 1,
                target_id: None,
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
        );
        assert!(matches!(rep, Reply::SeasonReport { .. }), "got {rep:?}");
        if let Some(p) = host.db().people.get(pid(1))
            && p.injured_this_season == Some(true)
        {
            assert!(
                p.vitality < 0.99,
                "deferred bounty injury must persist post-season (got vitality={})",
                p.vitality
            );
            saw_injury = true;
            break;
        }
    }
    assert!(
        saw_injury,
        "expected at least one seed in 1..80 to trigger sectless bounty injury"
    );
    Ok(())
}

#[test]
fn rc16_5a_30_storyteller_sandbox_consent_and_key_whitelist() -> Res {
    let (mut host, _) = host_with_player(130, 1)?;
    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    ));
    let mut overrides = BTreeMap::new();
    overrides.insert("bypass_caps".to_owned(), "true".to_owned());
    assert_err(
        &cmd(
            &mut host,
            Command::SetStorytellerRules {
                preset: "sandbox".to_owned(),
                overrides: overrides.clone(),
            },
        ),
        "needs_sandbox_consent",
    );
    assert!(!host.session().cheated);

    // Unknown dial key rejected cleanly without polluting w_storyteller_rules.
    let mut bad = BTreeMap::new();
    bad.insert("bogus_dial".to_owned(), "1.5".to_owned());
    assert_err(
        &cmd(
            &mut host,
            Command::SetStorytellerRules {
                preset: "standard".to_owned(),
                overrides: bad,
            },
        ),
        "invalid_override_key",
    );
    assert!(
        host.db()
            .world
            .w_storyteller_rules
            .as_ref()
            .and_then(|r| r.get("bogus_dial"))
            .is_none()
    );

    // Imported `sandbox_latched = true` with `playthrough_mode = "one_life"` IS authorized.
    host.session_mut().playthrough_mode = "one_life".to_owned();
    host.db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(Default::default)
        .insert("sandbox_latched".to_owned(), Value::Bool(true));
    assert_ack(&cmd(
        &mut host,
        Command::SetStorytellerRules {
            preset: "sandbox".to_owned(),
            overrides,
        },
    ));
    assert!(host.session().cheated);
    assert_eq!(
        host.db()
            .world
            .w_observer_state
            .as_ref()
            .and_then(|m| m.get("sandbox_latched"))
            .and_then(Value::as_bool),
        Some(true)
    );
    Ok(())
}

#[test]
fn rc16_5a_32_living_detach_cancels_sealing_reanchors_natal_and_enforces_cap() -> Res {
    let (mut host, _) = host_with_player(132, 2)?;
    let mat: ItemRecord = serde_json::from_value(json!({
        "id": "i20", "kind": "material", "template_id": "tinh_thiet", "owner_id": "p1",
        "qty": 2.0, "reserved": true
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(20), mat);
    let abs_s = i64::from(host.year()) * 4 + i64::from(host.season());
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sealing_job = Some(json!({
            "kind": "seal_phu_bao", "reserved_items": ["i20"], "ink_lt": 50.0, "seasons_left": 2
        }));
        p.extras.insert(
            "multi_job".to_owned(),
            json!({"kind": "seal_phu_bao", "seasons_left": 2}),
        );
        p.natal_item_id = Some("i99".to_owned());
        p.natal_seasons = Some(12.0);
        p.natal_paused = Some(false);
    }
    host.db_mut().rebuild_indices();

    assert_ack(&cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    ));
    assert_eq!(
        host.db().items.get(iid(20)).and_then(|i| i.reserved),
        Some(false),
        "living detach must cancel sealing_job and unreserve materials"
    );
    let p1 = host.db().people.get(pid(1)).ok_or("p1 missing")?;
    assert_eq!(p1.natal_base_seasons, Some(12));
    assert_eq!(p1.natal_anchor_season, Some(abs_s));
    assert_eq!(p1.natal_seasons, Some(0.0));
    let obs = host
        .db()
        .world
        .w_observer_state
        .as_ref()
        .ok_or("observer state missing")?;
    assert_eq!(
        obs.get("detached_origin").and_then(Value::as_str),
        Some("living")
    );
    assert_eq!(
        obs.get("session_mode").and_then(Value::as_str),
        Some("OBSERVER_READONLY")
    );

    // 32-NPC watchlist cap blocks un-replaced living detach.
    let (mut host_cap, _) = host_with_player(133, 1)?;
    for idx in 10..42_u32 {
        let npc: PersonRecord = serde_json::from_value(json!({
            "id": format!("p{idx}"), "name": format!("Watcher {idx}"), "alive": true,
            "age": 22.0, "realm_index": 0, "level": 1, "location_id": "l1"
        }))
        .map_err(|e| e.to_string())?;
        host_cap.db_mut().upsert_person(pid(idx), npc);
        assert_ack(&cmd(
            &mut host_cap,
            Command::ObserverWatch {
                watch_kind: "person".to_owned(),
                target_id: format!("p{idx}"),
                watched: true,
            },
        ));
    }
    assert_err(
        &cmd(
            &mut host_cap,
            Command::SetObserverMode {
                enabled: true,
                detach: true,
            },
        ),
        "watchlist_full",
    );
    Ok(())
}

#[test]
fn rc16_5a_35_watch_star_haggle_trade_clock_sync_and_audio_cue_parity() -> Res {
    let (mut host, _) = host_with_player(135, 1)?;
    // 1. AudioCue key emitted by ack() exists in assets/data/audio_config.json["ui"]["cues"].
    let audio_raw = include_str!("../../../../assets/data/audio_config.json");
    let audio_json: Value = serde_json::from_str(audio_raw).map_err(|e| e.to_string())?;
    let ui_cues = audio_json
        .get("ui")
        .and_then(|u| u.get("cues"))
        .and_then(Value::as_object)
        .ok_or("audio_config.json missing ui.cues")?;
    let ack_rep = cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "set_watch_star".to_owned(),
            target_id: Some("p2".to_owned()),
            aux_id: Some("2".to_owned()),
            flag: None,
            use_treasury_copay: false,
        },
    );
    match &ack_rep {
        Reply::ActionAck { audio_cues, .. } => {
            assert!(!audio_cues.is_empty());
            for cue in audio_cues {
                if let AudioCue::UiClick { cue_id } = cue {
                    assert!(
                        ui_cues.contains_key(cue_id),
                        "emitted UiClick cue_id '{cue_id}' missing from audio_config.json"
                    );
                }
            }
        }
        other => return Err(format!("expected ActionAck, got {other:?}")),
    }
    assert_err(
        &cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_watch_star".to_owned(),
                target_id: Some("p2".to_owned()),
                aux_id: Some("9".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        ),
        "invalid_star_level",
    );

    // 2. Tier-1 NPC direct trade reflects `haggled_season` discount on finished Tier-1 goods
    // (Wave 25-27F v1 parity `market.gd:1701-1715`: raw materials are haggle-exempt, finished goods
    // like pills take `haggle_quote`, and `barter_tier1` takes partner in `auction_id`, item in `lot_id`).
    let (mut host_plain, _) = host_with_player(136, 1)?;
    let (mut host_hag, _) = host_with_player(136, 1)?;
    for h in [&mut host_plain, &mut host_hag] {
        let item: ItemRecord = serde_json::from_value(json!({
            "id": "i30", "kind": "pill", "template_id": "tu_khi_dan", "owner_id": "p2",
            "qty": 1.0, "tier": 1, "rarity": 1, "value": 200.0
        }))
        .map_err(|e| e.to_string())?;
        h.db_mut().upsert_item(iid(30), item);
        h.db_mut().rebuild_indices();
    }
    let abs_s = i64::from(host_hag.year()) * 4 + i64::from(host_hag.season());
    if let Some(npc) = host_hag.db_mut().people.get_mut(pid(2)) {
        npc.interaction_flags = Some(json!({"haggled_season": abs_s}));
    }
    let before_plain = host_plain.db().ledger.balance(&Holder::Player);
    let before_hag = host_hag.db().ledger.balance(&Holder::Player);
    for h in [&mut host_plain, &mut host_hag] {
        assert_ack(&cmd(
            h,
            Command::AuctionExtraOp {
                op: "barter_tier1".to_owned(),
                auction_id: "p2".to_owned(),
                lot_id: Some("i30".to_owned()),
                bid_lt: Some(1.0),
                watch: None,
            },
        ));
    }
    let paid_plain = before_plain - host_plain.db().ledger.balance(&Holder::Player);
    let paid_hag = before_hag - host_hag.db().ledger.balance(&Holder::Player);
    assert!(
        paid_hag < paid_plain,
        "haggled Tier-1 trade ({paid_hag}) must cost less than non-haggled ({paid_plain})"
    );

    // 3. load_ttd2_bytes synchronizes session.{year,season} with host.{year,season}.
    let _ = cmd(
        &mut host,
        Command::PassSeason {
            observer_only: false,
        },
    );
    let save_b64 = match cmd(
        &mut host,
        Command::SaveToSlot {
            slot_id: "clock_chk".to_owned(),
            label: "Clock".to_owned(),
        },
    ) {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => return Err(format!("expected SaveSnapshot, got {other:?}")),
    };
    let mut fresh = SimHost::new(999);
    fresh.attach_game_data(gd()?);
    let load_clock = cmd(
        &mut fresh,
        Command::LoadTtd2 {
            base64_bytes: save_b64,
        },
    );
    assert!(
        matches!(load_clock, Reply::WorldSummary(_)),
        "got {load_clock:?}"
    );
    assert_eq!(fresh.session().year, i64::from(fresh.year()));
    assert_eq!(fresh.session().season, i64::from(fresh.season()));
    Ok(())
}
