/**
 * Left column of the Market Buy split view matching v1 `17_market.png` (`V12` `MKT-01`, `MKT-02`, `MKT-07`, `MKT-09`, `MKT-10`, `MKT-14`):
 * - Dark carved rosewood category filter chips (hiding empty categories when `presentCategories` is passed).
 * - Single-line `16px` Realized Net Arbitrage banner (`Open Arbitrage Ledger`).
 * - Exact 10-slot `MARKET_CATEGORY_ORDER` grouping (`GEAR`, `ARTS`, `DIAGRAMS`, `PILLS`,
 *   `TREASURES`, `TALISMANS`, `BEAST EGGS`, `INSECT BROODS`, `HERBS`, `MATERIALS`) with
 *   full-width `10px` brass filigree dividers, `54x54` rarity-rimmed icons & transparent
 *   herb/material cutouts, affordable ink prices, and rose/sage delta pills.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { InlineSymbol, SpiritStoneAmount, formatNum, navigateToWindow, warmImageUrls, type UiLang } from "../../components/index.js";
import {
  buildInlineTooltip,
  createItemCardTooltipTriggerProps,
  createTooltipTriggerProps,
} from "../../tooltip/use_tooltip_trigger.js";
import {
  MARKET_CATEGORY_ORDER,
  MARKET_LIST_ROW_STYLE,
  buildListingItemCard,
  formatMarketStones,
  formatPriceDelta,
  marketIconSocketStyle,
  marketRarityInkVar,
  trMarket,
  type ExtendedMarketItemDto,
  type MarketCategoryFilter,
  type MarketListing,
  type MarketStoneFormat,
} from "./market_helpers.js";
import {
  computeEquippedComparison,
  isListingChronicShortage,
  normalizeMarketItemCardDto,
  type MarketDisruptionSummary,
} from "./market_parity_helpers.js";
import { MarketDisruptionBanners } from "./MarketItemDossier.js";

/** v1 horizontal category filter pills covering all 10 `MARKET_CATEGORY_ORDER` groups (`W21-10-09`). */
export const MARKET_CATEGORY_PILLS: ReadonlyArray<{
  readonly id: MarketCategoryFilter;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string | null;
}> = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", icon: "/assets/icons/ui/win_inventory.png" },
  { id: "gear", en: "Gear", vi: "Pháp bảo", zh: "法宝", icon: "/assets/icons/ui/badge_combat_jian.png" },
  { id: "art", en: "Arts", vi: "Công pháp", zh: "功法", icon: "/assets/icons/items/cong_phap_kim.png" },
  { id: "diagram", en: "Diagrams", vi: "Trận đồ", zh: "阵图", icon: "/assets/icons/items/diagram_manual.png" },
  { id: "pill", en: "Pills", vi: "Đan dược", zh: "丹药", icon: "/assets/icons/items/pill_hoi_xuan_dan.png" },
  { id: "treasure", en: "Treasures", vi: "Bảo vật", zh: "珍宝", icon: "/assets/icons/items/treasure_dao_an.png" },
  { id: "talisman", en: "Talismans", vi: "Phù lục", zh: "符箓", icon: "/assets/icons/items/talisman_pha_canh.png" },
  { id: "beast_egg", en: "Beasts", vi: "Linh thú", zh: "灵兽卵", icon: "/assets/icons/trade_goods/class_beast1.png" },
  { id: "insect_brood", en: "Insects", vi: "Cổ trùng", zh: "灵虫", icon: "/assets/icons/insects/thiet_khai.png" },
  { id: "herb", en: "Herbs", vi: "Linh thảo", zh: "灵草", icon: "/assets/icons/trade_goods/class_herb1.png" },
  { id: "materials", en: "Materials", vi: "Linh tài", zh: "灵材", icon: "/assets/icons/trade_goods/class_ore1.png" },
];

/** Horizontal v1 dark-rosewood category filter chips with live `(n)` counts (`W21-10-09`). */
export function MarketCategoryPills({
  catFilter,
  onChange,
  presentCategories,
  categoryCounts,
  lang,
}: {
  readonly catFilter: MarketCategoryFilter;
  readonly onChange: (next: MarketCategoryFilter) => void;
  readonly presentCategories?: ReadonlySet<MarketCategoryFilter>;
  readonly categoryCounts?: ReadonlyMap<MarketCategoryFilter, number>;
  readonly lang: UiLang;
}) {
  const pills =
    presentCategories !== undefined && presentCategories.size > 0
      ? MARKET_CATEGORY_PILLS.filter(
          (p) => p.id === "all" || p.id === catFilter || presentCategories.has(p.id),
        )
      : MARKET_CATEGORY_PILLS;

  return (
    <div
      role="group"
      aria-label={trMarket(lang, "Category filter", "Lọc loại", "分类筛选")}
      data-testid="market-category-pills"
      style={{ display: "flex", flexWrap: "wrap", gap: 5 }}
    >
      {pills.map((pill) => {
        const active = catFilter === pill.id;
        const count = categoryCounts?.get(pill.id);
        return (
          <button
            key={pill.id}
            type="button"
            aria-pressed={active}
            data-testid={`market-cat-pill-${pill.id}`}
            className="ttd-wood-btn"
            onClick={() => onChange(pill.id)}
            style={{
              minHeight: 30,
              padding: "4px 10px",
              fontSize: "var(--ttd-text-small)",
              backgroundColor: active ? "var(--ttd-lacquer-hover)" : "var(--ttd-lacquer-bg)",
              border: active ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-brass-dim)",
              color: active ? "var(--ttd-gold-tab)" : "var(--ttd-gold-text)",
              whiteSpace: "nowrap",
            }}
          >
            {pill.icon !== null && (
              <img src={pill.icon} alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
            )}
            {trMarket(lang, pill.en, pill.vi, pill.zh)}
            {count !== undefined ? ` (${count})` : ""}
          </button>
        );
      })}
    </div>
  );
}

export interface MarketListPaneProps {
  readonly listings: readonly MarketListing[];
  readonly selectedId: string | null;
  readonly onSelect: (id: string) => void;
  readonly playerBalanceLt?: number;
  readonly stoneFormat?: MarketStoneFormat;
  readonly equippedItems?: readonly ExtendedMarketItemDto[];
  readonly playerRoots?: readonly string[];
  readonly placeKind?: string | null;
  readonly disruptions?: MarketDisruptionSummary;
  readonly spreadsCount: number;
  readonly readyRoutes: number;
  readonly blockedRoutes: number;
  readonly lang: UiLang;
}

/** v1 `Illustrated.inset` section header with 18x18 icon, uppercase gilt title & full-width 10px filigree rule. */
export function ListingSectionHeader({
  icon,
  label,
  count,
}: {
  readonly icon: string;
  readonly label: string;
  readonly count: number;
}) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 3, paddingTop: 2 }}>
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 6,
          fontFamily: "var(--ttd-font-heading)",
          fontSize: "var(--ttd-text-body)",
          fontWeight: 700,
          letterSpacing: "0.05em",
          textTransform: "uppercase",
          color: "var(--ttd-ink-gilt)",
        }}
      >
        <img src={icon} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
        <span>
          {label} ({count})
        </span>
      </div>
      <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
    </div>
  );
}

/** Grouped scrollable market listings column with v1 10-slot `MARKET_CATEGORY_ORDER` & Arbitrage strip. */
export function MarketListPane({
  listings,
  selectedId,
  onSelect,
  playerBalanceLt = Number.POSITIVE_INFINITY,
  stoneFormat = "plain",
  equippedItems = [],
  playerRoots: _playerRoots = [],
  placeKind: _placeKind = null,
  disruptions,
  spreadsCount,
  readyRoutes,
  blockedRoutes,
  lang,
}: MarketListPaneProps) {
  const [hoveredId, setHoveredId] = useState<string | null>(null);
  const [brokenIcons, setBrokenIcons] = useState<ReadonlySet<string>>(() => new Set());

  useEffect(() => {
    const urls = listings.map((l) => l.iconUrl);
    urls.push(
      "/assets/icons/trade_goods/class_herb1.png",
      "/assets/icons/trade_goods/class_ore1.png",
      "/assets/icons/hud/res_linh_thach.png",
    );
    warmImageUrls(urls);
  }, [listings]);

  const byGroup = new Map<string, MarketListing[]>();
  for (const item of listings) {
    const bucket = byGroup.get(item.v1Group);
    if (bucket !== undefined) bucket.push(item);
    else byGroup.set(item.v1Group, [item]);
  }
  const arbTip = createTooltipTriggerProps<HTMLDivElement>({
    entityKey: "ui:market:arbitrage_strip",
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      "ui:market:arbitrage_strip",
      trMarket(lang, "Regional Arbitrage", "Chênh lệch khu vực", "区域套利"),
      trMarket(lang, `${spreadsCount} regional markets tracked`, `${spreadsCount} phường thị đang theo dõi`, `已追踪 ${spreadsCount} 个区域坊市`),
    ),
  });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
      {disruptions !== undefined && (
        <MarketDisruptionBanners disruptions={disruptions} lang={lang} />
      )}

      {/* Single-line 16px Realized Net Arbitrage strip matching v1 17_market.png */}
      <div
        data-testid="market-arbitrage-strip"
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 10,
          padding: "6px 10px",
          borderRadius: 2,
          border: "1px solid var(--ttd-brass-dim)",
          backgroundColor: "var(--ttd-parchment-base)",
        }}
      >
        <div
          {...arbTip}
          style={{
            minWidth: 0,
            fontSize: "var(--ttd-text-small)",
            fontWeight: 600,
            color: readyRoutes > 0 ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)",
            overflow: "hidden",
            textOverflow: "ellipsis",
            whiteSpace: "nowrap",
          }}
        >
          {trMarket(
            lang,
            `Realized Net Arbitrage: ${readyRoutes} ready route(s) · ${blockedRoutes} blocked`,
            `Chênh lệch thực nhận: ${readyRoutes} tuyến sẵn sàng · ${blockedRoutes} bị chặn`,
            `套利净差：${readyRoutes} 条可行 · ${blockedRoutes} 条受阻`,
          )}
        </div>
        <button
          type="button"
          className="ttd-wood-btn"
          onClick={() => navigateToWindow("economy")}
          style={{ minHeight: 32, padding: "4px 10px", fontSize: "var(--ttd-text-small)", flexShrink: 0, whiteSpace: "nowrap" }}
        >
          {trMarket(lang, "Open Arbitrage Ledger", "Mở Sổ Chênh Lệch", "打开套利账簿")}
        </button>
      </div>

      {/* Scrollable 10-slot v1 CATEGORY_ORDER grouped list */}
      <div
        data-testid="market-buy-grouped-list"
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 10,
          minHeight: 320,
          maxHeight: "calc(100vh - 340px)",
          overflowY: "auto",
          paddingRight: 2,
        }}
      >
        {listings.length === 0 ? (
          <div
            style={{
              padding: "16px 10px",
              textAlign: "center",
              fontSize: "var(--ttd-text-small)",
              color: "var(--ttd-ink-muted)",
              border: "1px solid var(--ttd-parchment-border)",
              borderRadius: 2,
              backgroundColor: "var(--ttd-row-paper)",
            }}
          >
            {trMarket(lang, "No market listings match this filter.", "Không có hàng hóa phù hợp bộ lọc.", "没有符合筛选条件的货品。")}
          </div>
        ) : (
          MARKET_CATEGORY_ORDER.map((spec) => {
            const rows = byGroup.get(spec.key);
            if (rows === undefined || rows.length === 0) return null;
            return (
              <section
                key={spec.key}
                data-testid={`market-group-${spec.key}`}
                className="ttd-v1-inset"
                style={{ display: "flex", flexDirection: "column", gap: 5, padding: "7px 9px" }}
              >
                <ListingSectionHeader
                  icon={spec.icon}
                  label={trMarket(lang, spec.en, spec.vi, spec.zh)}
                  count={rows.length}
                />
                {rows.map((item) => {
                  const isSelected = item.id === selectedId;
                  const isHovered = item.id === hoveredId;
                  const delta = formatPriceDelta(item.priceIndex);
                  const nameColor = marketRarityInkVar(item.rarity);
                  const unitCeil = Math.max(1, Math.ceil(item.priceLt - 1e-6));
                  const unaffordable = unitCeil > playerBalanceLt;
                  const iconBroken = brokenIcons.has(item.id);
                  const fallbackIcon = item.category === "ore" ? "/assets/icons/trade_goods/class_ore1.png" : "/assets/icons/trade_goods/class_herb1.png";
                  const stockText =
                    item.source === "showcase"
                      ? "×1"
                      : item.maxBuyQty !== undefined
                        ? `×${formatNum(Math.max(0, item.maxBuyQty), 0)}`
                        : `${trMarket(lang, "Pool", "Quỹ", "池")} ${formatNum(Math.max(0, Math.round(item.stock)), 0)}`;
                  const isChronic =
                    disruptions !== undefined
                      ? isListingChronicShortage(disruptions, item)
                      : item.chronicShortage === true;
                  const rowCard = buildListingItemCard(item);
                  const rowComparison = computeEquippedComparison(rowCard, equippedItems);
                  const hoverNotes = [
                    `${formatMarketStones(unitCeil, stoneFormat, lang)} · ${stockText}`,
                    ...(isChronic ? [trMarket(lang, "Chronic Shortage", "Khan hiếm kéo dài", "长期短缺")] : []),
                    ...(item.affixes ?? []),
                    ...(item.grantedArts ?? []),
                    ...(item.elixirCapNote ? [item.elixirCapNote] : []),
                  ];
                  const rowCardWithNotes = {
                    ...rowCard,
                    stat_labels: [...rowCard.stat_labels, ...hoverNotes],
                  };
                  const normalizedWorn = equippedItems.map((w) => normalizeMarketItemCardDto(w));
                  const equippedMatch =
                    rowComparison !== null
                      ? (normalizedWorn.find(
                          (w) =>
                            w.name === rowComparison.equippedName &&
                            w.equipped_slot === rowComparison.equippedSlot,
                        ) ?? null)
                      : null;
                  const rowTip = createItemCardTooltipTriggerProps<HTMLButtonElement>({
                    item: rowCardWithNotes,
                    lang,
                    placement: "right",
                    ...(equippedMatch !== null ? { equippedComparison: equippedMatch } : {}),
                    ...(rowComparison !== null && normalizedWorn.length > 0
                      ? { wornItems: normalizedWorn }
                      : {}),
                  });
                  return (
                    <button
                      key={item.id}
                      type="button"
                      {...rowTip}
                      onMouseEnter={(ev) => {
                        setHoveredId(item.id);
                        rowTip.onMouseEnter(ev);
                      }}
                      onMouseLeave={(ev) => {
                        setHoveredId((prev) => (prev === item.id ? null : prev));
                        rowTip.onMouseLeave(ev);
                      }}
                      onClick={() => onSelect(item.id)}
                      data-testid={`market-row-${item.id}`}
                      style={{
                        ...MARKET_LIST_ROW_STYLE,
                        border: isSelected || isHovered
                          ? "2px solid var(--ttd-brass-bright)"
                          : "1px solid var(--ttd-parchment-border)",
                        backgroundColor: isSelected
                          ? "var(--ttd-row-paper-sel)"
                          : isHovered
                            ? "var(--ttd-parchment-card)"
                            : "var(--ttd-row-paper)",
                        transition: "background-color 110ms ease, border-color 110ms ease",
                      }}
                    >
                      <span
                        data-cutout={item.isRawCutout ? "true" : "false"}
                        style={{ ...marketIconSocketStyle(54, item.rarity, item.isRawCutout), position: "relative" }}
                      >
                        <img
                          src={iconBroken ? fallbackIcon : item.iconUrl}
                          alt=""
                          width={item.isRawCutout ? 46 : 48}
                          height={item.isRawCutout ? 46 : 48}
                          decoding="sync"
                          onError={() => {
                            if (!iconBroken) {
                              setBrokenIcons((prev) => {
                                const next = new Set(prev);
                                next.add(item.id);
                                return next;
                              });
                            }
                          }}
                          style={{ objectFit: "contain", display: "block" }}
                        />
                        <span
                          aria-hidden="true"
                          style={{
                            position: "absolute",
                            right: 1,
                            bottom: 1,
                            padding: "0 3px",
                            borderRadius: 2,
                            backgroundColor: "var(--ttd-lacquer-deep)",
                            color: "var(--ttd-gold-text)",
                            fontSize: "var(--ttd-text-xs)",
                            fontWeight: 700,
                            lineHeight: 1.25,
                            border: `1px solid ${nameColor}`,
                          }}
                        >
                          T{Math.max(1, item.grade + (item.source === "bulk" ? 1 : 0))}
                        </span>
                      </span>
                      <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                        <div
                          style={{
                            fontWeight: 700,
                            fontSize: "var(--ttd-text-body)",
                            color: nameColor,
                            overflow: "hidden",
                            textOverflow: "ellipsis",
                            whiteSpace: "nowrap",
                            lineHeight: 1.25,
                          }}
                        >
                          {item.name}
                        </div>
                        <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                          <span>{item.subtitle}</span>
                          <span
                            data-testid={`market-row-stock-${item.id}`}
                            style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontWeight: 600, fontVariantNumeric: "tabular-nums" }}
                          >
                            · {stockText}
                          </span>
                          {item.isRawCutout && (
                            <span
                              style={{
                                padding: "0 5px",
                                borderRadius: 2,
                                backgroundColor: "var(--ttd-lacquer-bg)",
                                color: "var(--ttd-gold-text)",
                                fontSize: "var(--ttd-text-xs)",
                                fontWeight: 600,
                              }}
                            >
                              {trMarket(lang, "Raw pool", "Kho nguyên liệu", "原料池")}
                            </span>
                          )}
                          {isChronic && (
                            <span
                              data-testid={`market-chronic-badge-${item.id}`}
                              style={{
                                padding: "0 5px",
                                borderRadius: 2,
                                border: "1px solid var(--ttd-delta-warn)",
                                backgroundColor: "var(--ttd-parchment-well)",
                                color: "var(--ttd-delta-warn)",
                                fontSize: "var(--ttd-text-xs)",
                                fontWeight: 700,
                              }}
                            >
                              {trMarket(lang, "Chronic shortage", "Thiếu hụt kéo dài", "长期紧缺")}
                            </span>
                          )}
                        </div>
                      </div>
                      <div
                        style={{
                          display: "flex",
                          flexDirection: "column",
                          alignItems: "flex-end",
                          gap: 3,
                          flexShrink: 0,
                        }}
                      >
                        <SpiritStoneAmount
                          amount={formatMarketStones(unitCeil, stoneFormat, lang)}
                          size={14}
                          style={{
                            fontSize: "var(--ttd-text-body)",
                            fontWeight: 700,
                            color: unaffordable ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)",
                          }}
                        />
                        {delta.showBadge && (
                          <span
                            style={{
                              display: "inline-flex",
                              alignItems: "center",
                              gap: 3,
                              fontSize: "var(--ttd-text-small)",
                              fontWeight: 700,
                              padding: "1px 6px",
                              borderRadius: 2,
                              border: `1px solid ${delta.borderVar}`,
                              backgroundColor: delta.bgVar,
                              color: delta.colorVar,
                              fontVariantNumeric: "tabular-nums",
                              whiteSpace: "nowrap",
                            }}
                          >
                            {delta.trendKind === "up" && <InlineSymbol id="trend_up" size={14} />}
                            {delta.trendKind === "down" && <InlineSymbol id="trend_down" size={14} />}
                            {delta.pctLabel}
                          </span>
                        )}
                      </div>
                    </button>
                  );
                })}
              </section>
            );
          })
        )}
      </div>
    </div>
  );
}
