/**
 * Pure Wave 5B `T-041` auction helpers: leader self-bid check, jump-bid preview,
 * multi-lot `skip_to_next_starred` & per-lot watch commands, and EN/VI/ZH bid-log LT parsing.
 *
 * Zero DOM dependencies — runs directly in Node unit tests.
 */

import type { AuctionLotDto } from "@ttd/bridge-types";
import {
  buildAuctionLotCompositeId,
  computeAuctionBidStep,
  type AuctionBidLogEntry,
} from "./auction_logic.js";

/** True when the active player is currently the leading bidder on `lot` (`T-041`). */
export function isPlayerAuctionLeader(
  lot: Pick<AuctionLotDto, "leader_id"> | null | undefined,
  playerId: string | null | undefined,
): boolean {
  if (lot === null || lot === undefined) return false;
  const pid = playerId?.trim() ?? "";
  const lid = lot.leader_id?.trim() ?? "";
  return pid.length > 0 && lid.length > 0 && pid === lid;
}

/** Exact v1/Rust jump-bid target amount (`sim-world/src/auctions/bidding.rs:58-66`). */
export function computeAuctionJumpBidAmount(
  lot: Pick<AuctionLotDto, "reserve_lt" | "current_bid_lt" | "leader_id">,
  jumpPct: number,
): number {
  const safePct = Number.isFinite(jumpPct) ? Math.max(0, jumpPct) : 0;
  const reserve = Math.max(1, Math.ceil(lot.reserve_lt - 1e-9));
  const hasLeader = lot.leader_id !== null && lot.leader_id.trim().length > 0 && lot.current_bid_lt > 0;
  if (!hasLeader) {
    return Math.max(reserve, Math.ceil(reserve * (1 + safePct) - 1e-9));
  }
  const cur = Math.max(0, Math.round(lot.current_bid_lt));
  const minRaise = cur + computeAuctionBidStep(cur);
  const boosted = Math.ceil(cur * (1 + safePct) - 1e-9);
  return Math.max(minRaise, boosted);
}

/** True when `lot` is individually starred, isolating session-level watch from per-lot stars (`RC-W5B4A-07`). */
export function isAuctionLotStarred(
  lot: Pick<AuctionLotDto, "watched">,
  compositeId: string,
  starredIds: ReadonlySet<string>,
  sessionWatched = false,
): boolean {
  return starredIds.has(compositeId) || (!sessionWatched && lot.watched === true);
}

/** Collects all upcoming starred `lot_id`s strictly after `currentIndex` for multi-lot `skip_to_next_starred`. */
export function collectUpcomingStarredLotIds(
  lots: readonly AuctionLotDto[],
  currentIndex: number,
  starredCompositeIds: ReadonlySet<string>,
  sessionWatched = false,
): string[] {
  const out: string[] = [];
  for (let i = Math.max(0, currentIndex + 1); i < lots.length; i += 1) {
    const lot = lots[i];
    if (lot === undefined || lot.status === "sold" || lot.status === "unsold") continue;
    const comp = buildAuctionLotCompositeId(lot, i);
    if (isAuctionLotStarred(lot, comp, starredCompositeIds, sessionWatched) && !out.includes(lot.lot_id)) {
      out.push(lot.lot_id);
    }
  }
  return out;
}

/** Builds the canonical multi-lot `skip_to_next_starred` command (`T-041`). */
export function buildSkipToNextStarredCommand(
  auctionId: string,
  starredLotIds: readonly string[],
) {
  return {
    kind: "auction_extra_op" as const,
    op: "skip_to_next_starred" as const,
    auction_id: auctionId,
    lot_id: starredLotIds.length > 0 ? starredLotIds.join(",") : null,
    bid_lt: null,
  };
}

/** Builds per-lot watch toggle command (`watch_auction` with explicit `lot_id` + `watch`, `T-041`). */
export function buildWatchLotCommand(auctionId: string, lotId: string, watch: boolean) {
  return {
    kind: "auction_extra_op" as const,
    op: "watch_auction" as const,
    auction_id: auctionId,
    lot_id: lotId,
    bid_lt: null,
    watch,
  };
}

const LOCALE_LT_TOKEN_RE =
  /(\d{1,3}(?:[.,]\d{3})+|\d+(?:[.,]\d+)?)\s*(万)?\s*(?:lt\b|linh\s*th[aạ]ch|spirit\s*stones?|灵石)/iu;

/** Parses a localized (`en` / `vi` / `zh_CN`) Linh Thạch number token into an integer LT value (`T-041`, `RC-W5B4A-06`). */
export function parseAuctionBidLogAmountLt(line: string): number {
  const m = LOCALE_LT_TOKEN_RE.exec(line);
  if (m === null) return 0;
  const raw = (m[1] ?? "").trim();
  const isWan = m[2] === "万";
  if (raw.length === 0) return 0;
  let normalized: string;
  if (/^\d{1,3}(?:\.\d{3})+$/.test(raw)) {
    normalized = raw.replace(/\./g, "");
  } else if (/^\d{1,3}(?:,\d{3})+$/.test(raw)) {
    normalized = raw.replace(/,/g, "");
  } else if (raw.includes(",") && !raw.includes(".")) {
    normalized = raw.replace(",", ".");
  } else {
    normalized = raw.replace(/,/g, "");
  }
  const num = Number(normalized);
  if (!Number.isFinite(num) || num <= 0) return 0;
  return Math.round(isWan ? num * 10_000 : num);
}

/** Parses a raw localized (`en` / `vi` / `zh_CN`) `live_log` string into an `AuctionBidLogEntry` (`T-041`). */
export function parseAuctionBidLogLine(line: string, index: number): AuctionBidLogEntry {
  return {
    bidder_id: "",
    amount: parseAuctionBidLogAmountLt(line),
    raw_text: line,
    opening: index === 0 || /opening|mở\s*màn|起拍/iu.test(line),
    all_in: /all[- ]?in|tất\s*tay|全押/iu.test(line),
    spite_bid: /spite|malice|trả\s*đũa|ác\s*ý|恶意/iu.test(line),
  };
}
