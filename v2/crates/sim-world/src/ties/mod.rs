//! Relationship ties, families, and 7-pass numeric `_id_key` tick (`S8b_ties`).
//!
//! Preserves the frozen cross-crate seam [`enqueue_tie_op`] used by `sim-story`.

pub mod families;
pub mod tie_inherit;
pub mod tie_tick;
pub mod ties_ops;
pub mod ties_pin;

use serde_json::{Value, json};
use sim_core::PersonId;
use sim_state::WorldDb;

pub use families::{Families, apply_widow_transition, apply_widow_transition_with_killer};
pub use tie_inherit::{CloseTies, close_ties};
pub use tie_tick::{TieOp, TieTickResult, harden, hook_pass, run_s8b_ties};
pub use ties_ops::{
    DebtWriteReq, SoftWrite, TiesConfig, cap, dao_lu_of, debt_s, enmity_value, evict_s, has_pin,
    is_pinned, master_of, notable, set_feud, set_feud_at, soft_level, soft_limit, soft_only,
    soft_s, sweep_person, tie_value, try_ensure_tie_record, write_debt, write_debt_opts,
    write_soft,
};
pub use ties_pin::{
    add_pinned, add_pinned_checked, add_pinned_opts, end_part, end_record, pin_dao_lu,
    pin_dao_lu_checked, pin_dao_lu_full,
};

/// Canonical relationship writer namespace mirroring `gameplay/relationships/ties.gd`.
pub struct Ties;

impl Ties {
    /// Single canonical writer for `su_do` master-disciple bonds (`npc-relationships-built.md`),
    /// keeping `disciple.master_id`, the `pin["su_do"]` tie record, `su_mon` lineage enrollment,
    /// and `hook_dirty` flags strictly symmetric (`RC-039`).
    pub fn set_master(
        db: &mut WorldDb,
        disciple: PersonId,
        master: Option<PersonId>,
        season: i64,
    ) -> bool {
        let Some(master_id) = master else {
            return clear_master_bond(db, disciple, season);
        };
        if master_id == disciple || is_master_ancestor(db, master_id, disciple) {
            return false;
        }
        let (Some(pm), Some(pd)) = (db.people.get(master_id), db.people.get(disciple)) else {
            return false;
        };
        if !pm.alive || !pd.alive || pm.is_beast || pd.is_beast {
            return false;
        }
        let master_s = master_id.to_string();
        if let Some(existing_m) = master_of(db, disciple)
            && existing_m != master_id
        {
            return false;
        }
        if let Some(raw_m) = pd
            .master_id
            .as_deref()
            .filter(|s| !s.is_empty() && *s != master_s)
            .and_then(|s| s.parse::<PersonId>().ok())
            && db.people.get(raw_m).is_some_and(|p| p.alive)
        {
            return false;
        }
        if master_of(db, disciple) == Some(master_id) {
            if let Some(d_mut) = db.people.get_mut(disciple) {
                d_mut.master_id = Some(master_s);
            }
            crate::demographics::s2_bt_helpers::enroll_disciple_su_mon_lineage(
                db, master_id, disciple,
            );
            db.mark_hook_dirty(master_id);
            db.mark_hook_dirty(disciple);
            return true;
        }
        ties_pin::add_pinned_checked(db, master_id, disciple, "su_do", season, false, true)
    }
}

/// Returns `true` when `target` is `start` or reachable along master links (`master_of` or
/// `PersonRecord::master_id`) starting from `start`, preventing multi-hop `su_do` cycles (`RC-W2C-03`).
pub(crate) fn is_master_ancestor(db: &WorldDb, start: PersonId, target: PersonId) -> bool {
    let mut visited = std::collections::BTreeSet::<u32>::new();
    let mut stack = vec![start];
    while let Some(cur) = stack.pop() {
        if cur == target {
            return true;
        }
        if !visited.insert(sim_core::IdKey::get(cur)) || visited.len() > 256 {
            continue;
        }
        if let Some(m) = master_of(db, cur) {
            stack.push(m);
        }
        if let Some(raw_m) = db
            .people
            .get(cur)
            .and_then(|p| p.master_id.as_deref())
            .filter(|s| !s.is_empty())
            .and_then(|s| s.parse::<PersonId>().ok())
        {
            stack.push(raw_m);
        }
    }
    false
}

fn clear_master_bond(db: &mut WorldDb, disciple: PersonId, season: i64) -> bool {
    let mut changed = false;
    let mut masters: Vec<PersonId> = Vec::new();
    if let Some(m) = master_of(db, disciple) {
        masters.push(m);
    }
    if let Some(raw_m) = db
        .people
        .get(disciple)
        .and_then(|p| p.master_id.as_deref())
        .filter(|s| !s.is_empty())
        .and_then(|s| s.parse::<PersonId>().ok())
        && !masters.contains(&raw_m)
    {
        masters.push(raw_m);
    }
    for m in masters {
        if let Some(tid) = db.tie_by_pair(m, disciple)
            && let Some(mut rec) = db.ties.get(tid).cloned()
            && let Some(Value::Object(mut pin)) = rec.pin.take()
            && pin.remove("su_do").is_some()
        {
            if !pin.is_empty() {
                rec.pin = Some(Value::Object(pin));
            }
            if ties_ops::is_empty_record(&rec) {
                let _ = db.remove_tie(tid);
            } else {
                db.upsert_tie(tid, rec);
            }
            ties_pin::end_part(db, m, disciple, "su_do", "parted", season);
            changed = true;
        }
        db.mark_hook_dirty(m);
    }
    if let Some(d_mut) = db.people.get_mut(disciple)
        && d_mut.master_id.take().is_some()
    {
        changed = true;
    }
    if changed {
        db.mark_hook_dirty(disciple);
    }
    changed
}

/// Enqueues a deferred relationship tie operation into `db.world.w_tie_queue`.
pub fn enqueue_tie_op(db: &mut WorldDb, op_kind: &str, a: PersonId, b: PersonId, payload: Value) {
    let queue_map = db.world.w_tie_queue.get_or_insert_with(Default::default);
    let entry = json!({
        "op": op_kind,
        "kind": op_kind,
        "a": a.to_string(),
        "b": b.to_string(),
        "payload": payload,
    });
    match queue_map.get_mut("queue") {
        Some(Value::Array(arr)) => arr.push(entry),
        _ => {
            queue_map.insert("queue".to_owned(), Value::Array(vec![entry]));
        }
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
}

#[cfg(test)]
mod tests {
    use super::*;
    use sim_data::PersonRecord;

    fn mk_person(db: &mut WorldDb, raw: u32) -> PersonId {
        let pid = PersonId::from_u32(raw).unwrap_or_else(|| unreachable!());
        db.upsert_person(
            pid,
            PersonRecord {
                id: pid.to_string(),
                name: format!("N{raw}"),
                alive: true,
                age: 25.0,
                realm_index: 3,
                ..PersonRecord::default()
            },
        );
        pid
    }

    #[test]
    fn story_tie_ops_and_enmity_precedence() {
        let mut db = WorldDb::new();
        let a = mk_person(&mut db, 1);
        let b = mk_person(&mut db, 2);
        let c = mk_person(&mut db, 3);
        let d = mk_person(&mut db, 4);
        let cfg = TiesConfig::default();

        // Story-style pin_* and soft_* ops with `s` instead of `delta` and top-level `a`/`b`.
        enqueue_tie_op(&mut db, "pin_dao_lu", a, b, json!({}));
        enqueue_tie_op(&mut db, "pin_ket_nghia", a, c, json!({}));
        enqueue_tie_op(&mut db, "pin_su_do", b, c, json!({}));
        enqueue_tie_op(&mut db, "soft_grudge", a, d, json!({"s": 40}));
        let _ = run_s8b_ties(&mut db, &cfg, 100);
        assert!(has_pin(&db, a, b, "dao_lu"));
        assert!(has_pin(&db, a, c, "ket_nghia"));
        assert!(has_pin(&db, b, c, "su_do"));
        assert!(enmity_value(&cfg, &db, a, d, 100) < 0.0);

        // Lower-priority friend/rival writes must NOT wipe active directional enmity.
        enqueue_tie_op(&mut db, "soft_friend", a, d, json!({"s": 25}));
        enqueue_tie_op(&mut db, "soft_rival", a, d, json!({"s": 25}));
        let _ = run_s8b_ties(&mut db, &cfg, 101);
        assert!(enmity_value(&cfg, &db, a, d, 101) < 0.0);

        // `end` with empty payload must still read top-level `a`/`b`.
        enqueue_tie_op(&mut db, "end", a, c, json!({"reason": "parted"}));
        let _ = run_s8b_ties(&mut db, &cfg, 102);
        assert!(!has_pin(&db, a, c, "ket_nghia"));
    }
}
