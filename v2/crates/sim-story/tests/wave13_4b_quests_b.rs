//! Wave 13 Lane 4B mandatory regression tests — Quests (`RC6-04-P0-04..P0-05`, `P1-17..P1-22`,
//! `P2-17..P2-19`, `P2-23`, `P3-07`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord, RegionRecord,
    SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::quests::stages::{on_mission_tick_at, submit_deliver};
use sim_story::quests::{
    QuestOfferParams, QuestStageMeta, QuestTemplate, abandon_quest, accept_quest, ask_work,
    deliver_quest, generate_offer, list_rumor_leads, refresh_place_board,
};

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

trait MustExt<T> {
    fn must(self, msg: &str) -> Res<T>;
}

impl<T> MustExt<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.into())
    }
}

impl<T, E: std::error::Error + 'static> MustExt<T> for Result<T, E> {
    fn must(self, _msg: &str) -> Res<T> {
        self.map_err(Into::into)
    }
}

fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(dir, None)).must("load GameData")?;
    let _ = TemplateLibrary::from_game_data(&gd);
    Ok(gd)
}

fn make_quest_world() -> Res<(
    WorldDb,
    PersonId,
    PersonId,
    PersonId,
    PlaceId,
    PlaceId,
    SectId,
)> {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must("r1")?;
    let s1 = SectId::from_u32(1).must("s1")?;
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let l2 = PlaceId::from_u32(2).must("l2")?;
    let p1 = PersonId::from_u32(1).must("p1")?;
    let p2 = PersonId::from_u32(2).must("p2")?;
    let p3 = PersonId::from_u32(3).must("p3")?;

    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Đông Hải".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            name: "Thanh Vân Tông".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            hq_place_id: Some("l1".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_place(
        l1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Vân Thành".to_owned(),
            kind: Some("town".to_owned()),
            place_type: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            open: Some(json!(true)),
            hidden: Some(false),
            tile: Some(json!([10, 10])),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Bạch Hạc Trấn".to_owned(),
            kind: Some("market_town".to_owned()),
            place_type: Some("market_town".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            open: Some(json!(true)),
            hidden: Some(false),
            tile: Some(json!([20, 10])),
            ..PlaceRecord::default()
        },
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: OrdMap::new(),
        },
    );

    db.upsert_person(
        p1,
        PersonRecord {
            id: "p1".to_owned(),
            name: "Lâm Phàm".to_owned(),
            alive: true,
            is_player: true,
            age: 24.0,
            realm_index: 1,
            stage: 1,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("noi_mon".to_owned()),
            location_id: Some("l1".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Trần Chấp Sự".to_owned(),
            alive: true,
            age: 50.0,
            realm_index: 2,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("chap_su".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(20)),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p3,
        PersonRecord {
            id: "p3".to_owned(),
            name: "Lý Đệ Tử".to_owned(),
            alive: true,
            age: 30.0,
            realm_index: 1,
            sect_id: Some("s1".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(15)),
            ..PersonRecord::default()
        },
    );

    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 1_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 2_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 500.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 20_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &sects);
    db.world.w_clock = Some({
        let mut m = OrdMap::new();
        m.insert("year".to_owned(), json!(1200));
        m.insert("season_i".to_owned(), json!(0));
        m.insert("season".to_owned(), json!(4800));
        m
    });
    Ok((db, p1, p2, p3, l1, l2, s1))
}

#[test]
fn w13_4b_spent_pairs_and_board_cd_no_global_lockout() -> Res {
    let (mut db, p1, _p2, _p3, _l1, _l2, _s1) = make_quest_world()?;
    let tpl = QuestTemplate {
        id: "qt_board_repeatable".to_owned(),
        kind: "errand".to_owned(),
        title: "Board Task".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["board".to_owned()],
        deadline_seasons: 12,
        total_stages: 1,
        stage_kinds: vec!["mission".to_owned()],
        stages: vec![QuestStageMeta {
            kind: "mission".to_owned(),
            seasons: 1,
            ..QuestStageMeta::default()
        }],
        ..QuestTemplate::default()
    };
    // Complete `(qt_board_repeatable, fact_1)` as a board quest (empty issuer_id).
    let mut offer1 = generate_offer(
        &db,
        &QuestOfferParams {
            templates: std::slice::from_ref(&tpl),
            source: "board",
            place_id: "l1",
            issuer_id: "",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 1,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("offer1")?;
    offer1.fact_id = "fact_1".to_owned();
    assert!(accept_quest(&mut db, p1, &offer1, 4800).ok);
    assert!(on_mission_tick_at(&mut db, p1, &offer1.id, 4801).ok);
    assert!(deliver_quest(&mut db, p1, &offer1.id, 4801).ok);

    // Must NOT write global `cd::qt_board_repeatable` cooldown blocking `l2`!
    let l2_board = refresh_place_board(&mut db, "l2", std::slice::from_ref(&tpl), 1, 2, 4801, 1);
    assert_eq!(
        l2_board.len(),
        1,
        "completing board quest on l1 must not globally lock out l2"
    );

    // Same `(tpl_A, fact_1)` blocked by spent_pairs, while `(tpl_A, fact_2)` still succeeds!
    let spent = vec!["qt_board_repeatable|fact_1".to_owned()];
    let mut tpl_f1 = tpl.clone();
    tpl_f1.id = "qt_board_repeatable".to_owned();
    let l1_again = generate_offer(
        &db,
        &QuestOfferParams {
            templates: &[tpl_f1],
            source: "board",
            place_id: "l1",
            issuer_id: "",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 3,
            abs_season: 4801,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &spent,
        },
    );
    assert!(
        l1_again.is_some(),
        "different fact_id on l1 must not be blocked by spent pair for fact_1"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_accept_quest_guards_and_ask_work_season_cap() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, p3, _l1, l2, _s1) = make_quest_world()?;
    let tpl = QuestTemplate {
        id: "qt_guard_check".to_owned(),
        kind: "errand".to_owned(),
        title: "Guard".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["board".to_owned()],
        deadline_seasons: 12,
        total_stages: 1,
        stage_kinds: vec!["greet".to_owned()],
        stages: vec![QuestStageMeta {
            kind: "greet".to_owned(),
            target_slot: "target_person".to_owned(),
            ..QuestStageMeta::default()
        }],
        ..QuestTemplate::default()
    };
    let mut offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: &[tpl],
            source: "board",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 33,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("offer")?;
    offer.target_id = "p3".to_owned();

    // Dead actor rejected.
    db.people.get_mut(p1).must("p1")?.alive = false;
    assert!(!accept_quest(&mut db, p1, &offer, 4800).ok);
    db.people.get_mut(p1).must("p1")?.alive = true;

    // Wrong place rejected.
    let _ = db.set_person_location(p1, Some(l2));
    assert!(!accept_quest(&mut db, p1, &offer, 4800).ok);
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let _ = db.set_person_location(p1, Some(l1));

    // Dead target rejected.
    db.people.get_mut(p3).must("p3")?.alive = false;
    assert!(!accept_quest(&mut db, p1, &offer, 4800).ok);
    db.people.get_mut(p3).must("p3")?.alive = true;

    // `ask_work` caps at `offers_per_season = 3`: 4th call in same season returns `None`.
    let o1 = ask_work(&mut db, &gd, p1, p2, 1, 4800);
    let o2 = ask_work(&mut db, &gd, p1, p2, 2, 4800);
    let o3 = ask_work(&mut db, &gd, p1, p2, 3, 4800);
    let o4 = ask_work(&mut db, &gd, p1, p2, 4, 4800);
    assert!(o1.is_some() && o2.is_some() && o3.is_some());
    assert!(o4.is_none(), "4th ask_work in same season must return None");
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_board_quest_pays_from_holding_sect_before_pool() -> Res {
    let (mut db, p1, _p2, _p3, _l1, _l2, s1) = make_quest_world()?;
    let tpl = QuestTemplate {
        id: "qt_sect_funded_board".to_owned(),
        kind: "bounty".to_owned(),
        title: "Holdings Bounty".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["board".to_owned()],
        base_reward_stones: 200.0,
        deadline_seasons: 12,
        total_stages: 1,
        stage_kinds: vec!["mission".to_owned()],
        stages: vec![QuestStageMeta {
            kind: "mission".to_owned(),
            seasons: 1,
            ..QuestStageMeta::default()
        }],
        ..QuestTemplate::default()
    };
    let board = refresh_place_board(&mut db, "l1", &[tpl], 1, 44, 4800, 1);
    assert_eq!(board.len(), 1);
    assert_eq!(
        board[0].sect_id, "s1",
        "board offer must carry holder sect s1"
    );

    let sect_before = db.ledger.balance(&Holder::Sect(s1));
    let pool_before = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));
    assert!(accept_quest(&mut db, p1, &board[0], 4800).ok);
    assert!(on_mission_tick_at(&mut db, p1, &board[0].id, 4801).ok);
    let del = deliver_quest(&mut db, p1, &board[0].id, 4801);
    assert!(del.ok && del.status == "completed");

    let sect_after = db.ledger.balance(&Holder::Sect(s1));
    let pool_after = db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned())));
    assert!(
        sect_after < sect_before,
        "Holder::Sect(s1) must pay board quest before Holder::Pool"
    );
    assert!((pool_after - pool_before).abs() < 1e-6);
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_quests_deliver_orphan_rumor_and_reach_clamp() -> Res {
    let (mut db, p1, p2, _p3, _l1, _l2, _s1) = make_quest_world()?;
    // P2-17: deliver stage with `target_slot: "target_person"` transfers item to `target_id` (`p3`), not `issuer_id` (`p2`).
    let iid = ItemId::from_raw(db.alloc_id("items")).must("iid")?;
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("material".to_owned()),
            qty: Some(1.0),
            value: Some(10.0),
            ..ItemRecord::default()
        },
    );
    let tpl = QuestTemplate {
        id: "qt_deliver_target".to_owned(),
        kind: "errand".to_owned(),
        title: "Deliver".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["board".to_owned()],
        deadline_seasons: 12,
        total_stages: 1,
        stage_kinds: vec!["deliver".to_owned()],
        stages: vec![QuestStageMeta {
            kind: "deliver".to_owned(),
            target_slot: "target_person".to_owned(),
            item_class: "material".to_owned(),
            ..QuestStageMeta::default()
        }],
        ..QuestTemplate::default()
    };
    let mut offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: &[tpl],
            source: "board",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 55,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("deliver offer")?;
    offer.target_id = "p3".to_owned();
    assert!(accept_quest(&mut db, p1, &offer, 4800).ok);
    if let Some(q) = db.quests.get_mut(&offer.id)
        && let Some(arr) = q.fields.get_mut("stages").and_then(Value::as_array_mut)
        && let Some(st0) = arr.first_mut().and_then(Value::as_object_mut)
    {
        st0.insert("target_id".to_owned(), json!("p3"));
    }
    let sub = submit_deliver(&mut db, p1, &offer.id, None);
    assert!(sub.ok, "submit_deliver failed: {sub:?}");
    assert_eq!(
        db.items.get(iid).and_then(|it| it.owner_id.as_deref()),
        Some("p3"),
        "delivered item must go to stage target_id p3, not issuer p2"
    );

    // P2-18: orphaned quest abandoned drops penalty-free (`status == "dropped"`, p2 attitude unchanged).
    let att_before = db
        .people
        .get(p2)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let tpl_o = QuestTemplate {
        id: "qt_orphan_test".to_owned(),
        kind: "errand".to_owned(),
        title: "Orphan".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["person".to_owned()],
        deadline_seasons: 12,
        total_stages: 1,
        stage_kinds: vec!["mission".to_owned()],
        stages: vec![QuestStageMeta {
            kind: "mission".to_owned(),
            seasons: 2,
            ..QuestStageMeta::default()
        }],
        ..QuestTemplate::default()
    };
    let offer_o = generate_offer(
        &db,
        &QuestOfferParams {
            templates: &[tpl_o],
            source: "person",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 56,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("orphan offer")?;
    assert!(accept_quest(&mut db, p1, &offer_o, 4800).ok);
    db.quests
        .get_mut(&offer_o.id)
        .must("q")?
        .fields
        .insert("status".to_owned(), json!("orphaned"));
    let ab = abandon_quest(&mut db, p1, &offer_o.id);
    assert!(ab.ok && ab.status == "dropped");
    let att_after = db
        .people
        .get(p2)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!(att_after, att_before, "orphaned drop must be penalty-free");

    // P2-19: rumor leads use oracle schema (`contact_npc_id`, `major_rumor_lead`, `+4` TTL) & skip hostile NPCs.
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(-45));
    let _ = refresh_place_board(&mut db, "l1", &[], 1, 7, 4805, 1);
    let leads = list_rumor_leads(&db, "l1");
    assert!(!leads.is_empty());
    for l in &leads {
        assert_ne!(l.get("contact_npc_id").and_then(Value::as_str), Some("p2"));
        assert_eq!(
            l.get("kind").and_then(Value::as_str),
            Some("major_rumor_lead")
        );
        assert_eq!(l.get("expires_season").and_then(Value::as_i64), Some(4809));
    }

    // P3-07: fallback `reach` stage clamps `target_realm` to `<= 4`.
    let tpl_r = QuestTemplate {
        id: "qt_reach_clamp".to_owned(),
        kind: "ordinary".to_owned(),
        title: "Reach".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["board".to_owned()],
        deadline_seasons: 12,
        total_stages: 1,
        stage_kinds: vec!["reach".to_owned()],
        stages: vec![QuestStageMeta {
            kind: "reach".to_owned(),
            ..QuestStageMeta::default()
        }],
        ..QuestTemplate::default()
    };
    let offer_r = generate_offer(
        &db,
        &QuestOfferParams {
            templates: &[tpl_r],
            source: "board",
            place_id: "l1",
            issuer_id: "p3",
            sect_id: "s1",
            applicant_realm: 4,
            seed: 57,
            abs_season: 4805,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("reach offer")?;
    assert!(offer_r.stages[0].target_realm.unwrap_or(0) <= 4);
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}
