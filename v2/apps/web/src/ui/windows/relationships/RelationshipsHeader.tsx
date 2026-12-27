/**
 * V1-cloned sticky header for Relationships (`REL-01`, `REL-02`, `REL-03`):
 * Row 1 metadata bar, Row 2 `Ctrl+F` search + match count + sort dropdown,
 * Row 3 5 unified dark-rosewood `.ttd-v1-tab` tabs with live counts.
 */

import { useEffect, useRef, type CSSProperties, type ReactNode } from "react";
import { playUiCue } from "../../../audio/ui_cues.js";
import { uiText, type UiLang } from "../../components/index.js";
import type { TieFilterTabId, TieSortKey } from "./tie_logic.js";

export interface RelationshipsTabCounts {
  readonly all: number;
  readonly pinned: number;
  readonly feud: number;
  readonly soft: number;
  readonly met: number;
}

export interface RelationshipsHeaderProps {
  readonly lang: UiLang;
  readonly headerName: string;
  readonly isSelfSubject: boolean;
  readonly capsSlot: ReactNode;
  readonly softRoom: number;
  readonly searchText: string;
  readonly onSearchChange: (next: string) => void;
  readonly matchedCount: number;
  readonly totalCount: number;
  readonly sortKey: TieSortKey;
  readonly onSortChange: (next: TieSortKey) => void;
  readonly activeFilter: TieFilterTabId;
  readonly onFilterChange: (next: TieFilterTabId) => void;
  readonly counts: RelationshipsTabCounts;
}

const UNIFIED_TABS: readonly {
  readonly id: TieFilterTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
}[] = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", iconUrl: "/assets/icons/ui/win_relationships.png" },
  { id: "pinned", en: "Pinned", vi: "Ghim", zh: "命定", iconUrl: "/assets/icons/ui/status_star.png" },
  { id: "feud", en: "Feuds", vi: "Thù oán", zh: "宿怨", iconUrl: "/assets/icons/ui/tie_feud.png" },
  { id: "soft", en: "Soft ties and debts", vi: "Giao tình & Nợ", zh: "泛交与恩债", iconUrl: "/assets/icons/ui/tie_debt.png" },
  { id: "met", en: "Met, no tie", vi: "Từng gặp", zh: "一面之缘", iconUrl: "/assets/icons/ui/bubble_people.png" },
];

const META_BAR_STYLE: CSSProperties = {
  display: "flex", alignItems: "center", justifyContent: "space-between", flexWrap: "wrap",
  gap: 8, padding: "5px 8px", fontSize: "var(--ttd-text-compact)", fontVariantNumeric: "tabular-nums",
};

const SEARCH_STYLE: CSSProperties = {
  flex: 1, minWidth: 184, height: 30, padding: "4px 8px", borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-light)", color: "var(--ttd-ink-dark)",
  border: "1px solid var(--ttd-ink-sepia)", fontSize: "var(--ttd-text-compact)",
};

const SORT_STYLE: CSSProperties = {
  minWidth: 144, height: 30, padding: "3px 8px", borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)",
  border: "1px solid var(--ttd-brass-dim)", fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)", fontWeight: 600, cursor: "pointer",
};

const SUBJECT_PILL_STYLE: CSSProperties = {
  padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)",
  backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-xs)", fontWeight: 600,
};

export function RelationshipsHeader({
  lang, headerName, isSelfSubject, capsSlot, softRoom, searchText, onSearchChange,
  matchedCount, totalCount, sortKey, onSortChange, activeFilter, onFilterChange, counts,
}: RelationshipsHeaderProps) {
  const searchInputRef = useRef<HTMLInputElement | null>(null);

  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        ev.preventDefault();
        searchInputRef.current?.focus();
        searchInputRef.current?.select();
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const hasRoom = softRoom > 0;
  const sealUrl = hasRoom ? "/assets/ui/ornaments/seal_jade.png" : "/assets/ui/ornaments/seal_vermilion.png";
  const roomCopy = hasRoom
    ? uiText(lang, `Room for ${softRoom} more soft ties or debts.`, `Còn chỗ cho ${softRoom} giao tình hoặc ân nợ.`, `尚可容纳 ${softRoom} 段泛交或恩债。`)
    : uiText(lang, "Soft slots full — oldest soft tie will fade next.", "Đã đầy giao tình — mối cũ nhất sẽ phai kế tiếp.", "泛交已满——最旧泛交将先淡去。");

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
      <div className="ttd-v1-inset" style={META_BAR_STYLE}>
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <img src="/assets/icons/ui/win_relationships.png" alt="" aria-hidden="true" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
          {capsSlot}
          {!isSelfSubject && headerName.length > 0 && (
            <span data-testid="relationships-subject-name" style={SUBJECT_PILL_STYLE}>{headerName}</span>
          )}
        </div>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 5, color: "var(--ttd-ink-muted)" }}>
          <img src={sealUrl} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          <span>{roomCopy}</span>
        </div>
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        <input
          ref={searchInputRef}
          type="search"
          className="ttd-input"
          value={searchText}
          onChange={(ev) => onSearchChange(ev.currentTarget.value)}
          aria-label={uiText(lang, "Search people", "Tìm người", "搜索人物")}
          placeholder={uiText(lang, "Search people... (Ctrl+F)", "Tìm người... (Ctrl+F)", "搜索人物... (Ctrl+F)")}
          data-testid="relationships-search-input"
          style={SEARCH_STYLE}
        />
        <span
          aria-live="polite"
          data-testid="relationships-match-count"
          style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums", whiteSpace: "nowrap", marginRight: 10 }}
        >
          {uiText(lang, `${matchedCount} of ${totalCount}`, `${matchedCount} / ${totalCount}`, `${matchedCount} / ${totalCount}`)}
        </span>
        <select
          aria-label={uiText(lang, "Sort relationships", "Sắp xếp quan hệ", "排序关系")}
          value={sortKey}
          onChange={(ev) => {
            onSortChange(ev.currentTarget.value as TieSortKey);
            playUiCue("tab_switch");
          }}
          data-testid="relationships-sort-select"
          style={SORT_STYLE}
        >
          <option value="kind">{uiText(lang, "Sort: Kind", "Xếp: Loại", "排序：类别")}</option>
          <option value="strength">{uiText(lang, "Sort: Strength", "Xếp: Độ sâu", "排序：深浅")}</option>
          <option value="name">{uiText(lang, "Sort: Name", "Xếp: Tên", "排序：姓名")}</option>
          <option value="realm">{uiText(lang, "Sort: Realm", "Xếp: Cảnh giới", "排序：境界")}</option>
        </select>
      </div>

      <div role="tablist" aria-label={uiText(lang, "Relationship filters", "Lọc nhân duyên", "羁绊分类")} className="ttd-tab-bar">
        {UNIFIED_TABS.map((tab) => {
          const active = activeFilter === tab.id;
          return (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={active}
              className={active ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
              data-testid={`ties-filter-${tab.id}`}
              onClick={() => {
                onFilterChange(tab.id);
                playUiCue("tab_switch");
              }}
            >
              <img src={tab.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              <span>{uiText(lang, tab.en, tab.vi, tab.zh)} ({counts[tab.id]})</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
