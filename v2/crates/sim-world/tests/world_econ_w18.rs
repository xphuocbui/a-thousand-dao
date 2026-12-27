//! Wave 18 Sub-Lane `3A-world-econ` mandatory P1 regression suite (`sim-world`).
//!
//! Covers all 4 canonical `3A` RCs (`RC18-3A-01..04`) and contracts `IC-W18-M1-01` / `IC-W18-M2-01`.

#[path = "common/econ_prune.rs"]
mod common;

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, ProvinceId, RegionId};
use sim_data::records_world::ProvinceNeighbourEntry;
use sim_data::{
    FsAssetSource, GameData, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_world::economy::goods::{GoodsCatalogue, class_unit_value};
use sim_world::economy::{
    bulk_buy, bulk_sell, economy_config, init_economy_from_gd, is_non_fungible, market_unit_price,
    s1_begin_season, s7_economy,
};

use self::common::{id_or_min, make_sandbox_db, must_parse};

trait Must<T> {
    fn must(self) -> T;
}

impl<T> Must<T> for Option<T> {
    fn must(self) -> T {
        self.unwrap_or_else(|| unreachable!())
    }
}

impl<T, E> Must<T> for Result<T, E> {
    fn must(self) -> T {
        self.unwrap_or_else(|_| unreachable!())
    }
}

fn load_gd() -> GameData {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(&dir, None)).must();
    init_economy_from_gd(&gd);
    gd
}

fn seed_heads(db: &mut WorldDb, loc: &str, heads: [usize; 5]) {
    let existing: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    for pid in existing {
        if let Some(p) = db.people.get_mut(pid) {
            p.alive = false;
        }
    }
    let mut next_id = 100_u32;
    for (rl, &cnt) in heads.iter().enumerate() {
        for _ in 0..cnt {
            let pid: PersonId = id_or_min(next_id);
            next_id += 1;
            db.upsert_person(
                pid,
                PersonRecord {
                    id: pid.to_string(),
                    name: format!("Cult_{next_id}"),
                    alive: true,
                    is_player: false,
                    realm_index: rl as i64,
                    location_id: Some(loc.to_owned()),
                    ..PersonRecord::default()
                },
            );
        }
    }
}

fn live_raw_classes(ore1_s: f64, ore2_s: f64) -> Value {
    json!({
        "beast1": {"kind": "beast", "p": 1.0, "s": 200.0, "bs": 0.6, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0},
        "beast2": {"kind": "beast", "p": 1.0, "s": 200.0, "bs": 0.4, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0},
        "herb1": {"kind": "herb", "p": 1.0, "s": 200.0, "bs": 0.5, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0},
        "herb2": {"kind": "herb", "p": 1.0, "s": 200.0, "bs": 0.3, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0},
        "herb3": {"kind": "herb", "p": 1.0, "s": 200.0, "bs": 0.2, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0},
        "ore1": {"kind": "ore", "p": 1.0, "s": ore1_s, "bs": 0.6, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0},
        "ore2": {"kind": "ore", "p": 1.0, "s": ore2_s, "bs": 0.4, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0},
        "special1": {"kind": "special", "p": 1.0, "s": 200.0, "bs": 0.6, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0},
        "special2": {"kind": "special", "p": 1.0, "s": 200.0, "bs": 0.4, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0}
    })
}

#[test]
fn rc18_3a_01_crafted_legacy_v1_stock_vs_s_guard() {
    let _gd = load_gd();
    let (mut db, p1_opt, _, _, _, _) = make_sandbox_db(true);
    let p1 = p1_opt.must();
    db.ledger.seed_balance(&Holder::Player, 50_000.0);
    s1_begin_season(&mut db, 200, 0, 800);

    // Raw v1 crafted records (`stock` = warehouse inventory, `s` = prior-season flow, no `supply_last`).
    if let Some(m) = db.markets.get_mut("mk:s1") {
        m.fields.insert(
            "crafted".to_owned(),
            json!({
                "artifact2": {"kind": "artifact", "p": 1.0, "stock": 0.0, "s": 102.0, "plan": 0.0, "d_min": 10.0},
                "pill1": {"kind": "pill", "p": 1.0, "stock": 60.9, "s": 257.7, "plan": 0.0, "d_min": 10.0},
                "artifact6": {"kind": "artifact", "p": 1.0, "stock": 82.9, "s": 0.0, "plan": 0.0, "d_min": 20.0}
            }),
        );
    }

    // 1. `artifact2` has `stock = 0.0` (despite `s = 102.0`) -> MUST fail `out_of_stock`.
    let a2_res = bulk_buy(&mut db, p1, "l1", "artifact2", 1, 0.0);
    assert!(
        !a2_res.ok && a2_res.reason == "out_of_stock",
        "legacy v1 artifact2 with stock=0.0 must fail out_of_stock, got {a2_res:?}"
    );

    // 2. `pill1` has `stock = 60.9` vs `s = 257.7`; cap MUST follow `stock`, not `s`.
    let pill1_uval = class_unit_value("pill1").must();
    let max_from_stock = (60.9 / pill1_uval).floor() as i64;
    let max_from_s = (257.7 / pill1_uval).floor() as i64;
    assert!(max_from_stock >= 1 && max_from_s > max_from_stock + 2);
    let over_pill = bulk_buy(&mut db, p1, "l1", "pill1", max_from_stock + 1, 0.0);
    assert!(
        !over_pill.ok && over_pill.reason == "out_of_stock",
        "legacy v1 pill1 buy exceeding stock ({max_from_stock} units) must fail out_of_stock, got {over_pill:?}"
    );
    let ok_pill = bulk_buy(&mut db, p1, "l1", "pill1", max_from_stock, 0.0);
    assert!(
        ok_pill.ok,
        "legacy v1 pill1 buy within stock ({max_from_stock} units) must succeed, got {ok_pill:?}"
    );

    // 3. Inter-market crafted flows MUST NOT export phantom stock from legacy v1 `s` when `stock = 0.0`.
    let r2: RegionId = must_parse("r2");
    let l2: PlaceId = id_or_min(2);
    let v2: ProvinceId = id_or_min(2);
    db.regions.insert_with_id(
        r2,
        RegionRecord {
            id: "r2".to_owned(),
            name: "East".to_owned(),
            holder: Some(json!("s2")),
            places: vec!["l2".to_owned()],
            ..RegionRecord::default()
        },
    );
    if let Some(p1_prov) = db.provinces.get_mut(id_or_min::<ProvinceId>(1)) {
        p1_prov.neighbours.push(ProvinceNeighbourEntry {
            province: "v2".to_owned(),
            border: 1,
        });
    }
    db.provinces.insert_with_id(
        v2,
        ProvinceRecord {
            id: "v2".to_owned(),
            key: "prov_2".to_owned(),
            name: "East Prov".to_owned(),
            region_id: "r2".to_owned(),
            neighbours: vec![ProvinceNeighbourEntry {
                province: "v1".to_owned(),
                border: 1,
            }],
            ..ProvinceRecord::default()
        },
    );
    db.places.insert_with_id(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "East Market".to_owned(),
            kind: Some("city".to_owned()),
            region_id: Some("r2".to_owned()),
            province_id: Some("v2".to_owned()),
            holder: Some(json!("s2")),
            market: Some(true),
            tile: Some(json!([10.0, 0.0])),
            ..PlaceRecord::default()
        },
    );
    if let Some(l1_pl) = db.places.get_mut(id_or_min::<PlaceId>(1)) {
        l1_pl.tile = Some(json!([0.0, 0.0]));
    }
    let mut m2_fields = OrdMap::new();
    for (k, v) in [
        ("id", json!("mk:s2")),
        ("sect_id", json!("s2")),
        ("regions", json!({"r2": {"acc": 1.0}})),
        ("pool_start_of_season", json!(50_000.0)),
        ("classes", live_raw_classes(200.0, 200.0)),
        (
            "crafted",
            json!({
                "artifact2": {"kind": "artifact", "p": 1.8, "s": 0.0, "supply_last": 0.0, "d": 50.0, "d_min": 10.0, "plan": 0.0},
                "artifact6": {"kind": "artifact", "p": 1.0, "stock": 82.9, "s": 0.0, "plan": 0.0, "d_min": 20.0}
            }),
        ),
    ] {
        m2_fields.insert(k.to_owned(), v);
    }
    db.markets.insert(
        "mk:s2".to_owned(),
        MarketRecord {
            id: "mk:s2".to_owned(),
            fields: m2_fields,
        },
    );
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 60_000.0);
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    // Keep `mk:s1.artifact2` low-price (`p = 0.7`) with legacy `stock = 0.0, s = 500.0`.
    if let Some(m1) = db.markets.get_mut("mk:s1") {
        m1.fields
            .insert("classes".to_owned(), live_raw_classes(200.0, 200.0));
        m1.fields.insert(
            "crafted".to_owned(),
            json!({
                "artifact2": {"kind": "artifact", "p": 0.7, "stock": 0.0, "s": 500.0, "plan": 0.0, "d": 10.0, "d_min": 10.0},
                "artifact6": {"kind": "artifact", "p": 1.0, "stock": 82.9, "s": 0.0, "plan": 0.0, "d_min": 20.0}
            }),
        );
    }
    // Zero living cultivators in `r1`/`r2`? Keep `p2` at realm 1 so `artifact6` (`rl 4`) has `d = 0.0`.
    let mut cfg = economy_config().clone();
    cfg.links.enabled = true;
    cfg.links.crafted_enabled = true;
    let _ = s7_economy(&mut db, &cfg, None);

    let m1_cr = db.markets.get("mk:s1").must().fields.get("crafted").must();
    assert_eq!(
        m1_cr["artifact2"]["exp"].as_f64().unwrap_or(-1.0),
        0.0,
        "legacy v1 artifact2 (stock=0.0, s=500.0) must NOT export phantom stock"
    );
    // 4. `artifact6` warehouse stock (`82.9`) MUST be preserved across Season 1 (only ~1% spoilage, never wiped to 0.0).
    let a6_s_after = m1_cr["artifact6"]["s"].as_f64().unwrap_or(0.0);
    assert!(
        a6_s_after > 75.0 && a6_s_after <= 82.9 + 1e-6,
        "legacy v1 artifact6 warehouse stock 82.9 must be preserved on Season 1, got {a6_s_after}"
    );
    assert!(
        m1_cr["artifact6"].get("stock").is_none(),
        "normalized crafted record must remove legacy stock key"
    );
    assert!(
        m1_cr["artifact6"].get("supply_last").is_some(),
        "normalized crafted record must persist supply_last"
    );
}

#[test]
fn rc18_3a_02_tier1_bulk_artifacts_exclude_tier2_and_mint_real_stats() {
    let gd = load_gd();
    let cat = GoodsCatalogue::from_game_data(&gd);

    // 1. `class_good("artifact2".."artifact3")` strictly satisfy `tier <= 1 && grade <= 2`; phantom `artifact1` is absent (`RC19-3A-04`).
    assert!(
        cat.class_good("artifact1").is_none(),
        "phantom artifact1 must not exist (`RC19-3A-04`)"
    );
    for cid in ["artifact2", "artifact3"] {
        let g = cat.class_good(cid).must();
        assert_eq!(g.item_kind, "artifact");
        assert!(
            g.tier <= 1 && g.grade <= 2,
            "{cid} must be Tier-1 common gear, got tier={} grade={}",
            g.tier,
            g.grade
        );
    }

    // 2. `class_good("artifact4".."artifact6")` are `None`, while macro `class_unit_value` keeps authored Tier-4..6 scale.
    for (cid, min_v) in [
        ("artifact4", 1_500.0),
        ("artifact5", 8_000.0),
        ("artifact6", 60_000.0),
    ] {
        assert!(
            cat.class_good(cid).is_none(),
            "{cid} must be excluded from Tier-1 bulk class_good"
        );
        let v = cat.class_unit_value(cid).must();
        assert!(
            v >= min_v,
            "{cid} macro class_unit_value {v} must be >= {min_v}"
        );
        assert!(
            cat.crafted_classes().iter().any(|c| c == cid),
            "crafted_classes() must retain {cid} for macro seeding"
        );
    }

    // 3. `bulk_buy` rejects `artifact4..6` even when heavily stocked with explicit `v_ref`.
    let (mut db, p1_opt, _, _, _, _) = make_sandbox_db(true);
    let p1 = p1_opt.must();
    db.ledger.seed_balance(&Holder::Player, 2_000_000.0);
    if let Some(m) = db.markets.get_mut("mk:s1") {
        m.fields.insert(
            "crafted".to_owned(),
            json!({
                "artifact2": {"kind": "artifact", "p": 1.0, "s": 50_000.0, "d": 500.0, "d_min": 10.0},
                "artifact3": {"kind": "artifact", "p": 1.0, "s": 50_000.0, "d": 500.0, "d_min": 10.0},
                "artifact4": {"kind": "artifact", "p": 1.0, "s": 500_000.0, "v_ref": 3_360.0},
                "artifact5": {"kind": "artifact", "p": 1.0, "s": 500_000.0, "v_ref": 19_000.0},
                "artifact6": {"kind": "artifact", "p": 1.0, "s": 500_000.0, "v_ref": 125_400.0}
            }),
        );
    }
    for cid in ["artifact4", "artifact5", "artifact6"] {
        assert!(market_unit_price(&db, "l1", cid, true).is_none());
        let res = bulk_buy(&mut db, p1, "l1", cid, 1, 0.0);
        assert!(
            !res.ok && res.reason == "not_for_sale",
            "heavily stocked {cid} with v_ref must be rejected not_for_sale, got {res:?}"
        );
    }

    // 4. `bulk_buy` on `artifact2` and `artifact3` mints real combat-usable common gear that `bulk_sell` accepts.
    for cid in ["artifact2", "artifact3"] {
        let buy = bulk_buy(&mut db, p1, "l1", cid, 1, 0.0);
        assert!(buy.ok, "bulk_buy {cid} failed: {buy:?}");
        let owned = db.items_by_owner("p1");
        assert_eq!(owned.len(), 1);
        let iid = owned[0];
        let it = db.items.get(iid).must();
        let atk = it.attack.unwrap_or(0.0);
        let def = it.defense.unwrap_or(0.0);
        assert!(
            atk > 0.0 || def > 0.0,
            "{cid} bought artifact must have rolled baseline combat stats, got atk={atk} def={def}"
        );
        assert!(
            it.extras
                .get("damage_type")
                .and_then(Value::as_str)
                .is_some_and(|s| !s.is_empty()),
            "{cid} bought artifact must stamp damage_type"
        );
        assert!(
            it.extras
                .get("weight")
                .and_then(Value::as_i64)
                .is_some_and(|w| w > 0),
            "{cid} bought artifact must stamp positive weight"
        );
        assert!(
            !is_non_fungible(it),
            "{cid} bulk-bought common artifact must satisfy is_non_fungible == false"
        );
        let sell = bulk_sell(&mut db, p1, "l1", &iid.to_string(), 1, 0.0);
        assert!(
            sell.ok,
            "{cid} bulk-bought artifact must be accepted by bulk_sell, got {sell:?}"
        );
        assert!(db.items_by_owner("p1").is_empty());
    }
}

#[test]
fn rc18_3a_03_artifact_military_demand_maps_artifact2_to_realm0() {
    let _gd = load_gd();
    let mut cfg = economy_config().clone();
    cfg.links.enabled = false;

    let run_case = |heads: [usize; 5]| -> (Value, f64) {
        let (mut db, _, _, _, s1, _) = make_sandbox_db(false);
        s1_begin_season(&mut db, 200, 0, 800);
        seed_heads(&mut db, "l1", heads);
        if let Some(sect) = db.sects.get_mut(s1) {
            sect.mil_hist = Some(json!([2_000.0]));
            sect.spend = Some(json!({"military": 2_000.0}));
        }
        if let Some(m) = db.markets.get_mut("mk:s1") {
            m.fields
                .insert("classes".to_owned(), live_raw_classes(5_000.0, 5_000.0));
            m.fields.insert(
                "crafted".to_owned(),
                json!({
                    "artifact2": {"kind": "artifact", "p": 1.0, "s": 100.0, "plan": 0.0, "d_min": 1.0},
                    "artifact3": {"kind": "artifact", "p": 1.0, "s": 100.0, "plan": 0.0, "d_min": 1.0},
                    "artifact4": {"kind": "artifact", "p": 1.0, "s": 100.0, "plan": 0.0, "d_min": 1.0},
                    "artifact5": {"kind": "artifact", "p": 1.0, "s": 100.0, "plan": 0.0, "d_min": 1.0},
                    "artifact6": {"kind": "artifact", "p": 1.0, "s": 100.0, "plan": 0.0, "d_min": 1.0}
                }),
            );
        }
        // Run WITHOUT `mk_calibration` so `calibrate_markets` AND `step_crafted_goods` both execute.
        let _ = s7_economy(&mut db, &cfg, None);
        let mk = db.markets.get("mk:s1").must();
        let cr = mk.fields.get("crafted").must().clone();
        let ore2_d = mk.fields.get("classes").must()["ore2"]["d"]
            .as_f64()
            .unwrap_or(0.0);
        (cr, ore2_d)
    };

    // Case A (`mk:s3`-like): 602 Luyện Khí, 136 Trúc Cơ, 36 Kết Đan, 9 Nguyên Anh, 0 Hóa Thần.
    let (cr_s3, ore2_s3) = run_case([602, 136, 36, 9, 0]);
    let d_a2 = cr_s3["artifact2"]["d"].as_f64().unwrap_or(0.0);
    let d_a3 = cr_s3["artifact3"]["d"].as_f64().unwrap_or(0.0);
    let d_a4 = cr_s3["artifact4"]["d"].as_f64().unwrap_or(0.0);
    let d_a5 = cr_s3["artifact5"]["d"].as_f64().unwrap_or(0.0);
    let d_a6 = cr_s3["artifact6"]["d"].as_f64().unwrap_or(0.0);
    assert!(
        d_a2 > 0.0,
        "artifact2 must carry Luyện Khí (rl 0) military share: {d_a2}"
    );
    assert!(d_a3 > 0.0 && d_a4 > 0.0);
    assert!(
        d_a5 > 0.0,
        "artifact5 must have d > 0 with 9 Nguyên Anh & 0 Hóa Thần: {d_a5}"
    );
    assert_eq!(
        d_a6, 0.0,
        "artifact6 must have d == 0 with 0 Hóa Thần: {d_a6}"
    );
    assert!(ore2_s3 > 0.0);

    // Case B (`mk:s5`-like): 563 Luyện Khí, 110 Trúc Cơ, 29 Kết Đan, 0 Nguyên Anh, 0 Hóa Thần.
    let (cr_s5, _) = run_case([563, 110, 29, 0, 0]);
    assert!(cr_s5["artifact2"]["d"].as_f64().unwrap_or(0.0) > 0.0);
    assert!(
        cr_s5["artifact4"]["d"].as_f64().unwrap_or(0.0) > 0.0,
        "artifact4 must have d > 0 with 29 Kết Đan & 0 Nguyên Anh"
    );
    assert_eq!(cr_s5["artifact5"]["d"].as_f64().unwrap_or(-1.0), 0.0);
    assert_eq!(cr_s5["artifact6"]["d"].as_f64().unwrap_or(-1.0), 0.0);
}

#[test]
fn rc18_3a_04_artifact_craft_inputs_use_refining_ore_bands_never_downgrade_to_ore1() {
    let _gd = load_gd();
    let mut cfg = economy_config().clone();
    cfg.links.enabled = false;

    // 1. Seasonal crafted input draw: `ore1` stocked, `ore2 = 0.0` -> `artifact2..3` fill, `artifact4..6` starve.
    let run_seasonal = |ore1_s: f64, ore2_s: f64| -> Value {
        let (mut db, _, _, _, _, _) = make_sandbox_db(false);
        s1_begin_season(&mut db, 200, 0, 800);
        // Zero province ore supply so only market raw `s` determines workshop fill.
        if let Some(prov) = db.provinces.get_mut(id_or_min::<ProvinceId>(1)) {
            prov.own_value = Some(json!({}));
        }
        db.markets.insert(
            "mk_calibration".to_owned(),
            MarketRecord {
                id: "mk_calibration".to_owned(),
                fields: OrdMap::new(),
            },
        );
        if let Some(m) = db.markets.get_mut("mk:s1") {
            m.fields
                .insert("classes".to_owned(), live_raw_classes(ore1_s, ore2_s));
            m.fields.insert(
                "crafted".to_owned(),
                json!({
                    "artifact2": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 40.0, "d_min": 1.0},
                    "artifact3": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 40.0, "d_min": 1.0},
                    "artifact4": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 40.0, "d_min": 1.0},
                    "artifact5": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 40.0, "d_min": 1.0},
                    "artifact6": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 40.0, "d_min": 1.0}
                }),
            );
        }
        let _ = s7_economy(&mut db, &cfg, None);
        db.markets
            .get("mk:s1")
            .must()
            .fields
            .get("crafted")
            .must()
            .clone()
    };

    let only_ore1 = run_seasonal(1_000.0, 0.0);
    for cid in ["artifact2", "artifact3"] {
        assert!(
            (only_ore1[cid]["fill"].as_f64().unwrap_or(0.0) - 1.0).abs() < 1e-6,
            "{cid} must draw ore1 (fill=1.0 when only ore1 stocked), got {}",
            only_ore1[cid]["fill"]
        );
    }
    for cid in ["artifact4", "artifact5", "artifact6"] {
        assert_eq!(
            only_ore1[cid]["fill"].as_f64().unwrap_or(-1.0),
            0.0,
            "{cid} must require ore2 and NEVER downgrade to ore1, got {}",
            only_ore1[cid]["fill"]
        );
    }

    let only_ore2 = run_seasonal(0.0, 1_000.0);
    for cid in ["artifact2", "artifact3"] {
        assert_eq!(
            only_ore2[cid]["fill"].as_f64().unwrap_or(-1.0),
            0.0,
            "{cid} must require ore1 (fill=0.0 when only ore2 stocked), got {}",
            only_ore2[cid]["fill"]
        );
    }
    for cid in ["artifact4", "artifact5", "artifact6"] {
        assert!(
            (only_ore2[cid]["fill"].as_f64().unwrap_or(0.0) - 1.0).abs() < 1e-6,
            "{cid} must draw ore2 (fill=1.0 when only ore2 stocked), got {}",
            only_ore2[cid]["fill"]
        );
    }

    // 2. `calibrate_markets` craft draw routes `artifact2..3 -> ore1` and `artifact4..6 -> ore2`.
    let run_cal = |crafted_json: Value| -> (f64, f64) {
        let (mut db, _, _, _, _, _) = make_sandbox_db(false);
        s1_begin_season(&mut db, 200, 0, 800);
        // Zero people & province production so calibrated `ore1`/`ore2` `d` reflects pure craft draw.
        seed_heads(&mut db, "l1", [0, 0, 0, 0, 0]);
        if let Some(prov) = db.provinces.get_mut(id_or_min::<ProvinceId>(1)) {
            prov.own_value = Some(json!({}));
        }
        if let Some(m) = db.markets.get_mut("mk:s1") {
            m.fields
                .insert("classes".to_owned(), live_raw_classes(500.0, 500.0));
            m.fields.insert("crafted".to_owned(), crafted_json);
        }
        let _ = s7_economy(&mut db, &cfg, None);
        let cls = db.markets.get("mk:s1").must().fields.get("classes").must();
        let d_ore1 = cls["ore1"]["d"].as_f64().unwrap_or(0.0);
        let d_ore2 = cls["ore2"]["d"].as_f64().unwrap_or(0.0);
        (d_ore1, d_ore2)
    };

    let (d1_lo, d2_lo) = run_cal(json!({
        "artifact2": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 80.0, "d_min": 1.0},
        "artifact3": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 80.0, "d_min": 1.0}
    }));
    let (d1_hi, d2_hi) = run_cal(json!({
        "artifact4": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 400.0, "d_min": 1.0},
        "artifact5": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 400.0, "d_min": 1.0},
        "artifact6": {"kind": "artifact", "p": 1.0, "s": 50.0, "plan": 400.0, "d_min": 1.0}
    }));
    assert!(
        d1_lo > d1_hi + 100.0,
        "artifact2..3 must draw ore1 during calibration (d1_lo={d1_lo}, d1_hi={d1_hi})"
    );
    assert!(
        d2_hi > d2_lo + 100.0,
        "artifact4..6 must draw ore2 during calibration, never ore1 (d2_hi={d2_hi}, d2_lo={d2_lo})"
    );
}
