/**
 * Pooled `<canvas>` flipbook renderer for `NonCombatFxController` (RC07-P0-01).
 *
 * All 7 shipped non-combat flipbooks (`assets/vfx/flipbooks/*.webp`) are alpha-less RGB
 * black-backed 4x4 sheets. CSS `mix-blend-mode: screen` traps them inside isolated stacking
 * contexts (opacity < 1 / transform), stamping opaque black discs over parchment UI.
 *
 * This module decodes each URL once into an offscreen alpha-keyed canvas using the exact
 * luminance/peak smoothstep key and per-cell elliptical vignette from v1
 * `vfx_flipbook_add.gdshader`, then blits the active cell per frame with `drawImage`
 * (zero CSS `mix-blend-mode` isolation, zero per-frame pixel loops).
 */

import { computeFlipbookFrame } from "./non_combat_catalog.js";

const BLACK_FLOOR = 0.05;
const BLACK_CEIL = 0.30;
const VIG_INNER = 0.68;
const VIG_OUTER = 0.97;
const MAX_CACHED_SHEETS = 16;
const SHEET_FAILURE_RETRY_MS = 15_000;

interface CachedSheet {
  readonly canvas: HTMLCanvasElement;
  readonly width: number;
  readonly height: number;
}

type SheetEntry =
  | { readonly state: "loading"; readonly listeners: Map<HTMLCanvasElement, () => void> }
  | { readonly state: "ready"; readonly sheet: CachedSheet }
  | { readonly state: "failed"; readonly retryAtMs: number };

const sheetCache = new Map<string, SheetEntry>();
const vignetteLutCache = new Map<string, Float32Array>();
const lastDrawKeyByCanvas = new WeakMap<HTMLCanvasElement, string>();
let cacheEpoch = 0;
let cacheRetainCount = 0;

function releaseSheetBacking(entry: SheetEntry | undefined): void {
  if (entry?.state === "ready") {
    entry.sheet.canvas.width = 0;
    entry.sheet.canvas.height = 0;
  }
}

/** Evicts oldest non-loading entries until `sheetCache.size <= maxEntries`. */
function trimSheetCache(maxEntries: number): void {
  if (sheetCache.size <= maxEntries) return;
  for (const [k, entry] of [...sheetCache.entries()]) {
    if (sheetCache.size <= maxEntries) break;
    if (entry.state === "loading") continue;
    releaseSheetBacking(entry);
    sheetCache.delete(k);
  }
}

function clamp01(value: number): number {
  if (!Number.isFinite(value)) return 0;
  return value <= 0 ? 0 : value >= 1 ? 1 : value;
}

function smoothstep(edge0: number, edge1: number, x: number): number {
  const t = clamp01((x - edge0) / Math.max(1e-6, edge1 - edge0));
  return t * t * (3 - 2 * t);
}

/**
 * Pure alpha-key + per-cell elliptical vignette formula matching v1
 * `vfx_flipbook_add.gdshader:48,55`. Exported for deterministic unit checks.
 */
export function computeFlipbookKeyAlpha(
  r255: number,
  g255: number,
  b255: number,
  cellU: number,
  cellV: number,
): number {
  const r = clamp01(r255 / 255);
  const g = clamp01(g255 / 255);
  const b = clamp01(b255 / 255);
  const peak = Math.max(r, g, b);
  const luma = 0.299 * r + 0.587 * g + 0.114 * b;
  const keyAlpha = smoothstep(BLACK_FLOOR, BLACK_CEIL, Math.max(peak * 0.80, luma));
  const ellipR = Math.hypot((cellU - 0.5) * 2, (cellV - 0.5) * 2);
  const vig = 1 - smoothstep(VIG_INNER, VIG_OUTER, ellipR);
  return clamp01(keyAlpha * vig);
}

/** Builds or retrieves a cached 1-cell elliptical vignette LUT (`16x` fewer `Math.hypot` calls per sheet). */
function getCellVignetteLut(cellW: number, cellH: number): Float32Array {
  const key = `${cellW}x${cellH}`;
  const cached = vignetteLutCache.get(key);
  if (cached !== undefined) return cached;
  if (vignetteLutCache.size >= 8) vignetteLutCache.clear();
  const lut = new Float32Array(cellW * cellH);
  for (let y = 0; y < cellH; y += 1) {
    const cy = ((y + 0.5) / cellH - 0.5) * 2;
    const cy2 = cy * cy;
    const row = y * cellW;
    for (let x = 0; x < cellW; x += 1) {
      const cx = ((x + 0.5) / cellW - 0.5) * 2;
      lut[row + x] = 1 - smoothstep(VIG_INNER, VIG_OUTER, Math.sqrt(cx * cx + cy2));
    }
  }
  vignetteLutCache.set(key, lut);
  return lut;
}

/**
 * Pure RGBA in-place alpha-keying + cached per-cell elliptical vignette pass used when baking
 * decoded flipbook sheets. Exported for deterministic unit tests.
 */
export function bakeKeyedSheetFromRgba(
  data: Uint8ClampedArray,
  width: number,
  height: number,
  cols: number,
  rows: number,
): void {
  const safeCols = Math.max(1, Math.floor(cols));
  const safeRows = Math.max(1, Math.floor(rows));
  const cellW = width / safeCols;
  const cellH = height / safeRows;
  const exactCell = Number.isInteger(cellW) && Number.isInteger(cellH) && cellW > 0 && cellH > 0;
  const lut = exactCell ? getCellVignetteLut(cellW, cellH) : null;
  for (let y = 0; y < height; y += 1) {
    const localY = exactCell ? y % cellH : 0;
    const cy = exactCell ? 0 : (((y % cellH) + 0.5) / cellH - 0.5) * 2;
    const rowOff = y * width;
    const lutRow = exactCell ? localY * cellW : 0;
    for (let x = 0; x < width; x += 1) {
      const i = (rowOff + x) * 4;
      const r = (data[i] ?? 0) / 255;
      const g = (data[i + 1] ?? 0) / 255;
      const b = (data[i + 2] ?? 0) / 255;
      const peak = r >= g ? (r >= b ? r : b) : g >= b ? g : b;
      const luma = 0.299 * r + 0.587 * g + 0.114 * b;
      const keyAlpha = smoothstep(BLACK_FLOOR, BLACK_CEIL, Math.max(peak * 0.80, luma));
      const vig = lut !== null
        ? (lut[lutRow + (x % cellW)] ?? 0)
        : 1 - smoothstep(VIG_INNER, VIG_OUTER, Math.hypot((((x % cellW) + 0.5) / cellW - 0.5) * 2, cy));
      const prevA = (data[i + 3] ?? 255) / 255;
      data[i + 3] = Math.round(clamp01(prevA * keyAlpha * vig) * 255);
    }
  }
}

/**
 * Applies black-background luminance keying and per-cell elliptical edge feathering
 * directly into an RGBA `ImageData` buffer once at sheet decode time.
 */
function bakeKeyedSheetCanvas(
  doc: Document,
  img: HTMLImageElement,
  cols: number,
  rows: number,
): CachedSheet | null {
  const width = img.naturalWidth || img.width;
  const height = img.naturalHeight || img.height;
  if (width <= 0 || height <= 0) return null;
  const canvas = doc.createElement("canvas");
  canvas.width = width;
  canvas.height = height;
  const ctx = canvas.getContext("2d", { willReadFrequently: true });
  if (ctx === null) {
    canvas.width = 0;
    canvas.height = 0;
    return null;
  }
  ctx.drawImage(img, 0, 0, width, height);
  let imgData: ImageData;
  try {
    imgData = ctx.getImageData(0, 0, width, height);
  } catch {
    canvas.width = 0;
    canvas.height = 0;
    return null;
  }
  bakeKeyedSheetFromRgba(imgData.data, width, height, cols, rows);
  ctx.putImageData(imgData, 0, 0);
  return { canvas, width, height };
}

function cacheKey(url: string, cols: number, rows: number): string {
  return `${url}|${cols}x${rows}`;
}

function startSheetPrebake(
  doc: Document,
  url: string,
  cols: number,
  rows: number,
  listener?: readonly [HTMLCanvasElement, () => void],
): CachedSheet | null {
  const key = cacheKey(url, cols, rows);
  const existing = sheetCache.get(key);
  if (existing !== undefined) {
    if (existing.state === "ready") {
      // Refresh LRU recency on hit (RC507-P1-10).
      sheetCache.delete(key);
      sheetCache.set(key, existing);
      return existing.sheet;
    }
    if (existing.state === "loading") {
      if (listener !== undefined) existing.listeners.set(listener[0], listener[1]);
      return null;
    }
    if (Date.now() < existing.retryAtMs) return null;
    sheetCache.delete(key);
  }
  if (typeof Image === "undefined") return null;
  trimSheetCache(MAX_CACHED_SHEETS - 1);
  const myEpoch = cacheEpoch;
  const listeners = new Map<HTMLCanvasElement, () => void>(listener !== undefined ? [listener] : []);
  sheetCache.set(key, { state: "loading", listeners });
  const img = new Image();
  img.decoding = "async";
  img.onload = () => {
    if (cacheEpoch !== myEpoch) {
      listeners.clear();
      return;
    }
    const sheet = bakeKeyedSheetCanvas(doc, img, cols, rows);
    if (cacheEpoch !== myEpoch) {
      if (sheet !== null) {
        sheet.canvas.width = 0;
        sheet.canvas.height = 0;
      }
      listeners.clear();
      return;
    }
    if (sheet === null) {
      sheetCache.set(key, { state: "failed", retryAtMs: Date.now() + SHEET_FAILURE_RETRY_MS });
      listeners.clear();
      return;
    }
    sheetCache.set(key, { state: "ready", sheet });
    trimSheetCache(MAX_CACHED_SHEETS);
    for (const fn of listeners.values()) fn();
    listeners.clear();
  };
  img.onerror = () => {
    if (cacheEpoch !== myEpoch) {
      listeners.clear();
      return;
    }
    sheetCache.set(key, { state: "failed", retryAtMs: Date.now() + SHEET_FAILURE_RETRY_MS });
    listeners.clear();
  };
  img.src = url;
  return null;
}

function requestKeyedSheet(
  canvas: HTMLCanvasElement,
  url: string,
  cols: number,
  rows: number,
  onReady: () => void,
): CachedSheet | null {
  return startSheetPrebake(canvas.ownerDocument, url, cols, rows, [canvas, onReady]);
}

/** Proactively pre-bakes flipbook sheets into the alpha-keyed canvas cache before first FX cue. */
export function prebakeFlipbookSheets(
  doc: Document,
  urls: readonly string[],
  cols = 4,
  rows = 4,
): number {
  let initiated = 0;
  for (let i = 0; i < urls.length; i += 1) {
    const url = urls[i];
    if (url === undefined || url.length === 0) continue;
    const key = cacheKey(url, cols, rows);
    const existing = sheetCache.get(key);
    if (existing !== undefined && (existing.state === "ready" || existing.state === "loading")) continue;
    startSheetPrebake(doc, url, cols, rows);
    initiated += 1;
  }
  return initiated;
}

/** Staggers flipbook pre-baking across idle ticks; returns a cancel callback for unmount cleanup. */
export function scheduleIdleFlipbookPrebake(
  doc: Document,
  urls: readonly string[],
  cols = 4,
  rows = 4,
): () => void {
  let cancelled = false;
  let idx = 0;
  let timerId: ReturnType<typeof setTimeout> | null = null;
  const step = (): void => {
    timerId = null;
    if (cancelled || idx >= urls.length) return;
    const url = urls[idx];
    idx += 1;
    if (url !== undefined) startSheetPrebake(doc, url, cols, rows);
    if (!cancelled && idx < urls.length) timerId = setTimeout(step, 120);
  };
  if (urls.length > 0 && typeof setTimeout === "function") timerId = setTimeout(step, 350);
  return () => {
    cancelled = true;
    if (timerId !== null) {
      clearTimeout(timerId);
      timerId = null;
    }
  };
}

/** Creates a sized flipbook `<canvas>` child configured for zero-isolation alpha blits. */
export function createFlipbookCanvas(doc: Document, sizePx: number): HTMLCanvasElement {
  const canvas = doc.createElement("canvas");
  const px = Math.max(64, Math.min(512, Math.round(sizePx)));
  canvas.width = px;
  canvas.height = px;
  canvas.setAttribute("data-fx-flipbook-canvas", "true");
  canvas.style.position = "absolute";
  canvas.style.inset = "0";
  canvas.style.width = "100%";
  canvas.style.height = "100%";
  canvas.style.pointerEvents = "none";
  return canvas;
}

/** Optional draw modulation matching v1 `vfx_flipbook_add.gdshader` tint & blend. */
export interface FlipbookDrawOptions {
  readonly accentRgb?: readonly [number, number, number];
  readonly additive?: boolean;
}

/**
 * Draws the active flipbook frame with energy-conserving temporal crossfade matching v1
 * `vfx_flipbook_add.gdshader:37-43` (RC507-P2-11, RC507-P3-10). Returns `true` when drawn from cache.
 */
export function drawFlipbookCanvasFrame(
  canvas: HTMLCanvasElement,
  url: string,
  progress01: number,
  cols: number,
  rows: number,
  alpha: number,
  options?: FlipbookDrawOptions,
): boolean {
  const ctx = canvas.getContext("2d");
  if (ctx === null) return false;
  if (alpha <= 0.002) {
    lastDrawKeyByCanvas.delete(canvas);
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    return false;
  }
  const sheet = requestKeyedSheet(canvas, url, cols, rows, () => {
    if (canvas.isConnected) {
      drawFlipbookCanvasFrame(canvas, url, progress01, cols, rows, alpha, options);
    }
  });
  if (sheet === null) {
    lastDrawKeyByCanvas.delete(canvas);
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    return false;
  }
  const tint = options?.accentRgb;
  const drawKey = `${cacheEpoch}|${url}|${cols}x${rows}|${canvas.width}x${canvas.height}|${Math.round(clamp01(progress01) * 240)}|${Math.round(clamp01(alpha) * 100)}|${options?.additive === false ? 0 : 1}|${tint !== undefined ? `${Math.round(tint[0] * 255)},${Math.round(tint[1] * 255)},${Math.round(tint[2] * 255)}` : ""}`;
  if (lastDrawKeyByCanvas.get(canvas) === drawKey) return true;
  lastDrawKeyByCanvas.set(canvas, drawKey);
  ctx.clearRect(0, 0, canvas.width, canvas.height);
  const safeCols = Math.max(1, Math.floor(cols));
  const safeRows = Math.max(1, Math.floor(rows));
  const total = safeCols * safeRows;
  const frameF = clamp01(progress01) * Math.max(0, total - 1);
  const idx0 = Math.min(total - 1, Math.floor(frameF));
  const idx1 = Math.min(total - 1, idx0 + 1);
  const fracT = frameF - idx0;
  const cellW = sheet.width / safeCols;
  const cellH = sheet.height / safeRows;
  const insetX = cellW * 0.005;
  const insetY = cellH * 0.005;
  const srcW = Math.max(1, cellW - insetX * 2);
  const srcH = Math.max(1, cellH - insetY * 2);
  const sample0 = computeFlipbookFrame(total > 1 ? idx0 / (total - 1) : 0, safeCols, safeRows);
  const blending = idx1 !== idx0 && fracT > 0.02;
  const nonAdditive = options?.additive === false;
  // For `source-over` crossfades, draw idx0 at full alpha before blending idx1 at `alpha * fracT` so opaque pixels avoid a 0.75 alpha dip (`RC15-7B-P2-05`).
  const w0 = blending && !nonAdditive ? 1 - fracT : 1;
  ctx.save();
  ctx.globalCompositeOperation = "source-over";
  ctx.globalAlpha = clamp01(alpha * w0);
  ctx.drawImage(
    sheet.canvas,
    sample0.col * cellW + insetX,
    sample0.row * cellH + insetY,
    srcW,
    srcH,
    0,
    0,
    canvas.width,
    canvas.height,
  );
  if (blending) {
    const sample1 = computeFlipbookFrame(total > 1 ? idx1 / (total - 1) : 0, safeCols, safeRows);
    ctx.globalCompositeOperation = nonAdditive ? "source-over" : "lighter";
    ctx.globalAlpha = clamp01(alpha * fracT);
    ctx.drawImage(
      sheet.canvas,
      sample1.col * cellW + insetX,
      sample1.row * cellH + insetY,
      srcW,
      srcH,
      0,
      0,
      canvas.width,
      canvas.height,
    );
  }
  if (tint !== undefined && Math.abs(tint[0] - 1) + Math.abs(tint[1] - 1) + Math.abs(tint[2] - 1) > 0.08) {
    const r = Math.round(clamp01(tint[0]) * 255);
    const g = Math.round(clamp01(tint[1]) * 255);
    const b = Math.round(clamp01(tint[2]) * 255);
    ctx.globalCompositeOperation = "source-atop";
    ctx.globalAlpha = 0.22;
    ctx.fillStyle = `rgb(${r}, ${g}, ${b})`;
    ctx.fillRect(0, 0, canvas.width, canvas.height);
  }
  ctx.restore();
  return true;
}

/** Increments active controller refcount so cached flipbook canvases stay warm while mounted. */
export function retainFlipbookCanvasCache(): void {
  cacheRetainCount += 1;
}

/** Decrements active controller refcount and releases all cached flipbook canvases when refcount hits 0. */
export function releaseFlipbookCanvasCache(): void {
  cacheRetainCount = Math.max(0, cacheRetainCount - 1);
  if (cacheRetainCount === 0) {
    clearFlipbookCanvasCache();
  }
}

/** Returns current number of cached flipbook sheet entries (for diagnostics & unit tests). */
export function getFlipbookCanvasCacheSize(): number {
  return sheetCache.size;
}

/** Releases backing stores, bumps `cacheEpoch`, and clears cached decoded flipbook canvases (RC607-P2-19). */
export function clearFlipbookCanvasCache(): void {
  cacheEpoch += 1;
  for (const entry of sheetCache.values()) {
    releaseSheetBacking(entry);
  }
  sheetCache.clear();
}
