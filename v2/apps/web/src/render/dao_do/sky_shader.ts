/**
 * Celestial Astrolabe WebGL GLSL sky backdrop ported from `dao_do_sky.gdshader`.
 *
 * Strictly WebGL1/WebGL2 + SwiftShader clean (analytical AA width, zero `fwidth`
 * extension requirement, zero `#hex` literals, owned by `ResourceScope`).
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { DEFAULT_OPEN_SCALE } from "./types.js";

const SKY_VERT = /* glsl */ `
varying vec2 vUv;
void main() {
  vUv = uv;
  gl_Position = vec4(position.xy, 0.99, 1.0);
}
`;

const SKY_FRAG = /* glsl */ `
precision highp float;

varying vec2 vUv;

uniform vec2 uCenter;
uniform float uScale;
uniform vec2 uViewSize;
uniform float uTime;
uniform float uReducedMotion;
uniform float uColorblind;
uniform float uGateOpen;
uniform float uIsWayMode;

float hash21(vec2 p) {
  p = fract(p * vec2(234.34, 435.345));
  p += dot(p, p + 34.23);
  return fract(p.x * p.y);
}

vec2 hash22(vec2 p) {
  vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
    mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
    u.y
  );
}

float fbm(vec2 p) {
  float v = 0.0;
  float a = 0.5;
  mat2 rot = mat2(0.80, 0.60, -0.60, 0.80);
  for (int i = 0; i < 3; i++) {
    v += a * vnoise(p);
    p = rot * p * 2.03 + vec2(17.1, 31.7);
    a *= 0.5;
  }
  return v;
}

vec3 nebulaContrib(vec2 wp, vec2 c, float radius, vec3 tint, float strength, float cloudMod) {
  float d = length(wp - c) / radius;
  if (d >= 1.0) return vec3(0.0);
  float baseEnv = pow(max(1.0 - d, 0.0), 1.85);
  float innerCore = exp(-d * d * 3.8) * 0.35;
  return tint * ((mix(baseEnv * cloudMod, baseEnv, 0.28) + innerCore) * strength);
}

vec3 starLayer(vec2 px, float cellSize, float density, float baseSize, float brightMul, float motion, float seedOffset) {
  vec2 gp = px / cellSize;
  vec2 cell = floor(gp);
  vec2 f = fract(gp);
  if (hash21(cell + seedOffset * 1.7 + vec2(19.3, 7.1)) > density) return vec3(0.0);
  vec2 rnd = hash22(cell + seedOffset);
  vec2 starPos = mix(vec2(0.20), vec2(0.80), rnd);
  vec2 dv = (f - starPos) * cellSize;
  float distPx = length(dv);
  float hSz = hash21(cell + vec2(41.7, 93.1) + seedOffset);
  float hCol = hash21(cell + vec2(73.2, 11.9) + seedOffset);
  float hPh = hash21(cell + vec2(12.8, 58.4) + seedOffset);
  float r = baseSize * mix(0.65, 1.38, hSz);
  float core = exp(-(distPx * distPx) / max(r * r * 0.42, 0.08));
  float halo = exp(-(distPx * distPx) / max(r * r * 3.2, 0.5)) * 0.24;
  float glint = 0.0;
  if (baseSize > 1.25 && hSz > 0.72) {
    vec2 ad = abs(dv);
    float armX = exp(-ad.y * ad.y * 4.2) * exp(-ad.x * 0.36);
    float armY = exp(-ad.x * ad.x * 4.2) * exp(-ad.y * 0.36);
    glint = (armX + armY) * 0.25 * smoothstep(0.72, 1.0, hSz);
  }
  float twinkle = mix(1.0, 0.72 + 0.28 * sin(uTime * mix(0.85, 2.0, hSz) + hPh * 6.2831853), motion);
  float intensity = (core + halo + glint) * mix(0.45, 1.0, hSz) * brightMul * twinkle;
  vec3 tint = vec3(0.98, 0.95, 0.88);
  if (hCol < 0.36) tint = vec3(1.0, 0.86, 0.60);
  else if (hCol > 0.68) tint = vec3(0.74, 0.88, 1.0);
  return tint * intensity;
}

float aaLine(float distWorld, float halfW, float pxW) {
  return 1.0 - smoothstep(max(0.0, halfW - pxW * 0.6), halfW + pxW * 0.95, distWorld);
}

void main() {
  vec2 safeView = max(uViewSize, vec2(1.0));
  vec2 localPx = vec2(vUv.x, 1.0 - vUv.y) * safeView;
  float safeScale = max(uScale, 0.01);
  vec2 wp = (localPx - safeView * 0.5) / safeScale + uCenter;
  float motion = 1.0 - clamp(uReducedMotion, 0.0, 1.0);
  bool cb = uColorblind > 0.5;

  // Rich midnight-indigo celestial obsidian backdrop matching oracle dao_do_sky.gdshader.
  vec2 cuv = (vUv - 0.5) * vec2(1.65, 1.85);
  float vr = length(cuv);
  vec3 col = mix(vec3(0.051, 0.080, 0.141), vec3(0.027, 0.043, 0.082), smoothstep(0.0, 0.58, vr));
  col = mix(col, vec3(0.012, 0.020, 0.039), smoothstep(0.48, 1.18, vr));

  float drift = uTime * 0.014 * motion;
  vec2 np = wp * 0.018;
  vec2 warp = vec2(fbm(np + vec2(drift, -drift * 0.6)), fbm(np + vec2(5.2, 1.3) + vec2(-drift * 0.5, drift * 0.7)));
  float wisp = fbm(np * 1.45 + (warp - 0.5) * 1.4);
  float cloudMod = mix(0.56, 1.40, smoothstep(0.18, 0.82, wisp));

  vec3 fireTint = cb ? vec3(0.90, 0.62, 0.00) : vec3(0.88, 0.34, 0.23);
  vec3 woodTint = cb ? vec3(0.34, 0.71, 0.91) : vec3(0.29, 0.70, 0.42);
  float spread = 1.30;

  float voidMask = 0.0;
  float gateF = clamp(uGateOpen, 0.0, 1.0);
  if (uIsWayMode < 0.5) {
    vec3 neb = vec3(0.0);
    neb += nebulaContrib(wp, vec2(0.0, 54.0) * spread, 62.0, fireTint, 0.12, cloudMod);
    neb += nebulaContrib(wp, vec2(54.0, 18.0) * spread, 60.0, vec3(0.76, 0.57, 0.28), 0.11, cloudMod);
    neb += nebulaContrib(wp, vec2(32.0, -44.0) * spread, 60.0, vec3(0.85, 0.73, 0.34), 0.11, cloudMod);
    neb += nebulaContrib(wp, vec2(-34.0, -47.0) * spread, 60.0, vec3(0.26, 0.54, 0.88), 0.12, cloudMod);
    neb += nebulaContrib(wp, vec2(-53.0, 16.0) * spread, 62.0, woodTint, 0.11, cloudMod);
    neb += nebulaContrib(wp, vec2(0.0, 122.0) * spread, 50.0, vec3(0.95, 0.84, 0.41), 0.12, cloudMod);
    neb += nebulaContrib(wp, vec2(0.0, -106.0) * spread, 52.0, vec3(0.45, 0.47, 0.75), 0.12, cloudMod);
    neb += nebulaContrib(wp, vec2(-120.0, -37.0) * spread, 50.0, vec3(0.64, 0.45, 0.91), 0.12, cloudMod);
    col += neb;

    float rWorld = length(wp);
    // Keep Chaos ink-void well strictly inside Wu Xing start orbit (r = 27.0 * spread = 35.1; RC17-7B-02).
    voidMask = 1.0 - smoothstep(19.0 * spread, 26.5 * spread, rWorld);
    if (voidMask > 0.001) {
      // Ported v1 ink_turb & mist_ring inside the Chaos ink-void well (RC07-P3-13).
      float inkTurb = fbm(wp * 0.048 + (warp - 0.5) * 1.15 - vec2(drift * 0.8, drift * 0.5));
      float wellDepth = mix(0.82, 0.50, gateF) * voidMask * mix(0.82, 1.0, inkTurb);
      col = mix(col, vec3(0.008, 0.012, 0.027), clamp(wellDepth, 0.0, 0.90));
      float mistRing = smoothstep(0.38, 0.78, wisp)
        * (1.0 - smoothstep(16.0 * spread, 26.5 * spread, rWorld))
        * smoothstep(5.5 * spread, 16.0 * spread, rWorld);
      col += vec3(0.56, 0.63, 0.75) * (mistRing * mix(0.042, 0.032, gateF));
    }

    float pxW = 1.0 / safeScale;
    float ringFade = 1.0 - smoothstep(65.0, 125.0, safeScale);
    if (ringFade > 0.005) {
      float halfW = 0.55 * pxW;
      float thinW = 0.42 * pxW;
      float tau = 6.2831853;
      float sealOuter = aaLine(abs(rWorld - 31.8 * spread), halfW * 1.15, pxW) * 0.145;
      float sealInner = aaLine(abs(rWorld - 30.85 * spread), thinW, pxW) * 0.085;
      float angBagua = atan(wp.y, wp.x);
      float arc8 = abs(fract(angBagua * 8.0 / tau + 0.5) - 0.5) * (tau / 8.0) * max(rWorld, 0.001);
      float arc24 = abs(fract(angBagua * 24.0 / tau + 0.5) - 0.5) * (tau / 24.0) * max(rWorld, 0.001);
      float bandSeal = 1.0 - smoothstep(1.35, 1.75, abs(rWorld - 31.32 * spread));
      float bandSealMin = 1.0 - smoothstep(0.45, 0.72, abs(rWorld - 31.32 * spread));
      float sealTicks = max(aaLine(arc8, halfW * 1.05, pxW) * bandSeal * 0.14, aaLine(arc24, thinW, pxW) * bandSealMin * 0.08);
      float sealA = clamp(max(max(sealOuter, sealInner), sealTicks), 0.0, 0.18) * mix(1.0, 0.52, gateF) * ringFade;
      col = mix(col, vec3(0.76, 0.74, 0.68), sealA);

      // Exact v1 antique-brass orbital astrolabe rings (68, 94/95.8, 132) + 60 fine degree ticks.
      float rA = max(
        aaLine(abs(rWorld - 68.0 * spread), halfW, pxW) * 0.115,
        aaLine(abs(rWorld - 94.0 * spread), halfW, pxW) * 0.115
      );
      float ringAll = max(rA, aaLine(abs(rWorld - 95.8 * spread), thinW, pxW) * 0.042);
      ringAll = max(ringAll, aaLine(abs(rWorld - 132.0 * spread), thinW, pxW) * 0.052);
      float ang = angBagua - 1.5707963;
      float arc5 = abs(fract(ang * 5.0 / tau + 0.5) - 0.5) * (tau / 5.0) * max(rWorld, 0.001);
      float arc60 = abs(fract(ang * 60.0 / tau + 0.5) - 0.5) * (tau / 60.0) * max(rWorld, 0.001);
      float band68Maj = 1.0 - smoothstep(2.1, 2.5, abs(rWorld - 68.0 * spread));
      float band94Maj = 1.0 - smoothstep(2.2, 2.6, abs(rWorld - 94.0 * spread));
      float band68Min = 1.0 - smoothstep(0.85, 1.15, abs(rWorld - 68.0 * spread));
      float band94Min = 1.0 - smoothstep(0.95, 1.25, abs(rWorld - 94.0 * spread));
      ringAll = max(ringAll, aaLine(arc5, halfW, pxW) * max(band68Maj, band94Maj) * 0.11);
      ringAll = max(ringAll, aaLine(arc60, thinW, pxW) * max(band68Min, band94Min) * 0.068);
      float merInner = smoothstep(32.5 * spread, 34.5 * spread, rWorld) * (1.0 - smoothstep(92.0 * spread, 94.0 * spread, rWorld));
      float merOuter = smoothstep(94.0 * spread, 96.0 * spread, rWorld) * (1.0 - smoothstep(138.0 * spread, 152.0 * spread, rWorld));
      ringAll = max(ringAll, aaLine(arc5, thinW, pxW) * max(merInner * 0.055, merOuter * 0.045));
      // Antique brass tint matching v1 dao_do_sky.gdshader (RC507-P3-11).
      col = mix(col, vec3(0.84, 0.64, 0.34), clamp(ringAll * ringFade, 0.0, 0.20));
    }
  } else {
    // 301-Way subtle brass meridian compass pinned in world space (RC507-P3-11).
    float rWorld = length(wp);
    float pxW = 1.0 / safeScale;
    vec2 haloOff = (vUv - 0.5) * 1.9;
    float haloGlow = exp(-dot(haloOff, haloOff) * 1.8) * 0.14;
    col += vec3(0.79, 0.64, 0.35) * haloGlow;
    float ringA = max(
      aaLine(abs(rWorld - 18.0), 0.5 * pxW, pxW) * 0.08,
      aaLine(abs(rWorld - 36.0), 0.5 * pxW, pxW) * 0.05
    );
    col = mix(col, vec3(0.84, 0.64, 0.34), ringA);
  }

  vec2 panPx = uCenter * safeScale;
  float starVeil = 1.0 - voidMask * mix(0.45, 0.22, gateF);
  col += (starLayer(localPx + panPx * 0.03, 38.0, 0.36, 0.95, 0.42, motion, 3.7)
    + starLayer(localPx + panPx * 0.07, 84.0, 0.24, 1.55, 0.68, motion, 19.1)) * starVeil;

  gl_FragColor = vec4(col, 1.0);
}
`;

export interface SkyLayerHandle {
  readonly mesh: THREE.Mesh;
  readonly material: THREE.ShaderMaterial;
}

/** Creates the fullscreen Celestial Astrolabe sky backdrop owned by `scope`. */
export function createSkyLayer(scope: ResourceScope): SkyLayerHandle {
  const geom = scope.createBufferGeometry();
  const positions = new Float32Array([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0]);
  const uvs = new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]);
  geom.setAttribute("position", new THREE.BufferAttribute(positions, 3));
  geom.setAttribute("uv", new THREE.BufferAttribute(uvs, 2));
  geom.setIndex([0, 1, 2, 0, 2, 3]);

  const material = scope.createShaderMaterial({
    vertexShader: SKY_VERT,
    fragmentShader: SKY_FRAG,
    depthTest: false,
    depthWrite: false,
    uniforms: {
      uCenter: { value: new THREE.Vector2(0, 0) },
      uScale: { value: DEFAULT_OPEN_SCALE },
      uViewSize: { value: new THREE.Vector2(1280, 720) },
      uTime: { value: 0 },
      uReducedMotion: { value: 0 },
      uColorblind: { value: 0 },
      uGateOpen: { value: 0 },
      uIsWayMode: { value: 0 },
    },
  });

  const mesh = new THREE.Mesh(geom, material);
  mesh.frustumCulled = false;
  mesh.renderOrder = 0;
  return { mesh, material };
}
