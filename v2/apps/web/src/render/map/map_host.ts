/**
 * Single persistent `WebGLHost` coordinator hosting `MapScene` by default while keeping
 * `SpikeScene` (`?spike=s3` and `window.__ttdSpikeControls`) 100% compatible.
 */

import type { MapSnapshotView } from "@ttd/bridge-types";
import {
  SPIKE_INSTANCE_COUNT,
  SpikeScene,
  type SpikeControls,
  type SpikeRenderStats,
} from "../spike_scene.js";
import { WebGLHost, type ManagedScene, type RenderStats } from "../webgl_host.js";
import { registerSharedWebGLHost, unregisterSharedWebGLHost } from "../webgl_context.js";
import { MAP_ZOOM_STEP_FACTOR } from "./map_camera.js";
import { MapScene, type MapSceneCallbacks, type MapSceneInfo } from "./map_scene.js";
import type { AliveLayerStats } from "./map_alive_layer.js";
import type { ProgressiveCacheStats } from "./map_progressive_cache.js";

export interface CycleReport {
  readonly cyclesCompleted: number;
  readonly afterMount: RenderStats;
  readonly afterUnmount: RenderStats;
  readonly peakGeometries: number;
  readonly peakTextures: number;
}

export interface MapControls {
  mountMap: () => MapSceneInfo;
  unmount: () => RenderStats;
  getInfo: () => MapSceneInfo;
  getStats: () => RenderStats;
  getAliveStats: () => AliveLayerStats | null;
  getCacheStats: () => ProgressiveCacheStats | null;
  getProvinceScreenPoint: (provinceId: number) => readonly [number, number] | null;
  focusTile: (tile: readonly [number, number], zoomPx?: number) => void;
  setBordersVisible: (visible: boolean) => void;
  setTravelersVisible: (visible: boolean) => void;
  setNamesVisible: (visible: boolean) => void;
  pickContextMenuAtClient: (clientX: number, clientY: number) => void;
  runCycles: (cycles: number) => CycleReport;
}

declare global {
  interface Window {
    __ttdMapStats?: () => { readonly info: MapSceneInfo; readonly render: RenderStats };
    __ttdMapControls?: MapControls;
  }
}

export interface MapHostHandle {
  readonly webglHost: WebGLHost;
  readonly mapScene: MapScene;
  setSnapshot(snap: MapSnapshotView | null): void;
  setReducedMotion(flag: boolean): void;
  setColorblind(flag: boolean): void;
  setBordersVisible(visible: boolean): void;
  setTravelersVisible(visible: boolean): void;
  setNamesVisible(visible: boolean): void;
  setPlayerPortraitUrl(url: string | null): void;
  setSelectedProvince(provinceId: number): void;
  setLocale(locale: string): void;
  setBottomSafeMargin(px: number): void;
  /** Resets transient world-state ripple tracking on New Game / world reload (`IC-W15-M4-INT-04`). */
  resetWorldEffects(): void;
  /** Pauses or resumes the map RAF loop (e.g. behind opaque non-WebGL full-screen routes, `IC-M4-01` / `RC607-P2-10`). */
  setLoopPaused(paused: boolean): void;
  focusTile(tile: readonly [number, number], zoomPx?: number): void;
  zoomIn(): void;
  zoomOut(): void;
  resetView(): void;
  dispose(): void;
}

export interface MapLoopHostPort {
  isActiveScene(scene: ManagedScene): boolean;
  startLoop(): void;
  stopLoop(): void;
  isLoopRunning(): boolean;
  requestRender(): void;
  markInteractive?(): void;
  mountScene(scene: ManagedScene): void;
}

export interface MapLoopCoordinator {
  syncLoopState(drawOnStatic?: boolean): void;
  requestDirtyRender(): void;
  setReducedMotion(flag: boolean): void;
  setLoopPaused(paused: boolean): void;
  mountMap(): void;
}

/**
 * Coordinates `MapScene` RAF lifecycle against the shared `WebGLHost` while enforcing active-scene
 * ownership (`RC7A-P1-06`) and reduced-motion Arrow-key demand transitions (`RC7A-P1-07`).
 */
export function createMapLoopCoordinator(
  host: MapLoopHostPort,
  getMapScene: () => MapScene | null,
  forceSpikeScene = false,
  getSpikeScene?: () => ManagedScene | null,
): MapLoopCoordinator {
  let loopPaused = false;
  let reducedMotion = false;

  const isOwned = (): boolean => {
    if (forceSpikeScene) {
      const spike = getSpikeScene?.() ?? null;
      return spike !== null && host.isActiveScene(spike);
    }
    const scene = getMapScene();
    return scene !== null && host.isActiveScene(scene);
  };

  const syncLoopState = (drawOnStatic = false): void => {
    if (!isOwned()) return;
    if (loopPaused) {
      host.stopLoop();
      return;
    }
    if (forceSpikeScene) {
      host.startLoop();
      return;
    }
    const scene = getMapScene();
    if (reducedMotion && scene !== null && !scene.needsContinuousLoop()) {
      host.stopLoop();
      if (drawOnStatic) host.requestRender();
      return;
    }
    host.startLoop();
  };

  const requestDirtyRender = (): void => {
    if (!isOwned() || loopPaused) return;
    const scene = getMapScene();
    if (reducedMotion && scene !== null && scene.needsContinuousLoop()) {
      host.startLoop();
      return;
    }
    if (host.isLoopRunning()) {
      host.markInteractive?.();
    } else {
      host.requestRender();
    }
  };

  return {
    syncLoopState,
    requestDirtyRender,
    setReducedMotion: (flag: boolean) => {
      reducedMotion = flag;
      getMapScene()?.setReducedMotion(flag);
      syncLoopState(true);
    },
    setLoopPaused: (paused: boolean) => {
      loopPaused = paused;
      if (paused) getMapScene()?.clearPressedKeys();
      syncLoopState(true);
    },
    mountMap: () => {
      const scene = getMapScene();
      if (scene === null) return;
      host.mountScene(scene);
      syncLoopState(true);
    },
  };
}

/** Attaches the persistent `WebGLHost` to `container` and mounts `MapScene` (or `SpikeScene`). */
export function mountMapHost(
  container: HTMLElement,
  callbacks: MapSceneCallbacks,
  forceSpikeScene = false,
): MapHostHandle {
  const rect = container.getBoundingClientRect();
  const initW = Math.max(Math.floor(rect.width || window.innerWidth || 1280), 320);
  const initH = Math.max(Math.floor(rect.height || window.innerHeight || 720), 240);
  const host = new WebGLHost(initW, initH);
  host.attach(container);
  registerSharedWebGLHost(host);

  let mapSceneRef: MapScene | null = null;
  let spikeSceneRef: SpikeScene | null = null;
  const loopCtrl = createMapLoopCoordinator(
    host,
    () => mapSceneRef,
    forceSpikeScene,
    () => spikeSceneRef,
  );

  const mapScene = new MapScene({
    ...callbacks,
    onAssetReady: () => {
      callbacks.onAssetReady?.();
      loopCtrl.requestDirtyRender();
    },
    onRenderNeeded: () => {
      callbacks.onRenderNeeded?.();
      loopCtrl.requestDirtyRender();
    },
    onLoopDemandChanged: () => {
      callbacks.onLoopDemandChanged?.();
      loopCtrl.syncLoopState(false);
    },
  });
  mapSceneRef = mapScene;
  mapScene.setRenderer(host.renderer);
  // Bind input on MapScene's mount scope so Fight/Đạo Đồ swaps automatically detach map listeners (S15-P1-02).
  mapScene.setCanvas(host.canvas);

  if (forceSpikeScene) {
    spikeSceneRef = new SpikeScene();
    host.mountScene(spikeSceneRef);
  } else {
    host.mountScene(mapScene);
  }
  loopCtrl.syncLoopState(true);

  const getSpikeStats = (): SpikeRenderStats => ({
    ...host.stats(),
    instanceCount: SPIKE_INSTANCE_COUNT,
  });

  const spikeControls: SpikeControls = {
    mount: () => {
      spikeSceneRef = new SpikeScene();
      host.mountScene(spikeSceneRef);
      return getSpikeStats();
    },
    unmount: () => {
      spikeSceneRef = null;
      host.unmountScene();
      return getSpikeStats();
    },
    renderNow: () => {
      host.renderOnce(1 / 60);
      return getSpikeStats();
    },
    runCycles: (cycles: number) => {
      host.stopLoop();
      let peakGeometries = 0;
      let peakTextures = 0;
      let afterMount = getSpikeStats();
      let afterUnmount = getSpikeStats();
      for (let i = 0; i < cycles; i += 1) {
        spikeSceneRef = new SpikeScene();
        host.mountScene(spikeSceneRef);
        host.renderOnce(1 / 60);
        afterMount = getSpikeStats();
        peakGeometries = Math.max(peakGeometries, afterMount.geometries);
        peakTextures = Math.max(peakTextures, afterMount.textures);
        host.unmountScene();
        spikeSceneRef = null;
        afterUnmount = getSpikeStats();
      }
      return {
        cyclesCompleted: cycles,
        afterMount,
        afterUnmount,
        peakGeometries,
        peakTextures,
      };
    },
  };

  const mapControls: MapControls = {
    mountMap: () => {
      loopCtrl.mountMap();
      return mapScene.info();
    },
    unmount: () => {
      host.unmountScene();
      return host.stats();
    },
    getInfo: () => mapScene.info(),
    getStats: () => host.stats(),
    getAliveStats: () => mapScene.getAliveStats(),
    getCacheStats: () => mapScene.getCacheStats(),
    getProvinceScreenPoint: (provinceId: number) => mapScene.getProvinceScreenPoint(provinceId),
    focusTile: (tile: readonly [number, number], zoomPx?: number) => mapScene.focusTile(tile, zoomPx),
    setBordersVisible: (visible: boolean) => mapScene.setBordersVisible(visible),
    setTravelersVisible: (visible: boolean) => mapScene.setTravelersVisible(visible),
    setNamesVisible: (visible: boolean) => mapScene.setNamesVisible(visible),
    pickContextMenuAtClient: (clientX: number, clientY: number) => mapScene.pickContextMenuAtClient(clientX, clientY),
    runCycles: (cycles: number) => {
      host.stopLoop();
      let peakGeometries = 0;
      let peakTextures = 0;
      let afterMount = host.stats();
      let afterUnmount = host.stats();
      for (let i = 0; i < cycles; i += 1) {
        host.mountScene(mapScene);
        host.renderOnce(1 / 60);
        afterMount = host.stats();
        peakGeometries = Math.max(peakGeometries, afterMount.geometries);
        peakTextures = Math.max(peakTextures, afterMount.textures);
        host.unmountScene();
        afterUnmount = host.stats();
      }
      return {
        cyclesCompleted: cycles,
        afterMount,
        afterUnmount,
        peakGeometries,
        peakTextures,
      };
    },
  };

  window.__ttdRenderStats = getSpikeStats;
  window.__ttdSpikeControls = spikeControls;
  window.__ttdMapStats = () => ({ info: mapScene.info(), render: host.stats() });
  window.__ttdMapControls = mapControls;

  return {
    webglHost: host,
    mapScene,
    setSnapshot: (snap) => mapScene.setSnapshot(snap),
    setReducedMotion: (flag) => loopCtrl.setReducedMotion(flag),
    setColorblind: (flag) => mapScene.setColorblind(flag),
    setBordersVisible: (visible) => mapScene.setBordersVisible(visible),
    setTravelersVisible: (visible) => mapScene.setTravelersVisible(visible),
    setNamesVisible: (visible) => mapScene.setNamesVisible(visible),
    setPlayerPortraitUrl: (url) => mapScene.setPlayerPortraitUrl(url),
    setSelectedProvince: (provinceId) => mapScene.setSelectedProvince(provinceId),
    setLocale: (locale) => mapScene.setLocale(locale),
    setBottomSafeMargin: (px) => mapScene.setBottomSafeMargin(px),
    resetWorldEffects: () => mapScene.resetWorldEffects(),
    setLoopPaused: (paused) => loopCtrl.setLoopPaused(paused),
    focusTile: (tile, zoomPx) => mapScene.focusTile(tile, zoomPx),
    zoomIn: () => mapScene.zoomStep(MAP_ZOOM_STEP_FACTOR),
    zoomOut: () => mapScene.zoomStep(1 / MAP_ZOOM_STEP_FACTOR),
    resetView: () => mapScene.resetView(),
    dispose: () => {
      delete window.__ttdRenderStats;
      delete window.__ttdSpikeControls;
      delete window.__ttdMapStats;
      delete window.__ttdMapControls;
      unregisterSharedWebGLHost(host);
      host.dispose();
    },
  };
}
