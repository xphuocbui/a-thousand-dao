//! Wave 8 F5 parity regression tests covering every P0/P1 fix across `sim-story` and `sim-rules/src/text`.

use std::path::PathBuf;

use serde_json::json;
use sim_core::{GodotPcg32, IdKey, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, RegionRecord,
    SectRecord, TieRecord,
};
use sim_rules::text::ProseComposer;
use sim_state::{Holder, WorldDb};
use sim_story::agency::{TravelCostMatrix, launch_travel, resolve_colocations};
use sim_story::cast_life::{can_pair_marry, convert_cast_life, tick_s8_cast_life};
use sim_story::data_cache::enqueue_story_tie_op;
use sim_story::events::conditions::{Condition, evaluate_condition};
use sim_story::events::convert::convert_effect;
use sim_story::events::resolver::{MercyChoice, apply_mercy_action};
use sim_story::events::stories::{
    ChoiceOutcome, EventChoice, EventEffect, EventEngineConfig, EventTemplate, TemplateLibrary,
    build_env,
};
use sim_story::events::{EventEngine, has_pending_event_in_world, tick_s8_event_engine};
use sim_story::evergreen::tick_s8_evergreen;
use sim_story::interaction::{InteractMeta, interact_npc_with_gd};
use sim_story::quests::{
    QuestOfferParams, accept_quest, advance_quest_stage, ask_work, generate_offer,
    mark_quest_stage_progress, refresh_place_board, templates_from_game_data,
};
use sim_story::scripted::{ScriptedBranch, ScriptedEventDef, tick_s8_scripted};
use sim_story::succession::{
    DEFAULT_HEIRLOOM_MAX, DEFAULT_MISC_ITEM_CAP, heir_karma_cost, is_eligible_heir,
    settle_heir_estate,
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};
use sim_world::ties::{TiesConfig, run_s8b_ties};

type Res<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn must<T>(opt: Option<T>, msg: &str) -> Res<T> {
    opt.ok_or_else(|| msg.into())
}

fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Ok(GameData::load(&FsAssetSource::new(dir, None))?)
}

fn base_db() -> Res<WorldDb> {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        must(RegionId::from_u32(1), "r1")?,
        RegionRecord {
            id: "r1".to_owned(),
            name: "Đông Hải".to_owned(),
            ..RegionRecord::default()
        },
    );
    db.regions.insert_with_id(
        must(RegionId::from_u32(2), "r2")?,
        RegionRecord {
            id: "r2".to_owned(),
            name: "Tây Mạc".to_owned(),
            ..RegionRecord::default()
        },
    );
    let mut pl1_extras = OrdMap::new();
    pl1_extras.insert("biome".to_owned(), json!("forest"));
    db.places.insert_with_id(
        must(PlaceId::from_u32(1), "pl1")?,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Vân Trấn".to_owned(),
            kind: Some("town".to_owned()),
            region_id: Some("r1".to_owned()),
            density: Some(1.0),
            danger: Some(0.5),
            qi: Some(json!({"moc": 0.4, "kim": 0.2, "thuy": 0.2, "hoa": 0.1, "tho": 0.1})),
            tile: Some(json!([0, 0])),
            bounties: Some(true),
            extras: pl1_extras,
            ..PlaceRecord::default()
        },
    );
    let mut pl2_extras = OrdMap::new();
    pl2_extras.insert("biome".to_owned(), json!("desert"));
    db.places.insert_with_id(
        must(PlaceId::from_u32(2), "pl2")?,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Cát Đỏ".to_owned(),
            kind: Some("wild".to_owned()),
            region_id: Some("r2".to_owned()),
            density: Some(1.0),
            danger: Some(1.0),
            qi: Some(json!({"hoa": 0.5, "tho": 0.3, "kim": 0.1, "moc": 0.05, "thuy": 0.05})),
            tile: Some(json!([5000, 5000])),
            extras: pl2_extras,
            ..PlaceRecord::default()
        },
    );
    let s1 = must(SectId::from_u32(1), "s1")?;
    let s2 = must(SectId::from_u32(2), "s2")?;
    db.upsert_sect(
        s1,
        SectRecord {
            id: "s1".to_owned(),
            key: "thien_xu".to_owned(),
            name: "Thiên Xu Tông".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        s2,
        SectRecord {
            id: "s2".to_owned(),
            key: "lac_ha".to_owned(),
            name: "Lạc Hà Phái".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    for (n, name, is_player, realm, loc, sect) in [
        (1, "Lý Thanh Phong", true, 1, "l1", Some("s1")),
        (2, "Đinh Phá Sơn", false, 1, "l1", Some("s1")),
        (3, "Lý Tiểu Hạc", false, 0, "l1", None),
        (4, "Vô Danh Khách", false, 2, "l2", Some("s2")),
    ] {
        let pid = must(PersonId::from_u32(n), "pid")?;
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: name.to_owned(),
                alive: true,
                is_player,
                age: 24.0,
                realm_index: realm,
                stage: 1,
                level: realm * 3 + 1,
                location_id: Some(loc.to_owned()),
                sect_id: sect.map(str::to_owned),
                sect_rank: Some("noi_mon".to_owned()),
                attitude: Some(json!(30)),
                met_player: Some(true),
                parent_id: (n == 3).then(|| "p1".to_owned()),
                ..PersonRecord::default()
            },
        );
    }
    let p1 = must(PersonId::from_u32(1), "p1")?;
    let p2 = must(PersonId::from_u32(2), "p2")?;
    let p3 = must(PersonId::from_u32(3), "p3")?;
    let p4 = must(PersonId::from_u32(4), "p4")?;
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 5_000.0);
    db.ledger.seed_balance(&Holder::Npc(p2), 1_000.0);
    db.ledger.seed_balance(&Holder::Npc(p3), 200.0);
    db.ledger.seed_balance(&Holder::Npc(p4), 500.0);
    let people: Vec<_> = db.people.iter().map(|(id, _)| id).collect();
    let sects: Vec<_> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people, &sects);
    Ok(db)
}

#[test]
fn tie_ops_round_trip_through_s8b_ties_and_mercy_actions_differ() -> Res {
    let mut db = base_db()?;
    let p1 = must(PersonId::from_u32(1), "p1")?;
    let p2 = must(PersonId::from_u32(2), "p2")?;
    let p3 = must(PersonId::from_u32(3), "p3")?;
    let p4 = must(PersonId::from_u32(4), "p4")?;

    enqueue_story_tie_op(&mut db, "pin_ket_nghia", p1, p2, 0, 4800, "test");
    enqueue_story_tie_op(&mut db, "soft_bond", p1, p3, 25, 4800, "test");
    enqueue_story_tie_op(&mut db, "debt", p2, p4, 40, 4800, "test");
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), 4800);
    assert!(
        db.tie_by_pair(p1, p2).is_some(),
        "ket_nghia tie must persist"
    );
    assert!(
        db.tie_by_pair(p1, p3).is_some(),
        "soft friend tie must persist"
    );
    assert!(db.tie_by_pair(p2, p4).is_some(), "debt tie must persist");

    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 0.0,
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
    };
    let (bad, _) = apply_mercy_action(&mut db, &offer, "invalid", 1200, 0, 4800);
    assert!(!bad.ok);

    let p2_before = db.ledger.balance(&Holder::Npc(p2));
    let (rob_out, _) = apply_mercy_action(&mut db, &offer, "rob", 1200, 0, 4800);
    assert!(rob_out.ok);
    assert!(db.ledger.balance(&Holder::Npc(p2)) < p2_before);
    assert!(must(db.people.get(p2), "p2")?.alive);

    let (exec_out, _) = apply_mercy_action(&mut db, &offer, "execute", 1200, 0, 4800);
    assert!(exec_out.ok);
    assert!(!must(db.people.get(p2), "p2")?.alive);
    Ok(())
}

#[test]
fn conditions_event_delivery_and_followup_schema_fixes() -> Res {
    let gd = load_gd()?;
    let _ = TemplateLibrary::from_game_data(&gd);
    let mut db = base_db()?;
    let p1 = must(PersonId::from_u32(1), "p1")?;
    let p1_rec = must(db.people.get_mut(p1), "p1")?;
    p1_rec.ways_unlocked = Some(json!({"kiem": true}));
    p1_rec.tam_ma = 15.0;
    let env = build_env(&db, "p1", "p2", None, 1200, 0, 4800);
    assert_eq!(env.attitude, 30);

    assert!(evaluate_condition(
        &Condition::Custom {
            cond_type: "player_has_way".to_owned(),
            payload: json!({"category": "arms"}),
        },
        &env,
        &db
    ));
    assert!(evaluate_condition(
        &Condition::Custom {
            cond_type: "sect_rank_min".to_owned(),
            payload: json!({"value": "noi_mon"}),
        },
        &env,
        &db
    ));
    assert!(!evaluate_condition(
        &Condition::Custom {
            cond_type: "sect_rank_min".to_owned(),
            payload: json!({"value": "tong_chu"}),
        },
        &env,
        &db
    ));
    assert!(evaluate_condition(
        &Condition::Custom {
            cond_type: "biome".to_owned(),
            payload: json!({"value": ["forest", "hills"]}),
        },
        &env,
        &db
    ));
    assert!(evaluate_condition(
        &Condition::Custom {
            cond_type: "tam_ma_min".to_owned(),
            payload: json!({"value": 12}),
        },
        &env,
        &db
    ));
    assert!(!evaluate_condition(
        &Condition::Custom {
            cond_type: "totally_unknown_cond".to_owned(),
            payload: json!({}),
        },
        &env,
        &db
    ));

    let mut m = OrdMap::new();
    m.insert(
        "type".to_owned(),
        DataVal::Str("schedule_followup".to_owned()),
    );
    m.insert("event_id".to_owned(), DataVal::Str("ev_test".to_owned()));
    m.insert("target_root".to_owned(), DataVal::Str("other".to_owned()));
    m.insert(
        "delay_seasons".to_owned(),
        DataVal::List(vec![DataVal::Int(2), DataVal::Int(4)]),
    );
    let Some(EventEffect::ScheduleFollowup { spec }) = convert_effect(&DataVal::Map(Box::new(m)))
    else {
        return Err("expected ScheduleFollowup".into());
    };
    assert_eq!(spec.delay_seasons, 2);
    assert_eq!(spec.delay_max_seasons, 4);
    assert_eq!(spec.target_root, "other");

    let mut lib = TemplateLibrary::default();
    lib.pulse_events.insert(
        "ev_pulse_test".to_owned(),
        EventTemplate {
            id: "ev_pulse_test".to_owned(),
            kind: "pulse".to_owned(),
            source_domain: "events_templates".to_owned(),
            title: "Encounter".to_owned(),
            text: "A choice arrives.".to_owned(),
            weight: 10.0,
            npc_capable: true,
            choices: vec![EventChoice {
                id: "choice_0".to_owned(),
                label: "Accept".to_owned(),
                on_success: ChoiceOutcome {
                    text: "Accepted".to_owned(),
                    effects: vec![],
                },
                ..EventChoice::default()
            }],
            ..EventTemplate::default()
        },
    );
    let mut engine = EventEngine::new(
        lib,
        EventEngineConfig {
            pulse_base: 1.0,
            ..EventEngineConfig::default()
        },
    );
    let mut rng = GodotPcg32::from_seed(42);
    let mut ctx = TickCtx {
        year: 1200,
        season: 0,
        abs_season: 4800,
        seed: 42,
        player_id: Some(p1),
        observer_only: false,
        news: Vec::new(),
    };
    let _ = tick_s8_event_engine(&mut db, &mut engine, &mut rng, &mut ctx);
    assert!(
        has_pending_event_in_world(&db),
        "player choice event must be stored in db.world.extras['pending_event']"
    );
    Ok(())
}

#[test]
fn scripted_arrays_region_scope_busy_defer_and_cast_life_scenarios() -> Res {
    let gd = load_gd()?;
    let _ = TemplateLibrary::from_game_data(&gd);
    let mut db = base_db()?;
    db.markets.insert(
        "mk:s1".to_owned(),
        sim_data::MarketRecord {
            id: "mk:s1".to_owned(),
            fields: {
                let mut m = OrdMap::new();
                m.insert(
                    "classes".to_owned(),
                    json!({ "pill": { "kind": "pill", "p": 1.0 } }),
                );
                m
            },
        },
    );
    let p1 = must(PersonId::from_u32(1), "p1")?;
    let p2 = must(PersonId::from_u32(2), "p2")?;
    let p3 = must(PersonId::from_u32(3), "p3")?;
    must(db.people.get_mut(p2), "p2")?.cast_key = Some("hero_a".to_owned());

    let mut muts = OrdMap::new();
    muts.insert(
        "region_qi_shift".to_owned(),
        json!([{"region_id": 1, "d_density": 0.10, "push": {"moc": 0.05}, "max_places": 1}]),
    );
    muts.insert(
        "market_shock".to_owned(),
        json!([{"sect": "thien_xu", "good_kind": "pill", "delta": 0.15, "duration_seasons": 4}]),
    );
    muts.insert(
        "sect_relations".to_owned(),
        json!([{"a": "thien_xu", "b": "lac_ha", "delta": 10}]),
    );
    muts.insert("home".to_owned(), json!(2));
    muts.insert(
        "vassal_loyalty".to_owned(),
        json!([{"vassal": "lac_ha", "delta": -6}]),
    );
    let def = ScriptedEventDef {
        id: "swe_test".to_owned(),
        year: 1201,
        season: 0,
        required_cast: vec!["hero_a".to_owned()],
        branches: vec![ScriptedBranch {
            branch_id: "default".to_owned(),
            text_en: "Test beat".to_owned(),
            mutations: muts,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };

    let mut rng = GodotPcg32::from_seed(7);
    let mut claims = ActorClaims::new();
    let _ = claims.try_claim(p2, "other_job", 4810);
    let mut ctx = TickCtx {
        year: 1201,
        season: 0,
        abs_season: 4804,
        seed: 7,
        player_id: Some(p1),
        observer_only: false,
        news: Vec::new(),
    };
    let res_busy = tick_s8_scripted(
        &mut db,
        std::slice::from_ref(&def),
        &mut rng,
        &mut claims,
        &mut ctx,
    );
    assert!(
        res_busy.skipped.is_empty(),
        "busy actor must defer, not skipped_dead"
    );

    claims.release(p2, Some("other_job"));
    let res_ok = tick_s8_scripted(
        &mut db,
        std::slice::from_ref(&def),
        &mut rng,
        &mut claims,
        &mut ctx,
    );
    assert_eq!(res_ok.fired, vec!["swe_test".to_owned()]);
    let pl1 = must(PlaceId::from_u32(1), "pl1")?;
    let pl2 = must(PlaceId::from_u32(2), "pl2")?;
    assert!(must(must(db.places.get(pl1), "pl1")?.density, "d1")? > 1.0);
    assert_eq!(must(db.places.get(pl2), "pl2")?.density, Some(1.0));
    assert_eq!(
        must(db.people.get(p2), "p2")?.location_id.as_deref(),
        Some("l2")
    );
    let s1 = must(SectId::from_u32(1), "s1")?;
    let s2 = must(SectId::from_u32(2), "s2")?;
    assert_eq!(
        must(db.sects.get(s1), "s1")?
            .attitude
            .as_ref()
            .and_then(|v| v.get("s2"))
            .and_then(serde_json::Value::as_f64),
        Some(10.0)
    );
    assert!(must(db.sects.get(s1), "s1")?.relation.is_none());
    assert_eq!(must(db.sects.get(s2), "s2")?.loyalty, Some(54.0));
    let shocks = must(db.world.extras.get(&"w_market_shocks".to_owned()), "shocks")?;
    let items = must(
        shocks
            .get(&"items".to_owned())
            .and_then(serde_json::Value::as_array),
        "items",
    )?;
    assert_eq!(
        items[0]
            .get("expires_season")
            .and_then(serde_json::Value::as_i64),
        Some(4808)
    );

    let (arr, court) = convert_cast_life(&gd);
    assert!(!arr.is_empty() && !court.is_empty());
    let _ = tick_s8_cast_life(&mut db, &arr, &court, &mut claims, &mut ctx);
    assert!(!can_pair_marry(&db, p1, p3, None));
    Ok(())
}

#[test]
fn quests_interactions_travel_colocation_evergreen_and_succession_parity() -> Res {
    let gd = load_gd()?;
    let _ = TemplateLibrary::from_game_data(&gd);
    let mut db = base_db()?;
    let p1 = must(PersonId::from_u32(1), "p1")?;
    let p2 = must(PersonId::from_u32(2), "p2")?;
    let p3 = must(PersonId::from_u32(3), "p3")?;
    let p4 = must(PersonId::from_u32(4), "p4")?;
    let pl1 = must(PlaceId::from_u32(1), "pl1")?;

    let templates = templates_from_game_data(&gd);
    let offered = must(ask_work(&mut db, &gd, p1, p2, 11, 4800), "ask_work offer")?;
    assert_eq!(
        db.quests.len(),
        1,
        "ask_work must persist one offered quest"
    );
    assert_eq!(
        db.quests
            .get(&offered.id)
            .and_then(|q| q.fields.get("status"))
            .and_then(serde_json::Value::as_str),
        Some("offered")
    );
    let active_after_offer = db
        .quests
        .values()
        .filter(|q| q.fields.get("status").and_then(serde_json::Value::as_str) == Some("active"))
        .count();
    assert_eq!(active_after_offer, 0);
    let acc_out = sim_story::quests::execute_quest_action(
        &mut db,
        p1,
        &sim_story::quests::QuestAction::Accept {
            place_id: offered.place_id.clone(),
            quest_id: offered.id.clone(),
        },
        4800,
    );
    assert!(acc_out.ok && acc_out.status == "active");
    db.quests.clear();

    for i in 0..4 {
        let q = must(
            generate_offer(
                &db,
                &QuestOfferParams {
                    templates: &templates,
                    source: "board",
                    place_id: "l1",
                    issuer_id: "p2",
                    sect_id: "s1",
                    applicant_realm: 1,
                    seed: 11 + i,
                    abs_season: 4800,
                    offer_idx: i as i64,
                    exclude_template_ids: &[],
                    spent_pairs: &[],
                },
            ),
            "offer",
        )?;
        let out = accept_quest(&mut db, p1, &q, 4800);
        if i < 3 {
            assert!(out.ok);
        } else {
            assert!(!out.ok && out.reason == "quest_cap_full");
        }
    }
    let first_qid = must(db.quests.iter().next(), "first q")?.0.clone();
    let first_q = must(db.quests.get_mut(&first_qid), "q mut")?;
    // Preserve typed `stages` array instead of stripping it (`RC6-04-P2-21`).
    first_q.fields.insert(
        "stages".to_owned(),
        json!([{ "kind": "mission", "seasons_required": 1, "seasons_done": 0 }]),
    );
    first_q
        .fields
        .insert("stage_kinds".to_owned(), json!(["mission"]));
    assert_eq!(
        advance_quest_stage(&mut db, p1, &first_qid).reason,
        "objective_not_met"
    );
    mark_quest_stage_progress(&mut db, p1, &first_qid, 0);
    assert!(advance_quest_stage(&mut db, p1, &first_qid).ok);

    let b1 = refresh_place_board(&mut db, "l1", &templates, 1, 5, 4800, 3);
    assert_eq!(b1.len(), 3);

    let matrix = TravelCostMatrix::from_db(&db);
    assert!(!launch_travel(
        &mut db,
        p2,
        "l2",
        "seek_treasure",
        &matrix,
        4800,
        12
    ));

    assert_eq!(
        interact_npc_with_gd(
            &mut db,
            &gd,
            p1,
            p4,
            "greet",
            &InteractMeta {
                param: None,
                year: 1200,
                season: 0,
                abs_season: 4800,
                locale: "en",
            },
        )
        .reason,
        "not_same_place"
    );

    let (_, c_en) = ProseComposer::compose_colocation("bond", "A", "B", "Town", 1200);
    assert!(!c_en.contains("coloc_"));
    let mut claims = ActorClaims::new();
    let mut ctx = TickCtx {
        year: 1200,
        season: 0,
        abs_season: 4800,
        seed: 1,
        player_id: Some(p1),
        observer_only: false,
        news: Vec::new(),
    };
    let _ = resolve_colocations(&mut db, 2, &mut ctx);
    assert!(ctx.news.iter().all(|n| !n.text_markup.contains("coloc_")));

    db.world
        .w_world_ledgers
        .get_or_insert_with(Default::default)
        .insert(
            "forced_cycles".to_owned(),
            json!([{ "cycle_id": "beast_tide", "region_id": "r1" }]),
        );
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    let r1 = must(RegionId::from_u32(1), "r1")?;
    assert_eq!(must(db.places.get(pl1), "pl1")?.danger, Some(0.5));
    assert!(
        must(db.regions.get(r1), "r1")?
            .extras
            .get("crisis_pressure")
            .is_some()
    );
    assert_eq!(
        db.event_store
            .get_flag("flag:world|evergreen_beast_tide_region_r1")
            .and_then(|f| f.expires_season),
        Some(4808)
    );
    ctx.abs_season += 10;
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx);
    assert_eq!(must(db.places.get(pl1), "pl1")?.danger, Some(0.5));
    assert!(
        must(db.regions.get(r1), "r1")?
            .extras
            .get("crisis_pressure")
            .is_none()
    );
    assert!(
        db.event_store
            .get_flag("flag:world|evergreen_beast_tide_region_r1")
            .is_none()
    );

    assert_eq!(heir_karma_cost(0), 0);
    assert_eq!(heir_karma_cost(2), 3);
    assert!(is_eligible_heir(&db, p1, p3, None));
    assert!(!is_eligible_heir(&db, p1, p4, None));
    for i in 0..5 {
        let iid = must(ItemId::from_raw(db.alloc_id("items")), "iid")?;
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("artifact".to_owned()),
                named: Some(format!("relic_{i}")),
                rarity: Some(2),
                value: Some(100.0 + i as f64),
                ..ItemRecord::default()
            },
        );
    }
    for i in 0..7 {
        let iid = must(ItemId::from_raw(db.alloc_id("items")), "iid")?;
        db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                owner_id: Some("p1".to_owned()),
                kind: Some("material".to_owned()),
                rarity: Some(1),
                value: Some(10.0 + i as f64),
                ..ItemRecord::default()
            },
        );
    }
    db.markets.insert(
        "mk:s1".to_owned(),
        sim_data::MarketRecord {
            id: "mk:s1".to_owned(),
            fields: OrdMap::new(),
        },
    );
    db.ledger
        .seed_balance(&Holder::Pool(sim_state::MarketKey("s1".to_owned())), 0.0);
    let st = settle_heir_estate(&mut db, p1, p3);
    assert_eq!(st.heirlooms_moved, DEFAULT_HEIRLOOM_MAX);
    assert_eq!(st.misc_moved, DEFAULT_MISC_ITEM_CAP);
    assert_eq!(st.heir_purse_received, 200.0);
    assert_eq!(st.taxed_to_sink, 4_800.0);
    assert!(
        db.ledger
            .balance(&Holder::Pool(sim_state::MarketKey("s1".to_owned())))
            >= 4_800.0
    );
    assert!(!must(db.people.get(p1), "p1")?.is_player);
    assert!(
        must(db.people.get(p1), "p1")?
            .extras
            .contains_key(&"prior_player".to_owned())
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
    let _ = TieId::from_u32(1);
    let _ = TieRecord::default();
    Ok(())
}
