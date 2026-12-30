#!/usr/bin/env node
/* global process, console */
/**
 * Deterministic build script that pre-bakes target-resolution terrain binary assets (`T-150`):
 * 1. `v2/apps/web/public/map/terrain_target_v1.bin` (`TTDTRN01`, gzip level 9):
 *    - `riverR8` (`2160x1440` R8: exact 2x2 box average from `assets/map/terrain/river.bin`)
 *    - `reliefRgba` (`1080x720` RGBA8: exact 4x4 box average from `assets/map/terrain/relief.bin`
 *      with folded `coast.bin` in B and `255` in A)
 *    - `coastFineF16` (`2160x1440` R16F half-float: exact `packSignedCoastHalf(coast.bin)`)
 * 2. `v2/apps/web/public/map/terrain_noise_256.bin` (`TTDNS001`, raw binary):
 *    - `256x256` RGB8 seamless OpenSimplex2S noise (`seeds 11, 37, 73`, bit-exact with `map_noise.ts`)
 *
 * Usage:
 *   node --experimental-strip-types v2/apps/web/scripts/prebake_terrain_bin.mjs
 */

import { Buffer } from "node:buffer";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath, pathToFileURL } from "node:url";
import zlib from "node:zlib";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const { packSignedCoastHalf } = await import("../src/render/map/map_half_float.js");
const { NOISE_SEEDS, NOISE_TEX_SIZE, bakeSeamlessChannel } = await import("../src/render/map/map_noise.js");
const {
  decodeTerrainNoiseBin,
  decodeTerrainTargetBin,
  encodeTerrainNoiseBin,
  encodeTerrainTargetBin,
} = await import("../src/render/map/map_terrain_bin.js");

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const WEB_ROOT = path.resolve(__dirname, "..");
const REPO_ROOT = path.resolve(WEB_ROOT, "../../..");
const SRC_TERRAIN_DIR = path.join(REPO_ROOT, "assets", "map", "terrain");
const OUT_MAP_DIR = path.join(WEB_ROOT, "public", "map");

const FINE_RIVER_W = 2160;
const FINE_RIVER_H = 1440;
const FINE_RELIEF_W = 1080;
const FINE_RELIEF_H = 720;
const COAST_W = 2160;
const COAST_H = 1440;
const MIN_RIVER_BYTES = 4320 * 2880;
const MIN_RELIEF_BYTES = 4320 * 2880 * 2;
const MIN_COAST_BYTES = COAST_W * COAST_H * 4;

function parseArgs(argv) {
  let srcDir = SRC_TERRAIN_DIR;
  let outDir = OUT_MAP_DIR;
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--src-dir") {
      const next = argv[i + 1];
      if (!next) throw new Error("Missing value for --src-dir");
      srcDir = path.resolve(next);
      i += 1;
    } else if (arg === "--out-dir") {
      const next = argv[i + 1];
      if (!next) throw new Error("Missing value for --out-dir");
      outDir = path.resolve(next);
      i += 1;
    } else {
      throw new Error(`Unknown CLI argument: ${arg}`);
    }
  }
  return { srcDir, outDir };
}

function readRequiredGzip(filePath, minBytes, label) {
  if (!fs.existsSync(filePath)) {
    throw new Error(`Missing required terrain source ${label}: ${filePath}`);
  }
  const gz = fs.readFileSync(filePath);
  const raw = new Uint8Array(zlib.gunzipSync(gz));
  if (raw.byteLength < minBytes) {
    throw new Error(
      `Undersized terrain source ${label}: expected >= ${minBytes} bytes, got ${raw.byteLength} (${filePath})`,
    );
  }
  return raw;
}

function buildRiverR8(riverRaw) {
  const riverR8 = new Uint8Array(FINE_RIVER_W * FINE_RIVER_H);
  if (riverRaw !== null && riverRaw.length >= 4320 * 2880) {
    const srcW = 4320;
    for (let dy = 0; dy < FINE_RIVER_H; dy += 1) {
      const sy0 = dy * 2;
      for (let dx = 0; dx < FINE_RIVER_W; dx += 1) {
        const sx0 = dx * 2;
        const r0 = sy0 * srcW + sx0;
        const r1 = (sy0 + 1) * srcW + sx0;
        riverR8[dy * FINE_RIVER_W + dx] = Math.round(
          ((riverRaw[r0] ?? 0) + (riverRaw[r0 + 1] ?? 0) + (riverRaw[r1] ?? 0) + (riverRaw[r1 + 1] ?? 0)) * 0.25,
        );
      }
    }
  }
  return riverR8;
}

function buildReliefRgba(reliefRaw, coastRaw) {
  const reliefRgba = new Uint8Array(FINE_RELIEF_W * FINE_RELIEF_H * 4);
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
  if (coastRaw !== null && coastRaw.byteLength >= COAST_W * COAST_H * 4) {
    const coastView = new DataView(coastRaw.buffer, coastRaw.byteOffset, coastRaw.byteLength);
    for (let dy = 0; dy < FINE_RELIEF_H; dy += 1) {
      for (let dx = 0; dx < FINE_RELIEF_W; dx += 1) {
        const dst = (dy * FINE_RELIEF_W + dx) * 4;
        const ci = (dy * 2 * COAST_W + dx * 2) * 4;
        const signedTiles = coastView.getFloat32(ci, true);
        reliefRgba[dst + 2] = Math.max(0, Math.min(255, Math.round(127.5 + signedTiles * 8)));
      }
    }
  }
  return reliefRgba;
}

function deterministicGzip(bytes) {
  const gz = Buffer.from(zlib.gzipSync(bytes, { level: 9 }));
  // Zero out gzip mtime (bytes 4..7) and OS byte (byte 9 = 0x03) for cross-platform bit determinism.
  gz[4] = 0;
  gz[5] = 0;
  gz[6] = 0;
  gz[7] = 0;
  gz[9] = 3;
  return gz;
}

function main() {
  const { srcDir, outDir } = parseArgs(process.argv.slice(2));

  const metaPath = path.join(srcDir, "meta.json");
  const metaSlices = fs.existsSync(metaPath)
    ? (JSON.parse(fs.readFileSync(metaPath, "utf8")).slices ?? 19)
    : 19;

  const riverPath = path.join(srcDir, "river.bin");
  const reliefPath = path.join(srcDir, "relief.bin");
  const coastPath = path.join(srcDir, "coast.bin");

  const t0 = performance.now();
  const riverRaw = readRequiredGzip(riverPath, MIN_RIVER_BYTES, "river.bin");
  const reliefRaw = readRequiredGzip(reliefPath, MIN_RELIEF_BYTES, "relief.bin");
  const coastRaw = readRequiredGzip(coastPath, MIN_COAST_BYTES, "coast.bin");

  const srcBytesTotal =
    fs.statSync(riverPath).size + fs.statSync(reliefPath).size + fs.statSync(coastPath).size;

  const riverR8 = buildRiverR8(riverRaw);
  const reliefRgba = buildReliefRgba(reliefRaw, coastRaw);
  const coastFineF16 = packSignedCoastHalf(coastRaw, COAST_W, COAST_H);
  if (coastFineF16 === null) {
    throw new Error("Failed to pack coastFineF16 from coast.bin");
  }

  fs.mkdirSync(outDir, { recursive: true });

  const targetRaw = encodeTerrainTargetBin({
    riverW: FINE_RIVER_W,
    riverH: FINE_RIVER_H,
    reliefW: FINE_RELIEF_W,
    reliefH: FINE_RELIEF_H,
    coastW: COAST_W,
    coastH: COAST_H,
    metaSlices,
    riverR8,
    reliefRgba,
    coastFineF16,
  });
  const targetGz = deterministicGzip(targetRaw);
  const targetOut = path.join(outDir, "terrain_target_v1.bin");
  fs.writeFileSync(targetOut, targetGz);

  // Round-trip verify terrain_target_v1.bin.
  const decodedTarget = decodeTerrainTargetBin(new Uint8Array(zlib.gunzipSync(fs.readFileSync(targetOut))), {
    riverW: FINE_RIVER_W,
    riverH: FINE_RIVER_H,
    reliefW: FINE_RELIEF_W,
    reliefH: FINE_RELIEF_H,
    coastW: COAST_W,
    coastH: COAST_H,
  });
  if (decodedTarget === null || decodedTarget.coastFineF16 === null) {
    throw new Error("Round-trip verification failed for terrain_target_v1.bin");
  }

  // Bake 256x256 RGB8 seamless noise payload (`terrain_noise_256.bin`).
  const n = NOISE_TEX_SIZE * NOISE_TEX_SIZE;
  const noiseRgb = new Uint8Array(n * 3);
  const channels = NOISE_SEEDS.map((seed) => bakeSeamlessChannel(seed));
  for (let i = 0; i < n; i += 1) {
    noiseRgb[i * 3] = channels[0][i] ?? 0;
    noiseRgb[i * 3 + 1] = channels[1][i] ?? 0;
    noiseRgb[i * 3 + 2] = channels[2][i] ?? 0;
  }
  const noiseBin = encodeTerrainNoiseBin(noiseRgb, NOISE_TEX_SIZE);
  const noiseOut = path.join(outDir, "terrain_noise_256.bin");
  fs.writeFileSync(noiseOut, noiseBin);

  const decodedNoise = decodeTerrainNoiseBin(new Uint8Array(fs.readFileSync(noiseOut)), NOISE_TEX_SIZE);
  if (decodedNoise === null) {
    throw new Error("Round-trip verification failed for terrain_noise_256.bin");
  }

  const elapsedMs = performance.now() - t0;
  console.log(
    `[prebake_terrain_bin] terrain_target_v1.bin: src_gz=${(srcBytesTotal / (1024 * 1024)).toFixed(3)} MiB -> ` +
      `prebaked_gz=${(targetGz.byteLength / (1024 * 1024)).toFixed(3)} MiB ` +
      `(unpacked ${(targetRaw.byteLength / (1024 * 1024)).toFixed(3)} MiB, slices=${metaSlices})`,
  );
  console.log(
    `[prebake_terrain_bin] terrain_noise_256.bin: ${noiseBin.byteLength.toLocaleString()} B (${(noiseBin.byteLength / 1024).toFixed(1)} KiB)`,
  );
  console.log(`[prebake_terrain_bin] PASS in ${elapsedMs.toFixed(1)} ms`);
}

main();
