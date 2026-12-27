//! Sole authoritative owner of all Linh Thach balances and listing-fee escrow.
//!
//! `PersonRecord` intentionally omits `linh_thach` and `SectRecord` intentionally
//! omits `treasury`, so any unbooked purse or treasury mutation cannot compile.

mod batch;
mod checked_math;
mod escrow;
mod migrate;
mod serde_bounds;

use serde::{Deserialize, Serialize};
use sim_core::{IdKey, MAX_TABLE_ID, OrdMap, PersonId, SectId, SimError, SimResult};

use checked_math::{
    checked_book_cause, checked_counter_add, checked_exact_ceiling, checked_non_player_credit,
    checked_non_player_debit, checked_player_add, checked_player_sub, checked_player_whole_stones,
    checked_source_balance,
};

/// Float dust below zero that [`MoneyLedger::check_finite`] still accepts in a balance.
pub(super) const NEGATIVE_BALANCE_TOLERANCE: f64 = 1e-6;

/// String key identifying a market pool or stash inside `MoneyLedger`.
#[derive(Debug, Clone, PartialEq, Eq, Hash, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(transparent)]
pub struct MarketKey(pub String);

/// String key identifying an auction lot escrow entry (`"<auction_id>:<lot_id>"`).
#[derive(Debug, Clone, PartialEq, Eq, Hash, PartialOrd, Ord, Serialize, Deserialize)]
#[serde(transparent)]
pub struct FeeLotKey(pub String);

/// Typed currency holder inside [`MoneyLedger`].
#[derive(Debug, Clone, PartialEq, Eq, Hash)]
pub enum Holder {
    /// Active player purse (integer whole stones on player transfers).
    Player,
    /// Non-player cultivator or beast purse.
    Npc(PersonId),
    /// Sect treasury.
    Sect(SectId),
    /// Market liquidity pool (`pool:<market_key>`).
    Pool(MarketKey),
    /// Market reserve stash (`stash:<market_key>`).
    Stash(MarketKey),
}

/// Typed booking cause matching `m_books.{minted,burned,moved}` in Godot.
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum MoneyCause {
    /// Mine output minting.
    Mine,
    /// Abode upkeep burn.
    Abode,
    /// Crafting fuel burn.
    CraftFuel,
    /// Cultivation stones burn.
    Stones,
    /// Crafting burn.
    BurnCraft,
    /// Sect upkeep burn.
    Upkeep,
    /// Works upkeep burn.
    WorksUpkeep,
    /// Great project burn.
    BurnGreatProject,
    /// Sect works burn.
    Works,
    /// Transfer cause string matching legacy `m_books.moved` keys.
    Moved(String),
    /// Custom or future mint/burn cause string.
    Custom(String),
}

impl MoneyCause {
    /// Canonical key string used in `m_books.{minted,burned,moved}`.
    #[must_use]
    pub fn as_key(&self) -> &str {
        match self {
            Self::Mine => "mine",
            Self::Abode => "abode",
            Self::CraftFuel => "craft_fuel",
            Self::Stones => "stones",
            Self::BurnCraft => "burn_craft",
            Self::Upkeep => "upkeep",
            Self::WorksUpkeep => "works_upkeep",
            Self::BurnGreatProject => "burn_great_project",
            Self::Works => "works",
            Self::Moved(s) | Self::Custom(s) => s.as_str(),
        }
    }
}

/// Held listing-fee escrow record beside `M`.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct EscrowHold {
    /// Payer key (`"player"` for the active player, else `"p123"`, `"s1"`, etc.).
    pub payer: String,
    /// Whole-stone amount held in escrow.
    pub whole_stones: i64,
}

/// Authoritative ledger owning every currency balance in the simulation.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct MoneyLedger {
    /// Dense NPC purse vector indexed by `PersonId::get() as usize`.
    #[serde(deserialize_with = "serde_bounds::deserialize_bounded_balance_vec")]
    npc_balances: Vec<f64>,
    /// Dense sect treasury vector indexed by `SectId::get() as usize`.
    #[serde(deserialize_with = "serde_bounds::deserialize_bounded_balance_vec")]
    sect_balances: Vec<f64>,
    /// Market pool balances in exact insertion order (`pool:<key>`).
    pool_balances: OrdMap<MarketKey, f64>,
    /// Market stash balances in exact insertion order (`stash:<key>`).
    stash_balances: OrdMap<MarketKey, f64>,
    /// Active player person ID (excluded from world money supply `M`).
    player_id: Option<PersonId>,
    /// Active player purse balance (excluded from `M`).
    player_balance: f64,
    /// Season minted totals by cause.
    minted: OrdMap<String, f64>,
    /// Season burned totals by cause.
    burned: OrdMap<String, f64>,
    /// Season moved totals by cause (informational audit counters).
    moved: OrdMap<String, f64>,
    /// Net stones transferred from world supply `M` to the player this season.
    player_net: f64,
    /// Total world money supply `M` at the start of the current season.
    season_start_m: f64,
    /// Stipend budgets by sect (`m_stipends.by_sect`).
    stipends_by_sect: OrdMap<String, f64>,
    /// Active listing-fee escrow holds (separate map beside `M`).
    escrow_held: OrdMap<FeeLotKey, EscrowHold>,
    /// Cumulative listing fees deposited into escrow.
    escrow_deposited: f64,
    /// Cumulative listing fees released from escrow.
    escrow_released: f64,
    /// Per-market reserve floor values maintained by S7a (`pool:<sect_id>`).
    pool_reserve_floors: OrdMap<MarketKey, f64>,
    /// Nesting depth of active intervention windows.
    intervention_depth: u32,
}

impl MoneyLedger {
    /// Creates an empty ledger with zeroed balances and counters.
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    /// Legacy raw-seed setup: sets active player ID during initial import, without season booking.
    ///
    /// Stones already seeded into that person's NPC slot become part of the player purse.
    /// Prefer [`Self::try_set_player_id_raw`] when alias-absorption errors must surface.
    pub fn set_player_id_raw(&mut self, player_id: Option<PersonId>) {
        self.player_id = player_id;
        self.absorb_player_aliases();
    }

    /// Current player person ID tracked by the ledger.
    #[must_use]
    pub const fn player_id(&self) -> Option<PersonId> {
        self.player_id
    }

    /// Sets the initial imported balance for an NPC/player/sect/pool/stash slot during save load.
    ///
    /// The active player has no separate NPC slot: seeding `Holder::Npc(player_id)` with a
    /// non-zero amount sets the player purse, and seeding it with `0.0` (world generation's
    /// "clear the NPC slot") leaves the purse alone. Amounts are not validated here;
    /// [`Self::check_finite`] rejects bad ones.
    pub fn seed_balance(&mut self, holder: &Holder, amount: f64) {
        match holder {
            Holder::Npc(id) if amount == 0.0 && self.player_id == Some(*id) => {
                self.set_npc_slot(*id, 0.0);
            }
            _ => self.set_balance(holder, amount),
        }
    }

    /// Writes the balance that [`Self::balance`] reads for `holder`.
    fn set_balance(&mut self, holder: &Holder, amount: f64) {
        match holder {
            Holder::Player => self.player_balance = amount,
            Holder::Npc(id) if self.player_id == Some(*id) => self.player_balance = amount,
            Holder::Npc(id) => self.set_npc_slot(*id, amount),
            Holder::Sect(id) => {
                let idx = id.get() as usize;
                if id.get() > MAX_TABLE_ID || (amount == 0.0 && idx >= self.sect_balances.len()) {
                    return;
                }
                if self.sect_balances.len() <= idx {
                    self.sect_balances.resize(idx + 1, 0.0);
                }
                self.sect_balances[idx] = amount;
            }
            Holder::Pool(key) => {
                self.pool_balances.insert(key.clone(), amount);
            }
            Holder::Stash(key) => {
                self.stash_balances.insert(key.clone(), amount);
            }
        }
    }

    fn npc_slot(&self, id: PersonId) -> f64 {
        self.npc_balances
            .get(id.get() as usize)
            .copied()
            .unwrap_or(0.0)
    }

    fn set_npc_slot(&mut self, id: PersonId, amount: f64) {
        let idx = id.get() as usize;
        if id.get() > MAX_TABLE_ID || (amount == 0.0 && idx >= self.npc_balances.len()) {
            return;
        }
        if self.npc_balances.len() <= idx {
            self.npc_balances.resize(idx + 1, 0.0);
        }
        self.npc_balances[idx] = amount;
    }

    pub(super) fn check_attached_holder(&self, holder: &Holder) -> SimResult<()> {
        check_holder_id(holder)?;
        if matches!(holder, Holder::Player) && self.player_id.is_none() {
            return Err(SimError::Invariant {
                reason: "Holder::Player mutated while detached (player_id is None)".to_owned(),
            });
        }
        Ok(())
    }

    pub(crate) fn npc_balances(&self) -> &[f64] {
        &self.npc_balances
    }

    pub(crate) fn sect_balances(&self) -> &[f64] {
        &self.sect_balances
    }

    pub(crate) const fn player_balance_raw(&self) -> f64 {
        self.player_balance
    }

    /// Imports season book counters (`m_books`).
    pub fn seed_books(
        &mut self,
        season_start_m: f64,
        player_net: f64,
        minted: OrdMap<String, f64>,
        burned: OrdMap<String, f64>,
        moved: OrdMap<String, f64>,
    ) {
        self.season_start_m = season_start_m;
        self.player_net = player_net;
        self.minted = minted;
        self.burned = burned;
        self.moved = moved;
    }

    /// Imports sect stipend table (`m_stipends.by_sect`).
    pub fn seed_stipends(&mut self, by_sect: OrdMap<String, f64>) {
        self.stipends_by_sect = by_sect;
    }

    /// Reads the exact balance of `holder` (`Holder::Npc(player_id)` is the player purse).
    #[must_use]
    pub fn balance(&self, holder: &Holder) -> f64 {
        match holder {
            Holder::Player => self.player_balance,
            Holder::Npc(id) if self.player_id == Some(*id) => self.player_balance,
            Holder::Npc(id) => self.npc_slot(*id),
            Holder::Sect(id) => self
                .sect_balances
                .get(id.get() as usize)
                .copied()
                .unwrap_or(0.0),
            Holder::Pool(key) => self.pool_balances.get(key).copied().unwrap_or(0.0),
            Holder::Stash(key) => self.stash_balances.get(key).copied().unwrap_or(0.0),
        }
    }

    /// Reads a person's balance by [`PersonId`] (the player purse if `id == player_id`).
    #[must_use]
    pub fn person_balance(&self, id: PersonId) -> f64 {
        self.balance(&Holder::Npc(id))
    }

    /// Reads a sect treasury balance by [`SectId`].
    #[must_use]
    pub fn sect_treasury(&self, id: SectId) -> f64 {
        self.balance(&Holder::Sect(id))
    }

    /// Reads the stored `m_stipends.by_sect` map.
    #[must_use]
    pub fn stipends_by_sect(&self) -> &OrdMap<String, f64> {
        &self.stipends_by_sect
    }

    /// Reads season-start world money supply `M`.
    #[must_use]
    pub const fn season_start_m(&self) -> f64 {
        self.season_start_m
    }

    /// Reads season `player_net` flow (positive = stones left world supply `M` into player purse).
    #[must_use]
    pub const fn player_net(&self) -> f64 {
        self.player_net
    }

    /// Transfers `amount` from `from` to `to`, booking `cause` and flooring player flows to whole stones.
    pub fn transfer(
        &mut self,
        from: &Holder,
        to: &Holder,
        raw_amount: f64,
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        self.check_attached_holder(from)?;
        self.check_attached_holder(to)?;
        let from_is_player = self.is_player_holder(from);
        let to_is_player = self.is_player_holder(to);
        let amount = if from_is_player || to_is_player {
            checked_player_whole_stones(raw_amount, "transfer")?
        } else {
            if !raw_amount.is_finite() || raw_amount < 0.0 {
                return Err(SimError::Invariant {
                    reason: format!("invalid transfer amount {raw_amount}"),
                });
            }
            raw_amount
        };
        if amount == 0.0 || from == to || (from_is_player && to_is_player) {
            return Ok(0.0);
        }
        let available = checked_source_balance(self.balance(from), "transfer")?;
        let actual = if from_is_player || to_is_player {
            if available < amount {
                return Err(SimError::Invariant {
                    reason: format!(
                        "insufficient funds for cause '{}': have {available}, need {amount}",
                        cause.as_key()
                    ),
                });
            }
            amount
        } else {
            if available + 1e-9 < amount {
                return Err(SimError::Invariant {
                    reason: format!(
                        "insufficient funds for cause '{}': have {available}, need {amount}",
                        cause.as_key()
                    ),
                });
            }
            amount.min(available.max(0.0))
        };
        if actual == 0.0 {
            return Ok(0.0);
        }
        let new_from = if from_is_player {
            checked_player_sub(available, actual, "transfer player source")?.max(0.0)
        } else {
            checked_non_player_debit(available, actual, "transfer")?
        };
        let new_to = if to_is_player {
            checked_player_add(self.balance(to), actual, "transfer player destination")?
        } else {
            checked_non_player_credit(self.balance(to), actual, "transfer destination")?
        };
        let next_player_net = if to_is_player && !from_is_player {
            checked_player_add(self.player_net, actual, "transfer player_net")?
        } else if from_is_player && !to_is_player {
            checked_player_sub(self.player_net, actual, "transfer player_net")?
        } else {
            self.player_net
        };
        let cause_key = cause.as_key();
        let next_moved = if cause_key.is_empty() {
            None
        } else {
            Some(checked_counter_add(
                &self.moved,
                cause_key,
                actual,
                "transfer moved",
            )?)
        };

        self.set_balance(from, new_from);
        self.set_balance(to, new_to);
        self.player_net = next_player_net;
        if let Some(next) = next_moved {
            set_counter(&mut self.moved, cause_key, next);
        }
        Ok(actual)
    }

    /// Mints new stones into `to` and books `minted[cause]`.
    pub fn mint(&mut self, to: &Holder, raw_amount: f64, cause: &MoneyCause) -> SimResult<f64> {
        self.check_attached_holder(to)?;
        checked_book_cause(cause.as_key(), "mint")?;
        let to_is_player = self.is_player_holder(to);
        let amount = if to_is_player {
            checked_player_whole_stones(raw_amount, "mint")?
        } else {
            if !raw_amount.is_finite() || raw_amount < 0.0 {
                return Err(SimError::Invariant {
                    reason: format!("invalid mint amount {raw_amount}"),
                });
            }
            raw_amount
        };
        if amount == 0.0 {
            return Ok(0.0);
        }
        let new_bal = if to_is_player {
            checked_player_add(self.balance(to), amount, "mint player destination")?
        } else {
            checked_non_player_credit(self.balance(to), amount, "mint destination")?
        };
        let next_minted = checked_counter_add(&self.minted, cause.as_key(), amount, "mint minted")?;
        let next_player_net = if to_is_player {
            // Minted directly to player never entered M, so adjust minted & player_net identically.
            checked_player_add(self.player_net, amount, "mint player_net")?
        } else {
            self.player_net
        };
        self.set_balance(to, new_bal);
        set_counter(&mut self.minted, cause.as_key(), next_minted);
        self.player_net = next_player_net;
        Ok(amount)
    }

    /// Burns stones from `from` and books `burned[cause]`.
    pub fn burn(&mut self, from: &Holder, raw_amount: f64, cause: &MoneyCause) -> SimResult<f64> {
        self.check_attached_holder(from)?;
        checked_book_cause(cause.as_key(), "burn")?;
        let from_is_player = self.is_player_holder(from);
        let amount = if from_is_player {
            checked_player_whole_stones(raw_amount, "burn")?
        } else {
            if !raw_amount.is_finite() || raw_amount < 0.0 {
                return Err(SimError::Invariant {
                    reason: format!("invalid burn amount {raw_amount}"),
                });
            }
            raw_amount
        };
        if amount == 0.0 {
            return Ok(0.0);
        }
        let available = checked_source_balance(self.balance(from), "burn")?;
        let actual = if from_is_player {
            if available < amount {
                return Err(SimError::Invariant {
                    reason: format!(
                        "insufficient funds to burn for cause '{}': have {available}, need {amount}",
                        cause.as_key()
                    ),
                });
            }
            amount
        } else {
            if available + 1e-9 < amount {
                return Err(SimError::Invariant {
                    reason: format!(
                        "insufficient funds to burn for cause '{}': have {available}, need {amount}",
                        cause.as_key()
                    ),
                });
            }
            amount.min(available.max(0.0))
        };
        if actual == 0.0 {
            return Ok(0.0);
        }
        let new_from = if from_is_player {
            checked_player_sub(available, actual, "burn player source")?.max(0.0)
        } else {
            checked_non_player_debit(available, actual, "burn")?
        };
        let next_burned = checked_counter_add(&self.burned, cause.as_key(), actual, "burn burned")?;
        let next_player_net = if from_is_player {
            checked_player_sub(self.player_net, actual, "burn player_net")?
        } else {
            self.player_net
        };
        self.set_balance(from, new_from);
        set_counter(&mut self.burned, cause.as_key(), next_burned);
        self.player_net = next_player_net;
        Ok(actual)
    }

    /// Verifies that every stored balance, book and escrow total is finite (`!NaN && !Inf`),
    /// market keys are non-empty, balances are non-negative (within dust tolerance), and
    /// monotonic counters and reserve floors are strictly `>= 0.0`.
    pub fn check_finite(&self) -> SimResult<()> {
        let finite = |label: &str, key: &dyn std::fmt::Display, v: f64| -> SimResult<()> {
            if v.is_finite() {
                return Ok(());
            }
            Err(SimError::Invariant {
                reason: format!("non-finite ledger value in {label} '{key}': {v}"),
            })
        };
        let balance = |label: &str, key: &dyn std::fmt::Display, v: f64| -> SimResult<()> {
            finite(label, key, v)?;
            if v >= -NEGATIVE_BALANCE_TOLERANCE {
                return Ok(());
            }
            Err(SimError::Invariant {
                reason: format!("negative ledger balance in {label} '{key}': {v}"),
            })
        };
        let non_negative = |label: &str, key: &dyn std::fmt::Display, v: f64| -> SimResult<()> {
            finite(label, key, v)?;
            if v >= 0.0 {
                return Ok(());
            }
            Err(SimError::Invariant {
                reason: format!("negative ledger value in {label} '{key}': {v}"),
            })
        };
        let max_len = (MAX_TABLE_ID as usize).saturating_add(1);
        for (label, len) in [
            ("npc_balances", self.npc_balances.len()),
            ("sect_balances", self.sect_balances.len()),
        ] {
            if len > max_len {
                return Err(SimError::Invariant {
                    reason: format!("{label} length {len} exceeds {max_len}"),
                });
            }
        }
        if let Some(pid) = self.player_id
            && pid.get() > MAX_TABLE_ID
        {
            return Err(SimError::Invariant {
                reason: format!("ledger player_id '{pid}' exceeds {MAX_TABLE_ID}"),
            });
        }
        non_negative("player_balance", &"player", self.player_balance)?;
        checked_exact_ceiling("player_balance", self.player_balance)?;
        for (i, &v) in self.npc_balances.iter().enumerate() {
            balance("npc_balances", &i, v)?;
        }
        for (i, &v) in self.sect_balances.iter().enumerate() {
            balance("sect_balances", &i, v)?;
        }
        for (label, map) in [
            ("pool_balances", &self.pool_balances),
            ("stash_balances", &self.stash_balances),
        ] {
            for (k, &v) in map.iter() {
                if k.0.is_empty() {
                    return Err(SimError::Invariant {
                        reason: format!("empty market key in {label}"),
                    });
                }
                balance(label, &k.0, v)?;
            }
        }
        for (k, &v) in self.pool_reserve_floors.iter() {
            if k.0.is_empty() {
                return Err(SimError::Invariant {
                    reason: "empty market key in pool_reserve_floors".to_owned(),
                });
            }
            non_negative("pool_reserve_floors", &k.0, v)?;
        }
        non_negative("season_start_m", &"total", self.season_start_m)?;
        finite("player_net", &"total", self.player_net)?;
        checked_exact_ceiling("player_net", self.player_net)?;
        for (label, v) in [
            ("escrow_deposited", self.escrow_deposited),
            ("escrow_released", self.escrow_released),
        ] {
            finite(label, &"total", v)?;
            if v < 0.0 {
                return Err(SimError::Invariant {
                    reason: format!("negative escrow cumulative total in {label}: {v}"),
                });
            }
        }
        for (label, map) in [
            ("minted", &self.minted),
            ("burned", &self.burned),
            ("moved", &self.moved),
            ("stipends_by_sect", &self.stipends_by_sect),
        ] {
            for (k, &v) in map.iter() {
                if k.is_empty() {
                    return Err(SimError::Invariant {
                        reason: format!("empty book key in {label}"),
                    });
                }
                non_negative(label, k, v)?;
            }
        }
        if let Some(pid) = self.player_id {
            let stray = self.npc_slot(pid);
            if stray != 0.0 {
                return Err(SimError::Invariant {
                    reason: format!(
                        "active player '{pid}' has non-zero npc_balances slot: {stray}"
                    ),
                });
            }
        }
        Ok(())
    }

    /// Sums world money supply `M` (excluding the active player) in exact table order.
    #[must_use]
    pub fn total_m(&self, people_order: &[PersonId], sect_order: &[SectId]) -> f64 {
        self.total_m_iter(people_order.iter().copied(), sect_order.iter().copied())
    }

    /// Zero-allocation variant of [`Self::total_m`] taking exact-order ID iterators.
    #[must_use]
    pub fn total_m_iter(
        &self,
        people_order: impl Iterator<Item = PersonId>,
        sect_order: impl Iterator<Item = SectId>,
    ) -> f64 {
        let mut total = 0.0;
        for pid in people_order {
            if self.player_id == Some(pid) {
                continue;
            }
            total += self.npc_slot(pid);
        }
        for sid in sect_order {
            total += self
                .sect_balances
                .get(sid.get() as usize)
                .copied()
                .unwrap_or(0.0);
        }
        for (_, &bal) in self.pool_balances.iter() {
            total += bal;
        }
        for (_, &bal) in self.stash_balances.iter() {
            total += bal;
        }
        for fee in self.world_held_fees() {
            total += fee;
        }
        total
    }

    /// Formula H money conservation gap: `ΔM - (minted - burned - player_net)`.
    #[must_use]
    pub fn ledger_gap(&self, people_order: &[PersonId], sect_order: &[SectId]) -> f64 {
        let m_now = self.total_m(people_order, sect_order);
        self.ledger_gap_from_total_m(m_now)
    }

    /// Computes Formula H gap reusing a pre-summed world money supply `m_now`.
    #[must_use]
    pub fn ledger_gap_from_total_m(&self, m_now: f64) -> f64 {
        let delta_m = m_now - self.season_start_m;
        let minted_sum: f64 = self.minted.iter().map(|(_, &v)| v).sum();
        let burned_sum: f64 = self.burned.iter().map(|(_, &v)| v).sum();
        delta_m - (minted_sum - burned_sum - self.player_net)
    }

    /// Snapshots `season_start_m` and clears season deltas for the start of a new season.
    pub fn begin_season(&mut self, people_order: &[PersonId], sect_order: &[SectId]) {
        self.season_start_m = self.total_m(people_order, sect_order);
        self.minted = OrdMap::new();
        self.burned = OrdMap::new();
        self.moved = OrdMap::new();
        self.player_net = 0.0;
    }

    /// Counts non-empty market pool entries.
    #[must_use]
    pub fn pool_count(&self) -> usize {
        self.pool_balances.len()
    }

    /// Counts non-empty market stash entries.
    #[must_use]
    pub fn stash_count(&self) -> usize {
        self.stash_balances.len()
    }

    /// Returns all market pool keys in insertion order.
    #[must_use]
    pub fn pool_keys(&self) -> Vec<MarketKey> {
        self.pool_balances.keys().cloned().collect()
    }

    /// Returns all market stash keys in insertion order.
    #[must_use]
    pub fn stash_keys(&self) -> Vec<MarketKey> {
        self.stash_balances.keys().cloned().collect()
    }

    /// Opens a nested intervention window (for example GM/event ledger adjustments).
    pub fn begin_intervention_window(&mut self) {
        self.intervention_depth = self.intervention_depth.saturating_add(1);
    }

    /// Closes an active intervention window without resetting season book totals.
    pub fn end_intervention_window(&mut self) {
        self.intervention_depth = self.intervention_depth.saturating_sub(1);
    }

    /// Returns whether an intervention window is currently open.
    #[must_use]
    pub const fn in_intervention_window(&self) -> bool {
        self.intervention_depth > 0
    }

    /// Replaces the stored sect stipend table (`m_stipends.by_sect`).
    pub fn set_stipends_by_sect(&mut self, by_sect: OrdMap<String, f64>) {
        self.stipends_by_sect = by_sect;
    }

    /// Returns the configured reserve floor for market pool `key` (defaults to `0.0`).
    #[must_use]
    pub fn pool_reserve_floor(&self, key: &MarketKey) -> f64 {
        self.pool_reserve_floors.get(key).copied().unwrap_or(0.0)
    }

    /// Sets the reserve floor for market pool `key` (preserving non-finite values so
    /// [`Self::check_finite`] rejects `NaN` identically to `INFINITY`).
    pub fn set_pool_reserve_floor(&mut self, key: MarketKey, floor: f64) {
        let clamped = if floor.is_finite() {
            floor.max(0.0)
        } else {
            floor
        };
        self.pool_reserve_floors.insert(key, clamped);
    }

    fn is_player_holder(&self, holder: &Holder) -> bool {
        matches!(holder, Holder::Player)
            || matches!((holder, self.player_id), (Holder::Npc(id), Some(pid)) if *id == pid)
    }
}

pub(super) fn check_holder_id(holder: &Holder) -> SimResult<()> {
    match holder {
        Holder::Npc(id) if id.get() > MAX_TABLE_ID => Err(SimError::Invariant {
            reason: format!("holder person id '{id}' exceeds {MAX_TABLE_ID}"),
        }),
        Holder::Sect(id) if id.get() > MAX_TABLE_ID => Err(SimError::Invariant {
            reason: format!("holder sect id '{id}' exceeds {MAX_TABLE_ID}"),
        }),
        Holder::Pool(k) if k.0.is_empty() => Err(SimError::Invariant {
            reason: "holder pool market key must not be empty".to_owned(),
        }),
        Holder::Stash(k) if k.0.is_empty() => Err(SimError::Invariant {
            reason: "holder stash market key must not be empty".to_owned(),
        }),
        _ => Ok(()),
    }
}

pub(super) fn set_counter(map: &mut OrdMap<String, f64>, key: &str, value: f64) {
    if let Some(entry) = map.get_mut(key) {
        *entry = value;
    } else {
        map.insert(key.to_owned(), value);
    }
}
