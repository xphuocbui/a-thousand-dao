/**
 * Right column `SELECTED` parchment detail card for the Market window (`V12` `MKT-02`, `MKT-03`, `MKT-11`, `MKT-15..20`).
 *
 * Renders `58x58` rarity-rimmed icon (or transparent raw cutout), `18px` rarity title,
 * `Unit Price (Breakdown)` link, `34px` carved wood bulk steppers, `Total`, `After:` purse &
 * carry-weight preview, full-width `Buy (N)` plaque with `lt` icon, `0.55x` manual resale
 * warning, and brass-divided dossier (`ItemCardView` when supplied + market spread metadata).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE, PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { ItemCardView } from "../../components/ItemCardView.js";
import { InlineSymbol, SpiritStoneAmount, formatNum, navigateToWindow, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  computeRetailMarkupBreakdown,
  evaluateMarketDetailBuy,
  formatMarketStones,
  formatPriceDelta,
  isShowcaseLotBuyableHere,
  marketIconSocketStyle,
  marketRarityInkVar,
  normalizeMarketNumber,
  trMarket,
  type MarketListing,
  type MarketStoneFormat,
} from "./market_helpers.js";

export interface MarketDetailPaneProps {
  readonly listing: MarketListing | null;
  readonly playerBalanceLt: number;
  readonly poolBalanceLt?: number;
  readonly carryWeight?: number;
  readonly cargoCap?: number;
  readonly stoneFormat?: MarketStoneFormat;
  readonly itemCard?: ItemCardDto | null;
  readonly placeKind?: string | null;
  readonly playerLocationId?: string | null;
  readonly isLocalMarket?: boolean;
  readonly busy: boolean;
  readonly marketLabel: string;
  readonly lang: UiLang;
  readonly onBuy: (listing: MarketListing, qty: number) => void;
}

/** Right-side `SELECTED` detail panel matching v1 `17_market.png`. */
export function MarketDetailPane({
  listing,
  playerBalanceLt,
  poolBalanceLt,
  carryWeight = 0,
  cargoCap = 30,
  stoneFormat = "plain",
  itemCard = null,
  placeKind = null,
  playerLocationId = null,
  isLocalMarket = true,
  busy,
  marketLabel,
  lang,
  onBuy,
}: MarketDetailPaneProps) {
  const [qty, setQty] = useState(1);
  const [showBreakdown, setShowBreakdown] = useState(false);
  const [iconBroken, setIconBroken] = useState(false);

  useEffect(() => {
    setQty(1);
    setShowBreakdown(false);
    setIconBroken(false);
  }, [listing?.id]);

  if (listing === null) {
    return (
      <aside style={{ ...PANEL_CARD_STYLE, padding: "14px 12px", justifyContent: "center", alignItems: "center", minHeight: 240 }}>
        <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic", textAlign: "center" }}>
          {trMarket(lang, "Select an item from the shelf to inspect pricing and stock.", "Chọn một vật phẩm để xem giá và tồn kho.", "请从货架选择物品查看价格与库存。")}
        </span>
      </aside>
    );
  }

  const fmtClean = (value: number, maxDigits = 0): string =>
    formatNum(normalizeMarketNumber(value, maxDigits), maxDigits);
  const safeStock = Math.max(0, normalizeMarketNumber(listing.stock, 0));
  const {
    estPoolUnits,
    maxStock,
    effectiveQty,
    unitCost,
    roundedTotal,
    deficit,
    outOfStock,
    refusalReason,
    canAfford,
  } = evaluateMarketDetailBuy(listing, playerBalanceLt, qty, poolBalanceLt);
  const showcaseHostBlocked =
    listing.source === "showcase" &&
    !isShowcaseLotBuyableHere({ place_id: listing.placeId ?? null }, playerLocationId, isLocalMarket);
  const showcaseHostLabel = listing.placeName?.trim() || listing.placeId?.trim() || "";
  const breakdown = computeRetailMarkupBreakdown(listing, placeKind);
  const baseValue = breakdown.baseValueLt;
  const delta = formatPriceDelta(listing.priceIndex);
  const titleColor = marketRarityInkVar(listing.rarity);
  const addedWeight = Math.max(0, listing.unitWeight * effectiveQty);
  const afterBalance = Math.round(playerBalanceLt - roundedTotal);
  const afterCarry = carryWeight + addedWeight;
  const isManualListing = listing.v1Group === "cong_phap" || listing.category === "art";
  const buyDisabled = busy || !canAfford || showcaseHostBlocked;
  const breakdownTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: `ui:market:breakdown:${listing.id}`,
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      `ui:market:breakdown:${listing.id}`,
      trMarket(lang, "Price Breakdown (Formula G)", "Chi tiết giá (Công thức G)", "价格明细（公式G）"),
      breakdown.hasActorModifier
        ? `${fmtClean(baseValue, 1)} × ${breakdown.marketIndex.toFixed(2)} × ${breakdown.retailSpread.toFixed(2)} × ${breakdown.settlementMargin.toFixed(2)} × ${breakdown.residualMult.toFixed(2)} = ${formatMarketStones(unitCost, stoneFormat, lang)} LT`
        : `${fmtClean(baseValue, 1)} × ${breakdown.marketIndex.toFixed(2)} × ${breakdown.retailSpread.toFixed(2)} × ${breakdown.settlementMargin.toFixed(2)} = ${formatMarketStones(unitCost, stoneFormat, lang)} LT`,
    ),
  });
  const buyBtnTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:market:buy:${listing.id}`,
    disabled: !showcaseHostBlocked,
    placement: "top-left",
    inlineFallback: showcaseHostBlocked
      ? buildInlineTooltip(
          `ui:market:buy:${listing.id}`,
          trMarket(lang, "Remote Showcase Lot", "Vật phẩm Bảo Các ở xa", "异地宝阁珍品"),
          trMarket(
            lang,
            `Travel to ${showcaseHostLabel || "the host town"} to buy this showcase lot.`,
            `Hãy tới ${showcaseHostLabel || "trấn trưng bày"} để mua vật phẩm Bảo Các này.`,
            `请前往${showcaseHostLabel || "所在城镇"}购买此宝阁珍品。`,
          ),
        )
      : undefined,
  });

  return (
    <aside
      className="ttd-v1-inset"
      style={{
        display: "flex",
        flexDirection: "column",
        padding: "10px 12px",
        gap: 8,
        borderColor: "var(--ttd-sepia-line)",
      }}
      data-testid="market-selected-pane"
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 6,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-body)",
            fontWeight: 700,
            letterSpacing: "0.05em",
            color: "var(--ttd-ink-gilt)",
          }}
        >
          <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
          {trMarket(lang, "SELECTED", "ĐANG CHỌN", "当前选中")}
        </div>
        <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
      </div>

      {/* Item header with 58x58 painted icon */}
      <div style={{ display: "flex", alignItems: "flex-start", gap: 10 }}>
        <span style={marketIconSocketStyle(58, listing.rarity, listing.isRawCutout)}>
          <img
            src={iconBroken ? "/assets/icons/trade_goods/class_herb1.png" : listing.iconUrl}
            alt=""
            width={listing.isRawCutout ? 50 : 52}
            height={listing.isRawCutout ? 50 : 52}
            decoding="sync"
            onError={() => setIconBroken(true)}
            style={{ objectFit: "contain", display: "block" }}
          />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: "var(--ttd-text-large)", fontWeight: 700, color: titleColor, lineHeight: 1.2 }}>
            {listing.name}
          </div>
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", marginTop: 2 }}>
            {listing.subtitle}
          </div>
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", marginTop: 2, fontVariantNumeric: "tabular-nums" }}>
            {estPoolUnits !== null
              ? `${trMarket(lang, "Pool", "Quỹ", "池")}: ${fmtClean(safeStock, 0)} LT (≈${fmtClean(Math.max(0, estPoolUnits), 0)})`
              : `${trMarket(lang, "Stock:", "Tồn:", "库存：")} ${fmtClean(Math.max(0, listing.maxBuyQty ?? safeStock), 0)}`}{" "}
            · {trMarket(lang, "Wt:", "Nặng:", "重：")} {fmtClean(Math.max(0, listing.unitWeight), 1)} ea
          </div>
        </div>
      </div>

      {/* Unit price & Breakdown link */}
      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-body)", fontVariantNumeric: "tabular-nums" }}>
        <span>{trMarket(lang, "Unit Price:", "Đơn giá:", "单价：")}</span>
        <SpiritStoneAmount amount={formatMarketStones(unitCost, stoneFormat, lang)} size={15} style={{ fontWeight: 700 }} />
        <button
          type="button"
          className="ttd-tooltip-link"
          {...breakdownTip}
          data-testid="btn-market-breakdown"
          onClick={() => setShowBreakdown((prev) => !prev)}
          style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-neg)" }}
        >
          ({trMarket(lang, "Breakdown", "Chi tiết", "明细")})
        </button>
      </div>

      {showBreakdown && (
        <div
          data-testid="market-price-breakdown"
          style={{
            padding: "6px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-small)",
            lineHeight: 1.4,
            color: "var(--ttd-ink-dark)",
            fontVariantNumeric: "tabular-nums",
            display: "flex",
            flexDirection: "column",
            gap: 2,
          }}
        >
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <span>{trMarket(lang, "Base value", "Giá gốc", "基础价值")}:</span>
            <SpiritStoneAmount amount={fmtClean(Math.max(0, baseValue), 1)} size={14} />
          </div>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <span>{trMarket(lang, "Market index", "Hệ số thị trường", "市场指数")}:</span>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 3, color: delta.colorVar, fontWeight: 700 }}>
              {delta.trendKind === "up" && <InlineSymbol id="trend_up" size={14} />}
              {delta.trendKind === "down" && <InlineSymbol id="trend_down" size={14} />}
              {delta.pctLabel} ({breakdown.marketIndex.toFixed(2)}×)
            </span>
          </div>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <span>
              {trMarket(
                lang,
                `Retail spread (${breakdown.isCrafted ? "crafted" : "bulk"})`,
                `Chênh lệch bán lẻ (${breakdown.isCrafted ? "thành phẩm" : "nguyên liệu"})`,
                `零售加价 (${breakdown.isCrafted ? "成品" : "大宗"})`,
              )}:
            </span>
            <strong>{breakdown.retailSpread.toFixed(2)}×</strong>
          </div>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <span>{trMarket(lang, "Settlement margin", "Biên độ địa điểm", "城镇溢价")}:</span>
            <strong>{breakdown.settlementMargin.toFixed(2)}×</strong>
          </div>
          {breakdown.hasActorModifier && (
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
              <span>{trMarket(lang, "Presence / Standing", "Mị lực / Uy tín", "魅力 / 声望")}:</span>
              <strong>{breakdown.residualMult.toFixed(2)}×</strong>
            </div>
          )}
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 2, marginTop: 1 }}>
            <strong>{trMarket(lang, "Unit Price", "Đơn giá", "成交单价")}</strong>
            <SpiritStoneAmount amount={formatMarketStones(unitCost, stoneFormat, lang)} size={14} style={{ fontWeight: 700 }} />
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{marketLabel}</div>
        </div>
      )}

      {/* Carved wood bulk quantity steppers (>= 34px hit height) */}
      {listing.source === "bulk" && (
        <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
          <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
            {trMarket(lang, "Qty:", "SL:", "数量：")}
          </span>
          <button
            type="button"
            className="ttd-wood-btn"
            style={{ minWidth: 38, minHeight: 34, fontSize: "var(--ttd-text-body)" }}
            disabled={busy || outOfStock || effectiveQty <= 1}
            onClick={() => setQty((q) => Math.max(1, q - 1))}
            aria-label="Decrease quantity"
          >
            −
          </button>
          <span style={{ minWidth: 28, textAlign: "center", fontSize: "var(--ttd-text-body)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
            {effectiveQty}
          </span>
          <button
            type="button"
            className="ttd-wood-btn"
            style={{ minWidth: 38, minHeight: 34, fontSize: "var(--ttd-text-body)" }}
            disabled={busy || outOfStock || effectiveQty >= maxStock}
            onClick={() => setQty((q) => Math.min(maxStock, q + 1))}
            aria-label="Increase quantity"
          >
            +
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            style={{ minWidth: 44, minHeight: 34, fontSize: "var(--ttd-text-small)" }}
            disabled={busy || outOfStock}
            onClick={() => setQty(Math.min(5, maxStock))}
          >
            ×{Math.min(5, maxStock)}
          </button>
          {maxStock > 5 && (
            <button
              type="button"
              className="ttd-wood-btn"
              style={{ minWidth: 48, minHeight: 34, fontSize: "var(--ttd-text-small)" }}
              disabled={busy || outOfStock}
              onClick={() => setQty(maxStock)}
            >
              {trMarket(lang, "Max", "Tối đa", "最大")}
            </button>
          )}
        </div>
      )}

      {/* Total cost & After purse/weight preview matching v1 17_market.png */}
      <div
        data-testid="market-total-cost"
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 3,
          fontSize: "var(--ttd-text-body)",
          fontWeight: 700,
          color: canAfford ? "var(--ttd-ink-dark)" : "var(--ttd-delta-neg)",
          fontVariantNumeric: "tabular-nums",
        }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          <span>
            {trMarket(lang, "Total", "Tổng", "总计")}: {formatMarketStones(roundedTotal, stoneFormat, lang)} (+{fmtClean(addedWeight, 1)} wt)
          </span>
        </div>
        <div
          data-testid="market-after-preview"
          style={{
            fontSize: "var(--ttd-text-small)",
            fontWeight: 600,
            color: afterBalance < 0 || afterCarry > cargoCap ? "var(--ttd-delta-neg)" : "var(--ttd-ink-gilt)",
          }}
        >
          {trMarket(lang, "After:", "Sau mua:", "购后：")}{" "}
          {formatMarketStones(afterBalance, stoneFormat, lang)} · {fmtClean(afterCarry, 0)}/{fmtClean(cargoCap, 0)} wt
        </div>
      </div>

      {/* Primary Buy button */}
      <span {...buyBtnTip} style={{ display: "flex", width: "100%" }}>
        <button
          type="button"
          className={buyDisabled ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
          disabled={buyDisabled}
          onClick={() => onBuy(listing, effectiveQty)}
          data-testid="btn-market-buy-selected"
          style={{
            flex: "none",
            width: "100%",
            minHeight: 36,
            padding: "6px 12px",
            fontWeight: 700,
            fontSize: "var(--ttd-text-body)",
          }}
        >
          <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
          {trMarket(
            lang,
            `Buy (${formatMarketStones(roundedTotal, stoneFormat, lang)})`,
            `Mua (${formatMarketStones(roundedTotal, stoneFormat, lang)})`,
            `购买 (${formatMarketStones(roundedTotal, stoneFormat, lang)})`,
          )}
        </button>
      </span>

      {showcaseHostBlocked && (
        <div
          data-testid="market-showcase-remote-host"
          style={{ fontSize: "var(--ttd-text-small)", fontWeight: 600, color: "var(--ttd-ink-muted)" }}
        >
          {trMarket(
            lang,
            `Travel to ${showcaseHostLabel || "host town"} to purchase this showcase lot.`,
            `Hãy tới ${showcaseHostLabel || "trấn chủ quản"} để mua vật phẩm trưng bày này.`,
            `请前往${showcaseHostLabel || "陈列城镇"}购买此珍品。`,
          )}
        </div>
      )}

      {!canAfford && refusalReason !== null && (
        <div
          data-testid="market-buy-disabled-reason"
          style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-delta-warn)", fontVariantNumeric: "tabular-nums" }}
        >
          {refusalReason === "out_of_stock"
            ? trMarket(lang, "Out of stock", "Hết hàng", "已售罄")
            : refusalReason === "insufficient_pool"
              ? trMarket(lang, "Insufficient market pool", "Quỹ phường thị không đủ", "坊市资金池不足")
              : trMarket(
                  lang,
                  `Need ${fmtClean(Math.ceil(deficit), 0)} more LT`,
                  `Cần thêm ${fmtClean(Math.ceil(deficit), 0)} LT`,
                  `还需 ${fmtClean(Math.ceil(deficit), 0)} 灵石`,
                )}
        </div>
      )}

      {isManualListing && (
        <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 600, color: "var(--ttd-delta-warn)" }}>
          {trMarket(
            lang,
            "Market-bought manual (max 0.55× resale).",
            "Công pháp mua tại chợ (bán lại tối đa 0.55×).",
            "坊市购得功法（转售最高0.55×）。",
          )}
        </div>
      )}

      <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.85 }} />

      {itemCard !== null && <ItemCardView item={itemCard} lang={lang} />}

      {/* Dossier summary & World Economy comparison link */}
      <div
        style={{
          fontSize: "var(--ttd-text-small)",
          color: "var(--ttd-ink-dark)",
          display: "flex",
          flexDirection: "column",
          gap: 4,
          fontVariantNumeric: "tabular-nums",
        }}
      >
        <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4 }}>
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {trMarket(lang, "Base Value:", "Giá gốc:", "基础价值：")}
          </strong>
          <SpiritStoneAmount amount={formatMarketStones(Math.max(0, baseValue), stoneFormat, lang)} size={14} />
          <span>·</span>
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>
            {trMarket(lang, "Market Delta:", "Biến động giá:", "行情波动：")}
          </strong>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 2, color: delta.colorVar, fontWeight: 700 }}>
            {delta.trendKind === "up" && <InlineSymbol id="trend_up" size={14} />}
            {delta.trendKind === "down" && <InlineSymbol id="trend_down" size={14} />}
            {delta.pctLabel}
          </span>
        </div>
        <button
          type="button"
          className="ttd-tooltip-link"
          style={{ textAlign: "left", fontSize: "var(--ttd-text-small)", padding: 0 }}
          onClick={() => navigateToWindow("economy")}
        >
          {trMarket(lang, "Compare prices in World Economy ›", "So sánh giá tại Kinh Tế ›", "在天下经济中比价 ›")}
        </button>
      </div>
    </aside>
  );
}
