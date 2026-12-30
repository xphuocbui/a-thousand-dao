/**
 * Full-screen Dao Do (8,066 nodes / 8,933 edges) + Side-Trees + 301-Way orchestrator.
 *
 * Mounts `DaoDoScene` onto the single persistent `WebGLHost` (zero extra WebGL contexts,
 * opens zoomed onto the glowing Start Vortex, on-demand rendering with 0 idle frames,
 * `<= 60` pooled DOM notable labels).
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { DaoDoView, DaoWayGraphView, InventoryView, SettingsView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { DaoDoScene } from "../../../render/dao_do/dao_scene.js";
import {
  DEFAULT_OPEN_SCALE,
  type DaoCameraState, type DaoPickResult, type GraphScenePayload,
  type ProjectedNodeLabel, type WorldRect,
} from "../../../render/dao_do/types.js";
import { buildWayGraphPayload } from "../../../render/dao_do/way_graph.js";
import { trUiText } from "../../../l10n/ui_text.js";
import { useWebGLHost } from "../../shell/ShellWindowHosts.js";
import {
  getWindowL10n, useWindowLocale, useWindowQuery, useWindowRuntimeEpoch,
} from "../../components/window_runtime.js";
import type { WindowRouteProps } from "../../shell/window_registry.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import {
  fetchDaoSeedPurities, runLiveDaoBenchmark, type BenchmarkTierMode, type DaoBenchmarkBaseline, type DaoBenchmarkResult,
} from "./DaoDoSeedsBenchmarkPanel.js";
import { DaoDoCanvasHud, DaoDoStageOverlays, DaoDoTabPanels } from "./DaoDoOverlays.js";
import { DaoDoPreflightBar } from "./DaoDoPreflightBar.js";
import { DaoDoToolbar, type DaoTabId } from "./DaoDoToolbar.js";
import { DaoNodeHoverCard } from "./DaoNodeHoverCard.js";
import {
  clearBenchmarkBaseline, defaultSamplesForTierMode, getBenchmarkBaseline,
  pinBenchmarkBaseline, recordBenchmarkRunBaseline,
} from "./dao_benchmark_diff.js";
import { findElementSeedFocusPoint, projectNodeScreenAnchor } from "./dao_card_format.js";
import { DEFAULT_WAY_NODE_COST } from "./dao_catalog_extras.js";
import {
  fetchDaoState, fetchWayGraph, sendDaoCommand,
  type DaoBootstrapBundle, type DaoCommandPayload,
} from "./dao_data_client.js";
import { computeFilteredMatches, type DaoKindFilter, type DaoStatFamily } from "./dao_filters.js";
import {
  applyProjectedLabelsToPool, findDirectionalNeighborNode, formatDaoErr,
  isGlimpseWaitingError, playDaoCommandSfx, readDaoWireLocale, readPendingGlimpse, resolveGlimpsedWayId,
  resolveInitialWayId, resolveWayUnlockStartId,
} from "./dao_screen_helpers.js";
import { clearDaoPlan } from "./dao_plan_store.js";
import { describeWayNodePlan } from "./dao_plan_summary.js";
import { useDaoHoverCard } from "./use_dao_hover_card.js";
import { useDaoLeaveHotkey } from "./use_dao_leave_guard.js";
import { commitDaoPlanTab, useDaoPlans, type RunDaoCommands } from "./use_dao_plans.js";
import { useDaoScene } from "./use_dao_scene.js";
import { computeDaoReadOnly, useDaoSession } from "./use_dao_session.js";
import { useDaoTestControls } from "./use_dao_test_controls.js";
import "./dao_do.css";
import "./dao_subviews.css";

const DEFAULT_RECT: WorldRect = { minX: -200, maxX: 200, minY: -200, maxY: 200 };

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
  const benchCancelRef = useRef(false);
  const benchBusyRef = useRef(false);
  const benchReqSeqRef = useRef(0);
  const busyRef = useRef(false);
  const wayLoadEpochRef = useRef(0);
  const toolbarEscUnwindRef = useRef<(() => boolean) | null>(null);
  const deferredWayRef = useRef<string | null>(null); // Way asked for while a command ran; loads when it is done.
  const locale = useWindowLocale();
  const l10n = getWindowL10n();
  const subjectPersonId = (props.subject ?? "").trim() || null;
  const settingsQ = useWindowQuery<SettingsView & { readonly kind: "settings" }>("settings", { kind: "settings" });
  const pillQ = useWindowQuery<InventoryView & { readonly kind: "inventory" }>("dao_respec_pills", { kind: "inventory", filter: null, category: "pill", offset: 0, limit: 200 }, subjectPersonId === null);
  const prefReduced = useEffectiveReducedMotion(settingsQ.data?.reduced_motion);
  const prefColorblind = settingsQ.data?.colorblind ?? false;

  const [bundle, setBundle] = useState<DaoBootstrapBundle | null>(null);
  const [daoState, setDaoState] = useState<DaoDoView | null>(null);
  const respecPills = useMemo(() => {
    if (pillQ.data === undefined || pillQ.data === null) return Math.max(0, daoState?.respec_pills ?? 0);
    return pillQ.data.items.reduce((sum, it) => sum + ((it.template_id === "tay_mach_dan" || it.id.includes("tay_mach_dan")) ? Math.max(0, Math.floor(it.qty)) : 0), 0);
  }, [daoState?.respec_pills, pillQ.data]);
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
  const foldedQueryRef = useRef("");
  const [kindFilter, setKindFilter] = useState<DaoKindFilter>("all");
  const [elementFilter, setElementFilter] = useState("all");
  const [statFamilyFilter, setStatFamilyFilter] = useState<DaoStatFamily>("all");
  const [matchCursor, setMatchCursor] = useState(-1);
  const [masteryMode, setMasteryMode] = useState(false);
  const [payWithPill, setPayWithPill] = useState(false);

  const [selectedNodeId, setSelectedNodeId] = useState<number | null>(null);
  const [masteryPopoverCluster, setMasteryPopoverCluster] = useState<number | null>(null);
  const [armApplyTick, setArmApplyTick] = useState(0);
  const [leaveTick, setLeaveTick] = useState(0);

  const [activeWay, setActiveWay] = useState<DaoWayGraphView | null>(null);
  const [selectedWayNodeId, setSelectedWayNodeId] = useState<number | null>(null);
  const [glimpseModalSlot, setGlimpseModalSlot] = useState<number | null>(null);
  const [glimpseModalOpen, setGlimpseModalOpen] = useState(false);
  const [pendingGlimpseLocal, setPendingGlimpseLocal] = useState(false);
  const [playerPersonId, setPlayerPersonId] = useState<string | null>(null);
  const [viewportRect, setViewportRect] = useState<WorldRect>(DEFAULT_RECT);
  const [cameraInfo, setCameraInfo] = useState<DaoCameraState | null>(null);
  const [seedsOpen, setSeedsOpen] = useState(false);
  const [seedPurities, setSeedPurities] = useState<Record<string, number>>({});
  const [rootElements, setRootElements] = useState<readonly string[]>([]);
  const [benchOpen, setBenchOpen] = useState(false);
  const [benchBusy, setBenchBusy] = useState(false);
  const [benchProgress, setBenchProgress] = useState(0);
  const [benchTierMode, setBenchTierMode] = useState<BenchmarkTierMode>("peer");
  const [benchResult, setBenchResult] = useState<DaoBenchmarkResult | null>(null);
  const [benchBaseline, setBenchBaseline] = useState<DaoBenchmarkBaseline | null>(null);
  const { revision, worldResetEpoch } = useWindowRuntimeEpoch();
  const benchPersonKey = daoState?.person_id ?? subjectPersonId ?? "";
  const benchBuildKey = `${worldResetEpoch}|${revision}|${subjectPersonId ?? ""}|${daoState?.person_id ?? ""}|${(daoState?.open_nodes ?? []).join(",")}|${(daoState?.masteries ?? []).map((m) => `${m.cluster_id}:${m.active_mastery_id ?? ""}`).join(",")}|${(daoState?.unlocked_ways ?? []).map((w) => w.way_id).join(",")}|${(daoState?.side_trees ?? []).map((s) => `${s.tree_id}:${s.points_spent}`).join(",")}`;
  useEffect(() => { benchReqSeqRef.current += 1; benchBusyRef.current = false; setBenchBusy(false); setBenchResult(null); }, [benchBuildKey]);
  useEffect(() => { setBenchBaseline(getBenchmarkBaseline(benchPersonKey, benchTierMode)); }, [benchPersonKey, benchTierMode, worldResetEpoch]);
  const hasPendingGlimpse = readPendingGlimpse(daoState) || pendingGlimpseLocal;
  const activeTabRef = useRef<DaoTabId>(activeTab);
  activeTabRef.current = activeTab;
  const hasOpenOverlayRef = useRef(false);
  hasOpenOverlayRef.current = seedsOpen || benchOpen || glimpseModalOpen || masteryPopoverCluster !== null;
  const readOnly = computeDaoReadOnly(props.locked, subjectPersonId, daoState, playerPersonId);

  const openSet = useMemo(
    () => (activeTab === "the_way" && activeWay !== null ? new Set<number>([activeWay.start_id, ...activeWay.open_nodes]) : new Set<number>(daoState?.open_nodes ?? [])),
    [activeTab, activeWay, daoState?.open_nodes],
  );
  const plans = useDaoPlans({ daoState, readOnly, busyRef, activeWay, bundle, mainPayloadRef, subjectPersonId, locale });
  const { mainRoute, wayRoute, overview, setMainRoute, toggleWayNode } = plans;
  const planItems = overview.byTab[activeTab].items;
  const plannedIds = activeTab === "the_way" ? wayRoute : mainRoute;
  const hoverCard = useDaoHoverCard({
    activeTab, activeWay, daoState, openSet, plannedRoute: mainRoute, plannedWayNodes: wayRoute, selectedWayNodeId,
    subjectPersonId, locale, readOnly, busyRef, bundleRef, mainPayloadRef, wayPayloadRef,
    setSelectedNodeId, setSelectedWayNodeId, setPlannedRoute: setMainRoute, setStatusMsg,
  });
  const { clearHoverCard, handleHoverNode, handleSelectNode } = hoverCard;
  const toggleWayPlanNode = useCallback((nodeId: number) => setStatusMsg(toggleWayNode(nodeId)), [toggleWayNode]);
  /** A click plans on both graphs; Shift+Arrow only moves the selection. */
  const handleClickNode = useCallback((rawId: number, sx: number, sy: number) => {
    handleSelectNode(rawId, sx, sy);
    if (activeTab === "the_way") toggleWayPlanNode(rawId);
  }, [activeTab, handleSelectNode, toggleWayPlanNode]);
  const requestLeave = useCallback(() => { setGlimpseModalOpen(false); setLeaveTick((t) => t + 1); }, []);
  useDaoLeaveHotkey(overview.items > 0, requestLeave, settingsQ.data?.letter_hotkeys);

  const applyProjectedLabels = useCallback((labels: readonly ProjectedNodeLabel[]) => {
    applyProjectedLabelsToPool(labelPoolRefs.current, labels);
  }, []);

  useDaoSession({
    subjectPersonId, locale, searchInputRef, bundleRef, mainPayloadRef, wayPayloadRef,
    lastFramedWayIdRef, benchCancelRef, bundle, masteryPopoverCluster, masteryMode, cardPinned: hoverCard.cardPinned,
    pendingPlanCount: overview.items, onRequestLeave: requestLeave, onWorldReset: clearDaoPlan,
    seedsOpen, benchOpen, glimpseModalOpen, toolbarEscUnwindRef,
    hasGlimpseModalMounted: glimpseModalOpen && daoState !== null && bundle !== null,
    hasMasteryPopoverMounted: masteryPopoverCluster !== null && activeTab === "dao_do" && bundle !== null,
    setMasteryMode, onUnpinCard: clearHoverCard,
    setBundle, setDaoState, setPlayerPersonId,
    setPendingGlimpseLocal, setActiveTab, setActiveWay, setSelectedNodeId, setSelectedWayNodeId,
    setPlannedRoute: setMainRoute, setMasteryPopoverCluster, setSeedsOpen, setBenchOpen,
    setGlimpseModalOpen, setGlimpseModalSlot, setRootElements, setLoadingMsg,
    setErrorMsg, setStatusMsg, onResetTooltips: clearHoverCard,
  });

  const activePayload = activeTab === "the_way" ? wayPayloadRef.current : mainPayloadRef.current;
  const filterResult = useMemo(() => {
    if (bundle === null || activePayload === null || (activeTab !== "dao_do" && activeTab !== "the_way")) {
      return { matchIds: null, orderedMatches: [] as number[] };
    }
    return computeFilteredMatches(activePayload, bundle.catalogs, foldedQuery, kindFilter, elementFilter, statFamilyFilter);
  }, [activePayload, activeTab, bundle, elementFilter, foldedQuery, kindFilter, statFamilyFilter]);

  const activeMasteryClusters = useMemo(() => { const s = new Set<number>(); for (const m of daoState?.masteries ?? []) if (m.active_mastery_id !== null) s.add(m.cluster_id); return s; }, [daoState?.masteries]);
  const masteryGroupsByCluster = useMemo(() => { const map = new Map<number, string>(); for (const m of daoState?.masteries ?? []) map.set(m.cluster_id, m.group_id); return map; }, [daoState?.masteries]);

  const handlersRef = useRef<{
    onHover: (p: DaoPickResult, x: number, y: number) => void;
    onClick: (p: DaoPickResult, x: number, y: number) => void;
    onCenterOpen: () => void; onActivateSelected: () => void; onStepSelection: (dx: number, dy: number) => void;
  }>({ onHover: () => {}, onClick: () => {}, onCenterOpen: () => {}, onActivateSelected: () => {}, onStepSelection: () => {} });
  handlersRef.current = {
    onHover: (pick, sx, sy) => hoverCard.handleHoverPick(pick, sx, sy),
    onClick: (pick, sx, sy) => {
      if (masteryMode && activeTab === "dao_do" && pick.clusterId !== null) setMasteryPopoverCluster(pick.clusterId);
      else if (pick.nodeRawId !== null) handleClickNode(pick.nodeRawId, sx, sy);
      else if (pick.clusterId !== null && activeTab === "dao_do") setMasteryPopoverCluster(pick.clusterId);
      else clearHoverCard();
    },
    onCenterOpen: () => sceneRef.current?.focusMyMarks(openSet, DEFAULT_OPEN_SCALE),
    onActivateSelected: () => {
      if (busyRef.current || readOnly || hoverCard.planSteppedNode(selectedNodeId)) return;
      const canPlanSelected = activeTab === "the_way" && selectedWayNodeId !== null && !openSet.has(selectedWayNodeId) && !wayRoute.includes(selectedWayNodeId);
      if (canPlanSelected) toggleWayPlanNode(selectedWayNodeId);
      else if (planItems > 0) requestApply();
    },
    onStepSelection: (dx, dy) => {
      const payload = activeTab === "the_way" ? wayPayloadRef.current : mainPayloadRef.current;
      const nextId = findDirectionalNeighborNode(payload, activeTab === "the_way" ? (selectedWayNodeId ?? activeWay?.start_id ?? null) : (selectedNodeId ?? daoState?.start_id ?? null), dx, dy);
      if (nextId === null) return;
      hoverCard.handleStepNode(nextId, Math.round((stageRef.current?.clientWidth ?? 960) * 0.5), Math.round((stageRef.current?.clientHeight ?? 600) * 0.45));
      sceneRef.current?.focusNode(nextId, Math.max(cameraInfo?.scale ?? 18, 22));
    },
  };

  const initialStartIdRef = useRef<number | null>(null);
  initialStartIdRef.current = daoState?.start_id ?? null;
  useDaoScene({
    webglHost, stageRef, sceneRef, mainPayloadRef, wayPayloadRef, lastFramedWayIdRef,
    activeTabRef, hasOpenOverlayRef, initialStartIdRef, handlersRef,
    bundle, daoState, activeTab, activeWay, activePayload, atlasPending,
    openSet, plannedIds, hoverRoute: hoverCard.hoverRoute, matchIds: filterResult.matchIds,
    hoverNodeId: hoverCard.hoverNodeId, selectedNodeId, activeMasteryClusters, unlockedMasteryClusters: plans.unlockedClusters,
    masteryGroupsByCluster, hoveredClusterId: hoverCard.hoveredClusterId, prefReduced, prefColorblind, masteryMode,
    applyProjectedLabels, setCameraInfo, setViewportRect, setAtlasPending, setLoadingMsg,
  });

  const loadWay = useCallback(async (wayId: string) => {
    const b = bundleRef.current;
    if (b === null || wayId.length === 0) return;
    if (busyRef.current) { deferredWayRef.current = wayId; return; }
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
  useEffect(() => {
    const wayId = deferredWayRef.current ?? "";
    if (!busy) { deferredWayRef.current = null; void loadWay(wayId); }
  }, [busy, loadWay]);

  const plannedWayId = plans.plan.way?.wayId ?? null;
  const handleSwitchTab = useCallback((tab: DaoTabId) => {
    setActiveTab(tab); setStatusMsg(""); foldedQueryRef.current = ""; setFoldedQuery(""); setMatchCursor(-1);
    if (searchInputRef.current !== null) searchInputRef.current.value = "";
    clearHoverCard();
    if (tab === "the_way" && activeWay === null) {
      const firstId = plannedWayId ?? resolveInitialWayId(daoState, bundleRef.current?.catalogs);
      if (firstId.length > 0) void loadWay(firstId);
      else setStatusMsg(trUiText(locale, "No Dao Way entries available.", "Không có Đại Đạo khả dụng.", "暂无可用大道条目。", l10n));
    }
  }, [activeWay, clearHoverCard, daoState, l10n, loadWay, locale, plannedWayId]);

  const executeCommandLocked = useCallback(async (cmd: DaoCommandPayload, refreshWay: string | null = null): Promise<boolean> => {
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
      playDaoCommandSfx(cmd, newlyUnlocked);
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
        if (cmd.kind === "way_apply" && (cmd.way_id === "decline" || newlyUnlocked)) setGlimpseModalOpen(false);
        if (refreshWay !== null && refreshWay.length > 0) {
          const updatedWay = await fetchWayGraph(b.client, refreshWay, subjectPersonId);
          wayPayloadRef.current = buildWayGraphPayload(updatedWay);
          setActiveWay(updatedWay);
        }
      }
    } catch (refreshErr: unknown) {
      const detail = formatDaoErr(refreshErr, locale);
      setErrorMsg(trUiText(locale, `Saved, but view refresh failed (${detail}). Reopen Dao Do to sync.`, `Đã lưu nhưng làm mới hiển thị thất bại (${detail}). Hãy mở lại Đạo Đồ để đồng bộ.`, `已生效，但刷新视图失败（${detail}）。请重新打开道图同步。`, l10n));
    }
    return true;
  }, [daoState, l10n, locale, readOnly, subjectPersonId]);

  const runCommands = useCallback<RunDaoCommands>(async (cmds, refreshWay, onAccepted) => {
    if (bundleRef.current === null || readOnly || busyRef.current) return 0;
    busyRef.current = true; setBusy(true);
    let done = 0;
    try {
      for (const cmd of cmds) { if (!(await executeCommandLocked(cmd, refreshWay))) break; onAccepted(++done); }
      return done;
    } finally { busyRef.current = false; setBusy(false); }
  }, [executeCommandLocked, readOnly]);
  const runCommand = useCallback(async (cmd: DaoCommandPayload, refreshWay = false): Promise<boolean> => (await runCommands([cmd], refreshWay ? (activeWay?.way_id ?? null) : null, () => undefined)) === 1, [activeWay?.way_id, runCommands]);

  const handleConfirmUnlock = useCallback((wayId: string, startIdHint: number) => {
    const b = bundleRef.current;
    if (b === null || readOnly || busyRef.current) return;
    busyRef.current = true; setBusy(true);
    void (async () => {
      try {
        const { startId, loadedWay } = await resolveWayUnlockStartId(b.client, wayId, startIdHint, activeWay, subjectPersonId);
        if (loadedWay !== null) { wayPayloadRef.current = buildWayGraphPayload(loadedWay); setActiveWay(loadedWay); setSelectedWayNodeId(loadedWay.start_id); }
        await executeCommandLocked({ kind: "way_apply", way_id: wayId, node_id: startId }, wayId);
      } catch (err: unknown) { playUiCue("refusal"); setErrorMsg(formatDaoErr(err, locale)); }
      finally { busyRef.current = false; setBusy(false); }
    })();
  }, [activeWay, executeCommandLocked, locale, readOnly, subjectPersonId]);

  useDaoTestControls({
    webglHost, sceneRef, mainPayloadRef, wayPayloadRef,
    onSelectNode: handleClickNode, onHoverNode: handleHoverNode,
    onOpenMastery: setMasteryPopoverCluster, onSwitchTab: handleSwitchTab,
  });

  const selectedWayNode = activeWay?.nodes.find((n) => n.id === selectedWayNodeId) ?? null;
  const canRespecSelected = activeTab === "dao_do" && selectedNodeId !== null && selectedNodeId !== daoState?.start_id && openSet.has(selectedNodeId);

  const focusSearchMatch = (list: readonly number[], next: number): void => {
    setMatchCursor(next);
    const id = list[next];
    if (id !== undefined) { sceneRef.current?.focusNode(id, Math.max(cameraInfo?.scale ?? 18, 22)); if (activeTab === "the_way") setSelectedWayNodeId(id); else setSelectedNodeId(id); }
  };
  const stepSearchMatch = (delta: number): void => {
    const list = filterResult.orderedMatches;
    if (list.length === 0) return;
    focusSearchMatch(list, matchCursor < 0 ? (delta >= 0 ? 0 : list.length - 1) : (matchCursor + delta + list.length) % list.length);
  };
  const handleSearchSubmit = (folded: string, delta: number): void => {
    if (folded === foldedQueryRef.current) { stepSearchMatch(delta); return; }
    foldedQueryRef.current = folded; setFoldedQuery(folded);
    const list = bundle !== null && activePayload !== null && (activeTab === "dao_do" || activeTab === "the_way")
      ? computeFilteredMatches(activePayload, bundle.catalogs, folded, kindFilter, elementFilter, statFamilyFilter).orderedMatches : [];
    if (list.length === 0) { setMatchCursor(-1); return; }
    focusSearchMatch(list, delta >= 0 ? 0 : list.length - 1);
  };

  const handleStart = (startId: number) => void runCommand({ kind: "dao_choose_start", start_id: startId }).then((ok) => { if (ok) sceneRef.current?.focusNode(startId, DEFAULT_OPEN_SCALE); });
  const requestApply = (): void => setArmApplyTick((t) => t + 1);
  const handleAllocate = () => {
    const route = plans.mainRoute;
    void commitDaoPlanTab(activeTab, plans.plan, runCommands, activeWay?.way_id ?? null).then((ok) => {
      // The player may have changed tabs while the host answered; the awakening belongs to the main map only.
      if (!ok || activeTab !== "dao_do" || activeTabRef.current !== "dao_do") return;
      const lastId = route[route.length - 1];
      if (lastId !== undefined) sceneRef.current?.triggerAwakening(lastId, route);
      clearHoverCard();
    });
  };
  const handleRespec = (targetId?: number, pillOverride?: boolean) => {
    const rid = targetId ?? selectedNodeId;
    if (rid === null) return;
    void runCommand({ kind: "dao_respec_subtree", root_node_id: rid, pay_with_pill: pillOverride ?? payWithPill }).then((ok) => {
      if (ok) { setMainRoute([]); clearHoverCard(); }
    });
  };
  const runBenchmark = useCallback((tierOverride?: BenchmarkTierMode) => {
    const b = bundleRef.current; if (b === null || benchBusy || readOnly) return;
    if (benchBusyRef.current) return;
    const mode = tierOverride ?? benchTierMode;
    const samples = defaultSamplesForTierMode(mode);
    benchBusyRef.current = true;
    const reqSeq = ++benchReqSeqRef.current;
    setSeedsOpen(false); setBenchOpen(true); setBenchBusy(true); setBenchProgress(0); setBenchResult(null); benchCancelRef.current = false;
    const wireLocale = readDaoWireLocale(locale);
    void runLiveDaoBenchmark(b.client, samples, (done) => { if (reqSeq === benchReqSeqRef.current && !benchCancelRef.current) setBenchProgress(done); }, () => benchCancelRef.current || reqSeq !== benchReqSeqRef.current, [], wireLocale, mode)
      .then(
        (res) => {
          if (reqSeq !== benchReqSeqRef.current || benchCancelRef.current) return;
          benchBusyRef.current = false;
          if (res.ok) setBenchBaseline(recordBenchmarkRunBaseline(benchPersonKey, null, res, mode));
          setBenchResult(res); setBenchBusy(false);
        },
        (err: unknown) => { if (reqSeq !== benchReqSeqRef.current || benchCancelRef.current) return; benchBusyRef.current = false; setBenchResult({ ok: false, samples: 0, failedBouts: 0, errorMessage: formatDaoErr(err, locale), overall: null, tierMode: mode }); setBenchBusy(false); },
      );
  }, [benchBusy, benchPersonKey, benchTierMode, locale, readOnly]);
  const uiBusy = busy || wayLoading;
  const toggleSeeds = useCallback(() => {
    setSeedsOpen((prev) => { if (!prev) { setBenchOpen(false); const b = bundleRef.current; if (b !== null) void fetchDaoSeedPurities(b.client, subjectPersonId).then(setSeedPurities); } return !prev; });
  }, [subjectPersonId]);
  const trackedCardAnchor = useMemo(() => {
    if (!hoverCard.cardPinned || cameraInfo === null) return hoverCard.cardAnchor;
    const rawId = activeTab === "the_way" ? selectedWayNodeId : hoverCard.pinnedNodeId;
    return projectNodeScreenAnchor(activePayload, rawId, cameraInfo) ?? hoverCard.cardAnchor;
  }, [activePayload, activeTab, cameraInfo, hoverCard.cardAnchor, hoverCard.cardPinned, hoverCard.pinnedNodeId, selectedWayNodeId]);
  const wayMeta = activeWay !== null ? { wayId: activeWay.way_id, category: activeWay.category, element: activeWay.element ?? null } : null;
  const wayNodeCost = bundle?.catalogs.extras?.wayNodeCost ?? DEFAULT_WAY_NODE_COST;
  const freeRespecTokens = Math.max(0, daoState?.free_respec_tokens ?? 0);

  return (
    <div className="dao-root" data-testid="dao-do-screen">
      <DaoDoToolbar
        activeTab={activeTab} daoState={daoState} topology={bundle?.topology ?? null} catalogs={bundle?.catalogs ?? null} errorMsg={errorMsg} busy={uiBusy} readOnly={readOnly}
        searchInputRef={searchInputRef} kindFilter={kindFilter} elementFilter={elementFilter} statFamilyFilter={statFamilyFilter}
        hasActiveFilter={filterResult.matchIds !== null} matchCount={filterResult.orderedMatches.length}
        masteryMode={masteryMode} masteryCount={daoState?.mastery_budget ?? daoState?.masteries.length ?? 0}
        masteryActiveCount={activeMasteryClusters.size} masteryStagedCount={overview.byTab.dao_do.masteries} masteryNewStagedCount={overview.byTab.dao_do.newMasteries ?? overview.byTab.dao_do.masteries} escUnwindRef={toolbarEscUnwindRef} armApplyTick={armApplyTick} leaveTick={leaveTick}
        plans={overview} canRespecSelected={canRespecSelected} payWithPill={payWithPill}
        seedsOpen={seedsOpen} benchmarkBusy={benchBusy} benchmarkTotal={defaultSamplesForTierMode(benchTierMode)} rootElements={rootElements}
        onToggleSeeds={toggleSeeds} onRunBenchmark={() => runBenchmark()} onSwitchTab={handleSwitchTab}
        onSearchChange={(folded) => { if (folded !== foldedQueryRef.current) { foldedQueryRef.current = folded; setFoldedQuery(folded); setMatchCursor(-1); } }}
        onSearchSubmit={handleSearchSubmit}
        onStepMatch={stepSearchMatch} onSetKindFilter={(k) => { setKindFilter(k); setMatchCursor(-1); }} onSetElementFilter={(e) => { setElementFilter(e); setMatchCursor(-1); }} onSetStatFamilyFilter={(f) => { setStatFamilyFilter(f); setMatchCursor(-1); }}
        onToggleMasteryMode={() => setMasteryMode((v) => !v)}
        onOpenMasteryPopover={() => setMasteryPopoverCluster(daoState?.masteries[0]?.cluster_id ?? bundle?.topology.cluster_ids[0] ?? 1)}
        onSelectStart={handleStart} onClearPlan={() => { plans.clearTab(activeTab); setStatusMsg(""); }} onDiscardAllPlans={plans.clearAll}
        onAllocatePlan={handleAllocate} onRespecSelected={() => handleRespec()} onTogglePill={setPayWithPill}
      />
      <DaoDoPreflightBar subjectPersonId={subjectPersonId} locale={locale} enabled={daoState !== null} />

      <div className="dao-body">
        <div className="dao-canvas-stage" ref={stageRef} data-testid="dao-canvas-stage">
          <DaoDoCanvasHud
            activeTab={activeTab} activePayload={activePayload} viewportRect={viewportRect}
            openSet={openSet} plannedIds={plannedIds} matchIds={filterResult.matchIds}
            statusMsg={masteryPopoverCluster === null ? statusMsg : ""} loadingMsg={loadingMsg} labelPoolRefs={labelPoolRefs} sceneRef={sceneRef}
          />

          {hoverCard.hoverCardMode !== null && (
            <DaoNodeHoverCard
              mode={hoverCard.hoverCardMode} pinned={hoverCard.cardPinned} anchor={trackedCardAnchor}
              stageRef={stageRef} iconsCatalog={bundle?.catalogs.iconsCatalog ?? null} locale={locale}
              readOnly={readOnly} busy={uiBusy} nodeDetail={hoverCard.hoverNodeDetail}
              startNodeId={daoState?.start_id ?? null} plannedRouteCount={overview.byTab.dao_do.items}
              isNodeInPlan={hoverCard.hoverNodeDetail !== null && mainRoute.includes(hoverCard.hoverNodeDetail.node_id)}
              planBlockReason={overview.byTab.dao_do.blockReason}
              wayPlanText={describeWayNodePlan(activeWay, hoverCard.hoverWayNode, wayRoute, hoverCard.hoverRoute, readOnly ? null : daoState, wayNodeCost, locale)}
              masteryDetail={hoverCard.hoverMasteryDetail} masteryMode={masteryMode}
              wayNode={hoverCard.hoverWayNode} wayName={activeWay?.name ?? ""} wayMeta={wayMeta}
              onFocusNode={(nid) => sceneRef.current?.focusNode(nid, DEFAULT_OPEN_SCALE)}
              onAllocatePlan={requestApply} respecPills={respecPills} freeRespecTokens={freeRespecTokens}
              onRespecNode={(nid, usePill) => handleRespec(nid, usePill)} onClose={clearHoverCard}
            />
          )}
          {hoverCard.liveHoverCardMode !== null && (
            <DaoNodeHoverCard
              testId="dao-node-live-hover-card" mode={hoverCard.liveHoverCardMode} pinned={false}
              anchor={hoverCard.liveHoverAnchor} stageRef={stageRef} iconsCatalog={bundle?.catalogs.iconsCatalog ?? null}
              locale={locale} readOnly={readOnly} busy={uiBusy} nodeDetail={hoverCard.liveHoverNodeDetail}
              startNodeId={daoState?.start_id ?? null} plannedRouteCount={overview.byTab.dao_do.items}
              isNodeInPlan={hoverCard.liveHoverNodeDetail !== null && mainRoute.includes(hoverCard.liveHoverNodeDetail.node_id)}
              planBlockReason={overview.byTab.dao_do.blockReason}
              wayPlanText={describeWayNodePlan(activeWay, hoverCard.liveHoverWayNode, wayRoute, hoverCard.hoverRoute, readOnly ? null : daoState, wayNodeCost, locale)}
              masteryDetail={hoverCard.liveHoverMasteryDetail} masteryMode={masteryMode}
              wayNode={hoverCard.liveHoverWayNode} wayName={activeWay?.name ?? ""} wayMeta={wayMeta}
              respecPills={respecPills} freeRespecTokens={freeRespecTokens}
            />
          )}

          <DaoDoStageOverlays
            activeTab={activeTab} bundle={bundle} daoState={daoState}
            masteryPopoverCluster={masteryPopoverCluster} plans={plans}
            busy={uiBusy} readOnly={readOnly} locale={locale} seedsOpen={seedsOpen}
            seedPurities={seedPurities} benchOpen={benchOpen} benchBusy={benchBusy}
            benchProgress={benchProgress} benchTotal={defaultSamplesForTierMode(benchTierMode)}
            benchResult={benchResult} benchTierMode={benchTierMode} benchBaseline={benchBaseline}
            onRunCommand={runCommand} respecPills={respecPills}
            onCloseMastery={() => setMasteryPopoverCluster(null)}
            onPickSeedElement={(elem) => {
              setActiveTab("dao_do");
              setElementFilter(elem === "hon_don" ? "chaos" : elem);
              const pt = findElementSeedFocusPoint(mainPayloadRef.current, elem);
              if (pt !== null) sceneRef.current?.focusWorld(pt.x, pt.y, DEFAULT_OPEN_SCALE * 0.72);
            }}
            onCloseSeeds={() => setSeedsOpen(false)}
            onSelectBenchTierMode={(m) => { setBenchTierMode(m); runBenchmark(m); }}
            onPinBenchBaseline={() => { if (benchResult !== null && benchResult.ok) setBenchBaseline(pinBenchmarkBaseline(benchPersonKey, benchResult, benchTierMode)); }}
            onClearBenchBaseline={() => { clearBenchmarkBaseline(benchPersonKey, benchTierMode); setBenchBaseline(null); }}
            onRerunBenchmark={() => runBenchmark()}
            onCancelBenchmark={() => { benchCancelRef.current = true; benchReqSeqRef.current += 1; benchBusyRef.current = false; setBenchBusy(false); }}
            onCloseBenchmark={() => { benchCancelRef.current = true; benchReqSeqRef.current += 1; benchBusyRef.current = false; setBenchBusy(false); setBenchOpen(false); }}
          />
        </div>

        <DaoDoTabPanels
          activeTab={activeTab} daoState={daoState} bundle={bundle} activeWay={activeWay}
          selectedWayNode={selectedWayNode} glimpseModalOpen={glimpseModalOpen}
          glimpseModalSlot={glimpseModalSlot} hasPendingGlimpse={hasPendingGlimpse}
          payWithPill={payWithPill} respecPills={respecPills} busy={uiBusy} readOnly={readOnly}
          onLoadWay={(wid) => void loadWay(wid)}
          onConfirmUnlock={handleConfirmUnlock}
          onOpenGlimpseModal={(slot) => { setGlimpseModalSlot(slot ?? null); setGlimpseModalOpen(true); }}
          onCloseGlimpseModal={() => setGlimpseModalOpen(false)}
          onRunCommand={runCommand} onTogglePill={setPayWithPill}
          plans={plans} onToggleWayPlanNode={toggleWayPlanNode} onRequestApplyPlan={requestApply}
        />
      </div>
    </div>
  );
}
