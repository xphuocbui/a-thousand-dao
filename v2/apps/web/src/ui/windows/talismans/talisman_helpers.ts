/**
 * Verified painted asset paths, 3-tab specs, category filter chips, and read-only
 * `crafting_talismans.json` metadata loader for Talisman Hall (`talismans/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero placeholder frames.
 */

import type { CSSProperties } from "react";
import { resolveBuildingIcon, resolveItemIcon } from "../../components/index.js";
import { uiText, type UiLang } from "../../components/panel_styles.js";
import { formatAccentedSlug } from "../character/character_helpers.js";
import {
  GUARD_OPTIONS,
  VALID_UTILITY_CONTEXTS,
  buildTalismanGuardCommand,
  buildUnslotTalismanCommand,
  formatTalismanRangeLabel,
  formatTalismanTierLabel,
  sumQualifyingTalismanMaterialsLt,
} from "./talisman_logic.js";

export {
  GUARD_OPTIONS,
  VALID_UTILITY_CONTEXTS,
  buildTalismanGuardCommand,
  buildUnslotTalismanCommand,
  formatTalismanRangeLabel,
  formatTalismanTierLabel,
  sumQualifyingTalismanMaterialsLt,
};

export type TalismanTabId = "draw" | "arsenal" | "guards";
export type TalismanCategoryChipId = "all" | "slotted_combat" | "fight_prep" | "world_utility";

export interface TalismanCatalogMeta {
  readonly id: string;
  readonly category: string;
  readonly desc: string;
  readonly yieldBase: number;
  readonly baseValue: number;
}

export const TALISMAN_CATEGORY_CHIPS: ReadonlyArray<{
  readonly id: TalismanCategoryChipId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}> = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
  { id: "slotted_combat", en: "Slotted Combat", vi: "Chiến Phù", zh: "战斗符箓" },
  { id: "fight_prep", en: "Fight Prep", vi: "Chuẩn Bị", zh: "战前准备" },
  { id: "world_utility", en: "World Utility", vi: "Hành Tẩu", zh: "行旅奇用" },
];

let talismanCatalogPromise: Promise<ReadonlyMap<string, TalismanCatalogMeta>> | null = null;
let materialRarityPromise: Promise<ReadonlyMap<string, number>> | null = null;

/** Tables from `crafting_talismans.json`, used only for tiers the server does not quote. */
export interface TalismanCatalogConfig {
  readonly vMatTable: readonly number[];
  readonly minRarityTable: readonly number[];
  readonly xpBaseTable: readonly number[];
  readonly valueScale: readonly number[];
  readonly minLevelByTier: readonly number[];
  readonly failXpFraction: number;
}

export const DEFAULT_TALISMAN_CONFIG: TalismanCatalogConfig = {
  vMatTable: [10, 55, 300, 1600, 9000],
  minRarityTable: [1, 2, 3, 4, 4],
  xpBaseTable: [25, 50, 100, 180, 280],
  valueScale: [1, 6, 35, 200, 1200],
  minLevelByTier: [0, 2, 4, 6, 8],
  failXpFraction: 0.5,
};

function numberTable(raw: unknown, fallback: readonly number[]): readonly number[] {
  if (!Array.isArray(raw)) return fallback;
  const out = raw.filter((n): n is number => typeof n === "number" && Number.isFinite(n));
  return out.length > 0 ? out : fallback;
}

let cachedTalismanConfig: TalismanCatalogConfig = DEFAULT_TALISMAN_CONFIG;

/** Returns the cached `crafting_talismans.json` formula config (with safe defaults). */
export function getCachedTalismanConfig(): TalismanCatalogConfig {
  return cachedTalismanConfig;
}

const ELEMENT_EN_GLOSS: Readonly<Record<string, string>> = {
  kim: "Metal", moc: "Wood", thuy: "Water", hoa: "Fire", tho: "Earth",
  bang: "Ice", loi: "Lightning", phong: "Wind", quang: "Light", am: "Dark", hon_don: "Chaos",
};

/** Formats element label with EN gloss (`Hỏa (Fire)`) or localized Neutral (`W21-09-10/11`). */
export function formatTalismanElementLabel(element: string, lang: UiLang): string {
  const key = element.trim().toLowerCase();
  if (key.length === 0) return uiText(lang, "Neutral", "Trung Tính", "无属性");
  const acc = formatAccentedSlug(key);
  const gloss = ELEMENT_EN_GLOSS[key];
  return lang === "en" && gloss !== undefined ? `${acc} (${gloss})` : acc;
}

/** Loads read-only talisman category & description metadata from `crafting_talismans.json`. */
export function loadTalismanCatalogMeta(): Promise<ReadonlyMap<string, TalismanCatalogMeta>> {
  if (talismanCatalogPromise !== null) return talismanCatalogPromise;
  if (typeof fetch !== "function") {
    return Promise.resolve(new Map());
  }
  talismanCatalogPromise = fetch("/assets/data/crafting_talismans.json")
    .then(async (res) => {
      if (!res.ok) {
        talismanCatalogPromise = null;
        return new Map<string, TalismanCatalogMeta>();
      }
      const raw = (await res.json()) as {
        readonly talisman_value_scale?: unknown;
        readonly min_level_by_tier?: unknown;
        readonly fail_xp_fraction?: unknown;
        readonly V_mat_talisman?: unknown;
        readonly min_rarity?: unknown;
        readonly xp_base?: unknown;
        readonly talismans?: unknown;
      };
      cachedTalismanConfig = {
        vMatTable: numberTable(raw.V_mat_talisman, DEFAULT_TALISMAN_CONFIG.vMatTable),
        minRarityTable: numberTable(raw.min_rarity, DEFAULT_TALISMAN_CONFIG.minRarityTable),
        xpBaseTable: numberTable(raw.xp_base, DEFAULT_TALISMAN_CONFIG.xpBaseTable),
        valueScale: numberTable(raw.talisman_value_scale, DEFAULT_TALISMAN_CONFIG.valueScale),
        minLevelByTier: numberTable(raw.min_level_by_tier, DEFAULT_TALISMAN_CONFIG.minLevelByTier),
        failXpFraction: typeof raw.fail_xp_fraction === "number" && Number.isFinite(raw.fail_xp_fraction) ? raw.fail_xp_fraction : DEFAULT_TALISMAN_CONFIG.failXpFraction,
      };
      const map = new Map<string, TalismanCatalogMeta>();
      if (Array.isArray(raw.talismans)) {
        for (const item of raw.talismans) {
          if (typeof item !== "object" || item === null) continue;
          const t = item as {
            id?: unknown;
            category?: unknown;
            desc?: unknown;
            yield_base?: unknown;
            base_value?: unknown;
          };
          if (typeof t.id !== "string" || t.id.length === 0) continue;
          map.set(t.id, {
            id: t.id,
            category: typeof t.category === "string" ? t.category : "world_utility",
            desc: typeof t.desc === "string" ? t.desc : "",
            yieldBase: typeof t.yield_base === "number" && Number.isFinite(t.yield_base) ? t.yield_base : 1,
            baseValue: typeof t.base_value === "number" && Number.isFinite(t.base_value) ? t.base_value : 0,
          });
        }
      }
      return map;
    })
    .catch(() => {
      talismanCatalogPromise = null;
      return new Map<string, TalismanCatalogMeta>();
    });
  return talismanCatalogPromise;
}

/** Parses `items_materials.json` into a `template_id -> rarity` lookup map (`R23-WEB-P1-02`). */
export function parseMaterialRarityMap(raw: unknown): ReadonlyMap<string, number> {
  const map = new Map<string, number>();
  if (typeof raw !== "object" || raw === null) return map;
  const list = (raw as { readonly materials?: unknown }).materials;
  if (!Array.isArray(list)) return map;
  for (const entry of list) {
    if (typeof entry !== "object" || entry === null) continue;
    const item = entry as { readonly id?: unknown; readonly rarity?: unknown };
    if (typeof item.id !== "string" || item.id.length === 0) continue;
    if (typeof item.rarity !== "number" || !Number.isFinite(item.rarity) || item.rarity <= 0) continue;
    map.set(item.id, Math.trunc(item.rarity));
  }
  return map;
}

/** Templates `items_materials.json` ships without an element: they can never serve as an elemental catalyst. */
export const NEUTRAL_MATERIAL_TEMPLATES: ReadonlySet<string> = new Set([
  "linh_thach_khoang", "yeu_dan", "yeu_cot", "yeu_thu_bi", "linh_tuyen_thuy", "yeu_vuong_cot", "hoa_hinh_yeu_dan", "yeu_dan_kim", "yeu_hon_tinh",
]);

let cachedMaterialElements: ReadonlyMap<string, string> = new Map();

/** Returns the `template_id -> element` map filled by `loadTalismanMaterialRarities` (`""` is neutral). */
export function getCachedMaterialElements(): ReadonlyMap<string, string> {
  return cachedMaterialElements;
}

/** Parses `items_materials.json` into a `template_id -> element` map, keeping neutral materials as `""`. */
export function parseMaterialElementMap(raw: unknown): ReadonlyMap<string, string> {
  const map = new Map<string, string>();
  const list = typeof raw === "object" && raw !== null ? (raw as { readonly materials?: unknown }).materials : undefined;
  if (!Array.isArray(list)) return map;
  for (const entry of list) {
    if (typeof entry !== "object" || entry === null) continue;
    const item = entry as { readonly id?: unknown; readonly element?: unknown };
    if (typeof item.id !== "string" || typeof item.element !== "string") continue;
    map.set(item.id.trim().toLowerCase(), item.element.trim().toLowerCase());
  }
  return map;
}

/** Loads read-only material template rarities (and elements) from `items_materials.json` (`R23-WEB-P1-02`). */
export function loadTalismanMaterialRarities(): Promise<ReadonlyMap<string, number>> {
  if (materialRarityPromise !== null) return materialRarityPromise;
  if (typeof fetch !== "function") {
    return Promise.resolve(new Map());
  }
  materialRarityPromise = fetch("/assets/data/items_materials.json")
    .then(async (res) => {
      if (!res.ok) {
        materialRarityPromise = null;
        return new Map<string, number>();
      }
      const raw: unknown = await res.json();
      cachedMaterialElements = parseMaterialElementMap(raw);
      return parseMaterialRarityMap(raw);
    })
    .catch(() => {
      materialRarityPromise = null;
      return new Map<string, number>();
    });
  return materialRarityPromise;
}

export const TALISMAN_HALL_ICON = resolveBuildingIcon("talisman_hall");
export const TALISMAN_SEAL_ICON = "/assets/ui/ornaments/seal_vermilion.png";
export const TALISMAN_MANUAL_ICON = "/assets/icons/items/diagram_manual.png";
export const TALISMAN_PHU_BAO_ICON = "/assets/icons/items/talisman_phu_bao.png";

export const TALISMAN_TABS: ReadonlyArray<{
  readonly id: TalismanTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly icon: string;
  readonly testId: string;
}> = [
  {
    id: "draw",
    en: "Draw",
    vi: "Vẽ Phù",
    zh: "绘符",
    icon: "/assets/icons/items/talisman_hoa_cau.png",
    testId: "talismans-tab-draw",
  },
  {
    id: "arsenal",
    en: "Arsenal",
    vi: "Phù Khố",
    zh: "符库",
    icon: "/assets/icons/items/talisman_pha_canh.png",
    testId: "talismans-tab-arsenal",
  },
  {
    id: "guards",
    en: "Wards & Guards",
    vi: "Hộ Thân",
    zh: "护身",
    icon: "/assets/icons/items/talisman_kim_cuong.png",
    testId: "talismans-tab-guards",
  },
];

/** Resolves a verified painted icon URL for a talisman pattern or crafted talisman item. */
export function resolveTalismanIcon(
  id: string,
  isPhuBao: boolean,
  element?: string | null,
): string {
  if (isPhuBao) return TALISMAN_PHU_BAO_ICON;
  return resolveItemIcon(id, "talisman", element ?? null);
}

export const TALISMAN_SCREEN_STYLE: CSSProperties = {
  position: "relative",
  display: "flex",
  flexDirection: "column",
  gap: 10,
  minHeight: "100%",
};

export const TALISMAN_SCROLL_STYLE: CSSProperties = {
  position: "relative",
  zIndex: 10,
  display: "flex",
  flexDirection: "column",
  gap: 10,
  flex: 1,
};

export const TALISMAN_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 7,
  padding: "8px 10px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  fontSize: "var(--ttd-text-compact)",
};

export const TALISMAN_CHIP_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  padding: "3px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-dim)",
  backgroundColor: "var(--ttd-lacquer-header)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-xs)",
};

export const TALISMAN_SOCKET_STYLE: CSSProperties = {
  width: 40,
  height: 40,
  flexShrink: 0,
  borderRadius: 2,
  border: "1.5px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-meter-trough)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  overflow: "hidden",
  boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
};
