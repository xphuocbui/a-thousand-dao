/**
 * Single instanced edge-ribbon mesh rendering all 8,933 Dao Do v5 edges (or any 301-Way edges).
 *
 * Samples the shared node `stateTex` directly in GLSL for both endpoints (`aEdgeIdx.x`, `aEdgeIdx.y`)
 * plus a compact per-edge `edgeTex` (`route`, `chaosGateCrossing`, `motifRGB`).
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { chooseTextureDims, type GraphScenePayload } from "./types.js";

const EDGE_VERT = /* glsl */ `
attribute vec2 aEdgeA;
attribute vec2 aEdgeB;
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

varying float vSide;
varying vec3 vColor;
varying float vAlpha;

vec4 fetchNodeState(float idx) {
  float i = floor(idx + 0.5);
  float tx = mod(i, uStateTexSize.x);
  float ty = floor(i / uStateTexSize.x);
  return texture2D(uStateTex, (vec2(tx, ty) + 0.5) / uStateTexSize);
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

  vec4 stA = fetchNodeState(aEdgeIdx.x);
  vec4 stB = fetchNodeState(aEdgeIdx.y);
  float cA = floor(stA.r * 255.0 + 0.5);
  float cB = floor(stB.r * 255.0 + 0.5);
  float hA = floor(stA.g * 255.0 + 0.5);
  float hB = floor(stB.g * 255.0 + 0.5);
  float dimA = step(0.5, mod(floor(hA / 2.0), 2.0));
  float dimB = step(0.5, mod(floor(hB / 2.0), 2.0));

  vec3 col = mix(vec3(0.36, 0.29, 0.21), eInfo.rgb, hasMotif * 0.65);
  float alpha = mix(0.56, 0.72, hasMotif);
  float halfWidthPx = mix(0.95, 1.15, hasMotif);

  if (isGateCross > 0.5) {
    col = mix(vec3(0.76, 0.74, 0.70), vec3(0.37, 0.82, 0.71), clamp(uGateOpen, 0.0, 1.0));
    alpha = mix(0.42, 0.68, clamp(uGateOpen, 0.0, 1.0));
    halfWidthPx = 1.25;
  }
  if (cA >= 2.5 && cB >= 2.5) {
    // Active open-to-open molten brass ribbon.
    col = vec3(0.95, 0.76, 0.35);
    alpha = 0.96;
    halfWidthPx = 2.0;
  } else if ((cA >= 1.5 && cB >= 1.5) || isRouteEdge > 0.5) {
    // Planned or shortest-path preview ribbon.
    col = vec3(0.45, 0.82, 1.0);
    alpha = 0.94;
    halfWidthPx = 2.1;
  } else if ((cA >= 2.5 && cB >= 0.5) || (cB >= 2.5 && cA >= 0.5)) {
    // Frontier reachable ribbon.
    col = vec3(0.65, 0.49, 0.26);
    alpha = 0.82;
    halfWidthPx = 1.45;
  } else if (dimA > 0.5 && dimB > 0.5) {
    alpha *= 0.20;
  }

  vec2 aPx = (aEdgeA - uCenter) * uScale + uViewSize * 0.5;
  vec2 bPx = (aEdgeB - uCenter) * uScale + uViewSize * 0.5;
  vec2 seg = bPx - aPx;
  float len = max(length(seg), 0.001);
  vec2 dir = seg / len;
  vec2 nrm = vec2(-dir.y, dir.x);

  float t = position.x;
  float side = position.y;
  vec2 ptPx = mix(aPx, bPx, t) + nrm * (side * halfWidthPx * 1.45);
  vec2 ndc = (ptPx / uViewSize) * 2.0 - 1.0;
  ndc.y = -ndc.y;

  vSide = side;
  vColor = col;
  vAlpha = alpha;
  float z = (cA >= 2.5 && cB >= 2.5) || isRouteEdge > 0.5 ? 0.55 : 0.65;
  gl_Position = vec4(ndc, z, 1.0);
}
`;

const EDGE_FRAG = /* glsl */ `
precision highp float;

varying float vSide;
varying vec3 vColor;
varying float vAlpha;

void main() {
  float core = 1.0 - smoothstep(0.25, 1.0, abs(vSide));
  float a = vAlpha * core;
  if (a < 0.015) discard;
  gl_FragColor = vec4(vColor, a);
}
`;

export interface EdgeMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly edgeTex: THREE.DataTexture;
  readonly edgeBytes: Uint8Array;
  uploadRouteEdges(payload: GraphScenePayload, routeRawIds: readonly number[]): void;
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
    if (payload.edgeMotifRgb !== null && (fl & 2) !== 0) {
      edgeBytes[o] = payload.edgeMotifRgb[i * 3] ?? 120;
      edgeBytes[o + 1] = payload.edgeMotifRgb[i * 3 + 1] ?? 100;
      edgeBytes[o + 2] = payload.edgeMotifRgb[i * 3 + 2] ?? 80;
    } else {
      edgeBytes[o] = 110;
      edgeBytes[o + 1] = 92;
      edgeBytes[o + 2] = 68;
    }
    edgeBytes[o + 3] = fl;
  }
  edgeTex.needsUpdate = true;

  const geom = scope.createBufferGeometry();
  const quad = new Float32Array([
    0, -1, 0, 1, -1, 0, 1, 1, 0,
    0, -1, 0, 1, 1, 0, 0, 1, 0,
  ]);
  geom.setAttribute("position", new THREE.BufferAttribute(quad, 3));

  const aBuf = new Float32Array(eCount * 2);
  const bBuf = new Float32Array(eCount * 2);
  const idxBuf = new Float32Array(eCount * 2);
  const serialBuf = new Float32Array(eCount);
  for (let i = 0; i < payload.edgeCount; i += 1) {
    const da = payload.edgeFromDense[i] ?? 0;
    const db = payload.edgeToDense[i] ?? 0;
    aBuf[i * 2] = payload.posX[da] ?? 0;
    aBuf[i * 2 + 1] = payload.posY[da] ?? 0;
    bBuf[i * 2] = payload.posX[db] ?? 0;
    bBuf[i * 2 + 1] = payload.posY[db] ?? 0;
    idxBuf[i * 2] = da;
    idxBuf[i * 2 + 1] = db;
    serialBuf[i] = i;
  }

  geom.setAttribute("aEdgeA", new THREE.InstancedBufferAttribute(aBuf, 2));
  geom.setAttribute("aEdgeB", new THREE.InstancedBufferAttribute(bBuf, 2));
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
      uScale: { value: 4.0 },
      uViewSize: { value: new THREE.Vector2(1280, 720) },
      uStateTex: { value: stateTex },
      uStateTexSize: { value: new THREE.Vector2(stateTexWidth, stateTexHeight) },
      uEdgeTex: { value: edgeTex },
      uEdgeTexSize: { value: new THREE.Vector2(width, height) },
      uGateOpen: { value: 0 },
    },
  });

  const mesh = scope.own(new THREE.InstancedMesh(geom, material, payload.edgeCount));
  mesh.frustumCulled = false;
  mesh.renderOrder = 2;

  const uploadRouteEdges = (graph: GraphScenePayload, routeRawIds: readonly number[]): void => {
    const routeSet = new Set<number>(routeRawIds);
    for (let i = 0; i < graph.edgeCount; i += 1) {
      const da = graph.edgeFromDense[i] ?? -1;
      const db = graph.edgeToDense[i] ?? -1;
      const ra = graph.rawIds[da] ?? -1;
      const rb = graph.rawIds[db] ?? -1;
      const onRoute = routeSet.size >= 2 && routeSet.has(ra) && routeSet.has(rb);
      const fl = baseFlags[i] ?? 0;
      edgeBytes[i * 4 + 3] = onRoute ? fl | 4 : fl;
    }
    edgeTex.needsUpdate = true;
  };

  return { mesh, material, edgeTex, edgeBytes, uploadRouteEdges };
}
