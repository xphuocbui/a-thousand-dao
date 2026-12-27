/**
 * V1-cloned pinned footer pagination bar for Character Finder (`CF-07`).
 *
 * Mounted inside `<WindowHostFooter>` with `Prev` | `Page X / Y` (+ optional `Load more` slot) | `Next`.
 */

import type { ReactNode } from "react";
import { uiText, type UiLang } from "../../components/index.js";

export interface FinderPaginationBarProps {
  readonly lang: UiLang;
  readonly currentPage: number;
  readonly totalPages: number;
  readonly onPrev: () => void;
  readonly onNext: () => void;
  readonly loadMoreSlot?: ReactNode;
}

export function FinderPaginationBar({
  lang,
  currentPage,
  totalPages,
  onPrev,
  onNext,
  loadMoreSlot = null,
}: FinderPaginationBarProps) {
  const safeTotal = Math.max(1, totalPages);
  const safeCurrent = Math.max(1, Math.min(safeTotal, currentPage));

  return (
    <div
      data-testid="finder-pagination-bar"
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        width: "100%",
        gap: 8,
        fontVariantNumeric: "tabular-nums",
      }}
    >
      <button
        type="button"
        className="ttd-v1-footer-btn"
        disabled={safeCurrent <= 1}
        data-testid="btn-finder-page-prev"
        style={{ minWidth: 72, height: 30, padding: "4px 10px" }}
        onClick={onPrev}
      >
        {uiText(lang, "Prev", "Trước", "上一页")}
      </button>

      <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0 }}>
        <span
          data-testid="finder-page-indicator"
          style={{
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-small)",
            fontWeight: 600,
            whiteSpace: "nowrap",
          }}
        >
          {uiText(lang, `Page ${safeCurrent} / ${safeTotal}`, `Trang ${safeCurrent} / ${safeTotal}`, `第 ${safeCurrent} / ${safeTotal} 页`)}
        </span>
        {loadMoreSlot}
      </div>

      <button
        type="button"
        className="ttd-v1-footer-btn"
        disabled={safeCurrent >= safeTotal}
        data-testid="btn-finder-page-next"
        style={{ minWidth: 72, height: 30, padding: "4px 10px" }}
        onClick={onNext}
      >
        {uiText(lang, "Next", "Sau", "下一页")}
      </button>
    </div>
  );
}
