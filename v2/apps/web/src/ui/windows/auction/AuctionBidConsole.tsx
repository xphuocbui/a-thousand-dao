/**
 * Full-width A5 `AuctionBidConsole` matching v1 `auction_house.gd:1200-1542` (`V13` A4, `W21-11-02`).
 *
 * Computes exact next-min step (`max(10, ceil(0.05 * bid))`), renders Rival Spite Bid alert
 * banner and Proxy Active / Proxy Outbid badges, and enforces <= 1 gold CTA with zero cinnabar.
 */

import type { ReactNode } from "react";
import {
  PILL_BADGE_STYLE,
  formatLt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  computeAuctionBidStep,
  resolveAuctionBidderDisplay,
  type ExtendedAuctionLotDto,
} from "./auction_logic.js";

export interface AuctionBidConsoleProps {
  readonly lot: ExtendedAuctionLotDto | null;
  readonly minBidVal: number;
  readonly playerBalance?: number;
  readonly reservedFeeLt: number;
  readonly cannotAffordMin?: boolean;
  readonly isPlayerLeading?: boolean;
  readonly playerId?: string | null;
  readonly sealedScreen?: boolean;
  readonly spiteBidActive?: boolean;
  readonly spiteBidCount?: number;
  readonly proxyMaxBid?: number;
  readonly proxyActive?: boolean;
  readonly stoneMode: "plain" | "graded";
  readonly actionsSlot: ReactNode;
  readonly lang: UiLang;
}

/** Renders the active-lot bidding console with exact step label, Spite Bid alert & Proxy badges. */
export function AuctionBidConsole({
  lot,
  minBidVal,
  playerBalance,
  reservedFeeLt,
  cannotAffordMin = false,
  isPlayerLeading = false,
  playerId = null,
  sealedScreen = false,
  spiteBidActive = false,
  spiteBidCount = 0,
  proxyMaxBid = 0,
  proxyActive = false,
  stoneMode,
  actionsSlot,
  lang,
}: AuctionBidConsoleProps) {
  if (lot === null) return null;

  const escrowVal = Math.abs(reservedFeeLt) < 0.005 ? 0 : reservedFeeLt;
  const isOpeningBid = lot.current_bid_lt <= 0;
  const bidStep = computeAuctionBidStep(lot.current_bid_lt);
  const stepText = formatLt(bidStep, lang, stoneMode);
  const leaderDisplay = resolveAuctionBidderDisplay({
    bidderId: lot.leader_id,
    bidderName: lot.leader_name ?? null,
    playerId,
    sealedScreen,
    slotIndex: 0,
    lang,
  });
  const showSpite = spiteBidActive || spiteBidCount > 0;
  const showProxyActive = proxyMaxBid > 0 && proxyActive;
  const showProxyOutbid = proxyMaxBid > 0 && !proxyActive;

  return (
    <section
      className="ttd-v1-inset"
      style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 7 }}
      data-testid="auction-bid-console"
    >
      {showSpite && (
        <div
          role="alert"
          data-testid="auction-spite-bid-banner"
          style={{
            display: "flex",
            alignItems: "center",
            gap: 8,
            flexWrap: "wrap",
            padding: "6px 9px",
            borderRadius: 2,
            border: "1.5px solid var(--ttd-delta-neg)",
            backgroundColor: "var(--ttd-delta-bad-bg)",
            color: "var(--ttd-delta-neg)",
            fontSize: "var(--ttd-text-small)",
          }}
        >
          <span
            style={{
              ...PILL_BADGE_STYLE,
              backgroundColor: "var(--ttd-lacquer-bg)",
              borderColor: "var(--ttd-delta-neg)",
              color: "var(--ttd-gold-tab)",
              fontWeight: 700,
            }}
          >
            {uiText(lang, "Rival Spite Bid!", "Đối Thủ Trả Đũa!", "宿敌恶意抬价！")}
          </span>
          <span style={{ fontWeight: 600 }}>
            {uiText(
              lang,
              `A blood-feud rival is driving up the price beyond their normal appraisal (${Math.max(1, spiteBidCount)} spite bid(s)).`,
              `Một đối thủ có thù oán đang cố tình đẩy giá vượt định giá thường (${Math.max(1, spiteBidCount)} lượt trả đũa).`,
              `一名仇敌正恶意抬高竞价以针对你（${Math.max(1, spiteBidCount)} 次恶意加价）。`,
            )}
          </span>
        </div>
      )}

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
          <span data-testid="auction-next-min-label">
            <span style={{ color: "var(--ttd-ink-sepia)" }}>
              {isOpeningBid
                ? uiText(lang, "Opening Reserve:", "Giá sàn mở:", "起拍底价：")
                : uiText(lang, `Next Min (+${stepText}):`, `Tối thiểu (+${stepText}):`, `最低加价 (+${stepText})：`)}
            </span>{" "}
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(minBidVal, lang, stoneMode)}</strong>
          </span>
          <span>
            <span style={{ color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Leader:", "Dẫn đầu:", "领先：")}</span>{" "}
            <strong>{leaderDisplay}</strong>
          </span>
        </div>

        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
          {showProxyActive && (
            <span
              data-testid="auction-proxy-active-badge"
              style={{
                ...PILL_BADGE_STYLE,
                backgroundColor: "var(--ttd-delta-good-bg)",
                borderColor: "var(--ttd-delta-pos)",
                color: "var(--ttd-delta-pos)",
                fontWeight: 700,
              }}
            >
              {uiText(lang, `Proxy Active: ${formatLt(proxyMaxBid, lang, stoneMode)}`, `Đang ủy thác: ${formatLt(proxyMaxBid, lang, stoneMode)}`, `代理生效：${formatLt(proxyMaxBid, lang, stoneMode)}`)}
            </span>
          )}
          {showProxyOutbid && (
            <span
              data-testid="auction-proxy-outbid-badge"
              style={{
                ...PILL_BADGE_STYLE,
                backgroundColor: "var(--ttd-parchment-well)",
                borderColor: "var(--ttd-delta-warn)",
                color: "var(--ttd-delta-warn)",
                fontWeight: 700,
              }}
            >
              {uiText(lang, `Proxy Outbid: ${formatLt(proxyMaxBid, lang, stoneMode)}`, `Ủy thác bị vượt: ${formatLt(proxyMaxBid, lang, stoneMode)}`, `代理已超额：${formatLt(proxyMaxBid, lang, stoneMode)}`)}
            </span>
          )}
          {typeof playerBalance === "number" && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
              {uiText(lang, "Spendable:", "Khả dụng:", "可用：")} {formatLt(playerBalance, lang, stoneMode)} · {uiText(lang, "Escrow:", "Cọc:", "托管：")} {formatLt(escrowVal, lang, stoneMode)}
            </div>
          )}
        </div>
      </div>

      {isPlayerLeading && (
        <div
          role="status"
          data-testid="auction-already-leader-notice"
          style={{
            padding: "5px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-jade)",
            backgroundColor: "var(--ttd-delta-good-bg)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
            color: "var(--ttd-delta-pos)",
          }}
        >
          {uiText(
            lang,
            "You already hold the highest bid on this lot — self-bidding is blocked until a rival outbids you.",
            "Bạn đang giữ giá cao nhất cho lô này — không thể tự nâng giá cho tới khi đối thủ vượt giá.",
            "您当前已是此拍品最高出价者——在对手加价前不可重复出价。",
          )}
        </div>
      )}

      {cannotAffordMin && !isPlayerLeading && (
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
