/**
 * Pure Three.js `ManagedScene` rendering the 8,066-node Dao Do constellation map
 * AND any of the 301 Dao Ways on the single persistent `WebGLHost`.
 * Zero React, zero DOM creation, zero `#` hex literals, zero bare `new THREE.*` GPU allocs.
 */

import * as THREE from "three";
import { playDaoAllocateCue, playDaoRespecCue, type DaoMarkKind } from "../../audio/dao_do_cues.js";
import { ResourceScope } from "../resource_scope.js";
import type { ManagedScene, WebGLHost } from "../webgl_host.js";
import { DaoCameraController } from "./dao_camera.js";
import { bindDaoCanvasEvents, type DaoCanvasBindOptions } from "./dao_events.js";
import { MAX_PROJECTED_LABELS, projectVisibleLabels } from "./dao_labels.js";
import { createEdgeMesh, type EdgeMeshHandle } from "./edge_mesh.js";
import { SpatialGridPicker, computeFrontierMask } from "./grid_picker.js";
import { createHaloMesh, type HaloMeshHandle } from "./halo_mesh.js";
import {
  HaloTextureCache, MedallionAtlasLoader,
  resolveNodeHaloUrl, resolveWayNodeHaloUrl,
  type DaoHaloCatalog, type DaoIconsCatalog,
} from "./medallion_atlas.js";
import { createNodeMesh, type NodeMeshHandle } from "./node_mesh.js";
import { createSkyLayer, type SkyLayerHandle } from "./sky_shader.js";
import {
  DEFAULT_OPEN_SCALE, NODE_KIND_KEYSTONE, NODE_KIND_NOTABLE, NODE_KIND_START,
  type DaoSceneCallbacks, type DaoSceneStats,
  type GraphScenePayload, type GraphStateOverlay, type ProjectedNodeLabel,
} from "./types.js";
import { createVortexMesh, type VortexMeshHandle } from "./vortex_mesh.js";

export { MAX_PROJECTED_LABELS, type DaoCanvasBindOptions };

/** Redraw interval while search matches pulse; the scene is otherwise drawn strictly on demand. */
const MATCH_PULSE_INTERVAL_MS = 100;
const AWAKENING_PULSE_MS = 700;

const DEFAULT_OVERLAY: GraphStateOverlay = {
  openIds: new Set(), startId: null, plannedIds: new Set(), routeIds: [],
  matchIds: null, filterActive: false, hoverRawId: null, selectedRawId: null,
  chaosGateOpen: false, activeMasteryClusters: new Set(), unlockedMasteryClusters: new Set(),
  hoveredClusterId: null, reducedMotion: false, colorblind: false, masteryMode: false,
};

/** True when `next` is `prev` with some marks given back, i.e. the result of a respec. */
export function isRespecShrink(prev: GraphStateOverlay, next: GraphStateOverlay): boolean {
  if (prev.openIds.size === 0 || next.openIds.size >= prev.openIds.size || next.startId !== prev.startId) return false;
  for (const id of next.openIds) if (!prev.openIds.has(id)) return false;
  return true;
}

export class DaoDoScene implements ManagedScene {
  private readonly cameraCtrl = new DaoCameraController();
  private readonly picker = new SpatialGridPicker();
  private readonly callbacks: DaoSceneCallbacks;

  private host: WebGLHost | null = null;
  private outerScope: ResourceScope | null = null;
  private graphScope: ResourceScope | null = null;
  private graphGroup: THREE.Group | null = null;
  private fallbackTex: THREE.DataTexture | null = null;
  /** Owns sheets & halos separately from the mount scope so a context restore can rebuild just them. */
  private assetScope: ResourceScope | null = null;
  private atlasLoader: MedallionAtlasLoader | null = null;
  private haloCache: HaloTextureCache | null = null;

  private iconsCatalog: DaoIconsCatalog | null = null;
  private haloCatalog: DaoHaloCatalog | null = null;
  private onAtlasReadyCb: (() => void) | null = null;
  private onSheetProgressCb: ((loaded: number, total: number) => void) | null = null;
  private atlasReadyNotified = false;
  private pulseRafId: number | null = null;
  private pulseState: { wx: number; wy: number; t0: number | null; baseD: number } | null = null;

  private sky: SkyLayerHandle | null = null;
  private halos: HaloMeshHandle | null = null;
  private edges: EdgeMeshHandle | null = null;
  private vortex: VortexMeshHandle | null = null;
  private nodes: NodeMeshHandle | null = null;

  private payload: GraphScenePayload | null = null;
  private overlay: GraphStateOverlay = DEFAULT_OVERLAY;
  private overlayPayload: GraphScenePayload | null = null;
  private matchPulseTimer: ReturnType<typeof setTimeout> | null = null;
  private animTimeSec = 0; private canvasVisible = true;
  private cameraUniformsDirty = true; private cameraUniformSyncCount = 0;
  private labelsDirty = true; private cachedLabels: ProjectedNodeLabel[] | null = null;
  private lastStateUploadMs = 0; private renderCount = 0; private lastLabelCount = 0; private viewEmitQueued = false;
  private viewportWidth = 1280; private viewportHeight = 720; private readonly viewportSize = new THREE.Vector2();

  constructor(callbacks: DaoSceneCallbacks = {}) { this.callbacks = callbacks; }
  attachHost(host: WebGLHost): void { this.host = host; }

  /** Updates whether the WebGL stage is currently visible (pauses RAF loop on Side-Trees tab). */
  setCanvasVisible(visible: boolean): void {
    if (this.canvasVisible === visible) return;
    this.canvasVisible = visible;
    this.syncAnimationLoop();
  }

  /** True when live halo/vortex/sky animations should drive the continuous RAF loop. */
  needsAnimationLoop(): boolean {
    if (!this.canvasVisible || this.overlay.reducedMotion || this.payload === null || this.outerScope === null) return false;
    if (this.payload.mode === "main" || this.cameraCtrl.isAnimating()) return true;
    return this.overlay.openIds.size > 0 || (this.overlay.matchIds?.size ?? 0) > 0;
  }

  /** Consulted by centralized `WebGLHost` idle throttling to keep glides & pulses at 60fps. */
  isInteractive(): boolean { return this.cameraCtrl.isAnimating() || this.pulseState !== null; }
  /** Number of dirty-gated camera uniform sync passes (diagnostics / unit tests). */
  getCameraUniformSyncCount(): number { return this.cameraUniformSyncCount; }

  shouldResumeLoopOnRestore(): boolean { return this.needsAnimationLoop(); }

  /** Starts or stops the host RAF loop cleanly; `WebGLHost` centrally pauses while `document.hidden`. */
  syncAnimationLoop(): void {
    if (this.needsAnimationLoop()) this.host?.startLoop();
    else this.host?.stopLoop();
  }

  /** Supplies parsed `icons.json` and `dao_do_halos.json` catalogs for real painted rendering. */
  setAssetCatalogs(icons: DaoIconsCatalog, halos: DaoHaloCatalog, onAtlasReady?: () => void, onSheetProgress?: (loaded: number, total: number) => void): void {
    this.iconsCatalog = icons; this.haloCatalog = halos;
    this.onAtlasReadyCb = onAtlasReady ?? null; this.onSheetProgressCb = onSheetProgress ?? null; this.atlasReadyNotified = false;
    this.kickstartAssetLoads();
    if (this.graphGroup !== null && this.payload !== null) { this.rebuildGraphMeshes(this.payload, false); this.requestRender(); }
  }

  /** Marks a successful allocation: the tier cue plus one brief hand-painted awakening pulse burst. */
  triggerAwakening(rawNodeId: number, allocatedIds?: readonly number[]): void {
    const p = this.payload;
    if (p !== null) {
      const ids =
        allocatedIds !== undefined && allocatedIds.length > 0 ? allocatedIds
          : this.overlay.routeIds.length > 0 ? Array.from(new Set([...this.overlay.routeIds, rawNodeId])) : [rawNodeId];
      playDaoAllocateCue(ids.map((id) => this.markKind(p, id)));
    }
    const url = this.haloCatalog?.awakeningPulseUrl ?? null;
    const dense = p?.denseByRaw.get(rawNodeId);
    if (p === null || url === null || this.haloCache === null || this.overlay.reducedMotion || dense === undefined) return;
    this.pulseState = {
      wx: p.posX[dense] ?? 0, wy: p.posY[dense] ?? 0,
      t0: null, baseD: (p.kindCodes[dense] ?? 0) === NODE_KIND_START ? 1.79 : 1.02,
    };
    this.haloCache.pin("pulse", [url]);
    this.haloCache.request(url, this.host?.renderer ?? null, this.stepAwakeningPulse, () => {
      if (this.haloCache?.get(url) === null) this.stopAwakeningPulse();
    });
  }

  private markKind(p: GraphScenePayload, rawId: number): DaoMarkKind {
    const kc = p.kindCodes[p.denseByRaw.get(rawId) ?? -1];
    if (kc === NODE_KIND_KEYSTONE || kc === NODE_KIND_START) return "keystone";
    return kc === NODE_KIND_NOTABLE ? "notable" : "mark";
  }

  mount(scope: ResourceScope, scene: THREE.Scene, _camera: THREE.PerspectiveCamera): void {
    this.disposeGraphScope();
    this.outerScope = scope;
    this.atlasReadyNotified = false;
    const rect = this.host?.canvas.getBoundingClientRect();
    if (rect !== undefined) {
      this.viewportWidth = Math.max(Math.floor(rect.width), 320);
      this.viewportHeight = Math.max(Math.floor(rect.height), 240);
      this.cameraCtrl.setViewport(this.viewportWidth, this.viewportHeight);
    }
    const fb = scope.createDataTexture(new Uint8Array([0, 0, 0, 0]), 1, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
    fb.minFilter = THREE.NearestFilter; fb.magFilter = THREE.NearestFilter; fb.needsUpdate = true;
    this.fallbackTex = fb;
    this.openAssetScope();
    const canvas = this.host?.canvas;
    if (canvas !== undefined) {
      canvas.addEventListener("webglcontextrestored", this.onContextRestored);
      scope.onDispose(() => { canvas.removeEventListener("webglcontextrestored", this.onContextRestored); });
    }
    this.cameraUniformsDirty = true;
    this.labelsDirty = true;
    this.cachedLabels = null;
    this.sky = createSkyLayer(scope);
    scene.add(this.sky.mesh);
    this.graphGroup = new THREE.Group();
    scene.add(this.graphGroup);
    if (this.payload !== null) this.rebuildGraphMeshes(this.payload, false);
    this.kickstartAssetLoads();
    this.syncCameraUniforms();
    this.syncMatchPulse();
    this.syncAnimationLoop();
    this.scheduleViewEmit();
  }

  /** Attaches capture-phase pointer & wheel listeners so `MapScene` never receives Dao Do events. */
  bindCanvasEvents(canvas: HTMLCanvasElement, scope: ResourceScope, optsOrFn?: (() => boolean) | DaoCanvasBindOptions): void {
    const opts: DaoCanvasBindOptions = typeof optsOrFn === "function" ? { isInteractive: optsOrFn } : (optsOrFn ?? {});
    bindDaoCanvasEvents(canvas, scope, {
      cameraCtrl: this.cameraCtrl, picker: this.picker, callbacks: this.callbacks,
      onViewport: (w, h) => this.updateViewport(w, h), onCameraMoved: () => this.notifyCameraChanged(),
      onFitView: () => this.fitView(), onZoomStep: (f) => this.zoomStep(f), onPanScreen: (dx, dy) => this.panByScreen(dx, dy),
      ...(opts.isInteractive !== undefined ? { isInteractive: opts.isInteractive } : {}),
      ...(opts.onCenterOpen !== undefined ? { onCenterOpen: opts.onCenterOpen } : {}),
      ...(opts.onActivateSelected !== undefined ? { onActivateSelected: opts.onActivateSelected } : {}),
      ...(opts.onStepSelection !== undefined ? { onStepSelection: opts.onStepSelection } : {}),
    });
  }

  /** Swaps the active graph payload (Dao Do 8,066 or any of the 301 Ways) with zero GPU leak. */
  setGraphPayload(payload: GraphScenePayload, autoFrame = true, initialStartId?: number | null): void {
    if (initialStartId !== undefined && initialStartId !== null) this.overlay = { ...this.overlay, startId: initialStartId };
    this.payload = payload;
    this.cameraUniformsDirty = true; this.labelsDirty = true; this.cachedLabels = null;
    this.picker.rebuild(payload);
    if (this.graphGroup !== null) {
      this.rebuildGraphMeshes(payload, autoFrame);
      this.kickstartAssetLoads();
      this.syncAnimationLoop();
      this.requestRender();
      this.scheduleViewEmit();
    } else if (autoFrame) {
      this.applyOpeningCamera(payload);
    }
  }

  setStateOverlay(overlay: GraphStateOverlay): void {
    // Same graph, fewer marks: a respec went through (loads and tab switches bring a new payload).
    if (this.payload !== null && this.overlayPayload === this.payload && isRespecShrink(this.overlay, overlay)) {
      playDaoRespecCue();
    }
    this.overlayPayload = this.payload;
    this.overlay = overlay;
    this.cameraUniformsDirty = true; this.labelsDirty = true; this.cachedLabels = null;
    this.picker.setPickableClusters(overlay.masteryMode ? null : new Set([...overlay.unlockedMasteryClusters, ...overlay.activeMasteryClusters]));
    this.cameraCtrl.setReducedMotion(overlay.reducedMotion);
    if (overlay.reducedMotion) {
      this.animTimeSec = 0;
      this.stopAwakeningPulse();
    }
    this.syncMatchPulse();
    this.uploadAllStates();
    this.syncVortexAnchor();
    this.syncPaintedHalos();
    const startIdx = this.payload !== null ? this.resolveStartDenseIndex(this.payload) : 0;
    this.vortex?.updateAnimation(this.animTimeSec, overlay.reducedMotion, startIdx);
    this.halos?.updateAnimation(this.animTimeSec, overlay.reducedMotion);
    this.syncCameraUniforms();
    this.syncAnimationLoop();
    this.requestRender();
    this.scheduleViewEmit();
  }

  fitView(animate = true): void {
    if (this.payload === null) return;
    if (animate) this.cameraCtrl.glideFitBounds(this.payload.bounds); else this.cameraCtrl.fitBounds(this.payload.bounds);
    this.notifyCameraChanged();
  }

  focusMyMarks(openIds?: ReadonlySet<number>, openScale = DEFAULT_OPEN_SCALE, animate = true): void {
    const p = this.payload;
    if (p === null) return;
    const xs: number[] = [], ys: number[] = [];
    if (openIds !== undefined) {
      for (const rawId of openIds) { const d = p.denseByRaw.get(rawId); if (d !== undefined) { xs.push(p.posX[d] ?? 0); ys.push(p.posY[d] ?? 0); } }
    }
    if (xs.length === 0) { const sd = this.resolveStartDenseIndex(p); xs.push(p.posX[sd] ?? 0); ys.push(p.posY[sd] ?? 0); }
    if (animate) this.cameraCtrl.glideFocusPoints(xs, ys, openScale); else this.cameraCtrl.focusPoints(xs, ys, openScale);
    this.notifyCameraChanged();
  }

  zoomStep(factor: number, animate = true): void {
    if (animate) this.cameraCtrl.glideZoomCenter(factor); else this.cameraCtrl.zoomCenter(factor);
    this.notifyCameraChanged();
  }
  panByScreen(dxPx: number, dyPx: number): void { this.cameraCtrl.panByScreenDelta(dxPx, dyPx); this.notifyCameraChanged(); }
  focusWorld(wx: number, wy: number, scale?: number, animate = true): void {
    if (animate) this.cameraCtrl.startGlideTo(wx, wy, scale); else this.cameraCtrl.focusWorld(wx, wy, scale);
    this.notifyCameraChanged();
  }
  focusNode(rawId: number, scale?: number, animate = true): boolean {
    const d = this.payload?.denseByRaw.get(rawId);
    if (this.payload === null || d === undefined) return false;
    this.focusWorld(this.payload.posX[d] ?? 0, this.payload.posY[d] ?? 0, scale, animate);
    return true;
  }

  getNodeScreenPoint(rawId: number): readonly [number, number] | null {
    const d = this.payload?.denseByRaw.get(rawId);
    return this.payload !== null && d !== undefined ? this.cameraCtrl.worldToScreen(this.payload.posX[d] ?? 0, this.payload.posY[d] ?? 0) : null;
  }

  getProjectedLabels(): ProjectedNodeLabel[] {
    if (!this.labelsDirty && this.cachedLabels !== null) return this.cachedLabels;
    const sliced = projectVisibleLabels(this.payload, this.overlay, this.cameraCtrl);
    this.lastLabelCount = sliced.length;
    this.cachedLabels = sliced;
    this.labelsDirty = false;
    return sliced;
  }

  getStats(): DaoSceneStats {
    const fb = { geometries: 0, textures: 0, calls: 0, triangles: 0, points: 0, lines: 0, contextLostCount: 0, contextRestoredCount: 0, mountCycleCount: 0, mounted: false };
    return {
      mode: this.payload?.mode ?? "main", graphId: this.payload?.id ?? "none",
      nodeCount: this.payload?.nodeCount ?? 0, edgeCount: this.payload?.edgeCount ?? 0,
      clusterCount: this.payload?.clusters.length ?? 0,
      nonKeystoneClusterCount: this.payload?.nonKeystoneClusterCount ?? 0,
      keystoneClusterCount: this.payload?.keystoneClusterCount ?? 0,
      lastStateUploadMs: Number(this.lastStateUploadMs.toFixed(3)),
      renderCount: this.renderCount, labelCount: this.lastLabelCount,
      atlasReady: (this.atlasLoader?.isReady() ?? false) && (this.haloCache?.pendingCount() ?? 0) === 0,
      sheetsLoaded: this.atlasLoader?.getLoadedCount() ?? 0,
      halosLoaded: this.haloCache?.loadedCount() ?? 0, haloUrlsLoaded: this.haloCache?.loadedUrls() ?? [],
      camera: this.cameraCtrl.snapshot(), render: this.host?.stats() ?? fb,
    };
  }

  update(dtSeconds: number, _elapsedSeconds: number): void {
    const rm = this.overlay.reducedMotion;
    if (rm) this.animTimeSec = 0;
    else if (Number.isFinite(dtSeconds) && dtSeconds > 0) this.animTimeSec += dtSeconds;
    if (this.cameraCtrl.stepAnimation(dtSeconds)) {
      this.cameraUniformsDirty = true; this.labelsDirty = true; this.cachedLabels = null;
      this.syncCameraUniforms();
      this.syncPaintedHalos();
      this.scheduleViewEmit();
      if (!this.cameraCtrl.isAnimating()) this.syncAnimationLoop();
    }
    const startIdx = this.payload !== null ? this.resolveStartDenseIndex(this.payload) : 0;
    this.vortex?.updateAnimation(this.animTimeSec, rm, startIdx);
    this.halos?.updateAnimation(this.animTimeSec, rm);
  }

  frame(renderer: THREE.WebGLRenderer, scene: THREE.Scene, camera: THREE.PerspectiveCamera): void {
    renderer.getSize(this.viewportSize);
    if (this.viewportSize.x > 0 && this.viewportSize.y > 0) this.updateViewport(this.viewportSize.x, this.viewportSize.y);
    if (this.cameraUniformsDirty) this.syncCameraUniforms();
    const timeSec = this.overlay.reducedMotion ? 0 : this.animTimeSec;
    for (const mat of [this.sky?.material, this.nodes?.material]) {
      const uTime = mat?.uniforms["uTime"];
      if (uTime !== undefined) uTime.value = timeSec;
    }
    renderer.render(scene, camera);
    this.renderCount += 1;
  }

  dispose(): void {
    this.host?.stopLoop();
    this.stopAwakeningPulse();
    if (this.matchPulseTimer !== null) { clearTimeout(this.matchPulseTimer); this.matchPulseTimer = null; }
    this.disposeGraphScope();
    this.assetScope?.dispose(); this.assetScope = null;
    this.sky = null; this.graphGroup = null; this.fallbackTex = null;
    this.atlasLoader = null; this.haloCache = null; this.outerScope = null;
  }

  private openAssetScope(): void {
    this.assetScope?.dispose();
    const assets = new ResourceScope();
    this.assetScope = assets;
    this.atlasLoader = new MedallionAtlasLoader(assets);
    this.haloCache = new HaloTextureCache(assets);
  }

  /** Sheets and halos live only on the GPU, so a context reset means fetching and uploading them again. */
  private readonly onContextRestored = (): void => {
    if (this.outerScope === null) return;
    this.stopAwakeningPulse();
    for (let s = 0; s < 4; s += 1) this.nodes?.bindSheetTexture(s, null);
    this.openAssetScope();
    this.atlasReadyNotified = false;
    this.kickstartAssetLoads();
    this.requestRender();
  };

  /** Keeps redrawing while highlighted search matches pulse. */
  private syncMatchPulse(): void {
    const wanted = (this.overlay.matchIds?.size ?? 0) > 0 && !this.overlay.reducedMotion;
    if (!wanted) {
      if (this.matchPulseTimer !== null) { clearTimeout(this.matchPulseTimer); this.matchPulseTimer = null; }
      return;
    }
    if (this.matchPulseTimer !== null || this.outerScope === null) return;
    this.matchPulseTimer = setTimeout(() => {
      this.matchPulseTimer = null;
      if (this.outerScope === null) return;
      if (typeof document === "undefined" || !document.hidden) this.requestRender();
      this.syncMatchPulse();
    }, MATCH_PULSE_INTERVAL_MS);
  }

  private stopAwakeningPulse(): void {
    if (this.pulseRafId !== null) { cancelAnimationFrame(this.pulseRafId); this.pulseRafId = null; }
    this.pulseState = null;
    this.vortex?.hidePulse();
    this.haloCache?.pin("pulse", []);
  }

  private notifyCameraChanged(): void {
    this.cameraUniformsDirty = true; this.labelsDirty = true; this.cachedLabels = null;
    this.syncCameraUniforms(); this.syncPaintedHalos(); this.syncAnimationLoop(); this.requestRender(); this.scheduleViewEmit();
  }

  private maybeNotifyAtlasReady(): void {
    if (this.outerScope === null || this.payload === null || this.atlasReadyNotified) return;
    if ((this.atlasLoader?.isReady() ?? false) && (this.haloCache?.pendingCount() ?? 0) === 0) {
      this.atlasReadyNotified = true; this.onAtlasReadyCb?.();
    }
  }

  private kickstartAssetLoads(): void {
    if (this.atlasLoader === null || this.iconsCatalog === null || this.outerScope === null) return;
    void this.atlasLoader.loadSheets(
      this.iconsCatalog, this.host?.renderer ?? null,
      (idx, tex) => { this.nodes?.bindSheetTexture(idx, tex); this.requestRender(); },
      (loaded, total) => { this.onSheetProgressCb?.(loaded, total); },
    ).then(() => { this.maybeNotifyAtlasReady(); });
    const pulseUrl = this.haloCatalog?.awakeningPulseUrl ?? null;
    if (pulseUrl !== null && !this.overlay.reducedMotion && this.haloCache !== null) {
      this.haloCache.request(pulseUrl, this.host?.renderer ?? null, () => {}, this.onHaloSettled);
    }
    this.syncVortexAnchor(); this.syncPaintedHalos(); this.maybeNotifyAtlasReady();
  }

  private readonly stepAwakeningPulse = (): void => {
    if (this.pulseRafId !== null) { cancelAnimationFrame(this.pulseRafId); this.pulseRafId = null; }
    const ps = this.pulseState;
    const url = this.haloCatalog?.awakeningPulseUrl ?? null;
    if (ps === null || url === null || this.vortex === null || this.haloCache === null) return;
    const tex = this.haloCache.get(url);
    if (tex === null) return;
    if (ps.t0 === null) ps.t0 = performance.now();
    const p = Math.min(1, (performance.now() - ps.t0) / AWAKENING_PULSE_MS);
    if (p >= 1) { this.stopAwakeningPulse(); this.requestRender(); return; }
    const ease = 1 - Math.pow(1 - p, 2.4);
    this.vortex.showPulse(ps.wx, ps.wy, ps.baseD * (0.65 + ease * 2.15), 0.92 * Math.pow(1 - p, 1.5), ease * 0.35, tex);
    this.requestRender();
    this.pulseRafId = requestAnimationFrame(this.stepAwakeningPulse);
  };

  private resolveStartDenseIndex(p: GraphScenePayload): number {
    if (this.overlay.startId !== null) {
      const hit = p.denseByRaw.get(this.overlay.startId);
      if (hit !== undefined) return hit;
    }
    return p.startDenseIndex;
  }

  private applyOpeningCamera(p: GraphScenePayload): void {
    this.cameraCtrl.setBounds(p.bounds);
    if (p.mode === "main") {
      const sd = this.resolveStartDenseIndex(p);
      this.cameraCtrl.focusWorld(p.posX[sd] ?? 0, p.posY[sd] ?? 0, DEFAULT_OPEN_SCALE);
    } else {
      this.cameraCtrl.fitBounds(p.bounds);
    }
  }

  private requestRender(): void { this.host?.renderOnce(0); }

  private updateViewport(w: number, h: number): void {
    const cw = Math.max(Math.floor(w), 320);
    const ch = Math.max(Math.floor(h), 240);
    if (cw !== this.viewportWidth || ch !== this.viewportHeight) {
      this.viewportWidth = cw; this.viewportHeight = ch;
      this.cameraCtrl.setViewport(cw, ch);
      this.cameraUniformsDirty = true; this.labelsDirty = true; this.cachedLabels = null;
    }
  }

  private disposeGraphScope(): void {
    this.stopAwakeningPulse();
    if (this.graphGroup !== null) this.graphGroup.clear();
    if (this.graphScope !== null) { this.graphScope.dispose(); this.graphScope = null; }
    this.host?.renderer.renderLists.dispose();
    this.halos = null; this.edges = null; this.vortex = null; this.nodes = null;
  }

  private rebuildGraphMeshes(payload: GraphScenePayload, autoFrame: boolean): void {
    const group = this.graphGroup;
    const fb = this.fallbackTex;
    if (group === null || fb === null) return;
    this.disposeGraphScope();
    const gScope = new ResourceScope();
    this.graphScope = gScope;
    if (autoFrame) this.applyOpeningCamera(payload);
    else this.cameraCtrl.setBounds(payload.bounds);

    this.halos = createHaloMesh(gScope, payload, fb);
    if (this.halos.mesh !== null) group.add(this.halos.mesh);
    group.add(this.halos.paintedGroup);
    this.nodes = createNodeMesh(gScope, payload, this.iconsCatalog, fb, this.host?.renderer?.capabilities?.maxTextureSize);
    for (let s = 0; s < 4; s += 1) {
      const tex = this.atlasLoader?.getTexture(s) ?? null;
      if (tex !== null) this.nodes.bindSheetTexture(s, tex);
    }
    this.edges = createEdgeMesh(gScope, payload, this.nodes.stateTex, this.nodes.texWidth, this.nodes.texHeight);
    this.vortex = createVortexMesh(gScope, fb);
    group.add(this.edges.glowMesh);
    group.add(this.edges.mesh); group.add(this.vortex.mesh); group.add(this.vortex.pulseMesh); group.add(this.nodes.mesh);

    this.uploadAllStates();
    this.syncVortexAnchor();
    this.syncCameraUniforms();
    this.syncPaintedHalos();
    const startIdx = this.resolveStartDenseIndex(payload);
    this.vortex.updateAnimation(this.animTimeSec, this.overlay.reducedMotion, startIdx);
    this.halos.updateAnimation(this.animTimeSec, this.overlay.reducedMotion);
  }

  private readonly onPaintedHaloReady = (): void => { this.syncPaintedHalos(); this.requestRender(); };
  private readonly onHaloSettled = (): void => { this.maybeNotifyAtlasReady(); };
  private readonly onVortexHaloReady = (loadedUrl: string, loadedTex: THREE.Texture): void => {
    this.vortex?.setHaloTexture(loadedUrl, loadedTex);
    this.requestRender();
  };

  private syncVortexAnchor(): void {
    if (this.vortex === null || this.payload === null) return;
    if (this.payload.mode !== "main") {
      const wp = this.payload.wayMeta !== undefined ? resolveWayNodeHaloUrl(this.haloCatalog, this.payload.wayMeta, NODE_KIND_START) : null;
      this.vortex.setAnchor(0, 0, wp, null, false);
      this.haloCache?.pin("vortex", []);
      return;
    }
    const sd = this.resolveStartDenseIndex(this.payload);
    const url = resolveNodeHaloUrl(this.haloCatalog, this.payload.rawIds[sd] ?? 69, NODE_KIND_START, this.payload.areas[sd] ?? "exact", this.payload.primaryStats?.[sd] || null);
    this.haloCache?.pin("vortex", url !== null ? [url] : []);
    const tex = url !== null ? (this.haloCache?.get(url) ?? null) : null;
    this.vortex.setAnchor(this.payload.posX[sd] ?? 0, this.payload.posY[sd] ?? 0, url, tex, true);
    if (url !== null && tex === null && this.haloCache !== null) {
      this.haloCache.request(url, this.host?.renderer ?? null, this.onVortexHaloReady, this.onHaloSettled);
    }
  }

  private syncPaintedHalos(): void {
    if (this.halos === null || this.payload === null) return;
    this.halos.syncPaintedHalos(
      this.payload, this.overlay, this.cameraCtrl.getViewportWorldRect(),
      this.haloCatalog, this.haloCache, this.host?.renderer ?? null,
      this.onPaintedHaloReady, this.onHaloSettled,
    );
  }

  private uploadAllStates(): void {
    const p = this.payload;
    if (p === null) return;
    const frontierMask = computeFrontierMask(p, this.overlay.openIds, this.overlay.plannedIds, this.overlay.chaosGateOpen);
    const routeDense = new Set<number>();
    for (const rawId of this.overlay.routeIds) {
      const d = p.denseByRaw.get(rawId);
      if (d !== undefined) routeDense.add(d);
    }
    if (this.nodes !== null) this.lastStateUploadMs = this.nodes.uploadState(p, this.overlay, frontierMask, routeDense);
    this.edges?.uploadRouteEdges(p, this.overlay.routeIds, this.overlay.openIds);
    this.halos?.uploadClusters(p, this.overlay);
  }

  private syncCameraUniforms(): void {
    this.cameraUniformsDirty = false;
    this.cameraUniformSyncCount += 1;
    const cam = this.cameraCtrl.snapshot();
    const isWay = this.payload?.mode === "way" ? 1 : 0;
    const cb = this.overlay.colorblind ? 1 : 0, rm = this.overlay.reducedMotion ? 1 : 0;
    const gate = this.overlay.chaosGateOpen ? 1 : 0, mm = this.overlay.masteryMode ? 1 : 0;
    const setU = (mat: THREE.ShaderMaterial, k: string, v: number): void => { if (mat.uniforms[k] !== undefined) mat.uniforms[k].value = v; };
    const apply = (mat: THREE.ShaderMaterial): void => {
      if (mat.uniforms["uCenter"] !== undefined) (mat.uniforms["uCenter"].value as THREE.Vector2).set(cam.centerX, cam.centerY);
      setU(mat, "uScale", cam.scale);
      if (mat.uniforms["uViewSize"] !== undefined) (mat.uniforms["uViewSize"].value as THREE.Vector2).set(cam.viewportWidth, cam.viewportHeight);
    };
    if (this.sky !== null) {
      apply(this.sky.material);
      setU(this.sky.material, "uReducedMotion", rm); setU(this.sky.material, "uColorblind", cb);
      setU(this.sky.material, "uGateOpen", gate); setU(this.sky.material, "uIsWayMode", isWay);
    }
    this.halos?.syncCamera(cam.centerX, cam.centerY, cam.scale, cam.viewportWidth, cam.viewportHeight, this.overlay.masteryMode);
    if (this.edges !== null) {
      apply(this.edges.material); apply(this.edges.glowMaterial);
      setU(this.edges.material, "uGateOpen", gate); setU(this.edges.material, "uMasteryMode", mm); setU(this.edges.glowMaterial, "uMasteryMode", mm);
    }
    if (this.vortex !== null) { apply(this.vortex.material); apply(this.vortex.pulseMaterial); }
    if (this.nodes !== null) {
      apply(this.nodes.material); setU(this.nodes.material, "uReducedMotion", rm); setU(this.nodes.material, "uColorblind", cb);
    }
  }

  private scheduleViewEmit(): void {
    if (this.viewEmitQueued || this.callbacks.onViewUpdate === undefined) return;
    this.viewEmitQueued = true;
    queueMicrotask(() => {
      this.viewEmitQueued = false;
      if (this.outerScope === null) return;
      this.callbacks.onViewUpdate?.(this.cameraCtrl.snapshot(), this.cameraCtrl.getViewportWorldRect(), this.getProjectedLabels());
    });
  }
}
