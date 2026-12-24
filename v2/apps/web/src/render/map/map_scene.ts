/**
 * Live 705-province Three.js `WebGLRenderer` Song ink-wash campaign atlas (`ManagedScene`).
 *
 * Strictly owns every GPU resource inside `ResourceScope` (zero bare `new THREE.*` GPU
 * allocations, zero React imports, zero WebGPU/TSL). Hosts:
 * - Luminous Song pastel parchment + ink-wash sea shader consuming `continent_11_grid.bin`,
 *   `continent_11_qi.bin`, and `assets/map/terrain/*` (rivers, relief, cloud shadows, snow hatch, qi veins)
 * - `MapAliveLayer` (all 15 `assets/vfx/map/*.webp` textures + `map_essence_weave` GLSL ribbons)
 * - `MapSymbolLayers` (all 81 `assets/map/symbols/` PNGs incl. all 10 Great Projects + mines)
 * - `MapProgressiveCache` (strict LRU pool: max 24 `paper_hi/` tiles + max 32 `places/` sprites)
 * - 8 distinct map lens modes & shader palettes
 */

import * as THREE from "three";
import type {
  MapPlacePin,
  MapProvinceCell,
  MapSnapshotView,
  MapTravelerCluster,
} from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import type { ManagedScene } from "../webgl_host.js";
import { MapAliveLayer, type AliveLayerStats } from "./map_alive_layer.js";
import {
  buildParchmentFallbackCanvas,
  loadFarMapBitmap,
  loadMapStaticData,
  type MapStaticData,
} from "./map_assets.js";
import { loadTerrainExtraData, type TerrainExtraData } from "./map_binary_data.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MapCameraController } from "./map_camera.js";
import { createBorderLinesGeometry, createTerrainQuadGeometry, updateBorderKinds } from "./map_geometry.js";
import { bindMapCanvasEvents } from "./map_input.js";
import {
  buildMapLabelAnchors,
  defaultRegionSlot,
  projectMapLabels,
  type LabelAnchor,
  type MapFloatingLabel,
} from "./map_labels.js";
import { MapMarkerLayers } from "./map_markers.js";
import {
  PALETTE_TEX_WIDTH,
  fillProvincePaletteBuffer,
  getLensShaderParams,
  normalizeLensId,
} from "./map_palettes.js";
import { MapProgressiveCache, type ProgressiveCacheStats } from "./map_progressive_cache.js";
import { BORDER_FRAG, BORDER_VERT, TERRAIN_FRAG, TERRAIN_VERT } from "./map_shaders.js";
import { MapSymbolLayers, loadSymbolAtlasCanvas } from "./map_symbols.js";
import { pickMapEntity } from "./province_picker.js";

export type { MapFloatingLabel } from "./map_labels.js";

const KEY_PAN_SPEED_PX = 420;

export interface MapHoverEvent {
  readonly provinceId: number; readonly name: string; readonly screenX: number; readonly screenY: number;
  readonly place: MapPlacePin | null; readonly traveler: MapTravelerCluster | null;
}
export interface MapClickEvent {
  readonly provinceId: number; readonly name: string; readonly screenX: number; readonly screenY: number;
  readonly tileX: number; readonly tileY: number; readonly place: MapPlacePin | null; readonly traveler: MapTravelerCluster | null;
}
export interface MapSceneCallbacks {
  readonly onProvinceHover?: (ev: MapHoverEvent | null) => void;
  readonly onProvinceClick?: (ev: MapClickEvent) => void;
  readonly onNavigationStarted?: () => void;
  readonly onLabelsUpdate?: (labels: readonly MapFloatingLabel[]) => void;
}

export interface MapSceneInfo {
  readonly lens: string; readonly provinceCount: number; readonly placeCount: number; readonly travelerCount: number;
  readonly hoverProvinceId: number; readonly selectedProvinceId: number; readonly pxPerTile: number;
  readonly centerTileX: number; readonly centerTileY: number; readonly staticLoaded: boolean;
  readonly reducedMotion: boolean; readonly bordersVisible: boolean; readonly travelersVisible: boolean; readonly namesVisible: boolean;
}

/** 705-province painted campaign map rendered inside the single persistent `WebGLHost`. */
export class MapScene implements ManagedScene {
  private readonly cameraCtrl = new MapCameraController();
  private readonly callbacks: MapSceneCallbacks;
  private readonly pressedKeys = new Set<string>();
  private readonly paletteBytes = new Uint8Array(PALETTE_TEX_WIDTH * 4);
  private readonly viewportVec = new THREE.Vector2(1280, 720);

  private scope: ResourceScope | null = null;
  private sceneRef: THREE.Scene | null = null;
  private cameraRef: THREE.PerspectiveCamera | null = null;
  private rendererRef: THREE.WebGLRenderer | null = null;
  private terrainMat: THREE.ShaderMaterial | null = null;
  private borderMat: THREE.ShaderMaterial | null = null;
  private borderGeom: THREE.BufferGeometry | null = null;
  private markers: MapMarkerLayers | null = null;
  private symbols: MapSymbolLayers | null = null;
  private alive: MapAliveLayer | null = null;
  private progressive: MapProgressiveCache | null = null;
  private paletteTex: THREE.DataTexture | null = null;

  private staticData: MapStaticData | null = null;
  private terrainExtra: TerrainExtraData | null = null;
  private labelAnchors: readonly LabelAnchor[] = [];
  private lastLabelKey = "";
  private hasFittedViewport = false;
  private userMovedCamera = false;
  private snapshot: MapSnapshotView | null = null;
  private reducedMotion = false;
  private colorblind = false;
  private bordersVisible = true;
  private travelersVisible = true;
  private namesVisible = true;
  private hoverProvId = 0;
  private selectedProvId = 0;
  private animTime = 0;
  private mountToken = 0;
  private disposed = false;

  constructor(callbacks: MapSceneCallbacks = {}) {
    this.callbacks = callbacks;
  }

  /** Supplies the persistent `WebGLRenderer` so uploaded `ImageBitmap`s can be closed immediately. */
  setRenderer(renderer: THREE.WebGLRenderer | null): void {
    this.rendererRef = renderer;
  }

  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    this.disposed = false;
    this.scope = scope;
    this.sceneRef = scene;
    this.cameraRef = camera;
    this.mountToken += 1;
    const token = this.mountToken;

    camera.near = 0.05;
    camera.far = 200;
    this.hasFittedViewport = false;
    this.userMovedCamera = false;
    this.lastLabelKey = "";
    this.cameraCtrl.setViewport(1280, 720, true);
    this.syncCameraToThree();

    const fallbackTex = scope.createTexture();
    fallbackTex.image = buildParchmentFallbackCanvas();
    fallbackTex.colorSpace = THREE.SRGBColorSpace;
    fallbackTex.needsUpdate = true;

    const idTex = this.makeDataTex(scope, new Uint8Array(4), 1, 1, THREE.RGBAFormat, THREE.NearestFilter);
    const coastTex = this.makeDataTex(scope, new Uint8Array([255]), 1, 1, THREE.RedFormat, THREE.LinearFilter);
    const dummyRgba = this.makeDataTex(scope, new Uint8Array(4), 1, 1, THREE.RGBAFormat, THREE.LinearFilter);
    const dummyR8 = this.makeDataTex(scope, new Uint8Array(1), 1, 1, THREE.RedFormat, THREE.LinearFilter);
    const dummyR16f = this.makeHalfFloatTex(scope, new Uint16Array([0]), 1, 1);

    const paletteTex = scope.createDataTexture(
      this.paletteBytes, PALETTE_TEX_WIDTH, 1, THREE.RGBAFormat, THREE.UnsignedByteType,
    );
    paletteTex.colorSpace = THREE.SRGBColorSpace;
    paletteTex.magFilter = THREE.NearestFilter;
    paletteTex.minFilter = THREE.NearestFilter;
    paletteTex.flipY = false;
    this.paletteTex = paletteTex;

    const lp = getLensShaderParams(normalizeLensId(this.snapshot?.lens ?? "sect_realms"));
    this.terrainMat = scope.createShaderMaterial({
      vertexShader: TERRAIN_VERT,
      fragmentShader: TERRAIN_FRAG,
      uniforms: {
        uFallbackTex: { value: fallbackTex }, uFarTex: { value: fallbackTex }, uNearTex: { value: fallbackTex },
        uIdTex: { value: idTex }, uCoastTex: { value: coastTex }, uCoastFineTex: { value: dummyR16f }, uElevSignedTex: { value: dummyR16f }, uPaletteTex: { value: paletteTex },
        uQiColorTex: { value: dummyRgba }, uQiFlowTex: { value: dummyRgba }, uElevRoadTempTex: { value: dummyRgba },
        uRiverTex: { value: dummyR8 }, uReliefTex: { value: dummyRgba },
        uHasFarTex: { value: 0 }, uHasNearTex: { value: 0 }, uHasIdGrid: { value: 0 },
        uHasCoastTex: { value: 0 }, uHasCoastFine: { value: 0 }, uHasElevSigned: { value: 0 }, uHasTerrainExtra: { value: 0 },
        uBordersOn: { value: this.bordersVisible ? 1 : 0 }, uPxPerTile: { value: this.cameraCtrl.snapshot().pxPerTile },
        uTime: { value: 0 }, uReducedMotion: { value: this.reducedMotion ? 1 : 0 },
        uHoverProvId: { value: this.hoverProvId }, uSelectedProvId: { value: this.selectedProvId },
        uSeasonSnow: { value: this.seasonSnowWeight() }, uQiStrength: { value: lp.qiEssenceStrength },
        uReliefStrength: { value: lp.reliefStrength }, uRiverStrength: { value: lp.riverStrength },
        uRoadOverlay: { value: lp.roadOverlay }, uDangerOverlay: { value: lp.dangerOverlay },
        uElevTint: { value: lp.elevTint }, uCloudShadow: { value: 0.0 },
        uGridSize: { value: new THREE.Vector2(MAP_GRID_WIDTH, MAP_GRID_HEIGHT) }, uPaletteWidth: { value: PALETTE_TEX_WIDTH },
      },
    });
    const terrainMesh = new THREE.Mesh(createTerrainQuadGeometry(scope), this.terrainMat);
    terrainMesh.frustumCulled = false;
    scene.add(terrainMesh);

    this.borderMat = scope.createShaderMaterial({
      vertexShader: BORDER_VERT, fragmentShader: BORDER_FRAG, transparent: true, depthWrite: false, side: THREE.DoubleSide,
      uniforms: {
        uPxPerTile: { value: this.cameraCtrl.snapshot().pxPerTile }, uHalfWidthPx: { value: 0.70 }, uViewport: { value: this.viewportVec },
        uProvAlpha: { value: 0.0 }, uRegionAlpha: { value: 0.80 }, uHolderAlpha: { value: 0.80 }, uBordersOn: { value: this.bordersVisible ? 1 : 0 },
      },
    });

    this.markers = new MapMarkerLayers(scope, scene, this.reducedMotion);
    this.markers.setTravelersVisible(this.travelersVisible);
    this.symbols = new MapSymbolLayers(scope, scene, this.cameraCtrl.snapshot().pxPerTile);
    this.alive = new MapAliveLayer(scope, scene);
    this.alive.setReducedMotion(this.reducedMotion);
    this.alive.setWeaveIntensity(lp.weaveIntensity);
    this.progressive = new MapProgressiveCache(scope, scene);

    if (this.staticData !== null) this.applyStaticData(this.staticData);
    if (this.terrainExtra !== null) this.applyTerrainExtra(this.terrainExtra);
    this.refreshPaletteAndMarkers();
    void this.loadAssetsAsync(token);
  }

  /** Attaches pointer & keyboard navigation listeners owned by the active `ResourceScope`. */
  bindCanvasEvents(canvas: HTMLCanvasElement, scope: ResourceScope): void {
    bindMapCanvasEvents(canvas, scope, {
      cameraCtrl: this.cameraCtrl,
      pressedKeys: this.pressedKeys,
      onUserMove: () => { this.userMovedCamera = true; },
      onSyncCamera: () => this.syncCameraToThree(),
      onHoverAt: (x, y) => this.emitHoverAt(x, y),
      onClickAt: (x, y) => this.emitClickAt(x, y),
      onLeave: () => {
        if (this.hoverProvId !== 0) {
          this.hoverProvId = 0;
          this.syncUniform("uHoverProvId", 0);
          this.callbacks.onProvinceHover?.(null);
        }
      },
      onResetView: () => this.resetView(),
      onZoomStep: (factor) => this.zoomStep(factor),
      onNavigationStarted: this.callbacks.onNavigationStarted,
    });
  }

  setSnapshot(snap: MapSnapshotView | null): void {
    this.snapshot = snap;
    this.syncUniform("uSeasonSnow", this.seasonSnowWeight());
    this.refreshPaletteAndMarkers();
  }

  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    if (flag) this.animTime = 0;
    this.syncUniform("uReducedMotion", flag ? 1 : 0);
    if (flag) this.syncUniform("uTime", 0);
    this.markers?.setReducedMotion(flag);
    this.alive?.setReducedMotion(flag);
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    this.refreshPaletteAndMarkers();
  }

  setBordersVisible(visible: boolean): void {
    this.bordersVisible = visible;
    this.syncUniform("uBordersOn", visible ? 1 : 0);
    const bu = this.borderMat?.uniforms["uBordersOn"];
    if (bu !== undefined) bu.value = visible ? 1 : 0;
    // Keep borderMesh visible so Great Sect double borders remain drawn when Borders toggle is off (v1 parity).
  }

  setTravelersVisible(visible: boolean): void {
    this.travelersVisible = visible;
    this.markers?.setTravelersVisible(visible);
  }

  setNamesVisible(visible: boolean): void {
    this.namesVisible = visible;
    this.lastLabelKey = "";
    if (!visible) this.callbacks.onLabelsUpdate?.([]);
    else this.emitLabelsIfChanged();
  }

  setSelectedProvince(provinceId: number): void {
    this.selectedProvId = provinceId;
    this.syncUniform("uSelectedProvId", provinceId);
  }

  focusTile(tile: readonly [number, number], targetZoomPx?: number): void {
    this.userMovedCamera = true;
    this.cameraCtrl.focusTile(tile[0], tile[1], targetZoomPx);
    this.syncCameraToThree();
  }

  zoomStep(factor: number): void {
    this.userMovedCamera = true;
    const snap = this.cameraCtrl.snapshot();
    this.cameraCtrl.zoomAtScreen(snap.safeCenterX, snap.safeCenterY, factor);
    this.syncCameraToThree();
  }

  resetView(): void {
    this.userMovedCamera = false;
    this.cameraCtrl.reset();
    this.syncCameraToThree();
  }

  getProvinceScreenPoint(provinceId: number): readonly [number, number] | null {
    const meta = this.staticData?.provinceById.get(provinceId);
    return meta !== undefined ? this.cameraCtrl.tileToScreen(meta.centre[0], meta.centre[1]) : null;
  }

  getAliveStats(): AliveLayerStats | null {
    return this.alive?.stats() ?? null;
  }

  getCacheStats(): ProgressiveCacheStats | null {
    return this.progressive?.stats() ?? null;
  }

  info(): MapSceneInfo {
    const s = this.cameraCtrl.snapshot();
    return {
      lens: this.snapshot?.lens ?? "sect_realms", provinceCount: this.staticData?.provinces.length ?? this.snapshot?.provinces.length ?? 0,
      placeCount: this.snapshot?.places.length ?? 0, travelerCount: this.snapshot?.travelers.length ?? 0,
      hoverProvinceId: this.hoverProvId, selectedProvinceId: this.selectedProvId,
      pxPerTile: s.pxPerTile, centerTileX: s.centerTileX, centerTileY: s.centerTileY,
      staticLoaded: this.staticData !== null, reducedMotion: this.reducedMotion,
      bordersVisible: this.bordersVisible, travelersVisible: this.travelersVisible, namesVisible: this.namesVisible,
    };
  }

  update(dtSeconds: number, _elapsedSeconds: number): void {
    this.animTime = this.reducedMotion ? 0 : this.animTime + dtSeconds;
    if (this.pressedKeys.size > 0) {
      let mx = 0; let my = 0;
      if (this.pressedKeys.has("a") || this.pressedKeys.has("arrowleft")) mx -= 1;
      if (this.pressedKeys.has("d") || this.pressedKeys.has("arrowright")) mx += 1;
      if (this.pressedKeys.has("w") || this.pressedKeys.has("arrowup")) my -= 1;
      if (this.pressedKeys.has("s") || this.pressedKeys.has("arrowdown")) my += 1;
      if (mx !== 0 || my !== 0) {
        const stepTiles = (KEY_PAN_SPEED_PX * dtSeconds) / Math.max(this.cameraCtrl.snapshot().pxPerTile, 0.25);
        this.cameraCtrl.panByTiles(mx * stepTiles, my * stepTiles);
        this.syncCameraToThree();
        this.callbacks.onNavigationStarted?.();
      }
    }
    this.syncUniform("uTime", this.animTime);
    this.markers?.setTime(this.animTime);
    this.alive?.update(this.animTime, this.cameraCtrl.snapshot().pxPerTile);
  }

  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    const size = this.viewportVec;
    renderer.getSize(size);
    if (size.x > 0 && size.y > 0) {
      const prevFit = this.cameraCtrl.fitZoomPx();
      const autoFit = !this.hasFittedViewport && !this.userMovedCamera;
      this.hasFittedViewport = true;
      this.cameraCtrl.setViewport(size.x, size.y, autoFit);
      if (Math.abs(this.cameraCtrl.fitZoomPx() - prevFit) > 0.005) {
        this.symbols?.update(this.staticData, this.snapshot?.places ?? [], this.cameraCtrl.fitZoomPx());
      }
      this.syncCameraToThree();
    }
    renderer.render(scene, camera);
  }

  dispose(): void {
    this.disposed = true;
    this.mountToken += 1;
    this.pressedKeys.clear();
    this.lastLabelKey = "";
    this.callbacks.onLabelsUpdate?.([]);
    this.progressive?.clear();
    this.scope = null; this.sceneRef = null; this.cameraRef = null;
    this.terrainMat = null; this.borderMat = null; this.borderGeom = null;
    this.markers = null; this.symbols = null; this.alive = null; this.progressive = null; this.paletteTex = null;
  }

  private async loadAssetsAsync(token: number): Promise<void> {
    try {
      const staticData = await loadMapStaticData();
      if (this.disposed || this.mountToken !== token || this.scope === null) return;
      this.staticData = staticData;
      this.applyStaticData(staticData);
      this.refreshPaletteAndMarkers();
    } catch {
      // Fallback sea canvas remains visible without throwing unhandled rejections.
    }
    await Promise.all([
      this.attachImageTexture(token, loadFarMapBitmap, "uFarTex", "uHasFarTex"),
      this.attachSymbolAtlas(token),
      this.attachTerrainExtra(token),
    ]);
  }

  private async attachTerrainExtra(token: number): Promise<void> {
    const extra = await loadTerrainExtraData();
    if (this.disposed || this.mountToken !== token || this.scope === null || extra === null) return;
    this.terrainExtra = extra;
    this.applyTerrainExtra(extra);
  }

  private applyTerrainExtra(extra: TerrainExtraData): void {
    const scope = this.scope;
    const mat = this.terrainMat;
    if (scope === null || mat === null) return;
    const qiColorTex = this.makeDataTex(scope, extra.qiColorRgba, extra.width, extra.height, THREE.RGBAFormat, THREE.LinearFilter);
    const qiFlowTex = this.makeDataTex(scope, extra.qiFlowRgba, extra.width, extra.height, THREE.RGBAFormat, THREE.LinearFilter);
    const ertTex = this.makeDataTex(scope, extra.elevRoadTempRgba, extra.width, extra.height, THREE.RGBAFormat, THREE.LinearFilter);
    const riverTex = this.makeDataTex(scope, extra.riverR8, extra.fineW, extra.fineH, THREE.RedFormat, THREE.LinearFilter);
    const reliefTex = this.makeDataTex(scope, extra.reliefRgba, extra.fineW, extra.fineH, THREE.RGBAFormat, THREE.LinearFilter);

    const assign = (k: string, v: unknown): void => {
      const u = mat.uniforms[k];
      if (u !== undefined) u.value = v;
    };
    assign("uQiColorTex", qiColorTex);
    assign("uQiFlowTex", qiFlowTex);
    assign("uElevRoadTempTex", ertTex);
    assign("uRiverTex", riverTex);
    assign("uReliefTex", reliefTex);
    assign("uElevSignedTex", this.makeHalfFloatTex(scope, extra.elevSignedF16, extra.width, extra.height));
    assign("uHasElevSigned", 1);
    if (extra.coastFineF16 !== null) {
      assign("uCoastFineTex", this.makeHalfFloatTex(scope, extra.coastFineF16, extra.coastFineW, extra.coastFineH));
      assign("uHasCoastFine", 1);
    }
    assign("uHasTerrainExtra", 1);
    this.alive?.bindTerrainData(extra);
  }

  private async attachSymbolAtlas(token: number): Promise<void> {
    const canvas = await loadSymbolAtlasCanvas();
    if (this.disposed || this.mountToken !== token || this.scope === null || canvas === null) return;
    this.symbols?.attachAtlasCanvas(this.scope, canvas);
  }

  private async attachImageTexture(token: number, loader: () => Promise<ImageBitmap | HTMLImageElement | null>, texU: string, flagU: string): Promise<void> {
    const img = await loader();
    if (this.disposed || this.mountToken !== token || this.scope === null || img === null) {
      if (img !== null && typeof ImageBitmap !== "undefined" && img instanceof ImageBitmap) {
        img.close();
      }
      return;
    }
    const isBitmap = typeof ImageBitmap !== "undefined" && img instanceof ImageBitmap;
    const tex = this.scope.createTexture();
    tex.image = img; tex.colorSpace = THREE.SRGBColorSpace; tex.flipY = !isBitmap;
    tex.generateMipmaps = false; tex.minFilter = THREE.LinearFilter; tex.magFilter = THREE.LinearFilter; tex.needsUpdate = true;
      if (isBitmap && this.rendererRef !== null) {
        this.rendererRef.initTexture(tex); img.close(); tex.image = null;
      } else if (isBitmap) {
        this.scope.onDispose(() => { img.close(); });
      }
    const uTex = this.terrainMat?.uniforms[texU]; const uFlag = this.terrainMat?.uniforms[flagU];
    if (uTex !== undefined) uTex.value = tex;
    if (uFlag !== undefined) uFlag.value = 1;
  }

  private applyStaticData(data: MapStaticData): void {
    const scope = this.scope;
    const scene = this.sceneRef;
    if (scope === null || scene === null) return;
    const idTex = this.makeDataTex(scope, data.idRgba, MAP_GRID_WIDTH, MAP_GRID_HEIGHT, THREE.RGBAFormat, THREE.NearestFilter);
    const coastTex = this.makeDataTex(scope, data.coastDist, MAP_GRID_WIDTH, MAP_GRID_HEIGHT, THREE.RedFormat, THREE.LinearFilter);
    const uId = this.terrainMat?.uniforms["uIdTex"];
    const uCoast = this.terrainMat?.uniforms["uCoastTex"];
    if (uId !== undefined) uId.value = idTex;
    if (uCoast !== undefined) uCoast.value = coastTex;
    this.syncUniform("uHasIdGrid", 1);
    this.syncUniform("uHasCoastTex", 1);

    if (this.borderGeom === null && this.borderMat !== null) {
      const regionByProv = new Map<number, number>();
      const holderSlotByProv = new Map<number, number>();
      for (const p of data.provinces) { regionByProv.set(p.id, p.region); holderSlotByProv.set(p.id, defaultRegionSlot(p.region)); }
      for (const p of this.snapshot?.provinces ?? []) holderSlotByProv.set(p.id, p.color_slot);
      const geom = createBorderLinesGeometry(scope, data.borderLines, regionByProv, holderSlotByProv);
      this.borderGeom = geom;
      const mesh = new THREE.Mesh(geom, this.borderMat);
      mesh.frustumCulled = false; mesh.renderOrder = 2; mesh.visible = true;
      scene.add(mesh);
    }
  }

  private refreshPaletteAndMarkers(): void {
    const provinces = this.snapshot?.provinces ?? [];
    const places = this.snapshot?.places ?? [];
    const lens = normalizeLensId(this.snapshot?.lens ?? "sect_realms");
    const params = getLensShaderParams(lens);

    this.syncUniform("uQiStrength", params.qiEssenceStrength);
    this.syncUniform("uReliefStrength", params.reliefStrength);
    this.syncUniform("uRiverStrength", params.riverStrength);
    this.syncUniform("uRoadOverlay", params.roadOverlay);
    this.syncUniform("uDangerOverlay", params.dangerOverlay);
    this.syncUniform("uElevTint", params.elevTint);
    this.alive?.setWeaveIntensity(params.weaveIntensity);
    this.symbols?.setEmphasizeMonuments(lens === "great_projects");

    let effectiveProvs: readonly MapProvinceCell[] = provinces;
    if (this.snapshot !== null && provinces.length > 0) {
      fillProvincePaletteBuffer(this.paletteBytes, provinces, lens, this.colorblind);
    } else if (this.staticData !== null) {
      effectiveProvs = this.staticData.provinces.map((p) => ({
        id: p.id, region_id: p.region, owner_sect_id: null, color_slot: defaultRegionSlot(p.region), metric_norm: 0.5, name: p.name,
      }));
      fillProvincePaletteBuffer(this.paletteBytes, effectiveProvs, lens, this.colorblind);
    }
    if (this.paletteTex !== null) this.paletteTex.needsUpdate = true;
    if (this.staticData !== null) {
      this.labelAnchors = buildMapLabelAnchors(this.staticData, this.snapshot);
      this.lastLabelKey = "";
      const regionByProv = new Map<number, number>();
      for (const p of this.staticData.provinces) regionByProv.set(p.id, p.region);
      updateBorderKinds(this.borderGeom, this.staticData.borderLines, regionByProv, effectiveProvs);
      this.markers?.updateProvinces(this.staticData, effectiveProvs, lens, this.colorblind);
      this.emitLabelsIfChanged();
    }
    this.symbols?.update(this.staticData, places, this.cameraCtrl.fitZoomPx());
    this.markers?.updatePlaces(places);
    this.markers?.updateTravelers(this.snapshot?.travelers ?? []);
    this.markers?.updateBeacons(this.snapshot?.player_tile ?? null, this.snapshot?.abode_tile ?? null);
  }

  private emitHoverAt(screenX: number, screenY: number): void {
    const [tileX, tileY] = this.cameraCtrl.screenToTile(screenX, screenY);
    const pick = pickMapEntity(this.staticData?.idGrid ?? null, this.snapshot?.places ?? [], this.snapshot?.travelers ?? [], tileX, tileY, this.cameraCtrl.snapshot().pxPerTile);
    if (pick.provinceId !== this.hoverProvId) {
      this.hoverProvId = pick.provinceId;
      this.syncUniform("uHoverProvId", pick.provinceId);
    }
    if (pick.provinceId === 0 && pick.place === null && pick.traveler === null) {
      this.callbacks.onProvinceHover?.(null);
      return;
    }
    this.callbacks.onProvinceHover?.({ provinceId: pick.provinceId, name: this.resolveProvinceName(pick.provinceId), screenX, screenY, place: pick.place, traveler: pick.traveler });
  }

  private emitClickAt(screenX: number, screenY: number): void {
    const [tileX, tileY] = this.cameraCtrl.screenToTile(screenX, screenY);
    const pick = pickMapEntity(this.staticData?.idGrid ?? null, this.snapshot?.places ?? [], this.snapshot?.travelers ?? [], tileX, tileY, this.cameraCtrl.snapshot().pxPerTile);
    if (pick.provinceId > 0) this.setSelectedProvince(pick.provinceId);
    this.callbacks.onProvinceClick?.({ provinceId: pick.provinceId, name: this.resolveProvinceName(pick.provinceId), screenX, screenY, tileX, tileY, place: pick.place, traveler: pick.traveler });
  }

  private resolveProvinceName(provinceId: number): string {
    if (provinceId <= 0) return "";
    const live = this.snapshot?.provinces.find((p) => p.id === provinceId);
    return live?.name ?? this.staticData?.provinceById.get(provinceId)?.name ?? `Province ${provinceId}`;
  }

  private seasonSnowWeight(): number {
    return (((this.snapshot?.season ?? 0) % 4) + 4) % 4 === 3 ? 1.0 : 0.0;
  }

  private syncUniform(name: string, value: number): void {
    const u = this.terrainMat?.uniforms[name];
    if (u !== undefined) u.value = value;
  }

  private makeDataTex(scope: ResourceScope, bytes: Uint8Array, w: number, h: number, format: THREE.PixelFormat, filter: THREE.MagnificationTextureFilter): THREE.DataTexture {
    const tex = scope.createDataTexture(bytes, w, h, format, THREE.UnsignedByteType);
    tex.magFilter = filter; tex.minFilter = filter; tex.flipY = false; tex.needsUpdate = true;
    return tex;
  }

  private makeHalfFloatTex(scope: ResourceScope, data: Uint16Array, w: number, h: number): THREE.DataTexture {
    const tex = scope.createDataTexture(data, w, h, THREE.RedFormat, THREE.HalfFloatType);
    tex.magFilter = THREE.LinearFilter; tex.minFilter = THREE.LinearFilter; tex.flipY = false; tex.needsUpdate = true;
    return tex;
  }

  private syncCameraToThree(): void {
    const snap = this.cameraCtrl.snapshot();
    if (this.cameraRef !== null) {
      this.cameraRef.position.set(snap.cameraX, snap.cameraY, snap.cameraZ);
      this.cameraRef.lookAt(snap.cameraX, snap.cameraY, 0);
      this.cameraRef.aspect = snap.viewportWidth / Math.max(snap.viewportHeight, 1);
      this.cameraRef.updateProjectionMatrix();
    }
    this.syncUniform("uPxPerTile", snap.pxPerTile);
    this.markers?.setZoomOpacity(snap.pxPerTile);
    this.symbols?.setPxPerTile(snap.pxPerTile);
    this.progressive?.updateCamera(snap.viewTileX, snap.viewTileY, snap.pxPerTile, snap.viewportWidth, snap.viewportHeight);
    if (this.borderMat !== null) {
      const bPx = this.borderMat.uniforms["uPxPerTile"];
      const bProvA = this.borderMat.uniforms["uProvAlpha"];
      const bRegA = this.borderMat.uniforms["uRegionAlpha"];
      if (bPx !== undefined) bPx.value = snap.pxPerTile;
      this.viewportVec.set(snap.viewportWidth, snap.viewportHeight);
      const t = Math.min(1, Math.max(0, (snap.pxPerTile - snap.fitZoomPx * 1.15) / Math.max(1e-4, snap.fitZoomPx * 0.55)));
      if (bProvA !== undefined) bProvA.value = 0.80 * (t * t * (3 - 2 * t));
      if (bRegA !== undefined) bRegA.value = 0.80;
    }
    this.emitLabelsIfChanged();
  }

  private emitLabelsIfChanged(): void {
    if (!this.namesVisible || this.callbacks.onLabelsUpdate === undefined || this.labelAnchors.length === 0) return;
    const snap = this.cameraCtrl.snapshot();
    const key = `${Math.round(snap.centerTileX * 10)}:${Math.round(snap.centerTileY * 10)}:${Math.round(snap.pxPerTile * 100)}:${Math.round(snap.viewportWidth)}x${Math.round(snap.viewportHeight)}:${this.labelAnchors.length}`;
    if (key === this.lastLabelKey) return;
    this.lastLabelKey = key;
    this.callbacks.onLabelsUpdate(projectMapLabels(this.labelAnchors, this.cameraCtrl));
  }
}
