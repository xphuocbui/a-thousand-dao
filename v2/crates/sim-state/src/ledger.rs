//! Sole authoritative owner of all Linh Thach balances and listing-fee escrow.
//!
//! `PersonRecord` intentionally omits `linh_thach` and `SectRecord` intentionally
//! omits `treasury`, so any unbooked purse or treasury mutation cannot compile.

use serde::{Deserialize, Serialize};
use sim_core::{IdKey, OrdMap, PersonId, SectId, SimError, SimResult, gmath};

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
    /// Original payer key (`"player"`, `"p123"`, `"s1"`, etc.).
    pub payer: String,
    /// Whole-stone amount held in escrow.
    pub whole_stones: i64,
}

/// Authoritative ledger owning every currency balance in the simulation.
#[derive(Debug, Default, Clone, PartialEq, Serialize, Deserialize)]
pub struct MoneyLedger {
    /// Dense NPC purse vector indexed by `PersonId::get() as usize`.
    npc_balances: Vec<f64>,
    /// Dense sect treasury vector indexed by `SectId::get() as usize`.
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

    /// Sets the active player person ID during initial import without moving funds.
    pub fn set_player_id_raw(&mut self, player_id: Option<PersonId>) {
        self.player_id = player_id;
    }

    /// Current player person ID tracked by the ledger.
    #[must_use]
    pub const fn player_id(&self) -> Option<PersonId> {
        self.player_id
    }

    /// Sets initial imported balance for an NPC/player/sect/pool/stash slot during save load.
    pub fn seed_balance(&mut self, holder: &Holder, amount: f64) {
        match holder {
            Holder::Player => self.player_balance = amount,
            Holder::Npc(id) => {
                let idx = id.get() as usize;
                if self.npc_balances.len() <= idx {
                    self.npc_balances.resize(idx + 1, 0.0);
                }
                self.npc_balances[idx] = amount;
            }
            Holder::Sect(id) => {
                let idx = id.get() as usize;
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

    /// Reads the exact balance of `holder`.
    #[must_use]
    pub fn balance(&self, holder: &Holder) -> f64 {
        match holder {
            Holder::Player => self.player_balance,
            Holder::Npc(id) => self
                .npc_balances
                .get(id.get() as usize)
                .copied()
                .unwrap_or(0.0),
            Holder::Sect(id) => self
                .sect_balances
                .get(id.get() as usize)
                .copied()
                .unwrap_or(0.0),
            Holder::Pool(key) => self.pool_balances.get(key).copied().unwrap_or(0.0),
            Holder::Stash(key) => self.stash_balances.get(key).copied().unwrap_or(0.0),
        }
    }

    /// Reads an NPC's balance by [`PersonId`] (returns player balance if `id == player_id`).
    #[must_use]
    pub fn person_balance(&self, id: PersonId) -> f64 {
        if self.player_id == Some(id) {
            self.player_balance
        } else {
            self.balance(&Holder::Npc(id))
        }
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
        if !raw_amount.is_finite() || raw_amount < 0.0 {
            return Err(SimError::Invariant {
                reason: format!("invalid transfer amount {raw_amount}"),
            });
        }
        let from_is_player = self.is_player_holder(from);
        let to_is_player = self.is_player_holder(to);
        let amount = if from_is_player || to_is_player {
            gmath::to_int(raw_amount.floor()) as f64
        } else {
            raw_amount
        };
        if amount == 0.0 || from == to || (from_is_player && to_is_player) {
            return Ok(0.0);
        }
        let available = self.balance(from);
        if available + 1e-9 < amount {
            return Err(SimError::Invariant {
                reason: format!(
                    "insufficient funds for cause '{}': have {available}, need {amount}",
                    cause.as_key()
                ),
            });
        }
        let new_from = (available - amount).max(0.0);
        let new_to = self.balance(to) + amount;
        self.seed_balance(from, new_from);
        self.seed_balance(to, new_to);

        if to_is_player && !from_is_player {
            self.player_net += amount;
        } else if from_is_player && !to_is_player {
            self.player_net -= amount;
        }
        add_counter(&mut self.moved, cause.as_key(), amount);
        Ok(amount)
    }

    /// Mints new stones into `to` and books `minted[cause]`.
    pub fn mint(&mut self, to: &Holder, raw_amount: f64, cause: &MoneyCause) -> SimResult<f64> {
        if !raw_amount.is_finite() || raw_amount < 0.0 {
            return Err(SimError::Invariant {
                reason: format!("invalid mint amount {raw_amount}"),
            });
        }
        let to_is_player = self.is_player_holder(to);
        let amount = if to_is_player {
            gmath::to_int(raw_amount.floor()) as f64
        } else {
            raw_amount
        };
        if amount == 0.0 {
            return Ok(0.0);
        }
        let new_bal = self.balance(to) + amount;
        self.seed_balance(to, new_bal);
        if to_is_player {
            // Minted directly to player never entered M, so adjust minted & player_net identically.
            add_counter(&mut self.minted, cause.as_key(), amount);
            self.player_net += amount;
        } else {
            add_counter(&mut self.minted, cause.as_key(), amount);
        }
        Ok(amount)
    }

    /// Burns stones from `from` and books `burned[cause]`.
    pub fn burn(&mut self, from: &Holder, raw_amount: f64, cause: &MoneyCause) -> SimResult<f64> {
        if !raw_amount.is_finite() || raw_amount < 0.0 {
            return Err(SimError::Invariant {
                reason: format!("invalid burn amount {raw_amount}"),
            });
        }
        let from_is_player = self.is_player_holder(from);
        let amount = if from_is_player {
            gmath::to_int(raw_amount.floor()) as f64
        } else {
            raw_amount
        };
        if amount == 0.0 {
            return Ok(0.0);
        }
        let available = self.balance(from);
        if available + 1e-9 < amount {
            return Err(SimError::Invariant {
                reason: format!(
                    "insufficient funds to burn for cause '{}': have {available}, need {amount}",
                    cause.as_key()
                ),
            });
        }
        self.seed_balance(from, (available - amount).max(0.0));
        if from_is_player {
            add_counter(&mut self.burned, cause.as_key(), amount);
            self.player_net -= amount;
        } else {
            add_counter(&mut self.burned, cause.as_key(), amount);
        }
        Ok(amount)
    }

    /// Transitions player ownership from `from` to `to` while keeping Formula H gap at 0.
    ///
    /// Closes the legacy -231.91-stone heir/possession leak class (`64b8fa496`).
    pub fn migrate_player(&mut self, from: Option<PersonId>, to: Option<PersonId>) {
        if from == to {
            return;
        }
        // Return old player purse back into world supply M (tracked via player_net).
        if let Some(old_id) = from {
            let old_player_bal = self.player_balance;
            self.player_balance = 0.0;
            self.seed_balance(&Holder::Npc(old_id), old_player_bal);
            self.player_net -= old_player_bal;
        }
        // Move new player's purse out of world supply M into player_balance.
        if let Some(new_id) = to {
            let new_npc_bal = self.balance(&Holder::Npc(new_id));
            self.seed_balance(&Holder::Npc(new_id), 0.0);
            self.player_balance = new_npc_bal;
            self.player_net += new_npc_bal;
        }
        self.player_id = to;
    }

    /// Places a whole-stone listing fee into escrow beside `M` for `lot`.
    pub fn hold_fee(&mut self, lot: FeeLotKey, payer: &Holder, whole_stones: i64) -> SimResult<()> {
        if whole_stones < 0 {
            return Err(SimError::Invariant {
                reason: format!("negative listing fee hold {whole_stones}"),
            });
        }
        if self.escrow_held.get(&lot).is_some() {
            return Err(SimError::Invariant {
                reason: format!("escrow lot '{}' already held", lot.0),
            });
        }
        let payer_key = holder_token(payer);
        let avail = self.balance(payer);
        let amt = whole_stones as f64;
        if avail + 1e-9 < amt {
            return Err(SimError::Invariant {
                reason: format!(
                    "insufficient funds for escrow hold on '{}': {avail} < {amt}",
                    lot.0
                ),
            });
        }
        self.seed_balance(payer, (avail - amt).max(0.0));
        self.escrow_deposited += amt;
        self.escrow_held.insert(
            lot,
            EscrowHold {
                payer: payer_key,
                whole_stones,
            },
        );
        Ok(())
    }

    /// Releases a previously held listing fee for `lot` back to its payer.
    pub fn release_fee(&mut self, lot: &FeeLotKey) -> SimResult<EscrowHold> {
        let hold = self
            .escrow_held
            .shift_remove(lot)
            .ok_or_else(|| SimError::NotFound {
                kind: "escrow_lot",
                id: lot.0.clone(),
            })?;
        let amt = hold.whole_stones as f64;
        self.escrow_released += amt;
        let payer = parse_holder_token(&hold.payer)?;
        let new_bal = self.balance(&payer) + amt;
        self.seed_balance(&payer, new_bal);
        Ok(hold)
    }

    /// Returns total whole-stone listing fees currently held in escrow.
    #[must_use]
    pub fn total_held_fees(&self) -> f64 {
        self.escrow_held
            .iter()
            .map(|(_, h)| h.whole_stones as f64)
            .sum()
    }

    /// Verifies that all stored ledger balances, books, and escrow totals are finite (`!NaN && !Inf`).
    pub fn check_finite(&self) -> SimResult<()> {
        let check = |label: &str, v: f64| -> SimResult<()> {
            if !v.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite ledger value in {label}: {v}"),
                });
            }
            Ok(())
        };
        check("player_balance", self.player_balance)?;
        check("season_start_m", self.season_start_m)?;
        check("player_net", self.player_net)?;
        check("escrow_deposited", self.escrow_deposited)?;
        check("escrow_released", self.escrow_released)?;
        for (i, &bal) in self.npc_balances.iter().enumerate() {
            if !bal.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite npc balance at slot {i}: {bal}"),
                });
            }
        }
        for (i, &bal) in self.sect_balances.iter().enumerate() {
            if !bal.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite sect balance at slot {i}: {bal}"),
                });
            }
        }
        for (k, &bal) in self.pool_balances.iter() {
            if !bal.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite pool balance '{}': {bal}", k.0),
                });
            }
        }
        for (k, &bal) in self.stash_balances.iter() {
            if !bal.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite stash balance '{}': {bal}", k.0),
                });
            }
        }
        for (k, &v) in self.minted.iter() {
            if !v.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite minted total '{k}': {v}"),
                });
            }
        }
        for (k, &v) in self.burned.iter() {
            if !v.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite burned total '{k}': {v}"),
                });
            }
        }
        for (k, &v) in self.moved.iter() {
            if !v.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite moved total '{k}': {v}"),
                });
            }
        }
        Ok(())
    }

    /// Verifies listing-fee escrow invariant: `Σ held == Σ deposited - Σ released`
    /// and rejects any non-finite (`NaN` / `±Inf`) ledger balances or totals.
    pub fn check_escrow_invariant(&self) -> SimResult<()> {
        self.check_finite()?;
        let held_sum: f64 = self
            .escrow_held
            .iter()
            .map(|(_, h)| h.whole_stones as f64)
            .sum();
        let expected = self.escrow_deposited - self.escrow_released;
        let diff = (held_sum - expected).abs();
        if !held_sum.is_finite() || !expected.is_finite() || !diff.is_finite() || diff >= 1e-5 {
            return Err(SimError::Invariant {
                reason: format!(
                    "escrow invariant violated: held={held_sum}, deposited-released={expected}, diff={diff}"
                ),
            });
        }
        Ok(())
    }

    /// Sums world money supply `M` (excluding the active player) in exact table order.
    #[must_use]
    pub fn total_m(&self, people_order: &[PersonId], sect_order: &[SectId]) -> f64 {
        let mut total = 0.0;
        for &pid in people_order {
            if self.player_id == Some(pid) {
                continue;
            }
            total += self.balance(&Holder::Npc(pid));
        }
        for &sid in sect_order {
            total += self.balance(&Holder::Sect(sid));
        }
        for (_, &bal) in self.pool_balances.iter() {
            total += bal;
        }
        for (_, &bal) in self.stash_balances.iter() {
            total += bal;
        }
        for (_, hold) in self.escrow_held.iter() {
            if hold.payer != "player" {
                let is_active_player = self
                    .player_id
                    .is_some_and(|pid| pid.to_string() == hold.payer);
                if !is_active_player {
                    total += hold.whole_stones as f64;
                }
            }
        }
        total
    }

    /// Formula H money conservation gap: `ΔM - (minted - burned - player_net)`.
    #[must_use]
    pub fn ledger_gap(&self, people_order: &[PersonId], sect_order: &[SectId]) -> f64 {
        let m_now = self.total_m(people_order, sect_order);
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

    /// Transfers up to `raw_amount` from `from` to `to` without dropping `from` below `floor`.
    pub fn transfer_above_floor(
        &mut self,
        from: &Holder,
        to: &Holder,
        raw_amount: f64,
        floor: f64,
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        if !raw_amount.is_finite() || raw_amount <= 0.0 {
            return Ok(0.0);
        }
        let available = (self.balance(from) - floor.max(0.0)).max(0.0);
        let amt = raw_amount.min(available);
        if amt <= 0.0 {
            return Ok(0.0);
        }
        self.transfer(from, to, amt, cause)
    }

    /// Pays a batch of NPCs in deterministic slice order from `from`.
    pub fn pay_out_npcs(
        &mut self,
        from: &Holder,
        payouts: &[(PersonId, f64)],
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        let mut total = 0.0;
        let from_is_player = self.is_player_holder(from);
        if !from_is_player {
            let mut avail = self.balance(from);
            let mut fast_moved = 0.0;
            for &(pid, amount) in payouts {
                if !amount.is_finite() || amount <= 0.0 {
                    continue;
                }
                let actual = amount.min(avail);
                if actual <= 0.0 {
                    break;
                }
                if self.player_id == Some(pid) {
                    if fast_moved > 0.0 {
                        self.seed_balance(from, avail);
                        add_counter(&mut self.moved, cause.as_key(), fast_moved);
                        fast_moved = 0.0;
                    }
                    let got = self.transfer(from, &Holder::Npc(pid), actual, cause)?;
                    avail = self.balance(from);
                    total += got;
                } else {
                    let idx = pid.get() as usize;
                    if self.npc_balances.len() <= idx {
                        self.npc_balances.resize(idx + 1, 0.0);
                    }
                    self.npc_balances[idx] += actual;
                    avail = (avail - actual).max(0.0);
                    fast_moved += actual;
                    total += actual;
                }
            }
            if fast_moved > 0.0 {
                self.seed_balance(from, avail);
                add_counter(&mut self.moved, cause.as_key(), fast_moved);
            }
            return Ok(total);
        }
        for &(pid, amount) in payouts {
            if !amount.is_finite() || amount <= 0.0 {
                continue;
            }
            let avail = self.balance(from);
            let actual = amount.min(avail);
            if actual <= 0.0 {
                break;
            }
            total += self.transfer(from, &Holder::Npc(pid), actual, cause)?;
        }
        Ok(total)
    }

    /// Atomically settles Stage-4 NPC living baskets into market pools and burns cultivation stones.
    ///
    /// Books `moved["basket"]`, `burned["stones"]`, and `pool_balances` once per batch/market
    /// instead of once per NPC, while delegating any active player holder to `transfer`/`burn`.
    pub fn settle_npc_baskets_and_stones_batch<F>(
        &mut self,
        pool_keys: &[MarketKey],
        count: usize,
        mut params_at: F,
        mut on_settled: impl FnMut(usize, f64, f64),
    ) -> (f64, f64, Vec<f64>)
    where
        F: FnMut(usize) -> (PersonId, usize, f64, f64, f64, f64),
    {
        let mut pool_deltas = vec![0.0_f64; pool_keys.len()];
        let mut total_baskets = 0.0_f64;
        let mut total_stones = 0.0_f64;
        let mut fast_baskets = 0.0_f64;
        let mut fast_stones = 0.0_f64;
        for i in 0..count {
            let (pid, ms_idx, cost, res_floor, eff_s_spend, cap_lt) = params_at(i);
            if self.player_id == Some(pid) {
                let holder = Holder::Npc(pid);
                let purse = self.balance(&holder);
                let excess = (purse - res_floor).max(0.0);
                let spend = cost.min(excess);
                let paid = spend.min(purse);
                let moved = if paid > 0.0 {
                    self.transfer(
                        &holder,
                        &Holder::Pool(pool_keys[ms_idx].clone()),
                        paid,
                        &MoneyCause::Moved("basket".to_owned()),
                    )
                    .unwrap_or(0.0)
                } else {
                    0.0
                };
                let rem = self.balance(&holder);
                let burned_want = (eff_s_spend * (excess - spend).max(0.0))
                    .min(cap_lt)
                    .min(rem);
                let burned = if burned_want > 0.0 {
                    self.burn(&holder, burned_want, &MoneyCause::Stones)
                        .unwrap_or(0.0)
                } else {
                    0.0
                };
                total_baskets += moved;
                total_stones += burned;
                on_settled(i, moved, burned);
                continue;
            }
            let idx = pid.get() as usize;
            let purse = self.npc_balances.get(idx).copied().unwrap_or(0.0);
            let excess = (purse - res_floor).max(0.0);
            let spend = cost.min(excess);
            let paid = if spend > 0.0 && spend.is_finite() {
                spend.min(purse)
            } else {
                0.0
            };
            let mut rem = purse;
            if paid > 0.0 {
                rem = (purse - paid).max(0.0);
                pool_deltas[ms_idx] += paid;
                fast_baskets += paid;
                total_baskets += paid;
            }
            let burned_want = (eff_s_spend * (excess - spend).max(0.0))
                .min(cap_lt)
                .min(rem);
            let burned = if burned_want > 0.0 && burned_want.is_finite() {
                rem = (rem - burned_want).max(0.0);
                fast_stones += burned_want;
                total_stones += burned_want;
                burned_want
            } else {
                0.0
            };
            if paid > 0.0 || burned > 0.0 {
                if self.npc_balances.len() <= idx {
                    self.npc_balances.resize(idx + 1, 0.0);
                }
                self.npc_balances[idx] = rem;
            }
            on_settled(i, paid, burned);
        }
        for (ms_idx, key) in pool_keys.iter().enumerate() {
            let d = pool_deltas[ms_idx];
            if d > 0.0 {
                let new_bal = self.pool_balances.get(key).copied().unwrap_or(0.0) + d;
                self.pool_balances.insert(key.clone(), new_bal);
            }
        }
        if fast_baskets > 0.0 {
            add_counter(&mut self.moved, "basket", fast_baskets);
        }
        if fast_stones > 0.0 {
            add_counter(&mut self.burned, "stones", fast_stones);
        }
        (total_baskets, total_stones, pool_deltas)
    }

    /// Collects stones from a batch of NPCs into `to`, capped by each NPC's balance.
    pub fn collect_in_npcs(
        &mut self,
        to: &Holder,
        collections: &[(PersonId, f64)],
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        let mut total = 0.0;
        for &(pid, amount) in collections {
            if !amount.is_finite() || amount <= 0.0 {
                continue;
            }
            let holder = Holder::Npc(pid);
            let actual = amount.min(self.balance(&holder));
            if actual <= 0.0 {
                continue;
            }
            total += self.transfer(&holder, to, actual, cause)?;
        }
        Ok(total)
    }

    /// Burns stones from a batch of NPCs, capped by each NPC's available balance.
    pub fn burn_many_npcs(
        &mut self,
        burns: &[(PersonId, f64)],
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        let mut total = 0.0;
        for &(pid, amount) in burns {
            if !amount.is_finite() || amount <= 0.0 {
                continue;
            }
            let holder = Holder::Npc(pid);
            let actual = amount.min(self.balance(&holder));
            if actual <= 0.0 {
                continue;
            }
            total += self.burn(&holder, actual, cause)?;
        }
        Ok(total)
    }

    /// Books Stage-4 NPC living baskets and cultivation stone burns, returning `(baskets, stones)`.
    pub fn book_npc_baskets_and_stones(
        &mut self,
        baskets: &[(PersonId, f64)],
        stones: &[(PersonId, f64)],
    ) -> SimResult<(f64, f64)> {
        let basket_cause = MoneyCause::Custom("baskets".to_owned());
        let basket_total = self.burn_many_npcs(baskets, &basket_cause)?;
        let stone_total = self.burn_many_npcs(stones, &MoneyCause::Stones)?;
        Ok((basket_total, stone_total))
    }

    /// Refunds a deposit to `person_id`, handling detached non-player holders without leaking `M`.
    pub fn refund_person_deposit(
        &mut self,
        person_id: PersonId,
        amount: f64,
        source: &Holder,
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        if !amount.is_finite() || amount <= 0.0 {
            return Ok(0.0);
        }
        let target = if self.player_id == Some(person_id) {
            Holder::Player
        } else {
            Holder::Npc(person_id)
        };
        let actual = amount.min(self.balance(source));
        if actual <= 0.0 {
            return Ok(0.0);
        }
        self.transfer(source, &target, actual, cause)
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

    /// Sets the reserve floor for market pool `key`.
    pub fn set_pool_reserve_floor(&mut self, key: MarketKey, floor: f64) {
        self.pool_reserve_floors.insert(key, floor.max(0.0));
    }

    fn is_player_holder(&self, holder: &Holder) -> bool {
        matches!(holder, Holder::Player)
            || matches!((holder, self.player_id), (Holder::Npc(id), Some(pid)) if *id == pid)
    }
}

fn add_counter(map: &mut OrdMap<String, f64>, key: &str, delta: f64) {
    if let Some(entry) = map.get_mut(key) {
        *entry += delta;
    } else {
        map.insert(key.to_owned(), delta);
    }
}

fn holder_token(holder: &Holder) -> String {
    match holder {
        Holder::Player => "player".to_owned(),
        Holder::Npc(id) => id.to_string(),
        Holder::Sect(id) => id.to_string(),
        Holder::Pool(k) => format!("pool:{}", k.0),
        Holder::Stash(k) => format!("stash:{}", k.0),
    }
}

fn parse_holder_token(tok: &str) -> SimResult<Holder> {
    if tok == "player" {
        return Ok(Holder::Player);
    }
    if let Some(rest) = tok.strip_prefix("pool:") {
        return Ok(Holder::Pool(MarketKey(rest.to_owned())));
    }
    if let Some(rest) = tok.strip_prefix("stash:") {
        return Ok(Holder::Stash(MarketKey(rest.to_owned())));
    }
    if tok.starts_with('p') {
        return Ok(Holder::Npc(tok.parse()?));
    }
    if tok.starts_with('s') {
        return Ok(Holder::Sect(tok.parse()?));
    }
    Err(SimError::Invariant {
        reason: format!("unknown escrow holder token '{tok}'"),
    })
}
