/**
 * Full-screen Dao Do (8,066 nodes / 8,933 edges) + Side-Trees + 301-Way orchestrator.
 *
 * Mounts `DaoDoScene` onto the single persistent `WebGLHost` (zero extra WebGL contexts,
 * opens zoomed onto the glowing Start Vortex, on-demand rendering with 0 idle frames,
 * `<= 60` pooled DOM notable labels).
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { DaoDoView, DaoWayGraphView, TooltipView } from "@ttd/bridge-types";
import { DaoDoScene, MAX_PROJECTED_LABELS } from "../../../render/dao_do/dao_scene.js";
import { computeShortestPath } from "../../../render/dao_do/grid_picker.js";
import {
  DEFAULT_OPEN_SCALE,
  NODE_KIND_KEYSTONE,
  NODE_KIND_START,
  type DaoCameraState,
  type DaoPickResult,
  type GraphScenePayload,
  type ProjectedNodeLabel,
  type WorldRect,
} from "../../../render/dao_do/types.js";
import { buildMainGraphPayload, buildWayGraphPayload } from "../../../render/dao_do/way_graph.js";
import { ResourceScope } from "../../../render/resource_scope.js";
import { useWebGLHost } from "../../shell/ShellWindowHosts.js";
import { TooltipLayer } from "../../tooltip/TooltipLayer.js";
import { TooltipChain } from "../../tooltip/tooltip_chain.js";
import { useWindowLocale } from "../../components/window_runtime.js";
import { DaoDoMinimap } from "./DaoDoMinimap.js";
import {
  BENCHMARK_SAMPLE_COUNT,
  DaoDoBenchmarkPanel,
  DaoDoBuildSeedsPanel,
  fetchDaoSeedPurities,
  runLiveDaoBenchmark,
  type DaoBenchmarkResult,
} from "./DaoDoSeedsBenchmarkPanel.js";
import { DaoDoToolbar, type DaoTabId } from "./DaoDoToolbar.js";
import { MasteryPopover } from "./MasteryPopover.js";
import { SideTreePanel } from "./SideTreePanel.js";
import { WayGlimpseModal } from "./WayGlimpseModal.js";
import { WayPanel } from "./WayPanel.js";
import {
  bootstrapDaoSession, fetchDaoState, fetchWayGraph, sendDaoCommand,
  type DaoBootstrapBundle, type DaoCommandPayload,
} from "./dao_data_client.js";
import {
  buildDaoNodeTooltip, buildWayNodeTooltip, computeFilteredMatches, type DaoKindFilter,
} from "./dao_filters.js";
import { useDaoTestControls } from "./use_dao_test_controls.js";
import "./dao_do.css";

const DEFAULT_RECT: WorldRect = { minX: -200, maxX: 200, minY: -200, maxY: 200 };

export function DaoDoScreen() {
  const webglHost = useWebGLHost();
  const stageRef = useRef<HTMLDivElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const sceneRef = useRef<DaoDoScene | null>(null);
  const bundleRef = useRef<DaoBootstrapBundle | null>(null);
  const mainPayloadRef = useRef<GraphScenePayload | null>(null);
  const wayPayloadRef = useRef<GraphScenePayload | null>(null);
  const labelPoolRefs = useRef<Array<HTMLDivElement | null>>([]);
  const tooltipChainRef = useRef<TooltipChain<TooltipView>>(new TooltipChain<TooltipView>());
  const benchCancelRef = useRef(false);
  const locale = useWindowLocale();

  const [bundle, setBundle] = useState<DaoBootstrapBundle | null>(null);
  const [daoState, setDaoState] = useState<DaoDoView | null>(null);
  const [activeTab, setActiveTab] = useState<DaoTabId>("dao_do");
  const [loadingMsg, setLoadingMsg] = useState("Initializing Dao Do...");
  const [atlasPending, setAtlasPending] = useState(true);
  const [errorMsg, setErrorMsg] = useState<string | null>(null);
  const [statusMsg, setStatusMsg] = useState("");
  const [busy, setBusy] = useState(false);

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
  const [viewportRect, setViewportRect] = useState<WorldRect>(DEFAULT_RECT);
  const [cameraInfo, setCameraInfo] = useState<DaoCameraState | null>(null);
  const [tooltipVersion, setTooltipVersion] = useState(0);
  const [tooltipAnchor, setTooltipAnchor] = useState({ x: 320, y: 120 });
  const [seedsOpen, setSeedsOpen] = useState(false);
  const [seedPurities, setSeedPurities] = useState<Record<string, number>>({});
  const [benchOpen, setBenchOpen] = useState(false);
  const [benchBusy, setBenchBusy] = useState(false);
  const [benchProgress, setBenchProgress] = useState(0);
  const [benchResult, setBenchResult] = useState<DaoBenchmarkResult | null>(null);

  const applyProjectedLabels = useCallback((labels: readonly ProjectedNodeLabel[]) => {
    for (let i = 0; i < MAX_PROJECTED_LABELS; i += 1) {
      const el = labelPoolRefs.current[i];
      if (el === null || el === undefined) continue;
      const item = labels[i];
      if (item === undefined) { el.style.display = "none"; continue; }
      el.style.display = "block";
      el.style.transform = `translate(${item.screenX + 10}px, ${item.screenY - 9}px)`;
      el.textContent = item.text;
      el.className = "dao-node-label";
      if (item.isSelected) el.className += " dao-node-label-selected";
      else if (item.isMatch) el.className += " dao-node-label-match";
      else if (item.kindCode === NODE_KIND_START) el.className += " dao-node-label-start";
      else if (item.kindCode === NODE_KIND_KEYSTONE) el.className += " dao-node-label-keystone";
    }
  }, []);

  useEffect(() => {
    let cancelled = false;
    void bootstrapDaoSession((msg) => { if (!cancelled) setLoadingMsg(msg); }).then(
      (loaded) => {
        if (cancelled) { void loaded.client.dispose(); return; }
        const statHints = new Map<number, string>();
        for (const [id, meta] of loaded.catalogs.nodeMetaById) {
          const firstStat = meta.statKeys[0];
          if (firstStat !== undefined) statHints.set(id, firstStat);
        }
        mainPayloadRef.current = buildMainGraphPayload(
          loaded.topology,
          loaded.catalogs.edgeStyles,
          statHints,
        );
        bundleRef.current = loaded;
        setBundle(loaded);
        setDaoState(loaded.state);
        setLoadingMsg("Loading painted Dao Do medallions...");
      },
      (err: unknown) => {
        if (!cancelled) { setErrorMsg(err instanceof Error ? err.message : String(err)); setLoadingMsg(""); }
      },
    );
    return () => {
      cancelled = true;
      const b = bundleRef.current;
      bundleRef.current = null;
      if (b !== null) void b.client.dispose();
    };
  }, []);

  // Bind Ctrl+F cleanly to focus the Dao Do search input.
  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const input = searchInputRef.current;
        if (input !== null) {
          ev.preventDefault();
          input.focus();
          input.select();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const activePayload = activeTab === "the_way" ? wayPayloadRef.current : mainPayloadRef.current;
  const filterResult = useMemo(() => {
    if (bundle === null || mainPayloadRef.current === null || activeTab !== "dao_do") {
      return { matchIds: null, orderedMatches: [] as number[] };
    }
    return computeFilteredMatches(mainPayloadRef.current, bundle.catalogs, foldedQuery, kindFilter, elementFilter);
  }, [activeTab, bundle, elementFilter, foldedQuery, kindFilter]);

  const openSet = useMemo(() => (
    activeTab === "the_way" && activeWay !== null
      ? new Set<number>([activeWay.start_id, ...activeWay.open_nodes])
      : new Set<number>(daoState?.open_nodes ?? [])
  ), [activeTab, activeWay, daoState?.open_nodes]);

  const activeMasteryClusters = useMemo(() => {
    const s = new Set<number>();
    for (const m of daoState?.masteries ?? []) if (m.active_mastery_id !== null) s.add(m.cluster_id);
    return s;
  }, [daoState?.masteries]);

  const unlockedMasteryClusters = useMemo(() => {
    const s = new Set<number>();
    for (const m of daoState?.masteries ?? []) if (m.open_nodes_in_cluster > 0) s.add(m.cluster_id);
    return s;
  }, [daoState?.masteries]);

  const masteryGroupsByCluster = useMemo(() => {
    const map = new Map<number, string>();
    for (const m of daoState?.masteries ?? []) map.set(m.cluster_id, m.group_id);
    return map;
  }, [daoState?.masteries]);

  const openNodeTooltip = useCallback((rawId: number, sx: number, sy: number, lockCard: boolean) => {
    const b = bundleRef.current;
    if (b === null || sceneRef.current === null) return;
    let tip: TooltipView | null = null;
    if (activeTab === "the_way" && activeWay !== null) {
      const nd = activeWay.nodes.find((n) => n.id === rawId);
      if (nd !== undefined) tip = buildWayNodeTooltip(activeWay.name, nd);
    } else if (mainPayloadRef.current !== null) {
      const isOpen = openSet.has(rawId);
      const route = isOpen ? [] : computeShortestPath(mainPayloadRef.current, openSet, rawId, daoState?.chaos_gate_open ?? false);
      tip = buildDaoNodeTooltip(mainPayloadRef.current, b.catalogs, rawId, isOpen, plannedRoute.includes(rawId), route.length);
    }
    if (tip === null) return;
    setTooltipAnchor({ x: sx, y: sy });
    tooltipChainRef.current.openKeyboard(tip.key, tip);
    const lvl0 = tooltipChainRef.current.levels[0];
    if (!lockCard && lvl0 !== undefined) lvl0.locked = false;
    setTooltipVersion(tooltipChainRef.current.version);
  }, [activeTab, activeWay, daoState?.chaos_gate_open, openSet, plannedRoute]);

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
        setStatusMsg(path.length > 0 ? `Preview path: ${path.length} step(s) to #${rawId}` : `Node #${rawId} unreachable from open graph`);
      } else {
        setPlannedRoute([]); setStatusMsg(`Selected open node #${rawId}`);
      }
    }
    openNodeTooltip(rawId, sx, sy, true);
  }, [activeTab, daoState?.chaos_gate_open, openNodeTooltip, openSet]);

  const handleHoverNode = useCallback((rawId: number, sx: number, sy: number) => {
    setHoverNodeId(rawId); openNodeTooltip(rawId, sx, sy, false);
  }, [openNodeTooltip]);

  const handlersRef = useRef({
    onHover: (_p: DaoPickResult, _x: number, _y: number) => {},
    onClick: (_p: DaoPickResult, _x: number, _y: number) => {},
  });
  handlersRef.current = {
    onHover: (pick, sx, sy) => {
      setHoverNodeId(pick.nodeRawId);
      setHoveredClusterId(pick.clusterId);
      if (pick.nodeRawId !== null) openNodeTooltip(pick.nodeRawId, sx, sy, false);
      else if (tooltipChainRef.current.isOpen() && !tooltipChainRef.current.isLocked()) {
        tooltipChainRef.current.closeAll(); setTooltipVersion(tooltipChainRef.current.version);
      }
    },
    onClick: (pick, sx, sy) => {
      if (pick.nodeRawId !== null) handleSelectNode(pick.nodeRawId, sx, sy);
      else if (pick.clusterId !== null && activeTab === "dao_do") setMasteryPopoverCluster(pick.clusterId);
      else { setSelectedNodeId(null); tooltipChainRef.current.closeAll(); setTooltipVersion(tooltipChainRef.current.version); }
    },
  };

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
    scene.bindCanvasEvents(webglHost.canvas, eventScope);
    webglHost.mountScene(scene);
    return () => {
      eventScope.dispose();
      webglHost.unmountScene();
      sceneRef.current = null;
      if (prevParent !== null && prevParent.isConnected) webglHost.attach(prevParent);
      window.__ttdMapControls?.mountMap();
    };
  }, [applyProjectedLabels, webglHost]);

  const initialStartIdRef = useRef<number | null>(null);
  initialStartIdRef.current = daoState?.start_id ?? null;

  useEffect(() => {
    const scene = sceneRef.current;
    if (scene === null || bundle === null) return;
    scene.setAssetCatalogs(bundle.catalogs.iconsCatalog, bundle.catalogs.haloCatalog, () => {
      setAtlasPending(false);
      setLoadingMsg("");
    });
  }, [bundle]);

  useEffect(() => {
    const scene = sceneRef.current;
    if (scene === null || bundle === null) return;
    if (activeTab === "dao_do" && mainPayloadRef.current !== null) {
      scene.setGraphPayload(mainPayloadRef.current, true, initialStartIdRef.current);
    } else if (activeTab === "the_way" && wayPayloadRef.current !== null) {
      scene.setGraphPayload(wayPayloadRef.current, true);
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
    scene.setStateOverlay({
      openIds: openSet,
      startId: activeTab === "the_way" ? (activeWay?.start_id ?? null) : (daoState?.start_id ?? null),
      plannedIds: new Set<number>(activeTab === "dao_do" ? plannedRoute : []),
      routeIds: activeTab === "dao_do" ? plannedRoute : [],
      matchIds: filterResult.matchIds,
      filterActive: filterResult.matchIds !== null,
      hoverRawId: hoverNodeId,
      selectedRawId: selectedNodeId,
      chaosGateOpen: daoState?.chaos_gate_open ?? false,
      activeMasteryClusters,
      unlockedMasteryClusters,
      masteryGroupsByCluster,
      hoveredClusterId,
      reducedMotion: false,
      colorblind: false,
      masteryMode,
    });
  }, [
    activeMasteryClusters, activePayload, activeTab, activeWay?.start_id, daoState?.chaos_gate_open,
    daoState?.start_id, filterResult.matchIds, hoverNodeId, hoveredClusterId, masteryGroupsByCluster,
    masteryMode, openSet, plannedRoute, selectedNodeId, unlockedMasteryClusters,
  ]);

  const loadWay = useCallback(async (wayId: string) => {
    const b = bundleRef.current;
    if (b === null) return;
    setBusy(true); setErrorMsg(null);
    try {
      const way = await fetchWayGraph(b.client, wayId);
      wayPayloadRef.current = buildWayGraphPayload(way);
      setActiveWay(way);
      setSelectedWayNodeId(way.start_id);
      setStatusMsg(`Loaded Way: ${way.name} (${way.nodes.length} nodes / ${way.edges.length} edges)`);
    } catch (err: unknown) {
      setErrorMsg(err instanceof Error ? err.message : String(err));
    } finally { setBusy(false); }
  }, []);

  const handleSwitchTab = useCallback((tab: DaoTabId) => {
    setActiveTab(tab);
    tooltipChainRef.current.closeAll();
    setTooltipVersion(tooltipChainRef.current.version);
    if (tab === "the_way" && activeWay === null) {
      const firstId = daoState?.unlocked_ways[0]?.way_id ?? daoState?.glimpse_offers[0]?.way_id ?? bundleRef.current?.catalogs.ways[0]?.id ?? "am";
      void loadWay(firstId);
    }
  }, [activeWay, daoState?.glimpse_offers, daoState?.unlocked_ways, loadWay]);

  const runCommand = useCallback(async (cmd: DaoCommandPayload, refreshWay = false): Promise<boolean> => {
    const b = bundleRef.current;
    if (b === null) return false;
    setBusy(true); setErrorMsg(null);
    try {
      const msg = await sendDaoCommand(b.client, cmd);
      setDaoState(await fetchDaoState(b.client));
      setStatusMsg(msg);
      if (refreshWay && activeWay !== null) {
        const updatedWay = await fetchWayGraph(b.client, activeWay.way_id);
        wayPayloadRef.current = buildWayGraphPayload(updatedWay);
        setActiveWay(updatedWay);
      }
      return true;
    } catch (err: unknown) {
      setErrorMsg(err instanceof Error ? err.message : String(err));
      return false;
    } finally { setBusy(false); }
  }, [activeWay]);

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
  const handleAllocate = () => { const plan = plannedRoute.slice(); void runCommand({ kind: "dao_allocate_plan", node_ids: plan }).then((ok) => { if (ok) { const lastId = plan[plan.length - 1]; if (lastId !== undefined) sceneRef.current?.triggerAwakening(lastId); setPlannedRoute([]); } }); };
  const handleRespec = () => { if (selectedNodeId !== null) void runCommand({ kind: "dao_respec_subtree", root_node_id: selectedNodeId, pay_with_pill: payWithPill }); };
  const runBenchmark = useCallback(() => {
    const b = bundleRef.current; if (b === null || benchBusy) return;
    setSeedsOpen(false); setBenchOpen(true); setBenchBusy(true); setBenchProgress(0); setBenchResult(null); benchCancelRef.current = false;
    void runLiveDaoBenchmark(b.client, BENCHMARK_SAMPLE_COUNT, (done) => setBenchProgress(done), () => benchCancelRef.current).then(
      (res) => { setBenchResult(res); setBenchBusy(false); },
      (err: unknown) => { setBenchResult({ ok: false, samples: 0, errorMessage: err instanceof Error ? err.message : String(err), overall: null }); setBenchBusy(false); },
    );
  }, [benchBusy]);
  const toggleSeeds = useCallback(() => {
    setSeedsOpen((prev) => { if (!prev) { setBenchOpen(false); const b = bundleRef.current; if (b !== null) void fetchDaoSeedPurities(b.client).then(setSeedPurities); } return !prev; });
  }, []);

  return (
    <div className="dao-root" data-testid="dao-do-screen">
      <DaoDoToolbar
        activeTab={activeTab} daoState={daoState} errorMsg={errorMsg} busy={busy}
        searchInputRef={searchInputRef} kindFilter={kindFilter} elementFilter={elementFilter}
        hasActiveFilter={filterResult.matchIds !== null} matchCount={filterResult.orderedMatches.length}
        masteryMode={masteryMode} masteryCount={daoState?.masteries.length ?? 0}
        masteryActiveCount={activeMasteryClusters.size} plannedCount={plannedRoute.length}
        canRespecSelected={canRespecSelected} payWithPill={payWithPill}
        seedsOpen={seedsOpen} benchmarkBusy={benchBusy}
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
          <div className="dao-labels-layer" aria-hidden="true">
            {Array.from({ length: MAX_PROJECTED_LABELS }, (_, idx) => (
              <div key={idx} ref={(el) => { labelPoolRefs.current[idx] = el; }} className="dao-node-label" style={{ display: "none" }} />
            ))}
          </div>

          {activeTab !== "side_trees" && (
            <div className="dao-zoom-pill" data-testid="dao-zoom-controls">
              <button
                type="button"
                className="ttd-btn ttd-btn-compact dao-zoom-step-btn"
                data-testid="btn-dao-zoom-out"
                aria-label="Zoom out"
                onClick={() => sceneRef.current?.zoomStep(1 / 1.28)}
              >
                −
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact dao-zoom-step-btn"
                data-testid="btn-dao-zoom-in"
                aria-label="Zoom in"
                onClick={() => sceneRef.current?.zoomStep(1.28)}
              >
                +
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact dao-zoom-label-btn"
                data-testid="btn-dao-fit"
                onClick={() => sceneRef.current?.fitView()}
              >
                Whole tree
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact dao-zoom-label-btn"
                data-testid="btn-dao-my-marks"
                onClick={() => sceneRef.current?.focusMyMarks(openSet, DEFAULT_OPEN_SCALE)}
              >
                My marks
              </button>
            </div>
          )}

          {statusMsg.length > 0 && activeTab !== "side_trees" && (
            <div className="dao-status-bar" data-testid="dao-status-bar">
              {statusMsg}
            </div>
          )}

          {activeTab !== "side_trees" && (
            <DaoDoMinimap
              payload={activePayload} viewportRect={viewportRect} openIds={openSet}
              onJumpWorld={(wx, wy) => sceneRef.current?.focusWorld(wx, wy)}
            />
          )}

          {masteryPopoverCluster !== null && bundle !== null && activeTab === "dao_do" && (
            <MasteryPopover
              clusterId={masteryPopoverCluster} catalogs={bundle.catalogs} slot={selectedMasterySlot}
              allMasteries={daoState?.masteries ?? []} busy={busy}
              onApply={(cid, mid) => void runCommand({ kind: "dao_apply_mastery", cluster_id: cid, mastery_id: mid })}
              onUnallocate={(cid) => void runCommand({ kind: "dao_unallocate_mastery", cluster_id: cid })}
              onClose={() => setMasteryPopoverCluster(null)}
            />
          )}

          {seedsOpen && (
            <DaoDoBuildSeedsPanel
              purities={seedPurities} locale={locale}
              onPickElement={(elem) => { setActiveTab("dao_do"); setElementFilter(elem === "hon_don" ? "all" : elem); }}
              onClose={() => setSeedsOpen(false)}
            />
          )}

          {benchOpen && (
            <DaoDoBenchmarkPanel
              running={benchBusy} progress={benchProgress} total={BENCHMARK_SAMPLE_COUNT}
              result={benchResult} locale={locale}
              onRerun={runBenchmark}
              onCancel={() => { benchCancelRef.current = true; }}
              onClose={() => { benchCancelRef.current = true; setBenchOpen(false); }}
            />
          )}
        </div>

        {activeTab === "the_way" && daoState !== null && bundle !== null && (
          <WayPanel
            state={daoState} waysCatalog={bundle.catalogs.ways} activeWay={activeWay}
            selectedWayNode={selectedWayNode} payWithPill={payWithPill} busy={busy}
            onSelectWay={(wid) => void loadWay(wid)}
            onGlimpse={(slot) => void runCommand({ kind: "way_glimpse", slot_index: slot }, true)}
            onOpenGlimpseModal={(slot) => { setGlimpseModalSlot(slot ?? null); setGlimpseModalOpen(true); }}
            onApplyNode={(wid, nid) => void runCommand({ kind: "way_apply", way_id: wid, node_id: nid }, true)}
            onUnallocateNode={(wid, nid) => void runCommand({ kind: "way_unallocate", way_id: wid, node_id: nid, pay_with_pill: payWithPill }, true)}
            onTogglePill={setPayWithPill}
          />
        )}

        {glimpseModalOpen && daoState !== null && bundle !== null && (
          <WayGlimpseModal
            offers={daoState.glimpse_offers}
            waysCatalog={bundle.catalogs.ways}
            activeWay={activeWay}
            initialSlot={glimpseModalSlot}
            unspentPoints={daoState.budget.unspent}
            busy={busy}
            onCommitGlimpse={(slot) => void runCommand({ kind: "way_glimpse", slot_index: slot }, true)}
            onInspectWay={(wid) => void loadWay(wid)}
            onClose={() => setGlimpseModalOpen(false)}
          />
        )}

        {activeTab === "side_trees" && daoState !== null && bundle !== null && (
          <SideTreePanel
            state={daoState} catalog={bundle.catalogs.sideTrees} payWithPill={payWithPill} busy={busy}
            onApply={(tid, nid) => void runCommand({ kind: "side_tree_apply", tree_id: tid, node_id: nid })}
            onUnallocate={(tid, nid) => void runCommand({ kind: "side_tree_unallocate", tree_id: tid, node_id: nid, pay_with_pill: payWithPill })}
            onTogglePill={setPayWithPill}
          />
        )}

        {loadingMsg.length > 0 && (
          <div className="dao-loading-overlay" data-testid="dao-loading">{loadingMsg}</div>
        )}
      </div>

      <TooltipLayer
        chain={tooltipChainRef.current} version={tooltipVersion} anchor={tooltipAnchor}
        onPointerLevelChange={() => {}} onPressWord={() => {}} onLevelClick={() => {}}
        onCloseTop={() => { tooltipChainRef.current.closeTop(); setTooltipVersion(tooltipChainRef.current.version); }}
        onOpenWiki={() => {}}
      />
    </div>
  );
}
