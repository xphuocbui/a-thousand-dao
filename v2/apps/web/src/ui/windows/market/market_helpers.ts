/**
 * Market window warm-parchment helpers, exact Rust `market_ops` class mapping,
 * verified v1 painted icon resolver, real cross-market arbitrage counts, and
 * localized price-delta formatting (`V12` `17_market.png` parity).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { AuctionSummaryDto, MarketPriceDto, MarketShowcaseLotDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import { resolveItemIcon } from "../../components/asset_resolvers.js";
import { formatLt, formatNum, type UiLang } from "../../components/panel_styles.js";
import { getWindowL10n } from "../../components/window_runtime.js";
import {
  GOOD_TO_MARKET_CLASS, MARKET_CATEGORY_ORDER, SUB_KIND_FOLD, TRADE_GOOD_ICON_SET,
  computeArbitrageSummary, extractMarketSectId, inferGoodCategory, isRawCutoutGroup,
  marketRarityInkVar, marketRarityPaperBarVar, marketRarityWoodVar,
  orderListingsByCategory, resolveMarketClassId, resolveV1MarketGroup,
  type InferredGoodCategory, type MarketV1GroupKey, type MarketV1GroupSpec,
} from "./market_class_map.js";
import {
  MARKET_CARRY_CAP_WT, PAWN_APPRAISAL_RATE, PHU_BAO_COLLECTOR_RATE, SPIRIT_ORE_FIXED_SELL_LT,
  buildListingItemCard, computeBulkSellUnitQuote, computeCargoCapacity, computeCarryWeight,
  computeFencePayoutLt, computeMarketFloorQuote, computeMaxAffordableMarketQty, computePhuBaoCollectorQuote,
  computeRetailMarkupBreakdown, evaluateMarketDetailBuy, evaluateMarketSellLiquidity, executeSurplusBatchSell, isCommonT1SurplusItem, isEligibleFenceItem,
  isItemMarketLocked, isMarketShadowDeskActive, isPhuBaoItem, isPhuBaoSpent,
  isShowcaseLotBuyableHere, isTier2PawnableItem,
  type ExtendedMarketItemDto, type MarketBuyRefusalReason, type MarketSellLiquidityEval, type RetailMarkupBreakdown,
} from "./market_logic.js";

export {
  GOOD_TO_MARKET_CLASS, MARKET_CARRY_CAP_WT, MARKET_CATEGORY_ORDER, PAWN_APPRAISAL_RATE,
  PHU_BAO_COLLECTOR_RATE, SPIRIT_ORE_FIXED_SELL_LT, SUB_KIND_FOLD, buildListingItemCard,
  computeArbitrageSummary, computeBulkSellUnitQuote, computeCargoCapacity, computeCarryWeight, computeFencePayoutLt,
  computeMarketFloorQuote, computeMaxAffordableMarketQty, computePhuBaoCollectorQuote, computeRetailMarkupBreakdown,
  evaluateMarketDetailBuy, evaluateMarketSellLiquidity, executeSurplusBatchSell, extractMarketSectId, inferGoodCategory, isCommonT1SurplusItem, isEligibleFenceItem, isItemMarketLocked, isMarketShadowDeskActive,
  isPhuBaoItem, isPhuBaoSpent, isRawCutoutGroup, isShowcaseLotBuyableHere, isTier2PawnableItem,
  marketRarityInkVar, marketRarityPaperBarVar, marketRarityWoodVar, orderListingsByCategory,
  resolveMarketClassId, resolveV1MarketGroup,
  type ExtendedMarketItemDto, type InferredGoodCategory, type MarketBuyRefusalReason, type MarketSellLiquidityEval, type MarketV1GroupKey, type MarketV1GroupSpec, type RetailMarkupBreakdown,
};

export type MarketTabId = "buy" | "sell" | "pavilion" | "auctions" | "shadow_desk";
export type MarketCategoryFilter =
  | "all"
  | "gear"
  | "art"
  | "diagram"
  | "pill"
  | "treasure"
  | "talisman"
  | "beast_egg"
  | "insect_brood"
  | "herb"
  | "ore"
  | "beast"
  | "special"
  | "materials";
export type MarketSortMode = "default" | "price_asc" | "price_desc" | "delta_desc" | "stock_desc";
export type MarketStoneFormat = "plain" | "graded";

const SELL_MARGIN_BY_PLACE_KIND: Readonly<Record<string, number>> = {
  city: 1.0, great_seat: 1.0, town: 0.95, sect_hall: 0.95, market: 0.95, minor_seat: 0.95, village: 0.9,
};

const FINISHED_KIND_TOKENS = ["artifact", "pill", "talisman", "cong_phap", "manual", "diagram", "storage"] as const;

/** Computes Formula G sell unit multiplier matching `sim-world/src/economy/market_ops.rs:362`. */
export function computeSellUnitMultiplier(kind: string, placeKind: string | null | undefined): number {
  const k = kind.toLowerCase();
  const isFinished = FINISHED_KIND_TOKENS.some((tok) => k.includes(tok));
  const spread = isFinished ? 0.6 : 0.9;
  const margin = SELL_MARGIN_BY_PLACE_KIND[(placeKind ?? "").toLowerCase()] ?? 0.95;
  return spread * margin;
}

/** Unified selectable listing rendered in the Market left list + right SELECTED pane. */
export interface MarketListing {
  readonly id: string;
  readonly source: "bulk" | "showcase";
  readonly section: "gear" | "arts" | "bulk";
  readonly v1Group: MarketV1GroupKey;
  readonly isRawCutout: boolean;
  readonly rarity: number;
  readonly category: Exclude<MarketCategoryFilter, "all">;
  readonly name: string;
  readonly subtitle: string;
  readonly iconUrl: string;
  readonly priceLt: number;
  readonly priceIndex: number;
  readonly stock: number;
  readonly maxBuyQty?: number;
  readonly baseValueLt?: number;
  readonly grade: number;
  readonly unitWeight: number;
  readonly goodId?: string;
  readonly classId?: string;
  readonly itemId?: string;
  readonly kind?: string;
  readonly placeId?: string | null;
  readonly placeName?: string | null;
  readonly element?: string | null;
  readonly rootMatch?: boolean | null;
  readonly affixes?: readonly string[];
  readonly grantedArts?: readonly string[];
  readonly statLabels?: readonly string[];
  readonly setId?: string | null;
  readonly lore?: string | null;
  readonly elixirCapNote?: string | null;
  readonly chronicShortage?: boolean;
  readonly breakdownSteps?: ReadonlyArray<{
    readonly label: string;
    readonly op?: string | null;
    readonly value: number;
    readonly after?: number | null;
  }>;
}

/** Locale-aware Market UI copy helper supporting `en`, `vi`, and `zh_CN`. */
export function trMarket(lang: UiLang, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh, getWindowL10n());
}

/** Formats Spirit Stone quantities matching v1's `1,000` grouped integer or `graded` display mode. */
export function formatMarketStones(
  value: number,
  stoneFormat: MarketStoneFormat,
  lang: UiLang,
): string {
  const clean = Math.round(normalizeMarketNumber(value, 0));
  if (stoneFormat === "graded") {
    return formatLt(clean, lang, "graded");
  }
  return formatNum(clean, 0, lang);
}

/** Normalizes non-finite, `-0`, and rounding-to-`-0` numbers to clean `0`. */
export function normalizeMarketNumber(value: number, maxDigits = 0): number {
  if (!Number.isFinite(value)) return 0;
  const threshold = maxDigits > 0 ? 0.5 * 10 ** -maxDigits : 0.5;
  if (Math.abs(value) < threshold || Object.is(value, -0)) return 0;
  return value === 0 ? 0 : value;
}

/** Formats a readable market heading so raw internal IDs like `mk:s1` are never displayed. */
export function formatMarketTitle(
  rawName: string,
  marketId: string,
  resolvedSectName: string | null,
  lang: UiLang,
): string {
  const cleanName = rawName.trim();
  if (cleanName.length > 0 && !/^mk:/i.test(cleanName)) return cleanName;
  const suffix = trMarket(lang, "Market", "Phường Thị", "坊市");
  if (resolvedSectName !== null && resolvedSectName.trim().length > 0) {
    return `${resolvedSectName.trim()} · ${suffix}`;
  }
  const sectMatch = /^mk:s(\d+)$/i.exec(marketId.trim());
  if (sectMatch !== null) {
    const num = sectMatch[1] ?? "1";
    return trMarket(lang, `Great Seat #${num} Market`, `Phường Thị Tông ${num}`, `宗门${num}坊市`);
  }
  if (/^mk:default$/i.test(marketId.trim()) || marketId.trim().length === 0) {
    return trMarket(lang, "Regional Market", "Phường Thị Khu Vực", "区域坊市");
  }
  return marketId
    .replace(/^mk:/i, "")
    .replace(/[_.-]+/g, " ")
    .replace(/(^|[\s/(-])(\p{L})/gu, (_m, sep: string, ch: string) => sep + ch.toUpperCase());
}

/** Formats an item kind token cleanly with Vietnamese diacritics when applicable. */
export function formatMarketItemKind(kind: string, lang: UiLang): string {
  const k = kind.trim().toLowerCase();
  if (k === "cong_phap" || k === "manual") return trMarket(lang, "Manual", "Công pháp", "功法");
  if (k === "diagram" || k === "formation") return trMarket(lang, "Formation", "Trận đồ", "阵图");
  if (k === "artifact") return trMarket(lang, "Artifact", "Pháp bảo", "法宝");
  if (k === "pill") return trMarket(lang, "Pill", "Đan dược", "丹药");
  if (k === "herb") return trMarket(lang, "Herb", "Linh thảo", "灵草");
  if (k === "talisman") return trMarket(lang, "Talisman", "Phù lục", "符箓");
  if (k === "material") return trMarket(lang, "Material", "Linh tài", "灵材");
  if (k === "storage") return trMarket(lang, "Storage", "Trữ vật", "储物");
  return kind.replace(/_/g, " ");
}

/** Resolves a verified painted PNG icon URL for any bulk commodity ID (zero 404s). */
export function resolveGoodIconUrl(goodId: string): string {
  const norm = goodId.trim().toLowerCase();
  if (TRADE_GOOD_ICON_SET.has(norm)) return `/assets/icons/trade_goods/${norm}.png`;
  const cat = inferGoodCategory(norm);
  if (cat === "talisman") return resolveItemIcon(norm, "talisman");
  if (cat === "pill") return resolveItemIcon(norm, "pill");
  if (cat === "artifact") return resolveItemIcon(norm, "artifact");
  if (cat === "ore") return "/assets/icons/trade_goods/class_ore1.png";
  if (cat === "beast") return "/assets/icons/trade_goods/class_beast1.png";
  if (cat === "special") return "/assets/icons/trade_goods/class_special1.png";
  return "/assets/icons/trade_goods/class_herb1.png";
}

/** Resolves a verified per-item painted PNG icon URL via `asset_resolvers.ts:resolveItemIcon()`. */
export function resolveItemIconUrl(kind: string, name: string, rarity = 1): string {
  const k = kind.trim().toLowerCase();
  if (k === "art" || k === "combat_art" || k.includes("cong_phap") || k.includes("manual")) {
    return "/assets/icons/items/cong_phap_kim.png";
  }
  const resolved = resolveItemIcon(name, kind, null, rarity);
  if (resolved.startsWith("/assets/icons/items/")) return resolved;
  if (k.includes("herb")) return "/assets/icons/items/herb_ngung_khi_thao.png";
  if (k.includes("material") || k.includes("ore")) return "/assets/icons/items/material_tinh_thiet.png";
  return "/assets/icons/items/artifact_phi_kiem.png";
}

/** Converts live `MarketPriceDto` + `MarketShowcaseLotDto` arrays into unified UI listings. */
export function buildMarketListings(
  prices: readonly (MarketPriceDto & {
    readonly chronic_shortage?: boolean | null;
    readonly lore?: string | null;
    readonly elixir_cap_note?: string | null;
    readonly breakdown_steps?: MarketListing["breakdownSteps"] | null;
  })[],
  showcaseLots: readonly (MarketShowcaseLotDto & {
    readonly rarity?: number | null;
    readonly element?: string | null;
    readonly root_match?: boolean | null;
    readonly affixes?: readonly string[] | null;
    readonly granted_arts?: readonly string[] | null;
    readonly stat_labels?: readonly string[] | null;
    readonly set_id?: string | null;
    readonly lore?: string | null;
    readonly elixir_cap_note?: string | null;
    readonly chronic_shortage?: boolean | null;
    readonly breakdown_steps?: MarketListing["breakdownSteps"] | null;
  })[],
  lang: UiLang,
): MarketListing[] {
  const out: MarketListing[] = [];

  for (const lot of showcaseLots) {
    const lk = lot.kind.trim().toLowerCase();
    const isArt = lk === "cong_phap" || lk === "manual" || lk === "art" || lk === "combat_art";
    const isDiagram = lk === "diagram" || lk === "diagram_manual" || lk === "formation";
    const cat: MarketListing["category"] = isArt
      ? "art"
      : isDiagram
        ? "diagram"
        : lk === "pill"
          ? "pill"
          : lk === "talisman" || lk === "phu_bao"
            ? "talisman"
            : lk === "herb"
              ? "herb"
              : "gear";
    const v1Group = resolveV1MarketGroup(lot.kind);
    const rarity = Math.max(0, Math.min(5, Math.trunc(lot.rarity ?? lot.grade)));
    out.push({
      id: `show:${lot.item_id}`,
      source: "showcase",
      section: isArt || isDiagram ? "arts" : "gear",
      v1Group,
      isRawCutout: isRawCutoutGroup(v1Group),
      rarity,
      category: cat,
      name: lot.name,
      subtitle: `${formatMarketItemKind(lot.kind, lang)} · T${lot.grade}`,
      iconUrl: resolveItemIconUrl(lot.kind, lot.name, rarity),
      priceLt: lot.price_lt,
      priceIndex: 1.0,
      stock: 1,
      grade: lot.grade,
      unitWeight: lk === "storage" ? 0 : 1,
      itemId: lot.item_id,
      kind: lot.kind,
      placeId: lot.place_id ?? null,
      placeName: lot.place_name ?? null,
      ...(lot.element !== undefined ? { element: lot.element } : {}),
      ...(lot.root_match !== undefined ? { rootMatch: lot.root_match } : {}),
      ...(Array.isArray(lot.affixes) ? { affixes: lot.affixes } : {}),
      ...(Array.isArray(lot.granted_arts) ? { grantedArts: lot.granted_arts } : {}),
      ...(Array.isArray(lot.stat_labels) ? { statLabels: lot.stat_labels } : {}),
      ...(lot.set_id !== undefined ? { setId: lot.set_id } : {}),
      ...(lot.lore !== undefined ? { lore: lot.lore } : {}),
      ...(lot.elixir_cap_note !== undefined ? { elixirCapNote: lot.elixir_cap_note } : {}),
      ...(lot.chronic_shortage === true ? { chronicShortage: true } : {}),
      ...(Array.isArray(lot.breakdown_steps) ? { breakdownSteps: lot.breakdown_steps } : {}),
    });
  }

  for (const quote of prices) {
    const inferredCat = inferGoodCategory(quote.good_id);
    const cat: MarketListing["category"] = inferredCat === "artifact" ? "gear" : inferredCat;
    const classId = resolveMarketClassId(quote.good_id, inferredCat, 0);
    const tierDigit = Number(classId.replace(/\D/g, "")) || 1;
    const tierIdx = Math.max(0, tierDigit - 1);
    const subtitleTier = tierDigit;
    const v1Group = resolveV1MarketGroup(inferredCat, quote.good_id);
    const rarity = Math.max(0, Math.min(5, tierIdx));
    const catLabel =
      inferredCat === "talisman"
        ? trMarket(lang, "Talisman", "Phù lục", "符箓")
        : inferredCat === "pill"
          ? trMarket(lang, "Pill", "Đan dược", "丹药")
          : inferredCat === "artifact"
            ? trMarket(lang, "Artifact", "Pháp bảo", "法宝")
            : inferredCat === "herb"
              ? trMarket(lang, "Herb", "Linh thảo", "灵草")
              : inferredCat === "ore"
                ? trMarket(lang, "Ore", "Linh khoáng", "灵矿")
                : inferredCat === "beast"
                  ? trMarket(lang, "Beast", "Yêu tài", "妖材")
                  : trMarket(lang, "Special", "Kỳ vật", "奇物");
    out.push({
      id: `bulk:${quote.good_id}`,
      source: "bulk",
      section: "bulk",
      v1Group,
      isRawCutout: isRawCutoutGroup(v1Group),
      rarity,
      category: cat,
      name: quote.name,
      subtitle: `${catLabel} · T${subtitleTier}`,
      iconUrl: resolveGoodIconUrl(quote.good_id),
      priceLt: quote.price_lt,
      priceIndex: quote.price_index,
      stock: quote.stock,
      maxBuyQty: quote.max_buy_qty,
      baseValueLt: quote.base_value_lt,
      grade: tierIdx,
      unitWeight: quote.good_id.toLowerCase().includes("storage") ? 0 : 1,
      goodId: quote.good_id,
      classId,
      ...(quote.chronic_shortage === true ? { chronicShortage: true } : {}),
      ...(quote.lore !== undefined ? { lore: quote.lore } : {}),
      ...(quote.elixir_cap_note !== undefined ? { elixirCapNote: quote.elixir_cap_note } : {}),
      ...(Array.isArray(quote.breakdown_steps) ? { breakdownSteps: quote.breakdown_steps } : {}),
    });
  }

  return out;
}

/** Classifies an inventory item for the Market Sell category filter, routing materials via `inferGoodCategory` (`RC16-8C-P1-02`). */
export function matchesMarketSellCategory(
  it: Pick<ExtendedMarketItemDto, "kind" | "template_id" | "name">,
  catFilter: MarketCategoryFilter,
): boolean {
  if (catFilter === "all") return true;
  const k = it.kind.toLowerCase();
  if (k.includes("material")) {
    const inferred = inferGoodCategory(it.template_id ?? it.name);
    if (catFilter === "beast") return inferred === "beast";
    if (catFilter === "special") return inferred === "special";
    if (catFilter === "ore") return inferred === "ore";
    if (catFilter === "herb") return inferred === "herb";
    return false;
  }
  if (catFilter === "materials") {
    if (k.includes("material") || k.includes("ore") || k.includes("beast") || k.includes("egg") || k.includes("special") || k.includes("treasure")) {
      return !k.includes("material") || inferGoodCategory(it.template_id ?? it.name) !== "herb";
    }
    return false;
  }
  if (catFilter === "gear") return k.includes("artifact") || k.includes("storage");
  if (catFilter === "art") return k.includes("cong_phap") || k.includes("manual");
  if (catFilter === "diagram") return k.includes("diagram") || k.includes("formation");
  if (catFilter === "treasure") return k.includes("treasure") || k.includes("relic") || k.includes("storage");
  if (catFilter === "beast_egg") return k.includes("beast_egg") || k.includes("egg");
  if (catFilter === "insect_brood") return k.includes("insect");
  if (catFilter === "herb") return k.includes("herb");
  if (catFilter === "ore") return k.includes("ore");
  if (catFilter === "beast") return k.includes("beast") || k.includes("egg");
  if (catFilter === "pill") return k.includes("pill");
  if (catFilter === "talisman") return k.includes("talisman");
  if (catFilter === "special") return k.includes("special") || k.includes("treasure");
  return true;
}

/** Sorts market auction summaries so `"open"` -> `"announced"` -> others precede settled rows (`RC16-8C-P1-02`). */
export function sortMarketAuctions<T extends Pick<AuctionSummaryDto, "status" | "fire_season">>(
  auctions: readonly T[],
): T[] {
  const rank = (status: string): number => {
    const s = status.trim().toLowerCase();
    if (s === "open") return 0;
    if (s === "announced") return 1;
    return 2;
  };
  return [...auctions].sort((a, b) => rank(a.status) - rank(b.status) || a.fire_season - b.fire_season);
}

/** Formats a multiplier price index (`1.00` = baseline) into a v1 rose/sage warm-parchment delta badge (`W21-10-09`: no `<= 1.5` cap). */
export function formatPriceDelta(priceIndex: number): {
  readonly label: string;
  readonly pctLabel: string;
  readonly trendKind: "flat" | "up" | "down";
  readonly colorVar: string;
  readonly borderVar: string;
  readonly bgVar: string;
  readonly showBadge: boolean;
} {
  if (!Number.isFinite(priceIndex) || Math.abs(priceIndex - 1) < 0.005) {
    return {
      label: "● 0%",
      pctLabel: "0%",
      trendKind: "flat",
      colorVar: "var(--ttd-ink-muted)",
      borderVar: "var(--ttd-parchment-border)",
      bgVar: "var(--ttd-parchment-well)",
      showBadge: false,
    };
  }
  const absDelta = Math.abs(priceIndex - 1);
  const showBadge = absDelta >= 0.03;
  const pct = Math.round((priceIndex - 1) * 100);
  if (pct > 0) {
    return {
      label: `▲ +${pct}%`,
      pctLabel: `+${pct}%`,
      trendKind: "up",
      colorVar: "var(--ttd-delta-neg)",
      borderVar: "var(--ttd-delta-neg)",
      bgVar: "var(--ttd-delta-bad-bg)",
      showBadge,
    };
  }
  return {
    label: `▼ ${pct}%`,
    pctLabel: `${pct}%`,
    trendKind: "down",
    colorVar: "var(--ttd-delta-pos)",
    borderVar: "var(--ttd-delta-pos)",
    bgVar: "var(--ttd-delta-good-bg)",
    showBadge,
  };
}

/** Rarity-rimmed dark wood socket OR transparent backgroundless trade-good cutout (`MKT-02`). */
export function marketIconSocketStyle(
  size: number,
  rarity = 0,
  isRawCutout = false,
): CSSProperties {
  if (isRawCutout) {
    return {
      width: size,
      height: size,
      flexShrink: 0,
      borderRadius: 2,
      border: "none",
      borderLeft: `3px solid ${marketRarityPaperBarVar(rarity)}`,
      paddingLeft: 3,
      backgroundColor: "transparent",
      display: "inline-flex",
      alignItems: "center",
      justifyContent: "center",
      overflow: "hidden",
    };
  }
  return {
    width: size,
    height: size,
    flexShrink: 0,
    borderRadius: 2,
    border: `2px solid ${marketRarityWoodVar(rarity)}`,
    backgroundColor: "var(--ttd-meter-trough)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
  };
}

export const MARKET_LIST_ROW_STYLE: CSSProperties = {
  width: "100%",
  minHeight: 68,
  display: "flex",
  alignItems: "center",
  gap: 10,
  padding: "6px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-row-paper)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "inherit",
  fontSize: "var(--ttd-text-body)",
  textAlign: "left",
  cursor: "pointer",
};

export interface MarketListingLocalityContext {
  readonly playerLocationId?: string | null;
  readonly isLocalMarket?: boolean;
}

/** True when a listing is a remote Pavilion showcase lot not purchasable at the player's current town (`T-042`). */
export function isRemoteShowcaseListing(
  item: Pick<MarketListing, "source" | "placeId">,
  ctx?: MarketListingLocalityContext,
): boolean {
  if (item.source !== "showcase") return false;
  if (ctx === undefined) return false;
  return !isShowcaseLotBuyableHere(
    { place_id: item.placeId ?? null },
    ctx.playerLocationId ?? null,
    ctx.isLocalMarket ?? true,
  );
}

/** Default Market Buy comparator (`RC17-8C-01`, `T-042`): local buyable T0/T1 stock ahead of remote showcase lots, then ascending by tier (`T1..T4`), buyable first. */
export function sortDefaultMarketListings(
  a: Pick<MarketListing, "source" | "stock" | "maxBuyQty" | "priceIndex" | "priceLt" | "name"> & { readonly grade?: number; readonly placeId?: string | null },
  b: Pick<MarketListing, "source" | "stock" | "maxBuyQty" | "priceIndex" | "priceLt" | "name"> & { readonly grade?: number; readonly placeId?: string | null },
  ctx?: MarketListingLocalityContext,
): number {
  const aRemote = isRemoteShowcaseListing(a, ctx);
  const bRemote = isRemoteShowcaseListing(b, ctx);
  if (aRemote !== bRemote) return aRemote ? 1 : -1;
  const aShow = a.source === "showcase" ? 1 : 0;
  const bShow = b.source === "showcase" ? 1 : 0;
  if (aShow !== bShow) return bShow - aShow;
  const aTier = typeof a.grade === "number" && Number.isFinite(a.grade) ? Math.trunc(a.grade) : 0;
  const bTier = typeof b.grade === "number" && Number.isFinite(b.grade) ? Math.trunc(b.grade) : 0;
  if (aTier !== bTier) return aTier - bTier;
  const aBuyable = (a.maxBuyQty ?? a.stock) > 0 ? 1 : 0;
  const bBuyable = (b.maxBuyQty ?? b.stock) > 0 ? 1 : 0;
  if (aBuyable !== bBuyable) return bBuyable - aBuyable;
  return b.priceIndex - a.priceIndex || a.priceLt - b.priceLt || a.name.localeCompare(b.name);
}

/** Matches a Buy listing against a category filter pill (covering all 10 `MARKET_CATEGORY_ORDER` groups). */
export function matchesMarketBuyCategory(
  item: Pick<MarketListing, "category"> & { readonly v1Group?: MarketListing["v1Group"] },
  catFilter: MarketCategoryFilter,
): boolean {
  if (catFilter === "all") return true;
  if (catFilter === "materials") {
    return item.category === "ore" || item.category === "beast" || item.category === "special";
  }
  if (catFilter === "diagram") return item.v1Group === "diagram_manual";
  if (catFilter === "treasure") return item.v1Group === "treasure";
  if (catFilter === "beast_egg") return item.v1Group === "beast_egg";
  if (catFilter === "insect_brood") return item.v1Group === "insect_brood";
  return item.category === catFilter;
}
