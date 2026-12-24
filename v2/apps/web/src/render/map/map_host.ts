/**
 * Single persistent `WebGLHost` coordinator hosting `MapScene` by default while keeping
 * `SpikeScene` (`?spike=s3` and `window.__ttdSpikeControls`) 100% compatible.
 */

import type { MapSnapshotView } from "@ttd/bridge-types";
import { ResourceScope } from "../resource_scope.js";
import {
  SPIKE_INSTANCE_COUNT,
  SpikeScene,
  type SpikeControls,
  type SpikeRenderStats,
} from "../spike_scene.js";
import { WebGLHost, type RenderStats } from "../webgl_host.js";
import { registerSharedWebGLHost, unregisterSharedWebGLHost } from "../webgl_context.js";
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
  setSelectedProvince(provinceId: number): void;
  focusTile(tile: readonly [number, number], zoomPx?: number): void;
  zoomIn(): void;
  zoomOut(): void;
  resetView(): void;
  dispose(): void;
}

/** Attaches the persistent `WebGLHost` to `container` and mounts `MapScene` (or `SpikeScene`). */
export function mountMapHost(
  container: HTMLElement,
  callbacks: MapSceneCallbacks,
  forceSpikeScene = false,
): MapHostHandle {
  const host = new WebGLHost(1280, 720);
  host.attach(container);
  registerSharedWebGLHost(host);

  const mapScene = new MapScene(callbacks);
  mapScene.setRenderer(host.renderer);
  const canvasEventScope = new ResourceScope();
  mapScene.bindCanvasEvents(host.canvas, canvasEventScope);

  if (forceSpikeScene) {
    host.mountScene(new SpikeScene());
  } else {
    host.mountScene(mapScene);
  }
  host.startLoop();

  const getSpikeStats = (): SpikeRenderStats => ({
    ...host.stats(),
    instanceCount: SPIKE_INSTANCE_COUNT,
  });

  const spikeControls: SpikeControls = {
    mount: () => {
      host.mountScene(new SpikeScene());
      return getSpikeStats();
    },
    unmount: () => {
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
        host.mountScene(new SpikeScene());
        host.renderOnce(1 / 60);
        afterMount = getSpikeStats();
        peakGeometries = Math.max(peakGeometries, afterMount.geometries);
        peakTextures = Math.max(peakTextures, afterMount.textures);
        host.unmountScene();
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
      host.mountScene(mapScene);
      host.startLoop();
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
    setReducedMotion: (flag) => mapScene.setReducedMotion(flag),
    setColorblind: (flag) => mapScene.setColorblind(flag),
    setBordersVisible: (visible) => mapScene.setBordersVisible(visible),
    setTravelersVisible: (visible) => mapScene.setTravelersVisible(visible),
    setNamesVisible: (visible) => mapScene.setNamesVisible(visible),
    setSelectedProvince: (provinceId) => mapScene.setSelectedProvince(provinceId),
    focusTile: (tile, zoomPx) => mapScene.focusTile(tile, zoomPx),
    zoomIn: () => mapScene.zoomStep(1.28),
    zoomOut: () => mapScene.zoomStep(1 / 1.28),
    resetView: () => mapScene.resetView(),
    dispose: () => {
      delete window.__ttdRenderStats;
      delete window.__ttdSpikeControls;
      delete window.__ttdMapStats;
      delete window.__ttdMapControls;
      canvasEventScope.dispose();
      unregisterSharedWebGLHost(host);
      host.dispose();
    },
  };
}
