/**
 * Auto-registered `economy` warm-parchment 7-tab panel backed by `ViewReq::EconomyDetail`.
 *
 * Fixes RC08-P2-04 (`zh_CN`), RC08-P2-10 & RC08-P3-10 (fixed stale "5-tab" /
 * `HistoricalChartCanvas` comments, SVG `<clipPath>` + `<title>` tooltips),
 * and RC08-P3-09 (ARIA `tablist`/`tab` + removed redundant tooltip portal).
 */

import { useState } from "react";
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
  dispatchWindowCommand,
  formatLt,
  formatNum,
  formatUserCommandError,
  getWindowL10n,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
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
  type ExtendedEconomyDetailView,
} from "./EconomySubTabs.js";

export const route: WindowRouteMeta = {
  kind: "economy",
  surface: "panel",
  hotkey: "e",
  titleKey: "ui.economy.title",
};

function EconomyPanel({ locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const [tab, setTab] = useState<EconomyTabId>("overview");
  const [goodsCategory, setGoodsCategory] = useState<GoodCategory>("all");
  const [goodsRawSearch, setGoodsRawSearch] = useState("");
  const [goodsSearch, setGoodsSearch] = useState("");
  const [busyCmd, setBusyCmd] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);

  const query = useWindowQuery<ExtendedEconomyDetailView & { readonly kind: "economy_detail" }>(
    "economy_detail",
    { kind: "economy_detail" },
  );

  const handleEnterEvergreen = async (): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "world_misc_op",
      op: "enter_evergreen_tournament",
      target_id: null,
      aux_id: null,
      flag: null,
    });
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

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
  const spreadsSvgH = Math.max(60, topSpreads.length * 18 + 16);

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-economy">
      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="economy-command-status"
        >
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Auditing MoneyLedger flows...", "Đang kiểm toán lưu thông linh thạch...", "正在审计灵石账本流向...")}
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
                src={ECONOMY_BANNER_URL}
                alt={uiText(lang, "Continental Economy", "Kinh Tế Đại Lục", "大陆经济")}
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
                    {uiText(lang, "Continental Economy", "Kinh Tế Đại Lục", "大陆经济")}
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
                    ? uiText(lang, "Ledger Sealed", "Sổ Cân Bằng", "账本守恒")
                    : uiText(lang, "Ledger Drift", "Lệch Sổ", "账本偏移")}
                </span>
              </div>
            </div>

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                  <img src={ECONOMY_LT_URL} alt="" aria-hidden="true" width={11} height={11} />
                  {uiText(lang, "World Supply (M)", "Tổng cung (M)", "总供给 (M)")}
                </span>
                <span style={KPI_VALUE_STYLE} data-testid="economy-total-m">
                  {formatLt(data.total_money_m)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Player Purse", "Túi người chơi", "玩家私库")}</span>
                <span style={KPI_VALUE_STYLE}>{formatLt(data.player_balance)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Formula H Gap", "Sai số H", "公式H误差")}</span>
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
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Markets / Sects", "Chợ / Tông môn", "坊市/宗门")}</span>
                <span style={KPI_VALUE_STYLE}>
                  {data.market_count} / {data.sect_treasury_count}
                </span>
              </div>
            </div>

            <div role="tablist" aria-label={uiText(lang, "Economy tabs", "Mục kinh tế", "经济分页")} style={FILTER_ROW_STYLE}>
              {ECONOMY_TABS.map((t) => (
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
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                style={{ marginLeft: "auto" }}
                disabled={busyCmd || locked}
                data-testid="btn-economy-enter-evergreen"
                onClick={() => void handleEnterEvergreen()}
              >
                {uiText(lang, "Enter Evergreen Tournament", "Dự Đại Hội Thường Thanh", "参加常青大会")}
              </button>
            </div>
          </section>

          {tab === "overview" && (
            <>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "MoneyLedger Conservation", "Biểu Đồ Bảo Toàn", "账本守恒图")}</span>
                </h3>
                <svg
                  viewBox="0 0 360 72"
                  width="100%"
                  height={72}
                  role="img"
                  aria-label={uiText(lang, "MoneyLedger supply share chart", "Biểu đồ tỷ trọng tiền tệ", "灵石供给占比图")}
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
                  {playerSharePct > 0 && (
                    <rect
                      x={14 + (332 * worldSharePct) / 100}
                      y={18}
                      width={(332 * playerSharePct) / 100}
                      height={20}
                      rx={2}
                      fill="var(--ttd-jade)"
                    />
                  )}
                  <text x={14} y={56} fontSize={10} fill="var(--ttd-ink-dark)">
                    {uiText(lang, "World", "Thế giới", "天下")}: {formatNum(worldSharePct, 2)}%
                  </text>
                  <text x={180} y={56} fontSize={10} fill="var(--ttd-jade)">
                    {uiText(lang, "Player", "Người chơi", "玩家")}: {formatNum(playerSharePct, 2)}%
                  </text>
                </svg>
                <BreakdownTable breakdown={data.conservation} l10n={getWindowL10n()} />
              </section>

              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Regional Price Spreads", "Chênh Lệch Giá Khu Vực", "区域价差")}</span>
                  <span style={SUBTLE_LABEL_STYLE} data-testid="economy-spreads-count">
                    {data.spreads.length < data.market_count
                      ? `${data.spreads.length} / ${data.market_count}`
                      : data.spreads.length}
                  </span>
                </h3>
                {topSpreads.length > 0 && (
                  <svg
                    viewBox={`0 0 360 ${spreadsSvgH}`}
                    width="100%"
                    height={spreadsSvgH}
                    role="img"
                    aria-label={uiText(lang, "Regional price index bars", "Chỉ số giá theo vùng", "区域物价指数")}
                    data-testid="economy-spreads-svg"
                    style={{
                      display: "block",
                      border: "1px solid var(--ttd-parchment-border)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-parchment-light)",
                    }}
                  >
                    <defs>
                      <clipPath id="eco-spreads-label-clip">
                        <rect x={4} y={0} width={114} height={spreadsSvgH} />
                      </clipPath>
                    </defs>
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
                          <title>{`${sp.label}: ${formatNum(sp.price_index, 2)}x (${formatLt(sp.pool_balance_lt)})`}</title>
                          <text x={8} y={y + 10} fontSize={10} fill="var(--ttd-ink-dark)" clipPath="url(#eco-spreads-label-clip)">
                            {sp.label}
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
                        <th style={TABLE_CELL_STYLE}>{uiText(lang, "Market", "Phường thị", "坊市")}</th>
                        <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Index", "Chỉ số", "指数")}</th>
                        <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Pool", "Quỹ", "公池")}</th>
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
              rawSearch={goodsRawSearch}
              searchFolded={goodsSearch}
              onSearchChange={(raw, folded) => {
                setGoodsRawSearch(raw);
                setGoodsSearch(folded);
              }}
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
