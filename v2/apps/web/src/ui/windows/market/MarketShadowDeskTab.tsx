/**
 * Restored v1 `shadow_desk` (Chợ Đen / Hắc Thị) tab strictly gated to black-market
 * locations (`place_kind === "black_market"`).
 *
 * Eliminates fabricated ×1.35 showcase lots (C05 P1-13) and matches the Rust
 * backend fallback fence ratio (`0.55×`, `world_misc.rs:162`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { ItemCardDto } from "@ttd/bridge-types";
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
import { formatMarketItemKind, marketIconSocketStyle, trMarket } from "./market_helpers.js";

export interface MarketShadowDeskTabProps {
  readonly marketId: string;
  readonly isBlackMarket: boolean;
  readonly inventoryItems: readonly ItemCardDto[];
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

const SHADOW_FENCE_RATE = 0.55;
const SHADOW_COLLECTOR_RATE = 0.6;

/** Warm-parchment Shadow Desk tab gated to real black-market locations. */
export function MarketShadowDeskTab({
  marketId,
  isBlackMarket,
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
        <div style={{ display: "flex", alignItems: "center", gap: 6, fontFamily: "var(--ttd-font-heading)", fontSize: 13.5, fontWeight: 700 }}>
          <img src={darkIcon} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {trMarket(lang, "Shadow Desk Unavailable", "Chợ Đen chưa mở tại đây", "此处未设黑市暗柜")}
        </div>
        <div style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", lineHeight: 1.45 }}>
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

  const collectorItems = inventoryItems.filter((it) => {
    const hay = `${it.kind} ${it.name} ${it.template_id ?? ""}`.toLowerCase();
    return hay.includes("phu_bao") || hay.includes("phù bảo") || hay.includes("talisman") || hay.includes("phù");
  });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }} data-testid="market-shadow-desk-tab">
      {/* Header */}
      <section style={{ ...PANEL_CARD_STYLE, position: "relative", overflow: "hidden", gap: 5 }}>
        <img
          src={WATERMARK_BAGUA_URL}
          alt=""
          aria-hidden="true"
          style={{ position: "absolute", top: -16, right: -16, width: 92, height: 92, objectFit: "contain", opacity: 0.06, pointerEvents: "none" }}
        />
        <div style={{ display: "flex", alignItems: "center", gap: 6, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3, fontFamily: "var(--ttd-font-heading)", fontSize: 13.5, fontWeight: 700 }}>
          <img src={darkIcon} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {trMarket(lang, "Shadow Desk · Black Market", "Ám Quầy · Hắc Thị", "暗柜 · 黑市")}
        </div>
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          <span style={{ padding: "2px 7px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-gold-tab)", fontSize: 10.5, fontWeight: 700 }}>
            {trMarket(lang, `Fence ×${SHADOW_FENCE_RATE.toFixed(2)}`, `Tẩy đồ ×${SHADOW_FENCE_RATE.toFixed(2)}`, `销赃 ×${SHADOW_FENCE_RATE.toFixed(2)}`)}
          </span>
          <span style={{ padding: "2px 7px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)", fontSize: 10.5, fontWeight: 700 }}>
            {trMarket(lang, `Collector ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`, `Thu mua ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`, `藏家 ×${SHADOW_COLLECTOR_RATE.toFixed(2)}`)}
          </span>
        </div>
      </section>

      {/* No fabricated showcase stock — honest empty state until live shadow_lots view field exists */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 4 }} data-testid="shadow-lots-section">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 12.5 }}>
          {trMarket(lang, "ILLICIT SHADOW LOTS", "BẢO VẬT CHỢ ĐEN", "黑市暗拍货品")}
        </strong>
        <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
          {trMarket(
            lang,
            "No verified black-market lots are listed at this desk right now.",
            "Hiện chưa có bảo vật Hắc Thị nào được niêm yết tại quầy này.",
            "此暗柜目前暂无在售黑市拍品。",
          )}
        </div>
      </section>

      {/* Fence Gear */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="shadow-fence-section">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 12.5, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trMarket(lang, `FENCE GEAR (${inventoryItems.length})`, `TẨY ĐỒ (${inventoryItems.length})`, `销赃装备 (${inventoryItems.length})`)}
        </strong>
        {inventoryItems.length === 0 ? (
          <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trMarket(lang, "No items eligible to fence.", "Không có vật phẩm nào để tẩy.", "暂无可销赃物品。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 160, overflowY: "auto" }}>
            {inventoryItems.slice(0, 20).map((it) => {
              const payout = Math.max(1, Math.round(it.value_lt * SHADOW_FENCE_RATE));
              return (
                <div
                  key={it.id}
                  style={{ display: "flex", alignItems: "center", gap: 7, padding: "5px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)", fontSize: 11.5 }}
                >
                  <span style={marketIconSocketStyle(28)}>
                    <img src={resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                    <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{formatMarketItemKind(it.kind, lang)} · G{it.grade}</div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>{formatLt(payout)}</span>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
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
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 12.5, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trMarket(lang, `PHÙ BẢO COLLECTOR (${collectorItems.length})`, `THU MUA PHÙ BẢO (${collectorItems.length})`, `符宝藏家 (${collectorItems.length})`)}
        </strong>
        {collectorItems.length === 0 ? (
          <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trMarket(lang, "No Phù Bảo talismans in satchel.", "Chưa có Phù Bảo trong túi.", "行囊中暂无符宝。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 130, overflowY: "auto" }}>
            {collectorItems.map((it) => {
              const quote = Math.max(1, Math.round(it.value_lt * SHADOW_COLLECTOR_RATE));
              return (
                <div
                  key={`col-${it.id}`}
                  style={{ display: "flex", alignItems: "center", gap: 7, padding: "5px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: 11.5 }}
                >
                  <span style={marketIconSocketStyle(28)}>
                    <img src={resolveItemIcon(it.template_id ?? it.id, "talisman_phu_bao", it.element, it.rarity)} alt="" width={24} height={24} style={{ objectFit: "contain" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                    <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>{formatMarketItemKind(it.kind, lang)} · 0.60×</div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>{formatLt(quote)}</span>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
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
