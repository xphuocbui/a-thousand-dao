//! Wave 19 Sub-Lane `3A` (`sim-world` Economy & Sects) mandatory regression suite.
//!
//! Covers all 5 canonical `3A` RCs (`RC19-3A-01..05`) and contract `IC-W19-MARKET-STOCK`.

#[path = "common/econ_prune.rs"]
mod common;

use std::io::Read;
use std::num::NonZeroU32;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{
    AuctionId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId,
};
use sim_data::records_world::ProvinceNeighbourEntry;
use sim_data::{
    FsAssetSource, GameData, MarketRecord, PersonRecord, PlaceRecord, ProvinceRecord, RegionRecord,
    SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb, import_godot_json_save, parse_prefixed_id};
use sim_world::auctions::create_announced_auction;
use sim_world::economy::goods::{GoodsCatalogue, goods_catalogue};
use sim_world::economy::market_ops::live_entry_stock;
use sim_world::economy::{
    bulk_buy, curate_showcase_yearly, economy_config, init_economy_from_gd, s1_begin_season,
    s7_economy, showcase_owner,
};
use sim_world::sects::politics::{S3Config, run_s3_sects, strengths};
use sim_world::sects::wars::{WarRecord, open_war};

use self::common::{id_or_min, make_sandbox_db};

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

fn load_y200_db() -> (WorldDb, PersonId) {
    let fix = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut bytes = Vec::new();
    std::fs::File::open(fix)
        .must()
        .read_to_end(&mut bytes)
        .must();
    let imported = import_godot_json_save(&bytes).must();
    let player_id = imported.db.ledger.player_id().must();
    (imported.db, player_id)
}

fn nz(v: u32) -> NonZeroU32 {
    NonZeroU32::new(v).must()
}

fn mk_great_sect(
    db: &mut WorldDb,
    raw: u32,
    name: &str,
    rid: &str,
    hq: &str,
    doctrine: Option<&str>,
) -> SectId {
    let sid = SectId::new(nz(raw));
    db.upsert_sect(
        sid,
        SectRecord {
            id: sid.to_string(),
            key: format!("sect_{raw}"),
            name: name.to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            state: Some("steady".to_owned()),
            region_id: Some(rid.to_owned()),
            hq_place_id: Some(hq.to_owned()),
            regions: vec![rid.to_owned()],
            doctrine: doctrine.map(|d| Value::String(d.to_owned())),
            dials: Some(json!({"war_readiness": 3, "expansion": 3, "openness": 2})),
            levels: Some(json!({"military": 2, "holdings": 1})),
            relation: Some(json!({})),
            attitude: Some(json!({})),
            compact_breach: Some(0.0),
            ..SectRecord::default()
        },
    );
    sid
}

fn set_relation(db: &mut WorldDb, a: SectId, b: SectId, rel: &str, att: f64) {
    let (a_s, b_s) = (a.to_string(), b.to_string());
    for (sid, opp) in [(a, &b_s), (b, &a_s)] {
        if let Some(s) = db.sects.get_mut(sid) {
            let mut rmap = match s.relation.take() {
                Some(Value::Object(m)) => m,
                _ => serde_json::Map::new(),
            };
            rmap.insert(opp.clone(), Value::String(rel.to_owned()));
            s.relation = Some(Value::Object(rmap));
            let mut amap = match s.attitude.take() {
                Some(Value::Object(m)) => m,
                _ => serde_json::Map::new(),
            };
            amap.insert(opp.clone(), json!(att));
            s.attitude = Some(Value::Object(amap));
        }
    }
}

fn build_compact_world() -> (WorldDb, SectId, SectId, SectId, OrdMap<SectId, [usize; 5]>) {
    let mut db = WorldDb::new();
    let s1 = mk_great_sect(
        &mut db,
        1,
        "Thiên Xu Tông",
        "r1",
        "l1",
        Some("compact_keeper"),
    );
    let s2 = mk_great_sect(&mut db, 2, "Xích Diễm Tông", "r2", "l2", None);
    let s3 = mk_great_sect(&mut db, 3, "Băng Tâm Môn", "r3", "l3", None);
    for (raw, name, rid, holder) in [
        (1, "Thiên Xu Phong", "r1", "s1"),
        (2, "Xích Diễm Phong", "r2", "s2"),
        (3, "Băng Tâm Phong", "r3", "s3"),
    ] {
        let pid = PlaceId::new(nz(raw));
        db.places.insert_with_id(
            pid,
            PlaceRecord {
                id: pid.to_string(),
                name: name.to_owned(),
                region_id: Some(rid.to_owned()),
                holder: Some(Value::String(holder.to_owned())),
                territory: Some(Value::String(holder.to_owned())),
                ..PlaceRecord::default()
            },
        );
        let reg_id = RegionId::new(nz(raw));
        db.regions.insert_with_id(
            reg_id,
            RegionRecord {
                id: rid.to_owned(),
                name: format!("Reg {raw}"),
                holder: Some(Value::String(holder.to_owned())),
                places: vec![pid.to_string()],
                ..RegionRecord::default()
            },
        );
    }
    for (raw, rid, nbs) in [
        (1, "r1", vec!["v2"]),
        (2, "r2", vec!["v1", "v3"]),
        (3, "r3", vec!["v2"]),
    ] {
        let vid = ProvinceId::new(nz(raw));
        db.provinces.insert_with_id(
            vid,
            ProvinceRecord {
                id: format!("v{raw}"),
                key: format!("prov_{raw}"),
                name: format!("Prov {raw}"),
                region_id: rid.to_owned(),
                neighbours: nbs
                    .into_iter()
                    .map(|p| ProvinceNeighbourEntry {
                        province: p.to_owned(),
                        border: 1,
                    })
                    .collect(),
                ..ProvinceRecord::default()
            },
        );
    }
    for (s, base_id) in [(s1, 10_u32), (s2, 20), (s3, 30)] {
        let pid = PersonId::new(nz(base_id));
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("Elder_{base_id}"),
                alive: true,
                sect_id: Some(s.to_string()),
                realm_index: 3,
                ..PersonRecord::default()
            },
        );
    }
    let mut counts = OrdMap::new();
    counts.insert(s1, [20, 15, 10, 6, 3]);
    counts.insert(s2, [8, 6, 4, 2, 1]);
    counts.insert(s3, [4, 2, 1, 0, 0]);
    (db, s1, s2, s3, counts)
}

#[test]
fn rc19_3a_01_curated_showcase_and_auction_artifacts_have_real_combat_stats() {
    let _gd = load_gd();
    let cat = goods_catalogue().must();

    let mut showcase_artifacts = 0usize;
    let mut auction_artifacts = 0usize;
    let mut with_element = 0usize;
    let mut with_affixes = 0usize;
    let mut g3_combat_artifacts = 0usize;
    let mut g3_with_arts = 0usize;

    let mut inspect_artifact = |it: &sim_data::ItemRecord, label: &str| {
        let base_id = it.base.as_deref().must();
        let tier = it.tier.must();
        let grade = it.grade.must();
        let expected = cat.artifact_combat_stats(base_id, tier, grade).must();
        let atk = it.attack.must();
        let def = it.defense.must();
        assert!(
            (atk - expected.attack).abs() < 1e-6 && (def - expected.defense).abs() < 1e-6,
            "{label} ({base_id} T{tier} G{grade}) stats mismatch: got ({atk},{def}), expected ({},{})",
            expected.attack,
            expected.defense
        );
        if expected.attack > 0.0 || expected.defense > 0.0 {
            assert!(
                atk > 0.0 || def > 0.0,
                "{label} combat-capable base {base_id} must have positive attack or defense"
            );
        }
        assert_eq!(
            it.extras.get("damage_type").and_then(Value::as_str),
            Some(expected.damage_type.as_str()),
            "{label} must stamp authored damage_type"
        );
        assert_eq!(
            it.extras.get("weight").and_then(Value::as_i64),
            Some(expected.weight),
            "{label} must stamp authored weight"
        );
        if it.element.as_deref().is_some_and(|e| !e.is_empty()) {
            with_element += 1;
        }
        let aff_list = it.affixes.as_ref().and_then(Value::as_array).must();
        if !aff_list.is_empty() {
            with_affixes += 1;
        }
        for aff in aff_list {
            let aid = aff.get("id").and_then(Value::as_str).unwrap_or("");
            let aval = aff.get("value").and_then(Value::as_f64).unwrap_or(0.0);
            assert!(
                !aid.is_empty() && aval > 0.0,
                "{label} rolled invalid affix {aff:?}"
            );
            if matches!(base_id, "nhan" | "ngoc_boi") {
                assert!(
                    !matches!(aid, "liet" | "kien" | "nguyen_to"),
                    "{label} jewelry {base_id} must respect exclude_roles, got {aid}"
                );
            }
            if it.element.as_deref().unwrap_or("").is_empty() {
                assert_ne!(
                    aid, "nguyen_to",
                    "{label} elementless artifact must not roll element_bound affix"
                );
            }
        }
        if grade >= 3 && (expected.attack > 0.0 || expected.defense > 0.0) {
            g3_combat_artifacts += 1;
            if it
                .arts
                .as_ref()
                .and_then(Value::as_array)
                .is_some_and(|arr| {
                    arr.iter()
                        .any(|v| v.as_str().is_some_and(|s| !s.is_empty()))
                })
            {
                g3_with_arts += 1;
            }
        }
    };

    // 1. Curated Pavilion Showcase artifacts across city & great_seat venues.
    for pkind in ["city", "great_seat"] {
        let (mut db, _, _, _, _, l1) = make_sandbox_db(false);
        if let Some(pl) = db.places.get_mut(l1) {
            pl.kind = Some(pkind.to_owned());
        }
        for year in 1..=35 {
            let _ = curate_showcase_yearly(&mut db, year, "w19_showcase_seed");
            let sc_owner = showcase_owner("l1");
            for &iid in db.items_by_owner(&sc_owner) {
                let it = db.items.get(iid).must();
                if it.kind.as_deref() == Some("artifact") {
                    showcase_artifacts += 1;
                    inspect_artifact(it, "showcase");
                }
            }
        }
    }

    // 2. Curated House Auction artifact lots across city & great_seat venues.
    for pkind in ["city", "great_seat"] {
        let (mut db, _, _, _, _, l1) = make_sandbox_db(false);
        if let Some(pl) = db.places.get_mut(l1) {
            pl.kind = Some(pkind.to_owned());
        }
        for seed in 1_u64..=30 {
            let auc_id = create_announced_auction(&mut db, "l1", 10, 14, 4, seed * 53).must();
            let aid: AuctionId = parse_prefixed_id("c", &auc_id).must();
            let item_ids: Vec<ItemId> = db
                .auctions
                .get(aid)
                .must()
                .lots
                .iter()
                .filter_map(|l| l.get("item_id").and_then(Value::as_str))
                .filter_map(|s| s.parse::<ItemId>().ok())
                .collect();
            for iid in item_ids {
                let it = db.items.get(iid).must();
                if it.kind.as_deref() == Some("artifact") {
                    auction_artifacts += 1;
                    inspect_artifact(it, "auction");
                }
            }
        }
    }

    assert!(
        showcase_artifacts > 0,
        "expected curated Showcase artifacts"
    );
    assert!(
        auction_artifacts > 0,
        "expected curated House Auction artifacts"
    );
    assert!(
        with_element > 0,
        "expected element rolls on curated artifacts"
    );
    assert!(
        with_affixes > 0,
        "expected rolled affixes on Grade 2+ curated artifacts"
    );
    assert!(
        g3_combat_artifacts > 0,
        "expected Grade 3+ curated combat artifacts"
    );
    assert_eq!(
        g3_with_arts, g3_combat_artifacts,
        "every Grade 3+ combat-statted curated artifact must carry a masterwork art"
    );
}

#[test]
fn rc19_3a_02_crafted_retail_stock_includes_seasonal_workshop_output_on_y200() {
    let _gd = load_gd();

    // 1. Direct contract checks for `IC-W19-MARKET-STOCK` (`live_entry_stock`).
    let legacy_zero = json!({"stock": 0.0, "s": 102.0})
        .as_object()
        .cloned()
        .must();
    assert_eq!(live_entry_stock("crafted", &legacy_zero), 0.0);

    let legacy_with_out = json!({"stock": 0.0, "s": 53.07, "out": 53.07})
        .as_object()
        .cloned()
        .must();
    assert!((live_entry_stock("crafted", &legacy_with_out) - 53.07).abs() < 1e-9);
    // Raw `classes` bucket ignores `out` and reports carried stock alone.
    assert_eq!(live_entry_stock("classes", &legacy_with_out), 0.0);

    let normalized_fallback = json!({"s": 10.0, "supply_last": 25.0})
        .as_object()
        .cloned()
        .must();
    assert!((live_entry_stock("crafted", &normalized_fallback) - 35.0).abs() < 1e-9);
    assert!((live_entry_stock("classes", &normalized_fallback) - 10.0).abs() < 1e-9);

    // 2. Live Y200 fixture (`mk:s3` at player Turn-0 `l51`): `artifact2` & `talisman1` are buyable.
    let (mut db, player_id) = load_y200_db();
    db.ledger.seed_balance(&Holder::Player, 10_000.0);
    let m_s3 = db.markets.get("mk:s3").must();
    let cr = m_s3.fields.get("crafted").and_then(Value::as_object).must();
    let a2_obj = cr.get("artifact2").and_then(Value::as_object).must();
    let t1_obj = cr.get("talisman1").and_then(Value::as_object).must();
    assert_eq!(
        a2_obj
            .get("stock")
            .or_else(|| a2_obj.get("s"))
            .and_then(Value::as_f64),
        Some(0.0)
    );
    assert!(live_entry_stock("crafted", a2_obj) > 50.0);
    assert!(live_entry_stock("crafted", t1_obj) > 25.0);

    let p_before = db.ledger.balance(&Holder::Player);
    let pool_before = db.ledger.balance(&Holder::Pool(MarketKey("s3".to_owned())));
    let buy_a2 = bulk_buy(&mut db, player_id, "l51", "artifact2", 2, 0.0);
    assert!(buy_a2.ok, "Y200 l51 artifact2 x2 must succeed: {buy_a2:?}");
    let buy_t1 = bulk_buy(&mut db, player_id, "l51", "talisman1", 3, 0.0);
    assert!(buy_t1.ok, "Y200 l51 talisman1 x3 must succeed: {buy_t1:?}");

    // Formula H conservation: exact integer stones moved Player -> Pool("s3").
    let spent = (buy_a2.total_stones + buy_t1.total_stones) as f64;
    assert!((p_before - db.ledger.balance(&Holder::Player) - spent).abs() < 1e-6);
    assert!(
        (db.ledger.balance(&Holder::Pool(MarketKey("s3".to_owned()))) - pool_before - spent).abs()
            < 1e-6
    );

    // Over-buying past `carried + out` still cleanly fails `out_of_stock`.
    let over_a2 = bulk_buy(&mut db, player_id, "l51", "artifact2", 1, 0.0);
    assert!(
        !over_a2.ok && over_a2.reason == "out_of_stock",
        "buying past artifact2 workshop output must fail out_of_stock, got {over_a2:?}"
    );
}

#[test]
fn rc19_3a_03_compact_keeper_enforces_during_ai_cooldown_and_petition_thien_xu() {
    // Part A: Active conqueror (`ws >= 15`) triggers compact_keeper intervention EVEN WHEN:
    // - global `last_ai_war_year` is within 10-year cooldown,
    // - `active_wars >= 3`,
    // - `war_mult == 0.0` (blocking organic RNG roll),
    // - symmetric 60-year pair cooldown `last_war_year` is active.
    {
        let (mut db, s1, s2, s3, mut counts) = build_compact_world();
        let s4 = mk_great_sect(&mut db, 4, "Linh Vũ Tông", "r4", "l4", None);
        let s5 = mk_great_sect(&mut db, 5, "Cửu Hoa Môn", "r5", "l5", None);
        let s6 = mk_great_sect(&mut db, 6, "Huyền Vũ Phái", "r6", "l6", None);
        let s7 = mk_great_sect(&mut db, 7, "Thái Ất Tông", "r7", "l7", None);
        for s in [s4, s5, s6, s7] {
            counts.insert(s, [4, 2, 1, 0, 0]);
        }
        set_relation(&mut db, s1, s2, "peace", 0.0);
        // Active conquest war s2 -> s3 with high threshold so post-resolve warscore stays >= 15
        // and < threshold, plus two unrelated wars -> active_wars = 3.
        open_war(
            &mut db,
            &WarRecord {
                attacker: s2,
                defender: s3,
                goal: "region".to_owned(),
                target_region: Some("r3".to_owned()),
                warscore: 16,
                goal_threshold: 68,
                started_year: 1204,
                started_season: 1,
            },
        );
        open_war(
            &mut db,
            &WarRecord {
                attacker: s4,
                defender: s5,
                goal: "border_clash".to_owned(),
                target_region: Some("r5".to_owned()),
                warscore: 5,
                goal_threshold: 36,
                started_year: 1204,
                started_season: 1,
            },
        );
        open_war(
            &mut db,
            &WarRecord {
                attacker: s6,
                defender: s7,
                goal: "border_clash".to_owned(),
                target_region: Some("r7".to_owned()),
                warscore: 5,
                goal_threshold: 36,
                started_year: 1204,
                started_season: 1,
            },
        );
        // Stamp 10-year global cooldown, 60-year pair cooldown, and war_mult = 0.0.
        db.world
            .w_wars
            .get_or_insert_with(Default::default)
            .insert("last_ai_war_year".to_owned(), json!(1204));
        if let Some(sa) = db.sects.get_mut(s1) {
            sa.extras.insert(format!("last_war_year:{s2}"), json!(1200));
        }
        db.world
            .w_storyteller_rules
            .get_or_insert_with(Default::default)
            .insert("war_mult".to_owned(), json!(0.0));

        let str_map = strengths(&db, &counts);
        assert!(
            str_map.get(&s2).copied().unwrap_or(0.0) > str_map.get(&s3).copied().unwrap_or(0.0)
        );

        let mut rng = GodotPcg32::from_seed(7);
        let _ = run_s3_sects(&mut db, &S3Config::default(), &counts, 1205, 0, 7, &mut rng).must();

        let wars = db
            .world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        assert!(
            wars.iter().any(|w| {
                w.get("a").and_then(Value::as_str) == Some("s1")
                    && w.get("d").and_then(Value::as_str) == Some("s2")
                    && w.get("goal").and_then(Value::as_str) == Some("compact_enforce")
            }),
            "compact_keeper must intervene on active conqueror during cooldown/war-cap, wars={wars:?}"
        );
        assert_eq!(
            db.world
                .w_wars
                .as_ref()
                .and_then(|m| m.get("last_ai_war_year"))
                .and_then(Value::as_i64),
            Some(1204),
            "compact_enforce must NOT stamp last_ai_war_year"
        );
    }

    // Part B: `petition_thien_xu` (`compact_breach >= 2.0`) triggers deterministic priority
    // enforcement even during global `last_ai_war_year` cooldown and `war_mult == 0.0`.
    {
        let (mut db, _s1, s2, s3, counts) = build_compact_world();
        if let Some(rec2) = db.sects.get_mut(s2) {
            rec2.compact_breach = Some(2.0);
        }
        if let Some(rec3) = db.sects.get_mut(s3) {
            rec3.compact_breach = Some(3.0);
        }
        db.world
            .w_wars
            .get_or_insert_with(Default::default)
            .insert("last_ai_war_year".to_owned(), json!(1204));
        db.world
            .w_storyteller_rules
            .get_or_insert_with(Default::default)
            .insert("war_mult".to_owned(), json!(0.0));

        let mut rng = GodotPcg32::from_seed(11);
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1205,
            0,
            11,
            &mut rng,
        )
        .must();

        let wars = db
            .world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        assert!(
            wars.iter().any(|w| {
                w.get("a").and_then(Value::as_str) == Some("s1")
                    && w.get("d").and_then(Value::as_str) == Some("s3")
                    && w.get("goal").and_then(Value::as_str) == Some("compact_enforce")
            }),
            "compact_keeper must deterministically pick highest-breach target s3 (3.0 > 2.0), wars={wars:?}"
        );
    }

    // Part C: Strained keeper (treasury < stipends) or keeper already at war does NOT intervene.
    {
        let (mut db, s1, s2, s3, counts) = build_compact_world();
        let mut st_map = OrdMap::new();
        st_map.insert("s1".to_owned(), 500.0);
        db.ledger.set_stipends_by_sect(st_map);
        db.ledger.seed_balance(&Holder::Sect(s1), 0.0);
        if let Some(rec2) = db.sects.get_mut(s2) {
            rec2.compact_breach = Some(3.5);
        }
        let mut rng = GodotPcg32::from_seed(13);
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1205,
            0,
            13,
            &mut rng,
        )
        .must();
        let wars = db
            .world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        assert!(
            !wars
                .iter()
                .any(|w| w.get("goal").and_then(Value::as_str) == Some("compact_enforce")),
            "strained compact_keeper must not launch compact_enforce"
        );
        // Keeper already at war (even when thriving) also does not launch a second compact_enforce war.
        db.ledger.seed_balance(&Holder::Sect(s1), 5_000.0);
        open_war(
            &mut db,
            &WarRecord {
                attacker: s1,
                defender: s3,
                goal: "border_clash".to_owned(),
                target_region: Some("r3".to_owned()),
                warscore: 0,
                goal_threshold: 36,
                started_year: 1204,
                started_season: 2,
            },
        );
        let _ = run_s3_sects(
            &mut db,
            &S3Config::default(),
            &counts,
            1205,
            1,
            14,
            &mut rng,
        )
        .must();
        let wars2 = db
            .world
            .w_wars
            .as_ref()
            .and_then(|m| m.get("wars"))
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        assert!(
            !wars2
                .iter()
                .any(|w| w.get("goal").and_then(Value::as_str) == Some("compact_enforce")),
            "at-war compact_keeper must not launch compact_enforce"
        );
    }
}

#[test]
fn rc19_3a_04_crafted_classes_exclude_phantom_artifact1_and_buy_by_base_id() {
    let gd = load_gd();
    let cat = GoodsCatalogue::from_game_data(&gd);

    let crafted = cat.crafted_classes();
    assert_eq!(
        crafted.len(),
        14,
        "crafted_classes must match oracle's 14 canonical classes, got {crafted:?}"
    );
    assert!(
        !crafted.iter().any(|c| c == "artifact1"),
        "phantom artifact1 must be absent from crafted_classes: {crafted:?}"
    );
    assert!(cat.class_good("artifact1").is_none());
    assert!(cat.class_unit_value("artifact1").is_none());
    for cid in [
        "artifact2",
        "artifact3",
        "artifact4",
        "artifact5",
        "artifact6",
        "pill1",
        "pill2",
        "pill3",
        "pill4",
        "pill5",
        "talisman1",
        "talisman2",
        "talisman3",
        "talisman4",
    ] {
        assert!(
            crafted.iter().any(|c| c == cid),
            "canonical crafted class {cid} missing from {crafted:?}"
        );
    }

    // Every artifact base resolves to Tier-1 `artifact2`, never phantom `artifact1`.
    for b in &gd.items_artifacts.bases {
        if let Some(id) = b.get("id").and_then(sim_data::DataVal::as_str) {
            let g = cat.good(id).must();
            assert_eq!(
                g.class_id, "artifact2",
                "base {id} must resolve to artifact2, got {}",
                g.class_id
            );
        }
    }

    // Buying by base ID `"phi_kiem"` on Y200 `l51` succeeds (previously failed `"not_for_sale"`).
    let (mut db, player_id) = load_y200_db();
    db.ledger.seed_balance(&Holder::Player, 10_000.0);
    let buy = bulk_buy(&mut db, player_id, "l51", "phi_kiem", 1, 0.0);
    assert!(buy.ok, "Y200 l51 base-ID bulk_buy phi_kiem failed: {buy:?}");
}

#[test]
fn rc19_3a_05_workshop_draw_applies_mu_and_seeds_crafted_before_calibration() {
    let gd = load_gd();
    let cat = GoodsCatalogue::from_game_data(&gd);

    // 1. Verify precomputed `mu` ratios match oracle craft_economy.gd:350-455.
    assert!(cat.crafted_mu("pill1") > 3.0 && cat.crafted_mu("pill1") < 5.5);
    assert!(cat.crafted_mu("talisman1") > 2.0 && cat.crafted_mu("talisman1") < 3.0);
    assert!(cat.crafted_mu("artifact2") > 0.9 && cat.crafted_mu("artifact2") < 1.1);
    assert!(cat.crafted_mu("artifact4") > 3.5 && cat.crafted_mu("artifact4") < 4.5);
    assert!(cat.crafted_mu("artifact6") > 35.0 && cat.crafted_mu("artifact6") < 40.0);

    // 2. Seasonal workshop raw drawdown divides `plan` by `ps_at * mu` (not `ps_at` alone).
    let mut cfg = economy_config().clone();
    cfg.links.enabled = false;
    let run_pill_draw = |plan_p1: f64| -> f64 {
        let (mut db, _, _, _, _, _) = make_sandbox_db(false);
        s1_begin_season(&mut db, 200, 0, 800);
        let pids: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
        for pid in pids {
            if let Some(p) = db.people.get_mut(pid) {
                p.alive = false;
            }
        }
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
            let mut raw_classes = serde_json::Map::new();
            for rc in cat.raw_classes() {
                let kind: String = rc.chars().take_while(|c| !c.is_ascii_digit()).collect();
                raw_classes.insert(
                    rc,
                    json!({"kind": kind, "p": 1.0, "s": 1_000.0, "bs": 0.5, "d_scale": 1.0, "cover": 1.5, "supply_last": 100.0}),
                );
            }
            m.fields
                .insert("classes".to_owned(), Value::Object(raw_classes));
            m.fields.insert(
                "crafted".to_owned(),
                json!({
                    "pill1": {"kind": "pill", "p": 1.0, "s": 50.0, "plan": plan_p1, "d_min": 1.0}
                }),
            );
        }
        let _ = s7_economy(&mut db, &cfg, None);
        db.markets.get("mk:s1").must().fields.get("classes").must()["herb1"]["d"]
            .as_f64()
            .unwrap_or(0.0)
    };
    let plan_p1 = 100.0_f64;
    let delta_craft_in = run_pill_draw(plan_p1) - run_pill_draw(0.0);
    let expected_need = plan_p1 / (cfg.crafted.ps.max(0.1) * cat.crafted_mu("pill1").max(0.1));
    assert!(
        (delta_craft_in - expected_need).abs() < 1e-4,
        "pill1 craft drawdown must equal plan/(ps*mu)={expected_need:.4}, got {delta_craft_in:.4}"
    );

    // 3. New-game `calibrate_markets` seeds empty `crafted` before `estimate_cal_craft_draw` runs.
    let (mut ng_db, _, _, _, _, _) = make_sandbox_db(false);
    s1_begin_season(&mut ng_db, 1, 0, 0);
    if let Some(m) = ng_db.markets.get_mut("mk:s1") {
        m.fields.shift_remove("crafted");
        m.fields.insert(
            "classes".to_owned(),
            json!({
                "herb1": {"kind": "herb", "p": 1.0, "s": 0.0, "bs": 0.0, "d_scale": 1.0},
                "ore1": {"kind": "ore", "p": 1.0, "s": 0.0, "bs": 0.0, "d_scale": 1.0}
            }),
        );
    }
    // Zero province supply so `d_scale` stays 0 and calibrated `herb1.d` equals pure craft draw.
    if let Some(prov) = ng_db.provinces.get_mut(id_or_min::<ProvinceId>(1)) {
        prov.own_value = Some(json!({}));
    }
    let _ = s7_economy(&mut ng_db, &cfg, None);
    let ng_mk = ng_db.markets.get("mk:s1").must();
    let ng_cr = ng_mk
        .fields
        .get("crafted")
        .and_then(Value::as_object)
        .must();
    assert_eq!(
        ng_cr.len(),
        14,
        "New Game calibration must seed 14 crafted classes"
    );
    assert!(
        !ng_cr.contains_key("artifact1"),
        "New Game calibration must never seed phantom artifact1"
    );
    let ng_herb1_d = ng_mk.fields.get("classes").must()["herb1"]["d"]
        .as_f64()
        .unwrap_or(0.0);
    assert!(
        ng_herb1_d > 0.0,
        "New Game calibration must include pill craft draw in herb1.d before stepping, got {ng_herb1_d}"
    );
}
