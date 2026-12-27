/**
 * Full-width A5 `AuctionBidConsole` matching v1 `auction_house.gd:1200-1450` (`V13` A4, `W21-11-02`).
 *
 * Strictly enforces **<= 1** antique-gold `.ttd-btn-gold` primary CTA (`Bid Min`) and
 * **zero** cinnabar red buttons across the entire Auction House screen.
 */

import type { ReactNode } from "react";
import {
  formatLt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import type { ExtendedAuctionLotDto } from "./AuctionLiveStage.js";

export interface AuctionBidConsoleProps {
  readonly lot: ExtendedAuctionLotDto | null;
  readonly minBidVal: number;
  readonly playerBalance?: number;
  readonly reservedFeeLt: number;
  readonly cannotAffordMin?: boolean;
  readonly stoneMode: "plain" | "graded";
  readonly actionsSlot: ReactNode;
  readonly lang: UiLang;
}

/** Renders the single active-lot bidding console wrapping its caller-supplied action row. */
export function AuctionBidConsole({
  lot,
  minBidVal,
  playerBalance,
  reservedFeeLt,
  cannotAffordMin = false,
  stoneMode,
  actionsSlot,
  lang,
}: AuctionBidConsoleProps) {
  if (lot === null) return null;

  const escrowVal = Math.abs(reservedFeeLt) < 0.005 ? 0 : reservedFeeLt;
  const isOpeningBid = lot.current_bid_lt <= 0;

  return (
    <section
      className="ttd-v1-inset"
      style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 7 }}
      data-testid="auction-bid-console"
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 10,
          flexWrap: "wrap",
          fontSize: "var(--ttd-text-compact)",
          fontVariantNumeric: "tabular-nums",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 14, flexWrap: "wrap" }}>
          <span>
            <span style={{ color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Current Bid:", "Giá hiện tại:", "当前价：")}</span>{" "}
            <strong style={{ color: "var(--ttd-ink-dark)" }}>{formatLt(lot.current_bid_lt, lang, stoneMode)}</strong>
          </span>
          <span>
            <span style={{ color: "var(--ttd-ink-sepia)" }}>
              {isOpeningBid
                ? uiText(lang, "Opening Reserve:", "Giá sàn mở:", "起拍底价：")
                : uiText(lang, "Next Min (+5%):", "Tối thiểu (+5%):", "最低加价 (+5%)：")}
            </span>{" "}
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(minBidVal, lang, stoneMode)}</strong>
          </span>
          <span>
            <span style={{ color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Leader:", "Dẫn đầu:", "领先：")}</span>{" "}
            <strong>{lot.leader_id !== null ? (lot.leader_name?.trim() || lot.leader_id) : "—"}</strong>
          </span>
        </div>

        {typeof playerBalance === "number" && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
            {uiText(lang, "Spendable:", "Khả dụng:", "可用：")} {formatLt(playerBalance, lang, stoneMode)} · {uiText(lang, "Escrow:", "Cọc:", "托管：")} {formatLt(escrowVal, lang, stoneMode)}
          </div>
        )}
      </div>

      {cannotAffordMin && (
        <div
          style={{
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
            color: "var(--ttd-cinnabar-light)",
          }}
          data-testid="auction-reserve-shortfall"
        >
          {isOpeningBid
            ? uiText(
                lang,
                `Requires ${formatLt(minBidVal, lang, stoneMode)} reserve`,
                `Cần đủ ${formatLt(minBidVal, lang, stoneMode)} giá sàn`,
                `需满足 ${formatLt(minBidVal, lang, stoneMode)} 起拍价`,
              )
            : uiText(
                lang,
                `Requires ${formatLt(minBidVal, lang, stoneMode)} to bid`,
                `Cần tối thiểu ${formatLt(minBidVal, lang, stoneMode)} để đấu giá`,
                `需至少 ${formatLt(minBidVal, lang, stoneMode)} 方可出价`,
              )}
        </div>
      )}

      {actionsSlot}
    </section>
  );
}
