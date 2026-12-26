//! Wave 13 Lane 4B mandatory regression tests — Quests (`RC6-04-P0-04..P0-05`, `P1-17..P1-22`,
//! `P2-17..P2-19`, `P2-23`, `P3-07`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    FsAssetSource, GameData, MarketRecord, PersonRecord, PlaceRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::evergreen::tick_s8_evergreen;
use sim_story::quests::stages::{on_event_resolved, on_mission_tick_at, trigger_stage_event};
use sim_story::quests::{
    QuestOfferParams, QuestStageMeta, QuestTemplate, accept_quest, advance_quest_stage,
    deliver_quest, generate_offer, refresh_place_board, templates_from_game_data,
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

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
fn w13_4b_quest_event_stage_completes_end_to_end() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, _p2, _p3, _l1, _l2, _s1) = make_quest_world()?;
    let templates = templates_from_game_data(&gd);
    let patrol_tpl = templates
        .iter()
        .find(|t| t.id == "qt_errand_patrol_duty")
        .must("qt_errand_patrol_duty must exist in real GameData")?
        .clone();
    let offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: &[patrol_tpl],
            source: "board",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 77,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("generate patrol offer")?;
    let acc = accept_quest(&mut db, p1, &offer, 4800);
    assert!(acc.ok, "accept patrol quest failed: {}", acc.reason);

    // Real `qt_errand_patrol_duty`: stage 0 = visit (`target_place`), stage 1 = mission (`target_place`), stage 2 = event (`offer_place`).
    let qid = offer.id.clone();
    let move_to_stage_place = |db: &mut WorldDb, idx: usize| {
        if let Some(target_pl) = db
            .quests
            .get(&qid)
            .and_then(|q| q.fields.get("stages"))
            .and_then(Value::as_array)
            .and_then(|a| a.get(idx))
            .and_then(|s| s.get("place_id"))
            .and_then(Value::as_str)
            .and_then(|s| s.strip_prefix('l'))
            .and_then(|d| d.parse::<u32>().ok())
            .and_then(PlaceId::from_u32)
        {
            let _ = db.set_person_location(p1, Some(target_pl));
        }
    };
    move_to_stage_place(&mut db, 0);
    let adv0 = advance_quest_stage(&mut db, p1, &qid);
    assert!(adv0.ok, "advance stage 0 (visit) failed: {}", adv0.reason);
    move_to_stage_place(&mut db, 1);
    let ms1 = on_mission_tick_at(&mut db, p1, &qid, 4800);
    assert!(ms1.ok, "mission stage 1 failed: {}", ms1.reason);

    let ev_stage_idx = db
        .quests
        .get(&qid)
        .and_then(|q| q.fields.get("stage"))
        .and_then(Value::as_u64)
        .must("stage index")? as usize;
    let ev_kind = db
        .quests
        .get(&qid)
        .and_then(|q| q.fields.get("stages"))
        .and_then(Value::as_array)
        .and_then(|a| a.get(ev_stage_idx))
        .and_then(|s| s.get("kind"))
        .and_then(Value::as_str);
    assert_eq!(ev_kind, Some("event"), "stage {ev_stage_idx} must be event");
    move_to_stage_place(&mut db, ev_stage_idx);

    let trig = trigger_stage_event(&mut db, p1, &qid, 4800);
    assert!(trig.ok, "trigger_stage_event failed: {}", trig.reason);
    let pev = trig
        .pending_event
        .as_ref()
        .must("pending_event must be returned")?;
    assert_eq!(
        pev.get("quest_id").and_then(Value::as_str),
        Some(qid.as_str())
    );
    assert!(
        db.world
            .extras
            .get("pending_event")
            .and_then(|m| m.get("quest_id"))
            .and_then(Value::as_str)
            == Some(qid.as_str()),
        "world pending_event mirror must carry quest_id"
    );

    let advanced = on_event_resolved(&mut db, p1, Some(&qid));
    assert!(
        advanced.contains(&qid),
        "on_event_resolved must advance quest {qid}, got: {advanced:?}"
    );
    let q_rec = db.quests.get(&qid).must("quest record")?;
    let cur_stage = q_rec
        .fields
        .get("stage")
        .and_then(Value::as_u64)
        .unwrap_or(0);
    let tot_stage = q_rec
        .fields
        .get("total_stages")
        .and_then(Value::as_u64)
        .unwrap_or(0);
    assert_eq!(
        cur_stage, tot_stage,
        "event stage resolution must advance stage to total_stages"
    );
    let del = deliver_quest(&mut db, p1, &qid, 4800);
    assert!(
        del.ok && del.status == "completed",
        "deliver after event stage resolution failed: {del:?}"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_evergreen_defense_bounty_not_farmable() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, _p2, _p3, _l1, _l2, _s1) = make_quest_world()?;
    let templates = templates_from_game_data(&gd);
    db.world
        .w_world_ledgers
        .get_or_insert_with(Default::default)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "beast_tide", "region_id": "r1" }]),
        );
    let mut claims = ActorClaims::new();
    let mut ctx = TickCtx {
        year: 1200,
        season: 0,
        abs_season: 4800,
        seed: 9,
        player_id: Some(p1),
        observer_only: false,
        news: Vec::new(),
    };
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);

    let board1 = refresh_place_board(&mut db, "l1", &templates, 1, 9, 4800, 3);
    let def_offer = board1
        .iter()
        .find(|q| q.template_id == "evergreen_beast_tide_defense")
        .must("defense bounty must appear during active beast tide")?
        .clone();
    // Canonical per-occurrence tag from `evergreen_defense_quest_region_r1` (`RC4B-P1-01`).
    assert_eq!(def_offer.fact_id, "evergreen_defense_beast_tide_r1_1");

    // Same-season re-refresh must not evict `offers[0]` (`RC6-04-P2-23`).
    let board_same = refresh_place_board(&mut db, "l1", &templates, 1, 9, 4800, 3);
    assert_eq!(board_same[0].id, board1[0].id);

    let acc = accept_quest(&mut db, p1, &def_offer, 4800);
    assert!(acc.ok);
    // While active, refreshing next season must NOT re-post a second defense bounty.
    let board_during = refresh_place_board(&mut db, "l1", &templates, 1, 9, 4801, 3);
    assert!(
        board_during
            .iter()
            .all(|q| q.template_id != "evergreen_beast_tide_defense"),
        "active defense bounty must not re-inject"
    );

    // Complete stage 0 (`visit` at `l1`), stage 1 (`mission`), & deliver (`spent_pairs` records canonical tag).
    let adv_def = advance_quest_stage(&mut db, p1, &def_offer.id);
    assert!(
        adv_def.ok,
        "advance defense visit stage failed: {adv_def:?}"
    );
    let tick_res = on_mission_tick_at(&mut db, p1, &def_offer.id, 4801);
    assert!(tick_res.ok, "defense mission tick failed: {tick_res:?}");
    let del = deliver_quest(&mut db, p1, &def_offer.id, 4801);
    assert!(del.ok && del.status == "completed");

    // Crisis flag still active, yet re-refreshing board MUST NOT re-post defense bounty (`RC6-04-P0-05`).
    let board_after = refresh_place_board(&mut db, "l1", &templates, 1, 9, 4802, 3);
    assert!(
        board_after
            .iter()
            .all(|q| q.template_id != "evergreen_beast_tide_defense"),
        "completed evergreen defense bounty must remain blocked via spent_pairs"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_mission_tick_at_honors_explicit_abs_season() -> Res {
    let (mut db, p1, _p2, _p3, _l1, _l2, _s1) = make_quest_world()?;
    db.world.w_clock = None;
    let tpl = QuestTemplate {
        id: "qt_mission_explicit_season".to_owned(),
        kind: "errand".to_owned(),
        title: "Patrol".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["board".to_owned()],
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
    let offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: &[tpl],
            source: "board",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 5,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("offer")?;
    assert!(accept_quest(&mut db, p1, &offer, 4800).ok);

    let t1 = on_mission_tick_at(&mut db, p1, &offer.id, 4801);
    assert!(t1.ok, "first explicit season tick must succeed");
    let dup = on_mission_tick_at(&mut db, p1, &offer.id, 4801);
    assert!(!dup.ok && dup.reason == "mission_already_worked_this_season");
    let t2 = on_mission_tick_at(&mut db, p1, &offer.id, 4802);
    assert!(
        t2.ok && t2.stage == 1,
        "second distinct explicit season must complete mission stage even with w_clock=None: {t2:?}"
    );
    let del = deliver_quest(&mut db, p1, &offer.id, 4802);
    assert!(
        del.ok && del.status == "completed",
        "deliver after explicit-season mission completion failed: {del:?}"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_quest_formula_a_rewards_and_standing() -> Res {
    let gd = load_gd()?;
    let (db, _p1, _p2, _p3, _l1, _l2, _s1) = make_quest_world()?;
    let templates = templates_from_game_data(&gd);
    let tpl = QuestTemplate {
        id: "qt_formula_a_check".to_owned(),
        kind: "bounty".to_owned(),
        title: "Formula A".to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec!["sect".to_owned()],
        base_reward_stones: 200.0,
        base_reward_tu_vi: 400.0,
        deadline_seasons: 12,
        total_stages: 1,
        stage_kinds: vec!["mission".to_owned()],
        stages: vec![QuestStageMeta {
            kind: "mission".to_owned(),
            seasons: 1,
            ..QuestStageMeta::default()
        }],
        reward_standing: 12.0,
        ..QuestTemplate::default()
    };
    let offer = generate_offer(
        &db,
        &QuestOfferParams {
            templates: &[tpl],
            source: "sect",
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 19,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("formula a offer")?;
    assert!(
        offer.reward_standing >= 0.0,
        "standing must be non-negative"
    );
    assert!(offer.reward_stones > 0.0);
    // Formula A realm-1 caps: cash <= floor(0.20 * B), tu_vi <= 0.50 * tv_b.
    let s1_income_cap = (0.20 * 1_600.0_f64).floor();
    assert!(
        offer.reward_stones <= s1_income_cap + 1.0,
        "reward_stones {} exceeded Formula A 20% budget cap",
        offer.reward_stones
    );
    assert!(
        offer.reward_tu_vi > 0.0 && offer.reward_tu_vi <= 0.50 * 4_000.0,
        "reward_tu_vi {} out of Formula A bounds",
        offer.reward_tu_vi
    );
    // Verify real templates also never yield negative standing.
    for (i, t) in templates.iter().take(12).enumerate() {
        if let Some(o) = generate_offer(
            &db,
            &QuestOfferParams {
                templates: std::slice::from_ref(t),
                source: t.offer_kinds.first().map_or("board", String::as_str),
                place_id: "l1",
                issuer_id: "p2",
                sect_id: "s1",
                applicant_realm: t.realm_min.clamp(0, 4),
                seed: 100 + i as u64,
                abs_season: 4800,
                offer_idx: i as i64,
                exclude_template_ids: &[],
                spent_pairs: &[],
            },
        ) {
            assert!(o.reward_standing >= 0.0);
        }
    }
    Ok(())
}

#[test]
fn w13_4b_rare_quest_rewards_all_four_kinds() -> Res {
    let _gd = load_gd()?;
    let (mut db, p1, _p2, _p3, _l1, _l2, _s1) = make_quest_world()?;
    db.people.get_mut(p1).must("p1")?.realm_index = 3;
    db.people.get_mut(p1).must("p1")?.level = 40;
    db.people.get_mut(p1).must("p1")?.level_peak = 200;
    db.people.get_mut(p1).must("p1")?.quest_gain_total_w = Some(40.0);
    db.people.get_mut(p1).must("p1")?.quest_tree_points_used = Some(2);
    db.people.get_mut(p1).must("p1")?.tree_points = Some(0);

    let cases = [
        (
            "qt_rare_tp",
            "major",
            json!({ "type": "tree_point", "tree_points": 2 }),
        ),
        (
            "qt_rare_boon",
            "major",
            json!({
                "type": "quest_boon",
                "title": "Chiến Ý",
                "mods": [{ "stat": "attack_pct", "value": 10.0 }]
            }),
        ),
        ("qt_rare_ins", "major", json!({ "type": "insight" })),
        (
            "qt_rare_item",
            "legendary",
            json!({ "type": "above_cap_item", "item_class": "artifact", "name": "Cổ Kiếm", "rarity": 3 }),
        ),
    ];
    let items_before = db.items_by_owner("p1").len();
    for (idx, (tid, qkind, rare)) in cases.iter().enumerate() {
        let tpl = QuestTemplate {
            id: (*tid).to_owned(),
            kind: (*qkind).to_owned(),
            title: (*tid).to_owned(),
            realm_min: 0,
            realm_max: 4,
            weight: 1.0,
            offer_kinds: vec!["person".to_owned()],
            deadline_seasons: 12,
            total_stages: 1,
            stage_kinds: vec!["mission".to_owned()],
            stages: vec![QuestStageMeta {
                kind: "mission".to_owned(),
                seasons: 1,
                ..QuestStageMeta::default()
            }],
            has_rare_reward: true,
            rare_reward: Some(rare.clone()),
            ..QuestTemplate::default()
        };
        let offer = generate_offer(
            &db,
            &QuestOfferParams {
                templates: &[tpl],
                source: "person",
                place_id: "l1",
                issuer_id: "p2",
                sect_id: "s1",
                applicant_realm: 3,
                seed: 20 + idx as u64,
                abs_season: 4800 + idx as i64 * 2,
                offer_idx: idx as i64,
                exclude_template_ids: &[],
                spent_pairs: &[],
            },
        )
        .must("rare offer")?;
        assert!(offer.rare_reward.is_some());
        assert!(accept_quest(&mut db, p1, &offer, 4800 + idx as i64 * 2).ok);
        assert!(on_mission_tick_at(&mut db, p1, &offer.id, 4801 + idx as i64 * 2).ok);
        let del = deliver_quest(&mut db, p1, &offer.id, 4801 + idx as i64 * 2);
        assert!(
            del.ok && del.status == "completed",
            "deliver {tid}: {del:?}"
        );
    }

    let p = db.people.get(p1).must("p1")?;
    assert!(
        p.quest_gain_total_w.unwrap_or(0.0) <= 48.0 + 1e-6
            && p.quest_gain_total_w.unwrap_or(0.0) >= 47.99,
        "quest_boon must cap at 48.0, got {:?}",
        p.quest_gain_total_w
    );
    assert_eq!(p.quest_tree_points_used, Some(3), "tree_point cap is 3");
    assert_eq!(
        p.tree_points,
        Some(1),
        "only 1 remaining tree_point granted"
    );
    assert_eq!(
        p.has_insight,
        Some(true),
        "insight granted at Nascent Soul+"
    );
    assert!(
        db.items_by_owner("p1").len() > items_before,
        "above_cap_item must spawn an item owned by player"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}
