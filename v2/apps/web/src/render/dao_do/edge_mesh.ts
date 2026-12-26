/**
 * Single instanced curved-arc ribbon mesh rendering all 8,933 Dao Do v5 edges (or 301-Way edges).
 *
 * Uses a 10-segment strip per instance (`EDGE_SEGMENTS = 10`) so all 5,274 circular arc constellation paths sweep smoothly
 * in 1 single draw call, rendered as luminous white/ivory/gold silk-thread paths over midnight ink.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import {
  EDGE_FLAG_CURVED,
  EDGE_FLAG_MOTIF,
  EDGE_FLAG_ROUTE,
  EDGE_FLAG_TRUNK,
  chooseTextureDims,
  type GraphScenePayload,
} from "./types.js";

const EDGE_SEGMENTS = 10;

const EDGE_VERT = /* glsl */ `
attribute vec2 aEdgeA;
attribute vec2 aEdgeB;
attribute vec2 aEdgeArc;
attribute vec2 aEdgeIdx;
attribute float aEdgeSerial;

uniform vec2 uCenter;
uniform float uScale;
uniform vec2 uViewSize;
uniform sampler2D uStateTex;
uniform vec2 uStateTexSize;
uniform sampler2D uEdgeTex;
uniform vec2 uEdgeTexSize;
uniform float uGateOpen;

varying float vSide;
varying vec3 vColor;
varying float vAlpha;
varying float vCoreSharp;

const float PI_VAL = 3.14159265;
const float TAU_VAL = 6.28318530;

vec4 fetchNodeState(float idx) {
  float i = floor(idx + 0.5);
  float tx = mod(i, uStateTexSize.x);
  float ty = floor(i / uStateTexSize.x);
  return texture2D(uStateTex, (vec2(tx, ty) + 0.5) / uStateTexSize);
}

float wrapDelta(float d) {
  float w = mod(d + PI_VAL, TAU_VAL);
  if (w < 0.0) w += TAU_VAL;
  return w - PI_VAL;
}

vec2 evalEdgeWorld(float t, float isCurved) {
  if (isCurved < 0.5) {
    return mix(aEdgeA, aEdgeB, t);
  }
  vec2 va = aEdgeA - aEdgeArc;
  vec2 vb = aEdgeB - aEdgeArc;
  float ra = length(va);
  float rb = length(vb);
  float t1 = atan(va.y, va.x);
  float t2 = atan(vb.y, vb.x);
  float dt = wrapDelta(t2 - t1);
  if (abs(dt) <= 0.01 || ra < 0.05) {
    return mix(aEdgeA, aEdgeB, t);
  }
  float ang = t1 + dt * t;
  float rad = mix(ra, rb, t);
  return aEdgeArc + vec2(cos(ang), sin(ang)) * rad;
}

void main() {
  float es = floor(aEdgeSerial + 0.5);
  float ex = mod(es, uEdgeTexSize.x);
  float ey = floor(es / uEdgeTexSize.x);
  vec4 eInfo = texture2D(uEdgeTex, (vec2(ex, ey) + 0.5) / uEdgeTexSize);
  float eFlags = floor(eInfo.a * 255.0 + 0.5);
  float isGateCross = step(0.5, mod(eFlags, 2.0));
  float hasMotif = step(0.5, mod(floor(eFlags / 2.0), 2.0));
  float isRouteEdge = step(0.5, mod(floor(eFlags / 4.0), 2.0));
  float isCurved = step(0.5, mod(floor(eFlags / 8.0), 2.0));
  float isTrunk = step(0.5, mod(floor(eFlags / 16.0), 2.0));

  vec4 stA = fetchNodeState(aEdgeIdx.x);
  vec4 stB = fetchNodeState(aEdgeIdx.y);
  float cA = floor(stA.r * 255.0 + 0.5);
  float cB = floor(stB.r * 255.0 + 0.5);
  float hA = floor(stA.g * 255.0 + 0.5);
  float hB = floor(stB.g * 255.0 + 0.5);
  float dimA = step(0.5, mod(floor(hA / 2.0), 2.0));
  float dimB = step(0.5, mod(floor(hB / 2.0), 2.0));

  float zoomBoost = clamp(smoothstep(6.0, 34.0, uScale), 0.0, 1.0);

  // Secondary constellation filaments (subtle antique bronze-slate so luminous trunks pop!).
  vec3 col = mix(vec3(0.46, 0.38, 0.29), eInfo.rgb, hasMotif * 0.78);
  float alpha = mix(mix(0.36, 0.56, zoomBoost), 0.82, hasMotif);
  float halfWidthPx = mix(mix(0.75, 1.05, zoomBoost), mix(0.95, 1.45, zoomBoost), hasMotif);
  float coreSharp = 0.32;

  if (isTrunk > 0.5) {
    // Crisp luminous white/ivory constellation silk threads matching 03_dao_do.png!
    vec3 ivory = vec3(0.95, 0.96, 1.0);
    col = mix(ivory, eInfo.rgb * 0.30 + ivory * 0.70, hasMotif);
    alpha = mix(0.66, 0.97, zoomBoost);
    halfWidthPx = mix(1.15, 2.25, zoomBoost);
    coreSharp = 0.46;
  }

  if (isGateCross > 0.5) {
    col = mix(vec3(0.82, 0.82, 0.80), vec3(0.42, 0.88, 0.76), clamp(uGateOpen, 0.0, 1.0));
    alpha = mix(0.46, 0.74, clamp(uGateOpen, 0.0, 1.0));
    halfWidthPx = mix(1.0, 1.8, zoomBoost);
  }
  if (cA >= 2.5 && cB >= 2.5) {
    // Active open-to-open molten gold-ivory ribbon.
    col = vec3(1.0, 0.86, 0.46);
    alpha = 0.99;
    halfWidthPx = mix(1.65, 2.95, zoomBoost);
    coreSharp = 0.50;
  } else if ((cA >= 1.5 && cB >= 1.5) || isRouteEdge > 0.5) {
    // Planned or shortest-path preview ribbon.
    col = vec3(0.55, 0.88, 1.0);
    alpha = 0.98;
    halfWidthPx = mix(1.75, 2.85, zoomBoost);
    coreSharp = 0.48;
  } else if ((cA >= 2.5 && cB >= 0.5) || (cB >= 2.5 && cA >= 0.5)) {
    // Frontier reachable silk path radiating directly from Start / Open node!
    col = vec3(0.98, 0.95, 0.88);
    alpha = 0.94;
    halfWidthPx = mix(1.30, 2.35, zoomBoost);
    coreSharp = 0.46;
  } else if (dimA > 0.5 && dimB > 0.5) {
    alpha *= 0.16;
  }

  float t = position.x;
  float side = position.y;
  float eps = 0.025;
  vec2 wPos = evalEdgeWorld(t, isCurved);
  vec2 wPrev = evalEdgeWorld(max(0.0, t - eps), isCurved);
  vec2 wNext = evalEdgeWorld(min(1.0, t + eps), isCurved);

  vec2 ptPx = (wPos - uCenter) * uScale + uViewSize * 0.5;
  vec2 seg = ((wNext - wPrev) * uScale);
  float len = max(length(seg), 0.0001);
  vec2 dir = seg / len;
  vec2 nrm = vec2(-dir.y, dir.x);

  vec2 outPx = ptPx + nrm * (side * halfWidthPx * 1.95);
  vec2 ndc = (outPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vSide = side;
  vColor = col;
  vAlpha = alpha;
  vCoreSharp = coreSharp;
  float z = (cA >= 2.5 && cB >= 2.5) || isRouteEdge > 0.5 ? 0.52 : (isTrunk > 0.5 ? 0.58 : 0.66);
  gl_Position = vec4(ndc, z, 1.0);
}
`;

const EDGE_FRAG = /* glsl */ `
precision highp float;

varying float vSide;
varying vec3 vColor;
varying float vAlpha;
varying float vCoreSharp;

void main() {
  float d = abs(vSide);
  // Two-tier Gaussian silk-thread profile: razor-crisp bright inner core + soft luminous outer glow.
  float core = 1.0 - smoothstep(vCoreSharp * 0.65, vCoreSharp * 1.15, d);
  float glow = exp(-d * d * 5.2) * 0.36;
  float a = vAlpha * clamp(core + glow, 0.0, 1.0);
  if (a < 0.014) discard;
  vec3 outCol = mix(vColor, vec3(1.0, 0.99, 0.97), core * 0.30);
  gl_FragColor = vec4(outCol, a);
}
`;

export interface EdgeMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly edgeTex: THREE.DataTexture;
  readonly edgeBytes: Uint8Array;
  uploadRouteEdges(payload: GraphScenePayload, routeRawIds: readonly number[], openIds: ReadonlySet<number>): void;
}

/** Direction-free key of the edge between two raw node ids. */
function stepKey(a: number, b: number): string {
  return a < b ? `${a}|${b}` : `${b}|${a}`;
}

/** Builds a subdivided strip geometry (`EDGE_SEGMENTS` quads) along `t in [0, 1]`. */
function buildStripGeometry(scope: ResourceScope, segments: number): THREE.BufferGeometry {
  const geom = scope.createBufferGeometry();
  const verts = new Float32Array(segments * 6 * 3);
  let p = 0;
  for (let s = 0; s < segments; s += 1) {
    const t0 = s / segments;
    const t1 = (s + 1) / segments;
    verts[p++] = t0; verts[p++] = -1; verts[p++] = 0;
    verts[p++] = t1; verts[p++] = -1; verts[p++] = 0;
    verts[p++] = t1; verts[p++] =  1; verts[p++] = 0;
    verts[p++] = t0; verts[p++] = -1; verts[p++] = 0;
    verts[p++] = t1; verts[p++] =  1; verts[p++] = 0;
    verts[p++] = t0; verts[p++] =  1; verts[p++] = 0;
  }
  geom.setAttribute("position", new THREE.BufferAttribute(verts, 3));
  return geom;
}

/** Creates the single instanced ribbon mesh covering all edges in `payload`. */
export function createEdgeMesh(
  scope: ResourceScope,
  payload: GraphScenePayload,
  stateTex: THREE.DataTexture,
  stateTexWidth: number,
  stateTexHeight: number,
): EdgeMeshHandle {
  const eCount = Math.max(payload.edgeCount, 1);
  const { width, height } = chooseTextureDims(eCount, 64);
  const edgeBytes = new Uint8Array(width * height * 4);
  const edgeTex = scope.createDataTexture(
    edgeBytes,
    width,
    height,
    THREE.RGBAFormat,
    THREE.UnsignedByteType,
  );
  edgeTex.magFilter = THREE.NearestFilter;
  edgeTex.minFilter = THREE.NearestFilter;
  edgeTex.flipY = false;

  const baseFlags = new Uint8Array(payload.edgeCount);
  for (let i = 0; i < payload.edgeCount; i += 1) {
    const fl = payload.edgeFlags[i] ?? 0;
    baseFlags[i] = fl;
    const o = i * 4;
    if (payload.edgeMotifRgb !== null && (fl & EDGE_FLAG_MOTIF) !== 0) {
      edgeBytes[o] = payload.edgeMotifRgb[i * 3] ?? 180;
      edgeBytes[o + 1] = payload.edgeMotifRgb[i * 3 + 1] ?? 170;
      edgeBytes[o + 2] = payload.edgeMotifRgb[i * 3 + 2] ?? 150;
    } else if ((fl & EDGE_FLAG_TRUNK) !== 0) {
      edgeBytes[o] = 242;
      edgeBytes[o + 1] = 244;
      edgeBytes[o + 2] = 250;
    } else {
      edgeBytes[o] = 128;
      edgeBytes[o + 1] = 108;
      edgeBytes[o + 2] = 84;
    }
    edgeBytes[o + 3] = fl;
  }
  edgeTex.needsUpdate = true;

  const geom = buildStripGeometry(scope, EDGE_SEGMENTS);
  const aBuf = new Float32Array(eCount * 2);
  const bBuf = new Float32Array(eCount * 2);
  const arcBuf = new Float32Array(eCount * 2);
  const idxBuf = new Float32Array(eCount * 2);
  const serialBuf = new Float32Array(eCount);

  for (let i = 0; i < payload.edgeCount; i += 1) {
    const da = payload.edgeFromDense[i] ?? 0;
    const db = payload.edgeToDense[i] ?? 0;
    aBuf[i * 2] = payload.posX[da] ?? 0;
    aBuf[i * 2 + 1] = payload.posY[da] ?? 0;
    bBuf[i * 2] = payload.posX[db] ?? 0;
    bBuf[i * 2 + 1] = payload.posY[db] ?? 0;
    if (payload.edgeArcCenters !== null && ((payload.edgeFlags[i] ?? 0) & EDGE_FLAG_CURVED) !== 0) {
      arcBuf[i * 2] = payload.edgeArcCenters[i * 2] ?? 0;
      arcBuf[i * 2 + 1] = payload.edgeArcCenters[i * 2 + 1] ?? 0;
    }
    idxBuf[i * 2] = da;
    idxBuf[i * 2 + 1] = db;
    serialBuf[i] = i;
  }

  geom.setAttribute("aEdgeA", new THREE.InstancedBufferAttribute(aBuf, 2));
  geom.setAttribute("aEdgeB", new THREE.InstancedBufferAttribute(bBuf, 2));
  geom.setAttribute("aEdgeArc", new THREE.InstancedBufferAttribute(arcBuf, 2));
  geom.setAttribute("aEdgeIdx", new THREE.InstancedBufferAttribute(idxBuf, 2));
  geom.setAttribute("aEdgeSerial", new THREE.InstancedBufferAttribute(serialBuf, 1));

  const material = scope.createShaderMaterial({
    vertexShader: EDGE_VERT,
    fragmentShader: EDGE_FRAG,
    side: THREE.DoubleSide,
    transparent: true,
    depthTest: false,
    depthWrite: false,
    uniforms: {
      uCenter: { value: new THREE.Vector2(0, 0) },
      uScale: { value: 36.0 },
      uViewSize: { value: new THREE.Vector2(1280, 720) },
      uStateTex: { value: stateTex },
      uStateTexSize: { value: new THREE.Vector2(stateTexWidth, stateTexHeight) },
      uEdgeTex: { value: edgeTex },
      uEdgeTexSize: { value: new THREE.Vector2(width, height) },
      uGateOpen: { value: 0 },
    },
  });

  const mesh = scope.own(new THREE.InstancedMesh(geom, material, payload.edgeCount));
  mesh.frustumCulled = false;
  mesh.renderOrder = 2;

  const uploadRouteEdges = (
    graph: GraphScenePayload,
    routeRawIds: readonly number[],
    openIds: ReadonlySet<number>,
  ): void => {
    // Only the steps actually walked: consecutive route nodes, never a chord between two of them.
    const steps = new Set<string>();
    for (let i = 1; i < routeRawIds.length; i += 1) steps.add(stepKey(routeRawIds[i - 1] ?? -1, routeRawIds[i] ?? -1));
    const first = routeRawIds[0];
    let rootEdgePending = first !== undefined && !openIds.has(first);
    for (let i = 0; i < graph.edgeCount; i += 1) {
      const da = graph.edgeFromDense[i] ?? -1;
      const db = graph.edgeToDense[i] ?? -1;
      const ra = graph.rawIds[da] ?? -1;
      const rb = graph.rawIds[db] ?? -1;
      // The route starts one step out from an open node; light that single joining edge as well.
      const isRootEdge = rootEdgePending && ((ra === first && openIds.has(rb)) || (rb === first && openIds.has(ra)));
      if (isRootEdge) rootEdgePending = false;
      const onRoute = isRootEdge || steps.has(stepKey(ra, rb));
      const fl = baseFlags[i] ?? 0;
      edgeBytes[i * 4 + 3] = onRoute ? fl | EDGE_FLAG_ROUTE : fl;
    }
    edgeTex.needsUpdate = true;
  };

  return { mesh, material, edgeTex, edgeBytes, uploadRouteEdges };
}
