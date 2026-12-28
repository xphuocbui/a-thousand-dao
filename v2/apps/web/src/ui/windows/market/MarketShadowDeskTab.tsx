/**
 * Restored v1 `shadow_desk` (Chợ Đen / Hắc Thị) 2-pane split tab strictly gated to
 * black-market locations (`place_kind === "black_market"`, `V12` `MKT-04`).
 *
 * Strictly uses floor-only quote math (`wave13_8c_market_shadow.test.ts`),
 * zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { FILIGREE_RULE_STYLE, PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { ItemCardView } from "../../components/ItemCardView.js";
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
  MARKET_LIST_ROW_STYLE,
  PHU_BAO_COLLECTOR_RATE,
  computeFencePayoutLt,
  computePhuBaoCollectorQuote,
  formatMarketItemKind,
  isEligibleFenceItem,
  isItemMarketLocked,
  isPhuBaoItem,
  isPhuBaoSpent,
  marketIconSocketStyle,
  marketRarityInkVar,
  trMarket,
  type ExtendedMarketItemDto,
} from "./market_helpers.js";
import { ListingSectionHeader } from "./MarketListPane.js";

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
  readonly isExactPlace?: boolean;
  readonly playerBalanceLt: number;
  readonly fenceRate: number;
  readonly shadowLots?: readonly ShadowLotLike[];
  readonly inventoryItems: readonly ExtendedMarketItemDto[];
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<boolean>;
}

const SHADOW_COLLECTOR_RATE = PHU_BAO_COLLECTOR_RATE;

/** 2-pane warm-parchment Shadow Desk tab gated to real black-market locations and colocation. */
export function MarketShadowDeskTab({
  marketId,
  isBlackMarket,
  isAtMarketHere,
  isExactPlace,
  playerBalanceLt,
  fenceRate,
  shadowLots,
  inventoryItems,
  busy,
  lang,
  onRunAction,
}: MarketShadowDeskTabProps) {
  const [selectedFenceId, setSelectedFenceId] = useState<string | null>(null);
  const darkIcon = resolveElementIcon("am", isDocumentColorblind());
  const atShadowDeskPlace = isExactPlace ?? isAtMarketHere;

  if (!isBlackMarket) {
    return (
      <section
        style={{ ...PANEL_CARD_STYLE, padding: "14px 12px", gap: 6 }}
        data-testid="market-shadow-desk-closed"
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700 }}>
          <img src={darkIcon} alt="" aria-hidden="true" width={18} height={18} style={{ objectFit: "contain" }} />
          {trMarket(lang, "Shadow Desk Unavailable", "Chợ Đen chưa mở tại đây", "此处未设黑市暗柜")}
        </div>
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", lineHeight: 1.45 }}>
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

  const disabledAll = busy || !atShadowDeskPlace;
  const eligibleFenceItems = inventoryItems.filter(isEligibleFenceItem);
  const collectorItems = inventoryItems.filter((it) => !isItemMarketLocked(it) && isPhuBaoItem(it));
  const selectedFenceItem =
    eligibleFenceItems.find((it) => it.id === selectedFenceId) ?? eligibleFenceItems[0] ?? null;

  return (
    <div
      className="ttd-v1-ground"
      style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 350px", gap: 8, padding: 6, borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", alignItems: "start" }}
      data-testid="market-shadow-desk-tab"
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
        {!atShadowDeskPlace && (
          <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }} data-testid="shadow-remote-readonly">
            {trMarket(
              lang,
              "Travel to this black market to fence items or buy contraband lots.",
              "Hãy tới Hắc Thị này để tẩy đồ hoặc mua ám lô.",
              "请前往此黑市后再进行销赃或购买暗拍。",
            )}
          </div>
        )}

        {/* Header + Dark Telemetry Pills */}
        <section className="ttd-v1-inset" style={{ position: "relative", overflow: "hidden", display: "flex", flexDirection: "column", padding: "8px 10px", gap: 6 }}>
          <img
            src={WATERMARK_BAGUA_URL}
            alt=""
            aria-hidden="true"
            style={{ position: "absolute", top: -16, right: -16, width: 92, height: 92, objectFit: "contain", opacity: 0.06, pointerEvents: "none" }}
          />
          <ListingSectionHeader
            icon={darkIcon}
            label={trMarket(lang, "SHADOW DESK · BLACK MARKET", "ÁM QUẦY · HẮC THỊ", "暗柜 · 黑市")}
            count={(shadowLots?.length ?? 0) + eligibleFenceItems.length}
          />
          <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
            <span style={{ padding: "3px 9px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-small)", fontWeight: 700 }}>
              {trMarket(lang, `Fence ×${fenceRate.toFixed(2)}`, `Tẩy đồ ×${fenceRate.toFixed(2)}`, `销赃 ×${fenceRate.toFixed(2)}`)}
            </span>
            <span style={{ padding: "3px 9px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-small)", fontWeight: 700 }}>
              {trMarket(lang, `Collector ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`, `Thu mua ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`, `藏家 ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`)}
            </span>
          </div>
        </section>

        {/* Live Shadow Lots */}
        <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "8px 10px", gap: 5 }} data-testid="shadow-lots-section">
          <ListingSectionHeader
            icon={darkIcon}
            label={trMarket(lang, "ILLICIT SHADOW LOTS", "BẢO VẬT CHỢ ĐEN", "黑市暗拍货品")}
            count={shadowLots?.length ?? 0}
          />
          {shadowLots !== undefined && shadowLots.length > 0 ? (
            <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
              {shadowLots.map((lot) => {
                const canAffordLot = playerBalanceLt >= lot.price_lt;
                const heatPct = typeof lot.heat_risk === "number" && lot.heat_risk > 0 ? Math.floor(lot.heat_risk * 100 + 0.5) : 0;
                const rarity = Math.max(0, Math.min(5, Math.trunc(lot.grade ?? 2)));
                return (
                  <div key={lot.lot_id} style={{ ...MARKET_LIST_ROW_STYLE, minHeight: 62, cursor: "default" }}>
                    <span style={marketIconSocketStyle(54, rarity, false)}>
                      <img
                        src={resolveItemIcon(/^(?:i\d+|lot_)/i.test(lot.lot_id.trim()) ? lot.name : lot.lot_id, lot.kind)}
                        alt=""
                        width={48}
                        height={48}
                        style={{ objectFit: "contain" }}
                      />
                    </span>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 700, fontSize: "var(--ttd-text-body)", color: marketRarityInkVar(rarity), overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        {lot.name}
                      </div>
                      <div style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                        <span>{formatMarketItemKind(lot.kind, lang)}</span>
                        {heatPct > 0 && (
                          <span
                            data-testid={`shadow-lot-heat-${lot.lot_id}`}
                            style={{
                              padding: "1px 6px",
                              borderRadius: 2,
                              border: "1px solid var(--ttd-delta-neg)",
                              backgroundColor: "var(--ttd-delta-bad-bg)",
                              color: "var(--ttd-delta-neg)",
                              fontSize: "var(--ttd-text-xs)",
                              fontWeight: 700,
                            }}
                          >
                            {trMarket(lang, `Scandal ${heatPct}%`, `Tai tiếng ${heatPct}%`, `风波风险 ${heatPct}%`)}
                          </span>
                        )}
                      </div>
                    </div>
                    <span style={{ fontWeight: 700, fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>{formatLt(lot.price_lt)}</span>
                    <button
                      type="button"
                      className={disabledAll || !canAffordLot ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-compact ttd-btn-commit"}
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
            <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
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
        <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "8px 10px", gap: 5 }} data-testid="shadow-fence-section">
          <ListingSectionHeader
            icon="/assets/icons/ui/badge_combat_jian.png"
            label={trMarket(lang, "FENCE GEAR", "TẨY ĐỒ", "销赃装备")}
            count={eligibleFenceItems.length}
          />
          {eligibleFenceItems.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
              {trMarket(lang, "No unbound, unlocked items eligible to fence.", "Không có vật phẩm tự do nào để tẩy.", "暂无可销赃的非绑定物品。")}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 5, maxHeight: 200, overflowY: "auto" }}>
              {eligibleFenceItems.map((it) => {
                const payout = computeFencePayoutLt(it, fenceRate);
                const selected = selectedFenceItem?.id === it.id;
                return (
                  <div
                    key={it.id}
                    onClick={() => setSelectedFenceId(it.id)}
                    style={{
                      ...MARKET_LIST_ROW_STYLE,
                      minHeight: 60,
                      border: selected ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
                    }}
                  >
                    <span style={marketIconSocketStyle(48, it.rarity, false)}>
                      <img src={resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity)} alt="" width={42} height={42} style={{ objectFit: "contain" }} />
                    </span>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 700, fontSize: "var(--ttd-text-body)", color: marketRarityInkVar(it.rarity), overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        {it.name}
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{formatMarketItemKind(it.kind, lang)} · T{it.grade}</div>
                    </div>
                    <span style={{ fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>{formatLt(payout)}</span>
                    <button
                      type="button"
                      className="ttd-wood-btn"
                      disabled={disabledAll}
                      data-testid={`btn-fence-item-${it.id}`}
                      onClick={(ev) => {
                        ev.stopPropagation();
                        void onRunAction(() =>
                          dispatchWindowCommand({
                            kind: "auction_extra_op",
                            op: "fence_shadow_item",
                            auction_id: marketId,
                            lot_id: it.id,
                            bid_lt: payout,
                          }),
                        );
                      }}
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
        <section className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "8px 10px", gap: 5 }} data-testid="shadow-collector-section">
          <ListingSectionHeader
            icon="/assets/icons/items/talisman_phu_bao.png"
            label={trMarket(lang, "PHÙ BẢO COLLECTOR", "THU MUA PHÙ BẢO", "符宝藏家")}
            count={collectorItems.length}
          />
          {collectorItems.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-small)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
              {trMarket(lang, "No Phù Bảo talismans in satchel.", "Chưa có Phù Bảo trong túi.", "行囊中暂无符宝。")}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 150, overflowY: "auto" }}>
              {collectorItems.map((it) => {
                const spent = isPhuBaoSpent(it);
                const quote = computePhuBaoCollectorQuote(it);
                return (
                  <div key={`col-${it.id}`} style={{ ...MARKET_LIST_ROW_STYLE, minHeight: 56, cursor: "default" }}>
                    <span style={marketIconSocketStyle(44, it.rarity, false)}>
                      <img src={resolveItemIcon(it.template_id ?? it.id, "talisman_phu_bao", it.element, it.rarity)} alt="" width={38} height={38} style={{ objectFit: "contain" }} />
                    </span>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                        {formatMarketItemKind(it.kind, lang)} · {spent ? trMarket(lang, "Spent", "Đã cạn", "已耗尽") : "0.60×"}
                        {typeof it.charges === "number" && typeof it.max_charges === "number" ? ` · ${it.charges}/${it.max_charges}` : ""}
                      </div>
                    </div>
                    <span style={{ fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>{formatLt(quote)}</span>
                    <button
                      type="button"
                      className="ttd-wood-btn"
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

      {/* Right SELECTED Fence dossier pane */}
      <aside className="ttd-v1-inset" style={{ display: "flex", flexDirection: "column", padding: "10px 12px", gap: 8, borderColor: "var(--ttd-sepia-line)" }} data-testid="shadow-selected-pane">
        <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700, letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
            <img src={darkIcon} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            {trMarket(lang, "SELECTED", "ĐANG CHỌN", "当前选中")}
          </div>
          <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
        </div>
        {selectedFenceItem === null ? (
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {trMarket(lang, "Select an eligible item from Fence Gear to inspect its dossier and payout.", "Chọn vật phẩm tẩy đồ để xem hồ sơ và giá thu.", "选择可销赃物品查看详情与回报。")}
          </div>
        ) : (
          <>
            <div style={{ fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-delta-pos)", fontVariantNumeric: "tabular-nums" }}>
              {trMarket(lang, "Fence Payout:", "Giá tẩy đồ:", "销赃所得：")} {formatLt(computeFencePayoutLt(selectedFenceItem, fenceRate))}
            </div>
            <button
              type="button"
              className={disabledAll ? "ttd-btn ttd-parchment-disabled" : "ttd-btn ttd-btn-commit"}
              disabled={disabledAll}
              style={{ width: "100%", minHeight: 36, fontWeight: 700 }}
              onClick={() =>
                void onRunAction(() =>
                  dispatchWindowCommand({
                    kind: "auction_extra_op",
                    op: "fence_shadow_item",
                    auction_id: marketId,
                    lot_id: selectedFenceItem.id,
                    bid_lt: computeFencePayoutLt(selectedFenceItem, fenceRate),
                  }),
                )
              }
            >
              {trMarket(lang, "Fence Selected", "Tẩy vật phẩm này", "销赃选中物品")}
            </button>
            <ItemCardView item={selectedFenceItem as ItemCardDto} lang={lang} disableTooltip />
          </>
        )}
      </aside>
    </div>
  );
}
