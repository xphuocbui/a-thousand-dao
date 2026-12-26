/**
 * Wave 13 Stage S2 Sub-Lane 7A regression tests for `paper_hi` chunk budget, abort race,
 * and manifest decoupling (`RC607-P1-01`, `RC607-P1-02`, `RC607-P2-06`).
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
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

const {
  FULL_RES_ENTER_CHUNKS,
  FULL_RES_EXIT_CHUNKS,
  PAPER_HI_BUDGET_BYTES,
  paperChunkScale,
  selectPaperChunks,
} = await import("../src/render/map/map_paper_chunks.js");
const {
  MapProgressiveCache,
  resetPaperHiManifestCacheForTest,
} = await import("../src/render/map/map_progressive_cache.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");

const TEST_MANIFEST = {
  chunk_tiles: 40,
  px_per_tile: 48,
  pad: 24,
  cols: 14,
  rows: 9,
};

function makeFakeTerrain(scope: InstanceType<typeof ResourceScope>): THREE.ShaderMaterial {
  return scope.createShaderMaterial({
    vertexShader: "void main() { gl_Position = vec4(0.0); }",
    fragmentShader: "void main() { gl_FragColor = vec4(1.0); }",
    uniforms: {},
  });
}

function stubCreateImageBitmap(fn: () => Promise<ImageBitmap>): void {
  Object.defineProperty(globalThis, "createImageBitmap", {
    value: fn,
    configurable: true,
    writable: true,
  });
}

function makeFakeBitmap(tag: string): ImageBitmap & { readonly tag: string } {
  return {
    width: 1968,
    height: 1968,
    close() {},
    tag,
  } as ImageBitmap & { readonly tag: string };
}

async function flushMicrotasks(rounds = 8): Promise<void> {
  for (let i = 0; i < rounds; i += 1) {
    await new Promise((r) => setTimeout(r, 0));
  }
}

describe("Wave 13 7A progressive paper_hi cache", () => {
  it("RC607-P1-01: keeps full-res hysteresis <= 96 MiB and preserves ready 0.5x stand-ins across 6->7->8->5 transitions", async () => {
    assert.equal(FULL_RES_ENTER_CHUNKS, 5);
    assert.equal(FULL_RES_EXIT_CHUNKS, 6);
    assert.equal(paperChunkScale(5, 32, 1, 0.5), 1);
    assert.equal(paperChunkScale(6, 32, 1, 0.5), 0.5);
    assert.equal(paperChunkScale(6, 32, 1, 1), 1);
    assert.equal(paperChunkScale(7, 32, 1, 1), 0.5);
    assert.equal(paperChunkScale(8, 32, 1, 1), 0.5);

    const origFetch = globalThis.fetch;
    const origBitmap = globalThis.createImageBitmap;
    resetPaperHiManifestCacheForTest();
    try {
      globalThis.fetch = (async (input: RequestInfo | URL): Promise<Response> => {
        const url = String(input);
        if (url.includes("manifest.json")) {
          return new Response(JSON.stringify(TEST_MANIFEST), { status: 200 });
        }
        return new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 });
      }) as typeof fetch;
      stubCreateImageBitmap(async () => makeFakeBitmap("ok"));

      const scope = new ResourceScope();
      const scene = new THREE.Scene();
      const cache = new MapProgressiveCache(scope, scene, makeFakeTerrain(scope), null);

      // View yielding 8 visible chunks (1280x720 @ 16 px/tile -> ~80x45 tiles).
      const view8 = { centerTileX: 200, centerTileY: 140, pxPerTile: 16, viewportW: 1280, viewportH: 720 };
      cache.updateCamera(view8);
      await flushMicrotasks();
      for (let i = 0; i < 6; i += 1) {
        cache.updateCamera(view8);
        await flushMicrotasks();
      }
      assert.ok(cache.stats().paperBytes <= PAPER_HI_BUDGET_BYTES, "0.5x view must stay within 96 MiB");
      const visible8 = selectPaperChunks(TEST_MANIFEST, view8);
      assert.ok(visible8.length >= 6);
      for (const c of visible8) {
        assert.equal(cache.getSlotState(`${c.cx}_${c.cy}@0.5`), "ready");
      }

      // Transition through high-zoom 6 -> 7 -> 8 -> 5 chunk counts and assert zero budget breach or empty reversion.
      const views = [
        { centerTileX: 200, centerTileY: 140, pxPerTile: 30, viewportW: 1280, viewportH: 720 },
        { centerTileX: 200, centerTileY: 140, pxPerTile: 22, viewportW: 1280, viewportH: 720 },
        { centerTileX: 200, centerTileY: 140, pxPerTile: 16, viewportW: 1280, viewportH: 720 },
        { centerTileX: 200, centerTileY: 140, pxPerTile: 36, viewportW: 1280, viewportH: 720 },
      ];
      for (const v of views) {
        for (let step = 0; step < 5; step += 1) {
          cache.updateCamera(v);
          assert.ok(cache.stats().paperBytes <= PAPER_HI_BUDGET_BYTES, "usedBytes must never exceed 96 MiB");
          await flushMicrotasks();
        }
        const curChunks = selectPaperChunks(TEST_MANIFEST, v);
        for (const c of curChunks) {
          const halfState = cache.getSlotState(`${c.cx}_${c.cy}@0.5`);
          const fullState = cache.getSlotState(`${c.cx}_${c.cy}@1`);
          assert.ok(
            halfState === "ready" || fullState === "ready",
            `chunk ${c.cx}_${c.cy} must keep a ready 0.5x or 1.0x texture`,
          );
        }
      }
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origBitmap;
      resetPaperHiManifestCacheForTest();
    }
  });

  it("RC607-P1-02: aborted chunk fetch #1 never poisons retryAtMs or kills fresh fetch #2 on same key", async () => {
    const origFetch = globalThis.fetch;
    const origBitmap = globalThis.createImageBitmap;
    resetPaperHiManifestCacheForTest();

    const rejectFetch1: { fn: ((reason?: unknown) => void) | null } = { fn: null };
    const resolveFetch2: { fn: ((res: Response) => void) | null } = { fn: null };
    let chunkCalls = 0;

    try {
      globalThis.fetch = ((input: RequestInfo | URL): Promise<Response> => {
        const url = String(input);
        if (url.includes("manifest.json")) {
          return Promise.resolve(new Response(JSON.stringify(TEST_MANIFEST), { status: 200 }));
        }
        chunkCalls += 1;
        if (chunkCalls === 1) {
          return new Promise<Response>((_resolve, reject) => {
            rejectFetch1.fn = reject;
          });
        }
        return new Promise<Response>((resolve) => {
          resolveFetch2.fn = resolve;
        });
      }) as typeof fetch;

      let bitmapSeq = 0;
      stubCreateImageBitmap(async () => {
        bitmapSeq += 1;
        return makeFakeBitmap(`bmp_${bitmapSeq}`);
      });

      const scope = new ResourceScope();
      const scene = new THREE.Scene();
      const cache = new MapProgressiveCache(scope, scene, makeFakeTerrain(scope), null);

      // Single visible chunk at high zoom (`@1`): center (20, 20) at 40 px/tile on 320x240.
      const singleChunkView = { centerTileX: 20, centerTileY: 20, pxPerTile: 40, viewportW: 320, viewportH: 240 };
      const farEvictView = { centerTileX: 20, centerTileY: 20, pxPerTile: 2, viewportW: 320, viewportH: 240 };

      cache.updateCamera(singleChunkView); // request manifest
      await flushMicrotasks();
      cache.updateCamera(singleChunkView); // starts fetch #1 for 0_0@1
      assert.equal(chunkCalls, 1);
      assert.equal(cache.getSlotState("0_0@1"), "loading");

      // Zoom out to abort/evict fetch #1, then immediately zoom back in to start fetch #2 on same key.
      cache.updateCamera(farEvictView);
      cache.updateCamera(singleChunkView);
      assert.equal(chunkCalls, 2);
      assert.equal(cache.getSlotState("0_0@1"), "loading");

      // Now reject aborted fetch #1 — must NOT poison retryAtMs or wipe fetch #2!
      const abortErr = new Error("Aborted");
      abortErr.name = "AbortError";
      rejectFetch1.fn?.(abortErr);
      await flushMicrotasks();
      assert.equal(cache.getRetryAtMs("0_0@1"), 0, "aborted fetch must not set retryAtMs backoff");
      assert.equal(cache.getSlotState("0_0@1"), "loading", "fresh fetch #2 must stay loading");

      // Resolve fetch #2 -> slot becomes ready cleanly.
      resolveFetch2.fn?.(new Response(new Uint8Array([9, 8, 7, 6]), { status: 200 }));
      await flushMicrotasks();
      assert.equal(cache.getRetryAtMs("0_0@1"), 0);
      assert.equal(cache.getSlotState("0_0@1"), "ready");
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origBitmap;
      resetPaperHiManifestCacheForTest();
    }
  });

  it("RC607-P2-06: disposing mount 1 mid-manifest fetch does not abort mount 2's shared manifest load", async () => {
    const origFetch = globalThis.fetch;
    resetPaperHiManifestCacheForTest();

    const resolveManifest: { fn: ((res: Response) => void) | null } = { fn: null };
    let manifestAborted = false;
    let manifestCalls = 0;
    try {
      globalThis.fetch = ((input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
        const url = String(input);
        if (url.includes("manifest.json")) {
          manifestCalls += 1;
          init?.signal?.addEventListener("abort", () => { manifestAborted = true; });
          return new Promise<Response>((resolve) => {
            resolveManifest.fn = resolve;
          });
        }
        return Promise.resolve(new Response(new Uint8Array([1]), { status: 200 }));
      }) as typeof fetch;

      const view = { centerTileX: 20, centerTileY: 20, pxPerTile: 16, viewportW: 320, viewportH: 240 };
      const scope1 = new ResourceScope();
      const cache1 = new MapProgressiveCache(scope1, new THREE.Scene(), makeFakeTerrain(scope1), null);
      cache1.updateCamera(view);

      // Unmount mount 1 while manifest fetch is still in flight.
      scope1.dispose();
      assert.equal(manifestAborted, false, "unmounting mount 1 must not abort shared manifest fetch");

      let mount2Ready = false;
      const scope2 = new ResourceScope();
      const cache2 = new MapProgressiveCache(scope2, new THREE.Scene(), makeFakeTerrain(scope2), null, () => {
        mount2Ready = true;
      });
      cache2.updateCamera(view);
      assert.equal(manifestCalls, 1, "mount 2 reuses in-flight manifest promise");

      resolveManifest.fn?.(new Response(JSON.stringify(TEST_MANIFEST), { status: 200 }));
      await flushMicrotasks();
      assert.equal(mount2Ready, true, "mount 2 receives manifest without 5s retry stall");
      scope2.dispose();
    } finally {
      globalThis.fetch = origFetch;
      resetPaperHiManifestCacheForTest();
    }
  });
});
