/**
 * Pure planner for the qi weave ribbons (v1 `alive_layer.gd` essence streams).
 *
 * Picks rich-qi anchors, chooses which of them the view draws, and traces each ribbon's stationary
 * cubic Bezier uphill along the smoothed qi density. The vertex shader then slides a visible
 * `[tail..head]` slice along that path, so only a new life cycle needs a new path.
 * Zero `three`, DOM, and React dependencies.
 */

import { NO_SECONDARY_ELEMENT, type QiFields } from "./map_qi_fields.js";

export const MAX_STORED_ANCHORS = 260;
export const MAX_DRAWN_ANCHORS = 22;
export const MAX_RIBBONS = 260;
export const RIBBON_MIN_PX_PER_TILE = 13.5;
export const RIBBON_FULL_PX_PER_TILE = 17.5;

const TIER_3_MIN_DENSITY = 1.15;
const TIER_4_MIN_DENSITY = 1.55;
const CLUSTER_DIST_T4 = 6.8;
const CLUSTER_DIST_T3 = 8.4;
const GOLDEN_ANGLE = 2.399963229728653;
const GRAD_MIN_SLOPE = 0.004;
const GRAD_FULL_SLOPE = 0.022;
const TAU = Math.PI * 2;
const ELEMENT_COUNT = 10;

/** v1 `ELEMENT_WEAVE_SPECS.drift_tiles`, in `ELEMENT_ORDER` (quang, moc, hoa, thuy, kim, tho, loi, bang, am, phong). */
const DRIFT_TILES: readonly (readonly [number, number])[] = [
  [0.55, -0.8], [0.7, -0.62], [0.45, -1.05], [1.05, 0.28], [0.62, -0.7],
  [0.58, -0.42], [0.85, -0.9], [0.92, 0.52], [0.42, -0.52], [1.25, -0.45],
];
const FAST_ELEMENTS: ReadonlySet<number> = new Set([2, 6, 9]);

export interface QiStreamAnchor {
  readonly tileX: number;
  readonly tileY: number;
  readonly density: number;
  readonly tier: 3 | 4;
  readonly richness: number;
  readonly elementIdx: number;
  /** Second element woven into some streams (`elementIdx` when the land has only one). */
  readonly secondaryIdx: number;
  readonly seed: number;
}

/** One ribbon slot: stream `k` of `anchor`, or that stream's thin companion filament. */
export interface RibbonPlan {
  readonly anchor: QiStreamAnchor;
  readonly k: number;
  readonly companion: boolean;
}

export interface TileRect {
  readonly minX: number;
  readonly minY: number;
  readonly maxX: number;
  readonly maxY: number;
}

/** Per-ribbon instanced attributes consumed by `ESSENCE_WEAVE_VERT`: name -> component count. */
export const RIBBON_ATTRIBUTES = {
  aPath01: 4, // p0.xy, p1.xy (tiles)
  aPath23: 4, // p2.xy, p3.xy (tiles)
  aLife: 4, // phase, period seconds, slice span, life offset
  aWave: 4, // sinuosity amplitude (tiles), frequency, phase, path length (tiles)
  aShape: 4, // width (tiles), min px, max px, strand class (0 heavy, 1 medium, 2 fine)
  aPinch: 4, // width pulse frequency, phase, texture seed, flow speed
  aHue: 4, // harmonic start/end, luminance start/end
  aTint: 3, // element LUT coordinate, alpha, texture repeats per tile
} as const;

export type RibbonAttributeName = keyof typeof RIBBON_ATTRIBUTES;
export type RibbonBuffers = Readonly<Record<RibbonAttributeName, Float32Array>>;

function clamp(v: number, lo: number, hi: number): number {
  return Math.min(hi, Math.max(lo, v));
}

function lerp(a: number, b: number, t: number): number {
  return a + (b - a) * t;
}

function smoothstep(a: number, b: number, v: number): number {
  const t = clamp((v - a) / (b - a), 0, 1);
  return t * t * (3 - 2 * t);
}

/** Deterministic `0..1` value for a seed and salt. */
export function hashUnit(seed: number, salt: number): number {
  let x = (Math.imul(seed, 1103515245) + Math.imul(salt, 0x9e3779b1) + 97531) | 0;
  x = Math.imul(x ^ (x >>> 15), 0x2c1b3c6d);
  x = Math.imul(x ^ (x >>> 12), 0x297a2d39);
  return ((x ^ (x >>> 15)) >>> 0) / 4294967296;
}

/** Bilinear density sample at a tile position (tile centres at `.5`). */
export function sampleField(field: Float32Array, w: number, h: number, x: number, y: number): number {
  const fx = clamp(x - 0.5, 0, w - 1);
  const fy = clamp(y - 0.5, 0, h - 1);
  const x0 = Math.floor(fx);
  const y0 = Math.floor(fy);
  const x1 = Math.min(x0 + 1, w - 1);
  const y1 = Math.min(y0 + 1, h - 1);
  const top = lerp(field[y0 * w + x0] ?? 0, field[y0 * w + x1] ?? 0, fx - x0);
  const bottom = lerp(field[y1 * w + x0] ?? 0, field[y1 * w + x1] ?? 0, fx - x0);
  return lerp(top, bottom, fy - y0);
}

/** Clusters qi-rich land (density 1.15+) into anchors, richest first. */
export function selectQiStreamAnchors(qi: QiFields, w: number, h: number, maxAnchors = MAX_STORED_ANCHORS): QiStreamAnchor[] {
  const candidates: number[] = [];
  for (let y = 1; y < h; y += 2) {
    for (let x = 1; x < w; x += 2) {
      if ((qi.density[y * w + x] ?? 0) >= TIER_3_MIN_DENSITY) candidates.push(y * w + x);
    }
  }
  candidates.sort((a, b) => (qi.density[b] ?? 0) - (qi.density[a] ?? 0) || a - b);
  const out: QiStreamAnchor[] = [];
  for (const i of candidates) {
    if (out.length >= maxAnchors) break;
    const density = qi.density[i] ?? 0;
    const tier = density >= TIER_4_MIN_DENSITY ? 4 : 3;
    const tileX = (i % w) + 0.5;
    const tileY = Math.floor(i / w) + 0.5;
    const minDist = tier === 4 ? CLUSTER_DIST_T4 : CLUSTER_DIST_T3;
    if (out.some((p) => (p.tileX - tileX) ** 2 + (p.tileY - tileY) ** 2 < minDist * minDist)) continue;
    const elementIdx = qi.elementIdx[i] ?? 1;
    const secondary = qi.secondaryIdx[i] ?? NO_SECONDARY_ELEMENT;
    out.push({
      tileX, tileY, density, tier, elementIdx,
      richness: tier === 4
        ? clamp((density - TIER_4_MIN_DENSITY) / 0.72, 0, 1)
        : clamp((density - TIER_3_MIN_DENSITY) / (TIER_4_MIN_DENSITY - TIER_3_MIN_DENSITY), 0, 1),
      secondaryIdx: secondary === NO_SECONDARY_ELEMENT ? elementIdx : secondary,
      seed: Math.floor(hashUnit(i, 7) * 0x7fffffff),
    });
  }
  return out;
}

/** Up to 22 anchors for this view: the richest on screen first, then those just outside it. */
export function gatherVisibleAnchors(anchors: readonly QiStreamAnchor[], view: TileRect, pxPerTile: number): QiStreamAnchor[] {
  const pad = clamp(pxPerTile * 10.5, 64, 210) / pxPerTile;
  const inside: QiStreamAnchor[] = [];
  const margin: QiStreamAnchor[] = [];
  for (const a of anchors) {
    const dx = Math.max(view.minX - a.tileX, a.tileX - view.maxX, 0);
    const dy = Math.max(view.minY - a.tileY, a.tileY - view.maxY, 0);
    if (dx === 0 && dy === 0) inside.push(a);
    else if (dx <= pad && dy <= pad) margin.push(a);
    if (inside.length >= MAX_DRAWN_ANCHORS) break;
  }
  return [...inside, ...margin].slice(0, MAX_DRAWN_ANCHORS);
}

function strandClass(anchor: QiStreamAnchor, k: number): 0 | 1 | 2 {
  const u = hashUnit(anchor.seed, k * 97 + 35);
  return u < 0.32 ? 0 : u < 0.7 ? 1 : 2;
}

/** Lists the ribbons to draw. The 260 cap is shared between anchors, so no rich land in view is left still. */
export function planRibbons(anchors: readonly QiStreamAnchor[], pxPerTile: number, reducedMotion: boolean): RibbonPlan[] {
  if (pxPerTile < RIBBON_MIN_PX_PER_TILE || anchors.length === 0) return [];
  const zoomDensity = clamp((pxPerTile - RIBBON_MIN_PX_PER_TILE) / 6, 0.35, 1);
  const lists = anchors.map((anchor) => {
    const full = anchor.tier === 4
      ? (reducedMotion ? 16 + Math.round(anchor.richness * 6) : 26 + Math.round(anchor.richness * 10))
      : (reducedMotion ? 7 + Math.round(anchor.richness * 2) : 11 + Math.round(anchor.richness * 5));
    const list: RibbonPlan[] = [];
    for (let k = 0; k < Math.max(1, Math.round(full * zoomDensity)); k += 1) {
      list.push({ anchor, k, companion: false });
      if (strandClass(anchor, k) === 0) list.push({ anchor, k, companion: true });
    }
    return list;
  });
  const out: RibbonPlan[] = [];
  for (let i = 0; out.length < MAX_RIBBONS; i += 1) {
    let added = false;
    for (const list of lists) {
      const item = list[i];
      if (item === undefined || out.length >= MAX_RIBBONS) continue;
      out.push(item);
      added = true;
    }
    if (!added) break;
  }
  return out;
}

interface Timing {
  readonly cls: 0 | 1 | 2;
  readonly phase: number;
  readonly period: number;
}

function ribbonTiming(plan: RibbonPlan): Timing {
  const { anchor, k } = plan;
  const cls = strandClass(anchor, k);
  const u = hashUnit(anchor.seed, k * 97 + 32);
  const fast = FAST_ELEMENTS.has(anchor.elementIdx) ? 0.9 : 1;
  const [lo, hi] = cls === 0 ? [7.2, 10.2] : cls === 1 ? [6.2, 9.2] : [5.6, 8.4];
  return { cls, phase: hashUnit(anchor.seed, k * 97 + 33), period: lerp(lo ?? 6, hi ?? 9, u) * fast };
}

/** Deterministic companion phase offset keyed only on `(anchor.seed, k, companion)` so cycles stay aligned. */
function ribbonLifeOffset(plan: RibbonPlan): number {
  if (!plan.companion) return 0;
  const { anchor, k } = plan;
  const uOff = hashUnit(anchor.seed, k * 97 + 47);
  const sign = hashUnit(anchor.seed, k * 97 + 48) < 0.5 ? 1 : -1;
  return lerp(0.05, 0.13, uOff) * sign;
}

/** Which life cycle the ribbon is in at `time`; a new cycle takes a new path. */
export function ribbonCycle(plan: RibbonPlan, time: number): number {
  const t = ribbonTiming(plan);
  return Math.floor(time / t.period + t.phase + ribbonLifeOffset(plan));
}

type Vec = readonly [number, number];

function norm(x: number, y: number, fallback: Vec): Vec {
  const l = Math.hypot(x, y);
  return l > 1e-6 ? [x / l, y / l] : fallback;
}

function mixDir(a: Vec, b: Vec, t: number): Vec {
  return norm(lerp(a[0], b[0], t), lerp(a[1], b[1], t), a);
}

function rotate(v: Vec, a: number): Vec {
  return [v[0] * Math.cos(a) - v[1] * Math.sin(a), v[0] * Math.sin(a) + v[1] * Math.cos(a)];
}

export type DensitySampler = (x: number, y: number) => number;

/** v1 `trace_uphill_qi_path`: three steps up the qi gradient, bent into an S-wave or a hook. */
export function traceUphillPath(
  density: DensitySampler,
  start: Vec,
  anchor: QiStreamAnchor,
  length: number,
  bend: number,
  u: { readonly heading: number; readonly curve: number; readonly shape: number; readonly sway: number },
): readonly [Vec, Vec, Vec, Vec] {
  const gradient = (x: number, y: number): Vec => [
    (density(x + 1.6, y) - density(x - 1.6, y)) / 3.2,
    (density(x, y + 1.6) - density(x, y - 1.6)) / 3.2,
  ];
  const drift = DRIFT_TILES[anchor.elementIdx] ?? [0.5, -0.86];
  const driftDir = norm(drift[0], drift[1], [0.5, -0.86]);
  const step = Math.max(0.6, length / 3);
  const bias = (u.heading - 0.5) * 0.4;
  const pts: Vec[] = [start];
  const dirs: Vec[] = [];
  let cur = start;
  for (let s = 0; s < 3; s += 1) {
    const here = density(cur[0], cur[1]);
    const g = gradient(cur[0], cur[1]);
    const gMag = Math.hypot(g[0], g[1]);
    const slope = smoothstep(GRAD_MIN_SLOPE, GRAD_FULL_SLOPE, gMag);
    const fx = cur[0] - anchor.tileX;
    const fy = cur[1] - anchor.tileY;
    const dist = Math.hypot(fx, fy);
    const out: Vec = dist > 0.08 ? [fx / dist, fy / dist] : driftDir;
    const swirl: Vec = [-out[1] * bend, out[0] * bend];
    const pull = clamp((dist - 1.2) / 5, 0.1, 0.45);
    let dir = norm(
      swirl[0] * 0.78 - out[0] * pull + driftDir[0] * 0.2,
      swirl[1] * 0.78 - out[1] * pull + driftDir[1] * 0.2,
      driftDir,
    );
    if (gMag > 1e-5) dir = mixDir(dir, rotate([g[0] / gMag, g[1] / gMag], bias * slope), slope);
    if (slope > 0.15) {
      const gm = gradient(cur[0] + dir[0] * step * 0.5, cur[1] + dir[1] * step * 0.5);
      const mMag = Math.hypot(gm[0], gm[1]);
      if (mMag > GRAD_MIN_SLOPE) {
        const mw = smoothstep(GRAD_MIN_SLOPE, GRAD_FULL_SLOPE, mMag);
        dir = mixDir(dir, rotate([gm[0] / mMag, gm[1] / mMag], bias * mw), 0.55 * mw);
      }
    }
    const at = (d: Vec, len: number): Vec => [cur[0] + d[0] * len, cur[1] + d[1] * len];
    let next = at(dir, step);
    if (density(next[0], next[1]) < here - 0.0015) {
      // Over a crest: coil round the peak instead of running down the far side.
      let coil = norm(swirl[0] * 0.85 + driftDir[0] * 0.15, swirl[1] * 0.85 + driftDir[1] * 0.15, dir);
      if (gMag > 1e-5) coil = norm(coil[0] * 0.72 + (g[0] / gMag) * 0.28, coil[1] * 0.72 + (g[1] / gMag) * 0.28, coil);
      const half = at(dir, step * 0.48);
      const coiled = at(coil, step * 0.76);
      const dHalf = density(half[0], half[1]);
      const dCoil = density(coiled[0], coiled[1]);
      if (dCoil >= dHalf && dCoil >= here - 0.008) {
        next = coiled;
        dir = coil;
      } else if (dHalf >= here - 0.004) {
        next = half;
      } else {
        next = at(coil, step * 0.52);
        dir = coil;
      }
    }
    pts.push(next);
    dirs.push(dir);
    cur = next;
  }
  const [p0, a, b, p3] = pts as [Vec, Vec, Vec, Vec];
  const [d0, d1] = dirs as [Vec, Vec, Vec];
  const traced = Math.hypot(a[0] - p0[0], a[1] - p0[1]) + Math.hypot(b[0] - a[0], b[1] - a[1]) + Math.hypot(p3[0] - b[0], p3[1] - b[1]);
  const amp = Math.max(traced, 1.8) * lerp(0.2, 0.36, u.curve) * bend;
  const k1 = u.shape < 0.64 ? 1 : 0.54;
  const k2 = u.shape < 0.64 ? -lerp(0.62, 0.98, u.sway) : 1.1;
  return [
    p0,
    [a[0] - d0[1] * amp * k1, a[1] + d0[0] * amp * k1],
    [b[0] - d1[1] * amp * k2, b[1] + d1[0] * amp * k2],
    p3,
  ];
}

function put(buf: Float32Array, slot: number, values: readonly number[]): void {
  buf.set(values, slot * values.length);
}

/** Writes every instanced attribute of ribbon `slot` for life cycle `cycle`. */
export function writeRibbon(buffers: RibbonBuffers, slot: number, plan: RibbonPlan, cycle: number, density: DensitySampler): void {
  const { anchor, k, companion } = plan;
  const { cls, phase, period } = ribbonTiming(plan);
  const rich = anchor.tier === 4;
  const seed = (anchor.seed ^ (Math.imul(cycle, 1664525) + Math.imul(k, 1013904223))) & 0x7fffffff;
  const u = (salt: number): number => hashUnit(seed, salt);
  const uSway = u(41);
  const uCurve = u(29);
  const uHarm = u(59);
  const uWidth = u(23);
  const uPinch = u(53);
  const uSpeed = u(47);

  const angle = hashUnit(anchor.seed, 3) * TAU + k * GOLDEN_ANGLE + (u(11) - 0.5) * 0.95 + (cycle % 17) * 0.67;
  const radius = lerp(rich ? 1.5 : 1.2, rich ? 13.5 : 9, Math.sqrt(u(13)));
  let start: Vec = [anchor.tileX + Math.cos(angle) * radius, anchor.tileY + Math.sin(angle) * radius];
  let live = density(start[0], start[1]) > 0.04;
  if (!live) {
    start = [lerp(anchor.tileX, start[0], 0.48), lerp(anchor.tileY, start[1], 0.48)];
    live = density(start[0], start[1]) > 0.04;
  }
  const bend = ((seed + k) & 1) === 0 ? 1 : -1;
  const wanted = rich ? lerp(4.8, 8.8, u(19)) : lerp(3.2, 6, u(19));
  let [p0, p1, p2, p3] = traceUphillPath(density, start, anchor, wanted, bend, {
    heading: u(17), curve: uCurve, shape: u(31), sway: uSway,
  });
  const pathLen = Math.max(2, Math.hypot(p3[0] - p0[0], p3[1] - p0[1]) * 0.55 + wanted * 0.45);

  const lean = ((seed >> 3) & 1) === 1;
  let span = cls === 0 ? lerp(0.46, 0.64, u(37)) : cls === 1 ? lerp(0.45, 0.62, u(37)) : lerp(0.48, 0.66, u(37));
  let harm: Vec = cls === 0
    ? [lerp(0.05, 0.22, uHarm), lerp(0.5, 0.78, uHarm)]
    : cls === 1
      ? (lean ? [lerp(0.32, 0.54, uHarm), lerp(0.76, 0.96, uHarm)] : [lerp(0.06, 0.24, uHarm), lerp(0.54, 0.82, uHarm)])
      : (lean ? [lerp(0.48, 0.7, uHarm), lerp(0.88, 1, uHarm)] : [lerp(0.1, 0.28, uHarm), lerp(0.58, 0.86, uHarm)]);
  let lum: Vec = cls === 0 ? (rich ? [0.28, 0.9] : [0.22, 0.78]) : cls === 1 ? (rich ? [0.34, 0.94] : [0.26, 0.82]) : (rich ? [0.42, 0.98] : [0.34, 0.88]);
  let width = cls === 0
    ? (rich ? lerp(0.76, 1.32, uWidth) : lerp(0.56, 0.96, uWidth))
    : cls === 1
      ? (rich ? lerp(0.38, 0.64, uWidth) : lerp(0.28, 0.48, uWidth))
      : (rich ? lerp(0.18, 0.3, uWidth) : lerp(0.14, 0.24, uWidth));
  let px: Vec = cls === 0 ? (rich ? [13, 30] : [9.5, 22]) : cls === 1 ? (rich ? [6.8, 16] : [5.2, 12]) : (rich ? [3.2, 7.2] : [2.6, 5.8]);
  const alphaMult = cls === 0 ? lerp(0.96, 1.08, uWidth) : cls === 1 ? lerp(0.94, 1.06, uWidth) : lerp(0.98, 1.1, uWidth);
  let alpha = Math.min(0.96, (rich ? lerp(0.84, 0.96, anchor.richness) : lerp(0.62, 0.76, anchor.richness)) * alphaMult);
  let wave: readonly number[] = [clamp(pathLen * lerp(0.035, 0.085, uSway), 0.14, 0.72) * bend, lerp(1.15, 2.35, uCurve), u(43) * TAU, pathLen];
  let pinch: readonly number[] = [lerp(1.3, 2.6, uPinch), uSway * TAU, u(43) * 13 + k * 0.41, lerp(0.05, 0.15, uSpeed) / (FAST_ELEMENTS.has(anchor.elementIdx) ? 0.9 : 1)];
  let repeats = cls === 0 ? 0.28 : cls === 1 ? 0.36 : 0.46;
  let lifeOffset = 0;

  if (companion) {
    // A hair-fine bright filament peeling off its heavy parent.
    const dir = norm(p3[0] - p0[0], p3[1] - p0[1], [1, 0]);
    const peel = lerp(0.32, 0.78, uCurve) * -bend;
    const off = (p: Vec, m: number): Vec => [p[0] - dir[1] * peel * m, p[1] + dir[0] * peel * m];
    [p0, p1, p2, p3] = [off(p0, 0.28), off(p1, 0.95), off(p2, -0.65), off(p3, 0.88)];
    const mult = lerp(0.26, 0.38, uPinch);
    width *= mult;
    px = [clamp(px[0] * mult, 2.6, 5.8), clamp(px[1] * mult, 2.6, 5.8)];
    span = clamp(span * lerp(0.86, 1.14, uPinch), 0.3, 0.58);
    harm = [lerp(0.54, 0.7, uHarm), lerp(0.86, 0.99, uHarm)];
    lum = [Math.min(1, lum[0] + 0.16), Math.min(1, lum[1] + 0.1)];
    lifeOffset = ribbonLifeOffset(plan);
    wave = [-(wave[0] ?? 0) * 0.85, (wave[1] ?? 0) * 1.25, (wave[2] ?? 0) + 1.9, pathLen];
    pinch = [(pinch[0] ?? 0) * 1.18, (pinch[1] ?? 0) + 2.4, (pinch[2] ?? 0) + 3.7, (pinch[3] ?? 0) * 1.25];
    alpha *= 0.94;
    repeats = 0.48;
  }

  const useSecondary = hashUnit(anchor.seed, k * 97 + 34) < (rich ? 0.34 : 0.28);
  const element = useSecondary ? anchor.secondaryIdx : anchor.elementIdx;
  put(buffers.aPath01, slot, [p0[0], p0[1], p1[0], p1[1]]);
  put(buffers.aPath23, slot, [p2[0], p2[1], p3[0], p3[1]]);
  put(buffers.aLife, slot, [phase, period, span, lifeOffset]);
  put(buffers.aWave, slot, wave);
  put(buffers.aShape, slot, [width, px[0], px[1], companion ? 2 : cls]);
  put(buffers.aPinch, slot, pinch);
  put(buffers.aHue, slot, [harm[0], harm[1], lum[0], lum[1]]);
  put(buffers.aTint, slot, [(element + 0.5) / ELEMENT_COUNT, live ? alpha : 0, repeats]);
}
