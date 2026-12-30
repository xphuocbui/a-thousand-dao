/**
 * Collapsible Newest-First Lot Bidding Log matching v1 `auction_house.gd:1902-1965`.
 *
 * Uses CSS custom properties from `rosewood.css` and painted `<InlineSymbol>` badges.
 */

import { useState } from "react";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { formatLt, uiText, type UiLang } from "../../components/index.js";
import { AUCTION_LT_URL } from "./auction_helpers.js";
import { resolveAuctionBidderDisplay, type AuctionBidLogEntry } from "./auction_logic.js";

export interface AuctionBidLogSectionProps {
  readonly entries: readonly AuctionBidLogEntry[];
  readonly playerId: string | null;
  readonly sealedScreen: boolean;
  readonly stoneMode: "plain" | "graded";
  readonly lang: UiLang;
  readonly defaultExpanded?: boolean;
}

/** Renders the collapsible newest-first auction bidding log. */
export function AuctionBidLogSection({
  entries,
  playerId,
  sealedScreen,
  stoneMode,
  lang,
  defaultExpanded = false,
}: AuctionBidLogSectionProps) {
  const [expanded, setExpanded] = useState(defaultExpanded);
  const newestFirst = [...entries].reverse();

  return (
    <section
      className="ttd-v1-inset"
      data-testid="auction-bid-log-section"
      style={{ padding: "7px 10px", display: "flex", flexDirection: "column", gap: 6 }}
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flex: 1 }}>
          <img src="/assets/icons/ui/win_news.png" alt="" width={16} height={16} style={{ objectFit: "contain" }} />
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-small)",
              letterSpacing: "0.04em",
              textTransform: "uppercase",
              color: "var(--ttd-ink-gilt)",
            }}
          >
            {uiText(lang, `Lot Bidding Log (${entries.length})`, `Nhật Ký Trả Giá (${entries.length})`, `竞价记录 (${entries.length})`)}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        </div>
        <button
          type="button"
          className="ttd-wood-btn"
          aria-expanded={expanded}
          data-testid="btn-auction-bid-log-toggle"
          style={{ minHeight: 28 }}
          onClick={() => setExpanded((v) => !v)}
        >
          {expanded
            ? uiText(lang, "Close", "Đóng", "收起")
            : uiText(lang, "Open", "Mở", "展开")}
        </button>
      </div>

      {expanded && (
        entries.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontStyle: "italic" }}>
            {uiText(lang, "No bids placed yet on this lot.", "Chưa có lượt trả giá nào cho lô này.", "此拍品暂无出价记录。")}
          </div>
        ) : (
          <div
            data-testid="auction-bid-log-rows"
            style={{
              display: "flex",
              flexDirection: "column",
              gap: 3,
              maxHeight: 112,
              overflowY: "auto",
              fontSize: "var(--ttd-text-small)",
              fontVariantNumeric: "tabular-nums",
            }}
          >
            {newestFirst.map((entry, idx) => {
              const origIndex = entries.length - 1 - idx;
              const who = resolveAuctionBidderDisplay({
                bidderId: entry.bidder_id,
                bidderName: entry.bidder_name ?? null,
                playerId,
                sealedScreen,
                slotIndex: origIndex,
                lang,
              });
              const isSpite = entry.spite_bid === true;
              if (typeof entry.raw_text === "string" && entry.raw_text.length > 0) {
                return (
                  <div
                    key={`bid-log-raw-${origIndex}`}
                    data-testid={isSpite ? `auction-spite-log-row-${origIndex}` : `auction-bid-log-row-${origIndex}`}
                    data-parsed-amount={entry.amount > 0 ? String(entry.amount) : undefined}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 5,
                      flexWrap: "wrap",
                      color: isSpite ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)",
                      fontWeight: isSpite ? 700 : 400,
                    }}
                  >
                    <span>• {entry.raw_text}</span>
                    {entry.amount > 0 && (
                      <span
                        data-testid={`auction-bid-log-lt-${origIndex}`}
                        style={{ display: "inline-flex", alignItems: "center", gap: 3, fontWeight: 700, color: "var(--ttd-ink-gilt)" }}
                      >
                        <img src={AUCTION_LT_URL} alt="" width={12} height={12} style={{ objectFit: "contain" }} />
                        {formatLt(entry.amount, lang, stoneMode)}
                      </span>
                    )}
                    {isSpite && (
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 700 }}>
                        [{uiText(lang, "Rival Spite Bid!", "Đối thủ trả đũa!", "宿敌恶意抬价！")}]
                      </span>
                    )}
                  </div>
                );
              }
              return (
                <div
                  key={`bid-log-${origIndex}-${entry.amount}`}
                  data-testid={isSpite ? `auction-spite-log-row-${origIndex}` : `auction-bid-log-row-${origIndex}`}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 5,
                    color: isSpite ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)",
                    fontWeight: isSpite ? 700 : 400,
                  }}
                >
                  <span>• {who} {uiText(lang, "bid", "trả", "出价")}</span>
                  <img src={AUCTION_LT_URL} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                  <strong>{formatLt(entry.amount, lang, stoneMode)}</strong>
                  {entry.all_in === true && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                      [{uiText(lang, "All-In", "Tất tay", "全押")}]
                    </span>
                  )}
                  {(entry.opening === true || origIndex === 0) && entry.all_in !== true && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
                      [{uiText(lang, "Opening", "Mở màn", "起拍")}]
                    </span>
                  )}
                  {isSpite && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 700 }}>
                      [{uiText(lang, "Rival Spite Bid!", "Đối thủ trả đũa!", "宿敌恶意抬价！")}]
                    </span>
                  )}
                </div>
              );
            })}
          </div>
        )
      )}
    </section>
  );
}
