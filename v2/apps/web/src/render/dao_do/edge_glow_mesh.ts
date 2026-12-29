/**
 * Additive Gaussian beam-glow instanced pass matching v1 `dao_do_canvas.gd`
 * `_static_halo_rid` (`10.5px` motif, `12px` frontier, `19.9..21.6px` route/plan,
 * `28.2px` wide + `14.1px` hot molten-gold open glow).
 *
 * Shares the indexed strip vertex/index `BufferAttribute`s, `uStateTex`, and `uEdgeTex`
 * owned by `edge_mesh.ts`, splits curved vs straight edges (`EDGE_STRAIGHT`), uses
 * CPU-precomputed arc params `(t1, dt, ra, rb)` with analytic tangents and screen-AABB
 * vertex reject culling, and populates compact glow instance buffers strictly with
 * active/glowing edges (motif, trunk, route, or open-endpoint edges).
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { EDGE_TONE_GLSL } from "./edge_tones.js";
import { DEFAULT_OPEN_SCALE } from "./types.js";

const EDGE_GLOW_VERT = /* glsl */ `
${EDGE_TONE_GLSL}
#ifdef EDGE_STRAIGHT
attribute vec2 aEdgeA;
attribute vec2 aEdgeB;
#else
attribute vec2 aEdgeArc;
attribute vec4 aEdgeArcParams;
attribute vec4 aEdgeBounds;
#endif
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

vec4 fetchNodeState(float idx) {
  float i = floor(idx + 0.5);
  float tx = mod(i, uStateTexSize.x);
  float ty = floor(i / uStateTexSize.x);
  return texture2D(uStateTex, (vec2(tx, ty) + 0.5) / uStateTexSize);
}

void main() {
  // Screen-space AABB reject BEFORE all 3 vertex texture fetches.
#ifdef EDGE_STRAIGHT
  vec2 bbMinW = min(aEdgeA, aEdgeB);
  vec2 bbMaxW = max(aEdgeA, aEdgeB);
#else
  vec2 bbMinW = aEdgeBounds.xy;
  vec2 bbMaxW = aEdgeBounds.zw;
#endif
  float maxPadPx = max(16.0, uScale * 0.68 * 0.75 + 2.0);
  vec2 bbMinPx = (bbMinW - uCenter) * uScale + uViewSize * 0.5;
  vec2 bbMaxPx = (bbMaxW - uCenter) * uScale + uViewSize * 0.5;
  if (bbMaxPx.x < -maxPadPx || bbMinPx.x > uViewSize.x + maxPadPx ||
      bbMaxPx.y < -maxPadPx || bbMinPx.y > uViewSize.y + maxPadPx) {
    vSide = 2.0;
    vAlong = 0.0;
    vColor = vec3(0.0);
    vAlpha = 0.0;
    vHotAllocated = 0.0;
    vLodAlpha = 0.0;
    gl_Position = vec4(2.0, 2.0, 2.0, 1.0);
    return;
  }

  float es = floor(aEdgeSerial + 0.5);
  vec4 eInfo = texture2D(uEdgeTex, (vec2(mod(es, uEdgeTexSize.x), floor(es / uEdgeTexSize.x)) + 0.5) / uEdgeTexSize);
  float eFlags = floor(eInfo.a * 255.0 + 0.5);
  float hasMotif = step(0.5, mod(floor(eFlags / 2.0), 2.0));
  float isRouteEdge = step(0.5, mod(floor(eFlags / 4.0), 2.0));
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
    widthPx = clamp(uScale * 0.40, 4.8, 14.0);
    col = FRONTIER_GLOW;
    alpha = mix(FRONTIER_GLOW_ALPHA.x, FRONTIER_GLOW_ALPHA.y, isM) * lodAlpha;
  } else if (isTrunk > 0.5) {
    widthPx = clamp(uScale * 0.36, 3.8, 13.5);
    col = mix(hasMotif > 0.5 ? eInfo.rgb : vec3(1.0, 1.0, 1.0), TRUNK_GLOW, 0.52);
    alpha = mix(TRUNK_GLOW_ALPHA.x, TRUNK_GLOW_ALPHA.y, isM) * lodAlpha;
    if (dimA > 0.5 && dimB > 0.5) alpha *= mix(DIM_FACTOR.x, DIM_FACTOR.y, isM);
  } else if (hasMotif > 0.5) {
    widthPx = clamp(uScale * 0.30, 2.8, 10.5);
    col = eInfo.rgb;
    alpha = mix(MOTIF_GLOW_ALPHA.x, MOTIF_GLOW_ALPHA.y, isM) * lodAlpha;
    if (dimA > 0.5 && dimB > 0.5) alpha *= mix(DIM_FACTOR.x, DIM_FACTOR.y, isM);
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
#ifdef EDGE_STRAIGHT
  vec2 wPos = mix(aEdgeA, aEdgeB, t);
  vec2 seg = (aEdgeB - aEdgeA) * uScale;
#else
  float ang = aEdgeArcParams.x + aEdgeArcParams.y * t;
  float rad = mix(aEdgeArcParams.z, aEdgeArcParams.w, t);
  float ca = cos(ang);
  float sa = sin(ang);
  vec2 wPos = aEdgeArc + vec2(ca, sa) * rad;
  float dr = aEdgeArcParams.w - aEdgeArcParams.z;
  float tangScale = rad * aEdgeArcParams.y;
  vec2 seg = vec2(dr * ca - tangScale * sa, dr * sa + tangScale * ca) * uScale;
#endif

  vec2 ptPx = (wPos - uCenter) * uScale + uViewSize * 0.5;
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

// Opacities are authored for v1's sRGB additive blending; linearized so <colorspace_fragment> gives them back 1:1.
float srgbToLin1(float s) {
  float c = clamp(s, 0.0, 1.0);
  return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4);
}

void main() {
  float d = abs(vSide);
  if (d > 1.0 || vAlpha < 0.005) discard;
  float env = exp(-d * d * 4.2) * (1.0 - smoothstep(0.72, 1.0, d));
  vec3 rgb = toLin(vColor) * srgbToLin1(vAlpha * env);
  if (vHotAllocated > 0.5) {
    float hotEnv = exp(-d * d * 15.0) * (1.0 - smoothstep(0.45, 0.72, d));
    rgb += toLin(vec3(1.0, 0.882, 0.541)) * srgbToLin1(0.52 * vLodAlpha * hotEnv);
  }
  float peak = max(rgb.r, max(rgb.g, rgb.b));
  if (peak < 0.0003) discard; // below one 8-bit sRGB step
  gl_FragColor = vec4(rgb, 1.0);
  #include <colorspace_fragment>
}
`;

/** Source instanced attribute buffers for a curved or straight edge partition. */
export interface EdgePartitionSource {
  readonly count: number;
  readonly baseGeom: THREE.BufferGeometry;
  readonly aBuf: Float32Array | null;
  readonly bBuf: Float32Array | null;
  readonly idxBuf: Float32Array;
  readonly serialBuf: Float32Array;
  readonly arcBuf: Float32Array | null;
  readonly arcParamsBuf: Float32Array | null;
  readonly boundsBuf: Float32Array | null;
}

export interface EdgeGlowMeshHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly curvedMesh: THREE.InstancedMesh | null;
  readonly straightMesh: THREE.InstancedMesh | null;
  updateActiveEdges(
    curvedIndices: Int32Array,
    curvedCount: number,
    straightIndices: Int32Array,
    straightCount: number,
  ): void;
}

function markPrefixDirty(attr: THREE.InstancedBufferAttribute, count: number): void {
  attr.clearUpdateRanges();
  if (count > 0) {
    attr.addUpdateRange(0, count * attr.itemSize);
  }
  attr.needsUpdate = true;
}

interface GlowPartitionHandle {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  update(indices: Int32Array, count: number): void;
}

function createGlowPartition(
  scope: ResourceScope,
  src: EdgePartitionSource,
  isStraight: boolean,
  sharedUniforms: Record<string, THREE.IUniform> | null,
  stateTex: THREE.DataTexture,
  stateTexWidth: number,
  stateTexHeight: number,
  edgeTex: THREE.DataTexture,
  edgeTexWidth: number,
  edgeTexHeight: number,
): GlowPartitionHandle {
  const cap = Math.max(src.count, 1);
  const geom = scope.createBufferGeometry();
  const posAttr = src.baseGeom.getAttribute("position");
  if (posAttr !== undefined) {
    geom.setAttribute("position", posAttr);
  }
  const idxAttr = src.baseGeom.getIndex();
  if (idxAttr !== null) {
    geom.setIndex(idxAttr);
  }

  const idxBuf = new Float32Array(cap * 2);
  const serialBuf = new Float32Array(cap);
  const idxInstAttr = new THREE.InstancedBufferAttribute(idxBuf, 2);
  const serialAttr = new THREE.InstancedBufferAttribute(serialBuf, 1);
  geom.setAttribute("aEdgeIdx", idxInstAttr);
  geom.setAttribute("aEdgeSerial", serialAttr);

  const aBuf = isStraight ? new Float32Array(cap * 2) : null;
  const bBuf = isStraight ? new Float32Array(cap * 2) : null;
  const aAttr = aBuf !== null ? new THREE.InstancedBufferAttribute(aBuf, 2) : null;
  const bAttr = bBuf !== null ? new THREE.InstancedBufferAttribute(bBuf, 2) : null;
  if (aAttr !== null && bAttr !== null) {
    geom.setAttribute("aEdgeA", aAttr);
    geom.setAttribute("aEdgeB", bAttr);
  }

  const arcBuf = !isStraight ? new Float32Array(cap * 2) : null;
  const arcParamsBuf = !isStraight ? new Float32Array(cap * 4) : null;
  const boundsBuf = !isStraight ? new Float32Array(cap * 4) : null;
  const arcAttr = arcBuf !== null ? new THREE.InstancedBufferAttribute(arcBuf, 2) : null;
  const arcParamsAttr = arcParamsBuf !== null ? new THREE.InstancedBufferAttribute(arcParamsBuf, 4) : null;
  const boundsAttr = boundsBuf !== null ? new THREE.InstancedBufferAttribute(boundsBuf, 4) : null;
  if (arcAttr !== null && arcParamsAttr !== null && boundsAttr !== null) {
    geom.setAttribute("aEdgeArc", arcAttr);
    geom.setAttribute("aEdgeArcParams", arcParamsAttr);
    geom.setAttribute("aEdgeBounds", boundsAttr);
  }

  const uniforms: Record<string, THREE.IUniform> = sharedUniforms ?? {
    uCenter: { value: new THREE.Vector2(0, 0) },
    uScale: { value: DEFAULT_OPEN_SCALE },
    uViewSize: { value: new THREE.Vector2(1280, 720) },
    uStateTex: { value: stateTex },
    uStateTexSize: { value: new THREE.Vector2(stateTexWidth, stateTexHeight) },
    uEdgeTex: { value: edgeTex },
    uEdgeTexSize: { value: new THREE.Vector2(edgeTexWidth, edgeTexHeight) },
    uMasteryMode: { value: 0 },
  };
  const material = scope.createShaderMaterial({
    vertexShader: EDGE_GLOW_VERT,
    fragmentShader: EDGE_GLOW_FRAG,
    defines: isStraight ? { EDGE_STRAIGHT: 1 } : {},
    side: THREE.DoubleSide,
    transparent: true,
    blending: THREE.AdditiveBlending,
    depthTest: false,
    depthWrite: false,
    uniforms,
  });
  if (sharedUniforms !== null) {
    material.uniforms = sharedUniforms;
  }

  const mesh = scope.own(new THREE.InstancedMesh(geom, material, cap));
  mesh.frustumCulled = false;
  mesh.renderOrder = 1.5;
  mesh.count = 0;

  const update = (indices: Int32Array, count: number): void => {
    const safeCount = Math.max(0, Math.min(count, src.count));
    for (let o = 0; o < safeCount; o += 1) {
      const si = indices[o] ?? 0;
      const o2 = o * 2;
      const s2 = si * 2;
      idxBuf[o2] = src.idxBuf[s2] ?? 0;
      idxBuf[o2 + 1] = src.idxBuf[s2 + 1] ?? 0;
      serialBuf[o] = src.serialBuf[si] ?? 0;
      if (aBuf !== null && bBuf !== null && src.aBuf !== null && src.bBuf !== null) {
        aBuf[o2] = src.aBuf[s2] ?? 0;
        aBuf[o2 + 1] = src.aBuf[s2 + 1] ?? 0;
        bBuf[o2] = src.bBuf[s2] ?? 0;
        bBuf[o2 + 1] = src.bBuf[s2 + 1] ?? 0;
      }
      if (
        arcBuf !== null &&
        arcParamsBuf !== null &&
        boundsBuf !== null &&
        src.arcBuf !== null &&
        src.arcParamsBuf !== null &&
        src.boundsBuf !== null
      ) {
        const o4 = o * 4;
        const s4 = si * 4;
        arcBuf[o2] = src.arcBuf[s2] ?? 0;
        arcBuf[o2 + 1] = src.arcBuf[s2 + 1] ?? 0;
        arcParamsBuf[o4] = src.arcParamsBuf[s4] ?? 0;
        arcParamsBuf[o4 + 1] = src.arcParamsBuf[s4 + 1] ?? 0;
        arcParamsBuf[o4 + 2] = src.arcParamsBuf[s4 + 2] ?? 0;
        arcParamsBuf[o4 + 3] = src.arcParamsBuf[s4 + 3] ?? 0;
        boundsBuf[o4] = src.boundsBuf[s4] ?? 0;
        boundsBuf[o4 + 1] = src.boundsBuf[s4 + 1] ?? 0;
        boundsBuf[o4 + 2] = src.boundsBuf[s4 + 2] ?? 0;
        boundsBuf[o4 + 3] = src.boundsBuf[s4 + 3] ?? 0;
      }
    }
    mesh.count = safeCount;
    if (safeCount > 0) {
      markPrefixDirty(idxInstAttr, safeCount);
      markPrefixDirty(serialAttr, safeCount);
      if (aAttr !== null && bAttr !== null) {
        markPrefixDirty(aAttr, safeCount);
        markPrefixDirty(bAttr, safeCount);
      }
      if (arcAttr !== null && arcParamsAttr !== null && boundsAttr !== null) {
        markPrefixDirty(arcAttr, safeCount);
        markPrefixDirty(arcParamsAttr, safeCount);
        markPrefixDirty(boundsAttr, safeCount);
      }
    }
  };

  return { mesh, material, update };
}

/**
 * Creates the additive Gaussian beam-glow instanced pass sharing strip vertex/index buffers
 * and state/edge textures from `edge_mesh.ts`, rendering strictly active/glowing edges.
 */
export function createEdgeGlowMesh(
  scope: ResourceScope,
  curvedSrc: EdgePartitionSource | null,
  straightSrc: EdgePartitionSource | null,
  fallbackGeom: THREE.BufferGeometry,
  stateTex: THREE.DataTexture,
  stateTexWidth: number,
  stateTexHeight: number,
  edgeTex: THREE.DataTexture,
  edgeTexWidth: number,
  edgeTexHeight: number,
): EdgeGlowMeshHandle {
  const curvedPart =
    curvedSrc !== null && curvedSrc.count > 0
      ? createGlowPartition(
          scope,
          curvedSrc,
          false,
          null,
          stateTex,
          stateTexWidth,
          stateTexHeight,
          edgeTex,
          edgeTexWidth,
          edgeTexHeight,
        )
      : null;

  const straightPart =
    straightSrc !== null && straightSrc.count > 0
      ? createGlowPartition(
          scope,
          straightSrc,
          true,
          curvedPart?.material.uniforms ?? null,
          stateTex,
          stateTexWidth,
          stateTexHeight,
          edgeTex,
          edgeTexWidth,
          edgeTexHeight,
        )
      : null;

  // Handle empty-graph fallback (0 curved, 0 straight edges).
  if (curvedPart === null && straightPart === null) {
    const material = scope.createShaderMaterial({
      vertexShader: EDGE_GLOW_VERT,
      fragmentShader: EDGE_GLOW_FRAG,
      defines: { EDGE_STRAIGHT: 1 },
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
    const mesh = scope.own(new THREE.InstancedMesh(fallbackGeom, material, 0));
    mesh.frustumCulled = false;
    mesh.renderOrder = 1.5;
    return {
      mesh,
      material,
      curvedMesh: null,
      straightMesh: null,
      updateActiveEdges: () => {},
    };
  }

  const rootPart = curvedPart ?? straightPart!;
  if (curvedPart !== null && straightPart !== null) {
    curvedPart.mesh.add(straightPart.mesh);
  }

  const updateActiveEdges = (
    curvedIndices: Int32Array,
    curvedCount: number,
    straightIndices: Int32Array,
    straightCount: number,
  ): void => {
    curvedPart?.update(curvedIndices, curvedCount);
    straightPart?.update(straightIndices, straightCount);
  };

  return {
    mesh: rootPart.mesh,
    material: rootPart.material,
    curvedMesh: curvedPart?.mesh ?? null,
    straightMesh: straightPart?.mesh ?? null,
    updateActiveEdges,
  };
}
