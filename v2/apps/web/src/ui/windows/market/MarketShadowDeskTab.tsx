/**
 * Restored v1 `shadow_desk` (Chợ Đen / Hắc Thị) tab strictly gated to black-market
 * locations (`place_kind === "black_market"`).
 *
 * Eliminates fabricated ×1.35 showcase lots (C05 P1-13) and matches `economy.json`
 * `default_fence_buyback_mult` (`0.72×`, S19-P1-3).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  formatLt,
  isDocumentColorblind,
  resolveElementIcon,
  resolveItemIcon,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  PHU_BAO_COLLECTOR_RATE,
  computeMarketFloorQuote,
  computePhuBaoCollectorQuote,
  formatMarketItemKind,
  isEligibleFenceItem,
  isItemMarketLocked,
  isPhuBaoItem,
  isPhuBaoSpent,
  marketIconSocketStyle,
  trMarket,
  type ExtendedMarketItemDto,
} from "./market_helpers.js";

export interface ShadowLotLike {
  readonly lot_id: string;
  readonly name: string;
  readonly kind: string;
  readonly price_lt: number;
  readonly grade?: number;
  readonly heat_risk?: number;
}

export interface MarketShadowDeskTabProps {
  readonly marketId: string;
  readonly isBlackMarket: boolean;
  readonly isAtMarketHere: boolean;
  readonly playerBalanceLt: number;
  readonly fenceRate: number;
  readonly shadowLots?: readonly ShadowLotLike[];
  readonly inventoryItems: readonly ExtendedMarketItemDto[];
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
}

const SHADOW_COLLECTOR_RATE = PHU_BAO_COLLECTOR_RATE;

/** Warm-parchment Shadow Desk tab gated to real black-market locations and colocation. */
export function MarketShadowDeskTab({
  marketId,
  isBlackMarket,
  isAtMarketHere,
  playerBalanceLt,
  fenceRate,
  shadowLots,
  inventoryItems,
  busy,
  lang,
  onRunAction,
}: MarketShadowDeskTabProps) {
  const darkIcon = resolveElementIcon("am", isDocumentColorblind());

  if (!isBlackMarket) {
    return (
      <section
        style={{ ...PANEL_CARD_STYLE, padding: "14px 12px", gap: 6 }}
        data-testid="market-shadow-desk-closed"
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700 }}>
          <img src={darkIcon} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {trMarket(lang, "Shadow Desk Unavailable", "Chợ Đen chưa mở tại đây", "此处未设黑市暗柜")}
        </div>
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", lineHeight: 1.45 }}>
          {trMarket(
            lang,
            "No black-market shadow desk operates at your current location. Travel to a black market to fence items or meet private collectors.",
            "Địa điểm hiện tại không có Ám Quầy Hắc Thị. Hãy di chuyển đến một Hắc Thị để tẩy đồ hoặc gặp nhà sưu tầm.",
            "当前所在之地并无黑市暗柜。请前往黑市地点进行销赃或私下交易。",
          )}
        </div>
      </section>
    );
  }

  const disabledAll = busy || !isAtMarketHere;
  const eligibleFenceItems = inventoryItems.filter(isEligibleFenceItem);
  const collectorItems = inventoryItems.filter((it) => !isItemMarketLocked(it) && isPhuBaoItem(it));

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }} data-testid="market-shadow-desk-tab">
      {!isAtMarketHere && (
        <div style={{ fontSize: "var(--ttd-text-xs)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }} data-testid="shadow-remote-readonly">
          {trMarket(
            lang,
            "Travel to this black market to fence items or buy contraband lots.",
            "Hãy tới Hắc Thị này để tẩy đồ hoặc mua ám lô.",
            "请前往此黑市后再进行销赃或购买暗拍。",
          )}
        </div>
      )}
      {/* Header */}
      <section style={{ ...PANEL_CARD_STYLE, position: "relative", overflow: "hidden", gap: 5 }}>
        <img
          src={WATERMARK_BAGUA_URL}
          alt=""
          aria-hidden="true"
          style={{ position: "absolute", top: -16, right: -16, width: 92, height: 92, objectFit: "contain", opacity: 0.06, pointerEvents: "none" }}
        />
        <div style={{ display: "flex", alignItems: "center", gap: 6, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700 }}>
          <img src={darkIcon} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {trMarket(lang, "Shadow Desk · Black Market", "Ám Quầy · Hắc Thị", "暗柜 · 黑市")}
        </div>
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          <span style={{ padding: "2px 7px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
            {trMarket(lang, `Fence ×${fenceRate.toFixed(2)}`, `Tẩy đồ ×${fenceRate.toFixed(2)}`, `销赃 ×${fenceRate.toFixed(2)}`)}
          </span>
          <span style={{ padding: "2px 7px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
            {trMarket(lang, `Collector ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`, `Thu mua ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`, `藏家 ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`)}
          </span>
        </div>
      </section>

      {/* Live shadow lots when provided, honest empty state otherwise */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 4 }} data-testid="shadow-lots-section">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-compact)" }}>
          {trMarket(lang, "ILLICIT SHADOW LOTS", "BẢO VẬT CHỢ ĐEN", "黑市暗拍货品")} ({shadowLots?.length ?? 0})
        </strong>
        {shadowLots !== undefined && shadowLots.length > 0 ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {shadowLots.map((lot) => {
              const canAffordLot = playerBalanceLt >= lot.price_lt;
              const heatPct = typeof lot.heat_risk === "number" && lot.heat_risk > 0 ? Math.floor(lot.heat_risk * 100 + 0.5) : 0;
              return (
                <div
                  key={lot.lot_id}
                  style={{ display: "flex", alignItems: "center", gap: 7, padding: "5px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-compact)" }}
                >
                  <span style={marketIconSocketStyle(28)}>
                    <img src={resolveItemIcon(lot.lot_id, lot.kind)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{lot.name}</div>
                    <div style={{ display: "flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      <span>{formatMarketItemKind(lot.kind, lang)}</span>
                      {heatPct > 0 && (
                        <span
                          data-testid={`shadow-lot-heat-${lot.lot_id}`}
                          style={{
                            padding: "0 4px",
                            borderRadius: 2,
                            border: "1px solid var(--ttd-delta-neg)",
                            color: "var(--ttd-delta-neg)",
                            fontWeight: 700,
                          }}
                        >
                          {trMarket(lang, `Scandal ${heatPct}%`, `Tai tiếng ${heatPct}%`, `风波风险 ${heatPct}%`)}
                        </span>
                      )}
                    </div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>{formatLt(lot.price_lt)}</span>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={disabledAll || !canAffordLot}
                    title={
                      !canAffordLot
                        ? trMarket(
                            lang,
                            `Need ${formatLt(Math.ceil(lot.price_lt - playerBalanceLt))} more`,
                            `Cần thêm ${formatLt(Math.ceil(lot.price_lt - playerBalanceLt))}`,
                            `还需 ${formatLt(Math.ceil(lot.price_lt - playerBalanceLt))}`,
                          )
                        : undefined
                    }
                    data-testid={`btn-buy-shadow-lot-${lot.lot_id}`}
                    onClick={() =>
                      void onRunAction(() =>
                        dispatchWindowCommand({
                          kind: "auction_extra_op",
                          op: "buy_shadow_lot",
                          auction_id: marketId,
                          lot_id: lot.lot_id,
                          bid_lt: lot.price_lt,
                        }),
                      )
                    }
                  >
                    {trMarket(lang, "Buy", "Mua", "购买")}
                  </button>
                </div>
              );
            })}
          </div>
        ) : (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trMarket(
              lang,
              "No verified black-market lots are listed at this desk right now.",
              "Hiện chưa có bảo vật Hắc Thị nào được niêm yết tại quầy này.",
              "此暗柜目前暂无在售黑市拍品。",
            )}
          </div>
        )}
      </section>

      {/* Fence Gear */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="shadow-fence-section">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-compact)", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trMarket(lang, `FENCE GEAR (${eligibleFenceItems.length})`, `TẨY ĐỒ (${eligibleFenceItems.length})`, `销赃装备 (${eligibleFenceItems.length})`)}
        </strong>
        {eligibleFenceItems.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trMarket(lang, "No unbound, unlocked items eligible to fence.", "Không có vật phẩm tự do nào để tẩy.", "暂无可销赃的非绑定物品。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 160, overflowY: "auto" }}>
            {eligibleFenceItems.map((it) => {
              const payout = computeMarketFloorQuote(it.value_lt, fenceRate);
              return (
                <div
                  key={it.id}
                  style={{ display: "flex", alignItems: "center", gap: 7, padding: "5px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-compact)" }}
                >
                  <span style={marketIconSocketStyle(28)}>
                    <img src={resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{formatMarketItemKind(it.kind, lang)} · G{it.grade}</div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>{formatLt(payout)}</span>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={disabledAll}
                    data-testid={`btn-fence-item-${it.id}`}
                    onClick={() =>
                      void onRunAction(() =>
                        dispatchWindowCommand({
                          kind: "auction_extra_op",
                          op: "fence_shadow_item",
                          auction_id: marketId,
                          lot_id: it.id,
                          bid_lt: payout,
                        }),
                      )
                    }
                  >
                    {trMarket(lang, "Fence", "Tẩy đồ", "销赃")}
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* Phù Bảo Collector Desk */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="shadow-collector-section">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-compact)", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trMarket(lang, `PHÙ BẢO COLLECTOR (${collectorItems.length})`, `THU MUA PHÙ BẢO (${collectorItems.length})`, `符宝藏家 (${collectorItems.length})`)}
        </strong>
        {collectorItems.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trMarket(lang, "No Phù Bảo talismans in satchel.", "Chưa có Phù Bảo trong túi.", "行囊中暂无符宝。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 130, overflowY: "auto" }}>
            {collectorItems.map((it) => {
              const spent = isPhuBaoSpent(it);
              const quote = computePhuBaoCollectorQuote(it);
              return (
                <div
                  key={`col-${it.id}`}
                  style={{ display: "flex", alignItems: "center", gap: 7, padding: "5px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: "var(--ttd-text-compact)" }}
                >
                  <span style={marketIconSocketStyle(28)}>
                    <img src={resolveItemIcon(it.template_id ?? it.id, "talisman_phu_bao", it.element, it.rarity)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {formatMarketItemKind(it.kind, lang)} · {spent ? trMarket(lang, "Spent", "Đã cạn", "已耗尽") : "0.60×"}
                      {typeof it.charges === "number" && typeof it.max_charges === "number" ? ` · ${it.charges}/${it.max_charges}` : ""}
                    </div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>{formatLt(quote)}</span>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={disabledAll || spent}
                    title={
                      spent
                        ? trMarket(lang, "Spent Phù Bảo has no collector value.", "Phù Bảo đã cạn linh lực không còn giá trị thu mua.", "已耗尽灵力的符宝无法出售给藏家。")
                        : undefined
                    }
                    data-testid={`btn-sell-collector-${it.id}`}
                    onClick={() =>
                      void onRunAction(() =>
                        dispatchWindowCommand({
                          kind: "auction_extra_op",
                          op: "sell_phu_bao_collector",
                          auction_id: marketId,
                          lot_id: it.id,
                          bid_lt: quote,
                        }),
                      )
                    }
                  >
                    {trMarket(lang, "Sell", "Bán kín", "出售")}
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
