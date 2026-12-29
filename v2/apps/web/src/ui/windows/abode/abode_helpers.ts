/**
 * Verified painted asset resolvers and warm-parchment styles for Cave Abode (`abode/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero placeholder frames.
 */

import type { CSSProperties } from "react";
import { resolveBuildingIcon, resolveItemIcon, resolvePlaceArt } from "../../components/index.js";
import { humanizeSlug, uiText, type UiLang } from "../../components/panel_styles.js";
import { formatAccentedSlug } from "../character/character_helpers.js";

/** Complete exact Vietnamese accented names for all 28 herbs in `assets/data/items_herbs.json` (`RC18-8B-04`, `IC-W18-M3-03`). */
export const ABODE_HERB_NAMES: Readonly<Record<string, string>> = {
  ngung_khi_thao: "Ngưng Khí Thảo",
  thiet_tuyen_thao: "Thiết Tuyến Thảo",
  thanh_tam_lien: "Thanh Tâm Liên",
  hoa_linh_chi: "Hỏa Linh Chi",
  hoang_tinh_sam: "Hoàng Tinh Sâm",
  xich_huyet_dang: "Xích Huyết Đằng",
  bang_tam_thao: "Băng Tâm Thảo",
  kim_tuy_qua: "Kim Tủy Quả",
  van_nien_moc_linh: "Vạn Niên Mộc Linh",
  anh_tam_lien: "Anh Tâm Liên",
  hoa_than_qua: "Hóa Thần Quả",
  bach_kim_hoa: "Bạch Kim Hoa",
  thanh_lo_truc: "Thanh Lộ Trúc",
  tu_loi_truc: "Tử Lôi Trúc",
  thanh_phong_diep: "Thanh Phong Diệp",
  u_minh_chi: "U Minh Chi",
  dia_nhu_sam: "Địa Nhũ Sâm",
  han_suong_lien: "Hàn Sương Liên",
  huyet_ngoc_qua: "Huyết Ngọc Quả",
  ngoc_tuy_chi: "Ngọc Tủy Chi",
  hau_tho_linh_sam: "Hậu Thổ Linh Sâm",
  thuy_nguyet_lan: "Thủy Nguyệt Lan",
  thai_duong_qua: "Thái Dương Quả",
  hu_khong_hoa: "Hư Không Hoa",
  huyen_hoang_qua: "Huyền Hoàng Quả",
  xich_tinh_linh_chi: "Xích Tinh Linh Chi",
  hon_nguyen_dao_chi: "Hỗn Nguyên Đạo Chi",
  thien_ha_ngoc_lien: "Thiên Hà Ngọc Liên",
};

/** Exact Vietnamese accented names for alchemy & breakthrough pills from `assets/data/items_recipes.json` (`RC18-8B-04`). */
export const ABODE_RECIPE_NAMES: Readonly<Record<string, string>> = {
  tu_khi_dan: "Tụ Khí Đan",
  thanh_doc_dan: "Thanh Độc Đan",
  hoi_xuan_dan: "Hồi Xuân Đan",
  hoang_long_dan: "Hoàng Long Đan",
  tinh_tam_dan: "Tĩnh Tâm Đan",
  truc_co_dan: "Trúc Cơ Đan",
  huyet_khi_dan: "Huyết Khí Đan",
  ngung_nguyen_dan: "Ngưng Nguyên Đan",
  tay_tuy_dan: "Tẩy Tủy Đan",
  dien_tho_dan: "Diên Thọ Đan",
  hoa_anh_dan: "Hóa Anh Đan",
  hoa_than_dan: "Hóa Thần Đan",
  xich_diem_dan: "Xích Diễm Đan",
  lieu_nguyen_dan: "Liêu Nguyên Đan",
  ngoc_tuy_dan: "Ngọc Tủy Đan",
  huyet_sat_dan: "Huyết Sát Đan",
  thanh_lo_nguyen_dan: "Thanh Lộ Nguyên Đan",
  thien_hoa_nguyen_dan: "Thiên Hỏa Nguyên Đan",
  thai_thanh_hoa_dan: "Thái Thanh Hóa Đan",
  phan_thien_dao_dan: "Phần Thiên Đạo Đan",
  khai_ngo_dan: "Khai Ngộ Đan",
  duong_hon_dan: "Dưỡng Hồn Đan",
  kien_tam_dan: "Kiên Tâm Đan",
  tu_van_dan: "Tụ Vận Đan",
  tuyet_lien_giai_doc_dan: "Tuyết Liên Giải Độc Đan",
  bang_tam_ngung_than_dan: "Băng Tâm Ngưng Thần Đan",
  thanh_hu_tinh_tran_dan: "Thanh Hư Tịnh Trần Đan",
  sinh_co_tao_hoa_dan: "Sinh Cơ Tạo Hóa Đan",
  canh_kim_tinh_can_dan: "Canh Kim Tịnh Căn Đan",
  thanh_moc_tinh_can_dan: "Thanh Mộc Tịnh Căn Đan",
  huyen_thuy_tinh_can_dan: "Huyền Thủy Tịnh Căn Đan",
  xich_diem_tinh_can_dan: "Xích Diễm Tịnh Căn Đan",
  hau_tho_tinh_can_dan: "Hậu Thổ Tịnh Căn Đan",
  thien_nguyen_tho_dan: "Thiên Nguyên Thọ Đan",
  tay_mach_dan: "Tẩy Mạch Đan",
};

/** Formats any Abode herb ID or plant-plan pill recipe ID with full Vietnamese diacritics (`RC18-8B-04`). */
export function formatAbodeHerbOrRecipeName(slug: string): string {
  const key = slug.trim().toLowerCase().replace(/[\s-]+/g, "_");
  const exact = ABODE_HERB_NAMES[key] ?? ABODE_RECIPE_NAMES[key];
  if (exact !== undefined) return exact;
  const acc = formatAccentedSlug(slug);
  return acc !== slug ? acc : humanizeSlug(slug);
}

export const ABODE_EMBLEM_URL = "/assets/icons/ui/bubble_abode.png";
export const ABODE_HUD_QI_URL = "/assets/icons/hud/res_cultivation.png";
export const ABODE_HUD_LT_URL = "/assets/icons/hud/res_linh_thach.png";
export const ABODE_HUD_SECT_URL = "/assets/icons/hud/res_sect.png";
export const ABODE_DIVIDER_URL = "/assets/ui/ornaments/divider_brass_filigree.png";
export const ABODE_SEAL_JADE_URL = "/assets/ui/ornaments/seal_jade.png";
export const ABODE_CORNER_URL = "/assets/ui/ornaments/corner_flourish_brass.png";
export const ABODE_CHECK_OK_URL = "/assets/icons/symbols/sym_check_ok.png";
export const ABODE_TIME_URL = "/assets/icons/symbols/sym_time.png";
export const ABODE_LOCK_URL = "/assets/icons/ui/status_lock.png";
export const ABODE_BEASTS_ICON_URL = "/assets/icons/ui/win_beasts.png";

export type AbodeSectionTabId =
  | "home"
  | "field"
  | "plan"
  | "works"
  | "build"
  | "monument"
  | "retreat";

export const ABODE_JUMP_TABS: ReadonlyArray<{
  readonly id: AbodeSectionTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
}> = [
  { id: "home", en: "Home", vi: "Động Phủ", zh: "洞府", icon: "/assets/icons/buildings/meditation_chamber.png" },
  { id: "works", en: "Works", vi: "Đã Dựng", zh: "已建建筑", icon: "/assets/icons/buildings/gathering_array.png" },
  { id: "build", en: "Build a Work", vi: "Xây Dựng", zh: "营建工程", icon: "/assets/icons/buildings/artifact_forge.png" },
  { id: "field", en: "Spirit Field", vi: "Linh Điền", zh: "灵田", icon: "/assets/icons/buildings/spirit_fields.png" },
  { id: "plan", en: "Plant Plan", vi: "Kế Hoạch", zh: "种植方案", icon: "/assets/icons/buildings/alchemy_hall.png" },
  { id: "retreat", en: "Retreat", vi: "Bế Quan", zh: "闭关", icon: "/assets/icons/buildings/talisman_hall.png" },
  { id: "monument", en: "Monument", vi: "Kỳ Quan", zh: "奇观", icon: "/assets/icons/buildings/warding_wall.png" },
];

/** Upkeep fraction of grade tier budget per season by abode grade (`assets/data/cave_abode.json`). */
export const ABODE_UPKEEP_FRAC_BY_GRADE: readonly number[] = [0.0005, 0.001, 0.0025, 0.005, 0.01];

/** Work upkeep LT/level/season from `assets/data/map_works.json`. */
const ABODE_WORK_UPKEEP_LT: Readonly<Record<string, number>> = {
  focus_array: 3,
  earth_fire_furnace: 3,
  talisman_altar: 2,
  beast_pen: 4,
};

/** Returns seasonal upkeep LT per level for a home work, or 0 for permanent works. */
export function getAbodeWorkUpkeepPerLevel(workId: string): number {
  return ABODE_WORK_UPKEEP_LT[workId.trim().toLowerCase()] ?? 0;
}

/** Returns concise localized mechanical effect summary for an abode work (`map_works.json`). */
export function describeAbodeWorkEffect(workId: string, level: number, lang: UiLang): string {
  const id = workId.trim().toLowerCase();
  const lv = Math.max(1, level);
  switch (id) {
    case "tended_abode":
      return uiText(
        lang,
        `+${(lv * 0.02).toFixed(2)}× Qi density (+0.02×/lv · permanent)`,
        `+${(lv * 0.02).toFixed(2)}× linh khí (+0.02×/cấp · vĩnh viễn)`,
        `+${(lv * 0.02).toFixed(2)}× 灵气浓度（每级+0.02×·永久）`,
      );
    case "private_spring":
      return uiText(
        lang,
        `+${lv * 2} chosen element share (+2/lv · permanent)`,
        `+${lv * 2} độ thuần nguyên tố (+2/cấp · vĩnh viễn)`,
        `+${lv * 2} 所选灵根亲和（每级+2·永久）`,
      );
    case "focus_array":
      return uiText(
        lang,
        `+${lv * 4} chosen element share (+4/lv · upkept)`,
        `+${lv * 4} độ thuần nguyên tố (+4/cấp · cần duy trì)`,
        `+${lv * 4} 所选灵根亲和（每级+4·需维护）`,
      );
    case "earth_fire_furnace":
      return uiText(
        lang,
        `Furnace Lv.${lv}: +${lv * 4}% forge odds & -${lv * 3}% fuel cost`,
        `Hỏa Lò C${lv}: +${lv * 4}% tỷ lệ rèn & -${lv * 3}% phí lò`,
        `地火炉 ${lv}级：炼器成功率+${lv * 4}%、炉费-${lv * 3}%`,
      );
    case "talisman_altar":
      return uiText(
        lang,
        `Altar Lv.${lv}: +${lv * 4}% draw odds & -${lv * 3}% ink cost`,
        `Phù Án C${lv}: +${lv * 4}% tỷ lệ họa & -${lv * 3}% chu sa`,
        `符案 ${lv}级：画符成功率+${lv * 4}%、朱砂-${lv * 3}%`,
      );
    case "beast_pen":
      return uiText(
        lang,
        `Beast Pen Lv.${lv}: improves companion housing & upkeep`,
        `Linh Thú Viên C${lv}: tăng sức chứa & giảm phí nuôi`,
        `灵兽园 ${lv}级：提升灵兽容积与养护效率`,
      );
    default:
      return uiText(
        lang,
        `Enhances abode spiritual foundation (+1 effect/lv)`,
        `Củng cố căn cơ động phủ (+1 hiệu quả/cấp)`,
        `稳固洞府灵基（每级+1效果）`,
      );
  }
}

export interface AbodeHerbMeta {
  readonly id: string;
  readonly element: string;
  readonly matureYears: number;
  readonly baseValue: number;
  readonly seedPrice: number;
}

export interface AbodeRecipeMeta {
  readonly id: string;
  readonly name: string;
  readonly mainHerb: string | null;
  readonly minAge: number;
  readonly mainQty: number;
  readonly yieldQty: number;
  readonly desc: string;
}

const ELEMENT_EN_GLOSS: Readonly<Record<string, string>> = {
  kim: "Metal",
  moc: "Wood",
  thuy: "Water",
  hoa: "Fire",
  tho: "Earth",
  bang: "Ice",
  loi: "Lightning",
  phong: "Wind",
  quang: "Light",
  am: "Dark",
  hon_don: "Chaos",
};

/** Returns bilingual element label (`Hỏa (Fire)` in EN, accented VI/ZH otherwise). */
export function formatAbodeElementLabel(element: string, lang: UiLang): string {
  const key = element.trim().toLowerCase();
  if (key.length === 0) return uiText(lang, "Neutral", "Trung Tính", "无属性");
  const acc = formatAccentedSlug(key);
  const gloss = ELEMENT_EN_GLOSS[key];
  if (lang === "en" && gloss !== undefined) return `${acc} (${gloss})`;
  return acc;
}

let herbMetaPromise: Promise<ReadonlyMap<string, AbodeHerbMeta>> | null = null;

/** Loads read-only herb growth & value metadata from `items_herbs.json`. */
export function loadAbodeHerbMeta(): Promise<ReadonlyMap<string, AbodeHerbMeta>> {
  if (herbMetaPromise !== null) return herbMetaPromise;
  if (typeof fetch !== "function") return Promise.resolve(new Map());
  herbMetaPromise = fetch("/assets/data/items_herbs.json")
    .then(async (res) => {
      if (!res.ok) {
        herbMetaPromise = null;
        return new Map<string, AbodeHerbMeta>();
      }
      const raw = (await res.json()) as { readonly herbs?: unknown };
      const map = new Map<string, AbodeHerbMeta>();
      if (Array.isArray(raw.herbs)) {
        for (const h of raw.herbs) {
          if (typeof h !== "object" || h === null) continue;
          const rec = h as { id?: unknown; element?: unknown; mature_years?: unknown; base_value?: unknown; seed_price?: unknown };
          if (typeof rec.id !== "string" || rec.id.length === 0) continue;
          map.set(rec.id, {
            id: rec.id,
            element: typeof rec.element === "string" ? rec.element : "",
            matureYears: typeof rec.mature_years === "number" && Number.isFinite(rec.mature_years) ? rec.mature_years : 1,
            baseValue: typeof rec.base_value === "number" && Number.isFinite(rec.base_value) ? rec.base_value : 0,
            seedPrice: typeof rec.seed_price === "number" && Number.isFinite(rec.seed_price) ? rec.seed_price : 0,
          });
        }
      }
      return map;
    })
    .catch(() => {
      herbMetaPromise = null;
      return new Map<string, AbodeHerbMeta>();
    });
  return herbMetaPromise;
}

/** Parses Plant Plan breakthrough recipes from `items_recipes.json` JSON payload. */
export function parseAbodeRecipeMetaList(raw: unknown): ReadonlyMap<string, AbodeRecipeMeta> {
  const map = new Map<string, AbodeRecipeMeta>();
  if (typeof raw !== "object" || raw === null) return map;
  const recs = (raw as { readonly recipes?: unknown }).recipes;
  const list = Array.isArray(recs)
    ? recs
    : typeof recs === "object" && recs !== null
      ? Object.values(recs as Record<string, unknown>)
      : [];
  for (const item of list) {
    if (typeof item !== "object" || item === null) continue;
    const r = item as {
      id?: unknown;
      name?: unknown;
      yield?: unknown;
      desc?: unknown;
      ingredients?: unknown;
    };
    if (typeof r.id !== "string" || r.id.length === 0) continue;
    let mainHerb: string | null = null;
    let minAge = 0;
    let mainQty = 1;
    if (Array.isArray(r.ingredients)) {
      for (const ing of r.ingredients) {
        if (typeof ing === "object" && ing !== null && typeof (ing as { herb?: unknown }).herb === "string") {
          const obj = ing as { herb: string; min_age?: unknown; qty?: unknown };
          mainHerb = obj.herb;
          minAge = typeof obj.min_age === "number" ? obj.min_age : 0;
          mainQty = typeof obj.qty === "number" ? obj.qty : 1;
          break;
        }
      }
    }
    map.set(r.id, {
      id: r.id,
      name: typeof r.name === "string" ? r.name : formatAbodeHerbOrRecipeName(r.id),
      mainHerb,
      minAge,
      mainQty,
      yieldQty: typeof r.yield === "number" && Number.isFinite(r.yield) ? r.yield : 1,
      desc: typeof r.desc === "string" ? r.desc : "",
    });
  }
  return map;
}

/** Resolves a verified herb icon URL (`assets/icons/items/herb_*.png` or trade-good fallback). */
export function resolveAbodeHerbIcon(herbId: string | null | undefined): string {
  return resolveItemIcon(herbId ?? "ngung_khi_thao", "herb");
}

/** Resolves a verified building/formation icon URL for an abode work row matching v1 `abode_screen.gd`. */
export function resolveAbodeWorkIcon(workId: string, category: string): string {
  const id = workId.trim().toLowerCase();
  if (id === "tended_abode") {
    return resolveBuildingIcon("meditation_chamber");
  }
  if (category === "formation" || id.includes("array") || id.includes("tran")) {
    return resolveBuildingIcon("gathering_array");
  }
  if (id.includes("talisman") || id.includes("phu_an")) {
    return resolveBuildingIcon("talisman_hall");
  }
  if (id.includes("beast") || id.includes("insect") || id.includes("linh_thu")) {
    return ABODE_BEASTS_ICON_URL;
  }
  if (id.includes("spring") || id.includes("vein") || id.includes("tuyen")) {
    return resolveBuildingIcon("vein_dressing");
  }
  if (id.includes("furnace") || id.includes("forge") || id.includes("refine") || id.includes("dan_lo")) {
    return resolveBuildingIcon("artifact_forge");
  }
  if (id.includes("alchemy") || id.includes("dan") || id.includes("pill") || id.includes("cauldron")) {
    return resolveBuildingIcon("alchemy_hall");
  }
  if (id.includes("field") || id.includes("herb") || id.includes("duong_dong")) {
    return resolveBuildingIcon("spirit_fields");
  }
  if (id.includes("wall") || id.includes("ward")) {
    return resolveBuildingIcon("warding_wall");
  }
  return resolveBuildingIcon("spirit_fields");
}

/** Resolves a verified landscape plate for the hosting Cave Abode place. */
export function resolveAbodePlacePlate(placeId: string | null | undefined): string {
  return resolvePlaceArt(placeId, "abode", "mountain");
}

export const ABODE_SCREEN_STYLE: CSSProperties = {
  position: "relative",
  display: "flex",
  flexDirection: "column",
  gap: 10,
};

export const ABODE_SCROLL_STYLE: CSSProperties = {
  position: "relative",
  zIndex: 10,
  display: "flex",
  flexDirection: "column",
  gap: 10,
};

export const ABODE_TWO_COL_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "minmax(0, 1fr) minmax(0, 1.15fr)",
  gap: 12,
  alignItems: "start",
};

export const ABODE_PLOT_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "1fr",
  gap: 6,
};

export const ABODE_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: "8px 10px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  fontSize: "var(--ttd-text-compact)",
};

export const ABODE_ICON_SOCKET_STYLE: CSSProperties = {
  width: 36,
  height: 36,
  flexShrink: 0,
  borderRadius: 2,
  border: "1.5px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  overflow: "hidden",
  boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
};
