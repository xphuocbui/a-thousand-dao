//! Wave 5A Lane 2 integration tests covering `T-031` (Cong Phap speed/harmony/beyond-realm &
//! typed Fate perks/edge/tribulation DTOs), `T-065` (37-verb `CharacterInteractDto`, realm-scaled
//! Sworn Help, zero-slot-burn Trade/Barter, Travel Guard escorts, Vendetta Ambush/Alarm, and
//! `disciple_errand_params` tuple unpacking), and `T-081` (bounded reverse-chronological
//! per-person `biography_events` with `[[id|Name]]` links & FoW-gated NPC ambition).

use std::error::Error;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::Arc;

use serde_json::{Value, json};
use sim_api::{
    CharacterView, Command, CongPhapSlotDto, PendingModalPayload, PendingModalView,
    RelationshipsView, Reply, TurnVerb, ViewReq, WireRequest,
};
use sim_core::{EventId, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::records_entities::{PersonTechDefRecord, PersonTechRecord};
use sim_data::{
    DataVal, EventRecord, FsAssetSource, GameData, PersonRecord, PlaceRecord, RegionRecord,
    SectRecord, TieRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MarketKey};

type Res = Result<(), Box<dyn Error>>;

fn load_gd() -> Result<Arc<GameData>, Box<dyn Error>> {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let src = FsAssetSource::new(manifest_dir.join("../../../assets/data"), None);
    Ok(Arc::new(GameData::load(&src)?))
}

fn send_cmd(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn query_char(
    host: &mut SimHost,
    person_id: Option<&str>,
) -> Result<CharacterView, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::CharacterDetail {
            person_id: person_id.map(str::to_owned),
        },
        locale: Some("en".to_owned()),
    })?;
    let rep: Reply = serde_json::from_slice(&host.post(&req))?;
    match rep {
        Reply::CharacterDetail(view) => Ok(*view),
        other => Err(format!("expected CharacterDetail, got {other:?}").into()),
    }
}

fn mk_host(seed: u64, gd: Arc<GameData>) -> Result<(SimHost, PersonId), Box<dyn Error>> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let nz1 = NonZeroU32::new(1).expect("1");
    let nz2 = NonZeroU32::new(2).expect("2");

    let reg: RegionRecord =
        serde_json::from_str(r#"{"id":"r1","name":"Thanh Châu","continent_id":1}"#)?;
    host.db_mut()
        .regions
        .insert_with_id(RegionId::new(nz1), reg);

    let l1: PlaceRecord = serde_json::from_str(
        r#"{"id":"l1","name":"Bạch Vân Trấn","region_id":"r1","kind":"town","type":"tran","danger":1,"tile":[10,10],"links":[{"to":"l2","seasons":0.8}],"qi":{"density":1.2,"shares":{"moc":0.4,"hoa":0.3,"tho":0.3}}}"#,
    )?;
    let l2: PlaceRecord = serde_json::from_str(
        r#"{"id":"l2","name":"Thanh Phong Thành","region_id":"r1","kind":"city","type":"thanh","danger":2,"tile":[22,10],"links":[{"to":"l1","seasons":0.8}],"qi":{"density":1.5,"shares":{"moc":0.3,"hoa":0.4,"tho":0.3}}}"#,
    )?;
    host.db_mut().places.insert_with_id(PlaceId::new(nz1), l1);
    host.db_mut().places.insert_with_id(PlaceId::new(nz2), l2);

    let sect: SectRecord = serde_json::from_str(
        r#"{"id":"s1","key":"thoi_tinh","name":"Thanh Vân Tông","status":"active","alignment":"chinh","hq_place_id":"l1","members":["p1"]}"#,
    )?;
    host.db_mut().sects.insert_with_id(SectId::new(nz1), sect);

    let pid = PersonId::new(nz1);
    let p1: PersonRecord = serde_json::from_str(
        r#"{"id":"p1","name":"Lâm Phong","alive":true,"is_player":true,"realm_index":0,"level":5,"level_peak":5,"age":22.0,"lifespan":200.0,"vitality":1.0,"location_id":"l1","home_id":"l1","sect_id":"s1","sect_rank":"noi_mon","tam_ma":2.0,"birth_mode":"thien_dinh","origin":"wandering_scholar","thien_phu":{"ngo_tinh":65,"can_cot":65,"than_hon":55,"khi_van":60,"dao_tam":65,"mi_luc":65,"nghi_luc":60},"linh_can":{"elements":{"moc":70,"hoa":60,"kim":50},"variants":{},"road":{}}}"#,
    )?;
    host.db_mut().upsert_person(pid, p1);
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().ledger.seed_balance(&Holder::Player, 5_000.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Sect(SectId::new(nz1)), 20_000.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    host.db_mut()
        .ledger
        .begin_season(&[pid], &[SectId::new(nz1)]);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().edge = true;
    host.session_mut().tribulation_enabled = true;
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l1", "l2"]));
    Ok((host, pid))
}

fn add_npc(
    host: &mut SimHost,
    raw_id: u32,
    name: &str,
    realm: i64,
    loc: &str,
    attitude: i64,
    stones: f64,
) -> Result<PersonId, Box<dyn Error>> {
    let nz = NonZeroU32::new(raw_id).expect("non-zero");
    let pid = PersonId::new(nz);
    let rec: PersonRecord = serde_json::from_value(json!({
        "id": format!("p{raw_id}"),
        "name": name,
        "alive": true,
        "is_player": false,
        "is_beast": false,
        "met_player": true,
        "realm_index": realm,
        "level": (realm * 10 + 1).max(1),
        "level_peak": (realm * 10 + 1).max(1),
        "age": 30.0 + (realm as f64) * 40.0,
        "lifespan": 150.0 + (realm as f64) * 200.0,
        "vitality": 1.0,
        "location_id": loc,
        "attitude": attitude,
        "thien_phu": {
            "ngo_tinh": 55, "can_cot": 55, "than_hon": 55,
            "khi_van": 55, "dao_tam": 55, "mi_luc": 55, "nghi_luc": 55
        },
        "linh_can": {"elements": {"moc": 55, "hoa": 55}, "variants": {}, "road": {}}
    }))?;
    host.db_mut().upsert_person(pid, rec);
    host.db_mut().ledger.seed_balance(&Holder::Npc(pid), stones);
    Ok(pid)
}

#[test]
fn t031_cong_phap_speed_harmony_beyond_realm_and_fate_dtos() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(5031, gd)?;

    // Slot a Tier-0 Wood main manual, a Fire secret art (Wood generates Fire -> harmony 1.15),
    // and a Metal secret art (Metal overcomes Wood -> harmony 0.60).
    let main_def = Arc::new(PersonTechDefRecord {
        tech_id: "t_wood_main".to_owned(),
        name: "Thanh Mộc Quyết".to_owned(),
        tier: 0,
        tech_kind: "main".to_owned(),
        layers: 6,
        names: vec!["moc".to_owned()],
        ..PersonTechDefRecord::default()
    });
    let sec_gen_def = Arc::new(PersonTechDefRecord {
        tech_id: "t_fire_sec".to_owned(),
        name: "Xích Hỏa Bí Thuật".to_owned(),
        tier: 1,
        tech_kind: "secret".to_owned(),
        layers: 6,
        names: vec!["hoa".to_owned()],
        ..PersonTechDefRecord::default()
    });
    let sec_over_def = Arc::new(PersonTechDefRecord {
        tech_id: "t_metal_sec".to_owned(),
        name: "Canh Kim Bí Thuật".to_owned(),
        tier: 1,
        tech_kind: "secret".to_owned(),
        layers: 6,
        names: vec!["kim".to_owned()],
        ..PersonTechDefRecord::default()
    });
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.main_tech = Some("t_wood_main".to_owned());
        p.aux_tech = vec!["t_fire_sec".to_owned(), "t_metal_sec".to_owned()];
        p.techniques.insert(
            "t_wood_main".to_owned(),
            PersonTechRecord {
                id: Some("t_wood_main".to_owned()),
                layer: Some(3),
                level: Some(3),
                def: Some(main_def),
                ..PersonTechRecord::default()
            },
        );
        p.techniques.insert(
            "t_fire_sec".to_owned(),
            PersonTechRecord {
                id: Some("t_fire_sec".to_owned()),
                layer: Some(2),
                level: Some(2),
                def: Some(sec_gen_def),
                ..PersonTechRecord::default()
            },
        );
        p.techniques.insert(
            "t_metal_sec".to_owned(),
            PersonTechRecord {
                id: Some("t_metal_sec".to_owned()),
                layer: Some(2),
                level: Some(2),
                def: Some(sec_over_def),
                ..PersonTechRecord::default()
            },
        );
        p.perks = vec![json!("dao_cot"), json!({"id": "tho_nguyen"})];
    }
    host.session_mut()
        .co_duyen_used
        .insert("0".to_owned(), json!(1));

    let view_qr = query_char(&mut host, None)?;
    let main_slot = view_qr
        .cong_phap
        .iter()
        .find(|s| s.slot == "main")
        .expect("main slot");
    let qr_speed = main_slot
        .manual_speed_factor
        .expect("main manual_speed_factor");
    assert!(qr_speed > 0.0 && qr_speed.is_finite());
    assert_eq!(main_slot.beyond_realm, Some(false));
    assert_eq!(main_slot.harmony_mult, None);

    let aux0 = view_qr
        .cong_phap
        .iter()
        .find(|s| s.slot == "aux:0")
        .expect("aux:0");
    let aux1 = view_qr
        .cong_phap
        .iter()
        .find(|s| s.slot == "aux:1")
        .expect("aux:1");
    assert_eq!(aux0.manual_speed_factor, None);
    assert!(
        (aux0.harmony_mult.expect("fire harmony") - 1.15).abs() < 1e-6,
        "Wood main generates Fire secret -> 1.15x, got {:?}",
        aux0.harmony_mult
    );
    assert!(
        (aux1.harmony_mult.expect("metal harmony") - 0.60).abs() < 1e-6,
        "Metal secret overcomes Wood main -> 0.60x, got {:?}",
        aux1.harmony_mult
    );

    // Fate perks & edge at QR (realm 0).
    let fate_qr = view_qr.fate.as_deref().expect("fate populated");
    assert_eq!(fate_qr.perks.len(), 2);
    assert!(
        fate_qr
            .perks
            .iter()
            .any(|pk| pk.id == "dao_cot" && !pk.description.is_empty())
    );
    assert!(fate_qr.perks.iter().any(|pk| pk.id == "tho_nguyen"));
    assert!(fate_qr.edge.edge_on);
    assert!((fate_qr.edge.gate_bonus_pp - 18.0).abs() < 1e-6);
    assert_eq!(fate_qr.edge.co_duyen_limit, 3);
    assert_eq!(fate_qr.edge.co_duyen_used, 1);
    assert_eq!(fate_qr.edge.co_duyen_left, 2);

    // Advance player to Core Formation (realm_index = 2) -> Tier-0 manual is beyond its max_realm (1),
    // and Heavenly Tribulation preview surfaces upcoming ket_dan_to_nguyen_anh step.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
    }
    let view_cf = query_char(&mut host, None)?;
    let main_cf = view_cf
        .cong_phap
        .iter()
        .find(|s| s.slot == "main")
        .expect("main slot cf");
    assert_eq!(main_cf.beyond_realm, Some(true));
    let cf_speed = main_cf.manual_speed_factor.expect("cf speed");
    assert!(
        cf_speed < qr_speed * 0.5,
        "beyond_realm should penalize speed factor: cf={cf_speed} vs qr={qr_speed}"
    );
    let trib = view_cf
        .fate
        .as_deref()
        .and_then(|f| f.tribulation.as_ref())
        .expect("tribulation preview");
    assert!(trib.enabled);
    assert!(trib.has_upcoming_step);
    assert!(trib.wave_count > 0);
    assert!(trib.boss_pool_count > 0);
    assert!(trib.boss_names.as_ref().is_some_and(|b| !b.is_empty()));

    // Legacy CongPhapSlotDto JSON without new fields deserializes cleanly (additive guarantee).
    let legacy_slot: CongPhapSlotDto = serde_json::from_value(json!({
        "slot": "main",
        "tech_id": "t_wood_main",
        "name": "Thanh Mộc Quyết",
        "layer": 1,
        "elements": ["moc"]
    }))?;
    assert_eq!(legacy_slot.manual_speed_factor, None);
    assert_eq!(legacy_slot.harmony_mult, None);
    assert_eq!(legacy_slot.beyond_realm, None);
    Ok(())
}

#[test]
fn t065_character_interact_37_verbs_and_zero_slot_burn_trade_barter() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(5065, gd)?;
    let npc_id = add_npc(&mut host, 2, "Trần Huyền", 0, "l1", 40, 800.0)?;

    // Self-inspection never emits `interact`.
    let self_view = query_char(&mut host, None)?;
    assert!(self_view.interact.is_none());

    // NPC inspection emits all 37 social verbs (36 authored + `call_favour`).
    let npc_view = query_char(&mut host, Some("p2"))?;
    let interact = npc_view.interact.as_deref().expect("NPC interact DTO");
    assert_eq!(interact.npc_id, "p2");
    assert!(interact.here);
    assert!(interact.met);
    assert_eq!(interact.interactions_used, 0);
    assert_eq!(interact.interactions_max, 2);
    assert_eq!(
        interact.verbs.len(),
        37,
        "expected 36 authored verbs + 1 synthetic call_favour = 37"
    );
    let trade_v = interact
        .verbs
        .iter()
        .find(|v| v.id == "trade")
        .expect("trade verb");
    assert!(trade_v.bypass_season_limit);
    assert!(trade_v.enabled);
    let cf_v = interact
        .verbs
        .iter()
        .find(|v| v.id == "call_favour")
        .expect("call_favour verb");
    assert!(!cf_v.visible);
    assert_eq!(cf_v.disabled_reason.as_deref(), Some("no_callable_favour"));

    // Burn both seasonal social slots with 2 greets.
    for _ in 0..2 {
        let rep = send_cmd(
            &mut host,
            Command::InteractNpc {
                target_id: "p2".to_owned(),
                verb: "greet".to_owned(),
                note: None,
            },
        )?;
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "greet failed: {rep:?}"
        );
    }

    // After 2/2 slots used, `greet` is blocked by `season_interaction_limit`,
    // while `trade` stays enabled AND executes with zero slot burn!
    let after_view = query_char(&mut host, Some("p2"))?;
    let after_int = after_view
        .interact
        .as_deref()
        .expect("interact after 2 greets");
    assert_eq!(after_int.interactions_used, 2);
    let greet_after = after_int
        .verbs
        .iter()
        .find(|v| v.id == "greet")
        .expect("greet");
    assert!(!greet_after.enabled);
    assert_eq!(
        greet_after.disabled_reason.as_deref(),
        Some("season_interaction_limit")
    );
    let trade_after = after_int
        .verbs
        .iter()
        .find(|v| v.id == "trade")
        .expect("trade");
    assert!(
        trade_after.enabled,
        "trade must bypass season interaction limit"
    );

    for v in ["trade", "barter"] {
        let rep = send_cmd(
            &mut host,
            Command::InteractNpc {
                target_id: "p2".to_owned(),
                verb: v.to_owned(),
                note: None,
            },
        )?;
        assert!(
            matches!(rep, Reply::ActionAck { .. }),
            "zero-slot-burn {v} should succeed even at 2/2 slots: {rep:?}"
        );
    }
    let after_trade = query_char(&mut host, Some("p2"))?;
    assert_eq!(
        after_trade
            .interact
            .as_deref()
            .expect("interact")
            .interactions_used,
        2,
        "trade/barter must burn zero seasonal interaction slots"
    );

    // Granting a callable favour reveals `call_favour`.
    let tid = TieId::new(NonZeroU32::new(1).expect("1"));
    host.db_mut().upsert_tie(
        tid,
        TieRecord {
            id: "t1".to_owned(),
            a: pid.to_string(),
            b: npc_id.to_string(),
            favour: Some(json!("p2")),
            pin: Some(json!({"friend": true, "favour": "p2"})),
            ..TieRecord::default()
        },
    );
    let fav_view = query_char(&mut host, Some("p2"))?;
    let fav_int = fav_view.interact.as_deref().expect("interact with favour");
    assert!(fav_int.callable_favours.iter().any(|k| k == "favour"));
    let cf_now = fav_int
        .verbs
        .iter()
        .find(|v| v.id == "call_favour")
        .expect("call_favour");
    assert!(cf_now.visible);

    // Observer mode suppresses `interact`.
    let _ = send_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    )?;
    let obs_view = query_char(&mut host, Some("p2"))?;
    assert!(obs_view.interact.is_none());
    Ok(())
}

#[test]
fn t065_realm_scaled_sworn_help_and_disciple_errand_unpacking() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(5066, gd)?;
    let sib_qr = add_npc(&mut host, 2, "Lý Sơ", 0, "l1", 60, 10_000.0)?;
    let sib_dt = add_npc(&mut host, 3, "Vương Đỉnh", 4, "l1", 60, 50_000.0)?;
    let disc_cf = add_npc(&mut host, 4, "Tiểu Thanh", 2, "l1", 60, 500.0)?;

    // Put disciple in the same sect as master.
    if let Some(d) = host.db_mut().people.get_mut(disc_cf) {
        d.sect_id = Some("s1".to_owned());
        d.sect_rank = Some("noi_mon".to_owned());
        d.master_id = Some("p1".to_owned());
    }
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid.to_string(),
            b: sib_qr.to_string(),
            pin: Some(json!({"ket_nghia": true})),
            ..TieRecord::default()
        },
    );
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(2).expect("2")),
        TieRecord {
            id: "t2".to_owned(),
            a: pid.to_string(),
            b: sib_dt.to_string(),
            pin: Some(json!({"ket_nghia": true})),
            ..TieRecord::default()
        },
    );
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(3).expect("3")),
        TieRecord {
            id: "t3".to_owned(),
            a: pid.to_string(),
            b: disc_cf.to_string(),
            pin: Some(json!({"su_do": "p1"})),
            ..TieRecord::default()
        },
    );

    // Preview sworn help reflects exact realm-scaled stipend caps (3 LT for QR, 2500 LT for DT).
    let qr_v = query_char(&mut host, Some("p2"))?;
    let qr_int = qr_v.interact.as_deref().expect("qr interact");
    assert!(qr_int.can_call_sworn_help);
    assert_eq!(qr_int.sworn_help_expected_lt, Some(3.0));

    let dt_v = query_char(&mut host, Some("p3"))?;
    let dt_int = dt_v.interact.as_deref().expect("dt interact");
    assert!(dt_int.can_call_sworn_help);
    assert_eq!(dt_int.sworn_help_expected_lt, Some(2500.0));

    let bal0 = host.db().ledger.balance(&Holder::Player);
    let rep_qr = send_cmd(
        &mut host,
        Command::CallSwornSiblingHelp {
            target_id: "p2".to_owned(),
            reason: "aid".to_owned(),
        },
    )?;
    assert!(matches!(rep_qr, Reply::ActionAck { .. }), "{rep_qr:?}");
    let bal1 = host.db().ledger.balance(&Holder::Player);
    assert!(
        (bal1 - bal0 - 3.0).abs() < 1e-6,
        "QR sworn sibling aid should be 3 LT (not hardcoded 50): delta={}",
        bal1 - bal0
    );

    let rep_dt = send_cmd(
        &mut host,
        Command::CallSwornSiblingHelp {
            target_id: "p3".to_owned(),
            reason: "aid".to_owned(),
        },
    )?;
    assert!(matches!(rep_dt, Reply::ActionAck { .. }), "{rep_dt:?}");
    let bal2 = host.db().ledger.balance(&Holder::Player);
    assert!(
        (bal2 - bal1 - 2500.0).abs() < 1e-6,
        "DT sworn sibling aid should be 2500 LT (not hardcoded 50): delta={}",
        bal2 - bal1
    );

    // Disciple errand tuple unpacking (`disciple_errand_params` returns `(lt=400, tu_vi=75, seasons=2)` for CF gather).
    let disc_tv_before = host.db().people.get(disc_cf).map_or(0.0, |p| p.tu_vi);
    let disc_lv_before = host.db().people.get(disc_cf).map_or(0, |p| p.level);
    let standing_key =
        sim_world::sects::members::standing_key(SectId::new(NonZeroU32::new(1).expect("1")), pid);
    let cp_before = host
        .db()
        .standing
        .get(&standing_key)
        .map_or(0.0, |s| s.contribution);
    if let Some(d) = host.db_mut().people.get_mut(disc_cf) {
        d.extras.insert("active_errand".to_owned(), json!("gather"));
        d.extras.insert("errand_seasons_left".to_owned(), json!(1));
    }
    let bal_pre_errand = host.db().ledger.balance(&Holder::Player);
    let _ = send_cmd(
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
    let cp_after = host
        .db()
        .standing
        .get(&standing_key)
        .map_or(0.0, |s| s.contribution);
    let bal_post_errand = host.db().ledger.balance(&Holder::Player);
    let disc_after = host.db().people.get(disc_cf).expect("disciple");
    assert!(
        (bal_post_errand - bal_pre_errand) >= 400.0 - 1e-6,
        "master should receive CF errand 400 LT, got {}",
        bal_post_errand - bal_pre_errand
    );
    assert!(
        (cp_after - cp_before - 24.0).abs() < 1e-6,
        "sect contribution should be 8*(1+2)=24 CP, NOT mis-unpacked tu_vi=75; got {}",
        cp_after - cp_before
    );
    assert!(
        disc_after.tu_vi - disc_tv_before >= 74.0 || disc_after.level > disc_lv_before,
        "disciple should gain 75.0 Tu Vi from errand (not old 30.0 fallback): tv {}->{}, lv {}->{}",
        disc_tv_before,
        disc_after.tu_vi,
        disc_lv_before,
        disc_after.level
    );
    Ok(())
}

#[test]
fn t065_travel_guard_escorts_and_vendetta_ambush_alarm() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(5067, gd)?;
    detach_test_sect(&mut host, pid);
    let escort = add_npc(&mut host, 2, "Hộ Vệ Lan", 1, "l1", 70, 200.0)?;
    let enemy = add_npc(&mut host, 3, "Huyết Sát", 1, "l2", -80, 200.0)?;

    // Pin living companion escort -> relocates on travel arrival to l2!
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid.to_string(),
            b: escort.to_string(),
            pin: Some(json!({"companion": true})),
            ..TieRecord::default()
        },
    );
    // Add active blood feud with `enemy` at destination `l2`.
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(2).expect("2")),
        TieRecord {
            id: "t2".to_owned(),
            a: pid.to_string(),
            b: enemy.to_string(),
            feud: Some(json!({"p3": true})),
            ..TieRecord::default()
        },
    );

    // 1-season travel to l2 relocates companion escort alongside player.
    let rep = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some("l2".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert!(matches!(rep, Reply::SeasonReport { .. }), "{rep:?}");
    assert_eq!(
        host.db()
            .people
            .get(pid)
            .and_then(|p| p.location_id.as_deref()),
        Some("l2")
    );
    assert_eq!(
        host.db()
            .people
            .get(escort)
            .and_then(|p| p.location_id.as_deref()),
        Some("l2"),
        "living companion escort must relocate alongside the player on arrival"
    );

    // Direct Alarm Array vs unguarded Vendetta Ambush verification via `SimHost` state:
    // Remove escort and clear any cooldown -> undetected ambush schedules `feud_vendetta_ambush`.
    let _ = host
        .db_mut()
        .ties
        .remove(TieId::new(NonZeroU32::new(1).expect("1")));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.interaction_flags = None;
        p.home_id = Some("l1".to_owned());
        if let Some(tp) = p.thien_phu.as_mut() {
            tp.than_hon = 40.0;
        }
    }
    host.session_mut().pending_event = Value::Null;
    // Place enemy alone at `l2` (region `r1`), move former escort back to `l1`, and install
    // Alarm Array at `l1`: Alarm Array detects early & foils ambush.
    let _ = host
        .db_mut()
        .set_person_location(escort, Some(PlaceId::new(NonZeroU32::new(1).expect("1"))));
    let _ = host
        .db_mut()
        .set_person_location(enemy, Some(PlaceId::new(NonZeroU32::new(2).expect("2"))));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras
            .insert("abode_formations".to_owned(), json!({"canh_gioi_tran": 1}));
    }
    // Search deterministic seasons until a travel back to l1 triggers the foiled ambush event.
    let mut foiled_seen = false;
    for attempt in 0..24 {
        let _ = host
            .db_mut()
            .set_person_location(pid, Some(PlaceId::new(NonZeroU32::new(2).expect("2"))));
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.interaction_flags = None;
            p.extras.shift_remove("travel_job");
        }
        host.session_mut().pending_event = Value::Null;
        sim_story::events::pulse::clear_pending_event(host.db_mut());
        let _ = send_cmd(
            &mut host,
            Command::RunTurnVerb {
                verb: TurnVerb::Travel,
                count: 1,
                target_id: Some("l1".to_owned()),
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
        )?;
        if host
            .db()
            .events
            .iter()
            .any(|(_, e)| e.event_type.as_deref() == Some("vendetta_ambush_foiled"))
        {
            foiled_seen = true;
            assert_ne!(
                host.session()
                    .pending_event
                    .get("template_id")
                    .and_then(Value::as_str),
                Some("feud_vendetta_ambush"),
                "Alarm-foiled ambush should not force undetected ambush combat on attempt {attempt}"
            );
            break;
        }
    }
    assert!(
        foiled_seen,
        "Alarm Array should detect & foil blood-feud vendetta ambush"
    );

    // Without Alarm Array, an undetected blood-feud ambush schedules the 2-choice pending event.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras.shift_remove("abode_formations");
    }
    let mut ambush_scheduled = false;
    for _ in 0..24 {
        let _ = host
            .db_mut()
            .set_person_location(pid, Some(PlaceId::new(NonZeroU32::new(2).expect("2"))));
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.interaction_flags = None;
            p.extras.shift_remove("travel_job");
        }
        host.session_mut().pending_event = Value::Null;
        host.session_mut().pending_mercy = Value::Null;
        host.session_mut().pending_perk_offer.clear();
        host.session_mut().pending_way_glimpse = Value::Null;
        host.session_mut().pending_tribulation_reward = Value::Null;
        sim_story::events::pulse::clear_pending_event(host.db_mut());
        let _ = send_cmd(
            &mut host,
            Command::RunTurnVerb {
                verb: TurnVerb::Travel,
                count: 1,
                target_id: Some("l1".to_owned()),
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
        )?;
        if host
            .session()
            .pending_event
            .get("template_id")
            .and_then(Value::as_str)
            == Some("feud_vendetta_ambush")
        {
            ambush_scheduled = true;
            let choices = host
                .session()
                .pending_event
                .get("choices")
                .and_then(Value::as_array)
                .expect("2 ambush choices");
            assert_eq!(choices.len(), 2);
            // Cooldown must be committed on player.
            assert!(
                host.db()
                    .people
                    .get(pid)
                    .and_then(|p| p.interaction_flags.as_ref())
                    .and_then(|f| f.get("feud_ambush_cooldown_until"))
                    .and_then(Value::as_i64)
                    .is_some()
            );
            break;
        }
    }
    assert!(
        ambush_scheduled,
        "Undetected blood-feud vendetta ambush should schedule 2-choice pending event"
    );
    Ok(())
}

#[test]
fn t081_biography_events_rich_links_and_fow_gated_npc_ambition() -> Res {
    let gd = load_gd()?;
    let (mut host, _pid) = mk_host(5081, gd)?;
    let npc_id = add_npc(&mut host, 2, "Mộ Dung Tuyết", 2, "l1", 10, 500.0)?;

    // Seed NPC with hidden ambition, arc, milestone, and travel intent.
    if let Some(n) = host.db_mut().people.get_mut(npc_id) {
        n.agent = Some(json!({
            "goal": "usurp_elder_seat",
            "arc_id": "arc_42",
            "milestone": {
                "kind": "usurp_elder_seat",
                "started_season": 0,
                "resolve_season": 5,
            },
            "travel": {
                "dest_id": "l2",
                "eta_seasons": 2,
            }
        }));
    }

    // Insert 70 normal events + 1 hidden chronicle + 1 noisy faded tie_end stub for p2.
    for i in 1..=70_u32 {
        let eid = EventId::new(NonZeroU32::new(i).expect("nz"));
        let text = if i == 70 {
            "[[p2|Mộ Dung Tuyết]] triumphed over Lâm Phong at Thanh Phong Thành.".to_owned()
        } else {
            format!("Mộ Dung Tuyết advanced in year {i} at Bạch Vân Trấn.")
        };
        host.db_mut().upsert_event(
            eid,
            EventRecord {
                id: format!("e{i}"),
                year: i64::from(i),
                season: i64::from(i % 4),
                event_type: Some("breakthrough".to_owned()),
                text,
                news: Some(true),
                people: vec![json!("p2"), json!("p1")],
                places: vec![json!(if i == 70 { "l2" } else { "l1" })],
                ..EventRecord::default()
            },
        );
    }
    host.db_mut().upsert_event(
        EventId::new(NonZeroU32::new(90).expect("90")),
        EventRecord {
            id: "e90".to_owned(),
            year: 90,
            season: 0,
            event_type: Some("chronicle".to_owned()),
            text: "Secret chronicle".to_owned(),
            people: vec![json!("p2")],
            data: Some(json!({"secret": true, "uncovered": false, "chronicle": true})),
            ..EventRecord::default()
        },
    );
    host.db_mut().upsert_event(
        EventId::new(NonZeroU32::new(91).expect("91")),
        EventRecord {
            id: "e91".to_owned(),
            year: 91,
            season: 0,
            event_type: Some("tie_end".to_owned()),
            text: "Faded stub".to_owned(),
            people: vec![json!("p2")],
            data: Some(json!({"reason": "faded"})),
            ..EventRecord::default()
        },
    );

    // 1. Mortal mode with attitude 10 (< 30) and no rumour: ambition is strictly FoW-hidden.
    let view_mortal = query_char(&mut host, Some("p2"))?;
    let bio = view_mortal
        .biography_events
        .as_ref()
        .expect("biography_events");
    assert_eq!(bio.len(), 64, "biography_events must be bounded to 64");
    assert_eq!(view_mortal.biography_total, Some(70));
    assert!(
        bio.windows(2)
            .all(|w| (w[0].year, w[0].season) >= (w[1].year, w[1].season)),
        "biography_events must be reverse-chronological"
    );
    assert!(
        !bio.iter().any(|e| e.id == "e90" || e.id == "e91"),
        "hidden chronicles and faded tie_end stubs must be excluded"
    );
    let top = &bio[0];
    assert_eq!(top.id, "e70");
    assert!(
        top.text_markup.contains("[[p2|Mộ Dung Tuyết]]"),
        "existing [[id|Name]] link must be preserved: {}",
        top.text_markup
    );
    assert!(
        !top.text_markup.contains("[[[[p2"),
        "must never double-wrap [[id|Name]] links: {}",
        top.text_markup
    );
    assert!(
        top.text_markup.contains("[[p1|Lâm Phong]]")
            && top.text_markup.contains("[[l2|Thanh Phong Thành]]"),
        "plain entity mentions should be enriched with [[id|Name]] links: {}",
        top.text_markup
    );

    let amb_hidden = view_mortal.ambition.as_deref().expect("ambition dto");
    assert!(!amb_hidden.visible);
    assert_eq!(amb_hidden.visibility_reason, "hidden");
    assert_eq!(amb_hidden.goal_id, None);
    assert_eq!(amb_hidden.goal_label, None);
    assert_eq!(amb_hidden.arc_id, None);
    assert_eq!(amb_hidden.milestone_kind, None);
    assert_eq!(amb_hidden.traveling, None);
    assert_eq!(amb_hidden.travel_dest_id, None);

    // 2. Raising attitude to 30 reveals ambition & travel intent.
    if let Some(n) = host.db_mut().people.get_mut(npc_id) {
        n.attitude = Some(json!(30));
    }
    let view_att = query_char(&mut host, Some("p2"))?;
    let amb_att = view_att.ambition.as_deref().expect("ambition att");
    assert!(amb_att.visible);
    assert_eq!(amb_att.visibility_reason, "attitude");
    assert_eq!(amb_att.goal_id.as_deref(), Some("usurp_elder_seat"));
    assert_eq!(amb_att.arc_id.as_deref(), Some("arc_42"));
    assert_eq!(amb_att.milestone_kind.as_deref(), Some("usurp_elder_seat"));
    assert_eq!(amb_att.traveling, Some(true));
    assert_eq!(amb_att.travel_dest_id.as_deref(), Some("l2"));
    assert_eq!(amb_att.travel_eta_seasons, Some(2));

    // 3. Low attitude + fresh rumour reveals; stale rumour (> 8 seasons) re-hides.
    if let Some(n) = host.db_mut().people.get_mut(npc_id) {
        n.attitude = Some(json!(0));
        n.extras.insert("rumour_seen_season".to_owned(), json!(0));
    }
    let view_rumour = query_char(&mut host, Some("p2"))?;
    let amb_rumour = view_rumour.ambition.as_deref().expect("ambition rumour");
    assert!(amb_rumour.visible);
    assert_eq!(amb_rumour.visibility_reason, "rumour");

    if let Some(n) = host.db_mut().people.get_mut(npc_id) {
        n.extras.insert("rumour_seen_season".to_owned(), json!(-20));
    }
    let view_stale = query_char(&mut host, Some("p2"))?;
    assert!(!view_stale.ambition.as_deref().expect("stale").visible);

    // 4. Observer mode is omniscient even at attitude -50 with stale rumour.
    if let Some(n) = host.db_mut().people.get_mut(npc_id) {
        n.attitude = Some(json!(-50));
    }
    let _ = send_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    )?;
    let view_obs = query_char(&mut host, Some("p2"))?;
    let amb_obs = view_obs.ambition.as_deref().expect("ambition obs");
    assert!(amb_obs.visible);
    assert_eq!(amb_obs.visibility_reason, "observer");
    assert_eq!(amb_obs.goal_id.as_deref(), Some("usurp_elder_seat"));
    assert_eq!(amb_obs.travel_dest_id.as_deref(), Some("l2"));
    Ok(())
}

fn query_pending_modal(host: &mut SimHost) -> Result<PendingModalView, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::PendingModal,
        locale: Some("en".to_owned()),
    })?;
    let rep: Reply = serde_json::from_slice(&host.post(&req))?;
    match rep {
        Reply::PendingModal(v) => Ok(v),
        other => Err(format!("expected PendingModal, got {other:?}").into()),
    }
}

fn query_relationships(
    host: &mut SimHost,
    person_id: Option<&str>,
) -> Result<RelationshipsView, Box<dyn Error>> {
    let req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::Relationships {
            person_id: person_id.map(str::to_owned),
        },
        locale: Some("en".to_owned()),
    })?;
    let rep: Reply = serde_json::from_slice(&host.post(&req))?;
    match rep {
        Reply::Relationships(v) => Ok(v),
        other => Err(format!("expected Relationships, got {other:?}").into()),
    }
}

fn trigger_undetected_ambush(
    host: &mut SimHost,
    pid: PersonId,
    max_attempts: usize,
) -> Result<bool, Box<dyn Error>> {
    for _ in 0..max_attempts {
        let _ = host
            .db_mut()
            .set_person_location(pid, Some(PlaceId::new(NonZeroU32::new(2).expect("2"))));
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.interaction_flags = None;
            p.extras.shift_remove("travel_job");
            p.extras.shift_remove("abode_formations");
        }
        host.session_mut().pending_event = Value::Null;
        host.session_mut().pending_mercy = Value::Null;
        host.session_mut().pending_perk_offer.clear();
        host.session_mut().pending_way_glimpse = Value::Null;
        host.session_mut().pending_tribulation_reward = Value::Null;
        sim_story::events::pulse::clear_pending_event(host.db_mut());
        let rep = send_cmd(
            host,
            Command::RunTurnVerb {
                verb: TurnVerb::Travel,
                count: 1,
                target_id: Some("l1".to_owned()),
                route_posture: None,
                travel_talismans: None,
                manual_material_ids: None,
                catalyst_id: None,
            },
        )?;
        assert!(
            matches!(rep, Reply::SeasonReport { .. }),
            "Travel in trigger_undetected_ambush failed: {rep:?}"
        );
        if host
            .session()
            .pending_event
            .get("template_id")
            .and_then(Value::as_str)
            == Some("feud_vendetta_ambush")
        {
            return Ok(true);
        }
    }
    Ok(false)
}

fn detach_test_sect(host: &mut SimHost, pid: PersonId) {
    let _ = host
        .db_mut()
        .sects
        .remove(SectId::new(NonZeroU32::new(1).expect("1")));
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_id = None;
    }
    // Seed 20 living cultivators in a distant region (`r99` / `l99`) so `S5_duels` uses its
    // real-world `fighters.len() >= 20` local-only pairing instead of cross-location pairing
    // a lone test NPC against newly arrived high-realm cast NPCs.
    let nz99 = NonZeroU32::new(99).expect("99");
    if host.db().regions.get(RegionId::new(nz99)).is_none() {
        if let Ok(reg) = serde_json::from_str::<RegionRecord>(
            r#"{"id":"r99","name":"Viễn Vực","continent_id":2}"#,
        ) {
            host.db_mut()
                .regions
                .insert_with_id(RegionId::new(nz99), reg);
        }
        if let Ok(pl) = serde_json::from_str::<PlaceRecord>(
            r#"{"id":"l99","name":"Tĩnh Đảo","region_id":"r99","kind":"wild","type":"hoang","danger":1,"tile":[90,90],"links":[],"qi":{"density":1.0,"shares":{"moc":1.0}}}"#,
        ) {
            host.db_mut().places.insert_with_id(PlaceId::new(nz99), pl);
        }
        for raw_id in 100..120_u32 {
            let _ = add_npc(host, raw_id, &format!("Tu Sĩ {raw_id}"), 1, "l99", 0, 50.0);
        }
    }
}

/// Spec 1 (`RC-W5AR2-01` / `P0-1`): Typed `LiveEvent` + `store_pending_event` resolves BOTH
/// `choice_0` (win + loss) and `choice_1` (Slip Away + failure `khi_huyet_loss_pct: 12.0`)
/// cleanly end-to-end with zero soft-lock.
#[test]
fn t065_vendetta_ambush_resolves_both_choices_end_to_end() -> Res {
    let gd = load_gd()?;

    // --- 1a. choice_0 (Stand & Fight — win branch + mercy + PassSeason) ---
    let (mut host, pid) = mk_host(5101, Arc::clone(&gd))?;
    detach_test_sect(&mut host, pid);
    let enemy = add_npc(&mut host, 3, "Huyết Ảnh", 0, "l2", -90, 200.0)?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.level = 9;
        p.vitality = 1.0;
        if let Some(tp) = p.thien_phu.as_mut() {
            tp.than_hon = 40.0;
        }
    }
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid.to_string(),
            b: enemy.to_string(),
            feud: Some(
                json!({"p3": {"inherited": false, "generation": 0, "cause": "slain", "set": 0}}),
            ),
            ..TieRecord::default()
        },
    );
    assert!(
        trigger_undetected_ambush(&mut host, pid, 24)?,
        "undetected vendetta ambush must trigger"
    );
    // Synchronized in WorldDb & CharacterInteractDto.pending_event_blocks.
    assert!(
        sim_story::events::pulse::has_pending_event_in_world(host.db()),
        "ambush must be stored in WorldDb via store_pending_event"
    );
    let interact_v = query_char(&mut host, Some("p3"))?;
    assert!(
        interact_v
            .interact
            .as_deref()
            .expect("interact")
            .pending_event_blocks,
        "pending_event_blocks must be true while ambush modal is active"
    );
    let modal = query_pending_modal(&mut host)?;
    match modal.payload {
        PendingModalPayload::Event {
            event_id,
            choices,
            speaker_id,
            ..
        } => {
            assert_eq!(event_id, "feud_vendetta_ambush");
            assert_eq!(choices.len(), 2);
            assert_eq!(choices[0].choice_id, "choice_0");
            assert_eq!(choices[1].choice_id, "choice_1");
            assert_eq!(speaker_id.as_deref(), Some("p3"));
        }
        other => panic!("expected PendingModalPayload::Event, got {other:?}"),
    }
    let rep_win = send_cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "feud_vendetta_ambush".to_owned(),
            choice_id: "choice_0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    )?;
    assert!(
        matches!(rep_win, Reply::ActionAck { .. }),
        "choice_0 must resolve cleanly (not unknown_event_template): {rep_win:?}"
    );
    assert!(host.session().pending_event.is_null());
    assert!(!sim_story::events::pulse::has_pending_event_in_world(
        host.db()
    ));
    if !host.session().pending_mercy.is_null() {
        let rep_mercy = send_cmd(
            &mut host,
            Command::ChooseMercy {
                fight_id: String::new(),
                action: "spare".to_owned(),
            },
        )?;
        assert!(
            matches!(rep_mercy, Reply::ActionAck { .. }),
            "{rep_mercy:?}"
        );
    }
    let rep_pass = send_cmd(
        &mut host,
        Command::PassSeason {
            observer_only: false,
        },
    )?;
    assert!(
        matches!(rep_pass, Reply::SeasonReport { .. }),
        "playthrough must NOT soft-lock after resolving choice_0: {rep_pass:?}"
    );

    // --- 1b. choice_0 (Stand & Fight — loss branch applies khi_huyet_loss_pct: 15.0) ---
    let (mut host_loss, pid_loss) = mk_host(5102, Arc::clone(&gd))?;
    detach_test_sect(&mut host_loss, pid_loss);
    let boss = add_npc(&mut host_loss, 3, "Hóa Thần Sát Thần", 4, "l2", -90, 5000.0)?;
    if let Some(p) = host_loss.db_mut().people.get_mut(pid_loss) {
        p.realm_index = 0;
        p.level = 1;
        p.vitality = 1.0;
        if let Some(tp) = p.thien_phu.as_mut() {
            tp.than_hon = 40.0;
        }
    }
    host_loss.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid_loss.to_string(),
            b: boss.to_string(),
            feud: Some(
                json!({"p3": {"inherited": false, "generation": 0, "cause": "slain", "set": 0}}),
            ),
            ..TieRecord::default()
        },
    );
    assert!(trigger_undetected_ambush(&mut host_loss, pid_loss, 24)?);
    if let Some(p) = host_loss.db_mut().people.get_mut(pid_loss) {
        p.vitality = 1.0;
    }
    let rep_l = send_cmd(
        &mut host_loss,
        Command::ResolveEventChoice {
            event_id: "feud_vendetta_ambush".to_owned(),
            choice_id: "choice_0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    )?;
    assert!(matches!(rep_l, Reply::ActionAck { .. }), "{rep_l:?}");
    let vit_after_loss = host_loss
        .db()
        .people
        .get(pid_loss)
        .map_or(1.0, |p| p.vitality);
    assert!(
        vit_after_loss <= 0.85 + 1e-6,
        "choice_0 defeat must apply khi_huyet_loss_pct 15.0 (vitality <= 0.85), got {vit_after_loss}"
    );
    assert_ne!(
        host_loss
            .session()
            .pending_event
            .get("template_id")
            .and_then(Value::as_str),
        Some("feud_vendetta_ambush"),
        "ambush pending_event must be cleared on session after choice_0 loss"
    );
    assert_ne!(
        sim_story::events::pulse::deliver_pending_event(host_loss.db()).and_then(|v| v
            .get("template_id")
            .and_then(Value::as_str)
            .map(str::to_owned)),
        Some("feud_vendetta_ambush".to_owned()),
        "ambush pending_event must be cleared in WorldDb after choice_0 loss"
    );

    // --- 1c. choice_1 (Slip Away — failure applies khi_huyet_loss_pct: 12.0 & never soft-locks) ---
    let mut saw_slip_damage = false;
    for seed in 5110..5118_u64 {
        let (mut host_s, pid_s) = mk_host(seed, Arc::clone(&gd))?;
        detach_test_sect(&mut host_s, pid_s);
        let foe = add_npc(&mut host_s, 3, "Thần Thức Quỷ", 3, "l2", -90, 500.0)?;
        if let Some(e) = host_s.db_mut().people.get_mut(foe)
            && let Some(tp) = e.thien_phu.as_mut()
        {
            tp.than_hon = 120.0;
        }
        if let Some(p) = host_s.db_mut().people.get_mut(pid_s) {
            p.vitality = 1.0;
            if let Some(tp) = p.thien_phu.as_mut() {
                tp.than_hon = 0.0;
                tp.khi_van = 0.0;
            }
        }
        host_s.db_mut().upsert_tie(
            TieId::new(NonZeroU32::new(1).expect("1")),
            TieRecord {
                id: "t1".to_owned(),
                a: pid_s.to_string(),
                b: foe.to_string(),
                feud: Some(json!({"p3": {"inherited": false, "generation": 0, "cause": "slain", "set": 0}})),
                ..TieRecord::default()
            },
        );
        if !trigger_undetected_ambush(&mut host_s, pid_s, 24)? {
            continue;
        }
        if let Some(p) = host_s.db_mut().people.get_mut(pid_s) {
            p.vitality = 1.0;
        }
        let rep_c1 = send_cmd(
            &mut host_s,
            Command::ResolveEventChoice {
                event_id: "feud_vendetta_ambush".to_owned(),
                choice_id: "choice_1".to_owned(),
                use_check_talisman: None,
                prep_preset: None,
            },
        )?;
        assert!(matches!(rep_c1, Reply::ActionAck { .. }), "{rep_c1:?}");
        assert!(host_s.session().pending_event.is_null());
        assert!(!sim_story::events::pulse::has_pending_event_in_world(
            host_s.db()
        ));
        let vit = host_s.db().people.get(pid_s).map_or(1.0, |p| p.vitality);
        if vit <= 0.88 + 1e-6 {
            saw_slip_damage = true;
            let rep_next = send_cmd(
                &mut host_s,
                Command::PassSeason {
                    observer_only: false,
                },
            )?;
            assert!(
                matches!(rep_next, Reply::SeasonReport { .. }),
                "PassSeason after choice_1 must succeed: {rep_next:?}"
            );
            break;
        }
    }
    assert!(
        saw_slip_damage,
        "choice_1 failed evasion must apply khi_huyet_loss_pct 12.0 (vitality <= 0.88)"
    );
    Ok(())
}

/// Spec 2 (`RC-W5AR2-02` / `P1-1`): Directed feud schema (`{"p1": {...}}` and `{"p4": false}`
/// never ambush player; ascended feud holder skipped; `active_companions` unified feud check).
#[test]
fn t065_vendetta_ambush_enforces_directed_feud_and_lifecycle_guards() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(5102, Arc::clone(&gd))?;
    detach_test_sect(&mut host, pid);
    if let Some(p) = host.db_mut().people.get_mut(pid)
        && let Some(tp) = p.thien_phu.as_mut()
    {
        tp.than_hon = 40.0;
    }
    let p3 = add_npc(&mut host, 3, "Outbound Only", 1, "l2", -40, 200.0)?;
    let p4 = add_npc(&mut host, 4, "Cleared Feud", 1, "l1", -40, 200.0)?;
    let p5 = add_npc(&mut host, 5, "Ascended Foe", 4, "l2", -90, 200.0)?;
    if let Some(n) = host.db_mut().people.get_mut(p5) {
        n.extras.insert("ascended".to_owned(), Value::Bool(true));
    }

    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid.to_string(),
            b: p3.to_string(),
            feud: Some(
                json!({"p1": {"inherited": false, "generation": 0, "cause": "grudge", "set": 0}}),
            ),
            ..TieRecord::default()
        },
    );
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(2).expect("2")),
        TieRecord {
            id: "t2".to_owned(),
            a: pid.to_string(),
            b: p4.to_string(),
            feud: Some(json!({"p4": false})),
            ..TieRecord::default()
        },
    );
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(3).expect("3")),
        TieRecord {
            id: "t3".to_owned(),
            a: pid.to_string(),
            b: p5.to_string(),
            feud: Some(json!({"p5": {"set": 0}})),
            ..TieRecord::default()
        },
    );

    // 1. Zero ambushes over 32 attempts (no inbound non-ascended feud).
    assert!(
        !trigger_undetected_ambush(&mut host, pid, 32)?,
        "player-only outbound feud, cleared feud, and ascended enemy must never ambush player"
    );
    assert!(
        host.db().people.get(p3).is_some_and(|p| p.alive)
            && host.db().people.get(p5).is_some_and(|p| p.alive),
        "p3 and p5 must remain alive so the negative ambush check is non-vacuous"
    );
    assert!(
        !host
            .db()
            .events
            .iter()
            .any(|(_, e)| e.event_type.as_deref() == Some("vendetta_ambush_foiled")),
        "no foiled ambush should fire without a valid inbound feud holder"
    );

    // 2. active_companions accepts cleared feud (`{"p1": false}`) and rejects `feud: true`.
    let p6 = add_npc(&mut host, 6, "Cleared Comp", 1, "l1", 60, 200.0)?;
    let p7 = add_npc(&mut host, 7, "Bool Feud Comp", 1, "l1", 60, 200.0)?;
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(4).expect("4")),
        TieRecord {
            id: "t4".to_owned(),
            a: pid.to_string(),
            b: p6.to_string(),
            pin: Some(json!({"companion": true})),
            feud: Some(json!({"p1": false})),
            ..TieRecord::default()
        },
    );
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(5).expect("5")),
        TieRecord {
            id: "t5".to_owned(),
            a: pid.to_string(),
            b: p7.to_string(),
            pin: Some(json!({"companion": true})),
            feud: Some(Value::Bool(true)),
            ..TieRecord::default()
        },
    );
    let _ = host
        .db_mut()
        .set_person_location(pid, Some(PlaceId::new(NonZeroU32::new(1).expect("1"))));
    host.session_mut().pending_event = Value::Null;
    sim_story::events::pulse::clear_pending_event(host.db_mut());
    let _ = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some("l2".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    assert_eq!(
        host.db()
            .people
            .get(p6)
            .and_then(|p| p.location_id.as_deref()),
        Some("l2"),
        "companion with cleared feud (`false`) must still escort and relocate"
    );
    assert_eq!(
        host.db()
            .people
            .get(p7)
            .and_then(|p| p.location_id.as_deref()),
        Some("l1"),
        "companion with active boolean `feud: true` must NOT escort"
    );

    // 3. Genuine inbound feud on a living enemy triggers ambush with `npc_id == "p8"`.
    let (mut host_pos, pid_pos) = mk_host(5102, Arc::clone(&gd))?;
    detach_test_sect(&mut host_pos, pid_pos);
    if let Some(p) = host_pos.db_mut().people.get_mut(pid_pos)
        && let Some(tp) = p.thien_phu.as_mut()
    {
        tp.than_hon = 40.0;
    }
    let p8 = add_npc(&mut host_pos, 8, "Genuine Avenger", 1, "l2", -90, 200.0)?;
    host_pos.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid_pos.to_string(),
            b: p8.to_string(),
            feud: Some(json!({"p8": {"set": 0}})),
            ..TieRecord::default()
        },
    );
    assert!(trigger_undetected_ambush(&mut host_pos, pid_pos, 24)?);
    assert_eq!(
        host_pos
            .session()
            .pending_event
            .get("npc_id")
            .and_then(Value::as_str),
        Some("p8")
    );
    Ok(())
}

/// Spec 3 (`RC-W5AR2-03` / `P1-2`): Mortal FoW redacts hidden secret realms, fogged places,
/// `data["hidden"]`/`extras["hidden"]` chronicles, `life_ledger` secrets, and unknown killers
/// from both `entity_ids`/`entity_labels` AND `text_markup` (plus Ambition `travel_dest_*`).
#[test]
fn t081_mortal_fow_redacts_hidden_places_chronicles_ledger_and_unknown_killers() -> Res {
    let gd = load_gd()?;
    let (mut host, _pid) = mk_host(5103, gd)?;

    let r2: RegionRecord =
        serde_json::from_str(r#"{"id":"r2","name":"U Minh Châu","continent_id":1}"#)?;
    host.db_mut()
        .regions
        .insert_with_id(RegionId::new(NonZeroU32::new(2).expect("2")), r2);
    let l99: PlaceRecord = serde_json::from_str(
        r#"{"id":"l99","name":"Huyền U Bí Cảnh","region_id":"r1","kind":"secret_realm","type":"bi_canh","hidden":true,"tile":[30,30]}"#,
    )?;
    let l98: PlaceRecord = serde_json::from_str(
        r#"{"id":"l98","name":"Hắc Phong Khê","region_id":"r2","kind":"ruin","type":"co_tich","hidden":false,"famous":false,"tile":[40,40]}"#,
    )?;
    host.db_mut()
        .places
        .insert_with_id(PlaceId::new(NonZeroU32::new(99).expect("99")), l99);
    host.db_mut()
        .places
        .insert_with_id(PlaceId::new(NonZeroU32::new(98).expect("98")), l98);

    let p2 = add_npc(&mut host, 2, "Tô Thanh Tuyết", 2, "l1", 50, 500.0)?;
    let _p3 = add_npc(&mut host, 3, "Ám Ảnh Sát Thủ", 2, "l1", -20, 500.0)?;

    if let Some(n) = host.db_mut().people.get_mut(p2) {
        n.agent = Some(json!({
            "goal": "seek_secret_realm",
            "travel": { "dest_id": "l99", "eta_seasons": 3 }
        }));
        n.life_ledger = vec![
            json!({"y": 10, "s": 0, "kind": "secret_pact", "secret": true, "text": "Secret pact"}),
            json!({"y": 11, "s": 0, "kind": "delve", "place_id": "l99", "text": "Entered Huyền U Bí Cảnh"}),
        ];
    }

    host.db_mut().upsert_event(
        EventId::new(NonZeroU32::new(101).expect("101")),
        EventRecord {
            id: "e101".to_owned(),
            year: 12,
            season: 0,
            event_type: Some("exploration".to_owned()),
            text: "Tô Thanh Tuyết entered Huyền U Bí Cảnh.".to_owned(),
            people: vec![json!("p2")],
            places: vec![json!("l99")],
            ..EventRecord::default()
        },
    );
    host.db_mut().upsert_event(
        EventId::new(NonZeroU32::new(102).expect("102")),
        EventRecord {
            id: "e102".to_owned(),
            year: 13,
            season: 0,
            event_type: Some("chronicle".to_owned()),
            text: "Hidden data event".to_owned(),
            people: vec![json!("p2")],
            data: Some(json!({"hidden": true})),
            ..EventRecord::default()
        },
    );
    let mut e103 = EventRecord {
        id: "e103".to_owned(),
        year: 14,
        season: 0,
        event_type: Some("chronicle".to_owned()),
        text: "Hidden extras event".to_owned(),
        people: vec![json!("p2")],
        ..EventRecord::default()
    };
    e103.extras.insert("hidden".to_owned(), Value::Bool(true));
    host.db_mut()
        .upsert_event(EventId::new(NonZeroU32::new(103).expect("103")), e103);
    host.db_mut().upsert_event(
        EventId::new(NonZeroU32::new(104).expect("104")),
        EventRecord {
            id: "e104".to_owned(),
            year: 15,
            season: 0,
            event_type: Some("tick_duel_kill".to_owned()),
            text: "Tô Thanh Tuyết was struck down by Ám Ảnh Sát Thủ.".to_owned(),
            people: vec![json!("p2"), json!("p3")],
            data: Some(json!({"killer_id": "p3", "known": false})),
            ..EventRecord::default()
        },
    );
    host.db_mut().upsert_event(
        EventId::new(NonZeroU32::new(105).expect("105")),
        EventRecord {
            id: "e105".to_owned(),
            year: 16,
            season: 0,
            event_type: Some("exploration".to_owned()),
            text: "Tô Thanh Tuyết explored Hắc Phong Khê.".to_owned(),
            people: vec![json!("p2")],
            places: vec![json!("l98")],
            ..EventRecord::default()
        },
    );

    // 1. Mortal FoW assertions on p2.
    let view_p2 = query_char(&mut host, Some("p2"))?;
    let amb = view_p2.ambition.as_deref().expect("ambition");
    assert!(amb.visible);
    assert_eq!(amb.traveling, Some(true));
    assert_eq!(
        amb.travel_dest_id, None,
        "hidden l99 must not leak on travel_dest_id"
    );
    assert_eq!(amb.travel_dest_name, None, "hidden l99 name must not leak");

    let bio_p2 = view_p2.biography_events.as_ref().expect("bio p2");
    assert!(
        !bio_p2
            .iter()
            .any(|e| e.id == "e102" || e.id == "e103" || e.id == "ledger:p2:0")
    );
    for row in bio_p2 {
        assert!(!row.entity_ids.iter().any(|id| id == "l99" || id == "l98"));
        assert!(!row.entity_labels.contains_key("l99") && !row.entity_labels.contains_key("l98"));
        assert!(
            !row.text_markup.contains("Huyền U Bí Cảnh")
                && !row.text_markup.contains("Hắc Phong Khê"),
            "hidden/fogged place leaked in row {}: {}",
            row.id,
            row.text_markup
        );
    }
    let e104 = bio_p2
        .iter()
        .find(|e| e.id == "e104")
        .expect("e104 on victim bio");
    assert!(!e104.entity_ids.iter().any(|id| id == "p3"));
    assert!(!e104.entity_labels.contains_key("p3"));
    assert!(
        !e104.text_markup.contains("Ám Ảnh Sát Thủ"),
        "unknown killer name must be redacted from text_markup: {}",
        e104.text_markup
    );

    // 2. Unknown killer's own biography must NOT expose e104 in Mortal mode.
    let view_p3 = query_char(&mut host, Some("p3"))?;
    let bio_p3 = view_p3.biography_events.as_ref().expect("bio p3");
    assert!(
        !bio_p3.iter().any(|e| e.id == "e104"),
        "unwitnessed kill must not appear on killer's own bio in Mortal mode"
    );

    // 3. Observer mode reveals e104 on p3 and fogged non-hidden l98 on p2, while l99 stays hidden.
    let _ = send_cmd(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: false,
        },
    )?;
    let obs_p3 = query_char(&mut host, Some("p3"))?;
    assert!(
        obs_p3
            .biography_events
            .as_ref()
            .expect("obs bio p3")
            .iter()
            .any(|e| e.id == "e104")
    );
    let obs_p2 = query_char(&mut host, Some("p2"))?;
    let obs_e105 = obs_p2
        .biography_events
        .as_ref()
        .expect("obs bio p2")
        .iter()
        .find(|e| e.id == "e105")
        .expect("e105");
    assert!(obs_e105.entity_ids.iter().any(|id| id == "l98"));
    let obs_e101 = obs_p2
        .biography_events
        .as_ref()
        .expect("obs bio p2")
        .iter()
        .find(|e| e.id == "e101")
        .expect("e101");
    assert!(!obs_e101.entity_ids.iter().any(|id| id == "l99"));
    Ok(())
}

/// Spec 4 (`RC-W5AR2-04` / `P1-3`): Preview vs Execution SSOT parity across `wager`, `gift`,
/// `repay`, `help`/`call_favour` sub-options (fallen sect & `< 4 LT` stone floor), custom
/// `interactions_per_person_per_season` knob cap, and `session.season_time_used` fallback.
#[test]
fn t065_interact_preview_matches_execution_ssot_prevalidate_and_knobs() -> Res {
    let mut custom_gd = (*load_gd()?).clone();
    custom_gd.npc_interactions.knobs.insert(
        "interactions_per_person_per_season".to_owned(),
        DataVal::Int(1),
    );
    let (mut host, pid) = mk_host(5104, Arc::new(custom_gd))?;

    let s2: SectRecord = serde_json::from_str(
        r#"{"id":"s2","key":"huyet_sat","name":"Fallen Sect","status":"fallen","alignment":"ta","hq_place_id":"l2","members":["p2"]}"#,
    )?;
    host.db_mut()
        .sects
        .insert_with_id(SectId::new(NonZeroU32::new(2).expect("2")), s2);

    let p2 = add_npc(&mut host, 2, "Cố Trưởng Lão", 2, "l1", 60, 0.0)?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.traits = vec![json!("gambler")];
    }
    if let Some(n) = host.db_mut().people.get_mut(p2) {
        n.sect_id = Some("s2".to_owned());
    }
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid.to_string(),
            b: p2.to_string(),
            pin: Some(json!({"friend": true, "favour": "p2"})),
            ..TieRecord::default()
        },
    );

    // 1. wager zero-stone SSOT (p2 has 0 LT).
    let v1 = query_char(&mut host, Some("p2"))?;
    let wager_v = v1
        .interact
        .as_deref()
        .expect("interact")
        .verbs
        .iter()
        .find(|v| v.id == "wager")
        .expect("wager");
    assert!(!wager_v.enabled);
    assert_eq!(wager_v.disabled_reason.as_deref(), Some("nothing_to_wager"));
    let exec_wager = send_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "wager".to_owned(),
            note: None,
        },
    )?;
    assert!(
        matches!(exec_wager, Reply::Error { ref error } if error.code == "nothing_to_wager"),
        "{exec_wager:?}"
    );

    // 2. gift zero-asset SSOT & non-overblocking 5 LT probe.
    host.db_mut().ledger.seed_balance(&Holder::Player, 0.0);
    let v2 = query_char(&mut host, Some("p2"))?;
    let gift_zero = v2
        .interact
        .as_deref()
        .expect("interact")
        .verbs
        .iter()
        .find(|v| v.id == "gift")
        .expect("gift");
    assert!(!gift_zero.enabled);
    assert_eq!(
        gift_zero.disabled_reason.as_deref(),
        Some("insufficient_stones")
    );
    host.db_mut().ledger.seed_balance(&Holder::Player, 5.0);
    let v2b = query_char(&mut host, Some("p2"))?;
    let gift_five = v2b
        .interact
        .as_deref()
        .expect("interact")
        .verbs
        .iter()
        .find(|v| v.id == "gift")
        .expect("gift");
    assert!(
        gift_five.enabled,
        "5 LT must not be overblocked by default 10 LT probe"
    );

    // 3. repay insufficient-stones SSOT (open 100 LT loan vs 5 LT balance).
    let mut loans_map = sim_core::OrdMap::new();
    loans_map.insert(
        "items".to_owned(),
        json!([{
            "id": "loan_1",
            "debtor_id": "p1",
            "lender_id": "p2",
            "amount": 100.0,
            "status": "open",
            "taken_season": 0,
            "due_season": 8,
        }]),
    );
    host.db_mut()
        .world
        .extras
        .insert("w_loans".to_owned(), loans_map);
    let v3 = query_char(&mut host, Some("p2"))?;
    let repay_v = v3
        .interact
        .as_deref()
        .expect("interact")
        .verbs
        .iter()
        .find(|v| v.id == "repay")
        .expect("repay");
    assert!(!repay_v.enabled);
    assert_eq!(
        repay_v.disabled_reason.as_deref(),
        Some("insufficient_stones")
    );
    let exec_repay = send_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "repay".to_owned(),
            note: None,
        },
    )?;
    assert!(
        matches!(exec_repay, Reply::Error { ref error } if error.code == "insufficient_stones"),
        "{exec_repay:?}"
    );

    // 4. help & call_favour sub-options omit fallen sect & `< 4 LT` stones; execution rejects fallen intro.
    host.db_mut().ledger.seed_balance(&Holder::Npc(p2), 2.0);
    let v4 = query_char(&mut host, Some("p2"))?;
    let int4 = v4.interact.as_deref().expect("interact");
    let help_v = int4.verbs.iter().find(|v| v.id == "help").expect("help");
    let help_opts = help_v.options.as_deref().unwrap_or(&[]);
    assert!(
        !help_opts.iter().any(|o| o == "loan"),
        "active loan must exclude 'loan'"
    );
    assert!(
        !help_opts.iter().any(|o| o == "introduction"),
        "fallen sect must exclude 'introduction'"
    );
    assert_eq!(help_v.loan_max_lt, Some(0.0));
    let cf_v = int4
        .verbs
        .iter()
        .find(|v| v.id == "call_favour")
        .expect("call_favour");
    let cf_opts = cf_v.options.as_deref().unwrap_or(&[]);
    assert!(!cf_opts.iter().any(|o| o == "sect_intro"));
    assert!(!cf_opts.iter().any(|o| o == "stones"));
    // Raise attitude & clear open loan so `help("introduction")` passes acceptance and hits `sect_intro` prevalidation.
    if let Some(n) = host.db_mut().people.get_mut(p2) {
        n.attitude = Some(json!(95));
    }
    host.db_mut().world.extras.shift_remove("w_loans");
    let exec_intro = send_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "help".to_owned(),
            note: Some("introduction".to_owned()),
        },
    )?;
    assert!(
        matches!(exec_intro, Reply::Error { ref error } if error.code == "invalid_introduction"),
        "help introduction for fallen sect must fail with invalid_introduction: {exec_intro:?}"
    );

    // 5. Custom knob cap = 1 enforced identically in preview & execution.
    let g1 = send_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "greet".to_owned(),
            note: None,
        },
    )?;
    assert!(matches!(g1, Reply::ActionAck { .. }), "{g1:?}");
    let v5 = query_char(&mut host, Some("p2"))?;
    let int5 = v5.interact.as_deref().expect("interact");
    assert_eq!(int5.interactions_max, 1);
    let greet_cap = int5.verbs.iter().find(|v| v.id == "greet").expect("greet");
    assert_eq!(
        greet_cap.disabled_reason.as_deref(),
        Some("season_interaction_limit")
    );
    let g2 = send_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "greet".to_owned(),
            note: None,
        },
    )?;
    assert!(
        matches!(g2, Reply::Error { ref error } if error.code == "season_interaction_limit"),
        "2nd greet must hit custom cap=1: {g2:?}"
    );

    // 6. Session `season_time_used` fallback parity when `person.season_time_used == None`.
    host.db_mut().event_store.flags.clear();
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = None;
    }
    host.session_mut().season_time_used = 0.95;
    let v6 = query_char(&mut host, Some("p2"))?;
    let spar_v = v6
        .interact
        .as_deref()
        .expect("interact")
        .verbs
        .iter()
        .find(|v| v.id == "spar")
        .expect("spar");
    assert_eq!(
        spar_v.disabled_reason.as_deref(),
        Some("insufficient_focus_time")
    );
    let exec_spar = send_cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "spar".to_owned(),
            note: None,
        },
    )?;
    assert!(
        matches!(exec_spar, Reply::Error { ref error } if error.code == "insufficient_focus_time"),
        "spar must enforce session.season_time_used fallback: {exec_spar:?}"
    );
    Ok(())
}

/// Spec 5 (`RC-W5AR2-05` / `P1-4`): Companion relocation clears `agent["travel"]`, skips
/// ascended/hidden targets, and `scout_rumor_bonus` (`+15%`) monotonically boosts search discovery.
#[test]
fn t065_companion_relocation_clears_travel_and_boosts_scout_rumors() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(5105, Arc::clone(&gd))?;
    let p2 = add_npc(&mut host, 2, "Hộ Đạo Sư Tỷ", 1, "l1", 70, 200.0)?;
    let p3 = add_npc(&mut host, 3, "Phi Thăng Cố Nhân", 4, "l1", 70, 200.0)?;
    if let Some(n) = host.db_mut().people.get_mut(p2) {
        n.agent = Some(json!({
            "goal": "wander",
            "travel": {"dest_id": "l3", "eta_seasons": 2}
        }));
    }
    if let Some(n) = host.db_mut().people.get_mut(p3) {
        n.extras.insert("ascended".to_owned(), Value::Bool(true));
    }
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid.to_string(),
            b: p2.to_string(),
            pin: Some(json!({"companion": true})),
            ..TieRecord::default()
        },
    );
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(2).expect("2")),
        TieRecord {
            id: "t2".to_owned(),
            a: pid.to_string(),
            b: p3.to_string(),
            pin: Some(json!({"companion": true})),
            ..TieRecord::default()
        },
    );
    let _ = send_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some("l2".to_owned()),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
    )?;
    let p2_after = host.db().people.get(p2).expect("p2");
    assert_eq!(p2_after.location_id.as_deref(), Some("l2"));
    assert!(
        p2_after
            .agent
            .as_ref()
            .and_then(|a| a.get("travel"))
            .is_none(),
        "relocation must clear companion's in-flight agent['travel']"
    );
    assert_eq!(
        host.db()
            .people
            .get(p3)
            .and_then(|p| p.location_id.as_deref()),
        Some("l1"),
        "ascended companion must not relocate"
    );

    // Paired deterministic sweep verifying `+15%` scout_rumor_bonus increases search hits monotonically.
    let mut hits_no_escort = 0_u32;
    let mut hits_with_escort = 0_u32;
    for seed in 5200..5320_u64 {
        let run_one = |with_escort: bool| -> Result<bool, Box<dyn Error>> {
            let (mut h, hpid) = mk_host(seed, Arc::clone(&gd))?;
            if with_escort {
                let comp = add_npc(&mut h, 2, "Trinh Sát", 1, "l1", 70, 200.0)?;
                h.db_mut().upsert_tie(
                    TieId::new(NonZeroU32::new(1).expect("1")),
                    TieRecord {
                        id: "t1".to_owned(),
                        a: hpid.to_string(),
                        b: comp.to_string(),
                        pin: Some(json!({"companion": true})),
                        ..TieRecord::default()
                    },
                );
            }
            h.session_mut().knowledge.insert(
                "clues".to_owned(),
                json!([{
                    "id": "clue_r1_secret",
                    "slot": "slot_r1_secret",
                    "kind": "rumour",
                    "region": "r1",
                    "hidden_h": 400.0,
                    "quality": 0.25,
                    "false": false,
                }]),
            );
            let _ = send_cmd(
                &mut h,
                Command::WorldMiscOp {
                    op: "search".to_owned(),
                    target_id: None,
                    aux_id: None,
                    flag: None,
                    use_treasury_copay: false,
                },
            )?;
            let found = h
                .session()
                .knowledge
                .get("found")
                .and_then(|f| f.get("slot_r1_secret"))
                .is_some();
            Ok(found)
        };
        let a = run_one(false)?;
        let b = run_one(true)?;
        assert!(
            !(a && !b),
            "scout_rumor_bonus must be monotonic on seed {seed}: no_escort={a}, with_escort={b}"
        );
        if a {
            hits_no_escort += 1;
        }
        if b {
            hits_with_escort += 1;
        }
    }
    assert!(
        hits_with_escort > hits_no_escort,
        "companion +15% scout_rumor_bonus must materially improve clue discovery: with={hits_with_escort} vs without={hits_no_escort}"
    );
    Ok(())
}

/// P2 & NIT verification (`RC-W5AR2-06..12`): browse-only `trade` memory/tam_ma/cold-gate,
/// alias-keyed Cong Phap + RC16-5C-16 escape-art guard, RelationshipsView alarm/cooldown,
/// numeric event-ID sort (`e10` before `e9`), and `w_loans` SSOT flags.
#[test]
fn t031_t065_t081_r2_p2_and_nit_regressions() -> Res {
    let gd = load_gd()?;
    let (mut host, pid) = mk_host(5106, Arc::clone(&gd))?;
    let p2 = add_npc(&mut host, 2, "Thương Nhân Lý", 1, "l1", 25, 500.0)?;

    // 1. RC-W5AR2-06: 18x trade leaves NPC memory un-evicted & player.tam_ma unchanged, and refuses at -10 (cold).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.traits = vec![json!("generous")];
        p.tam_ma = 2.0;
    }
    if let Some(n) = host.db_mut().people.get_mut(p2) {
        n.memories = vec![json!({"yr": 1, "s": 0, "kind": "seed_mem"})];
    }
    for _ in 0..18 {
        let rep = send_cmd(
            &mut host,
            Command::InteractNpc {
                target_id: "p2".to_owned(),
                verb: "trade".to_owned(),
                note: None,
            },
        )?;
        assert!(matches!(rep, Reply::ActionAck { .. }), "{rep:?}");
    }
    assert!(
        (host.db().people.get(pid).map_or(0.0, |p| p.tam_ma) - 2.0).abs() < 1e-6,
        "browse-only trade must not accrue F7 tam_ma"
    );
    assert_eq!(
        host.db().people.get(p2).map_or(0, |n| n.memories.len()),
        1,
        "browse-only trade must not spam or evict NPC memories"
    );
    if let Some(n) = host.db_mut().people.get_mut(p2) {
        n.attitude = Some(json!(-10));
    }
    let cold_preview = query_char(&mut host, Some("p2"))?;
    let cold_trade = cold_preview
        .interact
        .as_deref()
        .expect("interact")
        .verbs
        .iter()
        .find(|v| v.id == "trade")
        .expect("trade");
    assert!(
        !cold_trade.likely_accept,
        "cold (-10) NPC must refuse trade"
    );

    // 2. RC-W5AR2-10: w_loans SSOT emits owes_loan/owes_loan_overdue even when interaction_flags == None.
    if let Some(n) = host.db_mut().people.get_mut(p2) {
        n.interaction_flags = None;
    }
    let mut loans_od = sim_core::OrdMap::new();
    loans_od.insert(
        "items".to_owned(),
        json!([{
            "id": "loan_od",
            "debtor_id": "p1",
            "lender_id": "p2",
            "amount": 50.0,
            "status": "overdue",
            "taken_season": 0,
            "due_season": 1,
        }]),
    );
    host.db_mut()
        .world
        .extras
        .insert("w_loans".to_owned(), loans_od);
    let loan_view = query_char(&mut host, Some("p2"))?;
    let flags = &loan_view.interact.as_deref().expect("interact").flags;
    assert!(flags.iter().any(|f| f.key == "owes_loan"));
    assert!(flags.iter().any(|f| f.key == "owes_loan_overdue"));

    // 3. RC-W5AR2-08: RelationshipsView reflects feud_ambush_cooldown_until and nested co-resident alarm array.
    host.db_mut().upsert_tie(
        TieId::new(NonZeroU32::new(1).expect("1")),
        TieRecord {
            id: "t1".to_owned(),
            a: pid.to_string(),
            b: p2.to_string(),
            feud: Some(json!({"p2": {"set": 0}})),
            ..TieRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.interaction_flags = Some(json!({"feud_ambush_cooldown_until": 7}));
    }
    if let Some(pl) = host
        .db_mut()
        .places
        .get_mut(PlaceId::new(NonZeroU32::new(1).expect("1")))
        && let Some(qi) = pl.qi.as_mut().and_then(Value::as_object_mut)
    {
        qi.insert(
            "layer1".to_owned(),
            json!({"p2": {"works": {"canh_gioi_tran": 1}}}),
        );
    }
    let rels = query_relationships(&mut host, None)?;
    let row = rels
        .ties
        .iter()
        .find(|e| e.target_id == "p2")
        .expect("p2 tie row");
    assert_eq!(row.vendetta_cooldown_left, Some(6));
    assert_eq!(row.alarm_protected, Some(true));

    // 4. RC-W5AR2-09: Numeric event-ID sort (`e10` before `e9` in same year/season).
    for (num, txt) in [(9_u32, "Earlier nine"), (10_u32, "Later ten")] {
        host.db_mut().upsert_event(
            EventId::new(NonZeroU32::new(num).expect("nz")),
            EventRecord {
                id: format!("e{num}"),
                year: 50,
                season: 1,
                event_type: Some("breakthrough".to_owned()),
                text: txt.to_owned(),
                people: vec![json!("p2")],
                ..EventRecord::default()
            },
        );
    }
    let bio_v = query_char(&mut host, Some("p2"))?;
    let bio = bio_v.biography_events.as_ref().expect("bio");
    assert_eq!(bio[0].id, "e10");
    assert_eq!(bio[1].id, "e9");

    // 5. RC-W5AR2-07: Alias-keyed unhydrated Cong Phap resolves speed/beyond_realm, and RC16-5C-16
    // cleared diag.slots ignores stale diag.placement escape art.
    let first_main_key = gd
        .items_cong_phap
        .templates
        .iter()
        .find(|(_, _, t)| t.tech_kind == "main" || t.tech_kind.is_empty())
        .map(|(_, k, _)| k.to_owned())
        .expect("main template");
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.techniques.clear();
        p.techniques.insert(
            "alias_copy_1".to_owned(),
            PersonTechRecord {
                id: Some(first_main_key),
                level: Some(3),
                layer: Some(3),
                ..PersonTechRecord::default()
            },
        );
        p.main_tech = Some("alias_copy_1".to_owned());
        p.diagram = Some(sim_data::records_entities::PersonDiagramRecord {
            slots: vec![sim_data::records_entities::DiagramSlotRecord {
                art_id: None,
                ..Default::default()
            }],
            placement: vec!["don_thuat".to_owned()],
            ..Default::default()
        });
    }
    let p1_v = query_char(&mut host, None)?;
    let main_cp = p1_v
        .cong_phap
        .iter()
        .find(|s| s.slot == "main")
        .expect("main slot");
    assert!(
        main_cp.manual_speed_factor.is_some() && main_cp.beyond_realm.is_some(),
        "alias-keyed unhydrated manual must resolve metrics: {main_cp:?}"
    );
    let trib = p1_v
        .fate
        .as_deref()
        .and_then(|f| f.tribulation.as_ref())
        .expect("tribulation");
    assert!(
        !trib.has_escape_art,
        "cleared diag.slots must NOT fall back to stale diag.placement escape art (RC16-5C-16)"
    );
    Ok(())
}
