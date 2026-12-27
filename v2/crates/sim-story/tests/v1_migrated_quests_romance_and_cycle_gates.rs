//! Wave 15 M17 — Migrated v1 GdUnit4 invariants: Quests, Interactions, DialogueVoice,
//! Romance structural gates, Dao Lineages, and Cycles 4–12 emergent-sim coherence gates.

use serde::{Serialize, de::DeserializeOwned};
use serde_json::{Value, json};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SectId, gmath};
use sim_data::{
    DataVal, FsAssetSource, GameData, L10nOverlay, L10nOverlayLoader, Locale, PersonRecord,
    QuestRecord,
};
use sim_rules::{interaction_rules as ir, text};
use sim_state::{Holder, MarketKey, MoneyCause, WorldDb};
use sim_story::agency::{
    ambition, arcs, colocation, dao_lineages as dl, dynamic_ages as da, milestones, tier_cadence,
    travel::TravelCostMatrix,
};
use sim_story::cast_life::marriages::can_pair_marry_ex;
use sim_story::data_cache::{install_from_game_data, load_and_install_dialogue_overlays};
use sim_story::interaction::{dialogue_voice as dv, verbs};
use sim_story::quests::{self, generator};
use sim_world::{memories as mem, sects::members, tick_ctx::TickCtx, ties};
use std::collections::{BTreeMap, BTreeSet};
use std::{num::NonZeroU32, path::PathBuf, sync::OnceLock};
type Ov = Option<L10nOverlay>;
type Env = (GameData, text::DialogueOverlays, Ov, Ov);
const BP: &str = r#""alive":true,"realm_index":1,"age":28.0,"gender":"male","location_id":"l1","sect_id":"s1","marital_status":"single","attitude":0,"met_player":true,"thien_phu":{"mi_luc":50.0,"khi_van":50.0}"#;
const BS: &str = r#""status":"active","kind":"great","alignment":"chinh","marriage_policy":"open","hq_place_id":"l1""#;
const BL: &str = r#""region_id":"r1","kind":"town","tile":[10.0,10.0]"#;
const BQ: &str = r#"{"player_id":"p1","status":"active","source":"person","issuer_id":"p2","sect_id":"s1","place_id":"l1","stage":0,"total_stages":1,"deadline_season":4820}"#;
fn nz(n: u32) -> NonZeroU32 {
    NonZeroU32::new(n).unwrap_or(NonZeroU32::MIN)
}
fn pid(n: u32) -> PersonId {
    PersonId::new(nz(n))
}
fn j(s: &str) -> Value {
    serde_json::from_str(s).unwrap_or_default()
}
fn has(v: &[String], s: &str) -> bool {
    v.iter().any(|x| x == s)
}
fn gp(d: &WorldDb, n: u32) -> &PersonRecord {
    static DEF: OnceLock<PersonRecord> = OnceLock::new();
    let f = || DEF.get_or_init(PersonRecord::default);
    d.people.get(pid(n)).unwrap_or_else(f)
}
fn wl<'a>(d: &'a WorldDb, k: &str) -> &'a Value {
    static NULL: Value = Value::Null;
    let w = d.world.w_world_ledgers.as_ref();
    w.and_then(|m| m.get(k)).unwrap_or(&NULL)
}
fn om<V>(it: impl IntoIterator<Item = (&'static str, V)>) -> OrdMap<String, V> {
    it.into_iter().map(|(k, v)| (k.into(), v)).collect()
}
fn jv<T: DeserializeOwned + Default>(mut v: Value, x: &str) -> T {
    if let (Value::Object(m), Value::Object(e)) = (&mut v, j(x)) {
        m.extend(e);
    }
    serde_json::from_value(v).unwrap_or_default()
}
fn dm<T: Serialize + DeserializeOwned + Default>(x: &str) -> T {
    jv(serde_json::to_value(T::default()).unwrap_or_default(), x)
}
fn env() -> &'static Env {
    static CELL: OnceLock<Env> = OnceLock::new();
    CELL.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let src = FsAssetSource::new(&dir, None);
        let gd = GameData::load(&src).unwrap_or_default();
        install_from_game_data(&gd);
        let ov = load_and_install_dialogue_overlays(&src).unwrap_or_default();
        let mut l = L10nOverlayLoader::new();
        let mut f = |loc| l.load_domain(&src, loc, "prose_composer").ok().cloned();
        (gd, ov, f(Locale::En), f(Locale::Vi))
    })
}
fn ap(d: &mut WorldDb, n: u32, x: &str) {
    let b = format!(r#"{{"id":"p{n}","name":"P{n}",{BP}}}"#);
    d.upsert_person(pid(n), jv(j(&b), x));
}
fn mp<'a>(d: &'a mut WorldDb, n: u32, x: &str) -> &'a mut WorldDb {
    let v = serde_json::to_value(gp(d, n)).unwrap_or_default();
    d.upsert_person(pid(n), jv(v, x));
    d
}
fn as_(d: &mut WorldDb, n: u32, x: &str) {
    let b = format!(r#"{{"id":"s{n}","key":"s{n}","name":"Tông {n}",{BS}}}"#);
    d.upsert_sect(SectId::new(nz(n)), jv(j(&b), x));
}
fn al(d: &mut WorldDb, n: u32, x: &str) {
    let b = format!(r#"{{"id":"l{n}","name":"Trấn {n}",{BL}}}"#);
    d.upsert_place(PlaceId::new(nz(n)), jv(j(&b), x));
}
fn mk_db(pl: Option<&str>) -> WorldDb {
    let mut d = WorldDb::default();
    d.world.w_clock = Some(om([("year", json!(1200)), ("season", json!(0))]));
    al(&mut d, 1, "{}");
    al(&mut d, 2, r#"{"tile":[90.0,10.0]}"#);
    as_(&mut d, 1, r#"{"key":"thien_xu"}"#);
    as_(&mut d, 2, r#"{"alignment":"ma","hq_place_id":"l2"}"#);
    if let Some(x) = pl {
        ap(&mut d, 1, r#"{"name":"Hàn Lập","is_player":true}"#);
        mp(&mut d, 1, x).ledger.set_player_id_raw(Some(pid(1)));
    }
    d
}
fn pq(d: &mut WorldDb, id: &str, x: &str) {
    let rec = QuestRecord {
        id: id.into(),
        fields: jv(j(BQ), x),
    };
    d.quests.insert(id.into(), rec);
}
fn vr(d: &mut WorldDb, a: u32, b: u32, v: &str, s: i64) -> (bool, String) {
    let m = verbs::InteractMeta {
        param: None,
        year: 1200,
        season: 0,
        abs_season: s,
        locale: "en",
    };
    let o = verbs::interact_npc_with_gd(d, &env().0, pid(a), pid(b), v, &m);
    (o.ok, o.reason)
}
fn pdl(d: &mut WorldDb, a: u32, b: u32, s: i64, rekindled: bool) -> bool {
    let o = ties::ties_pin::DaoLuOpts {
        authored: true,
        rekindled,
        ..Default::default()
    };
    ties::ties_pin::pin_dao_lu_ex(d, pid(a), pid(b), s, o)
}
fn pk(d: &mut WorldDb, a: u32, b: u32, k: &str, s: i64) -> bool {
    ties::ties_pin::add_pinned_checked(d, pid(a), pid(b), k, s, false, true)
}

#[test]
fn m17_p1_quests_lint_formulas_hostility_and_caps() {
    let gd = &env().0;
    let cfg = &gd.quest_rules.config;
    assert!(gd.quest_templates.len() >= 200);
    let gf = |k: &str| cfg.get(k).and_then(DataVal::as_f64).unwrap();
    let gi = |k: &str| cfg.get(k).and_then(DataVal::as_i64);
    let hw = |s: &str, w: &str| s.split(' ').any(|x| x == w);
    let tmax = gi("template_travel_max").unwrap_or(4);
    let tiers = cfg.get("tiers").unwrap();
    let (mut tc, mut sk, mut miss_n) = (BTreeMap::new(), BTreeSet::new(), 0usize);
    for (_, _, t) in gd.quest_templates.iter() {
        *tc.entry(t.tier.as_str()).or_insert(0usize) += 1;
        assert!(!t.stages.is_empty());
        let (mut rn, mut wsum) = (0usize, 0_i64);
        for s in &t.stages {
            let k = s.kind.as_str();
            assert!(hw("visit deliver defeat craft mission reach event", k));
            sk.insert(k);
            rn += usize::from(k == "reach");
            let pr = s.extra.get("presence").and_then(DataVal::as_str);
            assert!(k != "mission" || matches!(pr, Some("field" | "remote")));
            miss_n += usize::from(k == "mission");
            wsum += i64::from(s.window.unwrap_or(0));
        }
        let tv = tiers.get(&t.tier).and_then(|v| v.get("deadline_max"));
        let dmax = tv.and_then(DataVal::as_i64).unwrap_or(40);
        assert!(rn <= 1 && (wsum == 0 || wsum + tmax <= dmax));
        assert!(t.offer_kinds.iter().all(|o| hw("board person sect", o)));
        assert!(!has(&t.offer_kinds, "board") || !matches!(t.tier.as_str(), "major" | "legendary"));
        let mut p_ok = false;
        for o in &t.outcomes {
            let pr = hw("offerer offerer_ties offerer_sect player", &o.role);
            assert!(pr || hw("adversary adversary_ties adversary_sect", &o.role));
            assert!(hw("wealth standing injury rank death", &o.effect));
            p_ok |= o.on == "completed" && pr;
        }
        assert!(!has(&t.offer_kinds, "person") || t.outcomes.is_empty() || p_ok);
    }
    assert!(tc["errand"] >= 6 && tc["ordinary"] >= 6 && tc["major"] >= 6 && tc["legendary"] >= 6);
    let chk = |k, lo, hi| (lo..=hi).contains(&gf(k));
    assert!(sk.len() == 7 && miss_n >= 100 && chk("stage_reward_share", 0.2, 0.4));
    assert!(chk("slack", 0.3, 1.0) && chk("quest_boon_w", 4.0, 12.0));
    assert!(chk("quest_gain_cap_w", 24.0, 60.0) && (0..=8).contains(&gi("stage_hold").unwrap()));
    assert!((gf("tree_point_w") - 2.58).abs() < 1e-6 && gi("fail_relationship_floor") == Some(-29));
    assert!(gi("offers_per_season") == Some(3) && gi("board_major_rumor_leads_max") == Some(1));
    let wsh = cfg.get("war_quest_warscore_shift").unwrap();
    let wv = |t| wsh.get(t).unwrap().as_i64();
    assert!(wv("errand") == Some(3) && wv("ordinary") == Some(5) && wv("major") == Some(8));
    let m = gd.session_actions.sections.get("mission").unwrap();
    let base = m.get("sect_base_income").unwrap().as_f64().unwrap();
    let scs = m.get("income_realm_scale").unwrap();
    let per = &gd.events_budgets.per_realm;
    let gr = |sl, er0: f64, ir0: f64| {
        let er = per.get(sl).unwrap().get("linh_thach_max").unwrap();
        let sc = scs.get(sl).unwrap().as_f64().unwrap();
        (er.as_f64().unwrap() - er0).abs() < 1e-6 && (gmath::roundf(base * sc) - ir0).abs() < 1e-6
    };
    assert!(gr("luyen_khi", 80.0, 10.0) && gr("truc_co", 600.0, 80.0));
    assert!(gr("ket_dan", 5e3, 600.0) && gr("nguyen_anh", 4e4, 4e3) && gr("hoa_than", 3e5, 3e4));
    let mut d = mk_db(Some("{}"));
    ap(&mut d, 2, r#"{"realm_index":2,"age":70.0}"#);
    ap(&mut d, 3, r#"{"location_id":"l2","sect_id":"s2"}"#);
    let raw = r#"{"id":"qt_ab","kind":"ordinary","title":"Hộ Vận","realm_max":4,"weight":1.0,"offer_kinds":["person"],"total_stages":2,"stage_kinds":["mission","deliver"],"stages":[{"kind":"mission","presence":"field","seasons":2,"window":4,"place_slot":"origin"},{"kind":"deliver","item_class":"linh_thach","deliver_share":0.5,"window":3,"place_slot":"origin"}]}"#;
    let tpl: generator::QuestTemplate = dm(raw);
    let mut p = generator::QuestOfferParams {
        templates: std::slice::from_ref(&tpl),
        source: "person",
        place_id: "l1",
        issuer_id: "p2",
        sect_id: "s1",
        applicant_realm: 1,
        seed: 42,
        abs_season: 4800,
        offer_idx: 1,
        exclude_template_ids: &[],
        spent_pairs: &[],
    };
    let off = generator::generate_offer(&d, &p).unwrap();
    let cap = gmath::floor(0.5 * off.budget_b + 1e-6);
    assert!(off.budget_b > 0.0 && off.deadline_span >= 4);
    assert!((off.stage_pays.iter().sum::<f64>() - off.budget_b).abs() < 1e-6);
    assert!(off.stages[1].deliver_price.is_none_or(|x| x <= cap));
    assert!(quests::accept_quest(&mut d, pid(1), &off, 4802).ok);
    let qf = &d.quests.get(&off.id).unwrap().fields;
    assert!(qf.get("deadline_season").unwrap().as_i64() == Some(4802 + off.deadline_span));
    quests::mark_quest_stage_progress(&mut d, pid(1), &off.id, 0);
    assert!(quests::advance_quest_stage(&mut d, pid(1), &off.id).ok);
    let is_m = |&i: &_| d.items.get(i).unwrap().kind.as_deref() == Some("material");
    assert!(d.items_by_owner("p1").iter().any(is_m));
    let mut leg = generator::templates_from_game_data(gd);
    leg.retain(|t| t.kind == "legendary" && has(&t.offer_kinds, "person"));
    (p.templates, p.applicant_realm, p.offer_idx) = (&leg, 0, 2);
    assert!(generator::generate_offer(&d, &p).is_none_or(|lo| lo.kind != "legendary"));
    let w_j = r#"[{"id":"w1","a":"s1","d":"s2","ws":0,"goal_threshold":30,"status":"active"},{"id":"w2","a":"s1","d":"s2","ws":0,"goal_threshold":30,"status":"active"}]"#;
    d.world.w_wars = Some(om([("wars", j(w_j))]));
    let gw = |d: &WorldDb, i: usize| {
        let w = d.world.w_wars.as_ref().unwrap().get("wars").unwrap();
        w[i]["ws"].as_i64().unwrap()
    };
    let mut wchk = |qid, t, w, exp| {
        let s = format!(r#"{{"template_id":"qt_p3_war_r","kind":"{t}","war_id":"{w}","stage":1}}"#);
        pq(&mut d, qid, &s);
        let b = gw(&d, 0);
        assert!(quests::deliver_quest(&mut d, pid(1), qid, 4802).ok && gw(&d, 0) - b == exp);
    };
    wchk("qw_e", "errand", "w1", 3);
    wchk("qw_o", "ordinary", "w1", 5);
    wchk("qw_m", "major", "w1", 8);
    wchk("qw_x", "major", "w_bad", 0);
    assert!(gw(&d, 1) == 0);
    let rd = |x, to| format!(r#"{{"tile":[{x}.0,0.0],"links":[{{"to":"{to}","kind":"road"}}]}}"#);
    al(&mut d, 1, &rd(0, "l2"));
    al(&mut d, 2, &rd(54, "l1"));
    al(&mut d, 3, r#"{"region_id":"r2","kind":"island"}"#);
    let e = |t| TravelCostMatrix::from_db(&d).eta_seasons("l1", t, 0, 12);
    assert!(e("l2") == Some(1) && e("l3").is_none());
    let mut d = mk_db(Some(r#"{"realm_index":2,"age":40.0}"#));
    ap(&mut d, 2, r#"{"realm_index":2,"attitude":-30}"#);
    ap(&mut d, 3, r#"{"sect_id":"s2"}"#);
    // `RC16-4B-P1-06`: Formula B defeat_hold requires `f_opp / f_player > fight_ratio_max` (0.35).
    ap(&mut d, 4, r#"{"sect_id":"s2","realm_index":2}"#);
    assert!(quests::ask_work(&mut d, gd, pid(1), pid(2), 7, 4800).is_none());
    let of = r#""place_id":"l1","issuer_id":"p2","deadline_season":4820,"total_stages":1"#;
    for (id, src, a0, a1) in [("q_ab", "person", -20, -29), ("q_b", "board", 10, 10)] {
        mp(&mut d, 2, &format!(r#"{{"attitude":{a0}}}"#));
        let s = format!(r#"{{"id":"{id}","source":"{src}",{of}}}"#);
        assert!(quests::accept_quest(&mut d, pid(1), &dm(&s), 4800).ok);
        assert!(quests::abandon_quest(&mut d, pid(1), id).status == "abandoned");
        assert!(gp(&d, 2).attitude == Some(json!(a1)));
    }
    let qs = r#"{"total_stages":2,"stages":[{"kind":"defeat","target_id":"p3","if_target_lost":"skip","seasons":1},{"kind":"visit","place_id":"l1","seasons":1}]}"#;
    let qd = r#"{"stages":[{"kind":"defeat","target_id":"p3","if_target_lost":"orphan"}]}"#;
    let qh = r#"{"deadline_season":4805,"stages":[{"kind":"defeat","target_id":"p4","if_target_lost":"orphan"}]}"#;
    pq(&mut d, "q_skip", qs);
    pq(&mut d, "q_drop", qd);
    pq(&mut d, "q_hold", qh);
    let orp = |d: &mut WorldDb, s| quests::reconcile_quest_orphaning(d, s);
    let o1 = orp(mp(&mut d, 3, r#"{"alive":false}"#), 4801);
    assert!(has(&o1.skipped_stage_ids, "q_skip") && has(&o1.dropped_ids, "q_drop"));
    let exp = |d: &mut WorldDb, s| has(&quests::check_quest_deadlines(d, s).expired_ids, "q_hold");
    assert!((4805..4809).all(|s| !exp(&mut d, s)) && exp(&mut d, 4809));
    let mc = MoneyCause::Custom("init".into());
    d.markets
        .insert("mk:s1".into(), dm(r#"{"id":"mk:s1","sect_id":"s1"}"#));
    let pool = Holder::Pool(MarketKey("s1".into()));
    let _ = d.ledger.mint(&pool, 50_000.0, &mc);
    mp(&mut d, 2, r#"{"alive":false,"estate_at_death":0.0}"#);
    let qi = r#"{"deadline_season":4830,"stages":[{"kind":"visit","place_id":"l1"}]}"#;
    pq(&mut d, "q_ins", qi);
    assert!(has(&orp(&mut d, 4802).dropped_ids, "q_ins"));
    let _ = d.ledger.mint(&Holder::Npc(pid(2)), 500.0, &mc);
    mp(&mut d, 2, r#"{"estate_at_death":500.0}"#);
    let qo = r#"{"total_stages":2,"deadline_season":4830,"reward_stones":200.0,"stage_pays":[100.0,100.0],"has_rare_reward":true,"rare_reward":{"type":"quest_boon","mods":[{"stat":"evade_pct","value":4.0}]},"stages":[{"kind":"mission","presence":"field","place_id":"l1","seasons":1},{"kind":"mission","presence":"field","place_id":"l1","seasons":1}]}"#;
    pq(&mut d, "q_orp", qo);
    assert!(has(&orp(&mut d, 4802).orphaned_ids, "q_orp"));
    quests::mark_quest_stage_progress(&mut d, pid(1), "q_orp", 0);
    let oo = quests::advance_quest_stage(&mut d, pid(1), "q_orp");
    assert!(oo.ok && oo.status == "completed" && (oo.stones_paid - 50.0).abs() < 1e-6);
    assert!(gp(&d, 1).quest_boons.is_none());
    mp(&mut d, 1, r#"{"quest_gain_total_w":44.0}"#);
    let rf = r#""source":"board","stage":1,"has_rare_reward":true"#;
    let rare = |d: &mut WorldDb, id, k, rr| {
        let s = format!(r#"{{{rf},"kind":"{k}","rare_reward":{rr}}}"#);
        pq(d, id, &s);
        assert!(quests::deliver_quest(d, pid(1), id, 4802).ok);
        (gp(d, 1).clone(), d.items_by_owner("p1").len())
    };
    let rb = r#"{"type":"quest_boon","mods":[{"stat":"crit_chance_pct","value":8.0}]}"#;
    let rt = r#"{"type":"tree_point","amount":1}"#;
    let ra = r#"{"type":"above_cap_item","item_class":"artifact"}"#;
    let ri = r#"{"type":"insight"}"#;
    let (p, _) = rare(&mut d, "qr_b", "major", rb);
    assert!((p.quest_gain_total_w.unwrap() - 48.0).abs() < 1e-6);
    assert!(rare(&mut d, "qr_t0", "major", rt).0.tree_points != Some(1));
    mp(&mut d, 1, r#"{"quest_gain_total_w":45.0}"#);
    assert!(rare(&mut d, "qr_t1", "major", rt).0.tree_points == Some(1));
    assert!(rare(&mut d, "qr_i2", "major", ri).0.has_insight != Some(true));
    mp(&mut d, 1, r#"{"realm_index":3}"#);
    assert!(rare(&mut d, "qr_i3", "major", ri).0.has_insight == Some(true));
    let n_it = d.items_by_owner("p1").len();
    assert!(rare(&mut d, "qr_am", "major", ra).1 == n_it);
    assert!(rare(&mut d, "qr_al", "legendary", ra).1 == n_it + 1);
}

#[test]
fn m17_p2_interactions_dialogue_vocatives_and_romance() {
    let (gd, ov, _, _) = env();
    let say = |d: &WorldDb, p: &PersonRecord, v, r, a, t: &[String]| {
        let inp = dv::BilingualLineInput {
            db: d,
            dl: &gd.npc_dialogue_lines,
            speaker: p,
            listener_id: Some(pid(1)),
            listener_name: "Lâm Phong",
            listener_realm: if t.is_empty() { 1 } else { 0 },
            verb: v,
            result: r,
            attitude: a,
            bond_ties: t,
            target_cast_key: "",
            param_text: "Linh Thạch",
            seed_key: "m17",
            locale: "vi",
        };
        let o = dv::select_dialogue_line_localized(&inp, ov, &text::DialogueExtras::default());
        (o.text_vi, o.text_en)
    };
    let b_s = "greet news about gift work teach help trade spar threaten provoke declare_enmity companion disciple brotherhood dao_lu repay";
    let exp_b: BTreeSet<_> = b_s.split(' ').collect();
    let mut d = mk_db(Some("{}"));
    ap(&mut d, 2, r#"{"name":"Tô Bình","realm_index":2}"#);
    let (npc, vi_dl) = (gp(&d, 2).clone(), &gd.npc_dialogue_lines);
    let (mut got_b, mut got_t) = (BTreeSet::new(), BTreeMap::new());
    for (_, _, v) in gd.npc_interactions.verbs.iter() {
        if v.trait_hook.is_empty() {
            got_b.insert(v.id.as_str());
        } else {
            assert!(v.trait_hook == format!("verb:{}", v.id));
            got_t.insert(v.id.as_str(), (v.source_trait.as_str(), v.side.as_str()));
        }
        let vm = vi_dl.lines.get(&v.id).unwrap();
        for rk in &v.required_results {
            assert!(!vm.get(rk).unwrap().get("generic").unwrap().is_empty());
            let (vi, en) = say(&d, &npc, &v.id, rk, 20, &[]);
            assert!(!vi.trim().is_empty() && !en.trim().is_empty());
            assert!(!vi.contains('{') && !en.contains('{'));
        }
    }
    assert!(got_b == exp_b && got_t.len() == 19 && gd.traits_meta.verb_hooks.len() == 19);
    for vh in &gd.traits_meta.verb_hooks {
        let g = |k: &str| vh.get(k).and_then(DataVal::as_str).unwrap();
        assert!(got_t[g("id")] == (g("trait"), g("side")));
    }
    let f = |x| gmath::roundf(10.0 * gmath::ln(x) / core::f64::consts::LN_2) as i64;
    let b = |at| ir::attitude_band(at, None);
    assert!(f(0.1) == -33 && f(5.0) == 23 && b(-30) == "hostile" && b(-29) == "cold");
    assert!(b(-10) == "cold" && b(-9) == "neutral" && b(10) == "warm" && b(30) == "friendly");
    assert!(b(60) == "close" && ir::trade_item_tier("treasure", 3, 2.0) == "treasure");
    mp(&mut d, 2, r#"{"attitude":25}"#);
    assert!(vr(&mut d, 1, 2, "teach", 4800) == (true, "refused".into()));
    mp(&mut d, 2, r#"{"attitude":30}"#);
    assert!(vr(&mut d, 1, 2, "teach", 4900) == (true, String::new()));
    let p1t = r#"{"traits":["demonic_path"],"thien_phu":{"mi_luc":100.0}}"#;
    mp(&mut d, 1, p1t);
    mp(&mut d, 2, r#"{"attitude":100,"traits":["honest"]}"#);
    assert!(vr(&mut d, 1, 2, "tempt", 4920).1 == "refused" && ir::can_trade_item("close", "close"));
    let mut r = dv::HaggleQuoteReq {
        base_buy: 100,
        base_sell: 80,
        haggled: true,
        exempt: false,
        item_kind: "treasure",
        item_rarity: 3,
        median_rarity: 2.0,
        attitude: 35,
    };
    assert!(dv::haggle_quote(&r).is_none());
    (r.item_kind, r.item_rarity, r.attitude) = ("herb", 1, 60);
    assert!(dv::haggle_quote(&r).is_some_and(|q| q.buy > q.sell));
    let (en_dl, en_m) = (ov.en.as_ref().unwrap(), ov.en_meta.address_mode.as_str());
    let dl_t = vec!["dao_lu".to_owned()];
    let raf = text::bilingual::resolve_address_forms_with_mode_gd;
    let addr = |band, seniority, tone, sg, lg, bt| text::AddressInput {
        band,
        seniority,
        tone,
        bond_ties: bt,
        speaker_gender: sg,
        listener_gender: lg,
        ..Default::default()
    };
    let vchk = |sg, lg, t, vw, ew| {
        let i = addr("close", "peer", t, sg, lg, &dl_t);
        let vf = raf(vi_dl, &i, "", Some(gd));
        assert!(vf.you == vw && !vf.you.to_lowercase().contains("đạo lữ"));
        assert!(raf(en_dl, &i, en_m, Some(gd)).vocative == ew);
    };
    vchk("female", "male", "gentle", "phu quân", "My husband");
    vchk("female", "male", "courteous", "lang quân", "My husband");
    vchk("male", "female", "gentle", "nương tử", "My wife");
    vchk("male", "female", "courteous", "hiền thê", "My wife");
    vchk("female", "female", "gentle", "tri kỷ", "Beloved");
    const G19: &str = "vuong_thua_dien to_nhu_dao vuong_canh_vu vuong_tinh_hoa vuong_xuan_tu vuong_tu_he tham_hai_lan yen_van_tu tham_trieu_sinh tham_bich_sa tham_lang_bo tham_dao_nhu lam_loc_minh bui_tung_anh lam_bach_moc lam_thanh_chi lam_van_loc lam_tieu_tung dinh_van_tac";
    const W36: &str = "a3_cr_12_eclipse_lanterns_lit a3_cr_18_vault_decoded a3_cr_19_demonic_front_held a5_04_phantom_market_escaped ens_eclipse_shattered ens_southern_storm_salvaged ens_starfall_vault_shared ens_starfall_vault_claimed ens_autumn_banquet_harmony ens_century_promise_sealed ov_a8h_miasma_exposed ov_a8h_lacha_freed ov_a8h_ascend_gate_drawn ov_a8h_stay_as_anchor ov_a8o_vein_sheltered ov_a8o_sect_restituted ov_a8w_chan_gia_both_burned ov_a8w_nghi_buried_803 ov_a8w_omen_borne_self ov_her_cross_flame_sunset_accord ov_her_cross_star_rain_candor arc_phoenix_ruin_harmonized arc_tan_tu_2_stormy arc_western_stele_harmonized arc_western_stele_contested arc_tung_dao_vein_healed arc_eclipse_compact_held arc_cloud_atlas_adopted bnl_living_rime_covenant bnl_pure_ice_sovereign tca_eclipse_arbiter phen_07_rogue_academy_endowed phen_08_alchemy_triumphed phen_09_night_market_smuggled phen_14_dao_debate_synthesized phen_16_century_lanterns_unified";
    const R14: &str = "mid_hong_dau_trellis_probed mid_da_quang_cup_oath mid_thu_phan_slip_read mid_chuc_long_tremor_noted mid_cung_tinh_star_omen mid_continental_crisis_rumors arc_eastern_beast_sanctuary phen_01_beast_pilgrimage_escorted phen_02_star_iron_shower_shared phen_03_sword_mound_harmonized phen_04_crimson_lotus_tempered phen_06_apothecary_chartered phen_10_twin_mines_collapsed phen_13_mirage_island_charted";
    const H16: &str = "to_cam_loan ve_tinh_han tan_tuyet_cam hua_thanh_dao tieu_lac_anh tham_tich_vu bach_ngung_lo tham_chieu_anh do_thanh_tieu trieu_xich_ha vuong_kim_tri ninh_da_dang to_ngan_tuyet chu_hoa_linh diep_hoang_ha nguyet_thanh_tra";
    for tbl in [vi_dl, en_dl] {
        let pl = &tbl.person_lines;
        let wl = &tbl.world_flag_lines;
        let rl = &tbl.regional_rumours;
        let gn = |m: &OrdMap<String, _>| m.contains_key("greet") && m.contains_key("news");
        let hw = |f| wl.iter().any(|w| has(&w.requires_flags, f));
        let hr = |f| rl.iter().any(|r| has(&r.requires_flags, f));
        assert!(G19.split(' ').all(|c| pl.get(c).is_some_and(gn)));
        assert!(W36.split(' ').all(hw) && R14.split(' ').all(hr));
        let bad = |l: &String| l.contains('[') || l.to_ascii_lowercase().contains("dantian");
        for ck in H16.split(' ') {
            let pm = pl.get(ck).unwrap();
            for v in ["dao_lu", "propose_dual_cultivation"] {
                let vm = pm.get(v).unwrap();
                for rk in ["accept", "refuse"] {
                    let ls = vm.get(rk).unwrap();
                    assert!(!ls.is_empty() && !ls.iter().any(bad));
                }
            }
        }
    }
    let mut d = mk_db(Some(r#"{"name":"Lâm Phong","realm_index":0}"#));
    let wp = r#"{"name":"Ngu Lam Sơn","realm_index":3,"age":210.0,"marital_status":"vowed_widow","late_spouse":"late wife Tân Hàn Chu (d. 904)"}"#;
    ap(&mut d, 2, wp);
    let gw = dv::select_greeting_line_ex(&d, "p2", gp(&d, 2), "Lâm Phong", 0, 20, "vi").text_vi;
    assert!(!gw.contains("late wife") && !gw.contains("(d. 904)") && !gw.contains('{'));
    ap(&mut d, 3, r#"{"name":"Hàn Lão","realm_index":3}"#);
    assert!(dv::resolve_voice_profile(-20, 3, 0).band == "cold" && pk(&mut d, 3, 1, "su_do", 4800));
    let sd_t = vec!["su_do".to_owned()];
    let cm = say(&d, gp(&d, 3), "greet", "accept", -20, &sd_t).0;
    let cm = cm.to_lowercase();
    assert!(cm.contains("đồ nhi") && !cm.contains("sư phụ") && !cm.contains("đạo lữ"));
    let ai = addr("cold", "senior", "", "", "", &sd_t);
    assert!(text::address_row(&ai) == "master_to_disciple");
    assert!(text::resolve_address_forms(vi_dl, &ai).you == "đồ nhi");
    let dc = "propose_dual_cultivation";
    let tr = r#"{"traits":["dual_cultivator"]}"#;
    let pair = |p2: &str| {
        let mut d = mk_db(Some(r#"{"age":24.0}"#));
        as_(&mut d, 3, r#"{"marriage_policy":"celibate_strict"}"#);
        as_(&mut d, 4, r#"{"marriage_policy":"dual_cultivation"}"#);
        ap(&mut d, 2, r#"{"gender":"female","attitude":80}"#);
        mp(&mut d, 2, p2);
        d
    };
    let c = |d: &mut WorldDb, v| vr(d, 1, 2, v, 4800);
    let blk = |w: &str, p| assert!(c(&mut pair(p), "dao_lu") == (false, w.into()));
    blk("elderly_visage", r#"{"visual_age_band":"elderly"}"#);
    blk("elderly_visage", r#"{"aged_old":true}"#);
    blk("elderly_visage", r#"{"cast_key":"thoi_khinh_hong"}"#);
    blk("ineligible_pair", r#"{"age":16.0}"#);
    blk("already_has_dao_lu", r#"{"marital_status":"married"}"#);
    blk("ineligible_pair", r#"{"marital_status":"vowed_widow"}"#);
    blk("ineligible_pair", r#"{"sect_id":"s3"}"#);
    blk("ineligible_pair", r#"{"sect_rank":"tong_chu"}"#);
    blk("kin_exclusion", r#"{"parent_id":"p1"}"#);
    blk("su_do_exclusion", r#"{"master_id":"p1"}"#);
    let y =
        r#"{"visual_age_band":"prime","realm_index":3,"sect_rank":"tong_chu","romance_open":true}"#;
    let mut dy = pair(y);
    assert!(c(mp(&mut dy, 1, r#"{"realm_index":0}"#), "dao_lu").1 == "realm_parity");
    assert!(c(mp(&mut dy, 1, r#"{"realm_index":2}"#), "dao_lu") == (true, String::new()));
    let mut ddc = pair(r#"{"attitude":75}"#);
    assert!(c(&mut ddc, dc).1 == "missing_trait");
    assert!(c(mp(&mut ddc, 1, tr), dc).1 == "dual_cultivation_locked");
    assert!(c(mp(&mut ddc, 2, r#"{"sect_id":"s4","attitude":45}"#), dc).1 == "attitude_too_low");
    let sk = members::standing_key(SectId::new(nz(1)), pid(1));
    let st = |d: &WorldDb| d.standing.get(&sk).map_or(0.0, |r| r.standing);
    let st0 = st(&ddc);
    assert!(c(mp(&mut ddc, 2, r#"{"attitude":75}"#), dc).0 && (st(&ddc) - st0 + 8.0).abs() < 1e-6);
    let mut dsp = pair(r#"{"attitude":45}"#);
    assert!(pdl(mp(&mut dsp, 1, tr), 1, 2, 4800, false));
    let sp0 = st(&dsp);
    assert!(c(&mut dsp, dc) == (true, String::new()) && (st(&dsp) - sp0).abs() < 1e-6);
}

#[test]
fn m17_p3_dao_lineages_surnames_bonuses_heirs_and_cap() {
    let cs: Vec<&str> = dl::COMPOUND_SURNAMES.split('|').collect();
    let ok24 = |c: &&str| dl::extract_surname(&format!("{c} Thanh")) == *c;
    assert!(cs.len() == 24 && dl::extract_surname("Hàn Lập") == "Hàn" && cs.iter().all(ok24));
    assert!(dl::format_su_mon_name("Hàn Lập", "vi") == "Hàn Lập Nhất Mạch");
    assert!(dl::format_su_mon_name("Hàn Lập Nhất Mạch", "vi") == "Hàn Lập Nhất Mạch");
    assert!(dl::format_su_mon_name("Hàn Lập", "en") == "Hàn Lập Inheritance");
    assert!(dl::format_blood_name("Độc Cô Cầu Bại", "vi") == "Gia Tộc Độc Cô");
    assert!(dl::format_blood_name("Độc Cô Cầu Bại", "en") == "House of Độc Cô");
    let rlin = |d: &mut WorldDb, f: u32, kind: &str, yr: i32, pts: f64, emit: bool| {
        let r = dl::RegisterLineageReq {
            founder_id: pid(f),
            kind,
            lineage_name: "",
            founded_year: yr,
            sect_id: "s1",
            initial_points: pts,
            emit_event: emit,
            season: 0,
        };
        dl::register_lineage(d, &r).and_then(|v| v["id"].as_str().map(str::to_owned))
    };
    let mut d = mk_db(None);
    ap(&mut d, 1, r#"{"name":"Độc Cô Kiếm","realm_index":4}"#);
    let lb = rlin(&mut d, 1, dl::KIND_BLOOD, 1205, 0.0, true).unwrap();
    let ls = rlin(&mut d, 1, dl::KIND_SU_MON, 1205, 0.0, false).unwrap();
    let ts = [0.0, 25.0, 100.0, 250.0].map(dl::renown_tier_for_points);
    assert!(d.events.len() == 1 && ts == [0, 1, 2, 3]);
    for lid in [&lb, &ls] {
        let _ = dl::add_renown(&mut d, lid, 300.0);
        let _ = dl::set_blessed(&mut d, lid, true);
    }
    let b = dl::get_lineage_bonus(&d, gp(&d, 1));
    assert!((b.cult_bonus - dl::CULT_BONUS_CAP).abs() < 1e-6);
    assert!((b.bt_bonus - dl::BT_BONUS_CAP).abs() < 1e-6);
    assert!(dl::bonuses_for_tier(3, true).cult_bonus <= dl::CULT_BONUS_CAP + 1e-9);
    for i in 2..=22_u32 {
        let (r, ag, al) = ([1, 3][usize::from(i == 15)], 20 + i, i > 6);
        let s = format!(r#"{{"realm_index":{r},"age":{ag},"alive":{al}}}"#);
        ap(&mut d, i, &s);
        assert!(dl::enroll_member(&mut d, &lb, pid(i)));
    }
    let lin = &wl(&d, "dao_lineages")[&lb];
    assert!(lin["member_ids"].as_array().unwrap().len() <= dl::MAX_MEMBER_IDS);
    let _ = dl::on_person_death(mp(&mut d, 7, r#"{"alive":false}"#), pid(7));
    let _ = dl::on_person_death(mp(&mut d, 1, r#"{"alive":false}"#), pid(1));
    assert!(wl(&d, "dao_lineages")[&lb]["heir_id"] == "p15");
    let mut d2 = mk_db(Some(r#"{"realm_index":2}"#));
    let _ = rlin(&mut d2, 1, dl::KIND_BLOOD, 1200, 0.0, false);
    for i in 2..=135_u32 {
        let al = i == 2 || i == 3;
        let ex = ["", r#","observer_watched":true"#][usize::from(i == 3)];
        let pts = [0.0, 120.0][usize::from(i == 2)];
        ap(&mut d2, i, &format!(r#"{{"alive":{al}{ex}}}"#));
        let _ = rlin(&mut d2, i, dl::KIND_BLOOD, 1200 + i as i32, pts, false);
    }
    let _ = dl::enforce_cap(&mut d2, dl::MAX_LINEAGES);
    let st = wl(&d2, "dao_lineages").as_object().unwrap();
    assert!(st.len() <= dl::MAX_LINEAGES && st.contains_key("lin_blood_p1"));
    assert!(st.contains_key("lin_blood_p2") && st.contains_key("lin_blood_p3"));
}

#[test]
fn m17_p4_cycles_4_to_12_emergent_coherence_gates() {
    let (_, _, en_o, vi_o) = env();
    let end = ties::ties_pin::end_part;
    let ctx = |year, season, seed| TickCtx {
        year,
        season,
        abs_season: i64::from(year) * 4 + i64::from(season),
        seed,
        player_id: None,
        observer_only: true,
        news: vec![],
    };
    let (mut mar, mut remar, mut big, mut ex_e) = (0usize, 0usize, 0usize, 0usize);
    for life in 0..160_u64 {
        let (mut d, mut rng) = (mk_db(None), GodotPcg32::from_seed(9001 + life));
        ap(&mut d, 1, r#"{"realm_index":2}"#);
        for n in 2..=6_u32 {
            ap(&mut d, n, r#"{"gender":"female","realm_index":2}"#);
        }
        let (mut act, mut past, mut s) = (None::<u32>, BTreeSet::<u32>::new(), 4800_i64);
        for _ in 0..14 {
            s += 12;
            let op = rng.rand_bounded(10);
            if op < 6 {
                let tn = 2 + rng.rand_bounded(5);
                if pdl(&mut d, 1, tn, s, false) && act != Some(tn) {
                    big += usize::from(act.is_some());
                    ex_e += usize::from(past.contains(&tn));
                    (remar, act, mar) = (remar + usize::from(!past.is_empty()), Some(tn), mar + 1);
                }
            } else if let Some(sp) = act.take() {
                if op < 8 {
                    mp(&mut d, sp, r#"{"alive":false}"#);
                }
                let rsn = ["dissolved", "partner_died"][usize::from(op < 8)];
                end(&mut d, pid(1), pid(sp), "dao_lu", rsn, s);
                d.remove_tie(d.tie_by_pair(pid(1), pid(sp)).unwrap());
                past.insert(sp);
            }
        }
        let mut live = 0usize;
        for &tid in d.ties_by_person(pid(1)) {
            let t = d.ties.get(tid).unwrap();
            let p = t.pin.as_ref();
            let on = p.is_some_and(|v| !v["dao_lu"].is_null() && v["dao_lu"] != false);
            let oth = ties::ties_ops::other_endpoint(t, pid(1));
            live += usize::from(on && oth.is_some_and(|o| d.people.get(o).unwrap().alive));
        }
        big += usize::from(live > 1);
    }
    assert!(mar >= 200 && remar >= 80 && big == 0 && ex_e == 0);
    let mut dt = mk_db(None);
    for i in 1..=6_u32 {
        ap(&mut dt, i, r#"{"attitude":80}"#);
    }
    assert!(pk(&mut dt, 1, 2, "ket_nghia", 4800) && !pdl(&mut dt, 1, 2, 4804, false));
    let m12 = can_pair_marry_ex(&dt, pid(1), pid(2), None, true);
    assert!(!pk(&mut dt, 1, 2, "su_do", 4804) && !m12);
    assert!(pdl(&mut dt, 3, 4, 4800, false) && !pk(&mut dt, 3, 4, "ket_nghia", 4804));
    assert!(!pk(&mut dt, 3, 4, "su_do", 4804));
    end(&mut dt, pid(3), pid(4), "dao_lu", "dissolved", 4810);
    dt.remove_tie(dt.tie_by_pair(pid(3), pid(4)).unwrap());
    assert!(!pdl(&mut dt, 3, 4, 4830, false) && pdl(&mut dt, 3, 4, 4830, true));
    assert!(pk(&mut dt, 5, 6, "su_do", 4800) && !pdl(&mut dt, 5, 6, 4804, false));
    let mb = arcs::ARC_FAMILIES.contains(&"mentor_betrayal");
    assert!(!pk(&mut dt, 5, 6, "ket_nghia", 4804) && mb);
    assert!(vr(&mut dt, 5, 6, "brotherhood", 4800).1 == "su_do_exclusion");
    end(&mut dt, pid(5), pid(6), "su_do", "betrayed", 4808);
    assert!(gp(&dt, 5).memories.iter().any(|m| m["kind"] == "betrayal"));
    let mc = om([("usurped_elder", 1)]);
    let seen = milestones::milestone_mem_already_seen;
    assert!(seen("usurp_elder_seat", &mc) && seen("claim_sect_elder_seat", &mc));
    let mut dm_ = mk_db(None);
    let e1 = r#"{"realm_index":3,"cast_key":"c1","memories":[{"kind":"usurped_elder","yr":1200}]}"#;
    ap(&mut dm_, 1, e1);
    for s in 0..40_u32 {
        let _ = milestones::step_milestones(&mut dm_, &ctx(1201 + (s / 4) as i32, s % 4, 77));
        let ag = gp(&dm_, 1).agent.as_ref();
        if let Some(mk) = ag.and_then(|g| g["milestone"]["kind"].as_str()) {
            assert!(!matches!(mk, "usurp_elder_seat" | "claim_sect_elder_seat"));
            break;
        }
    }
    let p1m = gp(mp(&mut dm_, 1, r#"{"marital_status":"vowed_widow"}"#), 1);
    let da_ = ambition::default_ambitions();
    let blk = tier_cadence::is_dao_bond_blocked(p1m);
    let ambs = ambition::score_ambitions(p1m, 0, 4800, &da_, 500.0, false);
    assert!(blk && ambs.get("seek_master_or_dao_lu") == Some(&0.0));
    let rmem = |d: &mut WorldDb, kind: &str, ev: &str, cp: u32, yr: i32| {
        let i = mem::MemoryInput {
            kind,
            event_id: ev,
            text_key: "m",
            counterpart: Some(pid(cp)),
            year: yr,
            season: 0,
        };
        mem::record_structured_memory(d, pid(1), i);
    };
    let mut d4 = mk_db(None);
    let t1 = r#"{"npc_traits":{"personality":["trusting"]}}"#;
    ap(&mut d4, 1, t1);
    for k in 0..5 {
        rmem(&mut d4, "duel_win", &format!("e{k}"), 2, 1200 + k);
    }
    let c2 = |m: &&Value| m["counterpart"] == "p2";
    assert!(gp(&d4, 1).memories.iter().filter(c2).count() <= mem::MAX_MEMORIES_PER_COUNTERPART);
    for k in 0..22 {
        let kd = ["duel_win", "forged_relic"][usize::from(k == 0)];
        rmem(&mut d4, kd, &format!("m{k}"), 10 + k as u32, 1210 + k);
    }
    assert!(gp(&d4, 1).memories.len() <= mem::MAX_MEMORIES);
    rmem(&mut d4, "betrayal", "b1", 99, 1235);
    rmem(&mut d4, "betrayal", "b2", 98, 1236);
    let evo = mem::maybe_evolve_personality_trait;
    let cds = 5000 + mem::TRAIT_EVOLUTION_COOLDOWN_SEASONS - 1;
    assert!((1..60_u64).any(|sd| evo(&mut d4, pid(1), "betrayal", 5000, sd).is_some()));
    assert!((1..60_u64).all(|sd| evo(&mut d4, pid(1), "betrayal", cds, sd).is_none()));
    let mut dg = mk_db(None);
    for i in 1..=7_u32 {
        let st = ["{}", r#"{"status":"fallen"}"#][usize::from(i == 2)];
        as_(&mut dg, i, st);
        for m in 0..8_u32 {
            let s = format!(r#"{{"realm_index":2,"sect_id":"s{i}"}}"#);
            ap(&mut dg, i * 20 + m, &s);
        }
    }
    let rk = r#"{"ranked":[{"rank":1,"sect_id":"s1","score":1000.0},{"rank":2,"sect_id":"s2","score":900.0},{"rank":3,"sect_id":"s3","score":800.0},{"rank":4,"sect_id":"s4","score":700.0},{"rank":5,"sect_id":"s5","score":600.0},{"rank":6,"sect_id":"s6","score":500.0}]}"#;
    dg.world.w_world_ledgers = Some(om([("great_powers", j(rk))]));
    let _ = da::tick_annual_spring(&mut dg, 1210, 11, &da::DynamicAgesConfig::default());
    let hist = wl(&dg, "great_powers")["history"].as_array().unwrap();
    let exit = |h: &Value| h["kind"] == "top6_exit" && h["sect_id"] == "s2";
    assert!(!hist.iter().any(exit));
    let mut ds = mk_db(None);
    ap(&mut ds, 1, r#"{"realm_index":3}"#);
    ap(&mut ds, 2, r#"{"realm_index":3}"#);
    let prot = arcs::is_protected_sworn_sibling_pair;
    assert!(pk(&mut ds, 1, 2, "ket_nghia", 4800) && prot(&ds, pid(1), pid(2)));
    assert!(ties::ties_ops::has_pin(&ds, pid(1), pid(2), "ket_nghia"));
    let dr = arcs::ArcDuelRequest {
        lead_a: pid(1),
        lead_b: pid(2),
        is_nonlethal_spar: false,
        base_fatal_prob: 1.0,
        year: 1205,
        season: 0,
        abs_season: 4820,
        seed: 55,
        arc_id: "a1".into(),
        upset_threshold: 0.35,
    };
    let d1 = arcs::resolve_arc_duel(&mut ds, &dr);
    assert!(!d1.lethal && d1.blocked_by_sworn_bond);
    let (wl_m, mut c5) = (om([("lethal", 1.0)]), ctx(1205, 1, 55));
    let _ = colocation::resolve_colocations_with_cfg(&mut ds, 4, 4, 1.0, &wl_m, &mut c5);
    assert!(gp(&ds, 1).alive && gp(&ds, 2).alive);
    ap(&mut ds, 3, r#"{"location_id":"l2","sect_id":"s2"}"#);
    ap(&mut ds, 4, r#"{"location_id":"l2","sect_id":"s2"}"#);
    ds.world.w_tie_queue = Some(om([(
        "queue",
        j(r#"[{"op":"pin_ket_nghia","a":"p3","b":"p4"}]"#),
    )]));
    assert!(prot(&ds, pid(3), pid(4)));
    let tid = ds.tie_by_pair(pid(1), pid(2)).unwrap();
    ds.ties.get_mut(tid).unwrap().feud = Some(j(r#"{"cause":"betrayal","s":80}"#));
    assert!(!prot(&ds, pid(1), pid(2)));
    let s0 = r#"{"place":"Ruined Abode of Trịnh Tiểu Độ","sect":"Thiên Xu Tông","kind":"fallen_great_sect"}"#;
    let s_en: OrdMap<String, String> = jv(j(s0), "{}");
    let s_vi: OrdMap<String, String> = jv(j(s0), r#"{"place":"Phế Động Phủ Trịnh Tiểu Độ"}"#);
    let ren = text::render_event_with_peer;
    let (eo, vo) = (en_o.as_ref(), vi_o.as_ref());
    assert!(eo.is_some() && vo.is_some());
    for i in 0..8 {
        let eid = format!("ruin_c12_{i}");
        let en = ren(&eid, "ruin_formed", &s_en, "en", eo, vo).to_lowercase();
        let vi = ren(&eid, "ruin_formed", &s_vi, "vi", vo, eo).to_lowercase();
        assert!(!en.contains("monument of ruin") && !en.contains("into a permanent"));
        assert!(!en.contains("ruin of ruined") && vi.matches("phế tích").count() < 2);
    }
}
