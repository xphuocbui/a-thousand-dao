/**
 * Restored v1 `shadow_desk` (Chợ Đen / Hắc Thị) tab mirroring `market_window.gd`
 * `_build_shadow_desk_tab`:
 * - Illicit shadow lots (`auction_extra_op` `op: "buy_shadow_lot"`)
 * - Fencing player gear (`auction_extra_op` `op: "fence_shadow_item"`)
 * - Phù Bảo private collector desk (`auction_extra_op` `op: "sell_phu_bao_collector"`)
 *
 * Uses real painted item icons (`resolveItemIcon`) and colourblind element icons.
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { ItemCardDto, MarketShowcaseLotDto } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  formatLt,
  humanizeSlug,
  isDocumentColorblind,
  resolveElementIcon,
  resolveItemIcon,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { marketIconSocketStyle } from "./market_helpers.js";

export interface MarketShadowDeskTabProps {
  readonly marketId: string;
  readonly showcaseLots: readonly MarketShowcaseLotDto[];
  readonly inventoryItems: readonly ItemCardDto[];
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

const SHADOW_MARKUP = 1.35;
const SHADOW_FENCE_RATE = 0.72;
const SHADOW_SCANDAL_PCT = 15;

/** Warm-parchment Shadow Desk (Chợ Đen) tab with buy/fence/collector commands. */
export function MarketShadowDeskTab({
  marketId,
  showcaseLots,
  inventoryItems,
  busy,
  lang,
  onRunAction,
}: MarketShadowDeskTabProps) {
  const darkIcon = resolveElementIcon("am", isDocumentColorblind());

  const shadowLots = showcaseLots.map((lot) => ({
    lotId: `shadow:${lot.item_id}`,
    itemId: lot.item_id,
    name: lot.name,
    kind: lot.kind,
    grade: lot.grade,
    shadowPrice: Math.round(lot.price_lt * SHADOW_MARKUP),
  }));

  const collectorItems = inventoryItems.filter((it) => {
    const hay = `${it.kind} ${it.name} ${it.template_id ?? ""}`.toLowerCase();
    return hay.includes("phu_bao") || hay.includes("phù bảo") || hay.includes("talisman") || hay.includes("phù");
  });

  const pillStyle = (tone: "neutral" | "warn" | "danger") => ({
    display: "inline-flex",
    alignItems: "center",
    gap: 4,
    padding: "2px 7px",
    borderRadius: 3,
    fontSize: 10.5,
    fontWeight: 700,
    border: `1px solid ${
      tone === "danger"
        ? "var(--ttd-delta-neg)"
        : tone === "warn"
          ? "var(--ttd-amber-paper)"
          : "var(--ttd-sepia-line)"
    }`,
    backgroundColor:
      tone === "danger"
        ? "var(--ttd-crimson-lacquer)"
        : tone === "warn"
          ? "var(--ttd-parchment-card)"
          : "var(--ttd-tab-active-bg)",
    color: tone === "warn" ? "var(--ttd-ink-dark)" : "var(--ttd-gold-tab)",
  });

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 7, position: "relative" }}
      data-testid="market-shadow-desk-tab"
    >
      {/* Shadow Desk Header & Telemetry */}
      <section style={{ ...PANEL_CARD_STYLE, position: "relative", overflow: "hidden", gap: 6 }}>
        <img
          src={WATERMARK_BAGUA_URL}
          alt=""
          aria-hidden="true"
          style={{
            position: "absolute",
            top: -16,
            right: -16,
            width: 96,
            height: 96,
            objectFit: "contain",
            opacity: 0.06,
            pointerEvents: "none",
          }}
        />
        <div
          style={{
            display: "flex",
            alignItems: "center",
            gap: 6,
            paddingBottom: 3,
            borderBottom: "1px solid var(--ttd-sepia-line)",
            fontFamily: "var(--ttd-font-heading)",
            fontSize: 13.5,
            fontWeight: 700,
          }}
        >
          <img src={darkIcon} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "HẮC THỊ · SHADOW DESK", "ÁM QUẦY · CHỢ ĐEN")}
        </div>
        <div style={{ fontSize: 11, color: "var(--ttd-ink-muted)", lineHeight: 1.4 }}>
          {uiText(
            lang,
            "Off-ledger lots, no-questions fencing, and private Phù Bảo appraisals. Black-market location required to execute illicit deals.",
            "Hàng ngoài sổ sách, tẩy đồ không hỏi xuất xứ, và thu mua Phù Bảo kín. Cần đứng tại địa điểm Hắc Thị để giao dịch.",
          )}
        </div>
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          <span style={pillStyle("neutral")} data-testid="shadow-markup-pill">
            {uiText(lang, `Markup ×${SHADOW_MARKUP.toFixed(2)}`, `Giá chợ đen ×${SHADOW_MARKUP.toFixed(2)}`)}
          </span>
          <span style={pillStyle("neutral")} data-testid="shadow-fence-pill">
            {uiText(lang, `Fence ×${SHADOW_FENCE_RATE.toFixed(2)}`, `Tẩy đồ ×${SHADOW_FENCE_RATE.toFixed(2)}`)}
          </span>
          <span style={pillStyle("danger")} data-testid="shadow-scandal-pill">
            {uiText(lang, `Scandal Risk ${SHADOW_SCANDAL_PCT}%`, `Nguy cơ tai tiếng ${SHADOW_SCANDAL_PCT}%`)}
          </span>
          <span style={pillStyle("warn")}>
            {uiText(lang, "Thiên Xu Watch", "Giám sát Thiên Xu")}
          </span>
        </div>
      </section>

      {/* Illicit Showcase Lots */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="shadow-lots-section">
        <div
          style={{
            display: "flex",
            justifyContent: "space-between",
            alignItems: "center",
            borderBottom: "1px solid var(--ttd-sepia-line)",
            paddingBottom: 3,
          }}
        >
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 12.5, display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src={darkIcon} alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
            {uiText(lang, `ILLICIT SHADOW LOTS (${shadowLots.length})`, `BẢO VẬT CHỢ ĐEN (${shadowLots.length})`)}
          </strong>
        </div>
        {shadowLots.length === 0 ? (
          <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)", padding: "6px 4px" }}>
            {uiText(lang, "No illicit lots on offer at this shadow desk this season.", "Mùa này Ám Quầy chưa bày bán bảo vật cấm nào.")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 150, overflowY: "auto" }}>
            {shadowLots.map((lot) => (
              <div
                key={lot.lotId}
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 7,
                  padding: "5px 6px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-parchment-recess)",
                  fontSize: 11.5,
                }}
              >
                <span style={marketIconSocketStyle(30)}>
                  <img
                    src={resolveItemIcon(lot.itemId, lot.kind, null, lot.grade)}
                    alt=""
                    width={25}
                    height={25}
                    style={{ objectFit: "contain" }}
                  />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {lot.name}
                  </div>
                  <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
                    {humanizeSlug(lot.kind)} · G{lot.grade} · {uiText(lang, `Scandal ${SHADOW_SCANDAL_PCT}%`, `Tai tiếng ${SHADOW_SCANDAL_PCT}%`)}
                  </div>
                </div>
                <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                  {formatLt(lot.shadowPrice)}
                </span>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy}
                  data-testid={`btn-buy-shadow-${lot.itemId}`}
                  onClick={() =>
                    void onRunAction(() =>
                      dispatchWindowCommand({
                        kind: "auction_extra_op",
                        op: "buy_shadow_lot",
                        auction_id: marketId,
                        lot_id: lot.lotId,
                        bid_lt: lot.shadowPrice,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Buy Lot", "Mua ngầm")}
                </button>
              </div>
            ))}
          </div>
        )}
      </section>

      {/* Fence Gear */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="shadow-fence-section">
        <div
          style={{
            display: "flex",
            justifyContent: "space-between",
            alignItems: "center",
            borderBottom: "1px solid var(--ttd-sepia-line)",
            paddingBottom: 3,
          }}
        >
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 12.5, display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
            {uiText(lang, `FENCE GEAR (${inventoryItems.length})`, `TẨY ĐỒ CHỢ ĐEN (${inventoryItems.length})`)}
          </strong>
        </div>
        {inventoryItems.length === 0 ? (
          <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)", padding: "6px 4px" }}>
            {uiText(lang, "You carry no gear eligible to fence at this shadow desk.", "Bạn không mang theo vật phẩm nào để tẩy.")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 150, overflowY: "auto" }}>
            {inventoryItems.slice(0, 20).map((it) => {
              const payout = Math.max(1, Math.round(it.value_lt * SHADOW_FENCE_RATE));
              return (
                <div
                  key={it.id}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 7,
                    padding: "5px 6px",
                    borderRadius: 3,
                    border: "1px solid var(--ttd-parchment-border)",
                    backgroundColor: "var(--ttd-parchment-light)",
                    fontSize: 11.5,
                  }}
                >
                  <span style={marketIconSocketStyle(28)}>
                    <img
                      src={resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity)}
                      alt=""
                      width={24}
                      height={24}
                      style={{ objectFit: "contain" }}
                    />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {it.name}
                    </div>
                    <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
                      {humanizeSlug(it.kind)} · G{it.grade}
                    </div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                    {formatLt(payout)}
                  </span>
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
                    {uiText(lang, "Fence", "Tẩy đồ")}
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* Phù Bảo Collector Desk */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="shadow-collector-section">
        <div
          style={{
            display: "flex",
            justifyContent: "space-between",
            alignItems: "center",
            borderBottom: "1px solid var(--ttd-sepia-line)",
            paddingBottom: 3,
          }}
        >
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 12.5, display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/items/talisman_phu_bao.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, `PHÙ BẢO COLLECTOR (${collectorItems.length})`, `THU MUA PHÙ BẢO (${collectorItems.length})`)}
          </strong>
        </div>
        {collectorItems.length === 0 ? (
          <div style={{ fontSize: 11.5, fontStyle: "italic", color: "var(--ttd-ink-muted)", padding: "6px 4px" }}>
            {uiText(
              lang,
              "No Phù Bảo talismans in satchel. Collectors pay 0.60× appraised value privately.",
              "Chưa có Phù Bảo trong túi. Nhà sưu tầm thu mua kín với giá 0.60×.",
            )}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 130, overflowY: "auto" }}>
            {collectorItems.map((it) => {
              const quote = Math.max(1, Math.round(it.value_lt * 0.6));
              return (
                <div
                  key={`col-${it.id}`}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 7,
                    padding: "5px 6px",
                    borderRadius: 3,
                    border: "1px solid var(--ttd-parchment-border)",
                    backgroundColor: "var(--ttd-parchment-recess)",
                    fontSize: 11.5,
                  }}
                >
                  <span style={marketIconSocketStyle(28)}>
                    <img
                      src={resolveItemIcon(it.template_id ?? it.id, "talisman_phu_bao", it.element, it.rarity)}
                      alt=""
                      width={24}
                      height={24}
                      style={{ objectFit: "contain" }}
                    />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {it.name}
                    </div>
                    <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
                      {humanizeSlug(it.kind)} · 0.60×
                    </div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                    {formatLt(quote)}
                  </span>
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
                    {uiText(lang, "Sell", "Bán kín")}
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
