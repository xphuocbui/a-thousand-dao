/**
 * Live 705-province Three.js `WebGLRenderer` Song ink-wash campaign atlas (`ManagedScene`).
 *
 * Strictly owns every GPU resource inside `ResourceScope` (zero bare `new THREE.*` GPU
 * allocations, zero React imports, zero WebGPU/TSL). Provides full edge-to-edge ink-wash
 * sea, smooth dual-sided coastal SDF, real v1 painted palace/citadel/harbor atlas sprites,
 * live border/traveler/name visibility toggles, and clean 30-cycle disposal (`Δ=0`).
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
import {
  buildParchmentFallbackCanvas,
  loadFarMapImage,
  loadMapStaticData,
  loadNearMapImage,
  type MapStaticData,
} from "./map_assets.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MapCameraController } from "./map_camera.js";
import { createBorderLinesGeometry, createTerrainQuadGeometry, updateBorderKinds } from "./map_geometry.js";
import { bindMapCanvasEvents } from "./map_input.js";
import {
  buildMapLabelAnchors,
  projectMapLabels,
  type LabelAnchor,
  type MapFloatingLabel,
} from "./map_labels.js";
import { MapMarkerLayers } from "./map_markers.js";
import { PALETTE_TEX_WIDTH, fillProvincePaletteBuffer, normalizeLensId } from "./map_palettes.js";
import { BORDER_FRAG, BORDER_VERT, TERRAIN_FRAG, TERRAIN_VERT } from "./map_shaders.js";
import { MapSymbolLayers, loadSymbolAtlasCanvas } from "./map_symbols.js";
import { pickMapEntity } from "./province_picker.js";

export type { MapFloatingLabel } from "./map_labels.js";

const KEY_PAN_SPEED_PX = 420;

export interface MapHoverEvent {
  readonly provinceId: number;
  readonly name: string;
  readonly screenX: number;
  readonly screenY: number;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
}

export interface MapClickEvent {
  readonly provinceId: number;
  readonly name: string;
  readonly screenX: number;
  readonly screenY: number;
  readonly tileX: number;
  readonly tileY: number;
  readonly place: MapPlacePin | null;
  readonly traveler: MapTravelerCluster | null;
}

export interface MapSceneCallbacks {
  readonly onProvinceHover?: (ev: MapHoverEvent | null) => void;
  readonly onProvinceClick?: (ev: MapClickEvent) => void;
  readonly onNavigationStarted?: () => void;
  readonly onLabelsUpdate?: (labels: readonly MapFloatingLabel[]) => void;
}

export interface MapSceneInfo {
  readonly lens: string;
  readonly provinceCount: number;
  readonly placeCount: number;
  readonly travelerCount: number;
  readonly hoverProvinceId: number;
  readonly selectedProvinceId: number;
  readonly pxPerTile: number;
  readonly centerTileX: number;
  readonly centerTileY: number;
  readonly staticLoaded: boolean;
  readonly reducedMotion: boolean;
  readonly bordersVisible: boolean;
  readonly travelersVisible: boolean;
  readonly namesVisible: boolean;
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
  private terrainMat: THREE.ShaderMaterial | null = null;
  private borderMat: THREE.ShaderMaterial | null = null;
  private borderGeom: THREE.BufferGeometry | null = null;
  private borderMesh: THREE.Mesh | null = null;
  private markers: MapMarkerLayers | null = null;
  private symbols: MapSymbolLayers | null = null;
  private paletteTex: THREE.DataTexture | null = null;

  private staticData: MapStaticData | null = null;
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

    const idTex = scope.createDataTexture(new Uint8Array(4), 1, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
    idTex.magFilter = THREE.NearestFilter;
    idTex.minFilter = THREE.NearestFilter;
    idTex.flipY = false;
    idTex.needsUpdate = true;

    const coastTex = scope.createDataTexture(new Uint8Array([255]), 1, 1, THREE.RedFormat, THREE.UnsignedByteType);
    coastTex.magFilter = THREE.LinearFilter;
    coastTex.minFilter = THREE.LinearFilter;
    coastTex.flipY = false;
    coastTex.needsUpdate = true;

    const paletteTex = scope.createDataTexture(this.paletteBytes, PALETTE_TEX_WIDTH, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
    paletteTex.colorSpace = THREE.SRGBColorSpace;
    paletteTex.magFilter = THREE.NearestFilter;
    paletteTex.minFilter = THREE.NearestFilter;
    paletteTex.flipY = false;
    this.paletteTex = paletteTex;

    const terrainGeom = createTerrainQuadGeometry(scope);
    this.terrainMat = scope.createShaderMaterial({
      vertexShader: TERRAIN_VERT,
      fragmentShader: TERRAIN_FRAG,
      uniforms: {
        uFallbackTex: { value: fallbackTex },
        uFarTex: { value: fallbackTex },
        uNearTex: { value: fallbackTex },
        uIdTex: { value: idTex },
        uCoastTex: { value: coastTex },
        uPaletteTex: { value: paletteTex },
        uHasFarTex: { value: 0 },
        uHasNearTex: { value: 0 },
        uHasIdGrid: { value: 0 },
        uHasCoastTex: { value: 0 },
        uBordersOn: { value: this.bordersVisible ? 1 : 0 },
        uPxPerTile: { value: this.cameraCtrl.snapshot().pxPerTile },
        uTime: { value: 0 },
        uReducedMotion: { value: this.reducedMotion ? 1 : 0 },
        uHoverProvId: { value: this.hoverProvId },
        uSelectedProvId: { value: this.selectedProvId },
        uSeasonSnow: { value: this.seasonSnowWeight() },
        uGridSize: { value: new THREE.Vector2(MAP_GRID_WIDTH, MAP_GRID_HEIGHT) },
        uPaletteWidth: { value: PALETTE_TEX_WIDTH },
      },
    });
    const terrainMesh = new THREE.Mesh(terrainGeom, this.terrainMat);
    terrainMesh.frustumCulled = false;
    scene.add(terrainMesh);

    this.borderMat = scope.createShaderMaterial({
      vertexShader: BORDER_VERT,
      fragmentShader: BORDER_FRAG,
      transparent: true,
      depthWrite: false,
      side: THREE.DoubleSide,
      uniforms: {
        uPxPerTile: { value: this.cameraCtrl.snapshot().pxPerTile },
        uHalfWidthPx: { value: 0.90 },
        uViewport: { value: this.viewportVec },
        uProvAlpha: { value: 0.45 },
        uRegionAlpha: { value: 0.78 },
        uHolderAlpha: { value: 0.94 },
        uBordersOn: { value: this.bordersVisible ? 1 : 0 },
      },
    });

    this.markers = new MapMarkerLayers(scope, scene, this.reducedMotion);
    this.markers.setTravelersVisible(this.travelersVisible);
    this.symbols = new MapSymbolLayers(scope, scene, this.cameraCtrl.snapshot().pxPerTile);

    if (this.staticData !== null) this.applyStaticData(this.staticData);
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
    if (this.borderMesh !== null) this.borderMesh.visible = visible;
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
    this.cameraCtrl.zoomAtScreen(snap.viewportWidth * 0.5, snap.viewportHeight * 0.5, factor);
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

  info(): MapSceneInfo {
    const snap = this.cameraCtrl.snapshot();
    return {
      lens: this.snapshot?.lens ?? "sect_realms",
      provinceCount: this.staticData?.provinces.length ?? this.snapshot?.provinces.length ?? 0,
      placeCount: this.snapshot?.places.length ?? 0,
      travelerCount: this.snapshot?.travelers.length ?? 0,
      hoverProvinceId: this.hoverProvId,
      selectedProvinceId: this.selectedProvId,
      pxPerTile: snap.pxPerTile,
      centerTileX: snap.centerTileX,
      centerTileY: snap.centerTileY,
      staticLoaded: this.staticData !== null,
      reducedMotion: this.reducedMotion,
      bordersVisible: this.bordersVisible,
      travelersVisible: this.travelersVisible,
      namesVisible: this.namesVisible,
    };
  }

  update(dtSeconds: number, _elapsedSeconds: number): void {
    this.animTime = this.reducedMotion ? 0 : this.animTime + dtSeconds;
    if (this.pressedKeys.size > 0) {
      let mx = 0;
      let my = 0;
      if (this.pressedKeys.has("a") || this.pressedKeys.has("arrowleft")) mx -= 1;
      if (this.pressedKeys.has("d") || this.pressedKeys.has("arrowright")) mx += 1;
      if (this.pressedKeys.has("w") || this.pressedKeys.has("arrowup")) my -= 1;
      if (this.pressedKeys.has("s") || this.pressedKeys.has("arrowdown")) my += 1;
      if (mx !== 0 || my !== 0) {
        const snap = this.cameraCtrl.snapshot();
        const stepTiles = (KEY_PAN_SPEED_PX * dtSeconds) / Math.max(snap.pxPerTile, 0.25);
        this.cameraCtrl.panByTiles(mx * stepTiles, my * stepTiles);
        this.syncCameraToThree();
        this.callbacks.onNavigationStarted?.();
      }
    }
    this.syncUniform("uTime", this.animTime);
    this.markers?.setTime(this.animTime);
  }

  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    const size = this.viewportVec;
    renderer.getSize(size);
    if (size.x > 0 && size.y > 0) {
      const autoFit = !this.hasFittedViewport && !this.userMovedCamera;
      this.hasFittedViewport = true;
      this.cameraCtrl.setViewport(size.x, size.y, autoFit);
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
    this.scope = null;
    this.sceneRef = null;
    this.cameraRef = null;
    this.terrainMat = null;
    this.borderMat = null;
    this.borderGeom = null;
    this.borderMesh = null;
    this.markers = null;
    this.symbols = null;
    this.paletteTex = null;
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
      this.attachImageTexture(token, loadFarMapImage, "uFarTex", "uHasFarTex"),
      this.attachImageTexture(token, loadNearMapImage, "uNearTex", "uHasNearTex"),
      this.attachSymbolAtlas(token),
    ]);
  }

  private async attachSymbolAtlas(token: number): Promise<void> {
    const canvas = await loadSymbolAtlasCanvas();
    if (this.disposed || this.mountToken !== token || this.scope === null || canvas === null) return;
    this.symbols?.attachAtlasCanvas(this.scope, canvas);
  }

  private async attachImageTexture(
    token: number,
    loader: () => Promise<HTMLImageElement | null>,
    texUniform: string,
    flagUniform: string,
  ): Promise<void> {
    const img = await loader();
    if (this.disposed || this.mountToken !== token || this.scope === null || img === null) return;
    const tex = this.scope.createTexture();
    tex.image = img;
    tex.colorSpace = THREE.SRGBColorSpace;
    tex.generateMipmaps = true;
    tex.minFilter = THREE.LinearMipmapLinearFilter;
    tex.magFilter = THREE.LinearFilter;
    tex.needsUpdate = true;
    const uTex = this.terrainMat?.uniforms[texUniform];
    const uFlag = this.terrainMat?.uniforms[flagUniform];
    if (uTex !== undefined) uTex.value = tex;
    if (uFlag !== undefined) uFlag.value = 1;
  }

  private applyStaticData(data: MapStaticData): void {
    const scope = this.scope;
    const scene = this.sceneRef;
    if (scope === null || scene === null) return;

    const fullIdTex = scope.createDataTexture(data.idRgba, MAP_GRID_WIDTH, MAP_GRID_HEIGHT, THREE.RGBAFormat, THREE.UnsignedByteType);
    fullIdTex.magFilter = THREE.NearestFilter;
    fullIdTex.minFilter = THREE.NearestFilter;
    fullIdTex.flipY = false;
    fullIdTex.needsUpdate = true;
    const uId = this.terrainMat?.uniforms["uIdTex"];
    if (uId !== undefined) uId.value = fullIdTex;
    this.syncUniform("uHasIdGrid", 1);

    const fullCoastTex = scope.createDataTexture(data.coastDist, MAP_GRID_WIDTH, MAP_GRID_HEIGHT, THREE.RedFormat, THREE.UnsignedByteType);
    fullCoastTex.magFilter = THREE.LinearFilter;
    fullCoastTex.minFilter = THREE.LinearFilter;
    fullCoastTex.flipY = false;
    fullCoastTex.needsUpdate = true;
    const uCoast = this.terrainMat?.uniforms["uCoastTex"];
    if (uCoast !== undefined) uCoast.value = fullCoastTex;
    this.syncUniform("uHasCoastTex", 1);

    if (this.borderGeom === null && this.borderMat !== null) {
      const regionByProv = new Map<number, number>();
      const ownerByProv = new Map<number, string | null>();
      for (const p of data.provinces) regionByProv.set(p.id, p.region);
      for (const p of this.snapshot?.provinces ?? []) ownerByProv.set(p.id, p.owner_sect_id);
      const geom = createBorderLinesGeometry(scope, data.borderLines, regionByProv, ownerByProv);
      this.borderGeom = geom;
      const mesh = new THREE.Mesh(geom, this.borderMat);
      mesh.frustumCulled = false;
      mesh.renderOrder = 2;
      mesh.visible = this.bordersVisible;
      this.borderMesh = mesh;
      scene.add(mesh);
    }
  }

  private refreshPaletteAndMarkers(): void {
    const provinces = this.snapshot?.provinces ?? [];
    const places = this.snapshot?.places ?? [];
    const lens = normalizeLensId(this.snapshot?.lens ?? "sect_realms");
    if (this.snapshot !== null && provinces.length > 0) {
      fillProvincePaletteBuffer(this.paletteBytes, provinces, lens, this.colorblind);
    } else if (this.staticData !== null) {
      const synthetic: MapProvinceCell[] = this.staticData.provinces.map((p) => ({
        id: p.id, region_id: p.region, owner_sect_id: null, color_slot: ((p.region - 1) % 9) + 1, metric_norm: 0.5, name: p.name,
      }));
      fillProvincePaletteBuffer(this.paletteBytes, synthetic, "sect_realms", this.colorblind);
    }
    if (this.paletteTex !== null) this.paletteTex.needsUpdate = true;

    if (this.staticData !== null) {
      this.labelAnchors = buildMapLabelAnchors(this.staticData, this.snapshot);
      this.lastLabelKey = "";
      const regionByProv = new Map<number, number>();
      for (const p of this.staticData.provinces) regionByProv.set(p.id, p.region);
      updateBorderKinds(this.borderGeom, this.staticData.borderLines, regionByProv, provinces);
      this.markers?.updateProvinces(this.staticData, provinces, lens, this.colorblind);
      this.emitLabelsIfChanged();
    }
    this.symbols?.update(this.staticData, places);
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
    if (this.borderMat !== null) {
      const bPx = this.borderMat.uniforms["uPxPerTile"];
      const bProvA = this.borderMat.uniforms["uProvAlpha"];
      const bRegA = this.borderMat.uniforms["uRegionAlpha"];
      if (bPx !== undefined) bPx.value = snap.pxPerTile;
      this.viewportVec.set(snap.viewportWidth, snap.viewportHeight);
      if (bProvA !== undefined) bProvA.value = Math.min(0.72, Math.max(0.0, (snap.pxPerTile - 2.2) / 3.2));
      if (bRegA !== undefined) bRegA.value = Math.min(0.84, Math.max(0.42, 0.44 + (snap.pxPerTile - 1.5) * 0.09));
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
