/**
 * Auto-registered `world_legends` warm-parchment panel backed by `ViewReq::WorldLegends`.
 *
 * Fixes RC08-P1-46 (optional `wars`, `relics`, `legends_total`/`fallen_legends_total`),
 * RC08-P1-47 (hotkey `"l"`), RC08-P2-04 (`zh_CN`), RC08-P2-10 (removed stale
 * `HistoricalChartCanvas` comment), RC08-P3-09 (ARIA `tablist`/`tab` + removed redundant
 * tooltip portal), and RC08-P3-10 (SVG `<clipPath>` + `<title>` tooltips).
 */

import { useEffect, useState } from "react";
import type { WorldLegendsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { playUiCue } from "../../../audio/ui_cues.js";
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
  formatUserCommandError,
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
  resolveEraBannerUrl,
  resolveRankMedalUrl,
  type LegendsTabId,
} from "./world_legends_helpers.js";
import {
  LegendsImmortalsTab,
  LegendsLedgerTab,
  LegendsRelicsTab,
  LegendsWarsTab,
} from "./WorldLegendsTabs.js";

export const route: WindowRouteMeta = {
  kind: "world_legends",
  surface: "panel",
  hotkey: "l",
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
    data !== null && data.eras.length > 0
      ? Math.min(data.year - 10, ...data.eras.map((e) => e.start_year))
      : data !== null
        ? Math.max(0, data.year - 10)
        : 1200;
  const timelineEnd =
    data !== null
      ? Math.max(timelineStart + 10, data.year, ...data.eras.map((e) => e.end_year ?? e.start_year))
      : 1400;
  const span = Math.max(1, timelineEnd - timelineStart);
  const activeEra =
    data !== null
      ? (data.eras.find((e) => e.era_id === selectedEraId) ?? data.eras[0] ?? null)
      : null;

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-world_legends">
      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Reading continental annals...", "Đang đọc sử ký đại lục...", "正在查阅大陆史志...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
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
                alt={uiText(lang, "World Legends & Eras", "Huyền Thoại & Kỷ Nguyên", "天下传奇与纪元")}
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
                    {uiText(lang, "World Legends & Eras", "Huyền Thoại & Kỷ Nguyên", "天下传奇与纪元")}
                  </strong>
                </div>
                <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }}>
                  {uiText(lang, "Year", "Năm", "年")} {data.year}
                </span>
              </div>
            </div>

            <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6 }}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Active Sects", "Tông môn", "存续宗门")}</span>
                <span style={KPI_VALUE_STYLE}>{data.active_sect_count}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Fallen", "Đã sụp đổ", "已覆灭")}</span>
                <span style={{ ...KPI_VALUE_STYLE, color: "var(--ttd-cinnabar-light)" }}>
                  {data.fallen_sect_count}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Great Powers", "Cường quyền", "大势力")}</span>
                <span style={KPI_VALUE_STYLE}>{data.great_powers.length}</span>
              </div>
            </div>

            <div role="tablist" aria-label={uiText(lang, "World legends tabs", "Mục huyền thoại", "传奇分页")} style={FILTER_ROW_STYLE}>
              {LEGENDS_TABS.map((t) => (
                <button
                  key={t.id}
                  type="button"
                  role="tab"
                  aria-selected={tab === t.id}
                  className={`ttd-btn ttd-btn-compact ${tab === t.id ? "ttd-btn-active" : ""}`}
                  data-testid={t.testId}
                  onClick={() => {
                    playUiCue("tab_switch");
                    setTab(t.id);
                  }}
                >
                  {uiText(lang, t.en, t.vi, t.zh)}
                </button>
              ))}
            </div>
          </section>

          {tab === "eras" && (
            <>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Dynamic Eras Timeline", "Dòng Thời Gian Kỷ Nguyên", "动态纪元时间轴")}</span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.eras.length}</span>
                </h3>
                <svg
                  viewBox={`0 0 360 ${Math.max(64, data.eras.length * 30 + 28)}`}
                  width="100%"
                  height={Math.max(64, data.eras.length * 30 + 28)}
                  role="img"
                  aria-label={uiText(lang, "Dynamic eras timeline", "Dòng thời gian kỷ nguyên", "动态纪元时间轴")}
                  data-testid="legends-eras-svg"
                  style={{
                    display: "block",
                    border: "1px solid var(--ttd-parchment-border)",
                    borderRadius: 3,
                    backgroundColor: "var(--ttd-parchment-light)",
                  }}
                >
                  <defs>
                    <clipPath id="legends-eras-clip">
                      <rect x={12} y={0} width={336} height={Math.max(64, data.eras.length * 30 + 28)} />
                    </clipPath>
                  </defs>
                  <line x1={16} y1={18} x2={344} y2={18} stroke="var(--ttd-sepia-line)" strokeWidth={1.5} />
                  <text x={16} y={12} fontSize={10} fill="var(--ttd-ink-muted)">
                    Y{timelineStart}
                  </text>
                  <text x={312} y={12} fontSize={10} fill="var(--ttd-ink-gilt)">
                    Y{timelineEnd}
                  </text>
                  {data.eras.map((era, idx) => {
                    const x1 = Math.max(16, Math.min(340, 16 + ((era.start_year - timelineStart) / span) * 328));
                    const endYr = era.end_year ?? data.year;
                    const x2 = Math.max(x1 + 12, Math.min(344, 16 + ((endYr - timelineStart) / span) * 328));
                    const y = 26 + idx * 30;
                    const eraLabel = `${era.name} (${era.start_year}–${era.end_year ?? uiText(lang, "Now", "Nay", "今")})`;
                    return (
                      <g
                        key={era.era_id}
                        role="button"
                        tabIndex={0}
                        clipPath="url(#legends-eras-clip)"
                        onClick={() => setSelectedEraId(era.era_id)}
                        onKeyDown={(ev) => {
                          if (ev.key === "Enter" || ev.key === " ") {
                            ev.preventDefault();
                            setSelectedEraId(era.era_id);
                          }
                        }}
                        style={{ cursor: "pointer" }}
                      >
                        <title>{eraLabel}</title>
                        <rect
                          x={x1}
                          y={y}
                          width={Math.max(4, Math.min(344 - x1, x2 - x1))}
                          height={13}
                          rx={3}
                          fill={era.end_year === null ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-tab)"}
                          stroke="var(--ttd-sepia-line)"
                        />
                        <text x={16} y={y + 25} fontSize={10} fill="var(--ttd-ink-dark)">
                          {eraLabel}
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

              <div style={NOTICE_STYLE} data-testid="legends-no-history-notice">
                {uiText(
                  lang,
                  "Historical era time-series snapshots are not yet recorded on WorldLegendsView. Showing live sect & era records only.",
                  "Máy chủ WorldLegendsView chưa lưu chuỗi thời gian lịch sử kỷ nguyên. Chỉ hiển thị dữ liệu thực tế hiện hành.",
                  "当前传奇视图尚未记录历史纪元曲线，仅显示实时宗门与纪元记录。",
                )}
              </div>

              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Great Powers Hegemony", "Bảng Cường Quyền", "霸权榜单")}</span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.great_powers.length}</span>
                </h3>
                {data.great_powers.length > 0 && (
                  <svg
                    viewBox={`0 0 360 ${Math.max(48, Math.min(10, data.great_powers.length) * 18 + 12)}`}
                    width="100%"
                    height={Math.max(48, Math.min(10, data.great_powers.length) * 18 + 12)}
                    role="img"
                    aria-label={uiText(lang, "Great powers member strength", "Quy mô đại tông môn", "大宗门弟子规模")}
                    data-testid="legends-powers-svg"
                    style={{
                      display: "block",
                      border: "1px solid var(--ttd-parchment-border)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-parchment-light)",
                    }}
                  >
                    <defs>
                      <clipPath id="legends-powers-label-clip">
                        <rect x={4} y={0} width={124} height={Math.max(48, Math.min(10, data.great_powers.length) * 18 + 12)} />
                      </clipPath>
                    </defs>
                    {data.great_powers.slice(0, 10).map((gp, idx) => {
                      const y = 8 + idx * 18;
                      const barW = Math.max(8, (gp.member_count / maxMembers) * 180);
                      const labelText = `#${gp.hegemony_rank} ${gp.name}`;
                      return (
                        <g key={gp.sect_id}>
                          <title>{`${labelText}: ${gp.member_count}`}</title>
                          <text x={8} y={y + 10} fontSize={10} fill="var(--ttd-ink-dark)" clipPath="url(#legends-powers-label-clip)">
                            {labelText}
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
                        <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn", "宗门")}</th>
                        <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Members", "Đệ tử", "弟子")}</th>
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
          {tab === "relics" && <LegendsRelicsTab data={data} lang={lang} />}
          {tab === "immortals" && <LegendsImmortalsTab data={data} lang={lang} manifest={manifest} />}
          {tab === "ledger" && <LegendsLedgerTab data={data} lang={lang} />}
        </>
      )}
    </div>
  );
}

export default WorldLegendsPanel;
