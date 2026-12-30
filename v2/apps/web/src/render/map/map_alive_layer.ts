/**
 * Campaign map living layer (`alive_layer.gd` WebGL port): travelling qi ribbons
 * (`map_stream_ribbons.ts`), spirit mist, sparkles, elemental silk sprites, and drifting cranes, using
 * all 15 `assets/vfx/map/*.webp` pictures.
 *
 * Everything holds still under reduced motion. Every GPU resource belongs to the mount's `ResourceScope`.
 */

import * as THREE from "three";
import type { MapPlacePin } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import { MapAliveAccents } from "./map_alive_accents.js";
import { loadImageElement } from "./map_assets.js";
import type { TerrainExtraData } from "./map_binary_data.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MAP_WORLD_SCALE, tileToWorld } from "./map_camera.js";
import {
  CRANE_FRAG,
  CRANE_VERT,
  ELEM_ATLAS_FRAG,
  ELEM_ATLAS_VERT,
  MIST_FRAG,
  MIST_VERT,
  SPARKLE_FRAG,
  SPARKLE_VERT,
} from "./map_essence_weave_shader.js";
import { createUnitQuadGeometry } from "./map_geometry.js";
import { MAP_RENDER_ORDER } from "./map_layers.js";
import {
  RIBBON_FULL_PX_PER_TILE,
  RIBBON_MIN_PX_PER_TILE,
  selectQiStreamAnchors,
  type QiStreamAnchor,
  type TileRect,
} from "./map_qi_streams.js";
import { MapStreamRibbons } from "./map_stream_ribbons.js";
import { configureArtTexture, uploadPicture } from "./map_texture_upload.js";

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

const MIST_COUNT = 8;
const SPARKLE_COUNT = 72;
const SPARKLE_SPACING_TILES = 14;
const SPARKLE_DRIFT_TILES = 4;
const ELEM_SPRITE_COUNT = 28;
const ELEM_SPACING_TILES = 24;
const ELEM_CELL_PX = 256;
const CRANE_COUNT = 10;

let pendingElemAtlas: Promise<HTMLCanvasElement | null> | null = null;

async function packElemAtlas(): Promise<HTMLCanvasElement | null> {
  const imgs = await Promise.all(ELEMENTAL_WEAVE_URLS.map((u) => loadImageElement(u)));
  if (!imgs.some((im) => im !== null)) return null;
  const canvas = document.createElement("canvas");
  canvas.width = ELEM_CELL_PX * 4;
  canvas.height = ELEM_CELL_PX * 3;
  const ctx = canvas.getContext("2d");
  if (ctx === null) return null;
  ctx.imageSmoothingQuality = "high";
  ctx.fillStyle = "black";
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  imgs.forEach((im, i) => {
    if (im !== null) ctx.drawImage(im, (i % 4) * ELEM_CELL_PX, Math.floor(i / 4) * ELEM_CELL_PX, ELEM_CELL_PX, ELEM_CELL_PX);
  });
  return canvas;
}

/** Shares one atlas build between mounts that overlap; the canvas is not kept after its upload. */
function loadElemAtlasCanvas(): Promise<HTMLCanvasElement | null> {
  pendingElemAtlas ??= packElemAtlas()
    .catch(() => null)
    .finally(() => { pendingElemAtlas = null; });
  return pendingElemAtlas;
}

/** Richest anchors at least `spacing` tiles apart, so decorations spread over the continent. */
export function spreadAnchors(anchors: readonly QiStreamAnchor[], count: number, spacing: number): QiStreamAnchor[] {
  const out: QiStreamAnchor[] = [];
  for (const a of anchors) {
    if (out.length >= count) break;
    if (out.every((b) => Math.hypot(a.tileX - b.tileX, a.tileY - b.tileY) >= spacing)) out.push(a);
  }
  for (const a of anchors) {
    if (out.length >= count) break;
    if (!out.includes(a)) out.push(a);
  }
  return out;
}

/** Sparkle rise (tiles from its anchor) and fade: it is invisible at the moment it wraps to the bottom. */
export function sparkleDrift(time: number, speed: number, phase: number): { readonly rise: number; readonly fade: number } {
  const u = (((time * speed) / SPARKLE_DRIFT_TILES + phase) % 1 + 1) % 1;
  const ease = (v: number): number => {
    const t = Math.min(1, Math.max(0, v));
    return t * t * (3 - 2 * t);
  };
  return { rise: (u - 0.5) * SPARKLE_DRIFT_TILES, fade: ease(u / 0.2) * ease((1 - u) / 0.2) };
}

export interface AliveLayerStats {
  readonly ribbonCount: number;
  readonly mistCount: number;
  readonly sparkleCount: number;
  readonly elementSpriteCount: number;
  readonly craneCount: number;
  readonly texturesLoaded: number;
}

/** Owns all ambient living VFX layers inside a single `MapScene` mount (fully GPU-instanced drift). */
export class MapAliveLayer {
  private readonly scope: ResourceScope;
  private readonly renderer: THREE.WebGLRenderer | null;
  private readonly onAssetReady: (() => void) | undefined;
  private readonly dummy = new THREE.Object3D();
  private readonly identityMatrix = new THREE.Matrix4();
  private readonly ribbons: MapStreamRibbons;
  private readonly mistMat: THREE.ShaderMaterial;
  private readonly mistMesh: THREE.InstancedMesh;
  private readonly elemMat: THREE.ShaderMaterial;
  private readonly elemMesh: THREE.InstancedMesh;
  private readonly elemSlots = new THREE.InstancedBufferAttribute(new Float32Array(ELEM_SPRITE_COUNT), 1);
  private readonly elemAlphas = new THREE.InstancedBufferAttribute(new Float32Array(ELEM_SPRITE_COUNT), 1);
  private readonly elemPhases = new THREE.InstancedBufferAttribute(new Float32Array(ELEM_SPRITE_COUNT), 1);
  private readonly sparkleMat: THREE.ShaderMaterial;
  private readonly sparkleMesh: THREE.InstancedMesh;
  private readonly sparkleDriftAttr = new THREE.InstancedBufferAttribute(new Float32Array(SPARKLE_COUNT * 4), 4);
  private readonly sparkleSizeAttr = new THREE.InstancedBufferAttribute(new Float32Array(SPARKLE_COUNT * 2), 2);
  private readonly craneMat: THREE.ShaderMaterial;
  private readonly craneMesh: THREE.InstancedMesh;
  private readonly accents: MapAliveAccents;
  private texturesLoaded = 0;
  private weaveIntensity = 1;
  private reducedMotion = false;
  private disposed = false;

  constructor(
    scope: ResourceScope,
    scene: THREE.Scene,
    renderer: THREE.WebGLRenderer | null,
    onAssetReady?: () => void,
  ) {
    this.scope = scope;
    this.renderer = renderer;
    this.onAssetReady = onAssetReady;
    scope.onDispose(() => { this.disposed = true; });
    const placeholder = scope.createDataTexture(new Uint8Array([0, 0, 0, 255]), 1, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
    placeholder.needsUpdate = true;
    const flat = { transparent: true, depthTest: false, depthWrite: false } as const;
    const gridSize = new THREE.Vector2(MAP_GRID_WIDTH, MAP_GRID_HEIGHT);

    this.ribbons = new MapStreamRibbons(scope, scene, placeholder);

    const mistQuad = createUnitQuadGeometry(scope);
    const mistDriftData = new Float32Array(MIST_COUNT * 4);
    const mistSizeData = new Float32Array(MIST_COUNT * 2);
    for (let i = 0; i < MIST_COUNT; i += 1) {
      mistDriftData.set([(i * 73) % MAP_GRID_WIDTH, 42 + ((i * 39) % (MAP_GRID_HEIGHT - 84)), 1.8 + (i % 3) * 0.7, i * 0.13], i * 4);
      mistSizeData.set([72 + (i % 3) * 28, 20 + (i % 2) * 10], i * 2);
    }
    mistQuad.setAttribute("aDrift", new THREE.InstancedBufferAttribute(mistDriftData, 4));
    mistQuad.setAttribute("aSize", new THREE.InstancedBufferAttribute(mistSizeData, 2));
    this.mistMat = scope.createShaderMaterial({
      ...flat, vertexShader: MIST_VERT, fragmentShader: MIST_FRAG,
      uniforms: {
        uTex: { value: placeholder }, uOpacity: { value: 0.08 }, uTint: { value: new THREE.Vector3(0.95, 0.96, 0.93) },
        uTime: { value: 0 }, uReducedMotion: { value: 0 }, uGridSize: { value: gridSize }, uWorldScale: { value: MAP_WORLD_SCALE },
      },
    });
    this.mistMesh = this.addInstanced(scene, mistQuad, this.mistMat, MIST_COUNT, MAP_RENDER_ORDER.mist);
    this.fillIdentityMatrices(this.mistMesh, MIST_COUNT);
    this.mistMesh.count = MIST_COUNT;

    const elemQuad = createUnitQuadGeometry(scope);
    elemQuad.setAttribute("aSlot", this.elemSlots);
    elemQuad.setAttribute("aAlpha", this.elemAlphas);
    elemQuad.setAttribute("aPhase", this.elemPhases);
    this.elemMat = scope.createShaderMaterial({
      ...flat, vertexShader: ELEM_ATLAS_VERT, fragmentShader: ELEM_ATLAS_FRAG, blending: THREE.AdditiveBlending,
      uniforms: { uAtlasTex: { value: placeholder }, uHasTex: { value: 0 }, uIntensity: { value: 0.28 }, uTime: { value: 0 }, uReducedMotion: { value: 0 } },
    });
    this.elemMesh = this.addInstanced(scene, elemQuad, this.elemMat, ELEM_SPRITE_COUNT, MAP_RENDER_ORDER.elementSprites);

    const sparkleQuad = createUnitQuadGeometry(scope);
    sparkleQuad.setAttribute("aDrift", this.sparkleDriftAttr);
    sparkleQuad.setAttribute("aSize", this.sparkleSizeAttr);
    this.sparkleMat = scope.createShaderMaterial({
      ...flat, vertexShader: SPARKLE_VERT, fragmentShader: SPARKLE_FRAG, blending: THREE.AdditiveBlending,
      uniforms: {
        uTex: { value: placeholder }, uOpacity: { value: 0.22 }, uTint: { value: new THREE.Vector3(0.96, 0.94, 0.78) },
        uTime: { value: 0 }, uReducedMotion: { value: 0 }, uGridSize: { value: gridSize }, uWorldScale: { value: MAP_WORLD_SCALE },
      },
    });
    this.sparkleMesh = this.addInstanced(scene, sparkleQuad, this.sparkleMat, SPARKLE_COUNT, MAP_RENDER_ORDER.sparkles);
    this.fillIdentityMatrices(this.sparkleMesh, SPARKLE_COUNT);

    const craneQuad = createUnitQuadGeometry(scope);
    const cranePhases = new Float32Array(CRANE_COUNT);
    const craneDriftData = new Float32Array(CRANE_COUNT * 4);
    const craneSizeData = new Float32Array(CRANE_COUNT * 2);
    for (let i = 0; i < CRANE_COUNT; i += 1) {
      cranePhases[i] = i / CRANE_COUNT;
      craneDriftData.set([40 + ((i * 57) % (MAP_GRID_WIDTH - 80)), 50 + ((i * 41) % (MAP_GRID_HEIGHT - 100)), 3.6 + (i % 3) * 0.9, i * 0.37], i * 4);
      craneSizeData.set([2.1 + (i % 2) * 0.6, 1.5 + (i % 2) * 0.4], i * 2);
    }
    craneQuad.setAttribute("aPhase", new THREE.InstancedBufferAttribute(cranePhases, 1));
    craneQuad.setAttribute("aDrift", new THREE.InstancedBufferAttribute(craneDriftData, 4));
    craneQuad.setAttribute("aSize", new THREE.InstancedBufferAttribute(craneSizeData, 2));
    this.craneMat = scope.createShaderMaterial({
      ...flat, vertexShader: CRANE_VERT, fragmentShader: CRANE_FRAG,
      uniforms: {
        uTime: { value: 0 }, uReducedMotion: { value: 0 }, uOpacity: { value: 0.42 },
        uGridSize: { value: gridSize }, uWorldScale: { value: MAP_WORLD_SCALE }, uBirdScale: { value: MAP_WORLD_SCALE },
      },
    });
    this.craneMesh = this.addInstanced(scene, craneQuad, this.craneMat, CRANE_COUNT, MAP_RENDER_ORDER.cranes);
    this.fillIdentityMatrices(this.craneMesh, CRANE_COUNT);
    this.craneMesh.count = CRANE_COUNT;
    this.accents = new MapAliveAccents(scope, scene, onAssetReady);

    void this.loadTexturesAsync();
  }

  /** Places ribbons, elemental sprites, and sparkles over the continent's rich-qi land (static GPU buffers). */
  bindTerrainData(extra: TerrainExtraData): void {
    const anchors = selectQiStreamAnchors(extra.qi, extra.width, extra.height);
    this.ribbons.setTerrain(extra, anchors);
    this.placeElementSprites(spreadAnchors(anchors, ELEM_SPRITE_COUNT, ELEM_SPACING_TILES));
    const sparkleAnchors = spreadAnchors(anchors, SPARKLE_COUNT, SPARKLE_SPACING_TILES);
    const s = 2.2 * MAP_WORLD_SCALE;
    sparkleAnchors.forEach((a, i) => {
      this.sparkleDriftAttr.setXYZW(
        i,
        a.tileX + ((i % 3) - 1) * 1.6,
        a.tileY + (((i * 2) % 3) - 1) * 1.4,
        0.65 + (i % 4) * 0.18,
        ((i + 0.5) * 0.61803398875) % 1,
      );
      this.sparkleSizeAttr.setXY(i, s, s);
    });
    this.sparkleDriftAttr.needsUpdate = true;
    this.sparkleSizeAttr.needsUpdate = true;
    this.sparkleMesh.count = sparkleAnchors.length;
  }

  setWeaveIntensity(intensity: number): void {
    const weave = Math.max(0, Math.min(1.5, intensity));
    this.weaveIntensity = weave;
    this.ribbons.setIntensity(weave);
    if (weave <= 0.004) {
      this.setUniform(this.elemMat, "uIntensity", 0);
      this.setUniform(this.sparkleMat, "uOpacity", 0);
      this.elemMesh.visible = false;
      this.sparkleMesh.visible = false;
    }
  }

  /** Forwards the already-loaded `uFarTex` overview map to qi ribbons for `ink_preserve`. */
  setBaseTexture(tex: THREE.Texture): void {
    this.ribbons.setBaseTexture(tex);
  }

  /** Syncs chimney smoke, Great Project rings, and arrival/season ripples (`RC07-P2-04`). */
  syncWorldState(places: readonly MapPlacePin[], playerTile: readonly [number, number] | null, season: number): void {
    this.accents.syncWorldState(places, playerTile, season);
  }

  /** Clears stale arrival/season ripple tracking on New Game / world reload (`RC7A-P3-08`). */
  resetWorldEffects(): void {
    this.accents.resetWorldEffects();
  }

  /** True while transient travel/season ripples are active so idle throttling stays at 60fps. */
  hasActiveRipples(): boolean {
    return this.accents.hasActiveRipples();
  }

  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    this.ribbons.setReducedMotion(flag);
    this.accents.setReducedMotion(flag);
    const v = flag ? 1 : 0;
    this.setUniform(this.mistMat, "uReducedMotion", v);
    this.setUniform(this.sparkleMat, "uReducedMotion", v);
    this.setUniform(this.elemMat, "uReducedMotion", v);
    this.setUniform(this.craneMat, "uReducedMotion", v);
  }

  update(animTime: number, pxPerTile: number, view: TileRect): void {
    const t = this.reducedMotion ? 0 : animTime;
    this.ribbons.update(t, pxPerTile, view);
    this.accents.update(t, pxPerTile);
    // Cap continent mist to v1 0.05..0.07 with gentle near-zoom attenuation (GPU-instanced drift).
    const nwT = Math.min(1, Math.max(0, (pxPerTile - 6.6) / 3.0));
    const nearW = nwT * nwT * (3 - 2 * nwT);
    this.setUniform(this.mistMat, "uOpacity", 0.068 * (1 - 0.28 * nearW));
    this.setUniform(this.mistMat, "uTime", t);

    // Smoothly zoom-gate cranes (invisible below 4.0 px/tile, full at 8.5 px/tile; GPU-instanced flight).
    const ct = Math.min(1, Math.max(0, (pxPerTile - 4.0) / 4.5));
    const craneZoom = ct * ct * (3 - 2 * ct);
    this.setUniform(this.craneMat, "uOpacity", 0.42 * craneZoom);
    this.craneMesh.visible = craneZoom > 0.004;
    if (this.craneMesh.visible) {
      this.setUniform(this.craneMat, "uTime", t);
      this.setUniform(this.craneMat, "uBirdScale", Math.max(0.75, Math.min(1.0, 4 / Math.max(pxPerTile, 4.0))) * MAP_WORLD_SCALE);
    }

    // Gate additive elemental silk sprites & sparkles strictly by near zoom (v1 >= 13.5 px/tile) and qi lens intensity.
    const zt = Math.min(1, Math.max(0, (pxPerTile - RIBBON_MIN_PX_PER_TILE) / (RIBBON_FULL_PX_PER_TILE - RIBBON_MIN_PX_PER_TILE)));
    const essenceZoom = zt * zt * (3 - 2 * zt);
    const fxScale = essenceZoom * Math.min(1, this.weaveIntensity);
    const fxVisible = fxScale > 0.004;
    this.setUniform(this.elemMat, "uIntensity", fxVisible ? Math.min(1, 0.88 * fxScale) : 0);
    this.setUniform(this.sparkleMat, "uOpacity", fxVisible ? Math.min(0.72, 0.63 * fxScale) : 0);
    this.elemMesh.visible = fxVisible && this.elemMesh.count > 0;
    this.sparkleMesh.visible = fxVisible && this.sparkleMesh.count > 0;
    if (fxVisible) {
      this.setUniform(this.elemMat, "uTime", t);
      this.setUniform(this.sparkleMat, "uTime", t);
    }
  }

  stats(): AliveLayerStats {
    return {
      ribbonCount: this.ribbons.count,
      mistCount: this.mistMesh.visible ? this.mistMesh.count : 0,
      sparkleCount: this.sparkleMesh.visible ? this.sparkleMesh.count : 0,
      elementSpriteCount: this.elemMesh.visible ? this.elemMesh.count : 0,
      craneCount: this.craneMesh.visible ? this.craneMesh.count : 0,
      texturesLoaded: this.texturesLoaded,
    };
  }

  private fillIdentityMatrices(mesh: THREE.InstancedMesh, count: number): void {
    for (let i = 0; i < count; i += 1) mesh.setMatrixAt(i, this.identityMatrix);
    mesh.instanceMatrix.needsUpdate = true;
  }

  private addInstanced(scene: THREE.Scene, geom: THREE.BufferGeometry, mat: THREE.ShaderMaterial, capacity: number, renderOrder: number): THREE.InstancedMesh {
    const mesh = this.scope.own(new THREE.InstancedMesh(geom, mat, capacity));
    mesh.count = 0;
    mesh.frustumCulled = false;
    mesh.renderOrder = renderOrder;
    scene.add(mesh);
    return mesh;
  }

  private setInstance(mesh: THREE.InstancedMesh, i: number, tileX: number, tileY: number, scaleX: number, scaleY: number, angle: number): void {
    const [wx, wy] = tileToWorld(tileX, tileY);
    this.dummy.position.set(wx, wy, 0);
    this.dummy.scale.set(scaleX, scaleY, 1);
    this.dummy.rotation.set(0, 0, angle);
    this.dummy.updateMatrix();
    mesh.setMatrixAt(i, this.dummy.matrix);
  }

  private setUniform(mat: THREE.ShaderMaterial, name: string, value: number): void {
    const u = mat.uniforms[name];
    if (u !== undefined) u.value = value;
  }

  private placeElementSprites(anchors: readonly QiStreamAnchor[]): void {
    anchors.forEach((a, i) => {
      const scale = (6.5 + Math.min(6, a.density * 2.5)) * MAP_WORLD_SCALE;
      this.setInstance(this.elemMesh, i, a.tileX, a.tileY, scale, scale, (i * 1.31) % 6.28);
      // Wood (1) and Metal (4) each have a second picture (10, 11), used on every other sprite.
      const second = i % 2 === 1 ? (a.elementIdx === 1 ? 10 : a.elementIdx === 4 ? 11 : null) : null;
      this.elemSlots.setX(i, second ?? a.elementIdx);
      this.elemAlphas.setX(i, Math.min(0.65, 0.25 + (a.density - 0.9) * 0.25));
      this.elemPhases.setX(i, i * 0.19);
    });
    this.elemMesh.count = anchors.length;
    this.elemMesh.instanceMatrix.needsUpdate = true;
    for (const attribute of [this.elemSlots, this.elemAlphas, this.elemPhases]) attribute.needsUpdate = true;
  }

  private async loadTexturesAsync(): Promise<void> {
    const [filament, mist, sparkle, elements] = await Promise.all([
      loadImageElement(TEX_QI_FILAMENT_URL),
      loadImageElement(TEX_MIST_RIBBON_URL),
      loadImageElement(TEX_SPARKLE_URL),
      loadElemAtlasCanvas(),
    ]);
    if (this.disposed) return;
    this.attach(filament, this.ribbons.material, "uFilamentTex", 1, (tex) => {
      // The filament picture holds three noise channels, not a colour.
      tex.colorSpace = THREE.NoColorSpace;
      tex.wrapS = THREE.RepeatWrapping;
      tex.wrapT = THREE.RepeatWrapping;
    });
    this.attach(mist, this.mistMat, "uTex", 1);
    this.attach(sparkle, this.sparkleMat, "uTex", 1);
    this.attach(elements, this.elemMat, "uAtlasTex", ELEMENTAL_WEAVE_URLS.length);
    if (elements !== null) this.setUniform(this.elemMat, "uHasTex", 1);
    if (filament !== null || mist !== null || sparkle !== null || elements !== null) {
      this.onAssetReady?.();
    }
  }

  private attach(picture: HTMLImageElement | HTMLCanvasElement | null, mat: THREE.ShaderMaterial, uniform: string, pictures: number, configure?: (tex: THREE.Texture) => void): void {
    const u = mat.uniforms[uniform];
    if (picture === null || u === undefined) return;
    const tex = this.scope.createTexture();
    configureArtTexture(tex, this.renderer);
    configure?.(tex);
    uploadPicture(tex, picture, this.renderer, this.scope);
    u.value = tex;
    this.texturesLoaded += pictures;
  }
}
