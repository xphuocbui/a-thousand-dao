//! Full `SessionState` + `WorldDb` `TTD2` serialization using positional `rmp-serde`.
//!
//! Keeps the exact `TTD2` v1 envelope (`"TTD2" | u16 format=1 | meta_len | raw_len | sha256 | meta JSON | lz4_flex(rmp_serde)`),
//! `MAX_TTD2_FILE_BYTES`, `MAX_TTD2_RAW_BYTES`, SHA-256 verification before decompress,
//! bounded `Read::take(raw_len + 1)`, and `rmp_serde::Deserializer::set_max_depth(128)`.
//! Encodes `WorldSaveRef` positionally via `rmp_serde::encode::write` (zero field keys,
//! zero cloning, zero mutation of `WorldDb`), and rebuilds + audits all private indices
//! and Formula H money conservation on decode.

use serde::Deserialize;
use sim_api::FrontendBlock;
use sim_core::{SimError, SimResult};
use sim_state::{SessionState, WorldDb};

use crate::save::{MAX_MSGPACK_DEPTH, SaveMeta, decompress_and_verify_ttd2, encode_ttd2_raw};

/// Tag identifying a full positional `WorldSave` payload inside `TTD2` v1 (`rmp-serde`).
pub const WORLD_SAVE_TAG: u32 = 2;
/// Tag identifying a sparse binary `WorldSave` payload inside `TTD2` v1.
pub const WORLD_SAVE_TAG_SPARSE: u32 = 3;

/// Borrowed snapshot arguments passed to [`encode_world_ttd2`].
#[derive(Debug, Clone, Copy)]
pub struct WorldSaveInput<'a> {
    /// Current calendar year.
    pub year: i32,
    /// Current season index.
    pub season: u32,
    /// Current 64-bit world seed.
    pub seed: u64,
    /// Current PCG32 state register.
    pub rng_state: u64,
    /// Persisted ADR-0007 frontend preference block.
    pub frontend: &'a FrontendBlock,
    /// Session envelope state.
    pub session: &'a SessionState,
    /// Authoritative 22-table [`WorldDb`].
    pub db: &'a WorldDb,
}

/// Owned full world snapshot decoded from MessagePack or sparse binary inside `TTD2` v1.
#[derive(Deserialize)]
pub(crate) struct WorldSaveOwned {
    pub(crate) tag: u32,
    pub(crate) year: i32,
    pub(crate) season: u32,
    pub(crate) seed: String,
    pub(crate) rng_state: String,
    pub(crate) frontend: FrontendBlock,
    pub(crate) session: SessionState,
    pub(crate) db: WorldDb,
}

/// Fully verified world state restored from a `TTD2` archive.
#[derive(Debug, Clone)]
pub struct LoadedWorldSave {
    /// Restored calendar year.
    pub year: i32,
    /// Restored season index.
    pub season: u32,
    /// Restored 64-bit world seed.
    pub seed: u64,
    /// Restored PCG32 state register.
    pub rng_state: u64,
    /// Restored ADR-0007 frontend preferences.
    pub frontend: FrontendBlock,
    /// Restored session envelope.
    pub session: SessionState,
    /// Restored and audited 22-table [`WorldDb`].
    pub db: WorldDb,
}

/// Encodes the full live session + `WorldDb` into a verified `TTD2` archive.
pub fn encode_world_ttd2(meta: &SaveMeta, input: &WorldSaveInput<'_>) -> SimResult<Vec<u8>> {
    let seed_str = input.seed.to_string();
    let rng_state_str = input.rng_state.to_string();
    let db = input.db;

    // Estimate raw MessagePack capacity from table sizes to avoid repeated Vec doubling.
    let estimated_bytes = db
        .people
        .len()
        .saturating_mul(2_200)
        .saturating_add(db.items.len().saturating_mul(420))
        .saturating_add(db.places.len().saturating_mul(950))
        .saturating_add(db.events.len().saturating_mul(520))
        .saturating_add(db.provinces.len().saturating_mul(1_150))
        .saturating_add(db.ratings.len().saturating_mul(250))
        .saturating_add(db.ties.len().saturating_mul(180))
        .saturating_add(131_072)
        .min(48 * 1024 * 1024);

    // Write 2-element MessagePack header `[3_u32, bin(sparse_blob)]` directly into one buffer.
    let mut raw_msgpack = Vec::with_capacity(estimated_bytes);
    raw_msgpack.extend_from_slice(&[0x92, WORLD_SAVE_TAG_SPARSE as u8, 0xc6, 0, 0, 0, 0]);
    crate::save_sparse::encode_world_sparse(&mut raw_msgpack, input, &seed_str, &rng_state_str)?;
    let blob_len = u32::try_from(raw_msgpack.len() - 7).map_err(|_| SimError::SaveCorrupt {
        reason: "world sparse payload exceeds u32::MAX".to_owned(),
    })?;
    raw_msgpack[3..7].copy_from_slice(&blob_len.to_be_bytes());
    encode_ttd2_raw(meta, &raw_msgpack)
}

/// Validates and decodes a full world `TTD2` archive, rebuilding indices and verifying Formula H.
///
/// Enforces:
/// - `TTD2` header, SHA-256 over compressed body, bounded `lz4_flex` frame, `max_depth(128)`.
/// - Tag-3 sparse binary payloads and tag-2 positional `rmp-serde` payloads.
/// - Escrow invariant (`check_escrow_invariant`).
/// - Formula H money conservation `|ledger_gap()| < 1e-5` (and finite).
pub fn decode_world_ttd2(bytes: &[u8]) -> SimResult<(SaveMeta, LoadedWorldSave)> {
    let (meta, raw) = decompress_and_verify_ttd2(bytes)?;

    let owned = if raw.len() >= 7 && raw[0] == 0x92 && raw[1] == WORLD_SAVE_TAG_SPARSE as u8 {
        let (blob_len, hdr_end): (usize, usize) = match raw[2] {
            0xc4 => (usize::from(raw[3]), 4),
            0xc5 => (usize::from(u16::from_be_bytes([raw[3], raw[4]])), 5),
            0xc6 => (
                u32::from_be_bytes([raw[3], raw[4], raw[5], raw[6]]) as usize,
                7,
            ),
            other => {
                return Err(SimError::SaveCorrupt {
                    reason: format!("invalid tag-3 bin marker 0x{other:02x}"),
                });
            }
        };
        let blob_end = hdr_end
            .checked_add(blob_len)
            .ok_or_else(|| SimError::SaveCorrupt {
                reason: "tag-3 payload length overflow".to_owned(),
            })?;
        if blob_end != raw.len() {
            return Err(SimError::SaveCorrupt {
                reason: format!(
                    "tag-3 payload length mismatch: expected {blob_end}, got {}",
                    raw.len()
                ),
            });
        }
        crate::save_sparse::decode_world_sparse(&raw[hdr_end..blob_end])?
    } else {
        let mut de = rmp_serde::Deserializer::from_read_ref(&raw);
        de.set_max_depth(MAX_MSGPACK_DEPTH);
        WorldSaveOwned::deserialize(&mut de).map_err(|err| SimError::SaveCorrupt {
            reason: format!("world msgpack decode failed: {err}"),
        })?
    };

    if owned.tag != WORLD_SAVE_TAG && owned.tag != WORLD_SAVE_TAG_SPARSE {
        return Err(SimError::SaveCorrupt {
            reason: format!("unexpected world save payload tag {}", owned.tag),
        });
    }

    let seed = owned
        .seed
        .parse::<u64>()
        .map_err(|err| SimError::SaveCorrupt {
            reason: format!("invalid seed '{}': {err}", owned.seed),
        })?;
    let rng_state = owned
        .rng_state
        .parse::<u64>()
        .map_err(|err| SimError::SaveCorrupt {
            reason: format!("invalid rng_state '{}': {err}", owned.rng_state),
        })?;

    // Secondary indices are rebuilt automatically inside `WorldDb::deserialize`.
    owned.db.ledger.check_escrow_invariant()?;
    let total_held_fees = owned.db.ledger.total_held_fees();
    if !total_held_fees.is_finite() {
        return Err(SimError::Invariant {
            reason: format!("non-finite escrow held fees after TTD2 load: {total_held_fees}"),
        });
    }

    let gap = owned.db.ledger_gap();
    if !gap.is_finite() || gap.abs() >= 1e-5 {
        return Err(SimError::Invariant {
            reason: format!("Formula H ledger gap out of bounds after TTD2 load: {gap:.12e}"),
        });
    }

    Ok((
        meta,
        LoadedWorldSave {
            year: owned.year,
            season: owned.season,
            seed,
            rng_state,
            frontend: owned.frontend,
            session: owned.session,
            db: owned.db,
        },
    ))
}

#[cfg(test)]
mod tests {
    use std::path::PathBuf;

    use super::*;
    use sim_state::import_godot_json_save;

    #[test]
    fn world_ttd2_y200_roundtrip_integrity() {
        use std::io::Read;

        let path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
        let mut file = std::fs::File::open(&path).expect("open y200_prestate.json");
        let mut bytes = Vec::new();
        file.read_to_end(&mut bytes)
            .expect("read y200_prestate.json");
        let imported = import_godot_json_save(&bytes).expect("import y200");
        let frontend = FrontendBlock::default();
        let seed = imported
            .session
            .seed
            .parse::<u64>()
            .or_else(|_| imported.session.rng_seed.parse::<u64>())
            .unwrap_or(1);
        let rng_state = imported.session.rng_state.parse::<u64>().unwrap_or(seed);
        let year = i32::try_from(imported.session.year).unwrap_or(0);
        let season = u32::try_from(imported.session.season.max(0)).unwrap_or(0);
        let meta = SaveMeta {
            schema_version: 1,
            season,
            seed: seed.to_string(),
            label: "Y200 World Bench".to_owned(),
        };
        let input = WorldSaveInput {
            year,
            season,
            seed,
            rng_state,
            frontend: &frontend,
            session: &imported.session,
            db: &imported.db,
        };
        let archive = encode_world_ttd2(&meta, &input).expect("encode_world_ttd2");
        let (_m, loaded) = decode_world_ttd2(&archive).expect("decode_world_ttd2");
        loaded.db.audit().expect("post-load audit passes");
        assert_eq!(loaded.db.living().len(), imported.db.living().len());
        assert_eq!(loaded.db.people.len(), imported.db.people.len());
        assert_eq!(loaded.db.items.len(), imported.db.items.len());
        assert_eq!(loaded.db.people.next_id(), imported.db.people.next_id());
        assert_eq!(loaded.db.items.next_id(), imported.db.items.next_id());
        assert!(!archive.is_empty());
    }
}
