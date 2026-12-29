/**
 * Live hover/pinned floating card state, instant frame-0 node preview, sequence-guarded
 * Rust `DaoDoNodeDetail` / `DaoDoClusterMastery` fetching, and hover route preview hook
 * extracted from `DaoDoScreen.tsx` (`<= 600` LOC hygiene).
 */

import { warnBackgroundFailure } from "../../components/mutation_feedback.js";
import { useCallback, useMemo, useRef, useState, type Dispatch, type MutableRefObject, type SetStateAction } from "react";
import type {
  DaoDoClusterMasteryView,
  DaoDoNodeDetailView,
  DaoDoView,
  DaoWayGraphNodeDto,
  DaoWayGraphView,
} from "@ttd/bridge-types";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { computeShortestPath } from "../../../render/dao_do/grid_picker.js";
import {
  NODE_FLAG_GATED,
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_ROAD,
  NODE_KIND_START,
  type DaoPickResult,
  type GraphScenePayload,
} from "../../../render/dao_do/types.js";
import { getWindowL10n } from "../../components/window_runtime.js";
import type { DaoTabId } from "./DaoDoToolbar.js";
import type { DaoHoverCardMode } from "./DaoNodeHoverCard.js";
import {
  fetchDaoClusterMastery,
  fetchDaoNodeDetail,
  type DaoBootstrapBundle,
  type DaoUiCatalogs,
} from "./dao_data_client.js";

function kindCodeToStr(kc: number): string {
  if (kc === NODE_KIND_START) return "start";
  if (kc === NODE_KIND_KEYSTONE) return "keystone";
  if (kc === NODE_KIND_NOTABLE) return "notable";
  return kc === NODE_KIND_ROAD ? "road" : "small";
}

/** Synthesizes an instant frame-0 `DaoDoNodeDetailView` preview before the async WASM worker resolves. */
export function buildInstantNodeDetailPreview(
  payload: GraphScenePayload,
  catalogs: DaoUiCatalogs,
  rawId: number,
  openSet: ReadonlySet<number>,
  plannedIds: ReadonlySet<number>,
  route: readonly number[],
  chaosGateOpen: boolean,
): DaoDoNodeDetailView | null {
  const dense = payload.denseByRaw.get(rawId);
  if (dense === undefined) return null;
  const kc = payload.kindCodes[dense] ?? 0;
  const nodeKind = kindCodeToStr(kc);
  const name = payload.names[dense] ?? "";
  const area = payload.areas[dense] ?? "exact";
  const flags = payload.flags[dense] ?? 0;
  const gated = (flags & NODE_FLAG_GATED) !== 0;
  const open = openSet.has(rawId);
  const planned = !open && plannedIds.has(rawId);
  const meta = catalogs.nodeMetaById.get(rawId);
  const mods = (meta?.mods ?? []).map((m) => ({
    stat: m.stat,
    value: m.value,
    scope: m.scope ? [...m.scope] : [],
  }));
  const grants = meta?.grants
    ? Object.entries(meta.grants)
        .sort(([a], [b]) => a.localeCompare(b))
        .map(([element, amount]) => ({ element, amount }))
    : [];
  const capId = meta?.cap ?? null;
  const capInfo = capId !== null ? catalogs.capabilitiesById.get(capId) : undefined;
  const blockedByGate = !open && !planned && gated && !chaosGateOpen;
  const ok = !open && !planned && !blockedByGate && route.length > 0;
  const reason = open
    ? "already open"
    : planned
      ? "already in the plan"
      : blockedByGate
        ? "the Chaos land opens only to Primordial Chaos or five pure roots"
        : route.length === 0
          ? "no route from your open marks"
          : null;

  return {
    node_id: rawId, name, node_kind: nodeKind, area, gated, gate_open: chaosGateOpen,
    scale: 1.0, mods, grants, effect: meta?.effect ?? null, effect_rule: null,
    closes: meta?.closes ?? null, cap_id: capId, cap_name: capInfo?.name ?? null,
    cap_desc: capInfo?.desc ?? null, cap_suppressed: false, cap_reason: null,
    open, planned, ok, reason, route: [...route], route_cost: route.length,
    route_net_mods: [], route_purity_previews: [], breakthrough_raw_pp: null,
    breakthrough_curved_pp: null, cluster_mastery: null, can_unallocate_leaf: false,
    unallocate_cost_lt: 0, respec_pills: 0, subtree_respec_count: 0,
    subtree_respec_cost_lt: 0, subtree_respec_pills: 0, subtree_orphaned_masteries: 0,
  };
}

export interface UseDaoHoverCardArgs {
  readonly activeTab: DaoTabId;
  readonly activeWay: DaoWayGraphView | null;
  readonly daoState: DaoDoView | null;
  readonly openSet: ReadonlySet<number>;
  readonly plannedRoute: readonly number[];
  readonly selectedWayNodeId: number | null;
  readonly subjectPersonId: string | null;
  readonly locale: SupportedUiLocale;
  readonly bundleRef: MutableRefObject<DaoBootstrapBundle | null>;
  readonly mainPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly wayPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly setSelectedNodeId: Dispatch<SetStateAction<number | null>>;
  readonly setSelectedWayNodeId: Dispatch<SetStateAction<number | null>>;
  readonly setPlannedRoute: Dispatch<SetStateAction<number[]>>;
  readonly setStatusMsg: Dispatch<SetStateAction<string>>;
}

export interface DaoHoverCardController {
  readonly hoverNodeId: number | null;
  readonly hoveredClusterId: number | null;
  readonly hoverRoute: readonly number[];
  readonly cardPinned: boolean;
  readonly cardAnchor: { readonly x: number; readonly y: number };
  readonly hoverNodeDetail: DaoDoNodeDetailView | null;
  readonly hoverMasteryDetail: DaoDoClusterMasteryView | null;
  readonly hoverWayNode: DaoWayGraphNodeDto | null;
  readonly hoverCardMode: DaoHoverCardMode | null;
  readonly clearHoverCard: () => void;
  readonly handleHoverPick: (pick: DaoPickResult, sx: number, sy: number) => void;
  readonly handleHoverNode: (rawId: number, sx: number, sy: number) => void;
  readonly handleSelectNode: (rawId: number, sx: number, sy: number) => void;
  /** Shift+Arrow: moves the focus and its preview card to a mark without editing the planned route. */
  readonly handleStepNode: (rawId: number, sx: number, sy: number) => void;
  /** Enter: plans the mark reached with Shift+Arrow; `false` when there is none left to plan. */
  readonly planSteppedNode: (selectedNodeId: number | null) => boolean;
}

/** Manages live Dao Do / Cluster Mastery / 301-Way hover card data, pinning, and hover route preview. */
export function useDaoHoverCard(args: UseDaoHoverCardArgs): DaoHoverCardController {
  const {
    activeTab, activeWay, daoState, openSet, plannedRoute, selectedWayNodeId,
    subjectPersonId, locale, bundleRef, mainPayloadRef, wayPayloadRef,
    setSelectedNodeId, setSelectedWayNodeId, setPlannedRoute, setStatusMsg,
  } = args;

  const nodeDetailReqSeqRef = useRef(0);
  const masteryReqSeqRef = useRef(0);
  const lastFetchedNodeIdRef = useRef<number | null>(null);
  const lastFetchedClusterIdRef = useRef<number | null>(null);

  const [hoverNodeId, setHoverNodeId] = useState<number | null>(null);
  const [hoveredClusterId, setHoveredClusterId] = useState<number | null>(null);
  const [hoverRoute, setHoverRoute] = useState<number[]>([]);
  const [cardPinned, setCardPinned] = useState(false);
  const [cardAnchor, setCardAnchor] = useState({ x: 320, y: 120 });
  const [hoverNodeDetail, setHoverNodeDetail] = useState<DaoDoNodeDetailView | null>(null);
  const [hoverMasteryDetail, setHoverMasteryDetail] = useState<DaoDoClusterMasteryView | null>(null);
  const cardPinnedRef = useRef(cardPinned);
  cardPinnedRef.current = cardPinned;
  /** Mark reached with Shift+Arrow that Enter would plan; any other hover, selection or clear drops it. */
  const steppedNodeRef = useRef<number | null>(null);

  const clearHoverCard = useCallback(() => {
    steppedNodeRef.current = null;
    nodeDetailReqSeqRef.current += 1;
    masteryReqSeqRef.current += 1;
    lastFetchedNodeIdRef.current = null;
    lastFetchedClusterIdRef.current = null;
    setCardPinned(false);
    setSelectedNodeId(null);
    setHoverNodeId(null);
    setHoveredClusterId(null);
    setHoverNodeDetail(null);
    setHoverMasteryDetail(null);
    setHoverRoute([]);
  }, [setSelectedNodeId]);

  const requestMainNodeDetail = useCallback(
    (rawId: number, pendingForQuery: readonly number[], syncHoverRoute: boolean) => {
      const b = bundleRef.current;
      const mp = mainPayloadRef.current;
      if (b === null || mp === null) return;
      const chaosOpen = daoState?.chaos_gate_open ?? false;
      const plannedSet = new Set<number>(pendingForQuery);
      const instantRoute =
        openSet.has(rawId) || plannedSet.has(rawId)
          ? []
          : computeShortestPath(mp, openSet, rawId, chaosOpen);
      const preview = buildInstantNodeDetailPreview(
        mp, b.catalogs, rawId, openSet, plannedSet, instantRoute, chaosOpen,
      );
      if (preview !== null) setHoverNodeDetail(preview);
      if (syncHoverRoute) setHoverRoute(instantRoute);
      const seq = ++nodeDetailReqSeqRef.current;
      void fetchDaoNodeDetail(b.client, rawId, pendingForQuery, subjectPersonId)
        .then((detail) => {
          if (seq !== nodeDetailReqSeqRef.current) return;
          setHoverNodeDetail(detail);
          if (syncHoverRoute) setHoverRoute(!detail.open && detail.ok ? detail.route : []);
        })
        .catch((err: unknown) => warnBackgroundFailure("dao_node_detail", err));
    },
    [bundleRef, daoState?.chaos_gate_open, mainPayloadRef, openSet, subjectPersonId],
  );

  const requestClusterMasteryCard = useCallback(
    (clusterId: number) => {
      const b = bundleRef.current;
      if (b === null) return;
      const seq = ++masteryReqSeqRef.current;
      void fetchDaoClusterMastery(b.client, clusterId, plannedRoute, subjectPersonId)
        .then((dto) => {
          if (seq !== masteryReqSeqRef.current) return;
          setHoverMasteryDetail(dto.valid ? dto : null);
        })
        .catch((err: unknown) => warnBackgroundFailure("dao_cluster_mastery", err));
    },
    [bundleRef, plannedRoute, subjectPersonId],
  );

  const handleSelectNode = useCallback(
    (rawId: number, sx: number, sy: number) => {
      const l10n = getWindowL10n();
      steppedNodeRef.current = null;
      setCardAnchor({ x: sx, y: sy });
      setCardPinned(true);
      setSelectedNodeId(rawId);
      setHoverMasteryDetail(null);
      lastFetchedClusterIdRef.current = null;
      if (activeTab === "the_way") {
        setSelectedWayNodeId(rawId);
        setHoverRoute([]);
        return;
      }
      let nextPlan: number[] = [...plannedRoute];
      const mp = mainPayloadRef.current;
      if (mp !== null) {
        const planIdx = plannedRoute.indexOf(rawId);
        if (planIdx >= 0) {
          nextPlan = plannedRoute.slice(0, planIdx + 1);
          setPlannedRoute(nextPlan);
          setHoverRoute([]);
          setStatusMsg(trUiText(locale, `Trimmed plan to ${nextPlan.length} step(s)`, `Rút gọn dự kiến còn ${nextPlan.length} bước`, `规划已缩短至 ${nextPlan.length} 步`, l10n));
        } else if (!openSet.has(rawId)) {
          const extendedOpen = new Set<number>(openSet);
          for (const id of plannedRoute) extendedOpen.add(id);
          const path = computeShortestPath(mp, extendedOpen, rawId, daoState?.chaos_gate_open ?? false);
          if (path.length > 0) {
            nextPlan = [...plannedRoute, ...path.filter((id) => !plannedRoute.includes(id))];
            setPlannedRoute(nextPlan);
            setStatusMsg(trUiText(locale, `Planned ${nextPlan.length} step(s) (+${path.length} to #${rawId})`, `Dự kiến ${nextPlan.length} bước (+${path.length} tới #${rawId})`, `已规划 ${nextPlan.length} 步（新增 ${path.length} 步至 #${rawId}）`, l10n));
          } else {
            setStatusMsg(trUiText(locale, `Node #${rawId} unreachable from open graph`, `Nút #${rawId} chưa thể nối từ các nút đã mở`, `节点 #${rawId} 无法从已解锁路径连通`, l10n));
          }
          setHoverRoute([]);
        } else {
          setHoverRoute([]);
          setStatusMsg(trUiText(locale, `Selected open node #${rawId}`, `Đã chọn nút mở #${rawId}`, `已选中已解锁节点 #${rawId}`, l10n));
        }
      }
      lastFetchedNodeIdRef.current = rawId;
      requestMainNodeDetail(rawId, nextPlan, false);
    },
    [activeTab, daoState?.chaos_gate_open, locale, mainPayloadRef, openSet, plannedRoute, requestMainNodeDetail, setPlannedRoute, setSelectedNodeId, setSelectedWayNodeId, setStatusMsg],
  );

  const handleHoverNode = useCallback(
    (rawId: number, sx: number, sy: number) => {
      steppedNodeRef.current = null;
      setCardPinned(false);
      setHoverNodeId(rawId);
      setCardAnchor({ x: sx, y: sy });
      setHoverMasteryDetail(null);
      lastFetchedClusterIdRef.current = null;
      if (activeTab === "dao_do") {
        lastFetchedNodeIdRef.current = rawId;
        requestMainNodeDetail(rawId, plannedRoute, true);
      } else if (activeTab === "the_way" && wayPayloadRef.current !== null) {
        setHoverRoute(openSet.has(rawId) ? [] : computeShortestPath(wayPayloadRef.current, openSet, rawId, false));
      }
    },
    [activeTab, openSet, plannedRoute, requestMainNodeDetail, wayPayloadRef],
  );

  const handleStepNode = useCallback(
    (rawId: number, sx: number, sy: number) => {
      if (activeTab === "the_way") { handleSelectNode(rawId, sx, sy); return; }
      setSelectedNodeId(rawId);
      handleHoverNode(rawId, sx, sy);
      steppedNodeRef.current = rawId;
    },
    [activeTab, handleHoverNode, handleSelectNode, setSelectedNodeId],
  );
  const planSteppedNode = (selectedNodeId: number | null): boolean => {
    const rawId = steppedNodeRef.current;
    if (activeTab !== "dao_do" || rawId === null || rawId !== selectedNodeId) return false;
    steppedNodeRef.current = null;
    if (openSet.has(rawId) || plannedRoute.includes(rawId)) return false;
    handleSelectNode(rawId, cardAnchor.x, cardAnchor.y);
    return true;
  };

  const handleHoverPick = useCallback(
    (pick: DaoPickResult, sx: number, sy: number) => {
      if (pick.nodeRawId !== steppedNodeRef.current) steppedNodeRef.current = null;
      setHoverNodeId(pick.nodeRawId);
      setHoveredClusterId(pick.clusterId);
      if (cardPinnedRef.current) return;
      if (activeTab === "the_way") {
        if (pick.nodeRawId !== null) {
          setCardAnchor({ x: sx, y: sy });
          const wp = wayPayloadRef.current;
          setHoverRoute(wp !== null && !openSet.has(pick.nodeRawId) ? computeShortestPath(wp, openSet, pick.nodeRawId, false) : []);
        } else {
          setHoverRoute([]);
        }
        return;
      }
      if (pick.nodeRawId !== null) {
        setCardAnchor({ x: sx, y: sy });
        setHoverMasteryDetail(null);
        lastFetchedClusterIdRef.current = null;
        if (pick.nodeRawId !== lastFetchedNodeIdRef.current) {
          lastFetchedNodeIdRef.current = pick.nodeRawId;
          requestMainNodeDetail(pick.nodeRawId, plannedRoute, true);
        }
      } else if (pick.clusterId !== null) {
        setCardAnchor({ x: sx, y: sy });
        nodeDetailReqSeqRef.current += 1;
        lastFetchedNodeIdRef.current = null;
        setHoverNodeDetail(null);
        setHoverRoute([]);
        if (pick.clusterId !== lastFetchedClusterIdRef.current) {
          lastFetchedClusterIdRef.current = pick.clusterId;
          requestClusterMasteryCard(pick.clusterId);
        }
      } else {
        nodeDetailReqSeqRef.current += 1;
        masteryReqSeqRef.current += 1;
        lastFetchedNodeIdRef.current = null;
        lastFetchedClusterIdRef.current = null;
        setHoverNodeDetail(null);
        setHoverMasteryDetail(null);
        setHoverRoute([]);
      }
    },
    [activeTab, openSet, plannedRoute, requestClusterMasteryCard, requestMainNodeDetail, wayPayloadRef],
  );

  const hoverWayNode = useMemo(() => {
    if (activeTab !== "the_way" || activeWay === null) return null;
    const targetId = cardPinned ? selectedWayNodeId : hoverNodeId;
    return targetId !== null ? (activeWay.nodes.find((n) => n.id === targetId) ?? null) : null;
  }, [activeTab, activeWay, cardPinned, hoverNodeId, selectedWayNodeId]);

  const hoverCardMode: DaoHoverCardMode | null =
    activeTab === "the_way" && hoverWayNode !== null
      ? "way"
      : activeTab === "dao_do" && hoverNodeDetail !== null
        ? "node"
        : activeTab === "dao_do" && !cardPinned && hoverMasteryDetail !== null && hoverMasteryDetail.valid
          ? "mastery"
          : null;

  return {
    hoverNodeId, hoveredClusterId, hoverRoute, cardPinned, cardAnchor,
    hoverNodeDetail, hoverMasteryDetail, hoverWayNode, hoverCardMode,
    clearHoverCard, handleHoverPick, handleHoverNode, handleSelectNode, handleStepNode, planSteppedNode,
  };
}
