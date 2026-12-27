//! Wave 13 Sub-Lane `5C` unit tests for Lifecycle, PendingModal, Tribulation, Succession,
//! Codex, and Dao Do / Dao Way views (`RC5C-P0-08`, `RC5C-P0-09`, `RC5C-P1-05`, `RC5C-P1-13`,
//! `RC5C-P2-04`, `RC5C-P2-06`, `RC5C-P3-01`).

use serde_json::{Value, json};
use sim_api::PendingModalPayload;
use sim_core::{ItemId, OrdMap, PersonId, SectId};
use sim_data::{
    DaoWayDef, DataVal, GameData, ItemRecord, NamedItemDef, PersonRecord, PersonTechDefRecord,
    PersonTechRecord, RealmDef, SectRecord, SideTreeNodeDef, SideTreeTemplateDef,
};
use sim_state::{SessionState, WorldDb};

use super::super::dao::{build_dao_do_state, build_dao_way_graph};
use super::{
    build_codex_state, build_pending_modal_with_data, build_succession_detail_with_data,
    build_tribulation_detail,
};

fn pid(raw: u32) -> PersonId {
    PersonId::from_u32(raw).expect("valid person id")
}

fn iid(raw: u32) -> ItemId {
    ItemId::from_u32(raw).expect("valid item id")
}

fn sid(raw: u32) -> SectId {
    SectId::from_u32(raw).expect("valid sect id")
}

fn sample_realms_gd() -> GameData {
    let mut gd = GameData::empty();
    let specs = [
        ("luyen_khi", "Luyện Khí", [1, 10]),
        ("truc_co", "Trúc Cơ", [11, 30]),
        ("ket_dan", "Kết Đan", [31, 55]),
        ("nguyen_anh", "Nguyên Anh", [56, 85]),
        ("hoa_than", "Hóa Thần", [86, 110]),
    ];
    for (slug, name, levels) in specs {
        gd.realms
            .try_intern_unique(
                slug.to_owned(),
                RealmDef {
                    id: slug.to_owned(),
                    name: name.to_owned(),
                    levels,
                    linh_luc_base: 100.0,
                    ..RealmDef::default()
                },
                "test",
            )
            .expect("intern realm");
    }
    gd
}

#[test]
fn dao_side_tree_dto_exposes_real_free_available_and_remaining() {
    let mut gd = sample_realms_gd();
    gd.dao_do_side_trees.free_mastery_allowance_max_per_tree = 2;
    gd.dao_do_side_trees
        .free_mastery_allowance_by_tech_layer
        .insert(3, 1);
    gd.dao_do_side_trees
        .free_mastery_allowance_by_tech_layer
        .insert(6, 2);
    gd.dao_do_side_trees.templates.insert(
        "tech_general".to_owned(),
        SideTreeTemplateDef {
            id: "tech_general".to_owned(),
            title: "General Technique".to_owned(),
            nodes: vec![
                SideTreeNodeDef {
                    id: "root".to_owned(),
                    name: "Origin".to_owned(),
                    kind: "root".to_owned(),
                    max_rank: 1,
                    ..SideTreeNodeDef::default()
                },
                SideTreeNodeDef {
                    id: "m1".to_owned(),
                    name: "Edge".to_owned(),
                    kind: "minor".to_owned(),
                    max_rank: 3,
                    parents: vec!["root".to_owned()],
                    ..SideTreeNodeDef::default()
                },
            ],
            ..SideTreeTemplateDef::default()
        },
    );
    let mut way_req = OrdMap::new();
    let mut elems_req = OrdMap::new();
    elems_req.insert("hoa".to_owned(), DataVal::Int(30));
    way_req.insert("elements".to_owned(), DataVal::Map(Box::new(elems_req)));
    gd.dao_ways
        .try_intern_unique(
            "phung_hoa".to_owned(),
            DaoWayDef {
                id: "phung_hoa".to_owned(),
                name: "Phụng Hỏa Đạo".to_owned(),
                category: "element".to_owned(),
                accent: "#d95b3c".to_owned(),
                req: DataVal::Map(Box::new(way_req)),
                ..DaoWayDef::default()
            },
            "test",
        )
        .expect("intern way");

    let mut db = WorldDb::new();
    let p_id = pid(1);
    let npc_id = pid(2);
    let mut techniques = OrdMap::new();
    techniques.insert(
        "cp_fire".to_owned(),
        PersonTechRecord {
            layer: Some(6),
            level: Some(6),
            def: Some(std::sync::Arc::new(PersonTechDefRecord {
                tech_id: "cp_fire".to_owned(),
                name: "Fire Sutra".to_owned(),
                tech_kind: "main".to_owned(),
                names: vec!["hoa".to_owned()],
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Player".to_owned(),
            alive: true,
            is_player: true,
            tree_points: Some(0),
            main_tech: Some("cp_fire".to_owned()),
            side_tree_ranks: Some(json!({ "tech:cp_fire": { "root": 1, "__free_spent__": 1 } })),
            techniques,
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        npc_id,
        PersonRecord {
            id: npc_id.to_string(),
            name: "Observer NPC".to_owned(),
            alive: true,
            is_player: false,
            ..PersonRecord::default()
        },
    );

    let session = SessionState {
        player_id: p_id.to_string(),
        ..SessionState::default()
    };

    let player_view =
        build_dao_do_state(None, &session, &db, Some(&gd), None, None).expect("player DaoDoView");
    assert!(player_view.is_player);
    let tree = player_view
        .side_trees
        .iter()
        .find(|t| t.tree_id == "tech:cp_fire")
        .expect("tech side tree present");
    assert_eq!(tree.free_available, 2);
    assert_eq!(tree.free_spent, 1);
    assert_eq!(tree.free_remaining, 1);
    assert_eq!(player_view.budget.side, 0);

    let npc_view = build_dao_do_state(
        Some(&npc_id.to_string()),
        &session,
        &db,
        Some(&gd),
        None,
        None,
    )
    .expect("npc DaoDoView");
    assert!(!npc_view.is_player);

    let way_view = build_dao_way_graph("phung_hoa", &session, &db, &gd, None).expect("way graph");
    assert_eq!(way_view.element.as_deref(), Some("hoa"));
}

#[test]
fn pending_modal_covers_all_blockers_and_glimpse_reads_legacy_keys() {
    let mut gd = sample_realms_gd();
    for (wid, name, cat) in [
        ("kiem", "Kiếm Đạo", "arms"),
        ("hoa", "Hỏa Đạo", "element"),
        ("tran_array", "Trận Đạo", "arts"),
    ] {
        gd.dao_ways
            .try_intern_unique(
                wid.to_owned(),
                DaoWayDef {
                    id: wid.to_owned(),
                    name: name.to_owned(),
                    category: cat.to_owned(),
                    summary: format!("Summary of {wid}"),
                    ..DaoWayDef::default()
                },
                "test",
            )
            .expect("intern way");
    }

    let mut db = WorldDb::new();
    let p_id = pid(10);
    let sect_id = sid(1);
    db.upsert_sect(
        sect_id,
        SectRecord {
            id: sect_id.to_string(),
            key: "thien_xu".to_owned(),
            name: "Thiên Xu".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Living Hero".to_owned(),
            alive: true,
            is_player: true,
            realm_index: 2,
            sect_id: Some(sect_id.to_string()),
            ..PersonRecord::default()
        },
    );

    // 1. Alive player with `session.life_over == true` MUST emit `LifeOver`.
    let mut session = SessionState {
        player_id: p_id.to_string(),
        life_over: true,
        pending_tribulation_reward: json!({
            "target_realm_index": 3,
            "choices": [{ "reward_id": "r1", "label": "Spirit Fruit", "summary": "+10" }]
        }),
        ..SessionState::default()
    };
    let life_modal = build_pending_modal_with_data(&session, &db, Some(&gd));
    assert!(life_modal.has_pending);
    assert!(matches!(
        life_modal.payload,
        PendingModalPayload::LifeOver { .. }
    ));

    // 2. Clearing `life_over` reveals `PerkPicker` ahead of `WayGlimpse` & `TribulationReward` (`IC-W16-M3-INT-01`).
    session.life_over = false;
    session.pending_way_glimpse = json!({ "offer": ["tran_array", "hoa"] });
    session.pending_perk_offer = vec![json!({ "id": "perk_a" })];
    let perk_modal = build_pending_modal_with_data(&session, &db, Some(&gd));
    assert!(perk_modal.has_pending);
    assert!(matches!(
        perk_modal.payload,
        PendingModalPayload::PerkPicker { .. }
    ));

    // 3. Clearing `pending_perk_offer` reveals `WayGlimpse` reading legacy `"offer"`,
    //    tagging `"tran_array"` as `"sect_signature"` (Thiên Xu) and `"hoa"` as `"build_affinity"`.
    session.pending_perk_offer.clear();
    let glimpse_modal = build_pending_modal_with_data(&session, &db, Some(&gd));
    assert!(glimpse_modal.has_pending);
    match glimpse_modal.payload {
        PendingModalPayload::WayGlimpse { offers, way_id } => {
            assert_eq!(way_id, None);
            assert_eq!(offers.len(), 2);
            assert_eq!(offers[0].way_id, "tran_array");
            assert_eq!(offers[0].source, "sect_signature");
            assert_eq!(offers[1].way_id, "hoa");
            assert_eq!(offers[1].source, "build_affinity");
        }
        other => panic!("expected WayGlimpse, got {other:?}"),
    }

    // 4. Story pinned `"way_id"` and `"preferred_ways"` fallback.
    session.pending_way_glimpse = json!({ "way_id": "kiem" });
    let pinned_modal = build_pending_modal_with_data(&session, &db, Some(&gd));
    match pinned_modal.payload {
        PendingModalPayload::WayGlimpse { offers, way_id } => {
            assert_eq!(way_id.as_deref(), Some("kiem"));
            assert_eq!(offers.len(), 1);
            assert_eq!(offers[0].way_id, "kiem");
            assert_eq!(offers[0].source, "pinned");
        }
        other => panic!("expected pinned WayGlimpse, got {other:?}"),
    }

    session.pending_way_glimpse = json!({ "preferred_ways": ["hoa"] });
    let pref_modal = build_pending_modal_with_data(&session, &db, Some(&gd));
    match pref_modal.payload {
        PendingModalPayload::WayGlimpse { offers, .. } => {
            assert_eq!(offers.len(), 1);
            assert_eq!(offers[0].way_id, "hoa");
        }
        other => panic!("expected preferred_ways WayGlimpse, got {other:?}"),
    }

    // 5. Clearing `pending_way_glimpse` reveals `TribulationReward`.
    session.pending_way_glimpse = Value::Null;
    let trib_modal = build_pending_modal_with_data(&session, &db, Some(&gd));
    assert!(trib_modal.has_pending);
    match trib_modal.payload {
        PendingModalPayload::TribulationReward {
            target_realm_index,
            rewards,
        } => {
            assert_eq!(target_realm_index, 3);
            assert_eq!(rewards.len(), 1);
            assert_eq!(rewards[0].reward_id, "r1");
        }
        other => panic!("expected TribulationReward, got {other:?}"),
    }
}

#[test]
fn tribulation_detail_scoped_to_current_realm_and_pha_canh_count() {
    let mut gd = sample_realms_gd();
    let step_kd = DataVal::Map(Box::new({
        let mut m = OrdMap::new();
        m.insert(
            "id".to_owned(),
            DataVal::Str("ket_dan_to_nguyen_anh".to_owned()),
        );
        m.insert("from_realm".to_owned(), DataVal::Str("ket_dan".to_owned()));
        m.insert("to_realm".to_owned(), DataVal::Str("nguyen_anh".to_owned()));
        m.insert(
            "name".to_owned(),
            DataVal::Str("Nguyên Anh Kiếp".to_owned()),
        );
        m.insert("wave_count".to_owned(), DataVal::Int(3));
        m
    }));
    let step_na = DataVal::Map(Box::new({
        let mut m = OrdMap::new();
        m.insert(
            "id".to_owned(),
            DataVal::Str("nguyen_anh_to_hoa_than".to_owned()),
        );
        m.insert(
            "from_realm".to_owned(),
            DataVal::Str("nguyen_anh".to_owned()),
        );
        m.insert("to_realm".to_owned(), DataVal::Str("hoa_than".to_owned()));
        m.insert("name".to_owned(), DataVal::Str("Hóa Thần Kiếp".to_owned()));
        m.insert("wave_count".to_owned(), DataVal::Int(5));
        m
    }));
    gd.tribulation_rules.config.insert(
        "tribulation_steps".to_owned(),
        DataVal::List(vec![step_kd, step_na]),
    );

    let mut db = WorldDb::new();
    let p_id = pid(20);
    let mut extras = OrdMap::new();
    // Stale result from prior realm (`ket_dan_to_nguyen_anh`) with unplayable synthetic `trib_*` replay.
    extras.insert(
        "last_tribulation_result".to_owned(),
        json!({
            "step_id": "ket_dan_to_nguyen_anh",
            "from_realm": 2,
            "boss_id": "old_boss",
            "replay_fight_id": "trib_210_1",
        }),
    );
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Nascent Elder".to_owned(),
            alive: true,
            is_player: true,
            realm_index: 3,
            stage: 3,
            level: 85,
            vitality: 1.0,
            extras,
            ..PersonRecord::default()
        },
    );

    // Valid pha_canh stacks: qty 2 + qty 1 = 3; exclude reserved, consigned, phu_bao, destroyed.
    let items_spec = [
        (
            1,
            "pha_canh",
            Some("talisman"),
            Some(2.0),
            false,
            false,
            false,
            false,
        ),
        (
            2,
            "pha_canh",
            Some("talisman"),
            Some(1.0),
            false,
            false,
            false,
            false,
        ),
        (
            3,
            "pha_canh",
            Some("talisman"),
            Some(4.0),
            true,
            false,
            false,
            false,
        ),
        (
            4,
            "pha_canh",
            Some("talisman"),
            Some(5.0),
            false,
            true,
            false,
            false,
        ),
        (
            5,
            "pha_canh",
            Some("talisman"),
            Some(6.0),
            false,
            false,
            true,
            false,
        ),
        (
            6,
            "pha_canh",
            Some("talisman"),
            Some(7.0),
            false,
            false,
            false,
            true,
        ),
    ];
    for (raw_id, tpl, kind, qty, reserved, consigned, is_pb, destroyed) in items_spec {
        let mut ex = OrdMap::new();
        if destroyed {
            ex.insert("destroyed_year".to_owned(), json!(205));
        }
        db.upsert_item(
            iid(raw_id),
            ItemRecord {
                id: format!("i{raw_id}"),
                owner_id: Some(p_id.to_string()),
                kind: kind.map(str::to_owned),
                template_id: Some(tpl.to_owned()),
                qty,
                reserved: Some(reserved),
                consigned: Some(consigned),
                is_phu_bao: Some(is_pb),
                extras: ex,
                ..ItemRecord::default()
            },
        );
    }

    let session = SessionState {
        player_id: p_id.to_string(),
        tribulation_enabled: true,
        ..SessionState::default()
    };

    let view = build_tribulation_detail(&session, &db, Some(&gd));
    assert_eq!(view.current_realm_index, 3);
    assert_eq!(view.target_realm_index, 4);
    assert_eq!(view.boss_id, None, "prior realm boss must not leak");
    assert_eq!(
        view.replay_fight_id, None,
        "synthetic trib_* replay must be hidden"
    );
    assert_eq!(view.pha_canh_count, 3);

    // At max realm (4), `target_realm_index` clamps to 4 (no overflow to 5).
    if let Some(p) = db.people.get_mut(p_id) {
        p.realm_index = 4;
    }
    let max_view = build_tribulation_detail(&session, &db, Some(&gd));
    assert_eq!(max_view.target_realm_index, 4);
}

#[test]
fn succession_detail_can_retire_peacefully_and_playthrough_mode() {
    let mut gd = sample_realms_gd();
    gd.items_artifacts
        .named
        .insert("rarity_offset".to_owned(), DataVal::Int(1));
    gd.items_artifacts
        .named
        .insert("unique_rarity_min".to_owned(), DataVal::Int(5));
    gd.named_items
        .try_intern_unique(
            "g4_implicit_relic".to_owned(),
            NamedItemDef {
                id: "g4_implicit_relic".to_owned(),
                name: "Heavenly Relic".to_owned(),
                grade: 4,
                unique: false,
                ..NamedItemDef::default()
            },
            "test",
        )
        .expect("intern named item");
    gd.world_history.events.push(sim_data::HistoryEventDef {
        id: "hist_1".to_owned(),
        year: 100,
        kind: "war".to_owned(),
        text_en: "Secret historical chronicle".to_owned(),
        ..sim_data::HistoryEventDef::default()
    });

    let mut db = WorldDb::new();
    let p_id = pid(30);
    db.upsert_person(
        p_id,
        PersonRecord {
            id: p_id.to_string(),
            name: "Pinnacle Sage".to_owned(),
            alive: true,
            is_player: true,
            realm_index: 4,
            level: 105,
            ..PersonRecord::default()
        },
    );
    let mut session = SessionState {
        player_id: p_id.to_string(),
        playthrough_mode: "one_life".to_owned(),
        ..SessionState::default()
    };

    // Level 105 < level_cap (110) -> cannot retire peacefully yet.
    let view_low = build_succession_detail_with_data(&session, &db, Some(&gd));
    assert_eq!(view_low.playthrough_mode, "one_life");
    assert!(!view_low.can_retire_peacefully);

    // Level 110 with NO blockers -> can retire peacefully!
    if let Some(p) = db.people.get_mut(p_id) {
        p.level = 110;
    }
    let view_ok = build_succession_detail_with_data(&session, &db, Some(&gd));
    assert!(view_ok.can_retire_peacefully);

    // Active blocker (`pending_way_glimpse`) blocks peaceful retirement.
    session.pending_way_glimpse = json!({ "way_id": "kiem" });
    let view_blocked = build_succession_detail_with_data(&session, &db, Some(&gd));
    assert!(!view_blocked.can_retire_peacefully);

    // Codex redacts unknown history and excludes Grade-4 implicit uniques from craftable recipes (`RC5C-P2-04`).
    let codex = build_codex_state(&session, &db, Some(&gd));
    let hist_entry = codex
        .entries
        .iter()
        .find(|e| e.entry_id == "history:hist_1")
        .expect("history entry");
    assert_eq!(hist_entry.state, "unknown");
    assert_eq!(hist_entry.title, "???");
    assert!(!hist_entry.summary.contains("Secret historical"));
    assert!(
        !codex
            .entries
            .iter()
            .any(|e| e.book == "recipes" && e.entry_id == "blueprint:g4_implicit_relic")
    );
}
