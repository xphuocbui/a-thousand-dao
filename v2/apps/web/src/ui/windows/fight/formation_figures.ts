/**
 * Formation Board catalog loader, viewport projection (`nodes[].pos` + `figure[]` + `adj`/`feed`
 * links), and Guard Policy Layers descriptor (`formation_board.gd`).
 */

import type { DiagramSlotDto } from "@ttd/bridge-types";
import { slotCoord } from "./formation_board_helpers.js";
import { generateFigureWorldPolylines, type RawDiagramFigureSpec } from "./formation_figure_shapes.js";

export { generateFigureWorldPolylines, type RawDiagramFigureSpec };

export interface RawDiagramNodeSpec {
  readonly polarity?: string;
  readonly pos?: readonly [number, number];
  readonly unlock?: number;
  readonly node_score?: number;
  readonly rule?: {
    readonly type?: string;
    readonly key?: string;
    readonly value?: number;
    readonly scope?: readonly string[];
    /** `adj_mod` only: the tag an art in a linked node must carry. */
    readonly tag?: string;
    /** `gate` only: the condition the node's art waits for. */
    readonly cond?: { readonly read?: string; readonly op?: string; readonly value?: number };
  };
}

export interface RawDiagramLinkSpec {
  readonly kind?: string;
  /** `feed` links run `from` -> `to`; `adj` links join `a` and `b`. All are 1-based. */
  readonly from?: number;
  readonly to?: number;
  readonly a?: number;
  readonly b?: number;
  readonly seconds?: number;
  readonly bend?: number;
  readonly unlock?: number;
}

export interface DiagramVisualCatalogEntry {
  readonly id: string;
  readonly name: string;
  readonly name_vi?: string;
  readonly grade: number;
  readonly max_level?: number;
  readonly idea?: string;
  readonly nodes: readonly RawDiagramNodeSpec[];
  readonly links: readonly RawDiagramLinkSpec[];
  readonly figure: readonly RawDiagramFigureSpec[];
}

export const BOARD_SVG_W = 520;
export const BOARD_SVG_H = 370;

let diagramCatalogPromise: Promise<ReadonlyMap<string, DiagramVisualCatalogEntry>> | null = null;

/** Loads all 50 formation diagrams from `/assets/data/crafting_diagrams.json` with failure retry. */
export function loadFormationDiagramCatalog(): Promise<ReadonlyMap<string, DiagramVisualCatalogEntry>> {
  if (diagramCatalogPromise !== null) return diagramCatalogPromise;
  diagramCatalogPromise = fetch("/assets/data/crafting_diagrams.json")
    .then(async (res) => {
      if (!res.ok) {
        diagramCatalogPromise = null;
        return new Map<string, DiagramVisualCatalogEntry>();
      }
      const json = (await res.json()) as { diagrams?: unknown };
      const map = new Map<string, DiagramVisualCatalogEntry>();
      if (Array.isArray(json.diagrams)) {
        for (const raw of json.diagrams) {
          if (typeof raw !== "object" || raw === null) continue;
          const rec = raw as Partial<DiagramVisualCatalogEntry>;
          if (typeof rec.id !== "string" || rec.id.trim().length === 0) continue;
          map.set(rec.id, {
            id: rec.id,
            name: typeof rec.name === "string" ? rec.name : rec.id,
            ...(typeof rec.name_vi === "string" ? { name_vi: rec.name_vi } : {}),
            grade: typeof rec.grade === "number" ? rec.grade : 0,
            ...(typeof rec.max_level === "number" ? { max_level: rec.max_level } : {}),
            ...(typeof rec.idea === "string" ? { idea: rec.idea } : {}),
            nodes: Array.isArray(rec.nodes) ? rec.nodes : [],
            links: Array.isArray(rec.links) ? rec.links : [],
            figure: Array.isArray(rec.figure) ? rec.figure : [],
          });
        }
      }
      return map;
    })
    .catch(() => {
      diagramCatalogPromise = null;
      return new Map<string, DiagramVisualCatalogEntry>();
    });
  return diagramCatalogPromise;
}

/** Projects catalog node `pos` and figure polylines cleanly into the `520x370` SVG viewport. */
export function buildDiagramGeometry(
  entry: DiagramVisualCatalogEntry | null,
  slots: readonly DiagramSlotDto[],
): {
  readonly nodeCoords: ReadonlyMap<number, { readonly x: number; readonly y: number }>;
  readonly figurePaths: readonly string[];
  readonly adjLinks: readonly { readonly from: number; readonly to: number }[];
  readonly feedSecondsMap: ReadonlyMap<string, number>;
} {
  const nodeCoords = new Map<number, { readonly x: number; readonly y: number }>();
  const feedSecondsMap = new Map<string, number>();
  const adjLinks: { readonly from: number; readonly to: number }[] = [];

  if (entry === null || entry.nodes.length === 0) {
    for (const s of slots) nodeCoords.set(s.slot_index, slotCoord(s.slot_index, slots.length));
    return { nodeCoords, figurePaths: [], adjLinks, feedSecondsMap };
  }

  const allPts: [number, number][] = [];
  for (const nd of entry.nodes) {
    if (nd.pos && nd.pos.length >= 2) allPts.push([nd.pos[0], nd.pos[1]]);
  }
  const worldFigures: [number, number][][] = [];
  for (const fig of entry.figure) {
    for (const poly of generateFigureWorldPolylines(fig)) {
      worldFigures.push([...poly]);
      if (fig.shape !== "stars") for (const p of poly) allPts.push(p); // v1 fits the board without the star scatter
    }
  }
  if (allPts.length === 0) {
    for (const s of slots) nodeCoords.set(s.slot_index, slotCoord(s.slot_index, slots.length));
    return { nodeCoords, figurePaths: [], adjLinks, feedSecondsMap };
  }

  let minX = Infinity;
  let maxX = -Infinity;
  let minY = Infinity;
  let maxY = -Infinity;
  for (const [x, y] of allPts) {
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
  }
  const padX = 76;
  const padY = 62;
  const spanX = Math.max(0.8, maxX - minX);
  const spanY = Math.max(0.8, maxY - minY);
  const scale = Math.min((BOARD_SVG_W - padX * 2) / spanX, (BOARD_SVG_H - padY * 2) / spanY);
  const cx = (minX + maxX) * 0.5;
  const cy = (minY + maxY) * 0.5;
  const toSvg = ([wx, wy]: readonly [number, number]): { readonly x: number; readonly y: number } => ({
    x: Number((BOARD_SVG_W * 0.5 + (wx - cx) * scale).toFixed(1)),
    y: Number((BOARD_SVG_H * 0.5 + (wy - cy) * scale).toFixed(1)),
  });

  for (const s of slots) {
    const rawNd = entry.nodes[s.slot_index];
    nodeCoords.set(
      s.slot_index,
      rawNd?.pos && rawNd.pos.length >= 2 ? toSvg(rawNd.pos) : slotCoord(s.slot_index, slots.length),
    );
  }

  for (const lk of entry.links) {
    const fromIdx = (lk.from ?? lk.a ?? 0) - 1;
    const toIdx = (lk.to ?? lk.b ?? 0) - 1;
    if (fromIdx < 0 || toIdx < 0) continue;
    if (lk.kind === "adj") {
      adjLinks.push({ from: fromIdx, to: toIdx });
    } else if (lk.kind === "feed" && typeof lk.seconds === "number") {
      feedSecondsMap.set(`${fromIdx}-${toIdx}`, lk.seconds);
    }
  }

  const figurePaths = worldFigures
    .filter((poly) => poly.length >= 2)
    .map((poly) =>
      poly
        .map((p, i) => {
          const sp = toSvg(p);
          return `${i === 0 ? "M" : "L"} ${sp.x} ${sp.y}`;
        })
        .join(" "),
    );

  return { nodeCoords, figurePaths, adjLinks, feedSecondsMap };
}

/** Describes active Guard Policy Layers (`Auto` / `User` / `Innate` / `Gate`) matching `formation_board.gd:416-486`. */
export function describeGuardPolicyLayers(
  guardMode: string,
  nodeCondition: string | null | undefined,
  hasInnateGuard = false,
): { readonly badgeText: string; readonly summary: string; readonly hasUser: boolean } {
  const norm = guardMode.trim().toLowerCase();
  const hasUser = norm.length > 0 && norm !== "auto" && norm !== "always";
  const hasGate = Boolean(nodeCondition && nodeCondition.trim().length > 0);
  const parts: string[] = [hasUser ? "User" : "Auto"];
  const lines: string[] = [];
  if (hasInnateGuard) {
    parts.push("Innate");
    lines.push("Innate Guard: Art's built-in condition always applies.");
  }
  if (hasGate) {
    parts.push("Gate");
    lines.push(`Diagram Gate: Formation node condition (${nodeCondition}) also applies.`);
  }
  if (hasUser) lines.push(`User Gambit: ${guardMode} (overrides Automatic smart timing).`);
  else lines.push("Automatic: Uses built-in smart timing when ready and affordable.");
  return { badgeText: parts.join(" · "), summary: lines.join("\n"), hasUser };
}
