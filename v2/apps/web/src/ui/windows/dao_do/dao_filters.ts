/**
 * Pure search/filter helpers (`TextNorm.fold()`) and `TooltipView` builders
 * for Dao Do nodes and 301-Way nodes. Zero React, zero Three.js, zero `#hex`.
 */

import type { Breakdown, DaoWayGraphNodeDto, TooltipView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import {
  NODE_FLAG_GATED,
  NODE_FLAG_HAS_CAP,
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_ROAD,
  NODE_KIND_START,
  type GraphScenePayload,
} from "../../../render/dao_do/types.js";
import type { DaoUiCatalogs } from "./dao_data_client.js";

export type DaoKindFilter = "all" | "notable" | "keystone" | "mastery" | "capability";

export const DAO_ELEMENT_FILTERS: ReadonlyArray<{ readonly id: string; readonly label: string }> = [
  { id: "all", label: "All lands" },
  { id: "hoa", label: "Fire (Hỏa)" },
  { id: "tho", label: "Earth (Thổ)" },
  { id: "kim", label: "Metal (Kim)" },
  { id: "thuy", label: "Water (Thủy)" },
  { id: "moc", label: "Wood (Mộc)" },
  { id: "quang", label: "Light (Quang)" },
  { id: "am", label: "Dark (Ám)" },
  { id: "loi", label: "Thunder (Lôi)" },
  { id: "phong", label: "Wind (Phong)" },
  { id: "chaos", label: "Chaos (Hỗn Độn)" },
];

export function computeFilteredMatches(
  payload: GraphScenePayload,
  catalogs: DaoUiCatalogs,
  foldedQuery: string,
  kindFilter: DaoKindFilter,
  elementFilter: string,
): { readonly matchIds: Set<number> | null; readonly orderedMatches: number[] } {
  const hasQuery = foldedQuery.trim().length > 0;
  const hasKind = kindFilter !== "all";
  const hasElem = elementFilter !== "all";
  if (!hasQuery && !hasKind && !hasElem) {
    return { matchIds: null, orderedMatches: [] };
  }

  const q = foldedQuery.trim();
  const matches = new Set<number>();
  const ordered: number[] = [];

  for (let i = 0; i < payload.nodeCount; i += 1) {
    const rawId = payload.rawIds[i] ?? -1;
    const kc = payload.kindCodes[i] ?? 0;
    const flags = payload.flags[i] ?? 0;
    const cid = payload.clusterIds[i] ?? 0;
    const area = payload.areas[i] ?? "";

    if (kindFilter === "notable" && kc !== NODE_KIND_NOTABLE) continue;
    if (kindFilter === "keystone" && kc !== NODE_KIND_KEYSTONE) continue;
    if (kindFilter === "mastery" && (kc !== NODE_KIND_NOTABLE || cid <= 0)) continue;
    if (kindFilter === "capability" && (flags & NODE_FLAG_HAS_CAP) === 0) continue;

    if (hasElem) {
      if (elementFilter === "chaos") {
        if (area !== "chaos" && (flags & NODE_FLAG_GATED) === 0) continue;
      } else if (!area.includes(elementFilter)) {
        continue;
      }
    }

    if (hasQuery) {
      const name = payload.names[i] ?? "";
      const meta = payload.mode === "main" ? catalogs.nodeMetaById.get(rawId) : undefined;
      const haystack = fold(
        `${name} ${rawId} ${area} ${meta?.desc ?? ""} ${meta?.effect ?? ""}`,
      );
      if (!haystack.includes(q)) continue;
    }

    matches.add(rawId);
    ordered.push(rawId);
  }

  return { matchIds: matches, orderedMatches: ordered };
}

function kindLabel(kc: number): string {
  switch (kc) {
    case NODE_KIND_START:
      return "Dao Source (Start)";
    case NODE_KIND_KEYSTONE:
      return "Keystone";
    case NODE_KIND_NOTABLE:
      return "Notable";
    case NODE_KIND_ROAD:
      return "Road";
    default:
      return "Minor Mark";
  }
}

export function buildDaoNodeTooltip(
  payload: GraphScenePayload,
  catalogs: DaoUiCatalogs,
  rawId: number,
  isOpen: boolean,
  isPlanned: boolean,
  routeCost: number,
): TooltipView | null {
  const dense = payload.denseByRaw.get(rawId);
  if (dense === undefined) return null;
  const kc = payload.kindCodes[dense] ?? 0;
  const name = payload.names[dense] ?? `Node #${rawId}`;
  const area = payload.areas[dense] ?? "exact";
  const cid = payload.clusterIds[dense] ?? 0;
  const flags = payload.flags[dense] ?? 0;
  const meta = catalogs.nodeMetaById.get(rawId);

  const lines: string[] = [];
  if (meta?.desc) lines.push(meta.desc);
  if (meta?.effect) lines.push(`Effect: [[${meta.effect}|${meta.effect}]]`);
  if (meta?.closes) lines.push(`Trade-off: ${meta.closes}`);
  if (meta?.cap !== null && meta?.cap !== undefined) {
    const capInfo = catalogs.capabilitiesById.get(meta.cap);
    lines.push(`Capability: ${capInfo?.name ?? `#${meta.cap}`}`);
  }
  if ((flags & NODE_FLAG_GATED) !== 0) {
    lines.push("Chaos-gated: requires [[hon_don|Hỗn Độn]] or all 5 roots pure.");
  }
  if (lines.length === 0) {
    lines.push(`Node #${rawId} in ${area}.`);
  }

  const breakdown: Breakdown = {
    label_key: "dao_do.allocation",
    total: isOpen ? 0 : routeCost,
    steps: [
      {
        label_key: "dao_do.status",
        value: isOpen ? 1 : isPlanned ? 2 : 0,
        pct: null,
        after: null,
        lo: null,
        hi: null,
        op: { kind: "set" },
        source_key: isOpen ? "open" : isPlanned ? "planned" : "unallocated",
        bound_kind: null,
        clamped_side: null,
      },
      {
        label_key: "dao_do.cluster",
        value: cid,
        pct: null,
        after: null,
        lo: null,
        hi: null,
        op: { kind: "set" },
        source_key: area,
        bound_kind: null,
        clamped_side: null,
      },
      {
        label_key: "dao_do.path_cost",
        value: isOpen ? 0 : routeCost,
        pct: null,
        after: isOpen ? 0 : routeCost,
        lo: null,
        hi: null,
        op: { kind: "add" },
        source_key: "shared_pool",
        bound_kind: null,
        clamped_side: null,
      },
    ],
  };

  return {
    key: `dao_node:${rawId}`,
    title: name,
    subtitle: `${kindLabel(kc)} · #${rawId} · ${area}`,
    body_markup: lines.join(" "),
    breakdown,
    wiki_slug: `dao_do/node_${rawId}`,
  };
}

export function buildWayNodeTooltip(wayName: string, node: DaoWayGraphNodeDto): TooltipView {
  const mods = node.mod_summaries.length > 0 ? node.mod_summaries.join(" · ") : "Connector node";
  return {
    key: `way_node:${node.id}`,
    title: node.label || `Node #${node.id}`,
    subtitle: `${wayName} · #${node.id} · ${node.kind}`,
    body_markup: node.effect !== null ? `${mods} · Effect: ${node.effect}` : mods,
    breakdown: {
      label_key: "dao_way.node",
      total: node.open ? 1 : 0,
      steps: [
        {
          label_key: "dao_way.status",
          value: node.open ? 1 : 0,
          pct: null,
          after: null,
          lo: null,
          hi: null,
          op: { kind: "set" },
          source_key: node.open ? "open" : "locked",
          bound_kind: null,
          clamped_side: null,
        },
      ],
    },
    wiki_slug: `dao_way/${node.id}`,
  };
}
