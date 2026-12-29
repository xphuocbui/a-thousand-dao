//! Listing-fee escrow: whole stones held beside `M` until a lot settles.

use sim_core::{IdKey, MAX_TABLE_ID, PersonId, SectId, SimError, SimResult, gmath};

use super::checked_math::{
    MAX_EXACT_WHOLE_STONES, MAX_EXACT_WHOLE_STONES_F64, checked_bounded_f64_add,
    checked_bounded_f64_sub, checked_escrow_whole_stones, checked_exact_ceiling,
    checked_non_player_credit, checked_source_balance,
};
use super::{EscrowHold, FeeLotKey, Holder, MarketKey, MoneyLedger};

/// Payer token for the active player. Their holds are outside `M`, like their purse.
pub(super) const PLAYER_TOKEN: &str = "player";

/// Rejects an empty `FeeLotKey("")`.
fn check_lot_key(lot: &FeeLotKey) -> SimResult<()> {
    if lot.0.is_empty() {
        return Err(SimError::Invariant {
            reason: "escrow lot key must not be empty".to_owned(),
        });
    }
    Ok(())
}

impl MoneyLedger {
    /// Places a whole-stone listing fee into escrow beside `M` for `lot`.
    pub fn hold_fee(&mut self, lot: FeeLotKey, payer: &Holder, whole_stones: i64) -> SimResult<()> {
        check_lot_key(&lot)?;
        self.check_attached_holder(payer)?;
        let amt = checked_escrow_whole_stones(whole_stones, "listing fee hold")?;
        if self.escrow_held.get(&lot).is_some() {
            return Err(SimError::Invariant {
                reason: format!("escrow lot '{}' already held", lot.0),
            });
        }
        let payer_key = if self.is_player_holder(payer) {
            PLAYER_TOKEN.to_owned()
        } else {
            holder_token(payer)
        };
        let avail = checked_source_balance(self.balance(payer), "hold_fee")?;
        if avail < amt {
            return Err(SimError::Invariant {
                reason: format!(
                    "insufficient funds for escrow hold on '{}': {avail} < {amt}",
                    lot.0
                ),
            });
        }
        let next_bal = if self.is_player_holder(payer) {
            checked_bounded_f64_sub(
                avail,
                amt,
                MAX_EXACT_WHOLE_STONES_F64,
                "hold_fee player source",
            )?
            .max(0.0)
        } else {
            let next = (avail - amt).max(0.0);
            if amt > 0.0 && (avail - next) != amt {
                return Err(SimError::Invariant {
                    reason: format!(
                        "hold_fee non-player source debit lost whole-stone exactness: {avail} - {amt} -> {next}"
                    ),
                });
            }
            next
        };
        let next_deposited = checked_bounded_f64_add(
            self.escrow_deposited,
            amt,
            MAX_EXACT_WHOLE_STONES_F64,
            "escrow_deposited",
        )?;
        self.set_balance(payer, next_bal);
        self.escrow_deposited = gmath::norm_zero(next_deposited);
        self.escrow_held.insert(
            lot,
            EscrowHold {
                payer: payer_key,
                whole_stones,
            },
        );
        Ok(())
    }

    /// Seeds a pre-existing listing-fee escrow hold during legacy save import without
    /// double-debiting `payer` (whose balance was already deducted before save).
    pub fn seed_escrow_hold(
        &mut self,
        lot: FeeLotKey,
        payer: &Holder,
        whole_stones: i64,
    ) -> SimResult<()> {
        check_lot_key(&lot)?;
        self.check_attached_holder(payer)?;
        let amt = checked_escrow_whole_stones(whole_stones, "seeded listing fee hold")?;
        if self.escrow_held.get(&lot).is_some() {
            return Err(SimError::Invariant {
                reason: format!("escrow lot '{}' already held", lot.0),
            });
        }
        let payer_key = if self.is_player_holder(payer) {
            PLAYER_TOKEN.to_owned()
        } else {
            holder_token(payer)
        };
        let next_deposited = checked_bounded_f64_add(
            self.escrow_deposited,
            amt,
            MAX_EXACT_WHOLE_STONES_F64,
            "escrow_deposited",
        )?;
        self.escrow_deposited = gmath::norm_zero(next_deposited);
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
        let (payer, next_released, next_bal) = {
            let hold = self
                .escrow_held
                .get(lot)
                .ok_or_else(|| SimError::NotFound {
                    kind: "escrow_lot",
                    id: lot.0.clone(),
                })?;
            let amt = checked_escrow_whole_stones(
                hold.whole_stones,
                &format!("escrow hold on '{}'", lot.0),
            )?;
            let payer = parse_holder_token(&hold.payer)?;
            self.check_attached_holder(&payer)?;
            let next_released = checked_bounded_f64_add(
                self.escrow_released,
                amt,
                MAX_EXACT_WHOLE_STONES_F64,
                "escrow_released",
            )?;
            let cur_bal = self.balance(&payer);
            let next_bal = if self.is_player_holder(&payer) {
                checked_bounded_f64_add(
                    cur_bal,
                    amt,
                    MAX_EXACT_WHOLE_STONES_F64,
                    "release_fee player balance",
                )?
            } else {
                let nb = checked_non_player_credit(cur_bal, amt, "release_fee balance")?;
                checked_exact_ceiling("release_fee balance", nb)?;
                nb
            };
            (payer, next_released, next_bal)
        };
        let hold = self
            .escrow_held
            .shift_remove(lot)
            .ok_or_else(|| SimError::NotFound {
                kind: "escrow_lot",
                id: lot.0.clone(),
            })?;
        self.escrow_released = gmath::norm_zero(next_released);
        self.set_balance(&payer, next_bal);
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

    /// Returns `true` when any active escrow lot is held under `payer_token`.
    #[must_use]
    pub fn has_escrow_for_payer(&self, payer_token: &str) -> bool {
        self.escrow_held.values().any(|h| h.payer == payer_token)
    }

    /// Iterates payer tokens across all active escrow holds in insertion order.
    pub(crate) fn escrow_payers(&self) -> impl Iterator<Item = &str> + '_ {
        self.escrow_held.values().map(|h| h.payer.as_str())
    }

    #[cfg(test)]
    pub(crate) fn insert_raw_escrow_for_test(&mut self, lot: FeeLotKey, hold: EscrowHold) {
        self.escrow_deposited += hold.whole_stones as f64;
        self.escrow_held.insert(lot, hold);
    }

    /// Verifies listing-fee escrow invariant: `Σ held == Σ deposited - Σ released`,
    /// rejects negative holds, and rejects anything [`Self::check_finite`] rejects.
    pub fn check_escrow_invariant(&self) -> SimResult<()> {
        let mut held_sum: i128 = 0;
        for (lot, hold) in self.escrow_held.iter() {
            check_lot_key(lot)?;
            checked_escrow_whole_stones(hold.whole_stones, &format!("escrow hold on '{}'", lot.0))?;
            parse_holder_token(&hold.payer)?;
            held_sum = held_sum
                .checked_add(i128::from(hold.whole_stones))
                .ok_or_else(|| SimError::Invariant {
                    reason: "escrow held sum overflow".to_owned(),
                })?;
        }
        self.check_finite()?;
        if held_sum > i128::from(MAX_EXACT_WHOLE_STONES) {
            return Err(SimError::Invariant {
                reason: format!(
                    "escrow held sum {held_sum} exceeds exact whole-stone ceiling {MAX_EXACT_WHOLE_STONES}"
                ),
            });
        }
        for (label, v) in [
            ("escrow_deposited", self.escrow_deposited),
            ("escrow_released", self.escrow_released),
        ] {
            if v < 0.0 || v > MAX_EXACT_WHOLE_STONES_F64 || v != v.trunc() {
                return Err(SimError::Invariant {
                    reason: format!(
                        "{label} must be a whole integer in 0..={MAX_EXACT_WHOLE_STONES}, got {v}"
                    ),
                });
            }
        }
        let expected = (self.escrow_deposited as i128) - (self.escrow_released as i128);
        if held_sum != expected {
            return Err(SimError::Invariant {
                reason: format!(
                    "escrow invariant violated: held={held_sum}, deposited-released={expected}"
                ),
            });
        }
        Ok(())
    }

    /// Held fees that belong to world supply `M`: everyone's except the active player's.
    pub(super) fn world_held_fees(&self) -> impl Iterator<Item = f64> + '_ {
        let player_key = self.player_id.map(|pid| pid.to_string());
        self.escrow_held
            .values()
            .filter(move |h| h.payer != PLAYER_TOKEN && Some(&h.payer) != player_key.as_ref())
            .map(|h| h.whole_stones as f64)
    }

    /// Renames escrow payer `from` to `to`, returning the total stones held under it.
    pub(super) fn relabel_escrow_payer(&mut self, from: &str, to: &str) -> f64 {
        let mut total = 0.0;
        for (_, hold) in self.escrow_held.iter_mut() {
            if hold.payer == from {
                to.clone_into(&mut hold.payer);
                total += hold.whole_stones as f64;
            }
        }
        total
    }
}

fn holder_token(holder: &Holder) -> String {
    match holder {
        Holder::Player => PLAYER_TOKEN.to_owned(),
        Holder::Npc(id) => id.to_string(),
        Holder::Sect(id) => id.to_string(),
        Holder::Pool(k) => format!("pool:{}", k.0),
        Holder::Stash(k) => format!("stash:{}", k.0),
    }
}

fn parse_holder_token(tok: &str) -> SimResult<Holder> {
    if tok == PLAYER_TOKEN {
        return Ok(Holder::Player);
    }
    if let Some(rest) = tok.strip_prefix("pool:") {
        if rest.is_empty() {
            return Err(SimError::Invariant {
                reason: "escrow holder token 'pool:' has empty market key".to_owned(),
            });
        }
        return Ok(Holder::Pool(MarketKey(rest.to_owned())));
    }
    if let Some(rest) = tok.strip_prefix("stash:") {
        if rest.is_empty() {
            return Err(SimError::Invariant {
                reason: "escrow holder token 'stash:' has empty market key".to_owned(),
            });
        }
        return Ok(Holder::Stash(MarketKey(rest.to_owned())));
    }
    if tok.starts_with('p') {
        let id: PersonId = tok.parse()?;
        if id.get() > MAX_TABLE_ID {
            return Err(SimError::Invariant {
                reason: format!("escrow holder person id '{tok}' exceeds {MAX_TABLE_ID}"),
            });
        }
        return Ok(Holder::Npc(id));
    }
    if tok.starts_with('s') {
        let id: SectId = tok.parse()?;
        if id.get() > MAX_TABLE_ID {
            return Err(SimError::Invariant {
                reason: format!("escrow holder sect id '{tok}' exceeds {MAX_TABLE_ID}"),
            });
        }
        return Ok(Holder::Sect(id));
    }
    Err(SimError::Invariant {
        reason: format!("unknown escrow holder token '{tok}'"),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn escrow_invariant_rejects_negative_hold() {
        let mut l = MoneyLedger::new();
        l.escrow_deposited = -5.0;
        l.escrow_held.insert(
            FeeLotKey("c1:lot_1".to_owned()),
            EscrowHold {
                payer: "player".to_owned(),
                whole_stones: -5,
            },
        );
        let err = l.check_escrow_invariant().expect_err("negative hold");
        assert!(err.to_string().contains("negative escrow hold"), "{err}");
    }

    #[test]
    fn escrow_invariant_rejects_negative_cumulative_totals() {
        let mut l = MoneyLedger::new();
        l.escrow_deposited = -1.0;
        let err = l.check_escrow_invariant().expect_err("negative deposited");
        assert!(
            err.to_string().contains("negative escrow cumulative total"),
            "{err}"
        );
        let mut l2 = MoneyLedger::new();
        l2.escrow_released = -1.0;
        let err2 = l2.check_escrow_invariant().expect_err("negative released");
        assert!(
            err2.to_string()
                .contains("negative escrow cumulative total"),
            "{err2}"
        );
    }

    #[test]
    fn parse_holder_token_rejects_oversized_ids() {
        let p_big = format!("p{}", u64::from(MAX_TABLE_ID) + 1);
        let s_big = format!("s{}", u64::from(MAX_TABLE_ID) + 1);
        assert!(parse_holder_token(&p_big).is_err());
        assert!(parse_holder_token(&s_big).is_err());
        assert!(parse_holder_token("p4000000000").is_err());
        assert!(parse_holder_token("s4000000000").is_err());
        assert!(parse_holder_token("pool:").is_err());
        assert!(parse_holder_token("stash:").is_err());
    }

    #[test]
    fn release_fee_rejects_overflow_before_removing_lot() {
        let mut l = MoneyLedger::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        l.seed_balance(&Holder::Npc(p1), f64::MAX);
        let lot = FeeLotKey("c1:overflow".to_owned());
        l.escrow_held.insert(
            lot.clone(),
            EscrowHold {
                payer: "p1".to_owned(),
                whole_stones: i64::MAX,
            },
        );
        l.escrow_released = f64::MAX;
        assert!(l.release_fee(&lot).is_err());
        assert!(l.escrow_held.contains_key(&lot));
    }

    #[test]
    fn detached_player_mutations_and_nan_reserve_floors_fail_closed() {
        let mut l = MoneyLedger::new();
        let p1 = PersonId::from_u32(1).expect("p1");
        l.seed_balance(&Holder::Npc(p1), 50.0);
        assert!(
            l.transfer(
                &Holder::Npc(p1),
                &Holder::Player,
                10.0,
                &super::super::MoneyCause::Moved("x".to_owned()),
            )
            .is_err()
        );
        assert!(
            l.mint(&Holder::Player, 10.0, &super::super::MoneyCause::Mine)
                .is_err()
        );
        assert!(
            l.burn(&Holder::Player, 10.0, &super::super::MoneyCause::Stones)
                .is_err()
        );
        assert!(
            l.hold_fee(FeeLotKey("c1:1".to_owned()), &Holder::Player, 1)
                .is_err()
        );
        let moved = l
            .transfer_above_floor(
                &Holder::Npc(p1),
                &Holder::Npc(PersonId::from_u32(2).expect("p2")),
                25.0,
                f64::NAN,
                &super::super::MoneyCause::Moved("x".to_owned()),
            )
            .expect("nan floor returns 0");
        assert_eq!(moved, 0.0);
        assert_eq!(l.balance(&Holder::Npc(p1)), 50.0);
        l.set_pool_reserve_floor(MarketKey("s1".to_owned()), f64::NAN);
        assert!(l.check_finite().is_err());
    }
}
