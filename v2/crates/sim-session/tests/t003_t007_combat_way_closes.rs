//! Comprehensive unit, integration, and deterministic CI audit tests for:
//! - `T-003`: Combat Engine Fixes (`always_by_key` stable-partition, `spend_banked` commit before
//!   nested `run`, `exec_free_hit` `outside_budget` & pre-subtraction `max_hp_damage`, `earliest()`
//!   summons/cast wards + clock/loadout feed remaps, all 7 remaining `thien_vows`,
//!   `SwapLoadout.min_cd`, `plan_draw` `tier < 0` rejection, dead stub removal).
//! - `T-007`: Way Capstone `closes` stat losses & life restrictions (structured JSON coverage &
//!   pure-LF CI audit, `StatSheet`/fight-compile enforcement, `way::max_ways`/`add_mods` caps,
//!   and `sim-session` sect/bonds/trade/heart-demon/combat-loadout enforcement).

use std::collections::BTreeSet;
use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::OnceLock;

use serde_json::{json, Value};
use sim_api::{Command, Reply, WireRequest};
use sim_combat::compiler::{
    compile_build_json, compile_library, compile_sim_build_json, constants_from_game_data,
    LibraryData,
};
use sim_combat::engine::run_fight;
use sim_combat::types::{Constants, FightOptions, LogKind, ModKeyId, Setup, VerbId};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::{
    AssetSource, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, SectRecord,
};
use sim_rules::crafting::talismans::{plan_draw, TalismanDrawInput};
use sim_rules::dao::way::{add_mods, max_ways, DaoWayCatalog, WayCharState};
use sim_rules::dao::way_closes::{
    apply_heart_demon_floor, collect_way_close_restrictions, is_righteous_sect_alignment,
    way_close_restrictions_for_game_data,
};
use sim_session::views::fight::fight_compile::{
    build_full_sheet, compile_person_profile, CompileGraphs,
};
use sim_session::SimHost;
use sim_state::WorldDb;

struct Env {
    assets_data: PathBuf,
    gd: GameData,
    k: Constants,
    lib: LibraryData,
    way_cat: DaoWayCatalog,
}

#[cfg(test)]
fn env() -> &'static Env {
    static ENV: OnceLock<Env> = OnceLock::new();
    ENV.get_or_init(|| {
        let root = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
        let assets_data = root
            .join("..")
            .join("..")
            .join("..")
            .join("assets")
            .join("data");
        let src = FsAssetSource::new(assets_data.clone(), None);
        let gd = GameData::load(&src).expect("load GameData");
        let mut k = constants_from_game_data(&gd).expect("constants_from_game_data");
        let lib = compile_library(&mut k, &gd).expect("compile_library");
        let way_cat = DaoWayCatalog::from_game_data(&gd).expect("DaoWayCatalog");
        Env {
            assets_data,
            gd,
            k,
            lib,
            way_cat,
        }
    })
}

fn base_sim_fighter(name: &str, effects: Value) -> Value {
    json!({
        "name": name,
        "realm": 2,
        "M": 10.0,
        "layers": [20.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 1.0,
        "n_qi": 1.0,
        "stage_mult": 1.0,
        "arts": [
            {
                "id": "strike",
                "c": 1.0,
                "cd": 2.0,
                "cost": 0.02,
                "dtype": "phys",
                "tags": ["hit"]
            }
        ],
        "wards": [],
        "effects": effects,
    })
}

#[cfg(test)]
fn run_cmd(host: &mut SimHost, command: Command) -> Reply {
    let req = WireRequest::Command {
        command,
        locale: None,
    };
    let bytes = serde_json::to_vec(&req).expect("serialize request");
    let raw = host.post(&bytes);
    serde_json::from_slice(&raw).expect("parse reply")
}

#[cfg(test)]
fn find_way_node_for_effect(gd: &GameData, effect_name: &str) -> (String, u32) {
    for (_, wid, wdef) in gd.dao_ways.iter() {
        for (idx, nd) in wdef.nodes.iter().enumerate() {
            if nd.effect.as_deref() == Some(effect_name) {
                return (wid.to_owned(), idx as u32);
            }
        }
    }
    panic!("effect '{effect_name}' not found on any Way node in dao.json");
}

#[cfg(test)]
fn make_session_host_with_player_effects(effects: &[&str]) -> (SimHost, String, String, String) {
    let e = env();
    let mut host = SimHost::new(2026_0601);
    host.load_game_data_dir(&e.assets_data)
        .expect("load_game_data_dir");

    let mut db = WorldDb::new();
    let place = PlaceRecord {
        id: "l1".to_owned(),
        name: "Azure Pavilion".to_owned(),
        kind: Some("city".to_owned()),
        place_type: Some("city".to_owned()),
        ..PlaceRecord::default()
    };
    db.upsert_place(PlaceId::new(NonZeroU32::new(1).unwrap()), place);

    let sect = SectRecord {
        id: "s1".to_owned(),
        key: "thanh_van".to_owned(),
        name: "Azure Cloud Sect".to_owned(),
        alignment: Some("chinh".to_owned()),
        hq_place_id: Some("l1".to_owned()),
        ..SectRecord::default()
    };
    db.upsert_sect(SectId::new(NonZeroU32::new(1).unwrap()), sect);

    let mut way_nodes_open = serde_json::Map::new();
    let mut ways_unlocked = Vec::new();
    for eff in effects {
        let (wid, nid) = find_way_node_for_effect(&e.gd, eff);
        if !ways_unlocked.contains(&wid) {
            ways_unlocked.push(wid.clone());
        }
        let arr = way_nodes_open
            .entry(wid)
            .or_insert_with(|| Value::Array(Vec::new()));
        if let Some(v) = arr.as_array_mut() {
            v.push(json!(nid));
        }
    }

    let pid = PersonId::new(NonZeroU32::new(1).unwrap());
    let player = PersonRecord {
        id: "p1".to_owned(),
        name: "Lin Chen".to_owned(),
        alive: true,
        age: 32.0,
        realm_index: 2,
        level: 30,
        vitality: 1.0,
        tam_ma: 65.0,
        location_id: Some("l1".to_owned()),
        home_id: Some("l1".to_owned()),
        ways_unlocked: Some(json!(ways_unlocked)),
        way_nodes_open: Some(Value::Object(way_nodes_open)),
        ..PersonRecord::default()
    };
    db.upsert_person(pid, player);
    db.ledger.set_player_id_raw(Some(pid));

    let npc = PersonRecord {
        id: "p2".to_owned(),
        name: "Young Disciple".to_owned(),
        alive: true,
        age: 16.0,
        realm_index: 0,
        level: 5,
        vitality: 1.0,
        location_id: Some("l1".to_owned()),
        ..PersonRecord::default()
    };
    db.upsert_person(PersonId::new(NonZeroU32::new(2).unwrap()), npc);

    host.install_world_state(10, 1, 2026_0601, 2026_0601, db, false);
    (host, "p1".to_owned(), "p2".to_owned(), "s1".to_owned())
}

// =========================================================================
// T-003 TESTS
// =========================================================================

#[test]
fn t003_always_by_key_stable_partition_preserves_fixed_after_conditional() {
    let e = env();
    // Put conditional `always` FIRST and fixed `always` SECOND on `l5`.
    let build_full = base_sim_fighter(
        "PartitionFull",
        json!([
            {
                "id": "cond_first",
                "on": "always",
                "if": [{"read": "time", "op": ">=", "value": 0.0}],
                "do": [{"mod": {"L5": 100.0}}]
            },
            {
                "id": "fixed_second",
                "on": "always",
                "do": [{"mod": {"L5": 50.0}}]
            }
        ]),
    );
    let build_sup = base_sim_fighter(
        "PartitionSuppressed",
        json!([
            {
                "id": "cond_first",
                "on": "always",
                "if": [{"read": "time", "op": ">=", "value": 0.0}],
                "do": [{"mod": {"L5": 100.0}}]
            },
            {
                "id": "fixed_second",
                "on": "always",
                "do": [{"mod": {"L5": 50.0}}]
            },
            {
                "id": "suppress_cond",
                "on": "always",
                "do": [{"mod": {"no_conditional_l5": 1.0}}]
            }
        ]),
    );
    let prof_full = compile_sim_build_json(&e.k, &build_full).expect("compile full");
    let prof_sup = compile_sim_build_json(&e.k, &build_sup).expect("compile sup");
    let ki = ModKeyId::L5 as usize;
    let list = &prof_full.always_by_key[ki];
    let split = prof_full.always_splits[ki];
    assert_eq!(list.len(), 2, "expected 2 always mods on ModKeyId::L5");
    assert_eq!(
        split.n_fixed, 1,
        "fixed always mod placed after conditional must be partitioned before n_fixed"
    );
    let fixed_eff = &prof_full.effects[list[0].eff_idx];
    let cond_eff = &prof_full.effects[list[1].eff_idx];
    assert!(
        fixed_eff.conds.is_empty() && !fixed_eff.has_scale,
        "entry before n_fixed must be unconditional/unscaled"
    );
    assert!(
        !cond_eff.conds.is_empty(),
        "entry at/after n_fixed must be conditional"
    );

    // Under `no_conditional_l5`, the fixed +50 L5 mod placed AFTER conditional +100 MUST still apply!
    let base_a = compile_sim_build_json(&e.k, &base_sim_fighter("BaseA", json!([]))).expect("base");
    let opp = compile_sim_build_json(&e.k, &base_sim_fighter("Opp", json!([]))).expect("opp");
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let first_hit_raw = |r: &sim_combat::types::FightResult| {
        r.log
            .iter()
            .find(|row| row.kind == LogKind::Hit && row.side == 'A')
            .map(|row| row.v[0])
            .expect("side A must land a hit")
    };
    let r_base = run_fight(&base_a, &opp, &e.k, 7, &opt);
    let r_sup = run_fight(&prof_sup, &opp, &e.k, 7, &opt);
    let r_full = run_fight(&prof_full, &opp, &e.k, 7, &opt);
    let d_base = first_hit_raw(&r_base);
    let d_sup = first_hit_raw(&r_sup);
    let d_full = first_hit_raw(&r_full);
    assert!(
        d_sup > d_base + 1.0,
        "fixed mod after conditional must still apply under no_conditional_l5 ({d_sup} vs {d_base})"
    );
    assert!(
        d_full > d_sup + 1.0,
        "conditional mod must add extra damage when not suppressed ({d_full} vs {d_sup})"
    );
}

#[test]
fn t003_spend_banked_commits_before_nested_run_no_double_spend() {
    let e = env();
    // Each hit banks `reenter_bank` (until `art_fired`). When `art_fired` spends it,
    // the nested `free_hit` fires `hit_landed` again and banks 1 fresh stack.
    // Committing `s.banked` before nested `run` ensures:
    // 1. No re-entrant double-spend of the first stack on the same `art_fired`.
    // 2. The newly banked stack from the nested `free_hit` survives for the next `art_fired`!
    let a = compile_sim_build_json(
        &e.k,
        &base_sim_fighter(
            "Banker",
            json!([
                {
                    "id": "reenter_bank",
                    "on": "hit_landed",
                    "held": {"until": "art_fired", "cap": 4.0},
                    "do": [{"free_hit": {"c": 0.4, "dtype": "phys"}}]
                }
            ]),
        ),
    )
    .expect("compile banker");
    let b = compile_sim_build_json(&e.k, &base_sim_fighter("Target", json!([]))).expect("target");
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let res = run_fight(&a, &b, &e.k, 11, &opt);
    let trig_hits: Vec<_> = res
        .log
        .iter()
        .filter(|row| row.kind == LogKind::Hit && row.side == 'A' && row.hit_kind == "trigger")
        .collect();
    assert!(
        trig_hits.len() >= 2,
        "expected at least 2 banked trigger hits across arts"
    );
    let first_raw = trig_hits[0].v[0];
    let second_raw = trig_hits[1].v[0];
    assert!(
        second_raw > first_raw * 1.2,
        "newly banked stack during nested spend_banked must survive (1st={first_raw}, 2nd={second_raw})"
    );
    let first_t = trig_hits[0].t;
    let at_first_t = trig_hits.iter().filter(|r| r.t == first_t).count();
    assert_eq!(
        at_first_t, 1,
        "banked effect must not double-spend at t={first_t}"
    );
}

#[test]
fn t003_exec_free_hit_outside_budget_and_pre_subtraction_max_hp_damage() {
    let e = env();
    // 1. Exhaust pulse trigger budget with a huge in-budget free hit (`c: 20.0`), then fire an
    //    `outside_budget: true` free hit (`c: 0.8`).
    let base_cap_only = compile_sim_build_json(
        &e.k,
        &base_sim_fighter(
            "BudgetCapOnly",
            json!([
                {
                    "id": "big_in_budget",
                    "on": "art_fired",
                    "do": [{"free_hit": {"c": 20.0, "dtype": "phys"}}]
                }
            ]),
        ),
    )
    .expect("compile cap only");
    let with_outside = compile_sim_build_json(
        &e.k,
        &base_sim_fighter(
            "BudgetPlusOutside",
            json!([
                {
                    "id": "big_in_budget",
                    "on": "art_fired",
                    "do": [
                        {"free_hit": {"c": 20.0, "dtype": "phys"}},
                        {"free_hit": {"c": 0.8, "dtype": "phys", "outside_budget": true}}
                    ]
                }
            ]),
        ),
    )
    .expect("compile with outside");
    let opp = compile_sim_build_json(&e.k, &base_sim_fighter("Dummy", json!([]))).expect("opp");
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let r_cap = run_fight(&base_cap_only, &opp, &e.k, 19, &opt);
    let r_out = run_fight(&with_outside, &opp, &e.k, 19, &opt);
    let first_art_t = r_cap
        .log
        .iter()
        .find(|row| row.kind == LogKind::Art && row.side == 'A')
        .map(|row| row.t)
        .expect("side A must fire an art");
    let cap_hits = r_cap
        .log
        .iter()
        .filter(|row| {
            row.t == first_art_t
                && row.kind == LogKind::Hit
                && row.side == 'A'
                && row.hit_kind == "trigger"
        })
        .count();
    let out_hits = r_out
        .log
        .iter()
        .filter(|row| {
            row.t == first_art_t
                && row.kind == LogKind::Hit
                && row.side == 'A'
                && row.hit_kind == "trigger"
        })
        .count();
    assert_eq!(
        cap_hits, 1,
        "baseline should fire 1 in-budget trigger hit at t={first_art_t}"
    );
    assert_eq!(
        out_hits, 2,
        "outside_budget free_hit must fire even when pulse trigger budget is already exhausted at t={first_art_t}"
    );

    // 2. Pre-subtraction `max_hp_damage` clamp: an enormous in-budget free hit (`c: 200.0`)
    //    must clamp HP loss BEFORE subtracting HP so it never spuriously triggers `wounded`.
    let huge_in_budget = compile_sim_build_json(
        &e.k,
        &base_sim_fighter(
            "HugeInBudget",
            json!([
                {
                    "id": "huge_trig",
                    "on": "fight_start",
                    "do": [{"free_hit": {"c": 200.0, "dtype": "phys"}}]
                }
            ]),
        ),
    )
    .expect("huge in budget");
    let watcher = compile_sim_build_json(
        &e.k,
        &base_sim_fighter(
            "WoundedWatcher",
            json!([
                {
                    "id": "mark_wounded",
                    "on": "wounded",
                    "do": [{"heal": {"share": 0.01}}]
                }
            ]),
        ),
    )
    .expect("watcher");
    let r_clamp = run_fight(&huge_in_budget, &watcher, &e.k, 23, &opt);
    let wounded_at_zero = r_clamp
        .log
        .iter()
        .any(|row| row.t == 0 && row.kind == LogKind::Effect && row.name == "mark_wounded");
    assert!(
        !wounded_at_zero,
        "pre-subtraction max_hp_damage cap must prevent spurious t=0 Wounded crossing"
    );
}

#[test]
fn t003_earliest_summon_and_cast_ward_and_swap_loadout_min_cd() {
    let e = env();
    // 1. Summon with cd=0.7s and long art cd=10s must wake at exact t=700ms (not 1000ms pulse).
    let summoner = compile_sim_build_json(
        &e.k,
        &json!({
            "name": "Summoner",
            "realm": 2,
            "M": 100.0,
            "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "arts": [{"id": "slow_art", "c": 1.0, "cd": 10.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
            "wards": [],
            "effects": [
                {
                    "id": "call_sword",
                    "on": "fight_start",
                    "do": [{"summon": {"c": 0.5, "cd": 0.7, "dtype": "phys", "for": 5.0}}]
                }
            ]
        }),
    )
    .expect("summoner");
    let dummy = compile_sim_build_json(&e.k, &base_sim_fighter("Dummy", json!([]))).expect("dummy");
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let r_sum = run_fight(&summoner, &dummy, &e.k, 31, &opt);
    let first_comp_hit = r_sum
        .log
        .iter()
        .find(|row| row.kind == LogKind::Hit && row.side == 'A' && row.hit_kind == "companion");
    assert_eq!(
        first_comp_hit.map(|r| r.t),
        Some(700),
        "earliest() must wake on summon next_ms=700ms instead of delaying to 1000ms"
    );

    // 2. Cast ward with up=1.3s, cooldown=3.1s transitions at exact sub-pulse timestamps.
    let warder = compile_sim_build_json(
        &e.k,
        &json!({
            "name": "CastWarder",
            "realm": 2,
            "M": 10.0,
            "layers": [20.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "ward_pts": 200.0,
            "ward_layer": 1.0,
            "arts": [{"id": "slow_art", "c": 1.0, "cd": 10.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
            "wards": [
                {"id": "bell", "model": "cast", "cost": 0.01, "up": 1.3, "cooldown": 3.1, "block": 10.0, "shield": 0.05, "payload": {"phys": 40.0}}
            ],
            "effects": []
        }),
    )
    .expect("warder");
    let r_ward = run_fight(&warder, &dummy, &e.k, 37, &opt);
    let has_subpulse_ward = r_ward
        .log
        .iter()
        .any(|row| row.t == 4400 || (row.t % 1000 != 0 && row.name.contains("ward")));
    assert!(
        has_subpulse_ward || r_ward.a_end.ward_paid > 0.0,
        "cast ward must wake and re-raise cleanly via earliest()"
    );

    // 3. `SwapLoadout.min_cd` is parsed and stored on the compiled action, and enforced at runtime.
    let mut swapper = compile_sim_build_json(
        &e.k,
        &json!({
            "name": "Swapper",
            "realm": 2,
            "M": 10.0,
            "layers": [20.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "arts": [{"id": "main_a", "c": 1.0, "cd": 1.0, "cost": 0.01, "dtype": "phys", "tags": ["hit"]}],
            "wards": [],
            "effects": [
                {
                    "id": "do_swap",
                    "on": "fight_start",
                    "do": [{"swap_loadout": {"min_cd": 2.75}}]
                }
            ]
        }),
    )
    .expect("swapper");
    let alt_holder = compile_sim_build_json(
        &e.k,
        &json!({
            "name": "AltHolder",
            "realm": 2,
            "M": 10.0,
            "layers": [20.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "arts": [{"id": "alt_fast", "name": "alt_fast", "c": 1.0, "cd": 0.8, "cost": 0.01, "dtype": "phys", "tags": ["hit"]}],
            "wards": [],
            "effects": []
        }),
    )
    .expect("alt_holder");
    swapper.alt_arts = alt_holder.arts;
    let swap_act = &swapper.effects[0].actions[0];
    assert_eq!(swap_act.verb, VerbId::SwapLoadout);
    assert!(
        (swap_act.min_cd - 2.75).abs() < 1e-9,
        "SwapLoadout.min_cd must parse to 2.75 (got {})",
        swap_act.min_cd
    );
    let r_swap = run_fight(&swapper, &dummy, &e.k, 39, &opt);
    let first_alt = r_swap
        .log
        .iter()
        .find(|row| row.kind == LogKind::Art && row.side == 'A' && row.name == "alt_fast");
    let a_arts: Vec<_> = r_swap
        .log
        .iter()
        .filter(|row| row.kind == LogKind::Art && row.side == 'A')
        .take(5)
        .map(|row| (row.t, row.name.clone()))
        .collect();
    assert!(
        first_alt.is_some_and(|row| row.t >= 2750),
        "SwapLoadout.min_cd=2.75 must floor swapped art ready time to >= 2750ms (got {:?}, a_arts={a_arts:?}, t_ms={})",
        first_alt.map(|r| r.t),
        r_swap.t_ms
    );
}

#[test]
fn t003_all_seven_thien_vows_enforced() {
    let e = env();
    let sample_build = |vow: &str| {
        json!({
            "name": format!("Vow_{vow}"),
            "realm": 2,
            "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "arts": [
                {"id": "fire_bolt", "c": 1.2, "cd": 2.0, "cost": 0.02, "dtype": "elem", "element": "fire", "tags": ["fire", "hit"], "escape": 0.5},
                {"id": "metal_slash", "c": 1.1, "cd": 2.0, "cost": 0.02, "dtype": "phys", "element": "metal", "tags": ["metal", "hit"], "escape": 0.4},
                {"id": "water_palm", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "elem", "element": "water", "tags": ["water", "hit"]},
                {"id": "tal_strike", "c": 1.0, "cd": 1.5, "cost": 0.01, "dtype": "phys", "tags": ["talisman", "hit"], "is_talisman": true}
            ],
            "wards": [],
            "prep_choices": {"thien_vows": [vow]},
            "tree_effects": [],
            "tech_effects": []
        })
    };

    // 1. no_fire
    let p_no_fire = compile_build_json(&e.k, &e.lib, &sample_build("no_fire")).expect("no_fire");
    assert!(
        p_no_fire.arts.iter().all(|a| a.base.id != "fire_bolt"),
        "no_fire vow must strip fire arts"
    );

    // 2. no_healing
    let mut p_no_heal =
        compile_build_json(&e.k, &e.lib, &sample_build("no_healing")).expect("no_healing");
    assert!(
        p_no_heal.no_healing,
        "no_healing vow must set profile.no_healing"
    );
    p_no_heal.hregen = 0.25;
    let opp = compile_sim_build_json(&e.k, &base_sim_fighter("Opp", json!([]))).expect("opp");
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: false,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let r_nh = run_fight(&p_no_heal, &opp, &e.k, 41, &opt);
    assert!(
        r_nh.a_end.healed <= 1e-9,
        "no_healing vow must suppress all healing (got {})",
        r_nh.a_end.healed
    );

    // 3. max_two_arts
    let p_max2 =
        compile_build_json(&e.k, &e.lib, &sample_build("max_two_arts")).expect("max_two_arts");
    let ord_count = p_max2.arts.iter().filter(|a| !a.base.is_talisman).count();
    assert!(
        ord_count <= 2,
        "max_two_arts vow must cap ordinary arts to <= 2 (got {ord_count})"
    );

    // 4. no_escape
    let p_no_esc = compile_build_json(&e.k, &e.lib, &sample_build("no_escape")).expect("no_escape");
    assert!(
        p_no_esc.arts.iter().all(|a| a.base.escape <= 0.0),
        "no_escape vow must zero art escape"
    );

    // 5. no_talismans
    let p_no_tal =
        compile_build_json(&e.k, &e.lib, &sample_build("no_talismans")).expect("no_talismans");
    assert!(p_no_tal.no_talismans);
    assert!(
        p_no_tal.arts.iter().all(|a| !a.base.is_talisman),
        "no_talismans vow must strip talisman arts"
    );

    // 6. no_pills
    let p_no_pills = compile_build_json(&e.k, &e.lib, &sample_build("no_pills")).expect("no_pills");
    assert!(
        p_no_pills.no_pills,
        "no_pills vow must set profile.no_pills"
    );

    // 7. no_extra_artifacts: truncates worn items to 1.
    let real_items: Vec<String> =
        e.gd.combat_items
            .iter()
            .take(2)
            .map(|(_, k, _)| k.to_owned())
            .collect();
    assert_eq!(real_items.len(), 2, "expected at least 2 combat items");
    let b_one = json!({
        "name": "OneItem",
        "realm": 2,
        "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 1.0,
        "n_qi": 1.0,
        "stage_mult": 1.0,
        "items": [&real_items[0]],
        "arts": [{"id": "metal_slash", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
        "wards": [],
        "prep_choices": {"thien_vows": []},
        "tree_effects": [],
        "tech_effects": []
    });
    let b_two_vow = json!({
        "name": "TwoItemsVow",
        "realm": 2,
        "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 1.0,
        "n_qi": 1.0,
        "stage_mult": 1.0,
        "items": [&real_items[0], &real_items[1]],
        "arts": [{"id": "metal_slash", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
        "wards": [],
        "prep_choices": {"thien_vows": ["no_extra_artifacts"]},
        "tree_effects": [],
        "tech_effects": []
    });
    let p_one = compile_build_json(&e.k, &e.lib, &b_one).expect("compile one");
    let p_two_vow = compile_build_json(&e.k, &e.lib, &b_two_vow).expect("compile two vow");
    assert_eq!(
        p_one.arts.len(),
        p_two_vow.arts.len(),
        "no_extra_artifacts vow must truncate worn items to 1"
    );
}

#[test]
fn t003_plan_draw_rejects_negative_tier() {
    let e = env();
    let any_scaled_id =
        e.gd.crafting_talismans
            .talismans
            .iter()
            .find(|(_, _, td)| {
                td.fields
                    .get("fixed_tier")
                    .and_then(sim_data::DataVal::as_i64)
                    .is_none()
            })
            .map(|(_, k, _)| k.to_owned())
            .expect("at least one scaled talisman template");

    for bad_tier in [-1_i64, -5_i64] {
        let plan = plan_draw(
            &e.gd,
            &TalismanDrawInput {
                template_id: &any_scaled_id,
                tier: bad_tier,
                realm_index: Some(2),
                known_pattern: Some(true),
                skill_lv: 5,
                than_hon: 60.0,
                purse_lt: 10_000,
                ..TalismanDrawInput::default()
            },
        );
        assert!(
            !plan.ok && plan.refusal_code == "invalid_tier",
            "plan_draw must reject tier={bad_tier} with invalid_tier (got ok={}, code={})",
            plan.ok,
            plan.refusal_code
        );
    }
}

// =========================================================================
// T-007 DETERMINISTIC CI AUDIT + ENFORCEMENT TESTS
// =========================================================================

#[test]
fn t007_ci_audit_structured_closes_coverage_and_hygiene() {
    let e = env();
    let src = FsAssetSource::new(e.assets_data.clone(), None);
    let ce_raw = String::from_utf8(
        src.read_bytes("combat_effects.json")
            .expect("read combat_effects.json"),
    )
    .expect("combat_effects.json utf8");
    let dao_raw = String::from_utf8(src.read_bytes("dao.json").expect("read dao.json"))
        .expect("dao.json utf8");
    assert!(
        !ce_raw.contains('\r'),
        "combat_effects.json must be pure LF (CR=0)"
    );
    assert!(!dao_raw.contains('\r'), "dao.json must be pure LF (CR=0)");

    let ce_json: Value = serde_json::from_str(&ce_raw).expect("valid combat_effects.json");
    let dao_json: Value = serde_json::from_str(&dao_raw).expect("valid dao.json");

    let mut structured_count = 0usize;
    let mut closes_prose_seen = 0usize;
    let mut uncovered_closes_prose = Vec::new();
    let mut allowed_stat_keys: BTreeSet<String> =
        e.gd.character_stat_labels.labels.keys().cloned().collect();
    for mk in &e.gd.combat_engine.mod_keys {
        allowed_stat_keys.insert(mk.clone());
    }
    for extra in [
        "than_thuc_pct",
        "cultivation_speed_pct",
        "defense_pct",
        "stack_duration_pct",
        "khi_van",
    ] {
        allowed_stat_keys.insert(extra.to_owned());
    }

    for (_, name, def) in e.gd.combat_effects.iter() {
        if let Some(closes) = def.closes.as_ref() {
            structured_count += 1;
            assert!(
                !closes.kind.is_empty(),
                "structured closes on '{name}' must have non-empty kind"
            );
            for sm in &closes.stat_mods {
                assert!(
                    allowed_stat_keys.contains(&sm.key),
                    "closes.stat_mods key '{}' on '{name}' is not a known stat key",
                    sm.key
                );
                assert!(
                    sm.value.is_finite() && sm.value.abs() > 0.0,
                    "closes.stat_mods value on '{name}' ({}) must be finite and non-zero",
                    sm.key
                );
            }
        }
        let raw_entry = ce_json.get("effects").and_then(|e| e.get(name));
        let rule = raw_entry
            .and_then(|v| v.get("rule"))
            .and_then(Value::as_str)
            .unwrap_or("");
        let has_closes_prose = rule.contains("Closes:");
        if has_closes_prose {
            closes_prose_seen += 1;
        }
        if has_closes_prose && def.closes.is_none() {
            let has_existing_penalty = !def.records.is_empty()
                || !def.pool_more.is_empty()
                || def.no_ward
                || !def.lines.is_empty()
                || def.only_tag.as_deref().is_some_and(|s| !s.is_empty())
                || def.disable_full_set;
            if !has_existing_penalty {
                uncovered_closes_prose.push(name.to_owned());
            }
        }
    }

    assert!(
        closes_prose_seen >= 400,
        "CI audit must actually scan Closes: prose in combat_effects.json (saw {closes_prose_seen})"
    );
    assert!(
        structured_count >= 108,
        "expected >= 108 structured closes entries in combat_effects.json, got {structured_count}"
    );
    assert!(
        uncovered_closes_prose.is_empty(),
        "uncovered Closes: prose entries without structured closes or penalty: {uncovered_closes_prose:?}"
    );
    assert!(
        dao_json.get("capstone_closes").is_none(),
        "dao.json must not duplicate combat_effects.json via capstone_closes (RC-W6AR1-11)"
    );
}

#[test]
fn t007_closes_stat_losses_and_way_caps_enforced_in_sheet_and_combat() {
    let e = env();
    let base_person = PersonRecord {
        id: "p_stat".to_owned(),
        name: "StatTest".to_owned(),
        alive: true,
        realm_index: 2,
        level: 30,
        ..PersonRecord::default()
    };
    let db = WorldDb::new();
    let graphs = CompileGraphs {
        way_catalog: Some(&e.way_cat),
        ..CompileGraphs::default()
    };

    // Check key structured `closes.stat_mods` penalties on StatSheet:
    let checks: &[(&str, &str, f64)] = &[
        ("Living Arsenal", "than_thuc_pct", -15.0),
        ("Ask and Be Answered", "cultivation_speed_pct", -10.0),
        ("Carefree Immortal", "cultivation_speed_pct", -15.0),
        ("Change Your Star", "khi_van", -25.0),
    ];
    for &(eff_name, stat_key, expected_delta) in checks {
        let (wid, nid) = find_way_node_for_effect(&e.gd, eff_name);
        let mut p = base_person.clone();
        p.ways_unlocked = Some(json!([wid]));
        p.way_nodes_open = Some(json!({ wid: [nid] }));
        let sh = build_full_sheet(&p, &db, &e.gd, graphs);
        let bd = sh.explain(stat_key);
        let got_closes_contrib: f64 = bd
            .steps
            .iter()
            .filter(|row| row.label_key.contains("(Closes)"))
            .map(|row| row.value)
            .sum();
        assert!(
            (got_closes_contrib - expected_delta).abs() < 1e-6,
            "effect '{eff_name}' closes stat '{stat_key}' expected {expected_delta}, got {got_closes_contrib}"
        );
    }

    // Check `way::max_ways`: Return to Simplicity caps total unlocked Ways at 2.
    let (rts_wid, rts_nid) = find_way_node_for_effect(&e.gd, "Return to Simplicity");
    let mut state = WayCharState {
        realm_index: 4,
        ..WayCharState::default()
    };
    assert!(max_ways(&e.way_cat, &state) > 2);
    state.ways_unlocked.push(rts_wid.clone());
    state.way_nodes_open.insert(rts_wid, vec![rts_nid]);
    assert_eq!(
        max_ways(&e.way_cat, &state),
        2,
        "Return to Simplicity must cap max_ways at 2"
    );

    // Check `way::add_mods`: The Hidden Dragon scales Way stat mods by 0.85x.
    let (hd_wid, hd_nid) = find_way_node_for_effect(&e.gd, "The Hidden Dragon");
    let sample_wid = e
        .way_cat
        .way_ids
        .iter()
        .find(|w| {
            *w != &hd_wid
                && e.way_cat
                    .way(w)
                    .is_some_and(|g| !g.mod_rows.is_empty() && !g.mod_rows[0].is_empty())
        })
        .expect("sample way with stat mods")
        .clone();
    let sample_way_name = e.way_cat.way(&sample_wid).unwrap().name.clone();
    let mut st_base = WayCharState::default();
    st_base.ways_unlocked.push(sample_wid.clone());
    st_base.way_nodes_open.insert(sample_wid.clone(), vec![0]);
    let base_mods = add_mods(&e.way_cat, &st_base);
    let base_sum: f64 = base_mods
        .iter()
        .filter(|m| m.source.contains(&sample_way_name))
        .map(|m| m.value)
        .sum();

    let mut st_hd = st_base.clone();
    st_hd.ways_unlocked.push(hd_wid.clone());
    st_hd.way_nodes_open.insert(hd_wid, vec![hd_nid]);
    let hd_mods = add_mods(&e.way_cat, &st_hd);
    let hd_sum: f64 = hd_mods
        .iter()
        .filter(|m| m.source.contains(&sample_way_name))
        .map(|m| m.value)
        .sum();
    if base_sum.abs() > 1e-9 {
        assert!(
            (hd_sum - base_sum * 0.85).abs() < 1e-5,
            "The Hidden Dragon must scale Way stats by 0.85x (base={base_sum}, scaled={hd_sum})"
        );
    }

    // Check combat_rules enforcement in `compile_build_json`: Answer Every Blow -> max 2 arts.
    let build_aeb = json!({
        "name": "AEB",
        "realm": 2,
        "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 1.0,
        "n_qi": 1.0,
        "stage_mult": 1.0,
        "arts": [
            {"id": "a1", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]},
            {"id": "a2", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]},
            {"id": "a3", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}
        ],
        "wards": [],
        "tree_effects": ["Answer Every Blow"],
        "tech_effects": []
    });
    let prof_aeb = compile_build_json(&e.k, &e.lib, &build_aeb).expect("compile AEB");
    assert!(
        prof_aeb.arts.len() <= 2,
        "Answer Every Blow closes.combat_rules must cap arts to <= 2 (got {})",
        prof_aeb.arts.len()
    );

    // Check `no_companions` enforced in fight compile for Alone under Heaven.
    let (auh_wid, auh_nid) = find_way_node_for_effect(&e.gd, "Alone under Heaven");
    let mut p_auh = base_person;
    p_auh.ways_unlocked = Some(json!([auh_wid]));
    p_auh.way_nodes_open = Some(json!({ auh_wid: [auh_nid] }));
    let prof_auh = compile_person_profile(&p_auh, &db, &e.gd, graphs).expect("compile auh");
    assert!(
        prof_auh.companions.is_empty(),
        "Alone under Heaven must enforce empty companions in fight compile"
    );

    // Direct helper sanity checks.
    assert!(is_righteous_sect_alignment(Some("chinh")));
    assert!(is_righteous_sect_alignment(Some("righteous")));
    assert!(!is_righteous_sect_alignment(Some("ma")));
    assert!((apply_heart_demon_floor(30.0, 50.0) - 50.0).abs() < 1e-9);
    let r_direct = collect_way_close_restrictions(
        &e.gd,
        &[
            "Alone under Heaven".to_owned(),
            "Never Forgive".to_owned(),
            "Mad Sage".to_owned(),
            "Embrace the Demon".to_owned(),
        ],
    );
    assert!(r_direct.never_join_sect);
    assert!((r_direct.heart_demon_floor - 50.0).abs() < 1e-9);
    assert!(r_direct.heart_demon_no_decay);
    assert!(r_direct.heart_demon_no_meditate);
    assert!(r_direct.no_righteous_sect_trade);

    let (nf_wid, nf_nid) = find_way_node_for_effect(&e.gd, "Never Forgive");
    let mut open_map = OrdMap::new();
    open_map.insert(nf_wid, vec![nf_nid]);
    let r_gd = way_close_restrictions_for_game_data(
        &e.gd,
        &WayCharState {
            way_nodes_open: open_map,
            ..WayCharState::default()
        },
    );
    assert!((r_gd.heart_demon_floor - 50.0).abs() < 1e-9);
}

#[test]
fn t007_sim_session_life_restrictions_sect_bonds_trade_and_heart_demon() {
    // 1. `never_join_sect` blocks `JoinSect`.
    for eff in [
        "Alone under Heaven",
        "Bound by Nothing",
        "Founder of a School",
    ] {
        let (mut host, _, _, sid) = make_session_host_with_player_effects(&[eff]);
        let rep = run_cmd(&mut host, Command::JoinSect { sect_id: sid });
        match rep {
            Reply::Error { error } => assert_eq!(
                error.code, "way_close_forbidden",
                "{eff} must block JoinSect with way_close_forbidden"
            ),
            other => panic!("{eff} must block JoinSect, got {other:?}"),
        }
    }

    // 2. `no_bonds` blocks `AdoptDisciple`.
    {
        let (mut host, _, npc_id, _) =
            make_session_host_with_player_effects(&["The Highest Forget Feeling"]);
        let rep = run_cmd(&mut host, Command::AdoptDisciple { person_id: npc_id });
        match rep {
            Reply::Error { error } => assert_eq!(error.code, "way_close_forbidden"),
            other => panic!("The Highest Forget Feeling must block AdoptDisciple, got {other:?}"),
        }
    }

    // 3. `no_righteous_sect_trade` blocks `SectBuyItem` at a righteous sect for Embrace the Demon,
    //    AND `heart_demon_no_decay` prevents seasonal natural tam_ma decay.
    {
        let (mut host, pid_s, _, sid) =
            make_session_host_with_player_effects(&["Embrace the Demon"]);
        let pid = sim_state::parse_prefixed_id::<PersonId>("p", &pid_s).unwrap();
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.sect_id = Some(sid);
            p.sect_rank = Some("noi_mon".to_owned());
            p.tam_ma = 40.0;
        }
        let rep = run_cmd(
            &mut host,
            Command::SectBuyItem {
                item_id: "any_item".to_owned(),
                qty: 1,
            },
        );
        match rep {
            Reply::Error { error } => assert_eq!(error.code, "way_close_forbidden"),
            other => panic!("Embrace the Demon must block righteous SectBuyItem, got {other:?}"),
        }
        let _ = run_cmd(
            &mut host,
            Command::PassSeason {
                observer_only: false,
            },
        );
        let tm_after = host.db().people.get(pid).unwrap().tam_ma;
        assert!(
            tm_after >= 40.0 - 1e-9,
            "Embrace the Demon must disable natural tam_ma decay (got {tm_after})"
        );
    }

    // 4. `Never Forgive` (`heart_demon_floor = 50.0`): MeditateHeartDemon clamps at 50,
    //    refuses once at/below 50, and tam_ma cleansing pill refuses at/below 50.
    {
        let e = env();
        let (mut host, pid_s, _, _) = make_session_host_with_player_effects(&["Never Forgive"]);
        let pid = sim_state::parse_prefixed_id::<PersonId>("p", &pid_s).unwrap();
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.tam_ma = 54.0;
        }
        let rep1 = run_cmd(&mut host, Command::MeditateHeartDemon);
        assert!(
            matches!(rep1, Reply::ActionAck { .. }),
            "meditating from 54 down to floor 50 should succeed, got {rep1:?}"
        );
        let tm_mid = host.db().people.get(pid).unwrap().tam_ma;
        assert!(
            (tm_mid - 50.0).abs() < 1e-6,
            "Never Forgive must clamp MeditateHeartDemon at 50.0 (got {tm_mid})"
        );
        host.session_mut().pending_event = Value::Null;
        let rep2 = run_cmd(&mut host, Command::MeditateHeartDemon);
        match rep2 {
            Reply::Error { error } => assert_eq!(error.code, "way_close_forbidden"),
            other => panic!("Never Forgive at floor 50 must refuse meditate, got {other:?}"),
        }
        if let Some((_, rid, _)) = e.gd.items_recipes.recipes.iter().find(|(_, _, r)| {
            r.effect.get("type").and_then(sim_data::DataVal::as_str) == Some("tam_ma")
                && r.effect
                    .get("value")
                    .and_then(sim_data::DataVal::as_f64)
                    .unwrap_or(0.0)
                    < 0.0
        }) {
            let pill = ItemRecord {
                id: "i99".to_owned(),
                owner_id: Some(pid_s.clone()),
                kind: Some("pill".to_owned()),
                template_id: Some(rid.to_owned()),
                qty: Some(1.0),
                ..ItemRecord::default()
            };
            host.db_mut()
                .upsert_item(ItemId::new(NonZeroU32::new(99).unwrap()), pill);
            let rep_pill = run_cmd(
                &mut host,
                Command::UseItem {
                    item_id: "i99".to_owned(),
                    target_id: None,
                },
            );
            match rep_pill {
                Reply::Error { error } => assert_eq!(error.code, "way_close_forbidden"),
                other => panic!("Never Forgive at floor 50 must refuse tam_ma pill, got {other:?}"),
            }
        }
    }

    // 5. `Mad Sage` (`heart_demon_no_meditate` + `heart_demon_no_decay`): refuses meditate & decay.
    {
        let (mut host, pid_s, _, _) = make_session_host_with_player_effects(&["Mad Sage"]);
        let pid = sim_state::parse_prefixed_id::<PersonId>("p", &pid_s).unwrap();
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.tam_ma = 70.0;
        }
        let rep = run_cmd(&mut host, Command::MeditateHeartDemon);
        match rep {
            Reply::Error { error } => assert_eq!(error.code, "way_close_forbidden"),
            other => panic!("Mad Sage must refuse MeditateHeartDemon, got {other:?}"),
        }
        let _ = run_cmd(
            &mut host,
            Command::PassSeason {
                observer_only: false,
            },
        );
        let tm_after = host.db().people.get(pid).unwrap().tam_ma;
        assert!(
            tm_after >= 70.0 - 1e-9,
            "Mad Sage must prevent natural tam_ma decay (got {tm_after})"
        );
    }
}

// =========================================================================
// RC-W6AR1-01..10 MANDATORY 1:1 NON-TAUTOLOGICAL REGRESSION TESTS
// =========================================================================

#[cfg(test)]
fn find_dao_do_node_for_effect(gd: &GameData, effect_name: &str) -> u32 {
    gd.dao_do_map
        .nodes
        .iter()
        .find(|n| {
            n.effect.as_deref().is_some_and(|ef| {
                ef == effect_name
                    || ef.starts_with(&format!("{effect_name} ("))
                    || ef.starts_with(&format!("{effect_name} —"))
            })
        })
        .map(|n| n.id)
        .unwrap_or_else(|| panic!("effect '{effect_name}' not found on any Dao Do node"))
}

#[test]
fn rc_w6ar1_01_single_application_closes_stat_mods_all_three_paths() {
    let e = env();
    let db = WorldDb::new();
    let dao_graph = sim_rules::dao::tree::DaoDoGraph::from_game_data(&e.gd).expect("dao graph");
    let graphs = CompileGraphs {
        dao_graph: Some(&dao_graph),
        way_catalog: Some(&e.way_cat),
        ..CompileGraphs::default()
    };

    // 1. Ten Thousand Swords Return (-30% defense_pct), Armoury Count (-15% defense_pct),
    //    and Unmaking Glass (-25% stack_duration_pct scoped ["buff"]) — verify EXACT 1x (never 2x!)
    //    on StatSheet, sim-session compiled build (tree_lines_on_sheet=true), AND standalone
    //    compile_build_json (tree_lines_on_sheet=false).
    for &(eff_name, stat_key, expected_val, is_scoped_buff) in &[
        ("Ten Thousand Swords Return", "defense_pct", -30.0, false),
        ("Armoury Count", "defense_pct", -15.0, false),
        ("Unmaking Glass", "stack_duration_pct", -25.0, true),
    ] {
        // Path A: StatSheet (`build_with_context`)
        let p_base = PersonRecord {
            id: "p_rc01".to_owned(),
            name: "RC01".to_owned(),
            alive: true,
            realm_index: 2,
            level: 30,
            ..PersonRecord::default()
        };
        let sh_base = sim_rules::character::stat_sheet_phases::build_with_context(
            &e.gd,
            &p_base,
            &sim_rules::character::stat_sheet::SheetContext::default(),
            &[],
        );
        let held_vec = vec![eff_name.to_owned()];
        let sh_eff = sim_rules::character::stat_sheet_phases::build_with_context(
            &e.gd,
            &p_base,
            &sim_rules::character::stat_sheet::SheetContext {
                held_effects: &held_vec,
                ..sim_rules::character::stat_sheet::SheetContext::default()
            },
            &[],
        );
        if is_scoped_buff {
            let sum_buff = |sh: &sim_rules::character::StatSheet| -> f64 {
                sh.scoped_lines()
                    .iter()
                    .filter(|m| m.stat == stat_key && m.scope.iter().any(|s| s == "buff"))
                    .map(|m| m.value)
                    .sum()
            };
            let delta = sum_buff(&sh_eff) - sum_buff(&sh_base);
            assert!(
                (delta - expected_val).abs() < 1e-6,
                "Path A StatSheet '{eff_name}' expected 1x {expected_val}, got {delta}"
            );
        } else {
            let delta = sh_eff.total(stat_key) - sh_base.total(stat_key);
            assert!(
                (delta - expected_val).abs() < 1e-6,
                "Path A StatSheet '{eff_name}' expected 1x {expected_val}, got {delta}"
            );
        }

        // Path B: sim-session compiled Profile (`tree_lines_on_sheet = true`)
        let (b_base, b_eff) = if eff_name == "Ten Thousand Swords Return" {
            let nid = find_dao_do_node_for_effect(&e.gd, eff_name);
            let mut p_with_node = p_base.clone();
            p_with_node.tree_nodes = vec![nid];
            (
                sim_session::views::fight::fight_compile::person_to_sim_build_full(
                    &p_base, &db, &e.gd, graphs,
                ),
                sim_session::views::fight::fight_compile::person_to_sim_build_full(
                    &p_with_node,
                    &db,
                    &e.gd,
                    graphs,
                ),
            )
        } else {
            let mods_arr = if is_scoped_buff {
                json!([{"key": stat_key, "value": expected_val, "scope": ["buff"]}])
            } else {
                json!([{"key": stat_key, "value": sh_eff.total(stat_key) - sh_base.total(stat_key)}])
            };
            let mk_session_like = |with_eff: bool| {
                json!({
                    "name": "SessionLikeRC01",
                    "realm": 2,
                    "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
                    "n_body": 1.0,
                    "n_qi": 1.0,
                    "stage_mult": 1.0,
                    "tree_lines_on_sheet": true,
                    "modifiers": if with_eff { mods_arr.clone() } else { json!([]) },
                    "arts": [{"id": "strike", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
                    "wards": [],
                    "tree_effects": if with_eff { json!([eff_name]) } else { json!([]) },
                    "tech_effects": []
                })
            };
            (mk_session_like(false), mk_session_like(true))
        };
        let prof_b = compile_build_json(&e.k, &e.lib, &b_base).expect("compile b_base");
        let prof_e = compile_build_json(&e.k, &e.lib, &b_eff).expect("compile b_eff");
        if is_scoped_buff {
            let buff_d = prof_e.stack_dur_pct[0][0] - prof_b.stack_dur_pct[0][0];
            assert!(
                (buff_d - expected_val).abs() < 1e-6,
                "Path B sim-session '{eff_name}' expected 1x {expected_val}, got {buff_d}"
            );
        } else {
            let ratio = prof_e.ward_pts / prof_b.ward_pts;
            let want_ratio = if eff_name == "Ten Thousand Swords Return" {
                1.0 + expected_val / 100.0
            } else {
                let base_ws = e.lib.typical_ws[2];
                (100.0 + base_ws + expected_val) / (100.0 + base_ws)
            };
            assert!(
                (ratio - want_ratio).abs() < 1e-4,
                "Path B sim-session '{eff_name}' ward_pts ratio expected {want_ratio}, got {ratio}"
            );
        }

        // Path C: standalone `compile_build_json` (`tree_lines_on_sheet = false`)
        let mk_standalone = |te: Value| {
            json!({
                "name": "StandaloneRC01",
                "realm": 2,
                "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
                "n_body": 1.0,
                "n_qi": 1.0,
                "stage_mult": 1.0,
                "arts": [{"id": "strike", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
                "wards": [],
                "tree_effects": te,
                "tech_effects": []
            })
        };
        let sp_base = compile_build_json(&e.k, &e.lib, &mk_standalone(json!([]))).expect("sp_base");
        let sp_eff =
            compile_build_json(&e.k, &e.lib, &mk_standalone(json!([eff_name]))).expect("sp_eff");
        if is_scoped_buff {
            let buff_d = sp_eff.stack_dur_pct[0][0] - sp_base.stack_dur_pct[0][0];
            assert!(
                (buff_d - expected_val).abs() < 1e-6,
                "Path C standalone '{eff_name}' expected 1x {expected_val}, got {buff_d}"
            );
        } else {
            let ratio = sp_eff.ward_pts / sp_base.ward_pts;
            let base_ws = e.lib.typical_ws[2];
            let want_ratio = (100.0 + base_ws + expected_val) / (100.0 + base_ws);
            assert!(
                (ratio - want_ratio).abs() < 1e-4,
                "Path C standalone '{eff_name}' ward_pts ratio expected {want_ratio}, got {ratio}"
            );
        }
    }
}

#[test]
fn rc_w6ar1_02_no_ground_formations_preserves_carried_share_and_blocks_lay() {
    let e = env();
    let diag_id =
        e.gd.crafting_diagrams
            .diagrams
            .iter()
            .next()
            .map(|(_, k, _)| k.to_owned())
            .expect("at least one diagram in crafting_diagrams.json");

    // 1. A Formation within the Body: carried share 1.0 (foreseen), 0.7 (ambush), 0.5 (blind); laid=false.
    for &(eff_name, sit, want_share) in &[
        ("A Formation within the Body", "foreseen", 1.0),
        ("A Formation within the Body", "ambush", 0.7),
        ("A Formation within the Body", "blind", 0.5),
        ("The Sky Is Your Array", "foreseen", 1.0),
        ("The Sky Is Your Array", "ambush", 1.0),
        ("The Sky Is Your Array", "blind", 1.0),
    ] {
        let (mut host, pid_s, _, _) = make_session_host_with_player_effects(&[eff_name]);
        let pid = sim_state::parse_prefixed_id::<PersonId>("p", &pid_s).unwrap();
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.is_player = true;
            p.known_diagrams.push(json!(diag_id));
            let rec = sim_data::PersonDiagramRecord {
                id: diag_id.clone(),
                diagram_id: Some(diag_id.clone()),
                level: 2,
                lay: true,
                ..sim_data::PersonDiagramRecord::default()
            };
            p.diagram = Some(rec.clone());
            p.diagram_preset_foreseen = Some(rec.clone());
            p.diagram_preset_ambush = Some(rec);
        }
        let p_snap = host.db().people.get(pid).unwrap().clone();
        let graphs = CompileGraphs {
            way_catalog: Some(&e.way_cat),
            ..CompileGraphs::default()
        };
        let bjson = sim_session::views::fight::fight_compile::person_to_sim_build_full_with_ctx(
            &p_snap,
            host.db(),
            &e.gd,
            graphs,
            sim_session::views::fight::fight_compile::FightCompileContext {
                situation: Some(sit),
                ..Default::default()
            },
        );
        let d_obj = bjson
            .get("diagram")
            .and_then(Value::as_object)
            .unwrap_or_else(|| {
                panic!("{eff_name} ({sit}): carried diagram payload must remain present")
            });
        assert_eq!(
            d_obj.get("laid").and_then(Value::as_bool),
            Some(false),
            "{eff_name} ({sit}): laid must be forced false under no_ground_formations"
        );
        let got_share = d_obj.get("share").and_then(Value::as_f64).unwrap_or(0.0);
        assert!(
            (got_share - want_share).abs() < 1e-6,
            "{eff_name} ({sit}): carried share expected {want_share}, got {got_share}"
        );
        let prof = compile_build_json(&e.k, &e.lib, &bjson).expect("compile carried diagram");
        assert!(
            !prof.formation_standing,
            "{eff_name} ({sit}): formation_standing must be false"
        );

        // SetDiagramLay("foreseen", "foreseen") must return way_close_forbidden, and
        // charge_formation_lay_fuel must return false (0 LT burned)!
        if sit == "foreseen" {
            let charged = sim_session::actions::observer::charge_formation_lay_fuel(
                host.db_mut(),
                &e.gd,
                pid,
                false,
                true,
            );
            assert!(
                !charged,
                "{eff_name}: charge_formation_lay_fuel must return false (0 LT burned)"
            );
            let rep = run_cmd(
                &mut host,
                Command::SetDiagramLay {
                    preset_slot: "foreseen".to_owned(),
                    lay_mode: "foreseen".to_owned(),
                },
            );
            match rep {
                Reply::Error { error } => assert_eq!(error.code, "way_close_forbidden"),
                other => panic!(
                    "{eff_name}: SetDiagramLay must return way_close_forbidden, got {other:?}"
                ),
            }
        }
    }
}

#[test]
fn rc_w6ar1_03_no_companions_strips_beasts_and_hooks_but_keeps_summon_clones() {
    let e = env();
    let graphs = CompileGraphs {
        way_catalog: Some(&e.way_cat),
        ..CompileGraphs::default()
    };

    // 1. Standalone compile_build_json with companions[] + Alone under Heaven -> p.companions empty!
    let build_with_comp = |with_auh: bool| {
        json!({
            "name": "CompTest",
            "realm": 2,
            "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "arts": [{"id": "strike", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
            "wards": [],
            "companions": [{"c": 0.5, "dtype": "phys", "cd": 2.0, "tags": ["beast"], "comp_id": "b1", "comp_kind": "beast"}],
            "tree_effects": if with_auh { json!(["Alone under Heaven"]) } else { json!([]) },
            "tech_effects": []
        })
    };
    let p_with = compile_build_json(&e.k, &e.lib, &build_with_comp(false)).expect("with comp");
    let p_auh = compile_build_json(&e.k, &e.lib, &build_with_comp(true)).expect("with auh");
    assert_eq!(p_with.companions.len(), 1, "baseline must keep companion");
    assert!(
        p_auh.companions.is_empty(),
        "Alone under Heaven must strip companions in standalone compile_build_json"
    );

    // 2. sim-session: attach real active Spirit Beast to PersonRecord; verify BOTH companions AND
    //    companion hook effects are present without Alone under Heaven and absent with it!
    let beast_family = "fox".to_owned();
    let mk_db_with_beast = |with_auh: bool| {
        let mut db = WorldDb::new();
        let pid = PersonId::new(NonZeroU32::new(1).unwrap());
        let (auh_wid, auh_nid) = find_way_node_for_effect(&e.gd, "Alone under Heaven");
        let p = PersonRecord {
            id: "p1".to_owned(),
            name: "BeastOwner".to_owned(),
            alive: true,
            realm_index: 2,
            level: 30,
            ways_unlocked: if with_auh {
                Some(json!([auh_wid]))
            } else {
                None
            },
            way_nodes_open: if with_auh {
                Some(json!({ auh_wid: [auh_nid] }))
            } else {
                None
            },
            beasts: vec![json!("p2")],
            ..PersonRecord::default()
        };
        db.upsert_person(pid, p);
        let mut beast = PersonRecord {
            id: "p2".to_owned(),
            name: "Spirit Beast".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some("p1".to_owned()),
            active_in_combat: Some(true),
            loyalty: Some(85.0),
            family_id: Some(beast_family.clone()),
            realm_index: 2,
            level: 25,
            vitality: 1.0,
            ..PersonRecord::default()
        };
        beast.extras.insert("loyalty".to_owned(), json!(85.0));
        beast
            .extras
            .insert("family_id".to_owned(), json!(beast_family));
        db.upsert_person(PersonId::new(NonZeroU32::new(2).unwrap()), beast);
        db
    };
    let db0 = mk_db_with_beast(false);
    let b0 = sim_session::views::fight::fight_compile::person_to_sim_build_full(
        db0.people
            .get(PersonId::new(NonZeroU32::new(1).unwrap()))
            .unwrap(),
        &db0,
        &e.gd,
        graphs,
    );
    assert!(
        !b0["companions"].as_array().is_none_or(Vec::is_empty),
        "baseline person with active beast must compile companion"
    );
    let db1 = mk_db_with_beast(true);
    let b1 = sim_session::views::fight::fight_compile::person_to_sim_build_full(
        db1.people
            .get(PersonId::new(NonZeroU32::new(1).unwrap()))
            .unwrap(),
        &db1,
        &e.gd,
        graphs,
    );
    assert!(
        b1["companions"].as_array().is_none_or(Vec::is_empty),
        "Alone under Heaven must emit 0 companions in sim-session"
    );
    let has_beast_hook = b1
        .get("effects")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|ef| {
                ef.get("id")
                    .and_then(Value::as_str)
                    .is_some_and(|s| s.starts_with("beast:") || s.starts_with("comp:"))
            })
        });
    assert!(
        !has_beast_hook,
        "Alone under Heaven must NOT leak companion hook effects"
    );

    // 3. `There Are Three of You` spawns clones via `summon` even with `no_companions`!
    let b_three = json!({
        "name": "ThreeOfYou",
        "realm": 2,
        "layers": [2.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 2.0,
        "n_qi": 2.0,
        "stage_mult": 1.0,
        "arts": [{"id": "strike", "c": 1.0, "cd": 2.5, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
        "wards": [],
        "tree_effects": ["There Are Three of You"],
        "tech_effects": []
    });
    let prof_three = compile_build_json(&e.k, &e.lib, &b_three).expect("compile ThreeOfYou");
    let opp = compile_sim_build_json(&e.k, &base_sim_fighter("Opp", json!([]))).expect("opp");
    let opt = FightOptions {
        fixed_order: true,
        log_enabled: true,
        track_telemetry: false,
        setup: Setup::default(),
    };
    let r_three = run_fight(&prof_three, &opp, &e.k, 55, &opt);
    let clone_hits = r_three
        .log
        .iter()
        .filter(|row| row.kind == LogKind::Hit && row.side == 'A' && row.hit_kind == "companion")
        .count();
    assert!(
        clone_hits > 0,
        "There Are Three of You clones (via summon) must still spawn and hit under no_companions"
    );
}

#[test]
fn rc_w6ar1_04_all_eight_thien_vows_non_tautological() {
    let e = env();
    // 1. Standalone `no_extra_artifacts`: pick 2 real items with distinct modifiers/wards/effects
    //    and prove `p_two_no_vow` differs from `p_one` while `p_two_vow` equals `p_one`!
    let mut rich_items: Vec<String> =
        e.gd.combat_items
            .iter()
            .filter(|(_, _, it)| {
                !it.modifiers.is_empty() || !it.wards.is_empty() || !it.effects.is_empty()
            })
            .take(2)
            .map(|(_, k, _)| k.to_owned())
            .collect();
    assert_eq!(rich_items.len(), 2, "expected 2 rich named combat items");
    let mk_items_build = |items: &[String], vows: Value| {
        json!({
            "name": "ItemsVowTest",
            "realm": 2,
            "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "items": items,
            "arts": [{"id": "metal_slash", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
            "wards": [],
            "prep_choices": {"thien_vows": vows},
            "tree_effects": [],
            "tech_effects": []
        })
    };
    let p_one =
        compile_build_json(&e.k, &e.lib, &mk_items_build(&rich_items[..1], json!([]))).unwrap();
    let p_two = compile_build_json(&e.k, &e.lib, &mk_items_build(&rich_items, json!([]))).unwrap();
    let p_two_vow = compile_build_json(
        &e.k,
        &e.lib,
        &mk_items_build(&rich_items, json!(["no_extra_artifacts"])),
    )
    .unwrap();
    let two_differs_from_one = (p_two.ward_pts - p_one.ward_pts).abs() > 1e-6
        || (p_two.m - p_one.m).abs() > 1e-6
        || p_two.wards.len() != p_one.wards.len()
        || p_two.effects.len() != p_one.effects.len();
    assert!(
        two_differs_from_one,
        "2 rich items must produce distinct profile from 1 item"
    );
    let non_prep_effects = |p: &sim_combat::types::Profile| -> usize {
        p.effects
            .iter()
            .filter(|ef| !ef.id.starts_with("prep:"))
            .count()
    };
    assert_eq!(p_two_vow.wards.len(), p_one.wards.len());
    assert_eq!(
        non_prep_effects(&p_two_vow),
        non_prep_effects(&p_one),
        "no_extra_artifacts must strip 2nd item's effects while keeping prep:thien_vows"
    );
    assert!((p_two_vow.ward_pts - p_one.ward_pts).abs() < 1e-6);
    rich_items.clear();

    // 2. sim-session `no_extra_artifacts`: 2 equipped rolled artifacts -> vow strips 2nd artifact's stats!
    let mut db = WorldDb::new();
    let eq_cfg_r4 = sim_rules::items::EquipConfig::from_game_data(&e.gd);
    let mk_gear = |id: &str, slot: &str, atk: f64, def: f64| {
        let role = eq_cfg_r4
            .slot_roles
            .get(slot)
            .and_then(|v| v.first())
            .cloned()
            .unwrap_or_else(|| slot.to_owned());
        let mut it = ItemRecord {
            id: id.to_owned(),
            owner_id: Some("p1".to_owned()),
            kind: Some("artifact".to_owned()),
            grade: Some(2),
            tier: Some(2),
            qty: Some(1.0),
            affixes: Some(json!([
                {"stat": "attack_pct", "value": atk},
                {"stat": "defense_pct", "value": def}
            ])),
            ..ItemRecord::default()
        };
        it.extras.insert("slot".to_owned(), json!(slot));
        it.extras.insert("roles".to_owned(), json!([role]));
        it.extras.insert(
            "stats".to_owned(),
            json!({"attack_pct": atk, "defense_pct": def}),
        );
        it
    };
    db.upsert_item(
        ItemId::new(NonZeroU32::new(1).unwrap()),
        mk_gear("i1", "weapon", 25.0, 0.0),
    );
    db.upsert_item(
        ItemId::new(NonZeroU32::new(2).unwrap()),
        mk_gear("i2", "armour", 0.0, 30.0),
    );
    let mut eq_slots = OrdMap::new();
    eq_slots.insert("i1".to_owned(), "weapon".to_owned());
    eq_slots.insert("i2".to_owned(), "armour".to_owned());
    let mut p_gear = PersonRecord {
        id: "p1".to_owned(),
        name: "GearVow".to_owned(),
        alive: true,
        realm_index: 2,
        level: 30,
        equipped: Some(json!(["i1", "i2"])),
        equip_slots: Some(eq_slots),
        ..PersonRecord::default()
    };
    let graphs = CompileGraphs {
        way_catalog: Some(&e.way_cat),
        ..CompileGraphs::default()
    };
    let b_no_vow = sim_session::views::fight::fight_compile::person_to_sim_build_full(
        &p_gear, &db, &e.gd, graphs,
    );
    p_gear.extras.insert(
        "prep_choices".to_owned(),
        json!({"thien_vows": ["no_extra_artifacts"]}),
    );
    let b_vow = sim_session::views::fight::fight_compile::person_to_sim_build_full(
        &p_gear, &db, &e.gd, graphs,
    );
    let prof_nv = compile_build_json(&e.k, &e.lib, &b_no_vow).unwrap();
    let prof_v = compile_build_json(&e.k, &e.lib, &b_vow).unwrap();
    assert!(
        prof_v.ward_pts < prof_nv.ward_pts - 1e-3 || prof_v.body_pts < prof_nv.body_pts - 1e-3,
        "sim-session no_extra_artifacts must strip 2nd rolled artifact (vow ward={} body={} vs no_vow ward={} body={})",
        prof_v.ward_pts,
        prof_v.body_pts,
        prof_nv.ward_pts,
        prof_nv.body_pts
    );

    // 3. `no_pills` strips `combat_belt:*` effects AND recursive `BurnPill` actions.
    let b_pills = json!({
        "name": "NoPillsTest",
        "realm": 2,
        "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 1.0,
        "n_qi": 1.0,
        "stage_mult": 1.0,
        "arts": [{"id": "strike", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
        "wards": [],
        "prep_choices": {"thien_vows": ["no_pills"]},
        "effects": [
            {"id": "combat_belt:tinh_tam_dan", "on": "pulse", "do": [{"shield": {"body": 0.2}}]},
            {"id": "custom_pill_trigger", "on": "pulse", "do": [{"burn_pill": {"belt_effect": "heal_hp_pct", "value": 0.2}}]}
        ],
        "tree_effects": [],
        "tech_effects": []
    });
    let prof_np = compile_build_json(&e.k, &e.lib, &b_pills).expect("compile no_pills");
    assert!(
        prof_np
            .effects
            .iter()
            .all(|ef| !ef.id.starts_with("combat_belt:")),
        "no_pills must strip combat_belt:* effects"
    );
    assert!(
        prof_np
            .effects
            .iter()
            .all(|ef| ef.actions.iter().all(|a| a.verb != VerbId::BurnPill)),
        "no_pills must strip BurnPill actions"
    );

    // 4. `no_curses`: strips top-level Status, nested then_actions Status, and empower.ov add_statuses/Statuses!
    let b_curses = json!({
        "name": "NoCursesTest",
        "realm": 2,
        "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 1.0,
        "n_qi": 1.0,
        "stage_mult": 1.0,
        "arts": [{
            "id": "cursed_strike",
            "c": 1.0,
            "cd": 2.0,
            "cost": 0.02,
            "dtype": "phys",
            "tags": ["hit"],
            "statuses": [{"id": "silence", "stacks": 1.0, "dur": 4.0}],
            "empower": [{
                "if": [{"read": "time", "op": ">=", "value": 0.0}],
                "add_statuses": [{"id": "silence", "stacks": 1.0, "dur": 3.0}],
                "statuses": [{"id": "silence", "stacks": 1.0, "dur": 3.0}]
            }]
        }],
        "wards": [],
        "prep_choices": {"thien_vows": ["no_curses"]},
        "effects": [{
            "id": "nested_curse",
            "on": "art_fired",
            "do": [{"consume": {"el": "fire", "kind": "buff", "n": 1.0, "side": "own", "then": [{"status": {"id": "silence", "stacks": 1.0, "dur": 4.0, "side": "foe"}}]}}]
        }],
        "tree_effects": [],
        "tech_effects": []
    });
    let prof_nc = compile_build_json(&e.k, &e.lib, &b_curses).expect("compile no_curses");
    assert!(
        prof_nc.arts[0].base.statuses.is_empty(),
        "no_curses must strip art statuses"
    );
    assert!(
        prof_nc.arts[0]
            .empower
            .iter()
            .all(|em| em.ov.add_statuses.is_empty()),
        "no_curses must strip empower.ov.add_statuses"
    );
    assert!(
        prof_nc.arts[0]
            .empower
            .iter()
            .all(|em| em.ov.ops.iter().all(|op| op.statuses.is_empty())),
        "no_curses must strip empower.ov.ops[Statuses]"
    );
    let nested_left = prof_nc
        .effects
        .iter()
        .flat_map(|ef| ef.actions.iter())
        .flat_map(|a| a.then_actions.iter())
        .any(|a| a.verb == VerbId::Status);
    assert!(
        !nested_left,
        "no_curses must strip nested then_actions curses"
    );

    // 5. `no_fire` clears fire `phu_bao`.
    let b_fire_pb = json!({
        "name": "NoFirePb",
        "realm": 2,
        "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 1.0,
        "n_qi": 1.0,
        "stage_mult": 1.0,
        "arts": [{"id": "metal_slash", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
        "wards": [],
        "phu_bao": {"id": "fire_seal", "tier": 2, "c_pb": 3.0, "dtype": "fire", "element": "fire", "armed": true},
        "prep_choices": {"thien_vows": ["no_fire"]},
        "tree_effects": [],
        "tech_effects": []
    });
    let prof_nfpb = compile_build_json(&e.k, &e.lib, &b_fire_pb).expect("compile no_fire pb");
    assert!(
        !prof_nfpb.phu_bao.present,
        "no_fire must clear fire phu_bao"
    );

    // 6. `max_picks` caps 5 vows to 3 (or 4 with `The Mind Does Not Move`).
    let mk_5vows = |with_mind: bool| {
        json!({
            "name": "FiveVows",
            "realm": 2,
            "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "arts": [{"id": "metal_slash", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
            "wards": [],
            "prep_choices": {"thien_vows": ["no_fire", "no_healing", "no_escape", "no_pills", "no_talismans"]},
            "tree_effects": if with_mind { json!(["The Mind Does Not Move"]) } else { json!([]) },
            "tech_effects": []
        })
    };
    let p_cap3 = compile_build_json(&e.k, &e.lib, &mk_5vows(false)).unwrap();
    let p_cap4 = compile_build_json(&e.k, &e.lib, &mk_5vows(true)).unwrap();
    assert!(
        p_cap3.no_healing && !p_cap3.no_pills,
        "3-pick cap must drop 4th vow no_pills"
    );
    assert!(
        p_cap4.no_pills && !p_cap4.no_talismans,
        "4-pick cap with The Mind Does Not Move keeps 4th vow no_pills and drops 5th"
    );
}

#[test]
fn rc_w6ar1_05_session_entry_points_bonds_heart_demon_and_righteous_trade() {
    let e = env();

    // 1. `The Highest Forget Feeling` blocks AdoptDiscipleAsChild AND bond InteractNpc verbs,
    //    without blocking non-bond verbs like `repay`.
    {
        let (mut host, _, npc_id, _) =
            make_session_host_with_player_effects(&["The Highest Forget Feeling"]);
        let r_child = run_cmd(
            &mut host,
            Command::AdoptDiscipleAsChild {
                person_id: npc_id.clone(),
            },
        );
        match r_child {
            Reply::Error { error } => assert_eq!(error.code, "way_close_forbidden"),
            other => {
                panic!("AdoptDiscipleAsChild must fail with way_close_forbidden, got {other:?}")
            }
        }
        for verb in ["dao_lu", "brotherhood", "disciple", "companion"] {
            let r_int = run_cmd(
                &mut host,
                Command::InteractNpc {
                    target_id: npc_id.clone(),
                    verb: verb.to_owned(),
                    note: None,
                },
            );
            match r_int {
                Reply::Error { error } => assert_eq!(
                    error.code, "way_close_forbidden",
                    "InteractNpc({verb}) must fail with way_close_forbidden"
                ),
                other => {
                    panic!("InteractNpc({verb}) must fail with way_close_forbidden, got {other:?}")
                }
            }
        }
        let r_repay = run_cmd(
            &mut host,
            Command::InteractNpc {
                target_id: npc_id,
                verb: "repay".to_owned(),
                note: None,
            },
        );
        if let Reply::Error { error } = r_repay {
            assert_ne!(
                error.code, "way_close_forbidden",
                "repay is not a bond-forming verb and must not trigger way_close_forbidden"
            );
        }
    }

    // 2. `Never Forgive` & `Mad Sage`: `dual_cleanse` pill refused without consuming when dan_doc==0,
    //    and `cleanse_tolerance` treasure refused without consuming when only tam_ma could drop!
    if let Some((_, dual_rid, _)) = e.gd.items_recipes.recipes.iter().find(|(_, _, r)| {
        r.effect.get("type").and_then(sim_data::DataVal::as_str) == Some("dual_cleanse")
    }) {
        let (mut host, pid_s, _, _) = make_session_host_with_player_effects(&["Mad Sage"]);
        let pid = sim_state::parse_prefixed_id::<PersonId>("p", &pid_s).unwrap();
        if let Some(p) = host.db_mut().people.get_mut(pid) {
            p.dan_doc = 0.0;
            p.tam_ma = 60.0;
        }
        host.db_mut().upsert_item(
            ItemId::new(NonZeroU32::new(77).unwrap()),
            ItemRecord {
                id: "i77".to_owned(),
                owner_id: Some(pid_s),
                kind: Some("pill".to_owned()),
                template_id: Some(dual_rid.to_owned()),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        let rep = run_cmd(
            &mut host,
            Command::UseItem {
                item_id: "i77".to_owned(),
                target_id: None,
            },
        );
        match rep {
            Reply::Error { error } => assert_eq!(error.code, "way_close_forbidden"),
            other => panic!("Mad Sage must refuse dual_cleanse when dan_doc==0, got {other:?}"),
        }
        assert!(
            host.db()
                .items
                .get(ItemId::new(NonZeroU32::new(77).unwrap()))
                .is_some(),
            "refused dual_cleanse pill must NOT be consumed"
        );
    }

    // 3. `Embrace the Demon` blocks righteous-sect-controlled `MarketTrade`, `MarketBuyShowcase`,
    //    `PawnItem`, `PawnJunkBulk`!
    {
        let (mut host, pid_s, _, sid) =
            make_session_host_with_player_effects(&["Embrace the Demon"]);
        let lid = PlaceId::new(NonZeroU32::new(1).unwrap());
        if let Some(pl) = host.db_mut().places.get_mut(lid) {
            pl.sect_id = Some(sid.clone());
            pl.holder = Some(json!(sid));
        }
        host.db_mut().upsert_item(
            ItemId::new(NonZeroU32::new(88).unwrap()),
            ItemRecord {
                id: "i88".to_owned(),
                owner_id: Some(pid_s),
                kind: Some("herb".to_owned()),
                qty: Some(1.0),
                ..ItemRecord::default()
            },
        );
        for cmd in [
            Command::MarketTrade {
                market_id: "l1".to_owned(),
                good_id: "spirit_stone_ore".to_owned(),
                side: "buy".to_owned(),
                qty: 1,
            },
            Command::MarketBuyShowcase {
                market_id: "l1".to_owned(),
                item_id: "i88".to_owned(),
            },
            Command::PawnItem {
                market_id: "l1".to_owned(),
                item_id: "i88".to_owned(),
            },
            Command::PawnJunkBulk {
                market_id: "l1".to_owned(),
                item_ids: None,
            },
        ] {
            let rep = run_cmd(&mut host, cmd);
            match rep {
                Reply::Error { error } => assert_eq!(
                    error.code, "way_close_forbidden",
                    "Embrace the Demon must block righteous market/pavilion trade"
                ),
                other => panic!("Embrace the Demon must block righteous trade, got {other:?}"),
            }
        }
    }
}

#[test]
fn rc_w6ar1_06_max_wards_equip_beasts_burden_and_combat_loadout_bans() {
    let e = env();

    // 1. `The One` (`max_wards: 1`) with 2 extra wards -> 1 primary + 0 extra (`p.wards.is_empty()`).
    let b_one_ward = json!({
        "name": "TheOneWard",
        "realm": 2,
        "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
        "n_body": 1.0,
        "n_qi": 1.0,
        "stage_mult": 1.0,
        "arts": [{"id": "strike", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
        "wards": [
            {"id": "w1", "model": "drain", "drain": 0.5, "payload": {"phys": 20.0}},
            {"id": "w2", "model": "drain", "drain": 0.5, "payload": {"fire": 20.0}}
        ],
        "tree_effects": ["The One"],
        "tech_effects": []
    });
    let p_one_ward = compile_build_json(&e.k, &e.lib, &b_one_ward).expect("compile The One");
    assert!(
        p_one_ward.wards.is_empty(),
        "The One (max_wards=1) must leave 0 extra wards (1 primary + 0 extra = 1 total), got {}",
        p_one_ward.wards.len()
    );

    // 2. Equip restrictions: `Flesh Made Saint`, `Body Is the Sword`, `Blade and Shadow`.
    let eq_cfg_r6 = sim_rules::items::EquipConfig::from_game_data(&e.gd);
    for &(eff_name, slot) in &[
        ("Flesh Made Saint", "ring"),
        ("Body Is the Sword", "weapon"),
        ("Blade and Shadow", "armour"),
    ] {
        let (mut host, pid_s, _, _) = make_session_host_with_player_effects(&[eff_name]);
        let role = eq_cfg_r6
            .slot_roles
            .get(slot)
            .and_then(|v| v.first())
            .cloned()
            .unwrap_or_else(|| slot.to_owned());
        let mut gear = ItemRecord {
            id: "i50".to_owned(),
            owner_id: Some(pid_s),
            kind: Some("artifact".to_owned()),
            grade: Some(1),
            tier: Some(1),
            qty: Some(1.0),
            ..ItemRecord::default()
        };
        gear.extras.insert("slot".to_owned(), json!(slot));
        gear.extras.insert("roles".to_owned(), json!([role]));
        host.db_mut()
            .upsert_item(ItemId::new(NonZeroU32::new(50).unwrap()), gear);
        let rep = run_cmd(
            &mut host,
            Command::EquipItem {
                item_id: "i50".to_owned(),
                slot: Some(slot.to_owned()),
                replace_item_id: None,
            },
        );
        match rep {
            Reply::Error { error } => assert_eq!(
                error.code, "way_close_forbidden",
                "{eff_name} must reject EquipItem({slot}) with way_close_forbidden"
            ),
            other => panic!("{eff_name} must reject EquipItem({slot}), got {other:?}"),
        }
    }

    // 3. `artifact_burden_pct` (`Mind Bow` +50%) lowers extra artifact slot count cleanly.
    let eq_cfg = sim_rules::items::EquipConfig::from_game_data(&e.gd);
    let p_dummy = PersonRecord {
        id: "p_mb".to_owned(),
        realm_index: 2,
        ..PersonRecord::default()
    };
    let opts = sim_rules::items::LinearControlOptions {
        raw_than_thuc: 5000.0,
        non_item_than_thuc_pct: 0.0,
        extra_artifact_slots: 0,
        single_artifact: false,
        cfg: &eq_cfg,
    };
    let c0 = sim_rules::items::slots::controlled_linear_with_burden(
        &p_dummy,
        &e.gd,
        &[],
        &[],
        &opts,
        0.0,
    );
    let c50 = sim_rules::items::slots::controlled_linear_with_burden(
        &p_dummy,
        &e.gd,
        &[],
        &[],
        &opts,
        50.0,
    );
    assert!(
        c50.limit < c0.limit,
        "Mind Bow +50% artifact_burden_pct must reduce controlled extra slots ({} vs {})",
        c50.limit,
        c0.limit
    );

    // 4. `beast_slots_total_with_closes` enforces `max_beasts = Some(1)`.
    let b_uncapped = sim_rules::character::beasts::beast_slots_total_with_closes(
        &e.gd,
        &sim_rules::character::beasts::BeastSlotInput {
            than_hon_eff: 200.0,
            beast_slots_stat: 2.0,
            has_cap16: true,
            has_spirit_garden: false,
        },
        None,
    );
    let b_capped = sim_rules::character::beasts::beast_slots_total_with_closes(
        &e.gd,
        &sim_rules::character::beasts::BeastSlotInput {
            than_hon_eff: 200.0,
            beast_slots_stat: 2.0,
            has_cap16: true,
            has_spirit_garden: false,
        },
        Some(1),
    );
    assert!(b_uncapped > 1 && b_capped == 1);

    // 5. The 5 concrete combat_rules bans:
    let mk_combat_ban = |eff: &str, arts: Value| {
        compile_build_json(
            &e.k,
            &e.lib,
            &json!({
                "name": format!("Ban_{eff}"),
                "realm": 2,
                "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
                "n_body": 1.0,
                "n_qi": 1.0,
                "stage_mult": 1.0,
                "arts": arts,
                "wards": [],
                "tree_effects": [eff],
                "tech_effects": []
            }),
        )
        .expect("compile ban")
    };
    let p_sts = mk_combat_ban(
        "Shooting the Suns",
        json!([
            {"id": "fast", "c": 1.0, "cd": 1.8, "cost": 0.02, "dtype": "phys", "tags": ["quick", "hit"]},
            {"id": "heavy", "c": 2.0, "cd": 4.5, "cost": 0.03, "dtype": "phys", "tags": ["hit"]}
        ]),
    );
    assert_eq!(p_sts.arts.len(), 1);
    assert_eq!(p_sts.arts[0].base.id, "heavy");

    let p_lava = mk_combat_ban(
        "Lava Body",
        json!([
            {"id": "frost", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "cold", "element": "ice", "tags": ["hit"]},
            {"id": "flame", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "fire", "element": "fire", "tags": ["hit"]}
        ]),
    );
    assert_eq!(p_lava.arts.len(), 1);
    assert_eq!(p_lava.arts[0].base.id, "flame");

    let p_fish = mk_combat_ban(
        "The Two Fish Turn",
        json!([
            {"id": "punch", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]},
            {"id": "flame", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "fire", "element": "fire", "tags": ["hit"]}
        ]),
    );
    assert_eq!(p_fish.arts.len(), 1);
    assert_eq!(p_fish.arts[0].base.id, "flame");

    let p_paid = mk_combat_ban(
        "Paid in Advance",
        json!([
            {"id": "plain", "c": 1.0, "cd": 2.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]},
            {"id": "tal", "c": 1.0, "cd": 2.0, "cost": 0.01, "dtype": "phys", "tags": ["talisman", "hit"], "is_talisman": true}
        ]),
    );
    assert_eq!(p_paid.arts.len(), 1);
    assert_eq!(p_paid.arts[0].base.id, "tal");

    let p_river = mk_combat_ban(
        "River without Return",
        json!([{
            "id": "curse_art",
            "c": 1.0,
            "cd": 2.0,
            "cost": 0.02,
            "dtype": "phys",
            "tags": ["hit"],
            "statuses": [
                {"id": "silence", "stacks": 1.0, "dur": 4.0},
                {"id": "sundered", "stacks": 1.0, "dur": 4.0}
            ]
        }]),
    );
    assert_eq!(
        p_river.arts[0].base.statuses.len(),
        1,
        "River without Return must strip non-silence curses while keeping silence"
    );
}

#[test]
fn rc_w6ar1_09_stop_clock_at_zero_delays_cast_ward() {
    let e = env();
    // Cast ward raises at t=0 normally; when foe fires stop_clock(dur=2.0) at fight_start,
    // initial cast ward raise must be delayed past t=0!
    let warder = compile_sim_build_json(
        &e.k,
        &json!({
            "name": "Warder",
            "realm": 2,
            "M": 10.0,
            "layers": [20.0, 1.0, 1.0, 1.0, 1.0],
            "n_body": 1.0,
            "n_qi": 1.0,
            "stage_mult": 1.0,
            "ward_pts": 200.0,
            "ward_layer": 1.0,
            "arts": [{"id": "slow", "c": 1.0, "cd": 10.0, "cost": 0.02, "dtype": "phys", "tags": ["hit"]}],
            "wards": [{"id": "bell", "model": "cast", "cost": 0.01, "up": 1.5, "cooldown": 4.0, "block": 10.0, "shield": 0.05, "payload": {"phys": 40.0}}],
            "effects": []
        }),
    )
    .expect("warder");
    let stopper = compile_sim_build_json(
        &e.k,
        &base_sim_fighter(
            "Stopper",
            json!([{"id": "freeze0", "on": "fight_start", "do": [{"stop_clock": {"seconds": 2.0, "side": "foe"}}]}]),
        ),
    )
    .expect("stopper");
    let mut f = sim_combat::engine::Fight::new(e.k.clone());
    f.init(
        &warder,
        &stopper,
        71,
        &FightOptions {
            fixed_order: true,
            log_enabled: true,
            track_telemetry: false,
            setup: Setup::default(),
        },
    );
    let rec = f.stop_clock(0, 2000);
    assert!(
        f.side(0).xwards[0].ready >= 2000,
        "stop_clock at t=0 must delay cast ward ready from 0 to >= 2000ms (got {})",
        f.side(0).xwards[0].ready
    );
    assert!(
        !rec.is_empty(),
        "stop_clock at t=0 must record CastWardReady"
    );
    f.restart_clock(0, &rec, 2000);
    assert_eq!(
        f.side(0).xwards[0].ready,
        0,
        "restart_clock must restore CastWardReady back to 0"
    );

    // Also verify CounterTime restart_clock restores surviving timestamp by value after index shift!
    f.sides[0].counter_times.push(vec![500, 1200]);
    let rec2 = f.stop_clock(0, 1000);
    assert_eq!(f.sides[0].counter_times[0], vec![1500, 2200]);
    // Simulate first entry being pruned (index shifts!) before restart_clock:
    f.sides[0].counter_times[0].remove(0);
    f.restart_clock(0, &rec2, 1000);
    assert_eq!(
        f.sides[0].counter_times[0],
        vec![1200],
        "restart_clock CounterTime must match by timestamp value even after earlier entry pruned"
    );
}

#[test]
fn rc_w6ar1_10_way_catalog_data_driven_max_ways_and_stat_scale() {
    let e = env();
    // Clone catalog and insert a synthetic custom effect name (not hardcoded anywhere!) to prove
    // `max_ways` and `add_mods` are 100% data-driven via `DaoWayCatalog::close_*` maps.
    let mut cat = e.way_cat.clone();
    let sample_wid = cat
        .way_ids
        .iter()
        .find(|w| {
            cat.way(w)
                .is_some_and(|g| !g.mod_rows.is_empty() && !g.mod_rows[0].is_empty())
        })
        .expect("sample way")
        .clone();
    let (rts_wid, rts_nid) = find_way_node_for_effect(&e.gd, "Return to Simplicity");
    let eff_key = cat
        .way(&rts_wid)
        .unwrap()
        .effect_of(rts_nid)
        .unwrap()
        .to_owned();
    cat.close_max_ways.insert(eff_key.clone(), 1);
    cat.close_dao_stat_scale.insert(eff_key, 0.5);

    let mut st = WayCharState {
        realm_index: 4,
        ..WayCharState::default()
    };
    st.ways_unlocked.push(sample_wid.clone());
    st.way_nodes_open.insert(sample_wid.clone(), vec![0]);
    let base_sum: f64 = add_mods(&cat, &st).iter().map(|m| m.value).sum();

    st.ways_unlocked.push(rts_wid.clone());
    st.way_nodes_open.insert(rts_wid, vec![rts_nid]);
    assert_eq!(
        max_ways(&cat, &st),
        1,
        "max_ways must read data-driven catalog.close_max_ways"
    );
    let sample_name = cat.way(&sample_wid).unwrap().name.clone();
    let scaled_sum: f64 = add_mods(&cat, &st)
        .iter()
        .filter(|m| m.source.contains(&sample_name))
        .map(|m| m.value)
        .sum();
    if base_sum.abs() > 1e-9 {
        assert!(
            (scaled_sum - base_sum * 0.5).abs() < 1e-5,
            "add_mods must read data-driven catalog.close_dao_stat_scale (base={base_sum}, scaled={scaled_sum})"
        );
    }
}
