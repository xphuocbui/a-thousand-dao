//! Layer 3 authoritative simulation state: `WorldDb`, `MoneyLedger`, and event store.

#![forbid(unsafe_code)]

use sim_core::{PersonId, SimResult, Table};

/// Event flags and follow-up storage (populated in Wave 1).
pub mod events {}
/// Sole owner of Linh Thach balances and listing-fee escrow (populated in Wave 1).
pub mod ledger {}
/// Session-scoped runtime state container (populated in Wave 1).
pub mod session_state {}

/// Minimal persisted person record skeleton for Wave 0a.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PersonSlot {
    /// Stable monotonic identifier.
    pub id: PersonId,
    /// Whether this person is currently living.
    pub alive: bool,
}

/// Authoritative world database skeleton backed by dense monotonic [`Table`]s.
#[derive(Debug, Default, Clone)]
pub struct WorldDb {
    /// All known people (living and dead tombstones kept in insertion order).
    pub people: Table<PersonId, PersonSlot>,
    /// Explicit living person ordering matching legacy `world_db.gd`.
    pub living: Vec<PersonId>,
}

impl WorldDb {
    /// Creates an empty [`WorldDb`] referencing a [`sim_data::GameData`] bundle.
    #[must_use]
    pub fn empty_data_version() -> String {
        sim_data::GameData::empty().version
    }

    /// Creates an empty [`WorldDb`].
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Rebuilds and verifies eager secondary index invariants.
    pub fn audit(&self) -> SimResult<()> {
        for &id in &self.living {
            let Some(slot) = self.people.get(id) else {
                return Err(sim_core::SimError::Invariant {
                    reason: format!("living index references missing person {id}"),
                });
            };
            if !slot.alive {
                return Err(sim_core::SimError::Invariant {
                    reason: format!("living index references dead person {id}"),
                });
            }
        }
        Ok(())
    }
}
