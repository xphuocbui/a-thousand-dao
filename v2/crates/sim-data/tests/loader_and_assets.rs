use std::io::Read;
use std::path::PathBuf;

use sim_data::{
    AssetSource, FsAssetSource, GameData, L10nOverlayLoader, LoadedSourceKind, Locale,
    MemoryAssetSource, discover_active_stems, load_logical_stem, parse_json_strict,
};

fn assets_data_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data")
}

#[test]
fn loads_all_88_active_jsons_with_exact_counts_and_w_meta() {
    let source = FsAssetSource::new(assets_data_dir(), None);
    let data = GameData::load(&source).expect("load all 88 active JSON files");

    assert_eq!(data.active_file_count(), 88);
    assert_eq!(data.w_meta.map_version, "c0deaf04bb7f894f");
    assert_eq!(data.w_meta.provinces_version, 2);
    assert_eq!(data.w_meta.world_data_version, 1);
    assert_eq!(data.w_meta.world_history_data_version, "8584e066640e215c");

    assert_eq!(data.provinces.len(), 705);
    assert_eq!(data.combat_effects.len(), 6_051);
    assert_eq!(data.dao_do_map.nodes.len(), 8_066);
    assert_eq!(data.dao_do_map.edges.len(), 8_933);
    assert_eq!(data.dao_do_map.baseline, "v5");
    assert_eq!(data.dao_ways.len(), 301);
    assert_eq!(data.dao_total_nodes(), 44_599);
    assert_eq!(data.dao_total_edges(), 60_251);
    assert_eq!(data.combat_arts.len(), 668);
    assert_eq!(data.combat_items.len(), 754);
    assert_eq!(data.combat_bases.len(), 32);
    assert_eq!(data.sects.len(), 50);
    assert_eq!(data.clans.len(), 9);
    assert_eq!(data.regions.len(), 20);
    assert_eq!(data.places.len(), 1_494);
    assert_eq!(data.stories.len(), 342);
    assert_eq!(data.story_events.len(), 1_112);
    assert_eq!(data.realms.len(), 5);
    assert_eq!(data.vfx_archetypes.len(), 28);
    assert_eq!(data.observer_mode.god_mode_op_ids.len(), 25);
    assert_eq!(data.observer_mode.era_boundary_ids.len(), 6);
    assert_eq!(data.observer_mode.preset_ids.len(), 3);
    assert_eq!(data.observer_mode.journal_milestone_ids.len(), 10);
    assert_eq!(data.observer_mode.story_seed_ids.len(), 10);
    assert_eq!(data.cast_ratings.entries.len(), 1_895);
    assert_eq!(data.world_history.people.len(), 2_014);

    // Wave 2 expanded Dao Do + Dao Ways assertions.
    assert_eq!(
        data.dao_do_map
            .nodes
            .iter()
            .filter(|n| n.cluster.is_some())
            .count(),
        7_254
    );
    assert_eq!(
        data.dao_do_map
            .nodes
            .iter()
            .filter(|n| !n.grants.is_empty())
            .count(),
        751
    );
    assert_eq!(
        data.dao_do_map
            .nodes
            .iter()
            .filter(|n| !n.mods.is_empty())
            .count(),
        7_302
    );
    assert_eq!(
        data.dao_do_map
            .nodes
            .iter()
            .filter(|n| n.cap.is_some())
            .count(),
        25
    );
    assert_eq!(
        data.dao_do_map
            .nodes
            .iter()
            .filter(|n| n.effect.is_some())
            .count(),
        70
    );
    assert_eq!(
        data.dao_do_map
            .nodes
            .iter()
            .filter(|n| n.closes.is_some())
            .count(),
        58
    );
    let am_way = data.dao_ways.get_by_key("am").expect("am way");
    assert!(!am_way.mods.is_empty());
    assert!(!am_way.theme_stats.is_empty());
    assert!(!am_way.facets.is_empty());
    assert_eq!(data.dao_constants.dao_node_cost, 2);
    assert_eq!(data.dao_prep_choices.len(), 13);
    assert_eq!(data.dao_do_tree.chaos_gate_purity, 30);
    assert_eq!(data.dao_do_masteries.groups.len(), 19);
    assert!(data.dao_do_masteries.npc_use);
    assert_eq!(data.dao_do_masteries.budget_by_realm, vec![1, 1, 2, 4, 8]);
    assert_eq!(
        data.dao_do_masteries.npc_budget_by_realm,
        vec![0, 0, 1, 2, 3]
    );
    assert_eq!(data.dao_do_side_trees.templates.len(), 10);
    assert_eq!(data.dao_do_side_trees.tech_bindings.len(), 12);

    // Wave 2 combat engine, effects, and library assertions.
    assert_eq!(data.combat_engine.k.len(), 71);
    assert_eq!(data.combat_engine.status.len(), 34);
    assert_eq!(data.combat_engine.prep_choices.len(), 13);
    assert_eq!(data.combat_engine.events.len(), 38);
    assert_eq!(data.combat_engine.mod_keys.len(), 114);
    assert!(data.combat_engine.actions.contains(&"pay_hp".to_owned()));
    let not_run_count = data
        .combat_effects
        .iter()
        .filter(|(_, _, e)| e.not_run)
        .count();
    assert_eq!(not_run_count, 633);
    assert_eq!(
        data.combat_effects
            .iter()
            .filter(|(_, _, e)| e.body_as_l3)
            .count(),
        1
    );
    assert_eq!(
        data.combat_effects
            .iter()
            .filter(|(_, _, e)| !e.lines.is_empty())
            .count(),
        22
    );
    assert_eq!(
        data.combat_effects
            .iter()
            .filter(|(_, _, e)| !e.sheet_from.is_empty())
            .count(),
        2
    );
    assert_eq!(
        data.combat_effects
            .iter()
            .filter(|(_, _, e)| !e.pool_more.is_empty())
            .count(),
        44
    );
    assert_eq!(
        data.combat_effects
            .iter()
            .filter(|(_, _, e)| !e.free_slots.is_empty())
            .count(),
        9
    );
    assert!(!data.combat_library_meta.file_defaults.is_empty());
    assert!(!data.combat_library_meta.build_defaults.is_empty());
    assert!(!data.combat_library_meta.constants.is_empty());
    assert_eq!(data.combat_library_meta.typical.len(), 5);
    assert_eq!(data.combat_library_meta.tech_effects.len(), 34);
    let sample_item = data
        .combat_items
        .get_by_key("blade-edge-hiding-robe")
        .expect("sample combat item");
    assert_eq!(sample_item.modifiers.len(), 4);
    assert_eq!(sample_item.wards.len(), 1);

    // Wave 2 remaining domain registries.
    assert_eq!(data.items_sets.sets.len(), 173);
    assert_eq!(data.items_sets.set_bonus_min_pieces, 2);
    assert_eq!(data.character_stat_labels.labels.len(), 98);
    assert_eq!(data.character_stat_labels.precision_overrides.len(), 64);
    assert_eq!(data.character_elements.cycle.len(), 5);
    assert_eq!(data.character_attributes.bonus_curves.len(), 2);
    assert!(!data.character_edges.sections.is_empty());
    assert!(!data.cultivation_realms_meta.sections.is_empty());
    assert_eq!(data.crafting_diagrams.diagrams.len(), 50);
    assert_eq!(data.crafting_formations.formations.len(), 12);
    assert!(!data.crafting_refining.config.is_empty());
    assert_eq!(data.crafting_talismans.talismans.len(), 12);
    assert!(!data.tribulation_rules.config.is_empty());
    assert_eq!(data.tribulation_bosses.len(), 23);
    assert!(!data.creatures_linh_thu.config.is_empty());
    assert!(!data.creatures_linh_trung.config.is_empty());
    assert_eq!(data.world_map_meta.grid, [540, 360]);
    assert_eq!(data.world_map_meta.great_sect_keys.len(), 7);
    assert_eq!(data.world_map_meta.features.len(), 19);
    assert_eq!(data.places.get_by_key("l1").expect("l1").tile, [147, 95]);
    assert_eq!(data.glossary.len(), 84);
}

#[test]
fn lazy_l10n_overlay_counts_and_zh_cn_beta_fallback() {
    let source = FsAssetSource::new(assets_data_dir(), None);
    let en = L10nOverlayLoader::list_domains(&source, Locale::En).expect("list en");
    let vi = L10nOverlayLoader::list_domains(&source, Locale::Vi).expect("list vi");
    let zh = L10nOverlayLoader::list_domains(&source, Locale::ZhCn).expect("list zh_CN");

    assert_eq!(en.len(), 53);
    assert_eq!(vi.len(), 53);
    assert_eq!(zh.len(), 41);

    // Find a domain present in en but missing in zh_CN to test Beta fallback.
    let missing_in_zh = en
        .iter()
        .find(|d| !zh.contains(d))
        .expect("at least one domain missing in zh_CN");
    let mut loader = L10nOverlayLoader::new();
    let overlay = loader
        .load_domain(&source, Locale::ZhCn, missing_in_zh)
        .expect("zh_CN fallback to en");
    assert_eq!(overlay.requested, Locale::ZhCn);
    assert_eq!(overlay.resolved, Locale::En);
    assert!(overlay.is_fallback());
    assert_eq!(loader.cached_count(), 1);
}

#[test]
fn strict_json_rejects_duplicate_keys_root_and_nested() {
    let root_dup = br#"{"a": 1, "b": 2, "a": 3}"#;
    assert!(parse_json_strict(root_dup, "root_dup").is_err());

    let nested_dup = br#"{"outer": {"x": [1, {"k": true, "k": false}]}}"#;
    assert!(parse_json_strict(nested_dup, "nested_dup").is_err());

    let valid = br#"{"outer": {"x": [1, {"k": true, "j": false}]}}"#;
    assert!(parse_json_strict(valid, "valid").is_ok());
}

#[test]
fn shard_manifest_concat_list_merge_dict_scalar_and_errors() {
    let mut mem = MemoryAssetSource::new();
    mem.insert(
        "demo/_shard_manifest.json",
        br#"{
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "demo",
            "merge": {
                "schema_version": "scalar",
                "items": {"strategy": "concat_list", "unique_key": "id"},
                "lookup": "merge_dict"
            },
            "shards": ["01_a.json", "02_b.json"]
        }"#
        .to_vec(),
    );
    mem.insert("demo/_meta.json", br#"{"schema_version": 1}"#.to_vec());
    mem.insert(
        "demo/01_a.json",
        br#"{"items": [{"id": "x1"}, {"id": "x2"}], "lookup": {"k1": 10}}"#.to_vec(),
    );
    mem.insert(
        "demo/02_b.json",
        br#"{"items": [{"id": "x3"}], "lookup": {"k2": 20}}"#.to_vec(),
    );
    // Ignored folders must never show up in active discovery.
    mem.insert("l10n/en/demo.json", br#"{"ignored": true}"#.to_vec());
    mem.insert("archive/old.json", br#"{"ignored": true}"#.to_vec());
    mem.insert("unrelated/foo.json", br#"{"ignored": true}"#.to_vec());

    let stems = discover_active_stems(&mem).expect("discover");
    assert_eq!(stems, vec!["demo".to_owned()]);

    let (merged, kind, _) = load_logical_stem(&mem, "demo").expect("load merged shards");
    assert_eq!(kind, LoadedSourceKind::Sharded);
    assert_eq!(merged["schema_version"], 1);
    assert_eq!(merged["items"].as_array().expect("items").len(), 3);
    assert_eq!(merged["lookup"]["k1"], 10);
    assert_eq!(merged["lookup"]["k2"], 20);

    // Stray override shard without override manifest does NOT splice into base manifest (RC1A-P2-04).
    mem.insert_override(
        "demo/02_b.json",
        br#"{"items": [{"id": "x9"}], "lookup": {"k9": 99}}"#.to_vec(),
    );
    let (base_isolated, _, _) = load_logical_stem(&mem, "demo").expect("load isolated base");
    assert_eq!(base_isolated["items"][2]["id"], "x3");
    assert_eq!(base_isolated["lookup"]["k2"], 20);

    // Whole-stem sharded override (override manifest + shards) replaces base cleanly.
    mem.insert_override(
        "demo/_shard_manifest.json",
        br#"{
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "demo",
            "merge": {
                "schema_version": "scalar",
                "items": {"strategy": "concat_list", "unique_key": "id"},
                "lookup": "merge_dict"
            },
            "shards": ["01_a.json", "02_b.json"]
        }"#
        .to_vec(),
    );
    mem.insert_override(
        "demo/01_a.json",
        br#"{"items": [{"id": "x1"}, {"id": "x2"}], "lookup": {"k1": 10}}"#.to_vec(),
    );
    let (overridden, _, _) = load_logical_stem(&mem, "demo").expect("load overridden shard");
    assert_eq!(overridden["items"][2]["id"], "x9");
    assert_eq!(overridden["lookup"]["k9"], 99);

    // Dual-existence error when both demo.json and demo/_shard_manifest.json exist.
    mem.insert("demo.json", br#"{"schema_version": 1}"#.to_vec());
    assert!(discover_active_stems(&mem).is_err());
    assert!(load_logical_stem(&mem, "demo").is_err());
}

#[test]
fn shard_manifest_rejects_unique_key_dict_and_scalar_duplicates() {
    // 1. concat_list unique_key duplicate across shards
    let mut dup_list = MemoryAssetSource::new();
    dup_list.insert(
        "pack/_shard_manifest.json",
        br#"{
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "pack",
            "merge": {"rows": {"strategy": "concat_list", "unique_key": "id"}},
            "shards": ["a.json", "b.json"]
        }"#
        .to_vec(),
    );
    dup_list.insert("pack/a.json", br#"{"rows": [{"id": "dup"}]}"#.to_vec());
    dup_list.insert("pack/b.json", br#"{"rows": [{"id": "dup"}]}"#.to_vec());
    assert!(load_logical_stem(&dup_list, "pack").is_err());

    // 2. merge_dict duplicate key across shards
    let mut dup_dict = MemoryAssetSource::new();
    dup_dict.insert(
        "pack/_shard_manifest.json",
        br#"{
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "pack",
            "merge": {"map": "merge_dict"},
            "shards": ["a.json", "b.json"]
        }"#
        .to_vec(),
    );
    dup_dict.insert("pack/a.json", br#"{"map": {"k": 1}}"#.to_vec());
    dup_dict.insert("pack/b.json", br#"{"map": {"k": 2}}"#.to_vec());
    assert!(load_logical_stem(&dup_dict, "pack").is_err());

    // 3. scalar duplicate across _meta.json and shard
    let mut dup_scalar = MemoryAssetSource::new();
    dup_scalar.insert(
        "pack/_shard_manifest.json",
        br#"{
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "pack",
            "merge": {"schema_version": "scalar"},
            "shards": ["a.json"]
        }"#
        .to_vec(),
    );
    dup_scalar.insert("pack/_meta.json", br#"{"schema_version": 1}"#.to_vec());
    dup_scalar.insert("pack/a.json", br#"{"schema_version": 1}"#.to_vec());
    assert!(load_logical_stem(&dup_scalar, "pack").is_err());
}

#[test]
fn fs_asset_source_override_replaces_whole_file() {
    let dir = assets_data_dir();
    let source = FsAssetSource::new(&dir, None);
    let bytes = source
        .read_bytes("provinces.json")
        .expect("read provinces.json");
    let mut file = std::fs::File::open(dir.join("provinces.json")).expect("open");
    let mut direct = Vec::new();
    file.read_to_end(&mut direct).expect("read direct");
    assert_eq!(bytes, direct);
}

#[test]
fn l10n_validates_domain_falls_back_for_vi_and_checks_schema_version() {
    let mut mem = MemoryAssetSource::new();
    mem.insert(
        "l10n/en/sample.json",
        br#"{"schema_version": 1, "k": "hello"}"#.to_vec(),
    );
    mem.insert(
        "l10n/en/bad_ver.json",
        br#"{"schema_version": 0, "k": "bad"}"#.to_vec(),
    );
    let mut loader = L10nOverlayLoader::new();
    let vi = loader
        .load_domain(&mem, Locale::Vi, "sample")
        .expect("vi falls back to en");
    assert_eq!((vi.requested, vi.resolved), (Locale::Vi, Locale::En));
    assert!(vi.is_fallback());
    assert!(loader.load_domain(&mem, Locale::En, "sub/escape").is_err());
    assert!(loader.load_domain(&mem, Locale::En, "..").is_err());
    assert!(loader.load_domain(&mem, Locale::En, "bad_ver").is_err());
}

#[test]
fn shard_strictness_and_override_monolith_to_shard_switch() {
    // 1. Undeclared top-level shard key rejected.
    let mut undecl = MemoryAssetSource::new();
    undecl.insert(
        "s/_shard_manifest.json",
        br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"s","merge":{"rows":"concat_list"},"shards":["a.json"]}"#.to_vec(),
    );
    undecl.insert("s/a.json", br#"{"rows":[],"typo_key":1}"#.to_vec());
    assert!(load_logical_stem(&undecl, "s").is_err());

    // 2. Unknown merge-rule field / unique_key on non-concat_list rejected.
    let mut bad_rule = MemoryAssetSource::new();
    bad_rule.insert(
        "s/_shard_manifest.json",
        br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"s","merge":{"rows":{"strategy":"merge_dict","unique_key":"id"}},"shards":["a.json"]}"#.to_vec(),
    );
    bad_rule.insert("s/a.json", br#"{"rows":{}}"#.to_vec());
    assert!(load_logical_stem(&bad_rule, "s").is_err());

    // 3. Empty string unique_key rejected.
    let mut empty_uk = MemoryAssetSource::new();
    empty_uk.insert(
        "s/_shard_manifest.json",
        br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"s","merge":{"rows":{"strategy":"concat_list","unique_key":"id"}},"shards":["a.json"]}"#.to_vec(),
    );
    empty_uk.insert("s/a.json", br#"{"rows":[{"id":""}]}"#.to_vec());
    assert!(load_logical_stem(&empty_uk, "s").is_err());

    // 4. Override switching monolith -> sharded succeeds without false dual-existence.
    let mut switched = MemoryAssetSource::new();
    switched.insert("demo.json", br#"{"schema_version":1,"n":1}"#.to_vec());
    switched.insert_override(
        "demo/_shard_manifest.json",
        br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"demo","merge":{"rows":"concat_list"},"shards":["a.json"]}"#.to_vec(),
    );
    switched.insert_override("demo/a.json", br#"{"rows":[1,2]}"#.to_vec());
    assert_eq!(
        discover_active_stems(&switched).expect("discover"),
        vec!["demo"]
    );
    let (val, kind, _) = load_logical_stem(&switched, "demo").expect("load switched");
    assert_eq!(kind, LoadedSourceKind::Sharded);
    assert_eq!(val["rows"].as_array().expect("rows").len(), 2);
}
