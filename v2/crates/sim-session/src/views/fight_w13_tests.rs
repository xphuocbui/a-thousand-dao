//! Wave 13 deterministic unit tests for FormationBoard and Combat Compiler (`5C` fight slice).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_combat::compiler::compile_build_json;
use sim_core::{IdKey, ItemId, PersonId, PlaceId};
use sim_data::records_entities::{
    ItemAbilityEntry, PersonDiagramRecord, PersonTechDefRecord, PersonTechRecord, SkillEntryRecord,
    ThienPhuRecord,
};
use sim_data::{DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord};
use sim_state::{Holder, SessionState, WorldDb};

use super::fight_compile::fight_compile_loadout::combat_env_digest;
use super::fight_compile::{
    CompileGraphs, build_full_sheet, get_or_compile_combat_env_arc, person_to_sim_build_full,
};
use super::{build_formation_board, run_live_practice_fight_with_graphs};

fn shared_gd() -> Result<&'static GameData, String> {
    static GD: OnceLock<Result<GameData, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| format!("load GameData: {e}"))
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn make_person(
    raw_id: u32,
    is_player: bool,
    realm: i64,
) -> Result<(PersonId, PersonRecord), String> {
    let pid = PersonId::from_raw(raw_id).ok_or_else(|| "nonzero person id".to_owned())?;
    let rec = PersonRecord {
        id: pid.to_string(),
        name: format!("Fighter {raw_id}"),
        alive: true,
        is_player,
        age: 30.0,
        realm_index: realm,
        level: 20,
        level_peak: 20,
        vitality: 1.0,
        thien_phu: Some(ThienPhuRecord {
            ngo_tinh: 55.0,
            can_cot: 55.0,
            than_hon: 55.0,
            khi_van: 50.0,
            dao_tam: 55.0,
            mi_luc: 50.0,
            nghi_luc: 50.0,
        }),
        linh_can: Some(json!({"elements": {"hoa": 80.0}})),
        ..PersonRecord::default()
    };
    Ok((pid, rec))
}

fn add_item(db: &mut WorldDb, raw_id: u32, mut it: ItemRecord) -> Result<String, String> {
    let iid = ItemId::from_raw(raw_id).ok_or_else(|| "nonzero item id".to_owned())?;
    let key = iid.to_string();
    it.id = key.clone();
    db.upsert_item(iid, it);
    Ok(key)
}

fn add_talisman(
    db: &mut WorldDb,
    raw_id: u32,
    owner: &str,
    tpl: &str,
    tier: i64,
    qty: f64,
    reserved: bool,
) -> Result<String, String> {
    add_item(
        db,
        raw_id,
        ItemRecord {
            owner_id: Some(owner.to_owned()),
            kind: Some("talisman".to_owned()),
            template_id: Some(tpl.to_owned()),
            tier: Some(tier),
            qty: Some(qty),
            reserved: reserved.then_some(true),
            ..ItemRecord::default()
        },
    )
}

fn has_effect_id(bf: &Value, id: &str) -> bool {
    bf.get("effects")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter()
                .any(|e| e.get("id").and_then(Value::as_str) == Some(id))
        })
}

fn belt_effects(bf: &Value) -> Vec<&Value> {
    bf.get("effects")
        .and_then(Value::as_array)
        .map(|arr| {
            arr.iter()
                .filter(|e| {
                    e.get("id")
                        .and_then(Value::as_str)
                        .is_some_and(|s| s.starts_with("combat_belt:"))
                })
                .collect()
        })
        .unwrap_or_default()
}

/// `RC5C-P0-02` (`IC-01` `SetFightPrep`):
/// `FormationBoardView` and `fight_compile_talismans` read `diag.{offense,defense}_talisman`,
/// emit `prep:*` and `shield_prep_pts`, and skip `reserved: true` stacks.
#[test]
fn formation_board_and_combat_compiler_read_diag_fight_prep() -> Result<(), String> {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut player) = make_person(1, true, 2)?;
    let off_id = add_talisman(&mut db, 10, &player.id, "liet_hoa_phu", 1, 2.0, false)?;
    let def_id = add_talisman(&mut db, 11, &player.id, "huyen_thuan_phu", 1, 2.0, false)?;
    // RC15-5C-07: `huyen_thuan_phu` counts only beside a slotted shield ward.
    let ward_id = add_talisman(&mut db, 12, &player.id, "kim_cuong", 1, 1.0, false)?;
    player.slotted_talismans = Some(json!([{ "item_id": ward_id, "free_slot": false }]));
    player.diagram_preset_foreseen = Some(PersonDiagramRecord {
        id: "truong_xa".to_owned(),
        diagram_id: Some("truong_xa".to_owned()),
        level: 1,
        lay: true,
        offense_talisman: Some(off_id.clone()),
        defense_talisman: Some(def_id.clone()),
        ..PersonDiagramRecord::default()
    });
    db.upsert_person(pid, player.clone());
    let session = SessionState {
        player_id: player.id.clone(),
        ..SessionState::default()
    };

    let board = build_formation_board(None, "foreseen", &session, &db, Some(gd))
        .ok_or_else(|| "expected FormationBoardView".to_owned())?;
    assert_eq!(board.offense_talisman.as_deref(), Some(off_id.as_str()));
    assert_eq!(board.defense_talisman.as_deref(), Some(def_id.as_str()));

    let bf = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    assert!(has_effect_id(&bf, "prep:liet_hoa_phu"));
    let shield_pts = bf
        .get("ward")
        .and_then(|w| w.get("shield_prep_pts"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    assert!(shield_pts > 0.0, "expected shield_prep_pts > 0");

    for raw in [10_u32, 11_u32] {
        if let Some(it) = ItemId::from_raw(raw).and_then(|id| db.items.get_mut(id)) {
            it.reserved = Some(true);
        }
    }
    let bf_res = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    assert!(!has_effect_id(&bf_res, "prep:liet_hoa_phu"));
    assert!(
        bf_res
            .get("ward")
            .and_then(|w| w.get("shield_prep_pts"))
            .is_none()
    );
    Ok(())
}

/// `RC-W3CL04-01`: the board sends the effective diagram level, so Realm 0 states whose slots, feeds and
/// 1-stone fuel look alike (`tho_bich` L1-3, `tam_tai` L1-2) are not left to inference.
#[test]
fn formation_board_emits_authoritative_active_diagram_level_at_realm_0() -> Result<(), String> {
    let gd = shared_gd()?;
    for (diagram, stored, skill, want) in [
        ("tho_bich", 3, 4, 3),
        ("tam_tai", 2, 4, 2),
        ("tho_bich", 3, 0, 1),
        ("tho_bich", 9, 4, 3),
    ] {
        let mut db = WorldDb::default();
        let (pid, mut player) = make_person(1, true, 0)?;
        player.skills.get_or_insert_default().insert(
            "tran_phap".to_owned(),
            SkillEntryRecord {
                level: skill,
                xp: 0.0,
            },
        );
        player.known_diagrams = vec![json!({ "id": diagram, "level": stored })];
        player.diagram = Some(PersonDiagramRecord {
            id: diagram.to_owned(),
            diagram_id: Some(diagram.to_owned()),
            level: stored,
            lay: true,
            ..PersonDiagramRecord::default()
        });
        let session = SessionState {
            player_id: player.id.clone(),
            ..SessionState::default()
        };
        db.upsert_person(pid, player);
        let board = build_formation_board(None, "default", &session, &db, Some(gd))
            .ok_or_else(|| "expected FormationBoardView".to_owned())?;
        let case = format!("{diagram} stored L{stored}, skill {skill}");
        assert_eq!(board.active_diagram_id.as_deref(), Some(diagram), "{case}");
        assert!((board.stone_fuel_cost - 1.0).abs() < 1e-9, "{case}");
        assert_eq!(board.active_diagram_level, Some(want), "{case}");
    }
    Ok(())
}

/// `RC5C-P0-04`:
/// Ward talisman divided by `w_ref = 2.587` (not `1.0`), `art_cap` enforced so `compile_build_json`
/// never overflows, `(tpl, tier)` stacks summed, and `!reserved` + typed `pb_item.blind_auto_arm`
/// enforced on talismans and Phù Bảo.
#[test]
fn talisman_compiler_w_ref_2587_art_cap_and_stack_sum() -> Result<(), String> {
    let gd = shared_gd()?;
    let (k, lib) = get_or_compile_combat_env_arc(gd)?;
    let mut db = WorldDb::default();
    let (pid, mut player) = make_person(2, true, 0)?;

    let kc1 = add_talisman(&mut db, 20, &player.id, "kim_cuong", 0, 1.0, false)?;
    let _kc2 = add_talisman(&mut db, 21, &player.id, "kim_cuong", 0, 2.0, false)?;
    let _kc_res = add_talisman(&mut db, 22, &player.id, "kim_cuong", 0, 5.0, true)?;
    player.slotted_talismans = Some(json!([
        { "item_id": kc1, "template_id": "kim_cuong", "free_slot": false }
    ]));

    let pb_id = add_item(
        &mut db,
        23,
        ItemRecord {
            owner_id: Some(player.id.clone()),
            kind: Some("talisman".to_owned()),
            is_phu_bao: Some(true),
            tier: Some(2),
            charges: Some(3.0),
            max_charges: Some(3.0),
            sealed_art_id: Some("a-branch-in-spring".to_owned()),
            sealed_element: Some("moc".to_owned()),
            sealed_l4_pts: Some(json!(20.0)),
            blind_auto_arm: Some(false),
            ..ItemRecord::default()
        },
    )?;
    player.slotted_phu_bao = Some(json!({ "item_id": pb_id }));
    player
        .extras
        .insert("diagram_blind".to_owned(), json!(true));
    db.upsert_person(pid, player.clone());

    let bf = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    let kc_art = bf
        .get("arts")
        .and_then(Value::as_array)
        .and_then(|arr| {
            arr.iter()
                .find(|a| a.get("id").and_then(Value::as_str) == Some("tal:kim_cuong:t0"))
        })
        .ok_or_else(|| "expected tal:kim_cuong:t0".to_owned())?;
    assert_eq!(
        kc_art.get("talisman_stock").and_then(Value::as_i64),
        Some(3)
    );
    let ward_s = kc_art
        .get("talisman_ward_s")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let w_ref = gd
        .combat_library_meta
        .constants
        .get("w_ref")
        .and_then(DataVal::as_f64)
        .unwrap_or(2.587);
    assert!((w_ref - 2.587).abs() < 1e-6);
    let u0 = gd.combat_engine.u.first().copied().unwrap_or(6.31);
    let s_tal = gd
        .crafting_talismans
        .talismans
        .get_by_key("kim_cuong")
        .and_then(|d| d.fields.get("art_spec"))
        .and_then(|a| a.get("s_tal"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.0);
    let stage_m = sim_rules::cultivation::ladder::stage_mult(gd, player.stage);
    let expected = s_tal * u0 * stage_m * ((1.4 * 1.0 * 1.1 / w_ref) * 1.2);
    assert!(
        (ward_s - expected).abs() < 0.05,
        "ward_s={ward_s} expected={expected}"
    );

    let pb = bf
        .get("phu_bao")
        .ok_or_else(|| "expected phu_bao".to_owned())?;
    assert_eq!(pb.get("armed").and_then(Value::as_bool), Some(false));
    assert_eq!(pb.get("element").and_then(Value::as_str), Some("wood"));

    if let Some(it) = ItemId::from_raw(23).and_then(|id| db.items.get_mut(id)) {
        it.reserved = Some(true);
    }
    assert!(
        person_to_sim_build_full(&player, &db, gd, CompileGraphs::default())
            .get("phu_bao")
            .is_none()
    );

    // Fill realm-0 `art_cap` (3) + add 2 non-free slotted talismans -> compile must succeed (no overflow).
    let hc = add_talisman(&mut db, 24, &player.id, "hoa_cau", 0, 2.0, false)?;
    let tt = add_talisman(&mut db, 25, &player.id, "thanh_tam", 0, 2.0, false)?;
    let abilities: Vec<ItemAbilityEntry> = gd
        .combat_arts
        .iter()
        .take(3)
        .map(|(_, aid, _)| ItemAbilityEntry {
            ability_id: aid.to_owned(),
            unlock_layer: 1.0,
        })
        .collect();
    player.main_tech = Some("cap_test_tech".to_owned());
    player.techniques.insert(
        "cap_test_tech".to_owned(),
        PersonTechRecord {
            layer: Some(3),
            def: Some(Arc::new(PersonTechDefRecord {
                tech_id: "cap_test_tech".to_owned(),
                name: "Cap Test".to_owned(),
                tech_kind: "main".to_owned(),
                layers: 3,
                names: vec!["hoa".to_owned()],
                abilities,
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    player.slotted_talismans = Some(json!([
        { "item_id": hc, "template_id": "hoa_cau", "free_slot": false },
        { "item_id": tt, "template_id": "thanh_tam", "free_slot": false }
    ]));
    db.upsert_person(pid, player.clone());
    let bf_cap = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    assert!(compile_build_json(&k, &lib, &bf_cap).is_ok());
    Ok(())
}

/// `RC5C-P1-03`:
/// Character without Cap #6 cannot compile `second_tech`; template-backed technique with
/// `adapted_copy: Some(true)` (mismatching root) emits `adapted_copy: true` and `0.90x` passives.
#[test]
fn slotted_techniques_enforce_cap6_and_preserve_adapted_copy() -> Result<(), String> {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut player) = make_person(3, true, 2)?;
    let (main_tpl, sec_tpl) = ("hunters-reach-canon", "nhat_thuc_huyen_quang_kinh");
    player.main_tech = Some(main_tpl.to_owned());
    player.second_tech = Some(sec_tpl.to_owned());
    for tid in [main_tpl, sec_tpl] {
        player.techniques.insert(
            tid.to_owned(),
            PersonTechRecord {
                id: Some(tid.to_owned()),
                layer: Some(6),
                adapted_copy: Some(true),
                ..PersonTechRecord::default()
            },
        );
    }
    db.upsert_person(pid, player.clone());

    let bf_no_cap6 = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    let tl = bf_no_cap6
        .get("tech_layers")
        .and_then(Value::as_object)
        .ok_or_else(|| "missing tech_layers".to_owned())?;
    assert!(tl.contains_key(main_tpl));
    assert!(!tl.contains_key(sec_tpl), "second_tech must require Cap #6");
    assert!(
        bf_no_cap6
            .get("arts")
            .and_then(Value::as_array)
            .is_some_and(|arr| arr
                .iter()
                .any(|a| a.get("adapted_copy").and_then(Value::as_bool) == Some(true)))
    );

    let mut matching = player.clone();
    matching.linh_can = Some(json!({"elements": {"kim": 80.0}}));
    let bf_match = person_to_sim_build_full(&matching, &db, gd, CompileGraphs::default());
    let find_art_speed = |bf: &Value| -> Option<f64> {
        bf.get("modifiers").and_then(Value::as_array).and_then(|a| {
            a.iter()
                .find(|m| m.get("key").and_then(Value::as_str) == Some("art_speed_pct"))
                .and_then(|m| m.get("value").and_then(Value::as_f64))
        })
    };
    let adapted_speed =
        find_art_speed(&bf_no_cap6).ok_or_else(|| "missing adapted passive".to_owned())?;
    let normal_speed =
        find_art_speed(&bf_match).ok_or_else(|| "missing normal passive".to_owned())?;
    assert!(
        (adapted_speed - normal_speed * 0.90).abs() < 1e-4,
        "adapted={adapted_speed} normal={normal_speed}"
    );

    player.capabilities = Some(json!([6]));
    let bf_cap6 = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    assert!(
        bf_cap6
            .get("tech_layers")
            .and_then(Value::as_object)
            .is_some_and(|m| m.contains_key(sec_tpl))
    );
    Ok(())
}

/// `RC5C-P1-06`:
/// Combat belt pills read typed `quality` (clamped `0..=3`, NOT `grade`), support template-keyed
/// pills, deduplicate repeated stack IDs, compute `multi_slot` after filtering invalid/reserved,
/// and are excluded in blind / rankings compiles.
#[test]
fn combat_belt_pills_read_typed_quality_and_exclude_blind_rankings() -> Result<(), String> {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut player) = make_person(4, true, 1)?;
    let pill_ok = add_item(
        &mut db,
        40,
        ItemRecord {
            owner_id: Some(player.id.clone()),
            kind: Some("pill".to_owned()),
            template_id: Some("hoi_xuan_dan".to_owned()),
            grade: Some(0),
            quality: Some(json!(9)),
            qty: Some(3.0),
            ..ItemRecord::default()
        },
    )?;
    let pill_res = add_item(
        &mut db,
        41,
        ItemRecord {
            owner_id: Some(player.id.clone()),
            kind: Some("pill".to_owned()),
            template_id: Some("tu_khi_dan".to_owned()),
            quality: Some(json!(2)),
            qty: Some(2.0),
            reserved: Some(true),
            ..ItemRecord::default()
        },
    )?;
    player.main_tech = Some("pill_belt_tech".to_owned());
    player.techniques.insert(
        "pill_belt_tech".to_owned(),
        PersonTechRecord {
            layer: Some(1),
            def: Some(Arc::new(PersonTechDefRecord {
                tech_id: "pill_belt_tech".to_owned(),
                name: "Pill Tech".to_owned(),
                tech_kind: "main".to_owned(),
                layers: 1,
                effects: vec![json!({"name": "Nine Furnaces", "unlock_layer": 1})],
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    player.extras.insert(
        "combat_belt_pills".to_owned(),
        json!([pill_res, pill_ok, pill_ok, "hoi_xuan_dan"]),
    );
    db.upsert_person(pid, player.clone());

    let bf = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    let belts = belt_effects(&bf);
    // `pill_res` is skipped; `pill_ok` (`qty: 3`) fills 3 slots via `claimed_qty_by_item` (`RC14-5C-23`, `RC14-5C-24`).
    assert_eq!(
        belts.len(),
        3,
        "reserved skipped; qty=3 stack fills 3 belt slots"
    );
    assert!(has_effect_id(&bf, "combat_belt:hoi_xuan_dan"));
    assert!(has_effect_id(&bf, "combat_belt:hoi_xuan_dan#2"));
    assert!(has_effect_id(&bf, "combat_belt:hoi_xuan_dan#3"));
    let conds = belts[0]
        .get("if")
        .and_then(Value::as_array)
        .ok_or_else(|| "missing conds".to_owned())?;
    assert!(
        conds
            .iter()
            .any(|c| c.get("read").and_then(Value::as_str) == Some("tag.belt_pill_cd"))
    );
    let val = belts[0]
        .get("do")
        .and_then(Value::as_array)
        .and_then(|a| a.first())
        .and_then(|a| a.get("burn_pill"))
        .and_then(|b| b.get("value"))
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    assert!(
        (val - 0.18 * 1.45).abs() < 1e-4,
        "quality clamped to 3 -> 1.45x, got {val}"
    );

    player.extras.shift_remove("combat_belt_pills");
    player
        .extras
        .insert("combat_belt_pill".to_owned(), json!("hoi_xuan_dan"));
    let bf_tpl = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    assert!(has_effect_id(&bf_tpl, "combat_belt:hoi_xuan_dan"));

    let mut blind_p = player.clone();
    blind_p
        .extras
        .insert("diagram_blind".to_owned(), json!(true));
    assert!(
        belt_effects(&person_to_sim_build_full(
            &blind_p,
            &db,
            gd,
            CompileGraphs::default()
        ))
        .is_empty()
    );

    let mut rank_p = player.clone();
    rank_p.extras.insert("for_ranking".to_owned(), json!(true));
    assert!(
        belt_effects(&person_to_sim_build_full(
            &rank_p,
            &db,
            gd,
            CompileGraphs::default()
        ))
        .is_empty()
    );
    Ok(())
}

/// `RC5C-P1-08` (+ `RC5C-P2-05` & `RC5C-P3-02` checks):
/// Cap #17 truncation prunes hooks of truncated beasts (zero orphans in `out["effects"]`),
/// companion beast hooks fall back to `fdef["default_element"]`, effect-granted `free_slots`
/// and all Track C fields (`carried_ground_share`, held-effect `diagram_always`, `prep_choices`,
/// `alt_arts`, `stored_jade_art`, `chosen_tag`) are emitted, and `combat_env_digest` tracks changes.
#[test]
fn fight_compile_cap17_truncation_prunes_hooks_and_emits_track_c() -> Result<(), String> {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut player) = make_person(5, true, 2)?;
    player.capabilities = Some(json!([17]));
    player.main_tech = Some("track_c_tech".to_owned());
    player.techniques.insert(
        "track_c_tech".to_owned(),
        PersonTechRecord {
            layer: Some(1),
            def: Some(Arc::new(PersonTechDefRecord {
                tech_id: "track_c_tech".to_owned(),
                name: "Track C Tech".to_owned(),
                tech_kind: "main".to_owned(),
                layers: 1,
                effects: vec![
                    json!({"name": "A Formation within the Body", "unlock_layer": 1}),
                    json!({"name": "Nine Furnaces", "unlock_layer": 1}),
                ],
                ..PersonTechDefRecord::default()
            })),
            ..PersonTechRecord::default()
        },
    );
    player.diagram_preset_ambush = Some(PersonDiagramRecord {
        id: "truong_xa".to_owned(),
        diagram_id: Some("truong_xa".to_owned()),
        level: 1,
        lay: true,
        ..PersonDiagramRecord::default()
    });
    player
        .extras
        .insert("diagram_blind".to_owned(), json!(true));
    player.prep_choice_presets = Some(json!({ "sword_stance": "keen" }));
    player
        .extras
        .insert("second_arts".to_owned(), json!(["a-branch-in-spring"]));
    player.stored_jade_art = Some("a-branch-in-spring".to_owned());
    player.si_chosen_tag = Some("sword".to_owned());
    db.upsert_person(pid, player.clone());
    db.ledger.seed_balance(&Holder::Player, 200.0);

    let b1_id = PersonId::from_raw(51).ok_or_else(|| "nonzero b1".to_owned())?;
    let b2_id = PersonId::from_raw(52).ok_or_else(|| "nonzero b2".to_owned())?;
    for (bid, name, fam, natal, lc) in [
        (b1_id, "Natal Bird", "spirit_bird", true, None),
        (
            b2_id,
            "Drop Wolf",
            "wolf_hound",
            false,
            Some(json!({"elements": {"kim": 70.0}})),
        ),
    ] {
        db.upsert_person(
            bid,
            PersonRecord {
                id: bid.to_string(),
                name: name.to_owned(),
                alive: true,
                is_beast: true,
                owner_id: Some(player.id.clone()),
                family_id: Some(fam.to_owned()),
                realm_index: 2,
                loyalty: Some(90.0),
                is_natal: Some(natal),
                hatched: Some(true),
                active_in_combat: Some(true),
                linh_can: lc,
                ..PersonRecord::default()
            },
        );
    }

    let bf = person_to_sim_build_full(&player, &db, gd, CompileGraphs::default());
    let comps = bf
        .get("companions")
        .and_then(Value::as_array)
        .ok_or_else(|| "missing comps".to_owned())?;
    assert_eq!(comps.len(), 1);
    let kept_cid = format!("beast:{b1_id}");
    let drop_cid = format!("beast:{b2_id}");
    assert_eq!(
        comps[0].get("comp_id").and_then(Value::as_str),
        Some(kept_cid.as_str())
    );
    let effs = bf
        .get("effects")
        .and_then(Value::as_array)
        .ok_or_else(|| "missing effects".to_owned())?;
    assert!(effs.iter().any(|e| {
        e.get("id")
            .and_then(Value::as_str)
            .is_some_and(|s| s.starts_with(&kept_cid))
    }));
    assert!(!effs.iter().any(|e| {
        e.get("id")
            .and_then(Value::as_str)
            .is_some_and(|s| s.starts_with(&drop_cid))
    }));

    assert_eq!(
        bf.get("free_slots")
            .and_then(|f| f.get("pill"))
            .and_then(Value::as_u64),
        Some(3)
    );
    assert!(
        bf.get("life")
            .and_then(|l| l.get("carried_ground_share"))
            .and_then(Value::as_f64)
            .is_some_and(|v| v > 0.0)
    );
    assert_eq!(
        bf.get("diagram_always").and_then(Value::as_bool),
        Some(true)
    );
    assert_eq!(
        bf.get("diagram")
            .and_then(|d| d.get("laid"))
            .and_then(Value::as_bool),
        Some(true)
    );
    assert_eq!(
        bf.get("prep_choices")
            .and_then(|p| p.get("sword_stance"))
            .and_then(Value::as_str),
        Some("keen")
    );
    assert_eq!(
        bf.get("alt_arts").and_then(Value::as_array).map(Vec::len),
        Some(1)
    );
    assert!(bf.get("arts").and_then(Value::as_array).is_some_and(|a| {
        a.iter()
            .any(|x| x.get("id").and_then(Value::as_str) == Some("jade:a-branch-in-spring"))
    }));
    assert_eq!(bf.get("chosen_tag").and_then(Value::as_str), Some("sword"));

    let mut gd_mut = gd.clone();
    let d0 = combat_env_digest(&gd_mut);
    gd_mut
        .combat_rules
        .fighter_gear
        .insert("ward_gear_scale".to_owned(), DataVal::Float(0.99));
    assert_ne!(d0, combat_env_digest(&gd_mut));

    let preview = run_live_practice_fight_with_graphs(
        "preview_1".to_owned(),
        None,
        7,
        &SessionState::default(),
        &db,
        gd,
        CompileGraphs::default(),
    );
    assert!(
        preview.is_ok(),
        "unembodied preview fight failed: {preview:?}"
    );
    Ok(())
}

/// `RC5C-P1-14`:
/// Dormant abode formation in home `place.qi["abode"]["dormant"]` is populated into
/// `SheetContext.dormant_formations` and excluded from active Phase 3 `StatSheet` bonuses.
#[test]
fn fight_compile_sheet_populates_dormant_formations() -> Result<(), String> {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let home_pid = PlaceId::from_raw(99).ok_or_else(|| "nonzero place id".to_owned())?;
    let home_key = format!("l{}", home_pid.get());
    let (pid, mut player) = make_person(6, true, 1)?;
    player.home_id = Some(home_key.clone());
    player.location_id = Some(home_key.clone());
    player.formations = Some(json!({ "tu_linh": 2, "ho_son": 2 }));
    db.upsert_person(pid, player.clone());
    db.upsert_place(
        home_pid,
        PlaceRecord {
            id: home_key.clone(),
            name: "Cave Home".to_owned(),
            kind: Some("abode".to_owned()),
            qi: Some(json!({
                "abode": { "owner": player.id, "state": "open", "grade": 2, "dormant": ["f:tu_linh"] }
            })),
            ..PlaceRecord::default()
        },
    );

    let sheet_dormant = build_full_sheet(&player, &db, gd, CompileGraphs::default());
    assert!(sheet_dormant.total("home_array_density").abs() < 1e-9);
    assert!(sheet_dormant.total("defense_pct") > 0.0);

    if let Some(pl) = db.places.get_mut(home_pid) {
        pl.qi = Some(json!({
            "abode": { "owner": player.id, "state": "open", "grade": 2, "dormant": [] }
        }));
    }
    let sheet_active = build_full_sheet(&player, &db, gd, CompileGraphs::default());
    assert!(sheet_active.total("home_array_density") > 0.0);
    Ok(())
}
