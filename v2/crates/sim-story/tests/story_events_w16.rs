//! Wave 16 Sub-Lane `4A` regression suite (`RC16-4A-P0-01..03`, `P1-01..07`, `P2-01..10`,
//! `P3-01..08`, contracts `IC-W16-M2-01(A)` & `IC-W16-M2-09`).

use std::path::PathBuf;

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::{
    CastLifeEventsDef, CastLifeScenarioDef, DataVal, EventFollowupRecord, FsAssetSource, GameData,
    MarketRecord, PersonRecord, ScenarioOutcomeDef,
};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};
use sim_story::{
    cast_life::arrivals::tick_s8_cast_life_from_gd,
    cast_life::marriages::{can_pair_marry, tick_s8_marriages_with_claims},
    data_cache::install_from_game_data,
    events::conditions::Condition,
    events::conditions_custom::sect_at_war,
    events::convert::convert_event_template,
    events::gates::{HookGatePayload, NpcSpec, eligible_weight_with_payload, season_event_count},
    events::mercy_perk::{MercyChoice, apply_mercy_action},
    events::pulse::{deliver_player_event, has_pending_event_in_world},
    events::stories::{
        ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventEngineConfig, EventTemplate,
        LiveEvent, TemplateLibrary,
    },
    events::validator::{QueuedEvent, is_actor_claimed_synced, roll_npc_events, save_queue},
    events::{
        CombatCheckOutcome, EventEngine, resolve_choice_with_combat, resolve_choice_with_gd,
        tick_s8_event_engine,
    },
    scripted::{ScriptedEventDef, tick_s8_scripted},
};
use sim_world::tick_ctx::{ActorClaims, TickCtx};
use sim_world::ties::tie_tick::run_s8b_ties;
use sim_world::ties::ties_ops::{TiesConfig, soft_level};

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
id_fn!(pid => PersonId, sid => SectId, plid => PlaceId, tid => TieId);

fn js<T: DeserializeOwned>(s: &str) -> Res<T> {
    serde_json::from_str(s).must("json")
}

fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&dir, None)).must("load assets/data")
}

fn mk_p(n: u32, name: &str, gender: &str, realm: i64, is_player: bool) -> Res<PersonRecord> {
    js(&format!(
        r#"{{"id":"p{n}","name":"{name}","alive":true,"is_player":{is_player},"gender":"{gender}","age":25.0,"realm_index":{realm},"location_id":"l1","sect_id":"s1","vitality":1.0}}"#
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

fn seed_basic_world(db: &mut WorldDb) -> Res {
    for (n, key, reg) in [
        (1, "alpha", "r1"),
        (2, "beta", "r2"),
        (3, "gamma", "r_none"),
    ] {
        let s = format!(r#"{{"id":"s{n}","key":"{key}","name":"{key}","status":"active"}}"#);
        let p = format!(r#"{{"id":"l{n}","name":"Place{n}","region_id":"{reg}","kind":"city"}}"#);
        db.sects.insert_with_id(sid(n), js(&s)?);
        let mut pl: sim_data::PlaceRecord = js(&p)?;
        pl.extras.insert("biome".to_owned(), json!("plain"));
        db.places.insert_with_id(plid(n), pl);
        if n <= 2 {
            let mut fields = OrdMap::new();
            fields.insert("regions".to_owned(), json!({ format!("r{n}"): true }));
            let id = format!("mk:s{n}");
            db.markets.insert(id.clone(), MarketRecord { id, fields });
        }
    }
    Ok(())
}

// -----------------------------------------------------------------------------
// P0 Regression Tests
// -----------------------------------------------------------------------------

#[test]
fn rc16_4a_p0_01_offer_dao_lu_enforces_eligibility_and_blocks_bigamy_and_dead() -> Res {
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let p1 = mk_p(1, "Lâm Thanh", "male", 1, true)?;
    let mut p2_married = mk_p(2, "Tô Tuyết", "female", 1, false)?;
    p2_married.spouse_id = Some("p99".to_owned());
    p2_married.marital_status = Some("married".to_owned());
    p2_married.attitude = Some(json!(90));
    let mut p3_dead = mk_p(3, "Trần Mai", "female", 1, false)?;
    p3_dead.alive = false;
    p3_dead.attitude = Some(json!(90));
    let mut p4_master = mk_p(4, "Bạch Sư", "female", 1, false)?;
    p4_master.attitude = Some(json!(90));
    let mut p5_ok = mk_p(5, "Hứa Linh", "female", 1, false)?;
    p5_ok.attitude = Some(json!(85));
    let mut p1_mut = p1;
    p1_mut.master_id = Some("p4".to_owned());
    db.upsert_person(pid(1), p1_mut);
    db.upsert_person(pid(2), p2_married);
    db.upsert_person(pid(3), p3_dead);
    db.upsert_person(pid(4), p4_master);
    db.upsert_person(pid(5), p5_ok);
    let _ = db.try_switch_player(Some(pid(1)));

    let make_ev = |target: &str, eff: EventEffect| LiveEvent {
        template_id: format!("ev_dl_{target}"),
        source: "story".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: target.to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Swear".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![eff],
            },
            ..Default::default()
        }],
        ..Default::default()
    };

    let mut rng = GodotPcg32::from_seed(101);
    for (bad, eff) in [
        ("p2", EventEffect::OfferDaoLu),
        ("p3", EventEffect::OfferDaoLu),
        ("p4", EventEffect::OfferDaoLu),
        (
            "p2",
            EventEffect::TieOp {
                op: "pin_dao_lu".to_owned(),
                other_id: None,
                strength: 0,
                holder: "npc".to_owned(),
                authored: true,
                allow_vow_break: false,
            },
        ),
    ] {
        let out =
            resolve_choice_with_gd(&mut db, None, &mut rng, &make_ev(bad, eff), 0, 1201, 4804);
        assert!(out.blocked && !out.ok, "expected {bad} blocked: {out:?}");
        assert!(db.people.get(pid(1)).must("p1")?.spouse_id.is_none());
        assert_eq!(
            db.people.get(pid(2)).must("p2")?.spouse_id.as_deref(),
            Some("p99")
        );
        let q_len = db
            .world
            .w_tie_queue
            .as_ref()
            .and_then(|m| m.get("items").or_else(|| m.get("queue")))
            .and_then(Value::as_array)
            .map_or(0, Vec::len);
        assert_eq!(q_len, 0, "no tie ops should enqueue for blocked {bad}");
    }

    // Even if an `always` effect kills the NPC mid-choice after upfront precheck passed, commit-site
    // `try_commit_event_dao_lu` must refuse to mutate `spouse_id` or enqueue `"pinned"`.
    let mut p6_doomed = mk_p(6, "Vân Nhi", "female", 1, false)?;
    p6_doomed.attitude = Some(json!(90));
    db.upsert_person(pid(6), p6_doomed);
    let mid_kill_ev = LiveEvent {
        template_id: "ev_dl_mid_kill".to_owned(),
        source: "story".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p6".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Swear".to_owned(),
            always: vec![EventEffect::Custom {
                effect_type: "kill_npc".to_owned(),
                payload: json!({ "scope": "other" }),
            }],
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::OfferDaoLu],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let out_mid = resolve_choice_with_gd(&mut db, None, &mut rng, &mid_kill_ev, 0, 1201, 4804);
    assert!(out_mid.lines.iter().any(|l| l == "dao_lu:blocked"));
    assert!(db.people.get(pid(1)).must("p1")?.spouse_id.is_none());

    // Eligible single `p5`: succeeds synchronously and flushes cleanly in `S8b`.
    let out_ok = resolve_choice_with_gd(
        &mut db,
        None,
        &mut rng,
        &make_ev("p5", EventEffect::OfferDaoLu),
        0,
        1201,
        4804,
    );
    assert!(out_ok.ok && !out_ok.blocked);
    assert_eq!(
        db.people.get(pid(1)).must("p1")?.spouse_id.as_deref(),
        Some("p5")
    );
    assert_eq!(
        db.people.get(pid(5)).must("p5")?.marital_status.as_deref(),
        Some("married")
    );
    let ctx = mk_ctx(1201, 0, 55, Some(pid(1)));
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), ctx.abs_season);
    let has_dl = sim_world::ties::ties_ops::has_pin(&db, pid(1), pid(5), "dao_lu");
    assert!(has_dl, "S8b must flush valid dao_lu tie for eligible pair");
    Ok(())
}

#[test]
fn rc16_4a_p0_02_event_combat_invokes_injected_combat_callback() -> Res {
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let mut p1 = mk_p(1, "Lâm Thanh", "male", 0, true)?;
    p1.power = Some(50.0);
    let mut p2 = mk_p(2, "Hắc Sát", "male", 4, false)?;
    p2.power = Some(500_000.0);
    db.upsert_person(pid(1), p1);
    db.upsert_person(pid(2), p2);
    let _ = db.try_switch_player(Some(pid(1)));

    let ev = LiveEvent {
        template_id: "ev_combat_cb".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            id: "fight".to_owned(),
            label: "Fight".to_owned(),
            check: EventCheck::Combat {
                enemy_id: "event_npc".to_owned(),
                base_prob: 0.5,
                situation: "ambush".to_owned(),
                mercy_allowed: false,
                no_heal: true,
            },
            on_success: ChoiceOutcome {
                text: "VICTORY".to_owned(),
                effects: vec![EventEffect::SetFlag {
                    scope: "root".to_owned(),
                    name: "won_cb".to_owned(),
                    value: true,
                    ttl_seasons: None,
                }],
            },
            on_failure: ChoiceOutcome {
                text: "DEFEAT".to_owned(),
                effects: vec![EventEffect::SetFlag {
                    scope: "root".to_owned(),
                    name: "lost_cb".to_owned(),
                    value: true,
                    ttl_seasons: None,
                }],
            },
            ..Default::default()
        }],
        ..Default::default()
    };

    let mut rng = GodotPcg32::from_seed(42);
    let mut seen_req = false;
    let mut win_cb = |db_mut: &mut WorldDb,
                      req: &sim_story::events::CombatCheckRequest<'_>,
                      _r: &mut GodotPcg32| {
        seen_req = req.root_pid == pid(1)
            && req.enemy_id == Some(pid(2))
            && req.situation == "ambush"
            && req.no_heal
            && req.place_id == "l1"
            && req.ground_tags.iter().any(|t| t == "plain");
        if let Some(p) = db_mut.people.get_mut(req.root_pid) {
            p.age += 2.5; // Simulate BurnLife life_cost_years settlement
        }
        Some(CombatCheckOutcome {
            won: true,
            lines: vec!["combat_engine:win".to_owned()],
        })
    };
    let out_win = resolve_choice_with_combat(
        &mut db,
        None,
        &mut rng,
        &ev,
        0,
        (1201, 4804),
        Some(&mut win_cb),
    );
    assert!(
        seen_req,
        "CombatCheckRequest must forward all combat metadata"
    );
    assert!(out_win.ok && out_win.success && out_win.text == "VICTORY");
    assert!(out_win.lines.iter().any(|l| l == "combat_engine:win"));
    assert!((db.people.get(pid(1)).must("p1")?.age - 27.5).abs() < 1e-6);

    // Now make player vastly stronger, but callback returns `won = false` -> must select `on_failure`.
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.power = Some(9_000_000.0);
    }
    let mut lose_cb = |_db: &mut WorldDb,
                       _req: &sim_story::events::CombatCheckRequest<'_>,
                       _r: &mut GodotPcg32| {
        Some(CombatCheckOutcome {
            won: false,
            lines: vec!["combat_engine:loss".to_owned()],
        })
    };
    let out_loss = resolve_choice_with_combat(
        &mut db,
        None,
        &mut rng,
        &ev,
        0,
        (1201, 4804),
        Some(&mut lose_cb),
    );
    assert!(out_loss.ok && !out_loss.success && out_loss.text == "DEFEAT");
    assert!(out_loss.lines.iter().any(|l| l == "combat_engine:loss"));
    assert!(db.event_store.get_flag("flag:p1|lost_cb").is_some());
    Ok(())
}

#[test]
fn rc16_4a_p0_03_dao_glimpse_omits_empty_way_id_and_preserves_focus_prefs_bonus() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let mut p1 = mk_p(1, "Lâm Thanh", "male", 2, true)?;
    p1.linh_can = Some(json!({ "elements": { "kim": 60, "hoa": 60 }, "variants": {}, "road": {} }));
    db.upsert_person(pid(1), p1);
    let _ = db.try_switch_player(Some(pid(1)));

    let run_glimpse = |db: &mut WorldDb, payload: Value| -> Res<Value> {
        let ev = LiveEvent {
            template_id: "ev_test_glimpse".to_owned(),
            source: "pulse".to_owned(),
            root_id: "p1".to_owned(),
            choices: vec![EventChoice {
                id: "c0".to_owned(),
                label: "Meditate".to_owned(),
                on_success: ChoiceOutcome {
                    text: "ok".to_owned(),
                    effects: vec![EventEffect::Custom {
                        effect_type: "dao_glimpse".to_owned(),
                        payload,
                    }],
                },
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut rng = GodotPcg32::from_seed(7);
        let out = resolve_choice_with_gd(db, Some(&gd), &mut rng, &ev, 0, 1201, 4804);
        assert!(out.ok);
        db.people
            .get_mut(pid(1))
            .and_then(|p| p.extras.shift_remove("pending_dao_glimpse"))
            .must("pending_dao_glimpse")
    };

    // 1. Live-shaped payload with `preferred_category`, `preferred_ways`, `offer_bonus`, no `way_id`
    let g1 = run_glimpse(
        &mut db,
        json!({
            "type": "dao_glimpse",
            "preferred_category": "combat",
            "preferred_ways": ["kiem_dao"],
            "offer_bonus": 1
        }),
    )?;
    assert!(
        g1.get("way_id").is_none(),
        "empty way_id MUST be omitted: {g1}"
    );
    assert_eq!(
        g1.get("focus_category").and_then(Value::as_str),
        Some("combat")
    );
    assert_eq!(g1.get("category").and_then(Value::as_str), Some("combat"));
    assert_eq!(g1.get("preferred_ways"), Some(&json!(["kiem_dao"])));
    assert_eq!(g1.get("bonus").and_then(Value::as_i64), Some(1));
    assert!(
        g1.get("slot_key")
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty())
    );
    assert_eq!(
        g1.get("source_event").and_then(Value::as_str),
        Some("ev_test_glimpse")
    );

    // 2. Unconstrained payload
    let g2 = run_glimpse(&mut db, json!({ "type": "dao_glimpse" }))?;
    assert!(g2.get("way_id").is_none());
    assert_eq!(g2.get("focus_category").and_then(Value::as_str), Some(""));
    assert_eq!(g2.get("category").and_then(Value::as_str), Some("any"));

    // 3. Explicit non-empty way_id
    let g3 = run_glimpse(&mut db, json!({ "type": "dao_glimpse", "way_id": "kiem" }))?;
    assert_eq!(g3.get("way_id").and_then(Value::as_str), Some("kiem"));
    Ok(())
}

// -----------------------------------------------------------------------------
// P1 Regression Tests
// -----------------------------------------------------------------------------

#[test]
fn rc16_4a_p1_01_event_beast_egg_insect_brood_pill_quality_and_herb_age() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let p1 = mk_p(1, "Lâm Thanh", "male", 0, true)?;
    db.upsert_person(pid(1), p1);
    let _ = db.try_switch_player(Some(pid(1)));

    let ev = LiveEvent {
        template_id: "ev_p1_01".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Claim".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::Custom {
                        effect_type: "beast_egg".to_owned(),
                        payload: json!({ "rarity": 1 }),
                    },
                    EventEffect::Custom {
                        effect_type: "insect_brood".to_owned(),
                        payload: json!({}),
                    },
                    EventEffect::Custom {
                        effect_type: "pill".to_owned(),
                        payload: json!({ "quality": 3 }),
                    },
                    EventEffect::Custom {
                        effect_type: "herb".to_owned(),
                        payload: json!({}),
                    },
                ],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let mut rng = GodotPcg32::from_seed(123);
    let out = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev, 0, 1201, 4804);
    assert!(out.ok, "unexpected failure: {out:?}");

    let owned: Vec<_> = db
        .items_by_owner("p1")
        .iter()
        .filter_map(|&id| db.items.get(id))
        .collect();
    let egg = owned
        .iter()
        .find(|i| i.kind.as_deref() == Some("beast_egg"))
        .must("beast_egg")?;
    assert!(egg.family_id.as_deref().is_some_and(|s| !s.is_empty()));
    assert_eq!(egg.realm_index, Some(0));
    assert_eq!(egg.tier, Some(0));
    assert_eq!(egg.value, Some(120.0));
    assert_eq!(egg.qty, Some(1.0));
    assert!(
        egg.tags
            .as_ref()
            .and_then(Value::as_array)
            .is_some_and(|a| a.len() >= 2)
    );

    let brood = owned
        .iter()
        .find(|i| i.kind.as_deref() == Some("insect_brood"))
        .must("tier-0 insect_brood must be granted at Luyen Khi")?;
    assert!(brood.species_id.as_deref().is_some_and(|s| !s.is_empty()));
    assert_eq!(brood.tier, Some(0));
    assert_eq!(brood.realm_index, Some(0));
    assert_eq!(brood.value, Some(120.0));
    assert_eq!(brood.qty, Some(1.0));
    assert_eq!(brood.start_count, Some(20));

    let pill = owned
        .iter()
        .find(|i| i.kind.as_deref() == Some("pill"))
        .must("pill")?;
    assert_eq!(pill.quality.as_ref().and_then(Value::as_i64), Some(3));

    let herb = owned
        .iter()
        .find(|i| i.kind.as_deref() == Some("herb"))
        .must("herb")?;
    assert_eq!(herb.age, Some(5.0));
    Ok(())
}

#[test]
fn rc16_4a_p1_02_validator_roll_npc_events_restores_relocated_npc_on_reject() -> Res {
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let root = mk_p(1, "Lưu Phong", "male", 1, false)?;
    let mut reloc = mk_p(2, "Cố Hàn", "male", 1, false)?;
    reloc.location_id = Some("l2".to_owned());
    reloc.agent = Some(json!({ "travel": { "dest": "l3", "eta": 2 } }));
    db.upsert_person(pid(1), root);
    db.upsert_person(pid(2), reloc);

    // Pulse template binds any living NPC (relocating p2 from l2 to l1) but its single choice is
    // unaffordable (stone_cost = 999999) so `unlocked.is_empty()` triggers post-bind rollback!
    let mut tpl = EventTemplate {
        id: "ev_reloc_reject".to_owned(),
        kind: "pulse".to_owned(),
        weight: 100.0,
        npc_capable: true,
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Expensive".to_owned(),
            stone_cost: 999_999.0,
            ..Default::default()
        }],
        ..Default::default()
    };
    tpl.gates.npc = NpcSpec {
        mode: "any".to_owned(),
        ..Default::default()
    };
    let mut lib = TemplateLibrary::default();
    lib.pulse_events.insert(tpl.id.clone(), tpl);
    let engine = EventEngine::new(lib, EventEngineConfig::default());

    for seed in 1_u64..40 {
        let mut rng = GodotPcg32::from_seed(seed);
        let ctx = mk_ctx(1201, 0, seed, None);
        let (eids, _) = roll_npc_events(&mut db, &engine, &mut rng, &ctx);
        assert!(eids.is_empty());
        let p2_after = db.people.get(pid(2)).must("p2")?;
        assert_eq!(p2_after.location_id.as_deref(), Some("l2"));
        assert_eq!(
            p2_after
                .agent
                .as_ref()
                .and_then(|a| a.get("travel"))
                .and_then(|t| t.get("dest"))
                .and_then(Value::as_str),
            Some("l3"),
            "agent.travel must be restored verbatim after post-bind rejection"
        );
    }
    Ok(())
}

#[test]
fn rc16_4a_p1_03_scenario_match_directional_enmity_and_expired_claims() -> Res {
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let mut p1 = mk_p(1, "Trương Nhất", "male", 2, false)?;
    let mut p2 = mk_p(2, "Lý Nhị", "male", 2, false)?;
    p1.cast_key = Some("ck_one".to_owned());
    p2.cast_key = Some("ck_two".to_owned());
    db.upsert_person(pid(1), p1);
    db.upsert_person(pid(2), p2);

    // One-sided enmity: ONLY `p2` holds enmity toward `p1` (`dir["p2"] = {s: 6000}`, `dir["p1"] = {s: 0}`).
    let tie: sim_data::TieRecord = js(&json!({
        "id": "t1",
        "a": "p1",
        "b": "p2",
        "soft": {
            "kind": "enmity",
            "dir": {
                "p1": { "s": 0, "u": 4804 },
                "p2": { "s": 6000, "u": 4804 }
            }
        }
    })
    .to_string())?;
    db.upsert_tie(tid(1), tie);

    // Scenario requiring slot[0] (`ck_one`) to hold enmity toward slot[1] (`ck_two`): MUST NOT match!
    let make_sc = |id: &str, ck0: &str, ck1: &str| CastLifeScenarioDef {
        id: id.to_owned(),
        season: -1,
        actors: vec![
            DataVal::from_json(&json!({ "cast_keys": [ck0] })),
            DataVal::from_json(&json!({ "cast_keys": [ck1], "tie_to_first": "enmity" })),
        ],
        outcomes: vec![ScenarioOutcomeDef {
            id: "done".to_owned(),
            weight: 1.0,
            effects: {
                let mut m = OrdMap::new();
                m.insert(
                    "set_world_flags".to_owned(),
                    DataVal::from_json(&json!([format!("fired_{id}")])),
                );
                m
            },
            ..Default::default()
        }],
        ..Default::default()
    };

    let mut gd = GameData::default();
    let sc_wrong = make_sc("wrong_dir", "ck_one", "ck_two");
    gd.cast_life_events = CastLifeEventsDef {
        max_scenarios_per_season: 4,
        ..Default::default()
    };
    gd.cast_life_events
        .scenarios
        .intern(sc_wrong.id.clone(), sc_wrong);
    let mut claims = ActorClaims::default();
    let mut ctx = mk_ctx(1201, 0, 9, None);
    let _ = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    assert!(
        db.event_store
            .get_flag("flag:world|fired_wrong_dir")
            .is_none(),
        "(p1, p2) must NOT match SoftKind('enmity') when only p2 hates p1"
    );

    // Reversed `(p2, p1)` WITH an expired in-memory claim on `p2` MUST match!
    let _ = claims.try_claim_at(pid(2), "old_arc", 4800, 4800);
    gd.cast_life_events = CastLifeEventsDef {
        max_scenarios_per_season: 4,
        ..Default::default()
    };
    let sc_right = make_sc("right_dir", "ck_two", "ck_one");
    gd.cast_life_events
        .scenarios
        .intern(sc_right.id.clone(), sc_right);
    let _ = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    assert!(
        db.event_store
            .get_flag("flag:world|fired_right_dir")
            .is_some(),
        "(p2, p1) must match SoftKind('enmity') and ignore expired in-memory claim"
    );
    Ok(())
}

#[test]
fn rc16_4a_p1_04_cast_life_forwards_deed_flag_on_courtship_and_dispute() -> Res {
    // Part A: scenario `"dispute"` outcome transitions `friend = 90` -> `"rival"` via `deed: true`.
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let mut p1 = mk_p(1, "Giang Vân", "male", 2, false)?;
    let mut p2 = mk_p(2, "Tạ Lân", "male", 2, false)?;
    p1.cast_key = Some("ck_a".to_owned());
    p2.cast_key = Some("ck_b".to_owned());
    db.upsert_person(pid(1), p1);
    db.upsert_person(pid(2), p2);
    let friend_tie: sim_data::TieRecord = js(&json!({
        "id": "t1",
        "a": "p1",
        "b": "p2",
        "soft": { "kind": "friend", "s": 9000, "u": 4804 }
    })
    .to_string())?;
    db.upsert_tie(tid(1), friend_tie);

    let mut gd = GameData::default();
    gd.cast_life_events.max_scenarios_per_season = 4;
    let sc_disp = CastLifeScenarioDef {
        id: "sc_dispute".to_owned(),
        season: -1,
        actors: vec![
            DataVal::from_json(&json!({ "cast_keys": ["ck_a"] })),
            DataVal::from_json(&json!({ "cast_keys": ["ck_b"] })),
        ],
        outcomes: vec![ScenarioOutcomeDef {
            id: "dispute".to_owned(),
            weight: 1.0,
            effects: {
                let mut m = OrdMap::new();
                m.insert(
                    "ties_add".to_owned(),
                    DataVal::from_json(
                        &json!([{ "a_idx": 0, "b_idx": 1, "kind": "rival", "delta": 20 }]),
                    ),
                );
                m
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    gd.cast_life_events
        .scenarios
        .intern(sc_disp.id.clone(), sc_disp);
    let mut claims = ActorClaims::default();
    let mut ctx = mk_ctx(1201, 0, 17, None);
    let _ = tick_s8_cast_life_from_gd(&mut db, &gd, &mut claims, &mut ctx);
    let _ = run_s8b_ties(&mut db, &TiesConfig::default(), ctx.abs_season);
    let rec = db
        .tie_by_pair(pid(1), pid(2))
        .and_then(|id| db.ties.get(id))
        .must("tie")?;
    assert_eq!(
        rec.soft
            .as_ref()
            .and_then(|s| s.get("kind"))
            .and_then(Value::as_str),
        Some("rival"),
        "dispute scenario must forward deed=true so rival replaces friend=90"
    );
    assert!(soft_level(&TiesConfig::default(), rec, ctx.abs_season) > 0);
    Ok(())
}

#[test]
fn rc16_4a_p1_05_artifact_and_cong_phap_offsets_stack_with_default_offset() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    db.upsert_person(pid(1), mk_p(1, "Lâm Thanh", "male", 0, true)?);
    db.upsert_person(pid(2), mk_p(2, "Tô Trúc", "female", 1, false)?);

    let grant =
        |db: &mut WorldDb, root: &str, ty: &str, payload: Value| -> Res<sim_data::ItemRecord> {
            let before = db.items_by_owner(root).len();
            let ev = LiveEvent {
                template_id: format!("ev_{ty}"),
                source: "pulse".to_owned(),
                root_id: root.to_owned(),
                choices: vec![EventChoice {
                    id: "c0".to_owned(),
                    label: "Take".to_owned(),
                    on_success: ChoiceOutcome {
                        text: "ok".to_owned(),
                        effects: vec![EventEffect::Custom {
                            effect_type: ty.to_owned(),
                            payload,
                        }],
                    },
                    ..Default::default()
                }],
                ..Default::default()
            };
            let mut rng = GodotPcg32::from_seed(33);
            let out = resolve_choice_with_gd(db, Some(&gd), &mut rng, &ev, 0, 1201, 4804);
            assert!(out.ok);
            let ids = db.items_by_owner(root);
            assert_eq!(ids.len(), before + 1);
            let last_id = *ids.last().must("new item")?;
            db.items.get(last_id).cloned().must("item rec")
        };

    // Luyện Khí: art_cap=2, default_artifact_grade_offset=-1 -> g_default=1
    let a0 = grant(&mut db, "p1", "artifact", json!({ "grade_offset": 0 }))?;
    assert_eq!(
        a0.grade,
        Some(1),
        "grade_offset=0 must stack with def=-1 -> grade 1"
    );
    let am1 = grant(&mut db, "p1", "artifact", json!({ "grade_offset": -1 }))?;
    assert_eq!(
        am1.grade,
        Some(0),
        "grade_offset=-1 must stack with def=-1 -> grade 0"
    );

    // Trúc Cơ: cp_cap=2, default_cong_phap_tier_offset=-1 -> t_default=1
    let cp0 = grant(&mut db, "p2", "cong_phap", json!({ "tier_offset": 0 }))?;
    assert_eq!(
        cp0.tier,
        Some(1),
        "tier_offset=0 at Truc Co must stack with def=-1 -> tier 1"
    );
    Ok(())
}

#[test]
fn rc16_4a_p1_06_sect_grant_and_unmarketed_region_never_drain_unrelated_pools() -> Res {
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let mut rogue = mk_p(1, "Tán Tu", "male", 1, true)?;
    rogue.sect_id = None;
    rogue.location_id = Some("l1".to_owned());
    let mut dead_npc = mk_p(2, "Tử Giả", "male", 1, false)?;
    dead_npc.alive = false;
    db.upsert_person(pid(1), rogue);
    db.upsert_person(pid(2), dead_npc);
    let _ = db.try_switch_player(Some(pid(1)));

    let pool1 = Holder::Pool(MarketKey("s1".to_owned()));
    let pool2 = Holder::Pool(MarketKey("s2".to_owned()));
    let _ = db
        .ledger
        .mint(&pool1, 5_000.0, &MoneyCause::Custom("seed".to_owned()));
    let _ = db
        .ledger
        .mint(&pool2, 5_000.0, &MoneyCause::Custom("seed".to_owned()));
    let _ = db.ledger.mint(
        &Holder::Player,
        100.0,
        &MoneyCause::Custom("seed".to_owned()),
    );

    // 1. Rogue player `source: "sect"` stone grant -> 0.0 granted, pool1 untouched.
    let ev_grant = LiveEvent {
        template_id: "ev_sect_grant".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Claim".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "linh_thach_routed".to_owned(),
                    payload: json!({ "amount": 50.0, "source": "sect", "sect": "" }),
                }],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let mut rng = GodotPcg32::from_seed(11);
    let out1 = resolve_choice_with_gd(&mut db, None, &mut rng, &ev_grant, 0, 1201, 4804);
    assert!(out1.lines.iter().any(|l| l == "stones:empty"));
    assert!((db.ledger.balance(&Holder::Player) - 100.0).abs() < 1e-6);
    assert!((db.ledger.balance(&pool1) - 5_000.0).abs() < 1e-6);

    // 2. Charge routed to dead `"other_purse"` -> burns cleanly without crediting pool1!
    let ev_charge = LiveEvent {
        template_id: "ev_dead_charge".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        place_id: "l1".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Pay".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "linh_thach_routed".to_owned(),
                    payload: json!({ "amount": -20.0, "source": "other_purse", "sect": "" }),
                }],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let out2 = resolve_choice_with_gd(&mut db, None, &mut rng, &ev_charge, 0, 1201, 4804);
    assert!((out2.paid - 20.0).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Player) - 80.0).abs() < 1e-6);
    assert!((db.ledger.balance(&pool1) - 5_000.0).abs() < 1e-6);
    assert!((db.ledger.balance(&Holder::Npc(pid(2)))).abs() < 1e-6);

    // 3. Unmarketed region (`l3` -> `r_none`): normal grant must NOT drain unrelated pool1/pool2!
    let ev_unmk = LiveEvent {
        template_id: "ev_unmk".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        place_id: "l3".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Loot".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::StonesDelta {
                    amount: 30.0,
                    cause: "event_reward".to_owned(),
                }],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let out3 = resolve_choice_with_gd(&mut db, None, &mut rng, &ev_unmk, 0, 1201, 4804);
    assert!(out3.lines.iter().any(|l| l == "stones:empty"));
    assert!((db.ledger.balance(&pool1) - 5_000.0).abs() < 1e-6);
    assert!((db.ledger.balance(&pool2) - 5_000.0).abs() < 1e-6);
    Ok(())
}

#[test]
fn rc16_4a_p1_07_event_tam_ma_and_dan_doc_resistance_budget_and_cap() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    // Give player high `dao_tam` + calm/alchemist resistance via traits & start near 95.0.
    let mut p1 = mk_p(1, "Lâm Thanh", "male", 1, true)?;
    p1.tam_ma = 95.0;
    p1.dan_doc = 95.0;
    let p2 = mk_p(2, "Địch Thủ", "male", 1, false)?;
    db.upsert_person(pid(1), p1);
    db.upsert_person(pid(2), p2);
    let _ = db.try_switch_player(Some(pid(1)));

    let ev = LiveEvent {
        template_id: "ev_tm_dd".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Endure".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::TamMaDelta { amount: 25.0 },
                    EventEffect::Custom {
                        effect_type: "dan_doc".to_owned(),
                        payload: json!({ "amount": 25.0 }),
                    },
                ],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let mut rng = GodotPcg32::from_seed(5);
    let _ = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev, 0, 1201, 4804);
    let p1_after = db.people.get(pid(1)).must("p1")?;
    assert!(
        p1_after.tam_ma <= 100.0,
        "tam_ma must clamp <= 100: {}",
        p1_after.tam_ma
    );
    assert!(
        p1_after.dan_doc <= 100.0,
        "dan_doc must clamp <= 100: {}",
        p1_after.dan_doc
    );

    // Verify per-effect ±15 budget clamp on NPC starting at 0.0.
    let mut npc = mk_p(3, "NPC", "male", 1, false)?;
    npc.tam_ma = 0.0;
    npc.dan_doc = 0.0;
    db.upsert_person(pid(3), npc);
    let mut ev_npc = ev;
    ev_npc.root_id = "p3".to_owned();
    let _ = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev_npc, 0, 1201, 4804);
    let npc_after = db.people.get(pid(3)).must("p3")?;
    assert!((npc_after.tam_ma - 15.0).abs() < 1e-6);
    assert!((npc_after.dan_doc - 15.0).abs() < 1e-6);

    // Verify `mercy_execute` also clamps `tam_ma <= 100.0`.
    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 0.0,
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
    };
    let (m_out, _) = apply_mercy_action(&mut db, &offer, "execute", 1201, 0, 4804);
    assert!(m_out.ok);
    assert!(db.people.get(pid(1)).must("p1")?.tam_ma <= 100.0);
    Ok(())
}

// -----------------------------------------------------------------------------
// P2 & P3 Comprehensive Regressions
// -----------------------------------------------------------------------------

#[test]
fn rc16_4a_p2_queue_marriages_evade_sect_att_peace_budgets_claims_wars_seclusion_gates() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    let mut p1 = mk_p(1, "Lâm Thanh", "male", 0, true)?;
    p1.sect_rank = Some("tong_chu".to_owned());
    db.upsert_person(pid(1), p1);
    let _ = db.try_switch_player(Some(pid(1)));

    // P2-01: `drain_queue_impl` skips 0-choice followup without removing it or burning season cap.
    let mut lib = TemplateLibrary::default();
    lib.insert_event(EventTemplate {
        id: "ev_empty_fu".to_owned(),
        kind: "followup_only".to_owned(),
        weight: 10.0,
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Locked".to_owned(),
            show_conditions: Condition::MinRealm { value: 4 },
            visible_when_locked: false,
            ..Default::default()
        }],
        ..Default::default()
    });
    db.event_store.set_followup(EventFollowupRecord {
        id: "u1".to_owned(),
        event_id: "ev_empty_fu".to_owned(),
        root_id: "p1".to_owned(),
        due_season: 4804,
        wait_seasons: 4,
        ..Default::default()
    });
    save_queue(
        &mut db,
        &[QueuedEvent {
            priority: 0,
            kind: "followup".to_owned(),
            root_id: "p1".to_owned(),
            followup_id: "u1".to_owned(),
            event_id: "ev_empty_fu".to_owned(),
            ..Default::default()
        }],
    );
    let mut eng = EventEngine::new(lib, EventEngineConfig::default());
    assert!(eng.drain_queue(&mut db, "p1", 1201, 0, 4804).is_none());
    assert!(db.event_store.followups.contains_key("u1"));
    assert_eq!(season_event_count(&db, "p1", 4804), 0);

    // P2-02: Procedural marriages reject same-clan, same-surname, and shared-parent siblings,
    // while high-realm elders scale age gap (`base * min_rl`).
    let mut m1 = mk_p(10, "Lâm Vũ", "male", 2, false)?;
    m1.clan_id = Some("c_lam".to_owned());
    let mut f_clan = mk_p(11, "Trần Hoa", "female", 2, false)?;
    f_clan.clan_id = Some("c_lam".to_owned());
    let f_sur = mk_p(12, "Lâm Nguyệt", "female", 2, false)?;
    let mut m_sib = mk_p(13, "Tô Phong", "male", 2, false)?;
    m_sib.parent_id = Some("p90".to_owned());
    let mut f_sib = mk_p(14, "Hứa Mai", "female", 2, false)?;
    f_sib.co_parent_id = Some("p90".to_owned());
    db.upsert_person(pid(10), m1);
    db.upsert_person(pid(11), f_clan);
    db.upsert_person(pid(12), f_sur);
    db.upsert_person(pid(13), m_sib);
    db.upsert_person(pid(14), f_sib);
    assert!(!can_pair_marry(&db, pid(13), pid(14), Some(pid(1))));

    let mut elder_m = mk_p(15, "Triệu Hạo", "male", 2, false)?;
    elder_m.age = 150.0;
    let mut elder_f = mk_p(16, "Chu Tuyết", "female", 2, false)?;
    elder_f.age = 70.0; // gap = 80 > 45, <= 45 * 2 = 90
    db.upsert_person(pid(15), elder_m);
    db.upsert_person(pid(16), elder_f);
    let mut rng = GodotPcg32::from_seed(77);
    let mut ctx = mk_ctx(1201, 0, 77, Some(pid(1)));
    let mres = tick_s8_marriages_with_claims(&mut db, &mut rng, None, &mut ctx);
    for (a, b) in &mres.pairs {
        assert!(
            !((*a == pid(10) && (*b == pid(11) || *b == pid(12)))
                || (*b == pid(10) && (*a == pid(11) || *a == pid(12))))
        );
    }

    // P2-03: `ev_a7p_19` / `ev_a7p_32` / `ev_a7p_49` must NOT misclassify to `"hide"`.
    for tid_ev in ["ev_a7p_19", "ev_a7p_32", "ev_a7p_49"] {
        if let Some(raw) = gd.events_templates.templates.get_by_key(tid_ev) {
            let conv = convert_event_template(raw, "pulse");
            let has_wrong_hide = conv.choices.iter().any(|c| {
                matches!(
                    &c.check,
                    EventCheck::Stat { evade: true, evade_kind, .. } if evade_kind == "hide"
                )
            });
            assert!(
                !has_wrong_hide,
                "{tid_ev} misclassified evade choice as hide"
            );
        }
    }

    // P2-04: Explicit unknown `other_sect` in `sect_attitude` is a no-op (no ambient fallback).
    let mut p2_npc = mk_p(20, "Khách", "male", 1, false)?;
    p2_npc.sect_id = Some("s2".to_owned());
    db.upsert_person(pid(20), p2_npc);
    let ev_sa = LiveEvent {
        template_id: "ev_sa_miss".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p20".to_owned(),
        sect_id: "s1".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Act".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::Custom {
                    effect_type: "sect_attitude".to_owned(),
                    payload: json!({ "sect": "alpha", "other_sect": "nonexistent_sect", "amount": 25.0 }),
                }],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let _ = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev_sa, 0, 1201, 4804);
    assert!(db.sects.get(sid(1)).must("s1")?.attitude.is_none());

    // P2-06 (amended RC17-4A-06): Random/untemplated treasure & pill rolls obey Luyện Khí budget
    // caps (`treasures = []`, `pill_price_max = 150`), while explicitly authored rewards succeed.
    let ev_bgt = LiveEvent {
        template_id: "ev_bgt".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Act".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::Custom {
                        effect_type: "treasure".to_owned(),
                        payload: json!({}),
                    },
                    EventEffect::Custom {
                        effect_type: "treasure".to_owned(),
                        payload: json!({ "treasure": "linh_can_qua" }),
                    },
                    EventEffect::Custom {
                        effect_type: "pill".to_owned(),
                        payload: json!({ "recipe": "tay_tuy_dan" }),
                    },
                ],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let out_bgt = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev_bgt, 0, 1201, 4804);
    assert!(out_bgt.lines.iter().any(|l| l == "treasure:empty"));
    assert!(
        out_bgt
            .lines
            .iter()
            .any(|l| l.starts_with("item:treasure:"))
    );
    assert!(out_bgt.lines.iter().any(|l| l.starts_with("item:pill:")));

    // P2-07: Persisted actor claim missing `until_season` is expired (not permanent).
    let mut arcs = OrdMap::new();
    arcs.insert(
        "actor_claims".to_owned(),
        json!({ "p20": { "owner": "arc", "ref_id": "a1" } }),
    );
    db.world.w_npc_arcs = Some(arcs);
    assert!(!is_actor_claimed_synced(
        &db,
        &ActorClaims::default(),
        pid(20),
        None,
        4804
    ));

    // P2-08: `sect_at_war` ignores `status: "ended"` and checks Object-shaped `s.wars`.
    let mut w_wars = OrdMap::new();
    w_wars.insert(
        "wars".to_owned(),
        json!([{ "attacker": "s1", "defender": "s2", "status": "ended" }]),
    );
    db.world.w_wars = Some(w_wars);
    assert!(!sect_at_war(&db, "s1"));
    if let Some(s1) = db.sects.get_mut(sid(1)) {
        s1.wars = Some(json!({ "s2": true }));
    }
    assert!(sect_at_war(&db, "s1"));

    // P2-09: `on_year_start` does NOT fire during closed-door seclusion.
    let mut lib_yr = TemplateLibrary::default();
    let mut yr_tpl = EventTemplate {
        id: "ev_yr_hook".to_owned(),
        kind: "hook".to_owned(),
        weight: 100.0,
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Ok".to_owned(),
            ..Default::default()
        }],
        ..Default::default()
    };
    yr_tpl.gates.hook = "on_year_start".to_owned();
    lib_yr.hook_events.insert(yr_tpl.id.clone(), yr_tpl);
    lib_yr.register_hook("on_year_start", "ev_yr_hook");
    let mut yr_eng = EventEngine::new(lib_yr, EventEngineConfig::default());
    if let Some(p) = db.people.get_mut(pid(1)) {
        p.extras.insert("closed_door".to_owned(), Value::Bool(true));
    }
    let mut yr_ctx = mk_ctx(1202, 0, 12, Some(pid(1)));
    let _ = deliver_player_event(&mut db, &mut yr_eng, pid(1), &mut rng, &mut yr_ctx, false);
    assert!(
        !has_pending_event_in_world(&db),
        "on_year_start must not fire in seclusion"
    );

    // P2-10: Player `tong_chu` passes unbound `dao_lu_fits`.
    let dl_tpl = EventTemplate {
        id: "ev_dl_unbound".to_owned(),
        kind: "pulse".to_owned(),
        weight: 10.0,
        offers_dao_lu: true,
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Ok".to_owned(),
            offers_dao_lu: true,
            ..Default::default()
        }],
        ..Default::default()
    };
    let env_p1 = sim_story::events::materialize::build_env(&db, "p1", "", None, 1201, 0, 4804);
    assert!(eligible_weight_with_payload(&db, &dl_tpl, &env_p1, None) > 0.0);
    Ok(())
}

#[test]
fn rc16_4a_p2_05_and_p3_01_to_08_regressions() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = WorldDb::default();
    seed_basic_world(&mut db)?;
    db.upsert_person(pid(1), mk_p(1, "Lâm Thanh", "male", 0, true)?);
    db.upsert_person(pid(2), mk_p(2, "Cố Nhân", "female", 0, false)?);
    let _ = db.try_switch_player(Some(pid(1)));

    // P2-05 & P3-06: scripted `sect_diplomacy` `"peace"` clears truce AND `sect_war_end` archives war.
    if let Some(s1) = db.sects.get_mut(sid(1)) {
        s1.truce = Some(json!({ "s2": 12 }));
    }
    let mut ww = OrdMap::new();
    ww.insert(
        "wars".to_owned(),
        json!([{ "a": "s1", "d": "s2", "start_year": 1200, "start_season": 1, "casualties": 14, "goal": "border" }]),
    );
    db.world.w_wars = Some(ww);
    let mut muts = OrdMap::new();
    muts.insert(
        "sect_war_end".to_owned(),
        json!([{ "a": "alpha", "b": "beta", "relation": "truce", "truce_seasons": 8 }]),
    );
    muts.insert(
        "sect_diplomacy".to_owned(),
        json!([{ "a": "alpha", "b": "beta", "relation": "peace", "truce_seasons": 0 }]),
    );
    let ev_def = ScriptedEventDef {
        id: "swe_test_peace".to_owned(),
        year: 1201,
        season: 0,
        branches: vec![sim_story::scripted::ScriptedBranch {
            branch_id: "harmony".to_owned(),
            text: "Peace declared.".to_owned(),
            mutations: muts,
            ..Default::default()
        }],
        ..Default::default()
    };
    let mut claims = ActorClaims::default();
    let mut rng_sc = GodotPcg32::from_seed(1);
    let mut ctx = mk_ctx(1201, 0, 1, Some(pid(1)));
    let _ = tick_s8_scripted(&mut db, &[ev_def], &mut rng_sc, &mut claims, &mut ctx);
    let truce_s2 = db
        .sects
        .get(sid(1))
        .must("s1")?
        .truce
        .as_ref()
        .and_then(|t| t.get("s2"));
    assert!(
        truce_s2.is_none(),
        "relation='peace' with truce_seasons=0 must clear truce"
    );
    let archived = db
        .world
        .w_world_ledgers
        .as_ref()
        .and_then(|m| m.get("wars"))
        .and_then(Value::as_array)
        .must("archived wars ledger")?;
    assert_eq!(archived.len(), 1);
    assert_eq!(
        archived[0].get("casualties").and_then(Value::as_u64),
        Some(14)
    );

    // P3-01 (`tree_point` cap at Luyện Khí = 1), P3-05 (unknown `reveal_place` -> empty),
    // P3-08 (`tie_weaken`, `tie_end`, `trait_trigger`).
    let ev_p3 = LiveEvent {
        template_id: "ev_p3_mix".to_owned(),
        source: "pulse".to_owned(),
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Act".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![
                    EventEffect::Custom {
                        effect_type: "tree_point".to_owned(),
                        payload: json!({ "amount": 5 }),
                    },
                    EventEffect::Custom {
                        effect_type: "reveal_place".to_owned(),
                        payload: json!({ "place_id": "l99999" }),
                    },
                    EventEffect::Custom {
                        effect_type: "tie_weaken".to_owned(),
                        payload: json!({ "kind": "friend", "delta": 15 }),
                    },
                    EventEffect::Custom {
                        effect_type: "tie_end".to_owned(),
                        payload: json!({ "reason": "oath_broken" }),
                    },
                    EventEffect::Custom {
                        effect_type: "trait_trigger".to_owned(),
                        payload: json!({ "trigger": "near_death" }),
                    },
                ],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    let mut rng = GodotPcg32::from_seed(3);
    let out_p3 = resolve_choice_with_gd(&mut db, Some(&gd), &mut rng, &ev_p3, 0, 1201, 4804);
    assert_eq!(db.people.get(pid(1)).must("p1")?.tree_points, Some(1));
    assert!(out_p3.lines.iter().any(|l| l == "reveal_place:empty"));
    assert!(
        db.people
            .get(pid(1))
            .must("p1")?
            .extras
            .get("revealed_places")
            .is_none()
    );
    assert!(out_p3.lines.iter().any(|l| l.starts_with("tie_weaken:")));
    assert!(out_p3.lines.iter().any(|l| l == "tie_end:p2:oath_broken"));
    assert!(
        out_p3
            .lines
            .iter()
            .any(|l| l == "trait_trigger:near_death->scarred")
    );

    // P3-07: `secret_realm_ok` does not leak `ev_sr_close_r1` when firing `Thiết Mã Cảnh` (no slot).
    let lib_live = TemplateLibrary::from_game_data(&gd);
    if let (Some(tm), Some(r1)) = (
        lib_live.get_event("ev_sr_close_thiet_ma"),
        lib_live.get_event("ev_sr_close_r1"),
    ) {
        let env = sim_story::events::materialize::build_env(&db, "p1", "", None, 1201, 0, 4804);
        let hp = HookGatePayload {
            hook_id: "on_secret_realm",
            secret_realm_name: &tm.gates.secret_realm_name,
            secret_realm_phase: &tm.gates.secret_realm_phase,
            secret_realm_slot: "",
            hostile_leave: None,
        };
        assert_eq!(
            eligible_weight_with_payload(&db, r1, &env, Some(&hp)),
            0.0,
            "slot-gated ev_sr_close_r1 must not leak when secret_realm_slot is empty"
        );
    }

    // P3-03: `drain_npc_queue_entries` `"hook"` allows dead `other` on `on_known_death`.
    let mut dead_o = mk_p(21, "Cố Hữu", "male", 0, false)?;
    dead_o.alive = false;
    db.upsert_person(pid(21), dead_o);
    let mut kd_tpl = EventTemplate {
        id: "ev_kd_npc".to_owned(),
        kind: "hook".to_owned(),
        weight: 100.0,
        npc_capable: true,
        choices: vec![EventChoice {
            id: "c0".to_owned(),
            label: "Mourn".to_owned(),
            on_success: ChoiceOutcome {
                text: "ok".to_owned(),
                effects: vec![EventEffect::SetFlag {
                    scope: "root".to_owned(),
                    name: "mourned_p21".to_owned(),
                    value: true,
                    ttl_seasons: None,
                }],
            },
            ..Default::default()
        }],
        ..Default::default()
    };
    kd_tpl.gates.hook = "on_known_death".to_owned();
    kd_tpl.gates.npc = NpcSpec {
        mode: "bound".to_owned(),
        ..Default::default()
    };
    let mut lib_kd = TemplateLibrary::default();
    lib_kd.hook_events.insert(kd_tpl.id.clone(), kd_tpl);
    lib_kd.register_hook("on_known_death", "ev_kd_npc");
    save_queue(
        &mut db,
        &[QueuedEvent {
            priority: 1,
            kind: "hook".to_owned(),
            root_id: "p2".to_owned(),
            hook_id: "on_known_death".to_owned(),
            npc_id: "p21".to_owned(),
            ..Default::default()
        }],
    );
    let mut eng_kd = EventEngine::new(lib_kd, EventEngineConfig::default());
    let mut kd_ctx = mk_ctx(1201, 1, 9, None);
    let _ = tick_s8_event_engine(&mut db, &mut eng_kd, &mut rng, &mut kd_ctx);
    assert!(
        db.event_store.get_flag("flag:p2|mourned_p21").is_some(),
        "drain_npc_queue_entries must allow dead other on on_known_death"
    );
    Ok(())
}
