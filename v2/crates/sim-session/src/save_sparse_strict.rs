//! Zero-allocation depth-bounded strict MessagePack pre-scanner for `TTD2` payloads.
//!
//! Runs before `rmp-serde` on Tag-2 full worlds and Tag-3 `RestOwned` tails so that:
//! - Non-finite `f32`/`f64` markers (`0xca`/`0xcb`) inside `serde_json::Value` fields fail
//!   closed with [`sim_core::SimError::SaveCorrupt`] instead of silently coercing to `Null`.
//! - Duplicate map keys at any nesting depth fail closed instead of silently overwriting
//!   earlier entries in `IndexMap`/`OrdMap`/`serde_json::Map` or hand-written visitors.

use std::collections::BTreeSet;

use sim_core::{SimError, SimResult};
use sim_state::{SessionState, WorldDb, parse_godot_u64};

use crate::save::SaveMeta;
use crate::save_sparse_io::corrupt;

/// Canonicalized MessagePack scalar map key used to detect duplicates across distinct wire
/// widths (e.g., `fixstr "a"` vs `str8 "a"`, or `fixint 1` vs `uint8 1` vs `int8 1`).
///
/// Binary (`0xc4..=0xc6`), Ext, Array, and Map markers are rejected as map keys so
/// `rmp-serde`'s `StringVisitor::visit_bytes` cannot collide `Bin(b"k")` with `Str("k")`,
/// and non-canonical complex keys cannot bypass duplicate detection.
#[derive(PartialEq, Eq, PartialOrd, Ord)]
enum MapKey<'a> {
    Nil,
    Bool(bool),
    PosInt(u64),
    NegInt(i64),
    Float(u64),
    Str(&'a [u8]),
}

struct Scanner<'a> {
    input: &'a [u8],
    pos: usize,
}

impl<'a> Scanner<'a> {
    const fn new(input: &'a [u8]) -> Self {
        Self { input, pos: 0 }
    }

    const fn remaining(&self) -> usize {
        self.input.len().saturating_sub(self.pos)
    }

    fn take_u8(&mut self) -> SimResult<u8> {
        let Some(&b) = self.input.get(self.pos) else {
            return Err(corrupt("truncated msgpack payload"));
        };
        self.pos += 1;
        Ok(b)
    }

    fn take_slice(&mut self, len: usize) -> SimResult<&'a [u8]> {
        let rest = self.input.get(self.pos..).unwrap_or(&[]);
        let Some(slice) = rest.get(..len) else {
            return Err(corrupt("truncated msgpack payload"));
        };
        self.pos += len;
        Ok(slice)
    }

    fn take_u16(&mut self) -> SimResult<u16> {
        let b = self.take_slice(2)?;
        Ok(u16::from_be_bytes([b[0], b[1]]))
    }

    fn take_u32(&mut self) -> SimResult<u32> {
        let b = self.take_slice(4)?;
        Ok(u32::from_be_bytes([b[0], b[1], b[2], b[3]]))
    }

    fn take_u64(&mut self) -> SimResult<u64> {
        let b = self.take_slice(8)?;
        Ok(u64::from_be_bytes([
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
        ]))
    }

    fn scan_array(&mut self, len: usize, depth: usize) -> SimResult<()> {
        if depth == 0 {
            return Err(corrupt("msgpack nesting depth exceeded"));
        }
        if len > self.remaining() {
            return Err(corrupt("msgpack array length exceeds remaining bytes"));
        }
        for _ in 0..len {
            self.scan_value(depth - 1)?;
        }
        Ok(())
    }

    fn scan_map(&mut self, len: usize, depth: usize) -> SimResult<()> {
        if depth == 0 {
            return Err(corrupt("msgpack nesting depth exceeded"));
        }
        if len
            .checked_mul(2)
            .is_none_or(|min_b| min_b > self.remaining())
        {
            return Err(corrupt("msgpack map length exceeds remaining bytes"));
        }
        if len <= 16 {
            let mut seen: Vec<MapKey<'a>> = Vec::with_capacity(len);
            for _ in 0..len {
                let key = self.scan_map_key()?;
                if seen.contains(&key) {
                    return Err(corrupt("duplicate map key in msgpack payload"));
                }
                seen.push(key);
                self.scan_value(depth - 1)?;
            }
        } else {
            let mut seen: BTreeSet<MapKey<'a>> = BTreeSet::new();
            for _ in 0..len {
                let key = self.scan_map_key()?;
                if !seen.insert(key) {
                    return Err(corrupt("duplicate map key in msgpack payload"));
                }
                self.scan_value(depth - 1)?;
            }
        }
        Ok(())
    }

    fn scan_map_key(&mut self) -> SimResult<MapKey<'a>> {
        let marker = self.take_u8()?;
        match marker {
            0x00..=0x7f => Ok(MapKey::PosInt(u64::from(marker))),
            0xa0..=0xbf => {
                let len = usize::from(marker & 0x1f);
                Ok(MapKey::Str(self.take_slice(len)?))
            }
            0xc0 => Ok(MapKey::Nil),
            0xc1 => Err(corrupt("invalid msgpack marker 0xc1")),
            0xc2 => Ok(MapKey::Bool(false)),
            0xc3 => Ok(MapKey::Bool(true)),
            0xca => {
                let b = self.take_slice(4)?;
                let val = f32::from_be_bytes([b[0], b[1], b[2], b[3]]);
                if !val.is_finite() {
                    return Err(corrupt("non-finite f32 in msgpack payload"));
                }
                let f = f64::from(val);
                let canon = if f == 0.0 { 0.0 } else { f };
                Ok(MapKey::Float(canon.to_bits()))
            }
            0xcb => {
                let b = self.take_slice(8)?;
                let val = f64::from_be_bytes([b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]]);
                if !val.is_finite() {
                    return Err(corrupt("non-finite f64 in msgpack payload"));
                }
                let canon = if val == 0.0 { 0.0 } else { val };
                Ok(MapKey::Float(canon.to_bits()))
            }
            0xcc => Ok(MapKey::PosInt(u64::from(self.take_u8()?))),
            0xcd => Ok(MapKey::PosInt(u64::from(self.take_u16()?))),
            0xce => Ok(MapKey::PosInt(u64::from(self.take_u32()?))),
            0xcf => Ok(MapKey::PosInt(self.take_u64()?)),
            0xd0 => Ok(signed_key(i64::from(self.take_u8()? as i8))),
            0xd1 => Ok(signed_key(i64::from(self.take_u16()? as i16))),
            0xd2 => Ok(signed_key(i64::from(self.take_u32()? as i32))),
            0xd3 => Ok(signed_key(self.take_u64()? as i64)),
            0xd9 => {
                let len = usize::from(self.take_u8()?);
                Ok(MapKey::Str(self.take_slice(len)?))
            }
            0xda => {
                let len = usize::from(self.take_u16()?);
                Ok(MapKey::Str(self.take_slice(len)?))
            }
            0xdb => {
                let len = self.take_u32()? as usize;
                Ok(MapKey::Str(self.take_slice(len)?))
            }
            0xe0..=0xff => Ok(MapKey::NegInt(i64::from(marker as i8))),
            0x80..=0x9f | 0xc4..=0xc9 | 0xd4..=0xd8 | 0xdc..=0xdf => Err(corrupt(
                "invalid non-string/non-scalar map key in msgpack payload",
            )),
        }
    }

    fn scan_value(&mut self, depth: usize) -> SimResult<()> {
        let marker = self.take_u8()?;
        match marker {
            0x00..=0x7f | 0xc0 | 0xc2 | 0xc3 | 0xe0..=0xff => Ok(()),
            0x80..=0x8f => self.scan_map(usize::from(marker & 0x0f), depth),
            0x90..=0x9f => self.scan_array(usize::from(marker & 0x0f), depth),
            0xa0..=0xbf => {
                let _ = self.take_slice(usize::from(marker & 0x1f))?;
                Ok(())
            }
            0xc1 => Err(corrupt("invalid msgpack marker 0xc1")),
            0xc4 => {
                let len = usize::from(self.take_u8()?);
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xc5 => {
                let len = usize::from(self.take_u16()?);
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xc6 => {
                let len = self.take_u32()? as usize;
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xc7 => {
                let len = usize::from(self.take_u8()?);
                let _ = self.take_u8()?;
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xc8 => {
                let len = usize::from(self.take_u16()?);
                let _ = self.take_u8()?;
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xc9 => {
                let len = self.take_u32()? as usize;
                let _ = self.take_u8()?;
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xca => {
                let b = self.take_slice(4)?;
                let val = f32::from_be_bytes([b[0], b[1], b[2], b[3]]);
                if !val.is_finite() {
                    return Err(corrupt("non-finite f32 in msgpack payload"));
                }
                Ok(())
            }
            0xcb => {
                let b = self.take_slice(8)?;
                let val = f64::from_be_bytes([b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]]);
                if !val.is_finite() {
                    return Err(corrupt("non-finite f64 in msgpack payload"));
                }
                Ok(())
            }
            0xcc | 0xd0 => {
                let _ = self.take_u8()?;
                Ok(())
            }
            0xcd | 0xd1 => {
                let _ = self.take_u16()?;
                Ok(())
            }
            0xce | 0xd2 => {
                let _ = self.take_u32()?;
                Ok(())
            }
            0xcf | 0xd3 => {
                let _ = self.take_u64()?;
                Ok(())
            }
            0xd4 => {
                let _ = self.take_slice(2)?;
                Ok(())
            }
            0xd5 => {
                let _ = self.take_slice(3)?;
                Ok(())
            }
            0xd6 => {
                let _ = self.take_slice(5)?;
                Ok(())
            }
            0xd7 => {
                let _ = self.take_slice(9)?;
                Ok(())
            }
            0xd8 => {
                let _ = self.take_slice(17)?;
                Ok(())
            }
            0xd9 => {
                let len = usize::from(self.take_u8()?);
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xda => {
                let len = usize::from(self.take_u16()?);
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xdb => {
                let len = self.take_u32()? as usize;
                let _ = self.take_slice(len)?;
                Ok(())
            }
            0xdc => {
                let len = usize::from(self.take_u16()?);
                self.scan_array(len, depth)
            }
            0xdd => {
                let len = self.take_u32()? as usize;
                self.scan_array(len, depth)
            }
            0xde => {
                let len = usize::from(self.take_u16()?);
                self.scan_map(len, depth)
            }
            0xdf => {
                let len = self.take_u32()? as usize;
                self.scan_map(len, depth)
            }
        }
    }
}

#[inline]
const fn signed_key<'a>(v: i64) -> MapKey<'a> {
    if v >= 0 {
        MapKey::PosInt(v as u64)
    } else {
        MapKey::NegInt(v)
    }
}

/// Validates a complete MessagePack buffer strictly for finite floats, unique scalar map keys,
/// bounded nesting depth, and zero trailing bytes.
pub(crate) fn validate_msgpack_strict(bytes: &[u8], max_depth: usize) -> SimResult<()> {
    let mut scanner = Scanner::new(bytes);
    scanner.scan_value(max_depth)?;
    if scanner.pos != bytes.len() {
        return Err(corrupt("trailing bytes after msgpack payload"));
    }
    Ok(())
}

/// Validates unauthenticated `SaveMeta` header fields against the authenticated world payload
/// (`IC-W15-M3-02`, preserving legacy `meta.year == 0` headers) and enforces `season <= 3`.
pub(crate) fn verify_world_save_meta(
    meta: &SaveMeta,
    year: i32,
    season: u32,
    seed: u64,
) -> SimResult<()> {
    if season > 3 || meta.season > 3 {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "out-of-range save season: meta.season={}, payload.season={season} (expected 0..=3)",
                meta.season
            ),
        });
    }
    let meta_seed = parse_godot_u64(&meta.seed);
    let year_ok = meta.year == 0 || meta.year == year;
    if meta.season != season || meta_seed != Some(seed) || !year_ok {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "SaveMeta header mismatch: meta(year={}, season={}, seed='{}') != payload(year={year}, season={season}, seed={seed})",
                meta.year, meta.season, meta.seed
            ),
        });
    }
    Ok(())
}

/// Verifies that `session.{year,season}` are in bounds (`0..=3`) and match the world payload clock.
pub(crate) fn verify_session_clock_parity(
    session: &SessionState,
    year: i32,
    season: u32,
) -> SimResult<()> {
    if season > 3 || !(0..=3).contains(&session.season) {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "out-of-range season: payload.season={season}, session.season={}",
                session.season
            ),
        });
    }
    let year_matches = (session.year == 0 && year == 0) || session.year == i64::from(year);
    if !year_matches || session.season != i64::from(season) {
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "session clock mismatch: session(year={}, season={}) != payload(year={year}, season={season})",
                session.year, session.season
            ),
        });
    }
    Ok(())
}

/// Verifies strict parity between `session.player_id` and `db.ledger.player_id()`.
pub(crate) fn verify_session_player_parity(session: &SessionState, db: &WorldDb) -> SimResult<()> {
    let matches = match db.ledger.player_id() {
        None => session.player_id.is_empty(),
        Some(pid) => {
            crate::save_sparse::id_matches(pid, &session.player_id)
                || (session.player_id.is_empty()
                    && session.playthrough_status == "observer"
                    && crate::actions::observer::deferred_continue_succession_pid(session, db)
                        == Some(pid))
        }
    };
    if !matches {
        let expected_pid = db
            .ledger
            .player_id()
            .map_or_else(String::new, |p| p.to_string());
        return Err(SimError::SaveCorrupt {
            reason: format!(
                "session.player_id '{}' does not match ledger.player_id '{expected_pid}'",
                session.player_id
            ),
        });
    }
    Ok(())
}
