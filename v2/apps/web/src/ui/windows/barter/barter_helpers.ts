/**
 * Pure barter appraisal, bidirectional Spirit-Stone boot clamping, realm crest / attitude
 * helpers, and commit payload builders extracted from `barter/route.tsx` (`RC608-P1-37`, `V12`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { BarterAppraisalView, BarterDetailView, BarterItemDto, BarterPeerDto } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../../components/panel_styles.js";
import type { BarterAppraisalResult } from "./barter_appraisal.js";

export const WARM_MIN_ATTITUDE = 10;
export const FRIENDLY_UNIQUE_MIN_ATTITUDE = 30;
export const BARTER_BOOT_CAP_FRAC = 0.3;

export type BarterBootDirection = "player" | "npc";
export type BarterTabId = "tier1" | "tier2";
export type BarterTier1Status = "capable" | "tier2_only" | "no_stock" | "unknown";
export type BarterTier1Feedback = Exclude<BarterTier1Status, "unknown">;

export type ExtendedBarterPeerDto = BarterPeerDto & {
  readonly tier1_capable?: boolean | null;
  readonly has_tier1_stock?: boolean | null;
  readonly tier1_stock_count?: number | null;
  readonly tier2_only?: boolean | null;
};

export type ExtendedBarterDetailView = BarterDetailView & {
  readonly peers: Array<ExtendedBarterPeerDto>;
  readonly partner_tier1_capable?: boolean | null;
  readonly tier1_capable?: boolean | null;
  readonly has_tier1_stock?: boolean | null;
  readonly tier1_stock_count?: number | null;
  readonly partner_tier1_stock?: number | null;
  readonly tier2_only?: boolean | null;
  readonly tier1_only_blocked?: boolean | null;
  readonly tier1_partner_ids?: readonly string[] | null;
  readonly tier1_buy?: Array<BarterItemDto>;
  readonly tier1_haggled?: boolean;
  readonly appraisal?: Partial<BarterAppraisalView & BarterAppraisalResult> | null;
};

/** Formats the non-error notice shown when Tier-1 auto-switches away from a Tier-2-only specialist (`W22-WEB-P1-14`). */
export function formatBarterAutoSwitchNotice(fromPeer: string, toPeer: string, lang: UiLang): string {
  return uiText(
    lang,
    `${fromPeer} only conducts Tier-2 swaps — switched to ${toPeer}.`,
    `${fromPeer} chỉ giao dịch Bậc 2 — đã chuyển sang ${toPeer}.`,
    `${fromPeer}仅进行二阶易物——已切换至${toPeer}。`,
  );
}

/** Classifies a `barter_tier1` server error into a cached per-partner Tier-1 capability status. */
export function classifyBarterTier1Error(
  errorCode: string | null | undefined,
  message?: string | null,
): "tier2_only" | "no_stock" | null {
  const code = (errorCode ?? "").trim().toLowerCase();
  const msg = (message ?? "").trim();
  if (code === "not_tier1" || /only carries tier-2|tier-2\/unique/i.test(msg)) {
    return "tier2_only";
  }
  if (code === "no_barter_stock" || /no tier-1 item/i.test(msg)) {
    return "no_stock";
  }
  return null;
}

/** Resolves whether `partnerId` accepts Tier-1 fungible trade or is Tier-2-only (`LP-03` P1). */
export function resolveBarterPartnerTier1Status(
  data: ExtendedBarterDetailView | null,
  partnerId: string,
  feedback?: Readonly<Record<string, BarterTier1Feedback>>,
): BarterTier1Status {
  if (partnerId.length === 0) return "unknown";
  const recorded = feedback?.[partnerId];
  if (recorded !== undefined) return recorded;
  if (data === null) return "unknown";

  if (partnerId === data.partner_id) {
    if (data.tier2_only === true || data.tier1_only_blocked === true) return "tier2_only";
    if (data.partner_tier1_capable === false || data.tier1_capable === false || data.has_tier1_stock === false) {
      return "tier2_only";
    }
    if (data.partner_tier1_capable === true || data.tier1_capable === true || data.has_tier1_stock === true) {
      return "capable";
    }
    const stockCnt = data.partner_tier1_stock ?? data.tier1_stock_count;
    if (typeof stockCnt === "number" && Number.isFinite(stockCnt)) {
      return stockCnt > 0 ? "capable" : "tier2_only";
    }
  }

  if (Array.isArray(data.tier1_partner_ids)) {
    return data.tier1_partner_ids.includes(partnerId) ? "capable" : "tier2_only";
  }

  const peer = data.peers.find((p) => p.person_id === partnerId) as ExtendedBarterPeerDto | undefined;
  if (peer !== undefined) {
    if (peer.tier2_only === true) return "tier2_only";
    if (peer.tier1_capable === false || peer.has_tier1_stock === false) return "tier2_only";
    if (peer.tier1_capable === true || peer.has_tier1_stock === true) return "capable";
    if (typeof peer.tier1_stock_count === "number" && Number.isFinite(peer.tier1_stock_count)) {
      return peer.tier1_stock_count > 0 ? "capable" : "tier2_only";
    }
  }
  return "unknown";
}

/**
 * Picks a Tier-1-capable partner first when opening the Tier-1 tab (`LP-03` P1):
 * prefers any partner explicitly known to be `"capable"`; if the current partner is
 * blocked (`"tier2_only"` / `"no_stock"`), falls back to the first non-blocked peer.
 */
export function selectPreferredTier1PartnerId(
  data: ExtendedBarterDetailView | null,
  currentPartnerId: string,
  feedback?: Readonly<Record<string, BarterTier1Feedback>>,
): string {
  if (data === null) return currentPartnerId;
  const seen = new Set<string>();
  const candidates: string[] = [];
  const push = (id: string | null | undefined): void => {
    if (id !== null && id !== undefined && id.length > 0 && !seen.has(id)) {
      seen.add(id);
      candidates.push(id);
    }
  };
  push(data.partner_id);
  for (const id of data.partner_ids) push(id);
  for (const p of data.peers) push(p.person_id);
  if (candidates.length === 0) return currentPartnerId;

  const curStatus = resolveBarterPartnerTier1Status(data, currentPartnerId, feedback);
  if (curStatus === "capable") return currentPartnerId;

  const capablePeer = candidates.find(
    (id) => resolveBarterPartnerTier1Status(data, id, feedback) === "capable",
  );
  if (capablePeer !== undefined) return capablePeer;

  if (curStatus === "tier2_only" || curStatus === "no_stock") {
    const unknownPeer = candidates.find(
      (id) => id !== currentPartnerId && resolveBarterPartnerTier1Status(data, id, feedback) === "unknown",
    );
    if (unknownPeer !== undefined) return unknownPeer;
  }
  return currentPartnerId;
}

/** Formats the header access badge accurately without falsely promising `"Tier-1 only"` on Tier-2 specialists. */
export function formatBarterAccessBadge(
  attitude: number,
  tier1Status: BarterTier1Status,
  lang: UiLang,
): string {
  if (tier1Status === "tier2_only") {
    if (attitude >= FRIENDLY_UNIQUE_MIN_ATTITUDE) {
      return uiText(lang, "Tier-2 Specialist · Tier-2 + Unique (+30)", "Chuyên Bậc 2 · Bậc 2 + Độc bản (+30)", "二阶专商 · 二阶与唯一品(+30)");
    }
    if (attitude >= WARM_MIN_ATTITUDE) {
      return uiText(lang, "Tier-2 Specialist · Tier-2 open · Unique needs Friendly (+30)", "Chuyên Bậc 2 · Mở Bậc 2 · Độc bản cần Thân thiện (+30)", "二阶专商 · 已开二阶 · 唯一品需亲密(+30)");
    }
    return uiText(lang, `Tier-2 Specialist · Needs Warm (+${WARM_MIN_ATTITUDE})`, `Chuyên Bậc 2 · Cần Ấm áp (+${WARM_MIN_ATTITUDE})`, `二阶专商 · 需友善(+${WARM_MIN_ATTITUDE})`);
  }
  if (tier1Status === "no_stock") {
    if (attitude >= WARM_MIN_ATTITUDE) {
      return uiText(lang, "No Tier-1 stock · Tier-2 open", "Không có hàng Bậc 1 · Mở Bậc 2", "无一阶余货 · 已开二阶");
    }
    return uiText(lang, `No Tier-1 stock · Needs Warm (+${WARM_MIN_ATTITUDE})`, `Không có hàng Bậc 1 · Cần Ấm áp (+${WARM_MIN_ATTITUDE})`, `无一阶余货 · 需友善(+${WARM_MIN_ATTITUDE})`);
  }
  if (attitude >= FRIENDLY_UNIQUE_MIN_ATTITUDE) {
    return uiText(lang, "Tier-1 & Tier-2 + Unique (+30)", "Bậc 1 & Bậc 2 + Độc bản (+30)", "一阶/二阶与唯一品(+30)");
  }
  if (attitude >= WARM_MIN_ATTITUDE) {
    return uiText(lang, "Tier-1 & Tier-2 open · Unique needs Friendly (+30)", "Mở Bậc 1 & Bậc 2 · Độc bản cần Thân thiện (+30)", "已开二阶 · 唯一品需亲密(+30)");
  }
  if (tier1Status === "capable") {
    return uiText(lang, `Tier-1 only · Tier-2 needs Warm (+${WARM_MIN_ATTITUDE})`, `Chỉ Bậc 1 · Bậc 2 cần Ấm áp (+${WARM_MIN_ATTITUDE})`, `仅限一阶 · 二阶需友善(+${WARM_MIN_ATTITUDE})`);
  }
  return uiText(lang, `Tier-1 (if stocked) · Tier-2 needs Warm (+${WARM_MIN_ATTITUDE})`, `Bậc 1 (nếu có hàng) · Bậc 2 cần Ấm áp (+${WARM_MIN_ATTITUDE})`, `一阶（视存货） · 二阶需友善(+${WARM_MIN_ATTITUDE})`);
}

const REALM_CREST_URLS = [
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
] as const;

/** Resolves a verified disk `/assets/icons/symbols/realm_*.png` crest for `realmIndex` (`0..=4`). */
export function resolveBarterRealmCrestUrl(realmIndex: number | null | undefined): string {
  const idx = Math.max(0, Math.min(REALM_CREST_URLS.length - 1, Math.trunc(realmIndex ?? 0)));
  return REALM_CREST_URLS[idx] ?? REALM_CREST_URLS[0];
}

/** Picks default v1 Barter tab (`barter_window.gd:494`): Tier-1 when below Warm (`< 10`) or both Tier-2 trays are empty. */
export function resolveDefaultBarterTab(
  attitude: number,
  playerT2Count: number,
  partnerT2Count: number,
): BarterTabId {
  if (attitude < WARM_MIN_ATTITUDE || (playerT2Count === 0 && partnerT2Count === 0)) {
    return "tier1";
  }
  return "tier2";
}

/** Deterministic fallback rarity tier (`0..=5`) for `BarterItemDto` visual rims until DTO exposes `rarity`. */
export function estimateBarterItemRarity(item: {
  readonly category: string;
  readonly value_lt: number;
}): number {
  const v = Number.isFinite(item.value_lt) ? item.value_lt : 0;
  if (v >= 5000) return 5;
  if (v >= 1500) return 4;
  if (v >= 500) return 3;
  if (v >= 150) return 2;
  if (v >= 40) return 1;
  return 0;
}

/** Classifies NPC attitude score into v1 relation tone, icon, and localized band label. */
export function classifyBarterAttitude(attitude: number): {
  readonly tone: "warm" | "neutral" | "hostile";
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
  readonly nameColorVar: string;
} {
  if (attitude >= FRIENDLY_UNIQUE_MIN_ATTITUDE) {
    return { tone: "warm", en: "Friendly", vi: "Thân thiện", zh: "亲密", iconUrl: "/assets/ui/ornaments/seal_jade.png", nameColorVar: "var(--ttd-player-paper)" };
  }
  if (attitude >= WARM_MIN_ATTITUDE) {
    return { tone: "warm", en: "Warm", vi: "Ấm áp", zh: "友善", iconUrl: "/assets/ui/ornaments/seal_jade.png", nameColorVar: "var(--ttd-player-paper)" };
  }
  if (attitude <= -10) {
    return { tone: "hostile", en: "Cold", vi: "Lạnh nhạt", zh: "冷漠", iconUrl: "/assets/ui/ornaments/seal_vermilion.png", nameColorVar: "var(--ttd-delta-neg)" };
  }
  return { tone: "neutral", en: "Neutral", vi: "Trung lập", zh: "中立", iconUrl: "/assets/icons/ui/badge_star_dao.png", nameColorVar: "var(--ttd-ink-dark)" };
}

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
  readonly isGift: boolean;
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
  readonly giveSum: number; readonly takeSum: number; readonly giveCount: number; readonly takeCount: number;
  readonly playerBalance: number; readonly npcBalance?: number | null;
  readonly maxPlayerBootOverride?: number | null; readonly maxNpcBootOverride?: number | null;
  readonly bootDirection: BarterBootDirection; readonly rawPlayerBoot: number; readonly rawNpcBoot: number;
}): BarterBootCalc {
  const safeBal = Math.max(0, Math.floor(params.playerBalance));
  const maxPlayerBoot = typeof params.maxPlayerBootOverride === "number" && Number.isFinite(params.maxPlayerBootOverride)
    ? Math.max(0, Math.floor(params.maxPlayerBootOverride)) : safeBal;
  const fracCap = params.giveSum > params.takeSum ? Math.max(0, Math.floor(params.giveSum * BARTER_BOOT_CAP_FRAC)) : 0;
  const derivedNpcCap = typeof params.npcBalance === "number" && Number.isFinite(params.npcBalance)
    ? Math.max(0, Math.min(fracCap, Math.floor(params.npcBalance))) : fracCap;
  const maxNpcBoot = params.giveSum > params.takeSum && typeof params.maxNpcBootOverride === "number" && Number.isFinite(params.maxNpcBootOverride)
    ? Math.max(0, Math.floor(params.maxNpcBootOverride)) : derivedNpcCap;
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
  const balancePct = totalVolume > 0 ? Math.round((effectiveGive / totalVolume) * 100) : 0;
  const isGift = params.giveCount > 0 && params.takeCount === 0 && npcBootLt === 0;
  const isAcceptable =
    isGift ||
    ((params.giveCount > 0 || playerBootLt > 0) &&
      (params.takeCount > 0 || npcBootLt > 0) &&
      effectiveGive + 1e-6 >= effectiveTake);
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
    isGift,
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
