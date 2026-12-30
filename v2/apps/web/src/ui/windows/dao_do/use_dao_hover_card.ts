/**
 * Live hover/pinned floating card state, instant frame-0 node preview, debounced, LRU-cached and sequence-guarded
 * Rust `DaoDoNodeDetail` / `DaoDoClusterMastery` fetching, and hover route preview hook
 * extracted from `DaoDoScreen.tsx` (`<= 600` LOC hygiene).
 */

import { warnBackgroundFailure } from "../../components/mutation_feedback.js";
import { useCallback, useEffect, useMemo, useRef, useState, type Dispatch, type MutableRefObject, type RefObject, type SetStateAction } from "react";
import type {
  DaoDoClusterMasteryView,
  DaoDoNodeDetailView,
  DaoDoView,
  DaoWayGraphNodeDto,
  DaoWayGraphView,
} from "@ttd/bridge-types";
import type { PortGameClient } from "../../../client/port_protocol.js";
import { viewRevisionDeps } from "../../../client/use_view_revisions.js";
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
import { windowRevisionKey } from "../../components/window_channels.js";
import { getWindowL10n } from "../../components/window_runtime.js";
import { registerWorldModuleCacheClearer } from "../../hud/world_cache_registry.js";
import type { DaoTabId } from "./DaoDoToolbar.js";
import type { DaoHoverCardMode } from "./DaoNodeHoverCard.js";
import {
  activeWireLocale,
  fetchDaoClusterMastery,
  fetchDaoNodeDetail,
  getDaoCommandSeq,
  type DaoBootstrapBundle,
  type DaoUiCatalogs,
} from "./dao_data_client.js";
import { localizeClusterMastery, localizeNodeDetail } from "./dao_locale_overlay.js";
import { resolveDaoNodeTitle } from "./dao_card_format.js";
import { computeWayRoute } from "./dao_plan_logic.js";
import { HoverDebouncer, LruCache, objectIdentityId } from "./dao_session_cache.js";

/** Pointer rest time before a hover asks the host, so sweeping across marks sends one request. */
export const DAO_HOVER_DEBOUNCE_MS = 50;
export const DAO_NODE_DETAIL_CACHE_CAPACITY = 128;
const NO_NODES: readonly number[] = [];

/** Host replies as sent (base language), shared by every Dao Do open; bounded and keyed by revision. */
const nodeDetailCache = new LruCache<DaoDoNodeDetailView>(DAO_NODE_DETAIL_CACHE_CAPACITY);
const nodeDetailFlights = new Map<string, Promise<DaoDoNodeDetailView>>();

export function clearDaoNodeDetailCache(): void {
  nodeDetailCache.clear();
  nodeDetailFlights.clear();
}
registerWorldModuleCacheClearer(clearDaoNodeDetailCache);

export function daoNodeDetailCacheSize(): number {
  return nodeDetailCache.size;
}

/** Everything a node detail depends on: host, commands sent, world and sim revision, locale, person, route and node. */
function nodeDetailKey(client: PortGameClient, nodeId: number, pendingNodes: readonly number[], personId: string | null): string {
  const revision = windowRevisionKey(viewRevisionDeps("dao_do_node_detail"));
  return [
    objectIdentityId(client), getDaoCommandSeq(), revision, activeWireLocale(), personId ?? "", pendingNodes.join(","), nodeId,
  ].join("|");
}

/** Fetches one node detail into the cache; a request already on its way for the same key is joined. */
function loadNodeDetail(
  key: string,
  client: PortGameClient,
  nodeId: number,
  pendingNodes: readonly number[],
  personId: string | null,
): Promise<DaoDoNodeDetailView> {
  const existing = nodeDetailFlights.get(key);
  if (existing !== undefined) return existing;
  const flight = fetchDaoNodeDetail(client, nodeId, pendingNodes, personId)
    .then((detail) => {
      // A flight dropped by `clearDaoNodeDetailCache` must not refill the cache of the next world.
      if (nodeDetailFlights.get(key) === flight) nodeDetailCache.set(key, detail);
      return detail;
    })
    .finally(() => { if (nodeDetailFlights.get(key) === flight) nodeDetailFlights.delete(key); });
  nodeDetailFlights.set(key, flight);
  return flight;
}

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
  /** Planned nodes of the Way on screen; a Way route preview starts from them too. */
  readonly plannedWayNodes?: readonly number[];
  readonly selectedWayNodeId: number | null;
  readonly subjectPersonId: string | null;
  readonly locale: SupportedUiLocale;
  readonly readOnly?: boolean;
  /** True while a command runs; the planned route cannot be edited then. */
  readonly busyRef?: RefObject<boolean>;
  readonly bundleRef: MutableRefObject<DaoBootstrapBundle | null>;
  readonly mainPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly wayPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly setSelectedNodeId: Dispatch<SetStateAction<number | null>>;
  readonly setSelectedWayNodeId: Dispatch<SetStateAction<number | null>>;
  readonly setPlannedRoute: Dispatch<SetStateAction<number[]>>;
  readonly setStatusMsg: Dispatch<SetStateAction<string>>;
}

function humanNodeTitle(payload: GraphScenePayload | null, rawId: number, locale: SupportedUiLocale): string {
  const dense = payload?.denseByRaw.get(rawId);
  if (payload === null || dense === undefined) return resolveDaoNodeTitle("", "small", locale);
  return resolveDaoNodeTitle(payload.names[dense], kindCodeToStr(payload.kindCodes[dense] ?? 0), locale);
}

export interface DaoHoverCardController {
  readonly hoverNodeId: number | null;
  readonly hoveredClusterId: number | null;
  readonly hoverRoute: readonly number[];
  readonly cardPinned: boolean;
  readonly pinnedNodeId: number | null;
  readonly cardAnchor: { readonly x: number; readonly y: number };
  readonly hoverNodeDetail: DaoDoNodeDetailView | null;
  readonly hoverMasteryDetail: DaoDoClusterMasteryView | null;
  readonly hoverWayNode: DaoWayGraphNodeDto | null;
  readonly hoverCardMode: DaoHoverCardMode | null;
  /** Secondary live hover preview rendered while another node card is pinned (`T-034`). */
  readonly liveHoverCardMode: DaoHoverCardMode | null;
  readonly liveHoverAnchor: { readonly x: number; readonly y: number };
  readonly liveHoverNodeDetail: DaoDoNodeDetailView | null;
  readonly liveHoverMasteryDetail: DaoDoClusterMasteryView | null;
  readonly liveHoverWayNode: DaoWayGraphNodeDto | null;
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
    activeTab, activeWay, daoState, openSet, plannedRoute, plannedWayNodes = NO_NODES, selectedWayNodeId,
    subjectPersonId, locale, readOnly = false, busyRef, bundleRef, mainPayloadRef, wayPayloadRef,
    setSelectedNodeId, setSelectedWayNodeId, setPlannedRoute, setStatusMsg,
  } = args;

  const previewWayRoute = useCallback((rawId: number): number[] => {
    if (activeWay === null || daoState === null) return [];
    return [...computeWayRoute(activeWay, plannedWayNodes, rawId, daoState).route];
  }, [activeWay, daoState, plannedWayNodes]);

  const nodeDetailReqSeqRef = useRef(0);
  const masteryReqSeqRef = useRef(0);
  const liveNodeReqSeqRef = useRef(0);
  const liveMasteryReqSeqRef = useRef(0);
  const lastFetchedNodeIdRef = useRef<number | null>(null);
  const lastFetchedClusterIdRef = useRef<number | null>(null);
  const lastLiveNodeIdRef = useRef<number | null>(null);
  const lastLiveClusterIdRef = useRef<number | null>(null);

  const [hoverNodeId, setHoverNodeId] = useState<number | null>(null);
  const [hoveredClusterId, setHoveredClusterId] = useState<number | null>(null);
  const [hoverRoute, setHoverRoute] = useState<number[]>([]);
  const [cardPinned, setCardPinned] = useState(false);
  const [pinnedNodeId, setPinnedNodeId] = useState<number | null>(null);
  const [cardAnchor, setCardAnchor] = useState({ x: 320, y: 120 });
  const [hoverNodeDetail, setHoverNodeDetail] = useState<DaoDoNodeDetailView | null>(null);
  const [hoverMasteryDetail, setHoverMasteryDetail] = useState<DaoDoClusterMasteryView | null>(null);
  const [liveHoverAnchor, setLiveHoverAnchor] = useState({ x: 320, y: 120 });
  const [liveHoverNodeDetail, setLiveHoverNodeDetail] = useState<DaoDoNodeDetailView | null>(null);
  const [liveHoverMasteryDetail, setLiveHoverMasteryDetail] = useState<DaoDoClusterMasteryView | null>(null);
  const cardPinnedRef = useRef(cardPinned);
  cardPinnedRef.current = cardPinned;
  const pinnedNodeIdRef = useRef(pinnedNodeId);
  pinnedNodeIdRef.current = pinnedNodeId;
  /** Mark reached with Shift+Arrow that Enter would plan; any other hover, selection or clear drops it. */
  const steppedNodeRef = useRef<number | null>(null);
  /** One timer for marks and clusters: the pointer rests on at most one of them. */
  const [hoverDebounce] = useState(() => new HoverDebouncer(DAO_HOVER_DEBOUNCE_MS));
  // Refs only: this also runs on unmount. The bumped sequences make replies already on their way inert.
  useEffect(() => () => {
    hoverDebounce.cancel();
    nodeDetailReqSeqRef.current += 1;
    masteryReqSeqRef.current += 1;
    liveNodeReqSeqRef.current += 1;
    liveMasteryReqSeqRef.current += 1;
    lastFetchedNodeIdRef.current = null;
    lastFetchedClusterIdRef.current = null;
    lastLiveNodeIdRef.current = null;
    lastLiveClusterIdRef.current = null;
  }, [activeTab, hoverDebounce, locale, subjectPersonId]);
  // A tab or person set from outside (glimpse, deep link) must not keep the previous graph's card and route.
  useEffect(() => {
    setHoverNodeDetail(null);
    setHoverMasteryDetail(null);
    setLiveHoverNodeDetail(null);
    setLiveHoverMasteryDetail(null);
    setPinnedNodeId(null);
    setHoverRoute((route) => (route.length > 0 ? [] : route));
  }, [activeTab, subjectPersonId]);

  const clearLiveHover = useCallback(() => {
    liveNodeReqSeqRef.current += 1;
    liveMasteryReqSeqRef.current += 1;
    lastLiveNodeIdRef.current = null;
    lastLiveClusterIdRef.current = null;
    setLiveHoverNodeDetail(null);
    setLiveHoverMasteryDetail(null);
    setHoverRoute([]);
  }, []);

  const clearHoverCard = useCallback(() => {
    hoverDebounce.cancel();
    steppedNodeRef.current = null;
    nodeDetailReqSeqRef.current += 1;
    masteryReqSeqRef.current += 1;
    liveNodeReqSeqRef.current += 1;
    liveMasteryReqSeqRef.current += 1;
    lastFetchedNodeIdRef.current = null;
    lastFetchedClusterIdRef.current = null;
    lastLiveNodeIdRef.current = null;
    lastLiveClusterIdRef.current = null;
    setCardPinned(false);
    setPinnedNodeId(null);
    setSelectedNodeId(null);
    setHoverNodeId(null);
    setHoveredClusterId(null);
    setHoverNodeDetail(null);
    setHoverMasteryDetail(null);
    setLiveHoverNodeDetail(null);
    setLiveHoverMasteryDetail(null);
    setHoverRoute([]);
  }, [hoverDebounce, setSelectedNodeId]);

  /** Shows `rawId`: from the cache at once, else a preview plus a request (debounced for hovers, not for clicks). */
  const requestMainNodeDetail = useCallback(
    (rawId: number, pendingForQuery: readonly number[], isHover: boolean, toLiveSlot = false) => {
      hoverDebounce.cancel();
      const b = bundleRef.current;
      const mp = mainPayloadRef.current;
      if (b === null || mp === null) return;
      const seqRef = toLiveSlot ? liveNodeReqSeqRef : nodeDetailReqSeqRef;
      const setDetail = toLiveSlot ? setLiveHoverNodeDetail : setHoverNodeDetail;
      const seq = ++seqRef.current;
      const showDetail = (detail: DaoDoNodeDetailView, catalogs: DaoUiCatalogs): void => {
        if (seq !== seqRef.current) return;
        setDetail(localizeNodeDetail(detail, catalogs));
        if (isHover) setHoverRoute(!detail.open && detail.ok ? detail.route : []);
      };
      const cached = nodeDetailCache.get(nodeDetailKey(b.client, rawId, pendingForQuery, subjectPersonId));
      if (cached !== undefined) {
        showDetail(cached, b.catalogs);
        return;
      }
      const chaosOpen = daoState?.chaos_gate_open ?? false;
      const plannedSet = new Set<number>(pendingForQuery);
      const instantRoute =
        openSet.has(rawId) || plannedSet.has(rawId)
          ? []
          : computeShortestPath(mp, openSet, rawId, chaosOpen);
      const preview = buildInstantNodeDetailPreview(
        mp, b.catalogs, rawId, openSet, plannedSet, instantRoute, chaosOpen,
      );
      if (preview !== null) setDetail(preview);
      if (isHover) setHoverRoute(instantRoute);
      // Runs after the debounce: the client, revision or locale may have changed since, so read them again.
      const send = (): void => {
        const live = bundleRef.current;
        if (live === null || seq !== seqRef.current) return;
        const key = nodeDetailKey(live.client, rawId, pendingForQuery, subjectPersonId);
        const ready = nodeDetailCache.get(key);
        if (ready !== undefined) {
          showDetail(ready, live.catalogs);
          return;
        }
        void loadNodeDetail(key, live.client, rawId, pendingForQuery, subjectPersonId)
          .then((detail) => showDetail(detail, live.catalogs))
          .catch((err: unknown) => warnBackgroundFailure("dao_node_detail", err));
      };
      if (isHover) hoverDebounce.schedule(send);
      else send();
    },
    [bundleRef, daoState?.chaos_gate_open, hoverDebounce, mainPayloadRef, openSet, subjectPersonId],
  );

  const requestClusterMasteryCard = useCallback(
    (clusterId: number, toLiveSlot = false) => {
      const b = bundleRef.current;
      if (b === null) return;
      const seqRef = toLiveSlot ? liveMasteryReqSeqRef : masteryReqSeqRef;
      const setMastery = toLiveSlot ? setLiveHoverMasteryDetail : setHoverMasteryDetail;
      const seq = ++seqRef.current;
      hoverDebounce.schedule(() => {
        void fetchDaoClusterMastery(b.client, clusterId, plannedRoute, subjectPersonId)
          .then((dto) => {
            if (seq !== seqRef.current) return;
            setMastery(dto.valid ? localizeClusterMastery(dto, b.catalogs.overlay) : null);
          })
          .catch((err: unknown) => warnBackgroundFailure("dao_cluster_mastery", err));
      });
    },
    [bundleRef, hoverDebounce, plannedRoute, subjectPersonId],
  );

  const handleSelectNode = useCallback(
    (rawId: number, sx: number, sy: number) => {
      const l10n = getWindowL10n();
      hoverDebounce.cancel();
      steppedNodeRef.current = null;
      clearLiveHover();
      setCardAnchor({ x: sx, y: sy });
      setCardPinned(true);
      setPinnedNodeId(rawId);
      setSelectedNodeId(rawId);
      masteryReqSeqRef.current += 1;
      setHoverMasteryDetail(null);
      lastFetchedClusterIdRef.current = null;
      if (activeTab === "the_way") {
        setSelectedWayNodeId(rawId);
        setHoverRoute([]);
        return;
      }
      let nextPlan: number[] = [...plannedRoute];
      const mp = mainPayloadRef.current;
      const nodeLabel = humanNodeTitle(mp, rawId, locale);
      if (readOnly || busyRef?.current === true) {
        // The plan store refuses edits now, so the card and the status line must not announce one.
        setHoverRoute([]);
        setStatusMsg(trUiText(locale, `Selected ${nodeLabel}`, `Đã chọn ${nodeLabel}`, `已选中 ${nodeLabel}`, l10n));
      } else if (mp !== null) {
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
            setStatusMsg(trUiText(locale, `Planned ${nextPlan.length} step(s) (+${path.length} to ${nodeLabel})`, `Dự kiến ${nextPlan.length} bước (+${path.length} tới ${nodeLabel})`, `已规划 ${nextPlan.length} 步（新增 ${path.length} 步至 ${nodeLabel}）`, l10n));
          } else {
            setStatusMsg(trUiText(locale, `${nodeLabel} unreachable from open graph`, `${nodeLabel} chưa thể nối từ các nút đã mở`, `${nodeLabel} 无法从已解锁路径连通`, l10n));
          }
          setHoverRoute([]);
        } else {
          setHoverRoute([]);
          setStatusMsg(trUiText(locale, `Selected open mark: ${nodeLabel}`, `Đã chọn dấu ấn đã mở: ${nodeLabel}`, `已选中已解锁道纹：${nodeLabel}`, l10n));
        }
      }
      lastFetchedNodeIdRef.current = rawId;
      requestMainNodeDetail(rawId, nextPlan, false, false);
    },
    [activeTab, busyRef, clearLiveHover, daoState?.chaos_gate_open, hoverDebounce, locale, mainPayloadRef, openSet, plannedRoute, readOnly, requestMainNodeDetail, setPlannedRoute, setSelectedNodeId, setSelectedWayNodeId, setStatusMsg],
  );

  const handleHoverNode = useCallback(
    (rawId: number, sx: number, sy: number) => {
      steppedNodeRef.current = null;
      const toLive = cardPinnedRef.current;
      if (toLive && rawId === pinnedNodeIdRef.current) { clearLiveHover(); return; }
      if (!toLive) { setCardPinned(false); setPinnedNodeId(null); }
      setHoverNodeId(rawId);
      (toLive ? setLiveHoverAnchor : setCardAnchor)({ x: sx, y: sy });
      (toLive ? liveMasteryReqSeqRef : masteryReqSeqRef).current += 1;
      (toLive ? setLiveHoverMasteryDetail : setHoverMasteryDetail)(null);
      (toLive ? lastLiveClusterIdRef : lastFetchedClusterIdRef).current = null;
      if (activeTab === "dao_do") {
        (toLive ? lastLiveNodeIdRef : lastFetchedNodeIdRef).current = rawId;
        requestMainNodeDetail(rawId, plannedRoute, true, toLive);
      } else if (activeTab === "the_way" && wayPayloadRef.current !== null) {
        setHoverRoute(previewWayRoute(rawId));
      }
    },
    [activeTab, clearLiveHover, plannedRoute, previewWayRoute, requestMainNodeDetail, wayPayloadRef],
  );

  const handleStepNode = useCallback(
    (rawId: number, sx: number, sy: number) => {
      if (activeTab === "the_way") { handleSelectNode(rawId, sx, sy); return; }
      setCardPinned(false);
      setPinnedNodeId(null);
      clearLiveHover();
      setSelectedNodeId(rawId);
      setHoverNodeId(rawId);
      setCardAnchor({ x: sx, y: sy });
      lastFetchedNodeIdRef.current = rawId;
      requestMainNodeDetail(rawId, plannedRoute, true, false);
      steppedNodeRef.current = rawId;
    },
    [activeTab, clearLiveHover, handleSelectNode, plannedRoute, requestMainNodeDetail, setSelectedNodeId],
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
      const toLive = cardPinnedRef.current;
      const pinnedId = activeTab === "the_way" ? selectedWayNodeId : pinnedNodeIdRef.current;
      const setAnchor = toLive ? setLiveHoverAnchor : setCardAnchor;
      const nodeSeqRef = toLive ? liveNodeReqSeqRef : nodeDetailReqSeqRef;
      const mastSeqRef = toLive ? liveMasteryReqSeqRef : masteryReqSeqRef;
      const lastNodeRef = toLive ? lastLiveNodeIdRef : lastFetchedNodeIdRef;
      const lastClusterRef = toLive ? lastLiveClusterIdRef : lastFetchedClusterIdRef;
      const setNodeDetail = toLive ? setLiveHoverNodeDetail : setHoverNodeDetail;
      const setMasteryDetail = toLive ? setLiveHoverMasteryDetail : setHoverMasteryDetail;

      if (activeTab === "the_way") {
        if (pick.nodeRawId !== null && (!toLive || pick.nodeRawId !== pinnedId)) {
          setAnchor({ x: sx, y: sy });
          setHoverRoute(previewWayRoute(pick.nodeRawId));
        } else if (toLive) {
          clearLiveHover();
        } else {
          setHoverRoute([]);
        }
        return;
      }
      if (pick.nodeRawId !== null && (!toLive || pick.nodeRawId !== pinnedId)) {
        setAnchor({ x: sx, y: sy });
        mastSeqRef.current += 1;
        setMasteryDetail(null);
        lastClusterRef.current = null;
        if (pick.nodeRawId !== lastNodeRef.current) {
          lastNodeRef.current = pick.nodeRawId;
          requestMainNodeDetail(pick.nodeRawId, plannedRoute, true, toLive);
        }
      } else if (pick.nodeRawId === null && pick.clusterId !== null) {
        setAnchor({ x: sx, y: sy });
        nodeSeqRef.current += 1;
        lastNodeRef.current = null;
        setNodeDetail(null);
        setHoverRoute([]);
        if (pick.clusterId !== lastClusterRef.current) {
          lastClusterRef.current = pick.clusterId;
          requestClusterMasteryCard(pick.clusterId, toLive);
        }
      } else {
        hoverDebounce.cancel();
        if (toLive) { clearLiveHover(); return; }
        nodeSeqRef.current += 1;
        mastSeqRef.current += 1;
        lastNodeRef.current = null;
        lastClusterRef.current = null;
        setNodeDetail(null);
        setMasteryDetail(null);
        setHoverRoute([]);
      }
    },
    [activeTab, clearLiveHover, hoverDebounce, plannedRoute, previewWayRoute, requestClusterMasteryCard, requestMainNodeDetail, selectedWayNodeId],
  );

  const hoverWayNode = useMemo(() => {
    if (activeTab !== "the_way" || activeWay === null) return null;
    const targetId = cardPinned ? selectedWayNodeId : hoverNodeId;
    return targetId !== null ? (activeWay.nodes.find((n) => n.id === targetId) ?? null) : null;
  }, [activeTab, activeWay, cardPinned, hoverNodeId, selectedWayNodeId]);

  const liveHoverWayNode = useMemo(() => {
    if (!cardPinned || activeTab !== "the_way" || activeWay === null) return null;
    if (hoverNodeId === null || hoverNodeId === selectedWayNodeId) return null;
    return activeWay.nodes.find((n) => n.id === hoverNodeId) ?? null;
  }, [activeTab, activeWay, cardPinned, hoverNodeId, selectedWayNodeId]);

  const hoverCardMode: DaoHoverCardMode | null =
    activeTab === "the_way" && hoverWayNode !== null
      ? "way"
      : activeTab === "dao_do" && hoverNodeDetail !== null
        ? "node"
        : activeTab === "dao_do" && !cardPinned && hoverMasteryDetail !== null && hoverMasteryDetail.valid
          ? "mastery"
          : null;

  const liveHoverCardMode: DaoHoverCardMode | null = !cardPinned
    ? null
    : activeTab === "the_way" && liveHoverWayNode !== null
      ? "way"
      : activeTab === "dao_do" && liveHoverNodeDetail !== null
        ? "node"
        : activeTab === "dao_do" && liveHoverMasteryDetail !== null && liveHoverMasteryDetail.valid
          ? "mastery"
          : null;

  return {
    hoverNodeId, hoveredClusterId, hoverRoute, cardPinned, pinnedNodeId, cardAnchor,
    hoverNodeDetail, hoverMasteryDetail, hoverWayNode, hoverCardMode,
    liveHoverCardMode, liveHoverAnchor, liveHoverNodeDetail, liveHoverMasteryDetail, liveHoverWayNode,
    clearHoverCard, handleHoverPick, handleHoverNode, handleSelectNode, handleStepNode, planSteppedNode,
  };
}
