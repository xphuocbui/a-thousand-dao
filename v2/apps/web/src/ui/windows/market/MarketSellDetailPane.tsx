/**
 * Right-hand `SELECTED` detail pane for the Market `Sell` tab, extracted from
 * `MarketSellTab.tsx` to keep every file strictly `<= 550` LOC.
 *
 * Strictly zero raw `#hex` literals and zero unwrapped disabled button tooltips.
 */

import type { ItemCardDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { formatLt, formatNum, resolveItemIcon, type UiLang } from "../../components/index.js";
import {
  formatMarketItemKind,
  formatMarketStones,
  marketIconSocketStyle,
  marketRarityInkVar,
  trMarket,
  type ExtendedMarketItemDto,
  type MarketStoneFormat,
} from "./market_helpers.js";
import { computeEquippedComparison } from "./market_parity_helpers.js";
import { MarketItemDossier } from "./MarketItemDossier.js";

export interface MarketSellDetailPaneProps {
  readonly activeItem: ExtendedMarketItemDto | null;
  readonly allItems: readonly ExtendedMarketItemDto[];
  readonly activeRawCutout: boolean;
  readonly activeLocked: boolean;
  readonly activeIsPhuBaoAny: boolean;
  readonly activeIsPhuBao: boolean;
  readonly activePhuBaoSpent: boolean;
  readonly activePhuBaoQuote: number;
  readonly activeIsPawnable: boolean;
  readonly pawnQuote: number;
  readonly sellMult: number;
  readonly unitValue: number;
  readonly estPayout: number;
  readonly activeProceeds: number;
  readonly removedWeight: number;
  readonly effectiveQty: number;
  readonly maxQty: number;
  readonly playerBalanceLt: number;
  readonly sellLiquidityBlocked?: boolean;
  readonly sellLiquiditySpendableLt?: number;
  readonly carryWeight: number;
  readonly cargoCap: number;
  readonly stoneFormat: MarketStoneFormat;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onChangeQty: (qty: number) => void;
  readonly onSell: (itemId: string, qty: number, itemLabel: string) => void;
  readonly onPawn?: (itemId: string, itemLabel: string) => void;
  readonly onSellCollector?: (itemId: string, quoteLt: number, itemLabel: string) => void;
}

/** Right SELECTED pane for Market Sell with qty steppers, quotes, After preview & `MarketItemDossier`. */
export function MarketSellDetailPane({
  activeItem,
  allItems,
  activeRawCutout,
  activeLocked,
  activeIsPhuBaoAny,
  activeIsPhuBao,
  activePhuBaoSpent,
  activePhuBaoQuote,
  activeIsPawnable,
  pawnQuote,
  sellMult,
  unitValue,
  estPayout,
  activeProceeds,
  removedWeight,
  effectiveQty,
  maxQty,
  playerBalanceLt,
  sellLiquidityBlocked = false,
  sellLiquiditySpendableLt = 0,
  carryWeight,
  cargoCap,
  stoneFormat,
  busy,
  lang,
  onChangeQty,
  onSell,
  onPawn,
  onSellCollector,
}: MarketSellDetailPaneProps) {
  return (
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

          {!activeIsPawnable && !activeIsPhuBaoAny && (
            <div style={{ display: "flex", alignItems: "center", gap: 5 }} data-testid="market-sell-qty-controls">
              <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>{trMarket(lang, "Qty:", "SL:", "数量：")}</span>
              <button type="button" className="ttd-wood-btn" style={{ minWidth: 36, minHeight: 34 }} onClick={() => onChangeQty(Math.max(1, effectiveQty - 1))}>−</button>
              <span style={{ minWidth: 26, textAlign: "center", fontSize: "var(--ttd-text-body)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>{effectiveQty}</span>
              <button type="button" className="ttd-wood-btn" style={{ minWidth: 36, minHeight: 34 }} onClick={() => onChangeQty(Math.min(maxQty, effectiveQty + 1))}>+</button>
              <button type="button" className="ttd-wood-btn" style={{ minHeight: 34 }} onClick={() => onChangeQty(maxQty)}>
                {trMarket(lang, "Max", "Tối đa", "全部")}
              </button>
            </div>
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
                  {trMarket(lang, "Multi-unit bulk sells follow Formula G falling price curve — final payout confirmed by server.", "Bán số lượng lớn áp dụng đường giá giảm Công thức G — tiền nhận do máy chủ xác nhận.", "大宗批量出售适用公式G递减曲线——最终所得以服务器为准。")}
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

          {!activeLocked && sellLiquidityBlocked && (
            <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-delta-warn)", fontVariantNumeric: "tabular-nums" }} data-testid="market-sell-pool-shortfall">
              {trMarket(
                lang,
                `Market pool low — spendable ${formatLt(sellLiquiditySpendableLt)} above reserve floor (need ${formatLt(activeProceeds)}).`,
                `Quỹ phường thị cạn — chỉ còn ${formatLt(sellLiquiditySpendableLt)} khả dụng trên quỹ dự trữ (cần ${formatLt(activeProceeds)}).`,
                `坊市公池可用流动性不足——储备线以上仅余 ${formatLt(sellLiquiditySpendableLt)}（需 ${formatLt(activeProceeds)}）。`,
              )}
            </div>
          )}

          {activeIsPhuBaoAny && onSellCollector !== undefined ? (
            <button
              type="button"
              className={busy || activeLocked || activePhuBaoSpent || !activeIsPhuBao || sellLiquidityBlocked ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
              disabled={busy || activeLocked || activePhuBaoSpent || !activeIsPhuBao || sellLiquidityBlocked}
              data-testid="btn-market-sell-collector-selected"
              onClick={() => onSellCollector(activeItem.id, activePhuBaoQuote, activeItem.name)}
              style={{ flex: "none", width: "100%", minHeight: 36, fontWeight: 700 }}
            >
              {activePhuBaoSpent
                ? trMarket(lang, "Private Collector · Spent (0 LT)", "Nhà sưu tầm · Đã cạn (0 LT)", "符宝藏家 · 已耗尽 (0 灵石)")
                : trMarket(lang, `Private Collector 0.60× (${formatLt(activePhuBaoQuote)})`, `Nhà sưu tầm 0.60× (${formatLt(activePhuBaoQuote)})`, `符宝藏家 0.60× (${formatLt(activePhuBaoQuote)})`)}
            </button>
          ) : activeIsPawnable && onPawn !== undefined ? (
            <button
              type="button"
              className={busy || activeLocked || sellLiquidityBlocked ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
              disabled={busy || activeLocked || sellLiquidityBlocked}
              data-testid="btn-market-pawn-selected"
              onClick={() => onPawn(activeItem.id, activeItem.name)}
              style={{ flex: "none", width: "100%", minHeight: 36, fontWeight: 700 }}
            >
              {trMarket(lang, `Pawn at Pavilion (${formatLt(pawnQuote)})`, `Cầm tại Bảo Các (${formatLt(pawnQuote)})`, `宝阁典当 (${formatLt(pawnQuote)})`)}
            </button>
          ) : (
            <button
              type="button"
              className={busy || activeLocked || sellLiquidityBlocked ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
              disabled={busy || activeLocked || sellLiquidityBlocked}
              data-testid="btn-market-sell-selected"
              onClick={() => onSell(activeItem.id, effectiveQty, activeItem.name)}
              style={{ flex: "none", width: "100%", minHeight: 36, fontWeight: 700 }}
            >
              {trMarket(lang, `Sell (${effectiveQty})`, `Bán (${effectiveQty})`, `出售 (${effectiveQty})`)}
            </button>
          )}

          <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.85 }} />
          <MarketItemDossier
            itemCard={activeItem as ItemCardDto}
            comparison={computeEquippedComparison(activeItem as ItemCardDto, allItems as readonly ItemCardDto[])}
            lang={lang}
          />
        </>
      )}
    </aside>
  );
}
