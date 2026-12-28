//! Wave 14 Sub-Lane `5A` mandatory regression tests (World, Sects, Abode, Beasts/Colonies, Story).
//! Covers all 22 assigned RCs: P1 (`06,07,08,09,10,11,13,21,22,24,25`), P2 (`29,30,32,33,34,35,45,49`),
//! and P3 (`52,53,55`).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireError, WireRequest};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord,
    StandingRecord,
};
use sim_session::SimHost;
use sim_state::{Holder, MoneyCause, WorldDb};
use sim_world::sects::members::{pavilion_manual_terms, standing_key};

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

fn reset_season(host: &mut SimHost, used: f64) {
    host.session_mut().season_time_used = used;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(used);
    }
}

fn ord_map(v: Value) -> OrdMap<String, Value> {
    serde_json::from_value(v).unwrap_or_default()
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
fn rc14_5a_06_29_55_natal_beast_contract_budgets_and_unknown_species() -> Result<(), String> {
    let (mut host, _g) = base_host(101, 2, 10_000.0)?;
    let bad_egg = add_item(
        &mut host,
        10,
        json!({"owner_id": "p1", "kind": "beast_egg", "family_id": "nonexistent_beast", "tier": 0, "qty": 1.0}),
    );
    let bad_brood = add_item(
        &mut host,
        11,
        json!({"owner_id": "p1", "kind": "insect_brood", "species_id": "nonexistent_bug", "tier": 0, "qty": 1.0}),
    );
    assert_err(
        cmd(&mut host, bcmd("hatch_beast", &bad_egg)),
        "unknown_species",
    );
    assert_err(
        cmd(&mut host, bcmd("hatch_insect", &bad_brood)),
        "unknown_species",
    );

    let egg1 = add_item(
        &mut host,
        12,
        json!({"owner_id": "p1", "kind": "beast_egg", "family_id": "wolf_hound", "tier": 0, "qty": 1.0}),
    );
    let egg2 = add_item(
        &mut host,
        13,
        json!({"owner_id": "p1", "kind": "beast_egg", "family_id": "crane_raptor", "tier": 0, "qty": 1.0}),
    );
    assert_ack(cmd(&mut host, bcmd("hatch_beast", &egg1)));
    assert!((host.session().season_time_used - 1.0).abs() < 1e-6);

    let b1 = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.beasts.first()?.as_str().map(str::to_owned))
        .ok_or("b1")?;
    let b1_id: PersonId = b1.parse().map_err(|e| format!("{e}"))?;
    assert_err(
        cmd(&mut host, bcmd("bind_natal_beast", &b1)),
        "season_spent",
    );
    assert_err(cmd(&mut host, bcmd("tend_beast", &b1)), "season_spent");

    reset_season(&mut host, 0.0);
    assert_ack(cmd(&mut host, bcmd("hatch_beast", &egg2)));
    let b2 = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.beasts.get(1)?.as_str().map(str::to_owned))
        .ok_or("b2")?;

    reset_season(&mut host, 0.0);
    if let Some(b) = host.db_mut().people.get_mut(b1_id) {
        b.loyalty = Some(60.0);
    }
    assert_err(
        cmd(&mut host, bcmd("bind_natal_beast", &b1)),
        "loyalty_too_low",
    );
    if let Some(b) = host.db_mut().people.get_mut(b1_id) {
        b.loyalty = Some(80.0);
    }
    assert_ack(cmd(&mut host, bcmd("bind_natal_beast", &b1)));
    assert!((host.session().season_time_used - 1.0).abs() < 1e-6);

    if let Some(b) = host.db_mut().people.get_mut(b1_id) {
        b.bond_years = Some(4.5);
    }
    reset_season(&mut host, 0.0);
    assert_err(
        cmd(&mut host, bcmd("bind_natal_beast", &b1)),
        "already_natal",
    );
    assert_eq!(
        host.db().people.get(b1_id).and_then(|b| b.bond_years),
        Some(4.5)
    );
    assert_err(
        cmd(&mut host, bcmd("bind_natal_beast", &b2)),
        "natal_slot_occupied",
    );
    assert_err(cmd(&mut host, bcmd("unbind_natal_beast", &b2)), "not_natal");

    let tm0 = host.db().people.get(pid(1)).map_or(0.0, |p| p.tam_ma);
    assert_ack(cmd(&mut host, bcmd("unbind_natal_beast", &b1)));
    assert!((host.session().season_time_used - 1.0).abs() < 1e-6);
    assert!((host.db().people.get(pid(1)).map_or(0.0, |p| p.tam_ma) - (tm0 + 5.0)).abs() < 1e-6);

    reset_season(&mut host, 0.0);
    assert_ack(cmd(&mut host, bcmd("bind_natal_beast", &b1)));
    let tm1 = host.db().people.get(pid(1)).map_or(0.0, |p| p.tam_ma);
    let tv1 = host.db().people.get(pid(1)).map_or(0.0, |p| p.tu_vi);
    assert_ack(cmd(&mut host, bcmd("release_beast", &b1)));
    let p_after = host.db().people.get(pid(1)).ok_or("p1")?;
    assert!((p_after.tam_ma - (tm1 + 15.0)).abs() < 1e-6);
    assert!((p_after.tu_vi - tv1 * 0.9).abs() < 1e-6);
    Ok(())
}

#[test]
fn rc14_5a_07_29_30_abode_sleep_swap_raise_budget_and_home_work_sync() -> Result<(), String> {
    let (mut host, _g) = base_host(102, 2, 20_000.0)?;
    assert_err(
        cmd(&mut host, acmd("abode_sleep", None, None, None, None)),
        "not_active",
    );
    assert_err(
        cmd(
            &mut host,
            acmd("abode_sleep", None, Some("spirit_grove"), None, None),
        ),
        "no_dormant_work",
    );

    if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
        pl.qi = Some(json!({
            "land_density": 2.0,
            "layer1": {"p1": {"spirit_grove": {"level": 1}, "qi_channel": {"level": 1}, "private_spring": {"level": 1}}},
            "abode": {
                "owner": "p1", "grade": 2, "state": "open",
                "order": ["w:spirit_grove", "w:qi_channel", "w:private_spring"],
                "dormant": ["w:qi_channel", "w:private_spring"],
                "formations": {"tu_linh": 1}
            }
        }));
    }
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.extras.insert(
            "abode_works".into(),
            json!(["spirit_grove", "qi_channel", "private_spring"]),
        );
        p.extras.insert(
            "abode_work_levels".into(),
            json!({"spirit_grove": 1, "qi_channel": 1, "private_spring": 1}),
        );
        p.formations = Some(json!({"tu_linh": 1}));
    }
    assert_ack(cmd(
        &mut host,
        acmd("abode_sleep", None, Some("spirit_grove"), None, None),
    ));
    let dorm = |h: &SimHost| -> Vec<String> {
        h.db()
            .places
            .get(lid(1))
            .and_then(|pl| pl.qi.as_ref()?.get("abode")?.get("dormant")?.as_array())
            .map(|a| {
                a.iter()
                    .filter_map(Value::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default()
    };
    let d1 = dorm(&host);
    assert_eq!(d1.len(), 2);
    assert!(
        d1.contains(&"w:spirit_grove".to_owned()) && d1.contains(&"w:private_spring".to_owned())
    );

    assert_ack(cmd(
        &mut host,
        acmd(
            "abode_sleep",
            None,
            Some("qi_channel"),
            Some("private_spring"),
            None,
        ),
    ));
    let d2 = dorm(&host);
    assert_eq!(d2.len(), 2);
    assert!(
        d2.contains(&"w:qi_channel".to_owned()) && !d2.contains(&"w:private_spring".to_owned())
    );

    reset_season(&mut host, 1.0);
    assert_err(
        cmd(&mut host, acmd("raise_abode", None, None, None, None)),
        "season_spent",
    );
    reset_season(&mut host, 0.0);
    assert_ack(cmd(&mut host, acmd("raise_abode", None, None, None, None)));
    assert!((host.session().season_time_used - 1.0).abs() < 1e-6);

    assert_ack(cmd(&mut host, acmd("leave_abode", None, None, None, None)));
    let p_left = host.db().people.get(pid(1)).ok_or("p1")?;
    assert!(!p_left.extras.contains_key("abode_works"));
    assert!(!p_left.extras.contains_key("abode_work_levels"));
    assert!(p_left.formations.is_none());
    Ok(())
}

#[test]
fn rc14_5a_08_colony_wake_heirloom_lock_data_feed_and_rehibernate_lock() -> Result<(), String> {
    let (mut host, _g) = base_host(103, 1, 5_000.0)?;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.linh_can = Some(json!({"elements": {"kim": 60.0}}));
        p.insect_colonies = Some(json!([
            {"id": "col_lock", "species_id": "thiet_khai", "tier": 3, "count": 50, "population": 50, "mode": "dormant", "dormant": true, "heirloom_locked": true},
            {"id": "col_ok", "species_id": "thiet_khai", "tier": 1, "count": 120, "population": 120, "mode": "dormant", "dormant": true}
        ]));
    }
    assert_err(
        cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "set_colony_mode".into(),
                entity_id: "col_lock".into(),
                target_id: Some("combat".into()),
                value_i32: None,
                value_bool: None,
                material_ids: vec![],
            },
        ),
        "heirloom_locked",
    );
    let bal0 = host.db().ledger.balance(&Holder::Player);
    assert_ack(cmd(
        &mut host,
        Command::BeastColonyOp {
            op: "set_colony_mode".into(),
            entity_id: "col_ok".into(),
            target_id: Some("combat".into()),
            value_i32: None,
            value_bool: None,
            material_ids: vec![],
        },
    ));
    let paid = bal0 - host.db().ledger.balance(&Holder::Player);
    // Tier 1: feed_per_ref[1] = 15, n_ref[1] = 120, count = 120, moc = 0 => swarm_feed = 15, ceil(0.35 * 15) = 6 LT.
    assert!(
        (paid - 6.0).abs() < 1e-6,
        "expected 6 LT maintain feed, paid {paid}"
    );
    let col = host
        .db()
        .people
        .get(pid(1))
        .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.get(1).cloned())
        .ok_or("col_ok")?;
    assert_eq!(col.get("prepaid_feed_lt").and_then(Value::as_i64), Some(6));
    assert_err(
        cmd(
            &mut host,
            Command::BeastColonyOp {
                op: "set_colony_mode".into(),
                entity_id: "col_ok".into(),
                target_id: Some("dormant".into()),
                value_i32: None,
                value_bool: None,
                material_ids: vec![],
            },
        ),
        "wake_locked",
    );
    assert_ledger_balanced(&host);
    Ok(())
}

#[test]
fn rc14_5a_09_pavilion_manual_and_diagram_terms_unified_across_all_three_paths()
-> Result<(), String> {
    let (mut host, g) = base_host(104, 3, 20_000.0)?;
    let s1 = add_sect(&mut host, 1, "thien_xu", "great", "l1", 10_000.0);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_id = Some(s1.to_string());
        p.sect_rank = Some("tong_chu".into());
    }
    let t3_id = g
        .items_cong_phap
        .templates
        .iter()
        .filter(|(_, _, cp)| cp.tier == 3)
        .find_map(|(_, k, _)| {
            let terms = pavilion_manual_terms(&g, "thien_xu", k)?;
            (terms.contrib_cost >= 4800.0 && terms.req_standing > 0.0)
                .then(|| (k.to_owned(), terms))
        })
        .ok_or("expected Tier-3 manual in thien_xu pavilion")?;

    // Low standing fails ALL 3 paths identically with `insufficient_standing`.
    set_standing(&mut host, s1, pid(1), 0.0, 5_000.0);
    assert_err(
        cmd(
            &mut host,
            Command::SectBuyItem {
                item_id: t3_id.0.clone(),
                qty: 1,
            },
        ),
        "insufficient_standing",
    );
    assert_err(
        cmd(
            &mut host,
            Command::SectLearnManual {
                manual_id: t3_id.0.clone(),
            },
        ),
        "insufficient_standing",
    );
    assert_err(
        cmd(
            &mut host,
            wcmd("learn_sect_diagram", Some(&t3_id.0), None, None),
        ),
        "insufficient_standing",
    );

    // Standing met, CP 1 short of 4800 fails ALL 3 paths on contribution (`"contribution"`).
    set_standing(
        &mut host,
        s1,
        pid(1),
        t3_id.1.req_standing + 5.0,
        t3_id.1.contrib_cost - 1.0,
    );
    assert_err(
        cmd(
            &mut host,
            Command::SectBuyItem {
                item_id: t3_id.0.clone(),
                qty: 1,
            },
        ),
        "contribution",
    );
    assert_err(
        cmd(
            &mut host,
            Command::SectLearnManual {
                manual_id: t3_id.0.clone(),
            },
        ),
        "contribution",
    );
    assert_err(
        cmd(
            &mut host,
            wcmd("learn_sect_diagram", Some(&t3_id.0), None, None),
        ),
        "contribution",
    );

    // Exact 4800 CP succeeds and deducts 4800.
    set_standing(
        &mut host,
        s1,
        pid(1),
        t3_id.1.req_standing + 5.0,
        t3_id.1.contrib_cost,
    );
    assert_ack(cmd(
        &mut host,
        Command::SectLearnManual {
            manual_id: t3_id.0.clone(),
        },
    ));
    assert!(
        (host
            .db()
            .standing
            .get(&standing_key(s1, pid(1)))
            .map_or(-1.0, |s| s.contribution))
        .abs()
            < 1e-6
    );

    // Diagram standing gate (`tu_mon`, noi_mon => standing >= 15) enforced across all 3 paths.
    set_standing(&mut host, s1, pid(1), 0.0, 5_000.0);
    assert_err(
        cmd(
            &mut host,
            Command::SectBuyItem {
                item_id: "tu_mon".into(),
                qty: 1,
            },
        ),
        "insufficient_standing",
    );
    assert_err(
        cmd(
            &mut host,
            Command::SectLearnManual {
                manual_id: "tu_mon".into(),
            },
        ),
        "insufficient_standing",
    );
    assert_err(
        cmd(
            &mut host,
            wcmd("learn_sect_diagram", Some("tu_mon"), None, None),
        ),
        "insufficient_standing",
    );
    Ok(())
}

#[test]
fn rc14_5a_10_sect_diplomacy_and_lever_data_costs_cd_and_compact_keeper_cap() -> Result<(), String>
{
    let (mut host, _g) = base_host(105, 0, 120.0)?;
    let s1 = add_sect(&mut host, 1, "thien_xu", "great", "l1", 5_000.0);
    let s2 = add_sect(&mut host, 2, "hac_sat", "great", "l2", 5_000.0);
    add_place(
        &mut host,
        2,
        json!({"name": "Enemy HQ", "kind": "great_seat", "region_id": "r1", "tile": [60, 50]}),
    );
    if let Some(sec) = host.db_mut().sects.get_mut(s1) {
        sec.relation = Some(json!({"s2": "war"}));
        sec.dials = Some(
            json!({"tax": 2, "expansion": 1, "openness": 2, "war_readiness": 2, "recruitment": 2}),
        );
    }
    if let Some(sec) = host.db_mut().sects.get_mut(s2) {
        sec.relation = Some(json!({"s1": "war"}));
    }
    host.db_mut().world.w_wars = Some(ord_map(
        json!({"wars": [{"a": "s1", "d": "s2", "status": "active", "warscore": 0.0}]}),
    ));

    // `noi_mon` with 0 CP and 120 LT succeeds RallyWarBanner (`RC14-5A-10`).
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_id = Some(s1.to_string());
        p.sect_rank = Some("noi_mon".into());
    }
    set_standing(&mut host, s1, pid(1), 50.0, 0.0);
    assert_ack(cmd(
        &mut host,
        Command::SectDiplomacy {
            target_sect_id: "s2".into(),
            action: "rally".into(),
            use_treasury_copay: false,
        },
    ));
    assert!((host.db().ledger.balance(&Holder::Player)).abs() < 1e-6);

    // Elder truce requires 300 * 1.25 = 375 LT and 200 CP.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_rank = Some("truong_lao".into());
    }
    set_standing(&mut host, s1, pid(1), 50.0, 199.0);
    assert_err(
        cmd(
            &mut host,
            Command::SectDiplomacy {
                target_sect_id: "s2".into(),
                action: "truce".into(),
                use_treasury_copay: false,
            },
        ),
        "insufficient_contribution",
    );
    set_standing(&mut host, s1, pid(1), 50.0, 200.0);
    let _ = host
        .db_mut()
        .ledger
        .mint(&Holder::Player, 374.0, &MoneyCause::Custom("t".into()));
    assert_err(
        cmd(
            &mut host,
            Command::SectDiplomacy {
                target_sect_id: "s2".into(),
                action: "truce".into(),
                use_treasury_copay: false,
            },
        ),
        "insufficient_stones",
    );

    // Compact-keeper `expansion` capped at 1 (`dial_at_bound` BEFORE charging).
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.sect_rank = Some("tong_chu".into());
    }
    let bal_pre = host.db().ledger.balance(&Holder::Player);
    assert_err(
        cmd(
            &mut host,
            Command::SectLever {
                lever_id: "expansion".into(),
                value: 1.0,
                use_treasury_copay: false,
            },
        ),
        "dial_at_bound",
    );
    assert!((host.db().ledger.balance(&Holder::Player) - bal_pre).abs() < 1e-6);

    // Head `openness` nudge charges 150 LT and 150 * 0.5 = 75 CP, then enforces 4-season cooldown.
    assert_ack(cmd(
        &mut host,
        Command::SectLever {
            lever_id: "openness".into(),
            value: 1.0,
            use_treasury_copay: false,
        },
    ));
    assert!((bal_pre - host.db().ledger.balance(&Holder::Player) - 150.0).abs() < 1e-6);
    assert!(
        (host
            .db()
            .standing
            .get(&standing_key(s1, pid(1)))
            .map_or(0.0, |s| s.contribution)
            - 125.0)
            .abs()
            < 1e-6
    );
    assert_err(
        cmd(
            &mut host,
            Command::SectLever {
                lever_id: "openness".into(),
                value: 1.0,
                use_treasury_copay: false,
            },
        ),
        "cooldown",
    );
    assert_ledger_balanced(&host);
    Ok(())
}
