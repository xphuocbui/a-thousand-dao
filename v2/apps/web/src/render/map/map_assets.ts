/**
 * CPU-side asset loader and cache for real continent map files served at `/assets/map/*`.
 *
 * Strictly caches raw CPU arrays, parsed JSON, and HTMLImageElements — NEVER `THREE.Texture`
 * GPU objects — so each `MapScene` mount owns and deterministically disposes its GPU textures
 * via `ResourceScope` (`Δgeometries === 0 && Δtextures === 0` across 30 mount/unmount cycles).
 */

import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH } from "./map_camera.js";

const PROVINCE_IDS_URL = "/assets/map/continent_11_province_ids.bin";
const PROVINCES_JSON_URL = "/assets/map/continent_11_provinces.json";
const FAR_MAP_URL = "/assets/map/map_far_paper.jpg";
const NEAR_MAP_URL = "/assets/map/map_near_relief.jpg";

export interface ProvinceStaticMeta {
  readonly id: number;
  readonly key: string;
  readonly region: number;
  readonly centre: readonly [number, number];
  readonly name: string;
  readonly kind: string;
}

export interface BorderPolyline {
  readonly a: number;
  readonly b: number;
  readonly points: readonly number[];
}

export interface MapStaticData {
  readonly idGrid: Uint16Array;
  readonly idRgba: Uint8Array;
  readonly coastDist: Uint8Array;
  readonly provinces: readonly ProvinceStaticMeta[];
  readonly provinceById: ReadonlyMap<number, ProvinceStaticMeta>;
  readonly borderLines: readonly BorderPolyline[];
}

let cachedStaticPromise: Promise<MapStaticData> | null = null;
let cachedFarImgPromise: Promise<HTMLImageElement | null> | null = null;
let cachedNearImgPromise: Promise<HTMLImageElement | null> | null = null;

interface RawProvincesFile {
  readonly provinces?: ReadonlyArray<{
    readonly id?: number;
    readonly key?: string;
    readonly region?: number;
    readonly centre?: readonly number[];
    readonly name?: string;
    readonly kind?: string;
  }>;
  readonly lines?: ReadonlyArray<{
    readonly a?: number;
    readonly b?: number;
    readonly points?: readonly number[];
  }>;
}

function packIdGridToRgba(idGrid: Uint16Array): Uint8Array {
  const rgba = new Uint8Array(idGrid.length * 4);
  for (let i = 0; i < idGrid.length; i += 1) {
    const id = idGrid[i] ?? 0;
    const off = i * 4;
    rgba[off] = id & 0xff;
    rgba[off + 1] = (id >> 8) & 0xff;
    rgba[off + 2] = 0;
    rgba[off + 3] = 255;
  }
  return rgba;
}

/**
 * Builds an unsigned dual-sided coastal distance field (`R8`, `0..255`) from `idGrid`
 * using a fast two-pass chamfer transform:
 * - `127` = land edge, `0` = deep interior land (`>= ~15.8` tiles inland)
 * - `128` = sea edge, `255` = deep open sea (`>= ~15.8` tiles offshore)
 */
function buildCoastDistanceField(idGrid: Uint16Array): Uint8Array {
  const w = MAP_GRID_WIDTH;
  const h = MAP_GRID_HEIGHT;
  const n = w * h;
  const inf = 1e4;
  const distToSea = new Float32Array(n);
  const distToLand = new Float32Array(n);

  for (let i = 0; i < n; i += 1) {
    const isLand = (idGrid[i] ?? 0) > 0;
    distToSea[i] = isLand ? inf : 0;
    distToLand[i] = isLand ? 0 : inf;
  }

  const sweep = (buf: Float32Array): void => {
    const diag = 1.4142;
    for (let y = 0; y < h; y += 1) {
      const ro = y * w;
      for (let x = 0; x < w; x += 1) {
        const i = ro + x;
        let d = buf[i] ?? inf;
        if (x > 0) d = Math.min(d, (buf[i - 1] ?? inf) + 1);
        if (y > 0) {
          d = Math.min(d, (buf[i - w] ?? inf) + 1);
          if (x > 0) d = Math.min(d, (buf[i - w - 1] ?? inf) + diag);
          if (x + 1 < w) d = Math.min(d, (buf[i - w + 1] ?? inf) + diag);
        }
        buf[i] = d;
      }
    }
    for (let y = h - 1; y >= 0; y -= 1) {
      const ro = y * w;
      for (let x = w - 1; x >= 0; x -= 1) {
        const i = ro + x;
        let d = buf[i] ?? inf;
        if (x + 1 < w) d = Math.min(d, (buf[i + 1] ?? inf) + 1);
        if (y + 1 < h) {
          d = Math.min(d, (buf[i + w] ?? inf) + 1);
          if (x + 1 < w) d = Math.min(d, (buf[i + w + 1] ?? inf) + diag);
          if (x > 0) d = Math.min(d, (buf[i + w - 1] ?? inf) + diag);
        }
        buf[i] = d;
      }
    }
  };

  sweep(distToSea);
  sweep(distToLand);

  const out = new Uint8Array(n);
  const scale = 8;
  for (let i = 0; i < n; i += 1) {
    if ((idGrid[i] ?? 0) > 0) {
      const d = Math.max(0, (distToSea[i] ?? 0) - 0.5);
      out[i] = Math.max(0, Math.min(127, Math.round(127 - d * scale)));
    } else {
      const d = Math.max(0, (distToLand[i] ?? 0) - 0.5);
      out[i] = Math.max(128, Math.min(255, Math.round(128 + d * scale)));
    }
  }
  return out;
}

export function loadImageElement(url: string): Promise<HTMLImageElement | null> {
  return new Promise((resolve) => {
    const img = new Image();
    img.decoding = "async";
    img.crossOrigin = "anonymous";
    img.onload = () => resolve(img);
    img.onerror = () => resolve(null);
    img.src = url;
  });
}

/** Loads and caches CPU province ID grid + metadata + 1,770 border polylines once per session. */
export function loadMapStaticData(): Promise<MapStaticData> {
  if (cachedStaticPromise !== null) {
    return cachedStaticPromise;
  }
  cachedStaticPromise = (async (): Promise<MapStaticData> => {
    const [binRes, jsonRes] = await Promise.all([
      fetch(PROVINCE_IDS_URL),
      fetch(PROVINCES_JSON_URL),
    ]);
    if (!binRes.ok) {
      throw new Error(`HTTP ${binRes.status} fetching ${PROVINCE_IDS_URL}`);
    }
    if (!jsonRes.ok) {
      throw new Error(`HTTP ${jsonRes.status} fetching ${PROVINCES_JSON_URL}`);
    }

    const [rawBuf, rawJson] = await Promise.all([
      binRes.arrayBuffer(),
      jsonRes.json() as Promise<RawProvincesFile>,
    ]);

    const expectedLen = MAP_GRID_WIDTH * MAP_GRID_HEIGHT;
    const view = new DataView(rawBuf);
    const idGrid = new Uint16Array(expectedLen);
    const available = Math.min(expectedLen, Math.floor(rawBuf.byteLength / 2));
    for (let i = 0; i < available; i += 1) {
      idGrid[i] = view.getUint16(i * 2, true);
    }
    const idRgba = packIdGridToRgba(idGrid);
    const coastDist = buildCoastDistanceField(idGrid);

    const provinces: ProvinceStaticMeta[] = [];
    const provinceById = new Map<number, ProvinceStaticMeta>();
    for (const raw of rawJson.provinces ?? []) {
      const id = raw.id ?? 0;
      if (id <= 0) {
        continue;
      }
      const cx = raw.centre?.[0] ?? 0;
      const cy = raw.centre?.[1] ?? 0;
      const meta: ProvinceStaticMeta = {
        id,
        key: raw.key ?? `v${id}`,
        region: raw.region ?? 0,
        centre: [cx, cy],
        name: raw.name ?? `Province ${id}`,
        kind: raw.kind ?? "",
      };
      provinces.push(meta);
      provinceById.set(id, meta);
    }

    const borderLines: BorderPolyline[] = [];
    for (const line of rawJson.lines ?? []) {
      if (line.points === undefined || line.points.length < 4) {
        continue;
      }
      borderLines.push({
        a: line.a ?? 0,
        b: line.b ?? 0,
        points: line.points,
      });
    }

    return {
      idGrid,
      idRgba,
      coastDist,
      provinces,
      provinceById,
      borderLines,
    };
  })().catch((err: unknown) => {
    cachedStaticPromise = null;
    throw err;
  });
  return cachedStaticPromise;
}

/** Decodes a painted map JPEG downscaled to `maxWidth` as an `ImageBitmap` (no permanent module cache). */
export async function loadDownscaledMapBitmap(
  url: string,
  maxWidth = 2048,
): Promise<ImageBitmap | HTMLImageElement | null> {
  if (typeof createImageBitmap === "function") {
    try {
      const res = await fetch(url);
      if (!res.ok) return null;
      const blob = await res.blob();
      const raw = await createImageBitmap(blob);
      if (raw.width <= maxWidth) return raw;
      const targetW = maxWidth;
      const targetH = Math.max(1, Math.round((raw.height * maxWidth) / raw.width));
      const resized = await createImageBitmap(raw, {
        resizeWidth: targetW,
        resizeHeight: targetH,
        resizeQuality: "high",
      });
      raw.close();
      return resized;
    } catch {
      return null;
    }
  }
  return loadImageElement(url);
}

/** Loads the far parchment map texture downscaled to `1280px` wide (`~4.4 MiB` vs `126 MiB` full+mips). */
export function loadFarMapBitmap(): Promise<ImageBitmap | HTMLImageElement | null> {
  return loadDownscaledMapBitmap(FAR_MAP_URL, 1280);
}

/** Loads the near relief map texture downscaled to `1280px` wide (`~4.4 MiB` vs `249 MiB` full+mips). */
export function loadNearMapBitmap(): Promise<ImageBitmap | HTMLImageElement | null> {
  return loadDownscaledMapBitmap(NEAR_MAP_URL, 1280);
}

/** Loads and caches the painted far parchment map image (`4608x3072`). */
export function loadFarMapImage(): Promise<HTMLImageElement | null> {
  if (cachedFarImgPromise === null) {
    cachedFarImgPromise = loadImageElement(FAR_MAP_URL);
  }
  return cachedFarImgPromise;
}

/** Loads and caches the painted near relief map image (`6480x4320`). */
export function loadNearMapImage(): Promise<HTMLImageElement | null> {
  if (cachedNearImgPromise === null) {
    cachedNearImgPromise = loadImageElement(NEAR_MAP_URL);
  }
  return cachedNearImgPromise;
}

/** Creates a synchronous luminous Song ink-wash sea fallback canvas so frame 0 renders cleanly. */
export function buildParchmentFallbackCanvas(): HTMLCanvasElement {
  const canvas = document.createElement("canvas");
  canvas.width = 512;
  canvas.height = 342;
  const ctx = canvas.getContext("2d");
  if (ctx === null) {
    return canvas;
  }

  const grad = ctx.createRadialGradient(256, 171, 24, 256, 171, 320);
  grad.addColorStop(0, "rgb(207, 224, 221)");
  grad.addColorStop(0.55, "rgb(180, 205, 210)");
  grad.addColorStop(1, "rgb(147, 178, 192)");
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, canvas.width, canvas.height);

  // Subtle cartographic graticule lines for immediate visual structure.
  ctx.strokeStyle = "rgba(62, 52, 38, 0.14)";
  ctx.lineWidth = 1;
  for (let x = 0; x <= canvas.width; x += 64) {
    ctx.beginPath();
    ctx.moveTo(x, 0);
    ctx.lineTo(x, canvas.height);
    ctx.stroke();
  }
  for (let y = 0; y <= canvas.height; y += 57) {
    ctx.beginPath();
    ctx.moveTo(0, y);
    ctx.lineTo(canvas.width, y);
    ctx.stroke();
  }
  return canvas;
}
