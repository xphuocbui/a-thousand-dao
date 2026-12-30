/**
 * Isolated Thiên Đạo Sandbox Milestone Journal catalog synchronized 1:1 with
 * `assets/data/observer_mode.json:journal_milestones` and
 * `assets/data/l10n/{en,vi}/observer_mode.json`.
 *
 * Named exports only so `overlay_registry.ts` skips this helper.
 */

import type { ObserverDashboardView } from "@ttd/bridge-types";
import { formatSeason, uiText, type UiLang } from "../components/panel_styles.js";

export type JournalCategoryId = "all" | "observe" | "intervene" | "sculpt" | "world" | "incarnate";

export interface JournalMilestoneSpec {
  readonly id: string;
  readonly category: Exclude<JournalCategoryId, "all">;
  readonly icon: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly descEn: string;
  readonly descVi: string;
  readonly descZh: string;
}

export const JOURNAL_CATEGORY_TABS = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", banner: "thien_dao_header" },
  { id: "observe", en: "Observe", vi: "Quan sát", zh: "观世", banner: "observer_chronicle_header" },
  { id: "intervene", en: "Intervene", vi: "Can thiệp", zh: "干预", banner: "thien_dao_header" },
  { id: "sculpt", en: "Sculpt", vi: "Tạc nhân", zh: "塑形", banner: "observer_chronicle_header" },
  { id: "world", en: "World", vi: "Thế gian", zh: "天下", banner: "observer_war_header" },
  { id: "incarnate", en: "Incarnate", vi: "Nhập thể", zh: "降世", banner: "observer_economy_header" },
] as const;

export const JOURNAL_MILESTONES: readonly JournalMilestoneSpec[] = [
  {
    id: "first_century_watched",
    category: "observe",
    icon: "/assets/icons/ui/badge_cat_era.png",
    en: "Witness of a Century",
    vi: "Chứng Nhân Bách Niên",
    zh: "百年观世",
    descEn: "Watch one hundred years unfold across the continent in Observer Mode.",
    descVi: "Quan sát trọn một trăm năm thăng trầm trôi qua trên đại lục trong Chế Độ Quan Sát.",
    descZh: "在观想模式下见证大陆百年沧桑更迭。",
  },
  {
    id: "first_divine_intervention",
    category: "intervene",
    icon: "/assets/icons/ui/seal_thien_dao.png",
    en: "First Decree of Heaven",
    vi: "Chiếu Chỉ Thiên Ý Đầu Tiên",
    zh: "天道初谕",
    descEn: "Issue your first divine intervention in Thiên Đạo Sandbox Mode.",
    descVi: "Ban xuống lần can thiệp đầu tiên trong Chế Độ Thiên Đạo.",
    descZh: "在天道沙盒模式中降下第一道天道敕令。",
  },
  {
    id: "first_possession",
    category: "incarnate",
    icon: "/assets/icons/ui/seal_sandbox.png",
    en: "Mortal Incarnation",
    vi: "Lần Đầu Nhập Thể",
    zh: "寄身凡躯",
    descEn: "Descend into a living cultivator's vessel through Possession (Nhập Thể).",
    descVi: "Giáng lâm hóa thân vào phàm thân của một tu sĩ đang sống bằng quyền năng Nhập Thể.",
    descZh: "以夺舍降世之权附身于一名在世修士。",
  },
  {
    id: "sparked_great_war",
    category: "world",
    icon: "/assets/icons/ui/badge_war_banner.png",
    en: "Architect of War",
    vi: "Người Châm Ngòi Đại Chiến",
    zh: "宗战燎原",
    descEn: "Ignite a war between two living sects through divine decree.",
    descVi: "Dùng thiên ý khơi mào chiến tranh giữa hai tông môn còn tồn tại.",
    descZh: "以天道敕令挑起两座在世宗门之间的战火。",
  },
  {
    id: "anointed_underdog",
    category: "sculpt",
    icon: "/assets/icons/ui/badge_cat_realm.png",
    en: "Patron of the Humble",
    vi: "Điểm Hóa Phàm Nhân",
    zh: "提拔微末",
    descEn: "Elevate a struggling cultivator with divine gifts and watch them ascend beyond their birth.",
    descVi: "Ban phúc duyên cho một tu sĩ yếu thế để chứng kiến họ vượt khỏi số mệnh tầm thường.",
    descZh: "赐福困顿微末修士，助其逆命崛起。",
  },
  {
    id: "witnessed_ascension",
    category: "observe",
    icon: "/assets/icons/ui/medal_observer_elite.png",
    en: "Witness of Ascension",
    vi: "Chứng Kiến Đăng Tiên",
    zh: "见证化神",
    descEn: "Observe a cultivator reach Deity Transformation (Hóa Thần) or ascend beyond the mortal realm.",
    descVi: "Tận mắt chứng kiến một tu sĩ đột phá Hóa Thần hoặc phi thăng vượt khỏi phàm giới.",
    descZh: "亲眼见证修士突破化神或羽化飞升。",
  },
  {
    id: "spectated_duel",
    category: "observe",
    icon: "/assets/icons/ui/badge_cat_duel.png",
    en: "Spectator of Blades",
    vi: "Khán Giả Luận Kiếm",
    zh: "观剑论道",
    descEn: "Watch a recorded cultivator duel through Spectator Replay.",
    descVi: "Theo dõi trọn vẹn một trận tỷ thí tu sĩ qua chế độ Xem Lại Trận Đấu.",
    descZh: "通过观战回放完整观看一场修士斗法。",
  },
  {
    id: "shifted_dragon_vein",
    category: "world",
    icon: "/assets/icons/ui/badge_star_dao.png",
    en: "Mover of Dragon Veins",
    vi: "Chuyển Dịch Long Mạch",
    zh: "重塑龙脉",
    descEn: "Reshape the ambient Spirit Qi of a site on the continent.",
    descVi: "Cải biến nồng độ linh khí tại một địa danh trên đại lục.",
    descZh: "改易大陆一处灵地的天地灵气浓度。",
  },
  {
    id: "rebuilt_dynasty",
    category: "world",
    icon: "/assets/icons/ui/sect_founded.png",
    en: "Hand Behind the Throne",
    vi: "Bàn Tay Xoay Chuyển Tông Tộc",
    zh: "重写宗统",
    descEn: "Reshape a sect's leadership through forced succession or vassal rebellion.",
    descVi: "Thay đổi ngôi vị cầm quyền của một tông môn qua cưỡng bức kế vị hoặc chư hầu phản loạn.",
    descZh: "通过强制更迭或附庸叛乱重塑宗门权柄。",
  },
  {
    id: "chronicled_artifact",
    category: "sculpt",
    icon: "/assets/icons/ui/badge_cat_relic.png",
    en: "Keeper of Relics",
    vi: "Người Ghi Chép Cổ Bảo",
    zh: "宿命古宝",
    descEn: "Bestow or transfer a legendary artifact and seal its passage in the chronicle.",
    descVi: "Ban tặng hoặc chuyển giao một kiện bảo vật truyền thuyết và khắc ghi vào sử ký.",
    descZh: "赐予或移转一件传说古宝并将其载入史册。",
  },
];

export interface JournalUnlockStamp {
  readonly year: number;
  readonly season: number | null;
}

/** Unlocked milestones with the season each was recorded in (`null` when an older save has no stamp). */
export function collectJournalUnlocks(
  data: Pick<ObserverDashboardView, "milestones" | "milestone_entries"> | null,
): ReadonlyMap<string, JournalUnlockStamp | null> {
  const out = new Map<string, JournalUnlockStamp | null>();
  for (const id of data?.milestones ?? []) out.set(id, null);
  for (const entry of data?.milestone_entries ?? []) {
    out.set(entry.id, typeof entry.unlocked_year === "number" ? { year: entry.unlocked_year, season: entry.unlocked_season ?? null } : null);
  }
  return out;
}

/** `Year 204, Summer`; `null` without a stamp. */
export function formatUnlockStamp(stamp: JournalUnlockStamp | null, lang: UiLang): string | null {
  if (stamp === null) return null;
  const { year, season } = stamp;
  if (season === null) return uiText(lang, `Year ${year}`, `Năm ${year}`, `第 ${year} 年`);
  const name = formatSeason(season, lang);
  return uiText(lang, `Year ${year}, ${name}`, `Năm ${year}, mùa ${name}`, `第 ${year} 年${name}季`);
}

/** Filters the 10 canonical Thiên Đạo Journal milestones by category tab. */
export function filterJournalMilestones(category: JournalCategoryId): readonly JournalMilestoneSpec[] {
  if (category === "all") return JOURNAL_MILESTONES;
  return JOURNAL_MILESTONES.filter((m) => m.category === category);
}
