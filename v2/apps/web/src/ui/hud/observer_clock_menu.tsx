/**
 * Extracted 5-predicate `Run Until...` popup menu for `ObserverClockBar.tsx` (`CL-04` + `T-080`).
 * Supports selectable `40 / 120 / 400` season caps, `watched_and_top` / `watched_only` / `world`
 * scope toggles, and live `ObserverRunUntilStateDto` progress while preserving `CL-04` portaling.
 */

import { useLayoutEffect, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import type { ObserverRunUntilStateDto } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import type { UiLang } from "../components/panel_styles.js";
import {
  RUN_UNTIL_CAP_OPTIONS,
  formatRunUntilScopeLabel,
  normalizeRunUntilCap,
  normalizeRunUntilScope,
  type RunUntilCapSeasons,
  type RunUntilScope,
} from "../overlays/observer_hud_projections.js";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

function toLang(locale: string): UiLang {
  return locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
}

/** Widest the menu gets, plus the screen margin. */
const MENU_RESERVE_PX = 260;

const SCOPE_OPTIONS: readonly RunUntilScope[] = ["watched_and_top", "watched_only", "world"];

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
  /** Selectable season safety cap options (`[40, 120, 400]`, `T-080`). */
  readonly capOptions?: readonly number[];
  /** Currently selected Run Until cap (`40 | 120 | 400`, `T-080`). */
  readonly selectedCap?: RunUntilCapSeasons;
  /** Currently selected Run Until scope (`watched_and_top | watched_only | world`, `T-080`). */
  readonly selectedScope?: RunUntilScope;
  /** Authoritative server Run Until state when armed (`T-080`). */
  readonly serverRunUntil?: ObserverRunUntilStateDto | null;
  readonly onSelectCap?: (cap: RunUntilCapSeasons) => void;
  readonly onSelectScope?: (scope: RunUntilScope) => void;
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
  capOptions,
  selectedCap,
  selectedScope,
  serverRunUntil = null,
  onSelectCap,
  onSelectScope,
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

  const lang = toLang(locale);
  const activeCap = normalizeRunUntilCap(selectedCap ?? serverRunUntil?.cap_seasons ?? 40);
  const activeScope = normalizeRunUntilScope(selectedScope ?? serverRunUntil?.scope ?? "watched_and_top");
  const caps: readonly RunUntilCapSeasons[] =
    capOptions && capOptions.length > 0
      ? Array.from(new Set(capOptions.map((c) => normalizeRunUntilCap(c))))
      : RUN_UNTIL_CAP_OPTIONS;
  const maxYear = Math.trunc(currentYear) + Math.max(10, Math.ceil(activeCap / 4));
  const chipStyle: CSSProperties = {
    ...btnStyle,
    flex: 1,
    height: 24,
    padding: "0 5px",
    justifyContent: "center",
    fontSize: "var(--ttd-text-xs)",
  };
  const chipActiveStyle: CSSProperties = {
    ...chipStyle,
    backgroundColor: "var(--ttd-tab-active-bg)",
    border: "1px solid var(--ttd-brass-bright)",
    color: "var(--ttd-gold-tab)",
  };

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
          max={maxYear}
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

      {/* T-080 Selectable 40 / 120 / 400s Run-Until Cap */}
      <div style={{ display: "flex", flexDirection: "column", gap: 3, paddingTop: 4, borderTop: "1px solid var(--ttd-brass-line)" }}>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontWeight: 600 }}>
          {obsText(locale, "Safety cap (seasons)", "Giới hạn an toàn (mùa)", "安全上限（季）")}
        </span>
        <div style={{ display: "flex", gap: 4 }} role="group" aria-label={obsText(locale, "Run Until safety cap", "Giới hạn Chạy Tới", "运行至安全上限")}>
          {caps.map((cap) => (
            <button
              key={cap}
              type="button"
              aria-pressed={activeCap === cap}
              data-testid={`btn-run-until-cap-${cap}`}
              style={activeCap === cap ? chipActiveStyle : chipStyle}
              onClick={() => onSelectCap?.(cap)}
            >
              {cap}s
            </button>
          ))}
        </div>
      </div>

      {/* T-080 Event Scope Selector */}
      <div style={{ display: "flex", flexDirection: "column", gap: 3, paddingTop: 2 }}>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontWeight: 600 }}>
          {obsText(locale, "Event scope", "Phạm vi sự kiện", "触发范围")}
        </span>
        <div style={{ display: "flex", gap: 4 }} role="group" aria-label={obsText(locale, "Run Until event scope", "Phạm vi Chạy Tới", "运行至触发范围")}>
          {SCOPE_OPTIONS.map((sc) => (
            <button
              key={sc}
              type="button"
              aria-pressed={activeScope === sc}
              data-testid={`btn-run-until-scope-${sc}`}
              style={activeScope === sc ? chipActiveStyle : chipStyle}
              onClick={() => onSelectScope?.(sc)}
            >
              {sc === "watched_and_top"
                ? obsText(locale, "Top+Watch", "Top+Theo", "焦点+关注")
                : sc === "watched_only"
                  ? obsText(locale, "Watched", "Theo dõi", "仅关注")
                  : obsText(locale, "World", "Thế giới", "全界")}
            </button>
          ))}
        </div>
      </div>

      {serverRunUntil?.active && (
        <div
          data-testid="run-until-progress"
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-gold-tab)",
            paddingTop: 2,
            borderTop: "1px solid var(--ttd-brass-line)",
          }}
        >
          {obsText(
            locale,
            `Armed: ${serverRunUntil.elapsed_seasons}/${serverRunUntil.cap_seasons}s (${serverRunUntil.remaining_seasons} left)`,
            `Đang chạy: ${serverRunUntil.elapsed_seasons}/${serverRunUntil.cap_seasons} mùa (còn ${serverRunUntil.remaining_seasons})`,
            `进行中：${serverRunUntil.elapsed_seasons}/${serverRunUntil.cap_seasons} 季（余 ${serverRunUntil.remaining_seasons} 季）`,
          )}
        </div>
      )}

      <div data-testid="run-until-cap-summary" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", paddingTop: 2 }}>
        {obsText(
          locale,
          `Safety cap: ${activeCap} seasons · ${formatRunUntilScopeLabel(activeScope, lang)}`,
          `Giới hạn an toàn: ${activeCap} mùa · ${formatRunUntilScopeLabel(activeScope, lang)}`,
          `安全上限：${activeCap} 季 · ${formatRunUntilScopeLabel(activeScope, lang)}`,
        )}
      </div>
    </div>
  );
  return placed === null ? menu : createPortal(menu, document.body);
}
