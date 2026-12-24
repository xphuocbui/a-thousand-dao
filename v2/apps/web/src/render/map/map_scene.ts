/**
 * Live 705-province Three.js `WebGLRenderer` campaign map implementing `ManagedScene`.
 *
 * Strictly owns every GPU resource inside `ResourceScope` (zero bare `new THREE.*` GPU
 * allocations, zero React imports, zero WebGPU/TSL). Provides smooth pan/zoom, WASD
 * panning (suppressed during text input via `shouldSuppressHotkey`), O(1) CPU spatial
 * picking, single animation clock (`t=0` under `reduced_motion`), and clean async-safe
 * disposal across 30+ mount/unmount cycles (`Δgeometries === 0 && Δtextures === 0`).
 */

import * as THREE from "three";
import type {
  MapPlacePin,
  MapProvinceCell,
  MapSnapshotView,
  MapTravelerCluster,
} from "@ttd/bridge-types";
import { shouldSuppressHotkey } from "../../ui/input/index.js";
import type { ResourceScope } from "../resource_scope.js";
import type { ManagedScene } from "../webgl_host.js";
import {
  buildParchmentFallbackCanvas,
  loadFarMapImage,
  loadMapStaticData,
  loadNearMapImage,
  type MapStaticData,
} from "./map_assets.js";
import {
  DRAG_THRESHOLD_PX,
  MAP_GRID_HEIGHT,
  MAP_GRID_WIDTH,
  MapCameraController,
} from "./map_camera.js";
import {
  createBorderLinesGeometry,
  createTerrainQuadGeometry,
  updateBorderKinds,
} from "./map_geometry.js";
import {
  buildMapLabelAnchors,
  projectMapLabels,
  type LabelAnchor,
  type MapFloatingLabel,
} from "./map_labels.js";
import { MapMarkerLayers } from "./map_markers.js";
export type { MapFloatingLabel } from "./map_labels.js";
import {
  PALETTE_TEX_WIDTH,
  fillProvincePaletteBuffer,
  normalizeLensId,
} from "./map_palettes.js";
import { BORDER_FRAG, BORDER_VERT, TERRAIN_FRAG, TERRAIN_VERT } from "./map_shaders.js";
import { pickMapEntity } from "./province_picker.js";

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
}

/** 705-province painted campaign map rendered inside the single persistent `WebGLHost`. */
export class MapScene implements ManagedScene {
  private readonly cameraCtrl = new MapCameraController();
  private readonly callbacks: MapSceneCallbacks;
  private readonly pressedKeys = new Set<string>();
  private readonly paletteBytes = new Uint8Array(PALETTE_TEX_WIDTH * 4);

  private scope: ResourceScope | null = null;
  private sceneRef: THREE.Scene | null = null;
  private cameraRef: THREE.PerspectiveCamera | null = null;
  private terrainMat: THREE.ShaderMaterial | null = null;
  private borderMat: THREE.ShaderMaterial | null = null;
  private borderGeom: THREE.BufferGeometry | null = null;
  private markers: MapMarkerLayers | null = null;
  private paletteTex: THREE.DataTexture | null = null;

  private staticData: MapStaticData | null = null;
  private labelAnchors: readonly LabelAnchor[] = [];
  private lastLabelKey = "";
  private hasFittedViewport = false;
  private userMovedCamera = false;
  private snapshot: MapSnapshotView | null = null;
  private reducedMotion = false;
  private colorblind = false;
  private hoverProvId = 0;
  private selectedProvId = 0;
  private animTime = 0;
  private mountToken = 0;
  private disposed = false;

  private dragging = false;
  private dragMoved = false;
  private dragStartX = 0;
  private dragStartY = 0;
  private lastPointerX = 0;
  private lastPointerY = 0;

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

    const paletteTex = scope.createDataTexture(this.paletteBytes, PALETTE_TEX_WIDTH, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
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
        uPaletteTex: { value: paletteTex },
        uHasFarTex: { value: 0 },
        uHasNearTex: { value: 0 },
        uHasIdGrid: { value: 0 },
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
    scene.add(new THREE.Mesh(terrainGeom, this.terrainMat));

    this.borderMat = scope.createShaderMaterial({
      vertexShader: BORDER_VERT,
      fragmentShader: BORDER_FRAG,
      transparent: true,
      depthWrite: false,
      uniforms: {
        uPxPerTile: { value: this.cameraCtrl.snapshot().pxPerTile },
        uHalfWidthPx: { value: 0.65 },
        uViewport: { value: new THREE.Vector2(1280, 720) },
        uProvAlpha: { value: 0.45 },
        uRegionAlpha: { value: 0.72 },
        uHolderAlpha: { value: 0.88 },
      },
    });

    this.markers = new MapMarkerLayers(scope, scene, this.reducedMotion);

    if (this.staticData !== null) {
      this.applyStaticData(this.staticData);
    }
    this.refreshPaletteAndMarkers();
    void this.loadAssetsAsync(token);
  }

  /** Attaches pointer & keyboard navigation listeners owned by the active `ResourceScope`. */
  bindCanvasEvents(canvas: HTMLCanvasElement, scope: ResourceScope): void {
    scope.ownListener(canvas, "pointerdown", (ev) => {
      if (ev.button !== 0 && ev.button !== 1) return;
      this.dragging = true;
      this.dragMoved = false;
      this.dragStartX = ev.clientX;
      this.dragStartY = ev.clientY;
      this.lastPointerX = ev.clientX;
      this.lastPointerY = ev.clientY;
      if (ev.button === 1) ev.preventDefault();
    });

    scope.ownListener(canvas, "pointermove", (ev) => {
      const rect = canvas.getBoundingClientRect();
      this.cameraCtrl.setViewport(rect.width, rect.height, false);
      if (this.dragging) {
        const dx = ev.clientX - this.lastPointerX;
        const dy = ev.clientY - this.lastPointerY;
        this.lastPointerX = ev.clientX;
        this.lastPointerY = ev.clientY;
        if (!this.dragMoved && Math.hypot(ev.clientX - this.dragStartX, ev.clientY - this.dragStartY) >= DRAG_THRESHOLD_PX) {
          this.dragMoved = true;
          this.callbacks.onNavigationStarted?.();
        }
        if (this.dragMoved) {
          this.userMovedCamera = true;
          this.cameraCtrl.panByScreenDelta(dx, dy);
          this.syncCameraToThree();
        }
        return;
      }
      this.emitHoverAt(ev.clientX - rect.left, ev.clientY - rect.top);
    });

    scope.ownListener(canvas, "pointerup", (ev) => {
      if (!this.dragging) return;
      const wasDrag = this.dragMoved;
      this.dragging = false;
      this.dragMoved = false;
      if (!wasDrag && ev.button === 0) {
        const rect = canvas.getBoundingClientRect();
        this.cameraCtrl.setViewport(rect.width, rect.height, false);
        this.emitClickAt(ev.clientX - rect.left, ev.clientY - rect.top);
      }
    });

    scope.ownListener(canvas, "pointerleave", () => {
      this.dragging = false;
      this.dragMoved = false;
      if (this.hoverProvId !== 0) {
        this.hoverProvId = 0;
        this.syncHoverUniform();
        this.callbacks.onProvinceHover?.(null);
      }
    });

    scope.ownListener(
      canvas,
      "wheel",
      (ev) => {
        ev.preventDefault();
        this.userMovedCamera = true;
        const rect = canvas.getBoundingClientRect();
        this.cameraCtrl.setViewport(rect.width, rect.height, false);
        this.cameraCtrl.zoomAtScreen(ev.clientX - rect.left, ev.clientY - rect.top, ev.deltaY < 0 ? 1.16 : 1 / 1.16);
        this.syncCameraToThree();
        this.callbacks.onNavigationStarted?.();
      },
      { passive: false },
    );

    const onKeyDown = (ev: KeyboardEvent): void => {
      if (shouldSuppressHotkey(ev)) return;
      const key = ev.key.toLowerCase();
      if (key === "0") {
        this.resetView();
        this.callbacks.onNavigationStarted?.();
      } else if (key === "+" || key === "=") {
        this.zoomStep(1.25);
        this.callbacks.onNavigationStarted?.();
      } else if (key === "-") {
        this.zoomStep(0.8);
        this.callbacks.onNavigationStarted?.();
      } else if (key === "w" || key === "a" || key === "s" || key === "d" || key.startsWith("arrow")) {
        this.pressedKeys.add(key);
      }
    };
    const onKeyUp = (ev: KeyboardEvent): void => { this.pressedKeys.delete(ev.key.toLowerCase()); };
    const onBlur = (): void => { this.pressedKeys.clear(); };
    window.addEventListener("keydown", onKeyDown);
    window.addEventListener("keyup", onKeyUp);
    window.addEventListener("blur", onBlur);
    scope.onDispose(() => {
      window.removeEventListener("keydown", onKeyDown);
      window.removeEventListener("keyup", onKeyUp);
      window.removeEventListener("blur", onBlur);
      this.pressedKeys.clear();
    });
  }

  setSnapshot(snap: MapSnapshotView | null): void {
    this.snapshot = snap;
    const snow = this.terrainMat?.uniforms["uSeasonSnow"];
    if (snow !== undefined) snow.value = this.seasonSnowWeight();
    this.refreshPaletteAndMarkers();
  }

  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    if (flag) this.animTime = 0;
    const rm = this.terrainMat?.uniforms["uReducedMotion"];
    const ut = this.terrainMat?.uniforms["uTime"];
    if (rm !== undefined) rm.value = flag ? 1 : 0;
    if (flag && ut !== undefined) ut.value = 0;
    this.markers?.setReducedMotion(flag);
  }

  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag;
    this.refreshPaletteAndMarkers();
  }

  setSelectedProvince(provinceId: number): void {
    this.selectedProvId = provinceId;
    const u = this.terrainMat?.uniforms["uSelectedProvId"];
    if (u !== undefined) u.value = provinceId;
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
    const ut = this.terrainMat?.uniforms["uTime"];
    if (ut !== undefined) ut.value = this.animTime;
    this.markers?.setTime(this.animTime);
  }

  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    const size = new THREE.Vector2();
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
    this.markers = null;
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
      // Fallback parchment canvas remains visible without throwing unhandled rejections.
    }
    await this.attachImageTexture(token, loadFarMapImage, "uFarTex", "uHasFarTex");
    await this.attachImageTexture(token, loadNearMapImage, "uNearTex", "uHasNearTex");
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
    const uHas = this.terrainMat?.uniforms["uHasIdGrid"];
    if (uId !== undefined) uId.value = fullIdTex;
    if (uHas !== undefined) uHas.value = 1;

    if (this.borderGeom === null && this.borderMat !== null) {
      const regionByProv = new Map<number, number>();
      const ownerByProv = new Map<number, string | null>();
      for (const p of data.provinces) regionByProv.set(p.id, p.region);
      for (const p of this.snapshot?.provinces ?? []) ownerByProv.set(p.id, p.owner_sect_id);
      const geom = createBorderLinesGeometry(scope, data.borderLines, regionByProv, ownerByProv);
      this.borderGeom = geom;
      const mesh = new THREE.Mesh(geom, this.borderMat);
      mesh.frustumCulled = false;
      scene.add(mesh);
    }
  }

  private refreshPaletteAndMarkers(): void {
    const provinces = this.snapshot?.provinces ?? [];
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
    this.markers?.updatePlaces(this.snapshot?.places ?? []);
    this.markers?.updateTravelers(this.snapshot?.travelers ?? []);
    this.markers?.updateBeacons(this.snapshot?.player_tile ?? null, this.snapshot?.abode_tile ?? null);
  }

  private emitHoverAt(screenX: number, screenY: number): void {
    const [tileX, tileY] = this.cameraCtrl.screenToTile(screenX, screenY);
    const pick = pickMapEntity(this.staticData?.idGrid ?? null, this.snapshot?.places ?? [], this.snapshot?.travelers ?? [], tileX, tileY, this.cameraCtrl.snapshot().pxPerTile);
    if (pick.provinceId !== this.hoverProvId) {
      this.hoverProvId = pick.provinceId;
      this.syncHoverUniform();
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

  private syncHoverUniform(): void {
    const u = this.terrainMat?.uniforms["uHoverProvId"];
    if (u !== undefined) u.value = this.hoverProvId;
  }

  private syncCameraToThree(): void {
    const snap = this.cameraCtrl.snapshot();
    if (this.cameraRef !== null) {
      this.cameraRef.position.set(snap.cameraX, snap.cameraY, snap.cameraZ);
      this.cameraRef.lookAt(snap.cameraX, snap.cameraY, 0);
      this.cameraRef.aspect = snap.viewportWidth / Math.max(snap.viewportHeight, 1);
      this.cameraRef.updateProjectionMatrix();
    }
    const uPx = this.terrainMat?.uniforms["uPxPerTile"];
    if (uPx !== undefined) uPx.value = snap.pxPerTile;
    this.markers?.setZoomOpacity(snap.pxPerTile);
    if (this.borderMat !== null) {
      const bPx = this.borderMat.uniforms["uPxPerTile"];
      const bVp = this.borderMat.uniforms["uViewport"];
      const bProvA = this.borderMat.uniforms["uProvAlpha"];
      const bRegA = this.borderMat.uniforms["uRegionAlpha"];
      if (bPx !== undefined) bPx.value = snap.pxPerTile;
      if (bVp !== undefined) bVp.value = new THREE.Vector2(snap.viewportWidth, snap.viewportHeight);
      if (bProvA !== undefined) bProvA.value = Math.min(0.72, Math.max(0.0, (snap.pxPerTile - 2.0) / 3.5));
      if (bRegA !== undefined) bRegA.value = Math.min(0.78, Math.max(0.32, 0.35 + (snap.pxPerTile - 1.5) * 0.08));
    }
    this.emitLabelsIfChanged();
  }

  private emitLabelsIfChanged(): void {
    if (this.callbacks.onLabelsUpdate === undefined || this.labelAnchors.length === 0) return;
    const snap = this.cameraCtrl.snapshot();
    const key = `${Math.round(snap.centerTileX * 10)}:${Math.round(snap.centerTileY * 10)}:${Math.round(snap.pxPerTile * 100)}:${Math.round(snap.viewportWidth)}x${Math.round(snap.viewportHeight)}:${this.labelAnchors.length}`;
    if (key === this.lastLabelKey) return;
    this.lastLabelKey = key;
    this.callbacks.onLabelsUpdate(projectMapLabels(this.labelAnchors, this.cameraCtrl));
  }
}
