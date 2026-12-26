//! Wave 14 Sub-Lane 2B (`sim-combat`) regression test suite covering all 10 RCs:
//! - P1: `RC2B-P1-01` (`sim_build` defaults & ward billing NaN guard)
//! - P1: `RC2B-P1-02` (`consume.per == 0.0` in packed & raw compilers)
//! - P1: `RC2B-P1-03` (`tribulation` tier-specific `aid` stock precedence)
//! - P2: `RC2B-P2-01` (`Fight::m` fast-path honors `DisableFullSet`)
//! - P2: `RC2B-P2-02` (`unpack_constants_json` validation)
//! - P2: `RC2B-P2-03` (packed & raw compiler bounds/vocabulary validation)
//! - P2: `RC2B-P2-04` (`sim_build` state & counter deduplication)
//! - P3: `RC2B-P3-02` (`reward_choices_from_bosses` oracle defaults + `boss_id`)

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Map, Value, json};
use sim_combat::compiler::constants::{DTYPES, ELEMENTS, data_val_to_json};
use sim_combat::compiler::pack_action::{unpack_action, unpack_art_base, unpack_override};
use sim_combat::compiler::raw_expr::{
    RawArtOpts, compile_raw_action, compile_raw_art_json, compile_raw_counter, compile_raw_state,
};
use sim_combat::compiler::{
    LibraryData, compile_build_json, compile_library, compile_sim_build_json,
    constants_from_game_data, unpack_constants_json, unpack_profile_json,
};
use sim_combat::engine::{Fight, run_fight};
use sim_combat::tribulation::{TribulationBossWave, TribulationRunParams, run_tribulation};
use sim_combat::tribulation_rules::reward_choices_from_bosses;
use sim_combat::types::{
    ActionDef, ArtBase, ArtDef, Constants, EffectDef, EventId, FightOptions, FilterDef, ModKV,
    ModKeyId, Profile, Setup, TempMod, VerbId, fnv1a_64_nz, index_effects, rebuild_art_ctx,
};
use sim_core::OrdMap;
use sim_data::{DataVal, FsAssetSource, GameData, TribulationBossDef};

struct Env {
    gd: GameData,
    k: Constants,
    lib: LibraryData,
}

fn env() -> Result<&'static Env, &'static str> {
    static ENV: OnceLock<Result<Env, String>> = OnceLock::new();
    match ENV.get_or_init(|| {
        let assets_data = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("..")
            .join("..")
            .join("..")
            .join("assets")
            .join("data");
        let src = FsAssetSource::new(assets_data, None);
        let gd = GameData::load(&src).map_err(|e| format!("load GameData: {e}"))?;
        let mut k = constants_from_game_data(&gd)?;
        let lib = compile_library(&mut k, &gd)?;
        Ok(Env { gd, k, lib })
    }) {
        Ok(e) => Ok(e),
        Err(msg) => Err(msg.as_str()),
    }
}

fn valid_packed_constants_json(gd: &GameData) -> Value {
    let ce = &gd.combat_engine;
    let mut d = Map::new();
    for (k, v) in ce.k.iter() {
        d.insert(k.clone(), data_val_to_json(v));
    }
    let scalars = [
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
    ];
    for (k, v) in scalars {
        d.insert(k.to_owned(), v);
    }
    let to_nested = |src: &OrdMap<String, OrdMap<String, f64>>| {
        let mut outer = Map::new();
        for (el, tab) in src.iter() {
            let inner: Map<String, Value> =
                tab.iter().map(|(s, v)| (s.clone(), json!(*v))).collect();
            outer.insert(el.clone(), Value::Object(inner));
        }
        Value::Object(outer)
    };
    let to_str_map = |src: &OrdMap<String, String>| {
        Value::Object(src.iter().map(|(k, v)| (k.clone(), json!(v))).collect())
    };
    d.insert("buff".to_owned(), to_nested(&ce.buff));
    d.insert("debuff".to_owned(), to_nested(&ce.debuff));
    d.insert("tick_type".to_owned(), to_str_map(&ce.tick_type));
    d.insert("elem_type".to_owned(), to_str_map(&ce.elem_type));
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

fn valid_packed_profile_json() -> Value {
    let mut m = Map::new();
    let zeros = "evade acc body_shield ward_pts drain block body_pts body_block hregen healing \
        cost_red hp_pay gain_on_hit leech_qi leech_hp reserved art_speed_pct basic_speed_pct \
        opening_haste_pct ward_bill_pct cleanse_cost cleanse_share soul_res x_soul tam_ma \
        timer_resist basic_coef_add cleanse_pulse";
    for k in zeros.split_whitespace() {
        m.insert(k.to_owned(), json!(0.0));
    }
    for k in "n_body n_qi ward_layer bs_mult stage_mult divine_sense".split_whitespace() {
        m.insert(k.to_owned(), json!(1.0));
    }
    for (k, v) in [
        ("realm", json!(1)),
        ("m", json!(3.0)),
        ("crit", json!(0.05)),
        ("crit_mult", json!(1.7)),
        ("regen_bonus", json!(0.05)),
        ("resist", json!({})),
        ("layers", json!([])),
        ("shields", json!([])),
        ("wards", json!([])),
        ("arts", json!([])),
        ("companions", json!([])),
        ("effects", json!([])),
    ] {
        m.insert(k.to_owned(), v);
    }
    Value::Object(m)
}

fn valid_packed_art_json() -> Value {
    let mut m = Map::new();
    let zeros = "heal qi_restore hp_cost bypass convert_share buff_n debuff_n cleanse \
        soul_pct soul_part escape node_speed_pct node_cost_pct";
    for k in zeros.split_whitespace() {
        m.insert(k.to_owned(), json!(0.0));
    }
    for (k, v) in [
        ("id", json!("slash_a")),
        ("element", json!("fire")),
        ("dtype", json!("phys")),
        ("pool", json!("qi")),
        ("c", json!(1.5)),
        ("cost", json!(0.05)),
        ("cd", json!(2.0)),
        ("m_mult", json!(1.0)),
        ("charges", json!(1)),
        ("buff_dur", json!(-1.0)),
        ("debuff_dur", json!(-1.0)),
    ] {
        m.insert(k.to_owned(), v);
    }
    Value::Object(m)
}

/// RC2B-P1-01 (Mandatory P1): omitted `ward_layer` defaults to `1.0`, `crit_mult` to `1.7`,
/// preventing `0/0 = NaN` ward billing and disabled crit bonus.
#[test]
fn compile_sim_build_json_omitted_ward_layer_and_crit_mult_use_profile_defaults_and_no_nan() {
    let e = env().expect("env");
    let minimal_a = json!({
        "name": "minimal_ward_fighter",
        "realm": 1, "M": 3.0, "n_body": 1.0, "n_qi": 1.0,
        "ward_pts": 50.0, "drain": 10.0, "crit": 0.25,
        "arts": [{ "name": "strike", "c": 1.5, "cost": 0.02, "cd": 1.5, "element": "fire", "dtype": "phys" }]
    });
    let pa = compile_sim_build_json(&e.k, &minimal_a).expect("compile minimal sim_build");
    assert!((pa.ward_layer - 1.0).abs() < 1e-12);
    assert!((pa.crit_mult - 1.7).abs() < 1e-12);

    let foe = json!({
        "name": "foe", "realm": 1, "M": 3.0, "n_body": 1.0, "n_qi": 1.0,
        "arts": [{ "name": "foe_hit", "c": 2.0, "cost": 0.02, "cd": 1.2, "element": "", "dtype": "phys" }]
    });
    let pb = compile_sim_build_json(&e.k, &foe).expect("compile foe");
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let res = run_fight(&pa, &pb, &e.k, 7, &opt);
    for end in [&res.a_end, &res.b_end] {
        assert!(end.hp.is_finite() && end.qi.is_finite());
        assert!(end.dealt.is_finite() && end.ward_paid.is_finite());
    }
    assert!(res.a_end.ward_paid > 0.0, "active ward must bill finite Qi");
    for row in &res.log {
        for &v in &row.v[..row.nv] {
            assert!(v.is_finite(), "log value must be finite: {row:?}");
        }
    }

    assert!(
        compile_sim_build_json(&e.k, &json!({ "name": "z", "realm": 1, "ward_layer": 0.0 }))
            .is_err()
    );
    assert!(
        compile_sim_build_json(
            &e.k,
            &json!({ "name": "n", "realm": 1, "ward_layer": -0.5 })
        )
        .is_err()
    );
}

/// RC2B-P1-02 (Mandatory P1): `consume.per == 0.0` rejected in both packed and raw compilers.
#[test]
fn consume_action_per_zero_rejected_in_both_packed_and_raw_compilers() {
    let e = env().expect("env");
    let empty: OrdMap<String, i32> = OrdMap::new();

    let mut packed_prof = valid_packed_profile_json();
    packed_prof["effects"] = json!([{
        "id": "bad_consume_packed", "on": "art_fired",
        "actions": [{ "verb": "consume", "arg": { "el": "fire", "side": "foe", "kind": "debuff", "n": 5, "per": 0.0 } }]
    }]);
    let err_packed = unpack_profile_json(&e.k, &packed_prof).expect_err("packed consume per=0");
    assert!(err_packed.contains("per cannot be 0"), "{err_packed}");

    let err_act = unpack_action(
        &e.k,
        &empty,
        &empty,
        &empty,
        &json!({ "verb": "consume", "arg": { "el": "fire", "per": 0.0 } }),
    )
    .expect_err("unpack_action consume per=0");
    assert!(err_act.contains("per cannot be 0"));

    let sim_bad = json!({
        "name": "bad_consume_sim", "realm": 1,
        "effects": [{ "id": "bad_raw", "on": "art_fired", "do": [{ "consume": { "el": "fire", "per": 0.0 } }] }]
    });
    assert!(
        compile_sim_build_json(&e.k, &sim_bad)
            .expect_err("sim_build consume per=0")
            .contains("per cannot be 0")
    );

    let build_bad = json!({
        "realm": 1, "layers": [0, 0, 0, 0, 0], "arts": [],
        "effects": [{ "id": "bad_build", "on": "art_fired", "do": [{ "consume": { "el": "fire", "per": 0.0 } }] }]
    });
    assert!(
        compile_build_json(&e.k, &e.lib, &build_bad)
            .expect_err("build consume per=0")
            .contains("per cannot be 0")
    );

    for bad in [
        json!({ "verb": "consume", "arg": { "el": "fire", "side": "ally" } }),
        json!({ "verb": "consume", "arg": { "el": "fire", "kind": "curse" } }),
    ] {
        assert!(unpack_action(&e.k, &empty, &empty, &empty, &bad).is_err());
    }
    for bad in [
        json!({ "consume": { "el": "bogus_el", "per": 1.0 } }),
        json!({ "consume": { "el": "fire", "side": "ally", "per": 1.0 } }),
        json!({ "consume": { "el": "fire", "kind": "curse", "per": 1.0 } }),
    ] {
        assert!(compile_raw_action(&e.k, &bad, None).is_err());
    }
}

/// RC2B-P1-03 (Mandatory P1): `run_tribulation` prefers tier-specific `aid` stock over pooled
/// template `tpl` stock in initialization, per-wave cap, and post-wave decrement.
#[test]
fn tribulation_arc_prefers_tier_specific_aid_stock_over_pooled_template_stock() {
    let e = env().expect("env");
    let k = &e.k;
    let (aid, tpl) = ("tal:hoa_cau:t4", "hoa_cau");

    let mut tal_art = ArtDef {
        base: ArtBase {
            id: aid.to_owned(),
            id_hash: fnv1a_64_nz(aid),
            c: 1.5,
            cd: 0.5,
            element: k.el_fire,
            dtype: k.dt_fire,
            m_mult: 1.0,
            charges: 1,
            is_talisman: true,
            talisman_tier: 4,
            talisman_stock: 1,
            talisman_template: tpl.to_owned(),
            talisman_cost_cd_mult: 1.0,
            has_talisman_tag: true,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    rebuild_art_ctx(&mut tal_art, k);
    let mut basic_art = ArtDef {
        base: ArtBase {
            id: "finish_slash".to_owned(),
            id_hash: fnv1a_64_nz("finish_slash"),
            c: 2.0,
            cd: 1.0,
            element: k.el_fire,
            dtype: k.dt_phys,
            m_mult: 1.0,
            charges: 1,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    rebuild_art_ctx(&mut basic_art, k);

    let player = Profile {
        id: "trib_player".to_owned(),
        realm: 1,
        m: 3.0,
        n_body: 4.0,
        n_qi: 4.0,
        arts: vec![tal_art, basic_art],
        ..Profile::default()
    };
    let boss = Profile {
        id: "trib_boss".to_owned(),
        realm: 1,
        m: 1.5,
        n_body: 2.0,
        n_qi: 2.0,
        boss: true,
        ..Profile::default()
    };
    let waves = vec![
        TribulationBossWave {
            boss_id: "w1".to_owned(),
            profile: boss.clone(),
        },
        TribulationBossWave {
            boss_id: "w2".to_owned(),
            profile: boss,
        },
    ];

    let run_case = |tier_stock: i32, run_rem: Option<i32>| {
        let mut stock = OrdMap::new();
        stock.insert(tpl.to_owned(), 100);
        stock.insert(aid.to_owned(), tier_stock);
        let mut run_remaining = OrdMap::new();
        if let Some(rr) = run_rem {
            run_remaining.insert(aid.to_owned(), rr);
        }
        run_tribulation(
            &player,
            &waves,
            &TribulationRunParams {
                world_seed: 11,
                tribulation_id: 22,
                fight_stock_cap: 3,
                stock,
                run_remaining,
                ..TribulationRunParams::default()
            },
            k,
        )
    };

    // Case 1: Empty `run_remaining`, stock has pooled `hoa_cau: 100` AND tier-specific `aid: 1`.
    let res1 = run_case(1, None);
    assert_eq!(
        res1.slotted_talisman_usages
            .iter()
            .map(|u| u.fired)
            .sum::<i32>(),
        1
    );
    assert_eq!(res1.remaining_stock.get(aid).copied(), Some(0));
    assert_eq!(res1.remaining_stock.get(tpl).copied(), Some(100));
    assert_eq!(res1.run_remaining.get(aid).copied(), Some(0));

    // Case 2: `run_remaining[aid] = 5` while `stock[aid] = 1` and pooled `stock[tpl] = 100`.
    let res2 = run_case(1, Some(5));
    assert_eq!(
        res2.slotted_talisman_usages
            .iter()
            .map(|u| u.fired)
            .sum::<i32>(),
        1
    );
    assert_eq!(res2.remaining_stock.get(aid).copied(), Some(0));
    assert_eq!(res2.remaining_stock.get(tpl).copied(), Some(100));

    // Case 3: `run_remaining[aid] = 1` with `stock = {tpl: 100, aid: 5}` caps at 1.
    let res3 = run_case(5, Some(1));
    assert_eq!(
        res3.slotted_talisman_usages
            .iter()
            .map(|u| u.fired)
            .sum::<i32>(),
        1
    );
    assert_eq!(res3.remaining_stock.get(aid).copied(), Some(4));
    assert_eq!(res3.run_remaining.get(aid).copied(), Some(0));
}

/// RC2B-P2-01: `Fight::m` fast-path honors `ModKeyId::DisableFullSet` for unconditional
/// `set:<id>:full` always-on modifiers.
#[test]
fn fight_m_fast_path_honors_disable_full_set_for_unconditional_full_set_bonus() {
    let e = env().expect("env");
    let full_set_eff = EffectDef {
        id: "set:azure:full".to_owned(),
        id_hash: fnv1a_64_nz("set:azure:full"),
        on: EventId::Always,
        eff_state_idx: 0,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::OpeningHaste,
                val: 20.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    };
    let disable_eff = EffectDef {
        id: "breaker_passive".to_owned(),
        id_hash: fnv1a_64_nz("breaker_passive"),
        on: EventId::Always,
        eff_state_idx: 1,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::DisableFullSet,
                val: 1.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    };

    let mut pa_on = Profile {
        id: "full_on".to_owned(),
        effects: vec![full_set_eff.clone()],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(&e.k, &mut pa_on);
    assert!(pa_on.has_full_set_bonus);
    assert!(pa_on.always_splits[ModKeyId::OpeningHaste as usize].all_unfiltered_fixed);
    let mut f_on = Fight::new(e.k.clone());
    f_on.init(&pa_on, &Profile::default(), 1, &FightOptions::default());
    assert!((f_on.m(0, ModKeyId::OpeningHaste, None) - 20.0).abs() < 1e-12);

    let mut pa_off = Profile {
        id: "full_off".to_owned(),
        effects: vec![full_set_eff, disable_eff],
        n_unique_eids: 2,
        ..Profile::default()
    };
    index_effects(&e.k, &mut pa_off);
    let mut f_off = Fight::new(e.k.clone());
    f_off.init(&pa_off, &Profile::default(), 1, &FightOptions::default());
    assert!((f_off.m(0, ModKeyId::OpeningHaste, None) - 0.0).abs() < 1e-12);

    let mut f_dyn = Fight::new(e.k.clone());
    f_dyn.init(&pa_on, &Profile::default(), 1, &FightOptions::default());
    f_dyn.sides[0].temp_mods.push(TempMod {
        key: ModKeyId::DisableFullSet,
        v: 1.0,
        until: 10_000,
        filt: FilterDef::default(),
        eid_hash: 0,
    });
    f_dyn.sides[0].mods_ver += 1;
    assert!((f_dyn.m(0, ModKeyId::OpeningHaste, None) - 0.0).abs() < 1e-12);
}

/// RC2B-P2-02: `unpack_constants_json` validates `pulse_ms`, realm curves, `tick_type`/`elem_type`,
/// ticking elements, status `kind`/`dtype`, and the 12 mandatory core statuses.
#[test]
fn unpack_constants_json_validates_pulse_ms_realm_curves_tick_types_and_core_statuses() {
    let e = env().expect("env");
    let valid = valid_packed_constants_json(&e.gd);
    assert!(unpack_constants_json(&valid).is_ok());

    type Mutator = fn(&mut Value);
    let cases: [(&str, Mutator); 10] = [
        ("pulse_ms=0", |v| v["pulse_ms"] = json!(0)),
        ("empty_u", |v| v["u"] = json!([])),
        ("bad_supp_len", |v| v["supp"] = json!([1.0])),
        ("bad_tick_type", |v| {
            v["tick_type"]["fire"] = json!("bogus_dt")
        }),
        ("bad_elem_type", |v| {
            v["elem_type"]["bogus_el"] = json!("fire")
        }),
        ("missing_tick_dt", |v| {
            if let Some(m) = v["tick_type"].as_object_mut() {
                m.remove("fire");
            }
        }),
        ("missing_status_kind", |v| {
            if let Some(m) = v["status"]["sundered"].as_object_mut() {
                m.remove("kind");
            }
        }),
        ("bad_status_kind", |v| {
            v["status"]["sundered"]["kind"] = json!("unknown")
        }),
        ("bad_status_dtype", |v| {
            v["status"]["bleed"]["dtype"] = json!("bogus_dt")
        }),
        ("missing_core_status", |v| {
            if let Some(m) = v["status"].as_object_mut() {
                m.remove("bound");
            }
        }),
    ];
    for (label, mutate) in cases {
        let mut c = valid.clone();
        mutate(&mut c);
        assert!(
            unpack_constants_json(&c).is_err(),
            "expected Err for {label}"
        );
    }
}

/// RC2B-P2-03: Packed & raw JSON compilers reject out-of-range bounds and unknown vocab entries.
#[test]
fn packed_and_raw_compilers_reject_invalid_bounds_and_vocab() {
    let e = env().expect("env");
    let k = &e.k;
    let empty: OrdMap<String, i32> = OrdMap::new();

    let base_p = valid_packed_profile_json();
    assert!(unpack_profile_json(k, &base_p).is_ok());
    let prof_muts: Vec<(String, Value)> = serde_json::from_str(
        r#"[
        ["realm",-1],["realm",99],["layers",[1.0,2.0,3.0]],["feeds",[[0,1,500]]],
        ["companions",[{"c":1.0,"dtype":"bogus","cd":2.0}]],
        ["stack_alias",{"fire":["bogus_el"]}],["untaught_variant_elem","bogus_el"],
        ["states",{"s0":{"override_element":"bogus_el"}}],
        ["counter_def",{"c0":{"upkeep":{"pool":"mana","per_stack":1.0}}}],
        ["shields",[{"size":10.0,"stops":{"bogus_dt":0.5}}]],
        ["wards",[{"model":0,"payload":{"bogus_dt":0.5}}]],
        ["phu_bao",{"id":"pb1","tier":-1,"dtype":"phys","element":"fire"}],
        ["phu_bao",{"id":"pb1","tier":99,"dtype":"phys","element":"fire"}]
    ]"#,
    )
    .expect("prof_muts");
    for (field, val) in prof_muts {
        let mut p = base_p.clone();
        p[field.as_str()] = val;
        assert!(unpack_profile_json(k, &p).is_err(), "Err for {field}");
    }

    for bad_ov in [
        json!({ "convert": { "share": 0.5 } }),
        json!({ "convert": { "share": 0.5, "to": "bogus" } }),
        json!({ "dtype": "bogus" }),
        json!({ "keys": ["c"] }),
    ] {
        assert!(unpack_override(k, &bad_ov).is_err());
    }

    let base_art = valid_packed_art_json();
    assert!(unpack_art_base(k, &base_art).is_ok());
    for (field, val, extra) in [
        (
            "convert_share",
            json!(0.5),
            Some(("convert_to", json!("bogus"))),
        ),
        ("talisman_tier", json!(99), None),
        ("charges", json!(0), None),
        ("soul_part", json!(0.35), None),
    ] {
        let mut a = base_art.clone();
        a[field] = val;
        if let Some((ef, ev)) = extra {
            a[ef] = ev;
        }
        assert!(unpack_art_base(k, &a).is_err(), "art Err for {field}");
    }

    let bad_packed: Vec<Value> = serde_json::from_str(
        r#"[
        {"verb":"strip","arg":{"el":"bogus"}},{"verb":"refresh","arg":{"el":"bogus"}},
        {"verb":"refresh","arg":{"side":"ally"}},{"verb":"refresh","arg":{"kind":"curse"}},
        {"verb":"protect","arg":{"el":"bogus"}},{"verb":"return_damage","arg":{"dtype":"bogus"}},
        {"verb":"last_act","arg":{"dtype":"bogus"}},{"verb":"stop_clock","arg":{"side":"ally"}},
        {"verb":"timer","arg":{"side":"ally"}},
        {"verb":"last_act_window","arg":{"every":1.0,"hits":[{"c":1.0,"dtype":"bogus"}]}},
        {"verb":"release_ward","arg":{"consume":"bogus"}},
        {"verb":"release_ward","arg":{"dtype":"bogus"}}
    ]"#,
    )
    .expect("bad_packed");
    for act in &bad_packed {
        assert!(unpack_action(k, &empty, &empty, &empty, act).is_err());
    }

    let bad_raw: Vec<Value> = serde_json::from_str(
        r#"[
        {"stacks":{"el":"fire","side":"ally"}},{"status":{"id":"sundered","side":"ally"}},
        {"cleanse":{"el":"bogus"}},{"self_hit":{"c":1.0,"dtype":"bogus"}},
        {"counter":{"id":"c1","side":"ally"}},{"counter":{"tag":"bogus"}},
        {"timer":{"side":"ally"}},{"summon":{"dtype":"bogus"}},
        {"fire_art":{"which":"last","filter":{"element":"bogus"}}},
        {"strip":{"el":"bogus"}},{"refresh":{"el":"bogus"}},{"refresh":{"side":"ally"}},
        {"protect":{"el":"bogus"}},{"return_damage":{"dtype":"bogus"}},
        {"last_act":{"dtype":"bogus"}},{"stop_clock":{"side":"ally"}},
        {"last_act_window":{"seconds":3.0,"every":0.0}},
        {"last_act_window":{"seconds":3.0,"every":1.0,"hits":[{"c":1.0,"dtype":"bogus"}]}},
        {"release_ward":{"consume":"bogus"}},{"release_ward":{"dtype":"bogus"}}
    ]"#,
    )
    .expect("bad_raw");
    for act in &bad_raw {
        assert!(compile_raw_action(k, act, None).is_err());
    }

    assert!(
        compile_raw_counter(&json!({ "id": "c1", "upkeep": { "pool": "mana", "per_stack": 1.0 } }))
            .is_err()
    );
    assert!(compile_raw_state(k, &json!({ "id": "s1", "mods": { "cost_red": 1.5 } })).is_err());
    assert!(compile_raw_state(k, &json!({ "id": "s1", "override_element": "bogus" })).is_err());

    let empty_scope = OrdMap::new();
    let opts = RawArtOpts {
        default_id: "art_x",
        default_mov_counter: "",
        scope_element: &empty_scope,
        cost_scale: 1.0,
        file_cost_share: 0.1,
        file_cooldown: 2.0,
        base_x: None,
        base_m: 1.0,
    };
    assert!(compile_raw_art_json(k, &json!({ "id": "a1", "element": "fire", "kind": "phys", "convert": { "share": 0.5, "to": "bogus" } }), &opts, |_| 1.0).is_err());
    assert!(
        compile_raw_art_json(
            k,
            &json!({ "id": "a2", "element": "fire", "kind": "phys", "extra_elements": ["bogus"] }),
            &opts,
            |_| 1.0
        )
        .is_err()
    );

    assert!(compile_sim_build_json(k, &json!({ "name": "pb", "realm": 1, "phu_bao": { "id": "pb", "tier": -1, "dtype": "phys", "element": "fire" } })).is_err());
    assert!(
        compile_build_json(
            k,
            &e.lib,
            &json!({ "realm": 99, "layers": [0, 0, 0, 0, 0], "arts": [] })
        )
        .is_err()
    );
    assert!(
        compile_build_json(
            k,
            &e.lib,
            &json!({ "realm": -1, "layers": [0, 0, 0, 0, 0], "arts": [] })
        )
        .is_err()
    );
    assert!(compile_build_json(k, &e.lib, &json!({ "realm": 1, "layers": [0, 0, 0, 0, 0], "arts": [], "ward": { "model": "cast" } })).is_err());
}

/// RC2B-P2-04: `compile_sim_build_json` deduplicates duplicate `states` and `counters` by `id_hash`.
#[test]
fn compile_sim_build_json_deduplicates_states_and_counters_by_id() {
    let e = env().expect("env");
    let payload = json!({
        "name": "dedup_fighter",
        "realm": 1,
        "states": [
            { "id": "stance_a", "start": true, "mods": { "dmg_more": 10.0 } },
            { "id": "stance_a", "start": true, "mods": { "dmg_more": 99.0 } },
            { "id": "stance_b", "mods": { "dmg_more": 5.0 } }
        ],
        "counters": [
            { "id": "heat", "cap": 3 },
            { "id": "heat", "cap": 99 },
            { "id": "frost", "cap": 5 }
        ]
    });
    let p = compile_sim_build_json(&e.k, &payload).expect("compile dedup payload");
    assert_eq!(p.states.len(), 2);
    assert_eq!(p.state_start_idx, 0);
    assert_eq!(p.state_start_indices, vec![0]);
    assert!((p.states[0].mods[0].val - 10.0).abs() < 1e-12);
    assert_eq!(p.counter_defs.len(), 2);
    assert!((p.counter_defs[0].cap - 3.0).abs() < 1e-12);
}

/// RC2B-P3-02: `reward_choices_from_bosses` defaults missing `kind` to `""`, `rarity` to `1`,
/// and captures `boss_id`.
#[test]
fn reward_choices_from_bosses_uses_oracle_fallbacks_and_captures_boss_id() {
    let mut reward_map = OrdMap::new();
    reward_map.insert("template".to_owned(), DataVal::Str("test_relic".to_owned()));
    reward_map.insert("qty".to_owned(), DataVal::Int(2));
    let mut fields = OrdMap::new();
    fields.insert("reward".to_owned(), DataVal::Map(Box::new(reward_map)));
    let boss = TribulationBossDef {
        id: "boss_synth_01".to_owned(),
        name: "Synthetic Thunder Sovereign".to_owned(),
        weight: 1.0,
        fields,
        ..TribulationBossDef::default()
    };
    let choices = reward_choices_from_bosses(&[&boss]);
    assert_eq!(choices.len(), 1);
    assert_eq!(choices[0].kind, "");
    assert_eq!(choices[0].rarity, 1);
    assert_eq!(choices[0].reward_id, ":test_relic:2:1");
    assert_eq!(choices[0].boss_id, "boss_synth_01");
}
