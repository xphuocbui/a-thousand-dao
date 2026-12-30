//! Paged sparse-ID monotonic table preserving exact insertion order with tombstones.
//!
//! IDs are never reused; replacing an existing ID keeps its slot in insertion
//! order, while removing and re-inserting appends at the end. Lookup uses a
//! two-level paged array (`4096` slots / `16 KiB` per page) so sparse IDs near
//! [`MAX_TABLE_ID`] allocate `O(live_pages)` memory instead of `64 MiB` per table.

use crate::ids::IdKey;

/// Sentinel stored in slot pages when an ID slot is empty or tombstoned.
const EMPTY_SLOT: u32 = u32::MAX;

/// Highest ID a [`Table`] accepts.
///
/// A 200-year world uses about 16,000 item IDs; this allows 16.7 million.
/// Inserting `id == MAX_TABLE_ID` legally advances `next_id` to `MAX_TABLE_ID + 1`, which is the
/// valid exhausted-table `next_id` sentinel.
pub const MAX_TABLE_ID: u32 = 1 << 24;

/// Tombstones tolerated before [`Table::remove`] compacts the table.
const MIN_TOMBSTONES_TO_COMPACT: usize = 1_024;

/// Bit shift for each two-level slot page (`4096` entries = `16 KiB` per page).
const SLOT_PAGE_SHIFT: usize = 12;
const SLOT_PAGE_SIZE: usize = 1 << SLOT_PAGE_SHIFT;
const SLOT_PAGE_MASK: usize = SLOT_PAGE_SIZE - 1;

/// Allocates an empty slot page directly on the heap without a 16 KiB stack temporary.
fn alloc_empty_slot_page() -> Box<[u32; SLOT_PAGE_SIZE]> {
    let boxed = vec![EMPTY_SLOT; SLOT_PAGE_SIZE].into_boxed_slice();
    Box::<[u32; SLOT_PAGE_SIZE]>::try_from(boxed)
        .unwrap_or_else(|_| Box::new([EMPTY_SLOT; SLOT_PAGE_SIZE]))
}

/// Monotonic entity table indexed by a typed [`IdKey`].
#[derive(Debug, Clone)]
pub struct Table<Id: IdKey, T> {
    rows: Vec<Option<T>>,
    keys: Vec<Id>,
    /// Two-level paged sparse index mapping `id.get()` -> slot index in `rows`/`keys`.
    slot_pages: Vec<Option<Box<[u32; SLOT_PAGE_SIZE]>>>,
    /// Number of currently live IDs stored in each page of `slot_pages`.
    page_live: Vec<u16>,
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
            slot_pages: Vec::new(),
            page_live: Vec::new(),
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

    /// Number of allocated sparse-ID lookup pages currently resident in memory.
    #[must_use]
    pub fn allocated_slot_pages(&self) -> usize {
        self.slot_pages.iter().filter(|p| p.is_some()).count()
    }

    /// Approximate heap bytes occupied by the paged slot directory and resident pages.
    #[must_use]
    pub fn slot_index_bytes(&self) -> usize {
        self.slot_pages.capacity() * std::mem::size_of::<Option<Box<[u32; SLOT_PAGE_SIZE]>>>()
            + self.page_live.capacity() * std::mem::size_of::<u16>()
            + self.allocated_slot_pages() * (SLOT_PAGE_SIZE * std::mem::size_of::<u32>())
    }

    /// Raises `next_id` to at least `floor` (never below `1`) so future
    /// allocations never reuse tombstoned IDs after reload or import.
    pub fn set_next_id_floor(&mut self, floor: u32) {
        self.next_id = self.next_id.max(floor.max(1));
    }

    /// Rewinds `next_id` down to `target` for transactional rollback after removing
    /// newly inserted tail records.
    ///
    /// Never raises `next_id`, never drops below `1`, and never drops at or below
    /// the highest currently live ID (`max_live_id + 1`), so future allocations can
    /// never collide with an existing row.
    pub fn rewind_next_id(&mut self, target: u32) {
        let min_legal = self.max_live_id().map_or(1, |id| id.saturating_add(1));
        let floored = target.max(min_legal).min(MAX_TABLE_ID + 1);
        if floored < self.next_id {
            self.next_id = floored;
        }
    }

    #[inline]
    fn slot_at(&self, idx: usize) -> Option<u32> {
        let page = self.slot_pages.get(idx >> SLOT_PAGE_SHIFT)?.as_deref()?;
        let slot = page[idx & SLOT_PAGE_MASK];
        (slot != EMPTY_SLOT).then_some(slot)
    }

    fn set_slot_new(&mut self, idx: usize, slot: u32) {
        let page_idx = idx >> SLOT_PAGE_SHIFT;
        if self.slot_pages.len() <= page_idx {
            self.slot_pages.resize_with(page_idx + 1, || None);
            self.page_live.resize(page_idx + 1, 0);
        }
        let page = self.slot_pages[page_idx].get_or_insert_with(alloc_empty_slot_page);
        page[idx & SLOT_PAGE_MASK] = slot;
        self.page_live[page_idx] = self.page_live[page_idx].saturating_add(1);
    }

    fn trim_trailing_empty_pages(&mut self) {
        while self.slot_pages.last().is_some_and(Option::is_none) {
            self.slot_pages.pop();
            self.page_live.pop();
        }
    }

    fn max_live_id(&self) -> Option<u32> {
        for (page_idx, page_opt) in self.slot_pages.iter().enumerate().rev() {
            let Some(page) = page_opt.as_deref() else {
                continue;
            };
            if let Some(in_page) = page.iter().rposition(|&slot| slot != EMPTY_SLOT) {
                return Some(((page_idx << SLOT_PAGE_SHIFT) | in_page) as u32);
            }
        }
        None
    }

    /// Returns `true` when `id` refers to a live record.
    #[must_use]
    pub fn contains_key(&self, id: Id) -> bool {
        self.get(id).is_some()
    }

    /// Allocates a fresh monotonic ID using `make_value` and appends it.
    ///
    /// Returns `None`, leaving the table unchanged, once IDs pass [`MAX_TABLE_ID`].
    pub fn alloc(&mut self, make_value: impl FnOnce(Id) -> T) -> Option<Id> {
        let raw = self.next_id;
        if raw > MAX_TABLE_ID {
            return None;
        }
        let id = Id::from_raw(raw)?;
        self.try_insert_with_id(id, make_value(id)).ok()?;
        Some(id)
    }

    /// Inserts `value` under an explicit `id`, returning the previous value if replaced.
    pub fn insert(&mut self, id: Id, value: T) -> Option<T> {
        self.insert_with_id(id, value)
    }

    /// Inserts `value` under an explicit `id`.
    ///
    /// Replaces in-place if `id` is already live; otherwise appends to the
    /// insertion-order log and advances `next_id` past `id`. An `id` above
    /// [`MAX_TABLE_ID`] is refused and `value` dropped; use [`Self::try_insert_with_id`]
    /// for untrusted IDs.
    pub fn insert_with_id(&mut self, id: Id, value: T) -> Option<T> {
        self.try_insert_with_id(id, value).ok().flatten()
    }

    /// Like [`Self::insert_with_id`], but hands `value` back as `Err` when `id` is
    /// above [`MAX_TABLE_ID`] or the table is full.
    pub fn try_insert_with_id(&mut self, id: Id, value: T) -> Result<Option<T>, T> {
        if id.get() > MAX_TABLE_ID {
            return Err(value);
        }
        let idx = id.get() as usize;
        if let Some(existing_slot) = self.slot_at(idx) {
            return Ok(self.rows[existing_slot as usize].replace(value));
        }
        let Ok(slot_u32) = u32::try_from(self.rows.len()) else {
            return Err(value);
        };
        if slot_u32 == EMPTY_SLOT {
            return Err(value);
        }
        if self.next_id <= id.get() {
            self.next_id = id.get().saturating_add(1);
        }
        self.rows.push(Some(value));
        self.keys.push(id);
        self.set_slot_new(idx, slot_u32);
        self.live = self.live.saturating_add(1);
        Ok(None)
    }

    /// Position of a live `id` in the insertion-order log.
    ///
    /// Only the relative order of two slots is meaningful: compaction renumbers them.
    #[must_use]
    pub fn order_slot(&self, id: Id) -> Option<u32> {
        self.slot_at(id.get() as usize)
    }

    /// Returns a shared reference to the live row for `id`.
    #[must_use]
    pub fn get(&self, id: Id) -> Option<&T> {
        let slot = self.slot_at(id.get() as usize)?;
        self.rows.get(slot as usize)?.as_ref()
    }

    /// Returns a mutable reference to the live row for `id`.
    #[must_use]
    pub fn get_mut(&mut self, id: Id) -> Option<&mut T> {
        let slot = self.slot_at(id.get() as usize)?;
        self.rows.get_mut(slot as usize)?.as_mut()
    }

    /// Removes `id`, leaving a tombstone so remaining order is preserved.
    ///
    /// Compacts once tombstones outnumber live rows, so long runs do not grow without bound.
    pub fn remove(&mut self, id: Id) -> Option<T> {
        let idx = id.get() as usize;
        let page_idx = idx >> SLOT_PAGE_SHIFT;
        let in_page = idx & SLOT_PAGE_MASK;
        let page = self.slot_pages.get_mut(page_idx)?.as_deref_mut()?;
        let slot = page[in_page];
        if slot == EMPTY_SLOT {
            return None;
        }
        page[in_page] = EMPTY_SLOT;
        self.page_live[page_idx] = self.page_live[page_idx].saturating_sub(1);
        if self.page_live[page_idx] == 0 {
            self.slot_pages[page_idx] = None;
            self.trim_trailing_empty_pages();
        }
        let removed = self.rows.get_mut(slot as usize)?.take();
        if removed.is_some() {
            self.live = self.live.saturating_sub(1);
        }
        let tombstones = self.rows.len() - self.live as usize;
        if tombstones > (self.live as usize).max(MIN_TOMBSTONES_TO_COMPACT) {
            self.compact();
        }
        removed
    }

    /// Iterates live `(id, &value)` pairs in exact insertion order.
    pub fn iter(&self) -> impl DoubleEndedIterator<Item = (Id, &T)> {
        self.keys
            .iter()
            .copied()
            .zip(self.rows.iter())
            .filter_map(|(id, row)| row.as_ref().map(|v| (id, v)))
    }

    /// Iterates live `(id, &mut value)` pairs in exact insertion order.
    pub fn iter_mut(&mut self) -> impl DoubleEndedIterator<Item = (Id, &mut T)> {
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
                let idx = id.get() as usize;
                if let Some(page) = self
                    .slot_pages
                    .get_mut(idx >> SLOT_PAGE_SHIFT)
                    .and_then(Option::as_deref_mut)
                {
                    page[idx & SLOT_PAGE_MASK] = new_slot;
                }
                new_keys.push(id);
                new_rows.push(Some(value));
            }
        }
        self.rows = new_rows;
        self.keys = new_keys;
        self.trim_trailing_empty_pages();
        if self.slot_pages.capacity() > 4 * self.slot_pages.len().max(16) {
            self.slot_pages.shrink_to_fit();
            self.page_live.shrink_to_fit();
        }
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
    fn ids_above_the_ceiling_are_refused_without_allocating() {
        let mut t: Table<PersonId, &str> = Table::new();
        let huge = PersonId::from_u32(u32::MAX).unwrap();
        assert_eq!(t.try_insert_with_id(huge, "x"), Err("x"));
        assert_eq!(t.insert_with_id(huge, "x"), None);
        assert!(t.is_empty() && !t.contains_key(huge));
        assert_eq!(t.next_id(), 1);
        assert_eq!(t.allocated_slot_pages(), 0);

        t.set_next_id_floor(MAX_TABLE_ID + 1);
        assert_eq!(t.alloc(|_| "never"), None);
        assert!(t.is_empty());
    }

    #[test]
    fn remove_compacts_tombstones_and_keeps_order() {
        let mut t: Table<PersonId, u32> = Table::new();
        for _ in 0..5_000 {
            t.alloc(IdKey::get).unwrap();
        }
        for raw in 1..=4_990 {
            assert_eq!(t.remove(PersonId::from_u32(raw).unwrap()), Some(raw));
        }
        assert!(t.rows.len() <= 10 + MIN_TOMBSTONES_TO_COMPACT + 1);
        let live: Vec<u32> = t.iter().map(|(id, _)| id.get()).collect();
        assert_eq!(live, (4_991..=5_000).collect::<Vec<_>>());
        assert_eq!(t.next_id(), 5_001);
        let (a, b) = (
            PersonId::from_u32(4_991).unwrap(),
            PersonId::from_u32(5_000).unwrap(),
        );
        assert!(t.order_slot(a) < t.order_slot(b));
        assert_eq!(t.order_slot(PersonId::from_u32(1).unwrap()), None);
        assert_eq!(t.allocated_slot_pages(), 1);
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

    #[test]
    fn compact_trims_trailing_empty_pages_and_shrinks_directory() {
        let mut t: Table<PersonId, u32> = Table::new();
        let keep = t.alloc(IdKey::get).unwrap();
        let high = PersonId::from_u32(1_000_000).unwrap();
        t.insert_with_id(high, 1_000_000);
        assert_eq!(t.allocated_slot_pages(), 2);
        assert!(t.slot_index_bytes() < 64 * 1024);
        assert_eq!(t.remove(high), Some(1_000_000));
        t.compact();
        assert_eq!(t.allocated_slot_pages(), 1);
        assert_eq!(t.slot_pages.len(), 1);
        assert!(t.slot_pages.capacity() <= 64);
        assert_eq!(t.get(keep), Some(&1));
        assert_eq!(t.next_id(), 1_000_001);
    }

    #[test]
    fn rewind_next_id_clamps_to_live_ceiling_and_floor_one() {
        let mut t: Table<PersonId, &str> = Table::new();
        // Empty table clamps at 1 and never raises next_id.
        t.rewind_next_id(0);
        assert_eq!(t.next_id(), 1);
        t.rewind_next_id(50);
        assert_eq!(t.next_id(), 1);

        // Preserve tombstoned floor above max live ID while rolling back newly added tail rows.
        let p1 = t.alloc(|_| "a").unwrap();
        let p2 = t.alloc(|_| "b").unwrap();
        assert_eq!(t.remove(p2), Some("b")); // tombstoned p2, next_id == 3, max_live == 1
        let snap_next = t.next_id();
        assert_eq!(snap_next, 3);
        let p3 = t.alloc(|_| "c").unwrap();
        let p4 = t.alloc(|_| "d").unwrap();
        assert_eq!((p3.get(), p4.get(), t.next_id()), (3, 4, 5));

        // Cannot rewind below live p4 + 1 while p4 is live.
        t.rewind_next_id(snap_next);
        assert_eq!(t.next_id(), 5);

        // Removing tail rows allows exact rewind back to tombstoned floor (3), not below it.
        assert_eq!(t.remove(p4), Some("d"));
        assert_eq!(t.remove(p3), Some("c"));
        t.rewind_next_id(snap_next);
        assert_eq!(t.next_id(), 3);
        assert_eq!(t.alloc(|_| "c2").unwrap().get(), 3);

        // Removing p3 again and rewinding to 0 clamps at max_live(p1) + 1 == 2.
        assert_eq!(t.remove(PersonId::from_u32(3).unwrap()), Some("c2"));
        t.rewind_next_id(0);
        assert_eq!(t.next_id(), 2);

        // Removing last live row allows rewinding all the way back to 1.
        assert_eq!(t.remove(p1), Some("a"));
        t.rewind_next_id(0);
        assert_eq!(t.next_id(), 1);

        // Cap at MAX_TABLE_ID + 1.
        t.set_next_id_floor(MAX_TABLE_ID + 1);
        t.rewind_next_id(u32::MAX);
        assert_eq!(t.next_id(), MAX_TABLE_ID + 1);
    }
}
