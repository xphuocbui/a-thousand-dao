/**
 * Market `Sell` tab with NFD diacritic-folded search, category/sort filtering,
 * right-hand selected detail pane, quantity controls, and exact Rust class-key payloads.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useMemo, useState } from "react";
import type { MarketPriceDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { formatLt, formatNum, resolveItemIcon, type UiLang } from "../../components/index.js";
import {
  MARKET_LIST_ROW_STYLE,
  PAWN_APPRAISAL_RATE,
  computeBulkSellUnitQuote,
  computeMarketFloorQuote,
  computePhuBaoCollectorQuote,
  computeSellUnitMultiplier,
  formatMarketItemKind,
  isItemMarketLocked,
  isPhuBaoItem,
  isPhuBaoSpent,
  isTier2PawnableItem,
  marketIconSocketStyle,
  resolveMarketClassId,
  trMarket,
  type ExtendedMarketItemDto,
  type MarketCategoryFilter,
  type MarketSortMode,
} from "./market_helpers.js";

export interface MarketSellTabProps {
  readonly items: readonly ExtendedMarketItemDto[];
  readonly prices?: readonly MarketPriceDto[];
  readonly placeKind?: string | null;
  readonly foldedSearch: string;
  readonly catFilter: MarketCategoryFilter;
  readonly sortMode: MarketSortMode;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onSell: (itemId: string, qty: number, itemLabel: string) => void;
  readonly onPawn?: (itemId: string, itemLabel: string) => void;
  readonly onSellCollector?: (itemId: string, quoteLt: number, itemLabel: string) => void;
}

/** 2-column Sell split view matching Market Buy, with Tier-2 Pavilion Pawn & Phù Bảo Collector. */
export function MarketSellTab({
  items,
  prices,
  placeKind,
  foldedSearch,
  catFilter,
  sortMode,
  busy,
  lang,
  onSell,
  onPawn,
  onSellCollector,
}: MarketSellTabProps) {
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [qty, setQty] = useState(1);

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
      const k = it.kind.toLowerCase();
      if (catFilter !== "all") {
        if (catFilter === "gear" && !k.includes("artifact") && !k.includes("storage")) return false;
        if (catFilter === "art" && !k.includes("cong_phap") && !k.includes("manual") && !k.includes("diagram")) return false;
        if (catFilter === "herb" && !k.includes("herb")) return false;
        if (catFilter === "ore" && !k.includes("material") && !k.includes("ore")) return false;
        if (catFilter === "beast" && !k.includes("beast") && !k.includes("egg")) return false;
        if (catFilter === "pill" && !k.includes("pill")) return false;
        if (catFilter === "talisman" && !k.includes("talisman")) return false;
        if (catFilter === "special" && !k.includes("special") && !k.includes("treasure")) return false;
      }
      if (foldedSearch.length > 0) {
        const hay = fold(`${it.name} ${it.kind} ${it.template_id ?? ""}`);
        if (!hay.includes(foldedSearch)) return false;
      }
      return true;
    });
    if (sortMode === "price_asc") out.sort((a, b) => a.value_lt - b.value_lt);
    else if (sortMode === "price_desc") out.sort((a, b) => b.value_lt - a.value_lt);
    else if (sortMode === "stock_desc") out.sort((a, b) => b.qty - a.qty);
    return out;
  }, [catFilter, foldedSearch, items, sortMode]);

  const activeItem = filtered.find((it) => it.id === selectedId) ?? filtered[0] ?? null;
  const maxQty = activeItem !== null ? Math.max(1, Math.floor(activeItem.qty)) : 1;

  useEffect(() => {
    setQty(1);
  }, [activeItem?.id]);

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
  // Match Rust `market_ops.rs:273,378`: live price_index + 7 LT fixed spirit ore buyback.
  const unitValue =
    activeItem !== null ? computeBulkSellUnitQuote(activeItem, sellMult, lookupLivePriceIndex(activeItem)) : 0;
  const estPayout = activeItem !== null ? Math.max(0, Math.floor(unitValue * effectiveQty + 1e-6)) : 0;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }} data-testid="market-sell-tab">
    <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.32fr) minmax(0, 0.94fr)", gap: 7, alignItems: "start" }}>
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)" }}>
            {trMarket(lang, "YOUR INVENTORY TO SELL", "VẬT PHẨM CÓ THỂ BÁN", "可售行囊物品")}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{filtered.length}</span>
        </div>
        {filtered.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: "8px 4px" }}>
            {trMarket(lang, "No tradeable items match this filter.", "Không có vật phẩm phù hợp để bán.", "暂无匹配的可售物品。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 330, overflowY: "auto" }}>
            {filtered.map((it) => {
              const selected = activeItem?.id === it.id;
              const lockedIt = isItemMarketLocked(it);
              const rowPhuBao = isPhuBaoItem(it);
              const rowPawnable = isTier2PawnableItem(it);
              const rowPawnBase = typeof it.appraised_lt === "number" && it.appraised_lt > 0 ? it.appraised_lt : it.value_lt;
              const quoteUnit = rowPhuBao
                ? computePhuBaoCollectorQuote(it)
                : rowPawnable
                  ? computeMarketFloorQuote(rowPawnBase, PAWN_APPRAISAL_RATE)
                  : Math.max(0, Math.floor(computeBulkSellUnitQuote(it, computeSellUnitMultiplier(it.kind, placeKind), lookupLivePriceIndex(it)) + 1e-6));
              return (
                <button
                  key={it.id}
                  type="button"
                  onClick={() => setSelectedId(it.id)}
                  data-testid={`market-sell-row-${it.id}`}
                  style={{
                    ...MARKET_LIST_ROW_STYLE,
                    opacity: lockedIt ? 0.66 : 1,
                    border: selected ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                    backgroundColor: selected ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-light)",
                  }}
                >
                  <span style={marketIconSocketStyle(30)}>
                    <img src={resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity)} alt="" width={26} height={26} style={{ objectFit: "contain" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {formatMarketItemKind(it.kind, lang)} · ×{formatNum(it.qty, 0)}
                      {lockedIt ? ` · ${trMarket(lang, "Locked", "Khóa", "已锁")}` : ""}
                    </div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                    {formatLt(quoteUnit)}
                  </span>
                </button>
              );
            })}
          </div>
        )}
      </section>

      <aside
        style={{ ...PANEL_CARD_STYLE, padding: "8px 9px", gap: 7, backgroundColor: "var(--ttd-parchment-light)", border: "1px solid var(--ttd-sepia-line)" }}
        data-testid="market-sell-detail-pane"
      >
        <div style={{ paddingBottom: 3, borderBottom: "1px solid var(--ttd-parchment-border)", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-compact)", fontWeight: 700, letterSpacing: "0.05em" }}>
          {trMarket(lang, "SELECTED", "ĐANG CHỌN", "当前选中")}
        </div>
        {activeItem === null ? (
          <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {trMarket(lang, "Select an item to sell.", "Chọn vật phẩm để bán.", "请选择要出售的物品。")}
          </span>
        ) : (
          <>
            <div style={{ display: "flex", alignItems: "flex-start", gap: 8 }}>
              <span style={marketIconSocketStyle(44)}>
                <img src={resolveItemIcon(activeItem.template_id ?? activeItem.id, activeItem.kind, activeItem.element, activeItem.rarity)} alt="" width={38} height={38} style={{ objectFit: "contain" }} />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, lineHeight: 1.2 }}>{activeItem.name}</div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 2 }}>
                  {formatMarketItemKind(activeItem.kind, lang)} · G{activeItem.grade} · ×{formatNum(activeItem.qty, 0)}
                  {activeIsPhuBaoAny && typeof activeItem.charges === "number" && typeof activeItem.max_charges === "number"
                    ? ` · ${activeItem.charges}/${activeItem.max_charges}`
                    : ""}
                </div>
              </div>
            </div>
            {!activeIsPawnable && (
              !activeIsPhuBaoAny ? (
                <div style={{ display: "flex", alignItems: "center", gap: 4 }} data-testid="market-sell-qty-controls">
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{trMarket(lang, "Qty:", "SL:", "数量：")}</span>
                  <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setQty((q) => Math.max(1, q - 1))}>−</button>
                  <span style={{ minWidth: 22, textAlign: "center", fontSize: "var(--ttd-text-compact)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>{effectiveQty}</span>
                  <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setQty((q) => Math.min(maxQty, q + 1))}>+</button>
                  <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setQty(maxQty)}>
                    {trMarket(lang, "Max", "Tối đa", "全部")}
                  </button>
                </div>
              ) : null
            )}
            {activeIsPhuBaoAny ? (
              <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: activePhuBaoSpent ? "var(--ttd-delta-neg)" : "var(--ttd-delta-pos)", fontVariantNumeric: "tabular-nums" }} data-testid="market-collector-quote">
                {activePhuBaoSpent
                  ? trMarket(lang, "Private Collector · Spent (0 LT)", "Nhà sưu tầm · Đã cạn (0 LT)", "符宝藏家 · 已耗尽 (0 灵石)")
                  : `${trMarket(lang, "Collector appraisal (0.60×)", "Thẩm định thu mua (0.60×)", "藏家估价 (0.60×)")}: ${formatLt(activePhuBaoQuote)}`}
              </div>
            ) : activeIsPawnable ? (
              <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-delta-pos)", fontVariantNumeric: "tabular-nums" }} data-testid="market-pawn-quote">
                {trMarket(lang, "Pavilion pawn quote (0.55×)", "Định giá cầm đồ Bảo Các (0.55×)", "宝阁典当估价 (0.55×)")}: {formatLt(pawnQuote)}
              </div>
            ) : (
              <>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                  {trMarket(lang, "Unit quote", "Đơn giá", "收购单价")} ({Math.round(sellMult * 100)}%): {formatLt(unitValue)}
                </div>
                <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-delta-pos)", fontVariantNumeric: "tabular-nums" }}>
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
            {activeLocked && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }} data-testid="market-sell-lock-note">
                {trMarket(lang, "Bound, equipped, reserved, natal, or consigned items cannot be sold.", "Vật phẩm khóa/đang trang bị/đang ký gửi không thể bán.", "绑定、已装备、预留、本命或寄售物品不可出售。")}
              </div>
            )}
            {activeIsPhuBaoAny && onSellCollector !== undefined ? (
              <button
                type="button"
                className="ttd-btn ttd-btn-commit"
                disabled={busy || activeLocked || activePhuBaoSpent || !activeIsPhuBao}
                title={
                  activePhuBaoSpent
                    ? trMarket(lang, "Spent Phù Bảo has no collector value.", "Phù Bảo đã cạn linh lực không còn giá trị thu mua.", "已耗尽灵力的符宝无法出售给藏家。")
                    : undefined
                }
                data-testid="btn-market-sell-collector-selected"
                onClick={() => onSellCollector(activeItem.id, activePhuBaoQuote, activeItem.name)}
                style={{ flex: "none", width: "100%", fontWeight: 700 }}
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
                className="ttd-btn ttd-btn-commit"
                disabled={busy || activeLocked}
                data-testid="btn-market-pawn-selected"
                onClick={() => onPawn(activeItem.id, activeItem.name)}
                style={{ flex: "none", width: "100%", fontWeight: 700 }}
              >
                {trMarket(lang, `Pawn at Pavilion (${formatLt(pawnQuote)})`, `Cầm tại Bảo Các (${formatLt(pawnQuote)})`, `宝阁典当 (${formatLt(pawnQuote)})`)}
              </button>
            ) : (
              <button
                type="button"
                className="ttd-btn ttd-btn-commit"
                disabled={busy || activeLocked}
                data-testid="btn-market-sell-selected"
                onClick={() => onSell(activeItem.id, effectiveQty, activeItem.name)}
                style={{ flex: "none", width: "100%", fontWeight: 700 }}
              >
                {trMarket(lang, `Sell (${effectiveQty})`, `Bán (${effectiveQty})`, `出售 (${effectiveQty})`)}
              </button>
            )}
          </>
        )}
      </aside>
    </div>

    {collectorItems.length > 0 && onSellCollector !== undefined && (
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="market-sell-collector-section">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-compact)", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trMarket(
            lang,
            `PHÙ BẢO PRIVATE COLLECTOR · 0.60× (${collectorItems.length})`,
            `THU MUA PHÙ BẢO · 0.60× (${collectorItems.length})`,
            `符宝藏家 · 0.60× (${collectorItems.length})`,
          )}
        </strong>
        <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 130, overflowY: "auto" }}>
          {collectorItems.map((it) => {
            const spent = isPhuBaoSpent(it);
            const quote = computePhuBaoCollectorQuote(it);
            return (
              <div
                key={`pb-${it.id}`}
                style={{ display: "flex", alignItems: "center", gap: 7, padding: "5px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: "var(--ttd-text-compact)" }}
              >
                <span style={marketIconSocketStyle(28)}>
                  <img src={resolveItemIcon(it.template_id ?? it.id, "talisman_phu_bao", it.element, it.rarity)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {formatMarketItemKind(it.kind, lang)} · {spent ? trMarket(lang, "Spent", "Đã cạn", "已耗尽") : "0.60×"}
                  </div>
                </div>
                <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>{formatLt(quote)}</span>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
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
    </div>
  );
}
