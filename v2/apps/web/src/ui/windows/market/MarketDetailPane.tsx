/**
 * Right column `SELECTED` parchment detail card for the Market window (`06_market.png` parity).
 *
 * Displays larger painted icon, item rarity/tier, unit price with toggleable Breakdown
 * explanation, quantity controls, total cost, live Buy action button with affordability
 * feedback ("Need X more"), and stock/element notes.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useState } from "react";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { formatNum, navigateToWindow, uiText, type UiLang } from "../../components/index.js";
import {
  formatPriceDelta,
  marketIconSocketStyle,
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

  if (listing === null) {
    return (
      <aside style={{ ...PANEL_CARD_STYLE, padding: "12px 10px", justifyContent: "center", alignItems: "center", minHeight: 200 }}>
        <span style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic", textAlign: "center" }}>
          {uiText(lang, "Select an item from the shelf to inspect pricing and stock.", "Chọn một vật phẩm để xem giá và tồn kho.")}
        </span>
      </aside>
    );
  }

  const effectiveQty = listing.source === "showcase" ? 1 : Math.max(1, Math.min(99, qty));
  const totalCost = listing.priceLt * effectiveQty;
  const deficit = Math.max(0, totalCost - playerBalanceLt);
  const canAfford = deficit <= 0.001;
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
        {uiText(lang, "SELECTED", "ĐANG CHỌN")}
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
            {formatNum(listing.stock, 0)} {uiText(lang, "stk", "tồn")} · {listing.unitWeight} wt
          </div>
        </div>
      </div>

      {/* Unit price & Breakdown link */}
      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4, fontSize: 11.5, fontVariantNumeric: "tabular-nums" }}>
        <span>{uiText(lang, "Unit:", "Đơn giá:")}</span>
        <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
        <strong>{formatNum(listing.priceLt, listing.priceLt >= 100 ? 0 : 1)}</strong>
        <button
          type="button"
          className="ttd-tooltip-link"
          onClick={() => setShowBreakdown((prev) => !prev)}
          style={{ fontSize: 11 }}
        >
          ({uiText(lang, "Breakdown", "Chi tiết")})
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
            {uiText(lang, "Market index", "Hệ số thị trường")}:{" "}
            <strong style={{ color: delta.colorVar }}>{delta.label}</strong> ({listing.priceIndex.toFixed(2)}×)
          </div>
          <div>
            {uiText(lang, "Base value", "Giá gốc")}:{" "}
            {formatNum(listing.priceIndex > 0 ? listing.priceLt / listing.priceIndex : listing.priceLt, 1)} LT
          </div>
          <div style={{ color: "var(--ttd-ink-muted)" }}>{marketLabel}</div>
        </div>
      )}

      {/* Quantity controls for bulk goods */}
      {listing.source === "bulk" && (
        <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
          <span style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Qty:", "SL:")}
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
            onClick={() => setQty((q) => Math.min(99, q + 1))}
            aria-label="Increase quantity"
          >
            +
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={() => setQty(10)}
          >
            ×10
          </button>
        </div>
      )}

      {/* Total cost line */}
      <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: 11.5, fontWeight: 700, color: "var(--ttd-delta-neg)", fontVariantNumeric: "tabular-nums" }}>
        <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
        <span>
          {uiText(lang, "Total", "Tổng")}: {formatNum(totalCost, totalCost >= 100 ? 0 : 1)} (+{formatNum(listing.unitWeight * effectiveQty, 1)} wt)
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
        {uiText(lang, `Buy (${formatNum(totalCost, 0)})`, `Mua (${formatNum(totalCost, 0)})`)}
      </button>

      {!canAfford && (
        <div style={{ fontSize: 11, fontWeight: 600, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
          {uiText(lang, `Need ${formatNum(deficit, 0)} more`, `Cần thêm ${formatNum(deficit, 0)} LT`)}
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
            {uiText(lang, "Market Delta:", "Biến động giá:")}
          </strong>{" "}
          <span style={{ color: delta.colorVar, fontWeight: 700 }}>{delta.label}</span>
        </div>
        <button
          type="button"
          className="ttd-tooltip-link"
          style={{ textAlign: "left", fontSize: 10.5, padding: 0 }}
          onClick={() => navigateToWindow("economy")}
        >
          {uiText(lang, "Compare prices in World Economy ›", "So sánh giá tại Kinh Tế ›")}
        </button>
      </div>
    </aside>
  );
}
