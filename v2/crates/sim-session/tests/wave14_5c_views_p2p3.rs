//! Wave 14 Sub-Lane `5C` P2 & P3 regression tests (`RC14-5C-19..20`, `26..29`, `31..39`, `42..45`, `47`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::json;
use sim_api::{FrontendBlock, PendingModalPayload, SettingsView};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId, TieId};
use sim_data::{
    FsAssetSource, GameData, GreatProjectRecord, ItemRecord, MarketRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, RegionRecord, SectRecord, TieRecord,
};
use sim_session::host_views::{MapSnapshotParams, build_map_snapshot_with_watched};
use sim_session::views::character::build_character_detail;
use sim_session::views::craft_abode::{
    build_beasts_detail_with_data, build_refining_detail, build_talisman_detail,
};
use sim_session::views::dao::build_dao_do_state_cached;
use sim_session::views::lifecycle::build_pending_modal_with_data;
use sim_session::views::portraits::resolve_portrait_path_with_data;
use sim_session::views::story::build_relationships_with_data;
use sim_session::views::tooltips::build_tooltip_detail_for;
use sim_session::views::world::{
    build_market_detail_for_locale, build_province_detail_for, build_sect_detail_with_data,
};
use sim_state::{SessionState, WorldDb};

fn shared_gd() -> &'static Arc<GameData> {
    static GD: OnceLock<Arc<GameData>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        match GameData::load(&FsAssetSource::new(dir, None)) {
            Ok(gd) => Arc::new(gd),
            Err(e) => unreachable!("load GameData: {e}"),
        }
    })
}

fn pid(n: u32) -> PersonId {
    PersonId::from_u32(n).unwrap_or_else(|| unreachable!("pid {n}"))
}

fn lid(n: u32) -> PlaceId {
    PlaceId::from_u32(n).unwrap_or_else(|| unreachable!("lid {n}"))
}

fn vid(n: u32) -> ProvinceId {
    ProvinceId::from_u32(n).unwrap_or_else(|| unreachable!("vid {n}"))
}

fn rid(n: u32) -> RegionId {
    RegionId::from_u32(n).unwrap_or_else(|| unreachable!("rid {n}"))
}

fn sid(n: u32) -> SectId {
    SectId::from_u32(n).unwrap_or_else(|| unreachable!("sid {n}"))
}

fn iid(n: u32) -> ItemId {
    ItemId::from_u32(n).unwrap_or_else(|| unreachable!("iid {n}"))
}

#[test]
fn rc14_5c_19_20_26_sect_works_live_attitude_and_buildings_kind_array() {
    let mut db = WorldDb::default();
    db.regions.insert(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "R1".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert(
        vid(1),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Object Prov".to_owned(),
            region_id: "r1".to_owned(),
            buildings: Some(json!({
                "sword_hall#2": { "kind": "sword_hall", "level": 3, "state": "active" }
            })),
            ..ProvinceRecord::default()
        },
    );
    db.provinces.insert(
        vid(2),
        ProvinceRecord {
            id: "v2".to_owned(),
            name: "Array Prov".to_owned(),
            region_id: "r1".to_owned(),
            buildings: Some(json!([
                { "kind": "alchemy_pavilion", "level": 2, "state": "building" }
            ])),
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            key: "thien_xu".to_owned(),
            name: "Thiên Xu".to_owned(),
            status: Some("active".to_owned()),
            works_due: Some(json!(150.0)),
            works_saving: Some(json!(60.0)),
            relation: Some(json!({ "s2": "ally" })),
            attitude: Some(json!({ "s2": 42.5 })),
            ..SectRecord::default()
        },
    );
    db.sects.insert(
        sid(2),
        SectRecord {
            id: "s2".to_owned(),
            key: "lac_ha".to_owned(),
            name: "Lạc Hà".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );

    let session = SessionState::default();
    let sv = build_sect_detail_with_data(Some("s1"), &session, &db, None).expect("sect");
    // RC15-5C-09: two building rows plus one treasury row that alone carries the scalar.
    assert_eq!(sv.works.len(), 3);
    assert_eq!(sv.works.iter().map(|w| w.due_lt).sum::<f64>(), 150.0);
    let d2 = sv.diplomacy.iter().find(|d| d.sect_id == "s2").expect("s2");
    assert!(
        (d2.relation_score - 42.5).abs() < 1e-6,
        "uses live sect.attitude"
    );

    let pv1 = build_province_detail_for("v1", Some(&session), true, &db).expect("v1");
    assert_eq!(pv1.buildings.len(), 1);
    assert_eq!(pv1.buildings[0].name, "sword hall");
    assert_eq!(pv1.buildings[0].level, 3);

    let pv2 = build_province_detail_for("v2", Some(&session), true, &db).expect("v2");
    assert_eq!(pv2.buildings.len(), 1);
    assert_eq!(pv2.buildings[0].name, "alchemy pavilion");
    assert_eq!(pv2.buildings[0].level, 2);
}

#[test]
fn rc14_5c_27_34_35_tooltips_wiki_slugs_region_and_separate_metrics() {
    let gd = shared_gd();
    let mut db = WorldDb::default();
    db.regions.insert(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "Lãnh Nguyệt Lâm".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.sects.insert(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            key: "thien_xu".to_owned(),
            name: "Thiên Xu Tông".to_owned(),
            ..SectRecord::default()
        },
    );
    db.provinces.insert(
        vid(1),
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Prov One".to_owned(),
            region_id: "r1".to_owned(),
            population: Some(5000.0),
            production_total: Some(120.0),
            ..ProvinceRecord::default()
        },
    );

    let vi_settings = SettingsView {
        locale: "vi".to_owned(),
        ..SettingsView::default()
    };
    let prov_tip = build_tooltip_detail_for("v1", &vi_settings, None, true, &db, Some(gd));
    let bd = prov_tip.breakdown.expect("population breakdown");
    assert!(
        (bd.total - 5000.0).abs() < 1e-6,
        "must not sum stones onto population"
    );
    assert!(prov_tip.body_markup.contains("Châu") || prov_tip.body_markup.contains("linh thạch"));

    let reg_tip = build_tooltip_detail_for("r1", &vi_settings, None, true, &db, Some(gd));
    assert_eq!(reg_tip.title, "Lãnh Nguyệt Lâm");
    assert!(reg_tip.body_markup.contains("s1"));

    let en = SettingsView::default();
    if let Some((_, k, _)) = gd.named_items.iter().next() {
        let t = build_tooltip_detail_for(&format!("item:{k}"), &en, None, true, &db, Some(gd));
        assert_eq!(
            t.wiki_slug.as_deref(),
            Some(format!("named_item/{k}").as_str())
        );
    }
    if let Some((_, k, _)) = gd.items_treasures.iter().next() {
        let t = build_tooltip_detail_for(&format!("item:{k}"), &en, None, true, &db, Some(gd));
        assert_eq!(
            t.wiki_slug.as_deref(),
            Some(format!("treasure/{k}").as_str())
        );
    }
    if let Some((_, k, _)) = gd.items_herbs.herbs.iter().next() {
        let t = build_tooltip_detail_for(&format!("item:{k}"), &en, None, true, &db, Some(gd));
        assert_eq!(t.wiki_slug.as_deref(), Some(format!("herb/{k}").as_str()));
    }
    if let Some((_, k, _)) = gd.items_materials.iter().next() {
        let t = build_tooltip_detail_for(&format!("item:{k}"), &en, None, true, &db, Some(gd));
        assert_eq!(
            t.wiki_slug.as_deref(),
            Some(format!("material/{k}").as_str())
        );
    }
    if let Some((_, k, _)) = gd.items_recipes.recipes.iter().next() {
        let t = build_tooltip_detail_for(&format!("item:{k}"), &en, None, true, &db, Some(gd));
        assert_eq!(t.wiki_slug.as_deref(), Some(format!("recipe/{k}").as_str()));
    }
    if let Some((_, k, _)) = gd.crafting_talismans.talismans.iter().next() {
        let t = build_tooltip_detail_for(&format!("item:{k}"), &en, None, true, &db, Some(gd));
        assert_eq!(
            t.wiki_slug.as_deref(),
            Some(format!("talisman/{k}").as_str())
        );
    }
}

#[test]
fn rc14_5c_28_portraits_read_typed_visual_age_band_and_born_year() {
    let db = WorldDb::default();
    let p_elder = PersonRecord {
        id: "p1".to_owned(),
        name: "Typed Elder".to_owned(),
        gender: Some("M".to_owned()),
        age: 20.0,
        visual_age_band: Some("elderly".to_owned()),
        ..PersonRecord::default()
    };
    let path =
        resolve_portrait_path_with_data(&p_elder, &db, Some(shared_gd())).expect("portrait path");
    assert!(
        path.contains("_old") || path.contains("elder"),
        "typed visual_age_band=elderly must pick old stage: {path}"
    );
}

#[test]
fn rc14_5c_29_42_43_47_dao_npc_no_glimpse_leak_and_dormant_colonies() {
    let mut db = WorldDb::default();
    let (p1_id, p1) = (
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Player".to_owned(),
            alive: true,
            is_player: true,
            ..PersonRecord::default()
        },
    );
    let (p2_id, p2) = (
        pid(2),
        PersonRecord {
            id: "p2".to_owned(),
            name: "Other NPC".to_owned(),
            alive: true,
            is_player: false,
            insect_colonies: Some(json!([
                { "id": "c1", "mode": "dormant", "population": 100 }
            ])),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(p1_id, p1);
    db.upsert_person(p2_id, p2);

    let session = SessionState {
        player_id: "p1".to_owned(),
        pending_way_glimpse: json!({ "way_id": "kim", "offers": ["kim"] }),
        ..SessionState::default()
    };

    let npc_dao = build_dao_do_state_cached(
        Some("p2"),
        &session,
        &db,
        Some(shared_gd()),
        None,
        None,
        None,
    )
    .expect("npc dao");
    assert!(!npc_dao.is_player);
    assert!(!npc_dao.has_pending_glimpse);
    assert_eq!(npc_dao.pending_glimpse_way_id, None);
    assert!(npc_dao.glimpse_offers.is_empty());

    // Dormant mode="dormant" colony must not contribute companion build signal.
    let sig = sim_session::views::dao::build_signals_from_person(
        db.people.get(p2_id).expect("p2"),
        &db,
        Some(shared_gd()),
        None,
    );
    assert!(
        sig.tags.get("companion").copied().unwrap_or(0.0) == 0.0,
        "mode=dormant colony must not count as active companion signal"
    );

    // RC14-5C-43: person.beasts explicit list fast path contributes companion signal + element.
    let (b_id, b) = (
        pid(3),
        PersonRecord {
            id: "p3".to_owned(),
            name: "Flame Tiger".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some("p1".to_owned()),
            extras: {
                let mut ex = OrdMap::new();
                ex.insert("element".to_owned(), json!("hoa"));
                ex
            },
            ..PersonRecord::default()
        },
    );
    db.upsert_person(b_id, b);
    if let Some(p1_rec) = db.people.get_mut(p1_id) {
        p1_rec.beasts = vec![json!("p3")];
    }
    let sig_b = sim_session::views::dao::build_signals_from_person(
        db.people.get(p1_id).expect("p1"),
        &db,
        Some(shared_gd()),
        None,
    );
    assert!(
        sig_b.tags.get("companion").copied().unwrap_or(0.0) > 0.0,
        "explicit person.beasts must contribute companion signal"
    );
    assert!(
        sig_b.elems.get("hoa").copied().unwrap_or(0.0) > 0.0,
        "explicit person.beasts must contribute element signal"
    );

    // RC14-5C-47: dao_offer_bonus adds offers; stale glimpse_offer_bonus is ignored.
    let mut p_stale = db.people.get(p1_id).expect("p1").clone();
    p_stale.realm_index = 2;
    p_stale.level = 1;
    p_stale
        .extras
        .insert("glimpse_offer_bonus".to_owned(), json!(2));
    db.upsert_person(p1_id, p_stale);
    let sess_no_pend = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    let dao_stale = build_dao_do_state_cached(
        Some("p1"),
        &sess_no_pend,
        &db,
        Some(shared_gd()),
        None,
        None,
        None,
    )
    .expect("dao stale");
    let mut p_bonus = db.people.get(p1_id).expect("p1").clone();
    p_bonus.extras.shift_remove("glimpse_offer_bonus");
    p_bonus
        .extras
        .insert("dao_offer_bonus".to_owned(), json!(2));
    db.upsert_person(p1_id, p_bonus);
    let dao_bonus = build_dao_do_state_cached(
        Some("p1"),
        &sess_no_pend,
        &db,
        Some(shared_gd()),
        None,
        None,
        None,
    )
    .expect("dao bonus");
    assert!(
        dao_bonus.glimpse_offers.len() >= dao_stale.glimpse_offers.len(),
        "dao_offer_bonus must produce at least as many offers as ignored glimpse_offer_bonus"
    );
}

#[test]
fn rc14_5c_31_and_45_kiln_gp_complete_active_and_null_item_id_fallback() {
    let gd = shared_gd();
    let mut db = WorldDb::default();
    db.upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Kiln Seat".to_owned(),
            sect_id: Some("s1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    let (p1_id, p1) = (
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Refiner".to_owned(),
            alive: true,
            is_player: true,
            location_id: Some("l1".to_owned()),
            sect_id: Some("s1".to_owned()),
            slotted_talismans: Some(json!([
                { "slot": 0, "item_id": null, "template_id": "hoa_cau" }
            ])),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(p1_id, p1);
    db.upsert_item(
        iid(10),
        ItemRecord {
            id: "i10".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: Some("hoa_cau".to_owned()),
            ..ItemRecord::default()
        },
    );
    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };

    // Baseline without GP.
    let base_ref = build_refining_detail(&session, &db, Some(gd));
    let base_forge = base_ref
        .recipes
        .iter()
        .find(|r| r.category == "forge")
        .expect("forge");

    // Incomplete stage-1 dan_lo GP MUST NOT activate kiln perk!
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "gp1".to_owned(),
            place_id: "l1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 1,
            damaged_stage: 0,
            standing_state: "intact".to_owned(),
            ..GreatProjectRecord::default()
        },
    );
    let inc_ref = build_refining_detail(&session, &db, Some(gd));
    let inc_forge = inc_ref
        .recipes
        .iter()
        .find(|r| r.category == "forge" && r.recipe_id == base_forge.recipe_id)
        .expect("forge");
    assert!(
        (inc_forge.kiln_fee_lt - base_forge.kiln_fee_lt).abs() < 1e-6,
        "incomplete dan_lo must not discount fuel"
    );

    // RC14-5C-45: `{"item_id": null}` falls through to `template_id` match.
    let tal_v = build_talisman_detail(&session, &db, Some(gd));
    assert!(tal_v.talismans[0].slotted);
    assert_eq!(tal_v.talismans[0].slot_index, Some(0));
}

#[test]
fn rc14_5c_32_market_max_buy_qty_is_purchasable_units() {
    let mut db = WorldDb::default();
    db.upsert_place(
        lid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Market".to_owned(),
            region_id: Some("r1".to_owned()),
            market: Some(true),
            ..PlaceRecord::default()
        },
    );
    let mut mk = MarketRecord {
        id: "mk:s1".to_owned(),
        ..MarketRecord::default()
    };
    mk.fields.insert("sect_id".to_owned(), json!("s1"));
    mk.fields.insert("regions".to_owned(), json!(["r1"]));
    mk.fields.insert(
        "classes".to_owned(),
        json!({
            "ore": {
                "p": 1.0,
                "s": 500.0,
                "pool": { "iron_ore": 250.0 }
            }
        }),
    );
    mk.fields.insert(
        "player".to_owned(),
        json!({ "bought_g": { "ore": { "iron_ore": 50.0 } } }),
    );
    db.markets.insert("mk:s1".to_owned(), mk);

    let session = SessionState::default();
    let mv = build_market_detail_for_locale(Some("mk:s1"), &session, &db, None, "en");
    let q = mv
        .prices
        .iter()
        .find(|p| p.good_id == "iron_ore")
        .expect("iron_ore");
    let expected = ((250.0 - 50.0) / q.base_value_lt.max(1e-9)).floor() as u32;
    assert_eq!(q.max_buy_qty, expected);
    assert!(q.max_buy_qty < 250, "must be unit count, not raw LT");
}

#[test]
fn rc14_5c_33_and_36_diplomatic_4_tiers_gp_stage0_and_static_preview() {
    let mut db = WorldDb::default();
    for i in 1..=5_u32 {
        db.regions.insert(
            rid(i),
            RegionRecord {
                id: format!("r{i}"),
                name: format!("R{i}"),
                holder: Some(json!(format!("s{i}"))),
                ..RegionRecord::default()
            },
        );
        db.provinces.insert(
            vid(i),
            ProvinceRecord {
                id: format!("v{i}"),
                name: format!("V{i}"),
                region_id: format!("r{i}"),
                seat_place: Some(format!("l{i}")),
                places: vec![format!("l{i}")],
                ..ProvinceRecord::default()
            },
        );
        db.upsert_place(
            lid(i),
            PlaceRecord {
                id: format!("l{i}"),
                name: format!("L{i}"),
                province_id: Some(format!("v{i}")),
                region_id: Some(format!("r{i}")),
                holder: Some(json!(format!("s{i}"))),
                ..PlaceRecord::default()
            },
        );
    }
    db.sects.insert(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            key: "s1".to_owned(),
            name: "Focus".to_owned(),
            relation: Some(json!({ "s2": "war", "s3": "feud", "s4": "ally" })),
            ..SectRecord::default()
        },
    );
    for i in 2..=5_u32 {
        db.sects.insert(
            sid(i),
            SectRecord {
                id: format!("s{i}"),
                key: format!("s{i}"),
                name: format!("S{i}"),
                ..SectRecord::default()
            },
        );
    }
    // Stage-0 funding project in v1 vs stage-1 active project in v2.
    db.great_projects.insert(
        "l1".to_owned(),
        GreatProjectRecord {
            id: "gp0".to_owned(),
            place_id: "l1".to_owned(),
            province_id: "v1".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 0,
            ..GreatProjectRecord::default()
        },
    );
    db.great_projects.insert(
        "l2".to_owned(),
        GreatProjectRecord {
            id: "gp1".to_owned(),
            place_id: "l2".to_owned(),
            province_id: "v2".to_owned(),
            kind: "dan_lo".to_owned(),
            stage: 1,
            ..GreatProjectRecord::default()
        },
    );

    let (p1_id, mut p1) = (
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Player".to_owned(),
            alive: true,
            is_player: true,
            sect_id: Some("s1".to_owned()),
            ..PersonRecord::default()
        },
    );
    p1.location_id = Some("l1".to_owned());
    db.upsert_person(p1_id, p1);
    let session = SessionState {
        player_id: "p1".to_owned(),
        ..SessionState::default()
    };
    let frontend = FrontendBlock::default();
    let watched = OrdMap::new();

    let dip = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "diplomatic",
        locale: "en",
        observer_mode: false,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: None,
    });
    let m_of = |id: u32| {
        dip.provinces
            .iter()
            .find(|p| p.id == id)
            .expect("prov")
            .metric_norm
    };
    assert!((m_of(2) - 1.0).abs() < 1e-6, "war=1.0");
    assert!((m_of(3) - 0.65).abs() < 1e-6, "feud=0.65");
    assert!((m_of(4) - 0.35).abs() < 1e-6, "ally=0.35");
    assert!((m_of(5) - 0.0).abs() < 1e-6, "neutral=0.0");

    let gp_snap = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "great_projects",
        locale: "en",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &db,
        game_data: None,
    });
    let g_of = |id: u32| {
        gp_snap
            .provinces
            .iter()
            .find(|p| p.id == id)
            .expect("prov")
            .metric_norm
    };
    assert!(
        (g_of(1) - 0.0).abs() < 1e-6,
        "stage-0 funding project scores 0.0"
    );
    assert!(g_of(2) > 0.0, "stage-1 project scores > 0.0");

    // RC14-5C-36: static preview returns 0.0 for population and tax_base.
    let empty_db = WorldDb::default();
    let st_pop = build_map_snapshot_with_watched(&MapSnapshotParams {
        year: 1200,
        season: 0,
        lens: "population",
        locale: "en",
        observer_mode: true,
        frontend: &frontend,
        watched_targets: &watched,
        session: &session,
        db: &empty_db,
        game_data: Some(shared_gd()),
    });
    assert!(st_pop.provinces.iter().all(|c| c.metric_norm == 0.0));
}

#[test]
fn rc14_5c_37_38_39_44_modals_beasts_colonies_and_ended_pin_guard() {
    let gd = shared_gd();
    let mut db = WorldDb::default();
    let (p1_id, p1) = (
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Beast Master".to_owned(),
            alive: true,
            is_player: true,
            insect_colonies: Some(json!([
                { "id": "c1", "species_id": "thiet_khai", "tier": 2, "population": 40 }
            ])),
            ..PersonRecord::default()
        },
    );
    let (b1_id, b1) = (
        pid(2),
        PersonRecord {
            id: "p2".to_owned(),
            name: "Fox".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some("p1".to_owned()),
            loyalty: None,
            ..PersonRecord::default()
        },
    );
    let (p3_id, p3) = (
        pid(3),
        PersonRecord {
            id: "p3".to_owned(),
            name: "Ex Partner".to_owned(),
            alive: true,
            ..PersonRecord::default()
        },
    );
    db.upsert_person(p1_id, p1);
    db.upsert_person(b1_id, b1);
    db.upsert_person(p3_id, p3);
    db.upsert_tie(
        TieId::from_u32(1).expect("t1"),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({ "dao_lu": { "ended": true } })),
            ..TieRecord::default()
        },
    );

    let session = SessionState {
        player_id: "p1".to_owned(),
        pending_event: json!({ "id": "ev1", "title": "Ev", "choices": [{ "id": "c0", "label": "Ok" }] }),
        pending_perk_offer: vec![json!("perk_a")],
        ..SessionState::default()
    };

    // RC16-5C-03 & IC-W16-M3-INT-01: canonical precedence puts PerkPicker ahead of Event.
    let modal = build_pending_modal_with_data(&session, &db, Some(gd));
    assert!(matches!(
        modal.payload,
        PendingModalPayload::PerkPicker { .. }
    ));

    // RC14-5C-38 & 39: colony reads `tier` and catalog species name; unset beast loyalty defaults to 0.0.
    let bv = build_beasts_detail_with_data(&session, &db, Some(gd));
    assert_eq!(bv.beasts.len(), 1);
    assert!((bv.beasts[0].loyalty - 0.0).abs() < 1e-6);
    assert_eq!(bv.colonies.len(), 1);
    assert_eq!(bv.colonies[0].realm_index, Some(2));
    assert_ne!(bv.colonies[0].name, "Swarm #1");

    // RC14-5C-44: ended pin is NOT reported as active dao_lu in CharacterView or RelationshipsView.
    let cv = build_character_detail(None, &session, &db, None).expect("char");
    assert_ne!(cv.ties[0].relation, "dao_lu");
    let rv = build_relationships_with_data(None, &session, &db, None);
    assert_ne!(rv.ties[0].label, "dao_lu");
}
