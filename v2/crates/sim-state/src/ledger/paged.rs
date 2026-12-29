//! Two-level paged sparse array for `f64` entity balances in [`super::MoneyLedger`].
//!
//! Allocates `32 KiB` pages (`4096 × f64`) on demand and frees pages once all slots return to
//! `0.0`, eliminating `128 MiB` dense vector allocations on sparse-ID saves while keeping `O(1)`
//! hot-path indexing and bit-exact dense wire compatibility for normal worlds.

use serde::ser::{SerializeMap, SerializeSeq};
use serde::{Deserialize, Deserializer, Serialize, Serializer};
use sim_core::MAX_TABLE_ID;

use super::serde_bounds;

const BALANCE_PAGE_SHIFT: usize = 12;
pub(super) const BALANCE_PAGE_SIZE: usize = 1 << BALANCE_PAGE_SHIFT;
const BALANCE_PAGE_MASK: usize = BALANCE_PAGE_SIZE - 1;
const MAX_BALANCE_INDEX: usize = MAX_TABLE_ID as usize;
const MAX_BALANCE_PAGES: usize = (MAX_BALANCE_INDEX >> BALANCE_PAGE_SHIFT) + 1;

/// Threshold below which serialization emits a compact dense array (matching legacy `Vec<f64>`).
const DENSE_WIRE_ALWAYS_MAX: usize = 4_096;
/// Upper index bound for dense array serialization when density is at least `1 / 8`.
const DENSE_WIRE_RATIO_MAX: usize = 65_536;

/// Allocates a zeroed balance page directly on the heap without a 32 KiB stack temporary.
fn alloc_zero_balance_page() -> Box<[f64; BALANCE_PAGE_SIZE]> {
    let boxed = vec![0.0_f64; BALANCE_PAGE_SIZE].into_boxed_slice();
    Box::<[f64; BALANCE_PAGE_SIZE]>::try_from(boxed)
        .unwrap_or_else(|_| Box::new([0.0_f64; BALANCE_PAGE_SIZE]))
}

/// Sparse two-level paged storage for NPC purses and sect treasuries (`0..=MAX_TABLE_ID`).
///
/// Empty pages are dropped eagerly and trailing `None` directory entries trimmed so
/// structurally identical balance sets always compare equal via `PartialEq`.
#[derive(Debug, Default, Clone, PartialEq)]
pub(super) struct PagedBalances {
    pages: Vec<Option<Box<[f64; BALANCE_PAGE_SIZE]>>>,
    page_live: Vec<u16>,
    non_zero: usize,
}

impl PagedBalances {
    /// Creates an empty paged balance store with zero heap allocations.
    #[must_use]
    pub(super) const fn new() -> Self {
        Self {
            pages: Vec::new(),
            page_live: Vec::new(),
            non_zero: 0,
        }
    }

    /// Reads the stored balance at `idx`, defaulting to `0.0` for unallocated slots.
    #[inline]
    #[must_use]
    pub(super) fn get(&self, idx: usize) -> f64 {
        let Some(page) = self
            .pages
            .get(idx >> BALANCE_PAGE_SHIFT)
            .and_then(Option::as_deref)
        else {
            return 0.0;
        };
        page[idx & BALANCE_PAGE_MASK]
    }

    /// Writes `amount` at `idx` (silently ignoring `idx > MAX_TABLE_ID`).
    ///
    /// Non-finite values (`NaN`, `±Inf`) satisfy `amount != 0.0` and are stored verbatim so
    /// [`super::MoneyLedger::check_finite`] still rejects them. Writing `0.0` clears the slot
    /// and releases the page once its live count drops to zero.
    pub(super) fn set(&mut self, idx: usize, amount: f64) {
        if idx > MAX_BALANCE_INDEX {
            return;
        }
        let page_idx = idx >> BALANCE_PAGE_SHIFT;
        let in_page = idx & BALANCE_PAGE_MASK;
        if amount == 0.0 {
            let Some(page) = self.pages.get_mut(page_idx).and_then(Option::as_deref_mut) else {
                return;
            };
            let prev = page[in_page];
            if prev != 0.0 {
                page[in_page] = 0.0;
                self.page_live[page_idx] = self.page_live[page_idx].saturating_sub(1);
                self.non_zero = self.non_zero.saturating_sub(1);
                if self.page_live[page_idx] == 0 {
                    self.pages[page_idx] = None;
                    self.trim_trailing_empty_pages();
                }
            }
            return;
        }
        if self.pages.len() <= page_idx {
            self.pages.resize_with(page_idx + 1, || None);
            self.page_live.resize(page_idx + 1, 0);
        }
        let page = self.pages[page_idx].get_or_insert_with(alloc_zero_balance_page);
        let prev = page[in_page];
        page[in_page] = amount;
        if prev == 0.0 {
            self.page_live[page_idx] = self.page_live[page_idx].saturating_add(1);
            self.non_zero = self.non_zero.saturating_add(1);
        }
    }

    fn trim_trailing_empty_pages(&mut self) {
        while self.pages.last().is_some_and(Option::is_none) {
            self.pages.pop();
            self.page_live.pop();
        }
        if self.pages.capacity() > 4 * self.pages.len().max(16) {
            self.pages.shrink_to_fit();
            self.page_live.shrink_to_fit();
        }
    }

    /// Returns the highest index currently holding a non-zero (or non-finite) balance.
    #[must_use]
    pub(super) fn max_index(&self) -> Option<usize> {
        for (page_idx, page_opt) in self.pages.iter().enumerate().rev() {
            let Some(page) = page_opt.as_deref() else {
                continue;
            };
            if let Some(in_page) = page.iter().rposition(|&v| v != 0.0) {
                return Some((page_idx << BALANCE_PAGE_SHIFT) | in_page);
            }
        }
        None
    }

    /// Returns `true` when page directory length stays within `0..=MAX_TABLE_ID`.
    #[must_use]
    pub(super) const fn within_bounds(&self) -> bool {
        self.pages.len() <= MAX_BALANCE_PAGES
    }

    /// Iterates all non-zero (and non-finite) `(index, value)` entries in ascending index order.
    pub(super) fn iter_nonzero(&self) -> impl Iterator<Item = (usize, f64)> + '_ {
        self.pages
            .iter()
            .enumerate()
            .filter_map(|(page_idx, page_opt)| {
                let page = page_opt.as_deref()?;
                let base = page_idx << BALANCE_PAGE_SHIFT;
                Some(
                    page.iter()
                        .copied()
                        .enumerate()
                        .filter(|&(_, v)| v != 0.0)
                        .map(move |(off, v)| (base | off, v)),
                )
            })
            .flatten()
    }

    /// Number of resident 32 KiB balance pages currently allocated.
    #[must_use]
    pub(super) fn allocated_pages(&self) -> usize {
        self.pages.iter().filter(|p| p.is_some()).count()
    }

    /// Approximate heap bytes occupied by the directory and resident balance pages.
    #[must_use]
    pub(super) fn allocated_bytes(&self) -> usize {
        self.pages.capacity() * std::mem::size_of::<Option<Box<[f64; BALANCE_PAGE_SIZE]>>>()
            + self.page_live.capacity() * std::mem::size_of::<u16>()
            + self.allocated_pages() * (BALANCE_PAGE_SIZE * std::mem::size_of::<f64>())
    }
}

impl Serialize for PagedBalances {
    fn serialize<S: Serializer>(&self, serializer: S) -> Result<S::Ok, S::Error> {
        let Some(max_idx) = self.max_index() else {
            return serializer.serialize_seq(Some(0))?.end();
        };
        let use_dense = max_idx < DENSE_WIRE_ALWAYS_MAX
            || (max_idx < DENSE_WIRE_RATIO_MAX && max_idx <= self.non_zero.saturating_mul(8));
        if use_dense {
            let mut seq = serializer.serialize_seq(Some(max_idx + 1))?;
            for idx in 0..=max_idx {
                seq.serialize_element(&self.get(idx))?;
            }
            seq.end()
        } else {
            // Sparse canonical decimal string keys stay compatible with `serde_json::Value`
            // and `save_sparse_strict::validate_msgpack_strict` across MessagePack and JSON.
            let mut map = serializer.serialize_map(Some(self.non_zero))?;
            for (idx, val) in self.iter_nonzero() {
                map.serialize_entry(&idx.to_string(), &val)?;
            }
            map.end()
        }
    }
}

impl<'de> Deserialize<'de> for PagedBalances {
    fn deserialize<D: Deserializer<'de>>(deserializer: D) -> Result<Self, D::Error> {
        serde_bounds::deserialize_bounded_balances(deserializer)
    }
}
