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

pub use families::{Families, apply_widow_transition};
pub use tie_inherit::{CloseTies, close_ties};
pub use tie_tick::{TieOp, TieTickResult, harden, hook_pass, run_s8b_ties};
pub use ties_ops::{
    SoftWrite, TiesConfig, cap, dao_lu_of, debt_s, enmity_value, evict_s, has_pin, is_pinned,
    master_of, notable, set_feud, soft_level, soft_limit, soft_only, soft_s, sweep_person,
    tie_value, write_debt, write_soft,
};
pub use ties_pin::{add_pinned, end_part, end_record, pin_dao_lu};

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
    match queue_map.get_mut(&"queue".to_owned()) {
        Some(Value::Array(arr)) => arr.push(entry),
        _ => {
            queue_map.insert("queue".to_owned(), Value::Array(vec![entry]));
        }
    }
    db.mark_hook_dirty(a);
    db.mark_hook_dirty(b);
}
