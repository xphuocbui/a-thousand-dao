//! Wave 13 Sub-Lane `4A` mandatory regression tests (Event Engine, LT Conservation,
//! Evade Checks, `tu_vi_step_plan`, `plan_herb`, Busy Hook Queueing, Story Anchor `"other"`,
//! Per-Realm Item Caps, `bind_npc` Rollback, and Custom Conditions).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    RegionRecord, SectRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::data_cache::install_from_game_data;
use sim_story::events::conditions_items::missing_breakthrough_herb;
use sim_story::events::convert::convert_effect;
use sim_story::events::gates::{EventGates, NpcSpec};
use sim_story::events::mercy_perk::{MercyChoice, choose_mercy};
use sim_story::events::pulse::{raise_hook_with_engine, roll_player_pulse};
use sim_story::events::stories::{
    ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventTemplate, LiveEvent,
    StartStoryRequest, StoryStage, StoryTemplate, TemplateLibrary, materialize_event,
};
use sim_story::events::{EventEngine, EventEngineConfig, resolve_choice, resolve_choice_with_gd};
use sim_world::tick_ctx::TickCtx;
use sim_world::ties::{TiesConfig, run_s8b_ties};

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

fn try_load_real_gd() -> Option<GameData> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&data_dir, None)).ok()
}

fn market_world() -> WorldDb {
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
            name: "Market Town".to_owned(),
            region_id: Some("r1".to_owned()),
            kind: Some("town".to_owned()),
            danger: Some(2.0),
            ..PlaceRecord::default()
        },
    );
    db.sects.insert_with_id(
        sid(1),
        SectRecord {
            id: "s1".to_owned(),
            key: "alpha".to_owned(),
            name: "Alpha".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    db.sects.insert_with_id(
        sid(2),
        SectRecord {
            id: "s2".to_owned(),
            key: "beta".to_owned(),
            name: "Beta".to_owned(),
            status: Some("active".to_owned()),
            ..SectRecord::default()
        },
    );
    let mut mfields = OrdMap::new();
    mfields.insert("regions".to_owned(), json!({ "r1": true }));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mfields,
        },
    );
    db.upsert_person(
        pid(1),
        PersonRecord {
            id: "p1".to_owned(),
            name: "Player".to_owned(),
            alive: true,
            is_player: true,
            realm_index: 0,
            stage: 0,
            level: 1,
            level_peak: 1,
            age: 22.0,
            location_id: Some("l1".to_owned()),
            sect_id: Some("s1".to_owned()),
            sect_rank: Some("ngoai_mon".to_owned()),
            vitality: 1.0,
            ..PersonRecord::default()
        },
    );
    db.upsert_person(
        pid(2),
        PersonRecord {
            id: "p2".to_owned(),
            name: "Counterpart".to_owned(),
            alive: true,
            realm_index: 1,
            age: 25.0,
            location_id: Some("l1".to_owned()),
            sect_id: Some("s2".to_owned()),
            vitality: 1.0,
            ..PersonRecord::default()
        },
    );
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    db.ledger.seed_balance(&Holder::Npc(pid(2)), 100.0);
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 1000.0);
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("s1".to_owned())), 200.0);
    db.ledger.begin_season(&[pid(1), pid(2)], &[sid(1), sid(2)]);
    db
}

/// `RC6-04-P0-02`: Omitted-source `linh_thach_budget` / cost, negative `StonesDelta`, and
/// `choose_mercy` all route to `Pool`/`Stash`/`Npc` (`0` mint/burn, `ledger_gap < 1e-5`).
#[test]
fn w13_4a_omitted_source_lt_and_mercy_conservation() {
    let mut db = market_world();
    let pool = Holder::Pool(MarketKey("s1".to_owned()));
    let mut rng = GodotPcg32::from_seed(11);

    let ev_charge = LiveEvent {
        template_id: "ev_charge".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Pay".to_owned(),
            stone_cost: 30.0,
            // Omitted stone_cost_source -> defaults to local market pool, never burn.
            stone_cost_source: String::new(),
            on_success: ChoiceOutcome {
                text: "paid".to_owned(),
                effects: vec![
                    // Negative StonesDelta with omitted cause -> routes to local pool, never burn.
                    EventEffect::StonesDelta {
                        amount: -20.0,
                        cause: String::new(),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };

    let total_before = db.ledger.balance(&Holder::Player)
        + db.ledger.balance(&Holder::Npc(pid(2)))
        + db.ledger.balance(&pool)
        + db.ledger
            .balance(&Holder::Stash(MarketKey("s1".to_owned())));
    let out1 = resolve_choice(&mut db, &mut rng, &ev_charge, 0, 1205, 0, 4820);
    assert!(out1.ok);
    assert!((db.ledger.balance(&pool) - 1050.0).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Player) - 450.0).abs() < 1e-6);
    assert!(db.ledger_gap().abs() < 1e-5);

    // Omitted-source linh_thach_budget + positive StonesDelta draw from local pool, never mint.
    let ev_reward = LiveEvent {
        template_id: "ev_reward".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Win".to_owned(),
            on_success: ChoiceOutcome {
                text: "won".to_owned(),
                effects: vec![
                    EventEffect::StonesDelta {
                        amount: 25.0,
                        cause: "commons".to_owned(),
                    },
                    EventEffect::Custom {
                        effect_type: "linh_thach_budget".to_owned(),
                        payload: json!({ "lo": 0.5, "hi": 0.5 }),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out2 = resolve_choice(&mut db, &mut rng, &ev_reward, 0, 1205, 0, 4820);
    assert!(out2.ok);
    let total_mid = db.ledger.balance(&Holder::Player)
        + db.ledger.balance(&Holder::Npc(pid(2)))
        + db.ledger.balance(&pool)
        + db.ledger
            .balance(&Holder::Stash(MarketKey("s1".to_owned())));
    assert!(
        (total_before - total_mid).abs() < 1e-6,
        "event reward/charge/budget must conserve LT with zero net-mint/burn"
    );
    assert!(
        db.ledger.balance(&pool) < 1025.0,
        "omitted-source reward+budget must draw from local market pool"
    );
    assert!(db.ledger_gap().abs() < 1e-5);

    // Mercy payment routes to counterparty NPC (or local market pool), never net-burn.
    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 40.0,
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
    };
    let m_out = choose_mercy(&mut db, &offer, true, 4820);
    assert!(m_out.ok && m_out.granted);
    assert!((m_out.paid - 40.0).abs() < 1e-9);
    assert!((db.ledger.balance(&Holder::Npc(pid(2))) - 140.0).abs() < 1e-9);

    let total_after = db.ledger.balance(&Holder::Player)
        + db.ledger.balance(&Holder::Npc(pid(2)))
        + db.ledger.balance(&pool)
        + db.ledger
            .balance(&Holder::Stash(MarketKey("s1".to_owned())));
    assert!((total_before - total_after).abs() < 1e-6);
    assert_eq!(db.audit(), Ok(()));
    assert!(db.ledger_gap().abs() < 1e-5);
}

/// `RC6-04-P1-03`: Unequipped `than_hon = 90` evade check matches base formula (~`0.05..0.15`),
/// never pinned at `0.95` by raw `than_hon * stealth_per_point`.
#[test]
fn w13_4a_evade_check_ignores_raw_than_hon() {
    let gd = try_load_real_gd().expect("load assets/data");
    install_from_game_data(&gd);
    let mut db = market_world();
    db.people.get_mut(pid(1)).expect("p1").thien_phu =
        Some(sim_data::records_entities::ThienPhuRecord {
            ngo_tinh: 50.0,
            can_cot: 50.0,
            than_hon: 90.0,
            dao_tam: 50.0,
            mi_luc: 50.0,
            khi_van: 50.0,
            nghi_luc: 50.0,
        });
    let ev = LiveEvent {
        template_id: "ev_evade".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Evade".to_owned(),
            check: EventCheck::Stat {
                stat: "ngo_tinh".to_owned(),
                difficulty: 90.0, // base 0.5 + (50-90)*0.01 = 0.10
                evade: true,
                evade_kind: "evade".to_owned(),
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut wins = 0usize;
    let mut rng = GodotPcg32::from_seed(12345);
    for _ in 0..400 {
        let out = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev, 0, 1205, 4820);
        assert!(out.ok);
        if out.success {
            wins += 1;
        }
    }
    let rate = wins as f64 / 400.0;
    assert!(
        (0.03..=0.22).contains(&rate),
        "unequipped evade rate {rate:.3} should be ~0.10, never pinned near 0.95"
    );
}

/// `RC6-04-P1-07`: Large `TuViDelta` / `tu_vi_budget` advances `level`/`stage`/`level_peak`/
/// `tree_points` via `tu_vi_step_plan` and clamps at bottleneck with `at_bottleneck == true`.
#[test]
fn w13_4a_event_tu_vi_uses_step_plan() {
    let gd = try_load_real_gd().expect("load assets/data");
    install_from_game_data(&gd);
    let mut db = market_world();
    let mut rng = GodotPcg32::from_seed(77);

    let ev = LiveEvent {
        template_id: "ev_tu_vi".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Absorb Qi".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::TuViDelta { amount: 500_000.0 }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev, 0, 1205, 4820);
    assert!(out.ok);
    let p = db.people.get(pid(1)).expect("p1");
    assert!(p.level > 1, "level must advance from 1");
    assert!(p.stage >= 3, "stage must reach peak stage 3");
    assert_eq!(p.level_peak, p.level);
    assert!(
        p.tree_points.unwrap_or(0) > 0,
        "tree_points must be credited on level climb"
    );
    assert_eq!(
        p.extras.get("at_bottleneck").and_then(Value::as_bool),
        Some(true)
    );
}

/// `RC6-04-P1-08`: `plan_herb` grants a breakthrough herb with `age >= min_age + 1` (or required
/// potency `<= 500.0`) that satisfies `missing_breakthrough_herb`.
#[test]
fn w13_4a_plan_herb_grants_aged_breakthrough_herb() {
    let gd = try_load_real_gd().expect("load assets/data");
    install_from_game_data(&gd);
    let mut db = market_world();
    let mut rng = GodotPcg32::from_seed(21);

    let ev = LiveEvent {
        template_id: "ev_plan_herb".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Harvest".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "plan_herb".to_owned(),
                    payload: json!({ "type": "plan_herb" }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let facts = &sim_story::data_cache::story_data().facts;
    let first_missing = missing_breakthrough_herb(facts, &db, db.people.get(pid(1)).expect("p1"))
        .expect("must have missing breakthrough herb at realm 0");

    // Repeatedly grant plan_herb until all ingredients for the Truc Co breakthrough pill are satisfied.
    for _ in 0..8 {
        let out = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev, 0, 1205, 4820);
        assert!(out.ok);
        if missing_breakthrough_herb(facts, &db, db.people.get(pid(1)).expect("p1")).is_none() {
            break;
        }
    }
    let granted_first = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .find(|it| it.template_id.as_deref() == Some(first_missing.as_str()))
        .expect("granted first missing herb");
    assert!(
        granted_first.age.unwrap_or(0.0) >= 1.0,
        "granted herb must carry concrete age"
    );
    assert!(
        missing_breakthrough_herb(facts, &db, db.people.get(pid(1)).expect("p1")).is_none(),
        "granted plan_herb items must satisfy missing_breakthrough_herb"
    );
}

/// `RC6-04-P1-09`: `engine.busy = true` enqueues a `PRIO_HOOK` `"hook"` entry; clearing `busy`
/// and calling `drain_queue` delivers it.
#[test]
fn w13_4a_raise_hook_queues_when_engine_busy() {
    let mut db = market_world();
    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_bt_hook".to_owned(),
        kind: "hook".to_owned(),
        title: "Breakthrough Echo".to_owned(),
        weight: 10.0,
        gates: EventGates {
            hook: "on_breakthrough".to_owned(),
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            label: "Acknowledge".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.register_hook("on_breakthrough", "ev_bt_hook");
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let ctx = make_ctx(1205, 0, 5, Some(pid(1)));

    engine.busy = true;
    let immediate = raise_hook_with_engine(&mut db, &mut engine, "on_breakthrough", "p1", "", &ctx);
    assert!(immediate.is_none(), "busy engine must enqueue, not deliver");
    let q = sim_story::events::validator::load_queue(&db);
    assert_eq!(q.len(), 1);
    assert_eq!(q[0].kind, "hook");
    assert_eq!(q[0].priority, sim_story::events::PRIO_HOOK);
    assert_eq!(q[0].hook_id, "on_breakthrough");

    engine.busy = false;
    let drained = engine
        .drain_queue(&mut db, "p1", 1205, 0, 4820)
        .expect("queued hook must dispatch on drain_queue");
    assert_eq!(drained.template_id, "ev_bt_hook");
}

/// `RC6-04-P1-12`: `"npc": "other"` `tie_add` targets `srec.scopes["other"]` (even on
/// `mode: "none"` stages where `npc_id == ""`), never a stage cameo `npc_id`.
#[test]
fn w13_4a_story_anchor_other_vs_stage_cameo() {
    let mut db = market_world();
    db.upsert_person(
        pid(3),
        PersonRecord {
            id: "p3".to_owned(),
            name: "Cameo".to_owned(),
            alive: true,
            realm_index: 1,
            age: 30.0,
            location_id: Some("l1".to_owned()),
            vitality: 1.0,
            ..PersonRecord::default()
        },
    );

    let mut lib = TemplateLibrary::default();
    lib.insert_story(StoryTemplate {
        id: "st_anchor".to_owned(),
        name: "Anchor Story".to_owned(),
        stages: vec![StoryStage {
            id: "stage_0".to_owned(),
            event_id: "ev_anchor_stage".to_owned(),
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    });
    let mut tie_dv = OrdMap::new();
    tie_dv.insert("type".to_owned(), DataVal::Str("tie_add".to_owned()));
    tie_dv.insert("kind".to_owned(), DataVal::Str("friend".to_owned()));
    tie_dv.insert("npc".to_owned(), DataVal::Str("other".to_owned()));
    tie_dv.insert("delta".to_owned(), DataVal::Int(25));
    let tie_eff = convert_effect(&DataVal::Map(Box::new(tie_dv))).expect("tie_eff");

    let tpl = EventTemplate {
        id: "ev_anchor_stage".to_owned(),
        kind: "story".to_owned(),
        story_id: "st_anchor".to_owned(),
        title: "Cameo Stage".to_owned(),
        choices: vec![EventChoice {
            label: "Bond".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![tie_eff],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    };
    lib.insert_event(tpl.clone());
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let mut scopes = OrdMap::new();
    scopes.insert("other".to_owned(), "p2".to_owned());
    let sres = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_anchor",
            root_id: "p1",
            scopes: &scopes,
            is_quest: false,
            year: 1205,
            season: 0,
            abs_season: 4820,
        },
    );
    assert!(sres.ok);

    // Case 1: stage has cameo npc_id = "p3" distinct from story anchor "p2".
    let live_cameo =
        materialize_event(&db, &tpl, "p1", "p3", &sres.instance_id, "story", "stage_0");
    assert_eq!(live_cameo.story_anchor_id, "p2");
    assert_eq!(live_cameo.npc_id, "p3");
    let mut rng = GodotPcg32::from_seed(9);
    let out = resolve_choice(&mut db, &mut rng, &live_cameo, 0, 1205, 0, 4820);
    assert!(out.ok);
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), 4820);
    assert!(
        db.tie_by_pair(pid(1), pid(2)).is_some(),
        "tie must target story anchor p2"
    );
    assert!(
        db.tie_by_pair(pid(1), pid(3)).is_none(),
        "tie must NOT target stage cameo p3"
    );

    // Case 2: mode: "none" stage where npc_id == "" still targets story anchor "p2".
    let live_none = materialize_event(&db, &tpl, "p1", "", &sres.instance_id, "story", "stage_0");
    assert_eq!(live_none.story_anchor_id, "p2");
    let out2 = resolve_choice(&mut db, &mut rng, &live_none, 0, 1205, 0, 4820);
    assert!(out2.ok);
    assert!(out2.lines.iter().any(|l| l.contains("p2")));
}

/// `RC6-04-P1-13`: At `luyen_khi` (`realm = 0`), `cong_phap.tier <= 1`, elemental `herb`
/// matches `"hoa"`, `talisman.qty <= 2`, and random `treasure` honors empty `luyen_khi` allowlist.
#[test]
fn w13_4a_grant_event_item_per_realm_caps_and_herb_element() {
    let gd = try_load_real_gd().expect("load assets/data");
    install_from_game_data(&gd);
    let mut db = market_world();
    let mut rng = GodotPcg32::from_seed(33);

    let ev = LiveEvent {
        template_id: "ev_item_caps".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            label: "Loot".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::Custom {
                        effect_type: "cong_phap".to_owned(),
                        payload: json!({ "type": "cong_phap" }),
                    },
                    EventEffect::Custom {
                        effect_type: "herb".to_owned(),
                        payload: json!({ "type": "herb", "element": "hoa", "age": 500.0 }),
                    },
                    EventEffect::Custom {
                        effect_type: "talisman".to_owned(),
                        payload: json!({ "type": "talisman", "qty": 9 }),
                    },
                    EventEffect::Custom {
                        effect_type: "treasure".to_owned(),
                        payload: json!({ "type": "treasure" }),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev, 0, 1205, 4820);
    assert!(out.ok);

    let owned: Vec<&ItemRecord> = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .collect();
    let cp = owned
        .iter()
        .find(|it| it.kind.as_deref() == Some("cong_phap"))
        .expect("cong_phap");
    assert!(
        cp.tier.unwrap_or(99) <= 1,
        "luyen_khi cong_phap tier must be <= 1"
    );
    let herb = owned
        .iter()
        .find(|it| it.kind.as_deref() == Some("herb"))
        .expect("herb");
    let hdef = gd
        .items_herbs
        .herbs
        .get_by_key(herb.template_id.as_deref().unwrap_or(""))
        .expect("herb def");
    assert!(
        hdef.element == "hoa" || hdef.elements.iter().any(|e| e == "hoa"),
        "herb must match requested hoa element"
    );
    assert!(
        herb.age.unwrap_or(999.0) <= 40.0,
        "luyen_khi herb age must be capped <= 40"
    );
    let tal = owned
        .iter()
        .find(|it| it.kind.as_deref() == Some("talisman"))
        .expect("talisman");
    assert!(tal.qty.unwrap_or(99.0) <= 2.0, "talisman qty clamped <= 2");
    assert!(
        !owned
            .iter()
            .any(|it| it.kind.as_deref() == Some("treasure")),
        "luyen_khi treasures allowlist is empty, so random treasure must not drop"
    );
}

/// `RC6-04-P1-14`: Post-bind gate failure rolls back spawned `"new"`/`"beast"` NPC so
/// `db.people.len()` is unchanged and `db.audit().is_ok()`.
#[test]
fn w13_4a_bind_npc_rolls_back_orphan_on_gate_fail() {
    let mut db = market_world();
    let people_before = db.people.len();

    let mut lib = TemplateLibrary::default();
    lib.pulse_events.insert(
        "ev_spawn_empty".to_owned(),
        EventTemplate {
            id: "ev_spawn_empty".to_owned(),
            kind: "pulse".to_owned(),
            title: "Broken Spawn".to_owned(),
            weight: 100.0,
            gates: EventGates {
                npc: NpcSpec {
                    mode: "new".to_owned(),
                    ..NpcSpec::default()
                },
                ..EventGates::default()
            },
            // Empty choices triggers post-bind rejection after bind_npc spawns a person!
            choices: Vec::new(),
            ..EventTemplate::default()
        },
    );
    let cfg = EventEngineConfig {
        pulse_base: 1.0,
        ..EventEngineConfig::default()
    };
    let engine = EventEngine::new(lib, cfg);
    let mut rng = GodotPcg32::from_seed(55);
    let ctx = make_ctx(1205, 0, 55, Some(pid(1)));

    let res = roll_player_pulse(&mut db, &engine, pid(1), &mut rng, &ctx);
    assert!(res.is_none());
    assert_eq!(
        db.people.len(),
        people_before,
        "spawned orphan NPC must be rolled back on post-bind rejection"
    );
    assert_eq!(db.audit(), Ok(()));
    assert!(db.ledger_gap().abs() < 1e-5);
}
