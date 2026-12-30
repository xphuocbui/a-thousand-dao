/**
 * What the shared Dao Do plan costs and changes, per tab and in total (`T-033`).
 *
 * Deltas are summed from the planned marks, ranks and nodes. `DaoDoView.build_deltas` must not be used for this:
 * it describes what the character already owns.
 */

import type { DaoDoView, DaoScaledModDto, DaoWayGraphNodeDto, DaoWayGraphView } from "@ttd/bridge-types";
import type { GraphScenePayload } from "../../../render/dao_do/types.js";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { formatScaledModLine, formatStatTextLine, resolveDaoNodeTitle } from "./dao_card_format.js";
import { DEFAULT_WAY_NODE_COST } from "./dao_catalog_extras.js";
import type { DaoUiCatalogs } from "./dao_data_client.js";
import { wayNodeBlockReason, wayOpenIds } from "./dao_plan_logic.js";
import type { DaoPlan, DaoPlanTab } from "./dao_plan_store.js";
import { resolveDaoRespecCosts } from "./dao_respec_costs.js";
import { buildDecoratedSideNodeModLines, computeSideTreePlanDeltaLines, countPlannedRanks } from "./side_tree_graph.js";

export interface DaoTabPlan {
  readonly tab: DaoPlanTab;
  /** Marks, ranks or Way nodes, without masteries. */
  readonly steps: number;
  readonly masteries: number;
  /** Staged masteries that take a Mastery Point; the others swap an active one. */
  readonly newMasteries?: number;
  /** Spirit Stones Apply burns for swapped masteries; `null` when the host sent no price. */
  readonly reallocateFeeLt?: number | null;
  /** Side-Tree or Way the plan belongs to. */
  readonly targetName?: string;
  /** `steps + masteries`: what the Allocate button counts. */
  readonly items: number;
  /** Shared points Apply spends. */
  readonly pointCost: number;
  /** One line per planned step, for tooltips. */
  readonly lines: readonly string[];
  /** Summed stat changes, in plan order. */
  readonly deltaLines: readonly string[];
  /** Why Apply is refused, or empty. */
  readonly blockReason: string;
  /** Changes with the plan, so an armed confirm never commits something else than it announced. */
  readonly signature: string;
}

export interface DaoPlanOverview {
  readonly byTab: Readonly<Record<DaoPlanTab, DaoTabPlan>>;
  readonly items: number;
  readonly pointCost: number;
}

export interface DaoPlanSummaryInput {
  readonly plan: DaoPlan;
  readonly state: DaoDoView | null;
  readonly mainPayload: GraphScenePayload | null;
  readonly activeWay: DaoWayGraphView | null;
  readonly catalogs: DaoUiCatalogs | null;
  /** Root-purity multiplier per land slug, as reported by the host; a missing land counts as x1. */
  readonly areaScales: ReadonlyMap<string, number>;
  readonly locale: SupportedUiLocale;
}

type PlanMod = Pick<DaoScaledModDto, "stat" | "value"> & { readonly scope?: readonly string[] };

/** Adds up equal stat + scope pairs and formats them in first-seen order. */
export function sumModLines(mods: readonly PlanMod[], locale: SupportedUiLocale): readonly string[] {
  const sums = new Map<string, { stat: string; scope: readonly string[]; value: number }>();
  for (const { stat, value, scope = [] } of mods) {
    const key = `${stat}|${scope.join(",")}`;
    const known = sums.get(key);
    if (known === undefined) sums.set(key, { stat, scope, value });
    else known.value += value;
  }
  return [...sums.values()].filter((m) => Math.abs(m.value) > 1e-9).map((m) => formatScaledModLine(m, locale));
}

const unspentOf = (state: DaoDoView | null): number => Math.max(0, state?.budget.unspent ?? 0);

function pointShortfall(cost: number, state: DaoDoView | null, locale: SupportedUiLocale): string {
  const have = unspentOf(state);
  if (cost <= have) return "";
  return trUiText(
    locale,
    `The plan costs ${cost} points; you have ${have}. Nothing is spent partway.`,
    `Kế hoạch tốn ${cost} điểm; bạn có ${have}. Không trừ điểm nửa chừng.`,
    `规划需 ${cost} 点，你有 ${have} 点。不会只扣一部分。`,
  );
}

/** Mastery Points left; a cluster that swaps its mastery gives its own point back. */
export function masteryPointsRemaining(state: DaoDoView | null): number {
  if (state === null) return 0;
  const used = state.masteries.filter((m) => m.active_mastery_id !== null).length;
  return Math.max(0, state.mastery_remaining ?? (state.mastery_budget ?? 0) - used);
}

function summarizeMain({ plan, state, mainPayload, catalogs, areaScales, locale }: DaoPlanSummaryInput): DaoTabPlan {
  const lines: string[] = [];
  const mods: PlanMod[] = [];
  for (const rawId of plan.mainRoute) {
    const dense = mainPayload?.denseByRaw.get(rawId);
    const name = dense !== undefined ? (mainPayload?.names[dense] ?? "") : "";
    lines.push(`+ ${resolveDaoNodeTitle(name, "small", locale)}`);
    const scale = areaScales.get(dense !== undefined ? (mainPayload?.areas[dense] ?? "") : "") ?? 1;
    for (const m of catalogs?.nodeMetaById.get(rawId)?.mods ?? []) {
      mods.push({ stat: m.stat, value: m.value * scale, ...(m.scope !== undefined ? { scope: m.scope } : {}) });
    }
  }
  const staged = Object.entries(plan.stagedMasteries);
  let newMasteries = 0;
  for (const [key, masteryId] of staged) {
    const slot = state?.masteries.find((m) => m.cluster_id === Number(key));
    if ((slot?.active_mastery_id ?? null) === null) newMasteries += 1;
    const option = catalogs?.masteryGroups.flatMap((g) => g.options).find((o) => o.id === masteryId);
    lines.push(`◆ ${option?.name ?? masteryId}`);
    mods.push(...(option?.mods ?? []));
  }
  const swapped = staged.length - newMasteries;
  const swapUnitLt = resolveDaoRespecCosts(state).mastery;
  const left = masteryPointsRemaining(state);
  const masteryBlock = newMasteries <= left ? "" : trUiText(
    locale,
    `${newMasteries} staged Masteries exceed your ${left} remaining Mastery points.`,
    `${newMasteries} Tinh Thông đang chờ vượt quá ${left} điểm Tinh Thông còn lại.`,
    `待定的 ${newMasteries} 项精通超出剩余的 ${left} 点精通点。`,
  );
  const steps = plan.mainRoute.length;
  return {
    tab: "dao_do", steps, masteries: staged.length, newMasteries, items: steps + staged.length, pointCost: steps, lines,
    reallocateFeeLt: swapped === 0 ? 0 : swapUnitLt !== null ? swapped * swapUnitLt : null,
    deltaLines: sumModLines(mods, locale), blockReason: pointShortfall(steps, state, locale) || masteryBlock,
    signature: JSON.stringify([plan.mainRoute, plan.stagedMasteries]),
  };
}

function summarizeSide({ plan, state, locale }: DaoPlanSummaryInput): DaoTabPlan {
  const nodeIds = plan.side?.nodeIds ?? [];
  const tree = state?.side_trees.find((t) => t.tree_id === plan.side?.treeId);
  const free = Math.max(0, tree?.free_remaining ?? tree?.free_available ?? 0);
  const pointCost = Math.max(0, nodeIds.length - free);
  const deltaLines = (tree?.nodes ?? []).flatMap((n) => {
    const added = countPlannedRanks(nodeIds, n.id);
    return added > 0 ? buildDecoratedSideNodeModLines(n.desc, added, locale).active : [];
  });
  return {
    tab: "side_trees", steps: nodeIds.length, masteries: 0, items: nodeIds.length, pointCost,
    ...(tree !== undefined ? { targetName: tree.title } : {}),
    lines: tree !== undefined ? computeSideTreePlanDeltaLines(tree, nodeIds) : [], deltaLines,
    blockReason: pointShortfall(pointCost, state, locale), signature: JSON.stringify(plan.side),
  };
}

function summarizeWay({ plan, state, activeWay, catalogs, locale }: DaoPlanSummaryInput): DaoTabPlan {
  const nodeIds = plan.way?.nodeIds ?? [];
  const rawPointCost = nodeIds.length * (catalogs?.extras?.wayNodeCost ?? DEFAULT_WAY_NODE_COST);
  const lines: string[] = [];
  const mods: PlanMod[] = [];
  const texts: string[] = [];
  const wayId = plan.way?.wayId;
  const waySummary = state?.unlocked_ways.find((w) => w.way_id === wayId);
  const freeRem = Math.max(0, waySummary?.free_remaining ?? 0);
  const pointCost = Math.max(0, rawPointCost - freeRem);
  const targetName = waySummary?.name ?? wayId ?? "";
  if (plan.way !== null && activeWay?.way_id === plan.way.wayId) {
    for (const id of nodeIds) {
      const node = activeWay.nodes.find((n) => n.id === id);
      lines.push(`+ ${resolveDaoNodeTitle(node?.label, node?.kind ?? "minor", locale)}`);
      if (node?.mods !== undefined && node.mods !== null && node.mods.length > 0) mods.push(...node.mods);
      else for (const text of node?.mod_summaries ?? []) texts.push(formatStatTextLine(text, locale));
    }
  } else if (plan.way !== null) {
    // The plan stays with its Way while another one is on screen; its graph is not loaded then.
    lines.push(targetName);
  }
  return {
    tab: "the_way", steps: nodeIds.length, masteries: 0, items: nodeIds.length, pointCost, lines, targetName,
    deltaLines: [...sumModLines(mods, locale), ...texts],
    blockReason: pointShortfall(pointCost, state, locale), signature: JSON.stringify(plan.way),
  };
}

/** Costs, stat changes and Apply blockers of every tab's plan. */
export function summarizeDaoPlan(input: DaoPlanSummaryInput): DaoPlanOverview {
  const byTab = { dao_do: summarizeMain(input), side_trees: summarizeSide(input), the_way: summarizeWay(input) };
  const all = Object.values(byTab);
  return {
    byTab,
    items: all.reduce((sum, t) => sum + t.items, 0),
    pointCost: all.reduce((sum, t) => sum + t.pointCost, 0),
  };
}

/** `3 marks, 1 Mastery`: the content of one tab's plan. */
export function describeTabPlan({ tab, steps, masteries }: DaoTabPlan, locale: SupportedUiLocale): string {
  const s = steps === 1 ? "" : "s";
  const parts: string[] = [];
  if (steps > 0) {
    parts.push(
      tab === "dao_do"
        ? trUiText(locale, `${steps} mark${s}`, `${steps} dấu ấn`, `${steps} 个道纹`)
        : tab === "side_trees"
          ? trUiText(locale, `${steps} Side-Tree rank${s}`, `${steps} bậc Nhánh Phụ`, `${steps} 级支脉`)
          : trUiText(locale, `${steps} Way node${s}`, `${steps} nút Đại Đạo`, `${steps} 个大道节点`),
    );
  }
  if (masteries > 0) {
    parts.push(trUiText(locale, `${masteries} ${masteries === 1 ? "Mastery" : "Masteries"}`, `${masteries} Tinh Thông`, `${masteries} 项精通`));
  }
  return parts.join(trUiText(locale, ", ", ", ", "、"));
}

/** `3 marks, 1 Mastery, 2 Way nodes · 7 points`: every pending plan. */
export function describeWholePlan(overview: DaoPlanOverview, locale: SupportedUiLocale): string {
  const parts = Object.values(overview.byTab).filter((t) => t.items > 0).map((t) => describeTabPlan(t, locale));
  return `${parts.join(trUiText(locale, ", ", ", ", "、"))} · ${formatPlanPoints(overview.pointCost, locale)}`;
}

/** `1 point` / `4 points`. */
export function formatPlanPoints(points: number, locale: SupportedUiLocale): string {
  return trUiText(locale, `${points} point${points === 1 ? "" : "s"}`, `${points} điểm`, `${points} 点`);
}

/** Points-tooltip lines: each tab's pending plan and what the shared pool keeps after all of them. */
export function describePlanBudget(overview: DaoPlanOverview, state: DaoDoView | null, locale: SupportedUiLocale): readonly string[] {
  if (overview.items === 0) return [];
  const lines: string[] = [];
  for (const t of Object.values(overview.byTab)) {
    if (t.items === 0) continue;
    const what = describeTabPlan(t, locale), cost = formatPlanPoints(t.pointCost, locale);
    lines.push(trUiText(locale, `Pending: ${what} (${cost})`, `Đang chờ: ${what} (${cost})`, `待提交：${what}（${cost}）`));
    if (t.deltaLines.length > 0) lines.push(`  ${t.deltaLines.slice(0, 4).join(" · ")}`);
  }
  const left = unspentOf(state) - overview.pointCost;
  lines.push(
    left >= 0
      ? trUiText(locale, `After all plans: ${left} left in the pool`, `Sau mọi kế hoạch: còn ${left} điểm`, `全部规划后剩余 ${left} 点`)
      : trUiText(locale, `All plans together are ${-left} short`, `Tổng các kế hoạch thiếu ${-left} điểm`, `全部规划合计尚缺 ${-left} 点`),
  );
  return lines;
}

/** Hover-card hint of a Way node: what a click does to the plan, or why the node cannot be planned. */
export function describeWayNodePlan(
  way: DaoWayGraphView | null,
  node: DaoWayGraphNodeDto | null,
  planned: readonly number[],
  hoverRoute: readonly number[],
  state: DaoDoView | null,
  nodeCost: number,
  locale: SupportedUiLocale,
): string {
  if (way === null || node === null || state === null || node.open || node.id === way.start_id) return "";
  if (planned.includes(node.id)) {
    return trUiText(locale, "In the plan · click to take it and later steps out", "Trong kế hoạch · nhấp để bỏ nút này và các bước sau", "已在规划中 · 点击移除此节点及其后步骤");
  }
  const waySummary = state.unlocked_ways.find((w) => w.way_id === way.way_id);
  if (waySummary === undefined) return "";
  const reason = wayNodeBlockReason(way, node, new Set([...wayOpenIds(way), ...planned]), state, locale);
  if (reason.length > 0) return reason;
  if (hoverRoute.length === 0) return "";
  const freeLeftForNext = Math.max(0, (waySummary.free_remaining ?? 0) - planned.length * nodeCost);
  const netCost = Math.max(0, hoverRoute.length * nodeCost - freeLeftForNext);
  if (netCost === 0) {
    return trUiText(locale, "Click to plan (Free · Way Insight)", "Nhấp để dự kiến (Miễn phí · Lĩnh Ngộ)", "点击规划（免费 · 大道悟道）");
  }
  const cost = formatPlanPoints(netCost, locale);
  return trUiText(locale, `Click to plan (${cost})`, `Nhấp để dự kiến (${cost})`, `点击规划（${cost}）`);
}
