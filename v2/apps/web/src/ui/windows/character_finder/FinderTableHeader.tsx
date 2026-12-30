/**
 * Sticky gilt table header for Character Finder (`W21-12-01`).
 *
 * Aligns 1:1 with `FinderRow.tsx` widths (`Portrait 32` | `Cultivator flex-1` |
 * `Realm 210` | `Sect 136` | `Age 86` | `Active Arc 184` | `Memories 68` | `Actions 270 obs / 168 mortal`)
 * with explicit `8px` column gaps and collapses cleanly in narrow/compact mode.
 */

import type { CSSProperties } from "react";
import { uiText, type UiLang } from "../../components/index.js";
import { FINDER_COL_WIDTHS, type FinderSortDir, type FinderSortMode } from "./finder_helpers.js";

export interface FinderTableHeaderProps {
  readonly lang: UiLang;
  readonly compact: boolean;
  readonly showIntervene: boolean;
  readonly sortMode?: FinderSortMode;
  readonly sortDir?: FinderSortDir;
  readonly onToggleSort?: (key: FinderSortMode) => void;
}

const SORT_BTN_STYLE: CSSProperties = {
  border: "none", background: "transparent", padding: 0, margin: 0, cursor: "pointer",
  color: "inherit", fontFamily: "inherit", fontSize: "inherit", fontWeight: "inherit",
  textTransform: "inherit", letterSpacing: "inherit", display: "inline-flex", alignItems: "center", gap: 3,
};

export function FinderTableHeader({
  lang,
  compact,
  showIntervene,
  sortMode,
  sortDir = "desc",
  onToggleSort,
}: FinderTableHeaderProps) {
  const actionsWidth = showIntervene ? FINDER_COL_WIDTHS.actionsObs : FINDER_COL_WIDTHS.actionsMortal;
  const renderSortable = (key: FinderSortMode, text: string, alignRight = false) => {
    const active = sortMode === key;
    const arrow = active ? (sortDir === "asc" ? " ▲" : " ▼") : "";
    if (onToggleSort === undefined) return text;
    return (
      <button
        type="button"
        style={{ ...SORT_BTN_STYLE, justifyContent: alignRight ? "flex-end" : "flex-start", width: "100%" }}
        data-testid={`finder-col-sort-${key}`}
        onClick={() => onToggleSort(key)}
      >
        <span>{text}{arrow}</span>
      </button>
    );
  };

  return (
    <div
      role="row"
      data-testid="finder-table-header"
      style={{
        display: "flex",
        alignItems: "center",
        gap: 8,
        padding: "5px 10px",
        backgroundColor: "var(--ttd-parchment-base)",
        borderBottom: "1.5px solid var(--ttd-brass-bright)",
        color: "var(--ttd-ink-gilt)",
        fontFamily: "var(--ttd-font-heading)",
        fontSize: "var(--ttd-text-xs)",
        fontWeight: 700,
        textTransform: "uppercase",
        letterSpacing: "0.04em",
        flexShrink: 0,
      }}
    >
      {compact ? (
        <>
          <span role="columnheader" style={{ flex: 1, minWidth: 0 }}>
            {renderSortable("name", uiText(lang, "Cultivator", "Tu Sĩ", "修士"))}
          </span>
          <span
            role="columnheader"
            style={{ width: showIntervene ? 104 : 68, flexShrink: 0, textAlign: "right" }}
          >
            {uiText(lang, "Actions", "Thao Tác", "操作")}
          </span>
        </>
      ) : (
        <>
          <span aria-hidden="true" style={{ width: FINDER_COL_WIDTHS.portrait, flexShrink: 0 }} />
          <span role="columnheader" style={{ flex: 1, minWidth: 148 }}>
            {renderSortable("name", uiText(lang, "Cultivator", "Tu Sĩ", "修士"))}
          </span>
          <span role="columnheader" style={{ width: FINDER_COL_WIDTHS.realm, flexShrink: 0 }}>
            {renderSortable("realm", uiText(lang, "Realm", "Cảnh Giới", "境界"))}
          </span>
          <span role="columnheader" style={{ width: FINDER_COL_WIDTHS.sect, flexShrink: 0 }}>
            {uiText(lang, "Sect", "Tông Môn", "宗门")}
          </span>
          <span role="columnheader" style={{ width: FINDER_COL_WIDTHS.age, flexShrink: 0, textAlign: "right" }}>
            {renderSortable("age", uiText(lang, "Age", "Tuổi", "年龄"), true)}
          </span>
          <span role="columnheader" style={{ width: FINDER_COL_WIDTHS.arc, flexShrink: 0 }}>
            {uiText(lang, "Active Arc", "Cơ Duyên", "活跃弧光")}
          </span>
          <span role="columnheader" style={{ width: FINDER_COL_WIDTHS.memories, flexShrink: 0, textAlign: "right" }}>
            {renderSortable("memories", uiText(lang, "Memories", "Ký Ức", "记忆"), true)}
          </span>
          <span role="columnheader" style={{ width: actionsWidth, flexShrink: 0, textAlign: "right" }}>
            {uiText(lang, "Actions", "Thao Tác", "操作")}
          </span>
        </>
      )}
    </div>
  );
}
