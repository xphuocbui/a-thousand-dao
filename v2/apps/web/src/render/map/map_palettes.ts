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
        { id: "sparse", key: "ui.map.lens.legend_low_power", en: "Low Density", vi: "Mật độ thấp", zh: "灵气稀薄", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "rich", key: "ui.map.lens.legend_rich_qi", en: "Rich Qi", vi: "Linh mạch dồi dào", zh: "灵脉充沛", swatchVar: "var(--ttd-jade)" },
      ];
    case "population":
      return [
        { id: "low", key: "ui.map.lens.legend_sparse_pop", en: "Low Density", vi: "Thưa thớt", zh: "稀少", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "dense", key: "ui.map.lens.legend_thriving", en: "Thriving", vi: "Phồn thịnh", zh: "人烟稠密", swatchVar: "var(--ttd-cinnabar-light)" },
      ];
    case "tax_base":
      return [
        { id: "modest", key: "ui.map.lens.legend_modest", en: "Modest", vi: "Khiêm tốn", zh: "薄产", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "prosperous", key: "ui.map.lens.legend_thriving", en: "Thriving", vi: "Phồn thịnh", zh: "繁盛富庶", swatchVar: "var(--ttd-brass-bright)" },
      ];
    case "great_projects":
      return [
        { id: "none", key: "ui.map.lens.legend_standard_land", en: "Standard Land", vi: "Đất thường", zh: "寻常州郡", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "active", key: "ui.map.lens.great_projects.label", en: "Great Projects", vi: "Đại công trình", zh: "大型工程", swatchVar: "var(--ttd-brass-bright)" },
      ];
    case "danger_beasts":
      return [
        { id: "safe", key: "ui.map.lens.legend_safe", en: "Safe", vi: "An toàn", zh: "安宁", swatchVar: "var(--ttd-parchment-recess)" },
        { id: "danger", key: "ui.map.lens.legend_danger_tide", en: "High Danger / Beast Tide", vi: "Hiểm họa yêu thú", zh: "妖兽险境", swatchVar: "var(--ttd-cinnabar)" },
      ];
    case "trade_routes":
      return [
        { id: "road", key: "ui.map.lens.legend_trade_flow", en: "Trade Flow", vi: "Quan đạo", zh: "官道商路", swatchVar: "var(--ttd-amber-wood)" },
        { id: "hub", key: "ui.map.lens.legend_trade_hub", en: "Trade Hub", vi: "Thương cảng", zh: "交易枢纽", swatchVar: "var(--ttd-brass-bright)" },
      ];
    case "diplomatic":
      return [
        { id: "war", key: "ui.map.lens.legend_at_war", en: "At War", vi: "Chiến tranh", zh: "交战", swatchVar: "var(--ttd-cinnabar)" },
        { id: "feud", key: "ui.map.lens.legend_feud", en: "Feud", vi: "Thù oán", zh: "仇怨", swatchVar: "var(--ttd-amber-wood)" },
        { id: "ally", key: "ui.map.lens.legend_ally", en: "Pact / Ally", vi: "Đồng minh", zh: "盟友", swatchVar: "var(--ttd-jade)" },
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
        { id: "great_sect", key: "ui.map.lens.legend_sect_held", en: "Sect Territory", vi: "Đại tông môn", zh: "大宗疆域", swatchVar: "var(--ttd-brass-bright)" },
        { id: "seat", key: "ui.map.lens.legend_great_seat", en: "Great Seat", vi: "Sơn môn", zh: "宗门驻地", swatchVar: "var(--ttd-jade)" },
        { id: "unclaimed", key: "ui.map.lens.legend_terrain_wilds", en: "Wilds & Realms", vi: "Hoang địa", zh: "无主荒域", swatchVar: "var(--ttd-parchment-recess)" },
      ];
  }
}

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
}

/** Returns shader mode parameters for each of the 10 distinct map lenses. */
export function getLensShaderParams(lens: MapLensId): LensShaderParams {
  switch (lens) {
    case "geography":
      return {
        washScale: 0.16,
        qiEssenceStrength: 0.18,
        reliefStrength: 0.44,
        riverStrength: 0.95,
        roadOverlay: 0.12,
        dangerOverlay: 0.0,
        elevTint: 0.34,
        weaveIntensity: 0.18,
        nearTintFloor: 1.0,
      };
    case "qi_density":
      return {
        washScale: 0.85,
        qiEssenceStrength: 1.35,
        reliefStrength: 0.24,
        riverStrength: 0.82,
        roadOverlay: 0.0,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 1.0,
        nearTintFloor: 1.0,
      };
    case "population":
      return {
        washScale: 0.92,
        qiEssenceStrength: 0.14,
        reliefStrength: 0.20,
        riverStrength: 0.72,
        roadOverlay: 0.16,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 0.16,
        nearTintFloor: 1.0,
      };
    case "tax_base":
      return {
        washScale: 0.92,
        qiEssenceStrength: 0.14,
        reliefStrength: 0.20,
        riverStrength: 0.72,
        roadOverlay: 0.36,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 0.16,
        nearTintFloor: 1.0,
      };
    case "great_projects":
      return {
        washScale: 0.62,
        qiEssenceStrength: 0.32,
        reliefStrength: 0.26,
        riverStrength: 0.70,
        roadOverlay: 0.20,
        dangerOverlay: 0.0,
        elevTint: 0.06,
        weaveIntensity: 0.36,
        nearTintFloor: 1.0,
      };
    case "danger_beasts":
      return {
        washScale: 0.88,
        qiEssenceStrength: 0.20,
        reliefStrength: 0.32,
        riverStrength: 0.65,
        roadOverlay: 0.0,
        dangerOverlay: 0.82,
        elevTint: 0.08,
        weaveIntensity: 0.24,
        nearTintFloor: 1.0,
      };
    case "trade_routes":
      return {
        washScale: 0.72,
        qiEssenceStrength: 0.10,
        reliefStrength: 0.22,
        riverStrength: 0.86,
        roadOverlay: 0.92,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 0.14,
        nearTintFloor: 1.0,
      };
    case "diplomatic":
      return {
        washScale: 0.96,
        qiEssenceStrength: 0.22,
        reliefStrength: 0.22,
        riverStrength: 0.68,
        roadOverlay: 0.16,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 0.26,
        nearTintFloor: 1.0,
      };
    case "calamity":
      return {
        washScale: 0.92,
        qiEssenceStrength: 0.16,
        reliefStrength: 0.30,
        riverStrength: 0.62,
        roadOverlay: 0.0,
        dangerOverlay: 0.48,
        elevTint: 0.06,
        weaveIntensity: 0.22,
        nearTintFloor: 1.0,
      };
    case "sect_realms":
    default:
      // v1 draws rivers at 0.9 strength, qi veins/ribbons at full strength, and skips relief multiply on painted land.
      return {
        washScale: 1.0,
        qiEssenceStrength: 1.0,
        reliefStrength: 0.0,
        riverStrength: 0.90,
        roadOverlay: 0.0,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 1.0,
        nearTintFloor: 0.45,
      };
  }
}

/** Normalizes all 10 canonical lens IDs and bidirectional Rust/v1 aliases (`IC-X01` / `RC607-P1-08`). */
export function normalizeLensId(lens: string): MapLensId {
  switch (lens.trim().toLowerCase()) {
    case "geography":
    case "terrain":
    case "biomes":
    case "biome":
      return "geography";
    case "qi_density":
    case "spirit":
    case "qi":
      return "qi_density";
    case "population":
    case "development":
    case "dev":
      return "population";
    case "tax_base":
    case "production":
    case "prosperity":
    case "wealth":
      return "tax_base";
    case "great_projects":
    case "works":
    case "projects":
    case "monuments":
    case "wonders":
      return "great_projects";
    case "danger_beasts":
    case "danger":
    case "beasts":
    case "qi_danger":
      return "danger_beasts";
    case "trade_routes":
    case "trade":
    case "goods":
    case "economy":
      return "trade_routes";
    case "diplomatic":
    case "diplomatic_war":
    case "wars":
    case "war":
    case "diplomacy":
    case "influence":
    case "travelers":
      return "diplomatic";
    case "calamity":
    case "calamities":
    case "era":
      return "calamity";
    case "political":
    case "sects":
    case "sect_realms":
    default:
      return "sect_realms";
  }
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
  [0.420, 0.480, 0.860],
  [0.860, 0.910, 0.680],
  [0.540, 0.550, 0.675],
  [0.785, 0.490, 0.310],
];

export const MINOR_COLOR: RgbNorm = [0.690, 0.675, 0.620];
export const MINOR_COLOR_CB: RgbNorm = [0.680, 0.680, 0.650];

function lerpRgb(a: RgbNorm, b: RgbNorm, t: number): RgbNorm {
  const k = Math.min(1, Math.max(0, t));
  return [
    a[0] + (b[0] - a[0]) * k,
    a[1] + (b[1] - a[1]) * k,
    a[2] + (b[2] - a[2]) * k,
  ];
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
      return colorblind
        ? lerpRgb([0.90, 0.87, 0.77], [0.95, 0.82, 0.24], t)
        : lerpRgb([0.90, 0.87, 0.77], [0.89, 0.68, 0.22], t);
    case "great_projects":
      return colorblind
        ? lerpRgb([0.91, 0.88, 0.80], [0.92, 0.76, 0.20], t)
        : lerpRgb([0.91, 0.88, 0.80], [0.88, 0.69, 0.24], t);
    case "danger_beasts":
      return colorblind
        ? lerpRgb([0.89, 0.86, 0.78], [0.76, 0.26, 0.14], t)
        : lerpRgb([0.89, 0.86, 0.78], [0.80, 0.22, 0.20], t);
    case "trade_routes":
      return colorblind
        ? lerpRgb([0.90, 0.87, 0.79], [0.24, 0.52, 0.76], t)
        : lerpRgb([0.90, 0.87, 0.79], [0.86, 0.66, 0.24], t);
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

/** Resolves the display tint RGB for a single province cell under the active lens. */
export function resolveProvinceColor(
  cell: MapProvinceCell | undefined,
  lens: MapLensId,
  colorblind: boolean,
  projectProvinceIds?: ReadonlySet<number>,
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
  if (lens === "danger_beasts" || lens === "trade_routes") {
    // Subtle metric_norm heat tint (0.08..0.28) highlights live Beast Tides / Trade Hubs over DAN1..3 & ROAD (`RC15-7A-P3-01`).
    const m = Math.min(1, Math.max(0, cell.metric_norm));
    return { rgb: heatRamp(m, lens, colorblind), alpha: 0.08 + 0.20 * m };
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
    const pal = colorblind ? SECT_REALM_PALETTE_CB : SECT_REALM_PALETTE;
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
): void {
  const normLens = normalizeLensId(lens);
  const shaderParams = getLensShaderParams(normLens);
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
    const { rgb, alpha } = resolveProvinceColor(cell, normLens, colorblind, projectProvinceIds);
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
