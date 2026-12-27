//! Checked finite `f64` arithmetic and whole-stone ceiling helpers for [`super::MoneyLedger`].

use sim_core::{OrdMap, SimError, SimResult, gmath};

/// Largest whole-stone count represented exactly in IEEE-754 `f64` (`2^53`).
pub(super) const MAX_EXACT_WHOLE_STONES: i64 = 1_i64 << 53;

/// `f64` representation of [`MAX_EXACT_WHOLE_STONES`].
pub(super) const MAX_EXACT_WHOLE_STONES_F64: f64 = MAX_EXACT_WHOLE_STONES as f64;

/// Sub-picostone IEEE-754 rounding dust threshold below which absorption on moderate balances
/// (`< EXACT_FRAC_CEILING`) is tolerated without violating Formula H (`1e-5`).
const SUB_ULP_DUST: f64 = 1e-12;

/// Magnitude at which `4 * f64::EPSILON * x` reaches `~1e-7`; at or above this scale, any
/// non-zero fractional absorption is rejected regardless of delta size (e.g. `2^53 + 1e-10`).
const EXACT_FRAC_CEILING: f64 = (1_i64 << 35) as f64;

/// Ensures a source balance read from the ledger is finite before debiting.
pub(super) fn checked_source_balance(available: f64, label: &str) -> SimResult<f64> {
    if !available.is_finite() {
        return Err(SimError::Invariant {
            reason: format!("non-finite source balance in {label}: {available}"),
        });
    }
    Ok(available)
}

/// Adds two finite `f64` values, failing closed on non-finite inputs or IEEE-754 overflow
/// (including `f64::MAX + positive` and `positive + f64::MAX` symmetrically).
pub(super) fn checked_f64_add(lhs: f64, rhs: f64, label: &str) -> SimResult<f64> {
    if !lhs.is_finite() || !rhs.is_finite() {
        return Err(SimError::Invariant {
            reason: format!("non-finite ledger arithmetic in {label}: {lhs} + {rhs}"),
        });
    }
    let (hi, lo) = if lhs.abs() >= rhs.abs() {
        (lhs, rhs)
    } else {
        (rhs, lhs)
    };
    if (lo > 0.0 && f64::MAX - hi < lo) || (lo < 0.0 && -f64::MAX - hi > lo) {
        return Err(SimError::Invariant {
            reason: format!("f64 overflow in {label}: {lhs} + {rhs}"),
        });
    }
    let sum = lhs + rhs;
    if !sum.is_finite() {
        return Err(SimError::Invariant {
            reason: format!("f64 overflow in {label}: {lhs} + {rhs}"),
        });
    }
    Ok(sum)
}

/// Adds two finite `f64` values while requiring operands, sum, and delta round-trip to stay
/// inside the exact whole-stone range `[-limit, +limit]` (rejecting e.g. `2^53 + 1.0`).
pub(super) fn checked_bounded_f64_add(
    lhs: f64,
    rhs: f64,
    limit: f64,
    label: &str,
) -> SimResult<f64> {
    if !lhs.is_finite() || !rhs.is_finite() {
        return Err(SimError::Invariant {
            reason: format!("non-finite ledger arithmetic in {label}: {lhs} + {rhs}"),
        });
    }
    if lhs.abs() > limit || rhs.abs() > limit {
        return Err(SimError::Invariant {
            reason: format!(
                "{label} operand exceeds exact whole-stone ceiling {limit}: {lhs} + {rhs}"
            ),
        });
    }
    if (lhs > 0.0 && rhs > 0.0) || (lhs < 0.0 && rhs < 0.0) {
        let (hi, lo) = if lhs.abs() >= rhs.abs() {
            (lhs.abs(), rhs.abs())
        } else {
            (rhs.abs(), lhs.abs())
        };
        if limit - hi < lo {
            return Err(SimError::Invariant {
                reason: format!("{label} exceeds exact whole-stone ceiling {limit}: {lhs} + {rhs}"),
            });
        }
    }
    let sum = lhs + rhs;
    if !sum.is_finite() || sum.abs() > limit {
        return Err(SimError::Invariant {
            reason: format!("{label} exceeds exact whole-stone ceiling {limit}: {lhs} + {rhs}"),
        });
    }
    let roundtrip_err = ((sum - lhs) - rhs).abs();
    let both_whole = lhs == lhs.trunc() && rhs == rhs.trunc();
    let tol = (4.0 * f64::EPSILON * sum.abs().max(1.0)).min(1e-7);
    let absorbed = (rhs != 0.0
        && sum == lhs
        && (rhs.abs() >= SUB_ULP_DUST || lhs.abs() >= EXACT_FRAC_CEILING))
        || (lhs != 0.0
            && sum == rhs
            && (lhs.abs() >= SUB_ULP_DUST || rhs.abs() >= EXACT_FRAC_CEILING));
    if (both_whole && (sum - lhs) != rhs) || (!both_whole && (absorbed || roundtrip_err > tol)) {
        return Err(SimError::Invariant {
            reason: format!("{label} lost whole-stone exactness: {lhs} + {rhs} -> {sum}"),
        });
    }
    Ok(sum)
}

/// Verifies that a finite scalar stays within `[-2^53, +2^53]`.
pub(super) fn checked_exact_ceiling(label: &str, value: f64) -> SimResult<()> {
    if !value.is_finite() || value.abs() > MAX_EXACT_WHOLE_STONES_F64 {
        return Err(SimError::Invariant {
            reason: format!(
                "{label} exceeds exact whole-stone ceiling {MAX_EXACT_WHOLE_STONES_F64}: {value}"
            ),
        });
    }
    Ok(())
}

/// Debits `actual` from a non-player source `available`, failing closed if floating-point
/// absorption drops more than `1e-6` or absorbs 100% of a positive debit above `2^53`.
pub(super) fn checked_non_player_debit(available: f64, actual: f64, label: &str) -> SimResult<f64> {
    if !available.is_finite() || !actual.is_finite() || actual < 0.0 {
        return Err(SimError::Invariant {
            reason: format!("invalid non-player debit in {label}: {available} - {actual}"),
        });
    }
    if actual == 0.0 {
        return Ok(available.max(0.0));
    }
    let next = (available - actual).max(0.0);
    let deducted = available - next;
    let absorbed = next == available && (actual >= SUB_ULP_DUST || available >= EXACT_FRAC_CEILING);
    if absorbed || (deducted - actual).abs() > 1e-6 {
        return Err(SimError::Invariant {
            reason: format!(
                "{label} non-player source debit lost precision: {available} - {actual} -> {next}"
            ),
        });
    }
    Ok(next)
}

/// Credits `delta` onto a non-player balance or book counter `cur`, failing closed on non-finite
/// operands, overflow, or IEEE-754 precision absorption (`delta > 0.0` lost or distorted `> 1e-6`).
pub(super) fn checked_non_player_credit(cur: f64, delta: f64, label: &str) -> SimResult<f64> {
    if !cur.is_finite() || !delta.is_finite() || delta < 0.0 {
        return Err(SimError::Invariant {
            reason: format!("invalid non-player credit in {label}: {cur} + {delta}"),
        });
    }
    if delta == 0.0 {
        return Ok(cur);
    }
    let next = checked_f64_add(cur, delta, label)?;
    let absorbed = next == cur && (delta >= SUB_ULP_DUST || cur.abs() >= EXACT_FRAC_CEILING);
    if absorbed || ((next - cur) - delta).abs() > 1e-6 {
        return Err(SimError::Invariant {
            reason: format!("{label} non-player credit lost precision: {cur} + {delta} -> {next}"),
        });
    }
    Ok(next)
}

/// Rejects an empty `mint`/`burn` cause key so Formula H books can never drop or record `""`.
pub(super) fn checked_book_cause(cause_key: &str, label: &str) -> SimResult<()> {
    if cause_key.is_empty() {
        return Err(SimError::Invariant {
            reason: format!("empty cause key in {label}"),
        });
    }
    Ok(())
}

/// Credits a fractional remainder `frac` onto `cur` while verifying round-trip exactness
/// within `1e-9` and rejecting complete absorption above `2^35` or `>= 1e-12`.
pub(super) fn checked_fractional_credit(cur: f64, frac: f64, label: &str) -> SimResult<f64> {
    let next = checked_f64_add(cur, frac, label)?;
    let absorbed =
        frac > 0.0 && next == cur && (frac >= SUB_ULP_DUST || cur.abs() >= EXACT_FRAC_CEILING);
    if frac > 0.0 && (absorbed || ((next - cur) - frac).abs() > 1e-9) {
        return Err(SimError::Invariant {
            reason: format!("{label} lost fractional credit precision: {cur} + {frac} -> {next}"),
        });
    }
    Ok(next)
}

/// Subtracts `rhs` from `lhs` with the same exactness ceiling as [`checked_bounded_f64_add`].
pub(super) fn checked_bounded_f64_sub(
    lhs: f64,
    rhs: f64,
    limit: f64,
    label: &str,
) -> SimResult<f64> {
    checked_bounded_f64_add(lhs, -rhs, limit, label)
}

/// Shorthand for [`checked_bounded_f64_add`] bounded by [`MAX_EXACT_WHOLE_STONES_F64`].
pub(super) fn checked_player_add(lhs: f64, rhs: f64, label: &str) -> SimResult<f64> {
    checked_bounded_f64_add(lhs, rhs, MAX_EXACT_WHOLE_STONES_F64, label)
}

/// Shorthand for [`checked_bounded_f64_sub`] bounded by [`MAX_EXACT_WHOLE_STONES_F64`].
pub(super) fn checked_player_sub(lhs: f64, rhs: f64, label: &str) -> SimResult<f64> {
    checked_bounded_f64_sub(lhs, rhs, MAX_EXACT_WHOLE_STONES_F64, label)
}

/// Computes the next finite value of a season book counter without mutating `map`.
pub(super) fn checked_counter_add(
    map: &OrdMap<String, f64>,
    key: &str,
    delta: f64,
    label: &str,
) -> SimResult<f64> {
    let cur = map.get(key).copied().unwrap_or(0.0);
    checked_non_player_credit(cur, delta, label)
}

/// Floors a non-negative player operation amount to whole stones and enforces `<= 2^53`.
pub(super) fn checked_player_whole_stones(raw_amount: f64, label: &str) -> SimResult<f64> {
    if !raw_amount.is_finite() || raw_amount < 0.0 {
        return Err(SimError::Invariant {
            reason: format!("invalid {label} amount {raw_amount}"),
        });
    }
    let floored = raw_amount.floor();
    if floored > MAX_EXACT_WHOLE_STONES_F64 {
        return Err(SimError::Invariant {
            reason: format!(
                "{label} whole-stone amount {floored} exceeds exact f64 ceiling {MAX_EXACT_WHOLE_STONES}"
            ),
        });
    }
    Ok(gmath::to_int(floored) as f64)
}

/// Validates a non-negative escrow whole-stone amount against `<= 2^53`.
pub(super) fn checked_escrow_whole_stones(whole_stones: i64, label: &str) -> SimResult<f64> {
    if whole_stones < 0 {
        return Err(SimError::Invariant {
            reason: format!("negative {label} {whole_stones}"),
        });
    }
    if whole_stones > MAX_EXACT_WHOLE_STONES {
        return Err(SimError::Invariant {
            reason: format!(
                "{label} {whole_stones} exceeds exact f64 ceiling {MAX_EXACT_WHOLE_STONES}"
            ),
        });
    }
    Ok(whole_stones as f64)
}
