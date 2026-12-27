//! Godot v3 JSON compatibility normalizers and strict auction escrow seeding for `import_tables.rs`.
//!
//! Normalizes v1 `agent["travel"]` keys (`origin_id`/`dest_id`/`eta_seasons`), backfills
//! `ItemRecord.template_id` from string `template` slugs, deduplicates repeated auction
//! `lot_id`s before escrow seeding, and enforces fail-closed listing-fee escrow holds for
//! both player and NPC consignors.

use std::collections::BTreeSet;

use serde_json::{Map, Value};
use sim_core::{OrdMap, PersonId, SimError, SimResult};
use sim_data::{AuctionRecord, ItemRecord};

use crate::ledger::{FeeLotKey, Holder};
use crate::world_db::WorldDb;

/// Largest whole-stone count represented exactly in IEEE-754 `f64` (`2^53`).
const MAX_EXACT_WHOLE_STONES: i64 = 1_i64 << 53;

/// Non-destructively mirrors v1 `agent["travel"]` keys (`origin_id` -> `origin`,
/// `dest_id` -> `dest`, `eta_seasons` -> `arrive_season = abs_season + eta_seasons.max(0)`)
/// when the v2 keys are absent, preserving all original v1 keys for lossless inspection.
pub(super) fn normalize_v1_agent_travel(obj: &mut Map<String, Value>, abs_season: i64) {
    let Some(travel) = obj
        .get_mut("agent")
        .and_then(Value::as_object_mut)
        .and_then(|ag| ag.get_mut("travel"))
        .and_then(Value::as_object_mut)
    else {
        return;
    };
    let is_absent_str = |v: &Value| v.is_null() || v.as_str().is_some_and(|s| s.trim().is_empty());
    if travel.get("origin").is_none_or(is_absent_str)
        && let Some(origin_id) = travel
            .get("origin_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    {
        travel.insert("origin".to_owned(), Value::String(origin_id));
    }
    if travel.get("dest").is_none_or(is_absent_str)
        && let Some(dest_id) = travel
            .get("dest_id")
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
    {
        travel.insert("dest".to_owned(), Value::String(dest_id));
    }
    if travel.get("arrive_season").is_none_or(Value::is_null)
        && let Some(eta) = travel.get("eta_seasons").and_then(parse_whole_i64)
    {
        let arrive = abs_season.saturating_add(eta.max(0));
        travel.insert("arrive_season".to_owned(), Value::Number(arrive.into()));
    }
}

/// Backfills `ItemRecord.template_id` from a non-empty string `template` when `template_id`
/// is `None` or empty/whitespace, without altering `rec.template` or object-valued `template`.
pub(super) fn normalize_imported_item(rec: &mut ItemRecord) {
    if rec
        .template_id
        .as_deref()
        .is_none_or(|s| s.trim().is_empty())
        && let Some(slug) = rec
            .template
            .as_ref()
            .and_then(Value::as_str)
            .map(str::trim)
            .filter(|s| !s.is_empty())
    {
        rec.template_id = Some(slug.to_owned());
    }
}

/// Deterministically deduplicates repeated non-empty `lot_id`s inside an imported auction
/// (`lot_1`, `lot_1__2`, `lot_1__3`, ...) in `O(k)` time before escrow seeding and UI keying.
///
/// Leaves empty/missing `lot_id` untouched so strict escrow validation still rejects
/// positive listing fees on unnamed lots.
pub(super) fn dedup_imported_auction_lot_ids(rec: &mut AuctionRecord) {
    let mut original_ids: BTreeSet<String> = BTreeSet::new();
    for lot in &rec.lots {
        if let Some(lid) = lot
            .as_object()
            .and_then(|o| o.get("lot_id"))
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
        {
            original_ids.insert(lid.to_owned());
        }
    }
    let mut seen: BTreeSet<String> = BTreeSet::new();
    let mut next_suffix: OrdMap<String, usize> = OrdMap::new();
    for lot in &mut rec.lots {
        let Some(lot_obj) = lot.as_object_mut() else {
            continue;
        };
        let Some(base) = lot_obj
            .get("lot_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .map(str::to_owned)
        else {
            continue;
        };
        if seen.insert(base.clone()) {
            continue;
        }
        let mut n: usize = next_suffix.get(&base).copied().unwrap_or(2);
        let unique = loop {
            let cand = format!("{base}__{n}");
            n = n.saturating_add(1);
            if !seen.contains(&cand) && !original_ids.contains(&cand) {
                break cand;
            }
        };
        next_suffix.insert(base, n);
        seen.insert(unique.clone());
        lot_obj.insert("lot_id".to_owned(), Value::String(unique));
    }
}

/// Strictly validates `reserved_listing_fee` / `escrow_held` / `lot_id` on pending lots of
/// announced or open imported auctions and seeds escrow holds for both player and NPC consignors.
pub(super) fn seed_imported_auction_escrow(
    db: &mut WorldDb,
    key: &str,
    rec: &mut AuctionRecord,
    player_id: Option<PersonId>,
) -> SimResult<()> {
    if rec.status != "announced" && rec.status != "open" {
        return Ok(());
    }
    for (idx, lot) in rec.lots.iter_mut().enumerate() {
        let Some(lot_obj) = lot.as_object_mut() else {
            continue;
        };
        let status = lot_obj
            .get("status")
            .and_then(Value::as_str)
            .unwrap_or("pending");
        if status != "pending" {
            continue;
        }
        let already_held = match lot_obj.get("escrow_held") {
            None => false,
            Some(Value::Bool(b)) => *b,
            Some(other) => {
                return Err(SimError::SaveCorrupt {
                    reason: format!(
                        "auctions[{key}].lots[{idx}].escrow_held must be a bool, got {other}"
                    ),
                });
            }
        };
        let reserved_fee = match lot_obj.get("reserved_listing_fee") {
            None => 0_i64,
            Some(v) => parse_non_negative_whole_fee(v, key, idx)?,
        };
        if already_held {
            let lid = lot_obj
                .get("lot_id")
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or("<unnamed>");
            return Err(SimError::SaveCorrupt {
                reason: format!(
                    "auctions[{key}:{lid}] marks escrow_held=true with reserved_listing_fee={reserved_fee} without a backing ledger hold"
                ),
            });
        }
        if reserved_fee == 0 {
            continue;
        }
        let lot_id = lot_obj
            .get("lot_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| SimError::SaveCorrupt {
                reason: format!(
                    "auctions[{key}].lots[{idx}] has reserved_listing_fee={reserved_fee} with missing or empty lot_id"
                ),
            })?
            .to_owned();
        let consignor_raw = lot_obj
            .get("consignor_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty())
            .ok_or_else(|| SimError::SaveCorrupt {
                reason: format!(
                    "auctions[{key}:{lot_id}] has reserved_listing_fee={reserved_fee} without valid consignor_id"
                ),
            })?;
        let cid: PersonId = consignor_raw.parse().map_err(|err| SimError::SaveCorrupt {
            reason: format!(
                "auctions[{key}:{lot_id}] invalid consignor_id '{consignor_raw}': {err}"
            ),
        })?;
        let Some(consignor) = db.people.get(cid) else {
            return Err(SimError::SaveCorrupt {
                reason: format!(
                    "auctions[{key}:{lot_id}] consignor_id '{cid}' not found in people"
                ),
            });
        };
        if player_id != Some(cid) && !consignor.alive {
            return Err(SimError::SaveCorrupt {
                reason: format!(
                    "auctions[{key}:{lot_id}] dead non-player consignor '{cid}' has reserved_listing_fee={reserved_fee}"
                ),
            });
        }
        let holder = if player_id == Some(cid) {
            Holder::Player
        } else {
            Holder::Npc(cid)
        };
        db.ledger
            .seed_escrow_hold(FeeLotKey(format!("{key}:{lot_id}")), &holder, reserved_fee)?;
        lot_obj.insert("escrow_held".to_owned(), Value::Bool(true));
    }
    Ok(())
}

fn parse_whole_i64(v: &Value) -> Option<i64> {
    v.as_i64().or_else(|| {
        v.as_f64()
            .filter(|f| {
                f.is_finite()
                    && *f == f.trunc()
                    && *f >= (i64::MIN as f64)
                    && *f < 9_223_372_036_854_775_808.0
            })
            .map(|f| f as i64)
    })
}

fn parse_non_negative_whole_fee(v: &Value, key: &str, idx: usize) -> SimResult<i64> {
    let invalid = || SimError::SaveCorrupt {
        reason: format!(
            "auctions[{key}].lots[{idx}].reserved_listing_fee must be a whole integer in 0..={MAX_EXACT_WHOLE_STONES}, got {v}"
        ),
    };
    if let Some(n) = v.as_i64() {
        if (0..=MAX_EXACT_WHOLE_STONES).contains(&n) {
            return Ok(n);
        }
        return Err(invalid());
    }
    if let Some(n) = v.as_u64() {
        if n <= MAX_EXACT_WHOLE_STONES as u64 {
            return Ok(n as i64);
        }
        return Err(invalid());
    }
    if let Some(f) = v.as_f64() {
        if f.is_finite() && f == f.trunc() && f >= 0.0 && f <= (MAX_EXACT_WHOLE_STONES as f64) {
            return Ok(f as i64);
        }
        return Err(invalid());
    }
    Err(invalid())
}
