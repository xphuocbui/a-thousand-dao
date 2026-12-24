/**
 * Auto-registered `economy` panel backed by live `ViewReq::EconomyDetail`.
 *
 * Displays Formula H `MoneyLedger` conservation metrics, semantic SVG conservation
 * & regional price-spread charts (zero raw `#hex`), `BreakdownTable`, and trade flow
 * links straight to regional `market` panels.
 */

import type { EconomyDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import {
  ERROR_NOTICE_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  WindowTooltipPortal,
  formatLt,
  formatNum,
  getWindowL10n,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "economy",
  surface: "panel",
  hotkey: "e",
  titleKey: "ui.economy.title",
};

function EconomyPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const query = useWindowQuery<EconomyDetailView & { readonly kind: "economy_detail" }>(
    "economy_detail",
    { kind: "economy_detail" },
  );

  const data = query.data;
  const maxSupply = data !== null
    ? Math.max(1, data.total_money_m + Math.max(0, data.player_balance))
    : 1;
  const playerSharePct = data !== null
    ? Math.max(0, Math.min(100, (Math.max(0, data.player_balance) / maxSupply) * 100))
    : 0;
  const worldSharePct = Math.max(0, 100 - playerSharePct);
  const gapHealthy = data !== null && Math.abs(data.ledger_gap) < 1e-5;
  const topSpreads = data !== null ? data.spreads.slice(0, 10) : [];
  const maxPriceIdx = Math.max(1.2, ...topSpreads.map((s) => s.price_index));

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-economy">
      <WindowTooltipPortal />

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Auditing MoneyLedger flows...", "Đang kiểm toán lưu thông linh thạch...")}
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
              <span>{uiText(lang, "Continental Economy", "Kinh Tế Đại Lục")}</span>
              <span
                style={{
                  ...PILL_BADGE_STYLE,
                  borderColor: gapHealthy ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                  color: gapHealthy ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                }}
                data-testid="economy-ledger-status"
              >
                {gapHealthy
                  ? uiText(lang, "Ledger Sealed", "Sổ Cân Bằng")
                  : uiText(lang, "Ledger Drift", "Lệch Sổ")}
              </span>
            </div>

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "World Supply (M)", "Tổng cung (M)")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="economy-total-m">
                  {formatLt(data.total_money_m)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Player Purse", "Túi người chơi")}</span>
                <span style={KPI_VALUE_STYLE}>{formatLt(data.player_balance)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Formula H Gap", "Sai số H")}</span>
                <span
                  style={{
                    ...KPI_VALUE_STYLE,
                    color: gapHealthy ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                  }}
                >
                  {data.ledger_gap.toExponential(2)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Markets / Sects", "Chợ / Tông môn")}</span>
                <span style={KPI_VALUE_STYLE}>
                  {data.market_count} / {data.sect_treasury_count}
                </span>
              </div>
            </div>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "MoneyLedger Conservation", "Biểu Đồ Bảo Toàn")}</span>
            </h3>
            <svg
              viewBox="0 0 360 72"
              width="100%"
              height={72}
              role="img"
              aria-label={uiText(lang, "MoneyLedger supply share chart", "Biểu đồ tỷ trọng tiền tệ")}
              data-testid="economy-conservation-svg"
              style={{
                display: "block",
                border: "1px solid var(--ttd-tile-edge)",
                borderRadius: 3,
                backgroundColor: "var(--ttd-recess)",
              }}
            >
              <rect
                x={14}
                y={18}
                width={(332 * worldSharePct) / 100}
                height={20}
                rx={2}
                fill="var(--ttd-brass)"
              />
              <rect
                x={14 + (332 * worldSharePct) / 100}
                y={18}
                width={Math.max(2, (332 * playerSharePct) / 100)}
                height={20}
                rx={2}
                fill="var(--ttd-jade)"
              />
              <text x={14} y={56} fontSize={10} fill="var(--ttd-parchment)">
                {uiText(lang, "World", "Thế giới")}: {formatNum(worldSharePct, 2)}%
              </text>
              <text x={180} y={56} fontSize={10} fill="var(--ttd-jade)">
                {uiText(lang, "Player", "Người chơi")}: {formatNum(playerSharePct, 2)}%
              </text>
            </svg>
            <BreakdownTable breakdown={data.conservation} l10n={getWindowL10n()} />
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Regional Price Spreads", "Chênh Lệch Giá Khu Vực")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.spreads.length}</span>
            </h3>

            {topSpreads.length > 0 && (
              <svg
                viewBox={`0 0 360 ${Math.max(60, topSpreads.length * 18 + 16)}`}
                width="100%"
                height={Math.max(60, topSpreads.length * 18 + 16)}
                role="img"
                aria-label={uiText(lang, "Regional price index bars", "Chỉ số giá theo vùng")}
                data-testid="economy-spreads-svg"
                style={{
                  display: "block",
                  border: "1px solid var(--ttd-tile-edge)",
                  borderRadius: 3,
                  backgroundColor: "var(--ttd-recess)",
                }}
              >
                {topSpreads.map((sp, idx) => {
                  const y = 10 + idx * 18;
                  const barW = Math.max(8, (sp.price_index / maxPriceIdx) * 180);
                  const tone =
                    sp.price_index > 1.15
                      ? "var(--ttd-cinnabar-light)"
                      : sp.price_index < 0.9
                        ? "var(--ttd-jade)"
                        : "var(--ttd-amber-wood)";
                  return (
                    <g key={sp.market_id}>
                      <text x={8} y={y + 10} fontSize={9.5} fill="var(--ttd-parchment)">
                        {sp.label.slice(0, 16)}
                      </text>
                      <rect x={122} y={y + 1} width={barW} height={11} rx={2} fill={tone} />
                      <text x={312} y={y + 10} fontSize={9.5} fill="var(--ttd-bone)">
                        {formatNum(sp.price_index, 2)}x
                      </text>
                    </g>
                  );
                })}
              </svg>
            )}

            <table style={TABLE_STYLE}>
              <thead>
                <tr style={{ color: "var(--ttd-brass)", borderBottom: "1px solid var(--ttd-gilt)" }}>
                  <th style={TABLE_CELL_STYLE}>{uiText(lang, "Market", "Phường thị")}</th>
                  <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Index", "Chỉ số")}</th>
                  <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Pool", "Quỹ")}</th>
                </tr>
              </thead>
              <tbody>
                {data.spreads.map((sp) => (
                  <tr key={sp.market_id}>
                    <td style={TABLE_CELL_STYLE}>
                      <button
                        type="button"
                        className="ttd-tooltip-link"
                        onClick={() => navigateToWindow("market", sp.market_id)}
                      >
                        {sp.label}
                      </button>
                    </td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-amber-wood)" }}>
                      {formatNum(sp.price_index, 2)}x
                    </td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-bone-muted)" }}>
                      {formatLt(sp.pool_balance_lt)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </section>
        </>
      )}
    </div>
  );
}

export default EconomyPanel;
