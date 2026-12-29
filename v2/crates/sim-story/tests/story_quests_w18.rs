//! Wave 18 Sub-Lane `4B-story-quests` regression tests (`RC18-4B-01`, `RC18-4B-02`).
//!
//! Covers:
//! - `RC18-4B-01` (`P1`, `IC-W18-M2-02`): v1 pre-baked `y200_prestate.json` `quest_boards["l51"]`
//!   slot parsing across `list_board`, `peek_board_offer`, `take_from_board`, `execute_quest_action`
//!   (`Accept`), Season-1 `refresh_place_board` rotation, and full quest completion.
//! - `RC18-4B-02` (`P1`, `IC-W18-M2-04`, ADR-0007): `trigger_stage_event` stamping
//!   `quest_template_id`/`stage_idx`/`subs` with zero `w_locale` dependence, dynamic
//!   `evergreen_beast_tide_defense` localization for `vi`/`en`/`zh_CN`, and bilingual
//!   `text_params` on `quest_completed` and `quest_orphaned_completed` chronicle records.

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::records_world::PlaceLinkEntry;
use sim_data::{
    AssetSource, EventFlagRecord, FsAssetSource, GameData, PersonRecord, PlaceRecord,
    ProvinceRecord, QuestBoardRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::quests::{
    QuestAction, QuestOfferParams, accept_quest, advance_quest_stage, check_quest_deadlines,
    deliver_quest, execute_quest_action, generate_offer, list_board, localize_quest_json,
    localize_quest_offer, mark_quest_stage_progress, on_event_resolved, peek_board_offer,
    refresh_place_board, templates_from_game_data, trigger_stage_event,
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

fn load_y200_l51_board() -> Res<QuestBoardRecord> {
    let dir =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../tests/sim-oracle-tests/fixtures");
    let raw = FsAssetSource::new(dir, None).read_bytes("y200_prestate.json")?;
    let root: Value = serde_json::from_slice(&raw)?;
    let board_val = root
        .get("db")
        .unwrap_or(&root)
        .get("tables")
        .and_then(|t| t.get("quest_boards"))
        .and_then(|qbs| qbs.get("l51"))
        .cloned()
        .ok_or("y200_prestate.json missing quest_boards.l51")?;
    Ok(serde_json::from_value(board_val)?)
}

fn make_y200_l51_world() -> Res<WorldDb> {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        RegionId::from_u32(13).ok_or("r13")?,
        RegionRecord {
            id: "r13".to_owned(),
            name: "Ngư Ca Xuyên".to_owned(),
            holder: Some(Value::String("s3".to_owned())),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        ProvinceId::from_u32(1).ok_or("v1")?,
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Hạc Đinh Phủ".to_owned(),
            region_id: "r13".to_owned(),
            places: vec!["l51".to_owned(), "l4".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert_with_id(
        sid(3),
        SectRecord {
            id: "s3".to_owned(),
            name: "Lạc Hà Tông".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            region_id: Some("r13".to_owned()),
            hq_place_id: Some("l4".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        plid(51),
        PlaceRecord {
            id: "l51".to_owned(),
            name: "Hạc Đinh Thị".to_owned(),
            kind: Some("market".to_owned()),
            place_type: Some("market".to_owned()),
            region_id: Some("r13".to_owned()),
            holder: Some(Value::String("s3".to_owned())),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![PlaceLinkEntry {
                to: "l4".to_owned(),
                seasons: 1.0,
                kind: "road".to_owned(),
                km: 35.0,
            }],
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        plid(4),
        PlaceRecord {
            id: "l4".to_owned(),
            name: "Cựu Hà Viện".to_owned(),
            kind: Some("sect_hall".to_owned()),
            place_type: Some("sect_hall".to_owned()),
            region_id: Some("r13".to_owned()),
            holder: Some(Value::String("s3".to_owned())),
            open: Some(Value::Bool(true)),
            hidden: Some(false),
            links: vec![PlaceLinkEntry {
                to: "l51".to_owned(),
                seasons: 1.0,
                kind: "road".to_owned(),
                km: 35.0,
            }],
            ..PlaceRecord::default()
        },
    );
    db.markets.insert(
        "mk:s3".to_owned(),
        serde_json::from_str(r#"{"id":"mk:s3"}"#)?,
    );

    let p_player = pid(5267);
    let p_offerer = pid(3);
    let p_target = pid(641);
    let people = [
        (
            p_player,
            PersonRecord {
                id: "p5267".to_owned(),
                name: "CensusMortal_11".to_owned(),
                alive: true,
                is_player: true,
                age: 18.0,
                realm_index: 0,
                stage: 0,
                level: 1,
                vitality: 1.0,
                location_id: Some("l51".to_owned()),
                ..PersonRecord::default()
            },
        ),
        (
            p_offerer,
            PersonRecord {
                id: "p3".to_owned(),
                name: "Tô Vãn Chiếu".to_owned(),
                alive: true,
                age: 42.0,
                realm_index: 2,
                stage: 1,
                level: 21,
                vitality: 1.0,
                sect_id: Some("s3".to_owned()),
                location_id: Some("l4".to_owned()),
                attitude: Some(json!(20)),
                ..PersonRecord::default()
            },
        ),
        (
            p_target,
            PersonRecord {
                id: "p641".to_owned(),
                name: "Ông Định Hóa".to_owned(),
                alive: true,
                age: 35.0,
                realm_index: 1,
                stage: 1,
                level: 12,
                vitality: 1.0,
                sect_id: Some("s3".to_owned()),
                location_id: Some("l51".to_owned()),
                attitude: Some(json!(10)),
                ..PersonRecord::default()
            },
        ),
    ];
    for (id, rec) in people {
        db.upsert_person(id, rec);
    }

    db.ledger.set_player_id_raw(Some(p_player));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger.seed_balance(&Holder::Npc(p_offerer), 2_000.0);
    db.ledger.seed_balance(&Holder::Npc(p_target), 1_000.0);
    db.ledger.seed_balance(&Holder::Sect(sid(3)), 50_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s3".to_owned())), 80_000.0);
    db.ledger
        .begin_season(&[p_player, p_offerer, p_target], &[sid(3)]);
    db.world.w_clock = Some(serde_json::from_str(
        r#"{"year":1202,"season_i":0,"season":4808}"#,
    )?);
    db.quest_boards
        .insert("l51".to_owned(), load_y200_l51_board()?);
    Ok(db)
}

#[test]
fn rc18_4b_01_y200_v1_quest_board_slots_accept_rotate_and_complete() -> Res {
    let game_data = gd();
    let templates = templates_from_game_data(game_data);
    let db_base = make_y200_l51_world()?;
    let p_player = pid(5267);

    // 1. `list_board` and `peek_board_offer` parse all 3 pre-baked v1 slots on Turn 0.
    let offers = list_board(&db_base, "l51");
    assert_eq!(offers.len(), 3, "all 3 y200 v1 l51 slots must parse");
    let expected_ids = [
        "q_qt_ordinary_talisman_ward_4806_7",
        "q_qt_a7_06_4807_8",
        "q_qt_a3_07_market_stabilization_caravan_4808_9",
    ];
    for (idx, qid) in expected_ids.iter().enumerate() {
        assert_eq!(offers[idx].id, *qid);
        assert_eq!(offers[idx].kind, "ordinary");
        assert_eq!(offers[idx].source, "board");
        assert_eq!(offers[idx].stages.len(), 3);
        assert_eq!(offers[idx].deadline_span, 12);
        assert!(
            offers[idx].deadline_season > 4808,
            "v1 slot {qid} deadline_season must exceed Turn-0 season 4808: {}",
            offers[idx].deadline_season
        );
        assert!(offers[idx].budget_b > 0.0 && offers[idx].reward_stones > 0.0);
        assert!(
            peek_board_offer(&db_base, "l51", qid).is_some(),
            "peek_board_offer must find v1 slot {qid}"
        );
    }
    assert_eq!(offers[0].stage_pays, vec![9.0, 9.0, 57.0]);
    assert_eq!(offers[0].stages[0].window, Some(3));
    assert_eq!(
        offers[1].slots.get("target_person").map(String::as_str),
        Some("p641")
    );
    assert_eq!(offers[1].stages[0].if_target_lost, "skip");
    assert_eq!(offers[2].stages[0].deliver_price, Some(26.0));

    // 2. Turn-0 Accept succeeds on all 3 v1 slots and re-anchors deadline to 4808 + 12 = 4820.
    let mut db_accept = db_base.clone();
    for qid in expected_ids {
        let out = execute_quest_action(
            &mut db_accept,
            p_player,
            &QuestAction::Accept {
                place_id: "l51".to_owned(),
                quest_id: qid.to_owned(),
            },
            4808,
        );
        assert!(out.ok, "Turn-0 Accept failed for {qid}: {}", out.reason);
        assert_eq!(out.status, "active");
        let rec = db_accept.quests.get(qid).ok_or("accepted quest missing")?;
        assert_eq!(
            rec.fields.get("deadline_season").and_then(Value::as_i64),
            Some(4820),
            "accepted v1 slot {qid} must anchor deadline_season to 4820"
        );
    }
    assert!(
        list_board(&db_accept, "l51").is_empty(),
        "accepting all 3 slots must drain the board cleanly"
    );

    // 3. Complete accepted v1 quest (`q_qt_a7_06_4807_8`) through stage 2 `"event"` + Deliver.
    let qid_ledger = "q_qt_a7_06_4807_8";
    mark_quest_stage_progress(&mut db_accept, p_player, qid_ledger, 0);
    assert!(advance_quest_stage(&mut db_accept, p_player, qid_ledger).ok);
    mark_quest_stage_progress(&mut db_accept, p_player, qid_ledger, 1);
    assert!(advance_quest_stage(&mut db_accept, p_player, qid_ledger).ok);
    let ev_out = trigger_stage_event(&mut db_accept, p_player, qid_ledger, 4808);
    assert!(ev_out.ok, "stage 2 event trigger failed: {}", ev_out.reason);
    let ev_payload = ev_out.pending_event.ok_or("missing pending_event")?;
    assert_eq!(
        ev_payload.get("quest_template_id").and_then(Value::as_str),
        Some("qt_a7_06")
    );
    assert_eq!(ev_payload.get("stage_idx").and_then(Value::as_u64), Some(2));
    assert_eq!(
        ev_payload
            .get("subs")
            .and_then(|s| s.get("offerer"))
            .and_then(Value::as_str),
        Some("Tô Vãn Chiếu")
    );
    let adv = on_event_resolved(&mut db_accept, p_player, Some(qid_ledger));
    assert_eq!(adv, vec![qid_ledger.to_owned()]);
    let del = deliver_quest(&mut db_accept, p_player, qid_ledger, 4808);
    assert!(
        del.ok && del.status == "completed",
        "deliver failed: {del:?}"
    );
    let comp_ev = db_accept
        .events
        .iter()
        .find(|(_, e)| e.event_type.as_deref() == Some("quest_completed"))
        .map(|(_, e)| e)
        .ok_or("missing quest_completed event")?;
    assert_eq!(
        comp_ev
            .text_params
            .as_ref()
            .and_then(|tp| tp.get("en"))
            .and_then(Value::as_str),
        Some("Completed quest: Recover the Shadow Debt Ledger for Tô Vãn Chiếu")
    );

    // 4. Season-1 refresh rotates at most 1 slot and retains the other 2 surviving v1 slots.
    let mut db_rot = db_base;
    let rotated = refresh_place_board(&mut db_rot, "l51", &templates, 0, 777, 4809, 3);
    assert_eq!(rotated.len(), 3, "Season-1 refresh must keep 3 slots");
    let rot_ids: Vec<&str> = rotated.iter().map(|q| q.id.as_str()).collect();
    assert!(
        !rot_ids.contains(&"q_qt_ordinary_talisman_ward_4806_7"),
        "oldest v1 slot rotates out on Season 1: {rot_ids:?}"
    );
    assert!(
        rot_ids.contains(&"q_qt_a7_06_4807_8")
            && rot_ids.contains(&"q_qt_a3_07_market_stabilization_caravan_4808_9"),
        "surviving v1 slots must NOT be wiped on Season-1 refresh: {rot_ids:?}"
    );
    Ok(())
}

#[test]
fn rc18_4b_02_quest_event_stage_metadata_evergreen_bounty_l10n_and_completion_logs() -> Res {
    let game_data = gd();
    let templates = templates_from_game_data(game_data);
    let mut db = make_y200_l51_world()?;
    let p_player = pid(5267);
    let p_offerer = pid(3);
    if let Some(p3) = db.people.get_mut(p_offerer) {
        p3.location_id = Some("l51".to_owned());
    }

    // Plant a legacy `w_locale = vi` entry to prove ADR-0007 zero dependence on `w_locale`.
    let mut wloc = OrdMap::new();
    wloc.insert("code".to_owned(), Value::String("vi".to_owned()));
    db.world.extras.insert("w_locale".to_owned(), wloc);

    // (a) `trigger_stage_event` stamps `quest_template_id`, `stage_idx`, and `subs` on a live
    //     `"event"` stage (`qt_a7_17` stage 0 is `"event"`), emitting deterministic `"Proceed"`.
    let tpl_a7_17 = templates
        .iter()
        .find(|t| t.id == "qt_a7_17")
        .ok_or("qt_a7_17 missing")?;
    let offer_ev = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(tpl_a7_17),
            source: "person",
            place_id: "l51",
            issuer_id: "p3",
            sect_id: "s3",
            applicant_realm: 3,
            seed: 99,
            abs_season: 4808,
            offer_idx: 1,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("qt_a7_17 offer failed")?;
    assert!(accept_quest(&mut db, p_player, &offer_ev, 4808).ok);
    let ev_stage_idx = offer_ev
        .stages
        .iter()
        .position(|s| s.kind == "event")
        .ok_or("qt_a7_17 must have an event stage")?;
    for idx in 0..ev_stage_idx {
        mark_quest_stage_progress(&mut db, p_player, &offer_ev.id, idx as u32);
        assert!(advance_quest_stage(&mut db, p_player, &offer_ev.id).ok);
    }
    let stage_pl = offer_ev.stages[ev_stage_idx].place_id.clone();
    if !stage_pl.is_empty()
        && let Some(p) = db.people.get_mut(p_player)
    {
        p.location_id = Some(stage_pl);
    }
    let ev_out = trigger_stage_event(&mut db, p_player, &offer_ev.id, 4808);
    assert!(ev_out.ok, "trigger_stage_event failed: {}", ev_out.reason);
    let payload = ev_out.pending_event.ok_or("missing pending_event")?;
    assert_eq!(
        payload.get("quest_template_id").and_then(Value::as_str),
        Some("qt_a7_17")
    );
    assert_eq!(
        payload.get("stage_idx").and_then(Value::as_u64),
        Some(ev_stage_idx as u64)
    );
    let choices = payload
        .get("choices")
        .and_then(Value::as_array)
        .ok_or("missing choices")?;
    assert!(
        choices.len() >= 2,
        "T-062 quest event stage must expose >= 2 archetype choices, got {}",
        choices.len()
    );
    let ch0_label = choices[0]
        .get("label")
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        !ch0_label.is_empty() && ch0_label != "Proceed",
        "WorldDb pending_event choice must be deterministic archetype (zero Proceed stub), got '{ch0_label}'"
    );
    let mut en_payload = payload
        .as_object()
        .cloned()
        .ok_or("pending_event must be object")?;
    sim_story::events::localize_pending_event_json(&mut en_payload, gd(), "en");
    let ch0_en = en_payload
        .get("choices")
        .and_then(|c| c.get(0))
        .and_then(|c| c.get("label"))
        .and_then(Value::as_str)
        .unwrap_or("");
    assert!(
        !ch0_en.is_empty() && ch0_en.is_ascii() && ch0_en != "Proceed",
        "EN-localized archetype choice must be English, got '{ch0_en}'"
    );
    let subs = payload
        .get("subs")
        .and_then(Value::as_object)
        .ok_or("missing stamped subs")?;
    assert_eq!(
        subs.get("offerer").and_then(Value::as_str),
        Some("Tô Vãn Chiếu")
    );
    assert_eq!(
        subs.get("place").and_then(Value::as_str),
        Some("Hạc Đinh Thị")
    );
    assert!(
        !subs
            .get("target_place")
            .and_then(Value::as_str)
            .unwrap_or("")
            .is_empty()
    );
    db.world.extras.shift_remove("pending_event");
    if let Some(p) = db.people.get_mut(p_player) {
        p.location_id = Some("l51".to_owned());
    }

    // (b) Evergreen defense bounties store deterministic English in WorldDb regardless of `w_locale`,
    //     and `localize_quest_offer` / `localize_quest_json` localize both crisis kinds for vi/en/zh.
    let mut db_evg = make_y200_l51_world()?;
    let mut wloc_vi = OrdMap::new();
    wloc_vi.insert("code".to_owned(), Value::String("vi".to_owned()));
    db_evg.world.extras.insert("w_locale".to_owned(), wloc_vi);
    db_evg.event_store.set_flag(EventFlagRecord {
        id: "flag:world|evergreen_defense_quest_region_r13".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "evergreen_defense_quest_region_r13".to_owned(),
        value: json!({
            "tag": "evergreen_defense_beast_tide_r13_1",
            "kind": "beast_tide",
            "region_id": "r13",
            "expires_season": 4812,
        }),
        expires_season: Some(4812),
        ..EventFlagRecord::default()
    });
    let board_bt = refresh_place_board(&mut db_evg, "l51", &templates, 0, 11, 4809, 3);
    let bt_base = board_bt
        .iter()
        .find(|q| q.template_id == "evergreen_beast_tide_defense")
        .cloned()
        .ok_or("missing beast_tide defense bounty")?;
    assert!(
        bt_base.title.contains("Repel Beast Tide"),
        "WorldDb must store deterministic English even with w_locale=vi: {}",
        bt_base.title
    );

    let mut bt_vi = bt_base.clone();
    localize_quest_offer(&mut bt_vi, &db_evg, game_data, "vi");
    assert_eq!(bt_vi.title, "Đẩy lùi thú triều (Ngư Ca Xuyên)");
    assert!(bt_vi.objective.contains("Hạc Đinh Thị") && bt_vi.objective.contains("thú triều"));
    assert!(bt_vi.stages[0].title.contains("Báo danh"));
    assert!(bt_vi.stages[1].title.contains("thú triều"));

    let mut bt_en = bt_vi.clone();
    localize_quest_offer(&mut bt_en, &db_evg, game_data, "en");
    assert_eq!(bt_en.title, "Repel Beast Tide (Ngư Ca Xuyên)");
    assert!(bt_en.stages[0].title.contains("Report to defense post"));

    let mut bt_zh = bt_base.clone();
    localize_quest_offer(&mut bt_zh, &db_evg, game_data, "zh_CN");
    assert_eq!(bt_zh.title, "击退兽潮（Ngư Ca Xuyên）");
    assert!(bt_zh.stages[1].title.contains("兽潮"));

    // Demonic incursion via `localize_quest_json` for vi/en/zh_CN.
    db_evg.event_store.set_flag(EventFlagRecord {
        id: "flag:world|evergreen_defense_quest_region_r13".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "evergreen_defense_quest_region_r13".to_owned(),
        value: json!({
            "tag": "evergreen_defense_demonic_incursion_r13_2",
            "kind": "demonic_incursion",
            "region_id": "r13",
            "expires_season": 4812,
        }),
        expires_season: Some(4812),
        ..EventFlagRecord::default()
    });
    let board_dm = refresh_place_board(&mut db_evg, "l4", &templates, 1, 12, 4808, 3);
    let dm_base = board_dm
        .iter()
        .find(|q| q.template_id == "evergreen_beast_tide_defense")
        .cloned()
        .ok_or("missing demonic defense bounty")?;
    assert!(dm_base.title.contains("Demonic Incursion"));
    let mut dm_json = serde_json::to_value(&dm_base)?
        .as_object()
        .cloned()
        .ok_or("demonic json map")?;
    localize_quest_json(&mut dm_json, &db_evg, game_data, "vi");
    assert_eq!(
        dm_json.get("title").and_then(Value::as_str),
        Some("Chống ma kiếp xâm lấn (Ngư Ca Xuyên)")
    );
    localize_quest_json(&mut dm_json, &db_evg, game_data, "zh_CN");
    assert_eq!(
        dm_json.get("title").and_then(Value::as_str),
        Some("抵御魔劫入侵（Ngư Ca Xuyên）")
    );
    localize_quest_json(&mut dm_json, &db_evg, game_data, "en");
    assert_eq!(
        dm_json.get("title").and_then(Value::as_str),
        Some("Defend Against Demonic Incursion (Ngư Ca Xuyên)")
    );

    // (c) `deliver_quest` & orphaned completion emit bilingual `text_params` (no raw VI in EN).
    let herb_tpl = templates
        .iter()
        .find(|t| t.id == "qt_errand_herb_delivery")
        .ok_or("qt_errand_herb_delivery missing")?;
    let mut db_comp = make_y200_l51_world()?;
    if let Some(p3) = db_comp.people.get_mut(p_offerer) {
        p3.location_id = Some("l51".to_owned());
    }
    let herb_offer = generate_offer(
        &db_comp,
        &QuestOfferParams {
            templates: std::slice::from_ref(herb_tpl),
            source: "person",
            place_id: "l51",
            issuer_id: "p3",
            sect_id: "s3",
            applicant_realm: 0,
            seed: 42,
            abs_season: 4808,
            offer_idx: 2,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("herb offer failed")?;
    assert!(accept_quest(&mut db_comp, p_player, &herb_offer, 4808).ok);
    for idx in 0..herb_offer.total_stages {
        mark_quest_stage_progress(&mut db_comp, p_player, &herb_offer.id, idx);
        assert!(advance_quest_stage(&mut db_comp, p_player, &herb_offer.id).ok);
    }
    let del_herb = deliver_quest(&mut db_comp, p_player, &herb_offer.id, 4808);
    assert!(del_herb.ok && del_herb.status == "completed");
    let ev_comp = db_comp
        .events
        .iter()
        .find(|(_, e)| e.event_type.as_deref() == Some("quest_completed"))
        .map(|(_, e)| e)
        .ok_or("quest_completed missing")?;
    let tp_comp = ev_comp.text_params.as_ref().ok_or("missing text_params")?;
    let en_comp = tp_comp.get("en").and_then(Value::as_str).unwrap_or("");
    let vi_comp = tp_comp.get("vi").and_then(Value::as_str).unwrap_or("");
    assert_eq!(
        en_comp,
        "Completed quest: Deliver Spirit Herbs for Tô Vãn Chiếu"
    );
    assert!(
        !en_comp.contains("Chuyển giao linh thảo"),
        "EN quest_completed must not leak raw Vietnamese title: {en_comp}"
    );
    assert!(
        vi_comp.starts_with("Hoàn thành ủy thác: ") && vi_comp.contains("Chuyển giao linh thảo"),
        "VI quest_completed must use localized prefix + VI title: {vi_comp}"
    );

    // Orphaned completion (`quest_orphaned_completed`) also emits bilingual `text_params`.
    let herb_offer_2 = generate_offer(
        &db_comp,
        &QuestOfferParams {
            templates: std::slice::from_ref(herb_tpl),
            source: "person",
            place_id: "l51",
            issuer_id: "p3",
            sect_id: "s3",
            applicant_realm: 0,
            seed: 43,
            abs_season: 4808,
            offer_idx: 3,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .ok_or("herb offer 2 failed")?;
    assert!(accept_quest(&mut db_comp, p_player, &herb_offer_2, 4808).ok);
    if let Some(p3) = db_comp.people.get_mut(p_offerer) {
        p3.alive = false;
    }
    let _ = check_quest_deadlines(&mut db_comp, 4809);
    assert_eq!(
        db_comp
            .quests
            .get(&herb_offer_2.id)
            .and_then(|q| q.fields.get("status"))
            .and_then(Value::as_str),
        Some("orphaned")
    );
    mark_quest_stage_progress(&mut db_comp, p_player, &herb_offer_2.id, 0);
    let orph_out = advance_quest_stage(&mut db_comp, p_player, &herb_offer_2.id);
    assert!(orph_out.ok && orph_out.status == "completed");
    let ev_orph = db_comp
        .events
        .iter()
        .find(|(_, e)| e.event_type.as_deref() == Some("quest_orphaned_completed"))
        .map(|(_, e)| e)
        .ok_or("quest_orphaned_completed missing")?;
    let tp_orph = ev_orph
        .text_params
        .as_ref()
        .ok_or("missing orphan text_params")?;
    assert_eq!(
        tp_orph.get("en").and_then(Value::as_str),
        Some("Completed orphaned quest: Deliver Spirit Herbs for Tô Vãn Chiếu")
    );
    assert!(
        tp_orph
            .get("vi")
            .and_then(Value::as_str)
            .is_some_and(|s| s.starts_with("Hoàn thành ủy thác vô chủ: ")),
        "VI orphaned completion must use localized prefix: {tp_orph:?}"
    );

    // Evergreen completion also emits trilingual `text_params` (`en`, `vi`, `zh_CN`).
    assert!(accept_quest(&mut db_evg, p_player, &bt_base, 4809).ok);
    for idx in 0..bt_base.total_stages {
        mark_quest_stage_progress(&mut db_evg, p_player, &bt_base.id, idx);
        assert!(advance_quest_stage(&mut db_evg, p_player, &bt_base.id).ok);
    }
    assert!(deliver_quest(&mut db_evg, p_player, &bt_base.id, 4809).ok);
    let ev_evg = db_evg
        .events
        .iter()
        .find(|(_, e)| e.event_type.as_deref() == Some("quest_completed"))
        .map(|(_, e)| e)
        .ok_or("evergreen quest_completed missing")?;
    let tp_evg = ev_evg
        .text_params
        .as_ref()
        .ok_or("missing evergreen text_params")?;
    assert_eq!(
        tp_evg.get("en").and_then(Value::as_str),
        Some("Completed quest: Repel Beast Tide (Ngư Ca Xuyên)")
    );
    assert_eq!(
        tp_evg.get("vi").and_then(Value::as_str),
        Some("Hoàn thành ủy thác: Đẩy lùi thú triều (Ngư Ca Xuyên)")
    );
    assert_eq!(
        tp_evg.get("zh_CN").and_then(Value::as_str),
        Some("完成委托：击退兽潮（Ngư Ca Xuyên）")
    );
    Ok(())
}
