//! Pure-Rust streaming SHA-256 verification for `.ttd2` saves prior to exit / Steam Cloud sync.
//!
//! Uses zero external crypto crates and zero `std::fs::read` / `std::fs::write` calls so
//! `napi-steam` remains dependency-minimal and strictly compliant with `v2/clippy.toml`.

use std::fs::{self, File};
use std::io::Read;
use std::path::Path;

use napi_derive::napi;

/// Magic prefix of every valid `TTD2` save file (Blueprint §2.6).
pub const TTD2_MAGIC: &[u8; 4] = b"TTD2";
/// Minimum header length: 4 magic + 2 format + 4 meta_len + 4 raw_len + 32 SHA-256.
pub const TTD2_MIN_HEADER_BYTES: u64 = 46;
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

const SHA256_K: [u32; 64] = [
    0x428a_2f98,
    0x7137_4491,
    0xb5c0_fbcf,
    0xe9b5_dba5,
    0x3956_c25b,
    0x59f1_11f1,
    0x923f_82a4,
    0xab1c_5ed5,
    0xd807_aa98,
    0x1283_5b01,
    0x2431_85be,
    0x550c_7dc3,
    0x72be_5d74,
    0x80de_b1fe,
    0x9bdc_06a7,
    0xc19b_f174,
    0xe49b_69c1,
    0xefbe_4786,
    0x0fc1_9dc6,
    0x240c_a1cc,
    0x2de9_2c6f,
    0x4a74_84aa,
    0x5cb0_a9dc,
    0x76f9_88da,
    0x983e_5152,
    0xa831_c66d,
    0xb003_27c8,
    0xbf59_7fc7,
    0xc6e0_0bf3,
    0xd5a7_9147,
    0x06ca_6351,
    0x1429_2967,
    0x27b7_0a85,
    0x2e1b_2138,
    0x4d2c_6dfc,
    0x5338_0d13,
    0x650a_7354,
    0x766a_0abb,
    0x81c2_c92e,
    0x9272_2c85,
    0xa2bf_e8a1,
    0xa81a_664b,
    0xc24b_8b70,
    0xc76c_51a3,
    0xd192_e819,
    0xd699_0624,
    0xf40e_3585,
    0x106a_a070,
    0x19a4_c116,
    0x1e37_6c08,
    0x2748_774c,
    0x34b0_bcb5,
    0x391c_0cb3,
    0x4ed8_aa4a,
    0x5b9c_ca4f,
    0x682e_6ff3,
    0x748f_82ee,
    0x78a5_636f,
    0x84c8_7814,
    0x8cc7_0208,
    0x90be_fffa,
    0xa450_6ceb,
    0xbef9_a3f7,
    0xc671_78f2,
];

/// Streaming FIPS 180-4 SHA-256 hasher.
struct Sha256 {
    state: [u32; 8],
    buf: [u8; 64],
    buf_len: usize,
    total_bits: u128,
}

impl Sha256 {
    fn new() -> Self {
        Self {
            state: [
                0x6a09_e667,
                0xbb67_ae85,
                0x3c6e_f372,
                0xa54f_f53a,
                0x510e_527f,
                0x9b05_688c,
                0x1f83_d9ab,
                0x5be0_cd19,
            ],
            buf: [0u8; 64],
            buf_len: 0,
            total_bits: 0,
        }
    }

    fn compress(&mut self, block: &[u8; 64]) {
        let mut w = [0u32; 64];
        for (i, word) in w.iter_mut().take(16).enumerate() {
            let base = i * 4;
            *word = u32::from_be_bytes([
                block[base],
                block[base + 1],
                block[base + 2],
                block[base + 3],
            ]);
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }

        let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut h] = self.state;
        for (wi, ki) in w.iter().zip(SHA256_K.iter()) {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ ((!e) & g);
            let temp1 = h
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(*ki)
                .wrapping_add(*wi);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let temp2 = s0.wrapping_add(maj);

            h = g;
            g = f;
            f = e;
            e = d.wrapping_add(temp1);
            d = c;
            c = b;
            b = a;
            a = temp1.wrapping_add(temp2);
        }

        self.state[0] = self.state[0].wrapping_add(a);
        self.state[1] = self.state[1].wrapping_add(b);
        self.state[2] = self.state[2].wrapping_add(c);
        self.state[3] = self.state[3].wrapping_add(d);
        self.state[4] = self.state[4].wrapping_add(e);
        self.state[5] = self.state[5].wrapping_add(f);
        self.state[6] = self.state[6].wrapping_add(g);
        self.state[7] = self.state[7].wrapping_add(h);
    }

    fn update(&mut self, mut data: &[u8]) {
        self.total_bits = self.total_bits.wrapping_add((data.len() as u128) * 8);
        if self.buf_len > 0 {
            let take = data.len().min(64 - self.buf_len);
            self.buf[self.buf_len..self.buf_len + take].copy_from_slice(&data[..take]);
            self.buf_len += take;
            data = &data[take..];
            if self.buf_len == 64 {
                let block = self.buf;
                self.compress(&block);
                self.buf_len = 0;
            }
        }
        while data.len() >= 64 {
            let mut block = [0u8; 64];
            block.copy_from_slice(&data[..64]);
            self.compress(&block);
            data = &data[64..];
        }
        if !data.is_empty() {
            self.buf[..data.len()].copy_from_slice(data);
            self.buf_len = data.len();
        }
    }

    fn finalize_hex(mut self) -> String {
        let bit_len = self.total_bits as u64;
        self.buf[self.buf_len] = 0x80;
        self.buf_len += 1;
        if self.buf_len > 56 {
            for byte in self.buf.iter_mut().skip(self.buf_len) {
                *byte = 0;
            }
            let block = self.buf;
            self.compress(&block);
            self.buf_len = 0;
        }
        for byte in self
            .buf
            .iter_mut()
            .skip(self.buf_len)
            .take(56 - self.buf_len)
        {
            *byte = 0;
        }
        self.buf[56..64].copy_from_slice(&bit_len.to_be_bytes());
        let block = self.buf;
        self.compress(&block);

        let mut out = String::with_capacity(64);
        for word in self.state {
            for byte in word.to_be_bytes() {
                let hi = (byte >> 4) as usize;
                let lo = (byte & 0x0f) as usize;
                const HEX: &[u8; 16] = b"0123456789abcdef";
                out.push(HEX[hi] as char);
                out.push(HEX[lo] as char);
            }
        }
        out
    }
}

fn inspect_save_file(file_name: String, path: &Path) -> std::io::Result<CloudSaveDigest> {
    let mut file = File::open(path)?;
    let mut hasher = Sha256::new();
    let mut buf = vec![0u8; HASH_BUF_BYTES];
    let mut header = [0u8; 4];
    let mut header_len = 0usize;
    let mut size_bytes = 0u64;
    let mut any_nonzero = false;

    loop {
        let n = file.read(&mut buf)?;
        if n == 0 {
            break;
        }
        let chunk = &buf[..n];
        if header_len < 4 {
            let take = (4 - header_len).min(chunk.len());
            header[header_len..header_len + take].copy_from_slice(&chunk[..take]);
            header_len += take;
        }
        if !any_nonzero && chunk.iter().any(|&b| b != 0) {
            any_nonzero = true;
        }
        size_bytes = size_bytes.saturating_add(n as u64);
        hasher.update(chunk);
    }

    let valid_magic = header_len == 4 && &header == TTD2_MAGIC;
    let valid_header = any_nonzero && size_bytes >= TTD2_MIN_HEADER_BYTES && valid_magic;
    let rejected_blank = !valid_header;

    Ok(CloudSaveDigest {
        file_name,
        size_bytes: size_bytes.to_string(),
        sha256_hex: hasher.finalize_hex(),
        valid_header,
        rejected_blank,
    })
}

/// Scans `saves_dir` for `.ttd2` saves, verifies header & non-blank integrity,
/// computes per-file and deterministic manifest SHA-256 hashes, and flags corrupt
/// files before Steam Cloud uploads them.
pub fn verify_saves_dir(saves_dir: &str, offline: bool, cloud_enabled: bool) -> CloudSyncReport {
    let dir_path = Path::new(saves_dir);
    let mut manifest_hasher = Sha256::new();

    if saves_dir.trim().is_empty() || !dir_path.exists() {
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
    for entry_res in read_dir {
        let Ok(entry) = entry_res else {
            continue;
        };
        let path = entry.path();
        if !path.is_file() {
            continue;
        }
        let is_ttd2 = path
            .extension()
            .and_then(|ext| ext.to_str())
            .is_some_and(|ext| ext.eq_ignore_ascii_case("ttd2"));
        if !is_ttd2 {
            continue;
        }
        if let Some(name) = path.file_name().and_then(|n| n.to_str()) {
            save_files.push((name.to_owned(), path));
        }
    }
    save_files.sort_by(|a, b| a.0.cmp(&b.0));

    let mut entries = Vec::with_capacity(save_files.len());
    let mut verified_count = 0u32;
    let mut rejected_count = 0u32;
    let mut first_error: Option<String> = None;

    for (name, path) in save_files {
        match inspect_save_file(name.clone(), &path) {
            Ok(digest) => {
                if digest.valid_header {
                    verified_count = verified_count.saturating_add(1);
                    manifest_hasher.update(digest.file_name.as_bytes());
                    manifest_hasher.update(b":");
                    manifest_hasher.update(digest.size_bytes.as_bytes());
                    manifest_hasher.update(b":");
                    manifest_hasher.update(digest.sha256_hex.as_bytes());
                    manifest_hasher.update(b"\n");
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
                rejected_count = rejected_count.saturating_add(1);
                if first_error.is_none() {
                    first_error = Some(format!("failed to hash '{name}': {err}"));
                }
                entries.push(CloudSaveDigest {
                    file_name: name,
                    size_bytes: "0".to_owned(),
                    sha256_hex: String::new(),
                    valid_header: false,
                    rejected_blank: true,
                });
            }
        }
    }

    let ok = rejected_count == 0;
    let reason = if let Some(err) = first_error {
        Some(err)
    } else if offline {
        Some("steam offline; local .ttd2 SHA-256 verification completed".to_owned())
    } else if !cloud_enabled {
        Some("steam cloud disabled; local .ttd2 SHA-256 verification completed".to_owned())
    } else {
        None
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

/// Builds a safe empty/offline report when Steam has been disabled by the circuit breaker.
pub fn disabled_report(saves_dir: &str, reason: &str) -> CloudSyncReport {
    CloudSyncReport {
        ok: true,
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

    fn make_valid_ttd2(payload: &[u8]) -> Vec<u8> {
        let mut bytes = Vec::with_capacity(46 + payload.len());
        bytes.extend_from_slice(TTD2_MAGIC);
        bytes.extend_from_slice(&1u16.to_le_bytes());
        bytes.extend_from_slice(&0u32.to_le_bytes());
        bytes.extend_from_slice(&(payload.len() as u32).to_le_bytes());
        bytes.extend_from_slice(&[0xABu8; 32]);
        bytes.extend_from_slice(payload);
        bytes
    }

    #[test]
    fn sha256_matches_nist_vectors() {
        let empty = Sha256::new().finalize_hex();
        assert_eq!(
            empty,
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        );

        let mut abc = Sha256::new();
        abc.update(b"abc");
        assert_eq!(
            abc.finalize_hex(),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        );

        let mut multi = Sha256::new();
        multi.update(b"abcdbcdecdefdefgefghfghighijhijk");
        multi.update(b"ijkljklmklmnlmnomnopnopq");
        assert_eq!(
            multi.finalize_hex(),
            "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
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
        write_bytes(&dir.join("truncated.ttd2"), b"TTD2short");
        write_bytes(&dir.join("bad_magic.ttd2"), &[0x55u8; 64]);
        write_bytes(&dir.join("good.ttd2"), &make_valid_ttd2(b"ok"));

        let dir_str = dir.to_string_lossy().into_owned();
        let report = verify_saves_dir(&dir_str, true, false);
        let _ = fs::remove_dir_all(&dir);

        assert!(!report.ok);
        assert_eq!(report.verified_count, 1);
        assert_eq!(report.rejected_count, 4);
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
}
