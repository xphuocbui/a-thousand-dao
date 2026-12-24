/**
 * Tab panels for the 5-tab Continental Economy Ledger (`economy/`).
 *
 * Includes real painted trade-good icons (28 verified goods), sects treasury view,
 * markets liquidity bars, and interactive `HistoricalChartCanvas` trend chart.
 */

import type { EconomyDetailView } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { HistoricalChartCanvas } from "../../widgets/HistoricalChartCanvas.js";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  formatLt,
  formatNum,
  navigateToWindow,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  ECONOMY_TRADE_ICON,
  TRADE_GOODS_CATALOG,
  buildEconomyTrendSeries,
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

      <div
        style={{
          display: "grid",
          gridTemplateColumns: "repeat(auto-fill, minmax(150px, 1fr))",
          gap: 6,
        }}
      >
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
              style={{
                flexShrink: 0,
                objectFit: "contain",
                borderRadius: 3,
                backgroundColor: "var(--ttd-lacquer-deep)",
                padding: 2,
              }}
            />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div
                style={{
                  fontSize: "var(--ttd-text-xs)",
                  fontWeight: 700,
                  overflow: "hidden",
                  textOverflow: "ellipsis",
                  whiteSpace: "nowrap",
                }}
              >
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

export function EconomySectsTab({
  data,
  lang,
}: {
  readonly data: EconomyDetailView;
  readonly lang: UiLang;
}) {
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

export function EconomyMarketsTab({
  data,
  lang,
}: {
  readonly data: EconomyDetailView;
  readonly lang: UiLang;
}) {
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
                  <button
                    type="button"
                    className="ttd-tooltip-link"
                    onClick={() => navigateToWindow("market", sp.market_id)}
                  >
                    {sp.label}
                  </button>
                  <div className="ttd-kit-bar-trough" style={{ height: 7, marginTop: 3 }}>
                    <div
                      style={{
                        height: "100%",
                        width: `${Math.max(4, (sp.pool_balance_lt / maxPool) * 100).toFixed(1)}%`,
                        backgroundColor: "var(--ttd-brass-bright)",
                      }}
                    />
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

export function EconomyTrendsTab({
  data,
  lang,
}: {
  readonly data: EconomyDetailView;
  readonly lang: UiLang;
}) {
  const chart = buildEconomyTrendSeries(data);
  return (
    <section style={SECTION_STYLE} data-testid="economy-trends-tab">
      <HistoricalChartCanvas
        title={uiText(
          lang,
          "Continental Money Supply & Liquidity Trends",
          "Xu Hướng Cung Tiền & Thanh Khoản",
        )}
        years={chart.years}
        series={chart.series}
        eras={chart.eras}
        height={240}
        locale={lang}
      />
    </section>
  );
}
