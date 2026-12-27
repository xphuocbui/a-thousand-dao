//! Batched NPC settlement and floor-limited transfers on [`MoneyLedger`].

use sim_core::{IdKey, MAX_TABLE_ID, OrdMap, PersonId, SimError, SimResult};

use super::checked_math::{
    MAX_EXACT_WHOLE_STONES_F64, checked_book_cause, checked_bounded_f64_add,
    checked_bounded_f64_sub, checked_counter_add, checked_non_player_credit,
    checked_non_player_debit, checked_player_whole_stones, checked_source_balance,
};
use super::{Holder, MarketKey, MoneyCause, MoneyLedger, set_counter};

impl MoneyLedger {
    /// Pays a batch of NPCs in deterministic slice order from `from`.
    ///
    /// Strictly atomic: validates the entire batch before mutating any balance or book counter.
    pub fn pay_out_npcs(
        &mut self,
        from: &Holder,
        payouts: &[(PersonId, f64)],
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        self.check_attached_holder(from)?;
        for &(pid, amount) in payouts {
            if amount.is_finite() && amount > 0.0 && pid.get() > MAX_TABLE_ID {
                return Err(SimError::Invariant {
                    reason: format!("payout person id '{pid}' exceeds {MAX_TABLE_ID}"),
                });
            }
        }
        let from_is_player = self.is_player_holder(from);
        let mut sim_avail = checked_source_balance(self.balance(from), "pay_out_npcs")?;
        let mut sim_player_bal = self.player_balance;
        let mut sim_player_net = self.player_net;
        let cause_key = cause.as_key();
        let mut sim_moved = self.moved.get(cause_key).copied().unwrap_or(0.0);
        let mut sim_npcs: OrdMap<PersonId, f64> = OrdMap::new();
        let mut total = 0.0;
        let mut moved_any = false;

        for &(pid, amount) in payouts {
            if !amount.is_finite() || amount <= 0.0 {
                continue;
            }
            let to_is_player = self.player_id == Some(pid);
            if *from == Holder::Npc(pid) || (from_is_player && to_is_player) {
                continue;
            }
            let capped = amount.min(sim_avail);
            if capped <= 0.0 {
                break;
            }
            let actual = if from_is_player || to_is_player {
                let whole = checked_player_whole_stones(capped, "transfer")?;
                if whole == 0.0 {
                    continue;
                }
                if sim_avail < whole {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "insufficient funds for cause '{}': have {sim_avail}, need {whole}",
                            cause.as_key()
                        ),
                    });
                }
                whole
            } else {
                capped
            };

            let next_avail = if from_is_player {
                checked_bounded_f64_sub(
                    sim_avail,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "pay_out_npcs player source",
                )?
                .max(0.0)
            } else {
                checked_non_player_debit(sim_avail, actual, "pay_out_npcs")?
            };

            if to_is_player {
                sim_player_bal = checked_bounded_f64_add(
                    sim_player_bal,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "pay_out_npcs player destination",
                )?;
                sim_player_net = checked_bounded_f64_add(
                    sim_player_net,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "pay_out_npcs player_net",
                )?;
            } else {
                let cur_npc = sim_npcs
                    .get(&pid)
                    .copied()
                    .unwrap_or_else(|| self.npc_slot(pid));
                let next_npc =
                    checked_non_player_credit(cur_npc, actual, "pay_out_npcs destination")?;
                sim_npcs.insert(pid, next_npc);
                if from_is_player {
                    sim_player_bal = next_avail;
                    sim_player_net = checked_bounded_f64_sub(
                        sim_player_net,
                        actual,
                        MAX_EXACT_WHOLE_STONES_F64,
                        "pay_out_npcs player_net",
                    )?;
                }
            }
            if !cause_key.is_empty() {
                sim_moved = checked_non_player_credit(sim_moved, actual, "pay_out_npcs moved")?;
            }
            sim_avail = next_avail;
            total += actual;
            moved_any = true;
        }

        if moved_any {
            if !from_is_player {
                self.set_balance(from, sim_avail);
            }
            for (&pid, &bal) in sim_npcs.iter() {
                self.set_npc_slot(pid, bal);
            }
            self.player_balance = sim_player_bal;
            self.player_net = sim_player_net;
            if !cause_key.is_empty() {
                set_counter(&mut self.moved, cause_key, sim_moved);
            }
        }
        Ok(total)
    }

    /// Strict fallible variant of [`Self::settle_npc_baskets_and_stones_batch`]: fails closed on
    /// out-of-range person IDs, non-finite purses, player `transfer`/`burn` errors, non-player
    /// debit precision loss above `2^53`, and pool/counter overflow.
    pub fn try_settle_npc_baskets_and_stones_batch<F>(
        &mut self,
        pool_keys: &[MarketKey],
        count: usize,
        params_at: F,
        on_settled: impl FnMut(usize, f64, f64),
    ) -> SimResult<(f64, f64, Vec<f64>)>
    where
        F: FnMut(usize) -> (PersonId, usize, f64, f64, f64, f64),
    {
        self.settle_npc_baskets_and_stones_inner(pool_keys, count, params_at, on_settled, true)
    }

    /// Atomically settles Stage-4 NPC living baskets into market pools and burns cultivation stones.
    ///
    /// Books `moved["basket"]`, `burned["stones"]`, and `pool_balances` once per batch/market
    /// instead of once per NPC, while flushing pending fast-path deltas before delegating any
    /// active player holder to `transfer`/`burn`.
    pub fn settle_npc_baskets_and_stones_batch<F>(
        &mut self,
        pool_keys: &[MarketKey],
        count: usize,
        params_at: F,
        on_settled: impl FnMut(usize, f64, f64),
    ) -> (f64, f64, Vec<f64>)
    where
        F: FnMut(usize) -> (PersonId, usize, f64, f64, f64, f64),
    {
        self.settle_npc_baskets_and_stones_inner(pool_keys, count, params_at, on_settled, false)
            .unwrap_or_else(|_| (0.0, 0.0, vec![0.0; pool_keys.len()]))
    }

    fn settle_npc_baskets_and_stones_inner<F>(
        &mut self,
        pool_keys: &[MarketKey],
        count: usize,
        params_at: F,
        mut on_settled: impl FnMut(usize, f64, f64),
        strict: bool,
    ) -> SimResult<(f64, f64, Vec<f64>)>
    where
        F: FnMut(usize) -> (PersonId, usize, f64, f64, f64, f64),
    {
        let items: Vec<_> = (0..count).map(params_at).collect();
        if strict {
            for &(pid, ms_idx, ..) in &items {
                if pool_keys.get(ms_idx).is_none() {
                    continue;
                }
                if pid.get() > MAX_TABLE_ID {
                    return Err(SimError::Invariant {
                        reason: format!("settle batch person id '{pid}' exceeds {MAX_TABLE_ID}"),
                    });
                }
                let purse = self.person_balance(pid);
                if !purse.is_finite() {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "non-finite purse for '{pid}' in settle_npc_baskets_and_stones_batch: {purse}"
                        ),
                    });
                }
            }
        }
        let mut canon_keys: Vec<&MarketKey> = Vec::new();
        let mut ms_to_canon: Vec<usize> = Vec::with_capacity(pool_keys.len());
        for key in pool_keys {
            if let Some(pos) = canon_keys.iter().position(|k| *k == key) {
                ms_to_canon.push(pos);
            } else {
                ms_to_canon.push(canon_keys.len());
                canon_keys.push(key);
            }
        }
        let mut pool_deltas = vec![0.0_f64; pool_keys.len()];
        let mut pending_pool_credits = vec![0.0_f64; canon_keys.len()];
        let mut total_baskets = 0.0_f64;
        let mut total_stones = 0.0_f64;
        let mut fast_baskets = 0.0_f64;
        let mut fast_stones = 0.0_f64;

        let flush_fast =
            |ledger: &mut Self, pending: &mut [f64], fb: &mut f64, fs: &mut f64| -> SimResult<()> {
                let mut next_pools: Vec<(usize, f64)> = Vec::new();
                for (canon_idx, key) in canon_keys.iter().enumerate() {
                    let d = pending.get(canon_idx).copied().unwrap_or(0.0);
                    if d > 0.0 {
                        let cur = ledger.pool_balances.get(*key).copied().unwrap_or(0.0);
                        match checked_non_player_credit(cur, d, "basket pool settle") {
                            Ok(new_bal) => next_pools.push((canon_idx, new_bal)),
                            Err(e) if strict => return Err(e),
                            Err(_) => {}
                        }
                    }
                }
                let next_moved = if *fb > 0.0 {
                    match checked_counter_add(&ledger.moved, "basket", *fb, "basket moved") {
                        Ok(next) => Some(next),
                        Err(e) if strict => return Err(e),
                        Err(_) => None,
                    }
                } else {
                    None
                };
                let next_burned = if *fs > 0.0 {
                    match checked_counter_add(&ledger.burned, "stones", *fs, "stones burned") {
                        Ok(next) => Some(next),
                        Err(e) if strict => return Err(e),
                        Err(_) => None,
                    }
                } else {
                    None
                };
                for (canon_idx, new_bal) in next_pools {
                    ledger
                        .pool_balances
                        .insert(canon_keys[canon_idx].clone(), new_bal);
                }
                for slot in pending.iter_mut() {
                    *slot = 0.0;
                }
                if let Some(next) = next_moved {
                    set_counter(&mut ledger.moved, "basket", next);
                }
                *fb = 0.0;
                if let Some(next) = next_burned {
                    set_counter(&mut ledger.burned, "stones", next);
                }
                *fs = 0.0;
                Ok(())
            };

        for (i, &(pid, ms_idx, raw_cost, raw_floor, raw_s_spend, raw_cap_lt)) in
            items.iter().enumerate()
        {
            let Some(pool_key) = pool_keys.get(ms_idx) else {
                on_settled(i, 0.0, 0.0);
                continue;
            };
            let canon_idx = ms_to_canon[ms_idx];
            let cost = if raw_cost.is_finite() && raw_cost > 0.0 {
                raw_cost
            } else {
                0.0
            };
            let res_floor = if raw_floor.is_finite() {
                raw_floor.max(0.0)
            } else {
                f64::INFINITY
            };
            let eff_s_spend = if raw_s_spend.is_finite() && raw_s_spend > 0.0 {
                raw_s_spend
            } else {
                0.0
            };
            let cap_lt = if raw_cap_lt.is_finite() && raw_cap_lt > 0.0 {
                raw_cap_lt
            } else {
                0.0
            };
            if self.player_id == Some(pid) {
                flush_fast(
                    self,
                    &mut pending_pool_credits,
                    &mut fast_baskets,
                    &mut fast_stones,
                )?;
                let holder = Holder::Npc(pid);
                let purse = self.balance(&holder);
                if !purse.is_finite() {
                    if strict {
                        return Err(SimError::Invariant {
                            reason: format!(
                                "non-finite player purse in settle_npc_baskets_and_stones_batch: {purse}"
                            ),
                        });
                    }
                    on_settled(i, 0.0, 0.0);
                    continue;
                }
                let excess = (purse - res_floor).max(0.0);
                let spend = cost.min(excess);
                let paid = spend.min(purse);
                let moved = if paid > 0.0 && !pool_key.0.is_empty() {
                    let res = self.transfer(
                        &holder,
                        &Holder::Pool(pool_key.clone()),
                        paid,
                        &MoneyCause::Moved("basket".to_owned()),
                    );
                    if strict { res? } else { res.unwrap_or(0.0) }
                } else {
                    0.0
                };
                if moved > 0.0
                    && let Some(slot) = pool_deltas.get_mut(ms_idx)
                {
                    *slot += moved;
                }
                let rem = self.balance(&holder);
                let burned_want = if eff_s_spend > 0.0 && cap_lt > 0.0 && rem > 0.0 {
                    let rem_excess = (excess - moved).max(0.0);
                    if rem_excess > 0.0 {
                        (eff_s_spend * rem_excess).min(cap_lt).min(rem)
                    } else {
                        0.0
                    }
                } else {
                    0.0
                };
                let burned = if burned_want > 0.0 && burned_want.is_finite() {
                    match self.burn(&holder, burned_want, &MoneyCause::Stones) {
                        Ok(v) => v,
                        Err(e) if strict => {
                            if moved > 0.0 {
                                on_settled(i, moved, 0.0);
                            }
                            return Err(e);
                        }
                        Err(_) => 0.0,
                    }
                } else {
                    0.0
                };
                total_baskets += moved;
                total_stones += burned;
                on_settled(i, moved, burned);
                continue;
            }
            if pid.get() > MAX_TABLE_ID {
                if strict {
                    flush_fast(
                        self,
                        &mut pending_pool_credits,
                        &mut fast_baskets,
                        &mut fast_stones,
                    )?;
                    return Err(SimError::Invariant {
                        reason: format!("settle batch person id '{pid}' exceeds {MAX_TABLE_ID}"),
                    });
                }
                on_settled(i, 0.0, 0.0);
                continue;
            }
            let idx = pid.get() as usize;
            let purse = self.npc_balances.get(idx).copied().unwrap_or(0.0);
            if !purse.is_finite() {
                if strict {
                    flush_fast(
                        self,
                        &mut pending_pool_credits,
                        &mut fast_baskets,
                        &mut fast_stones,
                    )?;
                    return Err(SimError::Invariant {
                        reason: format!(
                            "non-finite npc purse for '{pid}' in settle_npc_baskets_and_stones_batch: {purse}"
                        ),
                    });
                }
                on_settled(i, 0.0, 0.0);
                continue;
            }
            let excess = (purse - res_floor).max(0.0);
            let spend = cost.min(excess);
            let want_paid = if spend > 0.0 && spend.is_finite() {
                spend.min(purse)
            } else {
                0.0
            };
            let mut rem = purse;
            let mut paid = 0.0;
            if want_paid > 0.0 && !pool_key.0.is_empty() {
                let cur_pool = self.pool_balances.get(pool_key).copied().unwrap_or(0.0);
                let cur_pending = pending_pool_credits.get(canon_idx).copied().unwrap_or(0.0);
                let can_credit = checked_non_player_debit(purse, want_paid, "basket npc debit")
                    .and_then(|next_rem| {
                        let next_pending = checked_non_player_credit(
                            cur_pending,
                            want_paid,
                            "basket pool credit",
                        )?;
                        checked_non_player_credit(cur_pool, next_pending, "basket pool balance")?;
                        let next_fast = checked_non_player_credit(
                            fast_baskets,
                            want_paid,
                            "basket fast_baskets",
                        )?;
                        checked_counter_add(&self.moved, "basket", next_fast, "basket moved")?;
                        Ok((next_rem, next_pending, next_fast))
                    });
                match can_credit {
                    Ok((next_rem, next_pending, next_fast)) => {
                        paid = want_paid;
                        rem = next_rem;
                        if let Some(slot) = pending_pool_credits.get_mut(canon_idx) {
                            *slot = next_pending;
                        }
                        if let Some(slot) = pool_deltas.get_mut(ms_idx) {
                            *slot += paid;
                        }
                        fast_baskets = next_fast;
                        total_baskets += paid;
                    }
                    Err(e) if strict => {
                        flush_fast(
                            self,
                            &mut pending_pool_credits,
                            &mut fast_baskets,
                            &mut fast_stones,
                        )?;
                        return Err(e);
                    }
                    Err(_) => {}
                }
            }
            let burned_want = if eff_s_spend > 0.0 && cap_lt > 0.0 && rem > 0.0 {
                let rem_excess = (excess - paid).max(0.0);
                if rem_excess > 0.0 {
                    (eff_s_spend * rem_excess).min(cap_lt).min(rem)
                } else {
                    0.0
                }
            } else {
                0.0
            };
            let burned = if burned_want > 0.0 && burned_want.is_finite() {
                let can_burn = checked_non_player_debit(rem, burned_want, "stones npc debit")
                    .and_then(|next_rem| {
                        let next_fast = checked_non_player_credit(
                            fast_stones,
                            burned_want,
                            "stones fast_stones",
                        )?;
                        checked_counter_add(&self.burned, "stones", next_fast, "stones burned")?;
                        Ok((next_rem, next_fast))
                    });
                match can_burn {
                    Ok((next_rem, next_fast)) => {
                        rem = next_rem;
                        fast_stones = next_fast;
                        total_stones += burned_want;
                        burned_want
                    }
                    Err(e) if strict => {
                        if paid > 0.0 {
                            if self.npc_balances.len() <= idx {
                                self.npc_balances.resize(idx + 1, 0.0);
                            }
                            self.npc_balances[idx] = rem;
                        }
                        flush_fast(
                            self,
                            &mut pending_pool_credits,
                            &mut fast_baskets,
                            &mut fast_stones,
                        )?;
                        if paid > 0.0 {
                            on_settled(i, paid, 0.0);
                        }
                        return Err(e);
                    }
                    Err(_) => 0.0,
                }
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
        flush_fast(
            self,
            &mut pending_pool_credits,
            &mut fast_baskets,
            &mut fast_stones,
        )?;
        Ok((total_baskets, total_stones, pool_deltas))
    }

    /// Collects stones from a batch of NPCs into `to`, capped by each NPC's balance.
    ///
    /// Strictly atomic: validates the entire batch before mutating any balance or book counter.
    pub fn collect_in_npcs(
        &mut self,
        to: &Holder,
        collections: &[(PersonId, f64)],
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        self.check_attached_holder(to)?;
        for &(pid, amount) in collections {
            if amount.is_finite() && amount > 0.0 && pid.get() > MAX_TABLE_ID {
                return Err(SimError::Invariant {
                    reason: format!("collection person id '{pid}' exceeds {MAX_TABLE_ID}"),
                });
            }
        }
        let to_is_player = self.is_player_holder(to);
        let mut sim_to_bal = self.balance(to);
        let mut sim_player_bal = self.player_balance;
        let mut sim_player_net = self.player_net;
        let cause_key = cause.as_key();
        let mut sim_moved = self.moved.get(cause_key).copied().unwrap_or(0.0);
        let mut sim_npcs: OrdMap<PersonId, f64> = OrdMap::new();
        let mut total = 0.0;
        let mut moved_any = false;

        for &(pid, amount) in collections {
            if !amount.is_finite() || amount <= 0.0 {
                continue;
            }
            let from_is_player = self.player_id == Some(pid);
            let avail = if from_is_player {
                checked_source_balance(sim_player_bal, "collect_in_npcs")?
            } else {
                let cur = sim_npcs
                    .get(&pid)
                    .copied()
                    .unwrap_or_else(|| self.npc_slot(pid));
                checked_source_balance(cur, "collect_in_npcs")?
            };
            let capped = amount.min(avail);
            if capped <= 0.0 {
                continue;
            }
            if *to == Holder::Npc(pid) || (from_is_player && to_is_player) {
                continue;
            }
            let actual = if from_is_player || to_is_player {
                let whole = checked_player_whole_stones(capped, "transfer")?;
                if whole == 0.0 {
                    continue;
                }
                if avail < whole {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "insufficient funds for cause '{}': have {avail}, need {whole}",
                            cause.as_key()
                        ),
                    });
                }
                whole
            } else {
                capped
            };

            let next_from = if from_is_player {
                checked_bounded_f64_sub(
                    avail,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "collect_in_npcs player source",
                )?
                .max(0.0)
            } else {
                checked_non_player_debit(avail, actual, "collect_in_npcs")?
            };
            let next_to = if to_is_player {
                checked_bounded_f64_add(
                    sim_player_bal,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "collect_in_npcs player destination",
                )?
            } else {
                let cur_dest = match to {
                    Holder::Npc(dst_pid) => sim_npcs.get(dst_pid).copied().unwrap_or(sim_to_bal),
                    _ => sim_to_bal,
                };
                checked_non_player_credit(cur_dest, actual, "collect_in_npcs destination")?
            };
            let next_pnet = if to_is_player && !from_is_player {
                checked_bounded_f64_add(
                    sim_player_net,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "collect_in_npcs player_net",
                )?
            } else if from_is_player && !to_is_player {
                checked_bounded_f64_sub(
                    sim_player_net,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "collect_in_npcs player_net",
                )?
            } else {
                sim_player_net
            };
            if !cause_key.is_empty() {
                sim_moved = checked_non_player_credit(sim_moved, actual, "collect_in_npcs moved")?;
            }
            if from_is_player {
                sim_player_bal = next_from;
            } else {
                sim_npcs.insert(pid, next_from);
            }
            if to_is_player {
                sim_player_bal = next_to;
            } else if let Holder::Npc(dst_pid) = to {
                sim_npcs.insert(*dst_pid, next_to);
                sim_to_bal = next_to;
            } else {
                sim_to_bal = next_to;
            }
            sim_player_net = next_pnet;
            total += actual;
            moved_any = true;
        }

        if moved_any {
            for (&pid, &bal) in sim_npcs.iter() {
                self.set_npc_slot(pid, bal);
            }
            if !to_is_player && !matches!(to, Holder::Npc(_)) {
                self.set_balance(to, sim_to_bal);
            }
            self.player_balance = sim_player_bal;
            self.player_net = sim_player_net;
            if !cause_key.is_empty() {
                set_counter(&mut self.moved, cause_key, sim_moved);
            }
        }
        Ok(total)
    }

    /// Burns stones from a batch of NPCs, capped by each NPC's available balance.
    ///
    /// Strictly atomic: validates the entire batch before mutating any balance or book counter.
    pub fn burn_many_npcs(
        &mut self,
        burns: &[(PersonId, f64)],
        cause: &MoneyCause,
    ) -> SimResult<f64> {
        checked_book_cause(cause.as_key(), "burn_many_npcs")?;
        for &(pid, amount) in burns {
            if amount.is_finite() && amount > 0.0 && pid.get() > MAX_TABLE_ID {
                return Err(SimError::Invariant {
                    reason: format!("burn person id '{pid}' exceeds {MAX_TABLE_ID}"),
                });
            }
        }
        let mut sim_player_bal = self.player_balance;
        let mut sim_player_net = self.player_net;
        let mut sim_burned = self.burned.get(cause.as_key()).copied().unwrap_or(0.0);
        let mut sim_npcs: OrdMap<PersonId, f64> = OrdMap::new();
        let mut total = 0.0;
        let mut burned_any = false;

        for &(pid, amount) in burns {
            if !amount.is_finite() || amount <= 0.0 {
                continue;
            }
            let from_is_player = self.player_id == Some(pid);
            let avail = if from_is_player {
                checked_source_balance(sim_player_bal, "burn_many_npcs")?
            } else {
                let cur = sim_npcs
                    .get(&pid)
                    .copied()
                    .unwrap_or_else(|| self.npc_slot(pid));
                checked_source_balance(cur, "burn_many_npcs")?
            };
            let capped = amount.min(avail);
            if capped <= 0.0 {
                continue;
            }
            let actual = if from_is_player {
                let whole = checked_player_whole_stones(capped, "burn")?;
                if whole == 0.0 {
                    continue;
                }
                if avail < whole {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "insufficient funds to burn for cause '{}': have {avail}, need {whole}",
                            cause.as_key()
                        ),
                    });
                }
                whole
            } else {
                capped
            };

            let next_from = if from_is_player {
                checked_bounded_f64_sub(
                    avail,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "burn_many_npcs player source",
                )?
                .max(0.0)
            } else {
                checked_non_player_debit(avail, actual, "burn_many_npcs")?
            };
            let next_pnet = if from_is_player {
                checked_bounded_f64_sub(
                    sim_player_net,
                    actual,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "burn_many_npcs player_net",
                )?
            } else {
                sim_player_net
            };
            sim_burned = checked_non_player_credit(sim_burned, actual, "burn_many_npcs burned")?;
            if from_is_player {
                sim_player_bal = next_from;
            } else {
                sim_npcs.insert(pid, next_from);
            }
            sim_player_net = next_pnet;
            total += actual;
            burned_any = true;
        }

        if burned_any {
            for (&pid, &bal) in sim_npcs.iter() {
                self.set_npc_slot(pid, bal);
            }
            self.player_balance = sim_player_bal;
            self.player_net = sim_player_net;
            set_counter(&mut self.burned, cause.as_key(), sim_burned);
        }
        Ok(total)
    }
}
