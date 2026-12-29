//! `T-061` (`RC-032`) Event Engine interpreter bugfixes, `set_npc_flag` TTL preservation,
//! actor-scoped `season_counts`, deferred `wait_seasons > 0` hook stories, and single player
//! `on_season_start_inner` execution.

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, PlaceId, TieId};
use sim_data::{EventFlagRecord, EventFollowupRecord, EventRecord, PersonRecord, PlaceRecord};
use sim_state::{Holder, WorldDb};
use sim_story::events::conditions::has_flag_active;
use sim_story::events::conditions_custom::eval_custom_condition;
use sim_story::events::gates::{EventGates, note_season_event, season_event_count};
use sim_story::events::materialize::build_env;
use sim_story::events::pulse::{
    raise_hook_with_engine, tick_s8_event_engine, tick_s8_event_engine_with_player_started,
};
use sim_story::events::resolver::{CombatCheckOutcome, resolve_choice_with_combat};
use sim_story::events::stories::{
    ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventEngineConfig, EventTemplate,
    LiveEvent, StoryStage, StoryStart, StoryTemplate, TemplateLibrary,
};
use sim_story::events::{EventEngine, StartStoryRequest, resolve_choice};
use sim_world::pruning::prune_expired_event_state;
use sim_world::tick_ctx::TickCtx;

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

macro_rules! id_fn {
    ($($f:ident => $t:ty),* $(,)?) => {
        $(fn $f(n: u32) -> $t {
            <$t>::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
        })*
    };
}
id_fn!(pid => PersonId, plid => PlaceId, eid => EventId, tid => TieId);

fn js<T: DeserializeOwned>(s: &str) -> Res<T> {
    serde_json::from_str(s).must("json")
}

fn mk_p(n: u32, gender: &str, realm: i64, is_player: bool) -> Res<PersonRecord> {
    js(&format!(
        r#"{{"id":"p{n}","name":"P{n}","alive":true,"is_player":{is_player},"gender":"{gender}","age":24.0,"realm_index":{realm},"location_id":"l1","vitality":1.0}}"#
    ))
}

fn mk_place(n: u32) -> Res<PlaceRecord> {
    js(&format!(
        r#"{{"id":"l{n}","name":"Place{n}","kind":"town","place_type":"town","danger":1.0}}"#
    ))
}

fn mk_ctx(year: i32, season: u32, seed: u64, player_id: Option<PersonId>) -> TickCtx {
    let abs_season = i64::from(year) * 4 + i64::from(season);
    TickCtx {
        year,
        season,
        abs_season,
        seed,
        player_id,
        observer_only: player_id.is_none(),
        news: Vec::new(),
    }
}

fn base_world() -> Res<WorldDb> {
    let mut db = WorldDb::new();
    db.upsert_place(plid(1), mk_place(1)?);
    db.upsert_person(pid(1), mk_p(1, "male", 1, true)?);
    db.upsert_person(pid(2), mk_p(2, "female", 1, false)?);
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 1000.0);
    db.ledger.seed_balance(&Holder::Npc(pid(2)), 500.0);
    Ok(db)
}

#[test]
fn t061_01_set_npc_flag_respects_ttl_and_clear_flag_clears_interaction_flags() -> Res {
    let mut db = base_world()?;
    let ev = LiveEvent {
        template_id: "ev_set_npc_flag_ttl".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            label: "Mark".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "set_npc_flag".to_owned(),
                    payload: json!({
                        "scope": "other",
                        "flag": "temp_mark",
                        "value": true,
                        "expires_seasons": 2
                    }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut rng = GodotPcg32::from_seed(11);
    let out = resolve_choice(&mut db, &mut rng, &ev, 0, 1200, 0, 4800);
    assert!(out.ok);

    // Written to event_store with TTL = 4802, NOT mirrored to TTL-less `p.interaction_flags`.
    let rec = db
        .event_store
        .get_flag("flag:p2|temp_mark")
        .must("flag in event_store")?;
    assert_eq!(rec.expires_season, Some(4802));
    let p2 = db.people.get(pid(2)).must("p2")?;
    assert!(
        p2.interaction_flags
            .as_ref()
            .and_then(|m| m.get("temp_mark"))
            .is_none(),
        "set_npc_flag must not mirror into TTL-less interaction_flags"
    );
    assert!(has_flag_active(&db, "p2", "temp_mark", 4801));
    assert!(!has_flag_active(&db, "p2", "temp_mark", 4802));
    db.event_store.expire_flags(4802);
    assert!(!has_flag_active(&db, "p2", "temp_mark", 4802));

    // Legacy `interaction_flags` entry is also cleared when `ClearFlag` runs.
    db.people.get_mut(pid(2)).must("p2")?.interaction_flags =
        Some(json!({ "spared_by": true, "keep_me": true }));
    db.event_store.set_flag(EventFlagRecord {
        id: "flag:p2|spared_by".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "p2".to_owned(),
        name: "spared_by".to_owned(),
        value: Value::Bool(true),
        expires_season: Some(-1),
        ..EventFlagRecord::default()
    });
    let clear_ev = LiveEvent {
        template_id: "ev_clear_flag".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            label: "Clear".to_owned(),
            on_success: ChoiceOutcome {
                text: "cleared".to_owned(),
                effects: vec![EventEffect::ClearFlag {
                    scope: "other".to_owned(),
                    name: "spared_by".to_owned(),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out2 = resolve_choice(&mut db, &mut rng, &clear_ev, 0, 1200, 2, 4802);
    assert!(out2.ok);
    assert!(!has_flag_active(&db, "p2", "spared_by", 4802));
    assert!(has_flag_active(&db, "p2", "keep_me", 4802));
    Ok(())
}

#[test]
fn t061_02_resolver_aborts_post_always_checks_when_root_dies() -> Res {
    // 1. Player killed by `choice.always` (`root_lethal == true`).
    let mut db = base_world()?;
    let ev = LiveEvent {
        template_id: "ev_lethal_always".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        mercy_choice: true,
        choices: vec![EventChoice {
            label: "Sacrifice".to_owned(),
            always: vec![
                EventEffect::Custom {
                    effect_type: "khi_huyet_loss_pct".to_owned(),
                    payload: json!({ "pct": 120.0 }),
                },
                EventEffect::SetFlag {
                    scope: "root".to_owned(),
                    name: "post_death_always".to_owned(),
                    value: true,
                    ttl_seasons: None,
                },
            ],
            check: EventCheck::Combat {
                enemy_id: "other".to_owned(),
                base_prob: 1.0,
                situation: "duel".to_owned(),
                no_heal: false,
                mercy_allowed: true,
            },
            on_success: ChoiceOutcome {
                text: "won".to_owned(),
                effects: vec![EventEffect::SetFlag {
                    scope: "root".to_owned(),
                    name: "post_check_success".to_owned(),
                    value: true,
                    ttl_seasons: None,
                }],
            },
            on_failure: ChoiceOutcome {
                text: "fallen".to_owned(),
                effects: vec![EventEffect::SetFlag {
                    scope: "root".to_owned(),
                    name: "post_check_failure".to_owned(),
                    value: true,
                    ttl_seasons: None,
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut rng = GodotPcg32::from_seed(22);
    let mut combat_called = false;
    let mut combat_cb = |_db: &mut WorldDb,
                         _req: &sim_story::events::resolver::CombatCheckRequest<'_>,
                         _rng: &mut GodotPcg32| {
        combat_called = true;
        Some(CombatCheckOutcome {
            won: true,
            lines: vec!["combat:won".to_owned()],
        })
    };
    let out = resolve_choice_with_combat(
        &mut db,
        None,
        &mut rng,
        &ev,
        0,
        (1200, 4800),
        Some(&mut combat_cb),
    );
    assert!(out.ok);
    assert!(out.root_lethal);
    assert!(!out.success);
    assert!(!combat_called, "combat check must not run after root dies");
    assert!(out.mercy_offer.is_none());
    assert_eq!(out.text, "fallen");
    assert!(
        db.event_store
            .get_flag("flag:p1|post_death_always")
            .is_none()
    );
    assert!(
        db.event_store
            .get_flag("flag:p1|post_check_success")
            .is_none()
    );
    assert!(
        db.event_store
            .get_flag("flag:p1|post_check_failure")
            .is_none()
    );

    // 2. Non-player root killed by `choice.always` (`p.alive == false`).
    let mut ev_npc = ev;
    ev_npc.root_id = "p2".to_owned();
    ev_npc.npc_id = "p1".to_owned();
    ev_npc.source = "story".to_owned();
    let mut npc_combat_called = false;
    let mut npc_combat_cb = |_db: &mut WorldDb,
                             _req: &sim_story::events::resolver::CombatCheckRequest<'_>,
                             _rng: &mut GodotPcg32| {
        npc_combat_called = true;
        Some(CombatCheckOutcome {
            won: true,
            lines: vec![],
        })
    };
    let out_npc = resolve_choice_with_combat(
        &mut db,
        None,
        &mut rng,
        &ev_npc,
        0,
        (1200, 4800),
        Some(&mut npc_combat_cb),
    );
    assert!(out_npc.ok);
    assert!(!out_npc.success);
    assert!(!db.people.get(pid(2)).must("p2")?.alive);
    assert!(!npc_combat_called);
    assert!(
        db.event_store
            .get_flag("flag:p2|post_check_success")
            .is_none()
    );
    assert!(
        db.event_store
            .get_flag("flag:p2|post_check_failure")
            .is_none()
    );
    Ok(())
}

#[test]
fn t061_03_eval_tie_kind_recognizes_feud() -> Res {
    let mut db = base_world()?;
    db.upsert_tie(
        tid(1),
        js(r#"{"id":"t1","a":"p1","b":"p2","feud":{"p1":{"inherited":false,"generation":0,"cause":"slain_kin","set":4800}}}"#)?,
    );
    let env = build_env(&db, "p1", "p2", None, 1200, 0, 4800);
    assert!(eval_custom_condition(
        "tie_kind",
        &json!({ "value": "feud" }),
        &env,
        &db
    ));
    assert!(eval_custom_condition(
        "tie_kind",
        &json!({ "value": "blood_feud" }),
        &env,
        &db
    ));
    assert!(!eval_custom_condition(
        "tie_kind",
        &json!({ "value": "dao_lu" }),
        &env,
        &db
    ));

    // Empty feud map does not match.
    db.upsert_tie(tid(1), js(r#"{"id":"t1","a":"p1","b":"p2","feud":{}}"#)?);
    let env_empty = build_env(&db, "p1", "p2", None, 1200, 0, 4800);
    assert!(!eval_custom_condition(
        "tie_kind",
        &json!({ "value": "feud" }),
        &env_empty,
        &db
    ));
    Ok(())
}

#[test]
fn t061_04_eval_event_logged_rejects_unbound_other_widening() -> Res {
    let mut db = base_world()?;
    db.upsert_person(pid(9), mk_p(9, "male", 1, false)?);
    db.upsert_event(
        eid(10),
        EventRecord {
            id: "e10".to_owned(),
            year: 1205,
            season: 0,
            event_type: Some("duel".to_owned()),
            people: vec![json!("p9")],
            ..EventRecord::default()
        },
    );

    // Unbound `other` (`other_id = ""`) must NOT widen to world events.
    let env_unbound = build_env(&db, "p1", "", None, 1205, 0, 4820);
    assert!(!eval_custom_condition(
        "event_logged_within",
        &json!({ "event_kind": "duel", "scope": "other", "seasons": 4 }),
        &env_unbound,
        &db
    ));
    // Explicit `scope: "world"` still matches world-wide events.
    assert!(eval_custom_condition(
        "event_logged_within",
        &json!({ "event_kind": "duel", "scope": "world", "seasons": 4 }),
        &env_unbound,
        &db
    ));
    // Bound `other = p9` matches, while `other = p2` does not.
    let env_p9 = build_env(&db, "p1", "p9", None, 1205, 0, 4820);
    assert!(eval_custom_condition(
        "event_logged_within",
        &json!({ "event_kind": "duel", "scope": "other", "seasons": 4 }),
        &env_p9,
        &db
    ));
    let env_p2 = build_env(&db, "p1", "p2", None, 1205, 0, 4820);
    assert!(!eval_custom_condition(
        "event_logged_within",
        &json!({ "event_kind": "duel", "scope": "other", "seasons": 4 }),
        &env_p2,
        &db
    ));
    Ok(())
}

#[test]
fn t061_05_chronicle_hidden_honors_wanted_boolean() -> Res {
    let mut db = base_world()?;
    db.upsert_event(
        eid(56),
        js(r#"{"id":"e56","year":1180,"text":"Hidden lore.","event_type":"hidden","data":{"id":"N-test-01","secret":true}}"#)?,
    );
    let env = build_env(&db, "p1", "", None, 1200, 0, 4800);

    // While hidden: default/true matches, false does not.
    assert!(eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-test-01" }),
        &env,
        &db
    ));
    assert!(eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-test-01", "value": true }),
        &env,
        &db
    ));
    assert!(!eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-test-01", "value": false }),
        &env,
        &db
    ));

    // Once uncovered: value=false matches, value=true does not.
    db.event_store.set_flag(EventFlagRecord {
        id: "flag:world|chronicle_uncovered_N-test-01".to_owned(),
        kind: "flag".to_owned(),
        scope_id: "world".to_owned(),
        name: "chronicle_uncovered_N-test-01".to_owned(),
        value: Value::Bool(true),
        expires_season: Some(-1),
        ..EventFlagRecord::default()
    });
    let env2 = build_env(&db, "p1", "", None, 1200, 0, 4800);
    assert!(!eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-test-01", "value": true }),
        &env2,
        &db
    ));
    assert!(eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-test-01", "value": false }),
        &env2,
        &db
    ));

    // Missing chronicle returns false even for value=false (`None != Some(false)`).
    assert!(!eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-missing-99", "value": false }),
        &env2,
        &db
    ));
    Ok(())
}

#[test]
fn t061_06_preflight_stage0_schedules_wait_seasons_hook_story() -> Res {
    let mut db = base_world()?;
    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_delayed_s0".to_owned(),
        title: "Delayed Opening".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Continue".to_owned(),
            on_success: ChoiceOutcome {
                text: "done".to_owned(),
                effects: vec![],
            },
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.insert_story(StoryTemplate {
        id: "st_delayed_hook".to_owned(),
        name: "Delayed Hook Arc".to_owned(),
        start: StoryStart {
            mode: "hook".to_owned(),
            hook: "on_arrive".to_owned(),
            ..StoryStart::default()
        },
        stages: vec![StoryStage {
            id: "s0".to_owned(),
            event_id: "ev_delayed_s0".to_owned(),
            wait_seasons: 2,
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    });
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());

    let ctx0 = mk_ctx(1200, 0, 77, Some(pid(1)));
    let immediate = raise_hook_with_engine(&mut db, &mut engine, "on_arrive", "p1", "", &ctx0);
    assert!(
        immediate.is_none(),
        "wait_seasons > 0 stage 0 must not fire immediately on start season"
    );
    assert_eq!(season_event_count(&db, "p1", 4800), 0);
    let active: Vec<_> = db
        .event_store
        .active_stories()
        .into_iter()
        .filter(|s| s.story_id == "st_delayed_hook")
        .collect();
    assert_eq!(active.len(), 1, "delayed hook story must be started");
    assert_eq!(active[0].stage, "s0");
    assert!(active[0].stage_fired.is_empty());

    // Re-raising the hook before wait_seasons elapses must not spawn a duplicate story instance.
    let ctx1 = mk_ctx(1200, 1, 77, Some(pid(1)));
    let _ = raise_hook_with_engine(&mut db, &mut engine, "on_arrive", "p1", "", &ctx1);
    assert_eq!(
        db.event_store
            .active_stories()
            .into_iter()
            .filter(|s| s.story_id == "st_delayed_hook")
            .count(),
        1
    );

    // At 4801 (elapsed 1 < 2), stage 0 is not due yet.
    let _ = engine.on_season_start(&mut db, "p1", 1200, 1, 4801);
    assert!(engine.drain_queue(&mut db, "p1", 1200, 1, 4801).is_none());

    // At 4802 (elapsed 2 >= 2), stage 0 fires and materializes cleanly.
    let _ = engine.on_season_start(&mut db, "p1", 1200, 2, 4802);
    let delivered = engine
        .drain_queue(&mut db, "p1", 1200, 2, 4802)
        .must("delayed stage 0 delivered at 4802")?;
    assert_eq!(delivered.template_id, "ev_delayed_s0");
    Ok(())
}

#[test]
fn t061_07_season_counts_actor_scoped_no_heir_bleed() -> Res {
    let mut db = base_world()?;
    db.upsert_person(pid(3), mk_p(3, "male", 1, false)?);

    note_season_event(&mut db, "p1", 4820);
    note_season_event(&mut db, "p1", 4820);
    assert_eq!(season_event_count(&db, "p1", 4820), 2);
    assert_eq!(season_event_count(&db, "p3", 4820), 0);

    // Succession in the same season: p1 dies, heir p2 becomes the active player.
    db.people.get_mut(pid(1)).must("p1")?.is_player = false;
    db.people.get_mut(pid(1)).must("p1")?.alive = false;
    db.people.get_mut(pid(2)).must("p2")?.is_player = true;
    db.ledger.set_player_id_raw(Some(pid(2)));

    assert_eq!(
        season_event_count(&db, "p2", 4820),
        0,
        "heir p2 must not inherit p1's season_counts budget"
    );
    note_season_event(&mut db, "p2", 4820);
    assert_eq!(season_event_count(&db, "p2", 4820), 1);
    assert_eq!(season_event_count(&db, "p1", 4820), 2);
    Ok(())
}

#[test]
fn t061_08_tick_s8_runs_player_on_season_start_once_and_respects_already_started() -> Res {
    let mut db = base_world()?;
    db.upsert_person(pid(3), mk_p(3, "male", 1, false)?);
    let mut dead_other = mk_p(4, "female", 1, false)?;
    dead_other.alive = false;
    db.upsert_person(pid(4), dead_other);

    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_fu_dead".to_owned(),
        title: "Dead NPC Followup".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Ok".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());

    let mut scopes = serde_json::Map::new();
    scopes.insert("other".to_owned(), json!("p4"));
    db.event_store.set_followup(EventFollowupRecord {
        id: "fu_p1_dead".to_owned(),
        event_id: "ev_fu_dead".to_owned(),
        root_id: "p1".to_owned(),
        due_season: 4804,
        wait_seasons: 4,
        scopes: Value::Object(scopes),
        ..EventFollowupRecord::default()
    });
    let mut rng = GodotPcg32::from_seed(99);
    let mut ctx = mk_ctx(1201, 0, 99, Some(pid(1)));

    let res = tick_s8_event_engine(&mut db, &mut engine, &mut rng, &mut ctx);
    assert_eq!(res.dead_followups_cancelled, 1);
    assert!(db.event_store.followups.get("fu_p1_dead").is_none());

    // When `player_already_started == true`, `tick_s8_event_engine_with_player_started` must skip
    // repeating `on_season_start_inner` for `p1` while still running housekeeping for NPC `p3`.
    let mut scopes_p1 = serde_json::Map::new();
    scopes_p1.insert("other".to_owned(), json!("p4"));
    db.event_store.set_followup(EventFollowupRecord {
        id: "fu_p1_late".to_owned(),
        event_id: "ev_fu_dead".to_owned(),
        root_id: "p1".to_owned(),
        due_season: 4804,
        wait_seasons: 4,
        scopes: Value::Object(scopes_p1.clone()),
        ..EventFollowupRecord::default()
    });
    db.event_store.set_followup(EventFollowupRecord {
        id: "fu_p3_dead".to_owned(),
        event_id: "ev_fu_dead".to_owned(),
        root_id: "p3".to_owned(),
        due_season: 4804,
        wait_seasons: 4,
        scopes: Value::Object(scopes_p1),
        ..EventFollowupRecord::default()
    });
    let res2 =
        tick_s8_event_engine_with_player_started(&mut db, &mut engine, &mut rng, &mut ctx, true);
    assert_eq!(res2.dead_followups_cancelled, 1);
    assert!(
        db.event_store.followups.contains_key("fu_p1_late"),
        "player on_season_start_inner must be skipped when player_already_started == true"
    );
    assert!(
        !db.event_store.followups.contains_key("fu_p3_dead"),
        "non-player NPC housekeeping must still run"
    );
    Ok(())
}

#[test]
fn t061_09_rc_w1c_08_scoped_season_counts_prune_and_summed_legacy_mirror() -> Res {
    let mut db = base_world()?;
    note_season_event(&mut db, "p1", 4000);
    note_season_event(&mut db, "p1", 4820);
    note_season_event(&mut db, "p1", 4820);

    // Same-season succession: p1 dies and heir p2 becomes player.
    db.people.get_mut(pid(1)).must("p1")?.is_player = false;
    db.people.get_mut(pid(1)).must("p1")?.alive = false;
    db.people.get_mut(pid(2)).must("p2")?.is_player = true;
    db.ledger.set_player_id_raw(Some(pid(2)));

    note_season_event(&mut db, "p2", 4820);
    assert_eq!(season_event_count(&db, "p2", 4820), 1);
    assert_eq!(season_event_count(&db, "p1", 4820), 2);
    let sc_before = db
        .event_store
        .meta
        .get("pacing")
        .and_then(|m| m.fields.get("season_counts"))
        .and_then(Value::as_object)
        .must("season_counts")?;
    assert_eq!(
        sc_before.get("4820"),
        Some(&json!(3)),
        "legacy mirror must sum scoped actor counts without regressing on succession"
    );

    // S11 pruner must remove both expired `"p1|4000"` and `"4000"` while preserving `"4820"` keys.
    let pruned = prune_expired_event_state(&mut db, 4820, Some(pid(2)));
    assert!(pruned >= 2);
    let sc_after = db
        .event_store
        .meta
        .get("pacing")
        .and_then(|m| m.fields.get("season_counts"))
        .and_then(Value::as_object)
        .must("season_counts after prune")?;
    assert!(sc_after.get("p1|4000").is_none());
    assert!(sc_after.get("4000").is_none());
    assert_eq!(sc_after.get("p1|4820"), Some(&json!(2)));
    assert_eq!(sc_after.get("p2|4820"), Some(&json!(1)));
    assert_eq!(sc_after.get("4820"), Some(&json!(3)));
    Ok(())
}

#[test]
fn t061_10_rc_w1c_09_post_mortem_purge_auto_text_fallback_and_dead_npc_story_guard() -> Res {
    // 1. Replicate `st_a8w_09_s4`: `EventCheck::Auto` with empty `on_failure.text` and lethal
    // `always` after `dao_glimpse` / `offer_perk` / `offer_mercy` / `ascend_upper_realm`.
    let mut db = base_world()?;
    let ev_auto = LiveEvent {
        template_id: "st_a8w_09_s4".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            label: "Endure".to_owned(),
            check: EventCheck::None,
            always: vec![
                EventEffect::Custom {
                    effect_type: "dao_glimpse".to_owned(),
                    payload: json!({ "way_id": "kiem" }),
                },
                EventEffect::Custom {
                    effect_type: "offer_perk".to_owned(),
                    payload: json!({ "offer_id": "p_dead", "options": ["a", "b"] }),
                },
                EventEffect::Custom {
                    effect_type: "offer_mercy".to_owned(),
                    payload: json!({ "reason": "duel" }),
                },
                EventEffect::Custom {
                    effect_type: "ascend_upper_realm".to_owned(),
                    payload: json!({}),
                },
                EventEffect::Custom {
                    effect_type: "khi_huyet_loss_pct".to_owned(),
                    payload: json!({ "pct": 120.0 }),
                },
            ],
            on_success: ChoiceOutcome {
                text: "Backlash claims your life.".to_owned(),
                effects: vec![],
            },
            on_failure: ChoiceOutcome {
                text: String::new(),
                effects: vec![],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut rng = GodotPcg32::from_seed(33);
    let out = resolve_choice(&mut db, &mut rng, &ev_auto, 0, 1200, 0, 4800);
    assert!(out.ok);
    assert!(out.root_lethal);
    assert!(!out.success);
    assert_eq!(out.text, "Backlash claims your life.");
    assert!(out.mercy_offer.is_none());
    assert!(out.perk_offer.is_none());
    assert!(!out.pending_ascension);
    assert!(!out.pending_ascension_tribulation);
    assert!(out.pending_unseal.is_none());
    assert!(out.start_stories.is_empty());
    assert!(out.advance_stages.is_empty());
    assert!(
        db.people
            .get(pid(1))
            .must("p1")?
            .extras
            .get("pending_dao_glimpse")
            .is_none(),
        "lethal choice must purge pending_dao_glimpse"
    );

    // 2. Lethal effect inside `on_success.effects` also purges earlier offers & `pending_dao_glimpse`.
    db.people.get_mut(pid(1)).must("p1")?.vitality = 1.0;
    let ev_outcome_lethal = LiveEvent {
        template_id: "ev_outcome_lethal".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            label: "Risk".to_owned(),
            check: EventCheck::None,
            on_success: ChoiceOutcome {
                text: "Lethal outcome.".to_owned(),
                effects: vec![
                    EventEffect::Custom {
                        effect_type: "dao_glimpse".to_owned(),
                        payload: json!({ "way_id": "kiem" }),
                    },
                    EventEffect::Custom {
                        effect_type: "offer_perk".to_owned(),
                        payload: json!({ "offer_id": "p_dead2", "options": ["a"] }),
                    },
                    EventEffect::Custom {
                        effect_type: "khi_huyet_loss_pct".to_owned(),
                        payload: json!({ "pct": 120.0 }),
                    },
                ],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let out_ol = resolve_choice(&mut db, &mut rng, &ev_outcome_lethal, 0, 1200, 0, 4800);
    assert!(out_ol.root_lethal);
    assert!(out_ol.perk_offer.is_none());
    assert!(
        db.people
            .get(pid(1))
            .must("p1")?
            .extras
            .get("pending_dao_glimpse")
            .is_none()
    );

    // 3. Replicate `st_a5_05_b`: dead NPC root must not advance its story stage or start stories.
    let mut lib = TemplateLibrary::default();
    lib.insert_story(StoryTemplate {
        id: "st_npc_arc".to_owned(),
        name: "NPC Arc".to_owned(),
        npc_capable: true,
        stages: vec![
            StoryStage {
                id: "s2".to_owned(),
                event_id: "st_a5_05_b".to_owned(),
                ..StoryStage::default()
            },
            StoryStage {
                id: "s3_crest".to_owned(),
                event_id: "st_a5_05_c".to_owned(),
                ..StoryStage::default()
            },
        ],
        ..StoryTemplate::default()
    });
    lib.insert_story(StoryTemplate {
        id: "st_follow".to_owned(),
        name: "Follow Story".to_owned(),
        npc_capable: true,
        stages: vec![StoryStage {
            id: "s0".to_owned(),
            event_id: "ev_f0".to_owned(),
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    });
    let mut engine = EventEngine::new(lib, EventEngineConfig::default());
    let empty_scopes = OrdMap::new();
    let started = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_npc_arc",
            root_id: "p2",
            scopes: &empty_scopes,
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(started.ok);
    let ev_npc = LiveEvent {
        template_id: "st_a5_05_b".to_owned(),
        root_id: "p2".to_owned(),
        npc_id: "p1".to_owned(),
        story_instance_id: started.instance_id.clone(),
        story_stage: "s2".to_owned(),
        source: "story".to_owned(),
        choices: vec![EventChoice {
            label: "Press on".to_owned(),
            check: EventCheck::None,
            always: vec![
                EventEffect::AdvanceStory {
                    next_stage: "s3_crest".to_owned(),
                },
                EventEffect::StartStory {
                    story_id: "st_follow".to_owned(),
                },
                EventEffect::Custom {
                    effect_type: "khi_huyet_loss_pct".to_owned(),
                    payload: json!({ "pct": 120.0 }),
                },
            ],
            on_success: ChoiceOutcome {
                text: "Fell at the crest.".to_owned(),
                effects: vec![],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let ctx = mk_ctx(1200, 0, 33, Some(pid(1)));
    let out_npc = engine.resolve_event(&mut db, &mut rng, &ev_npc, 0, &ctx);
    assert!(out_npc.ok);
    assert!(!out_npc.success);
    assert!(!db.people.get(pid(2)).must("p2")?.alive);
    assert_eq!(out_npc.text, "Fell at the crest.");
    assert!(out_npc.advance_stages.is_empty());
    assert!(out_npc.start_stories.is_empty());
    assert_eq!(
        db.event_store
            .stories
            .get(&started.instance_id)
            .must("npc story")?
            .stage,
        "s2",
        "dead NPC story must not advance to s3_crest"
    );
    assert!(
        !db.event_store
            .stories
            .values()
            .any(|s| s.story_id == "st_follow"),
        "dead NPC must not start follow-on story"
    );
    Ok(())
}

#[test]
fn t061_11_rc_w1c_10_deferred_hook_living_scope_no_double_fire_chronicle_and_ttl_alias() -> Res {
    let mut db = base_world()?;
    let mut dead_cast = mk_p(5, "female", 1, false)?;
    dead_cast.alive = false;
    dead_cast.cast_key = Some("dead_cast".to_owned());
    db.upsert_person(pid(5), dead_cast);

    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_exist_0".to_owned(),
        title: "Existing".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Ok".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_dead_deferred".to_owned(),
        title: "Dead Scope Deferred".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Ok".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_valid_deferred".to_owned(),
        title: "Valid Deferred".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Ok".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.insert_event(EventTemplate {
        id: "ev_hook_fallback".to_owned(),
        kind: "hook".to_owned(),
        title: "Fallback Hook Event".to_owned(),
        weight: 100.0,
        gates: EventGates {
            hook: "on_test_deferred".to_owned(),
            ..EventGates::default()
        },
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Ok".to_owned(),
            ..EventChoice::default()
        }],
        ..EventTemplate::default()
    });
    lib.register_hook("on_test_deferred", "ev_hook_fallback");
    lib.insert_story(StoryTemplate {
        id: "st_existing".to_owned(),
        name: "Existing Non-Priority".to_owned(),
        priority: false,
        stages: vec![StoryStage {
            id: "s0".to_owned(),
            event_id: "ev_exist_0".to_owned(),
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    });
    let mut dead_scope_specs = OrdMap::new();
    dead_scope_specs.insert(
        "other".to_owned(),
        json!({ "mode": "cast_key", "key": "dead_cast" }),
    );
    lib.insert_story(StoryTemplate {
        id: "st_dead_prio_deferred".to_owned(),
        name: "Dead Scope Prio Deferred".to_owned(),
        priority: true,
        scope_specs: dead_scope_specs,
        required_living_scopes: vec!["other".to_owned()],
        start: StoryStart {
            mode: "hook".to_owned(),
            hook: "on_talk".to_owned(),
            ..StoryStart::default()
        },
        stages: vec![StoryStage {
            id: "s0".to_owned(),
            event_id: "ev_dead_deferred".to_owned(),
            wait_seasons: 2,
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    });
    lib.insert_story(StoryTemplate {
        id: "st_valid_deferred".to_owned(),
        name: "Valid Deferred".to_owned(),
        priority: true,
        start: StoryStart {
            mode: "hook".to_owned(),
            hook: "on_test_deferred".to_owned(),
            ..StoryStart::default()
        },
        stages: vec![StoryStage {
            id: "s0".to_owned(),
            event_id: "ev_valid_deferred".to_owned(),
            wait_seasons: 2,
            ..StoryStage::default()
        }],
        ..StoryTemplate::default()
    });

    let cfg = EventEngineConfig {
        stories_active_max_player: 1,
        ..EventEngineConfig::default()
    };
    let mut engine = EventEngine::new(lib, cfg);
    let empty_scopes = OrdMap::new();
    let existing = engine.start_story(
        &mut db,
        &StartStoryRequest {
            story_id: "st_existing",
            root_id: "p1",
            scopes: &empty_scopes,
            is_quest: false,
            year: 1200,
            season: 0,
            abs_season: 4800,
        },
    );
    assert!(existing.ok);

    // 1. Priority deferred story with dead `required_living_scopes` must fail preflight and NOT evict `st_existing`.
    let ctx_talk = mk_ctx(1200, 0, 55, Some(pid(1)));
    let _ = raise_hook_with_engine(&mut db, &mut engine, "on_talk", "p1", "p5", &ctx_talk);
    assert_eq!(
        db.event_store
            .stories
            .get(&existing.instance_id)
            .must("existing")?
            .status,
        "active",
        "dead-scope deferred priority story must not evict existing active story"
    );
    assert!(
        !db.event_store
            .stories
            .values()
            .any(|s| s.story_id == "st_dead_prio_deferred")
    );

    // 2. Valid deferred story consumes the hook dispatch and does NOT double-fire `ev_hook_fallback`.
    let ctx_arr = mk_ctx(1200, 0, 55, Some(pid(1)));
    let hook_ev =
        raise_hook_with_engine(&mut db, &mut engine, "on_test_deferred", "p1", "", &ctx_arr);
    assert!(
        hook_ev.is_none(),
        "deferred story start must consume hook dispatch without also firing hook template"
    );
    assert!(
        db.event_store
            .active_stories()
            .into_iter()
            .any(|s| s.story_id == "st_valid_deferred")
    );
    // Sanity check: once `st_valid_deferred` is already active, the same hook DOES reach `ev_hook_fallback`.
    let fallback_ev =
        raise_hook_with_engine(&mut db, &mut engine, "on_test_deferred", "p1", "", &ctx_arr);
    assert_eq!(
        fallback_ev.as_ref().map(|e| e.template_id.as_str()),
        Some("ev_hook_fallback")
    );

    // 3. `chronicle_hidden` unified with `l10n_chronicle::is_hidden_chronicle`.
    db.upsert_event(
        eid(61),
        js(r#"{"id":"e61","year":1180,"text":"Kind hidden.","event_type":"story","kind":"hidden","data":{"id":"N-kind-01"}}"#)?,
    );
    db.upsert_event(
        eid(62),
        js(r#"{"id":"e62","year":1180,"text":"Uncovered.","event_type":"hidden","data":{"id":"N-unc-01","secret":true,"uncovered":true}}"#)?,
    );
    db.upsert_event(
        eid(63),
        js(r#"{"id":"e63","year":1180,"text":"Data hidden.","event_type":"story","data":{"id":"N-hid-02","hidden":true}}"#)?,
    );
    let env = build_env(&db, "p1", "", None, 1200, 0, 4800);
    assert!(eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-kind-01", "value": true }),
        &env,
        &db
    ));
    assert!(eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-unc-01", "value": false }),
        &env,
        &db
    ));
    assert!(!eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-unc-01", "value": true }),
        &env,
        &db
    ));
    assert!(eval_custom_condition(
        "chronicle_hidden",
        &json!({ "chronicle_id": "N-hid-02", "value": true }),
        &env,
        &db
    ));

    // 4. `set_npc_flag` accepts `ttl_seasons` alias alongside `expires_seasons`.
    let ev_ttl = LiveEvent {
        template_id: "ev_ttl_alias".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            label: "Tag".to_owned(),
            on_success: ChoiceOutcome {
                text: "tagged".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "set_npc_flag".to_owned(),
                    payload: json!({
                        "scope": "other",
                        "flag": "alias_mark",
                        "ttl_seasons": 3
                    }),
                }],
            },
            ..EventChoice::default()
        }],
        ..LiveEvent::default()
    };
    let mut rng = GodotPcg32::from_seed(44);
    let out_ttl = resolve_choice(&mut db, &mut rng, &ev_ttl, 0, 1200, 0, 4800);
    assert!(out_ttl.ok);
    assert_eq!(
        db.event_store
            .get_flag("flag:p2|alias_mark")
            .must("alias_mark")?
            .expires_season,
        Some(4803)
    );
    assert!(has_flag_active(&db, "p2", "alias_mark", 4802));
    assert!(!has_flag_active(&db, "p2", "alias_mark", 4803));
    Ok(())
}
