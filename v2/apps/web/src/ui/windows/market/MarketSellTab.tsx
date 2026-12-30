/**
 * Market `Sell` tab with NFD diacritic-folded search, category/sort filtering,
 * v1 10-slot `MARKET_CATEGORY_ORDER` grouping, top Phù Bảo Collector (`0.60x`),
 * FP-35 `Sell Common T1 Surplus` bar, `After:` preview, and embedded `ItemCardView` dossier (`V12` `MKT-13`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useMemo, useState } from "react";
import type { MarketPriceDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import {
  SpiritStoneAmount,
  formatLt,
  formatNum,
  resolveItemIcon,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import {
  buildInlineTooltip,
  createItemCardTooltipTriggerProps,
  createTooltipTriggerProps,
} from "../../tooltip/use_tooltip_trigger.js";
import {
  MARKET_CATEGORY_ORDER,
  MARKET_LIST_ROW_STYLE,
  PAWN_APPRAISAL_RATE,
  computeBulkSellUnitQuote,
  computeMarketFloorQuote,
  computePhuBaoCollectorQuote,
  computeSellUnitMultiplier,
  evaluateMarketSellLiquidity,
  formatMarketItemKind,
  formatMarketStones,
  isCommonT1SurplusItem,
  isItemMarketLocked,
  isPhuBaoItem,
  isPhuBaoSpent,
  isRawCutoutGroup,
  isTier2PawnableItem,
  marketIconSocketStyle,
  marketRarityInkVar,
  matchesMarketSellCategory,
  resolveMarketClassId,
  resolveV1MarketGroup,
  trMarket,
  type ExtendedMarketItemDto,
  type MarketCategoryFilter,
  type MarketSortMode,
  type MarketStoneFormat,
} from "./market_helpers.js";
import { normalizeMarketItemCardDto } from "./market_parity_helpers.js";
import { MarketSellDetailPane } from "./MarketSellDetailPane.js";
import { ListingSectionHeader } from "./MarketListPane.js";

export interface MarketSellTabProps {
  readonly items: readonly ExtendedMarketItemDto[];
  readonly prices?: readonly MarketPriceDto[];
  readonly placeKind?: string | null;
  readonly playerBalanceLt?: number;
  readonly poolSpendableLt?: number | null;
  readonly carryWeight?: number;
  readonly cargoCap?: number;
  readonly stoneFormat?: MarketStoneFormat;
  readonly foldedSearch: string;
  readonly catFilter: MarketCategoryFilter;
  readonly sortMode: MarketSortMode;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onSell: (itemId: string, qty: number, itemLabel: string) => void;
  readonly onSellSurplusBatch?: (
    batch: ReadonlyArray<{ readonly itemId: string; readonly qty: number; readonly itemLabel: string }>,
  ) => Promise<void>;
  readonly onPawn?: (itemId: string, itemLabel: string) => void;
  readonly onSellCollector?: (itemId: string, quoteLt: number, itemLabel: string) => void;
}

/** 2-column Sell split view matching v1 `17_market.png` with Collector, T1 Surplus & `ItemCardView`. */
export function MarketSellTab({
  items,
  prices,
  placeKind,
  playerBalanceLt = 0,
  poolSpendableLt = null,
  carryWeight = 0,
  cargoCap = 30,
  stoneFormat = "plain",
  foldedSearch,
  catFilter,
  sortMode,
  busy,
  lang,
  onSell,
  onSellSurplusBatch,
  onPawn,
  onSellCollector,
}: MarketSellTabProps) {
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [qty, setQty] = useState(1);
  const [surplusArmed, setSurplusArmed] = useState(false);
  const [hoveredId, setHoveredId] = useState<string | null>(null);
  const [brokenIcons, setBrokenIcons] = useState<ReadonlySet<string>>(() => new Set());

  const priceIndexMap = useMemo(() => {
    const map = new Map<string, number>();
    for (const p of prices ?? []) {
      if (!Number.isFinite(p.price_index) || p.price_index <= 0) continue;
      const gKey = p.good_id.trim().toLowerCase();
      map.set(gKey, p.price_index);
      const cKey = resolveMarketClassId(gKey).toLowerCase();
      if (cKey.length > 0 && !map.has(cKey)) map.set(cKey, p.price_index);
    }
    return map;
  }, [prices]);

  const lookupLivePriceIndex = (it: ExtendedMarketItemDto): number => {
    const tpl = (it.template_id ?? "").trim().toLowerCase();
    if (tpl === "linh_thach_khoang") return 1.0;
    if (tpl.length > 0) {
      const exact = priceIndexMap.get(tpl);
      if (exact !== undefined) return exact;
      const cls = resolveMarketClassId(tpl, it.kind, it.grade).toLowerCase();
      if (cls.length > 0) {
        const byCls = priceIndexMap.get(cls);
        if (byCls !== undefined) return byCls;
      }
    }
    const kindCls = resolveMarketClassId(it.kind, it.kind, it.grade).toLowerCase();
    return kindCls.length > 0 ? (priceIndexMap.get(kindCls) ?? 1.0) : 1.0;
  };

  const filtered = useMemo(() => {
    const out = items.filter((it) => {
      if (it.planted === true) return false;
      if (!matchesMarketSellCategory(it, catFilter)) return false;
      if (foldedSearch.length > 0) {
        const hay = fold(`${it.name} ${it.kind} ${it.template_id ?? ""}`);
        if (!hay.includes(foldedSearch)) return false;
      }
      return true;
    });
    if (sortMode === "price_asc") out.sort((a, b) => a.value_lt - b.value_lt);
    else if (sortMode === "price_desc") out.sort((a, b) => b.value_lt - a.value_lt);
    else if (sortMode === "stock_desc") out.sort((a, b) => b.qty - a.qty);
    else out.sort((a, b) => (a.tier ?? a.grade) - (b.tier ?? b.grade) || a.name.localeCompare(b.name));
    return out;
  }, [catFilter, foldedSearch, items, sortMode]);

  const activeItem = filtered.find((it) => it.id === selectedId) ?? filtered[0] ?? null;
  const maxQty = activeItem !== null ? Math.max(1, Math.floor(activeItem.qty)) : 1;

  useEffect(() => {
    setQty(1);
  }, [activeItem?.id]);

  useEffect(() => {
    const urls = filtered.map((it) => resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity));
    urls.push("/assets/icons/trade_goods/class_herb1.png");
    warmImageUrls(urls);
  }, [filtered]);

  const sellMult = activeItem !== null ? computeSellUnitMultiplier(activeItem.kind, placeKind) : 0.6;
  const activeLocked = activeItem !== null && isItemMarketLocked(activeItem);
  const activeIsPhuBaoAny = activeItem !== null && isPhuBaoItem(activeItem);
  const activeIsPawnable = activeItem !== null && isTier2PawnableItem(activeItem);
  const effectiveQty = activeIsPawnable || activeIsPhuBaoAny ? 1 : Math.max(1, Math.min(maxQty, qty));
  const activeIsPhuBao = activeIsPhuBaoAny && !activeLocked;
  const activePhuBaoSpent = activeItem !== null && isPhuBaoSpent(activeItem);
  const activePhuBaoQuote = activeItem !== null ? computePhuBaoCollectorQuote(activeItem) : 0;
  const pawnBaseLt =
    activeItem !== null && typeof activeItem.appraised_lt === "number" && activeItem.appraised_lt > 0
      ? activeItem.appraised_lt
      : (activeItem?.value_lt ?? 0);
  const pawnQuote = activeItem !== null ? computeMarketFloorQuote(pawnBaseLt, PAWN_APPRAISAL_RATE) : 0;
  const collectorItems = useMemo(
    () => items.filter((it) => !isItemMarketLocked(it) && isPhuBaoItem(it)),
    [items],
  );
  // FP-35 safe T1 common surplus candidates (strictly tier === 1, excludes T0 talismans, locked, natal, phu_bao, non-fungible, pills & materials).
  const t1SurplusItems = useMemo(() => items.filter(isCommonT1SurplusItem), [items]);
  const { t1SurplusTotalLt, t1SurplusMinStackLt } = useMemo(() => {
    let total = 0;
    let minStack = Number.POSITIVE_INFINITY;
    for (const it of t1SurplusItems) {
      const q = Math.max(1, Math.floor(it.qty));
      const mult = computeSellUnitMultiplier(it.kind, placeKind);
      const unit = computeBulkSellUnitQuote(it, mult, lookupLivePriceIndex(it));
      const stackLt = Math.max(0, Math.floor(unit * q + 1e-6));
      total += stackLt;
      if (stackLt < minStack) minStack = stackLt;
    }
    return {
      t1SurplusTotalLt: total,
      t1SurplusMinStackLt: Number.isFinite(minStack) ? minStack : 0,
    };
  }, [placeKind, t1SurplusItems, priceIndexMap]);
  const surplusFullLiquidity = evaluateMarketSellLiquidity(t1SurplusTotalLt, poolSpendableLt);
  const surplusMinLiquidity = evaluateMarketSellLiquidity(t1SurplusMinStackLt, poolSpendableLt);
  const surplusPoolBlockedReason = surplusMinLiquidity.blocked
    ? trMarket(lang, `Market pool cannot cover any surplus stack (spendable ${formatLt(surplusMinLiquidity.spendableLt)} < min stack ${formatLt(t1SurplusMinStackLt)}).`, `Quỹ phường thị không đủ mua bất kỳ lô hàng dư nào (khả dụng ${formatLt(surplusMinLiquidity.spendableLt)} < lô nhỏ nhất ${formatLt(t1SurplusMinStackLt)}).`, `坊市公池可用流动性不足以收购任意一批余货（可用 ${formatLt(surplusMinLiquidity.spendableLt)} < 最小批 ${formatLt(t1SurplusMinStackLt)}）。`)
    : undefined;
  const surplusPoolTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:market:sell_surplus_pool",
    disabled: surplusPoolBlockedReason === undefined,
    placement: "top-left",
    inlineFallback: surplusPoolBlockedReason !== undefined ? buildInlineTooltip("ui:market:sell_surplus_pool", trMarket(lang, "Sell Common T1 Surplus", "Bán hàng T1 dư", "出售一阶余货"), surplusPoolBlockedReason) : undefined,
  });

  const rawUnitValue =
    activeItem !== null ? computeBulkSellUnitQuote(activeItem, sellMult, lookupLivePriceIndex(activeItem)) : 0;
  const unitValue = Math.max(0, Math.floor(rawUnitValue + 1e-6));
  const estPayout = activeItem !== null ? Math.max(0, Math.floor(rawUnitValue * effectiveQty + 1e-6)) : 0;

  const groupedSell = useMemo(() => {
    const map = new Map<string, ExtendedMarketItemDto[]>();
    for (const it of filtered) {
      const grp = resolveV1MarketGroup(it.kind, it.template_id ?? it.name);
      const bucket = map.get(grp);
      if (bucket !== undefined) bucket.push(it);
      else map.set(grp, [it]);
    }
    return map;
  }, [filtered]);

  const activeGroup = activeItem !== null ? resolveV1MarketGroup(activeItem.kind, activeItem.template_id ?? activeItem.name) : "material";
  const activeRawCutout = isRawCutoutGroup(activeGroup);
  const activeProceeds = activeIsPhuBaoAny ? activePhuBaoQuote : activeIsPawnable ? pawnQuote : estPayout;
  const sellLiquidity = evaluateMarketSellLiquidity(activeProceeds, poolSpendableLt);
  const removedWeight = activeItem !== null && activeItem.kind.toLowerCase() !== "storage" ? effectiveQty : 0;

  return (
    <div
      className="ttd-v1-ground"
      style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 350px", gap: 8, padding: 6, borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", alignItems: "start" }}
      data-testid="market-sell-tab"
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
        {/* Phù Bảo Private Collector (0.60x) positioned at TOP matching v1 market_window.gd:1740 */}
        {collectorItems.length > 0 && onSellCollector !== undefined && (
          <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "7px 9px", gap: 5 }} data-testid="market-sell-collector-section">
            <ListingSectionHeader
              icon="/assets/icons/items/talisman_phu_bao.png"
              label={trMarket(lang, "PHÙ BẢO PRIVATE COLLECTOR · 0.60×", "THU MUA PHÙ BẢO · 0.60×", "符宝藏家 · 0.60×")}
              count={collectorItems.length}
            />
            <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 150, overflowY: "auto" }}>
              {collectorItems.map((it) => {
                const spent = isPhuBaoSpent(it);
                const quote = computePhuBaoCollectorQuote(it);
                const colPoolBlocked = evaluateMarketSellLiquidity(quote, poolSpendableLt).blocked;
                const colReason = spent
                  ? trMarket(lang, "Spent Phù Bảo has no collector value.", "Phù Bảo đã cạn linh lực không còn giá trị thu mua.", "已耗尽灵力的符宝无法出售给藏家。")
                  : colPoolBlocked
                    ? trMarket(lang, "Market pool lacks spendable liquidity above reserve floor.", "Quỹ phường thị không đủ thanh khoản trên mức dự trữ.", "坊市公池可用流动性不足。")
                    : undefined;
                const colTip = createTooltipTriggerProps<HTMLSpanElement>({
                  entityKey: `ui:market:collector:${it.id}`,
                  disabled: colReason === undefined,
                  placement: "top-left",
                  inlineFallback:
                    colReason !== undefined
                      ? buildInlineTooltip(`ui:market:collector:${it.id}`, trMarket(lang, "Private Collector", "Thu mua Phù Bảo", "符宝藏家"), colReason)
                      : undefined,
                });
                return (
                  <div
                    key={`pb-${it.id}`}
                    style={{ display: "flex", alignItems: "center", gap: 8, padding: "5px 7px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-row-paper)", fontSize: "var(--ttd-text-small)" }}
                  >
                    <span style={marketIconSocketStyle(44, it.rarity, false)}>
                      <img src={resolveItemIcon(it.template_id ?? it.id, "talisman_phu_bao", it.element, it.rarity)} alt="" width={38} height={38} style={{ objectFit: "contain" }} />
                    </span>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 700, color: marketRarityInkVar(it.rarity), overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                        {formatMarketItemKind(it.kind, lang)} · {spent ? trMarket(lang, "Spent", "Đã cạn", "已耗尽") : "0.60×"}
                      </div>
                    </div>
                    <span style={{ fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>{formatLt(quote)}</span>
                    <span style={{ display: "inline-flex" }} {...colTip}>
                      <button
                        type="button"
                        className="ttd-wood-btn"
                        disabled={busy || spent || colPoolBlocked}
                        data-testid={`btn-market-sell-collector-${it.id}`}
                        onClick={() => onSellCollector(it.id, quote, it.name)}
                      >
                        {trMarket(lang, "Sell 0.60×", "Bán 0.60×", "出售 0.60×")}
                      </button>
                    </span>
                  </div>
                );
              })}
            </div>
          </section>
        )}

        {/* FP-35 Sell Common T1 Surplus batch bar (`W21-10-07`) */}
        {t1SurplusItems.length > 0 && (
          <div
            data-testid="market-sell-surplus-bar"
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              flexWrap: "wrap",
              gap: 8,
              padding: "6px 9px",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-dim)",
              backgroundColor: "var(--ttd-parchment-card)",
              fontSize: "var(--ttd-text-small)",
            }}
          >
            <span style={{ display: "inline-flex", alignItems: "center", flexWrap: "wrap", gap: 6, color: "var(--ttd-ink-dark)", fontWeight: 600 }}>
              <span>
                {trMarket(
                  lang,
                  `Common T1 Surplus: ${t1SurplusItems.length} unlocked stack(s)`,
                  `Hàng T1 thường dư: ${t1SurplusItems.length} món mở khóa`,
                  `常见一阶余货：${t1SurplusItems.length} 件`,
                )}
              </span>
              <span style={{ color: "var(--ttd-delta-pos)", fontWeight: 700, display: "inline-flex", alignItems: "center", gap: 3 }}>
                (≈<SpiritStoneAmount amount={formatMarketStones(t1SurplusTotalLt, stoneFormat, lang)} size={14} />)
              </span>
            </span>
            {surplusArmed ? (
              <div style={{ display: "flex", gap: 5 }}>
                <span style={{ display: "inline-flex" }} {...surplusPoolTip}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy || surplusMinLiquidity.blocked}
                    data-testid="btn-market-sell-surplus-confirm"
                    onClick={() => {
                      setSurplusArmed(false);
                      const batch = t1SurplusItems.map((it) => ({
                        itemId: it.id,
                        qty: Math.max(1, Math.floor(it.qty)),
                        itemLabel: it.name,
                      }));
                      if (onSellSurplusBatch !== undefined) {
                        void onSellSurplusBatch(batch);
                      } else if (batch[0] !== undefined) {
                        for (const entry of batch) {
                          onSell(entry.itemId, entry.qty, entry.itemLabel);
                        }
                      }
                    }}
                  >
                    {trMarket(
                      lang,
                      `Confirm Sell All (${t1SurplusItems.length})`,
                      `Xác nhận bán hết (${t1SurplusItems.length})`,
                      `确认清仓 (${t1SurplusItems.length})`,
                    )}
                  </button>
                </span>
                <button type="button" className="ttd-wood-btn" onClick={() => setSurplusArmed(false)}>
                  {trMarket(lang, "Cancel", "Hủy", "取消")}
                </button>
              </div>
            ) : (
              <span style={{ display: "inline-flex" }} {...surplusPoolTip}>
                <button
                  type="button"
                  className="ttd-wood-btn"
                  disabled={busy || surplusMinLiquidity.blocked}
                  data-testid="btn-market-sell-surplus"
                  onClick={() => setSurplusArmed(true)}
                >
                  {trMarket(lang, "Sell Common T1 Surplus", "Bán hàng T1 dư", "出售一阶余货")}
                </button>
              </span>
            )}
            {surplusFullLiquidity.blocked && (
              <div data-testid="market-sell-surplus-pool-warning" style={{ width: "100%", fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-delta-warn)", fontVariantNumeric: "tabular-nums" }}>
                {surplusMinLiquidity.blocked
                  ? trMarket(lang, `Market pool cannot cover any surplus stack (spendable ${formatLt(surplusFullLiquidity.spendableLt)} vs total ${formatLt(t1SurplusTotalLt)}).`, `Quỹ phường thị không đủ mua bất kỳ lô hàng dư nào (khả dụng ${formatLt(surplusFullLiquidity.spendableLt)} / tổng ${formatLt(t1SurplusTotalLt)}).`, `坊市公池无法收购任意余货（可用 ${formatLt(surplusFullLiquidity.spendableLt)} / 总计 ${formatLt(t1SurplusTotalLt)}）。`)
                  : trMarket(lang, `Market pool covers only partial surplus (${formatLt(surplusFullLiquidity.spendableLt)} spendable vs ${formatLt(t1SurplusTotalLt)} total) — batch will stop when pool hits reserve floor.`, `Quỹ phường thị chỉ đủ một phần hàng dư (${formatLt(surplusFullLiquidity.spendableLt)} khả dụng / tổng ${formatLt(t1SurplusTotalLt)}) — đợt bán sẽ dừng khi chạm quỹ dự trữ.`, `坊市公池仅可覆盖部分余货（可用 ${formatLt(surplusFullLiquidity.spendableLt)} / 总计 ${formatLt(t1SurplusTotalLt)}）——触及储备线后批售将自动停止。`)}
              </div>
            )}
          </div>
        )}

        {/* Grouped inventory list */}
        <div style={{ display: "flex", flexDirection: "column", gap: 8, minHeight: 320, maxHeight: "calc(100vh - 340px)", overflowY: "auto", paddingRight: 2 }}>
          {filtered.length === 0 ? (
            <div className="ttd-v1-inset" style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: "14px 10px", textAlign: "center" }}>
              {trMarket(lang, "No tradeable items match this filter.", "Không có vật phẩm phù hợp để bán.", "暂无匹配的可售物品。")}
            </div>
          ) : (
            MARKET_CATEGORY_ORDER.map((spec) => {
              const rows = groupedSell.get(spec.key);
              if (rows === undefined || rows.length === 0) return null;
              const rawCutout = isRawCutoutGroup(spec.key);
              return (
                <section key={spec.key} className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", gap: 5, padding: "7px 9px" }}>
                  <ListingSectionHeader icon={spec.icon} label={trMarket(lang, spec.en, spec.vi, spec.zh)} count={rows.length} />
                  {rows.map((it) => {
                    const selected = activeItem?.id === it.id;
                    const hovered = hoveredId === it.id;
                    const lockedIt = isItemMarketLocked(it);
                    const rowPhuBao = isPhuBaoItem(it);
                    const rowPawnable = isTier2PawnableItem(it);
                    const rowPawnBase = typeof it.appraised_lt === "number" && it.appraised_lt > 0 ? it.appraised_lt : it.value_lt;
                    const quoteUnit = rowPhuBao
                      ? computePhuBaoCollectorQuote(it)
                      : rowPawnable
                        ? computeMarketFloorQuote(rowPawnBase, PAWN_APPRAISAL_RATE)
                        : Math.max(0, Math.floor(computeBulkSellUnitQuote(it, computeSellUnitMultiplier(it.kind, placeKind), lookupLivePriceIndex(it)) + 1e-6));
                    const iconBroken = brokenIcons.has(it.id);
                    const sellRateLabel = rowPhuBao
                      ? "0.60×"
                      : rowPawnable
                        ? "0.55×"
                        : `${Math.round(computeSellUnitMultiplier(it.kind, placeKind) * 100)}%`;
                    const rowCardWithQuote = normalizeMarketItemCardDto(it, [
                      `${trMarket(lang, "Quote", "Giá thu", "收购价")}: ${formatMarketStones(quoteUnit, stoneFormat, lang)} (${sellRateLabel})`,
                    ]);
                    const rowTip = createItemCardTooltipTriggerProps<HTMLButtonElement>({
                      item: rowCardWithQuote,
                      lang,
                      placement: "right",
                      wornItems: items.map((w) => normalizeMarketItemCardDto(w)),
                    });
                    return (
                      <button
                        key={it.id}
                        type="button"
                        {...rowTip}
                        onMouseEnter={(ev) => {
                          setHoveredId(it.id);
                          rowTip.onMouseEnter(ev);
                        }}
                        onMouseLeave={(ev) => {
                          setHoveredId((prev) => (prev === it.id ? null : prev));
                          rowTip.onMouseLeave(ev);
                        }}
                        onClick={() => setSelectedId(it.id)}
                        data-testid={`market-sell-row-${it.id}`}
                        style={{
                          ...MARKET_LIST_ROW_STYLE,
                          opacity: lockedIt ? 0.72 : 1,
                          border: selected || hovered ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                          backgroundColor: selected ? "var(--ttd-row-paper-sel)" : hovered ? "var(--ttd-parchment-card)" : "var(--ttd-row-paper)",
                          transition: "background-color 110ms ease, border-color 110ms ease",
                        }}
                      >
                        <span style={marketIconSocketStyle(54, it.rarity, rawCutout)}>
                          <img
                            src={iconBroken ? "/assets/icons/trade_goods/class_herb1.png" : resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity)}
                            alt=""
                            width={rawCutout ? 46 : 48}
                            height={rawCutout ? 46 : 48}
                            decoding="sync"
                            onError={() => {
                              if (!iconBroken) {
                                setBrokenIcons((prev) => {
                                  const next = new Set(prev);
                                  next.add(it.id);
                                  return next;
                                });
                              }
                            }}
                            style={{ objectFit: "contain" }}
                          />
                        </span>
                        <div style={{ flex: 1, minWidth: 0 }}>
                          <div style={{ fontWeight: 700, fontSize: "var(--ttd-text-body)", color: marketRarityInkVar(it.rarity), overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                            {it.name}
                          </div>
                          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                            {formatMarketItemKind(it.kind, lang)} · T{it.grade} · ×{formatNum(it.qty, 0)}
                            {lockedIt ? ` · ${trMarket(lang, "Locked", "Khóa", "已锁")}` : ""}
                          </div>
                        </div>
                        <SpiritStoneAmount
                          amount={formatMarketStones(quoteUnit, stoneFormat, lang)}
                          size={14}
                          style={{ fontWeight: 700, fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)" }}
                        />
                      </button>
                    );
                  })}
                </section>
              );
            })
          )}
        </div>
      </div>

      <MarketSellDetailPane
        activeItem={activeItem}
        allItems={items}
        activeRawCutout={activeRawCutout}
        activeLocked={activeLocked}
        activeIsPhuBaoAny={activeIsPhuBaoAny}
        activeIsPhuBao={activeIsPhuBao}
        activePhuBaoSpent={activePhuBaoSpent}
        activePhuBaoQuote={activePhuBaoQuote}
        activeIsPawnable={activeIsPawnable}
        pawnQuote={pawnQuote}
        sellMult={sellMult}
        unitValue={unitValue}
        estPayout={estPayout}
        activeProceeds={activeProceeds}
        removedWeight={removedWeight}
        effectiveQty={effectiveQty}
        maxQty={maxQty}
        playerBalanceLt={playerBalanceLt}
        sellLiquidityBlocked={sellLiquidity.blocked}
        sellLiquiditySpendableLt={sellLiquidity.spendableLt}
        carryWeight={carryWeight}
        cargoCap={cargoCap}
        stoneFormat={stoneFormat}
        busy={busy}
        lang={lang}
        onChangeQty={setQty}
        onSell={onSell}
        {...(onPawn !== undefined ? { onPawn } : {})}
        {...(onSellCollector !== undefined ? { onSellCollector } : {})}
      />
    </div>
  );
}
