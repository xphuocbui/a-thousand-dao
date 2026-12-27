//! Wave 15 `M14`: v1->v2 Event Graph, Content Lint, Cast Dao, Bilingual & Hook Wiring tests.
//! Migrates 6 v1 suites: content volume/validation, conditions, cast Dao, player Dao, MP-35a, hooks.

use std::collections::{BTreeMap, BTreeSet};
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::OnceLock;

use serde::de::DeserializeOwned;
use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, RegionId, SectId};
use sim_data::*;
use sim_rules::dao::way::{DaoWayCatalog, WayCharState};
use sim_rules::dao::way_glimpse::{BuildSignals, glimpse_offers};
use sim_state::{Holder, MarketKey, WorldDb};
use sim_story::data_cache::{install_from_game_data, story_data};
use sim_story::events::{
    conditions::*, convert::*, gates::*, pulse::*, stories::*, validator::*, *,
};
use sim_story::story_facts::{fortune_ceiling_mult, ways_of};
use sim_world::tick_ctx::TickCtx;

type SSet = BTreeSet<String>;

fn pid(n: u32) -> PersonId {
    PersonId::new(NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN))
}
fn j(s: &str) -> Value {
    serde_json::from_str(s).unwrap_or(Value::Null)
}
fn fj<T: DeserializeOwned + Default>(s: &str) -> T {
    serde_json::from_str(s).unwrap_or_default()
}
fn ds<'a>(v: &'a DataVal, k: &str) -> &'a str {
    v.get(k).and_then(DataVal::as_str).unwrap_or("")
}
fn ms<'a>(m: &'a OrdMap<String, DataVal>, k: &str) -> &'a str {
    m.get(k).and_then(DataVal::as_str).unwrap_or("")
}
fn cp<T>(t: &Interner<T>, p: &str) -> usize {
    t.iter().filter(|(_, k, _)| k.starts_with(p)).count()
}
fn ev_t(id: &str, w: f64, cd: i64) -> EventTemplate {
    let (mut t, _) = (EventTemplate::default(), 0);
    (t.id, t.weight, t.cooldown_seasons) = (id.into(), w, cd);
    t
}
fn src(sub: &str) -> FsAssetSource {
    let d = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../..");
    FsAssetSource::new(d.join(sub), None)
}
fn shared() -> &'static (GameData, TemplateLibrary) {
    static CELL: OnceLock<(GameData, TemplateLibrary)> = OnceLock::new();
    CELL.get_or_init(|| {
        let gd = GameData::load(&src("assets/data")).unwrap_or_default();
        assert!(!gd.stories.is_empty());
        install_from_game_data(&gd);
        (gd.clone(), TemplateLibrary::from_game_data(&gd))
    })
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
fn world(realm: i64, sk: &str) -> WorldDb {
    let (mut db, z) = (WorldDb::new(), NonZeroU32::MIN);
    let r = fj(r#"{"id":"r1","continent_id":1}"#);
    db.regions.insert_with_id(RegionId::new(z), r);
    let pl = fj(r#"{"id":"l1","region_id":"r1","kind":"peak","type":"son","danger":2}"#);
    db.places.insert_with_id(PlaceId::new(z), pl);
    let mut p1: PersonRecord = fj(
        r#"{"id":"p1","name":"Lâm Phong","alive":true,"is_player":true,"level":1,"level_peak":1,"age":80,"vitality":1,"location_id":"l1","tam_ma":20,"thien_phu":{"ngo_tinh":75,"can_cot":60,"than_hon":65,"khi_van":60,"dao_tam":75,"mi_luc":75,"nghi_luc":60},"linh_can":{"elements":{"moc":60,"hoa":60},"variants":{},"road":{}}}"#,
    );
    p1.realm_index = realm;
    if !sk.is_empty() {
        let mut s: SectRecord = fj(r#"{"id":"s1","status":"active","alignment":"chinh"}"#);
        s.key = sk.into();
        db.sects.insert_with_id(SectId::new(z), s);
        (p1.sect_id, p1.sect_rank) = (Some("s1".into()), Some("noi_mon".into()));
    }
    let mk: MarketRecord = fj(r#"{"id":"mk:s1","fields":{"regions":{"r1":true}}}"#);
    db.markets.insert("mk:s1".into(), mk);
    db.upsert_person(pid(1), p1);
    db.ledger.set_player_id_raw(Some(pid(1)));
    db.ledger.seed_balance(&Holder::Player, 500.0);
    let pool = Holder::Pool(MarketKey("s1".into()));
    db.ledger.seed_balance(&pool, 50_000.0);
    db.ledger.begin_season(&[pid(1)], &[SectId::new(z)]);
    db
}
fn walk(v: &DataVal, f: &mut impl FnMut(&OrdMap<String, DataVal>)) {
    if let DataVal::Map(m) = v {
        f(m);
        m.values().for_each(|x| walk(x, f));
    } else if let DataVal::List(a) = v {
        a.iter().for_each(|x| walk(x, f));
    }
}
fn cfx(c: &EventChoiceDef) -> impl Iterator<Item = &DataVal> {
    let fl = c.failure.iter().flat_map(|x| &x.effects);
    c.always.iter().chain(&c.success.effects).chain(fl)
}
fn chk(db: &WorldDb, r: &str, o: &str, ct: &str, pl: &str) -> bool {
    let c = Condition::Custom {
        cond_type: ct.into(),
        payload: j(pl),
    };
    evaluate_condition(&c, &build_env(db, r, o, Some("st_n"), 1202, 2, 100), db)
}
fn flag(db: &mut WorldDb, sc: &str, nm: &str, exp: i64) {
    let mut r = EventFlagRecord::default();
    (r.id, r.kind, r.scope_id) = (format!("flag:{sc}|{nm}"), "flag".into(), sc.into());
    (r.name, r.value, r.expires_season) = (nm.into(), Value::Bool(true), Some(exp));
    db.event_store.set_flag(r);
}
fn al(gd: &GameData, k: &str, v: &str) -> bool {
    let m = &gd.events_budgets.allowed_lists;
    m.get(k).is_some_and(|l| l.iter().any(|x| x == v))
}
fn chk_cond(gd: &GameData, v: &DataVal, wired: &mut SSet) {
    walk(v, &mut |m| {
        let (ct, h) = (ms(m, "type"), ms(m, "hook"));
        assert!(ct.is_empty() || al(gd, "allowed_conditions", ct) || ct == "origin");
        let hv = if h.is_empty() { ms(m, "value") } else { h };
        if ct == "has_event_hook" && !hv.is_empty() {
            wired.insert(format!("event:{}", hv.trim_start_matches("event:")));
        }
    });
}
fn chk_chs(gd: &GameData, chs: &[EventChoiceDef], npc: bool, w: &mut SSet, u: &mut SSet) -> bool {
    let (mut tp, gs) = (false, "herb ore beast special pill talisman artifact");
    for ch in chs {
        chk_cond(gd, &ch.show_conditions, w);
        for m in cfx(ch).filter_map(DataVal::as_map) {
            let (ft, tr, gk) = (ms(m, "type"), ms(m, "treasure"), ms(m, "good_kind"));
            assert!(ft != "dao_an" && al(gd, "allowed_effect_types", ft));
            tp |= ft == "tree_point";
            if ft == "treasure" {
                assert!(tr != "dao_an" && gd.items_treasures.get_by_key(tr).is_some());
            } else if ft == "market_shock" {
                let g = if gk.is_empty() { ms(m, "class_id") } else { gk };
                assert!(gs.split(' ').any(|x| x == g));
            } else if ft == "uncover_chronicle" {
                u.insert(ms(m, "chronicle_id").to_owned());
            }
            let po = format!("talisman:{}", ms(m, "talisman"));
            let bad = al(gd, "player_only_effects", ft)
                || (ft == "talisman" && al(gd, "player_only_effects", &po));
            assert!(!npc || !bad);
        }
    }
    tp
}
fn eq_toks(vi: &DataVal, en: &DataVal) {
    fn tk(mut r: &str) -> BTreeSet<&str> {
        let (mut s, ign) = (BTreeSet::new(), "you self vocative vocative_lead");
        while let Some(o) = r.find('{') {
            let Some(c) = r[o + 1..].find('}') else { break };
            let t = &r[o + 1..o + 1 + c];
            let ok = !t.is_empty() && t.bytes().all(|x| x.is_ascii_alphanumeric() || x == b'_');
            if ok && !ign.split(' ').any(|w| w == t) {
                s.insert(t);
            }
            r = &r[o + 2 + c..];
        }
        s
    }
    match (vi, en) {
        (DataVal::Str(a), DataVal::Str(b)) => assert_eq!(tk(a), tk(b)),
        (DataVal::Map(a), DataVal::Map(b)) => {
            for (k, v) in a.iter() {
                b.get(k).inspect(|u| eq_toks(v, u));
            }
        }
        (DataVal::List(a), DataVal::List(b)) => {
            a.iter().zip(b.iter()).for_each(|(x, y)| eq_toks(x, y));
        }
        _ => {}
    }
}

/// 1. `validate_library`, extended `EventDataValidator` (`AC-EV-33/41/45`), anti-exploit & floors.
#[test]
fn m14_content_lint_anti_exploit_sects_and_act7_act8_floors() {
    let (gd, lib) = shared();
    let (et, eh) = (&gd.events_templates.templates, &gd.events_hooks.templates);
    let (ec, es) = (&gd.events_cultivation.templates, &gd.story_events);
    let vols = gd.stories.len() >= 330 && es.len() >= 1076 && eh.len() >= 845 && et.len() >= 194;
    assert!(validate_library(lib).is_empty() && vols);

    let mut bad = TemplateLibrary::default();
    let (mut bs, mut sg) = (StoryTemplate::default(), StoryStage::default());
    (bs.id, bs.timeout_seasons, sg.id, sg.event_id) =
        ("st_bad".into(), -1, "s0".into(), "ev_miss".into());
    bs.stages.push(sg);
    bad.insert_story(bs);
    let (mut ch, mut sp) = (EventChoice::default(), FollowupSpec::default());
    (ch.label, sp.event_id) = ("G".into(), "fu_miss".into());
    let fu = EventEffect::ScheduleFollowup { spec: sp };
    ch.on_success.effects.push(fu);
    let dp = ev_t("ev_dup", 0.0, 0);
    let mut be = dp.clone();
    (be.story_id, be.choices) = ("st_miss".into(), vec![ch]);
    bad.insert_event(be);
    bad.hook_events.insert("ev_dup".into(), dp);
    let bi = validate_library(&bad);
    for n in ["duplicate event id", "ev_miss", "st_miss", "fu_miss"] {
        assert!(bi.iter().any(|i| i.message.contains(n)));
    }

    let sects: BTreeSet<&str> = gd.sects.iter().map(|(_, k, _)| k).collect();
    let (mut seen, mut w, mut u) = (SSet::new(), SSet::new(), SSet::new());
    let (mut sr_n, mut sr_s, mut seen_s) = (BTreeSet::new(), BTreeSet::new(), SSet::new());
    let pk_ok = |ps: &[String]| ps.iter().all(|p| al(gd, "allowed_place_kinds", p));
    let mut scan_s = |v: &DataVal| {
        walk(v, &mut |m| {
            let k = match ms(m, "type") {
                "sect_id" | "place_owner" | "sect_standing" => ms(m, "value"),
                _ if ms(m, "mode") == "named_key" => ms(m, "key"),
                _ if !ms(m, "sect").is_empty() => ms(m, "sect"),
                _ => ms(m, "sect_key"),
            };
            if sects.contains(k) {
                seen_s.insert(k.to_owned());
            }
        })
    };
    let (mut cb, mut vw, mut hcnt) = (0usize, 0usize, BTreeMap::<&str, usize>::new());
    for (pi, pool) in [et, eh, ec].into_iter().enumerate() {
        for (_, id, t) in pool.iter() {
            assert!(seen.insert(id.to_owned()) && pk_ok(&t.place_kinds) && pk_ok(&t.place_types));
            chk_cond(gd, &t.conditions, &mut w);
            let npc = t.npc_capable || t.npc == DataVal::Bool(true);
            let tp = chk_chs(gd, &t.choices, npc, &mut w, &mut u);
            if pi == 1 || (pi == 0 && (id.starts_with("ev_a7") || id.starts_with("ev_a8"))) {
                assert!(t.once_per_life || t.once_per_world || !tp);
            }
            if pi == 1 {
                *hcnt.entry(t.hook.as_str()).or_insert(0) += 1;
            }
            if t.hook == "on_secret_realm" && t.secret_realm_phase == "closing" {
                sr_n.insert(t.secret_realm_name.as_str());
                sr_s.insert(t.secret_realm_slot.as_str());
            }
        }
    }
    for (_, id, e) in es.iter() {
        let npc = e.npc_capable.unwrap_or(false);
        assert!(seen.insert(id.to_owned()) && pk_ok(&e.place_kinds));
        chk_chs(gd, &e.choices, npc, &mut w, &mut u);
        scan_s(&e.npc);
        e.scopes.values().for_each(&mut scan_s);
        for c in &e.choices {
            scan_s(&c.show_conditions);
            cfx(c).for_each(&mut scan_s);
        }
        if id.starts_with("st_a7") {
            cb += usize::from(e.choices.iter().any(|c| c.check.check_type == "combat"));
            vw += e.choices.iter().filter(|c| c.visible_when_locked).count();
        }
    }
    for (_, sk, st) in gd.stories.iter() {
        scan_s(&st.start);
        st.scopes.values().for_each(&mut scan_s);
        if let Some(sc) = st.start.get("conditions") {
            chk_cond(gd, sc, &mut w);
            if sk.starts_with("story_a8") {
                assert!(st.stages.len() <= 8);
                walk(sc, &mut |m| {
                    let hf = ms(m, "type") == "has_flag";
                    assert!(!(hf && m.get("value") == Some(&DataVal::Bool(false))));
                });
            }
        }
        for sg in &st.stages {
            assert!(es.get_by_key(&sg.event_id).is_some());
            chk_cond(gd, &sg.conditions, &mut w);
            scan_s(&sg.conditions);
        }
    }
    let wh = &gd.world_history;
    let mut rh = SSet::new();
    for (_, _, t) in gd.traits.iter() {
        rh.extend(t.opens.iter().filter(|h| h.starts_with("event:")).cloned());
    }
    let hid: Vec<_> = wh.events.iter().filter(|e| e.kind == "hidden").collect();
    for f in &wh.famous_sites {
        assert!(f.kind != "secret_realm" || (!f.name.is_empty() && sr_n.contains(f.name.as_str())));
    }
    for (_, _, h) in wh.hidden_slots.iter() {
        assert!(h.kind != "secret_realm" || (!h.slot.is_empty() && sr_s.contains(h.slot.as_str())));
    }
    let hc = |k| hcnt.get(k).copied().unwrap_or(0);
    let cs = |p| cp(&gd.stories, p);
    let st7 = "on_join_sect on_leave_sect on_rank_change on_known_death on_year_start on_realm_enter on_talk";
    assert_eq!((sects.len(), seen_s.len(), rh.len()), (50, 50, 54));
    assert!(rh.is_subset(&w) && !sr_n.contains("Huyền Băng Cảnh"));
    assert!(hid.len() == 5 && hid.iter().all(|e| u.contains(&e.id)));
    assert!(!al(gd, "allowed_effect_types", "dao_an") && !al(gd, "allowed_place_kinds", "thanh"));
    assert!(al(gd, "player_only_effects", "breakthrough_pill"));
    assert!(hc("interaction") == 0 && hc("on_talk") >= 43 && st7.split(' ').all(|k| hc(k) >= 8));
    assert!(cs("story_a7") >= 128 && cs("story_a7w_") >= 48 && cs("story_a7c_") >= 12);
    assert!(cs("story_a7f_") >= 6 && cs("story_a7t_") >= 4 && cb >= 259 && vw >= 390);
    assert!(cs("story_a8o_") == 6 && cs("story_a8h_") == 8 && cs("story_a8w_") == 12);
    assert!(cp(es, "st_a8") == 119 && cp(et, "ev_a8p_") == 24 && cp(eh, "ev_a8h_") == 36);
}

/// 2. 69 cast Đạo awakening stories + live runtime execution.
#[test]
fn m14_cast_dao_69_awakening_stories_and_runtime_execution() {
    let (gd, lib) = shared();
    let raw = src("design/world").read_bytes("cast_dao.json").expect("cd");
    let val = parse_json_strict(&raw, "cast_dao.json").expect("json");
    let (b, mut cnt, mut uniq) = (&gd.events_budgets, 0usize, BTreeSet::new());
    let has_aw = |c: &EventChoiceDef| cfx(c).any(|fx| ds(fx, "type") == "npc_dao_awaken");
    for (k, info) in val["daos"].as_object().expect("daos") {
        if info.get("start_state").and_then(Value::as_str) == Some("scripted") {
            cnt += 1;
            let sk = format!("story_dao_awaken_{k}");
            let ek = format!("st_dao_awaken_{k}");
            let st = gd.stories.get_by_key(&sk).expect(k);
            let ev = gd.story_events.get_by_key(&ek).expect(k);
            let (osc, s0) = (st.scopes.get("other").expect("other"), &st.stages[0]);
            assert!(gd.world_history.people.get_by_key(k).is_some() && uniq.insert(&st.name));
            assert!(st.once_per_world && !st.npc_capable && st.items_max == 0);
            assert!((st.budget_mult - 1.5).abs() < 1e-3 && st.timeout_seasons == 16);
            assert_eq!((ds(osc, "mode"), ds(osc, "key")), ("cast_key", k.as_str()));
            assert!(st.required_living_scopes == ["other"] && st.stages.len() == 1);
            assert!(
                s0.id == "s1_awakening" && ds(&s0.conditions, "type") == "npc_has_scripted_dao"
            );
            assert!(ev.title.chars().count() <= b.max_title_chars as usize);
            assert!(ev.text.chars().count() <= b.max_text_chars as usize);
            assert!(ev.choices.iter().any(has_aw));
        }
    }
    assert_eq!(cnt, 69);

    let run = |a: [&str; 4], ch: usize, seed: u64| {
        let mut db = world(2, a[2]);
        let mut npc: PersonRecord =
            fj(r#"{"id":"p2","alive":true,"realm_index":2,"location_id":"l1","sect_id":"s1"}"#);
        (npc.name, npc.cast_key) = (a[1].into(), Some(a[0].into()));
        npc.scripted_dao = Some(json!({"way_id": a[3], "awakened": false}));
        db.upsert_person(pid(2), npc);
        let mut eng = EventEngine::new(lib.clone(), EventEngineConfig::default());
        let (c, mut rng) = (ctx(1205, 1, seed), GodotPcg32::from_seed(seed));
        let lv = raise_hook_with_engine(&mut db, &mut eng, "on_talk", "p1", "p2", &c).expect("aw");
        let out = eng.resolve_event_with_gd(&mut db, Some(gd), &mut rng, &lv, ch, &c);
        assert!(out.ok);
        let sid = &lv.story_instance_id;
        let st = db.event_store.stories.get(sid).expect("s").status.clone();
        (db, lv, out.lines, st)
    };
    let a1 = ["nguy_tram_am", "Ngụy Trầm Âm", "minh_loan", "cam"];
    let (db1, lv1, l1, st1) = run(a1, 1, 9010);
    let p2 = db1.people.get(pid(2)).expect("p2");
    assert!(lv1.template_id == "st_dao_awaken_nguy_tram_am" && !lv1.text.contains('{'));
    assert!(l1.iter().any(|s| s.contains("npc_dao_awaken")) && st1 == "done");
    assert!(ways_of(p2).iter().any(|w| w == "cam") && p2.canonical_dao.as_deref() == Some("cam"));

    let a2 = ["dien_phong_nien", "Điền Phong Niên", "phuong_minh", "bo_de"];
    let (db2, lv2, _, st2) = run(a2, 2, 9020);
    let fl = "story_dao_awaken_dien_phong_nien.abandoned";
    let ab = has_flag_active(&db2, &lv2.story_instance_id, fl, 4821);
    assert!(ways_of(db2.people.get(pid(2)).expect("p2")).is_empty() && ab && st2 == "failed");
}

/// 3. Expansion-2 Dao World Content (pulse, 10 lineage / 20 events, 301 way trials) & glimpse RNG.
#[test]
fn m14_player_dao_world_content_and_glimpse_determinism() {
    let (gd, _) = shared();
    let (et, eh) = (&gd.events_templates.templates, &gd.events_hooks.templates);
    let es = &gd.story_events;
    let p = et.get_by_key("ev_dao_glimpse_natural_pulse").expect("p");
    let has_gl = |chs: &[EventChoiceDef], cat: &str| {
        chs.iter().any(|c| {
            c.success.effects.iter().any(|f| {
                ds(f, "type") == "dao_glimpse"
                    && (cat.is_empty() || ds(f, "preferred_category") == cat)
            })
        })
    };
    assert!(p.kind == "pulse" && !p.npc_capable);
    assert!(ds(&p.conditions, "type") == "player_can_glimpse_way" && has_gl(&p.choices, ""));
    assert!(cp(&gd.stories, "story_dao_lineage_") == 10 && cp(es, "st_dao_lineage_") == 20);
    for c in "arms arts companion craft defense element heaven life rules soul".split(' ') {
        let sk = format!("story_dao_lineage_{c}");
        let ek = format!("st_dao_lineage_{c}_2");
        let st = gd.stories.get_by_key(&sk).expect(c);
        let e2 = es.get_by_key(&ek).expect(c);
        assert!(!st.npc_capable && st.stages.len() == 2 && has_gl(&e2.choices, c));
    }
    let it = eh.iter().filter(|x| x.1.starts_with("ev_dao_trial_"));
    let trs: BTreeMap<_, _> = it.map(|x| (x.1, x.2)).collect();
    assert_eq!((gd.dao_ways.len(), trs.len()), (301, 301));
    for (_, wid, _) in gd.dao_ways.iter() {
        let tr = trs[format!("ev_dao_trial_{wid}").as_str()];
        let (mut g, mut r, mut sl, mut unc) = (false, false, false, 0);
        for ch in &tr.choices {
            let sc = &ch.show_conditions;
            unc += usize::from(*sc == DataVal::Null || sc.as_map().is_some_and(OrdMap::is_empty));
            let (st, sw) = (ds(sc, "type"), ds(sc, "way_id"));
            for fx in &ch.success.effects {
                let ft = ds(fx, "type");
                let pw = fx.get("preferred_ways").and_then(DataVal::as_list);
                let pf = pw.is_some_and(|l| l.iter().any(|v| v.as_str() == Some(wid)));
                let amt = fx.get("amount").and_then(DataVal::as_i64).unwrap_or(0);
                g |= ft == "dao_glimpse" && st == "player_can_glimpse_way" && sw == wid && pf;
                r |= ft == "tree_point" && st == "player_has_way" && sw == wid && amt >= 1;
                sl |=
                    ft == "treasure" && ds(fx, "treasure") == "dao_slip" && ds(fx, "way_id") == wid;
            }
        }
        assert!(!tr.npc_capable && tr.once_per_life && g && r && sl && unc >= 2);
    }
    let cat = DaoWayCatalog::from_game_data(gd).expect("cat");
    let (mut st, sig) = (WayCharState::default(), BuildSignals::default());
    (st.id, st.realm_index) = ("p_off".into(), 2);
    st.root.elements.insert("hoa".into(), 45.0);
    st.root.elements.insert("kim".into(), 45.0);
    let ext = GodotPcg32::from_seed(77701);
    let b = ext.state();
    let o1 = glimpse_offers(&cat, &st, &sig, gd, "seed_exp2", 0, "");
    let o2 = glimpse_offers(&cat, &st, &sig, gd, "seed_exp2", 0, "");
    let ob = glimpse_offers(&cat, &st, &sig, gd, "seed_exp2", 1, "arms");
    let uniq = o1.iter().collect::<BTreeSet<_>>().len() == o1.len();
    assert!(o1 == o2 && o1.len() >= 3 && ob.len() == o1.len() + 1 && uniq && ext.state() == b);
}

/// 4. `MP-35a` bilingual VWL lock hints (`<= 120` chars), zero `{token}` mismatches & legacy ratio.
#[test]
fn m14_narrative_bilingual_lock_hints_tokens_and_legacy_ratio() {
    let (gd, _) = shared();
    let (s, se) = (src("assets/data"), &gd.story_events);
    let eh = &gd.events_hooks.templates;
    let (mut ldv, mut lde, mut vwl) = (L10nOverlayLoader::new(), L10nOverlayLoader::new(), 0usize);
    for dom in ["events_stories", "events_hooks", "quest_templates"] {
        let fv = ldv.load_domain(&s, Locale::Vi, dom).expect(dom);
        let fe = lde.load_domain(&s, Locale::En, dom).expect(dom);
        let vi = fv.entries.get("records").expect("vi");
        let en = fe.entries.get("records").expect("en");
        eq_toks(vi, en);
        if dom != "quest_templates" {
            let pairs: Vec<_> = if dom == "events_stories" {
                se.iter().map(|x| (x.1, &x.2.choices[..])).collect()
            } else {
                eh.iter().map(|x| (x.1, &x.2.choices[..])).collect()
            };
            for (eid, chs) in pairs {
                for (ci, ch) in chs.iter().enumerate() {
                    if ch.visible_when_locked {
                        vwl += 1;
                        let (hv, he) = (ch.lock_hint_vi.trim(), ch.lock_hint_en.trim());
                        assert!(!hv.is_empty() && !he.is_empty());
                        assert!(hv.chars().count() <= 120 && he.chars().count() <= 120);
                        for (rm, w) in [(vi, hv), (en, he)] {
                            let ca = rm.get(eid).and_then(|r| r.get("choices"));
                            let c = ca.and_then(DataVal::as_list).and_then(|a| a.get(ci));
                            if let Some(c) = c {
                                assert_eq!(ds(c, "lock_hint"), w);
                            }
                        }
                    }
                }
            }
        }
    }
    let (mut a7, mut lg, mut nb) = ((0.0, 0usize), (0.0, 0usize), (0.0, 0usize));
    let sk = "ev_a8p_ ev_insect_swarm_ ev_p3_high_realm_";
    for (_, tid, t) in gd.events_templates.templates.iter() {
        let w = f64::from(t.weight);
        if tid.starts_with("ev_a7p_") {
            a7 = (a7.0 + w, a7.1 + 1);
        } else if !sk.split(' ').any(|p| tid.starts_with(p)) {
            lg = (lg.0 + w, lg.1 + 1);
            if t.extra_requires.get("requires_bottleneck") != Some(&DataVal::Bool(true)) {
                assert!((3.0..=8.0).contains(&w));
                nb = (nb.0 + w, nb.1 + 1);
            }
        }
    }
    let avg = a7.0 / a7.1 as f64;
    let r_ok = (lg.0 / lg.1 as f64) / avg <= 2.0 && (nb.0 / nb.1 as f64) / avg <= 2.0;
    assert!(vwl >= 640 && (a7.1, lg.1) == (138, 32) && r_ok);
}

/// 5. Conditions AST, `player_has_way`/`player_can_glimpse_way`, Formula B weights & budgets.
#[test]
fn m14_conditions_ast_ways_weights_and_budgets() {
    let (gd, _) = shared();
    let (mut db, z) = (world(1, "tung_dao"), NonZeroU32::MIN);
    db.sects.get_mut(SectId::new(z)).expect("s1").wars = Some(j(r#"["s_enemy"]"#));
    let l1 = db.places.get_mut(PlaceId::new(z)).expect("l1");
    l1.kind = Some("gorge".into());
    l1.extras.insert("biome".into(), json!("desert"));
    let p = db.people.get_mut(pid(1)).expect("p1");
    (p.sect_id, p.sect_rank, p.traits) = (None, None, vec![json!("sword_heart")]);
    p.extras.insert("travel_mode".into(), json!("wilderness"));
    db.upsert_person(pid(2), fj(r#"{"id":"p2","name":"Mạc Quy Khư","alive":true,"realm_index":4,"location_id":"l1","cast_key":"mac_quy_khu","ways_unlocked":["kiem"]}"#));

    let evc = |d: &WorldDb, c: &Condition, st: Option<&str>, a: i64| {
        evaluate_condition(c, &build_env(d, "p1", "p2", st, 1202, 2, a), d)
    };
    let c05 = convert_condition(&DataVal::from_json(&j(
        r#"{"type":"all","items":[{"type":"realm_min","value":"truc_co"},{"type":"not","item":{"type":"has_flag","scope":"root","flag":"X"}},{"type":"any","items":[{"type":"place_kind","value":"peak"},{"type":"place_kind","value":"gorge"}]}]}"#,
    )));
    let hs_pl = r#"{"scope":"root","value":true}"#;
    assert!(evc(&db, &c05, None, 10) && !chk(&db, "p1", "p2", "has_sect", hs_pl));
    flag(&mut db, "p1", "X", 14);
    assert!(!evc(&db, &c05, None, 13) && evc(&db, &c05, None, 14));
    db.event_store.expire_flags(14);
    assert!(!has_flag_active(&db, "p1", "X", 10));

    let p = db.people.get_mut(pid(1)).expect("p1");
    (p.sect_id, p.sect_rank) = (Some("s1".into()), Some("noi_mon".into()));
    let h1 = r#"{"scope":"root","hook":"event:sword_challenge"}"#;
    let h2 = r#"{"scope":"root","hook":"event:gambling_debt"}"#;
    for (ct, pl, want) in [
        ("sect_rank_min", r#"{"value":"ngoai_mon"}"#, true),
        ("sect_at_war", r#"{"value":true}"#, true),
        ("has_event_hook", h1, true),
        ("has_event_hook", h2, false),
        ("biome", r#"{"value":"desert"}"#, true),
        ("travel_mode", r#"{"value":"wilderness"}"#, true),
    ] {
        assert_eq!(chk(&db, "p1", "p2", ct, pl), want);
    }
    let mut neg = None;
    for ch in &gd
        .story_events
        .get_by_key("st_a8h_02_3a")
        .expect("a8")
        .choices
    {
        let c = convert_condition(&ch.show_conditions);
        if format!("{c:?}").contains("st_a8h02_page_burned") {
            neg = Some(c);
            break;
        }
    }
    let neg = neg.expect("neg");
    assert!(evc(&db, &neg, Some("st_n"), 100));
    flag(&mut db, "st_n", "st_a8h02_page_burned", -1);
    assert!(!evc(&db, &neg, Some("st_n"), 100));

    let nd = |k| &gd.dao_ways.get_by_key(k).expect(k).nodes;
    let kn = nd("kiem").iter().find(|n| n.kind_name == "capstone");
    let kcap = kn.expect("kc").local_id;
    let hoa: Vec<_> = nd("hoa").iter().map(|n| n.local_id).collect();
    let pt = nd("phan_than");
    let an = pt
        .iter()
        .find(|n| n.effect.as_deref() == Some("The Avatar Walks"));
    let av = an.expect("av").local_id;
    let p = db.people.get_mut(pid(1)).expect("p1");
    (p.realm_index, p.ways_unlocked) = (3, Some(j(r#"["kiem","dao_arm","hoa"]"#)));
    p.way_nodes_open = Some(json!({"kiem": [0, kcap], "dao_arm": [0], "hoa": hoa}));
    p.linh_can = Some(j(r#"{"elements":{"hoa":29},"variants":{},"road":{}}"#));
    for (r, pl, want) in [
        ("p1", r#"{"way_id":"kiem","state":"keystoned"}"#, true),
        ("p1", r#"{"way_id":"dao_arm","state":"glimpsed"}"#, true),
        ("p1", r#"{"way_id":"hoa","state":"mastered"}"#, true),
        ("p1", r#"{"category":"arms","min_count":2}"#, true),
        ("p1", r#"{"way_id":"thuy"}"#, false),
        ("p1", r#"{"way_id":"thuy","value":false}"#, true),
        ("p2", r#"{"way_id":"kiem"}"#, false),
    ] {
        assert_eq!(chk(&db, r, "", "player_has_way", pl), want);
    }
    let (wk, wh) = (r#"{"way_id":"kiem"}"#, r#"{"way_id":"hoa"}"#);
    let gl = |d: &WorldDb, r, pl| chk(d, r, "", "player_can_glimpse_way", pl);
    assert!(!gl(&db, "p2", wk));
    let p = db.people.get_mut(pid(1)).expect("p1");
    (p.realm_index, p.ways_unlocked, p.way_glimpses_used) = (0, Some(j("[]")), Some(j("{}")));
    assert!(!gl(&db, "p1", wk));
    db.people.get_mut(pid(1)).expect("p1").realm_index = 1;
    assert!(gl(&db, "p1", wk) && !gl(&db, "p1", wh));
    let p = db.people.get_mut(pid(1)).expect("p1");
    p.linh_can = Some(j(r#"{"elements":{"hoa":30},"variants":{},"road":{}}"#));
    assert!(gl(&db, "p1", wh));
    db.people.get_mut(pid(1)).expect("p1").way_glimpses_used = Some(j(r#"{"1":true}"#));
    assert!(!gl(&db, "p1", wk));
    let p = db.people.get_mut(pid(1)).expect("p1");
    (p.realm_index, p.ways_unlocked) = (4, Some(j(r#"["phan_than","moc","tho","thuy"]"#)));
    p.way_nodes_open = Some(json!({"phan_than": [0, av], "moc": [0], "tho": [0], "thuy": [0]}));
    p.way_glimpses_used = Some(j(r#"{"1":true,"2":true,"3":true,"4":true}"#));
    assert!(gl(&db, "p1", wk));

    let wm = |conditions, factor| WeightMod { conditions, factor };
    let eb = build_env(&db, "p1", "", None, 1202, 0, 8);
    let wt = |mods| {
        let mut t = ev_t("w", 5.0, 0);
        t.gates.weight_mods = mods;
        eligible_weight(&db, &t, &eb)
    };
    let m1 = vec![
        wm(Condition::MinRealm { value: 1 }, 2.0),
        wm(Condition::MinRealm { value: 2 }, 1.5),
        wm(Condition::Always, 1.5),
        wm(Condition::MinRealm { value: 5 }, 9.0),
    ];
    assert!((wt(m1) - 22.5).abs() < 1e-6 && wt(vec![wm(Condition::Always, 0.0)]) == 0.0);
    assert!((wt(vec![wm(Condition::Always, 2.0); 5]) - 50.0).abs() < 1e-6);

    let mut subs = OrdMap::new();
    subs.insert("npc".into(), "Mạc Quy Khư".into());
    subs.insert("place".into(), "Quy Khư Đảo".into());
    let rt = render_text("Tại {place}, gặp {npc}.", &subs);
    let t_cd = ev_t("ev_cd", 0.0, 8);
    mark_template_fired(&mut db, &t_cd, "p1", 10);
    note_season_event(&mut db, "p1", 20);
    assert!(!rt.contains('{') && rt.contains("Mạc Quy Khư"));
    assert!(!pacing_allows(&db, &t_cd, "p1", 17) && pacing_allows(&db, &t_cd, "p1", 18));
    assert_eq!(season_event_count(&db, "p1", 20), 1);

    let facts = &story_data().facts;
    for (kv, w) in [(0.0, 0.75), (100.0, 1.25), (140.0, 1.45)] {
        let p: PersonRecord = fj(&format!(r#"{{"thien_phu":{{"khi_van":{kv}}}}}"#));
        assert!((fortune_ceiling_mult(facts, Some(&p)) - w).abs() < 1e-6);
    }
    let (mut dbb, mut blib) = (world(1, "alpha"), TemplateLibrary::default());
    let (mut st, mut sg) = (StoryTemplate::default(), StoryStage::default());
    (st.id, st.name, st.budget_mult, st.items_max) = ("st_b".into(), "B".into(), 1.5, 2);
    (sg.id, sg.event_id) = ("s0".into(), "ev_b".into());
    st.stages.push(sg);
    blib.insert_story(st);
    let mut beng = EventEngine::new(blib, EventEngineConfig::default());
    let (empty, mut rng) = (OrdMap::new(), GodotPcg32::from_seed(42));
    let rs = StartStoryRequest {
        story_id: "st_b",
        root_id: "p1",
        scopes: &empty,
        is_quest: false,
        year: 1205,
        season: 0,
        abs_season: 4820,
    };
    let sr = beng.start_story(&mut dbb, &rs);
    let mut pay = |d: &mut WorldDb, amt: f64, abs: i64| {
        let (mut ch, mut ev) = (EventChoice::default(), LiveEvent::default());
        (ch.label, ch.on_success.text) = ("T".into(), "ok".into());
        ch.on_success.effects.push(EventEffect::StonesDelta {
            amount: amt,
            cause: "commons".into(),
        });
        (ev.template_id, ev.root_id, ev.place_id) = ("ev_b".into(), "p1".into(), "l1".into());
        (ev.story_instance_id, ev.choices) = (sr.instance_id.clone(), vec![ch]);
        let _ = resolve_choice_with_gd(d, Some(gd), &mut rng, &ev, 0, 1205, abs);
    };
    let bal = |d: &WorldDb| d.ledger.balance(&Holder::Player);
    let b0 = bal(&dbb);
    pay(&mut dbb, 1000.0, 4820);
    let g1 = bal(&dbb) - b0;
    pay(&mut dbb, 600.0, 4820);
    let g2 = bal(&dbb) - b0;
    dbb.people.get_mut(pid(1)).expect("p1").realm_index = 2;
    let bkd = bal(&dbb);
    pay(&mut dbb, 10_000.0, 4821);
    let g3 = bal(&dbb) - bkd;
    assert!(sr.ok && (g1 - 630.0).abs() < 1e-3 && (g2 - 945.0).abs() < 1e-3);
    assert!((g3 - 5250.0).abs() < 1e-2);
}

/// 6. Hook wiring: `on_talk` cast story & guard, `on_season_start` closed-door skip, `on_known_death`.
#[test]
fn m14_hook_wiring_on_talk_season_start_and_known_death() {
    let (gd, lib) = shared();
    let mut db = world(1, "");
    db.upsert_person(pid(2), fj(r#"{"id":"p2","name":"Mạnh Dã Vũ","alive":true,"realm_index":1,"location_id":"l1","cast_key":"manh_da_vu","met_player":true,"attitude":20}"#));
    let mut eng = EventEngine::new(lib.clone(), EventEngineConfig::default());
    let c0 = ctx(1205, 0, 5101);
    let ev1 = raise_hook_with_engine(&mut db, &mut eng, "on_talk", "p1", "p2", &c0).expect("manh");
    let st = db.event_store.active_stories();
    assert!(st.iter().any(|s| s.story_id == "story_cast_manh_da_vu"));
    let dup = raise_hook_with_engine(&mut db, &mut eng, "on_talk", "p1", "p2", &c0);
    assert!(ev1.story_id == "story_cast_manh_da_vu" && ev1.template_id == "st_mdv_1");
    assert!(dup.is_none_or(|e| e.story_id != "story_cast_manh_da_vu"));

    let one = |hk: &str, tid: &str| {
        let mut l = TemplateLibrary::default();
        l.hook_events
            .insert(tid.into(), lib.get_event(tid).expect(tid).clone());
        l.register_hook(hk, tid);
        EventEngine::new(l, EventEngineConfig::default())
    };
    let ov_eng = one("on_talk", "ev_ov_r02");
    let ov = (1..=30u64)
        .find_map(|s| raise_hook(&mut db, &ov_eng, "on_talk", "p1", "p2", &ctx(1206, 0, s)))
        .expect("ov");
    assert!(!ov.title.contains('{') && !ov.text.contains('{'));

    let hk_ss = gd.events_hooks.hooks.get("on_season_start");
    let ss = hk_ss
        .and_then(|v| v.get("chance"))
        .and_then(DataVal::as_f64);
    let hits = (0..100u32)
        .filter(|&i| {
            let mut w = world(2, "alpha");
            let c = ctx(1300 + i as i32, i % 4, 51030 + u64::from(i));
            raise_hook(&mut w, &eng, "on_season_start", "p1", "", &c).is_some()
        })
        .count();
    assert!(ss == Some(0.25) && hits > 0 && hits < 60);

    let mut cd = world(2, "alpha");
    let p = cd.people.get_mut(pid(1)).expect("p1");
    p.extras.insert("closed_door".into(), json!(true));
    let cfg = EventEngineConfig {
        pulse_base: 1.0,
        ..Default::default()
    };
    let mut cd_eng = EventEngine::new(lib.clone(), cfg);
    for i in 0..20u32 {
        let mut rng = GodotPcg32::from_seed(5103 + u64::from(i));
        let mut c = ctx(1210 + i as i32, 1, 5103 + u64::from(i));
        assert!(roll_player_pulse(&mut cd, &cd_eng, pid(1), &mut rng, &c).is_none());
        clear_pending_event(&mut cd);
        let _ = deliver_player_event(&mut cd, &mut cd_eng, pid(1), &mut rng, &mut c, false);
        assert!(!has_pending_event_in_world(&cd));
    }

    let mut kd = world(1, "");
    kd.upsert_person(pid(3), fj(r#"{"id":"p3","name":"Thẩm Thanh Lan","alive":false,"realm_index":1,"location_id":"l1"}"#));
    for tid in ["ev_a7h_29", "ev_hook_known_death_tidings"] {
        let ke = one("on_known_death", tid);
        let ev = (1..=20u64)
            .find_map(|s| raise_hook(&mut kd, &ke, "on_known_death", "p1", "p3", &ctx(1220, 0, s)))
            .expect(tid);
        assert!(ev.log.contains("Thẩm Thanh Lan") && !ev.log.contains('{'));
        assert!(!ev.title.contains('{') && !ev.text.contains('{'));
    }
}
