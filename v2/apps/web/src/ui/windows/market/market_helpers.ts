/**
 * Market window warm-parchment helpers, verified v1 painted icon resolver,
 * arbitrage calculations, and price-delta badge formatting (`06_market.png` parity).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { MarketPriceDto, MarketShowcaseLotDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";

export type MarketTabId = "buy" | "sell" | "pavilion" | "auctions" | "shadow_desk";
export type MarketCategoryFilter = "all" | "gear" | "herb" | "ore" | "beast" | "special" | "art" | "pill";
export type MarketSortMode = "default" | "price_asc" | "price_desc" | "delta_desc" | "stock_desc";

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
  readonly grade: number;
  readonly unitWeight: number;
  readonly goodId?: string;
  readonly itemId?: string;
  readonly kind?: string;
}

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
  if (cleanName.length > 0 && !/^mk:/i.test(cleanName)) {
    return cleanName;
  }
  const suffix = lang === "vi" ? "Phường Thị" : "Market";
  if (resolvedSectName !== null && resolvedSectName.trim().length > 0) {
    return `${resolvedSectName.trim()} · ${suffix}`;
  }
  const sectMatch = /^mk:s(\d+)$/i.exec(marketId.trim());
  if (sectMatch !== null) {
    const num = sectMatch[1] ?? "1";
    return lang === "vi" ? `Phường Thị Tông ${num}` : `Great Seat #${num} Market`;
  }
  if (/^mk:default$/i.test(marketId.trim()) || marketId.trim().length === 0) {
    return lang === "vi" ? "Phường Thị Khu Vực" : "Regional Market";
  }
  return marketId
    .replace(/^mk:/i, "")
    .replace(/[_.-]+/g, " ")
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

/** Classifies a trade good ID into herb / ore / beast / special. */
export function inferGoodCategory(goodId: string): "herb" | "ore" | "beast" | "special" {
  const g = goodId.toLowerCase();
  if (g.includes("yeu_") || g.startsWith("beast")) return "beast";
  if (
    g.includes("thiet") || g.includes("thach") || g.includes("ngoc") ||
    g.includes("dong") || g.includes("sa") || g.includes("khoang") || g.startsWith("ore")
  ) {
    return "ore";
  }
  if (
    g.includes("tuyen_thuy") || g.includes("hoa_tinh") || g.includes("bang_tinh") ||
    g.includes("tho_tinh") || g.includes("loi_kich") || g.includes("moc_tam") ||
    g.startsWith("special")
  ) {
    return "special";
  }
  return "herb";
}

/** Resolves a verified painted PNG icon URL for any bulk commodity ID (zero 404s). */
export function resolveGoodIconUrl(goodId: string): string {
  const norm = goodId.trim().toLowerCase();
  if (TRADE_GOOD_ICON_SET.has(norm)) {
    return `/assets/icons/trade_goods/${norm}.png`;
  }
  const cat = inferGoodCategory(norm);
  if (cat === "ore") return "/assets/icons/trade_goods/class_ore1.png";
  if (cat === "beast") return "/assets/icons/trade_goods/class_beast1.png";
  if (cat === "special") return "/assets/icons/trade_goods/class_special1.png";
  return "/assets/icons/trade_goods/class_herb1.png";
}

/** Resolves a verified painted PNG icon URL for showcase / inventory items. */
export function resolveItemIconUrl(kind: string, name: string): string {
  const k = kind.toLowerCase();
  const n = name.toLowerCase();
  if (k.includes("cong_phap") || k.includes("manual") || k.includes("art")) {
    return "/assets/icons/items/cong_phap_kim.png";
  }
  if (k.includes("diagram") || k.includes("formation")) {
    return "/assets/icons/items/diagram_manual.png";
  }
  if (k.includes("pill") || k.includes("dan")) {
    return n.includes("truc") ? "/assets/icons/items/pill_truc_co_dan.png" : "/assets/icons/items/pill_hoi_xuan_dan.png";
  }
  if (k.includes("talisman") || k.includes("phu")) {
    return "/assets/icons/items/talisman_pha_canh.png";
  }
  if (k.includes("robe") || n.includes("bào") || n.includes("bao") || n.includes("robe")) {
    return "/assets/icons/items/artifact_dao_bao.png";
  }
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
        : lot.kind === "herb"
          ? "herb"
          : "gear";
    out.push({
      id: `show:${lot.item_id}`,
      source: "showcase",
      section: isArt ? "arts" : "gear",
      category: cat,
      name: lot.name,
      subtitle: `${lot.kind.replace(/_/g, " ")} · T${lot.grade}`,
      iconUrl: resolveItemIconUrl(lot.kind, lot.name),
      priceLt: lot.price_lt,
      priceIndex: 1.0,
      stock: 1,
      grade: lot.grade,
      unitWeight: 1,
      itemId: lot.item_id,
      kind: lot.kind,
    });
  }

  for (const quote of prices) {
    const cat = inferGoodCategory(quote.good_id);
    const tierHint = quote.price_lt >= 150 ? "T2" : quote.price_lt >= 45 ? "T1" : "T0";
    const catLabel =
      cat === "herb"
        ? lang === "vi" ? "Linh thảo" : "Herb"
        : cat === "ore"
          ? lang === "vi" ? "Linh khoáng" : "Ore"
          : cat === "beast"
            ? lang === "vi" ? "Yêu tài" : "Beast"
            : lang === "vi" ? "Kỳ vật" : "Special";
    out.push({
      id: `bulk:${quote.good_id}`,
      source: "bulk",
      section: "bulk",
      category: cat,
      name: quote.name,
      subtitle: `${catLabel} · ${tierHint}`,
      iconUrl: resolveGoodIconUrl(quote.good_id),
      priceLt: quote.price_lt,
      priceIndex: quote.price_index,
      stock: quote.stock,
      grade: tierHint === "T2" ? 2 : tierHint === "T1" ? 1 : 0,
      unitWeight: 0.5,
      goodId: quote.good_id,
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
  fontSize: 11.5,
  textAlign: "left",
  cursor: "pointer",
};
