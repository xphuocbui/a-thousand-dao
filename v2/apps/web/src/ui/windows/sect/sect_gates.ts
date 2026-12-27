/**
 * Extracted Sect authority, treasury shop, lever, and succession gate helpers
 * (`RC16-8C-P1-04`, `RC16-8C-P2-06`, keeps `sect_helpers.ts` & `SectTreasuryShop.tsx` <= 600 LOC).
 */

import {
  evaluatePavilionManualEligibility,
  isSectDiplomacyRank,
} from "./sect_helpers.js";

export type TreasuryBuyGateReason =
  | ReturnType<typeof evaluatePavilionManualEligibility>["reason"]
  | "insufficient_stones";

/**
 * Evaluates all `sect_buy_item` preconditions matching Rust `sects_shop.rs:163-171` (`RC16-8C-P1-04`):
 * membership, HQ colocation, rank, contribution, realm, `min_skill` (Formation skill), and `cost_lt` balance.
 */
export function evaluateTreasuryBuyGate(params: {
  readonly isMember: boolean;
  readonly atSectHq: boolean;
  readonly playerRank?: string | null;
  readonly playerRankId?: string | null;
  readonly playerContrib?: number | null;
  readonly playerStanding?: number | null;
  readonly playerRealmIndex?: number | null;
  readonly playerFormationSkill?: number | null;
  readonly playerBalanceLt?: number | null;
  readonly minRank: string;
  readonly costContrib: number;
  readonly costLt: number;
  readonly minRealm?: number;
  readonly minSkill?: number;
}): { readonly allowed: boolean; readonly reason: TreasuryBuyGateReason } {
  const base = evaluatePavilionManualEligibility({
    isMember: params.isMember,
    atSectHq: params.atSectHq,
    playerRank: params.playerRank ?? null,
    playerRankId: params.playerRankId ?? null,
    playerContrib: params.playerContrib ?? null,
    playerStanding: params.playerStanding ?? null,
    playerRealmIndex: params.playerRealmIndex ?? null,
    playerSkillLevel: params.playerFormationSkill ?? null,
    reqRank: params.minRank,
    reqContrib: params.costContrib,
    reqStanding: 0,
    ...(params.minRealm !== undefined ? { minRealm: params.minRealm } : {}),
    ...(params.minSkill !== undefined ? { minSkill: params.minSkill } : {}),
  });
  if (!base.allowed) {
    return base;
  }
  if (
    params.costLt > 0 &&
    typeof params.playerBalanceLt === "number" &&
    Number.isFinite(params.playerBalanceLt) &&
    params.playerBalanceLt + 1e-9 < params.costLt
  ) {
    return { allowed: false, reason: "insufficient_stones" };
  }
  return { allowed: true, reason: null };
}

/**
 * Returns true when a member may adjust sect policy levers (`RC16-8C-P1-04`):
 * maps `khach_khanh` Guest Elder -> `truong_lao` via `isSectDiplomacyRank` (`sects_politics.rs:334`),
 * while keeping `isSectLeadRank` strictly for `petition_thien_xu` / `sect_lever_vassal`.
 */
export function canAdjustSectLevers(
  isMember: boolean,
  playerRank: string | null | undefined,
  playerRankId?: string | null,
): boolean {
  return isMember && isSectDiplomacyRank(playerRank, playerRankId);
}

export type SectHeadClaimReason =
  | "not_member"
  | "already_leader"
  | "seat_vacant"
  | "seat_occupied"
  | "not_strict_elder"
  | "realm_too_low"
  | "insufficient_standing"
  | "insufficient_contrib"
  | "not_at_hq_or_head"
  | null;

export const SECT_HEAD_CLAIM_MIN_STANDING = 60;
export const SECT_HEAD_CLAIM_MIN_CONTRIB = 1500;

/**
 * Evaluates `challenge_sect_head` / `claim_sect_succession` preconditions matching
 * Rust `actions/sects.rs:309-319, 365-370` (`RC16-8C-P1-04`):
 * strict Elder rank, realm floor, `standing >= 60`, `contrib >= 1500`, and HQ/head colocation.
 */
export function evaluateSectHeadClaimGate(params: {
  readonly mode: "challenge" | "claim";
  readonly isMember: boolean;
  readonly isLeader: boolean;
  readonly seatVacant: boolean;
  readonly isStrictElder: boolean;
  readonly meetsSuccessionRealm: boolean;
  readonly playerStanding?: number | null;
  readonly playerContrib?: number | null;
  readonly atHeadOrHq?: boolean;
}): { readonly allowed: boolean; readonly reason: SectHeadClaimReason } {
  if (!params.isMember) return { allowed: false, reason: "not_member" };
  if (params.mode === "challenge") {
    if (params.isLeader) return { allowed: false, reason: "already_leader" };
    if (params.seatVacant) return { allowed: false, reason: "seat_vacant" };
  } else if (!params.seatVacant) {
    return { allowed: false, reason: "seat_occupied" };
  }
  if (!params.isStrictElder) return { allowed: false, reason: "not_strict_elder" };
  if (!params.meetsSuccessionRealm) return { allowed: false, reason: "realm_too_low" };
  if (
    typeof params.playerStanding === "number" &&
    Number.isFinite(params.playerStanding) &&
    params.playerStanding + 1e-9 < SECT_HEAD_CLAIM_MIN_STANDING
  ) {
    return { allowed: false, reason: "insufficient_standing" };
  }
  if (
    typeof params.playerContrib === "number" &&
    Number.isFinite(params.playerContrib) &&
    params.playerContrib + 1e-9 < SECT_HEAD_CLAIM_MIN_CONTRIB
  ) {
    return { allowed: false, reason: "insufficient_contrib" };
  }
  if (params.atHeadOrHq === false) {
    return { allowed: false, reason: "not_at_hq_or_head" };
  }
  return { allowed: true, reason: null };
}

/** Resolves initial Sovereign Priority selection from `SectView` (`IC-W16-M1-10`, `RC16-8C-P2-06`). */
export function resolveInitialSovereignPriority(
  pinnedWonderId: string | null | undefined,
  pinnedWorkKey: string | null | undefined,
): string {
  const wonder = pinnedWonderId?.trim() ?? "";
  if (wonder.length > 0) return wonder;
  const work = pinnedWorkKey?.trim() ?? "";
  if (work.length > 0) return work;
  return "balanced";
}
