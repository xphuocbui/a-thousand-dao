//! Wave 15 Sub-Lane `1A` regression tests for `sim-data` contracts:
//! `RC1A-P1-01`, `RC1A-P1-02`, `RC1A-P2-01..06`, and `RC1A-P3-03..06`.

use std::io::Write;
use std::path::{Path, PathBuf};

use serde_json::{Value, json};
use sim_core::{OrdMap, SimError};
use sim_data::{
    AssetSource, CANONICAL_PERSONALITY_ORDER, FsAssetSource, GameData, L10nOverlayLoader,
    LoadedSourceKind, Locale, MemoryAssetSource, REQUIRED_STEMS, canonicalize_tone_by_trait_map,
    discover_active_stems, load_logical_stem,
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
        let dir = std::env::temp_dir().join(format!("sim_data_w15_{tag}_{}", std::process::id()));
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

fn create_dir_link(link: &Path, target: &Path) -> Result<(), String> {
    #[cfg(windows)]
    {
        let status = std::process::Command::new("cmd")
            .args(["/C", "mklink", "/J"])
            .arg(link)
            .arg(target)
            .status()
            .map_err(|e| format!("invoke mklink /J: {e}"))?;
        if !status.success() {
            return Err("mklink /J failed".to_owned());
        }
        Ok(())
    }
    #[cfg(unix)]
    {
        std::os::unix::fs::symlink(target, link).map_err(|e| format!("unix symlink: {e}"))
    }
}

#[test]
fn rc1a_p1_01_memory_asset_source_case_consistency_and_collision_rejection() {
    // (a) Base "demo.json" + override "Demo.json" must return override payload.
    let mut ov_case = MemoryAssetSource::new();
    ov_case.insert("demo.json", br#"{"schema_version":1,"v":"base"}"#.to_vec());
    ov_case.insert_override(
        "Demo.json",
        br#"{"schema_version":1,"v":"override"}"#.to_vec(),
    );
    let (val, kind, _) = load_logical_stem(&ov_case, "demo").expect("override mixed-case");
    assert_eq!(kind, LoadedSourceKind::Monolith);
    assert_eq!(val["v"], json!("override"));
    assert!(ov_case.try_is_override_path("demo.json").expect("is_ov"));
    assert_eq!(
        ov_case.read_bytes_in_base("demo.json").expect("base bytes"),
        br#"{"schema_version":1,"v":"base"}"#
    );

    // (b) Base sharded + override "Demo.json" returns monolith bytes (never NotFound).
    let mut ov_sharded = MemoryAssetSource::new();
    ov_sharded.insert(
        "demo/_shard_manifest.json",
        br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"demo","merge":{"a":"concat_list"},"shards":["p1.json"]}"#.to_vec(),
    );
    ov_sharded.insert("demo/p1.json", br#"{"a":[1]}"#.to_vec());
    ov_sharded.insert_override("Demo.json", br#"{"schema_version":1,"a":[9]}"#.to_vec());
    let (val_b, kind_b, _) =
        load_logical_stem(&ov_sharded, "demo").expect("override monolith over base shard");
    assert_eq!(kind_b, LoadedSourceKind::Monolith);
    assert_eq!(val_b["a"], json!([9]));

    // (c) Same-layer "demo.json" + "Demo.json" fails closed in resolve_stem_kind and read_bytes.
    let mut same_layer = MemoryAssetSource::new();
    same_layer.insert("demo.json", br#"{"schema_version":1}"#.to_vec());
    same_layer.insert("Demo.json", br#"{"schema_version":1}"#.to_vec());
    assert!(matches!(
        same_layer.resolve_stem_kind("demo"),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        same_layer.read_bytes("demo.json"),
        Err(SimError::Invariant { .. })
    ));

    // (d) "demo.JSON" + "demo/_shard_manifest.json" rejected by discover_active_stems & resolve_stem_kind.
    let mut upper_json = MemoryAssetSource::new();
    upper_json.insert("demo.JSON", br#"{"schema_version":1}"#.to_vec());
    upper_json.insert(
        "demo/_shard_manifest.json",
        br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"demo","merge":{},"shards":[]}"#
            .to_vec(),
    );
    assert!(matches!(
        discover_active_stems(&upper_json),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        upper_json.resolve_stem_kind("demo"),
        Err(SimError::Invariant { .. })
    ));

    // (e) "demo.json" + "demo/_SHARD_MANIFEST.JSON" rejected by both.
    let mut upper_manifest = MemoryAssetSource::new();
    upper_manifest.insert("demo.json", br#"{"schema_version":1}"#.to_vec());
    upper_manifest.insert(
        "demo/_SHARD_MANIFEST.JSON",
        br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"demo","merge":{},"shards":[]}"#
            .to_vec(),
    );
    assert!(matches!(
        discover_active_stems(&upper_manifest),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        upper_manifest.resolve_stem_kind("demo"),
        Err(SimError::Invariant { .. })
    ));
}

fn assert_stub_rejected_for_slice(start: usize, end: usize) -> Result<(), String> {
    assert_eq!(REQUIRED_STEMS.len(), 85);
    let base_bundle = clone_real_bundle()?;
    for &stem in &REQUIRED_STEMS[start..end] {
        let mut mem = base_bundle.clone();
        mem.insert(format!("{stem}.json"), br#"{"schema_version":1}"#.to_vec());
        let res = GameData::load(&mem);
        assert!(
            matches!(res, Err(SimError::Invariant { .. })),
            "stubbed required stem '{stem}' must fail with SimError::Invariant, got {res:?}"
        );
    }
    Ok(())
}

#[test]
fn rc1a_p1_02_all_85_required_stems_reject_empty_stub_part_1() {
    assert_stub_rejected_for_slice(0, 29).expect("part 1");
}

#[test]
fn rc1a_p1_02_all_85_required_stems_reject_empty_stub_part_2() {
    assert_stub_rejected_for_slice(29, 57).expect("part 2");
}

#[test]
fn rc1a_p1_02_all_85_required_stems_reject_empty_stub_part_3() {
    assert_stub_rejected_for_slice(57, 85).expect("part 3");
}

#[test]
fn rc1a_p1_02_wrong_typed_primary_containers_fail_closed() {
    let bad_k = clone_real_with_edit("combat_engine", |v| {
        v["K"] = Value::Null;
    })
    .expect("bad_k");
    assert!(matches!(
        GameData::load(&bad_k),
        Err(SimError::Invariant { .. })
    ));

    let bad_u = clone_real_with_edit("combat_engine", |v| {
        v["U"] = json!("bad");
    })
    .expect("bad_u");
    assert!(matches!(
        GameData::load(&bad_u),
        Err(SimError::Invariant { .. })
    ));

    let bad_status = clone_real_with_edit("combat_engine", |v| {
        v["STATUS"] = json!([]);
    })
    .expect("bad_status");
    assert!(matches!(
        GameData::load(&bad_status),
        Err(SimError::Invariant { .. })
    ));

    let bad_anchors = clone_real_with_edit("combat_rankings", |v| {
        v["anchors"] = json!(42);
    })
    .expect("bad_anchors");
    assert!(matches!(
        GameData::load(&bad_anchors),
        Err(SimError::Invariant { .. })
    ));
}

#[test]
fn rc1a_p2_01_cast_life_omitted_defaults_same_sect_and_season_contract() {
    // Omitted defaults must match v1 (max_fires=1, caps=4/2, season=-1, same_sect=false).
    let omitted = clone_real_with_edit("cast_life_events", |v| {
        let obj = v.as_object_mut().expect("root obj");
        obj.remove("max_scenarios_per_season");
        obj.remove("max_courtships_per_season");
        let sc = v["scenarios"][0].as_object_mut().expect("scenario 0");
        sc.remove("max_fires");
        sc.remove("season");
        sc.remove("same_sect");
    })
    .expect("omitted cast_life");
    let gd = GameData::load(&omitted).expect("load omitted cast_life");
    assert_eq!(gd.cast_life_events.max_scenarios_per_season, 4);
    assert_eq!(gd.cast_life_events.max_courtships_per_season, 2);
    let sc0 = gd
        .cast_life_events
        .scenarios
        .iter()
        .next()
        .expect("scenario 0")
        .2;
    assert_eq!(sc0.max_fires, 1);
    assert_eq!(sc0.season, -1);
    assert!(!sc0.same_sect);

    // Explicit 0, same_sect=true, season=2 must be preserved verbatim.
    let explicit = clone_real_with_edit("cast_life_events", |v| {
        v["max_scenarios_per_season"] = json!(0);
        v["max_courtships_per_season"] = json!(0);
        v["scenarios"][0]["max_fires"] = json!(0);
        v["scenarios"][0]["same_sect"] = json!(true);
        v["scenarios"][0]["season"] = json!(2);
    })
    .expect("explicit cast_life");
    let gd_exp = GameData::load(&explicit).expect("load explicit cast_life");
    assert_eq!(gd_exp.cast_life_events.max_scenarios_per_season, 0);
    assert_eq!(gd_exp.cast_life_events.max_courtships_per_season, 0);
    let sc0_exp = gd_exp
        .cast_life_events
        .scenarios
        .iter()
        .next()
        .expect("scenario 0")
        .2;
    assert_eq!(sc0_exp.max_fires, 0);
    assert!(sc0_exp.same_sect);
    assert_eq!(sc0_exp.season, 2);

    // Out-of-range season must fail closed.
    let bad_season = clone_real_with_edit("cast_life_events", |v| {
        v["scenarios"][0]["season"] = json!(4);
    })
    .expect("bad_season");
    assert!(matches!(
        GameData::load(&bad_season),
        Err(SimError::Invariant { .. })
    ));
}

#[test]
fn rc1a_p2_02_03_04_fs_case_roots_dangling_override_and_symmetric_shard_isolation() {
    // RC1A-P2-02: uppercase .JSON dual existence & l10n list_domains.
    let tmp = TempDirGuard::new("fs_p2").expect("temp dir");
    let base = tmp.0.join("base");
    write_file(&base.join("alpha.JSON"), r#"{"schema_version":1}"#).expect("alpha.JSON");
    write_file(
        &base.join("alpha/_shard_manifest.json"),
        r#"{"schema_version":1,"format":"shard_manifest_v1","stem":"alpha","merge":{},"shards":[]}"#,
    )
    .expect("alpha manifest");
    write_file(&base.join("l10n/en/sample.JSON"), r#"{"schema_version":1}"#).expect("sample.JSON");
    let src_ci = FsAssetSource::new(&base, None);
    assert!(matches!(
        discover_active_stems(&src_ci),
        Err(SimError::Invariant { .. })
    ));
    let doms = L10nOverlayLoader::list_domains(&src_ci, Locale::En).expect("list_domains");
    assert!(doms.iter().any(|d| d == "sample"));

    // RC1A-P2-03: regular file root & dangling symlink/junction override_dir fail closed.
    let file_root = tmp.0.join("not_a_dir.txt");
    write_file(&file_root, "hello").expect("file_root");
    let src_file_base = FsAssetSource::new(&file_root, None);
    assert!(matches!(
        src_file_base.read_bytes("a.json"),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        discover_active_stems(&src_file_base),
        Err(SimError::Invariant { .. })
    ));

    let good_base = tmp.0.join("good_base");
    write_file(&good_base.join("x.json"), r#"{"schema_version":1}"#).expect("good x.json");
    let src_file_ov = FsAssetSource::new(&good_base, Some(file_root));
    assert!(matches!(
        src_file_ov.read_bytes("x.json"),
        Err(SimError::Invariant { .. })
    ));

    let target_gone = tmp.0.join("gone_target");
    let dangling_ov = tmp.0.join("dangling_ov");
    std::fs::create_dir_all(&target_gone).expect("mkdir target_gone");
    create_dir_link(&dangling_ov, &target_gone).expect("create dangling link");
    std::fs::remove_dir_all(&target_gone).expect("remove target_gone");
    let src_dangling = FsAssetSource::new(&good_base, Some(dangling_ov));
    assert!(matches!(
        src_dangling.read_bytes("x.json"),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        discover_active_stems(&src_dangling),
        Err(SimError::Invariant { .. })
    ));

    // RC1A-P2-04: stray override shard must NEVER splice into a base manifest (Memory + FS).
    let manifest = r#"{"schema_version":1,"format":"shard_manifest_v1","stem":"demo","merge":{"items":"concat_list"},"shards":["p1.json"]}"#;
    let mut mem = MemoryAssetSource::new();
    mem.insert("demo/_shard_manifest.json", manifest.as_bytes().to_vec());
    mem.insert("demo/p1.json", br#"{"items":["base_only"]}"#.to_vec());
    mem.insert_override("demo/p1.json", br#"{"items":["stray_override"]}"#.to_vec());
    let (mval, mkind, _) = load_logical_stem(&mem, "demo").expect("mem base-pinned load");
    assert_eq!(mkind, LoadedSourceKind::Sharded);
    assert_eq!(mval["items"], json!(["base_only"]));

    let fs_base = tmp.0.join("iso_base");
    let fs_ov = tmp.0.join("iso_ov");
    write_file(&fs_base.join("demo/_shard_manifest.json"), manifest).expect("fs manifest");
    write_file(&fs_base.join("demo/p1.json"), r#"{"items":["base_only"]}"#).expect("fs base shard");
    write_file(
        &fs_ov.join("demo/p1.json"),
        r#"{"items":["stray_override"]}"#,
    )
    .expect("fs stray ov shard");
    let fs_iso = FsAssetSource::new(&fs_base, Some(fs_ov));
    let (fval, fkind, _) = load_logical_stem(&fs_iso, "demo").expect("fs base-pinned load");
    assert_eq!(fkind, LoadedSourceKind::Sharded);
    assert_eq!(fval["items"], json!(["base_only"]));
}

#[test]
fn rc1a_p2_05_residual_ingest_and_load_check_negatives() {
    // (a) dao: non-string pack, extra pack columns, unknown effect_tier.
    let bad_pack_type = clone_real_with_edit("dao", |v| {
        v["ways"][0]["edges_pack"] = json!(123);
    })
    .expect("bad_pack_type");
    assert!(GameData::load(&bad_pack_type).is_err());

    let bad_tier = clone_real_with_edit("dao", |v| {
        v["ways"][0]["nodes_pack"] = json!("0,0,s,,\tLabel\tEff\tX");
        v["ways"][0]["edges_pack"] = json!("");
        v["ways"][0]["node_count"] = json!(1);
        v["ways"][0]["edge_count"] = json!(0);
        v["ways"][0]["start_id"] = json!(0);
    })
    .expect("bad_tier");
    assert!(GameData::load(&bad_tier).is_err());

    // (b) dao_do_map: malformed edges & non-numeric coordinates.
    let bad_edge = clone_real_with_edit("dao_do_map", |v| {
        v["edges"][0] = json!([0, 1, 2]);
    })
    .expect("bad_edge");
    assert!(GameData::load(&bad_edge).is_err());

    let bad_xy = clone_real_with_edit("dao_do_map", |v| {
        v["nodes"][0]["x"] = json!("bad");
    })
    .expect("bad_xy");
    assert!(GameData::load(&bad_xy).is_err());

    // (c) world_provinces: duplicate numeric id.
    let dup_prov = clone_real_with_edit("world_provinces", |v| {
        let first_id = v["provinces"][0]["id"].clone();
        v["provinces"][1]["id"] = first_id;
    })
    .expect("dup_prov");
    assert!(GameData::load(&dup_prov).is_err());

    // (d) non-object values & non-array records.
    let bad_eff = clone_real_with_edit("combat_effects", |v| {
        let first_key = v["effects"]
            .as_object()
            .expect("effects")
            .keys()
            .next()
            .expect("k")
            .clone();
        v["effects"][&first_key]["records"] = json!("not_an_array");
    })
    .expect("bad_eff");
    assert!(GameData::load(&bad_eff).is_err());

    // (e)/(f) world_history duplicate event id, negative weights, inverted year_min > year_max.
    let dup_hist_ev = clone_real_with_edit("world_history", |v| {
        let first = v["events"][0]["id"].clone();
        v["events"][1]["id"] = first;
    })
    .expect("dup_hist_ev");
    assert!(GameData::load(&dup_hist_ev).is_err());

    let bad_year_range = clone_real_with_edit("cast_life_events", |v| {
        v["scenarios"][0]["year_min"] = json!(50);
        v["scenarios"][0]["year_max"] = json!(10);
    })
    .expect("bad_year_range");
    assert!(GameData::load(&bad_year_range).is_err());

    let neg_weight = clone_real_with_edit("quest_templates", |v| {
        v["templates"][0]["weight"] = json!(-1.0);
    })
    .expect("neg_weight");
    assert!(GameData::load(&neg_weight).is_err());

    // (g) float 2.0 rejected for strict u32 version fields.
    let float_ver = clone_real_with_edit("provinces", |v| {
        v["provinces_version"] = json!(2.0);
    })
    .expect("float_ver");
    assert!(GameData::load(&float_ver).is_err());

    // (h) check_social_and_ages_configs rejects empty ambitions & bad initial_era_id.
    let bad_era = clone_real_with_edit("dynamic_ages", |v| {
        v["initial_era_id"] = json!("nonexistent_era");
    })
    .expect("bad_era");
    assert!(GameData::load(&bad_era).is_err());

    let empty_amb = clone_real_with_edit("npc_agency", |v| {
        v["ambitions"] = json!([]);
    })
    .expect("empty_amb");
    assert!(GameData::load(&empty_amb).is_err());
}

#[test]
fn rc1a_p2_06_and_p3_03_to_06_l10n_order_reserved_names_headers_schema_serialize_and_cache() {
    // RC1A-P2-06 / IC-W15-M1-01: canonical 37-element personality order on L10nOverlay.
    let real = real_source();
    let mut loader = L10nOverlayLoader::new();
    let ov_en = loader
        .load_domain(&real, Locale::En, "npc_dialogue_lines")
        .expect("en npc_dialogue_lines");
    let tone_map = ov_en
        .entries
        .get("tone_by_trait")
        .and_then(|v| v.as_map())
        .expect("tone_by_trait map");
    let keys: Vec<&str> = tone_map.keys().map(String::as_str).collect();
    assert_eq!(keys.len(), 37);
    assert_eq!(keys.as_slice(), CANONICAL_PERSONALITY_ORDER.as_slice());

    let mut scrambled = OrdMap::new();
    scrambled.insert("custom_extra".to_owned(), 99_u32);
    scrambled.insert("faithless".to_owned(), 2);
    scrambled.insert("brave".to_owned(), 1);
    let ordered = canonicalize_tone_by_trait_map(scrambled);
    let ord_keys: Vec<&str> = ordered.keys().map(String::as_str).collect();
    assert_eq!(ord_keys, vec!["brave", "faithless", "custom_extra"]);

    // RC1A-P3-06: L10nOverlayLoader::invalidate & clear.
    assert_eq!(loader.cached_count(), 1);
    assert!(!loader.invalidate(Locale::Vi, "npc_dialogue_lines"));
    assert!(loader.invalidate(Locale::En, "npc_dialogue_lines"));
    assert_eq!(loader.cached_count(), 0);
    let _ = loader
        .load_domain(&real, Locale::En, "traits")
        .expect("load traits");
    assert_eq!(loader.cached_count(), 1);
    loader.clear();
    assert_eq!(loader.cached_count(), 0);

    // RC1A-P3-03: trailing-space reserved device names and CONIN$/CONOUT$.
    let mem = MemoryAssetSource::new();
    for bad in ["NUL .json", "CON  .json", "CONIN$.json", "CONOUT$.json"] {
        assert!(
            matches!(mem.read_bytes(bad), Err(SimError::InvalidRequest { .. })),
            "expected InvalidRequest for '{bad}'"
        );
    }

    // RC1A-P3-04: validate_domain("foo."), list_domains skips ".json", header mismatch rejected.
    let mut mem_l10n = MemoryAssetSource::new();
    mem_l10n.insert("l10n/en/.json", br#"{"schema_version":1}"#.to_vec());
    mem_l10n.insert(
        "l10n/en/bad_loc.json",
        br#"{"schema_version":1,"locale":"vi","domain":"bad_loc","records":{}}"#.to_vec(),
    );
    mem_l10n.insert(
        "l10n/en/bad_dom.json",
        br#"{"schema_version":1,"locale":"en","domain":"other","records":{}}"#.to_vec(),
    );
    let listed = L10nOverlayLoader::list_domains(&mem_l10n, Locale::En).expect("list_domains");
    assert!(!listed.iter().any(String::is_empty));
    assert!(matches!(
        loader.load_domain(&mem_l10n, Locale::En, "foo."),
        Err(SimError::InvalidRequest { .. })
    ));
    assert!(matches!(
        loader.load_domain(&mem_l10n, Locale::En, "bad_loc"),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        loader.load_domain(&mem_l10n, Locale::En, "bad_dom"),
        Err(SimError::Invariant { .. })
    ));

    // RC1A-P3-05: GameDataSchemaSummary, WMetaAnchors, ActiveFileSummary derive Serialize.
    let gd = GameData::load(&real).expect("load real gd");
    let summary_json = serde_json::to_value(gd.schema_summary()).expect("serialize schema_summary");
    assert_eq!(summary_json["active_file_count"], json!(88));
    assert_eq!(summary_json["w_meta"]["provinces_version"], json!(2));
}
