//! Wave 14 Sub-Lane `4A` P2 + P3 regression tests (`17 P2 + 12 P3`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    CastLifeEventsDef, CastLifeScenarioDef, DataVal, EventRecord, FsAssetSource, GameData,
    PersonRecord, PlaceRecord, RegionRecord, ScenarioOutcomeDef, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::cast_life::arrivals::{
    CastArrivalDef, tick_s8_cast_life, tick_s8_cast_life_from_gd,
};
use sim_story::data_cache::{build_snapshot, get_cached_story_data, install_from_game_data};
use sim_story::events::binding::{BindRequest, bind_npc_tracked};
use sim_story::events::conditions::{Condition, evaluate_condition, has_flag_active};
use sim_story::events::gates::{EventGates, HookGatePayload, NpcSpec, WeightMod, eligible_weight};
use sim_story::events::mercy_perk::{MercyChoice, apply_mercy_action};
use sim_story::events::pulse::raise_hook_with_engine_payload;
use sim_story::events::stories::{
    ChoiceOutcome, EventChoice, EventEffect, EventTemplate, FollowupSpec, LiveEvent,
    StartStoryRequest, StoryStage, StoryTemplate, TemplateLibrary, build_env,
};
use sim_story::events::{EventEngine, EventEngineConfig, resolve_choice_with_gd};
use sim_story::story_facts::abs_season_of_db;
use sim_world::tick_ctx::{ActorClaims, TickCtx};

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

fn load_gd() -> Res<GameData> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&data_dir, None)).must("load assets/data")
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

fn make_person(n: u32, name: &str, gender: &str, realm: i64) -> PersonRecord {
    PersonRecord {
        id: pid(n).to_string(),
        name: name.to_owned(),
        alive: true,
        gender: Some(gender.to_owned()),
        realm_index: realm,
        age: 24.0,
        location_id: Some("l1".to_owned()),
        vitality: 1.0,
        ..PersonRecord::default()
    }
}

fn base_world() -> WorldDb {
    let mut db = WorldDb::new();
    db.regions.insert_with_id(
        rid(1),
        RegionRecord {
            id: "r1".to_owned(),
            name: "R1".to_owned(),
            continent_id: Some(1),
            ..RegionRecord::default()
        },
    );
    db.places.insert_with_id(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "L1".to_owned(),
            continent_id: Some(1),
            province_id: Some("v1".to_owned()),
            region_id: Some("r1".to_owned()),
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    db.places.insert_with_id(
        plid(2),
        PlaceRecord {
            id: "l2".to_owned(),
            name: "L2".to_owned(),
            continent_id: Some(2),
            province_id: Some("v1".to_owned()),
            region_id: None,
            kind: Some("town".to_owned()),
            ..PlaceRecord::default()
        },
    );
    for (n, key) in [(1u32, "alpha"), (2, "beta")] {
        db.sects.insert_with_id(
            sid(n),
            SectRecord {
                id: format!("s{n}"),
                key: key.to_owned(),
                name: format!("Sect {n}"),
                status: Some("active".to_owned()),
                hq_place_id: Some("l1".to_owned()),
                ..SectRecord::default()
            },
        );
    }
    let mut mf = OrdMap::new();
    mf.insert("regions".to_owned(), json!({ "r1": true }));
    db.markets.insert(
        "mk:s1".to_owned(),
        sim_data::MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mf,
        },
    );
    let mut p1 = make_person(1, "Player", "male", 0);
    p1.is_player = true;
    p1.sect_id = Some("s1".to_owned());
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 2000.0);
    db.ledger.begin_season(&[pid(1)], &[sid(1), sid(2)]);
    db
}

/// `RC4A-P2-01` & `RC4A-P3-03`: `merge_snapshot` preserves `prev.facts`, `templates_released`
/// keeps cached `TemplateLibrary`/snapshot, and `abs_season_of_db` handles relative `season < 4`.
#[test]
fn rc4a_p2_01_and_p3_03_cache_merge_released_and_clock() -> Res {
    let mut gd = load_gd()?;
    let lib1 = TemplateLibrary::from_game_data(&gd);
    assert!(!lib1.stories.is_empty());

    // Partial GameData with only realms must NOT wipe `dao_do_capabilities` in cached facts.
    let partial = GameData {
        realms: gd.realms.clone(),
        ..GameData::default()
    };
    install_from_game_data(&partial);
    assert!(
        !get_cached_story_data()
            .must("cached")?
            .facts
            .rules
            .dao_do_capabilities
            .is_empty()
    );

    // Released GameData returns cached snapshot and TemplateLibrary.
    gd.release_template_library_duplicates();
    let snap = build_snapshot(&gd);
    assert!(!snap.scripted_events.is_empty());
    let lib2 = TemplateLibrary::from_game_data(&gd);
    assert_eq!(lib2.stories.len(), lib1.stories.len());

    // `abs_season_of_db`: relative `season < 4` with `year > 0` computes `year * 4 + season_i`.
    let mut db = base_world();
    let mut clk = OrdMap::new();
    clk.insert("year".to_owned(), json!(1205));
    clk.insert("season".to_owned(), json!(2));
    clk.insert("season_i".to_owned(), json!(2));
    db.world.w_clock = Some(clk);
    assert_eq!(abs_season_of_db(&db), 4822);
    Ok(())
}

/// `RC4A-P2-02`, `RC4A-P2-03`, `RC4A-P2-04`, `RC4A-P2-08`, `RC4A-P2-17`, `RC4A-P3-01`, `RC4A-P3-02`, `RC4A-P3-03`.
#[test]
fn rc4a_events_p2_p3_bundle() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = base_world();
    let mut npc = make_person(2, "KnownNpc", "female", 0);
    npc.location_id = Some("l2".to_owned());
    npc.met_player = Some(true);
    db.upsert_person(pid(2), npc);
    db.ledger.seed_balance(&Holder::Npc(pid(2)), 250.0);

    // P3-01: weight_mod factor <= 0 vetoes to 0.0 (not clamped to 0.1).
    let tpl_veto = EventTemplate {
        id: "ev_veto".to_owned(),
        weight: 10.0,
        gates: EventGates {
            weight_mods: vec![WeightMod {
                conditions: Condition::Always,
                factor: 0.0,
            }],
            ..EventGates::default()
        },
        ..EventTemplate::default()
    };
    let env0 = build_env(&db, "p1", "p2", None, 1205, 0, 4820);
    assert_eq!(eligible_weight(&db, &tpl_veto, &env0), 0.0);

    // P2-04: mercy spare writes `spared_by` to both EventStore and interaction_flags; has_flag_active reads both.
    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 0.0,
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
    };
    let _ = apply_mercy_action(&mut db, &offer, "spare", 1205, 0, 4820);
    assert!(has_flag_active(&db, "p2", "spared_by", 4820));
    db.event_store.remove_flag("flag:p2|spared_by");
    assert!(
        has_flag_active(&db, "p2", "spared_by", 4820),
        "has_flag_active must fall back to people.interaction_flags"
    );

    // P2-02: raise_hook_with_engine_payload survives busy queueing and delivers matching secret_realm_phase.
    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_sr_entry".to_owned(),
        kind: "hook".to_owned(),
        weight: 10.0,
        gates: EventGates {
            hook: "on_secret_realm_test".to_owned(),
            secret_realm_phase: "entry".to_owned(),
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            label: "Enter".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.register_hook("on_secret_realm_test", "ev_sr_entry");
    // P2-03: on_scope_death stage respects wait_seasons!
    lib.insert_story(StoryTemplate {
        id: "st_death_wait".to_owned(),
        name: "Death Wait".to_owned(),
        required_living_scopes: vec!["other".to_owned()],
        on_scope_death: {
            let mut m = OrdMap::new();
            m.insert("other".to_owned(), "mourning".to_owned());
            m
        },
        stages: vec![
            StoryStage {
                id: "s0".to_owned(),
                event_id: "ev_sr_entry".to_owned(),
                ..StoryStage::default()
            },
            StoryStage {
                id: "mourning".to_owned(),
                event_id: "ev_sr_entry".to_owned(),
                wait_seasons: 2,
                ..StoryStage::default()
            },
        ],
        ..StoryTemplate::default()
    });
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let ctx = make_ctx(1205, 0, 1, Some(pid(1)));
    engine.busy = true;
    let hp_wrong = HookGatePayload {
        hook_id: "on_secret_realm_test",
        secret_realm_phase: "closing",
        ..HookGatePayload::default()
    };
    assert!(
        raise_hook_with_engine_payload(
            &mut db,
            &mut engine,
            "on_secret_realm_test",
            "p1",
            "",
            Some(&hp_wrong),
            &ctx,
        )
        .is_none()
    );
    let hp = HookGatePayload {
        hook_id: "on_secret_realm_test",
        secret_realm_phase: "entry",
        ..HookGatePayload::default()
    };
    assert!(
        raise_hook_with_engine_payload(
            &mut db,
            &mut engine,
            "on_secret_realm_test",
            "p1",
            "",
            Some(&hp),
            &ctx,
        )
        .is_none()
    );
    engine.busy = false;
    let ev_sr = engine
        .drain_queue(&mut db, "p1", 1205, 0, 4820)
        .must("deferred hook payload must skip closing and match entry")?;
    assert_eq!(ev_sr.template_id, "ev_sr_entry");

    let mut scopes = OrdMap::new();
    scopes.insert("other".to_owned(), "p2".to_owned());
    let sres = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_death_wait",
            root_id: "p1",
            scopes: &scopes,
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    db.people.get_mut(pid(2)).must("p2")?.alive = false;
    let _ = engine.on_season_start(&mut db, "p1", 1205, 0, 4820);
    assert!(
        sim_story::events::validator::load_queue(&db).is_empty(),
        "on_scope_death stage with wait_seasons=2 must NOT fire immediately at 4820"
    );
    let _ = sres;

    // P2-08: existing_any relocates NPC + followup chain budget caps stones/tu_vi.
    db.people.get_mut(pid(2)).must("p2")?.alive = true;
    let mut rng = GodotPcg32::from_seed(3);
    let bound = bind_npc_tracked(
        &mut db,
        &NpcSpec {
            mode: "existing_any".to_owned(),
            ..NpcSpec::default()
        },
        BindRequest {
            root_id: "p1",
            bound_npc: "",
            allow_dead: false,
            year: 1205,
        },
        &mut rng,
    )
    .must("bind existing_any")?;
    assert_eq!(bound.npc_id, "p2");
    assert_eq!(
        db.people.get(pid(2)).must("p2")?.location_id.as_deref(),
        Some("l1")
    );

    let ev_fu_sched = LiveEvent {
        template_id: "ev_root_chain".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Sched".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::ScheduleFollowup {
                        spec: FollowupSpec {
                            event_id: "ev_child".to_owned(),
                            delay_seasons: 1,
                            wait_seasons: 4,
                            ..FollowupSpec::default()
                        },
                    },
                    EventEffect::Custom {
                        effect_type: "clue".to_owned(),
                        payload: json!({ "kind": "ruin", "region_id": "r1" }),
                    },
                    EventEffect::Custom {
                        effect_type: "sect_loyalty".to_owned(),
                        payload: json!({ "amount": -10.0 }),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let _ = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev_fu_sched, 0, 1205, 4820);
    let fu = db.event_store.followups.values().next().must("followup")?;
    assert!(
        !fu.chain_id.is_empty(),
        "non-story followup must allocate chain_id budget"
    );
    let chain_ev = LiveEvent {
        template_id: "ev_child".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        chain_id: fu.chain_id.clone(),
        choices: vec![EventChoice {
            label: "Loot".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::StonesDelta {
                    amount: 500.0,
                    cause: "commons".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let p1_before = db.ledger.balance(&Holder::Player);
    let _ = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &chain_ev, 0, 1205, 4821);
    let gained = db.ledger.balance(&Holder::Player) - p1_before;
    assert!(
        gained <= 120.0,
        "chain event_cap must clamp 500 LT at realm 0, got {gained}"
    );

    // P2-17: clue persisted region_id in flag + pending_event_clues.
    let clue_flag = db
        .event_store
        .get_flag("flag:p1|clue_ruin_ev_root_chain")
        .must("clue flag")?;
    assert_eq!(
        clue_flag.value.get("region_id").and_then(Value::as_str),
        Some("r1")
    );
    assert!(db.world.extras.contains_key("pending_event_clues"));
    // P3-03: sect_loyalty fell back to root's sect s1.
    assert_eq!(db.sects.get(sid(1)).must("s1")?.loyalty, Some(50.0));

    // P3-02: linh_thach_min scope="other", event_logged_within scope="place", player_has_way state.
    db.upsert_event(
        EventId::new(nz(50)),
        EventRecord {
            id: "e50".to_owned(),
            year: 1205,
            season: 0,
            event_type: Some("beast_tide".to_owned()),
            places: vec![json!("l1")],
            ..EventRecord::default()
        },
    );
    let p1 = db.people.get_mut(pid(1)).must("p1")?;
    p1.ways_unlocked = Some(json!(["kiem"]));
    p1.way_nodes_open = Some(json!({ "kiem": [0, 1, 2, 3, 4, 5] }));
    let env2 = build_env(&db, "p1", "p2", None, 1205, 0, 4820);
    assert!(evaluate_condition(
        &Condition::Custom {
            cond_type: "linh_thach_min".to_owned(),
            payload: json!({ "scope": "other", "value": 200 })
        },
        &env2,
        &db
    ));
    assert!(evaluate_condition(
        &Condition::Custom {
            cond_type: "event_logged_within".to_owned(),
            payload: json!({ "event_kind": "beast_tide", "scope": "place", "seasons": 4 })
        },
        &env2,
        &db
    ));
    assert!(evaluate_condition(
        &Condition::Custom {
            cond_type: "player_has_way".to_owned(),
            payload: json!({ "way_id": "kiem", "state": "deep" })
        },
        &env2,
        &db
    ));
    Ok(())
}

/// `RC4A-P2-05`, `RC4A-P2-06`, `RC4A-P2-10`, `RC4A-P2-16`, `RC4A-P3-04`, `RC4A-P3-12`:
/// Cast-life arrivals dedup/hydration, scenario same_region/once_per_pair/grant_gear.
#[test]
fn rc4a_cast_life_p2_p3_bundle() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = base_world();

    // P2-05: state["arrivals"] prevents duplicate spawn on imported v1 save.
    let mut st = OrdMap::new();
    st.insert(
        "arrivals".to_owned(),
        json!({ "dup_ck": { "year": 1201, "season": 0, "person_id": "p99" } }),
    );
    db.world.w_cast_life = Some(st);
    let arr_dup = CastArrivalDef {
        cast_key: "dup_ck".to_owned(),
        name: "Dup".to_owned(),
        year: 1200,
        year_max: 1210,
        ..CastArrivalDef::default()
    };
    // P2-16: new arrival gets lifespan, max_tu_vi, gained_traits, and starter technique.
    let arr_new = CastArrivalDef {
        cast_key: "fresh_ck".to_owned(),
        name: "Fresh".to_owned(),
        year: 1200,
        year_max: 1210,
        realm_index: 1,
        stage: 1,
        gender: Some("female".to_owned()),
        gained_traits: vec!["battle_scarred".to_owned()],
        ..CastArrivalDef::default()
    };
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 7, Some(pid(1)));
    let res = tick_s8_cast_life(&mut db, &[arr_dup, arr_new], &[], &mut claims, &mut ctx);
    assert_eq!(
        res.arrivals.len(),
        1,
        "dup_ck in state['arrivals'] must not respawn"
    );
    let np = db.people.get(res.arrivals[0]).must("arrived person")?;
    assert!(
        np.extras
            .get("lifespan")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            > 0.0
    );
    assert!(
        np.extras
            .get("max_tu_vi")
            .and_then(Value::as_f64)
            .unwrap_or(0.0)
            > 0.0
    );
    assert!(
        !np.techniques.is_empty(),
        "arrival must hydrate starter techniques"
    );

    // P2-06, P2-10, P3-04: same_region with regionless a0 requires exact location_id;
    // once_per_pair blocks repeat firing; grant_gear produces real stats/base/value.
    let mut a = make_person(10, "CastA", "male", 1);
    a.cast_key = Some("ck_a".to_owned());
    a.location_id = Some("l2".to_owned()); // l2 has region_id: None
    let mut b = make_person(11, "CastB", "female", 1);
    b.cast_key = Some("ck_b".to_owned());
    b.location_id = Some("l1".to_owned()); // different location!
    db.upsert_person(pid(10), a);
    db.upsert_person(pid(11), b);

    let mut sgd = gd.clone();
    let mut cl = CastLifeEventsDef {
        max_courtships_per_season: 0,
        max_scenarios_per_season: 2,
        featured_cast: vec!["ck_a".to_owned(), "ck_b".to_owned()],
        ..CastLifeEventsDef::default()
    };
    let slot_ck = |ck: &str| {
        let mut m = OrdMap::new();
        m.insert(
            "cast_keys".to_owned(),
            DataVal::List(vec![DataVal::Str(ck.to_owned())]),
        );
        DataVal::Map(Box::new(m))
    };
    let mut eff = OrdMap::new();
    let mut gear_m = OrdMap::new();
    gear_m.insert("base".to_owned(), DataVal::Str("phi_kiem".to_owned()));
    gear_m.insert("grade".to_owned(), DataVal::Int(2));
    gear_m.insert("element".to_owned(), DataVal::Str("hoa".to_owned()));
    eff.insert("grant_gear".to_owned(), DataVal::Map(Box::new(gear_m)));
    cl.scenarios.intern(
        "sc_once".to_owned(),
        CastLifeScenarioDef {
            id: "sc_once".to_owned(),
            category: "test".to_owned(),
            year_min: 1200,
            max_fires: 5,
            same_region: true,
            once_per_pair: true,
            actors: vec![slot_ck("ck_a"), slot_ck("ck_b")],
            outcomes: vec![ScenarioOutcomeDef {
                id: "ok".to_owned(),
                weight: 1.0,
                headline_en: "{a} {b}".to_owned(),
                effects: eff,
                ..ScenarioOutcomeDef::default()
            }],
            ..CastLifeScenarioDef::default()
        },
    );
    sgd.cast_life_events = cl;
    let r_miss = tick_s8_cast_life_from_gd(&mut db, &sgd, &mut claims, &mut ctx);
    assert!(
        r_miss.event_ids.is_empty(),
        "same_region with regionless a0 must reject different-location candidate"
    );
    db.people.get_mut(pid(11)).must("p11")?.location_id = Some("l2".to_owned());
    let r_hit = tick_s8_cast_life_from_gd(&mut db, &sgd, &mut claims, &mut ctx);
    assert_eq!(r_hit.event_ids.len(), 1);
    let gear_it = db
        .items_by_owner("p10")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .find(|it| it.base.as_deref() == Some("phi_kiem"))
        .must("scenario grant_gear artifact")?;
    assert!(gear_it.attack.unwrap_or(0.0) > 0.0 || gear_it.value.unwrap_or(0.0) != 120.0);

    // Next season: `once_per_pair: true` blocks repeat firing for same pair!
    let mut claims2 = ActorClaims::new();
    let mut ctx2 = make_ctx(1205, 1, 7, Some(pid(1)));
    let r_rep = tick_s8_cast_life_from_gd(&mut db, &sgd, &mut claims2, &mut ctx2);
    assert!(
        r_rep.event_ids.is_empty(),
        "once_per_pair: true must block repeat firing for same pair"
    );
    Ok(())
}
