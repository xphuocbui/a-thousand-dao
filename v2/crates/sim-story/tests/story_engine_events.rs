//! Integration tests for `sim-story` events, sworn-sibling arc guards, `S8_3_agency`,
//! and `S10b_dynamic_ages` (split from `story_engine.rs` to stay `<= 780` LOC — `RC04-P3-01`).

use serde_json::{Value, json};
use sim_core::{OrdMap, PersonId, PlaceId, SectId, TieId, fnv1a_64_str};
use sim_data::{EventFollowupRecord, GameData, PersonRecord, PlaceRecord, SectRecord, TieRecord};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::agency::{
    AgencyConfig, ArcDuelRequest, DynamicAgesConfig, EraScoreInput, agent_phase_id,
    compute_coalition_friction, derived_floor, downsample_annual_series, effective_tier,
    evaluate_era_scores, form_ruin, is_protected_sworn_sibling_pair, resolve_arc_duel,
    resolve_ruin_delve, should_demote, tick_annual_spring, tick_s8_3_agency,
};
use sim_story::events::{
    EventChoice, EventEngine, EventEngineConfig, EventTemplate, QueuedEvent, TemplateLibrary,
};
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

#[test]
fn dead_npc_followup_is_refused_across_all_paths() {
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

    let (lines, cancelled, _) = engine.on_season_start(&mut db, "p1", 1200, 1, 4801);
    assert_eq!(cancelled, 1);
    assert!(lines[0].contains("died"));
    assert!(db.event_store.followups.get(&"u1".to_owned()).is_none());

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
        root_id: "p1".to_owned(),
        followup_id: "u2".to_owned(),
        story_instance_id: String::new(),
        hook_id: String::new(),
        npc_id: String::new(),
        hook_payload: None,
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
                base_fatal_prob: 1.0,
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

    assert_eq!(agent_phase_id("p10"), agent_phase_id("p10"));
    assert_ne!(agent_phase_id("p10"), agent_phase_id("p11"));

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
    for idx in 0..26 {
        let realm = if idx < 6 { 3 } else { 2 };
        let (pid, mut p) = make_person(next_pid, &format!("S8_{next_pid}"), true, realm);
        p.sect_id = Some("s8".to_owned());
        db.upsert_person(pid, p);
        if idx == 0
            && let Some(s) = db.sects.get_mut(s8)
        {
            s.leader_id = Some(pid.to_string());
        }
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

    assert!(!compute_coalition_friction(1200.0, 1000.0, &cfg).active);
    let heg = compute_coalition_friction(2000.0, 1000.0, &cfg);
    assert!(heg.active && heg.coalition_friction > 0.0);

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

    let mut ledgers = db.world.w_world_ledgers.clone().unwrap_or_default();
    ledgers.insert(
        "active_era_id".to_owned(),
        Value::String("great_compact".to_owned()),
    );
    ledgers.insert("active_era_start_year".to_owned(), json!(1120));
    db.world.w_world_ledgers = Some(ledgers);
    assert!(
        tick_annual_spring(&mut db, 1207, 77, &cfg)
            .era_shifted_to
            .is_some()
    );

    let ht_pid = PersonId::from_u32(1).unwrap();
    db.ledger.seed_balance(&Holder::Npc(ht_pid), 1000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 5000.0);
    let people_order: Vec<PersonId> = db.people.iter().map(|(id, _)| id).collect();
    let sect_order: Vec<SectId> = db.sects.iter().map(|(id, _)| id).collect();
    db.ledger.begin_season(&people_order, &sect_order);

    let rf = form_ruin(&mut db, "l1", "ht_fall", 1207, 0, Some(ht_pid), 600.0);
    assert!(rf.ok);
    let delve = resolve_ruin_delve(
        &mut db,
        &rf.ruin_id,
        PersonId::from_u32(2).unwrap(),
        Some("s1"),
        700.0,
        &cfg,
    );
    assert!(delve.ok);
    assert_eq!(delve.minted, 0.0);
    assert!((delve.from_stash - 600.0).abs() < 1e-9);
    assert!((delve.from_pool - 100.0).abs() < 1e-9);
    assert!(db.ledger_gap().abs() < 1e-5);

    let mut series = serde_json::Map::new();
    let yrs: Vec<Value> = (1200..1410).map(|y| json!(y)).collect();
    let res: Vec<Value> = vec![json!(1); 210];
    let mut cov: Vec<Value> = vec![json!(2.5); 210];
    cov[2] = json!(0.75);
    series.insert("years".to_owned(), Value::Array(yrs));
    series.insert("resolution_years".to_owned(), Value::Array(res));
    series.insert("commons_min_cover".to_owned(), Value::Array(cov));
    downsample_annual_series(&mut series, 200, 250);
    assert!((series["commons_min_cover"][0].as_f64().unwrap() - 0.75).abs() < 1e-9);
    assert_eq!(series["resolution_years"][0].as_i64().unwrap(), 5);
}

#[test]
fn wave12_4a_p0_and_conservation_regressions() {
    use sim_story::events::{EventEffect, LiveEvent, resolve_choice};

    let mut db = WorldDb::new();
    let (p1, r1) = make_person(1, "Hero", true, 1);
    db.upsert_person(p1, r1);
    db.places.insert(
        PlaceId::from_u32(1).unwrap(),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Market Town".to_owned(),
            region_id: Some("r1".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.sects.insert(
        SectId::from_u32(1).unwrap(),
        SectRecord {
            id: "s1".to_owned(),
            key: "alpha".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert(
        SectId::from_u32(2).unwrap(),
        SectRecord {
            id: "s2".to_owned(),
            key: "beta".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.markets.insert(
        "mk:s1".to_owned(),
        sim_data::MarketRecord {
            id: "mk:s1".to_owned(),
            fields: {
                let mut m = OrdMap::new();
                m.insert("regions".to_owned(), json!({ "r1": true }));
                m
            },
        },
    );
    db.ledger.set_player_id_raw(Some(p1));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 200.0);
    db.ledger.begin_season(
        &[p1],
        &[SectId::from_u32(1).unwrap(), SectId::from_u32(2).unwrap()],
    );

    // RC504-P0-03: abs_season_of_db returns 0 when w_clock is absent.
    assert_eq!(sim_story::story_facts::abs_season_of_db(&db), 0);

    // RC504-P0-04 + RC504-P1-01: "commons" debits/credits Holder::Pool("s1"), never "pool:mk:s1",
    // and positive routed rewards conserve from counterparty without net minting.
    let pay_ev = LiveEvent {
        template_id: "ev_commons_pay".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Donate".to_owned(),
            stone_cost: 50.0,
            stone_cost_source: "commons".to_owned(),
            on_success: sim_story::events::ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::StonesDelta {
                    amount: 120.0,
                    cause: "commons".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut rng = sim_core::GodotPcg32::keyed(42, "w12_4a");
    let out = resolve_choice(&mut db, &mut rng, &pay_ev, 0, 1205, 0, 4820);
    assert!(out.ok);
    assert!(
        (db.ledger
            .balance(&Holder::Pool(MarketKey("mk:s1".to_owned()))))
        .abs()
            < 1e-9
    );
    assert!((db.ledger.balance(&Holder::Pool(MarketKey("s1".to_owned()))) - 130.0).abs() < 1e-9);
    assert!((db.ledger.balance(&Holder::Player) - 570.0).abs() < 1e-9);
    assert!(db.ledger_gap().abs() < 1e-5);

    // RC504-P1-15: grudge_delta clamps to canonical [-100.0, 0.0] with negative sign convention.
    sim_story::scripted::apply_pairwise_sect_change_ex(
        &mut db, "alpha", "beta", 0.0, 20.0, None, None,
    );
    let g1 = db
        .sects
        .get(SectId::from_u32(1).unwrap())
        .and_then(|s| s.grudge.as_ref())
        .and_then(|m| m.get("s2"))
        .and_then(Value::as_f64)
        .unwrap();
    assert!((g1 + 20.0).abs() < 1e-9);
    sim_story::scripted::apply_pairwise_sect_change_ex(
        &mut db, "alpha", "beta", 0.0, -10.0, None, None,
    );
    let g2 = db
        .sects
        .get(SectId::from_u32(1).unwrap())
        .and_then(|s| s.grudge.as_ref())
        .and_then(|m| m.get("s2"))
        .and_then(Value::as_f64)
        .unwrap();
    assert!((g2 + 10.0).abs() < 1e-9);
}
