//! Wave 16 Sub-Lane `5A` regression tests, Part 3: Cave Abode travel/commit/water check,
//! Residence works & v1 `layer1` hydration, Teleport v1 Bool + visibility, Cap #17 radio-bench &
//! heirloom/cross-realm caps, Way glimpse reroll & `dao_focus_category` & live event `dao_glimpse`
//! materialization, `abode_vein_core` density, Residence upgrade delta rent & `leave_abode`,
//! `fund_building` array-safe timed orders & dormant slots, Sovereign Queen & hatch XP,
//! `rename_beast` nickname/authored guard, `release_beast` canonical ID, & `set_si_chosen_tag`
//! (`RC16-5A-06, 07, 09, 10, 11, 17, 18, 19, 20, 23, 27, 28, 29`).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, PendingModalPayload, Reply, ViewReq, WireError, WireRequest};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord,
    SectRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause};
use sim_story::events::{EventChoice, EventEffect, LiveEvent};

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
fn sid(n: u32) -> SectId {
    SectId::from_raw(n).unwrap_or(SectId::new(NonZeroU32::MIN))
}
fn rid(n: u32) -> RegionId {
    RegionId::from_raw(n).unwrap_or(RegionId::new(NonZeroU32::MIN))
}
fn prid(n: u32) -> ProvinceId {
    ProvinceId::from_raw(n).unwrap_or(ProvinceId::new(NonZeroU32::MIN))
}

fn host_with_world(seed: u64, realm: i64) -> Result<(SimHost, Arc<GameData>), String> {
    let g = gd()?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(g.clone());
    let hi = sim_rules::cultivation::ladder::band(&g, realm)[1];
    // Pick a real inland province centre from GameData so wilderness tiles are inside the continent!
    let anchor_xy = g
        .provinces
        .iter()
        .find(|(_, _, pr)| !pr.coast && pr.tiles >= 80)
        .map_or([260, 180], |(_, _, pr)| pr.centre);
    let reg: RegionRecord = serde_json::from_value(json!({
        "id": "r1", "name": "Central Vale", "holder": "s1", "places": ["l1", "l2", "l3"]
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().regions.insert(rid(1), reg);
    let prov: ProvinceRecord = serde_json::from_value(json!({
        "id": "v1", "region_id": "r1", "kind": "settlement", "seat_kind": "city",
        "seat_place": "l2", "population": 20000.0, "places": ["l1", "l2"]
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().provinces.insert(prid(1), prov);
    let pl1: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Old Abode", "kind": "abode", "region_id": "r1", "province_id": "v1",
        "density": 1.6, "tile": [anchor_xy[0], anchor_xy[1]],
        "qi": {"land_density": 1.6, "abode": {"owner": "p1", "grade": 2, "state": "open", "dormant": []}}
    }))
    .map_err(|e| e.to_string())?;
    let pl2: PlaceRecord = serde_json::from_value(json!({
        "id": "l2", "name": "Jade City", "kind": "city", "region_id": "r1", "province_id": "v1",
        "density": 1.8, "tile": [anchor_xy[0] + 4, anchor_xy[1]], "array": true, "holder": "s1",
        "qi": {"land_density": 1.8, "settled": true}
    }))
    .map_err(|e| e.to_string())?;
    let pl3: PlaceRecord = serde_json::from_value(json!({
        "id": "l3", "name": "Secret Array", "kind": "secret_realm", "region_id": "r1",
        "density": 2.2, "tile": [anchor_xy[0] + 8, anchor_xy[1]], "array": true, "hidden": true
    }))
    .map_err(|e| e.to_string())?;
    let pl4: PlaceRecord = serde_json::from_value(json!({
        "id": "l4", "name": "Twin City", "kind": "city", "region_id": "r1",
        "density": 1.5, "tile": [anchor_xy[0] + 10, anchor_xy[1]], "array": true
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), pl1);
    host.db_mut().upsert_place(lid(2), pl2);
    host.db_mut().upsert_place(lid(3), pl3);
    host.db_mut().upsert_place(lid(4), pl4);
    let sect: SectRecord = serde_json::from_value(json!({
        "id": "s1", "name": "Verdant Sect", "status": "active", "kind": "minor",
        "leader_id": "p2", "hq_place_id": "l2"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_sect(sid(1), sect);
    for (n, name) in [(1, "Test Cultivator"), (2, "Sect Elder")] {
        let rec: PersonRecord = serde_json::from_value(json!({
            "id": format!("p{n}"), "name": name, "alive": true, "is_player": n == 1,
            "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 1,
            "tu_vi": 10.0, "vitality": 1.0, "birth_mode": "thien_dinh",
            "location_id": "l1", "home_id": "l1", "abode_grade": 2, "tree_points": 5,
            "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0, "kim": 50.0}},
            "thien_phu": {"ngo_tinh": 60.0, "can_cot": 60.0, "than_hon": 85.0, "khi_van": 60.0,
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
        .mint(&Holder::Player, 100_000.0, &MoneyCause::Custom("t".into()));
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    Ok((host, g))
}

#[test]
fn rc16_5a_06_open_abode_1tile_walk_takes_1_season_and_water_rejected() -> Res {
    let (mut host, _) = host_with_world(306, 0)?;
    let (cx, cy) = host
        .db()
        .places
        .get(lid(1))
        .and_then(|pl| pl.tile.as_ref()?.as_array())
        .map(|a| (a[0].as_i64().unwrap_or(260), a[1].as_i64().unwrap_or(180)))
        .unwrap_or((260, 180));
    let before_abs = i64::from(host.year()) * 4 + i64::from(host.season());
    // 1-tile walk -> 0 travel seasons + 1 dig season = 1 season total, season_time_used == 0.0!
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "open_abode".to_owned(),
            place_id: Some(format!("{},{}", cx + 1, cy)),
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    let after_abs = i64::from(host.year()) * 4 + i64::from(host.season());
    assert_eq!(
        after_abs - before_abs,
        1,
        "1-tile open_abode must advance exactly 1 season, not 2"
    );
    assert!(
        host.session().season_time_used.abs() < 1e-6,
        "arrival season_time_used must be 0.0 (got {})",
        host.session().season_time_used
    );

    // Open water tile (explicit ocean neighbour) rejected with `invalid_terrain` and 0 LT spent.
    let water_pl: PlaceRecord = serde_json::from_value(json!({
        "id": "l90", "name": "Open Sea", "kind": "ocean", "tile": [10, 10],
        "extras": {"terrain": "ocean"}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(90), water_pl);
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(90)));
    let lt_before = host.db().ledger.balance(&Holder::Player);
    assert_err(
        &cmd(
            &mut host,
            Command::AbodeOp {
                op: "open_abode".to_owned(),
                place_id: Some("11,10".to_owned()),
                work_id: None,
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        ),
        "invalid_terrain",
    );
    assert!((host.db().ledger.balance(&Holder::Player) - lt_before).abs() < 1e-6);

    // Interrupted multi-season open_abode trip (travel_seasons == 1, blocker fires on step 0)
    // leaves 0 LT burned, old home intact, and creates no new abode place!
    let (mut host_int, _) = host_with_world(307, 0)?;
    // Mark current cave abode `claim_season: true` (grace turn) so seasonal upkeep is 0 LT during
    // travel step 0, isolating open_abode's own LT cost strictly.
    if let Some(pl) = host_int.db_mut().places.get_mut(lid(1))
        && let Some(ab) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("abode")?.as_object_mut())
    {
        ab.insert("claim_season".to_owned(), json!(true));
    }
    let (ix, iy) = host_int
        .db()
        .places
        .get(lid(1))
        .and_then(|pl| pl.tile.as_ref()?.as_array())
        .map(|a| (a[0].as_i64().unwrap_or(260), a[1].as_i64().unwrap_or(180)))
        .unwrap_or((260, 180));
    let lt_int_before = host_int.db().ledger.balance(&Holder::Player);
    let places_before = host_int.db().places.len();
    let old_home = host_int
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.home_id.clone());
    // Seed a scheduled followup firing on the very next season so travel step 0 raises a modal!
    let next_abs = i64::from(host_int.year()) * 4 + i64::from(host_int.season()) + 1;
    host_int.db_mut().event_store.followups.insert(
        "f_int".to_owned(),
        sim_data::EventFollowupRecord {
            id: "f_int".to_owned(),
            event_id: "ev_road_stop".to_owned(),
            root_id: "p1".to_owned(),
            due_season: next_abs,
            ..sim_data::EventFollowupRecord::default()
        },
    );
    // 19 tiles away at realm 0 wilderness speed 18 => travel_seasons == 1.
    let rep_int = cmd(
        &mut host_int,
        Command::AbodeOp {
            op: "open_abode".to_owned(),
            place_id: Some(format!("{},{}", ix + 19, iy)),
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    );
    if host_int.session().pending_event.is_object() {
        assert_ack(&rep_int);
        assert!(
            (host_int.db().ledger.balance(&Holder::Player) - lt_int_before).abs() < 1e-6,
            "interrupted open_abode travel must burn 0 LT"
        );
        assert_eq!(
            host_int
                .db()
                .people
                .get(pid(1))
                .and_then(|p| p.home_id.clone()),
            old_home,
            "interrupted open_abode travel must preserve old home"
        );
        assert_eq!(host_int.db().places.len(), places_before);
    }
    Ok(())
}

#[test]
fn rc16_5a_07_and_18_and_19_residence_works_delta_rent_leave_abode_and_fund_building() -> Res {
    let (mut host, g) = host_with_world(308, 1)?;
    // Move to settlement l2 and take grade-1 residence (0.0 season cost!).
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(2)));
    let lt0 = host.db().ledger.balance(&Holder::Player);
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "take_residence".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: Some(1),
        },
    ));
    let paid_g1 = lt0 - host.db().ledger.balance(&Holder::Player);
    assert!(
        host.session().season_time_used.abs() < 1e-6,
        "take_residence must be 0.0 season cost"
    );
    // Seed `order` and `dormant` on `residences["p1"]`, then upgrade grade 1 -> 2 same season!
    if let Some(pl) = host.db_mut().places.get_mut(lid(2))
        && let Some(res) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("residences")?.get_mut("p1")?.as_object_mut())
    {
        res.insert("order".to_owned(), json!(["w:tended_abode"]));
        res.insert("dormant".to_owned(), json!(["w:private_spring"]));
    }
    let lt1 = host.db().ledger.balance(&Holder::Player);
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "take_residence".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: Some(2),
        },
    ));
    let paid_delta = lt1 - host.db().ledger.balance(&Holder::Player);
    assert!(
        paid_delta < paid_g1,
        "same-season grade 1->2 upgrade must charge delta rent only (paid_g1={paid_g1}, delta={paid_delta})"
    );
    let res_obj = host
        .db()
        .places
        .get(lid(2))
        .and_then(|pl| pl.qi.as_ref()?.get("residences")?.get("p1")?.as_object())
        .ok_or("residences[p1] missing")?;
    assert_eq!(res_obj.get("order"), Some(&json!(["w:tended_abode"])));
    assert_eq!(res_obj.get("dormant"), Some(&json!(["w:private_spring"])));

    // RC16-5A-07: Build work on a rented residence (`abode_grade == None`) succeeds!
    // Also verify v1 `qi["layer1"]["p1"]["tended_abode"] = {level: 3}` advances to Lv.4 (not Lv.1)!
    if let Some(pl) = host.db_mut().places.get_mut(lid(2))
        && let Some(qobj) = pl.qi.as_mut().and_then(Value::as_object_mut)
    {
        qobj.insert(
            "layer1".to_owned(),
            json!({"p1": {"tended_abode": {"level": 3, "unpaid": 0}, "private_spring": {"level": 1, "unpaid": 0}}}),
        );
    }
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.extras.shift_remove("abode_work_levels");
        p.extras.shift_remove("abode_works");
    }
    // Seed ample rarity-3 materials so `pay_work` passes cleanly.
    let mat_tpl = g
        .items_materials
        .iter()
        .find(|(_, _, m)| m.id != "linh_thach_khoang" && m.rarity >= 3)
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "tinh_thiet".to_owned());
    let mat: ItemRecord = serde_json::from_value(json!({
        "id": "i40", "kind": "material", "template_id": mat_tpl, "owner_id": "p1",
        "qty": 20.0, "rarity": 3, "value": 100.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(40), mat);
    host.db_mut().rebuild_indices();
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "build_work".to_owned(),
            place_id: None,
            work_id: Some("tended_abode".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    let new_lv = host
        .db()
        .places
        .get(lid(2))
        .and_then(|pl| {
            pl.qi
                .as_ref()?
                .get("layer1")?
                .get("p1")?
                .get("tended_abode")?
                .get("level")?
                .as_i64()
        })
        .unwrap_or(0);
    assert_eq!(
        new_lv, 4,
        "v1 layer1 Lv.3 work must advance to Lv.4, never downgrade"
    );
    // Multi-season build_work stepping may trigger an organic seasonal event; clear before next check.
    host.session_mut().pending_event = Value::Null;

    // RC16-5A-18: `leave_abode` rejects another character's cave abode even if `p.abode_grade.is_some()`.
    let other_abode: PlaceRecord = serde_json::from_value(json!({
        "id": "l50", "name": "Other Abode", "kind": "abode", "owner_key": "p2",
        "qi": {"abode": {"owner": "p2", "grade": 2}}
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(50), other_abode);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.home_id = Some("l50".to_owned());
        p.abode_grade = Some(2);
    }
    assert_err(
        &cmd(
            &mut host,
            Command::AbodeOp {
                op: "leave_abode".to_owned(),
                place_id: None,
                work_id: None,
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        ),
        "not_cave_abode",
    );

    // RC16-5A-19: Outer sect member (`ngoai_mon`) can queue `fund_building` at 0.0 season cost
    // without wiping legacy array-layout buildings, and duplicate order fails with `already_building`.
    let _ = host.db_mut().set_person_sect(pid(1), Some(sid(1)));
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_rank = Some("ngoai_mon".to_owned());
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let first_bkind = g
        .province_buildings
        .kinds
        .iter()
        .find(|(_, v)| {
            v.get("needs")
                .and_then(sim_data::DataVal::as_str)
                .unwrap_or("")
                .is_empty()
        })
        .map(|(k, _)| k.clone())
        .ok_or("no province building kind")?;
    if let Some(prov) = host.db_mut().provinces.get_mut(prid(1)) {
        prov.buildings = Some(json!([{"kind": "legacy_keep", "level": 2}]));
    }
    assert_ack(&cmd(
        &mut host,
        Command::AbodeOp {
            op: "fund_building".to_owned(),
            place_id: Some("v1".to_owned()),
            work_id: Some(first_bkind.clone()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    ));
    assert!(
        host.session().season_time_used.abs() < 1e-6,
        "fund_building must be 0.0 season cost"
    );
    let bmap = host
        .db()
        .provinces
        .get(prid(1))
        .and_then(|pr| pr.buildings.as_ref()?.as_object())
        .ok_or("prov.buildings should be normalized map")?;
    assert!(
        bmap.contains_key("legacy_keep"),
        "array-layout sibling building must be preserved"
    );
    assert_eq!(
        bmap.get(&first_bkind)
            .and_then(|v| v.get("state")?.as_str()),
        Some("building"),
        "fund_building must queue a timed building order"
    );
    assert_err(
        &cmd(
            &mut host,
            Command::AbodeOp {
                op: "fund_building".to_owned(),
                place_id: Some("v1".to_owned()),
                work_id: Some(first_bkind),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        ),
        "already_building",
    );
    Ok(())
}

#[test]
fn rc16_5a_09_teleport_accepts_v1_bool_array_and_blocks_hidden_place() -> Res {
    let (mut host, _) = host_with_world(309, 1)?;
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(2)));
    // Hidden secret place with `array: true` must fail visibility check.
    assert_err(
        &cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "teleport".to_owned(),
                target_id: Some("l3".to_owned()),
                aux_id: None,
                flag: None,
            use_treasury_copay: false,
},
        ),
        "place_not_visible",
    );
    // Visible place l4 with v1 `array: Value::Bool(true)` succeeds!
    assert_ack(&cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "teleport".to_owned(),
            target_id: Some("l4".to_owned()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
},
    ));
    assert_eq!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p.location_id.as_deref()),
        Some("l4")
    );
    Ok(())
}

#[test]
fn rc16_5a_10_20_23_27_beasts_cap17_radio_bench_sovereign_rename_and_release() -> Res {
    let (mut host, g) = host_with_world(310, 1)?;
    // Enable Cap #17 on player and give 2 beasts + 2 colonies (1 heirloom-locked).
    let b1: PersonRecord = serde_json::from_value(json!({
        "id": "p5", "name": "Azure Wolf", "alive": true, "is_beast": true,
        "owner_id": "p1", "realm_index": 1, "stage": 3, "active_in_combat": true, "loyalty": 90.0,
        "location_id": "l1", "linh_can": {"elements": {"moc": 70.0}}
    }))
    .map_err(|e| e.to_string())?;
    let b2: PersonRecord = serde_json::from_value(json!({
        "id": "p6", "name": "Cinder Ape", "alive": true, "is_beast": true,
        "owner_id": "p1", "realm_index": 2, "stage": 1, "active_in_combat": false, "loyalty": 90.0,
        "location_id": "l1", "cast_key": "authored_ape_1"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid(5), b1);
    host.db_mut().upsert_person(pid(6), b2);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.capabilities = Some(json!([17]));
        p.beasts = vec![json!("p5"), json!("p6")];
        p.insect_colonies = Some(json!([
            {"id": "col_ok", "species_id": "thiet_khai", "tier": 1, "realm_index": 1,
             "population": 300, "count": 300, "mode": "maintain", "dormant": false,
             "deployed": false, "active": false, "deploy_count": 0},
            {"id": "col_locked", "species_id": "huyet_tam", "tier": 3, "realm_index": 3,
             "population": 100, "count": 100, "mode": "maintain", "dormant": false,
             "heirloom_locked": true, "deployed": false, "active": false, "deploy_count": 0}
        ]));
    }
    host.db_mut().rebuild_indices();

    // RC16-5A-10: `set_colony_deploy` refuses heirloom_locked colony.
    assert_err(
        &cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "set_colony_deploy".to_owned(),
                entity_id: "col_locked".to_owned(),
                target_id: None,
                value_i32: Some(10),
                value_bool: None,
                material_ids: Vec::new(),
            },
        ),
        "heirloom_locked",
    );
    // RC16-5A-10: Deploying `col_ok` under Cap #17 radio-benches active beast `p5`!
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_deploy".to_owned(),
            entity_id: "col_ok".to_owned(),
            target_id: None,
            value_i32: Some(50),
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    assert_eq!(
        host.db()
            .people
            .get(pid(5))
            .and_then(|b| b.active_in_combat),
        Some(false),
        "deploying colony under Cap #17 must bench active beast"
    );
    // Re-activating `p5` benches `col_ok` with deployed == false & deploy_count == 0!
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "toggle_beast_active".to_owned(),
            entity_id: "p5".to_owned(),
            target_id: None,
            value_i32: None,
            value_bool: Some(true),
            material_ids: Vec::new(),
        },
    ));
    let col_ok = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
        .ok_or("col_ok missing")?;
    assert_eq!(col_ok.get("deployed").and_then(Value::as_bool), Some(false));
    assert_eq!(col_ok.get("deploy_count").and_then(Value::as_i64), Some(0));

    // RC16-5A-10: Advancing `p5` cross-realm under Cap #17 fails `cross_realm_beast_cap` because `p6` is already cross-realm!
    assert_err(
        &cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "advance_beast".to_owned(),
                entity_id: "p5".to_owned(),
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ),
        "cross_realm_beast_cap",
    );

    // RC16-5A-27: Invalid modes `"harvest"`/`"guard"` rejected!
    for bad_mode in ["harvest", "guard"] {
        assert_err(
            &cmd(
                &mut host,
                Command::BeastColonyOp {
                    op: "set_colony_mode".to_owned(),
                    entity_id: "col_ok".to_owned(),
                    target_id: Some(bad_mode.to_owned()),
                    value_i32: None,
                    value_bool: None,
                    material_ids: Vec::new(),
                },
            ),
            "invalid_mode",
        );
    }

    // RC16-5A-23: Authored beast rename refused; ordinary beast strips ctrl chars, caps 24,
    // preserves `b.name`, sets `nickname`, and `""` clears `nickname`.
    assert_err(
        &cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "rename_beast".to_owned(),
                entity_id: "p6".to_owned(),
                target_id: Some("Fluffy".to_owned()),
                value_i32: None,
                value_bool: None,
                material_ids: Vec::new(),
            },
        ),
        "authored_beast",
    );
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "rename_beast".to_owned(),
            entity_id: "p5".to_owned(),
            target_id: Some("Shadow\n\0Fang_12345678901234567890".to_owned()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let p5 = host.db().people.get(pid(5)).ok_or("p5 missing")?;
    assert_eq!(p5.name, "Azure Wolf", "canonical b.name must remain intact");
    let nick = p5
        .extras
        .get("nickname")
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(!nick.contains('\n') && !nick.contains('\0'));
    assert!(nick.chars().count() <= 24);
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "rename_beast".to_owned(),
            entity_id: "p5".to_owned(),
            target_id: Some(String::new()),
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    assert!(
        host.db()
            .people
            .get(pid(5))
            .and_then(|b| b.extras.get("nickname"))
            .is_none()
    );

    // RC16-5A-27: `release_beast` with untrimmed `" p5 "` removes canonical `"p5"` from `p.beasts`.
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "release_beast".to_owned(),
            entity_id: " p5 ".to_owned(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    assert!(
        !host
            .db()
            .people
            .get(pid(1))
            .is_some_and(|p| p.beasts.iter().any(|v| v.as_str() == Some("p5"))),
        "canonical p5 must be removed from p.beasts even with whitespace input"
    );

    // RC16-5A-20: Hatch egg awards `ngu_thu` XP, and Cap #17 second beast hatches inactive.
    let fam_id = g
        .creatures_linh_thu
        .config
        .get("beast_families")
        .and_then(sim_data::DataVal::as_map)
        .and_then(|m| m.keys().next().cloned())
        .unwrap_or_else(|| "wolf".to_owned());
    let egg: ItemRecord = serde_json::from_value(json!({
        "id": "i77", "kind": "beast_egg", "family_id": fam_id, "owner_id": "p1",
        "qty": 1.0, "realm_index": 0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(77), egg);
    if let Some(b6) = host.db_mut().people.get_mut(pid(6)) {
        b6.active_in_combat = Some(true);
    }
    host.db_mut().rebuild_indices();
    assert_ack(&cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "hatch_beast".to_owned(),
            entity_id: "i77".to_owned(),
            target_id: None,
            value_i32: None,
            value_bool: None,
            material_ids: Vec::new(),
        },
    ));
    let nt_xp = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.skills.as_ref()?.get("ngu_thu"))
        .map_or(0.0, |s| s.xp + (s.level as f64) * 100.0);
    assert!(nt_xp > 0.0, "hatching a beast egg must award ngu_thu XP");
    let hatched_active = host
        .db()
        .people
        .iter()
        .find(|(id, b)| {
            *id != pid(5) && *id != pid(6) && b.is_beast && b.owner_id.as_deref() == Some("p1")
        })
        .and_then(|(_, b)| b.active_in_combat);
    assert_eq!(
        hatched_active,
        Some(false),
        "second beast hatched under Cap #17 while p6 is active must start inactive"
    );

    // RC16-5A-20: Sovereign Queen awakening across deterministic seeds on `evolve_swarm`.
    let sp_id = g
        .creatures_linh_trung
        .config
        .get("species")
        .and_then(sim_data::DataVal::as_map)
        .and_then(|m| m.keys().next().cloned())
        .unwrap_or_else(|| "thiet_khai".to_owned());
    let diet_mat = g
        .creatures_linh_trung
        .config
        .get("species")
        .and_then(|m| m.get(&sp_id)?.get("diet")?.get("materials")?.as_list())
        .and_then(|l| l.first()?.as_str())
        .unwrap_or("tinh_thiet")
        .to_owned();
    let mut saw_sovereign = false;
    for s in 1_u64..80 {
        let (mut hs, _) = host_with_world(s, 2)?;
        if let Some(p) = hs.db_mut().people.get_mut(pid(1)) {
            p.thien_phu = Some(sim_data::ThienPhuRecord {
                khi_van: 100.0,
                ngo_tinh: 100.0,
                can_cot: 100.0,
                than_hon: 100.0,
                dao_tam: 100.0,
                mi_luc: 50.0,
                nghi_luc: 100.0,
            });
            let mut sk = OrdMap::new();
            sk.insert(
                "ngu_thu".to_owned(),
                sim_data::SkillEntryRecord { level: 9, xp: 0.0 },
            );
            p.skills = Some(sk);
            p.insect_colonies = Some(json!([{
                "id": "col_ev", "species_id": sp_id, "tier": 0, "realm_index": 0,
                "population": 300, "count": 300, "mode": "breed", "dormant": false
            }]));
        }
        let mat: ItemRecord = serde_json::from_value(json!({
            "id": "i88", "kind": "material", "template_id": diet_mat, "owner_id": "p1",
            "qty": 30.0, "rarity": 3, "value": 500.0
        }))
        .map_err(|e| e.to_string())?;
        hs.db_mut().upsert_item(iid(88), mat);
        hs.db_mut().rebuild_indices();
        let ev_rep = cmd(
            &mut hs,
            Command::BeastColonyOp {
                op: "evolve_swarm".to_owned(),
                entity_id: "col_ev".to_owned(),
                target_id: None,
                value_i32: None,
                value_bool: None,
                material_ids: vec!["i88".to_owned(); 12],
            },
        );
        assert_ack(&ev_rep);
        if hs
            .db()
            .people
            .get(pid(1))
            .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
            .and_then(|c| c.get("sovereign")?.as_bool())
            == Some(true)
        {
            saw_sovereign = true;
            break;
        }
    }
    assert!(
        saw_sovereign,
        "expected Sovereign Queen awakening within 80 deterministic evolution seeds"
    );
    Ok(())
}

#[test]
fn rc16_5a_11_17_28_29_way_glimpse_materialization_vein_core_and_forget_self() -> Res {
    let (mut host, g) = host_with_world(311, 2)?;
    // RC16-5A-17: `abode_vein_core` appends `qi["layer3"]` without mutating `pl.density`.
    let vein_tpl = g
        .items_treasures
        .iter()
        .find(|(_, _, t)| {
            t.effect.get("type").and_then(sim_data::DataVal::as_str) == Some("abode_vein_core")
        })
        .map(|(_, k, _)| k.to_owned());
    if let Some(vtpl) = vein_tpl {
        if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
            pl.density = Some(1.6);
            if let Some(qobj) = pl.qi.as_mut().and_then(Value::as_object_mut) {
                qobj.remove("land_density");
            }
        }
        let vt: ItemRecord = serde_json::from_value(json!({
            "id": "i91", "kind": "treasure", "template_id": vtpl, "owner_id": "p1", "qty": 1.0
        }))
        .map_err(|e| e.to_string())?;
        host.db_mut().upsert_item(iid(91), vt);
        host.db_mut().rebuild_indices();
        assert_ack(&cmd(
            &mut host,
            Command::UseItem {
                item_id: "i91".to_owned(),
                target_id: Some("moc".to_owned()),
            },
        ));
        let pl1 = host.db().places.get(lid(1)).ok_or("l1 missing")?;
        assert_eq!(
            pl1.density,
            Some(1.6),
            "abode_vein_core must NOT mutate base pl.density"
        );
        let l3_len = pl1
            .qi
            .as_ref()
            .and_then(|q| q.get("layer3")?.as_array())
            .map_or(0, Vec::len);
        assert_eq!(l3_len, 1, "abode_vein_core must append to qi.layer3");
    }

    // RC16-5A-28: `set_si_chosen_tag` without `"Forget the Self"` fails `effect_not_held`.
    assert_err(
        &cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_si_chosen_tag".to_owned(),
                target_id: Some("sword".to_owned()),
                aux_id: None,
                flag: None,
            use_treasury_copay: false,
},
        ),
        "effect_not_held",
    );
    let fts_way = g.dao_ways.iter().find_map(|(_, wid, w)| {
        let has = w.nodes.iter().any(|n| {
            n.effect
                .as_deref()
                .is_some_and(|e| sim_rules::dao::base_effect_name(e) == "Forget the Self")
        });
        has.then(|| (wid.to_owned(), w.nodes.len()))
    });
    if let Some((wid, ncnt)) = fts_way {
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.way_nodes_open = Some(json!({ wid: (0..ncnt).collect::<Vec<_>>() }));
        }
        assert_ack(&cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_si_chosen_tag".to_owned(),
                target_id: Some("sword".to_owned()),
                aux_id: None,
                flag: None,
            use_treasury_copay: false,
},
        ));
        assert_eq!(
            host.db()
                .people
                .get(pid(1))
                .and_then(|p| p.si_chosen_tag.as_deref()),
            Some("sword")
        );
    }

    // RC16-5A-11: `set_dao_focus_category` persists valid category and rejects unknown.
    let valid_cat = g
        .dao_ways
        .iter()
        .map(|(_, _, w)| w.category.clone())
        .find(|c| !c.is_empty())
        .unwrap_or_else(|| "sword".to_owned());
    assert_err(
        &cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_dao_focus_category".to_owned(),
                target_id: Some("not_a_real_category_xyz".to_owned()),
                aux_id: None,
                flag: None,
            use_treasury_copay: false,
},
        ),
        "invalid_category",
    );
    assert_ack(&cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "set_dao_focus_category".to_owned(),
            target_id: Some(valid_cat.clone()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
},
    ));
    assert_eq!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p.extras.get("dao_focus_category")?.as_str()),
        Some(valid_cat.as_str())
    );

    // RC16-5A-11: Fixed tribulation_reward Way offer cannot be rerolled (`reroll_not_allowed`).
    let first_way_id = g
        .dao_ways
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "kiem_dao".to_owned());
    host.session_mut().pending_way_glimpse = json!({
        "slot_key": "tribulation_reward",
        "fixed_offer": true,
        "way_id": first_way_id,
        "offers": [first_way_id],
        "offer": [first_way_id],
    });
    assert_err(
        &cmd(&mut host, Command::WayGlimpse { slot_index: 0 }),
        "reroll_not_allowed",
    );
    host.session_mut().pending_way_glimpse = Value::Null;

    // RC16-5A-29 (`IC-W16-M2-09`): Live event `dao_glimpse` effect with NO `way_id` materializes
    // canonical offers, removes empty `way_id: ""`, matches PendingModal & DaoDoView, and WayApply succeeds!
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.way_nodes_open = None;
        p.tree_points = Some(10);
    }
    host.session_mut().pending_event = serde_json::to_value(LiveEvent {
        template_id: "ev_dao_glimpse_live".to_owned(),
        root_id: "p1".to_owned(),
        title: "Dao Insight".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Meditate on it".to_owned(),
            always: vec![EventEffect::Custom {
                effect_type: "dao_glimpse".to_owned(),
                payload: json!({
                    "category": valid_cat,
                    "offer_bonus": 1
                }),
            }],
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    })
    .unwrap_or_default();
    assert_ack(&cmd(
        &mut host,
        Command::ResolveEventChoice {
            event_id: "ev_dao_glimpse_live".to_owned(),
            choice_id: "c0".to_owned(),
            use_check_talisman: None,
            prep_preset: None,
        },
    ));
    let pending_offers: Vec<String> = host
        .session()
        .pending_way_glimpse
        .get("offers")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(Value::as_str)
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default();
    assert!(
        !pending_offers.is_empty(),
        "event dao_glimpse with no way_id must materialize non-empty offers"
    );
    assert_ne!(
        host.session()
            .pending_way_glimpse
            .get("way_id")
            .and_then(Value::as_str),
        Some(""),
        "must never leave empty way_id: \"\""
    );
    // Verify PendingModalView agrees on the offered way IDs.
    match view(&mut host, ViewReq::PendingModal) {
        Reply::PendingModal(pm) => match pm.payload {
            PendingModalPayload::WayGlimpse { offers, .. } => {
                let modal_ids: Vec<String> = offers.into_iter().map(|o| o.way_id).collect();
                assert_eq!(modal_ids, pending_offers);
            }
            other => return Err(format!("expected WayGlimpse modal, got {other:?}")),
        },
        other => return Err(format!("expected PendingModal, got {other:?}")),
    }
    // Selecting the first materialized offer via WayApply succeeds cleanly (never `not_glimpsed`)!
    assert_ack(&cmd(
        &mut host,
        Command::WayApply {
            way_id: pending_offers[0].clone(),
            node_id: 0,
        },
    ));
    assert!(host.session().pending_way_glimpse.is_null());
    Ok(())
}
