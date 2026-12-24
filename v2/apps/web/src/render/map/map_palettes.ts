/**
 * Cartographic palettes and 705-province RGBA DataTexture packing.
 *
 * Normalized RGB tuples (0..1) mirrored verbatim from `src/ui/map/map_view.gd:113-138`
 * so both standard and colour-blind modes maintain perceptual contrast over parchment
 * without placing raw hex strings outside `rosewood.css`.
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

/** Standard 9-colour Great Sect primary palette (`map_view.gd:113-123`). */
export const SECT_REALM_PALETTE: readonly RgbNorm[] = [
  [0.769, 0.118, 0.165], // 1. Cinnabar Crimson
  [0.133, 0.247, 0.659], // 2. Deep Cobalt Indigo
  [0.878, 0.831, 0.094], // 3. Imperial Yellow-Gold
  [0.494, 0.149, 0.678], // 4. Royal Amethyst
  [0.039, 0.478, 0.447], // 5. Deep Teal Jade
  [0.871, 0.408, 0.063], // 6. Burnt Vermilion Amber
  [0.533, 0.690, 0.086], // 7. Warm Olive-Lime
  [0.788, 0.141, 0.588], // 8. Vivid Mulberry Rose
  [0.071, 0.690, 0.800], // 9. Bright Turquoise Cyan
];

/** Colour-blind safe 9-colour Great Sect palette (`map_view.gd:124-134`). */
export const SECT_REALM_PALETTE_CB: readonly RgbNorm[] = [
  [0.000, 0.369, 0.761], // 1. Deep Cobalt Blue
  [0.863, 0.525, 0.000], // 2. Rich Amber-Gold
  [0.973, 0.722, 0.816], // 3. Light Rose-Blush Pink
  [0.110, 0.682, 0.910], // 4. Crisp Sky Cyan
  [0.400, 0.078, 0.000], // 5. Deep Mahogany Oxblood
  [0.000, 0.573, 0.431], // 6. Jade Teal Green
  [1.000, 0.969, 0.376], // 7. Bright Imperial Yellow
  [0.110, 0.071, 0.329], // 8. Deep Royal Indigo
  [0.361, 0.078, 0.196], // 9. Deep Oxblood Wine
];

/** Extended 4-colour palette for minor/additional sects (`map_view.gd:135-136`). */
export const SECT_EXT_PALETTE: readonly RgbNorm[] = [
  [0.710, 0.322, 0.361],
  [0.290, 0.435, 0.647],
  [0.612, 0.420, 0.176],
  [0.322, 0.545, 0.180],
];

export const SECT_EXT_PALETTE_CB: readonly RgbNorm[] = [
  [0.118, 0.118, 0.941],
  [0.882, 0.941, 0.647],
  [0.353, 0.353, 0.529],
  [0.706, 0.294, 0.118],
];

export const MINOR_COLOR: RgbNorm = [0.486, 0.478, 0.447];
export const MINOR_COLOR_CB: RgbNorm = [0.533, 0.533, 0.533];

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
      ? lerpRgb([0.84, 0.80, 0.68], [0.00, 0.45, 0.75], t)
      : lerpRgb([0.84, 0.80, 0.68], [0.08, 0.68, 0.56], t);
  }
  if (lens === "population") {
    return colorblind
      ? lerpRgb([0.88, 0.84, 0.72], [0.82, 0.42, 0.00], t)
      : lerpRgb([0.88, 0.84, 0.72], [0.78, 0.22, 0.16], t);
  }
  // tax_base / prosperity
  return colorblind
    ? lerpRgb([0.86, 0.82, 0.70], [0.95, 0.80, 0.12], t)
    : lerpRgb([0.86, 0.82, 0.70], [0.88, 0.64, 0.10], t);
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
      alpha: 0.22,
    };
  }
  if (lens !== "sect_realms") {
    const rgb = heatRamp(cell.metric_norm, lens, colorblind);
    const alpha = 0.24 + 0.52 * Math.min(1, Math.max(0, cell.metric_norm));
    return { rgb, alpha };
  }
  const slot = cell.color_slot;
  if (slot >= 1 && slot <= 9) {
    const pal = colorblind ? SECT_REALM_PALETTE_CB : SECT_REALM_PALETTE;
    return { rgb: pal[slot - 1] ?? MINOR_COLOR, alpha: 0.46 };
  }
  if (slot >= 10 && slot <= 13) {
    const ext = colorblind ? SECT_EXT_PALETTE_CB : SECT_EXT_PALETTE;
    return { rgb: ext[slot - 10] ?? MINOR_COLOR, alpha: 0.36 };
  }
  return {
    rgb: colorblind ? MINOR_COLOR_CB : MINOR_COLOR,
    alpha: 0.20,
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

  // Fill baseline unclaimed tint for ids 1..=705 before applying live snapshot entries.
  const baseColor = colorblind ? MINOR_COLOR_CB : MINOR_COLOR;
  for (let id = 1; id <= MAX_PROVINCE_ID; id += 1) {
    const off = id * 4;
    buffer[off] = Math.round(baseColor[0] * 255);
    buffer[off + 1] = Math.round(baseColor[1] * 255);
    buffer[off + 2] = Math.round(baseColor[2] * 255);
    buffer[off + 3] = Math.round(0.20 * 255);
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
