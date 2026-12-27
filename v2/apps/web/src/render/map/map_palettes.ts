/**
 * Cartographic palettes and 705-province RGBA DataTexture packing for all 10 distinct map lenses.
 *
 * Luminous Song-atlas pastel mineral pigments harmonized with `ui_hud.json`
 * (`sect_colours`, `political_alpha: 0.35`, `sect_realms_alpha: 0.42`) and `v1/01_map.png`
 * so the painted parchment relief, mountains, and forests remain airy and crisp underneath.
 * Strictly zero raw hex strings outside `rosewood.css`.
 */

import type { MapProvinceCell } from "@ttd/bridge-types";

export type RgbNorm = readonly [number, number, number];

export const PALETTE_TEX_WIDTH = 1024;
export const MAX_PROVINCE_ID = 705;

/** All 10 canonical campaign map lenses (`IC-X01` / `RC607-P1-08`). */
export const MAP_LENSES = [
  "sect_realms",
  "geography",
  "qi_density",
  "population",
  "tax_base",
  "great_projects",
  "danger_beasts",
  "trade_routes",
  "diplomatic",
  "calamity",
] as const;

export type MapLensId = (typeof MAP_LENSES)[number];

export interface LensLegendSwatch {
  readonly id: string;
  readonly key: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly swatchVar: string;
}

/** Returns dynamic Row 1 swatch legend entries for the active lens (`RC607-P1-08`, `RC7A-P1-04`). */
export function getActiveLensLegendSwatches(lens: MapLensId): readonly LensLegendSwatch[] {
  switch (lens) {
    case "geography":
      return [
        { id: "lowland", key: "ui.map.lens.legend_lowland", en: "Lowlands", vi: "Đồng bằng", zh: "平原低地", swatchVar: "var(--ttd-jade)" },
        { id: "highland", key: "ui.map.lens.legend_highland", en: "Highlands", vi: "Cao nguyên", zh: "山岭高原", swatchVar: "var(--ttd-amber-wood)" },
        { id: "water", key: "ui.map.lens.legend_rivers_coast", en: "Rivers & Coast", vi: "Sông & Bờ biển", zh: "江河水系", swatchVar: "var(--ttd-el-water)" },
      ];
    case "qi_density":
      return [
        { id: "sparse", key: "ui.map.lens.legend_low_power", en: "Low Density", vi: "Mật Độ Thấp", zh: "灵气稀薄", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "rich", key: "ui.map.lens.legend_rich_qi", en: "Rich Qi", vi: "Linh Khí Dồi Dào", zh: "灵脉充沛", swatchVar: "var(--ttd-lens-rich-qi, var(--ttd-jade))" },
      ];
    case "population":
      return [
        { id: "low", key: "ui.map.lens.legend_sparse_pop", en: "Low Density", vi: "Thưa thớt", zh: "稀少", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "dense", key: "ui.map.lens.legend_thriving", en: "Thriving", vi: "Phồn Thịnh", zh: "人烟稠密", swatchVar: "var(--ttd-lens-pop-high, var(--ttd-cinnabar-light))" },
      ];
    case "tax_base":
      return [
        { id: "modest", key: "ui.map.lens.legend_modest", en: "Modest", vi: "Khiêm tốn", zh: "薄产", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "prosperous", key: "ui.map.lens.legend_thriving", en: "Thriving", vi: "Phồn Thịnh", zh: "繁盛富庶", swatchVar: "var(--ttd-brass-bright)" },
      ];
    case "great_projects":
      return [
        { id: "none", key: "ui.map.lens.legend_standard_land", en: "Standard Land", vi: "Đất thường", zh: "寻常州郡", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "active", key: "ui.map.lens.great_projects.label", en: "Great Projects", vi: "Đại công trình", zh: "大型工程", swatchVar: "var(--ttd-brass-bright)" },
      ];
    case "danger_beasts":
      return [
        { id: "rich_qi", key: "ui.map.lens.legend_rich_qi", en: "Rich Qi", vi: "Linh Khí Dồi Dào", zh: "灵脉充沛", swatchVar: "var(--ttd-lens-rich-qi, var(--ttd-jade))" },
        { id: "root_match", key: "ui.map.lens.legend_root_match", en: "Root Match", vi: "Hợp Linh Căn", zh: "灵根契合", swatchVar: "var(--ttd-el-water)" },
        { id: "safe", key: "ui.map.lens.legend_safe", en: "Safe", vi: "An toàn", zh: "安宁", swatchVar: "var(--ttd-amber-wood)" },
        { id: "danger", key: "ui.map.lens.legend_danger_tide", en: "High Danger / Beast Tide", vi: "Hiểm Nguy Cao / Thú Triều", zh: "妖兽险境", swatchVar: "var(--ttd-cinnabar)" },
      ];
    case "trade_routes":
      return [
        { id: "thriving", key: "ui.map.lens.legend_thriving", en: "Thriving", vi: "Phồn Thịnh", zh: "繁盛", swatchVar: "var(--ttd-jade)" },
        { id: "moderate", key: "ui.map.lens.legend_moderate", en: "Moderate", vi: "Trung Bình", zh: "平稳", swatchVar: "var(--ttd-amber-wood)" },
        { id: "struggling", key: "ui.map.lens.legend_struggling", en: "Struggling", vi: "Khó Khăn", zh: "困顿", swatchVar: "var(--ttd-ink-muted)" },
        { id: "road", key: "ui.map.lens.legend_trade_flow", en: "Trade Flow", vi: "Luồng Giao Thương", zh: "官道商路", swatchVar: "var(--ttd-brass-bright)" },
        { id: "hub", key: "ui.map.lens.legend_trade_hub", en: "Trade Hub", vi: "Thương Trấn", zh: "交易枢纽", swatchVar: "var(--ttd-lens-trade-hub, var(--ttd-brass-bright))" },
        { id: "shortage", key: "ui.map.lens.legend_shortage", en: "Shortage", vi: "Thiếu Hụt", zh: "短缺", swatchVar: "var(--ttd-cinnabar)" },
      ];
    case "diplomatic":
      return [
        { id: "war", key: "ui.map.lens.legend_at_war", en: "At War", vi: "Đang Giao Chiến", zh: "交战", swatchVar: "var(--ttd-lens-war, var(--ttd-cinnabar))" },
        { id: "feud", key: "ui.map.lens.legend_feud", en: "Feud", vi: "Thù Oán", zh: "仇怨", swatchVar: "var(--ttd-lens-feud, var(--ttd-amber-wood))" },
        { id: "ally", key: "ui.map.lens.legend_ally", en: "Pact / Ally", vi: "Minh Ước / Đồng Minh", zh: "盟友", swatchVar: "var(--ttd-lens-ally, var(--ttd-jade))" },
        { id: "neutral", key: "ui.map.lens.legend_neutral", en: "Neutral", vi: "Trung lập", zh: "中立", swatchVar: "var(--ttd-parchment-recess)" },
      ];
    case "calamity":
      return [
        { id: "calm", key: "ui.map.lens.legend_calm_era", en: "Calm Era", vi: "Bình yên", zh: "太平", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "scarred", key: "ui.map.lens.legend_calamity_scarred", en: "Calamity Scarred", vi: "Vết tích kiếp nạn", zh: "劫痕未消", swatchVar: "var(--ttd-el-dark)" },
        { id: "active", key: "ui.map.lens.legend_active_calamity", en: "Active Calamity", vi: "Thiên tai hoành hành", zh: "大劫降临", swatchVar: "var(--ttd-cinnabar)" },
      ];
    case "sect_realms":
    default:
      return [
        { id: "great_sect", key: "ui.map.lens.legend_sect_held", en: "Sect Territory", vi: "Lãnh Địa Tông Môn", zh: "大宗疆域", swatchVar: "var(--ttd-brass-bright)" },
        { id: "seat", key: "ui.map.lens.legend_great_seat", en: "Great Seat", vi: "Sơn môn", zh: "宗门驻地", swatchVar: "var(--ttd-jade)" },
        { id: "unclaimed", key: "ui.map.lens.legend_terrain_wilds", en: "Wilds & Realms", vi: "Hoang Dã & Bí Cảnh", zh: "无主荒域", swatchVar: "var(--ttd-parchment-recess)" },
      ];
  }
}

/** Exact v1 `_ensure_land_desat_mask()` sepia-slate land veil opacity (`140 / 255`). */
export const ANALYTICAL_LAND_DESAT_ALPHA = 140 / 255;

/** Shader uniform overrides driving visual differentiation across all 10 map lenses. */
export interface LensShaderParams {
  readonly washScale: number;
  readonly qiEssenceStrength: number;
  readonly reliefStrength: number;
  readonly riverStrength: number;
  readonly roadOverlay: number;
  readonly dangerOverlay: number;
  readonly elevTint: number;
  readonly weaveIntensity: number;
  /** Near-zoom opacity floor for the province tint (0.45 for political terrain, 1.0 for analytical lenses). */
  readonly nearTintFloor: number;
  /** Land-only warm sepia-slate veil opacity (0.0 on terrain/geography, 0.549 on analytical lenses). */
  readonly landDesatAlpha: number;
}

/** Returns shader mode parameters for each of the 10 distinct map lenses. */
export function getLensShaderParams(lens: MapLensId): LensShaderParams {
  switch (lens) {
    case "geography":
      return {
        washScale: 0.16, qiEssenceStrength: 0.18, reliefStrength: 0.44, riverStrength: 0.95,
        roadOverlay: 0.12, dangerOverlay: 0.0, elevTint: 0.34, weaveIntensity: 0.18,
        nearTintFloor: 1.0, landDesatAlpha: 0.0,
      };
    case "qi_density":
      return {
        washScale: 0.92, qiEssenceStrength: 1.35, reliefStrength: 0.24, riverStrength: 0.82,
        roadOverlay: 0.0, dangerOverlay: 0.0, elevTint: 0.0, weaveIntensity: 1.0,
        nearTintFloor: 1.0, landDesatAlpha: ANALYTICAL_LAND_DESAT_ALPHA,
      };
    case "population":
      return {
        washScale: 0.92, qiEssenceStrength: 0.14, reliefStrength: 0.20, riverStrength: 0.72,
        roadOverlay: 0.16, dangerOverlay: 0.0, elevTint: 0.0, weaveIntensity: 0.16,
        nearTintFloor: 1.0, landDesatAlpha: ANALYTICAL_LAND_DESAT_ALPHA,
      };
    case "tax_base":
      return {
        washScale: 1.0, qiEssenceStrength: 0.14, reliefStrength: 0.18, riverStrength: 0.72,
        roadOverlay: 0.24, dangerOverlay: 0.0, elevTint: 0.0, weaveIntensity: 0.16,
        nearTintFloor: 1.0, landDesatAlpha: ANALYTICAL_LAND_DESAT_ALPHA,
      };
    case "great_projects":
      return {
        washScale: 0.82, qiEssenceStrength: 0.32, reliefStrength: 0.26, riverStrength: 0.70,
        roadOverlay: 0.20, dangerOverlay: 0.0, elevTint: 0.06, weaveIntensity: 0.36,
        nearTintFloor: 1.0, landDesatAlpha: ANALYTICAL_LAND_DESAT_ALPHA,
      };
    case "danger_beasts":
      return {
        washScale: 1.0, qiEssenceStrength: 1.0, reliefStrength: 0.22, riverStrength: 0.72,
        roadOverlay: 0.0, dangerOverlay: 0.0, elevTint: 0.0, weaveIntensity: 1.0,
        nearTintFloor: 1.0, landDesatAlpha: ANALYTICAL_LAND_DESAT_ALPHA,
      };
    case "trade_routes":
      return {
        washScale: 1.0, qiEssenceStrength: 0.10, reliefStrength: 0.18, riverStrength: 0.82,
        roadOverlay: 1.0, dangerOverlay: 0.0, elevTint: 0.0, weaveIntensity: 0.14,
        nearTintFloor: 1.0, landDesatAlpha: ANALYTICAL_LAND_DESAT_ALPHA,
      };
    case "diplomatic":
      return {
        washScale: 0.96, qiEssenceStrength: 0.22, reliefStrength: 0.22, riverStrength: 0.68,
        roadOverlay: 0.16, dangerOverlay: 0.0, elevTint: 0.0, weaveIntensity: 0.26,
        nearTintFloor: 1.0, landDesatAlpha: ANALYTICAL_LAND_DESAT_ALPHA,
      };
    case "calamity":
      return {
        washScale: 0.92, qiEssenceStrength: 0.16, reliefStrength: 0.30, riverStrength: 0.62,
        roadOverlay: 0.0, dangerOverlay: 0.48, elevTint: 0.06, weaveIntensity: 0.22,
        nearTintFloor: 1.0, landDesatAlpha: ANALYTICAL_LAND_DESAT_ALPHA,
      };
    case "sect_realms":
    default:
      // v1 draws rivers at 0.9 strength, qi veins/ribbons at full strength, and skips relief multiply on painted land.
      return {
        washScale: 1.0, qiEssenceStrength: 1.0, reliefStrength: 0.0, riverStrength: 0.90,
        roadOverlay: 0.0, dangerOverlay: 0.0, elevTint: 0.0, weaveIntensity: 1.0,
        nearTintFloor: 0.45, landDesatAlpha: 0.0,
      };
  }
}

const LENS_ALIASES: Readonly<Record<string, MapLensId>> = {
  geography: "geography", terrain: "geography", biomes: "geography", biome: "geography",
  qi_density: "qi_density", spirit: "qi_density", qi: "qi_density", density: "qi_density",
  population: "population",
  tax_base: "tax_base", production: "tax_base", development: "tax_base", dev: "tax_base", prosperity: "tax_base", wealth: "tax_base",
  great_projects: "great_projects", works: "great_projects", projects: "great_projects",
  monuments: "great_projects", wonders: "great_projects", titans_relics: "great_projects",
  danger_beasts: "danger_beasts", danger: "danger_beasts", beasts: "danger_beasts",
  qi_danger: "danger_beasts", legacy_ruins: "danger_beasts",
  trade_routes: "trade_routes", trade: "trade_routes", goods: "trade_routes",
  economy: "trade_routes", market_auctions: "trade_routes",
  diplomatic: "diplomatic", diplomatic_war: "diplomatic", wars: "diplomatic",
  war: "diplomatic", diplomacy: "diplomatic", influence: "diplomatic", travelers: "diplomatic",
  calamity: "calamity", calamities: "calamity", era: "calamity", live_dramas: "calamity",
  political: "sect_realms", politics: "sect_realms", sects: "sect_realms", sect_realms: "sect_realms",
};

/** Normalizes all 10 canonical lens IDs and bidirectional Rust/v1 aliases (`IC-X01` / `RC607-P1-08`). */
export function normalizeLensId(lens: string): MapLensId {
  return LENS_ALIASES[lens.trim().toLowerCase()] ?? "sect_realms";
}

/** Exact v1 `assets/data/ui_hud.json` `sect_colours` in canonical `great_sect_keys` slot order (1..=7). */
export const SECT_REALM_PALETTE: readonly RgbNorm[] = [
  [0.722, 0.573, 0.227], // 1. thien_xu    Warm Imperial Ochre-Gold
  [0.184, 0.498, 0.525], // 2. tung_dao    Pine Teal-Jade
  [0.784, 0.518, 0.353], // 3. lac_ha      Sunset Terracotta-Amber
  [0.420, 0.290, 0.549], // 4. thinh_vu    Wisteria Plum
  [0.247, 0.373, 0.659], // 5. bang_tam    Frost Cobalt-Indigo
  [0.373, 0.627, 0.255], // 6. thuy_vi     Moss Sage Green
  [0.659, 0.180, 0.227], // 7. phuong_minh Cinnabar Rose-Crimson
  [0.740, 0.485, 0.560], // 8. Extended slot 8
  [0.415, 0.690, 0.735], // 9. Extended slot 9
];

/** Exact v1 `assets/data/ui_hud.json` `sect_colours_cb` for default political terrain view in colorblind mode. */
export const SECT_POLITICAL_PALETTE_CB: readonly RgbNorm[] = [
  [0.941, 0.816, 0.188], // 1. thien_xu
  [0.106, 0.310, 0.659], // 2. tung_dao
  [0.722, 0.290, 0.078], // 3. lac_ha
  [0.420, 0.580, 0.910], // 4. thinh_vu
  [0.471, 0.769, 0.961], // 5. bang_tam
  [0.902, 0.624, 0.000], // 6. thuy_vi
  [0.306, 0.165, 0.361], // 7. phuong_minh
  [0.110, 0.071, 0.329], // 8. Extended slot 8
  [0.361, 0.078, 0.196], // 9. Extended slot 9
];

/** CVD-safe Sect Realms palette matching v1 `_SECT_REALM_CARTO_PALETTE_CB` (all 36 pairs CIE Lab dE76 >= 26 under deut & prot). */
export const SECT_REALM_PALETTE_CB: readonly RgbNorm[] = [
  [0.000, 0.369, 0.761], // 1. thien_xu    Deep Cobalt Blue
  [0.863, 0.525, 0.000], // 2. tung_dao    Rich Amber-Gold
  [0.973, 0.722, 0.816], // 3. lac_ha      Light Rose-Blush Pink
  [0.110, 0.682, 0.910], // 4. thinh_vu    Crisp Sky Cyan
  [0.400, 0.078, 0.000], // 5. bang_tam    Deep Mahogany Oxblood
  [0.000, 0.573, 0.431], // 6. thuy_vi     Jade Teal Green
  [1.000, 0.969, 0.376], // 7. phuong_minh Bright Imperial Yellow
  [0.110, 0.071, 0.329], // 8. Extended slot 8 (Deep Royal Indigo)
  [0.361, 0.078, 0.196], // 9. Extended slot 9 (Deep Oxblood Wine)
];

/** Extended 4-colour pastel mineral palette for minor/additional sects. */
export const SECT_EXT_PALETTE: readonly RgbNorm[] = [
  [0.745, 0.565, 0.545],
  [0.525, 0.616, 0.710],
  [0.725, 0.627, 0.443],
  [0.553, 0.663, 0.467],
];

export const SECT_EXT_PALETTE_CB: readonly RgbNorm[] = [
  [0.118, 0.118, 0.941],
  [0.860, 0.910, 0.680],
  [0.540, 0.550, 0.675],
  [0.785, 0.490, 0.310],
];

export const MINOR_COLOR: RgbNorm = [0.690, 0.675, 0.620];
export const MINOR_COLOR_CB: RgbNorm = [0.680, 0.680, 0.650];

function lerpRgb(a: RgbNorm, b: RgbNorm, t: number): RgbNorm {
  const k = Math.min(1, Math.max(0, t));
  return [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k];
}

/** Exact v1 `map_screen.gd:_build_economy_trade_lens` 4-stop slate -> amber -> emerald -> gold ramp. */
function economyTradeRamp(norm: number, colorblind: boolean): RgbNorm {
  const m = Math.min(1, Math.max(0, norm));
  if (colorblind) {
    if (m < 0.30) return lerpRgb([0.294, 0.376, 0.451], [0.902, 0.624, 0.000], m / 0.30);
    if (m < 0.65) return lerpRgb([0.902, 0.624, 0.000], [0.000, 0.620, 0.451], (m - 0.30) / 0.35);
    return lerpRgb([0.000, 0.620, 0.451], [0.941, 0.894, 0.259], (m - 0.65) / 0.35);
  }
  if (m < 0.30) return lerpRgb([0.298, 0.353, 0.408], [0.780, 0.561, 0.208], m / 0.30);
  if (m < 0.65) return lerpRgb([0.780, 0.561, 0.208], [0.184, 0.620, 0.408], (m - 0.30) / 0.35);
  return lerpRgb([0.184, 0.620, 0.408], [0.898, 0.729, 0.255], (m - 0.65) / 0.35);
}

/** Exact v1 `map_screen.gd` Development cream-to-crimson heatmap via `sqrt(norm)`. */
function developmentRamp(norm: number, colorblind: boolean): RgbNorm {
  const t = Math.sqrt(Math.min(1, Math.max(0, norm)));
  return colorblind
    ? lerpRgb([0.953, 0.902, 0.745], [0.651, 0.251, 0.059], t)
    : lerpRgb([0.961, 0.902, 0.722], [0.620, 0.122, 0.078], t);
}

/** Exact v1 `map_screen.gd:_build_qi_danger_lens` olive-gold to emerald-teal Qi fill with cyan peak radiance. */
function qiDangerFillRamp(qiT: number, colorblind: boolean): RgbNorm {
  const t = Math.min(1, Math.max(0, qiT));
  const richCol: RgbNorm = colorblind ? [0.000, 0.620, 0.451] : [0.173, 0.541, 0.427];
  const rootCol: RgbNorm = colorblind ? [0.337, 0.706, 0.914] : [0.235, 0.651, 0.831];
  let fill = lerpRgb([0.788, 0.706, 0.447], richCol, t);
  if (t >= 0.65) {
    fill = lerpRgb(fill, rootCol, Math.min(0.45, (t - 0.65) * 0.85));
  }
  return fill;
}

function heatRamp(norm: number, lens: MapLensId, colorblind: boolean): RgbNorm {
  const t = Math.pow(Math.min(1, Math.max(0, norm)), 0.72);
  switch (lens) {
    case "qi_density":
      return colorblind
        ? lerpRgb([0.88, 0.85, 0.75], [0.18, 0.58, 0.86], t)
        : lerpRgb([0.88, 0.85, 0.75], [0.22, 0.76, 0.62], t);
    case "population":
      return colorblind
        ? lerpRgb([0.90, 0.87, 0.78], [0.30, 0.38, 0.74], t)
        : lerpRgb([0.90, 0.87, 0.78], [0.72, 0.34, 0.22], t);
    case "tax_base":
      return developmentRamp(norm, colorblind);
    case "great_projects":
      return colorblind
        ? lerpRgb([0.91, 0.88, 0.80], [0.92, 0.76, 0.20], t)
        : lerpRgb([0.91, 0.88, 0.80], [0.88, 0.69, 0.24], t);
    case "danger_beasts":
      return qiDangerFillRamp(norm, colorblind);
    case "trade_routes":
      return economyTradeRamp(norm, colorblind);
    case "diplomatic":
      return colorblind
        ? lerpRgb([0.88, 0.86, 0.80], [0.36, 0.44, 0.80], t)
        : lerpRgb([0.88, 0.86, 0.80], [0.52, 0.44, 0.72], t);
    case "calamity":
      return colorblind
        ? lerpRgb([0.89, 0.86, 0.78], [0.48, 0.18, 0.64], t)
        : lerpRgb([0.89, 0.86, 0.78], [0.58, 0.16, 0.42], t);
    case "geography":
    default:
      return lerpRgb([0.86, 0.83, 0.74], [0.68, 0.72, 0.60], t);
  }
}

/** Returns true when a place hosts a visible Great Project (stage >= 1 or completed). */
export function hasVisibleProject(place: {
  readonly project_key?: string | null | undefined;
  readonly project_stage?: number | null | undefined;
  readonly project_completed?: boolean | null | undefined;
}): boolean {
  return (
    place.project_key != null &&
    place.project_key.length > 0 &&
    ((place.project_stage ?? 0) >= 1 || place.project_completed === true)
  );
}

/** Collects province IDs hosting at least one active or completed Great Project. */
export function collectProjectProvinceIds(
  places: readonly {
    readonly province_id: number | null;
    readonly project_key?: string | null | undefined;
    readonly project_stage?: number | null | undefined;
    readonly project_completed?: boolean | null | undefined;
  }[],
): Set<number> {
  const ids = new Set<number>();
  for (let i = 0; i < places.length; i += 1) {
    const p = places[i];
    if (p !== undefined && p.province_id !== null && p.province_id > 0 && hasVisibleProject(p)) {
      ids.add(p.province_id);
    }
  }
  return ids;
}

/**
 * Finds the dominant Great Sect slot (`1..=9`) per region so unclaimed sibling wilderness provinces
 * (`color_slot === 0` with no distinct `owner_sect_id`) stay contiguous inside their region (`V04 F04`).
 */
export function computeRegionMajoritySlots(provinces: readonly MapProvinceCell[]): Map<number, number> {
  const countsByRegion = new Map<number, Map<number, number>>();
  for (let i = 0; i < provinces.length; i += 1) {
    const cell = provinces[i];
    if (cell === undefined || cell.region_id <= 0 || cell.color_slot < 1 || cell.color_slot > 9) continue;
    let map = countsByRegion.get(cell.region_id);
    if (map === undefined) {
      map = new Map<number, number>();
      countsByRegion.set(cell.region_id, map);
    }
    map.set(cell.color_slot, (map.get(cell.color_slot) ?? 0) + 1);
  }
  const out = new Map<number, number>();
  for (const [regionId, slotCounts] of countsByRegion.entries()) {
    let bestSlot = 0;
    let bestCount = 0;
    let secondCount = 0;
    for (const [slot, count] of slotCounts.entries()) {
      if (count > bestCount) {
        secondCount = bestCount;
        bestCount = count;
        bestSlot = slot;
      } else if (count > secondCount) {
        secondCount = count;
      }
    }
    if (bestSlot > 0 && bestCount > secondCount) {
      out.set(regionId, bestSlot);
    }
  }
  return out;
}

/** Builds shared Great Sect political slot maps (`1..=9`) + per-region majority fallback. */
export function buildGreatSectSlotMaps(provinces: readonly MapProvinceCell[]): {
  readonly greatSlotByHolder: Map<string, number>;
  readonly regionMajority: Map<number, number>;
} {
  const greatSlotByHolder = new Map<string, number>();
  for (let i = 0; i < provinces.length; i += 1) {
    const cell = provinces[i];
    if (cell === undefined || cell.color_slot < 1 || cell.color_slot > 9) continue;
    const owner = cell.owner_sect_id;
    const regHolder = cell.region_holder_id;
    if (owner !== null && owner.length > 0 && !greatSlotByHolder.has(owner)) {
      greatSlotByHolder.set(owner, cell.color_slot);
    }
    if (regHolder != null && regHolder.length > 0 && (owner === null || owner.length === 0 || owner === regHolder) && !greatSlotByHolder.has(regHolder)) {
      greatSlotByHolder.set(regHolder, cell.color_slot);
    }
  }
  return { greatSlotByHolder, regionMajority: computeRegionMajoritySlots(provinces) };
}

/** Resolves a province's political color slot (Great Sects `1..=9` keep own slot; minor/unclaimed inherit held region). */
export function resolvePoliticalColorSlot(
  cell: Pick<MapProvinceCell, "region_id" | "region_holder_id" | "color_slot">,
  greatSlotByHolder: ReadonlyMap<string, number>,
  regionMajority: ReadonlyMap<number, number>,
): number {
  if (cell.color_slot >= 1 && cell.color_slot <= 9) return cell.color_slot;
  const regHolder = cell.region_holder_id;
  if (regHolder != null && regHolder.length > 0) {
    const holderSlot = greatSlotByHolder.get(regHolder);
    if (holderSlot !== undefined) return holderSlot;
  }
  return regionMajority.get(cell.region_id) ?? cell.color_slot;
}

/** Resolves the display tint RGB for a single province cell under the active lens. */
export function resolveProvinceColor(
  cell: MapProvinceCell | undefined,
  lens: MapLensId,
  colorblind: boolean,
  projectProvinceIds?: ReadonlySet<number>,
  qiNormByProv?: ReadonlyMap<number, number>,
): { readonly rgb: RgbNorm; readonly alpha: number } {
  if (cell === undefined) {
    return {
      rgb: colorblind ? MINOR_COLOR_CB : MINOR_COLOR,
      alpha: lens === "geography" ? 0.08 : 0.20,
    };
  }
  if (lens === "geography") {
    return { rgb: [0.88, 0.84, 0.74], alpha: 0.08 };
  }
  if (lens === "trade_routes") {
    const m = Math.min(1, Math.max(0, cell.metric_norm));
    return { rgb: economyTradeRamp(m, colorblind), alpha: (0.46 + 0.28 * m) * 0.92 };
  }
  if (lens === "danger_beasts") {
    const rawQi = Math.min(1, Math.max(0, qiNormByProv?.get(cell.id) ?? cell.metric_norm));
    const qiT = Math.pow(rawQi, 0.85);
    return { rgb: qiDangerFillRamp(qiT, colorblind), alpha: (0.45 + 0.27 * qiT) * 0.92 };
  }
  if (lens === "tax_base") {
    const m = Math.min(1, Math.max(0, cell.metric_norm));
    return { rgb: developmentRamp(m, colorblind), alpha: Math.min(0.85, 0.35 + 0.50 * Math.sqrt(m)) };
  }
  if (lens === "diplomatic") {
    // Shade diplomatic state strictly from `metric_norm` (`IC-X01` / `RC607-P1-08`):
    // >= 0.80 war crimson, 0.50..0.79 feud amber, 0.20..0.49 ally jade, < 0.20 neutral parchment.
    const m = Math.min(1, Math.max(0, cell.metric_norm));
    if (m >= 0.80) {
      return { rgb: colorblind ? [0.84, 0.24, 0.08] : [0.78, 0.18, 0.20], alpha: 0.62 };
    }
    if (m >= 0.50) {
      return { rgb: colorblind ? [0.90, 0.62, 0.00] : [0.84, 0.56, 0.18], alpha: 0.54 };
    }
    if (m >= 0.20) {
      return { rgb: colorblind ? [0.16, 0.52, 0.84] : [0.22, 0.64, 0.44], alpha: 0.52 };
    }
    return { rgb: colorblind ? [0.80, 0.80, 0.76] : [0.82, 0.78, 0.68], alpha: 0.16 };
  }
  if (lens === "calamity") {
    // Distinct hue ramps (`RC7A-P2-07`): calm parchment (<= 0.01), purple-slate scarred (< 0.5),
    // and crimson active calamity (>= 0.5) matching `host_views.rs` (`base = 0.5` when active).
    const m = Math.min(1, Math.max(0, cell.metric_norm));
    if (m <= 0.01) {
      return { rgb: [0.89, 0.86, 0.78], alpha: 0.12 };
    }
    if (m < 0.5) {
      const t = Math.min(1, m / 0.5);
      const rgb = colorblind
        ? lerpRgb([0.56, 0.58, 0.76], [0.34, 0.24, 0.66], t)
        : lerpRgb([0.62, 0.54, 0.68], [0.40, 0.24, 0.52], t);
      return { rgb, alpha: 0.26 + 0.28 * t };
    }
    const t = Math.min(1, (m - 0.5) / 0.5);
    const rgb = colorblind
      ? lerpRgb([0.84, 0.34, 0.08], [0.70, 0.16, 0.04], t)
      : lerpRgb([0.80, 0.24, 0.22], [0.64, 0.08, 0.14], t);
    return { rgb, alpha: 0.48 + 0.26 * t };
  }
  if (lens === "great_projects") {
    // Drive province tint strictly from visible project presence (`RC7A-P3-07`).
    const hasProject = projectProvinceIds?.has(cell.id) ?? false;
    return hasProject
      ? { rgb: heatRamp(Math.max(0.92, cell.metric_norm), lens, colorblind), alpha: 0.56 }
      : { rgb: [0.91, 0.88, 0.80], alpha: 0.08 };
  }
  if (lens !== "sect_realms") {
    const rgb = heatRamp(cell.metric_norm, lens, colorblind);
    const alpha = 0.24 + 0.46 * Math.min(1, Math.max(0, cell.metric_norm));
    return { rgb, alpha };
  }
  const slot = cell.color_slot;
  if (slot >= 1 && slot <= 9) {
    const pal = colorblind ? SECT_POLITICAL_PALETTE_CB : SECT_REALM_PALETTE;
    return { rgb: pal[slot - 1] ?? MINOR_COLOR, alpha: colorblind ? 0.50 : 0.35 };
  }
  // Minor sects and unclaimed lands stay untinted in the default Terrain/political look (v1 parity).
  return {
    rgb: colorblind ? MINOR_COLOR_CB : MINOR_COLOR,
    alpha: 0.0,
  };
}

/**
 * Writes the 705-province RGBA palette buffer (`1024 x 1`, index `0` = transparent water).
 * Uploading this 4 KB buffer switches lenses with zero geometry rebuilds.
 */
export function fillProvincePaletteBuffer(
  buffer: Uint8Array,
  provinces: readonly MapProvinceCell[],
  lens: string,
  colorblind: boolean,
  projectProvinceIds?: ReadonlySet<number>,
  qiNormByProv?: ReadonlyMap<number, number>,
): void {
  const normLens = normalizeLensId(lens);
  const shaderParams = getLensShaderParams(normLens);
  const slotMaps = normLens === "sect_realms" ? buildGreatSectSlotMaps(provinces) : null;
  buffer.fill(0);

  const baseColor = colorblind ? MINOR_COLOR_CB : MINOR_COLOR;
  const baseAlpha = normLens === "sect_realms" ? 0 : Math.round(0.16 * shaderParams.washScale * 255);
  for (let id = 1; id <= MAX_PROVINCE_ID; id += 1) {
    const off = id * 4;
    buffer[off] = Math.round(baseColor[0] * 255);
    buffer[off + 1] = Math.round(baseColor[1] * 255);
    buffer[off + 2] = Math.round(baseColor[2] * 255);
    buffer[off + 3] = baseAlpha;
  }

  for (let i = 0; i < provinces.length; i += 1) {
    const cell = provinces[i];
    if (cell === undefined || cell.id < 1 || cell.id >= PALETTE_TEX_WIDTH) {
      continue;
    }
    const resolvedSlot =
      slotMaps !== null
        ? resolvePoliticalColorSlot(cell, slotMaps.greatSlotByHolder, slotMaps.regionMajority)
        : cell.color_slot;
    const effectiveCell = resolvedSlot === cell.color_slot ? cell : { ...cell, color_slot: resolvedSlot };
    const { rgb, alpha } = resolveProvinceColor(effectiveCell, normLens, colorblind, projectProvinceIds, qiNormByProv);
    const off = cell.id * 4;
    buffer[off] = Math.round(rgb[0] * 255);
    buffer[off + 1] = Math.round(rgb[1] * 255);
    buffer[off + 2] = Math.round(rgb[2] * 255);
    buffer[off + 3] = Math.round(Math.min(1, alpha * shaderParams.washScale) * 255);
  }
}

/** Converts a region ID to a deterministic fallback slot (`1..=9`) before Y200 import. */
export function regionFallbackColor(regionId: number, colorblind: boolean): RgbNorm {
  const pal = colorblind ? SECT_REALM_PALETTE_CB : SECT_REALM_PALETTE;
  const idx = Math.abs(regionId - 1) % pal.length;
  return pal[idx] ?? MINOR_COLOR;
}
