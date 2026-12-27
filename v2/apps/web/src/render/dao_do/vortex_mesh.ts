/**
 * Hand-painted additive PoE halo renderer for the active Dao Do Start Vortex
 * (`daodo_halo_earth_seal.webp`, `daodo_halo_11_m_metal_blade.webp`,
 * `daodo_halo_water_lotus.webp`, etc. from `assets/data/dao_do_halos.json`)
 * plus a lazy on-demand Awakening Pulse burst (`daodo_halo_60_awakening_pulse.webp`).
 *
 * Uses `THREE.AdditiveBlending`, `#include <colorspace_fragment>`,
 * and owns every geometry/material strictly inside `ResourceScope`.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { MAJOR_HALO_ROT_SPEED, START_HALO_RADIUS_V1 } from "./halo_anim_helpers.js";
import { DEFAULT_OPEN_SCALE } from "./types.js";

const HALO_QUAD_VERT = /* glsl */ `
uniform vec2 uCenter;
uniform float uScale;
uniform vec2 uViewSize;
uniform vec2 uHaloWorld;
uniform float uHaloRadius;
uniform float uRotation;

varying vec2 vUv;

void main() {
  float radPx = max(uHaloRadius * uScale, 16.0);
  float c = cos(uRotation);
  float s = sin(uRotation);
  vec2 rotPos = vec2(
    position.x * c - position.y * s,
    position.x * s + position.y * c
  );
  vec2 centerPx = (uHaloWorld - uCenter) * uScale + uViewSize * 0.5;
  vec2 cornerPx = centerPx + rotPos * radPx;
  vec2 ndc = (cornerPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vUv = position.xy * 0.5 + 0.5;
  gl_Position = vec4(ndc, 0.42, 1.0);
}
`;

const HALO_QUAD_FRAG = /* glsl */ `
precision highp float;

varying vec2 vUv;

uniform sampler2D uHaloTex;
uniform float uHasTex;
uniform float uAlpha;
uniform float uGain;
uniform float uOuterRim;
uniform float uScale;

float srgbToLin1(float s) {
  float c = clamp(s, 0.0, 1.0);
  return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

vec3 srgbToLin3(vec3 srgb) {
  vec3 c = clamp(srgb, vec3(0.0), vec3(1.0));
  return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void main() {
  // Sampled before any discard so the mipmap derivatives stay defined.
  vec3 rgb = texture2D(uHaloTex, vUv).rgb;
  vec2 p = vUv * 2.0 - 1.0;
  float r = length(p);
  if (r > 1.0) discard;

  float zoomFade = smoothstep(1.2, 6.0, uScale);
  if (uHasTex < 0.5) {
    // Subtle calm ring while the real painted WebP halo streams on frame 0 (RC07-P3-12).
    float ring = clamp(exp(-abs(r - 0.52) * 18.0) * 0.22 * zoomFade * uAlpha, 0.0, 1.0);
    if (ring < 0.01) discard;
    gl_FragColor = vec4(srgbToLin3(vec3(0.42, 0.52, 0.72)) * srgbToLin1(ring), 1.0);
    #include <colorspace_fragment>
    return;
  }

  float edgeMask = 1.0 - smoothstep(0.86, 1.0, r);
  // Factor uGain outside the [0, 1] clamp and linearize cleanly (RC07-P1-15 / P3-10 / P3-12).
  float baseStrength = clamp(uAlpha * zoomFade * edgeMask, 0.0, 1.0);
  float gainLin = pow(max(uGain, 0.0), 2.2);
  vec3 outCol = rgb * (srgbToLin1(baseStrength) * gainLin);
  // Delicate luminous cyan-gold celestial starlight outer framing matching v1/03_dao_do.png (RC17-7B-02).
  if (uOuterRim > 0.5) {
    float angMix = r > 0.001 ? 0.5 + 0.5 * sin(atan(p.y, p.x) * 3.0) : 0.5;
    float rimRing = exp(-abs(r - 0.74) * 26.0) * 0.16 + exp(-abs(r - 0.81) * 44.0) * 0.06;
    float rimStrength = clamp(rimRing * zoomFade * edgeMask, 0.0, 0.22);
    vec3 rimSrgb = mix(vec3(0.66, 0.86, 0.98), vec3(0.98, 0.88, 0.58), angMix);
    outCol += srgbToLin3(rimSrgb) * srgbToLin1(rimStrength);
  }
  float peak = max(outCol.r, max(outCol.g, outCol.b));
  if (peak < 0.00005) discard;
  gl_FragColor = vec4(outCol, 1.0);
  #include <colorspace_fragment>
}
`;

function setVortexUniform<T>(mat: THREE.ShaderMaterial, key: string, value: T): void {
  const u = mat.uniforms[key];
  if (u !== undefined) u.value = value;
}

function setVortexVec2(mat: THREE.ShaderMaterial, key: string, x: number, y: number): void {
  const u = mat.uniforms[key];
  if (u !== undefined && u.value instanceof THREE.Vector2) u.value.set(x, y);
}

/** Exact v1 Start halo radius (`max(1.79, 0.74 * 2 * VISUAL_SPREAD) * 3.0 * 0.5 = 2.886`). */
export const START_HALO_RADIUS_WORLD = START_HALO_RADIUS_V1;

export interface VortexMeshHandle {
  readonly mesh: THREE.Mesh;
  readonly material: THREE.ShaderMaterial;
  readonly pulseMesh: THREE.Mesh;
  readonly pulseMaterial: THREE.ShaderMaterial;
  readonly activeHaloUrl: () => string | null;
  setAnchor(
    worldX: number,
    worldY: number,
    haloUrl: string | null,
    haloTex: THREE.Texture | null,
    visible: boolean,
  ): void;
  setHaloTexture(url: string, tex: THREE.Texture | null): void;
  updateAnimation(timeSec: number, reducedMotion: boolean, startIdx: number): void;
  showPulse(
    worldX: number,
    worldY: number,
    radiusWorld: number,
    alpha: number,
    rotation: number,
    tex: THREE.Texture | null,
  ): void;
  hidePulse(): void;
}

function createHaloQuadGeometry(scope: ResourceScope): THREE.BufferGeometry {
  const geom = scope.createBufferGeometry();
  const quad = new Float32Array([
    -1, -1, 0,
     1, -1, 0,
     1,  1, 0,
    -1,  1, 0,
  ]);
  geom.setAttribute("position", new THREE.BufferAttribute(quad, 3));
  geom.setIndex([0, 1, 2, 0, 2, 3]);
  return geom;
}

function createAdditiveHaloMaterial(
  scope: ResourceScope,
  fallbackTex: THREE.DataTexture,
  radiusWorld: number,
  alpha: number,
  gain: number,
  outerRim: number,
): THREE.ShaderMaterial {
  return scope.createShaderMaterial({
    vertexShader: HALO_QUAD_VERT,
    fragmentShader: HALO_QUAD_FRAG,
    side: THREE.DoubleSide,
    transparent: true,
    blending: THREE.AdditiveBlending,
    depthTest: false,
    depthWrite: false,
    uniforms: {
      uCenter: { value: new THREE.Vector2(0, 0) },
      uScale: { value: DEFAULT_OPEN_SCALE },
      uViewSize: { value: new THREE.Vector2(1280, 720) },
      uHaloWorld: { value: new THREE.Vector2(0, 0) },
      uHaloRadius: { value: radiusWorld },
      uRotation: { value: 0 },
      uHaloTex: { value: fallbackTex },
      uHasTex: { value: 0 },
      uAlpha: { value: alpha },
      uGain: { value: gain },
      uOuterRim: { value: outerRim },
    },
  });
}

/** Creates the active Start Vortex painted additive halo + optional Awakening Pulse quad. */
export function createVortexMesh(
  scope: ResourceScope,
  fallbackTex: THREE.DataTexture,
): VortexMeshHandle {
  const geom = createHaloQuadGeometry(scope);
  // uOuterRim = 0.0 removes the synthetic blurry double ring; crisp 512x512 painted vortex only (v1 parity).
  const material = createAdditiveHaloMaterial(scope, fallbackTex, START_HALO_RADIUS_WORLD, 0.86, 1.05, 0.0);
  const mesh = new THREE.Mesh(geom, material);
  mesh.frustumCulled = false;
  mesh.renderOrder = 3;

  const pulseMaterial = createAdditiveHaloMaterial(scope, fallbackTex, 2.2, 0.0, 1.25, 0.0);
  const pulseMesh = new THREE.Mesh(geom, pulseMaterial);
  pulseMesh.frustumCulled = false;
  pulseMesh.visible = false;
  pulseMesh.renderOrder = 5;

  let currentUrl: string | null = null;

  const setAnchor = (
    worldX: number,
    worldY: number,
    haloUrl: string | null,
    haloTex: THREE.Texture | null,
    visible: boolean,
  ): void => {
    currentUrl = haloUrl;
    mesh.visible = visible && haloUrl !== null;
    const anchor = material.uniforms["uHaloWorld"];
    if (anchor !== undefined) {
      (anchor.value as THREE.Vector2).set(worldX, worldY);
    }
    const uTex = material.uniforms["uHaloTex"];
    const uHas = material.uniforms["uHasTex"];
    if (uTex !== undefined) uTex.value = haloTex ?? fallbackTex;
    if (uHas !== undefined) uHas.value = haloTex !== null ? 1 : 0;
  };

  const setHaloTexture = (url: string, tex: THREE.Texture | null): void => {
    if (currentUrl !== url) return;
    const uTex = material.uniforms["uHaloTex"];
    const uHas = material.uniforms["uHasTex"];
    if (uTex !== undefined) uTex.value = tex ?? fallbackTex;
    if (uHas !== undefined) uHas.value = tex !== null ? 1 : 0;
  };

  const showPulse = (
    worldX: number,
    worldY: number,
    radiusWorld: number,
    alpha: number,
    rotation: number,
    tex: THREE.Texture | null,
  ): void => {
    pulseMesh.visible = tex !== null && alpha > 0.01;
    if (!pulseMesh.visible) return;
    setVortexVec2(pulseMaterial, "uHaloWorld", worldX, worldY);
    setVortexUniform(pulseMaterial, "uHaloRadius", radiusWorld);
    setVortexUniform(pulseMaterial, "uAlpha", alpha);
    setVortexUniform(pulseMaterial, "uRotation", rotation);
    setVortexUniform(pulseMaterial, "uHaloTex", tex);
    setVortexUniform(pulseMaterial, "uHasTex", 1);
  };

  const hidePulse = (): void => {
    pulseMesh.visible = false;
    setVortexUniform(pulseMaterial, "uHaloTex", fallbackTex);
    setVortexUniform(pulseMaterial, "uHasTex", 0);
  };

  const updateAnimation = (timeSec: number, reducedMotion: boolean, startIdx: number): void => {
    const dir = startIdx % 2 === 0 ? 1 : -1;
    const rot = reducedMotion ? 0 : timeSec * MAJOR_HALO_ROT_SPEED * dir;
    const breath = reducedMotion ? 0 : 0.05 * Math.sin(timeSec * 1.45 + startIdx * 1.13);
    setVortexUniform(material, "uRotation", rot);
    setVortexUniform(material, "uAlpha", Math.min(0.96, Math.max(0.25, 0.86 + breath)));
  };

  return {
    mesh,
    material,
    pulseMesh,
    pulseMaterial,
    activeHaloUrl: () => currentUrl,
    setAnchor,
    setHaloTexture,
    updateAnimation,
    showPulse,
    hidePulse,
  };
}
