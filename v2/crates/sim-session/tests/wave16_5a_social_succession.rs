//! Wave 16 Sub-Lane `5A` regression tests, Part 4: Post-death Observer detach & Continue
//! succession cleanup, `reorder_plain_art` combat `ArtDef.id` keyspace & `AdoptDiscipleAsChild`,
//! `compute_heir_van_dinh_rank` `"stale"` filter, and live player story hook parity
//! (`RC16-5A-04, 16, 24, 31`).

use std::collections::BTreeSet;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{
    Command, FrontendBlock, PendingModalPayload, Reply, ViewReq, WireError, WireRequest,
};
use sim_core::{IdKey, PersonId, PlaceId, SectId};
use sim_data::{FsAssetSource, GameData, PersonRecord, PlaceRecord, RatingRecord, SectRecord};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};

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
fn lid(n: u32) -> PlaceId {
    PlaceId::from_raw(n).unwrap_or(PlaceId::new(NonZeroU32::MIN))
}
fn sid(n: u32) -> SectId {
    SectId::from_raw(n).unwrap_or(SectId::new(NonZeroU32::MIN))
}

fn host_with_people(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let pl: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Jade Pavilion", "kind": "city", "density": 1.6, "tile": [100, 100]
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), pl);
    let sect: SectRecord = serde_json::from_value(json!({
        "id": "s1", "name": "Cloud Sword Sect", "status": "active", "kind": "minor",
        "leader_id": "p3", "hq_place_id": "l1"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_sect(sid(1), sect);
    for (n, name, age) in [
        (1, "Master Lin", 45.0),
        (2, "Disciple Chen", 19.0),
        (3, "Rival Wu", 40.0),
    ] {
        let rec: PersonRecord = serde_json::from_value(json!({
            "id": format!("p{n}"), "name": name, "alive": true, "is_player": n == 1,
            "age": age, "realm_index": if n == 2 { 0 } else { realm }, "level": if n == 2 { 5 } else { hi },
            "level_peak": hi, "stage": 1, "tu_vi": 10.0, "vitality": 1.0,
            "birth_mode": "thien_dinh", "location_id": "l1",
            "linh_can": {"elements": {"kim": 75.0, "moc": 60.0}},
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
        .mint(&Holder::Player, 20_000.0, &MoneyCause::Custom("t".into()));
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    Ok((host, g))
}

#[test]
fn rc16_5a_04_and_24_post_death_detach_and_continue_succession_stale_rank() -> Res {
    // 1. Post-death detach clears `life_over` & `epitaph`, leaves PendingModal clear, and lets
    //    Observer advance seasons cleanly!
    let (mut host_dead, _) = host_with_people(404, 1)?;
    host_dead
        .db_mut()
        .set_person_alive(pid(1), false)
        .map_err(|e| e.to_string())?;
    host_dead.session_mut().life_over = true;
    host_dead.session_mut().epitaph = "Fell in tribulation.".to_owned();
    assert_ack(&cmd(
        &mut host_dead,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    ));
    assert!(!host_dead.session().life_over);
    assert!(host_dead.session().epitaph.is_empty());
    assert!(host_dead.session().player_id.is_empty());
    if let Reply::PendingModal(pm) = view(&mut host_dead, ViewReq::PendingModal) {
        assert!(
            !matches!(pm.payload, PendingModalPayload::LifeOver { .. }),
            "post-death detached Observer must not be trapped in LifeOver modal"
        );
    }
    let step_rep = cmd(
        &mut host_dead,
        Command::PassSeason {
            observer_only: true,
        },
    );
    assert!(
        matches!(step_rep, Reply::SeasonReport { .. }),
        "detached post-death Observer must advance seasons cleanly (got {step_rep:?})"
    );

    // 2. Continue-mode SucceedLife clears heir travel_job, agent.state, life-scoped frontend
    //    flags, and ignores `"stale"` NPCs when computing heir Vạn Đỉnh rank (`RC16-5A-24`).
    let (mut host, _) = host_with_people(405, 1)?;
    // Set life-scoped frontend flags before succession.
    let mut focus_baselines = std::collections::BTreeMap::new();
    focus_baselines.insert("p3".to_owned(), "high".to_owned());
    let fb = FrontendBlock {
        once_per_bottleneck: true,
        once_per_lifespan: true,
        focus_baselines,
        ..FrontendBlock::default()
    };
    let _ = cmd(&mut host, Command::UpdateFrontend { frontend: fb });
    // Link p2 as child of p1 and place both p2 & p3 in top Vạn Đỉnh realm (realm 4) so ratings count.
    if let Some(p2) = host.db_mut().people.get_mut(pid(2)) {
        p2.parent_id = Some("p1".to_owned());
        p2.realm_index = 4;
        p2.extras
            .insert("travel_job".to_owned(), json!({"dest": "l9", "left": 3}));
        p2.agent = Some(json!({"state": "TRAVELING", "travel": {"dest": "l9"}}));
    }
    if let Some(p3) = host.db_mut().people.get_mut(pid(3)) {
        p3.realm_index = 4;
    }
    // Seed ratings: p3 is `"stale"` with higher rating (500.0), p2 is `"rated"` with 300.0 -> p2 must be rank #1!
    host.db_mut().ratings.insert(
        "p3".to_owned(),
        RatingRecord {
            id: "p3".to_owned(),
            state: Some("stale".to_owned()),
            base: Some(500.0),
            ..RatingRecord::default()
        },
    );
    host.db_mut().ratings.insert(
        "p2".to_owned(),
        RatingRecord {
            id: "p2".to_owned(),
            state: Some("rated".to_owned()),
            base: Some(300.0),
            ..RatingRecord::default()
        },
    );
    // Kill p1 cleanly so SucceedLife runs.
    host.db_mut()
        .set_person_alive(pid(1), false)
        .map_err(|e| e.to_string())?;
    host.session_mut().life_over = true;
    host.session_mut().playthrough_status = "succession".to_owned();
    host.session_mut().karma = 10;
    host.db_mut().rebuild_indices();

    assert_ack(&cmd(
        &mut host,
        Command::SucceedLife {
            heir_id: Some("p2".to_owned()),
            inherit_abode: None,
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    ));
    assert_eq!(host.session().player_id, "p2");
    assert!(!host.session().life_over);
    assert!(!host.frontend().once_per_bottleneck);
    assert!(!host.frontend().once_per_lifespan);
    assert!(host.frontend().focus_baselines.is_empty());
    let heir = host.db().people.get(pid(2)).ok_or("heir p2 missing")?;
    assert!(
        heir.extras.get("travel_job").is_none(),
        "SucceedLife must clear heir travel_job"
    );
    assert_eq!(
        heir.agent.as_ref().and_then(|a| a.get("state")?.as_str()),
        Some("IDLE_CULTIVATING")
    );
    let vd_rank = host
        .session()
        .heir_baselines
        .get("van_dinh_rank")
        .and_then(Value::as_i64);
    assert_eq!(
        vd_rank,
        Some(1),
        "compute_heir_van_dinh_rank must ignore 'stale' NPCs (p2 must be #1)"
    );
    Ok(())
}

#[test]
fn rc16_5a_16_reorder_plain_art_combat_id_and_adopt_disciple_as_child() -> Res {
    let (mut host, g) = host_with_people(416, 1)?;
    // 1. Grant a real Công Pháp manual with combat arts -> `reorder_plain_art` accepts real ArtDef.id
    //    and rejects raw Công Pháp technique ID (`art_not_in_pool`).
    let (tech_id, art_id) = g
        .items_cong_phap
        .templates
        .iter()
        .find_map(|(_, tid, tpl)| {
            let aid = tpl.abilities.iter().find_map(|ab| {
                let a = ab.get("ability_id").and_then(sim_data::DataVal::as_str)?;
                g.combat_arts.get_by_key(a).map(|_| a.to_owned())
            })?;
            Some((tid.to_owned(), aid))
        })
        .ok_or("no cong_phap template with valid combat art in GameData")?;
    if let Some(p1) = host.db_mut().people.get_mut(pid(1)) {
        // Give all 5 elements so any selected template is usable by LinhCan.
        p1.linh_can = Some(
            json!({"elements": {"kim": 80.0, "moc": 80.0, "thuy": 80.0, "hoa": 80.0, "tho": 80.0}}),
        );
        p1.techniques.insert(
            tech_id.clone(),
            sim_data::PersonTechRecord {
                id: Some(tech_id.clone()),
                layer: Some(9),
                level: Some(9),
                ..sim_data::PersonTechRecord::default()
            },
        );
        p1.main_tech = Some(tech_id.clone());
    }
    // Raw technique ID must fail `art_not_in_pool`!
    assert_err(
        &cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "reorder_plain_art".to_owned(),
                target_id: Some(tech_id),
                aux_id: Some("0".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        ),
        "art_not_in_pool",
    );
    // Real combat ArtDef.id succeeds and persists in `plain_art_order`!
    assert_ack(&cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "reorder_plain_art".to_owned(),
            target_id: Some(art_id.clone()),
            aux_id: Some("0".to_owned()),
            flag: None,
            use_treasury_copay: false,
        },
    ));
    let first_ordered = host.db().people.get(pid(1)).and_then(|p| {
        p.extras
            .get("plain_art_order")?
            .as_array()?
            .first()?
            .as_str()
    });
    assert_eq!(first_ordered, Some(art_id.as_str()));

    // 2. `Command::AdoptDiscipleAsChild`: non-disciple fails `not_disciple`; existing disciple
    //    succeeds and appears as `"child"` in `SuccessionDetailView`!
    assert_err(
        &cmd(
            &mut host,
            Command::AdoptDiscipleAsChild {
                person_id: "p3".to_owned(),
            },
        ),
        "not_disciple",
    );
    assert_ack(&cmd(
        &mut host,
        Command::AdoptDisciple {
            person_id: "p2".to_owned(),
        },
    ));
    assert_ack(&cmd(
        &mut host,
        Command::AdoptDiscipleAsChild {
            person_id: "p2".to_owned(),
        },
    ));
    assert_eq!(
        host.db()
            .people
            .get(pid(2))
            .and_then(|p| p.parent_id.as_deref()),
        Some("p1")
    );
    if let Reply::SuccessionDetail(sd) = view(&mut host, ViewReq::SuccessionDetail) {
        let p2_heir = sd
            .heirs
            .iter()
            .find(|h| h.person_id == "p2")
            .ok_or("adopted disciple p2 missing from SuccessionDetailView")?;
        assert_eq!(p2_heir.relation, "child");
    } else {
        return Err("expected SuccessionDetail reply".to_owned());
    }
    Ok(())
}

#[test]
fn rc16_5a_31_all_fired_player_hooks_exist_in_live_events_data() -> Res {
    // 1. Collect every hook name defined in live `assets/data/events*.json`.
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let mut live_hooks: BTreeSet<String> = BTreeSet::new();
    let collect_hooks_from_val = |val: &Value, out: &mut BTreeSet<String>| {
        fn walk(v: &Value, out: &mut BTreeSet<String>) {
            match v {
                Value::Object(m) => {
                    if let Some(h) = m.get("hook").and_then(Value::as_str)
                        && !h.is_empty()
                    {
                        out.insert(h.to_owned());
                    }
                    for child in m.values() {
                        walk(child, out);
                    }
                }
                Value::Array(a) => {
                    for child in a {
                        walk(child, out);
                    }
                }
                _ => {}
            }
        }
        walk(val, out);
    };
    let src_assets = FsAssetSource::new(data_dir.clone(), None);
    for entry in std::fs::read_dir(&data_dir).map_err(|e| e.to_string())? {
        let path = entry.map_err(|e| e.to_string())?.path();
        let name = path.file_name().and_then(|s| s.to_str()).unwrap_or("");
        if name.starts_with("events") && name.ends_with(".json") {
            let bytes =
                sim_data::AssetSource::read_bytes(&src_assets, name).map_err(|e| e.to_string())?;
            let val: Value = serde_json::from_slice(&bytes).map_err(|e| e.to_string())?;
            collect_hooks_from_val(&val, &mut live_hooks);
        }
    }
    // 2. Verify zero dead hook literals in `host_commands.rs` & every wired hook exists in JSON!
    let hc_src = include_str!("../src/host_commands.rs");
    for dead in ["\"on_greet\"", "\"on_craft\"", "\"on_market_trade\""] {
        assert!(
            !hc_src.contains(dead),
            "dead hook {dead} still in host_commands.rs"
        );
    }
    for wired in [
        "on_talk",
        "on_join_sect",
        "on_leave_sect",
        "on_rank_change",
        "on_discover",
        "on_fight_end",
        "on_breakthrough",
        "on_realm_enter",
        "on_tribulation_end",
        "on_arrive",
        "on_secret_realm",
        "on_travel_stretch",
    ] {
        assert!(
            live_hooks.contains(wired),
            "hook '{wired}' not found in live assets/data/events*.json"
        );
    }

    // 3. Live `LeaveSect` and `InteractNpc("talk")` execute cleanly without error!
    let (mut host, _) = host_with_people(431, 1)?;
    let _ = host.db_mut().set_person_sect(pid(1), Some(sid(1)));
    if let Some(p1) = host.db_mut().people.get_mut(pid(1)) {
        p1.sect_rank = Some("ngoai_mon".to_owned());
    }
    host.db_mut().rebuild_indices();
    assert_ack(&cmd(&mut host, Command::LeaveSect { desert: false }));
    // `on_leave_sect` (`RC16-5A-31`) may fire a real event; clear it before testing `talk`.
    host.session_mut().pending_event = Value::Null;
    assert_ack(&cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "talk".to_owned(),
            note: None,
        },
    ));
    Ok(())
}
