/**
 * Pure screen-space layout, collision separation, fade opacity, and tier sizing helpers
 * extracted from `map_labels.ts` so both modules stay comfortably below `600` LOC (`RC07-P2-02`,
 * `RC07-P2-09`, `RC07-P3-03`). Strictly zero DOM, zero React, zero Three.js.
 */

import { MAP_BOTTOM_SAFE_MARGIN_PX, type MapCameraController } from "./map_camera.js";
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
  const raw = (spanPx * 0.86) / (longest * 0.72);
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

export function estimateBox(lines: readonly string[], kind: MapLabelKind, fontSize: number): readonly [number, number] {
  const longest = lines.reduce((acc, ln) => Math.max(acc, visualCharUnits(ln)), 0);
  const charW = kind === "great_sect" ? fontSize * 0.72 : fontSize * 0.58;
  const lineH = fontSize * 1.16;
  return [Math.max(48, longest * charW + 10), lines.length * lineH + 4];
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
): { readonly label: MapFloatingLabel; readonly rect: PlacedRect } {
  const singleForm = anchor.lines;
  const twoForm = anchor.twoLines ?? splitTwoLines(anchor.text);
  const forms: (readonly string[])[] =
    twoForm.join("\n") === singleForm.join("\n") ? [singleForm] : [singleForm, twoForm];

  const territorySpanPx = anchor.widthTiles * pxPerTile;
  const startFs = fitSectFontSize(singleForm, territorySpanPx);
  const fontSteps: number[] = [];
  for (let fs = startFs; fs >= MIN_SECT_FONT_PX; fs -= 1) fontSteps.push(fs);
  if (fontSteps.length === 0) fontSteps.push(MIN_SECT_FONT_PX);

  const safeMinX = 16;
  const safeMaxX = Math.max(safeMinX + 64, vpW - 131);
  const safeMinY = 88;
  const safeMaxY = Math.max(safeMinY + 48, vpH - bottomSafePx);

  const yLineSteps = [0, -1, 1, -2, 2] as const;
  const xStepFracs = [0, -0.35, 0.35, -0.65, 0.65] as const;

  let bestScore = Infinity;
  let bestLabel: MapFloatingLabel | null = null;
  let bestRect: PlacedRect | null = null;

  for (let formIdx = 0; formIdx < forms.length; formIdx += 1) {
    const lines = forms[formIdx];
    if (lines === undefined) continue;
    for (const fs of fontSteps) {
      const [w, h] = estimateBox(lines, "great_sect", fs);
      const lineH = fs * 1.16;
      const widthOverflow = Math.max(0, w - territorySpanPx);
      for (const dySteps of yLineSteps) {
        const xOrder = dySteps === 0 ? xStepFracs : ([0, -0.3, 0.3] as const);
        for (const dxFrac of xOrder) {
          const rawCx = sx + dxFrac * w;
          const rawCy = sy + dySteps * lineH;
          const cx = nearFit ? clampToBounds(rawCx, w * 0.5, safeMinX, safeMaxX) : rawCx;
          const cy = nearFit ? clampToBounds(rawCy, h * 0.5, safeMinY, safeMaxY) : rawCy;
          const rect = rectFromCenter(cx, cy, w, h, 4, 3);
          const takenOv = totalOverlap(rect, placed);
          const seatOv = totalOverlap(rect, seatObstacles);
          const outPen = nearFit
            ? Math.max(0, safeMinX - rect.x0) +
              Math.max(0, rect.x1 - safeMaxX) +
              Math.max(0, safeMinY - rect.y0) +
              Math.max(0, rect.y1 - safeMaxY)
            : 0;
          const score =
            takenOv * 40 + seatOv * 20 + outPen * 1.5 + widthOverflow * 0.45 +
            Math.abs(dySteps) * 6 + Math.abs(dxFrac) * 14 + formIdx * 10 + (startFs - fs) * 1.5;
          if (score < bestScore) {
            bestScore = score;
            bestRect = rect;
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
            if (takenOv === 0 && seatOv === 0 && outPen === 0 && widthOverflow === 0) {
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
