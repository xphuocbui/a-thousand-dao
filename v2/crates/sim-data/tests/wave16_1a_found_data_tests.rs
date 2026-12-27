//! Wave 16 Sub-Lane `1A` regression tests for `sim-data` contracts:
//! `RC16-1A-P1-01`, `RC16-1A-P1-02`, `RC16-1A-P1-04`, `RC16-1A-P2-03..07`, and `RC16-1A-P3-06..09`.

use std::io::Write;
use std::path::{Path, PathBuf};

use serde_json::{Value, json};
use sim_core::{SimError, SimResult};
use sim_data::{
    AssetRootLayer, AssetSource, CANONICAL_PERSONALITY_ORDER, DataVal, FsAssetSource, GameData,
    L10nOverlayLoader, LoadedSourceKind, Locale, MemoryAssetSource, REQUIRED_STEMS,
    discover_active_stems, is_doc_key, load_logical_stem,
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
        let dir = std::env::temp_dir().join(format!("sim_data_w16_{tag}_{}", std::process::id()));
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

type FileSpec<'a> = &'a [(&'a str, &'a str)];
type SourceFactory<'a> = &'a dyn Fn(FileSpec<'_>, FileSpec<'_>, &str) -> Box<dyn AssetSource>;

fn run_ci_parity_matrix(make_source: SourceFactory<'_>) -> Result<(), String> {
    // (a) base/provinces.JSON discovered by discover_active_stems succeeds on load_logical_stem("provinces").
    let src_a = make_source(
        &[("provinces.JSON", r#"{"schema_version":1,"v":42}"#)],
        &[],
        "a",
    );
    let stems_a = discover_active_stems(src_a.as_ref()).map_err(|e| e.to_string())?;
    assert_eq!(stems_a, vec!["provinces"]);
    let (val_a, kind_a, _) =
        load_logical_stem(src_a.as_ref(), "provinces").map_err(|e| e.to_string())?;
    assert_eq!(kind_a, LoadedSourceKind::Monolith);
    assert_eq!(val_a["v"], json!(42));

    // (b) base/l10n/en/sample.JSON returned by list_domains succeeds on load_domain("sample").
    let src_b = make_source(
        &[(
            "l10n/en/sample.JSON",
            r#"{"schema_version":1,"locale":"en","domain":"sample","k":"ok"}"#,
        )],
        &[],
        "b",
    );
    let doms =
        L10nOverlayLoader::list_domains(src_b.as_ref(), Locale::En).map_err(|e| e.to_string())?;
    assert_eq!(doms, vec!["sample"]);
    let mut l10n = L10nOverlayLoader::new();
    let ov = l10n
        .load_domain(src_b.as_ref(), Locale::En, "sample")
        .map_err(|e| e.to_string())?;
    assert_eq!(ov.entries.get("k").and_then(DataVal::as_str), Some("ok"));

    // (c) base/demo.json + base/demo/_SHARD_MANIFEST.JSON fails closed in both discover and resolve.
    let src_c = make_source(
        &[
            ("demo.json", r#"{"schema_version":1}"#),
            (
                "demo/_SHARD_MANIFEST.JSON",
                r#"{"schema_version":1,"format":"shard_manifest_v1","stem":"demo","merge":{},"shards":["a.json"]}"#,
            ),
            ("demo/a.json", r#"{}"#),
        ],
        &[],
        "c",
    );
    assert!(matches!(
        discover_active_stems(src_c.as_ref()),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        src_c.resolve_stem_kind("demo"),
        Err(SimError::Invariant { .. })
    ));

    // (d) base/demo.JSON + base/demo/_shard_manifest.json fails closed in direct resolve_stem_kind("demo").
    let src_d = make_source(
        &[
            ("demo.JSON", r#"{"schema_version":1}"#),
            (
                "demo/_shard_manifest.json",
                r#"{"schema_version":1,"format":"shard_manifest_v1","stem":"demo","merge":{},"shards":["a.json"]}"#,
            ),
            ("demo/a.json", r#"{}"#),
        ],
        &[],
        "d",
    );
    assert!(matches!(
        discover_active_stems(src_d.as_ref()),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        src_d.resolve_stem_kind("demo"),
        Err(SimError::Invariant { .. })
    ));

    // (e) base/demo.json + override/Demo.json serves override bytes.
    let src_e = make_source(
        &[("demo.json", r#"{"schema_version":1,"src":"base"}"#)],
        &[("Demo.json", r#"{"schema_version":1,"src":"override"}"#)],
        "e",
    );
    let (val_e, kind_e, _) =
        load_logical_stem(src_e.as_ref(), "demo").map_err(|e| e.to_string())?;
    assert_eq!(kind_e, LoadedSourceKind::Monolith);
    assert_eq!(val_e["src"], json!("override"));
    Ok(())
}

#[test]
fn rc16_1a_p1_01_dual_backend_case_insensitive_parity_matrix() {
    run_ci_parity_matrix(&|base, ov, _tag| {
        let mut mem = MemoryAssetSource::new();
        for (p, body) in base {
            mem.insert(*p, body.as_bytes().to_vec());
        }
        for (p, body) in ov {
            mem.insert_override(*p, body.as_bytes().to_vec());
        }
        Box::new(mem)
    })
    .expect("memory parity matrix");

    let root = TempDirGuard::new("p1_01_fs").expect("temp dir");
    run_ci_parity_matrix(&|base, ov, tag| {
        let bdir = root.0.join(format!("{tag}_base"));
        std::fs::create_dir_all(&bdir).expect("mkdir base");
        for (p, body) in base {
            write_file(&bdir.join(p), body).expect("write base");
        }
        let odir = if ov.is_empty() {
            None
        } else {
            let d = root.0.join(format!("{tag}_ov"));
            std::fs::create_dir_all(&d).expect("mkdir ov");
            for (p, body) in ov {
                write_file(&d.join(p), body).expect("write ov");
            }
            Some(d)
        };
        Box::new(FsAssetSource::new(bdir, odir))
    })
    .expect("fs parity matrix");

    // (f) On case-sensitive Unix filesystems, same-layer base/demo.json + base/Demo.json fails closed.
    #[cfg(unix)]
    {
        let unix_tmp = TempDirGuard::new("p1_01_unix_collide").expect("temp dir");
        write_file(&unix_tmp.0.join("demo.json"), r#"{"schema_version":1}"#).expect("demo.json");
        write_file(&unix_tmp.0.join("Demo.json"), r#"{"schema_version":1}"#).expect("Demo.json");
        let fs_src = FsAssetSource::new(&unix_tmp.0, None);
        assert!(matches!(
            fs_src.read_bytes("demo.json"),
            Err(SimError::Invariant { .. })
        ));
        assert!(matches!(
            discover_active_stems(&fs_src),
            Err(SimError::Invariant { .. })
        ));
    }
}

#[test]
fn rc16_1a_p1_02_mixed_case_overrides_preserve_canonical_lowercase_stems() {
    let real = real_source();
    let mut mem = clone_real_bundle().expect("clone real bundle");

    let (mut prov_val, _, _) = load_logical_stem(&real, "provinces").expect("provinces");
    prov_val["shape_file"] = json!("override_shape.bin");
    mem.insert_override("Provinces.json", prov_val.to_string().into_bytes());

    let (audio_val, _, _) = load_logical_stem(&real, "audio_config").expect("audio_config");
    let audio_obj = audio_val.as_object().expect("audio obj");
    let mut merge = serde_json::Map::new();
    for k in audio_obj.keys() {
        if k != "schema_version" && !k.starts_with('_') {
            merge.insert(k.clone(), json!("scalar"));
        }
    }
    let manifest = json!({
        "schema_version": 1,
        "format": "shard_manifest_v1",
        "stem": "audio_config",
        "merge": merge,
        "shards": ["part1.json"]
    });
    mem.insert_override(
        "Audio_Config/_shard_manifest.json",
        manifest.to_string().into_bytes(),
    );
    mem.insert_override(
        "Audio_Config/part1.json",
        audio_val.to_string().into_bytes(),
    );

    let stems = discover_active_stems(&mem).expect("discover_active_stems");
    assert!(stems.contains(&"provinces".to_owned()));
    assert!(stems.contains(&"audio_config".to_owned()));
    assert!(!stems.contains(&"Provinces".to_owned()));
    assert!(!stems.contains(&"Audio_Config".to_owned()));

    let gd = GameData::load(&mem).expect("GameData::load with mixed-case overrides");
    assert_eq!(
        gd.provinces_rules
            .config
            .get("shape_file")
            .and_then(DataVal::as_str),
        Some("override_shape.bin")
    );
    assert!(
        gd.active_files
            .get("audio_config")
            .expect("audio_config summary")
            .sharded
    );

    // Non-lowercase manifest stem must fail closed.
    let mut bad_case_manifest = MemoryAssetSource::new();
    bad_case_manifest.insert(
        "Audio_Config/_shard_manifest.json",
        json!({
            "schema_version": 1,
            "format": "shard_manifest_v1",
            "stem": "Audio_Config",
            "merge": { "a": "scalar" },
            "shards": ["p.json"]
        })
        .to_string()
        .into_bytes(),
    );
    bad_case_manifest.insert("Audio_Config/p.json", br#"{"a":1}"#.to_vec());
    assert!(matches!(
        load_logical_stem(&bad_case_manifest, "audio_config"),
        Err(SimError::Invariant { .. })
    ));
}

#[test]
fn rc16_1a_p1_04_dao_effect_nodes_default_host_dao_to_owning_way() {
    let real = real_source();
    let gd = GameData::load(&real).expect("load real GameData");
    assert_eq!(gd.dao_ways.len(), 301);

    let mut total_nodes = 0usize;
    let mut effect_nodes = 0usize;
    let mut defaulted_single_host = 0usize;
    let mut multi_host_nodes = 0usize;
    let mut non_effect_nodes = 0usize;

    for (_, _, way) in gd.dao_ways.iter() {
        for node in &way.nodes {
            total_nodes += 1;
            if node.effect.is_some() {
                effect_nodes += 1;
                assert!(
                    !node.host_dao.is_empty(),
                    "effect node {}:{} must have non-empty host_dao",
                    way.id,
                    node.local_id
                );
                if node.host_dao.len() == 1 && node.host_dao[0] == way.id {
                    defaulted_single_host += 1;
                } else {
                    multi_host_nodes += 1;
                }
            } else {
                non_effect_nodes += 1;
                assert!(
                    node.host_dao.is_empty(),
                    "non-effect node {}:{} must have empty host_dao",
                    way.id,
                    node.local_id
                );
            }
        }
    }

    assert_eq!(total_nodes, 44_599);
    assert_eq!(effect_nodes, 5_468);
    assert_eq!(defaulted_single_host, 5_464);
    assert_eq!(multi_host_nodes, 4);
    assert_eq!(non_effect_nodes, 39_131);
}

#[test]
fn rc16_1a_p2_03_list_deduplicates_across_layers_and_rejects_same_layer_collisions() {
    let mut mem = MemoryAssetSource::new();
    mem.insert("l10n/en/alpha.json", br#"{"schema_version":1}"#.to_vec());
    mem.insert_override("l10n/en/Alpha.json", br#"{"schema_version":1}"#.to_vec());
    mem.insert("sub/a.json", br#"{}"#.to_vec());
    mem.insert_override("Sub/b.json", br#"{}"#.to_vec());

    let listed_files = mem.list_json_files("l10n/en").expect("list_json_files");
    assert_eq!(listed_files, vec!["alpha.json"]);
    let listed_doms = L10nOverlayLoader::list_domains(&mem, Locale::En).expect("list_domains");
    assert_eq!(listed_doms, vec!["alpha"]);
    let listed_dirs = mem.list_subdirs("").expect("list_subdirs");
    assert_eq!(listed_dirs, vec!["l10n", "sub"]);

    let mut collide = MemoryAssetSource::new();
    collide.insert("l10n/en/alpha.json", br#"{"schema_version":1}"#.to_vec());
    collide.insert("l10n/en/Alpha.json", br#"{"schema_version":1}"#.to_vec());
    assert!(matches!(
        collide.list_json_files("l10n/en"),
        Err(SimError::Invariant { .. })
    ));

    let mut collide_dir = MemoryAssetSource::new();
    collide_dir.insert("sub/a.json", br#"{}"#.to_vec());
    collide_dir.insert("Sub/b.json", br#"{}"#.to_vec());
    assert!(matches!(
        collide_dir.list_subdirs(""),
        Err(SimError::Invariant { .. })
    ));
}

#[test]
fn rc16_1a_p2_04_cast_ratings_content_sha256_tracks_cast_assets_only() {
    let base_mem = clone_real_bundle().expect("clone real");
    let gd_base = GameData::load(&base_mem).expect("load base");
    let d_base = gd_base.w_meta.computed_cast_asset_digest.clone();
    assert_eq!(d_base.len(), 16);
    assert_eq!(d_base, gd_base.cast_ratings.computed_asset_digest);
    assert!(gd_base.cast_ratings.matches_computed_digest(&d_base));
    assert!(
        !gd_base
            .cast_ratings
            .matches_computed_digest("0000000000000000")
    );

    // Mutating an unrelated stem (audio_config) must NOT change computed_cast_asset_digest.
    let edited_audio = clone_real_with_edit("audio_config", |v| {
        v["_unrelated_note"] = json!("changed");
    })
    .expect("edit audio_config");
    let gd_audio = GameData::load(&edited_audio).expect("load audio edit");
    assert_eq!(gd_audio.w_meta.computed_cast_asset_digest, d_base);

    // Mutating an unrelated field in world_generation must NOT change computed_cast_asset_digest.
    let edited_wg_cal = clone_real_with_edit("world_generation", |v| {
        v["calendar_name"] = json!("ChangedCalendar");
    })
    .expect("edit calendar_name");
    let gd_wg_cal = GameData::load(&edited_wg_cal).expect("load wg cal edit");
    assert_eq!(gd_wg_cal.w_meta.computed_cast_asset_digest, d_base);

    // Mutating a cast-asset stem (combat_rules) MUST change computed_cast_asset_digest.
    let edited_rules = clone_real_with_edit("combat_rules", |v| {
        v["advisor_min_ehp_ratio"] = json!(0.99);
    })
    .expect("edit combat_rules");
    let gd_rules = GameData::load(&edited_rules).expect("load rules edit");
    assert_ne!(gd_rules.w_meta.computed_cast_asset_digest, d_base);

    // Mutating world_generation.npc_builds MUST change computed_cast_asset_digest.
    let edited_wg_builds = clone_real_with_edit("world_generation", |v| {
        v["npc_builds"]["_w16_probe"] = json!(1);
    })
    .expect("edit npc_builds");
    let gd_wg_builds = GameData::load(&edited_wg_builds).expect("load wg builds edit");
    assert_ne!(gd_wg_builds.w_meta.computed_cast_asset_digest, d_base);

    // Strict verification passes when cast_ratings.asset_digest matches computed_asset_digest.
    let strict_ok = clone_real_with_edit("cast_ratings", |v| {
        v["asset_digest"] = json!(d_base);
    })
    .expect("edit cast_ratings digest");
    let gd_strict = GameData::load(&strict_ok).expect("load strict");
    assert!(
        gd_strict
            .cast_ratings
            .verify_cast_asset_digest_strict()
            .is_ok()
    );

    let strict_bad = clone_real_with_edit("cast_ratings", |v| {
        v["asset_digest"] = json!("deadbeefcafebabe");
    })
    .expect("edit cast_ratings mismatch");
    let gd_bad = GameData::load(&strict_bad).expect("load non-crashing mismatch");
    assert!(
        gd_bad
            .cast_ratings
            .verify_cast_asset_digest_strict()
            .is_err()
    );
}

#[test]
fn rc16_1a_p2_05_social_and_ages_required_tiers_mortality_weights_and_pr() {
    // Empty tier_cadence_bounds / missing tier "2" / float cadence rejected.
    let empty_bounds = clone_real_with_edit("npc_agency", |v| {
        v["tier_cadence_bounds"] = json!({});
    })
    .expect("empty_bounds");
    assert!(GameData::load(&empty_bounds).is_err());

    let missing_tier2 = clone_real_with_edit("npc_agency", |v| {
        v["tier_cadence"].as_object_mut().expect("obj").remove("2");
    })
    .expect("missing_tier2");
    assert!(GameData::load(&missing_tier2).is_err());

    let float_cadence = clone_real_with_edit("npc_agency", |v| {
        v["tier_cadence"]["1"] = json!(2.5);
    })
    .expect("float_cadence");
    assert!(GameData::load(&float_cadence).is_err());

    let bad_upset = clone_real_with_edit("npc_agency", |v| {
        v["upset_chance_threshold"] = json!(0.99);
    })
    .expect("bad_upset");
    assert!(GameData::load(&bad_upset).is_err());

    let empty_ranks = clone_real_with_edit("npc_agency", |v| {
        v["senior_and_core_ranks"] = json!([]);
    })
    .expect("empty_ranks");
    assert!(GameData::load(&empty_ranks).is_err());

    // npc_emergent_arcs: empty mortality rejected, malformed base_weight rejected, arc_band_min=0 allowed.
    let empty_mort = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["config"]["mortality"] = json!({});
    })
    .expect("empty_mort");
    assert!(GameData::load(&empty_mort).is_err());

    let bad_bw_str = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["families"][0]["base_weight"] = json!("not_a_number");
    })
    .expect("bad_bw_str");
    assert!(GameData::load(&bad_bw_str).is_err());

    let bad_bw_neg = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["families"][0]["base_weight"] = json!(-0.5);
    })
    .expect("bad_bw_neg");
    assert!(GameData::load(&bad_bw_neg).is_err());

    let band_zero_ok = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["config"]["arc_band_min"] = json!(0);
    })
    .expect("band_zero_ok");
    assert!(GameData::load(&band_zero_ok).is_ok());

    let bad_hard_max = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["config"]["arc_hard_max"] = json!(500);
    })
    .expect("bad_hard_max");
    assert!(GameData::load(&bad_hard_max).is_err());

    // dynamic_ages: power_weights.p_r short or < 1.0 rejected, tightened era bounds enforced.
    let short_pr = clone_real_with_edit("dynamic_ages", |v| {
        v["power_weights"]["p_r"] = json!([1, 8, 60, 400]);
    })
    .expect("short_pr");
    assert!(GameData::load(&short_pr).is_err());

    let bad_pr_val = clone_real_with_edit("dynamic_ages", |v| {
        v["power_weights"]["p_r"] = json!([0.5, 8, 60, 400, 3000]);
    })
    .expect("bad_pr_val");
    assert!(GameData::load(&bad_pr_val).is_err());

    let bad_era_min = clone_real_with_edit("dynamic_ages", |v| {
        v["era_min_years"] = json!(10);
    })
    .expect("bad_era_min");
    assert!(GameData::load(&bad_era_min).is_err());
}

#[test]
fn rc16_1a_p2_06_fallible_stems_fail_closed_on_missing_siblings_empty_catalogs_and_bad_weights() {
    let missing_dao_consts = clone_real_with_edit("dao", |v| {
        v.as_object_mut().expect("obj").remove("constants");
    })
    .expect("missing_dao_consts");
    assert!(GameData::load(&missing_dao_consts).is_err());

    let empty_dao_ways = clone_real_with_edit("dao", |v| {
        v["ways"] = json!([]);
    })
    .expect("empty_dao_ways");
    assert!(GameData::load(&empty_dao_ways).is_err());

    let empty_realms = clone_real_with_edit("cultivation_realms", |v| {
        v["realms"] = json!([]);
    })
    .expect("empty_realms");
    assert!(GameData::load(&empty_realms).is_err());

    let bad_realm_levels = clone_real_with_edit("cultivation_realms", |v| {
        v["realms"][0]["levels"] = json!([1]);
    })
    .expect("bad_realm_levels");
    assert!(GameData::load(&bad_realm_levels).is_err());

    let empty_provs = clone_real_with_edit("world_provinces", |v| {
        v["provinces"] = json!([]);
    })
    .expect("empty_provs");
    assert!(GameData::load(&empty_provs).is_err());

    let bad_gp_kind = clone_real_with_edit("great_projects", |v| {
        v["kinds"]["broken_entry"] = json!("not_an_object");
    })
    .expect("bad_gp_kind");
    assert!(GameData::load(&bad_gp_kind).is_err());

    let neg_boss_weight = clone_real_with_edit("tribulation_bosses", |v| {
        v["bosses"][0]["weight"] = json!(-2.0);
    })
    .expect("neg_boss_weight");
    assert!(GameData::load(&neg_boss_weight).is_err());

    let str_boss_weight = clone_real_with_edit("tribulation_bosses", |v| {
        v["bosses"][0]["weight"] = json!("heavy");
    })
    .expect("str_boss_weight");
    assert!(GameData::load(&str_boss_weight).is_err());

    let neg_mat_weight = clone_real_with_edit("items_materials", |v| {
        v["materials"][0]["weight"] = json!(-1.0);
    })
    .expect("neg_mat_weight");
    assert!(GameData::load(&neg_mat_weight).is_err());
}

#[test]
fn rc16_1a_p2_07_authored_json_key_insertion_order_preserved_in_sim_data() {
    let real = real_source();
    let gd = GameData::load(&real).expect("load real");

    // world_history.legacy_tile_secrets: authored order starts with S1-1 before S10-4 (non-lexicographic).
    let legacy_keys: Vec<&str> = gd
        .world_history
        .legacy_tile_secrets
        .keys()
        .map(String::as_str)
        .collect();
    assert!(!legacy_keys.is_empty());
    let pos_s1 = legacy_keys.iter().position(|k| *k == "S1-1");
    let pos_s10 = legacy_keys.iter().position(|k| *k == "S10-4");
    assert!(
        pos_s1.is_some() && pos_s10.is_some() && pos_s1 < pos_s10,
        "expected S1-1 before S10-4 in legacy_tile_secrets, got {legacy_keys:?}"
    );

    // character_elements.elements: authored Ngũ Hành order (kim, moc, thuy, hoa, tho) is non-lexicographic.
    let elem_keys: Vec<&str> = gd
        .character_elements
        .elements
        .keys()
        .map(String::as_str)
        .collect();
    assert_eq!(elem_keys, vec!["kim", "moc", "thuy", "hoa", "tho"]);

    // creatures_linh_trung.species: authored order is preserved (not alphabetical).
    let species_map = gd
        .creatures_linh_trung
        .config
        .get("species")
        .and_then(DataVal::as_map)
        .expect("species map");
    let species_keys: Vec<&str> = species_map.keys().map(String::as_str).collect();
    let mut sorted_species = species_keys.clone();
    sorted_species.sort();
    assert_ne!(
        species_keys, sorted_species,
        "creatures_linh_trung.species must preserve authored non-lexicographic order"
    );
}

fn assert_no_doc_keys(dv: &DataVal, path: &str) {
    match dv {
        DataVal::Map(map) => {
            for (k, v) in map.iter() {
                assert!(
                    !is_doc_key(k),
                    "unexpected doc key '{k}' survived at '{path}'"
                );
                assert_no_doc_keys(v, &format!("{path}.{k}"));
            }
        }
        DataVal::List(items) => {
            for (idx, item) in items.iter().enumerate() {
                assert_no_doc_keys(item, &format!("{path}[{idx}]"));
            }
        }
        _ => {}
    }
}

#[test]
fn rc16_1a_p3_06_nested_doc_keys_and_presentation_schema_version_stripped() {
    let real = real_source();
    let gd = GameData::load(&real).expect("load real");

    for (name, map) in [
        ("combat_rules.fighter_pools", &gd.combat_rules.fighter_pools),
        ("combat_rules.fighter_gear", &gd.combat_rules.fighter_gear),
        ("combat_rules.fight_engine", &gd.combat_rules.fight_engine),
        ("combat_rules.duel", &gd.combat_rules.duel),
        ("combat_rules.beast", &gd.combat_rules.beast),
        ("presentation.audio_config", &gd.presentation.audio_config),
        (
            "presentation.dao_do_edge_styles",
            &gd.presentation.dao_do_edge_styles,
        ),
        ("presentation.dao_do_halos", &gd.presentation.dao_do_halos),
        ("presentation.sfx_recipes", &gd.presentation.sfx_recipes),
        (
            "presentation.tile_biome_art",
            &gd.presentation.tile_biome_art,
        ),
        ("presentation.ui_hud", &gd.presentation.ui_hud),
        ("presentation.ui_symbols", &gd.presentation.ui_symbols),
        ("presentation.ui_terms", &gd.presentation.ui_terms),
        ("presentation.ui_windows", &gd.presentation.ui_windows),
    ] {
        if name.starts_with("presentation.") {
            assert!(
                !map.contains_key("schema_version"),
                "{name} must not retain schema_version"
            );
        }
        for (k, v) in map.iter() {
            assert!(!is_doc_key(k), "{name} retained doc key '{k}'");
            assert_no_doc_keys(v, &format!("{name}.{k}"));
        }
    }
}

#[test]
fn rc16_1a_p3_07_meta_doc_preserved_and_l10n_case_insensitive_cache_and_tone() {
    // _meta.json _doc preserved across shards.
    let mut mem = MemoryAssetSource::new();
    mem.insert(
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
    mem.insert(
        "s/_meta.json",
        json!({ "schema_version": 1, "_doc": "master_doc" })
            .to_string()
            .into_bytes(),
    );
    mem.insert(
        "s/a.json",
        json!({ "_doc": "shard_a_doc", "items": [1] })
            .to_string()
            .into_bytes(),
    );
    mem.insert(
        "s/b.json",
        json!({ "_doc": "shard_b_doc", "items": [2] })
            .to_string()
            .into_bytes(),
    );
    let (merged, _, _) = load_logical_stem(&mem, "s").expect("load sharded s");
    assert_eq!(merged["_doc"], json!("master_doc"));

    // Mixed-case L10nOverlayLoader::load_domain shares one cache entry, canonicalizes tone_by_trait,
    // and invalidates case-insensitively.
    let real = real_source();
    let mut loader = L10nOverlayLoader::new();
    let ov_upper = loader
        .load_domain(&real, Locale::En, "NPC_DIALOGUE_LINES")
        .expect("load upper NPC_DIALOGUE_LINES");
    let tone_keys: Vec<&str> = ov_upper
        .entries
        .get("tone_by_trait")
        .and_then(DataVal::as_map)
        .expect("tone_by_trait")
        .keys()
        .map(String::as_str)
        .collect();
    assert_eq!(tone_keys.as_slice(), CANONICAL_PERSONALITY_ORDER.as_slice());
    assert_eq!(loader.cached_count(), 1);
    let _ = loader
        .load_domain(&real, Locale::En, "npc_dialogue_lines")
        .expect("cache hit lower");
    assert_eq!(loader.cached_count(), 1);
    assert!(loader.invalidate(Locale::En, "npc_dialogue_lines"));
    assert_eq!(loader.cached_count(), 0);
}

#[test]
fn rc16_1a_p3_08_default_resolve_stem_kind_uses_discover_layers_and_memory_checks_base() {
    struct CustomTwoLayerSource;
    impl AssetSource for CustomTwoLayerSource {
        fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>> {
            match logical_path {
                "demo.json" => Ok(br#"{"schema_version":1,"layer":"override"}"#.to_vec()),
                "demo/_shard_manifest.json" => Ok(
                    br#"{"schema_version":1,"format":"shard_manifest_v1","stem":"demo","merge":{},"shards":[]}"#
                        .to_vec(),
                ),
                other => Err(SimError::NotFound {
                    kind: "asset",
                    id: other.to_owned(),
                }),
            }
        }

        fn discover_layers(&self) -> SimResult<Option<Vec<AssetRootLayer>>> {
            Ok(Some(vec![
                AssetRootLayer {
                    json_files: Vec::new(),
                    shard_dirs: vec!["demo".to_owned()],
                },
                AssetRootLayer {
                    json_files: vec!["demo.json".to_owned()],
                    shard_dirs: Vec::new(),
                },
            ]))
        }
    }

    let custom = CustomTwoLayerSource;
    assert_eq!(
        custom
            .resolve_stem_kind("demo")
            .expect("custom resolve_stem_kind"),
        Some(LoadedSourceKind::Monolith)
    );

    // MemoryAssetSource::lookup must not mask a same-layer base collision behind an override.
    let mut mem = MemoryAssetSource::new();
    mem.insert("demo.json", br#"{"v":1}"#.to_vec());
    mem.insert("Demo.json", br#"{"v":2}"#.to_vec());
    mem.insert_override("demo.json", br#"{"v":3}"#.to_vec());
    assert!(matches!(
        mem.read_bytes("demo.json"),
        Err(SimError::Invariant { .. })
    ));
}

#[test]
fn rc16_1a_p3_09_f32_narrowing_overflow_rejected() {
    let bad_map_x = clone_real_with_edit("dao_do_map", |v| {
        v["nodes"][0]["x"] = json!(1e40_f64);
    })
    .expect("bad_map_x");
    assert!(GameData::load(&bad_map_x).is_err());

    let bad_trait_w = clone_real_with_edit("traits", |v| {
        v["personality"][0]["weight"] = json!(1e40_f64);
    })
    .expect("bad_trait_w");
    assert!(GameData::load(&bad_trait_w).is_err());

    let bad_quest_w = clone_real_with_edit("quest_templates", |v| {
        v["templates"][0]["weight"] = json!(1e40_f64);
    })
    .expect("bad_quest_w");
    assert!(GameData::load(&bad_quest_w).is_err());

    let bad_story_ev_w = clone_real_with_edit("events_stories", |v| {
        v["events"][0]["weight"] = json!(1e40_f64);
    })
    .expect("bad_story_ev_w");
    assert!(GameData::load(&bad_story_ev_w).is_err());

    let bad_tpl_w = clone_real_with_edit("events_templates", |v| {
        v["templates"][0]["weight"] = json!(1e40_f64);
    })
    .expect("bad_tpl_w");
    assert!(GameData::load(&bad_tpl_w).is_err());
}
