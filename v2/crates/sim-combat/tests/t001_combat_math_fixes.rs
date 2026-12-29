//! Regression tests for T-001 (`T-D1-01`..`T-D1-04` / `RC-001`, `RC-008`, `RC-009`,
//! `RC-012`, `RC-013`, `RC-018`, `RC-093`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use sim_combat::compiler::constants::data_val_to_json;
use sim_combat::compiler::{compile_sim_build_json, constants_from_game_data};
use sim_combat::defence::{DefendCall, defend};
use sim_combat::engine::{Fight, run_fight};
use sim_combat::tribulation::{
    TribulationBossWave, TribulationRunParams, effective_regen_bonus, has_unconditional_no_regen,
    run_tribulation,
};
use sim_combat::types::{
    ActionDef, ArtDef, CondDef, CondOp, Constants, Context, CounterDef, CtxKind, EffectDef,
    EventId, FightOptions, FilterDef, ModKV, ModKeyId, Profile, ProtectRule, ReadDef, ReadKeyId,
    Setup, StatusSpec, VerbId, WardDef, WardModel, fnv1a_64_nz, index_effects, rebuild_art_ctx,
};
use sim_data::{FsAssetSource, GameData};

struct Env {
    gd: GameData,
    k: Constants,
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
        let k = constants_from_game_data(&gd)?;
        Ok(Env { gd, k })
    }) {
        Ok(e) => Ok(e),
        Err(msg) => Err(msg.as_str()),
    }
}

fn base_profile(id: &str) -> Profile {
    Profile {
        id: id.to_owned(),
        realm: 0,
        m: 2.0,
        has_layers: true,
        layers: [100.0, 0.0, 0.0, 0.0, 0.0],
        n_body: 2.0,
        n_qi: 1.0,
        crit: 0.0,
        crit_mult: 1.5,
        ward_layer: 1.0,
        stage_mult: 1.0,
        bs_mult: 1.0,
        divine_sense: 1.0,
        ..Profile::default()
    }
}

fn init_fight(k: &Constants, a: Profile, b: Profile) -> Fight {
    let mut f = Fight::new(k.clone());
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: false,
        track_telemetry: false,
        setup: Setup::default(),
    };
    f.init(&a, &b, 42, &opt);
    f
}

/// RC-001: Ward billing uses positive resistance contributors (`pos_sum`) so `ro < 0` pushing
/// `r_raw -> 0+` never causes a `1/r_raw` billing pole, Qi wipe, or negative `prevented` one-shot.
#[test]
fn rc001_ward_billing_pole_near_zero_r_raw_with_negative_ro() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let dt_phys = e.k.dt_phys;

    // Case 1: Default ward rw=200, negative ro=-199.9 => r_raw = 0.1 > 0.
    let att = base_profile("att");
    let mut dfn = base_profile("dfn");
    dfn.ward_pts = 200.0;
    dfn.drain = 1.0;
    dfn.resist[dt_phys as usize] = -199.9;

    let mut f = init_fight(&e.k, att.clone(), dfn.clone());
    let qi0 = f.side(1).qi;
    let amount = 100.0;
    let mut ctx = Context {
        dtype: dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    let dealt = defend(
        &mut f,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount,
            dtype: dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx,
        None,
    );
    let prev_expected = amount * 0.1 / 100.1;
    assert!(
        dealt <= amount && dealt >= amount - prev_expected - 1e-6,
        "positive r=0.1 must reduce damage gently, got dealt={dealt} (amount={amount})"
    );
    let qi_spent = qi0 - f.side(1).qi;
    assert!(
        qi_spent < 1.0,
        "ward billing must stay bounded by prev (not 2000x pole), spent={qi_spent}"
    );

    // Case 2: Low-Qi partial payment rollback with near-zero r_raw must floor prevented >= 0.
    let mut f_low = init_fight(&e.k, att.clone(), dfn);
    f_low.side_mut(1).qi = 0.001;
    let mut ctx2 = Context {
        dtype: dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    let dealt_low = defend(
        &mut f_low,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount,
            dtype: dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx2,
        None,
    );
    assert!(
        dealt_low <= amount + 1e-9,
        "partial ward payment when r >= 0 must never deal more than raw amount: dealt_low={dealt_low}"
    );

    // Case 3: Extra Drain ward alongside default ward when ro pushes r_raw -> 0+.
    let mut dfn_xw = base_profile("dfn_xw");
    dfn_xw.ward_pts = 150.0;
    dfn_xw.drain = 1.0;
    dfn_xw.resist[dt_phys as usize] = -249.9;
    dfn_xw.wards.push(WardDef {
        model: WardModel::Drain,
        payload_all: 100.0,
        drain: 1.0,
        ..WardDef::default()
    });
    let mut f_xw = init_fight(&e.k, att, dfn_xw);
    f_xw.side_mut(1).qi = 0.001;
    let mut ctx3 = Context {
        dtype: dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    let dealt_xw = defend(
        &mut f_xw,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount,
            dtype: dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx3,
        None,
    );
    assert!(
        dealt_xw <= amount + 1e-9,
        "extra drain ward near r_raw=0+ must never amplify damage: dealt_xw={dealt_xw}"
    );
}

/// Standing rule (`scale-without-caps.md`): `r < 0` remains unbounded linear amplification.
#[test]
fn rc001_negative_resistance_stays_unbounded_by_design() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let dt_phys = e.k.dt_phys;
    let att = base_profile("att");
    let mut dfn = base_profile("dfn");
    dfn.ward_pts = 0.0;
    dfn.resist[dt_phys as usize] = -300.0;

    let mut f = init_fight(&e.k, att, dfn);
    let mut ctx = Context {
        dtype: dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    let dealt = defend(
        &mut f,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 100.0,
            dtype: dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx,
        None,
    );
    assert!(
        (dealt - 400.0).abs() < 1e-9,
        "r=-300 must amplify 100 -> 400 linearly without cap, got {dealt}"
    );
}

/// RC-018: Negative block and negative bypass are clamped to >= 0 (and bypass <= min(cap, 1)).
#[test]
fn rc018_negative_block_and_bypass_clamped() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let dt_phys = e.k.dt_phys;

    // Negative block modifier must not add damage.
    let mut att = base_profile("att");
    let mut dfn = base_profile("dfn");
    dfn.effects.push(EffectDef {
        id: "neg_block".to_owned(),
        id_hash: fnv1a_64_nz("neg_block"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::Block,
                val: -500.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    index_effects(&e.k, &mut dfn);

    let mut f = init_fight(&e.k, att.clone(), dfn);
    let mut ctx = Context {
        dtype: dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    let dealt = defend(
        &mut f,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 100.0,
            dtype: dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx,
        None,
    );
    assert!(
        (dealt - 100.0).abs() < 1e-9,
        "negative block must clamp to 0 and not amplify damage, got {dealt}"
    );

    // Negative bypass modifier must clamp to 0 so shields never over-soak > av.
    att.effects.push(EffectDef {
        id: "neg_bypass".to_owned(),
        id_hash: fnv1a_64_nz("neg_bypass"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::Bypass,
                val: -0.75,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    index_effects(&e.k, &mut att);
    let mut dfn2 = base_profile("dfn2");
    dfn2.shields.push(sim_combat::types::ShieldDef {
        size: 0.5,
        standing: true,
        pieces: 1,
        ..sim_combat::types::ShieldDef::default()
    });
    let mut f2 = init_fight(&e.k, att, dfn2);
    let sh0 = f2.side(1).wshields[0].left;
    let mut ctx2 = Context {
        dtype: dt_phys,
        kind: CtxKind::Art,
        ..Context::default()
    };
    let dealt2 = defend(
        &mut f2,
        DefendCall {
            att_idx: 0,
            dfn_idx: 1,
            amount: 50.0,
            dtype: dt_phys,
            art: None,
            is_tick: false,
            is_companion: false,
        },
        &mut ctx2,
        None,
    );
    let soaked = sh0 - f2.side(1).wshields[0].left;
    assert!(
        (soaked - 50.0).abs() < 1e-9 && dealt2 == 0.0,
        "negative bypass must clamp to 0: expected soak=50, dealt=0, got soak={soaked}, dealt={dealt2}"
    );
}

/// RC-018: Withering crossing clamps negative heal amount to >= 0 and triggers `note_dmg` + `check_cross`.
#[test]
fn rc018_withering_crossing_clamps_amount_and_checks_cross() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let sid_w = e.k.sid_withering;
    assert!(sid_w >= 0, "withering status must exist");

    // Case A: Negative healing mod under Withering crossing must not heal.
    let att = base_profile("att");
    let mut dfn = base_profile("dfn");
    dfn.effects.push(EffectDef {
        id: "neg_heal".to_owned(),
        id_hash: fnv1a_64_nz("neg_heal"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::Healing,
                val: -200.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    index_effects(&e.k, &mut dfn);

    let mut f = init_fight(&e.k, att.clone(), dfn);
    f.side_mut(1).hp = f.side(1).hp_max * 0.5;
    let hp_before = f.side(1).hp;
    f.apply_status(
        0,
        1,
        &StatusSpec {
            sid: sid_w,
            stacks: 1.0,
            chance: 1.0,
            dur_mode: 1,
            dur: 5.0,
            has_crossing: true,
            crossing: true,
            ..StatusSpec::default()
        },
        false,
    );
    f.heal(1, 50.0, "test", false);
    assert!(
        (f.side(1).hp - hp_before).abs() < 1e-9,
        "negative heal under Withering crossing must clamp to 0 (no healing): before={hp_before}, after={}",
        f.side(1).hp
    );

    // Case B: Positive heal under Withering crossing triggers note_dmg and check_cross (Wounded).
    let mut dfn2 = base_profile("dfn2");
    dfn2.counter_defs.push(CounterDef {
        id: "wounded_hits".to_owned(),
        id_hash: fnv1a_64_nz("wounded_hits"),
        ..CounterDef::default()
    });
    dfn2.effects.push(EffectDef {
        id: "wounded_counter".to_owned(),
        id_hash: fnv1a_64_nz("wounded_counter"),
        on: EventId::Wounded,
        actions: vec![ActionDef {
            verb: VerbId::Counter,
            side_foe: false,
            cid_hash: fnv1a_64_nz("wounded_hits"),
            own_counter_idx: 0,
            add_val: 1.0,
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    dfn2.n_unique_eids = dfn2.effects.len();
    index_effects(&e.k, &mut dfn2);

    let mut f2 = init_fight(&e.k, att, dfn2);
    f2.side_mut(1).hp = f2.side(1).hp_max * 0.30;
    f2.apply_status(
        0,
        1,
        &StatusSpec {
            sid: sid_w,
            stacks: 1.0,
            chance: 1.0,
            dur_mode: 1,
            dur: 5.0,
            has_crossing: true,
            crossing: true,
            ..StatusSpec::default()
        },
        false,
    );
    let big_heal = f2.side(1).hp_max * 0.50;
    f2.heal(1, big_heal, "test", false);
    assert!(
        f2.side(1).crossed,
        "Withering crossing below broken_threshold must call check_cross"
    );
    assert_eq!(
        f2.get_counter_val(1, -1, fnv1a_64_nz("wounded_hits")),
        1.0,
        "Wounded event must fire on Withering crossing"
    );
    assert_eq!(
        f2.last_dmg_layer[1], 0,
        "note_dmg must record layer 0 on Withering crossing"
    );
}

/// RC-018: `swap_buff` cleanse guard consumes cleanse budget (`left -= paid`), capped by batch size.
#[test]
fn rc018_swap_buff_cleanse_guard_decrements_left() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let el_fire = e.k.el_fire;
    let el_wood = e.k.el_wood;
    assert!(el_fire >= 0 && el_wood >= 0);

    let a = base_profile("a");
    let b = base_profile("b");
    let mut f = init_fight(&e.k, a, b);

    // Side 0 protects Fire debuffs via swap_buff and holds 10 Fire buff stacks.
    f.side_mut(0).protect[el_fire as usize] = ProtectRule {
        active: true,
        swap_buff: true,
        has_for_first: false,
        for_first: 0.0,
    };
    f.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
        src_idx: 0,
        target_idx: 0,
        el: el_fire,
        n: 10.0,
        dur: 10.0,
        is_buff: true,
        mark: -1,
        is_companion: false,
    });
    // Side 0 puts TWO Burn batches (2 stacks each) and ONE Poison batch (3 stacks) on Side 1.
    f.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
        src_idx: 0,
        target_idx: 1,
        el: el_fire,
        n: 2.0,
        dur: 8.0,
        is_buff: false,
        mark: -1,
        is_companion: false,
    });
    f.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
        src_idx: 0,
        target_idx: 1,
        el: el_fire,
        n: 2.0,
        dur: 9.0,
        is_buff: false,
        mark: -1,
        is_companion: false,
    });
    f.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
        src_idx: 0,
        target_idx: 1,
        el: el_wood,
        n: 3.0,
        dur: 12.0,
        is_buff: false,
        mark: -1,
        is_companion: false,
    });

    // Cleanse 3 stacks on Side 1: must consume 2 Fire buffs on batch 0 + 1 on batch 1 = 3 total,
    // leaving 7 Fire buffs on Side 0 and all 3 Poison stacks untouched on Side 1.
    let removed = f.cleanse(1, 3, -1);
    assert_eq!(removed, 0.0);
    let fire_buffs_left: f64 = f
        .side(0)
        .buffs
        .iter()
        .filter(|x| x.el == el_fire as usize)
        .map(|x| x.n)
        .sum();
    let poison_left: f64 = f
        .side(1)
        .debuffs
        .iter()
        .filter(|x| x.el == el_wood as usize)
        .map(|x| x.n)
        .sum();
    assert!(
        (fire_buffs_left - 7.0).abs() < 1e-9,
        "cleanse(3) must remove exactly 3 swapped buffs (7 left), got {fire_buffs_left}"
    );
    assert!(
        (poison_left - 3.0).abs() < 1e-9,
        "cleanse budget was spent on swapped buffs, Poison must remain 3, got {poison_left}"
    );
}

/// RC-008: `has_cur_ev`/`cur_ev` is populated before `self.heal(...)`, and Qi refund applies
/// strictly to pure heal arts (`c == 0 && soul_pct == 0`), never hybrid attack/soul+heal arts.
#[test]
fn rc008_heal_cur_ev_ordering_and_pure_heal_qi_refund_gate() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let el_wood = e.k.el_wood;
    assert!(el_wood >= 0);

    let make_listener = |art_id: &str| EffectDef {
        id: "on_art_heal".to_owned(),
        id_hash: fnv1a_64_nz("on_art_heal"),
        on: EventId::HealRestored,
        filter: Some(Box::new(FilterDef {
            has_any: true,
            has_kind: true,
            kind: CtxKind::Art,
            has_element: true,
            element: el_wood,
            has_art_id: true,
            art_id_hash: fnv1a_64_nz(art_id),
            ..FilterDef::default()
        })),
        actions: vec![ActionDef {
            verb: VerbId::Counter,
            side_foe: false,
            cid_hash: fnv1a_64_nz("art_heal_seen"),
            own_counter_idx: 0,
            add_val: 1.0,
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    };

    // 1. Pure heal art: triggers filtered HealRestored AND refunds full Qi.
    let mut pure_art = ArtDef::default();
    pure_art.base.id = "pure_mend".to_owned();
    pure_art.base.id_hash = fnv1a_64_nz("pure_mend");
    pure_art.base.element = el_wood;
    pure_art.base.dtype = e.k.dt_phys;
    pure_art.base.cost = 0.2;
    pure_art.base.cd = 4.0;
    pure_art.base.heal = 0.5;
    pure_art.base.c = 0.0;
    pure_art.base.soul_pct = 0.0;
    pure_art.base.charges = 1;
    rebuild_art_ctx(&mut pure_art, &e.k);

    let mut pa = base_profile("healer");
    pa.counter_defs.push(CounterDef {
        id: "art_heal_seen".to_owned(),
        id_hash: fnv1a_64_nz("art_heal_seen"),
        ..CounterDef::default()
    });
    pa.arts.push(pure_art);
    pa.effects.push(make_listener("pure_mend"));
    pa.n_unique_eids = pa.effects.len();
    index_effects(&e.k, &mut pa);

    let pb = base_profile("dummy");
    let mut f = init_fight(&e.k, pa, pb.clone());
    f.side_mut(0).hp = f.side(0).hp_max * 0.5;
    let qi_before = f.side(0).qi;
    f.t = f.side(0).ready[0];
    f.act(0);
    assert_eq!(
        f.get_counter_val(0, -1, fnv1a_64_nz("art_heal_seen")),
        1.0,
        "filtered HealRestored listener must see art cur_ev during art heal"
    );
    assert!(
        (f.side(0).qi - qi_before).abs() < 1e-6,
        "pure heal art must still receive full Qi refund: before={qi_before}, after={}",
        f.side(0).qi
    );

    // 2. Hybrid attack + heal art (`c > 0`): triggers filtered HealRestored, NO Qi refund.
    let mut hybrid_art = ArtDef::default();
    hybrid_art.base.id = "siphon_strike".to_owned();
    hybrid_art.base.id_hash = fnv1a_64_nz("siphon_strike");
    hybrid_art.base.element = el_wood;
    hybrid_art.base.dtype = e.k.dt_phys;
    hybrid_art.base.cost = 0.2;
    hybrid_art.base.cd = 4.0;
    hybrid_art.base.heal = 0.5;
    hybrid_art.base.c = 1.5;
    hybrid_art.base.charges = 1;
    rebuild_art_ctx(&mut hybrid_art, &e.k);

    let mut pa_h = base_profile("hybrid");
    pa_h.counter_defs.push(CounterDef {
        id: "art_heal_seen".to_owned(),
        id_hash: fnv1a_64_nz("art_heal_seen"),
        ..CounterDef::default()
    });
    pa_h.arts.push(hybrid_art);
    pa_h.effects.push(make_listener("siphon_strike"));
    pa_h.n_unique_eids = pa_h.effects.len();
    index_effects(&e.k, &mut pa_h);

    let mut f_h = init_fight(&e.k, pa_h, pb.clone());
    f_h.side_mut(0).hp = f_h.side(0).hp_max * 0.5;
    let qi_before_h = f_h.side(0).qi;
    f_h.t = f_h.side(0).ready[0];
    f_h.act(0);
    assert_eq!(
        f_h.get_counter_val(0, -1, fnv1a_64_nz("art_heal_seen")),
        1.0,
        "hybrid heal art must populate cur_ev before HealRestored"
    );
    let expected_cost = f_h.side(0).last_cost;
    assert!(expected_cost > 0.0);
    assert!(
        (f_h.side(0).qi - (qi_before_h - expected_cost)).abs() < 1e-6,
        "hybrid attack+heal art must NOT refund Qi: before={qi_before_h}, cost={expected_cost}, after={}",
        f_h.side(0).qi
    );

    // 3. Hybrid soul + heal art (`soul_pct > 0`): NO Qi refund.
    let mut soul_heal = ArtDef::default();
    soul_heal.base.id = "soul_mend".to_owned();
    soul_heal.base.id_hash = fnv1a_64_nz("soul_mend");
    soul_heal.base.element = el_wood;
    soul_heal.base.dtype = e.k.dt_soul;
    soul_heal.base.cost = 0.2;
    soul_heal.base.cd = 4.0;
    soul_heal.base.heal = 0.5;
    soul_heal.base.c = 0.0;
    soul_heal.base.soul_pct = 0.1;
    soul_heal.base.charges = 1;
    rebuild_art_ctx(&mut soul_heal, &e.k);

    let mut pa_s = base_profile("soul_hybrid");
    pa_s.arts.push(soul_heal);
    index_effects(&e.k, &mut pa_s);

    let mut f_s = init_fight(&e.k, pa_s, pb);
    f_s.side_mut(0).hp = f_s.side(0).hp_max * 0.5;
    let qi_before_s = f_s.side(0).qi;
    f_s.t = f_s.side(0).ready[0];
    f_s.act(0);
    let cost_s = f_s.side(0).last_cost;
    assert!(cost_s > 0.0);
    assert!(
        (f_s.side(0).qi - (qi_before_s - cost_s)).abs() < 1e-6,
        "hybrid soul+heal art must NOT refund Qi"
    );
}

/// RC-009: `ArtCostHp` and `BloodCast` scale shifted Qi by `hp_max / qi_base`, and `BloodCast`
/// receives `Some(&art.base.ctx)` so filtered BloodCast effects respect art context.
#[test]
fn rc009_art_cost_hp_and_blood_cast_hp_scaling_and_ctx() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let el_fire = e.k.el_fire;
    let el_water = e.k.el_water;
    assert!(el_fire >= 0 && el_water >= 0);

    let make_art = |id: &str, el: i32| {
        let mut a = ArtDef::default();
        a.base.id = id.to_owned();
        a.base.id_hash = fnv1a_64_nz(id);
        a.base.element = el;
        a.base.dtype = e.k.dt_phys;
        a.base.cost = 0.10;
        a.base.cd = 2.0;
        a.base.c = 1.0;
        a.base.charges = 1;
        rebuild_art_ctx(&mut a, &e.k);
        a
    };
    let fire_art = make_art("fire_strike", el_fire);
    let water_art = make_art("water_strike", el_water);

    // 1. ArtCostHp = 100 shifts half of qi_part into HP scaled by hp_max / qi_base.
    let mut pa = base_profile("cost_hp");
    pa.n_body = 3.0;
    pa.n_qi = 1.0;
    pa.effects.push(EffectDef {
        id: "art_cost_hp_100".to_owned(),
        id_hash: fnv1a_64_nz("art_cost_hp_100"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::ArtCostHp,
                val: 100.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    pa.n_unique_eids = pa.effects.len();
    index_effects(&e.k, &mut pa);

    let pb = base_profile("dummy");
    let mut f = init_fight(&e.k, pa, pb.clone());
    let hp_max = f.side(0).hp_max;
    let qi_base = f.side(0).qi_base;
    let ratio = hp_max / qi_base;
    assert!(ratio > 5.0, "test expects hp_max >> qi_base, got {ratio}");

    let raw_cost = fire_art.base.cost * e.k.cost_scale * qi_base;
    let expected_shifted_qi = raw_cost * 0.5;
    let expected_hp_paid = expected_shifted_qi * ratio;

    let (ok, reason) = f.pay(0, &fire_art, false);
    assert!(ok && reason.is_empty());
    assert!(
        (f.side(0).hp_paid - expected_hp_paid).abs() < 1e-6,
        "ArtCostHp must scale shifted Qi by hp_max/qi_base: expected={expected_hp_paid}, got={}",
        f.side(0).hp_paid
    );

    // 2. BloodCast filtered to Fire: scales shortfall by hp_max / qi_base and rejects Water when OOM.
    let mut pa_bc = base_profile("blood_caster");
    pa_bc.n_body = 3.0;
    pa_bc.n_qi = 1.0;
    pa_bc.effects.push(EffectDef {
        id: "fire_blood_cast".to_owned(),
        id_hash: fnv1a_64_nz("fire_blood_cast"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_filt: Some(Box::new(FilterDef {
                has_any: true,
                has_element: true,
                element: el_fire,
                ..FilterDef::default()
            })),
            mod_entries: vec![ModKV {
                key: ModKeyId::BloodCast,
                val: 1.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    index_effects(&e.k, &mut pa_bc);

    let mut f_bc = init_fight(&e.k, pa_bc, pb);
    f_bc.side_mut(0).qi = 0.0;
    let (ok_w, reason_w) = f_bc.pay(0, &water_art, false);
    assert!(
        !ok_w && reason_w == "oom",
        "BloodCast filtered to Fire must not apply to Water art: ok={ok_w}, reason={reason_w}"
    );
    let (ok_f, reason_f) = f_bc.pay(0, &fire_art, false);
    assert!(ok_f && reason_f.is_empty());
    let expected_blood_hp = raw_cost * (f_bc.side(0).hp_max / f_bc.side(0).qi_base);
    assert!(
        (f_bc.side(0).hp_paid - expected_blood_hp).abs() < 1e-6,
        "BloodCast must scale shortfall by hp_max/qi_base: expected={expected_blood_hp}, got={}",
        f_bc.side(0).hp_paid
    );
}

/// RC-012: Element DoT ticks and status ticks read live `layers_m(src_idx, None, Some(&tctx))`
/// with `CtxKind::Tick` and `tag_tick`.
#[test]
fn rc012_dot_and_status_ticks_scale_via_live_layers_m() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let el_fire = e.k.el_fire;
    let sid_bleed =
        e.k.status
            .iter()
            .position(|s| s.name == "bleed")
            .expect("bleed") as i32;

    let base_a = base_profile("base_a");
    let mut boosted_a = base_profile("boosted_a");
    // Conditional on tick kind + tag_tick: +100 L2 (doubles M from 1.0 -> 2.0 on layer 2!).
    let mut filt = FilterDef {
        has_any: true,
        has_kind: true,
        kind: CtxKind::Tick,
        has_tags: true,
        ..FilterDef::default()
    };
    filt.tags.push(e.k.tag_tick);
    boosted_a.effects.push(EffectDef {
        id: "tick_l2_boost".to_owned(),
        id_hash: fnv1a_64_nz("tick_l2_boost"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_filt: Some(Box::new(filt)),
            mod_entries: vec![ModKV {
                key: ModKeyId::L2,
                val: 100.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    index_effects(&e.k, &mut boosted_a);

    let dfn = base_profile("dfn");

    // 1. Element DoT (Burn)
    let mut f_base = init_fight(&e.k, base_a.clone(), dfn.clone());
    let mut f_boost = init_fight(&e.k, boosted_a.clone(), dfn.clone());
    for f in [&mut f_base, &mut f_boost] {
        f.add_stacks(sim_combat::engine::statuses::AddStacksArgs {
            src_idx: 0,
            target_idx: 1,
            el: el_fire,
            n: 5.0,
            dur: 10.0,
            is_buff: false,
            mark: -1,
            is_companion: false,
        });
        f.pulse(1);
    }
    let burn_base = f_base.side(0).dealt;
    let burn_boost = f_boost.side(0).dealt;
    assert!(burn_base > 0.0);
    assert!(
        (burn_boost / burn_base - 2.0).abs() < 1e-6,
        "tick-filtered +100 L2 must double Burn tick damage via layers_m: base={burn_base}, boost={burn_boost}"
    );

    // 2. Status tick (Bleed)
    let mut f_sbase = init_fight(&e.k, base_a, dfn.clone());
    let mut f_sboost = init_fight(&e.k, boosted_a, dfn);
    for f in [&mut f_sbase, &mut f_sboost] {
        f.apply_status(
            0,
            1,
            &StatusSpec {
                sid: sid_bleed,
                stacks: 3.0,
                chance: 1.0,
                dur_mode: 1,
                dur: 5.0,
                ..StatusSpec::default()
            },
            false,
        );
        f.pulse(1);
    }
    let bleed_base = f_sbase.side(0).dealt;
    let bleed_boost = f_sboost.side(0).dealt;
    assert!(bleed_base > 0.0);
    assert!(
        (bleed_boost / bleed_base - 2.0).abs() < 1e-6,
        "tick-filtered +100 L2 must double Bleed status tick via layers_m: base={bleed_base}, boost={bleed_boost}"
    );
}

/// RC-013: Tribulation Qi carry-over includes unconditional `Always` `Regen` modifiers.
#[test]
fn rc013_tribulation_carry_over_includes_always_regen() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let k_arc = Arc::new(e.k.clone());

    let mut art = ArtDef::default();
    art.base.id = "heavy_strike".to_owned();
    art.base.id_hash = fnv1a_64_nz("heavy_strike");
    art.base.element = e.k.el_fire;
    art.base.dtype = e.k.dt_phys;
    art.base.c = 4.0;
    art.base.cost = 0.45;
    art.base.cd = 1.0;
    art.base.charges = 1;
    rebuild_art_ctx(&mut art, &e.k);

    let mut p_no_reg = base_profile("player_no_reg");
    p_no_reg.m = 25.0;
    p_no_reg.n_body = 5.0;
    p_no_reg.n_qi = 2.0;
    p_no_reg.arts.push(art);
    index_effects(&e.k, &mut p_no_reg);

    let mut p_with_reg = p_no_reg.clone();
    p_with_reg.id = "player_with_reg".to_owned();
    // Mix a conditional Always Regen with an unconditional Always Regen so even partial-fixed
    // splits still sum the unconditional regen bonus cleanly!
    p_with_reg.effects.push(EffectDef {
        id: "cond_regen".to_owned(),
        id_hash: fnv1a_64_nz("cond_regen"),
        on: EventId::Always,
        conds: vec![CondDef {
            read: ReadDef {
                side: 0,
                key: ReadKeyId::Time,
                ..ReadDef::default()
            },
            op: CondOp::Gt,
            value: 999.0,
            ..CondDef::default()
        }],
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::Regen,
                val: 0.10,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    p_with_reg.effects.push(EffectDef {
        id: "always_regen_04".to_owned(),
        id_hash: fnv1a_64_nz("always_regen_04"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::Regen,
                val: 0.04,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    index_effects(&e.k, &mut p_with_reg);

    assert!(
        (effective_regen_bonus(&p_with_reg, &e.k) - 0.04).abs() < 1e-12,
        "effective_regen_bonus must extract unconditional Always Regen (0.04) even alongside conditional Regen"
    );

    let mut boss = base_profile("wave_boss");
    boss.m = 1.0;
    boss.n_body = 0.6;
    boss.n_qi = 1.0;
    boss.boss = true;
    index_effects(&e.k, &mut boss);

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
    let params = TribulationRunParams {
        rest_pulses: 4,
        ..TribulationRunParams::default()
    };
    let r_no = run_tribulation(&p_no_reg, &waves, &params, &k_arc);
    let r_yes = run_tribulation(&p_with_reg, &waves, &params, &k_arc);
    assert!(r_no.survived && r_yes.survived && r_no.waves.len() == 2 && r_yes.waves.len() == 2);
    assert!(
        r_yes.waves[1].start_q > r_no.waves[1].start_q + 0.02,
        "Always Regen must boost Wave 2 start_q carry-over: no={}, yes={}",
        r_no.waves[1].start_q,
        r_yes.waves[1].start_q
    );

    // RC-W1D-01: Unconditional Always NoRegen zeros both regen_base and regen_bonus on carry-over.
    let mut p_no_regen = p_with_reg.clone();
    p_no_regen.id = "player_no_regen".to_owned();
    p_no_regen.effects.push(EffectDef {
        id: "always_no_regen".to_owned(),
        id_hash: fnv1a_64_nz("always_no_regen"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::NoRegen,
                val: 1.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    index_effects(&e.k, &mut p_no_regen);
    assert!(has_unconditional_no_regen(&p_no_regen, &e.k));
    assert_eq!(effective_regen_bonus(&p_no_regen, &e.k), 0.0);

    let r_zero = run_tribulation(&p_no_regen, &waves, &params, &k_arc);
    assert!(r_zero.survived && r_zero.waves.len() == 2);
    let expected_w2_q = (r_zero.waves[0].qi_end / r_zero.waves[0].qi_max).clamp(0.0, 1.0);
    assert!(
        (r_zero.waves[1].start_q - expected_w2_q).abs() < 1e-9,
        "NoRegen must prevent rest-pulse Qi recovery between waves: got={}, expected={expected_w2_q}",
        r_zero.waves[1].start_q
    );

    // RC-W1D-01: Unconditional Always DisableFullSet suppresses `set:*:full` Regen bonuses.
    let mut p_set = p_no_reg.clone();
    p_set.id = "player_full_set_disabled".to_owned();
    p_set.effects.push(EffectDef {
        id: "set:azure_lotus:full".to_owned(),
        id_hash: fnv1a_64_nz("set:azure_lotus:full"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::Regen,
                val: 0.05,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    p_set.effects.push(EffectDef {
        id: "keeper_of_the_shard".to_owned(),
        id_hash: fnv1a_64_nz("keeper_of_the_shard"),
        on: EventId::Always,
        actions: vec![ActionDef {
            verb: VerbId::Mod,
            mod_entries: vec![ModKV {
                key: ModKeyId::DisableFullSet,
                val: 1.0,
            }],
            ..ActionDef::default()
        }],
        ..EffectDef::default()
    });
    index_effects(&e.k, &mut p_set);
    assert_eq!(
        effective_regen_bonus(&p_set, &e.k),
        0.0,
        "DisableFullSet must exclude set:*:full Regen from tribulation carry-over"
    );
}

/// RC-093: Rebalanced `top_end` and `top_end_the_tu` reference fixtures have sound defensive
/// profiles (no vestigial drain ward on `top_end_the_tu`, no 23,328 ward wall / 1.6 body on
/// `top_end`) and calibrate cleanly across all 5 realms.
#[test]
fn rc093_reference_fighters_rebalanced_and_calibrated() {
    let e = env().unwrap_or_else(|err| panic!("env: {err}"));
    let fighters = &e.gd.combat_reference_fighters.fighters;
    let typicals = fighters.get("typical").expect("typical bucket");
    let top_ends = fighters.get("top_end").expect("top_end bucket");
    let the_tus = fighters
        .get("top_end_the_tu")
        .expect("top_end_the_tu bucket");
    assert_eq!(typicals.len(), 5);
    assert_eq!(top_ends.len(), 5);
    assert_eq!(the_tus.len(), 5);

    let compile = |dv: &sim_data::DataVal| {
        let jv = data_val_to_json(dv);
        compile_sim_build_json(&e.k, &jv).expect("compile reference fighter")
    };
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: false,
        track_telemetry: false,
        setup: Setup::default(),
    };

    for r in 0..5 {
        let typ = compile(&typicals[r]);
        let top = compile(&top_ends[r]);
        let tt = compile(&the_tus[r]);

        // Structural invariants for top_end_the_tu: zero vestigial drain ward, real body/phys defence.
        assert_eq!(
            tt.ward_pts, 0.0,
            "top_end_the_tu-r{r} must not carry a vestigial ward"
        );
        assert_eq!(
            tt.drain, 0.0,
            "top_end_the_tu-r{r} must not carry ward drain"
        );
        assert!(
            tt.body_shield >= 1.0,
            "top_end_the_tu-r{r} body_shield >= 1.0"
        );
        assert!(
            tt.resist[e.k.dt_phys as usize] > 0.0,
            "top_end_the_tu-r{r} must carry positive phys resistance"
        );

        // Structural invariants for top_end: balanced body + shield + moderate ward (not 23k wall).
        assert!(
            top.ward_pts > 0.0 && top.ward_pts < 5000.0,
            "top_end-r{r} ward_pts should be realistic (got {})",
            top.ward_pts
        );
        assert!(
            top.n_body > typ.n_body,
            "top_end-r{r} n_body ({}) must exceed typical-r{r} ({})",
            top.n_body,
            typ.n_body
        );
        assert!(top.body_shield > 0.0, "top_end-r{r} must have body_shield");
        assert!(
            !top.shields.is_empty(),
            "top_end-r{r} must have ward shield"
        );

        // Combat calibration: both top-end fixtures beat typical cleanly, and the_tu pays 0 ward Qi.
        let res_top_vs_typ = run_fight(&top, &typ, &e.k, 100 + r as u64, &opt);
        assert_eq!(
            res_top_vs_typ.winner, 0,
            "top_end-r{r} must beat typical-r{r}"
        );
        let res_tt_vs_typ = run_fight(&tt, &typ, &e.k, 200 + r as u64, &opt);
        assert_eq!(
            res_tt_vs_typ.winner, 0,
            "top_end_the_tu-r{r} must beat typical-r{r}"
        );
        assert_eq!(
            res_tt_vs_typ.a_end.ward_paid, 0.0,
            "top_end_the_tu-r{r} must pay 0 ward Qi"
        );

        // Mirror fights remain finite and decisive (no infinite stall).
        let res_top_mirror = run_fight(&top, &top, &e.k, 300 + r as u64, &opt);
        assert!(res_top_mirror.a_end.hp.is_finite() && res_top_mirror.b_end.hp.is_finite());
        assert!(
            res_top_mirror.t_ms <= 90_000,
            "top_end-r{r} mirror should finish well under 90s (got {}ms)",
            res_top_mirror.t_ms
        );
    }
}
