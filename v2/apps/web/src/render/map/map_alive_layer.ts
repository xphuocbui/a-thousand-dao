/**
 * Campaign Map Living Layer (`alive_layer.gd` WebGL port).
 *
 * Wires ALL 15 verified `assets/vfx/map/*.webp` ambient textures:
 * - `map_qi_filament_tile.webp` (batched sinuous billowing qi ribbons via `ESSENCE_WEAVE_FRAG`)
 * - `map_spirit_mist_ribbon.webp` (high-altitude drifting cloud-mist ribbons)
 * - `map_spirit_sparkle_cluster.webp` (ambient spirit sparkle micro-motes over rich veins)
 * - All 12 elemental silk sprites (`map_b_am_shadow.webp` .. `map_b_thuy_aqua.webp`) packed
 *   into a single CPU `4x3` atlas (`ResourceScope`-owned GPU texture) floating softly over
 *   high-qi mountain peaks & spirit veins!
 * - Plus delicate ink-brush drifting cranes/birds gliding across the parchment sky.
 *
 * Respects `reducedMotion` (`t = 0`, zero drift). Strictly zero bare GPU allocations outside
 * `ResourceScope`, zero React imports, and zero `THREE.Texture` caching across mounts.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import { loadImageElement } from "./map_assets.js";
import {
  ELEMENT_ORDER,
  buildElementLutCanvas,
  selectQiStreamAnchors,
  type QiStreamAnchor,
  type TerrainExtraData,
} from "./map_binary_data.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import {
  CRANE_FRAG,
  CRANE_VERT,
  ELEM_ATLAS_FRAG,
  ELEM_ATLAS_VERT,
  ESSENCE_WEAVE_FRAG,
  ESSENCE_WEAVE_VERT,
  MIST_FRAG,
  MIST_VERT,
} from "./map_essence_weave_shader.js";

const TEX_QI_FILAMENT_URL = "/assets/vfx/map/map_qi_filament_tile.webp";
const TEX_MIST_RIBBON_URL = "/assets/vfx/map/map_spirit_mist_ribbon.webp";
const TEX_SPARKLE_URL = "/assets/vfx/map/map_spirit_sparkle_cluster.webp";

/** Complete list of all 12 elemental silk-weave sprites under `assets/vfx/map/`. */
export const ELEMENTAL_WEAVE_URLS: readonly string[] = [
  "/assets/vfx/map/map_b_quang_gold.webp", // 0
  "/assets/vfx/map/map_b_moc_jade_a.webp", // 1
  "/assets/vfx/map/map_b_hoa_ember.webp", // 2
  "/assets/vfx/map/map_b_thuy_aqua.webp", // 3
  "/assets/vfx/map/map_b_kim_sword_a.webp", // 4
  "/assets/vfx/map/map_b_tho_amber.webp", // 5
  "/assets/vfx/map/map_b_loi_thunder.webp", // 6
  "/assets/vfx/map/map_b_bang_frost.webp", // 7
  "/assets/vfx/map/map_b_am_shadow.webp", // 8
  "/assets/vfx/map/map_b_phong_wind.webp", // 9
  "/assets/vfx/map/map_b_moc_jade_b.webp", // 10 (secondary wood)
  "/assets/vfx/map/map_b_kim_sword_b.webp", // 11 (secondary metal)
];

/** All 15 verified `assets/vfx/map/*.webp` textures wired by this layer. */
export const ALL_ALIVE_VFX_URLS: readonly string[] = [
  TEX_QI_FILAMENT_URL,
  TEX_MIST_RIBBON_URL,
  TEX_SPARKLE_URL,
  ...ELEMENTAL_WEAVE_URLS,
];

const RIBBON_SEGMENTS = 8;
const MAX_RIBBONS = 96;
const MIST_COUNT = 8;
const SPARKLE_COUNT = 72;
const ELEM_SPRITE_COUNT = 28;
const CRANE_COUNT = 10;

let cachedFilamentImgPromise: Promise<HTMLImageElement | null> | null = null;
let cachedMistImgPromise: Promise<HTMLImageElement | null> | null = null;
let cachedSparkleImgPromise: Promise<HTMLImageElement | null> | null = null;
let cachedElemAtlasPromise: Promise<HTMLCanvasElement | null> | null = null;

function loadElemAtlasCanvas(): Promise<HTMLCanvasElement | null> {
  if (cachedElemAtlasPromise !== null) return cachedElemAtlasPromise;
  cachedElemAtlasPromise = (async (): Promise<HTMLCanvasElement | null> => {
    const imgs = await Promise.all(ELEMENTAL_WEAVE_URLS.map((u) => loadImageElement(u)));
    if (!imgs.some((im) => im !== null)) return null;
    const cell = 64;
    const canvas = document.createElement("canvas");
    canvas.width = cell * 4;
    canvas.height = cell * 3;
    const ctx = canvas.getContext("2d");
    if (ctx === null) return null;
    ctx.fillStyle = "black";
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    for (let i = 0; i < imgs.length; i += 1) {
      const im = imgs[i];
      if (!im) continue;
      const col = i % 4;
      const row = Math.floor(i / 4);
      ctx.drawImage(im, col * cell, row * cell, cell, cell);
    }
    return canvas;
  })().catch(() => {
    cachedElemAtlasPromise = null;
    return null;
  });
  return cachedElemAtlasPromise;
}

export interface AliveLayerStats {
  readonly ribbonCount: number;
  readonly mistCount: number;
  readonly sparkleCount: number;
  readonly elementSpriteCount: number;
  readonly craneCount: number;
  readonly texturesLoaded: number;
}

interface DriftState {
  baseX: number;
  baseY: number;
  speedX: number;
  speedY: number;
  scaleX: number;
  scaleY: number;
  phase: number;
}

/** Owns all ambient living VFX layers inside a single `MapScene` mount. */
export class MapAliveLayer {
  private readonly scope: ResourceScope;
  private readonly dummy = new THREE.Object3D();
  private readonly weaveMat: THREE.ShaderMaterial;
  private readonly weaveGeom: THREE.BufferGeometry;
  private readonly weaveMesh: THREE.Mesh;
  private readonly mistMat: THREE.ShaderMaterial;
  private readonly mistMeshes: THREE.Mesh[] = [];
  private readonly mistDrifts: DriftState[] = [];
  private readonly elemMat: THREE.ShaderMaterial;
  private readonly elemMesh: THREE.InstancedMesh;
  private readonly elemSlots = new Float32Array(ELEM_SPRITE_COUNT);
  private readonly elemAlphas = new Float32Array(ELEM_SPRITE_COUNT);
  private readonly elemPhases = new Float32Array(ELEM_SPRITE_COUNT);
  private readonly sparkleMat: THREE.ShaderMaterial;
  private readonly sparkleMesh: THREE.InstancedMesh;
  private readonly sparkleDrifts: DriftState[] = [];
  private readonly craneMat: THREE.ShaderMaterial;
  private readonly craneMesh: THREE.InstancedMesh;
  private readonly craneDrifts: DriftState[] = [];

  private ribbonCount = 0;
  private texturesLoaded = 0;
  private reducedMotion = false;
  private weaveIntensity = 0.28;
  private disposed = false;

  constructor(scope: ResourceScope, scene: THREE.Scene) {
    this.scope = scope;
    scope.onDispose(() => {
      this.disposed = true;
    });

    const placeholder = scope.createDataTexture(new Uint8Array([0, 0, 0, 255]), 1, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
    placeholder.needsUpdate = true;
    const lutTex = scope.createTexture();
    lutTex.image = buildElementLutCanvas(); lutTex.colorSpace = THREE.SRGBColorSpace;
    lutTex.minFilter = THREE.LinearFilter; lutTex.magFilter = THREE.LinearFilter;
    lutTex.wrapS = THREE.ClampToEdgeWrapping; lutTex.wrapT = THREE.ClampToEdgeWrapping;
    lutTex.flipY = false; lutTex.needsUpdate = true;

    this.weaveGeom = scope.createBufferGeometry();
    this.weaveMat = scope.createShaderMaterial({
      vertexShader: ESSENCE_WEAVE_VERT, fragmentShader: ESSENCE_WEAVE_FRAG,
      transparent: true, depthWrite: false, side: THREE.DoubleSide, blending: THREE.NormalBlending,
      uniforms: { uFilamentTex: { value: placeholder }, uElementLut: { value: lutTex }, uWaveTime: { value: 0 }, uFlowSpeed: { value: 0.42 }, uWarpAmp: { value: 0.12 }, uGlobalOpacity: { value: 0.50 } },
    });
    this.weaveMesh = new THREE.Mesh(this.weaveGeom, this.weaveMat);
    this.weaveMesh.position.z = 0.018; this.weaveMesh.frustumCulled = false; this.weaveMesh.renderOrder = 2; this.weaveMesh.visible = false;
    scene.add(this.weaveMesh);

    const unitQuad = this.makeUnitQuad(scope);
    this.mistMat = scope.createShaderMaterial({
      vertexShader: MIST_VERT, fragmentShader: MIST_FRAG, transparent: true, depthWrite: false,
      uniforms: { uTex: { value: placeholder }, uOpacity: { value: 0.08 }, uTint: { value: new THREE.Vector3(0.95, 0.96, 0.93) } },
    });
    for (let i = 0; i < MIST_COUNT; i += 1) {
      const m = new THREE.Mesh(unitQuad, this.mistMat);
      m.position.z = 0.11; m.renderOrder = 6;
      this.mistDrifts.push({ baseX: (i * 73) % MAP_GRID_WIDTH, baseY: 42 + ((i * 39) % (MAP_GRID_HEIGHT - 84)), speedX: 1.8 + (i % 3) * 0.7, speedY: -0.22 + (i % 2) * 0.44, scaleX: 72 + (i % 3) * 28, scaleY: 20 + (i % 2) * 10, phase: i * 0.13 });
      this.mistMeshes.push(m);
      scene.add(m);
    }

    const elemQuad = this.makeUnitQuad(scope);
    elemQuad.setAttribute("aSlot", new THREE.InstancedBufferAttribute(this.elemSlots, 1));
    elemQuad.setAttribute("aAlpha", new THREE.InstancedBufferAttribute(this.elemAlphas, 1));
    elemQuad.setAttribute("aPhase", new THREE.InstancedBufferAttribute(this.elemPhases, 1));
    this.elemMat = scope.createShaderMaterial({
      vertexShader: ELEM_ATLAS_VERT, fragmentShader: ELEM_ATLAS_FRAG, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
      uniforms: { uAtlasTex: { value: placeholder }, uHasTex: { value: 0 }, uIntensity: { value: 0.28 }, uTime: { value: 0 }, uReducedMotion: { value: 0 } },
    });
    this.elemMesh = scope.own(new THREE.InstancedMesh(elemQuad, this.elemMat, ELEM_SPRITE_COUNT));
    this.elemMesh.count = 0; this.elemMesh.position.z = 0.022; this.elemMesh.frustumCulled = false; this.elemMesh.renderOrder = 2;
    scene.add(this.elemMesh);

    const sparkleQuad = this.makeUnitQuad(scope);
    this.sparkleMat = scope.createShaderMaterial({
      vertexShader: MIST_VERT, fragmentShader: MIST_FRAG, transparent: true, depthWrite: false, blending: THREE.AdditiveBlending,
      uniforms: { uTex: { value: placeholder }, uOpacity: { value: 0.22 }, uTint: { value: new THREE.Vector3(0.96, 0.94, 0.78) } },
    });
    this.sparkleMesh = scope.own(new THREE.InstancedMesh(sparkleQuad, this.sparkleMat, SPARKLE_COUNT));
    this.sparkleMesh.count = 0; this.sparkleMesh.position.z = 0.026; this.sparkleMesh.frustumCulled = false; this.sparkleMesh.renderOrder = 3;
    scene.add(this.sparkleMesh);

    const craneQuad = this.makeUnitQuad(scope);
    const cranePhases = new Float32Array(CRANE_COUNT);
    for (let i = 0; i < CRANE_COUNT; i += 1) {
      cranePhases[i] = i / CRANE_COUNT;
      this.craneDrifts.push({ baseX: 40 + ((i * 57) % (MAP_GRID_WIDTH - 80)), baseY: 50 + ((i * 41) % (MAP_GRID_HEIGHT - 100)), speedX: 3.6 + (i % 3) * 0.9, speedY: -0.5 + (i % 2) * 0.9, scaleX: 2.1 + (i % 2) * 0.6, scaleY: 1.5 + (i % 2) * 0.4, phase: i * 0.37 });
    }
    craneQuad.setAttribute("aPhase", new THREE.InstancedBufferAttribute(cranePhases, 1));
    this.craneMat = scope.createShaderMaterial({
      vertexShader: CRANE_VERT, fragmentShader: CRANE_FRAG, transparent: true, depthWrite: false,
      uniforms: { uTime: { value: 0 }, uReducedMotion: { value: 0 }, uOpacity: { value: 0.42 } },
    });
    this.craneMesh = scope.own(new THREE.InstancedMesh(craneQuad, this.craneMat, CRANE_COUNT));
    this.craneMesh.count = CRANE_COUNT; this.craneMesh.position.z = 0.12; this.craneMesh.frustumCulled = false; this.craneMesh.renderOrder = 7;
    scene.add(this.craneMesh);

    this.update(0, 1);
    void this.loadTexturesAsync();
  }

  /** Populates sinuous qi ribbons, elemental sprites, and sparkles from decoded terrain/qi data. */
  bindTerrainData(extra: TerrainExtraData): void {
    const anchors = selectQiStreamAnchors(extra, MAX_RIBBONS, 0.95);
    this.rebuildWeaveMesh(anchors);
    this.populateElementSpritesAndSparkles(anchors);
  }

  setWeaveIntensity(intensity: number): void {
    this.weaveIntensity = Math.max(0, Math.min(1.5, intensity));
    const uWeave = this.weaveMat.uniforms["uGlobalOpacity"];
    if (uWeave !== undefined) uWeave.value = Math.min(0.95, this.weaveIntensity * 0.78);
    const uElem = this.elemMat.uniforms["uIntensity"];
    if (uElem !== undefined) uElem.value = Math.min(1, 0.24 + this.weaveIntensity * 0.64);
    const uSpark = this.sparkleMat.uniforms["uOpacity"];
    if (uSpark !== undefined) uSpark.value = Math.min(0.72, 0.18 + this.weaveIntensity * 0.45);
  }

  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    const rm = flag ? 1 : 0;
    const em = this.elemMat.uniforms["uReducedMotion"];
    const cm = this.craneMat.uniforms["uReducedMotion"];
    if (em !== undefined) em.value = rm;
    if (cm !== undefined) cm.value = rm;
    if (flag) this.update(0, 1);
  }

  update(animTime: number, pxPerTile: number): void {
    const t = this.reducedMotion ? 0 : animTime;
    const uWt = this.weaveMat.uniforms["uWaveTime"];
    const uEt = this.elemMat.uniforms["uTime"];
    const uCt = this.craneMat.uniforms["uTime"];
    if (uWt !== undefined) uWt.value = t;
    if (uEt !== undefined) uEt.value = t;
    if (uCt !== undefined) uCt.value = t;

    // Subtle mist drift across the continent.
    const mistOp = this.mistMat.uniforms["uOpacity"];
    if (mistOp !== undefined) {
      mistOp.value = Math.max(0.035, Math.min(0.095, 0.085 - (pxPerTile - 2.0) * 0.005));
    }
    for (let i = 0; i < this.mistMeshes.length; i += 1) {
      const m = this.mistMeshes[i]!;
      const d = this.mistDrifts[i]!;
      const tx = ((d.baseX + t * d.speedX) % (MAP_GRID_WIDTH + 120)) - 60;
      const ty = d.baseY + Math.sin(t * 0.18 + d.phase * 6.28) * 6;
      const [wx, wy] = tileToWorld(tx, ty);
      m.position.set(wx, wy, 0.11);
      m.scale.set(d.scaleX * MAP_WORLD_SCALE, d.scaleY * MAP_WORLD_SCALE, 1);
    }

    // Drifting spirit sparkle shimmer.
    for (let i = 0; i < this.sparkleDrifts.length; i += 1) {
      const d = this.sparkleDrifts[i]!;
      const tx = d.baseX + Math.sin(t * 0.5 + d.phase * 6.28) * 1.8;
      const ty = d.baseY - ((t * d.speedY) % 4.0) + 2.0;
      const pulse = 0.65 + 0.35 * Math.sin(t * 1.9 + d.phase * 12.0);
      const [wx, wy] = tileToWorld(tx, ty);
      this.dummy.position.set(wx, wy, 0);
      this.dummy.scale.set(d.scaleX * pulse, d.scaleY * pulse, 1);
      this.dummy.rotation.set(0, 0, t * 0.12 + d.phase * 6.28);
      this.dummy.updateMatrix();
      this.sparkleMesh.setMatrixAt(i, this.dummy.matrix);
    }
    if (this.sparkleDrifts.length > 0) {
      this.sparkleMesh.instanceMatrix.needsUpdate = true;
    }

    // Drifting cranes/birds gliding gently.
    const birdScale = Math.max(0.75, Math.min(2.2, 4.0 / Math.max(pxPerTile, 1.5)));
    for (let i = 0; i < this.craneDrifts.length; i += 1) {
      const d = this.craneDrifts[i]!;
      const tx = ((d.baseX + t * d.speedX) % (MAP_GRID_WIDTH + 60)) - 30;
      const ty = d.baseY + Math.sin(t * 0.35 + d.phase * 6.28) * 4.5;
      const [wx, wy] = tileToWorld(tx, ty);
      this.dummy.position.set(wx, wy, 0);
      this.dummy.scale.set(d.scaleX * MAP_WORLD_SCALE * birdScale, d.scaleY * MAP_WORLD_SCALE * birdScale, 1);
      this.dummy.rotation.set(0, 0, -0.08 * Math.cos(t * 0.35 + d.phase * 6.28));
      this.dummy.updateMatrix();
      this.craneMesh.setMatrixAt(i, this.dummy.matrix);
    }
    this.craneMesh.instanceMatrix.needsUpdate = true;
  }

  stats(): AliveLayerStats {
    return {
      ribbonCount: this.ribbonCount,
      mistCount: this.mistMeshes.length,
      sparkleCount: this.sparkleDrifts.length,
      elementSpriteCount: this.elemMesh.count,
      craneCount: this.craneMesh.count,
      texturesLoaded: this.texturesLoaded,
    };
  }

  private async loadTexturesAsync(): Promise<void> {
    if (cachedFilamentImgPromise === null) cachedFilamentImgPromise = loadImageElement(TEX_QI_FILAMENT_URL);
    if (cachedMistImgPromise === null) cachedMistImgPromise = loadImageElement(TEX_MIST_RIBBON_URL);
    if (cachedSparkleImgPromise === null) cachedSparkleImgPromise = loadImageElement(TEX_SPARKLE_URL);

    const [filImg, mistImg, sparkleImg, elemCanvas] = await Promise.all([
      cachedFilamentImgPromise,
      cachedMistImgPromise,
      cachedSparkleImgPromise,
      loadElemAtlasCanvas(),
    ]);
    if (this.disposed) return;

    if (filImg !== null) {
      const tex = this.scope.createTexture();
      tex.image = filImg;
      tex.colorSpace = THREE.NoColorSpace;
      tex.wrapS = THREE.RepeatWrapping;
      tex.wrapT = THREE.RepeatWrapping;
      tex.minFilter = THREE.LinearFilter;
      tex.magFilter = THREE.LinearFilter;
      tex.needsUpdate = true;
      const u = this.weaveMat.uniforms["uFilamentTex"];
      if (u !== undefined) u.value = tex;
      this.texturesLoaded += 1;
    }
    if (mistImg !== null) {
      const tex = this.scope.createTexture();
      tex.image = mistImg;
      tex.colorSpace = THREE.SRGBColorSpace;
      tex.minFilter = THREE.LinearFilter;
      tex.magFilter = THREE.LinearFilter;
      tex.needsUpdate = true;
      const u = this.mistMat.uniforms["uTex"];
      if (u !== undefined) u.value = tex;
      this.texturesLoaded += 1;
    }
    if (sparkleImg !== null) {
      const tex = this.scope.createTexture();
      tex.image = sparkleImg;
      tex.colorSpace = THREE.SRGBColorSpace;
      tex.minFilter = THREE.LinearFilter;
      tex.magFilter = THREE.LinearFilter;
      tex.needsUpdate = true;
      const u = this.sparkleMat.uniforms["uTex"];
      if (u !== undefined) u.value = tex;
      this.texturesLoaded += 1;
    }
    if (elemCanvas !== null) {
      const tex = this.scope.createTexture();
      tex.image = elemCanvas;
      tex.colorSpace = THREE.SRGBColorSpace;
      tex.minFilter = THREE.LinearFilter;
      tex.magFilter = THREE.LinearFilter;
      tex.needsUpdate = true;
      const u = this.elemMat.uniforms["uAtlasTex"];
      const h = this.elemMat.uniforms["uHasTex"];
      if (u !== undefined) u.value = tex;
      if (h !== undefined) h.value = 1;
      this.texturesLoaded += 12;
    }
  }

  private rebuildWeaveMesh(anchors: readonly QiStreamAnchor[]): void {
    const count = Math.min(anchors.length, MAX_RIBBONS);
    this.ribbonCount = count;
    if (count === 0) {
      this.weaveMesh.visible = false;
      return;
    }
    const vPer = (RIBBON_SEGMENTS + 1) * 2;
    const iPer = RIBBON_SEGMENTS * 6;
    const positions = new Float32Array(count * vPer * 3);
    const uvs = new Float32Array(count * vPer * 2);
    const mods = new Float32Array(count * vPer * 4);
    const indices = new Uint32Array(count * iPer);

    let vc = 0;
    let ic = 0;
    for (let r = 0; r < count; r += 1) {
      const a = anchors[r]!;
      const lenTiles = 11 + Math.min(12, a.density * 5.5);
      const cls = r % 3; // 0 = heavy, 1 = medium, 2 = fine
      const halfWidth = (cls === 0 ? 2.4 : cls === 1 ? 1.5 : 0.85) * MAP_WORLD_SCALE;
      const nx = -a.dirY;
      const ny = a.dirX;
      const base = vc;
      const elNorm = (a.elementIdx + 0.5) / ELEMENT_ORDER.length;
      const brill = Math.min(1, Math.max(0.25, (a.density - 0.85) / 1.1));

      for (let s = 0; s <= RIBBON_SEGMENTS; s += 1) {
        const u = s / RIBBON_SEGMENTS;
        const bend = Math.sin(u * Math.PI * 1.65 + r * 0.9) * 2.8;
        const tx = a.tileX + a.dirX * (u - 0.5) * lenTiles + nx * bend;
        const ty = a.tileY + a.dirY * (u - 0.5) * lenTiles + ny * bend;
        const [wx, wy] = tileToWorld(tx, ty);
        const env = Math.sin(u * Math.PI);
        const perpX = nx * halfWidth;
        const perpY = -ny * halfWidth;

        // Edge -1
        positions[vc * 3] = wx - perpX;
        positions[vc * 3 + 1] = wy - perpY;
        positions[vc * 3 + 2] = 0;
        uvs[vc * 2] = u * 1.6;
        uvs[vc * 2 + 1] = cls * 2.0 + 0.0;
        mods[vc * 4] = elNorm;
        mods[vc * 4 + 1] = u;
        mods[vc * 4 + 2] = brill;
        mods[vc * 4 + 3] = env;
        vc += 1;

        // Edge +1
        positions[vc * 3] = wx + perpX;
        positions[vc * 3 + 1] = wy + perpY;
        positions[vc * 3 + 2] = 0;
        uvs[vc * 2] = u * 1.6;
        uvs[vc * 2 + 1] = cls * 2.0 + 1.0;
        mods[vc * 4] = elNorm;
        mods[vc * 4 + 1] = u;
        mods[vc * 4 + 2] = brill;
        mods[vc * 4 + 3] = env;
        vc += 1;
      }
      for (let s = 0; s < RIBBON_SEGMENTS; s += 1) {
        const b0 = base + s * 2;
        indices[ic++] = b0;
        indices[ic++] = b0 + 1;
        indices[ic++] = b0 + 2;
        indices[ic++] = b0 + 1;
        indices[ic++] = b0 + 3;
        indices[ic++] = b0 + 2;
      }
    }

    this.weaveGeom.setAttribute("position", new THREE.BufferAttribute(positions, 3));
    this.weaveGeom.setAttribute("uv", new THREE.BufferAttribute(uvs, 2));
    this.weaveGeom.setAttribute("aMod", new THREE.BufferAttribute(mods, 4));
    this.weaveGeom.setIndex(new THREE.BufferAttribute(indices, 1));
    this.weaveMesh.visible = true;
  }

  private populateElementSpritesAndSparkles(anchors: readonly QiStreamAnchor[]): void {
    const eCount = Math.min(ELEM_SPRITE_COUNT, anchors.length);
    for (let i = 0; i < eCount; i += 1) {
      const a = anchors[i]!;
      const [wx, wy] = tileToWorld(a.tileX, a.tileY);
      const scale = (6.5 + Math.min(6.0, a.density * 2.5)) * MAP_WORLD_SCALE;
      this.dummy.position.set(wx, wy, 0);
      this.dummy.scale.set(scale, scale, 1);
      this.dummy.rotation.set(0, 0, (i * 1.31) % 6.28);
      this.dummy.updateMatrix();
      this.elemMesh.setMatrixAt(i, this.dummy.matrix);
      // Use secondary Wood (10) & Metal (11) sprites periodically so all 12 textures show.
      let slot = a.elementIdx;
      if (slot === 1 && i % 2 === 1) slot = 10;
      else if (slot === 4 && i % 2 === 1) slot = 11;
      this.elemSlots[i] = slot;
      this.elemAlphas[i] = Math.min(0.65, 0.25 + (a.density - 0.9) * 0.25);
      this.elemPhases[i] = i * 0.19;
    }
    this.elemMesh.count = eCount;
    this.elemMesh.instanceMatrix.needsUpdate = true;
    const sa = this.elemMesh.geometry.getAttribute("aSlot");
    const aa = this.elemMesh.geometry.getAttribute("aAlpha");
    const pa = this.elemMesh.geometry.getAttribute("aPhase");
    if (sa instanceof THREE.BufferAttribute) sa.needsUpdate = true;
    if (aa instanceof THREE.BufferAttribute) aa.needsUpdate = true;
    if (pa instanceof THREE.BufferAttribute) pa.needsUpdate = true;

    this.sparkleDrifts.length = 0;
    const sCount = Math.min(SPARKLE_COUNT, anchors.length);
    for (let i = 0; i < sCount; i += 1) {
      const a = anchors[i]!;
      this.sparkleDrifts.push({
        baseX: a.tileX + ((i % 3) - 1) * 1.6,
        baseY: a.tileY + (((i * 2) % 3) - 1) * 1.4,
        speedX: 0.4,
        speedY: 0.65 + (i % 4) * 0.18,
        scaleX: 2.2 * MAP_WORLD_SCALE,
        scaleY: 2.2 * MAP_WORLD_SCALE,
        phase: i * 0.11,
      });
    }
    this.sparkleMesh.count = this.sparkleDrifts.length;
  }

  private makeUnitQuad(scope: ResourceScope): THREE.BufferGeometry {
    const geom = scope.createBufferGeometry();
    geom.setAttribute(
      "position",
      new THREE.BufferAttribute(
        new Float32Array([-0.5, -0.5, 0, 0.5, -0.5, 0, 0.5, 0.5, 0, -0.5, 0.5, 0]),
        3,
      ),
    );
    geom.setAttribute("uv", new THREE.BufferAttribute(new Float32Array([0, 0, 1, 0, 1, 1, 0, 1]), 2));
    geom.setIndex(new THREE.BufferAttribute(new Uint16Array([0, 1, 2, 0, 2, 3]), 1));
    return geom;
  }
}
