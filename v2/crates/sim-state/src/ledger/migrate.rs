//! Checked player ownership transitions and fractional purse settlement on [`MoneyLedger`].

use sim_core::{IdKey, MAX_TABLE_ID, OrdMap, PersonId, SimError, SimResult, gmath};

use super::checked_math::{
    MAX_EXACT_WHOLE_STONES, checked_book_cause, checked_counter_add, checked_escrow_whole_stones,
    checked_exact_ceiling, checked_fractional_credit, checked_non_player_credit,
    checked_player_add, checked_player_sub, checked_source_balance,
};
use super::{
    Holder, MarketKey, MoneyCause, MoneyLedger, NEGATIVE_BALANCE_TOLERANCE, check_holder_id,
    escrow, set_counter,
};

impl MoneyLedger {
    /// Fallible variant of [`Self::set_player_id_raw`] surfacing alias-absorption errors atomically.
    pub fn try_set_player_id_raw(&mut self, player_id: Option<PersonId>) -> SimResult<()> {
        let prev = self.player_id;
        self.player_id = player_id;
        if let Err(err) = self.try_absorb_player_aliases() {
            self.player_id = prev;
            return Err(err);
        }
        Ok(())
    }

    /// Fallible variant of [`Self::seed_balance`] rejecting `id > MAX_TABLE_ID` or invalid amounts.
    pub fn try_seed_balance(&mut self, holder: &Holder, amount: f64) -> SimResult<()> {
        check_holder_id(holder)?;
        if !amount.is_finite() || amount < 0.0 {
            return Err(SimError::Invariant {
                reason: format!("invalid seed_balance amount {amount}"),
            });
        }
        self.seed_balance(holder, amount);
        Ok(())
    }

    /// Folds anything filed under the active player's own person ID (`npc_balances` slot,
    /// `"pN"` escrow payer) into the player purse and `"player"` payer using checked math.
    ///
    /// Neither side counts towards `M`, so this never changes [`Self::ledger_gap`].
    pub(super) fn try_absorb_player_aliases(&mut self) -> SimResult<()> {
        let Some(pid) = self.player_id else {
            return Ok(());
        };
        if pid.get() > MAX_TABLE_ID {
            return Err(SimError::Invariant {
                reason: format!("ledger player_id '{pid}' exceeds {MAX_TABLE_ID}"),
            });
        }
        let stray = self.npc_slot(pid);
        if !stray.is_finite() || stray < 0.0 {
            return Err(SimError::Invariant {
                reason: format!("invalid npc_balances slot for player '{pid}': {stray}"),
            });
        }
        if stray != 0.0 {
            let next_bal = checked_player_add(self.player_balance, stray, "absorb_player_aliases")?;
            self.player_balance = gmath::norm_zero(next_bal);
            self.set_npc_slot(pid, 0.0);
        }
        let _ = self.relabel_escrow_payer(&pid.to_string(), escrow::PLAYER_TOKEN);
        Ok(())
    }

    /// Best-effort alias absorption used by infallible raw-import initialization.
    pub(super) fn absorb_player_aliases(&mut self) {
        let _ = self.try_absorb_player_aliases();
    }

    /// Sums held escrow stones currently attributed to `payer` in exact `i128` arithmetic.
    fn sum_escrow_for_payer(&self, payer: &str) -> SimResult<i128> {
        let mut total: i128 = 0;
        for (lot, hold) in self.escrow_held.iter() {
            if hold.payer == payer {
                checked_escrow_whole_stones(
                    hold.whole_stones,
                    &format!("escrow hold on '{}'", lot.0),
                )?;
                total = total
                    .checked_add(i128::from(hold.whole_stones))
                    .ok_or_else(|| SimError::Invariant {
                        reason: "migrate_player escrow sum overflow".to_owned(),
                    })?;
                if total > i128::from(MAX_EXACT_WHOLE_STONES) {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "migrate_player escrow sum {total} exceeds exact whole-stone ceiling {MAX_EXACT_WHOLE_STONES}"
                        ),
                    });
                }
            }
        }
        Ok(total)
    }

    /// Atomically transitions player ownership to `to` while keeping Formula H gap at 0.
    ///
    /// Preflights all `MAX_TABLE_ID`, finiteness, escrow-hold, and `checked_f64_{add,sub}`
    /// invariants before mutating any slot so `Err` leaves the ledger completely unchanged.
    pub fn try_migrate_player(
        &mut self,
        from: Option<PersonId>,
        to: Option<PersonId>,
    ) -> SimResult<()> {
        if let Some(pid) = self.player_id
            && pid.get() > MAX_TABLE_ID
        {
            return Err(SimError::Invariant {
                reason: format!("ledger player_id '{pid}' exceeds {MAX_TABLE_ID}"),
            });
        }
        let old = self.player_id.or(if from != to { from } else { None });
        if let Some(oid) = old
            && oid.get() > MAX_TABLE_ID
        {
            return Err(SimError::Invariant {
                reason: format!("migrate_player from id '{oid}' exceeds {MAX_TABLE_ID}"),
            });
        }
        if let Some(nid) = to
            && nid.get() > MAX_TABLE_ID
        {
            return Err(SimError::Invariant {
                reason: format!("migrate_player to id '{nid}' exceeds {MAX_TABLE_ID}"),
            });
        }
        if !self.player_balance.is_finite() || self.player_balance < 0.0 {
            return Err(SimError::Invariant {
                reason: format!(
                    "invalid player_balance in migrate_player: {}",
                    self.player_balance
                ),
            });
        }
        if !self.player_net.is_finite() {
            return Err(SimError::Invariant {
                reason: format!(
                    "non-finite player_net in migrate_player: {}",
                    self.player_net
                ),
            });
        }

        // Preflight alias absorption without mutating.
        let mut sim_player_bal = self.player_balance;
        let mut stray_pid: Option<PersonId> = None;
        if let Some(pid) = self.player_id {
            let stray = self.npc_slot(pid);
            if !stray.is_finite() || stray < 0.0 {
                return Err(SimError::Invariant {
                    reason: format!("invalid npc_balances slot for player '{pid}': {stray}"),
                });
            }
            if stray != 0.0 {
                sim_player_bal =
                    checked_player_add(sim_player_bal, stray, "migrate_player absorb")?;
                stray_pid = Some(pid);
            }
        }

        if self.player_id.is_some() && self.player_id == to {
            if let Some(pid) = stray_pid {
                self.player_balance = gmath::norm_zero(sim_player_bal);
                self.set_npc_slot(pid, 0.0);
            }
            if let Some(pid) = self.player_id {
                let _ = self.relabel_escrow_payer(&pid.to_string(), escrow::PLAYER_TOKEN);
            }
            return Ok(());
        }

        // Preflight outgoing player -> NPC and incoming NPC -> player arithmetic.
        let mut sim_player_net = self.player_net;
        let mut old_npc_update: Option<(PersonId, f64)> = None;
        if let Some(old_id) = old
            && old != to
        {
            let old_purse = sim_player_bal;
            sim_player_bal = 0.0;
            let base_old_npc = if stray_pid == Some(old_id) {
                0.0
            } else {
                let raw = checked_source_balance(self.npc_slot(old_id), "migrate_player old_npc")?;
                if raw < 0.0 {
                    return Err(SimError::Invariant {
                        reason: format!("negative old_npc balance in migrate_player: {raw}"),
                    });
                }
                raw
            };
            let next_old_npc =
                checked_non_player_credit(base_old_npc, old_purse, "migrate_player old_npc")?;
            let player_held = self.sum_escrow_for_payer(escrow::PLAYER_TOKEN)?;
            let alias_held = if self.player_id == Some(old_id) {
                self.sum_escrow_for_payer(&old_id.to_string())?
            } else {
                0_i128
            };
            let total_held_i128 =
                player_held
                    .checked_add(alias_held)
                    .ok_or_else(|| SimError::Invariant {
                        reason: "migrate_player old_held overflow".to_owned(),
                    })?;
            if total_held_i128 > i128::from(MAX_EXACT_WHOLE_STONES) {
                return Err(SimError::Invariant {
                    reason: format!(
                        "migrate_player old_held {total_held_i128} exceeds exact whole-stone ceiling {MAX_EXACT_WHOLE_STONES}"
                    ),
                });
            }
            let total_held = total_held_i128 as f64;
            let out_delta = checked_player_add(old_purse, total_held, "migrate_player out_delta")?;
            sim_player_net =
                checked_player_sub(sim_player_net, out_delta, "migrate_player out player_net")?;
            old_npc_update = Some((old_id, next_old_npc));
        }

        if let Some(new_id) = to {
            let raw_new_purse =
                checked_source_balance(self.npc_slot(new_id), "migrate_player new_purse")?;
            if raw_new_purse < -NEGATIVE_BALANCE_TOLERANCE {
                return Err(SimError::Invariant {
                    reason: format!("negative npc balance in migrate_player: {raw_new_purse}"),
                });
            }
            let new_purse = raw_new_purse.max(0.0);
            sim_player_bal =
                checked_player_add(sim_player_bal, new_purse, "migrate_player new_bal")?;
            let new_held = self.sum_escrow_for_payer(&new_id.to_string())? as f64;
            let in_delta = checked_player_add(new_purse, new_held, "migrate_player in_delta")?;
            sim_player_net =
                checked_player_add(sim_player_net, in_delta, "migrate_player in player_net")?;
        }

        // All checks passed: commit atomically.
        if let Some(pid) = self.player_id {
            if stray_pid.is_some() {
                self.set_npc_slot(pid, 0.0);
            }
            let _ = self.relabel_escrow_payer(&pid.to_string(), escrow::PLAYER_TOKEN);
        }
        self.player_id = None;
        if let Some((old_id, next_old_npc)) = old_npc_update {
            self.set_npc_slot(old_id, next_old_npc);
            let _ = self.relabel_escrow_payer(escrow::PLAYER_TOKEN, &old_id.to_string());
        }
        if let Some(new_id) = to {
            self.set_npc_slot(new_id, 0.0);
            let _ = self.relabel_escrow_payer(&new_id.to_string(), escrow::PLAYER_TOKEN);
        }
        self.player_balance = gmath::norm_zero(sim_player_bal);
        self.player_net = gmath::norm_zero(sim_player_net);
        self.player_id = to;
        Ok(())
    }

    /// Transitions player ownership to `to` while keeping Formula H gap at 0.
    ///
    /// Legacy infallible wrapper around [`Self::try_migrate_player`]. New callers should prefer
    /// [`Self::try_migrate_player`] so arithmetic or ID-cap errors surface explicitly.
    pub fn migrate_player(&mut self, from: Option<PersonId>, to: Option<PersonId>) {
        let _ = self.try_migrate_player(from, to);
    }

    /// Settles any sub-stone fractional remainder (`player_balance - floor(player_balance)`)
    /// after possessing a fractional-purse NPC, routing it to `pool_key` (or burning it when
    /// `pool_key` is `None`) while preserving exact Formula H conservation (`ledger_gap() == 0`).
    ///
    /// Matches v1 `session_succession.gd` (`possess_rounding`), ensuring subsequent whole-stone
    /// player burns/transfers never strand `< 1.0` stone dust on death (`dead_non_player_lt_nz == 0`).
    pub fn settle_player_fractional_remainder(
        &mut self,
        pool_key: Option<&MarketKey>,
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        self.check_attached_holder(&Holder::Player)?;
        if let Some(mk) = pool_key {
            check_holder_id(&Holder::Pool(mk.clone()))?;
        }
        let bal =
            checked_source_balance(self.player_balance, "settle_player_fractional_remainder")?;
        if bal < 0.0 {
            return Err(SimError::Invariant {
                reason: format!(
                    "negative player_balance in settle_player_fractional_remainder: {bal}"
                ),
            });
        }
        checked_exact_ceiling("settle_player_fractional_remainder player_balance", bal)?;
        let whole = bal.floor();
        let frac = bal - whole;
        if frac <= 0.0 {
            return Ok(0.0);
        }
        let next_player_net = checked_player_sub(
            self.player_net,
            frac,
            "settle_player_fractional_remainder player_net",
        )?;
        if let Some(mk) = pool_key {
            let pool = Holder::Pool(mk.clone());
            let cur_pool =
                checked_source_balance(self.balance(&pool), "settle_player_fractional_remainder")?;
            let next_pool = checked_fractional_credit(
                cur_pool,
                frac,
                "settle_player_fractional_remainder pool",
            )?;
            let cause_key = cause.as_key();
            let next_moved = if cause_key.is_empty() {
                None
            } else {
                Some(checked_counter_add(
                    &self.moved,
                    cause_key,
                    frac,
                    "settle_player_fractional_remainder moved",
                )?)
            };
            self.player_balance = gmath::norm_zero(whole);
            self.set_balance(&pool, next_pool);
            self.player_net = gmath::norm_zero(next_player_net);
            if let Some(next) = next_moved {
                set_counter(&mut self.moved, cause_key, next);
            }
        } else {
            checked_book_cause(cause.as_key(), "settle_player_fractional_remainder burned")?;
            let cur_burned = self.burned.get(cause.as_key()).copied().unwrap_or(0.0);
            let next_burned = checked_fractional_credit(
                cur_burned,
                frac,
                "settle_player_fractional_remainder burned",
            )?;
            self.player_balance = gmath::norm_zero(whole);
            self.player_net = gmath::norm_zero(next_player_net);
            set_counter(&mut self.burned, cause.as_key(), next_burned);
        }
        Ok(frac)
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
        self.check_attached_holder(from)?;
        self.check_attached_holder(to)?;
        if !raw_amount.is_finite() || raw_amount <= 0.0 || !floor.is_finite() {
            return Ok(0.0);
        }
        let bal = checked_source_balance(self.balance(from), "transfer_above_floor")?;
        let available = (bal - floor.max(0.0)).max(0.0);
        let amt = raw_amount.min(available);
        if amt <= 0.0 {
            return Ok(0.0);
        }
        self.transfer(from, to, amt, cause)
    }

    /// Refunds a deposit to `person_id`, handling detached non-player holders without leaking `M`.
    pub fn refund_person_deposit(
        &mut self,
        person_id: PersonId,
        amount: f64,
        source: &Holder,
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        self.check_attached_holder(source)?;
        if !amount.is_finite() || amount <= 0.0 {
            return Ok(0.0);
        }
        let target = if self.player_id == Some(person_id) {
            Holder::Player
        } else {
            Holder::Npc(person_id)
        };
        let avail = checked_source_balance(self.balance(source), "refund_person_deposit")?;
        let actual = amount.min(avail);
        if actual <= 0.0 {
            return Ok(0.0);
        }
        self.transfer(source, &target, actual, cause)
    }

    /// Normalizes any `-0.0` balances, books, stipends, floors, and escrow counters to `+0.0`
    /// while preserving non-finite values verbatim so [`Self::check_finite`] still rejects them.
    pub fn normalize_negative_zeros(&mut self) {
        self.player_balance = gmath::norm_zero(self.player_balance);
        self.player_net = gmath::norm_zero(self.player_net);
        self.season_start_m = gmath::norm_zero(self.season_start_m);
        self.escrow_deposited = gmath::norm_zero(self.escrow_deposited);
        self.escrow_released = gmath::norm_zero(self.escrow_released);
        for (_, v) in self.pool_balances.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
        for (_, v) in self.stash_balances.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
        for (_, v) in self.minted.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
        for (_, v) in self.burned.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
        for (_, v) in self.moved.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
        for (_, v) in self.stipends_by_sect.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
        for (_, v) in self.pool_reserve_floors.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
    }

    /// Imports season book counters (`m_books`).
    pub fn seed_books(
        &mut self,
        season_start_m: f64,
        player_net: f64,
        mut minted: OrdMap<String, f64>,
        mut burned: OrdMap<String, f64>,
        mut moved: OrdMap<String, f64>,
    ) {
        self.season_start_m = gmath::norm_zero(season_start_m);
        self.player_net = gmath::norm_zero(player_net);
        for m in [&mut minted, &mut burned, &mut moved] {
            for (_, v) in m.iter_mut() {
                *v = gmath::norm_zero(*v);
            }
        }
        self.minted = minted;
        self.burned = burned;
        self.moved = moved;
    }

    /// Imports sect stipend table (`m_stipends.by_sect`).
    pub fn seed_stipends(&mut self, mut by_sect: OrdMap<String, f64>) {
        for (_, v) in by_sect.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
        self.stipends_by_sect = by_sect;
    }

    /// Replaces the stored sect stipend table (`m_stipends.by_sect`).
    pub fn set_stipends_by_sect(&mut self, mut by_sect: OrdMap<String, f64>) {
        for (_, v) in by_sect.iter_mut() {
            *v = gmath::norm_zero(*v);
        }
        self.stipends_by_sect = by_sect;
    }

    /// Sets the reserve floor for market pool `key` (preserving non-finite values so
    /// [`Self::check_finite`] rejects `NaN` identically to `INFINITY`).
    pub fn set_pool_reserve_floor(&mut self, key: MarketKey, floor: f64) {
        let clamped = if floor.is_finite() {
            gmath::norm_zero(floor.max(0.0))
        } else {
            floor
        };
        self.pool_reserve_floors.insert(key, clamped);
    }
}
