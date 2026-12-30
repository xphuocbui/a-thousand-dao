/**
 * Pure port of Godot 4.7 `FastNoiseLite.get_seamless_image(256, 256)` as used by v1
 * `terrain_view.gd:_decorrelated_noise_texture` (OpenSimplex2S, 5-octave FBm, frequency 0.024,
 * seeds 11/37/73 in R/G/B, 10% blend skirt, normalized).
 *
 * The terrain qi shader's pattern size and drift speed are tuned to THIS texture (about 6.1 cells
 * per repeat), so a stand-in noise changes how fast the qi reads as flowing.
 * Zero `three`, DOM, and React dependencies.
 */

import { TERRAIN_NOISE_BIN_URL, decodeTerrainNoiseBin } from "./map_terrain_bin.js";

export const NOISE_TEX_SIZE = 256;
export const NOISE_SEEDS = [11, 37, 73] as const;

const FREQUENCY = 0.024;
const OCTAVES = 5;
const BLEND_SKIRT = 0.1;
const PRIME_X = 501125321;
const PRIME_Y = 1136930381;
const HASH_MUL = 0x27d4eb2d;
const SQRT3 = 1.7320508075688772;
const F2 = 0.5 * (SQRT3 - 1);
const G2 = (3 - SQRT3) / 6;
const A1_T = 2 * (1 - 2 * G2) * (1 / G2 - 2);
const A1_C = -2 * (1 - 2 * G2) * (1 - 2 * G2);

/** 128 unit gradients: 24 directions repeated 5 times, then 8 diagonal-ish directions. */
const GRADIENTS: Float64Array = (() => {
  const out = new Float64Array(256);
  for (let i = 0; i < 128; i += 1) {
    const deg = i < 120 ? 7.5 + 15 * (i % 24) : 22.5 + 45 * (i - 120);
    out[i * 2] = Math.sin((deg * Math.PI) / 180);
    out[i * 2 + 1] = Math.cos((deg * Math.PI) / 180);
  }
  return out;
})();

/** `falloff^4 * gradient` contribution of one lattice point, or 0 outside its radius. */
function corner(seed: number, xp: number, yp: number, dx: number, dy: number, a: number): number {
  if (a <= 0) return 0;
  let h = Math.imul(seed ^ xp ^ yp, HASH_MUL);
  h ^= h >> 15;
  h &= 254;
  const a2 = a * a;
  return a2 * a2 * (dx * (GRADIENTS[h] ?? 0) + dy * (GRADIENTS[h | 1] ?? 0));
}

function falloff(dx: number, dy: number): number {
  return 2 / 3 - dx * dx - dy * dy;
}

/** Single-octave OpenSimplex2S on already skewed coordinates. */
function openSimplex2S(seed: number, x: number, y: number): number {
  const fi = Math.floor(x);
  const fj = Math.floor(y);
  const xi = x - fi;
  const yi = y - fj;
  const i = Math.imul(fi, PRIME_X);
  const j = Math.imul(fj, PRIME_Y);
  const i1 = (i + PRIME_X) | 0;
  const j1 = (j + PRIME_Y) | 0;
  const t = (xi + yi) * G2;
  const x0 = xi - t;
  const y0 = yi - t;
  const a0 = falloff(x0, y0);
  let v = corner(seed, i, j, x0, y0, a0);
  v += corner(seed, i1, j1, x0 - (1 - 2 * G2), y0 - (1 - 2 * G2), A1_T * t + (A1_C + a0));

  const d = xi - yi;
  const add = (ip: number, jp: number, dx: number, dy: number): void => {
    v += corner(seed, ip, jp, dx, dy, falloff(dx, dy));
  };
  if (t > G2) {
    if (xi + d > 1) add((i + (PRIME_X << 1)) | 0, j1, x0 + (3 * G2 - 2), y0 + (3 * G2 - 1));
    else add(i, j1, x0 + G2, y0 + (G2 - 1));
    if (yi - d > 1) add(i1, (j + (PRIME_Y << 1)) | 0, x0 + (3 * G2 - 1), y0 + (3 * G2 - 2));
    else add(i1, j, x0 + (G2 - 1), y0 + G2);
  } else {
    if (xi + d < 0) add((i - PRIME_X) | 0, j, x0 + (1 - G2), y0 - G2);
    else add(i1, j, x0 + (G2 - 1), y0 + G2);
    if (yi < d) add(i, (j - PRIME_Y) | 0, x0 - G2, y0 - (G2 - 1));
    else add(i, j1, x0 + G2, y0 + (G2 - 1));
  }
  return v * 18.24196194486065;
}

/** `FastNoiseLite.get_noise_2d` for v1's settings. */
export function fbmNoise2d(seed: number, px: number, py: number): number {
  let x = px * FREQUENCY;
  let y = py * FREQUENCY;
  const skew = (x + y) * F2;
  x += skew;
  y += skew;
  let amp = 16 / 31; // 1 / (1 + 0.5 + 0.25 + 0.125 + 0.0625)
  let sum = 0;
  for (let o = 0; o < OCTAVES; o += 1) {
    sum += openSimplex2S(seed + o, x, y) * amp;
    x *= 2;
    y *= 2;
    amp *= 0.5;
  }
  return sum;
}

function smooth01(lo: number, hi: number, v: number): number {
  const k = Math.max(0, Math.min(1, (v - lo) / (hi - lo)));
  return k * k * (3 - 2 * k);
}

/** One seamless, normalized `size x size` 8-bit channel (quadrant swap + skirt blend). */
export function bakeSeamlessChannel(seed: number, size: number = NOISE_TEX_SIZE): Uint8Array {
  const skirt = Math.max(1, Math.floor(size * BLEND_SKIRT));
  const srcSize = size + skirt;
  const raw = new Float32Array(srcSize * srcSize);
  let lo = Infinity;
  let hi = -Infinity;
  for (let y = 0; y < srcSize; y += 1) {
    for (let x = 0; x < srcSize; x += 1) {
      const n = fbmNoise2d(seed, x, y);
      raw[y * srcSize + x] = n;
      if (n < lo) lo = n;
      if (n > hi) hi = n;
    }
  }
  const src = new Uint8Array(raw.length);
  const range = Math.max(1e-9, hi - lo);
  for (let i = 0; i < raw.length; i += 1) {
    src[i] = Math.max(0, Math.min(255, Math.trunc((((raw[i] ?? 0) - lo) / range) * 255)));
  }

  const half = size >> 1;
  const wrap = (v: number): number => (v + half) % size;
  const texel = (sx: number, sy: number): number => src[sy * srcSize + sx] ?? 0;
  const blend = (bg: number, fg: number, alpha: number): number =>
    ((alpha + 1) * fg + (256 - (alpha + 1)) * bg) >> 8;
  const alphaAt = (k: number): number => Math.trunc(255 * (1 - smooth01(0.1, 0.9, k / skirt)));

  const out = new Uint8Array(size * size);
  for (let y = 0; y < size; y += 1) {
    const inY = y >= half && y < half + skirt;
    for (let x = 0; x < size; x += 1) {
      const inX = x >= half && x < half + skirt;
      const sx = wrap(x);
      const sy = wrap(y);
      let v = texel(sx, sy);
      // The skirt continues the source past `size`, so fading it out hides each quadrant seam.
      if (inX) v = blend(v, texel(x + half, sy), alphaAt(x - half));
      if (inY) {
        const row = inX
          ? blend(texel(sx, y + half), texel(x + half, y + half), alphaAt(x - half))
          : texel(sx, y + half);
        v = blend(v, row, alphaAt(y - half));
      }
      out[y * size + x] = v;
    }
  }
  return out;
}

let cachedNoise: Uint8Array | null = null;
let cachedNoisePromise: Promise<Uint8Array> | null = null;

/** Resets cached terrain noise state (used only by unit tests verifying `.bin` vs lazy fallback). */
export function resetTerrainNoiseCacheForTest(): void {
  cachedNoise = null;
  cachedNoisePromise = null;
}

function decodeBase64RgbToRgba(rgbBase64: string): Uint8Array | null {
  const expectedRgb = NOISE_TEX_SIZE * NOISE_TEX_SIZE * 3;
  const rgba = new Uint8Array(NOISE_TEX_SIZE * NOISE_TEX_SIZE * 4);
  if (typeof Buffer !== "undefined") {
    const rgb = Buffer.from(rgbBase64, "base64");
    if (rgb.length === expectedRgb) {
      for (let i = 0, j = 0; i < expectedRgb; i += 3, j += 4) {
        rgba[j] = rgb[i] ?? 0;
        rgba[j + 1] = rgb[i + 1] ?? 0;
        rgba[j + 2] = rgb[i + 2] ?? 0;
        rgba[j + 3] = 255;
      }
      return rgba;
    }
  } else if (typeof atob === "function") {
    const bin = atob(rgbBase64);
    if (bin.length === expectedRgb) {
      for (let i = 0, j = 0; i < expectedRgb; i += 3, j += 4) {
        rgba[j] = bin.charCodeAt(i);
        rgba[j + 1] = bin.charCodeAt(i + 1);
        rgba[j + 2] = bin.charCodeAt(i + 2);
        rgba[j + 3] = 255;
      }
      return rgba;
    }
  }
  return null;
}

/** Reads `public/map/terrain_noise_256.bin` synchronously under Node (zero static Node imports). */
function tryReadPrebakedNoiseBinSync(): Uint8Array | null {
  const proc = (globalThis as { process?: { getBuiltinModule?: (id: string) => unknown } }).process;
  if (typeof proc?.getBuiltinModule !== "function") return null;
  try {
    const fsMod = proc.getBuiltinModule("node:fs") as {
      existsSync?: (p: string) => boolean;
      readFileSync?: (p: string) => Uint8Array;
    } | null;
    const pathMod = proc.getBuiltinModule("node:path") as {
      dirname?: (p: string) => string;
      resolve?: (...parts: string[]) => string;
    } | null;
    const urlMod = proc.getBuiltinModule("node:url") as {
      fileURLToPath?: (u: string) => string;
    } | null;
    if (!fsMod?.existsSync || !fsMod.readFileSync || !pathMod?.dirname || !pathMod.resolve || !urlMod?.fileURLToPath) {
      return null;
    }
    const here = pathMod.dirname(urlMod.fileURLToPath(import.meta.url));
    const binPath = pathMod.resolve(here, "../../../public/map/terrain_noise_256.bin");
    if (!fsMod.existsSync(binPath)) return null;
    const raw = fsMod.readFileSync(binPath);
    return decodeTerrainNoiseBin(new Uint8Array(raw.buffer, raw.byteOffset, raw.byteLength), NOISE_TEX_SIZE);
  } catch {
    return null;
  }
}

/** Procedurally bakes all 3 seamless channels (`seeds 11, 37, 73`) as a fallback when pre-baked data is absent. */
export function bakeTerrainNoiseRgbaProcedural(): Uint8Array {
  const rgba = new Uint8Array(NOISE_TEX_SIZE * NOISE_TEX_SIZE * 4);
  rgba.fill(255);
  const n = NOISE_TEX_SIZE * NOISE_TEX_SIZE;
  NOISE_SEEDS.forEach((seed, c) => {
    const ch = bakeSeamlessChannel(seed);
    for (let i = 0; i < n; i += 1) rgba[i * 4 + c] = ch[i] ?? 0;
  });
  return rgba;
}

/** Returns a tiny neutral `2x2` RGBA8 stand-in while `/map/terrain_noise_256.bin` streams in (< 2 ms). */
export function createNeutralNoisePlaceholderRgba(): Uint8Array {
  return new Uint8Array([
    128, 128, 128, 255, 128, 128, 128, 255,
    128, 128, 128, 255, 128, 128, 128, 255,
  ]);
}

/** Returns the already-cached `256x256` RGBA8 terrain noise buffer if loaded, otherwise `null`. */
export function getCachedTerrainNoiseRgba(): Uint8Array | null {
  return cachedNoise;
}

/**
 * Decodes pre-baked `256x256` RGB8 terrain noise into an RGBA8 buffer (`alpha = 255`):
 * - Explicit `rgbBase64` argument decodes that base64 payload.
 * - Omitted argument loads pre-baked `/map/terrain_noise_256.bin` synchronously in Node or falls back to procedural bake.
 */
export function decodePrebakedNoiseRgba(rgbBase64?: string): Uint8Array {
  if (rgbBase64 !== undefined) {
    const fromB64 = decodeBase64RgbToRgba(rgbBase64);
    if (fromB64 !== null) return fromB64;
  } else {
    const fromBin = tryReadPrebakedNoiseBinSync();
    if (fromBin !== null) return fromBin;
  }
  return bakeTerrainNoiseRgbaProcedural();
}

/** Default fetch + body-read timeout (ms) for `/map/terrain_noise_256.bin` (`RC-W6BT150-03`). */
export const TERRAIN_NOISE_FETCH_TIMEOUT_MS = 15_000;

/**
 * Loads the pre-baked `256x256` RGBA8 terrain noise asynchronously without bundling the 262 KiB
 * base64 string into the initial web entry chunk (`T-150` / `RC-W6BT152-05`).
 * Priority: in-memory cache -> `/map/terrain_noise_256.bin` -> lazy `map_noise_baked` chunk -> procedural bake.
 */
export function loadTerrainNoiseRgbaAsync(
  timeoutMs: number = TERRAIN_NOISE_FETCH_TIMEOUT_MS,
): Promise<Uint8Array> {
  if (cachedNoise !== null) return Promise.resolve(cachedNoise);
  if (cachedNoisePromise !== null) return cachedNoisePromise;
  cachedNoisePromise = (async (): Promise<Uint8Array> => {
    const syncBin = tryReadPrebakedNoiseBinSync();
    if (syncBin !== null) {
      cachedNoise = syncBin;
      return syncBin;
    }
    if (typeof fetch === "function") {
      const ctrl = typeof AbortController !== "undefined" ? new AbortController() : null;
      const timer =
        ctrl !== null && Number.isFinite(timeoutMs) && timeoutMs > 0
          ? setTimeout(() => ctrl.abort(), timeoutMs)
          : null;
      try {
        const res = await fetch(
          TERRAIN_NOISE_BIN_URL,
          ctrl === null ? undefined : { signal: ctrl.signal },
        );
        if (res.ok) {
          const decoded = decodeTerrainNoiseBin(new Uint8Array(await res.arrayBuffer()), NOISE_TEX_SIZE);
          if (decoded !== null) {
            cachedNoise = decoded;
            return decoded;
          }
        }
      } catch {
        // Fall through to lazy base64 chunk / procedural bake.
      } finally {
        if (timer !== null) clearTimeout(timer);
      }
    }
    try {
      const mod = await import("./map_noise_baked.js");
      const fromChunk = decodeBase64RgbToRgba(mod.PREBAKED_TERRAIN_NOISE_RGB_BASE64);
      if (fromChunk !== null) {
        cachedNoise = fromChunk;
        return fromChunk;
      }
    } catch {
      // Fall through to procedural bake.
    }
    const procedural = bakeTerrainNoiseRgbaProcedural();
    cachedNoise = procedural;
    return procedural;
  })();
  return cachedNoisePromise;
}

/** Returns (once per session) the pre-baked 256x256 RGBA8 repeating noise the terrain shader samples. */
export function buildTerrainNoiseRgba(): Uint8Array {
  if (cachedNoise !== null) return cachedNoise;
  cachedNoise = decodePrebakedNoiseRgba();
  return cachedNoise;
}
