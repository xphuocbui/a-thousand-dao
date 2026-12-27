//! Wave 13 Sub-Lane `4A` regression tests — Clock (`P0-01`), Dao Companion (`P0-03`),
//! plus P2/P3 parity verification across cast-life, scripted events, and events.

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, RegionId, SectId, TieId};
use sim_data::{
    EventFlagRecord, FsAssetSource, GameData, ItemRecord, MarketRecord, PersonRecord, PlaceRecord,
    RegionRecord, SectRecord, TieRecord,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::cast_life::living_era::tick_s8_living_era;
use sim_story::cast_life::marriages::{can_pair_marry_ex, tick_s8_marriages};
use sim_story::data_cache::{get_cached_story_data, install_from_game_data};
use sim_story::events::conditions::{Condition, evaluate_condition};
use sim_story::events::materialize::can_pair_dao_lu_ex;
use sim_story::events::resolve_choice;
use sim_story::events::stories::{ChoiceOutcome, EventChoice, EventEffect, LiveEvent, build_env};
use sim_story::scripted::{ScriptedBranch, ScriptedEventDef, tick_s8_scripted};
use sim_story::story_facts::{abs_season_of_db, is_in_mourning};
use sim_world::economy::s1_begin_season;
use sim_world::tick_ctx::{ActorClaims, TickCtx};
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
            name: "Region 1".to_owned(),
            continent_id: Some(1),
            ..RegionRecord::default()
        },
    );
    db.places.insert_with_id(
        plid(1),
        PlaceRecord {
            id: "l1".to_owned(),
            name: "Place 1".to_owned(),
            region_id: Some("r1".to_owned()),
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
    let mut mfields = OrdMap::new();
    mfields.insert("regions".to_owned(), json!({ "r1": true }));
    db.markets.insert(
        "mk:s1".to_owned(),
        MarketRecord {
            id: "mk:s1".to_owned(),
            fields: mfields,
        },
    );
    db
}

fn try_load_real_gd() -> Option<GameData> {
    let data_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&data_dir, None)).ok()
}

/// `RC6-04-P0-01` & `RC6-04-P3-06`: `abs_season_of_db` mirrors `resolve_clock_abs_season`
/// without double-counting `w_clock["season"]`, and `is_in_mourning` uses `max`.
#[test]
fn w13_4a_abs_season_clock_parity() {
    let mut db = base_world();
    s1_begin_season(&mut db, 1205, 1, 4821);
    assert_eq!(abs_season_of_db(&db), 4821);

    let mut y200_clock = OrdMap::new();
    y200_clock.insert("id".to_owned(), Value::String("w_clock".to_owned()));
    y200_clock.insert("season".to_owned(), json!(4808));
    db.world.w_clock = Some(y200_clock);
    assert_eq!(abs_season_of_db(&db), 4808);

    let mut p = make_person(1, "Widow", "female", 1);
    p.extras.insert("mourning_until".to_owned(), json!(4800));
    p.extras.insert("mourning_cd_until".to_owned(), json!(4825));
    assert!(is_in_mourning(&p, 4821));
    assert!(!is_in_mourning(&p, 4825));
}

/// `RC6-04-P0-03`: Non-notable NPC marriage creates a `dao_lu` tie after `S8b` with
/// bijective `spouse_id`, single `"dao_lu_bond"` memory, and `past_su_do`/`past_ket_nghia` guards.
#[test]
fn w13_4a_dao_lu_authored_bijection_and_single_memory() {
    let mut db = base_world();
    db.upsert_person(pid(1), make_person(1, "PlainMan", "male", 0));
    db.upsert_person(pid(2), make_person(2, "PlainWoman", "female", 0));
    db.ledger.begin_season(&[pid(1), pid(2)], &[sid(1), sid(2)]);

    let mut rng = GodotPcg32::from_seed(7);
    let mut ctx = make_ctx(1205, 0, 7, None);
    let res = tick_s8_marriages(&mut db, &mut rng, &mut ctx);
    assert_eq!(res.pairs.len(), 1);
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), ctx.abs_season);

    assert!(sim_world::ties::ties_ops::has_pin(
        &db,
        pid(1),
        pid(2),
        "dao_lu"
    ));
    let r1 = db.people.get(pid(1)).expect("p1");
    let r2 = db.people.get(pid(2)).expect("p2");
    assert_eq!(r1.spouse_id.as_deref(), Some("p2"));
    assert_eq!(r2.spouse_id.as_deref(), Some("p1"));
    assert_eq!(
        r1.memories
            .iter()
            .filter(|m| m.get("kind").and_then(Value::as_str) == Some("dao_lu_bond"))
            .count(),
        1
    );
    assert_eq!(
        r2.memories
            .iter()
            .filter(|m| m.get("kind").and_then(Value::as_str) == Some("dao_lu_bond"))
            .count(),
        1
    );
    assert_eq!(db.audit(), Ok(()));
    assert!(db.ledger_gap().abs() < 1e-5);

    let mut p3 = make_person(3, "ExMaster", "male", 1);
    p3.past_su_do.push(json!({ "id": "p4" }));
    db.upsert_person(pid(3), p3);
    db.upsert_person(pid(4), make_person(4, "ExDisciple", "female", 1));
    assert!(!can_pair_marry_ex(&db, pid(3), pid(4), None, false));
    assert!(!can_pair_dao_lu_ex(
        &db,
        db.people.get(pid(3)).expect("p3"),
        db.people.get(pid(4)).expect("p4"),
        false
    ));

    let mut p5 = make_person(5, "ExBrother", "male", 1);
    p5.extras.insert("past_ket_nghia".to_owned(), json!(["p6"]));
    db.upsert_person(pid(5), p5);
    db.upsert_person(pid(6), make_person(6, "ExSister", "female", 1));
    assert!(!can_pair_marry_ex(&db, pid(5), pid(6), None, false));
    assert!(!can_pair_dao_lu_ex(
        &db,
        db.people.get(pid(5)).expect("p5"),
        db.people.get(pid(6)).expect("p6"),
        false
    ));
}

/// P2/P3 parity checks: `templates_released`, `legacy_summary`, `aged_old`/`bt_fate`,
/// `living_era` ledger schema, `empty_text` on empty stone grant, one-way `sect_attitude`,
/// `remove_trait` object form, `has_flag(false)`, lost items, `enmity` decay, `sect_rank_min`.
#[test]
fn w13_4a_p2_p3_parity_suite() {
    let mut gd = try_load_real_gd().expect("load assets/data");
    install_from_game_data(&gd);
    let before = get_cached_story_data().expect("cached");
    assert!(!before.scripted_events.is_empty());
    gd.release_template_library_duplicates();
    assert!(gd.templates_released);
    install_from_game_data(&gd);
    assert_eq!(
        get_cached_story_data()
            .expect("cached")
            .scripted_events
            .len(),
        before.scripted_events.len()
    );

    let mut db = base_world();
    let mut dead_orig = make_person(1, "OrigMaster", "male", 1);
    dead_orig.alive = false;
    dead_orig.cast_key = Some("orig_ck".to_owned());
    dead_orig.sect_id = Some("s1".to_owned());
    let mut fb = make_person(2, "FallbackElder", "male", 1);
    fb.sect_id = Some("s1".to_owned());
    fb.sect_rank = Some("truong_lao".to_owned());
    fb.age = 190.0;
    fb.extras.insert("bt_fate".to_owned(), json!("doomed"));
    let mut p3 = make_person(3, "Player", "male", 0);
    p3.is_player = true;
    p3.sect_id = Some("s1".to_owned());
    p3.sect_rank = Some("ngoai_mon".to_owned());
    let mut p4 = make_person(4, "BetaNpc", "female", 1);
    p4.sect_id = Some("s2".to_owned());
    db.upsert_person(pid(1), dead_orig);
    db.upsert_person(pid(2), fb);
    db.upsert_person(pid(3), p3);
    db.upsert_person(pid(4), p4);
    db.ledger.set_player_id_raw(Some(pid(3)));
    db.ledger
        .seed_balance(&Holder::Pool(MarketKey("s1".to_owned())), 0.0);
    db.ledger
        .seed_balance(&Holder::Stash(MarketKey("s1".to_owned())), 0.0);
    db.ledger
        .begin_season(&[pid(1), pid(2), pid(3), pid(4)], &[sid(1), sid(2)]);

    let mut muts = OrdMap::new();
    muts.insert("realm".to_owned(), json!(2));
    muts.insert("grant_traits".to_owned(), json!(["renowned"]));
    let sc = ScriptedEventDef {
        id: "sc_legacy_bt".to_owned(),
        year: 1205,
        season: 0,
        required_cast: vec!["orig_ck".to_owned()],
        fallback_actors: vec!["elder".to_owned()],
        sect: "s1".to_owned(),
        legacy_title_en: "{fallback_actor} honors {original_actor}".to_owned(),
        legacy_summary_en: "Body by {fallback_actor} for {original_actor}".to_owned(),
        branches: vec![ScriptedBranch {
            branch_id: "default".to_owned(),
            text_en: "Normal".to_owned(),
            mutations: muts,
            ..ScriptedBranch::default()
        }],
        ..ScriptedEventDef::default()
    };
    let mut rng = GodotPcg32::from_seed(1);
    let mut claims = ActorClaims::new();
    let mut ctx = make_ctx(1205, 0, 1, Some(pid(3)));
    let sr = tick_s8_scripted(&mut db, &[sc], &mut rng, &mut claims, &mut ctx);
    assert_eq!(sr.fired, vec!["sc_legacy_bt"]);
    let ev = db.events.get(sr.event_ids[0]).expect("ev");
    assert_eq!(
        ev.text_params
            .as_ref()
            .and_then(|tp| tp.get("body_en"))
            .and_then(Value::as_str),
        Some("Body by FallbackElder for OrigMaster")
    );
    let p2 = db.people.get(pid(2)).expect("p2");
    assert_eq!(p2.realm_index, 2);
    assert!(p2.aged_old);
    assert!(!p2.extras.contains_key("bt_fate"));
    assert!(p2.npc_traits.as_ref().is_some_and(|nt| {
        nt.gained
            .iter()
            .any(|g| g.id == "renowned" && g.expires == 4820 + 40 && !g.authored)
    }));

    let mut era_year = 1355;
    while sim_story::cast_life::living_era_index_for_year(42, era_year) < 0 {
        era_year += 1;
    }
    let mut era_ctx = make_ctx(era_year, 0, 42, None);
    assert!(tick_s8_living_era(&mut db, &mut era_ctx).event_id.is_some());
    let entry = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|l| l.get("eras"))
        .and_then(Value::as_array)
        .and_then(|a| a.last())
        .expect("era entry");
    assert_eq!(
        entry.get("start_year").and_then(Value::as_i64),
        Some(i64::from(era_year))
    );
    assert!(entry.get("event_id").and_then(Value::as_str).is_some());

    // Event P2/P3 checks: empty_text on empty pool, one-way sect_attitude, object remove_trait.
    let ev_empty = LiveEvent {
        template_id: "ev_empty_lt".to_owned(),
        root_id: "p3".to_owned(),
        npc_id: "p4".to_owned(),
        place_id: "l1".to_owned(),
        sect_id: "s1".to_owned(),
        choices: vec![EventChoice {
            label: "Search".to_owned(),
            success_empty_text: "Nothing left.".to_owned(),
            on_success: ChoiceOutcome {
                text: "Found gold!".to_owned(),
                effects: vec![
                    EventEffect::StonesDelta {
                        amount: 50.0,
                        cause: "commons".to_owned(),
                    },
                    EventEffect::Custom {
                        effect_type: "sect_attitude".to_owned(),
                        payload: json!({ "sect": "s1", "amount": 12.0 }),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out = resolve_choice(&mut db, &mut rng, &ev_empty, 0, 1205, 0, 4820);
    assert_eq!(out.text, "Nothing left.");
    assert_eq!(
        db.sects
            .get(sid(1))
            .and_then(|s| s.attitude.as_ref())
            .and_then(|m| m.get("s2"))
            .and_then(Value::as_f64),
        Some(12.0)
    );
    assert_eq!(
        db.sects
            .get(sid(2))
            .and_then(|s| s.attitude.as_ref())
            .and_then(|m| m.get("s1")),
        None
    );

    db.people
        .get_mut(pid(3))
        .expect("p3")
        .traits
        .push(json!({ "id": "cursed_mark" }));
    let ev_rm = LiveEvent {
        template_id: "ev_rm".to_owned(),
        root_id: "p3".to_owned(),
        choices: vec![EventChoice {
            label: "Cleanse".to_owned(),
            on_success: ChoiceOutcome {
                text: "clean".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "remove_trait".to_owned(),
                    payload: json!({ "trait": "cursed_mark" }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let _ = resolve_choice(&mut db, &mut rng, &ev_rm, 0, 1205, 0, 4820);
    assert!(db.people.get(pid(3)).expect("p3").traits.is_empty());

    db.event_store.set_flag(EventFlagRecord {
        id: "flag:p3|my_flag".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "p3".to_owned(),
        name: "my_flag".to_owned(),
        value: Value::Bool(true),
        expires_season: Some(-1),
        ..EventFlagRecord::default()
    });
    db.upsert_item(
        ItemId::from_u32(10).expect("i10"),
        ItemRecord {
            id: "i10".to_owned(),
            owner_id: Some("p3".to_owned()),
            kind: Some("herb".to_owned()),
            template_id: Some("lost_herb".to_owned()),
            lost: Some(true),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_tie(
        TieId::from_u32(1).expect("t1"),
        TieRecord {
            id: "t1".to_owned(),
            a: "p3".to_owned(),
            b: "p4".to_owned(),
            soft: Some(json!({ "kind": "enmity", "s": 0, "t": 4800 })),
            ..TieRecord::default()
        },
    );
    let env = build_env(&db, "p3", "p4", None, 1205, 0, 4820);
    assert!(!evaluate_condition(
        &Condition::Custom {
            cond_type: "has_flag".to_owned(),
            payload: json!({ "flag": "my_flag", "value": false }),
        },
        &env,
        &db
    ));
    assert!(!evaluate_condition(
        &Condition::Custom {
            cond_type: "has_item".to_owned(),
            payload: json!({ "value": "lost_herb" }),
        },
        &env,
        &db
    ));
    assert!(!evaluate_condition(
        &Condition::Custom {
            cond_type: "tie_kind".to_owned(),
            payload: json!({ "value": "enmity" }),
        },
        &env,
        &db
    ));
    assert!(evaluate_condition(
        &Condition::Custom {
            cond_type: "sect_rank_min".to_owned(),
            payload: json!({ "value": 0 }),
        },
        &env,
        &db
    ));
    assert!(!evaluate_condition(
        &Condition::Custom {
            cond_type: "sect_rank_min".to_owned(),
            payload: json!({ "value": 1 }),
        },
        &env,
        &db
    ));
}
