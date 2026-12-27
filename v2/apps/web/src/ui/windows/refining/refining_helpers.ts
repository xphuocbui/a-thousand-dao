/**
 * Verified painted asset paths, 4-tab specs, role chips, and read-only
 * `items_artifacts.json` metadata loader for Refining & Alchemy (`refining/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero placeholder frames.
 */

import type { CSSProperties } from "react";
import type { ItemCardDto, RefiningRecipeDto } from "@ttd/bridge-types";
import { resolveBuildingIcon, resolveItemIcon } from "../../components/index.js";
import { humanizeSlug, uiText, type UiLang } from "../../components/panel_styles.js";
import { formatAccentedSlug } from "../character/character_helpers.js";

export type RefiningTabId = "recipes" | "alchemy" | "items" | "kiln";

export type ArtifactRoleChipId = "all" | "weapon" | "body_gear" | "ward_gear" | "jewelry" | "utility";

export interface ArtifactBaseMeta {
  readonly id: string;
  readonly roles: readonly string[];
  readonly attack: number;
  readonly defense: number;
  readonly baseValue: number;
  readonly weight: number;
}

export const ARTIFACT_ROLE_CHIPS: ReadonlyArray<{
  readonly id: ArtifactRoleChipId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}> = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
  { id: "weapon", en: "Weapon", vi: "Vũ khí", zh: "兵刃" },
  { id: "body_gear", en: "Armour", vi: "Hộ giáp", zh: "护甲" },
  { id: "ward_gear", en: "Ward Gear", vi: "Phòng hộ", zh: "护具" },
  { id: "jewelry", en: "Jewellery", vi: "Trang sức", zh: "饰品" },
  { id: "utility", en: "Utility", vi: "Tiện ích", zh: "辅助" },
];

let artifactBaseMetaPromise: Promise<ReadonlyMap<string, ArtifactBaseMeta>> | null = null;

/** Loads read-only artifact base metadata (roles, ATK, DEF, base value, weight) from `items_artifacts.json`. */
export function loadArtifactBaseMeta(): Promise<ReadonlyMap<string, ArtifactBaseMeta>> {
  if (artifactBaseMetaPromise !== null) return artifactBaseMetaPromise;
  if (typeof fetch !== "function") {
    return Promise.resolve(new Map());
  }
  artifactBaseMetaPromise = fetch("/assets/data/items_artifacts.json")
    .then(async (res) => {
      if (!res.ok) {
        artifactBaseMetaPromise = null;
        return new Map<string, ArtifactBaseMeta>();
      }
      const raw = (await res.json()) as { readonly bases?: unknown };
      const map = new Map<string, ArtifactBaseMeta>();
      if (Array.isArray(raw.bases)) {
        for (const entry of raw.bases) {
          if (typeof entry !== "object" || entry === null) continue;
          const b = entry as {
            id?: unknown;
            roles?: unknown;
            attack?: unknown;
            defense?: unknown;
            base_value?: unknown;
            weight?: unknown;
          };
          if (typeof b.id !== "string" || b.id.length === 0) continue;
          const roles = Array.isArray(b.roles)
            ? b.roles.filter((r): r is string => typeof r === "string")
            : [];
          map.set(b.id, {
            id: b.id,
            roles,
            attack: typeof b.attack === "number" && Number.isFinite(b.attack) ? b.attack : 0,
            defense: typeof b.defense === "number" && Number.isFinite(b.defense) ? b.defense : 0,
            baseValue: typeof b.base_value === "number" && Number.isFinite(b.base_value) ? b.base_value : 0,
            weight: typeof b.weight === "number" && Number.isFinite(b.weight) ? b.weight : 0,
          });
        }
      }
      return map;
    })
    .catch(() => {
      artifactBaseMetaPromise = null;
      return new Map<string, ArtifactBaseMeta>();
    });
  return artifactBaseMetaPromise;
}

export const VALID_ARTIFACT_BASES: readonly string[] = [
  "phi_kiem", "an", "chuong", "ho_lo", "thuan", "giap", "phien", "cham",
  "ky", "phu", "tien_tieu", "cam", "mao", "co", "kinh", "huong_lo",
  "dang", "lac_thiet", "loi_truong", "nhan", "ngoc_boi", "dao_bao", "cung", "thuong",
  "con", "ban_tinh", "but_long", "quat_so", "chuong_rong", "bua_ren", "keo_cat", "sao_do",
];

/** Exact accented Vietnamese names for all 32 artifact base shapes in `assets/data/items_artifacts.json` (`RC18-8B-05`). */
export const ARTIFACT_BASE_NAMES: Readonly<Record<string, string>> = {
  phi_kiem: "Phi Kiếm",
  an: "Ấn",
  chuong: "Chuông",
  ho_lo: "Hồ Lô",
  thuan: "Thuẫn",
  giap: "Giáp",
  phien: "Phiến",
  cham: "Châm",
  ky: "Kỳ",
  phu: "Phủ",
  tien_tieu: "Tiền Tiêu",
  cam: "Cầm",
  mao: "Mao",
  co: "Cổ",
  kinh: "Kính",
  huong_lo: "Hương Lô",
  dang: "Đăng",
  lac_thiet: "Lạc Thiết",
  loi_truong: "Lôi Trượng",
  nhan: "Nhẫn",
  ngoc_boi: "Ngọc Bội",
  dao_bao: "Đạo Bào",
  cung: "Cung",
  thuong: "Thương",
  con: "Côn",
  ban_tinh: "Bàn Tính",
  but_long: "Bút Lông",
  quat_so: "Quạt Sổ",
  chuong_rong: "Chuông Rong",
  bua_ren: "Búa Rèn",
  keo_cat: "Kéo Cắt",
  sao_do: "Sào Đò",
};

/** Formats any of the 32 artifact base slugs with full Vietnamese diacritics (`RC18-8B-05`). */
export function formatRefiningBaseName(baseId: string): string {
  const key = baseId.trim().toLowerCase().replace(/[\s-]+/g, "_");
  const exact = ARTIFACT_BASE_NAMES[key];
  if (exact !== undefined) return exact;
  const acc = formatAccentedSlug(baseId);
  return acc !== baseId ? acc : humanizeSlug(baseId);
}

export type MultiKilnOpKind = "multi_begin" | "multi_step" | "multi_continue" | "multi_end";

/** Returns clean localized player-facing labels for multi-season kiln actions (`RC18-8B-05`). */
export function formatMultiKilnOpLabel(
  op: MultiKilnOpKind,
  isActiveSealJob: boolean,
  lang: UiLang,
): string {
  switch (op) {
    case "multi_begin":
      return uiText(lang, "Begin Job", "Mở Lò", "开启工序");
    case "multi_step":
      return uiText(lang, "Step Season", "Tiến 1 Quý", "推进一季");
    case "multi_continue":
      return uiText(lang, "Resume", "Tiếp Tục", "继续工序");
    case "multi_end":
      return isActiveSealJob
        ? uiText(lang, "Cancel Sealing", "Hủy Phong Ấn", "取消封印")
        : uiText(lang, "Cancel Job", "Hủy Lò", "取消工序");
  }
}

export const MULTI_JOB_KINDS: readonly string[] = [
  "seal_phu_bao",
];

export const REFINING_FORGE_ICON = resolveBuildingIcon("artifact_forge");
export const REFINING_ALCHEMY_ICON = resolveBuildingIcon("alchemy_hall");
export const REFINING_DIAGRAM_ICON = "/assets/icons/items/diagram_manual.png";
export const REFINING_LT_ICON = "/assets/icons/hud/res_linh_thach.png";

export const REFINING_TABS: ReadonlyArray<{
  readonly id: RefiningTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
  readonly testId: string;
}> = [
  {
    id: "recipes",
    en: "Forge",
    vi: "Luyện Bảo",
    zh: "炼器",
    icon: "/assets/icons/items/artifact_phi_kiem.png",
    testId: "refining-tab-recipes",
  },
  {
    id: "alchemy",
    en: "Alchemy",
    vi: "Luyện Đan",
    zh: "炼丹",
    icon: "/assets/icons/items/pill_tu_khi_dan.png",
    testId: "refining-tab-alchemy",
  },
  {
    id: "items",
    en: "Temper & Nurture",
    vi: "Ôn Dưỡng",
    zh: "温养",
    icon: "/assets/icons/items/artifact_chuong.png",
    testId: "refining-tab-items",
  },
  {
    id: "kiln",
    en: "Named Forge",
    vi: "Danh Bảo",
    zh: "名器",
    icon: "/assets/icons/items/diagram_manual.png",
    testId: "refining-tab-kiln",
  },
];

export interface AlchemyIngredientSpec {
  readonly herb?: string;
  readonly element?: string;
  readonly value?: number;
  readonly usual?: string;
  readonly minAge?: number;
  readonly qty?: number;
}

export interface AlchemyRecipeMeta {
  readonly id: string;
  readonly name: string;
  readonly ingredients: readonly AlchemyIngredientSpec[];
  readonly yieldQty: number;
  readonly toxicity: number;
  readonly effectType: string;
  readonly effectValue: number;
  readonly minLevel: number;
  readonly desc: string;
}

let alchemyMetaPromise: Promise<ReadonlyMap<string, AlchemyRecipeMeta>> | null = null;

/** Loads read-only alchemy ingredient, effect, yield & toxicity metadata from `items_recipes.json`. */
export function loadAlchemyRecipeMeta(): Promise<ReadonlyMap<string, AlchemyRecipeMeta>> {
  if (alchemyMetaPromise !== null) return alchemyMetaPromise;
  if (typeof fetch !== "function") return Promise.resolve(new Map());
  alchemyMetaPromise = fetch("/assets/data/items_recipes.json")
    .then(async (res) => {
      if (!res.ok) {
        alchemyMetaPromise = null;
        return new Map<string, AlchemyRecipeMeta>();
      }
      const raw = (await res.json()) as { readonly recipes?: unknown };
      const map = new Map<string, AlchemyRecipeMeta>();
      const list = Array.isArray(raw.recipes) ? raw.recipes : [];
      for (const entry of list) {
        if (typeof entry !== "object" || entry === null) continue;
        const r = entry as {
          id?: unknown;
          name?: unknown;
          ingredients?: unknown;
          yield?: unknown;
          toxicity?: unknown;
          min_level?: unknown;
          desc?: unknown;
          effect?: { type?: unknown; value?: unknown };
        };
        if (typeof r.id !== "string" || r.id.length === 0) continue;
        const ingredients: AlchemyIngredientSpec[] = [];
        if (Array.isArray(r.ingredients)) {
          for (const ing of r.ingredients) {
            if (typeof ing !== "object" || ing === null) continue;
            const o = ing as Record<string, unknown>;
            ingredients.push({
              ...(typeof o.herb === "string" ? { herb: o.herb } : {}),
              ...(typeof o.element === "string" ? { element: o.element } : {}),
              ...(typeof o.value === "number" ? { value: o.value } : {}),
              ...(typeof o.usual === "string" ? { usual: o.usual } : {}),
              ...(typeof o.min_age === "number" ? { minAge: o.min_age } : {}),
              ...(typeof o.qty === "number" ? { qty: o.qty } : {}),
            });
          }
        }
        map.set(r.id, {
          id: r.id,
          name: typeof r.name === "string" ? r.name : humanizeSlug(r.id),
          ingredients,
          yieldQty: typeof r.yield === "number" && Number.isFinite(r.yield) ? r.yield : 1,
          toxicity: typeof r.toxicity === "number" && Number.isFinite(r.toxicity) ? r.toxicity : 0,
          effectType: typeof r.effect?.type === "string" ? r.effect.type : "",
          effectValue: typeof r.effect?.value === "number" ? r.effect.value : 0,
          minLevel: typeof r.min_level === "number" ? r.min_level : 1,
          desc: typeof r.desc === "string" ? r.desc : "",
        });
      }
      return map;
    })
    .catch(() => {
      alchemyMetaPromise = null;
      return new Map<string, AlchemyRecipeMeta>();
    });
  return alchemyMetaPromise;
}

/** Formats concise localized alchemy pill effect text (`W21-09-04`, `W21b`). */
export function formatAlchemyEffectSummary(
  meta: AlchemyRecipeMeta,
  lang: UiLang,
  known = true,
): string {
  switch (meta.effectType) {
    case "tu_vi":
      return uiText(lang, `+${meta.effectValue} Cultivation`, `+${meta.effectValue} Tu Vi`, `+${meta.effectValue} 修为`);
    case "dan_doc":
      return uiText(lang, `${meta.effectValue} Toxicity`, `${meta.effectValue} Đan Độc`, `${meta.effectValue} 丹毒`);
    case "heal_pct":
      return uiText(lang, `Heal ${meta.effectValue}% HP`, `Hồi ${meta.effectValue}% Khí Huyết`, `回复 ${meta.effectValue}% 气血`);
    case "breakthrough":
      if (meta.effectValue <= 0) {
        return known
          ? uiText(lang, "Realm Breakthrough", "Đột Phá Cảnh Giới", "境界突破")
          : uiText(lang, "Locked recipe", "Đan phương chưa mở", "未解锁丹方");
      }
      return uiText(lang, `+${meta.effectValue}% Breakthrough`, `+${meta.effectValue}% Đột Phá`, `+${meta.effectValue}% 突破率`);
    case "lifespan":
      return uiText(lang, `+${meta.effectValue}y Lifespan`, `+${meta.effectValue} năm Thọ Nguyên`, `+${meta.effectValue} 年寿元`);
    default:
      return meta.desc.length > 0 ? meta.desc : humanizeSlug(meta.effectType || "pill");
  }
}

const ELEMENT_EN_GLOSS: Readonly<Record<string, string>> = {
  kim: "Metal", moc: "Wood", thuy: "Water", hoa: "Fire", tho: "Earth",
  bang: "Ice", loi: "Lightning", phong: "Wind", quang: "Light", am: "Dark", hon_don: "Chaos",
};

/** Formats element label with English gloss when in EN locale (`W21-09-11`). */
export function formatRefiningElementLabel(element: string, lang: UiLang): string {
  const key = element.trim().toLowerCase();
  if (key.length === 0) return uiText(lang, "Neutral", "Trung Tính", "无属性");
  const acc = formatAccentedSlug(key);
  const gloss = ELEMENT_EN_GLOSS[key];
  return lang === "en" && gloss !== undefined ? `${acc} (${gloss})` : acc;
}

/** Picks the lowest-tier qualifying owned material ID for `Auto-Fill` (`W21-09-01`). */
export function findAutoFillMaterialIds(
  invItems: readonly ItemCardDto[],
): readonly string[] {
  const candidates = invItems.filter((it) => {
    if (it.equipped || it.reserved || it.consigned) return false;
    if (it.qty <= 0) return false;
    const k = it.kind.trim().toLowerCase();
    return (
      k.includes("material") ||
      k.includes("ore") ||
      k.includes("core") ||
      k.includes("beast_material") ||
      k === "herb" ||
      k === "mat"
    );
  });
  if (candidates.length === 0) return [];
  candidates.sort((a, b) => (a.rarity ?? 0) - (b.rarity ?? 0) || (a.tier ?? 0) - (b.tier ?? 0) || (a.value_lt ?? 0) - (b.value_lt ?? 0));
  const best = candidates[0];
  return best !== undefined ? [best.id] : [];
}

/** Returns true only for exact Alchemy category recipes (avoids `"dan"`/`"pill"` collisions on 24 artifacts). */
export function isAlchemyRecipe(rec: Pick<RefiningRecipeDto, "category" | "recipe_id" | "name">): boolean {
  return rec.category.trim().toLowerCase() === "alchemy";
}

/** Resolves a verified painted icon for a refining recipe row. */
export function resolveRecipeIcon(rec: Pick<RefiningRecipeDto, "recipe_id" | "category" | "tier" | "name">): string {
  return resolveItemIcon(rec.recipe_id, isAlchemyRecipe(rec) ? "pill" : "artifact", null, rec.tier);
}

export const REFINING_SCREEN_STYLE: CSSProperties = {
  position: "relative",
  display: "flex",
  flexDirection: "column",
  gap: 10,
  minHeight: "100%",
};

export const REFINING_SCROLL_STYLE: CSSProperties = {
  position: "relative",
  zIndex: 10,
  display: "flex",
  flexDirection: "column",
  gap: 10,
};

export const REFINING_SOCKET_STYLE: CSSProperties = {
  width: 38,
  height: 38,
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
