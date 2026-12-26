//! Wave 15 M15: v1->v2 special-branch, EventEngine, story stages, scripted Dao & trials (7 suites).

use serde_json::{Value, json};
use sim_core::{EventId, GodotPcg32, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::{self as sd, GameData, ItemRecord, PersonRecord};
use sim_rules::dao as rdao;
use sim_rules::text::{DialogueExtras, DialogueOverlays};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::events::stories::{
    self as st, EventChoice, EventEffect, LiveEvent, TemplateLibrary,
};
use sim_story::events::{self as ev, EventEngine, EventEngineConfig, conditions::Condition};
use sim_story::{interaction::dialogue_voice as dv, scripted::apply_market_shock_val, story_facts};
use sim_world::{build_gen as bg, economy as econ, tick_ctx::TickCtx};
use std::{collections::BTreeSet, num::NonZeroU32, path::PathBuf, sync::OnceLock};

type Res<T = ()> = Result<T, String>;
type Sc = OrdMap<String, String>;
trait Must<T> {
    fn must(self, m: &str) -> Res<T>;
}
impl<T> Must<T> for Option<T> {
    fn must(self, m: &str) -> Res<T> {
        self.ok_or_else(|| m.to_owned())
    }
}
impl<T, E: std::fmt::Display> Must<T> for Result<T, E> {
    fn must(self, m: &str) -> Res<T> {
        self.map_err(|e| format!("{m}: {e}"))
    }
}
fn nz(n: u32) -> NonZeroU32 {
    NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN)
}
fn pid(n: u32) -> PersonId {
    PersonId::new(nz(n))
}
fn sid(n: u32) -> SectId {
    SectId::new(nz(n))
}
fn shared() -> Res<&'static (GameData, TemplateLibrary, DialogueOverlays)> {
    static S: OnceLock<Res<(GameData, TemplateLibrary, DialogueOverlays)>> = OnceLock::new();
    let r = S.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let src = sd::FsAssetSource::new(dir, None);
        let gd = GameData::load(&src).must("load")?;
        sim_story::data_cache::install_from_game_data(&gd);
        let lib = TemplateLibrary::from_game_data(&gd);
        let ov = DialogueOverlays::load(&src, &mut sd::L10nOverlayLoader::new()).must("ov")?;
        Ok((gd, lib, ov))
    });
    r.as_ref().map_err(Clone::clone)
}
fn j(s: &str) -> Value {
    serde_json::from_str(s).unwrap_or(Value::Null)
}
fn fj<T: serde::de::DeserializeOwned>(s: &str) -> Res<T> {
    serde_json::from_str(s).must("json")
}
fn cc(ty: &str, js: &str) -> Condition {
    let (cond_type, payload) = (ty.into(), j(js));
    Condition::Custom { cond_type, payload }
}
fn fx(ty: &str, js: &str) -> EventEffect {
    EventEffect::Custom {
        effect_type: ty.into(),
        payload: j(js),
    }
}
fn set_fl(sc: &str, n: &str) -> EventEffect {
    EventEffect::SetFlag {
        scope: sc.into(),
        name: n.into(),
        value: true,
        ttl_seasons: None,
    }
}
fn ctx(year: i32, season: u32, seed: u64) -> TickCtx {
    TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id: Some(pid(1)),
        observer_only: false,
        news: vec![],
    }
}
fn add_fl(db: &mut WorldDb, sc: &str, n: &str) {
    let mut r = sd::EventFlagRecord::default();
    (r.id, r.kind, r.scope_id) = (format!("flag:{sc}|{n}"), "flag".into(), sc.into());
    (r.name, r.value, r.expires_season) = (n.into(), Value::Bool(true), Some(-1));
    db.event_store.set_flag(r);
}
fn add_fu(db: &mut WorldDb, id: &str, ev_id: &str, root: &str, due: i64) {
    let mut r = sd::EventFollowupRecord::default();
    (r.id, r.event_id, r.root_id) = (id.into(), ev_id.into(), root.into());
    (r.scheduled_at, r.due_season, r.wait_seasons) = (due - 1, due, 4);
    db.event_store.set_followup(r);
}
fn ch(lbl: &str, effects: Vec<EventEffect>) -> EventChoice {
    let mut c = EventChoice::default();
    (c.label, c.on_success.effects) = (lbl.into(), effects);
    c
}
fn tpl(id: &str, kind: &str, w: f64, choices: Vec<EventChoice>) -> st::EventTemplate {
    let mut t = st::EventTemplate::default();
    (t.id, t.kind, t.title, t.weight, t.choices) = (id.into(), kind.into(), id.into(), w, choices);
    t
}
fn tpl1(id: &str, kind: &str, w: f64, fxs: Vec<EventEffect>) -> st::EventTemplate {
    tpl(id, kind, w, vec![ch("A", fxs)])
}
fn live1(id: &str, root: &str, fxs: Vec<EventEffect>) -> LiveEvent {
    let mut lv = LiveEvent::default();
    (lv.template_id, lv.root_id) = (id.into(), root.into());
    (lv.place_id, lv.choices) = ("l1".into(), vec![ch("Go", fxs)]);
    lv
}
fn stg(id: &str, ev_id: &str, end: &str) -> st::StoryStage {
    let mut s = st::StoryStage::default();
    (s.id, s.event_id, s.end_status) = (id.into(), ev_id.into(), end.into());
    s
}
fn eng_of(lib: TemplateLibrary) -> EventEngine {
    EventEngine::new(lib, EventEngineConfig::default())
}
fn hk_e(d: &mut WorldDb, e: &mut EventEngine, h: &str, c: &TickCtx) -> Option<LiveEvent> {
    ev::pulse::raise_hook_with_engine(d, e, h, "p1", "", c)
}
fn st0(e: &mut EventEngine, d: &mut WorldDb, i: &str, a: i64, sc: &Sc) -> st::StoryStartResult {
    let r = st::StartStoryRequest {
        story_id: i,
        root_id: "p1",
        scopes: sc,
        is_quest: false,
        year: (a / 4) as i32,
        season: (a % 4) as u32,
        abs_season: a,
    };
    e.start_story(d, &r)
}
fn drain(e: &mut EventEngine, db: &mut WorldDb, y: i32, s: u32) -> Option<LiveEvent> {
    e.drain_queue(db, "p1", y, s, i64::from(y) * 4 + i64::from(s))
}
fn mat(db: &WorldDb, t: &st::EventTemplate, o: &str, k: &str, h: &str) -> LiveEvent {
    ev::materialize::materialize_event(db, t, "p1", o, "", k, h)
}
fn r_ch(db: &mut WorldDb, l: &LiveEvent, i: usize, seed: u64) -> ev::resolver::ResolveOutcome {
    ev::resolve_choice(db, &mut GodotPcg32::from_seed(seed), l, i, 1201, 0, 4804)
}
fn r_gd(d: &mut WorldDb, l: &LiveEvent, i: usize, s: u64) -> Res<ev::resolver::ResolveOutcome> {
    let (gd, mut r) = (Some(&shared()?.0), GodotPcg32::from_seed(s));
    Ok(ev::resolve_choice_with_gd(d, gd, &mut r, l, i, 1205, 4820))
}
fn ev_c(db: &WorldDb, r: &str, o: &str, ty: &str, js: &str) -> bool {
    let env = ev::materialize::build_env(db, r, o, None, 1202, 0, 4808);
    ev::conditions::evaluate_condition(&cc(ty, js), &env, db)
}
fn p(db: &WorldDb, n: u32) -> Res<&PersonRecord> {
    db.people.get(pid(n)).must("p")
}
fn pm(db: &mut WorldDb, n: u32) -> Res<&mut PersonRecord> {
    db.people.get_mut(pid(n)).must("p")
}
fn own_items<'a>(db: &'a WorldDb, w: &str) -> Vec<&'a ItemRecord> {
    let ids = db.items_by_owner(w);
    ids.iter().filter_map(|&i| db.items.get(i)).collect()
}
fn fl_has(db: &WorldDb, k: &str) -> bool {
    db.event_store.get_flag(k).is_some()
}
fn st_of<'a>(db: &'a WorldDb, id: &str) -> Res<(&'a str, &'a str)> {
    let s = db.event_store.stories.get(id).must("st")?;
    Ok((s.story_id.as_str(), s.status.as_str()))
}
fn person(n: u32, name: &str, realm: i64, ex: &str) -> Res<PersonRecord> {
    let id = pid(n);
    let b = r#""alive":true,"level":1,"level_peak":1,"age":22,"vitality":1,"location_id":"l1","thien_phu":{"ngo_tinh":55,"can_cot":55,"than_hon":55,"khi_van":55,"dao_tam":55,"mi_luc":55,"nghi_luc":55},"linh_can":{"elements":{"hoa":60},"variants":{},"road":{}}"#;
    let s = format!(r#"{{"id":"{id}","name":"{name}","realm_index":{realm},{b}{ex}}}"#);
    fj(&s)
}
fn mini_world(realm: i64) -> Res<WorldDb> {
    let _ = shared()?;
    let mut db = WorldDb::new();
    let pf = r#""kind":"peak","danger":2,"density":1"#;
    let sf = r#""kind":"great","status":"active","alignment":"chinh","loyalty":60"#;
    let mf = r#""classes":{"herb":{"kind":"herb","p":1},"ore":{"kind":"ore","p":1}}"#;
    for n in 1..=3u32 {
        let r = format!(r#"{{"id":"r{n}","name":"Châu {n}","continent_id":{n}}}"#);
        db.regions.insert_with_id(RegionId::new(nz(n)), fj(&r)?);
        let sc = ["", r#","sect_id":"s1""#, r#","sect_id":"s2""#, ""][n as usize];
        let pl = format!(r#"{{"id":"l{n}","continent_id":{n},"region_id":"r{n}",{pf}{sc}}}"#);
        db.places.insert_with_id(PlaceId::new(nz(n)), fj(&pl)?);
    }
    for (n, k, nm) in [(1u32, "thuy_vi", "Thúy Vi"), (2, "bang_tam", "Băng Tâm")] {
        let s = format!(r#"{{"id":"s{n}","key":"{k}","name":"{nm}",{sf},"region_id":"r{n}"}}"#);
        db.sects.insert_with_id(sid(n), fj(&s)?);
        let m = format!(r#"{{"id":"mk:s{n}","fields":{{"regions":{{"r{n}":true}},{mf}}}}}"#);
        db.markets.insert(format!("mk:s{n}"), fj(&m)?);
        db.ledger.seed_balance(&Holder::Sect(sid(n)), 5000.0);
        let mk = Holder::Pool(MarketKey(format!("s{n}")));
        db.ledger.seed_balance(&mk, 1000.0);
    }
    let x1 = r#","gender":"male","is_player":true,"origin":"tong_mon","sect_id":"s1","sect_rank":"ngoai_mon","tree_points":10"#;
    let x2 = r#","gender":"female","sect_id":"s1","cast_key":"ck_anchor","attitude":10"#;
    db.upsert_person(pid(1), person(1, "Lâm Phong", realm, x1)?);
    db.upsert_person(pid(2), person(2, "Tô Thanh Tuyền", 2, x2)?);
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 200.0);
    db.ledger.seed_balance(&Holder::Npc(pid(2)), 100.0);
    db.ledger.begin_season(&[pid(1), pid(2)], &[sid(1), sid(2)]);
    Ok(db)
}

#[test]
fn m15_special_branch_visible_when_locked_and_npc_skip() -> Res {
    let mut db = mini_world(0)?;
    let (hvi, hen) = ("Cần Đạo: Hỏa Đạo", "Requires Way: Fire Dao");
    let mut c1 = ch("Viêm", vec![EventEffect::TuViDelta { amount: 25.0 }]);
    c1.show_conditions = cc("player_has_way", r#"{"way_id":"hoa"}"#);
    (c1.lock_hint_vi, c1.lock_hint_en) = (hvi.into(), hen.into());
    let cs = vec![ch("Mua", vec![]), c1, ch("Rời", vec![])];
    let mut t = tpl("ev_vwl", "pulse", 10.0, cs);
    let ev_h = mat(&db, &t, "p2", "pulse", "");
    assert!(ev_h.choices.len() == 2 && ev_h.choices.iter().all(|c| !c.locked));
    t.choices.pop();
    (t.choices[0].stone_cost, t.choices[1].visible_when_locked) = (50.0, true);
    db.ledger.seed_balance(&Holder::Player, 20.0);
    let ev_s = mat(&db, &t, "p2", "pulse", "");
    assert!(ev_s.choices.len() == 3 && ev_s.choices[1].visible_when_locked);
    assert!(ev_s.choices[1].locked && !ev_s.choices[2].locked && ev_s.choices[2].stone_cost == 0.0);
    assert!(ev_s.choices[1].lock_hint_vi == hvi && ev_s.choices[1].lock_hint_en == hen);
    let lib = &shared()?.1;
    let mut n_vwl = 0usize;
    for m in [&lib.events, &lib.hook_events, &lib.pulse_events] {
        for c in m.values().flat_map(|e| &e.choices) {
            if c.visible_when_locked {
                n_vwl += 1;
                let (vi, en) = (c.lock_hint_vi.trim(), c.lock_hint_en.trim());
                let ok = vi.is_empty() == en.is_empty() && vi.chars().count() <= 120;
                assert!(!matches!(c.show_conditions, Condition::Always) && ok);
                assert!(en.chars().count() <= 120);
            }
        }
    }
    assert!(n_vwl >= 600, "shipped vwl={n_vwl}");
    t.choices[0].stone_cost = 0.0;
    let ev_l = mat(&db, &t, "p2", "pulse", "");
    let (tv0, evs0) = (p(&db, 1)?.tu_vi, db.events.len());
    let r1 = r_ch(&mut db, &ev_l, 1, 8103);
    assert!(!r1.ok && r1.blocked && r1.reason == "choice_locked");
    assert!((p(&db, 1)?.tu_vi - tv0).abs() < 1e-6);
    let (mut eng, mut rng) = (
        eng_of(TemplateLibrary::default()),
        GodotPcg32::from_seed(8103),
    );
    let r2 = eng.resolve_event(&mut db, &mut rng, &ev_l, 1, &ctx(1201, 0, 8103));
    assert!(!r2.ok && r2.blocked && !eng.busy && db.events.len() == evs0);
    let mut tampered = ev_l.clone();
    tampered.choices[1].locked = false;
    assert_eq!(r_ch(&mut db, &tampered, 1, 8103).reason, "choice_locked");
    let pj = ev::pulse::live_event_to_pending_json(&ev_l);
    assert_eq!(pj["choices"][1]["disabled"], json!(true));
    ev::pulse::store_pending_event(&mut db, &ev_l);
    let mut rt: WorldDb = fj(&serde_json::to_string(&db).must("s")?)?;
    let pv = ev::pulse::deliver_pending_event(&rt).must("p")?;
    let rt_ev: LiveEvent = serde_json::from_value(pv).must("l")?;
    assert!(rt_ev.choices[1].locked && rt_ev.choices[1].lock_hint_en == hen);
    assert!(!r_ch(&mut rt, &rt_ev, 1, 8103).ok);
    pm(&mut db, 1)?.ways_unlocked = Some(json!(["hoa"]));
    let ev_u = mat(&db, &t, "p2", "pulse", "");
    assert!(!ev_u.choices[1].locked && r_ch(&mut db, &ev_u, 1, 8103).success);
    assert!(p(&db, 1)?.tu_vi > tv0);
    let hoa_j = r#"{"way_id":"hoa"}"#;
    assert!(!ev_c(&db, "p2", "", "player_has_way", hoa_j));
    let mut c_lk = ch("Locked", vec![set_fl("root", "picked_locked")]);
    (c_lk.show_conditions, c_lk.visible_when_locked) = (cc("player_has_way", hoa_j), true);
    let c_ok = ch("Ok", vec![set_fl("root", "picked_ok")]);
    let mut ntpl = tpl("ev_npc_skip", "pulse", 100.0, vec![c_lk, c_ok]);
    ntpl.npc_capable = true;
    let mut nlib = TemplateLibrary::default();
    nlib.pulse_events.insert(ntpl.id.clone(), ntpl);
    let neng = eng_of(nlib);
    let fired = (0..40u32).any(|s| {
        let c = ctx(1202 + (s / 4) as i32, s % 4, 8104 + u64::from(s));
        let (evs, _) = ev::validator::roll_npc_events(&mut db, &neng, &mut rng, &c);
        !evs.is_empty()
    });
    assert!(fired && !fl_has(&db, "flag:p2|picked_locked") && fl_has(&db, "flag:p2|picked_ok"));
    Ok(())
}

#[test]
fn m15_exclude_cast_keys_and_shipped_dialogue_validation() -> Res {
    let (gd, _, overlays) = shared()?;
    let mut db = mini_world(0)?;
    add_fl(&mut db, "world", "arc_t8_probe");
    let mut dl = sd::NpcDialogueLinesDef::default();
    let (mut wfl, v) = (sd::WorldFlagLineDef::default(), |s: &str| vec![s.into()]);
    (wfl.id, wfl.text) = ("wfl_t8_excl".into(), "Nghe đồn Tô Cẩm Loan.".into());
    (wfl.verbs, wfl.results) = (v("greet"), v("accept"));
    (wfl.requires_flags, wfl.exclude_cast_keys) = (v("arc_t8_probe"), v("ck_self"));
    dl.world_flag_lines.push(wfl);
    let s_sp = person(10, "Tô Cẩm Loan", 1, r#","cast_key":"ck_self""#)?;
    let o_sp = person(11, "Tần Hạc", 1, r#","cast_key":"ck_other""#)?;
    let (ov, ex) = (DialogueOverlays::default(), DialogueExtras::default());
    for (speaker, want) in [(&s_sp, false), (&o_sp, true)] {
        let inp = dv::BilingualLineInput {
            db: &db,
            dl: &dl,
            speaker,
            listener_id: Some(pid(1)),
            listener_name: "Lâm Phong",
            listener_realm: 0,
            verb: "greet",
            result: "accept",
            attitude: 20,
            bond_ties: &[],
            target_cast_key: "",
            param_text: "",
            seed_key: "t8_7_3",
            locale: "vi",
        };
        let r = dv::select_dialogue_line_localized(&inp, &ov, &ex);
        assert_eq!(r.line_key == "world_flag_lines", want);
    }
    let mut known: BTreeSet<&str> = gd.world_history.people.iter().map(|(_, k, _)| k).collect();
    for a in &gd.cast_life_events.timed_arrivals {
        known.insert(&a.cast_key);
    }
    known.remove("");
    let vi_l = &gd.npc_dialogue_lines.world_flag_lines;
    let en = overlays.en.as_ref().must("en")?;
    let mut rows = 0usize;
    for w in vi_l.iter().chain(&en.world_flag_lines) {
        rows += usize::from(!w.exclude_cast_keys.is_empty());
        assert!(w.exclude_cast_keys.iter().all(|k| known.contains(k.trim())));
    }
    assert!(rows >= 200);
    Ok(())
}

#[test]
fn m15_event_engine_pulse_hooks_queue_pacing_and_stories() -> Res {
    let (mut db, mut lib) = (mini_world(0)?, TemplateLibrary::default());
    lib.insert_event(tpl1("fu", "followup_only", 1000.0, vec![]));
    let pl = tpl1("pl", "pulse", 1.0, vec![]);
    lib.pulse_events.insert("pl".into(), pl);
    for tid in ["ha", "hb"] {
        let mut t = tpl1(tid, "hook", 10.0, vec![]);
        t.gates.hook = "on_discover".into();
        lib.hook_events.insert(tid.into(), t);
        lib.register_hook("on_discover", tid);
    }
    for s in ["st_hb", "st_n1", "st_n2", "st_n3", "st_n4", "st_p1"] {
        let mut st = st::StoryTemplate::default();
        (st.id, st.name, st.priority) = (s.into(), s.into(), s == "st_p1");
        st.stages = vec![stg("s1", "pl", ""), stg("s2", "pl", "done")];
        lib.insert_story(st);
    }
    assert!(lib.pulse_pool().all(|t| t.id != "fu"));
    let cfg = EventEngineConfig {
        pulse_base: 1.0,
        ..EventEngineConfig::default()
    };
    let (mut eng, mut rng) = (EventEngine::new(lib, cfg), GodotPcg32::from_seed(2303));
    for i in 0..1000i32 {
        let c = ctx(1200 + i, 0, 2303 + i as u64);
        let e = ev::pulse::roll_player_pulse(&mut db, &eng, pid(1), &mut rng, &c).must("p")?;
        assert_ne!(e.template_id, "fu");
    }
    let se = eng_of(TemplateLibrary::default());
    assert!((se.pulse_chance(2.0, 0.0, false, 0, false, 0.0) - 0.24).abs() < 1e-6);
    assert!((se.pulse_chance(2.0, 0.55, false, 0, false, 0.0) - 0.79).abs() < 1e-6);
    assert!((se.pulse_chance(1.0, 0.55, true, 1, true, 100.0) - 0.89).abs() < 1e-6);
    assert!((se.pulse_chance(1.0, 0.55, true, 1, true, 300.0) - 1.0).abs() < 1e-6);
    let c_hk = ctx(2501, 1, 2309);
    let hk = ev::pulse::raise_hook(&mut db, &eng, "on_discover", "p1", "", &c_hk).must("hk")?;
    assert!(matches!(hk.template_id.as_str(), "ha" | "hb"));
    assert_eq!(ev::gates::season_event_count(&db, "p1", c_hk.abs_season), 1);
    let ex = &mut pm(&mut db, 1)?.extras;
    ex.insert("closed_door".into(), Value::Bool(true));
    let (mut rl, mut rr) = (GodotPcg32::from_seed(2307), GodotPcg32::from_seed(2307));
    let c_cd = ctx(2502, 0, 2307);
    assert!(ev::pulse::roll_player_pulse(&mut db, &eng, pid(1), &mut rl, &c_cd).is_none());
    assert_eq!(rl.randf().to_bits(), rr.randf().to_bits());
    pm(&mut db, 1)?.extras.shift_remove("closed_door");
    let cq = ctx(2503, 0, 2312);
    add_fu(&mut db, "fu_1", "fu", "p1", 10012);
    let mut qp = ev::validator::QueuedEvent::default();
    (qp.priority, qp.kind, qp.root_id) = (ev::PRIO_PULSE, "pulse".into(), "p1".into());
    (qp.event_id, qp.scheduled_at, qp.year, qp.season) = ("pl".into(), 10012, 2503, 0);
    ev::validator::save_queue(&mut db, &[qp]);
    let _ = eng.on_season_start(&mut db, "p1", 2503, 0, 10012);
    eng.busy = true;
    assert!(hk_e(&mut db, &mut eng, "on_discover", &cq).is_none());
    eng.busy = false;
    let d1 = drain(&mut eng, &mut db, 2503, 0).must("1")?.template_id;
    let d2 = drain(&mut eng, &mut db, 2503, 0).must("2")?.template_id;
    assert!(d1 == "fu" && matches!(d2.as_str(), "ha" | "hb"));
    assert!(drain(&mut eng, &mut db, 2503, 0).is_none());
    const { assert!(ev::PRIO_FOLLOWUP < ev::PRIO_HOOK && ev::PRIO_HOOK < ev::PRIO_PULSE) };
    let pt = |id| tpl(id, "pulse", 1.0, vec![]);
    let (mut t1, mut t2, mut t3) = (pt("cd13"), pt("lf13"), pt("w13"));
    (t1.cooldown_seasons, t2.once_per_life, t3.once_per_world) = (8, true, true);
    for t in [&t1, &t2, &t3] {
        ev::gates::mark_template_fired(&mut db, t, "p1", 100);
    }
    let pa = |t: &st::EventTemplate, r: &str, s: i64| ev::gates::pacing_allows(&db, t, r, s);
    assert!((1..8).all(|o| !pa(&t1, "p1", 100 + o)) && pa(&t1, "p1", 108));
    assert!(!pa(&t2, "p1", 500) && pa(&t2, "p2", 500) && !pa(&t3, "p2", 500));
    let emp = Sc::new();
    let s_hb = st0(&mut eng, &mut db, "st_hb", 10020, &emp);
    assert!(s_hb.ok && eng.advance_story(&mut db, &s_hb.instance_id, "s2"));
    let _ = eng.on_season_start(&mut db, "p1", 2505, 1, 10021);
    let st_ev = drain(&mut eng, &mut db, 2505, 1).must("st2")?;
    let is_end = |(_, e): &(_, &sd::EventRecord)| e.event_type.as_deref() == Some("story_end");
    let e0 = db.events.iter().filter(is_end).count();
    let _ = eng.resolve_event(&mut db, &mut rng, &st_ev, 0, &ctx(2505, 1, 2318));
    assert_eq!(st_of(&db, &s_hb.instance_id)?.1, "done");
    assert_eq!(db.events.iter().filter(is_end).count(), e0 + 1);
    let ids = ["st_n1", "st_n2", "st_n3", "st_n4", "st_p1"];
    let mut rs = Vec::new();
    for (i, id) in ids.iter().enumerate() {
        rs.push(st0(&mut eng, &mut db, id, 10024 + i as i64, &emp));
    }
    assert!(rs[0].ok && rs[1].ok && rs[2].ok && !rs[3].ok && rs[3].reason == "story_cap_full");
    assert!(rs[4].ok && st_of(&db, &rs[0].instance_id)?.1 == "timed_out");
    assert_eq!(db.event_store.active_stories().len(), 3);
    Ok(())
}

#[test]
fn m15_npc_volume_cap_40_traits_f2_and_formula_k() -> Res {
    let (mut db, mut rng) = (mini_world(1)?, GodotPcg32::from_seed(2334));
    pm(&mut db, 2)?.npc_traits = Some(fj(r#"{"personality":["wrathful","vengeful"]}"#)?);
    let mut c_agg = ch("Đánh", vec![set_fl("root", "f2_agg")]);
    c_agg.tags = vec!["wrathful".into(), "vengeful".into()];
    let (scope, name) = ("root".into(), "f2_agg".into());
    let mut c_mer = ch("Tha", vec![EventEffect::ClearFlag { scope, name }]);
    c_mer.tags = vec!["merciful".into()];
    let mut ftpl = tpl("ev_f2", "followup", 1.0, vec![c_agg, c_mer]);
    ftpl.npc_capable = true;
    let mut flib = TemplateLibrary::default();
    flib.insert_event(ftpl);
    let (mut feng, mut hits) = (eng_of(flib), 0usize);
    for t in 0..1000i64 {
        let abs = 5000 + t;
        add_fu(&mut db, &format!("fu_{t}"), "ev_f2", "p2", abs);
        let mut c = ctx((abs / 4) as i32, (abs % 4) as u32, 5000 + t as u64);
        let _ = ev::pulse::tick_s8_event_engine(&mut db, &mut feng, &mut rng, &mut c);
        hits += usize::from(fl_has(&db, "flag:p2|f2_agg"));
    }
    assert!((hits as f64 / 1000.0 - 0.75).abs() <= 0.04, "F2={hits}");
    let pool1 = Holder::Pool(MarketKey("s1".into()));
    db.ledger.seed_balance(&pool1, 200.0);
    db.ledger.begin_season(&[pid(1), pid(2)], &[sid(1), sid(2)]);
    let pl0 = db.ledger.balance(&Holder::Player);
    let (amount, cause) = (500.0, "commons".into());
    let fx_k = EventEffect::StonesDelta { amount, cause };
    let out_k = r_ch(&mut db, &live1("ev_k", "p1", vec![fx_k]), 0, 2334);
    assert!(out_k.ok && out_k.lines.iter().any(|l| l == "stones:+200"));
    assert!((db.ledger.balance(&Holder::Player) - (pl0 + 200.0)).abs() < 1e-6);
    assert!(db.ledger.balance(&pool1).abs() < 1e-6 && db.ledger_gap().abs() < 1e-5);
    for i in 10..610u32 {
        let ck = format!(r#","cast_key":"ck_{i}""#);
        db.upsert_person(pid(i), person(i, &format!("Npc{i}"), 0, &ck)?);
    }
    let chs = vec![ch("A", vec![]), ch("B", vec![])];
    let mut vtpl = tpl("ev_vol", "pulse", 10.0, chs);
    vtpl.npc_capable = true;
    let mut vlib = TemplateLibrary::default();
    vlib.pulse_events.insert("ev_vol".into(), vtpl);
    let (veng, mut fired) = (eng_of(vlib), 0usize);
    for s in 0..10u32 {
        let c = ctx(1300 + (s / 4) as i32, s % 4, 9002 + u64::from(s));
        let (evs, _) = ev::validator::roll_npc_events(&mut db, &veng, &mut rng, &c);
        assert!(evs.len() <= 40, "cap 40 exceeded: {}", evs.len());
        fired += evs.len();
    }
    assert!(fired > 0);
    Ok(())
}

#[test]
fn m15_stage_local_new_npc_origin_sect_attitude_and_beast_egg() -> Res {
    let (mut db, mut lib) = (mini_world(1)?, TemplateLibrary::default());
    let mut st = st::StoryTemplate::default();
    (st.id, st.name) = ("st_raider".into(), "Gác Chim".into());
    st.stages = vec![stg("s1", "ev_s1", ""), stg("s2", "ev_s2", "")];
    lib.insert_story(st);
    let r1 = fx("relationship", r#"{"npc":"other","amount":12}"#);
    let r2 = fx("relationship", r#"{"npc":"event_npc","amount":-15}"#);
    let fxs = vec![r1, r2, set_fl("other", "anchor_helped")];
    let mut s1 = tpl1("ev_s1", "story", 10.0, fxs);
    (s1.story_id, s1.title) = ("st_raider".into(), "Đụng Độ {npc}".into());
    s1.text = "{other} ({other_realm}) chỉ vào {npc} ({npc_realm}).".into();
    (s1.gates.npc.mode, s1.gates.npc.archetype) = ("new".into(), "tan_tu".into());
    s1.gates.npc.realm_offset = -1;
    let mut s2 = tpl1("ev_s2", "story", 10.0, vec![]);
    (s2.story_id, s2.text) = ("st_raider".into(), "Cả {npc} lẫn {other}.".into());
    lib.insert_event(s1);
    lib.insert_event(s2);
    let (mut eng, mut sc) = (eng_of(lib), Sc::new());
    sc.insert("other".into(), "p2".into());
    let sres = st0(&mut eng, &mut db, "st_raider", 4800, &sc);
    let _ = eng.on_season_start(&mut db, "p1", 1200, 0, 4800);
    let ev = drain(&mut eng, &mut db, 1200, 0).must("s1")?;
    assert!(!ev.npc_id.is_empty() && ev.npc_id != "p2" && ev.story_anchor_id == "p2");
    let raider: PersonId = ev.npc_id.parse().must("raider")?;
    let rname = db.people.get(raider).must("r")?.name.clone();
    assert!(ev.title.contains(&rname) && ev.text.contains("Tô Thanh Tuyền"));
    assert!(ev.text.contains(&rname) && r_gd(&mut db, &ev, 0, 7701)?.ok);
    let att_of = ev::conditions_custom::attitude_of;
    assert!(att_of(p(&db, 2)?) == 22 && att_of(db.people.get(raider).must("r")?) == -15);
    let nf = format!("flag:{}|anchor_helped", ev.npc_id);
    assert!(fl_has(&db, "flag:p2|anchor_helped") && !fl_has(&db, &nf));
    assert!(eng.advance_story(&mut db, &sres.instance_id, "s2"));
    let _ = eng.on_season_start(&mut db, "p1", 1200, 1, 4801);
    let ev2 = drain(&mut eng, &mut db, 1200, 1).must("s2")?;
    assert!(ev2.npc_id == "p2" && ev2.text == "Cả Tô Thanh Tuyền lẫn Tô Thanh Tuyền.");
    for o in ["tong_mon", "tan_tu", "gia_toc"] {
        pm(&mut db, 1)?.origin = Some(o.into());
        let a = if o == "tan_tu" { "tong_mon" } else { "tan_tu" };
        let oq = |js: String| ev_c(&db, "p1", "", "origin", &js);
        assert!(oq(format!(r#"{{"value":"{o}"}}"#)) && !oq(format!(r#"{{"value":"{a}"}}"#)));
        assert!(oq(format!(r#"{{"values":["{o}","gia_toc"]}}"#)));
        assert!(!oq(format!(r#"{{"scope":"other","value":"{o}"}}"#)));
    }
    let s1 = r#"{"sect":"thuy_vi","other_sect":"bang_tam","amount":15}"#;
    let s2 = r#"{"sect":"thuy_vi","other_sect":"unknown_key","amount":20}"#;
    let f3 = fx("beast_egg", r#"{"rarity":3,"family_id":"crane_raptor"}"#);
    let sa = |s| fx("sect_attitude", s);
    let mut ev_fx = live1("ev_fx", "p1", vec![sa(s1), sa(s2), f3]);
    ev_fx.sect_id = "s1".into();
    let ev_e2 = live1("ev_eg2", "p1", vec![fx("beast_egg", r#"{"rarity":5}"#)]);
    assert!(r_gd(&mut db, &ev_fx, 0, 7702)?.ok && r_gd(&mut db, &ev_e2, 0, 7703)?.ok);
    let s1_a = db.sects.get(sid(1)).must("s1")?.attitude.as_ref();
    let att = s1_a.and_then(Value::as_object).must("att")?;
    assert!((att.get("s2").and_then(Value::as_f64).unwrap_or(0.0) - 15.0).abs() < 1e-6);
    let ks = ["bang_tam", "unknown_key", "s1"];
    assert!(ks.iter().all(|&k| !att.contains_key(k)));
    let (all_i, ek) = (own_items(&db, "p1"), Some("beast_egg"));
    let eggs: Vec<_> = all_i.iter().filter(|i| i.kind.as_deref() == ek).collect();
    assert!(eggs.len() == 2 && eggs[0].rarity == Some(3) && eggs[1].rarity == Some(3));
    assert_eq!(eggs[0].template_id.as_deref(), Some("crane_raptor"));
    Ok(())
}

#[test]
fn m15_on_arrive_leave_sect_market_shock_and_chronicles() -> Res {
    let arr_st = |id: &str, prio: bool, cond: Condition| {
        let mut s = st::StoryTemplate::default();
        (s.id, s.name, s.priority) = (id.into(), id.into(), prio);
        (s.once_per_world, s.timeout_seasons) = (true, 12);
        (s.start.mode, s.start.hook) = ("hook".into(), "on_arrive".into());
        (s.start.conditions, s.stages) = (cond, vec![stg("s1", "st_arrive_ev", "done")]);
        s
    };
    let (mut db, mut lib) = (mini_world(3)?, TemplateLibrary::default());
    lib.insert_event(tpl1("st_arrive_ev", "story", 10.0, vec![]));
    lib.insert_story(arr_st("st_norm_0", false, Condition::MinRealm { value: 3 }));
    lib.insert_story(arr_st("st_norm_1", false, Condition::Always));
    lib.insert_story(arr_st("st_prio_late", true, Condition::Always));
    let mut eng = eng_of(lib);
    let ev = hk_e(&mut db, &mut eng, "on_arrive", &ctx(1205, 2, 7710)).must("a")?;
    assert_eq!(st_of(&db, &ev.story_instance_id)?.0, "st_prio_late");
    let mut eq_lib = TemplateLibrary::default();
    eq_lib.insert_event(tpl1("st_arrive_ev", "story", 10.0, vec![]));
    for i in 0..6 {
        eq_lib.insert_story(arr_st(&format!("st_eq_{i}"), false, Condition::Always));
    }
    let pick = |seed: u64, si: u32| -> Res<String> {
        let (mut w, mut e) = (mini_world(3)?, eng_of(eq_lib.clone()));
        let tc = ctx(1200 + (si / 4) as i32, si % 4, seed);
        let ep = hk_e(&mut w, &mut e, "on_arrive", &tc).must("p")?;
        Ok(st_of(&w, &ep.story_instance_id)?.0.to_owned())
    };
    let mut seen = BTreeSet::new();
    for i in 0..48u32 {
        seen.insert(pick(8000 + u64::from(i) * 17, i)?);
    }
    assert!(seen.len() >= 4 && (3..6).any(|i| seen.contains(&format!("st_eq_{i}"))));
    assert_eq!(pick(9131, 7)?, pick(9131, 7)?);
    let shipped = &shared()?.1;
    let wt = |w: &WorldDb, tid: &str, h: bool| -> Res<f64> {
        let mut hp = ev::gates::HookGatePayload::default();
        (hp.hook_id, hp.hostile_leave) = ("on_leave_sect", Some(h));
        let env = ev::materialize::build_env(w, "p1", "", None, 1210, 0, 4840);
        let t = shipped.get_event(tid).must(tid)?;
        let out = ev::gates::eligible_weight_with_payload(w, t, &env, Some(&hp));
        Ok(out)
    };
    assert!(wt(&db, "ev_a7h_11", false)? > 0.0 && wt(&db, "ev_b6_34", false)? > 0.0);
    assert!(wt(&db, "ev_a7h_12", false)? == 0.0 && wt(&db, "ev_a7h_13", false)? == 0.0);
    add_fl(&mut db, "p1", "sect_leave_hostile");
    assert!(wt(&db, "ev_a7h_12", true)? > 0.0 && wt(&db, "ev_a7h_13", true)? > 0.0);
    assert!(wt(&db, "ev_a7h_11", true)? == 0.0 && wt(&db, "ev_b6_34", true)? == 0.0);
    let sh_j = r#"{"good_kind":"ore","delta":0.25,"duration_seasons":2}"#;
    let ev_o = live1("ev_ore", "p1", vec![fx("market_shock", sh_j)]);
    assert!(r_gd(&mut db, &ev_o, 0, 777)?.ok);
    let ore_p = |w: &WorldDb, k: &str| {
        let c = w.markets.get(k).and_then(|m| m.fields.get("classes"));
        c.and_then(|v| v["ore"]["p"].as_f64()).unwrap_or(0.0)
    };
    let sk = "event_shocks";
    let sh = |w: &WorldDb, k: &str| w.markets.get(k).is_some_and(|m| m.fields.contains_key(sk));
    assert!(ore_p(&db, "mk:s1") > 1.20 && (ore_p(&db, "mk:s2") - 1.0).abs() < 1e-6);
    let mut db_loc = mini_world(1)?;
    apply_market_shock_val(&mut db_loc, &j(r#"{"good_kind":"herb","delta":0.3}"#), 4820);
    let m0 = j(r#"{"sect":"thuy_vi","good_kind":"material","delta":0.25}"#);
    apply_market_shock_val(&mut db_loc, &m0, 4820);
    assert!(!sh(&db, "mk:s2") && !sh(&db_loc, "mk:s1") && !sh(&db_loc, "mk:s2"));
    let mut ev_mat = live1("ev_mat", "p2", vec![fx("material", r#"{"rarity_max":2}"#)]);
    ev_mat.source = "npc".into();
    assert!(r_gd(&mut db, &ev_mat, 0, 778)?.ok);
    let p2i = own_items(&db, "p2");
    assert!(p2i.iter().any(|i| i.kind.as_deref() == Some("material")));
    let e56 = EventId::new(nz(56));
    let rj = r#"{"id":"e56","year":1180,"text":"Bí sử.","event_type":"hidden","data":{"id":"N-lang_dao-03","secret":true,"tier":"hidden"}}"#;
    db.upsert_event(e56, fj(rj)?);
    let ch_hid = ev::conditions_custom::chronicle_hidden;
    assert_eq!(ch_hid(&db, "N-lang_dao-03"), Some(true));
    let u_j = r#"{"chronicle_id":"N-lang_dao-03","tier":"annal"}"#;
    let ev_u = live1("ev_unc", "p1", vec![fx("uncover_chronicle", u_j)]);
    assert!(r_ch(&mut db, &ev_u, 0, 56).ok && ch_hid(&db, "N-lang_dao-03") == Some(false));
    let r56 = db.events.get(e56).must("e56")?;
    assert!(r56.event_type.as_deref() == Some("story") && r56.news == Some(true));
    assert!(r56.data.as_ref().and_then(|d| d.get("secret")) == Some(&json!(false)));
    Ok(())
}

#[test]
fn m15_cast_scripted_dao_awaken_and_way_requirements() -> Res {
    let gd = &shared()?.0;
    let mut db = mini_world(2)?;
    let nj = r#"{"id":"p3","name":"Trần Huyên","alive":true,"realm_index":2,"level":41,"level_peak":41,"tree_points":8,"location_id":"l1","canonical_dao":"future_alchemy_way","dao_facet":"herb_spirit","scripted_dao":{"way_id":"moc","facet":"herb_spirit","trigger":"on_kd_late_or_na","awakened":false}}"#;
    let npc: PersonRecord = fj(nj)?;
    let rt: PersonRecord = fj(&serde_json::to_string(&npc).must("s")?)?;
    assert_eq!(rt.canonical_dao.as_deref(), Some("future_alchemy_way"));
    assert!(rt.dao_facet.as_deref() == Some("herb_spirit") && rt.scripted_dao.is_some());
    db.upsert_person(pid(3), npc);
    let graph = rdao::tree::DaoDoGraph::from_game_data(gd).must("graph")?;
    pm(&mut db, 3)?.stage = 2;
    let _ = bg::on_stage_up(&mut db, pid(3), &graph, gd, 101, 4808);
    assert!(story_facts::ways_of(p(&db, 3)?).is_empty());
    let p3m = pm(&mut db, 3)?;
    (p3m.realm_index, p3m.level, p3m.level_peak) = (3, 81, 81);
    let _ = bg::on_breakthrough(&mut db, pid(3), &graph, gd, 202, 4840);
    assert!(story_facts::ways_of(p(&db, 3)?).is_empty());
    let has_sd = |w: &WorldDb, js: &str| ev_c(w, "p1", "p3", "npc_has_scripted_dao", js);
    let oth_j = r#"{"scope":"other"}"#;
    assert!(has_sd(&db, oth_j) && !has_sd(&db, r#"{"scope":"root"}"#));
    let mut t = tpl1("ev_awaken", "hook", 5.0, vec![fx("npc_dao_awaken", oth_j)]);
    t.conditions = cc("npc_has_scripted_dao", oth_j);
    let mut vlib = TemplateLibrary::default();
    vlib.insert_event(t.clone());
    assert!(ev::validator::validate_library(&vlib).is_empty());
    let ev_aw = mat(&db, &t, "p3", "hook", "on_talk");
    let out = r_gd(&mut db, &ev_aw, 0, 777)?;
    assert!(out.ok && out.lines.iter().any(|l| l == "npc_dao_awaken:p3:moc"));
    assert!(story_facts::ways_of(p(&db, 3)?) == vec!["moc".to_owned()] && !has_sd(&db, oth_j));
    let sd = &sim_story::data_cache::story_data().facts;
    assert!(story_facts::awaken_scripted_way(sd, pm(&mut db, 3)?).is_none());
    let cat = rdao::way::DaoWayCatalog::from_game_data(gd).must("cat")?;
    let spec_str = "dan:moc=45:1;dan:hoa=30:1;dan:hoa=29:0;dan:thuy=90:0;ngu_hanh:kim=40,moc=35,thuy=30:1;ngu_hanh:kim=60,moc=45,thuy=29:0;ngu_hanh:kim=60,moc=45|phong=80:0;phong:moc=50|phong=30:1;phong:moc=50|phong=29:0;bang:moc=50|phong=30:0;loi:kim=50|loi=45:1";
    for row in spec_str.split(';') {
        let mut it = row.split(':');
        let (wid, spec) = (it.next().must("w")?, it.next().must("s")?);
        let want = it.next() == Some("1");
        let mut r = rdao::RootState::default();
        let (el_s, va_s) = spec.split_once('|').unwrap_or((spec, ""));
        for (s, m) in [(el_s, &mut r.elements), (va_s, &mut r.variants)] {
            for (k, v) in s.split(',').filter_map(|x| x.split_once('=')) {
                m.insert(k.into(), v.parse().unwrap_or(0.0));
            }
        }
        let ok = rdao::way::meets_requirement(cat.way(wid).must(wid)?, &r, gd);
        assert_eq!(ok, want, "{wid}");
    }
    let pipe = "song-of-heavens-pipes";
    let cam = cat.way("cam").must("cam")?;
    assert!(cam.nodes.iter().any(|n| n.art_id.as_deref() == Some(pipe)));
    assert!(gd.combat_arts.get_by_key(pipe).is_some());
    Ok(())
}

#[test]
fn m15_dao_glimpse_pulse_way_trials_and_dao_slip_roundtrip() -> Res {
    let lib = &shared()?.1;
    let mut db = mini_world(0)?;
    let tp95 = r#"{"ngo_tinh":95,"can_cot":95,"than_hon":95,"khi_van":95,"dao_tam":95,"mi_luc":95,"nghi_luc":95}"#;
    pm(&mut db, 1)?.thien_phu = Some(fj(tp95)?);
    let pulse = lib.get_event("ev_dao_glimpse_natural_pulse").must("p")?;
    let ew = |w: &WorldDb, t| {
        let env = ev::materialize::build_env(w, "p1", "", None, 1201, 0, 4804);
        ev::gates::eligible_weight(w, t, &env)
    };
    assert_eq!(ew(&db, pulse), 0.0);
    pm(&mut db, 1)?.realm_index = 1;
    let lp = mat(&db, pulse, "", "pulse", "");
    assert!(ew(&db, pulse) > 0.0 && r_gd(&mut db, &lp, 0, 5101)?.ok);
    let pend = p(&db, 1)?.extras.get("pending_dao_glimpse").must("pend")?;
    assert!(pend.get("source_event") == Some(&json!("ev_dao_glimpse_natural_pulse")));
    pm(&mut db, 1)?.way_glimpses_used = Some(j(r#"{"1":true}"#));
    assert_eq!(ew(&db, pulse), 0.0);
    let has = |c: &EventChoice, ty: &str| {
        let m = |e: &EventEffect| matches!(e, EventEffect::Custom { effect_type, .. } if effect_type == ty);
        c.on_success.effects.iter().any(m)
    };
    let pos = |l: &LiveEvent, ty: &str| l.choices.iter().position(|c| has(c, ty));
    pm(&mut db, 1)?.way_glimpses_used = None;
    pm(&mut db, 1)?.location_id = Some("l3".into());
    let kiem = lib.get_event("ev_dao_trial_kiem").must("kiem")?;
    let ek1 = mat(&db, kiem, "", "hook", "on_fight_end");
    assert!(pos(&ek1, "dao_glimpse").is_some() && pos(&ek1, "tree_point").is_none());
    pm(&mut db, 1)?.ways_unlocked = Some(json!(["kiem"]));
    let ek2 = mat(&db, kiem, "", "hook", "on_fight_end");
    let r_idx = pos(&ek2, "tree_point").must("res")?;
    let tp0 = p(&db, 1)?.tree_points.unwrap_or(0);
    let try_k = |s| r_gd(&mut db, &ek2, r_idx, s).ok().filter(|o| o.success);
    let ok_k = (600..650u64).find_map(try_k).must("k")?;
    assert!(ok_k.lines.iter().any(|l| l == "tree_point:+1"));
    assert!(p(&db, 1)?.tree_points.unwrap_or(0) > tp0);
    let lc = |h| format!(r#"{{"elements":{{"hoa":{h},"moc":40}},"variants":{{}},"road":{{}}}}"#);
    pm(&mut db, 1)?.location_id = Some("l2".into());
    pm(&mut db, 1)?.linh_can = Some(j(&lc(29)));
    let hoa = lib.get_event("ev_dao_trial_hoa").must("hoa")?;
    let eh_low = mat(&db, hoa, "", "hook", "on_arrive");
    assert!(eh_low.choices.len() == 2 && pos(&eh_low, "dao_glimpse").is_none());
    let s_idx = pos(&eh_low, "treasure").must("slip")?;
    assert!((700..750u64).any(|s| r_gd(&mut db, &eh_low, s_idx, s).is_ok_and(|o| o.success)));
    let is_hoa = |i: &ItemRecord| i.extras.get("way_id") == Some(&json!("hoa"));
    let items1 = own_items(&db, "p1");
    let is_sl = |i: &&ItemRecord| i.template_id.as_deref() == Some("dao_slip");
    let slip = items1.into_iter().find(is_sl).must("s")?;
    assert!(is_hoa(slip) && econ::is_non_fungible(slip) && econ::v_appraised(slip) >= 1);
    let slip_id = slip.id.clone();
    pm(&mut db, 1)?.linh_can = Some(j(&lc(30)));
    assert!(pos(&mat(&db, hoa, "", "hook", "on_arrive"), "dao_glimpse").is_some());
    add_fl(&mut db, "p1", "dao_slip_res:hoa");
    let rt_db: WorldDb = fj(&serde_json::to_string(&db).must("d")?)?;
    let items2 = own_items(&rt_db, "p1");
    let slip_rt = items2.iter().find(|i| i.id == slip_id).must("rt")?;
    assert!(is_hoa(slip_rt) && econ::is_non_fungible(slip_rt));
    assert!(fl_has(&rt_db, "flag:p1|dao_slip_res:hoa"));
    Ok(())
}
