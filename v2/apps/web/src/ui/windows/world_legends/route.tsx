/**
 * Auto-registered `world_legends` warm-parchment panel backed by `ViewReq::WorldLegends`.
 *
 * Features painted era banners (`resolveBannerArt`), interactive `HistoricalChartCanvas`,
 * Great Wars / Eras / Legendary Relics / Hall of Immortals tabs, and click-to-inspect.
 * Preserves `legends-eras-svg` & `legends-powers-svg` with `fontSize >= 10`.
 */

import { useEffect, useState } from "react";
import type { WorldLegendsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import { HistoricalChartCanvas } from "../../widgets/HistoricalChartCanvas.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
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
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "../character/portrait_resolver.js";
import {
  LEGENDS_HEADER_BANNER,
  LEGENDS_ICON_URL,
  LEGENDS_TABS,
  buildLegendsChartData,
  resolveEraBannerUrl,
  resolveRankMedalUrl,
  type LegendsTabId,
} from "./world_legends_helpers.js";
import {
  LegendsImmortalsTab,
  LegendsRelicsTab,
  LegendsWarsTab,
} from "./WorldLegendsTabs.js";

export const route: WindowRouteMeta = {
  kind: "world_legends",
  surface: "panel",
  hotkey: "w",
  titleKey: "ui.world_legends.title",
};

function WorldLegendsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [tab, setTab] = useState<LegendsTabId>("eras");
  const [selectedEraId, setSelectedEraId] = useState<string>("");
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const query = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>(
    "world_legends",
    { kind: "world_legends" },
  );

  const data = query.data;
  const maxMembers =
    data !== null ? Math.max(1, ...data.great_powers.map((g) => g.member_count)) : 1;
  const timelineStart =
    data !== null ? Math.min(1200, ...data.eras.map((e) => e.start_year)) : 1200;
  const timelineEnd = data !== null ? Math.max(timelineStart + 10, data.year) : 1400;
  const span = Math.max(1, timelineEnd - timelineStart);
  const activeEra =
    data !== null
      ? (data.eras.find((e) => e.era_id === selectedEraId) ?? data.eras[0] ?? null)
      : null;
  const chart = data !== null ? buildLegendsChartData(data) : null;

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
            <div
              style={{
                position: "relative",
                height: 60,
                borderRadius: 4,
                overflow: "hidden",
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-lacquer-deep)",
              }}
            >
              <img
                src={LEGENDS_HEADER_BANNER}
                alt={uiText(lang, "World Legends & Eras", "Huyền Thoại & Kỷ Nguyên")}
                style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
              />
              <div
                style={{
                  position: "absolute",
                  inset: 0,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "space-between",
                  padding: "6px 10px",
                  background: "linear-gradient(90deg, var(--ttd-lacquer-translucent) 0%, transparent 100%)",
                  color: "var(--ttd-gold-text)",
                }}
              >
                <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                  <img src={LEGENDS_ICON_URL} alt="" aria-hidden="true" width={26} height={26} />
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)" }}>
                    {uiText(lang, "World Legends & Eras", "Huyền Thoại & Kỷ Nguyên")}
                  </strong>
                </div>
                <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }}>
                  {uiText(lang, "Year", "Năm")} {data.year}
                </span>
              </div>
            </div>

            <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6 }}>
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

            <div style={FILTER_ROW_STYLE}>
              {LEGENDS_TABS.map((t) => (
                <button
                  key={t.id}
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${tab === t.id ? "ttd-btn-active" : ""}`}
                  data-testid={t.testId}
                  onClick={() => {
                    playUiCue("tab_switch");
                    setTab(t.id);
                  }}
                >
                  {uiText(lang, t.en, t.vi)}
                </button>
              ))}
            </div>
          </section>

          {tab === "eras" && (
            <>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Dynamic Eras Timeline", "Dòng Thời Gian Kỷ Nguyên")}</span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.eras.length}</span>
                </h3>
                <svg
                  viewBox={`0 0 360 ${Math.max(64, data.eras.length * 30 + 28)}`}
                  width="100%"
                  height={Math.max(64, data.eras.length * 30 + 28)}
                  role="img"
                  aria-label={uiText(lang, "Dynamic eras timeline", "Dòng thời gian kỷ nguyên")}
                  data-testid="legends-eras-svg"
                  style={{
                    display: "block",
                    border: "1px solid var(--ttd-parchment-border)",
                    borderRadius: 3,
                    backgroundColor: "var(--ttd-parchment-light)",
                  }}
                >
                  <line x1={16} y1={18} x2={344} y2={18} stroke="var(--ttd-sepia-line)" strokeWidth={1.5} />
                  <text x={16} y={12} fontSize={10} fill="var(--ttd-ink-muted)">
                    Y{timelineStart}
                  </text>
                  <text x={312} y={12} fontSize={10} fill="var(--ttd-ink-gilt)">
                    Y{timelineEnd}
                  </text>
                  {data.eras.map((era, idx) => {
                    const x1 = 16 + ((era.start_year - timelineStart) / span) * 328;
                    const endYr = era.end_year ?? data.year;
                    const x2 = Math.max(x1 + 24, 16 + ((endYr - timelineStart) / span) * 328);
                    const y = 26 + idx * 30;
                    return (
                      <g key={era.era_id} onClick={() => setSelectedEraId(era.era_id)} style={{ cursor: "pointer" }}>
                        <rect
                          x={x1}
                          y={y}
                          width={Math.min(344 - x1, x2 - x1)}
                          height={13}
                          rx={3}
                          fill={era.end_year === null ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-tab)"}
                          stroke="var(--ttd-sepia-line)"
                        />
                        <text x={Math.min(x1 + 4, 210)} y={y + 25} fontSize={10} fill="var(--ttd-ink-dark)">
                          {era.name} ({era.start_year}–{era.end_year ?? uiText(lang, "Now", "Nay")})
                        </text>
                      </g>
                    );
                  })}
                </svg>

                {activeEra !== null && (
                  <div
                    style={{
                      display: "flex",
                      flexDirection: "column",
                      gap: 5,
                      borderRadius: 4,
                      overflow: "hidden",
                      border: "1px solid var(--ttd-sepia-line)",
                      backgroundColor: "var(--ttd-parchment-light)",
                    }}
                  >
                    <img
                      src={resolveEraBannerUrl(activeEra, data.eras.indexOf(activeEra))}
                      alt={activeEra.name}
                      style={{ width: "100%", height: 54, objectFit: "cover", display: "block" }}
                    />
                    <div style={{ padding: "5px 8px", fontSize: "var(--ttd-text-compact)" }}>
                      <strong style={{ color: "var(--ttd-ink-gilt)" }}>{activeEra.name}</strong>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {activeEra.summary}
                      </div>
                    </div>
                  </div>
                )}
              </section>

              {chart !== null && (
                <HistoricalChartCanvas
                  title={uiText(lang, "Chronicle of Sect Power & Eras", "Biểu Đồ Hưng Suy Tông Môn")}
                  years={chart.years}
                  series={chart.series}
                  eras={chart.eras}
                  height={230}
                  locale={lang}
                />
              )}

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
                      border: "1px solid var(--ttd-parchment-border)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-parchment-light)",
                    }}
                  >
                    {data.great_powers.slice(0, 10).map((gp, idx) => {
                      const y = 8 + idx * 18;
                      const barW = Math.max(8, (gp.member_count / maxMembers) * 180);
                      return (
                        <g key={gp.sect_id}>
                          <text x={8} y={y + 10} fontSize={10} fill="var(--ttd-ink-dark)">
                            #{gp.hegemony_rank} {gp.name.slice(0, 13)}
                          </text>
                          <rect
                            x={132}
                            y={y + 1}
                            width={barW}
                            height={11}
                            rx={2}
                            fill={gp.status === "fallen" ? "var(--ttd-cinnabar)" : "var(--ttd-jade)"}
                          />
                          <text x={320} y={y + 10} fontSize={10} fill="var(--ttd-ink-gilt)">
                            {gp.member_count}
                          </text>
                        </g>
                      );
                    })}
                  </svg>
                )}

                <div style={{ overflowX: "auto" }}>
                  <table style={TABLE_STYLE}>
                    <thead>
                      <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                        <th style={TABLE_CELL_STYLE}>#</th>
                        <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn")}</th>
                        <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Members", "Đệ tử")}</th>
                      </tr>
                    </thead>
                    <tbody>
                      {data.great_powers.slice(0, 10).map((gp) => {
                        const medal = resolveRankMedalUrl(gp.hegemony_rank);
                        return (
                          <tr key={gp.sect_id}>
                            <td style={TABLE_CELL_STYLE}>
                              {medal !== null ? <img src={medal} alt="" aria-hidden="true" width={16} height={16} /> : gp.hegemony_rank}
                            </td>
                            <td style={TABLE_CELL_STYLE}>
                              <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("sect", gp.sect_id)}>
                                {gp.name}
                              </button>
                            </td>
                            <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)" }}>
                              {gp.member_count}
                            </td>
                          </tr>
                        );
                      })}
                    </tbody>
                  </table>
                </div>
              </section>
            </>
          )}

          {tab === "wars" && <LegendsWarsTab data={data} lang={lang} />}
          {tab === "relics" && <LegendsRelicsTab lang={lang} />}
          {tab === "immortals" && <LegendsImmortalsTab data={data} lang={lang} manifest={manifest} />}
        </>
      )}
    </div>
  );
}

export default WorldLegendsPanel;
