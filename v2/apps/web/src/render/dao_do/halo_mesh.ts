/**
 * Single `InstancedMesh` rendering cluster mastery halos (862 non-keystone + 58 keystone-only on live v5).
 *
 * Uses one tiny `clusterTex` RGBA `DataTexture` to glow unlocked/committed/hovered clusters
 * with zero per-frame allocations and zero `#hex` literals.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import {
  MASTERY_GROUP_RGB,
  chooseTextureDims,
  type GraphScenePayload,
  type GraphStateOverlay,
} from "./types.js";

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
  float baseAlpha = isKeystone > 0.5 ? 0.08 : 0.055;
  float ringAlpha = 0.0;

  if (stateCode > 2.5) {
    // Mastery committed!
    baseAlpha = 0.22;
    ringAlpha = exp(-abs(d - 0.86) * 26.0) * 0.65;
    col = mix(col, vec3(0.98, 0.86, 0.46), 0.45);
  } else if (stateCode > 1.5) {
    // Mastery slot unlocked / eligible!
    baseAlpha = 0.14;
    ringAlpha = exp(-abs(d - 0.86) * 28.0) * (0.36 + uMasteryMode * 0.30);
  } else if (uMasteryMode > 0.5) {
    baseAlpha = 0.025;
  }

  if (isHover > 0.5) {
    baseAlpha = max(baseAlpha, 0.18);
    ringAlpha = max(ringAlpha, exp(-abs(d - 0.88) * 22.0) * 0.75);
  }

  float softDisc = pow(1.0 - d, 2.0) * baseAlpha;
  float faintRing = exp(-abs(d - 0.86) * 32.0) * (isKeystone > 0.5 ? 0.22 : 0.12);
  float zoomFade = smoothstep(0.6, 2.8, uScale);
  float a = (softDisc + faintRing + ringAlpha) * zoomFade;
  if (a < 0.01) discard;
  gl_FragColor = vec4(col, clamp(a, 0.0, 0.72));
}
`;

export interface HaloMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly clusterTex: THREE.DataTexture;
  uploadClusters(payload: GraphScenePayload, overlay: GraphStateOverlay): void;
}

/** Creates the single `InstancedMesh` rendering all cluster halos in `payload`. */
export function createHaloMesh(
  scope: ResourceScope,
  payload: GraphScenePayload,
): HaloMeshHandle | null {
  const count = payload.clusters.length;
  if (count === 0) {
    return null;
  }
  const { width, height } = chooseTextureDims(count, 32);
  const bytes = new Uint8Array(width * height * 4);
  const clusterTex = scope.createDataTexture(
    bytes,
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
    // Scale cluster radius conservatively so rings hug tightly around member nodes.
    radBuf[i] = Math.max((hull?.radius ?? 4) * 0.48, 2.2);
    idxBuf[i] = i;
  }

  geom.setAttribute("aClusterPos", new THREE.InstancedBufferAttribute(posBuf, 2));
  geom.setAttribute("aClusterRadius", new THREE.InstancedBufferAttribute(radBuf, 1));
  geom.setAttribute("aClusterIdx", new THREE.InstancedBufferAttribute(idxBuf, 1));

  const paletteUniform = MASTERY_GROUP_RGB.map(([r, g, b]) => new THREE.Vector3(r, g, b));
  const material = scope.createShaderMaterial({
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

  const mesh = scope.own(new THREE.InstancedMesh(geom, material, count));
  mesh.frustumCulled = false;
  mesh.renderOrder = 1;

  const uploadClusters = (graph: GraphScenePayload, overlay: GraphStateOverlay): void => {
    for (let i = 0; i < graph.clusters.length; i += 1) {
      const hull = graph.clusters[i];
      if (hull === undefined) continue;
      let state = 0;
      if (overlay.activeMasteryClusters.has(hull.clusterId)) {
        state = 3;
      } else if (overlay.unlockedMasteryClusters.has(hull.clusterId)) {
        state = 2;
      }
      const hover = overlay.hoveredClusterId === hull.clusterId ? 1 : 0;
      const o = i * 4;
      bytes[o] = state;
      bytes[o + 1] = hover;
      bytes[o + 2] = hull.groupIndex % 19;
      bytes[o + 3] = hull.isKeystone ? 255 : 0;
    }
    clusterTex.needsUpdate = true;
  };

  return { mesh, material, clusterTex, uploadClusters };
}
