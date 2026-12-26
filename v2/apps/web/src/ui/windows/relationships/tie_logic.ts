/**
 * Pure relationship tie predicates and favour formatting helpers extracted from
 * `TieCard.tsx` for zero-DOM unit verification (`RC608-P1-38`, `RC608-P2-33`).
 */

import type { TieRowDto } from "@ttd/bridge-types";

export type ExtendedTieRowDto = Omit<TieRowDto, "has_conflicting_pin"> & {
  readonly has_conflicting_pin?: boolean;
  readonly role?: string;
};

/**
 * Evaluates whether a tie row permits `adopt_disciple` (`RC15-8C-P2-01`, `IC-W15-M4-06`):
 * matches Rust `sects.rs:423-482`: `isSelfSubject`, alive, non-disciple, non-sworn/family/dao_lu/master,
 * no feud, colocated/co-residing, younger than subject (`target_age < subjectAge`),
 * same or unaffiliated sect (`target_sect_id === null || target_sect_id === subjectSectId`),
 * and `!has_conflicting_pin`. (No bogus realm comparison!)
 */
export function canAdoptTieDisciple(
  tie: ExtendedTieRowDto,
  isSelfSubject: boolean,
  _subjectRealmIndex: number | null = null,
  subjectAge: number | null = null,
  subjectSectId: string | null = null,
): boolean {
  if (!isSelfSubject || !tie.alive || tie.feud_score > 0 || tie.is_disciple) return false;
  if (!tie.co_residing) return false;
  if (tie.has_conflicting_pin === true) return false;
  if (tie.target_age === null || subjectAge === null || !(tie.target_age < subjectAge)) {
    return false;
  }
  const targetSect = (tie.target_sect_id ?? "").trim();
  const subjSect = (subjectSectId ?? "").trim();
  if (targetSect.length > 0 && targetSect !== subjSect) {
    return false;
  }
  const catLow = tie.category.toLowerCase();
  const lblLow = tie.label.toLowerCase();
  const roleLow = (tie.role ?? "").toLowerCase();
  if (
    roleLow === "disciple" ||
    catLow === "master" ||
    catLow.includes("disciple") ||
    catLow.includes("sworn") ||
    catLow.includes("ket_nghia") ||
    catLow.includes("dao_lu") ||
    catLow.includes("family") ||
    lblLow.includes("su_do") ||
    lblLow.includes("master") ||
    lblLow.includes("disciple") ||
    lblLow.includes("do_nhi") ||
    lblLow.includes("sworn") ||
    lblLow.includes("ket_nghia") ||
    lblLow.includes("dao_lu") ||
    lblLow.includes("spouse") ||
    lblLow.includes("parent") ||
    lblLow.includes("kin")
  ) {
    return false;
  }
  return true;
}

/** Clamps dimensionless favour (`debt_strength`, 0..=100) cleanly without currency units. */
export function clampTieFavour(debtStrength: number): number {
  if (!Number.isFinite(debtStrength)) return 0;
  return Math.max(0, Math.min(100, debtStrength));
}

/** Returns true when player-mutating tie verbs (`Co-Reside`, `Call Help`, `Errand`, `Adopt`) are allowed. */
export function canMutateTieVerbs(isSelfSubject: boolean): boolean {
  return isSelfSubject;
}

/**
 * Returns true when `Talk`/`Gift`/`Spar` may be dispatched on a tie row (`RC8C-P2-07`):
 * blocks self-targeting (`tie.target_id === playerId`) and foreign NPC inspection views.
 */
export function canInteractWithTieTarget(
  tie: Pick<TieRowDto, "target_id" | "alive">,
  isSelfSubject: boolean,
  playerId: string | null,
): boolean {
  if (!isSelfSubject || !tie.alive) return false;
  if (playerId !== null && tie.target_id === playerId) return false;
  return true;
}
