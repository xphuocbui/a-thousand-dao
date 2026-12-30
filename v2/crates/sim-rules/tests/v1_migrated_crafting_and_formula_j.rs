//! Wave 15 M06 v1->v2 migrated crafting, Formula J anti-arbitrage, herbs Formula B,
//! formations, EquipSlots, ItemSets, and item stat invariants against live `assets/data/*.json`.

use std::collections::BTreeSet;
use std::path::PathBuf;

use sim_core::{GodotPcg32, OrdMap, SimResult, gmath};
use sim_data::records_entities::ThienPhuRecord;
use sim_data::{DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord, parse_json_strict};
use sim_rules::character::{self, LinhCan, ModSource, SheetContext, StatSheet};
use sim_rules::crafting::refinery::{self as rf, RefineRequest};
use sim_rules::crafting::{alchemy as al, formations as fm, herbs as hb, talismans as tl};
use sim_rules::interaction_rules::{self, HaggleOptions};
use sim_rules::items::LinearControlOptions;
use sim_rules::items::{self, ARTIFACT_LOCAL_STATS, ControlOptions, EXTRA_SLOT, EquipConfig};

fn load_gd() -> SimResult<GameData> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    GameData::load(&FsAssetSource::new(dir, None))
}

fn near(a: f64, b: f64, e: f64) -> bool {
    (a - b).abs() < e
}

fn cf(m: &OrdMap<String, DataVal>, k: &str, d: f64) -> f64 {
    m.get(k).and_then(DataVal::as_f64).unwrap_or(d)
}

fn pinned_v3_gd(base: &GameData) -> GameData {
    let mut gd = base.clone();
    for (g, v) in gd
        .items_artifacts
        .grades
        .iter_mut()
        .zip([1.0, 2.0, 4.0, 9.0, 20.0])
    {
        if let DataVal::Map(m) = g {
            m.insert("value_mult".to_owned(), DataVal::Float(v));
        }
    }
    gd
}

fn gvm(gd: &GameData, i: usize) -> f64 {
    let g = gd.items_artifacts.grades.get(i).and_then(DataVal::as_map);
    g.map_or(1.0, |m| cf(m, "value_mult", 1.0))
}

fn ord_f64(pairs: &[(&str, f64)]) -> OrdMap<String, f64> {
    let mut m = OrdMap::new();
    for &(k, v) in pairs {
        m.insert(k.to_owned(), v);
    }
    m
}

fn req(op: &str, tier: usize, lv: i64, gd: &GameData) -> RefineRequest {
    let mut r = RefineRequest::default();
    (r.op, r.base_id, r.base_value) = (op.to_owned(), "phi_kiem".to_owned(), 20.0);
    (r.tier, r.skill_level) = (tier, lv);
    r.tier_value_scales = rf::tier_value_scales_from_gd(gd);
    r.grade_power_mults = rf::grade_power_mults_from_gd(gd);
    r
}

fn item(id: &str, base: &str, named: Option<&str>, mods: Option<&str>) -> SimResult<ItemRecord> {
    let mut x = ItemRecord::default();
    (x.id, x.kind, x.name) = (
        id.to_owned(),
        Some("artifact".to_owned()),
        Some(id.to_owned()),
    );
    x.base = (!base.is_empty()).then(|| base.to_owned());
    x.named = named.map(str::to_owned);
    if let Some(s) = mods {
        x.modifiers = Some(parse_json_strict(s.as_bytes(), "m")?);
    }
    Ok(x)
}

fn person(realm: i64, than_hon: f64, caps: Option<&str>) -> SimResult<PersonRecord> {
    let mut p = PersonRecord::default();
    (p.id, p.realm_index) = ("p_m06".to_owned(), realm);
    let mut tp = ThienPhuRecord::default();
    (tp.than_hon, tp.ngo_tinh) = (than_hon, 50.0);
    p.thien_phu = Some(tp);
    if let Some(s) = caps {
        p.capabilities = Some(parse_json_strict(s.as_bytes(), "c")?);
    }
    Ok(p)
}

fn scan_formula_j(gd: &GameData, by_tier: bool) -> (f64, f64, usize) {
    let c = &gd.crafting_refining.config;
    let cv = |k| -> Vec<f64> {
        let Some(l) = c.get(k).and_then(DataVal::as_list) else {
            return Vec::new();
        };
        l.iter().filter_map(DataVal::as_f64).collect()
    };
    let ps_max = cf(c, "max_success", 95.0) / 100.0;
    let (pc, flat_r) = (cf(c, "crit_cap", 0.5), cf(c, "base_fuel_rate", 0.85));
    let (by_t, min_rs) = (cv("base_fuel_rate_by_tier"), cv("min_rarity"));
    let (v_mats, min_lvs) = (cv("v_mat"), cv("min_level"));
    let scales = rf::tier_value_scales_from_gd(gd);
    let gv: [f64; 5] = std::array::from_fn(|g| gvm(gd, g));
    let gp: [f64; 5] = std::array::from_fn(|g| (1.0 - pc) * gv[g] + pc * gv[(g + 1).min(4)]);
    let furns = [0_i64, 2, 5, 10, 20];
    let keep: [f64; 5] = std::array::from_fn(|i| 1.0 - rf::fuel_cut(gd, 100.0, furns[i]));
    let (mut max_ev, mut n) = (0.0_f64, 0_usize);
    for t in 0..5_usize {
        let rate = if by_tier { by_t[t] } else { flat_r };
        let mut ars = vec![min_rs[t]];
        (min_rs[t] as usize..4).for_each(|k| ars.extend([k as f64 + 0.4999, k as f64 + 0.5]));
        if min_rs[t] < 4.0 {
            ars.push(4.0);
        }
        for lv in ((min_lvs[t] as i64) - 1).max(0)..10 {
            for &ar in &ars {
                for rgc in [0.0, 5.0, 9.9999, 10.0, 15.0, 19.9999, 20.0] {
                    let cap = rf::grade_cap(gd, t, lv, ar, rgc);
                    for rho in [1.0, 1.25, 1.5, 2.0, 3.0, 4.0] {
                        let mc = 1.10 * rho * v_mats[t];
                        for (fi, &furn) in furns.iter().enumerate() {
                            let h = rf::grade_heat(gd, t, rho, ar, rgc, furn, 0.0);
                            for sc in [false, true] {
                                let ps = rf::grade_probs_pre_crit(gd, cap, h, sc);
                                let ep: f64 = ps.iter().enumerate().map(|(g, p)| p * gv[g]).sum();
                                let eq: f64 = ps.iter().enumerate().map(|(g, p)| p * gp[g]).sum();
                                for bv in [12.0, 15.0, 18.0, 20.0, 22.0, 25.0] {
                                    let vt = bv * scales[t];
                                    let fu = rf::ceil_pos(vt * ep * rate * keep[fi]) as f64;
                                    max_ev = max_ev.max(vt * eq * ps_max / (mc + fu));
                                    n += 1;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    (0.60 * max_ev, 0.792 * max_ev, n)
}

#[test]
fn refining_telescoping_formula_j_commission_and_kiln() {
    use rf::{OP_COMMISSION, OP_CUSTOM, OP_NAMED, OP_TEMPER_A, OP_TEMPER_B, OP_TIER_RAISE};
    let live = load_gd().expect("load");
    let pinned = pinned_v3_gd(&live);
    let ts = rf::tier_value_scales_from_gd(&live);
    let gm = rf::grade_power_mults_from_gd(&live);
    for gd in [&pinned, &live] {
        let nf = |bv, t, g, gp| {
            let mut r = req(OP_NAMED, t, 9, gd);
            (r.base_value, r.grade) = (bv, g);
            rf::compute_fuel(gd, &r, gp)
        };
        let tr = |bv, ft, g, hoa, furn, gp| {
            let mut r = req(OP_TIER_RAISE, ft + 1, 9, gd);
            (r.base_value, r.from_tier, r.grade) = (bv, ft, g);
            (r.hoa_purity, r.furnace_level_eff) = (hoa, furn);
            rf::compute_fuel(gd, &r, gp)
        };
        let chk_t = |bv, n2, r23, r34, n4, n3, c34| {
            assert!(nf(bv, 2, 3, 1.0) == n2 && tr(bv, 2, 3, 0.0, 0, 1.0) == r23);
            assert!(tr(bv, 3, 3, 0.0, 0, 1.0) == r34 && nf(bv, 4, 3, 1.0) == n4);
            assert!(n2 + r23 + r34 == n4 && nf(bv, 3, 3, 1.0) == n3 && n3 < 40_000);
            assert!(tr(bv, 3, 4, 0.0, 0, 1.0) == c34 && c34 < 300_000);
        };
        chk_t(20.0, 3_564, 20_196, 154_440, 178_200, 23_760, 210_600);
        chk_t(25.0, 4_455, 25_245, 193_050, 222_750, 29_700, 263_250);
        let k23 = tr(20.0, 2, 3, 0.0, 0, 0.85) + tr(20.0, 3, 3, 0.0, 0, 0.85);
        assert_eq!(nf(20.0, 2, 3, 0.85) + k23, nf(20.0, 4, 3, 0.85));
        let chk_d = |f, hoa, ed, ec| {
            let mut r = req(OP_CUSTOM, 4, 9, gd);
            (r.bound, r.rho, r.hoa_purity, r.furnace_level_eff) = (true, 2.0, hoa, f);
            (r.refine_grade_chance, r.forge_scarred) = (10.0, true);
            let d = rf::compute_fuel(gd, &r, 1.0);
            r.tier = 2;
            let c = rf::compute_fuel(gd, &r, 1.0) + tr(20.0, 2, 4, hoa, f, 1.0);
            let tot = c + tr(20.0, 3, 4, hoa, f, 1.0);
            assert!(d == ed && tot == ec && d < tot);
        };
        chk_d(0, 0.0, 107_180, 240_284);
        chk_d(5, 0.0, 100_657, 208_402);
        chk_d(5, 100.0, 88_268, 182_753);
    }
    // Mode A Delta value == 0 + lock_fuel_mult (2x vs forge_scarred 1x), Commission 1.5x & master_level
    let mut ta = req(OP_TEMPER_A, 2, 6, &live);
    (ta.grade, ta.purse_lt) = (2, 1_000_000);
    let ta_o = rf::plan_refine(&live, &ta);
    ta.locked = true;
    let ta_l = rf::plan_refine(&live, &ta);
    ta.forge_scarred = true;
    let ta_s = rf::plan_refine(&live, &ta);
    let out = ta_o.output_item_spec.as_ref().expect("ta");
    assert!(ta_o.ok && ta_l.ok && ta_s.ok && out.tier == 2 && out.grade == 2);
    assert!(ta_l.fuel_cost == ta_o.fuel_cost * 2 && ta_s.fuel_cost == ta_o.fuel_cost);
    let tr_b = rf::tier_raise_fuel_base(&live, 20.0, 1, 2, &ts, &gm);
    let mut cm = req(OP_COMMISSION, 2, 0, &live);
    (cm.from_tier, cm.grade, cm.hoa_purity, cm.furnace_level_eff) = (1, 2, 100.0, 10);
    (cm.forge_level_eff, cm.gp_active, cm.gp_fee, cm.gp_fuel_mult) = (Some(3), true, 500, 0.7);
    cm.purse_lt = 1_000_000;
    let cm_p = rf::plan_refine(&live, &cm);
    assert!(cm_p.ok && !cm_p.use_gp_kiln && cm_p.fee_lt == 0);
    assert_eq!(cm_p.fuel_cost, rf::ceil_pos((tr_b as f64) * 1.5));
    let ml = |r, f| rf::master_level(&live, r, f);
    assert!(ml(0, 0) == 0 && ml(2, 3) == 5 && ml(4, 10) == 9);
    // Strict dan_lo kiln fuel + fee gating across all 5 ops + unbound gp_fuel_mult immunity + haggle
    let chk_k = |op, ft, bnd| {
        let mut r = req(op, 2, 7, &live);
        (r.from_tier, r.grade, r.bound, r.gp_active) = (ft, 2, bnd, true);
        (r.gp_fee, r.gp_fuel_mult, r.gp_craft_divider_pts) = (250, 0.8, 30.0);
        let f_gp = rf::compute_fuel(&live, &r, 0.8);
        let mut rn = r.clone();
        rn.gp_active = false;
        let f_no = rf::compute_fuel(&live, &rn, 1.0);
        r.purse_lt = f_gp + 250;
        let ok = rf::plan_refine(&live, &r);
        r.purse_lt = f_gp + 249;
        let sh = rf::plan_refine(&live, &r);
        assert!(f_gp < f_no && ok.ok && ok.use_gp_kiln && ok.cost_stones == f_gp + 250);
        assert!(!sh.use_gp_kiln && sh.fee_lt == 0);
        let fb = f_gp + 249 >= f_no && sh.ok && sh.fuel_cost == f_no;
        assert!(fb || (!sh.ok && sh.refusal_code == "insufficient_fuel"));
    };
    chk_k(OP_CUSTOM, 0, true);
    chk_k(OP_NAMED, 0, true);
    chk_k(OP_TIER_RAISE, 1, true);
    chk_k(OP_TEMPER_A, 0, false);
    chk_k(OP_TEMPER_B, 0, true);
    let mut unb = req(OP_CUSTOM, 3, 8, &live);
    (unb.hoa_purity, unb.furnace_level_eff, unb.gp_active) = (100.0, 10, true);
    let mut unb_no = unb.clone();
    unb_no.gp_active = false;
    assert!(rf::compute_fuel(&live, &unb, 0.5) == rf::compute_fuel(&live, &unb_no, 1.0));
    for (b, s) in [(10, 9), (100, 99), (100, 150), (1_000, 1_200)] {
        let h = interaction_rules::haggle_prices(b, s, true, HaggleOptions::default());
        assert!(h.sell < h.buy);
    }
    // Exhaustive fine-grid Formula J margin ceiling (pinned v3 + exact corner + live Option A)
    let (p60, p792, p_n) = scan_formula_j(&pinned, false);
    assert!(p_n > 10_000 && p60 <= 1.48 && p792 <= 1.96);
    let cap = rf::grade_cap(&pinned, 3, 5, 4.0, 9.9999);
    let h = rf::grade_heat(&pinned, 3, 1.0, 4.0, 9.9999, 20, 0.0);
    let ps = rf::grade_probs_pre_crit(&pinned, cap, h, false);
    let gv: [f64; 5] = std::array::from_fn(|g| gvm(&pinned, g));
    let pm = |g: usize| 0.5 * (gv[g] + gv[(g + 1).min(4)]);
    let ep: f64 = ps.iter().enumerate().map(|(g, p)| p * pm(g)).sum();
    let mut c = req(OP_CUSTOM, 3, 5, &pinned);
    (c.base_id, c.base_value, c.avg_rarity) = ("an".to_owned(), 25.0, 4.0);
    (c.hoa_purity, c.furnace_level_eff, c.refine_grade_chance) = (100.0, 20, 9.9999);
    let fc = rf::compute_fuel(&pinned, &c, 1.0) as f64;
    let ev = 25.0 * c.tier_value_scales[3] * ep * 0.95 / (1_320.0 + fc);
    assert!(cap == 3 && near(0.60 * ev, 1.4789, 0.002) && near(0.792 * ev, 1.9522, 0.002));
    assert!(p60 >= 0.60 * ev - 1e-6 && p792 >= 0.792 * ev - 1e-6);
    let (l60, l792, l_n) = scan_formula_j(&live, true);
    assert!(l_n == p_n && l60 <= 1.50 && l792 <= 2.00);
}

#[test]
fn refining_f1_f2_f3_f4_breakdown_fuel_cut_forge_scarred_and_affixes() {
    use rf::{OP_COMMISSION, OP_CUSTOM, OP_NAMED, OP_TEMPER_A, OP_TEMPER_B, OP_TIER_RAISE};
    let gd = load_gd().expect("load");
    let pinned = pinned_v3_gd(&gd);
    let sc = |r: &RefineRequest| rf::success_chance(&gd, r).total;
    let mut fe = req(OP_CUSTOM, 1, 3, &gd);
    (fe.kim_purity, fe.hoa_purity, fe.refining_success) = (60.0, 40.0, 4.0);
    (fe.furnace_level_eff, fe.rho) = (2, 2.0);
    let b_fe = rf::success_chance(&gd, &fe);
    assert!(near(b_fe.total, 83.2143, 0.05));
    assert!(!b_fe.steps.iter().any(|s| s.label_key == "rho_bonus"));
    let st = |k| b_fe.steps.iter().find(|s| s.label_key == k).expect(k).value;
    assert!(near(st("difficulty"), 40.0, 1e-4) && near(st("luyen_khi_level"), 18.0, 1e-4));
    assert!(near(st("kim_purity"), 15.0, 1e-4) && near(st("hoa_purity"), 3.2, 1e-4));
    let div_v = st("refining_success_divider");
    assert!(near(st("ngo_tinh"), 5.0, 1e-4) && near(div_v, 18.8 - 18.8 / 1.12, 1e-4));
    let rb = |op, r| rf::rho_bonus_pp(&gd, op, r);
    assert!(rb(OP_CUSTOM, 2.0) == 0.0 && rb(OP_TEMPER_A, 2.0) == 0.0);
    for op in [OP_NAMED, OP_TIER_RAISE, OP_COMMISSION, OP_TEMPER_B] {
        assert!(near(rb(op, 2.0), 5.5452, 0.01) && near(rb(op, 10.0), 15.0, 1e-9));
    }
    let mut lo = req(OP_CUSTOM, 4, 0, &gd);
    (lo.ngo_tinh, lo.refining_success) = (1.0, -50.0);
    assert!(near(sc(&lo), 10.1, 1e-6));
    lo.ngo_tinh = 0.0;
    assert!(near(sc(&lo), 10.0, 1e-6));
    (lo.op, lo.grade, lo.ngo_tinh) = (OP_NAMED.to_owned(), 2, 1.0);
    assert!(near(sc(&lo), 5.0, 1e-9));
    let mut hi = req(OP_CUSTOM, 0, 9, &gd);
    (hi.kim_purity, hi.hoa_purity) = (100.0, 50.0);
    assert!(near(sc(&hi), 95.0, 1e-9));
    let fc80 = rf::fuel_cut(&gd, 80.0, 0);
    assert!(rf::fuel_cut(&gd, 0.0, 0) == 0.0 && near(fc80, 0.40 * (0.24 / 0.54), 1e-6));
    let ce = rf::fuel_cut(&gd, 1000.0, 100);
    assert!(ce > 0.35 && ce < 0.40 && rf::fuel_cut_with_bonus(&gd, 1000.0, 100, 100.0) < 0.40);
    let mut t2 = req(OP_CUSTOM, 2, 6, &gd);
    (t2.bound, t2.avg_rarity, t2.rho) = (true, 3.0, 2.0);
    (t2.hoa_purity, t2.furnace_level_eff) = (60.0, 2);
    assert_eq!(rf::compute_fuel(&pinned, &t2, 1.0), 1_666);
    let c2 = rf::grade_cap(&gd, 2, 6, 3.0, 0.0);
    let h2 = rf::grade_heat(&gd, 2, 2.0, 3.0, 0.0, 2, 0.0);
    let (ev, ep) = rf::expected_grade_mults(&gd, c2, h2, false);
    let kp = 1.0 - rf::fuel_cut(&gd, 60.0, 2);
    let mut t2u = t2.clone();
    t2u.bound = false;
    assert!(rf::compute_fuel(&gd, &t2u, 1.0) == rf::ceil_pos(1_200.0 * ev * 0.58 * kp));
    assert!(rf::compute_fuel(&gd, &t2, 1.0) == rf::ceil_pos(1_200.0 * ep * kp));
    assert_eq!(rf::required_v_struct(&gd, 1, OP_NAMED, 1), 144);
    assert_eq!(rf::required_v_struct(&gd, 2, OP_TEMPER_A, 0), 225);
    assert_eq!(rf::required_min_level(&gd, 2, OP_CUSTOM, 0), 4);
    let mut r2 = req(OP_CUSTOM, 2, 2, &gd);
    r2.purse_lt = 500_000;
    assert_eq!(rf::plan_refine(&gd, &r2).refusal_code, "skill_too_low");
    r2.skill_level = 3;
    assert!(rf::plan_refine(&gd, &r2).ok);
    (r2.op, r2.tier, r2.grade, r2.skill_level) = (OP_NAMED.to_owned(), 1, 3, 6);
    assert!(rf::plan_refine(&gd, &r2).refusal_code == "tier_below_blueprint_min");
    // F3 grade_cap, grade_heat, forge_scarred clamp (+ cap=0 guard), & F4 weighted affixes
    let gc = |t, l, a, g| rf::grade_cap(&gd, t, l, a, g);
    assert!(gc(2, 4, 3.0, 0.0) == 3 && gc(2, 4, 3.0, 10.0) == 4 && gc(2, 4, 3.0, -10.0) == 3);
    assert!(gc(2, 4, 3.4999, 0.0) == 3 && gc(2, 4, 3.95, 0.0) == 4 && gc(0, 9, 4.0, 20.0) == 2);
    let gh = |rho, g| rf::grade_heat(&gd, 2, rho, 3.0, g, 0, 0.0);
    let (s0, s2) = (gh(1.0, 0.0), gh(2.0, 0.0));
    assert!(near(s0, 1.0, 1e-9) && near(s2, 1.4505, 0.001));
    assert!(near(gh(1.0, 10.0), s0 + 0.25, 1e-9) && near(gh(1.0, -10.0), s0, 1e-9));
    let pb = rf::grade_probs_pre_crit(&gd, 4, 1.0, false);
    let p2 = rf::grade_probs_pre_crit(&gd, 4, s2, false);
    let ps = rf::grade_probs_pre_crit(&gd, 4, s2, true);
    assert!(near(pb[0], 0.40, 1e-6) && near(pb[1], 0.30, 1e-6) && near(pb[2], 0.18, 1e-6));
    assert!(near(pb[3], 0.09, 1e-6) && near(pb[4], 0.03, 1e-6));
    assert!(near(ps[0], 0.0, 1e-9) && near(ps[1], 0.515, 0.002) && near(ps[2], 0.234, 0.002));
    assert!(near(ps[3], 0.169, 0.002) && near(ps[4], 0.082, 0.002) && near(ps[4], p2[4], 1e-12));
    assert_eq!(rf::grade_probs_pre_crit(&gd, 0, s2, true), [1.0]);
    let bases = rf::artifact_bases_from_gd(&gd);
    let want = ["phi_kiem", "an", "nhan", "ngoc_boi", "giap"];
    assert!(want.iter().all(|b| bases.iter().any(|x| x == b)));
    assert!((0..=4).all(|g| rf::artifact_affix_count_for_grade(&gd, g) == g));
    assert!(rf::grade_power_mult(&gd, &rf::grade_power_mults_from_gd(&gd), 4) == 3.0);
    let forced = ord_f64(&[("liet", 999.0), ("kien", 999.0), ("nguyen_to", 999.0)]);
    for role in ["ring", "necklace"] {
        let rl = [role.to_owned()];
        for s in 1..=50_u64 {
            let (mut r1, mut r2) = (GodotPcg32::from_seed(s), GodotPcg32::from_seed(s + 1000));
            let ws = rf::roll_weighted_affixes_gd(&gd, 2, &rl, "hoa", 4, &forced, &mut r1);
            let us = rf::roll_affixes_for_element_gd(&gd, 2, &rl, "hoa", 4, &mut r2);
            let ok = |a: &rf::RolledAffix| !matches!(a.id.as_str(), "liet" | "kien" | "nguyen_to");
            assert!(ws.iter().all(ok) && us.iter().all(ok));
        }
    }
    let wr = ["weapon".to_owned()];
    let mut bw = ord_f64(&[("nguyen_to", 500.0), ("ho_than", 36.0)]);
    bw.insert("liet".to_owned(), 60.0);
    bw.insert("kien".to_owned(), 60.0);
    for s in 1..=30_u64 {
        let mut r = GodotPcg32::from_seed(s);
        let got = rf::roll_weighted_affixes_gd(&gd, 1, &wr, "", 3, &bw, &mut r);
        let u: BTreeSet<&str> = got.iter().map(|a| a.id.as_str()).collect();
        assert!(got.len() == 3 && u.len() == 3 && !u.contains("nguyen_to"));
    }
    let mut mw = ord_f64(&[("liet", 60.0), ("thiet_bich", 30.0)]);
    mw.insert("nguyen_to".to_owned(), 45.0);
    mw.insert("kien".to_owned(), 0.0);
    let rw = |c, m, r: &mut GodotPcg32| rf::roll_weighted_affixes_gd(&gd, 2, &wr, "kim", c, m, r);
    let (mut biased, mut base, emp) = (0_usize, 0_usize, OrdMap::new());
    let hit = |a: &rf::RolledAffix| matches!(a.id.as_str(), "liet" | "thiet_bich" | "nguyen_to");
    for s in 1..=300_u64 {
        let (mut rb, mut ru) = (GodotPcg32::from_seed(s), GodotPcg32::from_seed(s));
        let (w, u) = (rw(2, &mw, &mut rb), rw(2, &emp, &mut ru));
        assert!(w.iter().all(|a| a.id != "kien"));
        biased += w.iter().filter(|a| hit(a)).count();
        base += u.iter().filter(|a| hit(a)).count();
    }
    assert!(biased > base + 40);
    let (mut rd, mut rs) = (GodotPcg32::from_seed(707), GodotPcg32::from_seed(707));
    let out = rw(3, &mw, &mut rd);
    for _ in 0..(out.len() * 2) {
        let _ = rs.randf();
    }
    assert_eq!(rd.state(), rs.state());
}

#[test]
fn talisman_f1_f2_phu_bao_keep_and_50k_formula_h_conservation() {
    let gd = load_gd().expect("load");
    assert_eq!(tl::all_talisman_ids_gd(&gd).len(), 12);
    let odds = |tpl, tier, lv, th, tw, em, alt, hall| {
        let mut i = tl::TalismanOddsInput::default();
        (i.template_id, i.tier, i.skill_lv, i.than_hon) = (tpl, tier, lv, th);
        (i.thuy_purity, i.elem_match_purity, i.altar_level_eff) = (tw, em, alt);
        (i.talisman_success_total, i.seat_hall_success) = (hall, hall);
        tl::talisman_odds_gd(&gd, &i).expect(tpl)
    };
    let fe = odds("hoa_cau", 1, 3, 70.0, 40.0, 60.0, 2, 0.0);
    assert!(near(fe.total, 80.74, 0.05));
    let has = |k| fe.steps.iter().any(|s| s.label_key == k);
    assert!(has("difficulty") && has("phu_dao_level") && has("than_hon"));
    assert!(has("thuy_ink_affinity") && has("element_match") && has("talisman_success"));
    let sc =
        |d, lv, th, tw, em, ts| tl::success_chance_from_inputs(&gd, d, lv, th, tw, em, ts).total;
    let b90 = sc(90.0, 0, 1.0, -20.0, -10.0, -50.0);
    assert!(!b90.is_nan() && near(b90, 5.0, 1e-6));
    assert!(near(sc(55.0, 0, 1.0, -20.0, -10.0, -50.0), 35.20, 0.05));
    assert!(near(sc(45.0, 9, 100.0, 80.0, 80.0, 20.0), 95.0, 1e-6));
    let o2 = |t, r, tw, em| odds(t, r, 2, 50.0, tw, em, 0, 0.0).total;
    assert!(near(o2("an_than", 1, 60.0, 60.0), 70.80, 0.05));
    assert!(near(o2("kim_cuong", 0, 0.0, 0.0), 67.00, 0.05));
    assert!(near(o2("hoa_cau", 1, 20.0, 50.0), 66.10, 0.05));
    assert!(near(sc(65.0, 2, 50.0, 0.0, 75.0, 0.0), 58.25, 0.05));
    assert!(near(sc(65.0, 2, 50.0, 0.0, 60.0, 0.0), 56.00, 0.05));
    assert!(near(tl::altar_success_bonus(&gd, 2, 6.0), 2.0, 1e-9));
    assert_eq!(tl::altar_success_bonus(&gd, 1, 6.0), 0.0);
    let both = odds("hoa_cau", 1, 3, 70.0, 40.0, 60.0, 2, 6.0).total;
    assert!(near(both, fe.total, 1e-6));
    assert!(tl::talisman_tier_value_gd(&gd, "hoa_cau", 1, false) == Some(24));
    let ink = |u, tw, a, y, p| tl::ink_cost_full(&gd, u, tw, a, false, y, p);
    assert!(ink(4, 0.0, 0, 6.0, 0.0) == 11 && ink(40, 0.0, 0, 3.0, 0.0) == 53);
    assert!(ink(300, 0.0, 0, 1.0, 0.0) == 132 && ink(24, 60.0, 2, 6.0, -10.0) == 52);
    assert!(ink(4, 80.0, 0, 6.0, 40.0) == 13 && ink(4, 0.0, 0, 6.0, 40.0) == 15);
    assert_eq!(ink(4, 1e6, 1000, 6.0, -5e5), 6);
    let uv = tl::talisman_tier_value_gd(&gd, "black-frost-seal", 2, true).expect("uv");
    let pb_ink = tl::ink_cost_full(&gd, uv, 0.0, 0, true, 3.0, 0.0);
    assert!(pb_ink == tl::ink_cost_full(&gd, uv, 200.0, 10, true, 3.0, -60.0));
    // T-048: phu_bao_ink_frac tuned 1.25 -> 0.90 (~0.90x V_appraised, ~1.09x incl. structural mats).
    assert_eq!(pb_ink, tl::ceil_pos((uv as f64) * 3.0 * 0.90));
    let mut pbi = tl::TalismanDrawInput::default();
    (pbi.template_id, pbi.tier, pbi.realm_index) = ("black-frost-seal", 2, Some(2));
    (pbi.known_pattern, pbi.is_phu_bao, pbi.skill_lv) = (Some(true), true, 6);
    (pbi.purse_lt, pbi.thuy_purity, pbi.altar_level_eff) = (1_000_000, 150.0, 8);
    pbi.talisman_ink_pct = -50.0;
    let pbp = tl::plan_draw(&gd, &pbi);
    assert!(pbp.ok && pbp.fuel_cost == pb_ink);
    let mut sd = tl::TalismanDrawInput::default();
    (sd.template_id, sd.tier, sd.skill_lv, sd.purse_lt) = ("suc_dia", 2, 6, 99_999);
    assert_eq!(tl::plan_draw(&gd, &sd).refusal_code, "pattern_required");
    let mut sh = StatSheet::new(&gd, false, false);
    assert_eq!(tl::fight_stock_cap(Some(&sh), &gd), 3);
    sh.add_mod(ModSource::plain("c13", "talisman_keep_pct", 30.0));
    assert!(near(tl::p_keep(Some(&sh), &gd), 30.0 / 130.0, 1e-9));
    sh.add_mod(ModSource::plain("ex", "talisman_keep_pct", 60.0));
    assert!(near(tl::p_keep(Some(&sh), &gd), 90.0 / 190.0, 1e-9));
    let mut sn = StatSheet::new(&gd, false, false);
    sn.add_mod(ModSource::plain("neg", "talisman_keep_pct", -40.0));
    sn.add_mod(ModSource::plain("stk", "talisman_stock", 2.9));
    let mut rk = GodotPcg32::from_seed(42);
    let s0 = rk.state();
    assert!(tl::fight_stock_cap(Some(&sn), &gd) == 5 && tl::p_keep(Some(&sn), &gd) == 0.0);
    assert!(!tl::roll_keep(Some(&sn), &gd, &mut rk) && rk.state() == s0);
    let cfg = &gd.crafting_talismans.config;
    let (refund, frac) = (
        cf(cfg, "calligrapher_fail_refund", 0.5),
        cf(cfg, "ink_frac", 0.44),
    );
    assert!(ink(1, 0.0, 0, 1.0, 0.0) == 1 && (1_i64 - gmath::floori(refund)).max(1) == 1);
    let mut rng = GodotPcg32::from_seed(18_002);
    let start = 1_000_000_000_i64;
    let (mut purse, mut burned, mut bad) = (start, 0_i64, 0_u64);
    for t in 0..50_000_u32 {
        let (u, y) = (
            i64::from(rng.randi_range(1, 4800)),
            i64::from(rng.randi_range(1, 6)),
        );
        let (uv, yb) = if t.is_multiple_of(50) { (1, 1) } else { (u, y) };
        let tw = f64::from(rng.randf_range(-10.0, 200.0));
        let pct = f64::from(rng.randf_range(-150.0, 150.0));
        let alt = i64::from(rng.randi_range(0, 12));
        let iv = ink(uv, tw, alt, yb as f64, pct);
        let fl = tl::ceil_pos((uv as f64) * (yb as f64) * frac * 0.50);
        bad += u64::from(iv < 1 || (pct <= 0.0 && iv < fl));
        let (succ, cal) = (f64::from(rng.randf()) < 0.5, f64::from(rng.randf()) < 0.5);
        let rf_est = gmath::floori(refund * (iv as f64));
        let rf_lt = if !succ && cal { rf_est } else { 0 };
        let net = if succ { iv } else { (iv - rf_lt).max(1) };
        (bad, purse, burned) = (bad + u64::from(net < 1), purse - net, burned + net);
    }
    assert!(bad == 0 && start - purse == burned && purse + burned == start);
}

#[test]
fn formations_f1_f2_cost_max_level_upkeep_gp_cap15_and_plan_build() {
    let gd = load_gd().expect("load");
    assert_eq!(fm::all_formation_ids_gd(&gd).len(), 12);
    let bc = |id, lv| {
        let c = fm::build_cost(&gd, id, lv);
        (c.lt, c.materials, c.rarity)
    };
    assert!(bc("tu_linh", 1) == (150, 1, 2) && bc("tu_linh", 2) == (375, 2, 2));
    assert!(bc("tu_linh", 3) == (938, 3, 2) && bc("tu_linh", 0) == (150, 1, 2));
    assert_eq!(bc("missing", 1), (0, 0, 0));
    assert!(fm::max_level(6, 0) == 7 && fm::max_level(-3, -2) == 1);
    assert_eq!(fm::formation_max_level_gd(&gd, "tu_linh", 6, 2), 9);
    let mut lvls = OrdMap::new();
    lvls.insert("tu_linh".to_owned(), 4);
    let up = |l: &OrdMap<String, i64>, tho| fm::upkeep(&gd, l, tho, 5, 1.0);
    assert!(up(&lvls, 0.0) == 40 && up(&lvls, 50.0) == 32 && up(&lvls, 300.0) == 4);
    lvls.insert("tu_linh".to_owned(), 5);
    assert_eq!(fm::upkeep_with_gp(&gd, &lvls, 0.0, 2, 2.0, false, None), 50);
    assert_eq!(fm::upkeep_with_gp(&gd, &lvls, 0.0, 2, 2.0, true, None), 80);
    assert_eq!(fm::upkeep(&gd, &lvls, 0.0, 2, 2.0), 80);
    lvls.insert("ho_son".to_owned(), 2);
    let up_gp = |active, mult| {
        let gp = fm::TuLinhUpkeepDiscount {
            active,
            mult,
            min_upkeep: 1,
        };
        fm::upkeep_with_gp(&gd, &lvls, 0.0, 5, 1.0, false, Some(gp))
    };
    assert!(up_gp(true, 0.5) == 37 && up_gp(false, 0.5) == 62 && up_gp(true, 0.001) == 13);
    let pr = fm::protective(&gd, 3, 20.0, 10_000.0);
    let pr0 = fm::protective(&gd, 0, 50.0, 10_000.0);
    assert!(near(pr.defense_pct, 33.0, 1e-9) && pr.burn_lt == 120);
    assert!(pr0.defense_pct == 0.0 && pr0.burn_lt == 0);
    let bi = fm::FormationBuildInput {
        formation_id: "tu_linh",
        current_level: 1,
        tran_phap_skill: 1,
        cap15_extra_levels: 0,
        at_home_or_cap14: true,
        purse_lt: 1_000,
        available_materials: 5,
        price_mult: 1.5,
    };
    let deny = |f: fn(&mut fm::FormationBuildInput), code| {
        let mut b = bi.clone();
        f(&mut b);
        assert_eq!(fm::plan_build(&gd, &b).refusal_code, code);
    };
    deny(|b| b.formation_id = "x", "unknown_formation");
    deny(|b| b.at_home_or_cap14 = false, "not_at_home");
    deny(|b| b.current_level = 2, "skill_too_low");
    deny(|b| b.purse_lt = 562, "insufficient_stones");
    deny(|b| b.available_materials = 1, "insufficient_materials");
    let ok = fm::plan_build(&gd, &bi);
    assert!(ok.ok && ok.fuel_lt == 0 && ok.fee_lt == 563);
    assert_eq!(ok.output_item_spec.as_ref().expect("o").grade, 2);
    let mut b15 = bi;
    (b15.current_level, b15.cap15_extra_levels, b15.purse_lt) = (2, 1, 2_000);
    let c15 = fm::plan_build(&gd, &b15);
    assert!(c15.ok && c15.output_item_spec.as_ref().expect("o").grade == 3);
}

#[test]
fn herbs_formula_b_seeds_growth_fit_plots_and_alchemy() {
    let gd = load_gd().expect("load");
    let ep = hb::herb_equiv_params_from_gd(&gd);
    let defs = hb::herb_defs_from_gd(&gd);
    let hts = defs.get("hoang_tinh_sam").expect("hts");
    let chk_b = |a, e, v| {
        let hv = hb::herb_value_gd(&gd, "hoang_tinh_sam", a).expect("v");
        assert!(near(hb::equivalents_at(hts, a, ep), e, 1e-6));
        assert!(near(hb::value_at(hts, a, ep), v, 1e-6) && near(hv, v, 1e-6));
    };
    chk_b(5.0, 0.5, 10.0);
    chk_b(10.0, 1.0, 20.0);
    chk_b(30.0, 1.2, 24.0);
    chk_b(40.0, 2.4, 48.0);
    chk_b(60.0, 9.6, 192.0);
    assert!(
        [1.5, 2.0, 2.5, 3.0]
            .iter()
            .all(|&x| hb::equivalents_at(hts, 10.0 * x, ep) < x)
    );
    assert!(hb::equivalents_at(hts, 60.0, ep) > 6.0);
    let nkt = defs.get("ngung_khi_thao").expect("nkt");
    let ktq = defs.get("kim_tuy_qua").expect("ktq");
    assert!(near(hb::equivalents_at(nkt, 10.0, ep), 1.9, 1e-6));
    assert!(near(hb::equivalents_at(ktq, 42.0, ep), 0.84, 1e-9));
    let exp200 = 1.2 * gmath::pow(2.0, 1.0 / 0.45);
    assert!(near(hb::equivalents_at(ktq, 200.0, ep), exp200, 1e-6));
    let rar = [3_i64, 4, 5, 6, 6];
    let chk_bas = |id, el| {
        let h = defs.get(id).expect(id);
        assert!(hb::is_basic_herb(h) && h.elements == [el]);
        assert!(hb::is_seed_allowed_at_realm(h, 0, &rar));
    };
    chk_bas("ngung_khi_thao", "moc");
    chk_bas("thanh_tam_lien", "thuy");
    chk_bas("hoa_linh_chi", "hoa");
    chk_bas("hoang_tinh_sam", "tho");
    chk_bas("thiet_tuyen_thao", "kim");
    let tt = defs.get("thiet_tuyen_thao").expect("tt");
    assert!(tt.rarity == 1 && tt.base_value as i64 == 3 && tt.mature_years as i64 == 1);
    let chk_mul = |id, e1, e2| {
        let h = defs.get(id).expect(id);
        assert!(!hb::is_basic_herb(h) && h.elements == [e1, e2]);
    };
    chk_mul("xich_huyet_dang", "hoa", "moc");
    chk_mul("bang_tam_thao", "thuy", "kim");
    chk_mul("kim_tuy_qua", "kim", "tho");
    chk_mul("van_nien_moc_linh", "moc", "tho");
    chk_mul("anh_tam_lien", "thuy", "moc");
    chk_mul("hoa_than_qua", "hoa", "kim");
    assert!(!hb::is_seed_allowed_at_realm(ktq, 0, &rar));
    assert!(hb::is_seed_allowed_at_realm(ktq, 1, &rar));
    assert!(!hb::is_seed_allowed_at_realm(nkt, 0, &[]));
    let fc = &gd.items_herbs.fit;
    let fit_at = |id: &str, t: f64, r: f64, el: &str, sh: f64| {
        let h = gd.items_herbs.herbs.get_by_key(id).expect(id);
        let ef = cf(fc, "elem_floor", 0.3);
        let (sf, fl) = (cf(fc, "elem_full_share", 25.0), cf(fc, "fall", 30.0));
        let ok = h.elements.iter().any(|e| e == el) || h.element == el;
        let em = ef + (1.0 - ef) * (sh / sf).min(1.0);
        let fe = if ok { em } else { ef };
        let bd = |v: f64, i: f64, tol: f64| (1.0 - ((v - i).abs() - tol).max(0.0) / fl).max(0.0);
        let fit = fe * bd(t, h.temp_ideal, h.temp_tol) * bd(r, h.rain_ideal, h.rain_tol);
        let (gm, pf) = (cf(fc, "growth_max", 1.2), cf(fc, "plant_floor", 0.2));
        (fit, gm * fit, fit >= pf)
    };
    let (vf, vg, vp) = fit_at("hoa_linh_chi", 80.0, 40.0, "hoa", 60.0);
    let (gf, gg, gp) = fit_at("hoa_linh_chi", 5.0, 50.0, "thuy", 65.0);
    let (kf, _, kp) = fit_at("kim_tuy_qua", 40.0, 40.0, "tho", 40.0);
    assert!(near(vf, 1.0, 1e-6) && near(vg, 1.2, 1e-6) && vp && !gp);
    assert!(near(gg, 1.2 * gf, 1e-9) && near(kf, 1.0, 1e-6) && kp);
    let gy = hb::herb_growth_years(&gd, "hoa_linh_chi", 4.0, 1.5, vg);
    assert!(near(gy, 1.8, 1e-9) && near(hb::years_until(10.0, 40.0, 1.5, 1.2), 30.0 / 1.8, 1e-9));
    assert_eq!(hb::years_until(40.0, 40.0, 1.5, 1.2), 0.0);
    assert!(hb::years_until(10.0, 40.0, 0.0, 1.2).is_infinite());
    let ps = |id, p, ok| hb::plan_plant_seed_gd(&gd, id, 0, p, ok, 999);
    assert!(ps("kim_tuy_qua", Some(0), true).refusal_code == "seed_too_rare");
    assert!(ps("hoa_linh_chi", Some(0), gp).refusal_code == "unsuitable_climate");
    assert!(ps("hoa_linh_chi", None, vp).refusal_code == "no_free_plot");
    let ok_s = ps("hoa_linh_chi", Some(2), vp);
    assert!(ok_s.ok && ok_s.fee_lt == 8);
    let mut lc = LinhCan::new();
    lc.elements.insert("tho".to_owned(), 100.0);
    let mut sp = StatSheet::new(&gd, false, false);
    let mut sn = StatSheet::new(&gd, false, false);
    sp.add_mod(ModSource::plain("t", "field_plots", 20.0));
    sn.add_mod(ModSource::plain("t", "field_plots", -50.0));
    assert_eq!(character::field_plots(&lc, &gd, &sp, 3).total, 27.0);
    let f1 = character::field_plots(&LinhCan::new(), &gd, &sn, 3).total;
    assert_eq!(f1, 1.0);
    let bts = "truc_co_dan ngung_nguyen_dan hoa_anh_dan hoa_than_dan";
    for rid in bts.split_whitespace() {
        let rec = al::recipe_from_gd(&gd, rid).expect(rid);
        assert!(al::is_breakthrough(&rec) && al::recipe_fuel_gd(&gd, rid, 1.0) == Some(0));
    }
    let hld = "hoang_long_dan";
    assert!(al::recipe_fuel_gd(&gd, hld, 1.0).expect("f") > 0);
    let ao = |s| {
        al::recipe_odds_gd(&gd, hld, 5, 60.0, 50.0, s, 0.0)
            .expect("o")
            .total
    };
    assert!(near(100.0 - ao(20.0), (100.0 - ao(0.0)) / 1.20, 0.01));
}

#[test]
fn equip_slots_item_sets_stat_lines_totals_and_combat_labels() {
    let gd = load_gd().expect("load");
    let cfg = EquipConfig::from_game_data(&gd);
    assert_eq!(cfg.extra_slots_by_realm, [2, 3, 4, 5, 6]);
    let ss = cfg.artifact_slot_sense_step;
    for (r, st) in [78.75, 236.25, 787.5, 2362.5, 7875.0]
        .into_iter()
        .enumerate()
    {
        assert!(near(ss * cfg.ds_ref_by_realm[r], st, 1e-6));
    }
    let p0 = person(0, 50.0, None).expect("p0");
    let it = |i: &str, b, m| item(i, b, None, m).expect(i);
    let bs = "phi_kiem giap nhan nhan ngoc_boi chuong nhan ky";
    let mut its = Vec::new();
    for (k, b) in bs.split_whitespace().enumerate() {
        its.push(it(&format!("i{k}"), b, None));
    }
    let ids = |a: &[ItemRecord]| a.iter().map(|x| x.id.clone()).collect::<Vec<_>>();
    let ctl = |p: &PersonRecord, a: &[ItemRecord], tt, s| {
        let o = ControlOptions {
            base_than_thuc: tt,
            extra_artifact_slots: 0,
            single_artifact: s,
            cfg: &cfg,
        };
        items::controlled(p, &gd, a, &ids(a), &o)
    };
    let lin = |a: &[ItemRecord]| {
        let o = LinearControlOptions {
            raw_than_thuc: 50.0,
            non_item_than_thuc_pct: 0.0,
            extra_artifact_slots: 0,
            single_artifact: false,
            cfg: &cfg,
        };
        items::controlled_linear(&p0, &gd, a, &ids(a), &o)
    };
    let c0 = ctl(&p0, &its, 50.0, false);
    assert!(c0.base_used.len() == 5 && c0.extra.len() == 2 && c0.limit == 2);
    assert!(c0.unslotted == ["i7"] && c0.slot_of.get("i6").map(String::as_str) == Some(EXTRA_SLOT));
    assert!(ctl(&p0, &[], 78.0, false).limit == 2 && ctl(&p0, &[], 79.0, false).limit == 3);
    let m500 = r#"[{"key":"than_thuc_pct","value":500.0,"scope":[]}]"#;
    let m_ex = r#"[{"key":"than_thuc_pct","value":500.0,"scope":[]},{"key":"artifact_slots","value":1.0,"scope":[]}]"#;
    let m_sr = r#"[{"key":"artifact_slots","value":1.0,"scope":[]}]"#;
    assert_eq!(lin(&[it("r5", "nhan", Some(m500))]).limit, 5);
    let (i5, i7) = (its[5].clone(), its[7].clone());
    let c_ex = lin(&[i5.clone(), i7.clone(), it("f5", "ky", Some(m_ex))]);
    assert!(c_ex.limit == 2 && c_ex.unslotted == ["f5"]);
    let sr = [it("sr", "nhan", Some(m_sr)), i5, i7, it("e4", "ky", None)];
    let c_sr = ctl(&p0, &sr, 50.0, false);
    assert!(c_sr.limit == 3 && c_sr.unslotted.is_empty());
    let bare = it("br", "", None);
    let ok_s = |x, s| items::can_equip_in_slot(x, s, &cfg);
    assert!(!ok_s(&its[2], "weapon") && ok_s(&its[2], "ring") && ok_s(&bare, EXTRA_SLOT));
    assert!(cfg.base_slots.iter().all(|(s, _)| !ok_s(&bare, s)));
    let mut p_pin = p0.clone();
    let mut pins = OrdMap::new();
    pins.insert("w2".to_owned(), "weapon".to_owned());
    p_pin.equip_slots = Some(pins);
    let mut res = it("res1", "phi_kiem", None);
    res.reserved = Some(true);
    let p_arr = [its[0].clone(), it("w2", "an", None), res];
    let cp = ctl(&p_pin, &p_arr, 50.0, false);
    assert_eq!(cp.slot_of.get("w2").map(String::as_str), Some("weapon"));
    assert_eq!(cp.slot_of.get("i0").map(String::as_str), Some(EXTRA_SLOT));
    assert!(!cp.used.iter().any(|i| i == "res1"));
    let mut p_nat = person(0, 50.0, Some("[2, 3]")).expect("p_nat");
    assert_eq!(ctl(&p_nat, &its, 50.0, false).limit, 3);
    p_nat.natal_item_id = Some("i7".to_owned());
    let cn = ctl(&p_nat, &its, 50.0, true);
    assert!(cn.limit == 4 && cn.base_used.len() == 5);
    assert!(cn.extra == ["i7"] && cn.unslotted == ["i5", "i6"]);
    // ItemSets, StatSheet Phase 7, items::lines/total/ARTIFACT_LOCAL_STATS, & 4 combat labels
    let has_sp = |s: &str| items::has_any_set_piece(&gd, &[s.to_owned()]);
    assert!(!has_sp("none") && has_sp("bt-jade-vessel"));
    let dup = ["bt-jade-vessel", "bt-jade-vessel"].map(str::to_owned);
    assert!(items::active_bonuses(&gd, &dup).is_empty());
    let bw = ["bt-ice-knot-needle", "bt-black-backed-mirror"].map(str::to_owned);
    let bw_b = items::active_bonuses(&gd, &bw);
    assert_eq!(bw_b.len(), 2);
    assert!(bw_b.iter().any(|b| {
        b.mod_source.stat == "stack_effect_pct" && b.mod_source.scope == ["bang", "debuff"]
    }));
    let bw_sh = items::active_mod_sources(&gd, &bw, false);
    assert!(bw_sh.len() == 1 && bw_sh[0].stat == "than_thuc_pct");
    assert_eq!(items::active_mod_sources(&gd, &bw, true).len(), 2);
    let p2 = person(2, 50.0, None).expect("p2");
    let i1 = item("i1", "ho_lo", Some("bt-jade-vessel"), None).expect("i1");
    let i2 = item("i2", "an", Some("bt-pavilion-frost-seal"), None).expect("i2");
    let (reg, r_ids) = ([i1, i2], ["i1", "i2"].map(str::to_owned));
    let mut ctx = SheetContext::default();
    (ctx.items, ctx.equipped_ids) = (&reg, &r_ids);
    let sh = character::build_with_context(&gd, &p2, &ctx, &[]);
    assert!(near(sh.total("linh_luc_pct"), 8.0, 1e-9));
    assert!(near(sh.total("tam_ma_resist_pct"), 10.0, 1e-9));
    let m_j = r#"[{"key":"attack_pct","value":12.0,"scope":[]},{"key":"attack_pct","value":18.0,"scope":["sword"]},{"key":"artifact_attack_pct","value":15.0,"scope":[]}]"#;
    let a_j = br#"[{"id":"cuong_cong","stat":"attack_pct","value":4.5,"scope":[]},{"id":"thiet_bich","stat":"resist_pct","value":9.0,"scope":["physical"]}]"#;
    let mut rich = it("r", "phi_kiem", Some(m_j));
    rich.affixes = Some(parse_json_strict(a_j, "af").expect("af"));
    assert!(items::all_lines(&rich).len() == 5 && items::lines(&rich).len() == 3);
    assert!(near(items::total(&rich, "attack_pct"), 16.5, 1e-9));
    assert_eq!(items::total(&rich, "resist_pct"), 0.0);
    let als = ARTIFACT_LOCAL_STATS;
    assert!(als.len() == 4 && als.iter().all(|k| items::is_artifact_local(k)));
    assert!(!items::is_artifact_local("attack_pct") && !items::is_artifact_local("than_thuc_pct"));
    let sl = &gd.character_stat_labels;
    let ks = "art_cost_health_pct cast_ward_duration_pct leech_health_pct stack_grant";
    for k in ks.split_whitespace() {
        let p = sl.precision_overrides.get(k).copied().unwrap_or(0.0);
        assert!(sl.labels.get(k).expect(k).fight_only && near(p, 0.01, 1e-9));
    }
}
