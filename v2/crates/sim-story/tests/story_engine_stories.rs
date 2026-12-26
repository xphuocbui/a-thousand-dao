//! Integration tests for `sim-story` quests, interactions, scripted events, cast life,
//! evergreen cycles, story lifecycles, and Y200 smoke (split from `story_engine.rs` — `RC04-P3-01`).

use std::io::Read;
use std::path::PathBuf;

use serde_json::json;
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::{FsAssetSource, GameData, PersonRecord, PlaceRecord, TieRecord};
use sim_state::{Holder, WorldDb, import_godot_json_save};
use sim_story::agency::{
    AgencyConfig, DynamicAgesConfig, SeasonStatsInput, accumulate_season,
    collect_season_stats_and_ht_falls, tick_annual_spring, tick_s8_3_agency,
};
use sim_story::cast_life::{
    CastArrivalDef, CourtshipArcDef, tick_s8_cast_life, tick_s8_living_era, tick_s8_marriages,
    tick_s8_natal_sync, tick_s9_traits_marker, tick_s10_news_marker,
};
use sim_story::events::{
    EventCheck, EventChoice, EventEffect, EventEngine, EventEngineConfig, LiveEvent,
    StartStoryRequest, StoryStage, StoryTemplate, TemplateLibrary, choose_mercy, commit_perk,
    resolve_choice, tick_s8_claims_prepass, tick_s8_event_engine,
};
use sim_story::evergreen::tick_s8_evergreen;
use sim_story::interaction::{
    HaggleQuoteReq, InteractionVerb, call_sworn_sibling_help, co_reside_dao_lu, haggle_quote,
    interact_npc, tick_s8_interaction,
};
use sim_story::quests::{
    QuestAction, check_quest_deadlines, default_templates, execute_quest_action,
    refresh_place_board,
};
use sim_story::scripted::{ScriptedBranch, ScriptedEventDef, tick_s8_scripted};
use sim_world::tick_ctx::{ActorClaims, TickCtx};

fn make_person(id_num: u32, name: &str, alive: bool, realm: i64) -> (PersonId, PersonRecord) {
    let pid = PersonId::new(std::num::NonZeroU32::new(id_num).unwrap_or(std::num::NonZeroU32::MIN));
    let rec = PersonRecord {
        id: pid.to_string(),
        name: name.to_owned(),
        alive,
        realm_index: realm,
        age: 28.0,
        location_id: Some("l1".to_owned()),
        ..PersonRecord::default()
    };
    (pid, rec)
}

fn make_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id,
        observer_only: false,
        news: Vec::new(),
    }
}

fn sample_db_with_people() -> WorldDb {
    let mut db = WorldDb::new();
    let pl1 = PlaceId::new(std::num::NonZeroU32::MIN);
    db.places.insert_with_id(
        pl1,
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Thanh Van Tran".to_owned(),
            kind: Some("town".to_owned()),
            bounties: Some(true),
            tile: Some(json!([10, 20])),
            ..PlaceRecord::default()
        },
    );
    let pl2 = PlaceId::new(std::num::NonZeroU32::MIN.saturating_add(1));
    db.places.insert_with_id(
        pl2,
        PlaceRecord {
            id: "l2".to_owned(),
            name: "Thien Mon Son".to_owned(),
            kind: Some("sect_hall".to_owned()),
            tile: Some(json!([60, 80])),
            ..PlaceRecord::default()
        },
    );

    let (p1, mut r1) = make_person(1, "Hero", true, 2);
    r1.is_player = true;
    db.upsert_person(p1, r1);
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 1000.0);

    for i in 2..=6 {
        let (pid, mut rec) = make_person(i, &format!("Npc{i}"), true, i64::from(i % 4));
        rec.location_id = Some(if i <= 4 { "l1" } else { "l2" }.to_owned());
        db.upsert_person(pid, rec);
        db.ledger.seed_balance(&Holder::Npc(pid), 500.0);
    }

    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);
    db
}

fn read_bytes(path: &PathBuf) -> std::io::Result<Vec<u8>> {
    let mut file = std::fs::File::open(path)?;
    let mut buf = Vec::new();
    file.read_to_end(&mut buf)?;
    Ok(buf)
}

#[test]
fn quests_interactions_scripted_evergreen_cast_life_and_markers() {
    let mut db = sample_db_with_people();
    let p1 = PersonId::from_u32(1).unwrap();
    let p2 = PersonId::from_u32(2).unwrap();
    let mut rng = GodotPcg32::from_seed(55);
    let mut claims = ActorClaims::new();

    let tpls = default_templates();
    let offers = refresh_place_board(&mut db, "l1", &tpls, 2, 55, 4800, 3);
    assert_eq!(offers.len(), 3);
    let first = &offers[0];
    let acc = execute_quest_action(
        &mut db,
        p1,
        &QuestAction::Accept {
            place_id: "l1".to_owned(),
            quest_id: first.id.clone(),
        },
        4800,
    );
    assert!(acc.ok);
    for stage_idx in 0..first.total_stages {
        sim_story::quests::mark_quest_stage_progress(&mut db, p1, &first.id, stage_idx);
        let adv = execute_quest_action(
            &mut db,
            p1,
            &QuestAction::AdvanceStage {
                quest_id: first.id.clone(),
            },
            4800,
        );
        assert!(adv.ok);
    }
    let deliv = execute_quest_action(
        &mut db,
        p1,
        &QuestAction::Deliver {
            quest_id: first.id.clone(),
        },
        4801,
    );
    assert!(deliv.ok);
    assert!(deliv.stones_paid > 0.0);
    assert!(db.ledger_gap().abs() < 1e-5);
    assert!(check_quest_deadlines(&mut db, 9999).expired_ids.is_empty());

    let greet = interact_npc(&mut db, p1, p2, &InteractionVerb::Greet, 1200, 0, 4800);
    assert!(greet.ok);
    assert!(
        haggle_quote(&HaggleQuoteReq {
            base_buy: 100,
            base_sell: 60,
            haggled: true,
            exempt: false,
            item_kind: "artifact",
            item_rarity: 1,
            median_rarity: 1.0,
            attitude: 20,
        })
        .is_some()
    );
    assert!(
        haggle_quote(&HaggleQuoteReq {
            base_buy: 100,
            base_sell: 60,
            haggled: true,
            exempt: false,
            item_kind: "artifact",
            item_rarity: 1,
            median_rarity: 1.0,
            attitude: -50,
        })
        .is_none()
    );
    let gift = interact_npc(
        &mut db,
        p1,
        p2,
        &InteractionVerb::GiftStones { amount: 50.0 },
        1200,
        0,
        4800,
    );
    assert!(gift.ok);
    assert!((gift.stones_moved - 50.0).abs() < 1e-9);
    assert!(db.ledger_gap().abs() < 1e-5);

    db.people.get_mut(p1).unwrap().spouse_id = Some("p2".to_owned());
    assert!(co_reside_dao_lu(&mut db, p1, p2, 1200, 0).ok);

    let p3 = PersonId::from_u32(3).unwrap();
    db.upsert_tie(
        TieId::from_u32(1).unwrap(),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({ "ket_nghia": true })),
            ..TieRecord::default()
        },
    );
    assert!(call_sworn_sibling_help(&mut db, p1, p3, 4800, 100.0).ok);
    // RC15-4B-P1-03 (ties.gd:1683-1697): unpaid favour blocks with `"favour_owed"`;
    // once repaid within the 4-season cooldown, `"sworn_help_on_cooldown"` blocks.
    assert_eq!(
        call_sworn_sibling_help(&mut db, p1, p3, 4802, 100.0).reason,
        "favour_owed"
    );
    if let Some(t) = db.ties.get_mut(TieId::from_u32(1).unwrap()) {
        t.favour = None;
        if let Some(pin) = t.pin.as_mut().and_then(serde_json::Value::as_object_mut) {
            pin.remove("favour");
        }
    }
    assert_eq!(
        call_sworn_sibling_help(&mut db, p1, p3, 4802, 100.0).reason,
        "sworn_help_on_cooldown"
    );

    let live = LiveEvent {
        template_id: "ev_mercy".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            label: "Spar".to_owned(),
            check: EventCheck::None,
            on_success: sim_story::events::ChoiceOutcome {
                text: "Offered".to_owned(),
                effects: vec![
                    EventEffect::OfferMercy {
                        reason: "defeated_rival".to_owned(),
                        cost_stones: 25.0,
                    },
                    EventEffect::OfferPerk {
                        offer_id: "pk1".to_owned(),
                        options: vec!["iron_will".to_owned()],
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let ro = resolve_choice(&mut db, &mut rng, &live, 0, 1200, 0, 4800);
    assert!(ro.ok);
    assert!(choose_mercy(&mut db, ro.mercy_offer.as_ref().unwrap(), true, 4800).granted);
    assert!(commit_perk(&mut db, ro.perk_offer.as_ref().unwrap(), "iron_will").ok);
    assert!(db.ledger_gap().abs() < 1e-5);

    let mut ctx_y1200 = make_ctx(1200, 0, 11, Some(p1));
    assert!(tick_s8_marriages(&mut db, &mut rng, &mut ctx_y1200).skipped_worldgen_guard);
    let sc_res = tick_s8_scripted(
        &mut db,
        &[ScriptedEventDef {
            id: "sc_test".to_owned(),
            year: 1200,
            season: 0,
            required_cast: vec!["p2".to_owned()],
            branches: vec![ScriptedBranch {
                branch_id: "default".to_owned(),
                text: "world_omen".to_owned(),
                ..ScriptedBranch::default()
            }],
            ..ScriptedEventDef::default()
        }],
        &mut rng,
        &mut claims,
        &mut ctx_y1200,
    );
    assert_eq!(sc_res.fired, vec!["sc_test"]);

    let cl_res = tick_s8_cast_life(
        &mut db,
        &[CastArrivalDef {
            cast_key: "hero_junior".to_owned(),
            name: "Junior".to_owned(),
            year: 1200,
            season: Some(0),
            realm_index: 1,
            sect_id: None,
            location_id: Some("l1".to_owned()),
            ..CastArrivalDef::default()
        }],
        &[CourtshipArcDef {
            id: "c_1".to_owned(),
            actor_a: "p2".to_owned(),
            actor_b: "p3".to_owned(),
            start_year: 1200,
            total_stages: 2,
            ..CourtshipArcDef::default()
        }],
        &mut claims,
        &mut ctx_y1200,
    );
    assert_eq!(cl_res.arrivals.len(), 1);

    let mut ctx_1250 = make_ctx(1250, 0, 11, Some(p1));
    let _ = tick_s8_evergreen(&mut db, &mut claims, &mut ctx_1250);
    let _ = tick_s8_living_era(&mut db, &mut ctx_1250);
    let _ = tick_s8_interaction(&mut db, &mut ctx_1250);
    assert_eq!(tick_s9_traits_marker(), "S9_traits");
    assert_eq!(tick_s10_news_marker(), "S10_news");

    let mut lib = TemplateLibrary::default();
    lib.insert_story(StoryTemplate {
        id: "st_1".to_owned(),
        name: "Test Story".to_owned(),
        stages: vec![
            StoryStage {
                id: "stage_0".to_owned(),
                end_status: "done".to_owned(),
                ..StoryStage::default()
            },
            StoryStage {
                id: "stage_1".to_owned(),
                end_status: "done".to_owned(),
                ..StoryStage::default()
            },
        ],
        ..StoryTemplate::default()
    });
    let mut ee = EventEngine::new(lib, EventEngineConfig::default());
    let sr = ee.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_1",
            root_id: "p1",
            scopes: &OrdMap::new(),
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(sr.ok);
    assert!(ee.advance_story(&mut db, &sr.instance_id, "stage_1"));
    assert!(
        ee.end_story(&mut db, &sr.instance_id, "done", 1200, 1, 4801)
            .is_some()
    );
    assert!(db.audit().is_ok());
    assert!(db.ledger_gap().abs() < 1e-5);
}

#[test]
fn y200_real_data_s8_and_s10b_smoke_audits_clean_and_conserves_money() {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    let y200_path = manifest_dir.join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let data_dir = manifest_dir.join("../../../assets/data");

    let bytes = read_bytes(&y200_path).expect("read y200_prestate.json");
    let mut imported = import_godot_json_save(&bytes).expect("import y200_prestate.json");
    let gd = GameData::load(&FsAssetSource::new(&data_dir, None)).expect("load assets/data");

    let lib = TemplateLibrary::from_game_data(&gd);
    assert_eq!(lib.stories.len(), 342);
    assert_eq!(lib.events.len(), 1112);

    let db = &mut imported.db;
    let player_id = imported.session.player_id.parse::<PersonId>().ok();
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);

    let mut rng = GodotPcg32::from_seed(11);
    let mut claims = ActorClaims::new();
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let agency_cfg = AgencyConfig::default();
    let dyn_cfg = DynamicAgesConfig::default();

    let mut ctx = make_ctx(imported.session.year as i32, 0, 11, player_id);

    let _ = tick_s8_claims_prepass(db, &mut claims, &ctx);
    let s8_int = tick_s8_interaction(db, &mut ctx);
    let s8_ev = tick_s8_event_engine(db, &mut engine, &mut rng, &mut ctx);
    let _ = tick_s8_scripted(db, &[], &mut rng, &mut claims, &mut ctx);
    let _ = tick_s8_cast_life(db, &[], &[], &mut claims, &mut ctx);
    let _ = tick_s8_living_era(db, &mut ctx);
    let _ = tick_s8_evergreen(db, &mut claims, &mut ctx);
    let _ = tick_s8_marriages(db, &mut rng, &mut ctx);
    let s8_ag = tick_s8_3_agency(db, &gd, &mut claims, &agency_cfg, &mut ctx);
    let mut all_s8_eids = s8_int.event_ids;
    all_s8_eids.extend(s8_ev.event_ids);
    all_s8_eids.extend(s8_ag.event_ids);
    let _ = tick_s8_natal_sync(db, &all_s8_eids, &ctx);
    assert_eq!(tick_s9_traits_marker(), "S9_traits");
    assert_eq!(tick_s10_news_marker(), "S10_news");

    let s10b_c = collect_season_stats_and_ht_falls(
        db,
        &SeasonStatsInput {
            year: ctx.year,
            season: ctx.season,
            births: 0,
            war_deaths: 0,
            agency_deaths: s8_ag.deaths as u64,
            season_event_ids: &all_s8_eids,
        },
    );
    accumulate_season(db, &s10b_c.stats);
    let _ = tick_annual_spring(db, ctx.year, ctx.seed, &dyn_cfg);

    assert_eq!(db.audit(), Ok(()));
    assert!(
        db.ledger_gap().abs() < 1e-5,
        "money ledger gap {} exceeded 1e-5",
        db.ledger_gap()
    );
}
