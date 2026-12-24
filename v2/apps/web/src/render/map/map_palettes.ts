/**
 * Cartographic palettes and 705-province RGBA DataTexture packing.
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

/** Canonical lenses served by Rust `ViewReq::MapSnapshot`. */
export const MAP_LENSES = [
  "sect_realms",
  "qi_density",
  "population",
  "tax_base",
] as const;

export type MapLensId = (typeof MAP_LENSES)[number];

/** Normalizes legacy/display lens aliases onto canonical backend lens IDs. */
export function normalizeLensId(lens: string): MapLensId {
  switch (lens.trim().toLowerCase()) {
    case "qi_density":
      return "qi_density";
    case "population":
    case "travelers":
      return "population";
    case "tax_base":
    case "prosperity":
      return "tax_base";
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
  [0.240, 0.510, 0.800], // 1. Clear Cobalt Blue
  [0.880, 0.630, 0.220], // 2. Warm Amber Gold
  [0.945, 0.725, 0.808], // 3. Rose Blush
  [0.360, 0.755, 0.905], // 4. Sky Cyan
  [0.620, 0.305, 0.245], // 5. Muted Terracotta Oxblood
  [0.220, 0.650, 0.530], // 6. Jade Teal
  [0.955, 0.900, 0.480], // 7. Soft Imperial Yellow
  [0.365, 0.340, 0.640], // 8. Dusty Royal Indigo
  [0.655, 0.340, 0.460], // 9. Muted Wine Rose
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
  if (lens === "qi_density") {
    return colorblind
      ? lerpRgb([0.88, 0.85, 0.75], [0.22, 0.58, 0.84], t)
      : lerpRgb([0.88, 0.85, 0.75], [0.26, 0.74, 0.64], t);
  }
  if (lens === "population") {
    return colorblind
      ? lerpRgb([0.90, 0.87, 0.77], [0.85, 0.52, 0.16], t)
      : lerpRgb([0.90, 0.87, 0.77], [0.82, 0.38, 0.30], t);
  }
  return colorblind
    ? lerpRgb([0.89, 0.86, 0.76], [0.95, 0.82, 0.28], t)
    : lerpRgb([0.89, 0.86, 0.76], [0.88, 0.69, 0.24], t);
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
      alpha: 0.20,
    };
  }
  if (lens !== "sect_realms") {
    const rgb = heatRamp(cell.metric_norm, lens, colorblind);
    const alpha = 0.26 + 0.44 * Math.min(1, Math.max(0, cell.metric_norm));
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
  buffer.fill(0);

  const baseColor = colorblind ? MINOR_COLOR_CB : MINOR_COLOR;
  for (let id = 1; id <= MAX_PROVINCE_ID; id += 1) {
    const off = id * 4;
    buffer[off] = Math.round(baseColor[0] * 255);
    buffer[off + 1] = Math.round(baseColor[1] * 255);
    buffer[off + 2] = Math.round(baseColor[2] * 255);
    buffer[off + 3] = Math.round(0.16 * 255);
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
    buffer[off + 3] = Math.round(alpha * 255);
  }
}

/** Converts a region ID to a deterministic fallback slot (`1..=9`) before Y200 import. */
export function regionFallbackColor(regionId: number, colorblind: boolean): RgbNorm {
  const pal = colorblind ? SECT_REALM_PALETTE_CB : SECT_REALM_PALETTE;
  const idx = Math.abs(regionId - 1) % pal.length;
  return pal[idx] ?? MINOR_COLOR;
}
