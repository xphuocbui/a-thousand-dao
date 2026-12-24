/**
 * Cartographic palettes and 705-province RGBA DataTexture packing for all 8 distinct map lenses.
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

/** All 8 distinct v1 campaign map lenses rendered via distinct palettes and shader modes. */
export const MAP_LENSES = [
  "sect_realms",
  "geography",
  "qi_density",
  "tax_base",
  "great_projects",
  "danger_beasts",
  "trade_routes",
  "diplomatic",
] as const;

export type MapLensId = (typeof MAP_LENSES)[number];

/** Shader uniform overrides driving visual differentiation across all 8 map lenses. */
export interface LensShaderParams {
  readonly washScale: number;
  readonly qiEssenceStrength: number;
  readonly reliefStrength: number;
  readonly riverStrength: number;
  readonly roadOverlay: number;
  readonly dangerOverlay: number;
  readonly elevTint: number;
  readonly weaveIntensity: number;
}

/** Returns shader mode parameters for each of the 8 distinct map lenses. */
export function getLensShaderParams(lens: MapLensId): LensShaderParams {
  switch (lens) {
    case "geography":
      return {
        washScale: 0.16,
        qiEssenceStrength: 0.18,
        reliefStrength: 0.44,
        riverStrength: 0.72,
        roadOverlay: 0.12,
        dangerOverlay: 0.0,
        elevTint: 0.34,
        weaveIntensity: 0.18,
      };
    case "qi_density":
      return {
        washScale: 0.85,
        qiEssenceStrength: 1.35,
        reliefStrength: 0.24,
        riverStrength: 0.56,
        roadOverlay: 0.0,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 1.0,
      };
    case "tax_base":
      return {
        washScale: 0.92,
        qiEssenceStrength: 0.14,
        reliefStrength: 0.20,
        riverStrength: 0.48,
        roadOverlay: 0.36,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 0.16,
      };
    case "great_projects":
      return {
        washScale: 0.62,
        qiEssenceStrength: 0.32,
        reliefStrength: 0.26,
        riverStrength: 0.44,
        roadOverlay: 0.20,
        dangerOverlay: 0.0,
        elevTint: 0.06,
        weaveIntensity: 0.36,
      };
    case "danger_beasts":
      return {
        washScale: 0.88,
        qiEssenceStrength: 0.20,
        reliefStrength: 0.32,
        riverStrength: 0.38,
        roadOverlay: 0.0,
        dangerOverlay: 0.82,
        elevTint: 0.08,
        weaveIntensity: 0.24,
      };
    case "trade_routes":
      return {
        washScale: 0.72,
        qiEssenceStrength: 0.10,
        reliefStrength: 0.22,
        riverStrength: 0.62,
        roadOverlay: 0.92,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 0.14,
      };
    case "diplomatic":
      return {
        washScale: 0.96,
        qiEssenceStrength: 0.22,
        reliefStrength: 0.22,
        riverStrength: 0.42,
        roadOverlay: 0.16,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 0.26,
      };
    case "sect_realms":
    default:
      return {
        washScale: 1.0,
        qiEssenceStrength: 0.26,
        reliefStrength: 0.22,
        riverStrength: 0.46,
        roadOverlay: 0.10,
        dangerOverlay: 0.0,
        elevTint: 0.0,
        weaveIntensity: 0.26,
      };
  }
}

/** Normalizes canonical lens IDs and legacy aliases onto the 8 distinct map lenses. */
export function normalizeLensId(lens: string): MapLensId {
  switch (lens.trim().toLowerCase()) {
    case "geography":
    case "terrain":
      return "geography";
    case "qi_density":
    case "spirit":
    case "qi":
      return "qi_density";
    case "tax_base":
    case "prosperity":
    case "wealth":
    case "economy":
      return "tax_base";
    case "great_projects":
    case "monuments":
    case "wonders":
      return "great_projects";
    case "danger_beasts":
    case "danger":
    case "war":
    case "beasts":
      return "danger_beasts";
    case "trade_routes":
    case "trade":
    case "goods":
      return "trade_routes";
    case "diplomatic":
    case "influence":
    case "population":
    case "travelers":
    case "dev":
      return "diplomatic";
    case "political":
    case "sects":
    case "sect_realms":
    default:
      return "sect_realms";
  }
}

/** Luminous muted Song-ink 9-colour Great Sect pastel palette (`01_map.png` + `ui_hud.json`). */
export const SECT_REALM_PALETTE: readonly RgbNorm[] = [
  [0.775, 0.455, 0.405], // 1. Dusty Terracotta Rose (Phượng Minh)
  [0.525, 0.625, 0.745], // 2. Pale Frost Slate Blue (Băng Tâm)
  [0.805, 0.705, 0.345], // 3. Warm Imperial Ochre-Gold (Thiên Xu)
  [0.640, 0.515, 0.675], // 4. Muted Wisteria Lavender (Thính Vũ)
  [0.365, 0.615, 0.540], // 5. Celadon Seafoam Sage-Teal (Tùng Đào)
  [0.835, 0.640, 0.400], // 6. Warm Sandy Apricot-Ochre (Lạc Hà)
  [0.495, 0.675, 0.360], // 7. Soft Moss Sage Green (Thúy Vi)
  [0.740, 0.485, 0.560], // 8. Soft Dusty Mulberry
  [0.415, 0.690, 0.735], // 9. Pale Mist Cerulean
];

/** Colour-blind safe 9-colour pastel-balanced Great Sect palette preserving high CVD separation. */
export const SECT_REALM_PALETTE_CB: readonly RgbNorm[] = [
  [0.240, 0.510, 0.800],
  [0.880, 0.630, 0.220],
  [0.945, 0.725, 0.808],
  [0.360, 0.755, 0.905],
  [0.620, 0.305, 0.245],
  [0.220, 0.650, 0.530],
  [0.955, 0.900, 0.480],
  [0.365, 0.340, 0.640],
  [0.655, 0.340, 0.460],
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
    case "tax_base":
      return colorblind
        ? lerpRgb([0.90, 0.87, 0.77], [0.95, 0.82, 0.24], t)
        : lerpRgb([0.90, 0.87, 0.77], [0.89, 0.68, 0.22], t);
    case "great_projects":
      return colorblind
        ? lerpRgb([0.91, 0.88, 0.80], [0.82, 0.52, 0.16], t)
        : lerpRgb([0.91, 0.88, 0.80], [0.82, 0.34, 0.28], t);
    case "danger_beasts":
      return colorblind
        ? lerpRgb([0.89, 0.86, 0.78], [0.76, 0.26, 0.14], t)
        : lerpRgb([0.89, 0.86, 0.78], [0.80, 0.22, 0.20], t);
    case "trade_routes":
      return colorblind
        ? lerpRgb([0.90, 0.87, 0.79], [0.24, 0.52, 0.76], t)
        : lerpRgb([0.90, 0.87, 0.79], [0.76, 0.54, 0.26], t);
    case "diplomatic":
      return colorblind
        ? lerpRgb([0.88, 0.86, 0.80], [0.36, 0.44, 0.80], t)
        : lerpRgb([0.88, 0.86, 0.80], [0.52, 0.44, 0.72], t);
    case "geography":
    default:
      return lerpRgb([0.86, 0.83, 0.74], [0.68, 0.72, 0.60], t);
  }
}

/** Resolves the display tint RGB for a single province cell under the active lens. */
export function resolveProvinceColor(
  cell: MapProvinceCell | undefined,
  lens: MapLensId,
  colorblind: boolean,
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
  if (lens === "diplomatic") {
    const slot = cell.color_slot;
    if (slot >= 1 && slot <= 9) {
      const pal = colorblind ? SECT_REALM_PALETTE_CB : SECT_REALM_PALETTE;
      const base = pal[slot - 1] ?? MINOR_COLOR;
      const coolShift = lerpRgb(base, [0.46, 0.58, 0.74], 0.34);
      return { rgb: coolShift, alpha: 0.58 };
    }
    return { rgb: heatRamp(cell.metric_norm, lens, colorblind), alpha: 0.28 + 0.30 * cell.metric_norm };
  }
  if (lens === "great_projects") {
    const isMajor = cell.owner_sect_id !== null && cell.color_slot >= 1 && cell.color_slot <= 9;
    const norm = isMajor ? Math.max(0.68, cell.metric_norm) : cell.metric_norm * 0.45;
    return {
      rgb: heatRamp(norm, lens, colorblind),
      alpha: isMajor ? 0.56 : 0.16,
    };
  }
  if (lens !== "sect_realms") {
    const rgb = heatRamp(cell.metric_norm, lens, colorblind);
    const alpha = 0.24 + 0.46 * Math.min(1, Math.max(0, cell.metric_norm));
    return { rgb, alpha };
  }
  const slot = cell.color_slot;
  if (slot >= 1 && slot <= 9) {
    const pal = colorblind ? SECT_REALM_PALETTE_CB : SECT_REALM_PALETTE;
    return { rgb: pal[slot - 1] ?? MINOR_COLOR, alpha: colorblind ? 0.62 : 0.56 };
  }
  if (slot >= 10 && slot <= 13) {
    const ext = colorblind ? SECT_EXT_PALETTE_CB : SECT_EXT_PALETTE;
    return { rgb: ext[slot - 10] ?? MINOR_COLOR, alpha: colorblind ? 0.50 : 0.44 };
  }
  return {
    rgb: colorblind ? MINOR_COLOR_CB : MINOR_COLOR,
    alpha: 0.22,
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
): void {
  const normLens = normalizeLensId(lens);
  const shaderParams = getLensShaderParams(normLens);
  buffer.fill(0);

  const baseColor = colorblind ? MINOR_COLOR_CB : MINOR_COLOR;
  const baseAlpha = Math.round(0.16 * shaderParams.washScale * 255);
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
    const { rgb, alpha } = resolveProvinceColor(cell, normLens, colorblind);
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
