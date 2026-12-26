//! What a data bundle must contain, and the authored shapes the typed structs must keep.

use std::path::PathBuf;

use sim_core::SimResult;
use sim_data::defs_story::EventTemplateDef;
use sim_data::records_entities::BtFateRecord;
use sim_data::{
    AssetSource, FsAssetSource, GameData, Interner, MemoryAssetSource, REQUIRED_STEMS,
    discover_active_stems, load_logical_stem, validate_logical_path,
};

/// Active stems that gameplay never reads.
const UNREAD_STEMS: [&str; 3] = ["combat_rating_workers", "events_prompts", "services_llm"];

fn real_source() -> FsAssetSource {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    FsAssetSource::new(dir, None)
}

/// The full real bundle in memory, minus `skip`.
fn bundle_without(skip: &str) -> SimResult<MemoryAssetSource> {
    let real = real_source();
    let mut mem = MemoryAssetSource::new();
    for stem in REQUIRED_STEMS.iter().filter(|s| **s != skip) {
        let (value, _, _) = load_logical_stem(&real, stem)?;
        mem.insert(format!("{stem}.json"), value.to_string().into_bytes());
    }
    Ok(mem)
}

/// The load error text, or `""` when the bundle loads.
fn load_error(source: &dyn AssetSource) -> String {
    GameData::load(source)
        .err()
        .map(|e| e.to_string())
        .unwrap_or_default()
}

#[test]
fn required_stems_are_every_active_stem_gameplay_reads() {
    let mut expected = discover_active_stems(&real_source()).expect("stems");
    expected.retain(|s| !UNREAD_STEMS.contains(&s.as_str()));
    assert_eq!(REQUIRED_STEMS, expected.as_slice());
}

#[test]
fn incomplete_bundle_is_rejected_and_names_the_missing_file() {
    let err = load_error(&bundle_without("world_history").expect("bundle"));
    assert!(
        err.ends_with("missing required data files: world_history"),
        "{err}"
    );

    let err = load_error(&MemoryAssetSource::new());
    assert!(err.contains("audio_config") && err.contains("world_scripted_events"));
}

#[test]
fn bad_roots_and_versions_are_rejected() {
    for (stem, json, needle) in [
        ("economy", "[1]", "object at its root"),
        ("economy", "{}", "schema_version"),
        ("economy", r#"{"schema_version": 0}"#, "schema_version"),
        ("economy", r#"{"schema_version": "1"}"#, "schema_version"),
        ("economy", r#"{"schema_version": 1.5}"#, "schema_version"),
        (
            "provinces",
            r#"{"schema_version": 1, "provinces_version": 0}"#,
            "provinces_version",
        ),
        (
            "world_history",
            r#"{"schema_version": 1, "world_data_version": 0}"#,
            "world_data_version",
        ),
    ] {
        let mut mem = MemoryAssetSource::new();
        mem.insert(format!("{stem}.json"), json.as_bytes().to_vec());
        let err = load_error(&mem);
        assert!(err.contains(stem) && err.contains(needle), "{json}: {err}");
    }
}

#[test]
fn authored_story_shapes_survive_typing() {
    let data = GameData::load(&real_source()).expect("load");

    // Live `world_scripted_events.json` holds 256 events; 25 author `fallback_actor` as a list.
    assert_eq!(data.scripted_events.len(), 256);
    let mut with_fallback = 0_usize;
    for (_, _, ev) in data.scripted_events.iter() {
        if ev.fallback_actors.is_empty() {
            assert!(ev.fallback_actor.is_empty());
        } else {
            with_fallback += 1;
            assert_eq!(ev.fallback_actor, ev.fallback_actors[0]);
        }
    }
    assert_eq!(with_fallback, 25);

    let absent = |templates: &Interner<EventTemplateDef>| {
        let missing = templates.iter().filter(|(_, id, t)| {
            assert_eq!(
                t.cooldown_seasons,
                t.cooldown_seasons_opt.unwrap_or(0),
                "{id}"
            );
            t.cooldown_seasons_opt.is_none()
        });
        missing.count()
    };
    assert_eq!(absent(&data.events_hooks.templates), 147);
    assert_eq!(absent(&data.events_templates.templates), 52);
    assert_eq!(absent(&data.events_cultivation.templates), 1);

    let coin = data
        .named_items
        .get_by_key("metal-heaven-minted-coin")
        .expect("coin");
    assert_eq!(coin.npc_allowed, Some(false));
    let flagged = data
        .named_items
        .iter()
        .filter(|(_, _, i)| i.npc_allowed.is_some());
    assert_eq!(flagged.count(), 1);
}

#[test]
fn every_way_node_has_a_label_and_a_decoded_kind() {
    let data = GameData::load(&real_source()).expect("load");
    let mut counts = [0_usize; 5];
    for (_, id, way) in data.dao_ways.iter() {
        for n in &way.nodes {
            assert!(!n.label.is_empty(), "{id}:{}", n.local_id);
            let (slot, name) = match n.kind.as_str() {
                "S" => (0, "start"),
                "R" => (1, "road"),
                "s" => (2, "small"),
                "N" => (3, "notable"),
                "K" => (4, "capstone"),
                other => panic!("unknown kind {other}"),
            };
            counts[slot] += 1;
            assert_eq!(n.kind_name, name);
            if slot == 1 {
                assert_eq!(n.label, way.road_name);
            }
            if slot == 2 {
                let facet = usize::from(n.facet.expect("small node facet"));
                assert_eq!(n.label, way.facets[facet].small_name);
            }
        }
    }
    assert_eq!(counts, [301, 3_010, 31_304, 9_030, 954]);
}

#[test]
fn drive_prefixes_and_streams_cannot_leave_the_asset_root() {
    for path in [
        "C:/Windows/win.ini",
        "C:\\Windows\\win.ini",
        "C:foo.json",
        "dao.json:stream",
        "a/C:/b.json",
        "../x.json",
        "/x.json",
    ] {
        assert!(validate_logical_path(path).is_err(), "{path}");
        assert!(!real_source().exists(path), "{path}");
        assert!(real_source().read_bytes(path).is_err(), "{path}");
    }
    assert!(validate_logical_path("l10n/en/dao.json").is_ok());
}

#[test]
fn shard_manifest_rejects_bad_unique_keys_and_reserved_shards() {
    for (rule, shard, needle) in [
        (r#""unique_key": 123"#, "a.json", "unique_key"),
        (r#""unique_key": null"#, "a.json", "unique_key"),
        (r#""unique_key": """#, "a.json", "unique_key"),
        (r#""unique_key": "id""#, "_meta.json", "reserved"),
        (r#""unique_key": "id""#, "_shard_manifest.json", "reserved"),
        (r#""unique_key": "id""#, "sub/_META.JSON", "reserved"),
        (
            r#""unique_key": "id""#,
            r#"sub\\_shard_manifest.json"#,
            "reserved",
        ),
    ] {
        let manifest = format!(
            r#"{{"schema_version": 1, "format": "shard_manifest_v1", "stem": "demo",
                "merge": {{"rows": {{"strategy": "concat_list", {rule}}}}}, "shards": ["{shard}"]}}"#
        );
        let mut mem = MemoryAssetSource::new();
        mem.insert("demo/_shard_manifest.json", manifest.into_bytes());
        mem.insert("demo/a.json", br#"{"rows": [{"id": 1}]}"#.to_vec());
        let err = load_logical_stem(&mem, "demo").expect_err(needle);
        assert!(err.to_string().contains(needle), "{err}");
    }
}

#[test]
fn authored_breakthrough_fate_round_trips_and_stays_absent_by_default() {
    let json = r#"{"realm":3,"ok":true,"authored":true}"#;
    let fate: BtFateRecord = serde_json::from_str(json).expect("parse");
    assert_eq!(fate.authored, Some(true));
    assert_eq!(serde_json::to_string(&fate).expect("write"), json);

    let old = r#"{"realm":3,"ok":true}"#;
    let fate: BtFateRecord = serde_json::from_str(old).expect("parse");
    assert_eq!(fate.authored, None);
    assert_eq!(serde_json::to_string(&fate).expect("write"), old);
}

#[test]
fn wild_provinces_place_lore_flags_and_combat_art_tag_groups_survive_typing() {
    let data = GameData::load(&real_source()).expect("load");

    let provs: Vec<_> = data.provinces.iter().map(|(_, _, p)| p).collect();
    assert_eq!(provs.len(), 705);
    assert_eq!(
        provs.iter().filter(|p| p.seat_kind_opt.is_none()).count(),
        233
    );
    assert_eq!(
        provs
            .iter()
            .filter(|p| p.stats.access_opt.is_none())
            .count(),
        233
    );
    assert_eq!(
        provs
            .iter()
            .filter(|p| p.stats.infrastructure_opt.is_none())
            .count(),
        233
    );
    assert_eq!(
        provs
            .iter()
            .filter(|p| p.stats.main_good_opt.is_none())
            .count(),
        53
    );

    assert_eq!(data.place_lore.len(), 1_494);
    assert_eq!(data.place_lore.values().filter(|p| p.is_new).count(), 1_240);

    let sword = data
        .combat_items
        .get_by_key("blade-mirror-trace-sword")
        .expect("sword");
    assert_eq!(
        sword.art_tags_groups,
        vec![vec!["kim", "sword", "artifact", "quick"]]
    );
    let needle = data
        .combat_items
        .get_by_key("dm-ink-needle")
        .expect("needle");
    assert_eq!(needle.art_tags_groups.len(), 2);
}

#[test]
fn mismatched_cast_ratings_digest_is_rejected() {
    let real = real_source();
    let cases = [
        (
            "schema_version",
            serde_json::json!(2),
            "cast_ratings.schema_version",
        ),
        (
            "world_history_version",
            serde_json::json!("deadbeef00000000"),
            "cast_ratings.world_history_version",
        ),
        (
            "world_history_version",
            serde_json::json!(""),
            "cast_ratings.world_history_version",
        ),
        (
            "world_data_version",
            serde_json::json!(999),
            "cast_ratings.world_data_version",
        ),
        (
            "data_version",
            serde_json::json!("bad0000000000000"),
            "cast_ratings.data_version",
        ),
        (
            "asset_digest",
            serde_json::json!(""),
            "cast_ratings.asset_digest",
        ),
        (
            "asset_digest",
            serde_json::json!("not-hex"),
            "cast_ratings.asset_digest",
        ),
        ("count", serde_json::json!(999), "cast_ratings.count"),
    ];
    for (field, bad_val, needle) in cases {
        let mut mem = MemoryAssetSource::new();
        for stem in REQUIRED_STEMS {
            let (mut value, _, _) = load_logical_stem(&real, stem).expect("stem");
            if *stem == "cast_ratings" {
                value[field] = bad_val.clone();
            }
            mem.insert(format!("{stem}.json"), value.to_string().into_bytes());
        }
        let err = load_error(&mem);
        assert!(err.contains(needle), "{field}={bad_val}: {err}");
    }
}

#[test]
fn story_weights_status_nulls_traits_metadata_and_effect_verbs_contracts() {
    let data = GameData::load(&real_source()).expect("load");

    // RC01-P1-04: omitted story_events weight defaults to 1.0 (zero events disabled).
    assert_eq!(
        data.story_events
            .get_by_key("st_a7e_01_1")
            .expect("st_a7e_01_1")
            .weight,
        1.0
    );
    assert_eq!(
        data.story_events
            .iter()
            .filter(|(_, _, e)| e.weight == 0.0)
            .count(),
        0
    );

    // RC01-P1-05: CombatStatusDef preserves JSON nulls for dur and cap.
    let corpse_rot = data.combat_engine.status.get("corpse_rot").expect("rot");
    assert_eq!((corpse_rot.dur, corpse_rot.cap), (None, Some(1)));
    assert!(
        data.combat_engine
            .status
            .get("stagnation")
            .expect("stagnation")
            .cap
            .is_none()
    );
    assert!(
        data.combat_engine
            .status
            .get("drunk")
            .expect("drunk")
            .cap
            .is_none()
    );

    // RC01-P1-08: TraitDef preserves omitted weight as None (37 personality Some, 114 None).
    let (some_p, none_other) = data
        .traits
        .iter()
        .fold((0_usize, 0_usize), |acc, (_, _, t)| {
            if t.category == "personality" {
                assert!(t.weight.is_some(), "personality:{}", t.id);
                (acc.0 + 1, acc.1)
            } else {
                assert!(t.weight.is_none(), "{}:{}", t.category, t.id);
                (acc.0, acc.1 + 1)
            }
        });
    assert_eq!((some_p, none_other), (37, 114));

    // RC01-P2-10: _doc and schema_version stripped from domain maps.
    assert!(data.character_stat_labels.extras.is_empty());
    assert!(!data.character_attributes.sections.contains_key("_doc"));
    assert!(
        !data
            .character_attributes
            .sections
            .contains_key("schema_version")
    );

    // Every combat_effects verb is in combat_engine.actions, except "cull" which v1 explicitly
    // special-cases outside ACTIONS in effect_compiler.gd:289 (RC501-FP-03).
    for (_, eff_key, eff) in data.combat_effects.iter() {
        for rec in &eff.records {
            for act in &rec.actions {
                assert!(
                    act.verb == "cull" || data.combat_engine.actions.contains(&act.verb),
                    "unknown verb '{}' in effect '{eff_key}'",
                    act.verb
                );
            }
        }
    }
}

#[test]
fn omitted_story_defaults_and_allow_dead_other_are_preserved() {
    let real = real_source();
    let mut mem = MemoryAssetSource::new();
    for stem in REQUIRED_STEMS {
        let (mut value, _, _) = load_logical_stem(&real, stem).expect("stem");
        if *stem == "events_stories" {
            let story = value["stories"][0].as_object_mut().expect("story obj");
            story.remove("budget_mult");
            story.remove("items_max");
        }
        if *stem == "events_templates" {
            let tpl = value["templates"][0].as_object_mut().expect("tpl obj");
            tpl.insert("allow_dead_other".to_owned(), serde_json::json!(true));
        }
        mem.insert(format!("{stem}.json"), value.to_string().into_bytes());
    }
    let data = GameData::load(&mem).expect("load modified bundle");
    let (_, _, first_story) = data.stories.iter().next().expect("first story");
    assert_eq!((first_story.budget_mult, first_story.items_max), (1.5, 2));
    let (_, _, first_tpl) = data.events_templates.templates.iter().next().expect("tpl");
    assert_eq!(
        first_tpl.extra_requires.get("allow_dead_other"),
        Some(&sim_data::DataVal::Bool(true))
    );
}
