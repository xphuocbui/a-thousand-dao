/**
 * WebGL scene lifecycle and state-overlay sync hook extracted from `DaoDoScreen.tsx`
 * to keep `DaoDoScreen.tsx` comfortably under the 600 LOC ceiling.
 */

import { useEffect, useRef, type Dispatch, type MutableRefObject, type RefObject, type SetStateAction } from "react";
import type { DaoDoView, DaoWayGraphView } from "@ttd/bridge-types";
import { trUiText } from "../../../l10n/ui_text.js";
import { DaoDoScene } from "../../../render/dao_do/dao_scene.js";
import type {
  DaoCameraState,
  DaoPickResult,
  GraphScenePayload,
  ProjectedNodeLabel,
  WorldRect,
} from "../../../render/dao_do/types.js";
import { ResourceScope } from "../../../render/resource_scope.js";
import type { WebGLHost } from "../../../render/webgl_host.js";
import { getWindowL10n, useWindowLocale } from "../../components/window_runtime.js";
import type { DaoBootstrapBundle } from "./dao_data_client.js";
import { bindDaoSceneEvents, hasBlockingDaoOverlay, scheduleMapRemountIfIdle } from "./dao_screen_helpers.js";
import type { DaoTabId } from "./DaoDoToolbar.js";

export interface UseDaoSceneArgs {
  readonly webglHost: WebGLHost | null;
  readonly stageRef: RefObject<HTMLDivElement | null>;
  readonly sceneRef: MutableRefObject<DaoDoScene | null>;
  readonly mainPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly wayPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly lastFramedWayIdRef: MutableRefObject<string | null>;
  readonly activeTabRef: MutableRefObject<DaoTabId>;
  readonly hasOpenOverlayRef: MutableRefObject<boolean>;
  readonly initialStartIdRef: MutableRefObject<number | null>;
  readonly handlersRef: MutableRefObject<{
    onHover: (pick: DaoPickResult, sx: number, sy: number) => void;
    onClick: (pick: DaoPickResult, sx: number, sy: number) => void;
    onCenterOpen?: () => void;
    onActivateSelected?: () => void;
    onStepSelection?: (dx: number, dy: number) => void;
  }>;
  readonly bundle: DaoBootstrapBundle | null;
  readonly daoState: DaoDoView | null;
  readonly activeTab: DaoTabId;
  readonly activeWay: DaoWayGraphView | null;
  readonly activePayload: GraphScenePayload | null;
  readonly atlasPending: boolean;
  readonly openSet: ReadonlySet<number>;
  readonly plannedRoute: readonly number[];
  readonly hoverRoute?: readonly number[];
  readonly matchIds: ReadonlySet<number> | null;
  readonly hoverNodeId: number | null;
  readonly selectedNodeId: number | null;
  readonly activeMasteryClusters: ReadonlySet<number>;
  readonly unlockedMasteryClusters: ReadonlySet<number>;
  readonly masteryGroupsByCluster: ReadonlyMap<number, string>;
  readonly hoveredClusterId: number | null;
  readonly prefReduced: boolean;
  readonly prefColorblind: boolean;
  readonly masteryMode: boolean;
  readonly applyProjectedLabels: (labels: readonly ProjectedNodeLabel[]) => void;
  readonly setCameraInfo: Dispatch<SetStateAction<DaoCameraState | null>>;
  readonly setViewportRect: Dispatch<SetStateAction<WorldRect>>;
  readonly setAtlasPending: Dispatch<SetStateAction<boolean>>;
  readonly setLoadingMsg: Dispatch<SetStateAction<string>>;
}

/** Manages DaoDoScene mount, atlas loading, graph payload switching, and state overlay sync. */
export function useDaoScene({
  webglHost,
  stageRef,
  sceneRef,
  mainPayloadRef,
  wayPayloadRef,
  lastFramedWayIdRef,
  activeTabRef,
  hasOpenOverlayRef,
  initialStartIdRef,
  handlersRef,
  bundle,
  daoState,
  activeTab,
  activeWay,
  activePayload,
  atlasPending,
  openSet,
  plannedRoute,
  hoverRoute = [],
  matchIds,
  hoverNodeId,
  selectedNodeId,
  activeMasteryClusters,
  unlockedMasteryClusters,
  masteryGroupsByCluster,
  hoveredClusterId,
  prefReduced,
  prefColorblind,
  masteryMode,
  applyProjectedLabels,
  setCameraInfo,
  setViewportRect,
  setAtlasPending,
  setLoadingMsg,
}: UseDaoSceneArgs): void {
  useEffect(() => {
    const stage = stageRef.current;
    if (stage === null || webglHost === null) return undefined;
    const prevParent = webglHost.canvas.parentElement;
    webglHost.stopLoop();
    webglHost.attach(stage);
    const scene = new DaoDoScene({
      onHover: (pick, sx, sy) => handlersRef.current.onHover(pick, sx, sy),
      onClick: (pick, sx, sy) => handlersRef.current.onClick(pick, sx, sy),
      onViewUpdate: (cam, rect, labels) => { setCameraInfo(cam); setViewportRect(rect); applyProjectedLabels(labels); },
    });
    scene.attachHost(webglHost);
    sceneRef.current = scene;
    const eventScope = new ResourceScope();
    bindDaoSceneEvents(scene, webglHost.canvas, eventScope, {
      isInteractive: () => activeTabRef.current !== "side_trees" && !hasOpenOverlayRef.current && !hasBlockingDaoOverlay(),
      onCenterOpen: () => handlersRef.current.onCenterOpen?.(),
      onActivateSelected: () => handlersRef.current.onActivateSelected?.(),
      onStepSelection: (dx, dy) => handlersRef.current.onStepSelection?.(dx, dy),
    });
    webglHost.mountScene(scene);
    return () => {
      eventScope.dispose();
      webglHost.unmountScene();
      sceneRef.current = null;
      if (prevParent !== null && prevParent.isConnected) webglHost.attach(prevParent);
      scheduleMapRemountIfIdle(webglHost);
    };
  }, [applyProjectedLabels, webglHost]);

  const locale = useWindowLocale();
  const localeRef = useRef(locale);
  localeRef.current = locale;

  useEffect(() => {
    const scene = sceneRef.current;
    if (scene === null || bundle === null) return;
    scene.setAssetCatalogs(
      bundle.catalogs.iconsCatalog,
      bundle.catalogs.haloCatalog,
      () => {
        setAtlasPending(false);
        setLoadingMsg("");
      },
      (loaded, total) => {
        if (loaded >= total) {
          setAtlasPending(false);
          setLoadingMsg("");
          return;
        }
        const loc = localeRef.current;
        const l10n = getWindowL10n();
        setLoadingMsg(
          trUiText(
            loc,
            `Loading medallions ${loaded}/${total}...`,
            `Đang tải huy hiệu ${loaded}/${total}...`,
            `正在加载道图徽记 ${loaded}/${total}...`,
            l10n,
          ),
        );
      },
    );
  }, [bundle]);

  useEffect(() => {
    const scene = sceneRef.current;
    if (scene === null) return;
    scene.setCanvasVisible(activeTab !== "side_trees");
  }, [activeTab]);

  useEffect(() => {
    const scene = sceneRef.current;
    if (scene === null || bundle === null) return;
    if (activeTab === "dao_do" && mainPayloadRef.current !== null) {
      lastFramedWayIdRef.current = null;
      scene.setGraphPayload(mainPayloadRef.current, true, initialStartIdRef.current);
    } else if (activeTab === "the_way" && wayPayloadRef.current !== null) {
      const shouldAutoFrame = activeWay?.way_id !== lastFramedWayIdRef.current;
      lastFramedWayIdRef.current = activeWay?.way_id ?? null;
      scene.setGraphPayload(wayPayloadRef.current, shouldAutoFrame);
    }
  }, [activeTab, activeWay, bundle]);

  useEffect(() => {
    if (bundle === null || !atlasPending) return undefined;
    const timer = window.setTimeout(() => {
      setAtlasPending(false);
      setLoadingMsg("");
    }, 10_000);
    return () => window.clearTimeout(timer);
  }, [atlasPending, bundle]);

  useEffect(() => {
    const scene = sceneRef.current;
    if (scene === null || activePayload === null) return;
    const activeRouteIds =
      hoverRoute.length > 0 ? hoverRoute : activeTab === "dao_do" ? plannedRoute : [];
    scene.setStateOverlay({
      openIds: openSet,
      startId: activeTab === "the_way" ? (activeWay?.start_id ?? null) : (daoState?.start_id ?? null),
      plannedIds: new Set<number>(activeTab === "dao_do" ? plannedRoute : []),
      routeIds: activeRouteIds,
      matchIds,
      filterActive: matchIds !== null,
      hoverRawId: hoverNodeId,
      selectedRawId: selectedNodeId,
      chaosGateOpen: daoState?.chaos_gate_open ?? false,
      activeMasteryClusters,
      unlockedMasteryClusters,
      masteryGroupsByCluster,
      hoveredClusterId,
      reducedMotion: prefReduced,
      colorblind: prefColorblind,
      masteryMode,
    });
  }, [
    activeMasteryClusters, activePayload, activeTab, activeWay?.start_id, daoState?.chaos_gate_open,
    daoState?.start_id, hoverNodeId, hoverRoute, hoveredClusterId, masteryGroupsByCluster, masteryMode,
    matchIds, openSet, plannedRoute, prefColorblind, prefReduced, selectedNodeId, unlockedMasteryClusters,
  ]);
}
