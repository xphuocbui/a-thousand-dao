/**
 * Right-hand `GOOD DETAIL DOSSIER` pane matching v1 `economy_window.gd` (`V13` E6, `W21-11-01`, `W21-11-11`).
 *
 * Renders a backgroundless 64×64 RGBA cutout hero (`decoding="sync"` + fallback), 2×2
 * recessed metric wells backed by multi-market aggregated quotes, and per-good clickable
 * regional market quote rows linking directly into `market`.
 */

import type { CSSProperties } from "react";
import type { EconomySpreadDto, MarketPriceDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  ECONOMY_CLASS_ICON_BY_CAT,
  type AggregatedGoodQuote,
  type TradeGoodCatalogItem,
} from "./economy_helpers.js";

const WELL_STYLE: CSSProperties = {
  padding: "5px 7px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-base)",
  display: "flex",
  flexDirection: "column",
  gap: 2,
  minWidth: 0,
};

export interface EconomyGoodDossierProps {
  readonly good: TradeGoodCatalogItem | null;
  readonly quote: MarketPriceDto | null;
  readonly aggregatedQuote?: AggregatedGoodQuote | null;
  readonly marketName: string | null;
  readonly spreads: readonly EconomySpreadDto[];
  readonly onOpenMarketGood: (goodId: string) => void;
  readonly lang: UiLang;
}

/** Displays detailed metrics and per-good regional prices for the selected trade good. */
export function EconomyGoodDossier({
  good,
  quote,
  aggregatedQuote = null,
  marketName,
  spreads: _spreads,
  onOpenMarketGood,
  lang,
}: EconomyGoodDossierProps) {
  if (good === null) {
    return (
      <aside
        className="ttd-v1-inset"
        style={{ padding: 10, display: "flex", alignItems: "center", justifyContent: "center", color: "var(--ttd-ink-muted)", fontStyle: "italic", fontSize: "var(--ttd-text-compact)" }}
        data-testid="economy-good-dossier"
      >
        {uiText(lang, "Select a trade good to inspect its dossier.", "Chọn hàng hóa để xem chi tiết.", "请选择货品查看详情。")}
      </aside>
    );
  }

  const label = uiText(lang, good.en, good.vi, good.zh);
  const regionalQuotes = aggregatedQuote?.regionalQuotes ?? [];
  const baseValueLt = aggregatedQuote?.baseValueLt ?? quote?.base_value_lt ?? null;
  const displayPriceLt = aggregatedQuote?.avgPriceLt ?? quote?.price_lt ?? null;
  const displayPriceIdx = aggregatedQuote?.avgPriceIndex ?? quote?.price_index ?? null;
  const displayStock = aggregatedQuote?.totalStock ?? quote?.stock ?? null;
  const marketCount = aggregatedQuote?.marketCount ?? (quote !== null ? 1 : 0);
  const minIdx = aggregatedQuote !== null ? aggregatedQuote.minPriceIndex : (quote !== null ? quote.price_index : null);
  const maxIdx = aggregatedQuote !== null ? aggregatedQuote.maxPriceIndex : (quote !== null ? quote.price_index : null);
  const deltaPct = baseValueLt !== null && baseValueLt > 0 && displayPriceIdx !== null ? (displayPriceIdx - 1) * 100 : null;
  const hasActiveListing = quote !== null || regionalQuotes.length > 0;

  return (
    <aside
      className="ttd-v1-inset"
      style={{ padding: 10, display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}
      data-testid="economy-good-dossier"
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <strong
          style={{
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            letterSpacing: "0.05em",
            textTransform: "uppercase",
            color: "var(--ttd-ink-gilt)",
            whiteSpace: "nowrap",
          }}
        >
          {uiText(lang, "Good Detail", "Chi Tiết Hàng", "货品详览")}
        </strong>
        <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
        <img
          src={`/assets/icons/trade_goods/${good.id}.png`}
          alt={label}
          width={64}
          height={64}
          decoding="sync"
          onError={(ev) => {
            const fallback = ECONOMY_CLASS_ICON_BY_CAT[good.category];
            if (!ev.currentTarget.src.endsWith(fallback)) ev.currentTarget.src = fallback;
          }}
          style={{ flexShrink: 0, objectFit: "contain", background: "transparent" }}
        />
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-large)",
              color: "var(--ttd-ink-dark)",
              lineHeight: 1.15,
            }}
          >
            {label}
          </strong>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
            <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-gilt)" }}>
              T{good.tier}
            </span>
            <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-dark)" }}>
              {humanizeSlug(good.category)}
            </span>
            {deltaPct !== null && Math.abs(deltaPct) >= 3 && (
              <span
                style={{
                  ...PILL_BADGE_STYLE,
                  backgroundColor: deltaPct > 0 ? "var(--ttd-delta-bad-bg)" : "var(--ttd-delta-good-bg)",
                  color: deltaPct > 0 ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                  borderColor: deltaPct > 0 ? "var(--ttd-cinnabar-light)" : "var(--ttd-jade)",
                  fontWeight: 700,
                }}
              >
                {deltaPct > 0 ? `+${formatNum(deltaPct, 0)}%` : `${formatNum(deltaPct, 0)}%`}
              </span>
            )}
          </div>
        </div>
      </div>

      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
        <div style={WELL_STYLE}>
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>
            {uiText(lang, "Base Value", "Giá gốc", "基准价")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
            {baseValueLt !== null ? formatLt(baseValueLt, lang) : "—"}
          </strong>
        </div>
        <div style={WELL_STYLE}>
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>
            {marketCount > 1
              ? uiText(lang, `Avg (${marketCount} Mkts)`, `TB (${marketCount} chợ)`, `均价 (${marketCount}市)`)
              : marketName !== null
                ? uiText(lang, "Local Quote", "Giá địa phương", "本地报价")
                : uiText(lang, "Market Quote", "Giá phường thị", "坊市报价")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
            {displayPriceLt !== null ? formatLt(displayPriceLt, lang) : "—"}
          </strong>
        </div>
        <div style={WELL_STYLE}>
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>
            {marketCount > 1
              ? uiText(lang, "Total Stock", "Tổng tồn kho", "总库存")
              : uiText(lang, "Local Stock", "Tồn kho", "本地库存")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
            {displayStock !== null ? formatNum(displayStock, 0) : "—"}
          </strong>
        </div>
        <div style={WELL_STYLE}>
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>
            {uiText(lang, "Spread Range", "Biên độ giá", "区域波动")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
            {minIdx !== null && maxIdx !== null
              ? minIdx === maxIdx
                ? `${formatNum(minIdx, 2)}x`
                : `${formatNum(minIdx, 2)}–${formatNum(maxIdx, 2)}x`
              : "—"}
          </strong>
        </div>
      </div>

      {!hasActiveListing ? (
        <div
          style={{
            padding: "6px 8px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-ink-sepia)",
            fontStyle: "italic",
          }}
          data-testid="economy-good-no-listing"
        >
          {uiText(
            lang,
            "No active regional listings this season.",
            "Chưa có niêm yết nào cho mặt hàng này trong mùa hiện tại.",
            "本季各坊市暂无该货品挂牌。",
          )}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="economy-good-regional-table">
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, `Regional Listings (${regionalQuotes.length})`, `Niêm Yết Khu Vực (${regionalQuotes.length})`, `区域挂牌 (${regionalQuotes.length})`)}
          </span>
          {regionalQuotes.slice(0, 6).map((rq) => (
            <button
              key={rq.marketId}
              type="button"
              onClick={() => navigateToWindow("market", rq.marketId, good.id)}
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 6,
                padding: "4px 7px",
                borderRadius: 2,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-row-paper)",
                color: "var(--ttd-ink-dark)",
                fontSize: "var(--ttd-text-compact)",
                cursor: "pointer",
                textAlign: "left",
                fontVariantNumeric: "tabular-nums",
              }}
            >
              <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", color: "var(--ttd-ink-link)", textDecoration: "underline", textDecorationColor: "var(--ttd-ink-link)", flex: 1, minWidth: 0 }}>
                {rq.marketLabel}
              </span>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)", flexShrink: 0 }}>
                ×{formatNum(rq.stock, 0)}
              </span>
              <span style={{ flexShrink: 0, fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                {formatLt(rq.priceLt, lang)}
              </span>
              <span style={{ flexShrink: 0, fontSize: "var(--ttd-text-xs)", color: rq.priceIndex > 1.05 ? "var(--ttd-cinnabar-light)" : rq.priceIndex < 0.95 ? "var(--ttd-jade)" : "var(--ttd-ink-sepia)" }}>
                {formatNum(rq.priceIndex, 2)}x
              </span>
            </button>
          ))}
        </div>
      )}

      <button
        type="button"
        className="ttd-wood-btn"
        style={{ width: "100%", marginTop: "auto" }}
        data-testid="btn-economy-open-good-market"
        onClick={() => onOpenMarketGood(good.id)}
      >
        {uiText(lang, "Open in Market ›", "Xem tại Phường Thị ›", "在坊市中查看 ›")}
      </button>
    </aside>
  );
}
