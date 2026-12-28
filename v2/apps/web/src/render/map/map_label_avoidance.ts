/**
 * Pure screen-space geometric collision-avoidance helpers ported from
 * `main:src/ui/widgets/map_label_avoidance.gd` (`#5` Map Pin & Cluster Label Collision Avoidance).
 * Strictly zero DOM, zero React, zero Three.js, zero `as any`.
 */

import type { PlacedRect } from "./map_label_layout.js";

/** 2D point in CSS screen pixels. */
export interface Point2D {
  readonly x: number;
  readonly y: number;
}

/** 2D line segment in CSS screen pixels. */
export type Segment2D = readonly [Point2D, Point2D];

/** Input descriptor for one traveler pin or multi-traveler cluster medallion. */
export interface TravelerClusterAvoidanceInput {
  readonly id?: string | number;
  readonly basePos: Point2D;
  readonly count: number;
  readonly hasWatched: boolean;
}

/** Options controlling `repulseTravelerClusters` radii, hit boxes, and tile-offset conversion. */
export interface RepulseTravelerOptions {
  /** Active camera zoom (`px/tile`) used to compute `tileOffsetX`/`tileOffsetY` when > 0. */
  readonly pxPerTile?: number;
  readonly hitSideSingle?: number;
  readonly hitSideCluster?: number;
}

/** Repulsed placement result for one traveler pin or cluster medallion. */
export interface RepulsedTravelerCluster {
  readonly index: number;
  readonly id?: string | number;
  readonly pos: Point2D;
  readonly offsetX: number;
  readonly offsetY: number;
  readonly tileOffsetX: number;
  readonly tileOffsetY: number;
  /** Effective medallion disc radius (`13` single, `14` cluster, `+2` watched). */
  readonly discRadius: number;
  readonly pinRect: PlacedRect;
  readonly hitRect: PlacedRect;
}

/** Return payload for `repulseTravelerClusters`. */
export interface RepulseTravelerClustersResult {
  readonly clusters: readonly RepulsedTravelerCluster[];
  readonly placedRects: readonly PlacedRect[];
}

/** Viewport edge clamp margin (CSS px) matching v1 `map_label_avoidance.gd`. */
export const VIEWPORT_MARGIN_PX = 18;
/** Margin outside viewport bounds (CSS px) beyond which pins are treated as off-screen and not repulsed. */
export const OFFSCREEN_MARGIN_PX = 48;
/** Radial search ring distances (CSS px) matching v1 `map_label_avoidance.gd`. */
export const AVOIDANCE_RADIAL_RINGS: readonly number[] = [20, 30, 42, 56, 72, 90];
/** 8 unit search directions (cardinal + diagonal) matching v1 `map_label_avoidance.gd`. */
export const RADIAL_DIRS: readonly Point2D[] = [
  { x: 0, y: -1 }, { x: 0, y: 1 }, { x: 1, y: 0 }, { x: -1, y: 0 },
  { x: 0.7071, y: -0.7071 }, { x: 0.7071, y: 0.7071 },
  { x: -0.7071, y: 0.7071 }, { x: -0.7071, y: -0.7071 },
];

const NUDGE_DY_STEPS: readonly number[] = [0, -24, 24, -44, 44, -68, 68, -96, 96, -128, 128];
const NUDGE_DX_STEPS: readonly number[] = [0, -36, 36, -72, 72, -112, 112];
const DETOUR_AMPLITUDES: readonly number[] = [28, 52, 80, 112, 148, 190];

/** Expands (or shrinks when `pad < 0`) an AABB uniformly on all 4 sides. */
export const growRect = (r: PlacedRect, pad: number): PlacedRect => ({ x0: r.x0 - pad, y0: r.y0 - pad, x1: r.x1 + pad, y1: r.y1 + pad });
/** Inclusive point-in-AABB check. */
export const rectContainsPoint = (r: PlacedRect, pt: Point2D): boolean => pt.x >= r.x0 && pt.x <= r.x1 && pt.y >= r.y0 && pt.y <= r.y1;
/** Strict interior AABB overlap check matching Godot `Rect2.intersects(other)`. */
export const rectsIntersect = (a: PlacedRect, b: PlacedRect): boolean => a.x0 < b.x1 && a.x1 > b.x0 && a.y0 < b.y1 && a.y1 > b.y0;

const clamp = (v: number, lo: number, hi: number): number => (v < lo ? lo : v > hi ? hi : v);
const distSq = (a: Point2D, b: Point2D): number => (a.x - b.x) ** 2 + (a.y - b.y) ** 2;
const dist = (a: Point2D, b: Point2D): number => Math.hypot(a.x - b.x, a.y - b.y);
const clampToViewport = (pt: Point2D, bounds: Point2D, hasBounds: boolean): Point2D =>
  hasBounds
    ? { x: clamp(pt.x, VIEWPORT_MARGIN_PX, bounds.x - VIEWPORT_MARGIN_PX), y: clamp(pt.y, VIEWPORT_MARGIN_PX, bounds.y - VIEWPORT_MARGIN_PX) }
    : pt;
const isPointClear = (pt: Point2D, occluders: readonly PlacedRect[], pad: number): boolean =>
  occluders.every((r) => !rectContainsPoint(growRect(r, pad), pt));
const isPointInExpandedBounds = (pt: Point2D, bounds: Point2D, margin: number): boolean =>
  pt.x >= -margin && pt.x <= bounds.x + margin && pt.y >= -margin && pt.y <= bounds.y + margin;
const expandedViewportRect = (bounds: Point2D, margin: number): PlacedRect => ({
  x0: -margin,
  y0: -margin,
  x1: bounds.x + margin,
  y1: bounds.y + margin,
});

/**
 * Minimum-displacement orthogonal exit followed by radial ring search
 * (`[20, 30, 42, 56, 72, 90]` px × 8 directions) clearing every rect in `occluders`
 * with `pad`, clamped `18 px` inside `bounds`. Points outside `bounds` expanded by
 * `OFFSCREEN_MARGIN_PX` are returned unchanged so off-screen pins never snap onto the edge.
 */
export function nudgePointClear(
  base: Point2D,
  occluders: readonly PlacedRect[],
  pad: number,
  bounds: Point2D,
): Point2D {
  const hasBounds = bounds.x > 40 && bounds.y > 40;
  if (hasBounds && !isPointInExpandedBounds(base, bounds, OFFSCREEN_MARGIN_PX)) {
    return { x: base.x, y: base.y };
  }
  if (occluders.length === 0) return base;
  const activeOccluders = hasBounds
    ? occluders.filter((r) => rectsIntersect(r, expandedViewportRect(bounds, OFFSCREEN_MARGIN_PX)))
    : occluders;
  if (activeOccluders.length === 0) return base;
  const hits: PlacedRect[] = [];
  for (const r of activeOccluders) {
    const er = growRect(r, pad);
    if (rectContainsPoint(er, base)) hits.push(er);
  }
  if (hits.length === 0) return base;

  const cands: Point2D[] = [];
  for (const er of hits) {
    cands.push({ x: base.x, y: er.y0 - 0.5 }, { x: base.x, y: er.y1 + 0.5 }, { x: er.x0 - 0.5, y: base.y }, { x: er.x1 + 0.5, y: base.y });
  }
  cands.sort((a, b) => distSq(a, base) - distSq(b, base));

  for (const raw of cands) {
    const cand = clampToViewport(raw, bounds, hasBounds);
    if (isPointClear(cand, activeOccluders, pad)) return cand;
  }
  for (const radStep of AVOIDANCE_RADIAL_RINGS) {
    for (const d of RADIAL_DIRS) {
      const cand = clampToViewport({ x: base.x + d.x * radStep, y: base.y + d.y * radStep }, bounds, hasBounds);
      if (isPointClear(cand, activeOccluders, pad)) return cand;
    }
  }
  return base;
}

/**
 * Nudges each traveler or `+N` cluster disc clear of sect labels, Great Project icons,
 * map bubbles, and already-placed discs (radius `13` single / `14` cluster / `+2` watched).
 * Off-screen clusters (outside `bounds` + `OFFSCREEN_MARGIN_PX`) keep their exact `basePos`
 * with zero offset and do not occlude on-screen pins.
 */
export function repulseTravelerClusters(
  clusters: readonly TravelerClusterAvoidanceInput[],
  occluders: readonly PlacedRect[],
  bounds: Point2D,
  options: RepulseTravelerOptions = {},
): RepulseTravelerClustersResult {
  const placedRects: PlacedRect[] = [];
  const hasBounds = bounds.x > 40 && bounds.y > 40;
  const avoid: PlacedRect[] = hasBounds
    ? occluders.filter((r) => rectsIntersect(r, expandedViewportRect(bounds, OFFSCREEN_MARGIN_PX)))
    : [...occluders];
  const out: RepulsedTravelerCluster[] = [];
  const pxPerTile = options.pxPerTile !== undefined && options.pxPerTile > 0 ? options.pxPerTile : 0;
  const hitSideSingle = options.hitSideSingle ?? 26;
  const hitSideCluster = options.hitSideCluster ?? 28;

  for (let i = 0; i < clusters.length; i += 1) {
    const cl = clusters[i];
    if (cl === undefined) continue;
    const isMulti = cl.count > 1;
    const discRadius = (isMulti ? 14 : 13) + (cl.hasWatched ? 2 : 0);
    const inViewport = !hasBounds || isPointInExpandedBounds(cl.basePos, bounds, OFFSCREEN_MARGIN_PX);
    const pos = inViewport
      ? nudgePointClear(cl.basePos, avoid, discRadius + 2, bounds)
      : { x: cl.basePos.x, y: cl.basePos.y };
    const offsetX = pos.x - cl.basePos.x;
    const offsetY = pos.y - cl.basePos.y;
    const hh = (isMulti ? hitSideCluster : hitSideSingle) * 0.5;
    const hitRect: PlacedRect = { x0: pos.x - hh, y0: pos.y - hh, x1: pos.x + hh, y1: pos.y + hh };
    const pinRect: PlacedRect = { x0: pos.x - discRadius, y0: pos.y - discRadius, x1: pos.x + discRadius, y1: pos.y + discRadius };
    if (inViewport) {
      placedRects.push(pinRect);
      avoid.push(growRect(pinRect, 3));
    }
    out.push({
      index: i, ...(cl.id !== undefined ? { id: cl.id } : {}), pos, offsetX, offsetY,
      tileOffsetX: pxPerTile > 0 ? offsetX / pxPerTile : 0,
      tileOffsetY: pxPerTile > 0 ? offsetY / pxPerTile : 0,
      discRadius, pinRect, hitRect,
    });
  }
  return { clusters: out, placedRects };
}

/** Exact Liang-Barsky segment-vs-AABB intersection check ported from `map_label_avoidance.gd`. */
export function segmentIntersectsRect(a: Point2D, b: Point2D, rect: PlacedRect): boolean {
  if (rectContainsPoint(rect, a) || rectContainsPoint(rect, b)) return true;
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  let t0 = 0;
  let t1 = 1;
  const checks: readonly (readonly [number, number])[] = [
    [-dx, a.x - rect.x0], [dx, rect.x1 - a.x],
    [-dy, a.y - rect.y0], [dy, rect.y1 - a.y],
  ];
  for (const [p, q] of checks) {
    if (Math.abs(p) < 1e-6) {
      if (q < 0) return false;
    } else {
      const t = q / p;
      if (p < 0) {
        if (t > t1) return false;
        if (t > t0) t0 = t;
      } else {
        if (t < t0) return false;
        if (t < t1) t1 = t;
      }
    }
  }
  return t0 <= t1;
}

function countSegmentHits(a: Point2D, b: Point2D, rects: readonly PlacedRect[], pad: number): number {
  let hits = 0;
  for (const r of rects) if (segmentIntersectsRect(a, b, growRect(r, pad))) hits += 1;
  return hits;
}

function detourSegment(a: Point2D, b: Point2D, rects: readonly PlacedRect[], pad: number): Point2D[] {
  let firstHitIdx = -1;
  let firstNonEndpointIdx = -1;
  for (let i = 0; i < rects.length; i += 1) {
    const r = rects[i];
    if (r === undefined) continue;
    const grown = growRect(r, pad);
    if (!segmentIntersectsRect(a, b, grown)) continue;
    if (firstHitIdx < 0) firstHitIdx = i;
    if (!rectContainsPoint(grown, a) && !rectContainsPoint(grown, b)) { firstNonEndpointIdx = i; break; }
  }
  if (firstHitIdx < 0) return [a, b];
  const targetRect = rects[firstNonEndpointIdx >= 0 ? firstNonEndpointIdx : firstHitIdx];
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const lenD = Math.hypot(dx, dy);
  if (targetRect === undefined || lenD < 8) return [a, b];

  const er = growRect(targetRect, pad + 12);
  const mid: Point2D = { x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5 };
  const nx = -dy / lenD;
  const ny = dx / lenD;
  const singleCands: Point2D[] = [
    { x: er.x0, y: er.y0 }, { x: er.x1, y: er.y0 }, { x: er.x1, y: er.y1 }, { x: er.x0, y: er.y1 },
  ];
  for (const sign of [-1, 1] as const) {
    for (const amp of DETOUR_AMPLITUDES) singleCands.push({ x: mid.x + nx * amp * sign, y: mid.y + ny * amp * sign });
  }

  let bestPath: Point2D[] = [a, b];
  let bestHits = countSegmentHits(a, b, rects, pad);
  let bestLen = Infinity;
  for (const c of singleCands) {
    const h = countSegmentHits(a, c, rects, pad) + countSegmentHits(c, b, rects, pad);
    const plen = dist(a, c) + dist(c, b);
    if (h < bestHits || (h === bestHits && plen < bestLen)) { bestHits = h; bestLen = plen; bestPath = [a, c, b]; }
  }
  if (bestHits === 0) return bestPath;

  const bridges: readonly (readonly [Point2D, Point2D])[] = [
    [{ x: er.x0, y: er.y0 }, { x: er.x1, y: er.y0 }], [{ x: er.x0, y: er.y1 }, { x: er.x1, y: er.y1 }],
    [{ x: er.x0, y: er.y0 }, { x: er.x0, y: er.y1 }], [{ x: er.x1, y: er.y0 }, { x: er.x1, y: er.y1 }],
  ];
  for (const [bp1, bp2] of bridges) {
    const [p1, p2] = distSq(a, bp2) < distSq(a, bp1) ? [bp2, bp1] : [bp1, bp2];
    const hb = countSegmentHits(a, p1, rects, pad) + countSegmentHits(p1, p2, rects, pad) + countSegmentHits(p2, b, rects, pad);
    const blen = dist(a, p1) + dist(p1, p2) + dist(p2, b);
    if (hb < bestHits || (hb === bestHits && blen < bestLen)) { bestHits = hb; bestLen = blen; bestPath = [a, p1, p2, b]; }
  }
  return bestPath;
}

/**
 * Detours every colliding segment in a route polyline cleanly around all label rects
 * using 1-waypoint normal detours or 2-waypoint edge detours while keeping endpoints anchored.
 */
export function deflectRoutePtsClearOfLabels(
  pts: readonly Point2D[],
  labelRects: readonly PlacedRect[],
  pad = 8,
): Point2D[] {
  if (pts.length < 2 || labelRects.length === 0) return [...pts];
  const first = pts[0];
  if (first === undefined) return [];
  const out: Point2D[] = [first];
  for (let i = 0; i < pts.length - 1; i += 1) {
    const a = pts[i];
    const b = pts[i + 1];
    if (a === undefined || b === undefined) continue;
    const sub = detourSegment(a, b, labelRects, pad);
    for (let j = 1; j < sub.length; j += 1) {
      const p = sub[j];
      if (p !== undefined) out.push(p);
    }
  }
  return out;
}

/**
 * Nudges a label rect vertically (then horizontally) inside `[yMin, yMax]` to clear route
 * segments and pin/Great Project obstacle rects without overlapping `taken` labels.
 */
export function nudgeRectClearOfSegments(
  rect: PlacedRect,
  segments: readonly Segment2D[],
  pad: number,
  yMin: number,
  yMax: number,
  taken: readonly PlacedRect[] = [],
  avoidRects: readonly PlacedRect[] = [],
  avoidPad = 8,
): PlacedRect {
  const width = rect.x1 - rect.x0;
  const height = rect.y1 - rect.y0;
  const baseY0 = yMax > yMin + height ? clamp(rect.y0, yMin, yMax - height) : rect.y0;
  const base: PlacedRect = { x0: rect.x0, y0: baseY0, x1: rect.x1, y1: baseY0 + height };
  if (segments.length === 0 && avoidRects.length === 0) return base;

  const countHits = (cand: PlacedRect): number => {
    const ec = growRect(cand, pad);
    const ea = growRect(cand, avoidPad);
    let hits = 0;
    for (const seg of segments) if (segmentIntersectsRect(seg[0], seg[1], ec)) hits += 1;
    for (const ar of avoidRects) if (rectsIntersect(ea, ar)) hits += 1;
    return hits;
  };
  const baseHits = countHits(base);
  if (baseHits === 0) return base;

  let bestRect = base;
  let bestHits = baseHits;
  let bestD2 = Infinity;
  for (const dy of NUDGE_DY_STEPS) {
    for (const dx of NUDGE_DX_STEPS) {
      if (dy === 0 && dx === 0) continue;
      const candX0 = base.x0 + dx;
      const candY0 = yMax > yMin + height ? clamp(base.y0 + dy, yMin, yMax - height) : base.y0 + dy;
      const cand: PlacedRect = { x0: candX0, y0: candY0, x1: candX0 + width, y1: candY0 + height };
      const inner = growRect(cand, -3);
      if (taken.some((t) => rectsIntersect(inner, growRect(t, -3)))) continue;
      const h = countHits(cand);
      const d2 = (cand.x0 - base.x0) ** 2 + (cand.y0 - base.y0) ** 2;
      if (h < bestHits || (h === bestHits && d2 < bestD2)) {
        bestHits = h; bestD2 = d2; bestRect = cand;
        if (h === 0 && Math.abs(dx) <= 0.1 && d2 <= 24 * 24) return bestRect;
      }
    }
  }
  return bestRect;
}
