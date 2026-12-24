/**
 * Single `InstancedMesh` renderer for all 8,066 Dao Do v5 nodes (and any 301-Way graph).
 *
 * Uses one RGBA `DataTexture` (`stateTex`) holding allocation state, filter/hover/select
 * flags, area palette index, and route preview highlight for `< 0.5 ms` state uploads
 * with zero geometry rebuilds. Zero bare `new THREE.*` GPU allocations, zero `#hex`.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import {
  AREA_PALETTE_RGB,
  CB_FIRE_RGB,
  CB_WOOD_RGB,
  NODE_FLAG_GATED,
  NODE_FLAG_HAS_CAP,
  NODE_FLAG_HAS_EFFECT,
  NODE_HI_CAP,
  NODE_HI_DIM,
  NODE_HI_EFFECT,
  NODE_HI_GATED,
  NODE_HI_HOVER,
  NODE_HI_MASTERY_CLUSTER,
  NODE_HI_MATCH,
  NODE_HI_SELECTED,
  NODE_STATE_FRONTIER,
  NODE_STATE_OPEN,
  NODE_STATE_PLANNED,
  NODE_STATE_START_OPEN,
  NODE_STATE_UNALLOCATED,
  chooseTextureDims,
  nodeWorldRadius,
  type GraphScenePayload,
  type GraphStateOverlay,
} from "./types.js";

const NODE_VERT = /* glsl */ `
attribute vec2 aNodePos;
attribute float aNodeRadius;
attribute float aNodeKind;
attribute float aNodeIndex;

uniform vec2 uCenter;
uniform float uScale;
uniform vec2 uViewSize;
uniform sampler2D uStateTex;
uniform vec2 uStateTexSize;

varying vec2 vLocal;
varying float vKind;
varying vec4 vState;
varying float vRadiusPx;

void main() {
  float idx = floor(aNodeIndex + 0.5);
  float tx = mod(idx, uStateTexSize.x);
  float ty = floor(idx / uStateTexSize.x);
  vec2 suv = (vec2(tx, ty) + 0.5) / uStateTexSize;
  vec4 st = texture2D(uStateTex, suv);

  float stCode = floor(st.r * 255.0 + 0.5);
  float hiMask = floor(st.g * 255.0 + 0.5);
  float isHover = mod(floor(hiMask / 4.0), 2.0);
  float isSel = mod(floor(hiMask / 8.0), 2.0);
  float isMatch = mod(hiMask, 2.0);

  // Enforce comfortable minimum screen-space size even at full-map zoom.
  float minPx = (aNodeKind >= 3.5) ? 8.0 : (aNodeKind >= 2.5 ? 6.2 : (aNodeKind >= 1.5 ? 4.4 : 2.3));
  float boost = 1.0 + isHover * 0.35 + isSel * 0.25 + isMatch * 0.22;
  float radPx = max(aNodeRadius * uScale, minPx) * boost;
  float quadPx = radPx * 2.05;

  vec2 centerPx = (aNodePos - uCenter) * uScale + uViewSize * 0.5;
  vec2 cornerPx = centerPx + position.xy * quadPx;
  vec2 ndc = (cornerPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vLocal = position.xy * 2.05;
  vKind = aNodeKind;
  vState = st;
  vRadiusPx = radPx;

  float z = (stCode >= 2.5 || isHover > 0.5 || isSel > 0.5) ? 0.15 : (aNodeKind >= 1.5 ? 0.25 : 0.35);
  gl_Position = vec4(ndc, z, 1.0);
}
`;

const NODE_FRAG = /* glsl */ `
precision highp float;

varying vec2 vLocal;
varying float vKind;
varying vec4 vState;
varying float vRadiusPx;

uniform float uTime;
uniform float uReducedMotion;
uniform float uColorblind;
uniform vec3 uAreaPalette[11];
uniform vec3 uCbFire;
uniform vec3 uCbWood;

float hasBit(float mask, float bitVal) {
  return step(0.5, mod(floor(mask / bitVal), 2.0));
}

float sdOctagon(vec2 p, float r) {
  vec2 ap = abs(p);
  float d = max(ap.x, ap.y);
  return max(d, (ap.x + ap.y) * 0.70710678) - r;
}

float sdDiamond(vec2 p, float r) {
  return (abs(p.x) + abs(p.y)) * 0.70710678 - r * 0.9;
}

void main() {
  float stCode = floor(vState.r * 255.0 + 0.5);
  float hiMask = floor(vState.g * 255.0 + 0.5);
  float areaIdx = floor(vState.b * 255.0 + 0.5);
  float isRoute = vState.a;

  float isMatch = hasBit(hiMask, 1.0);
  float isDim = hasBit(hiMask, 2.0);
  float isHover = hasBit(hiMask, 4.0);
  float isSel = hasBit(hiMask, 8.0);
  float isGated = hasBit(hiMask, 16.0);
  float isCap = hasBit(hiMask, 32.0);
  float isEffect = hasBit(hiMask, 64.0);
  float isMastery = hasBit(hiMask, 128.0);

  // Pick area tint from uniform palette with Okabe-Ito colorblind swap.
  vec3 areaCol = uAreaPalette[0];
  if (areaIdx > 0.5 && areaIdx < 1.5) areaCol = (uColorblind > 0.5) ? uCbFire : uAreaPalette[1];
  else if (areaIdx < 2.5 && areaIdx > 1.5) areaCol = uAreaPalette[2];
  else if (areaIdx < 3.5 && areaIdx > 2.5) areaCol = uAreaPalette[3];
  else if (areaIdx < 4.5 && areaIdx > 3.5) areaCol = uAreaPalette[4];
  else if (areaIdx < 5.5 && areaIdx > 4.5) areaCol = (uColorblind > 0.5) ? uCbWood : uAreaPalette[5];
  else if (areaIdx < 6.5 && areaIdx > 5.5) areaCol = uAreaPalette[6];
  else if (areaIdx < 7.5 && areaIdx > 6.5) areaCol = uAreaPalette[7];
  else if (areaIdx < 8.5 && areaIdx > 7.5) areaCol = uAreaPalette[8];
  else if (areaIdx < 9.5 && areaIdx > 8.5) areaCol = uAreaPalette[9];
  else if (areaIdx >= 9.5) areaCol = uAreaPalette[10];

  float dist = length(vLocal);
  float sd = dist - 0.90;
  if (vKind >= 2.5 && vKind < 3.5) {
    sd = sdOctagon(vLocal, 0.94);
  } else if (vKind >= 0.5 && vKind < 1.5) {
    sd = sdDiamond(vLocal, 0.85);
  } else if (vKind >= 3.5) {
    // Subtle 8-point compass flare for starting Dao Source nodes.
    float ang = atan(vLocal.y, vLocal.x);
    float flare = 0.92 + 0.14 * cos(ang * 4.0);
    sd = dist - flare;
  }

  float aa = max(1.3 / max(vRadiusPx, 1.5), 0.08);
  float bodyMask = 1.0 - smoothstep(-aa * 0.5, aa, sd);
  float rimOuter = 1.0 - smoothstep(0.0, aa * 1.4, abs(sd));
  float pulse = mix(1.0, 0.86 + 0.14 * sin(uTime * 3.8), 1.0 - clamp(uReducedMotion, 0.0, 1.0));

  // Core fill & brass rim colors by state.
  vec3 fillCol = mix(vec3(0.09, 0.075, 0.065), areaCol * 0.42, 0.62);
  vec3 rimCol = mix(vec3(0.56, 0.46, 0.28), areaCol, 0.35);
  float alpha = bodyMask * 0.92;
  float glowA = 0.0;
  vec3 glowCol = areaCol;

  if (isCap > 0.5) {
    rimCol = mix(rimCol, vec3(0.37, 0.82, 0.71), 0.75);
  }
  if (isGated > 0.5 && stCode < 2.5) {
    fillCol = vec3(0.05, 0.055, 0.09);
    rimCol = vec3(0.76, 0.75, 0.70);
  }
  if (stCode > 0.5 && stCode < 1.5) {
    // Frontier (reachable next step)
    fillCol = mix(areaCol * 0.55, vec3(0.72, 0.55, 0.28), 0.45);
    rimCol = vec3(0.91, 0.85, 0.66);
    glowCol = vec3(0.84, 0.66, 0.35);
    glowA = exp(-max(sd, 0.0) * 3.2) * 0.42;
  } else if (stCode > 1.5 && stCode < 2.5) {
    // Planned
    fillCol = mix(vec3(0.24, 0.56, 0.86), vec3(0.68, 0.88, 1.0), 0.35);
    rimCol = vec3(0.72, 0.92, 1.0);
    glowCol = vec3(0.47, 0.77, 1.0);
    glowA = exp(-max(sd, 0.0) * 2.8) * 0.62;
  } else if (stCode > 2.5) {
    // Open / Start Open
    fillCol = mix(vec3(0.92, 0.73, 0.35), vec3(1.0, 0.95, 0.82), stCode > 3.5 ? 0.65 : 0.30);
    rimCol = vec3(1.0, 0.91, 0.62);
    glowCol = vec3(1.0, 0.76, 0.28);
    glowA = exp(-max(sd, 0.0) * 2.6) * (stCode > 3.5 ? 0.78 : 0.58);
  } else if (vKind >= 2.5) {
    // Keystone unallocated emphasis
    fillCol = mix(areaCol * 0.5, vec3(0.82, 0.35, 0.28), 0.35);
    rimCol = vec3(0.92, 0.76, 0.42);
    glowCol = vec3(0.88, 0.58, 0.30);
    glowA = exp(-max(sd, 0.0) * 3.8) * 0.28;
  } else if (vKind >= 1.5) {
    // Notable unallocated emphasis
    fillCol = mix(areaCol * 0.56, vec3(0.20, 0.14, 0.10), 0.30);
    rimCol = mix(vec3(0.87, 0.70, 0.36), areaCol, 0.35);
    glowCol = areaCol;
    glowA = exp(-max(sd, 0.0) * 4.2) * 0.18;
  }

  if (isEffect > 0.5 && stCode < 2.5) {
    rimCol = mix(rimCol, vec3(0.96, 0.85, 0.55), 0.45);
  }
  if (isRoute > 0.5 && stCode < 2.5) {
    glowCol = vec3(0.45, 0.82, 1.0);
    glowA = max(glowA, exp(-max(sd, 0.0) * 2.6) * 0.72);
    rimCol = vec3(0.75, 0.94, 1.0);
  }
  if (isMatch > 0.5) {
    glowCol = vec3(0.37, 0.82, 0.71);
    glowA = max(glowA, exp(-max(sd, 0.0) * 2.2) * 0.88 * pulse);
    rimCol = vec3(0.61, 0.94, 0.83);
  }
  if (isHover > 0.5 || isSel > 0.5) {
    glowCol = vec3(1.0, 0.91, 0.65);
    glowA = max(glowA, exp(-max(sd, 0.0) * 2.2) * 0.92);
    rimCol = vec3(1.0, 0.96, 0.84);
  }

  // Soft interior highlight so every glyph feels like enameled brass/jade inlay.
  float innerHighlight = exp(-dist * dist * 2.2) * 0.25;
  vec3 outCol = mix(fillCol + innerHighlight * areaCol, rimCol, clamp(rimOuter * 1.15, 0.0, 1.0));
  if (isMastery > 0.5 && vKind >= 1.5 && vKind < 2.5) {
    float crestRing = 1.0 - smoothstep(0.0, aa * 1.2, abs(dist - 0.52));
    outCol = mix(outCol, vec3(0.98, 0.88, 0.52), crestRing * 0.75);
  }

  float dimFactor = isDim > 0.5 ? 0.16 : 1.0;
  vec3 finalCol = mix(glowCol, outCol, bodyMask);
  float finalAlpha = max(alpha, glowA * (1.0 - bodyMask * 0.5)) * dimFactor;
  if (finalAlpha < 0.015) discard;
  gl_FragColor = vec4(finalCol, clamp(finalAlpha, 0.0, 1.0));
}
`;

export interface NodeMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly stateTex: THREE.DataTexture;
  readonly stateBytes: Uint8Array;
  readonly texWidth: number;
  readonly texHeight: number;
  uploadState(
    payload: GraphScenePayload,
    overlay: GraphStateOverlay,
    frontierMask: Uint8Array,
    routeDenseSet: ReadonlySet<number>,
  ): number;
}

/** Creates the single `InstancedMesh` + RGBA `DataTexture` state buffer for all nodes. */
export function createNodeMesh(
  scope: ResourceScope,
  payload: GraphScenePayload,
): NodeMeshHandle {
  const n = Math.max(payload.nodeCount, 1);
  const { width, height } = chooseTextureDims(n, 64);
  const stateBytes = new Uint8Array(width * height * 4);
  const stateTex = scope.createDataTexture(
    stateBytes,
    width,
    height,
    THREE.RGBAFormat,
    THREE.UnsignedByteType,
  );
  stateTex.magFilter = THREE.NearestFilter;
  stateTex.minFilter = THREE.NearestFilter;
  stateTex.flipY = false;
  stateTex.needsUpdate = true;

  const geom = scope.createBufferGeometry();
  const quadPos = new Float32Array([
    -1, -1, 0, 1, -1, 0, 1, 1, 0,
    -1, -1, 0, 1, 1, 0, -1, 1, 0,
  ]);
  geom.setAttribute("position", new THREE.BufferAttribute(quadPos, 3));

  const posBuf = new Float32Array(n * 2);
  const radBuf = new Float32Array(n);
  const kindBuf = new Float32Array(n);
  const idxBuf = new Float32Array(n);
  for (let i = 0; i < payload.nodeCount; i += 1) {
    posBuf[i * 2] = payload.posX[i] ?? 0;
    posBuf[i * 2 + 1] = payload.posY[i] ?? 0;
    const kc = payload.kindCodes[i] ?? 0;
    radBuf[i] = nodeWorldRadius(kc);
    kindBuf[i] = kc;
    idxBuf[i] = i;
  }

  geom.setAttribute("aNodePos", new THREE.InstancedBufferAttribute(posBuf, 2));
  geom.setAttribute("aNodeRadius", new THREE.InstancedBufferAttribute(radBuf, 1));
  geom.setAttribute("aNodeKind", new THREE.InstancedBufferAttribute(kindBuf, 1));
  geom.setAttribute("aNodeIndex", new THREE.InstancedBufferAttribute(idxBuf, 1));

  const paletteUniform = AREA_PALETTE_RGB.map(([r, g, b]) => new THREE.Vector3(r, g, b));
  const material = scope.createShaderMaterial({
    vertexShader: NODE_VERT,
    fragmentShader: NODE_FRAG,
    side: THREE.DoubleSide,
    transparent: true,
    depthTest: false,
    depthWrite: false,
    uniforms: {
      uCenter: { value: new THREE.Vector2(0, 0) },
      uScale: { value: 4.0 },
      uViewSize: { value: new THREE.Vector2(1280, 720) },
      uStateTex: { value: stateTex },
      uStateTexSize: { value: new THREE.Vector2(width, height) },
      uTime: { value: 0 },
      uReducedMotion: { value: 0 },
      uColorblind: { value: 0 },
      uAreaPalette: { value: paletteUniform },
      uCbFire: { value: new THREE.Vector3(CB_FIRE_RGB[0], CB_FIRE_RGB[1], CB_FIRE_RGB[2]) },
      uCbWood: { value: new THREE.Vector3(CB_WOOD_RGB[0], CB_WOOD_RGB[1], CB_WOOD_RGB[2]) },
    },
  });

  const mesh = scope.own(new THREE.InstancedMesh(geom, material, payload.nodeCount));
  mesh.frustumCulled = false;
  mesh.renderOrder = 3;

  const uploadState = (
    graph: GraphScenePayload,
    overlay: GraphStateOverlay,
    frontierMask: Uint8Array,
    routeDenseSet: ReadonlySet<number>,
  ): number => {
    const t0 = performance.now();
    const {
      openIds,
      startId,
      plannedIds,
      matchIds,
      filterActive,
      hoverRawId,
      selectedRawId,
      activeMasteryClusters,
      unlockedMasteryClusters,
      masteryMode,
    } = overlay;

    for (let i = 0; i < graph.nodeCount; i += 1) {
      const rawId = graph.rawIds[i] ?? -1;
      const flags = graph.flags[i] ?? 0;
      const cid = graph.clusterIds[i] ?? 0;
      let stCode = NODE_STATE_UNALLOCATED;
      if (rawId === startId && openIds.has(rawId)) {
        stCode = NODE_STATE_START_OPEN;
      } else if (openIds.has(rawId)) {
        stCode = NODE_STATE_OPEN;
      } else if (plannedIds.has(rawId)) {
        stCode = NODE_STATE_PLANNED;
      } else if ((frontierMask[i] ?? 0) === 1) {
        stCode = NODE_STATE_FRONTIER;
      }

      let hi = 0;
      const isMatch = matchIds !== null && matchIds.has(rawId);
      if (isMatch) hi |= NODE_HI_MATCH;
      if (filterActive && !isMatch && stCode < NODE_STATE_PLANNED) hi |= NODE_HI_DIM;
      if (masteryMode && cid > 0 && !unlockedMasteryClusters.has(cid) && !activeMasteryClusters.has(cid)) {
        hi |= NODE_HI_DIM;
      }
      if (hoverRawId === rawId) hi |= NODE_HI_HOVER;
      if (selectedRawId === rawId) hi |= NODE_HI_SELECTED;
      if ((flags & NODE_FLAG_GATED) !== 0) hi |= NODE_HI_GATED;
      if ((flags & NODE_FLAG_HAS_CAP) !== 0) hi |= NODE_HI_CAP;
      if ((flags & NODE_FLAG_HAS_EFFECT) !== 0) hi |= NODE_HI_EFFECT;
      if (cid > 0 && (activeMasteryClusters.has(cid) || unlockedMasteryClusters.has(cid))) {
        hi |= NODE_HI_MASTERY_CLUSTER;
      }

      const o = i * 4;
      stateBytes[o] = stCode;
      stateBytes[o + 1] = hi;
      stateBytes[o + 2] = graph.areaCodes[i] ?? 0;
      stateBytes[o + 3] = routeDenseSet.has(i) ? 255 : 0;
    }

    stateTex.needsUpdate = true;
    return performance.now() - t0;
  };

  return { mesh, material, stateTex, stateBytes, texWidth: width, texHeight: height, uploadState };
}
