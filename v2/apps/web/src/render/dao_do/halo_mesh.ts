/**
 * Cluster mastery ring `InstancedMesh` + viewport-culled pool of v1's real
 * hand-painted additive PoE halos (`daodo_halo_*.webp`) for visible Keystones,
 * allocated Notables, committed Mastery clusters, and 301-Way Start/Capstone nodes.
 *
 * Uses one tiny `clusterTex` RGBA `DataTexture`, one shared quad `BufferGeometry`,
 * `THREE.AdditiveBlending`, `#include <colorspace_fragment>`, and native 512x512
 * textures registered solely inside `ResourceScope`.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { resolveClusterGroupIndex } from "./cluster_domains.js";
import {
  KEYSTONE_HALO_RADIUS_V1,
  NOTABLE_HALO_RADIUS_V1,
  START_HALO_RADIUS_V1,
  clusterVisualRadiusWorld,
  computeClusterAnimParams,
  computeNodeAnimParams,
  computeWayAnimParams,
  evalHaloAlpha,
  evalHaloRotation,
  type HaloAnimParams,
} from "./halo_anim_helpers.js";
import {
  resolveClusterHaloUrl,
  resolveNodeHaloUrl,
  resolveWayNodeHaloUrl,
  type DaoHaloCatalog,
  type HaloTextureCache,
} from "./medallion_atlas.js";
import {
  CB_MASTERY_ACCENTS,
  DEFAULT_OPEN_SCALE,
  MASTERY_GROUP_RGB,
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_START,
  chooseTextureDims,
  type GraphScenePayload,
  type GraphStateOverlay,
  type WorldRect,
} from "./types.js";

/** Ring centre-line as a fraction of the cluster quad; the quad is scaled so the ring lands on the sigil radius. */
export const CLUSTER_RING_AT = 0.88;

/** 36 painted slots + Start Vortex (1) + Awakening Pulse (1) = 38 <= MAX_CACHED_HALOS (38). */
export const MAX_PAINTED_HALOS = 36;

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
  if (i == 18) return uGroupPalette[18];
  return vec3(0.94, 0.82, 0.48);
}

void main() {
  float d = length(vLocal);
  if (d > 1.0) discard;

  float stateCode = floor(vMeta.r * 255.0 + 0.5);
  float isHover = step(0.5, mod(floor(vMeta.g * 255.0 + 0.5), 2.0));
  float gIdx = floor(vMeta.b * 255.0 + 0.5);
  float isKeystone = step(0.5, vMeta.a);

  // Outside Mastery Mode only clusters the player has reached (unlocked or committed) keep a halo.
  if (uMasteryMode < 0.5 && stateCode < 1.5) discard;

  vec3 goldTint = vec3(0.94, 0.82, 0.48);
  vec3 rawCol = isKeystone > 0.5 ? vec3(0.91, 0.54, 0.30) : groupColor(gIdx);
  vec3 col = mix(rawCol, goldTint, 0.36);
  float baseAlpha = isKeystone > 0.5 ? 0.045 : 0.020;
  float ringAlpha = 0.0;

  if (stateCode > 2.5) {
    baseAlpha = 0.11;
    ringAlpha = exp(-abs(d - 0.88) * 32.0) * 0.44;
    col = mix(rawCol, goldTint, 0.42);
  } else if (stateCode > 1.5) {
    // Unlocked but uncommitted: full strength while choosing in Mastery Mode, a soft reminder otherwise.
    float quiet = uMasteryMode > 0.5 ? 1.0 : 0.62;
    baseAlpha = 0.10 * quiet;
    ringAlpha = exp(-abs(d - 0.88) * 32.0) * 0.42 * quiet;
    col = mix(rawCol, goldTint, 0.30);
  } else {
    baseAlpha = 0.015;
  }

  if (isHover > 0.5) {
    baseAlpha = max(baseAlpha, 0.11);
    ringAlpha = max(ringAlpha, exp(-abs(d - 0.88) * 26.0) * 0.58);
    col = mix(col, goldTint, 0.55);
  }

  float softDisc = pow(max(1.0 - d, 0.0), 2.4) * baseAlpha;
  float faintRing = exp(-abs(d - 0.88) * 38.0) * (uMasteryMode > 0.5 ? (isKeystone > 0.5 ? 0.14 : 0.06) : 0.0);
  float zoomFade = smoothstep(0.6, 2.8, uScale) * (1.0 - 0.55 * smoothstep(22.0, 40.0, uScale) * (stateCode > 1.5 || isHover > 0.5 ? 0.0 : 1.0));
  float a = (softDisc + faintRing + ringAlpha) * zoomFade;
  if (a < 0.01) discard;
  gl_FragColor = vec4(col, clamp(a, 0.0, 0.55));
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
  readonly anim: HaloAnimParams;
  readonly url: string;
}

interface PaintedSlot {
  readonly mesh: THREE.Mesh;
  readonly material: THREE.ShaderMaterial;
  anim: HaloAnimParams | null;
}

export interface HaloMeshHandle {
  readonly mesh: THREE.InstancedMesh | null;
  readonly material: THREE.ShaderMaterial | null;
  readonly clusterTex: THREE.DataTexture | null;
  readonly paintedGroup: THREE.Group;
  uploadClusters(payload: GraphScenePayload, overlay: GraphStateOverlay): void;
  syncCamera(cx: number, cy: number, scale: number, vw: number, vh: number, masteryMode: boolean): void;
  updateAnimation(timeSec: number, reducedMotion: boolean): void;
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
  const paletteUniform = MASTERY_GROUP_RGB.map(([r, g, b]) => new THREE.Vector3(r, g, b));
  let clusterMesh: THREE.InstancedMesh | null = null;
  let clusterMat: THREE.ShaderMaterial | null = null;
  let clusterTex: THREE.DataTexture | null = null;
  let clusterBytes: Uint8Array | null = null;

  if (count > 0) {
    const { width, height } = chooseTextureDims(count, 32);
    clusterBytes = new Uint8Array(width * height * 4);
    clusterTex = scope.createDataTexture(clusterBytes, width, height, THREE.RGBAFormat, THREE.UnsignedByteType);
    clusterTex.magFilter = THREE.NearestFilter; clusterTex.minFilter = THREE.NearestFilter;
    clusterTex.flipY = false; clusterTex.needsUpdate = true;

    const geom = scope.createBufferGeometry();
    geom.setAttribute("position", new THREE.BufferAttribute(new Float32Array([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, -1, 0, 1, 1, 0, -1, 1, 0]), 3));

    const posBuf = new Float32Array(count * 2), radBuf = new Float32Array(count), idxBuf = new Float32Array(count);
    for (let i = 0; i < count; i += 1) {
      const hull = payload.clusters[i];
      posBuf[i * 2] = hull?.cx ?? 0; posBuf[i * 2 + 1] = hull?.cy ?? 0;
      radBuf[i] = clusterVisualRadiusWorld(hull?.radius ?? 0) / CLUSTER_RING_AT; idxBuf[i] = i;
    }
    geom.setAttribute("aClusterPos", new THREE.InstancedBufferAttribute(posBuf, 2));
    geom.setAttribute("aClusterRadius", new THREE.InstancedBufferAttribute(radBuf, 1));
    geom.setAttribute("aClusterIdx", new THREE.InstancedBufferAttribute(idxBuf, 1));

    clusterMat = scope.createShaderMaterial({
      vertexShader: HALO_VERT, fragmentShader: HALO_FRAG,
      side: THREE.DoubleSide, transparent: true, depthTest: false, depthWrite: false,
      uniforms: {
        uCenter: { value: new THREE.Vector2(0, 0) }, uScale: { value: 4.0 },
        uViewSize: { value: new THREE.Vector2(1280, 720) }, uClusterTex: { value: clusterTex },
        uClusterTexSize: { value: new THREE.Vector2(width, height) }, uMasteryMode: { value: 0 },
        uGroupPalette: { value: paletteUniform },
      },
    });
    clusterMesh = scope.own(new THREE.InstancedMesh(geom, clusterMat, count));
    clusterMesh.frustumCulled = false; clusterMesh.renderOrder = 1;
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
        uScale: { value: DEFAULT_OPEN_SCALE },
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
    slots.push({ mesh: m, material: mat, anim: null });
  }
  let lastTimeSec = 0;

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
      clusterBytes[o + 2] = resolveClusterGroupIndex(hull, overlay.masteryGroupsByCluster);
      clusterBytes[o + 3] = hull.isKeystone ? 255 : 0;
    }
    clusterTex.needsUpdate = true;
    MASTERY_GROUP_RGB.forEach((accent, i) => {
      const [r, g, b] = overlay.colorblind ? (CB_MASTERY_ACCENTS.get(i) ?? accent) : accent;
      paletteUniform[i]?.set(r, g, b);
    });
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

  const updateAnimation = (timeSec: number, reducedMotion: boolean): void => {
    lastTimeSec = reducedMotion ? 0 : timeSec;
    for (let i = 0; i < slots.length; i += 1) {
      const slot = slots[i];
      if (slot === undefined || !slot.mesh.visible || slot.anim === null) continue;
      setUniformValue(slot.material, "uRotation", evalHaloRotation(slot.anim, lastTimeSec, reducedMotion));
      setUniformValue(slot.material, "uAlpha", evalHaloAlpha(slot.anim, lastTimeSec, reducedMotion));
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
      slot.anim = null;
      setUniformValue(slot.material, "uHaloTex", fallbackTex);
    }
    if (haloCatalog === null || haloCache === null) return;

    const pad = 6.5;
    const minX = rect.minX - pad;
    const maxX = rect.maxX + pad;
    const minY = rect.minY - pad;
    const maxY = rect.maxY + pad;
    const masteryDim = overlay.masteryMode ? 0.42 : 1.0;
    const candidates: PaintedCandidate[] = [];

    if (graph.mode === "main") {
      // 1. Committed Mastery cluster interior halos (`±0.09 rad/s`, `0.69 ± 0.07` breath).
      const grpMap = overlay.masteryGroupsByCluster;
      if (grpMap !== undefined && overlay.activeMasteryClusters.size > 0) {
        for (const hull of graph.clusters) {
          if (!overlay.activeMasteryClusters.has(hull.clusterId)) continue;
          if (hull.cx < minX || hull.cx > maxX || hull.cy < minY || hull.cy > maxY) continue;
          const url = resolveClusterHaloUrl(haloCatalog, grpMap.get(hull.clusterId) ?? "");
          if (url === null) continue;
          const dim = overlay.masteryMode && overlay.hoveredClusterId === hull.clusterId ? 1.0 : masteryDim;
          candidates.push({
            priority: 0,
            wx: hull.cx,
            wy: hull.cy,
            radiusWorld: clusterVisualRadiusWorld(hull.radius),
            anim: computeClusterAnimParams(hull.clusterId, dim),
            url,
          });
        }
      }
      // 2. Allocated notables/keystones/starts only (matches v1 `dao_do_canvas.gd:4141`).
      for (let i = 0; i < graph.nodeCount; i += 1) {
        const rawId = graph.rawIds[i] ?? -1;
        const kc = graph.kindCodes[i] ?? 0;
        if (kc !== NODE_KIND_NOTABLE && kc !== NODE_KIND_KEYSTONE && kc !== NODE_KIND_START) continue;
        if (rawId === overlay.startId || !overlay.openIds.has(rawId)) continue;
        const wx = graph.posX[i] ?? 0;
        const wy = graph.posY[i] ?? 0;
        if (wx < minX || wx > maxX || wy < minY || wy > maxY) continue;
        const area = graph.areas[i] ?? "exact";
        const url = resolveNodeHaloUrl(haloCatalog, rawId, kc, area, graph.primaryStats?.[i] || null);
        if (url === null) continue;
        const isMajor = kc === NODE_KIND_START || kc === NODE_KIND_KEYSTONE;
        const radiusWorld =
          kc === NODE_KIND_START
            ? START_HALO_RADIUS_V1
            : kc === NODE_KIND_KEYSTONE
              ? KEYSTONE_HALO_RADIUS_V1
              : NOTABLE_HALO_RADIUS_V1;
        candidates.push({
          priority: isMajor ? 1 : 2,
          wx,
          wy,
          radiusWorld,
          anim: computeNodeAnimParams(i, isMajor, area, masteryDim),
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
        candidates.push({
          priority: isStart ? 0 : 2,
          wx,
          wy,
          radiusWorld: isStart ? START_HALO_RADIUS_V1 : KEYSTONE_HALO_RADIUS_V1 * 0.85,
          anim: computeWayAnimParams(i, isStart),
          url,
        });
      }
    }

    candidates.sort((a, b) => a.priority - b.priority);
    const limit = Math.min(candidates.length, MAX_PAINTED_HALOS);
    haloCache.pin("painted", candidates.slice(0, limit).map((c) => c.url));
    const requestedUrls = new Set<string>();
    const t = overlay.reducedMotion ? 0 : lastTimeSec;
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
      slot.anim = c.anim;
      setUniformVec2(slot.material, "uHaloWorld", c.wx, c.wy);
      setUniformValue(slot.material, "uHaloRadius", c.radiusWorld);
      setUniformValue(slot.material, "uRotation", evalHaloRotation(c.anim, t, overlay.reducedMotion));
      setUniformValue(slot.material, "uHaloTex", tex);
      setUniformValue(slot.material, "uAlpha", evalHaloAlpha(c.anim, t, overlay.reducedMotion));
    }
  };

  return {
    mesh: clusterMesh,
    material: clusterMat,
    clusterTex,
    paintedGroup,
    uploadClusters,
    syncCamera,
    updateAnimation,
    syncPaintedHalos,
  };
}
