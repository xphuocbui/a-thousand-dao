/**
 * Exact v1 Godot Wiki artwork maps (`wiki_window.gd:42-81, 392-460`) and
 * top 8-tab rosewood chapter strip definitions (`V14` P0-02, P2-01, DATA-02).
 *
 * Strictly zero raw `#hex` literals.
 */

import type { WikiTabId } from "./wiki_helpers.js";

/** Exact v1 `_TERM_ART_PATHS` (18 entries + extra core term icons). */
export const V1_TERM_ART_PATHS: Readonly<Record<string, string>> = {
  linh_thach: "/assets/icons/hud/res_linh_thach.png",
  linh_khi: "/assets/icons/buildings/qi_channel.png",
  tu_vi: "/assets/icons/hud/res_cultivation.png",
  tho_nguyen: "/assets/icons/hud/res_lifespan.png",
  dot_pha: "/assets/icons/items/pill_truc_co_dan.png",
  binh_canh: "/assets/icons/ui/badge_lock_brass.png",
  dong_phu: "/assets/icons/ui/win_abode.png",
  mua: "/assets/icons/hud/season_spring.png",
  combat_belt_pills: "/assets/icons/items/pill_tu_khi_dan.png",
  tay_mach: "/assets/icons/items/pill_tay_tuy_dan.png",
  linh_dien: "/assets/icons/buildings/spirit_fields.png",
  closed_door_stepper: "/assets/icons/buildings/meditation_chamber.png",
  cultivator_aging: "/assets/icons/hud/res_lifespan.png",
  dao_do: "/assets/icons/ui/win_dao_do.png",
  the_way: "/assets/icons/ui/win_dao_do.png",
  thien_thu: "/assets/icons/ui/win_codex.png",
  van_dinh_bang: "/assets/icons/ui/win_rankings.png",
  tooltip_pinning: "/assets/icons/ui/win_wiki.png",
  canh_gioi: "/assets/icons/symbols/realm_truc_co.png",
  luyen_khi: "/assets/icons/symbols/realm_luyen_khi.png",
  dao_nguyen: "/assets/icons/symbols/elem_hon_don.png",
};

/** Exact v1 `_GUIDE_ART_PATHS` (21 per-guide icons). */
export const V1_GUIDE_ART_PATHS: Readonly<Record<string, string>> = {
  controls_shortcuts: "/assets/icons/buildings/scripture_pavilion.png",
  tooltips: "/assets/icons/ui/win_wiki.png",
  artifact_refining: "/assets/icons/buildings/artifact_forge.png",
  breakthroughs: "/assets/icons/ui/achievement_earned.png",
  cave_abode: "/assets/icons/ui/win_abode.png",
  combat_formations: "/assets/icons/items/diagram_manual.png",
  combat_stances_wards: "/assets/icons/wards/ward_golden_bell.png",
  dao_do: "/assets/icons/ui/win_dao_do.png",
  dao_do_respec: "/assets/icons/items/pill_tay_tuy_dan.png",
  great_projects: "/assets/icons/ui/win_provinces.png",
  herbs_alchemy: "/assets/icons/buildings/alchemy_hall.png",
  alchemy_spirit_fields: "/assets/icons/buildings/spirit_fields.png",
  market_auctions: "/assets/icons/buildings/market_hall.png",
  seasons: "/assets/icons/hud/season_autumn.png",
  spirit_beasts_insects: "/assets/icons/ui/win_beasts.png",
  succession_karma_codex: "/assets/icons/ui/win_codex.png",
  talismans_phu_bao: "/assets/icons/buildings/talisman_hall.png",
  ties_mercy_duels: "/assets/icons/ui/win_relationships.png",
  combat_belt_pills: "/assets/icons/items/pill_tu_khi_dan.png",
  closed_door_stepper: "/assets/icons/buildings/meditation_chamber.png",
  cultivator_aging: "/assets/icons/hud/res_lifespan.png",
};

/** v1's 11 core `ui_terms.terms` slugs sorted first when browsing Terms without a search query (`DATA-02`). */
export const WIKI_TERMS_PRIORITY_ORDER: readonly string[] = [
  "linh_thach",
  "linh_khi",
  "dong_phu",
  "tu_vi",
  "dot_pha",
  "binh_canh",
  "canh_gioi",
  "luyen_khi",
  "tho_nguyen",
  "mua",
  "linh_can",
];

export interface WikiChapterTabDef {
  readonly id: WikiTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}

/** Top 8-tab dark rosewood `CategoryTabStrip` matching `v1/20_wiki.png` & `wiki_window.gd:392-460`. */
export const WIKI_CHAPTER_TABS: readonly WikiChapterTabDef[] = [
  { id: "terms", en: "Terms", vi: "Thuật ngữ", zh: "术语", icon: "/assets/icons/ui/win_wiki.png" },
  { id: "traits", en: "Traits", vi: "Đặc tính", zh: "特质", icon: "/assets/icons/traits/calm.png" },
  { id: "realms", en: "Realms", vi: "Cảnh giới", zh: "境界", icon: "/assets/icons/symbols/realm_truc_co.png" },
  { id: "elements", en: "Elements", vi: "Ngũ hành", zh: "五行", icon: "/assets/icons/symbols/elem_hoa.png" },
  { id: "ties", en: "Ties", vi: "Nhân duyên", zh: "羁绊", icon: "/assets/icons/ui/win_relationships.png" },
  { id: "artifacts", en: "Artifacts", vi: "Pháp bảo", zh: "法宝", icon: "/assets/icons/items/artifact_phi_kiem.png" },
  { id: "formations", en: "Formations", vi: "Trận đồ", zh: "阵图", icon: "/assets/icons/items/diagram_manual.png" },
  { id: "guides", en: "Guides", vi: "Hướng dẫn", zh: "指南", icon: "/assets/icons/buildings/scripture_pavilion.png" },
];

/** Remaining 5 categories exposed via the `More ▾` chapter menu so all 13 Wiki categories are reachable (`W21-11-06`). */
export const WIKI_MORE_CHAPTER_TABS: readonly WikiChapterTabDef[] = [
  { id: "arts", en: "Arts", vi: "Pháp thuật", zh: "法术", icon: "/assets/icons/arts/art_blade_sword_rain.png" },
  { id: "effects", en: "Effects", vi: "Hiệu ứng", zh: "效果", icon: "/assets/icons/ui/badge_star_dao.png" },
  { id: "dao_nodes", en: "Dao Nodes", vi: "Đạo Đồ", zh: "道图节点", icon: "/assets/icons/ui/seal_way_keystoned.png" },
  { id: "dao_ways", en: "Dao Ways", vi: "Đạo Lộ", zh: "道途", icon: "/assets/icons/ui/seal_way_mastered.png" },
  { id: "sects", en: "Sects", vi: "Tông môn", zh: "宗门", icon: "/assets/icons/ui/win_sect.png" },
];
