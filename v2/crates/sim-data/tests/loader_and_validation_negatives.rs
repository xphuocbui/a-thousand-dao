//! Negative and regression tests for `sim-data` loader hardening, sharding, defaults,
//! and cross-field validation (`RC501-P1-02`, `P1-03`, `P2-03..P2-07`, `P3-05..P3-11`).

use std::io::Write;
use std::path::{Path, PathBuf};

use serde_json::{Value, json};
use sim_data::{
    AssetSource, FsAssetSource, GameData, MemoryAssetSource, REQUIRED_STEMS, discover_active_stems,
    load_logical_stem,
};

fn real_source() -> FsAssetSource {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    FsAssetSource::new(manifest_dir.join("../../../assets/data"), None)
}

fn clone_real_bundle() -> Result<MemoryAssetSource, String> {
    let real = real_source();
    let mut mem = MemoryAssetSource::new();
    for stem in REQUIRED_STEMS {
        let (value, _, _) = load_logical_stem(&real, stem).map_err(|e| format!("{stem}: {e}"))?;
        mem.insert(format!("{stem}.json"), value.to_string().into_bytes());
    }
    Ok(mem)
}

fn clone_real_with_edit(
    stem_to_edit: &str,
    edit: impl FnOnce(&mut Value),
) -> Result<MemoryAssetSource, String> {
    let real = real_source();
    let mut mem = MemoryAssetSource::new();
    let mut edit = Some(edit);
    for stem in REQUIRED_STEMS {
        let (mut value, _, _) =
            load_logical_stem(&real, stem).map_err(|e| format!("{stem}: {e}"))?;
        if *stem == stem_to_edit
            && let Some(f) = edit.take()
        {
            f(&mut value);
        }
        mem.insert(format!("{stem}.json"), value.to_string().into_bytes());
    }
    Ok(mem)
}

fn write_file(path: &Path, content: &str) -> Result<(), String> {
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent).map_err(|e| format!("create parent dir: {e}"))?;
    }
    let mut f = std::fs::File::create(path).map_err(|e| format!("create file: {e}"))?;
    f.write_all(content.as_bytes())
        .map_err(|e| format!("write file: {e}"))
}

struct TempDirGuard(PathBuf);

impl TempDirGuard {
    fn new(tag: &str) -> Result<Self, String> {
        let dir = std::env::temp_dir().join(format!("sim_data_neg_{tag}_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).map_err(|e| format!("create temp dir: {e}"))?;
        Ok(Self(dir))
    }
}

impl Drop for TempDirGuard {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

#[test]
fn trait_bare_id_alias_and_templates_released_guard_and_metadata_fields() {
    let mem = clone_real_bundle().expect("clone real bundle");
    let mut gd = GameData::load(&mem).expect("load real bundle");

    let by_full = gd
        .traits
        .get_by_key("personality:brave")
        .expect("qualified trait");
    let by_bare = gd.traits.get_by_key("brave").expect("bare trait alias");
    assert_eq!(by_full, by_bare);

    assert!(!gd.cast_ratings.data_version.is_empty());
    assert_eq!(
        gd.cast_ratings.data_version,
        gd.w_meta.cast_ratings_data_version
    );
    assert_eq!(
        gd.items_artifacts.base_slots_order,
        vec!["weapon", "armour", "ring", "necklace"]
    );
    assert!(
        gd.world_history
            .legendary_items
            .iter()
            .any(|(_, _, it)| it.made_by_opt.is_none() && it.made_by.is_empty())
    );

    assert!(!gd.templates_released);
    gd.release_template_library_duplicates();
    assert!(gd.templates_released);
}

#[test]
fn cast_ratings_rejects_u32_overflow_sum() {
    let mem = clone_real_with_edit("cast_ratings", |v| {
        v["cast_count"] = json!(u32::MAX);
        v["beast_count"] = json!(1);
    })
    .expect("clone cast_ratings");
    assert!(GameData::load(&mem).is_err());
}

#[test]
fn social_and_ages_reject_inverted_ranges_non_maps_and_oob_modifiers() {
    let bad_bounds = clone_real_with_edit("npc_agency", |v| {
        v["tier_cadence_bounds"] = json!("not-a-map");
    })
    .expect("clone npc_agency");
    assert!(GameData::load(&bad_bounds).is_err());

    let bad_cadence_type = clone_real_with_edit("npc_agency", |v| {
        v["tier_cadence"] = json!([1, 2, 3]);
    })
    .expect("clone npc_agency");
    assert!(GameData::load(&bad_cadence_type).is_err());

    let oob_cadence = clone_real_with_edit("npc_agency", |v| {
        v["tier_cadence"]["1"] = json!(9);
    })
    .expect("clone npc_agency");
    assert!(GameData::load(&oob_cadence).is_err());

    let inverted_adv = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["config"]["advance_floor"] = json!(0.40);
        v["config"]["advance_cap"] = json!(0.20);
    })
    .expect("clone npc_emergent_arcs");
    assert!(GameData::load(&inverted_adv).is_err());

    let bad_mort_type = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["config"]["mortality"] = json!(null);
    })
    .expect("clone npc_emergent_arcs");
    assert!(GameData::load(&bad_mort_type).is_err());

    let inverted_fatal = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["config"]["mortality"]["fatal_floor"] = json!(0.18);
        v["config"]["mortality"]["fatal_cap"] = json!(0.10);
    })
    .expect("clone npc_emergent_arcs");
    assert!(GameData::load(&inverted_fatal).is_err());

    let bad_pw_type = clone_real_with_edit("dynamic_ages", |v| {
        v["power_weights"] = json!([]);
    })
    .expect("clone dynamic_ages");
    assert!(GameData::load(&bad_pw_type).is_err());

    let oob_arch_mod = clone_real_with_edit("dynamic_ages", |v| {
        v["archetypes"][0]["modifiers"]["war_mult"] = json!(1.99);
    })
    .expect("clone dynamic_ages");
    assert!(GameData::load(&oob_arch_mod).is_err());
}

#[test]
fn override_sharded_stem_does_not_inherit_base_meta() {
    let mut mem = MemoryAssetSource::new();
    let manifest = json!({
        "schema_version": 1,
        "format": "shard_manifest_v1",
        "stem": "sample",
        "merge": { "entries": "concat_list", "note": "scalar" },
        "shards": ["p1.json"]
    });
    mem.insert(
        "sample/_shard_manifest.json",
        manifest.to_string().into_bytes(),
    );
    mem.insert(
        "sample/_meta.json",
        json!({ "schema_version": 1, "note": "base-meta" })
            .to_string()
            .into_bytes(),
    );
    mem.insert(
        "sample/p1.json",
        json!({ "entries": [1] }).to_string().into_bytes(),
    );

    // Override replaces manifest + shard without _meta.json -> must NOT inherit base note.
    mem.insert_override(
        "sample/_shard_manifest.json",
        manifest.to_string().into_bytes(),
    );
    mem.insert_override(
        "sample/p1.json",
        json!({ "entries": [2] }).to_string().into_bytes(),
    );

    let (merged, _, _) = load_logical_stem(&mem, "sample").expect("load overridden shard");
    assert!(merged.get("note").is_none());
    assert_eq!(merged["entries"], json!([2]));
}

#[test]
fn shard_meta_undeclared_key_doc_overwrite_and_conflicting_merge_rules() {
    let mut undeclared_meta = MemoryAssetSource::new();
    undeclared_meta.insert(
        "s/_shard_manifest.json",
        json!({
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "s",
            "merge": { "items": "concat_list" },
            "shards": ["a.json"]
        })
        .to_string()
        .into_bytes(),
    );
    undeclared_meta.insert(
        "s/_meta.json",
        json!({ "schema_version": 1, "stray_key": 1 })
            .to_string()
            .into_bytes(),
    );
    undeclared_meta.insert("s/a.json", json!({ "items": [] }).to_string().into_bytes());
    assert!(load_logical_stem(&undeclared_meta, "s").is_err());

    let mut multi_doc = MemoryAssetSource::new();
    multi_doc.insert(
        "s/_shard_manifest.json",
        json!({
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "s",
            "merge": { "items": "concat_list" },
            "shards": ["a.json", "b.json"]
        })
        .to_string()
        .into_bytes(),
    );
    multi_doc.insert(
        "s/a.json",
        json!({ "_doc": "first", "items": [1] })
            .to_string()
            .into_bytes(),
    );
    multi_doc.insert(
        "s/b.json",
        json!({ "_doc": "second", "items": [2] })
            .to_string()
            .into_bytes(),
    );
    let (merged, _, _) = load_logical_stem(&multi_doc, "s").expect("multi-shard _doc allowed");
    assert_eq!(merged["items"], json!([1, 2]));

    let mut conflict_rule = MemoryAssetSource::new();
    conflict_rule.insert(
        "s/_shard_manifest.json",
        json!({
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "s",
            "merge": { "items": { "strategy": "concat_list", "kind": "merge_dict" } },
            "shards": ["a.json"]
        })
        .to_string()
        .into_bytes(),
    );
    conflict_rule.insert("s/a.json", json!({ "items": [] }).to_string().into_bytes());
    assert!(load_logical_stem(&conflict_rule, "s").is_err());
}

#[test]
fn omitted_positive_weights_and_set_bonus_min_pieces_use_v1_defaults() {
    let real = real_source();
    let mut mem = MemoryAssetSource::new();
    for stem in REQUIRED_STEMS {
        let (mut value, _, _) = load_logical_stem(&real, stem).expect("load real stem");
        match *stem {
            "quest_templates" => {
                value["templates"][0]
                    .as_object_mut()
                    .expect("obj")
                    .remove("weight");
            }
            "npc_emergent_arcs" => {
                value["families"][0]
                    .as_object_mut()
                    .expect("obj")
                    .remove("base_weight");
            }
            "items_sets" => {
                value["constants"] = json!({});
            }
            "tribulation_bosses" => {
                value["bosses"][0]
                    .as_object_mut()
                    .expect("obj")
                    .remove("weight");
            }
            "cast_life_events" => {
                value["scenarios"][0]["outcomes"][0]
                    .as_object_mut()
                    .expect("obj")
                    .remove("weight");
            }
            _ => {}
        }
        mem.insert(format!("{stem}.json"), value.to_string().into_bytes());
    }
    let gd = GameData::load(&mem).expect("load with omitted positive defaults");
    assert_eq!(gd.quest_templates.iter().next().expect("q").2.weight, 1.0);
    assert_eq!(
        gd.npc_emergent_arcs
            .families
            .iter()
            .next()
            .expect("f")
            .2
            .base_weight,
        1.0
    );
    assert_eq!(gd.items_sets.set_bonus_min_pieces, 2);
    assert_eq!(
        gd.tribulation_bosses.iter().next().expect("b").2.weight,
        1.0
    );
    assert_eq!(
        gd.cast_life_events
            .scenarios
            .iter()
            .next()
            .expect("s")
            .2
            .outcomes[0]
            .weight,
        1.0
    );
}

#[test]
fn fs_source_rejects_missing_base_dir_and_base_dual_existence() {
    let missing = FsAssetSource::new(
        std::env::temp_dir().join(format!("does_not_exist_{}", std::process::id())),
        None,
    );
    assert!(discover_active_stems(&missing).is_err());

    let tmp = TempDirGuard::new("dual").expect("temp dir");
    let base = tmp.0.join("base");
    let ov = tmp.0.join("ov");
    write_file(&base.join("foo.json"), r#"{"schema_version":1}"#).expect("write foo");
    write_file(
        &base.join("foo/_shard_manifest.json"),
        r#"{"schema_version":1,"format":"shard_manifest_v1","stem":"foo","merge":{},"shards":["a.json"]}"#,
    )
    .expect("write manifest");
    write_file(&ov.join("foo.json"), r#"{"schema_version":1}"#).expect("write ov foo");
    let src = FsAssetSource::new(&base, Some(ov));
    assert!(src.resolve_stem_kind("foo").is_err());
}

#[cfg(unix)]
#[test]
fn fs_source_rejects_escaping_override_symlink() {
    let tmp = TempDirGuard::new("symlink").expect("temp dir");
    let base = tmp.0.join("base");
    let ov = tmp.0.join("ov");
    let outside = tmp.0.join("secret.json");
    write_file(&base.join("foo.json"), r#"{"schema_version":1}"#).expect("write foo");
    write_file(&outside, r#"{"schema_version":1}"#).expect("write outside");
    std::fs::create_dir_all(&ov).expect("create ov");
    std::os::unix::fs::symlink(&outside, ov.join("foo.json")).expect("symlink");

    let src = FsAssetSource::new(&base, Some(ov));
    assert!(src.read_bytes("foo.json").is_err());
}

#[test]
fn dao_do_map_and_packs_reject_malformed_or_dangling_entries() {
    let dup_node = clone_real_with_edit("dao_do_map", |v| {
        let first_id = v["nodes"][0]["id"].clone();
        v["nodes"][1]["id"] = first_id;
    })
    .expect("clone dao_do_map");
    assert!(GameData::load(&dup_node).is_err());

    let dangling_edge = clone_real_with_edit("dao_do_map", |v| {
        v["edges"]
            .as_array_mut()
            .expect("arr")
            .push(json!([0, 999_999]));
    })
    .expect("clone dao_do_map");
    assert!(GameData::load(&dangling_edge).is_err());

    let bad_nodes_pack = clone_real_with_edit("dao", |v| {
        v["ways"][0]["nodes_pack"] = json!("not_a_float,1.0,S");
    })
    .expect("clone dao");
    assert!(GameData::load(&bad_nodes_pack).is_err());

    let bad_edges_pack = clone_real_with_edit("dao", |v| {
        v["ways"][0]["edges_pack"] = json!("abc;");
    })
    .expect("clone dao");
    assert!(GameData::load(&bad_edges_pack).is_err());
}

#[test]
fn story_budget_mult_and_items_max_reject_invalid_values() {
    let zero_bm = clone_real_with_edit("events_stories", |v| {
        v["stories"][0]["budget_mult"] = json!(0.0);
    })
    .expect("clone events_stories");
    assert!(GameData::load(&zero_bm).is_err());

    let neg_im = clone_real_with_edit("events_stories", |v| {
        v["stories"][0]["items_max"] = json!(-1);
    })
    .expect("clone events_stories");
    assert!(GameData::load(&neg_im).is_err());

    let frac_im = clone_real_with_edit("events_stories", |v| {
        v["stories"][0]["items_max"] = json!(1.5);
    })
    .expect("clone events_stories");
    assert!(GameData::load(&frac_im).is_err());
}

#[test]
fn events_template_array_text_selects_first_variant_and_preserves_all() {
    let mem = clone_real_bundle().expect("clone real bundle");
    let gd = GameData::load(&mem).expect("load real bundle");
    let tpl = gd
        .events_templates
        .templates
        .get_by_key("co_duyen_chi_diem")
        .expect("co_duyen_chi_diem");
    assert_eq!(tpl.text_lines.len(), 3);
    assert_eq!(tpl.text, tpl.text_lines[0]);
    assert!(!tpl.text.contains('\n'));
}

#[test]
fn override_sharded_stem_rejects_missing_override_shard_without_base_fallback() {
    use sim_core::SimError;

    let manifest = json!({
        "schema_version": 1,
        "format": "shard_manifest_v1",
        "stem": "s",
        "merge": { "entries": "concat_list" },
        "shards": ["p0.json"]
    });

    // Override provides _shard_manifest.json WITHOUT override s/p0.json -> must NOT leak base p0.json.
    let mut mem = MemoryAssetSource::new();
    mem.insert("s/_shard_manifest.json", manifest.to_string().into_bytes());
    mem.insert(
        "s/p0.json",
        json!({ "entries": ["base"] }).to_string().into_bytes(),
    );
    mem.insert_override("s/_shard_manifest.json", manifest.to_string().into_bytes());

    let err = load_logical_stem(&mem, "s").expect_err("missing override shard must fail");
    assert!(matches!(err, SimError::NotFound { .. }), "got {err:?}");

    // Stray override shard WITHOUT override manifest must NOT splice into base manifest (RC1A-P2-04).
    let mut single_shard = MemoryAssetSource::new();
    let two_shard_manifest = json!({
        "schema_version": 1,
        "format": "shard_manifest_v1",
        "stem": "s",
        "merge": { "entries": "concat_list" },
        "shards": ["p0.json", "p1.json"]
    });
    single_shard.insert(
        "s/_shard_manifest.json",
        two_shard_manifest.to_string().into_bytes(),
    );
    single_shard.insert(
        "s/p0.json",
        json!({ "entries": ["base0"] }).to_string().into_bytes(),
    );
    single_shard.insert(
        "s/p1.json",
        json!({ "entries": ["base1"] }).to_string().into_bytes(),
    );
    single_shard.insert_override(
        "s/p1.json",
        json!({ "entries": ["ov1"] }).to_string().into_bytes(),
    );
    let (merged, _, _) =
        load_logical_stem(&single_shard, "s").expect("base manifest ignores stray override shard");
    assert_eq!(merged["entries"], json!(["base0", "base1"]));
}

#[cfg(any(unix, windows))]
#[test]
fn fs_source_rejects_escaping_l10n_and_shard_meta_symlinks() {
    use sim_core::SimError;
    use sim_data::{L10nOverlayLoader, Locale};

    let tmp = TempDirGuard::new("escaping_l10n_meta").expect("temp dir");
    let base = tmp.0.join("base");
    let ov = tmp.0.join("ov");
    let outside_dir = tmp.0.join("outside");
    let outside_l10n = outside_dir.join("ui_terms.json");
    let outside_meta = outside_dir.join("_meta.json");

    write_file(
        &base.join("l10n/en/ui_terms.json"),
        r#"{"schema_version":1,"ok":"en"}"#,
    )
    .expect("base en");
    write_file(&outside_l10n, r#"{"schema_version":1,"ok":"escaped"}"#).expect("outside l10n");
    write_file(&outside_meta, r#"{"schema_version":1,"note":"escaped"}"#).expect("outside meta");
    write_file(
        &ov.join("sample/_shard_manifest.json"),
        r#"{"schema_version":1,"format":"shard_manifest_v1","stem":"sample","merge":{"entries":"concat_list","note":"scalar"},"shards":["p0.json"]}"#,
    )
    .expect("ov manifest");
    write_file(&ov.join("sample/p0.json"), r#"{"entries":[1]}"#).expect("ov p0");

    let mut tested_file_symlinks = false;
    #[cfg(unix)]
    {
        std::fs::create_dir_all(ov.join("l10n/vi")).expect("mkdir l10n/vi");
        std::os::unix::fs::symlink(&outside_l10n, ov.join("l10n/vi/ui_terms.json"))
            .expect("l10n symlink");
        std::os::unix::fs::symlink(&outside_meta, ov.join("sample/_meta.json"))
            .expect("meta symlink");
        tested_file_symlinks = true;
    }

    #[cfg(windows)]
    {
        std::fs::create_dir_all(ov.join("l10n/vi")).expect("mkdir l10n/vi");
        if std::os::windows::fs::symlink_file(&outside_l10n, ov.join("l10n/vi/ui_terms.json"))
            .is_ok()
            && std::os::windows::fs::symlink_file(&outside_meta, ov.join("sample/_meta.json"))
                .is_ok()
        {
            tested_file_symlinks = true;
        }
    }

    if tested_file_symlinks {
        let src = FsAssetSource::new(&base, Some(ov.clone()));
        assert!(matches!(
            src.try_exists("l10n/vi/ui_terms.json"),
            Err(SimError::Invariant { .. })
        ));
        let mut loader = L10nOverlayLoader::new();
        let l10n_err = loader
            .load_domain(&src, Locale::Vi, "ui_terms")
            .expect_err("escaping l10n symlink must fail closed");
        assert!(
            matches!(l10n_err, SimError::Invariant { .. }),
            "got {l10n_err:?}"
        );
        let meta_err = load_logical_stem(&src, "sample")
            .expect_err("escaping shard _meta symlink must fail closed");
        assert!(
            matches!(meta_err, SimError::Invariant { .. }),
            "got {meta_err:?}"
        );
        // Directory scanner must also fail closed on escaping symlinks (RC601-P2-10).
        assert!(matches!(
            src.list_json_files("l10n/vi"),
            Err(SimError::Invariant { .. })
        ));
    }

    // Windows NTFS directory junction test (always works without admin privileges).
    #[cfg(windows)]
    {
        let jtmp = TempDirGuard::new("win_junction").expect("junction temp dir");
        let jbase = jtmp.0.join("base");
        let jov = jtmp.0.join("ov");
        let jout = jtmp.0.join("outside_j");
        write_file(
            &jbase.join("l10n/en/ui_terms.json"),
            r#"{"schema_version":1,"ok":"en"}"#,
        )
        .expect("jbase en");
        write_file(
            &jout.join("ui_terms.json"),
            r#"{"schema_version":1,"ok":"escaped"}"#,
        )
        .expect("jout l10n");
        std::fs::create_dir_all(jov.join("l10n")).expect("mkdir jov/l10n");
        let link_dir = jov.join("l10n").join("vi");
        let status = std::process::Command::new("cmd")
            .args(["/C", "mklink", "/J"])
            .arg(&link_dir)
            .arg(&jout)
            .status()
            .expect("invoke mklink /J");
        assert!(status.success(), "mklink /J failed");

        let jsrc = FsAssetSource::new(&jbase, Some(jov));
        assert!(matches!(
            jsrc.try_exists("l10n/vi/ui_terms.json"),
            Err(SimError::Invariant { .. })
        ));
        let mut loader = L10nOverlayLoader::new();
        assert!(matches!(
            loader.load_domain(&jsrc, Locale::Vi, "ui_terms"),
            Err(SimError::Invariant { .. })
        ));
        assert!(matches!(
            jsrc.list_json_files("l10n/vi"),
            Err(SimError::Invariant { .. })
        ));
        assert!(matches!(
            jsrc.list_subdirs("l10n"),
            Err(SimError::Invariant { .. })
        ));
    }
}

#[test]
fn wave13_validation_hardening_and_logical_path_guards() {
    use sim_data::validate_logical_path;

    // RC601-P3-11: logical path guards.
    for bad in [
        "foo.",
        "foo ",
        "dir/CON.json",
        "l10n/en/nul.json",
        "COM1.json",
        "LPT9/a.json",
    ] {
        assert!(validate_logical_path(bad).is_err(), "{bad} must fail");
    }
    assert!(validate_logical_path("l10n/en/ui_terms.json").is_ok());

    // RC601-P2-06: omitted dynamic_ages.era_modifier_cap defaults to oracle 0.20 (accepts live archetypes).
    let omitted_cap = clone_real_with_edit("dynamic_ages", |v| {
        v.as_object_mut().expect("obj").remove("era_modifier_cap");
    })
    .expect("clone dynamic_ages");
    assert!(GameData::load(&omitted_cap).is_ok());

    // RC601-P2-07: dao mods_pack malformed/non-finite & bounds checks.
    let bad_mods = clone_real_with_edit("dao", |v| {
        v["ways"][0]["mods_pack"] = json!("attack_pct:NaN:1.0");
    })
    .expect("clone dao");
    assert!(GameData::load(&bad_mods).is_err());

    let bad_start = clone_real_with_edit("dao", |v| {
        v["ways"][0]["start_id"] = json!(99_999);
    })
    .expect("clone dao");
    assert!(GameData::load(&bad_start).is_err());

    let bad_zero_nc = clone_real_with_edit("dao", |v| {
        v["ways"][0]["node_count"] = json!(0);
    })
    .expect("clone dao");
    assert!(GameData::load(&bad_zero_nc).is_err());

    let bad_map_start = clone_real_with_edit("dao_do_map", |v| {
        v["starts"]["kim"] = json!(999_999);
    })
    .expect("clone dao_do_map");
    assert!(GameData::load(&bad_map_start).is_err());

    // RC601-P2-08: cast_ratings entry realm > 4 / empty sig rejected.
    let bad_cr_realm = clone_real_with_edit("cast_ratings", |v| {
        let first_key = v["entries"]
            .as_object()
            .expect("entries")
            .keys()
            .next()
            .expect("first")
            .clone();
        v["entries"][first_key]["realm"] = json!(5);
    })
    .expect("clone cast_ratings");
    assert!(GameData::load(&bad_cr_realm).is_err());

    // RC601-P2-09: cross-field ordering, duplicate IDs, and version 1..=999.
    let ver_ok = clone_real_with_edit("dynamic_ages", |v| {
        v["version"] = json!(2);
    })
    .expect("clone dynamic_ages");
    assert!(GameData::load(&ver_ok).is_ok());

    let bad_era_order = clone_real_with_edit("dynamic_ages", |v| {
        v["era_min_years"] = json!(80);
        v["era_max_years"] = json!(75);
    })
    .expect("clone dynamic_ages");
    assert!(GameData::load(&bad_era_order).is_err());

    let bad_arc_order = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["config"]["arc_band_min"] = json!(75);
        v["config"]["arc_target"] = json!(70);
    })
    .expect("clone npc_emergent_arcs");
    assert!(GameData::load(&bad_arc_order).is_err());

    let dup_ambition = clone_real_with_edit("npc_agency", |v| {
        let first = v["ambitions"][0].clone();
        v["ambitions"].as_array_mut().expect("arr").push(first);
    })
    .expect("clone npc_agency");
    assert!(GameData::load(&dup_ambition).is_err());

    // RC601-P3-07: vfx_recipes cross-bucket bare-ID collision rejected.
    let vfx_collision = clone_real_with_edit("vfx_recipes", |v| {
        v["arts"]["dup_vfx_key"] = json!({"duration_ms": 100});
        v["wards"]["dup_vfx_key"] = json!({"duration_ms": 100});
    })
    .expect("clone vfx_recipes");
    assert!(GameData::load(&vfx_collision).is_err());
}
