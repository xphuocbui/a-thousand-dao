//! Wave 14 Sub-Lane `5A` mandatory regression tests (Part A: Host, Action Guards, Diagrams,
//! Mission/Bounty, Death Dust, Reload Parity & Hash Invariants).

use std::collections::BTreeMap;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{
    Command, FocusBaselineDto, FrontendBlock, Reply, SettingsPatch, TurnVerb, ViewReq, WireRequest,
};
use sim_core::{GodotPcg32, ItemId, PersonId, PlaceId, SectId};
use sim_data::{DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::SimHost;
use sim_session::worldgen::{WorldGenOptions, generate_world};
use sim_state::{Holder, MoneyCause};

fn gd() -> Result<Arc<GameData>, String> {
    static CELL: OnceLock<Arc<GameData>> = OnceLock::new();
    if let Some(d) = CELL.get() {
        return Ok(d.clone());
    }
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let loaded =
        Arc::new(GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| e.to_string())?);
    let _ = CELL.set(loaded.clone());
    Ok(loaded)
}

fn post(host: &mut SimHost, req: &WireRequest) -> Reply {
    let bytes = serde_json::to_vec(req).unwrap_or_default();
    serde_json::from_slice(&host.post(&bytes)).unwrap_or_else(|e| Reply::Error {
        error: sim_api::WireError {
            code: "decode_err".to_owned(),
            message: e.to_string(),
        },
    })
}

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    post(
        host,
        &WireRequest::Command {
            command,
            locale: Some("en".to_owned()),
        },
    )
}

fn view(host: &mut SimHost, view_req: ViewReq) -> Reply {
    post(
        host,
        &WireRequest::View {
            view: view_req,
            locale: Some("en".to_owned()),
        },
    )
}

fn assert_ack(reply: Reply) -> String {
    assert!(
        matches!(reply, Reply::ActionAck { .. }),
        "expected ActionAck, got {reply:?}"
    );
    match reply {
        Reply::ActionAck { message, .. } => message,
        _ => String::new(),
    }
}

fn assert_err(reply: Reply, want: &str) {
    assert!(
        matches!(reply, Reply::Error { .. }),
        "expected Error({want}), got {reply:?}"
    );
    if let Reply::Error { error } = reply {
        assert_eq!(error.code, want, "wrong error: {error:?}");
    }
}

fn host_with_player(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>, PersonId), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let pid = PersonId::from_u32(1).ok_or("pid")?;
    let lid = PlaceId::from_u32(1).ok_or("lid")?;
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let tv = sim_rules::cultivation::ladder::bar_cost(&g, realm) + 200.0;
    let place = serde_json::from_value(json!({
        "id": "l1", "name": "Home Peak", "kind": "abode", "density": 2.0,
        "qi": {"shares": {"moc": 40.0, "hoa": 30.0, "kim": 15.0, "thuy": 10.0, "tho": 5.0},
               "abode": {"owner": "p1", "grade": 2, "state": "open"}}
    }))
    .map_err(|e| e.to_string())?;
    let person: PersonRecord = serde_json::from_value(json!({
        "id": "p1", "name": "Test Cultivator", "alive": true, "is_player": true,
        "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 3,
        "tu_vi": tv, "vitality": 1.0, "birth_mode": "thien_dinh",
        "location_id": "l1", "home_id": "l1", "abode_grade": 2, "tree_points": 5,
        "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0}},
        "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 60.0, "khi_van": 60.0, "dao_tam": 60.0, "mi_luc": 50.0, "nghi_luc": 50.0}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid, place);
    host.db_mut().upsert_person(pid, person);
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().rebuild_indices();
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Player, 10_000.0, &MoneyCause::Custom("t".into()));
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "active".to_owned();
    Ok((host, g, pid))
}

fn add_item(host: &mut SimHost, id_num: u32, raw: Value) -> ItemId {
    let iid_opt = ItemId::from_u32(id_num);
    assert!(iid_opt.is_some(), "invalid item id {id_num}");
    let iid = iid_opt.unwrap_or(ItemId::new(std::num::NonZeroU32::MIN));
    let parsed: Result<ItemRecord, _> = serde_json::from_value(raw);
    assert!(parsed.is_ok(), "invalid item fixture: {parsed:?}");
    let mut rec = parsed.unwrap_or_default();
    rec.id = iid.to_string();
    host.db_mut().upsert_item(iid, rec);
    iid
}

#[test]
fn rc14_5a_01_pending_event_and_mercy_guard_split() -> Result<(), String> {
    let (mut host, g, pid) = host_with_player(11, 1)?;
    let off_tpl = g
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| t.category == "fight_prep" && t.use_kind == "prep_offense")
        .map(|(_, k, _)| k.to_owned())
        .ok_or("prep_offense")?;
    let pill_tpl = g
        .items_recipes
        .recipes
        .iter()
        .find(|(_, _, r)| r.effect.get("type").and_then(DataVal::as_str) == Some("tam_ma"))
        .map(|(_, k, _)| k.to_owned())
        .ok_or("tam_ma pill")?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.tam_ma = 25.0;
    }
    let tal = add_item(
        &mut host,
        10,
        json!({"owner_id": "p1", "kind": "talisman", "template_id": off_tpl, "qty": 2.0, "tier": 0}),
    );
    let art = add_item(
        &mut host,
        11,
        json!({"owner_id": "p1", "kind": "artifact", "base": "kiem", "tier": 0, "grade": 1, "qty": 1.0}),
    );
    let pill = add_item(
        &mut host,
        12,
        json!({"owner_id": "p1", "kind": "pill", "template_id": pill_tpl, "qty": 2.0, "quality": 1}),
    );
    let starter = g
        .crafting_diagrams
        .diagrams
        .iter()
        .find(|(_, _, d)| d.grade == 0)
        .map(|(_, k, _)| k.to_owned())
        .ok_or("starter diagram")?;

    host.session_mut().pending_event = json!({"id": "ev_foreseen", "template_id": "ev_foreseen"});
    let _ = assert_ack(cmd(
        &mut host,
        Command::SetFightPrep {
            preset_slot: "foreseen".to_owned(),
            offense_talisman: Some(tal.to_string()),
            defense_talisman: None,
        },
    ));
    let _ = assert_ack(cmd(
        &mut host,
        Command::EquipItem {
            item_id: art.to_string(),
            slot: None,
            replace_item_id: None,
        },
    ));
    let _ = assert_ack(cmd(
        &mut host,
        Command::SetDiagram {
            preset_slot: "foreseen".to_owned(),
            diagram_id: starter,
        },
    ));
    let _ = assert_ack(cmd(
        &mut host,
        Command::UseItem {
            item_id: pill.to_string(),
            target_id: None,
        },
    ));
    assert_err(
        cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: pill_tpl,
                qty: 1,
                target_item_id: None,
                herb_picks: None,
            },
        ),
        "event_waiting",
    );
    assert_err(
        cmd(
            &mut host,
            Command::AttemptBreakthrough {
                pill_item_id: None,
                use_talisman: false,
                burn_life: None,
                confirm_bare: None,
            },
        ),
        "event_waiting",
    );

    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = json!({"fight_id": "f1", "target_id": "p2"});
    assert_err(
        cmd(
            &mut host,
            Command::SetFightPrep {
                preset_slot: "foreseen".to_owned(),
                offense_talisman: Some(String::new()),
                defense_talisman: None,
            },
        ),
        "mercy_waiting",
    );
    let art2 = add_item(
        &mut host,
        13,
        json!({"owner_id": "p1", "kind": "artifact", "base": "kiem", "tier": 0, "grade": 1, "qty": 1.0}),
    );
    let _ = assert_ack(cmd(
        &mut host,
        Command::EquipItem {
            item_id: art2.to_string(),
            slot: None,
            replace_item_id: None,
        },
    ));
    Ok(())
}

#[test]
fn rc14_5a_02_and_54_diagram_swap_resets_level_and_lay_requires_owned() -> Result<(), String> {
    let (mut host, g, pid) = host_with_player(12, 3)?;
    let d0 = g
        .crafting_diagrams
        .diagrams
        .iter()
        .find(|(_, _, d)| d.grade == 0)
        .map(|(_, k, _)| k.to_owned())
        .ok_or("d0")?;
    let d_hi = g
        .crafting_diagrams
        .diagrams
        .iter()
        .find(|(_, k, d)| *k != d0.as_str() && d.grade >= 2)
        .map(|(_, k, _)| k.to_owned())
        .ok_or("d_hi")?;
    assert_err(
        cmd(
            &mut host,
            Command::SetDiagramLay {
                preset_slot: "default".to_owned(),
                lay_mode: "auto".to_owned(),
            },
        ),
        "no_diagram",
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.known_diagrams = vec![
            json!({"id": d0, "level": 4}),
            json!({"id": d_hi, "level": 1}),
        ];
        p.extras
            .insert("diagram_levels".to_owned(), json!({ &d0: 4, &d_hi: 1 }));
    }
    let _ = assert_ack(cmd(
        &mut host,
        Command::SetDiagram {
            preset_slot: "default".to_owned(),
            diagram_id: d0.clone(),
        },
    ));
    if let Some(p) = host.db_mut().people.get_mut(pid)
        && let Some(diag) = p.diagram.as_mut()
    {
        assert_eq!(diag.level, 4);
        diag.placement = vec!["art_stale".to_owned()];
        diag.slots
            .push(sim_data::records_entities::DiagramSlotRecord {
                art_id: Some("art_stale".to_owned()),
                condition: None,
            });
    }
    let _ = assert_ack(cmd(
        &mut host,
        Command::SetDiagram {
            preset_slot: "default".to_owned(),
            diagram_id: d_hi,
        },
    ));
    let diag = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.diagram.as_ref())
        .ok_or("diag")?;
    assert_eq!(diag.level, 1);
    assert!(diag.slots.is_empty() && diag.placement.is_empty());

    let _ = assert_ack(cmd(
        &mut host,
        Command::SetDiagram {
            preset_slot: "default".to_owned(),
            diagram_id: d0,
        },
    ));
    assert_eq!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.diagram.as_ref())
            .map(|d| d.level),
        Some(4)
    );
    Ok(())
}

#[test]
fn rc14_5a_14_21_37_mission_cap_sect_hall_and_local_bounty() -> Result<(), String> {
    let (mut host, _g, pid) = host_with_player(14, 1)?;
    let s1 = SectId::from_u32(1).ok_or("s1")?;
    let l_hall = PlaceId::from_u32(2).ok_or("l2")?;
    host.db_mut().upsert_sect(
        s1,
        serde_json::from_value(json!({
            "id": "s1", "key": "azure", "name": "Azure", "status": "active", "hq_place_id": "l99"
        }))
        .map_err(|e| e.to_string())?,
    );
    host.db_mut().upsert_place(
        l_hall,
        serde_json::from_value(json!({
            "id": "l2", "name": "Branch Hall", "kind": "sect_hall", "holder": "s1", "bounties": false
        }))
        .map_err(|e| e.to_string())?,
    );
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Sect(s1), 50_000.0, &MoneyCause::Custom("t".into()));
    let _ = host.db_mut().set_person_sect(pid, Some(s1));
    let _ = host.db_mut().set_person_location(pid, Some(l_hall));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_rank = Some("noi_mon".to_owned());
        p.extras.insert("mission_year".to_owned(), json!(0));
        p.extras.insert("mission_count_year".to_owned(), json!(3));
    }
    let s_before = host.year() * 4 + host.season() as i32;
    let rep = cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 10,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    );
    assert!(matches!(rep, Reply::SeasonReport { .. }), "got {rep:?}");
    let s_after = host.year() * 4 + host.season() as i32;
    assert_eq!(s_after - s_before, 1);

    host.session_mut().life_over = true;
    assert_err(
        cmd(
            &mut host,
            Command::PassSeason {
                observer_only: false,
            },
        ),
        "life_over",
    );
    Ok(())
}

#[test]
fn rc14_5a_22_23_26_36_38_48_death_dust_reload_parity_and_host_invariants() -> Result<(), String> {
    let g = gd()?;
    let (mut host, _, pid) = host_with_player(22, 1)?;
    host.db_mut().ledger.seed_balance(&Holder::Player, 42.375);
    host.session_mut().life_over = true;
    let _ = assert_ack(cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    ));
    assert_eq!(host.db().ledger.person_balance(pid), 0.0);
    assert!(host.db().ledger_gap().abs() < 1e-5);

    let (mut h2, _, _) = host_with_player(26, 0)?;
    assert_err(
        cmd(
            &mut h2,
            Command::PassSeason {
                observer_only: true,
            },
        ),
        "not_observer_mode",
    );

    let _ = assert_ack(cmd(
        &mut h2,
        Command::SetRetreatWakePrefs {
            wake_on_event: false,
            wake_on_season_cap: false,
            max_seasons: 2,
            wake_quest_deadline: None,
            wake_heart_demon: None,
            wake_watched_auction: None,
            wake_upkeep_shortfall: None,
            wake_open_secret_realm: None,
            wake_ripe_herb: None,
        },
    ));
    let herb_id = g
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("herb")?;
    let s_ret0 = h2.year() * 4 + h2.season() as i32;
    let rep_ret = cmd(
        &mut h2,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 25,
            target_id: Some(herb_id),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
},
    );
    assert!(matches!(rep_ret, Reply::SeasonReport { .. }));
    assert!((h2.year() * 4 + h2.season() as i32) - s_ret0 <= 2);

    let h_pre_clock = h2.sim_hash();
    h2.db_mut().world.w_clock = Some({
        let mut m = sim_core::OrdMap::new();
        m.insert("season".to_owned(), json!(9999));
        m
    });
    let _ = cmd(
        &mut h2,
        Command::SetRetreatWakePrefs {
            wake_on_event: false,
            wake_on_season_cap: false,
            max_seasons: 2,
            wake_quest_deadline: None,
            wake_heart_demon: None,
            wake_watched_auction: None,
            wake_upkeep_shortfall: None,
            wake_open_secret_realm: None,
            wake_ripe_herb: None,
        },
    );
    assert_ne!(h2.sim_hash(), h_pre_clock);

    let mut fb = BTreeMap::new();
    fb.insert("p9".to_owned(), "high".to_owned());
    let mut fbs = BTreeMap::new();
    fbs.insert(
        "p9".to_owned(),
        FocusBaselineDto {
            risk_band: "low".to_owned(),
        },
    );
    let rep = cmd(
        &mut h2,
        Command::UpdateFrontend {
            frontend: FrontendBlock {
                focus_baselines: fb,
                focus_baselines_structured: fbs,
                ..FrontendBlock::default()
            },
        },
    );
    match rep {
        Reply::FrontendState { frontend } => {
            assert_eq!(
                frontend.focus_baselines.get("p9").map(String::as_str),
                Some("low")
            );
            assert_eq!(
                frontend
                    .focus_baselines_structured
                    .get("p9")
                    .map(|d| d.risk_band.as_str()),
                Some("low")
            );
        }
        other => panic!("expected FrontendState, got {other:?}"),
    }

    let (world_session, world_db) =
        generate_world(&g, 9014, &WorldGenOptions::default()).map_err(|e| e.to_string())?;
    let mut live = SimHost::new(9014);
    live.attach_game_data(g.clone());
    live.install_world_state(
        1200,
        0,
        9014,
        GodotPcg32::from_seed(9014).state(),
        world_db,
        false,
    );
    *live.session_mut() = world_session;
    for _ in 0..4 {
        let _ = live.step_with_observer(false, "cultivate", None);
    }
    let h_pre_settings = live.sim_hash();
    let _ = cmd(
        &mut live,
        Command::UpdateSettings {
            settings: SettingsPatch {
                locale: Some("vi".to_owned()),
                ..SettingsPatch::default()
            },
        },
    );
    assert_eq!(live.sim_hash(), h_pre_settings);
    let Reply::SaveSnapshot { ttd2_base64, .. } = cmd(&mut live, Command::SaveSnapshot) else {
        panic!("expected SaveSnapshot");
    };
    let mut reloaded = SimHost::new(1);
    reloaded.attach_game_data(g);
    assert!(matches!(
        cmd(
            &mut reloaded,
            Command::LoadTtd2 {
                base64_bytes: ttd2_base64
            }
        ),
        Reply::WorldSummary(_)
    ));
    assert_eq!(live.sim_hash(), reloaded.sim_hash());
    for _ in 0..4 {
        let _ = live.step_with_observer(false, "cultivate", None);
        let _ = reloaded.step_with_observer(false, "cultivate", None);
    }
    assert_eq!(live.sim_hash(), reloaded.sim_hash());

    reloaded.session_mut().life_over = true;
    let _ = assert_ack(cmd(
        &mut reloaded,
        Command::EndPlaythrough {
            retire_peacefully: false,
        },
    ));
    let Reply::SaveSnapshot {
        ttd2_base64: ended_b64,
        ..
    } = cmd(&mut reloaded, Command::SaveSnapshot)
    else {
        panic!("expected SaveSnapshot");
    };
    let mut reloaded_end = SimHost::new(2);
    assert!(matches!(
        cmd(
            &mut reloaded_end,
            Command::LoadTtd2 {
                base64_bytes: ended_b64
            }
        ),
        Reply::WorldSummary(_)
    ));
    assert!(matches!(
        view(&mut reloaded_end, ViewReq::WorldSummary),
        Reply::WorldSummary(ws) if ws.observer_mode
    ));
    Ok(())
}
