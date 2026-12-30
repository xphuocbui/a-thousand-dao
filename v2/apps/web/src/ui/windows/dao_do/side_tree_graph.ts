/**
 * Pure DAG layout, connectivity guard, spatial keyboard navigation, and live plan-delta
 * helpers for `SideTreePanel.tsx` / `SideTreeCanvas.tsx` mirroring `dao_do/side_tree_view.gd`.
 * Zero React, zero DOM, zero raw color literals, zero unsafe casts, LF only.
 */

import type { DaoSideTreeDto, DaoSideTreeNodeDto } from "@ttd/bridge-types";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";

export interface SideTreeLayoutNode {
  readonly node: DaoSideTreeNodeDto;
  readonly cx: number;
  readonly cy: number;
  readonly radius: number;
  readonly isCapstone: boolean;
}

export interface SideTreeLayoutEdge {
  readonly fromId: string;
  readonly toId: string;
  readonly x1: number;
  readonly y1: number;
  readonly x2: number;
  readonly y2: number;
  readonly status: "open" | "planned" | "locked";
}

export interface SideTreePlanCheck {
  readonly ok: boolean;
  readonly reason: string;
}

export interface SideTreeUnallocateCheck {
  readonly ok: boolean;
  readonly reasonCode: "" | "unknown_node" | "not_allocated" | "would_disconnect";
  readonly disconnectedCount: number;
  /** `null` when the host sent no price. */
  readonly costLt: number | null;
  readonly refundsShared: boolean;
}

/** Node radius by kind matching v1 `_SideTreeCanvas._node_radius`. */
export function sideTreeNodeRadius(kind: string): number {
  const k = kind.trim().toLowerCase();
  if (k === "keystone" || k === "capstone") return 26;
  if (k === "root") return 24;
  if (k === "notable") return 22;
  return 18;
}

/** Computes effective node ranks after applying the pending multi-step plan queue. */
export function computeEffectiveSideRanks(
  nodes: readonly DaoSideTreeNodeDto[],
  planNodeIds: readonly string[],
): Map<string, number> {
  const out = new Map<string, number>();
  for (const nd of nodes) out.set(nd.id, Math.max(0, nd.rank));
  for (const pid of planNodeIds) {
    out.set(pid, (out.get(pid) ?? 0) + 1);
  }
  return out;
}

/** Counts how many pending ranks are queued for a single node ID. */
export function countPlannedRanks(planNodeIds: readonly string[], nodeId: string): number {
  let n = 0;
  for (const pid of planNodeIds) {
    if (pid === nodeId) n += 1;
  }
  return n;
}

/** Projects normalized `(x, y)` coordinates onto SVG canvas space with safe padding & fallback. */
export function computeSideTreeLayout(
  nodes: readonly DaoSideTreeNodeDto[],
  width: number,
  height: number,
  planNodeIds: readonly string[] = [],
): { readonly nodes: readonly SideTreeLayoutNode[]; readonly edges: readonly SideTreeLayoutEdge[] } {
  if (nodes.length === 0) return { nodes: [], edges: [] };
  const padX = 72;
  const padY = 58;
  const usableW = Math.max(120, width - padX * 2);
  const usableH = Math.max(120, height - padY * 2);

  let minX = Number.POSITIVE_INFINITY;
  let maxX = Number.NEGATIVE_INFINITY;
  let minY = Number.POSITIVE_INFINITY;
  let maxY = Number.NEGATIVE_INFINITY;
  for (const nd of nodes) {
    if (nd.x < minX) minX = nd.x;
    if (nd.x > maxX) maxX = nd.x;
    if (nd.y < minY) minY = nd.y;
    if (nd.y > maxY) maxY = nd.y;
  }
  const hasSpread = maxX - minX > 1e-4 || maxY - minY > 1e-4;
  const spanX = Math.max(1e-4, maxX - minX);
  const spanY = Math.max(1e-4, maxY - minY);
  const useNormalized = hasSpread && minX >= -0.05 && maxX <= 1.05 && minY >= -0.05 && maxY <= 1.05;

  const layoutNodes: SideTreeLayoutNode[] = nodes.map((nd, idx) => {
    let nx: number;
    let ny: number;
    if (!hasSpread) {
      const cols = Math.min(3, Math.max(1, Math.ceil(Math.sqrt(nodes.length))));
      const col = idx % cols;
      const row = Math.floor(idx / cols);
      const totalRows = Math.max(1, Math.ceil(nodes.length / cols));
      nx = cols === 1 ? 0.5 : col / (cols - 1);
      ny = totalRows === 1 ? 0.5 : 1 - row / (totalRows - 1);
    } else if (useNormalized) {
      nx = nd.x;
      ny = nd.y;
    } else {
      nx = (nd.x - minX) / spanX;
      ny = (nd.y - minY) / spanY;
    }
    const kind = nd.kind.trim().toLowerCase();
    return {
      node: nd,
      cx: Math.round((padX + nx * usableW) * 10) / 10,
      cy: Math.round((padY + ny * usableH) * 10) / 10,
      radius: sideTreeNodeRadius(kind),
      isCapstone: kind === "keystone" || kind === "capstone",
    };
  });

  const posById = new Map<string, SideTreeLayoutNode>();
  const baseRanks = new Map<string, number>();
  for (const ln of layoutNodes) {
    posById.set(ln.node.id, ln);
    baseRanks.set(ln.node.id, Math.max(0, ln.node.rank));
  }
  const effRanks = computeEffectiveSideRanks(nodes, planNodeIds);

  const edges: SideTreeLayoutEdge[] = [];
  for (const ln of layoutNodes) {
    const childId = ln.node.id;
    const cb = baseRanks.get(childId) ?? 0;
    const ce = effRanks.get(childId) ?? 0;
    for (const pid of ln.node.parents) {
      const par = posById.get(pid);
      if (!par) continue;
      const pb = baseRanks.get(pid) ?? 0;
      const pe = effRanks.get(pid) ?? 0;
      const status: SideTreeLayoutEdge["status"] =
        cb > 0 && pb > 0 ? "open" : ce > 0 && pe > 0 ? "planned" : "locked";
      edges.push({
        fromId: pid,
        toId: childId,
        x1: par.cx,
        y1: par.cy,
        x2: ln.cx,
        y2: ln.cy,
        status,
      });
    }
  }
  return { nodes: layoutNodes, edges };
}

/** Finds nearest node in directional `(dx, dy)` cone for Arrow-key navigation. */
export function findSideTreeNeighbor(
  layoutNodes: readonly SideTreeLayoutNode[],
  fromNodeId: string | null,
  dx: number,
  dy: number,
): string | null {
  if (layoutNodes.length === 0) return null;
  const len = Math.hypot(dx, dy);
  if (len === 0) return null;
  const ux = dx / len;
  const uy = dy / len;
  const origin = fromNodeId !== null ? layoutNodes.find((n) => n.node.id === fromNodeId) : undefined;
  if (!origin) return layoutNodes[0]?.node.id ?? null;

  let bestId: string | null = null;
  let bestScore = Number.POSITIVE_INFINITY;
  for (const item of layoutNodes) {
    if (item.node.id === origin.node.id) continue;
    const vx = item.cx - origin.cx;
    const vy = item.cy - origin.cy;
    const dist = Math.hypot(vx, vy);
    if (dist < 1e-3) continue;
    const dot = (vx * ux + vy * uy) / dist;
    if (dot < 0.45) continue;
    const score = dist / Math.max(0.1, dot * dot * dot * dot);
    if (score < bestScore) {
      bestScore = score;
      bestId = item.node.id;
    }
  }
  return bestId;
}

/** Checks whether one more rank can be queued onto `nodeId` respecting parents, max rank, and budget. */
export function canPlanSideTreeNode(
  tree: DaoSideTreeDto,
  planNodeIds: readonly string[],
  nodeId: string,
  sharedUnspent: number,
  locale: SupportedUiLocale = "en",
): SideTreePlanCheck {
  const nd = tree.nodes.find((n) => n.id === nodeId);
  if (!nd) {
    return { ok: false, reason: trUiText(locale, "Unknown node.", "Không tìm thấy nút.", "未知节点。") };
  }
  const effRanks = computeEffectiveSideRanks(tree.nodes, planNodeIds);
  const curEff = effRanks.get(nodeId) ?? 0;
  if (curEff >= nd.max_rank) {
    return { ok: false, reason: trUiText(locale, "Maximum rank reached.", "Đã đạt bậc tối đa.", "已达最高等级。") };
  }
  if (nd.parents.length > 0 && !nd.parents.some((pid) => (effRanks.get(pid) ?? 0) > 0)) {
    return {
      ok: false,
      reason: trUiText(locale, "Allocate a parent node first.", "Hãy mở nút cha trước.", "请先点亮前置节点。"),
    };
  }
  const freeRem = Math.max(0, tree.free_remaining ?? tree.free_available ?? 0);
  const availBudget = freeRem + Math.max(0, sharedUnspent);
  if (planNodeIds.length >= availBudget) {
    return {
      ok: false,
      reason: trUiText(locale, "Not enough points left in pool.", "Không đủ điểm còn lại.", "可用点数不足。"),
    };
  }
  return { ok: true, reason: "" };
}

/**
 * BFS leaf-connectivity guard matching v1 `side_tree_view.gd:1150-1228`.
 * Refuses unallocating the last rank of a node if doing so would disconnect allocated descendants.
 */
export function evaluateSideTreeUnallocate(
  tree: DaoSideTreeDto,
  nodeId: string,
  /** Host price of one shared-pool rank; `null` when it sent none. */
  baseRespecCostLt: number | null,
): SideTreeUnallocateCheck {
  const nodeMap = new Map<string, DaoSideTreeNodeDto>();
  const childrenMap = new Map<string, string[]>();
  const roots: string[] = [];
  const ranks = new Map<string, number>();

  for (const nd of tree.nodes) {
    nodeMap.set(nd.id, nd);
    const rk = Math.max(0, nd.rank);
    if (rk > 0) ranks.set(nd.id, rk);
    if (nd.parents.length === 0) roots.push(nd.id);
    for (const pid of nd.parents) {
      const list = childrenMap.get(pid) ?? [];
      list.push(nd.id);
      childrenMap.set(pid, list);
    }
  }
  if (!nodeMap.has(nodeId)) {
    return { ok: false, reasonCode: "unknown_node", disconnectedCount: 0, costLt: 0, refundsShared: false };
  }
  const curRank = ranks.get(nodeId) ?? 0;
  if (curRank <= 0) {
    return { ok: false, reasonCode: "not_allocated", disconnectedCount: 0, costLt: 0, refundsShared: false };
  }
  if (curRank === 1) {
    const remain = new Set<string>();
    for (const [k, v] of ranks) {
      if (k !== nodeId && v >= 1) remain.add(k);
    }
    if (remain.size > 0) {
      const visited = new Set<string>();
      const queue: string[] = [];
      for (const rid of roots) {
        if (remain.has(rid) && !visited.has(rid)) {
          visited.add(rid);
          queue.push(rid);
        }
      }
      let qh = 0;
      while (qh < queue.length) {
        const cur = queue[qh]!;
        qh += 1;
        for (const ch of childrenMap.get(cur) ?? []) {
          if (remain.has(ch) && !visited.has(ch)) {
            visited.add(ch);
            queue.push(ch);
          }
        }
      }
      if (visited.size < remain.size) {
        return {
          ok: false,
          reasonCode: "would_disconnect",
          disconnectedCount: remain.size - visited.size,
          costLt: 0,
          refundsShared: false,
        };
      }
    }
  }
  const spent = Math.max(0, tree.points_spent);
  const freeSpent = Math.max(0, tree.free_spent);
  const refundsShared = spent > freeSpent;
  return {
    ok: true,
    reasonCode: "",
    disconnectedCount: 0,
    costLt: refundsShared ? baseRespecCostLt : 0,
    refundsShared,
  };
}

/** Splits a node `desc` string into decorated per-rank lines and scaled active-rank lines. */
export function buildDecoratedSideNodeModLines(
  desc: string,
  effRank: number,
  locale: SupportedUiLocale = "en",
): { readonly perRank: readonly string[]; readonly active: readonly string[] } {
  const parts = desc
    .split(/[;·•\n]+/)
    .map((s) => s.trim())
    .filter((s) => s.length > 0);
  if (parts.length === 0) return { perRank: [], active: [] };
  const active: string[] = [];
  if (effRank > 0) {
    for (const line of parts) {
      const m = /^([+-]?\d+(?:\.\d+)?)(%?\s+)(.+)$/.exec(line);
      if (m !== null) {
        const num = Number(m[1]) * effRank;
        const formatted = Number.isInteger(num) ? String(num) : num.toFixed(1);
        const sign = num > 0 ? "+" : "";
        active.push(`${sign}${formatted}${m[2]}${m[3]}`);
      } else {
        active.push(`${line} (×${effRank})`);
      }
    }
  }
  return {
    perRank: parts.map((p) =>
      trUiText(locale, `${p} / rank`, `${p} / bậc`, `${p} / 级`),
    ),
    active,
  };
}

/** Computes concise live `build_delta` preview lines for a pending Side-Tree plan (+ optional hover). */
export function computeSideTreePlanDeltaLines(
  tree: DaoSideTreeDto,
  planNodeIds: readonly string[],
  hoverNodeId: string | null = null,
): readonly string[] {
  const counts = new Map<string, number>();
  for (const id of planNodeIds) counts.set(id, (counts.get(id) ?? 0) + 1);
  if (hoverNodeId !== null && !counts.has(hoverNodeId)) {
    const nd = tree.nodes.find((n) => n.id === hoverNodeId);
    if (nd && nd.rank < nd.max_rank) counts.set(hoverNodeId, 1);
  }
  const lines: string[] = [];
  for (const [nid, added] of counts) {
    const nd = tree.nodes.find((n) => n.id === nid);
    if (!nd) continue;
    lines.push(`+${added} ${nd.name}${nd.desc ? ` — ${nd.desc}` : ""}`);
  }
  return lines;
}

/** Generates regular polygon points string (diamond/octagon/star) centered at `(cx, cy)`. */
export function buildNodePolygonPoints(
  kind: string,
  cx: number,
  cy: number,
  r: number,
): string {
  const k = kind.trim().toLowerCase();
  const isStar = k === "keystone" || k === "capstone";
  const count = k === "root" ? 4 : isStar ? 16 : 8;
  const rot = k === "notable" ? Math.PI / 8 : -Math.PI * 0.5;
  const pts: string[] = [];
  for (let i = 0; i < count; i += 1) {
    const ang = (i * Math.PI * 2) / count + rot;
    const rad = isStar && i % 2 === 1 ? r * 0.78 : r;
    pts.push(`${(cx + Math.cos(ang) * rad).toFixed(1)},${(cy + Math.sin(ang) * rad).toFixed(1)}`);
  }
  return pts.join(" ");
}
