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

function loadImageElement(url: string): Promise<HTMLImageElement | null> {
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

/** Creates a synchronous painted parchment fallback canvas so frame 0 renders non-blank. */
export function buildParchmentFallbackCanvas(): HTMLCanvasElement {
  const canvas = document.createElement("canvas");
  canvas.width = 512;
  canvas.height = 342;
  const ctx = canvas.getContext("2d");
  if (ctx === null) {
    return canvas;
  }

  const grad = ctx.createRadialGradient(256, 171, 20, 256, 171, 310);
  grad.addColorStop(0, "rgb(218, 201, 162)");
  grad.addColorStop(0.65, "rgb(186, 165, 126)");
  grad.addColorStop(1, "rgb(104, 88, 66)");
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, canvas.width, canvas.height);

  // Subtle cartographic graticule lines for immediate visual structure.
  ctx.strokeStyle = "rgba(62, 46, 28, 0.22)";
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
