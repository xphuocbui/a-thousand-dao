//! Verification suite for Item #2 (`CharacterView.preflight`) and Item #3 (`FighterLookDto`
//! additive pre-fight telegraph hints: `death_refusal_source`, `threshold_notches`,
//! `has_dipper`, `has_soul_art`, `ward_intents`).

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{CharacterView, FighterLookDto, ObserverDashboardView};
use sim_core::{EventId, IdKey, ItemId, OrdMap, PersonId, PlaceId, SectId};
use sim_data::records_entities::{
    DiagramSlotRecord, ItemAbilityEntry, PersonDiagramRecord, PersonTechDefRecord,
    PersonTechRecord, ThienPhuRecord,
};
use sim_data::{
    EventRecord, FsAssetSource, GameData, ItemRecord, PersonRecord, PlaceRecord, SectRecord,
};
use sim_session::views::character::build_character_detail;
use sim_session::views::fight::run_live_practice_fight;
use sim_session::views::observer_god::{ObserverDashboardParams, build_observer_dashboard_with_gd};
use sim_state::{SessionState, WorldDb};

type TestRes<T = ()> = Result<T, String>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn base_person(raw_id: u32, name: &str) -> TestRes<(PersonId, PersonRecord)> {
    let pid = PersonId::from_raw(raw_id).ok_or_else(|| "nonzero person id".to_owned())?;
    let rec = PersonRecord {
        id: pid.to_string(),
        name: name.to_owned(),
        alive: true,
        age: 28.0,
        realm_index: 2,
        level: 20,
        level_peak: 20,
        vitality: 1.0,
        thien_phu: Some(ThienPhuRecord {
            ngo_tinh: 60.0,
            can_cot: 60.0,
            than_hon: 60.0,
            khi_van: 55.0,
            dao_tam: 60.0,
            mi_luc: 55.0,
            nghi_luc: 55.0,
        }),
        ..PersonRecord::default()
    };
    Ok((pid, rec))
}

#[test]
fn character_view_populates_preflight_and_deserializes_legacy_json_without_preflight() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let (pid, mut player) = base_person(1, "Lin Qing")?;
    player.is_player = true;
    player.linh_can = Some(json!({"elements": {"kim": 80.0}}));
    // Slotted technique with one metal sword art (`the-handle-points-east`) + a non-sword art
    // plus `"Ten Thousand Swords Return"` (`only_tag: "sword"`) to verify stripped_arts populates!
    let tech = PersonTechRecord {
        layer: Some(6),
        def: Some(Arc::new(PersonTechDefRecord {
            tech_id: "t_sword_test".to_owned(),
            name: "Sword Test Manual".to_owned(),
            tech_kind: "main".to_owned(),
            abilities: vec![
                ItemAbilityEntry {
                    ability_id: "the-handle-points-east".to_owned(),
                    unlock_layer: 1.0,
                },
                ItemAbilityEntry {
                    ability_id: "ash-rebirth".to_owned(),
                    unlock_layer: 1.0,
                },
            ],
            effects: vec![Value::String("Ten Thousand Swords Return".to_owned())],
            ..PersonTechDefRecord::default()
        })),
        ..PersonTechRecord::default()
    };
    player.techniques.insert("t_sword_test".to_owned(), tech);
    player.main_tech = Some("t_sword_test".to_owned());
    db.upsert_person(pid, player.clone());

    let session = SessionState {
        player_id: player.id.clone(),
        ..SessionState::default()
    };
    let view = build_character_detail(Some(&player.id), &session, &db, Some(&gd))
        .ok_or_else(|| "CharacterView missing".to_owned())?;
    let pf = view
        .preflight
        .as_ref()
        .ok_or_else(|| "CharacterView.preflight should be populated".to_owned())?;

    assert_eq!(pf.total_art_count, 2);
    assert_eq!(pf.active_art_count, 1);
    assert_eq!(pf.active_art_ratio, "1 / 2");
    assert_eq!(pf.active_art_ids, vec!["the-handle-points-east".to_owned()]);
    assert_eq!(pf.stripped_arts.len(), 1);
    assert_eq!(pf.stripped_arts[0].art_id, "ash-rebirth");
    assert_eq!(pf.stripped_arts[0].only_tag, "sword");
    assert!(!pf.has_zero_offense);
    assert!(!pf.is_clean);
    assert!(pf.error_count >= 1);

    // Round-trip serialization succeeds and legacy JSON omitting `preflight` deserializes cleanly.
    let mut wire = serde_json::to_value(&view).map_err(|e| format!("serialize view: {e}"))?;
    assert!(wire.get("preflight").is_some_and(Value::is_object));
    if let Some(obj) = wire.as_object_mut() {
        obj.remove("preflight");
    }
    let legacy: CharacterView =
        serde_json::from_value(wire).map_err(|e| format!("deserialize legacy view: {e}"))?;
    assert_eq!(legacy.preflight, None);
    Ok(())
}

#[test]
fn fighter_look_populates_telegraph_hints_and_deserializes_legacy_json() -> TestRes {
    let gd = shared_gd()?;
    let mut db = WorldDb::default();

    // Side A: Dipper + Soul art + Death Refusal (`last-blossom`) + Canopy & Reserved & Reflect wards.
    let (pid_a, mut side_a) = base_person(1, "Dipper Master")?;
    side_a.is_player = true;
    side_a.linh_can = Some(json!({"elements": {"kim": 85.0, "hoa": 40.0}}));
    side_a.diagram = Some(PersonDiagramRecord {
        diagram_id: Some("truong_xa".to_owned()),
        level: 3,
        slots: vec![
            DiagramSlotRecord {
                art_id: Some("the-handle-points-east".to_owned()),
                condition: None,
            },
            DiagramSlotRecord {
                art_id: Some("last-blossom".to_owned()),
                condition: None,
            },
            DiagramSlotRecord {
                art_id: Some("branding-seal".to_owned()),
                condition: None,
            },
            DiagramSlotRecord {
                art_id: Some("ash-rebirth".to_owned()),
                condition: None,
            },
        ],
        ..PersonDiagramRecord::default()
    });

    let ward_canopy_id = ItemId::from_raw(50).ok_or_else(|| "item id 50".to_owned())?;
    db.upsert_item(
        ward_canopy_id,
        ItemRecord {
            id: ward_canopy_id.to_string(),
            owner_id: Some(side_a.id.clone()),
            kind: Some("artifact".to_owned()),
            named: Some("s2a-a6-spirit-parasol-canopy-ward".to_owned()),
            ..ItemRecord::default()
        },
    );
    let ward_reserved_id = ItemId::from_raw(51).ok_or_else(|| "item id 51".to_owned())?;
    db.upsert_item(
        ward_reserved_id,
        ItemRecord {
            id: ward_reserved_id.to_string(),
            owner_id: Some(side_a.id.clone()),
            kind: Some("artifact".to_owned()),
            named: Some("s2a-a4-cornerstone-anchor-ward".to_owned()),
            ..ItemRecord::default()
        },
    );
    let ward_reflect_id = ItemId::from_raw(52).ok_or_else(|| "item id 52".to_owned())?;
    db.upsert_item(
        ward_reflect_id,
        ItemRecord {
            id: ward_reflect_id.to_string(),
            owner_id: Some(side_a.id.clone()),
            kind: Some("artifact".to_owned()),
            named: Some("s2a-a3-counter-thorns-ward".to_owned()),
            ..ItemRecord::default()
        },
    );
    side_a.equipped = Some(json!({
        "ward_gear": ward_canopy_id.to_string(),
        "body_gear": ward_reserved_id.to_string(),
        "relic_0": ward_reflect_id.to_string()
    }));
    db.upsert_person(pid_a, side_a.clone());

    // Side B: Plain fighter with Drain + Cast wards and no Dipper / Soul / Death Refusal.
    let (pid_b, mut side_b) = base_person(2, "Plain Disciple")?;
    side_b.linh_can = Some(json!({"elements": {"tho": 70.0}}));
    let ward_drain_id = ItemId::from_raw(53).ok_or_else(|| "item id 53".to_owned())?;
    db.upsert_item(
        ward_drain_id,
        ItemRecord {
            id: ward_drain_id.to_string(),
            owner_id: Some(side_b.id.clone()),
            kind: Some("artifact".to_owned()),
            named: Some("s2a-a1-pear-blossom-frost-veil".to_owned()),
            ..ItemRecord::default()
        },
    );
    let ward_cast_id = ItemId::from_raw(54).ok_or_else(|| "item id 54".to_owned())?;
    db.upsert_item(
        ward_cast_id,
        ItemRecord {
            id: ward_cast_id.to_string(),
            owner_id: Some(side_b.id.clone()),
            kind: Some("artifact".to_owned()),
            named: Some("s2a-a2-simmer-lid-wood-ward".to_owned()),
            ..ItemRecord::default()
        },
    );
    side_b.equipped = Some(json!({
        "ward_gear": ward_drain_id.to_string(),
        "body_gear": ward_cast_id.to_string()
    }));
    db.upsert_person(pid_b, side_b.clone());

    let session = SessionState {
        player_id: side_a.id.clone(),
        ..SessionState::default()
    };
    let pb = run_live_practice_fight(
        "f_telegraph_1".to_owned(),
        Some(&side_b.id),
        4242,
        &session,
        &db,
        &gd,
    )?;

    assert_eq!(
        pb.side_a.death_refusal_source.as_deref(),
        Some("last-blossom")
    );
    assert_eq!(pb.side_a.has_dipper, Some(true));
    assert_eq!(pb.side_a.has_soul_art, Some(true));
    let notches_a = pb
        .side_a
        .threshold_notches
        .as_ref()
        .ok_or_else(|| "side_a threshold_notches expected".to_owned())?;
    assert!(
        notches_a.contains(&0.35),
        "ash-rebirth 0.35 notch: {notches_a:?}"
    );
    assert!(
        notches_a.contains(&0.50),
        "soul/ash-rebirth 0.50 notch: {notches_a:?}"
    );
    assert!(
        notches_a.windows(2).all(|w| w[0] < w[1]),
        "notches must be sorted & unique"
    );
    assert_eq!(
        pb.side_a.ward_intents.as_deref(),
        Some(
            &[
                "canopy".to_owned(),
                "reflect".to_owned(),
                "reserved".to_owned()
            ][..]
        )
    );

    assert_eq!(pb.side_b.death_refusal_source, None);
    assert_eq!(pb.side_b.has_dipper, Some(false));
    assert_eq!(pb.side_b.has_soul_art, Some(false));
    assert_eq!(
        pb.side_b.ward_intents.as_deref(),
        Some(&["drain".to_owned(), "cast".to_owned()][..])
    );

    // Legacy FighterLookDto JSON omitting all 5 new fields deserializes cleanly.
    let mut wire = serde_json::to_value(&*pb.side_a).map_err(|e| format!("serialize look: {e}"))?;
    if let Some(obj) = wire.as_object_mut() {
        for key in [
            "death_refusal_source",
            "threshold_notches",
            "has_dipper",
            "has_soul_art",
            "ward_intents",
        ] {
            obj.remove(key);
        }
    }
    let legacy: FighterLookDto =
        serde_json::from_value(wire).map_err(|e| format!("deserialize legacy look: {e}"))?;
    assert_eq!(legacy.death_refusal_source, None);
    assert_eq!(legacy.threshold_notches, None);
    assert_eq!(legacy.has_dipper, None);
    assert_eq!(legacy.has_soul_art, None);
    assert_eq!(legacy.ward_intents, None);
    Ok(())
}

#[test]
fn base_common_wards_classify_real_model_not_drain() -> TestRes {
    let gd = shared_gd()?;
    let cases = [
        ("thuan", "ward_gear", "cast"),
        ("giap", "body_gear", "cast"),
        ("chuong", "ward_gear", "reflect"),
        ("dao_bao", "body_gear", "drain"),
    ];
    for (idx, (base_key, slot_name, expected_intent)) in cases.into_iter().enumerate() {
        let mut db = WorldDb::default();
        let (pid_a, mut fighter) = base_person(1, "Base Ward Tester")?;
        fighter.is_player = true;
        fighter.linh_can = Some(json!({"elements": {"kim": 75.0}}));
        let item_id =
            ItemId::from_raw(200 + idx as u32).ok_or_else(|| "base ward item id".to_owned())?;
        db.upsert_item(
            item_id,
            ItemRecord {
                id: item_id.to_string(),
                owner_id: Some(fighter.id.clone()),
                kind: Some("artifact".to_owned()),
                base: Some(base_key.to_owned()),
                tier: Some(2),
                ..ItemRecord::default()
            },
        );
        fighter.equipped = Some(json!({ slot_name: item_id.to_string() }));
        db.upsert_person(pid_a, fighter.clone());

        let (pid_b, foe) = base_person(2, "Sparring Dummy")?;
        db.upsert_person(pid_b, foe.clone());

        let session = SessionState {
            player_id: fighter.id.clone(),
            ..SessionState::default()
        };
        let pb = run_live_practice_fight(
            format!("f_base_ward_{base_key}"),
            Some(&foe.id),
            5100 + idx as u64,
            &session,
            &db,
            &gd,
        )?;
        assert_eq!(
            pb.side_a.ward_intents.as_deref(),
            Some(&[expected_intent.to_owned()][..]),
            "base `{base_key}` common ward must classify as `{expected_intent}`"
        );
    }
    Ok(())
}

#[test]
fn named_items_and_string_ward_ids_resolve_real_model_and_skip_base_common_ward() -> TestRes {
    let gd = shared_gd()?;
    let (pid_b, foe) = base_person(2, "Sparring Dummy")?;

    // 1. Named item with string ward ID (`cast` model, no keyword in id/name) on `dao_bao` (`drain` base)
    //    must classify as `["cast"]` only — neither false `"drain"` from string ward nor base leak.
    // 2. Named item with string ward ID (`reserved` model) on `thuan` (`cast` base) must classify as
    //    `["reserved"]` only — skipping `thuan`'s base common ward.
    // 3. Named item with string ward ID (`per_hit` model) on `thuan` (`cast` base) must classify as
    //    `["reflect"]` only — skipping `thuan`'s base common ward.
    // 4. Standalone item carrying only a string ward ID (`per_hit` or `cast`, no `named`, no `base`)
    //    resolves its real model from `combat_library` instead of falling back to `"drain"`.
    struct WardCase<'a> {
        label: &'a str,
        named: Option<&'a str>,
        base: Option<&'a str>,
        wards: Value,
        expected: &'a [&'a str],
    }

    let cases = [
        WardCase {
            label: "named_cast_on_drain_base",
            named: Some("s2a-a13-grave-omen-veil-robe"),
            base: Some("dao_bao"),
            wards: json!(["s2a-a13-grave-omen-veil"]),
            expected: &["cast"],
        },
        WardCase {
            label: "named_reserved_on_cast_base",
            named: Some("earth-unmoving-gate-shield"),
            base: Some("thuan"),
            wards: json!(["gate-screen"]),
            expected: &["reserved"],
        },
        WardCase {
            label: "named_reflect_on_cast_base",
            named: Some("s2a-a3-counter-thorns-ward"),
            base: Some("thuan"),
            wards: json!(["s2a-a3-counter-thorns-shell"]),
            expected: &["reflect"],
        },
        WardCase {
            label: "string_ward_per_hit_only",
            named: None,
            base: None,
            wards: json!(["metal-bronze-peal"]),
            expected: &["reflect"],
        },
        WardCase {
            label: "string_ward_cast_only",
            named: None,
            base: None,
            wards: json!(["body-mountain-gate-ward"]),
            expected: &["cast"],
        },
    ];

    for (idx, case) in cases.iter().enumerate() {
        let mut db = WorldDb::default();
        let (pid_a, mut fighter) = base_person(1, "Named Ward Tester")?;
        fighter.is_player = true;
        fighter.linh_can = Some(json!({"elements": {"tho": 75.0}}));
        let item_id =
            ItemId::from_raw(300 + idx as u32).ok_or_else(|| "named ward item id".to_owned())?;
        db.upsert_item(
            item_id,
            ItemRecord {
                id: item_id.to_string(),
                owner_id: Some(fighter.id.clone()),
                kind: Some("artifact".to_owned()),
                named: case.named.map(str::to_owned),
                base: case.base.map(str::to_owned),
                wards: Some(case.wards.clone()),
                ..ItemRecord::default()
            },
        );
        fighter.equipped = Some(json!({"ward_gear": item_id.to_string()}));
        db.upsert_person(pid_a, fighter.clone());
        db.upsert_person(pid_b, foe.clone());

        let session = SessionState {
            player_id: fighter.id.clone(),
            ..SessionState::default()
        };
        let pb = run_live_practice_fight(
            format!("f_named_ward_{}", case.label),
            Some(&foe.id),
            5200 + idx as u64,
            &session,
            &db,
            &gd,
        )?;
        let expected_vec: Vec<String> = case.expected.iter().map(|s| (*s).to_owned()).collect();
        assert_eq!(
            pb.side_a.ward_intents.as_deref(),
            Some(expected_vec.as_slice()),
            "case `{}` expected {expected_vec:?}, got {:?}",
            case.label,
            pb.side_a.ward_intents
        );
    }
    Ok(())
}

#[test]
fn observer_dashboard_populates_structured_recent_pulse_entries_and_deserializes_legacy() -> TestRes
{
    let gd = shared_gd()?;
    let mut db = WorldDb::default();
    let sid = SectId::from_raw(7).ok_or_else(|| "sect id 7".to_owned())?;
    let lid = PlaceId::from_raw(12).ok_or_else(|| "place id 12".to_owned())?;
    db.upsert_place(
        lid,
        PlaceRecord {
            id: lid.to_string(),
            name: "Azure Cloud Peak".to_owned(),
            ..PlaceRecord::default()
        },
    );
    db.upsert_sect(
        sid,
        SectRecord {
            id: sid.to_string(),
            name: "Azure Cloud Sect".to_owned(),
            hq_place_id: Some(lid.to_string()),
            ..SectRecord::default()
        },
    );

    let e1 = EventId::from_raw(1).ok_or_else(|| "event id 1".to_owned())?;
    db.upsert_event(
        e1,
        EventRecord {
            id: e1.to_string(),
            year: 1204,
            season: 3,
            event_type: Some("sect_fallen".to_owned()),
            kind: Some("sect_fallen".to_owned()),
            text: "Azure Cloud Sect has fallen.".to_owned(),
            places: vec![Value::String(lid.to_string())],
            data: Some(json!({
                "sect_id": sid.to_string(),
                "hq_place_id": lid.to_string(),
                "sects": [sid.to_string()],
            })),
            ..EventRecord::default()
        },
    );

    let e2 = EventId::from_raw(2).ok_or_else(|| "event id 2".to_owned())?;
    db.upsert_event(
        e2,
        EventRecord {
            id: e2.to_string(),
            year: 1205,
            season: 0,
            event_type: Some("ruin_formed".to_owned()),
            kind: Some("ruin_formed".to_owned()),
            text: "An ancient battlefield settled into lasting ruins at Azure Cloud Peak in 1205."
                .to_owned(),
            places: vec![Value::String(lid.to_string())],
            ..EventRecord::default()
        },
    );

    let watched = OrdMap::new();
    let view = build_observer_dashboard_with_gd(
        &ObserverDashboardParams {
            year: 1205,
            season: 1,
            observer_mode: true,
            sandbox_enabled: false,
            storyteller_preset: "standard",
            locale: "en",
            watched_targets: &watched,
            pinned_replays: &[],
            db: &db,
        },
        None,
        Some(&gd),
    );

    let entries = view
        .recent_pulse_entries
        .as_ref()
        .ok_or_else(|| "recent_pulse_entries must be populated".to_owned())?;
    assert_eq!(entries.len(), 2);
    assert_eq!(view.recent_headlines.len(), 2);
    assert_eq!(entries[0].headline, view.recent_headlines[0]);
    assert_eq!(entries[1].headline, view.recent_headlines[1]);

    // Newest-first ordering: e2 (Y1205 S0 ruin_formed) then e1 (Y1204 S3 sect_fallen).
    assert_eq!(entries[0].event_type, "ruin_formed");
    assert_eq!(entries[0].year, 1205);
    assert_eq!(entries[0].season, 0);
    assert_eq!(entries[0].place_id.as_deref(), Some("l12"));
    assert_eq!(entries[0].sect_id.as_deref(), Some("s7"));

    assert_eq!(entries[1].event_type, "sect_fallen");
    assert_eq!(entries[1].year, 1204);
    assert_eq!(entries[1].season, 3);
    assert_eq!(entries[1].sect_id.as_deref(), Some("s7"));
    assert_eq!(entries[1].place_id.as_deref(), Some("l12"));

    // Legacy JSON omitting `recent_pulse_entries` deserializes cleanly.
    let mut wire = serde_json::to_value(&view).map_err(|e| format!("serialize obs view: {e}"))?;
    if let Some(obj) = wire.as_object_mut() {
        obj.remove("recent_pulse_entries");
    }
    let legacy: ObserverDashboardView =
        serde_json::from_value(wire).map_err(|e| format!("deserialize legacy obs view: {e}"))?;
    assert_eq!(legacy.recent_pulse_entries, None);
    Ok(())
}

#[test]
fn fight_look_prioritizes_named_items_and_suppresses_base_common_ward() -> TestRes {
    let gd = shared_gd()?;
    let (pid_b, foe) = base_person(2, "Sparring Dummy")?;

    // Case 1: Imported save item with `named` carrying a frost ward on `thuan` base (no `wards`,
    // no `template_id`) must resolve `frost_aegis` from `it.named`, NOT `brass_bell` from `thuan`.
    {
        let mut db = WorldDb::default();
        let (pid_a, mut fighter) = base_person(1, "Named Ward Look Tester")?;
        fighter.is_player = true;
        fighter.linh_can = Some(json!({"elements": {"thuy": 80.0}}));
        let item_id = ItemId::from_raw(401).ok_or_else(|| "item id 401".to_owned())?;
        db.upsert_item(
            item_id,
            ItemRecord {
                id: item_id.to_string(),
                owner_id: Some(fighter.id.clone()),
                kind: Some("artifact".to_owned()),
                named: Some("s2a-a1-pear-blossom-frost-veil".to_owned()),
                base: Some("thuan".to_owned()),
                ..ItemRecord::default()
            },
        );
        fighter.equipped = Some(json!({"ward_gear": item_id.to_string()}));
        db.upsert_person(pid_a, fighter.clone());
        db.upsert_person(pid_b, foe.clone());

        let session = SessionState {
            player_id: fighter.id.clone(),
            ..SessionState::default()
        };
        let pb = run_live_practice_fight(
            "f_look_named_ward".to_owned(),
            Some(&foe.id),
            5301,
            &session,
            &db,
            &gd,
        )?;
        assert_eq!(pb.side_a.ward_style_hint.as_deref(), Some("frost_aegis"));
    }

    // Case 2: Named gear item with NO wards (`bt-locust-lid-shield`) on `thuan` base must
    // suppress `bdef.common_ward` and report `ward_style_hint == None`.
    {
        let mut db = WorldDb::default();
        let (pid_a, mut fighter) = base_person(1, "Suppressed Common Ward Tester")?;
        fighter.is_player = true;
        fighter.linh_can = Some(json!({"elements": {"tho": 80.0}}));
        let item_id = ItemId::from_raw(402).ok_or_else(|| "item id 402".to_owned())?;
        db.upsert_item(
            item_id,
            ItemRecord {
                id: item_id.to_string(),
                owner_id: Some(fighter.id.clone()),
                kind: Some("artifact".to_owned()),
                named: Some("bt-locust-lid-shield".to_owned()),
                base: Some("thuan".to_owned()),
                ..ItemRecord::default()
            },
        );
        fighter.equipped = Some(json!({"ward_gear": item_id.to_string()}));
        db.upsert_person(pid_a, fighter.clone());
        db.upsert_person(pid_b, foe.clone());

        let session = SessionState {
            player_id: fighter.id.clone(),
            ..SessionState::default()
        };
        let pb = run_live_practice_fight(
            "f_look_suppress_common_ward".to_owned(),
            Some(&foe.id),
            5302,
            &session,
            &db,
            &gd,
        )?;
        assert_eq!(pb.side_a.ward_style_hint, None);
    }

    // Case 3: Named weapon item (`blade-mirror-trace-sword`) in a v1 array slot (`extra:0`)
    // without `base`/`template_id` must be detected via `it.named` as `weapon_type == Some("sword")`.
    {
        let mut db = WorldDb::default();
        let (pid_a, mut fighter) = base_person(1, "Named Weapon Look Tester")?;
        fighter.is_player = true;
        fighter.linh_can = Some(json!({"elements": {"kim": 80.0}}));
        let item_id = ItemId::from_raw(403).ok_or_else(|| "item id 403".to_owned())?;
        db.upsert_item(
            item_id,
            ItemRecord {
                id: item_id.to_string(),
                owner_id: Some(fighter.id.clone()),
                kind: Some("artifact".to_owned()),
                named: Some("blade-mirror-trace-sword".to_owned()),
                ..ItemRecord::default()
            },
        );
        fighter.equipped = Some(json!([item_id.to_string()]));
        db.upsert_person(pid_a, fighter.clone());
        db.upsert_person(pid_b, foe.clone());

        let session = SessionState {
            player_id: fighter.id.clone(),
            ..SessionState::default()
        };
        let pb = run_live_practice_fight(
            "f_look_named_weapon".to_owned(),
            Some(&foe.id),
            5303,
            &session,
            &db,
            &gd,
        )?;
        assert_eq!(pb.side_a.weapon_type.as_deref(), Some("sword"));
    }

    Ok(())
}
