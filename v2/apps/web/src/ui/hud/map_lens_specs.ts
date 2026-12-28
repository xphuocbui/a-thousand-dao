/**
 * Canonical v1-parity lens grouping, icons, hotkey labels, and Observer/Mortal pinned sets
 * shared by `MapLensPopover.tsx` and `MapBottomBar.tsx`.
 */

import type { MapLensId } from "../../render/map/map_palettes.js";

export type LensGroupId = "grand_sim" | "regional";

export interface LensSpecMeta {
  readonly id: MapLensId;
  readonly group: LensGroupId;
  readonly hotkey: string;
  readonly icon: string;
  readonly shortEn: string;
  readonly shortVi: string;
  readonly shortZh: string;
  readonly labelEn: string;
  readonly labelVi: string;
  readonly labelZh: string;
  readonly hintEn: string;
  readonly hintVi: string;
  readonly hintZh: string;
}

/** 10 canonical lenses grouped into Grand-Sim & Regional with painted icons and Shift+1..0 hotkeys. */
export const LENS_SPEC_META: readonly LensSpecMeta[] = [
  {
    id: "sect_realms",
    group: "grand_sim",
    hotkey: "Shift+1",
    icon: "/assets/icons/ui/badge_war_banner.png",
    shortEn: "Realms",
    shortVi: "Cương vực",
    shortZh: "疆域",
    labelEn: "Sect Realms",
    labelVi: "Cương Vực Tông Môn",
    labelZh: "宗门疆域",
    hintEn: "Political territory shading by controlling sect with Great Power medallions.",
    hintVi: "Lãnh địa và biên giới tông môn cùng huy chương Đại Thế Lực.",
    hintZh: "宗门疆域着色与大势力徽记。",
  },
  {
    id: "calamity",
    group: "grand_sim",
    hotkey: "Shift+2",
    icon: "/assets/icons/ui/badge_cat_duel.png",
    shortEn: "Dramas",
    shortVi: "Biến cố",
    shortZh: "风云",
    labelEn: "Live Dramas & Calamity",
    labelVi: "Biến Cố & Thiên Tai",
    labelZh: "风云剧变与天劫",
    hintEn: "Hotspot rings on active emergent dramas, calamities, and scarred provinces.",
    hintVi: "Vòng tâm điểm các biến cố nổi bật, đại kiếp nạn và vùng đất chịu tai ương.",
    hintZh: "活跃剧情、天劫与灾痕州郡热点。",
  },
  {
    id: "great_projects",
    group: "grand_sim",
    hotkey: "Shift+3",
    icon: "/assets/icons/ui/medal_observer_elite.png",
    shortEn: "Titans",
    shortVi: "Kỳ quan",
    shortZh: "奇观",
    labelEn: "Titans & Great Projects",
    labelVi: "Đại Công Trình & Kỳ Quan",
    labelZh: "奇观工程与巨擘",
    hintEn: "Beacons marking Great Projects, monuments, and premier sect wonders.",
    hintVi: "Biểu tượng Đại Công Trình, kỳ quan đang xây dựng và di tích tối thượng.",
    hintZh: "标记宗门奇观、大型工程与传奇遗珍。",
  },
  {
    id: "geography",
    group: "regional",
    hotkey: "Shift+4",
    icon: "/assets/icons/ui/win_places.png",
    shortEn: "Terrain",
    shortVi: "Địa hình",
    shortZh: "地形",
    labelEn: "Terrain",
    labelVi: "Địa Hình",
    labelZh: "地形地貌",
    hintEn: "Default painted paper and relief continent view.",
    hintVi: "Bản đồ địa hình, sông ngòi và sơn mạch cổ họa mặc định.",
    hintZh: "默认古画山川、海拔与水系地貌视图。",
  },
  {
    id: "population",
    group: "grand_sim",
    hotkey: "Shift+5",
    icon: "/assets/icons/ui/badge_memorial_tablet.png",
    shortEn: "Legacy",
    shortVi: "Dân cư",
    shortZh: "人烟",
    labelEn: "Legacy & Population",
    labelVi: "Dân Cư & Di Sản",
    labelZh: "人烟与传承",
    hintEn: "Living demographic heat map and ancestral lineage settlements.",
    hintVi: "Mật độ cư dân tu sĩ và các địa bàn truyền thừa.",
    hintZh: "各州郡修士人口热力与传承聚落。",
  },
  {
    id: "tax_base",
    group: "regional",
    hotkey: "Shift+6",
    icon: "/assets/icons/ui/prov_dev.png",
    shortEn: "Dev",
    shortVi: "Phát triển",
    shortZh: "发展",
    labelEn: "Development",
    labelVi: "Phát Triển / Thuế",
    labelZh: "发展与赋税",
    hintEn: "Province development tier choropleth across heartlands and frontier wilds.",
    hintVi: "Mức độ phát triển và sản lượng kinh tế giữa trung nguyên và biên cương.",
    hintZh: "州郡发展度与灵石产出热力图。",
  },
  {
    id: "trade_routes",
    group: "regional",
    hotkey: "Shift+7",
    icon: "/assets/icons/ui/bubble_market.png",
    shortEn: "Goods",
    shortVi: "Thương lộ",
    shortZh: "商贸",
    labelEn: "Trade Goods & Routes",
    labelVi: "Thương Lộ & Đặc Sản",
    labelZh: "特产与商路",
    hintEn: "Regional trade goods, caravan roads, and market hubs.",
    hintVi: "Quan đạo giao thương, thương trấn và luồng hàng hóa liên vùng.",
    hintZh: "区域特产、官道商路与交易枢纽。",
  },
  {
    id: "diplomatic",
    group: "regional",
    hotkey: "Shift+8",
    icon: "/assets/icons/ui/win_sect.png",
    shortEn: "War",
    shortVi: "Chiến sự",
    shortZh: "战事",
    labelEn: "Diplomatic & War",
    labelVi: "Ngoại Giao & Chiến Tranh",
    labelZh: "外交与战事",
    hintEn: "Active sect wars, alliances, feuds, truces, and contested fronts.",
    hintVi: "Chiến tranh tông môn, đồng minh, thù oán và tiền tuyến giao tranh.",
    hintZh: "宗门战事、盟约、仇怨与交锋前线。",
  },
  {
    id: "qi_density",
    group: "regional",
    hotkey: "Shift+9",
    icon: "/assets/icons/ui/win_economy.png",
    shortEn: "Qi Veins",
    shortVi: "Linh mạch",
    shortZh: "灵脉",
    labelEn: "Spirit Qi Veins",
    labelVi: "Mật Độ Linh Khí",
    labelZh: "灵脉分布",
    hintEn: "Spiritual qi density and leyline veins across the continent.",
    hintVi: "Phân bố linh khí và địa mạch trên toàn đại lục.",
    hintZh: "大陆灵气浓度与灵脉分布。",
  },
  {
    id: "danger_beasts",
    group: "regional",
    hotkey: "Shift+0",
    icon: "/assets/icons/ui/badge_star_dao.png",
    shortEn: "Qi & Danger",
    shortVi: "Linh & Nguy",
    shortZh: "灵气险境",
    labelEn: "Spirit Qi & Danger",
    labelVi: "Linh Khí & Hiểm Họa",
    labelZh: "灵气与妖兽险境",
    hintEn: "Effective Land Spirit Qi density paired with frontier beast danger borders.",
    hintVi: "Linh khí hữu hiệu kết hợp cảnh báo hiểm họa yêu thú biên cương.",
    hintZh: "灵气密度与边疆妖兽险境边界。",
  },
];

export const LENS_SPEC_BY_ID: Readonly<Record<MapLensId, LensSpecMeta>> = Object.fromEntries(
  LENS_SPEC_META.map((s) => [s.id, s]),
) as Record<MapLensId, LensSpecMeta>;

/** Exact v1 mode-aware 4 pinned lenses (`map_lenses_popover.gd:160-172`). */
export const OBSERVER_PINNED_LENSES: readonly MapLensId[] = [
  "sect_realms",
  "calamity",
  "great_projects",
  "geography",
];

export const MORTAL_PINNED_LENSES: readonly MapLensId[] = [
  "geography",
  "tax_base",
  "trade_routes",
  "diplomatic",
];

export function getPinnedLensesForMode(observerMode: boolean): readonly MapLensId[] {
  return observerMode ? OBSERVER_PINNED_LENSES : MORTAL_PINNED_LENSES;
}
