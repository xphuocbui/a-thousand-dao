/**
 * Pure builder for the campaign map's border ribbons: turns the authored polylines into one vertex
 * pair per point with a mitred normal, so lines stay unbroken at every bend and wherever two pieces of
 * the same border meet. Zero `three`, DOM, and React dependencies.
 */

import type { BorderPolyline } from "./map_assets.js";
import { MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";

/** `0` region line (dashed), `1` province line (dash-dot), `2` border between two holders (double line). */
export type BorderKind = 0 | 1 | 2;

export interface BorderBuffers {
  readonly positions: Float32Array;
  readonly normals: Float32Array;
  readonly arcSides: Float32Array;
  readonly kinds: Float32Array;
  readonly indices: Uint32Array;
}

type Vec = readonly [number, number];

/** Longest mitre, as a multiple of the line's half-width; sharper bends are bevelled to this. */
const MITRE_LIMIT = 2;

/**
 * Classifies a border line from the regions and sovereign holders on its two sides (`RC607-P2-03`).
 * Prefers true `region_holder_id` / `owner_sect_id` comparison so adjacent minor sects that collide
 * modulo-4 on `color_slot` (`10..13`) still draw double sovereign borders; falls back to `color_slot`
 * when holder IDs are absent.
 */
export function borderKind(
  line: BorderPolyline,
  regionByProvId: ReadonlyMap<number, number>,
  slotByProvId: ReadonlyMap<number, number>,
  holderByProvId?: ReadonlyMap<number, string>,
): BorderKind {
  const regA = regionByProvId.get(line.a) ?? 0;
  const regB = regionByProvId.get(line.b) ?? 0;
  if (regA <= 0 || regB <= 0) return 1;
  // Check sovereign holder difference BEFORE intra-region check so contested intra-region
  // borders stay double sovereign lines (`RC7A-P2-09`), while unclaimed sibling enclaves
  // inside the same region downgrade cleanly to thin province borders (v1 V04 F04 parity).
  if (holderByProvId !== undefined) {
    const hA = holderByProvId.get(line.a) ?? "";
    const hB = holderByProvId.get(line.b) ?? "";
    if (regA === regB) {
      return hA.length > 0 && hB.length > 0 && hA !== hB ? 2 : 1;
    }
    if ((hA.length > 0 || hB.length > 0) && hA !== hB) {
      return 2;
    }
    if (hA.length > 0 || hB.length > 0) return 0;
  } else if (regA === regB) {
    return 1;
  }
  const sA = slotByProvId.get(line.a) ?? 0;
  const sB = slotByProvId.get(line.b) ?? 0;
  if (regA === regB && (sA === 0 || sB === 0)) return 1;
  return sA !== sB ? 2 : 0;
}

/** Line points without repeats, as world coordinates. */
function worldPoints(line: BorderPolyline): Vec[] {
  const out: Vec[] = [];
  let lastX = Number.NaN;
  let lastY = Number.NaN;
  for (let i = 0; i + 1 < line.points.length; i += 2) {
    const x = line.points[i] ?? 0;
    const y = line.points[i + 1] ?? 0;
    if (Math.hypot(x - lastX, y - lastY) <= 1e-6) continue;
    out.push(tileToWorld(x, y));
    lastX = x;
    lastY = y;
  }
  return out;
}

function direction(from: Vec, to: Vec): Vec {
  const l = Math.hypot(to[0] - from[0], to[1] - from[1]) || 1;
  return [(to[0] - from[0]) / l, (to[1] - from[1]) / l];
}

/** Offset vector at a bend that keeps both edges at full width through the corner. */
export function mitreNormal(incoming: Vec, outgoing: Vec): Vec {
  const a: Vec = [-incoming[1], incoming[0]];
  const b: Vec = [-outgoing[1], outgoing[0]];
  const sx = a[0] + b[0];
  const sy = a[1] + b[1];
  const l = Math.hypot(sx, sy);
  if (l < 1e-3) return b;
  const mx = sx / l;
  const my = sy / l;
  const k = 1 / Math.max(mx * b[0] + my * b[1], 1 / MITRE_LIMIT);
  return [mx * k, my * k];
}

function endKey(p: Vec, kind: BorderKind): string {
  return `${kind}:${Math.round(p[0] * 1000)}:${Math.round(p[1] * 1000)}`;
}

/**
 * Builds the vertex buffers for every line. The layout depends only on `lines`, so after a change of
 * holders the new `normals` and `kinds` can be copied over the old ones.
 */
export function buildBorderBuffers(lines: readonly BorderPolyline[], kinds: readonly BorderKind[]): BorderBuffers {
  const paths = lines.map(worldPoints);
  // Directions leading away from each shared end point; exactly two of one kind make a through line.
  const ends = new Map<string, { readonly line: number; readonly atStart: boolean; readonly away: Vec }[]>();
  let vertexCount = 0;
  let segmentCount = 0;
  paths.forEach((pts, l) => {
    if (pts.length < 2) return;
    vertexCount += pts.length * 2;
    segmentCount += pts.length - 1;
    const kind = kinds[l] ?? 1;
    const first = pts[0];
    const second = pts[1];
    const prevEnd = pts[pts.length - 2];
    const last = pts[pts.length - 1];
    if (first === undefined || second === undefined || prevEnd === undefined || last === undefined) return;
    for (const end of [
      { point: first, line: l, atStart: true, away: direction(first, second) },
      { point: last, line: l, atStart: false, away: direction(last, prevEnd) },
    ]) {
      const key = endKey(end.point, kind);
      const list = ends.get(key);
      if (list === undefined) ends.set(key, [end]);
      else list.push(end);
    }
  });

  const positions = new Float32Array(vertexCount * 3);
  const normals = new Float32Array(vertexCount * 2);
  const arcSides = new Float32Array(vertexCount * 2);
  const kindOut = new Float32Array(vertexCount);
  const indices = new Uint32Array(segmentCount * 6);
  let v = 0;
  let ii = 0;

  paths.forEach((pts, l) => {
    if (pts.length < 2) return;
    const kind = kinds[l] ?? 1;
    const partnerAway = (p: Vec, atStart: boolean): Vec | null => {
      const list = ends.get(endKey(p, kind)) ?? [];
      if (list.length !== 2) return null;
      return list.find((e) => e.line !== l || e.atStart !== atStart)?.away ?? null;
    };
    let arc = 0;
    for (let p = 0; p < pts.length; p += 1) {
      const here = pts[p];
      if (here === undefined) continue;
      const prev = pts[p - 1];
      const next = pts[p + 1];
      let incoming = prev === undefined ? null : direction(prev, here);
      let outgoing = next === undefined ? null : direction(here, next);
      if (incoming === null) {
        const away = partnerAway(here, true);
        incoming = away === null ? outgoing : [-away[0], -away[1]];
      }
      if (outgoing === null) outgoing = partnerAway(here, false) ?? incoming;
      const n = mitreNormal(incoming ?? [1, 0], outgoing ?? [1, 0]);
      if (prev !== undefined) arc += Math.hypot(here[0] - prev[0], here[1] - prev[1]) / MAP_WORLD_SCALE;
      for (const side of [-1, 1]) {
        positions.set([here[0], here[1], 0], v * 3);
        normals.set(n, v * 2);
        arcSides.set([arc, side], v * 2);
        kindOut[v] = kind;
        v += 1;
      }
      if (next !== undefined) {
        indices.set([v - 2, v - 1, v, v - 1, v + 1, v], ii);
        ii += 6;
      }
    }
  });
  return { positions, normals, arcSides, kinds: kindOut, indices };
}
