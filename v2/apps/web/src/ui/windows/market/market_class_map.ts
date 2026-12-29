/**
 * Extracted Market v1 10-slot category ordering, Rust `markets.classes` pool map,
 * verified trade-good cutout basename set, and rarity token helpers (`V12`).
 *
 * Keeps `market_helpers.ts` strictly `<= 600` LOC with zero raw `#hex` literals.
 */

export type MarketV1GroupKey =
  | "artifact"
  | "cong_phap"
  | "diagram_manual"
  | "pill"
  | "treasure"
  | "talisman"
  | "beast_egg"
  | "insect_brood"
  | "herb"
  | "material";

export interface MarketV1GroupSpec {
  readonly key: MarketV1GroupKey;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}

/** Exact v1 10-slot `CATEGORY_ORDER` from `market_window.gd:33-44`. */
export const MARKET_CATEGORY_ORDER: readonly MarketV1GroupSpec[] = [
  { key: "artifact", en: "GEAR", vi: "PHÁP BẢO", zh: "法宝", icon: "/assets/icons/ui/badge_combat_jian.png" },
  { key: "cong_phap", en: "ARTS", vi: "CÔNG PHÁP", zh: "功法", icon: "/assets/icons/items/cong_phap_kim.png" },
  { key: "diagram_manual", en: "DIAGRAMS", vi: "TRẬN ĐỒ", zh: "阵图", icon: "/assets/icons/items/diagram_manual.png" },
  { key: "pill", en: "PILLS", vi: "ĐAN DƯỢC", zh: "丹药", icon: "/assets/icons/items/pill_hoi_xuan_dan.png" },
  { key: "treasure", en: "TREASURES", vi: "BẢO VẬT", zh: "天材地宝", icon: "/assets/icons/items/treasure_dao_an.png" },
  { key: "talisman", en: "TALISMANS", vi: "PHÙ LỤC", zh: "符箓", icon: "/assets/icons/items/talisman_pha_canh.png" },
  { key: "beast_egg", en: "BEAST EGGS", vi: "LINH THÚ", zh: "灵兽卵", icon: "/assets/icons/trade_goods/class_beast1.png" },
  { key: "insect_brood", en: "INSECT BROODS", vi: "CỔ TRÙNG", zh: "灵虫", icon: "/assets/icons/insects/thiet_khai.png" },
  { key: "herb", en: "HERBS", vi: "LINH THẢO", zh: "灵草", icon: "/assets/icons/trade_goods/class_herb1.png" },
  { key: "material", en: "MATERIALS", vi: "LINH TÀI", zh: "灵材", icon: "/assets/icons/trade_goods/class_ore1.png" },
];

/** Exact v1 sub-kind fold map (`market_window.gd:33-44`). */
export const SUB_KIND_FOLD: Readonly<Record<string, MarketV1GroupKey>> = {
  artifact: "artifact",
  artifact_blueprint: "artifact",
  weapon: "artifact",
  armor: "artifact",
  robe: "artifact",
  accessory: "artifact",
  gear: "artifact",
  cong_phap: "cong_phap",
  manual: "cong_phap",
  art: "cong_phap",
  arts: "cong_phap",
  diagram: "diagram_manual",
  diagram_manual: "diagram_manual",
  formation: "diagram_manual",
  pill: "pill",
  treasure: "treasure",
  storage: "treasure",
  relic: "treasure",
  talisman: "talisman",
  talisman_pattern: "talisman",
  phu_bao: "talisman",
  beast_egg: "beast_egg",
  egg: "beast_egg",
  insect_brood: "insect_brood",
  insect: "insect_brood",
  herb: "herb",
  material: "material",
  ore: "material",
  beast: "material",
  special: "material",
};

/** Resolves any item kind or inferred good category into v1's 10-slot `MarketV1GroupKey`. */
export function resolveV1MarketGroup(kindOrCategory: string, goodId = ""): MarketV1GroupKey {
  const k = kindOrCategory.trim().toLowerCase();
  const direct = SUB_KIND_FOLD[k];
  if (direct !== undefined) return direct;
  const g = goodId.trim().toLowerCase();
  if (k.includes("diagram") || k.includes("formation")) return "diagram_manual";
  if (k.includes("cong_phap") || k.includes("manual")) return "cong_phap";
  if (k.includes("talisman") || k.includes("phu_bao")) return "talisman";
  if (k.includes("pill")) return "pill";
  if (k.includes("insect")) return "insect_brood";
  if (k.includes("egg")) return "beast_egg";
  if (k.includes("storage") || k.includes("treasure") || k.includes("relic")) return "treasure";
  if (k.includes("artifact") || k.includes("gear")) return "artifact";
  if (k.includes("herb") || g.startsWith("herb")) return "herb";
  return "material";
}

/** True for raw trade goods rendered as transparent backgroundless cutouts directly on parchment (`MKT-02`). */
export function isRawCutoutGroup(group: MarketV1GroupKey): boolean {
  return group === "herb" || group === "material";
}

/** Rarity wood-socket border CSS var (`--ttd-rarity-wood-0..5`, `IC-W20-01`). */
export function marketRarityWoodVar(rarity: number): string {
  const idx = Math.max(0, Math.min(5, Math.trunc(Number.isFinite(rarity) ? rarity : 0)));
  return `var(--ttd-rarity-wood-${idx})`;
}

/** Rarity paper left-bar CSS var for transparent raw cutouts (`--ttd-rarity-bar-0..5`). */
export function marketRarityPaperBarVar(rarity: number): string {
  const idx = Math.max(0, Math.min(5, Math.trunc(Number.isFinite(rarity) ? rarity : 0)));
  return `var(--ttd-rarity-bar-${idx})`;
}

/** Rarity ink text CSS var on warm parchment (`--ttd-rarity-0..5`). */
export function marketRarityInkVar(rarity: number): string {
  const idx = Math.max(0, Math.min(5, Math.trunc(Number.isFinite(rarity) ? rarity : 0)));
  return `var(--ttd-rarity-${idx})`;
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

/** Exact verified set of `assets/icons/trade_goods/*.png` basenames (zero 404 guarantee). */
export const TRADE_GOOD_ICON_SET: ReadonlySet<string> = new Set([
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

const GROUP_RANK: ReadonlyMap<MarketV1GroupKey, number> = new Map(
  MARKET_CATEGORY_ORDER.map((spec, idx) => [spec.key, idx]),
);

export type InferredGoodCategory = "herb" | "ore" | "beast" | "special" | "pill" | "talisman" | "artifact";
const KNOWN_CLASS_KEY_RE = /^(?:herb|ore|beast|special|pill|talisman|artifact)\d+$/i;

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
  ) return "special";
  if (
    g.includes("khoang") || g.includes("thach") || g.includes("quang") ||
    /(?:^|_)dong(?:$|_)/.test(g) || /(?:^|_)ngan(?:$|_)/.test(g) || g.startsWith("ore")
  ) return "ore";
  if (
    g.includes("thao") || g.includes("lien") || g.includes("linh_chi") ||
    g.includes("diep") || g.includes("lan") || g.includes("truc") ||
    g.includes("dang") || g.includes("qua") || /(?:^|_)hoa(?:$|_)/.test(g) ||
    /(?:^|_)sam(?:$|_)/.test(g) || /(?:^|_)chi(?:$|_)/.test(g) || g.startsWith("herb")
  ) return "herb";
  if (
    g.includes("thiet") || /(?:^|_)kim(?:$|_)/.test(g) ||
    /(?:^|_)ngoc(?:$|_)/.test(g) || /(?:^|_)sa(?:$|_)/.test(g)
  ) return "ore";
  return "herb";
}

/** Resolves the exact Rust `markets.classes` pool key accepted by `market_trade`. */
export function resolveMarketClassId(goodOrTemplateId: string, kind = "", grade = 0): string {
  const norm = goodOrTemplateId.trim().toLowerCase();
  if (norm === "linh_thach_khoang") return "";
  if (KNOWN_CLASS_KEY_RE.test(norm)) return norm;
  const mapped = GOOD_TO_MARKET_CLASS[norm];
  if (mapped !== undefined) return mapped;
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

/** Extracts the sect ID from a market ID such as `mk:s1` -> `s1`. */
export function extractMarketSectId(marketId: string): string | null {
  const m = /^mk:(s\d+)$/i.exec(marketId.trim());
  return m !== null ? (m[1] ?? null) : null;
}

/**
 * Computes real cross-market arbitrage opportunities across live regional spreads
 * (pairs where `hi.price_index - lo.price_index >= 0.08`), distinguishing ready
 * routes from liquidity-blocked pools.
 */
export function computeArbitrageSummary(spreads: readonly { readonly price_index: number; readonly pool_balance_lt: number }[]): {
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
      if (Math.abs(a.price_index - b.price_index) >= 0.08) {
        if (a.pool_balance_lt >= 200 && b.pool_balance_lt >= 200) readyRoutes += 1;
        else blockedRoutes += 1;
      }
    }
  }
  return { readyRoutes, blockedRoutes };
}

/**
 * Orders listings strictly in rendered `MARKET_CATEGORY_ORDER` sequence while
 * preserving within-group relative ordering (`W21-10-05`).
 */
export function orderListingsByCategory<T extends { readonly v1Group: MarketV1GroupKey }>(
  listings: readonly T[],
): T[] {
  return [...listings].sort((a, b) => {
    const ra = GROUP_RANK.get(a.v1Group) ?? 99;
    const rb = GROUP_RANK.get(b.v1Group) ?? 99;
    return ra - rb;
  });
}
