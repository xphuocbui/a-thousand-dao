/**
 * Full-screen Dao Do (8,066 nodes / 8,933 edges) + Side-Trees + 301-Way orchestrator.
 *
 * Mounts `DaoDoScene` onto the single persistent `WebGLHost` (zero extra WebGL contexts,
 * opens zoomed onto the glowing Start Vortex, on-demand rendering with 0 idle frames,
 * `<= 60` pooled DOM notable labels).
 */

import { useCallback, useMemo, useRef, useState } from "react";
import type { DaoDoView, DaoWayGraphView, SettingsView, TooltipView } from "@ttd/bridge-types";
import { playDaoActionCue } from "../../../audio/dao_do_cues.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import type { DaoDoScene } from "../../../render/dao_do/dao_scene.js";
import { computeShortestPath } from "../../../render/dao_do/grid_picker.js";
import {
  DEFAULT_OPEN_SCALE,
  type DaoCameraState, type DaoPickResult, type GraphScenePayload,
  type ProjectedNodeLabel, type WorldRect,
} from "../../../render/dao_do/types.js";
import { buildWayGraphPayload } from "../../../render/dao_do/way_graph.js";
import { trUiText } from "../../../l10n/ui_text.js";
import { useWebGLHost } from "../../shell/ShellWindowHosts.js";
import { TooltipLayer } from "../../tooltip/TooltipLayer.js";
import { TooltipChain } from "../../tooltip/tooltip_chain.js";
import {
  formatUserCommandError, getWindowL10n, navigateToWindow, useWindowLocale, useWindowQuery,
} from "../../components/window_runtime.js";
import type { WindowRouteProps } from "../../shell/window_registry.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import {
  BENCHMARK_SAMPLE_COUNT, fetchDaoSeedPurities, runLiveDaoBenchmark, type DaoBenchmarkResult,
} from "./DaoDoSeedsBenchmarkPanel.js";
import { DaoDoCanvasHud, DaoDoStageOverlays, DaoDoTabPanels } from "./DaoDoOverlays.js";
import { DaoDoToolbar, type DaoTabId } from "./DaoDoToolbar.js";
import {
  fetchDaoState, fetchWayGraph, sendDaoCommand, type DaoBootstrapBundle, type DaoCommandPayload,
} from "./dao_data_client.js";
import {
  buildDaoNodeTooltip, buildWayNodeTooltip, computeFilteredMatches, type DaoKindFilter,
} from "./dao_filters.js";
import {
  applyProjectedLabelsToPool, fetchBenchmarkOpponentIds, findDirectionalNeighborNode,
  isGlimpseWaitingError, readDaoWireLocale, readPendingGlimpse, resolveGlimpsedWayId,
  resolveInitialWayId, resolveWayUnlockStartId,
} from "./dao_screen_helpers.js";
import {
  createDaoTooltipHandlers,
  createEmptyDaoPointerHit,
  notifyDaoTooltipActivated,
  openDaoHoverTooltipRoot,
  useDaoTooltipLifecycle,
  type DaoTooltipPointerHit,
} from "./dao_tooltip_helper.js";
import { useDaoScene } from "./use_dao_scene.js";
import { computeDaoReadOnly, useDaoSession } from "./use_dao_session.js";
import { useDaoTestControls } from "./use_dao_test_controls.js";
import "./dao_do.css";

const DEFAULT_RECT: WorldRect = { minX: -200, maxX: 200, minY: -200, maxY: 200 };

function formatDaoErr(err: unknown, locale: ReturnType<typeof useWindowLocale>): string {
  const errorCode =
    typeof err === "object" && err !== null && typeof (err as { errorCode?: unknown }).errorCode === "string"
      ? (err as { errorCode: string }).errorCode
      : null;
  const message = err instanceof Error ? err.message : String(err);
  return formatUserCommandError({ ok: false, message, errorCode }, locale);
}

export function DaoDoScreen(props: Partial<WindowRouteProps> = {}) {
  const webglHost = useWebGLHost();
  const stageRef = useRef<HTMLDivElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const sceneRef = useRef<DaoDoScene | null>(null);
  const bundleRef = useRef<DaoBootstrapBundle | null>(null);
  const mainPayloadRef = useRef<GraphScenePayload | null>(null);
  const wayPayloadRef = useRef<GraphScenePayload | null>(null);
  const lastFramedWayIdRef = useRef<string | null>(null);
  const labelPoolRefs = useRef<Array<HTMLDivElement | null>>([]);
  const tooltipChainRef = useRef<TooltipChain<TooltipView>>(new TooltipChain<TooltipView>());
  const tooltipHitRef = useRef<DaoTooltipPointerHit>(createEmptyDaoPointerHit());
  const benchCancelRef = useRef(false);
  const benchBusyRef = useRef(false);
  const busyRef = useRef(false);
  const wayLoadEpochRef = useRef(0);
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const subjectPersonId = (props.subject ?? "").trim() || null;
  const settingsQ = useWindowQuery<SettingsView & { readonly kind: "settings" }>("settings", { kind: "settings" });
  const prefReduced = useEffectiveReducedMotion(settingsQ.data?.reduced_motion);
  const prefColorblind = settingsQ.data?.colorblind ?? false;

  const [bundle, setBundle] = useState<DaoBootstrapBundle | null>(null);
  const [daoState, setDaoState] = useState<DaoDoView | null>(null);
  const [activeTab, setActiveTab] = useState<DaoTabId>("dao_do");
  const [loadingMsg, setLoadingMsg] = useState(() =>
    trUiText(locale, "Initializing Dao Do...", "Đang khởi tạo Đạo Đồ...", "正在初始化道图...", l10n),
  );
  const [atlasPending, setAtlasPending] = useState(true);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [statusMsg, setStatusMsg] = useState("");
  const [busy, setBusy] = useState(false);
  const [wayLoading, setWayLoading] = useState(false);

  const [foldedQuery, setFoldedQuery] = useState("");
  const [kindFilter, setKindFilter] = useState<DaoKindFilter>("all");
  const [elementFilter, setElementFilter] = useState("all");
  const [matchCursor, setMatchCursor] = useState(0);
  const [masteryMode, setMasteryMode] = useState(false);
  const [payWithPill, setPayWithPill] = useState(false);

  const [selectedNodeId, setSelectedNodeId] = useState<number | null>(null);
  const [hoverNodeId, setHoverNodeId] = useState<number | null>(null);
  const [hoveredClusterId, setHoveredClusterId] = useState<number | null>(null);
  const [masteryPopoverCluster, setMasteryPopoverCluster] = useState<number | null>(null);
  const [plannedRoute, setPlannedRoute] = useState<number[]>([]);

  const [activeWay, setActiveWay] = useState<DaoWayGraphView | null>(null);
  const [selectedWayNodeId, setSelectedWayNodeId] = useState<number | null>(null);
  const [glimpseModalSlot, setGlimpseModalSlot] = useState<number | null>(null);
  const [glimpseModalOpen, setGlimpseModalOpen] = useState(false);
  const [pendingGlimpseLocal, setPendingGlimpseLocal] = useState(false);
  const [playerPersonId, setPlayerPersonId] = useState<string | null>(null);
  const [viewportRect, setViewportRect] = useState<WorldRect>(DEFAULT_RECT);
  const [cameraInfo, setCameraInfo] = useState<DaoCameraState | null>(null);
  const [tooltipVersion, setTooltipVersion] = useState(0);
  const [tooltipAnchor, setTooltipAnchor] = useState({ x: 320, y: 120 });
  const [seedsOpen, setSeedsOpen] = useState(false);
  const [seedPurities, setSeedPurities] = useState<Record<string, number>>({});
  const [rootElements, setRootElements] = useState<readonly string[]>([]);
  const [benchOpen, setBenchOpen] = useState(false);
  const [benchBusy, setBenchBusy] = useState(false);
  const [benchProgress, setBenchProgress] = useState(0);
  const [benchResult, setBenchResult] = useState<DaoBenchmarkResult | null>(null);
  const hasPendingGlimpse = readPendingGlimpse(daoState) || pendingGlimpseLocal;
  const activeTabRef = useRef<DaoTabId>(activeTab);
  activeTabRef.current = activeTab;
  const hasOpenOverlayRef = useRef(false);
  hasOpenOverlayRef.current = seedsOpen || benchOpen || glimpseModalOpen || masteryPopoverCluster !== null;
  const readOnly = computeDaoReadOnly(props.locked, subjectPersonId, daoState, playerPersonId);
  const syncTooltipVersion = useCallback(() => {
    const c = tooltipChainRef.current;
    setTooltipVersion(c.version + c.progressVersion * 1e-4);
  }, []);

  const tooltipHandlers = useMemo(
    () =>
      createDaoTooltipHandlers(
        tooltipChainRef,
        tooltipHitRef,
        (nextVer) => setTooltipVersion(nextVer),
        (slug) => navigateToWindow("wiki", slug),
      ),
    [],
  );

  useDaoTooltipLifecycle(tooltipChainRef, tooltipHitRef, settingsQ.data, syncTooltipVersion);

  const resetTooltips = useCallback(() => {
    tooltipHitRef.current = createEmptyDaoPointerHit();
    tooltipChainRef.current.closeAll();
    setTooltipVersion(tooltipChainRef.current.version);
  }, []);

  const applyProjectedLabels = useCallback((labels: readonly ProjectedNodeLabel[]) => {
    applyProjectedLabelsToPool(labelPoolRefs.current, labels);
  }, []);

  useDaoSession({
    subjectPersonId, locale, searchInputRef, bundleRef, mainPayloadRef, wayPayloadRef,
    lastFramedWayIdRef, benchCancelRef, bundle, masteryPopoverCluster, masteryMode,
    seedsOpen, benchOpen, setMasteryMode, setBundle, setDaoState, setPlayerPersonId,
    setPendingGlimpseLocal, setActiveTab, setActiveWay, setSelectedNodeId, setSelectedWayNodeId,
    setPlannedRoute, setMasteryPopoverCluster, setSeedsOpen, setBenchOpen,
    setGlimpseModalOpen, setGlimpseModalSlot, setRootElements, setLoadingMsg,
    setErrorMsg, setStatusMsg, onResetTooltips: resetTooltips,
  });

  const activePayload = activeTab === "the_way" ? wayPayloadRef.current : mainPayloadRef.current;
  const filterResult = useMemo(() => {
    if (bundle === null || mainPayloadRef.current === null || activeTab !== "dao_do") {
      return { matchIds: null, orderedMatches: [] as number[] };
    }
    return computeFilteredMatches(mainPayloadRef.current, bundle.catalogs, foldedQuery, kindFilter, elementFilter);
  }, [activeTab, bundle, elementFilter, foldedQuery, kindFilter]);

  const openSet = useMemo(() => (activeTab === "the_way" && activeWay !== null ? new Set<number>([activeWay.start_id, ...activeWay.open_nodes]) : new Set<number>(daoState?.open_nodes ?? [])), [activeTab, activeWay, daoState?.open_nodes]);
  const activeMasteryClusters = useMemo(() => { const s = new Set<number>(); for (const m of daoState?.masteries ?? []) if (m.active_mastery_id !== null) s.add(m.cluster_id); return s; }, [daoState?.masteries]);
  const unlockedMasteryClusters = useMemo(() => { const s = new Set<number>(); for (const m of daoState?.masteries ?? []) if (m.open_nodes_in_cluster > 0) s.add(m.cluster_id); return s; }, [daoState?.masteries]);
  const masteryGroupsByCluster = useMemo(() => { const map = new Map<number, string>(); for (const m of daoState?.masteries ?? []) map.set(m.cluster_id, m.group_id); return map; }, [daoState?.masteries]);

  const openNodeTooltip = useCallback((rawId: number, sx: number, sy: number, lockCard: boolean) => {
    const b = bundleRef.current;
    if (b === null || sceneRef.current === null) return;
    let tip: TooltipView | null = null;
    if (activeTab === "the_way" && activeWay !== null) {
      const nd = activeWay.nodes.find((n) => n.id === rawId);
      if (nd !== undefined) tip = buildWayNodeTooltip(activeWay.name, nd, locale);
    } else if (mainPayloadRef.current !== null) {
      const isOpen = openSet.has(rawId);
      const route = isOpen ? [] : computeShortestPath(mainPayloadRef.current, openSet, rawId, daoState?.chaos_gate_open ?? false);
      tip = buildDaoNodeTooltip(mainPayloadRef.current, b.catalogs, rawId, isOpen, plannedRoute.includes(rawId), route.length, locale);
    }
    if (tip === null) return;
    if (!lockCard && tooltipChainRef.current.isLocked()) return;
    notifyDaoTooltipActivated();
    setTooltipAnchor({ x: sx, y: sy });
    if (openDaoHoverTooltipRoot(tooltipChainRef.current, tooltipHitRef.current, tip, lockCard)) {
      syncTooltipVersion();
    }
  }, [activeTab, activeWay, daoState?.chaos_gate_open, locale, openSet, plannedRoute, syncTooltipVersion]);

  const handleSelectNode = useCallback((rawId: number, sx: number, sy: number) => {
    if (activeTab === "the_way") {
      setSelectedWayNodeId(rawId); setSelectedNodeId(rawId); openNodeTooltip(rawId, sx, sy, true); return;
    }
    setSelectedNodeId(rawId);
    const mp = mainPayloadRef.current;
    if (mp !== null) {
      if (!openSet.has(rawId)) {
        const path = computeShortestPath(mp, openSet, rawId, daoState?.chaos_gate_open ?? false);
        setPlannedRoute(path);
        setStatusMsg(
          path.length > 0
            ? trUiText(locale, `Preview path: ${path.length} step(s) to #${rawId}`, `Đường dự kiến: ${path.length} bước tới #${rawId}`, `预览路径：${path.length} 步至 #${rawId}`, l10n)
            : trUiText(locale, `Node #${rawId} unreachable from open graph`, `Nút #${rawId} chưa thể nối từ các nút đã mở`, `节点 #${rawId} 无法从已解锁路径连通`, l10n),
        );
      } else {
        setPlannedRoute([]);
        setStatusMsg(trUiText(locale, `Selected open node #${rawId}`, `Đã chọn nút mở #${rawId}`, `已选中已解锁节点 #${rawId}`, l10n));
      }
    }
    openNodeTooltip(rawId, sx, sy, true);
  }, [activeTab, daoState?.chaos_gate_open, l10n, locale, openNodeTooltip, openSet]);

  const handleHoverNode = useCallback((rawId: number, sx: number, sy: number) => {
    setHoverNodeId(rawId); openNodeTooltip(rawId, sx, sy, false);
  }, [openNodeTooltip]);

  const handlersRef = useRef<{
    onHover: (p: DaoPickResult, x: number, y: number) => void;
    onClick: (p: DaoPickResult, x: number, y: number) => void;
    onCenterOpen: () => void; onActivateSelected: () => void; onStepSelection: (dx: number, dy: number) => void;
  }>({ onHover: () => {}, onClick: () => {}, onCenterOpen: () => {}, onActivateSelected: () => {}, onStepSelection: () => {} });
  handlersRef.current = {
    onHover: (pick, sx, sy) => {
      setHoverNodeId(pick.nodeRawId); setHoveredClusterId(pick.clusterId);
      if (pick.nodeRawId !== null) openNodeTooltip(pick.nodeRawId, sx, sy, false);
      else {
        tooltipHitRef.current.source = "";
        tooltipHitRef.current.content = null;
      }
    },
    onClick: (pick, sx, sy) => {
      if (masteryMode && activeTab === "dao_do" && pick.clusterId !== null) setMasteryPopoverCluster(pick.clusterId);
      else if (pick.nodeRawId !== null) handleSelectNode(pick.nodeRawId, sx, sy);
      else if (pick.clusterId !== null && activeTab === "dao_do") setMasteryPopoverCluster(pick.clusterId);
      else { setSelectedNodeId(null); resetTooltips(); }
    },
    onCenterOpen: () => sceneRef.current?.focusMyMarks(openSet, DEFAULT_OPEN_SCALE),
    onActivateSelected: () => {
      if (busyRef.current || readOnly) return;
      if (activeTab === "dao_do" && plannedRoute.length > 0) {
        const plan = plannedRoute.slice();
        void runCommand({ kind: "dao_allocate_plan", node_ids: plan }).then((ok) => {
          if (!ok) return; const lastId = plan[plan.length - 1]; if (lastId !== undefined) sceneRef.current?.triggerAwakening(lastId, plan); setPlannedRoute([]);
        });
      } else if (activeTab === "the_way" && activeWay !== null && selectedWayNodeId !== null) {
        void runCommand({ kind: "way_apply", way_id: activeWay.way_id, node_id: selectedWayNodeId }, true);
      }
    },
    onStepSelection: (dx, dy) => {
      const payload = activeTab === "the_way" ? wayPayloadRef.current : mainPayloadRef.current;
      const nextId = findDirectionalNeighborNode(payload, activeTab === "the_way" ? (selectedWayNodeId ?? activeWay?.start_id ?? null) : (selectedNodeId ?? daoState?.start_id ?? null), dx, dy);
      if (nextId === null) return;
      handleSelectNode(nextId, Math.round((stageRef.current?.clientWidth ?? 960) * 0.5), Math.round((stageRef.current?.clientHeight ?? 600) * 0.45));
      sceneRef.current?.focusNode(nextId, Math.max(cameraInfo?.scale ?? 18, 22));
    },
  };

  const initialStartIdRef = useRef<number | null>(null);
  initialStartIdRef.current = daoState?.start_id ?? null;

  useDaoScene({
    webglHost, stageRef, sceneRef, mainPayloadRef, wayPayloadRef, lastFramedWayIdRef,
    activeTabRef, hasOpenOverlayRef, initialStartIdRef, handlersRef,
    bundle, daoState, activeTab, activeWay, activePayload, atlasPending,
    openSet, plannedRoute, matchIds: filterResult.matchIds,
    hoverNodeId, selectedNodeId, activeMasteryClusters, unlockedMasteryClusters,
    masteryGroupsByCluster, hoveredClusterId, prefReduced, prefColorblind, masteryMode,
    applyProjectedLabels, setCameraInfo, setViewportRect, setAtlasPending, setLoadingMsg,
  });

  const loadWay = useCallback(async (wayId: string) => {
    const b = bundleRef.current;
    if (b === null || wayId.length === 0 || busyRef.current) return;
    const epoch = ++wayLoadEpochRef.current;
    setWayLoading(true); setErrorMsg(null);
    try {
      const way = await fetchWayGraph(b.client, wayId, subjectPersonId);
      if (epoch !== wayLoadEpochRef.current) return;
      wayPayloadRef.current = buildWayGraphPayload(way);
      setActiveWay(way);
      setSelectedWayNodeId(way.start_id);
      setStatusMsg(
        trUiText(
          locale,
          `Loaded Way: ${way.name} (${way.nodes.length} nodes / ${way.edges.length} edges)`,
          `Đã tải Đại Đạo: ${way.name} (${way.nodes.length} nút / ${way.edges.length} cạnh)`,
          `已载入大道：${way.name}（${way.nodes.length} 节点 / ${way.edges.length} 连线）`,
          l10n,
        ),
      );
    } catch (err: unknown) {
      if (epoch === wayLoadEpochRef.current) {
        setErrorMsg(formatDaoErr(err, locale));
      }
    } finally {
      if (epoch === wayLoadEpochRef.current) setWayLoading(false);
    }
  }, [l10n, locale, subjectPersonId]);

  const handleSwitchTab = useCallback((tab: DaoTabId) => {
    setActiveTab(tab); setSelectedNodeId(null); setPlannedRoute([]); setStatusMsg(""); setFoldedQuery(""); setMatchCursor(0);
    if (searchInputRef.current !== null) searchInputRef.current.value = "";
    resetTooltips();
    if (tab === "the_way" && activeWay === null) {
      const firstId = resolveInitialWayId(daoState, bundleRef.current?.catalogs);
      if (firstId.length > 0) void loadWay(firstId);
      else setStatusMsg(trUiText(locale, "No Dao Way entries available.", "Không có Đại Đạo khả dụng.", "暂无可用大道条目。", l10n));
    }
  }, [activeWay, daoState, l10n, loadWay, locale, resetTooltips]);

  const executeCommandLocked = useCallback(async (cmd: DaoCommandPayload, refreshWay: boolean | string | null = false): Promise<boolean> => {
    const b = bundleRef.current;
    if (b === null || readOnly) return false;
    wayLoadEpochRef.current += 1;
    setWayLoading(false);
    const prevUnlockedWays = new Set((daoState?.unlocked_ways ?? []).map((w) => w.way_id));
    setErrorMsg(null);
    let msg: string;
    try {
      msg = await sendDaoCommand(b.client, cmd);
    } catch (err: unknown) {
      playUiCue("refusal");
      if (isGlimpseWaitingError(err)) {
        setPendingGlimpseLocal(true);
        setActiveTab("the_way");
      }
      setErrorMsg(formatDaoErr(err, locale));
      return false;
    }
    setStatusMsg(msg);
    try {
      const nextState = await fetchDaoState(b.client, subjectPersonId);
      setDaoState(nextState);
      const nextPending = readPendingGlimpse(nextState);
      const newlyUnlocked = nextState.unlocked_ways.some((w) => !prevUnlockedWays.has(w.way_id));
      if (cmd.kind === "dao_choose_start") playDaoActionCue("choose_start");
      else if (cmd.kind === "side_tree_apply") playDaoActionCue("side_tree_apply");
      else if (cmd.kind === "side_tree_unallocate") playDaoActionCue("side_tree_unallocate");
      else if (cmd.kind === "way_unallocate") playDaoActionCue("way_unallocate");
      else if (cmd.kind === "way_apply" && cmd.way_id !== "decline") {
        playGameSfx(newlyUnlocked ? "sfx_way_unlock_guqin" : "sfx_daodo_mark_allocate");
      } else if (cmd.kind === "dao_apply_mastery") {
        playGameSfx("sfx_daodo_notable_unlock");
      } else if (cmd.kind === "dao_unallocate_mastery") {
        playGameSfx("sfx_respec_meridian_clear");
      } else if (cmd.kind === "way_apply") {
        playUiCue("button_click");
      }
      if (cmd.kind === "way_glimpse") {
        setPendingGlimpseLocal(true);
        const offerWay = resolveGlimpsedWayId(cmd, daoState, nextState);
        if (offerWay.length > 0) {
          const glimpsedWay = await fetchWayGraph(b.client, offerWay, subjectPersonId);
          wayPayloadRef.current = buildWayGraphPayload(glimpsedWay);
          setActiveWay(glimpsedWay);
          setSelectedWayNodeId(glimpsedWay.start_id);
          setActiveTab("the_way");
        }
      } else {
        setPendingGlimpseLocal(nextPending);
        if (cmd.kind === "way_apply" && (cmd.way_id === "decline" || newlyUnlocked)) {
          setGlimpseModalOpen(false);
        }
        const targetRefreshWayId =
          typeof refreshWay === "string"
            ? refreshWay
            : refreshWay === true
              ? (activeWay?.way_id ?? null)
              : null;
        if (targetRefreshWayId !== null && targetRefreshWayId.length > 0) {
          const updatedWay = await fetchWayGraph(b.client, targetRefreshWayId, subjectPersonId);
          wayPayloadRef.current = buildWayGraphPayload(updatedWay);
          setActiveWay(updatedWay);
        }
      }
    } catch (refreshErr: unknown) {
      const detail = formatDaoErr(refreshErr, locale);
      setErrorMsg(
        trUiText(
          locale,
          `Saved, but view refresh failed (${detail}). Reopen Dao Do to sync.`,
          `Đã lưu nhưng làm mới hiển thị thất bại (${detail}). Hãy mở lại Đạo Đồ để đồng bộ.`,
          `已生效，但刷新视图失败（${detail}）。请重新打开道图同步。`,
          l10n,
        ),
      );
    }
    return true;
  }, [activeWay, daoState, l10n, locale, readOnly, subjectPersonId]);

  const runCommand = useCallback(async (cmd: DaoCommandPayload, refreshWay: boolean | string | null = false): Promise<boolean> => {
    if (bundleRef.current === null || readOnly || busyRef.current) return false;
    busyRef.current = true;
    setBusy(true);
    try {
      return await executeCommandLocked(cmd, refreshWay);
    } finally {
      busyRef.current = false;
      setBusy(false);
    }
  }, [executeCommandLocked, readOnly]);

  const handleConfirmUnlock = useCallback((wayId: string, startIdHint: number) => {
    const b = bundleRef.current;
    if (b === null || readOnly || busyRef.current) return;
    busyRef.current = true;
    setBusy(true);
    void (async () => {
      try {
        const { startId, loadedWay } = await resolveWayUnlockStartId(
          b.client,
          wayId,
          startIdHint,
          activeWay,
          subjectPersonId,
        );
        if (loadedWay !== null) {
          wayPayloadRef.current = buildWayGraphPayload(loadedWay);
          setActiveWay(loadedWay);
          setSelectedWayNodeId(loadedWay.start_id);
        }
        await executeCommandLocked({ kind: "way_apply", way_id: wayId, node_id: startId }, wayId);
      } catch (err: unknown) {
        playUiCue("refusal");
        setErrorMsg(formatDaoErr(err, locale));
      } finally {
        busyRef.current = false;
        setBusy(false);
      }
    })();
  }, [activeWay, executeCommandLocked, locale, readOnly, subjectPersonId]);

  useDaoTestControls({
    webglHost, sceneRef, mainPayloadRef, wayPayloadRef,
    onSelectNode: handleSelectNode, onHoverNode: handleHoverNode,
    onOpenMastery: setMasteryPopoverCluster, onSwitchTab: handleSwitchTab,
  });

  const selectedMasterySlot = masteryPopoverCluster !== null
    ? (daoState?.masteries.find((m) => m.cluster_id === masteryPopoverCluster) ?? null) : null;
  const selectedWayNode = activeWay?.nodes.find((n) => n.id === selectedWayNodeId) ?? null;
  const canRespecSelected = selectedNodeId !== null && selectedNodeId !== daoState?.start_id && openSet.has(selectedNodeId);

  const stepSearchMatch = (delta: number): void => {
    const list = filterResult.orderedMatches;
    if (list.length === 0) return;
    const next = (matchCursor + delta + list.length) % list.length;
    setMatchCursor(next);
    const id = list[next];
    if (id !== undefined) { sceneRef.current?.focusNode(id, Math.max(cameraInfo?.scale ?? 18, 22)); setSelectedNodeId(id); }
  };

  const handleStart = (startId: number) => void runCommand({ kind: "dao_choose_start", start_id: startId }).then((ok) => { if (ok) sceneRef.current?.focusNode(startId, DEFAULT_OPEN_SCALE); });
  const handleAllocate = () => {
    const plan = plannedRoute.slice();
    void runCommand({ kind: "dao_allocate_plan", node_ids: plan }).then((ok) => {
      if (!ok) return;
      // Allocation & respec SFX are owned by DaoDoScene (triggerAwakening / setStateOverlay) to avoid double-play.
      const lastId = plan[plan.length - 1];
      if (lastId !== undefined) sceneRef.current?.triggerAwakening(lastId, plan);
      setPlannedRoute([]);
    });
  };
  const handleRespec = () => {
    if (selectedNodeId === null) return;
    void runCommand({ kind: "dao_respec_subtree", root_node_id: selectedNodeId, pay_with_pill: payWithPill }).then((ok) => {
      if (ok) { setSelectedNodeId(null); setPlannedRoute([]); }
    });
  };
  const runBenchmark = useCallback(() => {
    const b = bundleRef.current; if (b === null || benchBusy || readOnly) return;
    if (benchBusyRef.current) return;
    benchBusyRef.current = true;
    setSeedsOpen(false); setBenchOpen(true); setBenchBusy(true); setBenchProgress(0); setBenchResult(null); benchCancelRef.current = false;
    const wireLocale = readDaoWireLocale(locale);
    void fetchBenchmarkOpponentIds(b.client, playerPersonId, wireLocale)
      .then((opponents) =>
        runLiveDaoBenchmark(b.client, BENCHMARK_SAMPLE_COUNT, (done) => setBenchProgress(done), () => benchCancelRef.current, opponents, wireLocale),
      )
      .then(
        (res) => { benchBusyRef.current = false; setBenchResult(res); setBenchBusy(false); },
        (err: unknown) => { benchBusyRef.current = false; setBenchResult({ ok: false, samples: 0, failedBouts: 0, errorMessage: formatDaoErr(err, locale), overall: null }); setBenchBusy(false); },
      );
  }, [benchBusy, locale, playerPersonId, readOnly]);
  const uiBusy = busy || wayLoading;
  const toggleSeeds = useCallback(() => {
    setSeedsOpen((prev) => { if (!prev) { setBenchOpen(false); const b = bundleRef.current; if (b !== null) void fetchDaoSeedPurities(b.client, subjectPersonId).then(setSeedPurities); } return !prev; });
  }, [subjectPersonId]);

  return (
    <div className="dao-root" data-testid="dao-do-screen">
      <DaoDoToolbar
        activeTab={activeTab} daoState={daoState} topology={bundle?.topology ?? null} errorMsg={errorMsg} busy={uiBusy} readOnly={readOnly}
        searchInputRef={searchInputRef} kindFilter={kindFilter} elementFilter={elementFilter}
        hasActiveFilter={filterResult.matchIds !== null} matchCount={filterResult.orderedMatches.length}
        masteryMode={masteryMode} masteryCount={daoState?.masteries.length ?? 0}
        masteryActiveCount={activeMasteryClusters.size} plannedCount={plannedRoute.length}
        canRespecSelected={canRespecSelected} payWithPill={payWithPill}
        seedsOpen={seedsOpen} benchmarkBusy={benchBusy} rootElements={rootElements}
        onToggleSeeds={toggleSeeds} onRunBenchmark={runBenchmark} onSwitchTab={handleSwitchTab}
        onSearchChange={(folded) => { setFoldedQuery(folded); setMatchCursor(0); }}
        onStepMatch={stepSearchMatch} onSetKindFilter={setKindFilter} onSetElementFilter={setElementFilter}
        onToggleMasteryMode={() => setMasteryMode((v) => !v)}
        onOpenMasteryPopover={() => setMasteryPopoverCluster(daoState?.masteries[0]?.cluster_id ?? bundle?.topology.cluster_ids[0] ?? 1)}
        onSelectStart={handleStart} onClearPlan={() => { setPlannedRoute([]); setStatusMsg(""); }}
        onAllocatePlan={handleAllocate} onRespecSelected={handleRespec} onTogglePill={setPayWithPill}
      />

      <div className="dao-body">
        <div className="dao-canvas-stage" ref={stageRef} data-testid="dao-canvas-stage">
          <DaoDoCanvasHud
            activeTab={activeTab} activePayload={activePayload} bundle={bundle} viewportRect={viewportRect}
            openSet={openSet} plannedIds={plannedRoute} selectedNodeId={selectedNodeId}
            canRespecSelected={canRespecSelected} busy={uiBusy} readOnly={readOnly}
            statusMsg={statusMsg} loadingMsg={loadingMsg} labelPoolRefs={labelPoolRefs} sceneRef={sceneRef}
            onAllocatePlan={handleAllocate} onRespecSelected={handleRespec}
            onCloseInspector={() => { setSelectedNodeId(null); setPlannedRoute([]); }}
          />

          <DaoDoStageOverlays
            activeTab={activeTab} bundle={bundle} daoState={daoState}
            masteryPopoverCluster={masteryPopoverCluster} selectedMasterySlot={selectedMasterySlot}
            busy={uiBusy} readOnly={readOnly} locale={locale} seedsOpen={seedsOpen}
            seedPurities={seedPurities} benchOpen={benchOpen} benchBusy={benchBusy}
            benchProgress={benchProgress} benchResult={benchResult} onRunCommand={runCommand}
            onCloseMastery={() => setMasteryPopoverCluster(null)}
            onPickSeedElement={(elem) => { setActiveTab("dao_do"); setElementFilter(elem === "hon_don" ? "chaos" : elem); }}
            onCloseSeeds={() => setSeedsOpen(false)} onRerunBenchmark={runBenchmark}
            onCancelBenchmark={() => { benchCancelRef.current = true; }}
            onCloseBenchmark={() => { benchCancelRef.current = true; setBenchOpen(false); }}
          />
        </div>

        <DaoDoTabPanels
          activeTab={activeTab} daoState={daoState} bundle={bundle} activeWay={activeWay}
          selectedWayNode={selectedWayNode} glimpseModalOpen={glimpseModalOpen}
          glimpseModalSlot={glimpseModalSlot} hasPendingGlimpse={hasPendingGlimpse}
          payWithPill={payWithPill} busy={uiBusy} readOnly={readOnly}
          onLoadWay={(wid) => void loadWay(wid)}
          onConfirmUnlock={handleConfirmUnlock}
          onOpenGlimpseModal={(slot) => { setGlimpseModalSlot(slot ?? null); setGlimpseModalOpen(true); }}
          onCloseGlimpseModal={() => setGlimpseModalOpen(false)}
          onRunCommand={runCommand} onTogglePill={setPayWithPill}
        />
      </div>

      <TooltipLayer
        chain={tooltipChainRef.current} version={tooltipVersion} anchor={tooltipAnchor} l10n={l10n}
        onPointerLevelChange={tooltipHandlers.onPointerLevelChange}
        onPressWord={tooltipHandlers.onPressWord}
        onLevelClick={tooltipHandlers.onLevelClick}
        onCloseTop={() => { tooltipChainRef.current.closeTop(); syncTooltipVersion(); }}
        onCloseAll={resetTooltips}
        onOpenWiki={(slug) => navigateToWindow("wiki", slug)}
      />
    </div>
  );
}
