//! Full `SessionState` + `WorldDb` `TTD2` serialization using positional `rmp-serde`.
//!
//! Keeps the exact `TTD2` v1 envelope (`"TTD2" | u16 format=1 | meta_len | raw_len | sha256 | meta JSON | lz4_flex(rmp_serde)`),
//! `MAX_TTD2_FILE_BYTES`, `MAX_TTD2_RAW_BYTES`, SHA-256 verification before decompress,
//! bounded `Read::take(raw_len + 1)`, and `rmp_serde::Deserializer::set_max_depth(128)`.
//! Encodes `WorldSaveRef` positionally via `rmp_serde::encode::write` (zero field keys,
//! zero cloning, zero mutation of `WorldDb`), and rebuilds + audits all private indices
//! and Formula H money conservation on decode.

use serde::{Deserialize, Serialize};
use sim_api::FrontendBlock;
use sim_core::{SimError, SimResult};
use sim_state::{SessionState, WorldDb};

use crate::save::{MAX_MSGPACK_DEPTH, SaveMeta, decompress_and_verify_ttd2, encode_ttd2_raw};

/// Tag identifying a full positional `WorldSave` payload inside `TTD2` v1.
pub const WORLD_SAVE_TAG: u32 = 2;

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

/// Borrowed full world snapshot encoded positionally via `rmp_serde::encode::write`.
#[derive(Serialize)]
struct WorldSaveRef<'a> {
    tag: u32,
    year: i32,
    season: u32,
    seed: &'a str,
    rng_state: &'a str,
    frontend: &'a FrontendBlock,
    session: &'a SessionState,
    db: &'a WorldDb,
}

/// Owned full world snapshot decoded from positional MessagePack inside `TTD2` v1.
#[derive(Deserialize)]
struct WorldSaveOwned {
    tag: u32,
    year: i32,
    season: u32,
    seed: String,
    rng_state: String,
    frontend: FrontendBlock,
    session: SessionState,
    db: WorldDb,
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

    let mut raw_msgpack = Vec::with_capacity(estimated_bytes);
    let payload = WorldSaveRef {
        tag: WORLD_SAVE_TAG,
        year: input.year,
        season: input.season,
        seed: &seed_str,
        rng_state: &rng_state_str,
        frontend: input.frontend,
        session: input.session,
        db,
    };
    rmp_serde::encode::write(&mut raw_msgpack, &payload).map_err(|err| SimError::SaveCorrupt {
        reason: format!("world msgpack encode failed: {err}"),
    })?;

    encode_ttd2_raw(meta, &raw_msgpack)
}

/// Validates and decodes a full world `TTD2` archive, rebuilding and auditing all indices.
///
/// Enforces:
/// - `TTD2` header, SHA-256 over compressed body, bounded `lz4_flex` frame, `max_depth(128)`.
/// - `WorldDb::audit()` index + escrow invariants.
/// - Formula H money conservation `|ledger_gap()| < 1e-5`.
pub fn decode_world_ttd2(bytes: &[u8]) -> SimResult<(SaveMeta, LoadedWorldSave)> {
    let (meta, raw) = decompress_and_verify_ttd2(bytes)?;

    let mut de = rmp_serde::Deserializer::from_read_ref(&raw);
    de.set_max_depth(MAX_MSGPACK_DEPTH);
    let mut owned = WorldSaveOwned::deserialize(&mut de).map_err(|err| SimError::SaveCorrupt {
        reason: format!("world msgpack decode failed: {err}"),
    })?;

    if owned.tag != WORLD_SAVE_TAG {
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

    owned.db.rebuild_indices();
    owned.db.audit()?;

    let gap = owned.db.ledger_gap();
    if gap.abs() >= 1e-5 {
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
