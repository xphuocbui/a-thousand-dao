/**
 * Cancel-first early-leave confirmation panel matching v1 `auction_house.gd:859-914`.
 *
 * Warns that leaving before the final lot settles immediately auto-resolves remaining lots.
 * Visual & Tab order: `[Cancel — Stay on Floor]` left & auto-focused, `[Leave & Auto-Resolve]` right.
 *
 * Uses CSS custom properties from `rosewood.css` and painted `<InlineSymbol>` badges.
 */

import { useEffect, useRef } from "react";
import { uiText, type UiLang } from "../../components/index.js";

export interface AuctionLeaveConfirmPanelProps {
  readonly placeName: string;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onCancel: () => void;
  readonly onConfirmLeave: () => void;
}

/** Renders the Cancel-first early-leave confirmation banner inside the Auction House. */
export function AuctionLeaveConfirmPanel({
  placeName,
  busy,
  lang,
  onCancel,
  onConfirmLeave,
}: AuctionLeaveConfirmPanelProps) {
  const cancelBtnRef = useRef<HTMLButtonElement | null>(null);

  useEffect(() => {
    cancelBtnRef.current?.focus();
  }, []);

  return (
    <section
      role="alertdialog"
      aria-label={uiText(lang, "Leave auction early?", "Rời phiên đấu giá sớm?", "提前离开拍卖会？")}
      data-testid="auction-leave-confirm-panel"
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 7,
        padding: "10px 12px",
        borderRadius: 2,
        border: "2px solid var(--ttd-delta-warn)",
        backgroundColor: "var(--ttd-parchment-well)",
        color: "var(--ttd-ink-dark)",
        fontSize: "var(--ttd-text-small)",
      }}
    >
      <strong style={{ color: "var(--ttd-delta-warn)", fontSize: "var(--ttd-text-body)" }}>
        {uiText(lang, "Leave Auction Early?", "Rời Phiên Đấu Giá Sớm?", "提前离开拍卖会？")}
      </strong>
      <p style={{ margin: 0, lineHeight: 1.45 }}>
        {uiText(
          lang,
          `Leaving ${placeName || "this auction"} before the final lot settles will immediately auto-resolve all remaining lots without your bids.`,
          `Rời khỏi ${placeName || "phiên đấu giá này"} trước khi lô cuối cùng tất toán sẽ lập tức tự động kết thúc mọi lô còn lại mà không có lượt trả giá của bạn.`,
          `在最后一件拍品成交前离开${placeName || "本场拍卖"}，剩余拍品将立即自动结算，您无法再参与竞价。`,
        )}
      </p>
      <div style={{ display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center" }}>
        <button
          ref={cancelBtnRef}
          type="button"
          className="ttd-wood-btn"
          disabled={busy}
          data-testid="btn-auction-leave-cancel"
          style={{ minHeight: 34 }}
          onClick={onCancel}
        >
          {uiText(lang, "Cancel — Stay on Floor", "Hủy — Ở Lại Hội Trường", "取消——留在会场")}
        </button>
        <button
          type="button"
          className="ttd-btn-gold"
          disabled={busy}
          data-testid="btn-auction-leave-confirm"
          style={{ minHeight: 34 }}
          onClick={onConfirmLeave}
        >
          {busy
            ? uiText(lang, "Leaving...", "Đang rời phiên...", "正在离场...")
            : uiText(
                lang,
                "Leave & Auto-Resolve Remaining Lots",
                "Rời & Tự Kết Thúc Các Lô Còn Lại",
                "离场并自动结算剩余拍品",
              )}
        </button>
      </div>
    </section>
  );
}
