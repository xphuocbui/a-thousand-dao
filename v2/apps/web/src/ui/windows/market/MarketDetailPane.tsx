/**
 * Right column `SELECTED` parchment detail card for the Market window (`06_market.png` parity).
 *
 * Resets quantity on selection change, caps quantity to live stock, and uses consistent
 * `Math.ceil(totalCost)` rounding between the `Total` readout and `Buy (...)` button.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { formatNum, navigateToWindow, type UiLang } from "../../components/index.js";
import {
  formatPriceDelta,
  marketIconSocketStyle,
  trMarket,
  type MarketListing,
} from "./market_helpers.js";

export interface MarketDetailPaneProps {
  readonly listing: MarketListing | null;
  readonly playerBalanceLt: number;
  readonly busy: boolean;
  readonly marketLabel: string;
  readonly lang: UiLang;
  readonly onBuy: (listing: MarketListing, qty: number) => void;
}

/** Right-side `SELECTED` detail panel matching v1 `06_market.png`. */
export function MarketDetailPane({
  listing,
  playerBalanceLt,
  busy,
  marketLabel,
  lang,
  onBuy,
}: MarketDetailPaneProps) {
  const [qty, setQty] = useState(1);
  const [showBreakdown, setShowBreakdown] = useState(false);

  useEffect(() => {
    setQty(1);
    setShowBreakdown(false);
  }, [listing?.id]);

  if (listing === null) {
    return (
      <aside style={{ ...PANEL_CARD_STYLE, padding: "12px 10px", justifyContent: "center", alignItems: "center", minHeight: 200 }}>
        <span style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic", textAlign: "center" }}>
          {trMarket(lang, "Select an item from the shelf to inspect pricing and stock.", "Chọn một vật phẩm để xem giá và tồn kho.", "请从货架选择物品查看价格与库存。")}
        </span>
      </aside>
    );
  }

  const maxStock = listing.source === "showcase" ? 1 : Math.max(1, Math.min(99, Math.floor(listing.stock)));
  const effectiveQty = listing.source === "showcase" ? 1 : Math.max(1, Math.min(maxStock, qty));
  const rawTotal = listing.priceLt * effectiveQty;
  const roundedTotal = Math.max(1, Math.ceil(rawTotal));
  const deficit = Math.max(0, roundedTotal - playerBalanceLt);
  const canAfford = deficit <= 0.001 && listing.stock > 0;
  const delta = formatPriceDelta(listing.priceIndex);
  const titleColor =
    listing.grade >= 2
      ? "var(--ttd-rarity-2)"
      : listing.grade === 1
        ? "var(--ttd-rarity-1)"
        : "var(--ttd-ink-dark)";

  return (
    <aside
      style={{
        ...PANEL_CARD_STYLE,
        padding: "8px 9px",
        gap: 7,
        backgroundColor: "var(--ttd-parchment-light)",
        border: "1px solid var(--ttd-sepia-line)",
      }}
      data-testid="market-selected-pane"
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 4,
          paddingBottom: 3,
          borderBottom: "1px solid var(--ttd-parchment-border)",
          fontFamily: "var(--ttd-font-heading)",
          fontSize: 12,
          fontWeight: 700,
          letterSpacing: "0.05em",
          color: "var(--ttd-ink-dark)",
        }}
      >
        <img src="/assets/icons/ui/medallion_trade_flow.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
        {trMarket(lang, "SELECTED", "ĐANG CHỌN", "当前选中")}
      </div>

      {/* Item header with larger painted icon */}
      <div style={{ display: "flex", alignItems: "flex-start", gap: 8 }}>
        <span style={marketIconSocketStyle(48)}>
          <img
            src={listing.iconUrl}
            alt=""
            width={42}
            height={42}
            style={{ objectFit: "contain", display: "block" }}
          />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: 13.5, fontWeight: 700, color: titleColor, lineHeight: 1.2 }}>
            {listing.name}
          </div>
          <div style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)", marginTop: 2 }}>
            {listing.subtitle}
          </div>
          <div style={{ fontSize: 10.5, color: "var(--ttd-ink-dark)", marginTop: 1, fontVariantNumeric: "tabular-nums" }}>
            {formatNum(listing.stock, 0)} {trMarket(lang, "stk", "tồn", "库存")} · {listing.unitWeight} wt
          </div>
        </div>
      </div>

      {/* Unit price & Breakdown link */}
      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4, fontSize: 11.5, fontVariantNumeric: "tabular-nums" }}>
        <span>{trMarket(lang, "Unit:", "Đơn giá:", "单价：")}</span>
        <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
        <strong>{formatNum(listing.priceLt, listing.priceLt >= 100 ? 0 : 1)}</strong>
        <button
          type="button"
          className="ttd-tooltip-link"
          onClick={() => setShowBreakdown((prev) => !prev)}
          style={{ fontSize: 11 }}
        >
          ({trMarket(lang, "Breakdown", "Chi tiết", "明细")})
        </button>
      </div>

      {showBreakdown && (
        <div
          style={{
            padding: "5px 7px",
            borderRadius: 3,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-recess)",
            fontSize: 10.5,
            lineHeight: 1.35,
            color: "var(--ttd-ink-dark)",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          <div>
            {trMarket(lang, "Market index", "Hệ số thị trường", "市场指数")}:{" "}
            <strong style={{ color: delta.colorVar }}>{delta.label}</strong> ({listing.priceIndex.toFixed(2)}×)
          </div>
          <div>
            {trMarket(lang, "Base value", "Giá gốc", "基础价值")}:{" "}
            {formatNum(listing.priceIndex > 0 ? listing.priceLt / listing.priceIndex : listing.priceLt, 1)} LT
          </div>
          <div style={{ color: "var(--ttd-ink-muted)" }}>{marketLabel}</div>
        </div>
      )}

      {/* Quantity controls capped to available stock */}
      {listing.source === "bulk" && (
        <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
          <span style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)" }}>
            {trMarket(lang, "Qty:", "SL:", "数量：")}
          </span>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={() => setQty((q) => Math.max(1, q - 1))}
            aria-label="Decrease quantity"
          >
            −
          </button>
          <span style={{ minWidth: 22, textAlign: "center", fontSize: 11.5, fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
            {effectiveQty}
          </span>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={() => setQty((q) => Math.min(maxStock, q + 1))}
            aria-label="Increase quantity"
          >
            +
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={() => setQty(Math.min(10, maxStock))}
          >
            ×{Math.min(10, maxStock)}
          </button>
        </div>
      )}

      {/* Total cost line (matches Buy button rounded integer LT) */}
      <div
        data-testid="market-total-cost"
        style={{ display: "flex", alignItems: "center", gap: 4, fontSize: 11.5, fontWeight: 700, color: "var(--ttd-delta-neg)", fontVariantNumeric: "tabular-nums" }}
      >
        <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
        <span>
          {trMarket(lang, "Total", "Tổng", "总计")}: {formatNum(roundedTotal, 0)} LT (+{formatNum(listing.unitWeight * effectiveQty, 1)} wt)
        </span>
      </div>

      {/* Primary Buy button */}
      <button
        type="button"
        className={`ttd-btn ${canAfford ? "ttd-btn-commit" : ""}`}
        disabled={busy || !canAfford}
        onClick={() => onBuy(listing, effectiveQty)}
        data-testid="btn-market-buy-selected"
        style={{
          flex: "none",
          width: "100%",
          padding: "6px 10px",
          fontWeight: 700,
          fontSize: 12,
        }}
      >
        {trMarket(lang, `Buy (${formatNum(roundedTotal, 0)})`, `Mua (${formatNum(roundedTotal, 0)})`, `购买 (${formatNum(roundedTotal, 0)})`)}
      </button>

      {!canAfford && (
        <div style={{ fontSize: 11, fontWeight: 600, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
          {listing.stock <= 0
            ? trMarket(lang, "Out of stock", "Hết hàng", "已售罄")
            : trMarket(lang, `Need ${formatNum(deficit, 0)} more`, `Cần thêm ${formatNum(deficit, 0)} LT`, `还需 ${formatNum(deficit, 0)} 灵石`)}
        </div>
      )}

      {/* Category & market spread summary */}
      <div
        style={{
          marginTop: 2,
          paddingTop: 5,
          borderTop: "1px solid var(--ttd-parchment-border)",
          fontSize: 10.5,
          color: "var(--ttd-ink-muted)",
          display: "flex",
          flexDirection: "column",
          gap: 3,
        }}
      >
        <div>
          <strong style={{ color: "var(--ttd-ink-dark)" }}>
            {trMarket(lang, "Market Delta:", "Biến động giá:", "行情波动：")}
          </strong>{" "}
          <span style={{ color: delta.colorVar, fontWeight: 700 }}>{delta.label}</span>
        </div>
        <button
          type="button"
          className="ttd-tooltip-link"
          style={{ textAlign: "left", fontSize: 10.5, padding: 0 }}
          onClick={() => navigateToWindow("economy")}
        >
          {trMarket(lang, "Compare prices in World Economy ›", "So sánh giá tại Kinh Tế ›", "在天下经济中比价 ›")}
        </button>
      </div>
    </aside>
  );
}
