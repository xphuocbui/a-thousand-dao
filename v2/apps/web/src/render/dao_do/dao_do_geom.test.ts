/**
 * Unit tests for T-153 (`RC-073` / `T-D6b-27`):
 * - Indexed curved edge strips (38 shared verts / 108 indices) & 1-seg straight edge quads (4 verts / 6 indices)
 * - Indexed node quads (4 shared verts / 6 indices)
 * - CPU-precomputed `(t1, dt, ra, rb)` polar arc parameters, analytic tangent parity & tight AABB bounds
 * - Screen-AABB vertex culling placed BEFORE vertex texture fetches
 * - Glowing-only `edge_glow_mesh` dynamic updates (motif/trunk/route/open endpoints only)
 * - Measured >70% vertex & vertex-texture-fetch reduction on the real 8,066-node / 8,933-edge Đạo Đồ v5 graph
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import * as THREE from "three";
import type { ResourceScope as ResourceScopeType } from "../resource_scope.js";
import type { GraphScenePayload } from "./types.js";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.resolve(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const { ResourceScope } = await import("../resource_scope.js");
const { EDGE_SEGMENTS, STRAIGHT_EDGE_SEGMENTS, createEdgeMesh, precomputeArcParams } = await import("./edge_mesh.js");
const { createNodeMesh } = await import("./node_mesh.js");
const {
  EDGE_FLAG_CURVED,
  EDGE_FLAG_MOTIF,
  EDGE_FLAG_ROUTE,
  EDGE_FLAG_TRUNK,
  NODE_KIND_SMALL,
  VISUAL_SPREAD,
} = await import("./types.js");
const { buildMainGraphPayload, buildWayGraphPayload, parseEdgeStyles } = await import("./way_graph.js");

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const daoDoDir = __dirname;
const repoRoot = path.resolve(__dirname, "../../../../../../");

function makeDummyStateTex(scope: ResourceScopeType, w = 4, h = 4): THREE.DataTexture {
  const tex = scope.createDataTexture(new Uint8Array(w * h * 4), w, h, THREE.RGBAFormat, THREE.UnsignedByteType);
  tex.needsUpdate = true;
  return tex;
}

function makeMixedPayload(): GraphScenePayload {
  // Nodes 0..3:
  // Edge 0 (0-1): curved, plain (NOT glowing initially)
  // Edge 1 (1-2): curved, motif (glowing statically)
  // Edge 2 (2-3): straight, plain (NOT glowing initially)
  // Edge 3 (0-3): straight, trunk (glowing statically)
  // Edge 4 (0-2): marked curved, but degenerate arc (|dt| <= 0.01) -> routed to straight batch
  const n = 4;
  const e = 5;
  const posX = new Float32Array([10, 0, -10, 0]);
  const posY = new Float32Array([0, 10, 0, -10]);
  const edgeFromDense = new Int32Array([0, 1, 2, 0, 0]);
  const edgeToDense = new Int32Array([1, 2, 3, 3, 2]);
  const edgeFlags = new Uint8Array([
    EDGE_FLAG_CURVED,
    EDGE_FLAG_CURVED | EDGE_FLAG_MOTIF,
    0,
    EDGE_FLAG_TRUNK,
    EDGE_FLAG_CURVED,
  ]);
  const edgeMotifRgb = new Uint8Array(e * 3);
  edgeMotifRgb.set([200, 180, 120], 1 * 3);
  const edgeArcCenters = new Float32Array([
    0, 0,     // Edge 0: center (0,0), r=10, 0 -> pi/2
    0, 0,     // Edge 1: center (0,0), r=10, pi/2 -> pi
    0, 0,     // Edge 2: straight
    0, 0,     // Edge 3: straight
    1000, 0,  // Edge 4: degenerate tiny |dt| (< 0.01 rad)
  ]);

  const rawIds = new Int32Array([100, 101, 102, 103]);
  const denseByRaw = new Map<number, number>([
    [100, 0],
    [101, 1],
    [102, 2],
    [103, 3],
  ]);

  return {
    mode: "main",
    id: "test_mixed",
    nodeCount: n,
    edgeCount: e,
    rawIds,
    denseByRaw,
    posX,
    posY,
    kindCodes: new Uint8Array([NODE_KIND_SMALL, NODE_KIND_SMALL, NODE_KIND_SMALL, NODE_KIND_SMALL]),
    areaCodes: new Uint8Array(n),
    glyphCodes: new Uint8Array(n),
    clusterIds: new Int32Array(n),
    flags: new Uint8Array(n),
    names: ["N0", "N1", "N2", "N3"],
    areas: ["exact", "exact", "exact", "exact"],
    edgeFromDense,
    edgeToDense,
    edgeMotifRgb,
    edgeArcCenters,
    edgeFlags,
    adjOff: new Int32Array([0, 0, 0, 0, 0]),
    adjDst: new Int32Array(0),
    clusters: [],
    clusterIndexById: new Map(),
    nonKeystoneClusterCount: 0,
    keystoneClusterCount: 0,
    bounds: { minX: -10, maxX: 10, minY: -10, maxY: 10 },
    startDenseIndex: 0,
  };
}

describe("T-153 Đạo Đồ indexed geometry, precomputed arcs & glow culling", () => {
  it("indexes curved edge strips (38 verts), straight quads (4 verts), and node quads (4 verts)", () => {
    const scope = new ResourceScope();
    try {
      const payload = makeMixedPayload();
      const stateTex = makeDummyStateTex(scope);
      const em = createEdgeMesh(scope, payload, stateTex, 4, 4);

      assert.equal(EDGE_SEGMENTS, 18);
      assert.equal(STRAIGHT_EDGE_SEGMENTS, 1);
      assert.ok(em.curvedMesh !== null);
      assert.ok(em.straightMesh !== null);

      const cPos = em.curvedMesh.geometry.getAttribute("position");
      const cIdx = em.curvedMesh.geometry.getIndex();
      assert.equal(cPos.count, 38, "18-segment indexed strip must have 38 shared vertices");
      assert.ok(cIdx !== null && cIdx.count === 108, "18-segment indexed strip must have 108 indices (36 tris)");

      const sPos = em.straightMesh.geometry.getAttribute("position");
      const sIdx = em.straightMesh.geometry.getIndex();
      assert.equal(sPos.count, 4, "1-segment straight strip must have 4 shared vertices");
      assert.ok(sIdx !== null && sIdx.count === 6, "1-segment straight strip must have 6 indices (2 tris)");

      // RC-W1A-08: dead aEdgeA/aEdgeB buffers must NOT be attached to curved partitions.
      assert.equal(em.curvedMesh.geometry.getAttribute("aEdgeA"), undefined, "curved edge mesh must omit aEdgeA");
      assert.equal(em.curvedMesh.geometry.getAttribute("aEdgeB"), undefined, "curved edge mesh must omit aEdgeB");
      assert.ok(em.straightMesh.geometry.getAttribute("aEdgeA") !== undefined, "straight edge mesh must keep aEdgeA");
      assert.ok(em.straightMesh.geometry.getAttribute("aEdgeB") !== undefined, "straight edge mesh must keep aEdgeB");

      // Degenerate curved edge #4 must be routed into straight partition.
      const stats = em.getGeometryStats();
      assert.equal(stats.curvedCount, 2);
      assert.equal(stats.straightCount, 3);
      assert.equal(stats.curvedVertices, 38);
      assert.equal(stats.straightVertices, 4);

      // Shared uniform dictionary reference between curved & straight materials.
      const sMat = em.straightMesh.material as THREE.ShaderMaterial;
      assert.equal(sMat.uniforms, em.material.uniforms, "edge curved/straight materials must share uniforms ref");
      em.material.uniforms["uScale"]!.value = 22.5;
      assert.equal(sMat.uniforms["uScale"]!.value, 22.5);

      const fbTex = makeDummyStateTex(scope, 1, 1);
      const nm = createNodeMesh(scope, payload, null, fbTex);
      const nPos = nm.mesh.geometry.getAttribute("position");
      const nIdx = nm.mesh.geometry.getIndex();
      assert.equal(nPos.count, 4, "indexed node quad must have 4 vertices");
      assert.ok(nIdx !== null && nIdx.count === 6, "indexed node quad must have 6 indices (2 tris)");
    } finally {
      scope.dispose();
    }
  });

  it("handles straight-only graphs (301-Way) and empty graphs cleanly", () => {
    const scope = new ResourceScope();
    try {
      const wayPayload = buildWayGraphPayload({
        way_id: "w_straight",
        name: "Straight",
        title: "Straight",
        category: "arms",
        summary: "",
        element: null,
        accent: "c8a258",
        start_id: 1,
        open_nodes: [1],
        nodes: [
          { id: 1, x: 0, y: 0, kind: "start", label: "S", open: true, effect: null, mod_summaries: [] },
          { id: 2, x: 5, y: 0, kind: "small", label: "A", open: false, effect: null, mod_summaries: [] },
        ],
        edges: [{ from: 1, to: 2 }],
      });
      const stTex = makeDummyStateTex(scope);
      const emWay = createEdgeMesh(scope, wayPayload, stTex, 4, 4);
      assert.equal(emWay.curvedMesh, null);
      assert.ok(emWay.straightMesh !== null);
      assert.equal(emWay.mesh, emWay.straightMesh);
      assert.equal(emWay.glowMesh, emWay.glowStraightMesh);
      assert.equal(emWay.straightMesh.count, 1);

      const emptyPayload: GraphScenePayload = {
        ...wayPayload,
        edgeCount: 0,
        edgeFromDense: new Int32Array(0),
        edgeToDense: new Int32Array(0),
        edgeFlags: new Uint8Array(0),
        edgeMotifRgb: null,
        edgeArcCenters: null,
      };
      const emEmpty = createEdgeMesh(scope, emptyPayload, stTex, 4, 4);
      assert.equal(emEmpty.mesh.count, 0);
      assert.equal(emEmpty.glowMesh.count, 0);
    } finally {
      scope.dispose();
    }
  });

  it("precomputeArcParams matches reference arc positions, analytic tangents & contains full arc in AABB", () => {
    // Wraparound arc crossing +/- PI with slight spiral drift.
    const cx = 12;
    const cy = -4;
    const ra0 = 20;
    const rb0 = 20.08;
    const a0 = 2.6;
    const a1 = -2.4; // wraps across +PI -> dt = +1.2831853...
    const ax = cx + Math.cos(a0) * ra0;
    const ay = cy + Math.sin(a0) * ra0;
    const bx = cx + Math.cos(a1) * rb0;
    const by = cy + Math.sin(a1) * rb0;

    const arc = precomputeArcParams(ax, ay, bx, by, cx, cy);
    if (arc === null) assert.fail("expected non-null precomputed arc");
    assert.ok(arc.dt > 0 && arc.dt < Math.PI, `expected shortest positive wrap dt, got ${arc.dt}`);

    const evalRef = (t: number): readonly [number, number] => {
      const vax = ax - cx;
      const vay = ay - cy;
      const vbx = bx - cx;
      const vby = by - cy;
      const ra = Math.hypot(vax, vay);
      const rb = Math.hypot(vbx, vby);
      const t1 = Math.atan2(vay, vax);
      const t2 = Math.atan2(vby, vbx);
      let dt = ((t2 - t1 + Math.PI) % (2 * Math.PI));
      if (dt < 0) dt += 2 * Math.PI;
      dt -= Math.PI;
      const ang = t1 + dt * t;
      const rad = ra + (rb - ra) * t;
      return [cx + Math.cos(ang) * rad, cy + Math.sin(ang) * rad];
    };

    for (let i = 0; i <= 100; i += 1) {
      const t = i / 100;
      const ang: number = arc.t1 + arc.dt * t;
      const rad: number = arc.ra + (arc.rb - arc.ra) * t;
      const ca: number = Math.cos(ang);
      const sa: number = Math.sin(ang);
      const px: number = cx + ca * rad;
      const py: number = cy + sa * rad;
      const [rx, ry] = evalRef(t);
      assert.ok(Math.hypot(px - rx, py - ry) < 1e-6);

      assert.ok(
        px >= arc.minX - 1e-6 && px <= arc.maxX + 1e-6 &&
        py >= arc.minY - 1e-6 && py <= arc.maxY + 1e-6,
        `point (${px}, ${py}) must lie inside AABB [${arc.minX}, ${arc.minY}, ${arc.maxX}, ${arc.maxY}]`,
      );

      // Verify analytic tangent matches central finite-difference tangent.
      if (i > 0 && i < 100) {
        const dr: number = arc.rb - arc.ra;
        const ts: number = rad * arc.dt;
        const tx: number = dr * ca - ts * sa;
        const ty: number = dr * sa + ts * ca;
        const tLen: number = Math.hypot(tx, ty);
        const eps = 1e-4;
        const [x0, y0] = evalRef(t - eps);
        const [x1, y1] = evalRef(t + eps);
        const fx: number = x1 - x0;
        const fy: number = y1 - y0;
        const fLen: number = Math.hypot(fx, fy);
        const dot: number = (tx / tLen) * (fx / fLen) + (ty / tLen) * (fy / fLen);
        assert.ok(dot > 1 - 1e-6, `analytic tangent mismatch at t=${t}: dot=${dot}`);
      }
    }

    // Degenerate arcs return null.
    assert.equal(precomputeArcParams(10, 0, 10.01, 0, 0, 0), null);
    assert.equal(precomputeArcParams(0.01, 0, 0, 0.01, 0, 0), null);
  });

  it("populates edge_glow_mesh strictly with active/glowing edges and updates dynamically", () => {
    const scope = new ResourceScope();
    try {
      const payload = makeMixedPayload();
      const stateTex = makeDummyStateTex(scope);
      const em = createEdgeMesh(scope, payload, stateTex, 4, 4);

      assert.ok(em.glowCurvedMesh !== null);
      assert.ok(em.glowStraightMesh !== null);
      assert.equal(em.glowCurvedMesh.geometry.getAttribute("aEdgeA"), undefined, "curved glow mesh must omit aEdgeA");
      assert.equal(em.glowCurvedMesh.geometry.getAttribute("aEdgeB"), undefined, "curved glow mesh must omit aEdgeB");
      assert.ok(em.glowStraightMesh.geometry.getAttribute("aEdgeA") !== undefined, "straight glow mesh must keep aEdgeA");
      assert.ok(em.glowStraightMesh.geometry.getAttribute("aEdgeB") !== undefined, "straight glow mesh must keep aEdgeB");
      assert.equal(em.glowMesh.renderOrder, 1.5);
      assert.equal(em.glowMaterial.blending, THREE.AdditiveBlending);

      // Initial static state: only motif (#1 curved) and trunk (#3 straight) glow!
      assert.equal(em.glowCurvedMesh.count, 1);
      assert.equal(em.glowStraightMesh.count, 1);

      // Shared uniform dictionary reference between glow curved & straight materials.
      const gsMat = em.glowStraightMesh.material as THREE.ShaderMaterial;
      assert.equal(gsMat.uniforms, em.glowMaterial.uniforms);
      em.glowMaterial.uniforms["uMasteryMode"]!.value = 1;
      assert.equal(gsMat.uniforms["uMasteryMode"]!.value, 1);

      // Route [100, 101] adds curved edge #0; open {102} adds straight edge #2 and #4 (0-2).
      em.uploadRouteEdges(payload, [100, 101], new Set([102]));
      assert.equal(em.glowCurvedMesh.count, 2, "edge #0 (route) + #1 (motif)");
      assert.equal(em.glowStraightMesh.count, 3, "edge #2 (open 102) + #3 (trunk) + #4 (open 102)");
      assert.equal((em.edgeBytes[0 * 4 + 3]! & EDGE_FLAG_ROUTE) !== 0, true);
      assert.equal((em.edgeBytes[2 * 4 + 3]! & EDGE_FLAG_ROUTE) !== 0, false);

      // Clearing route & openIds shrinks glow back to static motif/trunk only.
      em.uploadRouteEdges(payload, [], new Set());
      assert.equal(em.glowCurvedMesh.count, 1);
      assert.equal(em.glowStraightMesh.count, 1);
      assert.equal((em.edgeBytes[0 * 4 + 3]! & EDGE_FLAG_ROUTE) !== 0, false);
    } finally {
      scope.dispose();
    }
  });

  it("removes per-vertex trig/texture fetches and places screen-AABB reject before texture fetches", () => {
    const edgeSrc = fs.readFileSync(path.join(daoDoDir, "edge_mesh.ts"), "utf8");
    const glowSrc = fs.readFileSync(path.join(daoDoDir, "edge_glow_mesh.ts"), "utf8");
    const nodeSrc = fs.readFileSync(path.join(daoDoDir, "node_mesh.ts"), "utf8");

    const edgeVert = edgeSrc.slice(edgeSrc.indexOf("const EDGE_VERT ="), edgeSrc.indexOf("const EDGE_FRAG ="));
    const glowVert = glowSrc.slice(glowSrc.indexOf("const EDGE_GLOW_VERT ="), glowSrc.indexOf("const EDGE_GLOW_FRAG ="));
    const nodeVert = nodeSrc.slice(nodeSrc.indexOf("const NODE_VERT ="), nodeSrc.indexOf("const NODE_FRAG ="));

    for (const [name, src] of [["EDGE_VERT", edgeVert], ["EDGE_GLOW_VERT", glowVert]] as const) {
      assert.equal(src.includes("atan("), false, `${name} must not call atan()`);
      assert.equal(src.includes("wrapDelta("), false, `${name} must not call wrapDelta()`);
      assert.equal(src.includes("evalEdgeWorld("), false, `${name} must not call evalEdgeWorld()`);
      assert.equal(src.includes("aEdgeArcParams"), true, `${name} must consume precomputed aEdgeArcParams`);
      const cullIdx = src.indexOf("bbMaxPx.x < -maxPadPx");
      const texIdx = src.indexOf("texture2D(uEdgeTex");
      assert.ok(cullIdx > 0 && texIdx > cullIdx, `${name} must reject screen-AABB before texture2D(uEdgeTex`);
      const straightBlockStart = src.indexOf("#ifdef EDGE_STRAIGHT");
      const straightBlockEnd = src.indexOf("#else", straightBlockStart);
      const declA = src.indexOf("attribute vec2 aEdgeA;");
      const declB = src.indexOf("attribute vec2 aEdgeB;");
      assert.ok(declA > straightBlockStart && declA < straightBlockEnd, `${name} must guard aEdgeA under #ifdef EDGE_STRAIGHT`);
      assert.ok(declB > straightBlockStart && declB < straightBlockEnd, `${name} must guard aEdgeB under #ifdef EDGE_STRAIGHT`);
    }

    const nodeCullIdx = nodeVert.indexOf("centerPx.x + maxQuadPad < 0.0");
    const nodeTexIdx = nodeVert.indexOf("texture2D(uStateTex");
    assert.ok(nodeCullIdx > 0 && nodeTexIdx > nodeCullIdx, "NODE_VERT must reject screen-AABB before texture2D(uStateTex");
  });

  it("cuts total vertex invocations and vertex texture fetches by >70% on the real 8,066-node / 8,933-edge Đạo Đồ v5 graph", () => {
    const mapPath = path.join(repoRoot, "assets/data/dao_do_map.json");
    const stylePath = path.join(repoRoot, "assets/data/dao_do_edge_styles.json");
    const mapJson = JSON.parse(fs.readFileSync(mapPath, "utf8")) as {
      nodes: Array<{ id: number; x: number; y: number; kind?: string; area?: string; cluster?: number; name?: string }>;
      edges: Array<[number, number]>;
    };
    const styleJson = JSON.parse(fs.readFileSync(stylePath, "utf8"));
    const styles = parseEdgeStyles(styleJson);

    const topo = {
      baseline: "v5",
      map_sha256: "",
      node_count: mapJson.nodes.length,
      edge_count: mapJson.edges.length,
      node_ids: mapJson.nodes.map((nd) => nd.id),
      node_x: mapJson.nodes.map((nd) => nd.x),
      node_y: mapJson.nodes.map((nd) => nd.y),
      node_kinds: mapJson.nodes.map((nd) => nd.kind ?? "small"),
      node_areas: mapJson.nodes.map((nd) => nd.area ?? "exact"),
      node_clusters: mapJson.nodes.map((nd) => nd.cluster ?? 0),
      node_flags: mapJson.nodes.map(() => 0),
      node_names: mapJson.nodes.map((nd) => nd.name ?? ""),
      edge_from: mapJson.edges.map((ed) => ed[0]),
      edge_to: mapJson.edges.map((ed) => ed[1]),
      cluster_ids: [] as number[],
      cluster_cx: [] as number[],
      cluster_cy: [] as number[],
      cluster_radii: [] as number[],
      cluster_is_keystone: [] as boolean[],
      non_keystone_cluster_count: 0,
      keystone_cluster_count: 0,
    };

    const payload = buildMainGraphPayload(topo, styles);
    assert.equal(VISUAL_SPREAD, 1.3);

    const scope = new ResourceScope();
    try {
      const stateTex = makeDummyStateTex(scope, 128, 128);
      const em = createEdgeMesh(scope, payload, stateTex, 128, 128);
      const fbTex = makeDummyStateTex(scope, 1, 1);
      const nm = createNodeMesh(scope, payload, null, fbTex);
      const stats = em.getGeometryStats();

      assert.equal(stats.curvedCount + stats.straightCount, payload.edgeCount);
      assert.ok(stats.curvedCount > 0 && stats.straightCount > 0);
      assert.ok(stats.glowCurvedCount + stats.glowStraightCount < payload.edgeCount * 0.25);

      const nodeVertsBefore = payload.nodeCount * 6;
      const edgeVertsBefore = payload.edgeCount * EDGE_SEGMENTS * 6;
      const glowVertsBefore = payload.edgeCount * EDGE_SEGMENTS * 6;
      const totalVertsBefore = edgeVertsBefore + glowVertsBefore + nodeVertsBefore;
      const totalFetchesBefore = (edgeVertsBefore + glowVertsBefore) * 3 + nodeVertsBefore * 1;

      const nodeVertsAfter = payload.nodeCount * nm.mesh.geometry.getAttribute("position").count;
      const edgeVertsAfter = stats.curvedCount * stats.curvedVertices + stats.straightCount * stats.straightVertices;
      const glowVertsAfter = stats.glowCurvedCount * stats.curvedVertices + stats.glowStraightCount * stats.straightVertices;
      const totalVertsAfter = edgeVertsAfter + glowVertsAfter + nodeVertsAfter;
      const totalFetchesAfter = (edgeVertsAfter + glowVertsAfter) * 3 + nodeVertsAfter * 1;

      const vertReduction = 1 - totalVertsAfter / totalVertsBefore;
      const fetchReduction = 1 - totalFetchesAfter / totalFetchesBefore;

      console.log(
        `[T-153] Đạo Đồ v5 (${payload.nodeCount} nodes, ${payload.edgeCount} edges = ${stats.curvedCount} curved + ${stats.straightCount} straight, static glow = ${stats.glowCurvedCount} curved + ${stats.glowStraightCount} straight):`,
      );
      console.log(
        `[T-153] Verts: ${totalVertsBefore.toLocaleString()} -> ${totalVertsAfter.toLocaleString()} (${(vertReduction * 100).toFixed(2)}% cut)`,
      );
      console.log(
        `[T-153] Vertex tex fetches: ${totalFetchesBefore.toLocaleString()} -> ${totalFetchesAfter.toLocaleString()} (${(fetchReduction * 100).toFixed(2)}% cut)`,
      );

      assert.ok(vertReduction > 0.70, `expected >70% vertex cut, got ${(vertReduction * 100).toFixed(2)}%`);
      assert.ok(fetchReduction > 0.70, `expected >70% fetch cut, got ${(fetchReduction * 100).toFixed(2)}%`);
    } finally {
      scope.dispose();
    }
  });
});
