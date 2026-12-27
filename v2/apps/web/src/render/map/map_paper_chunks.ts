/**
 * Pure selection rules for the painted `paper_hi` land chunks: which ones the view needs, in what
 * order, from what zoom, and at what resolution. Zero `three`, DOM, and React dependencies.
 */

import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH } from "./map_camera.js";

export const MAX_PAPER_HI_TILES = 30;
/** GPU budget of the whole chunk pool (fits 24 half-res or 6 full-res chunks = 88.6 MiB). */
export const PAPER_HI_BUDGET_BYTES = 96 * 1024 * 1024;

/** Chunks fade in early (5.8 px/tile floor, 1.8 px span) so mid-zoom hills stay crisp with zero blur gap. */
const MIN_FADE_FROM_PX = 5.8;
const FADE_SPAN_PX = 1.8;
/** Zoom hysteresis below fade-in before loaded chunk textures are freed back to overview VRAM. */
const EVICT_HYSTERESIS_PX = 2.5;
/** Largest view, in square tiles, whose chunks always fit in the 30-chunk pool (`13.6 px/tile` at 1440p, `10.2` at 1080p). */
const MAX_VIEW_TILES = 20000;
/** Above this many device pixels per tile a half-resolution chunk (24 px per tile) looks soft. */
const FULL_RES_FROM_DEVICE_PX = 28;
/** Enter/exit full-res (`1.0x`, 14.77 MiB/chunk) hysteresis strictly within `PAPER_HI_BUDGET_BYTES` (`6 * 14.77 = 88.65 MiB <= 96 MiB`, `RC607-P1-01`). */
export const FULL_RES_ENTER_CHUNKS = 5;
export const FULL_RES_EXIT_CHUNKS = 6;
/** Maximum half-res chunks allowed simultaneously in view (`24 * 3.69 MiB = 88.65 MiB <= 96 MiB`, `RC7A-P3-01`). */
export const MAX_HALF_RES_CHUNKS = 24;
const DEFAULT_CHUNK_TILES = 40;
const MAX_CHUNK_COLS = Math.ceil(MAP_GRID_WIDTH / DEFAULT_CHUNK_TILES);
const MAX_CHUNK_ROWS = Math.ceil(MAP_GRID_HEIGHT / DEFAULT_CHUNK_TILES);
const VIEW_MARGIN_TILES = 2;

export interface PaperHiManifest {
  readonly chunk_tiles: number;
  readonly px_per_tile: number;
  readonly pad: number;
  readonly cols: number;
  readonly rows: number;
}

export interface PaperView {
  readonly centerTileX: number;
  readonly centerTileY: number;
  readonly pxPerTile: number;
  readonly viewportW: number;
  readonly viewportH: number;
}

export interface PaperChunk {
  readonly cx: number;
  readonly cy: number;
  /** Tile rectangle this chunk covers. */
  readonly x0: number;
  readonly y0: number;
  readonly tilesW: number;
  readonly tilesH: number;
}

/**
 * Zoom threshold where chunks begin fading in for the current viewport size.
 * Incorporates worst-case aspect-aware grid span so ultrawide (21:9 / 32:9) viewports never
 * select more than `24` half-res chunks (`<= 88.65 MiB <= 96 MiB`, `RC7A-P3-01`).
 */
export function paperChunkFadeFrom(view: PaperView): number {
  const areaFloor = Math.max(MIN_FADE_FROM_PX, Math.sqrt((view.viewportW * view.viewportH) / MAX_VIEW_TILES));
  let aspectFloor = Number.POSITIVE_INFINITY;
  for (let rows = 2; rows <= MAX_CHUNK_ROWS; rows += 1) {
    const cols = Math.min(MAX_CHUNK_COLS, Math.floor(MAX_HALF_RES_CHUNKS / rows));
    if (cols < 2) continue;
    const maxSpanW = cols >= MAX_CHUNK_COLS ? Number.POSITIVE_INFINITY : (cols - 1) * DEFAULT_CHUNK_TILES - 2 * VIEW_MARGIN_TILES;
    const maxSpanH = rows >= MAX_CHUNK_ROWS ? Number.POSITIVE_INFINITY : (rows - 1) * DEFAULT_CHUNK_TILES - 2 * VIEW_MARGIN_TILES;
    if (maxSpanW <= 0 || maxSpanH <= 0) continue;
    const pxW = Number.isFinite(maxSpanW) ? view.viewportW / maxSpanW : 0;
    const pxH = Number.isFinite(maxSpanH) ? view.viewportH / maxSpanH : 0;
    const candidate = Math.max(pxW, pxH);
    if (candidate < aspectFloor) aspectFloor = candidate;
  }
  return Number.isFinite(aspectFloor) ? Math.max(areaFloor, aspectFloor) : areaFloor;
}

/** Chunk opacity (0..1). A window too large for the pool starts later, so its corners are never left out. */
export function paperChunkAlpha(view: PaperView): number {
  const from = paperChunkFadeFrom(view);
  const t = Math.min(1, Math.max(0, (view.pxPerTile - from) / FADE_SPAN_PX));
  return t * t * (3 - 2 * t);
}

/** True once zoomed clearly back out to overview so cached chunk textures can be released from VRAM. */
export function shouldEvictPaperChunks(view: PaperView): boolean {
  return view.pxPerTile < paperChunkFadeFrom(view) - EVICT_HYSTERESIS_PX;
}

/** Chunks in view, nearest to the view centre first, at most `limit`. */
export function selectPaperChunks(m: PaperHiManifest, view: PaperView, limit = MAX_PAPER_HI_TILES): PaperChunk[] {
  const halfW = view.viewportW / (2 * Math.max(view.pxPerTile, 0.25)) + VIEW_MARGIN_TILES;
  const halfH = view.viewportH / (2 * Math.max(view.pxPerTile, 0.25)) + VIEW_MARGIN_TILES;
  const c0 = Math.max(0, Math.floor((view.centerTileX - halfW) / m.chunk_tiles));
  const c1 = Math.min(m.cols - 1, Math.floor((view.centerTileX + halfW) / m.chunk_tiles));
  const r0 = Math.max(0, Math.floor((view.centerTileY - halfH) / m.chunk_tiles));
  const r1 = Math.min(m.rows - 1, Math.floor((view.centerTileY + halfH) / m.chunk_tiles));
  const found: { readonly chunk: PaperChunk; readonly distance: number }[] = [];
  for (let cy = r0; cy <= r1; cy += 1) {
    for (let cx = c0; cx <= c1; cx += 1) {
      const x0 = cx * m.chunk_tiles;
      const y0 = cy * m.chunk_tiles;
      const chunk = {
        cx, cy, x0, y0,
        tilesW: Math.min(m.chunk_tiles, MAP_GRID_WIDTH - x0),
        tilesH: Math.min(m.chunk_tiles, MAP_GRID_HEIGHT - y0),
      };
      const dx = x0 + chunk.tilesW * 0.5 - view.centerTileX;
      const dy = y0 + chunk.tilesH * 0.5 - view.centerTileY;
      found.push({ chunk, distance: dx * dx + dy * dy });
    }
  }
  found.sort((a, b) => a.distance - b.distance || a.chunk.cy - b.chunk.cy || a.chunk.cx - b.chunk.cx);
  return found.slice(0, limit).map((f) => f.chunk);
}

/** Close views need few chunks, so those load at full 48 px/tile with `5/6` count hysteresis strictly within 96 MiB (`RC607-P1-01`). */
export function paperChunkScale(
  chunkCount: number,
  pxPerTile: number,
  pixelRatio: number,
  prevScale: 1 | 0.5 = 0.5,
): 1 | 0.5 {
  if (pxPerTile * pixelRatio < FULL_RES_FROM_DEVICE_PX) return 0.5;
  const maxChunks = prevScale === 1 ? FULL_RES_EXIT_CHUNKS : FULL_RES_ENTER_CHUNKS;
  return chunkCount <= maxChunks ? 1 : 0.5;
}
