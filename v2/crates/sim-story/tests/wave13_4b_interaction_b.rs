//! Wave 13 Lane 4B mandatory regression tests — Interaction (`CS-4B-01`, `RC6-04-P0-06`,
//! `P0-09`, `P1-23..P1-28`, `P1-37`, `P1-42`, `P2-22`, `P2-24..P2-25`, `P3-09`, `P3-15`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    DataVal, FsAssetSource, GameData, InteractionVerbDef, ItemRecord, MarketRecord,
    NpcDialogueLinesDef, NpcInteractionsDef, PersonRecord, PlaceRecord, RegionRecord, SectRecord,
    TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::TemplateLibrary;
use sim_story::interaction::{
    InteractMeta, InteractionVerb, VerbExecReq, exec_verb_from_data, interact_npc,
    interact_npc_with_gd,
};
use sim_story::quests::{QuestOfferParams, accept_quest, generate_offer, templates_from_game_data};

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

fn make_interaction_world() -> Res<(
    WorldDb,
    PersonId,
    PersonId,
    PersonId,
    PersonId,
    PlaceId,
    PlaceId,
)> {
    let mut db = WorldDb::new();
    let r1 = RegionId::from_u32(1).must("r1")?;
    let s1 = SectId::from_u32(1).must("s1")?;
    let l1 = PlaceId::from_u32(1).must("l1")?;
    let l2 = PlaceId::from_u32(2).must("l2")?;
    let p1 = PersonId::from_u32(1).must("p1")?;
    let p2 = PersonId::from_u32(2).must("p2")?;
    let p3 = PersonId::from_u32(3).must("p3")?;
    let p4 = PersonId::from_u32(4).must("p4")?;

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
            name: "Thanh Vân Kiếm Phái".to_owned(),
            status: Some("active".to_owned()),
            kind: Some("great".to_owned()),
            alignment: Some("righteous".to_owned()),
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
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            open: Some(json!(true)),
            hidden: Some(false),
            ..PlaceRecord::default()
        },
    );
    db.upsert_place(
        l2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Động Phủ Thanh Tĩnh".to_owned(),
            kind: Some("cave".to_owned()),
            region_id: Some("r1".to_owned()),
            holder: Some(json!("s1")),
            open: Some(json!(true)),
            hidden: Some(false),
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
            gender: Some("male".to_owned()),
            alive: true,
            is_player: true,
            age: 26.0,
            realm_index: 2,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("noi_mon".to_owned()),
            location_id: Some("l1".to_owned()),
            home_id: Some("l2".to_owned()),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p2,
        PersonRecord {
            id: "p2".to_owned(),
            name: "Tô Uyển".to_owned(),
            gender: Some("female".to_owned()),
            alive: true,
            age: 25.0,
            realm_index: 2,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("noi_mon".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(50)),
            met_player: Some(true),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p3,
        PersonRecord {
            id: "p3".to_owned(),
            name: "Châu Trưởng Lão".to_owned(),
            gender: Some("male".to_owned()),
            alive: true,
            age: 60.0,
            realm_index: 2,
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("truong_lao".to_owned()),
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(45)),
            met_player: Some(true),
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        p4,
        PersonRecord {
            id: "p4".to_owned(),
            name: "Hàn Tán Tu".to_owned(),
            gender: Some("male".to_owned()),
            alive: true,
            age: 35.0,
            realm_index: 1,
            location_id: Some("l1".to_owned()),
            attitude: Some(json!(20)),
            met_player: Some(true),
            ..PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 10_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p4), 5_000.0);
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
    Ok((db, p1, p2, p3, p4, l1, l2))
}

#[test]
fn w13_4b_permanent_deed_flags_and_clan_invoke_4s() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_interaction_world()?;
    // 1. `threaten` sets `threatened_by` with permanent TTL `-1` (survives far future season ticks).
    db.people.get_mut(p1).must("p1")?.realm_index = 4;
    db.people.get_mut(p2).must("p2")?.realm_index = 0;
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(0));
    let _ = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "threaten",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 0,
            abs_season: 4800,
            locale: "en",
        },
    );
    let threatened_exp = db
        .event_store
        .get_flag("flag:p1|threatened_by_p2")
        .and_then(|f| f.expires_season);
    assert_eq!(
        threatened_exp,
        Some(-1),
        "deed flag threatened_by without TTL must persist permanently (-1)"
    );
    assert_eq!(
        db.people
            .get(p2)
            .and_then(|p| p.interaction_flags.as_ref())
            .and_then(|f| f.get("threatened_by"))
            .and_then(Value::as_bool),
        Some(true),
        "deed flag threatened_by must be stored permanently as true on NPC interaction_flags"
    );

    // 2. `invoke_clan` (`clan_invoke_bonus`) expires at `abs_season + 4`, not `+8`.
    db.people
        .get_mut(p1)
        .must("p1")?
        .traits
        .push(json!("clan_heir"));
    db.people.get_mut(p2).must("p2")?.realm_index = 4;
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(50));
    let inv = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "invoke_clan",
        &InteractMeta {
            param: None,
            year: 1200,
            season: 0,
            abs_season: 4800,
            locale: "en",
        },
    );
    assert!(
        inv.ok && inv.reason.is_empty(),
        "invoke_clan must accept: {inv:?}"
    );
    let clan_exp = db
        .people
        .get(p2)
        .and_then(|p| p.interaction_flags.as_ref())
        .and_then(|f| f.get("clan_invoked"))
        .and_then(Value::as_i64);
    assert_eq!(
        clan_exp,
        Some(4804),
        "clan_invoked must expire at abs_season + 4"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_trait_verb_works_without_global_cache() -> Res {
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_interaction_world()?;
    db.people
        .get_mut(p1)
        .must("p1")?
        .traits
        .push(json!("custom_isolated_trait_xyz"));
    // Construct standalone `NpcInteractionsDef` with `source_trait` + `side = "self"` NOT in any global cache.
    let mut interactions = NpcInteractionsDef::default();
    let mut eff_map = OrdMap::new();
    eff_map.insert("type".to_owned(), DataVal::Str("attitude_delta".to_owned()));
    eff_map.insert("amount".to_owned(), DataVal::Int(5));
    let _ = interactions.verbs.try_intern_unique(
        "custom_trait_ping".to_owned(),
        InteractionVerbDef {
            id: "custom_trait_ping".to_owned(),
            name: "Trait Ping".to_owned(),
            group: "social".to_owned(),
            source_trait: "custom_isolated_trait_xyz".to_owned(),
            side: "self".to_owned(),
            always_accept: true,
            accept_effects: vec![DataVal::Map(Box::new(eff_map))],
            ..InteractionVerbDef::default()
        },
        "test",
    );

    let dl = NpcDialogueLinesDef::default();
    let mut req = VerbExecReq {
        db: &mut db,
        interactions: &interactions,
        dialogue: &dl,
        actor_id: p1,
        npc_id: p2,
        verb_id: "custom_trait_ping",
        param: None,
        year: 1200,
        season: 0,
        abs_season: 4800,
        locale: "en",
    };
    let out = exec_verb_from_data(&mut req);
    assert!(
        out.ok,
        "trait verb must succeed via vdef.source_trait without global cache lookup: {}",
        out.reason
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_interaction_verb_parity_wager_charm_news_tempt_threaten() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, p3, p4, _l1, _l2) = make_interaction_world()?;
    let meta = InteractMeta {
        param: None,
        year: 1200,
        season: 0,
        abs_season: 4800,
        locale: "en",
    };

    // 1. `news` / `about` must NOT grant unauthored +1 attitude.
    let p4_att0 = db
        .people
        .get(p4)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);
    let news_out = interact_npc_with_gd(&mut db, &gd, p1, p4, "news", &meta);
    assert!(news_out.ok);
    let p4_att1 = db
        .people
        .get(p4)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert_eq!(p4_att1, p4_att0, "news must not add unauthored +1 attitude");

    // 2. `tempt` refuse on righteous NPC applies `-18` (exempt from attitude cap).
    db.people
        .get_mut(p1)
        .must("p1")?
        .traits
        .push(json!("demonic_path"));
    db.people
        .get_mut(p1)
        .must("p1")?
        .traits
        .push(json!("gambler"));
    db.people.get_mut(p3).must("p3")?.attitude = Some(json!(10));
    db.people
        .get_mut(p3)
        .must("p3")?
        .traits
        .push(json!("righteous"));
    let tempt = interact_npc_with_gd(&mut db, &gd, p1, p3, "tempt", &meta);
    assert!(
        tempt.ok && tempt.reason == "refused",
        "righteous tempt must refuse: {tempt:?}"
    );
    let p3_att_after = db
        .people
        .get(p3)
        .and_then(|p| p.attitude.as_ref())
        .and_then(Value::as_i64)
        .unwrap_or(0);
    assert!(
        p3_att_after <= -8,
        "righteous tempt refuse must apply -18 uncapped (10 - 18 = -8), got {p3_att_after}"
    );

    // 3. `threaten` against stronger NPC sets `reason == "refused"` when threat fails.
    db.people.get_mut(p1).must("p1")?.realm_index = 0;
    db.people.get_mut(p1).must("p1")?.power = Some(1.0);
    db.people.get_mut(p3).must("p3")?.realm_index = 4;
    db.people.get_mut(p3).must("p3")?.power = Some(10_000.0);
    let mut saw_threat_refused = false;
    for s in 0..8 {
        let off = s * 3;
        let thr = interact_npc_with_gd(
            &mut db,
            &gd,
            p1,
            p3,
            "threaten",
            &InteractMeta {
                param: None,
                year: 1200 + off / 4,
                season: (off % 4) as u32,
                abs_season: 4800 + i64::from(off),
                locale: "en",
            },
        );
        if thr.ok && thr.reason == "refused" {
            saw_threat_refused = true;
            break;
        }
    }
    assert!(
        saw_threat_refused,
        "failed threaten against stronger NPC must report reason=refused"
    );

    // 4. `wager` against greedy NPC applies `-3` attitude when player wins.
    db.people.get_mut(p1).must("p1")?.realm_index = 4;
    db.people.get_mut(p2).must("p2")?.realm_index = 0;
    db.people
        .get_mut(p2)
        .must("p2")?
        .traits
        .push(json!("greedy"));
    let mut saw_win_penalty = false;
    for s in 0..12 {
        db.people.get_mut(p2).must("p2")?.attitude = Some(json!(40));
        let off = s * 3;
        let w = interact_npc_with_gd(
            &mut db,
            &gd,
            p1,
            p2,
            "wager",
            &InteractMeta {
                param: Some("50"),
                year: 1200 + off / 4,
                season: (off % 4) as u32,
                abs_season: 4800 + i64::from(off),
                locale: "en",
            },
        );
        if w.ok && w.attitude_delta == -3 {
            saw_win_penalty = true;
            break;
        }
    }
    assert!(
        saw_win_penalty,
        "greedy NPC losing wager must apply greedy_loss_att (-3) instead of +att_gain"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_dialogue_ask_work_enforces_cap_and_sect_source() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_interaction_world()?;
    let meta = InteractMeta {
        param: None,
        year: 1200,
        season: 0,
        abs_season: 4800,
        locale: "en",
    };

    // 1. Asking sect NPC `p2` via dialogue `"work"` sets `source == "sect"`.
    let w1 = interact_npc_with_gd(&mut db, &gd, p1, p2, "work", &meta);
    assert!(w1.ok, "dialogue work failed: {}", w1.reason);
    let q_rec = db
        .quests
        .values()
        .next()
        .must("dialogue work must persist offered quest")?;
    assert_eq!(
        q_rec.fields.get("source").and_then(Value::as_str),
        Some("sect"),
        "sect NPC work offer must carry source=sect"
    );

    // 2. Fill active quest cap (`3`) -> dialogue `"work"` must refuse cleanly.
    db.quests.clear();
    let templates = templates_from_game_data(&gd);
    for i in 0..3 {
        let q = generate_offer(
            &db,
            &QuestOfferParams {
                templates: &templates,
                source: "board",
                place_id: "l1",
                issuer_id: "p2",
                sect_id: "s1",
                applicant_realm: 2,
                seed: 200 + i,
                abs_season: 4805,
                offer_idx: i as i64,
                exclude_template_ids: &[],
                spent_pairs: &[],
            },
        )
        .must("offer")?;
        assert!(accept_quest(&mut db, p1, &q, 4805).ok);
    }
    let capped = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "work",
        &InteractMeta {
            param: None,
            year: 1201,
            season: 1,
            abs_season: 4805,
            locale: "en",
        },
    );
    assert!(
        !capped.ok,
        "dialogue work must enforce active quest cap (3), got: {capped:?}"
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_trade_curio_natal_confirm_and_prevalidation() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_interaction_world()?;
    // Create a debt owed by player `p1` to `p2` (`debt_s > 0` via `sim_world::ties`).
    let tid = TieId::from_u32(2).must("tid")?;
    db.upsert_tie(
        tid,
        TieRecord {
            id: tid.to_string(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            debt: Some(json!({ "s": 40, "dir": "p1", "y": 4800 })),
            ..TieRecord::default()
        },
    );
    // Player's ONLY giftable item is their natal artifact `i5`.
    let natal_id = ItemId::from_raw(5).must("i5")?;
    db.upsert_item(
        natal_id,
        ItemRecord {
            id: "i5".to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            name: Some("Bản Mệnh Linh Kiếm".to_owned()),
            rarity: Some(2),
            value: Some(200.0),
            ..ItemRecord::default()
        },
    );
    db.people.get_mut(p1).must("p1")?.natal_item_id = Some("i5".to_owned());
    db.people
        .get_mut(p1)
        .must("p1")?
        .traits
        .push(json!("collector"));

    // 1. Without confirm prefix: refuses `"natal_confirm_required"` with ZERO mutation!
    let refuse_out = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "trade_curio",
        &InteractMeta {
            param: Some("i5"),
            year: 1200,
            season: 0,
            abs_season: 4800,
            locale: "en",
        },
    );
    assert!(
        !refuse_out.ok && refuse_out.reason == "natal_confirm_required",
        "natal trade_curio without confirm must refuse natal_confirm_required, got: {refuse_out:?}"
    );
    assert_eq!(
        db.items.get(natal_id).and_then(|it| it.owner_id.as_deref()),
        Some("p1"),
        "prevalidation refusal must leave natal item owned by p1"
    );

    // 2. With `"confirm:i5"`: transfers `i5` to `p2`!
    let ok_out = interact_npc_with_gd(
        &mut db,
        &gd,
        p1,
        p2,
        "trade_curio",
        &InteractMeta {
            param: Some("confirm:i5"),
            year: 1200,
            season: 0,
            abs_season: 4800,
            locale: "en",
        },
    );
    assert!(
        ok_out.ok,
        "confirm:i5 trade_curio must succeed: {}",
        ok_out.reason
    );
    assert_eq!(
        db.items.get(natal_id).and_then(|it| it.owner_id.as_deref()),
        Some("p2")
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn w13_4b_interaction_empty_loc_invalid_amount_and_late_pid() -> Res {
    let gd = load_gd()?;
    let (mut db, p1, p2, _p3, _p4, _l1, _l2) = make_interaction_world()?;
    // P2-24: invalid / non-positive / NaN param on `help` (loan) & `wager` returns `"invalid_amount"`.
    db.people
        .get_mut(p1)
        .must("p1")?
        .traits
        .push(json!("gambler"));
    db.people.get_mut(p2).must("p2")?.attitude = Some(json!(85));
    for bad in ["-10", "0", "NaN", "not_a_num"] {
        let b = interact_npc_with_gd(
            &mut db,
            &gd,
            p1,
            p2,
            "help",
            &InteractMeta {
                param: Some(bad),
                year: 1200,
                season: 0,
                abs_season: 4800,
                locale: "en",
            },
        );
        assert!(
            !b.ok && b.reason == "invalid_amount",
            "help param={bad} must return invalid_amount, got: {b:?}"
        );
        let w = interact_npc_with_gd(
            &mut db,
            &gd,
            p1,
            p2,
            "wager",
            &InteractMeta {
                param: Some(bad),
                year: 1200,
                season: 0,
                abs_season: 4800,
                locale: "en",
            },
        );
        assert!(
            !w.ok && w.reason == "invalid_amount",
            "wager param={bad} must return invalid_amount, got: {w:?}"
        );
    }

    // P2-22: empty `location_id` on both actors is rejected.
    let _ = db.set_person_location(p1, None);
    let _ = db.set_person_location(p2, None);
    let empty_loc = interact_npc(&mut db, p1, p2, &InteractionVerb::Greet, 1200, 0, 4800);
    assert!(!empty_loc.ok && empty_loc.reason == "not_same_place");
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}
