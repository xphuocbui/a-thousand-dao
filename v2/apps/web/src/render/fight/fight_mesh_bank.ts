/**
 * Pooled shader & sprite mesh bank for `FightScene` — registers all 17 ported GLSL shaders
 * (`duel_scroll_backdrop` + 16 `vfx_*`), `BOLT_POOL_SIZE` projectile sprite meshes, status-aura sprites,
 * companion strike sprite, xianxia rig sprite, tribulation storm/pillar/seal sprites,
 * and the pooled `InstancedMesh` particle buffer strictly inside `ResourceScope`.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { SEMANTIC_RGB, type Rgb } from "./palette.js";
import { FIGHT_INSTANCED_PARTICLE_FRAG, FIGHT_INSTANCED_VERT, FIGHT_QUAD_VERT } from "./shaders/common.js";
import { FIGHT_SHADERS } from "./shaders/index.js";
import { BOLT_POOL_SIZE, DUEL_HALF_X, DUEL_HALF_Y } from "./fight_constants.js";
export { BOLT_POOL_SIZE };

export const PARTICLE_POOL_SIZE = 64;
export const STATUS_AURA_POOL_PER_SIDE = 4;

/**
 * Un-premultiplying sRGB shader for the 14 RGBA xianxia support rigs (RC07-P1-13).
 * Matches `FRAME_OVERLAY_FRAG`: premultiplied upload prevents transparent-black bilinear
 * halos, while dividing out `tex.a` before `NormalBlending` avoids `a²` edge darkening.
 */
const XIANXIA_RIG_FRAG = /* glsl */ `
  uniform sampler2D uTexture;
  uniform vec3 uTint;
  uniform float uOpacity;
  varying vec2 vUv;
  void main() {
    vec4 tex = texture2D(uTexture, vec2(vUv.x, 1.0 - vUv.y));
    vec3 rgb = min(tex.rgb / max(tex.a, 0.0039), vec3(1.0));
    gl_FragColor = vec4(rgb * uTint, tex.a * uOpacity);
  }
`;

/** Sets a `vec3` uniform in place when possible to avoid per-frame allocations. */
export function setV3(mat: THREE.ShaderMaterial | undefined, name: string, rgb: Rgb): void {
  const u = mat?.uniforms[name];
  if (u === undefined) return;
  if (u.value instanceof THREE.Vector3) {
    u.value.set(rgb[0], rgb[1], rgb[2]);
  } else {
    u.value = new THREE.Vector3(rgb[0], rgb[1], rgb[2]);
  }
}

/** Sets a `float` uniform safely when present. */
export function setF(mat: THREE.ShaderMaterial | undefined, name: string, v: number): void {
  const u = mat?.uniforms[name];
  if (u !== undefined) {
    u.value = v;
  }
}

export interface FightMeshBank {
  readonly blankTex: THREE.DataTexture;
  readonly meshes: Map<string, THREE.Mesh>;
  readonly mats: Map<string, THREE.ShaderMaterial>;
  readonly boltMeshes: THREE.Mesh[];
  readonly boltMats: THREE.ShaderMaterial[];
  readonly projSpriteMeshes: THREE.Mesh[];
  readonly projSpriteMats: THREE.ShaderMaterial[];
  readonly statusAuraMeshes: Readonly<{ A: THREE.Mesh[]; B: THREE.Mesh[] }>;
  readonly statusAuraMats: Readonly<{ A: THREE.MeshBasicMaterial[]; B: THREE.MeshBasicMaterial[] }>;
  readonly companionMesh: THREE.Mesh;
  readonly companionMat: THREE.MeshBasicMaterial;
  readonly xianxiaRigMesh: THREE.Mesh;
  readonly xianxiaRigMat: THREE.ShaderMaterial;
  readonly tribVortexMesh: THREE.Mesh;
  readonly tribVortexMat: THREE.MeshBasicMaterial;
  readonly tribPillarMesh: THREE.Mesh;
  readonly tribPillarMat: THREE.MeshBasicMaterial;
  readonly tribSealMesh: THREE.Mesh;
  readonly tribSealMat: THREE.MeshBasicMaterial;
  readonly particleMesh: THREE.InstancedMesh;
  readonly particleMat: THREE.ShaderMaterial;
  readonly particleColors: Float32Array;
  readonly particlePhases: Float32Array;
  readonly particleUseTex: Float32Array;
  readonly colorAttr: THREE.InstancedBufferAttribute;
  readonly phaseAttr: THREE.InstancedBufferAttribute;
  readonly useTexAttr: THREE.InstancedBufferAttribute;
}

function createSharedQuad(scope: ResourceScope): THREE.BufferGeometry {
  const g = scope.createBufferGeometry();
  g.setAttribute(
    "position",
    new THREE.BufferAttribute(
      new Float32Array([-0.5, -0.5, 0, 0.5, -0.5, 0, 0.5, 0.5, 0, -0.5, 0.5, 0]),
      3,
    ),
  );
  g.setAttribute("uv", new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2));
  g.setIndex(new THREE.BufferAttribute(new Uint16Array([0, 1, 2, 0, 2, 3]), 1));
  return g;
}

function buildShaderMesh(
  scope: ResourceScope,
  geom: THREE.BufferGeometry,
  name: string,
  uniforms: Record<string, THREE.IUniform>,
  z: number,
  renderOrder: number,
): { readonly mesh: THREE.Mesh; readonly mat: THREE.ShaderMaterial } {
  const def = FIGHT_SHADERS[name];
  if (def === undefined) {
    throw new Error(`Missing ported shader "${name}"`);
  }
  const mat = scope.createShaderMaterial({
    vertexShader: def.vertexShader,
    fragmentShader: def.fragmentShader,
    transparent: def.transparent,
    depthWrite: false,
    blending: def.additive ? THREE.AdditiveBlending : THREE.NormalBlending,
    uniforms,
  });
  const mesh = new THREE.Mesh(geom, mat);
  mesh.position.z = z;
  mesh.renderOrder = renderOrder;
  return { mesh, mat };
}

function buildSpriteMesh(
  scope: ResourceScope,
  geom: THREE.BufferGeometry,
  blankTex: THREE.DataTexture,
  additive: boolean,
  z: number,
  renderOrder: number,
): { readonly mesh: THREE.Mesh; readonly mat: THREE.MeshBasicMaterial } {
  const mat = scope.createMeshBasicMaterial({
    map: blankTex,
    transparent: true,
    depthWrite: false,
    opacity: 0,
    blending: additive ? THREE.AdditiveBlending : THREE.NormalBlending,
  });
  const mesh = new THREE.Mesh(geom, mat);
  mesh.position.z = z;
  mesh.renderOrder = renderOrder;
  mesh.visible = false;
  return { mesh, mat };
}

/** Allocates and attaches all fight shader meshes, textured rigs, and pooled particle `InstancedMesh`. */
export function createFightMeshBank(scope: ResourceScope, scene: THREE.Scene): FightMeshBank {
  const blankTex = scope.createDataTexture(
    new Uint8Array([255, 255, 255, 0]),
    1,
    1,
    THREE.RGBAFormat,
    THREE.UnsignedByteType,
  );
  blankTex.needsUpdate = true;

  const quad = createSharedQuad(scope);
  const meshes = new Map<string, THREE.Mesh>();
  const mats = new Map<string, THREE.ShaderMaterial>();
  const register = (
    key: string,
    shaderName: string,
    uniforms: Record<string, THREE.IUniform>,
    z: number,
    order: number,
  ) => {
    const { mesh, mat } = buildShaderMesh(scope, quad, shaderName, uniforms, z, order);
    meshes.set(key, mesh);
    mats.set(key, mat);
    scene.add(mesh);
    return { mesh, mat };
  };

  const bd = register("backdrop", "duel_scroll_backdrop", {
    uTexture: { value: blankTex }, uTime: { value: 0 }, uUseTexture: { value: 0 },
    uIsTribulation: { value: 0 }, uReducedMotion: { value: 0 },
    uRegionTint: { value: new THREE.Vector3(...SEMANTIC_RGB.rosewood) },
    uDesaturate: { value: 0.35 }, uExposure: { value: 0.38 }, uVignetteStrength: { value: 0.85 },
    uVignetteColor: { value: new THREE.Vector3(...SEMANTIC_RGB.recess) },
    uTribPrimary: { value: new THREE.Vector3(...SEMANTIC_RGB.thunderViolet) },
    uTribShadow: { value: new THREE.Vector3(...SEMANTIC_RGB.stormSky) },
    uRectAspect: { value: 3.1 }, uTexAspect: { value: 2.91 },
  }, -2.0, 0);
  bd.mesh.scale.set(DUEL_HALF_X * 3.6, DUEL_HALF_Y * 3.6, 1);

  const dom = register("domain", "vfx_domain_wash", {
    uTexture: { value: blankTex }, uHasTexture: { value: 0 }, uProgress: { value: 0.5 },
    uDimStrength: { value: 0.55 }, uReducedMotion: { value: 0 },
    uTintColor: { value: new THREE.Vector3(...SEMANTIC_RGB.brass) },
    uSecondaryColor: { value: new THREE.Vector3(...SEMANTIC_RGB.parchment) },
    uRectAspect: { value: 16 / 9 }, uTexAspect: { value: 2.6875 }, uModAlpha: { value: 0.65 },
  }, -1.2, 1);
  dom.mesh.scale.set(DUEL_HALF_X * 3.4, DUEL_HALF_Y * 3.4, 1);

  const tribVortex = buildSpriteMesh(scope, quad, blankTex, true, -0.8, 1);
  scene.add(tribVortex.mesh);

  register("dao", "vfx_dao_array", {
    uTime: { value: 0 }, uProgress: { value: 0.4 }, uOpacity: { value: 0.78 },
    uSpinSpeed: { value: 0.85 }, uCounterSpin: { value: 1 }, uSeed: { value: 1 },
    uReducedMotion: { value: 0 }, uSymmetryN: { value: 8 }, uInnerMotif: { value: 0 },
    uOuterBandStyle: { value: 0 }, uRingCount: { value: 3 }, uComplexity: { value: 0.85 },
    uSubCircles: { value: 0.75 },
    uPrimaryColor: { value: new THREE.Vector3(...SEMANTIC_RGB.brass) },
    uAccentColor: { value: new THREE.Vector3(...SEMANTIC_RGB.amber) },
    uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) }, uModAlpha: { value: 1 },
  }, -0.45, 2);

  for (const side of ["A", "B"] as const) {
    register(`aura${side}`, "vfx_aura_column", {
      uTime: { value: 0 }, uProgress: { value: 0.5 }, uOpacity: { value: 0.68 },
      uMode: { value: 4 }, uSeed: { value: side === "A" ? 1 : 4.3 }, uReducedMotion: { value: 0 },
      uIntensity: { value: 0.72 },
      uInkColor: { value: new THREE.Vector3(...SEMANTIC_RGB.ink) },
      uMidColor: { value: new THREE.Vector3(...SEMANTIC_RGB.brass) },
      uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) }, uModAlpha: { value: 1 },
    }, -0.18, 3);

    register(`ward${side}`, "vfx_ward_mandala", {
      uTime: { value: 0 }, uAngleRad: { value: 0 },
      uTintColor: { value: new THREE.Vector3(...SEMANTIC_RGB.brass) },
      uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) },
      uOpacity: { value: 0.62 }, uAbsorbPulse: { value: 0 }, uCrackAmount: { value: 0 },
      uShatterProgress: { value: 0 }, uColourblindDashed: { value: 0 },
      uFrameSize: { value: new THREE.Vector2(240, 320) }, uReducedMotion: { value: 0 },
      uCalmMode: { value: 0 }, uFlashAllowed: { value: 0 },
      uFacing: { value: side === "A" ? 1 : -1 }, uShellTex: { value: blankTex },
      uUseShellTex: { value: 0 }, uHitUv: { value: new THREE.Vector2(0.66, 0.5) },
      uRippleProgress: { value: 1 }, uRippleStrength: { value: 0 }, uCrackLevel: { value: 0 },
      uCrackSeed: { value: side === "A" ? 1.5 : 6.7 }, uModAlpha: { value: 1 },
    }, 0.32, 9);
  }

  register("fissure", "vfx_earth_fissure", {
    uProgress: { value: 0 }, uOpacity: { value: 0.88 }, uReducedMotion: { value: 0 },
    uMidColor: { value: new THREE.Vector3(...SEMANTIC_RGB.amber) },
    uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) },
    uScorchColor: { value: new THREE.Vector3(...SEMANTIC_RGB.scorch) },
    uSeed: { value: 2.1 }, uEnergyBoost: { value: 1.1 }, uModAlpha: { value: 1 },
  }, 1.2, 11);

  register("blade", "vfx_blade_arc", {
    uProgress: { value: 0 }, uOpacity: { value: 0.94 }, uFlipDir: { value: 1 }, uReducedMotion: { value: 0 },
    uInkColor: { value: new THREE.Vector3(...SEMANTIC_RGB.ink) },
    uMidColor: { value: new THREE.Vector3(...SEMANTIC_RGB.parchment) },
    uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) },
    uArcWidth: { value: 0.30 }, uSeed: { value: 1.7 }, uEnergyBoost: { value: 1.2 }, uModAlpha: { value: 1 },
  }, 1.45, 12);

  register("inkRing", "vfx_ink_ring", {
    uProgress: { value: 0.35 }, uOpacity: { value: 0.82 }, uReducedMotion: { value: 0 },
    uRingColor: { value: new THREE.Vector3(...SEMANTIC_RGB.brass) },
    uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) },
    uRingCount: { value: 2 }, uRingThickness: { value: 0.068 }, uSeed: { value: 3.1 }, uModAlpha: { value: 1 },
  }, 1.5, 13);

  register("inkRibbon", "vfx_ink_ribbon", {
    uHeadT: { value: 0.85 }, uTailT: { value: 0 }, uOpacity: { value: 0.9 }, uReducedMotion: { value: 0 },
    uInkColor: { value: new THREE.Vector3(...SEMANTIC_RGB.ink) },
    uMidColor: { value: new THREE.Vector3(...SEMANTIC_RGB.cinnabarLight) },
    uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) },
    uBristleSeed: { value: 1.9 }, uDryBrush: { value: 0.48 }, uModAlpha: { value: 1 },
  }, 1.55, 14);

  register("qiBeam", "vfx_qi_beam", {
    uTime: { value: 0 }, uProgress: { value: 0 }, uOpacity: { value: 0.95 }, uEnergyBoost: { value: 1.3 },
    uBeamStyle: { value: 0 }, uSeed: { value: 1.2 }, uReducedMotion: { value: 0 }, uFlashAllowed: { value: 0 },
    uInkColor: { value: new THREE.Vector3(...SEMANTIC_RGB.ink) },
    uMidColor: { value: new THREE.Vector3(...SEMANTIC_RGB.amber) },
    uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) }, uModAlpha: { value: 1 },
  }, 1.75, 17);

  const tribPillar = buildSpriteMesh(scope, quad, blankTex, true, 1.78, 17);
  const tribSeal = buildSpriteMesh(scope, quad, blankTex, true, 1.80, 18);
  // Xianxia support rigs are RGBA painted props: premultiplied upload + straight sRGB output (no a² darkening).
  const xianxiaRigMat = scope.createShaderMaterial({
    vertexShader: FIGHT_QUAD_VERT,
    fragmentShader: XIANXIA_RIG_FRAG,
    transparent: true,
    depthWrite: false,
    blending: THREE.NormalBlending,
    premultipliedAlpha: false,
    uniforms: {
      uTexture: { value: blankTex },
      uTint: { value: new THREE.Vector3(1, 1, 1) },
      uOpacity: { value: 0 },
    },
  });
  const xianxiaRigMesh = new THREE.Mesh(quad, xianxiaRigMat);
  xianxiaRigMesh.position.z = 1.62;
  xianxiaRigMesh.renderOrder = 15;
  xianxiaRigMesh.visible = false;
  // Companion sprites are alpha-less RGB `512x256` black-backed art (`AdditiveBlending`, matching v1).
  const companion = buildSpriteMesh(scope, quad, blankTex, true, 1.68, 16);
  scene.add(tribPillar.mesh, tribSeal.mesh, xianxiaRigMesh, companion.mesh);

  const statusAuraMeshes: { A: THREE.Mesh[]; B: THREE.Mesh[] } = { A: [], B: [] };
  const statusAuraMats: { A: THREE.MeshBasicMaterial[]; B: THREE.MeshBasicMaterial[] } = { A: [], B: [] };
  for (const side of ["A", "B"] as const) {
    for (let i = 0; i < STATUS_AURA_POOL_PER_SIDE; i += 1) {
      const sp = buildSpriteMesh(scope, quad, blankTex, true, 0.36 + i * 0.01, 10);
      statusAuraMeshes[side].push(sp.mesh);
      statusAuraMats[side].push(sp.mat);
      scene.add(sp.mesh);
    }
  }

  const boltMeshes: THREE.Mesh[] = [];
  const boltMats: THREE.ShaderMaterial[] = [];
  const projSpriteMeshes: THREE.Mesh[] = [];
  const projSpriteMats: THREE.ShaderMaterial[] = [];
  for (let i = 0; i < BOLT_POOL_SIZE; i += 1) {
    const bolt = buildShaderMesh(scope, quad, "vfx_energy_bolt", {
      uTime: { value: 0 }, uMode: { value: 0 }, uProgress: { value: 0 }, uOpacity: { value: 0.95 },
      uSeed: { value: i + 1 }, uReducedMotion: { value: 0 }, uEnergyBoost: { value: 1.2 },
      uInkColor: { value: new THREE.Vector3(...SEMANTIC_RGB.ink) },
      uMidColor: { value: new THREE.Vector3(...SEMANTIC_RGB.amber) },
      uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) }, uModAlpha: { value: 1 },
    }, 1.85 + i * 0.01, 19);
    bolt.mesh.visible = false;
    boltMeshes.push(bolt.mesh);
    boltMats.push(bolt.mat);
    scene.add(bolt.mesh);

    const sprite = buildShaderMesh(scope, quad, "vfx_projectile_sprite", {
      uTexture: { value: blankTex },
      uPrimaryColor: { value: new THREE.Vector3(...SEMANTIC_RGB.brass) },
      uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) },
      uAccentColor: { value: new THREE.Vector3(...SEMANTIC_RGB.amber) },
      uIntensity: { value: 1.1 }, uTime: { value: 0 }, uShimmer: { value: 0.22 },
      uReducedMotion: { value: 0 }, uFlashAllowed: { value: 0 },
      uAlphaScale: { value: 0.95 }, uModAlpha: { value: 1 },
    }, 1.92 + i * 0.01, 20);
    sprite.mesh.visible = false;
    projSpriteMeshes.push(sprite.mesh);
    projSpriteMats.push(sprite.mat);
    scene.add(sprite.mesh);
    if (i === 0) {
      meshes.set("projSprite", sprite.mesh);
      mats.set("projSprite", sprite.mat);
    }
  }

  register("bloom", "vfx_impact_bloom", {
    uProgress: { value: 0 }, uOpacity: { value: 0.85 }, uMode: { value: 0 }, uSeed: { value: 1.4 },
    uReducedMotion: { value: 0 }, uMidColor: { value: new THREE.Vector3(...SEMANTIC_RGB.amber) },
    uCoreColor: { value: new THREE.Vector3(...SEMANTIC_RGB.hotIvory) }, uModAlpha: { value: 1 },
  }, 2.02, 21);

  register("flipbook", "vfx_flipbook", {
    uTexture: { value: blankTex }, uCols: { value: 4 }, uRows: { value: 4 }, uProgress: { value: 0 },
    uBlackKey: { value: 1 }, uEdgeVignette: { value: 1 },
    uTintColor: { value: new THREE.Vector3(1, 1, 1) }, uOpacity: { value: 0.9 }, uModAlpha: { value: 1 },
  }, 2.06, 22);

  register("flipbookAdd", "vfx_flipbook_add", {
    uTexture: { value: blankTex }, uCols: { value: 4 }, uRows: { value: 4 }, uProgress: { value: 0 },
    uBlackKey: { value: 1 }, uEdgeVignette: { value: 1 },
    uTintColor: { value: new THREE.Vector3(1, 1, 1) }, uOpacity: { value: 0.92 }, uModAlpha: { value: 1 },
  }, 2.08, 23);

  register("propBurn", "vfx_prop_burn", {
    uTexture: { value: blankTex }, uTexelSize: { value: new THREE.Vector2(1 / 128, 1 / 128) },
    uDissolve: { value: 0 }, uOpacity: { value: 0.9 }, uBurnDir: { value: 1 }, uSeed: { value: 2.3 },
    uTintColor: { value: new THREE.Vector3(1, 1, 1) }, uTintStrength: { value: 0.25 },
    uRimColor: { value: new THREE.Vector3(...SEMANTIC_RGB.parchment) }, uRimStrength: { value: 0.6 },
    uBurnColor: { value: new THREE.Vector3(...SEMANTIC_RGB.amber) }, uBlackKey: { value: 0 }, uModAlpha: { value: 1 },
  }, 2.12, 24);

  const instGeom = createSharedQuad(scope);
  const particleColors = new Float32Array(PARTICLE_POOL_SIZE * 4);
  const particlePhases = new Float32Array(PARTICLE_POOL_SIZE);
  const particleUseTex = new Float32Array(PARTICLE_POOL_SIZE);
  const colorAttr = new THREE.InstancedBufferAttribute(particleColors, 4);
  const phaseAttr = new THREE.InstancedBufferAttribute(particlePhases, 1);
  const useTexAttr = new THREE.InstancedBufferAttribute(particleUseTex, 1);
  instGeom.setAttribute("aColor", colorAttr);
  instGeom.setAttribute("aPhase", phaseAttr);
  instGeom.setAttribute("aUseTex", useTexAttr);
  const particleMat = scope.createShaderMaterial({
    vertexShader: FIGHT_INSTANCED_VERT,
    fragmentShader: FIGHT_INSTANCED_PARTICLE_FRAG,
    transparent: true,
    depthWrite: false,
    blending: THREE.AdditiveBlending,
    uniforms: { uTexture: { value: blankTex }, uHasTexture: { value: 0 }, uTime: { value: 0 } },
  });
  const particleMesh = scope.own(new THREE.InstancedMesh(instGeom, particleMat, PARTICLE_POOL_SIZE));
  particleMesh.frustumCulled = false;
  particleMesh.renderOrder = 25;
  scene.add(particleMesh);

  return {
    blankTex, meshes, mats, boltMeshes, boltMats, projSpriteMeshes, projSpriteMats,
    statusAuraMeshes, statusAuraMats,
    companionMesh: companion.mesh, companionMat: companion.mat,
    xianxiaRigMesh, xianxiaRigMat,
    tribVortexMesh: tribVortex.mesh, tribVortexMat: tribVortex.mat,
    tribPillarMesh: tribPillar.mesh, tribPillarMat: tribPillar.mat,
    tribSealMesh: tribSeal.mesh, tribSealMat: tribSeal.mat,
    particleMesh, particleMat, particleColors, particlePhases, particleUseTex,
    colorAttr, phaseAttr, useTexAttr,
  };
}
