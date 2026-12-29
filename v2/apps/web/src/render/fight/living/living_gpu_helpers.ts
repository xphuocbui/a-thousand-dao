/**
 * Shared `ResourceScope`-safe Three.js GPU helpers for Living Fighters.
 *
 * Centralizes quad creation, neutral 1x1 fallback `DataTexture`s, non-premultiplied
 * texture upload (critical for `-map.png` where channel A stores `run.y`!),
 * deterministic seeded PRNG, and instanced mote layer construction.
 */

import * as THREE from "three";
import type { ResourceScope } from "../../resource_scope.js";
import { loadImageCached } from "../vfx_recipes_loader.js";
import {
  LIVING_MOTES_FRAG,
  LIVING_MOTES_VERT,
  LIVING_PREMUL_BLEND,
} from "./shaders/living_fighter_shaders.js";

/** Stage coordinate metrics mapping logical pixels onto Three.js world space at `z = 0.25`. */
export interface LivingStageMetrics {
  readonly footX: number;
  readonly groundY: number;
  readonly stageScale: number;
  readonly worldPerPx: number;
  readonly cameraDist?: number;
  /** World Y of the visible stage top on the fighter plane; tall bosses shrink to stay below it. */
  readonly topY?: number;
}

/** Stage px between the ground line and the visible stage top, or `undefined` when the top is unknown. */
export function stageHeadroomPx(m: LivingStageMetrics): number | undefined {
  return m.topY !== undefined && m.topY > m.groundY ? (m.topY - m.groundY) / m.worldPerPx : undefined;
}

/** Per-body-status overlay strengths (`0..1`) rendered inside `living_fighter`. */
export interface BodyStatusStrengths {
  readonly burn: number;
  readonly frost: number;
  readonly poison: number;
  readonly bound: number;
  readonly soul_slip: number;
}

/** Allocates a centered unit quad geometry (`[-w/2, w/2] x [-h/2, h/2]`) owned by `scope`. */
export function createLivingQuadGeometry(
  scope: ResourceScope,
  w = 1,
  h = 1,
): THREE.BufferGeometry {
  const geom = scope.createBufferGeometry();
  const hw = w * 0.5;
  const hh = h * 0.5;
  geom.setAttribute(
    "position",
    new THREE.BufferAttribute(
      new Float32Array([-hw, -hh, 0, hw, -hh, 0, hw, hh, 0, -hw, hh, 0]),
      3,
    ),
  );
  geom.setAttribute(
    "uv",
    new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2),
  );
  geom.setIndex(new THREE.BufferAttribute(new Uint16Array([0, 1, 2, 0, 2, 3]), 1));
  return geom;
}

/** Allocates a 1x1 `NoColorSpace` `DataTexture` with raw RGBA byte values inside `scope`. */
export function createSolidDataTex(
  scope: ResourceScope,
  r: number,
  g: number,
  b: number,
  a: number,
): THREE.DataTexture {
  const tex = scope.createDataTexture(
    new Uint8Array([r, g, b, a]),
    1,
    1,
    THREE.RGBAFormat,
    THREE.UnsignedByteType,
  );
  tex.colorSpace = THREE.NoColorSpace;
  tex.premultiplyAlpha = false;
  tex.generateMipmaps = false;
  tex.minFilter = THREE.LinearFilter;
  tex.magFilter = THREE.LinearFilter;
  tex.wrapS = THREE.ClampToEdgeWrapping;
  tex.wrapT = THREE.ClampToEdgeWrapping;
  tex.needsUpdate = true;
  return tex;
}

/** Deterministic PRNG (Mulberry32) producing reproducible floats in `[0, 1)`. */
export function createSeededRng(seed: number): () => number {
  let state = (Math.trunc(seed) ^ 0x6d2b79f5) >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/**
 * Loads an image via the CPU-only `loadImageCached` and creates a `ResourceScope`-owned
 * `THREE.Texture` with `NoColorSpace` and `premultiplyAlpha = false`.
 *
 * CRITICAL: `-map.png` stores `run.y` in channel A (NOT alpha), so `premultiplyAlpha`
 * MUST stay `false` and `generateMipmaps` MUST stay `false` when `linearDataMap === true`!
 */
export async function loadLivingOwnedTexture(
  url: string,
  scope: ResourceScope,
  isStillAlive: () => boolean,
  linearDataMap = false,
): Promise<THREE.Texture | null> {
  if (url.length === 0 || !isStillAlive()) return null;
  if (typeof Image !== "function") return null;
  const img = await loadImageCached(url);
  if (!isStillAlive() || img === null || img.naturalWidth <= 0 || img.naturalHeight <= 0) {
    return null;
  }
  const tex = scope.createTexture();
  tex.image = img;
  tex.colorSpace = THREE.NoColorSpace;
  tex.premultiplyAlpha = false;
  tex.wrapS = THREE.ClampToEdgeWrapping;
  tex.wrapT = THREE.ClampToEdgeWrapping;
  if (linearDataMap) {
    tex.generateMipmaps = false;
    tex.minFilter = THREE.LinearFilter;
    tex.magFilter = THREE.LinearFilter;
  } else {
    tex.generateMipmaps = true;
    tex.minFilter = THREE.LinearMipmapLinearFilter;
    tex.magFilter = THREE.LinearFilter;
  }
  tex.needsUpdate = true;
  return tex;
}

export interface MoteLayerBundle {
  readonly mesh: THREE.InstancedMesh;
  readonly mat: THREE.ShaderMaterial;
}

/** Creates one `ResourceScope`-owned instanced mote layer matching `living_motes.gdshader`. */
export function createLivingMoteLayer(
  scope: ResourceScope,
  count: number,
  seedVal: number,
  areaPx: readonly [number, number],
  topCutoff: number,
  z: number,
  renderOrder: number,
): MoteLayerBundle {
  const geom = createLivingQuadGeometry(scope, 1, 1);
  const seeds = new Float32Array(count * 4);
  const rng = createSeededRng(seedVal);
  for (let i = 0; i < count; i += 1) {
    seeds[i * 4] = rng();
    seeds[i * 4 + 1] = rng();
    seeds[i * 4 + 2] = rng();
    seeds[i * 4 + 3] = rng();
  }
  geom.setAttribute("aSeed", new THREE.InstancedBufferAttribute(seeds, 4));
  const mat = scope.createShaderMaterial({
    ...LIVING_PREMUL_BLEND,
    vertexShader: LIVING_MOTES_VERT,
    fragmentShader: LIVING_MOTES_FRAG,
    uniforms: {
      uTime: { value: 20 },
      uPower: { value: 0.35 },
      uMoteMode: { value: 0 },
      uColorPrimary: { value: new THREE.Vector3(0.87, 0.34, 0.18) },
      uColorBright: { value: new THREE.Vector3(1.0, 0.88, 0.55) },
      uColorAccent: { value: new THREE.Vector3(0.42, 0.08, 0.05) },
      uTop: { value: topCutoff },
      uArea: { value: new THREE.Vector2(areaPx[0], areaPx[1]) },
      uOpacity: { value: 1.0 },
      uWorldPerPx: { value: 1 / 60 },
    },
  });
  const mesh = scope.own(new THREE.InstancedMesh(geom, mat, count));
  mesh.frustumCulled = false;
  mesh.position.z = z;
  mesh.renderOrder = renderOrder;
  return { mesh, mat };
}

/** Clamps a number to `[lo, hi]`. */
export function clamp01(v: number): number {
  return Math.min(1, Math.max(0, v));
}

/** Safe uniform setters matching `fight_mesh_bank.ts` ergonomics. */
export function setUniformNum(mat: THREE.ShaderMaterial | null, key: string, v: number): void {
  const u = mat?.uniforms[key];
  if (u !== undefined) u.value = v;
}

export function setUniformVec3(
  mat: THREE.ShaderMaterial | null,
  key: string,
  rgb: readonly [number, number, number],
): void {
  const u = mat?.uniforms[key];
  if (u === undefined) return;
  if (u.value instanceof THREE.Vector3) u.value.set(rgb[0], rgb[1], rgb[2]);
  else u.value = new THREE.Vector3(rgb[0], rgb[1], rgb[2]);
}
