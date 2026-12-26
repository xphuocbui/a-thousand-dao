//! Wave 15 Sub-Lane 2B (`sim-combat`) safety & boundary regression tests covering all 10 RCs:
//! - P1: `RC2B-P1-01` (`slow()`/`exec_timer` `TimerResist` clamp & `basic_cd` `.max(0.01)` anti-hang)
//! - P1: `RC2B-P1-02` (`LadderData::rung_profile*` empty-rungs guard & `scale_profile_rung`/`build_ladder_data` finite `g > 0.0`)
//! - P1: `RC2B-P1-03` (`PanelWalkState`/`eval_panel_with`/`run_panels_batch` `fights >= 1` clamp)
//! - P1: `RC2B-P1-04` (`Fight::soul_hit` `ds_att <= 0.0` / `ds_def <= 0.0` NaN -> `soul_cap` guard)
//! - P1: `RC2B-P1-05` (`unpack_constants_json`, `unpack_profile_json`, `compile_sim_build_json`, & inline denominator guards)
//! - P2: `RC2B-P2-01` (`compile_tribulation_boss` finite `m_eff > 0.0` & `dv_i64` float range guard)
//! - P2: `RC2B-P2-02` (hot-path dynamic modifier/debuff & pool denominator guards)
//! - P2: `RC2B-P2-03` (Option A: `apply_sanctuary_m_eff` non-finite/negative floor guard & explicit `wave_raw_m_eff` oracle parity)
//! - P2: `RC2B-P2-04` (`compile_build_json` strict schema, required keys, allowlists, & element validation)
//! - P3: `RC2B-P3-01` (`keep_chance` `+Inf`/`NaN`, NaN-safe clamps, & defensive engine indexing)

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Map, Value, json};
use sim_combat::compiler::constants::{DTYPES, ELEMENTS, data_val_to_json};
use sim_combat::compiler::{
    LibraryData, compile_build_json, compile_library, compile_sim_build_json,
    constants_from_game_data, unpack_constants_json, unpack_profile_json,
};
use sim_combat::effects::read::read;
use sim_combat::effects::run as run_effect_actions;
use sim_combat::engine::hit::HitSpec;
use sim_combat::engine::{Fight, run_fight};
use sim_combat::ranking::{
    LadderData, PanelJobIn, PanelKnobs, PanelWalkState, build_ladder_data, mirror_from_fight,
    run_panels_batch, run_panels_serial, scale_profile_rung,
};
use sim_combat::tribulation::{
    CarryOverParams, TribulationBossWave, TribulationRunParams, apply_sanctuary_m_eff,
    carry_over_shares, keep_chance, roll_keep, run_tribulation,
};
use sim_combat::tribulation_rules::{
    bosses_for_step, compile_tribulation_boss, reward_choices_from_bosses,
};
use sim_combat::types::{
    ActionDef, ArtBase, ArtDef, Constants, Context, EffectDef, EventId, FightOptions, FightResult,
    HitKind, MAXST, ModKV, ModKeyId, Pool, Profile, ReadDef, ReadKeyId, SideEnd, StatusSpec,
    TimerWhich, VerbId, fnv1a_64_nz, index_effects, rebuild_art_ctx,
};
use sim_core::{GodotPcg32, OrdMap};
use sim_data::{DataVal, FsAssetSource, GameData, TribulationBossDef};

struct Env {
    gd: GameData,
    k: Constants,
    lib: LibraryData,
}

fn env() -> Result<&'static Env, &'static str> {
    static ENV: OnceLock<Result<Env, String>> = OnceLock::new();
    match ENV.get_or_init(|| {
        let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let assets = root
            .join("..")
            .join("..")
            .join("..")
            .join("assets")
            .join("data");
        let gd = GameData::load(&FsAssetSource::new(assets, None)).map_err(|e| format!("{e}"))?;
        let mut k = constants_from_game_data(&gd)?;
        let lib = compile_library(&mut k, &gd)?;
        Ok(Env { gd, k, lib })
    }) {
        Ok(e) => Ok(e),
        Err(msg) => Err(msg.as_str()),
    }
}

fn valid_packed_constants(gd: &GameData) -> Value {
    let ce = &gd.combat_engine;
    let mut d: Map<String, Value> =
        ce.k.iter()
            .map(|(k, v)| (k.clone(), data_val_to_json(v)))
            .collect();
    for (k, v) in [
        ("pulse_ms", json!(500)),
        ("time_limit_ms", json!(60_000)),
        ("fatigue_start_ms", json!(30_000)),
        ("cooldown_min_ms", json!(500)),
        ("recharge_delay_ms", json!(2000)),
        ("soul_lockout_ms", json!(10_000)),
        ("escape_channel_ms", json!(2000)),
        ("u", json!(ce.u)),
        ("supp", json!(ce.supp)),
        ("block_unit", json!(ce.block_unit)),
        ("dtypes", json!(DTYPES)),
        ("elements", json!(ELEMENTS)),
    ] {
        d.insert(k.to_owned(), v);
    }
    let to_nested = |src: &OrdMap<String, OrdMap<String, f64>>| {
        Value::Object(
            src.iter()
                .map(|(el, tab)| {
                    (
                        el.clone(),
                        Value::Object(tab.iter().map(|(s, v)| (s.clone(), json!(*v))).collect()),
                    )
                })
                .collect(),
        )
    };
    let to_smap = |src: &OrdMap<String, String>| {
        Value::Object(src.iter().map(|(k, v)| (k.clone(), json!(v))).collect())
    };
    d.insert("buff".to_owned(), to_nested(&ce.buff));
    d.insert("debuff".to_owned(), to_nested(&ce.debuff));
    d.insert("tick_type".to_owned(), to_smap(&ce.tick_type));
    d.insert("elem_type".to_owned(), to_smap(&ce.elem_type));
    let mut st_m = Map::new();
    for (sid, sdef) in ce.status.iter() {
        let mut inner: Map<String, Value> = sdef
            .fields
            .iter()
            .map(|(fk, fv)| (fk.clone(), data_val_to_json(fv)))
            .collect();
        inner
            .entry("kind".to_owned())
            .or_insert_with(|| json!(sdef.kind));
        if !sdef.dtype.is_empty() {
            inner
                .entry("dtype".to_owned())
                .or_insert_with(|| json!(sdef.dtype));
        }
        st_m.insert(sid.clone(), Value::Object(inner));
    }
    d.insert("status".to_owned(), Value::Object(st_m));
    Value::Object(d)
}

fn valid_packed_profile() -> Value {
    let mut m = Map::new();
    for k in "evade acc body_shield ward_pts drain block body_pts body_block hregen healing \
        cost_red hp_pay gain_on_hit leech_qi leech_hp reserved art_speed_pct basic_speed_pct \
        opening_haste_pct ward_bill_pct cleanse_cost cleanse_share soul_res x_soul tam_ma \
        timer_resist basic_coef_add cleanse_pulse"
        .split_whitespace()
    {
        m.insert(k.to_owned(), json!(0.0));
    }
    for k in "n_body n_qi ward_layer bs_mult stage_mult divine_sense".split_whitespace() {
        m.insert(k.to_owned(), json!(1.0));
    }
    if let Ok(Value::Object(extra)) = serde_json::from_str::<Value>(
        r#"{"realm":1,"m":3.0,"crit":0.05,"crit_mult":1.7,"regen_bonus":0.05,"resist":{},"layers":[],"shields":[],"wards":[],"arts":[],"companions":[],"effects":[]}"#,
    ) {
        m.extend(extra);
    }
    Value::Object(m)
}

fn basic_hit(k: &Constants, att_idx: usize, dfn_idx: usize) -> HitSpec<'static> {
    HitSpec {
        att_idx,
        dfn_idx,
        c: 1.0,
        dtype: k.dt_phys,
        art: None,
        kind: HitKind::Basic,
        trig: false,
        comp_id: None,
        pass_shields: false,
        ctags: None,
    }
}

/// RC2B-P1-01: `timer_resist > 100%` with Slowed stacks and `basic_speed_pct == -100%`
/// never infinite-loop or overflow `basic_ready`, and `exec_timer` never flips delay into haste.
#[test]
fn p1_01_high_timer_resist_slow_and_zero_basic_speed_terminate_cleanly() {
    let e = env().expect("env");
    let pa = Profile {
        id: "tr_extreme".to_owned(),
        m: 2.0,
        timer_resist: 250.0,
        basic_speed_pct: -100.0,
        arts: vec![ArtDef {
            base: ArtBase {
                id: "dummy_art".to_owned(),
                id_hash: fnv1a_64_nz("dummy_art"),
                c: 1.0,
                cd: 3.0,
                dtype: e.k.dt_phys,
                m_mult: 1.0,
                charges: 1,
                ..ArtBase::default()
            },
            ..ArtDef::default()
        }],
        ..Profile::default()
    };
    let pb = Profile {
        id: "foe".to_owned(),
        m: 2.0,
        ..Profile::default()
    };

    let mut f = Fight::new(e.k.clone());
    f.init(&pa, &pb, 7, &FightOptions::default());
    let slow_spec = StatusSpec {
        sid: e.k.sid_slowed,
        stacks: 3.0,
        dur: 10.0,
        dur_mode: 1,
        ..StatusSpec::default()
    };
    f.apply_status(1, 0, &slow_spec, false);
    assert!(f.slow(0) >= 1.0);
    let bcd = f.basic_cd(0);
    assert!(bcd.is_finite() && bcd >= e.k.cooldown_min);

    f.t = 1000;
    f.sides[0].ready[0] = 4000;
    let delay_act = ActionDef {
        verb: VerbId::Timer,
        side_foe: true,
        by: 2.0,
        timer_which: TimerWhich::Longest,
        ..ActionDef::default()
    };
    run_effect_actions(
        &mut f,
        1,
        &EffectDef::default(),
        &[delay_act],
        1.0,
        &Context::default(),
        false,
    );
    assert_eq!(f.sides[0].ready[0], 4000);

    let res = run_fight(&pa, &pb, &e.k, 19, &FightOptions::default());
    assert!(res.a_end.hp.is_finite() && res.a_end.qi.is_finite() && res.t_ms > 0);
    assert!(res.b_end.hp.is_finite() && res.b_end.qi.is_finite());
}

/// RC2B-P1-02: empty `LadderData::rungs` never panics and extreme `g` is guarded/rejected.
#[test]
fn p1_02_ladder_empty_rungs_no_panic_and_scale_guards_extreme_g() {
    let e = env().expect("env");
    for rungs in [Vec::new(), vec![Vec::new()]] {
        let lad = LadderData {
            k_min: -1,
            k_max: 1,
            rung_div: 16,
            ladders: vec![vec![800.0, 1000.0, 1200.0]],
            rungs,
        };
        assert_eq!(lad.rung_profile(0, 0).realm, 0);
        assert_eq!(lad.rung_profile_arc(0, 0).realm, 0);
        let job = PanelJobIn {
            profile: Profile::default(),
            id: "empty".to_owned(),
            realm: 0,
            warm: true,
            start_k: 0,
            coarse: false,
            counts: Vec::new(),
        };
        let out_s = run_panels_serial(
            &e.k,
            &lad,
            std::slice::from_ref(&job),
            &PanelKnobs::default(),
            1,
            1,
        );
        let out_b = run_panels_batch(
            &e.k,
            &lad,
            std::slice::from_ref(&job),
            &PanelKnobs::default(),
            1,
            1,
        );
        assert!(!out_s[0].completed && out_s[0].fights == 0 && out_s == out_b);
    }

    let base = Profile {
        block: 10.0,
        body_block: 5.0,
        ..Profile::default()
    };
    for bad_g in [0.0, -2.0, f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
        let sc = scale_profile_rung(&base, bad_g);
        assert!(sc.stage_mult.is_finite() && sc.n_body.is_finite() && sc.n_qi.is_finite());
        assert!((sc.block - 10.0).abs() < 1e-12 && (sc.body_block - 5.0).abs() < 1e-12);
    }
    assert!(build_ladder_data(&[&base], vec![vec![1000.0]], -2200, -2200, 1).is_err());
    assert!(build_ladder_data(&[&base], vec![vec![1000.0]], 2200, 2200, 1).is_err());
}

/// RC2B-P1-03: non-positive `probe_fights` / `coarse_probe_fights` clamp to `1`, keep `counts`
/// monotonic, produce finite ratings, and preserve serial == batch parity.
#[test]
fn p1_03_panel_non_positive_probe_fights_clamped_to_one() {
    let e = env().expect("env");
    let base = Profile {
        id: "panel_p".to_owned(),
        m: 2.0,
        ..Profile::default()
    };
    let ladder = build_ladder_data(&[&base], vec![vec![800.0, 1000.0, 1200.0]], -1, 1, 16)
        .expect("build_ladder_data");
    assert_eq!(PanelWalkState::new(-1, 1, 0, 1, 1, -4).fights, 1);
    assert_eq!(PanelWalkState::new(-1, 1, 0, 1, 1, 0).fights, 1);

    for (coarse, raw_f) in [(false, -4), (false, 0), (true, -2), (true, 0)] {
        let knobs = PanelKnobs {
            probe_fights: raw_f,
            coarse_probe_fights: raw_f,
            ..PanelKnobs::default()
        };
        let job = PanelJobIn {
            profile: base.clone(),
            id: format!("j_{coarse}_{raw_f}"),
            realm: 0,
            warm: true,
            start_k: 0,
            coarse,
            counts: vec![(0, 5)],
        };
        let ser = run_panels_serial(&e.k, &ladder, std::slice::from_ref(&job), &knobs, 99, 2);
        let bat = run_panels_batch(&e.k, &ladder, std::slice::from_ref(&job), &knobs, 99, 2);
        assert_eq!(ser, bat);
        assert!(ser[0].completed && ser[0].fights > 0 && ser[0].base.is_finite());
        assert!(ser[0].probes.iter().all(|p| p.fights == 1));
        let c0 = ser[0]
            .counts
            .iter()
            .find(|&&(k, _)| k == 0)
            .map_or(0, |&(_, c)| c);
        assert!(c0 >= 5, "counts must never decrement (got {c0})");
    }
}

/// RC2B-P1-04: `Fight::soul_hit` returns `0.0` for `ds_att == 0` / `0/0` and `0 * +Inf`
/// instead of leaking `NaN.min(soul_cap) == soul_cap`.
#[test]
fn p1_04_soul_hit_zero_divine_sense_never_leaks_soul_cap() {
    let e = env().expect("env");
    let mut soul_art = ArtDef {
        base: ArtBase {
            id: "soul_bolt".to_owned(),
            id_hash: fnv1a_64_nz("soul_bolt"),
            soul_pct: 0.20,
            dtype: e.k.dt_soul,
            m_mult: 1.0,
            charges: 1,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    rebuild_art_ctx(&mut soul_art, &e.k);
    let zero_ds = Profile {
        divine_sense: 0.0,
        ..Profile::default()
    };
    let pos_ds = Profile {
        divine_sense: 2.0,
        ..Profile::default()
    };

    let mut f = Fight::new(e.k.clone());
    f.init(&zero_ds, &zero_ds, 1, &FightOptions::default());
    assert_eq!(f.soul_hit(0, 1, &soul_art), 0.0);

    let mut zero_pct = soul_art.clone();
    zero_pct.base.soul_pct = 0.0;
    f.init(&pos_ds, &zero_ds, 2, &FightOptions::default());
    assert_eq!(f.soul_hit(0, 1, &zero_pct), 0.0);
    let dmg = f.soul_hit(0, 1, &soul_art);
    assert!(dmg.is_finite() && (dmg - e.k.soul_cap * f.side(1).hp_max).abs() < 1e-6);
}

/// RC2B-P1-05: positive-denominator validation in `unpack_constants_json`,
/// `unpack_profile_json`, `compile_sim_build_json`, and inline engine guards.
#[test]
fn p1_05_positive_denominators_validated_and_inline_guards_prevent_nan() {
    let e = env().expect("env");
    let valid_k = valid_packed_constants(&e.gd);
    assert!(unpack_constants_json(&valid_k).is_ok());
    type JsonMutator = fn(&mut Value);
    let mutators: [(&str, JsonMutator); 5] = [
        ("cooldown_min=0", |v| v["cooldown_min"] = json!(0.0)),
        ("regen_k=0", |v| v["regen_k"] = json!(0.0)),
        ("cost_scale=0", |v| v["cost_scale"] = json!(0.0)),
        ("u[0]=0", |v| v["u"][0] = json!(0.0)),
        ("realm_def[0]=0", |v| v["realm_def"][0] = json!(0.0)),
    ];
    for (label, mutate) in mutators {
        let mut c = valid_k.clone();
        mutate(&mut c);
        assert!(unpack_constants_json(&c).is_err(), "Err for {label}");
    }

    let valid_p = valid_packed_profile();
    assert!(unpack_profile_json(&e.k, &valid_p).is_ok());
    for field in ["ward_layer", "n_body", "n_qi"] {
        for bad in [0.0, -1.0] {
            let mut p = valid_p.clone();
            p[field] = json!(bad);
            assert!(unpack_profile_json(&e.k, &p).is_err(), "{field}={bad}");
        }
        assert!(
            compile_sim_build_json(&e.k, &json!({ "name": "b", "realm": 1, field: 0.0 })).is_err()
        );
    }
    let minimal =
        compile_sim_build_json(&e.k, &json!({ "name": "min", "realm": 1, "M": 2.0 })).expect("min");
    assert!((minimal.n_body - 1.0).abs() < 1e-12 && (minimal.n_qi - 1.0).abs() < 1e-12);
    let min_res = run_fight(&minimal, &minimal, &e.k, 5, &FightOptions::default());
    assert!(min_res.a_end.hp.is_finite() && min_res.a_end.qi.is_finite());

    let mut k_zero = e.k.clone();
    k_zero.regen_k = 0.0;
    let p_zero = Profile {
        ward_layer: 0.0,
        ward_pts: 200.0,
        drain: 1.0,
        n_qi: 0.0,
        ..Profile::default()
    };
    let mut f = Fight::new(k_zero);
    f.init(&p_zero, &p_zero, 11, &FightOptions::default());
    f.pulse(0);
    assert!(f.side(0).qi.is_finite());
    let dealt = f.hit(basic_hit(&e.k, 0, 1));
    assert!(dealt.is_finite() && f.side(1).hp.is_finite() && f.side(1).qi.is_finite());
    let mut art_tt = ArtDef {
        base: ArtBase {
            id: "tt".to_owned(),
            cost: 0.1,
            pool: Pool::ThanThuc,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    rebuild_art_ctx(&mut art_tt, &e.k);
    let _ = f.pay(0, &art_tt, false);
    assert!(f.side(0).ts_spent.is_finite());
}

/// RC2B-P2-01 & RC2B-P2-02: `compile_tribulation_boss` rejects non-finite/non-positive `m_eff`,
/// `dv_i64` rejects saturating floats, and extreme dynamic denominators remain finite.
#[test]
fn p2_01_and_p2_02_boss_m_eff_dv_i64_and_hot_math_denominators() {
    let e = env().expect("env");
    let boss = bosses_for_step(&e.gd, "nguyen_anh_to_hoa_than")[0];
    for bad_m in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY, 0.0, -1.0] {
        assert!(compile_tribulation_boss(boss, 4, bad_m, &e.k, &e.lib).is_err());
    }

    let mut rmap = OrdMap::new();
    rmap.insert("template".to_owned(), DataVal::Str("relic".to_owned()));
    rmap.insert("qty".to_owned(), DataVal::Float(1e20));
    rmap.insert("rarity".to_owned(), DataVal::Float(1e20));
    let mut fields = OrdMap::new();
    fields.insert("reward".to_owned(), DataVal::Map(Box::new(rmap)));
    let synth = TribulationBossDef {
        id: "hf".to_owned(),
        name: "HF".to_owned(),
        weight: 1.0,
        fields,
        ..TribulationBossDef::default()
    };
    let choices = reward_choices_from_bosses(&[&synth]);
    assert_eq!((choices[0].qty, choices[0].rarity), (1, 1));

    let mut neg_mods = Profile {
        art_speed_pct: -100.0,
        opening_haste_pct: -100.0,
        arts: vec![ArtDef {
            base: ArtBase {
                id: "s".to_owned(),
                id_hash: fnv1a_64_nz("s"),
                c: 1.0,
                cd: 2.0,
                dtype: e.k.dt_phys,
                m_mult: 1.0,
                charges: 1,
                ..ArtBase::default()
            },
            ..ArtDef::default()
        }],
        effects: vec![EffectDef {
            id: "nd".to_owned(),
            id_hash: fnv1a_64_nz("nd"),
            on: EventId::Always,
            eff_state_idx: 0,
            actions: vec![ActionDef {
                verb: VerbId::Mod,
                mod_entries: vec![ModKV {
                    key: ModKeyId::DampenTaken,
                    val: -150.0,
                }],
                ..ActionDef::default()
            }],
            ..EffectDef::default()
        }],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(&e.k, &mut neg_mods);
    let mut f = Fight::new(e.k.clone());
    f.init(&neg_mods, &neg_mods, 3, &FightOptions::default());
    assert!(f.side(0).ready[0] < i64::MAX / 2);
    let dealt = f.hit(basic_hit(&e.k, 0, 1));
    assert!(dealt.is_finite() && dealt >= 0.0);

    f.sides[0].hp_max = 0.0;
    f.sides[1].hp_max = 0.0;
    f.sides[0].qi_base = 0.0;
    for key in [
        ReadKeyId::HpShare,
        ReadKeyId::HpMissingShare,
        ReadKeyId::QiShare,
        ReadKeyId::QiMissingShare,
        ReadKeyId::WardPaid,
        ReadKeyId::BodyShieldShare,
        ReadKeyId::WardShare,
        ReadKeyId::WardPeak,
        ReadKeyId::HpMaxLead,
    ] {
        assert!(
            read(
                &mut f,
                0,
                &ReadDef {
                    key,
                    ..ReadDef::default()
                },
                None
            )
            .is_finite()
        );
    }
}

/// RC2B-P2-03: non-finite/negative sanctuary floor hardening and exact oracle `wave_raw_m_eff` parity.
#[test]
fn p2_03_sanctuary_floor_hardening_and_explicit_wave_raw_m_eff_oracle_parity() {
    let e = env().expect("env");
    assert!((apply_sanctuary_m_eff(2.25, 2.5, 0.5) - 0.90).abs() < 1e-12);
    assert!((apply_sanctuary_m_eff(2.0, 2.5, f64::NAN) - 0.80).abs() < 1e-12);
    assert!((apply_sanctuary_m_eff(2.0, 2.5, -1.0) - 0.80).abs() < 1e-12);
    assert_eq!(apply_sanctuary_m_eff(f64::NAN, 2.5, 0.5), 0.0);

    let player = Profile {
        id: "p".to_owned(),
        n_body: 10.0,
        n_qi: 10.0,
        m: 20.0,
        ..Profile::default()
    };
    let mk_w = |id: &str, raw_m: f64| TribulationBossWave {
        boss_id: id.to_owned(),
        profile: Profile {
            id: id.to_owned(),
            n_body: 0.20 * raw_m,
            n_qi: 0.20 * raw_m,
            ..Profile::default()
        },
    };
    let waves = vec![mk_w("w1", 1.0), mk_w("w2", 1.5), mk_w("w3", 2.25)];
    let params = TribulationRunParams {
        world_seed: 7,
        tribulation_id: 11,
        sanctuary_prep_mult: 2.5,
        sanctuary_m_eff_floor: 0.5,
        wave_raw_m_eff: vec![1.0, 1.5, 2.25],
        ..TribulationRunParams::default()
    };
    let res = run_tribulation(&player, &waves, &params, &e.k);
    assert!(res.survived && res.waves.len() == 3);
    let unit_hp = e.k.health_units * e.k.u[0] * e.k.health_mult * e.k.realm_def[0];
    for (i, exp_m) in [0.50, 0.60, 0.90].into_iter().enumerate() {
        assert!((res.waves[i].result.b_end.hp_max - unit_hp * 0.20 * exp_m).abs() < 1e-6);
    }
    let nan_res = run_tribulation(
        &player,
        &waves[..1],
        &TribulationRunParams {
            sanctuary_prep_mult: 2.5,
            sanctuary_m_eff_floor: f64::NAN,
            ..TribulationRunParams::default()
        },
        &e.k,
    );
    assert!(nan_res.waves[0].result.b_end.hp_max.is_finite());
}

/// RC2B-P2-04: `compile_build_json` enforces strict schema, required fields, allowlists,
/// and element names while accepting valid `has_worn_gear` and all 23 live bosses.
#[test]
fn p2_04_compile_build_json_strict_schema_and_key_validation() {
    let e = env().expect("env");
    let valid: Value = serde_json::from_str(
        r#"{"name":"ok","realm":1,"layers":[0,0,0,0,0],"arts":[],"has_worn_gear":true}"#,
    )
    .expect("valid");
    assert!(compile_build_json(&e.k, &e.lib, &valid).is_ok());

    let bad_list: Vec<Value> = serde_json::from_str(
        r#"[
            null, [], {"realm":1,"arts":[]}, {"realm":1,"layers":[0,0,0,0,0]},
            {"realm":1,"layers":[0,0,0,0,0],"arts":[],"bogus_top":1},
            {"realm":1,"layers":[0,0,0,0,0],"arts":[],"ward":{"blcok":10.0}},
            {"realm":1,"layers":[0,0,0,0,0],"arts":[],"body":"bad"},
            {"realm":1,"layers":[0,0,0,0,0],"arts":[],"body":{"bogus":1.0}},
            {"realm":1,"layers":[0,0,0,0,0],"arts":[],"purity":{"fir":50.0}},
            {"realm":1,"layers":[0,0,0,0,0],"arts":[],"stack_alias":{"fir":["fire"]}},
            {"realm":1,"layers":[0,0,0,0,0],"arts":[],"stack_alias":{"fire":["bogus_el"]}}
        ]"#,
    )
    .expect("bad_list");
    for bad in &bad_list {
        assert!(
            compile_build_json(&e.k, &e.lib, bad).is_err(),
            "Err for {bad}"
        );
    }
    for (_, _, boss) in e.gd.tribulation_bosses.iter() {
        assert!(compile_tribulation_boss(boss, 4, 1.0, &e.k, &e.lib).is_ok());
    }
}

/// RC2B-P3-01: `keep_chance` handles `+Inf`/`NaN`, `mirror_from_fight` and `carry_over_shares`
/// sanitize `NaN`, and defensive engine bounds prevent panics on malformed state.
#[test]
fn p3_01_keep_chance_nan_safe_clamps_and_defensive_engine_indexing() {
    let e = env().expect("env");
    assert_eq!(keep_chance(f64::INFINITY, 100.0), 1.0);
    assert_eq!(keep_chance(f64::NAN, 100.0), 0.0);
    assert_eq!(keep_chance(50.0, f64::INFINITY), 0.0);
    let mut rng = GodotPcg32::from_seed(42);
    assert!(roll_keep(keep_chance(f64::INFINITY, 100.0), &mut rng));

    let m = mirror_from_fight(
        &FightResult {
            a_end: SideEnd {
                hp: f64::NAN,
                hp_max: 100.0,
                ..SideEnd::default()
            },
            b_end: SideEnd {
                hp: f64::INFINITY,
                hp_max: f64::NAN,
                ..SideEnd::default()
            },
            ..FightResult::default()
        },
        false,
    );
    assert_eq!(m.a_hp_frac, 0.0);
    assert!(m.b_hp_frac.is_finite() && (0.0..=1.0).contains(&m.b_hp_frac));

    let (hn, qn) = carry_over_shares(&CarryOverParams {
        health_end: f64::NAN,
        health_max: 100.0,
        qi_end: f64::NAN,
        qi_max: 100.0,
        rest_pulses: 8,
        regen_base: f64::NAN,
        regen_k: 0.08,
        regen_bonus: f64::NAN,
        double_ko_win: false,
    });
    assert_eq!(hn, 0.0);
    assert!(qn.is_finite() && (0.0..=1.0).contains(&qn));

    let mut f = Fight::new(e.k.clone());
    f.init(
        &Profile::default(),
        &Profile::default(),
        9,
        &FightOptions::default(),
    );
    f.sides[0].use_live_arts = true;
    f.sides[0].live_arts.clear();
    f.act(0);
    f.sides[0].n_order = MAXST;
    let spec = StatusSpec {
        sid: e.k.sid_slowed,
        stacks: 1.0,
        dur: 5.0,
        dur_mode: 1,
        ..StatusSpec::default()
    };
    f.apply_status(1, 0, &spec, false);
    assert_eq!(f.sides[0].n_order, MAXST);
}
