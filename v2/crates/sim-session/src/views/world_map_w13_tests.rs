//! Wave 13 Sub-Lane `5C` unit regression tests (Cluster A Part 1: Market, MapSnapshot,
//! CharacterFinder, Map Travelers, Tooltips).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{FrontendBlock, SettingsView, TravelerScope};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, RegionRecord, SectRecord,
};
use sim_state::{SessionState, WorldDb};

use crate::SimHost;
use crate::host_views::{MapSnapshotParams, build_map_snapshot_with_watched};
use crate::views::observer_god::{CharacterFinderQuery, build_character_finder_filtered};
use crate::views::tooltips::build_tooltip_detail;
use crate::views::world::build_market_detail_for;

pub(super) fn shared_game_data() -> Arc<GameData> {
    static GD: OnceLock<Arc<GameData>> = OnceLock::new();
    Arc::clone(GD.get_or_init(|| {
        let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("..")
            .join("..")
            .join("assets")
            .join("data");
        Arc::new(GameData::load(&FsAssetSource::new(data_dir, None)).expect("load GameData"))
    }))
}

pub(super) fn mk_person(id_num: u32, name: &str) -> (PersonId, PersonRecord) {
    let pid = PersonId::from_u32(id_num).expect("pid");
    let rec = PersonRecord {
        id: pid.to_string(),
        name: name.to_owned(),
        alive: true,
        age: 30.0,
        realm_index: 1,
        level: 15,
        ..PersonRecord::default()
    };
    (pid, rec)
}

pub(super) fn mk_place(
    id_num: u32,
    name: &str,
    region_id: &str,
    tile: [i32; 2],
) -> (PlaceId, PlaceRecord) {
    let lid = PlaceId::from_u32(id_num).expect("lid");
    let pl = PlaceRecord {
        id: lid.to_string(),
        name: name.to_owned(),
        region_id: Some(region_id.to_owned()),
        tile: Some(json!(tile)),
        market: Some(true),
        density: Some(2.0),
        danger: Some(3.0),
        ..PlaceRecord::default()
    };
    (lid, pl)
}

pub(super) fn mk_sect(id_num: u32, key: &str, name: &str) -> (SectId, SectRecord) {
    let sid = SectId::from_u32(id_num).expect("sid");
    let s = SectRecord {
        id: sid.to_string(),
        key: key.to_owned(),
        name: name.to_owned(),
        kind: Some("great".to_owned()),
        status: Some("active".to_owned()),
        alignment: Some("chinh".to_owned()),
        ..SectRecord::default()
    };
    (sid, s)
}

/// `RC5C-P0-03` + `IC-03`: MarketView real cargo, black-market hub `l35`, `shadow_fence_mult == 0.70`,
/// local-only `shadow_lots`, `claim:<place>:<pid>` claim_box_count, plus `max_buy_qty` & `base_value_lt`.
#[test]
fn market_view_cargo_shadow_desk_and_place_claim_box() {
    let gd = shared_game_data();
    let mut db = WorldDb::default();
    let reg = RegionRecord {
        id: "r8".to_owned(),
        name: "Region 8".to_owned(),
        ..RegionRecord::default()
    };
    db.regions.insert(RegionId::from_u32(8).expect("rid"), reg);

    let (l35_id, mut l35) = mk_place(35, "Truong Van Thanh", "r8", [10, 12]);
    l35.continent_id = Some(35);
    db.upsert_place(l35_id, l35);

    let mut mk = MarketRecord::default();
    mk.fields.insert("regions".to_owned(), json!(["r8"]));
    mk.fields.insert(
        "classes".to_owned(),
        json!({
            "herb1": { "p": 1.2, "s": 5.0, "pool": { "ngung_khi_thao": 4.0 } }
        }),
    );
    db.markets.insert("mk:s1".to_owned(), mk);

    let (pid, mut player) = mk_person(1, "Market Player");
    player.is_player = true;
    player.location_id = Some("l35".to_owned());
    db.upsert_person(pid, player);

    let iid1 = ItemId::from_u32(1).expect("i1");
    db.upsert_item(
        iid1,
        ItemRecord {
            id: iid1.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            qty: Some(3.0),
            ..ItemRecord::default()
        },
    );

    let iid2 = ItemId::from_u32(2).expect("i2");
    db.upsert_item(
        iid2,
        ItemRecord {
            id: iid2.to_string(),
            owner_id: Some("claim:l35:p1".to_owned()),
            kind: Some("artifact".to_owned()),
            ..ItemRecord::default()
        },
    );

    let iid3 = ItemId::from_u32(3).expect("i3");
    db.upsert_item(
        iid3,
        ItemRecord {
            id: iid3.to_string(),
            owner_id: Some("claim:l42:p1".to_owned()),
            kind: Some("artifact".to_owned()),
            ..ItemRecord::default()
        },
    );

    let mut ledgers = OrdMap::new();
    ledgers.insert(
        "shadow_lots".to_owned(),
        json!([
            { "id": "sl_local", "place_id": "l35", "name": "Blood Blade", "kind": "artifact", "grade": 2, "price": 500.0, "sold": false },
            { "id": "sl_sold", "place_id": "l35", "name": "Sold Blade", "kind": "artifact", "grade": 2, "price": 500.0, "sold": true },
            { "id": "sl_other", "place_id": "l42", "name": "Remote Slip", "kind": "manual", "grade": 3, "price": 800.0, "sold": false }
        ]),
    );
    db.world.w_world_ledgers = Some(ledgers);

    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };

    let view = build_market_detail_for(Some("l35"), &session, &db, Some(&gd));
    assert!(view.cargo_weight >= 3.0);
    assert!(view.cargo_capacity > 0.0);
    assert!(view.has_shadow_desk);
    assert!((view.shadow_fence_mult - 0.70).abs() < 1e-6);
    assert_eq!(view.shadow_lots.len(), 1);
    assert_eq!(view.shadow_lots[0].lot_id, "sl_local");
    assert_eq!(view.claim_box_count, 1);

    let herb_quote = view
        .prices
        .iter()
        .find(|p| p.good_id == "ngung_khi_thao")
        .expect("herb price row");
    // `RC14-5C-32` (`IC-W14-M3-04`): pool is LT-denominated (`4.0`), converted to purchasable units.
    let expected_units = (4.0 / herb_quote.base_value_lt.max(1e-9)).floor() as u32;
    assert_eq!(herb_quote.max_buy_qty, expected_units);
    assert_eq!(herb_quote.max_buy_qty, 2);
    assert!(herb_quote.base_value_lt > 0.0);
}

/// `RC5C-P0-05` + `IC-07`: All 10 canonical map lenses + bidirectional aliases, truce-aware
/// `diplomatic`, `calamity` parity with `world_summary().in_calamity`, `color_slot` from
/// `owner_sect_id`, and populated `region_holder_id`, `sect_labels`, `region_labels`.
#[test]
fn map_snapshot_normalizes_all_10_canonical_lenses_and_metadata() {
    let mut host = SimHost::default();
    let (s1_id, mut s1) = mk_sect(1, "thien_xu", "Thien Xu");
    let (s2_id, mut s2) = mk_sect(2, "tung_dao", "Tung Dao");
    s1.relation = Some(json!({ "s2": "war" }));
    s2.relation = Some(json!({ "s1": "war" }));
    s1.truce = Some(json!({ "s2": 10 }));
    host.db.sects.insert(s1_id, s1);
    host.db.sects.insert(s2_id, s2);

    let (s3_id, mut s3) = mk_sect(3, "lac_ha", "Lac Ha");
    s3.relation = Some(json!({ "s4": "war" }));
    host.db.sects.insert(s3_id, s3);

    host.db.regions.insert(
        RegionId::from_u32(1).expect("r1"),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Eastern Domain".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );

    let (l1_id, mut l1) = mk_place(1, "Peak City", "r1", [20, 30]);
    l1.holder = Some(json!("s3"));
    l1.temp_c = Some(30.0);
    l1.danger = Some(7.0);
    host.db.upsert_place(l1_id, l1);

    host.db.provinces.insert(
        ProvinceId::from_u32(1).expect("v1"),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Peak Province".to_owned(),
            region_id: "r1".to_owned(),
            seat_place: Some("l1".to_owned()),
            places: vec!["l1".to_owned()],
            population: Some(500.0),
            production_total: Some(300.0),
            infra: Some(50.0),
            ..ProvinceRecord::default()
        },
    );

    host.db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 3,
            ..GreatProjectRecord::default()
        },
    );

    let mut ev_cycles = OrdMap::new();
    ev_cycles.insert(
        "active_cycles".to_owned(),
        json!([{ "kind": "beast_tide", "status": "active" }]),
    );
    host.db
        .world
        .extras
        .insert("w_evergreen_cycles".to_owned(), ev_cycles);

    let alias_pairs = [
        ("sects", "sect_realms"),
        ("biomes", "geography"),
        ("qi", "qi_density"),
        ("population", "population"),
        ("development", "tax_base"),
        ("dev", "tax_base"),
        ("production", "tax_base"),
        ("works", "great_projects"),
        ("danger", "danger_beasts"),
        ("trade", "trade_routes"),
        ("wars", "diplomatic"),
        ("era", "calamity"),
    ];
    for (alias, canonical) in alias_pairs {
        let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
            year: host.year,
            season: host.season,
            lens: alias,
            locale: "en",
            observer_mode: true,
            frontend: &host.frontend,
            watched_targets: &host.watched_targets,
            session: &host.session,
            db: &host.db,
            game_data: None,
        });
        assert_eq!(snap.lens, canonical);
        assert_eq!(
            snap.sect_labels.get("s1").map(String::as_str),
            Some("Thien Xu")
        );
        assert_eq!(
            snap.region_labels.get("r1").map(String::as_str),
            Some("Eastern Domain")
        );
        let cell = &snap.provinces[0];
        assert_eq!(cell.owner_sect_id.as_deref(), Some("s3"));
        assert_eq!(cell.region_holder_id.as_deref(), Some("s1"));
        assert_eq!(cell.color_slot, 3);
        if canonical == "great_projects" {
            assert!(cell.metric_norm > 0.0);
        }
        if canonical == "calamity" {
            assert!(host.world_summary().in_calamity);
            assert!(cell.metric_norm >= 0.5);
        }
        if canonical == "diplomatic" {
            assert!((cell.metric_norm - 1.0).abs() < 1e-6);
        }
    }

    let (p1_id, mut p1) = mk_person(1, "Player");
    p1.sect_id = Some("s1".to_owned());
    host.db_mut().upsert_person(p1_id, p1);
    host.session_mut().player_id = "p1".to_owned();
    assert!(!host.world_summary().player_at_war);
}

/// `RC5C-P0-06`: CharacterFinder filters `person_ids` and `location_filter` BEFORE pagination,
/// excludes beasts by default, and populates `is_beast`.
#[test]
fn character_finder_filters_before_pagination_and_excludes_beasts() {
    let mut db = WorldDb::default();
    for idx in 1..=60_u32 {
        let (pid, mut p) = mk_person(idx, &format!("Cultivator {idx}"));
        p.location_id = Some(if idx == 55 { "l99" } else { "l1" }.to_owned());
        p.realm_index = if idx == 55 { 0 } else { 3 };
        db.upsert_person(pid, p);
    }
    let (bid, mut beast) = mk_person(200, "Azure Tiger");
    beast.is_beast = true;
    beast.location_id = Some("l99".to_owned());
    db.upsert_person(bid, beast);

    let loc_view = build_character_finder_filtered(
        &CharacterFinderQuery {
            query: "",
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 10,
            person_ids: None,
            location_filter: Some("l99"),
            in_active_drama: None,
            trait_filter: None,
            ..CharacterFinderQuery::default()
        },
        &db,
    );
    assert_eq!(loc_view.total, 1);
    assert_eq!(loc_view.rows.len(), 1);
    assert_eq!(loc_view.rows[0].person_id, "p55");
    assert!(!loc_view.rows[0].is_beast);

    let explicit_ids = vec!["p200".to_owned()];
    let beast_view = build_character_finder_filtered(
        &CharacterFinderQuery {
            query: "",
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 10,
            person_ids: Some(&explicit_ids),
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
            ..CharacterFinderQuery::default()
        },
        &db,
    );
    assert_eq!(beast_view.total, 1);
    assert!(beast_view.rows[0].is_beast);
}

/// `RC5C-P1-02`: Tooltips honor explicit `stat:`/`realm:`/`way:`/`art:`/`effect:` prefixes
/// without glossary hijack, resolve `item:` across artifact bases/combat items, and match `vi-VN`.
#[test]
fn tooltips_respect_explicit_typed_prefixes_and_item_catalogs() {
    let gd = shared_game_data();
    let db = WorldDb::default();
    let settings = SettingsView {
        locale: "vi-VN".to_owned(),
        ..SettingsView::default()
    };

    let (_, _, r) = gd.realms.iter().next().expect("at least one realm");
    let tip = build_tooltip_detail(&format!("realm:{}", r.id), &settings, &db, Some(&gd));
    assert!(tip.subtitle.as_deref().unwrap_or("").starts_with("Cấp "));

    if let Some((sk, _)) = gd.character_stat_labels.labels.iter().next() {
        let tip = build_tooltip_detail(&format!("stat:{sk}"), &settings, &db, Some(&gd));
        assert!(tip.subtitle.as_deref().unwrap_or("").starts_with("Chỉ số "));
    }
    if let Some((_, aid, _)) = gd.combat_arts.iter().next() {
        let tip = build_tooltip_detail(&format!("art:{aid}"), &settings, &db, Some(&gd));
        assert!(
            tip.subtitle
                .as_deref()
                .unwrap_or("")
                .starts_with("Chiêu thức ")
        );
    }
    if let Some((_, wid, _)) = gd.dao_ways.iter().next() {
        let tip = build_tooltip_detail(&format!("way:{wid}"), &settings, &db, Some(&gd));
        assert!(tip.subtitle.as_deref().unwrap_or("").starts_with("Đạo "));
    }
    if let Some((_, cid, _)) = gd.combat_items.iter().next() {
        let tip = build_tooltip_detail(&format!("item:{cid}"), &settings, &db, Some(&gd));
        assert!(tip.wiki_slug.is_some());
    }
    if let Some((_, bid, _)) = gd.combat_bases.iter().next() {
        let tip = build_tooltip_detail(&format!("item:{bid}"), &settings, &db, Some(&gd));
        assert!(tip.wiki_slug.is_some());
    }
    if let Some((_, gid, term)) = gd.glossary.iter().find(|(_, _, t)| !t.vi.is_empty()) {
        let tip = build_tooltip_detail(&format!("glossary:{gid}"), &settings, &db, Some(&gd));
        assert_eq!(tip.title, term.vi);
    }
}

/// `RC5C-P1-07`: Map travelers exclude stationary NPCs, respect Mortal FoW on both origin & dest,
/// preserve watched `sample_name`, exclude sectless `tong_chu` from `Elites`, and populate
/// `lead_realm_tier` & `route_tiles`.
#[test]
fn map_travelers_only_in_transit_respects_fow_and_active_elites() {
    let mut db = WorldDb::default();
    let (l1_id, l1) = mk_place(1, "Known Town", "r1", [10, 10]);
    let (l2_id, l2) = mk_place(2, "Unknown Peak", "r1", [20, 20]);
    db.upsert_place(l1_id, l1);
    db.upsert_place(l2_id, l2);

    let (p1_id, mut p1) = mk_person(1, "Stationary Elder");
    p1.location_id = Some("l1".to_owned());
    p1.realm_index = 4;
    db.upsert_person(p1_id, p1);

    let (p2_id, mut p2) = mk_person(2, "Rogue Master");
    p2.location_id = Some("l1".to_owned());
    p2.sect_rank = Some("tong_chu".to_owned());
    p2.realm_index = 2;
    p2.agent = Some(json!({ "travel": { "origin": "l1", "dest": "l2" } }));
    db.upsert_person(p2_id, p2);

    let (p3_id, mut p3) = mk_person(3, "Unwatched Runner");
    p3.location_id = Some("l1".to_owned());
    p3.realm_index = 1;
    p3.attitude = Some(json!(35));
    p3.agent = Some(json!({ "travel": { "origin": "l1", "dest": "l1", "tile": [10, 10] } }));
    db.upsert_person(p3_id, p3);

    let (p4_id, mut p4) = mk_person(4, "Watched Hero");
    p4.location_id = Some("l1".to_owned());
    p4.realm_index = 3;
    p4.attitude = Some(json!(45));
    p4.agent = Some(json!({ "travel": { "origin": "l1", "dest": "l1", "tile": [10, 10] } }));
    db.upsert_person(p4_id, p4);

    let mut session = SessionState {
        player_id: "p999".to_owned(),
        ..SessionState::default()
    };
    session
        .knowledge
        .insert("places".to_owned(), json!({ "l1": true }));

    let mut frontend = FrontendBlock::default();
    frontend.map_traveler_filter.mortal = TravelerScope::All;
    let mut watched = OrdMap::new();
    watched.insert("p4".to_owned(), "person".to_owned());

    let snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: None,
    });
    assert_eq!(snap.travelers.len(), 1);
    let cl = &snap.travelers[0];
    assert_eq!(cl.count, 2);
    assert!(cl.has_watched);
    assert_eq!(cl.sample_name, "Watched Hero");
    assert_eq!(cl.lead_realm_tier, Some(3));
    assert!(!cl.route_tiles.is_empty());

    frontend.map_traveler_filter.observer = TravelerScope::Elites;
    let elite_snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "sect_realms",
        locale: "en",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: None,
    });
    assert!(elite_snap.travelers.is_empty());
}

fn load_y200_sim_host() -> SimHost {
    use std::io::Read as _;
    let gd = shared_game_data();
    let y200_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut file = std::fs::File::open(&y200_path).expect("open y200_prestate.json");
    let mut json = String::new();
    file.read_to_string(&mut json)
        .expect("read y200_prestate.json");
    let mut host = SimHost::new(20_261_227);
    host.attach_game_data(gd);
    let req = serde_json::to_vec(&sim_api::WireRequest::Command {
        command: sim_api::Command::ImportGodotJson { json },
        locale: Some("en".to_owned()),
    })
    .expect("serialize import");
    let reply: sim_api::Reply = serde_json::from_slice(&host.post(&req)).expect("parse reply");
    assert!(matches!(reply, sim_api::Reply::WorldSummary(_)));
    host
}

/// `W21-00-01`, `W21-00-02`, `W21-00-03`, `W21-00-W04`: live `y200_prestate.json` distributions
/// for `trade_routes`, `tax_base`, `danger_beasts`, and `province_list` Qi fallback.
#[test]
fn w21_00_y200_map_lens_distributions_and_province_qi_fallback() {
    let host = load_y200_sim_host();
    let total = host.db.provinces.len();
    assert!(total >= 700, "expected full continent, got {total}");

    let snap_for = |lens: &str| {
        build_map_snapshot_with_watched(&MapSnapshotParams {
            year: host.year,
            season: host.season,
            lens,
            locale: "en",
            observer_mode: true,
            frontend: &host.frontend,
            watched_targets: &host.watched_targets,
            session: &host.session,
            db: &host.db,
            game_data: host.game_data.as_deref(),
        })
    };

    // W21-00-01: trade_routes leaves >= 40% in [0.30, 1.0] and < 15% below 0.14.
    let trade = snap_for("trade_routes");
    let trade_mid_high = trade
        .provinces
        .iter()
        .filter(|c| c.metric_norm >= 0.30 && c.metric_norm <= 1.0)
        .count();
    let trade_low = trade
        .provinces
        .iter()
        .filter(|c| c.metric_norm < 0.14)
        .count();
    assert!(
        trade_mid_high * 100 >= total * 40,
        "trade_routes >=0.30 too low: {trade_mid_high}/{total}"
    );
    assert!(
        trade_low * 100 < total * 15,
        "trade_routes <0.14 too high (market spike collapse): {trade_low}/{total}"
    );

    // W21-00-02: tax_base ("development"/"dev") registers heartlands in [0.35, 0.95].
    let tax = snap_for("development");
    assert_eq!(tax.lens, "tax_base");
    let tax_mid = tax
        .provinces
        .iter()
        .filter(|c| c.metric_norm >= 0.35 && c.metric_norm <= 0.95)
        .count();
    assert!(
        tax_mid * 100 >= total * 40,
        "tax_base [0.35, 0.95] too compressed: {tax_mid}/{total}"
    );

    // W21-00-03: danger_beasts uses fixed / 10.0 ceiling (no moderate-danger border flood).
    let danger = snap_for("danger_beasts");
    let danger_flood = danger
        .provinces
        .iter()
        .filter(|c| c.metric_norm >= 0.45)
        .count();
    assert!(
        danger_flood * 100 < total * 5,
        "danger_beasts >=0.45 flooded: {danger_flood}/{total}"
    );

    // W21-00-W04: ProvinceList falls back to visible prov.places Qi instead of 0.0
    // (preserving Mortal FoW for undiscovered wilds, and covering all visible provinces in Observer).
    let count_pos_qi = |h: &SimHost| {
        let mut pos = 0_usize;
        let mut off = 0_u32;
        loop {
            let page = h.province_list(off, 200);
            if page.rows.is_empty() {
                break;
            }
            pos += page.rows.iter().filter(|r| r.qi > 0.0).count();
            off += page.rows.len() as u32;
            if off >= page.total {
                break;
            }
        }
        pos
    };
    let mortal_pos_qi = count_pos_qi(&host);
    assert!(
        mortal_pos_qi >= 500,
        "expected mortal fallback Qi to lift far above seat-only 177 ({mortal_pos_qi}/{total})"
    );
    let mut obs_host = host;
    obs_host.observer_mode = true;
    let obs_pos_qi = count_pos_qi(&obs_host);
    assert_eq!(
        obs_pos_qi, total,
        "expected every y200 province in observer mode to resolve positive fallback Qi ({obs_pos_qi}/{total})"
    );
}

/// `W21-00-04` + `W21-00-05`: live `item:i*` tooltip resolution in `en`/`vi`/`zh_CN`, static
/// `item:ngung_khi_thao` & `cong_phap` templates, `"1 place"` / `"1 province"`, and zero-pop
/// breakdown suppression.
#[test]
fn w21_00_tooltips_live_items_cong_phap_and_pluralization() {
    let gd = shared_game_data();
    let mut db = WorldDb::default();

    let iid1 = ItemId::from_u32(1).expect("i1");
    db.upsert_item(
        iid1,
        ItemRecord {
            id: "i1".to_owned(),
            name: Some("Thanh Phong Kiếm".to_owned()),
            kind: Some("artifact".to_owned()),
            tier: Some(2),
            grade: Some(3),
            element: Some("kim".to_owned()),
            value: Some(450.0),
            affixes: Some(json!([
                { "stat": "attack_pct", "value": 12.0 }
            ])),
            ..ItemRecord::default()
        },
    );
    let iid2 = ItemId::from_u32(2).expect("i2");
    db.upsert_item(
        iid2,
        ItemRecord {
            id: "i2".to_owned(),
            name: Some("Huyền Hoàng Công".to_owned()),
            tech_id: Some("gen_999".to_owned()),
            tier: Some(1),
            element: Some("tho".to_owned()),
            ..ItemRecord::default()
        },
    );

    for (loc, expected_kind) in [("en", "Artifact"), ("vi-VN", "Pháp Bảo"), ("zh_CN", "法宝")]
    {
        let settings = SettingsView {
            locale: loc.to_owned(),
            ..SettingsView::default()
        };
        let tip = build_tooltip_detail("item:i1", &settings, &db, Some(&gd));
        assert_eq!(tip.title, "Thanh Phong Kiếm");
        assert!(
            tip.subtitle
                .as_deref()
                .unwrap_or("")
                .contains(expected_kind),
            "locale={loc} sub={:?}",
            tip.subtitle
        );
        assert!(!tip.body_markup.contains("No detailed entry"));

        let cp_tip = build_tooltip_detail("item:i2", &settings, &db, Some(&gd));
        assert_eq!(cp_tip.title, "Huyền Hoàng Công");
        assert!(!cp_tip.body_markup.contains("No detailed entry"));
    }

    let en = SettingsView {
        locale: "en".to_owned(),
        ..SettingsView::default()
    };
    let herb_tip = build_tooltip_detail("item:ngung_khi_thao", &en, &db, Some(&gd));
    assert!(herb_tip.wiki_slug.as_deref() == Some("herb/ngung_khi_thao"));

    if let Some((_, cp_id, cp)) = gd.items_cong_phap.templates.iter().next() {
        let tpl_tip = build_tooltip_detail(&format!("item:{cp_id}"), &en, &db, Some(&gd));
        assert_eq!(tpl_tip.title, cp.name);
        assert!(
            tpl_tip
                .subtitle
                .as_deref()
                .unwrap_or("")
                .contains("Technique Manual")
        );
    }

    // W21-00-05: singular "1 place" / "1 province" and breakdown: None when pop == 0.0.
    db.regions.insert(
        RegionId::from_u32(1).expect("r1"),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Lone Reach".to_owned(),
            ..RegionRecord::default()
        },
    );
    let (l1_id, l1) = mk_place(1, "Outpost", "r1", [5, 5]);
    db.upsert_place(l1_id, l1);
    db.provinces.insert(
        ProvinceId::from_u32(1).expect("v1"),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Barren Steppe".to_owned(),
            region_id: "r1".to_owned(),
            seat_place: Some("l1".to_owned()),
            places: vec!["l1".to_owned()],
            population: Some(0.0),
            production_total: Some(0.0),
            ..ProvinceRecord::default()
        },
    );
    let p_tip = build_tooltip_detail("v1", &en, &db, Some(&gd));
    assert!(
        p_tip.body_markup.contains("holds 1 place in"),
        "expected singular place: {}",
        p_tip.body_markup
    );
    assert!(!p_tip.body_markup.contains("1 places"));
    assert!(p_tip.breakdown.is_none());

    let r_tip = build_tooltip_detail("r1", &en, &db, Some(&gd));
    assert!(
        r_tip.body_markup.contains("spans 1 province"),
        "expected singular province: {}",
        r_tip.body_markup
    );
    assert!(!r_tip.body_markup.contains("1 provinces"));
}

/// `W21-00-W01`: localized `stat_labels` with units and `"+N more"` overflow cue.
#[test]
fn w21_00_inventory_localized_stat_labels_and_overflow_cue() {
    let gd = shared_game_data();
    let mut db = WorldDb::default();
    let (p1_id, mut p1) = mk_person(1, "Bag Owner");
    p1.is_player = true;
    db.upsert_person(p1_id, p1);
    let iid = ItemId::from_u32(10).expect("i10");
    db.upsert_item(
        iid,
        ItemRecord {
            id: "i10".to_owned(),
            owner_id: Some("p1".to_owned()),
            name: Some("Nine-Seal Blade".to_owned()),
            kind: Some("artifact".to_owned()),
            affixes: Some(json!([
                { "stat": "attack_pct", "value": 12.0 },
                { "stat": "defense_pct", "value": 6.5 },
                { "stat": "khi_huyet_pct", "value": 15.0 },
                { "stat": "pierce_pct", "value": 8.0 },
                { "stat": "soul_res_pct", "value": 9.4 },
                { "stat": "lifespan_years", "value": 20.0 },
                { "stat": "crit_chance_pct", "value": 4.0 },
                { "stat": "dodge_pct", "value": 5.0 }
            ])),
            ..ItemRecord::default()
        },
    );
    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };

    let inv_en = crate::views::character::build_inventory_with_graphs_for_locale(
        crate::views::character::InventoryQuery {
            limit: 50,
            ..Default::default()
        },
        "en",
        &session,
        &db,
        Some(&gd),
        Default::default(),
    );
    let labels_en = &inv_en.items[0].stat_labels;
    assert_eq!(labels_en.len(), 7);
    assert_eq!(labels_en[0], "Attack: +12%");
    assert_eq!(labels_en[1], "Defense: +6.5%");
    assert_eq!(labels_en[5], "Lifespan: +20 yr");
    assert_eq!(labels_en[6], "+2 more");

    let inv_vi = crate::views::character::build_inventory_with_graphs_for_locale(
        crate::views::character::InventoryQuery {
            limit: 50,
            ..Default::default()
        },
        "vi",
        &session,
        &db,
        Some(&gd),
        Default::default(),
    );
    assert_eq!(inv_vi.items[0].stat_labels[0], "Công Kích: +12%");
    assert_eq!(inv_vi.items[0].stat_labels[6], "+2 dòng nữa");

    let inv_zh = crate::views::character::build_inventory_with_graphs_for_locale(
        crate::views::character::InventoryQuery {
            limit: 50,
            ..Default::default()
        },
        "zh_CN",
        &session,
        &db,
        Some(&gd),
        Default::default(),
    );
    assert_eq!(inv_zh.items[0].stat_labels[0], "攻击: +12%");
    assert_eq!(inv_zh.items[0].stat_labels[6], "+2 项更多");
}

/// `W21-00-W02` / `T-110`: Wiki has 11 ties and 22 guides (including `guide/getting_started`)
/// with `[[...]]` cross-references in all locales.
#[test]
fn w21_00_story_wiki_11_ties_and_22_guides_with_links() {
    let gd = shared_game_data();
    let counts = crate::views::story::wiki_category_counts(Some(&gd));
    assert_eq!(counts.get("tie").copied(), Some(11));
    assert_eq!(counts.get("guide").copied(), Some(22));

    for loc in ["en", "vi", "zh_CN"] {
        let ties = crate::views::story::build_wiki_index(None, Some("tie"), loc, Some(&gd));
        assert_eq!(ties.total, 11, "locale={loc}");
        assert!(
            ties.entries.iter().all(|e| e.body_markup.contains("[[")),
            "every tie entry should include [[...]] cross-links ({loc})"
        );
        let guides = crate::views::story::build_wiki_index(None, Some("guide"), loc, Some(&gd));
        assert_eq!(guides.total, 22, "locale={loc}");
        assert!(
            guides.entries.iter().all(|e| e.body_markup.contains("[[")),
            "every guide entry should include [[...]] cross-links ({loc})"
        );
    }
}

/// `W21-00-W03` + `W21-00-W05`: CharacterFinder fold-searches `sect_name` and visible
/// `place_name` (while respecting Mortal FoW), and `world_market` reads object-shaped `regions`
/// for showcase lots.
#[test]
fn w21_00_finder_sect_place_search_and_market_object_regions_showcase() {
    let gd = shared_game_data();
    let mut db = WorldDb::default();
    let (s1_id, s1) = mk_sect(1, "thien_xu", "Thiên Xu Tông");
    db.sects.insert(s1_id, s1);

    let (l1_id, l1) = mk_place(1, "Bạch Ngọc Thành", "r10", [10, 10]);
    let (l2_id, mut l2) = mk_place(2, "Ẩn Bí Động", "r10", [15, 15]);
    l2.hidden = Some(true);
    let (l3_id, l3) = mk_place(3, "Thanh Sơn Phường", "r13", [20, 20]);
    db.upsert_place(l1_id, l1);
    db.upsert_place(l2_id, l2);
    db.upsert_place(l3_id, l3);

    let (p1_id, mut p1) = mk_person(1, "Trần Thanh");
    p1.sect_id = Some("s1".to_owned());
    p1.location_id = Some("l1".to_owned());
    let (p2_id, mut p2) = mk_person(2, "Ẩn Sĩ");
    p2.location_id = Some("l2".to_owned());
    db.upsert_person(p1_id, p1);
    db.upsert_person(p2_id, p2);

    let by_sect = crate::views::observer_god::build_character_finder_for(
        &CharacterFinderQuery {
            query: "thien xu",
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 20,
            person_ids: None,
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
            ..CharacterFinderQuery::default()
        },
        &db,
        None,
        false,
        None,
    );
    assert_eq!(by_sect.total, 1);
    assert_eq!(by_sect.rows[0].person_id, "p1");

    let by_place = crate::views::observer_god::build_character_finder_for(
        &CharacterFinderQuery {
            query: "bach ngoc",
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 20,
            person_ids: None,
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
            ..CharacterFinderQuery::default()
        },
        &db,
        None,
        false,
        None,
    );
    assert_eq!(by_place.total, 1);
    assert_eq!(by_place.rows[0].person_id, "p1");

    // Hidden place must NOT match in Mortal mode (FoW intact).
    let by_hidden_place = crate::views::observer_god::build_character_finder_for(
        &CharacterFinderQuery {
            query: "an bi dong",
            realm_filter: None,
            sect_filter: None,
            alive_only: true,
            offset: 0,
            limit: 20,
            person_ids: None,
            location_filter: None,
            in_active_drama: None,
            trait_filter: None,
            ..CharacterFinderQuery::default()
        },
        &db,
        None,
        false,
        None,
    );
    assert_eq!(by_hidden_place.total, 0);

    // W21-00-W05: live object-shaped `regions` picks up showcase lots at non-hub regional towns.
    let mut mk = MarketRecord::default();
    mk.fields.insert("hub_place_id".to_owned(), json!("l1"));
    mk.fields.insert(
        "regions".to_owned(),
        json!({ "r10": { "d": 10.0 }, "r13": { "d": 20.0 } }),
    );
    db.markets.insert("mk:s1".to_owned(), mk);

    let sc_id = ItemId::from_u32(77).expect("i77");
    db.upsert_item(
        sc_id,
        ItemRecord {
            id: "i77".to_owned(),
            owner_id: Some("showcase:l3".to_owned()),
            kind: Some("artifact".to_owned()),
            named: gd.named_items.iter().next().map(|(_, k, _)| k.to_owned()),
            tier: Some(2),
            grade: Some(3),
            value: Some(320.0),
            ..ItemRecord::default()
        },
    );
    let session = SessionState::default();
    let mv = build_market_detail_for(Some("mk:s1"), &session, &db, Some(&gd));
    assert_eq!(mv.showcase_lots.len(), 1);
    assert_eq!(mv.showcase_lots[0].item_id, "i77");
    assert_eq!(mv.showcase_lots[0].place_id.as_deref(), Some("l3"));
    assert!(mv.showcase_lots[0].price_lt > 0.0);
    assert!(!mv.showcase_lots[0].name.is_empty());
}
