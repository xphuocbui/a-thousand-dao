/**
 * Pure screen-space layout, collision separation, fade opacity, and tier sizing helpers
 * extracted from `map_labels.ts` so both modules stay comfortably below `600` LOC (`RC07-P2-02`,
 * `RC07-P2-09`, `RC07-P3-03`). Strictly zero DOM, zero React, zero Three.js.
 */

import {
  MAP_BOTTOM_SAFE_MARGIN_PX,
  computeMapRightRailClearancePx,
  type MapCameraController,
} from "./map_camera.js";
import { FAR_SEAT_PX } from "./map_place_marks.js";

export type MapLabelKind = "great_sect" | "region" | "seat";

export interface MapFloatingLabel {
  readonly id: string;
  readonly text: string;
  readonly lines: readonly string[];
  readonly kind: MapLabelKind;
  readonly screenX: number;
  readonly screenY: number;
  readonly fontSize: number;
  readonly opacity?: number;
  readonly analytical?: boolean;
  /** When true, renders as a dark rosewood brass-rimmed pill badge (e.g. `"xx.xk LT"` on trade_routes). */
  readonly pillBadge?: boolean;
}

export interface LabelAnchor {
  readonly id: string;
  readonly text: string;
  readonly lines: readonly string[];
  readonly twoLines?: readonly string[];
  readonly kind: MapLabelKind;
  readonly placeKind?: string;
  readonly tileX: number;
  readonly tileY: number;
  readonly widthTiles: number;
  readonly spanMinX?: number;
  readonly spanMaxX?: number;
  readonly spanMinY?: number;
  readonly spanMaxY?: number;
  readonly priority: number;
  readonly revealPx?: number;
  readonly alwaysShow?: boolean;
  readonly hasProject?: boolean;
  readonly isCompletedProject?: boolean;
}

export interface PlacedRect {
  readonly x0: number;
  readonly y0: number;
  readonly x1: number;
  readonly y1: number;
}

export interface SeatObstacle {
  readonly rect: PlacedRect;
  readonly tileX: number;
  readonly tileY: number;
}

const CJK_RE = /[\u3000-\u9fff\uf900-\ufaff]/g;
export const NEAR_SEAT_PX = 74;
export const MIN_SECT_FONT_PX = 18;
export const MAX_SECT_FONT_PX = 40;
/** Minimum horizontal clearance gap (CSS px) enforced between neighboring Great Sect labels (`LP-03` P2). */
export const GREAT_SECT_MIN_CLEARANCE_PX = 14;

export function smoothstep(a: number, b: number, v: number): number {
  const t = Math.min(1, Math.max(0, (v - a) / Math.max(1e-4, b - a)));
  return t * t * (3 - 2 * t);
}

/** Splits a multi-word or CJK label near its midpoint into two balanced lines. */
export function splitTwoLines(text: string): readonly string[] {
  const words = text.trim().split(/\s+/);
  if (words.length >= 2) {
    let bestSplit = 1;
    let bestDiff = Infinity;
    for (let i = 1; i < words.length; i += 1) {
      const a = words.slice(0, i).join(" ").length;
      const b = words.slice(i).join(" ").length;
      const diff = Math.abs(a - b);
      if (diff < bestDiff) {
        bestDiff = diff;
        bestSplit = i;
      }
    }
    return [words.slice(0, bestSplit).join(" "), words.slice(bestSplit).join(" ")];
  }
  const chars = Array.from(text.trim());
  if (chars.length >= 4) {
    const mid = Math.ceil(chars.length / 2);
    return [chars.slice(0, mid).join(""), chars.slice(mid).join("")];
  }
  return [text];
}

/** Counts visual width units where CJK glyphs weigh ~1.45x Latin uppercase. */
export function visualCharUnits(text: string): number {
  const cjkCount = text.match(CJK_RE)?.length ?? 0;
  return text.length - cjkCount + cjkCount * 1.45;
}

/** Matches v1 `map_view.gd:1147` 14/13/12 px place nameplate hierarchy. */
export function placeLabelFontSize(kind: MapLabelKind, placeKind?: string): number {
  if (kind === "region" || placeKind === "great_seat") return 14;
  switch (placeKind) {
    case "minor_seat":
    case "city":
    case "sect_hall":
    case "town":
    case "market":
      return 13;
    default:
      return 12;
  }
}

/** v1 fade opacity for region (`5.0..9.6`) and near seat (`8.04..8.76`) labels. */
export function labelFadeOpacity(kind: MapLabelKind, pxPerTile: number, isFarLandmark: boolean): number {
  if (kind === "region") {
    return Number((smoothstep(5.0, 5.8, pxPerTile) * (1 - smoothstep(6.6, 9.6, pxPerTile)) * 0.94).toFixed(3));
  }
  if (isFarLandmark) return 1;
  return Number(smoothstep(8.04, 8.76, pxPerTile).toFixed(3));
}

export function fitSectFontSize(lines: readonly string[], spanPx: number): number {
  const longest = lines.reduce((acc, ln) => Math.max(acc, visualCharUnits(ln)), 1);
  // Cormorant Garamond is condensed (~0.62em glyph advance); calibrate so narrow realms like Phượng Minh stay legible.
  const raw = (spanPx * 0.88) / (longest * 0.62);
  return Math.round(Math.max(MIN_SECT_FONT_PX, Math.min(MAX_SECT_FONT_PX, raw)));
}

/**
 * Matches oracle `map_view.gd:3227-3248` great-sect calligraphy halo stroke (`RC607-P1-10`):
 * `clamp(round(fs * 0.34), 5, 8)` on terrain; `clamp(round(fs * 0.34) + 1, 6, 9)` on analytical lenses.
 */
export function computeSectHaloStrokePx(fontSize: number, analytical: boolean): number {
  const base = Math.round(fontSize * 0.34);
  return analytical
    ? Math.max(6, Math.min(9, base + 1))
    : Math.max(5, Math.min(8, base));
}

/**
 * Crisp engraved SVG rounded stroke width (`V04 F06`, `v1-1080p` screenshot parity):
 * `2.4..3.2 px` rounded ink contour eliminates fat CSS `-webkit-text-stroke` miter spikes.
 */
export function computeEngravedStrokePx(fontSize: number, analytical: boolean): number {
  const raw = fontSize * 0.11 + (analytical ? 0.35 : 0);
  return Number(Math.max(2.2, Math.min(3.4, raw)).toFixed(2));
}

export function estimateBox(lines: readonly string[], kind: MapLabelKind, fontSize: number): readonly [number, number] {
  const longest = lines.reduce((acc, ln) => Math.max(acc, visualCharUnits(ln)), 0);
  // Great Sect calligraphy uses bold Cormorant Garamond + 0.08em letter-spacing (~0.70em glyph advance).
  const charW = kind === "great_sect" ? fontSize * 0.70 : fontSize * 0.58;
  const lineH = fontSize * 1.16;
  return [Math.max(48, longest * charW + (kind === "great_sect" ? 12 : 10)), lines.length * lineH + 4];
}

export function overlapArea(a: PlacedRect, b: PlacedRect): number {
  const ox = Math.min(a.x1, b.x1) - Math.max(a.x0, b.x0);
  const oy = Math.min(a.y1, b.y1) - Math.max(a.y0, b.y0);
  return ox > 0 && oy > 0 ? ox * oy : 0;
}

export function totalOverlap(rect: PlacedRect, list: readonly PlacedRect[]): number {
  let area = 0;
  for (const prev of list) area += overlapArea(rect, prev);
  return area;
}

export function rectFromCenter(cx: number, cy: number, w: number, h: number, padX = 6, padY = 4): PlacedRect {
  return { x0: cx - w * 0.5 - padX, y0: cy - h * 0.5 - padY, x1: cx + w * 0.5 + padX, y1: cy + h * 0.5 + padY };
}

/** Screen-space occupied boxes for `great_seat` icons (90% above tile + plinth underneath). */
export function buildSeatObstacles(
  seatTiles: readonly (readonly [number, number])[],
  cameraCtrl: MapCameraController,
  pxPerTile: number,
): SeatObstacle[] {
  const nearW = smoothstep(6.6, 9.6, pxPerTile);
  const side = FAR_SEAT_PX + (NEAR_SEAT_PX - FAR_SEAT_PX) * nearW;
  const out: SeatObstacle[] = [];
  for (const [tx, ty] of seatTiles) {
    const [sx, sy] = cameraCtrl.tileToScreen(tx, ty);
    out.push({
      tileX: tx,
      tileY: ty,
      rect: {
        x0: sx - side * 0.5 - 4,
        y0: sy - side * 0.9 - 4,
        x1: sx + side * 0.5 + 4,
        y1: sy + side * 0.1 + 6,
      },
    });
  }
  return out;
}

export function clampToBounds(v: number, half: number, lo: number, hi: number): number {
  return hi - lo <= half * 2 ? (lo + hi) * 0.5 : Math.min(hi - half, Math.max(lo + half, v));
}

export interface SeatPlacementCandidate {
  readonly cx: number;
  readonly cy: number;
  readonly rect: PlacedRect;
}

/**
 * Picks a screen-space position for an `alwaysShow` seat nameplate while opaque
 * `great_sect`/`region` headers (`pxPerTile < 6.6`) are visible (`RC17-7A-01`).
 * Tests default below-pin, above-pin, right/left of pin, and vertical header-edge
 * clearances; returns the first in-bounds candidate with zero header/seat overlap,
 * or the lowest-overlap candidate (preferring closest to default) if all touch.
 */
export function placeSeatAvoidingHeaders(
  anchor: LabelAnchor,
  sx: number,
  sy: number,
  w: number,
  h: number,
  bounds: { readonly minX: number; readonly maxX: number; readonly minY: number; readonly maxY: number },
  headerPlaced: readonly PlacedRect[],
  seatPlaced: readonly PlacedRect[],
  seatObsList: readonly SeatObstacle[],
): SeatPlacementCandidate | null {
  const belowPad = anchor.placeKind === "great_seat" ? 12 : 6;
  const defaultCy = sy + h * 0.5 + belowPad;
  const defaultRect = rectFromCenter(sx, defaultCy, w, h, 6, 4);
  const inBounds = (r: PlacedRect): boolean =>
    r.x0 >= bounds.minX && r.x1 <= bounds.maxX && r.y0 >= bounds.minY && r.y1 <= bounds.maxY;
  const hasSeatCollision = (r: PlacedRect): boolean =>
    seatPlaced.some((prev) => overlapArea(r, prev) > 0) ||
    seatObsList.some(
      (obs) => Math.hypot(obs.tileX - anchor.tileX, obs.tileY - anchor.tileY) >= 0.01 && overlapArea(r, obs.rect) > 0,
    );

  // Fast path: default position already clears headers and seats.
  if (inBounds(defaultRect) && totalOverlap(defaultRect, headerPlaced) === 0 && !hasSeatCollision(defaultRect)) {
    return { cx: sx, cy: defaultCy, rect: defaultRect };
  }

  const candidates: Array<{ readonly cx: number; readonly cy: number; readonly order: number }> = [
    { cx: sx, cy: defaultCy, order: 0 },
    { cx: sx, cy: sy - h * 0.5 - belowPad, order: 1 },
    { cx: sx + w * 0.5 + 16, cy: sy, order: 2 },
    { cx: sx - w * 0.5 - 16, cy: sy, order: 3 },
  ];

  // Add vertical clearances right beneath and above each header overlapping the default box.
  for (const hdr of headerPlaced) {
    if (overlapArea(defaultRect, hdr) <= 0 && overlapArea(rectFromCenter(sx, sy, w, h, 6, 4), hdr) <= 0) {
      continue;
    }
    candidates.push({ cx: sx, cy: hdr.y1 + h * 0.5 + 5, order: 4 });
    candidates.push({ cx: sx, cy: hdr.y0 - h * 0.5 - 5, order: 5 });
  }

  let best: SeatPlacementCandidate | null = null;
  let bestOv = Infinity;
  let bestDist = Infinity;
  for (const cand of candidates) {
    const rect = rectFromCenter(cand.cx, cand.cy, w, h, 6, 4);
    if (!inBounds(rect) || hasSeatCollision(rect)) continue;
    const hdrOv = totalOverlap(rect, headerPlaced);
    const dist = Math.hypot(cand.cx - sx, cand.cy - defaultCy) + cand.order * 2;
    if (hdrOv < bestOv || (hdrOv === bestOv && dist < bestDist)) {
      bestOv = hdrOv;
      bestDist = dist;
      best = { cx: cand.cx, cy: cand.cy, rect };
    }
  }
  return best;
}

export function placeGreatSect(
  anchor: LabelAnchor,
  sx: number,
  sy: number,
  pxPerTile: number,
  vpW: number,
  vpH: number,
  nearFit: boolean,
  sectOpacity: number,
  analytical: boolean,
  placed: readonly PlacedRect[],
  seatObstacles: readonly PlacedRect[],
  bottomSafePx = MAP_BOTTOM_SAFE_MARGIN_PX,
  extraObstacles: readonly PlacedRect[] = [],
): { readonly label: MapFloatingLabel; readonly rect: PlacedRect } {
  const singleForm = anchor.lines;
  const twoForm = anchor.twoLines ?? splitTwoLines(anchor.text);
  const forms: (readonly string[])[] =
    twoForm.join("\n") === singleForm.join("\n") ? [singleForm] : [singleForm, twoForm];

  const territorySpanPx = anchor.widthTiles * pxPerTile;
  const boundL =
    anchor.spanMinX !== undefined
      ? sx + (anchor.spanMinX - anchor.tileX) * pxPerTile
      : sx - territorySpanPx * 0.5;
  const boundR =
    anchor.spanMaxX !== undefined
      ? sx + (anchor.spanMaxX - anchor.tileX) * pxPerTile
      : sx + territorySpanPx * 0.5;
  const terrSpanPx = Math.max(24, boundR - boundL);

  const safeMinX = 16;
  const safeMaxX = Math.max(safeMinX + 64, vpW - computeMapRightRailClearancePx(vpW));
  const safeMinY = 88;
  const safeMaxY = Math.max(safeMinY + 48, vpH - bottomSafePx);

  const yLineSteps = [0, -0.75, 0.75, -1.45, 1.45, -2.15, 2.15] as const;
  const xStepFracs = [0, -0.18, 0.18, -0.36, 0.36, -0.52, 0.52] as const;

  let bestScore = Infinity;
  let bestLabel: MapFloatingLabel | null = null;
  let bestRect: PlacedRect | null = null;

  for (let formIdx = 0; formIdx < forms.length; formIdx += 1) {
    const lines = forms[formIdx];
    if (lines === undefined) continue;
    const startFs = fitSectFontSize(lines, terrSpanPx);
    const fontSteps: number[] = [];
    for (let fs = startFs; fs >= MIN_SECT_FONT_PX; fs -= 1) fontSteps.push(fs);
    if (fontSteps.length === 0) fontSteps.push(MIN_SECT_FONT_PX);

    for (const fs of fontSteps) {
      const [w, h] = estimateBox(lines, "great_sect", fs);
      const haloPadX = Math.ceil(computeSectHaloStrokePx(fs, analytical) * 0.5);
      const sectClearPadX = Math.ceil(GREAT_SECT_MIN_CLEARANCE_PX * 0.5) + haloPadX;
      const lineH = fs * 1.16;
      const widthOverflow = Math.max(0, w - terrSpanPx);
      const clampedBaseX = clampToBounds(sx, w * 0.5 + 6, boundL, boundR);
      for (const dySteps of yLineSteps) {
        const xOrder = dySteps === 0 ? xStepFracs : ([0, -0.25, 0.25, -0.45, 0.45] as const);
        for (const dxFrac of xOrder) {
          const rawCx = clampedBaseX + dxFrac * w;
          const terrCx = clampToBounds(rawCx, w * 0.5 + 4, boundL, boundR);
          const rawCy = sy + dySteps * lineH;
          const cx = nearFit ? clampToBounds(terrCx, w * 0.5, safeMinX, safeMaxX) : terrCx;
          const cy = nearFit ? clampToBounds(rawCy, h * 0.5, safeMinY, safeMaxY) : rawCy;
          // Inflated rect enforces >= 14px horizontal clearance (+ engraved stroke halo) between neighboring Great Sects.
          const clearRect = rectFromCenter(cx, cy, w, h, sectClearPadX, 5);
          const textRect = rectFromCenter(cx, cy, w, h, 4, 3);
          const takenOv = totalOverlap(clearRect, placed);
          const seatOv = totalOverlap(textRect, seatObstacles);
          const extraOv = extraObstacles.length > 0 ? totalOverlap(textRect, extraObstacles) : 0;
          const borderPen = Math.max(0, boundL + 2 - textRect.x0) + Math.max(0, textRect.x1 - (boundR - 2));
          const outPen = nearFit
            ? Math.max(0, safeMinX - textRect.x0) +
              Math.max(0, textRect.x1 - safeMaxX) +
              Math.max(0, safeMinY - textRect.y0) +
              Math.max(0, textRect.y1 - safeMaxY)
            : 0;
          const score =
            takenOv * 60 + seatOv * 20 + extraOv * 35 + borderPen * 12 + outPen * 1.5 + widthOverflow * 0.45 +
            Math.abs(dySteps) * 6 + Math.abs(dxFrac) * 14 + formIdx * 10 + (startFs - fs) * 1.5;
          if (score < bestScore) {
            bestScore = score;
            bestRect = clearRect;
            bestLabel = {
              id: anchor.id,
              text: anchor.text,
              lines,
              kind: "great_sect",
              screenX: Math.round(cx),
              screenY: Math.round(cy),
              fontSize: fs,
              opacity: sectOpacity,
              ...(analytical ? { analytical: true } : {}),
            };
            if (takenOv === 0 && seatOv === 0 && extraOv === 0 && borderPen === 0 && outPen === 0 && widthOverflow === 0) {
              return { label: bestLabel, rect: bestRect };
            }
          }
        }
      }
    }
  }

  if (bestLabel !== null && bestRect !== null) {
    return { label: bestLabel, rect: bestRect };
  }
  const [fw, fh] = estimateBox(singleForm, "great_sect", MIN_SECT_FONT_PX);
  return {
    label: {
      id: anchor.id,
      text: anchor.text,
      lines: singleForm,
      kind: "great_sect",
      screenX: Math.round(sx),
      screenY: Math.round(sy),
      fontSize: MIN_SECT_FONT_PX,
      opacity: sectOpacity,
      ...(analytical ? { analytical: true } : {}),
    },
    rect: rectFromCenter(sx, sy, fw, fh, 4, 3),
  };
}
