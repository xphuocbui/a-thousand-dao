/**
 * Pure rules of the shared Dao Do plan (`T-033`): dropping steps the live state made impossible, planning a
 * legal Way route, and staging masteries. Prices and texts are in `dao_plan_summary.ts`.
 *
 * Mirrors v1 `_revalidate_plan` / `compute_route` (`way_graph_view.gd`, `side_tree_view.gd`) and the Rust checks
 * `can_open` and `plan_allocate_batch`, so an enabled Apply is not refused for a reason the screen could see.
 */

import type { DaoDoView, DaoMasterySlotDto, DaoWayGraphNodeDto, DaoWayGraphView } from "@ttd/bridge-types";
import { MASTERY_GROUP_IDS, collectUnlockedClusterIds, resolveClusterGroupIndex } from "../../../render/dao_do/cluster_domains.js";
import { NODE_FLAG_GATED, type GraphScenePayload } from "../../../render/dao_do/types.js";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { resolveDaoNodeTitle } from "./dao_card_format.js";
import { EMPTY_DAO_PLAN, type DaoPlan, type SideTreePlan, type WayPlan } from "./dao_plan_store.js";
import { canPlanSideTreeNode } from "./side_tree_graph.js";

export interface DaoPlanContext {
  readonly state: DaoDoView;
  readonly mainPayload: GraphScenePayload | null;
  readonly activeWay: DaoWayGraphView | null;
}

function keepIfSame<T>(before: readonly T[], after: readonly T[]): readonly T[] {
  return before.length === after.length ? before : after;
}

/** Keeps the steps that are still closed and still connected, walking the route in purchase order. */
function revalidateMainRoute(route: readonly number[], { state, mainPayload }: DaoPlanContext): readonly number[] {
  const held = new Set<number>(state.open_nodes);
  const kept: number[] = [];
  for (const rawId of route) {
    if (held.has(rawId)) continue;
    if (mainPayload !== null) {
      const dense = mainPayload.denseByRaw.get(rawId);
      if (dense === undefined) continue;
      if (!state.chaos_gate_open && ((mainPayload.flags[dense] ?? 0) & NODE_FLAG_GATED) !== 0) continue;
      const from = mainPayload.adjOff[dense] ?? 0;
      const to = mainPayload.adjOff[dense + 1] ?? 0;
      const neighbours = mainPayload.adjDst.subarray(from, to);
      if (!neighbours.some((nb) => held.has(mainPayload.rawIds[nb] ?? -1))) continue;
    }
    held.add(rawId);
    kept.push(rawId);
  }
  return keepIfSame(route, kept);
}

/** Clusters the host reports as unlocked. Only `unlocked === true` counts: open marks alone do not unlock a mastery. */
export function serverUnlockedClusterIds(state: DaoDoView | null): Set<number> {
  const out = new Set<number>();
  for (const slot of state?.masteries ?? []) if (slot.unlocked === true) out.add(slot.cluster_id);
  return out;
}

/** Clusters whose notable is in the planned route: `dao_allocate_plan` opens the marks before it applies the picks. */
export function plannedUnlockClusterIds(payload: GraphScenePayload | null, route: readonly number[]): Set<number> {
  return payload === null || route.length === 0 ? new Set() : collectUnlockedClusterIds(payload, route);
}

/** Slot of a cluster the host lists none for because no mark in it is open yet; the plan may still unlock it. */
export function projectMasterySlot(payload: GraphScenePayload | null, clusterId: number): DaoMasterySlotDto | null {
  const hull = payload?.clusters[payload.clusterIndexById.get(clusterId) ?? -1];
  const groupId = hull !== undefined ? MASTERY_GROUP_IDS[resolveClusterGroupIndex(hull, undefined)] : undefined;
  if (groupId === undefined) return null;
  return { cluster_id: clusterId, group_id: groupId, active_mastery_id: null, open_nodes_in_cluster: 0, unlocked: false };
}

function revalidateMasteries(
  staged: Readonly<Record<number, string>>,
  route: readonly number[],
  { state, mainPayload }: DaoPlanContext,
): Readonly<Record<number, string>> {
  const unlocked = serverUnlockedClusterIds(state);
  for (const id of plannedUnlockClusterIds(mainPayload, route)) unlocked.add(id);
  const canProject = mainPayload !== null || route.length === 0;
  const kept: Record<number, string> = {};
  let dropped = false;
  for (const [key, masteryId] of Object.entries(staged)) {
    const clusterId = Number(key);
    const isHeld = state.masteries.some((m) => m.active_mastery_id === masteryId);
    if (isHeld || (canProject && !unlocked.has(clusterId))) dropped = true;
    else kept[clusterId] = masteryId;
  }
  return dropped ? kept : staged;
}

function revalidateSide(side: SideTreePlan, state: DaoDoView): SideTreePlan | null {
  const tree = state.side_trees.find((t) => t.tree_id === side.treeId);
  if (tree === undefined) return null;
  const kept: string[] = [];
  for (const nodeId of side.nodeIds) {
    // Points are not checked here: a shortfall blocks Apply but must not eat the plan.
    if (canPlanSideTreeNode(tree, kept, nodeId, Number.POSITIVE_INFINITY).ok) kept.push(nodeId);
  }
  if (kept.length === 0) return null;
  return kept.length === side.nodeIds.length ? side : { ...side, nodeIds: kept };
}

const wayAdjacency = new WeakMap<DaoWayGraphView, ReadonlyMap<number, readonly number[]>>();

function adjacencyOf(way: DaoWayGraphView): ReadonlyMap<number, readonly number[]> {
  const known = wayAdjacency.get(way);
  if (known !== undefined) return known;
  const adj = new Map<number, number[]>();
  const link = (a: number, b: number): void => {
    const list = adj.get(a);
    if (list === undefined) adj.set(a, [b]);
    else list.push(b);
  };
  for (const e of way.edges) { link(e.from, e.to); link(e.to, e.from); }
  wayAdjacency.set(way, adj);
  return adj;
}

const isCapstone = (node: DaoWayGraphNodeDto): boolean => {
  const kind = node.kind.trim().toLowerCase();
  return kind === "keystone" || kind === "capstone";
};

/** `a` names `b` as its rival, by `way:node` reference or by Effect name (Rust `names_rival`). */
function namesRival(a: DaoWayGraphNodeDto, bWayId: string, b: DaoWayGraphNodeDto): boolean {
  return (a.rivals ?? []).some((r) => r === `${bWayId}:${b.id}` || (b.effect !== null && b.effect.length > 0 && r === b.effect));
}

/** Why `node` can never be bought while `held` (open and planned nodes of `way`) stands; empty when it can. */
export function wayNodeBlockReason(
  way: DaoWayGraphView,
  node: DaoWayGraphNodeDto,
  held: ReadonlySet<number>,
  state: DaoDoView,
  locale: SupportedUiLocale = "en",
): string {
  if (node.shared_minor_source_way && (node.mods ?? []).length === 0) {
    return trUiText(locale, "Another Way already grants this shared minor.", "Đại Đạo khác đã ban tiểu hiệu ứng chung này.", "此共享次效已由其他大道提供。");
  }
  if (!isCapstone(node)) return "";
  const rivalText = (name: string): string =>
    trUiText(locale, `Rival of ${name}, which you hold or plan.`, `Đối nghịch với ${name} mà bạn đang giữ hoặc dự kiến.`, `与你已持有或已规划的「${name}」互斥。`);
  for (const other of way.nodes) {
    if (other.id === node.id || !held.has(other.id) || !isCapstone(other)) continue;
    if (namesRival(node, way.way_id, other) || namesRival(other, way.way_id, node)) {
      return rivalText(resolveDaoNodeTitle(other.label, other.kind, locale));
    }
  }
  for (const ref of node.rivals ?? []) {
    const [wayId, localId] = ref.split(":");
    const heldWay = wayId === way.way_id ? undefined : state.unlocked_ways.find((w) => w.way_id === wayId);
    if (heldWay?.open_nodes.includes(Number(localId))) return rivalText(heldWay.name);
  }
  return "";
}

/** Open nodes of `way` for planning; the start node is always open and free. */
export function wayOpenIds(way: DaoWayGraphView): Set<number> {
  return new Set<number>([way.start_id, ...way.open_nodes]);
}

export interface WayRouteCheck {
  readonly ok: boolean;
  /** Nodes to buy in order, ending with the target. */
  readonly route: readonly number[];
  readonly reason: string;
}

/** Shortest legal route from the open and planned nodes to `targetId`, walking around blocked nodes. */
export function computeWayRoute(
  way: DaoWayGraphView,
  planned: readonly number[],
  targetId: number,
  state: DaoDoView,
  locale: SupportedUiLocale = "en",
): WayRouteCheck {
  const fail = (reason: string): WayRouteCheck => ({ ok: false, route: [], reason });
  const nodeById = new Map(way.nodes.map((n) => [n.id, n]));
  const target = nodeById.get(targetId);
  const held = wayOpenIds(way);
  for (const id of planned) held.add(id);
  if (target === undefined) return fail(trUiText(locale, "Unknown node.", "Không tìm thấy nút.", "未知节点。"));
  if (held.has(targetId)) return fail("");
  const blocked = wayNodeBlockReason(way, target, held, state, locale);
  if (blocked.length > 0) return fail(blocked);

  const adj = adjacencyOf(way);
  const parent = new Map<number, number>();
  const queue = [...held];
  for (const id of queue) parent.set(id, id);
  for (let head = 0; head < queue.length && !parent.has(targetId); head += 1) {
    const from = queue[head]!;
    for (const next of adj.get(from) ?? []) {
      if (parent.has(next)) continue;
      const node = nodeById.get(next);
      if (node === undefined || wayNodeBlockReason(way, node, held, state).length > 0) continue;
      parent.set(next, from);
      queue.push(next);
    }
  }
  if (!parent.has(targetId)) {
    return fail(trUiText(locale, "No legal route from your open nodes.", "Không có lộ trình hợp lệ từ các nút đã mở.", "从已点亮节点出发没有合法路线。"));
  }
  const route: number[] = [];
  for (let id = targetId; !held.has(id); id = parent.get(id)!) route.push(id);
  // Two rivals can both sit on one shortest path: check the finished route in purchase order.
  const bought = new Set(held);
  for (const id of route.reverse()) {
    const reason = wayNodeBlockReason(way, nodeById.get(id)!, bought, state, locale);
    if (reason.length > 0) return fail(reason);
    bought.add(id);
  }
  return { ok: true, route, reason: "" };
}

export interface WayPlanEdit {
  readonly plan: WayPlan | null;
  readonly reason: string;
}

/**
 * v1 `click_node`: plans the route to `targetId`, or takes it and everything planned after it back out.
 * A plan belongs to one Way, so planning on another Way replaces it.
 */
export function toggleWayPlanNode(
  plan: WayPlan | null,
  way: DaoWayGraphView,
  targetId: number,
  state: DaoDoView,
  locale: SupportedUiLocale = "en",
): WayPlanEdit {
  const planned = plan !== null && plan.wayId === way.way_id ? plan.nodeIds : [];
  const at = planned.indexOf(targetId);
  if (at >= 0) return { plan: at === 0 ? null : { wayId: way.way_id, nodeIds: planned.slice(0, at) }, reason: "" };
  if (!state.unlocked_ways.some((w) => w.way_id === way.way_id)) {
    return { plan, reason: trUiText(locale, "Unlock this Way through a glimpse before planning nodes.", "Hãy mở Đại Đạo này qua Cảm Ngộ trước khi dự kiến nút.", "请先通过感悟开启此大道再规划节点。") };
  }
  const check = computeWayRoute(way, planned, targetId, state, locale);
  if (!check.ok) return { plan, reason: check.reason };
  return { plan: { wayId: way.way_id, nodeIds: [...planned, ...check.route] }, reason: "" };
}

function revalidateWay(plan: WayPlan, { state, activeWay }: DaoPlanContext): WayPlan | null {
  const summary = state.unlocked_ways.find((w) => w.way_id === plan.wayId);
  if (summary === undefined) return null;
  const held = new Set<number>(summary.open_nodes);
  const way = activeWay !== null && activeWay.way_id === plan.wayId ? activeWay : null;
  // `summary` is newer than the loaded graph, whose open nodes may since have been refunded; only its free start counts.
  if (way !== null) held.add(way.start_id);
  const kept: number[] = [];
  for (const id of plan.nodeIds) {
    if (held.has(id)) continue;
    if (way !== null) {
      const node = way.nodes.find((n) => n.id === id);
      if (node === undefined || wayNodeBlockReason(way, node, held, state).length > 0) continue;
      if (!(adjacencyOf(way).get(id) ?? []).some((nb) => held.has(nb))) continue;
    }
    held.add(id);
    kept.push(id);
  }
  if (kept.length === 0) return null;
  return kept.length === plan.nodeIds.length ? plan : { ...plan, nodeIds: kept };
}

/** Drops every step the live state no longer allows. Returns `plan` itself when nothing changed. */
export function revalidateDaoPlan(plan: DaoPlan, ctx: DaoPlanContext): DaoPlan {
  if (plan.ownerId === null) return plan;
  if (plan.ownerId !== ctx.state.person_id) return EMPTY_DAO_PLAN;
  const mainRoute = revalidateMainRoute(plan.mainRoute, ctx);
  const stagedMasteries = revalidateMasteries(plan.stagedMasteries, mainRoute, ctx);
  const side = plan.side === null ? null : revalidateSide(plan.side, ctx.state);
  const way = plan.way === null ? null : revalidateWay(plan.way, ctx);
  const unchanged =
    mainRoute === plan.mainRoute && stagedMasteries === plan.stagedMasteries && side === plan.side && way === plan.way;
  return unchanged ? plan : { ...plan, mainRoute, stagedMasteries, side, way };
}
