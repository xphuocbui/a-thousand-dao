/**
 * Dual-pane v1 `Trade Goods` ledger + dossier (`V13` E6, `W21-11-01`, `W21-11-08`):
 * - Working `Specialties Only`, real unlocked-recipe `Needed for My Crafts`, `In Stock Only`,
 *   and `High Scarcity` quick filters
 * - Rich multi-line ledger row tooltips (producing regions, world vs local stock split,
 *   local scarcity, specialty regions, cheapest & priciest market names)
 * - Right-hand `EconomyGoodDossier` synced with `initialSelectedGoodId` (`good:<id>` deep links)
 */

import { useEffect, useMemo, useState } from "react";
import type { EconomySpreadDto, MarketPriceDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  PILL_BADGE_STYLE,
  formatLt,
  formatNum,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  ECONOMY_CLASS_ICON_BY_CAT,
  TRADE_GOODS_CATALOG,
  isCraftTradeGood,
  type AggregatedGoodQuote,
  type EconomyGoodSortKey,
  type GoodCategory,
} from "./economy_helpers.js";
import { useEconomyMetadata } from "./economy_catalog_meta.js";
import { EconomyGoodDossier } from "./EconomyGoodDossier.js";

const PAGE_SIZE = 20;

export interface EconomyGoodsLedgerProps {
  readonly category: GoodCategory;
  readonly onChangeCategory: (c: GoodCategory) => void;
  readonly rawSearch: string;
  readonly searchFolded: string;
  readonly onSearchChange: (raw: string, folded: string) => void;
  readonly priceByGoodId: ReadonlyMap<string, MarketPriceDto>;
  readonly aggregatedByGoodId?: ReadonlyMap<string, AggregatedGoodQuote>;
  readonly initialSelectedGoodId?: string | null;
  readonly unlockedCraftGoodIds?: ReadonlySet<string>;
  readonly localMarketId?: string | null;
  readonly marketName: string | null;
  readonly spreads: readonly EconomySpreadDto[];
  readonly onOpenMarketGood: (goodId: string) => void;
  readonly lang: UiLang;
}

const CAT_FILTERS: ReadonlyArray<readonly [GoodCategory, string, string, string]> = [
  ["all", "All", "Tất cả", "全部"],
  ["herb", "Herbs", "Linh thảo", "灵草"],
  ["ore", "Ore", "Khoáng thạch", "灵矿"],
  ["beast", "Beast", "Yêu thú", "妖材"],
  ["special", "Special", "Kỳ vật", "奇物"],
];

/** Renders the v1 split-pane Trade Goods ledger paired with its detail dossier. */
export function EconomyGoodsLedger({
  category,
  onChangeCategory,
  rawSearch,
  searchFolded,
  onSearchChange,
  priceByGoodId,
  aggregatedByGoodId,
  initialSelectedGoodId = null,
  unlockedCraftGoodIds,
  localMarketId = null,
  marketName,
  spreads,
  onOpenMarketGood,
  lang,
}: EconomyGoodsLedgerProps) {
  const metaBundle = useEconomyMetadata();
  const [sortKey, setSortKey] = useState<EconomyGoodSortKey>("tier");
  const [page, setPage] = useState(0);
  const [craftsOnly, setCraftsOnly] = useState(false);
  const [specialtiesOnly, setSpecialtiesOnly] = useState(false);
  const [inStockOnly, setInStockOnly] = useState(false);
  const [highScarcityOnly, setHighScarcityOnly] = useState(false);
  const [selectedId, setSelectedId] = useState<string>(initialSelectedGoodId ?? TRADE_GOODS_CATALOG[0]?.id ?? "");

  useEffect(() => {
    if (initialSelectedGoodId !== null && initialSelectedGoodId.length > 0) {
      setSelectedId(initialSelectedGoodId);
    }
  }, [initialSelectedGoodId]);

  const hasUnlockedCrafts = unlockedCraftGoodIds !== undefined && unlockedCraftGoodIds.size > 0;

  const filtered = useMemo(() => {
    const base = TRADE_GOODS_CATALOG.filter((g) => {
      if (category !== "all" && g.category !== category) return false;
      if (craftsOnly) {
        if (hasUnlockedCrafts) {
          if (!unlockedCraftGoodIds.has(g.id)) return false;
        } else if (!isCraftTradeGood(g.category)) {
          return false;
        }
      }
      if (specialtiesOnly) {
        const meta = metaBundle.byGoodId.get(g.id);
        if (!meta || meta.specialtyRegions.length === 0) return false;
      }
      const agg = aggregatedByGoodId?.get(g.id) ?? null;
      const q = priceByGoodId.get(g.id) ?? null;
      const stock = agg?.totalStock ?? q?.stock ?? 0;
      const priceIdx = agg?.avgPriceIndex ?? q?.price_index ?? 0;
      if (inStockOnly && stock <= 0) return false;
      if (highScarcityOnly && priceIdx < 1.1) return false;
      if (searchFolded.length === 0) return true;
      return fold(`${g.en} ${g.vi} ${g.zh} ${g.id.replace(/_/g, " ")}`).includes(searchFolded);
    });
    return [...base].sort((a, b) => {
      const qa = aggregatedByGoodId?.get(a.id)?.avgPriceLt ?? priceByGoodId.get(a.id)?.price_lt ?? -1;
      const qb = aggregatedByGoodId?.get(b.id)?.avgPriceLt ?? priceByGoodId.get(b.id)?.price_lt ?? -1;
      const ia = aggregatedByGoodId?.get(a.id)?.avgPriceIndex ?? priceByGoodId.get(a.id)?.price_index;
      const ib = aggregatedByGoodId?.get(b.id)?.avgPriceIndex ?? priceByGoodId.get(b.id)?.price_index;
      if (sortKey === "price") return qb - qa || a.tier - b.tier;
      if (sortKey === "delta") {
        const da = ia !== undefined ? Math.abs(ia - 1) : -1;
        const db = ib !== undefined ? Math.abs(ib - 1) : -1;
        return db - da || a.tier - b.tier;
      }
      if (sortKey === "name") return uiText(lang, a.en, a.vi, a.zh).localeCompare(uiText(lang, b.en, b.vi, b.zh));
      return a.tier - b.tier || a.en.localeCompare(b.en);
    });
  }, [
    aggregatedByGoodId,
    category,
    craftsOnly,
    hasUnlockedCrafts,
    highScarcityOnly,
    inStockOnly,
    lang,
    metaBundle.byGoodId,
    priceByGoodId,
    searchFolded,
    sortKey,
    specialtiesOnly,
    unlockedCraftGoodIds,
  ]);

  const pageCount = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  const safePage = Math.min(page, pageCount - 1);
  const pageRows = filtered.slice(safePage * PAGE_SIZE, (safePage + 1) * PAGE_SIZE);
  const selectedGood = filtered.find((g) => g.id === selectedId) ?? filtered[0] ?? null;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="economy-goods-tab">
      <div className="ttd-tab-bar" style={{ gap: 4, flexWrap: "wrap" }}>
        {CAT_FILTERS.map(([id, en, vi, zh]) => {
          const active = category === id && !craftsOnly;
          return (
            <button
              key={id}
              type="button"
              className={`ttd-v1-tab ${active ? "ttd-v1-tab-active" : ""}`}
              style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              onClick={() => {
                onChangeCategory(id);
                setCraftsOnly(false);
                setPage(0);
              }}
            >
              <img src={ECONOMY_CLASS_ICON_BY_CAT[id]} alt="" aria-hidden="true" width={15} height={15} decoding="sync" style={{ objectFit: "contain", background: "transparent" }} />
              {uiText(lang, en, vi, zh)}
            </button>
          );
        })}
        <button
          type="button"
          aria-pressed={craftsOnly}
          data-testid="economy-filter-crafts"
          className={`ttd-v1-tab ${craftsOnly ? "ttd-v1-tab-active" : ""}`}
          style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => {
            setCraftsOnly((v) => !v);
            onChangeCategory("all");
            setPage(0);
          }}
        >
          {hasUnlockedCrafts
            ? uiText(lang, `Needed for My Crafts (${unlockedCraftGoodIds.size})`, `Cần cho Luyện Chế (${unlockedCraftGoodIds.size})`, `炼制所需 (${unlockedCraftGoodIds.size})`)
            : uiText(lang, "Needed for My Crafts", "Cần cho Luyện Chế", "炼制所需")}
        </button>
        <button
          type="button"
          aria-pressed={specialtiesOnly}
          data-testid="economy-filter-specialties"
          className={specialtiesOnly ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
          style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => {
            setSpecialtiesOnly((v) => !v);
            setPage(0);
          }}
        >
          {uiText(lang, "Specialties Only", "Chỉ đặc sản", "仅看特产")}
        </button>
        <button
          type="button"
          aria-pressed={inStockOnly}
          data-testid="economy-filter-instock"
          className={inStockOnly ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
          style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => {
            setInStockOnly((v) => !v);
            setPage(0);
          }}
        >
          {uiText(lang, "In Stock Only", "Còn hàng", "仅看现货")}
        </button>
        <button
          type="button"
          aria-pressed={highScarcityOnly}
          data-testid="economy-filter-scarcity"
          className={highScarcityOnly ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
          style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => {
            setHighScarcityOnly((v) => !v);
            setPage(0);
          }}
        >
          {uiText(lang, "High Scarcity", "Khan hiếm", "高溢价")}
        </button>
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        <UncontrolledTextInput
          id="economy-goods-search"
          type="search"
          className="ttd-input"
          defaultValue={rawSearch}
          ariaLabel={uiText(lang, "Filter trade goods", "Lọc hàng hóa", "筛选货品")}
          placeholder={uiText(lang, "Search goods...", "Tìm nguyên liệu...", "搜索灵材...")}
          debounceMs={60}
          onDebouncedChange={(raw, folded) => {
            onSearchChange(raw, folded);
            setPage(0);
          }}
        />
        <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)", flexShrink: 0 }}>
          <span>{uiText(lang, "Sort:", "Xếp:", "排序：")}</span>
          <select
            className="ttd-input"
            value={sortKey}
            onChange={(ev) => setSortKey(ev.target.value as EconomyGoodSortKey)}
            style={{ width: "auto", minWidth: 96, height: 26, padding: "2px 6px" }}
            aria-label={uiText(lang, "Sort trade goods", "Sắp xếp hàng hóa", "货品排序")}
          >
            <option value="tier">{uiText(lang, "Tier", "Phẩm cấp", "品阶")}</option>
            <option value="price">{uiText(lang, "Price", "Giá", "价格")}</option>
            <option value="delta">{uiText(lang, "Spread Δ%", "Biến động", "涨跌")}</option>
            <option value="name">{uiText(lang, "Name", "Tên", "名称")}</option>
          </select>
        </label>
        <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
          {filtered.length} / {TRADE_GOODS_CATALOG.length}
        </span>
      </div>

      <div className="ttd-v1-ground" style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) minmax(240px, 310px)", gap: 8, alignItems: "start" }}>
        <section className="ttd-v1-inset" style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5, minWidth: 0 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", letterSpacing: "0.05em", textTransform: "uppercase", color: "var(--ttd-ink-gilt)", whiteSpace: "nowrap" }}>
              {uiText(lang, `Goods Ledger (${filtered.length})`, `Sổ Hàng Hóa (${filtered.length})`, `货品总账 (${filtered.length})`)}
            </strong>
            <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
          </div>

          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            {pageRows.length === 0 ? (
              <div style={{ padding: "16px 8px", textAlign: "center", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                {uiText(lang, "No trade goods match your filter.", "Không có hàng hóa phù hợp.", "暂无匹配货品。")}
              </div>
            ) : (
              pageRows.map((good) => {
                const label = uiText(lang, good.en, good.vi, good.zh);
                const meta = metaBundle.byGoodId.get(good.id);
                const agg = aggregatedByGoodId?.get(good.id) ?? null;
                const quote = priceByGoodId.get(good.id) ?? null;
                const displayPrice = agg?.avgPriceLt ?? quote?.price_lt ?? null;
                const displayIndex = agg?.avgPriceIndex ?? quote?.price_index ?? null;
                const baseVal = agg?.baseValueLt ?? quote?.base_value_lt ?? 0;
                const totalStock = agg?.totalStock ?? quote?.stock ?? 0;
                const localQuote = localMarketId !== null ? agg?.regionalQuotes.find((r) => r.marketId === localMarketId) ?? null : null;
                const cheapest = agg?.regionalQuotes[0] ?? null;
                const priciest = agg && agg.regionalQuotes.length > 1 ? agg.regionalQuotes[agg.regionalQuotes.length - 1] ?? null : null;
                const selected = selectedGood?.id === good.id;
                const deltaPct = displayIndex !== null && baseVal > 0 ? (displayIndex - 1) * 100 : null;
                const barPct = displayIndex !== null ? Math.max(8, Math.min(100, displayIndex * 50)) : 0;
                const scarcityStr = displayIndex === null ? "—" : displayIndex >= 1.15 ? uiText(lang, "High Scarcity", "Khan hiếm", "稀缺") : displayIndex <= 0.9 ? uiText(lang, "Surplus", "Dư cung", "充裕") : uiText(lang, "Balanced", "Cân bằng", "平衡");
                const tipLines = [
                  `${uiText(lang, "Stock (World / Local)", "Tồn (Thế giới / Tại chỗ)", "库存（天下/本地）")}: ${formatNum(totalStock, 0)} / ${localQuote !== null ? formatNum(localQuote.stock, 0) : "—"} · ${uiText(lang, "Scarcity", "Khan hiếm", "稀缺")}: ${scarcityStr}`,
                  cheapest !== null && priciest !== null
                    ? `${uiText(lang, "Cheapest", "Rẻ nhất", "最低")}: ${cheapest.marketLabel} (${formatLt(cheapest.priceLt, lang)}) · ${uiText(lang, "Priciest", "Đắt nhất", "最高")}: ${priciest.marketLabel} (${formatLt(priciest.priceLt, lang)})`
                    : displayPrice !== null
                      ? `${uiText(lang, "Avg Quote", "Giá TB", "均价")}: ${formatLt(displayPrice, lang)}`
                      : uiText(lang, "No active regional listings this season.", "Chưa có niêm yết mùa này.", "本季暂无挂牌。"),
                  meta && meta.specialtyRegions.length > 0
                    ? `${uiText(lang, "Specialty Regions", "Vùng đặc sản", "特产区域")}: ${meta.specialtyRegions.join(", ")}`
                    : `${uiText(lang, "Producing Regions", "Vùng sản xuất", "产区")}: ${(meta?.producingProvinces ?? []).map((p) => p.name).join(", ") || "—"}`,
                ];
                const tipProps = createTooltipTriggerProps<HTMLButtonElement>({
                  entityKey: `ui:economy:good:${good.id}`,
                  inlineFallback: buildInlineTooltip(
                    `ui:economy:good:${good.id}`,
                    label,
                    tipLines.join("\n"),
                    `T${good.tier} · ${humanizeSlug(good.category)} · ${meta?.weight ?? 1} wt`,
                  ),
                });
                return (
                  <button
                    key={good.id}
                    type="button"
                    data-testid={`economy-good-row-${good.id}`}
                    onClick={() => setSelectedId(good.id)}
                    {...tipProps}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 7,
                      padding: "4px 7px",
                      borderRadius: 2,
                      border: "1px solid var(--ttd-parchment-border)",
                      borderLeft: selected ? "4px solid var(--ttd-crimson-lacquer)" : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
                      color: "var(--ttd-ink-dark)",
                      textAlign: "left",
                      cursor: "pointer",
                      minWidth: 0,
                    }}
                  >
                    <img
                      src={`/assets/icons/trade_goods/${good.id}.png`}
                      alt={label}
                      width={32}
                      height={32}
                      decoding="sync"
                      onError={(ev) => {
                        const fallback = ECONOMY_CLASS_ICON_BY_CAT[good.category];
                        if (!ev.currentTarget.src.endsWith(fallback)) ev.currentTarget.src = fallback;
                      }}
                      style={{ flexShrink: 0, objectFit: "contain", background: "transparent" }}
                    />
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        {label}
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)", display: "inline-flex", alignItems: "center", gap: 3, flexWrap: "wrap" }}>
                        <span>
                          T{good.tier} · {humanizeSlug(good.category)}
                          {totalStock > 0 ? ` · ×${formatNum(totalStock, 0)}` : ""}
                        </span>
                        {meta && meta.specialtyRegions.length > 0 ? (
                          <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={11} height={11} decoding="sync" />
                        ) : null}
                      </div>
                    </div>
                    <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-end", gap: 2, flexShrink: 0, fontVariantNumeric: "tabular-nums" }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
                        <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: displayPrice !== null ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-muted)" }}>
                          {displayPrice !== null ? formatLt(displayPrice, lang) : "—"}
                        </span>
                        {deltaPct !== null && Math.abs(deltaPct) >= 3 && (
                          <span
                            style={{
                              ...PILL_BADGE_STYLE,
                              padding: "0 4px",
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
                      {displayIndex !== null && (
                        <div className="ttd-kit-bar-trough" style={{ width: 64, height: 5 }}>
                          <div style={{ height: "100%", width: `${barPct.toFixed(0)}%`, backgroundColor: "var(--ttd-brass-bright)" }} />
                        </div>
                      )}
                    </div>
                  </button>
                );
              })
            )}
          </div>

          {pageCount > 1 && (
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)" }}>
              <button type="button" className="ttd-wood-btn" disabled={safePage <= 0} onClick={() => setPage((p) => Math.max(0, p - 1))}>
                {uiText(lang, "‹ Prev", "‹ Trước", "‹ 上一页")}
              </button>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)", fontVariantNumeric: "tabular-nums" }}>
                {uiText(lang, `Page ${safePage + 1} / ${pageCount}`, `Trang ${safePage + 1} / ${pageCount}`, `第 ${safePage + 1} / ${pageCount} 页`)}
              </span>
              <button type="button" className="ttd-wood-btn" disabled={safePage >= pageCount - 1} onClick={() => setPage((p) => Math.min(pageCount - 1, p + 1))}>
                {uiText(lang, "Next ›", "Tiếp ›", "下一页 ›")}
              </button>
            </div>
          )}
        </section>

        <EconomyGoodDossier
          good={selectedGood}
          quote={selectedGood !== null ? (priceByGoodId.get(selectedGood.id) ?? null) : null}
          aggregatedQuote={selectedGood !== null ? (aggregatedByGoodId?.get(selectedGood.id) ?? null) : null}
          marketName={marketName}
          spreads={spreads}
          onOpenMarketGood={onOpenMarketGood}
          lang={lang}
        />
      </div>
    </div>
  );
}
