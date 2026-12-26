//! Migrated v1 Combat compiler & telemetry regression suites (`R8_T01` cluster `M09`, 2 v1 suites):
//! `unit/combat/fight_compiler_and_dao_regressions_test.gd` (BUG-0008..0052, Tier-0 0.1..0.6) and
//! `unit/combat/fight_telemetry_and_flow_test.gd` (log-on/off bit-identity, autopsy telemetry,
//! pay refusal reasons, rhythm thresholds, user vs AI guard, 2nd Heaven's Rule, lantern reserve,
//! MP-15 0.45x opening CD, MP-30 Combat Belt Pill active `burn_pill`).

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_combat::compiler::raw_expr::{compile_raw_action, compile_raw_conds, compile_raw_effect};
use sim_combat::compiler::{
    CompiledEffect, LibraryData, compile_build_json, compile_library, compile_sim_build_json,
    constants_from_game_data,
};
use sim_combat::effects::run as run_effect_actions;
use sim_combat::engine::hit::HitSpec;
use sim_combat::engine::statuses::AddStacksArgs;
use sim_combat::engine::{Fight, run_fight};
use sim_combat::types::{
    ActionDef, ArtDef, Constants, Context, EffectDef, EventId, ExtraCounter, FightOptions,
    FightResult, HitKind, LogKind, LogRow, ModKeyId, Pool, Profile, Setup, ShieldDef, SideEnd,
    TAG_NONE, fnv1a_64_nz, index_effects, life_key_hash, rebuild_art_ctx,
};
use sim_data::{DataVal, FsAssetSource, GameData};
use sim_rules::cultivation::cong_phap;

struct Env {
    gd: GameData,
    k: Constants,
    lib: LibraryData,
}

fn env() -> Result<&'static Env, String> {
    static ENV: OnceLock<Result<Env, String>> = OnceLock::new();
    ENV.get_or_init(|| {
        let assets = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let gd = GameData::load(&FsAssetSource::new(assets, None)).map_err(|e| format!("{e}"))?;
        let mut k = constants_from_game_data(&gd)?;
        let lib = compile_library(&mut k, &gd)?;
        Ok(Env { gd, k, lib })
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn pj(s: &str) -> Result<Value, String> {
    serde_json::from_str(s).map_err(|e| format!("{e}"))
}

fn c_bf(e: &Env, s: &str) -> Result<Profile, String> {
    compile_build_json(&e.k, &e.lib, &pj(s)?)
}

fn c_sim(e: &Env, s: &str) -> Result<Profile, String> {
    compile_sim_build_json(&e.k, &pj(s)?)
}

fn compile_bf(e: &Env, arts: &str, extra: &str) -> Result<Profile, String> {
    let mut bf = pj(
        r#"{"name":"tf","realm":1,"layers":[0,0,0,0,0],"n_body":2,"n_qi":2,"ward":{"ws_base":0,"block":0,"payload":0},"arts":[]}"#,
    )?;
    bf["arts"] = pj(arts)?;
    for (k, v) in pj(extra)?.as_object().ok_or("extra")? {
        bf[k] = v.clone();
    }
    compile_build_json(&e.k, &e.lib, &bf)
}

fn run_fixed(k: &Constants, pa: &Profile, pb: &Profile, seed: u64, setup: Setup) -> FightResult {
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: true,
        setup,
    };
    run_fight(pa, pb, k, seed, &opt)
}

fn init_fixed(k: &Constants, pa: &Profile, pb: &Profile, seed: u64) -> Fight {
    let mut f = Fight::new(k.clone());
    let opt = FightOptions {
        fixed_order: true,
        ..FightOptions::default()
    };
    f.init(pa, pb, seed, &opt);
    f
}

fn fight_bf(e: &Env, arts: &str, extra: &str, def: &Profile) -> Result<Fight, String> {
    Ok(init_fixed(&e.k, &compile_bf(e, arts, extra)?, def, 7))
}

fn fire_at(f: &mut Fight, t: i64, ready: Vec<i64>) {
    (f.t, f.sides[0].ready, f.sides[0].basic_ready) = (t, ready, 999_999);
    f.act(0);
}

fn run_act(f: &mut Fight, act: &ActionDef) {
    let (ef, ctx) = (EffectDef::default(), Context::default());
    run_effect_actions(f, 0, &ef, std::slice::from_ref(act), 1.0, &ctx, false);
}

fn setup_sh(h: f64, q: f64) -> Setup {
    let mut s = Setup::default();
    (s.start_health_share, s.start_qi_share) = (h, q);
    s
}

fn basic_prof(realm: usize, n_body: f64) -> Profile {
    let mut p = Profile::default();
    (p.realm, p.m, p.n_body, p.n_qi) = (realm, 2.0, n_body, 1.0);
    (p.ward_pts, p.drain, p.crit_mult) = (200.0, 1.0, 1.7);
    p
}

fn mk_art(k: &Constants, id: &str, c: f64, cost: f64, cd: f64, tags: &[&str]) -> ArtDef {
    let mut a = ArtDef::default();
    a.base.id = id.to_owned();
    a.base.id_hash = fnv1a_64_nz(id);
    (a.base.c, a.base.cost, a.base.cd, a.base.dtype) = (c, cost, cd, k.dt_phys);
    (a.base.m_mult, a.base.charges) = (1.0, 1);
    a.base.tags = tags.iter().map(|t| k.intern_tag(t)).collect();
    rebuild_art_ctx(&mut a, k);
    a
}

fn miss_reason<'a>(end: &'a SideEnd, id: &str) -> Option<&'a str> {
    end.art_misses.get(id).map(|m| m.first_reason.as_str())
}

fn has_log(log: &[LogRow], pred: impl Fn(&LogRow) -> bool) -> bool {
    log.iter().any(pred)
}

fn stack_sum(f: &Fight, side: usize, debuffs: bool, el: usize) -> f64 {
    let s = f.side(side);
    (if debuffs { &s.debuffs } else { &s.buffs })
        .iter()
        .filter(|b| b.el == el)
        .map(|b| b.n)
        .sum()
}

fn counter_val(f: &Fight, side: usize, cid: &str) -> f64 {
    let (h, s) = (fnv1a_64_nz(cid), f.side(side));
    s.profile
        .counter_defs
        .iter()
        .position(|c| c.id_hash == h)
        .and_then(|i| s.counters.get(i).copied())
        .or_else(|| {
            s.extra_counters
                .iter()
                .find(|c| c.id_hash == h)
                .map(|c| c.val)
        })
        .unwrap_or(0.0)
}

fn set_counter_val(f: &mut Fight, side: usize, cid: &str, val: f64) {
    let h = fnv1a_64_nz(cid);
    if let Some(i) = f
        .side(side)
        .profile
        .counter_defs
        .iter()
        .position(|c| c.id_hash == h)
    {
        f.sides[side & 1].counters[i] = val;
    } else {
        f.sides[side & 1]
            .extra_counters
            .push(ExtraCounter { id_hash: h, val });
    }
}

fn life_val(p: &Profile, key: &str) -> Option<f64> {
    let h = life_key_hash(key);
    p.life.iter().find(|&&(lh, _)| lh == h).map(|&(_, v)| v)
}

fn art_hit(k: &Constants, att: usize, dfn: usize, c: f64) -> HitSpec<'static> {
    HitSpec {
        att_idx: att,
        dfn_idx: dfn,
        c,
        dtype: k.dt_phys,
        art: None,
        kind: HitKind::Art,
        trig: false,
        comp_id: None,
        pass_shields: false,
        ctags: None,
    }
}

/// Log-enabled vs log-disabled bit-identity across seeds, plus autopsy telemetry,
/// rhythm thresholds, fatigue rows, and all distinct `pay()` refusal reasons.
#[test]
fn m09_log_bit_identity_autopsy_telemetry_and_pay_refusal_reasons() -> Result<(), String> {
    let e = env()?;
    let mut pa = compile_bf(e, r#"[{"lib":"iron-spark"},{"lib":"forked-light"}]"#, "{}")?;
    let mut pb = pa.clone();
    (pa.crit, pa.evade, pb.crit, pb.evade) = (0.25, 0.20, 0.20, 0.15);

    let mut on_opt = FightOptions::default();
    (on_opt.log_enabled, on_opt.track_telemetry) = (true, true);
    for seed in [7_u64, 42, 1337, 9999] {
        let r0 = run_fight(&pa, &pb, &e.k, seed, &FightOptions::default());
        let r1 = run_fight(&pa, &pb, &e.k, seed, &on_opt);
        assert_eq!(
            (
                r1.winner,
                r1.ending,
                r1.timed_out,
                r1.t_ms,
                r1.deciding_layer
            ),
            (
                r0.winner,
                r0.ending,
                r0.timed_out,
                r0.t_ms,
                r0.deciding_layer
            )
        );
        let (a0, a1) = (&r0.a_end, &r1.a_end);
        assert!(a1.hp.to_bits() == a0.hp.to_bits() && a1.qi.to_bits() == a0.qi.to_bits());
        assert!(
            a1.dealt.to_bits() == a0.dealt.to_bits() && a1.spent.to_bits() == a0.spent.to_bits()
        );
        assert!(
            a1.dry_at_ms == a0.dry_at_ms
                && a1.fired == a0.fired
                && r1.b_end.hp.to_bits() == r0.b_end.hp.to_bits()
        );
        assert!(
            r0.log.is_empty()
                && !r1.log.is_empty()
                && a0.art_misses.is_empty()
                && r0.b_end.art_misses.is_empty()
        );
    }

    let rf = |a: &Profile, b: &Profile, s: u64| run_fixed(&e.k, a, b, s, Setup::default());
    let mut aut_a = basic_prof(0, 1.0);
    (aut_a.crit, aut_a.regen_bonus, aut_a.has_art_guards) = (1.0, -0.5, true);
    let mut guarded = mk_art(&e.k, "guarded-art", 1.0, 0.1, 1.0, &["sword"]);
    guarded.guards = compile_raw_conds(
        &e.k,
        &pj(r#"[{"read":"own.hp_share","op":"<=","value":0.01}]"#)?,
    )?;
    aut_a.arts = vec![
        mk_art(&e.k, "big-spend", 1.5, 0.9, 1.0, &["sword"]),
        guarded,
    ];
    let mut aut_b = basic_prof(0, 5.0);
    (aut_b.ward_pts, aut_b.body_shield, aut_b.evade) = (400.0, 0.25, 0.35);
    aut_b.shields.push(ShieldDef {
        size: 0.25,
        standing: true,
        pieces: 1,
        ..ShieldDef::default()
    });
    let r = rf(&aut_a, &aut_b, 123);
    let hc = |c: usize, m: f64| {
        has_log(&r.log, |x| {
            x.kind == LogKind::Hit && x.side == 'A' && x.v[c] >= m
        })
    };
    assert!(r.a_end.dry_at_ms >= 0 && hc(6, 1.0) && hc(7, 1e-9) && hc(8, 1e-9) && hc(9, 1e-9));
    assert!(
        has_log(&r.log, |x| x.kind == LogKind::Evade && x.side == 'B')
            && has_log(&r.log, |x| x.kind == LogKind::Rhythm
                && x.name == "composed")
    );
    assert_eq!(miss_reason(&r.a_end, "guarded-art"), Some("guard"));
    assert!(
        r.a_end
            .art_misses
            .get("big-spend")
            .and_then(|m| m.by_reason.get("oom"))
            .copied()
            .unwrap_or(0)
            >= 1
    );

    let foe = basic_prof(0, 3.0);
    let (mut hp_a, mut tm_a, mut sq_a, mut sq_b) = (
        basic_prof(0, 1.0),
        basic_prof(0, 1.0),
        basic_prof(0, 1.0),
        basic_prof(0, 3.0),
    );
    let mut blood = mk_art(&e.k, "blood-toll", 1.0, 0.0, 1.0, &["hit"]);
    blood.base.hp_cost = 0.99;
    hp_a.arts.push(blood);
    let r_hp = run_fixed(&e.k, &hp_a, &foe, 21, setup_sh(0.50, 1.0));
    assert_eq!(miss_reason(&r_hp.a_end, "blood-toll"), Some("low_hp"));

    let mut demon = mk_art(&e.k, "demon-art", 1.0, 0.2, 1.0, &["hit"]);
    demon.base.pool = Pool::TamMa;
    tm_a.arts.push(demon);
    assert_eq!(
        miss_reason(&rf(&tm_a, &foe, 22).a_end, "demon-art"),
        Some("pool_empty")
    );

    sq_a.arts
        .push(mk_art(&e.k, "big-qi-art", 1.0, 0.25, 1.0, &["hit"]));
    let (se, _) = compile_raw_effect(
        &e.k,
        &e.lib.event_alias,
        &pj(
            r#"{"id":"sq","on":"fight_start","do":[{"status":{"id":"sealed_qi","stacks":1,"for":10}}]}"#,
        )?,
        None,
    )?;
    (sq_b.effects, sq_b.n_unique_eids) = (vec![se], 1);
    index_effects(&e.k, &mut sq_b);
    assert_eq!(
        miss_reason(&rf(&sq_a, &sq_b, 23).a_end, "big-qi-art"),
        Some("sealed_qi")
    );

    let p_ba = basic_prof(0, 4.0);
    let r_ba = rf(&p_ba, &p_ba, 5);
    let a_rh: Vec<&str> = r_ba
        .log
        .iter()
        .filter(|x| x.kind == LogKind::Rhythm && x.side == 'A')
        .map(|x| x.name.as_str())
        .collect();
    assert_eq!(a_rh, vec!["composed"]);

    let mut p_st = basic_prof(0, 8.0);
    (p_st.hregen, p_st.ward_pts) = (0.05, 1500.0);
    let r_st = rf(&p_st, &p_st, 11);
    let fat = r_st
        .log
        .iter()
        .find(|x| x.kind == LogKind::Fatigue)
        .expect("fat");
    assert!(fat.t >= e.k.fatigue_start_ms && fat.nv == 3 && fat.v[0] > 0.0);

    let mut rh_a = basic_prof(0, 6.0);
    rh_a.arts
        .push(mk_art(&e.k, "slow-cast", 0.5, 0.05, 8.0, &["hit"]));
    let r_rh = rf(&rh_a, &basic_prof(0, 6.0), 29);
    let t0 = r_rh
        .log
        .iter()
        .find(|x| x.side == 'A' && x.kind == LogKind::Art)
        .expect("a")
        .t;
    let tc = r_rh
        .log
        .iter()
        .find(|x| x.side == 'A' && x.kind == LogKind::Rhythm && x.name == "composed" && x.t >= t0)
        .expect("c")
        .t;
    assert_eq!(tc, t0 + e.k.composed_after_ms);
    Ok(())
}

/// Explicit user guard bypasses 0.4 AI guard, `art_guards`/`plain_order`, MP-15 0.45x opening CD,
/// MP-30 active `burn_pill`, and `fire-undying-ember-lantern` reserve art grants.
#[test]
fn m09_user_guards_plain_order_mp15_mp30_and_lantern_reserve() -> Result<(), String> {
    let e = env()?;
    let run_coin = |ug: bool| {
        let mut pa = basic_prof(0, 1.0);
        pa.regen_bonus = -0.5;
        let mut coin = mk_art(&e.k, "coin-shot", 1.0, 0.05, 1.0, &["hit"]);
        if ug {
            let g = pj(r#"[{"read":"own.qi_share","op":">=","value":0.10}]"#).expect("j");
            coin.guards = compile_raw_conds(&e.k, &g).expect("g");
            coin.base.has_user_guard = true;
            pa.has_art_guards = true;
        }
        pa.arts.push(coin);
        run_fixed(&e.k, &pa, &basic_prof(0, 3.0), 17, setup_sh(1.0, 0.25))
    };
    assert_eq!(
        miss_reason(&run_coin(false).a_end, "coin-shot"),
        Some("ai_guard")
    );
    assert!(has_log(&run_coin(true).log, |x| x.kind == LogKind::Art
        && x.name == "coin-shot"
        && x.t <= 1000));

    let bf = pj(
        r#"{"name":"ord","realm":1,"layers":[10,20,10,0,0],"arts":[{"lib":"iron-spark"},{"lib":"forked-light"}],"art_guards":{"forked-light":[{"read":"foe.hp_share","op":"<=","value":0.55},{"read":"fight.time","op":">=","value":1}]},"plain_order":["forked-light","iron-spark"]}"#,
    )?;
    let po = compile_build_json(&e.k, &e.lib, &bf)?;
    assert!(
        po.arts[0].base.id == "forked-light"
            && po.arts[0].base.has_user_guard
            && po.arts[0].guards.len() == 2
    );
    let (mut bad_ag, mut bad_po) = (bf.clone(), bf);
    (bad_ag["art_guards"], bad_po["plain_order"]) = (json!(["bad"]), json!({"bad": 1}));
    assert!(
        compile_build_json(&e.k, &e.lib, &bad_ag).is_err()
            && compile_build_json(&e.k, &e.lib, &bad_po).is_err()
    );

    let pa_o = c_sim(
        e,
        r#"{"name":"a","realm":0,"M":2,"arts":[{"name":"slow","c":1.2,"cost":0.05,"cd":4},{"name":"quick","c":0.8,"cost":0.04,"cd":2},{"name":"esc","c":0,"cost":0.03,"cd":1.5,"escape":0.5}]}"#,
    )?;
    let pb_o = c_sim(
        e,
        r#"{"name":"b","realm":0,"M":2,"arts":[{"name":"jab","c":0.6,"cost":0.03,"cd":1}]}"#,
    )?;
    let f_o = init_fixed(&e.k, &pa_o, &pb_o, 11);
    assert_eq!(
        (&f_o.side(0).ready, &f_o.side(1).ready),
        (&vec![4000, 900, 1500], &vec![500])
    );

    let p_belt = c_sim(
        e,
        r#"{"name":"belt","realm":0,"M":2,"pill":{"element":"fire","grade":2}}"#,
    )?;
    let mut fb = init_fixed(&e.k, &p_belt, &Profile::default(), 11);
    let hpm = fb.side(0).hp_max;
    fb.sides[0].hp = hpm * 0.30;
    let ah = compile_raw_action(
        &e.k,
        &pj(r#"{"burn_pill":{"belt_effect":"heal_hp_pct","value":0.20}}"#)?,
        None,
    )?;
    let asm = compile_raw_action(&e.k, &pj(r#"{"burn_pill":{}}"#)?, None)?;
    run_act(&mut fb, &ah);
    assert!((fb.side(0).hp - hpm * 0.50).abs() < 1e-4);
    run_act(&mut fb, &ah);
    assert!((fb.side(0).hp - hpm * 0.50).abs() < 1e-4);
    run_act(&mut fb, &asm);
    assert!(stack_sum(&fb, 1, true, e.k.el_fire as usize) >= 8.0 - 1e-6);

    let lant = c_bf(
        e,
        r#"{"name":"l","realm":2,"layers":[1,0,0,0,0],"arts":[{"lib":"a-branch-in-spring"}],"items":["fire-undying-ember-lantern"]}"#,
    )?;
    assert!(lant.stack_dur_has && lant.stack_dur_pct[1][e.k.el_fire as usize] >= 45.0);
    assert!(
        lant.effects
            .iter()
            .any(|ef| ef.id == "reserve:fire-undying-ember-lantern:long-burn-light")
    );
    Ok(())
}

/// BUG-0008, BUG-0019, BUG-0035, BUG-0036, BUG-0037, BUG-0052, and 2nd Heaven's Rule ordering.
#[test]
fn m09_historical_compiler_traps_and_second_heavens_rule_ordering() -> Result<(), String> {
    let e = env()?;
    let Some(CompiledEffect::Active(ts)) = e.lib.effects.get("A Thin Stream Flows Far") else {
        panic!("A Thin Stream Flows Far missing");
    };
    let ts_mod = ts.records[0].def.actions[0]
        .mod_entries
        .iter()
        .find(|kv| kv.key == ModKeyId::CostRed)
        .map_or(0.0, |kv| kv.val);
    assert!((ts_mod - 0.2).abs() < 1e-9);

    let bf19 = pj(
        r#"{"name":"b19","realm":2,"layers":[1,0,0,0,0],"arts":[{"lib":"a-branch-in-spring"}],"tree_effects":["Easy Trial"],"prep_choices":{"_situation":"foreseen","kiep_trials":["half_qi","seventy_hp","no_pill"],"thien_dao_rule":["no_refusal","no_escape"],"ky_go_sacrifice":20}}"#,
    )?;
    let p19 = compile_build_json(&e.k, &e.lib, &bf19)?;
    for (k, v) in [
        ("prep.kiep_trials", 2.0),
        ("prep.kiep_trials.count", 3.0),
        ("prep.thien_dao_rule", 1.0),
        ("prep.ky_go_sacrifice", 15.0),
    ] {
        assert_eq!(life_val(&p19, k), Some(v));
    }
    let mut bf19n = bf19;
    bf19n["tree_effects"] = json!([]);
    bf19n["prep_choices"]["kiep_trials"] = json!(["a", "b", "c", "d"]);
    bf19n["prep_choices"]["ky_go_sacrifice"] = json!(-5);
    let p19n = compile_build_json(&e.k, &e.lib, &bf19n)?;
    assert_eq!(life_val(&p19n, "prep.kiep_trials"), Some(3.0));
    assert_eq!(life_val(&p19n, "prep.ky_go_sacrifice"), Some(-1.0));

    let mk_law = |rules: &str| {
        let mut v = pj(
            r#"{"name":"law","realm":2,"layers":[1,0,0,0,0],"arts":[{"lib":"a-branch-in-spring"}],"tree_effects":["Heaven's Rule","You Are the Law in This Fight"],"prep_choices":{"_situation":"foreseen","thien_dao_rule":[]}}"#,
        )
        .expect("v");
        v["prep_choices"]["thien_dao_rule"] = pj(rules).expect("r");
        compile_build_json(&e.k, &e.lib, &v).expect("law")
    };
    let p_nm = mk_law(r#"["no_mending","measured_haste"]"#);
    let p_dup = mk_law(r#"["no_mending","no_mending"]"#);
    assert_eq!(
        life_val(&p_nm, "prep.thien_dao_rule.first.no_mending"),
        Some(1.0)
    );
    assert_eq!(
        life_val(&p_nm, "prep.thien_dao_rule.second.measured_haste"),
        Some(1.0)
    );
    assert_eq!(life_val(&p_dup, "prep.thien_dao_rule.count"), Some(1.0));
    assert_eq!(
        life_val(&p_dup, "prep.thien_dao_rule.second.no_mending"),
        None
    );
    let opp = c_bf(
        e,
        r#"{"name":"o","realm":2,"layers":[1,0,0,0,0],"arts":[{"lib":"a-branch-in-spring"}]}"#,
    )?;
    let rl = run_fixed(&e.k, &p_nm, &opp, 77, Setup::default());
    let st1 = |s: char, n: &str| {
        has_log(&rl.log, |x| {
            x.kind == LogKind::Status && x.t == 1000 && x.other == Some(s) && x.name == n
        })
    };
    assert!(
        st1('A', "withering")
            && !st1('A', "slowed_time")
            && st1('B', "withering")
            && st1('B', "slowed_time")
    );
    assert!((init_fixed(&e.k, &p_nm, &opp, 77).m(0, ModKeyId::L2, None) - (-20.0)).abs() < 1e-9);

    assert!(compile_raw_effect(&e.k, &e.lib.event_alias, &pj(r#"{"id":"p","on":"always","do":[{"mod":{"dmg_more":0.2,"not_art_id":"a-branch-in-spring"}}]}"#)?, None).is_ok());
    for bad_r in [-1, 5] {
        let bj = json!({"realm": bad_r, "layers": [0, 0, 0, 0, 0], "arts": []});
        assert!(compile_build_json(&e.k, &e.lib, &bj).is_err());
    }
    let p_nw = c_bf(
        e,
        r#"{"name":"nw","realm":2,"layers":[1,0,0,0,0],"arts":[{"lib":"a-branch-in-spring"}],"ward":{"we":0},"reserved":0.8,"no_ward":true,"wards":[{"id":"tw","own_slot":true,"fields":{"model":"reserved","payload":{"phys":10},"reserve":0.3}}]}"#,
    )?;
    let p_lw = c_bf(
        e,
        r#"{"name":"lw","realm":2,"layers":[1,0,0,0,0],"arts":[{"lib":"a-branch-in-spring"}],"ward":{"ws_base":-150,"we":-100},"wards":[{"id":"xd","own_slot":true,"fields":{"model":"drain","payload":{"phys":10},"drain_base":1,"cost":0.05}}]}"#,
    )?;
    assert!((p_nw.reserved - 0.80).abs() < 1e-6 && p_lw.drain.is_finite() && p_lw.drain > 0.0);
    assert!(p_lw.wards[0].drain.is_finite() && p_lw.wards[0].drain > 0.0);

    let neutral =
        e.gd.items_cong_phap
            .harmony
            .get("neutral")
            .copied()
            .unwrap_or(1.0);
    let cfg = cong_phap::CongPhapConfig::from_game_data(&e.gd);
    let hm = cong_phap::harmony(&e.gd, &cfg, &["missing_el".to_owned()], &["kim".to_owned()]);
    assert!((hm - neutral).abs() < 1e-9);
    Ok(())
}

/// Tier-0 Rules 0.1–0.6: aliasing, conversion, counter-safe pokes, 0-c_art echo, dual-bar soul,
/// self-debuff/self-status bypass, held rest charge, AI guards, `pill-smoke`, & `adapted_copy`.
#[test]
fn m09_tier0_rules_aliasing_counters_dual_bar_rest_ai_guards_and_adapted_copy() -> Result<(), String>
{
    let e = env()?;
    let def = compile_bf(e, "[]", r#"{"n_body":20}"#)?;
    let fbf = |a: &str, x: &str| fight_bf(e, a, x, &def).expect("fbf");

    for (arts, scope, t) in [
        (
            r#"[{"lib":"pinning-arrow","is_common_rolled":true}]"#,
            r#"["bow","physical"]"#,
            3000,
        ),
        (r#"[{"lib":"cut-the-horse"}]"#, r#"["sword","hoa"]"#, 4000),
        (r#"[{"lib":"thunder-quench"}]"#, r#"["loi","slow"]"#, 6000),
        (
            r#"[{"id":"cb","c_art":2,"cost_share":0.02,"cooldown":3,"element":"","kind":"phys","tags":["sword"],"convert":{"to":"fire","share":0.25}}]"#,
            r#"["sword","hoa"]"#,
            3000,
        ),
    ] {
        let extra =
            format!(r#"{{"modifiers":[{{"key":"damage_more","value":50,"scope":{scope}}}]}}"#);
        let (mut f0, mut f1) = (fbf(arts, "{}"), fbf(arts, &extra));
        fire_at(&mut f0, t, vec![t]);
        fire_at(&mut f1, t, vec![t]);
        assert!(f1.side(0).dealt > f0.side(0).dealt * 1.40);
    }

    for (a0, poke, cid, sv, ex) in [
        ("the-handle-points-east", "fan-gust", "handle", 4.0, "{}"),
        ("counterweight-palm", "gourd-spout", "pan", 1.0, "{}"),
        (
            "remnant-next-movement",
            "string-cut",
            "remnant_movement",
            3.0,
            "{}",
        ),
        (
            "bar-the-gate",
            "flying-sword-strike",
            "term_struck",
            0.0,
            r#"{"tree_effects":["Serve a Term"]}"#,
        ),
    ] {
        let mut f = fbf(
            &format!(r#"[{{"lib":"{a0}"}},{{"lib":"{poke}","is_common_rolled":true}}]"#),
            ex,
        );
        if sv > 0.0 {
            set_counter_val(&mut f, 0, cid, sv);
        }
        fire_at(&mut f, 5000, vec![99_999, 5000]);
        assert!((counter_val(&f, 0, cid) - sv).abs() < 1e-9);
    }

    let mut fp = fbf(
        r#"[{"lib":"cloud-in-the-pool"},{"id":"ink","c_art":0,"cost_share":0.01,"cooldown":2,"element":"water","kind":"elem","tags":["water","ward"]}]"#,
        "{}",
    );
    fire_at(&mut fp, 2000, vec![2000, 99_999]);
    let d0 = fp.side(0).dealt;
    fire_at(&mut fp, 3000, vec![99_999, 3000]);
    assert!((counter_val(&fp, 0, "double_up") - 1.0).abs() < 1e-9 && fp.side(0).dealt > d0);

    let mut fc = fbf(
        r#"[{"lib":"add-a-voice"},{"lib":"ghosts-sing-old-poems"}]"#,
        "{}",
    );
    let hpm_b = fc.side(1).hp_max;
    for step in 0..12 {
        let t = 10_000 + step * 5000;
        fc.sides[0].qi = fc.side(0).qi_base;
        fire_at(&mut fc, t, vec![999_999, t]);
        fc.sides[1].hp = hpm_b;
        if fc.side(1).soul_bar_share <= 0.80 {
            break;
        }
    }
    fc.pulse(0);
    assert!(fc.side(1).soul_bar_share <= 0.80 && counter_val(&fc, 0, "chorus") >= 1.0);

    let mut fv = fbf(
        r#"[{"lib":"into-the-vent"}]"#,
        r#"{"modifiers":[{"key":"status_resist_pct","value":20,"scope":["burn"]},{"key":"status_resist_pct","value":100}]}"#,
    );
    fire_at(&mut fv, 2000, vec![2000]);
    assert!((stack_sum(&fv, 0, true, e.k.el_fire as usize) - 10.0).abs() < 1e-6);

    let sb_a = c_sim(
        e,
        r#"{"name":"s","realm":0,"M":2,"effects":[{"id":"r","on":"always","do":[{"mod":{"status_resist":100,"status_immune":1}}]},{"id":"b","on":"fight_start","do":[{"status":{"id":"bleed","stacks":2,"dur":6,"side":"own"}}]}]}"#,
    )?;
    let fb_b = c_sim(
        e,
        r#"{"name":"f","realm":0,"M":2,"effects":[{"id":"b","on":"fight_start","do":[{"status":{"id":"bleed","stacks":2,"dur":6,"side":"foe"}}]}]}"#,
    )?;
    let imm_a = c_sim(
        e,
        r#"{"name":"i","realm":0,"M":2,"effects":[{"id":"r","on":"always","do":[{"mod":{"status_immune":1}}]}]}"#,
    )?;
    let b_sid =
        e.k.status
            .iter()
            .position(|s| s.name == "bleed")
            .expect("bleed") as i32;
    let mut fs1 = init_fixed(&e.k, &sb_a, &fb_b, 7);
    fs1.t = 1000;
    fs1.fire_event(0, EventId::FightStart, Context::default());
    let mut fs2 = init_fixed(&e.k, &imm_a, &fb_b, 7);
    fs2.t = 1000;
    fs2.fire_event(1, EventId::FightStart, Context::default());
    assert!((fs1.side(0).st(b_sid) - 2.0).abs() < 1e-6 && fs2.side(0).st(b_sid) == 0.0);

    let monk = compile_bf(
        e,
        r#"[{"lib":"the-held-rest"},{"id":"ss","c_art":2,"cost_share":0.01,"cooldown":3,"element":"wood","kind":"elem","tags":["song","wood"]}]"#,
        r#"{"n_body":20}"#,
    )?;
    let (mut fm0, mut fm1) = (
        init_fixed(&e.k, &monk, &def, 7),
        init_fixed(&e.k, &monk, &def, 7),
    );
    fm0.t = 3000;
    let base_t = fm0.hit(art_hit(&e.k, 1, 0, 2.0));
    fire_at(&mut fm0, 3000, vec![99_999, 3000]);
    let song_b = fm0.side(0).dealt;
    fire_at(&mut fm1, 3000, vec![3000, 3000]);
    assert!((fm1.hit(art_hit(&e.k, 1, 0, 2.0)) / base_t - 0.65).abs() < 1e-4);
    for t in [4000, 5000] {
        fm1.t = t;
        fm1.pulse(0);
    }
    fire_at(&mut fm1, 5000, vec![99_999, 5000]);
    assert!((fm1.side(0).dealt / song_b - 1.60).abs() < 1e-4);

    let mut fe = fbf(
        r#"[{"lib":"the-silent-place"},{"lib":"coin-shot","is_common_rolled":true},{"lib":"hammer-price"}]"#,
        "{}",
    );
    set_counter_val(&mut fe, 0, "silent_place", 1.0);
    fire_at(&mut fe, 5000, vec![99_999, 5000, 6000]);
    assert_eq!(fe.side(0).fired[1], 0);
    fire_at(&mut fe, 5000, vec![99_999, 5000, 15_000]);
    assert!(fe.side(0).fired[1] == 1 && (counter_val(&fe, 0, "silent_place") - 1.0).abs() < 1e-9);

    let mut fmd = fbf(r#"[{"lib":"marching-dirge"}]"#, "{}");
    fire_at(&mut fmd, 3000, vec![3000]);
    set_counter_val(&mut fmd, 0, "measure", 3.0);
    fire_at(&mut fmd, 6000, vec![6000]);
    assert!(fmd.side(0).has_active_state_hash(fnv1a_64_nz("march")));
    set_counter_val(&mut fmd, 0, "measure", 4.0);
    fmd.t = 7000;
    fmd.act(0);
    assert!(!fmd.side(0).has_active_state_hash(fnv1a_64_nz("march")));

    let mut fw = fbf(r#"[{"lib":"when-the-season-comes"}]"#, "{}");
    fw.add_stacks(AddStacksArgs {
        src_idx: 0,
        target_idx: 0,
        el: e.k.el_wood,
        n: 6.0,
        dur: 10.0,
        is_buff: true,
        mark: TAG_NONE,
        is_companion: false,
    });
    let hpm = fw.side(0).hp_max;
    fw.sides[0].hp = hpm * 0.90;
    fire_at(&mut fw, 7000, vec![7000]);
    assert_eq!(fw.side(0).fired[0], 0);
    fw.sides[0].hp = hpm * 0.60;
    fire_at(&mut fw, 7000, vec![7000]);
    assert_eq!(fw.side(0).fired[0], 1);

    let mut fst = fbf(r#"[{"lib":"plant-the-stele"}]"#, "{}");
    let qm = fst.side(0).qi_base;
    for ki in 0..4 {
        let t = 3000 + ki * 1000;
        fst.sides[0].qi = qm;
        fire_at(&mut fst, t, vec![t]);
    }
    assert_eq!(fst.side(0).fired[0], 3);

    let mut fps = fbf(
        r#"[{"lib":"pill-smoke"}]"#,
        r#"{"pill":{"element":"wood","grade":3,"count":2}}"#,
    );
    fire_at(&mut fps, 6000, vec![6000]);
    assert!(fps.side(0).pills_left == 1);
    assert!(stack_sum(&fps, 1, true, e.k.el_wood as usize) >= 12.0 - 1e-6);
    fire_at(&mut fps, 13_000, vec![13_000]);
    assert_eq!(fps.side(0).pills_left, 0);

    let mut gated = "";
    for (_, id, a) in e.gd.combat_arts.iter() {
        if a.fields
            .get("requires")
            .and_then(|r| r.get("root_has"))
            .and_then(DataVal::as_list)
            .is_some_and(|l| !l.is_empty())
        {
            gated = id;
            break;
        }
    }
    assert!(!gated.is_empty());
    let blk = compile_bf(e, &format!(r#"[{{"lib":"{gated}"}}]"#), r#"{"purity":{}}"#)?;
    let adp = compile_bf(
        e,
        &format!(r#"[{{"lib":"{gated}","adapted_copy":true}}]"#),
        r#"{"purity":{}}"#,
    )?;
    assert!(blk.arts.is_empty() && adp.arts.len() == 1);
    assert!((adp.arts[0].base.m_mult - 0.90).abs() < 1e-6);
    Ok(())
}
