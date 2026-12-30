/**
 * React side of the shared Dao Do plan (`T-033`): one revalidated plan with its costs for all three tabs, the
 * edits each tab makes to it, and the one path that commits it.
 */

import {
  useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore,
  type Dispatch, type MutableRefObject, type SetStateAction,
} from "react";
import type { DaoDoView, DaoMasterySlotDto, DaoWayGraphView } from "@ttd/bridge-types";
import type { GraphScenePayload } from "../../../render/dao_do/types.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { warnBackgroundFailure } from "../../components/mutation_feedback.js";
import { fetchDaoNodeDetail, type DaoBootstrapBundle, type DaoCommandPayload } from "./dao_data_client.js";
import {
  plannedUnlockClusterIds, projectMasterySlot, revalidateDaoPlan, serverUnlockedClusterIds, toggleWayPlanNode,
} from "./dao_plan_logic.js";
import {
  EMPTY_DAO_PLAN, getDaoPlan, getDaoPlanGeneration, subscribeDaoPlan, updateDaoPlan, withoutDaoPlanTab, writeDaoPlan,
  type DaoPlan, type DaoPlanTab,
} from "./dao_plan_store.js";
import { summarizeDaoPlan, type DaoPlanOverview } from "./dao_plan_summary.js";

export interface UseDaoPlansArgs {
  readonly daoState: DaoDoView | null;
  readonly readOnly: boolean;
  /** True while a command runs: the plan may be being committed, so the player cannot edit it. */
  readonly busyRef: MutableRefObject<boolean>;
  readonly activeWay: DaoWayGraphView | null;
  readonly bundle: DaoBootstrapBundle | null;
  readonly mainPayloadRef: MutableRefObject<GraphScenePayload | null>;
  readonly subjectPersonId: string | null;
  readonly locale: SupportedUiLocale;
}

export interface DaoPlans {
  readonly plan: DaoPlan;
  readonly overview: DaoPlanOverview;
  /** Main route as a mutable copy, the shape the canvas hooks take. */
  readonly mainRoute: number[];
  /** Planned nodes of the Way on screen; empty while another Way owns the plan. */
  readonly wayRoute: readonly number[];
  /** Clusters that accept a mastery now, or will once the planned route is applied. */
  readonly unlockedClusters: ReadonlySet<number>;
  readonly setMainRoute: Dispatch<SetStateAction<number[]>>;
  readonly stageMastery: (clusterId: number, masteryId: string | null) => void;
  readonly setSidePlan: (treeId: string, nodeIds: readonly string[]) => void;
  /** Plans the route to a node of the Way on screen, or takes it back out; returns why it could not. */
  readonly toggleWayNode: (nodeId: number) => string;
  readonly clearTab: (tab: DaoPlanTab) => void;
  readonly clearAll: () => void;
  /** Slot of `clusterId` as the host sent it, or the one its planned notable will unlock. */
  readonly masterySlot: (clusterId: number) => { readonly slot: DaoMasterySlotDto | null; readonly unlockedByPlan: boolean };
}

/**
 * Root-purity multiplier of every land the route crosses. The host reports it per mark and it is the same for a
 * whole land, so one request per land is enough.
 */
function useAreaScales(args: UseDaoPlansArgs, route: readonly number[]): ReadonlyMap<string, number> {
  const { bundle, daoState, mainPayloadRef, subjectPersonId } = args;
  const [scales, setScales] = useState<ReadonlyMap<string, number>>(() => new Map());
  const probes = useMemo(() => {
    const payload = mainPayloadRef.current;
    const out = new Map<string, number>();
    for (const rawId of route) {
      const area = payload?.areas[payload.denseByRaw.get(rawId) ?? -1];
      if (area !== undefined && !out.has(area)) out.set(area, rawId);
    }
    return out;
  }, [mainPayloadRef, route]);
  const probeKey = [...probes.keys()].join("|");
  const probesRef = useRef(probes);
  probesRef.current = probes;
  useEffect(() => {
    if (bundle === null || daoState === null || probeKey.length === 0) return undefined;
    let cancelled = false;
    const wanted = [...probesRef.current];
    Promise.all(wanted.map(async ([area, rawId]) => {
      const detail = await fetchDaoNodeDetail(bundle.client, rawId, [], subjectPersonId);
      return [area, detail.scale] as const;
    }))
      .then((found) => { if (!cancelled) setScales(new Map(found)); })
      .catch((err: unknown) => warnBackgroundFailure("dao_plan_scales", err));
    return () => { cancelled = true; };
  }, [bundle, daoState, probeKey, subjectPersonId]);
  return scales;
}

export function useDaoPlans(args: UseDaoPlansArgs): DaoPlans {
  const { daoState, readOnly, activeWay, bundle, mainPayloadRef, locale } = args;
  const stored = useSyncExternalStore(subscribeDaoPlan, getDaoPlan, getDaoPlan);
  const canPlan = !readOnly && daoState !== null;
  const plan = useMemo(
    () => (canPlan ? revalidateDaoPlan(stored, { state: daoState, mainPayload: mainPayloadRef.current, activeWay }) : EMPTY_DAO_PLAN),
    // `bundle` stands for `mainPayloadRef`, which is filled together with it.
    [activeWay, bundle, canPlan, daoState, mainPayloadRef, stored],
  );
  // Dropped steps leave the store too, so they cannot come back after a later respec or Way switch.
  useEffect(() => {
    if (canPlan && plan !== stored && getDaoPlan() === stored) writeDaoPlan(plan);
  }, [canPlan, plan, stored]);

  const liveRef = useRef({ args, plan, canPlan });
  liveRef.current = { args, plan, canPlan };
  // Stable on purpose: hooks list these setters as effect dependencies.
  const edit = useCallback((change: (plan: DaoPlan) => DaoPlan): void => {
    const { args: live, canPlan: editable } = liveRef.current;
    if (editable && !live.busyRef.current && live.daoState !== null) updateDaoPlan(live.daoState.person_id, change);
  }, []);
  const setMainRoute = useCallback((next: SetStateAction<number[]>): void => {
    edit((p) => ({ ...p, mainRoute: typeof next === "function" ? next([...p.mainRoute]) : next }));
  }, [edit]);
  const stageMastery = useCallback((clusterId: number, masteryId: string | null): void => {
    edit((p) => {
      const stagedMasteries: Record<number, string> = { ...p.stagedMasteries };
      if (masteryId === null) delete stagedMasteries[clusterId];
      else stagedMasteries[clusterId] = masteryId;
      return { ...p, stagedMasteries };
    });
  }, [edit]);
  const setSidePlan = useCallback((treeId: string, nodeIds: readonly string[]): void => {
    edit((p) => ({ ...p, side: nodeIds.length > 0 ? { treeId, nodeIds } : null }));
  }, [edit]);
  const toggleWayNode = useCallback((nodeId: number): string => {
    const { args: live, plan: now, canPlan: editable } = liveRef.current;
    const { activeWay: way, daoState: state } = live;
    if (!editable || live.busyRef.current || way === null || state === null) return "";
    const result = toggleWayPlanNode(now.way, way, nodeId, state, live.locale);
    if (result.plan !== now.way) edit((p) => ({ ...p, way: result.plan }));
    return result.reason;
  }, [edit]);
  const clearTab = useCallback((tab: DaoPlanTab): void => edit((p) => withoutDaoPlanTab(p, tab)), [edit]);
  const clearAll = useCallback((): void => edit(() => EMPTY_DAO_PLAN), [edit]);

  const mainRoute = useMemo(() => [...plan.mainRoute], [plan.mainRoute]);
  const wayRoute = useMemo(
    () => (plan.way !== null && plan.way.wayId === activeWay?.way_id ? plan.way.nodeIds : []),
    [activeWay?.way_id, plan.way],
  );
  const plannedUnlocks = useMemo(() => plannedUnlockClusterIds(mainPayloadRef.current, mainRoute), [bundle, mainPayloadRef, mainRoute]);
  const unlockedClusters = useMemo(() => new Set([...serverUnlockedClusterIds(daoState), ...plannedUnlocks]), [daoState, plannedUnlocks]);
  const areaScales = useAreaScales(args, mainRoute);
  const overview = useMemo(
    () => summarizeDaoPlan({
      plan, state: daoState, mainPayload: mainPayloadRef.current, activeWay, catalogs: bundle?.catalogs ?? null, areaScales, locale,
    }),
    [activeWay, areaScales, bundle, daoState, locale, mainPayloadRef, plan],
  );
  const masterySlot = useCallback((clusterId: number) => {
    const slot = daoState?.masteries.find((m) => m.cluster_id === clusterId) ?? null;
    const unlockedByPlan = slot?.unlocked !== true && plannedUnlocks.has(clusterId);
    return { slot: slot ?? (unlockedByPlan ? projectMasterySlot(mainPayloadRef.current, clusterId) : null), unlockedByPlan };
  }, [daoState, mainPayloadRef, plannedUnlocks]);

  return {
    plan, overview, mainRoute, wayRoute, unlockedClusters, setMainRoute, stageMastery, setSidePlan,
    toggleWayNode, clearTab, clearAll, masterySlot,
  };
}

/**
 * Runs commands in order under one busy lock and stops at the first refusal. `onAccepted` gets the number accepted
 * so far, after the state on screen already shows it.
 */
export type RunDaoCommands = (
  cmds: readonly DaoCommandPayload[],
  refreshWay: string | null,
  onAccepted: (done: number) => void,
) => Promise<number>;

/**
 * Commits one tab's plan. The main tab is one atomic command; ranks and Way nodes are one command each. A step
 * leaves the plan only once the host took it, so a refusal, or closing the screen halfway, keeps exactly the rest.
 * Resolves to `true` when the whole plan went through.
 */
export async function commitDaoPlanTab(
  tab: DaoPlanTab,
  plan: DaoPlan,
  run: RunDaoCommands,
  shownWayId: string | null,
): Promise<boolean> {
  const { ownerId, side, way } = plan;
  if (ownerId === null) return false;
  const generation = getDaoPlanGeneration();
  const change = (edit: (p: DaoPlan) => DaoPlan): void => {
    if (getDaoPlanGeneration() === generation) updateDaoPlan(ownerId, edit);
  };
  if (tab === "dao_do") {
    const picks = Object.entries(plan.stagedMasteries).map(([cid, mastery_id]) => ({ cluster_id: Number(cid), mastery_id }));
    if (plan.mainRoute.length === 0 && picks.length === 0) return false;
    const cmd: DaoCommandPayload = {
      kind: "dao_allocate_plan", node_ids: [...plan.mainRoute], ...(picks.length > 0 ? { mastery_picks: picks } : {}),
    };
    return (await run([cmd], null, () => change((p) => withoutDaoPlanTab(p, tab)))) === 1;
  }
  if (tab === "side_trees") {
    if (side === null) return false;
    const cmds = side.nodeIds.map((node_id): DaoCommandPayload => ({ kind: "side_tree_apply", tree_id: side.treeId, node_id }));
    const keepRest = (done: number): void => {
      const nodeIds = side.nodeIds.slice(done);
      change((p) => ({ ...p, side: nodeIds.length > 0 ? { ...side, nodeIds } : null }));
    };
    return (await run(cmds, null, keepRest)) === cmds.length;
  }
  if (way === null) return false;
  const cmds = way.nodeIds.map((node_id): DaoCommandPayload => ({ kind: "way_apply", way_id: way.wayId, node_id }));
  const keepRest = (done: number): void => {
    const nodeIds = way.nodeIds.slice(done);
    change((p) => ({ ...p, way: nodeIds.length > 0 ? { ...way, nodeIds } : null }));
  };
  return (await run(cmds, shownWayId === way.wayId ? way.wayId : null, keepRest)) === cmds.length;
}
