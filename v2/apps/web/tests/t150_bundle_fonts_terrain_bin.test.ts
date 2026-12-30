/**
 * Wave 6B Perf Lane (`T-150`) Unit Regression Suite:
 * 1. Split web entry chunk (`< 600 KiB` raw / `< 200 KiB` gzip), vendor/domain chunks, lazy fight/daodo/noise
 * 2. Lossless `.woff2` fonts under `public/fonts/`, manifest SHA-256 parity, and `rosewood.css` `@font-face` rules
 * 3. Pre-baked target-resolution terrain `.bin` (`TTDTRN01` + `TTDNS001`), CRC32 validation, and seamless fallback
 * 4. Hygiene gates: pure LF (0 CR), `<= 600` LOC, 0 `as any` / `as unknown as` / TS suppressions
 */

import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import moduleApi from "node:module";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import zlib from "node:zlib";
import * as THREE from "three";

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

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const SRC_DIR = path.join(WEB_ROOT, "src");
const DIST_DIR = path.join(WEB_ROOT, "dist");
const PUBLIC_FONTS_DIR = path.join(WEB_ROOT, "public", "fonts");
const PUBLIC_MAP_DIR = path.join(WEB_ROOT, "public", "map");

const {
  FLAG_HAS_COAST_FINE,
  FLAG_HAS_RELIEF,
  FLAG_HAS_RIVER,
  TERRAIN_NOISE_BIN_URL,
  TERRAIN_TARGET_BIN_URL,
  TERRAIN_TARGET_HEADER_BYTES,
  computeCrc32,
  decodeTerrainNoiseBin,
  decodeTerrainTargetBin,
  encodeTerrainNoiseBin,
  encodeTerrainTargetBin,
} = await import("../src/render/map/map_terrain_bin.js");
const {
  NOISE_SEEDS,
  NOISE_TEX_SIZE,
  TERRAIN_NOISE_FETCH_TIMEOUT_MS,
  bakeSeamlessChannel,
  decodePrebakedNoiseRgba,
  getCachedTerrainNoiseRgba,
  loadTerrainNoiseRgbaAsync,
  resetTerrainNoiseCacheForTest,
} = await import("../src/render/map/map_noise.js");
const { PREBAKED_TERRAIN_NOISE_RGB_BASE64 } = await import("../src/render/map/map_noise_baked.js");
const { loadTerrainExtraData, resetTerrainExtraCacheForTest } = await import(
  "../src/render/map/map_binary_data.js"
);
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { MapScene } = await import("../src/render/map/map_scene.js");

const REPO_ROOT = path.resolve(WEB_ROOT, "../../..");
const PUBLIC_DIR = path.join(WEB_ROOT, "public");
const PREBAKE_SCRIPT = path.join(WEB_ROOT, "scripts", "prebake_terrain_bin.mjs");

function sha256File(filePath: string): string {
  return crypto.createHash("sha256").update(fs.readFileSync(filePath)).digest("hex");
}

describe("T-150 Part 1: Split Web Entry Chunk & Lazy Fight/DaoDo/Noise", () => {
  it("keeps the built entry chunk < 600 KiB raw / < 200 KiB gzip and excludes lazy fight/daodo/noise from index.html", () => {
    const indexHtmlPath = path.join(DIST_DIR, "index.html");
    assert.equal(fs.existsSync(indexHtmlPath), true, "dist/index.html must exist (run pnpm --filter web build)");
    const html = fs.readFileSync(indexHtmlPath, "utf8");

    const scriptMatch = /<script\s+type="module"[^>]*src="\/assets\/([^"]+\.js)"/.exec(html);
    assert.ok(scriptMatch !== null, "expected entry <script type=module> in dist/index.html");
    const entryFile = scriptMatch[1]!;
    const entryBytes = fs.readFileSync(path.join(DIST_DIR, "assets", entryFile));
    const entryGzip = zlib.gzipSync(entryBytes, { level: 9 }).byteLength;

    assert.ok(
      entryBytes.byteLength < 600 * 1024,
      `Entry chunk ${entryFile} raw size ${(entryBytes.byteLength / 1024).toFixed(1)} KiB must be < 600 KiB`,
    );
    assert.ok(
      entryGzip < 200 * 1024,
      `Entry chunk ${entryFile} gzip size ${(entryGzip / 1024).toFixed(1)} KiB must be < 200 KiB`,
    );

    const distAssets = fs.readdirSync(path.join(DIST_DIR, "assets"));
    for (const prefix of [
      "vendor-three-",
      "vendor-react-",
      "render-map-",
      "render-fight-",
      "render-daodo-",
      "ui-overlays-",
      "ui-hud-",
      "audio-l10n-",
    ]) {
      assert.ok(
        distAssets.some((f) => f.startsWith(prefix) && f.endsWith(".js")),
        `Expected split chunk starting with ${prefix} in dist/assets/`,
      );
    }

    // Verify 0 static ESM import cycles across all emitted dist/assets/*.js chunks.
    const jsFiles = distAssets.filter((f) => f.endsWith(".js"));
    const graph = new Map<string, string[]>();
    for (const file of jsFiles) {
      const code = fs.readFileSync(path.join(DIST_DIR, "assets", file), "utf8");
      const deps: string[] = [];
      for (const m of code.matchAll(/from\s*["']\.\/([^"']+\.js)["']/g)) {
        if (m[1] !== undefined) deps.push(m[1]);
      }
      for (const m of code.matchAll(/import\s*["']\.\/([^"']+\.js)["']/g)) {
        if (m[1] !== undefined) deps.push(m[1]);
      }
      graph.set(file, deps);
    }
    const visited = new Set<string>();
    const active = new Set<string>();
    const cycles: string[] = [];
    const dfs = (node: string, trail: string[]): void => {
      if (active.has(node)) {
        const idx = trail.indexOf(node);
        cycles.push([...trail.slice(idx), node].join(" -> "));
        return;
      }
      if (visited.has(node)) return;
      visited.add(node);
      active.add(node);
      trail.push(node);
      for (const dep of graph.get(node) ?? []) dfs(dep, trail);
      trail.pop();
      active.delete(node);
    };
    for (const file of jsFiles) dfs(file, []);
    assert.deepEqual(cycles, [], `Expected 0 static ESM chunk cycles, found: ${cycles.join("; ")}`);

    // Heavy secondary chunks & fallback base64 noise must NOT be preloaded on cold boot.
    assert.equal(html.includes("render-fight-"), false, "render-fight must stay lazy (not preloaded in index.html)");
    assert.equal(html.includes("render-daodo-"), false, "render-daodo must stay lazy (not preloaded in index.html)");
    assert.equal(html.includes("map_noise_baked-"), false, "map_noise_baked must stay lazy (not preloaded in index.html)");

    // Static import of map_noise_baked removed from map_noise.ts (`RC-W6BT152-05`).
    const mapNoiseSrc = fs.readFileSync(path.join(SRC_DIR, "render/map/map_noise.ts"), "utf8");
    assert.equal(
      /^\s*import\s+.*map_noise_baked/m.test(mapNoiseSrc),
      false,
      "map_noise.ts must not statically import map_noise_baked.ts",
    );
  });
});

describe("T-150 Part 2: Lossless .woff2 Fonts & rosewood.css @font-face", () => {
  const EXPECTED_WOFF2 = [
    "literata_vf.woff2",
    "literata_italic_vf.woff2",
    "cormorant_garamond_vf.woff2",
    "noto_serif_cjk_subset.woff2",
    "noto_symbols2_subset.woff2",
  ] as const;

  it("ships all 5 valid wOF2 fonts with zero legacy .ttf/.otf duplicates, matching manifest SHA-256 & rosewood.css", () => {
    const entries = fs.readdirSync(PUBLIC_FONTS_DIR);
    for (const file of entries) {
      assert.equal(file.endsWith(".ttf"), false, `Legacy .ttf duplicate must be removed: ${file}`);
      assert.equal(file.endsWith(".otf"), false, `Legacy .otf duplicate must be removed: ${file}`);
    }

    let totalBytes = 0;
    for (const name of EXPECTED_WOFF2) {
      const full = path.join(PUBLIC_FONTS_DIR, name);
      assert.equal(fs.existsSync(full), true, `Missing ${name}`);
      const buf = fs.readFileSync(full);
      assert.equal(buf.subarray(0, 4).toString("ascii"), "wOF2", `${name} must have wOF2 magic header`);
      totalBytes += buf.byteLength;
    }
    // Original 5 raw TTF/OTF files totaled 6.140 MiB (6,437,812 B); WOFF2 cuts raw size by >45%.
    assert.ok(
      totalBytes < 3.5 * 1024 * 1024,
      `Expected total WOFF2 size < 3.5 MiB, got ${(totalBytes / (1024 * 1024)).toFixed(3)} MiB`,
    );

    const manifest = JSON.parse(fs.readFileSync(path.join(PUBLIC_FONTS_DIR, "manifest.json"), "utf8")) as {
      woff2_enabled: boolean;
      total_bytes: number;
      fonts: Array<{ file: string; url: string; format: string; size_bytes: number; sha256: string }>;
    };
    assert.equal(manifest.woff2_enabled, true);
    assert.equal(manifest.total_bytes, totalBytes);
    assert.equal(manifest.fonts.length, 5);
    for (const font of manifest.fonts) {
      assert.equal(font.format, "woff2");
      assert.ok(font.file.endsWith(".woff2"));
      assert.equal(font.url, `/fonts/${font.file}`);
      const fp = path.join(PUBLIC_FONTS_DIR, font.file);
      assert.equal(fs.statSync(fp).size, font.size_bytes);
      assert.equal(sha256File(fp), font.sha256);
    }

    const css = fs.readFileSync(path.join(SRC_DIR, "theme/rosewood.css"), "utf8");
    for (const name of EXPECTED_WOFF2) {
      assert.ok(
        css.includes(`url("/fonts/${name}") format("woff2")`),
        `rosewood.css must load /fonts/${name} as woff2`,
      );
    }
    assert.equal(css.includes(".ttf"), false, "rosewood.css must not reference .ttf");
    assert.equal(css.includes(".otf"), false, "rosewood.css must not reference .otf");
  });
});

describe("T-150 Part 3: Pre-Baked Target-Res Terrain .bin & Automatic Fallback", () => {
  it("validates shipped terrain_target_v1.bin and terrain_noise_256.bin round-trip and bit-exactness", () => {
    const targetPath = path.join(PUBLIC_MAP_DIR, "terrain_target_v1.bin");
    const noisePath = path.join(PUBLIC_MAP_DIR, "terrain_noise_256.bin");
    assert.equal(fs.existsSync(targetPath), true, "terrain_target_v1.bin must exist");
    assert.equal(fs.existsSync(noisePath), true, "terrain_noise_256.bin must exist");

    const gzBuf = fs.readFileSync(targetPath);
    assert.ok(
      gzBuf.byteLength < 3.5 * 1024 * 1024,
      `terrain_target_v1.bin (${(gzBuf.byteLength / (1024 * 1024)).toFixed(3)} MiB) must stay compact (< 3.5 MiB)`,
    );

    const rawTarget = new Uint8Array(zlib.gunzipSync(gzBuf));
    const decoded = decodeTerrainTargetBin(rawTarget, {
      riverW: 2160,
      riverH: 1440,
      reliefW: 1080,
      reliefH: 720,
      coastW: 2160,
      coastH: 1440,
    });
    assert.ok(decoded !== null, "terrain_target_v1.bin must decode with valid header and CRC32");
    assert.equal(decoded.riverR8.byteLength, 2160 * 1440);
    assert.equal(decoded.reliefRgba.byteLength, 1080 * 720 * 4);
    assert.ok(decoded.coastFineF16 !== null);
    assert.equal(decoded.coastFineF16.length, 2160 * 1440);

    // Verify shipped terrain_noise_256.bin is 100% bit-exact with both bakeSeamlessChannel and base64 fallback.
    const rawNoise = new Uint8Array(fs.readFileSync(noisePath));
    const decodedNoise = decodeTerrainNoiseBin(rawNoise, NOISE_TEX_SIZE);
    assert.ok(decodedNoise !== null, "terrain_noise_256.bin must decode cleanly");
    const fromB64 = decodePrebakedNoiseRgba(PREBAKED_TERRAIN_NOISE_RGB_BASE64);
    assert.deepEqual(decodedNoise, fromB64, "terrain_noise_256.bin must match base64 fallback byte-for-byte");

    const channels = NOISE_SEEDS.map((s) => bakeSeamlessChannel(s));
    for (let i = 0; i < NOISE_TEX_SIZE * NOISE_TEX_SIZE; i += 1) {
      assert.equal(decodedNoise[i * 4], channels[0]![i]);
      assert.equal(decodedNoise[i * 4 + 1], channels[1]![i]);
      assert.equal(decodedNoise[i * 4 + 2], channels[2]![i]);
      assert.equal(decodedNoise[i * 4 + 3], 255);
    }
  });

  it("rejects corrupted magic, version, dimensions, truncation, or 1-bit CRC32 flip", () => {
    const sample = encodeTerrainTargetBin({
      riverW: 4,
      riverH: 2,
      reliefW: 2,
      reliefH: 2,
      coastW: 4,
      coastH: 2,
      metaSlices: 19,
      riverR8: new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]),
      reliefRgba: new Uint8Array(2 * 2 * 4).fill(128),
      coastFineF16: new Uint16Array([0, 1, 2, 3, 4, 5, 6, 7]),
    });
    assert.notEqual(decodeTerrainTargetBin(sample), null);
    assert.equal(decodeTerrainTargetBin(sample.subarray(0, 12)), null, "truncated buffer rejected");

    const badMagic = sample.slice();
    badMagic[0] = 0x58;
    assert.equal(decodeTerrainTargetBin(badMagic), null, "bad magic rejected");

    const badVersion = sample.slice();
    badVersion[8] = 99;
    assert.equal(decodeTerrainTargetBin(badVersion), null, "bad version rejected");

    const badCrc = sample.slice();
    badCrc[badCrc.length - 1] = (badCrc[badCrc.length - 1]! ^ 0x01) & 0xff;
    assert.equal(decodeTerrainTargetBin(badCrc), null, "1-bit payload corruption rejected by CRC32");

    assert.equal(
      decodeTerrainTargetBin(sample, {
        riverW: 8,
        riverH: 2,
        reliefW: 2,
        reliefH: 2,
        coastW: 4,
        coastH: 2,
      }),
      null,
      "dimension mismatch rejected",
    );

    const sampleNoise = encodeTerrainNoiseBin(new Uint8Array(2 * 2 * 3).fill(77), 2);
    assert.notEqual(decodeTerrainNoiseBin(sampleNoise, 2), null);
    const corruptNoise = sampleNoise.slice();
    corruptNoise[corruptNoise.length - 1] = 78;
    assert.equal(decodeTerrainNoiseBin(corruptNoise, 2), null, "corrupt noise rejected by CRC32");
    assert.equal(computeCrc32(new Uint8Array([0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39])), 0xcbf43926);
  });

  it("loadTerrainExtraData uses pre-baked terrain_target_v1.bin without fetching legacy bins and falls back cleanly on 404/corruption", async () => {
    const origFetch = globalThis.fetch;
    const prebakedGz = fs.readFileSync(path.join(PUBLIC_MAP_DIR, "terrain_target_v1.bin"));
    try {
      // 1. Pre-baked fast path: fetches terrain_target_v1.bin, NEVER fetches river.bin / relief.bin / coast.bin!
      resetTerrainExtraCacheForTest();
      const fetchedUrlsA: string[] = [];
      globalThis.fetch = ((input: string | URL | Request) => {
        const url = String(input);
        fetchedUrlsA.push(url);
        if (url === TERRAIN_TARGET_BIN_URL) {
          return Promise.resolve(new Response(prebakedGz, { status: 200 }));
        }
        return Promise.resolve(new Response(null, { status: 404 }));
      }) as typeof fetch;

      const extraA = await loadTerrainExtraData();
      assert.ok(extraA !== null);
      assert.equal(fetchedUrlsA.includes(TERRAIN_TARGET_BIN_URL), true);
      assert.equal(fetchedUrlsA.some((u) => u.endsWith("/river.bin")), false, "river.bin must be skipped");
      assert.equal(fetchedUrlsA.some((u) => u.endsWith("/relief.bin")), false, "relief.bin must be skipped");
      assert.equal(fetchedUrlsA.some((u) => u.endsWith("/coast.bin")), false, "coast.bin must be skipped");
      assert.ok(extraA.coastFineF16 !== null);
      assert.equal(extraA.coastFineF16.length, 2160 * 1440);

      // 2. Fallback path: corrupted terrain_target_v1.bin cleanly falls back to river/relief/coast URLs!
      resetTerrainExtraCacheForTest();
      const fetchedUrlsB: string[] = [];
      const corruptGz = zlib.gzipSync(Buffer.from("CORRUPT_HEADER_DATA"));
      globalThis.fetch = ((input: string | URL | Request) => {
        const url = String(input);
        fetchedUrlsB.push(url);
        if (url === TERRAIN_TARGET_BIN_URL) {
          return Promise.resolve(new Response(corruptGz, { status: 200 }));
        }
        return Promise.resolve(new Response(null, { status: 404 }));
      }) as typeof fetch;

      const extraB = await loadTerrainExtraData();
      assert.ok(extraB !== null);
      assert.equal(fetchedUrlsB.includes(TERRAIN_TARGET_BIN_URL), true);
      assert.equal(fetchedUrlsB.some((u) => u.endsWith("/river.bin")), true, "fallback must attempt river.bin");
      assert.equal(fetchedUrlsB.some((u) => u.endsWith("/relief.bin")), true, "fallback must attempt relief.bin");
      assert.equal(fetchedUrlsB.some((u) => u.endsWith("/coast.bin")), true, "fallback must attempt coast.bin");

      // 3. Async noise loader works cleanly (with cache reset).
      resetTerrainNoiseCacheForTest();
      const noiseRgba = await loadTerrainNoiseRgbaAsync();
      assert.equal(noiseRgba.byteLength, NOISE_TEX_SIZE * NOISE_TEX_SIZE * 4);
      assert.equal(TERRAIN_NOISE_BIN_URL, "/map/terrain_noise_256.bin");
    } finally {
      resetTerrainExtraCacheForTest();
      globalThis.fetch = origFetch;
    }
  });
});

describe("T-150 Part 4: Hygiene Gates (LF, <= 600 LOC, 0 Banned Type Escapes)", () => {
  it("enforces pure LF, <= 600 LOC, and zero unsafe casts or TS suppressions on all touched prod files", () => {
    const prodFiles = [
      path.join(WEB_ROOT, "vite.config.ts"),
      path.join(SRC_DIR, "theme/rosewood.css"),
      path.join(SRC_DIR, "render/map/map_terrain_bin.ts"),
      path.join(SRC_DIR, "render/map/map_noise.ts"),
      path.join(SRC_DIR, "render/map/map_binary_data.ts"),
      path.join(SRC_DIR, "render/map/map_scene_helpers.ts"),
      path.join(SRC_DIR, "render/map/map_scene.ts"),
    ];
    const tsSuppressRe = new RegExp("@" + "ts-(?:ignore|nocheck)\\b");
    for (const fp of prodFiles) {
      const buf = fs.readFileSync(fp);
      const rel = path.relative(WEB_ROOT, fp);
      assert.equal(buf.includes(13), false, `${rel} must be pure LF (0 CR bytes)`);
      const text = buf.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC (${loc})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      assert.equal(/\bas\s+unknown\s+as\b/.test(text), false, `${rel} must not contain 'as unknown as'`);
      assert.equal(tsSuppressRe.test(text), false, `${rel} must not contain TS directive suppressions`);
    }
  });
});

interface Deferred<T> {
  readonly promise: Promise<T>;
  readonly resolve: (value: T) => void;
  readonly reject: (err: unknown) => void;
}

function makeDeferred<T>(): Deferred<T> {
  let resolve!: (value: T) => void;
  let reject!: (err: unknown) => void;
  const promise = new Promise<T>((res, rej) => {
    resolve = res;
    reject = rej;
  });
  return { promise, resolve, reject };
}

async function flushMicrotasks(turns = 16): Promise<void> {
  for (let i = 0; i < turns; i += 1) {
    await Promise.resolve();
  }
}

function readNoiseTexDims(scene: THREE.Scene): { tex: THREE.DataTexture; width: number; height: number } {
  const terrainMesh = scene.children[0] as THREE.Mesh;
  const terrainMat = terrainMesh.material as THREE.ShaderMaterial;
  const tex = terrainMat.uniforms["uNoiseTex"]?.value as THREE.DataTexture;
  const img = tex.image as { width: number; height: number };
  return { tex, width: img.width, height: img.height };
}

async function withBrowserNoiseEnv(fn: () => Promise<void>): Promise<void> {
  const origFetch = globalThis.fetch;
  const origImage = globalThis.Image;
  const origDoc = globalThis.document;
  const proc = process as { getBuiltinModule?: (id: string) => unknown };
  const origGetBuiltin = proc.getBuiltinModule;

  class MockImg {
    onerror: (() => void) | null = null;
    set src(_v: string) {
      queueMicrotask(() => {
        this.onerror?.();
      });
    }
  }

  Object.defineProperty(proc, "getBuiltinModule", { value: undefined, configurable: true, writable: true });
  Object.defineProperty(globalThis, "Image", { value: MockImg, configurable: true, writable: true });
  Object.defineProperty(globalThis, "document", {
    value: {
      createElement: () => ({ width: 0, height: 0, getContext: () => null }),
      documentElement: { lang: "en" },
    },
    configurable: true,
    writable: true,
  });

  try {
    await fn();
  } finally {
    resetTerrainNoiseCacheForTest();
    resetTerrainExtraCacheForTest();
    globalThis.fetch = origFetch;
    Object.defineProperty(proc, "getBuiltinModule", { value: origGetBuiltin, configurable: true, writable: true });
    Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
    Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
  }
}

function collectDotfilesRecursively(rootDir: string): string[] {
  const found: string[] = [];
  if (!fs.existsSync(rootDir)) return found;
  const walk = (dir: string): void => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.name.startsWith(".")) {
        found.push(path.relative(rootDir, full));
      }
      if (entry.isDirectory()) walk(full);
    }
  };
  walk(rootDir);
  return found;
}

describe("T-150 Remediation Contracts (RC-W6BT150-01..04)", () => {
  it("RC-W6BT150-01: per-mount noiseApplied fixes remount TOCTOU, context restore, warm hit, and dispose guard", async () => {
    const noiseBinBytes = fs.readFileSync(path.join(PUBLIC_MAP_DIR, "terrain_noise_256.bin"));
    await withBrowserNoiseEnv(async () => {
      const cam = new THREE.PerspectiveCamera(45, 16 / 9, 0.05, 200);

      // 1. TOCTOU Remount: m1 starts noise fetch -> disposed -> m2 mounts with 2x2 -> noise resolves mid-static -> m2 upgrades to 256x256.
      resetTerrainNoiseCacheForTest();
      resetTerrainExtraCacheForTest();
      let noiseGate = makeDeferred<Response>();
      let staticGate = makeDeferred<Response>();
      let noiseFetches = 0;

      globalThis.fetch = ((input: string | URL | Request) => {
        const url = String(input);
        if (url === TERRAIN_NOISE_BIN_URL) {
          noiseFetches += 1;
          return noiseGate.promise;
        }
        if (url.endsWith("continent_11_provinces.json") || url.endsWith("continent_11_province_ids.bin")) {
          return staticGate.promise;
        }
        return Promise.resolve(new Response(null, { status: 404 }));
      }) as typeof fetch;

      const scope1 = new ResourceScope();
      const scene1 = new THREE.Scene();
      const m1 = new MapScene();
      m1.mount(scope1, scene1, cam);
      await flushMicrotasks();
      assert.equal(noiseFetches, 1, "m1 must initiate noise fetch");
      assert.equal(getCachedTerrainNoiseRgba(), null, "noise must still be in-flight before m1 dispose");
      m1.dispose();
      scope1.dispose();

      let m2Ready = 0;
      const scope2 = new ResourceScope();
      const scene2 = new THREE.Scene();
      const m2 = new MapScene({
        onAssetReady: () => {
          m2Ready += 1;
        },
      });
      m2.mount(scope2, scene2, cam);
      assert.equal(readNoiseTexDims(scene2).width, 2, "m2 initial noise texture must be 2x2 placeholder");
      assert.equal(readNoiseTexDims(scene2).height, 2);
      await flushMicrotasks();
      const m2ReadyBeforeNoise = m2Ready;

      noiseGate.resolve(new Response(noiseBinBytes, { status: 200 }));
      await flushMicrotasks();
      assert.notEqual(getCachedTerrainNoiseRgba(), null, "global noise cache must populate mid-static");
      assert.equal(
        m2Ready,
        m2ReadyBeforeNoise + 1,
        "m2 onAssetReady must fire once when noise upgrades while staticData is pending",
      );
      staticGate.resolve(new Response(null, { status: 404 }));
      await flushMicrotasks(24);
      assert.equal(readNoiseTexDims(scene2).width, NOISE_TEX_SIZE, "m2 must upgrade uNoiseTex to 256x256");
      assert.equal(readNoiseTexDims(scene2).height, NOISE_TEX_SIZE);
      m2.dispose();
      scope2.dispose();

      // 2. WebGL Context Restore: prepareContextRestore() -> dispose() -> mount(newScope) mid-flight.
      resetTerrainNoiseCacheForTest();
      resetTerrainExtraCacheForTest();
      noiseGate = makeDeferred<Response>();
      staticGate = makeDeferred<Response>();

      const scopeA = new ResourceScope();
      const sceneA = new THREE.Scene();
      const mCtx = new MapScene();
      mCtx.mount(scopeA, sceneA, cam);
      await flushMicrotasks();
      assert.equal(getCachedTerrainNoiseRgba(), null);

      mCtx.prepareContextRestore();
      mCtx.dispose();
      scopeA.dispose();

      const scopeB = new ResourceScope();
      const sceneB = new THREE.Scene();
      mCtx.mount(scopeB, sceneB, cam);
      assert.equal(readNoiseTexDims(sceneB).width, 2, "restored mount starts with 2x2 while noise is in-flight");

      noiseGate.resolve(new Response(noiseBinBytes, { status: 200 }));
      await flushMicrotasks();
      staticGate.resolve(new Response(null, { status: 404 }));
      await flushMicrotasks(24);
      assert.equal(readNoiseTexDims(sceneB).width, NOISE_TEX_SIZE, "restored mount must upgrade to 256x256");
      assert.equal(readNoiseTexDims(sceneB).height, NOISE_TEX_SIZE);
      mCtx.dispose();
      scopeB.dispose();

      // 3. Warm Synchronous Cache Hit: cachedNoise populated -> immediate 256x256, 0 extra fetches, 0 spurious noise onAssetReady.
      assert.notEqual(getCachedTerrainNoiseRgba(), null, "cachedNoise must be warm from scenario 2");
      resetTerrainExtraCacheForTest();
      noiseFetches = 0;
      staticGate = makeDeferred<Response>();
      let m3Ready = 0;
      const scope3 = new ResourceScope();
      const scene3 = new THREE.Scene();
      const m3 = new MapScene({
        onAssetReady: () => {
          m3Ready += 1;
        },
      });
      m3.mount(scope3, scene3, cam);
      const warmInitial = readNoiseTexDims(scene3);
      assert.equal(warmInitial.width, NOISE_TEX_SIZE, "warm mount must bind 256x256 synchronously");
      assert.equal(warmInitial.height, NOISE_TEX_SIZE);
      await flushMicrotasks(24);
      assert.equal(noiseFetches, 0, "warm mount must trigger 0 additional noise fetches");
      assert.equal(
        m3Ready,
        m2ReadyBeforeNoise,
        "warm mount must not fire spurious onAssetReady from attachTerrainNoise",
      );
      assert.equal(readNoiseTexDims(scene3).tex, warmInitial.tex, "warm mount must not allocate duplicate noise texture");
      staticGate.resolve(new Response(null, { status: 404 }));
      await flushMicrotasks(24);
      m3.dispose();
      scope3.dispose();

      // 4. Disposed Before Resolve: m4 disposed cold -> noise resolves -> m4 onAssetReady never fires after dispose.
      resetTerrainNoiseCacheForTest();
      resetTerrainExtraCacheForTest();
      noiseGate = makeDeferred<Response>();
      staticGate = makeDeferred<Response>();
      let m4Ready = 0;
      const scope4 = new ResourceScope();
      const scene4 = new THREE.Scene();
      const m4 = new MapScene({
        onAssetReady: () => {
          m4Ready += 1;
        },
      });
      m4.mount(scope4, scene4, cam);
      await flushMicrotasks();
      m4.dispose();
      scope4.dispose();
      const m4ReadyAtDispose = m4Ready;

      noiseGate.resolve(new Response(noiseBinBytes, { status: 200 }));
      staticGate.resolve(new Response(null, { status: 404 }));
      await flushMicrotasks(24);
      assert.equal(m4Ready, m4ReadyAtDispose, "disposed MapScene must never receive onAssetReady after noise resolves");
    });
  });

  it("RC-W6BT150-02: relocates .gitattributes out of public/ with zero dist/ dotfiles and valid git check-attr binary rules", () => {
    assert.deepEqual(
      collectDotfilesRecursively(PUBLIC_DIR),
      [],
      "v2/apps/web/public/ must contain zero dotfiles (.gitattributes)",
    );
    assert.deepEqual(
      collectDotfilesRecursively(DIST_DIR),
      [],
      "v2/apps/web/dist/ must contain zero leaked dotfiles (.gitattributes)",
    );

    const attrsPath = path.join(WEB_ROOT, ".gitattributes");
    assert.equal(fs.existsSync(attrsPath), true, "v2/apps/web/.gitattributes must exist");
    const attrsBuf = fs.readFileSync(attrsPath);
    assert.equal(attrsBuf.includes(13), false, "v2/apps/web/.gitattributes must be pure LF (0 CR)");
    const attrsText = attrsBuf.toString("utf8");
    assert.ok(/^\*\.woff2\s+.*-text.*!eol/m.test(attrsText), "must protect *.woff2 with -text !eol");
    assert.ok(/^\*\.bin\s+.*-text.*!eol/m.test(attrsText), "must protect *.bin with -text !eol");
    assert.equal(attrsText.includes("v2/apps/web/"), false, "patterns inside v2/apps/web/.gitattributes must be relative");

    const checkedFiles = [
      "v2/apps/web/public/fonts/literata_vf.woff2",
      "v2/apps/web/public/map/terrain_target_v1.bin",
      "v2/apps/web/public/map/terrain_noise_256.bin",
    ];
    const checkOut = execFileSync("git", ["check-attr", "-a", "--", ...checkedFiles], {
      cwd: REPO_ROOT,
      encoding: "utf8",
    });
    for (const rel of checkedFiles) {
      const lines = checkOut.split(/\r?\n/).filter((line) => line.startsWith(`${rel}:`));
      assert.ok(lines.some((line) => line.endsWith("text: unset")), `${rel} must resolve text: unset`);
      assert.equal(lines.some((line) => line.endsWith("eol: lf")), false, `${rel} must not inherit eol: lf`);
      assert.ok(lines.some((line) => line.endsWith("diff: binary")), `${rel} must resolve diff: binary`);
    }
  });

  it("RC-W6BT150-03: aborts stalled noise fetch on timeout -> lazy fallback & launches noise in parallel with staticData", async () => {
    assert.equal(TERRAIN_NOISE_FETCH_TIMEOUT_MS, 15_000);
    const expectedRgba = decodePrebakedNoiseRgba(PREBAKED_TERRAIN_NOISE_RGB_BASE64);
    const noiseBinBytes = fs.readFileSync(path.join(PUBLIC_MAP_DIR, "terrain_noise_256.bin"));

    await withBrowserNoiseEnv(async () => {
      // 1. Timeout abort -> fallback to map_noise_baked.js.
      resetTerrainNoiseCacheForTest();
      let capturedSignal: AbortSignal | undefined;
      globalThis.fetch = ((_input: string | URL | Request, init?: RequestInit) => {
        capturedSignal = init?.signal ?? undefined;
        return new Promise<Response>((_resolve, reject) => {
          capturedSignal?.addEventListener(
            "abort",
            () => reject(new DOMException("The operation was aborted.", "AbortError")),
            { once: true },
          );
        });
      }) as typeof fetch;

      const timedOutRgba = await loadTerrainNoiseRgbaAsync(25);
      assert.ok(capturedSignal !== undefined, "noise fetch must pass AbortController signal");
      assert.equal(capturedSignal.aborted, true, "stalled noise fetch must be aborted on timeout");
      assert.deepEqual(timedOutRgba, expectedRgba, "timed-out noise fetch must fall back bit-exact to map_noise_baked.js");

      // 2. Parallel launch in MapScene: noise fetch starts & upgrades BEFORE provinces.json resolves.
      resetTerrainNoiseCacheForTest();
      resetTerrainExtraCacheForTest();
      const staticGate = makeDeferred<Response>();
      const noiseGate = makeDeferred<Response>();
      let noiseFetchStarted = false;

      globalThis.fetch = ((input: string | URL | Request) => {
        const url = String(input);
        if (url === TERRAIN_NOISE_BIN_URL) {
          noiseFetchStarted = true;
          return noiseGate.promise;
        }
        if (url.endsWith("continent_11_provinces.json") || url.endsWith("continent_11_province_ids.bin")) {
          return staticGate.promise;
        }
        return Promise.resolve(new Response(null, { status: 404 }));
      }) as typeof fetch;

      const scope = new ResourceScope();
      const scene = new THREE.Scene();
      const cam = new THREE.PerspectiveCamera(45, 16 / 9, 0.05, 200);
      const mapScene = new MapScene();
      mapScene.mount(scope, scene, cam);
      await flushMicrotasks();

      assert.equal(noiseFetchStarted, true, "MapScene must initiate noise fetch before loadMapStaticData resolves");
      noiseGate.resolve(new Response(noiseBinBytes, { status: 200 }));
      await flushMicrotasks(24);
      assert.equal(
        readNoiseTexDims(scene).width,
        NOISE_TEX_SIZE,
        "uNoiseTex must upgrade to 256x256 while loadMapStaticData is still pending",
      );

      staticGate.resolve(new Response(null, { status: 404 }));
      await flushMicrotasks(24);
      mapScene.dispose();
      scope.dispose();
    });
  });

  it("RC-W6BT150-04: enforces strict TTDTRN01 flags/dims, fail-fast prebake CLI, and browser noise 200/404/corrupt paths", async () => {
    // 1. Header flag matrix + LE uint16 round-trip + valid coastFineF16: null.
    const withCoast = encodeTerrainTargetBin({
      riverW: 4,
      riverH: 2,
      reliefW: 2,
      reliefH: 2,
      coastW: 4,
      coastH: 2,
      metaSlices: 19,
      riverR8: new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]),
      reliefRgba: new Uint8Array(2 * 2 * 4).fill(128),
      coastFineF16: new Uint16Array([0x1234, 0xabcd, 0x00ff, 0xff00, 0x3c00, 0xbc00, 0x0001, 0x7bff]),
    });
    const decodedCoast = decodeTerrainTargetBin(withCoast);
    assert.ok(decodedCoast !== null && decodedCoast.coastFineF16 !== null);
    assert.deepEqual(
      Array.from(decodedCoast.coastFineF16),
      [0x1234, 0xabcd, 0x00ff, 0xff00, 0x3c00, 0xbc00, 0x0001, 0x7bff],
      "LE uint16 coastFineF16 must round-trip bit-exact",
    );

    const mutateFlags = (src: Uint8Array, flags: number): Uint8Array => {
      const copy = src.slice();
      new DataView(copy.buffer, copy.byteOffset, copy.byteLength).setUint32(12, flags, true);
      return copy;
    };
    assert.equal(decodeTerrainTargetBin(mutateFlags(withCoast, 0)), null, "flags=0 must be rejected");
    assert.equal(decodeTerrainTargetBin(mutateFlags(withCoast, 0xffff)), null, "unknown flag bits (0xffff) must be rejected");
    assert.equal(
      decodeTerrainTargetBin(mutateFlags(withCoast, FLAG_HAS_RIVER | FLAG_HAS_RELIEF)),
      null,
      "flags=3 with non-zero coastLen must be rejected",
    );

    const withoutCoast = encodeTerrainTargetBin({
      riverW: 4,
      riverH: 2,
      reliefW: 2,
      reliefH: 2,
      coastW: 4,
      coastH: 2,
      metaSlices: 19,
      riverR8: new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]),
      reliefRgba: new Uint8Array(2 * 2 * 4).fill(128),
      coastFineF16: null,
    });
    const decodedNoCoast = decodeTerrainTargetBin(withoutCoast);
    assert.ok(decodedNoCoast !== null, "valid coastFineF16: null (flags=3, coastLen=0) must decode");
    assert.equal(decodedNoCoast.coastFineF16, null);
    assert.equal(
      decodeTerrainTargetBin(mutateFlags(withoutCoast, FLAG_HAS_RIVER | FLAG_HAS_RELIEF | FLAG_HAS_COAST_FINE)),
      null,
      "flags=7 with coastLen=0 must be rejected",
    );

    // Zero riverW with matching riverLen=0 & valid CRC32 must still be rejected.
    const zeroDim = new Uint8Array(TERRAIN_TARGET_HEADER_BYTES + 2 * 2 * 4);
    zeroDim.set(withoutCoast.subarray(0, TERRAIN_TARGET_HEADER_BYTES), 0);
    const zView = new DataView(zeroDim.buffer, zeroDim.byteOffset, zeroDim.byteLength);
    zView.setUint16(16, 0, true);
    zView.setUint32(32, 0, true);
    zeroDim.fill(128, TERRAIN_TARGET_HEADER_BYTES);
    zView.setUint32(44, computeCrc32(zeroDim, TERRAIN_TARGET_HEADER_BYTES, 2 * 2 * 4), true);
    assert.equal(decodeTerrainTargetBin(zeroDim), null, "zero riverW must be rejected");

    // 2. Prebake CLI fail-fast on missing sources & undersized gzipped river.bin.
    const tmpRoot = fs.mkdtempSync(path.join(os.tmpdir(), "ttd-t150-prebake-"));
    try {
      const emptySrc = path.join(tmpRoot, "empty-src");
      const outMissing = path.join(tmpRoot, "out-missing");
      fs.mkdirSync(emptySrc, { recursive: true });
      const resMissing = spawnSync(
        process.execPath,
        ["--experimental-strip-types", PREBAKE_SCRIPT, "--src-dir", emptySrc, "--out-dir", outMissing],
        { encoding: "utf8" },
      );
      assert.notEqual(resMissing.status, 0, "prebake CLI must exit non-zero on missing terrain sources");
      assert.equal(
        fs.existsSync(path.join(outMissing, "terrain_target_v1.bin")),
        false,
        "prebake CLI must not emit terrain_target_v1.bin when sources are missing",
      );

      const badSrc = path.join(tmpRoot, "bad-src");
      const outBad = path.join(tmpRoot, "out-bad");
      fs.mkdirSync(badSrc, { recursive: true });
      const tinyGz = zlib.gzipSync(new Uint8Array(64));
      fs.writeFileSync(path.join(badSrc, "river.bin"), tinyGz);
      fs.writeFileSync(path.join(badSrc, "relief.bin"), tinyGz);
      fs.writeFileSync(path.join(badSrc, "coast.bin"), tinyGz);
      const resUndersized = spawnSync(
        process.execPath,
        ["--experimental-strip-types", PREBAKE_SCRIPT, "--src-dir", badSrc, "--out-dir", outBad],
        { encoding: "utf8" },
      );
      assert.notEqual(resUndersized.status, 0, "prebake CLI must exit non-zero on undersized gzipped river.bin");
      assert.equal(
        fs.existsSync(path.join(outBad, "terrain_target_v1.bin")),
        false,
        "prebake CLI must not emit terrain_target_v1.bin when sources are undersized",
      );
    } finally {
      fs.rmSync(tmpRoot, { recursive: true, force: true });
    }

    // 3. Browser noise fetch paths (process.getBuiltinModule = undefined): 200 OK, 404, and corrupt-CRC32 fallback.
    const expectedRgba = decodePrebakedNoiseRgba(PREBAKED_TERRAIN_NOISE_RGB_BASE64);
    const noiseBinBytes = fs.readFileSync(path.join(PUBLIC_MAP_DIR, "terrain_noise_256.bin"));
    await withBrowserNoiseEnv(async () => {
      // (a) 200 OK binary decode
      resetTerrainNoiseCacheForTest();
      const urls200: string[] = [];
      globalThis.fetch = ((input: string | URL | Request) => {
        urls200.push(String(input));
        return Promise.resolve(new Response(noiseBinBytes, { status: 200 }));
      }) as typeof fetch;
      const rgba200 = await loadTerrainNoiseRgbaAsync();
      assert.deepEqual(urls200, [TERRAIN_NOISE_BIN_URL], "200 path must fetch TERRAIN_NOISE_BIN_URL");
      assert.deepEqual(rgba200, expectedRgba, "200 path must decode bit-exact noise");

      // (b) 404 fallback to lazy map_noise_baked.js
      resetTerrainNoiseCacheForTest();
      const urls404: string[] = [];
      globalThis.fetch = ((input: string | URL | Request) => {
        urls404.push(String(input));
        return Promise.resolve(new Response(null, { status: 404 }));
      }) as typeof fetch;
      const rgba404 = await loadTerrainNoiseRgbaAsync();
      assert.deepEqual(urls404, [TERRAIN_NOISE_BIN_URL], "404 path must attempt TERRAIN_NOISE_BIN_URL");
      assert.deepEqual(rgba404, expectedRgba, "404 path must fall back bit-exact to map_noise_baked.js");

      // (c) 1-bit corrupt CRC32 fallback to lazy map_noise_baked.js
      resetTerrainNoiseCacheForTest();
      const corruptBin = new Uint8Array(noiseBinBytes);
      corruptBin[corruptBin.length - 1] = (corruptBin[corruptBin.length - 1]! ^ 0x01) & 0xff;
      const urlsCorrupt: string[] = [];
      globalThis.fetch = ((input: string | URL | Request) => {
        urlsCorrupt.push(String(input));
        return Promise.resolve(new Response(corruptBin, { status: 200 }));
      }) as typeof fetch;
      const rgbaCorrupt = await loadTerrainNoiseRgbaAsync();
      assert.deepEqual(urlsCorrupt, [TERRAIN_NOISE_BIN_URL], "corrupt path must attempt TERRAIN_NOISE_BIN_URL");
      assert.deepEqual(rgbaCorrupt, expectedRgba, "corrupt-CRC32 path must fall back bit-exact to map_noise_baked.js");
    });
  });
});
