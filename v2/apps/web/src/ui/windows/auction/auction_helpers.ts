/**
 * Verified painted asset paths and helpers for Grand Auction House (`auction/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero placeholder frames.
 */

import type { CSSProperties } from "react";
import type { AuctionLotDto } from "@ttd/bridge-types";
import { resolveItemIcon } from "../../components/index.js";

export const AUCTION_BELL_URL = "/assets/icons/ui/medallion_auction_bell.png";
export const AUCTION_BANNER_ID = "event_market";
export const AUCTION_LT_URL = "/assets/icons/hud/res_linh_thach.png";
export const AUCTION_WATCH_URL = "/assets/icons/ui/badge_watch_star.png";
export const AUCTION_SEAL_URL = "/assets/ui/ornaments/seal_vermilion.png";
export {
  ESCROW_FEE_RATE,
  auctionBidDraftKey,
  auctionLotRowKey,
  buildAuctionClaimBoxCommand,
  buildAuctionLotCompositeId,
  canBidOnAuctionLot,
  canCollectAuctionClaimBoxHere,
  canEnterAuctionSession,
  computeAuctionDefaultBid,
} from "./auction_logic.js";

/** Resolves a verified painted icon for any auction lot item. */
export function resolveAuctionLotIcon(lot: Pick<AuctionLotDto, "item_id" | "name" | "category">): string {
  return resolveItemIcon(lot.item_id ?? lot.name, lot.category);
}

/** Non-scrolling outer FX stage hosting `fxStageRef` (RC507-P1-10 / X01-11). */
export const AUCTION_STAGE_STYLE: CSSProperties = {
  position: "relative",
  height: "100%",
  overflow: "hidden",
};

/** Inner scrollable content wrapper inside `AUCTION_STAGE_STYLE`. */
export const AUCTION_SCROLL_STYLE: CSSProperties = {
  position: "relative",
  zIndex: 10,
  height: "100%",
  overflowY: "auto",
  overflowX: "hidden",
  padding: 14,
  display: "flex",
  flexDirection: "column",
  gap: 12,
};

export const AUCTION_LAYOUT_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "minmax(250px, 290px) minmax(0, 1fr)",
  gap: 12,
  alignItems: "start",
};

export const AUCTION_CARD_STYLE: CSSProperties = {
  padding: "8px 10px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-parchment-light)",
  color: "var(--ttd-ink-dark)",
  display: "flex",
  flexDirection: "column",
  gap: 6,
  fontSize: "var(--ttd-text-compact)",
};

export const AUCTION_SOCKET_STYLE: CSSProperties = {
  width: 44,
  height: 44,
  flexShrink: 0,
  borderRadius: 4,
  border: "1.5px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  overflow: "hidden",
  boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
};
