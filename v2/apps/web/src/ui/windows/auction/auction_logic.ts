/**
 * Pure auction key, bid-step, all-in, settlement, persistence, Silk Screen, and
 * consignment NPC-cap helpers (`RC608-P1-36`, `RC15-8C-P1-02`, Wave 25b parity).
 *
 * Zero DOM dependencies — runs directly in Node unit tests.
 */

import type { AuctionDetailView, AuctionLotDto, AuctionSessionDto, ItemCardDto } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../../components/panel_styles.js";
export {
  buildSkipToNextStarredCommand,
  buildWatchLotCommand,
  collectUpcomingStarredLotIds,
  computeAuctionJumpBidAmount,
  isAuctionLotStarred,
  isPlayerAuctionLeader,
  parseAuctionBidLogAmountLt,
  parseAuctionBidLogLine,
} from "./auction_bid_helpers.js";

export const ESCROW_FEE_RATE = 0.02;
export const AUCTION_HOUSE_FEE_RATE = 0.1;

export interface AuctionBidLogEntry {
  readonly bidder_id: string;
  readonly bidder_name?: string | null;
  readonly amount: number;
  readonly all_in?: boolean;
  readonly spite_bid?: boolean;
  readonly opening?: boolean;
  readonly raw_text?: string;
}

export type ExtendedAuctionLotDto = AuctionLotDto & {
  readonly leader_name?: string | null;
  readonly element?: string | null;
  readonly grade?: number | null;
  readonly rarity?: number | null;
  readonly set_id?: string | null;
  readonly stat_labels?: readonly string[] | null;
  readonly delta_power_pct?: number | null;
  readonly set_progress?: string | null;
  readonly matched_arts_count?: number | null;
  readonly stage1_fit?: string | null;
  readonly hammer?: number | null;
  readonly fee_eff?: number | null;
  readonly seller_net?: number | null;
  readonly listing_fee?: number | null;
  readonly winner_id?: string | null;
  readonly delivery?: string | null;
  readonly spite_bid_active?: boolean | null;
  readonly spite_bid_count?: number | null;
  readonly proxy_max_bid?: number | null;
  readonly proxy_active?: boolean | null;
  readonly bid_log?: readonly AuctionBidLogEntry[] | null;
};

export type ExtendedAuctionSessionDto = AuctionSessionDto & {
  readonly sealed_screen?: boolean | null;
  readonly specialty_categories?: readonly string[] | null;
  readonly specialty?: string | null;
  readonly route_eta_seasons?: number | null;
  readonly is_grand_venue?: boolean | null;
};

export interface AuctionSettlementRow {
  readonly lotId: string;
  readonly lotIndex: number;
  readonly name: string;
  readonly category: string;
  readonly itemId: string | null;
  readonly status: "sold" | "unsold";
  readonly outcome: "won" | "sold" | "passed" | "unsold";
  readonly isWinner: boolean;
  readonly isConsignor: boolean;
  readonly reserveLt: number;
  readonly hammerLt: number;
  readonly feeEffLt: number;
  readonly sellerNetLt: number;
  readonly listingFeeLt: number;
  readonly winnerId: string | null;
  readonly winnerName: string | null;
  readonly delivery: "claim_box" | "inventory" | "purse" | "";
}

export interface AuctionFinalSettlementSummary {
  readonly rows: readonly AuctionSettlementRow[];
  readonly totalSpentLt: number;
  readonly totalNetLt: number;
  readonly totalFeesLt: number;
  readonly totalForfeitedLt: number;
  readonly claimBoxCount: number;
}

/** Composite lot identity `${lot.lot_id}:${lot.item_id || idx}` (`IC-W14-M4-05`, `RC15-8C-P1-02`). */
export function buildAuctionLotCompositeId(
  lot: Pick<AuctionLotDto, "lot_id" | "item_id">,
  idx = 0,
): string {
  return `${lot.lot_id}:${lot.item_id || idx}`;
}

/** Builds a session-scoped composite draft key unified on `buildAuctionLotCompositeId`. */
export function auctionBidDraftKey(
  auctionId: string,
  lotOrId: string | Pick<AuctionLotDto, "lot_id" | "item_id">,
  idx = 0,
): string {
  const composite = typeof lotOrId === "string" ? lotOrId : buildAuctionLotCompositeId(lotOrId, idx);
  return `${auctionId}:${composite}`;
}

/** Builds a stable table-row key unified on `buildAuctionLotCompositeId`. */
export function auctionLotRowKey(
  auctionId: string,
  lot: Pick<AuctionLotDto, "lot_id" | "item_id">,
  idx = 0,
): string {
  return `${auctionId}:${buildAuctionLotCompositeId(lot, idx)}`;
}

/** True strictly when unclaimed auction items wait at the player's current location. */
export function canCollectAuctionClaimBoxHere(
  view: Pick<AuctionDetailView, "claim_box_here_count"> | null,
): boolean {
  return view !== null && (view.claim_box_here_count ?? 0) > 0;
}

/** True strictly when the auction session is `"open"` AND the player stands at its venue. */
export function canEnterAuctionSession(
  session: Pick<AuctionSessionDto, "status" | "place_id">,
  playerLocationId: string | null,
): boolean {
  if (session.status.trim().toLowerCase() !== "open") return false;
  return playerLocationId !== null && playerLocationId.trim().length > 0 && playerLocationId === session.place_id;
}

/** True strictly when the live lot accepts bids from the player (blocks consignor & leader self-bidding). */
export function canBidOnAuctionLot(
  isLive: boolean,
  isPlayerConsigned: boolean,
  isPlayerLeader = false,
): boolean {
  return isLive && !isPlayerConsigned && !isPlayerLeader;
}

/** Exact v1 bid step: `max(10, ceil(0.05 * bid))` (`auction_house.gd:189-191`). */
export function computeAuctionBidStep(currentBidLt: number): number {
  const safe = Number.isFinite(currentBidLt) ? Math.max(0, currentBidLt) : 0;
  return Math.max(10, Math.ceil(safe * 0.05 - 1e-9));
}

/** Computes the next valid minimum bid matching v1 `bid_step(bid) = max(10, ceil(0.05 * bid))`. */
export function computeAuctionDefaultBid(lot: Pick<AuctionLotDto, "reserve_lt" | "current_bid_lt">): number {
  if (lot.current_bid_lt <= 0) return lot.reserve_lt;
  const minStep = computeAuctionBidStep(lot.current_bid_lt);
  return Math.max(lot.reserve_lt, lot.current_bid_lt + minStep);
}

/**
 * True strictly when an All-In Bid is legal (`auction_house.gd:1510-1542`):
 * an active rival leads, `currentBid < floor(playerBalance) < currentBid + step`, and not consignor.
 */
export function isAuctionAllInEligible(params: {
  readonly isLive: boolean;
  readonly isConsignor: boolean;
  readonly leaderId: string | null;
  readonly playerId: string | null;
  readonly currentBidLt: number;
  readonly playerBalance: number | undefined;
}): boolean {
  if (!params.isLive || params.isConsignor) return false;
  if (params.leaderId === null || params.leaderId.trim().length === 0) return false;
  if (params.playerId !== null && params.leaderId === params.playerId) return false;
  if (typeof params.playerBalance !== "number" || !Number.isFinite(params.playerBalance)) return false;
  if (params.currentBidLt <= 0) return false;
  const spendable = Math.floor(params.playerBalance);
  const step = computeAuctionBidStep(params.currentBidLt);
  return spendable > params.currentBidLt && spendable < params.currentBidLt + step;
}

/** Builds the global Claim Box command (`auction_id: null`). */
export function buildAuctionClaimBoxCommand(): { readonly kind: "collect_claim_box"; readonly auction_id: null } {
  return { kind: "collect_claim_box", auction_id: null };
}

/** Resolves authoritative appraised value (`appraised_lt > 0` preferred over `value_lt`). */
export function resolveConsignAppraisedValue(
  item: Pick<ItemCardDto, "value_lt" | "appraised_lt"> | null | undefined,
): number {
  if (item === null || item === undefined) return 0;
  if (typeof item.appraised_lt === "number" && Number.isFinite(item.appraised_lt) && item.appraised_lt > 0) {
    return item.appraised_lt;
  }
  return Number.isFinite(item.value_lt) && item.value_lt > 0 ? item.value_lt : 0;
}

/** Computes consignment escrow preview, `[fee, 10 * v_app]` bounds, and NPC bidding cap ceiling. */
export function computeConsignBounds(
  item: (Pick<ItemCardDto, "value_lt" | "appraised_lt"> & {
    readonly rarity?: number;
    readonly set_id?: string | null;
    readonly npc_cap_ratio?: number | null;
  }) | null | undefined,
  rawReserve: string,
): {
  readonly appraisedBase: number;
  readonly escrowPreviewLt: number;
  readonly maxReserveLt: number;
  readonly clampedReserve: number;
  readonly npcCapLt: number;
  readonly overNpcCap: boolean;
} {
  const parsedReserve = Math.floor(Number(rawReserve));
  const safeParsed = Number.isFinite(parsedReserve) ? parsedReserve : 100;
  const itemAppraised = resolveConsignAppraisedValue(item);
  const appraisedBase = itemAppraised > 0 ? itemAppraised : Math.max(100, safeParsed);
  const escrowPreviewLt = Math.max(1, Math.floor(appraisedBase * ESCROW_FEE_RATE));
  const maxReserveLt = Math.max(escrowPreviewLt, Math.floor(appraisedBase * 10));
  const clampedReserve = Math.max(escrowPreviewLt, Math.min(maxReserveLt, safeParsed));
  const itemExt = item as (typeof item & {
    readonly shelf_origin?: boolean;
    readonly market_bought?: boolean;
    readonly max_uses?: number | null;
  }) | null | undefined;
  const capRatio =
    typeof item?.npc_cap_ratio === "number" && Number.isFinite(item.npc_cap_ratio) && item.npc_cap_ratio > 0
      ? item.npc_cap_ratio
      : itemExt?.shelf_origin === true || itemExt?.market_bought === true
        ? 0.55
        : typeof itemExt?.max_uses === "number" && itemExt.max_uses > 0
          ? 0.79
          : 1.35;
  const npcCapLt = Math.max(escrowPreviewLt, Math.floor(appraisedBase * capRatio));
  return {
    appraisedBase,
    escrowPreviewLt,
    maxReserveLt,
    clampedReserve,
    npcCapLt,
    overNpcCap: clampedReserve > npcCapLt,
  };
}

/** Computes effective minimum legal bid, honoring reserve floor and active-leader all-in rule. */
export function computeEffectiveAuctionMinBid(
  defaultBid: number,
  currentBid?: number,
  playerBalance?: number,
  reserveLt?: number,
  hasLeader?: boolean,
): number {
  const reserveFloor =
    typeof reserveLt === "number" && Number.isFinite(reserveLt) && reserveLt > 0
      ? Math.ceil(reserveLt)
      : 0;
  const minInt = Math.max(1, Math.floor(defaultBid), reserveFloor);
  const hasCurrentBid =
    typeof currentBid === "number" && Number.isFinite(currentBid) && currentBid > 0;
  const leaderActive = (hasLeader ?? hasCurrentBid) && hasCurrentBid;
  if (leaderActive && typeof playerBalance === "number" && Number.isFinite(playerBalance)) {
    const balFloor = Math.floor(playerBalance);
    if (balFloor > currentBid && balFloor < minInt) {
      return balFloor;
    }
  }
  return minInt;
}

/** Clamps and floors a raw bid draft to an integer Spirit Stone amount (`>= effectiveMin`). */
export function sanitizeAuctionBidAmount(
  rawDraft: string | undefined,
  defaultBid: number,
  currentBid?: number,
  playerBalance?: number,
  reserveLt?: number,
  hasLeader?: boolean,
): number {
  const parsed = Number(rawDraft);
  const minInt = computeEffectiveAuctionMinBid(defaultBid, currentBid, playerBalance, reserveLt, hasLeader);
  if (!Number.isFinite(parsed)) return minInt;
  return Math.max(minInt, Math.floor(parsed));
}

/** Computes 10% effective house fee (`floor(hammer * 0.10)`). */
export function computeAuctionHouseFee(hammerLt: number): number {
  if (!Number.isFinite(hammerLt) || hammerLt <= 0) return 0;
  return Math.floor(hammerLt * AUCTION_HOUSE_FEE_RATE);
}

/** Computes per-lot settlement details and aggregate auction totals (`auction_house.gd:1966-2315`). */
export function computeAuctionSettlementSummary(
  lots: readonly ExtendedAuctionLotDto[],
  playerId: string | null,
): AuctionFinalSettlementSummary {
  let totalSpentLt = 0;
  let totalNetLt = 0;
  let totalFeesLt = 0;
  let totalForfeitedLt = 0;
  let claimBoxCount = 0;

  const rows: AuctionSettlementRow[] = lots.map((lot, idx) => {
    const sold = lot.status.trim().toLowerCase() === "sold";
    const hammerLt = sold ? Math.max(0, Math.round(lot.hammer ?? lot.current_bid_lt)) : 0;
    const feeEffLt = sold ? Math.max(0, Math.round(lot.fee_eff ?? computeAuctionHouseFee(hammerLt))) : 0;
    const sellerNetLt = sold ? Math.max(0, Math.round(lot.seller_net ?? hammerLt - feeEffLt)) : 0;
    const listingFeeLt = Math.max(1, Math.round(lot.listing_fee ?? Math.floor(lot.reserve_lt * ESCROW_FEE_RATE)));
    const winnerId = lot.winner_id ?? lot.leader_id ?? null;
    const isConsignor = lot.is_player_consigned === true;
    const isWinner = sold && playerId !== null && winnerId !== null && winnerId === playerId;
    const outcome: AuctionSettlementRow["outcome"] = !sold
      ? "unsold"
      : isWinner
        ? "won"
        : isConsignor
          ? "sold"
          : "passed";
    const rawDel = (lot.delivery ?? "").trim().toLowerCase();
    const delivery: AuctionSettlementRow["delivery"] =
      rawDel === "claim_box"
        ? "claim_box"
        : rawDel === "inventory"
          ? "inventory"
          : isConsignor && sold
            ? "purse"
            : isWinner
              ? "claim_box"
              : "";

    if (isWinner && sold) totalSpentLt += hammerLt;
    if (isConsignor && sold) {
      totalNetLt += sellerNetLt;
      totalFeesLt += feeEffLt;
    } else if (isConsignor && !sold) {
      totalForfeitedLt += listingFeeLt;
    }
    if (delivery === "claim_box" && (isWinner || isConsignor)) {
      claimBoxCount += 1;
    }
    return {
      lotId: lot.lot_id,
      lotIndex: idx,
      name: lot.name,
      category: lot.category,
      itemId: lot.item_id,
      status: sold ? "sold" : "unsold",
      outcome,
      isWinner,
      isConsignor,
      reserveLt: lot.reserve_lt,
      hammerLt,
      feeEffLt,
      sellerNetLt,
      listingFeeLt,
      winnerId,
      winnerName: lot.leader_name ?? winnerId,
      delivery,
    };
  });

  return { rows, totalSpentLt, totalNetLt, totalFeesLt, totalForfeitedLt, claimBoxCount };
}

/** Returns masked Silk Screen moniker when `sealedScreen` is active for a rival bidder. */
export function resolveAuctionBidderDisplay(params: {
  readonly bidderId: string | null;
  readonly bidderName?: string | null;
  readonly playerId: string | null;
  readonly sealedScreen: boolean;
  readonly slotIndex?: number;
  readonly lang: UiLang;
}): string {
  if (params.bidderId === null || params.bidderId.trim().length === 0) {
    return "—";
  }
  if (params.playerId !== null && params.bidderId === params.playerId) {
    return uiText(params.lang, "You", "Bạn", "你");
  }
  if (params.sealedScreen) {
    const num = (params.slotIndex ?? 0) + 1;
    return uiText(params.lang, `Silk Screen #${num}`, `Màn Lụa #${num}`, `纱幕 #${num}`);
  }
  return params.bidderName?.trim() || params.bidderId;
}

/** Synthesizes an `ItemCardDto` for embedding `<ItemCardView>` in `AuctionLiveFloor`. */
export function buildAuctionLotItemCard(lot: ExtendedAuctionLotDto): ItemCardDto {
  const grade = Math.max(0, Math.trunc(lot.grade ?? (lot.reserve_lt >= 1500 ? 4 : lot.reserve_lt >= 500 ? 3 : 2)));
  const rarity = Math.max(0, Math.min(5, Math.trunc(lot.rarity ?? grade)));
  return {
    id: lot.item_id ?? lot.lot_id,
    name: lot.name,
    kind: lot.category,
    template_id: null,
    element: lot.element ?? null,
    grade,
    rarity,
    qty: 1,
    value_lt: lot.current_bid_lt > 0 ? lot.current_bid_lt : lot.reserve_lt,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: false,
    overflow: false,
    set_id: lot.set_id ?? null,
    stat_labels: [...(lot.stat_labels ?? [])],
    reserved: false,
    consigned: lot.is_player_consigned,
    is_natal: false,
    is_phu_bao: lot.category.toLowerCase().includes("phu_bao"),
    is_non_fungible: true,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: lot.reserve_lt,
    lost: false,
    planted: false,
    is_bt: false,
    is_combat_pill: lot.category.toLowerCase().includes("pill"),
    tier: Math.max(1, grade + 1),
  };
}

/** Finds the index of the next upcoming starred lot strictly after `currentIndex`. */
export function findNextStarredLotIndex(
  lots: readonly AuctionLotDto[],
  currentIndex: number,
  starredCompositeIds: ReadonlySet<string>,
  sessionWatched = false,
): number {
  for (let i = Math.max(0, currentIndex + 1); i < lots.length; i += 1) {
    const lot = lots[i];
    if (lot === undefined) continue;
    if (lot.status === "sold" || lot.status === "unsold") continue;
    const comp = buildAuctionLotCompositeId(lot, i);
    if (starredCompositeIds.has(comp) || (!sessionWatched && lot.watched === true)) return i;
  }
  return -1;
}

const STAR_STORAGE_PREFIX = "ttd:auction:stars:";

/** Loads persisted lot star composite IDs for `auctionId` (SSR/Node safe). */
export function loadPersistedAuctionStars(auctionId: string): ReadonlySet<string> {
  if (auctionId.length === 0 || typeof globalThis === "undefined") return new Set();
  try {
    const storage = (globalThis as { readonly localStorage?: Storage }).localStorage;
    if (storage === undefined) return new Set();
    const raw = storage.getItem(`${STAR_STORAGE_PREFIX}${auctionId}`);
    if (raw === null) return new Set();
    const parsed: unknown = JSON.parse(raw);
    if (!Array.isArray(parsed)) return new Set();
    return new Set(parsed.filter((x): x is string => typeof x === "string"));
  } catch {
    return new Set();
  }
}

/** Persists lot star composite IDs for `auctionId` (SSR/Node safe). */
export function savePersistedAuctionStars(auctionId: string, stars: ReadonlySet<string>): void {
  if (auctionId.length === 0 || typeof globalThis === "undefined") return;
  try {
    const storage = (globalThis as { readonly localStorage?: Storage }).localStorage;
    if (storage === undefined) return;
    storage.setItem(`${STAR_STORAGE_PREFIX}${auctionId}`, JSON.stringify([...stars]));
  } catch {
    // Ignore storage quota / privacy-mode errors.
  }
}
