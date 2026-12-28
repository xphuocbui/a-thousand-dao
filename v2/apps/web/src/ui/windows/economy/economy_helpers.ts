/**
 * Complete verified trade-goods catalog (ALL 53 goods matching `items_herbs.json`,
 * `items_materials.json`, and `market_helpers.ts`) and 8-tab definitions (including
 * `Wonders & Cycles`) for Continental Economy (`economy/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero synthetic charts.
 */

import type { UiLang } from "../../components/panel_styles.js";
import { uiText } from "../../components/panel_styles.js";

export type EconomyTabId =
  | "overview"
  | "goods"
  | "sects"
  | "markets"
  | "arbitrage"
  | "auctions"
  | "wonders"
  | "trends";
export type GoodCategory = "all" | "herb" | "ore" | "beast" | "special";
export type EconomyGoodSortKey = "tier" | "price" | "delta" | "name";

/** Kept exported for legacy contract checks (`v1_migrated_ui_market_and_economy.test.ts`). */
export const ECONOMY_BANNER_URL = "/assets/art/ui_banners/observer_economy_header.png";
export const ECONOMY_ICON_URL = "/assets/icons/ui/win_economy.png";
export const ECONOMY_LT_URL = "/assets/icons/hud/res_linh_thach.png";
export const ECONOMY_TRADE_ICON = "/assets/icons/ui/medallion_trade_flow.png";
export const ECONOMY_MARKET_ICON = "/assets/icons/ui/bubble_market.png";
export const ECONOMY_SPECIALTY_ICON = "/assets/icons/ui/badge_star_dao.png";
export const ECONOMY_ACCESS_ICON = "/assets/icons/ui/prov_access.png";

export const ECONOMY_CLASS_ICON_BY_CAT: Readonly<Record<GoodCategory, string>> = {
  all: "/assets/icons/ui/win_economy.png",
  herb: "/assets/icons/trade_goods/class_herb1.png",
  ore: "/assets/icons/trade_goods/class_ore1.png",
  beast: "/assets/icons/trade_goods/class_beast1.png",
  special: "/assets/icons/trade_goods/class_special1.png",
};

const TRADE_GOOD_CLASS_BUCKET_RE = /^(herb[1-3]|ore[12]|beast[12]|special[12])$/;

/**
 * Resolves a trade-good ID or class/tier bucket (`herb1`, `ore2`, `class_herb1`, etc.)
 * to its `/assets/icons/trade_goods/*.png` icon URL.
 */
export function resolveTradeGoodIconUrl(goodId: string): string {
  const id = goodId.trim();
  if (id.length === 0) return ECONOMY_ICON_URL;
  if (id.startsWith("class_")) return `/assets/icons/trade_goods/${id}.png`;
  if (TRADE_GOOD_CLASS_BUCKET_RE.test(id)) return `/assets/icons/trade_goods/class_${id}.png`;
  return `/assets/icons/trade_goods/${id}.png`;
}

export const ECONOMY_TABS: ReadonlyArray<{
  readonly id: EconomyTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly testId: string;
  readonly icon: string;
}> = [
  { id: "overview", en: "Overview", vi: "Tổng quan", zh: "总览", testId: "economy-tab-overview", icon: "/assets/icons/ui/win_economy.png" },
  { id: "goods", en: "Trade Goods", vi: "Hàng hóa", zh: "货品", testId: "economy-tab-goods", icon: "/assets/icons/ui/medallion_trade_flow.png" },
  { id: "sects", en: "Sects & Treasuries", vi: "Tông môn", zh: "宗门库藏", testId: "economy-tab-sects", icon: "/assets/icons/ui/win_sect.png" },
  { id: "markets", en: "Markets", vi: "Phường thị", zh: "坊市", testId: "economy-tab-markets", icon: "/assets/icons/ui/bubble_market.png" },
  { id: "arbitrage", en: "Arbitrage", vi: "Chênh giá", zh: "套利", testId: "economy-tab-arbitrage", icon: "/assets/icons/ui/badge_star_dao.png" },
  { id: "auctions", en: "Auctions", vi: "Đấu giá", zh: "拍卖", testId: "economy-tab-auctions", icon: "/assets/icons/ui/medallion_auction_bell.png" },
  { id: "wonders", en: "Wonders & Cycles", vi: "Kỳ quan & Chu kỳ", zh: "奇观与周期", testId: "economy-tab-wonders", icon: "/assets/icons/ui/bubble_work.png" },
  { id: "trends", en: "Snapshot", vi: "Thống kê", zh: "快照", testId: "economy-tab-trends", icon: "/assets/icons/ui/win_rankings.png" },
];

/** Formats the dynamic v1 header title (`World Economy · <Tab>` or with `· Year <Y>` when known). */
export function formatEconomyDynamicTitle(tab: EconomyTabId, lang: UiLang, year?: number | null): string {
  const spec = ECONOMY_TABS.find((t) => t.id === tab) ?? ECONOMY_TABS[1] ?? ECONOMY_TABS[0];
  const base = uiText(lang, "World Economy", "Kinh Tế Thế Giới", "天下经济");
  const tabLabel = spec !== undefined ? uiText(lang, spec.en, spec.vi, spec.zh) : "";
  const parts = [base];
  if (tabLabel.length > 0) parts.push(tabLabel);
  if (typeof year === "number" && Number.isFinite(year) && year > 0) {
    parts.push(uiText(lang, `Year ${Math.trunc(year)}`, `Năm ${Math.trunc(year)}`, `${Math.trunc(year)}年`));
  }
  return parts.join(" · ");
}

export interface EconomyRegionalGoodQuote {
  readonly marketId: string;
  readonly marketLabel: string;
  readonly priceLt: number;
  readonly priceIndex: number;
  readonly stock: number;
  readonly baseValueLt: number;
}

export interface AggregatedGoodQuote {
  readonly goodId: string;
  readonly name: string;
  readonly baseValueLt: number;
  readonly avgPriceLt: number;
  readonly minPriceLt: number;
  readonly maxPriceLt: number;
  readonly avgPriceIndex: number;
  readonly minPriceIndex: number;
  readonly maxPriceIndex: number;
  readonly totalStock: number;
  readonly maxBuyQty: number;
  readonly marketCount: number;
  readonly regionalQuotes: readonly EconomyRegionalGoodQuote[];
}

export interface ConservationBucketSummary {
  readonly sectTreasuryLt: number;
  readonly marketPoolLt: number;
  readonly privateNpcLt: number;
  readonly playerLt: number;
  readonly grandTotalLt: number;
  readonly sectSharePct: number;
  readonly marketSharePct: number;
  readonly privateSharePct: number;
  readonly playerSharePct: number;
}

/** Computes multi-bucket MoneyLedger conservation shares from live economy totals. */
export function computeConservationBuckets(
  totalMoneyM: number,
  playerBalance: number,
  sectTreasuries: readonly { readonly treasury_lt: number }[],
  spreads: readonly { readonly pool_balance_lt: number }[],
): ConservationBucketSummary {
  const safeM = Number.isFinite(totalMoneyM) && totalMoneyM > 0 ? totalMoneyM : 0;
  const playerLt = Number.isFinite(playerBalance) && playerBalance > 0 ? playerBalance : 0;
  let sectRaw = 0;
  for (const st of sectTreasuries) {
    if (Number.isFinite(st.treasury_lt) && st.treasury_lt > 0) sectRaw += st.treasury_lt;
  }
  let marketRaw = 0;
  for (const sp of spreads) {
    if (Number.isFinite(sp.pool_balance_lt) && sp.pool_balance_lt > 0) marketRaw += sp.pool_balance_lt;
  }
  const sectTreasuryLt = Math.min(safeM, sectRaw);
  const marketPoolLt = Math.min(Math.max(0, safeM - sectTreasuryLt), marketRaw);
  const privateNpcLt = Math.max(0, safeM - sectTreasuryLt - marketPoolLt);
  const grandTotalLt = Math.max(1, sectTreasuryLt + marketPoolLt + privateNpcLt + playerLt);
  return {
    sectTreasuryLt,
    marketPoolLt,
    privateNpcLt,
    playerLt,
    grandTotalLt,
    sectSharePct: (sectTreasuryLt / grandTotalLt) * 100,
    marketSharePct: (marketPoolLt / grandTotalLt) * 100,
    privateSharePct: (privateNpcLt / grandTotalLt) * 100,
    playerSharePct: (playerLt / grandTotalLt) * 100,
  };
}

/** True when a catalog good belongs to core crafting inputs (Herbs, Ore, Beast materials). */
export function isCraftTradeGood(category: Exclude<GoodCategory, "all">): boolean {
  return category === "herb" || category === "ore" || category === "beast";
}

export interface TradeGoodCatalogItem {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly category: Exclude<GoodCategory, "all">;
  readonly tier: number;
}

/** ALL 53 trade goods aligned 1:1 with `items_herbs.json` (28) + `items_materials.json` (25) rarities. */
export const TRADE_GOODS_CATALOG: readonly TradeGoodCatalogItem[] = [
  { id: "ngung_khi_thao", en: "Qi Condensing Grass", vi: "Ngưng Khí Thảo", zh: "凝气草", category: "herb", tier: 1 },
  { id: "thiet_tuyen_thao", en: "Iron Wire Grass", vi: "Thiết Tuyến Thảo", zh: "铁线草", category: "herb", tier: 1 },
  { id: "thanh_tam_lien", en: "Clear Heart Lotus", vi: "Thanh Tâm Liên", zh: "清心莲", category: "herb", tier: 1 },
  { id: "hoa_linh_chi", en: "Fire Spirit Lingzhi", vi: "Hỏa Linh Chi", zh: "火灵芝", category: "herb", tier: 2 },
  { id: "hoang_tinh_sam", en: "Yellow Essence Ginseng", vi: "Hoàng Tinh Sâm", zh: "黄精参", category: "herb", tier: 2 },
  { id: "bach_kim_hoa", en: "White Gold Flower", vi: "Bạch Kim Hoa", zh: "白金花", category: "herb", tier: 2 },
  { id: "thanh_lo_truc", en: "Clear Dew Bamboo", vi: "Thanh Lộ Trúc", zh: "清露竹", category: "herb", tier: 2 },
  { id: "xich_huyet_dang", en: "Crimson Blood Vine", vi: "Xích Huyết Đằng", zh: "赤血藤", category: "herb", tier: 3 },
  { id: "bang_tam_thao", en: "Ice Heart Herb", vi: "Băng Tâm Thảo", zh: "冰心草", category: "herb", tier: 3 },
  { id: "tu_loi_truc", en: "Purple Thunder Bamboo", vi: "Tử Lôi Trúc", zh: "紫雷竹", category: "herb", tier: 3 },
  { id: "thanh_phong_diep", en: "Clear Wind Leaf", vi: "Thanh Phong Diệp", zh: "清风叶", category: "herb", tier: 3 },
  { id: "u_minh_chi", en: "Nether Lingzhi", vi: "U Minh Chi", zh: "幽冥芝", category: "herb", tier: 3 },
  { id: "dia_nhu_sam", en: "Earth Milk Ginseng", vi: "Địa Nhũ Sâm", zh: "地乳参", category: "herb", tier: 3 },
  { id: "kim_tuy_qua", en: "Gold Marrow Fruit", vi: "Kim Tủy Quả", zh: "金髓果", category: "herb", tier: 4 },
  { id: "han_suong_lien", en: "Frost Dew Lotus", vi: "Hàn Sương Liên", zh: "寒霜莲", category: "herb", tier: 4 },
  { id: "huyet_ngoc_qua", en: "Blood Jade Fruit", vi: "Huyết Ngọc Quả", zh: "血玉果", category: "herb", tier: 4 },
  { id: "ngoc_tuy_chi", en: "Jade Marrow Lingzhi", vi: "Ngọc Tủy Chi", zh: "玉髓芝", category: "herb", tier: 4 },
  { id: "hau_tho_linh_sam", en: "Thick Earth Ginseng", vi: "Hậu Thổ Linh Sâm", zh: "厚土灵参", category: "herb", tier: 4 },
  { id: "thuy_nguyet_lan", en: "Water Moon Orchid", vi: "Thủy Nguyệt Lan", zh: "水月兰", category: "herb", tier: 4 },
  { id: "van_nien_moc_linh", en: "Ten-Millennia Wood", vi: "Vạn Niên Mộc Linh", zh: "万年木灵", category: "herb", tier: 5 },
  { id: "anh_tam_lien", en: "Infant Heart Lotus", vi: "Anh Tâm Liên", zh: "婴心莲", category: "herb", tier: 5 },
  { id: "thai_duong_qua", en: "Sun Yang Fruit", vi: "Thái Dương Quả", zh: "太阳果", category: "herb", tier: 5 },
  { id: "hu_khong_hoa", en: "Void Flower", vi: "Hư Không Hoa", zh: "虚空花", category: "herb", tier: 5 },
  { id: "huyen_hoang_qua", en: "Profound Yellow Fruit", vi: "Huyền Hoàng Quả", zh: "玄黄果", category: "herb", tier: 5 },
  { id: "xich_tinh_linh_chi", en: "Crimson Star Lingzhi", vi: "Xích Tinh Linh Chi", zh: "赤星灵芝", category: "herb", tier: 5 },
  { id: "hoa_than_qua", en: "Deity Transformation Fruit", vi: "Hóa Thần Quả", zh: "化神果", category: "herb", tier: 6 },
  { id: "hon_nguyen_dao_chi", en: "Primordial Dao Lingzhi", vi: "Hỗn Nguyên Đạo Chi", zh: "混元道芝", category: "herb", tier: 6 },
  { id: "thien_ha_ngoc_lien", en: "Milky Way Jade Lotus", vi: "Thiên Hà Ngọc Liên", zh: "天河玉莲", category: "herb", tier: 6 },
  { id: "linh_thach_khoang", en: "Spirit Stone Ore", vi: "Linh Thạch Khoáng", zh: "灵石矿", category: "ore", tier: 1 },
  { id: "tinh_thiet", en: "Refined Iron", vi: "Tinh Thiết", zh: "精铁", category: "ore", tier: 1 },
  { id: "han_ngoc", en: "Cold Jade", vi: "Hàn Ngọc", zh: "寒玉", category: "ore", tier: 2 },
  { id: "xich_dong", en: "Crimson Copper", vi: "Xích Đồng", zh: "赤铜", category: "ore", tier: 2 },
  { id: "huyen_thiet", en: "Dark Iron", vi: "Huyền Thiết", zh: "玄铁", category: "ore", tier: 2 },
  { id: "han_thiet", en: "Frost Iron", vi: "Hàn Thiết", zh: "寒铁", category: "ore", tier: 3 },
  { id: "huyen_bang_thach", en: "Mystic Ice Stone", vi: "Huyền Băng Thạch", zh: "玄冰石", category: "ore", tier: 3 },
  { id: "huyen_hoang_thach", en: "Profound Yellow Stone", vi: "Huyền Hoàng Thạch", zh: "玄黄石", category: "ore", tier: 3 },
  { id: "cuu_u_hoang_thach", en: "Nine Nether Stone", vi: "Cửu U Hoàng Thạch", zh: "九幽黄石", category: "ore", tier: 4 },
  { id: "yeu_cot", en: "Beast Bone", vi: "Yêu Cốt", zh: "妖骨", category: "beast", tier: 1 },
  { id: "yeu_thu_bi", en: "Spirit Hide", vi: "Yêu Thú Bì", zh: "妖兽皮", category: "beast", tier: 1 },
  { id: "yeu_dan", en: "Beast Core", vi: "Yêu Đan", zh: "妖丹", category: "beast", tier: 2 },
  { id: "yeu_dan_kim", en: "Golden Beast Core", vi: "Kim Yêu Đan", zh: "金妖丹", category: "beast", tier: 3 },
  { id: "yeu_vuong_cot", en: "Beast King Bone", vi: "Yêu Vương Cốt", zh: "妖王骨", category: "beast", tier: 3 },
  { id: "hoa_hinh_yeu_dan", en: "Shapeshift Beast Core", vi: "Hóa Hình Yêu Đan", zh: "化形妖丹", category: "beast", tier: 4 },
  { id: "yeu_hon_tinh", en: "Beast Soul Essence", vi: "Yêu Hồn Tinh", zh: "妖魂精", category: "beast", tier: 4 },
  { id: "linh_tuyen_thuy", en: "Spirit Spring Water", vi: "Linh Tuyền Thủy", zh: "灵泉水", category: "special", tier: 1 },
  { id: "linh_moc_tam", en: "Spirit Wood Heart", vi: "Linh Mộc Tâm", zh: "灵木心", category: "special", tier: 3 },
  { id: "dia_hoa_tinh", en: "Earth Fire Essence", vi: "Địa Hỏa Tinh", zh: "地火精", category: "special", tier: 3 },
  { id: "tu_kim_sa", en: "Purple Gold Sand", vi: "Tử Kim Sa", zh: "紫金砂", category: "special", tier: 4 },
  { id: "loi_kich_moc", en: "Lightning-Struck Wood", vi: "Lôi Kích Mộc", zh: "雷击木", category: "special", tier: 4 },
  { id: "thien_hoa_tinh", en: "Heaven Fire Essence", vi: "Thiên Hỏa Tinh", zh: "天火精", category: "special", tier: 4 },
  { id: "thien_thuy_ngoc", en: "Heaven Water Jade", vi: "Thiên Thủy Ngọc", zh: "天水玉", category: "special", tier: 4 },
  { id: "huyen_bang_tinh", en: "Mystic Ice Essence", vi: "Huyền Băng Tinh", zh: "玄冰精", category: "special", tier: 4 },
  { id: "hau_tho_tinh", en: "Thick Earth Essence", vi: "Hậu Thổ Tinh", zh: "厚土精", category: "special", tier: 4 },
];
