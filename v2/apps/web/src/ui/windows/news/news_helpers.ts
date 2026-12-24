/**
 * Category metadata, medallion icons, season emblems, and safe helpers
 * for the Song-Ming Imperial Gazette / World Chronicle (`news`).
 */

export interface NewsCategorySpec {
  readonly id: string;
  readonly queryCategory: string | null;
  readonly en: string;
  readonly vi: string;
  readonly iconUrl: string;
}

export const NEWS_CATEGORIES: readonly NewsCategorySpec[] = [
  { id: "all", queryCategory: null, en: "All", vi: "Tất cả", iconUrl: "/assets/icons/ui/medallion_world_happenings.png" },
  { id: "war", queryCategory: "war", en: "Wars & Politics", vi: "Chiến sự", iconUrl: "/assets/icons/ui/medallion_battle_clash.png" },
  { id: "breakthrough", queryCategory: "breakthrough", en: "Breakthroughs", vi: "Đột phá", iconUrl: "/assets/icons/ui/medallion_breakthrough.png" },
  { id: "auction", queryCategory: "auction", en: "Auctions & Trade", vi: "Đấu giá", iconUrl: "/assets/icons/ui/medallion_auction_bell.png" },
  { id: "sects", queryCategory: null, en: "Sects", vi: "Tông môn", iconUrl: "/assets/icons/ui/medallion_sect_politics.png" },
  { id: "cast", queryCategory: null, en: "Cast Life", vi: "Nhân sinh", iconUrl: "/assets/icons/ui/badge_cat_bond.png" },
  { id: "eras", queryCategory: null, en: "Eras", vi: "Kỷ nguyên", iconUrl: "/assets/icons/ui/badge_cat_era.png" },
];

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

export function matchesNewsSubCategory(rowCategory: string, selectedTab: string): boolean {
  if (selectedTab === "all" || selectedTab === "war" || selectedTab === "breakthrough" || selectedTab === "auction") {
    return true;
  }
  const c = rowCategory.toLowerCase();
  if (selectedTab === "sects") return c.includes("sect") || c.includes("politic") || c.includes("war");
  if (selectedTab === "cast") return c.includes("cast") || c.includes("bond") || c.includes("death") || c.includes("life") || c.includes("personal");
  if (selectedTab === "eras") return c.includes("era") || c.includes("world") || c.includes("divine") || c.includes("decree");
  return true;
}
