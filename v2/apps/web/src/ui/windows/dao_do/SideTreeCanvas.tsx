/**
 * Interactive SVG DAG Canvas for `SideTreePanel.tsx` mirroring v1 `_SideTreeCanvas`
 * (`src/ui/dao_do/side_tree_view.gd:1491-1694`).
 *
 * Features:
 * - Real `parent -> child` links styled as open / planned / locked
 * - Diamond (`root`), octagon (`notable`), star (`keystone`/`capstone`), circle (`minor`)
 * - Painted glyph inside each node, rank pips badge (`effRank/maxRank`)
 * - Keyboard Arrow spatial navigation + Enter/Space to queue a planned rank
 *
 * Strictly zero raw color literals, zero unsafe casts, LF only.
 */

import { useCallback, useMemo, useState, type KeyboardEvent } from "react";
import type { DaoSideTreeDto } from "@ttd/bridge-types";
import { resolveItemIcon } from "../../components/asset_resolvers.js";
import {
  buildNodePolygonPoints,
  canPlanSideTreeNode,
  computeEffectiveSideRanks,
  computeSideTreeLayout,
  countPlannedRanks,
  findSideTreeNeighbor,
} from "./side_tree_graph.js";

export interface SideTreeCanvasProps {
  readonly tree: DaoSideTreeDto;
  readonly selectedNodeId: string | null;
  readonly planNodeIds: readonly string[];
  readonly sharedUnspent: number;
  readonly readOnly: boolean;
  readonly onSelectNode: (nodeId: string) => void;
  readonly onHoverNode: (nodeId: string | null) => void;
  readonly onQueuePlanRank: (nodeId: string) => void;
}

const CANVAS_W = 860;
const CANVAS_H = 420;

export function SideTreeCanvas({
  tree,
  selectedNodeId,
  planNodeIds,
  sharedUnspent,
  readOnly,
  onSelectNode,
  onHoverNode,
  onQueuePlanRank,
}: SideTreeCanvasProps) {
  const [hoveredId, setHoveredId] = useState<string | null>(null);

  const layout = useMemo(
    () => computeSideTreeLayout(tree.nodes, CANVAS_W, CANVAS_H, planNodeIds),
    [tree.nodes, planNodeIds],
  );
  const effRanks = useMemo(
    () => computeEffectiveSideRanks(tree.nodes, planNodeIds),
    [tree.nodes, planNodeIds],
  );
  const glyphUrl = resolveItemIcon(tree.tree_id, tree.kind);

  const handleKeyDown = useCallback(
    (ev: KeyboardEvent<SVGSVGElement>): void => {
      let dx = 0;
      let dy = 0;
      if (ev.key === "ArrowLeft") dx = -1;
      else if (ev.key === "ArrowRight") dx = 1;
      else if (ev.key === "ArrowUp") dy = -1;
      else if (ev.key === "ArrowDown") dy = 1;
      else if ((ev.key === "Enter" || ev.key === " ") && selectedNodeId !== null && !readOnly) {
        ev.preventDefault();
        onQueuePlanRank(selectedNodeId);
        return;
      } else {
        return;
      }
      ev.preventDefault();
      const next = findSideTreeNeighbor(layout.nodes, selectedNodeId, dx, dy);
      if (next !== null) onSelectNode(next);
    },
    [layout.nodes, onQueuePlanRank, onSelectNode, readOnly, selectedNodeId],
  );

  return (
    <div className="dao-sidetree-canvas-wrap" data-testid="sidetree-dag-canvas">
      <svg
        viewBox={`0 0 ${CANVAS_W} ${CANVAS_H}`}
        className="dao-sidetree-svg"
        role="application"
        tabIndex={0}
        aria-label={`${tree.title} skill tree graph`}
        onKeyDown={handleKeyDown}
        onMouseLeave={() => {
          setHoveredId(null);
          onHoverNode(null);
        }}
      >
        <rect
          x={2}
          y={2}
          width={CANVAS_W - 4}
          height={CANVAS_H - 4}
          rx={4}
          className="dao-st-frame"
        />

        {/* 1. Parent -> Child DAG edges */}
        <g className="dao-st-edges" aria-hidden="true">
          {layout.edges.map((edge) => (
            <g key={`${edge.fromId}->${edge.toId}`} data-edge-status={edge.status}>
              {edge.status === "open" && (
                <line
                  x1={edge.x1}
                  y1={edge.y1}
                  x2={edge.x2}
                  y2={edge.y2}
                  className="dao-st-edge-open-glow"
                />
              )}
              <line
                x1={edge.x1}
                y1={edge.y1}
                x2={edge.x2}
                y2={edge.y2}
                className={`dao-st-edge dao-st-edge-${edge.status}`}
              />
            </g>
          ))}
        </g>

        {/* 2. Interactive node shapes, glyphs, rank pips & labels */}
        <g className="dao-st-nodes">
          {layout.nodes.map((ln) => {
            const nd = ln.node;
            const kind = nd.kind.trim().toLowerCase();
            const baseRank = Math.max(0, nd.rank);
            const effRank = effRanks.get(nd.id) ?? baseRank;
            const plannedHere = countPlannedRanks(planNodeIds, nd.id);
            const canAdd = canPlanSideTreeNode(tree, planNodeIds, nd.id, sharedUnspent).ok;
            const isSel = selectedNodeId === nd.id;
            const isHov = hoveredId === nd.id;
            const stateClass =
              baseRank > 0
                ? "dao-st-node-open"
                : plannedHere > 0
                  ? "dao-st-node-planned"
                  : canAdd
                    ? "dao-st-node-avail"
                    : "dao-st-node-locked";
            const usePoly = kind === "root" || kind === "notable" || kind === "keystone" || kind === "capstone";
            const glyphSize = Math.round(ln.radius * 1.12);
            const pipText = `${effRank}/${Math.max(1, nd.max_rank)}`;
            const pipW = Math.max(28, pipText.length * 7 + 10);
            const shortName = nd.name.length > 22 ? `${nd.name.slice(0, 20)}…` : nd.name;

            return (
              <g
                key={nd.id}
                className={`dao-st-node ${stateClass}`}
                data-testid={`sidetree-node-${tree.tree_id}-${nd.id}`}
                data-node-kind={kind}
                data-node-rank={effRank}
                style={{ cursor: "pointer" }}
                onClick={() => onSelectNode(nd.id)}
                onDoubleClick={() => {
                  onSelectNode(nd.id);
                  if (!readOnly) onQueuePlanRank(nd.id);
                }}
                onMouseEnter={() => {
                  setHoveredId(nd.id);
                  onHoverNode(nd.id);
                }}
              >
                {ln.isCapstone && (
                  <>
                    <circle cx={ln.cx} cy={ln.cy} r={ln.radius + 11} className="dao-st-cap-aura" />
                    <circle cx={ln.cx} cy={ln.cy} r={ln.radius + 6} className="dao-st-cap-ring" />
                  </>
                )}

                {(baseRank > 0 || plannedHere > 0) && (
                  <circle
                    cx={ln.cx}
                    cy={ln.cy}
                    r={ln.radius + 4}
                    className={plannedHere > 0 ? "dao-st-glow-planned" : "dao-st-glow-open"}
                  />
                )}

                {usePoly ? (
                  <polygon
                    points={buildNodePolygonPoints(kind, ln.cx, ln.cy, ln.radius)}
                    className="dao-st-node-shape"
                  />
                ) : (
                  <circle cx={ln.cx} cy={ln.cy} r={ln.radius} className="dao-st-node-shape" />
                )}

                {(isSel || isHov) && (
                  <circle
                    cx={ln.cx}
                    cy={ln.cy}
                    r={ln.radius + 5.5}
                    className={isSel ? "dao-st-ring-selected" : "dao-st-ring-hover"}
                  />
                )}

                <image
                  href={glyphUrl}
                  x={ln.cx - glyphSize / 2}
                  y={ln.cy - glyphSize / 2}
                  width={glyphSize}
                  height={glyphSize}
                  opacity={baseRank > 0 || plannedHere > 0 ? 1 : canAdd ? 0.85 : 0.45}
                  style={{ pointerEvents: "none" }}
                />

                {/* Rank pip pill */}
                <g transform={`translate(${ln.cx + ln.radius * 0.34}, ${ln.cy + ln.radius * 0.3})`}>
                  <rect
                    width={pipW}
                    height={16}
                    rx={3}
                    className={
                      plannedHere > 0
                        ? "dao-st-pip-bg dao-st-pip-planned"
                        : effRank > 0
                          ? "dao-st-pip-bg dao-st-pip-open"
                          : "dao-st-pip-bg"
                    }
                  />
                  <text
                    x={pipW / 2}
                    y={11.5}
                    textAnchor="middle"
                    className="dao-st-pip-text"
                  >
                    {pipText}
                  </text>
                </g>

                {/* Node title */}
                <text
                  x={ln.cx}
                  y={ln.cy + ln.radius + 17}
                  textAnchor="middle"
                  className="dao-st-node-label"
                >
                  {shortName}
                </text>
              </g>
            );
          })}
        </g>
      </svg>
    </div>
  );
}
