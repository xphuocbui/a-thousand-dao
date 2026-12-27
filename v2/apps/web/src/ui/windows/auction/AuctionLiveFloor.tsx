/**
 * 50/50 top Live Bidding Floor split matching v1 `auction_house.gd:895-1200` (`V13` A3/A7).
 *
 * Left: `CURRENT LOT` card with 96×96 dark socket, Reserve/High Bid wells, & status badges.
 * Right: `RIVAL BIDDERS` pane rendering an honest empty note when `AuctionDetailView.bidders`
 * is not emitted by the server (zero fabricated rival entries).
 */

import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  AUCTION_FLOOR_GRID_STYLE,
  AUCTION_LT_URL,
  AUCTION_SEAL_URL,
  AUCTION_SOCKET_STYLE,
  AUCTION_WATCH_URL,
  resolveAuctionLotIcon,
} from "./auction_helpers.js";
import type { ExtendedAuctionLotDto } from "./AuctionLiveStage.js";

export interface AuctionLiveFloorProps {
  readonly featuredLot: ExtendedAuctionLotDto | null;
  readonly featuredIndex: number;
  readonly totalLots: number;
  readonly stoneMode: "plain" | "graded";
  readonly lang: UiLang;
}

/** Renders the 50/50 `CurrentLotCard` + `RivalBiddersPane` bidding showcase. */
export function AuctionLiveFloor({
  featuredLot,
  featuredIndex,
  totalLots,
  stoneMode,
  lang,
}: AuctionLiveFloorProps) {
  return (
    <div style={AUCTION_FLOOR_GRID_STYLE}>
      <section
        className="ttd-v1-inset"
        style={{ padding: 10, display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}
        data-testid="auction-live-stage"
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-small)",
              letterSpacing: "0.05em",
              textTransform: "uppercase",
              color: "var(--ttd-ink-gilt)",
              whiteSpace: "nowrap",
            }}
          >
            {featuredLot !== null && featuredIndex >= 0
              ? uiText(lang, `Current Lot (${featuredIndex + 1}/${totalLots})`, `Lô Hiện Tại (${featuredIndex + 1}/${totalLots})`, `当前拍品 (${featuredIndex + 1}/${totalLots})`)
              : uiText(lang, "Current Lot", "Lô Hiện Tại", "当前拍品")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        </div>

        {featuredLot === null ? (
          <div style={{ padding: "18px 8px", textAlign: "center", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="auction-lots-empty">
            {uiText(lang, "No open lots in the selected session.", "Phiên hiện tại chưa có lô hàng nào.", "当前场次暂无拍品。")}
          </div>
        ) : (
          <div style={{ display: "flex", gap: 12, alignItems: "flex-start", flexWrap: "wrap" }}>
            <div style={{ ...AUCTION_SOCKET_STYLE, width: 96, height: 96, borderWidth: 2 }}>
              <img
                src={resolveAuctionLotIcon(featuredLot)}
                alt={featuredLot.name}
                width={84}
                height={84}
                style={{ objectFit: "contain" }}
              />
            </div>

            <div style={{ flex: 1, minWidth: 180, display: "flex", flexDirection: "column", gap: 6 }}>
              <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                <strong
                  style={{
                    fontFamily: "var(--ttd-font-heading)",
                    fontSize: "var(--ttd-text-heading)",
                    color: "var(--ttd-ink-dark)",
                    lineHeight: 1.15,
                  }}
                >
                  {featuredLot.name}
                </strong>
                {featuredLot.watched && (
                  <img src={AUCTION_WATCH_URL} alt="" aria-hidden="true" width={16} height={16} />
                )}
                {featuredLot.status === "sold" && (
                  <img src={AUCTION_SEAL_URL} alt="" aria-hidden="true" width={18} height={18} />
                )}
              </div>

              <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-dark)" }}>
                  {humanizeSlug(featuredLot.category)}
                </span>
                <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-gilt)" }}>
                  {humanizeSlug(featuredLot.status)}
                </span>
                {featuredLot.is_player_consigned && (
                  <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-row-paper-sel)", color: "var(--ttd-ink-gilt)" }}>
                    {uiText(lang, "Your Consignment", "Lô ký gửi của bạn", "本人寄售")}
                  </span>
                )}
              </div>

              <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
                <div style={{ ...KPI_BOX_STYLE, backgroundColor: "var(--ttd-parchment-base)" }}>
                  <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>
                    {uiText(lang, "Reserve", "Giá sàn", "起拍价")}
                  </span>
                  <span style={{ ...KPI_VALUE_STYLE, color: "var(--ttd-ink-dark)" }}>
                    {formatLt(featuredLot.reserve_lt, lang, stoneMode)}
                  </span>
                </div>
                <div style={{ ...KPI_BOX_STYLE, backgroundColor: "var(--ttd-parchment-base)" }}>
                  <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)", display: "inline-flex", alignItems: "center", gap: 3 }}>
                    <img src={AUCTION_LT_URL} alt="" aria-hidden="true" width={11} height={11} />
                    {uiText(lang, "High Bid", "Giá cao nhất", "当前最高")}
                  </span>
                  <span style={{ ...KPI_VALUE_STYLE, color: "var(--ttd-ink-link)" }}>
                    {formatLt(featuredLot.current_bid_lt, lang, stoneMode)}
                  </span>
                </div>
              </div>
            </div>
          </div>
        )}
      </section>

      <section
        className="ttd-v1-inset"
        style={{ padding: 10, display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}
        data-testid="auction-rival-bidders-pane"
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-small)",
              letterSpacing: "0.05em",
              textTransform: "uppercase",
              color: "var(--ttd-ink-gilt)",
              whiteSpace: "nowrap",
            }}
          >
            {uiText(lang, "Rival Bidders", "Đối Thủ Đấu Giá", "竞拍对手")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        </div>

        {featuredLot !== null && featuredLot.leader_id !== null ? (
          <div
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 8,
              padding: "7px 9px",
              borderRadius: 2,
              border: "1.5px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-row-paper-sel)",
            }}
          >
            <div style={{ display: "flex", flexDirection: "column", gap: 2, minWidth: 0 }}>
              <strong
                data-testid={`auction-lot-leader-${featuredLot.lot_id}`}
                style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}
              >
                {featuredLot.leader_name?.trim() || featuredLot.leader_id}
              </strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
                {uiText(lang, "Current High Bidder", "Người dẫn đầu hiện tại", "当前领先出价人")}
              </span>
            </div>
            <span
              style={{
                padding: "2px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-line)",
                backgroundColor: "var(--ttd-lacquer-bg)",
                color: "var(--ttd-gold-tab)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
              }}
            >
              {uiText(lang, "LEADING", "DẪN ĐẦU", "领先")}
            </span>
          </div>
        ) : (
          <div style={{ padding: "8px 9px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "No leading bidder recorded on this lot yet.", "Chưa có ai đặt giá dẫn đầu lô này.", "此拍品尚无领先出价人。")}
          </div>
        )}

        <div style={{ marginTop: "auto", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)", fontStyle: "italic" }}>
          {uiText(
            lang,
            "Awaiting rival bids from the auction floor.",
            "Đang chờ các đối thủ trong hội trường ra giá.",
            "静候会场诸位竞拍者出价。",
          )}
        </div>
      </section>
    </div>
  );
}
