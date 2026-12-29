//! Wave 0a Spike S4 verification: `ts-rs` export, `TTD2` roundtrip, and fuzz guards.

use std::collections::BTreeMap;
use std::io::{Read, Write};
use std::path::PathBuf;

use lz4_flex::frame::{FrameDecoder, FrameEncoder};
use proptest::prelude::*;
use serde::Deserialize;
use serde_json::Value;
use sha2::{Digest, Sha256};
use sim_api::{AutoPauseConfig, FrontendBlock, Reply, TravelerFilter, TravelerScope};
use sim_core::SimError;
use sim_session::{
    MAX_MSGPACK_DEPTH, MAX_TTD2_FILE_BYTES, MAX_TTD2_RAW_BYTES, SaveMeta, SavePayload, SimHost,
    TTD2_FORMAT_VERSION, TTD2_HEADER_LEN, TTD2_MAGIC, decode_ttd2, encode_ttd2, encode_ttd2_raw,
};

fn sample_meta() -> SaveMeta {
    SaveMeta {
        schema_version: 1,
        year: 1200,
        season: 200,
        seed: "20261223".to_owned(),
        label: "Y200 Spike".to_owned(),
    }
}

fn sample_payload() -> SavePayload {
    let mut focus_baselines = BTreeMap::new();
    focus_baselines.insert("p42".to_owned(), "high".to_owned());
    SavePayload {
        season: 200,
        seed: "20261223".to_owned(),
        rng_state: "9876543210987654321".to_owned(),
        def_strings: vec!["realm_kim_dan".to_owned(), "item_linh_kiem".to_owned()],
        frontend: FrontendBlock {
            outliner_pins: vec!["p42".to_owned()],
            focus_baselines,
            once_per_bottleneck: true,
            once_per_lifespan: false,
            observer_last_run_speed: "2x".to_owned(),
            observer_auto_pause: AutoPauseConfig::default(),
            observer_drawer_open: true,
            map_traveler_filter: TravelerFilter {
                mortal: TravelerScope::Off,
                observer: TravelerScope::All,
            },
            observer_map_lens: "sect_realms".to_owned(),
            ..FrontendBlock::default()
        },
    }
}

struct TempDirGuard(PathBuf);

impl Drop for TempDirGuard {
    fn drop(&mut self) {
        let _ = std::fs::remove_dir_all(&self.0);
    }
}

#[allow(clippy::disallowed_methods)]
fn collect_ts_tree(root: &std::path::Path) -> std::io::Result<BTreeMap<String, Vec<u8>>> {
    fn visit(
        base: &std::path::Path,
        cur: &std::path::Path,
        out: &mut BTreeMap<String, Vec<u8>>,
    ) -> std::io::Result<()> {
        let mut entries: Vec<_> = std::fs::read_dir(cur)?.collect::<std::io::Result<_>>()?;
        entries.sort_by_key(|e| e.file_name());
        for entry in entries {
            let path = entry.path();
            if path.is_dir() {
                visit(base, &path, out)?;
            } else if path.is_file() {
                let rel = path
                    .strip_prefix(base)
                    .map_err(std::io::Error::other)?
                    .to_string_lossy()
                    .replace('\\', "/");
                let bytes = std::fs::read(&path)?;
                out.insert(rel, bytes);
            }
        }
        Ok(())
    }
    let mut out = BTreeMap::new();
    visit(root, root, &mut out)?;
    Ok(out)
}

#[test]
#[allow(clippy::disallowed_methods)]
fn ts_rs_exports_clean_bindings_to_bridge_types() {
    let workspace_root = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../..")
        .canonicalize()
        .expect("workspace root");
    let tracked_dir = workspace_root.join("packages/bridge-types/src/generated");
    let fix_script =
        workspace_root.join("packages/bridge-types/scripts/fix_generated_extensions.mjs");
    assert!(
        fix_script.is_file(),
        "expected extension rewriter at {}",
        fix_script.display()
    );

    let tmp_root = std::env::temp_dir().join(format!("ttd_spike_s4_ts_rs_{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&tmp_root);
    let _guard = TempDirGuard(tmp_root.clone());

    let tmp_gen = tmp_root.join("src").join("generated");
    let tmp_scripts = tmp_root.join("scripts");
    std::fs::create_dir_all(&tmp_gen).expect("create temp generated dir");
    std::fs::create_dir_all(&tmp_scripts).expect("create temp scripts dir");

    sim_api::export_all_bindings_to(&tmp_gen).expect("ts-rs export_all_bindings_to failed");

    let tmp_fix_script = tmp_scripts.join("fix_generated_extensions.mjs");
    std::fs::copy(&fix_script, &tmp_fix_script).expect("copy fix_generated_extensions.mjs");
    let fix_out = std::process::Command::new("node")
        .arg(&tmp_fix_script)
        .current_dir(&tmp_root)
        .output()
        .expect("run node fix_generated_extensions.mjs on temp export");
    assert!(
        fix_out.status.success(),
        "fix_generated_extensions.mjs failed (status={}):\nstdout: {}\nstderr: {}",
        fix_out.status,
        String::from_utf8_lossy(&fix_out.stdout),
        String::from_utf8_lossy(&fix_out.stderr),
    );

    for file in [
        "Command.ts",
        "ViewReq.ts",
        "WireRequest.ts",
        "Reply.ts",
        "FrontendBlock.ts",
        "AutoPauseConfig.ts",
        "TravelerFilter.ts",
        "TravelerScope.ts",
        "AudioCue.ts",
        "Breakdown.ts",
        "BreakdownStep.ts",
        "U64Str.ts",
    ] {
        let path = tmp_gen.join(file);
        assert!(
            path.is_file(),
            "expected generated binding at {}",
            path.display()
        );
        let text = std::fs::read_to_string(&path).expect("read generated ts");
        assert!(
            !text.contains("bigint"),
            "generated {file} leaked bigint:\n{text}"
        );
    }

    let command_ts = std::fs::read_to_string(tmp_gen.join("Command.ts")).expect("read Command.ts");
    assert!(
        command_ts.contains("| null"),
        "Command.ts should map Option<T> to T | null:\n{command_ts}"
    );
    assert!(
        command_ts.contains(r#""kind""#),
        "Command.ts should be tagged by kind:\n{command_ts}"
    );

    // Strictly read-only byte-for-byte comparison against tracked bridge-types/src/generated/.
    let expected = collect_ts_tree(&tmp_gen).expect("collect temp generated ts tree");
    let actual = collect_ts_tree(&tracked_dir).expect("collect tracked generated ts tree");
    let expected_keys: Vec<&String> = expected.keys().collect();
    let actual_keys: Vec<&String> = actual.keys().collect();
    assert_eq!(
        actual_keys, expected_keys,
        "tracked bridge-types/src/generated/ file set drifted from live ts-rs export"
    );
    for (rel, exp_bytes) in &expected {
        let act_bytes = &actual[rel];
        assert_eq!(
            act_bytes, exp_bytes,
            "tracked bridge-types/src/generated/{rel} drifted from read-only ts-rs + fix_generated_extensions export"
        );
    }
}

#[test]
fn ttd2_roundtrip_and_host_post_work() {
    let meta = sample_meta();
    let payload = sample_payload();
    let archive = encode_ttd2(&meta, &payload).expect("encode_ttd2");
    let (decoded_meta, decoded_payload) = decode_ttd2(&archive).expect("decode_ttd2");
    assert_eq!(decoded_meta, meta);
    assert_eq!(decoded_payload, payload);

    let mut host = SimHost::new(12345);
    let reply_bytes =
        host.post(br#"{"kind":"command","command":{"kind":"ping","nonce":"s4"},"locale":"en"}"#);
    let reply: Reply = serde_json::from_slice(&reply_bytes).expect("decode pong");
    assert!(matches!(reply, Reply::Pong { nonce: Some(n), .. } if n == "s4"));

    let step_bytes = host.step();
    let step_val: Value = serde_json::from_slice(&step_bytes).expect("decode step");
    assert_eq!(step_val["kind"], "hud_summary");
    assert_eq!(step_val["season"], 2);
}

#[test]
fn ttd2_rejects_truncated_and_corrupted_archives() {
    let archive = encode_ttd2(&sample_meta(), &sample_payload()).expect("encode");

    for cut in [
        0,
        3,
        10,
        TTD2_HEADER_LEN - 1,
        TTD2_HEADER_LEN + 2,
        archive.len() - 1,
    ] {
        let err = decode_ttd2(&archive[..cut]).expect_err("truncated archive must fail");
        assert!(matches!(err, SimError::SaveCorrupt { .. }));
    }

    // Flip a bit in the compressed body: SHA-256 verification must reject before decode.
    let mut flipped = archive.clone();
    let last = flipped.len() - 1;
    flipped[last] ^= 0x01;
    let err = decode_ttd2(&flipped).expect_err("bit-flipped body must fail checksum");
    assert!(
        matches!(&err, SimError::SaveCorrupt { reason } if reason.contains("SHA-256")),
        "unexpected error: {err:?}"
    );
}

#[test]
fn ttd2_rejects_forged_raw_len_and_file_size_bombs() {
    let meta = sample_meta();
    let meta_json = serde_json::to_vec(&meta).expect("meta json");

    // Forged huge raw_len exceeding 256 MiB cap.
    let mut archive = encode_ttd2(&meta, &sample_payload()).expect("encode");
    let over_cap = MAX_TTD2_RAW_BYTES + 1;
    archive[10..14].copy_from_slice(&over_cap.to_le_bytes());
    let err = decode_ttd2(&archive).expect_err("raw_len > 256 MiB must fail");
    assert!(matches!(err, SimError::SaveCorrupt { .. }));

    // Forged tiny raw_len with valid SHA-256 over a larger decompressed body (expansion bomb).
    let big_raw = vec![0x00u8; 4096];
    let mut compressed = Vec::new();
    {
        let mut enc = FrameEncoder::new(&mut compressed);
        enc.write_all(&big_raw).expect("write bomb");
        enc.finish().expect("finish bomb");
    }
    let digest = Sha256::digest(&compressed);
    let mut bomb = Vec::new();
    bomb.extend_from_slice(b"TTD2");
    bomb.extend_from_slice(&1u16.to_le_bytes());
    bomb.extend_from_slice(&(meta_json.len() as u32).to_le_bytes());
    bomb.extend_from_slice(&16u32.to_le_bytes()); // lied: claims 16 bytes, decompresses to 4096
    bomb.extend_from_slice(&digest);
    bomb.extend_from_slice(&meta_json);
    bomb.extend_from_slice(&compressed);

    let err = decode_ttd2(&bomb).expect_err("expansion bomb must fail");
    assert!(
        matches!(&err, SimError::SaveCorrupt { reason } if reason.contains("exceeded declared raw_len")),
        "unexpected error: {err:?}"
    );

    // Oversized archive exceeding 64 MiB cap.
    let oversized = vec![0u8; MAX_TTD2_FILE_BYTES + 1];
    let err = decode_ttd2(&oversized).expect_err("oversized file must fail");
    assert!(matches!(err, SimError::SaveCorrupt { .. }));
}

#[test]
fn ttd2_rejects_msgpack_nesting_deeper_than_128() {
    // 140 nested 1-element MessagePack arrays (0x91) wrapping fixint 0 (0x00).
    let mut nested = vec![0x91u8; 140];
    nested.push(0x00);
    let archive = encode_ttd2_raw(&sample_meta(), &nested).expect("wrap deep msgpack");
    let err = decode_ttd2(&archive).expect_err("deep nesting > 128 must fail");
    assert!(
        matches!(err, SimError::SaveCorrupt { .. }),
        "unexpected error: {err:?}"
    );
}

fn decode_ttd2_value(bytes: &[u8]) -> (SaveMeta, Value) {
    assert!(bytes.len() <= MAX_TTD2_FILE_BYTES, "archive exceeds 64 MiB");
    assert!(bytes.len() >= TTD2_HEADER_LEN, "truncated TTD2 header");
    assert_eq!(&bytes[0..4], TTD2_MAGIC, "invalid TTD2 magic");
    let format = u16::from_le_bytes([bytes[4], bytes[5]]);
    assert_eq!(format, TTD2_FORMAT_VERSION, "unexpected TTD2 format");
    let meta_len = u32::from_le_bytes([bytes[6], bytes[7], bytes[8], bytes[9]]) as usize;
    let raw_len = u32::from_le_bytes([bytes[10], bytes[11], bytes[12], bytes[13]]);
    assert!(raw_len <= MAX_TTD2_RAW_BYTES, "raw_len exceeds 256 MiB");
    let meta_end = TTD2_HEADER_LEN + meta_len;
    assert!(meta_end < bytes.len(), "truncated metadata or empty body");

    let expected_hash = &bytes[14..46];
    let meta_slice = &bytes[TTD2_HEADER_LEN..meta_end];
    let compressed = &bytes[meta_end..];
    let actual_hash = Sha256::digest(compressed);
    assert_eq!(
        actual_hash.as_slice(),
        expected_hash,
        "TTD2 SHA-256 mismatch"
    );

    let meta: SaveMeta = serde_json::from_slice(meta_slice).expect("decode meta JSON");
    let limit = u64::from(raw_len).saturating_add(1);
    let mut bounded = FrameDecoder::new(compressed).take(limit);
    let mut raw = Vec::new();
    bounded.read_to_end(&mut raw).expect("lz4 frame decode");
    assert_eq!(raw.len() as u64, u64::from(raw_len), "raw_len mismatch");

    let mut de = rmp_serde::Deserializer::from_read_ref(&raw);
    de.set_max_depth(MAX_MSGPACK_DEPTH);
    let value = Value::deserialize(&mut de).expect("msgpack decode Value");
    (meta, value)
}

#[test]
#[allow(clippy::disallowed_types, clippy::disallowed_methods)]
fn ttd2_y200_prestate_lz4_roundtrip_benchmark() {
    let fixture_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("fixtures")
        .join("y200_prestate.json");
    let json_bytes = std::fs::read(&fixture_path).expect("read y200_prestate.json");
    let original: Value = serde_json::from_slice(&json_bytes).expect("parse y200_prestate.json");
    let meta = sample_meta();

    let t_enc = std::time::Instant::now();
    let raw_msgpack = rmp_serde::encode::to_vec_named(&original).expect("msgpack encode y200");
    let archive = encode_ttd2_raw(&meta, &raw_msgpack).expect("encode_ttd2_raw y200");
    let encode_ms = t_enc.elapsed().as_secs_f64() * 1000.0;

    let t_dec = std::time::Instant::now();
    let (decoded_meta, decoded_val) = decode_ttd2_value(&archive);
    let decode_ms = t_dec.elapsed().as_secs_f64() * 1000.0;

    assert_eq!(decoded_meta, meta);
    assert_eq!(
        decoded_val, original,
        "Y200 TTD2 roundtrip JSON value mismatch"
    );

    let reserialized = serde_json::to_vec(&decoded_val).expect("reserialize decoded y200");
    let canonical_orig = serde_json::to_vec(&original).expect("canonicalize original y200");
    assert_eq!(
        reserialized, canonical_orig,
        "Y200 TTD2 roundtrip canonical JSON bytes mismatch"
    );

    let profile = if cfg!(debug_assertions) {
        "dev"
    } else {
        "release"
    };
    eprintln!(
        "TTD2_Y200_BENCH profile={profile} json_bytes={} msgpack_bytes={} compressed_bytes={} encode_ms={encode_ms:.3} decode_ms={decode_ms:.3} under_100ms_encode={} under_100ms_decode={}",
        json_bytes.len(),
        raw_msgpack.len(),
        archive.len(),
        encode_ms <= 100.0,
        decode_ms <= 100.0,
    );
}

proptest! {
    #[test]
    fn ttd2_never_panics_on_arbitrary_bytes(data in proptest::collection::vec(any::<u8>(), 0..512)) {
        let res = decode_ttd2(&data);
        prop_assert!(res.is_err());
    }
}
