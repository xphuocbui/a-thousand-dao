/**
 * Converters adapting live `DaoDoTopologyView` (8,066 nodes / 8,933 edges) and
 * `DaoWayGraphView` (any of the 301 Dao Ways) onto the shared instanced `GraphScenePayload`.
 */

import type { DaoDoTopologyView, DaoWayGraphView } from "@ttd/bridge-types";
import { buildCsrAdjacency } from "./grid_picker.js";
import {
  NODE_FLAG_GATED,
  VISUAL_SPREAD,
  areaCodeForSlug,
  nodeKindCode,
  parseRuntimeRgbBytes,
  type ClusterHull,
  type GraphScenePayload,
  type WorldBounds,
} from "./types.js";

/** Parsed edge motif colors from `assets/data/dao_do_edge_styles.json`. */
export interface EdgeStyleMap {
  readonly colors: Map<string, readonly [number, number, number]>;
}

function edgeStyleKey(a: number, b: number): string {
  return a <= b ? `${a}:${b}` : `${b}:${a}`;
}

/** Parses `dao_do_edge_styles.json` color table without `#hex` literals in TS source. */
export function parseEdgeStyles(raw: unknown): EdgeStyleMap {
  const colors = new Map<string, readonly [number, number, number]>();
  if (typeof raw !== "object" || raw === null || !("colors" in raw)) {
    return { colors };
  }
  const colorTable = (raw as { readonly colors?: unknown }).colors;
  if (typeof colorTable !== "object" || colorTable === null) {
    return { colors };
  }
  for (const [k, v] of Object.entries(colorTable)) {
    if (typeof v !== "string") continue;
    const rgb = parseRuntimeRgbBytes(v);
    if (rgb !== null) {
      colors.set(k, rgb);
    }
  }
  return { colors };
}

function computeBounds(posX: Float32Array, posY: Float32Array): WorldBounds {
  if (posX.length === 0) {
    return { minX: -10, maxX: 10, minY: -10, maxY: 10 };
  }
  let minX = Number.POSITIVE_INFINITY;
  let maxX = Number.NEGATIVE_INFINITY;
  let minY = Number.POSITIVE_INFINITY;
  let maxY = Number.NEGATIVE_INFINITY;
  for (let i = 0; i < posX.length; i += 1) {
    const x = posX[i] ?? 0;
    const y = posY[i] ?? 0;
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
  }
  return { minX, maxX, minY, maxY };
}

/** Builds a `GraphScenePayload` for all 8,066 Dao Do v5 nodes, 8,933 edges, and cluster hulls. */
export function buildMainGraphPayload(
  topo: DaoDoTopologyView,
  edgeStyles?: EdgeStyleMap | null,
): GraphScenePayload {
  const n = topo.node_count;
  const e = topo.edge_count;

  const rawIds = new Int32Array(n);
  const denseByRaw = new Map<number, number>();
  const posX = new Float32Array(n);
  const posY = new Float32Array(n);
  const kindCodes = new Uint8Array(n);
  const areaCodes = new Uint8Array(n);
  const clusterIds = new Int32Array(n);
  const flags = new Uint8Array(n);
  let startDenseIndex = 0;

  for (let i = 0; i < n; i += 1) {
    const id = topo.node_ids[i] ?? i;
    rawIds[i] = id;
    denseByRaw.set(id, i);
    posX[i] = (topo.node_x[i] ?? 0) * VISUAL_SPREAD;
    posY[i] = (topo.node_y[i] ?? 0) * VISUAL_SPREAD;
    const kc = nodeKindCode(topo.node_kinds[i] ?? "small");
    kindCodes[i] = kc;
    areaCodes[i] = areaCodeForSlug(topo.node_areas[i] ?? "exact");
    clusterIds[i] = topo.node_clusters[i] ?? 0;
    flags[i] = topo.node_flags[i] ?? 0;
    if (kc === 4 && startDenseIndex === 0) {
      startDenseIndex = i;
    }
  }

  const edgeFromDense = new Int32Array(e);
  const edgeToDense = new Int32Array(e);
  const edgeFlags = new Uint8Array(e);
  const edgeMotifRgb = edgeStyles !== undefined && edgeStyles !== null ? new Uint8Array(e * 3) : null;

  for (let i = 0; i < e; i += 1) {
    const rf = topo.edge_from[i] ?? 0;
    const rt = topo.edge_to[i] ?? 0;
    const df = denseByRaw.get(rf) ?? 0;
    const dt = denseByRaw.get(rt) ?? 0;
    edgeFromDense[i] = df;
    edgeToDense[i] = dt;

    let fl = 0;
    const gA = ((flags[df] ?? 0) & NODE_FLAG_GATED) !== 0;
    const gB = ((flags[dt] ?? 0) & NODE_FLAG_GATED) !== 0;
    if (gA !== gB) {
      fl |= 1;
    }
    if (edgeStyles !== undefined && edgeStyles !== null && edgeMotifRgb !== null) {
      const rgb = edgeStyles.colors.get(edgeStyleKey(rf, rt));
      if (rgb !== undefined) {
        fl |= 2;
        edgeMotifRgb[i * 3] = rgb[0];
        edgeMotifRgb[i * 3 + 1] = rgb[1];
        edgeMotifRgb[i * 3 + 2] = rgb[2];
      }
    }
    edgeFlags[i] = fl;
  }

  const { adjOff, adjDst } = buildCsrAdjacency(n, edgeFromDense, edgeToDense);
  const clusters: ClusterHull[] = [];
  const clusterIndexById = new Map<number, number>();
  for (let i = 0; i < topo.cluster_ids.length; i += 1) {
    const cid = topo.cluster_ids[i] ?? 0;
    const hull: ClusterHull = {
      clusterId: cid,
      cx: (topo.cluster_cx[i] ?? 0) * VISUAL_SPREAD,
      cy: (topo.cluster_cy[i] ?? 0) * VISUAL_SPREAD,
      radius: (topo.cluster_radii[i] ?? 24) * VISUAL_SPREAD * 0.25,
      isKeystone: topo.cluster_is_keystone[i] ?? false,
      groupIndex: cid % 19,
    };
    clusterIndexById.set(cid, clusters.length);
    clusters.push(hull);
  }

  return {
    mode: "main",
    id: `dao_do_${topo.baseline}`,
    nodeCount: n,
    edgeCount: e,
    rawIds,
    denseByRaw,
    posX,
    posY,
    kindCodes,
    areaCodes,
    clusterIds,
    flags,
    names: topo.node_names,
    areas: topo.node_areas,
    edgeFromDense,
    edgeToDense,
    edgeMotifRgb,
    edgeFlags,
    adjOff,
    adjDst,
    clusters,
    clusterIndexById,
    nonKeystoneClusterCount: topo.non_keystone_cluster_count,
    keystoneClusterCount: topo.keystone_cluster_count,
    bounds: computeBounds(posX, posY),
    startDenseIndex,
  };
}

/** Builds a `GraphScenePayload` for any of the 301 Dao Ways reusing the same renderer. */
export function buildWayGraphPayload(way: DaoWayGraphView): GraphScenePayload {
  const n = way.nodes.length;
  const e = way.edges.length;
  const rawIds = new Int32Array(n);
  const denseByRaw = new Map<number, number>();
  const posX = new Float32Array(n);
  const posY = new Float32Array(n);
  const kindCodes = new Uint8Array(n);
  const areaCodes = new Uint8Array(n);
  const clusterIds = new Int32Array(n);
  const flags = new Uint8Array(n);
  const names: string[] = [];
  const areas: string[] = [];
  let startDenseIndex = 0;

  for (let i = 0; i < n; i += 1) {
    const nd = way.nodes[i];
    const id = nd?.id ?? i;
    rawIds[i] = id;
    denseByRaw.set(id, i);
    posX[i] = (nd?.x ?? 0) * 1.4;
    posY[i] = (nd?.y ?? 0) * 1.4;
    const kc = nodeKindCode(nd?.kind ?? "s");
    kindCodes[i] = kc;
    areaCodes[i] = categoryAreaCode(way.category);
    clusterIds[i] = 0;
    flags[i] = nd?.effect !== null && nd?.effect !== undefined ? 4 : 0;
    names.push(nd?.label ?? `Node #${id}`);
    areas.push(way.category);
    if (id === way.start_id) {
      startDenseIndex = i;
    }
  }

  const edgeFromDense = new Int32Array(e);
  const edgeToDense = new Int32Array(e);
  const edgeFlags = new Uint8Array(e);
  const edgeMotifRgb = new Uint8Array(e * 3);
  const accentRgb = parseRuntimeRgbBytes(way.accent) ?? [201, 162, 90];

  for (let i = 0; i < e; i += 1) {
    const ed = way.edges[i];
    edgeFromDense[i] = denseByRaw.get(ed?.from ?? 0) ?? 0;
    edgeToDense[i] = denseByRaw.get(ed?.to ?? 0) ?? 0;
    edgeFlags[i] = 2;
    edgeMotifRgb[i * 3] = accentRgb[0];
    edgeMotifRgb[i * 3 + 1] = accentRgb[1];
    edgeMotifRgb[i * 3 + 2] = accentRgb[2];
  }

  const { adjOff, adjDst } = buildCsrAdjacency(n, edgeFromDense, edgeToDense);

  return {
    mode: "way",
    id: `way_${way.way_id}`,
    nodeCount: n,
    edgeCount: e,
    rawIds,
    denseByRaw,
    posX,
    posY,
    kindCodes,
    areaCodes,
    clusterIds,
    flags,
    names,
    areas,
    edgeFromDense,
    edgeToDense,
    edgeMotifRgb,
    edgeFlags,
    adjOff,
    adjDst,
    clusters: [],
    clusterIndexById: new Map(),
    nonKeystoneClusterCount: 0,
    keystoneClusterCount: 0,
    bounds: computeBounds(posX, posY),
    startDenseIndex,
  };
}

function categoryAreaCode(category: string): number {
  switch (category) {
    case "arms":
      return 3;
    case "arts":
      return 8;
    case "element":
      return 4;
    case "heaven":
      return 6;
    case "rules":
      return 7;
    case "life":
      return 5;
    default:
      return 0;
  }
}
