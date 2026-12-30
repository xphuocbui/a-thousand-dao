/**
 * Extracted 5-predicate `Run Until...` popup menu for `ObserverClockBar.tsx`.
 */

import { useLayoutEffect, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

/** Widest the menu gets, plus the screen margin. */
const MENU_RESERVE_PX = 260;

/** Fixed position under `anchor`, kept on screen, and above a full screen when the top bar itself is. */
function placeUnder(anchor: HTMLElement): { readonly left: number; readonly top: number; readonly zIndex: string } {
  const rect = anchor.getBoundingClientRect();
  return {
    left: Math.max(12, Math.min(Math.round(rect.left), window.innerWidth - MENU_RESERVE_PX)),
    top: Math.round(rect.bottom + 4),
    zIndex: anchor.closest('[data-over-fullscreen="true"]') === null ? "var(--ttd-z-map-lens, 44)" : "var(--ttd-z-hud-over-fullscreen, 46)",
  };
}

export interface ObserverRunUntilMenuProps {
  /** Set when the clock is docked: the top bar's stacking context would trap the menu under the watchlist. */
  readonly anchorEl?: HTMLElement | null;
  readonly locale: string;
  readonly currentYear: number;
  readonly yearInput: string;
  readonly selectedNpcId: string;
  readonly selectedNpcName: string;
  readonly btnStyle: CSSProperties;
  readonly disabledStyle: CSSProperties;
  readonly onChangeYearInput: (val: string) => void;
  readonly onSelectPredicate: (predicate: string) => void;
  readonly onTriggerYear: () => void;
}

export function ObserverRunUntilMenu({
  anchorEl = null,
  locale,
  currentYear,
  yearInput,
  selectedNpcId,
  selectedNpcName,
  btnStyle,
  disabledStyle,
  onChangeYearInput,
  onSelectPredicate,
  onTriggerYear,
}: ObserverRunUntilMenuProps) {
  const [placed, setPlaced] = useState(() => (anchorEl === null ? null : placeUnder(anchorEl)));
  useLayoutEffect(() => {
    if (anchorEl === null) return undefined;
    const place = (): void => setPlaced(placeUnder(anchorEl));
    place();
    window.addEventListener("resize", place);
    return () => window.removeEventListener("resize", place);
  }, [anchorEl]);

  const menu = (
    <div
      role="menu"
      data-testid="observer-run-until-menu"
      style={{
        minWidth: 248,
        padding: 7,
        borderRadius: 3,
        backgroundColor: "var(--ttd-lacquer-deep)",
        border: "1px solid var(--ttd-brass-bright)",
        boxShadow: "0 8px 20px var(--ttd-shadow)",
        display: "flex",
        flexDirection: "column",
        gap: 5,
        ...(placed === null ? { position: "absolute", top: "calc(100% + 4px)", left: 0, zIndex: 4 } : { position: "fixed", ...placed }),
      }}
    >
      {[
        ["next_watched_event", obsText(locale, "Next watched event", "Sự kiện theo dõi tiếp", "下次关注事件")],
        ["next_arc_climax", obsText(locale, "Next arc climax", "Cao trào biến cố tiếp", "下次剧情高潮")],
        ["next_era", obsText(locale, "Next era shift", "Chuyển kỷ nguyên mới", "下次纪元更迭")],
      ].map(([id, label]) => (
        <button
          key={id}
          type="button"
          style={{ ...btnStyle, justifyContent: "flex-start" }}
          data-testid={`btn-run-until-${id}`}
          onClick={() => onSelectPredicate(id!)}
        >
          {label}
        </button>
      ))}

      <div style={{ display: "flex", alignItems: "center", gap: 4, paddingTop: 2, borderTop: "1px solid var(--ttd-brass-line)" }}>
        <input
          type="number"
          min={Math.trunc(currentYear) + 1}
          max={Math.trunc(currentYear) + 40}
          value={yearInput}
          onChange={(ev) => onChangeYearInput(ev.target.value)}
          data-testid="input-run-until-year"
          aria-label={obsText(locale, "Target year", "Năm mục tiêu", "目标年份")}
          style={{
            width: 72,
            height: 26,
            padding: "0 6px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-header)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-xs)",
            fontVariantNumeric: "tabular-nums",
          }}
        />
        <button
          type="button"
          style={{ ...btnStyle, flex: 1, justifyContent: "flex-start" }}
          data-testid="btn-run-until-year_n"
          onClick={onTriggerYear}
        >
          {obsText(locale, `Stop at Year ${yearInput}`, `Dừng tại Năm ${yearInput}`, `停在第 ${yearInput} 年`)}
        </button>
      </div>

      <button
        type="button"
        disabled={selectedNpcId.trim().length === 0}
        style={selectedNpcId.trim().length === 0 ? { ...disabledStyle, justifyContent: "flex-start" } : { ...btnStyle, justifyContent: "flex-start" }}
        data-testid="btn-run-until-npc_breakthrough_or_death"
        onClick={() => {
          if (selectedNpcId.trim().length === 0) return;
          onSelectPredicate(`npc_breakthrough_or_death:${selectedNpcId.trim()}`);
        }}
      >
        {selectedNpcName.trim().length > 0
          ? obsText(locale, `${selectedNpcName}: breakthrough or death`, `${selectedNpcName}: đột phá hoặc tử vong`, `${selectedNpcName}：破境或陨落`)
          : obsText(locale, "Selected cultivator: breakthrough or death", "Tu sĩ đã chọn: đột phá hoặc tử vong", "所选修士：破境或陨落")}
      </button>

      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", paddingTop: 2 }}>
        {obsText(locale, "Safety cap: 40 seasons", "Giới hạn an toàn: 40 mùa", "安全上限：40 季")}
      </div>
    </div>
  );
  return placed === null ? menu : createPortal(menu, document.body);
}
