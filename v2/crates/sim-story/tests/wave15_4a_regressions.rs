//! Wave 15 Sub-Lane `4A` regressions (`RC15-4A-P1-01..10`, `P2/P3`, contracts).

use std::path::PathBuf;

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, ItemId, OrdMap, PersonId, PlaceId, SectId, TieId};
use sim_data::{
    CastLifeEventsDef, CastLifeScenarioDef, DataVal, EventCheckDef, EventChoiceDef,
    EventMetaRecord, EventTemplateDef, FsAssetSource, GameData, MarketRecord, PersonRecord,
    ScenarioOutcomeDef,
};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::{
    cast_life::arrivals::tick_s8_cast_life_from_gd,
    cast_life::marriages::{can_pair_marry, can_pair_marry_ex, tick_s8_marriages_with_claims},
    cast_life::natal_sync::tick_s8_natal_sync,
    data_cache::{install_from_game_data, realm_budget_value, story_data},
    events::binding::{BindRequest, bind_npc_tracked, rollback_bind},
    events::conditions_custom::eval_custom_condition,
    events::convert::convert_event_template,
    events::gates::{NpcSpec, mark_template_fired, note_season_event, season_event_count},
    events::materialize::{build_env, can_pair_dao_lu_ex, materialize_event},
    events::mercy_perk::{MercyChoice, apply_mercy_action},
    events::stories::{
        ChoiceOutcome, EventCheck, EventChoice, EventEffect, EventEngineConfig, EventTemplate,
        LiveEvent, StoryStage, StoryTemplate, TemplateLibrary, choice_offers_dao_lu,
    },
    events::validator::{
        QueuedEvent, is_actor_claimed_synced, load_queue, save_queue, tick_s8_claims_prepass,
        try_claim_actor_synced,
    },
    events::{EventEngine, ResolveOutcome, resolve_choice_with_gd, tick_s8_event_engine},
    scripted::{ScriptedEventDef, apply_market_shock_val, tick_s8_scripted},
    story_facts::{StoryFacts, is_elderly_visage},
};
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

macro_rules! id_fn {
    ($($f:ident => $t:ty),* $(,)?) => {
        $(fn $f(n: u32) -> $t {
            <$t>::new(std::num::NonZeroU32::new(n).unwrap_or(std::num::NonZeroU32::MIN))
        })*
    };
}
id_fn!(pid => PersonId, sid => SectId, plid => PlaceId, iid => ItemId, eid => EventId, tid => TieId);

fn js<T: DeserializeOwned>(s: &str) -> Res<T> {
    serde_json::from_str(s).must("json")
}
fn load_gd() -> Res<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(&dir, None)).must("load assets/data")
}
fn person(db: &WorldDb, n: u32) -> Res<&PersonRecord> {
    db.people.get(pid(n)).must("person")
}
fn mk_p(n: u32, g: &str, realm: i64, pl: bool) -> Res<PersonRecord> {
    js(&format!(
        r#"{{"id":"p{n}","name":"P{n}","alive":true,"is_player":{pl},"gender":"{g}","age":24.0,"realm_index":{realm},"location_id":"l1","sect_id":"s1","vitality":1.0}}"#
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
fn add_world(db: &mut WorldDb) -> Res {
    for (n, key, reg) in [(1, "alpha", "r1"), (2, "beta", "r_none")] {
        let s = format!(r#"{{"id":"s{n}","key":"{key}","name":"{key}","status":"active"}}"#);
        let p = format!(r#"{{"id":"l{n}","region_id":"{reg}"}}"#);
        db.sects.insert_with_id(sid(n), js(&s)?);
        db.places.insert_with_id(plid(n), js(&p)?);
        let mut fields = OrdMap::new();
        fields.insert("regions".to_owned(), json!({ format!("r{n}"): true }));
        let c: Value = js(r#"{"pill":{"kind":"pill","p":1.0}}"#)?;
        fields.insert("classes".to_owned(), c);
        let id = format!("mk:s{n}");
        db.markets.insert(id.clone(), MarketRecord { id, fields });
    }
    Ok(())
}
fn add_item(db: &mut WorldDb, n: u32, owner: &str, base: &str, nm: &str) -> Res<String> {
    let id = format!("i{n}");
    let v = json!({
        "id": id, "owner_id": owner, "kind": "artifact", "qty": 1.0,
        "base": (!base.is_empty()).then_some(base), "named": (!nm.is_empty()).then_some(nm)
    });
    db.upsert_item(iid(n), serde_json::from_value(v).must("item")?);
    Ok(id)
}
fn run_eff(
    db: &mut WorldDb,
    gd: Option<&GameData>,
    who: (&str, &str, &str),
    t: &str,
    payload: &str,
    seed: u64,
) -> Res<ResolveOutcome> {
    let e = EventEffect::Custom {
        effect_type: t.to_owned(),
        payload: js(payload)?,
    };
    let on_success = ChoiceOutcome {
        text: "ok".to_owned(),
        effects: vec![e],
    };
    let ch = EventChoice {
        label: "Act".to_owned(),
        on_success,
        ..Default::default()
    };
    let npc_id = if t == "linh_thach_routed" { who.1 } else { "" }.to_owned();
    let ev = LiveEvent {
        template_id: format!("ev_{t}_{}", who.1),
        source: who.0.to_owned(),
        root_id: who.1.to_owned(),
        npc_id,
        place_id: who.2.to_owned(),
        choices: vec![ch],
        ..Default::default()
    };
    let mut rng = GodotPcg32::from_seed(seed);
    Ok(resolve_choice_with_gd(db, gd, &mut rng, &ev, 0, 1205, 4820))
}
fn pill_p(db: &WorldDb, key: &str) -> Res<f64> {
    let m = db.markets.get(key).must("market")?;
    let p = m.fields.get("classes").and_then(|c| c.get("pill"));
    p.and_then(|x| x.get("p")).and_then(Value::as_f64).must("p")
}

#[test]
fn rc15_4a_p1_01_one_sided_enmity_blocks_marriage_and_dao_lu() -> Res {
    let mut db = WorldDb::new();
    db.upsert_person(pid(1), mk_p(1, "male", 1, true)?);
    db.upsert_person(pid(2), mk_p(2, "female", 1, false)?);
    db.world.w_clock = Some(js(r#"{"year":1200,"season":0}"#)?);
    let tie = r#"{"id":"t1","a":"p1","b":"p2","soft":{"kind":"enmity","dir":{"p2":{"s":4000,"set":4800}}}}"#;
    db.upsert_tie(tid(1), js(tie)?);
    assert!(!can_pair_marry(&db, pid(1), pid(2), None));
    assert!(!can_pair_marry_ex(&db, pid(1), pid(2), None, false));
    let (r1, r2) = (person(&db, 1)?, person(&db, 2)?);
    assert!(!can_pair_dao_lu_ex(&db, r1, r2, false));
    add_item(&mut db, 900, "p1", "", "legendary_sword_x")?;
    let env = build_env(&db, "p1", "p2", None, 1200, 0, 4800);
    let en: Value = js(r#"{"value":"enmity"}"#)?;
    assert!(eval_custom_condition("tie_kind", &en, &env, &db));
    let hi: Value = js(r#"{"value":"legendary_sword_x"}"#)?;
    assert!(eval_custom_condition("has_item", &hi, &env, &db));
    let op = EventEffect::TieOp {
        op: "pin_dao_lu".to_owned(),
        other_id: None,
        strength: 0,
        holder: String::new(),
        authored: true,
        allow_vow_break: false,
    };
    let ch = EventChoice {
        on_success: ChoiceOutcome {
            text: "ok".to_owned(),
            effects: vec![op],
        },
        ..Default::default()
    };
    assert!(choice_offers_dao_lu(&ch));
    db.world.w_clock = Some(js(r#"{"year":1400,"season":0}"#)?);
    assert!(can_pair_marry(&db, pid(1), pid(2), None));
    let (r1, r2) = (person(&db, 1)?, person(&db, 2)?);
    assert!(can_pair_dao_lu_ex(&db, r1, r2, false));
    Ok(())
}

#[test]
fn rc15_4a_p1_02_market_shock_strictly_local_and_zero_hit_noop() -> Res {
    let mut db = WorldDb::new();
    add_world(&mut db)?;
    let mut p1 = mk_p(1, "male", 1, true)?;
    p1.location_id = Some("l2".to_owned());
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));

    let has_sh = |d: &WorldDb| {
        d.markets
            .get("mk:s1")
            .is_some_and(|m| m.fields.contains_key("event_shocks"))
    };
    let v0: Value = js(r#"{"good_kind":"pill","delta":0.30}"#)?;
    apply_market_shock_val(&mut db, &v0, 4820);
    assert!((pill_p(&db, "mk:s1")? - 1.0).abs() < 1e-9);
    assert!((pill_p(&db, "mk:s2")? - 1.0).abs() < 1e-9 && !has_sh(&db));
    let pl = r#"{"good_kind":"pill","delta":0.25}"#;
    let _ = run_eff(&mut db, None, ("pulse", "p1", "l2"), "market_shock", pl, 7)?;
    assert!((pill_p(&db, "mk:s1")? - 1.0).abs() < 1e-9);

    let miss: Value = js(r#"{"sect":"alpha","good_kind":"none_g","delta":0.25}"#)?;
    apply_market_shock_val(&mut db, &miss, 4820);
    assert!(!has_sh(&db));
    let wms = db.world.extras.get("w_market_shocks");
    let n = wms.and_then(|m| m.get("items")).and_then(Value::as_array);
    assert_eq!(n.map_or(0, Vec::len), 0);
    let hit: Value = js(r#"{"sect":"alpha","good_kind":"pill","delta":0.25}"#)?;
    apply_market_shock_val(&mut db, &hit, 4820);
    assert!((pill_p(&db, "mk:s1")? - 1.25).abs() < 1e-9);
    assert!((pill_p(&db, "mk:s2")? - 1.0).abs() < 1e-9);
    Ok(())
}

#[test]
fn rc15_4a_p1_03_build_piece_npc_block_set_piece_named_cap_and_diag_value() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let mut db = WorldDb::new();
    db.upsert_person(pid(1), mk_p(1, "male", 0, true)?);
    db.upsert_person(pid(2), mk_p(2, "male", 0, false)?);
    db.ledger.set_player_id_raw(Some(pid(1)));
    let (g, p1, p2) = (Some(&gd), ("pulse", "p1", "l1"), ("npc", "p2", "l1"));

    let _ = run_eff(&mut db, g, p2, "build_piece", r#"{"pool":"named"}"#, 42)?;
    assert!(db.items_by_owner("p2").is_empty());
    let sp = r#"{"pool":"set_piece","rarity_offset":2}"#;
    let _ = run_eff(&mut db, g, p1, "build_piece", sp, 43)?;
    let p1_it = db.items_by_owner("p1");
    assert_eq!(p1_it.len(), 1);
    let nm = db
        .items
        .get(p1_it[0])
        .and_then(|i| i.named.as_deref())
        .must("nm")?;
    let sets = &gd.items_sets.sets;
    assert!(
        sets.iter()
            .any(|(_, _, s)| s.pieces.iter().any(|p| p == nm))
    );

    for seed in 100..108u64 {
        let n0 = db.items_by_owner("p1").len();
        let _ = run_eff(&mut db, g, p1, "build_piece", r#"{"pool":"named"}"#, seed)?;
        let cur = db.items_by_owner("p1");
        if cur.len() > n0
            && let Some(it) = cur.last().and_then(|&id| db.items.get(id))
            && it.kind.as_deref() == Some("artifact")
        {
            assert!(it.grade.unwrap_or(0) <= 2);
        }
    }

    let exp = [40.0, 200.0, 1_200.0, 6_000.0, 30_000.0];
    let diags = &gd.crafting_diagrams.diagrams;
    for gr in 0..=4u32 {
        let Some((_, did, _)) = diags.iter().find(|(_, _, d)| d.grade == gr) else {
            continue;
        };
        let pl = format!(r#"{{"diagram_id":"{did}"}}"#);
        let _ = run_eff(&mut db, g, p1, "diagram_manual", &pl, 50 + u64::from(gr))?;
        let id = *db.items_by_owner("p1").last().must("diag")?;
        let v = db.items.get(id).and_then(|i| i.value).unwrap_or(0.0);
        assert!((v - exp[gr as usize]).abs() < 1e-6);
    }
    let kn = diags
        .iter()
        .map(|(_, id, _)| json!({"id":id,"level":1}))
        .collect();
    db.people.get_mut(pid(1)).must("p1")?.known_diagrams = kn;
    let out = run_eff(&mut db, g, p1, "diagram_manual", "{}", 60)?;
    assert!(out.lines.iter().any(|l| l == "diagram_manual:empty"));

    let mut eb = sim_data::EventsBudgetsDef::default();
    let mut r0 = OrdMap::new();
    r0.insert("linh_thach_max".to_owned(), DataVal::Float(0.0));
    eb.per_realm.insert("luyen_khi".to_owned(), r0);
    assert_eq!(realm_budget_value(&eb, 0, "linh_thach_max"), 0.0);
    let mut aux = GameData::empty();
    aux.events_budgets
        .config
        .insert("aux_m".to_owned(), DataVal::Int(1));
    install_from_game_data(&aux);
    assert!(story_data().events_budgets.config.contains_key("aux_m"));
    install_from_game_data(&gd);
    Ok(())
}

#[test]
fn rc15_4a_p1_04_evade_hide_flee_classification_and_dao_do_stealth_mods() -> Res {
    let gd = load_gd()?;
    install_from_game_data(&gd);
    let cls = |label: &str, flags: &[(&str, bool)]| {
        let mut extra = OrdMap::new();
        for &(k, v) in flags {
            extra.insert(k.to_owned(), DataVal::Bool(v));
        }
        let check = EventCheckDef {
            check_type: "stat".to_owned(),
            stat: "can_cot".to_owned(),
            difficulty: Some(90.0),
            extra,
        };
        let ch = EventChoiceDef {
            label: label.to_owned(),
            check,
            ..Default::default()
        };
        let def = EventTemplateDef {
            id: "cls".to_owned(),
            choices: vec![ch],
            ..Default::default()
        };
        convert_event_template(&def, "events_templates").choices[0]
            .check
            .clone()
    };
    let is_k = |c: EventCheck, w: &str| matches!(c, EventCheck::Stat { evade: true, evade_kind, .. } if evade_kind == w);
    assert!(is_k(cls("Act", &[("evade", true), ("hide", true)]), "hide"));
    assert!(is_k(
        cls("Bỏ chạy khỏi nơi này", &[("evade", true)]),
        "flee"
    ));
    assert!(is_k(cls("Lặng lẽ lui đi", &[("evade", true)]), "hide"));

    let nodes: Vec<u32> = gd
        .dao_do_map
        .nodes
        .iter()
        .filter(|n| n.mods.iter().any(|m| m.stat == "stealth" && m.value > 0.0))
        .take(30)
        .map(|n| n.id)
        .collect();
    assert!(!nodes.is_empty());
    let mut db = WorldDb::new();
    let mut p1 = mk_p(1, "male", 2, true)?;
    let lc5 = r#"{"elements":{"kim":100.0,"moc":100.0,"thuy":100.0,"hoa":100.0,"tho":100.0},"variants":{},"road":{}}"#;
    p1.linh_can = Some(js(lc5)?);
    p1.thien_phu = Some(js(r#"{"can_cot":50.0,"khi_van":50.0}"#)?);
    let mut p2 = p1.clone();
    (p2.id, p2.tree_nodes) = ("p2".to_owned(), nodes);
    db.upsert_person(pid(1), p1);
    db.upsert_person(pid(2), p2);
    let rate = |db: &mut WorldDb, root: &str| {
        let check = EventCheck::Stat {
            stat: "can_cot".to_owned(),
            difficulty: 90.0,
            evade: true,
            evade_kind: "flee".to_owned(),
        };
        let ch = EventChoice {
            label: "Bỏ chạy".to_owned(),
            check,
            ..Default::default()
        };
        let ev = LiveEvent {
            template_id: "fl".to_owned(),
            root_id: root.to_owned(),
            choices: vec![ch],
            ..Default::default()
        };
        let mut rng = GodotPcg32::from_seed(999);
        let ok =
            |_: &usize| resolve_choice_with_gd(db, Some(&gd), &mut rng, &ev, 0, 1205, 4820).success;
        (0..400).filter(ok).count() as f64 / 400.0
    };
    assert!(rate(&mut db, "p2") > rate(&mut db, "p1") + 0.10);
    Ok(())
}

#[test]
fn rc15_4a_p1_05_season_counts_no_scoped_shadow_and_npc_isolation() -> Res {
    let mut db = WorldDb::new();
    db.upsert_person(pid(1), mk_p(1, "male", 1, true)?);
    db.upsert_person(pid(2), mk_p(2, "female", 1, false)?);
    db.ledger.set_player_id_raw(Some(pid(1)));
    let mut fields = OrdMap::new();
    fields.insert("season_counts".to_owned(), js(r#"{"p1|10":1}"#)?);
    let rec = EventMetaRecord {
        id: "pacing".to_owned(),
        fields,
    };
    db.event_store.meta.insert("pacing".to_owned(), rec);
    note_season_event(&mut db, "p1", 10);
    note_season_event(&mut db, "p1", 10);
    assert_eq!(season_event_count(&db, "p1", 10), 3);
    note_season_event(&mut db, "p2", 20);
    assert_eq!(season_event_count(&db, "p1", 20), 0);
    let tpl0 = EventTemplate {
        id: "ev_cd0".to_owned(),
        ..Default::default()
    };
    mark_template_fired(&mut db, &tpl0, "p1", 20);
    let pac = db.event_store.meta.get("pacing").must("pacing")?;
    let lf = pac
        .fields
        .get("last_fired")
        .and_then(|v| v.get("p1|ev_cd0"));
    assert_eq!(lf.and_then(Value::as_i64), Some(20));
    Ok(())
}

#[test]
fn rc15_4a_p1_06_npc_queue_drain_transactional_scope_guard_and_observer_preserve() -> Res {
    let mut db = WorldDb::new();
    db.upsert_person(pid(2), mk_p(2, "male", 1, false)?);
    let mut dead = mk_p(3, "female", 1, false)?;
    dead.alive = false;
    db.upsert_person(pid(3), dead);
    db.ledger.seed_balance(&Holder::Npc(pid(2)), 0.0);

    let mut lib = TemplateLibrary::default();
    let ch_exp = EventChoice {
        label: "Exp".to_owned(),
        locked: true,
        stone_cost: 999.0,
        ..Default::default()
    };
    let e_st = vec![EventEffect::StartStory {
        story_id: "st_pl".to_owned(),
    }];
    let ch_ok = EventChoice {
        label: "Go".to_owned(),
        on_success: ChoiceOutcome {
            text: "ok".to_owned(),
            effects: e_st,
        },
        ..Default::default()
    };
    for (id, ch) in [("ev_unaff", ch_exp), ("ev_ok", ch_ok)] {
        lib.insert_event(EventTemplate {
            id: id.to_owned(),
            npc_capable: true,
            choices: vec![ch],
            ..Default::default()
        });
    }
    for (id, npc, req, ev) in [
        ("st_lk", true, vec![], "ev_unaff"),
        ("st_ds", true, vec!["other".to_owned()], "ev_ok"),
        ("st_pl", false, vec![], "ev_ok"),
    ] {
        let stg = StoryStage {
            id: "s0".to_owned(),
            event_id: ev.to_owned(),
            ..Default::default()
        };
        lib.insert_story(StoryTemplate {
            id: id.to_owned(),
            npc_capable: npc,
            required_living_scopes: req,
            stages: vec![stg],
            ..Default::default()
        });
    }
    let a1 = r#"{"id":"a1","story_id":"st_lk","root_id":"p2","status":"active","stage":"s0"}"#;
    let a2 = r#"{"id":"a2","story_id":"st_ds","root_id":"p2","status":"active","stage":"s0","scopes":{"other":"p3"}}"#;
    let u1 =
        r#"{"id":"u1","event_id":"ev_unaff","root_id":"p2","due_season":4820,"wait_seasons":4}"#;
    db.event_store.stories.insert("a1".to_owned(), js(a1)?);
    db.event_store.stories.insert("a2".to_owned(), js(a2)?);
    db.event_store.set_followup(js(u1)?);
    let q = |priority, kind: &str, root: &str, si: &str, fu: &str, ev: &str| QueuedEvent {
        priority,
        kind: kind.to_owned(),
        root_id: root.to_owned(),
        story_instance_id: si.to_owned(),
        followup_id: fu.to_owned(),
        event_id: ev.to_owned(),
        scheduled_at: 4820,
        year: 1205,
        ..Default::default()
    };
    save_queue(
        &mut db,
        &[
            q(0, "story", "p2", "a1", "", "ev_unaff"),
            q(0, "story", "p2", "a2", "", "ev_ok"),
            q(0, "followup", "p2", "", "u1", "ev_unaff"),
            q(1, "pulse", "", "", "", "ev_ok"),
        ],
    );

    let mut eng = EventEngine::new(lib, EventEngineConfig::default());
    let mut rng = GodotPcg32::from_seed(11);
    let mut ctx = mk_ctx(1205, 0, 11, None);
    let _ = tick_s8_event_engine(&mut db, &mut eng, &mut rng, &mut ctx);
    let st = &db.event_store.stories;
    assert!(st.get("a1").must("a1")?.stage_fired.is_empty());
    assert!(st.get("a2").must("a2")?.stage_fired.is_empty());
    assert!(db.event_store.followups.contains_key("u1"));
    assert!(load_queue(&db).iter().any(|x| x.root_id.is_empty()));

    let tpl = eng.templates.get_event("ev_ok").must("ev_ok")?;
    let npc_ev = materialize_event(&db, tpl, "p2", "", "", "npc", "");
    let _ = eng.resolve_event(&mut db, &mut rng, &npc_ev, 0, &ctx);
    let st2 = &db.event_store.stories;
    assert!(!st2.values().any(|s| s.story_id == "st_pl"));
    Ok(())
}

#[test]
fn rc15_4a_p1_07_dead_npc_mercy_rejected_and_charge_routes_to_pool() -> Res {
    let mut db = WorldDb::new();
    add_world(&mut db)?;
    db.sects.get_mut(sid(2)).must("s2")?.status = Some("fallen".to_owned());
    db.upsert_person(pid(1), mk_p(1, "male", 1, true)?);
    let mut dead = mk_p(2, "male", 1, false)?;
    dead.alive = false;
    db.upsert_person(pid(2), dead);
    db.ledger.set_player_id_raw(Some(pid(1)));
    let pool = Holder::Pool(MarketKey("s1".to_owned()));
    db.ledger.seed_balance(&Holder::Player, 300.0);
    db.ledger.seed_balance(&pool, 500.0);
    db.ledger.begin_season(&[pid(1), pid(2)], &[sid(1), sid(2)]);

    let offer = MercyChoice {
        reason: "duel".to_owned(),
        cost_stones: 50.0,
        root_id: "p1".to_owned(),
        npc_id: "p2".to_owned(),
    };
    for act in ["spare", "rob", "execute"] {
        let (out, _) = apply_mercy_action(&mut db, &offer, act, 1205, 0, 4820);
        assert!(!out.ok && out.reason == "target_dead" && out.paid == 0.0);
    }
    assert_eq!(person(&db, 1)?.tam_ma, 0.0);
    assert!((db.ledger.balance(&Holder::Player) - 300.0).abs() < 1e-9);

    let p1 = ("pulse", "p1", "l1");
    let r1 = run_eff(
        &mut db,
        None,
        p1,
        "linh_thach_routed",
        r#"{"amount":-40.0,"sect":"beta"}"#,
        5,
    )?;
    let r2 = run_eff(
        &mut db,
        None,
        p1,
        "linh_thach_routed",
        r#"{"amount":-30.0,"source":"other_purse"}"#,
        6,
    )?;
    assert!(r1.ok && r2.ok);
    assert!((db.ledger.balance(&Holder::Player) - 230.0).abs() < 1e-9);
    // Under RC16-4A-P1-06 (oracle `money_ledger.gd:446-456`), charges to fallen sects or dead
    // `"other_purse"` burn cleanly without crediting an unrelated market pool or dead holder.
    assert!((db.ledger.balance(&pool) - 500.0).abs() < 1e-9);
    assert!((db.ledger.balance(&Holder::Npc(pid(2)))).abs() < 1e-9);
    assert!(db.ledger_gap().abs() < 1e-5);
    Ok(())
}

#[test]
fn rc15_4a_p1_08_natal_sync_cap2_cap3_legacy_seasons_and_clear() -> Res {
    let mut db = WorldDb::new();
    let cfg = sim_rules::items::EquipConfig::from_game_data(&story_data().facts.rules);
    let base_ex = cfg.extra_slots_by_realm.get(2).copied().unwrap_or(4);
    let add_pair = |db: &mut WorldDb, b: u32, own: &str| -> Res<(Value, OrdMap<String, String>)> {
        let s = format!(
            r#"{{"id":"i{b}","owner_id":"{own}","kind":"artifact","base":"phi_kiem","qty":1.0,"tags":["weapon"]}}"#
        );
        let mut w: sim_data::ItemRecord = js(&s)?;
        w.affixes =
            Some(json!([{"stat":"artifact_slots","value":-f64::from((base_ex + 1) as i32)}]));
        db.upsert_item(iid(b), w);
        let h = add_item(db, b + 1, own, "ho_lo", "")?;
        let mut sl = OrdMap::new();
        sl.insert(format!("i{b}"), "weapon".to_owned());
        sl.insert(h.clone(), "extra".to_owned());
        Ok((json!([format!("i{b}"), h]), sl))
    };
    let (eq10, sl10) = add_pair(&mut db, 100, "p10")?;
    let mut p10 = mk_p(10, "male", 2, false)?;
    (p10.capabilities, p10.equipped, p10.equip_slots) =
        (Some(json!([2, 3])), Some(eq10), Some(sl10));
    (p10.natal_item_id, p10.natal_paused, p10.natal_anchor_season) =
        (Some("i101".to_owned()), Some(false), Some(4800));
    db.upsert_person(pid(10), p10);
    add_item(&mut db, 200, "p11", "phi_kiem", "")?;
    let mut p11 = mk_p(11, "female", 2, false)?;
    (p11.equipped, p11.equip_slots) = (Some(json!([])), Some(js(r#"{"i200":"weapon"}"#)?));
    (p11.natal_item_id, p11.natal_seasons) = (Some("i200".to_owned()), Some(15.0));
    db.upsert_person(pid(11), p11);
    let (eq12, sl12) = add_pair(&mut db, 300, "p12")?;
    let mut p12 = mk_p(12, "male", 2, false)?;
    (p12.equipped, p12.equip_slots) = (Some(eq12), Some(sl12));
    (p12.natal_item_id, p12.natal_paused) = (Some("i301".to_owned()), Some(false));
    (
        p12.natal_anchor_season,
        p12.natal_base_seasons,
        p12.natal_seasons,
    ) = (Some(-1), Some(0), Some(12.0));
    db.upsert_person(pid(12), p12);

    let ev_s = r#"{"id":"e1","event_type":"cast_life","people":["p10","p11","p12"]}"#;
    db.events.insert_with_id(eid(1), js(ev_s)?);
    let _ = tick_s8_natal_sync(&mut db, &[eid(1)], &mk_ctx(1205, 0, 1, None));
    assert_ne!(person(&db, 10)?.natal_paused, Some(true));
    assert!(person(&db, 11)?.natal_item_id.is_none());
    assert!(person(&db, 11)?.natal_seasons.is_none());
    let r12 = person(&db, 12)?;
    assert_eq!(
        (r12.natal_paused, r12.natal_base_seasons),
        (Some(true), Some(12))
    );
    Ok(())
}

#[test]
fn rc15_4a_p1_09_actor_claims_full_reconcile_dead_expired_and_legacy_ref() -> Res {
    let mut db = WorldDb::new();
    db.upsert_person(pid(1), mk_p(1, "male", 1, true)?);
    let mut dead = mk_p(2, "male", 1, false)?;
    dead.alive = false;
    db.upsert_person(pid(2), dead);
    for (n, g) in [(3, "female"), (4, "male"), (5, "female"), (6, "male")] {
        db.upsert_person(pid(n), mk_p(n, g, 1, false)?);
    }
    let mut arcs = OrdMap::new();
    let ac = r#"{"p3":{"owner":"scripted","ref":"legacy_ref_3","until_season":4830},"p4":{"owner":"cast_life","ref_id":"cl:sc1","until_season":4830},"p6":{"owner":"arc","ref_id":"arc_orphan_gone","until_season":4830}}"#;
    arcs.insert("actor_claims".to_owned(), js(ac)?);
    db.world.w_npc_arcs = Some(arcs);

    let mut claims = ActorClaims::default();
    assert!(claims.try_claim(pid(1), "s1", 4830));
    assert!(claims.try_claim(pid(2), "s2", 4830));
    assert!(claims.try_claim(pid(5), "s5", 4830));
    let _ = tick_s8_claims_prepass(&mut db, &mut claims, &mk_ctx(1205, 0, 1, Some(pid(1))));
    for bad in [1, 2, 5, 6] {
        assert!(!claims.is_claimed_at(pid(bad), None, 4820));
    }
    assert_eq!(claims.owner_of_at(pid(3), 4820), Some("legacy_ref_3"));
    assert!(claims.is_claimed_at(pid(4), None, 4820));

    assert!(claims.try_claim(pid(5), "temp", 4819));
    assert!(!is_actor_claimed_synced(&db, &claims, pid(5), None, 4820));
    let bads = [
        (2, "scripted", "ok", 4830),
        (1, "scripted", "ok", 4830),
        (5, "bogus", "ok", 4830),
        (5, "scripted", " ", 4830),
        (5, "scripted", "ok", 4819),
    ];
    for (p, o, r, u) in bads {
        let ok = try_claim_actor_synced(&mut db, &mut claims, pid(p), o, r, u, 4820);
        assert!(!ok);
    }
    assert!(claims.try_claim_at(pid(5), "mem", 4830, 4820));
    let mut mctx = mk_ctx(1205, 0, 9, Some(pid(1)));
    let mut mrng = GodotPcg32::from_seed(9);
    let mres = tick_s8_marriages_with_claims(&mut db, &mut mrng, Some(&claims), &mut mctx);
    assert!(!mres.pairs.iter().any(|&(a, b)| a == pid(5) || b == pid(5)));
    Ok(())
}

#[test]
fn rc15_4a_p1_10_avatar_walks_unlocks_fifth_dao_and_avatar_glimpse_slot() -> Res {
    let gd = load_gd()?;
    let facts = StoryFacts::from_game_data(&gd);
    let pt_def = gd.dao_ways.get_by_key("phan_than").must("pt")?;
    let pt_g = sim_rules::dao::way::WayGraph::from_def(pt_def);
    let nid = (0..pt_g.nodes.len() as u32)
        .find(|&i| pt_g.effect_of(i) == Some("The Avatar Walks"))
        .must("avatar")?;
    let mut p = mk_p(1, "male", 4, true)?;
    let lc = r#"{"elements":{"kim":100.0,"moc":100.0,"thuy":100.0,"hoa":100.0,"tho":100.0},"variants":{},"road":{}}"#;
    p.linh_can = Some(js(lc)?);
    p.ways_unlocked = Some(json!(["phan_than", "kiem", "hoa", "thuy"]));
    p.way_nodes_open = Some(json!({ "phan_than": [nid] }));
    p.way_glimpses_used = Some(json!({ "4": true }));
    assert!(facts.has_avatar_fifth_dao(&p) && facts.max_ways(&p) == 5);
    assert_eq!(facts.glimpse_slot(&p).as_deref(), Some("avatar"));
    assert!(facts.can_glimpse_way(&p, "", ""));
    let mut old = mk_p(20, "male", 2, false)?;
    old.cast_key = Some("mac_quy_khu".to_owned());
    assert!(is_elderly_visage(&facts, &old));
    let def = StoryFacts::default();
    assert_eq!(def.realm_index_of(&json!("qi_refining")), Some(0));
    Ok(())
}

#[test]
fn rc15_4a_p2_scripted_pact_fallback_rollback_bind_and_cast_defaults() -> Res {
    let mut db = WorldDb::new();
    add_world(&mut db)?;
    let mut dead_a = mk_p(1, "male", 2, false)?;
    (dead_a.alive, dead_a.cast_key) = (false, Some("ck_da".to_owned()));
    let mut live_b = mk_p(2, "female", 2, false)?;
    (live_b.cast_key, live_b.sect_id) = (Some("ck_lb".to_owned()), Some("s2".to_owned()));
    db.upsert_person(pid(1), dead_a);
    db.upsert_person(pid(2), live_b);
    let sd_j = r#"{"id":"swe_rm_fb","year":1205,"season":0,"required_cast":[],"branches":[{"branch_id":"main","text":"","sect_treasury_delta":0.0,"sect_loyalty_delta":0.0,"set_world_flags":["normal_wed"],"mutations":{"royal_marriage":{"spouse_a":"ck_da","spouse_b":"ck_lb","set_pact":true},"vassal_loyalty":{"vassal":"beta","delta":12.0}},"pact_fallback":{"set_world_flags":["pact_only"]}}]}"#;
    let sdef: ScriptedEventDef = js(sd_j)?;
    let (mut rng, mut claims, mut ctx) = (
        GodotPcg32::from_seed(3),
        ActorClaims::default(),
        mk_ctx(1205, 0, 3, None),
    );
    let sr = tick_s8_scripted(&mut db, &[sdef], &mut rng, &mut claims, &mut ctx);
    assert_eq!(sr.fired, vec!["swe_rm_fb"]);
    let loy = db.sects.get(sid(2)).must("s2")?.loyalty.must("loy")?;
    assert!((loy - 72.0).abs() < 1e-9);
    assert!(db.event_store.get_flag("flag:world|pact_only").is_some());
    assert!(db.event_store.get_flag("flag:world|normal_wed").is_none());
    db.people.get_mut(pid(2)).must("p2")?.cast_key = None;
    let mut mover = mk_p(4, "male", 1, false)?;
    (mover.location_id, mover.met_player) = (Some("l2".to_owned()), Some(true));
    mover.agent = Some(js(r#"{"travel":{"dst":"l1"}}"#)?);
    db.upsert_person(pid(4), mover);
    db.upsert_person(pid(5), mk_p(5, "female", 1, true)?);
    let spec = NpcSpec {
        mode: "known".to_owned(),
        ..Default::default()
    };
    let req = BindRequest {
        root_id: "p5",
        bound_npc: "",
        allow_dead: false,
        year: 1205,
    };
    let bound = bind_npc_tracked(&mut db, &spec, req, &mut rng).must("bound")?;
    assert_eq!(bound.npc_id, "p4");
    assert_eq!(person(&db, 4)?.location_id.as_deref(), Some("l1"));
    rollback_bind(&mut db, &bound);
    let p4 = person(&db, 4)?;
    assert_eq!(p4.location_id.as_deref(), Some("l2"));
    assert!(p4.agent.as_ref().and_then(|a| a.get("travel")).is_some());
    db.people.get_mut(pid(2)).must("p2")?.cast_key = Some("ck_lb".to_owned());
    let mut sc_gd = GameData::empty();
    let mut cl = CastLifeEventsDef {
        max_scenarios_per_season: 4,
        featured_cast: vec!["ck_lb".to_owned()],
        ..Default::default()
    };
    let oc = ScenarioOutcomeDef {
        id: "ok".to_owned(),
        weight: 1.0,
        headline_en: "w".to_owned(),
        ..Default::default()
    };
    let sc = CastLifeScenarioDef {
        id: "sc_w".to_owned(),
        season: 3,
        actors: vec![DataVal::Map(Box::new(OrdMap::new()))],
        outcomes: vec![oc],
        ..Default::default()
    };
    cl.scenarios.intern("sc_w".to_owned(), sc);
    sc_gd.cast_life_events = cl;
    let (mut c0, mut c3) = (mk_ctx(1205, 0, 7, None), mk_ctx(1205, 3, 7, None));
    let r0 = tick_s8_cast_life_from_gd(&mut db, &sc_gd, &mut claims, &mut c0);
    let r3 = tick_s8_cast_life_from_gd(&mut db, &sc_gd, &mut claims, &mut c3);
    assert!(r0.event_ids.is_empty() && r3.event_ids.len() == 1);
    Ok(())
}
