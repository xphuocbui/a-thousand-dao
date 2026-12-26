/**
 * Pure barter appraisal, bidirectional Spirit-Stone boot clamping, and commit payload
 * builders extracted from `barter/route.tsx` (`RC608-P1-37`).
 */

export const WARM_MIN_ATTITUDE = 10;
export const BARTER_BOOT_CAP_FRAC = 0.3;

export type BarterBootDirection = "player" | "npc";

export interface BarterBootCalc {
  readonly maxBoot: number;
  readonly maxPlayerBoot: number;
  readonly maxNpcBoot: number;
  readonly effectiveBootDir: BarterBootDirection;
  readonly playerBootLt: number;
  readonly npcBootLt: number;
  readonly effectiveGive: number;
  readonly effectiveTake: number;
  readonly totalVolume: number;
  readonly balancePct: number;
  readonly isAcceptable: boolean;
}

export interface NormalizedBarterBootState {
  readonly bootDir: BarterBootDirection;
  readonly playerBoot: number;
  readonly npcBoot: number;
  readonly playerBootDraft: string;
  readonly npcBootDraft: string;
}

/**
 * Normalizes barter boot direction and raw text drafts whenever trade totals or caps shift (`RC15-8C-P1-03`):
 * - Forces `bootDir = "player"` and clears `npcBoot` whenever `giveSum <= takeSum`.
 * - Clears both boot amounts and drafts when both baskets are empty.
 * - Clamps `playerBoot`/`playerBootDraft` and `npcBoot`/`npcBootDraft` when `maxPlayerBoot`/`maxNpcBoot` shrink.
 */
export function normalizeBarterBootState(params: {
  readonly giveSum: number;
  readonly takeSum: number;
  readonly giveCount: number;
  readonly takeCount: number;
  readonly bootDir: BarterBootDirection;
  readonly playerBoot: number;
  readonly npcBoot: number;
  readonly playerBootDraft?: string;
  readonly npcBootDraft?: string;
  readonly maxPlayerBoot?: number;
  readonly maxNpcBoot?: number;
}): NormalizedBarterBootState {
  if (params.giveCount === 0 && params.takeCount === 0) {
    return {
      bootDir: "player",
      playerBoot: 0,
      npcBoot: 0,
      playerBootDraft: "",
      npcBootDraft: "",
    };
  }
  const computedMaxNpc =
    params.giveSum > params.takeSum
      ? Math.max(0, Math.floor(params.giveSum * BARTER_BOOT_CAP_FRAC))
      : 0;
  const effectiveMaxNpc =
    typeof params.maxNpcBoot === "number" && Number.isFinite(params.maxNpcBoot)
      ? Math.max(0, Math.floor(params.maxNpcBoot))
      : computedMaxNpc;
  const hasMaxPlayer = typeof params.maxPlayerBoot === "number" && Number.isFinite(params.maxPlayerBoot);
  const effectiveMaxPlayer = hasMaxPlayer ? Math.max(0, Math.floor(params.maxPlayerBoot as number)) : Number.POSITIVE_INFINITY;

  const clampDraft = (rawDraft: string | undefined, clampedVal: number, maxVal: number): string => {
    if (rawDraft === undefined) {
      return clampedVal > 0 ? String(clampedVal) : "";
    }
    const trimmed = rawDraft.trim();
    if (trimmed.length === 0) return "";
    const parsed = Math.floor(Number(trimmed));
    if (!Number.isFinite(parsed) || parsed < 0) return clampedVal > 0 ? String(clampedVal) : "";
    if (parsed > maxVal) return maxVal > 0 ? String(maxVal) : "";
    return rawDraft;
  };

  if (params.giveSum <= params.takeSum) {
    const nextPlayerBoot = Math.max(0, Math.min(effectiveMaxPlayer, Math.floor(params.playerBoot || 0)));
    return {
      bootDir: "player",
      playerBoot: nextPlayerBoot,
      npcBoot: 0,
      playerBootDraft: clampDraft(params.playerBootDraft, nextPlayerBoot, effectiveMaxPlayer),
      npcBootDraft: "",
    };
  }
  if (params.bootDir === "npc") {
    const nextNpcBoot = Math.max(0, Math.min(effectiveMaxNpc, Math.floor(params.npcBoot || 0)));
    return {
      bootDir: "npc",
      playerBoot: 0,
      npcBoot: nextNpcBoot,
      playerBootDraft: "",
      npcBootDraft: clampDraft(params.npcBootDraft, nextNpcBoot, effectiveMaxNpc),
    };
  }
  const nextPlayerBoot = Math.max(0, Math.min(effectiveMaxPlayer, Math.floor(params.playerBoot || 0)));
  return {
    bootDir: "player",
    playerBoot: nextPlayerBoot,
    npcBoot: 0,
    playerBootDraft: clampDraft(params.playerBootDraft, nextPlayerBoot, effectiveMaxPlayer),
    npcBootDraft: "",
  };
}

/**
 * Reconciles `selectedPartnerId` against the host-returned `partner_ids` / `partner_id` (`RC15-8C-P1-03`).
 * Prevents counterparty mismatch soft-locks when a stale subject is not colocated.
 */
export function reconcileBarterPartnerId(
  selectedPartnerId: string,
  hostData: { readonly partner_id: string | null; readonly partner_ids: readonly string[] } | null,
): string {
  if (hostData === null) return selectedPartnerId;
  if (selectedPartnerId.length > 0 && hostData.partner_ids.includes(selectedPartnerId)) {
    return selectedPartnerId;
  }
  return hostData.partner_id ?? hostData.partner_ids[0] ?? "";
}

/**
 * Evaluates whether `activePartnerId` matches the host-loaded counterparty (`RC15-8C-P1-03`).
 * Returns `false` when `hostPartnerId === null` and a non-empty `activePartnerId` is requested.
 */
export function evaluateBarterHostPartner(
  activePartnerId: string,
  hostPartnerId: string | null,
): boolean {
  if (hostPartnerId === null) {
    return activePartnerId.length === 0;
  }
  return activePartnerId === hostPartnerId;
}

/**
 * Evaluates hard commit blocker vs advisory under-offer warning (`RC15-8C-P1-03`):
 * - Allows valid cash-only trades (`giveCount === 0 && takeCount > 0`) and `1.15×` NPC-upgrade WTP trades.
 * - Hard-blocks only on counterparty mismatch, insufficient regard, or both baskets empty.
 */
export function evaluateBarterCommitState(params: {
  readonly isHostActivePartner: boolean;
  readonly warmEnough: boolean;
  readonly giveCount: number;
  readonly takeCount: number;
  readonly effectiveGive: number;
  readonly effectiveTake: number;
}): {
  readonly blockedCode: "mismatch" | "regard" | "empty" | null;
  readonly advisoryUnderOffer: boolean;
} {
  if (!params.isHostActivePartner) {
    return { blockedCode: "mismatch", advisoryUnderOffer: false };
  }
  if (!params.warmEnough) {
    return { blockedCode: "regard", advisoryUnderOffer: false };
  }
  if (params.giveCount === 0 && params.takeCount === 0) {
    return { blockedCode: "empty", advisoryUnderOffer: false };
  }
  const advisoryUnderOffer = params.effectiveGive + 1e-6 < params.effectiveTake;
  return { blockedCode: null, advisoryUnderOffer };
}

/**
 * Computes bidirectional Spirit-Stone boot caps and balance state matching Rust `market_barter`:
 * - `player_boot_lt` is capped ONLY by `floor(playerBalance)` (no artificial 30% cap).
 * - `npc_boot_lt` is capped by `floor(giveSum * 0.30)` (and NPC balance if known) and forced to `0` when `giveSum <= takeSum`.
 */
export function computeBarterBootCalc(params: {
  readonly giveSum: number;
  readonly takeSum: number;
  readonly giveCount: number;
  readonly takeCount: number;
  readonly playerBalance: number;
  readonly npcBalance?: number | null;
  readonly bootDirection: BarterBootDirection;
  readonly rawPlayerBoot: number;
  readonly rawNpcBoot: number;
}): BarterBootCalc {
  const safeBal = Math.max(0, Math.floor(params.playerBalance));
  const maxPlayerBoot = safeBal;
  const fracCap = params.giveSum > params.takeSum ? Math.max(0, Math.floor(params.giveSum * BARTER_BOOT_CAP_FRAC)) : 0;
  const maxNpcBoot =
    typeof params.npcBalance === "number" && Number.isFinite(params.npcBalance)
      ? Math.max(0, Math.min(fracCap, Math.floor(params.npcBalance)))
      : fracCap;
  const effectiveBootDir: BarterBootDirection = params.giveSum > params.takeSum ? params.bootDirection : "player";
  const maxBoot = effectiveBootDir === "player" ? maxPlayerBoot : maxNpcBoot;
  const playerBootLt =
    effectiveBootDir === "player"
      ? Math.max(0, Math.min(maxPlayerBoot, Math.floor(params.rawPlayerBoot || 0)))
      : 0;
  const npcBootLt =
    effectiveBootDir === "npc"
      ? Math.max(0, Math.min(maxNpcBoot, Math.floor(params.rawNpcBoot || 0)))
      : 0;
  const effectiveGive = params.giveSum + playerBootLt;
  const effectiveTake = params.takeSum + npcBootLt;
  const totalVolume = effectiveGive + effectiveTake;
  const balancePct = totalVolume > 0 ? Math.round((effectiveGive / totalVolume) * 100) : 50;
  const isAcceptable =
    (params.giveCount > 0 || playerBootLt > 0) &&
    (params.takeCount > 0 || npcBootLt > 0) &&
    effectiveGive + 1e-6 >= effectiveTake;
  return {
    maxBoot,
    maxPlayerBoot,
    maxNpcBoot,
    effectiveBootDir,
    playerBootLt,
    npcBootLt,
    effectiveGive,
    effectiveTake,
    totalVolume,
    balancePct,
    isAcceptable,
  };
}

export interface PeerSummaryLike {
  readonly person_id: string;
  readonly name: string;
  readonly age: number | null;
  readonly realm_index: number | null;
}

/** Merges finder rows with barter peer list while preserving known `age` values (`RC8C-P3-04`). */
export function mergeBarterPeerMeta(
  finderRows: readonly { readonly person_id: string; readonly name: string; readonly age: number | null; readonly realm_index: number | null }[],
  peers: readonly { readonly person_id: string; readonly name: string; readonly realm_index: number | null }[],
): Map<string, PeerSummaryLike> {
  const map = new Map<string, PeerSummaryLike>();
  for (const row of finderRows) {
    map.set(row.person_id, {
      person_id: row.person_id,
      name: row.name,
      age: row.age,
      realm_index: row.realm_index,
    });
  }
  for (const peer of peers) {
    const prev = map.get(peer.person_id);
    map.set(peer.person_id, {
      person_id: peer.person_id,
      name: peer.name,
      age: prev?.age ?? null,
      realm_index: peer.realm_index,
    });
  }
  return map;
}

/** Greedily selects lowest-value player items to cover `effectiveTake - clampedPlayerBoot`. */
export function selectBarterAutoBalanceIds(
  playerItems: readonly { readonly item_id: string; readonly value_lt: number }[],
  effectiveTake: number,
  clampedPlayerBoot: number,
): { readonly ids: string[]; readonly shortfall: number } {
  const neededFromItems = Math.max(0, effectiveTake - clampedPlayerBoot);
  const sorted = [...playerItems].sort((a, b) => a.value_lt - b.value_lt);
  const ids: string[] = [];
  let acc = 0;
  for (const item of sorted) {
    if (acc >= neededFromItems) break;
    ids.push(item.item_id);
    acc += item.value_lt;
  }
  const shortfall =
    acc + clampedPlayerBoot + 1e-6 < effectiveTake
      ? Math.ceil(effectiveTake - (acc + clampedPlayerBoot))
      : 0;
  return { ids, shortfall };
}

/** Builds a typed `barter_commit` wire command with optional Spirit-Stone boot fields. */
export function buildBarterCommitCommand(params: {
  readonly partnerId: string;
  readonly giveIds: readonly string[];
  readonly takeIds: readonly string[];
  readonly playerBootLt: number;
  readonly npcBootLt: number;
}): {
  readonly kind: "barter_commit";
  readonly partner_id: string;
  readonly give_item_ids: string[];
  readonly take_item_ids: string[];
  readonly player_boot_lt: number;
  readonly npc_boot_lt: number;
} {
  return {
    kind: "barter_commit",
    partner_id: params.partnerId,
    give_item_ids: [...params.giveIds],
    take_item_ids: [...params.takeIds],
    player_boot_lt: params.playerBootLt,
    npc_boot_lt: params.npcBootLt,
  };
}
