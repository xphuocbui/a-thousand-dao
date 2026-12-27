/**
 * Tab panels for the Continental Economy Ledger (`economy/`).
 *
 * Delegates the Trade Goods view to the v1 dual-pane `EconomyGoodsLedger` while
 * preserving all exported tab components & static test contracts (`zero #hex`).
 */

import type { AuctionDetailView, EconomyDetailView, MarketPriceDto } from "@ttd/bridge-types";
import {
  ERROR_NOTICE_STYLE,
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
  formatSeason,
  formatUserCommandError,
  humanizeSlug,
  navigateToWindow,
  uiText,
  useWindowQuery,
  type UiLang,
} from "../../components/index.js";
import type { AggregatedGoodQuote, GoodCategory } from "./economy_helpers.js";
import { EconomyGoodsLedger } from "./EconomyGoodsLedger.js";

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
      marketName={marketName}
      spreads={spreads}
      onOpenMarketGood={(id) => {
        const good = { id };
        navigateToWindow("market", "", good.id);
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
  const maxPool = Math.max(1, ...data.spreads.map((s) => s.pool_balance_lt));
  const truncated = data.spreads.length < data.market_count;
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Markets & Liquidity", "Phường Thị & Thanh Khoản", "坊市与流动性")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{truncated ? `${data.spreads.length} / ${data.market_count}` : data.spreads.length}</span>
      </h3>
      {truncated && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="economy-markets-truncated-note">
          {uiText(
            lang,
            `Showing ${data.spreads.length} sampled spreads out of ${data.market_count} active markets.`,
            `Hiển thị ${data.spreads.length} mẫu trên tổng ${data.market_count} phường thị.`,
            `当前显示 ${data.market_count} 个活跃坊市中的 ${data.spreads.length} 条价差样本。`,
          )}
        </div>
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
            {data.spreads.map((sp) => (
              <tr key={sp.market_id}>
                <td style={TABLE_CELL_STYLE}>
                  <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", sp.market_id)}>
                    {sp.label}
                  </button>
                  <div className="ttd-kit-bar-trough" style={{ height: 7, marginTop: 3 }}>
                    <div style={{ height: "100%", width: `${Math.max(4, (sp.pool_balance_lt / maxPool) * 100).toFixed(1)}%`, backgroundColor: "var(--ttd-brass-bright)" }} />
                  </div>
                </td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                  {formatNum(sp.price_index, 2)}x
                </td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-muted)" }}>
                  {formatLt(sp.pool_balance_lt, lang)}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  );
}

/** Real price-index arbitrage spreads derived directly from live `EconomyDetailView::spreads` with liquidity badges. */
export function EconomyArbitrageTab({ data, lang }: { readonly data: EconomyDetailView; readonly lang: UiLang }) {
  const sorted = [...data.spreads].sort((a, b) => a.price_index - b.price_index);
  const low = sorted[0] ?? null;
  const high = sorted[sorted.length - 1] ?? null;
  const spreadRelPct =
    low !== null && high !== null && low.price_index > 0
      ? (high.price_index / low.price_index - 1) * 100
      : 0;

  return (
    <section style={SECTION_STYLE} data-testid="economy-arbitrage-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Live Regional Arbitrage", "Chênh Lệch Giá Thực Tế", "实时区域套利")}</span>
        <span style={PILL_BADGE_STYLE}>Δ {formatNum(spreadRelPct, 1)}%</span>
      </h3>
      {low === null || high === null || low.market_id === high.market_id ? (
        <div style={NOTICE_STYLE}>{uiText(lang, "Need at least two active markets to compare price indices.", "Cần ít nhất hai phường thị để so sánh chênh lệch giá.", "至少需要两个活跃坊市方可对比价差。")}</div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Lowest Index:", "Giá thấp nhất:", "最低指数：")}{" "}
            <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", low.market_id)}>
              {low.label}
            </button>{" "}
            ({formatNum(low.price_index, 2)}x) → {uiText(lang, "Highest Index:", "Giá cao nhất:", "最高指数：")}{" "}
            <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", high.market_id)}>
              {high.label}
            </button>{" "}
            ({formatNum(high.price_index, 2)}x)
          </div>
          <div style={{ overflowX: "auto" }}>
            <table style={TABLE_STYLE}>
              <thead>
                <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                  <th style={TABLE_CELL_STYLE}>{uiText(lang, "Market", "Phường thị", "坊市")}</th>
                  <th style={TABLE_CELL_STYLE}>{uiText(lang, "Liquidity", "Thanh khoản", "流动性")}</th>
                  <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Index", "Chỉ số", "指数")}</th>
                  <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "vs Low", "So với đáy", "较最低")}</th>
                </tr>
              </thead>
              <tbody>
                {sorted.map((sp) => {
                  const liquid = sp.pool_balance_lt >= 200;
                  return (
                    <tr key={sp.market_id}>
                      <td style={TABLE_CELL_STYLE}>
                        <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", sp.market_id)}>
                          {sp.label}
                        </button>
                      </td>
                      <td style={TABLE_CELL_STYLE}>
                        <span style={{ ...PILL_BADGE_STYLE, borderColor: liquid ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)", color: liquid ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}>
                          {liquid
                            ? uiText(lang, "Liquid", "Sẵn sàng", "充足")
                            : uiText(lang, "Low Pool", "Quỹ cạn", "不足")}
                        </span>
                      </td>
                      <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{formatNum(sp.price_index, 2)}x</td>
                      <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: sp.price_index > low.price_index ? "var(--ttd-jade)" : "var(--ttd-ink-muted)" }}>
                        +{formatNum(low.price_index > 0 ? (sp.price_index / low.price_index - 1) * 100 : 0, 1)}%
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </section>
  );
}

/** Live auction sessions pulled directly from `ViewReq::AuctionDetail` with clickable venue links. */
export function EconomyAuctionsTab({ lang }: { readonly lang: UiLang }) {
  const auctionQuery = useWindowQuery<AuctionDetailView & { readonly kind: "auction_detail" }>(
    "economy_auctions_live",
    { kind: "auction_detail", auction_id: null },
  );
  const auctions = auctionQuery.data?.auctions ?? [];
  return (
    <section style={SECTION_STYLE} data-testid="economy-auctions-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Active Auctions", "Phiên Đấu Giá Đang Mở", "当前拍卖会")}</span>
        <button type="button" className="ttd-wood-btn" onClick={() => navigateToWindow("auction", "")}>
          {uiText(lang, "Open Hall", "Mở Đấu Giá", "前往拍卖行")}
        </button>
      </h3>
      {auctionQuery.loading && auctionQuery.data === null && (
        <div style={NOTICE_STYLE} data-testid="economy-auctions-loading">
          {uiText(lang, "Loading active auctions...", "Đang tải phiên đấu giá...", "正在载入拍卖会...")}
        </div>
      )}
      {auctionQuery.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="economy-auctions-error">
          {formatUserCommandError({ ok: false, message: auctionQuery.error, errorCode: null }, lang)}
        </div>
      )}
      {auctionQuery.data !== null && auctions.length === 0 ? (
        <div style={NOTICE_STYLE}>{uiText(lang, "No active auctions recorded in WorldDb.", "Hiện chưa có phiên đấu giá nào.", "暂无进行中的拍卖会。")}</div>
      ) : auctions.length > 0 ? (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Venue", "Địa điểm", "场地")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Status", "Trạng thái", "状态")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Date", "Thời điểm", "时间")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Lots", "Lô", "拍品")}</th>
              </tr>
            </thead>
            <tbody>
              {auctions.map((a) => (
                <tr key={a.auction_id}>
                  <td style={TABLE_CELL_STYLE}>
                    <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("auction", a.auction_id)}>
                      {a.place_name}
                    </button>
                  </td>
                  <td style={TABLE_CELL_STYLE}>{humanizeSlug(a.status)}</td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>Y{a.year} {formatSeason(a.season, lang)}</td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{a.open_lots}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : null}
    </section>
  );
}

/** Honest live snapshot distribution chart with SVG `<clipPath>` and `<title>` tooltips. */
export function EconomyTrendsTab({ data, lang }: { readonly data: EconomyDetailView; readonly lang: UiLang }) {
  const spreads = data.spreads.slice(0, 12);
  const maxPool = Math.max(1, ...spreads.map((s) => s.pool_balance_lt));
  const svgH = Math.max(48, spreads.length * 18 + 14);
  return (
    <section style={SECTION_STYLE} data-testid="economy-trends-tab">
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
  );
}
