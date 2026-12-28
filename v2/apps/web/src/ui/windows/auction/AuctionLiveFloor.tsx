/**
 * 50/50 top Live Bidding Floor split matching v1 `auction_house.gd:2446-2531`.
 *
 * Left: `CURRENT LOT` card with 96×96 socket, Reserve/High Bid wells, inline
 * `▲ +Δ% Power · Set X/Y` & `Usable Fit / Collector / Fodder` pills, plus embedded
 * `<ItemCardView>` and equipped comparison block.
 * Right: `RIVAL BIDDERS` pane honoring Sealed Silk Screen anonymity (`Silk Screen #N`).
 *
 * Uses CSS custom properties from `rosewood.css` and Rosewood hover tooltips.
 */

import type { ItemCardDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { ItemCardView } from "../../components/ItemCardView.js";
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
import { computeEquippedComparison } from "../market/market_parity_helpers.js";
import {
  AUCTION_FLOOR_GRID_STYLE,
  AUCTION_LT_URL,
  AUCTION_SEAL_URL,
  AUCTION_SOCKET_STYLE,
  AUCTION_WATCH_URL,
  resolveAuctionLotIcon,
} from "./auction_helpers.js";
import {
  buildAuctionLotItemCard,
  resolveAuctionBidderDisplay,
  type ExtendedAuctionLotDto,
} from "./auction_logic.js";

export interface AuctionLiveFloorProps {
  readonly featuredLot: ExtendedAuctionLotDto | null;
  readonly featuredIndex: number;
  readonly totalLots: number;
  readonly equippedItems?: readonly ItemCardDto[];
  readonly playerId?: string | null;
  readonly sealedScreen?: boolean;
  readonly stoneMode: "plain" | "graded";
  readonly lang: UiLang;
}

function formatFitLabel(fit: string, lang: UiLang): string {
  const norm = fit.trim().toLowerCase();
  if (norm === "usable_fit") return uiText(lang, "Usable Fit", "Hợp dùng", "适用");
  if (norm === "collector") return uiText(lang, "Collector", "Sưu tầm", "收藏");
  if (norm === "fodder") return uiText(lang, "Fodder", "Phụ liệu", "材料");
  return humanizeSlug(fit);
}

/** Renders the 50/50 `CurrentLotCard` (with ItemCardView + compare + pills) + `RivalBiddersPane`. */
export function AuctionLiveFloor({
  featuredLot,
  featuredIndex,
  totalLots,
  equippedItems = [],
  playerId = null,
  sealedScreen = false,
  stoneMode,
  lang,
}: AuctionLiveFloorProps) {
  const lotCard = featuredLot !== null ? buildAuctionLotItemCard(featuredLot) : null;
  const comparison = lotCard !== null ? computeEquippedComparison(lotCard, equippedItems) : null;

  const powerDeltaPct =
    featuredLot !== null && typeof featuredLot.delta_power_pct === "number" && Number.isFinite(featuredLot.delta_power_pct)
      ? featuredLot.delta_power_pct
      : (comparison?.deltaPowerPct ?? null);
  const setProgress = featuredLot?.set_progress?.trim() ?? "";
  const matchedArts = featuredLot?.matched_arts_count ?? 0;

  const powerPillParts: string[] = [];
  if (powerDeltaPct !== null && Math.abs(powerDeltaPct) >= 0.05) {
    const arrow = powerDeltaPct > 0 ? "▲ +" : "▼ ";
    powerPillParts.push(`${arrow}${powerDeltaPct.toFixed(1)}% ${uiText(lang, "Power", "Chiến lực", "战力")}`);
  }
  if (setProgress.length > 0) {
    powerPillParts.push(`${uiText(lang, "Set", "Bộ", "套装")} ${setProgress}`);
  }
  if (powerPillParts.length === 0 && matchedArts > 0) {
    powerPillParts.push(`${matchedArts} ${uiText(lang, "Arts", "Công pháp", "神通")}`);
  }
  const powerPillText = powerPillParts.join(" · ");
  const powerIsPos = powerDeltaPct !== null ? powerDeltaPct >= 0.05 : powerPillParts.length > 0;
  const powerIsNeg = powerDeltaPct !== null && powerDeltaPct <= -0.05;

  const fitCode =
    featuredLot?.stage1_fit?.trim() ||
    (comparison !== null
      ? comparison.valueDeltaLt >= 0
        ? "usable_fit"
        : "collector"
      : "");

  const leaderDisplay =
    featuredLot !== null
      ? resolveAuctionBidderDisplay({
          bidderId: featuredLot.leader_id,
          bidderName: featuredLot.leader_name ?? null,
          playerId,
          sealedScreen,
          slotIndex: 0,
          lang,
        })
      : "—";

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
          <>
            <div style={{ display: "flex", gap: 12, alignItems: "flex-start", flexWrap: "wrap" }}>
              <div style={{ ...AUCTION_SOCKET_STYLE, width: 96, height: 96, borderWidth: 2 }}>
                <img src={resolveAuctionLotIcon(featuredLot)} alt={featuredLot.name} width={84} height={84} style={{ objectFit: "contain" }} />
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
                  {featuredLot.watched && <img src={AUCTION_WATCH_URL} alt="" aria-hidden="true" width={16} height={16} />}
                  {featuredLot.status === "sold" && <img src={AUCTION_SEAL_URL} alt="" aria-hidden="true" width={18} height={18} />}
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
                  {powerPillText.length > 0 && (
                    <span
                      data-testid="auction-lot-power-pill"
                      style={{
                        ...PILL_BADGE_STYLE,
                        backgroundColor: powerIsPos ? "var(--ttd-delta-good-bg)" : powerIsNeg ? "var(--ttd-delta-bad-bg)" : "var(--ttd-lacquer-bg)",
                        borderColor: powerIsPos ? "var(--ttd-delta-pos)" : powerIsNeg ? "var(--ttd-delta-neg)" : "var(--ttd-brass-bright)",
                        color: powerIsPos ? "var(--ttd-delta-pos)" : powerIsNeg ? "var(--ttd-delta-neg)" : "var(--ttd-gold-text)",
                        fontWeight: 700,
                      }}
                    >
                      {powerPillText}
                    </span>
                  )}
                  {fitCode.length > 0 && (
                    <span
                      data-testid="auction-lot-fit-pill"
                      style={{
                        ...PILL_BADGE_STYLE,
                        backgroundColor: fitCode === "usable_fit" ? "var(--ttd-delta-good-bg)" : "var(--ttd-parchment-well)",
                        borderColor: fitCode === "usable_fit" ? "var(--ttd-delta-pos)" : "var(--ttd-brass-dim)",
                        color: fitCode === "usable_fit" ? "var(--ttd-delta-pos)" : "var(--ttd-ink-gilt)",
                        fontWeight: 700,
                      }}
                    >
                      {formatFitLabel(fitCode, lang)}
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

            {lotCard !== null && (
              <div style={{ display: "flex", flexDirection: "column", gap: 6, borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 6 }} data-testid="auction-lot-item-inspector">
                {comparison !== null && (
                  <div
                    data-testid="auction-lot-equipped-compare"
                    style={{
                      padding: "5px 8px",
                      borderRadius: 2,
                      border: "1px solid var(--ttd-brass-dim)",
                      backgroundColor: "var(--ttd-parchment-well)",
                      fontSize: "var(--ttd-text-xs)",
                      fontVariantNumeric: "tabular-nums",
                    }}
                  >
                    <strong>{uiText(lang, "vs Equipped", "So đang dùng", "对比已装备")}: {comparison.equippedName}</strong>{" "}
                    <span style={{ color: comparison.valueDeltaLt >= 0 ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)", fontWeight: 700 }}>
                      ({comparison.valueDeltaLt >= 0 ? "+" : ""}{formatLt(comparison.valueDeltaLt, lang, stoneMode)}
                      {comparison.deltaPowerPct !== null ? ` · ${comparison.deltaPowerPct >= 0 ? "+" : ""}${comparison.deltaPowerPct}%` : ""})
                    </span>
                  </div>
                )}
                <ItemCardView item={lotCard} lang={lang} disableTooltip />
              </div>
            )}
          </>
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
                {leaderDisplay}
              </strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
                {sealedScreen
                  ? uiText(lang, "Veiled High Bidder (Silk Screen)", "Người dẫn đầu ẩn danh (Màn Lụa)", "匿名领先者（纱幕）")
                  : uiText(lang, "Current High Bidder", "Người dẫn đầu hiện tại", "当前领先出价人")}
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
          {sealedScreen
            ? uiText(lang, "Sealed Silk Screen active — rival identities remain concealed during bidding.", "Màn Lụa ẩn danh đang bật — danh tính đối thủ được giữ kín khi đấu giá.", "纱幕匿名生效中——竞价期间各方身份均保密。")
            : uiText(lang, "Awaiting rival bids from the auction floor.", "Đang chờ các đối thủ trong hội trường ra giá.", "静候会场诸位竞拍者出价。")}
        </div>
      </section>
    </div>
  );
}
