//! Migrated v1 GdUnit4 tests (Wave 15 M05): Linh Căn, Stats, Traits v2, Cultivation, CongPhap, Edges.

use std::{collections::BTreeSet, path::PathBuf, sync::Arc};

use sim_core::{Breakdown, GodotPcg32, OrdMap, SimResult, gmath};
use sim_data::records_entities::{
    ItemBonusEntry, NpcTraitsRecord, PersonTechDefRecord, PersonTechRecord, TalentTraitRecord,
    ThienPhuRecord,
};
use sim_data::{DataVal, FsAssetSource, GameData, PersonRecord, parse_json_strict};
use sim_rules::character::linh_can::{
    self as lcan, AREA_BORDER as AB, AREA_CHAOS as AC, AREA_ELEMENT as AE, AREA_EXACT as AX,
    AREA_VARIANT as AV,
};
use sim_rules::character::{
    self as ch, LinhCan, ModKind, ModSource, SheetContext, StatSheet, traits as tr,
};
use sim_rules::crafting::alchemy::recipe_odds_gd;
use sim_rules::cultivation::{
    self, attempt as att, cong_phap as cp, cong_phap_progress as cpp, edges, ladder as lad,
    rules as cult,
};

fn load_gd() -> SimResult<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(dir, None))
}

fn eq(a: f64, b: f64) -> bool {
    (a - b).abs() <= 1e-6
}

fn dv_f(v: &DataVal, k: &str) -> Option<f64> {
    v.get(k).and_then(DataVal::as_f64)
}

fn sh_step(sh: &StatSheet, k: &str, lbl: &str) -> bool {
    sh.explain(k).steps.iter().any(|s| s.label_key == lbl)
}

fn sh_of(g: &GameData, p: &PersonRecord) -> StatSheet {
    ch::build(g, p, &[])
}

fn add_m(sh: &mut StatSheet, stat: &str, val: f64) {
    sh.add_mod(ModSource::plain("a", stat, val));
}

fn set_meta(p: &mut PersonRecord, caps: &str, perks: &[&str]) -> SimResult<()> {
    if !caps.is_empty() {
        p.capabilities = Some(parse_json_strict(caps.as_bytes(), "c")?);
    }
    if !perks.is_empty() {
        p.perks.clear();
        for id in perks {
            p.perks
                .push(parse_json_strict(format!("\"{id}\"").as_bytes(), "p")?);
        }
    }
    Ok(())
}

fn lc(spec: &str) -> LinhCan {
    let mut out = LinhCan::new();
    let maps = [&mut out.elements, &mut out.variants, &mut out.road];
    for (i, part) in spec.split('|').enumerate() {
        for kv in part.split(',').filter(|s| !s.is_empty()) {
            if let Some((k, v)) = kv.split_once('=') {
                maps[i.min(2)].insert(k.into(), v.parse().unwrap_or(0.0));
            }
        }
    }
    out
}

fn mk_p(spec: &str, s: f64, r: i64, st: i64) -> PersonRecord {
    let tp = ThienPhuRecord {
        ngo_tinh: s,
        can_cot: s,
        than_hon: s,
        khi_van: s,
        dao_tam: s,
        mi_luc: s,
        nghi_luc: s,
    };
    let mut p = PersonRecord {
        alive: true,
        vitality: 1.0,
        realm_index: r,
        stage: st,
        level: 1,
        level_peak: 1,
        thien_phu: Some(tp),
        ..Default::default()
    };
    lc(spec).write_to_person(&mut p);
    p
}

fn mk_at(g: &GameData, lv: i64, spec: &str, s: f64) -> PersonRecord {
    let (r, st) = (lad::realm_of_level(g, lv), lad::stage_of_level(g, lv));
    let mut p = mk_p(spec, s, r, st);
    (p.level, p.level_peak) = (lv, lv);
    p
}

fn mk_gate(g: &GameData, r: i64, spec: &str, s: f64) -> PersonRecord {
    let mut p = mk_at(g, lad::band(g, r)[1], spec, s);
    p.tu_vi = lad::bar_cost(g, r);
    p
}

fn add_tech(p: &mut PersonRecord, spec: &str) {
    let a: Vec<&str> = spec.split(':').collect();
    let [key, ti, kind, nm, la, ..] = a.as_slice() else {
        return;
    };
    let tier: i64 = ti.parse().unwrap_or(0);
    let mut d = PersonTechDefRecord {
        tech_id: (*key).into(),
        tier,
        tech_kind: (*kind).into(),
        layers: [6, 9, 12, 15][tier.clamp(0, 3) as usize],
        names: nm.split(',').map(str::to_owned).collect(),
        adapted_copy: a.get(7) == Some(&"1"),
        ..Default::default()
    };
    if let (Some(&st), Some(&val)) = (a.get(5), a.get(6)) {
        d.bonuses.push(ItemBonusEntry {
            stat: st.into(),
            value: val.parse().unwrap_or(0.0),
        });
    }
    let rec = PersonTechRecord {
        def: Some(Arc::new(d)),
        layer: Some(la.parse().unwrap_or(1)),
        ..Default::default()
    };
    p.techniques.insert((*key).into(), rec);
}

fn pill(rank: i64) -> att::AttemptOptions {
    att::AttemptOptions {
        is_pill: true,
        pill_rank: rank,
        ..Default::default()
    }
}

fn find_seed(pred: impl Fn(f64, f64) -> bool) -> Option<u64> {
    (1..20_000_u64).find(|&s| {
        let mut r = GodotPcg32::from_seed(s);
        pred(f64::from(r.randf()), f64::from(r.randf()))
    })
}

#[test]
fn linh_can_road_purity_pairs_neff_weakest_variants_awakening_and_areas() {
    let g = &load_gd().expect("gd");
    let mut u = lc("hoa=70||kim=1");
    u.recompute_derived(g);
    assert!(eq(u.purity("kim"), 1.0) && !u.has("kim") && u.base_count() == 1);
    assert!(lc("hoa=99||hoa=1.5").purity("hoa") == 100.5);
    let cases = "thuy=60,moc=60|phong=50:phong:60 thuy=60,moc=60|phong=50|thuy=2,moc=2:phong:62 \
        thuy=60,moc=70|phong=40:phong:65 thuy=10,moc=40|phong=40:phong:40 hoa=86|phong=50:phong:50 \
        hoa=160,kim=140|loi=1:loi:150 thuy=70|bang=1|thuy=0.5:bang:70.5 \
        hoa=86,kim=48|loi=47,quang=69,phong=60:loi:64 hoa=86,kim=48|loi=47,quang=69,phong=60:quang:69 \
        hoa=86,kim=48|loi=47,quang=69,phong=60:phong:60";
    for c in cases.split_whitespace() {
        let p: Vec<&str> = c.split(':').collect();
        let mut x = lc(p[0]);
        x.recompute_derived(g);
        assert_eq!(x.purity(p[1]), p[2].parse::<f64>().expect("f"));
    }
    let mut isl = lc("hoa=64,kim=100|loi=1|loi=0.5");
    isl.recompute_derived(g);
    assert_eq!(isl.purity("loi"), 80.5);
    isl.elements.insert("hoa".into(), 81.0);
    isl.recompute_derived(g);
    assert_eq!(isl.purity("loi"), 90.5);
    (isl.rolled, isl.declined) = (vec!["loi".into(), "quang".into()], vec!["quang".into()]);
    let mut p_rt = PersonRecord::default();
    isl.write_to_person(&mut p_rt);
    assert_eq!(LinhCan::from_person(&p_rt), isl);
    let vs = &g.character_elements.variants;
    let ids: Vec<&str> = vs.iter().filter_map(|v| v.get("id")?.as_str()).collect();
    assert!(ids.join(" ") == "phong huyet hu_khong loi am hon_don quang bang");
    let old = "dung_nham doc kiem dan_hoa thai_cuc";
    assert!(old.split(' ').all(|r| !ids.contains(&r)));
    let neff = "hoa=50:1 hoa=50|phong=50:2 hoa=50|phong=50,huyet=50,hu_khong=50:4 \
        hoa=50,kim=50|loi=40,quang=40:2 hoa=50,kim=50|phong=50,huyet=50,hu_khong=50:5 \
        moc=50,hoa=50,tho=50,kim=50,thuy=50|hon_don=40:5";
    for item in neff.split_whitespace() {
        let (s, w) = item.split_once(':').expect("n");
        assert_eq!(lc(s).n_eff(g), w.parse::<usize>().expect("u"));
    }
    let cyc = lcan::element_cycle(g);
    for m in 1_u32..32 {
        let mut x = LinhCan::new();
        for (i, &el) in cyc.iter().enumerate() {
            if m & (1 << i) != 0 {
                x.elements.insert(el.into(), 50.0);
            }
        }
        let (bc, n) = (x.base_count(), lcan::generating_pairs(&x, g).len());
        assert!(([0, 0, 0, 1, 3, 5][bc]..=[0, 0, 1, 2, 3, 5][bc]).contains(&n));
    }
    let sh_pr = sh_of(g, &mk_p("moc=50,hoa=50,thuy=50", 50.0, 0, 0));
    let cs = "cultivation_speed_pct";
    assert!(eq(sh_pr.total(cs), 6.0) && sh_step(&sh_pr, cs, "Tương sinh: Mộc → Hỏa"));
    assert!(sh_step(&sh_pr, cs, "Tương sinh: Thủy → Mộc"));
    assert!(lcan::weakest_element(&lc("hoa=30,kim=50,thuy=30"), g).as_deref() == Some("hoa"));
    assert!(lcan::weakest_element(&lc("thuy=30,moc=30|phong=12"), g).as_deref() == Some("moc"));
    assert!(lcan::weakest_element(&lc("moc=30,hoa=30||moc=1"), g).as_deref() == Some("hoa"));
    let ca = &g.character_attributes.sections;
    let crv = ca.get("element_count_curve").expect("crv");
    let gr = "lk_early lk_mid lk_late tc_so tc_trung tc_hau tc_dvm \
        kd_so kd_trung kd_hau kd_dvm na ht";
    let grps: Vec<&str> = gr.split_whitespace().collect();
    for item in "1: 2:tc_trung 3:tc_trung 4:tc_hau 5:kd_so".split(' ') {
        let (rk, a) = item.split_once(':').expect("a");
        let row = crv.get(rk).expect("row");
        assert!(a.is_empty() || dv_f(row, a) == Some(1.0));
        assert!(grps.windows(2).all(|w| dv_f(row, w[1]) >= dv_f(row, w[0])));
    }
    let vc = "hoa=86,kim=40:loi:0.2064:59 hoa=86:quang:0.1032:69 \
        moc=60,hoa=50,tho=45,kim=70,thuy=55:hon_don:0.259875:55 thuy=10:bang:0.012:10 \
        tho=100,thuy=100:am:0.6:80 moc=72,hoa=72,tho=72,kim=72,thuy=72:hon_don:0.967458816:72 \
        moc=73,hoa=73,tho=73,kim=73,thuy=73:hon_don:1.0:73 hoa=50:phong:0.025:0 \
        hoa=86,kim=28:loi:0:49 thuy=70:bang:0:70 \
        moc=10,hoa=10,tho=10,kim=10,thuy=10:hon_don:0:10 thuy=10,tho=10:am:0:8";
    for item in vc.split_whitespace() {
        let p: Vec<&str> = item.split(':').collect();
        let x = lc(p[0]);
        let (c, pur): (f64, f64) = (p[2].parse().expect("c"), p[3].parse().expect("p"));
        assert!(c == 0.0 || eq(x.variant_chance(g, p[1]), c));
        assert!(pur == 0.0 || x.derived_purity(g, p[1]) == pur);
    }
    let vl =
        |k: &str, p: f64, i: usize| lcan::variant_lines(&lc(&format!("|{k}={p}")), g, k)[i].value;
    assert!([vl("loi", 47.0, 0), vl("loi", 51.0, 0), vl("loi", 59.0, 0)] == [14.1, 15.3, 17.7]);
    assert!(vl("huyet", 47.0, 0) == 11.7 && vl("bang", 47.0, 0) == 8.4);
    assert!([0, 1, 2, 3].map(|i| vl("hon_don", 44.0, i)) == [8.8, 2.6, 13.2, 11.0]);
    assert!([0, 1, 2, 3].map(|i| vl("hon_don", 80.0, i)) == [16.0, 4.8, 24.0, 20.0]);
    let shv = sh_of(g, &mk_p("hoa=86|quang=69,phong=60,hu_khong=75", 50.0, 0, 0));
    assert!(eq(shv.total("tam_ma_resist_pct"), 13.8) && eq(shv.total("travel_speed_pct"), 60.0));
    assert!(eq(shv.total("co_duyen_pct"), 75.0) && shv.total("attack_pct") == 0.0);
    assert!(sh_step(&shv, "tam_ma_resist_pct", "Biến dị: Quang"));
    assert!(sh_step(&shv, "co_duyen_pct", "Biến dị: Hư Không"));
    let (mut r_no, mut dec) = (GodotPcg32::from_seed(42), lc("hoa=86,kim=40"));
    let st0 = r_no.state();
    dec.declined = vec!["loi".into(), "quang".into()];
    assert!(lc("moc=40").awakening_pass(g, &mut r_no).is_empty());
    assert!(dec.awakening_pass(g, &mut r_no).is_empty() && r_no.state() == st0);
    let mut awk = lc("hoa=86,kim=40");
    let mut ra = GodotPcg32::from_seed(find_seed(|u1, u2| u1 < 0.2064 && u2 < 0.1032).expect("s"));
    assert_eq!(awk.awakening_pass(g, &mut ra), vec!["loi", "quang"]);
    assert!(awk.variants.get("loi") == Some(&59.0) && awk.variants.get("quang") == Some(&69.0));
    let st_done = ra.state();
    assert!(awk.awakening_pass(g, &mut ra).is_empty() && ra.state() == st_done);
    let lca = lc("hoa=60,tho=40|loi=90|thuy=20,bang=10,hon_don=15");
    let ak = [AX, AE, AV, AB, AC];
    let areas = "0::0:1 1:hoa:0:1.4 1:kim:0:1.4 1:thuy:0:0.45 2:loi:0:1.4 \
        2:bang:0:0.35 3:tho,thuy:0:0.675 4::0:0.4 4::1:0.9";
    for item in areas.split_whitespace() {
        let p: Vec<&str> = item.split(':').collect();
        let es: Vec<&str> = p[1].split(',').filter(|s| !s.is_empty()).collect();
        let (k, w): (usize, f64) = (p[0].parse().expect("k"), p[3].parse().expect("w"));
        assert!(eq(lcan::area_scales(&lca, g, ak[k], &es, p[2] == "1"), w));
    }
    assert!((lcan::area_scales(&lc("hoa=30|hon_don=80"), g, AC, &[], false) - 1.30).abs() < 1e-6);
}

#[test]
fn character_stats_curves_resist_toxicity_derived_and_capabilities() {
    let g = &load_gd().expect("gd");
    let c = 10.0 * gmath::ln(7.0);
    for num in [false, true] {
        let mut sh = StatSheet::new(g, num, false);
        add_m(&mut sh, "herb_growth_pct", 60.0);
        assert!(eq(sh.total("herb_growth_pct"), c));
        add_m(&mut sh, "herb_growth_pct", -20.0);
        let (t, m) = (sh.total("herb_growth_pct"), sh.mult("herb_growth_pct"));
        assert!(eq(t, c - 20.0) && eq(m, 1.0 + (c - 20.0) / 100.0));
    }
    let mut sh = StatSheet::new(g, false, false);
    let _ = [2.0, 2.0, 3.0].map(|v| add_m(&mut sh, "alchemy_success", v));
    add_m(&mut sh, "attack_pct", -150.0);
    add_m(&mut sh, "mi_luc", -10.0);
    add_m(&mut sh, "ngo_tinh", 200.0);
    let p_lo = mk_p("hoa=50", 5.0, 0, 0);
    assert!(sh.total("alchemy_success") == 7.0 && sh.mult("attack_pct") == 0.0);
    assert!(ch::effective_talent(g, &p_lo, &sh, "mi_luc") == 1.0);
    assert!(ch::effective_talent(g, &p_lo, &sh, "ngo_tinh") == 150.0);
    let mut qsh = StatSheet::new(g, false, false);
    add_m(&mut qsh, "attack_pct", 27.125);
    add_m(&mut qsh, "ngo_tinh", 0.29);
    assert!(qsh.total("attack_pct") == 27.1 && qsh.total("ngo_tinh") == 0.29);
    assert!(eq(ch::resist_factor(g, 20.0), 0.8) && eq(ch::resist_factor(g, 95.0), 0.1));
    assert!(eq(ch::resist_factor(g, -150.0), 2.0) && ch::lifespan_bonus_curved(g, 0, -5.0) == 0.0);
    let mut pl = mk_at(g, 10, "hoa=50", 50.0);
    pl.lifespan_bonus = 10.0;
    let mut sh_l = sh_of(g, &pl);
    add_m(&mut sh_l, "lifespan_years", 15.0);
    let crv = 18.0 * gmath::ln(1.0 + 25.0 / 18.0);
    let lm = |p: &PersonRecord, s: &StatSheet| ch::lifespan_max(p, g, s).total;
    assert!((lm(&pl, &sh_l) - (120.0 + crv)).abs() < 1e-3);
    add_m(&mut sh_l, "lifespan_years", -5.0);
    assert!((lm(&pl, &sh_l) - (115.0 + crv)).abs() < 1e-3);
    pl.lifespan_bonus = 1000.0;
    assert!(lm(&pl, &sh_l) > 138.0);
    let der = g.character_attributes.sections.get("derived").expect("der");
    assert!(der.get("vitality_floor").is_none() && eq(ch::vitality_floor(g), 0.05));
    assert_eq!(dv_f(der, "tam_ma_natural_decay"), Some(0.25));
    let (mut ln, mut ls) = (0usize, 0.0);
    let es = &g.character_edges.sections;
    for pk in es.get("perks").and_then(DataVal::as_list).expect("p") {
        for fx in pk.get("effects").and_then(DataVal::as_list).unwrap_or(&[]) {
            if fx.get("stat").and_then(DataVal::as_str) == Some("lifespan_pct") {
                (ln, ls) = (ln + 1, ls + dv_f(fx, "value").unwrap_or(0.0));
            }
        }
    }
    for nd in g.dao_do_map.nodes.iter().filter(|n| n.kind == "keystone") {
        for m in nd.mods.iter().filter(|m| m.stat == "lifespan_pct") {
            (ln, ls) = (ln + 1, ls + m.value);
        }
    }
    assert!(ln == 2 && ls <= 45.0);
    let mut pt = mk_p("thuy=40", 50.0, 0, 0);
    let mut sht = sh_of(g, &pt);
    add_m(&mut sht, "dan_doc_resist_pct", -50.0);
    let d1 = ch::add_dan_doc(&mut pt, g, &sht, 10.0);
    assert!(eq(d1, 15.0) && eq(cultivation::pill_toxicity(g, 10.0, -50.0), 15.0));
    let lct = LinhCan::from_person(&pt);
    let ah = vec!["Alchemist's Heart".into()];
    let ctx_ah = SheetContext {
        held_effects: &ah,
        ..Default::default()
    };
    let sh_ah = ch::build_with_context(g, &pt, &ctx_ah, &[]);
    assert!(eq(ch::dan_doc_decay(&lct, g, &sht).total, 3.0));
    assert!(eq(ch::dan_doc_decay(&lct, g, &sh_ah).total, 1.5));
    let mut pd = mk_p("hoa=50", 30.0, 0, 0);
    pd.tam_ma = 28.0;
    let mut shd = sh_of(g, &pd);
    assert!(eq(att::backlash_chance(&pd, g, &shd, 1.0).total, 13.0));
    add_m(&mut shd, "qi_deviation_pct", 100.0);
    assert!(eq(att::backlash_chance(&pd, g, &shd, 1.0).total, 26.0));
    let mut pc2 = mk_p("hoa=50", 45.0, 2, 0);
    assert!(eq(ch::than_thuc(&pc2, g, &sh_of(g, &pc2)).total, 450.0));
    set_meta(&mut pc2, "[2]", &[]).expect("c2");
    assert!(eq(ch::than_thuc(&pc2, g, &sh_of(g, &pc2)).total, 540.0));
    (pc2.capabilities, pc2.stage, pc2.level) = (None, 2, lad::stage_first_level(g, 2, 2));
    let shcf = sh_of(g, &pc2);
    assert!((ch::than_thuc(&pc2, g, &shcf).total - 450.0 * 1.8769).abs() < 0.01);
    assert!((ch::khi_huyet_max(&pc2, g, &shcf).total - 6750.0 * 1.8769).abs() < 0.01);
    assert!((ch::linh_luc(&pc2, g, &shcf).total - 3000.0 * 1.8769).abs() < 0.01);
    let mut pc = mk_p("hoa=50", 50.0, 0, 0);
    set_meta(&mut pc, "[4]", &[]).expect("c4");
    pc.vitality = 0.30;
    assert_eq!(sh_of(g, &pc).total("attack_pct"), 0.0);
    pc.vitality = 0.29;
    let mut sh4 = sh_of(g, &pc);
    assert_eq!(sh4.total("attack_pct"), -20.0);
    add_m(&mut sh4, "linh_luc_pct", 100.0);
    let kh4 = ch::khi_huyet_max(&pc, g, &sh4).total;
    assert!((ch::linh_luc(&pc, g, &sh4).total - (100.0 + 0.2 * kh4)).abs() < 0.01);
    set_meta(&mut pc, "[25]", &[]).expect("c25");
    (pc.vitality, pc.tam_ma) = (1.0, 50.0);
    assert_eq!(sh_of(g, &pc).total("attack_pct"), 0.0);
    pc.tam_ma = 54.25;
    let s25 = sh_of(g, &pc);
    assert!(s25.total("attack_pct") == 27.1 && s25.total("qi_deviation_pct") == 100.0);
}

#[test]
fn traits_v2_rule_7a_catalogue_rule_2a_opposition_tiers_and_scope() {
    let g = &load_gd().expect("gd");
    let rp = g.traits_meta.config.get("row_premium").expect("rp");
    assert!(dv_f(rp, "personality") == Some(2.0) && dv_f(rp, "callings") == Some(1.0));
    let (mut cnt, mut pers_rows) = (OrdMap::<String, usize>::new(), 0usize);
    let mut names: BTreeSet<String> = BTreeSet::new();
    for (_, _, t) in g.traits.iter() {
        let prev = cnt.get(&t.category).copied().unwrap_or(0);
        cnt.insert(t.category.clone(), prev + 1);
        if t.category == "personality" {
            pers_rows += t.boon.len() + t.cost.len();
        }
        names.insert(t.id.to_lowercase());
        if !t.name.is_empty() {
            names.insert(t.name.to_lowercase());
        }
    }
    let v2 = "upbringing talent path lifestyle health coping";
    let w2 = [12, 12, 24, 14, 10, 8];
    assert!(pers_rows == 74 && v2.split(' ').zip(w2).all(|(c, w)| cnt.get(c) == Some(&w)));
    let mut valid: BTreeSet<String> = g.character_stat_labels.labels.keys().cloned().collect();
    let cm = &g.combat_engine.character_mods;
    if let Some(pm) = cm.get("passive").and_then(DataVal::as_map) {
        valid.extend(pm.keys().cloned());
    }
    for k in ["static", "out_of_fight"] {
        if let Some(l) = cm.get(k).and_then(DataVal::as_list) {
            valid.extend(l.iter().filter_map(DataVal::as_str).map(str::to_owned));
        }
    }
    let env: BTreeSet<&str> = "ground terrain biome weather place time season forest mountain river sea city village wild day night spring summer autumn winter rain snow cold_months own_abode vein inside_array".split(' ').collect();
    let ok_w = |v: &DataVal| matches!(v.as_f64(), Some(x) if eq(x, 1.5) || eq(x, 0.67));
    let ok_k = |k: &String| matches!(k.as_str(), "stat" | "value" | "scope");
    let hp = ["event:", "verb:", "policy:", "stance:", "craft:"];
    let ok_h = |h: &String| hp.iter().any(|p| h.starts_with(p));
    let ok_l = |l: &String| names.contains(&l.trim().to_lowercase());
    let mut w_v2 = 0usize;
    for (_, _, t) in g.traits.iter() {
        if !v2.split(' ').any(|c| c == t.category) {
            continue;
        }
        if let Some(tm) = t.tags.as_map().filter(|m| !m.is_empty()) {
            assert!(t.category != "talent" && t.category != "health");
            assert!((1..=3).contains(&tm.len()) && tm.values().all(ok_w));
            w_v2 += 1;
        }
        let mut rows: Vec<&DataVal> = Vec::new();
        if t.category == "talent" {
            let f = &t.fields;
            let tiers = f.get("tiers").and_then(DataVal::as_list).expect("tiers");
            let dir = f.get("direction").and_then(DataVal::as_f64).unwrap_or(1.0);
            let ts = f.get("stat").and_then(DataVal::as_str).expect("stat");
            assert_eq!(tiers.len(), 3);
            for (i, td) in tiers.iter().enumerate() {
                let tv = td.get("talent").and_then(|m| dv_f(m, ts));
                assert!(tv == Some(dir * [6.0, 12.0, 20.0][i]));
                rows.extend(td.get("rows").and_then(DataVal::as_list).unwrap_or(&[]));
            }
        } else {
            rows.extend(t.rows.iter());
        }
        for r in rows {
            let m = r.as_map().expect("row");
            let st = m.get("stat").and_then(DataVal::as_str).expect("st");
            assert!(m.keys().all(ok_k) && valid.contains(st));
            assert!(!st.ends_with("_more") && st != "damage_more");
            for sc in m.get("scope").and_then(DataVal::as_list).unwrap_or(&[]) {
                assert!(!env.contains(sc.as_str().unwrap_or("").to_lowercase().as_str()));
            }
        }
        assert!(t.opens.iter().all(ok_h) && t.likes.iter().chain(&t.dislikes).all(ok_l));
    }
    assert_eq!(w_v2, 15);
    let mk_nt = |f: fn(&mut NpcTraitsRecord)| {
        let mut n = NpcTraitsRecord::default();
        f(&mut n);
        Some(n)
    };
    let mut pb = mk_p("", 0.0, 0, 0);
    let mut sh_nt = |f: fn(&mut NpcTraitsRecord)| {
        pb.npc_traits = mk_nt(f);
        sh_of(g, &pb)
    };
    let set_tal = |p: &mut PersonRecord, id: &str, tier| {
        let (id, mut n) = (id.into(), NpcTraitsRecord::default());
        n.talent.push(TalentTraitRecord { id, tier });
        p.npc_traits = Some(n);
    };
    let sb = sh_nt(|n| n.personality = vec!["brave".into()]);
    let sg = sh_nt(|n| n.personality = vec!["greedy".into()]);
    let ss = sh_nt(|n| n.calling = Some("strategist".into()));
    assert!(eq(sb.total("khi_huyet_pct"), 4.0) && eq(sb.total("evade_pct"), -1.6));
    assert!(eq(sg.total("mission_income_pct"), 3.4) && eq(sg.total("tam_ma_resist_pct"), -1.6));
    assert!(eq(ss.total("escape_pct"), 1.2) && eq(ss.total("cultivation_speed_pct"), -0.5));
    let te = tr::effects_from_game_data(g);
    let opps = "battle_hardened:shaken renowned:disgraced quick_minded:slow_witted \
        spirit_eyed:thin_soul perfect_foundation:flawed_foundation brave:cautious \
        compassionate:callous compassionate:cruel spirit_eyed:hollow_souled \
        pure_hearted:demon_seeded brave:brave";
    for pair in opps.split_whitespace() {
        let (a, b) = pair.split_once(':').expect("p");
        assert!(!tr::are_compatible(&te, &[a.into()], b));
    }
    let qm = ["quick_minded".into()];
    assert!(!tr::are_compatible_gd(g, &qm, "slow_witted"));
    assert!(tr::are_compatible(&te, &["callous".into()], "cruel"));
    let lbls = "personality=Tính tình|callings=Nghề nghiệp|fate=Bẩm sinh|gained=Hậu thiên|\
        upbringing=Xuất thân|talent=Thiên phú|path=Tu hành|lifestyle=Thú vui|health=Thương bệnh|\
        coping=Ứng phó|other=Đặc tính";
    for item in lbls.split('|') {
        let (k, w) = item.split_once('=').expect("kv");
        assert_eq!(tr::kind_label(k), w);
    }
    let sc_atk = |sh: &StatSheet, sc| {
        sh.scoped_lines()
            .iter()
            .any(|m| m.stat == "attack_pct" && m.scope == [sc])
    };
    let mut p = mk_p("hoa=60", 45.0, 0, 0);
    set_tal(&mut p, "quick_minded", 3);
    let shg = sh_of(g, &p);
    assert!(eq(shg.effective("ngo_tinh", &p), 65.0) && eq(shg.total("cultivation_speed_pct"), 6.0));
    assert!(sh_step(&shg, "ngo_tinh", "Thiên phú: thiên tài"));
    set_tal(&mut p, "comely", 2);
    let shc = sh_of(g, &p);
    assert!(eq(shc.total("mi_luc"), 12.0) && shc.stat_keys() == vec!["mi_luc"]);
    p.npc_traits = mk_nt(|n| n.lifestyle = Some("hunter".into()));
    let shh = sh_of(g, &p);
    assert!(shh.total("attack_pct") == 0.0 && sc_atk(&shh, "creature"));
    let mut pcp = mk_p("hoa=70", 45.0, 1, 0);
    add_tech(&mut pcp, "m:1:main:hoa:6:attack_pct:10:0");
    pcp.main_tech = Some("m".into());
    let base_atk = sh_of(g, &pcp).total("attack_pct");
    set_tal(&mut pcp, "quick_minded", 3);
    assert!(sh_of(g, &pcp).total("attack_pct") > base_atk);
    let mut ptie = mk_p("hoa=40,kim=40", 50.0, 1, 0);
    ptie.npc_traits = mk_nt(|n| n.path = vec!["pure_root_devotee".into()]);
    assert!(sc_atk(&sh_of(g, &ptie), "kim"));
    let lcw = lc("|phong=60");
    assert!(tr::own_top_element(&lc("thuy=40,moc=40")) == Some("moc"));
    assert!(tr::own_top_element(&lcw).is_none());
    lcw.write_to_person(&mut ptie);
    assert!(sh_of(g, &ptie).scoped_lines().is_empty());
}

#[test]
fn cultivation_ladder_soft_knee_overflow_and_resolve_attempt() {
    let g = &load_gd().expect("gd");
    let rl = [1, 10, 11, 40, 41, 80, 81, 101, 110].map(|l| lad::realm_of_level(g, l));
    assert!(rl == [0, 0, 1, 1, 2, 2, 3, 4, 4]);
    assert!(lad::clamp_level(g, 0) == 1 && lad::clamp_level(g, 111) == 110);
    assert!(lad::stage_starts(g, 1) == [21, 31, 40] && eq(lad::stage_mult(g, 3), 2.571_353));
    assert!(lad::layer_of_level(g, 10) == 10 && lad::layer_of_level(g, 11) == 0);
    let c_lv = [1, 5, 9, 11, 25, 39, 41, 60, 79, 81, 90, 99, 101, 105, 109];
    let c_w = [
        39.55, 96.87, 237.29, 105.70, 183.08, 317.10, 590.03, 1021.96, 1770.09, 7935.87, 13745.33,
        23807.62, 111_535.09, 193_184.44, 334_605.27,
    ];
    assert!((0..15).all(|i| (lad::level_cost(g, c_lv[i]) - c_w[i]).abs() <= c_w[i] * 0.001));
    for (i, &bar) in [230.0, 2360.0, 14096.0, 65821.0, 0.0].iter().enumerate() {
        let b = lad::band(g, i as i64);
        let sum: f64 = (b[0]..b[1]).map(|l| lad::level_cost(g, l)).sum();
        let cl = g.realms.iter().nth(i).expect("r").2.climb_total;
        assert!((sum - cl).abs() <= cl * 1e-6 && (lad::bar_cost(g, i as i64) - bar).abs() <= 0.01);
    }
    let pts = [1, 10, 11, 40, 41, 80, 81, 100, 101, 110].map(|l| lad::points_total(g, l));
    assert!(pts == [2, 51, 82, 120, 161, 216, 278, 357, 458, 566]);
    let mut g_nb = g.clone();
    if let Some(DataVal::Map(lm)) = g_nb.cultivation_realms_meta.sections.get_mut("ladder") {
        lm.insert("great_breakthrough_bonus".into(), DataVal::List(vec![]));
        lm.insert("small_breakthrough_bonus".into(), DataVal::List(vec![]));
    }
    assert_eq!(lad::points_total(&g_nb, 7), 8);
    let step = |p: &PersonRecord, tv| cult::tu_vi_step_plan(p, g, tv);
    let s3 = step(&mk_at(g, 3, "hoa=50", 50.0), 358.40);
    let s9 = step(&mk_at(g, 9, "hoa=50", 50.0), 536.89);
    assert!(s3.level == 7 && s3.stage == 2 && s3.levels_gained == 4);
    assert!(s9.level == 10 && s9.at_bottleneck && (s9.tu_vi - 230.0).abs() < 0.01);
    assert!((s9.wasted - 69.60).abs() < 0.05);
    let mut p25 = mk_at(g, 25, "hoa=50", 50.0);
    p25.level_peak = 26;
    let s110 = step(&mk_at(g, 110, "hoa=50", 50.0), 1e6);
    assert!(step(&p25, lad::level_cost(g, 25)).tree_points_gained == 0 && s110.capped);
    assert!(!s110.at_bottleneck && s110.levels_gained == 0);
    let p15 = mk_at(g, 15, "hoa=50", 50.0);
    let cfg = cp::CongPhapConfig::from_game_data(g);
    let mut sh_r = StatSheet::new(g, false, false);
    add_m(&mut sh_r, "cultivation_speed_pct", 6.0);
    let ro = cult::cultivation_rate(&p15, g, &sh_r, 1.0, false, 1.0, &cfg).total;
    let rd_r = cult::cultivation_rate(&p15, g, &sh_r, 1.0, true, 1.0, &cfg).total;
    assert!((ro - 25.0 * 0.15 * 1.25 * 1.06).abs() < 1e-3 && (rd_r - ro * 1.2).abs() < 1e-3);
    let sk = |x| cult::soft_knee_extras_pp(x, 10.0, 0.6);
    let h = 1e-5;
    let (fl, fm, fr) = (sk(6.0 - h), sk(6.0), sk(6.0 + h));
    assert!(eq(fm, 6.0) && eq((fm - fl) / h, 1.0) && ((fr - fm) / h - 1.0).abs() < 1e-4);
    let sk_x = [8.0, 10.0, 14.0, 20.0, 30.0];
    let sk_y = [7.726_092, 9.064_954, 11.083_787, 13.223_837, 15.656_627];
    assert!((0..5).all(|i| (sk(sk_x[i]) - sk_y[i]).abs() < 1e-4));
    assert!(sk(f64::NAN) == 0.0 && cult::soft_knee_extras_pp(10.0, 0.0, 0.6) == 0.0);
    let om = |x| cult::overflow_backlash_mitigation(x, 10.0);
    let ov_x = [0.0, 5.0, 10.0, 20.0, 40.0];
    let ov_y = [0.0, 5.0 / 15.0, 0.5, 20.0 / 30.0, 0.8];
    assert!((0..5).all(|i| eq(om(ov_x[i]), ov_y[i])));
    assert!(om(100.0) < 1.0 && om(f64::NAN) == 0.0);
    let mut g1 = mk_gate(g, 1, "hoa=50", 100.0);
    g1.failed_pills = 1;
    let mut sh1 = sh_of(g, &g1);
    let bc = "breakthrough_chance";
    sh1.add_mod(ModSource::with_kind("k", bc, 8.0, ModKind::Tree));
    add_m(&mut sh1, bc, 4.0);
    sh1.add_mod(ModSource::with_kind("k", bc, 12.0, ModKind::Perk));
    let n5 = |a: f64, b: f64| (a - b).abs() < 1e-5;
    let eb = cult::breakthrough_extras_breakdown(&g1, g, &sh1, 5, 0.0);
    assert!(n5(eb.raw_extras_pp, 24.545_177) && n5(eb.effective_extras_pp, 14.452_536));
    assert!(n5(eb.overflow_pp, 14.545_177) && n5(eb.backlash_mitigation_frac, 0.592_588));
    let g2 = mk_gate(g, 2, "hoa=50", 50.0);
    let b1 = cult::breakthrough_chance(&g1, g, &sh1, 5, true, 0.0).total;
    let b2 = cult::breakthrough_chance(&g2, g, &sh_of(g, &g2), -1, true, 0.0).total;
    // T-025 calibrated FE->CF `pill_chance = 0.037`, escalating `failure_insight`: 1 fail = +0.03,
    // 4 fails = 3+5+7+9 = +0.24, cap = 0.36.
    // `b1 = 0.037 + 0.14452536 + 0.12 + 0.03 + 0.05 = 0.38152536`.
    assert!(n5(b1, 0.381_525) && eq(b2, 0.001_184) && eq(cult::failure_insight(g, 4), 0.24));
    assert!(eq(cult::failure_insight(g, 10), 0.36));
    assert!((att::q_retry(g, 0.5, 0.0, 0.5, 0.32) - (0.10 - 0.0096) / 0.5).abs() < 1e-9);
    assert!(!att::breakthrough_condition(&g1, g, 1.39).met);
    assert!(att::breakthrough_condition(&g1, g, 1.4).met);
    let rng = GodotPcg32::from_seed;
    let s_win = find_seed(|u1, _| u1 < 0.5).expect("win");
    let mut pw = mk_gate(g, 1, "hoa=50", 50.0);
    pw.failed_pills = 2;
    let (sh_w, mut rw, mut rr) = (sh_of(g, &pw), rng(s_win), rng(s_win));
    let _ = rr.randf();
    let ow = att::resolve_attempt(&mut pw, g, &sh_w, &mut rw, 0.5, &pill(0));
    assert!(ow.success && rw.state() == rr.state() && pw.realm_index == 2);
    assert!(pw.level == 41 && ow.points == 41 && pw.failed_pills == 0);
    g1.failed_pills = 0;
    let bar_ov = g1.tu_vi;
    let mut sh_ov = sh_of(g, &g1);
    add_m(&mut sh_ov, "breakthrough_chance", 5.0);
    let mut rf = rng(find_seed(|u1, u2| u1 >= 0.1 && u2 >= 0.5).expect("fail"));
    let ov = att::resolve_attempt(&mut g1, g, &sh_ov, &mut rf, 0.1, &pill(5));
    assert!(!ov.success && n5(ov.overflow_pp, 10.0) && eq(ov.backlash_mitigation_frac, 0.5));
    assert!((ov.tu_vi_lost - bar_ov * 0.15).abs() < 0.05 && n5(ov.tam_ma_gained, 7.5));
    let s_die = find_seed(|u1, u2| u1 >= 0.1 && u2 < 0.5).expect("die");
    let mut pd = mk_gate(g, 1, "hoa=50", 10.0);
    pd.tam_ma = 80.0;
    let (sh_d, mut r_d, mut r_d2) = (sh_of(g, &pd), rng(s_die), rng(s_die));
    let (_, _) = (r_d2.randf(), r_d2.randf());
    let rd = att::resolve_attempt(&mut pd, g, &sh_d, &mut r_d, 0.1, &Default::default());
    assert!(!rd.success && rd.backlash && rd.died && pd.failed_pills == 0 && pd.bare_attempts == 1);
    assert_eq!(r_d.state(), r_d2.state());
}

#[test]
fn cong_phap_and_progression_edges_itemized_kind_perk_breakdown() {
    let g = &load_gd().expect("gd");
    let cfg = cp::CongPhapConfig::from_game_data(g);
    let hs = "moc:thuy=1.15 thuy:moc=1 moc:kim=0.6 kim:moc=0.6 moc,kim:thuy=1 \
        phong:thuy=1 loi:hoa=0.6 tho:quang=1.15 kim:quang=0.6";
    for item in hs.split_whitespace() {
        let (ab, w) = item.split_once('=').expect("eq");
        let (a, m) = ab.split_once(':').expect("col");
        let av: Vec<String> = a.split(',').map(str::to_owned).collect();
        let mv: Vec<String> = m.split(',').map(str::to_owned).collect();
        assert_eq!(cp::harmony(g, &cfg, &av, &mv), w.parse::<f64>().expect("f"));
    }
    let sf = |p: &PersonRecord, l: &LinhCan| cp::speed_factor(p, l, 0.3, &cfg);
    let mut p_spd = mk_at(g, 41, "moc=40,hoa=86", 45.0);
    add_tech(&mut p_spd, "a:1:main:moc,hoa:8");
    p_spd.main_tech = Some("a".into());
    let lc_spd = LinhCan::from_person(&p_spd);
    assert!((sf(&p_spd, &lc_spd).0 - 2.0 / 1.22 * 0.63 * 0.94).abs() < 1e-6);
    p_spd.realm_index = 3;
    let (bm, blbl) = sf(&p_spd, &lc_spd);
    assert!(eq(bm, 0.258) && blbl.contains("crude floor"));
    let tmr = &cfg.tier_max_realm;
    for r in 0..5_i64 {
        let par = tmr.iter().position(|&mr| mr >= r).unwrap_or(3) as i64;
        let mut pr = mk_p("hoa=50", 45.0, r, 0);
        let lay = (3 * (r + 1)).min([6, 9, 12, 15][par as usize]);
        add_tech(&mut pr, &format!("m:{par}:main:hoa:{lay}"));
        pr.main_tech = Some("m".into());
        assert!(eq(sf(&pr, &LinhCan::from_person(&pr)).0, 1.0));
    }
    let mut p_bon = mk_p("moc=70,thuy=50", 45.0, 0, 0);
    add_tech(&mut p_bon, "main:0:main:thuy:1");
    add_tech(&mut p_bon, "art:1:secret:moc:6:attack_pct:12:0");
    (p_bon.main_tech, p_bon.aux_tech) = (Some("main".into()), vec!["art".into(), String::new()]);
    let bl = cp::bonus_lines(&p_bon, g, &LinhCan::from_person(&p_bon), 50.0, 45.0, &cfg);
    assert!(eq(bl[0].value, 12.0 * 0.7375 * 1.2 * 1.15));
    assert_eq!(sh_of(g, &p_bon).total("attack_pct"), 12.2);
    let mut p_ad = mk_p("moc=75||kim=15", 45.0, 1, 0);
    let lc_ad = LinhCan::from_person(&p_ad);
    add_tech(&mut p_ad, "raw:1:main:kim:6");
    add_tech(&mut p_ad, "ad:1:main:kim:6:attack_pct:10:1");
    let raw_v = cp::technique_entry(&p_ad, "raw").expect("raw");
    let ad_v = cp::technique_entry(&p_ad, "ad").expect("ad");
    assert!(!cp::usable(&lc_ad, &raw_v) && cp::avg_purity(&lc_ad, &raw_v) == 0.0);
    assert!(cp::usable(&lc_ad, &ad_v) && cp::is_adapted_bypass(&lc_ad, &ad_v));
    assert!(eq(cp::efficiency_mult(&lc_ad, &ad_v), 0.90));
    p_ad.main_tech = Some("ad".into());
    let ad_v0 = cp::bonus_lines(&p_ad, g, &lc_ad, 50.0, 45.0, &cfg)[0].value;
    assert!(eq(ad_v0, 10.0 * 0.7375 * 1.25 * 0.90));
    assert!(eq(cpp::layer_cost(&cfg, 2, 11, 3), 165.0 * 0.33 * 1.4));
    assert!((cpp::layer_cost(&cfg, 2, 11, 4) - 165.0 * 0.33 * 1.4 * 0.25).abs() < 1e-6);
    let mut p_sl = mk_p("hoa=86,moc=40", 45.0, 1, 0);
    add_tech(&mut p_sl, "m1:0:main:hoa:5");
    add_tech(&mut p_sl, "s1:0:secret:hoa:1");
    use cpp::TechSlot as TS;
    let sl = |p: &mut PersonRecord, t| cpp::set_slot(p, g, t, "m1");
    assert!(sl(&mut p_sl, TS::Aux(0)).is_err() && sl(&mut p_sl, TS::Second).is_err());
    assert!(cpp::set_slot(&mut p_sl, g, TS::Aux(0), "s1").is_ok());
    set_meta(&mut p_sl, "[6]", &[]).expect("c6");
    assert!(sl(&mut p_sl, TS::Second).is_ok() && sl(&mut p_sl, TS::Main).is_ok());
    assert!(p_sl.main_tech.as_deref() == Some("m1") && p_sl.second_tech.is_none());
    let mut pu = mk_p("kim=80", 50.0, 2, 0);
    pu.main_tech = Some("thien_kim".into());
    let rec = PersonTechRecord {
        layer: Some(1),
        ..Default::default()
    };
    pu.techniques.insert("thien_kim".into(), rec);
    assert!(!cpp::season_tick_with_gd(&mut pu, &cfg, 100.0, true, 100.0, g).is_empty());
    assert!(pu.techniques.get("thien_kim").and_then(|t| t.seal_seasons) == Some(1));
    let mut p_tho = mk_p("hoa=50", 50.0, 0, 0);
    let l0 = ch::lifespan_max(&p_tho, g, &sh_of(g, &p_tho)).total;
    set_meta(&mut p_tho, "", &["tho_nguyen"]).expect("tho");
    assert!((ch::lifespan_max(&p_tho, g, &sh_of(g, &p_tho)).total - l0 * 1.20).abs() < 1e-6);
    let mut pf = mk_p("tho=50,moc=50", 50.0, 0, 0);
    let lcf = LinhCan::from_person(&pf);
    let mut shf0 = sh_of(g, &pf);
    set_meta(&mut pf, "", &["to_truyen_linh_dien"]).expect("farm");
    let mut shf1 = sh_of(g, &pf);
    add_m(&mut shf0, "field_plots", 10.0);
    add_m(&mut shf1, "field_plots", 10.0);
    let dfp = ch::field_plots(&lcf, g, &shf1, 3).total - ch::field_plots(&lcf, g, &shf0, 3).total;
    assert!(eq(dfp, 1.0) && (shf1.total("herb_growth_pct") - 10.0 * gmath::ln(5.0)).abs() < 0.01);
    let mut pd = mk_p("hoa=60", 50.0, 0, 0);
    let shd0 = sh_of(g, &pd);
    set_meta(&mut pd, "", &["dan_tam"]).expect("dan");
    let shd1 = sh_of(g, &pd);
    let ro = |a| recipe_odds_gd(g, "truc_co_dan", 0, 60.0, 50.0, a, 0.0);
    let o0 = ro(shd0.total("alchemy_success")).expect("o0").total;
    let o1 = ro(shd1.total("alchemy_success")).expect("o1").total;
    assert!(((100.0 - o1) - (100.0 - o0) / 1.15).abs() < 1e-4);
    let bt = |p: &PersonRecord, sh: &StatSheet, t| cult::breakthrough_chance(p, g, sh, 0, t, 0.0);
    assert!(eq(shd1.total("pill_effect_pct"), 25.0));
    assert!(eq(bt(&pd, &shd1, false).total, bt(&pd, &shd0, false).total));
    let s_fail = find_seed(|u1, u2| u1 >= 0.1 && u2 >= 0.9).expect("fail");
    for (m_opt, want_tm) in [(None, 7.5_f64), (Some(0.25), 3.75), (Some(0.0), 0.0)] {
        let mut gm = g.clone();
        if let Some(m) = m_opt
            && let Some(DataVal::Map(pl)) = gm.character_edges.sections.get_mut("player")
        {
            pl.insert("safe_failure_tam_ma_mult".into(), DataVal::Float(m));
        }
        let mut p_bd = mk_gate(&gm, 0, "hoa=50", 50.0);
        set_meta(&mut p_bd, "", &["bat_diet_dao_tam"]).expect("bd");
        let (sh_bd, mut r) = (sh_of(&gm, &p_bd), GodotPcg32::from_seed(s_fail));
        let res = att::resolve_attempt(&mut p_bd, &gm, &sh_bd, &mut r, 0.1, &pill(0));
        assert!(!res.success && eq(res.tu_vi_lost, 0.0) && eq(res.tam_ma_gained, want_tm));
    }
    let mut p_die = mk_gate(g, 0, "hoa=50", 10.0);
    p_die.tam_ma = 85.0;
    set_meta(&mut p_die, "", &["bat_diet_dao_tam"]).expect("bd");
    let sh_die = sh_of(g, &p_die);
    let mut r_die = GodotPcg32::from_seed(find_seed(|u1, u2| u1 >= 0.1 && u2 < 0.5).expect("d"));
    let rd = att::resolve_attempt(&mut p_die, g, &sh_die, &mut r_die, 0.1, &pill(0));
    assert!(eq(rd.tu_vi_lost, 0.0) && rd.backlash && rd.died);
    let gates = [-1, 0, 1, 2, 3, 4];
    let gb = gates.map(|r| edges::protagonist_gate_bonus(g, r));
    assert!(gb == [0.0, 18.0, 9.0, 18.0, 16.0, 0.0]);
    assert!(gates.map(|r| edges::co_duyen_limit(g, r)) == [0, 3, 3, 2, 2, 0]);
    pd.has_edge = Some(true);
    set_meta(&mut pd, "", &["dao_cot", "co_ngoc_tan_hon"]).expect("perks");
    let sh_on = sh_of(g, &pd);
    let off = SheetContext {
        edge_override: Some(false),
        ..Default::default()
    };
    let sh_off = ch::build_with_context(g, &pd, &off, &[]);
    assert!(eq(sh_on.perk_breakthrough(), 36.0) && eq(sh_off.perk_breakthrough(), 18.0));
    let has_v = |b: &Breakdown, l, v| b.steps.iter().any(|s| s.label_key == l && eq(s.value, v));
    let bst = bt(&pd, &sh_on, false);
    assert!(has_v(&bst, "Thiên mệnh: Đạo Cốt Thiên Sinh", 0.12));
    assert!(has_v(&bst, "Thiên mệnh: Cổ Ngọc Tàn Hồn", 0.06));
    assert!(has_v(&bst, "Thiên mệnh: nhân vật chính", 0.18));
    let sh_num = ch::build_numeric(&pd, g, &SheetContext::default());
    let bnum = bt(&pd, &sh_num, false);
    assert!(has_v(&bnum, "perk_breakthrough", 0.36) && eq(bnum.total, bst.total));
    set_meta(&mut pd, "", &["dao_cot"]).expect("dc");
    if let Some(tp) = pd.thien_phu.as_mut() {
        (tp.ngo_tinh, tp.dao_tam) = (80.0, 90.0);
    }
    let eff0 = cult::soft_knee_extras_pp(6.25, 10.0, 0.6);
    // T-025 calibrated QR->FE `pill_chance = 0.032` (+ 0.18 protag + 0.12 dao_cot + 0.05 tal = 0.382).
    assert!((bt(&pd, &sh_of(g, &pd), true).total - (0.382 + eff0 / 100.0)).abs() < 1e-6);
    let mut p_npc = mk_p("kim=95,hoa=95|loi=80,phong=80", 50.0, 0, 0);
    p_npc.sect_rank = Some("tong_chu".into());
    p_npc.background = Some(parse_json_strict(b"\"rich_family\"", "b").expect("bg"));
    set_meta(&mut p_npc, "", &["dao_cot"]).expect("np");
    assert!(eq(edges::npc_edge_score(&p_npc, g).total, 1.55));
}
