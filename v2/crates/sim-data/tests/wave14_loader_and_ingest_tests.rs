//! Wave 14 Sub-Lane `1A` regression tests for `sim-data` loader security,
//! stem validation, fail-closed ingestion, `tree_nodes` wire strictness,
//! `CastLifeScenarioDef.once_per_pair`, and canonical `tone_by_trait` ordering.

use std::io::Write;
use std::path::{Path, PathBuf};

use serde_json::{Value, json};
use sim_core::{SimError, SimResult};
use sim_data::{
    AssetSource, FsAssetSource, GameData, MemoryAssetSource, PersonRecord, REQUIRED_STEMS,
    load_logical_stem,
};

fn real_source() -> FsAssetSource {
    let manifest_dir = PathBuf::from(env!("CARGO_MANIFEST_DIR"));
    FsAssetSource::new(manifest_dir.join("../../../assets/data"), None)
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
        let dir = std::env::temp_dir().join(format!("sim_data_w14_{tag}_{}", std::process::id()));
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
fn fs_asset_source_rejects_escaping_intermediate_symlink_or_junction_even_on_missing_leaf() {
    // RC1A-P1-02 mandatory regression test.
    let tmp = TempDirGuard::new("interm_escape").expect("temp dir");
    let base = tmp.0.join("base");
    let ov = tmp.0.join("ov");
    let outside = tmp.0.join("outside");
    std::fs::create_dir_all(&base).expect("mkdir base");
    std::fs::create_dir_all(ov.join("l10n")).expect("mkdir ov/l10n");
    std::fs::create_dir_all(&outside).expect("mkdir outside");
    write_file(
        &base.join("l10n/vi/existing.json"),
        r#"{"schema_version":1}"#,
    )
    .expect("write base");

    // Link ov/l10n/vi -> outside (where missing.json and missing_sub do NOT exist).
    create_dir_link(&ov.join("l10n").join("vi"), &outside).expect("create l10n/vi link");
    // Link ov/esc -> outside (where _shard_manifest.json does NOT exist).
    create_dir_link(&ov.join("esc"), &outside).expect("create esc link");

    let src = FsAssetSource::new(&base, Some(ov));
    assert!(matches!(
        src.try_exists("l10n/vi/missing.json"),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        src.try_exists_in_override("l10n/vi/missing.json"),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        src.read_bytes("l10n/vi/missing.json"),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        src.list_json_files("l10n/vi/missing_sub"),
        Err(SimError::Invariant { .. })
    ));
    assert!(matches!(
        src.resolve_stem_kind("esc"),
        Err(SimError::Invariant { .. })
    ));
}

#[test]
fn resolve_stem_kind_and_load_logical_stem_reject_traversal_drive_and_win32_reserved_stems() {
    // RC1A-P1-03 mandatory regression test.
    let tmp = TempDirGuard::new("bad_stems").expect("temp dir");
    let base = tmp.0.join("base");
    write_file(
        &base.join("foo/_shard_manifest.json"),
        r#"{"schema_version":1,"format":"shard_manifest_v1","stem":"foo","merge":{"a":"concat_list"},"shards":["p1.json"]}"#,
    )
    .expect("write foo manifest");
    write_file(&base.join("foo/p1.json"), r#"{"a":[1]}"#).expect("write foo shard");

    let fs_src = FsAssetSource::new(&base, None);
    let mut mem_src = MemoryAssetSource::new();
    mem_src.insert(
        "foo/_shard_manifest.json",
        br#"{"schema_version":1}"#.to_vec(),
    );

    for bad in [
        "../outside",
        "C:/Windows/win",
        "foo.",
        "foo ",
        "CON",
        "NUL",
        "a/b",
        "",
    ] {
        assert!(
            matches!(
                fs_src.resolve_stem_kind(bad),
                Err(SimError::InvalidRequest { .. })
            ),
            "fs resolve_stem_kind must reject '{bad}'"
        );
        assert!(
            matches!(
                mem_src.resolve_stem_kind(bad),
                Err(SimError::InvalidRequest { .. })
            ),
            "mem resolve_stem_kind must reject '{bad}'"
        );
        assert!(
            matches!(
                load_logical_stem(&fs_src, bad),
                Err(SimError::InvalidRequest { .. })
            ),
            "fs load_logical_stem must reject '{bad}'"
        );
        assert!(
            matches!(
                load_logical_stem(&mem_src, bad),
                Err(SimError::InvalidRequest { .. })
            ),
            "mem load_logical_stem must reject '{bad}'"
        );
    }
    assert!(
        fs_src
            .resolve_stem_kind("foo")
            .expect("valid foo")
            .is_some()
    );
}

#[test]
fn dao_nodes_pack_rejects_malformed_facet_mod_row_kind_and_invalid_start_id() {
    // RC1A-P2-03 + RC1A-P3-07.
    let bad_facet = clone_real_with_edit("dao", |v| {
        v["ways"][0]["nodes_pack"] = json!("0,0,s,abc,0\tLabel");
        v["ways"][0]["edges_pack"] = json!("");
        v["ways"][0]["node_count"] = json!(1);
        v["ways"][0]["edge_count"] = json!(0);
        v["ways"][0]["start_id"] = json!(0);
    })
    .expect("clone bad_facet");
    assert!(GameData::load(&bad_facet).is_err());

    let bad_mod_row = clone_real_with_edit("dao", |v| {
        v["ways"][0]["nodes_pack"] = json!("0,0,s,,70000\tLabel");
        v["ways"][0]["edges_pack"] = json!("");
        v["ways"][0]["node_count"] = json!(1);
        v["ways"][0]["edge_count"] = json!(0);
        v["ways"][0]["start_id"] = json!(0);
    })
    .expect("clone bad_mod_row");
    assert!(GameData::load(&bad_mod_row).is_err());

    let bad_kind = clone_real_with_edit("dao", |v| {
        v["ways"][0]["nodes_pack"] = json!("0,0,,\tLabel");
        v["ways"][0]["edges_pack"] = json!("");
        v["ways"][0]["node_count"] = json!(1);
        v["ways"][0]["edge_count"] = json!(0);
        v["ways"][0]["start_id"] = json!(0);
    })
    .expect("clone bad_kind");
    assert!(GameData::load(&bad_kind).is_err());

    let bad_start_id = clone_real_with_edit("dao", |v| {
        v["ways"][0]["start_id"] = json!(-1);
    })
    .expect("clone bad_start_id");
    assert!(GameData::load(&bad_start_id).is_err());

    // RC1A-P3-07: omitted node_count/edge_count default to parsed lengths.
    let omitted_counts = clone_real_with_edit("dao", |v| {
        let obj = v["ways"][0].as_object_mut().expect("way obj");
        obj.remove("node_count");
        obj.remove("edge_count");
    })
    .expect("clone omitted_counts");
    let gd = GameData::load(&omitted_counts).expect("load omitted counts");
    let (_, _, way) = gd.dao_ways.iter().next().expect("first way");
    assert_eq!(way.node_count as usize, way.nodes.len());
    assert_eq!(way.edge_count as usize, way.edges.len());
    assert!(way.node_count > 0);
}

#[test]
fn cast_ratings_and_social_ages_reject_malformed_types_and_enforce_bounds() {
    // RC1A-P2-04.
    let bad_cr_base = clone_real_with_edit("cast_ratings", |v| {
        let k = v["entries"]
            .as_object()
            .expect("entries")
            .keys()
            .next()
            .expect("first")
            .clone();
        v["entries"][k]["base"] = json!("not-a-number");
    })
    .expect("clone bad_cr_base");
    assert!(GameData::load(&bad_cr_base).is_err());

    let bad_cr_realm = clone_real_with_edit("cast_ratings", |v| {
        let k = v["entries"]
            .as_object()
            .expect("entries")
            .keys()
            .next()
            .expect("first")
            .clone();
        v["entries"][k]["realm"] = json!(-1);
    })
    .expect("clone bad_cr_realm");
    assert!(GameData::load(&bad_cr_realm).is_err());

    let bad_cr_entries = clone_real_with_edit("cast_ratings", |v| {
        v["entries"] = json!([]);
    })
    .expect("clone bad_cr_entries");
    assert!(GameData::load(&bad_cr_entries).is_err());

    let bad_bounds_len3 = clone_real_with_edit("npc_agency", |v| {
        v["tier_cadence_bounds"]["1"] = json!([1, 4, 9]);
    })
    .expect("clone bad_bounds_len3");
    assert!(GameData::load(&bad_bounds_len3).is_err());

    let bad_unbounded_tier = clone_real_with_edit("npc_agency", |v| {
        v["tier_cadence"]["unlisted_tier"] = json!(99);
    })
    .expect("clone bad_unbounded_tier");
    assert!(GameData::load(&bad_unbounded_tier).is_err());

    let bad_amb_realm = clone_real_with_edit("npc_agency", |v| {
        v["ambitions"][0]["realm_max"] = json!(9);
    })
    .expect("clone bad_amb_realm");
    assert!(GameData::load(&bad_amb_realm).is_err());

    let bad_arcs_cfg = clone_real_with_edit("npc_emergent_arcs", |v| {
        v["config"] = json!([]);
    })
    .expect("clone bad_arcs_cfg");
    assert!(GameData::load(&bad_arcs_cfg).is_err());

    let bad_ages_arch = clone_real_with_edit("dynamic_ages", |v| {
        v["archetypes"] = json!({});
    })
    .expect("clone bad_ages_arch");
    assert!(GameData::load(&bad_ages_arch).is_err());
}

#[test]
fn required_gameplay_stems_reject_missing_primary_collections() {
    // RC1A-P2-05.
    for (stem, field) in [
        ("combat_library", "arts"),
        ("combat_library", "items"),
        ("combat_library", "bases"),
        ("world_continent", "regions"),
        ("world_continent", "places"),
        ("vfx_recipes", "arts"),
        ("world_history", "people"),
        ("world_history", "sects"),
        ("world_place_lore", "places"),
        ("items_sets", "sets"),
        ("items_recipes", "recipes"),
        ("traits", "personality"),
        ("dao_do_capabilities", "capabilities"),
        ("meta_achievements", "achievements"),
        ("great_projects", "kinds"),
        ("npc_emergent_arcs", "families"),
        ("cast_life_events", "scenarios"),
    ] {
        let broken = clone_real_with_edit(stem, |v| {
            v.as_object_mut().expect("obj").remove(field);
        })
        .expect("clone stem");
        assert!(
            GameData::load(&broken).is_err(),
            "{stem}.{field} removal must fail closed"
        );
    }
}

#[test]
fn default_exists_in_override_and_memory_cross_case_dual_existence() {
    // RC1A-P3-06.
    struct BaseOnlySource;
    impl AssetSource for BaseOnlySource {
        fn read_bytes(&self, logical_path: &str) -> SimResult<Vec<u8>> {
            if logical_path == "a.json" {
                Ok(b"{}".to_vec())
            } else {
                Err(SimError::NotFound {
                    kind: "asset",
                    id: logical_path.to_owned(),
                })
            }
        }
    }
    let src = BaseOnlySource;
    assert!(src.exists("a.json"));
    assert!(!src.exists_in_override("a.json"));
    assert!(!src.try_exists_in_override("a.json").expect("no error"));

    let mut mem = MemoryAssetSource::new();
    mem.insert("Foo.json", br#"{"schema_version":1}"#.to_vec());
    mem.insert(
        "foo/_shard_manifest.json",
        br#"{"schema_version":1}"#.to_vec(),
    );
    assert!(matches!(
        mem.resolve_stem_kind("foo"),
        Err(SimError::Invariant { .. })
    ));
}

#[test]
fn tree_nodes_wire_rejects_non_canonical_one_byte_blobs() {
    // RC1A-P3-08 / IC-W14-M1-INT-01: test PersonRecord's binary tree_nodes_wire deserializer.
    use serde::Deserialize;
    use serde::de::{self, Deserializer, MapAccess, Visitor};

    struct BytesVal<'a>(&'a [u8]);
    impl<'de> Deserializer<'de> for BytesVal<'de> {
        type Error = de::value::Error;
        fn is_human_readable(&self) -> bool {
            false
        }
        fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Self::Error> {
            visitor.visit_bytes(self.0)
        }
        fn deserialize_bytes<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Self::Error> {
            visitor.visit_bytes(self.0)
        }
        serde::forward_to_deserialize_any! {
            bool i8 i16 i32 i64 u8 u16 u32 u64 f32 f64 char str string byte_buf
            option unit unit_struct newtype_struct seq tuple tuple_struct map struct
            enum identifier ignored_any
        }
    }

    struct SingleFieldMap<'a> {
        key: Option<&'static str>,
        val: &'a [u8],
    }
    impl<'de> MapAccess<'de> for SingleFieldMap<'de> {
        type Error = de::value::Error;
        fn next_key_seed<K: de::DeserializeSeed<'de>>(
            &mut self,
            seed: K,
        ) -> Result<Option<K::Value>, Self::Error> {
            match self.key.take() {
                Some(k) => seed
                    .deserialize(de::value::StrDeserializer::new(k))
                    .map(Some),
                None => Ok(None),
            }
        }
        fn next_value_seed<V: de::DeserializeSeed<'de>>(
            &mut self,
            seed: V,
        ) -> Result<V::Value, Self::Error> {
            seed.deserialize(BytesVal(self.val))
        }
    }

    struct BinPersonMap<'a>(&'a [u8]);
    impl<'de> Deserializer<'de> for BinPersonMap<'de> {
        type Error = de::value::Error;
        fn is_human_readable(&self) -> bool {
            false
        }
        fn deserialize_any<V: Visitor<'de>>(self, visitor: V) -> Result<V::Value, Self::Error> {
            visitor.visit_map(SingleFieldMap {
                key: Some("tree_nodes"),
                val: self.0,
            })
        }
        serde::forward_to_deserialize_any! {
            bool i8 i16 i32 i64 u8 u16 u32 u64 f32 f64 char str string bytes byte_buf
            option unit unit_struct newtype_struct seq tuple tuple_struct map struct
            enum identifier ignored_any
        }
    }

    for tag in [0u8, 1u8] {
        let blob = [tag];
        let err = PersonRecord::deserialize(BinPersonMap(&blob));
        assert!(err.is_err(), "1-byte tree_nodes blob [{tag}] must fail");
    }
    // Canonical 0-byte blob decodes cleanly to empty Vec.
    let decoded = PersonRecord::deserialize(BinPersonMap(&[])).expect("empty blob ok");
    assert!(decoded.tree_nodes.is_empty());
    // Valid u16 blob [0, 5, 0] decodes cleanly to [5].
    let valid_u16 = [0u8, 5, 0];
    let decoded_u16 = PersonRecord::deserialize(BinPersonMap(&valid_u16)).expect("u16 blob ok");
    assert_eq!(decoded_u16.tree_nodes, vec![5]);
}

#[test]
fn schema_summary_once_per_pair_and_canonical_tone_by_trait_order() {
    // RC1A-P2-06, RC1A-P3-10, IC-W14-M1-INT-02.
    let src = real_source();
    let gd = GameData::load(&src).expect("load real GameData");

    // RC1A-P2-06: schema summary active_files is a map keyed by stem (matches GameData).
    let summary = gd.schema_summary();
    assert_eq!(summary.active_file_count, gd.active_files.len());
    assert!(summary.active_files.contains_key("traits"));
    let schema = schemars::schema_for!(GameData);
    let schema_json = serde_json::to_value(&schema).expect("schema json");
    assert_eq!(
        schema_json["properties"]["active_files"]["type"],
        json!("object")
    );

    // IC-W14-M1-INT-02: tone_by_trait follows traits.json["personality"] catalogue order
    // (starting with brave, cautious, calm — NOT alphabetical ambitious, arbitrary, arrogant).
    let expected_personality_order: Vec<String> = gd
        .traits
        .iter()
        .filter(|(_, _, t)| t.category == "personality")
        .map(|(_, _, t)| t.id.clone())
        .filter(|id| gd.npc_dialogue_lines.tone_by_trait.contains_key(id))
        .collect();
    let actual_tone_keys: Vec<String> = gd
        .npc_dialogue_lines
        .tone_by_trait
        .keys()
        .take(expected_personality_order.len())
        .cloned()
        .collect();
    assert_eq!(actual_tone_keys, expected_personality_order);
    assert_eq!(
        actual_tone_keys.first().map(String::as_str),
        Some("brave"),
        "traits.json personality order must start with 'brave', not alphabetical 'ambitious'"
    );

    // RC1A-P3-10: CastLifeScenarioDef.once_per_pair parses cleanly from JSON.
    let edited = clone_real_with_edit("cast_life_events", |v| {
        v["scenarios"][0]["once_per_pair"] = json!(true);
    })
    .expect("clone cast_life_events");
    let gd2 = GameData::load(&edited).expect("load edited cast_life_events");
    let (_, _, first_scen) = gd2
        .cast_life_events
        .scenarios
        .iter()
        .next()
        .expect("first scenario");
    assert!(first_scen.once_per_pair);
}
