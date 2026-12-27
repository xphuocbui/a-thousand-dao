//! Wave 16 Sub-Lane `5C` fight-compile regression tests
//! (`RC16-5C-04`, `RC16-5C-05`, `RC16-5C-12`, `RC16-5C-13`, `RC16-5C-21`, `RC16-5C-28`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId};
use sim_data::records_entities::{PersonDiagramRecord, ThienPhuRecord};
use sim_data::{DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::views::fight::{
    CompileGraphs, FightCompileContext, build_formation_board, person_to_sim_build_full,
    person_to_sim_build_full_for_ranking, person_to_sim_build_full_with_ctx,
};
use sim_state::{SessionState, WorldDb, import_godot_json_save};

type TestRes = Result<(), String>;

const Y200: &[u8] = include_bytes!("../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");

fn shared_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn load_y200() -> Result<(SessionState, WorldDb), String> {
    let save = import_godot_json_save(Y200).map_err(|e| format!("import y200: {e}"))?;
    Ok((save.session, save.db))
}

fn mk_fighter(raw: u32, is_player: bool, realm: i64) -> Result<(PersonId, PersonRecord), String> {
    let pid = PersonId::from_u32(raw).ok_or("nonzero person id")?;
    let rec = PersonRecord {
        id: pid.to_string(),
        name: format!("Fighter {raw}"),
        alive: true,
        is_player,
        age: 28.0,
        realm_index: realm,
        level: 10,
        level_peak: 10,
        vitality: 1.0,
        thien_phu: Some(ThienPhuRecord {
            ngo_tinh: 55.0,
            can_cot: 55.0,
            than_hon: 50.0,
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

#[test]
fn rc16_5c_04_art_guards_preserve_v1_array_and_custom_mode() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut p) = mk_fighter(1, true, 2)?;
    let art_id = gd
        .combat_arts
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no combat arts in GameData")?;
    let cond_arr = json!([{"op": "hp_lt", "v": 0.45}]);
    p.interaction_flags = Some(json!({"art_guards": { art_id.clone(): cond_arr.clone() }}));
    p.extras
        .insert("unlocked_arts".to_owned(), json!([art_id.clone()]));
    db.upsert_person(pid, p.clone());

    let compiled = person_to_sim_build_full(&p, &db, &gd, CompileGraphs::default());
    let got_guard = compiled
        .get("art_guards")
        .and_then(|g| g.get(&art_id))
        .ok_or("art_guards missing compiled array entry")?;
    if got_guard != &cond_arr {
        return Err(format!(
            "expected verbatim v1 condition array, got {got_guard}"
        ));
    }

    let session = SessionState {
        player_id: pid.to_string(),
        ..SessionState::default()
    };
    let board = build_formation_board(None, "default", &session, &db, Some(&gd))
        .ok_or("formation board missing")?;
    if let Some(entry) = board.art_pool.iter().find(|a| a.art_id == art_id)
        && entry.guard_mode != "custom"
    {
        return Err(format!(
            "expected guard_mode='custom' for v1 array guard, got '{}'",
            entry.guard_mode
        ));
    }
    Ok(())
}

#[test]
fn rc16_5c_05_talisman_tier_reject_over_realm_keep_fixed_and_blind_prep() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut p) = mk_fighter(1, true, 0)?;

    let scaled_tpl = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, d)| {
            d.fields.get("category").and_then(DataVal::as_str) == Some("slotted_combat")
                && d.fields.get("tier_mode").and_then(DataVal::as_str) != Some("fixed")
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no scaled slotted_combat talisman in GameData")?;
    let fixed_tpl = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, d)| {
            d.fields.get("tier_mode").and_then(DataVal::as_str) == Some("fixed")
                && d.fields
                    .get("fixed_tier")
                    .and_then(DataVal::as_i64)
                    .is_some_and(|ft| ft > 0)
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no fixed_tier > 0 talisman in GameData")?;

    let i1 = ItemId::from_u32(101).ok_or("i101")?;
    let i2 = ItemId::from_u32(102).ok_or("i102")?;
    db.upsert_item(
        i1,
        ItemRecord {
            id: i1.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some(scaled_tpl.clone()),
            tier: Some(2),
            qty: Some(3.0),
            ..ItemRecord::default()
        },
    );
    db.upsert_item(
        i2,
        ItemRecord {
            id: i2.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some(fixed_tpl.clone()),
            tier: Some(1),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    );
    p.slotted_talismans = Some(json!([
        {"item_id": i1.to_string(), "template_id": scaled_tpl, "tier": 2},
        {"item_id": i2.to_string(), "template_id": fixed_tpl, "tier": 1}
    ]));
    db.upsert_person(pid, p.clone());

    let compiled = person_to_sim_build_full(&p, &db, &gd, CompileGraphs::default());
    let arts = compiled
        .get("arts")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    let has_scaled = arts.iter().any(|a| {
        a.get("name")
            .and_then(Value::as_str)
            .is_some_and(|n| n.contains(&scaled_tpl))
            || a.get("talisman_template").and_then(Value::as_str) == Some(scaled_tpl.as_str())
    });
    if has_scaled {
        return Err(format!(
            "over-realm scaled talisman '{scaled_tpl}' tier 2 must be rejected for realm 0"
        ));
    }

    let prep_tpl = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, d)| {
            d.fields.get("category").and_then(DataVal::as_str) == Some("fight_prep")
                && d.fields
                    .get("dual_use_combat")
                    .and_then(DataVal::as_bool)
                    .unwrap_or(false)
        })
        .or_else(|| {
            gd.crafting_talismans.talismans.iter().find(|(_, _, d)| {
                d.fields.get("category").and_then(DataVal::as_str) == Some("fight_prep")
            })
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no fight_prep talisman in GameData")?;
    let (npc_id, mut npc) = mk_fighter(2, false, 3)?;
    let i3 = ItemId::from_u32(103).ok_or("i103")?;
    db.upsert_item(
        i3,
        ItemRecord {
            id: i3.to_string(),
            owner_id: Some(npc_id.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some(prep_tpl.clone()),
            tier: Some(1),
            qty: Some(2.0),
            ..ItemRecord::default()
        },
    );
    npc.extras.insert(
        "talisman_pouch".to_owned(),
        json!([{"template_id": prep_tpl, "tier": 1}]),
    );
    db.upsert_person(npc_id, npc.clone());
    let blind_build = person_to_sim_build_full_with_ctx(
        &npc,
        &db,
        &gd,
        CompileGraphs::default(),
        FightCompileContext {
            situation: Some("blind"),
            ..FightCompileContext::default()
        },
    );
    let blind_arts = blind_build
        .get("arts")
        .and_then(Value::as_array)
        .cloned()
        .unwrap_or_default();
    if blind_arts
        .iter()
        .any(|a| a.get("talisman_template").and_then(Value::as_str) == Some(prep_tpl.as_str()))
    {
        return Err("blind fight_prep pouch talisman leaked into combat arts".to_owned());
    }
    Ok(())
}

#[test]
fn rc16_5c_12_beast_compile_y200_and_root_purity() -> TestRes {
    let gd = shared_gd()?;
    let (_session, mut db) = load_y200()?;
    let live_beasts: Vec<PersonRecord> = db
        .living()
        .iter()
        .filter_map(|&id| db.people.get(id))
        .filter(|p| p.is_beast)
        .cloned()
        .collect();
    if live_beasts.is_empty() {
        return Err("expected live beasts in y200_prestate.json".to_owned());
    }
    for b in &live_beasts {
        let built = person_to_sim_build_full(b, &db, &gd, CompileGraphs::default());
        if built.get("stats").is_none() && built.get("layers").is_none() {
            return Err(format!("beast {} failed to compile", b.id));
        }
    }

    let bid = PersonId::from_u32(888_888).ok_or("bid")?;
    let mut b = PersonRecord {
        id: bid.to_string(),
        name: "Hỏa Hồ".to_owned(),
        alive: true,
        is_beast: true,
        realm_index: 1,
        level: 5,
        vitality: 1.0,
        root: Some(Value::String("hoa".to_owned())),
        linh_can: None,
        ..PersonRecord::default()
    };
    b.family_id = Some("fox".to_owned());
    db.upsert_person(bid, b.clone());
    let compiled = person_to_sim_build_full(&b, &db, &gd, CompileGraphs::default());
    if compiled.get("stats").is_none() && compiled.get("layers").is_none() {
        return Err("root-only beast failed compile".to_owned());
    }
    Ok(())
}

#[test]
fn rc16_5c_13_ranking_skips_persisted_pill_and_pure_arena_forces_foreseen() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut p) = mk_fighter(10, false, 2)?;
    let combat_pill = gd
        .items_recipes
        .recipes
        .iter()
        .find(|(_, _, r)| r.combat_belt.is_some())
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no combat_belt pill recipe in GameData")?;
    p.extras.insert(
        "fight_prep".to_owned(),
        json!({"pill": {"template_id": combat_pill, "tier": 1}}),
    );
    db.upsert_person(pid, p.clone());

    let ranked = person_to_sim_build_full_for_ranking(&p, &db, &gd, CompileGraphs::default(), true);
    let has_belt_eff = ranked
        .get("inline_effects")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|e| {
                e.get("id")
                    .and_then(Value::as_str)
                    .is_some_and(|id| id.starts_with("combat_belt:"))
            })
        });
    if has_belt_eff {
        return Err("for_ranking must skip persisted fight_prep.pill".to_owned());
    }

    let mut p_pure = p;
    p_pure.extras.insert("pure_arena".to_owned(), json!(true));
    db.upsert_person(pid, p_pure.clone());
    let pure_from_blind = person_to_sim_build_full_with_ctx(
        &p_pure,
        &db,
        &gd,
        CompileGraphs::default(),
        FightCompileContext {
            situation: Some("blind"),
            ..FightCompileContext::default()
        },
    );
    let pure_foreseen = person_to_sim_build_full_with_ctx(
        &p_pure,
        &db,
        &gd,
        CompileGraphs::default(),
        FightCompileContext {
            situation: Some("foreseen"),
            pure_arena: true,
            ..FightCompileContext::default()
        },
    );
    if pure_from_blind != pure_foreseen {
        return Err("extras.pure_arena must force foreseen/non-blind compilation".to_owned());
    }
    Ok(())
}

#[test]
fn rc16_5c_21_ambush_vs_foreseen_vs_blind_diagram_preset() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut p) = mk_fighter(20, true, 2)?;
    let mut diag_iter = gd
        .crafting_diagrams
        .diagrams
        .iter()
        .map(|(_, k, _)| k.to_owned());
    let diag_foreseen = diag_iter.next().ok_or("no diagram 1")?;
    let diag_ambush = diag_iter.next().ok_or("no diagram 2")?;
    p.diagram_preset_foreseen = Some(PersonDiagramRecord {
        id: diag_foreseen.clone(),
        level: 2,
        lay_mode: Some("always".to_owned()),
        ..PersonDiagramRecord::default()
    });
    p.diagram_preset_ambush = Some(PersonDiagramRecord {
        id: diag_ambush.clone(),
        level: 2,
        lay_mode: Some("always".to_owned()),
        ..PersonDiagramRecord::default()
    });
    p.known_diagrams = vec![
        json!({"id": diag_foreseen.clone(), "level": 2}),
        json!({"id": diag_ambush.clone(), "level": 2}),
    ];
    db.upsert_person(pid, p.clone());

    let b_ambush = person_to_sim_build_full_with_ctx(
        &p,
        &db,
        &gd,
        CompileGraphs::default(),
        FightCompileContext {
            situation: Some("ambush"),
            ..FightCompileContext::default()
        },
    );
    let b_foreseen = person_to_sim_build_full_with_ctx(
        &p,
        &db,
        &gd,
        CompileGraphs::default(),
        FightCompileContext {
            situation: Some("foreseen"),
            ..FightCompileContext::default()
        },
    );
    let b_blind = person_to_sim_build_full_with_ctx(
        &p,
        &db,
        &gd,
        CompileGraphs::default(),
        FightCompileContext {
            situation: Some("blind"),
            ..FightCompileContext::default()
        },
    );
    let diag_of = |v: &Value| {
        v.get("diagram")
            .and_then(|d| d.get("record"))
            .and_then(|r| r.get("id"))
            .and_then(Value::as_str)
            .map(str::to_owned)
    };
    let laid_of = |v: &Value| {
        v.get("diagram")
            .and_then(|d| d.get("laid"))
            .and_then(Value::as_bool)
            .unwrap_or(false)
    };
    if diag_of(&b_ambush).as_deref() != Some(diag_ambush.as_str()) {
        return Err(format!(
            "ambush fight should select diagram_preset_ambush '{diag_ambush}', got {:?}",
            diag_of(&b_ambush)
        ));
    }
    if diag_of(&b_foreseen).as_deref() != Some(diag_foreseen.as_str()) {
        return Err(format!(
            "foreseen fight should select diagram_preset_foreseen '{diag_foreseen}', got {:?}",
            diag_of(&b_foreseen)
        ));
    }
    if laid_of(&b_blind) {
        return Err("blind fight should not lay diagram preset".to_owned());
    }
    Ok(())
}

#[test]
fn rc16_5c_28_shield_ward_gate_rejects_depleted_or_reserved_slotted_talisman() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut p) = mk_fighter(30, true, 2)?;
    let shield_tpl = gd
        .crafting_talismans
        .talismans
        .iter()
        .find(|(_, _, d)| {
            d.fields
                .get("art_spec")
                .and_then(|a| a.get("s_tal"))
                .and_then(DataVal::as_f64)
                .is_some_and(|s| s > 0.0)
        })
        .map(|(_, k, _)| k.to_owned())
        .ok_or("no s_tal shield talisman in GameData")?;
    let i_dep = ItemId::from_u32(301).ok_or("i301")?;
    db.upsert_item(
        i_dep,
        ItemRecord {
            id: i_dep.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some(shield_tpl.clone()),
            tier: Some(1),
            qty: Some(0.0),
            ..ItemRecord::default()
        },
    );
    let i_def = ItemId::from_u32(302).ok_or("i302")?;
    db.upsert_item(
        i_def,
        ItemRecord {
            id: i_def.to_string(),
            owner_id: Some(pid.to_string()),
            kind: Some("talisman".to_owned()),
            template_id: Some("huyen_thuan_phu".to_owned()),
            tier: Some(1),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    p.slotted_talismans = Some(json!([
        {"item_id": i_dep.to_string(), "template_id": shield_tpl, "tier": 1}
    ]));
    p.extras.insert(
        "defense_prep".to_owned(),
        json!({"item_id": i_def.to_string(), "template_id": "huyen_thuan_phu", "tier": 1}),
    );
    db.upsert_person(pid, p.clone());

    let compiled_depleted = person_to_sim_build_full(&p, &db, &gd, CompileGraphs::default());
    let has_huyen_dep = compiled_depleted
        .get("inline_effects")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|e| {
                e.get("id")
                    .and_then(Value::as_str)
                    .is_some_and(|s| s.contains("huyen_thuan_phu"))
            })
        });
    if has_huyen_dep {
        return Err(
            "depleted slotted shield talisman must NOT satisfy huyen_thuan_phu gate".to_owned(),
        );
    }

    if let Some(it) = db.items.get_mut(i_dep) {
        it.qty = Some(2.0);
        it.reserved = Some(true);
    }
    let compiled_reserved = person_to_sim_build_full(&p, &db, &gd, CompileGraphs::default());
    let has_huyen_res = compiled_reserved
        .get("inline_effects")
        .and_then(Value::as_array)
        .is_some_and(|arr| {
            arr.iter().any(|e| {
                e.get("id")
                    .and_then(Value::as_str)
                    .is_some_and(|s| s.contains("huyen_thuan_phu"))
            })
        });
    if has_huyen_res {
        return Err(
            "reserved slotted shield talisman must NOT satisfy huyen_thuan_phu gate".to_owned(),
        );
    }
    Ok(())
}
