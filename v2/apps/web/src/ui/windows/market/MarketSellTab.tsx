/**
 * Market `Sell` tab with NFD diacritic-folded search, category/sort filtering,
 * right-hand selected detail pane, quantity controls, and exact Rust class-key payloads.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useMemo, useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import { formatLt, formatNum, resolveItemIcon, type UiLang } from "../../components/index.js";
import {
  MARKET_LIST_ROW_STYLE,
  formatMarketItemKind,
  marketIconSocketStyle,
  resolveMarketClassId,
  trMarket,
  type MarketCategoryFilter,
  type MarketSortMode,
} from "./market_helpers.js";

export interface MarketSellTabProps {
  readonly items: readonly ItemCardDto[];
  readonly foldedSearch: string;
  readonly catFilter: MarketCategoryFilter;
  readonly sortMode: MarketSortMode;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onSell: (classId: string, qty: number, itemLabel: string) => void;
}

/** 2-column Sell split view matching Market Buy's selected detail pane. */
export function MarketSellTab({
  items,
  foldedSearch,
  catFilter,
  sortMode,
  busy,
  lang,
  onSell,
}: MarketSellTabProps) {
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [qty, setQty] = useState(1);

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
        if (catFilter === "special" && !k.includes("special") && !k.includes("treasure") && !k.includes("talisman")) return false;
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

  const effectiveQty = Math.max(1, Math.min(maxQty, qty));
  const unitValue = activeItem !== null ? Math.max(1, activeItem.value_lt) : 0;
  const estPayout = Math.max(1, Math.floor(unitValue * effectiveQty));
  const activeClassId =
    activeItem !== null
      ? resolveMarketClassId(activeItem.template_id ?? activeItem.kind, activeItem.kind, activeItem.grade)
      : "";

  return (
    <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1.32fr) minmax(0, 0.94fr)", gap: 7, alignItems: "start" }} data-testid="market-sell-tab">
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 13 }}>
            {trMarket(lang, "YOUR INVENTORY TO SELL", "VẬT PHẨM CÓ THỂ BÁN", "可售行囊物品")}
          </strong>
          <span style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)" }}>{filtered.length}</span>
        </div>
        {filtered.length === 0 ? (
          <div style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: "8px 4px" }}>
            {trMarket(lang, "No tradeable items match this filter.", "Không có vật phẩm phù hợp để bán.", "暂无匹配的可售物品。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 330, overflowY: "auto" }}>
            {filtered.map((it) => {
              const selected = activeItem?.id === it.id;
              return (
                <button
                  key={it.id}
                  type="button"
                  onClick={() => setSelectedId(it.id)}
                  data-testid={`market-sell-row-${it.id}`}
                  style={{
                    ...MARKET_LIST_ROW_STYLE,
                    border: selected ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                    backgroundColor: selected ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-light)",
                  }}
                >
                  <span style={marketIconSocketStyle(30)}>
                    <img src={resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity)} alt="" width={26} height={26} style={{ objectFit: "contain" }} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{it.name}</div>
                    <div style={{ fontSize: 10, color: "var(--ttd-ink-muted)" }}>
                      {formatMarketItemKind(it.kind, lang)} · ×{formatNum(it.qty, 0)}
                    </div>
                  </div>
                  <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                    {formatLt(it.value_lt)}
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
        <div style={{ paddingBottom: 3, borderBottom: "1px solid var(--ttd-parchment-border)", fontFamily: "var(--ttd-font-heading)", fontSize: 12, fontWeight: 700, letterSpacing: "0.05em" }}>
          {trMarket(lang, "SELECTED", "ĐANG CHỌN", "当前选中")}
        </div>
        {activeItem === null ? (
          <span style={{ fontSize: 11.5, color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {trMarket(lang, "Select an item to sell.", "Chọn vật phẩm để bán.", "请选择要出售的物品。")}
          </span>
        ) : (
          <>
            <div style={{ display: "flex", alignItems: "flex-start", gap: 8 }}>
              <span style={marketIconSocketStyle(44)}>
                <img src={resolveItemIcon(activeItem.template_id ?? activeItem.id, activeItem.kind, activeItem.element, activeItem.rarity)} alt="" width={38} height={38} style={{ objectFit: "contain" }} />
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: 13, fontWeight: 700, lineHeight: 1.2 }}>{activeItem.name}</div>
                <div style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)", marginTop: 2 }}>
                  {formatMarketItemKind(activeItem.kind, lang)} · G{activeItem.grade} · ×{formatNum(activeItem.qty, 0)}
                </div>
              </div>
            </div>
            <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
              <span style={{ fontSize: 10.5, color: "var(--ttd-ink-muted)" }}>{trMarket(lang, "Qty:", "SL:", "数量：")}</span>
              <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setQty((q) => Math.max(1, q - 1))}>−</button>
              <span style={{ minWidth: 22, textAlign: "center", fontSize: 11.5, fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>{effectiveQty}</span>
              <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setQty((q) => Math.min(maxQty, q + 1))}>+</button>
              <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setQty(maxQty)}>
                {trMarket(lang, "Max", "Tối đa", "全部")}
              </button>
            </div>
            <div style={{ fontSize: 11.5, fontWeight: 700, color: "var(--ttd-delta-pos)", fontVariantNumeric: "tabular-nums" }}>
              {trMarket(lang, "Est. payout", "Thu về dự kiến", "预计所得")}: {formatLt(estPayout)}
            </div>
            <button
              type="button"
              className="ttd-btn ttd-btn-commit"
              disabled={busy}
              data-testid="btn-market-sell-selected"
              onClick={() => onSell(activeClassId, effectiveQty, activeItem.name)}
              style={{ flex: "none", width: "100%", fontWeight: 700 }}
            >
              {trMarket(lang, `Sell (${effectiveQty})`, `Bán (${effectiveQty})`, `出售 (${effectiveQty})`)}
            </button>
          </>
        )}
      </aside>
    </div>
  );
}
