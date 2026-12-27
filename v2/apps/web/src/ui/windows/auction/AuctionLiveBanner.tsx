/**
 * Persistent A2 assertive parchment ribbon (`AuctionLiveBanner`) matching v1
 * `auction_house.gd` with vermilion wax seal icon (`V13` A3/A6, `W21-11-04`, `W21-11-09`).
 */

import {
  InlineSymbol,
  PILL_BADGE_STYLE,
  formatSeason,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { AUCTION_DISABLED_CONTROL_STYLE, AUCTION_SEAL_URL } from "./auction_helpers.js";
import type { AuctionSessionHeaderInfo } from "./AuctionLiveStage.js";

export interface AuctionLiveBannerProps {
  readonly activeSession: AuctionSessionHeaderInfo | null;
  readonly entryBlocked: boolean;
  readonly entryUnverified: boolean;
  readonly lotCount: number;
  readonly canEnterSession?: boolean;
  readonly disabledAll?: boolean;
  readonly onEnterSession?: () => void;
  readonly lang: UiLang;
}

/** Displays the active auction hall announcement ribbon with vermilion seal and inline Enter Session CTA. */
export function AuctionLiveBanner({
  activeSession,
  entryBlocked,
  entryUnverified,
  lotCount,
  canEnterSession = false,
  disabledAll = false,
  onEnterSession,
  lang,
}: AuctionLiveBannerProps) {
  const isOpen = activeSession !== null && activeSession.status.toLowerCase() === "open";
  const showEnterBtn = isOpen && entryBlocked && onEnterSession !== undefined;
  const enterDisabled = disabledAll || !canEnterSession;
  const awayTravelCopy =
    activeSession !== null
      ? uiText(
          lang,
          `Travel to ${activeSession.place_name} to enter this auction session.`,
          `Hãy tới ${activeSession.place_name} để vào phiên đấu giá này.`,
          `请前往${activeSession.place_name}入场参加此场拍卖。`,
        )
      : uiText(
          lang,
          "Travel to the auction hall to enter this auction session.",
          "Hãy tới hội trường đấu giá để vào phiên này.",
          "请前往拍卖会场入场参加此场拍卖。",
        );
  const enterTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:auction:enter:${activeSession?.place_name ?? "venue"}`,
    disabled: canEnterSession,
    placement: "bottom-left",
    inlineFallback: !canEnterSession
      ? buildInlineTooltip(
          `ui:auction:enter:${activeSession?.place_name ?? "venue"}`,
          uiText(lang, "Away from Auction Hall", "Chưa ở hội trường đấu giá", "未在拍卖会场"),
          awayTravelCopy,
        )
      : undefined,
  });

  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        gap: 10,
        padding: "6px 10px",
        borderRadius: 2,
        border: "1.5px solid var(--ttd-brass-bright)",
        backgroundColor: "var(--ttd-row-paper-sel)",
        color: "var(--ttd-ink-dark)",
        fontSize: "var(--ttd-text-compact)",
        flexWrap: "wrap",
      }}
      data-testid="auction-active-session-banner"
    >
      <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0, flex: 1 }}>
        <img src={AUCTION_SEAL_URL} alt="" aria-hidden="true" width={20} height={20} decoding="sync" style={{ flexShrink: 0, objectFit: "contain" }} />
        <div style={{ minWidth: 0 }}>
          {activeSession !== null ? (
            <strong style={{ color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
              <span>{activeSession.place_name}</span>
              {activeSession.is_great_seat && <InlineSymbol id="spark_gem" size={14} />}
              <span>· Y{activeSession.year} {formatSeason(activeSession.season, lang)}</span>
            </strong>
          ) : (
            <strong style={{ color: "var(--ttd-ink-sepia)" }}>
              {uiText(lang, "Select an auction session to inspect its live floor.", "Chọn một phiên đấu giá để xem hội trường.", "请选择一场拍卖会查看会场。")}
            </strong>
          )}
          {entryBlocked && (
            <span style={{ marginLeft: 8, color: "var(--ttd-ink-link)", fontWeight: 600 }} data-testid="auction-enter-prompt">
              — {!canEnterSession
                ? awayTravelCopy
                : uiText(lang, "Enter this auction session before placing bids or passing.", "Hãy vào phiên đấu giá này trước khi đặt giá hoặc bỏ qua.", "请先点击入场再参与竞拍或弃拍。")}
            </span>
          )}
          {!entryBlocked && entryUnverified && lotCount > 0 && (
            <span style={{ marginLeft: 8, color: "var(--ttd-ink-sepia)", fontStyle: "italic" }} data-testid="auction-entry-server-note">
              — {uiText(lang, "Hall entry status is verified by the server on each bid.", "Trạng thái vào phiên được máy chủ kiểm tra khi đặt giá.", "入场资格将于每次出价时由服务器校验。")}
            </span>
          )}
        </div>
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 8, flexShrink: 0 }}>
        {showEnterBtn && (
          <span {...enterTip} style={{ display: "inline-flex" }}>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={enterDisabled}
              data-testid="btn-auction-banner-enter"
              style={enterDisabled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
              onClick={onEnterSession}
            >
              {uiText(lang, "Enter Session", "Vào Phiên", "进入会场")}
            </button>
          </span>
        )}

        {activeSession !== null && (
          <span
            aria-label={uiText(lang, `Session status: ${humanizeSlug(activeSession.status)}`, `Trạng thái phiên: ${humanizeSlug(activeSession.status)}`, `场次状态：${humanizeSlug(activeSession.status)}`)}
            style={{
              ...PILL_BADGE_STYLE,
              borderRadius: 999,
              padding: "2px 9px",
              pointerEvents: "none",
              userSelect: "none",
              backgroundColor: isOpen ? "var(--ttd-delta-good-bg)" : "var(--ttd-parchment-base)",
              borderColor: isOpen ? "var(--ttd-jade)" : "var(--ttd-parchment-border)",
              color: isOpen ? "var(--ttd-jade)" : "var(--ttd-ink-sepia)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 700,
              textTransform: "uppercase",
              letterSpacing: "0.04em",
            }}
          >
            {humanizeSlug(activeSession.status)}
          </span>
        )}
      </div>
    </div>
  );
}
