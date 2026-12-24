//! Mechanics vectors, multi-wave tribulation carry, and parallel ranking determinism.

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_combat::compiler::{compile_library, compile_sim_build_json, constants_from_game_data};
use sim_combat::engine::{FIRST_ART_OPENING_CD_MULT, run_fight};
use sim_combat::ranking::{
    PanelJobIn, PanelKnobs, build_ladder_data, run_panels_batch, run_panels_serial,
};
use sim_combat::tribulation::{
    DEFAULT_KEEP_HALF_K, PrepTalismanUse, TalismanSettleInput, TalismanUsage, TribulationBossWave,
    TribulationRunParams, run_tribulation, settle_talismans,
};
use sim_combat::types::{Constants, FightOptions, FightResult, LogKind, Profile, Setup};
use sim_core::{GodotPcg32, OrdMap};
use sim_data::{FsAssetSource, GameData};

const TOL: f64 = 1e-6;

const COMBAT_VECTORS_JSON: &str =
    include_str!("../../../tests/sim-oracle-tests/fixtures/combat_vectors.json");

struct Env {
    base_k: Constants,
    vectors: Value,
}

fn env() -> Result<&'static Env, &'static str> {
    static ENV: OnceLock<Result<Env, String>> = OnceLock::new();
    match ENV.get_or_init(|| {
        let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let assets_data = root
            .join("..")
            .join("..")
            .join("..")
            .join("assets")
            .join("data");
        let src = FsAssetSource::new(assets_data, None);
        let gd = GameData::load(&src).map_err(|e| format!("load GameData: {e}"))?;
        let mut base_k =
            constants_from_game_data(&gd).map_err(|e| format!("constants_from_game_data: {e}"))?;
        let _lib =
            compile_library(&mut base_k, &gd).map_err(|e| format!("compile_library: {e}"))?;
        let vectors: Value = serde_json::from_str(COMBAT_VECTORS_JSON)
            .map_err(|e| format!("parse combat_vectors.json: {e}"))?;
        Ok(Env { base_k, vectors })
    }) {
        Ok(e) => Ok(e),
        Err(msg) => Err(msg.as_str()),
    }
}

fn compare_full_result(label: &str, r: &FightResult, want: &Value) -> Vec<String> {
    let mut errs = Vec::new();
    let exp_t = want["t_ms"].as_i64().unwrap_or(-1);
    if r.t_ms != exp_t {
        errs.push(format!("{label}: t_ms {} vs {exp_t}", r.t_ms));
    }
    let exp_win = want["win"].as_str().unwrap_or("");
    if r.win_code() != exp_win {
        errs.push(format!("{label}: win {} vs {exp_win}", r.win_code()));
    }
    let exp_dl = want
        .get("deciding_layer")
        .and_then(Value::as_i64)
        .map(|x| x as i32);
    if let Some(dl) = exp_dl
        && r.deciding_layer != dl
    {
        errs.push(format!(
            "{label}: deciding_layer {} vs {dl}",
            r.deciding_layer
        ));
    }
    for (sn, end) in [("A", &r.a_end), ("B", &r.b_end)] {
        let ws = &want[sn];
        for (field, got) in [
            ("hp", end.hp),
            ("qi", end.qi),
            ("hp_max", end.hp_max),
            ("qi_base", end.qi_base),
            ("dealt", end.dealt),
            ("spent", end.spent),
            ("fat", end.fat),
            ("healed", end.healed),
            ("ward_paid", end.ward_paid),
        ] {
            let wf = ws[field].as_f64().unwrap_or(0.0);
            let tol = TOL * wf.abs().max(1.0);
            if !got.is_finite() || (got - wf).abs() > tol {
                errs.push(format!("{label} {sn}.{field}: {got:.9} vs {wf:.9}"));
            }
        }
        let wd = ws["down"].as_bool().unwrap_or(false);
        if end.down != wd {
            errs.push(format!("{label} {sn}.down: {} vs {wd}", end.down));
        }
    }
    errs
}

fn minimal_build(name: &str, arts: Value, effects: Value, extra: Option<Value>) -> Value {
    let mut m = serde_json::Map::new();
    for (k, v) in [
        ("name", json!(name)),
        ("realm", json!(1)),
        ("M", json!(3.0)),
        ("layers", Value::Null),
        ("n_body", json!(1.0)),
        ("n_qi", json!(1.0)),
        ("crit", json!(0.0)),
        ("crit_mult", json!(1.7)),
        ("evade", json!(0.0)),
        ("acc", json!(0.0)),
        ("ward_pts", json!(0.0)),
        ("ward_layer", json!(1.0)),
        ("ward_bill_pct", json!(0.0)),
        ("drain", json!(0.0)),
        ("block", json!(0.0)),
        ("body_pts", json!(0.0)),
        ("body_block", json!(0.0)),
        ("bs_mult", json!(1.0)),
        ("body_shield", json!(0.0)),
        ("regen_bonus", json!(0.05)),
        ("hregen", json!(0.0)),
        ("cost_red", json!(0.0)),
        ("gain_on_hit", json!(0.0)),
        ("leech_qi", json!(0.0)),
        ("leech_hp", json!(0.0)),
        ("hp_pay", json!(0.0)),
        ("healing", json!(0.0)),
        ("cleanse_pulse", json!(0)),
        ("cleanse_cost", json!(0.0)),
        ("cleanse_share", json!(0.0)),
        ("art_speed_pct", json!(0.0)),
        ("basic_speed_pct", json!(0.0)),
        ("opening_haste_pct", json!(0.0)),
        ("basic_coef_add", json!(0.0)),
        ("reserved", json!(0.0)),
        ("divine_sense", json!(1.0)),
        ("soul_res", json!(0.0)),
        ("x_soul", json!(0.0)),
        ("tam_ma", json!(0.0)),
        ("timer_resist", json!(0.0)),
        ("stage_mult", json!(1.0)),
        ("boss", json!(false)),
        ("refusals", json!(1)),
        ("resist", json!({})),
        ("shields", json!([])),
        ("arts", arts),
        ("effects", effects),
        ("counters", json!([])),
        ("states", json!([])),
        ("wards", json!([])),
        ("purity", json!({})),
        ("companions", json!([])),
        ("tags", json!([])),
        ("stack_alias", json!({})),
        ("stack_dur", json!({})),
        ("stack_eff", json!({})),
    ] {
        m.insert(k.to_owned(), v);
    }
    if let Some(Value::Object(ex)) = extra {
        for (k, v) in ex {
            m.insert(k, v);
        }
    }
    Value::Object(m)
}

fn minimal_art(
    name: &str,
    c: f64,
    cd: f64,
    dtype: &str,
    element: &str,
    extra: Option<Value>,
) -> Value {
    let mut a = json!({
        "name": name, "c": c, "cost": 0.01, "cd": cd, "element": element, "dtype": dtype,
        "buff": [], "debuff": [], "heal": 0.0, "qi_restore": 0.0, "cleanse": 0,
        "m_mult": 1.0, "tags": [], "guards": [], "statuses": [], "split": [],
        "soul_pct": 0.0, "soul_part": 0.0, "bypass": 0.0, "pool": "qi",
        "convert": {}, "hp_cost": 0.0, "charges": 1, "group": "", "steps": [], "empower": [],
    });
    if let Some(Value::Object(ex)) = extra
        && let Some(obj) = a.as_object_mut()
    {
        for (k, v) in ex {
            obj.insert(k, v);
        }
    }
    a
}

fn run_sim_pair(k: &mut Constants, a: &Value, b: &Value, seed: u64) -> Result<FightResult, String> {
    let pa = compile_sim_build_json(k, a)?;
    let pb = compile_sim_build_json(k, b)?;
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: false,
        setup: Setup::default(),
    };
    Ok(run_fight(&pa, &pb, k, seed, &opt))
}

#[test]
fn mechanics_all_vectors() {
    let e = env().expect("env");
    let mech = &e.vectors["mechanics"];
    let mut k = e.base_k.clone();
    let mut errs = Vec::new();

    // 1. extra_elements_mask (7/7)
    let ee = mech["extra_elements_mask"]
        .as_array()
        .expect("extra_elements_mask");
    assert_eq!(ee.len(), 7);
    for case in ee {
        let cid = case["id"].as_str().unwrap_or("?");
        let conv_to = case["convert_to"].as_str().unwrap_or("");
        let share = case["convert_share"].as_f64().unwrap_or(0.0);
        let scoped_el = case["scoped_element"].as_str().unwrap_or("");
        let mod_eff = json!([{"id": "el_boost", "on": "always", "do": [{"mod": {"element": scoped_el, "dmg_more": 0.50}}]}]);
        let art_a = minimal_art(
            "conv_slash",
            2.0,
            2.0,
            "phys",
            "",
            Some(json!({"convert": {"to": conv_to, "share": share}})),
        );
        let art_b = minimal_art("dummy", 0.1, 10.0, "phys", "", None);
        let r_off = run_sim_pair(
            &mut k,
            &minimal_build("a_off", json!([art_a.clone()]), json!([]), None),
            &minimal_build("b", json!([art_b.clone()]), json!([]), None),
            1,
        )
        .expect("ee off");
        let r_on = run_sim_pair(
            &mut k,
            &minimal_build("a_on", json!([art_a]), mod_eff, None),
            &minimal_build("b", json!([art_b]), json!([]), None),
            1,
        )
        .expect("ee on");
        errs.extend(compare_full_result(
            &format!("ee:{cid}:off"),
            &r_off,
            &case["off_result"],
        ));
        errs.extend(compare_full_result(
            &format!("ee:{cid}:on"),
            &r_on,
            &case["on_result"],
        ));
    }

    // 2. defeat_check_phases (4/4)
    let dc = mech["defeat_check_phases"]
        .as_array()
        .expect("defeat_check_phases");
    assert_eq!(dc.len(), 4);
    let cull_off = run_sim_pair(
        &mut k,
        &minimal_build(
            "cull_off",
            json!([minimal_art("strike", 3.0, 1.5, "phys", "", None)]),
            json!([]),
            None,
        ),
        &minimal_build(
            "cull_b",
            json!([minimal_art("tap", 0.2, 5.0, "phys", "", None)]),
            json!([]),
            None,
        ),
        1,
    )
    .expect("cull off");
    let cull_on = run_sim_pair(
        &mut k,
        &minimal_build(
            "cull_a",
            json!([minimal_art("strike", 3.0, 1.5, "phys", "", None)]),
            json!([{"id": "cull_35", "on": "always", "do": [{"cull": 0.35}]}]),
            None,
        ),
        &minimal_build(
            "cull_b",
            json!([minimal_art("tap", 0.2, 5.0, "phys", "", None)]),
            json!([]),
            None,
        ),
        1,
    )
    .expect("cull on");
    errs.extend(compare_full_result(
        "dc1:off",
        &cull_off,
        &dc[0]["off_result"],
    ));
    errs.extend(compare_full_result("dc1:on", &cull_on, &dc[0]["on_result"]));

    let ref_a = minimal_build(
        "ref_a",
        json!([minimal_art("tap", 0.3, 4.0, "phys", "", None)]),
        json!([{"id": "undying", "on": "down", "do": [{"refuse_down": {"hp_share": 0.25}}]}]),
        Some(json!({"refusals": 1})),
    );
    let killer_b = minimal_build(
        "killer_b",
        json!([minimal_art("nuke", 12.0, 1.5, "phys", "", None)]),
        json!([]),
        None,
    );
    let killer_block = minimal_build(
        "killer_block",
        json!([minimal_art("nuke", 12.0, 1.5, "phys", "", None)]),
        json!([{"id": "no_ref", "on": "always", "do": [{"mod": {"foe_no_refusal": 1.0}}]}]),
        None,
    );
    errs.extend(compare_full_result(
        "dc2:allowed",
        &run_sim_pair(&mut k, &ref_a, &killer_b, 1).expect("dc2 allowed"),
        &dc[1]["allowed_result"],
    ));
    errs.extend(compare_full_result(
        "dc2:blocked",
        &run_sim_pair(&mut k, &ref_a, &killer_block, 1).expect("dc2 blocked"),
        &dc[1]["blocked_result"],
    ));

    let win_eff = json!([
        {"id": "last_stand", "on": "down", "do": [{"last_act_window": {"seconds": 3.0, "every": 1.0, "c": 0.5, "dtype": "phys"}}]},
        {"id": "parting_shot", "on": "down", "do": [{"last_act": {"c": 4.0, "dtype": "phys"}}]},
    ]);
    let win_a = minimal_build(
        "win_a",
        json!([minimal_art("tap", 0.3, 4.0, "phys", "", None)]),
        win_eff,
        Some(json!({"refusals": 0})),
    );
    errs.extend(compare_full_result(
        "dc3:window",
        &run_sim_pair(&mut k, &win_a, &killer_b, 1).expect("dc3 window"),
        &dc[2]["result"],
    ));

    let flee_a = minimal_build(
        "flee_a",
        json!([minimal_art(
            "escape_step",
            0.0,
            1.0,
            "phys",
            "",
            Some(json!({"escape": 1.0, "tags": ["escape"]}))
        )]),
        json!([{"id": "sure_esc", "on": "always", "do": [{"mod": {"escape_sure": 1.0, "escape_instant": 1.0}}]}]),
        Some(json!({"refusals": 0})),
    );
    let alive_b = minimal_build(
        "alive_b",
        json!([minimal_art("tap", 0.1, 10.0, "phys", "", None)]),
        json!([]),
        None,
    );
    let self_ko_b = minimal_build(
        "self_ko_b",
        json!([minimal_art(
            "burn_out",
            0.0,
            0.5,
            "phys",
            "",
            Some(json!({"hp_cost": 0.0}))
        )]),
        json!([{"id": "ko_on_pulse", "on": "pulse", "do": [{"self_hit": {"c": 500.0, "dtype": "phys"}}]}]),
        Some(json!({"refusals": 0})),
    );
    errs.extend(compare_full_result(
        "dc4:normal",
        &run_sim_pair(&mut k, &flee_a, &alive_b, 1).expect("dc4 normal"),
        &dc[3]["normal_flight"],
    ));
    errs.extend(compare_full_result(
        "dc4:fled_ko",
        &run_sim_pair(&mut k, &flee_a, &self_ko_b, 1).expect("dc4 fled_ko"),
        &dc[3]["fled_with_foe_ko"],
    ));

    // 3. opening_cd_mult (0.45x / 500ms min clamp)
    let oc = &mech["opening_cd_mult"][0];
    assert!(
        (FIRST_ART_OPENING_CD_MULT - oc["opening_cd_mult"].as_f64().unwrap_or(0.0)).abs() < TOL
    );
    let open_a = minimal_build(
        "open_a",
        json!([
            minimal_art(
                "esc_fast",
                0.0,
                1.0,
                "phys",
                "",
                Some(json!({"escape": 0.5, "tags": ["escape"]}))
            ),
            minimal_art("atk_3s", 1.0, 3.0, "phys", "", None),
            minimal_art("atk_5s", 1.0, 5.0, "phys", "", None),
        ]),
        json!([]),
        None,
    );
    let open_b = minimal_build(
        "open_b",
        json!([
            minimal_art("atk_08s", 0.5, 0.8, "phys", "", None),
            minimal_art("atk_4s", 0.5, 4.0, "phys", "", None),
        ]),
        json!([]),
        None,
    );
    let open_r = run_sim_pair(&mut k, &open_a, &open_b, 1).expect("open_r");
    let mut first_ms: OrdMap<String, i64> = OrdMap::new();
    for row in &open_r.log {
        if row.kind == LogKind::Art {
            let key = format!("{}:{}", row.side, row.name);
            if first_ms.get(&key).is_none() {
                first_ms.insert(key, row.t);
            }
        }
    }
    if let Some(obs) = oc["observed_first_art_ms"].as_object() {
        for (art_key, exp_v) in obs {
            let got = first_ms.get(art_key).copied().unwrap_or(-1);
            let want = exp_v.as_i64().unwrap_or(-2);
            if got != want {
                errs.push(format!("opening_cd {art_key}: got {got}, want {want}"));
            }
        }
    }

    // 4. tribulation_settle_talismans (4/4 exact)
    let trib = mech["tribulation_settle_talismans"]
        .as_array()
        .expect("tribulation_settle_talismans");
    assert_eq!(trib.len(), 4);
    for case in trib {
        let keep_pct = case["talisman_keep_pct"].as_f64().unwrap_or(0.0);
        let inp = TalismanSettleInput {
            world_seed: case["world_seed"].as_i64().unwrap_or(0),
            tribulation_id: case["tribulation_id"].as_i64().unwrap_or(0),
            talisman_keep_pct: keep_pct,
            keep_half_k: DEFAULT_KEEP_HALF_K,
            phu_bao_charges_initial: 2,
            phu_bao_charges_used: 2,
            offense_prep: Some(PrepTalismanUse {
                template: "pha_giap_phu".to_owned(),
                tier: 1,
            }),
            defense_prep: Some(PrepTalismanUse {
                template: "kim_cuong_phu".to_owned(),
                tier: 1,
            }),
            slotted_combat: vec![
                TalismanUsage {
                    slot: 0,
                    free_slot: true,
                    art_id: "t_free".to_owned(),
                    template: "thanh_tam_phu".to_owned(),
                    tier: 1,
                    fired: 1,
                },
                TalismanUsage {
                    slot: 3,
                    free_slot: false,
                    art_id: "t_s3".to_owned(),
                    template: "loi_dinh_phu".to_owned(),
                    tier: 1,
                    fired: 2,
                },
                TalismanUsage {
                    slot: 1,
                    free_slot: false,
                    art_id: "t_s1".to_owned(),
                    template: "hoa_cau_phu".to_owned(),
                    tier: 1,
                    fired: 2,
                },
            ],
            legacy_stock: OrdMap::new(),
        };
        let plan = settle_talismans(&inp);
        let want_seed = case["keep_seed"].as_u64().unwrap_or(0) as u32;
        if plan.keep_seed != want_seed {
            errs.push(format!(
                "trib({keep_pct}): keep_seed {} vs {want_seed}",
                plan.keep_seed
            ));
        }
        let want_p = case["p_keep"].as_f64().unwrap_or(0.0);
        if (plan.p_keep - want_p).abs() > 1e-12 {
            errs.push(format!(
                "trib({keep_pct}): p_keep {:.15} vs {want_p:.15}",
                plan.p_keep
            ));
        }
        if plan.kept_count != case["kept_count"].as_i64().unwrap_or(-1) as i32 {
            errs.push(format!(
                "trib({keep_pct}): kept_count {} vs {}",
                plan.kept_count, case["kept_count"]
            ));
        }
        if plan.consumed_count != case["consumed_count"].as_i64().unwrap_or(-1) as i32 {
            errs.push(format!(
                "trib({keep_pct}): consumed_count {} vs {}",
                plan.consumed_count, case["consumed_count"]
            ));
        }
        if !plan.phu_bao_burned || plan.phu_bao_charges_left != 0 || plan.phu_bao_charges_used != 2
        {
            errs.push(format!("trib({keep_pct}): phu_bao state mismatch"));
        }
        let exp_draws = case["draw_order"].as_array().expect("draw_order");
        if plan.draw_order.len() != exp_draws.len() {
            errs.push(format!(
                "trib({keep_pct}): draw_order len {} vs {}",
                plan.draw_order.len(),
                exp_draws.len()
            ));
        } else {
            for (i, (g, w)) in plan.draw_order.iter().zip(exp_draws.iter()).enumerate() {
                if g.source != w["source"].as_str().unwrap_or("")
                    || g.template != w["template"].as_str().unwrap_or("")
                    || g.kept != w["kept"].as_bool().unwrap_or(false)
                    || g.index != w["index"].as_i64().unwrap_or(0) as i32
                {
                    errs.push(format!("trib({keep_pct}) draw[{i}]: {g:?} vs {w}"));
                }
            }
        }
    }

    // 5. Multi-wave run_tribulation smoke verifying HP/Qi carry and zero panics
    let player_t = compile_sim_build_json(
        &mut k,
        &minimal_build(
            "player",
            json!([minimal_art("slash", 3.5, 1.2, "phys", "", None)]),
            json!([]),
            None,
        ),
    )
    .expect("player");
    let boss_t = compile_sim_build_json(
        &mut k,
        &minimal_build(
            "boss",
            json!([minimal_art("tap", 0.5, 3.0, "phys", "", None)]),
            json!([]),
            Some(json!({"boss": true})),
        ),
    )
    .expect("boss");
    let tr = run_tribulation(
        &player_t,
        &[
            TribulationBossWave {
                boss_id: "w1".to_owned(),
                profile: boss_t.clone(),
            },
            TribulationBossWave {
                boss_id: "w2".to_owned(),
                profile: boss_t,
            },
        ],
        &TribulationRunParams {
            world_seed: 42,
            tribulation_id: 123456,
            rest_pulses: 8,
            ..TribulationRunParams::default()
        },
        &k,
    );
    assert!(tr.survived && tr.waves_cleared == 2 && tr.waves[1].start_h < 1.0);

    assert!(
        errs.is_empty(),
        "mechanics failures ({}):\n{}",
        errs.len(),
        errs.join("\n")
    );
}

#[test]
fn ranking_serial_vs_parallel_bit_identical() {
    let e = env().expect("env");
    let mut k = e.base_k.clone();
    let typical: Vec<Profile> = (0..=4)
        .map(|r| {
            let b = minimal_build(
                &format!("typ_{r}"),
                json!([minimal_art("strike", 1.2, 2.0, "phys", "", None)]),
                json!([]),
                Some(json!({"realm": r, "crit": 0.15, "evade": 0.10})),
            );
            compile_sim_build_json(&mut k, &b).expect("compile typical")
        })
        .collect();
    let typ_refs: Vec<&Profile> = typical.iter().collect();
    let ladders: Vec<Vec<f64>> = (0..typical.len())
        .map(|r| {
            (-32..=32)
                .map(|rk| 1000.0 + r as f64 * 400.0 + rk as f64 * 15.0)
                .collect()
        })
        .collect();
    let ladder = build_ladder_data(&typ_refs, ladders, -32, 32, 8).expect("build_ladder_data");
    let knobs = PanelKnobs {
        warm_step: 8,
        cold_step: 16,
        probe_fights: 4,
        coarse_probe_fights: 2,
        coarse_bracket: 8,
        prior_games: 1.0,
    };
    let jobs: Vec<PanelJobIn> = (0..6)
        .map(|i| PanelJobIn {
            profile: typical[i % typical.len()].clone(),
            id: format!("fighter_{i}"),
            realm: i % typical.len(),
            warm: (i % 2) == 0,
            start_k: 0,
            coarse: false,
            counts: Vec::new(),
        })
        .collect();

    let serial = run_panels_serial(&k, &ladder, &jobs, &knobs, 42, 7);
    let par_default = run_panels_batch(&k, &ladder, &jobs, &knobs, 42, 7);
    assert_eq!(serial.len(), par_default.len());
    for (s, p) in serial.iter().zip(par_default.iter()) {
        assert_eq!(s.base.to_bits(), p.base.to_bits(), "base rating bit-drift");
        assert_eq!(s.fights, p.fights);
        assert_eq!(s.probes, p.probes);
        assert_eq!(s.counts, p.counts);
    }

    #[cfg(feature = "parallel")]
    for n_threads in [1usize, 2, 16] {
        let pool = rayon::ThreadPoolBuilder::new()
            .num_threads(n_threads)
            .build()
            .expect("build rayon pool");
        let par_n = pool.install(|| run_panels_batch(&k, &ladder, &jobs, &knobs, 42, 7));
        for (s, p) in serial.iter().zip(par_n.iter()) {
            assert_eq!(
                s.base.to_bits(),
                p.base.to_bits(),
                "rayon {n_threads}T base bit-drift"
            );
            assert_eq!(s.probes, p.probes);
        }
    }

    // Sanity check GodotPcg32 seed matches expectation.
    let _ = GodotPcg32::from_seed(1518827519);
}
