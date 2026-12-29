//! Wave 14 Sub-Lane `5A` regression tests (Part B: Petition/Vassal Levers, Residence/Sect Hall,
//! Succession Abode/Herb Ownership, Float Tiles, Live Spar Fuel/Meters & Humanized NPC Acks).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireError, WireRequest};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonDiagramRecord, PersonRecord, PlaceRecord,
    RegionRecord, SectRecord, StandingRecord, TieRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::sects::members::standing_key;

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

fn cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    };
    let Ok(bytes) = serde_json::to_vec(&req) else {
        return Reply::Error {
            error: WireError {
                code: "encode".into(),
                message: "encode".into(),
            },
        };
    };
    serde_json::from_slice(&host.post(&bytes)).unwrap_or_else(|e| Reply::Error {
        error: WireError {
            code: "decode".into(),
            message: e.to_string(),
        },
    })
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

fn assert_err(reply: Reply, want: &str) -> String {
    assert!(
        matches!(reply, Reply::Error { .. }),
        "expected Error({want}), got {reply:?}"
    );
    match reply {
        Reply::Error { error } => {
            assert_eq!(error.code, want, "wrong error: {error:?}");
            error.message
        }
        _ => String::new(),
    }
}

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or(PersonId::new(NonZeroU32::MIN))
}
fn lid(n: u32) -> PlaceId {
    PlaceId::from_u32(n).unwrap_or(PlaceId::new(NonZeroU32::MIN))
}
fn sid(n: u32) -> SectId {
    SectId::from_u32(n).unwrap_or(SectId::new(NonZeroU32::MIN))
}

fn ord_map(v: Value) -> OrdMap<String, Value> {
    serde_json::from_value(v).unwrap_or_default()
}

fn reset_season(host: &mut SimHost, used: f64) {
    host.session_mut().season_time_used = used;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(used);
    }
}

fn set_abs_season(host: &mut SimHost, year: i32, season: u32) {
    let seed = host.seed();
    let rng_state = host.rng_state();
    let mut db = std::mem::replace(host.db_mut(), WorldDb::new());
    let abs = i64::from(year) * 4 + i64::from(season);
    db.world.w_clock = Some(ord_map(
        json!({"id": "w_clock", "year": year, "season": abs, "season_i": season}),
    ));
    host.install_world_state(year, season, seed, rng_state, db, false);
    host.session_mut().player_id = "p1".into();
    host.session_mut().playthrough_mode = "continue".into();
    host.session_mut().playthrough_status = "active".into();
}

fn assert_ledger_balanced(host: &SimHost) {
    let people: Vec<PersonId> = host.db().people.iter().map(|(id, _)| id).collect();
    let sects: Vec<SectId> = host.db().sects.iter().map(|(id, _)| id).collect();
    let gap = host.db().ledger.ledger_gap(&people, &sects);
    assert!(gap.abs() < 1e-6, "ledger gap non-zero: {gap}");
}

fn base_host(seed: u64, realm: i64, stones: f64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    set_abs_season(&mut host, 1200, 0);
    let r1 = RegionId::from_u32(1).ok_or("r1")?;
    host.db_mut().regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".into(),
            name: "R1".into(),
            places: vec!["l1".into()],
            ..Default::default()
        },
    );
    let pl: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Home Peak", "kind": "abode", "region_id": "r1", "tile": [50, 50], "density": 2.0,
        "qi": {"land_density": 2.0, "abode": {"owner": "p1", "grade": 2, "state": "open", "order": [], "dormant": []}}
    })).map_err(|e| e.to_string())?;
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    let p: PersonRecord = serde_json::from_value(json!({
        "id": "p1", "name": "Lin Mo", "alive": true, "is_player": true,
        "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 1,
        "tu_vi": 1000.0, "vitality": 1.0, "location_id": "l1", "home_id": "l1", "abode_grade": 2,
        "linh_can": {"elements": {"kim": 75.0, "moc": 70.0, "hoa": 70.0, "thuy": 70.0, "tho": 70.0}},
        "thien_phu": {"ngo_tinh": 65.0, "can_cot": 65.0, "than_hon": 85.0, "khi_van": 65.0, "dao_tam": 65.0, "mi_luc": 50.0, "nghi_luc": 55.0}
    })).map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), pl);
    host.db_mut().upsert_person(pid(1), p);
    host.db_mut().ledger.set_player_id_raw(Some(pid(1)));
    host.db_mut().rebuild_indices();
    if stones > 0.0 {
        let _ =
            host.db_mut()
                .ledger
                .mint(&Holder::Player, stones, &MoneyCause::Custom("test".into()));
    }
    host.session_mut().player_id = "p1".into();
    host.session_mut().playthrough_mode = "continue".into();
    host.session_mut().playthrough_status = "active".into();
    Ok((host, g))
}

fn add_item(host: &mut SimHost, num: u32, raw: Value) -> String {
    let id = ItemId::from_u32(num).unwrap_or(ItemId::new(NonZeroU32::MIN));
    let mut rec: ItemRecord = serde_json::from_value(raw).unwrap_or_default();
    rec.id = id.to_string();
    host.db_mut().upsert_item(id, rec);
    id.to_string()
}

fn add_place(host: &mut SimHost, num: u32, raw: Value) {
    let mut rec: PlaceRecord = serde_json::from_value(raw).unwrap_or_default();
    rec.id = format!("l{num}");
    host.db_mut().upsert_place(lid(num), rec);
}

fn add_sect(host: &mut SimHost, num: u32, key: &str, kind: &str, hq: &str, stones: f64) -> SectId {
    let s = sid(num);
    let rec: SectRecord = serde_json::from_value(json!({
        "id": s.to_string(), "key": key, "name": key, "kind": kind, "status": "active",
        "hq_place_id": hq, "leans": ["kim", "hoa"]
    }))
    .unwrap_or_default();
    host.db_mut().upsert_sect(s, rec);
    if stones > 0.0 {
        let _ =
            host.db_mut()
                .ledger
                .mint(&Holder::Sect(s), stones, &MoneyCause::Custom("test".into()));
    }
    s
}

fn set_standing(host: &mut SimHost, s: SectId, p: PersonId, standing: f64, contrib: f64) {
    let key = standing_key(s, p);
    host.db_mut().standing.insert(
        key.clone(),
        StandingRecord {
            id: key,
            sect: s.to_string(),
            person: p.to_string(),
            standing,
            contribution: contrib,
            ..Default::default()
        },
    );
}

fn acmd(
    op: &str,
    place_id: Option<&str>,
    work_id: Option<&str>,
    herb_id: Option<&str>,
    seasons: Option<u32>,
) -> Command {
    Command::AbodeOp {
        op: op.into(),
        place_id: place_id.map(str::to_owned),
        work_id: work_id.map(str::to_owned),
        herb_id: herb_id.map(str::to_owned),
        plot_index: None,
        seasons,
    }
}

fn wcmd(op: &str, target_id: Option<&str>, aux_id: Option<&str>, flag: Option<bool>) -> Command {
    Command::WorldMiscOp {
        op: op.into(),
        target_id: target_id.map(str::to_owned),
        aux_id: aux_id.map(str::to_owned),
        flag,
        use_treasury_copay: false,
    }
}

#[test]
fn rc14_5a_11_petition_thien_xu_and_vassal_decree() -> Result<(), String> {
    let (mut host, _g) = base_host(106, 0, 2_000.0)?;
    let s1 = add_sect(&mut host, 1, "kiem_tong", "great", "l1", 5_000.0);
    let s2 = add_sect(&mut host, 2, "thien_xu", "great", "l2", 5_000.0);
    let s3 = add_sect(&mut host, 3, "hac_sat", "great", "l3", 5_000.0);
    let s4 = add_sect(&mut host, 4, "minor_v", "minor", "l4", 10_000.0);
    if let Some(agg) = host.db_mut().sects.get_mut(s3) {
        agg.extras.insert("compact_breach".into(), json!(2.0));
    }
    if let Some(vas) = host.db_mut().sects.get_mut(s4) {
        vas.lord_id = Some(s1.to_string());
        vas.loyalty = Some(50.0);
    }
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_id = Some(s1.to_string());
        p.sect_rank = Some("tong_chu".into());
    }
    set_standing(&mut host, s1, pid(1), 60.0, 199.0);
    assert_err(
        cmd(
            &mut host,
            wcmd("use_sect_lever_petition_thien_xu", Some("s3"), None, None),
        ),
        "insufficient_contribution",
    );
    set_standing(&mut host, s1, pid(1), 60.0, 500.0);
    let tx0 = host.db().ledger.balance(&Holder::Sect(s2));
    assert_ack(cmd(
        &mut host,
        wcmd("use_sect_lever_petition_thien_xu", Some("s3"), None, None),
    ));
    assert!((host.db().ledger.balance(&Holder::Sect(s2)) - (tx0 + 300.0)).abs() < 1e-6);
    assert!(
        (host
            .db()
            .standing
            .get(&standing_key(s1, pid(1)))
            .map_or(0.0, |s| s.contribution)
            - 300.0)
            .abs()
            < 1e-6
    );
    assert_err(
        cmd(
            &mut host,
            wcmd("use_sect_lever_petition_thien_xu", Some("s3"), None, None),
        ),
        "cooldown",
    );

    let v0 = host.db().ledger.balance(&Holder::Sect(s4));
    assert_ack(cmd(
        &mut host,
        wcmd("use_sect_lever_vassal", Some("s4"), Some("soothe"), None),
    ));
    assert!((host.db().ledger.balance(&Holder::Sect(s4)) - (v0 + 200.0)).abs() < 1e-6);
    assert!(
        (host
            .db()
            .sects
            .get(s4)
            .and_then(|s| s.loyalty)
            .unwrap_or(0.0)
            - 65.0)
            .abs()
            < 1e-6
    );
    assert!(
        (host
            .db()
            .standing
            .get(&standing_key(s1, pid(1)))
            .map_or(0.0, |s| s.contribution)
            - 180.0)
            .abs()
            < 1e-6
    );
    assert_err(
        cmd(
            &mut host,
            wcmd("use_sect_lever_vassal", Some("s4"), Some("press"), None),
        ),
        "cooldown",
    );

    set_abs_season(&mut host, 1201, 0);
    let l0 = host.db().ledger.balance(&Holder::Sect(s1));
    assert_ack(cmd(
        &mut host,
        wcmd("use_sect_lever_vassal", Some("s4"), Some("press"), None),
    ));
    let expected_trib = ((v0 + 200.0) * 0.15).min(2500.0).floor();
    assert!((host.db().ledger.balance(&Holder::Sect(s1)) - (l0 + expected_trib)).abs() < 1e-6);
    assert!(
        (host
            .db()
            .sects
            .get(s4)
            .and_then(|s| s.loyalty)
            .unwrap_or(0.0)
            - 50.0)
            .abs()
            < 1e-6
    );
    assert_ledger_balanced(&host);
    Ok(())
}

#[test]
fn rc14_5a_13_and_21_residence_rent_max_grade_and_sect_hall_join_atone() -> Result<(), String> {
    let (mut host, _g) = base_host(107, 1, 10_000.0)?;
    let s1 = add_sect(&mut host, 1, "kiem_tong", "great", "l2", 1_000.0);
    add_place(
        &mut host,
        2,
        json!({"name": "Sect Seat", "kind": "great_seat", "sect_id": "s1", "holder": "s1", "density": 1.6, "tile": [52, 50]}),
    );
    add_place(
        &mut host,
        3,
        json!({"name": "Branch Hall", "kind": "sect_hall", "holder": "s1", "density": 1.2, "tile": [54, 50]}),
    );
    add_place(
        &mut host,
        4,
        json!({"name": "Quiet Village", "kind": "village", "holder": "s1", "density": 1.0, "tile": [56, 50]}),
    );

    let _ = host.db_mut().set_person_location(pid(1), Some(lid(3)));
    assert_ack(cmd(
        &mut host,
        Command::JoinSect {
            sect_id: "s1".into(),
        },
    ));

    host.session_mut().pending_event = Value::Null;
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(2)));
    let b0 = host.db().ledger.balance(&Holder::Player);
    // RC15-5A-16: sect grounds house members by realm; nothing is let to them or charged.
    assert_err(
        cmd(&mut host, acmd("take_residence", None, None, None, Some(2))),
        "sect_houses_you",
    );
    assert!((host.db().ledger.balance(&Holder::Player) - b0).abs() < 1e-6);

    host.session_mut().pending_event = Value::Null;
    assert_ack(cmd(&mut host, Command::LeaveSect { desert: false }));
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(4)));
    reset_season(&mut host, 0.0);
    assert_err(
        cmd(&mut host, acmd("take_residence", None, None, None, Some(3))),
        "invalid_residence_grade",
    );
    let sect_b0 = host.db().ledger.balance(&Holder::Sect(s1));
    let p_b0 = host.db().ledger.balance(&Holder::Player);
    assert_ack(cmd(
        &mut host,
        acmd("take_residence", None, None, None, Some(2)),
    ));
    let paid = p_b0 - host.db().ledger.balance(&Holder::Player);
    assert!(paid > 0.0);
    assert!((host.db().ledger.balance(&Holder::Sect(s1)) - (sect_b0 + paid)).abs() < 1e-6);

    let key = standing_key(s1, pid(1));
    let mut st = StandingRecord {
        id: key.clone(),
        sect: "s1".into(),
        person: "p1".into(),
        standing: -50.0,
        ..Default::default()
    };
    st.extras.insert("expelled_from_sect".into(), json!(true));
    st.extras.insert("expelled_at_season".into(), json!(4700));
    host.db_mut().standing.insert(key, st);
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(3)));
    assert_ack(cmd(
        &mut host,
        Command::AtoneSectExpulsion {
            sect_id: "s1".into(),
        },
    ));
    assert_ledger_balanced(&host);
    Ok(())
}

#[test]
fn rc14_5a_22_succeed_life_abode_before_estate_governs_planted_herbs() -> Result<(), String> {
    let run_case = |owner_is_player: bool| -> Result<(Option<i64>, Option<String>), String> {
        let (mut host, _g) = base_host(108, 1, 1_000.0)?;
        let heir: PersonRecord = serde_json::from_value(json!({
            "id": "p2", "name": "Heir", "alive": true, "age": 18.0, "realm_index": 0,
            "location_id": "l1", "parent_id": "p1"
        }))
        .map_err(|e| e.to_string())?;
        let other: PersonRecord = serde_json::from_value(json!({
            "id": "p9", "name": "Landlord", "alive": true, "age": 40.0, "realm_index": 2, "location_id": "l1"
        }))
        .map_err(|e| e.to_string())?;
        host.db_mut().upsert_person(pid(2), heir);
        host.db_mut().upsert_person(pid(9), other);
        let tid = sim_core::TieId::from_u32(1).ok_or("t1")?;
        host.db_mut().upsert_tie(
            tid,
            TieRecord {
                id: "t1".into(),
                a: "p1".into(),
                b: "p2".into(),
                pin: Some(json!({"kin": "child"})),
                ..Default::default()
            },
        );
        if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
            let ab_owner = if owner_is_player { "p1" } else { "p9" };
            pl.qi = Some(json!({"abode": {"owner": ab_owner, "grade": 2, "state": "open"}}));
        }
        let _planted = add_item(
            &mut host,
            20,
            json!({"owner_id": "p1", "kind": "herb", "template_id": "ngung_khi_thao", "plot": 0, "qty": 1.0}),
        );
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.alive = false;
        }
        host.session_mut().life_over = true;
        host.session_mut().playthrough_status = "succession".into();
        host.session_mut().karma = 500;
        assert_ack(cmd(
            &mut host,
            Command::SucceedLife {
                heir_id: Some("p2".into()),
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
        let heir_grade = host.db().people.get(pid(2)).and_then(|p| p.abode_grade);
        let plant_owner = host
            .db()
            .items
            .get(ItemId::from_u32(20).unwrap_or(ItemId::new(NonZeroU32::MIN)))
            .and_then(|it| it.owner_id.clone());
        Ok((heir_grade, plant_owner))
    };

    let (denied_grade, denied_owner) = run_case(false)?;
    assert_ne!(denied_grade, Some(2));
    assert_ne!(
        denied_owner.as_deref(),
        Some("p2"),
        "planted herb must NOT transfer when abode inheritance fails"
    );

    let (ok_grade, ok_owner) = run_case(true)?;
    assert!(
        ok_grade.is_some_and(|g| g >= 1),
        "expected abode inherited (grade >= 1), got {ok_grade:?}"
    );
    assert_eq!(
        ok_owner.as_deref(),
        Some("p2"),
        "planted herb must transfer when abode inheritance succeeds"
    );
    Ok(())
}

#[test]
fn rc14_5a_24_float_tile_blocks_open_abode_and_prices_teleport() -> Result<(), String> {
    let (mut host, _g) = base_host(109, 2, 10_000.0)?;
    add_place(
        &mut host,
        2,
        json!({"name": "Float Hub A", "kind": "city", "region_id": "r1", "tile": [147.0, 95.0], "density": 1.5, "array": {"teleport": true}}),
    );
    add_place(
        &mut host,
        3,
        json!({"name": "Float Hub B", "kind": "city", "region_id": "r1", "tile": [167.0, 95.0], "density": 1.5, "array": {"teleport": true}}),
    );
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(2)));
    assert_err(
        cmd(
            &mut host,
            acmd("open_abode", Some("147,95"), None, None, None),
        ),
        "not_open_wilderness",
    );
    let bal0 = host.db().ledger.balance(&Holder::Player);
    assert_ack(cmd(&mut host, wcmd("teleport", Some("l3"), None, None)));
    assert_eq!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p.location_id.as_deref()),
        Some("l3")
    );
    let fee = bal0 - host.db().ledger.balance(&Holder::Player);
    assert!(
        fee > 0.0,
        "teleport between float-serialized tiles must charge non-zero distance fee"
    );
    assert_ledger_balanced(&host);
    Ok(())
}

#[test]
fn rc14_5a_25_45_49_live_spar_fuel_burn_meters_and_clean_npc_ack() -> Result<(), String> {
    let (mut host, g) = base_host(110, 2, 10_000.0)?;
    let npc: PersonRecord = serde_json::from_value(json!({
        "id": "p2", "name": "Han Li", "alive": true, "age": 24.0, "realm_index": 2, "level": 60, "level_peak": 60,
        "location_id": "l1", "attitude": 40,
        "linh_can": {"elements": {"kim": 60.0}},
        "thien_phu": {"ngo_tinh": 50.0, "can_cot": 50.0, "than_hon": 50.0, "khi_van": 50.0, "dao_tam": 50.0, "mi_luc": 50.0, "nghi_luc": 50.0},
        "known_diagrams": ["tam_tai"], "diagram": {"id": "tam_tai", "lay": true, "level": 1}
    })).map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid(2), npc);
    let cp_ptb = g
        .items_cong_phap
        .templates
        .iter()
        .find(|(_, _, cp)| {
            cp.effects.iter().any(|v| {
                v.as_str()
                    .is_some_and(|s| s.starts_with("Playing Past the Break"))
            })
        })
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "nine-shao-advent".to_owned());
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.known_diagrams = vec![json!("tam_tai")];
        p.diagram = Some(PersonDiagramRecord {
            id: "tam_tai".into(),
            lay: true,
            level: 1,
            placement: vec!["iron-spark".into()],
            ..Default::default()
        });
        p.main_tech = Some(cp_ptb.clone());
        p.techniques.insert(
            cp_ptb.clone(),
            serde_json::from_value(json!({
                "layer": 4, "proficiency": 100.0,
                "def": {"tech_id": cp_ptb, "name": "Shao", "tier": 3, "tech_kind": "main", "names": ["kim"], "effects": ["Playing Past the Break"]}
            }))
            .map_err(|e| e.to_string())?,
        );
    }
    let bal_p0 = host.db().ledger.balance(&Holder::Player);
    let bal_n0 = host.db().ledger.balance(&Holder::Npc(pid(2)));
    let greet_msg = assert_ack(cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".into(),
            verb: "greet".into(),
            note: None,
        },
    ));
    assert!(
        !greet_msg.contains("p2") && !greet_msg.contains("att=") && !greet_msg.contains("(Δ"),
        "raw token leaked in greet ack: {greet_msg}"
    );
    let msg = assert_ack(cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".into(),
            verb: "spar".into(),
            note: None,
        },
    ));
    assert!(
        !msg.contains("p2") && !msg.contains("att=") && !msg.contains("(Δ"),
        "raw token leaked in ack: {msg}"
    );
    assert!(
        bal_p0 - host.db().ledger.balance(&Holder::Player) > 0.0,
        "player laid diagram must burn fuel"
    );
    assert!(
        (host.db().ledger.balance(&Holder::Npc(pid(2))) - bal_n0).abs() < 1e-6,
        "0-LT NPC burns 0"
    );
    assert!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p.fight_meters.as_ref()?.get("playing_past_the_break"))
            .is_none(),
        "RC15-5A-50: a spar must not write person.fight_meters"
    );
    // RC16-5A-31: `on_fight_end` / `on_talk` hooks may raise a live event; clear before testing limits.
    host.session_mut().pending_event = Value::Null;
    let lim_msg = assert_err(
        cmd(
            &mut host,
            Command::InteractNpc {
                target_id: "p2".into(),
                verb: "spar".into(),
                note: None,
            },
        ),
        "season_interaction_limit",
    );
    assert_ne!(lim_msg, "season_interaction_limit");
    set_abs_season(&mut host, 1200, 1);
    let cd_msg = assert_err(
        cmd(
            &mut host,
            Command::InteractNpc {
                target_id: "p2".into(),
                verb: "spar".into(),
                note: None,
            },
        ),
        "verb_on_cooldown",
    );
    assert_ne!(cd_msg, "verb_on_cooldown");
    assert_ledger_balanced(&host);
    Ok(())
}
