/**
 * Pure tile-boundary extraction, Chaikin smoothing, and mitred ribbon buffer builders
 * for `map_province_outline.ts` (`src/ui/map/map_view.gd:4456-4522, 7791-7811`).
 */

import { mitreNormal } from "./map_border_lines.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, tileToWorld } from "./map_camera.js";

export type TilePoint = readonly [number, number];

export interface ProvinceTileBounds {
  readonly x0: number;
  readonly y0: number;
  /** Exclusive upper X bound (`maxX + 1`). */
  readonly x1: number;
  /** Exclusive upper Y bound (`maxY + 1`). */
  readonly y1: number;
}

export interface OutlinePolyline {
  readonly points: readonly TilePoint[];
  readonly closed: boolean;
}

export interface OutlineRibbonBuffers {
  readonly positions: Float32Array;
  readonly normals: Float32Array;
  readonly sides: Float32Array;
  readonly indices: Uint32Array;
}

const CARDINAL_EDGES: readonly (readonly [number, number, number, number, number, number])[] = [
  [0, -1, 0, 0, 1, 0],
  [0, 1, 0, 1, 1, 1],
  [-1, 0, 0, 0, 0, 1],
  [1, 0, 1, 0, 1, 1],
];

export const EMPTY_RIBBON: OutlineRibbonBuffers = {
  positions: new Float32Array(0),
  normals: new Float32Array(0),
  sides: new Float32Array(0),
  indices: new Uint32Array(0),
};

/** Precomputes per-province tile bounding boxes once when `idGrid` loads (`map_view.gd:7791-7811`). */
export function computeProvinceBounds(
  idGrid: Uint16Array,
  gridWidth = MAP_GRID_WIDTH,
  gridHeight = MAP_GRID_HEIGHT,
): Map<number, ProvinceTileBounds> {
  const acc = new Map<number, [number, number, number, number]>();
  for (let y = 0; y < gridHeight; y += 1) {
    const rowOff = y * gridWidth;
    for (let x = 0; x < gridWidth; x += 1) {
      const id = idGrid[rowOff + x] ?? 0;
      if (id <= 0) continue;
      const bb = acc.get(id);
      if (bb === undefined) {
        acc.set(id, [x, y, x, y]);
      } else {
        if (x < bb[0]) bb[0] = x;
        if (x > bb[2]) bb[2] = x;
        if (y < bb[1]) bb[1] = y;
        if (y > bb[3]) bb[3] = y;
      }
    }
  }
  const out = new Map<number, ProvinceTileBounds>();
  for (const [id, bb] of acc) {
    out.set(id, { x0: bb[0], y0: bb[1], x1: bb[2] + 1, y1: bb[3] + 1 });
  }
  return out;
}

function samePoint(a: TilePoint, b: TilePoint): boolean {
  return Math.abs(a[0] - b[0]) <= 1e-6 && Math.abs(a[1] - b[1]) <= 1e-6;
}

/**
 * Chains unit tile-boundary edges into polylines/loops (`map_view.gd:4456-4496`).
 * Breaks at degree != 2 junctions (e.g. diagonal pinch corners) so closed sub-loops never cross.
 */
export function chainEdges(
  ea: readonly TilePoint[],
  eb: readonly TilePoint[],
  gridWidth = MAP_GRID_WIDTH,
): OutlinePolyline[] {
  const stride = gridWidth + 1;
  const keyOf = (p: TilePoint): number => Math.round(p[1]) * stride + Math.round(p[0]);
  const at = new Map<number, number[]>();
  const pointByKey = new Map<number, TilePoint>();

  for (let i = 0; i < ea.length; i += 1) {
    const a = ea[i];
    const b = eb[i];
    if (a === undefined || b === undefined) continue;
    for (const q of [a, b]) {
      const k = keyOf(q);
      let list = at.get(k);
      if (list === undefined) {
        list = [];
        at.set(k, list);
        pointByKey.set(k, q);
      }
      list.push(i);
    }
  }

  const used = new Uint8Array(ea.length);
  const out: OutlinePolyline[] = [];

  const walk = (start: TilePoint, first: number): OutlinePolyline => {
    const pts: TilePoint[] = [start];
    let e = first;
    let curKey = keyOf(start);
    while (e >= 0) {
      used[e] = 1;
      const a = ea[e];
      const b = eb[e];
      if (a === undefined || b === undefined) break;
      const cur = keyOf(a) === curKey ? b : a;
      curKey = keyOf(cur);
      pts.push(cur);
      let nxt = -1;
      const here = at.get(curKey);
      if (here !== undefined && here.length === 2) {
        for (let j = 0; j < here.length; j += 1) {
          const candidate = here[j];
          if (candidate !== undefined && used[candidate] === 0) {
            nxt = candidate;
            break;
          }
        }
      }
      e = nxt;
    }
    const firstPt = pts[0];
    const lastPt = pts[pts.length - 1];
    const closed = pts.length >= 4 && firstPt !== undefined && lastPt !== undefined && samePoint(firstPt, lastPt);
    return { points: pts, closed };
  };

  // Pass 1: chains starting at non-plain junctions (e.g. diagonal pinch vertices with degree 4).
  for (const [k, here] of at) {
    if (here.length === 2) continue;
    const start = pointByKey.get(k);
    if (start === undefined) continue;
    for (let j = 0; j < here.length; j += 1) {
      const idx = here[j];
      if (idx !== undefined && used[idx] === 0) {
        out.push(walk(start, idx));
      }
    }
  }

  // Pass 2: closed perimeter loops where every vertex has degree 2.
  for (let i = 0; i < ea.length; i += 1) {
    if (used[i] === 0) {
      const start = ea[i];
      if (start !== undefined) out.push(walk(start, i));
    }
  }
  return out;
}

/** Midpoint smoothing pass (`map_view.gd:4499-4506`), wrapping seamlessly around closed loops. */
export function smoothMidpoints(pts: readonly TilePoint[], closed: boolean): TilePoint[] {
  if (closed) {
    const first = pts[0];
    const last = pts[pts.length - 1];
    const uniqueCount =
      first !== undefined && last !== undefined && pts.length > 1 && samePoint(first, last)
        ? pts.length - 1
        : pts.length;
    if (uniqueCount < 3) return [...pts];
    const out: TilePoint[] = [];
    for (let i = 0; i < uniqueCount; i += 1) {
      const a = pts[i];
      const b = pts[(i + 1) % uniqueCount];
      if (a === undefined || b === undefined) continue;
      out.push([(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5]);
    }
    const head = out[0];
    if (head !== undefined) out.push(head);
    return out;
  }
  if (pts.length < 3) return [...pts];
  const first = pts[0];
  const last = pts[pts.length - 1];
  if (first === undefined || last === undefined) return [...pts];
  const out: TilePoint[] = [first];
  for (let i = 0; i < pts.length - 1; i += 1) {
    const a = pts[i];
    const b = pts[i + 1];
    if (a === undefined || b === undefined) continue;
    out.push([(a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5]);
  }
  out.push(last);
  return out;
}

/** One Chaikin corner-cutting pass (`map_view.gd:4510-4522`), wrapping seamlessly around closed loops. */
export function smoothChaikin(pts: readonly TilePoint[], closed: boolean): TilePoint[] {
  if (closed) {
    const first = pts[0];
    const last = pts[pts.length - 1];
    const uniqueCount =
      first !== undefined && last !== undefined && pts.length > 1 && samePoint(first, last)
        ? pts.length - 1
        : pts.length;
    if (uniqueCount < 3) return [...pts];
    const out: TilePoint[] = [];
    for (let i = 0; i < uniqueCount; i += 1) {
      const a = pts[i];
      const b = pts[(i + 1) % uniqueCount];
      if (a === undefined || b === undefined) continue;
      out.push([a[0] + (b[0] - a[0]) * 0.25, a[1] + (b[1] - a[1]) * 0.25]);
      out.push([a[0] + (b[0] - a[0]) * 0.75, a[1] + (b[1] - a[1]) * 0.75]);
    }
    const head = out[0];
    if (head !== undefined) out.push(head);
    return out;
  }
  if (pts.length < 3) return [...pts];
  const first = pts[0];
  const last = pts[pts.length - 1];
  if (first === undefined || last === undefined) return [...pts];
  const out: TilePoint[] = [first];
  for (let i = 0; i < pts.length - 1; i += 1) {
    const a = pts[i];
    const b = pts[i + 1];
    if (a === undefined || b === undefined) continue;
    if (i > 0) out.push([a[0] + (b[0] - a[0]) * 0.25, a[1] + (b[1] - a[1]) * 0.25]);
    if (i < pts.length - 2) out.push([a[0] + (b[0] - a[0]) * 0.75, a[1] + (b[1] - a[1]) * 0.75]);
  }
  out.push(last);
  return out;
}

/**
 * Extracts and smooths (`midpoints -> chaikin -> chaikin`) all closed-perimeter boundary loops
 * for `provId > 0`, checking all 4 cardinal neighbors including sea (`0`).
 */
export function extractProvinceOutlinePolylines(
  idGrid: Uint16Array,
  provId: number,
  bounds: ReadonlyMap<number, ProvinceTileBounds>,
  gridWidth = MAP_GRID_WIDTH,
  gridHeight = MAP_GRID_HEIGHT,
): OutlinePolyline[] {
  if (provId <= 0) return [];
  const box = bounds.get(provId);
  if (box === undefined) return [];

  const provAt = (x: number, y: number): number => {
    if (x < 0 || y < 0 || x >= gridWidth || y >= gridHeight) return 0;
    return idGrid[y * gridWidth + x] ?? 0;
  };

  const ea: TilePoint[] = [];
  const eb: TilePoint[] = [];
  for (let y = box.y0; y < box.y1; y += 1) {
    for (let x = box.x0; x < box.x1; x += 1) {
      if (provAt(x, y) !== provId) continue;
      for (let k = 0; k < CARDINAL_EDGES.length; k += 1) {
        const edge = CARDINAL_EDGES[k];
        if (edge === undefined) continue;
        if (provAt(x + edge[0], y + edge[1]) !== provId) {
          ea.push([x + edge[2], y + edge[3]]);
          eb.push([x + edge[4], y + edge[5]]);
        }
      }
    }
  }

  const out: OutlinePolyline[] = [];
  for (const chain of chainEdges(ea, eb, gridWidth)) {
    const smoothed = smoothChaikin(smoothChaikin(smoothMidpoints(chain.points, chain.closed), chain.closed), chain.closed);
    if (smoothed.length >= 2) {
      out.push({ points: smoothed, closed: chain.closed });
    }
  }
  return out;
}

function direction(from: TilePoint, to: TilePoint): TilePoint {
  const len = Math.hypot(to[0] - from[0], to[1] - from[1]) || 1;
  return [(to[0] - from[0]) / len, (to[1] - from[1]) / len];
}

/**
 * Converts smoothed province outline polylines into mitred screen-constant ribbon buffers.
 * Closed loops share their wrap vertices directly so there is zero seam or corner gap.
 */
export function buildOutlineRibbonBuffers(polylines: readonly OutlinePolyline[]): OutlineRibbonBuffers {
  const prepared: { readonly world: TilePoint[]; readonly closed: boolean }[] = [];
  let vertexCount = 0;
  let segmentCount = 0;

  for (let i = 0; i < polylines.length; i += 1) {
    const pl = polylines[i];
    if (pl === undefined || pl.points.length < 2) continue;
    const world: TilePoint[] = [];
    for (let j = 0; j < pl.points.length; j += 1) {
      const p = pl.points[j];
      if (p === undefined) continue;
      const w = tileToWorld(p[0], p[1]);
      const prev = world[world.length - 1];
      if (prev !== undefined && Math.hypot(w[0] - prev[0], w[1] - prev[1]) <= 1e-6) continue;
      world.push(w);
    }
    if (pl.closed && world.length > 1) {
      const first = world[0];
      const last = world[world.length - 1];
      if (first !== undefined && last !== undefined && Math.hypot(first[0] - last[0], first[1] - last[1]) <= 1e-6) {
        world.pop();
      }
    }
    if (pl.closed && world.length < 3) continue;
    if (!pl.closed && world.length < 2) continue;
    vertexCount += world.length * 2;
    segmentCount += pl.closed ? world.length : world.length - 1;
    prepared.push({ world, closed: pl.closed });
  }

  if (vertexCount === 0 || segmentCount === 0) return EMPTY_RIBBON;

  const positions = new Float32Array(vertexCount * 3);
  const normals = new Float32Array(vertexCount * 2);
  const sides = new Float32Array(vertexCount);
  const indices = new Uint32Array(segmentCount * 6);

  let v = 0;
  let ii = 0;
  for (let i = 0; i < prepared.length; i += 1) {
    const item = prepared[i];
    if (item === undefined) continue;
    const pts = item.world;
    const nPts = pts.length;
    const baseVertex = v;

    for (let p = 0; p < nPts; p += 1) {
      const here = pts[p];
      if (here === undefined) continue;
      const prev = item.closed ? pts[(p - 1 + nPts) % nPts] : pts[p - 1];
      const next = item.closed ? pts[(p + 1) % nPts] : pts[p + 1];
      const incoming = prev !== undefined ? direction(prev, here) : null;
      const outgoing = next !== undefined ? direction(here, next) : null;
      const normal = mitreNormal(incoming ?? outgoing ?? [1, 0], outgoing ?? incoming ?? [1, 0]);

      for (const side of [-1, 1]) {
        positions[v * 3] = here[0];
        positions[v * 3 + 1] = here[1];
        positions[v * 3 + 2] = 0;
        normals[v * 2] = normal[0];
        normals[v * 2 + 1] = normal[1];
        sides[v] = side;
        v += 1;
      }
    }

    const segs = item.closed ? nPts : nPts - 1;
    for (let p = 0; p < segs; p += 1) {
      const q = (p + 1) % nPts;
      const p0 = baseVertex + p * 2;
      const p1 = p0 + 1;
      const q0 = baseVertex + q * 2;
      const q1 = q0 + 1;
      indices[ii] = p0;
      indices[ii + 1] = p1;
      indices[ii + 2] = q0;
      indices[ii + 3] = p1;
      indices[ii + 4] = q1;
      indices[ii + 5] = q0;
      ii += 6;
    }
  }

  return { positions, normals, sides, indices };
}
