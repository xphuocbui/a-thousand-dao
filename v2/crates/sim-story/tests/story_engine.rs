//! Comprehensive verification suite for `sim-story` (Wave 3a Lane 3B).
//!
//! Covers:
//! - Mutation Bug #4 (`64b8fa496`): dead-NPC follow-up refusal across all 3 dispatch paths.
//! - Mutation Bug #8 (`1fc51d585`): sworn-sibling non-lethal arc duel guard (active & pending).
//! - ADR-0017: `S8_3_agency` compile-time zero-`session.rng` signature & repeated-run determinism.
//! - `S10b_dynamic_ages`: Great Power promotion/demotion, coalition friction, era shift,
//!   conserved ruin delve (`minted == 0.0`), and 5-year series downsampling preserving `min()`.
//! - Quests, Interactions (incl. mercy/perk, `co_reside_dao_lu`, `call_sworn_sibling_help`),
//!   Scripted, Evergreen, CastLife (`S8_marriages` Y1200 S0 skip), `S9_traits`/`S10_news`.
//! - Real Y200 + `assets/data` `S8_*` & `S10b` smoke test verifying `audit() == Ok(())`
//!   and `|ledger_gap()| < 1e-5`.

use std::io::Read;
use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SectId, TieId, fnv1a_64_str};
use sim_data::{
    EventFollowupRecord, FsAssetSource, GameData, PersonRecord, PlaceRecord, SectRecord, TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb, import_godot_json_save};
use sim_story::agency::{
    AgencyConfig, ArcDuelRequest, DynamicAgesConfig, EraScoreInput, SeasonStatsInput,
    accumulate_season, agent_phase_id, collect_season_stats_and_ht_falls,
    compute_coalition_friction, derived_floor, downsample_annual_series, effective_tier,
    evaluate_era_scores, form_ruin, is_protected_sworn_sibling_pair, resolve_arc_duel,
    resolve_ruin_delve, should_demote, tick_annual_spring, tick_s8_3_agency,
};
use sim_story::cast_life::{
    CastArrivalDef, CourtshipArcDef, tick_s8_cast_life, tick_s8_living_era, tick_s8_marriages,
    tick_s8_natal_sync, tick_s9_traits_marker, tick_s10_news_marker,
};
use sim_story::events::{
    EventCheck, EventChoice, EventEffect, EventEngine, EventEngineConfig, EventTemplate, LiveEvent,
    QueuedEvent, StartStoryRequest, StoryStage, StoryTemplate, TemplateLibrary, choose_mercy,
    commit_perk, resolve_choice, tick_s8_claims_prepass, tick_s8_event_engine,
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
fn dead_npc_followup_is_refused_across_all_paths() {
    // Mutation Bug #4 (`64b8fa496`): never fire a follow-up targeting a dead NPC unless allow_dead_other=true.
    let mut db = sample_db_with_people();
    let dead_npc = PersonId::from_u32(2).unwrap();
    db.set_person_alive(dead_npc, false).unwrap();

    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_followup_live".to_owned(),
        title: "Secret Meeting".to_owned(),
        allow_dead_other: false,
        choices: vec![EventChoice {
            label: "Meet".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_followup_ghost".to_owned(),
        title: "Tomb Memorial".to_owned(),
        allow_dead_other: true,
        choices: vec![EventChoice {
            label: "Pay respects".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());

    let fu_dead = EventFollowupRecord {
        id: "u1".to_owned(),
        event_id: "ev_followup_live".to_owned(),
        root_id: "p1".to_owned(),
        scheduled_at: 4800,
        due_season: 4801,
        wait_seasons: 4,
        scopes: json!({ "root": "p1", "other": "p2" }),
        ..EventFollowupRecord::default()
    };
    db.event_store.set_followup(fu_dead);

    // Path 1: on_season_start cancels and removes dead-other follow-up.
    let (lines, cancelled, _) = engine.on_season_start(&mut db, "p1", 1200, 1, 4801);
    assert_eq!(cancelled, 1);
    assert!(lines[0].contains("died"));
    assert!(db.event_store.followups.get(&"u1".to_owned()).is_none());

    // Path 2: drain_queue drops dead-other follow-up even if pre-queued.
    let fu_dead_2 = EventFollowupRecord {
        id: "u2".to_owned(),
        event_id: "ev_followup_live".to_owned(),
        root_id: "p1".to_owned(),
        scheduled_at: 4800,
        due_season: 4801,
        wait_seasons: 4,
        scopes: json!({ "root": "p1", "other": "p2" }),
        ..EventFollowupRecord::default()
    };
    db.event_store.set_followup(fu_dead_2);
    let q_items = vec![QueuedEvent {
        priority: 0,
        kind: "followup".to_owned(),
        followup_id: "u2".to_owned(),
        story_instance_id: String::new(),
        hook_id: String::new(),
        event_id: "ev_followup_live".to_owned(),
        scheduled_at: 4800,
        year: 1200,
        season: 1,
    }];
    let mut meta_fields = OrdMap::new();
    meta_fields.insert("items".to_owned(), serde_json::to_value(q_items).unwrap());
    db.event_store.meta.insert(
        "queue".to_owned(),
        sim_data::EventMetaRecord {
            id: "queue".to_owned(),
            fields: meta_fields,
        },
    );
    assert!(engine.drain_queue(&mut db, "p1", 1200, 1, 4801).is_none());
    assert!(db.event_store.followups.get(&"u2".to_owned()).is_none());

    // Path 3: check_hook_followups drops dead-other hook follow-up.
    let fu_hook_dead = EventFollowupRecord {
        id: "u3".to_owned(),
        event_id: "ev_followup_live".to_owned(),
        root_id: "p1".to_owned(),
        scheduled_at: 4800,
        due_season: 4800,
        wait_seasons: 4,
        hook: "on_talk".to_owned(),
        scopes: json!({ "root": "p1", "other": "p2" }),
        ..EventFollowupRecord::default()
    };
    db.event_store.set_followup(fu_hook_dead);
    let hook_ctx = make_ctx(1200, 1, 1, Some(PersonId::from_u32(1).unwrap()));
    assert_eq!(
        engine.check_hook_followups(&mut db, "p1", "on_talk", "l1", &hook_ctx),
        0
    );
    assert!(db.event_store.followups.get(&"u3".to_owned()).is_none());

    // Positive control: allow_dead_other = true DOES fire cleanly.
    let fu_ghost = EventFollowupRecord {
        id: "u4".to_owned(),
        event_id: "ev_followup_ghost".to_owned(),
        root_id: "p1".to_owned(),
        scheduled_at: 4800,
        due_season: 4801,
        wait_seasons: 4,
        scopes: json!({ "root": "p1", "other": "p2" }),
        ..EventFollowupRecord::default()
    };
    db.event_store.set_followup(fu_ghost);
    let (_, cancelled_ghost, _) = engine.on_season_start(&mut db, "p1", 1200, 1, 4801);
    assert_eq!(cancelled_ghost, 0);
    let materialized = engine.drain_queue(&mut db, "p1", 1200, 1, 4801);
    assert!(materialized.is_some());
    assert_eq!(materialized.unwrap().template_id, "ev_followup_ghost");
}

#[test]
fn sworn_siblings_never_kill_each_other_in_arc_duels() {
    // Mutation Bug #8 (`1fc51d585`): active or pending ket_nghia (no feud) blocks lethal kills.
    let mut db = sample_db_with_people();
    let pa = PersonId::from_u32(2).unwrap();
    let pb = PersonId::from_u32(3).unwrap();
    let tid = TieId::from_u32(1).unwrap();
    db.upsert_tie(
        tid,
        TieRecord {
            id: "t1".to_owned(),
            a: "p2".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({ "ket_nghia": true })),
            ..TieRecord::default()
        },
    );
    assert!(is_protected_sworn_sibling_pair(&db, pa, pb));

    for seed in 1..=25u64 {
        let out = resolve_arc_duel(
            &mut db,
            &ArcDuelRequest {
                lead_a: pa,
                lead_b: pb,
                is_nonlethal_spar: false,
                base_fatal_prob: 1.0, // 100% lethal if unguarded
                year: 1205,
                season: 0,
                abs_season: 4820,
                seed,
                arc_id: format!("arc_{seed}"),
                upset_threshold: 0.35,
            },
        );
        assert!(!out.lethal, "sworn sibling killed on seed {seed}");
        assert!(out.blocked_by_sworn_bond);
        assert!(db.people.get(pa).unwrap().alive);
        assert!(db.people.get(pb).unwrap().alive);
    }

    // Pending ket_nghia inside w_tie_queue also protects.
    let pc = PersonId::from_u32(4).unwrap();
    let pd = PersonId::from_u32(5).unwrap();
    let mut tq = OrdMap::new();
    tq.insert(
        "items".to_owned(),
        json!([{ "kind": "pinned", "pk": "ket_nghia", "a": "p4", "b": "p5" }]),
    );
    db.world.w_tie_queue = Some(tq);
    assert!(is_protected_sworn_sibling_pair(&db, pc, pd));
    let pending_out = resolve_arc_duel(
        &mut db,
        &ArcDuelRequest {
            lead_a: pc,
            lead_b: pd,
            is_nonlethal_spar: false,
            base_fatal_prob: 1.0,
            year: 1206,
            season: 1,
            abs_season: 4825,
            seed: 99,
            arc_id: "arc_pending".to_owned(),
            upset_threshold: 0.35,
        },
    );
    assert!(!pending_out.lethal);
    assert!(pending_out.blocked_by_sworn_bond);

    // Adding an active feud lifts sworn protection cleanly.
    db.upsert_tie(
        tid,
        TieRecord {
            id: "t1".to_owned(),
            a: "p2".to_owned(),
            b: "p3".to_owned(),
            pin: Some(json!({ "ket_nghia": true })),
            feud: Some(json!({ "reason": "betrayal" })),
            ..TieRecord::default()
        },
    );
    assert!(!is_protected_sworn_sibling_pair(&db, pa, pb));
    let feud_out = resolve_arc_duel(
        &mut db,
        &ArcDuelRequest {
            lead_a: pa,
            lead_b: pb,
            is_nonlethal_spar: false,
            base_fatal_prob: 1.0,
            year: 1207,
            season: 2,
            abs_season: 4830,
            seed: 7,
            arc_id: "arc_feud".to_owned(),
            upset_threshold: 0.35,
        },
    );
    assert!(feud_out.lethal);
    assert!(!feud_out.blocked_by_sworn_bond);
    assert!(!db.people.get(feud_out.loser).unwrap().alive);
}

#[test]
fn s8_3_agency_is_zero_session_rng_and_deterministic_across_runs() {
    // Compile-time ADR-0017 proof: fn pointer signature explicitly excludes `&mut GodotPcg32`.
    let agency_fn: fn(
        &mut WorldDb,
        &GameData,
        &mut ActorClaims,
        &AgencyConfig,
        &mut TickCtx,
    ) -> sim_story::agency::AgencyTickResult = tick_s8_3_agency;

    let gd = GameData::empty();
    let cfg = AgencyConfig::default();

    let run_once = || -> (u64, usize, usize) {
        let mut db = sample_db_with_people();
        let mut claims = ActorClaims::new();
        let mut eval_total = 0;
        let mut enc_total = 0;
        for s in 0..8u32 {
            let mut ctx = make_ctx(
                1201 + (s / 4) as i32,
                s % 4,
                4242,
                Some(PersonId::from_u32(1).unwrap()),
            );
            let r = agency_fn(&mut db, &gd, &mut claims, &cfg, &mut ctx);
            eval_total += r.evaluated_count;
            enc_total += r.encounters;
            assert_eq!(db.audit(), Ok(()));
            assert!(db.ledger_gap().abs() < 1e-5);
        }
        let serialized = serde_json::to_string(&db).unwrap();
        (fnv1a_64_str(&serialized), eval_total, enc_total)
    };

    let (hash_a, eval_a, enc_a) = run_once();
    let (hash_b, eval_b, enc_b) = run_once();
    assert_eq!(hash_a, hash_b);
    assert_eq!(eval_a, eval_b);
    assert_eq!(enc_a, enc_b);
    assert!(eval_a > 0);

    // Formula A phase hash invariant across repeated calls.
    assert_eq!(agent_phase_id("p10"), agent_phase_id("p10"));
    assert_ne!(agent_phase_id("p10"), agent_phase_id("p11"));

    // Formula E 80-season soft demotion check.
    let mut rec = make_person(10, "Promoted", true, 0).1;
    rec.agent = Some(json!({ "sticky_tier": 1, "last_notable_season": 100 }));
    let db = sample_db_with_people();
    let floor = derived_floor(&rec, &db);
    assert_eq!(floor, 2);
    assert_eq!(effective_tier(&rec, floor), 1);
    assert!(!should_demote(&rec, floor, 179, 80));
    assert!(should_demote(&rec, floor, 180, 80));
}

#[test]
fn s10b_dynamic_ages_promotion_demotion_coalition_era_and_ruin_conservation() {
    let mut db = WorldDb::new();
    let cfg = DynamicAgesConfig::default();
    // 6 strong Great Sects (s1..=s6), 1 weak 7th Great Sect (s7 -> demotes Y1205), 1 strong Minor (s8 -> promotes Y1203).
    let mut next_pid = 1u32;
    for s_num in 1..=6u32 {
        let sid = SectId::from_u32(s_num).expect("sect");
        db.upsert_sect(
            sid,
            SectRecord {
                id: sid.to_string(),
                key: format!("sect_{s_num}"),
                name: format!("Sect {s_num}"),
                kind: Some("great".to_owned()),
                status: Some("active".to_owned()),
                ..SectRecord::default()
            },
        );
        db.ledger.seed_balance(&Holder::Sect(sid), 500_000.0);
        for _ in 0..26 {
            let (pid, mut p) = make_person(next_pid, &format!("G{s_num}_{next_pid}"), true, 3);
            p.sect_id = Some(sid.to_string());
            db.upsert_person(pid, p);
            next_pid += 1;
        }
    }
    let s7 = SectId::from_u32(7).expect("s7");
    let s8 = SectId::from_u32(8).expect("s8");
    db.upsert_sect(
        s7,
        SectRecord {
            id: "s7".to_owned(),
            key: "sect_7".to_owned(),
            name: "Weak Great".to_owned(),
            kind: Some("great".to_owned()),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.upsert_sect(
        s8,
        SectRecord {
            id: "s8".to_owned(),
            key: "sect_8".to_owned(),
            name: "Rising Minor".to_owned(),
            kind: Some("minor".to_owned()),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.ledger.seed_balance(&Holder::Sect(s7), 100.0);
    db.ledger.seed_balance(&Holder::Sect(s8), 200_000.0);
    let (wp, mut wrec) = make_person(next_pid, "S7_weak", true, 0);
    wrec.sect_id = Some("s7".to_owned());
    db.upsert_person(wp, wrec);
    next_pid += 1;
    for _ in 0..26 {
        let (pid, mut p) = make_person(next_pid, &format!("S8_{next_pid}"), true, 2);
        p.sect_id = Some("s8".to_owned());
        db.upsert_person(pid, p);
        next_pid += 1;
    }

    let (mut promoted_s8, mut demoted_s7) = (false, false);
    for yr in 1201..=1206 {
        let r = tick_annual_spring(&mut db, yr, 77, &cfg);
        if r.promoted_sects.contains(&s8) {
            promoted_s8 = true;
            assert_eq!(yr, 1203, "s8 should promote after 3 consecutive years");
        }
        if r.demoted_sects.contains(&s7) {
            demoted_s7 = true;
            assert_eq!(yr, 1205, "s7 should demote after 5 consecutive years");
        }
    }
    assert!(promoted_s8);
    assert!(demoted_s7);
    assert_eq!(db.sects.get(s8).expect("s8").kind.as_deref(), Some("great"));
    assert_eq!(db.sects.get(s7).expect("s7").kind.as_deref(), Some("minor"));

    // Coalition friction (#1 > 1.5 * #2).
    let no_heg = compute_coalition_friction(1200.0, 1000.0, &cfg);
    assert!(!no_heg.active);
    let heg = compute_coalition_friction(2000.0, 1000.0, &cfg);
    assert!(heg.active);
    assert!(heg.coalition_friction > 0.0);

    // Era score evaluation + transition after era_min_years.
    let scores = evaluate_era_scores(
        &EraScoreInput {
            active_wars: 5,
            deaths_viol_4s: 50,
            world_seed: 123,
            cur_era_id: "great_compact".to_owned(),
            ..EraScoreInput::default()
        },
        "",
        &cfg,
    );
    assert!(
        scores
            .get(&"warring_sects".to_owned())
            .copied()
            .unwrap_or(0.0)
            > 0.8
    );

    // Set start year back 80 years so forced_max_years transition triggers cleanly.
    let mut ledgers = db.world.w_world_ledgers.clone().unwrap_or_default();
    ledgers.insert(
        "active_era_id".to_owned(),
        Value::String("great_compact".to_owned()),
    );
    ledgers.insert("active_era_start_year".to_owned(), json!(1120));
    db.world.w_world_ledgers = Some(ledgers);
    let shift = tick_annual_spring(&mut db, 1207, 77, &cfg);
    assert!(shift.era_shifted_to.is_some());

    // Conserved ruin formation & delve (zero minting!).
    let ht_pid = PersonId::from_u32(1).unwrap();
    db.ledger.seed_balance(&Holder::Npc(ht_pid), 1000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 5000.0);
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);

    let rf = form_ruin(&mut db, "l1", "ht_fall", 1207, 0, Some(ht_pid), 600.0);
    assert!(rf.ok);
    let delve_actor = PersonId::from_u32(2).unwrap();
    let delve = resolve_ruin_delve(&mut db, &rf.ruin_id, delve_actor, Some("s1"), 700.0, &cfg);
    assert!(delve.ok);
    assert_eq!(delve.minted, 0.0);
    assert!((delve.from_stash - 600.0).abs() < 1e-9);
    assert!((delve.from_pool - 100.0).abs() < 1e-9);
    assert!(db.ledger_gap().abs() < 1e-5);

    // 5-year series downsampling preserves min(commons_min_cover).
    let mut series = serde_json::Map::new();
    let yrs: Vec<Value> = (1200..1410).map(|y| json!(y)).collect();
    let res: Vec<Value> = vec![json!(1); 210];
    let mut cov: Vec<Value> = vec![json!(2.5); 210];
    cov[2] = json!(0.75);
    series.insert("years".to_owned(), Value::Array(yrs));
    series.insert("resolution_years".to_owned(), Value::Array(res));
    series.insert("commons_min_cover".to_owned(), Value::Array(cov));
    downsample_annual_series(&mut series, 200, 250);
    let min_preserved = series["commons_min_cover"][0].as_f64().unwrap();
    assert!((min_preserved - 0.75).abs() < 1e-9);
    assert_eq!(series["resolution_years"][0].as_i64().unwrap(), 5);
}

#[test]
fn quests_interactions_scripted_evergreen_cast_life_and_markers() {
    let mut db = sample_db_with_people();
    let p1 = PersonId::from_u32(1).unwrap();
    let p2 = PersonId::from_u32(2).unwrap();
    let mut rng = GodotPcg32::from_seed(55);
    let mut claims = ActorClaims::new();

    // Quests: refresh -> accept -> advance -> deliver -> ledger gap 0.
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

    // Interaction verbs + haggle quote + co-reside + sworn help.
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
    assert_eq!(
        call_sworn_sibling_help(&mut db, p1, p3, 4805, 100.0).reason,
        "sworn_help_on_cooldown"
    );

    // Mercy & perk hooks from EventResolver.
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

    // Scripted beat + CastLife arrival + S8_marriages Y1200 S0 skip + Evergreen + S9/S10 markers.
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
            season: 0,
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

    // Story lifecycle start/advance/end.
    let mut lib = TemplateLibrary::default();
    lib.insert_story(StoryTemplate {
        id: "st_1".to_owned(),
        name: "Test Story".to_owned(),
        stages: vec![StoryStage {
            id: "stage_0".to_owned(),
            end_status: "done".to_owned(),
            ..StoryStage::default()
        }],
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

    // Exact S8..S10b hook pipeline order:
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
