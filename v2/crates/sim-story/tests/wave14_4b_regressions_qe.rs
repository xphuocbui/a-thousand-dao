//! Wave 14 Lane 4B mandatory P0 + P1 regression tests — Quests & Evergreen
//! (`RC4B-P0-01`, `RC4B-P1-01`, `RC4B-P1-02`, `RC4B-P1-03`, `RC4B-P1-04`, `RC4B-P1-09`, `RC4B-P1-13`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    EventFlagRecord, FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    ProvinceRecord, RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::evergreen::{
    CLAIM_OWNER as EVERGREEN_CLAIM_OWNER, OPEN_TOURNAMENT_META_KEY,
    resolve_player_tournament_challenge, tick_s8_evergreen,
};
use sim_story::quests::stages::{on_mission_tick_at, submit_deliver, trigger_stage_event};
use sim_story::quests::{
    QuestAction, QuestOffer, QuestOfferParams, QuestStageMeta, QuestTemplate, accept_quest,
    advance_quest_stage, check_quest_deadlines, execute_quest_action, generate_offer,
    reconcile_quest_orphaning, refresh_place_board, templates_from_game_data,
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

struct TestWorld {
    db: WorldDb,
    p1: PersonId,
    p2: PersonId,
    p3: PersonId,
    s1: SectId,
}

fn make_world() -> Res<TestWorld> {
    let mut db = WorldDb::new();
    let (r1, v1, s1) = (
        RegionId::from_u32(1).must("r1")?,
        ProvinceId::from_u32(1).must("v1")?,
        SectId::from_u32(1).must("s1")?,
    );
    let (l1, l2) = (
        PlaceId::from_u32(1).must("l1")?,
        PlaceId::from_u32(2).must("l2")?,
    );
    let (p1, p2, p3) = (
        PersonId::from_u32(1).must("p1")?,
        PersonId::from_u32(2).must("p2")?,
        PersonId::from_u32(3).must("p3")?,
    );
    db.regions.insert_with_id(
        r1,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Đông Hải".to_owned(),
            holder: Some(json!("s1")),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v1,
        ProvinceRecord {
            id: "v1".to_owned(),
            name: "Đông Hải Phủ".to_owned(),
            region_id: "r1".to_owned(),
            places: vec!["l1".to_owned(), "l2".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert_with_id(
        s1,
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
    for (id, key, name, kind) in [
        (l1, "l1", "Thanh Vân Thành", "town"),
        (l2, "l2", "Bạch Hạc Trấn", "market"),
    ] {
        db.upsert_place(
            id,
            PlaceRecord {
                id: key.to_owned(),
                name: name.to_owned(),
                kind: Some(kind.to_owned()),
                place_type: Some(kind.to_owned()),
                region_id: Some("r1".to_owned()),
                holder: Some(json!("s1")),
                open: Some(json!(true)),
                hidden: Some(false),
                danger: Some(1.0),
                ..PlaceRecord::default()
            },
        );
    }
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: OrdMap::new(),
        },
    );
    for (pid, name, is_pl, realm, stage, att) in [
        (p1, "Lâm Phàm", true, 1, 1, 0),
        (p2, "Trần Chấp Sự", false, 2, 2, 20),
        (p3, "Lý Đệ Tử", false, 1, 1, 15),
    ] {
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: name.to_owned(),
                alive: true,
                is_player: is_pl,
                age: 26.0,
                realm_index: realm,
                stage,
                sect_id: Some("s1".to_owned()),
                location_id: Some("l1".to_owned()),
                attitude: Some(json!(att)),
                ..PersonRecord::default()
            },
        );
    }
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 1_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 2_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 500.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 40_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 80_000.0);
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &sects);
    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1200));
    clk.insert("season_i".to_owned(), json!(0));
    clk.insert("season".to_owned(), json!(4800));
    db.world.w_clock = Some(clk);
    Ok(TestWorld { db, p1, p2, p3, s1 })
}

fn make_tpl(id: &str, kind: &str, offer_kind: &str, stages: Vec<QuestStageMeta>) -> QuestTemplate {
    let stage_kinds = stages.iter().map(|s| s.kind.clone()).collect();
    QuestTemplate {
        id: id.to_owned(),
        kind: kind.to_owned(),
        title: id.to_owned(),
        realm_min: 0,
        realm_max: 4,
        weight: 1.0,
        offer_kinds: vec![offer_kind.to_owned()],
        total_stages: stages.len().max(1) as u32,
        stage_kinds,
        stages,
        ..QuestTemplate::default()
    }
}

fn gen_one(
    db: &WorldDb,
    tpl: &QuestTemplate,
    source: &str,
    abs_season: i64,
    idx: i64,
) -> Res<QuestOffer> {
    generate_offer(
        db,
        &QuestOfferParams {
            templates: std::slice::from_ref(tpl),
            source,
            place_id: "l1",
            issuer_id: "p2",
            sect_id: "s1",
            applicant_realm: 1,
            seed: 100 + idx as u64,
            abs_season,
            offer_idx: idx,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("generate offer")
}

#[test]
fn rc4b_p0_01_submit_deliver_falls_through_to_deliver_quest_on_completed_stages() -> Res {
    let mut w = make_world()?;
    let tpl_visit = make_tpl(
        "qt_p0_01_visit",
        "errand",
        "board",
        vec![QuestStageMeta {
            kind: "mission".to_owned(),
            seasons: 1,
            ..QuestStageMeta::default()
        }],
    );
    let offer = gen_one(&w.db, &tpl_visit, "board", 4800, 0)?;
    assert!(accept_quest(&mut w.db, w.p1, &offer, 4800).ok);

    let adv = on_mission_tick_at(&mut w.db, w.p1, &offer.id, 4801);
    assert!(adv.ok && adv.stage == 1, "advance mission stage: {adv:?}");

    // `submit_deliver` MUST return `"stage_not_deliver"` when `cur >= total` on active quest.
    let stage_out = submit_deliver(&mut w.db, w.p1, &offer.id, None);
    assert!(!stage_out.ok && stage_out.reason == "stage_not_deliver");

    // Fallthrough `QuestAction::Deliver` completes the quest and pays conserved rewards.
    let del = execute_quest_action(
        &mut w.db,
        w.p1,
        &QuestAction::Deliver {
            quest_id: offer.id.clone(),
        },
        4800,
    );
    assert!(del.ok && del.status == "completed" && del.stones_paid > 0.0);

    // Completed quest strictly returns `"quest_already_complete"`.
    let after = submit_deliver(&mut w.db, w.p1, &offer.id, None);
    assert!(!after.ok && after.reason == "quest_already_complete");

    // Active `"deliver"` stage at `cur == 0` still succeeds via `submit_deliver`.
    let iid = ItemId::from_raw(w.db.alloc_id("items")).must("iid")?;
    w.db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("herb".to_owned()),
            qty: Some(1.0),
            value: Some(15.0),
            ..ItemRecord::default()
        },
    );
    let tpl_del = make_tpl(
        "qt_p0_01_deliver",
        "errand",
        "board",
        vec![QuestStageMeta {
            kind: "deliver".to_owned(),
            item_class: "herb".to_owned(),
            ..QuestStageMeta::default()
        }],
    );
    let offer_del = gen_one(&w.db, &tpl_del, "board", 4800, 1)?;
    assert!(accept_quest(&mut w.db, w.p1, &offer_del, 4800).ok);
    let sub = submit_deliver(&mut w.db, w.p1, &offer_del.id, None);
    assert!(
        sub.ok && sub.stage == 1,
        "active deliver stage failed: {sub:?}"
    );
    assert!(w.db.audit().is_ok() && w.db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc4b_p1_01_evergreen_defense_tag_unique_per_cycle_no_lockout() -> Res {
    let gd = load_gd()?;
    let mut w = make_world()?;
    let templates = templates_from_game_data(&gd);
    let mut claims = ActorClaims::new();

    let run_crisis =
        |w: &mut TestWorld, claims: &mut ActorClaims, cid: &str, abs_s: i64| -> Res<String> {
            w.db.world
                .w_world_ledgers
                .get_or_insert_with(OrdMap::new)
                .insert(
                    "forced_cycles".to_owned(),
                    json!([{ "cycle_id": cid, "region_id": "r1" }]),
                );
            if let Some(clk) = w.db.world.w_clock.as_mut() {
                clk.insert("season".to_owned(), json!(abs_s));
                clk.insert("year".to_owned(), json!(abs_s / 4));
                clk.insert("season_i".to_owned(), json!(abs_s % 4));
            }
            let mut ctx = TickCtx {
                year: (abs_s / 4) as i32,
                season: (abs_s % 4) as u32,
                abs_season: abs_s,
                seed: 42,
                player_id: Some(w.p1),
                observer_only: false,
                news: Vec::new(),
            };
            let _ = tick_s8_evergreen(&mut w.db, claims, &mut ctx);
            let board = refresh_place_board(&mut w.db, "l1", &templates, 1, 42, abs_s, 3);
            let def = board
                .iter()
                .find(|q| q.template_id == "evergreen_beast_tide_defense")
                .must("defense bounty must appear for fresh crisis")?
                .clone();
            let tag = def.fact_id.clone();
            assert!(accept_quest(&mut w.db, w.p1, &def, abs_s).ok);
            assert!(advance_quest_stage(&mut w.db, w.p1, &def.id).ok);
            assert!(on_mission_tick_at(&mut w.db, w.p1, &def.id, abs_s).ok);
            let del = execute_quest_action(
                &mut w.db,
                w.p1,
                &QuestAction::Deliver {
                    quest_id: def.id.clone(),
                },
                abs_s,
            );
            assert!(del.ok && del.status == "completed");
            let again = refresh_place_board(&mut w.db, "l1", &templates, 1, 42, abs_s + 1, 3);
            assert!(
                again
                    .iter()
                    .all(|q| q.template_id != "evergreen_beast_tide_defense")
            );
            Ok(tag)
        };

    let tag1 = run_crisis(&mut w, &mut claims, "beast_tide", 4800)?;
    let tag2 = run_crisis(&mut w, &mut claims, "beast_tide", 4812)?;
    let tag3 = run_crisis(&mut w, &mut claims, "demonic_incursion", 4824)?;
    assert_ne!(tag1, tag2);
    assert_ne!(tag2, tag3);
    assert!(tag1.starts_with("evergreen_defense_beast_tide_r1_"));
    assert!(tag2.starts_with("evergreen_defense_beast_tide_r1_"));
    assert!(tag3.starts_with("evergreen_defense_demonic_incursion_r1_"));
    assert!(w.db.audit().is_ok() && w.db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc4b_p1_02_quest_board_fallback_never_leaks_major_or_legendary() -> Res {
    let w = make_world()?;
    let mission_st = || {
        vec![QuestStageMeta {
            kind: "mission".to_owned(),
            seasons: 1,
            ..QuestStageMeta::default()
        }]
    };
    let mut t_err = make_tpl("qt_errand_spent", "errand", "board", mission_st());
    t_err.place_kinds = vec!["nonexistent_place_kind".to_owned()];
    let mut t_maj = make_tpl("qt_major_secret", "major", "person", mission_st());
    t_maj.offer_kinds.push("board".to_owned());
    let t_leg = make_tpl("qt_legendary_secret", "legendary", "person", mission_st());
    let spent = vec![
        "qt_errand_spent|l1".to_owned(),
        "qt_errand_spent|l2".to_owned(),
    ];
    let res = generate_offer(
        &w.db,
        &QuestOfferParams {
            templates: &[t_err, t_maj, t_leg],
            source: "board",
            place_id: "l1",
            issuer_id: "",
            sect_id: "s1",
            applicant_realm: 3,
            seed: 7,
            abs_season: 4800,
            offer_idx: 0,
            exclude_template_ids: &[],
            spent_pairs: &spent,
        },
    );
    assert!(
        res.is_none(),
        "board fallback must not leak major/legendary: {res:?}"
    );
    Ok(())
}

#[test]
fn rc4b_p1_03_evergreen_defense_bounty_uses_formula_a_and_crisis_kind() -> Res {
    let mut w = make_world()?;
    // (a) Luyện Khí (`realm = 0`) Beast Tide.
    w.db.event_store.set_flag(EventFlagRecord {
        id: "flag:world|evergreen_defense_quest_region_r1".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "evergreen_defense_quest_region_r1".to_owned(),
        value: json!({
            "tag": "evergreen_defense_beast_tide_r1_1",
            "kind": "beast_tide",
            "region_id": "r1",
            "expires_season": 4803,
        }),
        expires_season: Some(4803),
        ..EventFlagRecord::default()
    });
    let b0 = refresh_place_board(&mut w.db, "l1", &[], 0, 11, 4800, 3);
    let def0 = b0
        .iter()
        .find(|q| q.template_id == "evergreen_beast_tide_defense")
        .must("realm 0 beast tide bounty")?;
    assert_eq!(def0.kind, "ordinary");
    assert!(def0.reward_stones > 0.0 && def0.reward_stones <= 24.0);
    assert_eq!(def0.deadline_season, 4803);
    assert!(def0.title.contains("Beast Tide"));

    // (b) Hóa Thần (`realm = 4`) Demonic Incursion.
    w.db.event_store.set_flag(EventFlagRecord {
        id: "flag:world|evergreen_defense_quest_region_r1".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "evergreen_defense_quest_region_r1".to_owned(),
        value: json!({
            "tag": "evergreen_defense_demonic_incursion_r1_2",
            "kind": "demonic_incursion",
            "region_id": "r1",
            "expires_season": 4804,
        }),
        expires_season: Some(4804),
        ..EventFlagRecord::default()
    });
    let b4 = refresh_place_board(&mut w.db, "l2", &[], 4, 12, 4800, 3);
    let def4 = b4
        .iter()
        .find(|q| q.template_id == "evergreen_beast_tide_defense")
        .must("realm 4 demonic incursion bounty")?;
    assert!(def4.reward_stones >= 12_000.0);
    assert_eq!(def4.deadline_season, 4804);
    assert!(def4.title.contains("Demonic Incursion") && !def4.title.contains("Beast Tide"));
    Ok(())
}

#[test]
fn rc4b_p1_04_orphaned_quest_reconciles_on_death_and_caps_rewards() -> Res {
    let mut w = make_world()?;
    let mut tpl_rare = make_tpl(
        "qt_orphan_rare",
        "major",
        "person",
        vec![QuestStageMeta {
            kind: "visit".to_owned(),
            ..QuestStageMeta::default()
        }],
    );
    tpl_rare.has_rare_reward = true;
    tpl_rare.rare_reward = Some(json!({
        "type": "quest_boon",
        "title": "Forbidden Boon",
        "mods": [{ "stat": "attack_pct", "value": 8.0 }]
    }));
    let mut offer = gen_one(&w.db, &tpl_rare, "person", 4800, 0)?;
    offer.reward_stones = 100.0;
    assert!(accept_quest(&mut w.db, w.p1, &offer, 4800).ok);
    assert!(advance_quest_stage(&mut w.db, w.p1, &offer.id).ok);

    let mut dead_p2 = w.db.people.get(w.p2).must("p2")?.clone();
    dead_p2.alive = false;
    w.db.upsert_person(w.p2, dead_p2);
    let _ = check_quest_deadlines(&mut w.db, 4801);
    assert_eq!(
        w.db.quests
            .get(&offer.id)
            .and_then(|q| q.fields.get("status"))
            .and_then(Value::as_str),
        Some("orphaned")
    );
    let del = execute_quest_action(
        &mut w.db,
        w.p1,
        &QuestAction::Deliver {
            quest_id: offer.id.clone(),
        },
        4801,
    );
    assert!(del.ok && del.status == "completed");
    assert!((del.stones_paid - 50.0).abs() < 1e-6);
    assert!(del.tu_vi_gained.abs() < 1e-9);
    assert!(w.db.people.get(w.p1).must("p1")?.quest_boons.is_none());

    // `if_target_lost`: `"skip"` auto-advances stage, `"drop"` drops penalty-free, `"orphan"` orphans.
    let mut alive_p2 = w.db.people.get(w.p2).must("p2")?.clone();
    alive_p2.alive = true;
    w.db.upsert_person(w.p2, alive_p2);
    let att_before =
        w.db.people
            .get(w.p2)
            .and_then(|p| p.attitude.as_ref())
            .and_then(Value::as_i64)
            .unwrap_or(0);
    let defeat_st = |policy: &str| QuestStageMeta {
        kind: "defeat".to_owned(),
        target_slot: "target_person".to_owned(),
        if_target_lost: policy.to_owned(),
        ..QuestStageMeta::default()
    };
    let t_skip = make_tpl(
        "qt_target_skip",
        "ordinary",
        "person",
        vec![
            defeat_st("skip"),
            QuestStageMeta {
                kind: "visit".to_owned(),
                ..QuestStageMeta::default()
            },
        ],
    );
    let t_drop = make_tpl(
        "qt_target_drop",
        "ordinary",
        "person",
        vec![defeat_st("drop")],
    );
    let t_orph = make_tpl(
        "qt_target_orph",
        "ordinary",
        "person",
        vec![
            QuestStageMeta {
                kind: "visit".to_owned(),
                ..QuestStageMeta::default()
            },
            defeat_st("orphan"),
        ],
    );
    let o_skip = gen_one(&w.db, &t_skip, "person", 4801, 1)?;
    let o_drop = gen_one(&w.db, &t_drop, "person", 4801, 2)?;
    let o_orph = gen_one(&w.db, &t_orph, "person", 4801, 3)?;
    assert!(accept_quest(&mut w.db, w.p1, &o_skip, 4801).ok);
    assert!(accept_quest(&mut w.db, w.p1, &o_drop, 4801).ok);
    assert!(accept_quest(&mut w.db, w.p1, &o_orph, 4801).ok);

    let mut dead_p3 = w.db.people.get(w.p3).must("p3")?.clone();
    dead_p3.alive = false;
    w.db.upsert_person(w.p3, dead_p3);
    let rep = reconcile_quest_orphaning(&mut w.db, 4802);
    assert!(rep.skipped_stage_ids.contains(&o_skip.id));
    assert_eq!(
        w.db.quests
            .get(&o_skip.id)
            .and_then(|q| q.fields.get("stage"))
            .and_then(Value::as_u64),
        Some(1)
    );
    assert!(rep.dropped_ids.contains(&o_drop.id));
    assert!(rep.orphaned_ids.contains(&o_orph.id));
    assert_eq!(
        w.db.people
            .get(w.p2)
            .and_then(|p| p.attitude.as_ref())
            .and_then(Value::as_i64)
            .unwrap_or(0),
        att_before
    );
    assert!(
        w.db.world
            .extras
            .get("w_quest_meta")
            .and_then(|m| m.get("cd:p2:qt_target_drop"))
            .is_none()
    );
    assert!(w.db.audit().is_ok() && w.db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc4b_p1_09_trigger_stage_event_refuses_when_pending_event_active() -> Res {
    let mut w = make_world()?;
    let tpl_ev = make_tpl(
        "qt_stage_ev",
        "errand",
        "board",
        vec![QuestStageMeta {
            kind: "event".to_owned(),
            title: "Encounter".to_owned(),
            ..QuestStageMeta::default()
        }],
    );
    let offer = gen_one(&w.db, &tpl_ev, "board", 4800, 0)?;
    assert!(accept_quest(&mut w.db, w.p1, &offer, 4800).ok);

    let mut active_ev = OrdMap::new();
    active_ev.insert("template_id".to_owned(), json!("story_tribulation_01"));
    active_ev.insert("title".to_owned(), json!("Heavenly Tribulation"));
    active_ev.insert(
        "event".to_owned(),
        json!({ "template_id": "story_tribulation_01", "title": "Heavenly Tribulation" }),
    );
    w.db.world
        .extras
        .insert("pending_event".to_owned(), active_ev);

    let out = trigger_stage_event(&mut w.db, w.p1, &offer.id, 4800);
    assert!(!out.ok && out.reason == "event_waiting");
    assert_eq!(
        w.db.world
            .extras
            .get("pending_event")
            .and_then(|m| m.get("template_id"))
            .and_then(Value::as_str),
        Some("story_tribulation_01")
    );
    Ok(())
}

#[test]
fn rc4b_p1_13_evergreen_grand_auction_lots_and_tournament_challenge() -> Res {
    let mut w = make_world()?;
    let mut claims = ActorClaims::new();
    let mut ctx = TickCtx {
        year: 1200,
        season: 0,
        abs_season: 4800,
        seed: 77,
        player_id: Some(w.p1),
        observer_only: false,
        news: Vec::new(),
    };

    // (a) `grand_auction` injects real announced auction lot(s) (`evergreen_grand_lot`) into `db.auctions`.
    w.db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "grand_auction" }]),
        );
    let _ = tick_s8_evergreen(&mut w.db, &mut claims, &mut ctx);
    let grand_auc =
        w.db.auctions
            .iter()
            .map(|(_, a)| a)
            .find(|a| {
                a.status == "announced"
                    && a.lots.iter().any(|l| {
                        l.get("evergreen_grand_lot").and_then(Value::as_bool) == Some(true)
                    })
            })
            .must("grand_auction must inject announced evergreen_grand_lot")?;
    assert!(!grand_auc.lots.is_empty() && w.db.ledger_gap().abs() < 1e-5);

    // (b) `sect_tournament`: host/incumbent metadata, dual-synced claims, conserved prize settlement.
    w.db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "sect_tournament", "region_id": "r1" }]),
        );
    let _ = tick_s8_evergreen(&mut w.db, &mut claims, &mut ctx);
    let meta =
        w.db.world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get(OPEN_TOURNAMENT_META_KEY))
            .must("open_tournament_meta")?
            .clone();
    assert_eq!(meta.get("host_sect_id").and_then(Value::as_str), Some("s1"));
    assert_eq!(meta.get("incumbent_id").and_then(Value::as_str), Some("p2"));
    assert!(claims.is_claimed(w.p2, None) && !claims.is_claimed(w.p2, Some(EVERGREEN_CLAIM_OWNER)));
    let p2_claim =
        w.db.world
            .w_npc_arcs
            .as_ref()
            .and_then(|m| m.get("actor_claims"))
            .and_then(|c| c.get("p2"))
            .must("w_npc_arcs.actor_claims[p2]")?;
    assert_eq!(
        p2_claim.get("owner").and_then(Value::as_str),
        Some("evergreen")
    );
    assert_eq!(
        p2_claim.get("ref_id").and_then(Value::as_str),
        Some("evergreen")
    );

    let sect_before = w.db.ledger.balance(&Holder::Sect(w.s1));
    let player_before = w.db.ledger.balance(&Holder::Player);
    let outcome = resolve_player_tournament_challenge(&mut w.db, w.p1, true, 4801);
    assert!(outcome.ok && outcome.player_won && outcome.winner_id == "p1");
    assert!(outcome.prize_lt_gained > 0.0 && outcome.host_standing_delta > 0.0);
    assert!(outcome.host_contrib_gained > 0.0 && outcome.renown_gained == 35);
    assert!(!outcome.prize_relic_id.is_empty());
    assert!(
        (sect_before - w.db.ledger.balance(&Holder::Sect(w.s1)) - outcome.prize_lt_gained).abs()
            < 1e-6
    );
    assert!(
        (w.db.ledger.balance(&Holder::Player) - player_before - outcome.prize_lt_gained).abs()
            < 1e-6
    );
    assert!(w.db.ledger_gap().abs() < 1e-5 && w.db.audit().is_ok());
    assert!(!resolve_player_tournament_challenge(&mut w.db, w.p1, true, 4801).ok);
    Ok(())
}
