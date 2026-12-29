/**
 * Indexed curved/straight instanced ribbon meshes rendering all 8,933 Dao Do v5 edges (or 301-Way edges).
 *
 * Upgraded from a 10-segment strip to an indexed 18-segment strip per curved instance (`EDGE_SEGMENTS = 18`,
 * 38 shared vertices) and a 1-segment indexed quad per straight instance (4 shared vertices), with
 * CPU-precomputed `(t1, dt, ra, rb)` arc parameters, analytic tangents, screen-AABB vertex reject culling,
 * and glowing-only `edge_glow_mesh` instances. Rendered as luminous white/ivory/gold silk-thread paths over
 * midnight ink with sRGB-linear gamma unification.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { createEdgeGlowMesh, type EdgePartitionSource } from "./edge_glow_mesh.js";
import { EDGE_TONE_GLSL } from "./edge_tones.js";
import {
  DEFAULT_OPEN_SCALE,
  EDGE_FLAG_CURVED,
  EDGE_FLAG_MOTIF,
  EDGE_FLAG_ROUTE,
  EDGE_FLAG_TRUNK,
  chooseTextureDims,
  type GraphScenePayload,
} from "./types.js";

export const EDGE_SEGMENTS = 18;
export const STRAIGHT_EDGE_SEGMENTS = 1;

/**
 * Calibrates raw `dao_do_edge_styles.json` motif RGB bytes (`0..255`) toward v1 mineral silk pigments:
 * tames raw neon yellow Earth (`238,221,68`) into warm antique brass-ivory and neon magenta Chaos
 * (`255,68,238`) into refined imperial amethyst while preserving luminous white/ivory trunk highlights.
 */
export function calibrateMotifPigment(
  r: number,
  g: number,
  b: number,
  isTrunk: boolean,
): readonly [number, number, number] {
  const clampByte = (v: number): number => Math.max(0, Math.min(255, Math.round(v)));
  const mixRgb = (
    ar: number, ag: number, ab: number,
    br: number, bg: number, bb: number,
    t: number,
  ): readonly [number, number, number] => [
    clampByte(ar + (br - ar) * t),
    clampByte(ag + (bg - ag) * t),
    clampByte(ab + (bb - ab) * t),
  ];

  // Raw neon yellow Earth motif (e.g. [238,221,68] / [255,221,51]) -> calibrated warm ivory-brass silk.
  if (r >= 205 && g >= 180 && b <= 115) {
    return isTrunk ? mixRgb(r, g, b, 246, 232, 186, 0.72) : mixRgb(r, g, b, 224, 194, 132, 0.68);
  }
  // Raw neon magenta Chaos motif (e.g. [255,68,238] / [238,51,221]) -> refined imperial plum-amethyst.
  if (r >= 185 && g <= 115 && b >= 185) {
    return mixRgb(r, g, b, 206, 152, 214, 0.65);
  }
  const chroma = Math.max(r, g, b) - Math.min(r, g, b);
  if (isTrunk) {
    // Lift luminous white/ivory trunks so bright silk threads match v1 `luma > 200` parity.
    return mixRgb(r, g, b, 255, 250, 236, chroma > 70 ? 0.42 : 0.25);
  }
  if (chroma > 135) {
    return mixRgb(r, g, b, 238, 228, 208, 0.26);
  }
  return [clampByte(r), clampByte(g), clampByte(b)];
}

const PI_VAL = Math.PI;
const TAU_VAL = Math.PI * 2;

function wrapDelta(d: number): number {
  let w = (d + PI_VAL) % TAU_VAL;
  if (w < 0) w += TAU_VAL;
  return w - PI_VAL;
}

/** CPU-precomputed polar arc parameters and tight world-space bounding box for a curved edge. */
export interface PrecomputedArc {
  readonly t1: number;
  readonly dt: number;
  readonly ra: number;
  readonly rb: number;
  readonly minX: number;
  readonly minY: number;
  readonly maxX: number;
  readonly maxY: number;
}

/**
 * Precomputes `(t1, dt, ra, rb)` and a conservative tight world-space AABB for a curved arc edge.
 * Returns `null` when degenerate (`abs(dt) <= 0.01 || ra < 0.05`) so the edge renders as a straight instance.
 */
export function precomputeArcParams(
  ax: number, ay: number, bx: number, by: number, cx: number, cy: number,
): PrecomputedArc | null {
  const vax = ax - cx, vay = ay - cy, vbx = bx - cx, vby = by - cy;
  const ra = Math.hypot(vax, vay), rb = Math.hypot(vbx, vby);
  const t1 = Math.atan2(vay, vax);
  const dt = wrapDelta(Math.atan2(vby, vbx) - t1);
  if (Math.abs(dt) <= 0.01 || ra < 0.05 || !Number.isFinite(dt) || !Number.isFinite(ra) || !Number.isFinite(rb)) {
    return null;
  }
  let minX = Math.min(ax, bx), maxX = Math.max(ax, bx);
  let minY = Math.min(ay, by), maxY = Math.max(ay, by);
  const halfPi = Math.PI * 0.5;
  const startA = dt > 0 ? t1 : t1 + dt;
  for (let k = Math.ceil(startA / halfPi); k <= Math.floor((startA + Math.abs(dt)) / halfPi); k += 1) {
    const ang = k * halfPi;
    const t = (ang - t1) / dt;
    if (t <= 0 || t >= 1) continue;
    const r = ra + (rb - ra) * t;
    const px = cx + Math.cos(ang) * r, py = cy + Math.sin(ang) * r;
    if (px < minX) minX = px;
    if (px > maxX) maxX = px;
    if (py < minY) minY = py;
    if (py > maxY) maxY = py;
  }
  const pad = Math.abs(rb - ra) * 0.5;
  return { t1, dt, ra, rb, minX: minX - pad, minY: minY - pad, maxX: maxX + pad, maxY: maxY + pad };
}

const EDGE_VERT = /* glsl */ `
${EDGE_TONE_GLSL}
#ifdef EDGE_STRAIGHT
attribute vec2 aEdgeA;
attribute vec2 aEdgeB;
#else
attribute vec2 aEdgeArc;
attribute vec4 aEdgeArcParams;
attribute vec4 aEdgeBounds;
#endif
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
uniform float uMasteryMode;

varying float vSidePx;
varying float vHalfPx;
varying vec3 vColor;
varying float vAlpha;
varying float vInnerHalfPx;
varying vec3 vInnerColor;

vec4 fetchNodeState(float idx) {
  float i = floor(idx + 0.5);
  return texture2D(uStateTex, (vec2(mod(i, uStateTexSize.x), floor(i / uStateTexSize.x)) + 0.5) / uStateTexSize);
}

void main() {
  // Screen-space AABB reject BEFORE all 3 vertex texture fetches.
#ifdef EDGE_STRAIGHT
  vec2 bbMinW = min(aEdgeA, aEdgeB);
  vec2 bbMaxW = max(aEdgeA, aEdgeB);
#else
  vec2 bbMinW = aEdgeBounds.xy;
  vec2 bbMaxW = aEdgeBounds.zw;
#endif
  float maxPadPx = max(12.0, uScale * 0.155 * 0.75 + 2.0);
  vec2 bbMinPx = (bbMinW - uCenter) * uScale + uViewSize * 0.5;
  vec2 bbMaxPx = (bbMaxW - uCenter) * uScale + uViewSize * 0.5;
  if (bbMaxPx.x < -maxPadPx || bbMinPx.x > uViewSize.x + maxPadPx ||
      bbMaxPx.y < -maxPadPx || bbMinPx.y > uViewSize.y + maxPadPx) {
    vSidePx = 2.0; vHalfPx = 0.0; vColor = vec3(0.0); vAlpha = 0.0; vInnerHalfPx = 0.0; vInnerColor = vec3(0.0);
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    return;
  }

  float es = floor(aEdgeSerial + 0.5);
  vec4 eInfo = texture2D(uEdgeTex, (vec2(mod(es, uEdgeTexSize.x), floor(es / uEdgeTexSize.x)) + 0.5) / uEdgeTexSize);
  float eFlags = floor(eInfo.a * 255.0 + 0.5);
  float isGateCross = step(0.5, mod(eFlags, 2.0));
  float hasMotif = step(0.5, mod(floor(eFlags / 2.0), 2.0));
  float isRouteEdge = step(0.5, mod(floor(eFlags / 4.0), 2.0));
  float isTrunk = step(0.5, mod(floor(eFlags / 16.0), 2.0));

  vec4 stA = fetchNodeState(aEdgeIdx.x);
  vec4 stB = fetchNodeState(aEdgeIdx.y);
  float cA = floor(stA.r * 255.0 + 0.5), cB = floor(stB.r * 255.0 + 0.5);
  float dimA = step(0.5, mod(floor(floor(stA.g * 255.0 + 0.5) / 2.0), 2.0));
  float dimB = step(0.5, mod(floor(floor(stB.g * 255.0 + 0.5) / 2.0), 2.0));
  float isM = step(0.5, uMasteryMode);

  // Exact v1 dao_do_canvas.gd core calligraphic widths & pure colors (3.53px spokes, 4.36px pure motif/white trunks).
  float widthPx = clamp(uScale * 0.085, 1.15, 4.6);
  vec3 col = vec3(0.278, 0.235, 0.176);
  float alpha = mix(0.88, 0.30, isM);
  float innerHalfPx = 0.0;
  vec3 innerCol = vec3(1.0, 0.961, 0.839);

  if (hasMotif > 0.5) {
    widthPx = clamp(uScale * 0.105, 1.35, 4.6);
    col = eInfo.rgb;
    alpha = mix(MOTIF_ALPHA.x, MOTIF_ALPHA.y, isM);
  }
  if (isTrunk > 0.5) {
    widthPx = clamp(uScale * 0.105, 1.35, 4.6);
    col = hasMotif > 0.5 ? eInfo.rgb : vec3(1.0, 1.0, 1.0);
    alpha = mix(TRUNK_ALPHA.x, TRUNK_ALPHA.y, isM);
    innerHalfPx = clamp(uScale * 0.055, 0.85, 2.0) * 0.5;
    innerCol = TRUNK_INNER;
  }
  if (isGateCross > 0.5) {
    col = mix(vec3(0.84, 0.82, 0.78), vec3(0.42, 0.88, 0.76), clamp(uGateOpen, 0.0, 1.0));
    alpha = mix(0.56, 0.84, clamp(uGateOpen, 0.0, 1.0));
    widthPx = clamp(uScale * 0.105, 1.35, 4.6);
  }
  if (cA >= 2.5 && cB >= 2.5) {
    // Active open-to-open molten gold-ivory core (6.2px mid + 2.6px hot core).
    col = vec3(0.918, 0.725, 0.337);
    alpha = mix(0.98, 0.52, isM);
    widthPx = clamp(uScale * 0.16, 2.0, 6.2);
    innerHalfPx = clamp(uScale * 0.07, 1.0, 2.6) * 0.5;
  } else if (isRouteEdge > 0.5) {
    // Planned or shortest-path preview ribbon (strictly honors CPU route-edge mask).
    col = vec3(0.722, 0.925, 1.0);
    alpha = mix(0.96, 0.50, isM);
    widthPx = max(2.0, uScale * 0.155);
  } else if ((cA >= 2.5 && cB >= 0.5) || (cB >= 2.5 && cA >= 0.5)) {
    // Reachable next step from an open node: bright gold with a hot core, above every unwalked trunk.
    col = FRONTIER_CORE;
    alpha = mix(FRONTIER_ALPHA.x, FRONTIER_ALPHA.y, isM);
    widthPx = clamp(uScale * 0.125, 1.8, 5.4);
    innerHalfPx = clamp(uScale * 0.05, 0.8, 1.9) * 0.5;
    innerCol = FRONTIER_INNER;
  } else if (dimA > 0.5 && dimB > 0.5) {
    alpha *= mix(DIM_FACTOR.x, DIM_FACTOR.y, isM);
  }

  float t = position.x, side = position.y;
#ifdef EDGE_STRAIGHT
  vec2 wPos = mix(aEdgeA, aEdgeB, t);
  vec2 seg = (aEdgeB - aEdgeA) * uScale;
#else
  float ang = aEdgeArcParams.x + aEdgeArcParams.y * t;
  float rad = mix(aEdgeArcParams.z, aEdgeArcParams.w, t);
  float ca = cos(ang), sa = sin(ang);
  vec2 wPos = aEdgeArc + vec2(ca, sa) * rad;
  float dr = aEdgeArcParams.w - aEdgeArcParams.z, tangScale = rad * aEdgeArcParams.y;
  vec2 seg = vec2(dr * ca - tangScale * sa, dr * sa + tangScale * ca) * uScale;
#endif
  vec2 ptPx = (wPos - uCenter) * uScale + uViewSize * 0.5;
  vec2 dir = seg / max(length(seg), 0.0001);
  vec2 nrm = vec2(-dir.y, dir.x);
  float halfWidthPx = widthPx * 0.5;
  float totalHalfPx = halfWidthPx + 1.0;
  float capShift = (t <= 0.001 ? -1.0 : (t >= 0.999 ? 1.0 : 0.0)) * halfWidthPx * 0.45;
  vec2 ndc = ((ptPx + dir * capShift + nrm * (side * totalHalfPx)) / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vSidePx = side * totalHalfPx; vHalfPx = halfWidthPx;
  vColor = col; vAlpha = alpha; vInnerHalfPx = innerHalfPx; vInnerColor = innerCol;
  gl_Position = vec4(ndc, (cA >= 2.5 && cB >= 2.5) || isRouteEdge > 0.5 ? 0.52 : (isTrunk > 0.5 ? 0.58 : 0.66), 1.0);
}
`;

const EDGE_FRAG = /* glsl */ `
precision highp float;

varying float vSidePx;
varying float vHalfPx;
varying vec3 vColor;
varying float vAlpha;
varying float vInnerHalfPx;
varying vec3 vInnerColor;

vec3 toLin(vec3 srgb) {
  vec3 c = clamp(srgb, vec3(0.0), vec3(1.0));
  return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void main() {
  float dPx = abs(vSidePx);
  float a = vAlpha * (1.0 - smoothstep(max(0.0, vHalfPx - 0.55), vHalfPx + 0.65, dPx));
  if (a < 0.014) discard;
  vec3 outCol = toLin(vColor);
  if (vInnerHalfPx > 0.1) {
    float hotCov = 1.0 - smoothstep(max(0.0, vInnerHalfPx - 0.45), vInnerHalfPx + 0.55, dPx);
    outCol = mix(outCol, toLin(vInnerColor), hotCov * 0.94);
  }
  gl_FragColor = vec4(outCol, a);
  #include <colorspace_fragment>
}
`;

export interface EdgeMeshStats {
  readonly curvedCount: number;
  readonly straightCount: number;
  readonly curvedVertices: number;
  readonly straightVertices: number;
  readonly glowCurvedCount: number;
  readonly glowStraightCount: number;
}

export interface EdgeMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly glowMesh: THREE.InstancedMesh;
  readonly glowMaterial: THREE.ShaderMaterial;
  readonly edgeTex: THREE.DataTexture;
  readonly edgeBytes: Uint8Array;
  readonly curvedMesh: THREE.InstancedMesh | null;
  readonly straightMesh: THREE.InstancedMesh | null;
  readonly glowCurvedMesh: THREE.InstancedMesh | null;
  readonly glowStraightMesh: THREE.InstancedMesh | null;
  getGeometryStats(): EdgeMeshStats;
  uploadRouteEdges(payload: GraphScenePayload, routeRawIds: readonly number[], openIds: ReadonlySet<number>): void;
}

function stepKey(a: number, b: number): string {
  return a < b ? `${a}|${b}` : `${b}|${a}`;
}

/** Builds an indexed strip geometry (`(segments + 1) * 2` shared verts, `segments * 6` indices). */
function buildIndexedStripGeometry(scope: ResourceScope, segments: number): THREE.BufferGeometry {
  const geom = scope.createBufferGeometry();
  const verts = new Float32Array((segments + 1) * 2 * 3);
  for (let s = 0; s <= segments; s += 1) {
    const t = s / segments, p = s * 6;
    verts[p] = t; verts[p + 1] = -1; verts[p + 2] = 0;
    verts[p + 3] = t; verts[p + 4] = 1; verts[p + 5] = 0;
  }
  const indices = new Uint16Array(segments * 6);
  for (let s = 0; s < segments; s += 1) {
    const i0 = s * 2, ip = s * 6;
    indices[ip] = i0; indices[ip + 1] = i0 + 2; indices[ip + 2] = i0 + 3;
    indices[ip + 3] = i0; indices[ip + 4] = i0 + 3; indices[ip + 5] = i0 + 1;
  }
  geom.setAttribute("position", new THREE.BufferAttribute(verts, 3));
  geom.setIndex(new THREE.BufferAttribute(indices, 1));
  return geom;
}

function makePartitionSource(scope: ResourceScope, count: number, isCurved: boolean): EdgePartitionSource | null {
  if (count <= 0) return null;
  return {
    count,
    baseGeom: buildIndexedStripGeometry(scope, isCurved ? EDGE_SEGMENTS : STRAIGHT_EDGE_SEGMENTS),
    aBuf: isCurved ? null : new Float32Array(count * 2),
    bBuf: isCurved ? null : new Float32Array(count * 2),
    idxBuf: new Float32Array(count * 2),
    serialBuf: new Float32Array(count),
    arcBuf: isCurved ? new Float32Array(count * 2) : null,
    arcParamsBuf: isCurved ? new Float32Array(count * 4) : null,
    boundsBuf: isCurved ? new Float32Array(count * 4) : null,
  };
}

function attachPartitionAttributes(src: EdgePartitionSource): void {
  src.baseGeom.setAttribute("aEdgeIdx", new THREE.InstancedBufferAttribute(src.idxBuf, 2));
  src.baseGeom.setAttribute("aEdgeSerial", new THREE.InstancedBufferAttribute(src.serialBuf, 1));
  if (src.aBuf !== null && src.bBuf !== null) {
    src.baseGeom.setAttribute("aEdgeA", new THREE.InstancedBufferAttribute(src.aBuf, 2));
    src.baseGeom.setAttribute("aEdgeB", new THREE.InstancedBufferAttribute(src.bBuf, 2));
  }
  if (src.arcBuf !== null && src.arcParamsBuf !== null && src.boundsBuf !== null) {
    src.baseGeom.setAttribute("aEdgeArc", new THREE.InstancedBufferAttribute(src.arcBuf, 2));
    src.baseGeom.setAttribute("aEdgeArcParams", new THREE.InstancedBufferAttribute(src.arcParamsBuf, 4));
    src.baseGeom.setAttribute("aEdgeBounds", new THREE.InstancedBufferAttribute(src.boundsBuf, 4));
  }
}

function createEdgeMaterial(
  scope: ResourceScope, isStraight: boolean, uniforms: Record<string, THREE.IUniform>, sharedRef: boolean,
): THREE.ShaderMaterial {
  const mat = scope.createShaderMaterial({
    vertexShader: EDGE_VERT, fragmentShader: EDGE_FRAG,
    defines: isStraight ? { EDGE_STRAIGHT: 1 } : {},
    side: THREE.DoubleSide, transparent: true, depthTest: false, depthWrite: false, uniforms,
  });
  if (sharedRef) mat.uniforms = uniforms;
  return mat;
}

/** Creates indexed curved/straight instanced ribbon meshes and glowing-only beam-glow pass for `payload`. */
export function createEdgeMesh(
  scope: ResourceScope,
  payload: GraphScenePayload,
  stateTex: THREE.DataTexture,
  stateTexWidth: number,
  stateTexHeight: number,
): EdgeMeshHandle {
  const { width, height } = chooseTextureDims(Math.max(payload.edgeCount, 1), 64);
  const edgeBytes = new Uint8Array(width * height * 4);
  const edgeTex = scope.createDataTexture(edgeBytes, width, height, THREE.RGBAFormat, THREE.UnsignedByteType);
  edgeTex.magFilter = THREE.NearestFilter;
  edgeTex.minFilter = THREE.NearestFilter;
  edgeTex.flipY = false;

  const baseFlags = new Uint8Array(payload.edgeCount);
  const edgeIsCurved = new Uint8Array(payload.edgeCount);
  const edgeLocalIdx = new Int32Array(payload.edgeCount);
  const parsedArcs: Array<PrecomputedArc | null> = new Array(payload.edgeCount);
  let curvedCount = 0, straightCount = 0;

  for (let i = 0; i < payload.edgeCount; i += 1) {
    const fl = payload.edgeFlags[i] ?? 0;
    baseFlags[i] = fl;
    const o = i * 4;
    if (payload.edgeMotifRgb !== null && (fl & EDGE_FLAG_MOTIF) !== 0) {
      const [cr, cg, cb] = calibrateMotifPigment(
        payload.edgeMotifRgb[i * 3] ?? 180, payload.edgeMotifRgb[i * 3 + 1] ?? 170,
        payload.edgeMotifRgb[i * 3 + 2] ?? 150, (fl & EDGE_FLAG_TRUNK) !== 0,
      );
      edgeBytes[o] = cr; edgeBytes[o + 1] = cg; edgeBytes[o + 2] = cb;
    } else if ((fl & EDGE_FLAG_TRUNK) !== 0) {
      edgeBytes[o] = 255; edgeBytes[o + 1] = 255; edgeBytes[o + 2] = 255;
    } else {
      edgeBytes[o] = 71; edgeBytes[o + 1] = 60; edgeBytes[o + 2] = 45;
    }
    edgeBytes[o + 3] = fl;

    let arc: PrecomputedArc | null = null;
    if (payload.edgeArcCenters !== null && (fl & EDGE_FLAG_CURVED) !== 0) {
      const da = payload.edgeFromDense[i] ?? 0, db = payload.edgeToDense[i] ?? 0;
      arc = precomputeArcParams(
        payload.posX[da] ?? 0, payload.posY[da] ?? 0, payload.posX[db] ?? 0, payload.posY[db] ?? 0,
        payload.edgeArcCenters[i * 2] ?? 0, payload.edgeArcCenters[i * 2 + 1] ?? 0,
      );
    }
    parsedArcs[i] = arc;
    if (arc !== null) { edgeIsCurved[i] = 1; edgeLocalIdx[i] = curvedCount++; }
    else { edgeIsCurved[i] = 0; edgeLocalIdx[i] = straightCount++; }
  }
  edgeTex.needsUpdate = true;

  const curvedSrc = makePartitionSource(scope, curvedCount, true);
  const straightSrc = makePartitionSource(scope, straightCount, false);
  const glowCurvedList = new Int32Array(Math.max(curvedCount, 1));
  const glowStraightList = new Int32Array(Math.max(straightCount, 1));
  let glowCurvedCount = 0, glowStraightCount = 0;

  for (let i = 0; i < payload.edgeCount; i += 1) {
    const da = payload.edgeFromDense[i] ?? 0, db = payload.edgeToDense[i] ?? 0;
    const li = edgeLocalIdx[i] ?? 0, li2 = li * 2;
    const isStaticGlow = ((baseFlags[i] ?? 0) & (EDGE_FLAG_MOTIF | EDGE_FLAG_TRUNK)) !== 0;
    const isCurved = edgeIsCurved[i] === 1;
    const dst = isCurved ? curvedSrc : straightSrc;
    if (dst === null) continue;
    dst.idxBuf[li2] = da; dst.idxBuf[li2 + 1] = db; dst.serialBuf[li] = i;
    if (isCurved && dst.arcBuf !== null && dst.arcParamsBuf !== null && dst.boundsBuf !== null) {
      const arc = parsedArcs[i]!, li4 = li * 4;
      dst.arcBuf[li2] = payload.edgeArcCenters![i * 2] ?? 0;
      dst.arcBuf[li2 + 1] = payload.edgeArcCenters![i * 2 + 1] ?? 0;
      dst.arcParamsBuf[li4] = arc.t1; dst.arcParamsBuf[li4 + 1] = arc.dt;
      dst.arcParamsBuf[li4 + 2] = arc.ra; dst.arcParamsBuf[li4 + 3] = arc.rb;
      dst.boundsBuf[li4] = arc.minX; dst.boundsBuf[li4 + 1] = arc.minY;
      dst.boundsBuf[li4 + 2] = arc.maxX; dst.boundsBuf[li4 + 3] = arc.maxY;
      if (isStaticGlow) glowCurvedList[glowCurvedCount++] = li;
    } else if (!isCurved && dst.aBuf !== null && dst.bBuf !== null) {
      dst.aBuf[li2] = payload.posX[da] ?? 0; dst.aBuf[li2 + 1] = payload.posY[da] ?? 0;
      dst.bBuf[li2] = payload.posX[db] ?? 0; dst.bBuf[li2 + 1] = payload.posY[db] ?? 0;
      if (isStaticGlow) glowStraightList[glowStraightCount++] = li;
    }
  }
  if (curvedSrc !== null) attachPartitionAttributes(curvedSrc);
  if (straightSrc !== null) attachPartitionAttributes(straightSrc);

  const initUniforms: Record<string, THREE.IUniform> = {
    uCenter: { value: new THREE.Vector2(0, 0) },
    uScale: { value: DEFAULT_OPEN_SCALE },
    uViewSize: { value: new THREE.Vector2(1280, 720) },
    uStateTex: { value: stateTex },
    uStateTexSize: { value: new THREE.Vector2(stateTexWidth, stateTexHeight) },
    uEdgeTex: { value: edgeTex },
    uEdgeTexSize: { value: new THREE.Vector2(width, height) },
    uGateOpen: { value: 0 },
    uMasteryMode: { value: 0 },
  };
  const curvedMat = curvedSrc !== null ? createEdgeMaterial(scope, false, initUniforms, false) : null;
  const curvedMesh = curvedSrc !== null && curvedMat !== null
    ? scope.own(new THREE.InstancedMesh(curvedSrc.baseGeom, curvedMat, curvedSrc.count)) : null;
  if (curvedMesh !== null) { curvedMesh.frustumCulled = false; curvedMesh.renderOrder = 2; }

  const straightMat = straightSrc !== null
    ? createEdgeMaterial(scope, true, curvedMat?.uniforms ?? initUniforms, curvedMat !== null) : null;
  const straightMesh = straightSrc !== null && straightMat !== null
    ? scope.own(new THREE.InstancedMesh(straightSrc.baseGeom, straightMat, straightSrc.count)) : null;
  if (straightMesh !== null) { straightMesh.frustumCulled = false; straightMesh.renderOrder = 2; }

  const fallbackGeom = straightSrc?.baseGeom ?? curvedSrc?.baseGeom ?? buildIndexedStripGeometry(scope, STRAIGHT_EDGE_SEGMENTS);
  const rootMat = curvedMat ?? straightMat ?? createEdgeMaterial(scope, true, initUniforms, false);
  const rootMesh = curvedMesh ?? straightMesh ?? (() => {
    const m = scope.own(new THREE.InstancedMesh(fallbackGeom, rootMat, 0));
    m.frustumCulled = false; m.renderOrder = 2; return m;
  })();
  if (curvedMesh !== null && straightMesh !== null) curvedMesh.add(straightMesh);

  const glow = createEdgeGlowMesh(scope, curvedSrc, straightSrc, fallbackGeom, stateTex, stateTexWidth, stateTexHeight, edgeTex, width, height);
  glow.updateActiveEdges(glowCurvedList, glowCurvedCount, glowStraightList, glowStraightCount);

  const uploadRouteEdges = (graph: GraphScenePayload, routeRawIds: readonly number[], openIds: ReadonlySet<number>): void => {
    // Only the steps actually walked: consecutive route nodes, never a chord between two of them.
    const steps = new Set<string>();
    for (let i = 1; i < routeRawIds.length; i += 1) steps.add(stepKey(routeRawIds[i - 1] ?? -1, routeRawIds[i] ?? -1));
    const first = routeRawIds[0];
    let rootEdgePending = first !== undefined && !openIds.has(first);
    let nextC = 0, nextS = 0, glowChanged = false;
    for (let i = 0; i < graph.edgeCount; i += 1) {
      const da = graph.edgeFromDense[i] ?? -1, db = graph.edgeToDense[i] ?? -1;
      const ra = graph.rawIds[da] ?? -1, rb = graph.rawIds[db] ?? -1;
      // The route starts one step out from an open node; light that single joining edge as well.
      const isRootEdge = rootEdgePending && ((ra === first && openIds.has(rb)) || (rb === first && openIds.has(ra)));
      if (isRootEdge) rootEdgePending = false;
      const onRoute = isRootEdge || steps.has(stepKey(ra, rb));
      const fl = baseFlags[i] ?? 0;
      edgeBytes[i * 4 + 3] = onRoute ? fl | EDGE_FLAG_ROUTE : fl;
      if (onRoute || (fl & (EDGE_FLAG_MOTIF | EDGE_FLAG_TRUNK)) !== 0 || openIds.has(ra) || openIds.has(rb)) {
        const li = edgeLocalIdx[i] ?? 0;
        if (edgeIsCurved[i] === 1) {
          if (glowCurvedList[nextC] !== li) { glowCurvedList[nextC] = li; glowChanged = true; }
          nextC += 1;
        } else {
          if (glowStraightList[nextS] !== li) { glowStraightList[nextS] = li; glowChanged = true; }
          nextS += 1;
        }
      }
    }
    edgeTex.needsUpdate = true;
    if (glowChanged || nextC !== glowCurvedCount || nextS !== glowStraightCount) {
      glowCurvedCount = nextC; glowStraightCount = nextS;
      glow.updateActiveEdges(glowCurvedList, glowCurvedCount, glowStraightList, glowStraightCount);
    }
  };

  return {
    mesh: rootMesh, material: rootMat, glowMesh: glow.mesh, glowMaterial: glow.material,
    edgeTex, edgeBytes, curvedMesh, straightMesh, glowCurvedMesh: glow.curvedMesh, glowStraightMesh: glow.straightMesh,
    getGeometryStats: () => ({
      curvedCount, straightCount,
      curvedVertices: (EDGE_SEGMENTS + 1) * 2, straightVertices: (STRAIGHT_EDGE_SEGMENTS + 1) * 2,
      glowCurvedCount, glowStraightCount,
    }),
    uploadRouteEdges,
  };
}
