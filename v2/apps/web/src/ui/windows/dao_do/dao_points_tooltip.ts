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
import { formatScaledModLine } from "./dao_card_format.js";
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

/** Formats concise pending `build_deltas` preview string (`+12 Attack · +4% Crit`). */
export function formatBuildDeltaSummary(
  daoState: DaoDoView | null,
  locale: SupportedUiLocale = "en",
): string {
  const deltas = daoState?.build_deltas ?? [];
  if (deltas.length === 0) return "";
  return deltas
    .slice(0, 4)
    .map((d) => formatScaledModLine({ stat: d.stat, value: d.delta }, locale))
    .join(" · ");
}

/** Builds rich TooltipLayer-style content for the `dao-budget-pill` Points Counter. */
export function buildPointsTooltipContent(
  daoState: DaoDoView | null,
  catalogs: DaoUiCatalogs | null,
  activeTab: "dao_do" | "side_trees" | "the_way",
  pendingCount: number,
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

  if (pendingCount > 0) {
    const tabLbl =
      activeTab === "side_trees"
        ? trUiText(locale, "Side-Tree plan", "Kế hoạch Nhánh Phụ", "支脉规划")
        : activeTab === "the_way"
          ? trUiText(locale, "Way plan", "Kế hoạch Đại Đạo", "大道规划")
          : trUiText(locale, "Đạo Đồ plan", "Kế hoạch Đạo Đồ", "道图规划");
    lines.push(
      trUiText(
        locale,
        `Pending ${tabLbl}: ${pendingCount} pt(s)`,
        `Đang chờ ${tabLbl}: ${pendingCount} điểm`,
        `待提交${tabLbl}：${pendingCount} 点`,
      ),
    );
    const deltaStr = formatBuildDeltaSummary(daoState, locale);
    if (deltaStr.length > 0) {
      lines.push(`  ${trUiText(locale, "Build delta:", "Biến động:", "构筑变化：")} ${deltaStr}`);
    }
    for (const pl of pendingLines.slice(0, 6)) {
      lines.push(`  ${pl}`);
    }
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
): RichTipContent {
  const remaining = Math.max(0, budget - activeCount);
  const remAfter = Math.max(0, remaining - stagedCount);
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

/** Computes a live 9-pt BFS neighborhood preview for a Start node option. */
export function buildStartPreviewTooltipContent(
  startId: number,
  label: string,
  elementKey: string,
  topology: DaoDoTopologyView | null,
  catalogs: DaoUiCatalogs | null,
  locale: SupportedUiLocale = "en",
): RichTipContent {
  const lines: string[] = [];
  if (topology !== null && topology.node_count > 0) {
    const denseById = new Map<number, number>();
    for (let i = 0; i < topology.node_count; i += 1) {
      const id = topology.node_ids[i];
      if (id !== undefined) denseById.set(id, i);
    }
    const startIdx = denseById.get(startId);
    if (startIdx !== undefined) {
      const adj = new Map<number, number[]>();
      for (let e = 0; e < topology.edge_count; e += 1) {
        const u = topology.edge_from[e];
        const v = topology.edge_to[e];
        if (u === undefined || v === undefined) continue;
        const lu = adj.get(u) ?? [];
        lu.push(v);
        adj.set(u, lu);
        const lv = adj.get(v) ?? [];
        lv.push(u);
        adj.set(v, lv);
      }
      const dist = new Map<number, number>([[startId, 0]]);
      const queue: number[] = [startId];
      let qh = 0;
      while (qh < queue.length) {
        const cur = queue[qh]!;
        qh += 1;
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
      lines.push(
        trUiText(
          locale,
          `Within 9 pts: ${Math.max(0, dist.size - 1)} marks across ${clusters.size} clusters`,
          `Trong 9 điểm: ${Math.max(0, dist.size - 1)} nút qua ${clusters.size} cụm`,
          `9 点范围内：横跨 ${clusters.size} 个星簇共 ${Math.max(0, dist.size - 1)} 节点`,
        ),
      );
      if (notables.length > 0) {
        lines.push(trUiText(locale, `Nearby notables: ${notables.join(", ")}`, `Nút lớn gần: ${notables.join(", ")}`, `附近要穴：${notables.join("、")}`));
      }
      if (keystones.length > 0) {
        lines.push(trUiText(locale, `Nearby keystones: ${keystones.join(", ")}`, `Then chốt gần: ${keystones.join(", ")}`, `附近核心：${keystones.join("、")}`));
      }
      const topStats = [...statFreq.entries()]
        .sort((a, b) => b[1] - a[1])
        .slice(0, 3)
        .map(([k]) => humanizeSlug(k.replace(/_pct$/, "")));
      if (topStats.length > 0) {
        lines.push(trUiText(locale, `Stat focus: ${topStats.join(", ")}`, `Trọng tâm: ${topStats.join(", ")}`, `属性侧重：${topStats.join("、")}`));
      }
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
