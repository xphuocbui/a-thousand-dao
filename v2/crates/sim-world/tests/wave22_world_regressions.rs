//! Wave 22 Lane `w22-r2-world-sim-econ` P1 regression tests (`P1-W1` .. `P1-W6`).

use std::path::PathBuf;
use std::sync::OnceLock;

use proptest::prelude::*;
use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord,
    SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_world::builder::bootstrap_minimal_sect_world;
use sim_world::demographics::beasts::run_s6_beasts;
use sim_world::demographics::s2_bt_helpers::{BtStepCtx, npc_bt_step_chance};
use sim_world::economy::goods::goods_catalogue;
use sim_world::economy::{economy_config, init_economy_from_gd, reserve_by_realm, s7_economy};
use sim_world::provinces::great_projects::init_great_project_config_from_gd;
use sim_world::provinces::great_projects_sim::is_place_eligible_for_kind;
use sim_world::provinces::init_province_configs_from_gd;
use sim_world::sects::politics::{S3Config, run_s3_sects, strengths};
use sim_world::sects::wars::{war_defense_mult, war_defense_mult_for};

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

fn load_gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = GameData::load(&FsAssetSource::new(&dir, None)).must();
        init_economy_from_gd(&gd);
        init_province_configs_from_gd(&gd);
        init_great_project_config_from_gd(&gd);
        gd
    })
}

fn make_single_market_db() -> WorldDb {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must();
    let v1 = ProvinceId::from_u32(1).must();
    let l1 = PlaceId::from_u32(1).must();
    let s1 = SectId::from_u32(1).must();
    let p1 = PersonId::from_u32(1).must();
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Central".to_owned(),
            holder: Some(json!("s1")),
            places: vec!["l1".to_owned()],
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            key: "prov_synth_1".to_owned(),
            name: "Synth Prov".to_owned(),
            region_id: "r1".to_owned(),
            kind: Some("settlement".to_owned()),
            seat_kind: Some("great_seat".to_owned()),
            seat_place: Some("l1".to_owned()),
            places: vec!["l1".to_owned()],
            population: Some(50.0),
            own_value: Some(json!({"ngung_khi_thao": 200.0})),
            ..ProvinceRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Hub".to_owned(),
            kind: Some("great_seat".to_owned()),
            region_id: Some("r1".to_owned()),
            province_id: Some("v1".to_owned()),
            holder: Some(json!("s1")),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            key: "sect_s1".to_owned(),
            name: "Jade Sect".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            region_id: Some("r1".to_owned()),
            regions: vec!["r1".to_owned()],
            hq_place_id: Some("l1".to_owned()),
            levels: Some(json!({"holdings": 2, "trade": 2, "military": 2})),
            dials: Some(json!({"tax": 2, "openness": 2})),
            ..SectRecord::default()
        },
    );
    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Cultivator".to_owned(),
            alive: true,
            realm_index: 1,
            location_id: Some("l1".to_owned()),
            sect_id: Some("s1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p1), 500.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 50_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 100_000.0);
    let mut mf = OrdMap::new();
    mf.insert("id".to_owned(), json!("mk:s1"));
    mf.insert("sect_id".to_owned(), json!("s1"));
    mf.insert("hub_place_id".to_owned(), json!("l1"));
    mf.insert("regions".to_owned(), json!({"r1": {"acc": 1.0}}));
    mf.insert("classes".to_owned(), json!({}));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mf,
        },
    );
    db
}

/// `P1-W1`: `settle_npc_colony_feed` must check disposable stones BEFORE burning, burn only
/// `maint_due` when downgrading `"breed"` -> `"maintain"`, burn 0 when unpaid, and clamp unpaid
/// cull population to `>= 1` (never extinguishing 1-pop colonies to `0`).
#[test]
fn p1_w1_npc_colony_feed_affordability_before_burn_and_pop_floor() {
    let gd = load_gd();
    let reserves = reserve_by_realm();
    let r2_res = reserves[2];

    // Feed table for realm 2 (KD): feed_per_ref=110, n_ref=300, maintain_feed_frac=0.35.
    // At population = 300, same realm (owner_realm=2, colony_realm=2):
    // full breed due = 110, maintain due = ceil(110 * 0.35) = 39.
    let mut db = WorldDb::new();
    let p_maint_short = PersonId::from_u32(1).must();
    let p_breed_down = PersonId::from_u32(2).must();
    let p_one_pop = PersonId::from_u32(3).must();
    let p_breed_paid = PersonId::from_u32(4).must();

    // Case A: mode="maintain", due=39, avail=20 -> must burn 0 stones, cull 10% (300 -> 270), dormant=true.
    db.upsert_person(
        p_maint_short,
        PersonRecord {
            id: "p1".to_owned(),
            alive: true,
            realm_index: 2,
            insect_colonies: Some(json!([{
                "id": "col_a",
                "species_id": "kim_giap_trung",
                "tier": 2,
                "population": 300,
                "count": 300,
                "deploy_count": 300,
                "mode": "maintain",
                "dormant": false
            }])),
            ..PersonRecord::default()
        },
    );
    db.ledger
        .seed_balance(&Holder::Npc(p_maint_short), r2_res + 20.0);

    // Case B: mode="breed", due=110, maint_due=39, avail=90 -> must burn ONLY 39 (NOT 90),
    // downgrade mode to "maintain", dormant=false, population unchanged (300).
    db.upsert_person(
        p_breed_down,
        PersonRecord {
            id: "p2".to_owned(),
            alive: true,
            realm_index: 2,
            insect_colonies: Some(json!([{
                "id": "col_b",
                "species_id": "kim_giap_trung",
                "tier": 2,
                "population": 300,
                "count": 300,
                "deploy_count": 100,
                "mode": "breed",
                "dormant": false
            }])),
            ..PersonRecord::default()
        },
    );
    db.ledger
        .seed_balance(&Holder::Npc(p_breed_down), r2_res + 90.0);

    // Case C: population=1, mode="maintain", avail=0 -> must burn 0 stones and clamp next_pop to 1
    // (NEVER extinguish to 0), setting mode="dormant", dormant=true.
    db.upsert_person(
        p_one_pop,
        PersonRecord {
            id: "p3".to_owned(),
            alive: true,
            realm_index: 2,
            insect_colonies: Some(json!([{
                "id": "col_c",
                "species_id": "kim_giap_trung",
                "tier": 2,
                "population": 1,
                "count": 1,
                "deploy_count": 1,
                "mode": "maintain",
                "dormant": false
            }])),
            ..PersonRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Npc(p_one_pop), r2_res);

    // Case D: mode="breed", due=110, avail=150 -> burns exact 110, stays "breed", grows 300 -> 330.
    db.upsert_person(
        p_breed_paid,
        PersonRecord {
            id: "p4".to_owned(),
            alive: true,
            realm_index: 2,
            insect_colonies: Some(json!([{
                "id": "col_d",
                "species_id": "kim_giap_trung",
                "tier": 2,
                "population": 300,
                "count": 300,
                "deploy_count": 100,
                "mode": "breed",
                "dormant": false
            }])),
            ..PersonRecord::default()
        },
    );
    db.ledger
        .seed_balance(&Holder::Npc(p_breed_paid), r2_res + 150.0);

    let rep = run_s6_beasts(&mut db, gd, &[]);
    assert_eq!(rep.colonies_ticked, 4);
    assert_eq!(rep.colonies_decayed, 1, "only Case A actually loses pop");

    // Verify Case A: 0 stones burned!
    assert!(
        (db.ledger.person_balance(p_maint_short) - (r2_res + 20.0)).abs() < 1e-6,
        "unpaid maintain colony must burn 0 stones"
    );
    let col_a = &db
        .people
        .get(p_maint_short)
        .must()
        .insect_colonies
        .as_ref()
        .must()[0];
    assert_eq!(col_a["population"].as_u64(), Some(270));
    assert_eq!(col_a["count"].as_u64(), Some(270));
    assert_eq!(col_a["deploy_count"].as_u64(), Some(270));
    assert_eq!(col_a["mode"].as_str(), Some("dormant"));
    assert_eq!(col_a["dormant"].as_bool(), Some(true));

    // Verify Case B: ONLY maint_due (39) burned, NOT 90!
    assert!(
        (db.ledger.person_balance(p_breed_down) - (r2_res + 90.0 - 39.0)).abs() < 1e-6,
        "downgraded breed->maintain must burn only maint_due=39, got bal={}",
        db.ledger.person_balance(p_breed_down)
    );
    let col_b = &db
        .people
        .get(p_breed_down)
        .must()
        .insect_colonies
        .as_ref()
        .must()[0];
    assert_eq!(col_b["mode"].as_str(), Some("maintain"));
    assert_eq!(col_b["dormant"].as_bool(), Some(false));
    assert_eq!(col_b["population"].as_u64(), Some(300));

    // Verify Case C: 1-pop colony NEVER extinguished to 0!
    assert!(
        (db.ledger.person_balance(p_one_pop) - r2_res).abs() < 1e-6,
        "unpaid 1-pop colony must burn 0 stones"
    );
    let col_c = &db
        .people
        .get(p_one_pop)
        .must()
        .insect_colonies
        .as_ref()
        .must()[0];
    assert_eq!(col_c["population"].as_u64(), Some(1));
    assert_eq!(col_c["count"].as_u64(), Some(1));
    assert_eq!(col_c["deploy_count"].as_u64(), Some(1));
    assert_eq!(col_c["mode"].as_str(), Some("dormant"));
    assert_eq!(col_c["dormant"].as_bool(), Some(true));

    // Verify Case D: full breed paid -> exact 110 burned, grows 300 -> 330.
    assert!(
        (db.ledger.person_balance(p_breed_paid) - (r2_res + 150.0 - 110.0)).abs() < 1e-6,
        "paid breed colony must burn exact due=110"
    );
    let col_d = &db
        .people
        .get(p_breed_paid)
        .must()
        .insect_colonies
        .as_ref()
        .must()[0];
    assert_eq!(col_d["mode"].as_str(), Some("breed"));
    assert_eq!(col_d["population"].as_u64(), Some(330));
}

/// `P1-W2`: `is_place_eligible_for_kind` resolves static continent/province geography from
/// `GameData` (`gd.places` & `gd.provinces`) AND checks `extras["land"]`, making `thien_the`,
/// `linh_dien`, and `tinh_that` work accurately on live `WorldDb` records with empty `extras`.
#[test]
fn p1_w2_great_projects_elig_resolves_static_geo_and_land_key() {
    let gd = load_gd();
    let thien_rule = gd
        .great_projects
        .kinds
        .get_by_key("thien_the")
        .must()
        .fields
        .get("eligibility");
    let linh_dien_rule = gd
        .great_projects
        .kinds
        .get_by_key("linh_dien")
        .must()
        .fields
        .get("eligibility");
    let tinh_that_rule = gd
        .great_projects
        .kinds
        .get_by_key("tinh_that")
        .must()
        .fields
        .get("eligibility");

    // 1. Live continent `thien_the`: build live-schema records (NO extras!) from `gd.provinces`/`gd.places`.
    let mut db = WorldDb::new();
    let mut prov_key_to_vid: OrdMap<String, String> = OrdMap::new();
    let mut place_cid_to_vid: OrdMap<u32, String> = OrdMap::new();
    for (_, _, vdef) in gd.provinces.iter() {
        let vid = ProvinceId::from_u32(vdef.id.max(1)).must();
        let v_str = vid.to_string();
        prov_key_to_vid.insert(vdef.key.clone(), v_str.clone());
        if let Some(sp) = vdef.seat_place {
            place_cid_to_vid.insert(sp, v_str.clone());
        }
        for pp in &vdef.places {
            place_cid_to_vid.insert(pp.id, v_str.clone());
        }
        db.provinces.insert_with_id(
            vid,
            ProvinceRecord {
                id: v_str,
                key: vdef.key.clone(),
                name: vdef.name.clone(),
                region_id: format!("r{}", vdef.region_id),
                kind: Some(vdef.kind.clone()),
                river_tiles: Some(i64::from(vdef.river_tiles)),
                coast: Some(json!(vdef.coast)),
                ..ProvinceRecord::default()
            },
        );
    }

    let mut thien_eligible_count = 0usize;
    let mut thien_ineligible_count = 0usize;
    let mut high_peak_tested = false;
    for (_, _, pdef) in gd.places.iter() {
        let prov_id = place_cid_to_vid
            .get(&pdef.id)
            .cloned()
            .or_else(|| prov_key_to_vid.get(&pdef.province).cloned());
        let place = PlaceRecord {
            id: format!("l{}", pdef.id),
            name: pdef.name.clone(),
            kind: Some(pdef.kind.clone()),
            region_id: Some(format!("r{}", pdef.region_id)),
            province_id: prov_id,
            continent_id: Some(i64::from(pdef.id)),
            density: Some(0.10), // intentionally below 0.65 so tinh_that must use elevation_km!
            famous: Some(false),
            ..PlaceRecord::default()
        };
        if matches!(
            pdef.kind.as_str(),
            "great_seat" | "minor_seat" | "city" | "town" | "gorge"
        ) {
            if is_place_eligible_for_kind(&db, &place, "thien_the", thien_rule, "") {
                thien_eligible_count += 1;
            } else {
                thien_ineligible_count += 1;
            }
        }
        if pdef.kind == "peak" && f64::from(pdef.elevation_km) >= 2.0 {
            assert!(
                is_place_eligible_for_kind(&db, &place, "tinh_that", tinh_that_rule, ""),
                "live peak cid={} (elev_km={}) must pass tinh_that via static elevation_km",
                pdef.id,
                pdef.elevation_km
            );
            high_peak_tested = true;
        }
    }
    assert!(
        thien_eligible_count >= 35,
        "live continent must have ~40 thien_the-eligible places (was 0/1494!), got {thien_eligible_count}"
    );
    assert!(
        thien_ineligible_count > 50,
        "lowland continent places must remain ineligible for thien_the, got {thien_ineligible_count}"
    );
    assert!(
        high_peak_tested,
        "expected at least one live peak with elevation_km >= 2.0"
    );

    // 2. Live `prov_binh_thuy` (`river_tiles == 0`, `land = {grassland: 0.864, bamboo_forest: 0.136}`):
    // must pass `linh_dien` via static `land` map even with zero `extras`.
    let binh_thuy_vid = prov_key_to_vid.get("prov_binh_thuy").must();
    let bt_place = PlaceRecord {
        id: "l9001".to_owned(),
        kind: Some("sect_hall".to_owned()),
        province_id: Some(binh_thuy_vid.clone()),
        ..PlaceRecord::default()
    };
    assert!(
        is_place_eligible_for_kind(&db, &bt_place, "linh_dien", linh_dien_rule, ""),
        "prov_binh_thuy (river_tiles=0, grassland+bamboo_forest=1.0) must pass linh_dien"
    );

    // 3. Synthetic province with `extras["land"]` (not `land_biomes`): must also be read.
    let synth_vid = ProvinceId::from_u32(999).must();
    let mut synth_prov = ProvinceRecord {
        id: "v999".to_owned(),
        key: "prov_custom_synth".to_owned(),
        river_tiles: Some(0),
        ..ProvinceRecord::default()
    };
    synth_prov.extras.insert(
        "land".to_owned(),
        json!({"grassland": 0.60, "desert": 0.40}),
    );
    db.provinces.insert_with_id(synth_vid, synth_prov);
    let synth_village = PlaceRecord {
        id: "l9999".to_owned(),
        kind: Some("village".to_owned()),
        province_id: Some("v999".to_owned()),
        ..PlaceRecord::default()
    };
    assert!(
        is_place_eligible_for_kind(&db, &synth_village, "linh_dien", linh_dien_rule, ""),
        "extras['land'] must satisfy province_land_biomes"
    );
}

/// `P1-W3`: `npc_bt_step_chance` applies `dynamic_ages.npc_gate_base_mult` to `lo`, scales
/// `[lo, hi]` by `macro_mult` FIRST (without double-stacking `floor_boost` on `ht_floor_gate_mult`),
/// adds capability/lineage/meditation bonuses, then clamps to `[lo, hi]` before `bt_mult`.
#[test]
fn p1_w3_npc_bt_step_chance_oracle_parity() {
    let gd = load_gd();
    let mut db = WorldDb::new();
    let prov_id = ProvinceId::from_u32(1).must();
    db.provinces.insert_with_id(
        prov_id,
        ProvinceRecord {
            id: "v1".to_owned(),
            buildings: Some(json!([
                {"kind": "meditation_chamber", "level": 4, "state": "active"}
            ])),
            ..ProvinceRecord::default()
        },
    );
    let pl_id = PlaceId::from_u32(1).must();
    db.upsert_place(
        pl_id,
        PlaceRecord {
            id: "l1".to_owned(),
            province_id: Some("v1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    let sid = SectId::from_u32(1).must();
    db.upsert_sect(
        sid,
        SectRecord {
            id: "s1".to_owned(),
            status: Some("active".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            "dao_lineages".to_owned(),
            json!({
                "lin_blood_p1": {
                    "id": "lin_blood_p1", "kind": "blood", "founder_id": "p1",
                    "renown": 3, "bt_bonus": 0.03, "cult_bonus": 0.08, "member_ids": ["p1"]
                }
            }),
        );

    // 1. Verify `npc_gate_base_mult` ([1.18, 1.38, 0.88, 1.85]) scales `lo` for all 4 gates at e=0.
    let plain = PersonRecord {
        id: "p_plain".to_owned(),
        alive: true,
        ..PersonRecord::default()
    };
    let expected_lo = [0.123 * 1.18, 0.078 * 1.38, 0.059 * 0.88, 0.032 * 1.85];
    for (gi, &exp) in expected_lo.iter().enumerate() {
        let p = npc_bt_step_chance(
            &db,
            &plain,
            Some(gd),
            BtStepCtx {
                realm_idx: gi,
                snap_tc: 860,
                snap_kd: 225,
                snap_na: 50,
                snap_ht: 4,
                apply_live_macro: false,
                bt_mult: 1.0,
            },
        );
        assert!(
            (p - exp).abs() < 1e-6,
            "gate {gi}: expected lo={exp}, got {p}"
        );
    }

    // 2. Concrete R22_CODE_RUST NA->HT example: e=1.0, cap=+0.05, lineage=+0.03, med=+0.02.
    let elite_na = PersonRecord {
        id: "p1".to_owned(),
        alive: true,
        realm_index: 3,
        sect_id: Some("s1".to_owned()),
        sect_rank: Some("tong_chu".to_owned()),
        background: Some(json!("rich_family")),
        perks: vec![json!("p_a"), json!("p_b")],
        capabilities: Some(json!([22])),
        dao_lineage_id: Some("lin_blood_p1".to_owned()),
        ..PersonRecord::default()
    };

    let at_ht4 = npc_bt_step_chance(
        &db,
        &elite_na,
        Some(gd),
        BtStepCtx {
            realm_idx: 3,
            snap_tc: 860,
            snap_kd: 225,
            snap_na: 50,
            snap_ht: 4,
            apply_live_macro: true,
            bt_mult: 1.0,
        },
    );
    assert!(
        (at_ht4 - 0.20).abs() < 1e-9,
        "at snap_ht=4 bonuses must clamp to hi=0.20 (not 0.30), got {at_ht4}"
    );

    let at_ht3 = npc_bt_step_chance(
        &db,
        &elite_na,
        Some(gd),
        BtStepCtx {
            realm_idx: 3,
            snap_tc: 860,
            snap_kd: 225,
            snap_na: 50,
            snap_ht: 3,
            apply_live_macro: true,
            bt_mult: 1.0,
        },
    );
    assert!(
        (at_ht3 - 0.20).abs() < 1e-9,
        "at snap_ht=3 ht_floor_gate_mult=1.0 (no extra 2x boost!), got {at_ht3}"
    );

    let at_ht2 = npc_bt_step_chance(
        &db,
        &elite_na,
        Some(gd),
        BtStepCtx {
            realm_idx: 3,
            snap_tc: 860,
            snap_kd: 225,
            snap_na: 50,
            snap_ht: 2,
            apply_live_macro: true,
            bt_mult: 1.0,
        },
    );
    assert!(
        (at_ht2 - 0.29).abs() < 1e-9,
        "at snap_ht=2 hi*1.45=0.29 (no extra 4x boost -> 1.00!), got {at_ht2}"
    );

    let at_ht1 = npc_bt_step_chance(
        &db,
        &elite_na,
        Some(gd),
        BtStepCtx {
            realm_idx: 3,
            snap_tc: 860,
            snap_kd: 225,
            snap_na: 50,
            snap_ht: 1,
            apply_live_macro: true,
            bt_mult: 1.0,
        },
    );
    assert!(
        (at_ht1 - 0.37).abs() < 1e-9,
        "at snap_ht=1 hi*1.85=0.37, got {at_ht1}"
    );

    // 3. `bt_mult` applies AFTER clamping to `[lo, hi]`.
    let with_bt_mult = npc_bt_step_chance(
        &db,
        &elite_na,
        Some(gd),
        BtStepCtx {
            realm_idx: 3,
            snap_tc: 860,
            snap_kd: 225,
            snap_na: 50,
            snap_ht: 4,
            apply_live_macro: true,
            bt_mult: 1.5,
        },
    );
    assert!(
        (with_bt_mult - 0.30).abs() < 1e-9,
        "bt_mult=1.5 scales clamped 0.20 -> 0.30, got {with_bt_mult}"
    );
}

/// `P1-W4`: `war_defense_mult_for` grants `DEF_SEAT (1.20x)` ONLY when `goal == "region"` AND
/// `target_id == seat_region`, never on `"rebellion"`, `"compact_enforce"`, or `"border_clash"`.
#[test]
fn p1_w4_war_defense_mult_restricts_seat_bonus_to_seat_region() {
    let (mut db, mut rng) = bootstrap_minimal_sect_world(41).must();
    let s1 = SectId::from_u32(1).must();
    let s2 = SectId::from_u32(2).must();

    // Seat region defense gets 1.20x; convenience wrapper `war_defense_mult` targets seat.
    assert!((war_defense_mult_for(&db, s1, Some("r1"), "region") - 1.2).abs() < 1e-9);
    assert!((war_defense_mult(&db, s1) - 1.2).abs() < 1e-9);

    // Non-seat region, missing target_id, and non-region goals MUST NOT receive DEF_SEAT.
    assert!((war_defense_mult_for(&db, s1, Some("r2"), "region") - 1.0).abs() < 1e-9);
    assert!((war_defense_mult_for(&db, s1, None, "region") - 1.0).abs() < 1e-9);
    assert!((war_defense_mult_for(&db, s1, None, "rebellion") - 1.0).abs() < 1e-9);
    assert!((war_defense_mult_for(&db, s1, Some("r1"), "rebellion") - 1.0).abs() < 1e-9);
    assert!((war_defense_mult_for(&db, s1, None, "compact_enforce") - 1.0).abs() < 1e-9);
    assert!((war_defense_mult_for(&db, s1, None, "border_clash") - 1.0).abs() < 1e-9);

    // End-to-end check on `maybe_compact_enforce`: Compact Keeper s1 with ~1.22x strength of
    // breaching s2 clears 1.15x * 1.0 (=1.15x) but would have failed old bogus 1.15x * 1.20 (=1.38x).
    if let Some(sa) = db.sects.get_mut(s1) {
        sa.doctrine = Some(json!("compact_keeper"));
        sa.state = Some("steady".to_owned());
        sa.levels = Some(json!({"holdings": 2, "institutions": 2, "military": 3, "trade": 2}));
        sa.dials = Some(
            json!({"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 3, "recruitment": 2}),
        );
    }
    if let Some(sb) = db.sects.get_mut(s2) {
        sb.doctrine = Some(json!("expansionist"));
        sb.state = Some("steady".to_owned());
        sb.compact_breach = Some(3.0);
        sb.levels = Some(json!({"holdings": 2, "institutions": 2, "military": 2, "trade": 2}));
        sb.dials = Some(
            json!({"tax": 2, "expansion": 2, "openness": 2, "war_readiness": 2, "recruitment": 2}),
        );
    }
    let mut rc_map: OrdMap<SectId, [usize; 5]> = OrdMap::new();
    rc_map.insert(s1, [0, 0, 4, 0, 0]);
    rc_map.insert(s2, [0, 0, 4, 0, 0]);
    if let Some(sa) = db.sects.get_mut(s1) {
        sa.levels = Some(json!({"holdings": 2, "institutions": 2, "military": 5, "trade": 2}));
    }
    if let Some(sb) = db.sects.get_mut(s2) {
        sb.levels = Some(json!({"holdings": 2, "institutions": 2, "military": 2, "trade": 2}));
    }
    // 1.5 / 1.2 = 1.25x -> clears 1.15 * 1.0 (=1.15) but would fail old 1.15 * 1.20 (=1.38).
    let st = strengths(&db, &rc_map);
    let r = st.get(&s1).copied().unwrap_or(0.0) / st.get(&s2).copied().unwrap_or(1.0).max(1e-9);
    assert!(
        (1.15..1.38).contains(&r),
        "test setup must place strength ratio in [1.15, 1.38), got {r}"
    );
    let _ = run_s3_sects(
        &mut db,
        &S3Config::default(),
        &rc_map,
        1205,
        0,
        41,
        &mut rng,
    )
    .must();
    let opened_compact = db
        .world
        .w_wars
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|w| {
                w.get("a").and_then(Value::as_str) == Some("s1")
                    && w.get("d").and_then(Value::as_str) == Some("s2")
                    && w.get("goal").and_then(Value::as_str) == Some("compact_enforce")
            })
        });
    assert!(
        opened_compact,
        "Compact Keeper at {r:.3}x strength must open compact_enforce without bogus 1.20x DEF_SEAT"
    );
}

/// `P1-W5`: `calibrate_markets` must always write `c_obj["s"] = stock` alongside `pool`/`stock_sh`/
/// `cover`/`supply_last` so stale v1 seasonal-supply `s` is never left desynced after calibration.
#[test]
fn p1_w5_calibrate_markets_overwrites_stale_scalar_s() {
    let _gd = load_gd();
    let mut db = make_single_market_db();
    if let Some(r1) = db.regions.get_mut(RegionId::from_u32(1).must()) {
        r1.production_value = Some(json!({"ngung_khi_thao": 500.0}));
    }
    // Seed a legacy v1 market class: lacks `mk_calibration` and `supply_last`, has stale small
    // `s = 5.0` (which previously tripped the `0 < cur_s <= max(d, sv, 1)*10` guard and was NOT
    // overwritten!) while calibrated `stock` is ~140+.
    {
        let m = db.markets.get_mut("mk:s1").must();
        m.fields.insert(
            "classes".to_owned(),
            json!({
                "herb1": {
                    "kind": "herb",
                    "p": 1.0,
                    "s": 5.0,
                    "stock": 500.0,
                    "bs": 1.0,
                    "d_scale": 1.0
                }
            }),
        );
        m.fields.insert(
            "crafted".to_owned(),
            json!({"pill1": {"kind": "pill", "p": 1.0, "plan": 0.0}}),
        );
    }
    assert!(!db.markets.contains_key("mk_calibration"));
    let mut cfg = economy_config().clone();
    cfg.links.enabled = false;
    let _ = s7_economy(&mut db, &cfg, None);

    let h1 = &db.markets.get("mk:s1").must().fields.get("classes").must()["herb1"];
    let scalar_s = h1["s"].as_f64().must();
    let pool_sum: f64 = h1["pool"]
        .as_object()
        .must()
        .values()
        .filter_map(Value::as_f64)
        .sum();
    assert!(
        scalar_s > 50.0,
        "calibrated stock must replace stale s=5.0, got s={scalar_s} (pool_sum={pool_sum})"
    );
    assert!(
        (scalar_s - pool_sum).abs() < 1e-3,
        "scalar s ({scalar_s}) must stay synchronized with calibrated pool sum ({pool_sum}) after s7_economy"
    );
}

fn run_pill_sub_case(
    req3: f64,
    req1: f64,
    av_h2: f64,
    av_h1: f64,
    sub_eff: f64,
) -> (f64, f64, f64, f64, f64, f64) {
    let mut cfg = economy_config().clone();
    cfg.crafted.ps = 1.0;
    cfg.crafted.macro_sub_eff = sub_eff;
    cfg.links.enabled = false;
    cfg.demand.set_w = 0.0;

    let mu3 = goods_catalogue()
        .map_or(1.0, |c| c.crafted_mu("pill3"))
        .max(0.1);
    let mu1 = goods_catalogue()
        .map_or(1.0, |c| c.crafted_mu("pill1"))
        .max(0.1);
    let plan3 = req3 * mu3;
    let plan1 = req1 * mu1;

    let mut db = make_single_market_db();
    // Zero living cultivators & province production so raw supply=0 and base demand=0, isolating
    // `draw_crafted_inputs` drawdown cleanly.
    if let Some(p1) = db.people.get_mut(PersonId::from_u32(1).must()) {
        p1.alive = false;
    }
    db.rebuild_indices();
    if let Some(pv) = db.provinces.get_mut(ProvinceId::from_u32(1).must()) {
        pv.own_value = Some(json!({}));
    }
    db.markets.insert(
        "mk_calibration".to_owned(),
        MarketRecord {
            id: "mk_calibration".to_owned(),
            fields: OrdMap::new(),
        },
    );
    {
        let m = db.markets.get_mut("mk:s1").must();
        m.fields.insert(
            "classes".to_owned(),
            json!({
                "herb2": {"kind": "herb", "p": 1.0, "s": av_h2, "bs": 0.5, "d_scale": 0.0, "supply_last": 0.0, "pool": {"h2": av_h2}},
                "herb1": {"kind": "herb", "p": 1.0, "s": av_h1, "bs": 0.5, "d_scale": 0.0, "supply_last": 0.0, "pool": {"h1": av_h1}}
            }),
        );
        m.fields.insert(
            "crafted".to_owned(),
            json!({
                "pill3": {"kind": "pill", "p": 1.0, "s": 0.0, "plan": plan3, "plan_ref": plan3, "d": 10.0, "d_min": 1.0},
                "pill1": {"kind": "pill", "p": 1.0, "s": 0.0, "plan": plan1, "plan_ref": plan1, "d": 10.0, "d_min": 1.0}
            }),
        );
    }
    let _ = s7_economy(&mut db, &cfg, None);
    let m = db.markets.get("mk:s1").must();
    let cls = m.fields.get("classes").must();
    let cr = m.fields.get("crafted").must();
    let fill3 = cr["pill3"]["fill_now"].as_f64().must();
    let out3_raw_eq = cr["pill3"]["out"].as_f64().must() / mu3;
    let fill1 = cr["pill1"]["fill_now"].as_f64().must();
    let out1_raw_eq = cr["pill1"]["out"].as_f64().must() / mu1;
    // Subtract `0.01` `d_pre` floor applied in `world_economy.rs:479`.
    let drawn_h2 = (cls["herb2"]["d"].as_f64().must() - 0.01).max(0.0);
    let drawn_h1 = (cls["herb1"]["d"].as_f64().must() - 0.01).max(0.0);
    (fill3, out3_raw_eq, fill1, out1_raw_eq, drawn_h2, drawn_h1)
}

/// `P1-W6`: Partial lower-band herb substitution (`0 < cov_sub < 1`) must NOT collapse `fill_now`
/// or starve competing workshops, must be monotone in `sub_av`, and must strictly conserve mass.
#[test]
fn p1_w6_partial_herb_sub_no_collapse_monotone_and_no_starvation() {
    let _gd = load_gd();

    // 1. Exact 1059x collapse repro from R22_CODE_RUST: req=100, herb2=90, herb1=0.01, eff=0.85.
    let (fill3, out3, _, _, drawn_h2, drawn_h1) = run_pill_sub_case(100.0, 0.0, 90.0, 0.01, 0.85);
    assert!(
        (fill3 - 0.900085).abs() < 1e-6,
        "fill_now must be ~0.900085 (NOT 0.00085 collapse!), got {fill3}"
    );
    assert!(
        (drawn_h2 + drawn_h1 * 0.85 - out3).abs() < 1e-5,
        "mass conservation failed: {drawn_h2} + {drawn_h1}*0.85 != {out3}"
    );
    assert!(drawn_h2 <= 90.0 + 1e-6 && drawn_h1 <= 0.01 + 1e-6);

    // 2. Monotonicity across sub_av = 0 -> 0.01 -> 1.0 -> 5.0 -> 11.7647 -> 50.0.
    let mut prev_fill = 0.0_f64;
    for sub_av in [0.0, 0.01, 1.0, 5.0, 10.0 / 0.85, 50.0] {
        let (f, out, _, _, dh2, dh1) = run_pill_sub_case(100.0, 0.0, 90.0, sub_av, 0.85);
        assert!(
            f + 1e-9 >= prev_fill,
            "fill_now must be monotone non-decreasing: sub_av={sub_av} f={f} < prev={prev_fill}"
        );
        assert!(
            (dh2 + dh1 * 0.85 - out).abs() < 1e-5,
            "conservation failed at sub_av={sub_av}: dh2={dh2} dh1={dh1} out={out}"
        );
        prev_fill = f;
    }
    assert!((prev_fill - 1.0).abs() < 1e-6);

    // 3. Multi-workshop non-starvation: pill3 (plan=100, herb2=90) + pill1 (plan=10, herb1=5).
    // Both workshops want 5.0 from herb1 -> scale[herb1] = 0.5 -> pill1 gets fair 50% (out1=2.5),
    // total herb1 drawn == 5.0 (no overdraw), and combined mass is conserved.
    let (fill3_m, out3_m, fill1_m, out1_m, dh2_m, dh1_m) =
        run_pill_sub_case(100.0, 10.0, 90.0, 5.0, 0.85);
    assert!(
        (fill1_m - 0.25).abs() < 1e-5 && (out1_m - 2.5).abs() < 1e-4,
        "pill1 must receive fair 50% share of herb1=5 (out1=2.5), got fill1={fill1_m} out1={out1_m}"
    );
    assert!(
        (fill3_m - 0.9425 * 0.5).abs() < 1e-5,
        "pill3 must scale cleanly with sc=0.5, got fill3={fill3_m}"
    );
    assert!(dh1_m <= 5.0 + 1e-5 && dh2_m <= 90.0 + 1e-5);
    let sub_h1_for_pill3 = (dh1_m - out1_m).max(0.0);
    assert!(
        (dh2_m + sub_h1_for_pill3 * 0.85 - out3_m).abs() < 1e-4,
        "multi-workshop pill3 mass conservation failed: dh2={dh2_m} sub_h1={sub_h1_for_pill3} out3={out3_m}"
    );
}

proptest! {
    #![proptest_config(ProptestConfig {
        failure_persistence: None,
        cases: 48,
        ..ProptestConfig::default()
    })]

    #[test]
    fn p1_w6_proptest_conservation_and_non_overdraw(
        plan3 in 1.0_f64..200.0,
        av_h2 in 0.0_f64..150.0,
        av_h1 in 0.0_f64..150.0,
        sub_eff in 0.25_f64..1.0,
    ) {
        let _gd = load_gd();
        let (fill3, out3, _, _, drawn_h2, drawn_h1) =
            run_pill_sub_case(plan3, 0.0, av_h2, av_h1, sub_eff);
        prop_assert!((0.0..=1.0 + 1e-9).contains(&fill3));
        prop_assert!(drawn_h2 <= av_h2 + 1e-5, "h2 overdraw: {drawn_h2} > {av_h2}");
        prop_assert!(drawn_h1 <= av_h1 + 1e-5, "h1 overdraw: {drawn_h1} > {av_h1}");
        let eff_drawn = drawn_h2 + drawn_h1 * sub_eff;
        prop_assert!(
            (eff_drawn - out3).abs() < 1e-3,
            "mass conservation failed: {drawn_h2} + {drawn_h1}*{sub_eff} = {eff_drawn} != {out3}"
        );
        // Never worse than exact-only fill (`min(av_h2 / plan3, 1.0)`).
        let exact_only = (av_h2 / plan3).min(1.0);
        prop_assert!(
            fill3 + 1e-6 >= exact_only,
            "sub herb must never decrease fill below exact_only={exact_only}: got {fill3}"
        );
    }
}
