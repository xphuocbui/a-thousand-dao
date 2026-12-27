/**
 * Pure auction key, default-bid, venue-entry, claim-box, and command helpers extracted from
 * `auction_helpers.ts` so they run directly in zero-DOM unit tests (`RC608-P1-36`, `RC15-8C-P1-02`).
 */

import type { AuctionDetailView, AuctionLotDto, AuctionSessionDto, ItemCardDto } from "@ttd/bridge-types";

export const ESCROW_FEE_RATE = 0.02;

/** Composite lot identity `${lot.lot_id}:${lot.item_id || idx}` (`IC-W14-M4-05`, `RC15-8C-P1-02`). */
export function buildAuctionLotCompositeId(
  lot: Pick<AuctionLotDto, "lot_id" | "item_id">,
  idx = 0,
): string {
  return `${lot.lot_id}:${lot.item_id || idx}`;
}

/** Builds a session-scoped composite draft key unified on `buildAuctionLotCompositeId` (`RC15-8C-P1-02`). */
export function auctionBidDraftKey(
  auctionId: string,
  lotOrId: string | Pick<AuctionLotDto, "lot_id" | "item_id">,
  idx = 0,
): string {
  const composite = typeof lotOrId === "string" ? lotOrId : buildAuctionLotCompositeId(lotOrId, idx);
  return `${auctionId}:${composite}`;
}

/** Builds a stable table-row key unified on `buildAuctionLotCompositeId` (`RC15-8C-P1-02`). */
export function auctionLotRowKey(
  auctionId: string,
  lot: Pick<AuctionLotDto, "lot_id" | "item_id">,
  idx = 0,
): string {
  return `${auctionId}:${buildAuctionLotCompositeId(lot, idx)}`;
}

/**
 * True strictly when the player has unclaimed auction items waiting at their current location (`IC-W15-M4-03`).
 * Replaces the broken heuristic that guessed from `data.auctions`.
 */
export function canCollectAuctionClaimBoxHere(
  view: Pick<AuctionDetailView, "claim_box_here_count"> | null,
): boolean {
  return view !== null && (view.claim_box_here_count ?? 0) > 0;
}

/**
 * True strictly when the auction session is `"open"` AND the player is standing at its venue (`RC15-8C-P1-02`).
 */
export function canEnterAuctionSession(
  session: Pick<AuctionSessionDto, "status" | "place_id">,
  playerLocationId: string | null,
): boolean {
  if (session.status.trim().toLowerCase() !== "open") return false;
  return playerLocationId !== null && playerLocationId.trim().length > 0 && playerLocationId === session.place_id;
}

/**
 * True strictly when the live lot accepts bids from the player (v1 Consignor Spectator lock
 * forbids self-bidding on a lot the player consigned).
 */
export function canBidOnAuctionLot(isLive: boolean, isPlayerConsigned: boolean): boolean {
  return isLive && !isPlayerConsigned;
}

/** Computes the next valid minimum bid matching v1 `bid_step(bid) = max(10, ceil(0.05 * bid))`. */
export function computeAuctionDefaultBid(lot: Pick<AuctionLotDto, "reserve_lt" | "current_bid_lt">): number {
  if (lot.current_bid_lt <= 0) return lot.reserve_lt;
  const minStep = Math.max(10, Math.ceil(lot.current_bid_lt * 0.05 - 1e-9));
  return Math.max(lot.reserve_lt, lot.current_bid_lt + minStep);
}

/** Builds the global Claim Box command (`auction_id: null`, `RC608-P1-36`). */
export function buildAuctionClaimBoxCommand(): { readonly kind: "collect_claim_box"; readonly auction_id: null } {
  return { kind: "collect_claim_box", auction_id: null };
}

/** Resolves authoritative appraised value (`appraised_lt > 0` preferred over `value_lt`, `RC16-8C-P1-01`). */
export function resolveConsignAppraisedValue(
  item: Pick<ItemCardDto, "value_lt" | "appraised_lt"> | null | undefined,
): number {
  if (item === null || item === undefined) return 0;
  if (typeof item.appraised_lt === "number" && Number.isFinite(item.appraised_lt) && item.appraised_lt > 0) {
    return item.appraised_lt;
  }
  return Number.isFinite(item.value_lt) && item.value_lt > 0 ? item.value_lt : 0;
}

/** Computes consignment escrow preview and `[fee, 10 * v_app]` reserve bounds (`RC16-8C-P1-01`, `auctions/mod.rs:158-172`). */
export function computeConsignBounds(
  item: Pick<ItemCardDto, "value_lt" | "appraised_lt"> | null | undefined,
  rawReserve: string,
): {
  readonly appraisedBase: number;
  readonly escrowPreviewLt: number;
  readonly maxReserveLt: number;
  readonly clampedReserve: number;
} {
  const parsedReserve = Math.floor(Number(rawReserve));
  const safeParsed = Number.isFinite(parsedReserve) ? parsedReserve : 100;
  const itemAppraised = resolveConsignAppraisedValue(item);
  const appraisedBase = itemAppraised > 0 ? itemAppraised : Math.max(100, safeParsed);
  const escrowPreviewLt = Math.max(1, Math.floor(appraisedBase * ESCROW_FEE_RATE));
  const maxReserveLt = Math.max(escrowPreviewLt, Math.floor(appraisedBase * 10));
  const clampedReserve = Math.max(escrowPreviewLt, Math.min(maxReserveLt, safeParsed));
  return { appraisedBase, escrowPreviewLt, maxReserveLt, clampedReserve };
}

/**
 * Computes effective minimum legal bid, honoring the reserve floor and all-in rule
 * (`bidding.rs:414-429`, `W21-11-02`):
 * - Opening bids (`!hasLeader` or `currentBid <= 0`) MUST meet `max(defaultBid, ceil(reserveLt))`
 *   — never allowing an illegal all-in below reserve.
 * - When an active leader exists (`hasLeader` and `currentBid > 0`) and
 *   `currentBid < floor(playerBalance) < minInt`, an exact all-in bid of `floor(playerBalance)` is legal.
 */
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
  // Opening bids (no leader or currentBid <= 0) never permit all-in below reserve.
  const leaderActive = (hasLeader ?? hasCurrentBid) && hasCurrentBid;
  if (
    leaderActive &&
    typeof playerBalance === "number" &&
    Number.isFinite(playerBalance)
  ) {
    const balFloor = Math.floor(playerBalance);
    if (balFloor > currentBid && balFloor < minInt) {
      return balFloor;
    }
  }
  return minInt;
}

/** Clamps and floors a raw bid draft to an integer Spirit Stone amount (`>= effectiveMin`, supporting legal all-in bids). */
export function sanitizeAuctionBidAmount(
  rawDraft: string | undefined,
  defaultBid: number,
  currentBid?: number,
  playerBalance?: number,
  reserveLt?: number,
  hasLeader?: boolean,
): number {
  const parsed = Number(rawDraft);
  const minInt = computeEffectiveAuctionMinBid(
    defaultBid,
    currentBid,
    playerBalance,
    reserveLt,
    hasLeader,
  );
  if (!Number.isFinite(parsed)) return minInt;
  return Math.max(minInt, Math.floor(parsed));
}
