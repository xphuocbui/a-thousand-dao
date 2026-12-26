/**
 * Pure auction key, default-bid, venue-entry, claim-box, and command helpers extracted from
 * `auction_helpers.ts` so they run directly in zero-DOM unit tests (`RC608-P1-36`, `RC15-8C-P1-02`).
 */

import type { AuctionDetailView, AuctionLotDto, AuctionSessionDto } from "@ttd/bridge-types";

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
