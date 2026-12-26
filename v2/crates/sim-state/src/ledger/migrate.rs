//! Checked player ownership transitions and fractional purse settlement on [`MoneyLedger`].

use sim_core::{IdKey, MAX_TABLE_ID, PersonId, SimError, SimResult};

use super::checked_math::{
    checked_counter_add, checked_escrow_whole_stones, checked_exact_ceiling, checked_f64_add,
    checked_fractional_credit, checked_player_add, checked_player_sub, checked_source_balance,
};
use super::{Holder, MarketKey, MoneyCause, MoneyLedger, check_holder_id, escrow, set_counter};

impl MoneyLedger {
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
        if !stray.is_finite() {
            return Err(SimError::Invariant {
                reason: format!("non-finite npc_balances slot for player '{pid}': {stray}"),
            });
        }
        if stray != 0.0 {
            let next_bal = checked_f64_add(self.player_balance, stray, "absorb_player_aliases")?;
            self.player_balance = next_bal;
            self.set_npc_slot(pid, 0.0);
        }
        let _ = self.relabel_escrow_payer(&pid.to_string(), escrow::PLAYER_TOKEN);
        Ok(())
    }

    /// Best-effort alias absorption used by infallible raw-import initialization.
    pub(super) fn absorb_player_aliases(&mut self) {
        let _ = self.try_absorb_player_aliases();
    }

    /// Sums held escrow stones currently attributed to `payer` using checked arithmetic.
    fn sum_escrow_for_payer(&self, payer: &str) -> SimResult<f64> {
        let mut total = 0.0;
        for (lot, hold) in self.escrow_held.iter() {
            if hold.payer == payer {
                let amt = checked_escrow_whole_stones(
                    hold.whole_stones,
                    &format!("escrow hold on '{}'", lot.0),
                )?;
                total = checked_f64_add(total, amt, "migrate_player escrow sum")?;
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
            if !stray.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!("non-finite npc_balances slot for player '{pid}': {stray}"),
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
                self.player_balance = sim_player_bal;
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
                checked_source_balance(self.npc_slot(old_id), "migrate_player old_npc")?
            };
            let next_old_npc = checked_f64_add(base_old_npc, old_purse, "migrate_player old_npc")?;
            let old_npc_absorbed = next_old_npc == base_old_npc
                && (old_purse >= 1e-12 || base_old_npc.abs() >= (1_i64 << 35) as f64);
            if old_purse > 0.0
                && (old_npc_absorbed || ((next_old_npc - base_old_npc) - old_purse).abs() > 1e-6)
            {
                return Err(SimError::Invariant {
                    reason: format!(
                        "migrate_player old_npc credit lost precision: {base_old_npc} + {old_purse} -> {next_old_npc}"
                    ),
                });
            }
            let player_held = self.sum_escrow_for_payer(escrow::PLAYER_TOKEN)?;
            let alias_held = if self.player_id == Some(old_id) {
                self.sum_escrow_for_payer(&old_id.to_string())?
            } else {
                0.0
            };
            let total_held = checked_f64_add(player_held, alias_held, "migrate_player old_held")?;
            let out_delta = checked_f64_add(old_purse, total_held, "migrate_player out_delta")?;
            sim_player_net =
                checked_player_sub(sim_player_net, out_delta, "migrate_player out player_net")?;
            old_npc_update = Some((old_id, next_old_npc));
        }

        if let Some(new_id) = to {
            let new_purse =
                checked_source_balance(self.npc_slot(new_id), "migrate_player new_purse")?;
            if new_purse < 0.0 {
                return Err(SimError::Invariant {
                    reason: format!("negative npc balance in migrate_player: {new_purse}"),
                });
            }
            sim_player_bal =
                checked_player_add(sim_player_bal, new_purse, "migrate_player new_bal")?;
            let new_held = self.sum_escrow_for_payer(&new_id.to_string())?;
            let in_delta = checked_f64_add(new_purse, new_held, "migrate_player in_delta")?;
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
        self.player_balance = sim_player_bal;
        self.player_net = sim_player_net;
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
            let next_moved = checked_counter_add(
                &self.moved,
                cause.as_key(),
                frac,
                "settle_player_fractional_remainder moved",
            )?;
            self.player_balance = whole;
            self.set_balance(&pool, next_pool);
            self.player_net = next_player_net;
            set_counter(&mut self.moved, cause.as_key(), next_moved);
        } else {
            let cur_burned = self.burned.get(cause.as_key()).copied().unwrap_or(0.0);
            let next_burned = checked_fractional_credit(
                cur_burned,
                frac,
                "settle_player_fractional_remainder burned",
            )?;
            self.player_balance = whole;
            self.player_net = next_player_net;
            set_counter(&mut self.burned, cause.as_key(), next_burned);
        }
        Ok(frac)
    }
}
