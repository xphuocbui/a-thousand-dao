//! Dense monotonic table preserving exact insertion order with tombstones.
//!
//! IDs are never reused; replacing an existing ID keeps its slot in insertion
//! order, while removing and re-inserting appends at the end.

use crate::ids::IdKey;

/// Sentinel stored in `slot_of` when an ID slot is empty or tombstoned.
const EMPTY_SLOT: u32 = u32::MAX;

/// Monotonic entity table indexed by a typed [`IdKey`].
#[derive(Debug, Clone)]
pub struct Table<Id: IdKey, T> {
    rows: Vec<Option<T>>,
    keys: Vec<Id>,
    slot_of: Vec<u32>,
    live: u32,
    next_id: u32,
}

impl<Id: IdKey, T> Default for Table<Id, T> {
    fn default() -> Self {
        Self::new()
    }
}

impl<Id: IdKey, T> Table<Id, T> {
    /// Creates an empty table whose first allocated ID is `1`.
    #[must_use]
    pub fn new() -> Self {
        Self {
            rows: Vec::new(),
            keys: Vec::new(),
            slot_of: Vec::new(),
            live: 0,
            next_id: 1,
        }
    }

    /// Number of currently live records.
    #[must_use]
    pub const fn len(&self) -> usize {
        self.live as usize
    }

    /// Returns `true` when there are no live records.
    #[must_use]
    pub const fn is_empty(&self) -> bool {
        self.live == 0
    }

    /// Next monotonic integer ID that [`Self::alloc`] will assign.
    #[must_use]
    pub const fn next_id(&self) -> u32 {
        self.next_id
    }

    /// Raises `next_id` to at least `floor` (never below `1`) so future
    /// allocations never reuse tombstoned IDs after reload or import.
    pub fn set_next_id_floor(&mut self, floor: u32) {
        self.next_id = self.next_id.max(floor.max(1));
    }

    /// Returns `true` when `id` refers to a live record.
    #[must_use]
    pub fn contains_key(&self, id: Id) -> bool {
        self.get(id).is_some()
    }

    /// Allocates a fresh monotonic ID using `make_value` and appends it.
    pub fn alloc(&mut self, make_value: impl FnOnce(Id) -> T) -> Option<Id> {
        let raw = self.next_id;
        let id = Id::from_raw(raw)?;
        self.next_id = raw.checked_add(1)?;
        let value = make_value(id);
        self.insert_with_id(id, value);
        Some(id)
    }

    /// Inserts `value` under an explicit `id`, returning the previous value if replaced.
    pub fn insert(&mut self, id: Id, value: T) -> Option<T> {
        self.insert_with_id(id, value)
    }

    /// Inserts `value` under an explicit `id`.
    ///
    /// Replaces in-place if `id` is already live; otherwise appends to the
    /// insertion-order log and advances `next_id` past `id`.
    pub fn insert_with_id(&mut self, id: Id, value: T) -> Option<T> {
        let idx = id.get() as usize;
        if self.slot_of.len() <= idx {
            self.slot_of.resize(idx + 1, EMPTY_SLOT);
        }
        if self.next_id <= id.get() {
            self.next_id = id.get().saturating_add(1);
        }
        let existing_slot = self.slot_of[idx];
        if existing_slot != EMPTY_SLOT {
            return self.rows[existing_slot as usize].replace(value);
        }
        let slot = self.rows.len();
        let slot_u32 = u32::try_from(slot).ok()?;
        self.rows.push(Some(value));
        self.keys.push(id);
        self.slot_of[idx] = slot_u32;
        self.live = self.live.saturating_add(1);
        None
    }

    /// Returns a shared reference to the live row for `id`.
    #[must_use]
    pub fn get(&self, id: Id) -> Option<&T> {
        let slot = *self.slot_of.get(id.get() as usize)?;
        if slot == EMPTY_SLOT {
            return None;
        }
        self.rows.get(slot as usize)?.as_ref()
    }

    /// Returns a mutable reference to the live row for `id`.
    #[must_use]
    pub fn get_mut(&mut self, id: Id) -> Option<&mut T> {
        let slot = *self.slot_of.get(id.get() as usize)?;
        if slot == EMPTY_SLOT {
            return None;
        }
        self.rows.get_mut(slot as usize)?.as_mut()
    }

    /// Removes `id`, leaving a tombstone so remaining order is preserved.
    pub fn remove(&mut self, id: Id) -> Option<T> {
        let slot_entry = self.slot_of.get_mut(id.get() as usize)?;
        let slot = *slot_entry;
        if slot == EMPTY_SLOT {
            return None;
        }
        *slot_entry = EMPTY_SLOT;
        let removed = self.rows.get_mut(slot as usize)?.take();
        if removed.is_some() {
            self.live = self.live.saturating_sub(1);
        }
        removed
    }

    /// Iterates live `(id, &value)` pairs in exact insertion order.
    pub fn iter(&self) -> impl Iterator<Item = (Id, &T)> {
        self.keys
            .iter()
            .copied()
            .zip(self.rows.iter())
            .filter_map(|(id, row)| row.as_ref().map(|v| (id, v)))
    }

    /// Iterates live `(id, &mut value)` pairs in exact insertion order.
    pub fn iter_mut(&mut self) -> impl Iterator<Item = (Id, &mut T)> {
        self.keys
            .iter()
            .copied()
            .zip(self.rows.iter_mut())
            .filter_map(|(id, row)| row.as_mut().map(|v| (id, v)))
    }

    /// Iterates live IDs in exact insertion order.
    pub fn keys(&self) -> impl Iterator<Item = Id> + '_ {
        self.iter().map(|(id, _)| id)
    }

    /// Iterates shared references to live values in exact insertion order.
    pub fn values(&self) -> impl Iterator<Item = &T> + '_ {
        self.iter().map(|(_, v)| v)
    }

    /// Compacts tombstones while preserving exact insertion order.
    pub fn compact(&mut self) {
        let mut new_rows = Vec::with_capacity(self.live as usize);
        let mut new_keys = Vec::with_capacity(self.live as usize);
        for (id, row) in self.keys.iter().copied().zip(self.rows.drain(..)) {
            if let Some(value) = row {
                let new_slot = new_rows.len() as u32;
                self.slot_of[id.get() as usize] = new_slot;
                new_keys.push(id);
                new_rows.push(Some(value));
            }
        }
        self.rows = new_rows;
        self.keys = new_keys;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ids::PersonId;

    #[test]
    fn insertion_order_replace_remove_and_compact() {
        let mut t: Table<PersonId, &str> = Table::new();
        let a = t.alloc(|_| "a").unwrap();
        let b = t.alloc(|_| "b").unwrap();
        let c = t.alloc(|_| "c").unwrap();
        t.insert(b, "b2");
        assert!(t.contains_key(b));
        assert_eq!(
            t.iter().map(|(id, v)| (id, *v)).collect::<Vec<_>>(),
            vec![(a, "a"), (b, "b2"), (c, "c")]
        );
        for (_, v) in t.iter_mut() {
            if *v == "b2" {
                *v = "b2m";
            }
        }
        assert_eq!(t.remove(b), Some("b2m"));
        assert!(!t.contains_key(b));
        t.insert_with_id(b, "b3");
        assert_eq!(
            t.iter().map(|(id, v)| (id, *v)).collect::<Vec<_>>(),
            vec![(a, "a"), (c, "c"), (b, "b3")]
        );
        t.compact();
        assert_eq!(t.get(b), Some(&"b3"));
        assert_eq!(
            t.iter().map(|(id, v)| (id, *v)).collect::<Vec<_>>(),
            vec![(a, "a"), (c, "c"), (b, "b3")]
        );
    }

    #[test]
    fn set_next_id_floor_is_monotonic_and_non_zero() {
        let mut t: Table<PersonId, &str> = Table::new();
        t.set_next_id_floor(0);
        assert_eq!(t.next_id(), 1);
        let p1 = t.alloc(|_| "one").unwrap();
        let p2 = t.alloc(|_| "two").unwrap();
        assert_eq!((p1.get(), p2.get(), t.next_id()), (1, 2, 3));
        t.set_next_id_floor(2);
        assert_eq!(t.next_id(), 3);
        t.set_next_id_floor(10);
        assert_eq!(t.next_id(), 10);
        assert_eq!(t.alloc(|_| "ten").unwrap().get(), 10);
    }
}
