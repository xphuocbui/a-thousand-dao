/**
 * Category metadata, medallion icons, season emblems, and safe helpers
 * for the Song-Ming Imperial Gazette / World Chronicle (`news`).
 */

export interface NewsCategorySpec {
  readonly id: string;
  readonly queryCategory: string | null;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
}

export const NEWS_CATEGORIES: readonly NewsCategorySpec[] = [
  { id: "all", queryCategory: null, en: "All", vi: "Tất cả", zh: "全部", iconUrl: "/assets/icons/ui/medallion_world_happenings.png" },
  { id: "personal", queryCategory: "personal", en: "Personal", vi: "Cá nhân", zh: "个人", iconUrl: "/assets/icons/ui/win_character.png" },
  { id: "war", queryCategory: "war", en: "Wars & Politics", vi: "Chiến sự", zh: "战事", iconUrl: "/assets/icons/ui/medallion_battle_clash.png" },
  { id: "breakthrough", queryCategory: "breakthrough", en: "Breakthroughs", vi: "Đột phá", zh: "突破", iconUrl: "/assets/icons/ui/medallion_breakthrough.png" },
  { id: "auction", queryCategory: "auction", en: "Auctions & Trade", vi: "Đấu giá", zh: "拍卖", iconUrl: "/assets/icons/ui/medallion_auction_bell.png" },
  { id: "sects", queryCategory: "sects", en: "Sects", vi: "Tông môn", zh: "宗门", iconUrl: "/assets/icons/ui/medallion_sect_politics.png" },
  { id: "cast", queryCategory: "cast", en: "Cast Life", vi: "Nhân sinh", zh: "人物", iconUrl: "/assets/icons/ui/badge_cat_bond.png" },
  { id: "eras", queryCategory: "eras", en: "Eras", vi: "Kỷ nguyên", zh: "纪元", iconUrl: "/assets/icons/ui/badge_cat_era.png" },
  { id: "chronicles", queryCategory: "chronicles", en: "Chronicles", vi: "Biên niên", zh: "编年", iconUrl: "/assets/icons/ui/badge_biography_scroll.png" },
];

/** Formats an entity link fallback label without exposing raw internal IDs (`p123`, `s1`, `l5`, `v2`, `RC15-8C-P3-01`). */
export function formatNewsEntityFallbackLabel(
  entityId: string,
  resolvedLabel: string | undefined,
  lang: string,
): string {
  const clean = resolvedLabel?.trim() ?? "";
  if (clean.length > 0) return clean;
  const id = entityId.trim().toLowerCase();
  if (/^p\d+$/.test(id)) return lang === "vi" ? "Tu sĩ" : lang === "zh_CN" ? "修士" : "Cultivator";
  if (/^s\d+$/.test(id)) return lang === "vi" ? "Tông môn" : lang === "zh_CN" ? "宗门" : "Sect";
  if (/^l\d+$/.test(id)) return lang === "vi" ? "Địa danh" : lang === "zh_CN" ? "地点" : "Place";
  if (/^v\d+$/.test(id)) return lang === "vi" ? "Châu quận" : lang === "zh_CN" ? "州府" : "Province";
  return entityId.replace(/[_-]+/g, " ");
}

export function resolveNewsCategoryIcon(category: string): string {
  const c = category.toLowerCase();
  if (c.includes("war") || c.includes("battle") || c.includes("duel")) return "/assets/icons/ui/medallion_battle_clash.png";
  if (c.includes("breakthrough") || c.includes("realm") || c.includes("tribulation")) return "/assets/icons/ui/medallion_breakthrough.png";
  if (c.includes("auction") || c.includes("trade") || c.includes("market") || c.includes("econ")) return "/assets/icons/ui/medallion_auction_bell.png";
  if (c.includes("sect") || c.includes("politic")) return "/assets/icons/ui/medallion_sect_politics.png";
  if (c.includes("death") || c.includes("fall") || c.includes("memorial")) return "/assets/icons/ui/medallion_legend_death.png";
  if (c.includes("relic") || c.includes("treasure")) return "/assets/icons/ui/medallion_relic_spark.png";
  if (c.includes("era") || c.includes("decree") || c.includes("divine")) return "/assets/icons/ui/medallion_divine_decree.png";
  if (c.includes("bond") || c.includes("cast") || c.includes("kin") || c.includes("life")) return "/assets/icons/ui/badge_cat_bond.png";
  return "/assets/icons/ui/medallion_world_happenings.png";
}

export function resolveSeasonIcon(season: number): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  if (idx === 0) return "/assets/icons/hud/season_spring.png";
  if (idx === 1) return "/assets/icons/hud/season_summer.png";
  if (idx === 2) return "/assets/icons/hud/season_autumn.png";
  return "/assets/icons/hud/season_winter.png";
}
