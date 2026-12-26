//! Wave 14 Sub-Lane 5C regression tests for Fight Compile & Companions
//! (`RC14-5C-04`, `05`, `06`, `07`, `12`, `21`, `22`, `23`, `24`, `25`, `26`, `30`, `39`, `40`, `41`, `43`, `46`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_combat::compiler::compile_build_json;
use sim_core::{IdKey, ItemId, OrdMap, PersonId, PlaceId, ProvinceId, SectId};
use sim_data::records_entities::{
    DiagramSlotRecord, ItemAbilityEntry, PersonDiagramRecord, PersonTechDefRecord,
    PersonTechRecord, SkillEntryRecord, ThienPhuRecord,
};
use sim_data::{
    DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, ProvinceRecord,
    SectRecord,
};
use sim_session::views::fight::{
    CompileGraphs, FightCompileContext, build_formation_board, build_full_sheet,
    compile_person_profile_with_ctx, get_or_compile_combat_env_arc, person_to_sim_build_full,
    person_to_sim_build_full_for_ranking, person_to_sim_build_full_with_ctx,
};
use sim_state::{Holder, SessionState, WorldDb};

fn gd() -> Result<&'static GameData, String> {
    static GD: OnceLock<Result<GameData, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| format!("load GameData: {e}"))
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn build(p: &PersonRecord, db: &WorldDb, d: &GameData) -> Value {
    person_to_sim_build_full(p, db, d, CompileGraphs::default())
}

fn build_ctx(p: &PersonRecord, db: &WorldDb, d: &GameData, ctx: FightCompileContext<'_>) -> Value {
    person_to_sim_build_full_with_ctx(p, db, d, CompileGraphs::default(), ctx)
}

fn mk_person(raw: u32, is_player: bool, realm: i64) -> Result<(PersonId, PersonRecord), String> {
    let pid = PersonId::from_raw(raw).ok_or_else(|| "nonzero person id".to_owned())?;
    let rec = PersonRecord {
        id: pid.to_string(),
        name: format!("Fighter {raw}"),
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

fn add_item(db: &mut WorldDb, raw: u32, mut it: ItemRecord) -> Result<String, String> {
    let iid = ItemId::from_raw(raw).ok_or_else(|| "nonzero item id".to_owned())?;
    it.id = iid.to_string();
    let k = it.id.clone();
    db.upsert_item(iid, it);
    Ok(k)
}

fn add_tal(
    db: &mut WorldDb,
    raw: u32,
    owner: &str,
    tpl: &str,
    tier: i64,
    qty: f64,
    v1: bool,
) -> Result<String, String> {
    let it = ItemRecord {
        owner_id: Some(owner.into()),
        kind: Some("talisman".into()),
        template_id: (!v1).then(|| tpl.into()),
        template: v1.then(|| json!(tpl)),
        tier: Some(tier),
        qty: Some(qty),
        ..ItemRecord::default()
    };
    add_item(db, raw, it)
}

fn add_pill(
    db: &mut WorldDb,
    raw: u32,
    owner: &str,
    tpl: &str,
    qty: f64,
    v1: bool,
) -> Result<String, String> {
    let it = ItemRecord {
        owner_id: Some(owner.into()),
        kind: Some("pill".into()),
        template_id: (!v1).then(|| tpl.into()),
        template: v1.then(|| json!(tpl)),
        qty: Some(qty),
        ..ItemRecord::default()
    };
    add_item(db, raw, it)
}

fn add_pb(
    db: &mut WorldDb,
    raw: u32,
    owner: &str,
    el: Option<&str>,
    blind_arm: Option<bool>,
) -> Result<String, String> {
    let it = ItemRecord {
        owner_id: Some(owner.into()),
        kind: Some("talisman".into()),
        is_phu_bao: Some(true),
        tier: Some(2),
        charges: Some(2.0),
        sealed_art_id: Some("a-branch-in-spring".into()),
        sealed_element: el.map(str::to_owned),
        blind_auto_arm: blind_arm,
        ..ItemRecord::default()
    };
    add_item(db, raw, it)
}

fn add_beast(
    db: &mut WorldDb,
    raw: u32,
    owner: &str,
    realm: i64,
    loy: Option<f64>,
    lc: Option<Value>,
) -> Result<PersonId, String> {
    let bid = PersonId::from_raw(raw).ok_or_else(|| "nonzero beast id".to_owned())?;
    db.upsert_person(
        bid,
        PersonRecord {
            id: bid.to_string(),
            name: format!("Beast {raw}"),
            alive: true,
            is_beast: true,
            owner_id: Some(owner.to_owned()),
            realm_index: realm,
            loyalty: loy,
            hatched: Some(true),
            active_in_combat: Some(true),
            linh_can: lc,
            ..PersonRecord::default()
        },
    );
    Ok(bid)
}

fn mk_diag(lay: bool, off: Option<String>) -> PersonDiagramRecord {
    PersonDiagramRecord {
        id: "truong_xa".to_owned(),
        diagram_id: Some("truong_xa".to_owned()),
        level: 1,
        lay,
        offense_talisman: off,
        ..PersonDiagramRecord::default()
    }
}

fn set_tech(p: &mut PersonRecord, tid: &str, el: &str, arts: &[&str], effects: &[&str]) {
    let ab = |a: &&str| ItemAbilityEntry {
        ability_id: (*a).into(),
        unlock_layer: 1.0,
    };
    let ef = |e: &&str| json!({"name": e, "unlock_layer": 1});
    let def = PersonTechDefRecord {
        tech_id: tid.into(),
        name: tid.into(),
        tech_kind: "main".into(),
        layers: 2,
        names: if !el.is_empty() {
            vec![el.into()]
        } else {
            Vec::new()
        },
        abilities: arts.iter().map(ab).collect(),
        effects: effects.iter().map(ef).collect(),
        ..PersonTechDefRecord::default()
    };
    p.main_tech = Some(tid.into());
    let rec = PersonTechRecord {
        layer: Some(2),
        def: Some(Arc::new(def)),
        ..PersonTechRecord::default()
    };
    p.techniques.insert(tid.into(), rec);
}

fn add_skill(p: &mut PersonRecord, key: &str, level: i64) {
    let e = SkillEntryRecord { level, xp: 0.0 };
    p.skills
        .get_or_insert_with(OrdMap::new)
        .insert(key.into(), e);
}

fn has_ef(bf: &Value, id: &str) -> bool {
    bf["effects"]
        .as_array()
        .is_some_and(|a| a.iter().any(|e| e["id"].as_str() == Some(id)))
}

fn has_art(bf: &Value, id: &str) -> bool {
    bf["arts"].as_array().is_some_and(|a| {
        a.iter()
            .any(|x| x["id"].as_str() == Some(id) || x["lib"].as_str() == Some(id))
    })
}

fn belt_ids(bf: &Value) -> Vec<String> {
    bf["effects"]
        .as_array()
        .map(|a| {
            a.iter()
                .filter_map(|e| e["id"].as_str())
                .filter(|s| s.starts_with("combat_belt:") || s.starts_with("belt:"))
                .map(str::to_owned)
                .collect()
        })
        .unwrap_or_default()
}

/// `RC14-5C-04`: Imported v1 talismans/pills (`template_id: None, template: Some(...)`) compile cleanly.
#[test]
fn rc14_5c_04_v1_template_fallback_compiles_talismans_pouch_prep_and_belt() -> Result<(), String> {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut npc) = mk_person(101, false, 1)?;
    let hc = add_tal(&mut db, 1010, &npc.id, "hoa_cau", 0, 2.0, true)?;
    let kc = add_tal(&mut db, 1011, &npc.id, "kim_cuong", 0, 2.0, true)?;
    let prep = add_tal(&mut db, 1012, &npc.id, "liet_hoa_phu", 1, 1.0, true)?;
    let _p = add_pill(&mut db, 1013, &npc.id, "hoi_xuan_dan", 2.0, true)?;
    npc.slotted_talismans = Some(json!([{ "item_id": hc, "free_slot": false }]));
    npc.talisman_pouch = Some(json!([kc, prep]));
    npc.extras
        .insert("combat_belt_pill".into(), json!("hoi_xuan_dan"));
    db.upsert_person(pid, npc.clone());

    let bf = build(&npc, &db, d);
    assert!(has_art(&bf, "tal:hoa_cau:t0") && has_art(&bf, "tal:kim_cuong:t0"));
    assert!(has_ef(&bf, "prep:liet_hoa_phu") && has_ef(&bf, "combat_belt:hoi_xuan_dan"));
    Ok(())
}

/// `RC14-5C-05` + `RC14-5C-07`: `for_ranking` excludes ALL consumables while laying formations;
/// non-ranking lays formations only when `purse >= diagram_fuel_cost`.
#[test]
fn rc14_5c_05_and_07_for_ranking_and_diagram_fuel_affordability() -> Result<(), String> {
    let d = gd()?;
    let (k, lib) = get_or_compile_combat_env_arc(d)?;
    let mut db = WorldDb::default();
    let (pid, mut npc) = mk_person(102, false, 2)?;
    let hc = add_tal(&mut db, 1020, &npc.id, "hoa_cau", 1, 2.0, false)?;
    let prep = add_tal(&mut db, 1021, &npc.id, "liet_hoa_phu", 1, 2.0, false)?;
    let pill = add_pill(&mut db, 1022, &npc.id, "hoi_xuan_dan", 2.0, false)?;
    let pb = add_pb(&mut db, 1023, &npc.id, Some("hoa"), None)?;
    set_tech(&mut npc, "smoke_t", "hoa", &["pill-smoke"], &[]);
    npc.slotted_talismans = Some(json!([{ "item_id": hc, "free_slot": false }]));
    npc.slotted_phu_bao = Some(json!({ "item_id": pb }));
    npc.stored_jade_art = Some("a-branch-in-spring".into());
    npc.extras.insert("combat_belt_pill".into(), json!(pill));
    npc.diagram = Some(mk_diag(true, Some(prep)));
    db.upsert_person(pid, npc.clone());

    let bf_poor = build(&npc, &db, d);
    assert_eq!(bf_poor["diagram"]["laid"].as_bool(), Some(false));
    assert!((bf_poor["diagram"]["share"].as_f64().unwrap_or(0.0) - 0.7).abs() < 1e-6);
    assert!(has_art(&bf_poor, "tal:hoa_cau:t1") && has_art(&bf_poor, "jade:a-branch-in-spring"));
    assert!(has_ef(&bf_poor, "prep:liet_hoa_phu") && has_ef(&bf_poor, "combat_belt:hoi_xuan_dan"));
    assert!(bf_poor.get("pill").is_some() && bf_poor.get("phu_bao").is_some());

    let bf_rank =
        person_to_sim_build_full_for_ranking(&npc, &db, d, CompileGraphs::default(), true);
    assert!(!has_art(&bf_rank, "tal:hoa_cau:t1") && !has_art(&bf_rank, "jade:a-branch-in-spring"));
    assert!(!has_ef(&bf_rank, "prep:liet_hoa_phu") && belt_ids(&bf_rank).is_empty());
    // RC15-5C-14: the NPC pill belt is applied in ranking mode too (`fighter_compiler.gd:1940`).
    assert!(bf_rank.get("pill").is_some() && bf_rank.get("phu_bao").is_none());
    assert_eq!(bf_rank["diagram"]["laid"].as_bool(), Some(true));
    let prof = compile_person_profile_with_ctx(
        &npc,
        &db,
        d,
        &k,
        &lib,
        CompileGraphs::default(),
        FightCompileContext {
            for_ranking: true,
            ..FightCompileContext::default()
        },
    )?;
    assert!(!prof.phu_bao.present);
    assert!(!prof.arts.iter().any(|a| a.base.is_talisman));

    db.ledger.seed_balance(&Holder::Npc(pid), 200.0);
    let bf_rich = build(&npc, &db, d);
    assert_eq!(bf_rich["diagram"]["laid"].as_bool(), Some(true));
    assert!((bf_rich["diagram"]["share"].as_f64().unwrap_or(0.0) - 1.0).abs() < 1e-6);

    let (pl_id, mut player) = mk_person(103, true, 2)?;
    player.diagram_preset_foreseen = Some(mk_diag(true, None));
    db.upsert_person(pl_id, player.clone());
    assert_eq!(
        build(&player, &db, d)["diagram"]["laid"].as_bool(),
        Some(false)
    );
    db.ledger.seed_balance(&Holder::Player, 200.0);
    assert_eq!(
        build(&player, &db, d)["diagram"]["laid"].as_bool(),
        Some(true)
    );
    Ok(())
}

/// `RC14-5C-06`: NPC pill belt auto-preload (`pill-smoke`, `Alchemist's Heart`, `dan_dao >= 5` + pill art).
#[test]
fn rc14_5c_06_npc_pill_belt_triggers_and_element_resolution() -> Result<(), String> {
    let d = gd()?;
    let (k, lib) = get_or_compile_combat_env_arc(d)?;
    let mut db = WorldDb::default();
    let (pid, mut npc) = mk_person(104, false, 3)?;
    npc.linh_can = Some(json!({"elements": {"hoa": 60.0, "thuy": 95.0}}));
    set_tech(&mut npc, "brew_t", "thuy", &["second-brewing"], &[]);
    add_skill(&mut npc, "dan_dao", 4);
    db.upsert_person(pid, npc.clone());
    assert!(build(&npc, &db, d).get("pill").is_none());

    add_skill(&mut npc, "dan_dao", 5);
    db.upsert_person(pid, npc.clone());
    // RC15-5C-27: library pill tags (`second-brewing`) never trigger the NPC belt.
    assert!(build(&npc, &db, d).get("pill").is_none());
    set_tech(&mut npc, "brew_t", "thuy", &["pill-smoke"], &[]);
    db.upsert_person(pid, npc.clone());
    let bf = build(&npc, &db, d);
    assert_eq!(bf["pill"]["element"].as_str(), Some("water"));
    assert_eq!(bf["pill"]["grade"].as_i64(), Some(4));
    assert_eq!(bf["pill"]["count"].as_i64(), Some(2));
    let prof = compile_build_json(&k, &lib, &bf)?;
    assert!(prof.has_pill && prof.pill_count == 2 && prof.pill_grade == 4);
    let prof_rank = compile_person_profile_with_ctx(
        &npc,
        &db,
        d,
        &k,
        &lib,
        CompileGraphs::default(),
        FightCompileContext {
            for_ranking: true,
            ..FightCompileContext::default()
        },
    )?;
    assert!(prof_rank.has_pill);

    let (pid2, mut npc_ah) = mk_person(105, false, 1)?;
    set_tech(
        &mut npc_ah,
        "ah_t",
        "hoa",
        &[],
        &["Alchemist's Heart (Đan Tâm)"],
    );
    db.upsert_person(pid2, npc_ah.clone());
    assert_eq!(build(&npc_ah, &db, d)["pill"]["grade"].as_i64(), Some(2));
    npc_ah.is_player = true;
    assert!(build(&npc_ah, &db, d).get("pill").is_none());
    Ok(())
}

/// `RC14-5C-12` + `RC14-5C-21`: Canonical `is_blind` via `fight_situation == "blind"` and `FightCompileContext`.
#[test]
fn rc14_5c_12_and_21_canonical_blind_and_fight_compile_context() -> Result<(), String> {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut player) = mk_person(106, true, 2)?;
    db.ledger.seed_balance(&Holder::Player, 500.0);
    let prep = add_tal(&mut db, 1060, &player.id, "liet_hoa_phu", 1, 2.0, false)?;
    let p1 = add_pill(&mut db, 1061, &player.id, "hoi_xuan_dan", 2.0, false)?;
    let p2 = add_pill(&mut db, 1062, &player.id, "tu_khi_dan", 1.0, false)?;
    let pb = add_pb(&mut db, 1063, &player.id, Some("hoa"), Some(false))?;
    set_tech(&mut player, "nf_t", "", &[], &["Nine Furnaces"]);
    player.slotted_phu_bao = Some(json!({ "item_id": pb }));
    player.diagram_preset_foreseen = Some(mk_diag(true, Some(prep)));
    player.diagram_preset_ambush = Some(mk_diag(true, None));
    player
        .extras
        .insert("fight_situation".into(), json!("blind"));
    player.extras.insert("combat_belt_pill".into(), json!(p1));
    db.upsert_person(pid, player.clone());

    let bf_bl = build(&player, &db, d);
    assert!(!has_ef(&bf_bl, "prep:liet_hoa_phu") && belt_ids(&bf_bl).is_empty());
    assert_eq!(bf_bl["phu_bao"]["armed"].as_bool(), Some(false));
    assert_eq!(bf_bl["diagram"]["laid"].as_bool(), Some(false));
    assert!((bf_bl["diagram"]["share"].as_f64().unwrap_or(0.0) - 0.5).abs() < 1e-6);

    let base_l3 = bf_bl["layers"][3].as_f64().unwrap_or(0.0);
    let pills_in = vec![p1, p2];
    let ctx = FightCompileContext {
        situation: Some("ambush"),
        belt_pills: Some(&pills_in),
        carried_l4_pts: Some(20.0),
        for_ranking: false,
        ..FightCompileContext::default()
    };
    let bf_amb = build_ctx(&player, &db, d, ctx);
    assert_eq!(
        belt_ids(&bf_amb),
        vec!["combat_belt:hoi_xuan_dan", "combat_belt:tu_khi_dan"]
    );
    assert_eq!(bf_amb["life"]["carried_ground_share"].as_f64(), Some(0.7));
    assert!((bf_amb["layers"][3].as_f64().unwrap_or(0.0) - (base_l3 + 14.0)).abs() < 1e-4);
    assert_eq!(bf_amb["diagram"]["laid"].as_bool(), Some(false));
    assert!((bf_amb["diagram"]["share"].as_f64().unwrap_or(0.0) - 0.7).abs() < 1e-6);
    Ok(())
}

/// `RC14-5C-22`: `had_own_arts` before talismans fills `art_cap - ord_count` (excluding free slots).
#[test]
fn rc14_5c_22_had_own_arts_before_talismans_fills_remaining_ordinary_slots() -> Result<(), String> {
    let d = gd()?;
    let (k, lib) = get_or_compile_combat_env_arc(d)?;
    let mut db = WorldDb::default();
    let (pid, mut npc) = mk_person(107, false, 0)?;
    let hc = add_tal(&mut db, 1070, &npc.id, "hoa_cau", 0, 2.0, false)?;
    let kc = add_tal(&mut db, 1071, &npc.id, "kim_cuong", 0, 2.0, false)?;
    npc.tribulation_buffs = Some(json!([{
        "source": "test",
        "mods": [{"stat": "free_slots_talisman", "value": 1.0}]
    }]));
    npc.slotted_talismans = Some(json!([
        { "item_id": hc, "free_slot": false },
        { "item_id": kc, "free_slot": true }
    ]));
    db.upsert_person(pid, npc.clone());

    let bf = build(&npc, &db, d);
    let arts = bf["arts"].as_array().ok_or_else(|| "arts".to_owned())?;
    let ord = arts
        .iter()
        .filter(|a| a["talisman_free_slot"].as_bool() != Some(true))
        .count();
    assert_eq!((arts.len() - ord, ord), (1, 3));
    assert!(compile_build_json(&k, &lib, &bf).is_ok());
    Ok(())
}

/// `RC14-5C-23` + `RC14-5C-24`: Canonical `"combat_belt:{rid}"` / `"#{n}"` IDs + `claimed_qty_by_item`.
#[test]
fn rc14_5c_23_and_24_combat_belt_ids_and_claimed_qty_by_item() -> Result<(), String> {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut player) = mk_person(108, true, 1)?;
    let hx = add_pill(&mut db, 1080, &player.id, "hoi_xuan_dan", 2.0, false)?;
    let tk = add_pill(&mut db, 1081, &player.id, "tu_khi_dan", 1.0, false)?;
    set_tech(&mut player, "nf2", "", &[], &["Nine Furnaces"]);
    db.upsert_person(pid, player.clone());

    let req = vec![hx.clone(), hx.clone(), hx, tk.clone()];
    let bf = build_ctx(
        &player,
        &db,
        d,
        FightCompileContext {
            belt_pills: Some(&req),
            ..FightCompileContext::default()
        },
    );
    assert_eq!(
        belt_ids(&bf),
        vec![
            "combat_belt:hoi_xuan_dan",
            "combat_belt:hoi_xuan_dan#2",
            "combat_belt:tu_khi_dan"
        ]
    );
    let req_one = vec![tk.clone(), tk];
    let bf_one = build_ctx(
        &player,
        &db,
        d,
        FightCompileContext {
            belt_pills: Some(&req_one),
            ..FightCompileContext::default()
        },
    );
    assert_eq!(belt_ids(&bf_one), vec!["combat_belt:tu_khi_dan"]);
    let has_cd = bf_one["effects"]
        .as_array()
        .and_then(|a| {
            a.iter()
                .find(|e| e["id"].as_str() == Some("combat_belt:tu_khi_dan"))
        })
        .and_then(|e| e["if"].as_array())
        .is_some_and(|c| {
            c.iter()
                .any(|x| x["read"].as_str() == Some("tag.belt_pill_cd"))
        });
    assert!(!has_cd);
    Ok(())
}

/// `RC14-5C-25`: Undersized colonies kept (`payload_active = false`), Beast Pen + Cap #16 slots &
/// `B_swarm` reverse-priority overload trim, and dynamic `pack_resonance` from active beasts.
#[test]
fn rc14_5c_25_insect_swarm_undersized_pen_cap16_overload_and_resonance() -> Result<(), String> {
    let d = gd()?;
    let mut db = WorldDb::default();
    let hid = PlaceId::from_raw(500).ok_or_else(|| "place".to_owned())?;
    let hkey = format!("l{}", hid.get());
    let (pid, mut tamer) = mk_person(109, true, 0)?;
    tamer.home_id = Some(hkey.clone());
    tamer.location_id = Some(hkey.clone());

    tamer.insect_colonies = Some(json!([
        { "id": "tiny", "species_id": "thiet_khai", "tier": 0, "count": 3, "deploy_count": 3, "mode": "maintain" }
    ]));
    db.upsert_person(pid, tamer.clone());
    let bf_tiny = build(&tamer, &db, d);
    assert_eq!(bf_tiny["companions"][0]["count"].as_u64(), Some(3));
    assert!(!has_ef(&bf_tiny, "colony:tiny:a"));

    tamer.insect_colonies = Some(json!([
        { "id": "col_a", "species_id": "thiet_khai", "tier": 0, "count": 160, "deploy_count": 160, "mode": "maintain" },
        { "id": "col_b", "species_id": "han_tam", "tier": 0, "count": 80, "deploy_count": 80, "mode": "maintain" }
    ]));
    db.upsert_person(pid, tamer.clone());
    assert_eq!(
        build(&tamer, &db, d)["companions"].as_array().map(Vec::len),
        Some(1)
    );
    db.upsert_place(
        hid,
        PlaceRecord {
            id: hkey,
            name: "Tamer Cave".into(),
            kind: Some("abode".into()),
            qi: Some(json!({
                "abode": { "owner": tamer.id, "state": "open", "grade": 2, "dormant": [] },
                "layer1": { tamer.id.clone(): { "beast_pen": { "level": 1 } } }
            })),
            ..PlaceRecord::default()
        },
    );
    let bf_pen = build(&tamer, &db, d);
    assert_eq!(bf_pen["companions"][0]["count"].as_u64(), Some(160));
    assert_eq!(bf_pen["companions"][1]["count"].as_u64(), Some(40));
    tamer.capabilities = Some(json!([16]));
    assert_eq!(
        build(&tamer, &db, d)["companions"][1]["count"].as_u64(),
        Some(80)
    );
    tamer.capabilities = None;
    tamer.insect_colonies = Some(json!([
        { "id": "frost", "species_id": "han_tam", "tier": 0, "count": 50, "deploy_count": 50, "mode": "maintain" }
    ]));
    let hook_n = |bf: &Value| {
        bf["effects"]
            .as_array()
            .and_then(|a| {
                a.iter()
                    .find(|e| e["id"].as_str() == Some("colony:frost:a"))
            })
            .and_then(|e| e["do"][0]["stacks"]["n"].as_f64())
            .unwrap_or(0.0)
    };
    let n_base = hook_n(&build(&tamer, &db, d));
    let lc = Some(json!({"variants": {"bang": 70.0}}));
    let bid = add_beast(&mut db, 509, &tamer.id, 0, Some(80.0), lc)?;
    tamer.beasts = vec![json!(bid.to_string())];
    let n_res = hook_n(&build(&tamer, &db, d));
    assert!(n_res > n_base + 0.05, "n_base={n_base} n_res={n_res}");
    Ok(())
}

/// `RC14-5C-26`: `collect_sect_halls` resolves `entry["kind"]` (stripping `#n`) and Array/Object `prov.buildings`.
#[test]
fn rc14_5c_26_sect_halls_support_suffixed_keys_and_array_buildings() -> Result<(), String> {
    let d = gd()?;
    let (hkind, stat) = d
        .province_buildings
        .kinds
        .iter()
        .find_map(|(k, dv)| {
            let ms = dv.get("member_stats").and_then(DataVal::as_map)?;
            Some((k.clone(), ms.keys().next()?.clone()))
        })
        .ok_or_else(|| "expected hall".to_owned())?;
    let mut db = WorldDb::default();
    let sid = SectId::from_raw(1).ok_or_else(|| "sect".to_owned())?;
    let hq = PlaceId::from_raw(600).ok_or_else(|| "place".to_owned())?;
    let prv = ProvinceId::from_raw(10).ok_or_else(|| "prov".to_owned())?;
    let (hq_k, prv_k) = (format!("l{}", hq.get()), format!("v{}", prv.get()));
    let (pid, mut member) = mk_person(110, true, 1)?;
    member.sect_id = Some(sid.to_string());
    member.location_id = Some(hq_k.clone());
    db.upsert_person(pid, member.clone());
    let sect = SectRecord {
        id: sid.to_string(),
        name: "Hall".into(),
        hq_place_id: Some(hq_k.clone()),
        ..SectRecord::default()
    };
    let pl = PlaceRecord {
        id: hq_k,
        name: "Seat".into(),
        province_id: Some(prv_k.clone()),
        ..PlaceRecord::default()
    };
    let pr = ProvinceRecord {
        id: prv_k,
        name: "Prov".into(),
        buildings: Some(
            json!({ hkind.clone(): { "level": 1 }, format!("{hkind}#2"): { "kind": hkind, "level": 2 } }),
        ),
        ..ProvinceRecord::default()
    };
    db.sects.insert(sid, sect);
    db.upsert_place(hq, pl);
    db.provinces.insert(prv, pr);
    let obj_tot = build_full_sheet(&member, &db, d, CompileGraphs::default()).total(&stat);
    assert!(obj_tot > 0.0);
    if let Some(p) = db.provinces.get_mut(prv) {
        p.buildings = Some(json!([{ "kind": hkind, "level": 1 }, { "kind": hkind, "level": 2 }]));
    }
    let arr_tot = build_full_sheet(&member, &db, d, CompileGraphs::default()).total(&stat);
    assert!((obj_tot - arr_tot).abs() < 1e-6);
    Ok(())
}

/// `RC14-5C-30`: Authoritative `diag.slots` with zero per-index fallback to `diag.placement`.
#[test]
fn rc14_5c_30_diag_slots_authoritative_no_placement_resurrection() -> Result<(), String> {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut player) = mk_person(111, true, 1)?;
    let mut diag = mk_diag(true, None);
    diag.placement = vec!["a-branch-in-spring".into(), "pill-smoke".into()];
    diag.slots = vec![
        DiagramSlotRecord {
            art_id: None,
            condition: None,
        },
        DiagramSlotRecord {
            art_id: Some("pill-smoke".into()),
            condition: None,
        },
    ];
    player.diagram_preset_foreseen = Some(diag);
    db.upsert_person(pid, player.clone());
    let session = SessionState {
        player_id: player.id.clone(),
        ..SessionState::default()
    };
    let board = build_formation_board(None, "foreseen", &session, &db, Some(d))
        .ok_or_else(|| "board".to_owned())?;
    assert_eq!(board.slots[0].art_id, None);
    assert_eq!(board.slots[1].art_id.as_deref(), Some("pill-smoke"));
    let bf = build(&player, &db, d);
    assert_eq!(bf["diagram"]["placement"][0].as_str(), Some(""));
    assert_eq!(bf["diagram"]["placement"][1].as_str(), Some("pill-smoke"));
    Ok(())
}

/// `RC14-5C-39` + `RC14-5C-43`: Unset beast loyalty defaults to `0.0`; `person.beasts` iterated first.
#[test]
fn rc14_5c_39_and_43_beast_loyalty_and_person_beasts_iteration() -> Result<(), String> {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut owner) = mk_person(112, true, 1)?;
    let b1 = add_beast(&mut db, 611, &owner.id, 1, Some(80.0), None)?;
    let _b2 = add_beast(&mut db, 612, &owner.id, 1, Some(80.0), None)?;
    let b3 = add_beast(&mut db, 613, &owner.id, 1, None, None)?;
    owner.beasts = vec![json!(b1.to_string()), json!(b3.to_string())];
    db.upsert_person(pid, owner.clone());
    let bf_own = build(&owner, &db, d);
    let ids: Vec<&str> = bf_own["companions"]
        .as_array()
        .map(|a| a.iter().filter_map(|c| c["comp_id"].as_str()).collect())
        .unwrap_or_default();
    assert_eq!(ids, vec![format!("beast:{b1}")]);

    owner.beasts.clear();
    assert_eq!(
        build(&owner, &db, d)["companions"].as_array().map(Vec::len),
        Some(2)
    );
    Ok(())
}

/// `RC14-5C-40` + `RC14-5C-41` + `RC14-5C-46`: Pouch `huyen_thuan_phu` shield gate, `fight_prep`
/// override precedence over character presets, and untyped elementless Phù Bảo.
#[test]
fn rc14_5c_40_41_and_46_pouch_shield_gate_prep_precedence_and_untyped_phu_bao() -> Result<(), String>
{
    let d = gd()?;
    let (k, lib) = get_or_compile_combat_env_arc(d)?;
    let mut db = WorldDb::default();
    let (npid, mut npc) = mk_person(113, false, 1)?;
    let ht = add_tal(&mut db, 1130, &npc.id, "huyen_thuan_phu", 1, 1.0, false)?;
    let tc = add_tal(&mut db, 1131, &npc.id, "thiet_cot_phu", 1, 1.0, false)?;
    npc.talisman_pouch = Some(json!([ht, tc]));
    db.upsert_person(npid, npc.clone());
    let bf0 = build(&npc, &db, d);
    assert!(bf0["ward"].get("shield_prep_pts").is_none());
    assert!(bf0["body"]["layers"][2].as_f64().unwrap_or(0.0) > 0.0);

    let kc = add_tal(&mut db, 1132, &npc.id, "kim_cuong", 0, 1.0, true)?;
    npc.talisman_pouch = Some(json!([ht, tc, kc]));
    assert!(
        build(&npc, &db, d)["ward"]["shield_prep_pts"]
            .as_f64()
            .unwrap_or(0.0)
            > 0.0
    );

    let (pid, mut player) = mk_person(114, true, 2)?;
    let off_char = add_tal(&mut db, 1140, &player.id, "liet_hoa_phu", 1, 1.0, false)?;
    let off_ov = add_tal(&mut db, 1141, &player.id, "doc_sat_phu", 1, 1.0, false)?;
    let pb = add_pb(&mut db, 1142, &player.id, None, None)?;
    player.prep_choice_presets = Some(json!({"stance": "char_preset"}));
    player.stored_jade_art = Some("a-branch-in-spring".into());
    player.si_chosen_tag = Some("char_tag".into());
    player.diagram_preset_foreseen = Some(mk_diag(false, Some(off_char)));
    player.slotted_phu_bao = Some(json!({ "item_id": pb }));
    player.extras.insert(
        "fight_prep".into(),
        json!({
            "prep_choices": {"stance": "per_fight_override"},
            "stored_jade_art": "pill-smoke",
            "si_chosen_tag": "per_fight_tag",
            "offense_prep": off_ov
        }),
    );
    db.upsert_person(pid, player.clone());

    let bf = build(&player, &db, d);
    assert_eq!(
        bf["prep_choices"]["stance"].as_str(),
        Some("per_fight_override")
    );
    assert!(has_art(&bf, "jade:pill-smoke") && !has_art(&bf, "jade:a-branch-in-spring"));
    assert_eq!(bf["chosen_tag"].as_str(), Some("per_fight_tag"));
    assert!(has_ef(&bf, "prep:doc_sat_phu") && !has_ef(&bf, "prep:liet_hoa_phu"));
    assert_eq!(bf["phu_bao"]["element"].as_str(), Some(""));
    assert_eq!(bf["phu_bao"]["dtype"].as_str(), Some("phys"));
    assert_eq!(bf["phu_bao"]["parts"], json!([[1.0, "phys", ""]]));
    assert!(
        !bf["phu_bao"]["tags"]
            .as_array()
            .is_some_and(|a| a.iter().any(|t| t.as_str() == Some("metal")))
    );
    assert!(compile_build_json(&k, &lib, &bf)?.phu_bao.present);
    Ok(())
}
