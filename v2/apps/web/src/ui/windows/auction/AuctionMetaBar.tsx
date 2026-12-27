/**
 * Compact 32px A1 `AuctionHeaderMetaBar` matching v1 `auction_house.gd:653-855` (`V13` A3/A6).
 * Strictly zero raw hex literals and zero cinnabar red buttons.
 */

import {
  InlineSymbol,
  formatLt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { AUCTION_DISABLED_CONTROL_STYLE, AUCTION_LT_URL } from "./auction_helpers.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";

export interface AuctionMetaBarProps {
  readonly playerBalance: number;
  readonly reservedFeeLt: number;
  readonly claimBoxHereCount: number;
  readonly claimBoxCount: number;
  readonly claimBoxVenues: readonly string[];
  readonly canCollectClaimBoxHere: boolean;
  readonly activeAuctionId: string;
  readonly sessionCount: number;
  readonly sessionsOpen: boolean;
  readonly onToggleSessions: () => void;
  readonly sessionWatched: boolean;
  readonly onWatchSession: () => void;
  readonly onCollectClaimBox: () => void;
  readonly gradedStones: boolean;
  readonly onToggleStoneFormat: () => void;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
}

/** Renders the single-line A1 purse, escrow, sessions drawer toggle, claim box, watch, and 1,000 format bar. */
export function AuctionMetaBar({
  playerBalance,
  reservedFeeLt,
  claimBoxHereCount,
  claimBoxCount,
  claimBoxVenues,
  canCollectClaimBoxHere,
  activeAuctionId,
  sessionCount,
  sessionsOpen,
  onToggleSessions,
  sessionWatched,
  onWatchSession,
  onCollectClaimBox,
  gradedStones,
  onToggleStoneFormat,
  disabledAll,
  lang,
}: AuctionMetaBarProps) {
  const stoneMode = gradedStones ? "graded" : "plain";
  const escrowDisplay = Math.abs(reservedFeeLt) < 0.005 ? 0 : reservedFeeLt;
  const claimBoxDisabled = disabledAll || !canCollectClaimBoxHere;
  const claimBoxTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:auction:claim_box",
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      "ui:auction:claim_box",
      uiText(lang, "Claim Box", "Hộp Bảo", "拍品箱"),
      !canCollectClaimBoxHere && claimBoxCount > 0
        ? uiText(
            lang,
            `Travel to the venue holding your won lots${claimBoxVenues.length > 0 ? ` (${claimBoxVenues.join(", ")})` : ""} to collect your Claim Box.`,
            `Hãy tới hội trường giữ vật phẩm trúng đấu giá${claimBoxVenues.length > 0 ? ` (${claimBoxVenues.join(", ")})` : ""} để nhận Hộp Bảo.`,
            `请前往存放竞得拍品的场馆${claimBoxVenues.length > 0 ? `（${claimBoxVenues.join(", ")}）` : ""}领取拍品箱。`,
          )
        : uiText(
            lang,
            `Collect ${claimBoxHereCount} won lot(s) waiting at this venue.`,
            `Nhận ${claimBoxHereCount} vật phẩm trúng đấu giá tại hội trường này.`,
            `领取当前场馆存放的 ${claimBoxHereCount} 件拍品。`,
          ),
    ),
  });
  const stoneFormatTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:auction:stone_format",
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      "ui:auction:stone_format",
      uiText(lang, "Stone Notation", "Định dạng linh thạch", "灵石格式"),
      uiText(lang, "Toggle plain 1,000 vs graded stone notation.", "Đổi kiểu hiển thị 1,000 / bậc linh thạch.", "切换灵石数字/品阶显示。"),
    ),
  });

  return (
    <div
      className="ttd-v1-inset"
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        gap: 8,
        padding: "5px 10px",
        minHeight: 36,
        flexWrap: "wrap",
        fontVariantNumeric: "tabular-nums",
      }}
      data-testid="auction-meta-bar"
    >
      <div style={{ display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap", fontSize: "var(--ttd-text-compact)" }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
          <img src={AUCTION_LT_URL} alt="" aria-hidden="true" width={14} height={14} />
          <span style={{ color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Your Purse:", "Túi linh thạch:", "可用灵石：")}</span>
          <strong data-testid="auction-balance" style={{ color: "var(--ttd-ink-dark)" }}>
            {formatLt(playerBalance, lang, stoneMode)}
          </strong>
        </span>

        <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
          <span style={{ color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Locked Escrow (2%):", "Cọc giữ (2%):", "托管 (2%)：")}</span>
          <strong data-testid="auction-escrow-held" style={{ color: "var(--ttd-ink-gilt)" }}>
            {formatLt(escrowDisplay, lang, stoneMode)}
          </strong>
        </span>

        <span className="ttd-sr-only" data-testid="auction-session-count">
          {sessionCount}
        </span>
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        <button
          type="button"
          className="ttd-wood-btn"
          aria-expanded={sessionsOpen}
          data-testid="btn-auction-toggle-sessions"
          onClick={onToggleSessions}
        >
          {uiText(lang, `Sessions (${sessionCount})`, `Phiên (${sessionCount})`, `场次 (${sessionCount})`)} {sessionsOpen ? "▾" : "▸"}
        </button>

        {activeAuctionId.length > 0 && (
          <button
            type="button"
            className="ttd-wood-btn"
            aria-pressed={sessionWatched}
            disabled={disabledAll}
            data-testid="btn-auction-watch-session"
            onClick={onWatchSession}
          >
            {sessionWatched
              ? (
                <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
                  <InlineSymbol id="star_on" size={14} />
                  {uiText(lang, "Watching", "Đang dõi", "已关注")}
                </span>
              )
              : uiText(lang, "Watch Auction", "Theo dõi phiên", "关注本场")}
          </button>
        )}

        <span {...claimBoxTip} style={{ display: "inline-flex" }}>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={claimBoxDisabled}
            style={claimBoxDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
            data-testid="btn-auction-claim-box"
            onClick={onCollectClaimBox}
          >
            {uiText(
              lang,
              `Claim Box (${claimBoxHereCount}/${claimBoxCount})`,
              `Hộp Bảo (${claimBoxHereCount}/${claimBoxCount})`,
              `拍品箱 (${claimBoxHereCount}/${claimBoxCount})`,
            )}
          </button>
        </span>

        <button
          type="button"
          className="ttd-wood-btn"
          aria-pressed={gradedStones}
          data-testid="btn-auction-stone-format"
          {...stoneFormatTip}
          onClick={onToggleStoneFormat}
        >
          {gradedStones
            ? uiText(lang, "Fmt: Graded", "Định dạng: Bậc", "格式：分阶")
            : uiText(lang, "Fmt: 1,000", "Định dạng: 1,000", "格式：1,000")}
        </button>
      </div>
    </div>
  );
}
