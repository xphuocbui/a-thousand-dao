/**
 * Places hosting chrome: hand-off from the legacy `places_panel` overlay entry points
 * (context menu, God Mode, Observer links) to the `places` WindowHost route, the
 * floating dock used only without a shell router, and the pager.
 */

import { useLayoutEffect, useRef, useState, type ReactNode } from "react";
import { hasWindowNavigationHandler, navigateToWindow, uiText, type UiLang } from "../components/index.js";
import { normalizePlaceSubject } from "./places_view_state.js";

/**
 * Forwards an overlay open to the `places` window and closes the overlay. A bound shell
 * router has the last word: when it refuses (settings, a blocking modal, a locked full
 * screen) nothing opens. Returns `true` only without a router, so the caller shows the dock.
 */
export function usePlacesWindowHandoff(rawSubject: string, onClose: () => void): boolean {
  const [docked, setDocked] = useState(false);
  const doneRef = useRef(false);
  useLayoutEffect(() => {
    if (doneRef.current) return;
    doneRef.current = true;
    if (!hasWindowNavigationHandler()) {
      setDocked(true);
      return;
    }
    navigateToWindow("places", normalizePlaceSubject(rawSubject));
    onClose();
  }, [onClose, rawSubject]);
  return docked;
}

export interface PlacesDockHeaderProps {
  readonly lang: UiLang;
  readonly closeDisabled: boolean;
  readonly onClose: () => void;
  readonly children?: ReactNode;
}

/** Lacquer ribbon header of the floating dock (WindowHost supplies its own header bar). */
export function PlacesDockHeader({ lang, closeDisabled, onClose, children }: PlacesDockHeaderProps) {
  return (
    <div className="ttd-window-header ttd-kit-header-ribbon" style={{ minHeight: 38, padding: "5px 10px" }}>
      <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0 }} />
      <strong className="ttd-heading-on-wood" style={{ flex: 1, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
        {uiText(lang, "Places", "Địa Danh", "地点")}
      </strong>
      {children}
      <button type="button" className="ttd-chrome-btn" disabled={closeDisabled} onClick={onClose} data-testid="btn-close-places_panel" aria-label={uiText(lang, "Close", "Đóng", "关闭")}>
        ×
      </button>
    </div>
  );
}

export interface PlacesPagerBarProps {
  readonly lang: UiLang;
  readonly page: number;
  readonly totalPages: number;
  readonly pageSize: number;
  readonly total: number;
  readonly onPage: (page: number) => void;
}

/** Prev / Next pager with the visible row range. */
export function PlacesPagerBar({ lang, page, totalPages, pageSize, total, onPage }: PlacesPagerBarProps) {
  const from = total === 0 ? 0 : page * pageSize + 1;
  const to = Math.min(total, (page + 1) * pageSize);
  return (
    <div className="ttd-places-pager">
      <button type="button" className="ttd-wood-btn" disabled={page <= 0} onClick={() => onPage(page - 1)}>
        {uiText(lang, "Prev", "Trước", "上一页")}
      </button>
      <span>
        {uiText(
          lang,
          `Page ${page + 1} / ${totalPages} — showing ${from}–${to} of ${total}`,
          `Trang ${page + 1} / ${totalPages} — hiện ${from}–${to} / ${total}`,
          `第 ${page + 1} / ${totalPages} 页 — 显示 ${from}–${to} / ${total}`,
        )}
      </span>
      <button type="button" className="ttd-wood-btn" disabled={page >= totalPages - 1} onClick={() => onPage(page + 1)}>
        {uiText(lang, "Next", "Sau", "下一页")}
      </button>
    </div>
  );
}
