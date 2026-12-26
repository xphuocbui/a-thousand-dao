/**
 * Market window warm-parchment helpers, exact Rust `market_ops` class mapping,
 * verified v1 painted icon resolver, real cross-market arbitrage counts, and
 * localized price-delta formatting (`06_market.png` parity).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { EconomySpreadDto, MarketPriceDto, MarketShowcaseLotDto } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import { getWindowL10n, type UiLang } from "../../components/index.js";
import {
  MARKET_CARRY_CAP_WT,
  PAWN_APPRAISAL_RATE,
  PHU_BAO_COLLECTOR_RATE,
  SPIRIT_ORE_FIXED_SELL_LT,
  computeBulkSellUnitQuote,
  computeCargoCapacity,
  computeCarryWeight,
  computeMarketFloorQuote,
  computePhuBaoCollectorQuote,
  evaluateMarketDetailBuy,
  isEligibleFenceItem,
  isItemMarketLocked,
  isMarketShadowDeskActive,
  isPhuBaoItem,
  isPhuBaoSpent,
  isShowcaseLotBuyableHere,
  isTier2PawnableItem,
  type ExtendedMarketItemDto,
} from "./market_logic.js";

export {
  MARKET_CARRY_CAP_WT,
  PAWN_APPRAISAL_RATE,
  PHU_BAO_COLLECTOR_RATE,
  SPIRIT_ORE_FIXED_SELL_LT,
  computeBulkSellUnitQuote,
  computeCargoCapacity,
  computeCarryWeight,
  computeMarketFloorQuote,
  computePhuBaoCollectorQuote,
  evaluateMarketDetailBuy,
  isEligibleFenceItem,
  isItemMarketLocked,
  isMarketShadowDeskActive,
  isPhuBaoItem,
  isPhuBaoSpent,
  isShowcaseLotBuyableHere,
  isTier2PawnableItem,
  type ExtendedMarketItemDto,
};

export type MarketTabId = "buy" | "sell" | "pavilion" | "auctions" | "shadow_desk";
export type MarketCategoryFilter = "all" | "gear" | "herb" | "ore" | "beast" | "special" | "art" | "pill" | "talisman";
export type MarketSortMode = "default" | "price_asc" | "price_desc" | "delta_desc" | "stock_desc";
export type InferredGoodCategory = "herb" | "ore" | "beast" | "special" | "pill" | "talisman" | "artifact";

const SELL_MARGIN_BY_PLACE_KIND: Readonly<Record<string, number>> = {
  city: 1.0,
  great_seat: 1.0,
  town: 0.95,
  sect_hall: 0.95,
  market: 0.95,
  minor_seat: 0.95,
  village: 0.9,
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
}

/** Exact mapping of Y200 bulk good IDs -> Rust `markets.classes` keys accepted by `economy.rs:market_trade`. */
export const GOOD_TO_MARKET_CLASS: Readonly<Record<string, string>> = {
  // herb1
  bach_kim_hoa: "herb1",
  hoa_linh_chi: "herb1",
  hoang_tinh_sam: "herb1",
  ngung_khi_thao: "herb1",
  thanh_lo_truc: "herb1",
  thanh_tam_lien: "herb1",
  thiet_tuyen_thao: "herb1",
  // herb2
  bang_tam_thao: "herb2",
  dia_nhu_sam: "herb2",
  han_suong_lien: "herb2",
  hau_tho_linh_sam: "herb2",
  huyet_ngoc_qua: "herb2",
  kim_tuy_qua: "herb2",
  ngoc_tuy_chi: "herb2",
  thanh_phong_diep: "herb2",
  thuy_nguyet_lan: "herb2",
  tu_loi_truc: "herb2",
  u_minh_chi: "herb2",
  xich_huyet_dang: "herb2",
  // herb3
  anh_tam_lien: "herb3",
  hoa_than_qua: "herb3",
  hon_nguyen_dao_chi: "herb3",
  hu_khong_hoa: "herb3",
  huyen_hoang_qua: "herb3",
  thai_duong_qua: "herb3",
  thien_ha_ngoc_lien: "herb3",
  van_nien_moc_linh: "herb3",
  xich_tinh_linh_chi: "herb3",
  // ore1 / ore2
  han_ngoc: "ore1",
  huyen_thiet: "ore1",
  linh_thach_khoang: "ore1",
  tinh_thiet: "ore1",
  xich_dong: "ore1",
  cuu_u_hoang_thach: "ore2",
  han_thiet: "ore2",
  huyen_bang_thach: "ore2",
  huyen_hoang_thach: "ore2",
  // beast1 / beast2
  yeu_cot: "beast1",
  yeu_dan: "beast1",
  yeu_thu_bi: "beast1",
  hoa_hinh_yeu_dan: "beast2",
  yeu_dan_kim: "beast2",
  yeu_hon_tinh: "beast2",
  yeu_vuong_cot: "beast2",
  // special1 / special2
  linh_moc_tam: "special1",
  linh_tuyen_thuy: "special1",
  dia_hoa_tinh: "special2",
  hau_tho_tinh: "special2",
  huyen_bang_tinh: "special2",
  loi_kich_moc: "special2",
  thien_hoa_tinh: "special2",
  thien_thuy_ngoc: "special2",
  tu_kim_sa: "special2",
};

const KNOWN_CLASS_KEY_RE = /^(?:herb|ore|beast|special|pill|talisman|artifact)\d+$/i;

/** Exact verified set of `assets/icons/trade_goods/*.png` basenames (zero 404 guarantee). */
const TRADE_GOOD_ICON_SET: ReadonlySet<string> = new Set([
  "anh_tam_lien", "bach_kim_hoa", "bang_tam_thao", "cuu_u_hoang_thach",
  "dia_hoa_tinh", "dia_nhu_sam", "han_ngoc", "han_suong_lien", "han_thiet",
  "hau_tho_linh_sam", "hau_tho_tinh", "hoa_hinh_yeu_dan", "hoa_linh_chi",
  "hoa_than_qua", "hoang_tinh_sam", "hon_nguyen_dao_chi", "hu_khong_hoa",
  "huyen_bang_thach", "huyen_bang_tinh", "huyen_hoang_qua", "huyen_hoang_thach",
  "huyen_thiet", "huyet_ngoc_qua", "kim_tuy_qua", "linh_moc_tam",
  "linh_thach_khoang", "linh_tuyen_thuy", "loi_kich_moc", "ngoc_tuy_chi",
  "ngung_khi_thao", "thai_duong_qua", "thanh_lo_truc", "thanh_phong_diep",
  "thanh_tam_lien", "thien_ha_ngoc_lien", "thien_hoa_tinh", "thien_thuy_ngoc",
  "thiet_tuyen_thao", "thuy_nguyet_lan", "tinh_thiet", "tu_kim_sa",
  "tu_loi_truc", "u_minh_chi", "van_nien_moc_linh", "xich_dong",
  "xich_huyet_dang", "xich_tinh_linh_chi", "yeu_cot", "yeu_dan",
  "yeu_dan_kim", "yeu_hon_tinh", "yeu_thu_bi", "yeu_vuong_cot",
]);

/** Locale-aware Market UI copy helper supporting `en`, `vi`, and `zh_CN`. */
export function trMarket(lang: UiLang, en: string, vi: string, zh?: string): string {
  return trUiText(lang, en, vi, zh, getWindowL10n());
}

/** Normalizes non-finite, `-0`, and rounding-to-`-0` numbers to clean `0`. */
export function normalizeMarketNumber(value: number, maxDigits = 0): number {
  if (!Number.isFinite(value)) return 0;
  const threshold = maxDigits > 0 ? 0.5 * 10 ** -maxDigits : 0.5;
  if (Math.abs(value) < threshold || Object.is(value, -0)) return 0;
  return value === 0 ? 0 : value;
}

/** Resolves the exact Rust `markets.classes` pool key accepted by `market_trade`. */
export function resolveMarketClassId(goodOrTemplateId: string, kind = "", grade = 0): string {
  const norm = goodOrTemplateId.trim().toLowerCase();
  if (KNOWN_CLASS_KEY_RE.test(norm)) {
    return norm;
  }
  const mapped = GOOD_TO_MARKET_CLASS[norm];
  if (mapped !== undefined) {
    return mapped;
  }
  const cat = inferGoodCategory(norm || kind);
  const k = kind.toLowerCase();
  const tier = Math.max(1, Math.trunc(grade) || 1);
  if (k.includes("talisman") || cat === "talisman") return `talisman${Math.min(4, tier)}`;
  if (k.includes("pill") || cat === "pill") return `pill${Math.min(5, tier)}`;
  if (k.includes("artifact") || cat === "artifact") return `artifact${Math.max(2, Math.min(6, tier))}`;
  if (k.includes("herb") || cat === "herb") return `herb${Math.min(3, tier)}`;
  if (k.includes("ore") || k.includes("material") || cat === "ore") return `ore${Math.min(2, tier)}`;
  if (k.includes("beast") || cat === "beast") return `beast${Math.min(2, tier)}`;
  return `special${Math.min(2, tier)}`;
}

/**
 * Computes real cross-market arbitrage opportunities across live regional spreads
 * (pairs where `hi.price_index - lo.price_index >= 0.08`), distinguishing ready
 * routes from liquidity-blocked pools.
 */
export function computeArbitrageSummary(spreads: readonly EconomySpreadDto[]): {
  readonly readyRoutes: number;
  readonly blockedRoutes: number;
} {
  let readyRoutes = 0;
  let blockedRoutes = 0;
  for (let i = 0; i < spreads.length; i += 1) {
    const a = spreads[i];
    if (a === undefined) continue;
    for (let j = i + 1; j < spreads.length; j += 1) {
      const b = spreads[j];
      if (b === undefined) continue;
      const diff = Math.abs(a.price_index - b.price_index);
      if (diff >= 0.08) {
        if (a.pool_balance_lt >= 200 && b.pool_balance_lt >= 200) readyRoutes += 1;
        else blockedRoutes += 1;
      }
    }
  }
  return { readyRoutes, blockedRoutes };
}

/** Extracts the sect ID from a market ID such as `mk:s1` -> `s1`. */
export function extractMarketSectId(marketId: string): string | null {
  const m = /^mk:(s\d+)$/i.exec(marketId.trim());
  return m !== null ? (m[1] ?? null) : null;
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
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

/** Classifies a trade good or crafted commodity class ID cleanly. */
export function inferGoodCategory(goodId: string): InferredGoodCategory {
  const g = goodId.toLowerCase();
  if (g.startsWith("talisman")) return "talisman";
  if (g.startsWith("pill")) return "pill";
  if (g.startsWith("artifact")) return "artifact";
  if (g.includes("yeu_") || g.startsWith("beast")) return "beast";
  if (
    g.includes("tuyen_thuy") || g.includes("hoa_tinh") || g.includes("bang_tinh") ||
    g.includes("tho_tinh") || g.includes("loi_kich") || g.includes("moc_tam") ||
    g === "thien_thuy_ngoc" || g === "tu_kim_sa" || g.startsWith("special")
  ) {
    return "special";
  }
  // Unambiguous ore tokens run BEFORE herb/word-boundary `hoa` matching so `linh_thach_khoang`,
  // `huyen_hoang_thach`, and `cuu_u_hoang_thach` classify as `"ore"` (never `"herb"`).
  if (
    g.includes("khoang") || g.includes("thach") || g.includes("quang") ||
    /(?:^|_)dong(?:$|_)/.test(g) || /(?:^|_)ngan(?:$|_)/.test(g) || g.startsWith("ore")
  ) {
    return "ore";
  }
  if (
    g.includes("thao") || g.includes("lien") || g.includes("linh_chi") ||
    g.includes("diep") || g.includes("lan") || g.includes("truc") ||
    g.includes("dang") || g.includes("qua") || /(?:^|_)hoa(?:$|_)/.test(g) ||
    /(?:^|_)sam(?:$|_)/.test(g) || /(?:^|_)chi(?:$|_)/.test(g) || g.startsWith("herb")
  ) {
    return "herb";
  }
  if (
    g.includes("thiet") || /(?:^|_)kim(?:$|_)/.test(g) ||
    /(?:^|_)ngoc(?:$|_)/.test(g) || /(?:^|_)sa(?:$|_)/.test(g)
  ) {
    return "ore";
  }
  return "herb";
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
  if (cat === "talisman") return "/assets/icons/items/talisman_pha_canh.png";
  if (cat === "pill") return "/assets/icons/items/pill_hoi_xuan_dan.png";
  if (cat === "artifact") return "/assets/icons/items/artifact_phi_kiem.png";
  if (cat === "ore") return "/assets/icons/trade_goods/class_ore1.png";
  if (cat === "beast") return "/assets/icons/trade_goods/class_beast1.png";
  if (cat === "special") return "/assets/icons/trade_goods/class_special1.png";
  return "/assets/icons/trade_goods/class_herb1.png";
}

/** Resolves a verified painted PNG icon URL for showcase / inventory items. */
export function resolveItemIconUrl(kind: string, name: string): string {
  const k = kind.toLowerCase();
  const n = name.toLowerCase();
  if (k.includes("cong_phap") || k.includes("manual") || k.includes("art")) return "/assets/icons/items/cong_phap_kim.png";
  if (k.includes("diagram") || k.includes("formation")) return "/assets/icons/items/diagram_manual.png";
  if (k.includes("pill") || k.includes("dan")) {
    return n.includes("truc") ? "/assets/icons/items/pill_truc_co_dan.png" : "/assets/icons/items/pill_hoi_xuan_dan.png";
  }
  if (k.includes("talisman") || k.includes("phu")) return "/assets/icons/items/talisman_pha_canh.png";
  if (k.includes("robe") || n.includes("bào") || n.includes("bao") || n.includes("robe")) return "/assets/icons/items/artifact_dao_bao.png";
  if (k.includes("herb")) return "/assets/icons/items/herb_ngung_khi_thao.png";
  if (k.includes("material")) return "/assets/icons/items/material_tinh_thiet.png";
  if (n.includes("tiêu") || n.includes("flute")) return "/assets/icons/items/artifact_tien_tieu.png";
  if (n.includes("nhẫn") || n.includes("ring")) return "/assets/icons/items/artifact_nhan.png";
  if (n.includes("bội") || n.includes("ngọc")) return "/assets/icons/items/artifact_ngoc_boi.png";
  return "/assets/icons/items/artifact_phi_kiem.png";
}

/** Converts live `MarketPriceDto` + `MarketShowcaseLotDto` arrays into unified UI listings. */
export function buildMarketListings(
  prices: readonly MarketPriceDto[],
  showcaseLots: readonly MarketShowcaseLotDto[],
  lang: UiLang,
): MarketListing[] {
  const out: MarketListing[] = [];

  for (const lot of showcaseLots) {
    const isArt = lot.kind === "cong_phap" || lot.kind === "diagram" || lot.kind === "manual";
    const cat: MarketListing["category"] = isArt
      ? "art"
      : lot.kind === "pill"
        ? "pill"
        : lot.kind === "talisman"
          ? "talisman"
          : lot.kind === "herb"
            ? "herb"
            : "gear";
    out.push({
      id: `show:${lot.item_id}`,
      source: "showcase",
      section: isArt ? "arts" : "gear",
      category: cat,
      name: lot.name,
      subtitle: `${formatMarketItemKind(lot.kind, lang)} · T${lot.grade}`,
      iconUrl: resolveItemIconUrl(lot.kind, lot.name),
      priceLt: lot.price_lt,
      priceIndex: 1.0,
      stock: 1,
      grade: lot.grade,
      unitWeight: lot.kind.toLowerCase() === "storage" ? 0 : 1,
      itemId: lot.item_id,
      kind: lot.kind,
      placeId: lot.place_id ?? null,
      placeName: lot.place_name ?? null,
    });
  }

  for (const quote of prices) {
    const inferredCat = inferGoodCategory(quote.good_id);
    const cat: MarketListing["category"] = inferredCat === "artifact" ? "gear" : inferredCat;
    const classId = resolveMarketClassId(quote.good_id, inferredCat, 0);
    const tierDigit = Number(classId.replace(/\D/g, "")) || 1;
    const tierIdx = Math.max(0, tierDigit - 1);
    const isClassKey = KNOWN_CLASS_KEY_RE.test(quote.good_id.trim());
    const subtitleTier = isClassKey ? tierDigit : tierIdx;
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
    });
  }

  return out;
}

/** Formats a multiplier price index (`1.00` = baseline) into a v1 warm-parchment delta badge. */
export function formatPriceDelta(priceIndex: number): {
  readonly label: string;
  readonly colorVar: string;
  readonly borderVar: string;
  readonly bgVar: string;
} {
  if (!Number.isFinite(priceIndex) || Math.abs(priceIndex - 1) < 0.005) {
    return {
      label: "● 0%",
      colorVar: "var(--ttd-ink-muted)",
      borderVar: "var(--ttd-parchment-border)",
      bgVar: "var(--ttd-parchment-recess)",
    };
  }
  const pct = Math.round((priceIndex - 1) * 100);
  if (pct > 0) {
    return {
      label: `▲ +${pct}%`,
      colorVar: "var(--ttd-delta-neg)",
      borderVar: "var(--ttd-delta-neg)",
      bgVar: "var(--ttd-parchment-card)",
    };
  }
  return {
    label: `▼ ${pct}%`,
    colorVar: "var(--ttd-delta-pos)",
    borderVar: "var(--ttd-delta-pos)",
    bgVar: "var(--ttd-delta-pos-bg)",
  };
}

/** Warm parchment square frame around painted commodity/item icons. */
export function marketIconSocketStyle(size: number): CSSProperties {
  return {
    width: size,
    height: size,
    flexShrink: 0,
    borderRadius: 3,
    border: "1px solid var(--ttd-sepia-line)",
    backgroundColor: "var(--ttd-lacquer-deep)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
  };
}

export const MARKET_LIST_ROW_STYLE: CSSProperties = {
  width: "100%",
  display: "flex",
  alignItems: "center",
  gap: 7,
  padding: "5px 6px",
  borderRadius: 3,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-light)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "inherit",
  fontSize: "var(--ttd-text-compact)",
  textAlign: "left",
  cursor: "pointer",
};
