//! Wave 15 Sub-Lane `5C` fight-compile regression tests
//! (`RC15-5C-01`, `07`, `11`, `12`, `13`, `14`, `17`, `18`, `20`, `27`, `31`, `33`, `IC-W15-M3-INT-03`).

use std::io::Read;
use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_core::{ItemId, PersonId};
use sim_data::records_entities::{
    ItemAbilityEntry, PersonDiagramRecord, PersonTechDefRecord, PersonTechRecord, SkillEntryRecord,
    ThienPhuRecord,
};
use sim_data::{DataVal, FsAssetSource, GameData, ItemRecord, PersonRecord};
use sim_session::views::craft_abode::{
    build_beasts_detail_with_data, build_beasts_detail_with_locale,
};
use sim_session::views::fight::{
    CompileGraphs, FightCompileContext, person_to_sim_build_full, person_to_sim_build_full_with_ctx,
};
use sim_state::{Holder, SessionState, WorldDb, import_godot_json_save};

type TestRes = Result<(), String>;

fn gd() -> Result<&'static GameData, String> {
    static GD: OnceLock<Result<GameData, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None)).map_err(|e| format!("load GameData: {e}"))
    })
    .as_ref()
    .map_err(Clone::clone)
}

fn load_y200() -> Result<(SessionState, WorldDb), String> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
    let mut text = String::new();
    std::fs::File::open(&path)
        .and_then(|mut f| f.read_to_string(&mut text))
        .map_err(|e| format!("read y200: {e}"))?;
    let save = import_godot_json_save(text.as_bytes()).map_err(|e| format!("import y200: {e}"))?;
    Ok((save.session, save.db))
}

fn build(p: &PersonRecord, db: &WorldDb, d: &GameData) -> Value {
    person_to_sim_build_full(p, db, d, CompileGraphs::default())
}

fn build_ctx(p: &PersonRecord, db: &WorldDb, d: &GameData, ctx: FightCompileContext<'_>) -> Value {
    person_to_sim_build_full_with_ctx(p, db, d, CompileGraphs::default(), ctx)
}

fn person(db: &WorldDb, raw: u32) -> Result<PersonRecord, String> {
    PersonId::from_u32(raw)
        .and_then(|id| db.people.get(id))
        .cloned()
        .ok_or_else(|| format!("p{raw} missing"))
}

fn mk_person(raw: u32, is_player: bool, realm: i64) -> Result<(PersonId, PersonRecord), String> {
    let pid = PersonId::from_u32(raw).ok_or("nonzero person id")?;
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

fn add_item(
    db: &mut WorldDb,
    raw: u32,
    owner: &str,
    (kind, tpl, tier, qty): (&str, &str, i64, f64),
) -> Result<String, String> {
    let iid = ItemId::from_u32(raw).ok_or("nonzero item id")?;
    db.upsert_item(
        iid,
        ItemRecord {
            id: iid.to_string(),
            owner_id: Some(owner.to_owned()),
            kind: Some(kind.to_owned()),
            template_id: Some(tpl.to_owned()),
            tier: Some(tier),
            qty: Some(qty),
            ..ItemRecord::default()
        },
    );
    Ok(iid.to_string())
}

fn add_tal(
    db: &mut WorldDb,
    raw: u32,
    owner: &str,
    tpl: &str,
    tier: i64,
) -> Result<String, String> {
    add_item(db, raw, owner, ("talisman", tpl, tier, 2.0))
}

fn mk_diag(id: &str, off: Option<String>) -> PersonDiagramRecord {
    PersonDiagramRecord {
        id: id.to_owned(),
        diagram_id: Some(id.to_owned()),
        level: 1,
        lay: true,
        offense_talisman: off,
        ..PersonDiagramRecord::default()
    }
}

fn set_tech(p: &mut PersonRecord, arts: &[&str], effects: &[&str]) {
    let def = PersonTechDefRecord {
        tech_id: "t5c".into(),
        name: "t5c".into(),
        tech_kind: "main".into(),
        layers: 2,
        names: vec!["hoa".into()],
        abilities: arts
            .iter()
            .map(|a| ItemAbilityEntry {
                ability_id: (*a).into(),
                unlock_layer: 1.0,
            })
            .collect(),
        effects: effects
            .iter()
            .map(|e| json!({"name": e, "unlock_layer": 1}))
            .collect(),
        ..PersonTechDefRecord::default()
    };
    p.main_tech = Some("t5c".into());
    p.techniques.insert(
        "t5c".into(),
        PersonTechRecord {
            layer: Some(2),
            def: Some(Arc::new(def)),
            ..PersonTechRecord::default()
        },
    );
}

fn has_ef(bf: &Value, id: &str) -> bool {
    bf["effects"]
        .as_array()
        .is_some_and(|a| a.iter().any(|e| e["id"].as_str() == Some(id)))
}

fn belt_count(bf: &Value) -> usize {
    bf["effects"].as_array().map_or(0, |a| {
        a.iter()
            .filter_map(|e| e["id"].as_str())
            .filter(|s| s.starts_with("combat_belt:") || s.starts_with("belt:"))
            .count()
    })
}

fn shield_pts(bf: &Value) -> f64 {
    bf["ward"]["shield_prep_pts"].as_f64().unwrap_or(0.0)
}

fn companion<'a>(bf: &'a Value, id: &str) -> Option<&'a Value> {
    bf["companions"]
        .as_array()?
        .iter()
        .find(|c| c["comp_id"].as_str() == Some(id))
}

fn talismans(bf: &Value) -> Vec<(String, bool)> {
    bf["arts"]
        .as_array()
        .map(|a| {
            a.iter()
                .filter(|x| x["is_talisman"].as_bool() == Some(true))
                .map(|x| {
                    (
                        x["id"].as_str().unwrap_or("").to_owned(),
                        x["talisman_free_slot"].as_bool() == Some(true),
                    )
                })
                .collect()
        })
        .unwrap_or_default()
}

/// `RC15-5C-01`: a worldgen companion saved with `hatched: false` fights and is shown hatched.
#[test]
fn rc15_5c_01_imported_unhatched_flag_companion_fights_and_shows_hatched() -> TestRes {
    let d = gd()?;
    let (mut session, db) = load_y200()?;
    let owner = person(&db, 2210)?;
    let beast = person(&db, 5208)?;
    assert_eq!(beast.hatched, Some(false));
    assert!(beast.alive && beast.is_beast);
    assert_eq!(beast.loyalty, Some(80.0));

    let bf = build(&owner, &db, d);
    let comp = companion(&bf, "beast:p5208").ok_or("p5208 was not compiled into the fight")?;
    assert!(comp["c"].as_f64().is_some_and(|c| c > 0.0));

    session.player_id = owner.id.clone();
    let view = build_beasts_detail_with_data(&session, &db, Some(d));
    let row = view
        .beasts
        .iter()
        .find(|b| b.entity_id == "p5208")
        .ok_or("p5208 missing from the beasts view")?;
    assert!(row.hatched && row.active_in_combat);

    // Control: benching the beast is what removes it, not the stale egg flag.
    let mut benched = db;
    let bid = PersonId::from_u32(5208).ok_or("id")?;
    if let Some(b) = benched.people.get_mut(bid) {
        b.active_in_combat = Some(false);
    }
    assert!(companion(&build(&owner, &benched, d), "beast:p5208").is_none());
    Ok(())
}

/// `RC15-5C-07`: fight prep needs ownership at the exact tier, the wielder's realm, the right
/// category/use, and (for `huyen_thuan_phu`) a slotted shield ward, for the player too.
#[test]
fn rc15_5c_07_fight_prep_rejects_forged_unowned_and_ungated_entries() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut pl) = mk_person(301, true, 0)?;
    let ward = add_tal(&mut db, 3010, &pl.id, "kim_cuong", 0)?;
    pl.slotted_talismans = Some(json!([{ "item_id": ward }]));
    db.upsert_person(pid, pl.clone());
    let arm = |p: &PersonRecord, slot: &str, v: Value| {
        let mut q = p.clone();
        q.extras.insert("fight_prep".into(), json!({ slot: v }));
        q
    };
    let forged = |tier: i64| json!({"template": "huyen_thuan_phu", "tier": tier});

    // Unowned at any tier: ignored.
    for tier in [0, 4] {
        assert_eq!(
            shield_pts(&build(&arm(&pl, "defense_prep", forged(tier)), &db, d)),
            0.0
        );
    }
    // Owning a T0 slip never backs a forged T4 claim, and a real T4 is above realm 0.
    let t0 = add_tal(&mut db, 3011, &pl.id, "huyen_thuan_phu", 0)?;
    assert_eq!(
        shield_pts(&build(&arm(&pl, "defense_prep", forged(4)), &db, d)),
        0.0
    );
    let t4 = add_tal(&mut db, 3012, &pl.id, "huyen_thuan_phu", 4)?;
    for v in [forged(4), json!(t4)] {
        assert_eq!(
            shield_pts(&build(&arm(&pl, "defense_prep", v), &db, d)),
            0.0
        );
    }
    // The legitimate slip works, by object and by item ID.
    let armed = arm(&pl, "defense_prep", json!(t0));
    assert!(shield_pts(&build(&armed, &db, d)) > 0.0);
    assert!(shield_pts(&build(&arm(&pl, "defense_prep", forged(0)), &db, d)) > 0.0);

    // Unequipping the shield ward after arming drops the prep to zero.
    let mut unwarded = armed.clone();
    unwarded.slotted_talismans = None;
    assert_eq!(shield_pts(&build(&unwarded, &db, d)), 0.0);

    // A defense slip in the offense slot (and a combat talisman as prep) is not a prep.
    let wrong_use = build(&arm(&pl, "offense_prep", json!(t0)), &db, d);
    assert!(!has_ef(&wrong_use, "prep:huyen_thuan_phu") && shield_pts(&wrong_use) == 0.0);
    let wrong_cat = build(&arm(&pl, "offense_prep", json!(ward)), &db, d);
    assert!(!has_ef(&wrong_cat, "prep:kim_cuong"));
    Ok(())
}

/// `RC16-5C-05` + `RC15-5C-20`: over-realm scaled combat slips are rejected (never clamped down),
/// realm-matched slips compile, and lost slips never compile.
#[test]
fn rc15_5c_07_and_20_slotted_talisman_realm_cap_and_lost_items() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut pl) = mk_person(302, true, 1)?;
    let hi = add_tal(&mut db, 3020, &pl.id, "hoa_cau", 4)?;
    pl.slotted_talismans = Some(json!([{ "item_id": hi }]));
    db.upsert_person(pid, pl.clone());
    assert!(talismans(&build(&pl, &db, d)).is_empty());
    let ok_id = add_tal(&mut db, 3021, &pl.id, "hoa_cau", 1)?;
    pl.slotted_talismans = Some(json!([{ "item_id": ok_id }]));
    db.upsert_person(pid, pl.clone());
    assert_eq!(
        talismans(&build(&pl, &db, d)),
        vec![("tal:hoa_cau:t1".to_owned(), false)]
    );
    let iid = ItemId::from_u32(3021).ok_or("id")?;
    if let Some(it) = db.items.get_mut(iid) {
        it.lost = Some(true);
    }
    assert!(talismans(&build(&pl, &db, d)).is_empty());
    Ok(())
}

/// `RC15-5C-11`: ambush uses the ambush preset only; `diagram_always` lays the foreseen one.
#[test]
fn rc15_5c_11_ambush_and_diagram_always_preset_choice() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut pl) = mk_person(303, true, 2)?;
    db.ledger.seed_balance(&Holder::Player, 5_000.0);
    pl.diagram_preset_foreseen = Some(mk_diag("truong_xa", None));
    db.upsert_person(pid, pl.clone());
    let ambush = |p: &PersonRecord| {
        build_ctx(
            p,
            &db,
            d,
            FightCompileContext {
                situation: Some("ambush"),
                ..FightCompileContext::default()
            },
        )
    };
    // No ambush preset: the fighter is caught with no diagram at all.
    assert!(ambush(&pl).get("diagram").is_none_or(Value::is_null));
    // `diagram_always` lays the foreseen preset even when an ambush preset exists.
    pl.extras.insert("diagram_always".into(), json!(true));
    assert_eq!(ambush(&pl)["diagram"]["laid"].as_bool(), Some(true));
    let mut amb = mk_diag("truong_xa", None);
    amb.placement = vec!["pill-smoke".to_owned()];
    pl.diagram_preset_ambush = Some(amb);
    let always = ambush(&pl);
    assert_eq!(always["diagram"]["laid"].as_bool(), Some(true));
    assert_ne!(
        always["diagram"]["placement"][0].as_str(),
        Some("pill-smoke")
    );
    pl.extras.shift_remove("diagram_always");
    let plain = ambush(&pl);
    assert_eq!(plain["diagram"]["laid"].as_bool(), Some(false));
    assert_eq!(
        plain["diagram"]["placement"][0].as_str(),
        Some("pill-smoke")
    );
    Ok(())
}

/// `IC-W15-M3-INT-03`: `pure_arena`, `exclude_belt_pills`, and `prep_preset_override` flags.
#[test]
fn ic_w15_m3_int_03_arena_tribulation_and_preset_override_flags() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut pl) = mk_person(304, true, 2)?;
    db.ledger.seed_balance(&Holder::Player, 5_000.0);
    let prep = add_tal(&mut db, 3040, &pl.id, "liet_hoa_phu", 1)?;
    let pill = add_item(&mut db, 3041, &pl.id, ("pill", "hoi_xuan_dan", 0, 2.0))?;
    pl.diagram_preset_foreseen = Some(mk_diag("truong_xa", Some(prep)));
    pl.prep_choice_presets = Some(json!({"stance": "x"}));
    pl.stored_jade_art = Some("a-branch-in-spring".into());
    pl.extras.insert("combat_belt_pill".into(), json!(pill));
    db.upsert_person(pid, pl.clone());

    let open = build(&pl, &db, d);
    assert!(has_ef(&open, "prep:liet_hoa_phu") && belt_count(&open) == 1);
    assert_eq!(open["diagram"]["laid"].as_bool(), Some(true));

    let arena = build_ctx(
        &pl,
        &db,
        d,
        FightCompileContext {
            pure_arena: true,
            ..FightCompileContext::default()
        },
    );
    assert!(!has_ef(&arena, "prep:liet_hoa_phu") && belt_count(&arena) == 0);
    assert_eq!(arena["diagram"]["laid"].as_bool(), Some(false));
    assert!(arena.get("prep_choices").is_none_or(Value::is_null));
    assert!(!arena["arts"].as_array().is_some_and(|a| {
        a.iter()
            .any(|x| x["id"].as_str().is_some_and(|s| s.starts_with("jade:")))
    }));

    // Tribulations drop only the belt; preps and the laid diagram stay.
    let trib = build_ctx(
        &pl,
        &db,
        d,
        FightCompileContext {
            exclude_belt_pills: true,
            ..FightCompileContext::default()
        },
    );
    assert!(has_ef(&trib, "prep:liet_hoa_phu") && belt_count(&trib) == 0);
    assert_eq!(trib["diagram"]["laid"].as_bool(), Some(true));

    // A stored blind situation suppresses preps; the override forces the foreseen situation.
    pl.extras.insert("fight_situation".into(), json!("blind"));
    assert!(!has_ef(&build(&pl, &db, d), "prep:liet_hoa_phu"));
    let forced = build_ctx(
        &pl,
        &db,
        d,
        FightCompileContext {
            prep_preset_override: Some("foreseen"),
            ..FightCompileContext::default()
        },
    );
    assert!(has_ef(&forced, "prep:liet_hoa_phu"));
    Ok(())
}

/// `RC15-5C-12`: v1 `interaction_flags["art_guards"]` compile; the v2 `guard:<id>` key wins.
#[test]
fn rc15_5c_12_imported_art_guards_are_kept() -> TestRes {
    let d = gd()?;
    let db = WorldDb::default();
    let (_, mut pl) = mk_person(305, true, 1)?;
    set_tech(&mut pl, &["pill-smoke"], &[]);
    let guard = |bf: &Value| bf["art_guards"]["pill-smoke"][0]["value"].as_f64();
    assert_eq!(guard(&build(&pl, &db, d)), None);
    pl.interaction_flags = Some(json!({"art_guards": {"pill-smoke": "hp_le_30"}}));
    assert_eq!(guard(&build(&pl, &db, d)), Some(0.30));
    pl.extras
        .insert("guard:pill-smoke".into(), json!("qi_ge_65"));
    assert_eq!(guard(&build(&pl, &db, d)), Some(0.65));
    Ok(())
}

/// `RC15-5C-13`: the beast's authored `combat.strikes` beats its strongest base element.
#[test]
fn rc15_5c_13_beast_primary_element_honours_strikes() -> TestRes {
    let d = gd()?;
    let (_, db) = load_y200()?;
    for (owner, beast) in [(1957_u32, 2050_u32), (228, 2020), (132, 2037)] {
        let own = person(&db, owner)?;
        let b = person(&db, beast)?;
        let strikes = b.combat.as_ref().and_then(|c| c.get("strikes")).cloned();
        assert_eq!(strikes, Some(json!("bang")));
        let bf = build(&own, &db, d);
        let cid = format!("beast:{}", b.id);
        let comp = companion(&bf, &cid).ok_or_else(|| format!("{cid} missing"))?;
        assert_eq!(comp["dtype"].as_str(), Some("cold"), "{cid}");
        let foe_stack = |bf: &Value| {
            let hook = format!("{cid}:a");
            let effects = bf["effects"].as_array().cloned().unwrap_or_default();
            effects
                .iter()
                .filter(|e| e["id"].as_str() == Some(hook.as_str()))
                .flat_map(|e| e["do"].as_array().cloned().unwrap_or_default())
                .find(|x| x["stacks"]["side"].as_str() == Some("foe"))
                .and_then(|x| x["stacks"]["el"].as_str().map(str::to_owned))
        };
        assert_eq!(foe_stack(&bf).as_deref(), Some("ice"), "{cid}");
        // Changing only the recorded strikes changes what the beast lands.
        let mut fire_db = db.clone();
        let mut fire = b.clone();
        if let Some(c) = fire.combat.as_mut() {
            c["strikes"] = json!("hoa");
        }
        fire_db.upsert_person(PersonId::from_u32(beast).ok_or("id")?, fire);
        let fire_bf = build(&own, &fire_db, d);
        let comp = companion(&fire_bf, &cid).ok_or("fire companion")?;
        assert_eq!(comp["dtype"].as_str(), Some("fire"), "{cid}");
        assert_ne!(foe_stack(&fire_bf).as_deref(), Some("ice"), "{cid}");
    }
    Ok(())
}

/// `RC15-5C-14` + `RC15-5C-27`: the virtual NPC pill belt counts in rankings, needs a real pill
/// art tag, and is skipped in blind fights, tribulations, and pure arenas.
#[test]
fn rc15_5c_14_and_27_npc_pill_belt_contexts() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut npc) = mk_person(306, false, 2)?;
    npc.skills
        .get_or_insert_with(sim_core::OrdMap::new)
        .insert("dan_dao".into(), SkillEntryRecord { level: 6, xp: 0.0 });
    set_tech(&mut npc, &["second-brewing"], &[]);
    db.upsert_person(pid, npc.clone());
    assert!(build(&npc, &db, d).get("pill").is_none());

    set_tech(&mut npc, &["pill-smoke"], &[]);
    let base = FightCompileContext::default();
    let has = |ctx: FightCompileContext<'_>| build_ctx(&npc, &db, d, ctx).get("pill").is_some();
    assert!(has(base));
    assert!(has(FightCompileContext {
        for_ranking: true,
        ..base
    }));
    for ctx in [
        FightCompileContext {
            situation: Some("blind"),
            ..base
        },
        FightCompileContext {
            pure_arena: true,
            ..base
        },
        FightCompileContext {
            exclude_belt_pills: true,
            ..base
        },
    ] {
        assert!(!has(ctx));
    }
    Ok(())
}

/// `RC15-5C-17` + `RC15-5C-18`: pouch slips fill ordinary slots before free ones, and a pouch copy
/// of an `item_id`-only slotted template never slots twice.
#[test]
fn rc15_5c_17_and_18_npc_pouch_slot_order_and_template_dedup() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut npc) = mk_person(307, false, 1)?;
    let slotted = add_tal(&mut db, 3070, &npc.id, "hoa_cau", 0)?;
    let dup = add_tal(&mut db, 3071, &npc.id, "hoa_cau", 1)?;
    let ward = add_tal(&mut db, 3072, &npc.id, "kim_cuong", 1)?;
    npc.tribulation_buffs = Some(json!([{
        "source": "test",
        "mods": [{"stat": "free_slots_talisman", "value": 1.0}]
    }]));
    npc.slotted_talismans = Some(json!([{ "item_id": slotted }]));
    npc.talisman_pouch = Some(json!([dup, ward]));
    db.upsert_person(pid, npc.clone());
    assert_eq!(
        talismans(&build(&npc, &db, d)),
        vec![
            ("tal:hoa_cau:t0".to_owned(), false),
            ("tal:kim_cuong:t1".to_owned(), false),
        ]
    );
    Ok(())
}

/// `RC15-5C-31`: a companion fights under its nickname when it has one.
#[test]
fn rc15_5c_31_companion_nickname_is_shown() -> TestRes {
    let d = gd()?;
    let (_, mut db) = load_y200()?;
    let owner = person(&db, 2210)?;
    let name_of = |db: &WorldDb| {
        companion(&build(&owner, db, d), "beast:p5208")
            .and_then(|c| c["comp_name"].as_str())
            .map(str::to_owned)
    };
    assert_eq!(name_of(&db).as_deref(), Some("Băng Lân Lang"));
    let bid = PersonId::from_u32(5208).ok_or("id")?;
    for (nick, want) in [("Tiểu Bạch", "Tiểu Bạch"), ("  ", "Băng Lân Lang")] {
        if let Some(b) = db.people.get_mut(bid) {
            b.nickname = Some(nick.to_owned());
        }
        assert_eq!(name_of(&db).as_deref(), Some(want));
    }
    Ok(())
}

/// `RC15-5C-33`: an unnamed colony shows its species name in the player's language.
#[test]
fn rc15_5c_33_insect_species_name_follows_the_locale() -> TestRes {
    let d = gd()?;
    let species = d.creatures_linh_trung.config.get("species");
    let species = species.and_then(DataVal::as_map).ok_or("species map")?;
    let text = |v: &DataVal, k: &str| v.get(k).and_then(DataVal::as_str).map(str::to_owned);
    let (id, name, name_vi) = species
        .iter()
        .find_map(|(id, v)| {
            let en = text(v, "name_en").or_else(|| text(v, "name"))?;
            let vi = text(v, "name_vi").filter(|vi| *vi != en)?;
            Some((id.clone(), en, vi))
        })
        .ok_or("no species with a separate Vietnamese name")?;
    let mut db = WorldDb::default();
    let (pid, mut pl) = mk_person(320, true, 1)?;
    pl.insect_colonies = Some(json!([{ "id": "c1", "species": id }]));
    db.upsert_person(pid, pl);
    let session = SessionState {
        player_id: pid.to_string(),
        ..SessionState::default()
    };
    for (locale, want) in [("en", &name), ("vi", &name_vi), ("vi-VN", &name_vi)] {
        let view = build_beasts_detail_with_locale(&session, &db, Some(d), locale);
        assert_eq!(&view.colonies[0].name, want, "{locale}");
    }
    Ok(())
}

/// `T-006` (`#02`): all 8 Way `own.life.*` facts compile into fighter JSON from live state.
#[test]
fn t006_life_facts_compile_into_fighter_json() -> TestRes {
    let d = gd()?;
    let mut db = WorldDb::default();
    let (pid, mut p) = mk_person(321, true, 2)?;
    p.extras.insert("kill_count".to_owned(), json!(7));
    p.extras.insert("win_streak".to_owned(), json!(4));
    p.extras
        .insert("tribulations_survived".to_owned(), json!(2));
    p.extras.insert("merit".to_owned(), json!(120));
    p.extras.insert("renown".to_owned(), json!(1500));
    p.extras.insert("tipsiness".to_owned(), json!(12));
    p.extras.insert("calamity_marks".to_owned(), json!(18));
    p.extras.insert("blood_purity".to_owned(), json!(33));
    db.upsert_person(pid, p.clone());
    let life = build(&p, &db, d)["life"]
        .as_object()
        .cloned()
        .ok_or("missing life object")?;
    for (k, want) in [
        ("kill_count", 7.0),
        ("win_streak", 4.0),
        ("tribulations_survived", 2.0),
        ("merit", 120.0),
        ("renown", 1500.0),
        ("tipsiness", 12.0),
        ("calamity_marks", 18.0),
        ("blood_purity", 33.0),
    ] {
        assert_eq!(life.get(k).and_then(Value::as_f64), Some(want), "{k}");
    }

    // Fallback paths: lethal duel_win memories, tribulation_buffs, danh_vong, tuu_tipsy, defaults.
    let (pid2, mut p2) = mk_person(322, false, 2)?;
    p2.memories = vec![
        json!({"kind": "duel_win", "lethal": true}),
        json!({"kind": "duel_win", "lethal": false}),
        json!({"kind": "duel_win", "lethal": true}),
    ];
    p2.tribulation_buffs = Some(json!([{"step_id": "s1"}, {"step_id": "s2"}, {"step_id": "s3"}]));
    p2.extras.insert("danh_vong".to_owned(), json!(880));
    p2.fight_meters = Some(json!({"tuu_tipsy": 9}));
    db.upsert_person(pid2, p2.clone());
    let life2 = build(&p2, &db, d)["life"]
        .as_object()
        .cloned()
        .ok_or("missing life object 2")?;
    for (k, want) in [
        ("kill_count", 2.0),
        ("win_streak", 0.0),
        ("tribulations_survived", 3.0),
        ("merit", 0.0),
        ("renown", 880.0),
        ("tipsiness", 9.0),
        ("calamity_marks", 0.0),
        ("blood_purity", 0.0),
    ] {
        assert_eq!(
            life2.get(k).and_then(Value::as_f64),
            Some(want),
            "fallback {k}"
        );
    }
    Ok(())
}
