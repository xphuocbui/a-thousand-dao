//! `TTD2` pure-Rust save envelope backed by `lz4_flex` + `rmp-serde` named maps.
//!
//! Layout:
//! `"TTD2" | u16 format (LE) | u32 meta_len (LE) | u32 raw_len (LE) | [u8; 32] sha256(compressed) | meta JSON | lz4_flex(rmp-serde named maps)`
//!
//! Safety bounds enforced before decoding:
//! - Total archive size `<= 64 MiB` ([`MAX_TTD2_FILE_BYTES`]).
//! - Declared uncompressed payload size `<= 256 MiB` ([`MAX_TTD2_RAW_BYTES`]).
//! - SHA-256 of compressed body verified **before** decompressing.
//! - Decompression wrapped in `Read::take(raw_len + 1)` without trusting `raw_len` for preallocation.
//! - MessagePack recursion depth capped at `128` ([`MAX_MSGPACK_DEPTH`]).

use std::io::{Read, Write};

use lz4_flex::frame::{FrameDecoder, FrameEncoder};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use sim_api::FrontendBlock;
use sim_core::{SimError, SimResult};

/// Magic 4-byte prefix identifying a `TTD2` save archive.
pub const TTD2_MAGIC: &[u8; 4] = b"TTD2";
/// Current `TTD2` binary header format version.
pub const TTD2_FORMAT_VERSION: u16 = 1;
/// Fixed header size: 4 (magic) + 2 (format) + 4 (meta_len) + 4 (raw_len) + 32 (sha256).
pub const TTD2_HEADER_LEN: usize = 46;
/// Maximum allowed total `TTD2` file size (`64 MiB`).
pub const MAX_TTD2_FILE_BYTES: usize = 64 * 1024 * 1024;
/// Maximum allowed uncompressed MessagePack payload size (`256 MiB`).
pub const MAX_TTD2_RAW_BYTES: u32 = 256 * 1024 * 1024;
/// Maximum allowed uncompressed metadata JSON size (`4 MiB`).
pub const MAX_TTD2_META_BYTES: usize = 4 * 1024 * 1024;
/// Maximum MessagePack nesting depth accepted by `rmp-serde`.
pub const MAX_MSGPACK_DEPTH: usize = 128;

/// Uncompressed slot-card metadata stored in the `TTD2` header (no sidecar file).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SaveMeta {
    /// Save schema version tag.
    pub schema_version: u32,
    /// Current season index.
    pub season: u32,
    /// Decimal string representation of world seed.
    pub seed: String,
    /// Display slot label.
    pub label: String,
}

/// Top-level `TTD2` compressed payload skeleton (expanded in Wave 1).
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct SavePayload {
    /// Current season index.
    pub season: u32,
    /// Decimal string representation of world seed.
    pub seed: String,
    /// Decimal string representation of PCG32 state register.
    pub rng_state: String,
    /// Save-local string table encoding non-serializable `DefId<T>` references.
    pub def_strings: Vec<String>,
    /// ADR-0007 frontend preference block.
    pub frontend: FrontendBlock,
}

/// Encodes `meta` and `payload` into a verified `TTD2` byte vector.
pub fn encode_ttd2(meta: &SaveMeta, payload: &SavePayload) -> SimResult<Vec<u8>> {
    let raw_msgpack =
        rmp_serde::encode::to_vec_named(payload).map_err(|err| SimError::SaveCorrupt {
            reason: format!("msgpack encode failed: {err}"),
        })?;
    encode_ttd2_raw(meta, &raw_msgpack)
}

/// Wraps pre-encoded MessagePack bytes inside a `TTD2` archive.
///
/// Exposed so adversarial tests can wrap arbitrary MessagePack payloads
/// (for example nesting depth `> 128`) with a valid header, checksum, and frame.
pub fn encode_ttd2_raw(meta: &SaveMeta, raw_msgpack: &[u8]) -> SimResult<Vec<u8>> {
    let raw_len = u32::try_from(raw_msgpack.len()).map_err(|_| SimError::SaveCorrupt {
        reason: "raw payload exceeds u32::MAX".to_owned(),
    })?;
    if raw_len > MAX_TTD2_RAW_BYTES {
        return Err(SimError::SaveCorrupt {
            reason: format!("raw payload {raw_len} exceeds {MAX_TTD2_RAW_BYTES} byte cap"),
        });
    }

    let meta_json = serde_json::to_vec(meta).map_err(|err| SimError::SaveCorrupt {
        reason: format!("meta JSON encode failed: {err}"),
    })?;
    if meta_json.len() > MAX_TTD2_META_BYTES {
        return Err(SimError::SaveCorrupt {
            reason: format!("meta JSON exceeds {MAX_TTD2_META_BYTES} byte cap"),
        });
    }
    let meta_len = u32::try_from(meta_json.len()).map_err(|_| SimError::SaveCorrupt {
        reason: "meta JSON exceeds u32::MAX".to_owned(),
    })?;

    let mut compressed = Vec::new();
    {
        let mut encoder = FrameEncoder::new(&mut compressed);
        encoder
            .write_all(raw_msgpack)
            .map_err(|err| SimError::SaveCorrupt {
                reason: format!("lz4 frame encode failed: {err}"),
            })?;
        encoder.finish().map_err(|err| SimError::SaveCorrupt {
            reason: format!("lz4 frame finish failed: {err}"),
        })?;
    }

    let digest = Sha256::digest(&compressed);
    let total_len = TTD2_HEADER_LEN
        .checked_add(meta_json.len())
        .and_then(|v| v.checked_add(compressed.len()))
        .ok_or_else(|| SimError::SaveCorrupt {
            reason: "archive length overflow".to_owned(),
        })?;
    if total_len > MAX_TTD2_FILE_BYTES {
        return Err(SimError::SaveCorrupt {
            reason: format!("archive {total_len} exceeds {MAX_TTD2_FILE_BYTES} byte cap"),
        });
    }

    let mut out = Vec::with_capacity(total_len);
    out.extend_from_slice(TTD2_MAGIC);
    out.extend_from_slice(&TTD2_FORMAT_VERSION.to_le_bytes());
    out.extend_from_slice(&meta_len.to_le_bytes());
    out.extend_from_slice(&raw_len.to_le_bytes());
    out.extend_from_slice(&digest);
    out.extend_from_slice(&meta_json);
    out.extend_from_slice(&compressed);
    Ok(out)
}

/// Validates and decodes a `TTD2` byte slice into `(SaveMeta, SavePayload)`.
pub fn decode_ttd2(bytes: &[u8]) -> SimResult<(SaveMeta, SavePayload)> {
    if bytes.len() > MAX_TTD2_FILE_BYTES {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "file size {} exceeds {MAX_TTD2_FILE_BYTES} byte cap",
                bytes.len()
            ),
        });
    }
    if bytes.len() < TTD2_HEADER_LEN {
        return Err(SimError::SaveCorrupt {
            reason: "truncated header".to_owned(),
        });
    }
    if &bytes[0..4] != TTD2_MAGIC {
        return Err(SimError::SaveCorrupt {
            reason: "invalid magic bytes".to_owned(),
        });
    }

    let format = u16::from_le_bytes([bytes[4], bytes[5]]);
    if format != TTD2_FORMAT_VERSION {
        return Err(SimError::SaveCorrupt {
            reason: format!("unsupported TTD2 format version {format}"),
        });
    }

    let meta_len = u32::from_le_bytes([bytes[6], bytes[7], bytes[8], bytes[9]]) as usize;
    let raw_len = u32::from_le_bytes([bytes[10], bytes[11], bytes[12], bytes[13]]);
    if raw_len > MAX_TTD2_RAW_BYTES {
        return Err(SimError::SaveCorrupt {
            reason: format!("declared raw_len {raw_len} exceeds {MAX_TTD2_RAW_BYTES} byte cap"),
        });
    }
    if meta_len > MAX_TTD2_META_BYTES {
        return Err(SimError::SaveCorrupt {
            reason: format!("declared meta_len {meta_len} exceeds {MAX_TTD2_META_BYTES} byte cap"),
        });
    }

    let meta_end = TTD2_HEADER_LEN
        .checked_add(meta_len)
        .ok_or_else(|| SimError::SaveCorrupt {
            reason: "meta_len overflow".to_owned(),
        })?;
    if meta_end > bytes.len() {
        return Err(SimError::SaveCorrupt {
            reason: "truncated metadata block".to_owned(),
        });
    }

    let expected_hash = &bytes[14..46];
    let meta_slice = &bytes[TTD2_HEADER_LEN..meta_end];
    let compressed = &bytes[meta_end..];
    if compressed.is_empty() {
        return Err(SimError::SaveCorrupt {
            reason: "empty compressed body".to_owned(),
        });
    }

    // Verify SHA-256 over compressed bytes BEFORE decompressing.
    let actual_hash = Sha256::digest(compressed);
    if actual_hash.as_slice() != expected_hash {
        return Err(SimError::SaveCorrupt {
            reason: "SHA-256 checksum mismatch".to_owned(),
        });
    }

    let meta: SaveMeta =
        serde_json::from_slice(meta_slice).map_err(|err| SimError::SaveCorrupt {
            reason: format!("invalid meta JSON: {err}"),
        })?;

    // Bounded decompression: never preallocate blindly from untrusted raw_len.
    let limit = u64::from(raw_len).saturating_add(1);
    let decoder = FrameDecoder::new(compressed);
    let mut bounded = decoder.take(limit);
    let mut raw = Vec::new();
    bounded
        .read_to_end(&mut raw)
        .map_err(|err| SimError::SaveCorrupt {
            reason: format!("lz4 frame decode failed: {err}"),
        })?;

    if raw.len() as u64 > u64::from(raw_len) {
        return Err(SimError::SaveCorrupt {
            reason: format!("decompressed payload exceeded declared raw_len {raw_len}"),
        });
    }
    if raw.len() as u64 != u64::from(raw_len) {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "decompressed payload length {} does not match declared raw_len {raw_len}",
                raw.len()
            ),
        });
    }

    let mut de = rmp_serde::Deserializer::from_read_ref(&raw);
    de.set_max_depth(MAX_MSGPACK_DEPTH);
    let payload = SavePayload::deserialize(&mut de).map_err(|err| SimError::SaveCorrupt {
        reason: format!("msgpack decode failed: {err}"),
    })?;

    Ok((meta, payload))
}
