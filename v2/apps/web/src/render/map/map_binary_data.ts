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

const GRID_BIN_URL = "/assets/map/continent_11_grid.bin";
const QI_BIN_URL = "/assets/map/continent_11_qi.bin";
const TERRAIN_META_URL = "/assets/map/terrain/meta.json";
const TERRAIN_BIOME_URL = "/assets/map/terrain/biome.bin";
const TERRAIN_COAST_URL = "/assets/map/terrain/coast.bin";
const TERRAIN_ELEV_URL = "/assets/map/terrain/elev.bin";
const TERRAIN_RELIEF_URL = "/assets/map/terrain/relief.bin";
const TERRAIN_RIVER_URL = "/assets/map/terrain/river.bin";
const TERRAIN_TEMP_URL = "/assets/map/terrain/temp.bin";

const FINE_RIVER_W = 1080;
const FINE_RIVER_H = 720;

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

/** Mineral-pigment RGB tints (0..1) for smooth terrain-integrated `qi_color_map`. */
const ELEMENT_BASE_RGB: Readonly<Record<ElementKey, readonly [number, number, number]>> = {
  quang: [0.98, 0.84, 0.36],
  moc: [0.22, 0.78, 0.48],
  hoa: [0.95, 0.40, 0.18],
  thuy: [0.18, 0.70, 0.88],
  kim: [0.76, 0.84, 0.96],
  tho: [0.88, 0.68, 0.32],
  loi: [0.64, 0.42, 0.95],
  bang: [0.46, 0.82, 0.98],
  am: [0.56, 0.38, 0.82],
  phong: [0.30, 0.88, 0.72],
};

const ELEMENT_TOPO: Readonly<
  Record<ElementKey, { readonly valley: number; readonly ridge: number; readonly tempo: number; readonly crisp: number }>
> = {
  moc: { valley: 0.90, ridge: 0.28, tempo: 0.32, crisp: 0.38 },
  thuy: { valley: 0.95, ridge: 0.12, tempo: 0.24, crisp: 0.34 },
  phong: { valley: 0.56, ridge: 0.52, tempo: 0.92, crisp: 0.46 },
  tho: { valley: 0.30, ridge: 0.88, tempo: 0.16, crisp: 0.58 },
  kim: { valley: 0.18, ridge: 0.94, tempo: 0.56, crisp: 0.88 },
  hoa: { valley: 0.26, ridge: 0.84, tempo: 0.78, crisp: 0.68 },
  loi: { valley: 0.20, ridge: 0.96, tempo: 0.96, crisp: 0.92 },
  bang: { valley: 0.44, ridge: 0.74, tempo: 0.22, crisp: 0.78 },
  am: { valley: 0.82, ridge: 0.36, tempo: 0.26, crisp: 0.44 },
  quang: { valley: 0.24, ridge: 0.90, tempo: 0.62, crisp: 0.82 },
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
  /** `540x360` RGBA8: RGB = weighted elemental tint, A = normalized qi strength `0..255`. */
  readonly qiColorRgba: Uint8Array;
  /** `540x360` RGBA8: R = valley affinity, G = ridge affinity, B = flow tempo, A = danger `0..255`. */
  readonly qiFlowRgba: Uint8Array;
  /** `540x360` RGBA8: R = elev norm, G = road norm, B = temp raw (`C = v/2 - 50`), A = biome main id. */
  readonly elevRoadTempRgba: Uint8Array;
  /** `1080x720` R8 downsampled river mask (max-pooled from `4320x2880` so rivers never break). */
  readonly riverR8: Uint8Array;
  /** `1080x720` RGBA8 downsampled relief (`R = shade`, `G = slope`, `B = coast fine`, `A = 255`). */
  readonly reliefRgba: Uint8Array;
  /** `540x360` float qi density for `map_alive_layer.ts` anchor placement. */
  readonly qiDensity: Float32Array;
  /** `540x360` dominant element index (`0..9` into `ELEMENT_ORDER`). */
  readonly qiElementIdx: Uint8Array;
  /** `540x360` raw danger (`0..255`). */
  readonly qiDanger: Uint8Array;
  /** `540x360` road tier (`0..3`). */
  readonly roadTier: Uint8Array;
  /** `540x360` terrain elevation in metres. */
  readonly elevMeters: Int16Array;
  /** `2160x1440` signed coastal SDF (`coast.bin`) packed as `R16F` half-floats (`+` water, `-` land). */
  readonly coastFineF16: Uint16Array | null;
  readonly coastFineW: number;
  readonly coastFineH: number;
  /** `540x360` signed elevation metres packed as `R16F` half-floats for true bathymetry below -200 m. */
  readonly elevSignedF16: Uint16Array;
  /** Metadata echoed from `assets/map/terrain/meta.json`. */
  readonly metaSlices: number;
}

export interface QiStreamAnchor {
  readonly tileX: number;
  readonly tileY: number;
  readonly density: number;
  readonly elementIdx: number;
  readonly harmonicIdx: number;
  readonly dirX: number;
  readonly dirY: number;
}

let cachedExtraPromise: Promise<TerrainExtraData | null> | null = null;
let cachedLutCanvas: HTMLCanvasElement | null = null;

async function decompressBytes(raw: ArrayBuffer, format: "deflate" | "gzip"): Promise<Uint8Array> {
  if (typeof DecompressionStream === "undefined") {
    throw new Error(`DecompressionStream(${format}) unavailable`);
  }
  const stream = new Blob([raw]).stream().pipeThrough(new DecompressionStream(format));
  const buf = await new Response(stream).arrayBuffer();
  return new Uint8Array(buf);
}

async function parseDaoGridFile(url: string): Promise<{
  readonly width: number;
  readonly height: number;
  readonly layers: Map<string, DaoLayer>;
}> {
  const res = await fetch(url);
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
    const res = await fetch(url);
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
      fetch(TERRAIN_META_URL)
        .then((r) => (r.ok ? (r.json() as Promise<{ slices?: number }>) : null))
        .catch(() => null),
    ]);

    const w = MAP_GRID_WIDTH;
    const h = MAP_GRID_HEIGHT;
    const n = w * h;

    const qiColorRgba = new Uint8Array(n * 4);
    const qiFlowRgba = new Uint8Array(n * 4);
    const elevRoadTempRgba = new Uint8Array(n * 4);
    const qiDensity = new Float32Array(n);
    const qiElementIdx = new Uint8Array(n);
    const qiDanger = new Uint8Array(n);
    const roadTier = new Uint8Array(n);
    const elevMeters = new Int16Array(n);

    const bio1 = gridRes?.layers.get("BIO1");
    const shr1 = gridRes?.layers.get("SHR1");
    const mainL = gridRes?.layers.get("MAIN");
    const elevL = gridRes?.layers.get("ELEV");
    const tempL = gridRes?.layers.get("TEMP");
    const roadL = gridRes?.layers.get("ROAD");

    const sTags = ["MO", "HO", "TH", "KI", "TY"] as const;
    const sEl: readonly ElementKey[] = ["moc", "hoa", "tho", "kim", "thuy"];
    const vTags = ["QU", "LO", "BA", "AM", "PH"] as const;
    const vEl: readonly ElementKey[] = ["quang", "loi", "bang", "am", "phong"];
    const den1 = qiRes?.layers.get("DEN1");
    const den2 = qiRes?.layers.get("DEN2");
    const den3 = qiRes?.layers.get("DEN3");
    const dan1 = qiRes?.layers.get("DAN1");
    const dan2 = qiRes?.layers.get("DAN2");
    const dan3 = qiRes?.layers.get("DAN3");
    const sLayers = sTags.map((t) => qiRes?.layers.get(`S1${t}`));
    const vLayers = vTags.map((t) => qiRes?.layers.get(`V1${t}`));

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
      roadTier[i] = road;
      const tempByte = tempRaw !== null && tempRaw.length >= n
        ? (tempRaw[i] ?? 130)
        : (tempL !== undefined ? readU8(tempL, i) : 130);

      const eo = i * 4;
      elevRoadTempRgba[eo] = Math.max(0, Math.min(255, Math.round(((elevM + 200) / 4800) * 255)));
      elevRoadTempRgba[eo + 1] = Math.max(0, Math.min(255, Math.round((road / 3) * 255)));
      elevRoadTempRgba[eo + 2] = tempByte;
      elevRoadTempRgba[eo + 3] = mainBiome;

      // Skip deep open sea for qi maps.
      const isSea = (b1 === 18 && s1 >= 100) || (mainBiome === 18 && elevM < -20);
      if (isSea || qiRes === null) {
        continue;
      }

      const d1 = readU16(den1, i) / 1000;
      const d2 = readU16(den2, i) / 1000;
      const d3 = readU16(den3, i) / 1000;
      const density = Math.max(d1, d2 * 0.85 + d1 * 0.15, d3 * 0.6 + d1 * 0.4);
      qiDensity[i] = density;

      const danVal = Math.max(readU16(dan1, i), readU16(dan2, i), readU16(dan3, i));
      const danNorm = Math.max(0, Math.min(255, Math.round((danVal / 100) * 255)));
      qiDanger[i] = danNorm;

      let bestEl: ElementKey = "moc";
      let bestW = -1;
      let sumR = 0;
      let sumG = 0;
      let sumB = 0;
      let sumW = 0;
      let valley = 0;
      let ridge = 0;
      let tempo = 0;

      for (let k = 0; k < sEl.length; k += 1) {
        const wv = readU16(sLayers[k], i) / 100;
        if (wv <= 0.1) continue;
        const ek = sEl[k]!;
        const rgb = ELEMENT_BASE_RGB[ek];
        const tp = ELEMENT_TOPO[ek];
        sumR += rgb[0] * wv;
        sumG += rgb[1] * wv;
        sumB += rgb[2] * wv;
        valley += tp.valley * wv;
        ridge += tp.ridge * wv;
        tempo += tp.tempo * wv;
        sumW += wv;
        if (wv > bestW) {
          bestW = wv;
          bestEl = ek;
        }
      }
      // Rare variants get strong weight boost matching v1 so lightning/frost/light/shadow pop visibly.
      for (let k = 0; k < vEl.length; k += 1) {
        const rawV = readU16(vLayers[k], i) / 100;
        if (rawV < 6) continue;
        const wv = rawV * 2.4;
        const ek = vEl[k]!;
        const rgb = ELEMENT_BASE_RGB[ek];
        const tp = ELEMENT_TOPO[ek];
        sumR += rgb[0] * wv;
        sumG += rgb[1] * wv;
        sumB += rgb[2] * wv;
        valley += tp.valley * wv;
        ridge += tp.ridge * wv;
        tempo += tp.tempo * wv;
        sumW += wv;
        if (wv > bestW) {
          bestW = wv;
          bestEl = ek;
        }
      }

      if (sumW > 0.001) {
        qiColorRgba[eo] = Math.max(0, Math.min(255, Math.round((sumR / sumW) * 255)));
        qiColorRgba[eo + 1] = Math.max(0, Math.min(255, Math.round((sumG / sumW) * 255)));
        qiColorRgba[eo + 2] = Math.max(0, Math.min(255, Math.round((sumB / sumW) * 255)));
        const denAlpha = Math.max(0, Math.min(1, (density - 0.55) / 1.45));
        qiColorRgba[eo + 3] = Math.round(denAlpha * 255);
        qiFlowRgba[eo] = Math.round((valley / sumW) * 255);
        qiFlowRgba[eo + 1] = Math.round((ridge / sumW) * 255);
        qiFlowRgba[eo + 2] = Math.round((tempo / sumW) * 255);
        qiFlowRgba[eo + 3] = danNorm;
        qiElementIdx[i] = Math.max(0, ELEMENT_ORDER.indexOf(bestEl));
      } else {
        qiFlowRgba[eo + 3] = danNorm;
      }
    }

    // Downsample river.bin (4320x2880 R8) -> 1080x720 R8 sequentially so raw buffer is freed right away.
    const riverR8 = new Uint8Array(FINE_RIVER_W * FINE_RIVER_H);
    {
      const riverRaw = await fetchOptionalGzip(TERRAIN_RIVER_URL);
      if (riverRaw !== null && riverRaw.length >= 4320 * 2880) {
        const srcW = 4320;
        for (let dy = 0; dy < FINE_RIVER_H; dy += 1) {
          const sy0 = dy * 4;
          for (let dx = 0; dx < FINE_RIVER_W; dx += 1) {
            const sx0 = dx * 4;
            let mx = 0;
            for (let oy = 0; oy < 4; oy += 1) {
              const ro = (sy0 + oy) * srcW + sx0;
              for (let ox = 0; ox < 4; ox += 1) {
                const v = riverRaw[ro + ox] ?? 0;
                if (v > mx) mx = v;
              }
            }
            riverR8[dy * FINE_RIVER_W + dx] = mx;
          }
        }
      }
    }

    // Downsample relief.bin (4320x2880 RG8) -> 1080x720 RGBA8, freeing the 24 MiB buffer before coast.bin loads.
    const reliefRgba = new Uint8Array(FINE_RIVER_W * FINE_RIVER_H * 4);
    {
      const reliefRaw = await fetchOptionalGzip(TERRAIN_RELIEF_URL);
      const hasRelief = reliefRaw !== null && reliefRaw.length >= 4320 * 2880 * 2;
      for (let dy = 0; dy < FINE_RIVER_H; dy += 1) {
        for (let dx = 0; dx < FINE_RIVER_W; dx += 1) {
          const dst = (dy * FINE_RIVER_W + dx) * 4;
          if (hasRelief) {
            const sx = dx * 4 + 1;
            const sy = dy * 4 + 1;
            const src = (sy * 4320 + sx) * 2;
            reliefRgba[dst] = reliefRaw[src] ?? 128;
            reliefRgba[dst + 1] = reliefRaw[src + 1] ?? 0;
          } else {
            reliefRgba[dst] = 128;
            reliefRgba[dst + 1] = 0;
          }
          reliefRgba[dst + 2] = 128;
          reliefRgba[dst + 3] = 255;
        }
      }
    }

    // Load coast.bin last, fold into reliefRgba.B, and pack signed half-float SDF.
    const coastRaw = await fetchOptionalGzip(TERRAIN_COAST_URL);
    if (coastRaw !== null && coastRaw.byteLength >= 2160 * 1440 * 4) {
      const coastView = new DataView(coastRaw.buffer, coastRaw.byteOffset, coastRaw.byteLength);
      for (let dy = 0; dy < FINE_RIVER_H; dy += 1) {
        for (let dx = 0; dx < FINE_RIVER_W; dx += 1) {
          const dst = (dy * FINE_RIVER_W + dx) * 4;
          const ci = (dy * 2 * 2160 + dx * 2) * 4;
          const signedTiles = coastView.getFloat32(ci, true);
          reliefRgba[dst + 2] = Math.max(0, Math.min(255, Math.round(127.5 + signedTiles * 8)));
        }
      }
    }

    return {
      width: w, height: h, fineW: FINE_RIVER_W, fineH: FINE_RIVER_H,
      qiColorRgba, qiFlowRgba, elevRoadTempRgba, riverR8, reliefRgba,
      qiDensity, qiElementIdx, qiDanger, roadTier, elevMeters,
      coastFineF16: packSignedCoastHalf(coastRaw, 2160, 1440),
      coastFineW: 2160, coastFineH: 1440,
      elevSignedF16: packSignedElevHalf(elevMeters),
      metaSlices: metaRes?.slices ?? 19,
    };
  })().catch(() => {
    cachedExtraPromise = null;
    return null;
  });
  return cachedExtraPromise;
}

/** Selects up to `maxAnchors` spatially distributed Rich Spirit Land anchors for qi weave ribbons. */
export function selectQiStreamAnchors(
  data: TerrainExtraData,
  maxAnchors = 120,
  minDensity = 1.05,
): QiStreamAnchor[] {
  const candidates: Array<{ x: number; y: number; den: number; el: number }> = [];
  const step = 4;
  for (let y = 12; y < data.height - 12; y += step) {
    for (let x = 12; x < data.width - 12; x += step) {
      const i = y * data.width + x;
      const den = data.qiDensity[i] ?? 0;
      if (den < minDensity) continue;
      candidates.push({ x, y, den, el: data.qiElementIdx[i] ?? 1 });
    }
  }
  candidates.sort((a, b) => b.den - a.den);

  const chosen: QiStreamAnchor[] = [];
  const minDistSq = 11 * 11;
  for (const c of candidates) {
    if (chosen.length >= maxAnchors) break;
    let close = false;
    for (let j = 0; j < chosen.length; j += 1) {
      const p = chosen[j]!;
      const dx = p.tileX - c.x;
      const dy = p.tileY - c.y;
      if (dx * dx + dy * dy < minDistSq) {
        close = true;
        break;
      }
    }
    if (close) continue;
    // Approximate uphill direction from elevation gradient so qi ribbons drift up peaks.
    const idxL = c.y * data.width + Math.max(0, c.x - 3);
    const idxR = c.y * data.width + Math.min(data.width - 1, c.x + 3);
    const idxU = Math.max(0, c.y - 3) * data.width + c.x;
    const idxD = Math.min(data.height - 1, c.y + 3) * data.width + c.x;
    let gx = (data.elevMeters[idxR] ?? 0) - (data.elevMeters[idxL] ?? 0);
    let gy = (data.elevMeters[idxD] ?? 0) - (data.elevMeters[idxU] ?? 0);
    const gl = Math.hypot(gx, gy);
    if (gl > 1) {
      gx /= gl;
      gy /= gl;
    } else {
      const ang = ((c.x * 0.13 + c.y * 0.29) % 6.28318);
      gx = Math.cos(ang);
      gy = Math.sin(ang);
    }
    chosen.push({
      tileX: c.x,
      tileY: c.y,
      density: c.den,
      elementIdx: c.el,
      harmonicIdx: (c.el + 1) % ELEMENT_ORDER.length,
      dirX: gx,
      dirY: gy,
    });
  }
  return chosen;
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
      const ek = ELEMENT_ORDER[i]!;
      const spec = ELEMENT_LUT_STOPS[ek];
      writeRow(i * 2, spec.primary);
      writeRow(i * 2 + 1, spec.harmonic);
    }
    ctx.putImageData(imgData, 0, 0);
  }
  cachedLutCanvas = canvas;
  return canvas;
}
