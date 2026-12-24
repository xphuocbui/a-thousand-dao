/**
 * Auto-registered `provinces` panel backed by live `ViewReq::ProvinceDetail`.
 *
 * Displays places, population/qi/tax `BreakdownTable`, buildings, great-project
 * progress, and map camera-jump hook using `window.__ttdMapControls.focusTile`.
 */

import { useState } from "react";
import type { ProvinceDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  formatLt,
  formatNum,
  getWindowL10n,
  humanizeSlug,
  jumpToProvinceTile,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "provinces",
  surface: "panel",
  hotkey: "p",
  titleKey: "ui.provinces.title",
};

function ProvincesPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedProvinceId = useResolvedSubject("provinces", subject) || "v1";
  const [jumpMessage, setJumpMessage] = useState<string | null>(null);

  const query = useWindowQuery<ProvinceDetailView & { readonly kind: "province_detail" }>(
    `province_detail:${resolvedProvinceId}`,
    {
      kind: "province_detail",
      province_id: resolvedProvinceId,
    },
  );

  const data = query.data;

  const handleJump = (tile: readonly [number, number], label: string): void => {
    const ok = jumpToProvinceTile(tile, 8);
    setJumpMessage(
      ok
        ? uiText(lang, `Camera jumped to ${label} (${tile[0]}, ${tile[1]})`, `Đã di chuyển tới ${label} (${tile[0]}, ${tile[1]})`)
        : uiText(lang, "Map controls unavailable", "Chưa kết nối bản đồ"),
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-provinces">
      <WindowTooltipPortal />

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading province details...", "Đang tải thông tin châu quận...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {jumpMessage !== null && (
        <div style={NOTICE_STYLE} role="status">
          {jumpMessage}
        </div>
      )}

      {data !== null && (
        <>
          <section style={SECTION_STYLE}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 8 }}>
              <h2
                style={{
                  margin: 0,
                  fontFamily: "var(--ttd-font-heading)",
                  fontSize: "var(--ttd-text-heading)",
                  color: "var(--ttd-brass)",
                }}
                data-testid="province-name"
              >
                {data.name}
              </h2>
              <span style={PILL_BADGE_STYLE}>{data.province_id}</span>
            </div>

            <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
              {uiText(lang, "Region", "Vùng")}: {data.region_id}
              {data.owner_sect_id !== null && (
                <>
                  {" · "}
                  <EntityLink
                    entityKey={data.owner_sect_id}
                    label={data.owner_sect_name ?? data.owner_sect_id}
                    targetKind="sect"
                  />
                </>
              )}
            </div>

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Population", "Dân số")}</span>
                <span style={KPI_VALUE_STYLE}>{formatNum(data.population, 0)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Tax Base", "Thuế cơ sở")}</span>
                <span style={KPI_VALUE_STYLE}>{formatNum(data.tax_base, 1)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Infrastructure", "Hạ tầng")}</span>
                <span style={KPI_VALUE_STYLE}>{formatNum(data.infra, 2)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Places", "Địa danh")}</span>
                <span style={KPI_VALUE_STYLE}>{data.places.length}</span>
              </div>
            </div>

            {data.seat_tile !== null && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                data-testid="btn-province-jump"
                onClick={() => handleJump(data.seat_tile ?? [0, 0], data.name)}
              >
                {uiText(lang, "Jump Camera to Seat", "Nhảy bản đồ tới thủ phủ")} (
                {data.seat_tile[0]}, {data.seat_tile[1]})
              </button>
            )}
          </section>

          {data.breakdowns.length > 0 && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Breakdowns", "Chi Tiết Tính Toán")}</span>
              </h3>
              {data.breakdowns.map((bd, idx) => (
                <BreakdownTable
                  key={`${bd.label_key}-${idx}`}
                  breakdown={bd}
                  l10n={getWindowL10n()}
                />
              ))}
            </section>
          )}

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Places", "Địa Danh")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.places.length}</span>
            </h3>
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {data.places.map((pl) => (
                <div
                  key={pl.id}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 6,
                    padding: "4px 6px",
                    border: "1px solid var(--ttd-tile-edge)",
                    borderRadius: 3,
                    backgroundColor: "var(--ttd-recess)",
                    fontSize: "var(--ttd-text-compact)",
                  }}
                >
                  <div style={{ minWidth: 0, flex: 1 }}>
                    <div style={{ color: "var(--ttd-parchment)" }}>{pl.name}</div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                      {humanizeSlug(pl.kind)} · Qi {formatNum(pl.density, 2)} · Danger{" "}
                      {formatNum(pl.danger, 1)}
                      {pl.has_market ? ` · ${uiText(lang, "Market", "Phường thị")}` : ""}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    onClick={() => handleJump(pl.tile, pl.name)}
                  >
                    ⌖
                  </button>
                </div>
              ))}
            </div>
          </section>

          {data.buildings.length > 0 && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Buildings", "Kiến Trúc")}</span>
              </h3>
              <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                {data.buildings.map((b) => (
                  <div
                    key={b.id}
                    style={{
                      display: "flex",
                      justifyContent: "space-between",
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <span>{b.name}</span>
                    <span style={PILL_BADGE_STYLE}>Lv.{b.level}</span>
                  </div>
                ))}
              </div>
            </section>
          )}

          {data.great_projects.length > 0 && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Great Projects", "Đại Công Trình")}</span>
              </h3>
              {data.great_projects.map((gp) => {
                const pct =
                  gp.target_cost_lt > 0
                    ? Math.min(100, (gp.pool_lt / gp.target_cost_lt) * 100)
                    : 0;
                return (
                  <div key={gp.id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                    <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-compact)" }}>
                      <span>
                        {gp.name} ({humanizeSlug(gp.standing_state)})
                      </span>
                      <span style={{ color: "var(--ttd-amber-wood)" }}>
                        {formatLt(gp.pool_lt)} / {formatLt(gp.target_cost_lt)}
                      </span>
                    </div>
                    <div style={{ height: 5, backgroundColor: "var(--ttd-recess)", borderRadius: 2, overflow: "hidden" }}>
                      <div style={{ width: `${pct}%`, height: "100%", backgroundColor: "var(--ttd-jade)" }} />
                    </div>
                  </div>
                );
              })}
            </section>
          )}
        </>
      )}
    </div>
  );
}

export default ProvincesPanel;
