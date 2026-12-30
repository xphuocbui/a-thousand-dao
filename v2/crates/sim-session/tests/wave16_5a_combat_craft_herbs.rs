//! Wave 16 Sub-Lane `5A` regression tests, Part 2: Herb field LT/fit/transplant/early harvest,
//! Breakthrough `confirm_bare`/heirloom unlock/`hoa_than_root_tier`/hooks, Quadratic trade-skill XP,
//! Combat settlement (`life_cost_years`, belt `fight_prep`, dup qty, tribulation `FORESEEN`/Wave 2+
//! diagram re-eval & lay-fuel guard, event/sect/provoke combat), Phù Bảo sealing preservation,
//! Talisman guards/`World in a Sleeve`, and Refining `linh_thach_khoang` + Stage-1 `dan_lo` + Cap #10
//! (`RC16-5A-03, 08, 12, 13, 14, 21, 22, 33, 34`).

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, WireError, WireRequest};
use sim_combat::compiler::{apply_diagram_payload_to_profile, compile_build_json};
use sim_combat::tribulation::{
    TribulationBossWave, TribulationRunParams, run_tribulation_arc_with_diagram,
};
use sim_combat::tribulation_rules::{bosses_for_step, compile_tribulation_boss, step_for_realm};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord, PersonDiagramRecord,
    PersonRecord, PlaceRecord, RegionRecord, SectRecord,
};
use sim_session::SimHost;
use sim_session::actions::observer::charge_formation_lay_fuel;
use sim_session::actions::refining::add_skill_xp;
use sim_session::views::fight::{
    CompileGraphs, FightCompileContext, get_or_compile_combat_env_arc,
    person_to_sim_build_full_with_ctx,
};
use sim_state::{Holder, MarketKey, MoneyCause};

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
    let mk_key = MarketKey("r1".to_owned());
    let mut mk_fields = OrdMap::new();
    mk_fields.insert("region_id".to_owned(), Value::String("r1".to_owned()));
    mk_fields.insert("regions".to_owned(), json!(["r1"]));
    host.db_mut().markets.insert(
        "mk:r1".to_owned(),
        MarketRecord {
            id: "mk:r1".to_owned(),
            fields: mk_fields,
        },
    );
    let _ = host.db_mut().ledger.mint(
        &Holder::Pool(mk_key),
        50_000.0,
        &MoneyCause::Custom("init_pool".into()),
    );
    let pl: PlaceRecord = serde_json::from_value(json!({
        "id": "l1", "name": "Home Peak", "kind": "abode", "region_id": "r1",
        "density": 2.0, "tile": [50, 50], "temp_c": 5.0, "rain_mm": 2200.0,
        "qi": {
            "land_density": 2.0,
            "shares": {"moc": 40.0, "hoa": 30.0, "kim": 15.0, "thuy": 10.0, "tho": 5.0},
            "abode": {"owner": "p1", "grade": 2, "state": "open"}
        }
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_place(lid(1), pl);
    for (n, name) in [(1, "Test Cultivator"), (2, "Spar Partner")] {
        let rec: PersonRecord = serde_json::from_value(json!({
            "id": format!("p{n}"), "name": name, "alive": true, "is_player": n == 1,
            "age": 25.0, "realm_index": realm, "level": hi, "level_peak": hi, "stage": 1,
            "tu_vi": 10.0, "vitality": 1.0, "birth_mode": "thien_dinh",
            "location_id": "l1", "home_id": "l1", "abode_grade": 2, "tree_points": 5,
            "linh_can": {"elements": {"moc": 70.0, "hoa": 65.0, "kim": 50.0}},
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
        .mint(&Holder::Player, 50_000.0, &MoneyCause::Custom("t".into()));
    host.session_mut().player_id = "p1".to_owned();
    host.session_mut().playthrough_mode = "continue".to_owned();
    Ok((host, g))
}

#[test]
fn rc16_5a_03_and_33_herb_seed_lt_fit_transplant_and_early_harvest() -> Res {
    let (mut host, g) = host_with_player(203, 1)?;
    // Pick a real herb whose seed_price > 0 and climate fits temp=50.0, rain=55.0.
    let (herb_id, seed_price) = g
        .items_herbs
        .herbs
        .iter()
        .find(|(_, _, h)| {
            h.seed_price > 0.0
                && h.rarity <= 2
                && (50.0 - h.temp_ideal).abs() <= h.temp_tol
                && (55.0 - h.rain_ideal).abs() <= h.rain_tol
        })
        .map(|(_, k, h)| (k.to_owned(), h.seed_price.round()))
        .ok_or("no plantable herb in GameData")?;
    let mk_key = MarketKey("r1".to_owned());
    let pool_before = host.db().ledger.balance(&Holder::Pool(mk_key.clone()));
    let player_before = host.db().ledger.balance(&Holder::Player);

    // 1. Fresh player with ZERO seed items plants via LT routed to regional market pool.
    assert_ack(&cmd(
        &mut host,
        Command::CraftAction {
            action: "plant".to_owned(),
            recipe_id: herb_id.clone(),
            target_item_id: None,
            qty: 1,
            herb_picks: None,
        },
    ));
    assert!(
        (player_before - host.db().ledger.balance(&Holder::Player) - seed_price).abs() < 1e-6,
        "expected exact seed_price LT paid"
    );
    assert!(
        (host.db().ledger.balance(&Holder::Pool(mk_key)) - pool_before - seed_price).abs() < 1e-6,
        "seed LT must route into regional market pool"
    );
    // RC16-5A-33: Batch harvest-all skips immature planted herb, while explicit plot 0 succeeds!
    assert_err(
        &cmd(
            &mut host,
            Command::CraftAction {
                action: "harvest".to_owned(),
                recipe_id: "all".to_owned(),
                target_item_id: None,
                qty: 1,
                herb_picks: None,
            },
        ),
        "not_mature",
    );
    assert_ack(&cmd(
        &mut host,
        Command::CraftAction {
            action: "harvest".to_owned(),
            recipe_id: "0".to_owned(),
            target_item_id: None,
            qty: 1,
            herb_picks: None,
        },
    ));
    let harvested_opt = host
        .db()
        .items
        .iter()
        .find(|(_, it)| {
            it.owner_id.as_deref() == Some("p1")
                && it.kind.as_deref() == Some("herb")
                && it.plot.is_none()
        })
        .map(|(_, it)| it.clone());
    let harvested = harvested_opt.ok_or("expected harvested herb item in inventory")?;
    assert!(
        harvested
            .origin_market
            .as_deref()
            .is_some_and(|m| !m.is_empty()),
        "harvested herb must stamp origin_market"
    );

    // 2. Transplant an unplanted aged herb preserves its age!
    let aged_herb: ItemRecord = serde_json::from_value(json!({
        "id": "i50", "kind": "herb", "template_id": herb_id, "owner_id": "p1",
        "qty": 1.0, "age": 12.5
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(50), aged_herb);
    host.db_mut().rebuild_indices();
    assert_ack(&cmd(
        &mut host,
        Command::CraftAction {
            action: "plant".to_owned(),
            recipe_id: herb_id.clone(),
            target_item_id: Some("i50".to_owned()),
            qty: 1,
            herb_picks: None,
        },
    ));
    let planted_aged = host
        .db()
        .items
        .iter()
        .find(|(_, it)| it.plot.as_ref().and_then(Value::as_i64) == Some(0))
        .map(|(_, it)| it.age.unwrap_or(0.0))
        .unwrap_or(0.0);
    assert!(
        (planted_aged - 12.5).abs() < 1e-6,
        "transplanted herb must preserve age (got {planted_aged})"
    );

    // 3. Unplantable climate (freezing desert temp_c=-20, rain_mm=0) refused with `unplantable_climate`.
    if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
        pl.temp_c = Some(-20.0);
        pl.rain_mm = Some(0.0);
    }
    assert_err(
        &cmd(
            &mut host,
            Command::CraftAction {
                action: "plant".to_owned(),
                recipe_id: herb_id,
                target_item_id: None,
                qty: 1,
                herb_picks: None,
            },
        ),
        "unplantable_climate",
    );
    Ok(())
}

#[test]
fn rc16_5a_08_confirm_bare_heirloom_unlock_hoa_than_clamp_and_hooks() -> Res {
    // 1. Unmet condition + held breakthrough pill -> confirm_bare: None returns needs_confirm,
    //    confirm_bare: Some(true) executes bare attempt without burning pill.
    let (mut host, g) = host_with_player(208, 1)?;
    let req_tag = g
        .realms
        .iter()
        .nth(2)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|er| er.get("item_tag"))
        .and_then(sim_data::DataVal::as_str)
        .unwrap_or("ket_dan_dan")
        .to_owned();
    let max_lv_r1 = sim_rules::cultivation::ladder::band(&g, 1)[1];
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.realm_index = 1;
        p.stage = 3;
        p.level = max_lv_r1;
        p.tu_vi = 1_000_000.0;
        p.bare_attempts = 0;
        p.insect_colonies = Some(json!([{
            "id": "col_1", "species_id": "thiet_khai", "tier": 3, "realm_index": 3,
            "population": 50, "count": 50, "mode": "dormant", "dormant": true,
            "heirloom_locked": true
        }]));
    }
    if let Some(pl) = host.db_mut().places.get_mut(lid(1)) {
        pl.density = Some(0.1);
        if let Some(qobj) = pl.qi.as_mut().and_then(Value::as_object_mut) {
            qobj.insert("land_density".to_owned(), json!(0.1));
        }
    }
    let pill: ItemRecord = serde_json::from_value(json!({
        "id": "i60", "kind": "pill", "template_id": req_tag, "owner_id": "p1",
        "qty": 1.0, "quality": 3
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(60), pill);
    host.db_mut().rebuild_indices();
    host.session_mut().tribulation_enabled = false;

    assert_err(
        &cmd(
            &mut host,
            Command::AttemptBreakthrough {
                pill_item_id: None,
                use_talisman: false,
                burn_life: None,
                confirm_bare: None,
            },
        ),
        "needs_confirm",
    );
    assert!(host.db().items.get(iid(60)).is_some());
    assert_ack(&cmd(
        &mut host,
        Command::AttemptBreakthrough {
            pill_item_id: None,
            use_talisman: false,
            burn_life: None,
            confirm_bare: Some(true),
        },
    ));
    assert!(
        host.db().items.get(iid(60)).is_some(),
        "confirm_bare must NOT consume the breakthrough pill"
    );

    // 2. Successful realm breakthrough unlocks heirloom_locked tier-3 colony (realm 1 -> 2, 3 <= 2+1).
    let (mut host_bt, g2) = host_with_player(1, 1)?;
    host_bt.session_mut().tribulation_enabled = false;
    let hi1 = sim_rules::cultivation::ladder::band(&g2, 1)[1];
    if let Some(pl) = host_bt.db_mut().places.get_mut(lid(1)) {
        pl.density = Some(3.0);
        if let Some(qobj) = pl.qi.as_mut().and_then(Value::as_object_mut) {
            qobj.insert("land_density".to_owned(), json!(3.0));
        }
    }
    let pill_hi: ItemRecord = serde_json::from_value(json!({
        "id": "i61", "kind": "pill", "template_id": req_tag, "owner_id": "p1",
        "qty": 1.0, "quality": 5
    }))
    .map_err(|e| e.to_string())?;
    host_bt.db_mut().upsert_item(iid(61), pill_hi);
    if let Some(p) = host_bt.db_mut().people.get_mut(pid(1)) {
        p.realm_index = 1;
        p.stage = 3;
        p.level = hi1;
        p.tu_vi = 1_000_000.0;
        p.insect_colonies = Some(json!([{
            "id": "col_1", "species_id": "thiet_khai", "tier": 3, "realm_index": 3,
            "population": 50, "count": 50, "mode": "dormant", "dormant": true,
            "heirloom_locked": true
        }]));
        p.linh_can = Some(json!({"elements": {"moc": 95.0}}));
        p.thien_phu = Some(sim_data::ThienPhuRecord {
            ngo_tinh: 100.0,
            can_cot: 100.0,
            than_hon: 100.0,
            khi_van: 100.0,
            dao_tam: 100.0,
            mi_luc: 50.0,
            nghi_luc: 100.0,
        });
    }
    host_bt.db_mut().rebuild_indices();
    // Try deterministic seeds until breakthrough succeeds cleanly.
    let mut unlocked = false;
    for s in 1_u64..40 {
        let (mut h2, _) = host_with_player(s, 1)?;
        h2.session_mut().tribulation_enabled = false;
        *h2.db_mut() = host_bt.db().clone();
        let rep = cmd(
            &mut h2,
            Command::AttemptBreakthrough {
                pill_item_id: Some("i61".to_owned()),
                use_talisman: false,
                burn_life: None,
                confirm_bare: None,
            },
        );
        if let Reply::ActionAck { message, .. } = rep
            && message.starts_with("succeeded")
        {
            let locked = h2
                .db()
                .people
                .get(pid(1))
                .and_then(|p| p.insect_colonies.as_ref()?.as_array()?.first())
                .and_then(|c| c.get("heirloom_locked")?.as_bool())
                .unwrap_or(true);
            assert!(
                !locked,
                "tier-3 heirloom colony must unlock on entering realm 2"
            );
            unlocked = true;
            break;
        }
    }
    assert!(unlocked, "expected successful breakthrough seed in 1..40");

    // 3. `hoa_than_root_tier` clamps 1..=5, preserves non-zero, and skips knowledge when sandbox_latched.
    let req_ht = g
        .realms
        .iter()
        .nth(4)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|er| er.get("item_tag"))
        .and_then(sim_data::DataVal::as_str)
        .unwrap_or("hoa_than_dan")
        .to_owned();
    let hi3 = sim_rules::cultivation::ladder::band(&g, 3)[1];
    let bar3 = sim_rules::cultivation::ladder::bar_cost(&g, 3);
    let mut verified_ht = false;
    for s in 1_u64..160 {
        let (mut h, _) = host_with_player(s, 3)?;
        h.session_mut().tribulation_enabled = false;
        h.db_mut()
            .world
            .w_observer_state
            .get_or_insert_with(Default::default)
            .insert("sandbox_latched".to_owned(), Value::Bool(true));
        if let Some(pl) = h.db_mut().places.get_mut(lid(1)) {
            pl.density = Some(4.0);
            if let Some(qobj) = pl.qi.as_mut().and_then(Value::as_object_mut) {
                qobj.insert("land_density".to_owned(), json!(4.0));
            }
        }
        let p_it: ItemRecord = serde_json::from_value(json!({
            "id": "i62", "kind": "pill", "template_id": req_ht, "owner_id": "p1",
            "qty": 1.0, "quality": 5
        }))
        .map_err(|e| e.to_string())?;
        h.db_mut().upsert_item(iid(62), p_it);
        if let Some(p) = h.db_mut().people.get_mut(pid(1)) {
            p.realm_index = 3;
            p.stage = 3;
            p.level = hi3;
            p.tu_vi = bar3 + 10_000.0;
            p.has_insight = Some(true);
            p.tam_ma = 0.0;
            p.hoa_than_root_tier = Some(2);
            p.linh_can =
                Some(json!({"elements": {"moc": 95.0, "hoa": 95.0, "kim": 95.0, "thuy": 95.0}}));
            p.thien_phu = Some(sim_data::ThienPhuRecord {
                ngo_tinh: 100.0,
                can_cot: 100.0,
                than_hon: 100.0,
                khi_van: 100.0,
                dao_tam: 100.0,
                mi_luc: 50.0,
                nghi_luc: 100.0,
            });
        }
        h.db_mut().rebuild_indices();
        let rep = cmd(
            &mut h,
            Command::AttemptBreakthrough {
                pill_item_id: Some("i62".to_owned()),
                use_talisman: false,
                burn_life: None,
                confirm_bare: None,
            },
        );
        if let Reply::ActionAck { message, .. } = rep
            && message.starts_with("succeeded")
        {
            let p1 = h.db().people.get(pid(1)).ok_or("p1 missing")?;
            assert_eq!(
                p1.hoa_than_root_tier,
                Some(2),
                "pre-existing non-zero hoa_than_root_tier must be preserved"
            );
            assert!(
                h.session().knowledge.get("hoa_than_root_tiers").is_none(),
                "sandbox_latched run must NOT record hoa_than_root_tiers"
            );
            verified_ht = true;
            break;
        }
    }
    assert!(verified_ht, "expected successful Hoa Than seed in 1..160");
    Ok(())
}

#[test]
fn rc16_5a_12_quadratic_trade_skill_xp_progression() -> Res {
    for sk in ["dan_dao", "luyen_khi", "phu_luc", "tran_phap", "ngu_thu"] {
        let mut p = PersonRecord::default();
        add_skill_xp(&mut p, sk, 100.0, 100.0, 9);
        let e1 = p
            .skills
            .as_ref()
            .and_then(|m| m.get(sk))
            .ok_or("missing skill")?;
        assert_eq!(e1.level, 1, "{sk}: 100 XP -> Lv.1");
        assert!(e1.xp.abs() < 1e-6);

        // Next level needs 200 XP (total 300).
        add_skill_xp(&mut p, sk, 150.0, 100.0, 9);
        assert_eq!(
            p.skills.as_ref().and_then(|m| m.get(sk)).map(|e| e.level),
            Some(1)
        );
        add_skill_xp(&mut p, sk, 50.0, 100.0, 9);
        assert_eq!(
            p.skills.as_ref().and_then(|m| m.get(sk)).map(|e| e.level),
            Some(2)
        );

        // Fresh 4,500 XP total -> exact Lv.9 with xp == 0.0 (`100 * (1+2+...+9) = 4500`).
        let mut p2 = PersonRecord::default();
        add_skill_xp(&mut p2, sk, 4_500.0, 100.0, 9);
        let e9 = p2
            .skills
            .as_ref()
            .and_then(|m| m.get(sk))
            .ok_or("missing skill")?;
        assert_eq!(e9.level, 9, "{sk}: 4500 XP -> Lv.9");
        assert!(e9.xp.abs() < 1e-6, "{sk}: xp at max_lv must be 0.0");
    }
    Ok(())
}

#[test]
fn rc16_5a_13_combat_belt_dup_qty_fight_prep_sect_duel_and_provoke_mercy() -> Res {
    let (mut host, g) = host_with_player(213, 2)?;
    let belt_recipe = g
        .items_recipes
        .recipes
        .iter()
        .find(|(_, _, r)| r.combat_belt.is_some())
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no combat belt pill")?;
    let pill: ItemRecord = serde_json::from_value(json!({
        "id": "i70", "kind": "pill", "template_id": belt_recipe, "owner_id": "p1", "qty": 1.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(70), pill);
    host.db_mut().rebuild_indices();

    // 1. Duplicate recipe-slug or ID+slug exceeding qty == 1 fails with `not_owned`.
    assert_err(
        &cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_combat_belt_pill".to_owned(),
                target_id: Some(format!("{belt_recipe},{belt_recipe}")),
                aux_id: None,
                flag: None,
            use_treasury_copay: false,
},
        ),
        "not_owned",
    );
    assert_err(
        &cmd(
            &mut host,
            Command::WorldMiscOp {
                op: "set_combat_belt_pill".to_owned(),
                target_id: Some(format!("i70,{belt_recipe}")),
                aux_id: None,
                flag: None,
            use_treasury_copay: false,
},
        ),
        "not_owned",
    );

    // 2. Clearing belt clears nested `extras["fight_prep"]["combat_belt_pill"]` too.
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.extras.insert(
            "fight_prep".to_owned(),
            json!({"combat_belt_pill": "i70", "situation": "ambush"}),
        );
    }
    assert_ack(&cmd(
        &mut host,
        Command::WorldMiscOp {
            op: "set_combat_belt_pill".to_owned(),
            target_id: Some(String::new()),
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
},
    ));
    assert!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p.extras.get("fight_prep")?.get("combat_belt_pill"))
            .is_none(),
        "clearing combat belt must also clear nested fight_prep.combat_belt_pill"
    );

    // 3. `open_provoke` runs real combat and raises `pending_mercy` when stronger player wins.
    if let Some(p2) = host.db_mut().people.get_mut(pid(2)) {
        p2.realm_index = 0;
        p2.level = 1;
        p2.stage = 0;
        p2.vitality = 0.5;
    }
    host.db_mut().event_store.flags.insert(
        "flag:p1|open_provoke_p2".to_owned(),
        sim_data::EventFlagRecord {
            id: "flag:p1|open_provoke_p2".to_owned(),
            kind: "flag".to_owned(),
            scope_id: "p1".to_owned(),
            name: "open_provoke_p2".to_owned(),
            value: Value::Bool(true),
            expires_season: Some(-1),
            ..sim_data::EventFlagRecord::default()
        },
    );
    assert_ack(&cmd(
        &mut host,
        Command::InteractNpc {
            target_id: "p2".to_owned(),
            verb: "greet".to_owned(),
            note: None,
        },
    ));
    assert!(
        host.session().pending_mercy.is_object(),
        "winning an open_provoke duel must open pending_mercy"
    );
    assert_ack(&cmd(
        &mut host,
        Command::ChooseMercy {
            fight_id: String::new(),
            action: "spare".to_owned(),
        },
    ));

    // 4. Sect Head challenge executes real sim-combat duel (weak head loses seat to stronger Elder).
    let sect: SectRecord = serde_json::from_value(json!({
        "id": "s1", "name": "Azure Peak", "status": "active", "kind": "minor",
        "leader_id": "p2", "hq_place_id": "l1"
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_sect(sid(1), sect);
    let _ = host.db_mut().set_person_sect(pid(1), Some(sid(1)));
    let _ = host.db_mut().set_person_sect(pid(2), Some(sid(1)));
    if let Some(p1) = host.db_mut().people.get_mut(pid(1)) {
        p1.sect_rank = Some("truong_lao".to_owned());
        p1.realm_index = 3;
        p1.level = 70;
    }
    if let Some(p2) = host.db_mut().people.get_mut(pid(2)) {
        p2.sect_rank = Some("tong_chu".to_owned());
        p2.realm_index = 0;
        p2.level = 1;
    }
    let skey = sim_world::sects::members::standing_key(sid(1), pid(1));
    host.db_mut().standing.insert(
        skey.clone(),
        sim_data::StandingRecord {
            id: skey,
            sect: "s1".to_owned(),
            person: "p1".to_owned(),
            standing: 80.0,
            contribution: 2500.0,
            extras: OrdMap::new(),
        },
    );
    host.db_mut().rebuild_indices();
    assert_ack(&cmd(
        &mut host,
        Command::ChallengeSectHead {
            sect_id: Some("s1".to_owned()),
        },
    ));
    assert_eq!(
        host.db()
            .sects
            .get(sid(1))
            .and_then(|s| s.leader_id.as_deref()),
        Some("p1"),
        "stronger Elder must win Sect Head duel via real sim-combat"
    );
    Ok(())
}

#[test]
fn rc16_5a_14_phu_bao_sealing_preserves_source_item_on_finish() -> Res {
    let (mut host, _g) = host_with_player(214, 2)?;
    let src_tal: ItemRecord = serde_json::from_value(json!({
        "id": "i80", "kind": "talisman", "template_id": "hoa_cau", "owner_id": "p1",
        "qty": 2.0, "tier": 2, "is_phu_bao": false
    }))
    .map_err(|e| e.to_string())?;
    let mat_it: ItemRecord = serde_json::from_value(json!({
        "id": "i81", "kind": "material", "template_id": "tinh_thiet", "owner_id": "p1",
        "qty": 10.0, "rarity": 3, "value": 400.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(80), src_tal);
    host.db_mut().upsert_item(iid(81), mat_it);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.known_talisman_patterns = vec![json!("phu_bao_t2")];
        p.techniques.insert(
            "tech_answering_cut".to_owned(),
            sim_data::PersonTechRecord {
                layer: Some(5),
                def: Some(Arc::new(sim_data::PersonTechDefRecord {
                    abilities: vec![sim_data::ItemAbilityEntry {
                        ability_id: "answering-cut".to_owned(),
                        unlock_layer: 1.0,
                    }],
                    ..sim_data::PersonTechDefRecord::default()
                })),
                ..sim_data::PersonTechRecord::default()
            },
        );
        let mut sk = OrdMap::new();
        sk.insert(
            "phu_luc".to_owned(),
            sim_data::SkillEntryRecord { level: 6, xp: 0.0 },
        );
        p.skills = Some(sk);
    }
    host.db_mut().rebuild_indices();

    assert_ack(&cmd(
        &mut host,
        Command::RefiningOp {
            op: "multi_begin".to_owned(),
            item_id: Some("i80".to_owned()),
            recipe_id: Some("seal_phu_bao".to_owned()),
            tier: Some(3),
            material_ids: vec!["i81".to_owned(); 4],
            extra_key: Some("answering-cut".to_owned()),
            variant_elem: None,
            bound: None,
        },
    ));
    // Step through until sealing_job completes (success or failure).
    for _ in 0..8 {
        let has_job = host
            .db()
            .people
            .get(pid(1))
            .and_then(|p| p.sealing_job.as_ref())
            .is_some();
        if !has_job {
            break;
        }
        host.session_mut().season_time_used = 0.0;
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.season_time_used = Some(0.0);
        }
        let _ = cmd(
            &mut host,
            Command::RefiningOp {
                op: "multi_step".to_owned(),
                item_id: None,
                recipe_id: None,
                tier: None,
                material_ids: Vec::new(),
                extra_key: None,
                variant_elem: None,
                bound: None,
            },
        );
    }
    let surviving = host
        .db()
        .items
        .get(iid(80))
        .ok_or("source item i80 must NOT be destroyed by Phù Bảo sealing!")?;
    assert_eq!(surviving.qty, Some(2.0));
    assert_eq!(surviving.reserved, Some(false));
    Ok(())
}

#[test]
fn rc16_5a_21_talisman_guard_validation_and_world_in_a_sleeve_slot_cap() -> Res {
    let (mut host, g) = host_with_player(221, 1)?;
    let tal_tpl = g
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            t.fields
                .get("category")
                .or_else(|| t.fields.get("kind"))
                .and_then(sim_data::DataVal::as_str)
                == Some("combat")
        })
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "hoa_cau".to_owned());
    let unslotted: ItemRecord = serde_json::from_value(json!({
        "id": "i90", "kind": "talisman", "template_id": tal_tpl, "owner_id": "p1", "qty": 2.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(90), unslotted);
    host.db_mut().rebuild_indices();

    // Unslotted item & OOB slot_index refused with `not_slotted` and 0 mutations.
    assert_err(
        &cmd(
            &mut host,
            Command::TalismanOp {
                op: "set_talisman_guard".to_owned(),
                item_id: Some("i90".to_owned()),
                pattern_id: Some("always".to_owned()),
                slot_index: None,
                flag: None,
            },
        ),
        "not_slotted",
    );
    assert!(
        host.db()
            .items
            .get(iid(90))
            .and_then(|it| it.default_guard.as_ref())
            .is_none()
    );
    assert_err(
        &cmd(
            &mut host,
            Command::TalismanOp {
                op: "set_talisman_guard".to_owned(),
                item_id: None,
                pattern_id: Some("always".to_owned()),
                slot_index: Some(9999),
                flag: None,
            },
        ),
        "not_slotted",
    );
    assert!(
        host.db()
            .people
            .get(pid(1))
            .and_then(|p| p.extras.get("combat_talisman_guards"))
            .is_none()
    );

    // `"World in a Sleeve"` grants +1 combat talisman slot in `slot_talisman`.
    let base_cap = sim_rules::crafting::talismans::fight_stock_cap(None, &g).max(1) as usize;
    let combat_tpls: Vec<String> = g
        .crafting_talismans
        .talismans
        .iter()
        .filter(|(_, _, t)| {
            let cat = if t.category.is_empty() {
                t.fields
                    .get("category")
                    .and_then(sim_data::DataVal::as_str)
                    .unwrap_or("")
            } else {
                t.category.as_str()
            };
            let dual = t
                .fields
                .get("dual_use_combat")
                .and_then(sim_data::DataVal::as_bool)
                .unwrap_or(false);
            cat == "slotted_combat" || dual
        })
        .map(|(_, k, _)| k.to_owned())
        .collect();
    let sleeve_way = g.dao_ways.iter().find_map(|(_, wid, w)| {
        let has_sleeve = w.nodes.iter().any(|n| {
            n.effect
                .as_deref()
                .is_some_and(|e| sim_rules::dao::base_effect_name(e) == "World in a Sleeve")
        });
        has_sleeve.then(|| (wid.to_owned(), w.nodes.len()))
    });
    if let Some((wid, node_cnt)) = sleeve_way
        && !combat_tpls.is_empty()
    {
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.realm_index = 2;
        }
        let tpl_for = |slot_i: u32| -> (&str, u32) {
            let idx = (slot_i as usize) % combat_tpls.len();
            let tier = (slot_i / combat_tpls.len() as u32) + 1;
            (combat_tpls[idx].as_str(), tier)
        };
        for slot_i in 0..=(base_cap as u32) {
            let (tpl, tier) = tpl_for(slot_i);
            let it: ItemRecord = serde_json::from_value(json!({
                "id": format!("i{}", 100 + slot_i), "kind": "talisman",
                "template_id": tpl, "tier": tier, "owner_id": "p1", "qty": 2.0
            }))
            .map_err(|e| e.to_string())?;
            host.db_mut().upsert_item(iid(100 + slot_i), it);
        }
        host.db_mut().rebuild_indices();
        for slot_i in 0..(base_cap as u32) {
            let (tpl, _) = tpl_for(slot_i);
            assert_ack(&cmd(
                &mut host,
                Command::CraftAction {
                    action: "slot_talisman".to_owned(),
                    recipe_id: tpl.to_owned(),
                    target_item_id: Some(format!("i{}", 100 + slot_i)),
                    qty: 1,
                    herb_picks: None,
                },
            ));
        }
        let (extra_tpl, _) = tpl_for(base_cap as u32);
        // Without World in a Sleeve, the (base_cap + 1)-th slot fails.
        assert_err(
            &cmd(
                &mut host,
                Command::CraftAction {
                    action: "slot_talisman".to_owned(),
                    recipe_id: extra_tpl.to_owned(),
                    target_item_id: Some(format!("i{}", 100 + base_cap as u32)),
                    qty: 1,
                    herb_picks: None,
                },
            ),
            "pouch_full",
        );
        // Grant World in a Sleeve via way_nodes_open -> +1 slot succeeds!
        let open_indices: Vec<usize> = (0..node_cnt).collect();
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            p.way_nodes_open = Some(json!({ wid: open_indices }));
        }
        assert_ack(&cmd(
            &mut host,
            Command::CraftAction {
                action: "slot_talisman".to_owned(),
                recipe_id: extra_tpl.to_owned(),
                target_item_id: Some(format!("i{}", 100 + base_cap as u32)),
                qty: 1,
                herb_picks: None,
            },
        ));
    }
    Ok(())
}

#[test]
fn rc16_5a_22_skip_linh_thach_khoang_by_template_and_stage1_dan_lo() -> Res {
    let (mut host, g) = host_with_player(222, 2)?;
    // 1. Auto-picker skips `linh_thach_khoang` even when its instance ID is `"i99"`.
    let forbidden: ItemRecord = serde_json::from_value(json!({
        "id": "i99", "kind": "material", "template_id": "linh_thach_khoang",
        "owner_id": "p1", "qty": 10.0, "rarity": 4, "value": 900.0
    }))
    .map_err(|e| e.to_string())?;
    let valid_mat: ItemRecord = serde_json::from_value(json!({
        "id": "i98", "kind": "material", "template_id": "tinh_thiet",
        "owner_id": "p1", "qty": 10.0, "rarity": 3, "value": 500.0
    }))
    .map_err(|e| e.to_string())?;
    let gear: ItemRecord = serde_json::from_value(json!({
        "id": "i97", "kind": "artifact", "name": "Iron Blade", "base": "phi_kiem", "element": "kim",
        "owner_id": "p1", "qty": 1.0, "tier": 0, "rarity": 2, "value": 100.0
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(99), forbidden);
    host.db_mut().upsert_item(iid(98), valid_mat);
    host.db_mut().upsert_item(iid(97), gear);
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        let mut sk = OrdMap::new();
        sk.insert(
            "luyen_khi".to_owned(),
            sim_data::SkillEntryRecord { level: 6, xp: 0.0 },
        );
        p.skills = Some(sk);
    }
    host.db_mut().rebuild_indices();
    assert_ack(&cmd(
        &mut host,
        Command::CraftAction {
            action: "tier_raise".to_owned(),
            recipe_id: "i97".to_owned(),
            target_item_id: Some("i97".to_owned()),
            qty: 1,
            herb_picks: None,
        },
    ));
    assert_eq!(
        host.db().items.get(iid(99)).and_then(|i| i.qty),
        Some(10.0),
        "linh_thach_khoang must never be auto-picked or consumed"
    );

    // 2. Unfinished Stage-1 `dan_lo` stands at l1 -> brewing with Cap #10 `qty == 2` succeeds
    //    independently without gating on completed kiln.
    host.session_mut().season_time_used = 0.0;
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.season_time_used = Some(0.0);
    }
    host.db_mut().great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 1,
            standing_state: "intact".to_owned(),
            owner_player_id: Some("p1".to_owned()),
            ..GreatProjectRecord::default()
        },
    );
    let rec_opt = g
        .items_recipes
        .recipes
        .iter()
        .find(|(_, _, r)| {
            !r.ingredients.is_empty() && r.ingredients.iter().all(|i| !i.usual.is_empty())
        })
        .map(|(_, k, r)| (k.to_owned(), r.clone()));
    if let Some((rec_id, rec)) = rec_opt {
        for (idx, ing) in rec.ingredients.iter().enumerate() {
            let next_i = 120_u32 + idx as u32;
            let h_it: ItemRecord = serde_json::from_value(json!({
                "id": format!("i{next_i}"), "kind": "herb", "template_id": ing.usual,
                "owner_id": "p1", "qty": 4.0, "age": 120.0
            }))
            .map_err(|e| e.to_string())?;
            host.db_mut().upsert_item(iid(next_i), h_it);
        }
        // Enable Cap #10 (`tree_nodes` or unlocked capability).
        if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
            let mut sk = p.skills.clone().unwrap_or_default();
            sk.insert(
                "dan_dao".to_owned(),
                sim_data::SkillEntryRecord { level: 5, xp: 0.0 },
            );
            p.skills = Some(sk);
            p.capabilities = Some(json!([10]));
        }
        host.db_mut().rebuild_indices();
        let before_pills = host
            .db()
            .items
            .iter()
            .filter(|(_, it)| {
                it.owner_id.as_deref() == Some("p1")
                    && it.kind.as_deref() == Some("pill")
                    && it.template_id.as_deref() == Some(rec_id.as_str())
            })
            .count();
        assert_ack(&cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: rec_id.clone(),
                target_item_id: None,
                qty: 2,
                herb_picks: None,
            },
        ));
        let after_pills = host
            .db()
            .items
            .iter()
            .filter(|(_, it)| {
                it.owner_id.as_deref() == Some("p1")
                    && it.kind.as_deref() == Some("pill")
                    && it.template_id.as_deref() == Some(rec_id.as_str())
            })
            .count();
        assert!(
            after_pills > before_pills,
            "Cap #10 qty=2 craft under Stage-1 dan_lo must succeed"
        );
    }
    Ok(())
}

#[test]
fn rc16_5a_34_tribulation_wave2_diagram_reeval_and_rule9a_lay_fuel_guard() -> Res {
    let (mut host, g) = host_with_player(234, 0)?;
    // 1. Find a diagram with an `adj_mod` node and >= 4 nodes, and test Rule 9a lay-fuel guard
    //    when realm-0 `slots_cap == 3` is exceeded by 4+ placed arts at max diagram level.
    let (diag_id, diag_nodes) = g
        .crafting_diagrams
        .diagrams
        .iter()
        .find_map(|(_, did, d)| {
            let nodes = d.fields.get("nodes")?.as_list()?;
            let has_adj = nodes
                .iter()
                .any(|n| n.get("rule").and_then(|r| r.get("type")?.as_str()) == Some("adj_mod"));
            (has_adj && nodes.len() >= 4).then(|| (did.to_owned(), nodes.len()))
        })
        .ok_or("no diagram with adj_mod node and >=4 nodes in GameData")?;
    let bal_before = host.db().ledger.balance(&Holder::Player);
    // Construct an over-occupancy diagram (4+ distinct arts > realm 0 slots_cap 3 -> Rule 9a refuses!).
    let over_placement: Vec<String> = (0..diag_nodes).map(|i| format!("fake_art_{i}")).collect();
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.known_diagrams = vec![json!({"id": diag_id.clone(), "level": 5})];
        p.diagram = Some(PersonDiagramRecord {
            id: diag_id.clone(),
            diagram_id: Some(diag_id.clone()),
            level: 5,
            lay: true,
            placement: over_placement,
            ..PersonDiagramRecord::default()
        });
        let mut sk = OrdMap::new();
        sk.insert(
            "tran_phap".to_owned(),
            sim_data::SkillEntryRecord { level: 9, xp: 0.0 },
        );
        p.skills = Some(sk);
    }
    let charged = charge_formation_lay_fuel(host.db_mut(), &g, pid(1), false, true);
    assert!(
        !charged,
        "charge_formation_lay_fuel must NOT burn LT when Rule 9a occupancy fails"
    );
    assert!(
        (host.db().ledger.balance(&Holder::Player) - bal_before).abs() < 1e-6,
        "0 LT must be burned on Rule 9a rejection"
    );

    // 2. Multi-wave tribulation with `run_tribulation_arc_with_diagram` re-evaluates Wave 2+
    //    after a 1-stock talisman depletes in Wave 1 (and stale `phu_bao.gate_conds` cleared).
    let (k, lib) = get_or_compile_combat_env_arc(&g)?;
    let tal_tpl = g
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, t)| {
            t.fields
                .get("category")
                .or_else(|| t.fields.get("kind"))
                .and_then(sim_data::DataVal::as_str)
                == Some("combat")
        })
        .map(|(_, k, _)| k.to_owned())
        .unwrap_or_else(|| "hoa_cau".to_owned());
    let tal_it: ItemRecord = serde_json::from_value(json!({
        "id": "i150", "kind": "talisman", "template_id": tal_tpl, "owner_id": "p1",
        "qty": 1.0, "tier": 1
    }))
    .map_err(|e| e.to_string())?;
    host.db_mut().upsert_item(iid(150), tal_it);
    let art_id = format!("tal:{tal_tpl}:t1");
    let mut placement = vec![String::new(); diag_nodes];
    placement[0] = art_id.clone();
    if let Some(p) = host.db_mut().people.get_mut(pid(1)) {
        p.realm_index = 2;
        p.slotted_talismans = Some(json!([{"item_id": "i150", "template_id": tal_tpl, "tier": 1}]));
        p.diagram = Some(PersonDiagramRecord {
            id: diag_id.clone(),
            diagram_id: Some(diag_id),
            level: 1,
            lay: true,
            placement,
            ..PersonDiagramRecord::default()
        });
        p.extras
            .insert("fight_prep".to_owned(), json!({"situation": "ambush"}));
    }
    host.db_mut().rebuild_indices();
    let p_snap = host.db().people.get(pid(1)).cloned().ok_or("p1 missing")?;
    let mut bf = person_to_sim_build_full_with_ctx(
        &p_snap,
        host.db(),
        &g,
        CompileGraphs::default(),
        FightCompileContext {
            situation: Some("foreseen"),
            exclude_belt_pills: true,
            prep_preset_override: Some("foreseen"),
            ..FightCompileContext::default()
        },
    );
    let diag_pay = bf.as_object_mut().and_then(|o| o.remove("diagram"));
    assert!(
        diag_pay.is_some(),
        "tribulation forced FORESEEN must emit diagram payload despite stale ambush extra"
    );
    let player_base = compile_build_json(&k, &lib, &bf)?;
    let step = step_for_realm(&g, 2).ok_or("no tribulation step for realm 2")?;
    let pool = bosses_for_step(&g, &step.id);
    let b0 = pool.first().ok_or("empty boss pool")?;
    let bp = compile_tribulation_boss(b0, 2, 0.25, &k, &lib)?;
    let waves = vec![
        TribulationBossWave {
            boss_id: b0.id.clone(),
            profile: bp.clone(),
        },
        TribulationBossWave {
            boss_id: b0.id.clone(),
            profile: bp,
        },
    ];
    let mut stock = OrdMap::new();
    stock.insert(art_id.clone(), 1);
    let mut wave_calls = Vec::new();
    let res = run_tribulation_arc_with_diagram(
        &player_base,
        &waves,
        &TribulationRunParams {
            world_seed: 234,
            tribulation_id: 9001,
            start_vitality: 1.0,
            stock: stock.clone(),
            run_remaining: stock,
            ..TribulationRunParams::default()
        },
        &k,
        |wave_player, k_wave| {
            let rem_stock = wave_player
                .arts
                .iter()
                .find(|a| a.base.id == art_id)
                .map_or(0, |a| a.base.talisman_stock);
            if let Some(ref dp) = diag_pay {
                let _ = apply_diagram_payload_to_profile(&k, &lib, wave_player, dp);
            }
            wave_calls.push((k_wave, rem_stock, wave_player.phu_bao.gate_conds.len()));
        },
    );
    assert!(
        !wave_calls.is_empty(),
        "diagram_apply_fn must be called on every executed wave"
    );
    assert_eq!(wave_calls[0].0, 1);
    if res.waves.len() >= 2 {
        assert_eq!(wave_calls[1].0, 2);
        assert_eq!(
            wave_calls[1].2, 0,
            "stale phu_bao.gate_conds must stay cleared when no Phù Bảo is armed"
        );
    }
    Ok(())
}
