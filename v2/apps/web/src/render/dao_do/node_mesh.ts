/**
 * Single `InstancedMesh` rendering all 8,066 Dao Do v5 nodes (and any 301-Way graph)
 * using v1's real hand-painted medallion sheets (`di-sheet-0..3.webp`, `uSheet0..3`).
 * Zero React, zero bare `new THREE.*` GPU allocations, zero `#` hex literals.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import {
  resolveMainNodeSprite, resolveWayNodeSprite,
  type DaoIconsCatalog, type MedallionSpriteEntry,
} from "./medallion_atlas.js";
import {
  AREA_PALETTE_RGB, CB_FIRE_RGB, CB_WOOD_RGB, DEFAULT_OPEN_SCALE,
  NODE_FLAG_GATED, NODE_FLAG_HAS_CAP, NODE_FLAG_HAS_EFFECT,
  NODE_HI_CAP, NODE_HI_DIM, NODE_HI_EFFECT, NODE_HI_GATED, NODE_HI_HOVER,
  NODE_HI_MASTERY_CLUSTER, NODE_HI_MATCH, NODE_HI_SELECTED,
  NODE_KIND_KEYSTONE, NODE_KIND_NOTABLE, NODE_KIND_ROAD, NODE_KIND_START,
  NODE_STATE_FRONTIER, NODE_STATE_OPEN, NODE_STATE_PLANNED,
  NODE_STATE_START_OPEN, NODE_STATE_UNALLOCATED,
  chooseTextureDims, nodeWorldRadius,
  type GraphScenePayload, type GraphStateOverlay,
} from "./types.js";

const NODE_VERT = /* glsl */ `
attribute vec2 aNodePos;
attribute float aNodeRadius;
attribute float aNodeKind;
attribute float aNodeIndex;
attribute vec4 aIconUvRect;
attribute vec4 aIconMeta;
attribute vec3 aIconTint;

uniform vec2 uCenter;
uniform float uScale;
uniform vec2 uViewSize;
uniform sampler2D uStateTex;
uniform vec2 uStateTexSize;

varying vec2 vLocal;
varying float vKind;
varying vec4 vState;
varying float vRadiusPx;
varying vec4 vIconUvRect;
varying vec4 vIconMeta;
varying vec3 vIconTint;

void main() {
  // Screen-space AABB reject BEFORE uStateTex fetch.
  float minPx = (aNodeKind >= 3.5) ? 7.0 : (aNodeKind >= 2.5 ? 5.4 : (aNodeKind >= 1.5 ? 3.8 : 1.9));
  float quadScale = 1.48;
  float maxQuadPad = max(aNodeRadius * uScale, minPx) * 1.34 * quadScale;
  vec2 centerPx = (aNodePos - uCenter) * uScale + uViewSize * 0.5;
  if (centerPx.x + maxQuadPad < 0.0 || centerPx.x - maxQuadPad > uViewSize.x ||
      centerPx.y + maxQuadPad < 0.0 || centerPx.y - maxQuadPad > uViewSize.y) {
    vLocal = vec2(2.0);
    vKind = aNodeKind;
    vState = vec4(0.0);
    vRadiusPx = 0.0;
    vIconUvRect = vec4(0.0);
    vIconMeta = vec4(-1.0, 0.0, 0.0, 0.0);
    vIconTint = vec3(0.0);
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    return;
  }

  float idx = floor(aNodeIndex + 0.5);
  vec2 suv = (vec2(mod(idx, uStateTexSize.x), floor(idx / uStateTexSize.x)) + 0.5) / uStateTexSize;
  vec4 st = texture2D(uStateTex, suv);
  float stCode = floor(st.r * 255.0 + 0.5);
  float hiMask = floor(st.g * 255.0 + 0.5);
  float isHover = mod(floor(hiMask / 4.0), 2.0);
  float isSel = mod(floor(hiMask / 8.0), 2.0);
  float isMatch = mod(hiMask, 2.0);

  float boost = 1.0 + isHover * 0.16 + isSel * 0.10 + isMatch * 0.08;
  float radPx = max(aNodeRadius * uScale, minPx) * boost;
  vec2 cornerPx = centerPx + position.xy * (radPx * quadScale);
  vec2 ndc = (cornerPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vLocal = position.xy * quadScale;
  vKind = aNodeKind;
  vState = st;
  vRadiusPx = radPx;
  vIconUvRect = aIconUvRect;
  vIconMeta = aIconMeta;
  vIconTint = aIconTint;

  float z = (stCode >= 2.5 || isHover > 0.5 || isSel > 0.5) ? 0.12 : (aNodeKind >= 3.5 ? 0.14 : (aNodeKind >= 1.5 ? 0.22 : 0.34));
  gl_Position = vec4(ndc, z, 1.0);
}
`;

const NODE_FRAG = /* glsl */ `
precision highp float;

varying vec2 vLocal;
varying float vKind;
varying vec4 vState;
varying float vRadiusPx;
varying vec4 vIconUvRect;
varying vec4 vIconMeta;
varying vec3 vIconTint;

uniform float uScale;
uniform float uTime;
uniform float uReducedMotion;
uniform float uColorblind;
uniform vec3 uAreaPalette[11];
uniform vec3 uCbFire;
uniform vec3 uCbWood;
uniform sampler2D uSheet0;
uniform sampler2D uSheet1;
uniform sampler2D uSheet2;
uniform sampler2D uSheet3;
uniform vec4 uSheetLoaded;

float hasBit(float mask, float bitVal) { return step(0.5, mod(floor(mask / bitVal), 2.0)); }
float srgbToLin1(float s) {
  float c = clamp(s, 0.0, 1.0);
  return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}
vec3 toLin(vec3 srgb) {
  vec3 c = clamp(srgb, vec3(0.0), vec3(1.0));
  return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
float sdDiamond(vec2 p, float r) { return (abs(p.x) + abs(p.y)) * 0.70710678 - r; }

float isSheetReady(float si) {
  if (si < -0.1) return 0.0;
  if (si < 0.5) return uSheetLoaded.x;
  if (si < 1.5) return uSheetLoaded.y;
  if (si < 2.5) return uSheetLoaded.z;
  return si < 3.5 ? uSheetLoaded.w : 0.0;
}

// Explicit gradients: the sheet is chosen in non-uniform control flow, where implicit ones are undefined.
vec4 sampleAtlas(float si, vec2 uv, vec2 dx, vec2 dy) {
  if (si < 0.5) return texture2DGradEXT(uSheet0, uv, dx, dy);
  if (si < 1.5) return texture2DGradEXT(uSheet1, uv, dx, dy);
  if (si < 2.5) return texture2DGradEXT(uSheet2, uv, dx, dy);
  return texture2DGradEXT(uSheet3, uv, dx, dy);
}

vec3 fallbackAreaColor(float areaIdx) {
  vec3 c = uAreaPalette[0];
  if (areaIdx > 0.5 && areaIdx < 1.5) c = (uColorblind > 0.5) ? uCbFire : uAreaPalette[1];
  else if (areaIdx > 1.5 && areaIdx < 2.5) c = uAreaPalette[2];
  else if (areaIdx > 2.5 && areaIdx < 3.5) c = uAreaPalette[3];
  else if (areaIdx > 3.5 && areaIdx < 4.5) c = uAreaPalette[4];
  else if (areaIdx > 4.5 && areaIdx < 5.5) c = (uColorblind > 0.5) ? uCbWood : uAreaPalette[5];
  else if (areaIdx > 5.5 && areaIdx < 6.5) c = uAreaPalette[6];
  else if (areaIdx > 6.5 && areaIdx < 7.5) c = uAreaPalette[7];
  else if (areaIdx > 7.5 && areaIdx < 8.5) c = uAreaPalette[8];
  else if (areaIdx > 8.5 && areaIdx < 9.5) c = uAreaPalette[9];
  else if (areaIdx >= 9.5) c = uAreaPalette[10];
  return toLin(c);
}

void main() {
  // Scaled by 2^-0.5 (mip bias -0.5) and capped safely inside integer-snapped tile grid (RC07-P3-11).
  vec2 atlasUv = mix(vIconUvRect.xy, vIconUvRect.zw, vLocal * 0.5 + 0.5);
  vec2 tileSpan = abs(vIconUvRect.zw - vIconUvRect.xy);
  vec2 maxGrad = max(tileSpan * 0.125, vec2(0.0001));
  vec2 atlasDx = clamp(dFdx(atlasUv) * 0.7071, -maxGrad, maxGrad);
  vec2 atlasDy = clamp(dFdy(atlasUv) * 0.7071, -maxGrad, maxGrad);

  float stCode = floor(vState.r * 255.0 + 0.5);
  float hiMask = floor(vState.g * 255.0 + 0.5);
  float areaIdx = floor(vState.b * 255.0 + 0.5);
  float isRoute = vState.a;
  float isMatch = hasBit(hiMask, 1.0);
  float isDim = hasBit(hiMask, 2.0);
  float isHover = hasBit(hiMask, 4.0);
  float isSel = hasBit(hiMask, 8.0);
  float isGated = hasBit(hiMask, 16.0);
  float isCap = max(hasBit(hiMask, 32.0), step(0.5, vIconMeta.z));
  float isMastery = hasBit(hiMask, 128.0);

  vec3 areaLin = fallbackAreaColor(areaIdx);
  float dist = length(vLocal);
  float aa = max(1.25 / max(vRadiusPx, 1.5), 0.036);
  // Match v1 icons_from = 9.0 spread units so road/small nodes stay crisp painted medallions at opening zoom.
  float detailFade = smoothstep(8.2, 9.6, uScale);
  float pulse = mix(1.0, 0.86 + 0.14 * sin(uTime * 3.6), 1.0 - clamp(uReducedMotion, 0.0, 1.0));
  float dimFactor = isDim > 0.5 ? 0.16 : 1.0;

  vec3 dotBase = areaLin;
  if (vKind >= 3.5) dotBase = toLin(vec3(0.94, 0.94, 0.94));
  else if (vKind >= 2.5) dotBase = toLin(vec3(0.88, 0.37, 0.31));
  else if (isCap > 0.5) dotBase = toLin(vec3(0.37, 0.82, 0.71));
  else if (vKind >= 1.5) dotBase = toLin(vec3(0.87, 0.70, 0.36));

  vec3 dotCol = dotBase;
  float dotBody = 1.0 - smoothstep(0.84 - aa, 0.94 + aa, dist);
  vec3 dotRingCol = vec3(0.0);
  float dotRing = 0.0;
  if (stCode > 2.5) {
    dotCol = toLin(vec3(0.96, 0.80, 0.42));
    dotRingCol = toLin(vec3(1.0, 0.95, 0.78));
    dotRing = 1.0 - smoothstep(0.0, aa * 1.4, abs(dist - 0.95));
  } else if (stCode > 1.5 || isRoute > 0.5) {
    dotCol = toLin(vec3(0.55, 0.86, 1.0));
    dotRingCol = toLin(vec3(0.85, 0.95, 1.0));
    dotRing = 1.0 - smoothstep(0.0, aa * 1.4, abs(dist - 0.95));
  } else if (stCode > 0.5) {
    dotRingCol = toLin(vec3(0.91, 0.85, 0.66));
    dotRing = (1.0 - smoothstep(0.0, aa * 1.4, abs(dist - 0.98))) * 0.92;
  } else if (isCap > 0.5) {
    dotRingCol = toLin(vec3(0.61, 0.94, 0.83));
    dotRing = (1.0 - smoothstep(0.0, aa * 1.3, abs(dist - 0.95))) * 0.85;
  } else if (vKind >= 2.5) {
    dotRingCol = toLin(vec3(0.94, 0.78, 0.47));
    dotRing = (1.0 - smoothstep(0.0, aa * 1.3, abs(dist - 0.96))) * 0.85;
  }
  vec3 farOut = mix(dotCol * (stCode < 0.5 ? 0.58 : 1.0), dotRingCol, clamp(dotRing, 0.0, 1.0));
  float farAlpha = max(dotBody * 0.94, dotRing * 0.90) * dimFactor;
  if (detailFade <= 0.005) {
    if (farAlpha < 0.015) discard;
    gl_FragColor = vec4(farOut, farAlpha);
    #include <colorspace_fragment>
    return;
  }

  float sheetIdx = vIconMeta.x;
  float ready = isSheetReady(sheetIdx);
  float isOpen = step(2.5, stCode);
  float isPlanned = step(1.5, stCode) * (1.0 - isOpen) + step(0.5, isRoute) * (1.0 - isOpen);
  float isFrontier = step(0.5, stCode) * step(stCode, 1.5) * (1.0 - step(0.5, isRoute));
  float stateBrightSrgb = isOpen > 0.5 ? 1.0 : (isPlanned > 0.5 ? 0.97 : (isFrontier > 0.5 ? 0.95 : 0.62));
  float stateBrightLin = srgbToLin1(stateBrightSrgb);

  vec3 medRgb = vec3(0.0);
  float medAlpha = 0.0;
  if (ready > 0.5) {
    vec2 uv01 = vLocal * 0.5 + 0.5;
    if (step(0.0, uv01.x) * step(uv01.x, 1.0) * step(0.0, uv01.y) * step(uv01.y, 1.0) > 0.5) {
      vec4 texCol = sampleAtlas(sheetIdx, atlasUv, atlasDx, atlasDy);
      // Sheets upload as NoColorSpace premultiplied sRGB: un-premultiply in sRGB first, then linearize (RC07-P1-14).
      vec3 unpremul = toLin(min(texCol.rgb / max(texCol.a, 0.0039), vec3(1.0)));
      vec3 tintMul = (isGated > 0.5 && isOpen < 0.5)
        ? vec3(stateBrightLin * 0.88, stateBrightLin * 0.90, stateBrightLin * 0.98)
        : vec3(stateBrightLin);
      medRgb = unpremul * tintMul;
      medAlpha = texCol.a;
    }
    float holeR = vIconMeta.y * 2.0;
    float halfW = max(1.2 / max(vRadiusPx, 1.5), 0.052) * 0.5;
    float ringCov = 1.0 - smoothstep(halfW - aa * 0.5, halfW + aa * 0.5, abs(dist - holeR));
    if (ringCov > 0.01) {
      vec3 ringCol = vIconTint;
      if (uColorblind > 0.5) {
        if (areaIdx > 4.5 && areaIdx < 5.5) ringCol = toLin(uCbWood);
        else if (areaIdx > 0.5 && areaIdx < 1.5) ringCol = toLin(uCbFire);
      }
      float ringA = min(1.0, 0.88 * stateBrightSrgb + (stCode < 0.5 ? 0.12 : 0.0)) * ringCov;
      medRgb = mix(medRgb, ringCol, ringA);
      medAlpha = max(medAlpha, ringA);
    }
  } else {
    float body = 1.0 - smoothstep(0.84 - aa, 0.90 + aa, dist);
    float well = 1.0 - smoothstep(0.60 - aa, 0.66 + aa, dist);
    vec3 metal = toLin(mix(vec3(0.32, 0.23, 0.14), vec3(0.76, 0.59, 0.32), clamp(0.5 - vLocal.y * 0.5, 0.0, 1.0)));
    vec3 wellCol = mix(toLin(vec3(0.04, 0.04, 0.05)), areaLin * 0.42, 0.72) * stateBrightLin;
    medRgb = mix(wellCol, metal * stateBrightLin, clamp(body - well, 0.0, 1.0));
    medAlpha = body * 0.96;
  }

  float shadowA = exp(-dist * dist * 3.1) * 0.68 * (1.0 - smoothstep(0.95, 1.18, dist));
  vec3 compRgb = mix(toLin(vec3(0.02, 0.03, 0.06)), medRgb, clamp(medAlpha, 0.0, 1.0));
  float compAlpha = max(medAlpha, shadowA);

  vec3 rimCol = vec3(0.0);
  float rimA = 0.0;
  float glowA = 0.0;
  vec3 glowCol = vec3(0.0);
  float rimHalf = max(1.3 / max(vRadiusPx, 1.5), 0.042) * 0.5;
  if (isOpen > 0.5) {
    rimCol = toLin(vec3(0.96, 0.81, 0.45));
    rimA = (1.0 - smoothstep(rimHalf - aa * 0.5, rimHalf + aa * 0.5, abs(dist - 0.99))) * 0.94;
    glowCol = toLin(vKind >= 3.5 ? vec3(0.62, 0.84, 1.0) : vec3(1.0, 0.82, 0.36));
    glowA = exp(-max(dist - 0.88, 0.0) * 4.5) * 0.44 * (1.0 - smoothstep(1.22, 1.46, dist));
  } else if (isPlanned > 0.5) {
    rimCol = toLin(vec3(0.55, 0.86, 1.0));
    rimA = (1.0 - smoothstep(rimHalf - aa * 0.5, rimHalf + aa * 0.5, abs(dist - 0.99))) * 0.94;
    glowCol = toLin(vec3(0.46, 0.82, 1.0));
    glowA = exp(-max(dist - 0.88, 0.0) * 4.2) * 0.52 * (1.0 - smoothstep(1.24, 1.46, dist));
  } else if (isFrontier > 0.5) {
    rimCol = toLin(vec3(0.91, 0.85, 0.66));
    rimA = (1.0 - smoothstep(rimHalf - aa * 0.5, rimHalf + aa * 0.5, abs(dist - 1.01))) * 0.94;
    glowCol = toLin(vec3(0.95, 0.88, 0.68));
    glowA = exp(-max(dist - 0.90, 0.0) * 5.0) * 0.40 * (1.0 - smoothstep(1.22, 1.44, dist));
  }
  if (isMastery > 0.5 && vKind >= 1.5 && vKind < 2.5) {
    float mRing = (1.0 - smoothstep(rimHalf - aa * 0.4, rimHalf + aa * 0.4, abs(dist - 1.08))) * 0.82;
    if (mRing > rimA) { rimCol = toLin(vec3(0.98, 0.84, 0.45)); rimA = mRing; }
  }
  if (isMatch > 0.5) {
    float matchR = (1.0 - smoothstep(rimHalf * 1.15 - aa * 0.5, rimHalf * 1.15 + aa * 0.5, abs(dist - 1.12))) * pulse;
    rimCol = mix(rimCol, toLin(vec3(0.37, 0.82, 0.71)), matchR);
    rimA = max(rimA, matchR * 0.96);
    glowCol = toLin(vec3(0.37, 0.82, 0.71));
    glowA = max(glowA, exp(-max(dist - 0.92, 0.0) * 3.8) * 0.52 * pulse * (1.0 - smoothstep(1.24, 1.46, dist)));
  }
  if (isHover > 0.5 || isSel > 0.5) {
    float hr = (1.0 - smoothstep(rimHalf * 1.2 - aa * 0.5, rimHalf * 1.2 + aa * 0.5, abs(dist - 1.10))) * (isSel > 0.5 ? 0.96 : 0.74);
    rimCol = mix(rimCol, toLin(vec3(1.0, 0.97, 0.88)), step(0.05, hr));
    rimA = max(rimA, hr);
  }
  if (isGated > 0.5 && isOpen < 0.5 && vRadiusPx >= 9.0) {
    vec2 pipP = vLocal - vec2(0.0, 0.90);
    float dPip = sdDiamond(pipP, 0.16);
    if (dPip < aa * 1.5) {
      float pipOut = 1.0 - smoothstep(-aa * 0.5, aa, dPip);
      compRgb = mix(compRgb, toLin(vec3(0.87, 0.83, 0.72)), pipOut);
      compRgb = mix(compRgb, toLin(vec3(0.05, 0.06, 0.09)), 1.0 - smoothstep(-aa * 0.5, aa, dPip + 0.036));
      compRgb = mix(compRgb, toLin(vec3(0.97, 0.95, 0.90)), 1.0 - smoothstep(-aa * 0.5, aa, sdDiamond(pipP, 0.065)));
      compAlpha = max(compAlpha, pipOut * 0.98);
    }
  }

  vec3 nearCol = mix(mix(glowCol, compRgb, clamp(compAlpha, 0.0, 1.0)), rimCol, clamp(rimA, 0.0, 1.0));
  float nearAlpha = clamp(max(max(compAlpha, rimA), glowA * 0.85), 0.0, 1.0) * dimFactor;
  float finalAlpha = mix(farAlpha, nearAlpha, detailFade);
  if (finalAlpha < 0.014) discard;
  gl_FragColor = vec4(mix(farOut, nearCol, detailFade), clamp(finalAlpha, 0.0, 1.0));
  #include <colorspace_fragment>
}
`;

export interface NodeMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly stateTex: THREE.DataTexture;
  readonly stateBytes: Uint8Array;
  readonly texWidth: number;
  readonly texHeight: number;
  bindSheetTexture(sheetIndex: number, texture: THREE.Texture | null): void;
  uploadState(
    payload: GraphScenePayload,
    overlay: GraphStateOverlay,
    frontierMask: Uint8Array,
    routeDenseSet: ReadonlySet<number>,
  ): number;
}

function drawRank(kc: number, isCap: boolean): number {
  if (kc === NODE_KIND_START) return 5;
  if (kc === NODE_KIND_KEYSTONE) return 4;
  if (isCap) return 3;
  if (kc === NODE_KIND_NOTABLE) return 2;
  return kc === NODE_KIND_ROAD ? 0 : 1;
}

function resolveSprite(
  payload: GraphScenePayload,
  denseIdx: number,
  icons: DaoIconsCatalog | null,
  maxTextureSize?: number,
): MedallionSpriteEntry | null {
  const rawId = payload.rawIds[denseIdx] ?? -1;
  const kc = payload.kindCodes[denseIdx] ?? 0;
  if (payload.mode === "way" && payload.wayMeta !== undefined) {
    return resolveWayNodeSprite(
      icons, payload.wayMeta, rawId, kc, payload.names[denseIdx] ?? "",
      payload.primaryStats?.[denseIdx] || null, payload.wayMeta.accentSrgb, maxTextureSize,
    );
  }
  return resolveMainNodeSprite(icons, rawId, kc, maxTextureSize);
}

/** Creates the single `InstancedMesh` + RGBA `DataTexture` state buffer for all nodes. */
export function createNodeMesh(
  scope: ResourceScope,
  payload: GraphScenePayload,
  iconsCatalog: DaoIconsCatalog | null,
  fallbackTex: THREE.DataTexture,
  maxTextureSize?: number,
): NodeMeshHandle {
  const n = Math.max(payload.nodeCount, 1);
  const { width, height } = chooseTextureDims(n, 64);
  const stateBytes = new Uint8Array(width * height * 4);
  const stateTex = scope.createDataTexture(stateBytes, width, height, THREE.RGBAFormat, THREE.UnsignedByteType);
  stateTex.magFilter = THREE.NearestFilter;
  stateTex.minFilter = THREE.NearestFilter;
  stateTex.flipY = false;
  stateTex.needsUpdate = true;

  const geom = scope.createBufferGeometry();
  geom.setAttribute(
    "position",
    new THREE.BufferAttribute(new Float32Array([-1, -1, 0, 1, -1, 0, 1, 1, 0, -1, 1, 0]), 3),
  );
  geom.setIndex(new THREE.BufferAttribute(new Uint16Array([0, 1, 2, 0, 2, 3]), 1));

  const sprites: Array<MedallionSpriteEntry | null> = new Array(payload.nodeCount);
  const order = new Int32Array(payload.nodeCount);
  const ranks = new Uint8Array(payload.nodeCount);
  const sheets = new Int8Array(payload.nodeCount);
  for (let i = 0; i < payload.nodeCount; i += 1) {
    const sp = resolveSprite(payload, i, iconsCatalog, maxTextureSize);
    sprites[i] = sp;
    order[i] = i;
    ranks[i] = drawRank(payload.kindCodes[i] ?? 0, sp?.isCapability === true || ((payload.flags[i] ?? 0) & NODE_FLAG_HAS_CAP) !== 0);
    sheets[i] = sp !== null ? sp.sheetIndex : -1;
  }
  // Primary: painter's drawRank hierarchy; secondary: sheetIndex for atlas cache & fragment coherence (T-155).
  order.sort((a, b) => (ranks[a] ?? 0) - (ranks[b] ?? 0) || (sheets[a] ?? -1) - (sheets[b] ?? -1) || a - b);

  const posBuf = new Float32Array(n * 2);
  const radBuf = new Float32Array(n);
  const kindBuf = new Float32Array(n);
  const idxBuf = new Float32Array(n);
  const uvRectBuf = new Float32Array(n * 4);
  const metaBuf = new Float32Array(n * 4);
  const tintBuf = new Float32Array(n * 3);

  for (let inst = 0; inst < payload.nodeCount; inst += 1) {
    const i = order[inst] ?? inst;
    const sp = sprites[i] ?? null;
    const kc = payload.kindCodes[i] ?? 0;
    posBuf[inst * 2] = payload.posX[i] ?? 0;
    posBuf[inst * 2 + 1] = payload.posY[i] ?? 0;
    radBuf[inst] = sp !== null ? sp.diameter * 0.5 : nodeWorldRadius(kc);
    kindBuf[inst] = kc;
    idxBuf[inst] = i;
    const uo = inst * 4;
    if (sp !== null) {
      uvRectBuf[uo] = sp.u0; uvRectBuf[uo + 1] = sp.v0; uvRectBuf[uo + 2] = sp.u1; uvRectBuf[uo + 3] = sp.v1;
      metaBuf[uo] = sp.sheetIndex; metaBuf[uo + 1] = sp.holeRatio; metaBuf[uo + 2] = sp.isCapability ? 1 : 0;
      tintBuf[inst * 3] = sp.tintLinear[0]; tintBuf[inst * 3 + 1] = sp.tintLinear[1]; tintBuf[inst * 3 + 2] = sp.tintLinear[2];
    } else {
      metaBuf[uo] = -1; metaBuf[uo + 1] = 0.307;
      tintBuf[inst * 3] = 0.80; tintBuf[inst * 3 + 1] = 0.62; tintBuf[inst * 3 + 2] = 0.25;
    }
  }

  geom.setAttribute("aNodePos", new THREE.InstancedBufferAttribute(posBuf, 2));
  geom.setAttribute("aNodeRadius", new THREE.InstancedBufferAttribute(radBuf, 1));
  geom.setAttribute("aNodeKind", new THREE.InstancedBufferAttribute(kindBuf, 1));
  geom.setAttribute("aNodeIndex", new THREE.InstancedBufferAttribute(idxBuf, 1));
  geom.setAttribute("aIconUvRect", new THREE.InstancedBufferAttribute(uvRectBuf, 4));
  geom.setAttribute("aIconMeta", new THREE.InstancedBufferAttribute(metaBuf, 4));
  geom.setAttribute("aIconTint", new THREE.InstancedBufferAttribute(tintBuf, 3));

  const material = scope.createShaderMaterial({
    vertexShader: NODE_VERT,
    fragmentShader: NODE_FRAG,
    side: THREE.DoubleSide,
    transparent: true,
    depthTest: false,
    depthWrite: false,
    uniforms: {
      uCenter: { value: new THREE.Vector2(0, 0) },
      uScale: { value: DEFAULT_OPEN_SCALE },
      uViewSize: { value: new THREE.Vector2(1280, 720) },
      uStateTex: { value: stateTex },
      uStateTexSize: { value: new THREE.Vector2(width, height) },
      uTime: { value: 0 },
      uReducedMotion: { value: 0 },
      uColorblind: { value: 0 },
      uAreaPalette: { value: AREA_PALETTE_RGB.map(([r, g, b]) => new THREE.Vector3(r, g, b)) },
      uCbFire: { value: new THREE.Vector3(CB_FIRE_RGB[0], CB_FIRE_RGB[1], CB_FIRE_RGB[2]) },
      uCbWood: { value: new THREE.Vector3(CB_WOOD_RGB[0], CB_WOOD_RGB[1], CB_WOOD_RGB[2]) },
      uSheet0: { value: fallbackTex },
      uSheet1: { value: fallbackTex },
      uSheet2: { value: fallbackTex },
      uSheet3: { value: fallbackTex },
      uSheetLoaded: { value: new THREE.Vector4(0, 0, 0, 0) },
    },
  });

  const mesh = scope.own(new THREE.InstancedMesh(geom, material, payload.nodeCount));
  mesh.frustumCulled = false;
  mesh.renderOrder = 4;

  const bindSheetTexture = (sheetIndex: number, texture: THREE.Texture | null): void => {
    const uTex = material.uniforms[`uSheet${sheetIndex}`];
    const uLoaded = material.uniforms["uSheetLoaded"];
    if (uTex === undefined || uLoaded === undefined) return;
    uTex.value = texture ?? fallbackTex;
    const loadedVec = uLoaded.value as THREE.Vector4;
    const flag = texture !== null ? 1 : 0;
    if (sheetIndex === 0) loadedVec.x = flag;
    else if (sheetIndex === 1) loadedVec.y = flag;
    else if (sheetIndex === 2) loadedVec.z = flag;
    else if (sheetIndex === 3) loadedVec.w = flag;
  };

  const uploadState = (
    graph: GraphScenePayload,
    overlay: GraphStateOverlay,
    frontierMask: Uint8Array,
    routeDenseSet: ReadonlySet<number>,
  ): number => {
    const t0 = performance.now();
    const {
      openIds, startId, plannedIds, matchIds, filterActive, hoverRawId, selectedRawId,
      activeMasteryClusters, unlockedMasteryClusters, masteryMode,
    } = overlay;
    for (let i = 0; i < graph.nodeCount; i += 1) {
      const rawId = graph.rawIds[i] ?? -1;
      const flags = graph.flags[i] ?? 0;
      const cid = graph.clusterIds[i] ?? 0;
      let stCode = NODE_STATE_UNALLOCATED;
      if (rawId === startId && openIds.has(rawId)) stCode = NODE_STATE_START_OPEN;
      else if (openIds.has(rawId)) stCode = NODE_STATE_OPEN;
      else if (plannedIds.has(rawId)) stCode = NODE_STATE_PLANNED;
      else if ((frontierMask[i] ?? 0) === 1) stCode = NODE_STATE_FRONTIER;

      let hi = 0;
      const isMatch = matchIds !== null && matchIds.has(rawId);
      if (isMatch) hi |= NODE_HI_MATCH;
      if (filterActive && !isMatch && stCode < NODE_STATE_PLANNED) hi |= NODE_HI_DIM;
      if (masteryMode && cid > 0 && !unlockedMasteryClusters.has(cid) && !activeMasteryClusters.has(cid)) hi |= NODE_HI_DIM;
      if (hoverRawId === rawId) hi |= NODE_HI_HOVER;
      if (selectedRawId === rawId) hi |= NODE_HI_SELECTED;
      if ((flags & NODE_FLAG_GATED) !== 0) hi |= NODE_HI_GATED;
      if ((flags & NODE_FLAG_HAS_CAP) !== 0 || sprites[i]?.isCapability === true) hi |= NODE_HI_CAP;
      if ((flags & NODE_FLAG_HAS_EFFECT) !== 0) hi |= NODE_HI_EFFECT;
      if (cid > 0 && (activeMasteryClusters.has(cid) || unlockedMasteryClusters.has(cid))) hi |= NODE_HI_MASTERY_CLUSTER;

      const o = i * 4;
      stateBytes[o] = stCode;
      stateBytes[o + 1] = hi;
      stateBytes[o + 2] = graph.areaCodes[i] ?? 0;
      stateBytes[o + 3] = routeDenseSet.has(i) ? 255 : 0;
    }
    stateTex.needsUpdate = true;
    return performance.now() - t0;
  };

  return { mesh, material, stateTex, stateBytes, texWidth: width, texHeight: height, bindSheetTexture, uploadState };
}
