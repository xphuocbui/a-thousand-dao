//! Wave 14 Sub-Lane `5A` regression tests (Part C: Starter Companions, Region Search,
//! Evergreen Tournament, Ancient Ruin Scavenge, Formation Material Filter & Plant Plan Cycle).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireError, WireRequest};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, PersonDiagramRecord, PersonRecord, PlaceRecord,
    RegionRecord, SectRecord, StandingRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_story::evergreen::OPEN_TOURNAMENT_META_KEY;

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

fn bcmd(op: &str, entity_id: &str) -> Command {
    Command::BeastColonyOp {
        op: op.into(),
        entity_id: entity_id.into(),
        target_id: None,
        value_i32: None,
        value_bool: None,
        material_ids: vec![],
    }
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
fn rc14_5a_32_starter_companion_is_t0_and_hatches_at_realm_0() -> Result<(), String> {
    let (mut host, _g) = base_host(111, 0, 1_000.0)?;
    let s1 = add_sect(&mut host, 1, "kiem_tong", "great", "l1", 1_000.0);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_id = Some(s1.to_string());
        p.sect_rank = Some("ngoai_mon".into());
    }
    // Wave 25-27F v1 parity (`market.gd:2536-2542`, `creatures_linh_thu.json:sect_hall_min_standing=10`):
    // Beast Hall requires standing >= 10 before claiming a starter companion.
    assert_err(
        cmd(
            &mut host,
            wcmd(
                "buy_sect_starter_companion",
                Some("s1"),
                Some("beast_egg"),
                None,
            ),
        ),
        "insufficient_standing",
    );
    let skey = sim_world::sects::members::standing_key(s1, pid(1));
    host.db_mut().standing.insert(
        skey.clone(),
        StandingRecord {
            id: skey,
            standing: 10.0,
            ..StandingRecord::default()
        },
    );
    assert_ack(cmd(
        &mut host,
        wcmd(
            "buy_sect_starter_companion",
            Some("s1"),
            Some("beast_egg"),
            None,
        ),
    ));
    let egg_id = host
        .db()
        .items_by_owner("p1")
        .iter()
        .copied()
        .find(|&iid| {
            host.db()
                .items
                .get(iid)
                .is_some_and(|it| it.kind.as_deref() == Some("beast_egg"))
        })
        .ok_or("starter egg missing")?;
    let egg = host.db().items.get(egg_id).ok_or("egg")?;
    assert_eq!(egg.tier, Some(0));
    assert_eq!(egg.realm_index, Some(0));
    assert!(egg.family_id.as_deref().is_some_and(|s| !s.is_empty()));
    assert_ack(cmd(&mut host, bcmd("hatch_beast", &egg_id.to_string())));
    assert_ledger_balanced(&host);
    Ok(())
}

#[test]
fn rc14_5a_33_region_search_reveals_secret_and_debunks_false_clue() -> Result<(), String> {
    let (mut host, _g) = base_host(112, 2, 1_000.0)?;
    add_place(
        &mut host,
        9,
        json!({"name": "Hidden Grotto", "kind": "secret_realm", "region_id": "r1", "tile": [55, 55], "hidden": true}),
    );
    host.session_mut().knowledge.insert(
        "clues".into(),
        json!([
            {"id": "c_true", "slot": "slot_true", "kind": "map", "region": "r1", "place_id": "l9", "quality": 1.0, "false": false},
            {"id": "c_fake", "slot": "slot_fake", "kind": "rumour", "region": "r1", "quality": 0.5, "false": true}
        ]),
    );
    assert_ack(cmd(&mut host, wcmd("search", None, None, None)));
    assert!((host.session().season_time_used - 1.0).abs() < 1e-6);
    assert_eq!(
        host.db().places.get(lid(9)).and_then(|p| p.hidden),
        Some(false)
    );
    assert!(
        host.session()
            .knowledge
            .get("found")
            .and_then(|f| f.get("slot_true"))
            .is_some()
    );

    for _ in 0..6 {
        reset_season(&mut host, 0.0);
        if let Reply::Error { .. } = cmd(&mut host, wcmd("search", None, None, None)) {
            break;
        }
    }
    let fake = host
        .session()
        .knowledge
        .get("clues")
        .and_then(Value::as_array)
        .and_then(|a| {
            a.iter()
                .find(|c| c.get("id").and_then(Value::as_str) == Some("c_fake"))
        })
        .ok_or("c_fake")?;
    assert_eq!(fake.get("debunked").and_then(Value::as_bool), Some(true));
    assert_eq!(
        fake.get("debunked_reason").and_then(Value::as_str),
        Some("exhausted_search")
    );
    Ok(())
}

#[test]
fn rc14_5a_34_and_25_tournament_duel_settles_rewards_and_burns_fuel() -> Result<(), String> {
    let (mut host, _g) = base_host(113, 2, 10_000.0)?;
    let s1 = add_sect(&mut host, 1, "thien_xu", "great", "l1", 20_000.0);
    let inc: PersonRecord = serde_json::from_value(json!({
        "id": "p2", "name": "Incumbent", "alive": true, "age": 20.0, "realm_index": 0, "level": 1, "level_peak": 1,
        "location_id": "l1", "linh_can": {"elements": {"kim": 40.0}},
        "thien_phu": {"ngo_tinh": 30.0, "can_cot": 30.0, "than_hon": 30.0, "khi_van": 30.0, "dao_tam": 30.0, "mi_luc": 30.0, "nghi_luc": 30.0}
    })).map_err(|e| e.to_string())?;
    host.db_mut().upsert_person(pid(2), inc);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.known_diagrams = vec![json!("tam_tai")];
        p.diagram = Some(PersonDiagramRecord {
            id: "tam_tai".into(),
            lay: true,
            level: 1,
            ..Default::default()
        });
    }
    let mut ledgers = OrdMap::new();
    ledgers.insert("open_tournament".into(), json!(true));
    ledgers.insert("open_tournament_place_id".into(), json!("l1"));
    ledgers.insert("open_tournament_until".into(), json!(4810));
    ledgers.insert(
        OPEN_TOURNAMENT_META_KEY.into(),
        json!({
            "place_id": "l1", "host_sect_id": s1.to_string(), "incumbent_id": "p2",
            "bracket": "truc_co", "prize_lt": 500.0, "status": "open"
        }),
    );
    host.db_mut().world.w_world_ledgers = Some(ledgers);

    let msg = assert_ack(cmd(
        &mut host,
        wcmd("enter_evergreen_tournament", None, None, None),
    ));
    assert!(
        msg.contains("won Great Sect Tournament"),
        "unexpected tournament msg: {msg}"
    );
    assert_eq!(
        host.db()
            .world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("open_tournament")?.as_bool()),
        Some(false)
    );
    assert!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p.extras.get("tournament_renown")?.as_i64())
            .unwrap_or(0)
            > 0
    );
    assert_ledger_balanced(&host);
    Ok(())
}

#[test]
fn rc14_5a_35_scavenge_npc_ruin_cache_and_reject_ordinary_ruin() -> Result<(), String> {
    let (mut host, _g) = base_host(114, 1, 1_000.0)?;
    add_place(
        &mut host,
        2,
        json!({"name": "Plain Ruin", "kind": "ruin", "region_id": "r1", "tile": [52, 50]}),
    );
    add_place(
        &mut host,
        3,
        json!({
            "name": "Ancient Abode", "kind": "ruin", "region_id": "r1", "tile": [53, 50],
            "extras": {
                "npc_ruin": true, "ruin_season": 4400,
                "ruin_cache": {
                    "original_realm_index": 2, "dominant_element": "moc", "scavenged": false,
                    "aged_herbs": [{"herb_id": "ngung_khi_thao", "base_age": 30.0}],
                    "relic_note": {"tu_vi_bonus": 250.0, "has_material_relic": true},
                    "array_remnant": {"formation_id": "tu_linh", "level": 1}
                }
            }
        }),
    );
    let _ = host.db_mut().set_person_location(pid(1), Some(lid(2)));
    assert_err(
        cmd(&mut host, wcmd("scavenge_ruin", Some("l2"), None, None)),
        "not_npc_ruin",
    );

    let _ = host.db_mut().set_person_location(pid(1), Some(lid(3)));
    let tv0 = host.db().people.get(pid(1)).map_or(0.0, |p| p.tu_vi);
    let items0 = host.db().items_by_owner("p1").len();
    assert_ack(cmd(
        &mut host,
        wcmd("scavenge_ruin", Some("l3"), None, None),
    ));
    assert!((host.db().people.get(pid(1)).map_or(0.0, |p| p.tu_vi) - (tv0 + 250.0)).abs() < 1e-6);
    assert!(host.db().items_by_owner("p1").len() >= items0 + 2);
    assert_err(
        cmd(&mut host, wcmd("scavenge_ruin", Some("l3"), None, None)),
        "already_scavenged",
    );
    assert_ledger_balanced(&host);
    Ok(())
}

#[test]
fn rc14_5a_52_and_53_formation_material_filter_and_plant_plan_cycles() -> Result<(), String> {
    let (mut host, g) = base_host(115, 2, 20_000.0)?;
    let form_id = g
        .crafting_formations
        .formations
        .iter()
        .find(|(_, _, f)| {
            f.fields
                .get("materials_per_level")
                .or_else(|| f.fields.get("materials"))
                .and_then(DataVal::as_i64)
                .unwrap_or(0)
                > 0
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("formation")?;
    let _ore = add_item(
        &mut host,
        30,
        json!({"owner_id": "p1", "kind": "material", "template_id": "linh_thach_khoang", "rarity": 5, "qty": 10.0}),
    );
    let _bound = add_item(
        &mut host,
        31,
        json!({"owner_id": "p1", "kind": "material", "template_id": "tinh_thiet", "bound": true, "rarity": 5, "qty": 10.0}),
    );
    assert_err(
        cmd(
            &mut host,
            acmd("formation_build", None, Some(&form_id), None, None),
        ),
        "missing_materials",
    );

    let _legacy = add_item(
        &mut host,
        32,
        json!({"owner_id": "p1", "kind": "material", "template": "tinh_thiet", "rarity": 5, "qty": 10.0}),
    );
    assert_ack(cmd(
        &mut host,
        acmd("formation_build", None, Some(&form_id), None, None),
    ));

    reset_season(&mut host, 0.0);
    let (rec_id, rec_herbs) = g
        .items_recipes
        .recipes
        .iter()
        .find_map(|(_, k, _)| {
            let rec = sim_rules::crafting::alchemy::recipe_from_gd(&g, k)?;
            let mh: Vec<String> = rec
                .ingredients
                .iter()
                .filter_map(|ing| match ing {
                    sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                        herb_id, ..
                    } => Some(herb_id.clone()),
                    _ => None,
                })
                .collect();
            (mh.len() == 1).then(|| (k.to_owned(), mh))
        })
        .ok_or("1-herb recipe")?;
    for (idx, h) in rec_herbs.iter().enumerate() {
        let _ = add_item(
            &mut host,
            40 + idx as u32,
            json!({"owner_id": "p1", "kind": "herb_seed", "template_id": h, "qty": 6.0}),
        );
    }
    assert_ack(cmd(
        &mut host,
        acmd("apply_plant_plan", None, None, Some(&rec_id), None),
    ));
    let planted_n = host
        .db()
        .items_by_owner("p1")
        .iter()
        .filter(|&&iid| host.db().items.get(iid).is_some_and(|it| it.plot.is_some()))
        .count();
    assert!(
        planted_n >= 2,
        "expected multiple plots filled by cycling 1-herb recipe, got {planted_n}"
    );
    Ok(())
}
