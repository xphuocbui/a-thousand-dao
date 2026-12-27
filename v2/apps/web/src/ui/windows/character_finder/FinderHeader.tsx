/**
 * V1-cloned 3-row sticky filter header for Character Finder (`W21-12-01`, `W21-12-12`):
 * Row 1 full-width search + Living Only CapsuleSwitch, Row 2 dark-rosewood selects +
 * Watched + `1–50 of N`, Row 3 3 backed Quick Preset Chips with verified painted icons.
 */

import type { CSSProperties, ReactNode } from "react";
import { playUiCue } from "../../../audio/ui_cues.js";
import { uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { FinderPresetId, FinderSortMode } from "./finder_helpers.js";

export interface FinderHeaderProps {
  readonly lang: UiLang;
  readonly searchSlot: ReactNode;
  readonly aliveToggleSlot: ReactNode;
  readonly watchedToggleSlot: ReactNode;
  readonly realmFilter: number | null;
  readonly onRealmChange: (next: number | null) => void;
  readonly sectFilter: string;
  readonly onSectChange: (next: string) => void;
  readonly sectOptions: readonly (readonly [string, string])[];
  readonly sortMode: FinderSortMode;
  readonly onSortChange: (next: FinderSortMode) => void;
  readonly activePreset: FinderPresetId | null;
  readonly onSelectPreset: (preset: FinderPresetId) => void;
  readonly rangeStart: number;
  readonly rangeEnd: number;
  readonly total: number;
  readonly loading: boolean;
  readonly foldedQuery: string;
}

const HEADER_BOX_STYLE: CSSProperties = {
  display: "flex", flexDirection: "column", gap: 5, padding: "6px 8px",
  backgroundColor: "var(--ttd-parchment-card)", borderBottom: "1px solid var(--ttd-parchment-border)", flexShrink: 0,
};

const WOOD_SELECT_STYLE: CSSProperties = {
  height: 28, padding: "2px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)",
  backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-xs)", fontWeight: 600, cursor: "pointer",
};

const PRESET_TAB_STYLE: CSSProperties = { minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" };

const PRESET_CHIPS: readonly {
  readonly id: FinderPresetId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly tipEn: string;
  readonly tipVi: string;
  readonly tipZh: string;
  readonly iconUrl: string;
}[] = [
  {
    id: "top_titans",
    en: "Top Titans",
    vi: "Đỉnh Cấp Cường Giả",
    zh: "绝世强者",
    tipEn: "Filter living Deity Transformation titans sorted by realm & combat rating.",
    tipVi: "Lọc các cường giả Hóa Thần còn sống theo cảnh giới và chiến lực.",
    tipZh: "筛选在世化神大能，按境界与战力排序。",
    iconUrl: "/assets/icons/ui/medal_observer_elite.png",
  },
  {
    id: "rising_prodigies",
    en: "Rising Prodigies",
    vi: "Thiên Kiêu Trỗi Dậy",
    zh: "新锐天骄",
    tipEn: "Sort living cultivators by highest realm achieved at the youngest age.",
    tipVi: "Sắp xếp tu sĩ còn sống đạt cảnh giới cao ở độ tuổi trẻ nhất.",
    tipZh: "按最年轻的高阶境界修士排序。",
    iconUrl: "/assets/icons/ui/badge_cat_realm.png",
  },
  {
    id: "free_agents",
    en: "Rogue Cultivators",
    vi: "Tán Tu",
    zh: "散修",
    tipEn: "Filter unaffiliated cultivators belonging to no sect.",
    tipVi: "Lọc các tán tu không thuộc tông môn nào.",
    tipZh: "筛选无宗门归属的散修。",
    iconUrl: "/assets/icons/ui/badge_cat_bond.png",
  },
];

export function FinderHeader({
  lang, searchSlot, aliveToggleSlot, watchedToggleSlot, realmFilter, onRealmChange,
  sectFilter, onSectChange, sectOptions, sortMode, onSortChange,
  activePreset, onSelectPreset, rangeStart, rangeEnd, total, loading, foldedQuery,
}: FinderHeaderProps) {
  return (
    <section style={HEADER_BOX_STYLE}>
      <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
        <img
          src="/assets/icons/ui/badge_search_lens.png"
          alt=""
          aria-hidden="true"
          width={18}
          height={18}
          decoding="sync"
          style={{ objectFit: "contain", flexShrink: 0 }}
        />
        <div style={{ flex: 1, minWidth: 200, display: "flex" }}>{searchSlot}</div>
        {aliveToggleSlot}
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        <select
          aria-label={uiText(lang, "Filter by realm", "Lọc theo cảnh giới", "按境界筛选")}
          value={realmFilter === null ? "all" : String(realmFilter)}
          onChange={(ev) => { onRealmChange(ev.currentTarget.value === "all" ? null : Number.parseInt(ev.currentTarget.value, 10)); playUiCue("tab_switch"); }}
          style={{ ...WOOD_SELECT_STYLE, minWidth: 118 }}
          data-testid="finder-realm-select"
        >
          <option value="all">{uiText(lang, "All Realms", "Mọi Cảnh Giới", "全部境界")}</option>
          <option value="0">{uiText(lang, "Qi Refining", "Luyện Khí", "炼气")}</option>
          <option value="1">{uiText(lang, "Foundation Est.", "Trúc Cơ", "筑基")}</option>
          <option value="2">{uiText(lang, "Golden Core", "Kết Đan", "结丹")}</option>
          <option value="3">{uiText(lang, "Nascent Soul", "Nguyên Anh", "元婴")}</option>
          <option value="4">{uiText(lang, "Deity Trans.", "Hóa Thần", "化神")}</option>
        </select>

        <select
          aria-label={uiText(lang, "Filter by sect", "Lọc theo tông môn", "按宗门筛选")}
          value={sectFilter}
          onChange={(ev) => { onSectChange(ev.currentTarget.value); playUiCue("tab_switch"); }}
          style={{ ...WOOD_SELECT_STYLE, minWidth: 132, maxWidth: 210 }}
          data-testid="finder-sect-select"
        >
          <option value="all">{uiText(lang, "All Sects", "Mọi Tông Môn", "全部宗门")}</option>
          <option value="__rogue__">{uiText(lang, "Rogue Cultivators", "Tán Tu", "散修")}</option>
          {sectOptions.map(([sid, sname]) => <option key={sid} value={sid}>{sname}</option>)}
        </select>

        <select
          aria-label={uiText(lang, "Sort directory", "Sắp xếp danh bạ", "排序方式")}
          value={sortMode}
          onChange={(ev) => { onSortChange(ev.currentTarget.value as FinderSortMode); playUiCue("tab_switch"); }}
          style={{ ...WOOD_SELECT_STYLE, minWidth: 132 }}
          data-testid="finder-sort-select"
        >
          <option value="rating">{uiText(lang, "Sort: Realm & Power", "Xếp: Cảnh & Lực", "排序：境界与战力")}</option>
          <option value="rising">{uiText(lang, "Sort: Rising Fastest", "Xếp: Tăng Nhanh Nhất", "排序：崛起最快")}</option>
          <option value="age">{uiText(lang, "Sort: Age", "Xếp: Tuổi", "排序：年龄")}</option>
          <option value="name">{uiText(lang, "Sort: Name", "Xếp: Tên", "排序：姓名")}</option>
        </select>

        {watchedToggleSlot}

        <div style={{ marginLeft: "auto", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", fontVariantNumeric: "tabular-nums" }}>
          {!loading && total > 0 ? `${rangeStart}–${rangeEnd} ${uiText(lang, "of", "trên", "/")} ` : ""}
          <span
            data-testid="character-finder-total"
            data-query={foldedQuery}
            data-loading={loading ? "true" : "false"}
            style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)" }}
          >
            {loading ? "…" : total.toLocaleString("en-US")}
          </span>
        </div>
      </div>

      <div className="ttd-tab-bar" role="group" aria-label={uiText(lang, "Quick presets", "Bộ lọc nhanh", "快捷预设")}>
        {PRESET_CHIPS.map((chip) => {
          const label = uiText(lang, chip.en, chip.vi, chip.zh);
          const tip = createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: `ui:finder:preset:${chip.id}`,
            inlineFallback: buildInlineTooltip(
              `ui:finder:preset:${chip.id}`,
              label,
              uiText(lang, chip.tipEn, chip.tipVi, chip.tipZh),
            ),
          });
          return (
            <button
              key={chip.id}
              type="button"
              className={activePreset === chip.id ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
              style={PRESET_TAB_STYLE}
              data-testid={`finder-preset-${chip.id}`}
              onClick={() => { onSelectPreset(chip.id); playUiCue("tab_switch"); }}
              {...tip}
            >
              <img src={chip.iconUrl} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
              {label}
            </button>
          );
        })}
      </div>
    </section>
  );
}
