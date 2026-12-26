//! Pure-Rust streaming SHA-256 verification for `.ttd2` saves prior to exit / Steam Cloud sync.
//!
//! Uses zero external crypto crates and zero `std::fs::read` / `std::fs::write` calls so
//! `napi-steam` remains dependency-minimal and strictly compliant with `v2/clippy.toml`.

use std::fs::{self, File};
use std::io::{ErrorKind, Read};
use std::path::Path;

use napi_derive::napi;

use crate::meta_json::is_valid_save_meta_json;
use crate::sha256::Sha256;

/// Magic prefix of every valid `TTD2` save file (Blueprint §2.6).
pub const TTD2_MAGIC: &[u8; 4] = b"TTD2";
/// LZ4 frame magic bytes required at the start of every `TTD2` compressed body.
pub const LZ4_FRAME_MAGIC: &[u8; 4] = &[0x04, 0x22, 0x4D, 0x18];
/// Supported `TTD2` binary header format version.
pub const TTD2_FORMAT_VERSION: u16 = 1;
/// Minimum header length: 4 magic + 2 format + 4 meta_len + 4 raw_len + 32 SHA-256.
pub const TTD2_MIN_HEADER_BYTES: u64 = 46;
/// Maximum allowed total `TTD2` file size (`64 MiB`).
pub const MAX_TTD2_FILE_BYTES: u64 = 64 * 1024 * 1024;
/// Maximum allowed uncompressed metadata JSON size (`4 MiB`).
pub const MAX_TTD2_META_BYTES: u64 = 4 * 1024 * 1024;
/// Maximum allowed uncompressed MessagePack payload size (`256 MiB`).
pub const MAX_TTD2_RAW_BYTES: u32 = 256 * 1024 * 1024;
/// Streaming buffer size for SHA-256 computation (64 KiB).
const HASH_BUF_BYTES: usize = 64 * 1024;

/// Per-file SHA-256 & header integrity record returned by [`steam_cloud_verify_and_sync`].
#[napi(object)]
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CloudSaveDigest {
    /// File name within `saves_dir` (e.g. `slot_1.ttd2`).
    pub file_name: String,
    /// On-disk byte size as a decimal string to avoid JS 53-bit truncation.
    pub size_bytes: String,
    /// Lowercase hex SHA-256 digest of the file contents.
    pub sha256_hex: String,
    /// `true` when the file is non-empty, >= 46 bytes, and starts with `TTD2`.
    pub valid_header: bool,
    /// `true` when the file looks blank, zero-filled, or truncated (unsafe for Steam Cloud).
    pub rejected_blank: bool,
    /// `true` when reading the file hit a transient I/O error (valid file must NOT be quarantined).
    pub io_error: bool,
}

/// Summary returned by [`steam_cloud_verify_and_sync`].
#[napi(object)]
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CloudSyncReport {
    /// `true` when zero invalid/blank `.ttd2` saves were detected.
    pub ok: bool,
    /// `true` when Steam Cloud is unavailable (offline / NullSteam fallback).
    pub offline: bool,
    /// `true` when Steam Cloud is enabled for both app and account.
    pub cloud_enabled: bool,
    /// Directory scanned for `.ttd2` saves.
    pub saves_dir: String,
    /// Number of valid `.ttd2` saves verified.
    pub verified_count: u32,
    /// Number of blank, truncated, or corrupt-header `.ttd2` saves flagged.
    pub rejected_count: u32,
    /// Deterministic SHA-256 over the sorted valid `(file_name, size_bytes, sha256_hex)` entries.
    pub manifest_sha256: String,
    /// Per-file verification records sorted by `file_name`.
    pub entries: Vec<CloudSaveDigest>,
    /// Diagnostic explanation when offline, skipped, or rejecting corrupt files.
    pub reason: Option<String>,
}

fn inspect_save_file(file_name: String, path: &Path) -> std::io::Result<CloudSaveDigest> {
    let file = File::open(path)?;
    let initial_len = file.metadata()?.len();
    if initial_len > MAX_TTD2_FILE_BYTES {
        return Ok(CloudSaveDigest {
            file_name,
            size_bytes: initial_len.to_string(),
            sha256_hex: String::new(),
            valid_header: false,
            rejected_blank: true,
            io_error: false,
        });
    }

    let mut file = file;
    let mut file_hasher = Sha256::new();
    let mut body_hasher = Sha256::new();
    let mut buf = vec![0u8; HASH_BUF_BYTES];
    let mut header = [0u8; 46];
    let mut header_len = 0usize;
    let mut size_bytes = 0u64;
    let mut meta_expected_len: Option<u32> = None;
    let mut meta_end: Option<u64> = None;
    let mut meta_bytes: Vec<u8> = Vec::new();
    let mut expected_hash = [0u8; 32];
    let mut header_struct_ok = false;
    let mut body_has_bytes = false;
    let mut body_magic = [0u8; 4];
    let mut body_magic_len = 0usize;
    let mut too_large = false;

    loop {
        let n = file.read(&mut buf)?;
        if n == 0 {
            break;
        }
        let chunk = &buf[..n];
        let chunk_start = size_bytes;
        size_bytes = size_bytes.saturating_add(n as u64);
        if size_bytes > MAX_TTD2_FILE_BYTES {
            too_large = true;
            break;
        }
        file_hasher.update(chunk);

        if header_len < 46 {
            let take = (46 - header_len).min(chunk.len());
            header[header_len..header_len + take].copy_from_slice(&chunk[..take]);
            header_len += take;
            if header_len == 46 {
                let magic_ok = &header[0..4] == TTD2_MAGIC;
                let format = u16::from_le_bytes([header[4], header[5]]);
                let meta_len = u32::from_le_bytes([header[6], header[7], header[8], header[9]]);
                let raw_len = u32::from_le_bytes([header[10], header[11], header[12], header[13]]);
                expected_hash.copy_from_slice(&header[14..46]);
                if magic_ok
                    && format == TTD2_FORMAT_VERSION
                    && meta_len >= 2
                    && u64::from(meta_len) <= MAX_TTD2_META_BYTES
                    && raw_len > 0
                    && raw_len <= MAX_TTD2_RAW_BYTES
                {
                    meta_end = TTD2_MIN_HEADER_BYTES.checked_add(u64::from(meta_len));
                    meta_expected_len = Some(meta_len);
                    header_struct_ok = meta_end.is_some();
                }
            }
        }

        if header_struct_ok && let Some(body_offset) = meta_end {
            if chunk_start < body_offset && size_bytes > TTD2_MIN_HEADER_BYTES {
                let meta_start_in_chunk =
                    TTD2_MIN_HEADER_BYTES.saturating_sub(chunk_start) as usize;
                let meta_end_in_chunk = body_offset
                    .saturating_sub(chunk_start)
                    .min(chunk.len() as u64) as usize;
                if meta_end_in_chunk > meta_start_in_chunk {
                    meta_bytes.extend_from_slice(&chunk[meta_start_in_chunk..meta_end_in_chunk]);
                }
            }
            if size_bytes > body_offset {
                let start_in_chunk = body_offset.saturating_sub(chunk_start) as usize;
                let body_slice = &chunk[start_in_chunk..];
                if !body_slice.is_empty() {
                    body_has_bytes = true;
                    if body_magic_len < 4 {
                        let take = (4 - body_magic_len).min(body_slice.len());
                        body_magic[body_magic_len..body_magic_len + take]
                            .copy_from_slice(&body_slice[..take]);
                        body_magic_len += take;
                    }
                    body_hasher.update(body_slice);
                }
            }
        }
    }

    let meta_ok = !too_large
        && meta_expected_len.is_some_and(|exp| meta_bytes.len() == exp as usize)
        && is_valid_save_meta_json(&meta_bytes);
    let body_magic_ok = body_magic_len == 4 && &body_magic == LZ4_FRAME_MAGIC;
    let body_hash_matches = !too_large
        && header_len == 46
        && header_struct_ok
        && meta_ok
        && body_has_bytes
        && body_magic_ok
        && body_hasher.finalize_bytes() == expected_hash;
    let valid_header = body_hash_matches;
    let rejected_blank = !valid_header;

    Ok(CloudSaveDigest {
        file_name,
        size_bytes: size_bytes.to_string(),
        sha256_hex: if too_large {
            String::new()
        } else {
            file_hasher.finalize_hex()
        },
        valid_header,
        rejected_blank,
        io_error: false,
    })
}

/// Scans `saves_dir` for `.ttd2` saves, verifies header & non-blank integrity,
/// computes per-file and deterministic manifest SHA-256 hashes, and flags corrupt
/// files before Steam Cloud uploads them.
pub fn verify_saves_dir(saves_dir: &str, offline: bool, cloud_enabled: bool) -> CloudSyncReport {
    let dir_path = Path::new(saves_dir);
    let mut manifest_hasher = Sha256::new();

    if saves_dir.trim().is_empty() {
        return CloudSyncReport {
            ok: false,
            offline,
            cloud_enabled,
            saves_dir: saves_dir.to_owned(),
            verified_count: 0,
            rejected_count: 0,
            manifest_sha256: manifest_hasher.finalize_hex(),
            entries: Vec::new(),
            reason: Some("saves_dir is empty".to_owned()),
        };
    }

    match fs::symlink_metadata(dir_path) {
        Ok(meta) => {
            if meta.file_type().is_symlink() && !dir_path.exists() {
                return CloudSyncReport {
                    ok: false,
                    offline,
                    cloud_enabled,
                    saves_dir: saves_dir.to_owned(),
                    verified_count: 0,
                    rejected_count: 0,
                    manifest_sha256: manifest_hasher.finalize_hex(),
                    entries: Vec::new(),
                    reason: Some("saves_dir is a dangling symlink".to_owned()),
                };
            }
        }
        Err(err) if err.kind() == ErrorKind::NotFound => {
            return CloudSyncReport {
                ok: true,
                offline,
                cloud_enabled,
                saves_dir: saves_dir.to_owned(),
                verified_count: 0,
                rejected_count: 0,
                manifest_sha256: manifest_hasher.finalize_hex(),
                entries: Vec::new(),
                reason: Some(if offline {
                    "offline fallback; saves directory absent (no-op)".to_owned()
                } else {
                    "saves directory absent (no-op)".to_owned()
                }),
            };
        }
        Err(err) => {
            return CloudSyncReport {
                ok: false,
                offline,
                cloud_enabled,
                saves_dir: saves_dir.to_owned(),
                verified_count: 0,
                rejected_count: 0,
                manifest_sha256: manifest_hasher.finalize_hex(),
                entries: Vec::new(),
                reason: Some(format!("failed to stat saves_dir: {err}")),
            };
        }
    }

    if !dir_path.is_dir() {
        return CloudSyncReport {
            ok: false,
            offline,
            cloud_enabled,
            saves_dir: saves_dir.to_owned(),
            verified_count: 0,
            rejected_count: 0,
            manifest_sha256: manifest_hasher.finalize_hex(),
            entries: Vec::new(),
            reason: Some("saves_dir is not a directory".to_owned()),
        };
    }

    let read_dir = match fs::read_dir(dir_path) {
        Ok(rd) => rd,
        Err(err) => {
            return CloudSyncReport {
                ok: false,
                offline,
                cloud_enabled,
                saves_dir: saves_dir.to_owned(),
                verified_count: 0,
                rejected_count: 0,
                manifest_sha256: manifest_hasher.finalize_hex(),
                entries: Vec::new(),
                reason: Some(format!("failed to read saves_dir: {err}")),
            };
        }
    };

    let mut save_files = Vec::new();
    let mut stale_tmp_count = 0u32;
    let mut rejected_count = 0u32;
    let mut first_error: Option<String> = None;
    for entry_res in read_dir {
        let entry = match entry_res {
            Ok(e) => e,
            Err(err) => {
                rejected_count = rejected_count.saturating_add(1);
                if first_error.is_none() {
                    first_error = Some(format!("failed to read saves_dir entry: {err}"));
                }
                continue;
            }
        };
        let is_regular_file = entry.file_type().map(|ft| ft.is_file()).unwrap_or(false);
        if !is_regular_file {
            continue;
        }
        let path = entry.path();
        if path
            .extension()
            .and_then(|ext| ext.to_str())
            .is_some_and(|ext| ext.eq_ignore_ascii_case("tmp"))
        {
            stale_tmp_count = stale_tmp_count.saturating_add(1);
            continue;
        }
        let is_ttd2 = path
            .extension()
            .and_then(|ext| ext.to_str())
            .is_some_and(|ext| ext.eq_ignore_ascii_case("ttd2"));
        if !is_ttd2 {
            continue;
        }
        match path.file_name().and_then(|n| n.to_str()) {
            Some(name) => save_files.push((name.to_owned(), path)),
            None => {
                rejected_count = rejected_count.saturating_add(1);
                if first_error.is_none() {
                    first_error = Some("rejected non-UTF-8 .ttd2 filename".to_owned());
                }
            }
        }
    }
    save_files.sort_by(|a, b| a.0.cmp(&b.0));

    let mut entries = Vec::with_capacity(save_files.len());
    let mut verified_count = 0u32;
    let mut io_error_count = 0u32;

    for (name, path) in save_files {
        match inspect_save_file(name.clone(), &path) {
            Ok(digest) => {
                if digest.valid_header {
                    verified_count = verified_count.saturating_add(1);
                    for field in [
                        digest.file_name.as_bytes(),
                        digest.size_bytes.as_bytes(),
                        digest.sha256_hex.as_bytes(),
                    ] {
                        manifest_hasher.update(&(field.len() as u64).to_le_bytes());
                        manifest_hasher.update(field);
                    }
                } else {
                    rejected_count = rejected_count.saturating_add(1);
                    if first_error.is_none() {
                        first_error = Some(format!(
                            "rejected invalid or blank .ttd2 save '{name}' ({} bytes)",
                            digest.size_bytes
                        ));
                    }
                }
                entries.push(digest);
            }
            Err(err) => {
                io_error_count = io_error_count.saturating_add(1);
                if first_error.is_none() {
                    first_error = Some(format!("transient I/O error reading '{name}': {err}"));
                }
                entries.push(CloudSaveDigest {
                    file_name: name,
                    size_bytes: "0".to_owned(),
                    sha256_hex: String::new(),
                    valid_header: false,
                    rejected_blank: false,
                    io_error: true,
                });
            }
        }
    }

    let ok = rejected_count == 0 && io_error_count == 0;
    let tmp_note =
        (stale_tmp_count > 0).then(|| format!("{stale_tmp_count} stale .tmp file(s) present"));
    let base_reason = if let Some(err) = first_error {
        Some(err)
    } else if offline {
        Some("steam offline; local .ttd2 SHA-256 verification completed".to_owned())
    } else if !cloud_enabled {
        Some("steam cloud disabled; local .ttd2 SHA-256 verification completed".to_owned())
    } else {
        None
    };
    let reason = match (base_reason, tmp_note) {
        (Some(base), Some(note)) => Some(format!("{base}; {note}")),
        (Some(base), None) => Some(base),
        (None, Some(note)) => Some(note),
        (None, None) => None,
    };

    CloudSyncReport {
        ok,
        offline,
        cloud_enabled,
        saves_dir: saves_dir.to_owned(),
        verified_count,
        rejected_count,
        manifest_sha256: manifest_hasher.finalize_hex(),
        entries,
        reason,
    }
}

/// Builds a fail-closed report when Steam has been disabled by the circuit breaker or panicked.
pub fn disabled_report(saves_dir: &str, reason: &str) -> CloudSyncReport {
    CloudSyncReport {
        ok: false,
        offline: true,
        cloud_enabled: false,
        saves_dir: saves_dir.to_owned(),
        verified_count: 0,
        rejected_count: 0,
        manifest_sha256: Sha256::new().finalize_hex(),
        entries: Vec::new(),
        reason: Some(reason.to_owned()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::io::Write;
    use std::path::PathBuf;
    use std::sync::atomic::{AtomicU64, Ordering};

    static TEMP_SEQ: AtomicU64 = AtomicU64::new(1);

    fn make_temp_dir(label: &str) -> PathBuf {
        let seq = TEMP_SEQ.fetch_add(1, Ordering::Relaxed);
        let dir = std::env::temp_dir().join(format!(
            "ttd_napi_steam_{label}_{}_{seq}",
            std::process::id()
        ));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).expect("create temp saves dir");
        dir
    }

    fn write_bytes(path: &Path, bytes: &[u8]) {
        let mut file = File::create(path).expect("create fixture file");
        file.write_all(bytes).expect("write fixture bytes");
        file.flush().expect("flush fixture file");
    }

    const SAMPLE_META: &[u8] =
        br#"{"schema_version":1,"season":1,"seed":"11","label":"Year 1 Season 1"}"#;

    fn make_ttd2_with_meta(meta: &[u8], raw_len: u32, payload: &[u8]) -> Vec<u8> {
        let mut body_hasher = Sha256::new();
        body_hasher.update(payload);
        let body_hash = body_hasher.finalize_bytes();
        let mut bytes = Vec::with_capacity(46 + meta.len() + payload.len());
        bytes.extend_from_slice(TTD2_MAGIC);
        bytes.extend_from_slice(&TTD2_FORMAT_VERSION.to_le_bytes());
        bytes.extend_from_slice(&(meta.len() as u32).to_le_bytes());
        bytes.extend_from_slice(&raw_len.to_le_bytes());
        bytes.extend_from_slice(&body_hash);
        bytes.extend_from_slice(meta);
        bytes.extend_from_slice(payload);
        bytes
    }

    fn make_valid_ttd2(payload: &[u8]) -> Vec<u8> {
        let mut framed = Vec::with_capacity(LZ4_FRAME_MAGIC.len() + payload.len());
        framed.extend_from_slice(LZ4_FRAME_MAGIC);
        framed.extend_from_slice(payload);
        make_ttd2_with_meta(SAMPLE_META, framed.len() as u32, &framed)
    }

    #[test]
    fn cloud_verify_rejects_non_lz4_body_empty_dir_and_warns_stale_tmp() {
        let empty_dir_report = verify_saves_dir("   ", true, false);
        assert!(!empty_dir_report.ok);
        assert!(empty_dir_report.reason.as_deref() == Some("saves_dir is empty"));

        let dir = make_temp_dir("lz4_and_tmp");
        write_bytes(
            &dir.join("non_lz4.ttd2"),
            &make_ttd2_with_meta(SAMPLE_META, 16, b"not-lz4-frame-bytes"),
        );
        write_bytes(&dir.join("good.ttd2"), &make_valid_ttd2(b"ok"));
        write_bytes(&dir.join("autosave.ttd2.1.2.3.tmp"), b"orphan");
        let report = verify_saves_dir(&dir.to_string_lossy(), true, false);
        let _ = fs::remove_dir_all(&dir);
        assert!(!report.ok);
        assert_eq!(report.verified_count, 1);
        assert_eq!(report.rejected_count, 1);
        assert!(
            report
                .reason
                .as_deref()
                .is_some_and(|r| r.contains("stale .tmp"))
        );
    }

    #[test]
    fn cloud_verify_accepts_valid_ttd2_and_is_deterministic() {
        let dir = make_temp_dir("valid");
        let save_a = make_valid_ttd2(b"alpha-world-state");
        let save_b = make_valid_ttd2(b"beta-world-state-longer");
        write_bytes(&dir.join("slot_b.ttd2"), &save_b);
        write_bytes(&dir.join("slot_a.ttd2"), &save_a);
        write_bytes(&dir.join("ignored.txt"), b"not a save");

        let dir_str = dir.to_string_lossy().into_owned();
        let r1 = verify_saves_dir(&dir_str, true, false);
        let r2 = verify_saves_dir(&dir_str, true, false);
        let _ = fs::remove_dir_all(&dir);

        assert!(r1.ok);
        assert!(r1.offline);
        assert_eq!(r1.verified_count, 2);
        assert_eq!(r1.rejected_count, 0);
        assert_eq!(r1.entries.len(), 2);
        assert_eq!(r1.entries[0].file_name, "slot_a.ttd2");
        assert_eq!(r1.entries[1].file_name, "slot_b.ttd2");
        assert!(r1.entries[0].valid_header);
        assert!(!r1.entries[0].rejected_blank);
        assert_eq!(r1.manifest_sha256, r2.manifest_sha256);

        let mut expected_a = Sha256::new();
        expected_a.update(&save_a);
        assert_eq!(r1.entries[0].sha256_hex, expected_a.finalize_hex());
    }

    #[test]
    fn cloud_verify_rejects_blank_truncated_and_bad_magic_saves() {
        let dir = make_temp_dir("reject");
        write_bytes(&dir.join("empty.ttd2"), b"");
        write_bytes(&dir.join("zeros.ttd2"), &[0u8; 128]);
        let mut magic_zeros = Vec::from(*TTD2_MAGIC);
        magic_zeros.extend_from_slice(&[0u8; 42]);
        write_bytes(&dir.join("magic_zeros.ttd2"), &magic_zeros);
        write_bytes(&dir.join("truncated.ttd2"), b"TTD2short");
        write_bytes(&dir.join("bad_magic.ttd2"), &[0x55u8; 64]);
        write_bytes(&dir.join("good.ttd2"), &make_valid_ttd2(b"ok"));

        let dir_str = dir.to_string_lossy().into_owned();
        let report = verify_saves_dir(&dir_str, true, false);
        let _ = fs::remove_dir_all(&dir);

        assert!(!report.ok);
        assert_eq!(report.verified_count, 1);
        assert_eq!(report.rejected_count, 5);
        assert!(report.reason.is_some());
        for entry in &report.entries {
            if entry.file_name == "good.ttd2" {
                assert!(entry.valid_header && !entry.rejected_blank);
            } else {
                assert!(!entry.valid_header && entry.rejected_blank);
            }
        }
    }

    #[test]
    fn cloud_verify_rejects_bad_checksum_format_and_bounds() {
        let dir = make_temp_dir("bounds");
        let mut flipped = make_valid_ttd2(b"compressed-payload");
        let last = flipped.len() - 1;
        flipped[last] ^= 0x01;
        write_bytes(&dir.join("flipped.ttd2"), &flipped);
        let mut bad_fmt = make_valid_ttd2(b"ok");
        bad_fmt[4..6].copy_from_slice(&2u16.to_le_bytes());
        write_bytes(&dir.join("bad_fmt.ttd2"), &bad_fmt);
        let mut bad_meta = make_valid_ttd2(b"ok");
        bad_meta[6..10].copy_from_slice(&((MAX_TTD2_META_BYTES as u32) + 1).to_le_bytes());
        write_bytes(&dir.join("bad_meta.ttd2"), &bad_meta);
        let mut bad_raw = make_valid_ttd2(b"ok");
        bad_raw[10..14].copy_from_slice(&(MAX_TTD2_RAW_BYTES + 1).to_le_bytes());
        write_bytes(&dir.join("bad_raw.ttd2"), &bad_raw);
        write_bytes(
            &dir.join("empty_body.ttd2"),
            &make_ttd2_with_meta(SAMPLE_META, 4, b""),
        );
        let report = verify_saves_dir(&dir.to_string_lossy(), true, false);
        let _ = fs::remove_dir_all(&dir);
        assert!(!report.ok && report.verified_count == 0 && report.rejected_count == 5);
    }

    #[test]
    fn cloud_verify_rejects_zero_or_corrupt_meta_and_zero_raw_len() {
        let dir = make_temp_dir("meta_raw");
        write_bytes(
            &dir.join("zero_meta.ttd2"),
            &make_ttd2_with_meta(b"", 8, b"p"),
        );
        write_bytes(
            &dir.join("corrupt_meta.ttd2"),
            &make_ttd2_with_meta(b"not-json", 8, b"p"),
        );
        write_bytes(
            &dir.join("missing_keys.ttd2"),
            &make_ttd2_with_meta(br#"{"label":"x"}"#, 8, b"p"),
        );
        write_bytes(
            &dir.join("zero_raw.ttd2"),
            &make_ttd2_with_meta(SAMPLE_META, 0, b"p"),
        );
        write_bytes(
            &dir.join("bad_utf8.ttd2"),
            &make_ttd2_with_meta(&[0xff, 0xfe, 0xfd, 0xfc], 8, b"p"),
        );
        let report = verify_saves_dir(&dir.to_string_lossy(), true, false);
        let _ = fs::remove_dir_all(&dir);
        assert!(!report.ok && report.verified_count == 0 && report.rejected_count == 5);
    }

    #[test]
    fn disabled_report_fails_closed() {
        let report = disabled_report("saves", "panic");
        assert!(!report.ok);
        assert!(report.offline);
    }

    #[test]
    fn cloud_verify_missing_dir_is_safe_noop() {
        let missing =
            std::env::temp_dir().join(format!("ttd_napi_steam_absent_{}", std::process::id()));
        let _ = fs::remove_dir_all(&missing);
        let report = verify_saves_dir(&missing.to_string_lossy(), true, false);
        assert!(report.ok);
        assert!(report.offline);
        assert_eq!(report.verified_count, 0);
        assert_eq!(report.rejected_count, 0);
        assert!(report.entries.is_empty());
    }

    #[test]
    fn io_error_flag_is_false_for_readable_valid_and_corrupt_saves() {
        let dir = make_temp_dir("io_err_flag");
        write_bytes(&dir.join("good.ttd2"), &make_valid_ttd2(b"ok"));
        write_bytes(&dir.join("bad.ttd2"), &[0u8; 64]);
        let report = verify_saves_dir(&dir.to_string_lossy(), true, false);
        let _ = fs::remove_dir_all(&dir);
        assert!(!report.ok);
        assert_eq!(report.verified_count, 1);
        assert_eq!(report.rejected_count, 1);
        for entry in &report.entries {
            assert!(!entry.io_error);
        }
        let missing =
            inspect_save_file("missing.ttd2".to_owned(), Path::new("__nonexistent_ttd2__"));
        assert!(missing.is_err());
    }
}
