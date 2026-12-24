/**
 * Auto-registered `rankings` panel backed by live `ViewReq::Rankings`.
 *
 * Displays the `T-1` ratings ladder inside `@tanstack/react-virtual` (`VirtualList`),
 * realm filters, and clickable rows that push `character` into `WindowHost` history.
 */

import { useState } from "react";
import type { RankingRowDto, RankingsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  WindowTooltipPortal,
  formatNum,
  formatRealm,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "rankings",
  surface: "panel",
  hotkey: "r",
  titleKey: "ui.rankings.title",
};

const REALM_FILTERS: ReadonlyArray<{ readonly id: number | null; readonly en: string; readonly vi: string }> = [
  { id: null, en: "All", vi: "Tất cả" },
  { id: 0, en: "Qi", vi: "Luyện Khí" },
  { id: 1, en: "Found.", vi: "Trúc Cơ" },
  { id: 2, en: "Core", vi: "Kết Đan" },
  { id: 3, en: "Soul", vi: "Nguyên Anh" },
  { id: 4, en: "Sever", vi: "Hóa Thần" },
];

function RankingsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [realmFilter, setRealmFilter] = useState<number | null>(null);

  const query = useWindowQuery<RankingsView & { readonly kind: "rankings" }>(
    `rankings:${realmFilter === null ? "all" : realmFilter}`,
    {
      kind: "rankings",
      realm_filter: realmFilter,
      offset: 0,
      limit: 500,
    },
  );

  const data = query.data;

  const renderRow = (row: RankingRowDto) => (
    <button
      type="button"
      data-testid={`ranking-row-${row.person_id}`}
      data-rank={row.rank}
      onClick={() => navigateToWindow("character", row.person_id)}
      style={{
        width: "100%",
        display: "flex",
        alignItems: "center",
        gap: 8,
        padding: "6px 8px",
        border: "none",
        borderBottom: "1px solid var(--ttd-tile-edge)",
        backgroundColor: "transparent",
        color: "var(--ttd-bone)",
        fontFamily: "var(--ttd-font-body)",
        fontSize: "var(--ttd-text-compact)",
        fontVariantNumeric: "tabular-nums",
        cursor: "pointer",
        textAlign: "left",
      }}
    >
      <span style={{ width: 32, color: "var(--ttd-brass)", fontWeight: 600 }}>#{row.rank}</span>
      <span style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
        <strong style={{ color: "var(--ttd-parchment)" }}>{row.name}</strong>
        {row.sect_name !== null && (
          <span style={{ marginLeft: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {row.sect_name}
          </span>
        )}
      </span>
      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
        {formatRealm(row.realm_index, lang)}
      </span>
      <span style={{ minWidth: 54, textAlign: "right", color: "var(--ttd-amber-wood)", fontWeight: 600 }}>
        {formatNum(row.rating, 0)}
      </span>
    </button>
  );

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-rankings">
      <WindowTooltipPortal />

      <section style={SECTION_STYLE}>
        <div style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "T-1 Combat Ladder", "Bảng Xếp Hạng T-1")}</span>
          {data !== null && (
            <span style={PILL_BADGE_STYLE}>
              {uiText(lang, "Season", "Mùa")} {data.ratings_season} · {data.total}
            </span>
          )}
        </div>
        <div style={FILTER_ROW_STYLE}>
          {REALM_FILTERS.map((rf) => (
            <button
              key={rf.id === null ? "all" : `r-${rf.id}`}
              type="button"
              className={`ttd-btn ttd-btn-compact ${realmFilter === rf.id ? "ttd-btn-active" : ""}`}
              data-testid={`rankings-realm-${rf.id === null ? "all" : rf.id}`}
              onClick={() => setRealmFilter(rf.id)}
            >
              {uiText(lang, rf.en, rf.vi)}
            </button>
          ))}
        </div>
        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(lang, "Click any row to inspect character", "Nhấp vào một dòng để xem nhân vật")}
        </span>
      </section>

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading live rankings...", "Đang tải bảng xếp hạng...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <VirtualList
          items={data.rows}
          estimateSize={36}
          height={440}
          getItemKey={(row) => row.person_id}
          renderItem={(row) => renderRow(row)}
          testId="rankings-virtual-list"
          ariaLabel={uiText(lang, "Combat rankings ladder", "Bảng xếp hạng chiến lực")}
          emptyState={uiText(lang, "No ranked cultivators match filter.", "Không có tu sĩ phù hợp.")}
        />
      )}
    </div>
  );
}

export default RankingsPanel;
