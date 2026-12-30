//! Wave 5A `T-044`, `T-046`, and `T-047` Rust/Wire integration tests:
//! - `T-044`: `prov.coast` water unlock, `infra_usage` + `1.25x` overloaded surcharge,
//!   `public_access` tolls in `check_gp_access` / `compute_gp_use_fee` / `GreatProjectAction`,
//!   v1 `fund_building` perks, and authoritative `PlaceDetailView.resonance_pct`.
//! - `T-046`: Abode `slot_cap == grade + 1` everywhere (view + mutation guards), strict
//!   `own_monument_id` gate (`RC24-001`), and uncapped `g + 2` / `2x` scaling metadata +
//!   upfront costs for all 6 layer-1 works and all 12 Abode formations.
//! - `T-047`: `Replant` re-sows harvested plot's own `herb_id` (ignoring stale dropdowns),
//!   `Plant Plan` re-sows fallow plots after `Harvest All` (including saved `plant_plan`),
//!   and opt-in Herb Auto-Harvest & Replant Batching during `ClosedDoor` / `RetreatUntilRipe`.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, TurnVerb, WireRequest};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord, StandingRecord,
};
use sim_session::SimHost;
use sim_session::views::craft_abode::{build_abode_detail_with_data, build_place_detail_with_data};
use sim_session::views::world::build_province_detail_for_data;
use sim_session::worldgen::{WORLD_START_YEAR, WorldGenOptions, generate_world};
use sim_state::{Holder, MarketKey, MoneyCause, parse_prefixed_id};
use sim_world::provinces::buildings::init_building_config_from_gd;
use sim_world::provinces::cave_abode::{free_level, init_cave_abode_from_gd, price_mult, slots};
use sim_world::provinces::great_projects::{
    STANDING_INTACT, check_gp_access, compute_gp_use_fee, init_great_project_config_from_gd,
};

type TestRes<T = ()> = Result<T, String>;

fn data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("..")
        .join("..")
        .join("..")
        .join("assets")
        .join("data")
}

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        GameData::load(&FsAssetSource::new(data_dir(), None))
            .map(Arc::new)
            .map_err(|e| format!("GameData load failed: {e}"))
    })
    .clone()
}

fn fresh_host(seed: u64) -> TestRes<SimHost> {
    let gd = shared_gd()?;
    init_cave_abode_from_gd(&gd);
    init_building_config_from_gd(&gd);
    init_great_project_config_from_gd(&gd);
    let (session, db) = generate_world(&gd, seed, &WorldGenOptions::default())
        .map_err(|e| format!("generate_world failed: {e}"))?;
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let rng_state = session.rng_state.parse::<u64>().unwrap_or(seed);
    host.session_mut().clone_from(&session);
    host.install_world_state(WORLD_START_YEAR, 0, seed, rng_state, db, false);
    clear_pending_modals(&mut host);
    Ok(host)
}

fn dispatch_cmd_locale(host: &mut SimHost, command: Command, locale: &str) -> TestRes<Reply> {
    let req = WireRequest::Command {
        command,
        locale: Some(locale.to_owned()),
    };
    let bytes = serde_json::to_vec(&req).map_err(|e| format!("encode cmd: {e}"))?;
    serde_json::from_slice(&host.post(&bytes)).map_err(|e| format!("decode reply: {e}"))
}

fn dispatch_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    dispatch_cmd_locale(host, command, "en")
}

/// Builds a minimal isolated cave-abode host (zero background NPC/storyteller interference)
/// for deterministic multi-season retreat & herb-batching tests (`T-R5-P1-01..04`).
fn fresh_minimal_abode_host(seed: u64, grade: i64) -> TestRes<(SimHost, PersonId, PlaceId)> {
    let gd = shared_gd()?;
    init_cave_abode_from_gd(&gd);
    init_building_config_from_gd(&gd);
    init_great_project_config_from_gd(&gd);
    let mut host = SimHost::new(seed);
    host.attach_game_data(gd);
    let nz = std::num::NonZeroU32::MIN;
    let reg: sim_data::RegionRecord =
        serde_json::from_str(r#"{"id":"r1","name":"Thanh Châu","continent_id":1}"#)
            .map_err(|e| format!("reg: {e}"))?;
    host.db_mut()
        .regions
        .insert_with_id(sim_core::RegionId::new(nz), reg);
    let home_lid = PlaceId::new(nz);
    let pl: sim_data::PlaceRecord = serde_json::from_value(json!({
        "id": "l1",
        "name": "Thanh Vân Động",
        "region_id": "r1",
        "kind": "abode",
        "density": 1.5,
        "temp_c": 20.0,
        "rain_mm": 1200.0,
        "market": true,
        "tile": [10, 10],
        "qi": {
            "land_density": 1.5,
            "shares": {"kim": 20.0, "moc": 25.0, "thuy": 20.0, "hoa": 20.0, "tho": 15.0},
            "abode": {
                "owner": "p1",
                "grade": grade,
                "unpaid": 0,
                "pending": 0,
                "state": "open",
                "order": [],
                "dormant": []
            }
        }
    }))
    .map_err(|e| format!("place: {e}"))?;
    host.db_mut().places.insert_with_id(home_lid, pl);
    let pid = PersonId::new(nz);
    let p1: sim_data::PersonRecord = serde_json::from_value(json!({
        "id": "p1",
        "name": "Trần An",
        "alive": true,
        "is_player": true,
        "realm_index": 1,
        "level": 5,
        "level_peak": 5,
        "age": 28.0,
        "vitality": 1.0,
        "location_id": "l1",
        "home_id": "l1",
        "abode_grade": grade,
        "abode_unpaid": 0,
        "tam_ma": 0.0,
        "thien_phu": {"ngo_tinh": 65, "can_cot": 65, "than_hon": 65, "khi_van": 60, "dao_tam": 65, "mi_luc": 60, "nghi_luc": 60},
        "linh_can": {"elements": {"moc": 60, "hoa": 60}, "variants": {}, "road": {}}
    }))
    .map_err(|e| format!("person: {e}"))?;
    host.db_mut().upsert_person(pid, p1);
    let mut mk_fields = OrdMap::new();
    mk_fields.insert("regions".to_owned(), json!(["r1"]));
    host.db_mut().markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mk_fields,
        },
    );
    host.db_mut().ledger.set_player_id_raw(Some(pid));
    host.db_mut().ledger.seed_balance(&Holder::Player, 25_000.0);
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    host.db_mut().ledger.begin_season(&[pid], &[]);
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut()
        .knowledge
        .insert("places".to_owned(), json!(["l1"]));
    host.db_mut().rebuild_indices();
    Ok((host, pid, home_lid))
}

fn assert_ack(reply: &Reply, ctx: &str) -> TestRes<String> {
    match reply {
        Reply::ActionAck { message, .. } => Ok(message.clone()),
        other => Err(format!("{ctx}: expected ActionAck, got {other:?}")),
    }
}

fn assert_err_code(reply: &Reply, expected: &str, ctx: &str) -> TestRes {
    match reply {
        Reply::Error { error } if error.code == expected => Ok(()),
        other => Err(format!("{ctx}: expected Error({expected}), got {other:?}")),
    }
}

fn player_id(host: &SimHost) -> TestRes<PersonId> {
    host.session()
        .player_id
        .parse::<PersonId>()
        .map_err(|e| format!("bad player_id: {e}"))
}

fn set_player_purse(host: &mut SimHost, target: f64) {
    let cur = host.db().ledger.balance(&Holder::Player);
    if target > cur {
        let _ = host.db_mut().ledger.mint(
            &Holder::Player,
            (target - cur).round(),
            &MoneyCause::Custom("t044_seed".to_owned()),
        );
    } else if cur > target {
        let _ = host.db_mut().ledger.burn(
            &Holder::Player,
            (cur - target).round(),
            &MoneyCause::Custom("t044_trim".to_owned()),
        );
    }
}

fn clear_pending_modals(host: &mut SimHost) {
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_mercy = Value::Null;
    host.session_mut().pending_perk_offer.clear();
    host.session_mut().pending_way_glimpse = Value::Null;
    host.session_mut().pending_tribulation_reward = Value::Null;
}

fn assert_ledger_conserved(host: &SimHost, ctx: &str) -> TestRes {
    let gap = host.db().ledger_gap().abs();
    if gap >= 1e-5 {
        return Err(format!("{ctx}: Formula H ledger gap {gap} >= 1e-5"));
    }
    Ok(())
}

fn add_owned_item(host: &mut SimHost, mut rec: ItemRecord) -> TestRes<ItemId> {
    let raw = host.db_mut().alloc_id("items");
    let iid = ItemId::from_u32(raw).ok_or("alloc item id failed")?;
    rec.id = iid.to_string();
    host.db_mut().upsert_item(iid, rec);
    Ok(iid)
}

fn setup_cave_abode_home(
    host: &mut SimHost,
    pid: PersonId,
    grade: i64,
    density: f64,
) -> TestRes<(String, PlaceId)> {
    let home_str = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone().or_else(|| p.location_id.clone()))
        .ok_or("no player home")?;
    let home_lid = parse_prefixed_id::<PlaceId>("l", &home_str).ok_or("bad home place id")?;
    let pid_str = pid.to_string();
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(home_str.clone());
        p.location_id = Some(home_str.clone());
        p.abode_grade = Some(grade);
        p.abode_slot = None;
        p.abode_unpaid = Some(0);
        p.formations = None;
        p.extras.shift_remove("abode_works");
        p.extras.shift_remove("abode_work_levels");
        p.extras.shift_remove("dormant_works");
        p.extras.shift_remove("residence_grade");
        p.extras.shift_remove("herb_plots");
        p.extras.shift_remove("plant_plan");
        p.extras.shift_remove("last_retreat_herb_batch");
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("abode".to_owned());
        pl.density = Some(density);
        pl.temp_c = Some(20.0);
        pl.rain_mm = Some(1200.0);
        pl.market = Some(true);
        pl.qi = Some(json!({
            "land_density": density,
            "shares": {"kim": 20.0, "moc": 25.0, "thuy": 20.0, "hoa": 20.0, "tho": 15.0},
            "abode": {
                "owner": pid_str,
                "grade": grade,
                "unpaid": 0,
                "pending": 0,
                "state": "open",
                "order": [],
                "dormant": [],
            }
        }));
    }
    // Remove any pre-existing planted herbs owned by player so tests start clean.
    let existing_herbs: Vec<ItemId> = host
        .db()
        .items_by_owner(&pid_str)
        .iter()
        .copied()
        .filter(|&iid| {
            host.db()
                .items
                .get(iid)
                .is_some_and(|it| it.kind.as_deref() == Some("herb") && it.plot.is_some())
        })
        .collect();
    for iid in existing_herbs {
        let _ = host.db_mut().remove_item(iid);
    }
    host.db_mut().rebuild_indices();
    Ok((home_str, home_lid))
}

#[test]
fn t044_province_coast_infra_usage_overloaded_surcharge_and_fund_perks() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(4401)?;
    let pid = player_id(&host)?;
    set_player_purse(&mut host, 50_000.0);

    // Pick a real sect & province so controlling holder & region exist cleanly.
    let (sid, sid_str) = host
        .db()
        .sects
        .iter()
        .find(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
        .map(|(id, s)| (id, s.id.clone()))
        .ok_or("no active sect in generated world")?;
    let (vid, prov_id_str, seat_str) = host
        .db()
        .provinces
        .iter()
        .find_map(|(id, pr)| Some((id, pr.id.clone(), pr.seat_place.clone()?)))
        .ok_or("no province with seat")?;
    let seat_lid = parse_prefixed_id::<PlaceId>("l", &seat_str).ok_or("bad seat id")?;

    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_id = Some(sid_str.clone());
        p.sect_rank = Some("noi_mon".to_owned());
        p.location_id = Some(seat_str.clone());
    }
    if let Some(pl) = host.db_mut().places.get_mut(seat_lid) {
        pl.holder = Some(Value::String(sid_str.clone()));
        pl.sect_id = Some(sid_str.clone());
    }
    host.db_mut().standing.insert(
        format!("{sid_str}:{pid}"),
        StandingRecord {
            id: format!("{sid_str}:{pid}"),
            sect: sid_str.clone(),
            person: pid.to_string(),
            standing: 0.0,
            contribution: 0.0,
            extras: OrdMap::new(),
        },
    );

    // 1. Landlocked province without river or coast: `is_coastal == false`, `landing` blocked.
    if let Some(pr) = host.db_mut().provinces.get_mut(vid) {
        pr.river_tiles = Some(0);
        pr.coast = Some(Value::Bool(false));
        pr.extras.shift_remove("coastal");
        pr.extras.shift_remove("coast_tiles");
        pr.infra = Some(10.0);
        pr.usage = Some(json!(4.0));
        pr.buildings = Some(json!({}));
    }
    let view_dry = build_province_detail_for_data(
        &prov_id_str,
        Some(host.session()),
        false,
        host.db(),
        Some(&gd),
    )
    .ok_or("missing province detail")?;
    assert!(!view_dry.is_coastal);
    assert!(!view_dry.infra_overloaded);
    assert_eq!(view_dry.infra_surcharge_mult, 1.0);
    let landing_dry = view_dry
        .buildable_kinds
        .iter()
        .find(|b| b.id == "landing")
        .ok_or("landing missing from buildable_kinds")?;
    assert!(
        !landing_dry.prereq_met,
        "dry province must not unlock landing"
    );
    let base_landing_cost = landing_dry.cost_lt;

    let rep_dry = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "fund_building".to_owned(),
            place_id: Some(prov_id_str.clone()),
            work_id: Some("landing".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    )?;
    assert_err_code(&rep_dry, "missing_prereq", "dry province landing fund")?;

    // 2. Set typed `prov.coast` (numeric `2`) and overload infrastructure (`infra_usage > infra`).
    if let Some(pr) = host.db_mut().provinces.get_mut(vid) {
        pr.coast = Some(json!(2));
        pr.infra = Some(2.0);
        pr.usage = Some(json!(5.5));
        pr.buildings = Some(json!({
            "road": { "kind": "road", "level": 3, "infra": 1.0, "state": "active" },
            "granary": { "kind": "granary", "level": 2, "infra": 1.0, "state": "active" }
        }));
    }
    let view_over = build_province_detail_for_data(
        &prov_id_str,
        Some(host.session()),
        false,
        host.db(),
        Some(&gd),
    )
    .ok_or("missing overloaded province detail")?;
    assert!(view_over.is_coastal);
    assert!(
        view_over.infra_usage > view_over.infra,
        "infra_usage ({}) must exceed infra ({})",
        view_over.infra_usage,
        view_over.infra
    );
    assert!(view_over.infra_overloaded);
    assert_eq!(view_over.infra_surcharge_mult, 1.25);
    let landing_over = view_over
        .buildable_kinds
        .iter()
        .find(|b| b.id == "landing")
        .ok_or("landing missing in coastal view")?;
    assert!(
        landing_over.prereq_met,
        "prov.coast must unlock water prereq"
    );
    assert_eq!(
        landing_over.cost_lt,
        (base_landing_cost * 1.25).round(),
        "overloaded province must apply 1.25x surcharge in view"
    );

    // 3. Fund `landing`: verify 1.25x cost charged, v1 perks (`0.25` contrib_per_cash, `3.0` standing),
    //    `funded_by_player` stamp, `player_fund_building` chronicle event, and Formula H conservation.
    let purse_before = host.db().ledger.balance(&Holder::Player);
    let events_before = host.db().events.len();
    let rep_fund = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "fund_building".to_owned(),
            place_id: Some(prov_id_str.clone()),
            work_id: Some("landing".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    )?;
    assert_ack(&rep_fund, "coastal overloaded landing fund")?;
    let sect_eco = sim_world::sects::economy::sect_economy_config_current();
    let landing_track = gd
        .province_buildings
        .kinds
        .get("landing")
        .and_then(|k| k.get("track"))
        .and_then(sim_data::DataVal::as_str)
        .unwrap_or("trade");
    let free = i64::from(sim_world::sects::works::free_level(
        &sect_eco,
        host.db(),
        sid,
        landing_track,
    ));
    let expected_cost =
        (sim_world::provinces::buildings::building_cost_with_free("landing", 1, free).max(50.0)
            * 1.25)
            .round();
    let purse_after = host.db().ledger.balance(&Holder::Player);
    assert!(
        ((purse_before - purse_after) - expected_cost).abs() < 1e-6,
        "expected surcharge cost {expected_cost}, paid {}",
        purse_before - purse_after
    );

    let st = host
        .db()
        .standing
        .get(&format!("{sid_str}:{pid}"))
        .ok_or("standing record missing")?;
    let expected_contrib = (expected_cost * 0.25).round().max(1.0);
    assert!(
        (st.contribution - expected_contrib).abs() < 1e-6,
        "expected contribution {expected_contrib} (0.25/LT), got {}",
        st.contribution
    );
    assert!(
        (st.standing - 3.0).abs() < 1e-6,
        "expected standing +3.0 (standing_events.mission), got {}",
        st.standing
    );

    let bmap = host
        .db()
        .provinces
        .get(vid)
        .and_then(|pr| pr.buildings.as_ref()?.as_object())
        .ok_or("buildings map missing")?;
    assert_eq!(
        bmap.get("landing")
            .and_then(|v| v.get("funded_by_player"))
            .and_then(Value::as_str),
        Some(pid.to_string().as_str())
    );
    assert!(host.db().events.len() > events_before);
    assert!(
        host.db()
            .events
            .iter()
            .any(|(_, ev)| ev.event_type.as_deref() == Some("player_fund_building")),
        "player_fund_building event must be logged"
    );
    assert_ledger_conserved(&host, "t044_fund_building")?;
    let _ = sid;
    Ok(())
}

#[test]
fn t044_great_project_public_access_tolls_and_place_resonance_pct() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(4402)?;
    let pid = player_id(&host)?;
    set_player_purse(&mut host, 25_000.0);

    // Pick a different living NPC as personal GP owner so player is a non-owner visitor.
    let (owner_pid, owner_str) = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&id| id != pid && host.db().people.get(id).is_some_and(|p| !p.is_beast))
        .map(|id| (id, id.to_string()))
        .ok_or("no NPC owner found")?;
    let (vid, prov_id_str, site_str) = host
        .db()
        .provinces
        .iter()
        .find_map(|(id, pr)| Some((id, pr.id.clone(), pr.seat_place.clone()?)))
        .ok_or("no province with seat")?;
    let site_lid = parse_prefixed_id::<PlaceId>("l", &site_str).ok_or("bad site id")?;
    if let Some(pl) = host.db_mut().places.get_mut(site_lid) {
        pl.sect_id = None;
        pl.holder = None;
        pl.hidden = Some(false);
    }

    // 1. Own-ground monument defaults private (`public_access: false`).
    let mut gp_extras = OrdMap::new();
    gp_extras.insert("public_access".to_owned(), Value::Bool(false));
    host.db_mut().great_projects.insert(
        site_str.clone(),
        GreatProjectRecord {
            id: site_str.clone(),
            place_id: site_str.clone(),
            province_id: prov_id_str.clone(),
            continent_id: 0,
            kind: "tu_linh_dai_tran".to_owned(),
            stage: 5,
            standing_state: STANDING_INTACT.to_owned(),
            work_phase: "completed".to_owned(),
            work_mode: "stage".to_owned(),
            owner_player_id: Some(owner_str.clone()),
            extras: gp_extras,
            ..Default::default()
        },
    );
    let rec_closed = host
        .db()
        .great_projects
        .get(&site_str)
        .ok_or("gp missing")?;
    assert_eq!(
        check_gp_access(host.db(), rec_closed, pid),
        Err("not_owner")
    );
    let rep_closed = dispatch_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: site_str.clone(),
            action: "toggle_great_project_access".to_owned(),
            amount_lt: 1.0,
        },
    )?;
    assert_err_code(
        &rep_closed,
        "not_owner",
        "closed own-ground GP visitor pass",
    )?;

    // 2. Open `public_access = true`: visitor access succeeds and charges realm-scaled toll via ledger.
    if let Some(rec) = host.db_mut().great_projects.get_mut(&site_str) {
        rec.extras
            .insert("public_access".to_owned(), Value::Bool(true));
        rec.extras
            .insert("access_open".to_owned(), Value::Bool(true));
    }
    let rec_open = host
        .db()
        .great_projects
        .get(&site_str)
        .ok_or("gp missing")?;
    assert_eq!(check_gp_access(host.db(), rec_open, pid), Ok(()));
    let expected_fee = compute_gp_use_fee(host.db(), Some(&gd), rec_open, pid) as f64;
    assert!(
        expected_fee > 0.0,
        "open own-ground GP must compute a positive public_access toll"
    );
    let prov_view = build_province_detail_for_data(
        &prov_id_str,
        Some(host.session()),
        false,
        host.db(),
        Some(&gd),
    )
    .ok_or("province detail missing")?;
    let gp_dto = prov_view
        .great_projects
        .iter()
        .find(|g| g.id == site_str)
        .ok_or("gp summary missing")?;
    assert!(gp_dto.public_access);
    assert_eq!(gp_dto.access_fee_lt, Some(expected_fee));

    let player_before = host.db().ledger.balance(&Holder::Player);
    let owner_before = host.db().ledger.balance(&Holder::Npc(owner_pid));
    let rep_open = dispatch_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: site_str.clone(),
            action: "toggle_great_project_access".to_owned(),
            amount_lt: 1.0,
        },
    )?;
    assert_ack(&rep_open, "open GP visitor pass toll")?;
    let player_after = host.db().ledger.balance(&Holder::Player);
    let owner_after = host.db().ledger.balance(&Holder::Npc(owner_pid));
    assert!(((player_before - player_after) - expected_fee).abs() < 1e-6);
    assert!(((owner_after - owner_before) - expected_fee).abs() < 1e-6);
    assert_ledger_conserved(&host, "t044_gp_access_toll")?;

    // 3. Authoritative `PlaceDetailView.resonance_pct`: matches element affinity, None in Observer.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.linh_can = Some(json!({
            "elements": { "hoa": 95.0 },
            "variants": {},
            "road": {}
        }));
    }
    let place_ids: Vec<(PlaceId, String)> = host
        .db()
        .places
        .iter()
        .filter(|(_, pl)| pl.hidden != Some(true))
        .take(2)
        .map(|(lid, pl)| (lid, pl.id.clone()))
        .collect();
    if place_ids.len() < 2 {
        return Err("expected at least 2 visible places".to_owned());
    }
    let (fire_lid, fire_id) = place_ids[0].clone();
    let (water_lid, water_id) = place_ids[1].clone();
    if let Some(pl) = host.db_mut().places.get_mut(fire_lid) {
        pl.qi = Some(json!({
            "land_density": 1.2,
            "shares": { "kim": 5.0, "moc": 5.0, "thuy": 5.0, "hoa": 80.0, "tho": 5.0 }
        }));
    }
    if let Some(pl) = host.db_mut().places.get_mut(water_lid) {
        pl.qi = Some(json!({
            "land_density": 1.2,
            "shares": { "kim": 5.0, "moc": 5.0, "thuy": 80.0, "hoa": 0.0, "tho": 10.0 }
        }));
    }
    let fire_view =
        build_place_detail_with_data(&fire_id, Some(host.session()), false, host.db(), Some(&gd))
            .ok_or("fire place detail missing")?;
    let water_view =
        build_place_detail_with_data(&water_id, Some(host.session()), false, host.db(), Some(&gd))
            .ok_or("water place detail missing")?;
    let fire_res = fire_view
        .resonance_pct
        .ok_or("mortal resonance_pct must be Some")?;
    let water_res = water_view
        .resonance_pct
        .ok_or("mortal resonance_pct must be Some")?;
    assert!((0.0..=100.0).contains(&fire_res));
    assert!((0.0..=100.0).contains(&water_res));
    assert!(
        fire_res > water_res,
        "fire root must resonate higher on fire land ({fire_res}) than water land ({water_res})"
    );
    let obs_view =
        build_place_detail_with_data(&fire_id, Some(host.session()), true, host.db(), Some(&gd))
            .ok_or("observer place detail missing")?;
    assert_eq!(
        obs_view.resonance_pct, None,
        "Observer mode must emit resonance_pct = None"
    );
    let _ = vid;
    Ok(())
}

#[test]
fn t046_abode_slot_cap_monument_gate_and_12_formations_scaling() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(4601)?;
    let pid = player_id(&host)?;
    set_player_purse(&mut host, 500_000.0);
    let (home_str, home_lid) = setup_cave_abode_home(&mut host, pid, 1, 2.0)?;

    // 1. Verify `slot_cap == grade + 1` across grades 1..=5 in view AND `cave_abode::slots`.
    for g in 1..=5_i64 {
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.abode_grade = Some(g);
        }
        if let Some(pl) = host.db_mut().places.get_mut(home_lid)
            && let Some(ab) = pl
                .qi
                .as_mut()
                .and_then(|q| q.get_mut("abode")?.as_object_mut())
        {
            ab.insert("grade".to_owned(), json!(g));
        }
        let view = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
        assert_eq!(view.slot_cap, (g + 1) as u32, "grade {g} slot_cap");
        assert_eq!(slots(g), g + 1, "cave_abode::slots({g})");
        assert_eq!(view.free_work_level, (g + 2) as i32);
        assert_eq!(view.grade_surcharge, 2.0);
    }

    // 2. Verify mutation guard enforces `grade + 1` slots (grade 1 => 2 slots max).
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = Some(1);
        p.season_time_used = Some(0.0);
        p.skills.get_or_insert_with(OrdMap::new).insert(
            "tran_phap".to_owned(),
            sim_data::SkillEntryRecord { level: 5, xp: 0.0 },
        );
    }
    host.session_mut().season_time_used = 0.0;
    if let Some(pl) = host.db_mut().places.get_mut(home_lid)
        && let Some(ab) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("abode")?.as_object_mut())
    {
        ab.insert("grade".to_owned(), json!(1));
    }
    // Give plenty of rarity-3 materials so formations build cleanly.
    add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some(pid.to_string()),
            kind: Some("material".to_owned()),
            template_id: Some("tinh_thiet".to_owned()),
            name: Some("Tinh Thiết".to_owned()),
            rarity: Some(3),
            qty: Some(40.0),
            value: Some(20.0),
            ..Default::default()
        },
    )?;
    for fid in ["tu_linh", "thanh_moc"] {
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.season_time_used = Some(0.0);
        }
        host.session_mut().season_time_used = 0.0;
        let rep = dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "formation_build".to_owned(),
                place_id: None,
                work_id: Some(fid.to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?;
        assert_ack(&rep, &format!("build formation {fid} within grade-1 cap"))?;
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let rep_overflow = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "formation_build".to_owned(),
            place_id: None,
            work_id: Some("ho_son".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    )?;
    assert_err_code(
        &rep_overflow,
        "abode_slots_full",
        "3rd formation on grade-1 abode",
    )?;

    // 3. Verify all 6 layer-1 works + all 12 formations + uncapped g+2 / 2x surcharge metadata.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        // Set `tu_linh` to level 3 on a grade-1 abode (`free_level = 3`): next level 4 => 2^1 = 2x!
        p.formations = Some(json!({ "tu_linh": 3, "thanh_moc": 4 }));
    }
    let view_loaded = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    let view_fallback = build_abode_detail_with_data(host.session(), host.db(), None);
    for (label, v) in [("loaded", &view_loaded), ("fallback", &view_fallback)] {
        assert_eq!(v.slots_used, 2, "{label}: 2 active formations");
        assert_eq!(v.slot_cap, 2, "{label}: grade 1 slot_cap");
        let forms: Vec<_> = v
            .works
            .iter()
            .filter(|w| w.category == "formation")
            .collect();
        assert_eq!(
            forms.len(),
            12,
            "{label}: must expose all 12 Abode formations"
        );
        let l1_works: Vec<_> = v
            .works
            .iter()
            .filter(|w| w.category != "formation")
            .collect();
        assert_eq!(
            l1_works.len(),
            6,
            "{label}: must expose all 6 layer-1 works"
        );
        for w in &v.works {
            let next_lv = i64::from(w.level) + 1;
            let expected_mult = price_mult(1, next_lv);
            assert_eq!(w.free_level, free_level(1) as i32, "{label} {}", w.work_id);
            assert_eq!(w.surcharge_mult, expected_mult, "{label} {}", w.work_id);
            assert!(w.uncapped, "{label} {}", w.work_id);
            assert!(w.base_cost_lt > 0.0, "{label} {}", w.work_id);
            assert!(w.seasons_needed >= 1, "{label} {}", w.work_id);
        }
        let tu = forms
            .iter()
            .find(|w| w.work_id == "tu_linh")
            .ok_or("tu_linh missing")?;
        assert_eq!(
            tu.surcharge_mult, 2.0,
            "{label}: level 3->4 on grade 1 is 2x"
        );
        let tm = forms
            .iter()
            .find(|w| w.work_id == "thanh_moc")
            .ok_or("thanh_moc missing")?;
        assert_eq!(
            tm.surcharge_mult, 4.0,
            "{label}: level 4->5 on grade 1 is 4x"
        );
    }

    // 4. RC24-001 Monument Gate: `array_level = 3` MUST NOT imply `own_monument_id`!
    assert_eq!(view_loaded.array_level, 3);
    assert_eq!(view_loaded.own_monument_id, None);
    assert!(!view_loaded.has_own_monument);
    assert_eq!(view_loaded.own_monument_stage, 0);
    assert!(!view_loaded.can_commission_monument);

    // Rented residence cannot commission personal monument even at grade 4.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = Some(4);
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("town".to_owned());
        if let Some(ab) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("abode")?.as_object_mut())
        {
            ab.insert("grade".to_owned(), json!(4));
        }
    }
    let rep_town = dispatch_cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "commission_own_great_project".to_owned(),
            target_id: Some(home_str.clone()),
            aux_id: Some("tu_linh_dai_tran".to_owned()),
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert_err_code(
        &rep_town,
        "abode_requirements_not_met",
        "town residence commission",
    )?;

    // Real cave abode grade 4 with density >= 1.5 can commission once; duplicate is refused.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.kind = Some("abode".to_owned());
    }
    let view_ready = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(view_ready.can_commission_monument);
    let rep_comm = dispatch_cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "commission_own_great_project".to_owned(),
            target_id: Some(home_str.clone()),
            aux_id: Some("tu_linh_dai_tran".to_owned()),
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert_ack(&rep_comm, "commission personal monument")?;
    let view_after = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert_eq!(
        view_after.own_monument_id.as_deref(),
        Some(home_str.as_str())
    );
    assert!(view_after.has_own_monument);
    assert!(!view_after.can_commission_monument);

    let rep_dup = dispatch_cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "commission_own_great_project".to_owned(),
            target_id: Some(home_str),
            aux_id: Some("dan_lo".to_owned()),
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert_err_code(&rep_dup, "project_exists", "duplicate monument commission")?;
    assert_ledger_conserved(&host, "t046_monument")?;
    Ok(())
}

#[test]
fn t047_replant_own_herb_plant_plan_after_harvest_all_and_auto_batching() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(4701)?;
    let pid = player_id(&host)?;
    set_player_purse(&mut host, 25_000.0);
    let (home_str, home_lid) = setup_cave_abode_home(&mut host, pid, 2, 1.5)?;
    let reg_id = host
        .db()
        .places
        .get(home_lid)
        .and_then(|pl| pl.region_id.clone())
        .unwrap_or_else(|| "r1".to_owned());
    // Ensure a local market pool exists so seed purchases conserve LT cleanly.
    let mk_id = "mk:s_t047".to_owned();
    let mut mk_fields = OrdMap::new();
    mk_fields.insert("regions".to_owned(), json!([reg_id]));
    host.db_mut().markets.insert(
        mk_id,
        MarketRecord {
            id: "mk:s_t047".to_owned(),
            fields: mk_fields,
        },
    );
    host.db_mut()
        .ledger
        .seed_balance(&Holder::Pool(MarketKey("s_t047".to_owned())), 5_000.0);

    // Find low-rarity herbs whose ideal climate (0..100 scale) matches this balanced temperate home.
    let plantable_herbs: Vec<String> = gd
        .items_herbs
        .herbs
        .iter()
        .filter(|(_, _, hd)| {
            hd.rarity <= 2
                && hd.seed_price > 0.0
                && (50.0 - hd.temp_ideal).abs() <= hd.temp_tol
                && (55.0 - hd.rain_ideal).abs() <= hd.rain_tol
        })
        .map(|(_, k, _)| k.to_owned())
        .collect();
    if plantable_herbs.len() < 2 {
        return Err(format!(
            "need at least 2 plantable herbs, got {:?}",
            plantable_herbs
        ));
    }
    let alt_herb = plantable_herbs
        .iter()
        .find(|h| h.as_str() != "ngung_khi_thao")
        .cloned()
        .ok_or("no non-default plantable herb")?;
    let stale_other = plantable_herbs
        .iter()
        .find(|h| *h != &alt_herb)
        .cloned()
        .ok_or("no distinct second herb")?;

    // 1. Replant fix: plant `alt_herb` in plot 0, mature it, invoke `harvest_and_replant` passing
    //    a WRONG/stale `herb_id = Some(stale_other)` -> must harvest `alt_herb` and re-sow `alt_herb`!
    add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some(pid.to_string()),
            kind: Some("herb".to_owned()),
            template_id: Some(alt_herb.clone()),
            name: Some(alt_herb.clone()),
            qty: Some(1.0),
            age: Some(25.0),
            plot: Some(json!(0)),
            ..Default::default()
        },
    )?;
    host.db_mut().rebuild_indices();
    let rep_replant = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "harvest_and_replant".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: Some(stale_other.clone()),
            plot_index: Some(0),
            seasons: None,
        },
    )?;
    assert_ack(&rep_replant, "harvest_and_replant own herb")?;
    let view_replant = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert_eq!(
        view_replant.plots[0].herb_id.as_deref(),
        Some(alt_herb.as_str()),
        "Replant must re-sow the harvested plot's own herb_id, not stale '{stale_other}'"
    );
    assert!(
        !view_replant.plots[0].ripe,
        "replanted plot should start fresh at age 0"
    );

    // 2. Harvest All -> Plant Plan re-sows every fallow plot (both explicit plan and saved plan).
    //    Use early-game `tu_khi_dan` (requires moc value 4 = 2x `ngung_khi_thao`, 1-year cycle).
    let plan_recipe_id = "tu_khi_dan".to_owned();

    // Mature plot 0 + add a ripe legacy `herb_plots` slot 1, then Harvest All.
    for &iid in host.db().items_by_owner(&pid.to_string()).to_vec().iter() {
        if let Some(it) = host.db_mut().items.get_mut(iid)
            && it.kind.as_deref() == Some("herb")
            && it.plot.is_some()
        {
            it.age = Some(25.0);
        }
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras.insert(
            "herb_plots".to_owned(),
            json!([
                Value::Null,
                { "herb_id": stale_other, "age": 20.0, "mature_age": 4.0 }
            ]),
        );
    }
    let rep_harv_all = dispatch_cmd(
        &mut host,
        Command::CraftAction {
            action: "harvest".to_owned(),
            recipe_id: "all".to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    )?;
    assert_ack(&rep_harv_all, "Harvest All (item + legacy plots)")?;
    let view_fallow = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        view_fallow.plots.iter().all(|pl| pl.herb_id.is_none()),
        "Harvest All must leave all plots fallow before Plant Plan"
    );

    let rep_plan = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "apply_plant_plan".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: Some(plan_recipe_id.clone()),
            plot_index: None,
            seasons: None,
        },
    )?;
    assert_ack(&rep_plan, "Plant Plan after Harvest All")?;
    let view_sown = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        !view_sown.plots.is_empty() && view_sown.plots.iter().all(|pl| pl.herb_id.is_some()),
        "Plant Plan must re-sow all fallow plots after Harvest All"
    );
    assert_eq!(
        view_sown.active_plant_plan.as_deref(),
        Some(plan_recipe_id.as_str())
    );

    // Mature all, Harvest All again, then call `apply_plant_plan` with `herb_id: None` (saved plan).
    for &iid in host.db().items_by_owner(&pid.to_string()).to_vec().iter() {
        if let Some(it) = host.db_mut().items.get_mut(iid)
            && it.kind.as_deref() == Some("herb")
            && it.plot.is_some()
        {
            it.age = Some(25.0);
        }
    }
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::CraftAction {
                action: "harvest".to_owned(),
                recipe_id: "all".to_owned(),
                qty: 1,
                target_item_id: None,
                herb_picks: None,
            },
        )?,
        "2nd Harvest All",
    )?;
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "apply_plant_plan".to_owned(),
                place_id: None,
                work_id: None,
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "Plant Plan reusing saved plant_plan",
    )?;
    let view_resown = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        view_resown.plots.iter().all(|pl| pl.herb_id.is_some()),
        "Saved Plant Plan must re-sow all fallow plots"
    );

    // 3. Opt-in Herb Auto-Harvest & Replant Batching during ClosedDoor & RetreatUntilRipe.
    assert!(
        !view_resown.auto_harvest_replant,
        "auto_harvest_replant must default to false"
    );
    // Clear harvested herbs from inventory so we can measure fresh batching accurately.
    let inv_herbs: Vec<ItemId> = host
        .db()
        .items_by_owner(&pid.to_string())
        .iter()
        .copied()
        .filter(|&iid| {
            host.db()
                .items
                .get(iid)
                .is_some_and(|it| it.kind.as_deref() == Some("herb") && it.plot.is_none())
        })
        .collect();
    for iid in inv_herbs {
        let _ = host.db_mut().remove_item(iid);
    }
    // Set planted herbs almost ripe so they ripen within 1-2 seasons of retreat.
    for &iid in host.db().items_by_owner(&pid.to_string()).to_vec().iter() {
        if let Some(it) = host.db_mut().items.get_mut(iid)
            && it.kind.as_deref() == Some("herb")
            && it.plot.is_some()
        {
            let tpl = it.template_id.clone().unwrap_or_default();
            let mat = gd
                .items_herbs
                .herbs
                .get_by_key(&tpl)
                .map_or(1.0, |h| h.mature_years);
            it.age = Some((mat - 0.1).max(0.0));
        }
    }
    host.db_mut().rebuild_indices();

    // Use default wake prefs (empty map => `ripe_herb` defaults ON, proving auto-batch suppresses it!).
    host.session_mut().retreat_wake_prefs.clear();

    // Opt-in ON!
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "set_auto_harvest_replant".to_owned(),
                place_id: None,
                work_id: Some("true".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "enable auto_harvest_replant",
    )?;
    let view_opt = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(view_opt.auto_harvest_replant);

    // Run `RetreatUntilRipe` for `plan_recipe_id`: should auto-harvest, auto-replant, and halt with `herb_batch_ready`!
    clear_pending_modals(&mut host);
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let rep_retreat = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 12,
            target_id: Some(plan_recipe_id.clone()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    match &rep_retreat {
        Reply::SeasonReport { turn_receipt, .. } => {
            let sr = turn_receipt
                .as_ref()
                .map(|vr| vr.stop_reason.as_str())
                .unwrap_or("");
            assert_eq!(
                sr, "herb_batch_ready",
                "expected strict herb_batch_ready stop_reason, got '{sr}'"
            );
        }
        other => return Err(format!("expected SeasonReport, got {other:?}")),
    }
    let view_batched = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        view_batched.last_auto_harvested >= 1,
        "expected >= 1 auto-harvested herb, got {}",
        view_batched.last_auto_harvested
    );
    assert!(
        view_batched.last_auto_replanted >= 1,
        "expected >= 1 auto-replanted plot, got {}",
        view_batched.last_auto_replanted
    );
    assert!(
        view_batched.plots.iter().all(|pl| pl.herb_id.is_some()),
        "all auto-harvested plots must be replanted cleanly"
    );
    assert_ledger_conserved(&host, "t047_auto_batching")?;
    let _ = home_str;
    Ok(())
}

/// `T-R5-P1-01` (`RC-W5AR5-01`): With EMPTY default `retreat_wake_prefs`, auto-harvest batching
/// suppresses `"ripe_herb"` across multiple harvest cycles for both `RetreatUntilRipe` and
/// `ClosedDoor`, while opt-out still wakes on `"ripe_herb"` at season 1.
#[test]
fn t047_auto_batch_loops_multi_harvest_with_default_wake_prefs() -> TestRes {
    let gd = shared_gd()?;
    let (mut host, pid, _) = fresh_minimal_abode_host(5101, 2)?;
    // Plant exactly 1 plot of `ngung_khi_thao` (base_value 2.0, mature 1.0y) at age 0.75.
    // `tu_khi_dan` needs moc value 4.0 -> requires TWO full harvest cycles (>= 5 seasons)!
    add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            name: Some("Ngưng Khí Thảo".to_owned()),
            qty: Some(1.0),
            age: Some(0.75),
            plot: Some(json!(0)),
            ..Default::default()
        },
    )?;
    host.db_mut().rebuild_indices();
    host.session_mut().retreat_wake_prefs.clear();

    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "set_auto_harvest_replant".to_owned(),
                place_id: None,
                work_id: Some("true".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "enable auto batch",
    )?;

    let rep = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 12,
            target_id: Some("tu_khi_dan".to_owned()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    let Reply::SeasonReport { turn_receipt, .. } = rep else {
        return Err(format!("expected SeasonReport, got {rep:?}"));
    };
    let rec = turn_receipt.ok_or("missing turn_receipt")?;
    assert_eq!(rec.stop_reason, "herb_batch_ready");
    assert!(
        rec.seasons_elapsed >= 4,
        "must span >= 4 seasons for 2nd harvest, got {}",
        rec.seasons_elapsed
    );
    let view = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(view.last_auto_harvested >= 2);
    assert!(view.last_auto_replanted >= 2);
    // Confirm crafting `tu_khi_dan` does NOT fail with `missing_ingredients`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
        p.skills.get_or_insert_with(OrdMap::new).insert(
            "dan_dao".to_owned(),
            sim_data::SkillEntryRecord { level: 3, xp: 0.0 },
        );
    }
    host.session_mut().season_time_used = 0.0;
    let craft_rep = dispatch_cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: "tu_khi_dan".to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    )?;
    assert!(
        !matches!(&craft_rep, Reply::Error { error } if error.code == "missing_ingredients"),
        "gathered herb batch must satisfy tu_khi_dan craft: {craft_rep:?}"
    );

    // ClosedDoor parity with saved `plant_plan = "tu_khi_dan"` and empty default wake prefs.
    let (mut host2, pid2, _) = fresh_minimal_abode_host(5102, 2)?;
    if let Some(p) = host2.db_mut().people.get_mut(pid2) {
        p.extras.insert(
            "plant_plan".to_owned(),
            Value::String("tu_khi_dan".to_owned()),
        );
    }
    add_owned_item(
        &mut host2,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            name: Some("Ngưng Khí Thảo".to_owned()),
            qty: Some(1.0),
            age: Some(0.75),
            plot: Some(json!(0)),
            ..Default::default()
        },
    )?;
    host2.db_mut().rebuild_indices();
    host2.session_mut().retreat_wake_prefs.clear();
    assert_ack(
        &dispatch_cmd(
            &mut host2,
            Command::AbodeOp {
                op: "set_auto_harvest_replant".to_owned(),
                place_id: None,
                work_id: Some("true".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "enable auto batch for ClosedDoor",
    )?;
    let rep_cd = dispatch_cmd(
        &mut host2,
        Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 12,
            target_id: None,
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    let Reply::SeasonReport { turn_receipt, .. } = rep_cd else {
        return Err(format!(
            "expected SeasonReport for ClosedDoor, got {rep_cd:?}"
        ));
    };
    let rec_cd = turn_receipt.ok_or("missing ClosedDoor turn_receipt")?;
    assert_eq!(rec_cd.stop_reason, "herb_batch_ready");
    assert!(
        rec_cd.seasons_elapsed >= 4,
        "ClosedDoor must span >= 4 seasons for 2nd harvest, got {}",
        rec_cd.seasons_elapsed
    );

    // Opt-out negative control: auto_harvest_replant == false stops at season 1 on "ripe_herb".
    let (mut host3, _, _) = fresh_minimal_abode_host(5103, 2)?;
    add_owned_item(
        &mut host3,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            name: Some("Ngưng Khí Thảo".to_owned()),
            qty: Some(1.0),
            age: Some(0.75),
            plot: Some(json!(0)),
            ..Default::default()
        },
    )?;
    host3.db_mut().rebuild_indices();
    host3.session_mut().retreat_wake_prefs.clear();
    let rep_off = dispatch_cmd(
        &mut host3,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 12,
            target_id: Some("tu_khi_dan".to_owned()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    let Reply::SeasonReport { turn_receipt, .. } = rep_off else {
        return Err(format!(
            "expected SeasonReport for opt-out, got {rep_off:?}"
        ));
    };
    let rec_off = turn_receipt.ok_or("missing opt-out turn_receipt")?;
    assert_eq!(rec_off.stop_reason, "ripe_herb");
    assert_eq!(rec_off.seasons_elapsed, 1);
    let view_off = build_abode_detail_with_data(host3.session(), host3.db(), Some(&gd));
    assert_eq!(view_off.last_auto_harvested, 0);
    assert_ledger_conserved(&host, "t_r5_p1_01")?;
    Ok(())
}

/// `T-R5-P1-02` (`RC-W5AR5-02`): Protects breakthrough `MainHerb.min_age` (`truc_co_dan`
/// `hoang_tinh_sam` 40y vs `mature_years` 10y) and enforces disjoint whole-unit ingredient pooling.
#[test]
fn t047_auto_batch_preserves_main_herb_min_age_and_disjoint_ingredients() -> TestRes {
    let gd = shared_gd()?;
    let (mut host, pid, _) = fresh_minimal_abode_host(5104, 2)?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.realm_index = 2;
        p.skills.get_or_insert_with(OrdMap::new).insert(
            "dan_dao".to_owned(),
            sim_data::SkillEntryRecord { level: 5, xp: 0.0 },
        );
    }
    // Part A: `hoang_tinh_sam` at 9.75y (mature 10y, truc_co_dan min_age 40y) + `hoa_linh_chi` at 4.75y.
    let hts_iid = add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("hoang_tinh_sam".to_owned()),
            name: Some("Hoàng Tinh Sâm".to_owned()),
            qty: Some(1.0),
            age: Some(9.75),
            plot: Some(json!(0)),
            ..Default::default()
        },
    )?;
    add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("hoa_linh_chi".to_owned()),
            name: Some("Hỏa Linh Chi".to_owned()),
            qty: Some(1.0),
            age: Some(4.75),
            plot: Some(json!(1)),
            ..Default::default()
        },
    )?;
    host.db_mut().rebuild_indices();
    host.session_mut().retreat_wake_prefs.clear();
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "set_auto_harvest_replant".to_owned(),
                place_id: None,
                work_id: Some("true".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "enable auto batch Part A",
    )?;
    let rep_a = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 4,
            target_id: Some("truc_co_dan".to_owned()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    let Reply::SeasonReport { turn_receipt, .. } = rep_a else {
        return Err(format!("expected SeasonReport Part A, got {rep_a:?}"));
    };
    assert_eq!(
        turn_receipt.as_ref().map(|r| r.stop_reason.as_str()),
        Some("completed")
    );
    let hts_after = host
        .db()
        .items
        .get(hts_iid)
        .ok_or("hoang_tinh_sam item missing")?;
    assert_eq!(
        hts_after.plot,
        Some(json!(0)),
        "hoang_tinh_sam must remain planted until min_age 40y"
    );
    assert!(
        hts_after.age.unwrap_or(0.0) >= 10.5,
        "hoang_tinh_sam age must keep growing past 10.5y, got {:?}",
        hts_after.age
    );
    let view_a = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(
        view_a.last_auto_harvested >= 1,
        "plot 1 (hoa_linh_chi) should still auto-harvest"
    );

    // Part B: 2x `hoang_tinh_sam` at age 15y must NOT satisfy `truc_co_dan` (min_age 40y),
    // while raising them to age 40y DOES satisfy both batch readiness and crafting.
    let inv_h1 = add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("hoang_tinh_sam".to_owned()),
            qty: Some(2.0),
            age: Some(15.0),
            ..Default::default()
        },
    )?;
    add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("hoa_linh_chi".to_owned()),
            qty: Some(4.0),
            age: Some(5.0),
            ..Default::default()
        },
    )?;
    host.db_mut().rebuild_indices();
    // With a ripe plot present (`hoang_tinh_sam` age 10.5y -> ripe for `player_has_ripe_herb`),
    // `RetreatUntilRipe("truc_co_dan")` must NOT reject `already_ripe` while inventory herbs are 15y!
    let rep_underage = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 1,
            target_id: Some("truc_co_dan".to_owned()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    assert!(
        matches!(rep_underage, Reply::SeasonReport { .. }),
        "15y hoang_tinh_sam must not count as ready batch: {rep_underage:?}"
    );
    // Raise both harvested `hoang_tinh_sam` to 40y -> batch IS now ready so `already_ripe` fires!
    if let Some(it) = host.db_mut().items.get_mut(inv_h1) {
        it.age = Some(40.0);
    }
    let rep_ready = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 1,
            target_id: Some("truc_co_dan".to_owned()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    assert_err_code(
        &rep_ready,
        "already_ripe",
        "40y hoang_tinh_sam satisfies batch",
    )?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    let craft_truc = dispatch_cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: "truc_co_dan".to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    )?;
    assert!(
        !matches!(&craft_truc, Reply::Error { error } if error.code == "missing_ingredients"),
        "40y batch must pass truc_co_dan craft: {craft_truc:?}"
    );

    // Part C: Disjoint multi-element consumption (`1x xich_huyet_dang` ["hoa","moc"] cannot
    // simultaneously cover BOTH `hoa:10` AND `moc:2` of `xich_diem_dan`!).
    let (mut host_c, pid_c, _) = fresh_minimal_abode_host(5105, 2)?;
    if let Some(p) = host_c.db_mut().people.get_mut(pid_c) {
        p.realm_index = 2;
        p.skills.get_or_insert_with(OrdMap::new).insert(
            "dan_dao".to_owned(),
            sim_data::SkillEntryRecord { level: 5, xp: 0.0 },
        );
    }
    add_owned_item(
        &mut host_c,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("xich_huyet_dang".to_owned()),
            qty: Some(1.0),
            age: Some(20.0),
            ..Default::default()
        },
    )?;
    // Also plant 1 ripe `ngung_khi_thao` (moc) so `RetreatUntilRipe("xich_diem_dan")` tests `batch_already_ready`.
    add_owned_item(
        &mut host_c,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            qty: Some(1.0),
            age: Some(2.0),
            plot: Some(json!(0)),
            ..Default::default()
        },
    )?;
    host_c.db_mut().rebuild_indices();
    assert_ack(
        &dispatch_cmd(
            &mut host_c,
            Command::AbodeOp {
                op: "set_auto_harvest_replant".to_owned(),
                place_id: None,
                work_id: Some("true".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "enable auto batch Part C",
    )?;
    let craft_short = dispatch_cmd(
        &mut host_c,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: "xich_diem_dan".to_owned(),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    )?;
    assert_err_code(
        &craft_short,
        "missing_ingredients",
        "1x xich_huyet_dang cannot fill both hoa and moc",
    )?;
    // Because 1x xich_huyet_dang is NOT a full batch, RetreatUntilRipe must NOT fail with `already_ripe`;
    // instead it harvests plot 0 (`ngung_khi_thao`) to complete the moc ingredient and halts `herb_batch_ready`!
    let rep_c = dispatch_cmd(
        &mut host_c,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 4,
            target_id: Some("xich_diem_dan".to_owned()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    let Reply::SeasonReport { turn_receipt, .. } = rep_c else {
        return Err(format!("expected SeasonReport Part C, got {rep_c:?}"));
    };
    assert_eq!(
        turn_receipt.as_ref().map(|r| r.stop_reason.as_str()),
        Some("herb_batch_ready")
    );
    Ok(())
}

/// `T-R5-P1-03` (`RC-W5AR5-03` — Verify Sibling R6): Verifies `"herb_batch_ready"` receipt
/// summary and bilingual EN/VI seclusion digest lines without editing receipt/digest modules.
#[test]
fn t047_herb_batch_ready_receipt_summary_and_bilingual_digest() -> TestRes {
    for (locale, expected_digest_substr, forbidden_substr) in [
        (
            "en",
            "Herb batch ready to brew",
            "Scheduled seclusion completed",
        ),
        ("vi", "Đã gom đủ linh thảo luyện đan", "Hoàn tất kỳ bế quan"),
    ] {
        let (mut host, _, _) = fresh_minimal_abode_host(5106, 2)?;
        add_owned_item(
            &mut host,
            ItemRecord {
                owner_id: Some("p1".to_owned()),
                kind: Some("herb".to_owned()),
                template_id: Some("ngung_khi_thao".to_owned()),
                qty: Some(1.0),
                age: Some(0.75),
                plot: Some(json!(0)),
                ..Default::default()
            },
        )?;
        host.db_mut().rebuild_indices();
        host.session_mut().retreat_wake_prefs.clear();
        assert_ack(
            &dispatch_cmd_locale(
                &mut host,
                Command::AbodeOp {
                    op: "set_auto_harvest_replant".to_owned(),
                    place_id: None,
                    work_id: Some("true".to_owned()),
                    herb_id: None,
                    plot_index: None,
                    seasons: None,
                },
                locale,
            )?,
            "enable auto batch",
        )?;
        let rep = dispatch_cmd_locale(
            &mut host,
            Command::RunTurnVerb {
                verb: TurnVerb::RetreatUntilRipe,
                count: 12,
                target_id: Some("tu_khi_dan".to_owned()),
                manual_material_ids: None,
                catalyst_id: None,
                route_posture: None,
                travel_talismans: None,
            },
            locale,
        )?;
        let Reply::SeasonReport { turn_receipt, .. } = rep else {
            return Err(format!("expected SeasonReport ({locale}), got {rep:?}"));
        };
        let rec = turn_receipt.ok_or("missing turn_receipt")?;
        assert_eq!(rec.stop_reason, "herb_batch_ready");
        assert!(rec.seasons_elapsed < rec.requested_seasons);
        assert!(
            !rec.summary.starts_with("Completed "),
            "summary must not say Completed: {}",
            rec.summary
        );
        assert!(
            rec.summary.to_ascii_lowercase().contains("herb batch"),
            "summary must mention herb batch: {}",
            rec.summary
        );
        let digest = rec.digest.ok_or("missing seclusion digest")?;
        assert!(
            digest.lines.iter().all(|l| !l.contains(forbidden_substr)),
            "locale {locale} digest must not contain '{forbidden_substr}': {:?}",
            digest.lines
        );
        let has_label = digest
            .lines
            .iter()
            .any(|l| l.contains(expected_digest_substr))
            || rec
                .season_receipts
                .iter()
                .flatten()
                .flat_map(|sr| sr.highlight.iter())
                .any(|h| h.contains(expected_digest_substr));
        assert!(
            has_label,
            "locale {locale} digest/receipts must contain '{expected_digest_substr}': lines={:?}",
            digest.lines
        );
    }
    Ok(())
}

/// `T-R5-P1-04` (`RC-W5AR5-04`): Focus-rollover preflight allows `RetreatUntilRipe` with a ripe
/// plot when `auto_harvest_replant == true` and batch is NOT yet ready, while still rejecting
/// `already_ripe` (with zero calendar rollover burned) once the full batch IS ready.
#[test]
fn t047_focus_rollover_preflight_allows_auto_batch_retreat_with_ripe_plot() -> TestRes {
    let gd = shared_gd()?;
    let (mut host, pid, _) = fresh_minimal_abode_host(5107, 2)?;
    add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("ngung_khi_thao".to_owned()),
            qty: Some(1.0),
            age: Some(2.0),
            plot: Some(json!(0)),
            ..Default::default()
        },
    )?;
    host.db_mut().rebuild_indices();
    host.session_mut().retreat_wake_prefs.clear();
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "set_auto_harvest_replant".to_owned(),
                place_id: None,
                work_id: Some("true".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "enable auto batch",
    )?;
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_focus_rollover_opt_in".to_owned(),
                target_id: None,
                aux_id: None,
                flag: Some(true),
                use_treasury_copay: false,
            },
        )?,
        "enable focus rollover",
    )?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.5);
    }
    host.session_mut().season_time_used = 0.5;

    let rep = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 12,
            target_id: Some("tu_khi_dan".to_owned()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    let Reply::SeasonReport { turn_receipt, .. } = rep else {
        return Err(format!("rollover auto-batch must succeed, got {rep:?}"));
    };
    let rec = turn_receipt.ok_or("missing rollover turn_receipt")?;
    assert_eq!(rec.stop_reason, "herb_batch_ready");
    assert!(rec.seasons_elapsed >= 2);
    let view = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(view.last_auto_harvested >= 2);

    // Negative control: batch already ready + ripe plot + partial focus => Error("already_ripe")
    // with ZERO rollover burned!
    for &iid in host.db().items_by_owner("p1").to_vec().iter() {
        if let Some(it) = host.db_mut().items.get_mut(iid)
            && it.kind.as_deref() == Some("herb")
            && it.plot.is_some()
        {
            it.age = Some(2.0);
        }
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.5);
    }
    host.session_mut().season_time_used = 0.5;
    let y0 = host.session().year;
    let s0 = host.session().season;
    let rep_ready = dispatch_cmd(
        &mut host,
        Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 12,
            target_id: Some("tu_khi_dan".to_owned()),
            manual_material_ids: None,
            catalyst_id: None,
            route_posture: None,
            travel_talismans: None,
        },
    )?;
    assert_err_code(&rep_ready, "already_ripe", "batch already ready rollover")?;
    assert_eq!((host.session().year, host.session().season), (y0, s0));
    Ok(())
}

/// `T-R5-P1-05` (`RC-W5AR5-05` + `RC-W5AR5-09`): `GreatProjectAction` propagates `monument_incomplete`
/// & `monument_unpaid` with 0 LT charged, unblocks closed-sect members & patrons, and prevents
/// same-season OFF->ON double billing.
#[test]
fn t044_gp_access_blocks_unpaid_incomplete_and_allows_closed_sect_members_patrons() -> TestRes {
    let mut host = fresh_host(5108)?;
    let pid = player_id(&host)?;
    set_player_purse(&mut host, 25_000.0);
    let owner_pid = host
        .db()
        .living()
        .iter()
        .copied()
        .find(|&id| id != pid && host.db().people.get(id).is_some_and(|p| !p.is_beast))
        .ok_or("no NPC owner")?;
    let (sid, sid_str) = host
        .db()
        .sects
        .iter()
        .find(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
        .map(|(id, s)| (id, s.id.clone()))
        .ok_or("no active sect")?;
    let (prov_id_str, site_str) = host
        .db()
        .provinces
        .iter()
        .find_map(|(_, pr)| Some((pr.id.clone(), pr.seat_place.clone()?)))
        .ok_or("no province with seat")?;
    let site_lid = parse_prefixed_id::<PlaceId>("l", &site_str).ok_or("bad site id")?;
    if let Some(pl) = host.db_mut().places.get_mut(site_lid) {
        pl.sect_id = None;
        pl.holder = None;
        pl.hidden = Some(false);
    }

    // Part A: incomplete (`stage = 2`) & unpaid (`standing_state = "unpaid"`) refuse with 0 LT delta.
    let mut ex = OrdMap::new();
    ex.insert("public_access".to_owned(), Value::Bool(true));
    host.db_mut().great_projects.insert(
        site_str.clone(),
        GreatProjectRecord {
            id: site_str.clone(),
            place_id: site_str.clone(),
            province_id: prov_id_str.clone(),
            continent_id: 0,
            kind: "tu_linh_dai_tran".to_owned(),
            stage: 2,
            standing_state: STANDING_INTACT.to_owned(),
            work_phase: "funding".to_owned(),
            work_mode: "stage".to_owned(),
            owner_player_id: Some(owner_pid.to_string()),
            extras: ex,
            ..Default::default()
        },
    );
    let b0 = host.db().ledger.balance(&Holder::Player);
    let rep_inc = dispatch_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: site_str.clone(),
            action: "toggle_great_project_access".to_owned(),
            amount_lt: 1.0,
        },
    )?;
    assert_err_code(&rep_inc, "monument_incomplete", "incomplete GP pass")?;
    assert!((host.db().ledger.balance(&Holder::Player) - b0).abs() < 1e-6);

    if let Some(rec) = host.db_mut().great_projects.get_mut(&site_str) {
        rec.stage = 5;
        rec.standing_state = "unpaid".to_owned();
        rec.unpaid_seasons = 1;
    }
    let rep_unpaid = dispatch_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: site_str.clone(),
            action: "toggle_great_project_access".to_owned(),
            amount_lt: 1.0,
        },
    )?;
    assert_err_code(&rep_unpaid, "monument_unpaid", "unpaid GP pass")?;
    assert!((host.db().ledger.balance(&Holder::Player) - b0).abs() < 1e-6);

    // Part B: Closed sect monument (`public_access = false`) admits sect member (`ngoai_mon`)
    // and patron at 0 LT, while rejecting unaffiliated outsider with `sect_closed`.
    if let Some(pl) = host.db_mut().places.get_mut(site_lid) {
        pl.sect_id = Some(sid_str.clone());
        pl.holder = Some(Value::String(sid_str.clone()));
    }
    if let Some(rec) = host.db_mut().great_projects.get_mut(&site_str) {
        rec.owner_player_id = None;
        rec.founder_sect_id = Some(sid_str.clone());
        rec.standing_state = STANDING_INTACT.to_owned();
        rec.unpaid_seasons = 0;
        rec.extras
            .insert("public_access".to_owned(), Value::Bool(false));
        rec.extras
            .insert("access_open".to_owned(), Value::Bool(false));
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_id = Some(sid_str.clone());
        p.sect_rank = Some("ngoai_mon".to_owned());
        p.gp_access_toggles = None;
    }
    let rep_mem = dispatch_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: site_str.clone(),
            action: "toggle_great_project_access".to_owned(),
            amount_lt: 1.0,
        },
    )?;
    assert_ack(&rep_mem, "closed sect GP admits ngoai_mon member")?;
    assert!((host.db().ledger.balance(&Holder::Player) - b0).abs() < 1e-6);

    // Patron outside sect allowed at 0 LT; non-patron outsider refused `sect_closed`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_id = None;
        p.sect_rank = None;
        p.gp_access_toggles = None;
    }
    if let Some(rec) = host.db_mut().great_projects.get_mut(&site_str) {
        rec.patron_ids = Some(json!({ pid.to_string(): true }));
    }
    let rep_pat = dispatch_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: site_str.clone(),
            action: "toggle_great_project_access".to_owned(),
            amount_lt: 1.0,
        },
    )?;
    assert_ack(&rep_pat, "closed sect GP admits patron")?;
    assert!((host.db().ledger.balance(&Holder::Player) - b0).abs() < 1e-6);

    if let Some(rec) = host.db_mut().great_projects.get_mut(&site_str) {
        rec.patron_ids = None;
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.gp_access_toggles = None;
    }
    let rep_out = dispatch_cmd(
        &mut host,
        Command::GreatProjectAction {
            project_id: site_str.clone(),
            action: "toggle_great_project_access".to_owned(),
            amount_lt: 1.0,
        },
    )?;
    assert_err_code(&rep_out, "sect_closed", "closed sect GP refuses outsider")?;

    // Same-season OFF->ON re-toggle never double-charges toll (`RC-W5AR5-09`).
    if let Some(rec) = host.db_mut().great_projects.get_mut(&site_str) {
        rec.extras
            .insert("public_access".to_owned(), Value::Bool(true));
        rec.extras
            .insert("access_open".to_owned(), Value::Bool(true));
    }
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::GreatProjectAction {
                project_id: site_str.clone(),
                action: "toggle_great_project_access".to_owned(),
                amount_lt: 1.0,
            },
        )?,
        "1st ON charges toll once",
    )?;
    let after_first = host.db().ledger.balance(&Holder::Player);
    assert!(after_first < b0, "first ON must charge outsider toll");
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::GreatProjectAction {
                project_id: site_str.clone(),
                action: "toggle_great_project_access".to_owned(),
                amount_lt: -1.0,
            },
        )?,
        "toggle OFF",
    )?;
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::GreatProjectAction {
                project_id: site_str,
                action: "toggle_great_project_access".to_owned(),
                amount_lt: 1.0,
            },
        )?,
        "2nd ON same season must not double-bill",
    )?;
    assert!((host.db().ledger.balance(&Holder::Player) - after_first).abs() < 1e-6);
    assert_ledger_conserved(&host, "t_r5_p1_05")?;
    let _ = sid;
    Ok(())
}

/// `T-R5-P1-06` (`RC-W5AR5-06`): Verifies wilderness `infra == None` parity, `!def.live` filtering
/// & rejection, in-flight & ruined exclusion from `buildable_kinds`, and minor-sect `seat_place.sect_id`.
#[test]
fn t044_province_overload_wilderness_nonlive_inflight_ruined_and_minor_seat_parity() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(5109)?;
    let pid = player_id(&host)?;
    set_player_purse(&mut host, 50_000.0);
    let (_, sid_str) = host
        .db()
        .sects
        .iter()
        .find(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
        .map(|(id, s)| (id, s.id.clone()))
        .ok_or("no active sect")?;
    let (vid, prov_id_str, seat_str, reg_id_str) = host
        .db()
        .provinces
        .iter()
        .find_map(|(id, pr)| {
            Some((
                id,
                pr.id.clone(),
                pr.seat_place.clone()?,
                pr.region_id.clone(),
            ))
        })
        .ok_or("no province with seat")?;
    let seat_lid = parse_prefixed_id::<PlaceId>("l", &seat_str).ok_or("bad seat id")?;

    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.sect_id = Some(sid_str.clone());
        p.sect_rank = Some("noi_mon".to_owned());
        p.location_id = Some(seat_str.clone());
    }
    // 4. Minor-sect `seat_place.sect_id` ownership ONLY (clear `seat.holder` & `region.holder`).
    if let Some(pl) = host.db_mut().places.get_mut(seat_lid) {
        pl.holder = None;
        pl.sect_id = Some(sid_str.clone());
    }
    if let Ok(rid) = reg_id_str.parse::<sim_core::RegionId>()
        && let Some(reg) = host.db_mut().regions.get_mut(rid)
    {
        reg.holder = None;
    }
    host.db_mut().standing.insert(
        format!("{sid_str}:{pid}"),
        StandingRecord {
            id: format!("{sid_str}:{pid}"),
            sect: sid_str.clone(),
            person: pid.to_string(),
            standing: 10.0,
            contribution: 0.0,
            extras: OrdMap::new(),
        },
    );

    // 1. Wilderness `infra == None`, `usage == None`, `production_total == 180.0`.
    if let Some(pr) = host.db_mut().provinces.get_mut(vid) {
        pr.infra = None;
        pr.usage = None;
        pr.production_total = Some(180.0);
        pr.buildings = Some(json!({
            "granary": { "kind": "granary", "level": 0, "target": 1, "state": "building", "left": 1 },
            "caravan_post": { "kind": "caravan_post", "level": 2, "ruined": true, "state": "ruined" }
        }));
    }
    let view = build_province_detail_for_data(
        &prov_id_str,
        Some(host.session()),
        false,
        host.db(),
        Some(&gd),
    )
    .ok_or("province detail missing")?;
    assert!(
        !view.infra_overloaded && (view.infra_surcharge_mult - 1.0).abs() < 1e-9,
        "wilderness infra=None must not report overloaded"
    );
    assert_eq!(view.owner_sect_id.as_deref(), Some(sid_str.as_str()));

    // 2. Non-live buildings excluded from `buildable_kinds` and rejected by `op_fund_building`.
    for dead_kind in ["storehouse", "market_hall", "warding_wall"] {
        assert!(
            view.buildable_kinds.iter().all(|b| b.id != dead_kind),
            "non-live '{dead_kind}' must not appear in buildable_kinds"
        );
    }
    let b0 = host.db().ledger.balance(&Holder::Player);
    let rep_dead = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "fund_building".to_owned(),
            place_id: Some(prov_id_str.clone()),
            work_id: Some("storehouse".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    )?;
    assert_err_code(&rep_dead, "building_not_live", "non-live storehouse")?;
    assert!((host.db().ledger.balance(&Holder::Player) - b0).abs() < 1e-6);

    // 3. In-flight `granary` & ruined `caravan_post` excluded from Lv0->1 `buildable_kinds`.
    assert!(view.buildable_kinds.iter().all(|b| b.id != "granary"));
    assert!(view.buildable_kinds.iter().all(|b| b.id != "caravan_post"));
    let rep_inflight = dispatch_cmd(
        &mut host,
        Command::AbodeOp {
            op: "fund_building".to_owned(),
            place_id: Some(prov_id_str.clone()),
            work_id: Some("granary".to_owned()),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
    )?;
    assert_err_code(&rep_inflight, "already_building", "in-flight granary")?;

    // Minor-sect `seat_place.sect_id` member can fund `road` (NOT `forbidden`) and repair ruined `caravan_post`.
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "fund_building".to_owned(),
                place_id: Some(prov_id_str.clone()),
                work_id: Some("road".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "minor-sect seat_place.sect_id member funds road",
    )?;
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "fund_building".to_owned(),
                place_id: Some(prov_id_str),
                work_id: Some("caravan_post".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "repair ruined caravan_post",
    )?;
    assert_ledger_conserved(&host, "t_r5_p1_06")?;
    Ok(())
}

/// `T-R5-P1-07` (`RC-W5AR5-07` + `R5-P2-03`): Verifies `can_commission_monument` 3-gate parity
/// (away / site occupied / empty `home_id`), typed `r.target_cost` + `STANDING_UNBUILT`, and
/// decayed/abandoned monument re-commissioning.
#[test]
fn t046_monument_gate_parity_target_cost_and_decayed_abandoned_recommission() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(5110)?;
    let pid = player_id(&host)?;
    set_player_purse(&mut host, 500_000.0);
    let (home_str, home_lid) = setup_cave_abode_home(&mut host, pid, 4, 2.0)?;
    let other_place = host
        .db()
        .places
        .iter()
        .find(|(lid, _)| *lid != home_lid)
        .map(|(lid, pl)| (lid, pl.id.clone()))
        .ok_or("need a second place")?;

    // 1a. Away from home -> `can_commission_monument == false` & `Error("not_at_home")`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.location_id = Some(other_place.1.clone());
    }
    let v_away = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(!v_away.can_commission_monument);
    assert_err_code(
        &dispatch_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "commission_own_great_project".to_owned(),
                target_id: Some(home_str.clone()),
                aux_id: Some("tu_linh_dai_tran".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        )?,
        "not_at_home",
        "commission away from home",
    )?;

    // 1b. Site occupied by another monument -> `can_commission_monument == false` & `Error("project_exists")`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.location_id = Some(home_str.clone());
    }
    host.db_mut().great_projects.insert(
        home_str.clone(),
        GreatProjectRecord {
            id: home_str.clone(),
            place_id: home_str.clone(),
            kind: "dan_lo".to_owned(),
            stage: 1,
            standing_state: STANDING_INTACT.to_owned(),
            work_phase: "completed".to_owned(),
            owner_player_id: Some("p99999".to_owned()),
            ..Default::default()
        },
    );
    let v_occ = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(!v_occ.can_commission_monument);
    assert_err_code(
        &dispatch_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "commission_own_great_project".to_owned(),
                target_id: Some(home_str.clone()),
                aux_id: Some("tu_linh_dai_tran".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        )?,
        "project_exists",
        "commission on occupied site",
    )?;
    host.db_mut().great_projects.shift_remove(&home_str);

    // 1c. Empty `home_id` (`location_id = cave_place`, `abode_grade = 4`) -> `can_commission_monument == false`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = None;
    }
    let v_no_home = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(!v_no_home.can_commission_monument);
    assert_err_code(
        &dispatch_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "commission_own_great_project".to_owned(),
                target_id: Some(home_str.clone()),
                aux_id: Some("tu_linh_dai_tran".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        )?,
        "abode_requirements_not_met",
        "commission with empty home_id",
    )?;

    // 2. Restore home, commission -> `standing_state == "unbuilt"`, `has_own_monument == true`,
    //    and `own_monument_target_lt` reads typed `r.target_cost` cleanly in both loaded & fallback views.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(home_str.clone());
    }
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "commission_own_great_project".to_owned(),
                target_id: Some(home_str.clone()),
                aux_id: Some("tu_linh_dai_tran".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        )?,
        "commission personal monument",
    )?;
    {
        let rec = host
            .db_mut()
            .great_projects
            .get_mut(&home_str)
            .ok_or("commissioned GP missing")?;
        assert_eq!(rec.standing_state, "unbuilt");
        rec.work_mode = "repair".to_owned();
        rec.target_cost = 7777.0;
        rec.extras.shift_remove("target_lt");
    }
    let v_loaded = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    let v_none = build_abode_detail_with_data(host.session(), host.db(), None);
    assert!(v_loaded.has_own_monument);
    assert_eq!(v_loaded.own_monument_target_lt, 7777.0);
    assert_eq!(v_none.own_monument_target_lt, 7777.0);

    // 3a. Same-site decayed unbuilt idle shell -> `!has_own_monument`, `can_commission_monument`, re-commission succeeds!
    if let Some(rec) = host.db_mut().great_projects.get_mut(&home_str) {
        rec.stage = 0;
        rec.standing_state = "unbuilt".to_owned();
        rec.work_phase = "idle".to_owned();
    }
    let v_decayed = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(!v_decayed.has_own_monument);
    assert!(v_decayed.can_commission_monument);
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "commission_own_great_project".to_owned(),
                target_id: Some(home_str.clone()),
                aux_id: Some("dan_lo".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        )?,
        "re-commission over decayed unbuilt idle shell",
    )?;

    // 3b. Leave abode -> old monument keeps `owner_player_id` + `pending_upkeep == -1`, while
    //     new grade-4 cave abode permits commissioning a fresh personal monument!
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "leave_abode".to_owned(),
                place_id: None,
                work_id: None,
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "leave abode with abandoned monument",
    )?;
    let old_gp = host
        .db()
        .great_projects
        .get(&home_str)
        .ok_or("old GP missing")?;
    assert_eq!(
        old_gp.owner_player_id.as_deref(),
        Some(pid.to_string().as_str())
    );
    assert_eq!(old_gp.pending_upkeep, Some(json!(-1)));

    let (new_lid, new_home_str) = other_place;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(new_home_str.clone());
        p.location_id = Some(new_home_str.clone());
        p.abode_grade = Some(4);
    }
    if let Some(pl) = host.db_mut().places.get_mut(new_lid) {
        pl.kind = Some("abode".to_owned());
        pl.density = Some(2.0);
        pl.qi = Some(json!({
            "land_density": 2.0,
            "abode": { "owner": pid.to_string(), "grade": 4, "state": "open" }
        }));
    }
    let v_new = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert!(!v_new.has_own_monument);
    assert!(v_new.can_commission_monument);
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "commission_own_great_project".to_owned(),
                target_id: Some(new_home_str),
                aux_id: Some("tu_linh_dai_tran".to_owned()),
                flag: None,
                use_treasury_copay: false,
            },
        )?,
        "commission fresh monument at new cave abode after leaving old",
    )?;
    assert_ledger_conserved(&host, "t_r5_p1_07")?;
    Ok(())
}

/// `T-R5-P1-08` (`RC-W5AR5-08`): Verifies seasonal formation `upkeep_lt` (`/ 4.0`), unified
/// `place.qi["abode"]["grade"]` + `abode_grade <= 0` guard, element-suffixed `layer1` slot dedup,
/// object-map `dormant`, and `{ "level": N }` formation object upgrade parity.
#[test]
fn t046_seasonal_formation_upkeep_unified_grade_zero_guard_and_slot_normalization() -> TestRes {
    let gd = shared_gd()?;
    let mut host = fresh_host(5111)?;
    let pid = player_id(&host)?;
    set_player_purse(&mut host, 500_000.0);
    let (_, home_lid) = setup_cave_abode_home(&mut host, pid, 1, 2.0)?;

    // 1. Seasonal formation `upkeep_lt` == yearly / 4.0 in BOTH loaded and fallback views.
    for (label, v) in [
        (
            "loaded",
            build_abode_detail_with_data(host.session(), host.db(), Some(&gd)),
        ),
        (
            "fallback",
            build_abode_detail_with_data(host.session(), host.db(), None),
        ),
    ] {
        let find_u = |id: &str| {
            v.works
                .iter()
                .find(|w| w.work_id == id)
                .map(|w| w.upkeep_lt)
                .unwrap_or(-1.0)
        };
        assert_eq!(find_u("tu_linh"), 2.5, "{label} tu_linh seasonal upkeep");
        assert_eq!(find_u("ho_son"), 1.5, "{label} ho_son seasonal upkeep");
        assert_eq!(
            find_u("dan_van_tran"),
            4.0,
            "{label} dan_van_tran seasonal upkeep"
        );
    }

    // 2a. Unified grade: `place.qi["abode"]["grade"] = 3` overrides stale `p.abode_grade = 1`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = Some(1);
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid)
        && let Some(ab) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("abode")?.as_object_mut())
    {
        ab.insert("grade".to_owned(), json!(3));
    }
    let v_g3 = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert_eq!(v_g3.abode_grade, 3);
    assert_eq!(v_g3.slot_cap, 4);

    // 2b. `abode_grade <= 0` -> `slot_cap == 0` AND `formation_build` returns `Error("no_abode")`.
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = Some(0);
        p.extras.shift_remove("residence_grade");
        p.skills.get_or_insert_with(OrdMap::new).insert(
            "tran_phap".to_owned(),
            sim_data::SkillEntryRecord { level: 5, xp: 0.0 },
        );
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid)
        && let Some(qi) = pl.qi.as_mut().and_then(Value::as_object_mut)
    {
        qi.remove("abode");
        qi.remove("residences");
    }
    let v_g0 = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert_eq!(v_g0.slot_cap, 0);
    assert_err_code(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "formation_build".to_owned(),
                place_id: None,
                work_id: Some("tu_linh".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "no_abode",
        "formation_build with abode_grade <= 0",
    )?;

    // 3. Element-suffixed `layer1`, object-map `dormant`, and `{ "level": 2 }` formation object.
    let pid_str = pid.to_string();
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = Some(1);
        p.extras
            .insert("abode_works".to_owned(), json!(["focus_array"]));
    }
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.qi = Some(json!({
            "land_density": 2.0,
            "abode": { "owner": pid_str, "grade": 1, "state": "open", "dormant": [] },
            "layer1": {
                pid.to_string(): {
                    "focus_array:hoa": { "level": 1 }
                }
            }
        }));
    }
    let v_dedup = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert_eq!(
        v_dedup.slots_used, 1,
        "focus_array:hoa + abode_works[focus_array] must count as 1 slot"
    );

    // Object-map `dormant: { "w:focus_array": true }` marks work dormant and frees the slot.
    if let Some(pl) = host.db_mut().places.get_mut(home_lid)
        && let Some(ab) = pl
            .qi
            .as_mut()
            .and_then(|q| q.get_mut("abode")?.as_object_mut())
    {
        ab.insert("dormant".to_owned(), json!({ "w:focus_array": true }));
    }
    let v_dorm = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert_eq!(v_dorm.slots_used, 0, "object-map dormant must free slot");
    assert!(
        v_dorm
            .works
            .iter()
            .find(|w| w.work_id == "focus_array")
            .is_some_and(|w| w.dormant),
        "focus_array must report dormant == true"
    );

    // Object-valued `p.formations = { "tu_linh": { "level": 2 } }` counts 1 slot and upgrades to Lv.3!
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.extras.shift_remove("abode_works");
        p.formations = Some(json!({ "tu_linh": { "level": 2 } }));
        p.season_time_used = Some(0.0);
    }
    host.session_mut().season_time_used = 0.0;
    if let Some(pl) = host.db_mut().places.get_mut(home_lid) {
        pl.qi = Some(json!({
            "land_density": 2.0,
            "abode": { "owner": pid.to_string(), "grade": 1, "state": "open", "dormant": [] }
        }));
    }
    add_owned_item(
        &mut host,
        ItemRecord {
            owner_id: Some(pid.to_string()),
            kind: Some("material".to_owned()),
            template_id: Some("tinh_thiet".to_owned()),
            rarity: Some(3),
            qty: Some(20.0),
            value: Some(20.0),
            ..Default::default()
        },
    )?;
    host.db_mut().rebuild_indices();
    let v_obj = build_abode_detail_with_data(host.session(), host.db(), Some(&gd));
    assert_eq!(v_obj.slots_used, 1);
    assert_ack(
        &dispatch_cmd(
            &mut host,
            Command::AbodeOp {
                op: "formation_build".to_owned(),
                place_id: None,
                work_id: Some("tu_linh".to_owned()),
                herb_id: None,
                plot_index: None,
                seasons: None,
            },
        )?,
        "upgrade object-valued tu_linh Lv.2 -> Lv.3",
    )?;
    let lv_after = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.formations.as_ref()?.get("tu_linh")?.as_i64());
    assert_eq!(
        lv_after,
        Some(3),
        "tu_linh must upgrade from Lv.2 to Lv.3, never downgrade to Lv.1"
    );
    Ok(())
}
