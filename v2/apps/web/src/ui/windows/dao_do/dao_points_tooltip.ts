/**
 * Pure rich hover/focus tooltip builders for the Đạo Đồ toolbar:
 * - Points Counter breakdown (`shared pool`, `next_sources`, pending plan delta, `bt_tree` soft-knee, held/suppressed capabilities)
 * - Mastery Badge tooltip (`remaining/budget`, staged count, curve, active/staged masteries)
 * - Start Node 9-pt preview tooltip (`node_count`, clusters, nearby notables/keystones, stat focus)
 * - Apply Button tooltip (pending plan summary & delta lines)
 *
 * Strictly zero React, zero DOM, zero raw color literals, zero unsafe casts, LF only.
 */

import type { DaoDoTopologyView, DaoDoView } from "@ttd/bridge-types";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { humanizeSlug } from "../../components/panel_styles.js";
import { formatMasteryCurve } from "./dao_catalog_extras.js";
import type { DaoUiCatalogs } from "./dao_data_client.js";

export interface RichTipContent {
  readonly title: string;
  readonly fact: string;
  readonly summary: string;
  readonly lines: readonly string[];
}

const BT_SOFT_KNEE_K = 8.0;

/** Computes breakthrough diminishing-returns curve value `k * (1 - exp(-raw / k))`. */
export function computeBtSoftKnee(rawSum: number, k = BT_SOFT_KNEE_K): number {
  const safe = Math.max(0, rawSum);
  return k * (1 - Math.exp(-safe / Math.max(1e-4, k)));
}

/** Builds rich TooltipLayer-style content for the `dao-budget-pill` Points Counter. */
export function buildPointsTooltipContent(
  daoState: DaoDoView | null,
  catalogs: DaoUiCatalogs | null,
  /** Pending plans and their cost (`describePlanBudget`). */
  pendingLines: readonly string[],
  locale: SupportedUiLocale = "en",
): RichTipContent {
  const budget = daoState?.budget ?? { total: 0, open: 0, side: 0, way: 0, unspent: 0 };
  const lines: string[] = [
    trUiText(
      locale,
      `Shared pool: ${budget.total} total = ${budget.open} Đạo Đồ + ${budget.side} Side + ${budget.way} Way + ${budget.unspent} unspent`,
      `Quỹ chung: ${budget.total} tổng = ${budget.open} Đạo Đồ + ${budget.side} Phụ + ${budget.way} Đạo + ${budget.unspent} chưa dùng`,
      `共享点数池：总计 ${budget.total} = 道图 ${budget.open} + 支脉 ${budget.side} + 大道 ${budget.way} + 未分配 ${budget.unspent}`,
    ),
    trUiText(
      locale,
      "Next sources: Realm breakthroughs, tribulations, side-tree mastery, and Dao Way milestones.",
      "Nguồn tiếp theo: Đột phá cảnh giới, độ kiếp, tinh thông nhánh phụ và mốc Đại Đạo.",
      "后续来源：境界突破、渡劫、支脉精通与大道里程碑。",
    ),
  ];

  lines.push(...pendingLines);

  const waySubRem = Math.max(0, daoState?.way_insight_subsidy_remaining ?? 0);
  if (waySubRem > 0) {
    lines.push(
      trUiText(
        locale,
        `Way Insight subsidy: ${waySubRem} free Way pt(s) remaining (not charged to shared pool).`,
        `Trợ cấp Lĩnh Ngộ Đại Đạo: còn ${waySubRem} điểm Đại Đạo miễn phí (không trừ quỹ chung).`,
        `大道悟道补贴：剩余 ${waySubRem} 点免费大道点数（不消耗共享点数池）。`,
      ),
    );
  }
  const freeTokens = Math.max(0, daoState?.free_respec_tokens ?? 0);
  if (daoState?.respec_unit_cost_lt === 0) {
    lines.push(
      trUiText(
        locale,
        "Qi Refining respec: Free (0 LT, 0 pills; tokens preserved).",
        "Tẩy điểm Luyện Khí: Miễn phí (0 LT, 0 đan; giữ nguyên lệnh tẩy).",
        "炼气期洗点：免费（0 灵石、0 丹药；保留免费洗点令牌）。",
      ),
    );
  } else if (freeTokens > 0) {
    lines.push(
      trUiText(
        locale,
        `Breakthrough free respec tokens: ${freeTokens} (waives LT fee on next paid respec).`,
        `Lệnh tẩy miễn phí khi đột phá: ${freeTokens} (miễn phí LT lần tẩy có phí kế tiếp).`,
        `突破免费洗点令牌：${freeTokens} 枚（抵免下一次付费洗点灵石）。`,
      ),
    );
  }

  let btRaw = 0;
  if (daoState !== null && catalogs !== null) {
    for (const nid of daoState.open_nodes) {
      const meta = catalogs.nodeMetaById.get(nid);
      for (const m of meta?.mods ?? []) {
        if (m.stat === "breakthrough_chance") btRaw += m.value;
      }
    }
  }
  const btCurved = computeBtSoftKnee(btRaw);
  lines.push(
    trUiText(
      locale,
      `Breakthrough curve: +${btRaw.toFixed(1)}% raw → +${btCurved.toFixed(1)}% effective (diminishing returns)`,
      `Đường cong đột phá: +${btRaw.toFixed(1)}% gốc → +${btCurved.toFixed(1)}% thực tế (giảm dần)`,
      `突破曲线：原始 +${btRaw.toFixed(1)}% → 实际 +${btCurved.toFixed(1)}%（边际递减）`,
    ),
  );
  lines.push(
    trUiText(
      locale,
      `  Soft-knee ceiling approaches +${BT_SOFT_KNEE_K.toFixed(0)}% from tree marks.`,
      `  Ngưỡng cong mềm tiến dần tới +${BT_SOFT_KNEE_K.toFixed(0)}% từ dấu ấn Đạo Đồ.`,
      `  软上限趋近于道图提供的 +${BT_SOFT_KNEE_K.toFixed(0)}%。`,
    ),
  );

  const capIds = daoState?.capabilities ?? [];
  if (capIds.length === 0) {
    lines.push(
      trUiText(locale, "Capabilities: none held yet.", "Năng lực: chưa sở hữu.", "能力：暂未解锁。"),
    );
  } else {
    lines.push(
      trUiText(
        locale,
        `Held capabilities (${capIds.length}):`,
        `Năng lực đang giữ (${capIds.length}):`,
        `已持有能力（${capIds.length}）：`,
      ),
    );
    for (const cid of capIds.slice(0, 6)) {
      const info = catalogs?.capabilitiesById.get(cid);
      const name = info?.name ?? `Cap #${cid}`;
      lines.push(info?.desc ? `  ${name}: ${info.desc}` : `  ${name}`);
    }
  }

  return {
    title: trUiText(locale, "Đạo Đồ Points (Shared Pool)", "Điểm Đạo Đồ (Quỹ Chung)", "道图点数（共享池）"),
    fact: trUiText(
      locale,
      `${budget.unspent} unspent · Đạo Đồ ${budget.open} · Side ${budget.side} · Way ${budget.way}`,
      `${budget.unspent} chưa dùng · Đạo Đồ ${budget.open} · Phụ ${budget.side} · Đạo ${budget.way}`,
      `未分配 ${budget.unspent} · 道图 ${budget.open} · 支 ${budget.side} · 道 ${budget.way}`,
    ),
    summary: trUiText(
      locale,
      "Đạo Đồ, Side-Trees, and The Way draw from one shared cultivation insight pool.",
      "Đạo Đồ, Nhánh Phụ và Đại Đạo dùng chung một quỹ điểm ngộ đạo.",
      "道图、支脉与大道共享同一悟道点数池。",
    ),
    lines,
  };
}

/** Builds rich TooltipLayer-style content for the Mastery Badge. */
export function buildMasteryBadgeTooltipContent(
  daoState: DaoDoView | null,
  catalogs: DaoUiCatalogs | null,
  budget: number,
  activeCount: number,
  stagedCount: number,
  locale: SupportedUiLocale = "en",
  /** Staged masteries that take a point; a swap of an active one does not. */
  newStagedCount = stagedCount,
): RichTipContent {
  const remaining = Math.max(0, budget - activeCount);
  const remAfter = Math.max(0, remaining - newStagedCount);
  const curve = formatMasteryCurve(catalogs?.extras?.masteryMeta.budgetByRealm);
  const lines: string[] = [
    trUiText(
      locale,
      "Click badge to toggle Mastery Mode and highlight eligible clusters on the canvas.",
      "Nhấp huy hiệu để bật/tắt Chế độ Tinh Thông và làm sáng các cụm đủ điều kiện.",
      "点击徽章切换精通模式，在星盘上高亮可选星簇。",
    ),
    trUiText(
      locale,
      `Realm budget curve: ${curve}`,
      `Đường cong điểm theo cảnh giới: ${curve}`,
      `各境界精通点数曲线：${curve}`,
    ),
  ];

  const activeSlots = (daoState?.masteries ?? []).filter((m) => m.active_mastery_id !== null);
  if (activeSlots.length === 0 && stagedCount === 0) {
    lines.push(trUiText(locale, "No active masteries yet.", "Chưa chọn Tinh Thông nào.", "暂未激活任何精通。"));
  } else {
    if (activeSlots.length > 0) {
      lines.push(
        trUiText(
          locale,
          `Active masteries (${activeSlots.length}):`,
          `Tinh Thông đang dùng (${activeSlots.length}):`,
          `已激活精通（${activeSlots.length}）：`,
        ),
      );
      for (const m of activeSlots.slice(0, 8)) {
        const gName = catalogs?.extras?.masteryMeta.groupNameById.get(m.group_id) ?? humanizeSlug(m.group_id);
        const grp = catalogs?.masteryGroupById.get(m.group_id);
        const optName = grp?.options.find((o) => o.id === m.active_mastery_id)?.name ?? humanizeSlug(m.active_mastery_id ?? "");
        lines.push(`  ◆ ${gName}: ${optName}`);
      }
    }
    if (stagedCount > 0) {
      lines.push(
        trUiText(locale, `Staged (${stagedCount}) pending Apply.`, `Đang chờ áp dụng (${stagedCount}).`, `待应用（${stagedCount}）。`),
      );
    }
  }

  return {
    title: trUiText(locale, "Cluster Mastery", "Tinh Thông Cụm", "星簇精通"),
    fact: stagedCount > 0
      ? trUiText(
          locale,
          `${remAfter}/${budget} left (${stagedCount} staged · ${activeCount} active)`,
          `Còn ${remAfter}/${budget} (${stagedCount} chờ · ${activeCount} đang dùng)`,
          `剩余 ${remAfter}/${budget}（待定 ${stagedCount} · 已用 ${activeCount}）`,
        )
      : trUiText(
          locale,
          `${remaining}/${budget} remaining (${activeCount} active)`,
          `Còn ${remaining}/${budget} (${activeCount} đang dùng)`,
          `剩余 ${remaining}/${budget}（已用 ${activeCount}）`,
        ),
    summary: trUiText(
      locale,
      "Unlock a notable in a cluster to claim one globally unique Mastery option.",
      "Mở một nút lớn trong cụm để chọn một Tinh Thông duy nhất toàn Đạo Đồ.",
      "点亮星簇中的要穴即可选择一项全局唯一的精通。",
    ),
    lines,
  };
}

export interface StartNeighborhood9Pt {
  readonly markCount: number;
  readonly clusterCount: number;
  readonly notables: readonly string[];
  readonly keystones: readonly string[];
  readonly topStatKeys: readonly string[];
}

interface StartTopologyIndex {
  readonly denseById: ReadonlyMap<number, number>;
  readonly adj: ReadonlyMap<number, readonly number[]>;
}

const startTopologyCache = new WeakMap<DaoDoTopologyView, StartTopologyIndex>();
const startBfsCacheByTopology = new WeakMap<
  DaoDoTopologyView,
  WeakMap<object, Map<number, StartNeighborhood9Pt>>
>();
const NO_CATALOGS_KEY: object = {};
let startBfsComputeCount = 0;

/** Diagnostic counter for unit tests verifying memoized 9-pt Start BFS cache hits (`T-034`). */
export function getStartBfsComputeCount(): number {
  return startBfsComputeCount;
}

function getStartTopologyIndex(topology: DaoDoTopologyView): StartTopologyIndex {
  const cached = startTopologyCache.get(topology);
  if (cached !== undefined) return cached;
  const denseById = new Map<number, number>();
  for (let i = 0; i < topology.node_count; i += 1) {
    const id = topology.node_ids[i];
    if (id !== undefined) denseById.set(id, i);
  }
  const adj = new Map<number, number[]>();
  for (let e = 0; e < topology.edge_count; e += 1) {
    const u = topology.edge_from[e];
    const v = topology.edge_to[e];
    if (u === undefined || v === undefined) continue;
    const lu = adj.get(u);
    if (lu === undefined) adj.set(u, [v]);
    else lu.push(v);
    const lv = adj.get(v);
    if (lv === undefined) adj.set(v, [u]);
    else lv.push(u);
  }
  const idx: StartTopologyIndex = { denseById, adj };
  startTopologyCache.set(topology, idx);
  return idx;
}

/** Memoized 9-pt BFS neighborhood summary for a Start node, keyed by `(topology, catalogs, startId)`. */
export function computeStartNeighborhood9Pt(
  startId: number,
  topology: DaoDoTopologyView | null,
  catalogs: DaoUiCatalogs | null,
): StartNeighborhood9Pt | null {
  if (topology === null || topology.node_count <= 0) return null;
  let byCatalog = startBfsCacheByTopology.get(topology);
  if (byCatalog === undefined) {
    byCatalog = new WeakMap();
    startBfsCacheByTopology.set(topology, byCatalog);
  }
  const catKey: object = catalogs ?? NO_CATALOGS_KEY;
  let byStart = byCatalog.get(catKey);
  if (byStart === undefined) {
    byStart = new Map();
    byCatalog.set(catKey, byStart);
  }
  const cached = byStart.get(startId);
  if (cached !== undefined) return cached;

  const { denseById, adj } = getStartTopologyIndex(topology);
  if (!denseById.has(startId)) return null;
  startBfsComputeCount += 1;
  const dist = new Map<number, number>([[startId, 0]]);
  const queue: number[] = [startId];
  for (let qh = 0; qh < queue.length; qh += 1) {
    const cur = queue[qh]!;
    const d = dist.get(cur) ?? 0;
    if (d >= 9) continue;
    for (const nxt of adj.get(cur) ?? []) {
      if (!dist.has(nxt)) {
        dist.set(nxt, d + 1);
        queue.push(nxt);
      }
    }
  }
  const clusters = new Set<number>();
  const notables: string[] = [];
  const keystones: string[] = [];
  const statFreq = new Map<string, number>();
  for (const nid of dist.keys()) {
    const idx = denseById.get(nid);
    if (idx === undefined) continue;
    const cid = topology.node_clusters[idx] ?? 0;
    if (cid > 0) clusters.add(cid);
    const kind = (topology.node_kinds[idx] ?? "").toLowerCase();
    const nm = (topology.node_names[idx] ?? "").trim();
    if (kind === "notable" && nm.length > 0 && notables.length < 4) notables.push(nm);
    if (kind === "keystone" && nm.length > 0 && keystones.length < 3) keystones.push(nm);
    const meta = catalogs?.nodeMetaById.get(nid);
    for (const sk of meta?.statKeys ?? []) {
      statFreq.set(sk, (statFreq.get(sk) ?? 0) + 1);
    }
  }
  const topStatKeys = [...statFreq.entries()]
    .sort((a, b) => b[1] - a[1])
    .slice(0, 3)
    .map(([k]) => k);
  const summary: StartNeighborhood9Pt = {
    markCount: Math.max(0, dist.size - 1),
    clusterCount: clusters.size,
    notables,
    keystones,
    topStatKeys,
  };
  byStart.set(startId, summary);
  return summary;
}

/** Computes a memoized 9-pt BFS neighborhood preview for a Start node option (`T-034`). */
export function buildStartPreviewTooltipContent(
  startId: number,
  label: string,
  elementKey: string,
  topology: DaoDoTopologyView | null,
  catalogs: DaoUiCatalogs | null,
  locale: SupportedUiLocale = "en",
): RichTipContent {
  const lines: string[] = [];
  const summary = computeStartNeighborhood9Pt(startId, topology, catalogs);
  if (summary !== null) {
    lines.push(
      trUiText(
        locale,
        `Within 9 pts: ${summary.markCount} marks across ${summary.clusterCount} clusters`,
        `Trong 9 điểm: ${summary.markCount} nút qua ${summary.clusterCount} cụm`,
        `9 点范围内：横跨 ${summary.clusterCount} 个星簇共 ${summary.markCount} 节点`,
      ),
    );
    if (summary.notables.length > 0) {
      lines.push(trUiText(locale, `Nearby notables: ${summary.notables.join(", ")}`, `Nút lớn gần: ${summary.notables.join(", ")}`, `附近要穴：${summary.notables.join("、")}`));
    }
    if (summary.keystones.length > 0) {
      lines.push(trUiText(locale, `Nearby keystones: ${summary.keystones.join(", ")}`, `Then chốt gần: ${summary.keystones.join(", ")}`, `附近核心：${summary.keystones.join("、")}`));
    }
    if (summary.topStatKeys.length > 0) {
      const topStats = summary.topStatKeys.map((k) => humanizeSlug(k.replace(/_pct$/, "")));
      lines.push(trUiText(locale, `Stat focus: ${topStats.join(", ")}`, `Trọng tâm: ${topStats.join(", ")}`, `属性侧重：${topStats.join("、")}`));
    }
  }

  return {
    title: label,
    fact: humanizeSlug(elementKey),
    summary: trUiText(
      locale,
      "Choose your starting homeland on the Đạo Đồ before placing your first mark.",
      "Chọn điểm khởi đầu trên Đạo Đồ trước khi đặt dấu ấn đầu tiên.",
      "在首次点亮道纹前选择您的道图起点。",
    ),
    lines,
  };
}

/** Builds Apply button hover tooltip content. */
export function buildApplyTooltipContent(
  pendingCount: number,
  activeTab: "dao_do" | "side_trees" | "the_way",
  deltaSummary: string,
  pendingLines: readonly string[],
  locale: SupportedUiLocale = "en",
): RichTipContent {
  const summary =
    activeTab === "side_trees"
      ? trUiText(locale, "Commits queued Side-Tree ranks from the shared pool.", "Xác nhận các bậc Nhánh Phụ đang chờ.", "提交待定的支脉等级规划。")
      : activeTab === "the_way"
        ? trUiText(locale, "Commits queued Dao Way nodes from the shared pool.", "Xác nhận các nút Đại Đạo đang chờ.", "提交待定的大道节点规划。")
        : trUiText(locale, "Allocates your planned route on the main Đạo Đồ.", "Phân bổ lộ trình dự kiến trên Đạo Đồ chính.", "提交主道图上的规划路径。");
  const lines: string[] = [];
  if (deltaSummary.length > 0) lines.push(deltaSummary);
  for (const l of pendingLines.slice(0, 5)) lines.push(l);
  return {
    title: trUiText(locale, "Apply Plan", "Áp Dụng Kế Hoạch", "应用规划"),
    fact: trUiText(locale, `${pendingCount} queued`, `${pendingCount} đang chờ`, `待定 ${pendingCount}`),
    summary: pendingCount === 0
      ? trUiText(locale, "No uncommitted plan items queued yet.", "Chưa có mục nào trong kế hoạch chờ.", "当前没有待提交的规划。")
      : summary,
    lines,
  };
}
