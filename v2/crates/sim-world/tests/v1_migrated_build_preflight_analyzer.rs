//! Wave 15 v1->v2 migrated test suite `M13` — `BuildPreflightAnalyzer`:
//! 1. Table-driven coverage of all 9 `_detect_clock_conflicts` rules, `stance_cap` (>2 coexisting
//!    stances), and scoped `art_speed_pct` modifying `eff_cd`.
//! 2. Live `PersonRecord` extraction covering equipped named + rolled items, Way arts,
//!    `DaoDoMastery`, and `StatSheet` pre-override/dead-healing readouts with zero side effects.
//! 3. Direct `sim_combat::compiler::compile_build_json` parity verifying `analyze_person`
//!    active/stripped/locked art IDs match the combat compiler on `only_tag + art_tag_grant`,
//!    `root_has`, `root_lacks`, and `adapted_copy`.
//!
//! Migrated from `tests/unit/combat/build_preflight_analyzer_test.gd`.

use std::num::NonZeroU32;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_combat::compiler::{compile_build_json, compile_library, constants_from_game_data};
use sim_core::{ItemId, OrdMap, PersonId};
use sim_data::{
    CombatEffectDef, FsAssetSource, GameData, ItemAbilityEntry, ItemRecord, PersonRecord,
    PersonTechDefRecord, PersonTechRecord, ThienPhuRecord,
};
use sim_rules::character::stat_sheet::{SheetContext, build_numeric};
use sim_rules::cultivation::ladder;
use sim_state::WorldDb;
use sim_world::build_gen::preflight::{
    PreflightArt, PreflightContext, PreflightInput, PreflightReport, PreflightScopedMod,
    PreflightStateDef, PreflightStatusDef, analyze, analyze_person, analyze_with_gd,
    min_time_to_n_casts, states_can_coexist,
};

static GD_CACHE: OnceLock<Result<GameData, String>> = OnceLock::new();

fn load_gd() -> Result<&'static GameData, String> {
    GD_CACHE
        .get_or_init(|| {
            let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
            GameData::load(&FsAssetSource::new(dir, None))
                .map_err(|e| format!("load GameData: {e}"))
        })
        .as_ref()
        .map_err(Clone::clone)
}

fn sorted_ids(ids: &[String]) -> Vec<String> {
    let mut out = ids.to_vec();
    out.sort();
    out
}

fn conflict_codes(rep: &PreflightReport) -> Vec<String> {
    rep.clock_conflicts
        .iter()
        .map(|c| c.detail_code.clone())
        .collect()
}

fn art(id: &str, el: &str, tags: &[&str], c_art: f64, cd: f64) -> PreflightArt {
    PreflightArt {
        id: id.to_owned(),
        name: id.to_owned(),
        element: el.to_owned(),
        tags: tags.iter().map(|s| (*s).to_owned()).collect(),
        is_offensive: c_art > 0.0,
        c_art,
        cooldown: cd,
        ..PreflightArt::default()
    }
}

fn check_rule(
    gd: &GameData,
    label: &str,
    arts: Vec<PreflightArt>,
    held: &[&str],
    want_code: &str,
    want_kind: Option<&str>,
) {
    let input = PreflightInput {
        candidate_arts: arts,
        ..PreflightInput::default()
    };
    let ctx = PreflightContext {
        held_effects: held.iter().map(|s| (*s).to_owned()).collect(),
        ..PreflightContext::default()
    };
    let res = analyze_with_gd(&input, &ctx, gd);
    let codes = conflict_codes(&res);
    if let Some(wk) = want_kind {
        assert!(
            codes.iter().any(|c| c == want_code),
            "{label}: want '{want_code}', got {codes:?}"
        );
        let found = res
            .clock_conflicts
            .iter()
            .find(|c| c.detail_code == want_code)
            .map(|c| c.kind.as_str());
        assert_eq!(found, Some(wk), "{label}: kind mismatch");
    } else {
        assert!(
            !codes.iter().any(|c| c == want_code),
            "{label}: unexpected '{want_code}', got {codes:?}"
        );
    }
}

fn mk_live_person(
    gd: &GameData,
    id: u32,
    elements: &[(&str, f64)],
    variants: &[(&str, f64)],
    realm_idx: i64,
) -> PersonRecord {
    let lv = ladder::stage_first_level(gd, realm_idx, 0);
    let el_map: serde_json::Map<String, Value> = elements
        .iter()
        .map(|&(k, v)| (k.to_owned(), json!(v)))
        .collect();
    let var_map: serde_json::Map<String, Value> = variants
        .iter()
        .map(|&(k, v)| (k.to_owned(), json!(v)))
        .collect();
    let pid = PersonId::new(NonZeroU32::new(id).unwrap_or(NonZeroU32::MIN));
    PersonRecord {
        id: pid.to_string(),
        name: "Preflight Test Cultivator".to_owned(),
        alive: true,
        is_player: true,
        realm_index: realm_idx,
        level: lv,
        level_peak: lv,
        thien_phu: Some(ThienPhuRecord {
            ngo_tinh: 60.0,
            can_cot: 60.0,
            khi_van: 60.0,
            than_hon: 60.0,
            dao_tam: 60.0,
            mi_luc: 60.0,
            nghi_luc: 60.0,
        }),
        linh_can: Some(
            json!({"elements": Value::Object(el_map), "variants": Value::Object(var_map)}),
        ),
        ..PersonRecord::default()
    }
}

fn compile_arts(
    gd: &GameData,
    person: &PersonRecord,
    art_entries: Vec<Value>,
    tech_effects: Vec<&str>,
    purity: Value,
) -> Result<Vec<String>, String> {
    let mut k = constants_from_game_data(gd)?;
    let lib = compile_library(&mut k, gd)?;
    let build = json!({
        "name": person.name,
        "realm": person.realm_index,
        "layers": [1.0, 1.0, 1.0, 1.0, 1.0],
        "purity": purity,
        "arts": art_entries,
        "tech_effects": tech_effects,
    });
    let prof = compile_build_json(&k, &lib, &build)?;
    let mut ids: Vec<String> = prof.arts.iter().map(|a| a.base.id.clone()).collect();
    ids.sort();
    Ok(ids)
}

fn lib_arts(ids: &[&str]) -> Vec<Value> {
    ids.iter().map(|id| json!({"lib": id})).collect()
}

// =============================================================================
// 1. Table-Driven Clock Conflicts (All 9 Rules), Stance Cap, & Scoped Speed
// =============================================================================
#[test]
fn clock_conflicts_all_nine_rules_table_driven() {
    let gd = load_gd().expect("gd");
    let bleed = || PreflightArt {
        statuses: vec![PreflightStatusDef {
            id: "bleed".to_owned(),
            dur: 4.0,
        }],
        ..art("slow-bleed-cut", "metal", &["metal", "sword"], 1.5, 5.0)
    };
    let soul = |cd| PreflightArt {
        soul_pct: 0.12,
        is_offensive: true,
        ..art("soul-chime", "", &["soul"], 0.0, cd)
    };
    let qdc = || art("quick-draw-cut", "metal", &["metal", "sword"], 1.6, 1.5);
    let rooted = || art("rooted-form", "wood", &["wood", "stance"], 0.0, 6.0);
    let hpe = || {
        art(
            "the-handle-points-east",
            "metal",
            &["metal", "sword"],
            1.5,
            4.0,
        )
    };
    let rem = || art("remnant-next-movement", "", &["song", "hit"], 1.4, 3.5);
    let flute = || art("jade-flute-note", "", &["song", "hit"], 1.1, 3.0);
    let cwp = || art("counterweight-palm", "earth", &["earth", "palm"], 1.6, 4.0);
    let coin = |rolled| PreflightArt {
        is_common_rolled: rolled,
        ..art("coin-shot", "", &["metal", "quick"], 0.8, 1.0)
    };
    let assay = || art("assay-the-ore", "", &["metal"], 1.5, 4.0);
    let branch = || art("a-branch-in-spring", "wood", &["wood"], 1.2, 6.5);
    let pot = || art("the-pot-is-finished", "", &["stance"], 0.0, 6.0);
    let flame = || art("flame-slash", "fire", &["fire"], 1.3, 3.0);
    let tide = || art("tide-slash", "water", &["water"], 1.2, 3.0);
    let rolled_seal = || PreflightArt {
        is_common_rolled: true,
        ..art("seal-slam", "", &["seal"], 3.0, 5.0)
    };

    let thorn = || art("thorn-rain", "wood", &["wood", "hit"], 1.2, 3.0);
    let wslash = || art("wood-slash", "wood", &["wood", "hit"], 1.2, 3.0);
    let fpalm = || art("fire-palm", "fire", &["fire", "palm"], 1.2, 3.0);
    let ejab = || art("ember-jab", "fire", &["fire", "quick"], 0.9, 2.0);
    let sblaze = || art("slow-blaze", "fire", &["fire"], 2.0, 3.5);
    let vneedle = || art("venom-needle", "wood", &["wood", "poison"], 1.0, 3.0);
    let chk = |a, h, code, kind| check_rule(gd, code, a, h, code, kind);

    // Rules 1..9 (trigger & non-trigger pairs)
    chk(
        vec![rooted(), thorn()],
        &[],
        "rooted_thorn_rain",
        Some("stance_suppression"),
    );
    chk(vec![rooted(), wslash()], &[], "rooted_thorn_rain", None);
    chk(
        vec![hpe(), fpalm()],
        &[],
        "handle_points_east_non_metal",
        Some("sequence_breaker"),
    );
    chk(
        vec![hpe(), qdc(), rolled_seal()],
        &[],
        "handle_points_east_non_metal",
        None,
    );
    chk(
        vec![rem(), flute()],
        &[],
        "remnant_song_reset",
        Some("sequence_breaker"),
    );
    chk(
        vec![rem(), flute()],
        &["Unbroken Measure"],
        "remnant_song_reset",
        None,
    );
    chk(
        vec![cwp(), ejab()],
        &[],
        "counterweight_fast_break",
        Some("sequence_breaker"),
    );
    chk(
        vec![cwp(), qdc(), sblaze()],
        &[],
        "counterweight_fast_break",
        None,
    );
    chk(
        vec![coin(false), assay()],
        &[],
        "coin_shot_poacher",
        Some("charge_poacher"),
    );
    chk(vec![coin(true), assay()], &[], "coin_shot_poacher", None);
    chk(
        vec![soul(3.5)],
        &["Read Aloud"],
        "read_aloud_window",
        Some("clock_window"),
    );
    chk(vec![soul(2.8)], &["Read Aloud"], "read_aloud_window", None);
    chk(
        vec![branch()],
        &[],
        "branch_in_spring_decay",
        Some("clock_window"),
    );
    chk(
        vec![branch(), vneedle()],
        &[],
        "branch_in_spring_decay",
        None,
    );
    chk(
        vec![pot(), flame()],
        &[],
        "pot_finished_window",
        Some("clock_window"),
    );
    chk(
        vec![pot(), flame(), tide()],
        &[],
        "pot_finished_window",
        None,
    );
    chk(
        vec![bleed()],
        &[],
        "sole_art_cd_exceeds_decay",
        Some("cd_exceeds_decay"),
    );
    chk(vec![bleed(), qdc()], &[], "sole_art_cd_exceeds_decay", None);
}

#[test]
fn stance_cap_and_scoped_art_speed_modifying_eff_cd() {
    let gd = load_gd().expect("gd");
    let st = |id: &str, grp: &str| PreflightStateDef {
        id: id.to_owned(),
        stance_group: grp.to_owned(),
        coexists_with_any: true,
        coexists_with: vec![],
    };
    assert!(!states_can_coexist(
        &st("st_a", "breath"),
        &st("st_b", "breath")
    ));
    assert!((min_time_to_n_casts(3, &[2.8]) - 5.6).abs() < 1e-4);
    assert!((min_time_to_n_casts(3, &[3.5]) - 7.0).abs() < 1e-4);

    // 1. stance_cap: 3 mutually coexisting stances exceed the 2-stance cap without pairwise clashes.
    let mk_st = |id: &str, tag: &str, sid: &str, grp: &str| PreflightArt {
        states: vec![st(sid, grp)],
        ..art(id, "", &["stance", tag], 0.0, 6.0)
    };
    let cap_in = PreflightInput {
        candidate_arts: vec![
            mk_st("stance-breath-a", "water", "st_breath", "breath"),
            mk_st("stance-guard-b", "earth", "st_guard", "guard"),
            mk_st("stance-foot-c", "wind", "st_foot", "footwork"),
            art("finisher-hit", "", &["sword"], 1.2, 3.0),
        ],
        ..PreflightInput::default()
    };
    let res_cap = analyze_with_gd(&cap_in, &PreflightContext::default(), gd);
    assert_eq!(res_cap.coexisting_stance_pairs.len(), 3);
    assert_eq!(res_cap.stance_clashes.len(), 1);
    assert_eq!(res_cap.stance_clashes[0].reason, "stance_cap");

    // 2. Scoped art_speed_pct modifies eff_cd: wrong scope leaves conflict; matching scope clears it.
    let spd = |id: &str, scope: &str, value: f64| PreflightScopedMod {
        source_id: id.to_owned(),
        source_name: id.to_owned(),
        source_kind: "notable".to_owned(),
        stat: "art_speed_pct".to_owned(),
        scope: vec![scope.to_owned()],
        value,
    };
    let mut ra = PreflightInput {
        candidate_arts: vec![PreflightArt {
            soul_pct: 0.12,
            is_offensive: true,
            ..art("soul-chime", "", &["soul"], 0.0, 3.5)
        }],
        scoped_mods: vec![spd("n_wrong", "fire", 50.0)],
        ..PreflightInput::default()
    };
    let ra_ctx = PreflightContext {
        held_effects: vec!["Read Aloud".to_owned()],
        ..PreflightContext::default()
    };
    assert!(
        conflict_codes(&analyze_with_gd(&ra, &ra_ctx, gd))
            .contains(&"read_aloud_window".to_owned())
    );
    ra.scoped_mods = vec![spd("n_soul_spd", "soul", 25.0)];
    assert!(
        !conflict_codes(&analyze_with_gd(&ra, &ra_ctx, gd))
            .contains(&"read_aloud_window".to_owned())
    );

    let sole_fast = PreflightInput {
        candidate_arts: vec![PreflightArt {
            statuses: vec![PreflightStatusDef {
                id: "bleed".to_owned(),
                dur: 4.0,
            }],
            ..art("slow-bleed-cut", "metal", &["metal", "sword"], 1.5, 5.0)
        }],
        scoped_mods: vec![spd("it_spd", "sword", 25.0)],
        ..PreflightInput::default()
    };
    assert!(
        !conflict_codes(&analyze_with_gd(
            &sole_fast,
            &PreflightContext::default(),
            gd
        ))
        .contains(&"sole_art_cd_exceeds_decay".to_owned())
    );
}

// =============================================================================
// 2. Live PersonRecord Extraction: Named + Rolled Items, Way Arts, Mastery, StatSheet
// =============================================================================
#[test]
fn live_person_extraction_items_way_arts_mastery_and_stat_sheet() {
    let mut gd = load_gd().expect("gd").clone();
    let mut kiem_way = gd.dao_ways.get_by_key("kiem").expect("way 'kiem'").clone();
    kiem_way
        .nodes
        .iter_mut()
        .find(|n| n.local_id == 1)
        .expect("node 1")
        .art_id = Some("quick-draw-cut".to_owned());
    gd.dao_ways.intern("kiem".to_owned(), kiem_way);

    let fire_grp = gd
        .dao_do_masteries
        .groups
        .get_mut("fire_offense")
        .expect("fire_offense");
    let mast_opt_id = fire_grp.options[0].id.clone();
    fire_grp.options[0].effect = "Iron Covenant".to_owned();

    let mut db = WorldDb::new();
    let mut person = mk_live_person(&gd, 10, &[("kim", 65.0), ("hoa", 50.0)], &[], 2);
    person.tree_nodes = vec![9000]; // Keen Edge -> zeroes block_rating.
    person.ways_unlocked = Some(json!(["kiem"]));
    person.way_nodes_open = Some(json!({"kiem": [0, 1]}));
    person.dao_do_masteries = Some(json!({"fire_offense": mast_opt_id}));
    person.quest_boons = Some(json!([{
        "quest_id": "test_sheet_boon",
        "mods": [{"stat": "block_rating", "value": 42.0}, {"stat": "healing_pct", "value": 16.0}],
    }]));

    let named_id = ItemId::from_u32(1).expect("i1");
    let rolled_id = ItemId::from_u32(2).expect("i2");
    db.upsert_item(
        named_id,
        ItemRecord {
            id: named_id.to_string(),
            owner_id: Some(person.id.clone()),
            kind: Some("artifact".to_owned()),
            name: Some("Horn-String Watch Bow".to_owned()),
            named: Some("blade-horn-string-bow".to_owned()),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        rolled_id,
        ItemRecord {
            id: rolled_id.to_string(),
            owner_id: Some(person.id.clone()),
            kind: Some("artifact".to_owned()),
            name: Some("Carved Jade Seal".to_owned()),
            base: Some("an".to_owned()),
            affixes: Some(json!([
                {"stat": "attack_pct", "value": 12.0, "scope": ["seal"]},
                {"stat": "attack_pct", "value": 9.0, "scope": ["fan"]},
            ])),
            ..ItemRecord::default()
        },
    );
    person.equipped = Some(json!([named_id.to_string(), rolled_id.to_string()]));
    db.upsert_person(PersonId::from_u32(10).expect("p10"), person.clone());

    let sheet = build_numeric(&person, &gd, &SheetContext::default());
    let res = analyze_person(&person, &gd, Some(&db), Some(&sheet));

    assert!(res.active_art_ids.contains(&"pinning-arrow".to_owned()));
    assert!(res.active_art_ids.contains(&"seal-slam".to_owned()));
    assert!(res.active_art_ids.contains(&"quick-draw-cut".to_owned()));
    assert!(
        res.stat_overrides
            .get("block_rating")
            .expect("Keen Edge")
            .before
            >= 42.0
    );
    assert_eq!(
        res.stat_overrides
            .get("crit_chance")
            .expect("Iron Covenant")
            .source_name,
        "Iron Covenant"
    );
    assert!(
        !res.item_matches
            .get(&named_id.to_string())
            .expect("named im")
            .inactive
    );
    assert!(
        res.item_matches
            .get(&rolled_id.to_string())
            .expect("rolled im")
            .matched_art_count
            >= 1
    );
    assert!(res.scoped_matches.iter().any(|sm| {
        sm.source_id == rolled_id.to_string() && sm.scope.iter().any(|s| s == "fan") && sm.inactive
    }));
    assert!(res.dead_healing);
    assert_eq!(
        person
            .equipped
            .as_ref()
            .and_then(Value::as_array)
            .map(Vec::len),
        Some(2)
    );
}

// =============================================================================
// 3. Direct Combat Compiler Parity: art_tag_grant + only_tag, root_has, root_lacks, adapted_copy
// =============================================================================
#[test]
fn compiler_parity_art_tag_grant_before_only_tag() {
    let mut gd = load_gd().expect("gd").clone();
    gd.combat_effects.intern(
        "Test Wind Only".to_owned(),
        CombatEffectDef {
            key: "Test Wind Only".to_owned(),
            only_tag: Some("wind".to_owned()),
            ..CombatEffectDef::default()
        },
    );

    let mut person = mk_live_person(&gd, 20, &[("kim", 65.0)], &[], 2);
    let arts = &["quick-draw-cut", "through-the-mountain", "ask"];
    let mut tdef = PersonTechDefRecord {
        tech_id: "t_wind_blade".to_owned(),
        name: "Gale-Edge Sword Canon".to_owned(),
        tier: 1,
        tech_kind: "main".to_owned(),
        names: vec!["kim".to_owned()],
        layers: 9,
        abilities: arts
            .iter()
            .map(|a| ItemAbilityEntry {
                ability_id: (*a).to_owned(),
                unlock_layer: 1.0,
            })
            .collect(),
        effects: vec![
            json!({"name": "Gale-Edge Sword Heart", "unlock_layer": 1}),
            json!({"name": "Test Wind Only", "unlock_layer": 1}),
        ],
        passives: Some(vec![
            json!({"key": "attack_pct", "value": 15.0, "scope": ["phong"]}),
        ]),
        ..PersonTechDefRecord::default()
    };
    person.techniques.insert(
        "t_wind_blade".to_owned(),
        PersonTechRecord {
            layer: Some(3),
            def: Some(Arc::new(tdef.clone())),
            ..PersonTechRecord::default()
        },
    );
    person.main_tech = Some("t_wind_blade".to_owned());

    let effs_on = vec!["Gale-Edge Sword Heart", "Test Wind Only"];
    let compiled_ids = compile_arts(
        &gd,
        &person,
        lib_arts(arts),
        effs_on,
        json!({"metal": 65.0}),
    )
    .expect("on");
    let pf = analyze_person(&person, &gd, None, None);
    let want = vec![
        "quick-draw-cut".to_owned(),
        "through-the-mountain".to_owned(),
    ];
    assert_eq!(compiled_ids, want);
    assert_eq!(sorted_ids(&pf.active_art_ids), compiled_ids);
    assert_eq!(sorted_ids(&pf.stripped_art_ids), vec!["ask".to_owned()]);
    assert_eq!(
        pf.scoped_matches
            .iter()
            .find(|sm| sm.source_id == "t_wind_blade" && sm.scope.iter().any(|s| s == "phong"))
            .map(|sm| sm.matched_art_count),
        Some(2)
    );

    tdef.effects = vec![json!({"name": "Test Wind Only", "unlock_layer": 1})];
    person.techniques.insert(
        "t_wind_blade".to_owned(),
        PersonTechRecord {
            layer: Some(3),
            def: Some(Arc::new(tdef)),
            ..PersonTechRecord::default()
        },
    );
    let compiled_off = compile_arts(
        &gd,
        &person,
        lib_arts(arts),
        vec!["Test Wind Only"],
        json!({"metal": 65.0}),
    )
    .expect("off");
    let pf_off = analyze_person(&person, &gd, None, None);
    assert!(compiled_off.is_empty());
    assert_eq!(sorted_ids(&pf_off.active_art_ids), compiled_off);
    assert_eq!(pf_off.stripped_art_ids.len(), 3);
}

#[test]
fn compiler_parity_root_has_root_lacks_and_adapted_copy() {
    let gd = load_gd().expect("gd");
    let mk_tech = |tid: &str, names: &[&str], arts: &[&str], adapted: bool| PersonTechRecord {
        layer: Some(3),
        adapted_copy: Some(adapted),
        def: Some(Arc::new(PersonTechDefRecord {
            tech_id: tid.to_owned(),
            name: tid.to_owned(),
            tier: 1,
            tech_kind: "main".to_owned(),
            names: names.iter().map(|s| (*s).to_owned()).collect(),
            layers: 9,
            adapted_copy: adapted,
            abilities: arts
                .iter()
                .map(|a| ItemAbilityEntry {
                    ability_id: (*a).to_owned(),
                    unlock_layer: 1.0,
                })
                .collect(),
            ..PersonTechDefRecord::default()
        })),
        ..PersonTechRecord::default()
    };

    let run_case = |id: u32,
                    vars: &[(&str, f64)],
                    names: &[&str],
                    arts: &[&str],
                    adapted: bool,
                    purity: Value|
     -> (Vec<String>, PreflightReport) {
        let mut p = mk_live_person(gd, id, &[("kim", 65.0)], vars, 2);
        p.techniques
            .insert("t".to_owned(), mk_tech("t", names, arts, adapted));
        p.main_tech = Some("t".to_owned());
        let entries = if adapted {
            arts.iter()
                .map(|a| json!({"lib": a, "adapted_copy": true}))
                .collect()
        } else {
            lib_arts(arts)
        };
        let comp = compile_arts(gd, &p, entries, vec![], purity).expect("compile");
        let pf = analyze_person(&p, gd, None, None);
        assert_eq!(sorted_ids(&pf.active_art_ids), comp);
        (comp, pf)
    };

    let mix = &[
        "the-chain-carries-it-down",
        "bronze-answers",
        "quick-draw-cut",
    ];
    // (a) kim=65, loi=0 -> root_has(thunder) locks the-chain-carries-it-down; root_lacks allows bronze-answers.
    let (comp_a, pf_a) = run_case(
        30,
        &[("loi", 0.0)],
        &["kim"],
        mix,
        false,
        json!({"metal": 65.0}),
    );
    assert_eq!(comp_a, vec!["bronze-answers", "quick-draw-cut"]);
    assert_eq!(pf_a.root_locked_arts.len(), 1);
    assert_eq!(pf_a.root_locked_arts[0].art_id, "the-chain-carries-it-down");
    assert_eq!(pf_a.root_locked_arts[0].gate, "root_has");

    // (b) kim=65, loi=25 -> root_has unlocks thunder art; root_lacks(thunder) locks bronze-answers.
    let (comp_b, pf_b) = run_case(
        31,
        &[("loi", 25.0)],
        &["kim"],
        mix,
        false,
        json!({"metal": 65.0, "thunder": 25.0}),
    );
    assert_eq!(comp_b, vec!["quick-draw-cut", "the-chain-carries-it-down"]);
    assert_eq!(pf_b.root_locked_arts.len(), 1);
    assert_eq!(pf_b.root_locked_arts[0].art_id, "bronze-answers");
    assert_eq!(pf_b.root_locked_arts[0].gate, "root_lacks");
    assert_eq!(pf_b.root_locked_arts[0].elem_key, "loi");
    assert_eq!(pf_b.root_locked_arts[0].required, 0);
    assert!((pf_b.root_locked_arts[0].current - 25.0).abs() < 1e-4);

    // (c) adapted_copy bypasses BOTH root_has (loi=0) and root_lacks (loi=25) in compiler & preflight.
    let (_, pf_ah) = run_case(
        32,
        &[],
        &["loi"],
        &["the-chain-carries-it-down"],
        true,
        json!({"metal": 65.0}),
    );
    assert!(
        pf_ah
            .adapted_art_ids
            .contains(&"the-chain-carries-it-down".to_owned())
    );
    assert!(pf_ah.root_locked_arts.is_empty());

    let (_, pf_al) = run_case(
        33,
        &[("loi", 25.0)],
        &["tho"],
        &["bronze-answers"],
        true,
        json!({"metal": 65.0, "thunder": 25.0}),
    );
    assert!(pf_al.adapted_art_ids.contains(&"bronze-answers".to_owned()));
    assert!(pf_al.root_locked_arts.is_empty());

    // (d) String-form root_has/root_lacks resolving English fire/metal against Vietnamese hoa/kim.
    let mut roots = OrdMap::new();
    roots.insert("hoa".to_owned(), 40.0);
    roots.insert("kim".to_owned(), 50.0);
    let pf_d = analyze(&PreflightInput {
        root_purity: roots,
        candidate_arts: vec![
            PreflightArt {
                root_lacks: vec!["fire".to_owned()],
                ..art("frost-oath", "water", &["water"], 1.2, 3.0)
            },
            PreflightArt {
                root_has: vec!["metal".to_owned()],
                ..art("metal-cut", "metal", &["metal"], 1.0, 2.5)
            },
        ],
        ..PreflightInput::default()
    });
    assert_eq!(
        sorted_ids(&pf_d.active_art_ids),
        vec!["metal-cut".to_owned()]
    );
    assert_eq!(pf_d.root_locked_arts.len(), 1);
    assert_eq!(pf_d.root_locked_arts[0].elem_key, "hoa");
}
