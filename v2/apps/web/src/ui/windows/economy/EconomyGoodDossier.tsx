/**
 * Right-hand `GOOD DETAIL DOSSIER` pane matching v1 `economy_window.gd` (`V13` E6, `W21-11-01`, `W21-11-11`):
 * 64×64 RGBA cutout hero, Element & Specialty badges, unit weight, scarcity readout,
 * realized net margin summary, clickable Top Producing Provinces (`ProvJump_*`),
 * regional listings table with `Supply` column (`ColSupplyHeader`), and Crafting Uses chips.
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
  resolveElementIcon,
  uiText,
  useDocumentColorblind,
  type UiLang,
} from "../../components/index.js";
import {
  ECONOMY_CLASS_ICON_BY_CAT,
  type AggregatedGoodQuote,
  type TradeGoodCatalogItem,
} from "./economy_helpers.js";
import { useEconomyMetadata } from "./economy_catalog_meta.js";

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

/** Displays detailed metrics, element/specialty/weight/scarcity, net margin, top provinces, supply table, and crafting uses. */
export function EconomyGoodDossier({
  good,
  quote,
  aggregatedQuote = null,
  marketName,
  spreads: _spreads,
  onOpenMarketGood,
  lang,
}: EconomyGoodDossierProps) {
  const colorblind = useDocumentColorblind();
  const metaBundle = useEconomyMetadata();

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
  const meta = metaBundle.byGoodId.get(good.id);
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

  const scarcityKind =
    displayPriceIdx === null ? "unknown"
    : displayPriceIdx >= 1.15 ? "scarce"
    : displayPriceIdx <= 0.9 ? "surplus"
    : "balanced";
  const scarcityLabel =
    scarcityKind === "scarce" ? uiText(lang, "High Scarcity", "Khan hiếm cao", "高度稀缺")
    : scarcityKind === "surplus" ? uiText(lang, "Surplus", "Dư cung", "供应充裕")
    : scarcityKind === "balanced" ? uiText(lang, "Balanced", "Cân bằng", "供需平衡")
    : "—";

  const lowQ = regionalQuotes[0] ?? null;
  const highQ = regionalQuotes.length >= 2 ? regionalQuotes[regionalQuotes.length - 1] ?? null : null;
  const realizedNetUnit = lowQ !== null && highQ !== null ? highQ.priceLt * 0.925 * 0.96 - lowQ.priceLt : null;
  const realizedMarginPct = realizedNetUnit !== null && lowQ !== null && lowQ.priceLt > 0 ? (realizedNetUnit / lowQ.priceLt) * 100 : null;

  return (
    <aside
      className="ttd-v1-inset"
      style={{ padding: 10, display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}
      data-testid="economy-good-dossier"
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", letterSpacing: "0.05em", textTransform: "uppercase", color: "var(--ttd-ink-gilt)", whiteSpace: "nowrap" }}>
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
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-dark)", lineHeight: 1.15 }}>
            {label}
          </strong>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4, alignItems: "center" }}>
            <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-gilt)" }}>
              T{good.tier}
            </span>
            <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-dark)" }}>
              {humanizeSlug(good.category)}
            </span>
            {meta !== undefined && meta.element.length > 0 && (
              <span data-testid="economy-dossier-element" style={{ ...PILL_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 3, backgroundColor: "var(--ttd-parchment-base)" }}>
                <img src={resolveElementIcon(meta.element, colorblind)} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                {humanizeSlug(meta.element)}
              </span>
            )}
            <span data-testid="economy-dossier-weight" style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-sepia)" }}>
              {meta?.weight ?? 1} wt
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

      {/* Specialty Regions Badges */}
      {meta !== undefined && meta.specialtyRegions.length > 0 && (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 4, alignItems: "center" }} data-testid="economy-dossier-specialties">
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Specialty:", "Đặc sản:", "特产州：")}
          </span>
          {meta.specialtyRegions.map((reg) => (
            <span key={reg} style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-ink-gilt)" }}>
              {reg}
            </span>
          ))}
        </div>
      )}

      {/* 2x3 Metric Wells: Base Value, Quote, Stock, Spread, Scarcity, Realized Net Margin */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
        <div style={WELL_STYLE}>
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Base Value", "Giá gốc", "基准价")}</span>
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
            {marketCount > 1 ? uiText(lang, "Total Stock", "Tổng tồn kho", "总库存") : uiText(lang, "Local Stock", "Tồn kho", "本地库存")}
          </span>
          <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
            {displayStock !== null ? formatNum(displayStock, 0) : "—"}
          </strong>
        </div>
        <div style={WELL_STYLE}>
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Spread Range", "Biên độ giá", "区域波动")}</span>
          <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
            {minIdx !== null && maxIdx !== null
              ? minIdx === maxIdx ? `${formatNum(minIdx, 2)}x` : `${formatNum(minIdx, 2)}–${formatNum(maxIdx, 2)}x`
              : "—"}
          </strong>
        </div>
        <div style={WELL_STYLE} data-testid="economy-dossier-scarcity">
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Scarcity", "Độ khan hiếm", "稀缺度")}</span>
          <strong style={{ fontSize: "var(--ttd-text-small)", color: scarcityKind === "scarce" ? "var(--ttd-cinnabar-light)" : scarcityKind === "surplus" ? "var(--ttd-jade)" : "var(--ttd-ink-dark)" }}>
            {scarcityLabel}
          </strong>
        </div>
        <div style={WELL_STYLE} data-testid="economy-dossier-net-margin">
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)" }}>{uiText(lang, "Realized Net Margin", "Biên ròng thực", "实得净利")}</span>
          <strong style={{ fontSize: "var(--ttd-text-small)", color: realizedNetUnit !== null && realizedNetUnit > 0 ? "var(--ttd-jade)" : "var(--ttd-ink-muted)" }}>
            {realizedNetUnit !== null && realizedMarginPct !== null
              ? `${realizedNetUnit > 0 ? "+" : ""}${formatLt(realizedNetUnit, lang)} (${formatNum(realizedMarginPct, 0)}%)`
              : "—"}
          </strong>
        </div>
      </div>

      {/* Top Producing Provinces (clickable jump buttons) */}
      {meta !== undefined && meta.producingProvinces.length > 0 && (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="economy-dossier-top-provinces">
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Top Producing Provinces", "Châu Sản Xuất Chính", "主要产出州府")}
          </span>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
            {meta.producingProvinces.map((p) => (
              <button
                key={p.provinceId}
                type="button"
                data-testid={`ProvJump_${p.provinceId}`}
                className="ttd-wood-btn"
                style={{ minHeight: 22, padding: "2px 7px", fontSize: "var(--ttd-text-xs)" }}
                onClick={() => navigateToWindow("provinces", p.provinceId)}
              >
                {p.name} ({p.sharePct}%) ›
              </button>
            ))}
          </div>
        </div>
      )}

      {/* Crafting Uses Chips */}
      {meta !== undefined && meta.craftingUses.length > 0 && (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="economy-dossier-crafting-uses">
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Crafting Uses", "Công Dụng Luyện Chế", "炼制用途")}
          </span>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
            {meta.craftingUses.map((use) => (
              <span key={use} style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-dark)" }}>
                {use}
              </span>
            ))}
          </div>
        </div>
      )}

      {/* Regional Listings Table with explicit Supply column */}
      {!hasActiveListing ? (
        <div
          style={{ padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)", fontStyle: "italic" }}
          data-testid="economy-good-no-listing"
        >
          {uiText(lang, "No active regional listings this season.", "Chưa có niêm yết nào cho mặt hàng này trong mùa hiện tại.", "本季各坊市暂无该货品挂牌。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="economy-good-regional-table">
          <span style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, `Regional Listings (${regionalQuotes.length})`, `Niêm Yết Khu Vực (${regionalQuotes.length})`, `区域挂牌 (${regionalQuotes.length})`)}
          </span>
          <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 52px 58px 40px", gap: 4, padding: "2px 7px", fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-sepia)", borderBottom: "1px solid var(--ttd-parchment-border)" }}>
            <span>{uiText(lang, "Market", "Chợ", "坊市")}</span>
            <span data-testid="ColSupplyHeader" style={{ textAlign: "right" }}>{uiText(lang, "Supply", "Cung", "供应")}</span>
            <span style={{ textAlign: "right" }}>{uiText(lang, "Price", "Giá", "价格")}</span>
            <span style={{ textAlign: "right" }}>{uiText(lang, "Idx", "Hệ", "指数")}</span>
          </div>
          {regionalQuotes.slice(0, 6).map((rq) => (
            <button
              key={rq.marketId}
              type="button"
              onClick={() => navigateToWindow("market", rq.marketId, good.id)}
              style={{
                display: "grid",
                gridTemplateColumns: "minmax(0, 1fr) 52px 58px 40px",
                alignItems: "center",
                gap: 4,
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
              <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", color: "var(--ttd-ink-link)", textDecoration: "underline", textDecorationColor: "var(--ttd-ink-link)" }}>
                {rq.marketLabel}
              </span>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)", textAlign: "right" }}>
                ×{formatNum(rq.stock, 0)}
              </span>
              <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", textAlign: "right" }}>
                {formatLt(rq.priceLt, lang)}
              </span>
              <span style={{ fontSize: "var(--ttd-text-xs)", textAlign: "right", color: rq.priceIndex > 1.05 ? "var(--ttd-cinnabar-light)" : rq.priceIndex < 0.95 ? "var(--ttd-jade)" : "var(--ttd-ink-sepia)" }}>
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
