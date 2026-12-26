/**
 * Cluster mastery ring `InstancedMesh` + viewport-culled pool of v1's real
 * hand-painted additive PoE halos (`daodo_halo_*.webp`) for visible Keystones,
 * allocated Notables, committed Mastery clusters, and 301-Way Start/Capstone nodes.
 *
 * Uses one tiny `clusterTex` RGBA `DataTexture`, one shared quad `BufferGeometry`,
 * `THREE.AdditiveBlending`, `#include <colorspace_fragment>`, and lazy
 * 256x256 textures registered solely inside `ResourceScope`.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import {
  ICON_DIAMETER_BY_FRAME,
  resolveClusterHaloUrl,
  resolveNodeHaloUrl,
  resolveWayNodeHaloUrl,
  type DaoHaloCatalog,
  type HaloTextureCache,
} from "./medallion_atlas.js";
import {
  MASTERY_GROUP_RGB,
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_START,
  chooseTextureDims,
  type GraphScenePayload,
  type GraphStateOverlay,
  type WorldRect,
} from "./types.js";

// Kept at 20 so MAX_PAINTED_HALOS (20) + vortex (1) + pulse (1) = 22 <= MAX_CACHED_HALOS (24).
const MAX_PAINTED_HALOS = 20;

const HALO_VERT = /* glsl */ `
attribute vec2 aClusterPos;
attribute float aClusterRadius;
attribute float aClusterIdx;

uniform vec2 uCenter;
uniform float uScale;
uniform vec2 uViewSize;
uniform sampler2D uClusterTex;
uniform vec2 uClusterTexSize;

varying vec2 vLocal;
varying vec4 vMeta;

void main() {
  float ci = floor(aClusterIdx + 0.5);
  float tx = mod(ci, uClusterTexSize.x);
  float ty = floor(ci / uClusterTexSize.x);
  vec4 meta = texture2D(uClusterTex, (vec2(tx, ty) + 0.5) / uClusterTexSize);

  float radPx = max(aClusterRadius * uScale, 6.0);
  vec2 centerPx = (aClusterPos - uCenter) * uScale + uViewSize * 0.5;
  vec2 cornerPx = centerPx + position.xy * radPx;
  vec2 ndc = (cornerPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vLocal = position.xy;
  vMeta = meta;
  gl_Position = vec4(ndc, 0.80, 1.0);
}
`;

const HALO_FRAG = /* glsl */ `
precision highp float;

varying vec2 vLocal;
varying vec4 vMeta;

uniform float uScale;
uniform float uMasteryMode;
uniform vec3 uGroupPalette[19];

vec3 groupColor(float idx) {
  int i = int(floor(idx + 0.5));
  if (i == 0) return uGroupPalette[0];
  if (i == 1) return uGroupPalette[1];
  if (i == 2) return uGroupPalette[2];
  if (i == 3) return uGroupPalette[3];
  if (i == 4) return uGroupPalette[4];
  if (i == 5) return uGroupPalette[5];
  if (i == 6) return uGroupPalette[6];
  if (i == 7) return uGroupPalette[7];
  if (i == 8) return uGroupPalette[8];
  if (i == 9) return uGroupPalette[9];
  if (i == 10) return uGroupPalette[10];
  if (i == 11) return uGroupPalette[11];
  if (i == 12) return uGroupPalette[12];
  if (i == 13) return uGroupPalette[13];
  if (i == 14) return uGroupPalette[14];
  if (i == 15) return uGroupPalette[15];
  if (i == 16) return uGroupPalette[16];
  if (i == 17) return uGroupPalette[17];
  return uGroupPalette[18];
}

void main() {
  float d = length(vLocal);
  if (d > 1.0) discard;

  float stateCode = floor(vMeta.r * 255.0 + 0.5);
  float isHover = step(0.5, mod(floor(vMeta.g * 255.0 + 0.5), 2.0));
  float gIdx = floor(vMeta.b * 255.0 + 0.5);
  float isKeystone = step(0.5, vMeta.a);

  vec3 col = isKeystone > 0.5 ? vec3(0.91, 0.42, 0.24) : groupColor(gIdx);
  float baseAlpha = isKeystone > 0.5 ? 0.055 : 0.032;
  float ringAlpha = 0.0;

  if (stateCode > 2.5) {
    baseAlpha = 0.14;
    ringAlpha = exp(-abs(d - 0.88) * 30.0) * 0.58;
    col = mix(col, vec3(0.98, 0.86, 0.46), 0.48);
  } else if (stateCode > 1.5) {
    baseAlpha = 0.09;
    ringAlpha = exp(-abs(d - 0.88) * 32.0) * (0.28 + uMasteryMode * 0.34);
  } else if (uMasteryMode > 0.5) {
    baseAlpha = 0.015;
  }

  if (isHover > 0.5) {
    baseAlpha = max(baseAlpha, 0.13);
    ringAlpha = max(ringAlpha, exp(-abs(d - 0.88) * 24.0) * 0.72);
  }

  float softDisc = pow(max(1.0 - d, 0.0), 2.4) * baseAlpha;
  float faintRing = exp(-abs(d - 0.88) * 38.0) * (isKeystone > 0.5 ? 0.18 : 0.08);
  float zoomFade = smoothstep(0.6, 2.8, uScale) * (1.0 - 0.55 * smoothstep(22.0, 40.0, uScale) * (stateCode > 1.5 || isHover > 0.5 ? 0.0 : 1.0));
  float a = (softDisc + faintRing + ringAlpha) * zoomFade;
  if (a < 0.01) discard;
  gl_FragColor = vec4(col, clamp(a, 0.0, 0.65));
}
`;

const PAINTED_VERT = /* glsl */ `
uniform vec2 uCenter;
uniform float uScale;
uniform vec2 uViewSize;
uniform vec2 uHaloWorld;
uniform float uHaloRadius;
uniform float uRotation;

varying vec2 vUv;

void main() {
  float radPx = max(uHaloRadius * uScale, 6.0);
  float c = cos(uRotation);
  float s = sin(uRotation);
  vec2 rp = vec2(position.x * c - position.y * s, position.x * s + position.y * c);
  vec2 centerPx = (uHaloWorld - uCenter) * uScale + uViewSize * 0.5;
  vec2 cornerPx = centerPx + rp * radPx;
  vec2 ndc = (cornerPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;
  vUv = position.xy * 0.5 + 0.5;
  gl_Position = vec4(ndc, 0.44, 1.0);
}
`;

const PAINTED_FRAG = /* glsl */ `
precision highp float;

varying vec2 vUv;

uniform sampler2D uHaloTex;
uniform float uAlpha;
uniform float uScale;

float srgbToLin1(float s) {
  float c = clamp(s, 0.0, 1.0);
  return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

void main() {
  // Sampled before any discard so the mipmap derivatives stay defined.
  vec3 art = texture2D(uHaloTex, vUv).rgb;
  float r = length(vUv * 2.0 - 1.0);
  if (r > 1.0) discard;
  float zoomFade = smoothstep(2.0, 9.0, uScale);
  float edgeMask = 1.0 - smoothstep(0.85, 1.0, r);
  // Linearize scalar opacity so <colorspace_fragment> matches v1 sRGB additive blending (RC07-P1-15 / P3-10).
  float k = clamp(uAlpha * zoomFade * edgeMask, 0.0, 1.0);
  vec3 rgb = art * srgbToLin1(k);
  float peak = max(rgb.r, max(rgb.g, rgb.b));
  if (peak < 0.00005) discard;
  gl_FragColor = vec4(rgb, 1.0);
  #include <colorspace_fragment>
}
`;

function setUniformValue<T>(mat: THREE.ShaderMaterial, key: string, value: T): void {
  const u = mat.uniforms[key];
  if (u !== undefined) u.value = value;
}

function setUniformVec2(mat: THREE.ShaderMaterial, key: string, x: number, y: number): void {
  const u = mat.uniforms[key];
  if (u !== undefined && u.value instanceof THREE.Vector2) u.value.set(x, y);
}

interface PaintedCandidate {
  readonly priority: number;
  readonly wx: number;
  readonly wy: number;
  readonly radiusWorld: number;
  readonly alpha: number;
  readonly rot: number;
  readonly url: string;
}

interface PaintedSlot {
  readonly mesh: THREE.Mesh;
  readonly material: THREE.ShaderMaterial;
}

export interface HaloMeshHandle {
  readonly mesh: THREE.InstancedMesh | null;
  readonly material: THREE.ShaderMaterial | null;
  readonly clusterTex: THREE.DataTexture | null;
  readonly paintedGroup: THREE.Group;
  uploadClusters(payload: GraphScenePayload, overlay: GraphStateOverlay): void;
  syncCamera(cx: number, cy: number, scale: number, vw: number, vh: number, masteryMode: boolean): void;
  syncPaintedHalos(
    payload: GraphScenePayload,
    overlay: GraphStateOverlay,
    rect: WorldRect,
    haloCatalog: DaoHaloCatalog | null,
    haloCache: HaloTextureCache | null,
    renderer: THREE.WebGLRenderer | null,
    onLoaded: () => void,
    onSettled?: () => void,
  ): void;
}

/** Creates the cluster mastery indicator mesh + pooled hand-painted additive halo quads. */
export function createHaloMesh(
  scope: ResourceScope,
  payload: GraphScenePayload,
  fallbackTex: THREE.DataTexture,
): HaloMeshHandle {
  const count = payload.clusters.length;
  let clusterMesh: THREE.InstancedMesh | null = null;
  let clusterMat: THREE.ShaderMaterial | null = null;
  let clusterTex: THREE.DataTexture | null = null;
  let clusterBytes: Uint8Array | null = null;

  if (count > 0) {
    const { width, height } = chooseTextureDims(count, 32);
    clusterBytes = new Uint8Array(width * height * 4);
    clusterTex = scope.createDataTexture(
      clusterBytes,
      width,
      height,
      THREE.RGBAFormat,
      THREE.UnsignedByteType,
    );
    clusterTex.magFilter = THREE.NearestFilter;
    clusterTex.minFilter = THREE.NearestFilter;
    clusterTex.flipY = false;
    clusterTex.needsUpdate = true;

    const geom = scope.createBufferGeometry();
    const quad = new Float32Array([
      -1, -1, 0, 1, -1, 0, 1, 1, 0,
      -1, -1, 0, 1, 1, 0, -1, 1, 0,
    ]);
    geom.setAttribute("position", new THREE.BufferAttribute(quad, 3));

    const posBuf = new Float32Array(count * 2);
    const radBuf = new Float32Array(count);
    const idxBuf = new Float32Array(count);
    for (let i = 0; i < count; i += 1) {
      const hull = payload.clusters[i];
      posBuf[i * 2] = hull?.cx ?? 0;
      posBuf[i * 2 + 1] = hull?.cy ?? 0;
      radBuf[i] = Math.max((hull?.radius ?? 4) * 0.48, 2.2);
      idxBuf[i] = i;
    }

    geom.setAttribute("aClusterPos", new THREE.InstancedBufferAttribute(posBuf, 2));
    geom.setAttribute("aClusterRadius", new THREE.InstancedBufferAttribute(radBuf, 1));
    geom.setAttribute("aClusterIdx", new THREE.InstancedBufferAttribute(idxBuf, 1));

    const paletteUniform = MASTERY_GROUP_RGB.map(([r, g, b]) => new THREE.Vector3(r, g, b));
    clusterMat = scope.createShaderMaterial({
      vertexShader: HALO_VERT,
      fragmentShader: HALO_FRAG,
      side: THREE.DoubleSide,
      transparent: true,
      depthTest: false,
      depthWrite: false,
      uniforms: {
        uCenter: { value: new THREE.Vector2(0, 0) },
        uScale: { value: 4.0 },
        uViewSize: { value: new THREE.Vector2(1280, 720) },
        uClusterTex: { value: clusterTex },
        uClusterTexSize: { value: new THREE.Vector2(width, height) },
        uMasteryMode: { value: 0 },
        uGroupPalette: { value: paletteUniform },
      },
    });

    clusterMesh = scope.own(new THREE.InstancedMesh(geom, clusterMat, count));
    clusterMesh.frustumCulled = false;
    clusterMesh.renderOrder = 1;
  }

  // Fixed pool of lightweight additive quads sharing 1 single BufferGeometry.
  const paintedGroup = new THREE.Group();
  const sharedQuad = scope.createBufferGeometry();
  sharedQuad.setAttribute(
    "position",
    new THREE.BufferAttribute(new Float32Array([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0]), 3),
  );
  sharedQuad.setIndex([0, 1, 2, 0, 2, 3]);
  const slots: PaintedSlot[] = [];
  for (let i = 0; i < MAX_PAINTED_HALOS; i += 1) {
    const mat = scope.createShaderMaterial({
      vertexShader: PAINTED_VERT,
      fragmentShader: PAINTED_FRAG,
      side: THREE.DoubleSide,
      transparent: true,
      blending: THREE.AdditiveBlending,
      depthTest: false,
      depthWrite: false,
      uniforms: {
        uCenter: { value: new THREE.Vector2(0, 0) },
        uScale: { value: 36.0 },
        uViewSize: { value: new THREE.Vector2(1280, 720) },
        uHaloWorld: { value: new THREE.Vector2(0, 0) },
        uHaloRadius: { value: 1.5 },
        uRotation: { value: 0 },
        uHaloTex: { value: fallbackTex },
        uAlpha: { value: 0 },
      },
    });
    const m = new THREE.Mesh(sharedQuad, mat);
    m.frustumCulled = false;
    m.visible = false;
    m.renderOrder = 3;
    paintedGroup.add(m);
    slots.push({ mesh: m, material: mat });
  }

  const uploadClusters = (graph: GraphScenePayload, overlay: GraphStateOverlay): void => {
    if (clusterBytes === null || clusterTex === null) return;
    for (let i = 0; i < graph.clusters.length; i += 1) {
      const hull = graph.clusters[i];
      if (hull === undefined) continue;
      let state = 0;
      if (overlay.activeMasteryClusters.has(hull.clusterId)) state = 3;
      else if (overlay.unlockedMasteryClusters.has(hull.clusterId)) state = 2;
      const hover = overlay.hoveredClusterId === hull.clusterId ? 1 : 0;
      const o = i * 4;
      clusterBytes[o] = state;
      clusterBytes[o + 1] = hover;
      clusterBytes[o + 2] = hull.groupIndex % 19;
      clusterBytes[o + 3] = hull.isKeystone ? 255 : 0;
    }
    clusterTex.needsUpdate = true;
  };

  const syncCamera = (
    cx: number,
    cy: number,
    scale: number,
    vw: number,
    vh: number,
    masteryMode: boolean,
  ): void => {
    if (clusterMat !== null) {
      setUniformVec2(clusterMat, "uCenter", cx, cy);
      setUniformValue(clusterMat, "uScale", scale);
      setUniformVec2(clusterMat, "uViewSize", vw, vh);
      setUniformValue(clusterMat, "uMasteryMode", masteryMode ? 1 : 0);
    }
    for (let i = 0; i < slots.length; i += 1) {
      const s = slots[i];
      if (s === undefined) continue;
      setUniformVec2(s.material, "uCenter", cx, cy);
      setUniformValue(s.material, "uScale", scale);
      setUniformVec2(s.material, "uViewSize", vw, vh);
    }
  };

  const syncPaintedHalos = (
    graph: GraphScenePayload,
    overlay: GraphStateOverlay,
    rect: WorldRect,
    haloCatalog: DaoHaloCatalog | null,
    haloCache: HaloTextureCache | null,
    renderer: THREE.WebGLRenderer | null,
    onLoaded: () => void,
    onSettled?: () => void,
  ): void => {
    for (const slot of slots) {
      slot.mesh.visible = false;
      setUniformValue(slot.material, "uHaloTex", fallbackTex);
    }
    if (haloCatalog === null || haloCache === null) return;

    const pad = 5.5;
    const minX = rect.minX - pad;
    const maxX = rect.maxX + pad;
    const minY = rect.minY - pad;
    const maxY = rect.maxY + pad;
    const masteryDim = overlay.masteryMode ? 0.42 : 1.0;
    const candidates: PaintedCandidate[] = [];

    if (graph.mode === "main") {
      // 1. Committed Mastery cluster interior halos.
      const grpMap = overlay.masteryGroupsByCluster;
      if (grpMap !== undefined && overlay.activeMasteryClusters.size > 0) {
        for (const hull of graph.clusters) {
          if (!overlay.activeMasteryClusters.has(hull.clusterId)) continue;
          if (hull.cx < minX || hull.cx > maxX || hull.cy < minY || hull.cy > maxY) continue;
          const gid = grpMap.get(hull.clusterId) ?? "";
          const url = resolveClusterHaloUrl(haloCatalog, gid);
          if (url === null) continue;
          const diam = Math.min(11.5, Math.max(4.2, hull.radius * 1.45));
          candidates.push({
            priority: 0,
            wx: hull.cx,
            wy: hull.cy,
            radiusWorld: diam * 0.5,
            alpha: 0.72 * masteryDim,
            rot: (hull.clusterId % 2 === 0 ? 1 : -1) * 0.2,
            url,
          });
        }
      }
      // 2. Allocated notables/keystones/starts only (matches v1 `dao_do_canvas.gd:4141`).
      for (let i = 0; i < graph.nodeCount; i += 1) {
        const rawId = graph.rawIds[i] ?? -1;
        const kc = graph.kindCodes[i] ?? 0;
        if (kc !== NODE_KIND_NOTABLE && kc !== NODE_KIND_KEYSTONE && kc !== NODE_KIND_START) continue;
        if (rawId === overlay.startId) continue; // Rendered by vortex_mesh.ts.
        const wx = graph.posX[i] ?? 0;
        const wy = graph.posY[i] ?? 0;
        if (wx < minX || wx > maxX || wy < minY || wy > maxY) continue;
        const isOpen = overlay.openIds.has(rawId);
        if (!isOpen) continue;
        const isMajor = kc === NODE_KIND_START || kc === NODE_KIND_KEYSTONE;
        const url = resolveNodeHaloUrl(
          haloCatalog,
          rawId,
          kc,
          graph.areas[i] ?? "exact",
          graph.primaryStats?.[i] || null,
        );
        if (url === null) continue;
        const baseD =
          kc === NODE_KIND_START
            ? (ICON_DIAMETER_BY_FRAME["start"] ?? 1.79)
            : kc === NODE_KIND_KEYSTONE
              ? (ICON_DIAMETER_BY_FRAME["keystone"] ?? 1.62)
              : (ICON_DIAMETER_BY_FRAME["notable"] ?? 1.02);
        candidates.push({
          priority: isMajor ? 1 : 2,
          wx,
          wy,
          radiusWorld: baseD * (isMajor ? 3.05 : 2.05) * 0.5,
          alpha: (isMajor ? 0.92 : 0.85) * masteryDim,
          rot: ((i % 7) - 3) * 0.14,
          url,
        });
      }
    } else if (graph.wayMeta !== undefined) {
      // 301-Way: active Way Start + visible Capstones use real hand-painted additive halos.
      for (let i = 0; i < graph.nodeCount; i += 1) {
        const kc = graph.kindCodes[i] ?? 0;
        if (kc !== NODE_KIND_START && kc !== NODE_KIND_KEYSTONE) continue;
        const wx = graph.posX[i] ?? 0;
        const wy = graph.posY[i] ?? 0;
        if (wx < minX || wx > maxX || wy < minY || wy > maxY) continue;
        const url = resolveWayNodeHaloUrl(haloCatalog, graph.wayMeta, kc);
        if (url === null) continue;
        const isStart = kc === NODE_KIND_START;
        const baseD = isStart
          ? (ICON_DIAMETER_BY_FRAME["start"] ?? 1.79)
          : (ICON_DIAMETER_BY_FRAME["keystone"] ?? 1.62);
        candidates.push({
          priority: isStart ? 0 : 2,
          wx,
          wy,
          radiusWorld: baseD * (isStart ? 3.05 : 2.55) * 0.5,
          alpha: isStart ? 0.84 : 0.50,
          rot: (i % 5) * 0.22,
          url,
        });
      }
    }

    candidates.sort((a, b) => a.priority - b.priority);
    const limit = Math.min(candidates.length, MAX_PAINTED_HALOS);
    haloCache.pin("painted", candidates.slice(0, limit).map((c) => c.url));
    const requestedUrls = new Set<string>();
    for (let i = 0; i < limit; i += 1) {
      const c = candidates[i];
      if (c === undefined) continue;
      const tex = haloCache.get(c.url);
      if (tex === null) {
        if (!requestedUrls.has(c.url)) {
          requestedUrls.add(c.url);
          haloCache.request(c.url, renderer, onLoaded, onSettled);
        }
        continue;
      }
      const slot = slots[i];
      if (slot === undefined) continue;
      slot.mesh.visible = true;
      setUniformVec2(slot.material, "uHaloWorld", c.wx, c.wy);
      setUniformValue(slot.material, "uHaloRadius", c.radiusWorld);
      setUniformValue(slot.material, "uRotation", c.rot);
      setUniformValue(slot.material, "uHaloTex", tex);
      setUniformValue(slot.material, "uAlpha", c.alpha);
    }
  };

  return {
    mesh: clusterMesh,
    material: clusterMat,
    clusterTex,
    paintedGroup,
    uploadClusters,
    syncCamera,
    syncPaintedHalos,
  };
}
