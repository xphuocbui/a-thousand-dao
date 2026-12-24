/**
 * Tab panels for the Continental Economy Ledger (`economy/`).
 *
 * Strictly real live data from `EconomyDetailView` & `AuctionDetailView` —
 * zero synthetic `Math.sin` / `Math.cos` historical series.
 */

import type { AuctionDetailView, EconomyDetailView } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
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
  formatSeason,
  humanizeSlug,
  navigateToWindow,
  resolveItemIcon,
  uiText,
  useWindowQuery,
  type UiLang,
} from "../../components/index.js";
import {
  ECONOMY_TRADE_ICON,
  TRADE_GOODS_CATALOG,
  type GoodCategory,
} from "./economy_helpers.js";

export function EconomyGoodsTab({
  category,
  onChangeCategory,
  searchFolded,
  onSearchChange,
  lang,
}: {
  readonly category: GoodCategory;
  readonly onChangeCategory: (c: GoodCategory) => void;
  readonly searchFolded: string;
  readonly onSearchChange: (folded: string) => void;
  readonly lang: UiLang;
}) {
  const filtered = TRADE_GOODS_CATALOG.filter((g) => {
    if (category !== "all" && g.category !== category) return false;
    if (searchFolded.length === 0) return true;
    return `${g.en} ${g.vi} ${g.id}`.toLowerCase().includes(searchFolded);
  });

  return (
    <section style={SECTION_STYLE} data-testid="economy-goods-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={ECONOMY_TRADE_ICON} alt="" aria-hidden="true" width={16} height={16} />
          {uiText(lang, "Trade Goods Catalog", "Danh Mục Hàng Hóa")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{filtered.length} / {TRADE_GOODS_CATALOG.length}</span>
      </h3>

      <UncontrolledTextInput
        id="economy-goods-search"
        type="search"
        className="ttd-input"
        ariaLabel={uiText(lang, "Filter trade goods", "Lọc hàng hóa")}
        placeholder={uiText(lang, "Search goods...", "Tìm nguyên liệu...")}
        debounceMs={60}
        onDebouncedChange={(_raw, folded) => onSearchChange(folded)}
      />

      <div style={FILTER_ROW_STYLE}>
        {(
          [
            ["all", "All", "Tất cả"],
            ["herb", "Herbs", "Linh thảo"],
            ["ore", "Ores", "Khoáng thạch"],
            ["beast", "Beast", "Yêu thú"],
            ["special", "Special", "Kỳ vật"],
          ] as const
        ).map(([id, en, vi]) => (
          <button
            key={id}
            type="button"
            className={`ttd-btn ttd-btn-compact ${category === id ? "ttd-btn-active" : ""}`}
            onClick={() => onChangeCategory(id)}
          >
            {uiText(lang, en, vi)}
          </button>
        ))}
      </div>

      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(150px, 1fr))", gap: 6 }}>
        {filtered.map((good) => (
          <button
            key={good.id}
            type="button"
            onClick={() => navigateToWindow("market", "")}
            style={{
              display: "flex",
              alignItems: "center",
              gap: 7,
              padding: "6px 7px",
              borderRadius: 4,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-light)",
              color: "var(--ttd-ink-dark)",
              textAlign: "left",
              cursor: "pointer",
            }}
          >
            <img
              src={resolveItemIcon(good.id, good.category)}
              alt={lang === "vi" ? good.vi : good.en}
              width={28}
              height={28}
              style={{ flexShrink: 0, objectFit: "contain", borderRadius: 3, backgroundColor: "var(--ttd-lacquer-deep)", padding: 2 }}
            />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {lang === "vi" ? good.vi : good.en}
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                T{good.tier} · {good.category}
              </div>
            </div>
          </button>
        ))}
      </div>
    </section>
  );
}

export function EconomySectsTab({ data, lang }: { readonly data: EconomyDetailView; readonly lang: UiLang }) {
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Sects & Treasuries", "Ngân Khố Tông Môn")}</span>
        <span style={PILL_BADGE_STYLE}>{data.sect_treasury_count}</span>
      </h3>
      <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
        {uiText(
          lang,
          `${data.sect_treasury_count} active sect treasuries participate in continental MoneyLedger conservation.`,
          `${data.sect_treasury_count} tông môn đang tham gia lưu thông linh thạch đại lục.`,
        )}
      </div>
      <div style={FILTER_ROW_STYLE}>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => navigateToWindow("sect", "")}>
          {uiText(lang, "Open Sect Hall", "Mở Tông Môn")}
        </button>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => navigateToWindow("rankings", "")}>
          {uiText(lang, "View Rankings", "Xem Bảng Xếp Hạng")}
        </button>
      </div>
    </section>
  );
}

export function EconomyMarketsTab({ data, lang }: { readonly data: EconomyDetailView; readonly lang: UiLang }) {
  const maxPool = Math.max(1, ...data.spreads.map((s) => s.pool_balance_lt));
  return (
    <section style={SECTION_STYLE}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Markets & Liquidity", "Phường Thị & Thanh Khoản")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{data.spreads.length}</span>
      </h3>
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
                  {formatLt(sp.pool_balance_lt)}
                </td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </section>
  );
}

/** Real price-index arbitrage spreads derived directly from live `EconomyDetailView::spreads`. */
export function EconomyArbitrageTab({ data, lang }: { readonly data: EconomyDetailView; readonly lang: UiLang }) {
  const sorted = [...data.spreads].sort((a, b) => a.price_index - b.price_index);
  const low = sorted[0] ?? null;
  const high = sorted[sorted.length - 1] ?? null;
  const spreadDelta = low !== null && high !== null ? high.price_index - low.price_index : 0;

  return (
    <section style={SECTION_STYLE} data-testid="economy-arbitrage-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Live Regional Arbitrage", "Chênh Lệch Giá Thực Tế")}</span>
        <span style={PILL_BADGE_STYLE}>Δ {formatNum(spreadDelta * 100, 1)}%</span>
      </h3>
      {low === null || high === null || low.market_id === high.market_id ? (
        <div style={NOTICE_STYLE}>{uiText(lang, "Need at least two active markets to compare price indices.", "Cần ít nhất hai phường thị để so sánh chênh lệch giá.")}</div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Lowest Index:", "Giá thấp nhất:")}{" "}
            <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", low.market_id)}>
              {low.label}
            </button>{" "}
            ({formatNum(low.price_index, 2)}x) → {uiText(lang, "Highest Index:", "Giá cao nhất:")}{" "}
            <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", high.market_id)}>
              {high.label}
            </button>{" "}
            ({formatNum(high.price_index, 2)}x)
          </div>
          <div style={{ overflowX: "auto" }}>
            <table style={TABLE_STYLE}>
              <thead>
                <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                  <th style={TABLE_CELL_STYLE}>{uiText(lang, "Market", "Phường thị")}</th>
                  <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Index", "Chỉ số")}</th>
                  <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "vs Low", "So với đáy")}</th>
                </tr>
              </thead>
              <tbody>
                {sorted.map((sp) => (
                  <tr key={sp.market_id}>
                    <td style={TABLE_CELL_STYLE}>{sp.label}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{formatNum(sp.price_index, 2)}x</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: sp.price_index > low.price_index ? "var(--ttd-jade)" : "var(--ttd-ink-muted)" }}>
                      +{formatNum((sp.price_index - low.price_index) * 100, 1)}%
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </section>
  );
}

/** Live auction sessions pulled directly from `ViewReq::AuctionDetail`. */
export function EconomyAuctionsTab({ lang }: { readonly lang: UiLang }) {
  const auctionQuery = useWindowQuery<AuctionDetailView & { readonly kind: "auction_detail" }>(
    "economy_auctions_live",
    { kind: "auction_detail" },
  );
  const auctions = auctionQuery.data?.auctions ?? [];
  return (
    <section style={SECTION_STYLE} data-testid="economy-auctions-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Active Auctions", "Phiên Đấu Giá Đang Mở")}</span>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => navigateToWindow("auction", "")}>
          {uiText(lang, "Open Hall", "Mở Đấu Giá")}
        </button>
      </h3>
      {auctions.length === 0 ? (
        <div style={NOTICE_STYLE}>{uiText(lang, "No active auctions recorded in WorldDb.", "Hiện chưa có phiên đấu giá nào.")}</div>
      ) : (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Venue", "Địa điểm")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Status", "Trạng thái")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Date", "Thời điểm")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Lots", "Lô")}</th>
              </tr>
            </thead>
            <tbody>
              {auctions.map((a) => (
                <tr key={a.auction_id}>
                  <td style={TABLE_CELL_STYLE}>{a.place_name}</td>
                  <td style={TABLE_CELL_STYLE}>{humanizeSlug(a.status)}</td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>Y{a.year} {formatSeason(a.season, lang)}</td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{a.open_lots}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}

/** Honest live snapshot distribution chart (zero synthetic history). */
export function EconomyTrendsTab({ data, lang }: { readonly data: EconomyDetailView; readonly lang: UiLang }) {
  const spreads = data.spreads.slice(0, 12);
  const maxPool = Math.max(1, ...spreads.map((s) => s.pool_balance_lt));
  return (
    <section style={SECTION_STYLE} data-testid="economy-trends-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "Live Liquidity Snapshot", "Ảnh Chụp Thanh Khoản Hiện Hành")}</span>
        <span style={SUBTLE_LABEL_STYLE}>{spreads.length}</span>
      </h3>
      <div style={NOTICE_STYLE} data-testid="economy-no-history-notice">
        {uiText(
          lang,
          "Seasonal historical time-series recording is not yet stored on EconomyDetailView. Showing live market pool balances only (zero synthetic curves).",
          "Máy chủ EconomyDetailView chưa lưu chuỗi thời gian lịch sử theo mùa. Chỉ hiển thị thanh khoản hiện hành thực tế.",
        )}
      </div>
      {spreads.length > 0 && (
        <svg
          viewBox={`0 0 360 ${Math.max(48, spreads.length * 18 + 14)}`}
          width="100%"
          height={Math.max(48, spreads.length * 18 + 14)}
          role="img"
          aria-label={uiText(lang, "Live market liquidity pool snapshot", "Thanh khoản các phường thị hiện tại")}
          style={{ display: "block", border: "1px solid var(--ttd-parchment-border)", borderRadius: 3, backgroundColor: "var(--ttd-parchment-light)" }}
        >
          {spreads.map((sp, idx) => {
            const y = 8 + idx * 18;
            const barW = Math.max(4, (Math.max(0, sp.pool_balance_lt) / maxPool) * 168);
            return (
              <g key={sp.market_id}>
                <text x={8} y={y + 10} fontSize={10} fill="var(--ttd-ink-dark)">
                  {sp.label.slice(0, 15)}
                </text>
                <rect x={122} y={y + 1} width={barW} height={11} rx={2} fill="var(--ttd-jade)" />
                <text x={296} y={y + 10} fontSize={10} fill="var(--ttd-ink-gilt)">
                  {formatLt(sp.pool_balance_lt)}
                </text>
              </g>
            );
          })}
        </svg>
      )}
    </section>
  );
}
