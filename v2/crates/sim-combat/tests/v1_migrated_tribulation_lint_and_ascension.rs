//! Migrated v1 Heavenly Tribulation test suites (`R8_T01` cluster `M08`, 9 v1 suites):
//! `tribulation_{lint,preflight_and_ascension,draw,carryover,endings,formulas,handoff,runner,combat}_test.gd`
//! (AC-TK-01..04, 06..09, 13..21, 25..43, 58..79, 4-wave Lv110 Ascension, `wave_slots`, `no_heal`).

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Map, Value, json};
use sim_combat::compiler::constants::{ELEMENTS, data_val_to_json};
use sim_combat::compiler::{
    LibraryData, compile_build_json, compile_library, constants_from_game_data,
};
use sim_combat::engine::run_fight;
use sim_combat::tribulation::{
    CarryOverParams, TribulationBossWave, TribulationRunParams, carry_over_shares,
    effective_pool_mult, run_tribulation, wave_multiplier, wave_seed,
};
use sim_combat::tribulation_rules::{
    bosses_for_step, compile_tribulation_boss, compute_tribulation_id,
    compute_tribulation_id_with_setup, draw_waves, draw_waves_for_step, is_tribulation_enabled,
    realm_slug_index, sanctuary_bonus_rest_pulses, step_by_id, step_for_realm,
};
use sim_combat::types::{
    ArtDef, Constants, FightOptions, LogKind, Profile, fnv1a_64_nz, rebuild_art_ctx,
};
use sim_core::{GodotPcg32, OrdMap};
use sim_data::{DataVal, FsAssetSource, GameData, TribulationBossDef};

const EPS: f64 = 1e-6;
const KINDS: [&str; 3] = ["body", "qi", "soul"];
const NON_STACK: [&str; 4] = ["treasure", "herb", "artifact", "cong_phap"];
const ASC_ID: &str = "hoa_than_to_ascension";

struct Env {
    gd: GameData,
    k: Constants,
    lib: LibraryData,
}

fn env() -> Result<&'static Env, &'static str> {
    static ENV: OnceLock<Result<Env, String>> = OnceLock::new();
    match ENV.get_or_init(|| {
        let assets = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = GameData::load(&FsAssetSource::new(assets, None)).map_err(|e| format!("{e}"))?;
        let mut k = constants_from_game_data(&gd)?;
        let lib = compile_library(&mut k, &gd)?;
        Ok(Env { gd, k, lib })
    }) {
        Ok(e) => Ok(e),
        Err(msg) => Err(msg.as_str()),
    }
}

fn js<'a>(v: &'a Value, k: &str) -> &'a str {
    v.get(k).and_then(Value::as_str).unwrap_or("")
}

fn jf(v: &Value, k: &str, def: f64) -> f64 {
    v.get(k).and_then(Value::as_f64).unwrap_or(def)
}

fn ji(v: &Value, k: &str, def: i64) -> i64 {
    v.get(k)
        .and_then(|x| x.as_i64().or_else(|| x.as_f64().map(|f| f as i64)))
        .unwrap_or(def)
}

fn bw(id: &str, profile: Profile) -> TribulationBossWave {
    TribulationBossWave {
        boss_id: id.to_owned(),
        profile,
    }
}

fn mk_prof(id: &str, realm: usize, m: f64, n: f64, wp: f64) -> Profile {
    Profile {
        id: id.to_owned(),
        realm,
        m,
        n_body: n,
        n_qi: n,
        ward_pts: wp,
        block: wp,
        ..Profile::default()
    }
}

fn mk_art(k: &Constants, id: &str, c: f64, cd: f64, ed: (i32, i32), esc: f64, tal: bool) -> ArtDef {
    let mut a = ArtDef::default();
    a.base.id = id.to_owned();
    a.base.id_hash = fnv1a_64_nz(id);
    (a.base.c, a.base.cd, a.base.element, a.base.dtype) = (c, cd, ed.0, ed.1);
    (
        a.base.m_mult,
        a.base.charges,
        a.base.escape,
        a.base.has_talisman_tag,
    ) = (1.0, 1, esc, tal);
    if tal {
        a.base.tags.push(k.tag_talisman);
    }
    rebuild_art_ctx(&mut a, k);
    a
}

fn compile_waves(
    e: &Env,
    defs: &[&TribulationBossDef],
    dest_r: usize,
    ramp: f64,
    m_cap: f64,
) -> Result<Vec<TribulationBossWave>, String> {
    defs.iter()
        .enumerate()
        .map(|(i, b)| {
            let (m_eff, _, _) = effective_pool_mult(b.boss_pool_mult, ramp, i + 1, m_cap);
            Ok(bw(
                &b.id,
                compile_tribulation_boss(b, dest_r, m_eff, &e.k, &e.lib)?,
            ))
        })
        .collect()
}

fn tpl_exists(gd: &GameData, kind: &str, tpl: &str) -> bool {
    let has_base = || {
        gd.items_artifacts
            .bases
            .iter()
            .any(|x| x.get("id").and_then(DataVal::as_str) == Some(tpl))
    };
    match kind {
        "material" => gd.items_materials.get_by_key(tpl).is_some(),
        "treasure" => gd.items_treasures.get_by_key(tpl).is_some(),
        "herb" => gd.items_herbs.herbs.get_by_key(tpl).is_some(),
        "pill" => gd.items_recipes.recipes.get_by_key(tpl).is_some(),
        "artifact" => has_base() || gd.named_items.get_by_key(tpl).is_some(),
        "talisman" => gd.crafting_talismans.talismans.get_by_key(tpl).is_some(),
        "cong_phap" => gd.items_cong_phap.templates.get_by_key(tpl).is_some(),
        _ => false,
    }
}

fn lint_arts(e: &Env, b: &Value, bid: &str, dest_r: usize, errs: &mut Vec<String>) {
    let build = b.get("build").and_then(Value::as_object);
    let arts = build.and_then(|m| m.get("arts")).and_then(Value::as_array);
    let Some(arts) = arts.filter(|a| (2..=5).contains(&a.len())) else {
        errs.push(format!("{bid}: arts len"));
        return;
    };
    let cd_min = e.k.cooldown_min;
    for a in arts {
        if let Some(lid) = a.get("lib").and_then(Value::as_str) {
            match e.gd.combat_arts.get_by_key(lid) {
                None => errs.push(format!("{bid}: missing {lid}")),
                Some(src) => {
                    let esc_d = src.fields.get("escape").and_then(DataVal::as_f64);
                    if jf(a, "escape", esc_d.unwrap_or(0.0)) > 0.0
                        || jf(a, "cooldown", f64::from(src.cooldown)) < cd_min - EPS
                    {
                        errs.push(format!("{bid}: bad lib {lid}"));
                    }
                }
            }
        } else if jf(a, "escape", 0.0) > 0.0
            || jf(a, "soul_part", 0.0) > 0.30 + EPS
            || !ELEMENTS.contains(&js(a, "element"))
        {
            errs.push(format!("{bid}: bad inline art"));
        }
    }
    if let Some(bm) = build {
        let mut bo = bm.clone();
        bo.remove("resist");
        bo.insert("name".to_owned(), json!(bid));
        bo.insert("realm".to_owned(), json!(dest_r));
        match compile_build_json(&e.k, &e.lib, &Value::Object(bo)) {
            Err(ce) => errs.push(format!("{bid}: {ce}")),
            Ok(p)
                if p.arts
                    .iter()
                    .any(|a| a.base.escape > 0.0 || a.base.cd < cd_min - EPS) =>
            {
                errs.push(format!("{bid}: compiled art escape/cd"));
            }
            Ok(_) => {}
        }
    }
}

/// Pure Rust port of v1 `TribulationRules.lint` (`AC-TK-68..79`).
fn ja<'a>(v: &'a Value, k: &str) -> &'a [Value] {
    v.get(k)
        .and_then(Value::as_array)
        .map_or(&[], Vec::as_slice)
}

fn lint_tribulation(e: &Env, rules: &Value, bosses: &[Value]) -> Vec<String> {
    let (mut errs, gd) = (Vec::new(), &e.gd);
    let wc = ji(rules, "wave_count", 3);
    let ramp = jf(rules, "pool_ramp", 1.5);
    let bm_max = jf(rules, "bm_max", 1.5);
    let m_cap = jf(rules, "m_cap", 10.0);
    let b_min = jf(rules, "band_min", 0.10);
    let b_max = jf(rules, "band_max", 0.35);
    let stall_t = jf(rules, "stall_time", 60.0);
    let soul_max = jf(rules, "soul_share_max", 0.50);
    let kind_max = jf(rules, "kind_share_max", 0.50);
    let top_target = ji(rules, "pool_target", 6);
    let top_w = jf(rules, "tempered_buff_w", 60.0);
    let weights = rules.get("stat_power_weights").and_then(Value::as_object);
    let rar_max = i64::from(gd.items_rarity.rarity_max);
    let max_r = gd.realms.len().saturating_sub(1) as i64;
    let bad_r = |r: f64, bm: f64, w: i64| {
        r < 1.0 - EPS
            || bm < 1.0 - EPS
            || bm > r + EPS
            || w < 1
            || bm * wave_multiplier(r, w as usize) > m_cap + EPS
    };
    if bad_r(ramp, bm_max, wc) {
        errs.push("global ramp".to_owned());
    }
    for step in ja(rules, "tribulation_steps") {
        let sid = js(step, "id");
        let s_ramp = jf(step, "pool_ramp", ramp);
        let s_bm = jf(step, "bm_max", bm_max);
        let s_wcap = jf(step, "tempered_buff_w", top_w);
        let s_target = ji(step, "pool_target", top_target) as usize;
        let s_waves = ji(step, "wave_count", wc);
        let bref = step
            .get("baseline_ref")
            .or_else(|| rules.get("baseline_ref"));
        let r_off = bref.map_or(1500.0, |r| jf(r, "off", 1500.0));
        let r_ehp = bref.map_or(9400.0, |r| jf(r, "ehp", 9400.0));
        if bad_r(s_ramp, s_bm, s_waves) {
            errs.push(format!("{sid}: ramp"));
        }
        let mut tot_w = 0.0;
        for m in step.get("tempered_buff").map_or(&[][..], |b| ja(b, "mods")) {
            let (st, val) = (js(m, "stat"), jf(m, "value", 0.0));
            match weights.and_then(|w| w.get(st)).and_then(Value::as_f64) {
                Some(wt) if wt > 0.0 && val >= 0.0 => tot_w += val * wt,
                _ => errs.push(format!("{sid}: bad mod {st}")),
            }
        }
        if tot_w > s_wcap + EPS {
            errs.push(format!("{sid}: buff W"));
        }
        let pool: Vec<&Value> = bosses
            .iter()
            .filter(|b| ja(b, "steps").iter().any(|x| x.as_str() == Some(sid)))
            .collect();
        if pool.len() < s_waves.max(0) as usize {
            errs.push(format!("{sid}: pool < waves"));
        }
        if step.get("wave_slots").and_then(Value::as_bool) == Some(true) {
            for ks in 1..=s_waves {
                if !pool.iter().any(|b| ji(b, "wave_slot", 0) == ks) {
                    errs.push(format!("{sid}: slot {ks}"));
                }
            }
        }
        let dest_r = realm_slug_index(gd, js(step, "to_realm"))
            .unwrap_or(max_r)
            .clamp(0, max_r) as usize;
        let (mut kc, mut kw, mut sw) = ([0usize; 3], [0.0f64; 3], 0.0);
        for b in &pool {
            let bid = js(b, "id");
            let w = jf(b, "weight", 0.0);
            let mult = jf(b, "boss_pool_mult", 1.0);
            let off = jf(b, "off_estimate", 0.0);
            let ehp = jf(b, "ehp_estimate", 0.0);
            if b.get("equiv_realm").is_some() || w <= 0.0 || mult < 1.0 - EPS || mult > s_bm + EPS {
                errs.push(format!("{bid}: weight/mult"));
            }
            sw += w.max(0.0);
            let rb = (off * ehp) / (r_off * r_ehp);
            let (m_last, _, _) = effective_pool_mult(mult, s_ramp, s_waves as usize, m_cap);
            if rb < b_min - EPS || rb > b_max + EPS || (ehp * m_last) / r_off > stall_t + EPS {
                errs.push(format!("{bid}: band/stall"));
            }
            if let Some(sh) = b.get("off_shares") {
                if jf(sh, "soul", 0.0) > soul_max + EPS {
                    errs.push(format!("{bid}: soul_share"));
                }
                let mk = js(b, "main_kind");
                if let Some(ki) = KINDS.iter().position(|&k| k == mk) {
                    kc[ki] += 1;
                    kw[ki] += w.max(0.0);
                    let mx = KINDS.iter().map(|k| jf(sh, k, 0.0)).fold(0.0_f64, f64::max);
                    if jf(sh, mk, -1.0) <= 0.0 || jf(sh, mk, -1.0) + EPS < mx {
                        errs.push(format!("{bid}: main_kind"));
                    }
                } else {
                    errs.push(format!("{bid}: bad kind"));
                }
            } else {
                errs.push(format!("{bid}: no off_shares"));
            }
            lint_arts(e, b, bid, dest_r, &mut errs);
            if let Some(rw) = b.get("reward") {
                let rk = js(rw, "kind");
                let rt = js(rw, "template");
                let rr = ji(rw, "rarity", 0);
                let rq = ji(rw, "qty", 1);
                if rk.is_empty()
                    || rr < 1
                    || rr > rar_max
                    || rq < 1
                    || (NON_STACK.contains(&rk) && rq != 1)
                    || !tpl_exists(gd, rk, rt)
                {
                    errs.push(format!("{bid}: bad reward {rk}:{rt}"));
                }
            } else {
                errs.push(format!("{bid}: no reward"));
            }
        }
        for ki in 0..3 {
            if kc[ki] < 1 || (pool.len() >= s_target && sw > 0.0 && kw[ki] / sw > kind_max + EPS) {
                errs.push(format!("{sid}: kind share"));
            }
        }
    }
    errs
}

fn dv_map(m: &OrdMap<String, DataVal>) -> Map<String, Value> {
    m.iter()
        .map(|(k, v)| (k.clone(), data_val_to_json(v)))
        .collect()
}

fn shipped_rules_and_bosses(gd: &GameData) -> (Value, Vec<Value>) {
    let bosses = gd
        .tribulation_bosses
        .iter()
        .map(|(_, _, b)| {
            let mut m = dv_map(&b.fields);
            for (k, v) in [
                ("id", json!(b.id)),
                ("name", json!(b.name)),
                ("weight", json!(b.weight)),
                ("boss_pool_mult", json!(b.boss_pool_mult)),
            ] {
                m.entry(k.to_owned()).or_insert(v);
            }
            Value::Object(m)
        })
        .collect();
    (Value::Object(dv_map(&gd.tribulation_rules.config)), bosses)
}

fn fx_pool_json() -> Vec<Value> {
    let rows: Value = serde_json::from_str(r#"[["B1","body",2,"loi_kich_moc","material",5,{"body":0.65,"qi":0.25,"soul":0.10}],["B2","body",1,"tu_kim_sa","material",5,{"body":0.65,"qi":0.25,"soul":0.10}],["Q1","qi",2,"dia_hoa_tinh","material",4,{"body":0.20,"qi":0.65,"soul":0.15}],["Q2","qi",1,"dao_an","treasure",4,{"body":0.20,"qi":0.65,"soul":0.15}],["S1","soul",2,"linh_can_qua","treasure",5,{"body":0.25,"qi":0.30,"soul":0.45}],["S2","soul",1,"pha_canh","talisman",4,{"body":0.25,"qi":0.30,"soul":0.45}]]"#).unwrap_or(Value::Null);
    let tpl: Value = serde_json::from_str(r#"{"steps":["nguyen_anh_to_hoa_than"],"boss_pool_mult":1.0,"off_estimate":400.0,"ehp_estimate":8000.0,"build":{"layers":[210,35,25,15,10],"n_body":1.0,"n_qi":1.0,"ward":{"ws_base":75.0,"block":12.0},"purity":{"thunder":75.0},"divine_sense":4.0,"arts":[{"lib":"iron-spark"},{"lib":"forked-light"}]}}"#).unwrap_or(Value::Null);
    rows.as_array()
        .into_iter()
        .flatten()
        .map(|r| {
            let mut b = tpl.clone();
            b["id"] = r[0].clone();
            b["name"] = r[0].clone();
            b["main_kind"] = r[1].clone();
            b["weight"] = r[2].clone();
            b["off_shares"] = r[6].clone();
            b["reward"] =
                json!({"kind": r[4], "template": r[3], "qty": 1, "rarity": r[5], "label": r[0]});
            b
        })
        .collect()
}

fn single_step_rules(base: &Value, sid: &str) -> Value {
    let mut out = base.clone();
    let st = ja(base, "tribulation_steps")
        .iter()
        .find(|s| js(s, "id") == sid)
        .cloned()
        .unwrap_or(Value::Null);
    out["tribulation_steps"] = Value::Array(vec![st]);
    out
}

fn synth_def(id: &str, weight: f64) -> TribulationBossDef {
    let mut b = TribulationBossDef::default();
    (b.id, b.name, b.weight, b.boss_pool_mult) = (id.to_owned(), id.to_owned(), weight, 1.0);
    b
}

/// Suite 1 (`tribulation_lint_test.gd` — AC-TK-68..79): shipped assets + negative boundaries.
#[test]
fn m08_shipped_tribulation_lint_and_ac68_through_ac79_boundaries() {
    let e = env().expect("env");
    let (rules, bosses) = shipped_rules_and_bosses(&e.gd);
    let shipped_errs = lint_tribulation(e, &rules, &bosses);
    assert!(
        shipped_errs.is_empty(),
        "shipped lint errs: {shipped_errs:?}"
    );
    assert_eq!(bosses_for_step(&e.gd, "ket_dan_to_nguyen_anh").len(), 6);
    assert_eq!(bosses_for_step(&e.gd, "nguyen_anh_to_hoa_than").len(), 9);
    assert_eq!(bosses_for_step(&e.gd, ASC_ID).len(), 8);

    let s2 = single_step_rules(&rules, "nguyen_anh_to_hoa_than");
    let chk =
        |r: &Value, p: &[Value], ok: bool| assert_eq!(lint_tribulation(e, r, p).is_empty(), ok);
    let chk_p = |ok: bool, f: &dyn Fn(&mut Vec<Value>)| {
        let mut p = fx_pool_json();
        f(&mut p);
        chk(&s2, &p, ok);
    };
    chk(&s2, &fx_pool_json(), true);
    for (m, ok) in [(1.0, true), (1.5, true), (0.99, false), (1.51, false)] {
        chk_p(ok, &|p| p[0]["boss_pool_mult"] = json!(m));
    }
    for (wc, ramp, bm, ok) in [
        (5, 1.5, 1.5, true),
        (6, 1.5, 1.5, false),
        (3, 0.99, 1.0, false),
        (3, 1.5, 1.6, false),
    ] {
        let mut ov = s2.clone();
        let st = &mut ov["tribulation_steps"][0];
        (st["wave_count"], st["pool_ramp"], st["bm_max"]) = (json!(wc), json!(ramp), json!(bm));
        chk(&ov, &fx_pool_json(), ok);
    }
    for (ehp, ok) in [
        (3525.0, true),
        (12337.5, true),
        (3500.0, false),
        (12500.0, false),
    ] {
        chk_p(ok, &|p| p[0]["ehp_estimate"] = json!(ehp));
    }
    for (stall, off, ehp, ok) in [
        (30.0, 200.0, 20_000.0, true),
        (30.0, 200.0, 20_100.0, false),
        (60.0, 100.0, 40_000.0, true),
        (60.0, 100.0, 40_100.0, false),
    ] {
        let mut ov = s2.clone();
        ov["stall_time"] = json!(stall);
        let mut p = fx_pool_json();
        (p[0]["off_estimate"], p[0]["ehp_estimate"]) = (json!(off), json!(ehp));
        chk(&ov, &p, ok);
    }
    chk_p(true, &|p| {
        p[4]["off_shares"] = json!({"body":0.25,"qi":0.25,"soul":0.50})
    });
    chk_p(false, &|p| {
        p[4]["off_shares"] = json!({"body":0.25,"qi":0.25,"soul":0.51})
    });
    for bad_arts in [
        r#"[{"lib":"iron-spark"}]"#,
        r#"[{"lib":"iron-spark"},{"id":"f","c_art":0,"cooldown":4,"element":"","kind":"phys","escape":0.5}]"#,
        r#"[{"lib":"iron-spark"},{"id":"s","c_art":1,"cooldown":2,"element":"thunder","kind":"elem","soul_part":0.5}]"#,
    ] {
        chk_p(false, &|p| {
            p[0]["build"]["arts"] = serde_json::from_str(bad_arts).expect("a")
        });
    }
    chk_p(false, &|p| p[0]["equiv_realm"] = json!(4));
    chk_p(false, &|p| p[0]["weight"] = json!(0.0));
    chk_p(false, &|p| p[3]["reward"]["qty"] = json!(2));
    chk_p(false, &|p| {
        p[0]["reward"]["template"] = json!("nonexistent_xyz")
    });
    chk(&s2, &[], false);
    chk_p(true, &|p| p[0]["weight"] = json!(5.0));
    chk_p(false, &|p| p[0]["weight"] = json!(6.0));
    chk_p(true, &|p| {
        p[0]["weight"] = json!(6.0);
        p.remove(3);
    });

    for (sid, a) in [
        ("nguyen_anh_to_hoa_than", 31.0),
        ("ket_dan_to_nguyen_anh", 21.0),
    ] {
        let mut ov = single_step_rules(&rules, sid);
        ov["tribulation_steps"][0]["tempered_buff"]["mods"] =
            json!([{"stat":"attack_pct","value":a},{"stat":"defense_pct","value":a-1.0}]);
        chk(&ov, &bosses, false);
    }
}

/// Suite 2 (`tribulation_preflight_and_ascension_test.gd`): 4-wave Lv110 Ascension, `wave_slots`,
/// sanctuary float-safe rest pulses, terminology hygiene, and live deterministic 4-wave run.
#[test]
fn m08_ascension_slotted_draw_sanctuary_pulses_hygiene_and_live_combat() {
    let e = env().expect("env");
    let asc = step_by_id(&e.gd, ASC_ID).expect("asc");
    assert!(asc.is_ascension && asc.wave_slots && asc.wave_count == 4 && asc.required_level == 110);
    assert!((asc.pool_ramp - 1.35).abs() < 1e-9 && (asc.bm_max - 1.35).abs() < 1e-9);
    let sp = asc.sanctuary_rest_pulse_scale;
    assert_eq!(sanctuary_bonus_rest_pulses(1.2, sp), 2);
    assert_eq!(sanctuary_bonus_rest_pulses(1.4, sp), 4);
    assert_eq!(sanctuary_bonus_rest_pulses(1.0, sp), 0);
    let (rv, bv) = shipped_rules_and_bosses(&e.gd);
    let txt = format!("{rv}{}", Value::Array(bv));
    for bad in [
        "spatial_rift",
        "Spatial-Rift",
        "Không Gian Liệt Kiếp",
        "silver wind",
    ] {
        assert!(!txt.contains(bad), "forbidden term: {bad}");
    }
    let pool = bosses_for_step(&e.gd, ASC_ID);
    let d1 = draw_waves_for_step(&asc, &pool, 4, 77_777);
    let d2 = draw_waves_for_step(&asc, &pool, 4, 77_777);
    assert_eq!(d1.len(), 4);
    let mut seen = Vec::new();
    for (i, (a, b)) in d1.iter().zip(d2.iter()).enumerate() {
        let slot = a.fields.get("wave_slot").and_then(DataVal::as_i64);
        assert!(a.id == b.id && slot == Some((i + 1) as i64) && !seen.contains(&a.id));
        seen.push(a.id.clone());
    }
    assert!(draw_waves_for_step(&asc, &pool, 0, 123).is_empty());
    assert!(draw_waves_for_step(&asc, &[], 4, 123).is_empty());
    assert_eq!(draw_waves_for_step(&asc, &pool, 99, 123).len(), pool.len());

    let pj: Value = serde_json::from_str(r#"{"name":"apex","realm":4,"stage_mult":2.571353,"layers":[700,160,120,80,60],"n_body":6,"n_qi":6,"ward":{"ws_base":200,"block":40},"purity":{"fire":95,"metal":90},"divine_sense":10,"arts":[{"lib":"iron-spark"},{"lib":"forked-light"},{"lib":"rolling-thunder"}]}"#).expect("pj");
    let player = compile_build_json(&e.k, &e.lib, &pj).expect("apex");
    let waves = compile_waves(e, &d1, 4, asc.pool_ramp, asc.m_cap).expect("waves");
    let params = TribulationRunParams {
        world_seed: 9901,
        tribulation_id: compute_tribulation_id(9901, "apex", ASC_ID, 200),
        rest_pulses: asc.rest_pulses,
        ground_tags: vec![e.k.intern_tag("vein")],
        ..TribulationRunParams::default()
    };
    let r1 = run_tribulation(&player, &waves, &params, &e.k);
    let r2 = run_tribulation(&player, &waves, &params, &e.k);
    assert!(r1.survived == r2.survived && r1.waves_cleared == r2.waves_cleared);
    assert!(r1.waves.iter().all(|w| w.result.a_end.healed == 0.0));
}

/// Suite 3 (`tribulation_draw_test.gd` — AC-TK-13..21): 1k distinct, 10k weighted odds,
/// 20-season diversity, `setup_h`, wave seeds, and outer RNG untouched.
#[test]
fn m08_draw_odds_1k_10k_setup_hash_and_outer_rng_ac13_through_ac21() {
    let defs = [
        synth_def("B1", 2.0),
        synth_def("B2", 1.0),
        synth_def("Q1", 2.0),
        synth_def("Q2", 1.0),
        synth_def("S1", 2.0),
        synth_def("S2", 1.0),
    ];
    let pool: Vec<&TribulationBossDef> = defs.iter().collect();
    for s in 0..1000 {
        let tk = compute_tribulation_id_with_setup(42, "hero", "nguyen_anh_to_hoa_than", s, 999);
        let d = draw_waves(&pool, 3, tk);
        assert!(d.len() == 3 && d[0].id != d[1].id && d[1].id != d[2].id && d[0].id != d[2].id);
    }
    let (mut w1, mut inc) = ([0usize; 6], [0usize; 6]);
    for s in 0..10_000 {
        let tk = compute_tribulation_id_with_setup(777, "hero", "nguyen_anh_to_hoa_than", s, 12345);
        for (pos, b) in draw_waves(&pool, 3, tk).iter().enumerate() {
            let idx = defs.iter().position(|x| x.id == b.id).expect("idx");
            if pos == 0 {
                w1[idx] += 1;
            }
            inc[idx] += 1;
        }
    }
    for i in 0..6 {
        let (ew, ei) = if i % 2 == 0 {
            (0.2222, 0.6262)
        } else {
            (0.1111, 0.3738)
        };
        assert!(
            (w1[i] as f64 / 10_000.0 - ew).abs() < 0.02
                && (inc[i] as f64 / 10_000.0 - ei).abs() < 0.02
        );
    }
    let uniq = |id_fn: &dyn Fn(i64) -> i64| -> usize {
        let mut keys = Vec::new();
        for i in 0..20 {
            let d = draw_waves(&pool, 3, id_fn(i));
            let k = format!("{}|{}|{}", d[0].id, d[1].id, d[2].id);
            if !keys.contains(&k) {
                keys.push(k);
            }
        }
        keys.len()
    };
    let ns =
        uniq(&|i| compute_tribulation_id_with_setup(100, "h", "nguyen_anh_to_hoa_than", i, 555));
    let nh = uniq(&|i| {
        compute_tribulation_id_with_setup(101, "p0", "nguyen_anh_to_hoa_than", 40, i * 31 + 7)
    });
    assert!(ns >= 5 && nh >= 5);
    let tk = compute_tribulation_id_with_setup(55, "hero", "nguyen_anh_to_hoa_than", 9, 777);
    let (s1, s2, s3) = (wave_seed(tk, 1), wave_seed(tk, 2), wave_seed(tk, 3));
    assert!(s1 != s2 && s2 != s3 && s1 != s3);
    let outer = GodotPcg32::from_seed(98_765);
    let before = outer.state();
    let _ = draw_waves(&pool, 3, tk);
    assert_eq!(outer.state(), before);
}

/// Suites 4–7 (`carryover`, `endings`, `formulas`, `handoff` — AC-TK-01..04, 25..32, 38..43, 58..66).
#[test]
fn m08_carryover_endings_formulas_and_handoff_rules() {
    let e = env().expect("env");
    assert!(is_tribulation_enabled(&e.gd));
    assert!(
        step_for_realm(&e.gd, 0).is_none()
            && step_for_realm(&e.gd, 1).is_none()
            && step_for_realm(&e.gd, 4).is_none()
            && step_by_id(&e.gd, "invalid_step").is_none()
    );
    assert_eq!(step_for_realm(&e.gd, 2).expect("s1").wave_count, 2);
    assert_eq!(step_for_realm(&e.gd, 3).expect("s2").wave_count, 3);

    let co = |h, hm, q, p, rb, bon, dko| {
        carry_over_shares(&CarryOverParams {
            health_end: h,
            health_max: hm,
            qi_end: q,
            qi_max: 2600.0,
            rest_pulses: p,
            regen_base: rb,
            regen_k: 0.08,
            regen_bonus: bon,
            double_ko_win: dko,
        })
    };
    assert!((co(2800.0, 6400.0, 1200.0, 8, 0.035, 0.0, false).0 - 0.4375).abs() < 1e-4);
    assert!((co(0.0, 1600.0, 1200.0, 8, 0.035, 0.0, true).0 - 0.000625).abs() < 1e-6);
    assert!((co(0.0, 6400.0, 1200.0, 8, 0.035, 0.0, true).0 - 1.0 / 6400.0).abs() < 1e-6);
    assert!((co(3200.0, 6400.0, 300.0, 8, 0.035, 0.0, false).1 - 0.39538).abs() < 1e-4);
    assert!((co(3200.0, 6400.0, 300.0, 8, 0.035, 0.06, false).1 - 0.75354).abs() < 1e-4);
    assert!((co(3200.0, 6400.0, 300.0, 8, 0.035, 0.10, false).1 - 0.91438).abs() < 1e-4);
    assert!((co(3200.0, 6400.0, 2400.0, 8, 0.035, 0.0, false).1 - 1.0).abs() < 1e-4);
    assert!((co(3200.0, 6400.0, 0.0, 8, 0.035, 0.0, false).1 - 0.28).abs() < 1e-4);
    assert!((co(3200.0, 6400.0, 0.0, 8, 0.02, 0.0, false).1 - 0.16).abs() < 1e-4);
    assert!((co(3200.0, 6400.0, 0.0, 0, 0.035, 0.0, false).1 - 0.0).abs() < 1e-4);
    for (w, exp) in [(1, 1.2), (2, 1.8), (3, 2.7)] {
        assert!((effective_pool_mult(1.2, 1.5, w, 10.0).0 - exp).abs() < 1e-4);
    }
    let (mc, capped, raw) = effective_pool_mult(1.5, 2.0, 5, 10.0);
    assert!(capped && (raw - 24.0).abs() < 1e-4 && (mc - 10.0).abs() < 1e-4);

    let tank = mk_prof("tp", 3, 0.01, 1.0, 5000.0);
    let mut big = mk_prof("bb", 4, 0.01, 2.0, 5000.0);
    big.boss = true;
    let mut opt = FightOptions::default();
    opt.setup.no_heal = true;
    let fat = run_fight(&tank, &big, &e.k, 42, &opt);
    assert!(fat.t_ms >= e.k.fatigue_start_ms && fat.winner != 0 && fat.deciding_layer == 3);
    let weak = mk_prof("wb", 0, 0.1, 0.05, 0.0);
    let kill = mk_prof("kb", 4, 50.0, 10.0, 0.0);
    let sp = mk_prof("sp", 3, 10.0, 1.0, 0.0);
    let mut p21 = TribulationRunParams::default();
    (p21.world_seed, p21.tribulation_id) = (21, 21);
    let w2 = [bw("w1", weak.clone()), bw("w2", kill), bw("w3", weak)];
    let fw2 = run_tribulation(&sp, &w2, &p21, &e.k);
    assert!(!fw2.survived && fw2.waves_cleared == 1 && fw2.waves.len() == 2 && fw2.fatal_wave == 2);
    let mut fl = mk_prof("fl", 0, 0.05, 5.0, 0.0);
    fl.arts
        .push(mk_art(&e.k, "esc", 0.0, 0.5, (0, e.k.dt_phys), 1.0, false));
    let fr = run_tribulation(
        &fl,
        &[bw("ab", big)],
        &TribulationRunParams::default(),
        &e.k,
    );
    assert!(!fr.survived && fr.waves[0].result.ending == 2);
}

/// Suites 8 & 9 (`tribulation_runner_test.gd` & `tribulation_combat_test.gd` — AC-TK-09, 33..37, Step-1 live).
#[test]
fn m08_real_combat_vitality_floor_reset_talisman_skip_and_determinism() {
    let e = env().expect("env");
    let pj: Value = serde_json::from_str(r#"{"name":"ns","realm":3,"stage_mult":1,"layers":[420,80,60,40,30],"n_body":2.2,"n_qi":2,"ward":{"ws_base":120,"block":20},"purity":{"fire":90,"metal":85},"divine_sense":6,"arts":[{"lib":"iron-spark"},{"lib":"forked-light"},{"lib":"rolling-thunder"}]}"#).expect("pj");
    let bj: Value = serde_json::from_str(r#"{"name":"wb","realm":4,"stage_mult":1,"layers":[0,0,0,0,0],"n_body":0.06,"n_qi":0.08,"ward":{"ws_base":20,"block":0.7},"purity":{"thunder":40},"divine_sense":2,"arts":[{"lib":"iron-spark"},{"lib":"bleeding-slash"}]}"#).expect("bj");
    let mut player = compile_build_json(&e.k, &e.lib, &pj).expect("player");
    let wb = compile_build_json(&e.k, &e.lib, &bj).expect("wb");
    let waves = vec![bw("b1", wb.clone()), bw("b2", wb)];

    // AC-TK-33: start_vitality=0.30 floors wave 1 to 0.40; wave 2 carries exact wave 1 share (no floor).
    let p33 = TribulationRunParams {
        world_seed: 8201,
        tribulation_id: 8201,
        start_vitality: 0.30,
        injured_power_floor: 0.40,
        log_enabled: true,
        ..TribulationRunParams::default()
    };
    let (ra, rb) = (
        run_tribulation(&player, &waves, &p33, &e.k),
        run_tribulation(&player, &waves, &p33, &e.k),
    );
    assert!(
        ra.waves.len() == 2 && ra.waves[0].cleared && (ra.waves[0].start_h - 0.40).abs() < 1e-6
    );
    let w1_sh = ra.waves[0].health_end / ra.waves[0].health_max.max(1.0);
    assert!((ra.waves[1].start_h - w1_sh).abs() < 1e-4 && ra.waves[1].start_h <= 0.40 + 1e-6);
    assert_eq!(
        (ra.waves[0].result.t_ms, ra.waves[0].result.log.len()),
        (rb.waves[0].result.t_ms, rb.waves[0].result.log.len())
    );
    let first_art = |wi: usize| {
        ra.waves[wi]
            .result
            .log
            .iter()
            .filter(|r| r.side == 'A' && r.kind == LogKind::Art)
            .map(|r| r.t)
            .min()
            .unwrap_or(999_999)
    };
    assert!(first_art(0) == first_art(1) && first_art(1) <= 2000);

    let tal = mk_art(
        &e.k,
        "hoa_cau",
        1.6,
        1.0,
        (e.k.el_fire, e.k.dt_fire),
        0.0,
        true,
    );
    player.arts.insert(0, tal);
    let mut stock = OrdMap::new();
    stock.insert("hoa_cau".to_owned(), 1);
    let p37 = TribulationRunParams {
        world_seed: 8203,
        tribulation_id: 8203,
        stock,
        log_enabled: true,
        ..TribulationRunParams::default()
    };
    let r37 = run_tribulation(&player, &waves, &p37, &e.k);
    assert!(
        r37.survived
            && r37.remaining_stock.get("hoa_cau") == Some(&0)
            && r37.legacy_spent_stock.get("hoa_cau") == Some(&1)
    );
    assert!(
        !r37.waves[1]
            .result
            .log
            .iter()
            .any(|r| r.side == 'A' && r.name == "hoa_cau")
    );

    let s1 = step_for_realm(&e.gd, 2).expect("s1");
    let pool = bosses_for_step(&e.gd, &s1.id);
    let drawn = draw_waves_for_step(
        &s1,
        &pool,
        s1.wave_count,
        compute_tribulation_id(2027, "cf", &s1.id, 12),
    );
    assert_eq!(drawn.len(), 2);
    let s1_w = compile_waves(e, &drawn, 3, s1.pool_ramp, s1.m_cap).expect("s1_w");
    assert!(
        (1..=2).contains(
            &run_tribulation(&player, &s1_w, &TribulationRunParams::default(), &e.k)
                .waves
                .len()
        )
    );
}
