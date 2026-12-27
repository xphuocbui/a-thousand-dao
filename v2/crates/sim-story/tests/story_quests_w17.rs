//! Wave 17 Sub-Lane `4B-story-quests` regression tests (`RC17-4B-01..04`).
//!
//! Covers:
//! - `RC17-4B-01` (`P0`, `IC-W17-M2-01`): defensive `resolve_hydrated_templates` fallback in
//!   `quests::board` when passed an unhydrated template slice (empty `offer_kinds`).
//! - `RC17-4B-02` (`P1`, `IC-W17-M2-03`): `localize_quest_offer` & `localize_quest_json`
//!   applying Tier-2 `l10n/{en,zh_CN}/quest_templates.json` overlays.
//! - `RC17-4B-03` (`P1`, `IC-W17-M2-06`): `on_formation_crafted` & talisman `on_item_crafted`
//!   `"craft"` stage advancement and overdue/class guards.
//! - `RC17-4B-04` (`P2`): honoring `params.cash_share`, `params.mission_seasons`
//!   (`use_mission_param`), and authored `slots` (`anchor_cast`, `calling`, `archetype`,
//!   `same_region_wild`, `max_travel`) in `quests::generator`.

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    FsAssetSource, GameData, ItemRecord, NpcTraitsRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::quests::stages::{on_formation_crafted, on_item_crafted};
use sim_story::quests::{
    QuestOfferParams, QuestTemplate, accept_quest, generate_offer, list_rumor_leads,
    localize_quest_json, localize_quest_offer, refresh_place_board, templates_from_game_data,
};

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn gd() -> &'static GameData {
    static GD: OnceLock<GameData> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let loaded = GameData::load(&FsAssetSource::new(dir, None)).unwrap_or_default();
        let _ = TemplateLibrary::from_game_data(&loaded);
        loaded
    })
}

fn pid(n: u32) -> PersonId {
    PersonId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn plid(n: u32) -> PlaceId {
    PlaceId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn sid(n: u32) -> SectId {
    SectId::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
}

fn base_world() -> Res<WorldDb> {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        RegionId::from_u32(1).ok_or("r1")?,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Ngư Ca Xuyên".to_owned(),
            holder: Some(Value::String("s1".to_owned())),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        ProvinceId::from_u32(1).ok_or("v1")?,
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Hạc Đinh Phủ".to_owned(),
            region_id: "r1".to_owned(),
            places: vec![
                "l1".to_owned(),
                "l2".to_owned(),
                "l3".to_owned(),
                "l4".to_owned(),
            ],
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert_with_id(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            name: "Thanh Vân Tông".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            region_id: Some("r1".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert_with_id(
        sid(2),
        SectRecord {
            id: "s2".to_owned(),
            name: "Huyết Sát Điện".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            region_id: Some("r1".to_owned()),
            hq_place_id: Some("l2".to_owned()),
            ..SectRecord::default()
        },
    );

    // l1 (town, origin) <-> l2 (market, 1s), l3 (peak/wild, 2s), l4 (ruin/wild, 5s)
    db.upsert_place(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Hạc Đinh Thị".to_owned(),
            kind: Some("town".to_owned()),
            place_type: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(Value::String("s1".to_owned())),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![
                PlaceLinkEntry {
                    to: "l2".to_owned(),
                    seasons: 1.0,
                    kind: "road".to_owned(),
                    km: 40.0,
                },
                PlaceLinkEntry {
                    to: "l3".to_owned(),
                    seasons: 2.0,
                    kind: "track".to_owned(),
                    km: 80.0,
                },
                PlaceLinkEntry {
                    to: "l4".to_owned(),
                    seasons: 5.0,
                    kind: "track".to_owned(),
                    km: 200.0,
                },
            ],
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Bạch Hạc Phường".to_owned(),
            kind: Some("market".to_owned()),
            place_type: Some("market".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(Value::String("s1".to_owned())),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![PlaceLinkEntry {
                to: "l1".to_owned(),
                seasons: 1.0,
                kind: "road".to_owned(),
                km: 40.0,
            }],
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(3),
        PlaceRecord {
            id: "l3".to_owned(),
            name: "Thanh Phong Đỉnh".to_owned(),
            kind: Some("peak".to_owned()),
            place_type: Some("peak".to_owned()),
            region_id: Some("r1".to_owned()),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![PlaceLinkEntry {
                to: "l1".to_owned(),
                seasons: 2.0,
                kind: "track".to_owned(),
                km: 80.0,
            }],
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(4),
        PlaceRecord {
            id: "l4".to_owned(),
            name: "Hàn Trì Cổ Phế".to_owned(),
            kind: Some("ruin".to_owned()),
            place_type: Some("ruin".to_owned()),
            region_id: Some("r1".to_owned()),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![PlaceLinkEntry {
                to: "l1".to_owned(),
                seasons: 5.0,
                kind: "track".to_owned(),
                km: 200.0,
            }],
            ..PlaceRecord::default()
        },
    );

    db.markets.insert(
        "mk:s1".to_owned(),
        serde_json::from_str(r#"{"id":"mk:s1"}"#)?,
    );

    let people = [
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lâm Phàm".to_owned(),
            alive: true,
            is_player: true,
            age: 26.0,
            realm_index: 2,
            stage: 1,
            level: 21,
            vitality: 1.0,
            sect_id: Some("s1".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(0)),
            ..PersonRecord::default()
        },
        PersonRecord {
            id: "p2".to_owned(),
            name: "Tô Vãn Chiếu".to_owned(),
            alive: true,
            age: 42.0,
            realm_index: 2,
            stage: 2,
            level: 22,
            vitality: 1.0,
            sect_id: Some("s1".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(20)),
            archetype: Some("dan_su".to_owned()),
            npc_traits: Some(NpcTraitsRecord {
                calling: Some("steward".to_owned()),
                ..NpcTraitsRecord::default()
            }),
            ..PersonRecord::default()
        },
        PersonRecord {
            id: "p3".to_owned(),
            name: "Lý Đấu Sĩ".to_owned(),
            alive: true,
            age: 34.0,
            realm_index: 2,
            stage: 1,
            level: 20,
            vitality: 1.0,
            sect_id: Some("s2".to_owned()),
            location_id: Some("l2".to_owned()),
            attitude: Some(json!(5)),
            archetype: Some("kiem_tu".to_owned()),
            npc_traits: Some(NpcTraitsRecord {
                calling: Some("duelist".to_owned()),
                ..NpcTraitsRecord::default()
            }),
            ..PersonRecord::default()
        },
        PersonRecord {
            id: "p4".to_owned(),
            name: "Tống Tán Tu".to_owned(),
            alive: true,
            age: 31.0,
            realm_index: 2,
            stage: 0,
            level: 19,
            vitality: 1.0,
            sect_id: None,
            location_id: Some("l2".to_owned()),
            attitude: Some(json!(10)),
            archetype: Some("tan_tu".to_owned()),
            npc_traits: Some(NpcTraitsRecord {
                calling: Some("herbalist".to_owned()),
                ..NpcTraitsRecord::default()
            }),
            ..PersonRecord::default()
        },
        PersonRecord {
            id: "p5".to_owned(),
            name: "Sở Ngọc Hồ".to_owned(),
            alive: true,
            age: 180.0,
            realm_index: 4,
            stage: 2,
            level: 42,
            vitality: 1.0,
            cast_key: Some("so_ngoc_ho".to_owned()),
            sect_id: Some("s1".to_owned()),
            location_id: Some("l4".to_owned()),
            attitude: Some(json!(15)),
            archetype: Some("phap_tu".to_owned()),
            npc_traits: Some(NpcTraitsRecord {
                calling: Some("duelist".to_owned()),
                ..NpcTraitsRecord::default()
            }),
            ..PersonRecord::default()
        },
    ];
    let pids = [pid(1), pid(2), pid(3), pid(4), pid(5)];
    for (id, rec) in pids.iter().zip(people) {
        db.upsert_person(*id, rec);
    }

    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 5_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 80_000.0);
    for id in [pid(2), pid(3), pid(4), pid(5)] {
        db.ledger.seed_balance(&Holder::Npc(id), 2_000.0);
    }
    db.ledger.seed_balance(&Holder::Sect(sid(1)), 50_000.0);
    db.ledger.seed_balance(&Holder::Sect(sid(2)), 50_000.0);
    db.ledger.begin_season(&pids, &[sid(1), sid(2)]);
    db.world.w_clock = Some(serde_json::from_str(
        r#"{"year":1200,"season_i":0,"season":4800}"#,
    )?);
    Ok(db)
}

#[test]
fn rc17_4b_01_board_refresh_populates_offers_and_major_rumor_leads_even_with_unhydrated_slice()
-> Res {
    let game_data = gd();
    let hydrated = templates_from_game_data(game_data);
    assert!(
        hydrated.len() >= 200,
        "live quest_templates.json must hydrate all 225 templates"
    );

    // 1. Hydrated slice populates 3 errand/ordinary board offers + >= 1 major rumor lead.
    let mut db_hydrated = base_world()?;
    let offers_h = refresh_place_board(&mut db_hydrated, "l1", &hydrated, 1, 777, 4800, 3);
    assert_eq!(offers_h.len(), 3, "hydrated board must populate 3 offers");
    for offer in &offers_h {
        assert!(
            matches!(offer.kind.as_str(), "errand" | "ordinary"),
            "board offer must be errand/ordinary, got {}",
            offer.kind
        );
    }
    let leads_h = list_rumor_leads(&db_hydrated, "l1");
    assert!(
        !leads_h.is_empty(),
        "hydrated board must populate >= 1 major rumor lead"
    );
    assert!(
        leads_h.iter().all(|l| {
            l.get("tier").and_then(Value::as_str) == Some("major")
                && !l
                    .get("template_id")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .is_empty()
                && !l
                    .get("template_name")
                    .and_then(Value::as_str)
                    .unwrap_or("")
                    .is_empty()
        }),
        "major rumor leads must bind non-empty template_id and template_name"
    );

    // 2. Unhydrated/gutted slice (reproducing the `gd_bridge.rs` empty `offer_kinds` bug)
    //    MUST defensively fall back to `cached.quest_templates` and populate identically!
    let gutted: Vec<QuestTemplate> = game_data
        .quest_templates
        .iter()
        .map(|(_, _, t)| QuestTemplate {
            id: t.id.clone(),
            kind: t
                .stages
                .first()
                .map_or_else(|| "visit".to_owned(), |s| s.kind.clone()),
            title: t.name.clone(),
            realm_min: i64::from(t.realm_min),
            realm_max: i64::from(t.realm_max),
            offer_kinds: Vec::new(),
            ..QuestTemplate::default()
        })
        .collect();
    assert!(
        gutted.iter().all(|t| t.offer_kinds.is_empty()),
        "test fixture must mirror unhydrated empty offer_kinds"
    );

    let mut db_gutted = base_world()?;
    let offers_g = refresh_place_board(&mut db_gutted, "l1", &gutted, 1, 777, 4800, 3);
    assert_eq!(
        offers_g.len(),
        3,
        "defensive fallback must still populate 3 board offers on unhydrated slice"
    );
    assert_eq!(
        offers_g
            .iter()
            .map(|o| o.template_id.as_str())
            .collect::<Vec<_>>(),
        offers_h
            .iter()
            .map(|o| o.template_id.as_str())
            .collect::<Vec<_>>(),
        "defensive fallback must match hydrated board output deterministically"
    );
    let leads_g = list_rumor_leads(&db_gutted, "l1");
    assert!(
        !leads_g.is_empty(),
        "defensive fallback must still populate major rumor leads on unhydrated slice"
    );
    assert!(
        leads_g.iter().all(|l| {
            !l.get("template_id")
                .and_then(Value::as_str)
                .unwrap_or("")
                .is_empty()
        }),
        "fallback rumor leads must carry a valid major template_id"
    );
    Ok(())
}

#[test]
fn rc17_4b_02_quest_tier2_l10n_overlay_translates_offers_and_y200_board_json() -> Res {
    let game_data = gd();
    let db = base_world()?;
    let templates = templates_from_game_data(game_data);
    let herb_tpl = templates
        .iter()
        .find(|t| t.id == "qt_errand_herb_delivery")
        .ok_or("qt_errand_herb_delivery missing")?;

    let mut offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(herb_tpl),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 42,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("offer must generate")?;
    let vi_title = offer.title.clone();
    assert!(
        vi_title.contains("Chuyển giao linh thảo"),
        "base offer starts in Vietnamese: {vi_title}"
    );

    // Vietnamese locale is a strict no-op.
    localize_quest_offer(&mut offer, &db, game_data, "vi");
    assert_eq!(
        offer.title, vi_title,
        "vi locale must leave base text intact"
    );

    // English locale translates title, objective, and stages with resolved entity names.
    localize_quest_offer(&mut offer, &db, game_data, "en");
    assert_eq!(
        offer.title, "Deliver Spirit Herbs for Tô Vãn Chiếu",
        "EN title must substitute {{offerer}}"
    );
    assert!(
        offer
            .objective
            .contains("urgently needs fresh spirit herbs")
            && offer.objective.contains("Hạc Đinh Thị"),
        "EN objective must translate stake_text and substitute {{place}}: {}",
        offer.objective
    );
    assert_eq!(offer.stages.len(), 2);
    assert!(
        offer.stages[0]
            .title
            .starts_with("Reach the rendezvous at "),
        "stage 0 title must be English: {}",
        offer.stages[0].title
    );
    assert!(
        !offer.stages[0].title.contains('{') && !offer.stages[1].title.contains('{'),
        "localized stages must not retain raw placeholders"
    );
    assert!(
        offer.stages[1].title.starts_with("Deliver the herbs to "),
        "stage 1 title must be English: {}",
        offer.stages[1].title
    );

    // Pre-baked Y200 Vietnamese board slot JSON (`name`, `stake_text`, `offer_text`, `plan.stages`).
    let y200_val = json!({
        "id": "q_qt_ordinary_talisman_ward_4806_7",
        "template_id": "qt_ordinary_talisman_ward",
        "name": "Bố trí phù trận bảo vệ Hạc Đinh Thị",
        "tier": "ordinary",
        "offer_kind": "board",
        "offerer_id": "s1",
        "offerer_root_id": "p2",
        "offerer_sect_id": "s1",
        "place_id": "l1",
        "stake_text": "Tô Vãn Chiếu muốn gia cố phòng ngự tại Hạc Đinh Thị bằng bộ phù lục mới.",
        "offer_text": "Tô Vãn Chiếu cần ngươi họa một bộ phù phòng hộ rồi trực tiếp bố trí quanh Hạc Đinh Thị.",
        "slots": { "offerer": "p2", "offer_place": "l1", "offerer_sect": "s1" },
        "plan": {
            "name": "Bố trí phù trận bảo vệ Hạc Đinh Thị",
            "stages": [
                { "kind": "craft", "title": "Vẽ bộ phù phòng hộ", "text": ["Vẽ đủ số phù."], "text_rendered": "Vẽ đủ số phù.", "place_id": "l1" },
                { "kind": "mission", "title": "Bố trí trận nhãn", "text": ["Gắn phù quanh {place}."], "text_rendered": "Gắn phù quanh Hạc Đinh Thị.", "place_id": "l1" },
                { "kind": "event", "title": "Kích hoạt kiểm tra", "text": ["Thử nghiệm."], "text_rendered": "Thử nghiệm.", "place_id": "l1" }
            ]
        },
        "state": "offered"
    });
    let mut y200_vi = y200_val.as_object().ok_or("obj")?.clone();
    localize_quest_json(&mut y200_vi, &db, game_data, "vi");
    assert_eq!(
        y200_vi.get("name").and_then(Value::as_str),
        Some("Bố trí phù trận bảo vệ Hạc Đinh Thị"),
        "vi locale must keep Y200 JSON untouched"
    );

    let mut y200_en = y200_val.as_object().ok_or("obj")?.clone();
    localize_quest_json(&mut y200_en, &db, game_data, "en");
    let en_title = y200_en.get("title").and_then(Value::as_str).unwrap_or("");
    let en_name = y200_en.get("name").and_then(Value::as_str).unwrap_or("");
    assert!(!en_title.is_empty() && en_title == en_name);
    assert!(
        !en_title.contains("Bố trí") && en_title.contains("Hạc Đinh Thị"),
        "Y200 board slot must translate name/title to English: {en_title}"
    );
    assert!(
        !en_title.contains('{'),
        "translated Y200 title must resolve placeholders: {en_title}"
    );
    let en_obj = y200_en
        .get("objective")
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        !en_obj.is_empty() && !en_obj.contains("muốn gia cố") && !en_obj.contains('{'),
        "Y200 board objective must be English: {en_obj}"
    );
    let plan_st0 = y200_en
        .get("plan")
        .and_then(|p| p.get("stages"))
        .and_then(Value::as_array)
        .and_then(|a| a.first())
        .and_then(|s| s.get("title"))
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        !plan_st0.is_empty() && !plan_st0.contains("Vẽ bộ phù"),
        "nested plan.stages must also be translated: {plan_st0}"
    );

    // Also verify a v2 `QuestRecord` JSON for `qt_a3_07_market_stabilization_caravan`.
    let mut caravan_map = json!({
        "id": "q_caravan_1",
        "template_id": "qt_a3_07_market_stabilization_caravan",
        "title": "Hộ tống thương đội ổn định thị trường",
        "objective": "Tiếp nhận thương đội",
        "place_id": "l1",
        "issuer_id": "p2",
        "sect_id": "s1",
        "status": "active",
        "stage": 0,
        "stages": [
            { "kind": "visit", "place_slot": "target_place", "place_id": "l2", "title": "Tới điểm tập kết" }
        ]
    })
    .as_object()
    .ok_or("caravan")?
    .clone();
    localize_quest_json(&mut caravan_map, &db, game_data, "en");
    let c_title = caravan_map
        .get("title")
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        !c_title.is_empty() && !c_title.contains("Hộ tống") && !c_title.contains('{'),
        "caravan quest title must translate to English: {c_title}"
    );
    Ok(())
}

#[test]
fn rc17_4b_03_talisman_and_formation_craft_quest_stages_complete() -> Res {
    let game_data = gd();
    let mut db = base_world()?;
    let templates = templates_from_game_data(game_data);

    let talisman_tpl = templates
        .iter()
        .find(|t| t.id == "qt_errand_talisman_stock")
        .ok_or("qt_errand_talisman_stock missing")?;
    let formation_tpl = templates
        .iter()
        .find(|t| t.id == "qt_a3_06_prodigy_breakthrough_ward")
        .ok_or("qt_a3_06_prodigy_breakthrough_ward missing")?;

    let tal_offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(talisman_tpl),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 101,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("talisman offer")?;
    let form_offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(formation_tpl),
            source: "sect",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 102,
            abs_season: 4800,
            offer_idx: 1,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("formation offer")?;

    assert!(accept_quest(&mut db, pid(1), &tal_offer, 4800).ok);
    assert!(accept_quest(&mut db, pid(1), &form_offer, 4800).ok);

    // 1. Pre-acceptance talisman (`crafted_season < accepted_season`) must NOT advance talisman stage.
    let pre_tal_id = ItemId::from_u32(9001).ok_or("iid")?;
    db.upsert_item(
        pre_tal_id,
        ItemRecord {
            id: pre_tal_id.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: Some("tal_shield".to_owned()),
            name: Some("Hộ Thân Phù".to_owned()),
            quality: Some(json!(2)),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let pre_adv = on_item_crafted(&mut db, pid(1), pre_tal_id, 4799);
    assert!(
        !pre_adv.contains(&tal_offer.id),
        "pre-acceptance talisman must not advance craft stage"
    );

    // 2. Post-acceptance crafted talisman advances talisman craft stage ONLY (not formation quest).
    let fresh_tal_id = ItemId::from_u32(9002).ok_or("iid")?;
    db.upsert_item(
        fresh_tal_id,
        ItemRecord {
            id: fresh_tal_id.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: Some("tal_shield".to_owned()),
            name: Some("Hộ Thân Phù".to_owned()),
            quality: Some(json!(2)),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let tal_adv = on_item_crafted(&mut db, pid(1), fresh_tal_id, 4800);
    assert_eq!(
        tal_adv,
        vec![tal_offer.id.clone()],
        "post-acceptance talisman must advance talisman craft quest only"
    );
    assert_eq!(
        db.quests
            .get(&tal_offer.id)
            .and_then(|q| q.fields.get("stage"))
            .and_then(Value::as_u64),
        Some(1)
    );
    assert_eq!(
        db.quests
            .get(&form_offer.id)
            .and_then(|q| q.fields.get("stage"))
            .and_then(Value::as_u64),
        Some(0),
        "talisman craft must not advance formation craft quest"
    );

    // 3. `on_formation_crafted` at an overdue season does NOT advance the formation quest.
    let overdue_s = form_offer.deadline_season + 1;
    let overdue_adv = on_formation_crafted(&mut db, pid(1), overdue_s);
    assert!(
        overdue_adv.is_empty(),
        "overdue formation craft must not advance quest"
    );

    // 4. Non-overdue `on_formation_crafted` advances the formation craft quest (`stage 0 -> 1`)
    //    without touching unrelated quests.
    let form_adv = on_formation_crafted(&mut db, pid(1), 4800);
    assert_eq!(
        form_adv,
        vec![form_offer.id.clone()],
        "on_formation_crafted must advance active formation craft stage"
    );
    assert_eq!(
        db.quests
            .get(&form_offer.id)
            .and_then(|q| q.fields.get("stage"))
            .and_then(Value::as_u64),
        Some(1)
    );
    Ok(())
}

#[test]
fn rc17_4b_04_quest_generator_honors_cash_share_mission_seasons_and_slots() -> Res {
    let game_data = gd();
    let db = base_world()?;
    let templates = templates_from_game_data(game_data);

    // 1. `params.cash_share` + `params.mission_seasons` (`use_mission_param`) + `same_region_wild` + `max_travel`:
    //    `qt_errand_patrol_duty` has cash_share [0.1, 0.2], mission_seasons [1, 2], target_place: same_region_wild max_travel 3.
    let patrol_tpl = templates
        .iter()
        .find(|t| t.id == "qt_errand_patrol_duty")
        .ok_or("qt_errand_patrol_duty missing")?;
    assert_eq!(patrol_tpl.cash_share_range, Some((0.1, 0.2)));
    assert_eq!(patrol_tpl.mission_seasons_range, Some((1, 2)));
    assert!(patrol_tpl.stages[1].use_mission_param);

    let mut seen_ms_1 = false;
    let mut seen_ms_2 = false;
    for seed in 1_u64..40 {
        let offer = generate_offer(
            &db,
            &QuestOfferParams {
                templates: std::slice::from_ref(patrol_tpl),
                source: "board",
                place_id: "l1",
                issuer_id: "",
                sect_id: "s1",
                applicant_realm: 1,
                seed,
                abs_season: 4800,
                offer_idx: seed as i64,
                exclude_template_ids: &[],
                spent_pairs: &[],
            },
        )
        .ok_or("patrol offer")?;
        // `same_region_wild` with `max_travel: 3` must pick `l3` (peak, 2s), never settled `l2` or far wild `l4` (5s).
        assert_eq!(
            offer.slots.get("target_place").map(String::as_str),
            Some("l3"),
            "same_region_wild max_travel=3 must pick near wild l3, not settled l2 or far wild l4"
        );
        assert_eq!(offer.stages[0].place_id, "l3");
        // Sampled `cash_share` must stay inside authored `[0.1, 0.2]` and drive `reward_stones`.
        let cs = offer.cash_share.ok_or("cash_share sampled")?;
        assert!(
            (0.1 - 1e-9..=0.2 + 1e-9).contains(&cs),
            "sampled cash_share {cs} out of [0.1, 0.2]"
        );
        let expected_cash = (cs * offer.budget_b + 1e-6).floor();
        assert!(
            (offer.reward_stones - expected_cash).abs() <= 1e-6,
            "reward_stones {} must match floor(cash_share * budget_b) {}",
            offer.reward_stones,
            expected_cash
        );
        // `use_mission_param` mission stage must roll within `[1, 2]`.
        let ms = offer.stages[1].seasons;
        assert!(
            (1..=2).contains(&ms),
            "rolled mission_seasons {ms} out of [1,2]"
        );
        if ms == 1 {
            seen_ms_1 = true;
        } else if ms == 2 {
            seen_ms_2 = true;
        }
    }
    assert!(
        seen_ms_1 && seen_ms_2,
        "mission_seasons [1, 2] must roll both 1 and 2 across seeds"
    );

    // 1b. Verify rolled `mission_seasons` (`[1, 3]` on major `qt_a3_06_prodigy_breakthrough_ward`)
    //     drives Formula A `budget_b` on live authored windows AND Formula C `deadline_span` when
    //     a stage omits an explicit overriding `window`.
    let ward_tpl = templates
        .iter()
        .find(|t| t.id == "qt_a3_06_prodigy_breakthrough_ward")
        .ok_or("qt_a3_06_prodigy_breakthrough_ward missing")?;
    let mut ward_unwindowed = ward_tpl.clone();
    ward_unwindowed.stages[2].window = None;
    let mut b_by_ms: std::collections::BTreeMap<u32, f64> = std::collections::BTreeMap::new();
    let mut dl_by_ms: std::collections::BTreeMap<u32, i64> = std::collections::BTreeMap::new();
    for seed in 1_u64..80 {
        let offer = generate_offer(
            &db,
            &QuestOfferParams {
                templates: std::slice::from_ref(ward_tpl),
                source: "sect",
                place_id: "l1",
                issuer_id: "p2",
                sect_id: "s1",
                applicant_realm: 1,
                seed,
                abs_season: 4800,
                offer_idx: seed as i64,
                exclude_template_ids: &[],
                spent_pairs: &[],
            },
        )
        .ok_or("ward offer")?;
        let ms = offer.stages[2].seasons;
        assert!(
            (1..=3).contains(&ms),
            "ward mission_seasons {ms} out of [1, 3]"
        );
        b_by_ms.insert(ms, offer.budget_b);

        let uw = generate_offer(
            &db,
            &QuestOfferParams {
                templates: std::slice::from_ref(&ward_unwindowed),
                source: "sect",
                place_id: "l1",
                issuer_id: "p2",
                sect_id: "s1",
                applicant_realm: 1,
                seed,
                abs_season: 4800,
                offer_idx: seed as i64,
                exclude_template_ids: &[],
                spent_pairs: &[],
            },
        )
        .ok_or("unwindowed ward offer")?;
        dl_by_ms.insert(uw.stages[2].seasons, uw.deadline_span);
    }
    let b1 = *b_by_ms.get(&1).ok_or("must observe mission_seasons=1")?;
    let b3 = *b_by_ms.get(&3).ok_or("must observe mission_seasons=3")?;
    assert!(
        b3 > b1,
        "mission_seasons=3 must yield higher Formula A budget than 1: {b1} vs {b3}"
    );
    let dl1 = *dl_by_ms
        .get(&1)
        .ok_or("must observe unwindowed mission_seasons=1")?;
    let dl3 = *dl_by_ms
        .get(&3)
        .ok_or("must observe unwindowed mission_seasons=3")?;
    assert!(
        dl3 > dl1,
        "mission_seasons=3 must yield higher Formula C deadline_span than 1: {dl1} vs {dl3}"
    );

    // 2. `anchor_cast` (`bind: "cast_key"`, `key: "so_ngoc_ho"`):
    let frost_tpl = templates
        .iter()
        .find(|t| t.id == "qt_legendary_bang_tam_frost_seal")
        .ok_or("qt_legendary_bang_tam_frost_seal missing")?;
    let frost_offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(frost_tpl),
            source: "sect",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 3,
            seed: 99,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("frost seal offer")?;
    assert_eq!(
        frost_offer.slots.get("anchor_cast").map(String::as_str),
        Some("p5"),
        "anchor_cast must bind NPC p5 matching cast_key == so_ngoc_ho"
    );
    assert_eq!(
        frost_offer.slots.get("target_place").map(String::as_str),
        Some("l3"),
        "frost seal target_place must pick near wild l3"
    );

    // 3. `nearest_living_calling` (`calling: "duelist"`):
    //    p3 is at l2 (1s away, calling=duelist), p5 is at l4 (5s away, calling=duelist), p4 is herbalist.
    let spar_tpl = templates
        .iter()
        .find(|t| t.id == "qt_errand_sparring_partner")
        .ok_or("qt_errand_sparring_partner missing")?;
    let spar_offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(spar_tpl),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 55,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("sparring offer")?;
    assert_eq!(
        spar_offer.slots.get("target_person").map(String::as_str),
        Some("p3"),
        "nearest_living_calling(duelist) must pick closer duelist p3 (1s) over farther p5 (5s)"
    );
    assert_eq!(spar_offer.target_id, "p3");

    // 4. `archetype` (`bind: "new_person"`, `archetype: "tan_tu"`):
    //    p4 is the only regional NPC with archetype == "tan_tu".
    let stranger_tpl = templates
        .iter()
        .find(|t| t.id == "qt_ordinary_stranger_search")
        .ok_or("qt_ordinary_stranger_search missing")?;
    let stranger_offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(stranger_tpl),
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 2,
            seed: 77,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("stranger offer")?;
    assert_eq!(
        stranger_offer
            .slots
            .get("target_person")
            .map(String::as_str),
        Some("p4"),
        "archetype(tan_tu) slot must bind regional tan_tu NPC p4"
    );
    assert_eq!(stranger_offer.target_id, "p4");
    Ok(())
}
