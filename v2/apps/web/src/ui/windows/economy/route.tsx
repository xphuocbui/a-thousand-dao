/**
 * Auto-registered `economy` warm-parchment 5-tab panel backed by `ViewReq::EconomyDetail`.
 *
 * Tabs: `Overview` (Formula H conservation + spreads SVG with `fontSize >= 10`!),
 * `Trade Goods` (28 verified painted trade-good icons), `Sects & Treasuries`,
 * `Markets & Liquidity`, and `Historical Trends` (`HistoricalChartCanvas`).
 */

import { useState } from "react";
import type { EconomyDetailView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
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
import {
  ECONOMY_BANNER_URL,
  ECONOMY_ICON_URL,
  ECONOMY_LT_URL,
  ECONOMY_TABS,
  type EconomyTabId,
  type GoodCategory,
} from "./economy_helpers.js";
import {
  EconomyArbitrageTab,
  EconomyAuctionsTab,
  EconomyGoodsTab,
  EconomyMarketsTab,
  EconomySectsTab,
  EconomyTrendsTab,
} from "./EconomySubTabs.js";

export const route: WindowRouteMeta = {
  kind: "economy",
  surface: "panel",
  hotkey: "e",
  titleKey: "ui.economy.title",
};

function EconomyPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [tab, setTab] = useState<EconomyTabId>("overview");
  const [goodsCategory, setGoodsCategory] = useState<GoodCategory>("all");
  const [goodsSearch, setGoodsSearch] = useState("");

  const query = useWindowQuery<EconomyDetailView & { readonly kind: "economy_detail" }>(
    "economy_detail",
    { kind: "economy_detail" },
  );

  const data = query.data;
  const maxSupply =
    data !== null ? Math.max(1, data.total_money_m + Math.max(0, data.player_balance)) : 1;
  const playerSharePct =
    data !== null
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
                src={ECONOMY_BANNER_URL}
                alt={uiText(lang, "Continental Economy", "Kinh Tế Đại Lục")}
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
                  <img src={ECONOMY_ICON_URL} alt="" aria-hidden="true" width={26} height={26} />
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)" }}>
                    {uiText(lang, "Continental Economy", "Kinh Tế Đại Lục")}
                  </strong>
                </div>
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
            </div>

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                  <img src={ECONOMY_LT_URL} alt="" aria-hidden="true" width={11} height={11} />
                  {uiText(lang, "World Supply (M)", "Tổng cung (M)")}
                </span>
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

            <div style={FILTER_ROW_STYLE}>
              {ECONOMY_TABS.map((t) => (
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

          {tab === "overview" && (
            <>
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
                    border: "1px solid var(--ttd-parchment-border)",
                    borderRadius: 3,
                    backgroundColor: "var(--ttd-parchment-light)",
                  }}
                >
                  <rect
                    x={14}
                    y={18}
                    width={(332 * worldSharePct) / 100}
                    height={20}
                    rx={2}
                    fill="var(--ttd-brass-bright)"
                  />
                  <rect
                    x={14 + (332 * worldSharePct) / 100}
                    y={18}
                    width={Math.max(2, (332 * playerSharePct) / 100)}
                    height={20}
                    rx={2}
                    fill="var(--ttd-jade)"
                  />
                  <text x={14} y={56} fontSize={10} fill="var(--ttd-ink-dark)">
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
                      border: "1px solid var(--ttd-parchment-border)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-parchment-light)",
                    }}
                  >
                    {topSpreads.map((sp, idx) => {
                      const y = 10 + idx * 18;
                      const barW = Math.max(8, (sp.price_index / maxPriceIdx) * 180);
                      const tone =
                        sp.price_index > 1.15
                          ? "var(--ttd-cinnabar)"
                          : sp.price_index < 0.9
                            ? "var(--ttd-jade)"
                            : "var(--ttd-brass-bright)";
                      return (
                        <g key={sp.market_id}>
                          <text x={8} y={y + 10} fontSize={10} fill="var(--ttd-ink-dark)">
                            {sp.label.slice(0, 15)}
                          </text>
                          <rect x={122} y={y + 1} width={barW} height={11} rx={2} fill={tone} />
                          <text x={312} y={y + 10} fontSize={10} fill="var(--ttd-ink-gilt)">
                            {formatNum(sp.price_index, 2)}x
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
                        <th style={TABLE_CELL_STYLE}>{uiText(lang, "Market", "Phường thị")}</th>
                        <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Index", "Chỉ số")}</th>
                        <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Pool", "Quỹ")}</th>
                      </tr>
                    </thead>
                    <tbody>
                      {data.spreads.slice(0, 8).map((sp) => (
                        <tr key={sp.market_id}>
                          <td style={TABLE_CELL_STYLE}>
                            <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", sp.market_id)}>
                              {sp.label}
                            </button>
                          </td>
                          <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)" }}>
                            {formatNum(sp.price_index, 2)}x
                          </td>
                          <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-muted)" }}>
                            {formatLt(sp.pool_balance_lt)}
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </section>
            </>
          )}

          {tab === "goods" && (
            <EconomyGoodsTab
              category={goodsCategory}
              onChangeCategory={setGoodsCategory}
              searchFolded={goodsSearch}
              onSearchChange={setGoodsSearch}
              lang={lang}
            />
          )}
          {tab === "sects" && <EconomySectsTab data={data} lang={lang} />}
          {tab === "markets" && <EconomyMarketsTab data={data} lang={lang} />}
          {tab === "arbitrage" && <EconomyArbitrageTab data={data} lang={lang} />}
          {tab === "auctions" && <EconomyAuctionsTab lang={lang} />}
          {tab === "trends" && <EconomyTrendsTab data={data} lang={lang} />}
        </>
      )}
    </div>
  );
}

export default EconomyPanel;
