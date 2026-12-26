//! Wave 14 Sub-Lane `4A` mandatory P1 regression tests (`P1-06..P1-12`).

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    CastLifeEventsDef, CastLifeScenarioDef, DataVal, EventFollowupRecord, GameData, MarketRecord,
    PersonRecord, PlaceRecord, RegionRecord, ScenarioOutcomeDef, SectRecord, TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::cast_life::arrivals::{
    CastArrivalDef, CourtshipArcDef, CourtshipStageRuntime, tick_s8_cast_life,
    tick_s8_cast_life_from_gd,
};
use sim_story::cast_life::marriages::{can_pair_marry, tick_s8_marriages};
use sim_story::data_cache::install_from_game_data;
use sim_story::events::gates::{EventGates, NpcSpec};
use sim_story::events::materialize::{can_pair_dao_lu_ex, dao_lu_attainable_ok};
use sim_story::events::pulse::{raise_hook_with_engine, tick_s8_event_engine};
use sim_story::events::stories::{
    ChoiceOutcome, EventChoice, EventEffect, EventTemplate, LiveEvent, StartStoryRequest,
    StoryStage, StoryStart, StoryTemplate, TemplateLibrary,
};
use sim_story::events::{EventEngine, EventEngineConfig, resolve_choice};
use sim_world::tick_ctx::{ActorClaims, TickCtx};
use sim_world::ties::{TiesConfig, run_s8b_ties};

type Res<T = ()> = Result<T, String>;

trait Must<T> {
    fn must(self, msg: &str) -> Res<T>;
}
impl<T> Must<T> for Option<T> {
    fn must(self, msg: &str) -> Res<T> {
        self.ok_or_else(|| msg.to_owned())
    }
}
impl<T, E: std::fmt::Display> Must<T> for Result<T, E> {
    fn must(self, msg: &str) -> Res<T> {
        self.map_err(|e| format!("{msg}: {e}"))
    }
}

fn nz(n: u32) -> std::num::NonZeroU32 {
    std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN)
}
fn pid(n: u32) -> PersonId {
    PersonId::new(nz(n))
}
fn plid(n: u32) -> PlaceId {
    PlaceId::new(nz(n))
}
fn sid(n: u32) -> SectId {
    SectId::new(nz(n))
}
fn rid(n: u32) -> RegionId {
    RegionId::new(nz(n))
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

fn make_person(n: u32, name: &str, gender: Option<&str>, realm: i64) -> PersonRecord {
    PersonRecord {
        id: pid(n).to_string(),
        name: name.to_owned(),
        alive: true,
        gender: gender.map(str::to_owned),
        realm_index: realm,
        age: 24.0,
        location_id: Some("l1".to_owned()),
        vitality: 1.0,
        ..PersonRecord::default()
    }
}

fn base_world() -> WorldDb {
    let mut db = WorldDb::new();
    for (n, cid) in [(1u32, 1i64), (2, 2)] {
        db.regions.insert_with_id(
            rid(n),
            RegionRecord {
                id: format!("r{n}"),
                name: format!("Region {n}"),
                continent_id: Some(cid),
                ..RegionRecord::default()
            },
        );
        db.places.insert_with_id(
            plid(n),
            PlaceRecord {
                id: format!("l{n}"),
                name: format!("Place {n}"),
                continent_id: Some(cid),
                region_id: Some(format!("r{n}")),
                sect_id: Some(format!("s{n}")),
                kind: Some("town".to_owned()),
                ..PlaceRecord::default()
            },
        );
        db.sects.insert_with_id(
            sid(n),
            SectRecord {
                id: format!("s{n}"),
                key: if n == 1 {
                    "alpha".to_owned()
                } else {
                    "beta".to_owned()
                },
                name: format!("Sect {n}"),
                status: Some("active".to_owned()),
                hq_place_id: Some(format!("l{n}")),
                region_id: Some(format!("r{n}")),
                ..SectRecord::default()
            },
        );
        let mut mf = OrdMap::new();
        mf.insert("regions".to_owned(), json!({ format!("r{n}"): true }));
        mf.insert(
            "classes".to_owned(),
            json!({ "herb": { "kind": "herb", "p": 1.0 } }),
        );
        db.markets.insert(
            format!("mk:s{n}"),
            MarketRecord {
                id: format!("mk:s{n}"),
                fields: mf,
            },
        );
    }
    let mut p1 = make_person(1, "Player", Some("male"), 0);
    p1.is_player = true;
    p1.sect_id = Some("s1".to_owned());
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger.seed_balance(&Holder::Sect(sid(1)), 400.0);
    db.ledger.seed_balance(&Holder::Sect(sid(2)), 400.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 1000.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s2".to_owned())), 1000.0);
    db.ledger.begin_season(&[pid(1)], &[sid(1), sid(2)]);
    db
}

/// `RC4A-P1-06`: NPC follow-up & story queue entries drain off-screen; NPC pulse vitality clamps
/// `>= 0.1` without death; NPC `relationship` enqueues soft tie leaving player `attitude` intact.
#[test]
fn rc4a_p1_06_npc_queue_drains_and_offscreen_pulses_safe() -> Res {
    let mut db = base_world();
    let mut npc = make_person(2, "Rival", Some("male"), 1);
    npc.attitude = Some(json!(25));
    db.upsert_person(pid(2), npc);
    let mut npc3 = make_person(3, "TargetNpc", Some("female"), 1);
    npc3.attitude = Some(json!(40));
    db.upsert_person(pid(3), npc3);
    db.ledger.seed_balance(&Holder::Npc(pid(2)), 50.0);
    db.ledger.seed_balance(&Holder::Npc(pid(3)), 50.0);

    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_npc_fu".to_owned(),
        kind: "followup".to_owned(),
        npc_capable: true,
        choices: vec![EventChoice {
            label: "Act".to_owned(),
            on_success: ChoiceOutcome {
                text: "done".to_owned(),
                effects: vec![EventEffect::SetFlag {
                    scope: "root".to_owned(),
                    name: "npc_fu_ran".to_owned(),
                    value: true,
                    ttl_seasons: None,
                }],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.insert_story(StoryTemplate {
        id: "st_npc".to_owned(),
        name: "NPC Arc".to_owned(),
        npc_capable: true,
        stages: vec![StoryStage {
            id: "s0".to_owned(),
            event_id: "ev_npc_st0".to_owned(),
            end_status: "done".to_owned(),
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_npc_st0".to_owned(),
        kind: "story".to_owned(),
        story_id: "st_npc".to_owned(),
        npc_capable: true,
        choices: vec![EventChoice {
            label: "Finish".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });

    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    db.event_store.set_followup(EventFollowupRecord {
        id: "fu_npc_1".to_owned(),
        event_id: "ev_npc_fu".to_owned(),
        root_id: "p2".to_owned(),
        scheduled_at: 4819,
        due_season: 4820,
        wait_seasons: 4,
        ..EventFollowupRecord::default()
    });
    let sres = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_npc",
            root_id: "p2",
            scopes: &OrdMap::new(),
            is_quest: false,
            year: 1205,
            season: 0,
            abs_season: 4820,
        },
    );
    assert!(sres.ok);

    let mut rng = GodotPcg32::from_seed(9);
    let mut ctx = make_ctx(1205, 0, 9, Some(pid(1)));
    let _ = tick_s8_event_engine(&mut db, &mut engine, &mut rng, &mut ctx);
    assert!(
        db.event_store.followups.get("fu_npc_1").is_none()
            && db.event_store.get_flag("flag:p2|npc_fu_ran").is_some(),
        "NPC follow-up must drain and execute instead of being deleted"
    );
    assert_eq!(
        db.event_store
            .stories
            .get(&sres.instance_id)
            .must("npc story")?
            .status,
        "done",
        "NPC story stage must drain and complete"
    );

    // Off-screen NPC pulse: lethal vitality loss clamps >= 0.1 and relationship enqueues soft_enmity.
    let ev_safe = LiveEvent {
        template_id: "ev_npc_safe".to_owned(),
        source: "npc".to_owned(),
        root_id: "p2".to_owned(),
        npc_id: "p3".to_owned(),
        choices: vec![EventChoice {
            label: "Clash".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::Custom {
                        effect_type: "khi_huyet_loss_pct".to_owned(),
                        payload: json!({ "amount": 150.0 }),
                    },
                    EventEffect::Custom {
                        effect_type: "relationship".to_owned(),
                        payload: json!({ "npc": "npc", "amount": -30 }),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out = resolve_choice(&mut db, &mut rng, &ev_safe, 0, 1205, 0, 4820);
    assert!(out.ok);
    let p2 = db.people.get(pid(2)).must("p2")?;
    assert!(p2.alive && (p2.vitality - 0.1).abs() < 1e-6);
    assert_eq!(
        sim_story::events::conditions_custom::attitude_of(db.people.get(pid(3)).must("p3")?),
        40,
        "off-screen NPC pulse must NOT corrupt target's player-facing attitude"
    );
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), 4820);
    let tie = db
        .tie_by_pair(pid(2), pid(3))
        .and_then(|tid| db.ties.get(tid))
        .must("NPC-NPC soft enmity tie")?;
    assert_eq!(
        tie.soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str),
        Some("enmity")
    );
    Ok(())
}

/// `RC4A-P1-07`: Failed explicit NPC bind aborts story stage & stage-0 without burning
/// `stage_fired`; follow-up binds explicit NPC and housekeeping sees story vars via `fu.chain_id`.
#[test]
fn rc4a_p1_07_failed_explicit_npc_bind_aborts_stage_and_followup_binds() -> Res {
    let mut db = base_world();
    let mut lib = TemplateLibrary::default();
    lib.insert_story(StoryTemplate {
        id: "st_bind".to_owned(),
        name: "Bind Test".to_owned(),
        start: StoryStart {
            mode: "hook".to_owned(),
            hook: "on_season_start".to_owned(),
            ..StoryStart::default()
        },
        stages: vec![StoryStage {
            id: "s0".to_owned(),
            event_id: "ev_need_missing".to_owned(),
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_need_missing".to_owned(),
        kind: "story".to_owned(),
        story_id: "st_bind".to_owned(),
        gates: EventGates {
            npc: NpcSpec {
                mode: "cast_key".to_owned(),
                cast_key: "nonexistent_cast".to_owned(),
                ..NpcSpec::default()
            },
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            label: "Ok".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_fu_bind".to_owned(),
        kind: "followup".to_owned(),
        conditions: sim_story::events::conditions::Condition::VarGte {
            name: "clue_n".to_owned(),
            value: 2,
        },
        gates: EventGates {
            npc: NpcSpec {
                mode: "cast_key".to_owned(),
                cast_key: "mentor_ck".to_owned(),
                ..NpcSpec::default()
            },
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            label: "Meet".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });

    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let ctx = make_ctx(1205, 0, 1, Some(pid(1)));

    // Stage-0 hook preflight aborts when explicit NPC bind fails.
    assert!(
        raise_hook_with_engine(&mut db, &mut engine, "on_season_start", "p1", "", &ctx).is_none()
    );

    // Direct start + queue drain aborts without burning `stage_fired`.
    let sres = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_bind",
            root_id: "p1",
            scopes: &OrdMap::new(),
            is_quest: false,
            year: 1205,
            season: 0,
            abs_season: 4820,
        },
    );
    assert!(sres.ok);
    let _ = engine.on_season_start(&mut db, "p1", 1205, 0, 4820);
    assert!(engine.drain_queue(&mut db, "p1", 1205, 0, 4820).is_none());
    assert!(
        db.event_store
            .stories
            .get(&sres.instance_id)
            .must("story")?
            .stage_fired
            .is_empty(),
        "failed explicit NPC bind must NOT burn stage_fired"
    );

    // Follow-up with story `chain_id` reads story var in housekeeping AND binds explicit NPC on drain.
    let chain_id = db
        .event_store
        .stories
        .get(&sres.instance_id)
        .must("story")?
        .chain_id
        .clone();
    db.event_store.set_flag(sim_data::EventFlagRecord {
        id: format!("var:{}|clue_n", sres.instance_id),
        kind: "var".to_owned(),
        scope_id: sres.instance_id.clone(),
        name: "clue_n".to_owned(),
        value: json!(3),
        expires_season: Some(-1),
        ..sim_data::EventFlagRecord::default()
    });
    let mut mentor = make_person(5, "Mentor", Some("female"), 2);
    mentor.cast_key = Some("mentor_ck".to_owned());
    db.upsert_person(pid(5), mentor);
    db.event_store.set_followup(EventFollowupRecord {
        id: "fu_chain_1".to_owned(),
        event_id: "ev_fu_bind".to_owned(),
        root_id: "p1".to_owned(),
        scheduled_at: 4819,
        due_season: 4820,
        wait_seasons: 4,
        chain_id,
        ..EventFollowupRecord::default()
    });
    let _ = engine.on_season_start(&mut db, "p1", 1205, 0, 4820);
    let ev = engine
        .drain_queue(&mut db, "p1", 1205, 0, 4820)
        .must("followup must see story var via chain_id and bind mentor_ck")?;
    assert_eq!(ev.npc_id, "p5");
    Ok(())
}

/// `RC4A-P1-08`: Base `attitude >= 60` applies in open sects, player `tong_chu`/elderly can pair,
/// and faded enmity (`soft_s == 0`) does not block Dao Companion pairing.
#[test]
fn rc4a_p1_08_dao_lu_event_gate_attitude_player_head_and_faded_enmity() -> Res {
    let mut db = base_world();
    let p1 = db.people.get_mut(pid(1)).must("p1")?;
    p1.sect_rank = Some("tong_chu".to_owned());
    p1.age = 115.0; // elderly visage for realm 0
    let mut p2 = make_person(2, "OpenPartner", Some("female"), 0);
    p2.attitude = Some(json!(20));
    db.upsert_person(pid(2), p2);

    assert!(!dao_lu_attainable_ok(
        &db,
        db.people.get(pid(1)).must("p1")?,
        db.people.get(pid(2)).must("p2")?
    ));
    db.people.get_mut(pid(2)).must("p2")?.attitude = Some(json!(60));
    assert!(dao_lu_attainable_ok(
        &db,
        db.people.get(pid(1)).must("p1")?,
        db.people.get(pid(2)).must("p2")?
    ));

    // Seed expired enmity tie (`last_s` very old -> `soft_s == 0`).
    db.world.w_clock = Some({
        let mut c = OrdMap::new();
        c.insert("year".to_owned(), json!(1250));
        c.insert("season_i".to_owned(), json!(0));
        c
    });
    db.ties.insert_with_id(
        TieId::new(nz(1)),
        TieRecord {
            id: "t1".to_owned(),
            a: "p1".to_owned(),
            b: "p2".to_owned(),
            soft: Some(json!({ "kind": "enmity", "s": 100, "last_s": 4000 })),
            ..TieRecord::default()
        },
    );
    db.rebuild_indices();
    assert!(
        can_pair_dao_lu_ex(
            &db,
            db.people.get(pid(1)).must("p1")?,
            db.people.get(pid(2)).must("p2")?,
            false
        ),
        "player tong_chu/elderly + faded enmity must be allowed to pair"
    );
    Ok(())
}

/// `RC4A-P1-09` (`IC-W14-M1-03`): Persisted `w_npc_arcs.actor_claims` blocks courtships,
/// courtship/scenario write canonical persisted claims, and stale claims release past `max_court`.
#[test]
fn rc4a_p1_09_courtship_and_scenario_claims_sync_with_db_and_release_past_cap() -> Res {
    let mut db = base_world();
    for (n, ck, g) in [
        (2u32, "ck_a", "male"),
        (3, "ck_b", "female"),
        (4, "ck_c", "male"),
        (5, "ck_d", "female"),
        (6, "ck_e", "male"),
        (7, "ck_f", "female"),
    ] {
        let mut p = make_person(n, &format!("Cast{n}"), Some(g), 1);
        p.cast_key = Some(ck.to_owned());
        db.upsert_person(pid(n), p);
    }

    // (a) Seed persisted claim on p2 -> courtship arc_1 must skip p2.
    let mut arcs = OrdMap::new();
    arcs.insert(
        "actor_claims".to_owned(),
        json!({
            "p2": { "owner": "scripted", "ref_id": "scripted:lock", "until_season": 4830 },
            "p6": { "owner": "cast_life", "ref_id": "cast_life:courtship:arc_stale", "until_season": 4830 },
            "p7": { "owner": "cast_life", "ref_id": "cast_life:courtship:arc_stale", "until_season": 4830 }
        }),
    );
    db.world.w_npc_arcs = Some(arcs);
    // Interrupt arc_stale by marrying p7 to p1, while stage > 0 was already stored.
    db.people.get_mut(pid(7)).must("p7")?.spouse_id = Some("p1".to_owned());
    let mut cl_state = OrdMap::new();
    cl_state.insert(
        "courtships".to_owned(),
        json!({ "arc_stale": { "stage": 1, "last_season": 4815 } }),
    );
    db.world.w_cast_life = Some(cl_state);

    let mk_arc = |id: &str, a: &str, b: &str| CourtshipArcDef {
        id: id.to_owned(),
        actor_a: a.to_owned(),
        actor_b: b.to_owned(),
        start_year: 1200,
        total_stages: 2,
        stages: vec![
            CourtshipStageRuntime {
                branches: vec![json!({ "branch_id": "b1", "text": "Meet" })],
                ..CourtshipStageRuntime::default()
            },
            CourtshipStageRuntime {
                branches: vec![
                    json!({ "branch_id": "b2", "outcome": "dao_lu", "grant_dao_lu": true }),
                ],
                ..CourtshipStageRuntime::default()
            },
        ],
        ..CourtshipArcDef::default()
    };
    let mut claims = ActorClaims::new();
    claims.upsert_from_db(pid(6), "cast_life:courtship:arc_stale", 4830);
    claims.upsert_from_db(pid(7), "cast_life:courtship:arc_stale", 4830);
    let mut ctx = make_ctx(1205, 0, 1, Some(pid(1)));

    // Use max_courtships_per_season = 1 via gd so arc_ok hits cap BEFORE arc_stale!
    let mut gd = GameData::default();
    let mut cl = CastLifeEventsDef {
        max_courtships_per_season: 1,
        max_scenarios_per_season: 1,
        featured_cast: vec!["ck_a".to_owned(), "ck_b".to_owned()],
        ..CastLifeEventsDef::default()
    };
    cl.scenarios.intern(
        "sc_claim".to_owned(),
        CastLifeScenarioDef {
            id: "sc_claim".to_owned(),
            category: "test".to_owned(),
            year_min: 1200,
            max_fires: 2,
            actors: vec![DataVal::Map(Box::new({
                let mut m = OrdMap::new();
                m.insert(
                    "cast_keys".to_owned(),
                    DataVal::List(vec![DataVal::Str("ck_b".to_owned())]),
                );
                m
            }))],
            outcomes: vec![ScenarioOutcomeDef {
                id: "ok".to_owned(),
                weight: 1.0,
                headline_en: "{a}".to_owned(),
                ..ScenarioOutcomeDef::default()
            }],
            ..CastLifeScenarioDef::default()
        },
    );
    gd.cast_life_events = cl;
    install_from_game_data(&gd);

    let res = tick_s8_cast_life(
        &mut db,
        &[] as &[CastArrivalDef],
        &[
            mk_arc("arc_blocked", "ck_a", "ck_b"),
            mk_arc("arc_ok", "ck_c", "ck_d"),
            mk_arc("arc_stale", "ck_e", "ck_f"),
        ],
        &mut claims,
        &mut ctx,
    );
    assert_eq!(res.advanced_courtships, vec!["arc_ok"]);
    let persisted = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
        .must("actor_claims")?;
    assert!(
        persisted.contains_key("p4") && persisted.contains_key("p5"),
        "courtship must persist claims"
    );
    assert!(
        persisted.contains_key("p3"),
        "scenario must persist claim for p3"
    );
    assert!(
        !persisted.contains_key("p6") && !claims.is_claimed(pid(6), None),
        "stale interrupted courtship claims must release even after hitting max_court cap"
    );
    let _ = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    Ok(())
}

/// `RC4A-P1-10`: Procedural marriages block warring sects, skip genderless NPCs, recover stale
/// `"married"` widows, and block incest via `children_of` even without `parent_id`.
#[test]
fn rc4a_p1_10_procedural_marriages_block_warring_sects_genderless_and_recover_widows() -> Res {
    let mut db = base_world();
    let mut wars = OrdMap::new();
    wars.insert(
        "wars".to_owned(),
        json!([{ "attacker": "s1", "defender": "s2", "status": "active" }]),
    );
    db.world.w_wars = Some(wars);

    let mut m_war = make_person(2, "WarMan", Some("male"), 1);
    m_war.sect_id = Some("s1".to_owned());
    let mut f_war = make_person(3, "WarWoman", Some("female"), 1);
    f_war.sect_id = Some("s2".to_owned());
    let mut genderless = make_person(4, "NoGender", None, 1);
    genderless.sect_id = Some("s2".to_owned());
    let mut widow = make_person(5, "StaleWidow", Some("female"), 1);
    widow.marital_status = Some("married".to_owned());
    widow.spouse_id = None;
    widow.sect_id = Some("s1".to_owned());

    db.upsert_person(pid(2), m_war);
    db.upsert_person(pid(3), f_war);
    db.upsert_person(pid(4), genderless);
    db.upsert_person(pid(5), widow);

    assert!(!can_pair_marry(&db, pid(2), pid(3), Some(pid(1))));
    let mut rng = GodotPcg32::from_seed(7);
    let mut ctx = make_ctx(1205, 0, 7, Some(pid(1)));
    let res = tick_s8_marriages(&mut db, &mut rng, &mut ctx);
    assert!(
        !res.pairs.contains(&(pid(2), pid(3))) && !res.pairs.contains(&(pid(3), pid(2))),
        "warring-sect enemies must not be procedurally married"
    );
    assert!(
        !res.pairs.iter().any(|&(a, b)| a == pid(4) || b == pid(4)),
        "genderless NPC must never be paired"
    );
    let p5_ms = db.people.get(pid(5)).must("p5")?.marital_status.as_deref();
    assert!(
        p5_ms == Some("widowed_open")
            || res.pairs.contains(&(pid(2), pid(5)))
            || res.pairs.contains(&(pid(5), pid(2))),
        "stale married widow must recover to widowed_open and enter pool"
    );

    let mut dad = make_person(6, "Dad", Some("male"), 1);
    dad.extras.insert("children".to_owned(), json!(["p7"]));
    let daughter = make_person(7, "Daughter", Some("female"), 1);
    db.upsert_person(pid(6), dad);
    db.upsert_person(pid(7), daughter);
    assert!(!can_pair_marry(&db, pid(6), pid(7), Some(pid(1))));
    Ok(())
}
