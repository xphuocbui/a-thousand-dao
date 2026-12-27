/**
 * Single instanced curved-arc ribbon mesh rendering all 8,933 Dao Do v5 edges (or 301-Way edges).
 *
 * Upgraded from a 10-segment strip to an 18-segment strip per instance (`EDGE_SEGMENTS = 18`) so all
 * 5,274 circular arc constellation paths sweep smoothly in 1 single draw call, rendered as luminous
 * white/ivory/gold silk-thread paths over midnight ink with sRGB-linear gamma unification.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { createEdgeGlowMesh } from "./edge_glow_mesh.js";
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
    return isTrunk
      ? mixRgb(r, g, b, 246, 232, 186, 0.72)
      : mixRgb(r, g, b, 224, 194, 132, 0.68);
  }
  // Raw neon magenta Chaos motif (e.g. [255,68,238] / [238,51,221]) -> refined imperial plum-amethyst.
  if (r >= 185 && g <= 115 && b >= 185) {
    return mixRgb(r, g, b, 206, 152, 214, 0.65);
  }
  const maxC = Math.max(r, g, b);
  const minC = Math.min(r, g, b);
  const chroma = maxC - minC;
  if (isTrunk) {
    // Lift luminous white/ivory trunks so bright silk threads match v1 `luma > 200` parity.
    return mixRgb(r, g, b, 255, 250, 236, chroma > 70 ? 0.42 : 0.25);
  }
  if (chroma > 135) {
    return mixRgb(r, g, b, 238, 228, 208, 0.26);
  }
  return [clampByte(r), clampByte(g), clampByte(b)];
}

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
uniform float uMasteryMode;

varying float vSidePx;
varying float vHalfPx;
varying vec3 vColor;
varying float vAlpha;
varying float vInnerHalfPx;
varying vec3 vInnerColor;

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
    alpha = mix(0.84, 0.28, isM);
  }
  if (isTrunk > 0.5) {
    widthPx = clamp(uScale * 0.105, 1.35, 4.6);
    col = hasMotif > 0.5 ? eInfo.rgb : vec3(1.0, 1.0, 1.0);
    alpha = mix(0.95, 0.34, isM);
    innerHalfPx = clamp(uScale * 0.055, 0.85, 2.0) * 0.5;
    innerCol = vec3(1.0, 0.985, 0.93);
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
    // Frontier reachable silk path radiating from Start / Open node (warm antique gold).
    col = vec3(0.604, 0.455, 0.243);
    alpha = mix(0.90, 0.36, isM);
    widthPx = clamp(uScale * 0.11, 1.5, 5.2);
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

  float halfWidthPx = widthPx * 0.5;
  float totalHalfPx = halfWidthPx + 1.0;
  float capShift = (t <= 0.001 ? -1.0 : (t >= 0.999 ? 1.0 : 0.0)) * halfWidthPx * 0.45;
  vec2 outPx = ptPx + dir * capShift + nrm * (side * totalHalfPx);
  vec2 ndc = (outPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vSidePx = side * totalHalfPx;
  vHalfPx = halfWidthPx;
  vColor = col;
  vAlpha = alpha;
  vInnerHalfPx = innerHalfPx;
  vInnerColor = innerCol;
  float z = (cA >= 2.5 && cB >= 2.5) || isRouteEdge > 0.5 ? 0.52 : (isTrunk > 0.5 ? 0.58 : 0.66);
  gl_Position = vec4(ndc, z, 1.0);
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
  float edgeIn = max(0.0, vHalfPx - 0.55);
  float edgeOut = vHalfPx + 0.65;
  float cov = 1.0 - smoothstep(edgeIn, edgeOut, dPx);
  float a = vAlpha * cov;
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

export interface EdgeMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly glowMesh: THREE.InstancedMesh;
  readonly glowMaterial: THREE.ShaderMaterial;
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
      const [cr, cg, cb] = calibrateMotifPigment(
        payload.edgeMotifRgb[i * 3] ?? 180,
        payload.edgeMotifRgb[i * 3 + 1] ?? 170,
        payload.edgeMotifRgb[i * 3 + 2] ?? 150,
        (fl & EDGE_FLAG_TRUNK) !== 0,
      );
      edgeBytes[o] = cr;
      edgeBytes[o + 1] = cg;
      edgeBytes[o + 2] = cb;
    } else if ((fl & EDGE_FLAG_TRUNK) !== 0) {
      edgeBytes[o] = 255;
      edgeBytes[o + 1] = 255;
      edgeBytes[o + 2] = 255;
    } else {
      edgeBytes[o] = 71;
      edgeBytes[o + 1] = 60;
      edgeBytes[o + 2] = 45;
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
      uScale: { value: DEFAULT_OPEN_SCALE },
      uViewSize: { value: new THREE.Vector2(1280, 720) },
      uStateTex: { value: stateTex },
      uStateTexSize: { value: new THREE.Vector2(stateTexWidth, stateTexHeight) },
      uEdgeTex: { value: edgeTex },
      uEdgeTexSize: { value: new THREE.Vector2(width, height) },
      uGateOpen: { value: 0 },
      uMasteryMode: { value: 0 },
    },
  });

  const mesh = scope.own(new THREE.InstancedMesh(geom, material, payload.edgeCount));
  mesh.frustumCulled = false;
  mesh.renderOrder = 2;

  const glow = createEdgeGlowMesh(
    scope,
    geom,
    payload.edgeCount,
    stateTex,
    stateTexWidth,
    stateTexHeight,
    edgeTex,
    width,
    height,
  );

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

  return { mesh, material, glowMesh: glow.mesh, glowMaterial: glow.material, edgeTex, edgeBytes, uploadRouteEdges };
}
