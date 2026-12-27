/**
 * Deterministic Playwright inspection & 30-cycle `ResourceScope` leak hook for `DaoDoScreen`.
 */

import { useEffect, type MutableRefObject } from "react";
import type { DaoDoScene } from "../../../render/dao_do/dao_scene.js";
import { DEFAULT_OPEN_SCALE, type DaoSceneStats, type GraphScenePayload } from "../../../render/dao_do/types.js";
import type { WebGLHost } from "../../../render/webgl_host.js";
import type { DaoTabId } from "./DaoDoToolbar.js";

export interface DaoCycleReport {
  readonly cyclesCompleted: number;
  readonly peakGeometries: number;
  readonly peakTextures: number;
  readonly afterUnmountGeometries: number;
  readonly afterUnmountTextures: number;
  readonly contextLostCount: number;
}

export interface DaoDoTestControls {
  readonly runCycles: (cycles: number) => DaoCycleReport;
  readonly remount: () => DaoSceneStats;
  readonly selectNodeById: (rawId: number) => void;
  readonly hoverNodeById: (rawId: number) => void;
  readonly getNodeScreenPoint: (rawId: number) => readonly [number, number] | null;
  readonly openMastery: (clusterId: number) => void;
  readonly switchTab: (tab: DaoTabId) => void;
  readonly fitView: () => void;
  readonly focusMyMarks: () => void;
  readonly focusNode: (rawId: number, scale?: number) => boolean;
}

declare global {
  interface Window {
    __ttdDaoDoStats?: () => DaoSceneStats;
    __ttdDaoDoControls?: DaoDoTestControls;
  }
}

export interface UseDaoTestControlsParams {
  readonly webglHost: WebGLHost | null;
  readonly sceneRef: MutableRefObject<DaoDoScene | null>;
  readonly mainPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly wayPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly onSelectNode: (rawId: number, sx: number, sy: number) => void;
  readonly onHoverNode: (rawId: number, sx: number, sy: number) => void;
  readonly onOpenMastery: (clusterId: number) => void;
  readonly onSwitchTab: (tab: DaoTabId) => void;
}

export function useDaoTestControls({
  webglHost,
  sceneRef,
  mainPayloadRef,
  wayPayloadRef,
  onSelectNode,
  onHoverNode,
  onOpenMastery,
  onSwitchTab,
}: UseDaoTestControlsParams): void {
  useEffect(() => {
    window.__ttdDaoDoStats = () => {
      const s = sceneRef.current;
      if (s === null) {
        throw new Error("DaoDoScene not mounted");
      }
      return s.getStats();
    };
    window.__ttdDaoDoControls = {
      runCycles: (cycles: number): DaoCycleReport => {
        const host = webglHost;
        const s = sceneRef.current;
        if (host === null || s === null) {
          throw new Error("WebGLHost or DaoDoScene unavailable");
        }
        host.stopLoop();
        let peakGeometries = 0;
        let peakTextures = 0;
        let afterUnmount = host.stats();
        for (let i = 0; i < cycles; i += 1) {
          const payload =
            i % 2 === 1 && wayPayloadRef.current !== null
              ? wayPayloadRef.current
              : mainPayloadRef.current;
          host.mountScene(s);
          if (payload !== null) {
            s.setGraphPayload(payload, true);
          }
          host.renderOnce(0);
          const mounted = host.stats();
          peakGeometries = Math.max(peakGeometries, mounted.geometries);
          peakTextures = Math.max(peakTextures, mounted.textures);
          host.unmountScene();
          afterUnmount = host.stats();
        }
        return {
          cyclesCompleted: cycles,
          peakGeometries,
          peakTextures,
          afterUnmountGeometries: afterUnmount.geometries,
          afterUnmountTextures: afterUnmount.textures,
          contextLostCount: afterUnmount.contextLostCount,
        };
      },
      remount: () => {
        const s = sceneRef.current;
        if (webglHost === null || s === null) {
          throw new Error("WebGLHost or DaoDoScene unavailable");
        }
        webglHost.mountScene(s);
        if (mainPayloadRef.current !== null) {
          s.setGraphPayload(mainPayloadRef.current, true);
        }
        webglHost.renderOnce(0);
        return s.getStats();
      },
      selectNodeById: (rawId: number) => {
        const pt = sceneRef.current?.getNodeScreenPoint(rawId) ?? [400, 300];
        onSelectNode(rawId, pt[0], pt[1]);
      },
      hoverNodeById: (rawId: number) => {
        const pt = sceneRef.current?.getNodeScreenPoint(rawId) ?? [400, 300];
        onHoverNode(rawId, pt[0], pt[1]);
      },
      getNodeScreenPoint: (rawId: number) => sceneRef.current?.getNodeScreenPoint(rawId) ?? null,
      openMastery: onOpenMastery,
      switchTab: onSwitchTab,
      fitView: () => sceneRef.current?.fitView(false),
      focusMyMarks: () => sceneRef.current?.focusMyMarks(undefined, DEFAULT_OPEN_SCALE, false),
      focusNode: (rawId: number, scale?: number) => sceneRef.current?.focusNode(rawId, scale, false) ?? false,
    };
    return () => {
      delete window.__ttdDaoDoStats;
      delete window.__ttdDaoDoControls;
    };
  }, [
    mainPayloadRef,
    onHoverNode,
    onOpenMastery,
    onSelectNode,
    onSwitchTab,
    sceneRef,
    wayPayloadRef,
    webglHost,
  ]);
}
