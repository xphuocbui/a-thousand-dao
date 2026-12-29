/**
 * Converters adapting live `DaoDoTopologyView` (8,066 nodes / 8,933 edges) and
 * `DaoWayGraphView` (any of the 301 Dao Ways) onto the shared instanced `GraphScenePayload`.
 */

import type { DaoDoTopologyView, DaoWayGraphView } from "@ttd/bridge-types";
import { NEUTRAL_GROUP_INDEX, classifyClusterNodes, type ClusterModInput } from "./cluster_domains.js";
import { buildCsrAdjacency } from "./grid_picker.js";
import {
  EDGE_FLAG_CURVED,
  EDGE_FLAG_GATE,
  EDGE_FLAG_MOTIF,
  EDGE_FLAG_TRUNK,
  NODE_FLAG_GATED,
  NODE_KIND_NOTABLE,
  NODE_KIND_START,
  VISUAL_SPREAD,
  areaCodeForSlug,
  glyphCodeForNode,
  nodeKindCode,
  parseRuntimeRgbBytes,
  type ClusterHull,
  type GraphScenePayload,
  type WorldBounds,
} from "./types.js";

/** Parsed edge motif colors and circular arc centers from `assets/data/dao_do_edge_styles.json`. */
export interface EdgeStyleMap {
  readonly colors: Map<string, readonly [number, number, number]>;
  readonly arcs: Map<string, readonly [number, number]>;
}

function edgeStyleKey(a: number, b: number): string {
  return a <= b ? `${a}:${b}` : `${b}:${a}`;
}

/** Parses `dao_do_edge_styles.json` colors & circular arcs without `#hex` literals in TS source. */
export function parseEdgeStyles(raw: unknown): EdgeStyleMap {
  const colors = new Map<string, readonly [number, number, number]>();
  const arcs = new Map<string, readonly [number, number]>();
  if (typeof raw !== "object" || raw === null) {
    return { colors, arcs };
  }
  const obj = raw as { readonly colors?: unknown; readonly arcs?: unknown };
  if (typeof obj.colors === "object" && obj.colors !== null) {
    for (const [k, v] of Object.entries(obj.colors)) {
      if (typeof v !== "string") continue;
      const rgb = parseRuntimeRgbBytes(v);
      if (rgb !== null) {
        colors.set(k, rgb);
      }
    }
  }
  if (typeof obj.arcs === "object" && obj.arcs !== null) {
    for (const [k, v] of Object.entries(obj.arcs)) {
      if (!Array.isArray(v) || v.length < 2) continue;
      const cx = v[0];
      const cy = v[1];
      if (typeof cx === "number" && typeof cy === "number" && Number.isFinite(cx) && Number.isFinite(cy)) {
        arcs.set(k, [cx * VISUAL_SPREAD, cy * VISUAL_SPREAD]);
      }
    }
  }
  return { colors, arcs };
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

/** Optional per-node primary stat hint map to pick accurate SDF glyph emblems. */
export type NodeStatHintMap = ReadonlyMap<number, string>;

/** Every authored mod per raw node id (`DaoUiCatalogs.nodeMetaById`), used to derive each cluster's mastery domain. */
export type NodeModsMap = ReadonlyMap<number, { readonly mods?: readonly ClusterModInput[] }>;

/** Padding `sim-session` adds to every exported cluster radius (raw map units), far wider than most clusters. */
const EXPORTED_CLUSTER_RADIUS_PAD = 24;

/** Builds a `GraphScenePayload` for all 8,066 Dao Do v5 nodes, 8,933 edges, and cluster hulls. */
export function buildMainGraphPayload(
  topo: DaoDoTopologyView,
  edgeStyles?: EdgeStyleMap | null,
  statHints?: NodeStatHintMap | null,
  nodeMods?: NodeModsMap | null,
): GraphScenePayload {
  const n = topo.node_count;
  const e = topo.edge_count;

  const rawIds = new Int32Array(n);
  const denseByRaw = new Map<number, number>();
  const posX = new Float32Array(n);
  const posY = new Float32Array(n);
  const kindCodes = new Uint8Array(n);
  const areaCodes = new Uint8Array(n);
  const glyphCodes = new Uint8Array(n);
  const clusterIds = new Int32Array(n);
  const flags = new Uint8Array(n);
  const primaryStats: string[] = new Array<string>(n).fill("");
  let startDenseIndex = 0;

  for (let i = 0; i < n; i += 1) {
    const id = topo.node_ids[i] ?? i;
    rawIds[i] = id;
    denseByRaw.set(id, i);
    posX[i] = (topo.node_x[i] ?? 0) * VISUAL_SPREAD;
    posY[i] = (topo.node_y[i] ?? 0) * VISUAL_SPREAD;
    const kc = nodeKindCode(topo.node_kinds[i] ?? "small");
    const area = topo.node_areas[i] ?? "exact";
    const statHint = statHints?.get(id) ?? "";
    primaryStats[i] = statHint;
    kindCodes[i] = kc;
    areaCodes[i] = areaCodeForSlug(area);
    glyphCodes[i] = glyphCodeForNode(area, kc, statHint || undefined);
    clusterIds[i] = topo.node_clusters[i] ?? 0;
    flags[i] = topo.node_flags[i] ?? 0;
    if (kc === NODE_KIND_START && startDenseIndex === 0) {
      startDenseIndex = i;
    }
  }

  const edgeFromDense = new Int32Array(e);
  const edgeToDense = new Int32Array(e);
  const edgeFlags = new Uint8Array(e);
  const edgeMotifRgb = edgeStyles !== undefined && edgeStyles !== null ? new Uint8Array(e * 3) : null;
  const edgeArcCenters = edgeStyles !== undefined && edgeStyles !== null ? new Float32Array(e * 2) : null;

  let validCount = 0;
  for (let i = 0; i < e; i += 1) {
    const rf = topo.edge_from[i];
    const rt = topo.edge_to[i];
    if (rf === undefined || rt === undefined) continue;
    const df = denseByRaw.get(rf);
    const dt = denseByRaw.get(rt);
    if (df === undefined || dt === undefined) continue;
    const outIdx = validCount;
    validCount += 1;
    edgeFromDense[outIdx] = df;
    edgeToDense[outIdx] = dt;

    let fl = 0;
    const gA = ((flags[df] ?? 0) & NODE_FLAG_GATED) !== 0;
    const gB = ((flags[dt] ?? 0) & NODE_FLAG_GATED) !== 0;
    if (gA !== gB) {
      fl |= EDGE_FLAG_GATE;
    }

    const sk = edgeStyleKey(rf, rt);
    if (edgeStyles !== undefined && edgeStyles !== null && edgeMotifRgb !== null) {
      const rgb = edgeStyles.colors.get(sk);
      if (rgb !== undefined) {
        fl |= EDGE_FLAG_MOTIF;
        edgeMotifRgb[outIdx * 3] = rgb[0];
        edgeMotifRgb[outIdx * 3 + 1] = rgb[1];
        edgeMotifRgb[outIdx * 3 + 2] = rgb[2];
        const lum = 0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2];
        if (lum >= 195) {
          fl |= EDGE_FLAG_TRUNK;
        }
      }
    }

    if (edgeStyles !== undefined && edgeStyles !== null && edgeArcCenters !== null) {
      const arc = edgeStyles.arcs.get(sk);
      if (arc !== undefined) {
        const ax = posX[df] ?? 0;
        const ay = posY[df] ?? 0;
        const bx = posX[dt] ?? 0;
        const by = posY[dt] ?? 0;
        const ra = Math.hypot(ax - arc[0], ay - arc[1]);
        const rb = Math.hypot(bx - arc[0], by - arc[1]);
        if (ra >= 0.25 * VISUAL_SPREAD && ra <= 500 * VISUAL_SPREAD && Math.abs(ra - rb) < 0.14) {
          fl |= EDGE_FLAG_CURVED;
          edgeArcCenters[outIdx * 2] = arc[0];
          edgeArcCenters[outIdx * 2 + 1] = arc[1];
        }
      }
    }
    edgeFlags[outIdx] = fl;
  }

  const finalFrom = validCount === e ? edgeFromDense : edgeFromDense.slice(0, validCount);
  const finalTo = validCount === e ? edgeToDense : edgeToDense.slice(0, validCount);
  const finalFlags = validCount === e ? edgeFlags : edgeFlags.slice(0, validCount);
  const finalMotifRgb =
    edgeMotifRgb === null ? null : validCount === e ? edgeMotifRgb : edgeMotifRgb.slice(0, validCount * 3);
  const finalArcCenters =
    edgeArcCenters === null ? null : validCount === e ? edgeArcCenters : edgeArcCenters.slice(0, validCount * 2);

  const { adjOff, adjDst } = buildCsrAdjacency(n, finalFrom, finalTo);
  const clusters: ClusterHull[] = [];
  const clusterIndexById = new Map<number, number>();
  const membersByCluster = new Map<number, number[]>();
  for (let i = 0; i < n; i += 1) {
    const cid = clusterIds[i] ?? 0;
    if (cid <= 0) continue;
    const members = membersByCluster.get(cid);
    if (members !== undefined) members.push(i); else membersByCluster.set(cid, [i]);
  }
  for (let i = 0; i < topo.cluster_ids.length; i += 1) {
    const cid = topo.cluster_ids[i] ?? 0;
    const cx = (topo.cluster_cx[i] ?? 0) * VISUAL_SPREAD, cy = (topo.cluster_cy[i] ?? 0) * VISUAL_SPREAD;
    const members = membersByCluster.get(cid) ?? [];
    let radius = members.length > 0 ? 0 : Math.max((topo.cluster_radii[i] ?? 0) - EXPORTED_CLUSTER_RADIUS_PAD, 0) * VISUAL_SPREAD;
    for (const m of members) radius = Math.max(radius, Math.hypot((posX[m] ?? 0) - cx, (posY[m] ?? 0) - cy));
    const isKeystone = topo.cluster_is_keystone[i] ?? false;
    // Like Rust `MasteryIndex::build`: only clusters with a notable have a mastery domain.
    const hasDomain = !isKeystone && members.some((m) => kindCodes[m] === NODE_KIND_NOTABLE);
    const hull: ClusterHull = {
      clusterId: cid,
      cx,
      cy,
      radius,
      isKeystone,
      groupIndex: !hasDomain ? NEUTRAL_GROUP_INDEX : classifyClusterNodes(members.map((m) => {
        const rawId = rawIds[m] ?? m, stat = primaryStats[m] ?? "";
        return { rawId, area: topo.node_areas[m] ?? "exact", mods: nodeMods?.get(rawId)?.mods ?? (stat === "" ? [] : [{ stat }]) };
      })),
    };
    clusterIndexById.set(cid, clusters.length);
    clusters.push(hull);
  }

  return {
    mode: "main",
    id: `dao_do_${topo.baseline}`,
    nodeCount: n,
    edgeCount: validCount,
    rawIds,
    denseByRaw,
    posX,
    posY,
    kindCodes,
    areaCodes,
    glyphCodes,
    clusterIds,
    flags,
    names: topo.node_names,
    areas: topo.node_areas,
    edgeFromDense: finalFrom,
    edgeToDense: finalTo,
    edgeMotifRgb: finalMotifRgb,
    edgeArcCenters: finalArcCenters,
    edgeFlags: finalFlags,
    adjOff,
    adjDst,
    clusters,
    clusterIndexById,
    nonKeystoneClusterCount: topo.non_keystone_cluster_count,
    keystoneClusterCount: topo.keystone_cluster_count,
    primaryStats,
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
  const glyphCodes = new Uint8Array(n);
  const clusterIds = new Int32Array(n);
  const flags = new Uint8Array(n);
  const names: string[] = [];
  const areas: string[] = [];
  const primaryStats: string[] = new Array<string>(n).fill("");
  let startDenseIndex = 0;

  for (let i = 0; i < n; i += 1) {
    const nd = way.nodes[i];
    const id = nd?.id ?? i;
    rawIds[i] = id;
    denseByRaw.set(id, i);
    posX[i] = (nd?.x ?? 0) * 1.4;
    posY[i] = (nd?.y ?? 0) * 1.4;
    const kc = nodeKindCode(nd?.kind ?? "s");
    const firstMod = nd?.mod_summaries?.[0] ?? "";
    const statMatch = /^([a-z0-9_]+)\s*[:+-]/i.exec(firstMod);
    primaryStats[i] = statMatch?.[1] ?? "";
    kindCodes[i] = kc;
    areaCodes[i] = categoryAreaCode(way.category);
    glyphCodes[i] = glyphCodeForNode(way.category, kc, firstMod || undefined);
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

  let validCount = 0;
  for (let i = 0; i < e; i += 1) {
    const ed = way.edges[i];
    if (ed === undefined) continue;
    const df = denseByRaw.get(ed.from);
    const dt = denseByRaw.get(ed.to);
    if (df === undefined || dt === undefined) continue;
    const outIdx = validCount;
    validCount += 1;
    edgeFromDense[outIdx] = df;
    edgeToDense[outIdx] = dt;
    edgeFlags[outIdx] = EDGE_FLAG_MOTIF;
    edgeMotifRgb[outIdx * 3] = accentRgb[0];
    edgeMotifRgb[outIdx * 3 + 1] = accentRgb[1];
    edgeMotifRgb[outIdx * 3 + 2] = accentRgb[2];
  }

  const finalFrom = validCount === e ? edgeFromDense : edgeFromDense.slice(0, validCount);
  const finalTo = validCount === e ? edgeToDense : edgeToDense.slice(0, validCount);
  const finalFlags = validCount === e ? edgeFlags : edgeFlags.slice(0, validCount);
  const finalMotifRgb = validCount === e ? edgeMotifRgb : edgeMotifRgb.slice(0, validCount * 3);

  const { adjOff, adjDst } = buildCsrAdjacency(n, finalFrom, finalTo);

  return {
    mode: "way",
    id: `way_${way.way_id}`,
    nodeCount: n,
    edgeCount: validCount,
    rawIds,
    denseByRaw,
    posX,
    posY,
    kindCodes,
    areaCodes,
    glyphCodes,
    clusterIds,
    flags,
    names,
    areas,
    edgeFromDense: finalFrom,
    edgeToDense: finalTo,
    edgeMotifRgb: finalMotifRgb,
    edgeArcCenters: null,
    edgeFlags: finalFlags,
    adjOff,
    adjDst,
    clusters: [],
    clusterIndexById: new Map(),
    nonKeystoneClusterCount: 0,
    keystoneClusterCount: 0,
    primaryStats,
    wayMeta: {
      wayId: way.way_id,
      category: way.category,
      element: way.element ?? null,
      accentSrgb: [accentRgb[0] / 255, accentRgb[1] / 255, accentRgb[2] / 255],
    },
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
