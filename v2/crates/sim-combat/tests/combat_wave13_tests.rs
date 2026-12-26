//! Wave 13 Sub-Lane 2B (`sim-combat`) targeted regression tests for all P1, P2, and P3 fixes.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_combat::compiler::constants::unpack_prep_choices_map;
use sim_combat::compiler::raw_expr::{compile_raw_action, compile_raw_state};
use sim_combat::compiler::{
    compile_library, compile_sim_build_json, constants_from_game_data, unpack_profile_json,
};
use sim_combat::engine::Fight;
use sim_combat::engine::hit::HitSpec;
use sim_combat::engine::statuses::AddStacksArgs;
use sim_combat::ranking::{
    PanelJobIn, PanelKnobs, build_ladder_data, run_panels_batch, run_panels_serial,
};
use sim_combat::tribulation::{
    DEFAULT_KEEP_HALF_K, TalismanSettleInput, TribulationBossWave, TribulationRunParams,
    run_tribulation, settle_talismans,
};
use sim_combat::types::{
    ActionDef, ArtBase, ArtDef, CondDef, CondOp, Constants, EffectDef, EventId, FightOptions,
    HitKind, LogKind, ModKV, ModKeyId, Profile, ReadDef, ReadKeyId, ShieldDef, StackBatch,
    TAG_NONE, VerbId, WardDef, WardModel, fnv1a_64_nz, index_effects, rebuild_art_ctx,
};
use sim_core::OrdMap;
use sim_data::{CombatArtDef, DataVal, FsAssetSource, GameData};

fn base_env() -> Result<&'static (GameData, Constants), &'static str> {
    static ENV: OnceLock<Result<(GameData, Constants), String>> = OnceLock::new();
    match ENV.get_or_init(|| {
        let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let assets_data = root
            .join("..")
            .join("..")
            .join("..")
            .join("assets")
            .join("data");
        let gd =
            GameData::load(&FsAssetSource::new(assets_data, None)).map_err(|e| format!("{e}"))?;
        let mut k = constants_from_game_data(&gd)?;
        let _lib = compile_library(&mut k, &gd)?;
        Ok((gd, k))
    }) {
        Ok(e) => Ok(e),
        Err(msg) => Err(msg.as_str()),
    }
}

fn minimal_packed_profile(effects: Value, states: Value) -> Value {
    let mut obj = serde_json::Map::new();
    for (key, val) in [
        ("realm", 0.0),
        ("m", 3.0),
        ("n_body", 1.0),
        ("n_qi", 1.0),
        ("crit", 0.0),
        ("crit_mult", 1.7),
        ("evade", 0.0),
        ("acc", 0.0),
        ("body_shield", 0.0),
        ("ward_pts", 0.0),
        ("ward_layer", 1.0),
        ("drain", 0.0),
        ("block", 0.0),
        ("body_pts", 0.0),
        ("body_block", 0.0),
        ("bs_mult", 1.0),
        ("regen_bonus", 0.0),
        ("hregen", 0.0),
        ("healing", 0.0),
        ("cost_red", 0.0),
        ("hp_pay", 0.0),
        ("gain_on_hit", 0.0),
        ("leech_qi", 0.0),
        ("leech_hp", 0.0),
        ("reserved", 0.0),
        ("stage_mult", 1.0),
        ("art_speed_pct", 0.0),
        ("basic_speed_pct", 0.0),
        ("opening_haste_pct", 0.0),
        ("ward_bill_pct", 0.0),
        ("cleanse_cost", 0.0),
        ("cleanse_share", 0.0),
        ("divine_sense", 1.0),
        ("soul_res", 0.0),
        ("x_soul", 0.0),
        ("tam_ma", 0.0),
        ("timer_resist", 0.0),
        ("basic_coef_add", 0.0),
        ("cleanse_pulse", 0.0),
    ] {
        obj.insert(key.to_owned(), json!(val));
    }
    obj.insert("effects".to_owned(), effects);
    obj.insert("states".to_owned(), states);
    Value::Object(obj)
}

fn find_mod(list: &[ModKV], key: ModKeyId) -> f64 {
    list.iter()
        .find(|kv| kv.key == key)
        .map_or(f64::NAN, |kv| kv.val)
}

/// Mandatory P1 Test #1 (`RC602-P1-07`).
#[test]
fn packed_and_state_bool_modifiers_decode_to_one() {
    let (_, k) = base_env().expect("base_env");

    let packed = minimal_packed_profile(
        json!([{
            "id": "bool_mod_eff",
            "on": "always",
            "actions": [{
                "verb": "mod",
                "arg": { "sure_crit": true, "ignore_block": true, "unmoved": false }
            }]
        }]),
        json!({ "st_bool": { "mods": { "untargetable": true, "status_immune": false } } }),
    );
    let prof = unpack_profile_json(k, &packed).expect("unpack_profile_json");
    let entries = &prof.effects[0].actions[0].mod_entries;
    assert!((find_mod(entries, ModKeyId::SureCrit) - 1.0).abs() < 1e-12);
    assert!((find_mod(entries, ModKeyId::IgnoreBlock) - 1.0).abs() < 1e-12);
    assert!((find_mod(entries, ModKeyId::Unmoved) - 0.0).abs() < 1e-12);
    assert!((find_mod(&prof.states[0].mods, ModKeyId::Untargetable) - 1.0).abs() < 1e-12);
    assert!((find_mod(&prof.states[0].mods, ModKeyId::StatusImmune) - 0.0).abs() < 1e-12);

    let (raw_st, _) = compile_raw_state(
        k,
        &json!({ "id": "raw_bool_st", "mods": { "untargetable": true, "status_immune": false } }),
    )
    .expect("compile_raw_state");
    assert!((find_mod(&raw_st.mods, ModKeyId::Untargetable) - 1.0).abs() < 1e-12);
    assert!((find_mod(&raw_st.mods, ModKeyId::StatusImmune) - 0.0).abs() < 1e-12);

    let mut pc_map = OrdMap::new();
    unpack_prep_choices_map(
        &json!({
            "prep_bool_test": {
                "option_mods": { "opt_a": { "no_evade": true, "unmoved": false } },
                "per_pick_mods": { "no_evade": true, "sure_crit": false }
            }
        }),
        &mut pc_map,
    )
    .expect("unpack_prep_choices_map");
    let spec = pc_map.get("prep_bool_test").expect("prep_bool_test");
    let opt_a = spec.option_mods.get("opt_a").expect("opt_a");
    assert!((find_mod(opt_a, ModKeyId::NoEvade) - 1.0).abs() < 1e-12);
    assert!((find_mod(opt_a, ModKeyId::Unmoved) - 0.0).abs() < 1e-12);
    assert!((find_mod(&spec.per_pick_mods, ModKeyId::NoEvade) - 1.0).abs() < 1e-12);
    assert!((find_mod(&spec.per_pick_mods, ModKeyId::SureCrit) - 0.0).abs() < 1e-12);
}

/// Mandatory P1 Test #2 (`RC602-P1-08`).
#[test]
fn apply_wshields_fires_shield_broken_before_mutations_and_guards_bounds() {
    let (_, k) = base_env().expect("base_env");
    let pa = Profile {
        id: "attacker".to_owned(),
        m: 3.0,
        n_body: 2.0,
        n_qi: 2.0,
        ..Profile::default()
    };
    let sb_eff = EffectDef {
        id: "sb_listener".to_owned(),
        id_hash: fnv1a_64_nz("sb_listener"),
        on: EventId::ShieldBroken,
        eff_state_idx: 0,
        actions: vec![ActionDef {
            verb: VerbId::FreeHit,
            c: 0.25,
            dtype: k.dt_phys,
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    };
    let mut pb = Profile {
        id: "defender".to_owned(),
        m: 3.0,
        n_body: 2.0,
        n_qi: 2.0,
        shields: vec![
            ShieldDef {
                size: 0.05,
                standing: true,
                pieces: 1,
                ..ShieldDef::default()
            },
            ShieldDef {
                size: 0.05,
                standing: true,
                pieces: 1,
                ..ShieldDef::default()
            },
        ],
        effects: vec![sb_eff],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(k, &mut pb);

    let mut f = Fight::new(k.clone());
    let opt = FightOptions {
        log_enabled: true,
        track_telemetry: true,
        ..FightOptions::default()
    };
    f.init(&pa, &pb, 42, &opt);
    f.t = 5000;
    assert_eq!(f.side(1).wshields.len(), 2);
    assert_eq!(f.side(1).wshields[0].quiet_since, 0);

    let strike = HitSpec {
        att_idx: 0,
        dfn_idx: 1,
        c: 5.0,
        dtype: k.dt_phys,
        art: None,
        kind: HitKind::Basic,
        trig: false,
        comp_id: None,
        pass_shields: false,
        ctags: None,
    };
    f.hit(strike);

    assert_eq!(f.side(1).wshields[0].left, 0.0);
    assert_eq!(f.side(1).wshields[1].left, 0.0);
    assert_eq!(f.side(1).wshields[0].quiet_since, 5000);
    assert_eq!(f.side(1).wshields[1].quiet_since, 5000);
    let sb_rows: Vec<usize> = f
        .log
        .iter()
        .enumerate()
        .filter(|(_, r)| r.kind == LogKind::Effect && r.name == "sb_listener")
        .map(|(idx, _)| idx)
        .collect();
    let hit_row = f
        .log
        .iter()
        .position(|r| r.kind == LogKind::Hit && r.side == 'A')
        .expect("outer basic hit row");
    assert_eq!(sb_rows.len(), 2);
    assert!(sb_rows[0] < hit_row && sb_rows[1] < hit_row);

    f.init(&pa, &pb, 43, &opt);
    f.t = 6000;
    f.sides[1].wshields.truncate(1);
    f.hit(strike);
    assert_eq!(f.side(1).wshields[0].left, 0.0);
    assert_eq!(f.side(1).wshields[0].quiet_since, 6000);
}

/// P2-12: `Side::reset` preserves heap capacities without `Self::default()`.
#[test]
fn side_reset_preserves_capacities_and_zeros_state() {
    let (_, k) = base_env().expect("base_env");
    let mut f = Fight::new(k.clone());
    f.init(
        &Profile::default(),
        &Profile::default(),
        7,
        &FightOptions::default(),
    );
    f.sides[0].ready.reserve(64);
    f.sides[0].buffs.reserve(32);
    f.sides[0].debuffs.reserve(32);
    f.sides[0].dealt = 999.0;
    f.sides[0].down = true;
    f.sides[0].refusals_left = 0;

    let (cap_r, cap_b, cap_d) = (
        f.sides[0].ready.capacity(),
        f.sides[0].buffs.capacity(),
        f.sides[0].debuffs.capacity(),
    );
    let sts_ptr = f.sides[0].sts.as_ptr();
    f.sides[0].reset();

    assert!(f.sides[0].ready.capacity() >= cap_r);
    assert!(f.sides[0].buffs.capacity() >= cap_b);
    assert!(f.sides[0].debuffs.capacity() >= cap_d);
    assert_eq!(f.sides[0].sts.as_ptr(), sts_ptr);
    assert!(f.sides[0].ready.is_empty() && f.sides[0].buffs.is_empty());
    assert_eq!(f.sides[0].dealt, 0.0);
    assert!(!f.sides[0].down);
    assert_eq!(f.sides[0].refusals_left, 1);
    assert_eq!(f.sides[0].reserve_keep, 1.0);
    assert_eq!(f.sides[0].soul_bar_share, 1.0);
}

/// P2-13: `pulse_expiries` evaluates `BatchDecayFlat` against intact `s.buffs`.
#[test]
fn pulse_expiries_and_cleanse_observe_intact_stacks() {
    let (_, k) = base_env().expect("base_env");
    let fire_el = k.el_names.iter().position(|e| e == "fire").expect("fire");
    let decay_eff = EffectDef {
        id: "conditional_decay".to_owned(),
        id_hash: fnv1a_64_nz("conditional_decay"),
        on: EventId::Always,
        eff_state_idx: 0,
        conds: vec![CondDef {
            read: ReadDef {
                key: ReadKeyId::Buff,
                el: fire_el as i32,
                ..ReadDef::default()
            },
            op: CondOp::Ge,
            value: 5.0,
            ..CondDef::default()
        }],
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::BatchDecayFlat,
                val: 1.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    };
    let mut pa = Profile {
        id: "decay_a".to_owned(),
        effects: vec![decay_eff],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(k, &mut pa);

    let mut f = Fight::new(k.clone());
    f.init(&pa, &Profile::default(), 11, &FightOptions::default());
    f.sides[0].buffs.push(StackBatch {
        id: 1,
        el: fire_el,
        n: 6.0,
        until: 500,
        src_idx: 0,
        length: 500,
        power: 1.0,
        mark: TAG_NONE,
        last_grow_ms: 0,
        fading: false,
    });
    f.sides[0].bc_ok = false;
    f.t = 500;
    f.pulse(0);

    assert_eq!(f.side(0).buffs.len(), 1);
    assert!((f.side(0).buffs[0].n - 5.0).abs() < 1e-9);
    assert!(f.side(0).buffs[0].fading);
}

/// P2-14 & P3-15: `Arc<Profile>` sharing and single-job `Box<Fight>` reuse.
#[test]
fn arc_profile_and_boxed_natal_patch_ranking_parity() {
    let (_, k) = base_env().expect("base_env");
    let base = Profile {
        id: "base".to_owned(),
        ..Profile::default()
    };

    let ladder = build_ladder_data(&[&base], vec![vec![800.0, 1000.0, 1200.0]], -1, 1, 16)
        .expect("build_ladder_data");
    assert_eq!(ladder.rung_profile(0, 0).realm, 0);
    assert!(Arc::ptr_eq(
        &ladder.rung_profile_arc(0, 0),
        &ladder.rungs[0][1]
    ));

    let job = PanelJobIn {
        profile: base,
        id: "single_job".to_owned(),
        realm: 0,
        warm: true,
        start_k: 0,
        coarse: false,
        counts: Vec::new(),
    };
    let knobs = PanelKnobs {
        probe_fights: 4,
        ..PanelKnobs::default()
    };
    let ser = run_panels_serial(k, &ladder, std::slice::from_ref(&job), &knobs, 123, 5);
    let bat = run_panels_batch(k, &ladder, std::slice::from_ref(&job), &knobs, 123, 5);
    assert_eq!(ser, bat);
}

/// P2-15: `validate_art_bounds` rejects R11 `soul_part`, `charges < 1`, bad `talisman_tier`.
#[test]
fn validate_art_bounds_rejects_r11_charges_and_talisman_tier() {
    let (_, k) = base_env().expect("base_env");
    let mk = |art: Value| json!({ "id": "b_test", "realm": 0, "arts": [art] });

    let e1 = compile_sim_build_json(
        k,
        &mk(json!({ "id": "bad_s", "element": "fire", "kind": "phys", "c": 1.0, "cd": 2.0, "soul_part": 0.35 })),
    )
    .expect_err("soul_part > 0.30");
    assert!(e1.contains("R11"));

    let e2 = compile_sim_build_json(
        k,
        &mk(json!({ "id": "bad_c", "element": "fire", "kind": "phys", "c": 1.0, "cd": 2.0, "charges": 0 })),
    )
    .expect_err("charges < 1");
    assert!(e2.contains("charges"));

    let e3 = compile_sim_build_json(
        k,
        &mk(json!({ "id": "bad_t", "element": "fire", "kind": "phys", "c": 1.0, "cd": 2.0, "talisman_tier": 99 })),
    )
    .expect_err("talisman_tier out of range");
    assert!(e3.contains("talisman_tier"));
}

/// P3-12: `cast_wards` deducts Qi before evaluating `CastWardDur`.
#[test]
fn cast_wards_deducts_qi_before_evaluating_cast_ward_dur() {
    let (_, k) = base_env().expect("base_env");
    let dur_eff = EffectDef {
        id: "low_qi_ward_dur".to_owned(),
        id_hash: fnv1a_64_nz("low_qi_ward_dur"),
        on: EventId::Always,
        eff_state_idx: 0,
        conds: vec![CondDef {
            read: ReadDef {
                key: ReadKeyId::QiShare,
                ..ReadDef::default()
            },
            op: CondOp::Lt,
            value: 0.90,
            ..CondDef::default()
        }],
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::CastWardDur,
                val: 100.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    };
    let mut pa = Profile {
        id: "ward_caster".to_owned(),
        wards: vec![WardDef {
            model: WardModel::Cast,
            cost: 0.25,
            up: 2.0,
            cooldown: 6.0,
            ..WardDef::default()
        }],
        effects: vec![dur_eff],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(k, &mut pa);

    let mut f = Fight::new(k.clone());
    f.init(&pa, &Profile::default(), 1, &FightOptions::default());
    f.t = 0;
    f.cast_wards(0);
    assert!(f.side(0).xwards[0].up);
    assert_eq!(f.side(0).xwards[0].until, 4000);
}

/// P3-13: `add_stacks` truncates negative `StackGrant` toward zero (`as i64`).
#[test]
fn add_stacks_truncates_negative_stack_grant_toward_zero() {
    let (_, k) = base_env().expect("base_env");
    let fire_el = k.el_names.iter().position(|e| e == "fire").expect("fire") as i32;
    let eff = EffectDef {
        id: "neg_frac_grant".to_owned(),
        id_hash: fnv1a_64_nz("neg_frac_grant"),
        on: EventId::Always,
        eff_state_idx: 0,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::StackGrant,
                val: -0.5,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    };
    let mut pa = Profile {
        id: "sg_a".to_owned(),
        effects: vec![eff],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(k, &mut pa);

    let mut f = Fight::new(k.clone());
    f.init(&pa, &Profile::default(), 1, &FightOptions::default());
    f.add_stacks(AddStacksArgs {
        src_idx: 0,
        target_idx: 0,
        el: fire_el,
        n: 3.0,
        dur: 5.0,
        is_buff: true,
        mark: TAG_NONE,
        is_companion: false,
    });
    assert!((f.side(0).buffs[0].n - 3.0).abs() < 1e-12);
}

/// P3-14 & P3-16: `node_cost_min_pct` from `GameData` and art `cooldown`/`cost_share` fallbacks.
#[test]
fn library_reads_node_cost_min_pct_and_preserves_art_fallbacks() {
    let (gd_base, _) = base_env().expect("base_env");
    let mut gd = gd_base.clone();
    gd.crafting_diagrams
        .config
        .insert("node_cost_min_pct".to_owned(), DataVal::Float(-42.5));

    let mut fields = OrdMap::new();
    fields.insert("c_art".to_owned(), DataVal::Float(1.2));
    gd.combat_arts
        .try_intern_unique(
            "synth_fallback_art".to_owned(),
            CombatArtDef {
                id: "synth_fallback_art".to_owned(),
                name: "Synth Fallback".to_owned(),
                element: "fire".to_owned(),
                kind: "phys".to_owned(),
                group: "test".to_owned(),
                cooldown: 0.0,
                cost_share: 0.0,
                tags: Vec::new(),
                fields,
            },
            "test",
        )
        .expect("intern synth_fallback_art");

    let mut k = constants_from_game_data(&gd).expect("constants");
    let lib = compile_library(&mut k, &gd).expect("compile_library");
    assert!((lib.node_cost_min_pct - (-42.5)).abs() < 1e-12);
    let entry = lib.arts.get("synth_fallback_art").expect("compiled art");
    assert!((entry.art.base.cd - lib.file_cooldown).abs() < 1e-12);
    assert!((entry.art.base.cost - lib.file_cost_share / lib.cost_scale).abs() < 1e-12);
}

/// P3-17: `raw_expr` `RemoveArt` & `CopyFoeArt` defaults match `pack_action`.
#[test]
fn raw_expr_remove_art_and_copy_foe_art_defaults_match_packed() {
    let (_, k) = base_env().expect("base_env");
    let rem = compile_raw_action(k, &json!({ "remove_art": {} }), None).expect("remove_art");
    assert!((rem.refund_qi_share - 0.30).abs() < 1e-12);
    let cpy1 = compile_raw_action(k, &json!({ "copy_foe_art": {} }), None).expect("copy dict");
    assert!((cpy1.dmg_mult - 0.7).abs() < 1e-12);
    let cpy2 = compile_raw_action(k, &json!({ "copy_foe_art": true }), None).expect("copy bool");
    assert!((cpy2.dmg_mult - 0.7).abs() < 1e-12);
}

/// P3-18: `settle_talismans` returns `-1` when `pb_used == 0`.
#[test]
fn settle_talismans_returns_neg_one_when_pb_used_zero() {
    let plan = settle_talismans(&TalismanSettleInput {
        world_seed: 100,
        tribulation_id: 200,
        talisman_keep_pct: 25.0,
        keep_half_k: DEFAULT_KEEP_HALF_K,
        phu_bao_charges_initial: 3,
        phu_bao_charges_used: 0,
        offense_prep: None,
        defense_prep: None,
        slotted_combat: Vec::new(),
        legacy_stock: OrdMap::new(),
    });
    assert_eq!(plan.phu_bao_charges_used, 0);
    assert_eq!(plan.phu_bao_charges_left, -1);
    assert!(!plan.phu_bao_burned);
}

/// P3-19 & P3-20: fallback sanctuary floor & distinct slot keying on shared `art_id`.
#[test]
fn tribulation_fallback_sanctuary_floor_and_distinct_slot_keying() {
    let (_, k) = base_env().expect("base_env");
    let mk_tal = |free_slot: bool| {
        let mut a = ArtDef {
            base: ArtBase {
                id: "dup_tal".to_owned(),
                id_hash: fnv1a_64_nz("dup_tal"),
                c: 4.0,
                cd: 0.5,
                element: 1,
                dtype: k.dt_phys,
                m_mult: 1.0,
                charges: 1,
                is_talisman: true,
                talisman_tier: 0,
                talisman_stock: 1,
                talisman_template: "hoa_cau_phu".to_owned(),
                talisman_free_slot: free_slot,
                talisman_cost_cd_mult: 1.0,
                has_talisman_tag: true,
                ..ArtBase::default()
            },
            ..ArtDef::default()
        };
        rebuild_art_ctx(&mut a, k);
        a
    };
    let player = Profile {
        id: "trib_p".to_owned(),
        n_body: 4.0,
        n_qi: 4.0,
        arts: vec![mk_tal(false), mk_tal(true)],
        ..Profile::default()
    };
    let boss = Profile {
        id: "trib_b".to_owned(),
        n_body: 2.0,
        n_qi: 2.0,
        ..Profile::default()
    };
    let waves = vec![TribulationBossWave {
        boss_id: "b0".to_owned(),
        profile: boss.clone(),
    }];
    let mut stock = OrdMap::new();
    stock.insert("hoa_cau_phu".to_owned(), 4);
    let params = TribulationRunParams {
        world_seed: 7,
        tribulation_id: 9,
        sanctuary_prep_mult: 10.0,
        sanctuary_m_eff_floor: 0.5,
        stock,
        ..TribulationRunParams::default()
    };
    let res = run_tribulation(&player, &waves, &params, k);
    let unattenuated_hp = k.health_units * k.u[0] * boss.n_body * k.health_mult * k.realm_def[0];
    assert!((res.waves[0].result.b_end.hp_max - unattenuated_hp * 0.5).abs() < 1e-6);
    assert_eq!(res.slotted_talisman_usages.len(), 2);
    assert_eq!(res.slotted_talisman_usages[0].slot, 0);
    assert!(!res.slotted_talisman_usages[0].free_slot);
    assert_eq!(res.slotted_talisman_usages[1].slot, 1);
    assert!(res.slotted_talisman_usages[1].free_slot);
}
