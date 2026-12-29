//! Batched NPC settlement and floor-limited transfers on [`MoneyLedger`].

use sim_core::{IdKey, MAX_TABLE_ID, OrdMap, PersonId, SimError, SimResult, gmath};

use super::checked_math::{
    MAX_EXACT_WHOLE_STONES_F64, checked_book_cause, checked_bounded_f64_add,
    checked_bounded_f64_sub, checked_non_player_credit, checked_non_player_debit,
    checked_player_whole_stones, checked_source_balance,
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
            self.player_balance = gmath::norm_zero(sim_player_bal);
            self.player_net = gmath::norm_zero(sim_player_net);
            if !cause_key.is_empty() {
                set_counter(&mut self.moved, cause_key, sim_moved);
            }
        }
        Ok(total)
    }

    /// Atomically settles Stage-4 NPC living baskets into market pools and burns cultivation stones.
    ///
    /// Strictly atomic: stages all balance updates, pool credits, book counter deltas, and
    /// `on_settled` callback tuples into scratch buffers and commits ONLY after the entire batch
    /// validates cleanly. On any error (out-of-range person ID, non-finite purse, player
    /// `transfer`/`burn` error, non-player debit/credit precision loss above `2^53`, or counter
    /// overflow), returns `Err` with zero ledger mutations and zero `on_settled` invocations.
    pub fn try_settle_npc_baskets_and_stones_batch<F>(
        &mut self,
        pool_keys: &[MarketKey],
        count: usize,
        params_at: F,
        mut on_settled: impl FnMut(usize, f64, f64),
    ) -> SimResult<(f64, f64, Vec<f64>)>
    where
        F: FnMut(usize) -> (PersonId, usize, f64, f64, f64, f64),
    {
        let items: Vec<_> = (0..count).map(params_at).collect();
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

        // Stage every mutable ledger slot into scratch buffers; `self` stays untouched until commit.
        let mut sim_player_bal = self.player_balance;
        let mut sim_player_net = self.player_net;
        let mut player_touched = false;
        let mut sim_npcs: OrdMap<PersonId, f64> = OrdMap::new();
        let mut sim_pools: Vec<f64> = canon_keys
            .iter()
            .map(|k| self.pool_balances.get(*k).copied().unwrap_or(0.0))
            .collect();
        let mut pool_touched = vec![false; canon_keys.len()];
        let mut pending_pool_credits = vec![0.0_f64; canon_keys.len()];
        let mut pool_deltas = vec![0.0_f64; pool_keys.len()];
        let mut sim_moved_basket = self.moved.get("basket").copied().unwrap_or(0.0);
        let mut sim_burned_stones = self.burned.get("stones").copied().unwrap_or(0.0);
        let mut fast_baskets = 0.0_f64;
        let mut fast_stones = 0.0_f64;
        let mut moved_any = false;
        let mut burned_any = false;
        let mut total_baskets = 0.0_f64;
        let mut total_stones = 0.0_f64;
        let mut settled_callbacks: Vec<(usize, f64, f64)> = Vec::with_capacity(items.len());

        let flush_scratch = |sim_pools: &mut [f64],
                             pool_touched: &mut [bool],
                             pending: &mut [f64],
                             sim_moved: &mut f64,
                             fb: &mut f64,
                             moved_any: &mut bool,
                             sim_burned: &mut f64,
                             fs: &mut f64,
                             burned_any: &mut bool|
         -> SimResult<()> {
            for (canon_idx, d_slot) in pending.iter_mut().enumerate() {
                let d = *d_slot;
                if d > 0.0 {
                    let new_bal =
                        checked_non_player_credit(sim_pools[canon_idx], d, "basket pool settle")?;
                    sim_pools[canon_idx] = new_bal;
                    pool_touched[canon_idx] = true;
                    *d_slot = 0.0;
                }
            }
            if *fb > 0.0 {
                *sim_moved = checked_non_player_credit(*sim_moved, *fb, "basket moved")?;
                *moved_any = true;
                *fb = 0.0;
            }
            if *fs > 0.0 {
                *sim_burned = checked_non_player_credit(*sim_burned, *fs, "stones burned")?;
                *burned_any = true;
                *fs = 0.0;
            }
            Ok(())
        };

        for (i, &(pid, ms_idx, raw_cost, raw_floor, raw_s_spend, raw_cap_lt)) in
            items.iter().enumerate()
        {
            if pid.get() > MAX_TABLE_ID {
                return Err(SimError::Invariant {
                    reason: format!("settle batch person id '{pid}' exceeds {MAX_TABLE_ID}"),
                });
            }
            let purse_check = if self.player_id == Some(pid) {
                sim_player_bal
            } else {
                sim_npcs
                    .get(&pid)
                    .copied()
                    .unwrap_or_else(|| self.npc_slot(pid))
            };
            if !purse_check.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "non-finite purse for '{pid}' in try_settle_npc_baskets_and_stones_batch: {purse_check}"
                    ),
                });
            }
            let Some(pool_key) = pool_keys.get(ms_idx) else {
                settled_callbacks.push((i, 0.0, 0.0));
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
                flush_scratch(
                    &mut sim_pools,
                    &mut pool_touched,
                    &mut pending_pool_credits,
                    &mut sim_moved_basket,
                    &mut fast_baskets,
                    &mut moved_any,
                    &mut sim_burned_stones,
                    &mut fast_stones,
                    &mut burned_any,
                )?;
                let purse = sim_player_bal;
                if !purse.is_finite() {
                    return Err(SimError::Invariant {
                        reason: format!(
                            "non-finite player purse in try_settle_npc_baskets_and_stones_batch: {purse}"
                        ),
                    });
                }
                let excess = (purse - res_floor).max(0.0);
                let spend = cost.min(excess);
                let paid = spend.min(purse);
                let mut moved = 0.0;
                if paid > 0.0 && !pool_key.0.is_empty() {
                    let whole = checked_player_whole_stones(paid, "transfer")?;
                    if whole > 0.0 {
                        let avail = checked_source_balance(sim_player_bal, "transfer")?;
                        if avail < whole {
                            return Err(SimError::Invariant {
                                reason: format!(
                                    "insufficient funds for cause 'basket': have {avail}, need {whole}"
                                ),
                            });
                        }
                        let next_player = checked_bounded_f64_sub(
                            avail,
                            whole,
                            MAX_EXACT_WHOLE_STONES_F64,
                            "transfer player source",
                        )?
                        .max(0.0);
                        let next_pool = checked_non_player_credit(
                            sim_pools[canon_idx],
                            whole,
                            "transfer destination",
                        )?;
                        let next_pnet = checked_bounded_f64_sub(
                            sim_player_net,
                            whole,
                            MAX_EXACT_WHOLE_STONES_F64,
                            "transfer player_net",
                        )?;
                        let next_moved =
                            checked_non_player_credit(sim_moved_basket, whole, "transfer moved")?;
                        sim_player_bal = next_player;
                        sim_pools[canon_idx] = next_pool;
                        pool_touched[canon_idx] = true;
                        sim_player_net = next_pnet;
                        player_touched = true;
                        sim_moved_basket = next_moved;
                        moved_any = true;
                        if let Some(slot) = pool_deltas.get_mut(ms_idx) {
                            *slot += whole;
                        }
                        moved = whole;
                        total_baskets += whole;
                    }
                }
                let rem = sim_player_bal;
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
                let mut burned = 0.0;
                if burned_want > 0.0 && burned_want.is_finite() {
                    let whole = checked_player_whole_stones(burned_want, "burn")?;
                    if whole > 0.0 {
                        let avail = checked_source_balance(sim_player_bal, "burn")?;
                        if avail < whole {
                            return Err(SimError::Invariant {
                                reason: format!(
                                    "insufficient funds to burn for cause 'stones': have {avail}, need {whole}"
                                ),
                            });
                        }
                        let next_player = checked_bounded_f64_sub(
                            avail,
                            whole,
                            MAX_EXACT_WHOLE_STONES_F64,
                            "burn player source",
                        )?
                        .max(0.0);
                        let next_burned =
                            checked_non_player_credit(sim_burned_stones, whole, "burn burned")?;
                        let next_pnet = checked_bounded_f64_sub(
                            sim_player_net,
                            whole,
                            MAX_EXACT_WHOLE_STONES_F64,
                            "burn player_net",
                        )?;
                        sim_player_bal = next_player;
                        sim_burned_stones = next_burned;
                        sim_player_net = next_pnet;
                        player_touched = true;
                        burned_any = true;
                        burned = whole;
                        total_stones += whole;
                    }
                }
                settled_callbacks.push((i, moved, burned));
                continue;
            }

            let purse = sim_npcs
                .get(&pid)
                .copied()
                .unwrap_or_else(|| self.npc_slot(pid));
            if !purse.is_finite() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "non-finite npc purse for '{pid}' in try_settle_npc_baskets_and_stones_batch: {purse}"
                    ),
                });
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
                let cur_pool = sim_pools[canon_idx];
                let cur_pending = pending_pool_credits[canon_idx];
                let next_rem = checked_non_player_debit(purse, want_paid, "basket npc debit")?;
                let next_pending =
                    checked_non_player_credit(cur_pending, want_paid, "basket pool credit")?;
                let _ = checked_non_player_credit(cur_pool, next_pending, "basket pool balance")?;
                let next_fast =
                    checked_non_player_credit(fast_baskets, want_paid, "basket fast_baskets")?;
                let _ = checked_non_player_credit(sim_moved_basket, next_fast, "basket moved")?;
                paid = want_paid;
                rem = next_rem;
                pending_pool_credits[canon_idx] = next_pending;
                if let Some(slot) = pool_deltas.get_mut(ms_idx) {
                    *slot += paid;
                }
                fast_baskets = next_fast;
                total_baskets += paid;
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
                let next_rem = checked_non_player_debit(rem, burned_want, "stones npc debit")?;
                let next_fast =
                    checked_non_player_credit(fast_stones, burned_want, "stones fast_stones")?;
                let _ = checked_non_player_credit(sim_burned_stones, next_fast, "stones burned")?;
                rem = next_rem;
                fast_stones = next_fast;
                total_stones += burned_want;
                burned_want
            } else {
                0.0
            };
            if paid > 0.0 || burned > 0.0 {
                sim_npcs.insert(pid, rem);
            }
            settled_callbacks.push((i, paid, burned));
        }

        flush_scratch(
            &mut sim_pools,
            &mut pool_touched,
            &mut pending_pool_credits,
            &mut sim_moved_basket,
            &mut fast_baskets,
            &mut moved_any,
            &mut sim_burned_stones,
            &mut fast_stones,
            &mut burned_any,
        )?;

        // Commit all validated mutations atomically in one infallible pass.
        for (&pid, &bal) in sim_npcs.iter() {
            self.set_npc_slot(pid, bal);
        }
        for (canon_idx, &touched) in pool_touched.iter().enumerate() {
            if touched {
                self.pool_balances.insert(
                    canon_keys[canon_idx].clone(),
                    gmath::norm_zero(sim_pools[canon_idx]),
                );
            }
        }
        if player_touched {
            self.player_balance = gmath::norm_zero(sim_player_bal);
            self.player_net = gmath::norm_zero(sim_player_net);
        }
        if moved_any {
            set_counter(&mut self.moved, "basket", sim_moved_basket);
        }
        if burned_any {
            set_counter(&mut self.burned, "stones", sim_burned_stones);
        }
        for (i, paid, burned) in settled_callbacks {
            on_settled(i, paid, burned);
        }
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
            self.player_balance = gmath::norm_zero(sim_player_bal);
            self.player_net = gmath::norm_zero(sim_player_net);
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
            self.player_balance = gmath::norm_zero(sim_player_bal);
            self.player_net = gmath::norm_zero(sim_player_net);
            set_counter(&mut self.burned, cause.as_key(), sim_burned);
        }
        Ok(total)
    }
}
