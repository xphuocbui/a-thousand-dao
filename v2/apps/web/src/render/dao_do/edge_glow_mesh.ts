/**
 * Additive Gaussian beam-glow instanced pass matching v1 `dao_do_canvas.gd`
 * `_static_halo_rid` (`10.5px` motif, `12px` frontier, `19.9..21.6px` route/plan,
 * `28.2px` wide + `14.1px` hot molten-gold open glow).
 *
 * Shares the exact subdivided curved-arc `BufferGeometry`, `uStateTex`, and `uEdgeTex`
 * owned by `edge_mesh.ts` so zero duplicate vertex buffers are allocated.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { DEFAULT_OPEN_SCALE } from "./types.js";

const EDGE_GLOW_VERT = /* glsl */ `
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
uniform float uMasteryMode;

varying float vSide;
varying float vAlong;
varying vec3 vColor;
varying float vAlpha;
varying float vHotAllocated;
varying float vLodAlpha;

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
  if (isCurved < 0.5) return mix(aEdgeA, aEdgeB, t);
  vec2 va = aEdgeA - aEdgeArc;
  vec2 vb = aEdgeB - aEdgeArc;
  float ra = length(va);
  float rb = length(vb);
  float t1 = atan(va.y, va.x);
  float t2 = atan(vb.y, vb.x);
  float dt = wrapDelta(t2 - t1);
  if (abs(dt) <= 0.01 || ra < 0.05) return mix(aEdgeA, aEdgeB, t);
  float ang = t1 + dt * t;
  return aEdgeArc + vec2(cos(ang), sin(ang)) * mix(ra, rb, t);
}

void main() {
  float es = floor(aEdgeSerial + 0.5);
  vec4 eInfo = texture2D(uEdgeTex, (vec2(mod(es, uEdgeTexSize.x), floor(es / uEdgeTexSize.x)) + 0.5) / uEdgeTexSize);
  float eFlags = floor(eInfo.a * 255.0 + 0.5);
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

  float lodAlpha = clamp(0.42 + (uScale - 1.4) * (0.58 / 6.1), 0.35, 1.0);
  float isM = step(0.5, uMasteryMode);
  float widthPx = 0.0;
  float alpha = 0.0;
  vec3 col = vec3(0.0);
  float hotAllocated = 0.0;

  if (cA >= 2.5 && cB >= 2.5) {
    widthPx = max(8.0, uScale * 0.68);
    col = vec3(1.0, 0.737, 0.231);
    alpha = mix(0.52, 0.20, isM) * lodAlpha;
    hotAllocated = 1.0;
  } else if (isRouteEdge > 0.5) {
    widthPx = max(5.5, uScale * 0.50);
    col = vec3(0.455, 0.824, 1.0);
    alpha = mix(0.48, 0.19, isM) * lodAlpha;
  } else if ((cA >= 2.5 && cB >= 0.5) || (cB >= 2.5 && cA >= 0.5)) {
    widthPx = clamp(uScale * 0.34, 4.0, 12.0);
    col = vec3(0.651, 0.490, 0.259);
    alpha = mix(0.25, 0.10, isM) * lodAlpha;
  } else if (isTrunk > 0.5) {
    widthPx = clamp(uScale * 0.36, 3.8, 13.5);
    col = mix(hasMotif > 0.5 ? eInfo.rgb : vec3(1.0, 1.0, 1.0), vec3(1.0, 0.97, 0.88), 0.52);
    alpha = mix(0.46, 0.15, isM) * lodAlpha;
    if (dimA > 0.5 && dimB > 0.5) alpha *= 0.16;
  } else if (hasMotif > 0.5) {
    widthPx = clamp(uScale * 0.30, 2.8, 10.5);
    col = eInfo.rgb;
    alpha = mix(0.22, 0.08, isM) * lodAlpha;
    if (dimA > 0.5 && dimB > 0.5) alpha *= 0.16;
  }

  if (alpha < 0.005 || widthPx <= 0.0) {
    vSide = 2.0;
    vAlong = 0.0;
    vColor = vec3(0.0);
    vAlpha = 0.0;
    vHotAllocated = 0.0;
    vLodAlpha = 0.0;
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    return;
  }

  float t = position.x;
  float side = position.y;
  float eps = 0.025;
  vec2 wPos = evalEdgeWorld(t, isCurved);
  vec2 wPrev = evalEdgeWorld(max(0.0, t - eps), isCurved);
  vec2 wNext = evalEdgeWorld(min(1.0, t + eps), isCurved);

  vec2 ptPx = (wPos - uCenter) * uScale + uViewSize * 0.5;
  vec2 seg = (wNext - wPrev) * uScale;
  float len = max(length(seg), 0.0001);
  vec2 dir = seg / len;
  vec2 nrm = vec2(-dir.y, dir.x);
  float halfW = widthPx * 0.5;
  float capShift = (t <= 0.001 ? -1.0 : (t >= 0.999 ? 1.0 : 0.0)) * halfW * 0.45;
  vec2 outPx = ptPx + dir * capShift + nrm * (side * halfW);
  vec2 ndc = (outPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vSide = side;
  vAlong = t;
  vColor = col;
  vAlpha = alpha;
  vHotAllocated = hotAllocated;
  vLodAlpha = lodAlpha;
  gl_Position = vec4(ndc, hotAllocated > 0.5 ? 0.54 : 0.64, 1.0);
}
`;

const EDGE_GLOW_FRAG = /* glsl */ `
precision highp float;

varying float vSide;
varying float vAlong;
varying vec3 vColor;
varying float vAlpha;
varying float vHotAllocated;
varying float vLodAlpha;

vec3 toLin(vec3 srgb) {
  vec3 c = clamp(srgb, vec3(0.0), vec3(1.0));
  return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void main() {
  float d = abs(vSide);
  if (d > 1.0 || vAlpha < 0.005) discard;
  float env = exp(-d * d * 4.2) * (1.0 - smoothstep(0.72, 1.0, d));
  vec3 rgb = toLin(vColor) * (vAlpha * env);
  if (vHotAllocated > 0.5) {
    float hotEnv = exp(-d * d * 15.0) * (1.0 - smoothstep(0.45, 0.72, d));
    rgb += toLin(vec3(1.0, 0.882, 0.541)) * (0.52 * vLodAlpha * hotEnv);
  }
  float peak = max(rgb.r, max(rgb.g, rgb.b));
  if (peak < 0.003) discard;
  gl_FragColor = vec4(rgb, 1.0);
  #include <colorspace_fragment>
}
`;

export interface EdgeGlowMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
}

/** Creates the additive Gaussian beam-glow instanced mesh sharing `geom` and textures from `edge_mesh.ts`. */
export function createEdgeGlowMesh(
  scope: ResourceScope,
  geom: THREE.BufferGeometry,
  instanceCount: number,
  stateTex: THREE.DataTexture,
  stateTexWidth: number,
  stateTexHeight: number,
  edgeTex: THREE.DataTexture,
  edgeTexWidth: number,
  edgeTexHeight: number,
): EdgeGlowMeshHandle {
  const material = scope.createShaderMaterial({
    vertexShader: EDGE_GLOW_VERT,
    fragmentShader: EDGE_GLOW_FRAG,
    side: THREE.DoubleSide,
    transparent: true,
    blending: THREE.AdditiveBlending,
    depthTest: false,
    depthWrite: false,
    uniforms: {
      uCenter: { value: new THREE.Vector2(0, 0) },
      uScale: { value: DEFAULT_OPEN_SCALE },
      uViewSize: { value: new THREE.Vector2(1280, 720) },
      uStateTex: { value: stateTex },
      uStateTexSize: { value: new THREE.Vector2(stateTexWidth, stateTexHeight) },
      uEdgeTex: { value: edgeTex },
      uEdgeTexSize: { value: new THREE.Vector2(edgeTexWidth, edgeTexHeight) },
      uMasteryMode: { value: 0 },
    },
  });
  const mesh = scope.own(new THREE.InstancedMesh(geom, material, instanceCount));
  mesh.frustumCulled = false;
  mesh.renderOrder = 1.5;
  return { mesh, material };
}
