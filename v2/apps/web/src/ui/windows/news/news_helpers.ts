/**
 * Category metadata, v1 6-tab primary bar, medallion icons, season emblems,
 * and safe fallback helpers for News & Chronicles (`12_news.png`).
 */

import { humanizeSlug, uiText, type UiLang } from "../../components/panel_styles.js";

export interface NewsCategorySpec {
  readonly id: string;
  readonly queryCategory: string | null;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
}

/** Full canonical category registry preserved for domain parity & contract tests. */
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

/** Exact v1 6-tab filter strip order matching `12_news.png` (`FILTER_ORDER`). */
export const PRIMARY_NEWS_TABS: readonly NewsCategorySpec[] = [
  { id: "all", queryCategory: null, en: "All", vi: "Tất cả", zh: "全部", iconUrl: "/assets/icons/ui/win_news.png" },
  { id: "world", queryCategory: "eras", en: "World", vi: "Thế giới", zh: "天下", iconUrl: "/assets/icons/ui/medallion_world_happenings.png" },
  { id: "sects", queryCategory: "sects", en: "Sects", vi: "Tông môn", zh: "宗门", iconUrl: "/assets/icons/ui/win_sect.png" },
  { id: "cast", queryCategory: "cast", en: "Cast", vi: "Nhân vật", zh: "人物", iconUrl: "/assets/icons/ui/bubble_people.png" },
  { id: "personal", queryCategory: "personal", en: "Personal", vi: "Cá nhân", zh: "个人", iconUrl: "/assets/icons/ui/win_character.png" },
  { id: "chronicles", queryCategory: "chronicles", en: "Uncovered Chronicles", vi: "Biên Niên Đã Mở", zh: "已揭晓编年", iconUrl: "/assets/icons/ui/win_codex.png" },
];

const NEWS_CATEGORY_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  world: ["World", "Thế giới", "天下"],
  war: ["War", "Chiến sự", "战事"],
  battle: ["War", "Chiến sự", "战事"],
  duel: ["Duel", "Đấu pháp", "斗法"],
  breakthrough: ["Breakthrough", "Đột phá", "突破"],
  realm: ["Breakthrough", "Đột phá", "突破"],
  tribulation: ["Tribulation", "Độ kiếp", "渡劫"],
  auction: ["Auction", "Đấu giá", "拍卖"],
  trade: ["Trade", "Giao dịch", "交易"],
  market: ["Market", "Phường thị", "坊市"],
  econ: ["Economy", "Kinh tế", "经济"],
  sect: ["Sect", "Tông môn", "宗门"],
  sects: ["Sect", "Tông môn", "宗门"],
  politic: ["Politics", "Chính sự", "政事"],
  politics: ["Politics", "Chính sự", "政事"],
  tie_end: ["Bond Ended", "Đoạn duyên", "绝交"],
  sect_schism: ["Sect Schism", "Phân liệt", "宗门分裂"],
  hermit_inheritance: ["Inheritance", "Truyền thừa", "隐士传承"],
  death: ["Death", "Vẫn lạc", "陨落"],
  fall: ["Death", "Vẫn lạc", "陨落"],
  memorial: ["Memorial", "Tưởng niệm", "悼念"],
  relic: ["Relic", "Di bảo", "遗宝"],
  treasure: ["Relic", "Di bảo", "遗宝"],
  era: ["Era", "Kỷ nguyên", "纪元"],
  eras: ["Era", "Kỷ nguyên", "纪元"],
  decree: ["Decree", "Thiên chiếu", "天诏"],
  divine: ["Divine", "Thần dụ", "神谕"],
  personal: ["Personal", "Cá nhân", "个人"],
  story: ["Story", "Câu chuyện", "故事"],
  cast: ["Cast Life", "Nhân sinh", "人物"],
  bond: ["Bond", "Nhân duyên", "羁绊"],
  kin: ["Kin", "Gia tộc", "宗亲"],
  life: ["Life", "Nhân sinh", "人生"],
  chronicle: ["Chronicle", "Biên niên", "编年"],
  chronicles: ["Chronicle", "Biên niên", "编年"],
};

const NEWSWORTHY_KEYS = new Set([
  "war",
  "battle",
  "era",
  "eras",
  "chronicle",
  "chronicles",
  "sect_schism",
  "hermit_inheritance",
  "decree",
  "divine",
  "breakthrough",
  "tribulation",
  "death",
  "relic",
  "world",
]);

/** Returns true when a news row warrants v1's highlighted brass frame & `Newsworthy` badge. */
export function isNewsworthyCategory(category: string): boolean {
  const norm = category.trim().toLowerCase();
  if (NEWSWORTHY_KEYS.has(norm)) return true;
  return norm.includes("war") || norm.includes("era") || norm.includes("chronicle") || norm.includes("schism");
}

/** Normalizes story template IDs (`st_*` / `ev_*`) and localizes chronicle category badges (`IC-W19-NEWS-CATEGORY`). */
export function formatNewsCategoryLabel(category: string, lang: UiLang = "en"): string {
  const norm = category.trim().toLowerCase();
  if (norm.length === 0 || /^(?:st_|ev_)/i.test(norm)) {
    return uiText(lang, "Personal", "Cá nhân", "个人");
  }
  const hit = NEWS_CATEGORY_LABELS[norm];
  if (hit !== undefined) {
    return uiText(lang, hit[0], hit[1], hit[2]);
  }
  return humanizeSlug(category);
}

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

/** Selects the painted 14px icon for a dark-wood entity jump chip (`NewsEntityChips`). */
export function resolveEntityChipIcon(entityId: string): string {
  const id = entityId.trim().toLowerCase();
  if (/^s\d+/.test(id)) return "/assets/icons/ui/win_sect.png";
  if (/^[lv]\d+/.test(id)) return "/assets/icons/ui/win_places.png";
  if (/^p\d+/.test(id)) return "/assets/icons/ui/win_character.png";
  return "/assets/icons/ui/badge_star_dao.png";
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
