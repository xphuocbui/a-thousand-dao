/**
 * Auto-registered `world_legends` panel backed by live `ViewReq::WorldLegends`.
 *
 * Displays Great Powers hegemony table, dynamic eras SVG timeline chart,
 * historical strength bar chart (zero raw `#hex`), and fallen/living legends.
 */

import type { WorldLegendsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  WindowTooltipPortal,
  formatRealm,
  humanizeSlug,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "world_legends",
  surface: "panel",
  hotkey: "w",
  titleKey: "ui.world_legends.title",
};

function WorldLegendsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const query = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>(
    "world_legends",
    { kind: "world_legends" },
  );

  const data = query.data;
  const maxMembers = data !== null
    ? Math.max(1, ...data.great_powers.map((g) => g.member_count))
    : 1;
  const timelineStart = data !== null
    ? Math.min(1200, ...data.eras.map((e) => e.start_year))
    : 1200;
  const timelineEnd = data !== null ? Math.max(timelineStart + 10, data.year) : 1400;
  const span = Math.max(1, timelineEnd - timelineStart);

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-world_legends">
      <WindowTooltipPortal />

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Reading continental annals...", "Đang đọc sử ký đại lục...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <section style={SECTION_STYLE}>
            <div style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "World Legends & Eras", "Huyền Thoại & Kỷ Nguyên")}</span>
              <span style={PILL_BADGE_STYLE}>
                {uiText(lang, "Year", "Năm")} {data.year}
              </span>
            </div>

            <div
              style={{
                display: "grid",
                gridTemplateColumns: "repeat(3, minmax(0, 1fr))",
                gap: 6,
              }}
            >
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Active Sects", "Tông môn")}</span>
                <span style={KPI_VALUE_STYLE}>{data.active_sect_count}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Fallen", "Đã sụp đổ")}</span>
                <span style={{ ...KPI_VALUE_STYLE, color: "var(--ttd-cinnabar-light)" }}>
                  {data.fallen_sect_count}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Great Powers", "Cường quyền")}</span>
                <span style={KPI_VALUE_STYLE}>{data.great_powers.length}</span>
              </div>
            </div>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Dynamic Eras Timeline", "Dòng Thời Gian Kỷ Nguyên")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.eras.length}</span>
            </h3>
            <svg
              viewBox={`0 0 360 ${Math.max(58, data.eras.length * 28 + 26)}`}
              width="100%"
              height={Math.max(58, data.eras.length * 28 + 26)}
              role="img"
              aria-label={uiText(lang, "Dynamic eras timeline", "Dòng thời gian kỷ nguyên")}
              data-testid="legends-eras-svg"
              style={{
                display: "block",
                border: "1px solid var(--ttd-tile-edge)",
                borderRadius: 3,
                backgroundColor: "var(--ttd-recess)",
              }}
            >
              <line
                x1={16}
                y1={16}
                x2={344}
                y2={16}
                stroke="var(--ttd-gilt)"
                strokeWidth={1.5}
              />
              <text x={16} y={11} fontSize={8.5} fill="var(--ttd-bone-muted)">
                Y{timelineStart}
              </text>
              <text x={320} y={11} fontSize={8.5} fill="var(--ttd-brass)">
                Y{timelineEnd}
              </text>
              {data.eras.map((era, idx) => {
                const x1 = 16 + ((era.start_year - timelineStart) / span) * 328;
                const endYr = era.end_year ?? data.year;
                const x2 = Math.max(x1 + 24, 16 + ((endYr - timelineStart) / span) * 328);
                const y = 26 + idx * 28;
                return (
                  <g key={era.era_id}>
                    <rect
                      x={x1}
                      y={y}
                      width={Math.min(344 - x1, x2 - x1)}
                      height={14}
                      rx={3}
                      fill={era.end_year === null ? "var(--ttd-brass)" : "var(--ttd-amber-paper)"}
                      stroke="var(--ttd-gilt)"
                    />
                    <text x={Math.min(x1 + 4, 240)} y={y + 24} fontSize={9} fill="var(--ttd-parchment)">
                      {era.name} ({era.start_year}–{era.end_year ?? uiText(lang, "Now", "Nay")})
                    </text>
                  </g>
                );
              })}
            </svg>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Great Powers Hegemony", "Bảng Cường Quyền")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.great_powers.length}</span>
            </h3>
            {data.great_powers.length > 0 && (
              <svg
                viewBox={`0 0 360 ${Math.max(48, Math.min(10, data.great_powers.length) * 18 + 12)}`}
                width="100%"
                height={Math.max(48, Math.min(10, data.great_powers.length) * 18 + 12)}
                role="img"
                aria-label={uiText(lang, "Great powers member strength", "Quy mô đại tông môn")}
                data-testid="legends-powers-svg"
                style={{
                  display: "block",
                  border: "1px solid var(--ttd-tile-edge)",
                  borderRadius: 3,
                  backgroundColor: "var(--ttd-recess)",
                }}
              >
                {data.great_powers.slice(0, 10).map((gp, idx) => {
                  const y = 8 + idx * 18;
                  const barW = Math.max(8, (gp.member_count / maxMembers) * 180);
                  return (
                    <g key={gp.sect_id}>
                      <text x={8} y={y + 10} fontSize={9.5} fill="var(--ttd-parchment)">
                        #{gp.hegemony_rank} {gp.name.slice(0, 14)}
                      </text>
                      <rect
                        x={132}
                        y={y + 1}
                        width={barW}
                        height={11}
                        rx={2}
                        fill={gp.status === "fallen" ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)"}
                      />
                      <text x={320} y={y + 10} fontSize={9.5} fill="var(--ttd-amber-wood)">
                        {gp.member_count}
                      </text>
                    </g>
                  );
                })}
              </svg>
            )}

            <table style={TABLE_STYLE}>
              <thead>
                <tr style={{ color: "var(--ttd-brass)", borderBottom: "1px solid var(--ttd-gilt)" }}>
                  <th style={TABLE_CELL_STYLE}>#</th>
                  <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn")}</th>
                  <th style={TABLE_CELL_STYLE}>{uiText(lang, "Status", "Trạng thái")}</th>
                  <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Members", "Đệ tử")}</th>
                </tr>
              </thead>
              <tbody>
                {data.great_powers.map((gp) => (
                  <tr key={gp.sect_id}>
                    <td style={TABLE_CELL_STYLE}>{gp.hegemony_rank}</td>
                    <td style={TABLE_CELL_STYLE}>
                      <button
                        type="button"
                        className="ttd-tooltip-link"
                        onClick={() => navigateToWindow("sect", gp.sect_id)}
                      >
                        {gp.name}
                      </button>
                    </td>
                    <td style={TABLE_CELL_STYLE}>{humanizeSlug(gp.status)}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-amber-wood)" }}>
                      {gp.member_count}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Notable & Fallen Legends", "Danh Nhân & Vẫn Lạc")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.legends.length}</span>
            </h3>
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {data.legends.slice(0, 20).map((leg) => (
                <button
                  key={leg.person_id}
                  type="button"
                  onClick={() => navigateToWindow("character", leg.person_id)}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 8,
                    padding: "5px 8px",
                    border: "1px solid var(--ttd-tile-edge)",
                    borderRadius: 3,
                    backgroundColor: "var(--ttd-recess)",
                    color: "var(--ttd-bone)",
                    fontFamily: "var(--ttd-font-body)",
                    fontSize: "var(--ttd-text-compact)",
                    cursor: "pointer",
                    textAlign: "left",
                  }}
                >
                  <div style={{ minWidth: 0, flex: 1 }}>
                    <strong style={{ color: leg.death_year === null ? "var(--ttd-parchment)" : "var(--ttd-bone-muted)" }}>
                      {leg.name}
                    </strong>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                      {leg.epitaph}
                      {leg.death_year !== null ? ` · Y${leg.death_year}` : ""}
                    </div>
                  </div>
                  <span style={PILL_BADGE_STYLE}>{formatRealm(leg.realm_index, lang)}</span>
                </button>
              ))}
            </div>
          </section>
        </>
      )}
    </div>
  );
}

export default WorldLegendsPanel;
