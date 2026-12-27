/**
 * Verified painted asset paths and helpers for Grand Auction House (`auction/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero placeholder frames.
 */

import type { CSSProperties } from "react";
import type { AuctionLotDto } from "@ttd/bridge-types";
import { resolveItemIcon } from "../../components/index.js";

export const AUCTION_BELL_URL = "/assets/icons/ui/medallion_auction_bell.png";
/** Kept exported for legacy contract checks. Not rendered in v1 Auction chrome (eliminates 0.51-blur stretch). */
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

const OPAQUE_ENTITY_ID_RE = /^i\d+$/i;

/** Resolves a verified painted icon for any auction lot item. */
export function resolveAuctionLotIcon(lot: Pick<AuctionLotDto, "item_id" | "name" | "category">): string {
  const rawId = lot.item_id?.trim() ?? "";
  const key = rawId.length === 0 || OPAQUE_ENTITY_ID_RE.test(rawId) ? lot.name : rawId;
  return resolveItemIcon(key, lot.category);
}

/** Non-scrolling outer FX stage inside `<FullScreenParchmentShell columnWidth={1200}>`. */
export const AUCTION_STAGE_STYLE: CSSProperties = {
  position: "relative",
  height: "100%",
  display: "flex",
  flexDirection: "column",
  gap: 8,
  minHeight: 0,
  overflow: "hidden",
};

/** Inner scrollable content wrapper inside `AUCTION_STAGE_STYLE`. */
export const AUCTION_SCROLL_STYLE: CSSProperties = {
  position: "relative",
  zIndex: 10,
  flex: 1,
  minHeight: 0,
  overflowY: "auto",
  overflowX: "hidden",
  display: "flex",
  flexDirection: "column",
  gap: 8,
};

export const AUCTION_FLOOR_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
  gap: 10,
  alignItems: "stretch",
};

export const AUCTION_CARD_STYLE: CSSProperties = {
  padding: "7px 9px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-row-paper)",
  color: "var(--ttd-ink-dark)",
  display: "flex",
  flexDirection: "column",
  gap: 5,
  fontSize: "var(--ttd-text-compact)",
};

export const AUCTION_SOCKET_STYLE: CSSProperties = {
  width: 44,
  height: 44,
  flexShrink: 0,
  borderRadius: 2,
  border: "1.5px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  overflow: "hidden",
  boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
};

/** Visually dims disabled auction floor controls (`opacity: 0.52`, recessed dark rosewood, `LP-03` P2). */
export const AUCTION_DISABLED_CONTROL_STYLE: CSSProperties = {
  opacity: 0.52,
  backgroundColor: "var(--ttd-lacquer-deep)",
  borderColor: "var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  cursor: "not-allowed",
};
