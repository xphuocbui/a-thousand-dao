//! Pinned bond lifecycle (`dao_lu`, `ket_nghia`, `su_do`, `kin`) and tie end cleanup.

use serde_json::{Map, Value, json};
use sim_core::{PersonId, TieId};
use sim_state::WorldDb;

use crate::memories;
use crate::ties::ties_ops::{ensure_tie_record, has_pin};

/// Pins a `dao_lu` bond enforcing mutual exclusion against `ket_nghia`, `su_do`, and `kin`.
pub fn pin_dao_lu(
    db: &mut WorldDb,
    a: PersonId,
    b: PersonId,
    season: i64,
    allow_taboo: bool,
) -> bool {
    if a == b {
        return false;
    }
    if has_pin(db, a, b, "ket_nghia")
        || has_pin(db, a, b, "kin")
        || (!allow_taboo && has_pin(db, a, b, "su_do"))
    {
        return false;
    }
    let existed = db.tie_by_pair(a, b).is_some();
    let tid = ensure_tie_record(db, a, b);
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return false;
    };
    let mut pin = match rec.pin.take() {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    pin.insert("dao_lu".to_owned(), Value::Bool(true));
    rec.pin = Some(Value::Object(pin));
    db.upsert_tie(tid, rec);
    if existed {
        db.rebuild_indices();
    }
    sync_spouse_pair(db, a, b);
    let year = (season / 4) as i32;
    let s = (season.rem_euclid(4)) as u32;
    memories::record_structured_memory(
        db,
        a,
        memories::MemoryInput {
            kind: "dao_lu_bond",
            event_id: "",
            text_key: "mem.dao_lu_bond",
            counterpart: Some(b),
            year,
            season: s,
        },
    );
    memories::record_structured_memory(
        db,
        b,
        memories::MemoryInput {
            kind: "dao_lu_bond",
            event_id: "",
            text_key: "mem.dao_lu_bond",
            counterpart: Some(a),
            year,
            season: s,
        },
    );
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
    true
}

/// Pins a non-`dao_lu` tie kind (`kin`, `ket_nghia`, `companion`, or `su_do` where `a` is master).
pub fn add_pinned(db: &mut WorldDb, a: PersonId, b: PersonId, kind: &str, season: i64) -> bool {
    if a == b {
        return false;
    }
    if kind == "dao_lu" {
        return pin_dao_lu(db, a, b, season, false);
    }
    if kind == "ket_nghia" && (has_pin(db, a, b, "dao_lu") || has_pin(db, a, b, "su_do")) {
        return false;
    }
    if kind == "su_do" && (has_pin(db, a, b, "ket_nghia") || has_pin(db, a, b, "dao_lu")) {
        return false;
    }
    let existed = db.tie_by_pair(a, b).is_some();
    let tid = ensure_tie_record(db, a, b);
    let Some(mut rec) = db.ties.get(tid).cloned() else {
        return false;
    };
    let mut pin = match rec.pin.take() {
        Some(Value::Object(m)) => m,
        _ => Map::new(),
    };
    let val = if kind == "su_do" {
        Value::String(a.to_string())
    } else {
        Value::Bool(true)
    };
    pin.insert(kind.to_owned(), val);
    rec.pin = Some(Value::Object(pin));
    db.upsert_tie(tid, rec);
    if existed {
        db.rebuild_indices();
    }
    if kind == "su_do"
        && let Some(disciple) = db.people.get_mut(b)
    {
        disciple.master_id = Some(a.to_string());
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
    true
}

/// Cleans up side effects when one pinned or debt part ends (`dao_lu`, `ket_nghia`, `su_do`).
pub fn end_part(db: &mut WorldDb, a: PersonId, b: PersonId, part: &str, reason: &str, season: i64) {
    let year = (season / 4) as i32;
    let s = (season.rem_euclid(4)) as u32;
    let a_s = a.to_string();
    let b_s = b.to_string();
    match part {
        "dao_lu" => {
            clear_spouse_field(db, a, &b_s, reason, year, s);
            clear_spouse_field(db, b, &a_s, reason, year, s);
        }
        "su_do" => {
            clear_master_field(db, a, &b_s, reason);
            clear_master_field(db, b, &a_s, reason);
        }
        "ket_nghia" if reason == "betrayed" => {
            memories::append_life_ledger(
                db,
                a,
                &memories::LedgerEntryInput {
                    kind: "betrayal",
                    importance: 8,
                    event_id: "",
                    text_key: "ledger.betrayal",
                    year,
                    season: s,
                    other_id: &b_s,
                },
            );
            memories::append_life_ledger(
                db,
                b,
                &memories::LedgerEntryInput {
                    kind: "betrayal",
                    importance: 8,
                    event_id: "",
                    text_key: "ledger.betrayal",
                    year,
                    season: s,
                    other_id: &a_s,
                },
            );
        }
        _ => {}
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
}

/// Ends and removes an entire tie record, firing cleanup for every active pin part.
pub fn end_record(db: &mut WorldDb, tid: TieId, reason: &str, season: i64) {
    let Some(rec) = db.remove_tie(tid) else {
        return;
    };
    let (Ok(a), Ok(b)) = (rec.a.parse::<PersonId>(), rec.b.parse::<PersonId>()) else {
        return;
    };
    if let Some(Value::Object(pin)) = rec.pin.as_ref() {
        for k in ["dao_lu", "su_do", "ket_nghia"] {
            if pin.contains_key(k) {
                end_part(db, a, b, k, reason, season);
            }
        }
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
}

fn sync_spouse_pair(db: &mut WorldDb, a: PersonId, b: PersonId) {
    let bs = b.to_string();
    let as_ = a.to_string();
    if let Some(pa) = db.people.get_mut(a) {
        pa.spouse_id = Some(bs);
        pa.marital_status = Some("married".to_owned());
    }
    if let Some(pb) = db.people.get_mut(b) {
        pb.spouse_id = Some(as_);
        pb.marital_status = Some("married".to_owned());
    }
}

fn clear_spouse_field(
    db: &mut WorldDb,
    pid: PersonId,
    other_s: &str,
    reason: &str,
    year: i32,
    season: u32,
) {
    if let Some(p) = db.people.get_mut(pid) {
        if p.spouse_id.as_deref() == Some(other_s) {
            p.spouse_id = None;
        }
        p.past_spouses.push(json!({
            "id": other_s,
            "reason": reason,
            "year": year,
            "season": season,
        }));
        if reason == "betrayed" || reason == "divorced" || reason == "parted" {
            p.marital_status = Some("divorced".to_owned());
        }
    }
    if reason == "betrayed" {
        memories::record_structured_memory(
            db,
            pid,
            memories::MemoryInput {
                kind: "betrayal",
                event_id: "",
                text_key: "mem.betrayal",
                counterpart: other_s.parse::<PersonId>().ok(),
                year,
                season,
            },
        );
    }
}

fn clear_master_field(db: &mut WorldDb, pid: PersonId, other_s: &str, reason: &str) {
    if let Some(p) = db.people.get_mut(pid)
        && p.master_id.as_deref() == Some(other_s)
    {
        p.past_su_do
            .push(json!({"master_id": other_s, "reason": reason}));
        p.master_id = None;
    }
}
