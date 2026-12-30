/**
 * Tab panels for the Continental Economy Ledger (`economy/`).
 *
 * Delegates Trade Goods to `EconomyGoodsLedger`, Arbitrage & Auctions to
 * `EconomyArbitrageAuctionsTabs`, Wonders & Cycles to `EconomyWondersTab`, and mounts
 * `HistoricalChartCanvas` directly inside `EconomyTrendsTab` above live liquidity bars.
 */

import type { EconomyDetailView, MarketPriceDto, WorldLegendsView } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  formatLt,
  formatNum,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { HistoricalChartCanvas } from "../../widgets/HistoricalChartCanvas.js";
import type { AggregatedGoodQuote, GoodCategory } from "./economy_helpers.js";
import { buildEconomyChartLedgerInput } from "./economy_catalog_meta.js";
import { EconomyGoodsLedger } from "./EconomyGoodsLedger.js";
export { EconomyArbitrageTab, EconomyAuctionsTab } from "./EconomyArbitrageAuctionsTabs.js";
export { EconomyWondersTab } from "./EconomyWondersTab.js";

export interface SectTreasuryLike {
  readonly sect_id: string;
  readonly name: string;
  readonly treasury_lt: number;
  readonly member_count?: number;
}

export type ExtendedEconomyDetailView = EconomyDetailView & {
  readonly sect_treasuries?: readonly SectTreasuryLike[];
};

const EMPTY_PRICE_MAP: ReadonlyMap<string, MarketPriceDto> = new Map();

export function EconomyGoodsTab({
  category,
  onChangeCategory,
  rawSearch,
  searchFolded,
  onSearchChange,
  priceByGoodId = EMPTY_PRICE_MAP,
  aggregatedByGoodId,
  initialSelectedGoodId = null,
  unlockedCraftGoodIds,
  localMarketId = null,
  marketName = null,
  spreads = [],
  lang,
}: {
  readonly category: GoodCategory;
  readonly onChangeCategory: (c: GoodCategory) => void;
  readonly rawSearch: string;
  readonly searchFolded: string;
  readonly onSearchChange: (raw: string, folded: string) => void;
  readonly priceByGoodId?: ReadonlyMap<string, MarketPriceDto>;
  readonly aggregatedByGoodId?: ReadonlyMap<string, AggregatedGoodQuote>;
  readonly initialSelectedGoodId?: string | null;
  readonly unlockedCraftGoodIds?: ReadonlySet<string>;
  readonly localMarketId?: string | null;
  readonly marketName?: string | null;
  readonly spreads?: EconomyDetailView["spreads"];
  readonly lang: UiLang;
}) {
  return (
    <EconomyGoodsLedger
      category={category}
      onChangeCategory={onChangeCategory}
      rawSearch={rawSearch}
      searchFolded={searchFolded}
      onSearchChange={onSearchChange}
      priceByGoodId={priceByGoodId}
      {...(aggregatedByGoodId !== undefined ? { aggregatedByGoodId } : {})}
      initialSelectedGoodId={initialSelectedGoodId}
      {...(unlockedCraftGoodIds !== undefined ? { unlockedCraftGoodIds } : {})}
      localMarketId={localMarketId}
      marketName={marketName}
      spreads={spreads}
      onOpenMarketGood={(id) => {
        navigateToWindow("market", localMarketId ?? "", id);
      }}
      lang={lang}
    />
  );
}

export function EconomySectsTab({ data, lang }: { readonly data: ExtendedEconomyDetailView; readonly lang: UiLang }) {
  const treasuries = data.sect_treasuries ?? [];
  const hasMembers = treasuries.some((st) => typeof st.member_count === "number");
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Sects & Treasuries", "Ngân Khố Tông Môn", "宗门库藏")}</span>
        <span style={PILL_BADGE_STYLE}>{data.sect_treasury_count}</span>
      </h3>
      {treasuries.length > 0 ? (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn", "宗门")}</th>
                {hasMembers && (
                  <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Members", "Đệ tử", "弟子")}</th>
                )}
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Treasury", "Quốc khố", "库藏")}</th>
              </tr>
            </thead>
            <tbody>
              {treasuries.map((st) => (
                <tr key={st.sect_id}>
                  <td style={TABLE_CELL_STYLE}>
                    <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("sect", st.sect_id)}>
                      {st.name}
                    </button>
                  </td>
                  {hasMembers && (
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-muted)" }}>
                      {typeof st.member_count === "number" ? formatNum(st.member_count, 0) : "—"}
                    </td>
                  )}
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                    {formatLt(st.treasury_lt, lang)}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(
            lang,
            `${data.sect_treasury_count} active sect treasuries participate in continental MoneyLedger conservation.`,
            `${data.sect_treasury_count} tông môn đang tham gia lưu thông linh thạch đại lục.`,
            `共有 ${data.sect_treasury_count} 个宗门国库参与天下灵石账本守恒。`,
          )}
        </div>
      )}
      <div style={FILTER_ROW_STYLE}>
        <button type="button" className="ttd-wood-btn" onClick={() => navigateToWindow("sect", "")}>
          {uiText(lang, "Open Sect Hall", "Mở Tông Môn", "打开宗门")}
        </button>
        <button type="button" className="ttd-wood-btn" onClick={() => navigateToWindow("rankings", "")}>
          {uiText(lang, "View Rankings", "Xem Bảng Xếp Hạng", "查看榜单")}
        </button>
      </div>
    </section>
  );
}

export function EconomyMarketsTab({ data, lang }: { readonly data: EconomyDetailView; readonly lang: UiLang }) {
  const summaries = Array.isArray(data.market_summaries) && data.market_summaries.length > 0 ? data.market_summaries : null;
  const rows = summaries ?? data.spreads.map((sp) => ({
    market_id: sp.market_id,
    name: sp.label,
    price_index: sp.price_index,
    pool_balance_lt: sp.pool_balance_lt,
    pool_spendable_lt: sp.pool_balance_lt,
    listed_goods_count: 0,
    showcase_count: 0,
    chronic_shortages: [] as string[],
    war_severed_links: 0,
    route_eta_seasons: null as number | null,
  }));
  const maxPool = Math.max(1, ...rows.map((s) => s.pool_balance_lt));
  const truncated = rows.length < data.market_count;
  return (
    <section style={SECTION_STYLE} data-testid="economy-markets-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Markets & Liquidity", "Phường Thị & Thanh Khoản", "坊市与流动性")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{truncated ? `${rows.length} / ${data.market_count}` : rows.length}</span>
      </h3>
      {truncated && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="economy-markets-truncated-note">
          {uiText(
            lang,
            `Showing ${rows.length} sampled markets out of ${data.market_count} active markets.`,
            `Hiển thị ${rows.length} mẫu trên tổng ${data.market_count} phường thị.`,
            `当前显示 ${data.market_count} 个活跃坊市中的 ${rows.length} 条坊市数据。`,
          )}
        </div>
      )}
      <div style={{ overflowX: "auto" }}>
        <table style={TABLE_STYLE}>
          <thead>
            <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
              <th style={TABLE_CELL_STYLE}>{uiText(lang, "Market", "Phường thị", "坊市")}</th>
              <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Index", "Chỉ số", "指数")}</th>
              <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Pool / Spendable", "Quỹ / Khả dụng", "公池 / 可用")}</th>
              {summaries !== null && (
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Stock / ETA", "Hàng / Lộ trình", "货品 / 行程")}</th>
              )}
            </tr>
          </thead>
          <tbody>
            {rows.map((sp) => (
              <tr key={sp.market_id} data-testid={`economy-market-row-${sp.market_id}`}>
                <td style={TABLE_CELL_STYLE}>
                  <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                    <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", sp.market_id)}>
                      {sp.name}
                    </button>
                    {sp.chronic_shortages.length > 0 && (
                      <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-delta-warn)", color: "var(--ttd-delta-warn)" }}>
                        {uiText(lang, `${sp.chronic_shortages.length} scarce`, `${sp.chronic_shortages.length} khan`, `${sp.chronic_shortages.length}缺货`)}
                      </span>
                    )}
                    {sp.war_severed_links > 0 && (
                      <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-cinnabar-light)", color: "var(--ttd-cinnabar-light)" }}>
                        {uiText(lang, `${sp.war_severed_links} severed`, `${sp.war_severed_links} đứt tuyến`, `${sp.war_severed_links}断路`)}
                      </span>
                    )}
                  </div>
                  <div className="ttd-kit-bar-trough" style={{ height: 7, marginTop: 3 }}>
                    <div style={{ height: "100%", width: `${Math.max(4, (sp.pool_balance_lt / maxPool) * 100).toFixed(1)}%`, backgroundColor: "var(--ttd-brass-bright)" }} />
                  </div>
                </td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                  {formatNum(sp.price_index, 2)}x
                </td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                  <div>{formatLt(sp.pool_balance_lt, lang)}</div>
                  {summaries !== null && (
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: sp.pool_spendable_lt > 0 ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}>
                      {uiText(lang, "Spendable", "Khả dụng", "可用")}: {formatLt(sp.pool_spendable_lt, lang)}
                    </div>
                  )}
                </td>
                {summaries !== null && (
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                    <div>
                      {sp.listed_goods_count} {uiText(lang, "goods", "hàng", "货")} · {sp.showcase_count} {uiText(lang, "lots", "lô", "珍")}
                    </div>
                    {typeof sp.route_eta_seasons === "number" && (
                      <div>
                        {sp.route_eta_seasons <= 0
                          ? uiText(lang, "Here", "Tại đây", "在场")
                          : `ETA ${formatNum(sp.route_eta_seasons, sp.route_eta_seasons % 1 === 0 ? 0 : 1)}s`}
                      </div>
                    )}
                  </td>
                )}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  );
}

/** Interactive `HistoricalChartCanvas` (5 v1 modes, dual Y-axis) paired with Live Liquidity Snapshot bars. */
export function EconomyTrendsTab({
  data,
  legends = null,
  lang,
}: {
  readonly data: EconomyDetailView;
  readonly legends?: WorldLegendsView | null;
  readonly lang: UiLang;
}) {
  const spreads = data.spreads.slice(0, 12);
  const maxPool = Math.max(1, ...spreads.map((s) => s.pool_balance_lt));
  const svgH = Math.max(48, spreads.length * 18 + 14);
  const chartLedger = buildEconomyChartLedgerInput(data, legends);
  const annualPointCount = data.annual_series?.years.length ?? 0;
  const hasLiveMultiYear = annualPointCount >= 2;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="economy-trends-tab">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
        <span
          style={{
            ...PILL_BADGE_STYLE,
            color: hasLiveMultiYear ? "var(--ttd-jade)" : "var(--ttd-ink-muted)",
            borderColor: hasLiveMultiYear ? "var(--ttd-jade)" : "var(--ttd-sepia-line)",
          }}
          data-testid="economy-history-mode-badge"
          data-mode={hasLiveMultiYear ? "live_multi_year" : "snapshot"}
        >
          {hasLiveMultiYear
            ? uiText(
                lang,
                `Live History · ${annualPointCount} annual samples`,
                `Lịch Sử Thực · ${annualPointCount} mốc năm`,
                `实时历史 · ${annualPointCount} 个年度样本`,
              )
            : uiText(
                lang,
                "Snapshot Projection · 1 year",
                "Ảnh Chụp Hiện Hành · 1 năm",
                "当前快照 · 单年投影",
              )}
        </span>
      </div>
      <HistoricalChartCanvas
        title={uiText(lang, "Continental Economy & Historical Trends", "Xu Hướng Kinh Tế & Lịch Sử Đại Lục", "天下经济与历史走势")}
        mode="economy_wars"
        showModeSwitcher
        ledger={chartLedger}
        height={286}
        locale={lang}
      />

      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Live Liquidity Snapshot", "Ảnh Chụp Thanh Khoản Hiện Hành", "实时流动性快照")}</span>
          <span style={SUBTLE_LABEL_STYLE}>
            {spreads.length < data.market_count ? `${spreads.length} / ${data.market_count}` : spreads.length}
          </span>
        </h3>
        <div style={NOTICE_STYLE} data-testid="economy-no-history-notice">
          {uiText(
            lang,
            "Live Pool Liquidity Across Active Markets",
            "Thanh Khoản Công Trì Thực Tế Tại Các Phường Thị Hoạt Động",
            "活跃坊市实时公池流动性",
          )}
        </div>
        {spreads.length > 0 && (
          <svg
            viewBox={`0 0 780 ${svgH}`}
            width="100%"
            height={svgH}
            role="img"
            aria-label={uiText(lang, "Live market liquidity pool snapshot", "Thanh khoản các phường thị hiện tại", "坊市流动性快照")}
            style={{ display: "block", border: "1px solid var(--ttd-parchment-border)", borderRadius: 3, backgroundColor: "var(--ttd-parchment-base)" }}
          >
            <defs>
              <clipPath id="eco-trends-label-clip">
                <rect x={8} y={0} width={212} height={svgH} />
              </clipPath>
            </defs>
            {spreads.map((sp, idx) => {
              const y = 8 + idx * 18;
              const barW = Math.max(6, (Math.max(0, sp.pool_balance_lt) / maxPool) * 440);
              return (
                <g key={sp.market_id}>
                  <title>{`${sp.label}: ${formatLt(sp.pool_balance_lt, lang)}`}</title>
                  <text x={12} y={y + 10} fontSize={11} fill="var(--ttd-ink-dark)" clipPath="url(#eco-trends-label-clip)">
                    {sp.label}
                  </text>
                  <rect x={232} y={y + 1} width={barW} height={11} rx={2} fill="var(--ttd-jade)" />
                  <text x={768} y={y + 10} fontSize={11} textAnchor="end" fill="var(--ttd-ink-gilt)">
                    {formatLt(sp.pool_balance_lt, lang)}
                  </text>
                </g>
              );
            })}
          </svg>
        )}
      </section>
    </div>
  );
}
