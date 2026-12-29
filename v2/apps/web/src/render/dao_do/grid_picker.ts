/**
 * O(1) spatial grid-hash CPU picker and CSR BFS shortest-path / frontier solver.
 *
 * Strictly zero Three.js and zero DOM dependencies.
 */

import { clusterVisualRadiusWorld } from "./halo_anim_helpers.js";
import {
  NODE_FLAG_GATED,
  nodeWorldRadius,
  type DaoPickResult,
  type GraphScenePayload,
} from "./types.js";

const CELL_SIZE = 4.0;
const CELL_BIAS = 1024;

function packCellKey(cx: number, cy: number): number {
  return ((cx + CELL_BIAS) << 14) ^ (cy + CELL_BIAS);
}

/** Constant-time spatial hash grid supporting O(1) hover/click picking over 8,066+ nodes. */
export class SpatialGridPicker {
  private readonly cells = new Map<number, number[]>();
  private readonly cellSize: number;
  private payload: GraphScenePayload | null = null;
  private pickableClusters: ReadonlySet<number> | null = null;

  constructor(cellSize = CELL_SIZE) {
    this.cellSize = cellSize;
  }

  rebuild(payload: GraphScenePayload): void {
    this.cells.clear();
    this.payload = payload;
    const n = payload.nodeCount;
    for (let i = 0; i < n; i += 1) {
      const cx = Math.floor((payload.posX[i] ?? 0) / this.cellSize);
      const cy = Math.floor((payload.posY[i] ?? 0) / this.cellSize);
      const key = packCellKey(cx, cy);
      const bucket = this.cells.get(key);
      if (bucket !== undefined) {
        bucket.push(i);
      } else {
        this.cells.set(key, [i]);
      }
    }
  }

  clear(): void {
    this.cells.clear();
    this.payload = null;
  }

  /** Limits empty-space cluster picks to clusters whose halo is on screen (`null` = every cluster, Mastery Mode). */
  setPickableClusters(ids: ReadonlySet<number> | null): void {
    this.pickableClusters = ids;
  }

  pick(worldX: number, worldY: number, scalePxPerUnit: number): DaoPickResult {
    const payload = this.payload;
    if (payload === null || payload.nodeCount === 0) {
      return { nodeDense: -1, nodeRawId: null, clusterId: null };
    }

    const minHitWorld = 11.0 / Math.max(scalePxPerUnit, 0.25);
    const searchRadius = Math.max(minHitWorld, 1.35);
    const rawCellSpan = Math.max(1, Math.ceil(searchRadius / this.cellSize));

    let bestDense = -1;
    let bestScore = Number.POSITIVE_INFINITY;

    const considerDense = (dense: number): void => {
      if (dense < 0) return;
      const nx = payload.posX[dense] ?? 0;
      const ny = payload.posY[dense] ?? 0;
      const dist = Math.hypot(worldX - nx, worldY - ny);
      const kindCode = payload.kindCodes[dense] ?? 0;
      const hitR = Math.max(nodeWorldRadius(kindCode) * 1.15, minHitWorld);
      if (dist <= hitR) {
        // Normalized distance so larger keystones/notables win ties cleanly.
        const score = dist / hitR;
        if (score < bestScore) {
          bestScore = score;
          bestDense = dense;
        }
      }
    };

    if (rawCellSpan > 4) {
      // At very low zoom scales (`searchRadius > 16`), fall back to exact linear scan so hit radii never clip.
      for (let dense = 0; dense < payload.nodeCount; dense += 1) {
        considerDense(dense);
      }
    } else {
      const ccx = Math.floor(worldX / this.cellSize);
      const ccy = Math.floor(worldY / this.cellSize);
      for (let dy = -rawCellSpan; dy <= rawCellSpan; dy += 1) {
        for (let dx = -rawCellSpan; dx <= rawCellSpan; dx += 1) {
          const bucket = this.cells.get(packCellKey(ccx + dx, ccy + dy));
          if (bucket === undefined) continue;
          for (let bi = 0; bi < bucket.length; bi += 1) {
            considerDense(bucket[bi] ?? -1);
          }
        }
      }
    }

    if (bestDense >= 0) {
      const cid = payload.clusterIds[bestDense] ?? -1;
      return {
        nodeDense: bestDense,
        nodeRawId: payload.rawIds[bestDense] ?? null,
        clusterId: cid > 0 ? cid : null,
      };
    }

    // Secondary pick: inside a drawn cluster sigil; the relatively nearest one wins where sigils overlap.
    let bestCluster: number | null = null;
    let bestClusterScore = Number.POSITIVE_INFINITY;
    for (let i = 0; i < payload.clusters.length; i += 1) {
      const hull = payload.clusters[i];
      if (hull === undefined || hull.isKeystone) {
        continue;
      }
      if (this.pickableClusters !== null && !this.pickableClusters.has(hull.clusterId)) continue;
      const score = Math.hypot(worldX - hull.cx, worldY - hull.cy) / clusterVisualRadiusWorld(hull.radius);
      if (score <= 1 && score < bestClusterScore) {
        bestClusterScore = score;
        bestCluster = hull.clusterId;
      }
    }

    return {
      nodeDense: -1,
      nodeRawId: null,
      clusterId: bestCluster,
    };
  }
}

/** Builds flat CSR adjacency arrays from undirected dense edge lists. */
export function buildCsrAdjacency(
  nodeCount: number,
  edgeFromDense: Int32Array,
  edgeToDense: Int32Array,
): { readonly adjOff: Int32Array; readonly adjDst: Int32Array } {
  const counts = new Int32Array(nodeCount);
  const edgeCount = edgeFromDense.length;
  for (let i = 0; i < edgeCount; i += 1) {
    const a = edgeFromDense[i] ?? -1;
    const b = edgeToDense[i] ?? -1;
    if (a >= 0 && a < nodeCount && b >= 0 && b < nodeCount && a !== b) {
      counts[a] = (counts[a] ?? 0) + 1;
      counts[b] = (counts[b] ?? 0) + 1;
    }
  }
  const adjOff = new Int32Array(nodeCount + 1);
  let cursor = 0;
  for (let i = 0; i < nodeCount; i += 1) {
    adjOff[i] = cursor;
    cursor += counts[i] ?? 0;
  }
  adjOff[nodeCount] = cursor;

  const adjDst = new Int32Array(cursor);
  const write = adjOff.slice(0, nodeCount);
  for (let i = 0; i < edgeCount; i += 1) {
    const a = edgeFromDense[i] ?? -1;
    const b = edgeToDense[i] ?? -1;
    if (a >= 0 && a < nodeCount && b >= 0 && b < nodeCount && a !== b) {
      const wa = write[a] ?? 0;
      const wb = write[b] ?? 0;
      adjDst[wa] = b;
      adjDst[wb] = a;
      write[a] = wa + 1;
      write[b] = wb + 1;
    }
  }
  return { adjOff, adjDst };
}

/** Marks frontier (immediately reachable unallocated) dense node indices. */
export function computeFrontierMask(
  payload: GraphScenePayload,
  openIds: ReadonlySet<number>,
  plannedIds: ReadonlySet<number>,
  chaosGateOpen: boolean,
): Uint8Array {
  const mask = new Uint8Array(payload.nodeCount);
  const checkSource = (rawId: number): void => {
    const dense = payload.denseByRaw.get(rawId);
    if (dense === undefined) {
      return;
    }
    const lo = payload.adjOff[dense] ?? 0;
    const hi = payload.adjOff[dense + 1] ?? 0;
    for (let e = lo; e < hi; e += 1) {
      const nb = payload.adjDst[e] ?? -1;
      if (nb < 0) continue;
      const nbRaw = payload.rawIds[nb] ?? -1;
      if (openIds.has(nbRaw) || plannedIds.has(nbRaw)) continue;
      if (!chaosGateOpen && ((payload.flags[nb] ?? 0) & NODE_FLAG_GATED) !== 0) continue;
      mask[nb] = 1;
    }
  };
  for (const id of openIds) checkSource(id);
  for (const id of plannedIds) checkSource(id);
  return mask;
}

/**
 * Multi-source BFS finding the shortest purchase path (raw IDs, excluding already-open roots)
 * from any node in `sourceIds` to `targetRawId`. Returns `[]` if unreachable.
 */
export function computeShortestPath(
  payload: GraphScenePayload,
  sourceIds: ReadonlySet<number>,
  targetRawId: number,
  chaosGateOpen: boolean,
): number[] {
  const targetDense = payload.denseByRaw.get(targetRawId);
  if (targetDense === undefined || sourceIds.has(targetRawId)) {
    return [];
  }
  if (!chaosGateOpen && ((payload.flags[targetDense] ?? 0) & NODE_FLAG_GATED) !== 0) {
    return [];
  }

  const n = payload.nodeCount;
  const parent = new Int32Array(n);
  parent.fill(-1);
  const queue = new Int32Array(n);
  let head = 0;
  let tail = 0;

  for (const raw of sourceIds) {
    const dense = payload.denseByRaw.get(raw);
    if (dense !== undefined && parent[dense] === -1) {
      parent[dense] = dense;
      queue[tail] = dense;
      tail += 1;
    }
  }
  if (tail === 0) {
    return [];
  }

  let found = false;
  while (head < tail) {
    const u = queue[head] ?? 0;
    head += 1;
    const lo = payload.adjOff[u] ?? 0;
    const hi = payload.adjOff[u + 1] ?? 0;
    for (let e = lo; e < hi; e += 1) {
      const v = payload.adjDst[e] ?? -1;
      if (v < 0 || parent[v] !== -1) continue;
      if (!chaosGateOpen && ((payload.flags[v] ?? 0) & NODE_FLAG_GATED) !== 0) continue;
      parent[v] = u;
      if (v === targetDense) {
        found = true;
        break;
      }
      queue[tail] = v;
      tail += 1;
    }
    if (found) break;
  }

  if (!found) {
    return [];
  }

  const rev: number[] = [];
  let cur = targetDense;
  while (cur >= 0 && parent[cur] !== cur) {
    const raw = payload.rawIds[cur] ?? -1;
    if (raw >= 0) rev.push(raw);
    cur = parent[cur] ?? -1;
  }
  rev.reverse();
  return rev;
}
