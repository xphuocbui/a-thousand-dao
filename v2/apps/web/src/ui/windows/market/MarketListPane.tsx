/**
 * Left column of the Market Buy split view matching v1 `06_market.png`:
 * - Clickable Realized Net Arbitrage warm banner (`Open Arbitrage Ledger`).
 * - Grouped scrollable list (`GEAR`, `ARTS`, `BULK GOODS`) with real painted icons,
 *   item names, tier/rarity subtitles, prices, and colored price-delta badges.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { formatNum, navigateToWindow, type UiLang } from "../../components/index.js";
import {
  MARKET_LIST_ROW_STYLE,
  formatPriceDelta,
  marketIconSocketStyle,
  trMarket,
  type MarketListing,
} from "./market_helpers.js";

export interface MarketListPaneProps {
  readonly listings: readonly MarketListing[];
  readonly selectedId: string | null;
  readonly onSelect: (id: string) => void;
  readonly spreadsCount: number;
  readonly readyRoutes: number;
  readonly blockedRoutes: number;
  readonly lang: UiLang;
}

function ListingSectionHeader({
  icon,
  label,
  count,
}: {
  readonly icon: string;
  readonly label: string;
  readonly count: number;
}) {
  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        gap: 6,
        padding: "3px 4px",
        borderBottom: "1px solid var(--ttd-sepia-line)",
        fontFamily: "var(--ttd-font-heading)",
        fontSize: "var(--ttd-text-compact)",
        fontWeight: 700,
        letterSpacing: "0.04em",
        textTransform: "uppercase",
        color: "var(--ttd-ink-dark)",
      }}
    >
      <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
        <img src={icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
        {label} ({count})
      </span>
      <img
        src="/assets/ui/ornaments/divider_brass_filigree.png"
        alt=""
        aria-hidden="true"
        style={{ width: 64, height: 6, objectFit: "contain", opacity: 0.65 }}
      />
    </div>
  );
}

/** Grouped scrollable market listings column with Realized Net Arbitrage banner. */
export function MarketListPane({
  listings,
  selectedId,
  onSelect,
  spreadsCount,
  readyRoutes,
  blockedRoutes,
  lang,
}: MarketListPaneProps) {
  const gear = listings.filter((l) => l.section === "gear");
  const arts = listings.filter((l) => l.section === "arts");
  const bulk = listings.filter((l) => l.section === "bulk");

  const renderGroup = (
    key: string,
    title: string,
    icon: string,
    rows: readonly MarketListing[],
  ) => {
    if (rows.length === 0) return null;
    return (
      <div key={key} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
        <ListingSectionHeader icon={icon} label={title} count={rows.length} />
        {rows.map((item) => {
          const isSelected = item.id === selectedId;
          const delta = formatPriceDelta(item.priceIndex);
          const nameColor =
            item.grade >= 2
              ? "var(--ttd-rarity-2)"
              : item.grade === 1
                ? "var(--ttd-rarity-1)"
                : "var(--ttd-ink-dark)";
          return (
            <button
              key={item.id}
              type="button"
              onClick={() => onSelect(item.id)}
              data-testid={`market-row-${item.id}`}
              style={{
                ...MARKET_LIST_ROW_STYLE,
                border: isSelected
                  ? "1.5px solid var(--ttd-brass-bright)"
                  : "1px solid var(--ttd-parchment-border)",
                backgroundColor: isSelected
                  ? "var(--ttd-parchment-card)"
                  : "var(--ttd-parchment-light)",
                boxShadow: isSelected
                  ? "inset 0 0 0 1px var(--ttd-sepia-line)"
                  : "none",
              }}
            >
              <span style={marketIconSocketStyle(34)}>
                <img
                  src={item.iconUrl}
                  alt=""
                  width={30}
                  height={30}
                  style={{ objectFit: "contain", display: "block" }}
                />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div
                  style={{
                    fontWeight: 700,
                    fontSize: "var(--ttd-text-compact)",
                    color: nameColor,
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                    whiteSpace: "nowrap",
                  }}
                >
                  {item.name}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {item.subtitle}
                </div>
              </div>
              <div
                style={{
                  display: "flex",
                  flexDirection: "column",
                  alignItems: "flex-end",
                  gap: 2,
                  flexShrink: 0,
                }}
              >
                <span
                  style={{
                    display: "inline-flex",
                    alignItems: "center",
                    gap: 3,
                    fontSize: "var(--ttd-text-compact)",
                    fontWeight: 700,
                    color: "var(--ttd-delta-neg)",
                    fontVariantNumeric: "tabular-nums",
                  }}
                >
                  <img
                    src="/assets/icons/hud/res_linh_thach.png"
                    alt=""
                    width={12}
                    height={12}
                    style={{ objectFit: "contain" }}
                  />
                  {formatNum(item.priceLt, item.priceLt >= 100 ? 0 : 1)}
                </span>
                <span
                  style={{
                    fontSize: "var(--ttd-text-xs)",
                    fontWeight: 700,
                    padding: "0 4px",
                    borderRadius: 2,
                    border: `1px solid ${delta.borderVar}`,
                    backgroundColor: delta.bgVar,
                    color: delta.colorVar,
                    fontVariantNumeric: "tabular-nums",
                    whiteSpace: "nowrap",
                  }}
                >
                  {delta.label}
                </span>
              </div>
            </button>
          );
        })}
      </div>
    );
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, minWidth: 0 }}>
      {/* Realized Net Arbitrage warm banner matching 06_market.png */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 6,
          padding: "6px 8px",
          borderRadius: 3,
          border: "1px solid var(--ttd-sepia-line)",
          backgroundColor: "var(--ttd-parchment-card)",
        }}
      >
        <div style={{ minWidth: 0, fontSize: "var(--ttd-text-xs)", lineHeight: 1.3 }}>
          <div style={{ fontWeight: 700, color: readyRoutes > 0 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)" }}>
            {trMarket(
              lang,
              `Arbitrage: ${readyRoutes} ready route(s) · ${blockedRoutes} blocked`,
              `Chênh lệch giá: ${readyRoutes} tuyến sẵn sàng · ${blockedRoutes} bị chặn`,
              `套利路线：${readyRoutes} 条可行 · ${blockedRoutes} 条受阻`,
            )}
          </div>
          <div style={{ color: "var(--ttd-ink-muted)" }}>
            {trMarket(
              lang,
              `${spreadsCount} regional markets tracked`,
              `${spreadsCount} phường thị đang theo dõi`,
              `已追踪 ${spreadsCount} 个区域坊市`,
            )}
          </div>
        </div>
        <button
          type="button"
          onClick={() => navigateToWindow("economy")}
          style={{
            flexShrink: 0,
            padding: "4px 7px",
            borderRadius: 3,
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-tab-active-bg)",
            color: "var(--ttd-gold-tab)",
            fontFamily: "var(--ttd-font-body)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
            cursor: "pointer",
            whiteSpace: "nowrap",
          }}
        >
          {trMarket(lang, "Open Ledger", "Sổ Kinh Tế", "打开账簿")}
        </button>
      </div>

      {/* Scrollable grouped list */}
      <div
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 8,
          maxHeight: 330,
          overflowY: "auto",
          paddingRight: 2,
        }}
      >
        {listings.length === 0 ? (
          <div
            style={{
              padding: "16px 10px",
              textAlign: "center",
              fontSize: "var(--ttd-text-compact)",
              color: "var(--ttd-ink-muted)",
              border: "1px solid var(--ttd-parchment-border)",
              borderRadius: 3,
              backgroundColor: "var(--ttd-parchment-light)",
            }}
          >
            {trMarket(lang, "No market listings match this filter.", "Không có hàng hóa phù hợp bộ lọc.", "没有符合筛选条件的货品。")}
          </div>
        ) : (
          <>
            {renderGroup("gear", trMarket(lang, "GEAR", "PHÁP BẢO", "法宝"), "/assets/icons/ui/badge_combat_jian.png", gear)}
            {renderGroup("arts", trMarket(lang, "ARTS", "CÔNG PHÁP", "功法"), "/assets/icons/items/cong_phap_kim.png", arts)}
            {renderGroup("bulk", trMarket(lang, "BULK GOODS", "HÀNG HÓA", "大宗货物"), "/assets/icons/trade_goods/class_herb1.png", bulk)}
          </>
        )}
      </div>
    </div>
  );
}
