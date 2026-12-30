/**
 * One uncommitted Dao Do plan for all three tabs (`T-033`): main route + staged Cluster Masteries,
 * Side-Tree ranks and Way nodes.
 *
 * The plan lives outside React on purpose. "Keep" in the leave guard, a tab switch, the rail launcher and
 * the F1 wiki all unmount the screen or a panel, and none of them may cost the player the plan.
 * It belongs to one character of one world: a world reset clears it, and so does another owner.
 */

import { registerWorldModuleCacheClearer } from "../../hud/world_cache_registry.js";

export type DaoPlanTab = "dao_do" | "side_trees" | "the_way";

export const DAO_PLAN_TABS: readonly DaoPlanTab[] = ["dao_do", "side_trees", "the_way"];

export interface SideTreePlan {
  readonly treeId: string;
  /** One entry per queued rank, in purchase order. */
  readonly nodeIds: readonly string[];
}

export interface WayPlan {
  readonly wayId: string;
  /** Way-local node ids in purchase order; each one touches an open or earlier planned node. */
  readonly nodeIds: readonly number[];
}

export interface DaoPlan {
  /** Character the plan was made for; `null` while the plan is empty. */
  readonly ownerId: string | null;
  readonly mainRoute: readonly number[];
  /** Cluster id -> staged mastery id. */
  readonly stagedMasteries: Readonly<Record<number, string>>;
  readonly side: SideTreePlan | null;
  readonly way: WayPlan | null;
}

export const EMPTY_DAO_PLAN: DaoPlan = { ownerId: null, mainRoute: [], stagedMasteries: {}, side: null, way: null };

let current: DaoPlan = EMPTY_DAO_PLAN;
let worldGeneration = 0;
const listeners = new Set<() => void>();

function isTabEmpty(plan: DaoPlan, tab: DaoPlanTab): boolean {
  if (tab === "dao_do") return plan.mainRoute.length === 0 && Object.keys(plan.stagedMasteries).length === 0;
  return (tab === "side_trees" ? plan.side : plan.way) === null;
}

export function isDaoPlanEmpty(plan: DaoPlan): boolean {
  return DAO_PLAN_TABS.every((tab) => isTabEmpty(plan, tab));
}

/** Replaces the stored plan. An empty one is always stored as `EMPTY_DAO_PLAN`. */
export function writeDaoPlan(next: DaoPlan): void {
  const value = isDaoPlanEmpty(next) ? EMPTY_DAO_PLAN : next;
  if (value === current) return;
  current = value;
  for (const notify of listeners) notify();
}

export function getDaoPlan(): DaoPlan {
  return current;
}

export function subscribeDaoPlan(listener: () => void): () => void {
  listeners.add(listener);
  return () => { listeners.delete(listener); };
}

/** Edits the plan of `ownerId`; a plan left by another character is dropped first. */
export function updateDaoPlan(ownerId: string, edit: (plan: DaoPlan) => DaoPlan): void {
  const base = current.ownerId === ownerId ? current : EMPTY_DAO_PLAN;
  const next = edit(base);
  if (next === base && base === current) return;
  writeDaoPlan({ ...next, ownerId });
}

/** `plan` without what is planned on `tab`; the main tab's route and masteries go together. */
export function withoutDaoPlanTab(plan: DaoPlan, tab: DaoPlanTab): DaoPlan {
  if (isTabEmpty(plan, tab)) return plan;
  if (tab === "dao_do") return { ...plan, mainRoute: [], stagedMasteries: {} };
  return tab === "side_trees" ? { ...plan, side: null } : { ...plan, way: null };
}

/** Bumped when the world is reset or switched, so a commit still running cannot write into the next world's plan. */
export function getDaoPlanGeneration(): number {
  return worldGeneration;
}

/** World reset: drops every plan on every tab, whoever owns it. */
export function clearDaoPlan(): void {
  worldGeneration += 1;
  writeDaoPlan(EMPTY_DAO_PLAN);
}
registerWorldModuleCacheClearer(clearDaoPlan);
