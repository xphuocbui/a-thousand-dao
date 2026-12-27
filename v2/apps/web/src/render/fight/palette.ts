/**
 * Semantic RGB-float palette collapsing the 229 color literals from `fight_vfx_layer.gd`,
 * plus the hard `<= 3 flash/s` photosensitive safety limiter and `reduced_motion` clamps.
 *
 * Strictly zero raw `#hex` literals in source code — all palette entries are normalized
 * `[r, g, b]` floats in `[0..1]`. Runtime JSON hex strings are parsed via `rgbFromHex`.
 */

export type Rgb = readonly [number, number, number];

export interface ElementPalette {
  readonly ink: Rgb;
  readonly mid: Rgb;
  readonly core: Rgb;
}

/** Shared Rosewood/Brass/Bone/Cinnabar/Jade UI & VFX semantic accents. */
export const SEMANTIC_RGB: Readonly<{
  readonly rosewood: Rgb;
  readonly recess: Rgb;
  readonly brass: Rgb;
  readonly parchment: Rgb;
  readonly bone: Rgb;
  readonly ink: Rgb;
  readonly cinnabar: Rgb;
  readonly cinnabarLight: Rgb;
  readonly jade: Rgb;
  readonly amber: Rgb;
  readonly hotIvory: Rgb;
  readonly playerPaper: Rgb;
  readonly foePaper: Rgb;
  readonly scorch: Rgb;
  readonly stormSky: Rgb;
  readonly thunderViolet: Rgb;
}> = {
  rosewood: [0.165, 0.102, 0.071],
  recess: [0.071, 0.043, 0.027],
  brass: [0.788, 0.635, 0.353],
  parchment: [0.890, 0.831, 0.682],
  bone: [0.910, 0.851, 0.710],
  ink: [0.102, 0.078, 0.063],
  cinnabar: [0.518, 0.098, 0.106],
  cinnabarLight: [0.910, 0.541, 0.471],
  jade: [0.133, 0.690, 0.478],
  amber: [0.878, 0.627, 0.251],
  hotIvory: [0.992, 0.969, 0.918],
  playerPaper: [0.157, 0.255, 0.467],
  foePaper: [0.478, 0.188, 0.047],
  scorch: [0.118, 0.075, 0.052],
  stormSky: [0.051, 0.063, 0.094],
  thunderViolet: [0.560, 0.360, 0.880],
};

/** Canonical elemental 3-stop mineral-pigment palettes matching Song-Ming ink grading. */
export const ELEMENT_PALETTES: Readonly<Record<string, ElementPalette>> = {
  phys: { ink: [0.16, 0.13, 0.11], mid: [0.72, 0.62, 0.46], core: [0.97, 0.93, 0.84] },
  metal: { ink: [0.14, 0.16, 0.20], mid: [0.82, 0.74, 0.48], core: [0.99, 0.97, 0.88] },
  kim: { ink: [0.14, 0.16, 0.20], mid: [0.82, 0.74, 0.48], core: [0.99, 0.97, 0.88] },
  wood: { ink: [0.09, 0.18, 0.13], mid: [0.22, 0.72, 0.48], core: [0.88, 0.98, 0.84] },
  moc: { ink: [0.09, 0.18, 0.13], mid: [0.22, 0.72, 0.48], core: [0.88, 0.98, 0.84] },
  water: { ink: [0.08, 0.14, 0.26], mid: [0.28, 0.60, 0.88], core: [0.86, 0.96, 1.00] },
  thuy: { ink: [0.08, 0.14, 0.26], mid: [0.28, 0.60, 0.88], core: [0.86, 0.96, 1.00] },
  fire: { ink: [0.24, 0.08, 0.05], mid: [0.92, 0.42, 0.18], core: [1.00, 0.92, 0.70] },
  hoa: { ink: [0.24, 0.08, 0.05], mid: [0.92, 0.42, 0.18], core: [1.00, 0.92, 0.70] },
  earth: { ink: [0.17, 0.12, 0.07], mid: [0.76, 0.54, 0.26], core: [0.97, 0.88, 0.64] },
  tho: { ink: [0.17, 0.12, 0.07], mid: [0.76, 0.54, 0.26], core: [0.97, 0.88, 0.64] },
  ice: { ink: [0.08, 0.17, 0.26], mid: [0.50, 0.82, 0.96], core: [0.94, 0.99, 1.00] },
  bang: { ink: [0.08, 0.17, 0.26], mid: [0.50, 0.82, 0.96], core: [0.94, 0.99, 1.00] },
  thunder: { ink: [0.16, 0.10, 0.28], mid: [0.64, 0.46, 0.94], core: [0.96, 0.94, 1.00] },
  loi: { ink: [0.16, 0.10, 0.28], mid: [0.64, 0.46, 0.94], core: [0.96, 0.94, 1.00] },
  wind: { ink: [0.10, 0.18, 0.18], mid: [0.46, 0.80, 0.76], core: [0.92, 0.99, 0.96] },
  phong: { ink: [0.10, 0.18, 0.18], mid: [0.46, 0.80, 0.76], core: [0.92, 0.99, 0.96] },
  light: { ink: [0.22, 0.17, 0.08], mid: [0.94, 0.82, 0.46], core: [1.00, 0.98, 0.90] },
  quang: { ink: [0.22, 0.17, 0.08], mid: [0.94, 0.82, 0.46], core: [1.00, 0.98, 0.90] },
  dark: { ink: [0.07, 0.05, 0.11], mid: [0.44, 0.28, 0.62], core: [0.84, 0.74, 0.96] },
  am: { ink: [0.07, 0.05, 0.11], mid: [0.44, 0.28, 0.62], core: [0.84, 0.74, 0.96] },
  blood: { ink: [0.20, 0.04, 0.05], mid: [0.76, 0.14, 0.18], core: [0.98, 0.68, 0.62] },
  huyet: { ink: [0.20, 0.04, 0.05], mid: [0.76, 0.14, 0.18], core: [0.98, 0.68, 0.62] },
  chaos: { ink: [0.14, 0.08, 0.18], mid: [0.68, 0.44, 0.78], core: [0.98, 0.88, 0.72] },
  hon_don: { ink: [0.14, 0.08, 0.18], mid: [0.68, 0.44, 0.78], core: [0.98, 0.88, 0.72] },
  void: { ink: [0.06, 0.06, 0.12], mid: [0.42, 0.36, 0.68], core: [0.86, 0.82, 0.98] },
  hu_khong: { ink: [0.06, 0.06, 0.12], mid: [0.42, 0.36, 0.68], core: [0.86, 0.82, 0.98] },
  soul: { ink: [0.09, 0.14, 0.20], mid: [0.44, 0.78, 0.86], core: [0.92, 0.98, 0.98] },
  heal: { ink: [0.08, 0.18, 0.13], mid: [0.28, 0.82, 0.56], core: [0.90, 1.00, 0.92] },
  curse: { ink: [0.12, 0.06, 0.14], mid: [0.58, 0.22, 0.44], core: [0.92, 0.68, 0.82] },
};

/** Okabe-Ito CVD-safe status aura tints matching v1 oracle `fight_vfx_layer.gd:10986-11008` (`RC16-7B-P2-01`). */
export const STATUS_AURA_CB_TINTS: Readonly<Record<string, Rgb>> = {
  burn: [242 / 255, 166 / 255, 41 / 255],
  bleed: [230 / 255, 97 / 255, 0],
  frost: [184 / 255, 238 / 255, 1],
  poison: [0, 180 / 255, 216 / 255],
  curse: [204 / 255, 121 / 255, 167 / 255],
  sealed: [240 / 255, 228 / 255, 66 / 255],
  empowered: [1, 244 / 255, 184 / 255],
  regen: [86 / 255, 180 / 255, 233 / 255],
};

/** Resolves the Okabe-Ito colorblind tint for a status aura URL or canonical key. */
export function resolveStatusAuraColorblindTint(textureUrlOrKey: string): Rgb {
  const s = textureUrlOrKey.trim().toLowerCase();
  if (s.includes("burn")) return STATUS_AURA_CB_TINTS["burn"]!;
  if (s.includes("bleed")) return STATUS_AURA_CB_TINTS["bleed"]!;
  if (s.includes("frost")) return STATUS_AURA_CB_TINTS["frost"]!;
  if (s.includes("poison")) return STATUS_AURA_CB_TINTS["poison"]!;
  if (s.includes("curse") || s.includes("shadow")) return STATUS_AURA_CB_TINTS["curse"]!;
  if (s.includes("sealed") || s.includes("bound")) return STATUS_AURA_CB_TINTS["sealed"]!;
  if (s.includes("empower")) return STATUS_AURA_CB_TINTS["empowered"]!;
  if (s.includes("regen") || s.includes("vitality")) return STATUS_AURA_CB_TINTS["regen"]!;
  return [1, 1, 1];
}

/** Resolves a normalized 3-stop palette for any element slug (English or Vietnamese). */
export function resolveElementPalette(element: string): ElementPalette {
  const key = element.trim().toLowerCase();
  return ELEMENT_PALETTES[key] ?? ELEMENT_PALETTES["metal"] ?? {
    ink: SEMANTIC_RGB.ink,
    mid: SEMANTIC_RGB.brass,
    core: SEMANTIC_RGB.hotIvory,
  };
}

/** Parses a runtime JSON color string (such as from `vfx_recipes.json`) into `[r, g, b]` in `[0..1]`. */
export function rgbFromHex(raw: string | undefined, fallback: Rgb = SEMANTIC_RGB.brass): Rgb {
  if (raw === undefined) {
    return fallback;
  }
  const clean = raw.trim().replace(/^#/, "");
  if (clean.length !== 6) {
    return fallback;
  }
  const r = Number.parseInt(clean.slice(0, 2), 16);
  const g = Number.parseInt(clean.slice(2, 4), 16);
  const b = Number.parseInt(clean.slice(4, 6), 16);
  if (!Number.isFinite(r) || !Number.isFinite(g) || !Number.isFinite(b)) {
    return fallback;
  }
  return [r / 255, g / 255, b / 255];
}

/** Formats an RGB tuple into a CSS `rgb(...)` string for canvas 2D fallback art. */
export function rgbToCss(rgb: Rgb, alpha = 1): string {
  const r = Math.round(Math.min(1, Math.max(0, rgb[0])) * 255);
  const g = Math.round(Math.min(1, Math.max(0, rgb[1])) * 255);
  const b = Math.round(Math.min(1, Math.max(0, rgb[2])) * 255);
  return alpha >= 0.999 ? `rgb(${r}, ${g}, ${b})` : `rgba(${r}, ${g}, ${b}, ${alpha})`;
}

export {
  FLASH_WINDOW_MS,
  FlashSafetyLimiter,
  MAX_FLASHES_PER_SECOND,
  clampFlashEvents,
  type ClampFlashOptions,
  type ClampFlashResult,
} from "./flash_safety.js";
