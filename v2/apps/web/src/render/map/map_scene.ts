/**
 * Live 705-province Three.js `WebGLRenderer` Song ink-wash campaign atlas (`ManagedScene`).
 *
 * Strictly owns every GPU resource inside `ResourceScope` (zero bare `new THREE.*` GPU
 * allocations, zero React imports, zero WebGPU/TSL). All 13 layers lie at `z = 0` ordered by
 * `MAP_RENDER_ORDER` (zero parallax drift); terrain & `paper_hi` chunks use clip-space Early-Z depth ordering.
 * Pointer/context picking & label projection live in `./map_scene_interact.ts`.
 */

import * as THREE from "three";
import type { MapProvinceCell, MapSnapshotView } from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import type { ManagedScene } from "../webgl_host.js";
import { MapAliveLayer, type AliveLayerStats } from "./map_alive_layer.js";
import { loadMapStaticData, loadOverviewBitmap, loadSeaRippleBitmap, type MapStaticData } from "./map_assets.js";
import { loadTerrainExtraData, type TerrainExtraData } from "./map_binary_data.js";
import { fillBorderAccentBuffer } from "./map_border_accent.js";
import type { BorderKind } from "./map_border_lines.js";
import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MapCameraController } from "./map_camera.js";
import { createBorderLinesGeometry, createTerrainQuadGeometry, updateBorderKinds } from "./map_geometry.js";
import { bindMapCanvasEvents, isMapInputBlocked } from "./map_input.js";
import { buildMapLabelAnchors, defaultRegionSlot, type LabelAnchor, type MapFloatingLabel } from "./map_labels.js";
import { MAP_RENDER_ORDER } from "./map_layers.js";
import { MapMarkerLayers } from "./map_markers.js";
import { NOISE_TEX_SIZE, loadTerrainNoiseRgbaAsync } from "./map_noise.js";
import { PALETTE_TEX_WIDTH, collectProjectProvinceIds, fillProvincePaletteBuffer, getLensShaderParams, normalizeLensId, type MapLensId } from "./map_palettes.js";
import { MapProgressiveCache, type ProgressiveCacheStats } from "./map_progressive_cache.js";
import { MapProvinceOutlineLayer } from "./map_province_outline.js";
import { bindTerrainExtraTextures, buildBorderLookupMaps, buildTerrainUniforms, classifyBorderKinds, computeMapAuditStats, computeProvinceQiNorms, createMapMountTextures, makeMapDataTex, makeTerrainNoiseTex, registerMapAuditHook, seasonSnowShiftC, syncBorderMaterialUniforms, syncTerrainLensUniforms, unregisterMapAuditHook, type MapAuditStats, type MapContextMenuEvent } from "./map_scene_helpers.js";
import { MapLensTransition, computeSceneLabelsWithObstacles, computeViewTileRect, emitMapContextPick, isClientPointOnCanvas, pickMapAtScreen, readDocumentLocale, resolveMapProvinceName, syncCameraViewport, type MapClickEvent, type MapHoverEvent } from "./map_scene_interact.js";
import { BORDER_FRAG, BORDER_VERT, TERRAIN_FRAG, TERRAIN_VERT } from "./map_shaders.js";
import { MapSymbolLayers, loadSymbolAtlasCanvas } from "./map_symbols.js";
import { configureArtTexture, configureSeaRippleTexture, releasePicture, uploadPicture } from "./map_texture_upload.js";
import { MapTradeRoutesLayer } from "./map_trade_routes.js";

export type { MapFloatingLabel } from "./map_labels.js";
export type { MapContextMenuEvent } from "./map_scene_helpers.js";
export type { MapClickEvent, MapHoverEvent } from "./map_scene_interact.js";

const KEY_PAN_SPEED_PX = 420;

export interface MapSceneCallbacks {
  readonly onProvinceHover?: (ev: MapHoverEvent | null) => void;
  readonly onProvinceClick?: (ev: MapClickEvent) => void;
  readonly onContextMenu?: (ev: MapContextMenuEvent) => void;
  readonly onSelectLens?: (lensId: MapLensId) => void;
  readonly onNavigationStarted?: () => void;
  readonly onLabelsUpdate?: (labels: readonly MapFloatingLabel[]) => void;
  readonly onAssetReady?: () => void;
  readonly onRenderNeeded?: () => void;
  readonly onLoopDemandChanged?: () => void;
}
export interface MapSceneInfo {
  readonly lens: string; readonly provinceCount: number; readonly placeCount: number; readonly travelerCount: number;
  readonly hoverProvinceId: number; readonly selectedProvinceId: number; readonly pxPerTile: number;
  readonly centerTileX: number; readonly centerTileY: number; readonly staticLoaded: boolean;
  readonly reducedMotion: boolean; readonly bordersVisible: boolean; readonly travelersVisible: boolean;
  readonly namesVisible: boolean;
}

/** 705-province painted campaign map rendered inside the single persistent `WebGLHost`. */
export class MapScene implements ManagedScene {
  /** Re-mounts cleanly on `webglcontextrestored` so GPU-only (`tex.image = null`) art reloads safely (S15-P0-01). */
  readonly remountOnContextRestore = true;

  private readonly cameraCtrl = new MapCameraController();
  private readonly callbacks: MapSceneCallbacks;
  private readonly pressedKeys = new Set<string>();
  private readonly paletteBytes = new Uint8Array(PALETTE_TEX_WIDTH * 4);
  private readonly lensTransition = new MapLensTransition(PALETTE_TEX_WIDTH * 4);
  private readonly borderAccentBytes = new Uint8Array(PALETTE_TEX_WIDTH * 4);
  private readonly viewportVec = new THREE.Vector2(1280, 720);

  private scope: ResourceScope | null = null; private sceneRef: THREE.Scene | null = null;
  private cameraRef: THREE.PerspectiveCamera | null = null; private rendererRef: THREE.WebGLRenderer | null = null;
  private canvasRef: HTMLCanvasElement | null = null; private terrainMat: THREE.ShaderMaterial | null = null;
  private borderMat: THREE.ShaderMaterial | null = null; private borderGeom: THREE.BufferGeometry | null = null;
  private markers: MapMarkerLayers | null = null; private symbols: MapSymbolLayers | null = null;
  private alive: MapAliveLayer | null = null; private progressive: MapProgressiveCache | null = null;
  private provinceOutline: MapProvinceOutlineLayer | null = null; private tradeRoutes: MapTradeRoutesLayer | null = null;
  private paletteTex: THREE.DataTexture | null = null; private borderAccentTex: THREE.DataTexture | null = null;
  private qiNormByProv: ReadonlyMap<number, number> | undefined = undefined;

  private staticData: MapStaticData | null = null; private terrainExtra: TerrainExtraData | null = null;
  private staticApplied = false; private extraApplied = false; private noiseApplied = false;
  private borderKinds: readonly BorderKind[] = []; private borderRegions: ReadonlyMap<number, number> = new Map();
  private lastEffectiveProvs: readonly MapProvinceCell[] = [];
  private labelAnchors: readonly LabelAnchor[] = []; private seatTiles: readonly (readonly [number, number])[] = [];
  private lastLabelKey = ""; private repulsedTravelerTiles: readonly (readonly [number, number])[] = []; private userMovedCamera = false; private cameraInitialized = false;
  private cameraDirty = true; private labelsDirty = true; private cameraSyncCount = 0;
  private cachedViewRect: ReturnType<typeof computeViewTileRect> | null = null;
  private restoringContext = false; private snapshot: MapSnapshotView | null = null;
  private playerPortraitUrl: string | null = null; private locale: string | null = null;
  private reducedMotion = false; private colorblind = false;
  private bordersVisible = true; private travelersVisible = true;
  /** v1 parity (`P1-9`): off by default; controls only permanent `village`/`mine` labels. */
  private allNames = false; private hoverProvId = 0; private hasHover = false;
  private selectedProvId = 0; private animTime = 0; private mountToken = 0; private disposed = false;
  private readonly auditStatsGetter = (): MapAuditStats =>
    computeMapAuditStats(normalizeLensId(this.snapshot?.lens ?? "sect_realms"), this.lastEffectiveProvs, this.lensTransition.targetBytes, this.staticData?.borderLines ?? [], this.borderKinds, this.borderRegions);

  constructor(callbacks: MapSceneCallbacks = {}) {
    this.callbacks = callbacks;
  }

  /** Supplies the persistent `WebGLRenderer` so uploaded `ImageBitmap`s release CPU memory immediately. */
  setRenderer(renderer: THREE.WebGLRenderer | null): void { this.rendererRef = renderer; }
  /** Supplies the persistent `<canvas>` so input listeners follow `MapScene`'s mount scope (S15-P1-02). */
  setCanvas(canvas: HTMLCanvasElement | null): void { this.canvasRef = canvas; }
  /** Marks the next `dispose()` + `mount()` pair as a WebGL context restore so camera & labels persist. */
  prepareContextRestore(): void { this.restoringContext = true; }
  /** Clears held arrow-pan keys immediately when a modal/blocker opens (`RC607-P2-01`, `RC7A-P1-07`). */
  clearPressedKeys(): void { if (this.pressedKeys.size === 0) return; this.pressedKeys.clear(); this.callbacks.onLoopDemandChanged?.(); }
  /** Resets transient world-state ripple tracking & selection on New Game / world reload (`RC7A-P3-08`, `RC16-7A-P2-01`). */
  resetWorldEffects(): void { this.alive?.resetWorldEffects(); this.selectedProvId = 0; this.provinceOutline?.setSelectedProvince(0); this.callbacks.onRenderNeeded?.(); }
  /** True when the scene requires continuous per-frame updates (moving keys, glide, lens fade, or animation). */
  needsContinuousLoop(): boolean {
    return !this.reducedMotion || this.pressedKeys.size > 0 || this.cameraCtrl.isGliding() || this.lensTransition.isActive();
  }
  /** Consulted by centralized `WebGLHost` idle throttling so pan/glide/lens fades, chunk reveals & ripples stay at 60fps. */
  isInteractive(): boolean {
    return (
      this.pressedKeys.size > 0 ||
      this.cameraCtrl.isGliding() ||
      this.lensTransition.isActive() ||
      this.progressive?.hasPendingWork() === true ||
      this.alive?.hasActiveRipples() === true
    );
  }
  /** Number of dirty-gated camera sync passes executed (diagnostics / unit tests). */
  getCameraSyncCount(): number { return this.cameraSyncCount; }
  /** Consulted by `WebGLHost` after context-restore remount so `reducedMotion` never leaks RAF (`RC15-7A-P1-01`). */
  shouldResumeLoopOnRestore(): boolean { return this.needsContinuousLoop(); }
  /** Updates the active UI locale for floating Great Sect & Region labels (`RC607-P1-10`). */
  setLocale(locale: string): void {
    const next = locale.trim() || "en";
    if (this.locale === next) return;
    this.locale = next; this.rebuildLabelAnchorsAndEmit(); this.callbacks.onRenderNeeded?.();
  }
  /** Updates bottom HUD safe margin, re-fitting camera & rebuilding symbols/anchors when `fitZoomPx` changes (`RC7A-P2-05`). */
  setBottomSafeMargin(px: number): void {
    const prevMargin = this.cameraCtrl.getBottomSafeMarginPx();
    const prevFit = this.cameraCtrl.fitZoomPx();
    this.cameraCtrl.setSafeMargins({ bottom: px });
    if (!this.userMovedCamera && this.cameraCtrl.getBottomSafeMarginPx() !== prevMargin) this.cameraCtrl.reset();
    if (Math.abs(this.cameraCtrl.fitZoomPx() - prevFit) > 1e-4) { this.refreshSymbols(); this.rebuildLabelAnchorsAndEmit(); }
    else this.lastLabelKey = "";
    this.markCameraDirty(); this.syncCameraToThree(); this.callbacks.onRenderNeeded?.();
  }

  mount(scope: ResourceScope, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    const restoring = this.restoringContext;
    this.restoringContext = false; this.disposed = false; this.staticApplied = false; this.extraApplied = false; this.noiseApplied = false;
    this.scope = scope; this.sceneRef = scene; this.cameraRef = camera;
    this.mountToken += 1;
    const token = this.mountToken;
    camera.near = 0.05; camera.far = 200; this.lastLabelKey = "";
    if (!restoring && !this.cameraInitialized) {
      this.userMovedCamera = false; this.cameraCtrl.setViewport(1280, 720, true); this.cameraInitialized = true;
    }
    this.markCameraDirty(); this.syncCameraToThree();

    const { fallbackTex, noiseTex, noiseLoaded, idTex, coastTex, dummyRgba, dummyR8, dummyR16f, paletteTex, borderAccentTex } =
      createMapMountTextures(scope, this.paletteBytes, this.borderAccentBytes);
    this.noiseApplied = noiseLoaded; this.paletteTex = paletteTex; this.borderAccentTex = borderAccentTex;

    const lp = getLensShaderParams(normalizeLensId(this.snapshot?.lens ?? "sect_realms"));
    const camSnap = this.cameraCtrl.snapshot();
    this.terrainMat = scope.createShaderMaterial({
      vertexShader: TERRAIN_VERT, fragmentShader: TERRAIN_FRAG,
      depthTest: true, depthWrite: false, depthFunc: THREE.LessDepth,
      uniforms: buildTerrainUniforms({
        fallbackTex, noiseTex, idTex, coastTex, paletteTex, borderAccentTex, dummyRgba, dummyR8, dummyR16f,
        pxPerTile: camSnap.pxPerTile, time: this.animTime, reducedMotion: this.reducedMotion,
        colorblind: this.colorblind, hoverProvId: this.hoverProvId, selectedProvId: this.selectedProvId,
        season: this.snapshot?.season ?? 0, lp,
      }),
    });
    const terrainMesh = new THREE.Mesh(createTerrainQuadGeometry(scope), this.terrainMat);
    terrainMesh.frustumCulled = false;
    terrainMesh.renderOrder = MAP_RENDER_ORDER.terrain;
    scene.add(terrainMesh);

    this.borderMat = scope.createShaderMaterial({
      vertexShader: BORDER_VERT, fragmentShader: BORDER_FRAG,
      transparent: true, depthTest: false, depthWrite: false, side: THREE.DoubleSide,
      uniforms: {
        uPxPerTile: { value: camSnap.pxPerTile }, uViewport: { value: this.viewportVec },
        uProvAlpha: { value: 0.0 }, uRegionAlpha: { value: 0.80 }, uHolderAlpha: { value: 0.80 },
        uBordersOn: { value: this.bordersVisible ? 1 : 0 },
      },
    });

    const notifyAssetReady = (): void => { this.callbacks.onAssetReady?.(); };
    this.markers = new MapMarkerLayers(scope, scene, this.reducedMotion, notifyAssetReady);
    this.markers.setTravelersVisible(this.travelersVisible); this.markers.setPlayerPortraitUrl(this.playerPortraitUrl);
    this.symbols = new MapSymbolLayers(scope, scene, camSnap.pxPerTile);
    this.alive = new MapAliveLayer(scope, scene, this.rendererRef, notifyAssetReady);
    this.alive.setReducedMotion(this.reducedMotion); this.alive.setWeaveIntensity(lp.weaveIntensity);
    this.progressive = new MapProgressiveCache(scope, scene, this.terrainMat, this.rendererRef, notifyAssetReady); this.progressive.setReducedMotion(this.reducedMotion);
    this.provinceOutline = new MapProvinceOutlineLayer(scope, scene, this.viewportVec); this.provinceOutline.setSelectedProvince(this.selectedProvId); this.provinceOutline.setHoverProvince(this.hoverProvId);
    this.tradeRoutes = new MapTradeRoutesLayer(scope, scene, this.reducedMotion, notifyAssetReady);

    if (this.canvasRef !== null) this.bindCanvasEvents(this.canvasRef, scope);
    if (this.staticData !== null) this.applyStaticData(this.staticData);
    if (this.terrainExtra !== null) this.applyTerrainExtra(this.terrainExtra);
    this.refreshPaletteAndMarkers(); registerMapAuditHook(this.auditStatsGetter);
    void this.loadAssetsAsync(token);
  }

  /** Attaches pointer & keyboard navigation listeners owned by the given `ResourceScope`. */
  bindCanvasEvents(canvas: HTMLCanvasElement, scope: ResourceScope): void {
    bindMapCanvasEvents(canvas, scope, {
      cameraCtrl: this.cameraCtrl, pressedKeys: this.pressedKeys,
      onUserMove: () => { this.userMovedCamera = true; },
      onSyncCamera: () => { this.markCameraDirty(); this.syncCameraToThree(); this.callbacks.onRenderNeeded?.(); },
      onViewportSync: (w, h) => this.applyViewportSize(w, h, false),
      onHoverAt: (x, y) => this.emitHoverAt(x, y), onClickAt: (x, y) => this.emitClickAt(x, y),
      onContextMenu: (sx, sy, cx, cy) => this.emitContextMenuAt(sx, sy, cx, cy),
      onContextRepick: (cx, cy) => this.pickContextMenuAtClient(cx, cy),
      onLeave: () => {
        if (this.disposed || (this.hoverProvId === 0 && !this.hasHover)) return;
        this.hoverProvId = 0; this.hasHover = false; this.provinceOutline?.setHoverProvince(0);
        this.callbacks.onProvinceHover?.(null); this.callbacks.onRenderNeeded?.();
      },
      onResetView: () => this.resetView(),
      onHomeKey: () => { if (this.snapshot?.player_tile != null) this.focusTile(this.snapshot.player_tile); else this.resetView(); },
      onZoomStep: (factor) => this.zoomStep(factor), onSelectLens: this.callbacks.onSelectLens,
      onNavigationStarted: () => { this.callbacks.onNavigationStarted?.(); this.callbacks.onRenderNeeded?.(); },
      onLoopDemandChanged: () => this.callbacks.onLoopDemandChanged?.(),
    });
  }

  setSnapshot(snap: MapSnapshotView | null): void {
    const prev = this.snapshot;
    if (snap === null || (prev !== null && (snap.year < prev.year || (snap.year === prev.year && snap.season < prev.season)))) {
      this.alive?.resetWorldEffects();
      if (snap === null) { this.selectedProvId = 0; this.provinceOutline?.setSelectedProvince(0); }
    }
    this.snapshot = snap;
    this.syncUniform("uSnowShiftC", seasonSnowShiftC(snap?.season ?? 0));
    this.refreshPaletteAndMarkers();
    this.callbacks.onRenderNeeded?.();
  }
  setReducedMotion(flag: boolean): void {
    this.reducedMotion = flag;
    if (flag) {
      this.animTime = 0; this.syncUniform("uTime", 0); this.cameraCtrl.cancelGlide();
      const snappedDesat = this.lensTransition.snapNow(this.paletteBytes);
      if (snappedDesat !== null) { if (this.paletteTex !== null) this.paletteTex.needsUpdate = true; this.syncUniform("uLandDesatAlpha", snappedDesat); }
    }
    this.syncUniform("uReducedMotion", flag ? 1 : 0);
    this.markers?.setReducedMotion(flag); this.alive?.setReducedMotion(flag);
    this.progressive?.setReducedMotion(flag); this.tradeRoutes?.setReducedMotion(flag);
    this.callbacks.onRenderNeeded?.();
  }
  setColorblind(flag: boolean): void {
    if (this.colorblind === flag) return;
    this.colorblind = flag; this.syncUniform("uColorblind", flag ? 1 : 0); this.refreshPaletteAndMarkers(); this.callbacks.onRenderNeeded?.();
  }
  setBordersVisible(visible: boolean): void {
    this.bordersVisible = visible;
    const bu = this.borderMat?.uniforms["uBordersOn"]; if (bu !== undefined) bu.value = visible ? 1 : 0;
    this.callbacks.onRenderNeeded?.();
  }
  setTravelersVisible(visible: boolean): void { if (this.travelersVisible === visible) return; this.travelersVisible = visible; this.markers?.setTravelersVisible(visible); this.emitLabelsIfChanged(); this.callbacks.onRenderNeeded?.(); }
  setPlayerPortraitUrl(url: string | null): void { this.playerPortraitUrl = url; this.markers?.setPlayerPortraitUrl(url); this.callbacks.onRenderNeeded?.(); }
  /** v1 parity (`P1-9`): toggles permanent labels for `village` and `mine` only; never clears sect/major labels. */
  setAllNames(on: boolean): void {
    if (this.allNames === on) return;
    this.allNames = on; this.lastLabelKey = ""; this.refreshSymbols(); this.emitLabelsIfChanged(); this.callbacks.onRenderNeeded?.();
  }
  /** Compatibility alias forwarding to `setAllNames` (`App.tsx` & `map_host.ts`). */
  setNamesVisible(visible: boolean): void { this.setAllNames(visible); }
  setSelectedProvince(provinceId: number): void { this.selectedProvId = provinceId; this.provinceOutline?.setSelectedProvince(provinceId); this.callbacks.onRenderNeeded?.(); }
  focusTile(tile: readonly [number, number], targetZoomPx?: number): void {
    this.userMovedCamera = true;
    if (!this.reducedMotion && this.scope !== null) this.cameraCtrl.glideToTile(tile[0], tile[1], targetZoomPx);
    else this.cameraCtrl.focusTile(tile[0], tile[1], targetZoomPx);
    this.markCameraDirty(); this.syncCameraToThree(); this.callbacks.onRenderNeeded?.();
  }
  zoomStep(factor: number): void {
    this.userMovedCamera = true;
    const snap = this.cameraCtrl.snapshot();
    this.cameraCtrl.zoomAtScreen(snap.safeCenterX, snap.safeCenterY, factor);
    this.markCameraDirty(); this.syncCameraToThree(); this.callbacks.onRenderNeeded?.();
  }
  resetView(): void {
    this.userMovedCamera = false;
    if (!this.reducedMotion && this.scope !== null) this.cameraCtrl.glideToReset();
    else this.cameraCtrl.reset();
    this.markCameraDirty(); this.syncCameraToThree(); this.callbacks.onRenderNeeded?.();
  }
  getProvinceScreenPoint(provinceId: number): readonly [number, number] | null {
    const meta = this.staticData?.provinceById.get(provinceId);
    return meta !== undefined ? this.cameraCtrl.tileToScreen(meta.centre[0], meta.centre[1]) : null;
  }
  getAliveStats(): AliveLayerStats | null { return this.alive?.stats() ?? null; }
  getCacheStats(): ProgressiveCacheStats | null { return this.progressive?.stats() ?? null; }
  getAuditStats(): MapAuditStats { return this.auditStatsGetter(); }

  info(): MapSceneInfo {
    const s = this.cameraCtrl.snapshot();
    return {
      lens: this.snapshot?.lens ?? "sect_realms",
      provinceCount: this.staticData?.provinces.length ?? this.snapshot?.provinces.length ?? 0,
      placeCount: this.snapshot?.places.length ?? 0, travelerCount: this.snapshot?.travelers.length ?? 0,
      hoverProvinceId: this.hoverProvId, selectedProvinceId: this.selectedProvId,
      pxPerTile: s.pxPerTile, centerTileX: s.centerTileX, centerTileY: s.centerTileY,
      staticLoaded: this.staticData !== null, reducedMotion: this.reducedMotion,
      bordersVisible: this.bordersVisible, travelersVisible: this.travelersVisible, namesVisible: this.allNames,
    };
  }

  update(dtSeconds: number, _elapsedSeconds: number): void {
    // Sync viewport BEFORE `alive.update()` so resize never lags by 1 frame (`RC607-P3-05`).
    if (this.rendererRef !== null) {
      this.rendererRef.getSize(this.viewportVec);
      this.applyViewportSize(this.viewportVec.x, this.viewportVec.y, !this.userMovedCamera);
    }
    this.animTime = this.reducedMotion ? 0 : this.animTime + dtSeconds;
    if (this.pressedKeys.size > 0) {
      if (isMapInputBlocked()) this.clearPressedKeys();
      else {
        const mx = (this.pressedKeys.has("arrowright") ? 1 : 0) - (this.pressedKeys.has("arrowleft") ? 1 : 0);
        const my = (this.pressedKeys.has("arrowdown") ? 1 : 0) - (this.pressedKeys.has("arrowup") ? 1 : 0);
        if (mx !== 0 || my !== 0) {
          this.userMovedCamera = true;
          const len = Math.hypot(mx, my);
          const stepTiles = (KEY_PAN_SPEED_PX * dtSeconds) / Math.max(this.cameraCtrl.snapshot().pxPerTile, 0.25);
          this.cameraCtrl.panByTiles((mx / len) * stepTiles, (my / len) * stepTiles);
          this.markCameraDirty(); this.syncCameraToThree(); this.callbacks.onNavigationStarted?.();
        }
      }
    }
    if (this.cameraCtrl.stepGlide(dtSeconds)) { this.markCameraDirty(); this.syncCameraToThree(); }
    const steppedDesat = this.lensTransition.step(dtSeconds, this.paletteBytes);
    if (steppedDesat !== null) {
      if (this.paletteTex !== null) this.paletteTex.needsUpdate = true;
      this.syncUniform("uLandDesatAlpha", steppedDesat);
    }
    this.syncUniform("uTime", this.animTime);
    this.markers?.setTime(this.animTime); this.tradeRoutes?.setTime(this.animTime);
    this.cachedViewRect ??= computeViewTileRect(this.cameraCtrl);
    this.alive?.update(this.animTime, this.cameraCtrl.snapshot().pxPerTile, this.cachedViewRect);
  }

  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    renderer.getSize(this.viewportVec);
    this.applyViewportSize(this.viewportVec.x, this.viewportVec.y, !this.userMovedCamera);
    if (this.cameraDirty) {
      this.syncCameraToThree();
    } else if (this.progressive?.hasPendingWork() === true) {
      const s = this.cameraCtrl.snapshot();
      this.progressive.updateCamera({ centerTileX: s.viewTileX, centerTileY: s.viewTileY, pxPerTile: s.pxPerTile, viewportW: s.viewportWidth, viewportH: s.viewportHeight });
    }
    renderer.render(scene, camera);
  }

  dispose(): void {
    this.disposed = true; this.mountToken += 1;
    unregisterMapAuditHook(this.auditStatsGetter);
    const hadKeys = this.pressedKeys.size > 0; this.pressedKeys.clear();
    if (hadKeys) this.callbacks.onLoopDemandChanged?.();
    if (!this.restoringContext) {
      this.hoverProvId = 0; this.hasHover = false; this.lastLabelKey = ""; this.repulsedTravelerTiles = [];
      this.callbacks.onProvinceHover?.(null); this.callbacks.onLabelsUpdate?.([]);
    }
    this.progressive?.clear(); this.provinceOutline?.dispose();
    this.scope = null; this.sceneRef = null; this.cameraRef = null;
    this.terrainMat = null; this.borderMat = null; this.borderGeom = null;
    this.markers = null; this.symbols = null; this.alive = null; this.progressive = null; this.provinceOutline = null; this.tradeRoutes = null; this.paletteTex = null; this.borderAccentTex = null;
  }

  /** Performs a fresh hit-test at viewport coordinates only when `canvasRef` is directly under cursor (`RC607-P1-05`). */
  pickContextMenuAtClient(clientX: number, clientY: number): void {
    if (this.disposed || this.canvasRef === null || !isClientPointOnCanvas(this.canvasRef, clientX, clientY)) return;
    const rect = this.canvasRef.getBoundingClientRect();
    this.applyViewportSize(rect.width, rect.height, false);
    this.emitContextMenuAt(clientX - rect.left, clientY - rect.top, clientX, clientY);
  }

  private effectiveLocale(): string { return this.locale ?? readDocumentLocale(); }
  private markCameraDirty(): void { this.cameraDirty = true; this.labelsDirty = true; this.cachedViewRect = null; }
  private applyViewportSize(width: number, height: number, autoFit: boolean): void {
    if (syncCameraViewport(this.cameraCtrl, width, height, autoFit)) { this.markCameraDirty(); this.refreshSymbols(); this.rebuildLabelAnchorsAndEmit(); }
  }
  private rebuildLabelAnchorsAndEmit(): void {
    if (this.staticData === null) return;
    this.labelAnchors = buildMapLabelAnchors(this.staticData, this.snapshot, this.cameraCtrl.fitZoomPx(), this.effectiveLocale());
    this.lastLabelKey = ""; this.labelsDirty = true; this.emitLabelsIfChanged();
  }

  private async loadAssetsAsync(token: number): Promise<void> {
    const noiseTask = this.noiseApplied ? Promise.resolve() : this.attachTerrainNoise(token);
    if (!this.staticApplied) {
      try {
        const staticData = await loadMapStaticData();
        if (this.disposed || this.mountToken !== token || this.scope === null) return;
        this.staticData = staticData;
        if (!this.staticApplied) this.applyStaticData(staticData);
        this.refreshPaletteAndMarkers();
      } catch {
        // Fallback sea canvas remains visible without throwing unhandled rejections.
      }
    }
    await Promise.all([noiseTask, this.attachOverview(token), this.attachSeaRipple(token), this.attachSymbolAtlas(token), this.extraApplied ? Promise.resolve() : this.attachTerrainExtra(token)]);
  }

  private async attachTerrainNoise(token: number): Promise<void> {
    if (this.noiseApplied) return;
    const rgba = await loadTerrainNoiseRgbaAsync();
    if (this.disposed || this.mountToken !== token || this.scope === null || this.noiseApplied) return;
    this.noiseApplied = true;
    const uNoise = this.terrainMat?.uniforms["uNoiseTex"];
    if (uNoise !== undefined) uNoise.value = makeTerrainNoiseTex(this.scope, rgba, NOISE_TEX_SIZE);
    this.callbacks.onAssetReady?.();
  }

  private async attachOverview(token: number): Promise<void> {
    const img = await loadOverviewBitmap(this.rendererRef?.capabilities.maxTextureSize ?? 4096);
    if (this.disposed || this.mountToken !== token || this.scope === null || img === null) { releasePicture(img); return; }
    const tex = this.scope.createTexture(); configureArtTexture(tex, this.rendererRef); uploadPicture(tex, img, this.rendererRef, this.scope);
    const uTex = this.terrainMat?.uniforms["uFarTex"]; if (uTex !== undefined) uTex.value = tex;
    this.alive?.setBaseTexture(tex); this.callbacks.onAssetReady?.();
  }
  private async attachSeaRipple(token: number): Promise<void> {
    const img = await loadSeaRippleBitmap();
    if (this.disposed || this.mountToken !== token || this.scope === null || img === null) { releasePicture(img); return; }
    const tex = this.scope.createTexture(); configureSeaRippleTexture(tex, this.rendererRef);
    if (!uploadPicture(tex, img, this.rendererRef, this.scope)) return;
    const uSea = this.terrainMat?.uniforms["uSeaRippleTex"]; if (uSea !== undefined) uSea.value = tex;
    this.syncUniform("uHasSeaRippleTex", 1); this.callbacks.onAssetReady?.();
  }
  private async attachTerrainExtra(token: number): Promise<void> {
    const extra = await loadTerrainExtraData();
    if (this.disposed || this.mountToken !== token || this.scope === null || extra === null || this.extraApplied) return;
    this.terrainExtra = extra; this.applyTerrainExtra(extra);
    if (this.staticData !== null) this.refreshPaletteAndMarkers();
    this.callbacks.onAssetReady?.();
  }
  private applyTerrainExtra(extra: TerrainExtraData): void {
    if (this.scope === null || this.terrainMat === null || this.extraApplied) return;
    this.extraApplied = true;
    bindTerrainExtraTextures(this.scope, this.terrainMat, extra);
    if (this.staticData !== null) this.qiNormByProv = computeProvinceQiNorms(this.staticData.provinces, extra);
    this.alive?.bindTerrainData(extra);
  }
  private async attachSymbolAtlas(token: number): Promise<void> {
    const canvas = await loadSymbolAtlasCanvas();
    if (this.disposed || this.mountToken !== token || this.scope === null || canvas === null) return;
    this.symbols?.attachAtlasCanvas(this.scope, canvas, this.rendererRef);
    this.callbacks.onAssetReady?.();
  }

  private applyStaticData(data: MapStaticData): void {
    const scope = this.scope; const scene = this.sceneRef;
    if (scope === null || scene === null || this.staticApplied) return;
    this.staticApplied = true;
    const uId = this.terrainMat?.uniforms["uIdTex"]; const uCoast = this.terrainMat?.uniforms["uCoastTex"];
    if (uId !== undefined) uId.value = makeMapDataTex(scope, data.idRgba, MAP_GRID_WIDTH, MAP_GRID_HEIGHT, THREE.RGBAFormat, THREE.NearestFilter);
    if (uCoast !== undefined) uCoast.value = makeMapDataTex(scope, data.coastDist, MAP_GRID_WIDTH, MAP_GRID_HEIGHT, THREE.RedFormat, THREE.LinearFilter);
    this.syncUniform("uHasIdGrid", 1); this.syncUniform("uHasCoastTex", 1); this.provinceOutline?.setIdGrid(data.idGrid);
    if (this.borderGeom === null && this.borderMat !== null) {
      const { regionByProv, slotByProv, holderByProv } = buildBorderLookupMaps(data.provinces, this.snapshot?.provinces ?? []);
      this.borderRegions = regionByProv; this.borderKinds = classifyBorderKinds(data.borderLines, regionByProv, slotByProv, holderByProv);
      this.borderGeom = createBorderLinesGeometry(scope, data.borderLines, regionByProv, slotByProv, holderByProv);
      const mesh = new THREE.Mesh(this.borderGeom, this.borderMat);
      mesh.frustumCulled = false; mesh.renderOrder = MAP_RENDER_ORDER.borders; scene.add(mesh);
    }
  }
  private refreshSymbols(): void {
    this.symbols?.update({ places: this.snapshot?.places ?? [], fitPx: this.cameraCtrl.fitZoomPx(), allNames: this.allNames, playerTile: this.snapshot?.player_tile ?? null });
  }

  private refreshPaletteAndMarkers(): void {
    const provinces = this.snapshot?.provinces ?? [];
    const places = this.snapshot?.places ?? [];
    const lens = normalizeLensId(this.snapshot?.lens ?? "sect_realms");
    const params = getLensShaderParams(lens);
    const curDesatVal = this.terrainMat?.uniforms["uLandDesatAlpha"]?.value;
    const curDesat = typeof curDesatVal === "number" ? curDesatVal : 0;
    syncTerrainLensUniforms(this.terrainMat, params, this.colorblind);
    this.alive?.setWeaveIntensity(params.weaveIntensity);
    this.symbols?.setEmphasizeMonuments(lens === "great_projects");
    this.seatTiles = places.filter((p) => p.kind === "great_seat").map((p) => [p.tile[0] + 0.5, p.tile[1] + 0.5] as const);
    this.tradeRoutes?.sync(places, lens, this.colorblind);
    if (this.qiNormByProv === undefined && this.staticData !== null && this.terrainExtra !== null) {
      this.qiNormByProv = computeProvinceQiNorms(this.staticData.provinces, this.terrainExtra);
    }
    const effectiveProvs: readonly MapProvinceCell[] = this.snapshot !== null && provinces.length > 0
      ? provinces
      : (this.staticData?.provinces.map((p) => ({
          id: p.id, region_id: p.region, owner_sect_id: null, color_slot: defaultRegionSlot(p.region), metric_norm: 0.5, name: p.name,
        })) ?? provinces);
    this.lastEffectiveProvs = effectiveProvs;
    if (effectiveProvs.length > 0) {
      fillProvincePaletteBuffer(this.lensTransition.targetBytes, effectiveProvs, lens, this.colorblind, collectProjectProvinceIds(places), this.qiNormByProv);
    }
    const initDesat = this.lensTransition.commit(lens, this.paletteBytes, curDesat, params.landDesatAlpha, !this.reducedMotion && this.scope !== null);
    this.syncUniform("uLandDesatAlpha", initDesat);
    if (this.paletteTex !== null) this.paletteTex.needsUpdate = true;

    const majorHubProvs = new Set<number>(
      (this.tradeRoutes?.getRegionalHubs() ?? []).map((h) => h.provinceId).filter((id): id is number => id !== null),
    );
    this.syncUniform("uHasBorderAccent", fillBorderAccentBuffer(this.borderAccentBytes, effectiveProvs, lens, this.colorblind, majorHubProvs) ? 1 : 0);
    if (this.borderAccentTex !== null) this.borderAccentTex.needsUpdate = true;
    if (this.borderMat !== null) {
      syncBorderMaterialUniforms(this.borderMat, this.viewportVec, this.cameraCtrl.snapshot(), lens !== "sect_realms" && lens !== "geography");
    }
    if (this.staticData !== null) {
      this.labelAnchors = buildMapLabelAnchors(this.staticData, this.snapshot, this.cameraCtrl.fitZoomPx(), this.effectiveLocale());
      this.lastLabelKey = "";
      if (this.borderGeom !== null) {
        const { regionByProv, slotByProv, holderByProv } = buildBorderLookupMaps(this.staticData.provinces, effectiveProvs);
        this.borderRegions = regionByProv; this.borderKinds = classifyBorderKinds(this.staticData.borderLines, regionByProv, slotByProv, holderByProv);
        updateBorderKinds(this.borderGeom, this.staticData.borderLines, regionByProv, slotByProv, holderByProv);
      }
      this.emitLabelsIfChanged();
    }
    this.refreshSymbols();
    this.alive?.syncWorldState(places, this.snapshot?.player_tile ?? null, this.snapshot?.season ?? 0);
    this.markers?.updateTravelers(this.snapshot?.travelers ?? [], this.repulsedTravelerTiles);
    this.markers?.updateBeacons(this.snapshot?.player_tile ?? null, this.snapshot?.abode_tile ?? null);
  }

  private pickState() {
    return { cameraCtrl: this.cameraCtrl, staticData: this.staticData, snapshot: this.snapshot, allNames: this.allNames, travelersVisible: this.travelersVisible, repulsedTravelerTiles: this.repulsedTravelerTiles };
  }
  private emitContextMenuAt(screenX: number, screenY: number, clientX: number, clientY: number): void {
    if (this.disposed) return;
    emitMapContextPick(this.pickState(), screenX, screenY, clientX, clientY, (id) => this.setSelectedProvince(id), this.callbacks.onContextMenu);
  }
  private pickMedallion(pick: object): "player" | "abode" | null | undefined {
    const v: unknown = "medallionKind" in pick ? pick.medallionKind : undefined;
    return v === "player" || v === "abode" || v === null ? v : undefined;
  }
  private emitHoverAt(screenX: number, screenY: number): void {
    if (this.disposed) return;
    const pick = pickMapAtScreen(this.pickState(), screenX, screenY);
    if (pick.provinceId !== this.hoverProvId) {
      this.hoverProvId = pick.provinceId; this.provinceOutline?.setHoverProvince(pick.provinceId); this.callbacks.onRenderNeeded?.();
    }
    const medallionKind = this.pickMedallion(pick);
    this.hasHover = pick.provinceId !== 0 || pick.place !== null || pick.traveler !== null || medallionKind != null;
    const ev = { provinceId: pick.provinceId, name: resolveMapProvinceName(pick.provinceId, this.snapshot, this.staticData), screenX, screenY, place: pick.place, traveler: pick.traveler, ...(medallionKind !== undefined ? { medallionKind } : {}) };
    this.callbacks.onProvinceHover?.(this.hasHover ? ev : null);
  }
  private emitClickAt(screenX: number, screenY: number): void {
    if (this.disposed) return;
    const pick = pickMapAtScreen(this.pickState(), screenX, screenY);
    if (pick.provinceId > 0) this.setSelectedProvince(pick.provinceId);
    const medallionKind = this.pickMedallion(pick);
    const ev = { provinceId: pick.provinceId, name: resolveMapProvinceName(pick.provinceId, this.snapshot, this.staticData), screenX, screenY, tileX: pick.tileX, tileY: pick.tileY, place: pick.place, traveler: pick.traveler, ...(medallionKind !== undefined ? { medallionKind } : {}) };
    this.callbacks.onProvinceClick?.(ev);
  }

  private syncUniform(name: string, value: number): void { const u = this.terrainMat?.uniforms[name]; if (u !== undefined) u.value = value; }

  private syncCameraToThree(): void {
    this.cameraDirty = false;
    this.cameraSyncCount += 1;
    const snap = this.cameraCtrl.snapshot();
    this.cachedViewRect = computeViewTileRect(this.cameraCtrl);
    if (this.cameraRef !== null) {
      this.cameraRef.position.set(snap.cameraX, snap.cameraY, snap.cameraZ);
      this.cameraRef.lookAt(snap.cameraX, snap.cameraY, 0);
      this.cameraRef.aspect = snap.viewportWidth / Math.max(snap.viewportHeight, 1);
      this.cameraRef.updateProjectionMatrix();
    }
    this.syncUniform("uPxPerTile", snap.pxPerTile);
    this.markers?.setZoomOpacity(snap.pxPerTile); this.tradeRoutes?.setZoomOpacity(snap.pxPerTile);
    this.tradeRoutes?.setViewport(snap.viewportWidth, snap.viewportHeight); this.provinceOutline?.setViewport(snap.viewportWidth, snap.viewportHeight);
    this.symbols?.setPxPerTile(snap.pxPerTile);
    this.progressive?.updateCamera({ centerTileX: snap.viewTileX, centerTileY: snap.viewTileY, pxPerTile: snap.pxPerTile, viewportW: snap.viewportWidth, viewportH: snap.viewportHeight });
    const activeLens = normalizeLensId(this.snapshot?.lens ?? "sect_realms");
    if (this.borderMat !== null) syncBorderMaterialUniforms(this.borderMat, this.viewportVec, snap, activeLens !== "sect_realms" && activeLens !== "geography");
    if (this.labelsDirty) this.emitLabelsIfChanged();
  }

  private emitLabelsIfChanged(): void {
    this.labelsDirty = false;
    const res = computeSceneLabelsWithObstacles({
      anchors: this.labelAnchors, cameraCtrl: this.cameraCtrl, seatTiles: this.seatTiles,
      snapshot: this.snapshot, tradeHubs: this.tradeRoutes?.getRegionalHubs() ?? [],
      allNames: this.allNames, locale: this.effectiveLocale(), prevKey: this.lastLabelKey, travelersVisible: this.travelersVisible,
    });
    if (res === null) return;
    this.lastLabelKey = res.key; this.repulsedTravelerTiles = res.repulsedTravelerTiles;
    this.markers?.updateTravelers(this.snapshot?.travelers ?? [], this.repulsedTravelerTiles);
    this.callbacks.onLabelsUpdate?.(res.labels);
  }
}
