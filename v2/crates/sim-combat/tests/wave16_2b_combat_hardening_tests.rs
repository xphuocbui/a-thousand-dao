//! Wave 16 Sub-Lane 2B (`sim-combat`) regression & hardening tests covering all 11 RCs:
//! - P1: `RC16-2B-P1-01` (`build_diagram.rs` Rule 9a partial-fill occupancy `occ > slots`, `IC-W16-M1-11`)
//! - P1: `RC16-2B-P1-02` (`tribulation.rs` + `lib.rs` `apply_diagram_payload_to_profile` & `run_tribulation_arc_with_diagram`, `IC-W16-M1-11`)
//! - P2: `RC16-2B-P2-01` (`tribulation.rs` physical-domain sanctuary fallback when `wave_raw_m_eff` is omitted)
//! - P2: `RC16-2B-P2-02` (`engine/act_pay.rs` `Pool::TamMa` zero/negative `qi_max` NaN guard)
//! - P2: `RC16-2B-P2-03` (`engine/act_fire.rs` zero `hp_max` `hp_paid_share` guard)
//! - P3: `RC16-2B-P3-01` (`engine/hit_dot_soul.rs` `ds_def.is_nan()` fail-closed `0.0`)
//! - P3: `RC16-2B-P3-02` (`engine/mod.rs` `pulse_ms <= 0` / `start_*_share` NaN & `engine/state_math.rs` `m_of(&base, -1) == 0.0`)
//! - P3: `RC16-2B-P3-03` (`compiler/{raw_art.rs,pack_expr.rs}` unknown-key schema rejection vs oracle `build_compiler.hpp`)
//! - P3: `RC16-2B-P3-04` (`engine/act_pay.rs` `FoeCostExtra` `(1.0 + d_cu).max(0.01)` floor)
//! - P3: `RC16-2B-P3-05` (`engine/statuses.rs` `apply_status` NaN fail-closed chance roll)
//! - P3: `RC16-2B-P3-06` (`compiler/{build_compile.rs,library.rs,constants.rs}` positive-divisor validation symmetry)

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Map, Value, json};
use sim_combat::compiler::constants::{DTYPES, ELEMENTS, data_val_to_json};
use sim_combat::compiler::pack_expr::unpack_raw_status_spec;
use sim_combat::compiler::raw_expr::compile_raw_effect;
use sim_combat::compiler::{
    LibraryData, compile_build_json, compile_library, compile_sim_build_json,
    constants_from_game_data, unpack_constants_json,
};
use sim_combat::engine::{Fight, run_fight};
use sim_combat::tribulation::{TribulationBossWave, TribulationRunParams, run_tribulation};
use sim_combat::types::{
    ActionDef, ArtBase, ArtDef, Constants, EffectDef, EventId, FightOptions, ModKV, ModKeyId,
    PhuBaoDef, PhuBaoPart, Pool, Profile, Setup, StackBatch, StatusSpec, TAG_NONE, VerbId,
    fnv1a_64_nz, index_effects, rebuild_art_ctx,
};
use sim_combat::{apply_diagram_payload_to_profile, run_tribulation_arc_with_diagram};
use sim_core::OrdMap;
use sim_data::{DataVal, FsAssetSource, GameData};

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

fn mk_art(k: &Constants, id: &str, c: f64, cd: f64, tag_names: &[&str]) -> ArtDef {
    let mut tags = Vec::new();
    let mut has_talisman_tag = false;
    for &t in tag_names {
        let tid = k.intern_tag(t);
        if tid != TAG_NONE {
            tags.push(tid);
            if tid == k.tag_talisman {
                has_talisman_tag = true;
            }
        }
    }
    let mut a = ArtDef {
        base: ArtBase {
            id: id.to_owned(),
            id_hash: fnv1a_64_nz(id),
            c,
            cd,
            element: 1,
            dtype: k.dt_phys,
            m_mult: 1.0,
            charges: 1,
            tags,
            has_talisman_tag,
            ..ArtBase::default()
        },
        ..ArtDef::default()
    };
    rebuild_art_ctx(&mut a, k);
    a
}

fn mk_talisman_art(
    k: &Constants,
    id: &str,
    tpl: &str,
    stock: i32,
    free_slot: bool,
    c: f64,
    cd: f64,
) -> ArtDef {
    let mut a = mk_art(k, id, c, cd, &["talisman", "fire"]);
    a.base.is_talisman = true;
    a.base.talisman_tier = 1;
    a.base.talisman_stock = stock;
    a.base.talisman_template = tpl.to_owned();
    a.base.talisman_free_slot = free_slot;
    a.base.talisman_cost_cd_mult = 1.0;
    rebuild_art_ctx(&mut a, k);
    a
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

/// RC16-2B-P1-01 (`IC-W16-M1-11`): Rule 9a partial-fill occupancy (`occ > slots`) allows
/// Realm-0 fighters (`slots = 3`) to activate 4-node and 5-node Level-1 diagrams when `<= 3`
/// regular arts are placed, rejects `occ = 4 > 3`, preserves offline `open_n > slots` when
/// `placement` is empty, and excludes free-slot talismans / Phù Bảo / zero-stock talismans.
#[test]
fn p1_01_diagram_rule_9a_partial_fill_occupancy() {
    let e = env().expect("env");
    let diag_record = json!({
        "id": "synth_5node",
        "reserve_share": 0.12,
        "nodes": [
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 20.0 } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "art_speed_pct", "value": 10.0 } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 15.0 } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 10.0 } },
            { "unlock": 1, "polarity": "+", "rule": { "type": "mod", "key": "damage_pct", "value": 5.0 } }
        ],
        "links": [
            { "kind": "feed", "unlock": 1, "from": 1, "to": 2, "seconds": 0.5 }
        ]
    });

    let base_profile = || Profile {
        id: "r0_fighter".to_owned(),
        realm: 0,
        reserved: 0.05,
        arts: vec![
            mk_art(&e.k, "a1", 1.0, 2.0, &["sword"]),
            mk_art(&e.k, "a2", 1.0, 2.0, &["sword"]),
            mk_art(&e.k, "a3", 1.0, 2.0, &["sword"]),
            mk_art(&e.k, "a4", 1.0, 2.0, &["sword"]),
            mk_talisman_art(&e.k, "free_tal", "tpl_f", 2, true, 1.0, 2.0),
            mk_talisman_art(&e.k, "zero_tal", "tpl_z", 0, false, 1.0, 2.0),
        ],
        phu_bao: PhuBaoDef {
            present: true,
            id: "pb_seal".to_owned(),
            id_hash: fnv1a_64_nz("pb_seal"),
            armed: true,
            uses_per_fight: 1,
            ready_cd_ms: 4000,
            tags: vec![e.k.intern_tag("fire")],
            ..PhuBaoDef::default()
        },
        ..Profile::default()
    };

    // (a) 5 open nodes, slots = 3, 3 regular arts placed + 2 empty nodes -> activates!
    let mut p_ok = base_profile();
    let pay_ok = json!({
        "record": diag_record,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["a1", "a2", "a3", "", ""]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_ok, &pay_ok).expect("partial fill");
    assert!(
        p_ok.formation_standing,
        "3 placed arts <= 3 slots must stand"
    );
    assert!((p_ok.reserved - 0.17).abs() < 1e-9);
    assert_eq!(p_ok.feeds.len(), 1);
    let a1 = p_ok.arts.iter().find(|a| a.base.id == "a1").expect("a1");
    assert!((a1.base.m_mult - 1.20).abs() < 1e-9);

    // (b) 4 distinct regular arts placed > 3 slots -> rejected cleanly without mutating p.
    let mut p_over = base_profile();
    let pay_over = json!({
        "record": diag_record,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["a1", "a2", "a3", "a4", ""]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_over, &pay_over).expect("over cap");
    assert!(!p_over.formation_standing);
    assert!((p_over.reserved - 0.05).abs() < 1e-9);
    assert!(p_over.feeds.is_empty());

    // (c) Empty placement with open_n = 5 > slots = 3 -> preserves offline open_n rejection.
    let mut p_empty = base_profile();
    let pay_empty = json!({
        "record": diag_record,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": []
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_empty, &pay_empty).expect("empty pl");
    assert!(!p_empty.formation_standing);
    assert!((p_empty.reserved - 0.05).abs() < 1e-9);

    // (d) 3 regular arts + free-slot talisman + Phù Bảo -> occ is still 3 <= slots = 3!
    let mut p_excl = base_profile();
    let pay_excl = json!({
        "record": diag_record,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["a1", "a2", "a3", "free_tal", "pb_seal"]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_excl, &pay_excl).expect("excl");
    assert!(p_excl.formation_standing);
    assert!((p_excl.reserved - 0.17).abs() < 1e-9);

    // (e) Zero-stock talisman also excluded from occ.
    let mut p_zero = base_profile();
    let pay_zero = json!({
        "record": diag_record,
        "level": 1,
        "slots": 3,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["a1", "a2", "a3", "zero_tal", "phu_bao"]
    });
    apply_diagram_payload_to_profile(&e.k, &e.lib, &mut p_zero, &pay_zero).expect("zero stock");
    assert!(p_zero.formation_standing);
}

/// RC16-2B-P1-02 (`IC-W16-M1-11`): `run_tribulation_arc_with_diagram` re-evaluates the diagram
/// per wave after talisman/Phù Bảo consumption, drops phantom Wave-2 `adj_mod` buffs & stale
/// `phu_bao.gate_conds`, and accurately attributes talisman fires despite diagram art reordering.
#[test]
fn p1_02_tribulation_arc_with_diagram_reeval_and_talisman_tracking() {
    let e = env().expect("env");
    let k_arc = Arc::new(e.k.clone());

    // Diagram: Node 1 holds `tal_spark` (originally slot 1 -> reordered to wave slot 0);
    // Node 2 holds `sword_main` (originally slot 0 -> wave slot 1) with an `adj_mod` (+30% damage_pct)
    // gated on an adjacent `talisman`-tagged art in Node 1;
    // Node 3 holds Phù Bảo with a `gate` condition (must clear when charges hit 0 in Wave 2).
    let diag_pay_reordered = json!({
        "record": {
            "id": "trib_adj_diag_reord",
            "reserve_share": 0.0,
            "nodes": [
                {
                    "unlock": 1,
                    "polarity": "+",
                    "rule": { "type": "mod", "key": "art_speed_pct", "value": 0.0 }
                },
                {
                    "unlock": 1,
                    "polarity": "+",
                    "rule": { "type": "adj_mod", "tag": "talisman", "key": "damage_pct", "value": 30.0 }
                },
                {
                    "unlock": 1,
                    "polarity": "+",
                    "rule": {
                        "type": "gate",
                        "cond": { "read": "own.hp_share", "op": "<=", "value": 1.0 }
                    }
                }
            ],
            "links": [
                { "kind": "adj", "unlock": 1, "a": 1, "b": 2 }
            ]
        },
        "level": 1,
        "slots": 4,
        "eff": 0.0,
        "s": 1.0,
        "share": 1.0,
        "laid": true,
        "placement": ["tal_spark", "sword_main", "pb_trib"]
    });

    // Player base: slot 0 = regular sword art, slot 1 = non-free-slot talisman with 1 stock,
    // slot 2 = free-slot talisman sharing template; armed Phù Bảo with 1 total run charge.
    let player_base = Profile {
        id: "trib_diag_player".to_owned(),
        realm: 0,
        n_body: 8.0,
        n_qi: 8.0,
        m: 12.0,
        arts: vec![
            mk_art(&e.k, "sword_main", 1.2, 1.5, &["sword"]),
            mk_talisman_art(&e.k, "tal_spark", "tpl_spark", 1, false, 2.5, 0.5),
            mk_talisman_art(&e.k, "tal_free", "tpl_free", 1, true, 0.5, 5.0),
        ],
        phu_bao: PhuBaoDef {
            present: true,
            id: "pb_trib".to_owned(),
            id_hash: fnv1a_64_nz("pb_trib"),
            armed: true,
            uses_per_fight: 1,
            ready_cd_ms: 500,
            windup_ms: 0,
            c_pb: 1.5,
            m_pb: 10.0,
            neg_dmg_mult: 1.0,
            qi_share: 0.0,
            parts: vec![PhuBaoPart {
                element: 1,
                dtype: e.k.dt_phys,
                share: 1.0,
            }],
            tags: vec![e.k.intern_tag("fire")],
            ..PhuBaoDef::default()
        },
        ..Profile::default()
    };

    // Wave 1 boss lives long enough (>1s) for both `tal_spark` (cd 0.5s) and `pb_trib` (500ms)
    // to fire and exhaust their 1 stock / 1 charge, then dies to player.
    let wave1_boss = TribulationBossWave {
        boss_id: "w1_boss".to_owned(),
        profile: Profile {
            id: "w1_boss".to_owned(),
            realm: 0,
            n_body: 1.6,
            n_qi: 1.0,
            m: 0.5,
            ..Profile::default()
        },
    };
    let wave2_boss = TribulationBossWave {
        boss_id: "w2_boss".to_owned(),
        profile: Profile {
            id: "w2_boss".to_owned(),
            realm: 0,
            n_body: 0.4,
            n_qi: 0.4,
            m: 0.5,
            ..Profile::default()
        },
    };

    let mut stock = OrdMap::new();
    stock.insert("tal_spark".to_owned(), 1);
    stock.insert("tal_free".to_owned(), 1);
    let params = TribulationRunParams {
        world_seed: 13,
        tribulation_id: 77,
        pb_armed: true,
        pb_uses_per_wave: 1,
        run_pb_charges: 1,
        stock,
        ..TribulationRunParams::default()
    };

    let mut observed: Vec<(usize, f64, usize, bool, usize)> = Vec::new();
    let res = run_tribulation_arc_with_diagram(
        &player_base,
        &[wave1_boss, wave2_boss],
        &params,
        &k_arc,
        |wave_prof, wave_k| {
            apply_diagram_payload_to_profile(&e.k, &e.lib, wave_prof, &diag_pay_reordered)
                .expect("apply wave diagram");
            let sword_mult = wave_prof
                .arts
                .iter()
                .find(|a| a.base.id == "sword_main")
                .map_or(0.0, |a| a.base.m_mult);
            let tal_wave_slot = wave_prof
                .arts
                .iter()
                .position(|a| a.base.id == "tal_spark")
                .unwrap_or(99);
            observed.push((
                wave_k,
                sword_mult,
                wave_prof.phu_bao.gate_conds.len(),
                wave_prof.has_phu_bao_conds,
                tal_wave_slot,
            ));
        },
    );

    assert!(res.survived && res.waves_cleared == 2);
    assert_eq!(observed.len(), 2);

    // Wave 1: tal_spark (stock=1) moved to wave slot 0 (reordered from orig slot 1),
    // sword_main got +30% adj_mod (m_mult == 1.30), and Phù Bảo got its gate_cond.
    assert_eq!(observed[0].0, 1);
    assert!((observed[0].1 - 1.30).abs() < 1e-9, "wave 1 adj_mod active");
    assert_eq!(observed[0].2, 1, "wave 1 pb gate_cond populated");
    assert!(observed[0].3, "wave 1 has_phu_bao_conds true");
    assert_eq!(
        observed[0].4, 0,
        "wave 1 diagram reordered tal_spark to slot 0"
    );
    assert_eq!(res.waves[0].pb_fired, 1, "wave 1 exhausted pb charge");

    // Wave 2: tal_spark stock == 0 & pb uses == 0 -> phantom +30% adj_mod REMOVED (m_mult == 1.0)
    // and stale phu_bao.gate_conds / has_phu_bao_conds CLEARED.
    assert_eq!(observed[1].0, 2);
    assert!(
        (observed[1].1 - 1.0).abs() < 1e-9,
        "wave 2 must not carry phantom adj_mod (got {})",
        observed[1].1
    );
    assert_eq!(observed[1].2, 0, "wave 2 pb gate_conds cleared");
    assert!(!observed[1].3, "wave 2 has_phu_bao_conds cleared");

    // Talisman fire attribution: `tal_spark` (orig slot 1, free_slot=false) must have fired == 1
    // with NO duplicate entry created for wave slot 0!
    let spark_entries: Vec<_> = res
        .slotted_talisman_usages
        .iter()
        .filter(|u| u.art_id == "tal_spark")
        .collect();
    assert_eq!(spark_entries.len(), 1, "no duplicate talisman usage row");
    assert_eq!(
        spark_entries[0].slot, 1,
        "attributed to original canonical slot 1"
    );
    assert!(!spark_entries[0].free_slot);
    assert_eq!(spark_entries[0].fired, 1);
    assert_eq!(res.remaining_stock.get("tal_spark").copied(), Some(0));
}

/// RC16-2B-P2-01: Omitting `wave_raw_m_eff` applies sanctuary attenuation and floor in the
/// physical `m_eff` domain (fixing +50% over-scaling at 1.80 and floor violation at 0.80).
#[test]
fn p2_01_sanctuary_fallback_physical_m_eff_scaling() {
    let e = env().expect("env");
    let player = Profile {
        id: "p_sanc".to_owned(),
        realm: 4,
        n_body: 20.0,
        n_qi: 20.0,
        m: 30.0,
        ..Profile::default()
    };

    // Case 1: Wave 2 raw_m_eff = 1.80, mult = 3.0, floor = 0.5 -> oracle 0.60 (NOT 0.90!) on realm 4.
    let w_hi = TribulationBossWave {
        boss_id: "hi".to_owned(),
        profile: Profile {
            id: "hi".to_owned(),
            realm: 4,
            n_body: 1.80,
            n_qi: 1.80,
            ..Profile::default()
        },
    };
    let res_hi = run_tribulation(
        &player,
        &[w_hi],
        &TribulationRunParams {
            sanctuary_prep_mult: 3.0,
            sanctuary_m_eff_floor: 0.5,
            ..TribulationRunParams::default()
        },
        &e.k,
    );
    let unit_hp_r4 = e.k.health_units * e.k.u[4] * e.k.health_mult * e.k.realm_def[4];
    let unit_qi_r4 = e.k.qi_units * e.k.u[4];
    assert!(
        (res_hi.waves[0].result.b_end.hp_max - unit_hp_r4 * 0.60).abs() < 1e-6,
        "expected 0.60 m_eff HP, got {}",
        res_hi.waves[0].result.b_end.hp_max / unit_hp_r4
    );
    assert!(
        (res_hi.waves[0].result.b_end.qi_base - unit_qi_r4 * 0.60).abs() < 1e-6,
        "expected 0.60 m_eff Qi"
    );

    // Case 2: raw_m_eff = 0.80, mult = 2.0, floor = 0.5 -> oracle 0.50 (NOT 0.40 < floor!).
    let w_lo = TribulationBossWave {
        boss_id: "lo".to_owned(),
        profile: Profile {
            id: "lo".to_owned(),
            realm: 0,
            n_body: 0.80,
            n_qi: 0.80,
            ..Profile::default()
        },
    };
    let res_lo = run_tribulation(
        &player,
        &[w_lo],
        &TribulationRunParams {
            sanctuary_prep_mult: 2.0,
            sanctuary_m_eff_floor: 0.5,
            ..TribulationRunParams::default()
        },
        &e.k,
    );
    let unit_hp_r0 = e.k.health_units * e.k.u[0] * e.k.health_mult * e.k.realm_def[0];
    assert!(
        (res_lo.waves[0].result.b_end.hp_max - unit_hp_r0 * 0.50).abs() < 1e-6,
        "expected 0.50 floor m_eff HP, got {}",
        res_lo.waves[0].result.b_end.hp_max / unit_hp_r0
    );
}

/// RC16-2B-P2-02 & RC16-2B-P3-04: `Pool::TamMa` guards `qi_max <= 0.0` against NaN poisoning,
/// and `FoeCostExtra` floors `(1.0 + d_cu)` at `0.01`.
#[test]
fn p2_02_and_p3_04_tamma_zero_qi_max_and_foe_cost_extra_floor() {
    let e = env().expect("env");
    let p_zero_qi = Profile {
        id: "tamma_zero".to_owned(),
        n_qi: 0.0,
        tam_ma: 10.0,
        ..Profile::default()
    };
    let mut f = Fight::new(e.k.clone());
    f.init(&p_zero_qi, &Profile::default(), 1, &FightOptions::default());

    let mut zero_cost_tm = mk_art(&e.k, "tm0", 1.0, 2.0, &[]);
    zero_cost_tm.base.pool = Pool::TamMa;
    zero_cost_tm.base.cost = 0.0;
    let (ok0, reason0) = f.pay(0, &zero_cost_tm, false);
    assert!(ok0 && reason0.is_empty());
    assert!(f.side(0).tam_ma.is_finite() && (f.side(0).tam_ma - 10.0).abs() < 1e-12);

    // Positive cost with `qi_max <= 0.0` (qi_base > 0 while negative QiMax buff zeroes qi_max)
    // must refuse with `pool_empty` instead of dividing by zero / poisoning tam_ma.
    let p_pos_qi = Profile {
        id: "tamma_neg_qm".to_owned(),
        n_qi: 1.0,
        tam_ma: 10.0,
        ..Profile::default()
    };
    f.init(&p_pos_qi, &Profile::default(), 2, &FightOptions::default());
    let qi_el = (0..e.k.el_names.len())
        .find(|&el| e.k.buff_tab[el][sim_combat::types::BKey::QiMax as usize] > 0.0)
        .unwrap_or(0);
    let q_per = e.k.buff_tab[qi_el][sim_combat::types::BKey::QiMax as usize];
    if q_per > 0.0 {
        f.sides[0].buffs.push(StackBatch {
            id: 99,
            el: qi_el,
            n: 1000.0,
            until: 10_000,
            src_idx: 0,
            length: 10_000,
            power: -10.0,
            mark: TAG_NONE,
            last_grow_ms: 0,
            fading: false,
        });
        f.sides[0].bc_ok = false;
        assert!(f.qi_max(0) <= 0.0);
        let mut pos_cost_tm = mk_art(&e.k, "tm1", 1.0, 2.0, &[]);
        pos_cost_tm.base.pool = Pool::TamMa;
        pos_cost_tm.base.cost = 0.1;
        let (ok1, reason1) = f.pay(0, &pos_cost_tm, false);
        assert!(!ok1 && reason1 == "pool_empty");
        assert!(f.side(0).tam_ma.is_finite() && (f.side(0).tam_ma - 10.0).abs() < 1e-12);
    }

    // P3-04: FoeCostExtra with negative ice debuff power pushing d_cu <= -1.0 stays finite.
    let mut foe = Profile {
        id: "foe_listener".to_owned(),
        effects: vec![EffectDef {
            id: "fce".to_owned(),
            id_hash: fnv1a_64_nz("fce"),
            on: EventId::FoeCostExtra,
            eff_state_idx: 0,
            actions: vec![ActionDef {
                verb: VerbId::GainQi,
                of_amount: true,
                share: 1.0,
                ..ActionDef::default()
            }],
            ..EffectDef::default()
        }],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(&e.k, &mut foe);
    let mut f2 = Fight::new(e.k.clone());
    f2.init(&Profile::default(), &foe, 2, &FightOptions::default());
    f2.sides[1].qi = 1.0;
    let ice_el = e.k.el_ice as usize;
    f2.sides[0].debuffs.push(StackBatch {
        id: 1,
        el: ice_el,
        n: 10.0,
        until: 10_000,
        src_idx: 1,
        length: 10_000,
        power: 1.0,
        mark: TAG_NONE,
        last_grow_ms: 0,
        fading: false,
    });
    // Add a synthetic negative-power batch that cancels 1.0 + d_cu to <= 0.0 without zeroing `ice`.
    let other_el = (0..e.k.el_names.len())
        .find(|&el| {
            el != ice_el && e.k.debuff_tab[el][sim_combat::types::DKey::CostUp as usize] > 0.0
        })
        .unwrap_or(ice_el);
    if other_el != ice_el {
        f2.sides[0].debuffs.push(StackBatch {
            id: 2,
            el: other_el,
            n: 1000.0,
            until: 10_000,
            src_idx: 1,
            length: 10_000,
            power: -10.0,
            mark: TAG_NONE,
            last_grow_ms: 0,
            fading: false,
        });
    }
    let mut qi_art = mk_art(&e.k, "q1", 1.0, 2.0, &[]);
    qi_art.base.cost = 0.05;
    let (paid, _) = f2.pay(0, &qi_art, false);
    assert!(paid);
    assert!(f2.side(1).qi.is_finite());
}

/// RC16-2B-P2-03: `fire_paid_art` keeps `cur_ev.hp_paid_share` finite (`0.0`) when `hp_max == 0.0`.
#[test]
fn p2_03_fire_paid_art_zero_hp_max_hp_paid_share_finite() {
    let e = env().expect("env");
    let mut pa = Profile {
        id: "zero_hp_caster".to_owned(),
        n_body: 0.0,
        arts: vec![mk_art(&e.k, "strike", 1.0, 1.0, &["sword"])],
        effects: vec![EffectDef {
            id: "on_fire".to_owned(),
            id_hash: fnv1a_64_nz("on_fire"),
            on: EventId::ArtFired,
            eff_state_idx: 0,
            ..EffectDef::default()
        }],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(&e.k, &mut pa);
    let mut f = Fight::new(e.k.clone());
    f.init(&pa, &Profile::default(), 5, &FightOptions::default());
    assert_eq!(f.side(0).hp_max, 0.0);
    f.t = 500;
    f.sides[0].ready[0] = 500;
    f.act(0);
    assert!(f.side(0).cur_ev.hp_paid_share.is_finite());
    assert_eq!(f.side(0).cur_ev.hp_paid_share, 0.0);
}

/// RC16-2B-P3-01: `Fight::soul_hit` returns `0.0` (not `soul_cap`) when defender `divine_sense` is `NaN`.
#[test]
fn p3_01_soul_hit_nan_defender_divine_sense_returns_zero() {
    let e = env().expect("env");
    let mut soul_art = mk_art(&e.k, "soul_pierce", 0.0, 2.0, &[]);
    soul_art.base.soul_pct = 0.25;
    soul_art.base.dtype = e.k.dt_soul;
    rebuild_art_ctx(&mut soul_art, &e.k);

    let att = Profile {
        divine_sense: 2.0,
        ..Profile::default()
    };
    let nan_def = Profile {
        divine_sense: f64::NAN,
        ..Profile::default()
    };
    let neg_inf_def = Profile {
        divine_sense: f64::NEG_INFINITY,
        ..Profile::default()
    };
    let zero_def = Profile {
        divine_sense: 0.0,
        ..Profile::default()
    };

    let mut f = Fight::new(e.k.clone());
    f.init(&att, &nan_def, 1, &FightOptions::default());
    assert_eq!(f.soul_hit(0, 1, &soul_art), 0.0);

    f.init(&att, &neg_inf_def, 2, &FightOptions::default());
    assert_eq!(f.soul_hit(0, 1, &soul_art), 0.0);

    // Valid ds_def == 0.0 still awards soul_cap.
    f.init(&att, &zero_def, 3, &FightOptions::default());
    let dealt = f.soul_hit(0, 1, &soul_art);
    assert!((dealt - e.k.soul_cap * f.side(1).hp_max).abs() < 1e-6);
}

/// RC16-2B-P3-02: Direct Rust API guards prevent hangs on `pulse_ms <= 0`, NaN immortality on
/// `start_health_share`/`start_qi_share`, and div-by-zero in `layers_m` when `m_of(&base, -1) == 0.0`.
#[test]
fn p3_02_direct_api_pulse_ms_start_shares_and_zero_layers_denom() {
    let e = env().expect("env");
    for bad_pulse in [0_i64, -500] {
        let mut k_bad = e.k.clone();
        k_bad.pulse_ms = bad_pulse;
        k_bad.time_limit_ms = 200;
        let res = run_fight(
            &Profile::default(),
            &Profile::default(),
            &k_bad,
            1,
            &FightOptions::default(),
        );
        assert!(res.a_end.hp.is_finite() && res.t_ms <= 200);
    }

    let opt_nan = FightOptions {
        setup: Setup {
            start_health_share: f64::NAN,
            start_qi_share: f64::NEG_INFINITY,
            ..Setup::default()
        },
        ..FightOptions::default()
    };
    let mut f = Fight::new(e.k.clone());
    f.init(&Profile::default(), &Profile::default(), 2, &opt_nan);
    assert!(f.side(0).hp.is_finite() && (f.side(0).hp - f.side(0).hp_max).abs() < 1e-9);
    assert!(f.side(0).qi.is_finite() && f.side(0).qi > 0.0);

    let mut zero_layer_prof = Profile {
        has_layers: true,
        layers: [-100.0, 0.0, 0.0, 0.0, 0.0],
        m: 2.5,
        effects: vec![EffectDef {
            id: "l1_mod".to_owned(),
            id_hash: fnv1a_64_nz("l1_mod"),
            on: EventId::Always,
            eff_state_idx: 0,
            actions: vec![ActionDef {
                verb: VerbId::Mod,
                mod_entries: vec![ModKV {
                    key: ModKeyId::L1,
                    val: 10.0,
                }],
                ..ActionDef::default()
            }],
            ..EffectDef::default()
        }],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(&e.k, &mut zero_layer_prof);
    f.init(
        &zero_layer_prof,
        &Profile::default(),
        3,
        &FightOptions::default(),
    );
    let lm = f.layers_m(0, None, None);
    assert!(lm.is_finite() && lm == 0.0);
}

/// RC16-2B-P3-03: `compile_raw_effect` and raw status unpacking reject unknown schema keys
/// matching oracle `build_compiler.hpp:751-764, 1566-1577`, while full live data loads cleanly.
#[test]
fn p3_03_unknown_key_rejection_in_raw_effect_and_status() {
    let e = env().expect("env");

    // Unknown effect field rejected with exact oracle error format.
    let bad_eff = json!({
        "id": "typo_eff",
        "on": "art_fired",
        "conds": [],
        "do": []
    });
    let err_eff = compile_raw_effect(&e.k, &e.lib.event_alias, &bad_eff, None)
        .expect_err("unknown effect key must fail");
    assert!(
        err_eff.contains("unknown Effect field conds"),
        "unexpected error: {err_eff}"
    );

    // `fixed` is rejected when allow_fixed == false (`bool_mod_pos_out == None`), allowed when Some.
    let fixed_eff = json!({
        "id": "fixed_eff",
        "on": "always",
        "fixed": true,
        "do": []
    });
    assert!(compile_raw_effect(&e.k, &e.lib.event_alias, &fixed_eff, None).is_err());
    let mut bpos = Vec::new();
    let (_, is_fixed) = compile_raw_effect(&e.k, &e.lib.event_alias, &fixed_eff, Some(&mut bpos))
        .expect("fixed allowed for library records");
    assert!(is_fixed);

    // Unknown status field rejected in unpack_raw_status_spec, compile_build_json, compile_sim_build_json.
    let bad_st = json!({ "id": "slowed", "stacks": 1, "duration": 5.0 });
    let err_st = unpack_raw_status_spec(&e.k, &bad_st).expect_err("unknown status key must fail");
    assert!(
        err_st.contains("unknown status field duration"),
        "unexpected error: {err_st}"
    );

    let bad_build = json!({
        "name": "bad_st_build",
        "realm": 0,
        "layers": [0, 0, 0, 0, 0],
        "arts": [{
            "id": "a1",
            "c_art": 1.0,
            "cooldown": 2.0,
            "element": "fire",
            "kind": "phys",
            "statuses": [{ "id": "slowed", "stacks": 1, "duration": 4.0 }]
        }]
    });
    assert!(compile_build_json(&e.k, &e.lib, &bad_build).is_err());

    let bad_sim = json!({
        "name": "bad_sim",
        "realm": 0,
        "arts": [{
            "id": "a1",
            "c": 1.0,
            "cd": 2.0,
            "element": "fire",
            "kind": "phys",
            "statuses": [{ "id": "slowed", "stacks": 1, "duration": 4.0 }]
        }]
    });
    assert!(compile_sim_build_json(&e.k, &bad_sim).is_err());
}

/// RC16-2B-P3-05: `apply_status` fails closed (`false`) when chance or resist produces `NaN`.
#[test]
fn p3_05_apply_status_nan_chance_or_resist_fails_closed() {
    let e = env().expect("env");
    let mut f = Fight::new(e.k.clone());
    f.init(
        &Profile::default(),
        &Profile::default(),
        42,
        &FightOptions::default(),
    );

    let nan_spec = StatusSpec {
        sid: e.k.sid_slowed,
        stacks: 1.0,
        chance: f64::NAN,
        dur: 5.0,
        dur_mode: 1,
        ..StatusSpec::default()
    };
    assert!(!f.apply_status(0, 1, &nan_spec, false));
    assert!(!f.side(1).sts[e.k.sid_slowed as usize].present);

    // NaN from StatusResist mod also fails closed even with valid chance.
    let mut nan_res_target = Profile {
        effects: vec![EffectDef {
            id: "nan_res".to_owned(),
            id_hash: fnv1a_64_nz("nan_res"),
            on: EventId::Always,
            eff_state_idx: 0,
            actions: vec![ActionDef {
                verb: VerbId::Mod,
                mod_entries: vec![ModKV {
                    key: ModKeyId::StatusResist,
                    val: f64::NAN,
                }],
                ..ActionDef::default()
            }],
            ..EffectDef::default()
        }],
        n_unique_eids: 1,
        ..Profile::default()
    };
    index_effects(&e.k, &mut nan_res_target);
    f.init(
        &Profile::default(),
        &nan_res_target,
        43,
        &FightOptions::default(),
    );
    let valid_spec = StatusSpec {
        sid: e.k.sid_slowed,
        stacks: 1.0,
        chance: 1.0,
        dur: 5.0,
        dur_mode: 1,
        ..StatusSpec::default()
    };
    assert!(!f.apply_status(0, 1, &valid_spec, false));
}

/// RC16-2B-P3-06: Positive-divisor validation symmetry across `compile_build_json`,
/// `unpack_constants_json`, and `compile_library` (`load_library_constants`).
#[test]
fn p3_06_compiler_positive_divisor_validation_symmetry() {
    let e = env().expect("env");

    // 1. compile_build_json rejects non-positive n_body / n_qi.
    for field in ["n_body", "n_qi"] {
        for bad in [0.0, -1.5] {
            let b = json!({
                "name": "bad_pool",
                "realm": 0,
                "layers": [0, 0, 0, 0, 0],
                "arts": [],
                field: bad
            });
            assert!(
                compile_build_json(&e.k, &e.lib, &b).is_err(),
                "compile_build_json must reject {field}={bad}"
            );
        }
    }

    // 2. unpack_constants_json rejects non-positive health_units / health_mult / qi_units.
    let valid_k = valid_packed_constants(&e.gd);
    assert!(unpack_constants_json(&valid_k).is_ok());
    for field in ["health_units", "health_mult", "qi_units"] {
        for bad in [0.0, -1.0] {
            let mut mutated = valid_k.clone();
            mutated[field] = json!(bad);
            assert!(
                unpack_constants_json(&mutated).is_err(),
                "unpack_constants_json must reject {field}={bad}"
            );
        }
    }

    // 3. compile_library rejects non-positive w_ref / drain_44 / cost_scale / ward_slot_sense_step.
    for field in ["w_ref", "drain_44", "cost_scale", "ward_slot_sense_step"] {
        for bad in [0.0, -0.5] {
            let mut gd = e.gd.clone();
            gd.combat_library_meta
                .constants
                .insert(field.to_owned(), DataVal::Float(bad));
            let mut k = constants_from_game_data(&gd).expect("constants");
            assert!(
                compile_library(&mut k, &gd).is_err(),
                "compile_library must reject {field}={bad}"
            );
        }
    }
}
