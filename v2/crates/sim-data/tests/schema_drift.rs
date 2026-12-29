//! Read-only equality guard verifying `v2/schemas/*.schema.json` stay in sync
//! with live `schemars::schema_for!` output (`T-128` / `RC-089`).

use std::path::PathBuf;

use serde_json::{Value, json};
use sim_data::{ActiveFileSummary, AssetSource, FsAssetSource, GameData, WMetaAnchors};

fn schemas_dir() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../schemas")
}

fn render_schema_text(schema: &schemars::Schema) -> Result<String, serde_json::Error> {
    let body = serde_json::to_string_pretty(schema)?;
    Ok(format!("{body}\n"))
}

#[test]
fn tracked_schemas_match_live_schemars_output_read_only() {
    let source = FsAssetSource::new(schemas_dir(), None);

    let expected: [(&str, schemars::Schema); 3] = [
        (
            "active_file_summary.schema.json",
            schemars::schema_for!(ActiveFileSummary),
        ),
        ("game_data.schema.json", schemars::schema_for!(GameData)),
        (
            "w_meta_anchors.schema.json",
            schemars::schema_for!(WMetaAnchors),
        ),
    ];

    let mut actual_files = source
        .list_json_files("")
        .expect("list JSON files under v2/schemas/");
    actual_files.sort();
    let expected_files: Vec<String> = expected
        .iter()
        .map(|(name, _)| (*name).to_owned())
        .collect();
    assert_eq!(
        actual_files, expected_files,
        "v2/schemas/ JSON file set drifted from live schemars exports"
    );

    for (file_name, schema) in expected {
        let tracked_bytes = source
            .read_bytes(file_name)
            .unwrap_or_else(|err| panic!("missing tracked v2/schemas/{file_name}: {err}"));
        let tracked_raw = String::from_utf8(tracked_bytes)
            .unwrap_or_else(|err| panic!("v2/schemas/{file_name} is not valid UTF-8: {err}"));
        assert!(
            !tracked_raw.contains('\r'),
            "v2/schemas/{file_name} must use strict LF line endings (found CR)"
        );
        let expected_text = render_schema_text(&schema).expect("serialize schema");

        let tracked_val: Value = serde_json::from_str(&tracked_raw)
            .unwrap_or_else(|err| panic!("v2/schemas/{file_name} is invalid JSON: {err}"));
        let expected_val: Value =
            serde_json::to_value(&schema).expect("convert schema to serde_json::Value");

        assert_eq!(
            tracked_val, expected_val,
            "v2/schemas/{file_name} drifted from live schemars::schema_for!; \
             regenerate with `cargo run --manifest-path v2/Cargo.toml -p sim-cli -- export-schemas --out v2/schemas`"
        );
        assert_eq!(
            tracked_raw, expected_text,
            "v2/schemas/{file_name} formatting drifted from `sim-cli export-schemas` canonical output"
        );
    }

    // Regression anchor for RC-089: `GameData.active_files` is a map (`object`), never `array`.
    let gd_bytes = source
        .read_bytes("game_data.schema.json")
        .expect("read game_data.schema.json");
    let gd_val: Value = serde_json::from_slice(&gd_bytes).expect("parse game_data.schema.json");
    assert_eq!(
        gd_val["properties"]["active_files"]["type"],
        json!("object"),
        "game_data.schema.json must declare active_files as an object map"
    );
}
