//! Tie record allocation, debt writes (Formula C), and blood feud transitions.
//!
//! Extracted from `ties/ties_ops.rs` to stay well under the 780-LOC cap (`RC03-P1-29`).

use serde_json::{Map, Value, json};
use sim_core::{PersonId, TieId};
use sim_data::TieRecord;
use sim_state::WorldDb;

use super::{TiesConfig, collect_evict_candidates, debt_s, is_empty_record, ordered_pair};

/// Ensures a canonical tie record exists between `(a, b)` ordered numerically.
/// Returns `None` if `db.alloc_id("ties")` fails (never fabricates `TieId(1)`).
pub fn try_ensure_tie_record(db: &mut WorldDb, a: PersonId, b: PersonId) -> Option<TieId> {
    if let Some(tid) = db.tie_by_pair(a, b) {
        return Some(tid);
    }
    let (lo, hi) = ordered_pair(a, b);
    let raw = db.alloc_id("ties");
    let tid = TieId::from_u32(raw)?;
    let rec = TieRecord {
        id: tid.to_string(),
        a: lo.to_string(),
        b: hi.to_string(),
        ..TieRecord::default()
    };
    db.upsert_tie(tid, rec);
    Some(tid)
}

/// Ensures a canonical tie record exists between `(a, b)` ordered numerically.
/// Kept for external `sim-session` compatibility; prefer [`try_ensure_tie_record`] inside `sim-world`.
/// Allocates via `db.ties.next_id()` if `alloc_id` returns `0` (never fabricates `TieId(1)`, `RC6-03-P3-13`).
pub fn ensure_tie_record(db: &mut WorldDb, a: PersonId, b: PersonId) -> TieId {
    if let Some(tid) = try_ensure_tie_record(db, a, b) {
        return tid;
    }
    let next_raw = db.ties.next_id().max(1);
    TieId::from_u32(next_raw).unwrap_or_else(|| TieId::new(std::num::NonZeroU32::MIN))
}

/// Request bundle for [`write_debt_opts`].
#[derive(Debug, Clone)]
pub struct DebtWriteReq {
    pub debtor: PersonId,
    pub creditor: PersonId,
    pub delta_units: i64,
    pub season: i64,
    pub cause: Value,
    pub floor: bool,
}

/// Writes or nets a debt (`debtor` owes `creditor`), matching v1 `ties.gd:1049-1088`.
pub fn write_debt(
    cfg: &TiesConfig,
    db: &mut WorldDb,
    debtor: PersonId,
    creditor: PersonId,
    delta_units: i64,
    season: i64,
    cause: Value,
) {
    write_debt_opts(
        cfg,
        db,
        &DebtWriteReq {
            debtor,
            creditor,
            delta_units,
            season,
            cause,
            floor: false,
        },
    );
}

/// Writes or nets a debt with explicit `floor` semantics and new-record cap enforcement (`RC03-P1-29`).
pub fn write_debt_opts(cfg: &TiesConfig, db: &mut WorldDb, req: &DebtWriteReq) {
    let (debtor, creditor, delta_units, season, floor) = (
        req.debtor,
        req.creditor,
        req.delta_units,
        req.season,
        req.floor,
    );
    let cause = req.cause.clone();
    if debtor == creditor {
        return;
    }
    let existing_tid = db.tie_by_pair(debtor, creditor);
    let delta_h = delta_units.saturating_mul(100);
    let entry_s = delta_h.clamp(0, 10_000);
    if existing_tid.is_none() {
        if delta_units <= 0 {
            return;
        }
        let mut to_evict: Vec<TieId> = Vec::new();
        for who in [debtor, creditor] {
            let Some(picked) = collect_evict_candidates(cfg, db, who, entry_s, season) else {
                return;
            };
            for etid in picked {
                if !to_evict.contains(&etid) {
                    to_evict.push(etid);
                }
            }
        }
        for etid in to_evict {
            crate::ties::ties_pin::end_record(db, etid, "evicted", season);
        }
    }
    let Some(tid) = existing_tid.or_else(|| try_ensure_tie_record(db, debtor, creditor)) else {
        return;
    };
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    let debtor_s = debtor.to_string();
    let prev = debt_s(cfg, &rec, season);
    let existing_debtor = rec
        .debt
        .as_ref()
        .and_then(Value::as_object)
        .and_then(|d| d.get("debtor"))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned();
    let (next_debtor, next_s) = if prev > 0
        && !existing_debtor.is_empty()
        && existing_debtor != debtor_s
    {
        let net = prev - delta_h;
        if net == 0 {
            rec.debt = None;
            rec.outside_cap = None;
            if is_empty_record(&rec) {
                crate::ties::ties_pin::end_record(db, tid, "cancelled", season);
            } else {
                crate::ties::ties_pin::end_part(db, debtor, creditor, "debt", "cancelled", season);
                db.upsert_tie(tid, rec);
            }
            return;
        }
        let keep_d = if net > 0 { existing_debtor } else { debtor_s };
        (keep_d, net.abs().min(10_000))
    } else if prev > 0 {
        let val = if floor {
            prev.max(delta_h)
        } else {
            prev + delta_h
        };
        if val <= 0 {
            rec.debt = None;
            rec.outside_cap = None;
            if is_empty_record(&rec) {
                crate::ties::ties_pin::end_record(db, tid, "cancelled", season);
            } else {
                crate::ties::ties_pin::end_part(db, debtor, creditor, "debt", "cancelled", season);
                db.upsert_tie(tid, rec);
            }
            return;
        }
        (debtor_s, val.min(10_000))
    } else {
        if delta_units <= 0 {
            return;
        }
        (debtor_s, delta_h.min(10_000))
    };
    rec.debt = Some(json!({
        "debtor": next_debtor,
        "s": next_s,
        "set": season,
        "cause": cause,
    }));
    rec.outside_cap = None;
    db.upsert_tie(tid, rec);
    db.mark_hook_dirty(debtor);
    db.mark_hook_dirty(creditor);
}

/// Marks a directed blood feud (`holder -> target`) using the current clock season.
/// Prefer [`set_feud_at`] with an explicit `season`.
pub fn set_feud(
    db: &mut WorldDb,
    holder: PersonId,
    target: PersonId,
    inherited: bool,
    generation: i64,
    cause: Value,
) {
    let season = db
        .world
        .w_clock
        .as_ref()
        .and_then(|c| {
            if let Some(abs_s) = c.get("season").and_then(Value::as_i64) {
                return Some(abs_s);
            }
            let yr = c.get("year").and_then(Value::as_i64)?;
            let si = c.get("season_i").and_then(Value::as_i64)?;
            Some(yr * 4 + si)
        })
        .unwrap_or(0);
    set_feud_at(db, holder, target, inherited, generation, cause, season);
}

/// Marks a directed blood feud (`holder -> target`) at explicit `season`, ending any replaced
/// `enmity`, `friend`, or `rival` soft part cleanly (`RC03-P1-29`).
pub fn set_feud_at(
    db: &mut WorldDb,
    holder: PersonId,
    target: PersonId,
    inherited: bool,
    generation: i64,
    cause: Value,
    season: i64,
) {
    if holder == target {
        return;
    }
    let Some(tid) = try_ensure_tie_record(db, holder, target) else {
        return;
    };
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return;
    };
    let holder_s = holder.to_string();
    let mut replaced_kind: Option<String> = None;
    if let Some(Value::Object(mut soft)) = rec.soft.take() {
        let sk = soft
            .get("kind")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        if sk == "enmity" {
            if let Some(Value::Object(mut dir)) = soft.remove("dir") {
                if dir.remove(&holder_s).is_some() {
                    replaced_kind = Some(sk);
                }
                if !dir.is_empty() {
                    soft.insert("dir".to_owned(), Value::Object(dir));
                    rec.soft = Some(Value::Object(soft));
                }
            }
        } else if !sk.is_empty() {
            replaced_kind = Some(sk);
        }
    }
    if let Some(rk) = replaced_kind {
        crate::ties::ties_pin::end_part(db, holder, target, &rk, "replaced", season);
    }
    rec.outside_cap = None;
    let mut feud = match rec.feud.take() {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    feud.insert(
        holder_s,
        json!({"inherited": inherited, "generation": generation, "cause": cause, "set": season}),
    );
    rec.feud = Some(Value::Object(feud));
    db.upsert_tie(tid, rec);
    db.mark_hook_dirty(holder);
    db.mark_hook_dirty(target);
}
