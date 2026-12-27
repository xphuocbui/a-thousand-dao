/**
 * Market `Sell` tab with NFD diacritic-folded search, category/sort filtering,
 * v1 10-slot `MARKET_CATEGORY_ORDER` grouping, top Phù Bảo Collector (`0.60x`),
 * FP-35 `Sell Common T1 Surplus` bar, `After:` preview, and embedded `ItemCardView` dossier (`V12` `MKT-13`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useMemo, useState } from "react";
import type { ItemCardDto, MarketPriceDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { ItemCardView } from "../../components/ItemCardView.js";
import {
  SpiritStoneAmount,
  formatLt,
  formatNum,
  resolveItemIcon,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  MARKET_CATEGORY_ORDER,
  MARKET_LIST_ROW_STYLE,
  PAWN_APPRAISAL_RATE,
  computeBulkSellUnitQuote,
  computeMarketFloorQuote,
  computePhuBaoCollectorQuote,
  computeSellUnitMultiplier,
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
import { ListingSectionHeader } from "./MarketListPane.js";

export interface MarketSellTabProps {
  readonly items: readonly ExtendedMarketItemDto[];
  readonly prices?: readonly MarketPriceDto[];
  readonly placeKind?: string | null;
  readonly playerBalanceLt?: number;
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
      if (!map.has(cKey)) map.set(cKey, p.price_index);
    }
    return map;
  }, [prices]);

  const lookupLivePriceIndex = (it: ExtendedMarketItemDto): number => {
    const tpl = (it.template_id ?? "").trim().toLowerCase();
    if (tpl.length > 0) {
      const exact = priceIndexMap.get(tpl);
      if (exact !== undefined) return exact;
      const cls = resolveMarketClassId(tpl, it.kind, it.grade).toLowerCase();
      const byCls = priceIndexMap.get(cls);
      if (byCls !== undefined) return byCls;
    }
    const kindCls = resolveMarketClassId(it.kind, it.kind, it.grade).toLowerCase();
    return priceIndexMap.get(kindCls) ?? 1.0;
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
  const t1SurplusTotalLt = useMemo(
    () =>
      t1SurplusItems.reduce((sum, it) => {
        const q = Math.max(1, Math.floor(it.qty));
        const mult = computeSellUnitMultiplier(it.kind, placeKind);
        const unit = computeBulkSellUnitQuote(it, mult, lookupLivePriceIndex(it));
        return sum + Math.max(0, Math.floor(unit * q + 1e-6));
      }, 0),
    [placeKind, t1SurplusItems, priceIndexMap],
  );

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
                    <button
                      type="button"
                      className="ttd-wood-btn"
                      disabled={busy || spent}
                      title={
                        spent
                          ? trMarket(lang, "Spent Phù Bảo has no collector value.", "Phù Bảo đã cạn linh lực không còn giá trị thu mua.", "已耗尽灵力的符宝无法出售给藏家。")
                          : undefined
                      }
                      data-testid={`btn-market-sell-collector-${it.id}`}
                      onClick={() => onSellCollector(it.id, quote, it.name)}
                    >
                      {trMarket(lang, "Sell 0.60×", "Bán 0.60×", "出售 0.60×")}
                    </button>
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
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy}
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
                <button type="button" className="ttd-wood-btn" onClick={() => setSurplusArmed(false)}>
                  {trMarket(lang, "Cancel", "Hủy", "取消")}
                </button>
              </div>
            ) : (
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={busy}
                data-testid="btn-market-sell-surplus"
                onClick={() => setSurplusArmed(true)}
              >
                {trMarket(lang, "Sell Common T1 Surplus", "Bán hàng T1 dư", "出售一阶余货")}
              </button>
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
                    const rowTip = createTooltipTriggerProps<HTMLButtonElement>({
                      entityKey: `item:${it.template_id ?? it.id}`,
                      placement: "right",
                      inlineFallback: buildInlineTooltip(
                        `item:${it.template_id ?? it.id}`,
                        it.name,
                        `${formatMarketItemKind(it.kind, lang)} · T${it.grade} · ×${formatNum(it.qty, 0)} · ${formatMarketStones(quoteUnit, stoneFormat, lang)} LT`,
                      ),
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

      {/* Right SELECTED pane with 58x58 icon, After preview & embedded ItemCardView dossier */}
      <aside
        className="ttd-v1-inset"
        style={{ display: "flex", flexDirection: "column", padding: "10px 12px", gap: 8, borderColor: "var(--ttd-sepia-line)" }}
        data-testid="market-sell-detail-pane"
      >
        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700, letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
            <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            {trMarket(lang, "SELECTED", "ĐANG CHỌN", "当前选中")}
          </div>
          <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
        </div>
        {activeItem === null ? (
          <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {trMarket(lang, "Select an item to sell.", "Chọn vật phẩm để bán.", "请选择要出售的物品。")}
          </span>
        ) : (
          <>
            <div style={{ display: "flex", alignItems: "flex-start", gap: 10 }}>
              <span style={marketIconSocketStyle(58, activeItem.rarity, activeRawCutout)}>
                <img src={resolveItemIcon(activeItem.template_id ?? activeItem.id, activeItem.kind, activeItem.element, activeItem.rarity)} alt="" width={activeRawCutout ? 50 : 52} height={activeRawCutout ? 50 : 52} style={{ objectFit: "contain" }} />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: "var(--ttd-text-large)", fontWeight: 700, color: marketRarityInkVar(activeItem.rarity), lineHeight: 1.2 }}>
                  {activeItem.name}
                </div>
                <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", marginTop: 2 }}>
                  {formatMarketItemKind(activeItem.kind, lang)} · T{activeItem.grade} · ×{formatNum(activeItem.qty, 0)}
                  {activeIsPhuBaoAny && typeof activeItem.charges === "number" && typeof activeItem.max_charges === "number"
                    ? ` · ${activeItem.charges}/${activeItem.max_charges}`
                    : ""}
                </div>
              </div>
            </div>
            {!activeIsPawnable && (
              !activeIsPhuBaoAny ? (
                <div style={{ display: "flex", alignItems: "center", gap: 5 }} data-testid="market-sell-qty-controls">
                  <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>{trMarket(lang, "Qty:", "SL:", "数量：")}</span>
                  <button type="button" className="ttd-wood-btn" style={{ minWidth: 36, minHeight: 34 }} onClick={() => setQty((q) => Math.max(1, q - 1))}>−</button>
                  <span style={{ minWidth: 26, textAlign: "center", fontSize: "var(--ttd-text-body)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>{effectiveQty}</span>
                  <button type="button" className="ttd-wood-btn" style={{ minWidth: 36, minHeight: 34 }} onClick={() => setQty((q) => Math.min(maxQty, q + 1))}>+</button>
                  <button type="button" className="ttd-wood-btn" style={{ minHeight: 34 }} onClick={() => setQty(maxQty)}>
                    {trMarket(lang, "Max", "Tối đa", "全部")}
                  </button>
                </div>
              ) : null
            )}
            {activeIsPhuBaoAny ? (
              <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: activePhuBaoSpent ? "var(--ttd-delta-neg)" : "var(--ttd-delta-pos)", fontVariantNumeric: "tabular-nums" }} data-testid="market-collector-quote">
                {activePhuBaoSpent
                  ? trMarket(lang, "Private Collector · Spent (0 LT)", "Nhà sưu tầm · Đã cạn (0 LT)", "符宝藏家 · 已耗尽 (0 灵石)")
                  : `${trMarket(lang, "Collector appraisal (0.60×)", "Thẩm định thu mua (0.60×)", "藏家估价 (0.60×)")}: ${formatLt(activePhuBaoQuote)}`}
              </div>
            ) : activeIsPawnable ? (
              <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-delta-pos)", fontVariantNumeric: "tabular-nums" }} data-testid="market-pawn-quote">
                {trMarket(lang, "Pavilion pawn quote (0.55×)", "Định giá cầm đồ Bảo Các (0.55×)", "宝阁典当估价 (0.55×)")}: {formatLt(pawnQuote)}
              </div>
            ) : (
              <>
                <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
                  {trMarket(lang, "Unit quote", "Đơn giá", "收购单价")} ({Math.round(sellMult * 100)}%): {formatLt(unitValue)}
                </div>
                <div style={{ fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-delta-pos)", fontVariantNumeric: "tabular-nums" }}>
                  {trMarket(lang, "Est. payout", "Thu về dự kiến", "预计所得")}: {formatLt(estPayout)}
                </div>
                {effectiveQty > 1 && (
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="market-sell-curve-note">
                    {trMarket(
                      lang,
                      "Multi-unit bulk sells follow Formula G falling price curve — final payout confirmed by server.",
                      "Bán số lượng lớn áp dụng đường giá giảm Công thức G — tiền nhận do máy chủ xác nhận.",
                      "大宗批量出售适用公式G递减曲线——最终所得以服务器为准。",
                    )}
                  </div>
                )}
              </>
            )}
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", fontWeight: 600, fontVariantNumeric: "tabular-nums" }}>
              {trMarket(lang, "After:", "Sau bán:", "售后：")}{" "}
              {formatMarketStones(playerBalanceLt + activeProceeds, stoneFormat, lang)} · {Math.max(0, carryWeight - removedWeight)}/{cargoCap} wt
            </div>
            {activeLocked && (
              <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-neg)" }} data-testid="market-sell-lock-note">
                {trMarket(lang, "Bound, equipped, reserved, natal, or consigned items cannot be sold.", "Vật phẩm khóa/đang trang bị/đang ký gửi không thể bán.", "绑定、已装备、预留、本命或寄售物品不可出售。")}
              </div>
            )}
            {activeIsPhuBaoAny && onSellCollector !== undefined ? (
              <button
                type="button"
                className={busy || activeLocked || activePhuBaoSpent || !activeIsPhuBao ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
                disabled={busy || activeLocked || activePhuBaoSpent || !activeIsPhuBao}
                title={
                  activePhuBaoSpent
                    ? trMarket(lang, "Spent Phù Bảo has no collector value.", "Phù Bảo đã cạn linh lực không còn giá trị thu mua.", "已耗尽灵力的符宝无法出售给藏家。")
                    : undefined
                }
                data-testid="btn-market-sell-collector-selected"
                onClick={() => onSellCollector(activeItem.id, activePhuBaoQuote, activeItem.name)}
                style={{ flex: "none", width: "100%", minHeight: 36, fontWeight: 700 }}
              >
                {activePhuBaoSpent
                  ? trMarket(lang, "Private Collector · Spent (0 LT)", "Nhà sưu tầm · Đã cạn (0 LT)", "符宝藏家 · 已耗尽 (0 灵石)")
                  : trMarket(
                      lang,
                      `Private Collector 0.60× (${formatLt(activePhuBaoQuote)})`,
                      `Nhà sưu tầm 0.60× (${formatLt(activePhuBaoQuote)})`,
                      `符宝藏家 0.60× (${formatLt(activePhuBaoQuote)})`,
                    )}
              </button>
            ) : activeIsPawnable && onPawn !== undefined ? (
              <button
                type="button"
                className={busy || activeLocked ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
                disabled={busy || activeLocked}
                data-testid="btn-market-pawn-selected"
                onClick={() => onPawn(activeItem.id, activeItem.name)}
                style={{ flex: "none", width: "100%", minHeight: 36, fontWeight: 700 }}
              >
                {trMarket(lang, `Pawn at Pavilion (${formatLt(pawnQuote)})`, `Cầm tại Bảo Các (${formatLt(pawnQuote)})`, `宝阁典当 (${formatLt(pawnQuote)})`)}
              </button>
            ) : (
              <button
                type="button"
                className={busy || activeLocked ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
                disabled={busy || activeLocked}
                data-testid="btn-market-sell-selected"
                onClick={() => onSell(activeItem.id, effectiveQty, activeItem.name)}
                style={{ flex: "none", width: "100%", minHeight: 36, fontWeight: 700 }}
              >
                {trMarket(lang, `Sell (${effectiveQty})`, `Bán (${effectiveQty})`, `出售 (${effectiveQty})`)}
              </button>
            )}

            <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.85 }} />
            <ItemCardView item={activeItem as ItemCardDto} lang={lang} />
          </>
        )}
      </aside>
    </div>
  );
}
