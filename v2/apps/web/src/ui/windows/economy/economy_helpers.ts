/**
 * Verified trade-goods catalog (28 disk-verified icons) and tab definitions
 * for Continental Economy (`economy/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero synthetic charts.
 */

export type EconomyTabId = "overview" | "goods" | "sects" | "markets" | "arbitrage" | "auctions" | "trends";
export type GoodCategory = "all" | "herb" | "ore" | "beast" | "special";

export const ECONOMY_BANNER_URL = "/assets/art/ui_banners/observer_economy_header.png";
export const ECONOMY_ICON_URL = "/assets/icons/ui/win_economy.png";
export const ECONOMY_LT_URL = "/assets/icons/hud/res_linh_thach.png";
export const ECONOMY_TRADE_ICON = "/assets/icons/ui/medallion_trade_flow.png";

export const ECONOMY_TABS: ReadonlyArray<{
  readonly id: EconomyTabId;
  readonly en: string;
  readonly vi: string;
  readonly testId: string;
}> = [
  { id: "overview", en: "Overview", vi: "Tổng quan", testId: "economy-tab-overview" },
  { id: "goods", en: "Trade Goods", vi: "Hàng hóa", testId: "economy-tab-goods" },
  { id: "sects", en: "Sects & Treasuries", vi: "Tông môn", testId: "economy-tab-sects" },
  { id: "markets", en: "Markets", vi: "Phường thị", testId: "economy-tab-markets" },
  { id: "arbitrage", en: "Arbitrage", vi: "Chênh giá", testId: "economy-tab-arbitrage" },
  { id: "auctions", en: "Auctions", vi: "Đấu giá", testId: "economy-tab-auctions" },
  { id: "trends", en: "Snapshot", vi: "Thống kê", testId: "economy-tab-trends" },
];

export interface TradeGoodCatalogItem {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly category: Exclude<GoodCategory, "all">;
  readonly tier: number;
}

/** 28 verified trade goods matching real `assets/icons/trade_goods/<id>.png` files. */
export const TRADE_GOODS_CATALOG: readonly TradeGoodCatalogItem[] = [
  { id: "ngung_khi_thao", en: "Qi Condensing Grass", vi: "Ngưng Khí Thảo", category: "herb", tier: 1 },
  { id: "bang_tam_thao", en: "Ice Heart Herb", vi: "Băng Tâm Thảo", category: "herb", tier: 2 },
  { id: "thanh_tam_lien", en: "Clear Heart Lotus", vi: "Thanh Tâm Liên", category: "herb", tier: 2 },
  { id: "han_suong_lien", en: "Frost Dew Lotus", vi: "Hàn Sương Liên", category: "herb", tier: 3 },
  { id: "hoa_linh_chi", en: "Fire Spirit Lingzhi", vi: "Hỏa Linh Chi", category: "herb", tier: 2 },
  { id: "dia_nhu_sam", en: "Earth Milk Ginseng", vi: "Địa Nhũ Sâm", category: "herb", tier: 3 },
  { id: "hoang_tinh_sam", en: "Yellow Essence Ginseng", vi: "Hoàng Tinh Sâm", category: "herb", tier: 2 },
  { id: "thuy_nguyet_lan", en: "Water Moon Orchid", vi: "Thủy Nguyệt Lan", category: "herb", tier: 3 },
  { id: "xich_huyet_dang", en: "Crimson Blood Vine", vi: "Xích Huyết Đằng", category: "herb", tier: 3 },
  { id: "van_nien_moc_linh", en: "Ten-Millennia Wood", vi: "Vạn Niên Mộc Linh", category: "herb", tier: 4 },
  { id: "xich_dong", en: "Crimson Copper", vi: "Xích Đồng", category: "ore", tier: 1 },
  { id: "tinh_thiet", en: "Refined Iron", vi: "Tinh Thiết", category: "ore", tier: 1 },
  { id: "huyen_thiet", en: "Dark Iron", vi: "Huyền Thiết", category: "ore", tier: 2 },
  { id: "han_thiet", en: "Frost Iron", vi: "Hàn Thiết", category: "ore", tier: 2 },
  { id: "han_ngoc", en: "Cold Jade", vi: "Hàn Ngọc", category: "ore", tier: 2 },
  { id: "huyen_bang_thach", en: "Mystic Ice Stone", vi: "Huyền Băng Thạch", category: "ore", tier: 3 },
  { id: "tu_kim_sa", en: "Purple Gold Sand", vi: "Tử Kim Sa", category: "ore", tier: 3 },
  { id: "linh_thach_khoang", en: "Spirit Stone Ore", vi: "Linh Thạch Khoáng", category: "ore", tier: 1 },
  { id: "yeu_cot", en: "Beast Bone", vi: "Yêu Cốt", category: "beast", tier: 1 },
  { id: "yeu_dan", en: "Beast Core", vi: "Yêu Đan", category: "beast", tier: 2 },
  { id: "yeu_dan_kim", en: "Golden Beast Core", vi: "Yêu Đan Kim", category: "beast", tier: 3 },
  { id: "yeu_thu_bi", en: "Spirit Hide", vi: "Yêu Thú Bì", category: "beast", tier: 1 },
  { id: "yeu_hon_tinh", en: "Beast Soul Essence", vi: "Yêu Hồn Tinh", category: "beast", tier: 3 },
  { id: "yeu_vuong_cot", en: "Beast King Bone", vi: "Yêu Vương Cốt", category: "beast", tier: 4 },
  { id: "dia_hoa_tinh", en: "Earth Fire Essence", vi: "Địa Hỏa Tinh", category: "special", tier: 3 },
  { id: "thien_hoa_tinh", en: "Heaven Fire Essence", vi: "Thiên Hỏa Tinh", category: "special", tier: 4 },
  { id: "thien_thuy_ngoc", en: "Heaven Water Jade", vi: "Thiên Thủy Ngọc", category: "special", tier: 4 },
  { id: "loi_kich_moc", en: "Lightning-Struck Wood", vi: "Lôi Kích Mộc", category: "special", tier: 4 },
];
