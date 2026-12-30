/**
 * CPU-side binary decoder & cache for v1 map terrain/grid/qi datasets served at `/assets/map/*`.
 *
 * Loads and decodes:
 * - `continent_11_grid.bin` (`DAOGRID1`, zlib): `BIO1..3`, `SHR1..3`, `MAIN`, `ELEV`, `TEMP`, `RAIN`, `FEAT`, `ROAD`, `REGN`
 * - `continent_11_qi.bin` (`DAOGRID1`, zlib): `S1..3*`, `V1..3*`, `DEN1..3`, `DAN1..3`
 * - `assets/map/terrain/{meta.json,biome.bin,coast.bin,elev.bin,relief.bin,river.bin,temp.bin}` (gzip)
 *
 * Strictly caches ONLY CPU TypedArrays / Canvas objects — NEVER `THREE.Texture` GPU objects —
 * so every `MapScene` mount owns and deterministically disposes its GPU textures via `ResourceScope`.
 */

import { MAP_GRID_HEIGHT, MAP_GRID_WIDTH } from "./map_camera.js";
import { packSignedCoastHalf, packSignedElevHalf } from "./map_half_float.js";
import { buildQiFields, type QiFields } from "./map_qi_fields.js";
import { TERRAIN_TARGET_BIN_URL, decodeTerrainTargetBin } from "./map_terrain_bin.js";

const GRID_BIN_URL = "/assets/map/continent_11_grid.bin";
const QI_BIN_URL = "/assets/map/continent_11_qi.bin";
const TERRAIN_META_URL = "/assets/map/terrain/meta.json";
const TERRAIN_BIOME_URL = "/assets/map/terrain/biome.bin";
const TERRAIN_COAST_URL = "/assets/map/terrain/coast.bin";
const TERRAIN_ELEV_URL = "/assets/map/terrain/elev.bin";
const TERRAIN_RELIEF_URL = "/assets/map/terrain/relief.bin";
const TERRAIN_RIVER_URL = "/assets/map/terrain/river.bin";
const TERRAIN_TEMP_URL = "/assets/map/terrain/temp.bin";

const FINE_RELIEF_W = 1080;
const FINE_RELIEF_H = 720;
const FINE_RIVER_W = 2160;
const FINE_RIVER_H = 1440;

export const ELEMENT_ORDER = [
  "quang",
  "moc",
  "hoa",
  "thuy",
  "kim",
  "tho",
  "loi",
  "bang",
  "am",
  "phong",
] as const;

export type ElementKey = (typeof ELEMENT_ORDER)[number];

/** Canonical 10-element 4-stop radiant dual-gradient RGB stops (0..255) matching `alive_layer.gd`. */
const ELEMENT_LUT_STOPS: Readonly<
  Record<ElementKey, { readonly primary: readonly (readonly [number, number, number])[]; readonly harmonic: readonly (readonly [number, number, number])[] }>
> = {
  hoa: { primary: [[255, 59, 26], [255, 116, 36], [255, 202, 72], [255, 248, 220]], harmonic: [[255, 104, 30], [255, 168, 46], [255, 226, 120], [255, 253, 240]] },
  moc: { primary: [[30, 212, 132], [72, 242, 166], [200, 255, 152], [244, 255, 248]], harmonic: [[156, 232, 58], [216, 248, 88], [248, 255, 158], [255, 255, 238]] },
  loi: { primary: [[126, 66, 255], [182, 120, 255], [228, 200, 255], [250, 242, 255]], harmonic: [[34, 184, 255], [104, 230, 255], [196, 248, 255], [246, 254, 255]] },
  tho: { primary: [[240, 155, 36], [255, 196, 62], [255, 228, 124], [255, 252, 232]], harmonic: [[232, 173, 58], [255, 212, 96], [255, 240, 168], [255, 255, 240]] },
  kim: { primary: [[108, 168, 242], [180, 216, 255], [228, 242, 255], [255, 255, 255]], harmonic: [[232, 184, 74], [255, 220, 116], [255, 240, 176], [255, 255, 244]] },
  thuy: { primary: [[28, 168, 240], [76, 224, 255], [168, 244, 255], [242, 255, 255]], harmonic: [[28, 224, 186], [92, 248, 216], [180, 255, 240], [244, 255, 253]] },
  bang: { primary: [[58, 150, 255], [122, 200, 255], [204, 232, 255], [248, 252, 255]], harmonic: [[84, 196, 255], [156, 228, 255], [220, 246, 255], [255, 255, 255]] },
  am: { primary: [[138, 72, 232], [184, 120, 255], [224, 196, 255], [250, 242, 255]], harmonic: [[94, 100, 240], [148, 156, 255], [206, 212, 255], [244, 246, 255]] },
  phong: { primary: [[46, 216, 174], [108, 244, 210], [208, 255, 240], [248, 255, 253]], harmonic: [[108, 232, 164], [180, 252, 208], [232, 255, 234], [252, 255, 250]] },
  quang: { primary: [[255, 184, 40], [255, 216, 88], [255, 242, 168], [255, 255, 242]], harmonic: [[242, 210, 120], [255, 232, 164], [255, 248, 212], [255, 255, 255]] },
};

interface DaoLayer {
  readonly bytes: number;
  readonly signed: boolean;
  readonly data: Uint8Array;
}

export interface TerrainExtraData {
  readonly width: number;
  readonly height: number;
  readonly fineW: number;
  readonly fineH: number;
  /** `540x360` qi colour map, flow map, density fields, and element indices (v1 `build_qi_textures`). */
  readonly qi: QiFields;
  /** `540x360` RGBA8: R = elev norm, G = road norm, B = temp raw (`C = v/2 - 50`), A = danger `0..255`. */
  readonly elevRoadTempRgba: Uint8Array;
  /** `2160x1440` R8 downsampled river mask (2x2 box average from `4320x2880` matching v1 river_cut 0.38). */
  readonly riverR8: Uint8Array;
  readonly riverW: number;
  readonly riverH: number;
  /** `1080x720` RGBA8 downsampled relief (`R = shade`, `G = slope`, `B = coast fine`, `A = 255`). */
  readonly reliefRgba: Uint8Array;
  /** `2160x1440` signed coastal SDF (`coast.bin`) packed as `R16F` half-floats (`+` water, `-` land). */
  readonly coastFineF16: Uint16Array | null;
  readonly coastFineW: number;
  readonly coastFineH: number;
  /**
   * `540x360` signed elevation metres packed as `R16F` half-floats for true bathymetry below -200 m.
   * Intentionally kept at `540x360` (vs v1 `2160x1440`) to save ~5.8 MiB VRAM with linear filtering.
   */
  readonly elevSignedF16: Uint16Array;
  /** Metadata echoed from `assets/map/terrain/meta.json`. */
  readonly metaSlices: number;
}

let cachedExtraPromise: Promise<TerrainExtraData | null> | null = null;
let cachedLutCanvas: HTMLCanvasElement | null = null;

/** Resets cached terrain-extra promise (used only by unit tests verifying pre-baked `.bin` vs fallback). */
export function resetTerrainExtraCacheForTest(): void {
  cachedExtraPromise = null;
}

async function decompressBytes(raw: ArrayBuffer, format: "deflate" | "gzip"): Promise<Uint8Array> {
  if (typeof DecompressionStream === "undefined") {
    throw new Error(`DecompressionStream(${format}) unavailable`);
  }
  const stream = new Blob([raw]).stream().pipeThrough(new DecompressionStream(format));
  const buf = await new Response(stream).arrayBuffer();
  return new Uint8Array(buf);
}

/** Default timeout (ms) for singleton map asset fetches (`RC16-7A-P2-01`). */
export const MAP_ASSET_FETCH_TIMEOUT_MS = 15_000;

/** Wraps `fetch()` with an `AbortController` timeout so transient stalls fail cleanly (`RC16-7A-P2-01`). */
export async function fetchWithTimeout(
  url: string,
  timeoutMs = MAP_ASSET_FETCH_TIMEOUT_MS,
): Promise<Response> {
  const ctrl = typeof AbortController !== "undefined" ? new AbortController() : null;
  const timer = ctrl !== null ? setTimeout(() => ctrl.abort(), timeoutMs) : null;
  try {
    return await fetch(url, ctrl === null ? undefined : { signal: ctrl.signal });
  } finally {
    if (timer !== null) clearTimeout(timer);
  }
}

async function parseDaoGridFile(url: string): Promise<{
  readonly width: number;
  readonly height: number;
  readonly layers: Map<string, DaoLayer>;
}> {
  const res = await fetchWithTimeout(url);
  if (!res.ok) {
    throw new Error(`HTTP ${res.status} fetching ${url}`);
  }
  const buf = await res.arrayBuffer();
  const bytes = new Uint8Array(buf);
  const view = new DataView(buf);
  if (bytes.length < 14) {
    throw new Error(`${url}: truncated header`);
  }
  const magic = String.fromCharCode(
    bytes[0] ?? 0, bytes[1] ?? 0, bytes[2] ?? 0, bytes[3] ?? 0,
    bytes[4] ?? 0, bytes[5] ?? 0, bytes[6] ?? 0, bytes[7] ?? 0,
  );
  if (magic !== "DAOGRID1") {
    throw new Error(`${url}: invalid magic ${magic}`);
  }
  const width = view.getUint16(8, true);
  const height = view.getUint16(10, true);
  const count = view.getUint16(12, true);
  const layers = new Map<string, DaoLayer>();
  let at = 14;
  const tasks: Array<{ tag: string; nb: number; signed: boolean; slice: ArrayBuffer }> = [];
  for (let i = 0; i < count; i += 1) {
    if (at + 14 > bytes.length) break;
    const tag = String.fromCharCode(
      bytes[at] ?? 0, bytes[at + 1] ?? 0, bytes[at + 2] ?? 0, bytes[at + 3] ?? 0,
    );
    const nb = bytes[at + 4] ?? 1;
    const signed = (bytes[at + 5] ?? 0) === 1;
    const compLen = view.getUint32(at + 10, true);
    at += 14;
    if (at + compLen > bytes.length) break;
    tasks.push({ tag, nb, signed, slice: buf.slice(at, at + compLen) });
    at += compLen;
  }
  // Decompress required layers in parallel cleanly.
  await Promise.all(
    tasks.map(async (t) => {
      const data = await decompressBytes(t.slice, "deflate");
      layers.set(t.tag, { bytes: t.nb, signed: t.signed, data });
    }),
  );
  return { width, height, layers };
}

function readU8(layer: DaoLayer | undefined, i: number): number {
  return layer !== undefined && i < layer.data.length ? (layer.data[i] ?? 0) : 0;
}

function readI16(layer: DaoLayer | undefined, i: number): number {
  if (layer === undefined) return 0;
  const off = i * 2;
  if (off + 1 >= layer.data.length) return 0;
  const v = (layer.data[off] ?? 0) | ((layer.data[off + 1] ?? 0) << 8);
  return layer.signed && v >= 0x8000 ? v - 0x10000 : v;
}

function readU16(layer: DaoLayer | undefined, i: number): number {
  if (layer === undefined) return 0;
  const off = i * 2;
  if (off + 1 >= layer.data.length) return 0;
  return (layer.data[off] ?? 0) | ((layer.data[off + 1] ?? 0) << 8);
}

async function fetchOptionalGzip(url: string): Promise<Uint8Array | null> {
  try {
    const res = await fetchWithTimeout(url);
    if (!res.ok) return null;
    const buf = await res.arrayBuffer();
    return await decompressBytes(buf, "gzip");
  } catch {
    return null;
  }
}

/**
 * Loads and packs `continent_11_grid.bin`, `continent_11_qi.bin`, and `assets/map/terrain/*`
 * into compact CPU textures (`< 6 MiB` total decoded runtime payload).
 * Note: `biomes_array.png` (`1024x19456`, ~80 MiB RGBA) is intentionally skipped in painted-land
 * mode to keep real-GPU RSS comfortably below the 1,400 MiB ceiling.
 */
export function loadTerrainExtraData(): Promise<TerrainExtraData | null> {
  if (cachedExtraPromise !== null) {
    return cachedExtraPromise;
  }
  cachedExtraPromise = (async (): Promise<TerrainExtraData | null> => {
    const [gridRes, qiRes, metaRes] = await Promise.all([
      parseDaoGridFile(GRID_BIN_URL).catch(() => null),
      parseDaoGridFile(QI_BIN_URL).catch(() => null),
      fetchWithTimeout(TERRAIN_META_URL)
        .then((r) => (r.ok ? (r.json() as Promise<{ slices?: number }>) : null))
        .catch(() => null),
    ]);

    const w = MAP_GRID_WIDTH;
    const h = MAP_GRID_HEIGHT;
    const n = w * h;

    const elevRoadTempRgba = new Uint8Array(n * 4);
    const elevMeters = new Int16Array(n);

    const bio1 = gridRes?.layers.get("BIO1");
    const bio2 = gridRes?.layers.get("BIO2");
    const bio3 = gridRes?.layers.get("BIO3");
    const shr1 = gridRes?.layers.get("SHR1");
    const shr2 = gridRes?.layers.get("SHR2");
    const shr3 = gridRes?.layers.get("SHR3");
    const mainL = gridRes?.layers.get("MAIN");
    const elevL = gridRes?.layers.get("ELEV");
    const tempL = gridRes?.layers.get("TEMP");
    const roadL = gridRes?.layers.get("ROAD");

    const dan1 = qiRes?.layers.get("DAN1");
    const dan2 = qiRes?.layers.get("DAN2");
    const dan3 = qiRes?.layers.get("DAN3");
    const qi = buildQiFields((tag, i) => {
      const layer = gridRes?.layers.get(tag) ?? qiRes?.layers.get(tag);
      return layer === undefined ? 0 : layer.bytes === 1 ? readU8(layer, i) : readU16(layer, i);
    }, w, h);

    // Decompress optional fine terrain layers ONE AT A TIME so peak V8/ArrayBuffer
    // memory never spikes with all 6 uncompressed grids alive simultaneously.
    const biomeRaw = mainL === undefined ? await fetchOptionalGzip(TERRAIN_BIOME_URL) : null;
    const elevRaw = elevL === undefined ? await fetchOptionalGzip(TERRAIN_ELEV_URL) : null;
    const tempRaw = tempL === undefined ? await fetchOptionalGzip(TERRAIN_TEMP_URL) : null;
    const fineElevView = elevRaw !== null && elevRaw.byteLength >= 2160 * 1440 * 4
      ? new DataView(elevRaw.buffer, elevRaw.byteOffset, elevRaw.byteLength)
      : null;

    for (let i = 0; i < n; i += 1) {
      const y = Math.floor(i / w);
      const x = i - y * w;
      const b1 = readU8(bio1, i);
      const s1 = readU8(shr1, i);
      const mainBiome = biomeRaw !== null && biomeRaw.length >= 2160 * 1440
        ? (biomeRaw[y * 4 * 2160 + x * 4] ?? readU8(mainL, i))
        : readU8(mainL, i);
      let elevM = readI16(elevL, i);
      if (elevL === undefined && fineElevView !== null) {
        elevM = Math.round(fineElevView.getFloat32((y * 4 * 2160 + x * 4) * 4, true));
      }
      elevMeters[i] = elevM;
      const road = readU8(roadL, i);
      const tempByte = tempRaw !== null && tempRaw.length >= n
        ? (tempRaw[i] ?? 130)
        : (tempL !== undefined ? readU8(tempL, i) : 130);

      const eo = i * 4;
      elevRoadTempRgba[eo] = Math.max(0, Math.min(255, Math.round(((elevM + 200) / 4800) * 255)));
      elevRoadTempRgba[eo + 1] = Math.max(0, Math.min(255, Math.round((road / 3) * 255)));
      elevRoadTempRgba[eo + 2] = tempByte;
      // Share-weighted land danger matching v1 travel_grid.gd (ignores zero-share and lake/sea/invalid sub-biomes 17/18/255).
      const isSea = (b1 === 18 && s1 >= 100) || (mainBiome === 18 && elevM < -20);
      let danger = 0;
      if (!isSea) {
        let wSum = 0;
        let dSum = 0;
        if (s1 > 0 && b1 !== 17 && b1 !== 18 && b1 !== 255) {
          wSum += s1;
          dSum += s1 * (dan1 === undefined ? 0 : dan1.bytes === 1 ? readU8(dan1, i) : readU16(dan1, i));
        }
        if (s1 < 100) {
          const s2 = readU8(shr2, i);
          const b2 = readU8(bio2, i);
          if (s2 > 0 && b2 !== 17 && b2 !== 18 && b2 !== 255) {
            wSum += s2;
            dSum += s2 * (dan2 === undefined ? 0 : dan2.bytes === 1 ? readU8(dan2, i) : readU16(dan2, i));
          }
          const s3 = readU8(shr3, i);
          const b3 = readU8(bio3, i);
          if (s3 > 0 && b3 !== 17 && b3 !== 18 && b3 !== 255) {
            wSum += s3;
            dSum += s3 * (dan3 === undefined ? 0 : dan3.bytes === 1 ? readU8(dan3, i) : readU16(dan3, i));
          }
        }
        danger = wSum > 0 ? dSum / wSum : 0;
      }
      elevRoadTempRgba[eo + 3] = Math.max(0, Math.min(255, Math.round((Math.min(6, danger) / 6) * 255)));
    }

    // Prefer pre-baked target-resolution terrain binary (`T-150`): skips ~50 MiB of 4320x2880/Float32
    // decompression and ~18.7M JS pixel-downscale iterations, falling back seamlessly if absent or corrupt.
    const prebakedRaw = await fetchOptionalGzip(TERRAIN_TARGET_BIN_URL);
    const prebaked =
      prebakedRaw !== null
        ? decodeTerrainTargetBin(prebakedRaw, {
            riverW: FINE_RIVER_W,
            riverH: FINE_RIVER_H,
            reliefW: FINE_RELIEF_W,
            reliefH: FINE_RELIEF_H,
            coastW: 2160,
            coastH: 1440,
          })
        : null;

    let riverR8: Uint8Array;
    let reliefRgba: Uint8Array;
    let coastFineF16: Uint16Array | null;

    if (prebaked !== null) {
      riverR8 = prebaked.riverR8;
      reliefRgba = prebaked.reliefRgba;
      coastFineF16 = prebaked.coastFineF16;
    } else {
      // Fallback: downsample river.bin (4320x2880 R8) -> 2160x1440 R8 (2x2 box average).
      riverR8 = new Uint8Array(FINE_RIVER_W * FINE_RIVER_H);
      const riverRaw = await fetchOptionalGzip(TERRAIN_RIVER_URL);
      if (riverRaw !== null && riverRaw.length >= 4320 * 2880) {
        const srcW = 4320;
        for (let dy = 0; dy < FINE_RIVER_H; dy += 1) {
          const sy0 = dy * 2;
          for (let dx = 0; dx < FINE_RIVER_W; dx += 1) {
            const sx0 = dx * 2;
            const r0 = sy0 * srcW + sx0;
            const r1 = (sy0 + 1) * srcW + sx0;
            const avg = Math.round(
              ((riverRaw[r0] ?? 0) + (riverRaw[r0 + 1] ?? 0) + (riverRaw[r1] ?? 0) + (riverRaw[r1 + 1] ?? 0)) * 0.25,
            );
            riverR8[dy * FINE_RIVER_W + dx] = avg;
          }
        }
      }

      // Fallback: downsample relief.bin (4320x2880 RG8) -> 1080x720 RGBA8 (4x4 box average), freeing before coast.bin loads.
      reliefRgba = new Uint8Array(FINE_RELIEF_W * FINE_RELIEF_H * 4);
      const reliefRaw = await fetchOptionalGzip(TERRAIN_RELIEF_URL);
      const hasRelief = reliefRaw !== null && reliefRaw.length >= 4320 * 2880 * 2;
      for (let dy = 0; dy < FINE_RELIEF_H; dy += 1) {
        const sy0 = dy * 4;
        for (let dx = 0; dx < FINE_RELIEF_W; dx += 1) {
          const dst = (dy * FINE_RELIEF_W + dx) * 4;
          if (hasRelief) {
            const sx0 = dx * 4;
            let sumR = 0;
            let sumG = 0;
            for (let oy = 0; oy < 4; oy += 1) {
              const rowOff = (sy0 + oy) * 4320 + sx0;
              for (let ox = 0; ox < 4; ox += 1) {
                const src = (rowOff + ox) * 2;
                sumR += reliefRaw[src] ?? 128;
                sumG += reliefRaw[src + 1] ?? 0;
              }
            }
            reliefRgba[dst] = Math.round(sumR / 16);
            reliefRgba[dst + 1] = Math.round(sumG / 16);
          } else {
            reliefRgba[dst] = 128;
            reliefRgba[dst + 1] = 0;
          }
          reliefRgba[dst + 2] = 128;
          reliefRgba[dst + 3] = 255;
        }
      }

      // Fallback: load coast.bin last, fold into reliefRgba.B, and pack signed half-float SDF.
      const coastRaw = await fetchOptionalGzip(TERRAIN_COAST_URL);
      if (coastRaw !== null && coastRaw.byteLength >= 2160 * 1440 * 4) {
        const coastView = new DataView(coastRaw.buffer, coastRaw.byteOffset, coastRaw.byteLength);
        for (let dy = 0; dy < FINE_RELIEF_H; dy += 1) {
          for (let dx = 0; dx < FINE_RELIEF_W; dx += 1) {
            const dst = (dy * FINE_RELIEF_W + dx) * 4;
            const ci = (dy * 2 * 2160 + dx * 2) * 4;
            const signedTiles = coastView.getFloat32(ci, true);
            reliefRgba[dst + 2] = Math.max(0, Math.min(255, Math.round(127.5 + signedTiles * 8)));
          }
        }
      }
      coastFineF16 = packSignedCoastHalf(coastRaw, 2160, 1440);
    }

    // Without its grids the map has no qi; let the next mount fetch them again.
    if (gridRes === null || qiRes === null) cachedExtraPromise = null;

    return {
      width: w, height: h, fineW: FINE_RELIEF_W, fineH: FINE_RELIEF_H,
      qi, elevRoadTempRgba, riverR8, riverW: FINE_RIVER_W, riverH: FINE_RIVER_H, reliefRgba,
      coastFineF16,
      coastFineW: 2160, coastFineH: 1440,
      elevSignedF16: packSignedElevHalf(elevMeters),
      metaSlices: metaRes?.slices ?? prebaked?.metaSlices ?? 19,
    };
  })().catch(() => {
    cachedExtraPromise = null;
    return null;
  });
  return cachedExtraPromise;
}

/** Builds and caches the `64x20` 10-element dual-gradient LUT canvas for `map_essence_weave`. */
export function buildElementLutCanvas(): HTMLCanvasElement {
  if (cachedLutCanvas !== null) {
    return cachedLutCanvas;
  }
  const w = 64;
  const h = ELEMENT_ORDER.length * 2;
  const canvas = document.createElement("canvas");
  canvas.width = w;
  canvas.height = h;
  const ctx = canvas.getContext("2d");
  if (ctx !== null) {
    const imgData = ctx.createImageData(w, h);
    const stopPos = [0.0, 0.42, 0.80, 1.0];
    const writeRow = (row: number, stops: readonly (readonly [number, number, number])[]): void => {
      for (let x = 0; x < w; x += 1) {
        const t = x / (w - 1);
        let seg = 0;
        while (seg < stopPos.length - 2 && t > (stopPos[seg + 1] ?? 1)) {
          seg += 1;
        }
        const t0 = stopPos[seg] ?? 0;
        const t1 = stopPos[seg + 1] ?? 1;
        const k = Math.max(0, Math.min(1, (t - t0) / Math.max(1e-4, t1 - t0)));
        const a = stops[seg] ?? [255, 255, 255];
        const b = stops[seg + 1] ?? a;
        const off = (row * w + x) * 4;
        imgData.data[off] = Math.round(a[0] + (b[0] - a[0]) * k);
        imgData.data[off + 1] = Math.round(a[1] + (b[1] - a[1]) * k);
        imgData.data[off + 2] = Math.round(a[2] + (b[2] - a[2]) * k);
        imgData.data[off + 3] = 255;
      }
    };
    for (let i = 0; i < ELEMENT_ORDER.length; i += 1) {
      const ek = ELEMENT_ORDER[i];
      if (ek === undefined) continue;
      const spec = ELEMENT_LUT_STOPS[ek];
      writeRow(i * 2, spec.primary);
      writeRow(i * 2 + 1, spec.harmonic);
    }
    ctx.putImageData(imgData, 0, 0);
  }
  cachedLutCanvas = canvas;
  return canvas;
}
