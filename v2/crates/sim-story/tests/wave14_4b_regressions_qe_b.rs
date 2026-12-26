//! Wave 14 Lane 4B P2 + P3 regression tests — Quests & Evergreen
//! (`RC4B-P2-02`, `P2-03`, `P2-04`, `P2-05`, `P2-09`, `P2-11`, `P2-12`, `P2-13`,
//! `P2-18`, `P2-19`, `P2-20`, `P3-02`, `P3-03`, `P3-04`, `P3-05`).

use serde_json::{Value, json};
use sim_core::{EventId, IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, RegionId, SectId};
use sim_data::{
    EventFlagRecord, EventRecord, FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord,
    PlaceRecord, ProvinceRecord, QuestRecord, RegionRecord, SectRecord, ThienPhuRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::evergreen::{
    CLAIM_OWNER as EVERGREEN_CLAIM_OWNER, record_defense_bounty_completed, tick_s8_evergreen,
};
use sim_story::quests::generator::offer_to_fields;
use sim_story::quests::stages::{on_greet_npc, on_item_crafted, submit_deliver};
use sim_story::quests::{
    QuestAction, QuestOffer, QuestOfferParams, QuestStageMeta, QuestTemplate, abandon_quest,
    accept_quest, advance_quest_stage, ask_work, check_quest_deadlines, deliver_quest,
    execute_quest_action, generate_offer, list_rumor_leads, refresh_place_board,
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

struct MiniWorld {
    db: WorldDb,
    p1: PersonId,
    p2: PersonId,
    p3: PersonId,
    l1: PlaceId,
}

fn make_mini_world() -> Res<MiniWorld> {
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
    for (id, key, name, kind, danger) in [
        (l1, "l1", "Thanh Vân Thành", "town", 1.0),
        (l2, "l2", "Bạch Hạc Trấn", "market", 2.0),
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
                danger: Some(danger),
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
    for (pid, name, is_pl, realm, att) in [
        (p1, "Lâm Phàm", true, 1, 0),
        (p2, "Trần Chấp Sự", false, 2, 20),
        (p3, "Lý Đệ Tử", false, 1, 15),
    ] {
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: name.to_owned(),
                alive: true,
                is_player: is_pl,
                age: 24.0,
                realm_index: realm,
                stage: 1,
                sect_id: Some("s1".to_owned()),
                location_id: Some("l1".to_owned()),
                attitude: Some(json!(att)),
                ..PersonRecord::default()
            },
        );
    }
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 2_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 500.0);
    db.ledger.seed_balance(&Holder::Sect(s1), 30_000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 50_000.0);
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &sects);
    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1200));
    clk.insert("season_i".to_owned(), json!(0));
    clk.insert("season".to_owned(), json!(4800));
    db.world.w_clock = Some(clk);
    Ok(MiniWorld { db, p1, p2, p3, l1 })
}

fn mk_st(kind: &str) -> QuestStageMeta {
    QuestStageMeta {
        kind: kind.to_owned(),
        ..QuestStageMeta::default()
    }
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
    realm: i64,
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
            applicant_realm: realm,
            seed: 200 + idx as u64,
            abs_season,
            offer_idx: idx,
            exclude_template_ids: &[],
            spent_pairs: &[],
        },
    )
    .must("generate offer")
}

fn insert_offered(db: &mut WorldDb, offer: &QuestOffer, offered_s: i64, exp_s: i64) {
    let mut f = offer_to_fields(offer);
    f.insert("player_id".to_owned(), json!("p1"));
    f.insert("status".to_owned(), json!("offered"));
    f.insert("offered_season".to_owned(), json!(offered_s));
    f.insert("offer_expires_season".to_owned(), json!(exp_s));
    db.quests.insert(
        offer.id.clone(),
        QuestRecord {
            id: offer.id.clone(),
            fields: f,
        },
    );
}

fn force_cycle(db: &mut WorldDb, entry: Value) {
    db.world
        .w_world_ledgers
        .get_or_insert_with(OrdMap::new)
        .insert("forced_cycles".to_owned(), Value::Array(vec![entry]));
}

fn q_str<'a>(db: &'a WorldDb, qid: &str, key: &str) -> Option<&'a str> {
    db.quests
        .get(&qid.to_owned())
        .and_then(|q| q.fields.get(key))
        .and_then(Value::as_str)
}

fn att_of(db: &WorldDb, pid: PersonId) -> i64 {
    db.people
        .get(pid)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0)
}

#[test]
fn rc4b_p2_02_p2_03_p2_04_deliver_budget_formula_c_and_offered_lifecycle() -> Res {
    let mut w = make_mini_world()?;
    // P2-02: `linh_thach` deliver charges `min(deliver_max, floor(deliver_share * B))`.
    let mut st_lt = mk_st("deliver");
    st_lt.item_class = "linh_thach".to_owned();
    st_lt.deliver_share = Some(0.50);
    let t_lt = make_tpl("qt_deliver_lt", "ordinary", "board", vec![st_lt]);
    let o_lt = gen_one(&w.db, &t_lt, "board", 1, 4800, 0)?;
    assert!(o_lt.budget_b >= 120.0);
    let expected = (0.50 * o_lt.budget_b).floor();
    assert_eq!(o_lt.stages[0].deliver_price, Some(expected));
    assert!(accept_quest(&mut w.db, w.p1, &o_lt, 4800).ok);
    let bal0 = w.db.ledger.balance(&Holder::Player);
    assert!(submit_deliver(&mut w.db, w.p1, &o_lt.id, None).ok);
    assert!((bal0 - w.db.ledger.balance(&Holder::Player) - expected).abs() < 1e-6);

    // P2-03: Formula C clamps errand to 12 and re-anchors deadline at acceptance season.
    let (mut s1, mut s2, mut s3) = (mk_st("reach"), mk_st("craft"), mk_st("visit"));
    (s1.window, s2.window, s3.window) = (Some(6), Some(4), Some(2));
    let t_dl = make_tpl("qt_dl_cap", "errand", "board", vec![s1, s2, s3]);
    let o_dl = gen_one(&w.db, &t_dl, "board", 1, 4800, 1)?;
    assert_eq!((o_dl.deadline_span, o_dl.deadline_season), (12, 4812));
    assert!(accept_quest(&mut w.db, w.p1, &o_dl, 4803).ok);
    let dl_acc =
        w.db.quests
            .get(&o_dl.id)
            .and_then(|q| q.fields.get("deadline_season"))
            .and_then(Value::as_i64);
    assert_eq!(dl_acc, Some(4815));

    // P2-04: decline `"offered"` via `abandon_quest` (8-season CD, 0 att) & expire stale offers.
    let t_off = make_tpl("qt_direct_offer", "errand", "person", vec![mk_st("visit")]);
    let att0 = att_of(&w.db, w.p2);
    let o1 = gen_one(&w.db, &t_off, "person", 1, 4800, 2)?;
    insert_offered(&mut w.db, &o1, 4800, 4804);
    let dec = abandon_quest(&mut w.db, w.p1, &o1.id);
    assert!(dec.ok && dec.status == "declined" && att_of(&w.db, w.p2) == att0);
    let cd =
        w.db.world
            .extras
            .get("w_quest_meta")
            .and_then(|m| m.get("cd:p2:qt_direct_offer"))
            .and_then(Value::as_i64);
    assert_eq!(cd, Some(4808));
    let o2 = gen_one(&w.db, &t_off, "person", 1, 4800, 3)?;
    insert_offered(&mut w.db, &o2, 4800, 4804);
    let rep = check_quest_deadlines(&mut w.db, 4804);
    assert!(rep.expired_ids.contains(&o2.id) && q_str(&w.db, &o2.id, "status") == Some("expired"));
    assert!(w.db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc4b_p2_05_p2_11_p2_12_p2_13_quests_p2_sweep() -> Res {
    let mut w = make_mini_world()?;
    // P2-05: `on_greet_npc` ignores quest-level `target_id` on place-only `"visit"` stage.
    let (mut sv, mut sd) = (mk_st("visit"), mk_st("defeat"));
    sv.place_slot = "target_place".to_owned();
    sd.target_slot = "target_person".to_owned();
    let t_v = make_tpl(
        "qt_place_visit_then_defeat",
        "ordinary",
        "board",
        vec![sv, sd],
    );
    let mut o_v = gen_one(&w.db, &t_v, "board", 1, 4800, 0)?;
    o_v.target_id = "p3".to_owned();
    o_v.stages[0].target_id.clear();
    o_v.stages[0].place_id = "l2".to_owned();
    assert!(accept_quest(&mut w.db, w.p1, &o_v, 4800).ok);
    assert!(on_greet_npc(&mut w.db, w.p1, w.p3).is_empty());

    // P2-11 + RC15-4B-P2-10 (`quest_board.gd:440-476`): `rumor_leads` emits regional major-quest
    // contact leads (never mixing generic `db.events` news like `e1`).
    w.db.upsert_event(
        EventId::from_u32(1).must("e1")?,
        EventRecord {
            id: "e1".to_owned(),
            year: 1200,
            season: 0,
            text: "Rumor in reg1".to_owned(),
            places: vec![Value::String("l2".to_owned())],
            ..EventRecord::default()
        },
    );
    let _ = refresh_place_board(&mut w.db, "l1", &[], 1, 7, 4800, 1);
    let leads = list_rumor_leads(&w.db, "l1");
    assert!(
        leads.iter().any(
            |l| l.get("kind").and_then(Value::as_str) == Some("major_rumor_lead")
                && l.get("contact_npc_id")
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty())
        ),
        "major_rumor_lead contact lead expected, got {leads:?}"
    );
    assert!(
        leads
            .iter()
            .all(|l| l.get("event_id").and_then(Value::as_str) != Some("e1"))
    );

    // P2-12: `ask_work` offer counter scoped per `{actor_id}|{abs_season}`.
    let dir = std::path::PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let gd = GameData::load(&FsAssetSource::new(dir, None)).must("gd")?;
    for s in 1..=3 {
        assert!(ask_work(&mut w.db, &gd, w.p1, w.p2, s, 4800).is_some());
    }
    assert!(ask_work(&mut w.db, &gd, w.p1, w.p2, 4, 4800).is_none());
    assert!(ask_work(&mut w.db, &gd, w.p3, w.p2, 5, 4800).is_some());

    // P2-13: `grant_insight` realm 3 only; `grant_above_cap_item` `"legendary"` only.
    w.db.quests.clear();
    w.db.people.get_mut(w.p1).must("p1")?.realm_index = 4;
    w.db.people.get_mut(w.p1).must("p1")?.has_insight = Some(false);
    let items_before = w.db.items_by_owner("p1").len();
    for (idx, (tid, rare)) in [
        ("qt_ins_r4", json!({ "type": "insight" })),
        (
            "qt_ac_major",
            json!({ "type": "above_cap_item", "item_class": "artifact", "name": "Blocked" }),
        ),
    ]
    .into_iter()
    .enumerate()
    {
        let mut t = make_tpl(tid, "major", "person", vec![mk_st("visit")]);
        t.has_rare_reward = true;
        t.rare_reward = Some(rare);
        let o = gen_one(&w.db, &t, "person", 4, 4800, idx as i64)?;
        assert!(accept_quest(&mut w.db, w.p1, &o, 4800).ok);
        assert!(advance_quest_stage(&mut w.db, w.p1, &o.id).ok);
        assert!(deliver_quest(&mut w.db, w.p1, &o.id, 4800).ok);
    }
    assert_eq!(w.db.people.get(w.p1).must("p1")?.has_insight, Some(false));
    assert_eq!(w.db.items_by_owner("p1").len(), items_before);
    Ok(())
}

#[test]
fn rc4b_p3_02_p3_03_p3_04_p3_05_quests_p3_sweep() -> Res {
    let mut w = make_mini_world()?;
    // P3-02: overdue craft & stage advance rejected.
    let mut sc = mk_st("craft");
    sc.item_class = "pill".to_owned();
    let t_craft = make_tpl("qt_craft_overdue", "errand", "board", vec![sc]);
    let mut o_exp = gen_one(&w.db, &t_craft, "board", 1, 4800, 0)?;
    (o_exp.deadline_span, o_exp.deadline_season) = (2, 4802);
    assert!(accept_quest(&mut w.db, w.p1, &o_exp, 4800).ok);
    if let Some(clk) = w.db.world.w_clock.as_mut() {
        clk.insert("season".to_owned(), json!(4802));
    }
    let iid = ItemId::from_raw(w.db.alloc_id("items")).must("iid")?;
    w.db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some("p1".to_owned()),
            kind: Some("pill".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    assert!(on_item_crafted(&mut w.db, w.p1, iid, 4802).is_empty());
    assert!(
        w.db.items
            .get(iid)
            .is_some_and(|i| !i.extras.contains_key("quest_craft_claimed_by"))
    );
    assert_eq!(
        advance_quest_stage(&mut w.db, w.p1, &o_exp.id).reason,
        "quest_expired"
    );

    // P3-03: `"legendary"` downgrades to `"major"` below realm 2.
    let t_leg = make_tpl("qt_leg_low", "legendary", "person", vec![mk_st("visit")]);
    let downgraded = gen_one(&w.db, &t_leg, "person", 1, 4802, 1)?;
    assert_eq!(downgraded.kind, "major");

    // P3-04: realm 4 reach targets next stage and skips at max stage 3.
    let t_reach = make_tpl("qt_reach_r4", "ordinary", "person", vec![mk_st("reach")]);
    w.db.people.get_mut(w.p1).must("p1")?.realm_index = 4;
    w.db.people.get_mut(w.p1).must("p1")?.stage = 1;
    let r_off = gen_one(&w.db, &t_reach, "person", 4, 4802, 2)?;
    assert_eq!(
        (r_off.stages[0].target_realm, r_off.stages[0].target_stage),
        (Some(4), 2)
    );
    w.db.people.get_mut(w.p1).must("p1")?.stage = 3;
    assert!(gen_one(&w.db, &t_reach, "person", 4, 4802, 3).is_err());

    // P3-05: expired direct offer marked `"expired"` on rejected accept; hostile issuer refused.
    insert_offered(&mut w.db, &downgraded, 4797, 4801);
    let rej = execute_quest_action(
        &mut w.db,
        w.p1,
        &QuestAction::Accept {
            place_id: "l1".to_owned(),
            quest_id: downgraded.id.clone(),
        },
        4802,
    );
    assert!(!rej.ok && rej.reason == "quest_expired");
    assert_eq!(q_str(&w.db, &downgraded.id, "status"), Some("expired"));
    w.db.people.get_mut(w.p2).must("p2")?.attitude = Some(json!(-45));
    let mut direct = downgraded;
    direct.id = "q_hostile_issuer".to_owned();
    direct.deadline_season = 4820;
    assert_eq!(
        accept_quest(&mut w.db, w.p1, &direct, 4802).reason,
        "issuer_hostile"
    );
    Ok(())
}

fn seed_evergreen_r2(db: &mut WorldDb) -> Res<(ProvinceId, SectId, PlaceId, PlaceId)> {
    let (r2, v2, s2, s3) = (
        RegionId::from_u32(2).must("r2")?,
        ProvinceId::from_u32(2).must("v2")?,
        SectId::from_u32(2).must("s2")?,
        SectId::from_u32(3).must("s3")?,
    );
    let (l_hid, l_closed) = (
        PlaceId::from_u32(3).must("l3")?,
        PlaceId::from_u32(4).must("l4")?,
    );
    db.regions.insert_with_id(
        r2,
        RegionRecord {
            id: "r2".to_owned(),
            name: "Tây Mạc".to_owned(),
            holder: Some(json!("s2")),
            ..RegionRecord::default()
        },
    );
    db.provinces.insert_with_id(
        v2,
        ProvinceRecord {
            id: "v2".to_owned(),
            name: "Tây Mạc Phủ".to_owned(),
            region_id: "r2".to_owned(),
            places: vec!["l3".to_owned(), "l4".to_owned()],
            ..ProvinceRecord::default()
        },
    );
    db.sects.insert_with_id(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            name: "Huyết Ma Tông".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("ma".to_owned()),
            region_id: Some("r2".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert_with_id(
        s3,
        SectRecord {
            id: "s3".to_owned(),
            name: "Tiểu Phái Bất An".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("minor".to_owned()),
            region_id: Some("r2".to_owned()),
            lord_id: Some("s2".to_owned()),
            loyalty: Some(30.0),
            loyalty_state: Some(json!("restless")),
            ..SectRecord::default()
        },
    );
    for (id, key, name, hidden, open, danger) in [
        (l_hid, "l3", "Hidden Cavern", true, true, 3.0),
        (l_closed, "l4", "Sealed Ruins", false, false, 2.0),
    ] {
        db.upsert_place(
            id,
            PlaceRecord {
                id: key.to_owned(),
                name: name.to_owned(),
                kind: Some("secret_realm".to_owned()),
                region_id: Some("r2".to_owned()),
                hidden: Some(hidden),
                open: Some(json!(open)),
                danger: Some(danger),
                ..PlaceRecord::default()
            },
        );
    }
    Ok((v2, s3, l_hid, l_closed))
}

#[test]
fn rc4b_p2_09_p2_18_p2_19_p2_20_evergreen_p2_sweep() -> Res {
    let mut w = make_mini_world()?;
    let (v2, s3, l_hid, l_closed) = seed_evergreen_r2(&mut w.db)?;
    let mut claims = ActorClaims::new();
    let mut ctx = TickCtx {
        year: 1200,
        season: 0,
        abs_season: 4800,
        seed: 88,
        player_id: Some(w.p1),
        observer_only: false,
        news: Vec::new(),
    };

    // P2-18 + P2-09: scored crisis selects `r2`, lasts 8 seasons, updates province hazard,
    // keeps base `pl.danger` clean, applies `-4.0` loyalty penalty, preserves max `beast_tide_active`.
    force_cycle(&mut w.db, json!({ "cycle_id": "beast_tide" }));
    let _ = tick_s8_evergreen(&mut w.db, &mut claims, &mut ctx);
    assert!(
        w.db.provinces
            .get(v2)
            .and_then(|v| v.extras.get("beast_tide_hazard"))
            .is_some()
    );
    assert_eq!(w.db.places.get(l_hid).must("l3")?.danger, Some(3.0));
    assert_eq!(w.db.places.get(w.l1).must("l1")?.danger, Some(1.0));
    assert!((w.db.sects.get(s3).must("s3")?.loyalty.unwrap_or(0.0) - 26.0).abs() < 1e-6);
    assert_eq!(
        w.db.event_store
            .get_flag("flag:world|evergreen_beast_tide_region_r2")
            .and_then(|f| f.expires_season),
        Some(4808)
    );

    w.db.event_store.set_flag(EventFlagRecord {
        id: "flag:world|beast_tide_active".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "beast_tide_active".to_owned(),
        value: Value::Bool(true),
        expires_season: Some(4820),
        ..EventFlagRecord::default()
    });
    force_cycle(
        &mut w.db,
        json!({ "cycle_id": "beast_tide", "region_id": "r1" }),
    );
    let _ = tick_s8_evergreen(&mut w.db, &mut claims, &mut ctx);
    assert_eq!(
        w.db.event_store
            .get_flag("flag:world|beast_tide_active")
            .and_then(|f| f.expires_season),
        Some(4820)
    );
    assert!(record_defense_bounty_completed(&mut w.db, "r2", 4800));
    let def_r2 =
        w.db.event_store
            .get_flag("flag:world|evergreen_defense_quest_region_r2")
            .must("r2 defense flag")?;
    assert_eq!(
        (
            def_r2.expires_season,
            def_r2.value.get("expires_season").and_then(Value::as_i64),
        ),
        (Some(4807), Some(4807))
    );

    // P2-09: concurrent `sect_tournament` preserves existing `tournament_participants`.
    {
        let ledgers = w.db.world.w_world_ledgers.get_or_insert_with(OrdMap::new);
        ledgers.insert("open_tournament".to_owned(), Value::Bool(true));
        ledgers.insert("tournament_participants".to_owned(), json!(["p1"]));
        ledgers.insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "sect_tournament" }]),
        );
    }
    let _ = tick_s8_evergreen(&mut w.db, &mut claims, &mut ctx);
    let parts =
        w.db.world
            .w_world_ledgers
            .as_ref()
            .and_then(|l| l.get("tournament_participants"))
            .and_then(Value::as_array)
            .must("tournament_participants")?;
    assert!(parts.iter().any(|v| v.as_str() == Some("p1")));

    // P2-20: `secret_realm` skips hidden/closed places and sets `evergreen_secret_realm_active`.
    force_cycle(&mut w.db, json!({ "cycle_id": "secret_realm" }));
    let _ = tick_s8_evergreen(&mut w.db, &mut claims, &mut ctx);
    assert!(
        w.db.places
            .get(l_hid)
            .and_then(|p| p.extras.get("secret_realm_open"))
            .is_none()
    );
    assert!(
        w.db.places
            .get(l_closed)
            .and_then(|p| p.extras.get("secret_realm_open"))
            .is_none()
    );
    assert!(
        w.db.event_store
            .get_flag("flag:world|evergreen_secret_realm_active")
            .is_some()
    );
    assert!(
        w.db.event_store
            .get_flag("flag:world|secret_realm_open")
            .is_some()
    );

    // P2-19: `prodigy_wave` talent scoring, stage/+25 rep promotion, 8-season synced claims.
    let (p_genius, p_dull) = (
        PersonId::from_u32(4).must("p4")?,
        PersonId::from_u32(5).must("p5")?,
    );
    for (pid, name, rl, st, stat) in [
        (p_genius, "Thiên Kiêu", 2, 1, 95.0),
        (p_dull, "Phàm Nhân", 0, 0, 10.0),
    ] {
        w.db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: name.to_owned(),
                alive: true,
                age: 20.0,
                realm_index: rl,
                stage: st,
                location_id: Some("l1".to_owned()),
                thien_phu: Some(ThienPhuRecord {
                    khi_van: stat,
                    can_cot: stat,
                    ..ThienPhuRecord::default()
                }),
                ..PersonRecord::default()
            },
        );
    }
    force_cycle(&mut w.db, json!({ "cycle_id": "prodigy_wave" }));
    let pw = tick_s8_evergreen(&mut w.db, &mut claims, &mut ctx);
    assert_eq!(pw.promoted_prodigies.first().copied(), Some(p_genius));
    let pg = w.db.people.get(p_genius).must("p_genius")?;
    assert_eq!(pg.stage, 2);
    assert_eq!(
        pg.extras.get("reputation").and_then(Value::as_f64),
        Some(25.0)
    );
    assert!(
        claims.is_claimed(p_genius, None)
            && !claims.is_claimed(p_genius, Some(EVERGREEN_CLAIM_OWNER))
    );
    let p_claim =
        w.db.world
            .w_npc_arcs
            .as_ref()
            .and_then(|m| m.get("actor_claims"))
            .and_then(|c| c.get("p4"))
            .must("w_npc_arcs actor_claims[p4]")?;
    assert_eq!(
        (
            p_claim.get("owner").and_then(Value::as_str),
            p_claim.get("ref_id").and_then(Value::as_str),
            p_claim.get("until_season").and_then(Value::as_i64),
        ),
        (Some("evergreen"), Some("evergreen"), Some(4808))
    );
    assert_eq!(
        w.db.event_store
            .get_flag("flag:world|evergreen_prodigy_wave_active")
            .and_then(|f| f.expires_season),
        Some(4808)
    );

    ctx.abs_season = 4808;
    ctx.year = 1202;
    let _ = tick_s8_evergreen(&mut w.db, &mut claims, &mut ctx);
    assert!(!claims.is_claimed(p_genius, None));
    let cleared_db =
        w.db.world
            .w_npc_arcs
            .as_ref()
            .and_then(|m| m.get("actor_claims"))
            .and_then(|c| c.get("p4"))
            .is_none();
    assert!(cleared_db && w.db.audit().is_ok() && w.db.ledger_gap().abs() < 1e-5);
    Ok(())
}
