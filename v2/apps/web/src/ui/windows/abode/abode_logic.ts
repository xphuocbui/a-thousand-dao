/**
 * Pure zero-JSX Cave Abode & Rental ownership logic (`RC608-P1-23`, `RC8B-P1-06`, `RC8B-P1-07`, `IC-W14-M3-04`).
 */

import type { AbodeDetailView, AbodeWorkDto } from "@ttd/bridge-types";

/** Pure abode ownership/action capability evaluator (`RC8B-P1-06`, `IC-W14-M3-04`). */
export function evaluateAbodeActionFlags(
  data: Pick<AbodeDetailView, "has_abode" | "is_rented" | "can_leave_abode">,
): {
  readonly isRented: boolean;
  readonly hasCaveAbode: boolean;
  readonly canRaiseGrade: boolean;
  readonly showClaimAndRent: boolean;
  readonly showClaimAbode: boolean;
  readonly showLeaveAbode: boolean;
} {
  const isRented = data.is_rented === true;
  const hasCaveAbode = data.has_abode && !isRented;
  return {
    isRented,
    hasCaveAbode,
    canRaiseGrade: hasCaveAbode,
    showClaimAndRent: !data.has_abode,
    showClaimAbode: !hasCaveAbode,
    showLeaveAbode: data.can_leave_abode === true && hasCaveAbode,
  };
}

/** Alias exported for Wave 14 `RC8B-P1-06` callers & regression tests. */
export const computeAbodeHeaderActions = evaluateAbodeActionFlags;

/**
 * Formats pre-scaled `AbodeWorkDto.cost_lt` and progress percentage without double-multiplying
 * by `data.price_mult` (`RC8B-P1-07`, `IC-W14-M3-04`).
 */
export function computeAbodeWorkDisplay(
  work: Pick<AbodeWorkDto, "cost_lt" | "saved_lt">,
  priceMult: number,
): {
  readonly costLt: number;
  readonly pct: number;
  readonly badgePriceMult: number;
} {
  const costLt = Number.isFinite(work.cost_lt) ? Math.max(0, Math.round(work.cost_lt)) : 0;
  const savedLt = Number.isFinite(work.saved_lt) ? Math.max(0, work.saved_lt) : 0;
  const pct = costLt > 0 ? Math.min(100, Math.round((savedLt / costLt) * 100)) : 100;
  const badgePriceMult = Number.isFinite(priceMult) && priceMult > 0 ? priceMult : 1;
  return { costLt, pct, badgePriceMult };
}
