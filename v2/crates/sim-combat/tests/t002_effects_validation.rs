//! `T-002` CI validation & behavioral regression suite:
//! - Strict full-catalog validation across all 6,051 `assets/data/combat_effects.json` entries
//!   (zero unknown payload keys, zero silent zero-ops, zero out-of-range share modifiers,
//!   zero unfiltered `on: always` `shield_no_wear`, zero non-canonical `limit` keys).
//! - Negative compiler guards in `raw_expr::compile_raw_action`.
//! - Behavioral verification of `ModKeyId::ShieldDecayRate`, filtered `Diamond Body` Burn-only
//!   `ShieldNoWear`, and `EventId::Kill` emission on defeat (`Insatiable Appetite` &
//!   `Unstoppable Carnage`).

use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{Value, json};
use sim_combat::compiler::raw_expr::{compile_raw_action, compile_raw_effect, compile_raw_state};
use sim_combat::compiler::{LibraryData, compile_library, constants_from_game_data};
use sim_combat::defence::{DefendCall, defend};
use sim_combat::effects::run as run_effect_actions;
use sim_combat::engine::Fight;
use sim_combat::engine::hit::HitSpec;
use sim_combat::types::{
    ActionDef, ArtDef, Constants, Context, CtxKind, EffectDef, EventId, FightOptions, HitKind,
    ModKeyId, Profile, ShieldDef, StatusSpec, TalShieldState, VerbId, fnv1a_64_nz, index_effects,
    rebuild_art_ctx,
};
use sim_data::{AssetSource, FsAssetSource, GameData};

struct Env {
    k: Constants,
    lib: LibraryData,
    raw_effects_json: Value,
}

fn env() -> Result<&'static Env, String> {
    static ENV: OnceLock<Result<Env, String>> = OnceLock::new();
    ENV.get_or_init(|| {
        let assets = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        let src = FsAssetSource::new(assets, None);
        let raw_bytes = src
            .read_bytes("combat_effects.json")
            .map_err(|e| format!("read combat_effects.json: {e}"))?;
        let raw_effects_json: Value = serde_json::from_slice(&raw_bytes)
            .map_err(|e| format!("parse combat_effects.json: {e}"))?;
        let gd = GameData::load(&src).map_err(|e| format!("{e}"))?;
        let mut k = constants_from_game_data(&gd)?;
        let lib = compile_library(&mut k, &gd)?;
        Ok(Env {
            k,
            lib,
            raw_effects_json,
        })
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn check_compiled_action_non_zero(eid: &str, rid: &str, act: &ActionDef, errs: &mut Vec<String>) {
    match act.verb {
        VerbId::FreeHit if act.c <= 0.0 => {
            errs.push(format!("{eid} ({rid}): zero-op free_hit (c={})", act.c));
        }
        VerbId::Heal if act.share == 0.0 => {
            errs.push(format!("{eid} ({rid}): zero-op heal (share=0)"));
        }
        VerbId::GainQi if act.share == 0.0 => {
            errs.push(format!("{eid} ({rid}): zero-op gain_qi (share=0)"));
        }
        VerbId::Shield if !act.has_refill && act.body == 0.0 => {
            errs.push(format!("{eid} ({rid}): zero-op shield (body=0, no refill)"));
        }
        VerbId::BurnQi if act.share == 0.0 => {
            errs.push(format!("{eid} ({rid}): zero-op burn_qi (share=0)"));
        }
        VerbId::BurnLife if act.share == 0.0 && act.n == 0.0 => {
            errs.push(format!(
                "{eid} ({rid}): zero-op burn_life (share=0, years=0)"
            ));
        }
        VerbId::PayHp if act.share <= 0.0 || act.share > 1.0 => {
            errs.push(format!(
                "{eid} ({rid}): invalid pay_hp share ({})",
                act.share
            ));
        }
        VerbId::ReturnDamage if act.share == 0.0 => {
            errs.push(format!("{eid} ({rid}): zero-op return_damage (share=0)"));
        }
        VerbId::StopClock if act.dur <= 0.0 => {
            errs.push(format!(
                "{eid} ({rid}): zero-op stop_clock (seconds={})",
                act.dur
            ));
        }
        VerbId::SelfHit if act.c <= 0.0 => {
            errs.push(format!("{eid} ({rid}): zero-op self_hit (c={})", act.c));
        }
        VerbId::Timer if act.by == 0.0 => {
            errs.push(format!("{eid} ({rid}): zero-op timer (by=0)"));
        }
        VerbId::Mod => {
            for kv in &act.mod_entries {
                if kv.key == ModKeyId::DmgMore && kv.val.abs() > 1.0 {
                    errs.push(format!(
                        "{eid} ({rid}): dmg_more out of [-1.0, 1.0] (got {})",
                        kv.val
                    ));
                }
                if kv.key == ModKeyId::StackMore && !(-1.0..=2.0).contains(&kv.val) {
                    errs.push(format!(
                        "{eid} ({rid}): stack_more out of [-1.0, 2.0] (got {})",
                        kv.val
                    ));
                }
            }
        }
        _ => {}
    }
    for sub in &act.then_actions {
        check_compiled_action_non_zero(eid, rid, sub, errs);
    }
    for sub in &act.otherwise_actions {
        check_compiled_action_non_zero(eid, rid, sub, errs);
    }
}

#[test]
fn t002_all_6051_combat_effects_strict_ci_validation() -> Result<(), String> {
    let e = env()?;
    let effects_obj = e
        .raw_effects_json
        .get("effects")
        .and_then(Value::as_object)
        .ok_or_else(|| "missing top-level effects object".to_owned())?;
    assert_eq!(
        effects_obj.len(),
        6051,
        "expected full 6,051 combat_effects.json catalog"
    );

    let mut errs = Vec::new();
    let mut shield_no_wear_count = 0usize;
    let mut shield_decay_rate_count = 0usize;
    let mut burn_life_effects = Vec::new();
    let mut pay_hp_count = 0usize;

    const ALLOWED_BURN_LIFE: &[&str] = &[
        "Burning Lifespan",
        "Debt Never Paid",
        "Spend a Year",
        "Blood Sacrifice",
        "The Price Is Paid Later",
    ];
    const ALLOWED_RETURN_DAMAGE_EVENTS: &[EventId] = &[
        EventId::WasHit,
        EventId::Blocked,
        EventId::WardAbsorbed,
        EventId::TickTaken,
        EventId::SoulTaken,
        EventId::HitLanded,
        EventId::TickDealt,
        EventId::ShieldBroken,
        EventId::HitStopped,
    ];

    for (eid, eff) in effects_obj {
        let Some(records) = eff.get("records").and_then(Value::as_array) else {
            continue;
        };
        for rec in records {
            let rid = rec.get("id").and_then(Value::as_str).unwrap_or("?");
            if let Some(lim) = rec.get("limit").and_then(Value::as_object) {
                for lk in lim.keys() {
                    if !matches!(
                        lk.as_str(),
                        "per_fight" | "per_pulse" | "cooldown" | "per_firing" | "scale_per_pulse"
                    ) {
                        errs.push(format!("{eid} ({rid}): unknown limit key '{lk}'"));
                    }
                }
            }
            let mut bpos = Vec::new();
            match compile_raw_effect(&e.k, &e.lib.event_alias, rec, Some(&mut bpos)) {
                Ok((def, _)) => {
                    for act in &def.actions {
                        check_compiled_action_non_zero(eid, rid, act, &mut errs);
                        if act.verb == VerbId::BurnLife {
                            burn_life_effects.push(eid.as_str());
                            if !ALLOWED_BURN_LIFE.contains(&eid.as_str()) {
                                errs.push(format!(
                                    "{eid} ({rid}): burn_life only allowed on true lifespan-burn effects; use pay_hp for in-fight HP costs"
                                ));
                            }
                        }
                        if act.verb == VerbId::PayHp {
                            pay_hp_count += 1;
                        }
                        if act.verb == VerbId::ReturnDamage
                            && !ALLOWED_RETURN_DAMAGE_EVENTS.contains(&def.on)
                        {
                            errs.push(format!(
                                "{eid} ({rid}): return_damage on non-damage event {:?}",
                                def.on
                            ));
                        }
                        if act.verb == VerbId::Mod {
                            for kv in &act.mod_entries {
                                if kv.key == ModKeyId::ShieldNoWear && kv.val > 0.0 {
                                    shield_no_wear_count += 1;
                                    let has_filt =
                                        act.mod_filt.as_deref().is_some_and(|fl| fl.has_any)
                                            || def.filter.as_deref().is_some_and(|fl| fl.has_any);
                                    if def.on == EventId::Always && !has_filt {
                                        errs.push(format!(
                                            "{eid} ({rid}): unfiltered on:always shield_no_wear"
                                        ));
                                    }
                                }
                                if kv.key == ModKeyId::ShieldDecayRate {
                                    shield_decay_rate_count += 1;
                                }
                            }
                        }
                    }
                }
                Err(msg) => errs.push(format!("{eid} ({rid}): {msg}")),
            }
        }
    }

    assert!(
        errs.is_empty(),
        "combat_effects.json CI validation failed ({} errors):\n{}",
        errs.len(),
        errs.iter().take(25).cloned().collect::<Vec<_>>().join("\n")
    );
    assert_eq!(
        shield_no_wear_count, 1,
        "only filtered Diamond Body Burn immunity should retain shield_no_wear"
    );
    assert_eq!(
        shield_decay_rate_count, 9,
        "all 9 permanent shield-wear effects should use shield_decay_rate"
    );
    assert_eq!(
        burn_life_effects.len(),
        6,
        "only the 5 true lifespan-burn effects (6 records) may use burn_life"
    );
    assert_eq!(
        pay_hp_count, 11,
        "all 11 in-fight HP-cost effects must compile as pay_hp"
    );

    // Verify restored MoveOwnDebuffs caps.
    for (name, expected_n) in [
        ("Ten Thousand Ills Returned", 2.0),
        ("Transfer the Affliction", 1.0),
    ] {
        let recs = effects_obj[name]["records"]
            .as_array()
            .ok_or_else(|| format!("{name} missing records"))?;
        let mut found_n = None;
        for rec in recs {
            let mut bpos = Vec::new();
            let (def, _) = compile_raw_effect(&e.k, &e.lib.event_alias, rec, Some(&mut bpos))?;
            if let Some(a) = def
                .actions
                .iter()
                .find(|a| a.verb == VerbId::MoveOwnDebuffs)
            {
                found_n = Some(a.n);
                break;
            }
        }
        assert_eq!(found_n, Some(expected_n), "{name}: move_own_debuffs n");
    }

    // Verify migrated cleanse count > 1 entries compile with exact `n > 1.0`.
    for (name, expected_n) in [
        ("Bitterness Ends, Sweetness Comes", 2.0),
        ("Refuse the Final Breath", 99.0),
        ("Undying Mortal Heart", 6.0),
    ] {
        let recs = effects_obj[name]["records"]
            .as_array()
            .ok_or_else(|| format!("{name} missing records"))?;
        let mut found_n = None;
        for rec in recs {
            let mut bpos = Vec::new();
            let (def, _) = compile_raw_effect(&e.k, &e.lib.event_alias, rec, Some(&mut bpos))?;
            if let Some(a) = def.actions.iter().find(|a| a.verb == VerbId::Cleanse) {
                found_n = Some(a.n);
                break;
            }
        }
        let got_n = found_n.ok_or_else(|| format!("{name} missing cleanse action"))?;
        assert!(
            (got_n - expected_n).abs() < 1e-9,
            "{name}: expected cleanse n={expected_n}, got {got_n}"
        );
    }

    Ok(())
}

#[test]
fn t002_raw_expr_rejects_unknown_keys_bad_shares_and_unfiltered_shield_no_wear()
-> Result<(), String> {
    let e = env()?;

    for bad in [
        json!({"free_hit": {"c_trig": 0.5}}),
        json!({"shield": {"share": 0.1, "for": 5}}),
        json!({"cleanse": {"count": 2}}),
        json!({"status": {"id": "veiled", "target": "own", "for": 3}}),
        json!({"heal": {"pct_max": 5}}),
        json!({"gain_qi": {"share_max": 0.05}}),
        json!({"refuse_down": {"heal_share": 0.2}}),
        json!({"mod": {"shield_floor": 20}}),
        json!({"mod": {"max_hit_hp_share": 25}}),
        json!({"mod": {"body_stops_chaos": 10}}),
        json!({"mod": {"body_stops_soul": 20}}),
        json!({"mod": {"cleanse_resist": 50}}),
        json!({"mod": {"next_art_cost": -35}}),
        json!({"mod": {"shield_decay_rate": -1.5}}),
        json!({"mod": {"shield_no_wear": 1}}),
        json!({"pay_hp": {"share": 0.0}}),
        json!({"pay_hp": {"share": 1.5, "of": "cur"}}),
        json!({"pay_hp": {"share": 0.05, "of": "qi"}}),
        json!({"move_own_debuffs": {"order": "oldest"}}),
        json!({"move_own_debuffs": {"count": 2}}),
    ] {
        assert!(
            compile_raw_action(&e.k, &bad, None).is_err(),
            "expected compile_raw_action to reject invalid action: {bad}"
        );
    }

    // Unknown limit keys must be rejected by compile_raw_effect.
    for bad_lim in [
        json!({"id": "bad_lim1", "on": "down", "limit": {"once": true}, "do": [{"refuse_down": {}}]}),
        json!({"id": "bad_lim2", "on": "hit_landed", "limit": {"every_n": 3}, "do": [{"free_hit": {"c": 0.4}}]}),
    ] {
        assert!(
            compile_raw_effect(&e.k, &e.lib.event_alias, &bad_lim, None).is_err(),
            "expected compile_raw_effect to reject unknown limit key: {bad_lim}"
        );
    }

    // compile_raw_state must reject out-of-range share mods and permanent shield_no_wear.
    for bad_st in [
        json!({"id": "bad_st1", "mods": {"shield_floor": 20}}),
        json!({"id": "bad_st2", "mods": {"shield_no_wear": 1}}),
    ] {
        assert!(
            compile_raw_state(&e.k, &bad_st).is_err(),
            "expected compile_raw_state to reject invalid state: {bad_st}"
        );
    }

    for good in [
        json!({"mod": {"shield_no_wear": 1, "dtype": "fire", "kind": "tick"}}),
        json!({"mod": {"shield_no_wear": 1, "for": 3.0}}),
        json!({"mod": {"shield_decay_rate": -0.2}}),
        json!({"mod": {"shield_floor": 0.2, "max_hit_hp_share": 0.25}}),
        json!({"mod": {"body_stops_chaos": 0.3, "body_stops_soul": 0.2}}),
        json!({"mod": {"next_art_cost": 0.65}}),
        json!({"pay_hp": {"share": 0.04, "of": "cur"}}),
        json!({"pay_hp": {"share": 0.02, "of": "max"}}),
        json!({"move_own_debuffs": {"n": 2, "pay_per_stack": 0.005}}),
        json!({"move_own_debuffs": {"n": "all", "pay_per_stack": 0.005}}),
    ] {
        compile_raw_action(&e.k, &good, None)
            .map_err(|err| format!("expected valid action {good} to compile, got: {err}"))?;
    }

    Ok(())
}

fn compile_named_effects(e: &Env, names: &[&str]) -> Result<Vec<EffectDef>, String> {
    let effects_obj = e
        .raw_effects_json
        .get("effects")
        .and_then(Value::as_object)
        .ok_or("missing effects")?;
    let mut out = Vec::new();
    for &name in names {
        let records = effects_obj[name]["records"]
            .as_array()
            .ok_or_else(|| format!("{name} missing records"))?;
        for rec in records {
            let mut bpos = Vec::new();
            let (def, _) = compile_raw_effect(&e.k, &e.lib.event_alias, rec, Some(&mut bpos))?;
            out.push(def);
        }
    }
    Ok(out)
}

fn base_profile(k: &Constants, mut effects: Vec<EffectDef>) -> Profile {
    for (i, ef) in effects.iter_mut().enumerate() {
        ef.eff_state_idx = i;
    }
    let n_unique_eids = effects.len();
    let mut p = Profile {
        realm: 1,
        m: 1.0,
        n_body: 2.0,
        n_qi: 2.0,
        body_shield: 0.5,
        effects,
        n_unique_eids,
        ..Profile::default()
    };
    index_effects(k, &mut p);
    p
}

#[test]
fn t002_shield_decay_rate_and_diamond_body_burn_only() -> Result<(), String> {
    let e = env()?;

    // 1. Tireless (`shield_decay_rate: -0.2`) reduces body shield wear by 20% (not immortal).
    let pa = base_profile(&e.k, Vec::new());
    let pb_base = base_profile(&e.k, Vec::new());
    let pb_tireless = base_profile(&e.k, compile_named_effects(e, &["Tireless"])?);

    let mut f_base = Fight::new(e.k.clone());
    f_base.init(&pa, &pb_base, 1, &FightOptions::default());
    let start_base = f_base.sides[1].body_bar;
    assert!(start_base > 100.0);
    let mut ctx1 = Context {
        dtype: e.k.dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    defend(
        &mut f_base,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 50.0,
            dtype: e.k.dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx1,
        None,
    );
    let wear_base = start_base - f_base.sides[1].body_bar;

    let mut f_tire = Fight::new(e.k.clone());
    f_tire.init(&pa, &pb_tireless, 1, &FightOptions::default());
    let start_tire = f_tire.sides[1].body_bar;
    let mut ctx2 = Context {
        dtype: e.k.dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    defend(
        &mut f_tire,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 50.0,
            dtype: e.k.dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx2,
        None,
    );
    let wear_tire = start_tire - f_tire.sides[1].body_bar;

    assert!(
        wear_tire > 0.0,
        "Tireless must still wear shields down, got wear={wear_tire}"
    );
    assert!(
        (wear_tire - wear_base * 0.8).abs() < 1e-6,
        "expected Tireless wear = 0.8 * base ({} vs {})",
        wear_tire,
        wear_base * 0.8
    );

    // 2. Diamond Body: Burn (fire tick) causes 0 shield wear; direct Fire art DOES wear shield.
    let pb_diamond = base_profile(&e.k, compile_named_effects(e, &["Diamond Body"])?);
    let mut f_dia = Fight::new(e.k.clone());
    f_dia.init(&pa, &pb_diamond, 1, &FightOptions::default());
    let bar0 = f_dia.sides[1].body_bar;
    let dt_fire =
        e.k.dt_names
            .iter()
            .position(|s| s == "fire")
            .ok_or("missing fire dtype")? as i32;

    let mut burn_ctx = Context {
        dtype: dt_fire,
        kind: CtxKind::Tick,
        ..Context::default()
    };
    defend(
        &mut f_dia,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 40.0,
            dtype: dt_fire,
            art: None,
            is_tick: true,
            is_companion: false,
        },
        &mut burn_ctx,
        None,
    );
    assert!(
        (f_dia.sides[1].body_bar - bar0).abs() < 1e-9,
        "Diamond Body should prevent Burn (fire tick) from wearing body shield"
    );

    let mut art_ctx = Context {
        dtype: dt_fire,
        kind: CtxKind::Art,
        ..Context::default()
    };
    defend(
        &mut f_dia,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 40.0,
            dtype: dt_fire,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut art_ctx,
        None,
    );
    assert!(
        f_dia.sides[1].body_bar < bar0 - 1.0,
        "Diamond Body must NOT block wear from direct Fire art hits"
    );

    Ok(())
}

#[test]
fn t002_event_kill_triggers_insatiable_appetite_and_unstoppable_carnage() -> Result<(), String> {
    let e = env()?;

    // Side 0 has both Insatiable Appetite and Unstoppable Carnage (`on: kill`).
    let pa = base_profile(
        &e.k,
        compile_named_effects(e, &["Insatiable Appetite", "Unstoppable Carnage"])?,
    );
    let pb = base_profile(&e.k, Vec::new());

    let mut f = Fight::new(e.k.clone());
    f.init(&pa, &pb, 1, &FightOptions::default());
    // Set Side 0 to 50% HP and 50% Qi, and knock Side 1 to 0 HP.
    let hp_max = f.sides[0].hp_max;
    let qi_max = f.qi_max(0);
    f.sides[0].hp = hp_max * 0.5;
    f.sides[0].qi = qi_max * 0.5;
    f.sides[1].hp = 0.0;

    f.defeat_check();

    assert!(f.sides[1].down, "Side 1 should be down");
    assert!(!f.sides[0].down, "Side 0 should survive");
    assert!(
        (f.sides[0].hp - hp_max * 0.58).abs() < 1e-5,
        "Insatiable Appetite should heal 8% max HP on kill (got {} vs {})",
        f.sides[0].hp,
        hp_max * 0.58
    );
    assert!(
        (f.sides[0].qi - qi_max * 0.60).abs() < 1e-5,
        "Insatiable Appetite should restore 10% max Qi on kill (got {} vs {})",
        f.sides[0].qi,
        qi_max * 0.60
    );
    let frenzy_h = fnv1a_64_nz("sat_luc_frenzy");
    let frenzy_val = f.sides[0]
        .extra_counters
        .iter()
        .find(|c| c.id_hash == frenzy_h)
        .map(|c| c.val)
        .unwrap_or(0.0);
    assert!(
        (frenzy_val - 1.0).abs() < 1e-9,
        "Unstoppable Carnage should set sat_luc_frenzy=1 on kill"
    );

    // Double KO must NOT revive Side 0 via EventId::Kill.
    let mut f_dko = Fight::new(e.k.clone());
    f_dko.init(&pa, &pb, 1, &FightOptions::default());
    f_dko.sides[0].hp = 0.0;
    f_dko.sides[1].hp = 0.0;
    f_dko.defeat_check();
    assert!(f_dko.sides[0].down && f_dko.sides[1].down);
    assert!(
        f_dko.sides[0].hp <= 0.0,
        "Double KO must not heal dead fighter via EventId::Kill"
    );

    Ok(())
}

#[test]
fn t002_rc_w1d_04_pay_hp_deducts_hp_not_lifespan() -> Result<(), String> {
    let e = env()?;
    let pa = base_profile(&e.k, Vec::new());
    let pb = base_profile(&e.k, Vec::new());
    let mut f = Fight::new(e.k.clone());
    f.init(&pa, &pb, 1, &FightOptions::default());

    let hp_max = f.sides[0].hp_max;
    f.sides[0].hp = hp_max * 0.5;
    let act_cur = compile_raw_action(&e.k, &json!({"pay_hp": {"share": 0.1, "of": "cur"}}), None)?;
    run_effect_actions(
        &mut f,
        0,
        &EffectDef::default(),
        &[act_cur],
        1.0,
        &Context::default(),
        false,
    );
    assert!(
        (f.sides[0].hp - hp_max * 0.45).abs() < 1e-6,
        "pay_hp cur should deduct 10% of current HP"
    );
    assert_eq!(f.sides[0].life_cost_years, 0.0, "must not burn lifespan");
    assert_eq!(f.sides[1].dealt, 0.0, "must not credit foe dealt");

    let act_max = compile_raw_action(&e.k, &json!({"pay_hp": {"share": 0.5, "of": "max"}}), None)?;
    run_effect_actions(
        &mut f,
        0,
        &EffectDef::default(),
        &[act_max],
        1.0,
        &Context::default(),
        false,
    );
    assert!(
        f.sides[0].hp <= 0.0,
        "pay_hp max can drop side below 0 HP (can trigger Down / RefuseDown)"
    );
    assert_eq!(f.sides[0].life_cost_years, 0.0);
    Ok(())
}

#[test]
fn t002_rc_w1d_05_shield_decay_rate_overkill_break_and_floor() -> Result<(), String> {
    let e = env()?;
    let mut pa = base_profile(&e.k, Vec::new());
    pa.body_shield = 0.0;
    let mut pb = base_profile(
        &e.k,
        compile_named_effects(e, &["Unbreakable Sanctuary", "Quiet Thaw"])?,
    );
    pb.body_shield = 0.0;
    pb.shields.push(ShieldDef {
        size: 0.1,
        pieces: 1,
        standing: false,
        ..ShieldDef::default()
    });
    index_effects(&e.k, &mut pb);

    let mut f = Fight::new(e.k.clone());
    f.init(&pa, &pb, 1, &FightOptions::default());
    f.sides[1].wshields[0].left = 65.0; // wear_mult = 0.65 => eff_cap = 100.0
    let hp_before = f.sides[1].hp;
    let att_hp_before = f.sides[0].hp;

    // Exact EHP hit (100.0): must soak ALL 100.0 (0 leak to HP!), snap bar to 0.0,
    // and fire ShieldBroken with amount=100.0 so Quiet Thaw reflects damage immediately.
    let mut ctx = Context {
        dtype: e.k.dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    let dealt = defend(
        &mut f,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 100.0,
            dtype: e.k.dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx,
        None,
    );
    assert_eq!(dealt, 0.0, "shield at eff_cap=100 must soak full 100 hit");
    assert!((f.sides[1].hp - hp_before).abs() < 1e-9);
    assert_eq!(
        f.sides[1].wshields[0].left, 0.0,
        "exact EHP hit must snap shield to 0.0 (no Zeno tail)"
    );
    assert!(
        f.sides[0].hp < att_hp_before,
        "ShieldBroken must fire with non-zero ev.amount so Quiet Thaw reflects damage"
    );

    // Next hit on 0.0 bar must immediately engage Unbreakable Sanctuary's 20% ShieldFloor.
    let dealt2 = defend(
        &mut f,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 100.0,
            dtype: e.k.dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx,
        None,
    );
    assert!(
        (dealt2 - 80.0).abs() < 1e-6,
        "20% ShieldFloor should soak 20 of 100 on broken bar (got dealt={dealt2})"
    );

    // Also verify tal_shields + body_bar overkill snaps cleanly to 0.0.
    f.sides[1].tal_shields.push(TalShieldState {
        uid: 1,
        id: "t".to_owned(),
        id_hash: 1,
        left: 65.0,
        until: 60_000,
    });
    f.sides[1].body_bar = 65.0;
    f.sides[1].has_body_shield = true;
    let dealt3 = defend(
        &mut f,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 250.0,
            dtype: e.k.dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx,
        None,
    );
    // 250 -> wshield floor absorbs 50 -> rest 200 -> tal_shield eff_cap=100 absorbs 100 -> body_bar eff_cap=100 absorbs 100 -> 0 dealt.
    assert_eq!(dealt3, 0.0);
    assert!(f.sides[1].tal_shields.is_empty());
    assert_eq!(f.sides[1].body_bar, 0.0);
    Ok(())
}

#[test]
fn t002_rc_w1d_06_qi_floor_and_symmetric_window_defeat() -> Result<(), String> {
    let e = env()?;
    let pa = base_profile(&e.k, compile_named_effects(e, &["Insatiable Appetite"])?);
    let pb = base_profile(&e.k, Vec::new());
    let mut f = Fight::new(e.k.clone());
    f.init(&pa, &pb, 1, &FightOptions::default());

    // Negative gain_qi must clamp at 0.0 (never negative Qi).
    f.sides[0].qi = 1.0;
    let act_drain = compile_raw_action(&e.k, &json!({"gain_qi": {"share": -0.5}}), None)?;
    run_effect_actions(
        &mut f,
        0,
        &EffectDef::default(),
        &[act_drain],
        1.0,
        &Context::default(),
        false,
    );
    assert_eq!(f.sides[0].qi, 0.0, "negative gain_qi must clamp qi >= 0.0");

    // Symmetric Phase 4 + Phase 5: Side 0 in lethal last_act_window when Side 1 drops to 0 HP
    // must end in Double KO (both down), never firing EventId::Kill on dead Side 0.
    f.sides[0].hp = -10.0;
    f.sides[0].window_on = true;
    f.sides[0].window_until = 10_000;
    f.sides[1].hp = 0.0;
    f.defeat_check();
    assert!(
        f.sides[0].down && f.sides[1].down,
        "Side 0 in lethal window must become down when Side 1 goes down (symmetric Double KO)"
    );
    assert!(
        f.sides[0].hp <= 0.0,
        "Dead window Side 0 must NOT receive EventId::Kill heal"
    );
    Ok(())
}

#[test]
fn t002_rc_w1d_07_move_own_debuffs_cap_and_hit_stopped_return_damage() -> Result<(), String> {
    let e = env()?;
    let mut pa = base_profile(&e.k, Vec::new());
    pa.body_shield = 0.0;
    let mut pb = base_profile(&e.k, compile_named_effects(e, &["The Mirror Returns"])?);
    pb.body_shield = 0.0;
    pb.shields.push(ShieldDef {
        size: 5.0,
        pieces: 1,
        standing: false,
        ..ShieldDef::default()
    });
    index_effects(&e.k, &mut pb);

    let mut f = Fight::new(e.k.clone());
    f.init(&pa, &pb, 1, &FightOptions::default());

    // 1. MoveOwnDebuffs with n = 1 moves only 1 of 3 statuses on Side 0.
    for st_name in ["bleed", "weighed", "exposed"] {
        let sid =
            e.k.status
                .iter()
                .position(|s| s.name == st_name)
                .ok_or_else(|| format!("missing status {st_name}"))? as i32;
        f.apply_status(
            1,
            0,
            &StatusSpec {
                sid,
                stacks: 1.0,
                chance: 1.0,
                dur_mode: 2,
                dur: 10.0,
                ..StatusSpec::default()
            },
            false,
        );
    }
    let count_debuffs = |f: &Fight, side: usize| {
        let s = f.side(side);
        s.order[..s.n_order]
            .iter()
            .filter(|&&sid| sid >= 0 && s.sts[sid as usize].present)
            .count()
    };
    assert_eq!(count_debuffs(&f, 0), 3);
    f.move_own_debuffs(0, 0.0, 1.0);
    assert_eq!(count_debuffs(&f, 0), 2, "n=1 must leave 2 of 3 debuffs");
    assert_eq!(count_debuffs(&f, 1), 1, "n=1 must transfer exactly 1");

    // 2. HitStopped populates ev.amount = d_in so The Mirror Returns reflects damage back.
    let mut art = ArtDef::default();
    art.base.id = "test-slash".to_owned();
    art.base.id_hash = fnv1a_64_nz("test-slash");
    art.base.c = 1.0;
    art.base.dtype = e.k.dt_phys;
    art.base.m_mult = 1.0;
    art.base.charges = 1;
    rebuild_art_ctx(&mut art, &e.k);

    let att_hp_before = f.sides[0].hp;
    f.sides[1].body_bar = 0.0;
    f.hit(HitSpec {
        att_idx: 0,
        dfn_idx: 1,
        c: 1.0,
        dtype: e.k.dt_phys,
        art: Some(&art),
        kind: HitKind::Art,
        trig: false,
        comp_id: None,
        pass_shields: false,
        ctags: None,
    });
    assert!(
        f.sides[0].hp < att_hp_before,
        "The Mirror Returns (on: hit_stopped) must reflect damage when ward stops art hit"
    );
    Ok(())
}

/// `T-006` (`#02` / `no-environment-conditions.md`): zero `world_season` references anywhere
/// in `assets/data/combat_effects.json`, and all 15 rewritten Way effects compile cleanly onto
/// legal fight-clock conditions (`cycle.24` / `time`).
#[test]
fn t006_zero_world_season_in_combat_effects() -> Result<(), String> {
    let e = env()?;
    let assets = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let raw_bytes = FsAssetSource::new(assets, None)
        .read_bytes("combat_effects.json")
        .map_err(|err| format!("read combat_effects.json: {err}"))?;
    let raw_text = std::str::from_utf8(&raw_bytes)
        .map_err(|err| format!("utf8 combat_effects.json: {err}"))?;
    assert!(
        !raw_text.contains("world_season"),
        "banned world_season condition found in assets/data/combat_effects.json (no-environment-conditions.md)"
    );
    assert!(
        !raw_text.contains("\r\n"),
        "combat_effects.json must preserve LF line endings"
    );

    let effects_obj = e
        .raw_effects_json
        .get("effects")
        .and_then(Value::as_object)
        .ok_or_else(|| "missing top-level effects object".to_owned())?;
    const REWRITTEN: &[&str] = &[
        "Autumn's Killing Qi",
        "Bare Branches",
        "Endless Summer",
        "First Green",
        "Frozen Ground",
        "Ghost Month",
        "Heat Wave",
        "Night Fight",
        "Season's Turn",
        "Short Nights",
        "Spring Awakening",
        "Spring Thaw",
        "Summer Fury",
        "The Long Winter",
        "Winter Stillness",
    ];
    for name in REWRITTEN {
        let eff = effects_obj
            .get(*name)
            .ok_or_else(|| format!("missing rewritten Way effect '{name}'"))?;
        let records = eff
            .get("records")
            .and_then(Value::as_array)
            .ok_or_else(|| format!("missing records on '{name}'"))?;
        assert!(!records.is_empty(), "empty records on '{name}'");
        for rec in records {
            let mut bpos = Vec::new();
            compile_raw_effect(&e.k, &e.lib.event_alias, rec, Some(&mut bpos))
                .map_err(|err| format!("{name}: compile error: {err}"))?;
        }
    }
    Ok(())
}

/// `T-006` (`RC-W2B-03`): `Season's Turn` fires all 4 phase element buffs at pulses 0, 6, 12,
/// 18, and cycle wrap 24 with zero missed fight-start Wood stacks and zero double-grants.
#[test]
fn t006_rc_w2b_03_seasons_turn_grants_all_four_phase_buffs_at_pulses_0_6_12_18_24()
-> Result<(), String> {
    let e = env()?;
    let st = e
        .raw_effects_json
        .get("effects")
        .and_then(|m| m.get("Season's Turn"))
        .and_then(|v| v.get("records"))
        .and_then(Value::as_array)
        .ok_or_else(|| "missing Season's Turn records".to_owned())?;

    let mut effs_a = Vec::new();
    for (i, rec) in st.iter().enumerate() {
        let (mut def, _) = compile_raw_effect(&e.k, &e.lib.event_alias, rec, None)?;
        def.eff_state_idx = i;
        effs_a.push(def);
    }
    let mut p_a = base_profile(&e.k, effs_a);
    p_a.n_body = 1_000.0;
    p_a.n_qi = 1_000.0;
    p_a.body_shield = 0.0;
    let mut p_b = base_profile(&e.k, Vec::new());
    p_b.n_body = 1_000.0;
    p_b.n_qi = 1_000.0;
    p_b.body_shield = 0.0;

    let mut k = e.k.clone();
    k.time_limit = 25.0;
    k.time_limit_ms = 25_000;
    let mut f = Fight::new(k);
    f.init(
        &p_a,
        &p_b,
        1,
        &FightOptions {
            fixed_order: true,
            log_enabled: true,
            track_telemetry: false,
            setup: Default::default(),
        },
    );
    let res = f.run();

    let el_at = |t_ms: i64| -> Vec<(String, f64)> {
        res.log
            .iter()
            .filter(|r| {
                r.kind == sim_combat::types::LogKind::Stacks && r.side == 'A' && r.t == t_ms
            })
            .map(|r| (r.name.clone(), r.v[0]))
            .collect()
    };
    let check_grant = |t_ms: i64, expected_el: &str| {
        let grants = el_at(t_ms);
        assert_eq!(
            grants.len(),
            1,
            "at t={t_ms}ms expected exactly 1 grant for {expected_el}, got {grants:?}"
        );
        assert!(
            grants[0].0.to_ascii_lowercase().contains(expected_el),
            "at t={t_ms}ms expected {expected_el}, got {:?}",
            grants[0]
        );
        assert!(
            (grants[0].1 - 10.0).abs() < 1e-6,
            "at t={t_ms}ms expected +10 stacks, got {:?}",
            grants[0]
        );
    };
    check_grant(0, "wood");
    check_grant(6_000, "fire");
    check_grant(12_000, "metal");
    check_grant(18_000, "water");
    check_grant(24_000, "wood");
    Ok(())
}

/// `T-006` (`RC-W2B-04`): `dao.json` `tu_thoi` summary/`closes` and `l10n/{en,vi}/combat_effects.json`
/// overlays for all 15 rewritten effects contain zero stale banned world-season prose.
#[test]
fn t006_rc_w2b_04_dao_json_and_l10n_overlays_have_zero_stale_seasonal_prose() -> Result<(), String>
{
    let assets = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    let src = FsAssetSource::new(assets, None);
    let read_json = |rel: &str| -> Result<Value, String> {
        let bytes = src.read_bytes(rel).map_err(|err| format!("{rel}: {err}"))?;
        serde_json::from_slice(&bytes).map_err(|err| format!("{rel}: {err}"))
    };

    let dao = read_json("dao.json")?;
    let tu_thoi = dao["ways"]
        .as_array()
        .and_then(|arr| arr.iter().find(|w| w["id"] == "tu_thoi"))
        .ok_or_else(|| "missing tu_thoi in dao.json".to_owned())?;
    let summary = tu_thoi["summary"].as_str().unwrap_or("");
    assert!(
        !summary.contains("Calendar-driven seasonal"),
        "stale tu_thoi.summary in dao.json: {summary}"
    );
    let pack = tu_thoi["nodes_pack"].as_str().unwrap_or("");
    for name in ["Endless Summer", "The Long Winter"] {
        let line = pack
            .lines()
            .find(|l| l.contains(&format!("\t{name}\t")))
            .ok_or_else(|| format!("missing {name} in tu_thoi.nodes_pack"))?;
        let low = line.to_ascii_lowercase();
        for banned in ["all year", "every season", "out of those seasons"] {
            assert!(
                !low.contains(banned),
                "stale seasonal closes in dao.json for {name}: {line}"
            );
        }
    }

    const REWRITTEN: &[&str] = &[
        "Autumn's Killing Qi",
        "Bare Branches",
        "Endless Summer",
        "First Green",
        "Frozen Ground",
        "Ghost Month",
        "Heat Wave",
        "Night Fight",
        "Season's Turn",
        "Short Nights",
        "Spring Awakening",
        "Spring Thaw",
        "Summer Fury",
        "The Long Winter",
        "Winter Stillness",
    ];
    const BANNED_EN: &[&str] = &[
        "In Spring,",
        "In Summer,",
        "In Autumn,",
        "In Winter,",
        "Fights at night",
        "seventh month",
        "first month of each season",
        "all year",
        "in every season",
    ];
    const BANNED_VI: &[&str] = &[
        "Vào mùa Xuân",
        "Vào mùa Hạ",
        "Vào mùa Thu",
        "Vào mùa Đông",
        "vào ban đêm",
        "tháng Bảy âm lịch",
        "quanh năm",
        "trong mọi mùa",
    ];
    for (rel, banned) in [
        ("l10n/en/combat_effects.json", BANNED_EN),
        ("l10n/vi/combat_effects.json", BANNED_VI),
    ] {
        let ov = read_json(rel)?;
        let recs = ov["records"]
            .as_object()
            .ok_or_else(|| format!("missing records in {rel}"))?;
        for &name in REWRITTEN {
            let s = recs
                .get(name)
                .and_then(|v| v.get("summary"))
                .and_then(Value::as_str)
                .ok_or_else(|| format!("missing {name}.summary in {rel}"))?;
            for &bad in banned {
                assert!(
                    !s.contains(bad),
                    "stale seasonal prose '{bad}' in {rel} [{name}]: {s}"
                );
            }
        }
    }
    Ok(())
}
