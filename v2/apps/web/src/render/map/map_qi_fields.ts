/**
 * Pure port of v1 `terrain_view.gd:build_qi_textures`: turns the packed `continent_11_qi.bin` layers
 * into the terrain shader's `540x360` qi colour map, qi flow map, and smoothed density field.
 * Zero `three`, DOM, and React dependencies.
 */

const QI_DENSITY_MIN = 1.08;
const QI_DENSITY_MAX = 1.98;
const BIOME_LAKE = 17;
const BIOME_SEA = 18;
const VARIANT_MIN_FRACTION = 0.08;
const SECONDARY_CORE_MIN_FRACTION = 0.2;

type Row = readonly [r: number, g: number, b: number, valley: number, ridge: number, tempo: number, crisp: number];

/** Core elements in layer order MO, HO, TH, KI, TY: RGB pigment, then valley/ridge affinity, tempo, crispness. */
const CORE_ROWS: readonly Row[] = [
  [0.298, 0.949, 0.62, 0.85, 0.2, 0.5, 0.35],
  [1.0, 0.494, 0.18, 0.0, 0.92, 0.9, 0.84],
  [0.961, 0.769, 0.306, 0.0, 0.55, 0.5, 0.46],
  [0.839, 0.902, 1.0, 0.0, 0.88, 0.88, 0.88],
  [0.298, 0.886, 1.0, 0.95, 0.12, 0.15, 0.28],
];
/** Rare variants in layer order QU, LO, BA, AM, PH. */
const VARIANT_ROWS: readonly Row[] = [
  [1.0, 0.914, 0.49, 0.0, 0.95, 0.9, 0.86],
  [0.616, 0.494, 1.0, 0.0, 0.95, 0.92, 0.95],
  [0.541, 0.894, 1.0, 0.72, 0.8, 0.16, 0.68],
  [0.686, 0.494, 1.0, 0.88, 0.18, 0.48, 0.32],
  [0.486, 0.961, 0.863, 0.76, 0.78, 0.16, 0.54],
];
export const CORE_TAGS = ["MO", "HO", "TH", "KI", "TY"] as const;
export const VARIANT_TAGS = ["QU", "LO", "BA", "AM", "PH"] as const;
/** Index of each core/variant layer in `ELEMENT_ORDER` (quang, moc, hoa, thuy, kim, tho, loi, bang, am, phong). */
const CORE_ELEMENT_IDX = [1, 2, 5, 4, 3] as const;
const VARIANT_ELEMENT_IDX = [0, 6, 7, 8, 9] as const;

/** Marks a tile with no notable second element in `QiFields.secondaryIdx`. */
export const NO_SECONDARY_ELEMENT = 255;

/** Reads layer `tag` at tile `i` as an unsigned integer (0 when the layer is missing). */
export type QiLayerReader = (tag: string, i: number) => number;

export interface QiFields {
  /** RGBA8: RGB = elemental pigment, A = continuous essence strength. */
  readonly colorRgba: Uint8Array;
  /** RGBA8: R = valley affinity, G = ridge affinity, B = flow tempo, A = filament crispness. */
  readonly flowRgba: Uint8Array;
  /** Share-weighted qi density per tile. */
  readonly density: Float32Array;
  /** `density` after three radius-2 box passes: a smooth hill for the uphill stream tracer. */
  readonly smoothDensity: Float32Array;
  /** Dominant element per tile, as an `ELEMENT_ORDER` index. */
  readonly elementIdx: Uint8Array;
  /** Second element per tile, or `NO_SECONDARY_ELEMENT`. */
  readonly secondaryIdx: Uint8Array;
}

function clamp01(v: number): number {
  return v < 0 ? 0 : v > 1 ? 1 : v;
}

/** Three separable radius-2 box passes with clamped edges (about a 2.45-tile Gaussian). */
export function smoothDensityField(src: Float32Array, w: number, h: number, passes = 3): Float32Array {
  let cur = Float32Array.from(src);
  const tmp = new Float32Array(src.length);
  for (let p = 0; p < passes; p += 1) {
    for (let y = 0; y < h; y += 1) {
      for (let x = 0; x < w; x += 1) {
        let acc = 0;
        for (let d = -2; d <= 2; d += 1) acc += cur[y * w + Math.min(w - 1, Math.max(0, x + d))] ?? 0;
        tmp[y * w + x] = acc * 0.2;
      }
    }
    const next = new Float32Array(src.length);
    for (let y = 0; y < h; y += 1) {
      for (let x = 0; x < w; x += 1) {
        let acc = 0;
        for (let d = -2; d <= 2; d += 1) acc += tmp[Math.min(h - 1, Math.max(0, y + d)) * w + x] ?? 0;
        next[y * w + x] = acc * 0.2;
      }
    }
    cur = next;
  }
  return cur;
}

function maxIndex(values: Float64Array, skip = -1): number {
  let best = -1;
  for (let k = 0; k < values.length; k += 1) {
    if (k !== skip && (best < 0 || (values[k] ?? 0) > (values[best] ?? 0))) best = k;
  }
  return best;
}

/** v1 `resolve_essence_kind` / `_resolve_secondary_essence`: a rare variant at 8%+ wins, else the top core element. */
function resolveElements(core: Float64Array, variant: Float64Array): readonly [number, number] {
  const v1 = maxIndex(variant);
  const c1 = maxIndex(core);
  const variantLeads = (variant[v1] ?? 0) >= VARIANT_MIN_FRACTION;
  const primary = variantLeads ? (VARIANT_ELEMENT_IDX[v1] ?? 0) : (CORE_ELEMENT_IDX[c1] ?? 1);
  const v2 = maxIndex(variant, variantLeads ? v1 : -1);
  if ((variant[v2] ?? 0) >= VARIANT_MIN_FRACTION) return [primary, VARIANT_ELEMENT_IDX[v2] ?? 0];
  const c2 = maxIndex(core, variantLeads ? -1 : c1);
  if ((core[c2] ?? 0) >= SECONDARY_CORE_MIN_FRACTION) return [primary, CORE_ELEMENT_IDX[c2] ?? 1];
  return [primary, NO_SECONDARY_ELEMENT];
}

/** Builds every qi map from the packed layers. `read` supplies `BIO*`, `SHR*`, `DEN*`, `S*`, and `V*`. */
export function buildQiFields(read: QiLayerReader, w: number, h: number): QiFields {
  const n = w * h;
  const strength = new Float32Array(n);
  const density = new Float32Array(n);
  const premul = new Float32Array(n * 7);
  const sea = new Uint8Array(n);
  const elementIdx = new Uint8Array(n).fill(1);
  const secondaryIdx = new Uint8Array(n).fill(NO_SECONDARY_ELEMENT);
  const core = new Float64Array(5);
  const variant = new Float64Array(5);
  const shareTags = [1, 2, 3].map((k) => CORE_TAGS.map((t) => `S${k}${t}`));
  const variantTags = [1, 2, 3].map((k) => VARIANT_TAGS.map((t) => `V${k}${t}`));
  const weights = [0, 0, 0];

  for (let i = 0; i < n; i += 1) {
    const b1 = read("BIO1", i);
    const s1 = read("SHR1", i);
    if (b1 === BIOME_SEA && s1 >= 100) {
      sea[i] = 1;
      continue;
    }
    let total = 0;
    for (let k = 0; k < 3; k += 1) {
      const biome = k === 0 ? b1 : read(`BIO${k + 1}`, i);
      const usable = (k === 0 || s1 < 100) && biome !== BIOME_LAKE && biome !== BIOME_SEA;
      weights[k] = usable ? read(`SHR${k + 1}`, i) : 0;
      total += weights[k] ?? 0;
    }
    if (total <= 0) {
      if (b1 === BIOME_SEA) sea[i] = 1;
      continue;
    }
    let den = 0;
    for (let k = 0; k < 3; k += 1) {
      const wk = weights[k] ?? 0;
      if (wk > 0) den += read(`DEN${k + 1}`, i) * wk;
    }
    den /= total * 1000;
    density[i] = den;
    if (den <= QI_DENSITY_MIN) continue;

    const edge = clamp01((den - QI_DENSITY_MIN) / 0.14);
    const body = clamp01((den - 1.12) / (QI_DENSITY_MAX - 1.12));
    const str = edge * edge * (3 - 2 * edge) * (0.42 + 0.58 * Math.pow(body, 0.72));
    strength[i] = str;

    core.fill(0);
    variant.fill(0);
    for (let k = 0; k < 3; k += 1) {
      const wk = (weights[k] ?? 0) / (total * 10000);
      if (wk <= 0) continue;
      for (let e = 0; e < 5; e += 1) {
        core[e] = (core[e] ?? 0) + read(shareTags[k]?.[e] ?? "", i) * wk;
        variant[e] = (variant[e] ?? 0) + read(variantTags[k]?.[e] ?? "", i) * wk;
      }
    }
    const [primary, secondary] = resolveElements(core, variant);
    elementIdx[i] = primary;
    secondaryIdx[i] = secondary;

    // Power-weighted core blend keeps each biome's identity vivid with soft borders between them.
    let coreSum = 0;
    let variantSum = 0;
    let variantMax = 0;
    for (let e = 0; e < 5; e += 1) {
      coreSum += Math.pow(core[e] ?? 0, 2.5);
      variantSum += (variant[e] ?? 0) ** 2;
      variantMax = Math.max(variantMax, variant[e] ?? 0);
    }
    const tv = clamp01((variantMax - 0.04) / 0.12);
    const variantMix = tv * tv * (3 - 2 * tv) * 0.92;
    for (let c = 0; c < 7; c += 1) {
      let base = 0;
      let rare = 0;
      for (let e = 0; e < 5; e += 1) {
        base += (Math.pow(core[e] ?? 0, 2.5) / Math.max(coreSum, 1e-6)) * (CORE_ROWS[e]?.[c] ?? 0);
        rare += ((variant[e] ?? 0) ** 2 / Math.max(variantSum, 1e-6)) * (VARIANT_ROWS[e]?.[c] ?? 0);
      }
      premul[i * 7 + c] = (base + (rare - base) * variantMix) * str;
    }
  }

  // Strength-weighted 3x3 Gaussian: soft tile edges with no dark bleed from empty neighbours.
  const colorRgba = new Uint8Array(n * 4);
  const flowRgba = new Uint8Array(n * 4);
  const sums = new Float64Array(7);
  for (let y = 0; y < h; y += 1) {
    for (let x = 0; x < w; x += 1) {
      const i = y * w + x;
      if (sea[i] === 1) continue;
      let wa = 0;
      sums.fill(0);
      for (let oy = -1; oy <= 1; oy += 1) {
        const row = Math.min(h - 1, Math.max(0, y + oy)) * w;
        for (let ox = -1; ox <= 1; ox += 1) {
          const j = row + Math.min(w - 1, Math.max(0, x + ox));
          if ((strength[j] ?? 0) <= 0) continue;
          const k = (oy === 0 ? 2 : 1) * (ox === 0 ? 2 : 1);
          wa += (strength[j] ?? 0) * k;
          for (let c = 0; c < 7; c += 1) sums[c] = (sums[c] ?? 0) + (premul[j * 7 + c] ?? 0) * k;
        }
      }
      if (wa <= 0.0005) continue;
      const byte = (c: number): number => Math.round(clamp01((sums[c] ?? 0) / wa) * 255);
      const o = i * 4;
      colorRgba[o] = byte(0);
      colorRgba[o + 1] = byte(1);
      colorRgba[o + 2] = byte(2);
      colorRgba[o + 3] = Math.round(clamp01(wa / 16) * 255);
      flowRgba[o] = byte(3);
      flowRgba[o + 1] = byte(4);
      flowRgba[o + 2] = byte(5);
      flowRgba[o + 3] = byte(6);
    }
  }
  return { colorRgba, flowRgba, density, smoothDensity: smoothDensityField(density, w, h), elementIdx, secondaryIdx };
}
