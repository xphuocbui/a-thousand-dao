/**
 * Wave 15 Sub-Lane 7A regression suite covering all 8 canonical 7A RCs
 * (`RC15-7A-P1-01..02`, `RC15-7A-P2-01..03`, `RC15-7A-P3-01..03`, `IC-W15-M4-INT-01..04`).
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
    if ((specifier.startsWith("./") || specifier.startsWith("../")) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) return nextResolve(pathToFileURL(candidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_SRC = path.resolve(HERE, "../src");

const { WebGLHost } = await import("../src/render/webgl_host.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { createMapLoopCoordinator } = await import("../src/render/map/map_host.js");
const { MapScene } = await import("../src/render/map/map_scene.js");
const { MapProgressiveCache, PAPER_HI_RETRY_MS, resetPaperHiManifestCacheForTest } = await import("../src/render/map/map_progressive_cache.js");
const { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MapCameraController } = await import("../src/render/map/map_camera.js");
const { bindMapCanvasEvents, isMapInputBlocked } = await import("../src/render/map/map_input.js");
const { buildMapLabelAnchors, defaultRegionSlot } = await import("../src/render/map/map_labels.js");
const { getActiveLensLegendSwatches, resolveProvinceColor } = await import("../src/render/map/map_palettes.js");
const { TERRAIN_FRAG } = await import("../src/render/map/map_terrain_shader.js");
const { ELEM_ATLAS_FRAG, ESSENCE_WEAVE_FRAG, ESSENCE_WEAVE_VERT, MIST_FRAG, SPARKLE_FRAG } = await import("../src/render/map/map_essence_weave_shader.js");
const { RING_FRAG } = await import("../src/render/map/map_alive_accents.js");

const TEST_MANIFEST = { chunk_tiles: 40, px_per_tile: 48, pad: 24, cols: 14, rows: 9 };

type Listener = (ev: unknown) => void;
function makeEventTarget() {
  const listeners = new Map<string, Set<Listener>>();
  return {
    addEventListener(type: string, fn: Listener) {
      let set = listeners.get(type);
      if (set === undefined) { set = new Set(); listeners.set(type, set); }
      set.add(fn);
    },
    removeEventListener(type: string, fn: Listener) { listeners.get(type)?.delete(fn); },
    emit(type: string, ev: Record<string, unknown> = {}) {
      for (const fn of listeners.get(type) ?? []) fn(ev);
    },
  };
}

function makeMockCanvas(target = makeEventTarget()): HTMLCanvasElement {
  return Object.create({
    tagName: "CANVAS", className: "", dataset: {} as Record<string, string>,
    addEventListener: target.addEventListener, removeEventListener: target.removeEventListener, remove() {},
    getBoundingClientRect: () => ({ left: 0, top: 0, right: 1280, bottom: 720, width: 1280, height: 720 }),
  }) as HTMLCanvasElement;
}

function makeFakeRenderer(): THREE.WebGLRenderer {
  const size = new THREE.Vector2(1280, 720);
  let dpr = 1;
  return Object.create({
    info: { memory: { geometries: 0, textures: 0 }, render: { calls: 0, triangles: 0, points: 0, lines: 0 } },
    capabilities: { maxTextureSize: 4096 },
    renderLists: { dispose() {} },
    setPixelRatio(v: number) { dpr = v; },
    getPixelRatio() { return dpr; },
    setSize(w: number, h: number) { size.set(w, h); },
    getSize(out: THREE.Vector2) { return out.copy(size); },
    setClearColor() {}, render() {}, dispose() {},
  }) as THREE.WebGLRenderer;
}

function makeFakeTerrain(scope: InstanceType<typeof ResourceScope>): THREE.ShaderMaterial {
  return scope.createShaderMaterial({
    vertexShader: "void main() { gl_Position = vec4(0.0); }",
    fragmentShader: "void main() { gl_FragColor = vec4(1.0); }",
    uniforms: {},
  });
}

function makeFakeBitmap(onClose?: () => void): ImageBitmap {
  return { width: 1968, height: 1968, close() { onClose?.(); } } as ImageBitmap;
}

async function flushMicrotasks(rounds = 8): Promise<void> {
  for (let i = 0; i < rounds; i += 1) await new Promise((r) => setTimeout(r, 0));
}

function makeSyntheticStaticData() {
  const idGrid = new Uint16Array(MAP_GRID_WIDTH * MAP_GRID_HEIGHT);
  const provinces = [];
  const provinceById = new Map();
  for (let r = 1; r <= 20; r += 1) {
    const x0 = ((r - 1) % 5) * 108;
    const y0 = Math.floor((r - 1) / 5) * 90;
    for (let y = y0; y < y0 + 90; y += 1) {
      for (let x = x0; x < x0 + 108; x += 1) idGrid[y * MAP_GRID_WIDTH + x] = r;
    }
    const meta = { id: r, key: `v${r}`, region: r, centre: [x0 + 54, y0 + 45] as const, name: `Region ${r}`, kind: "settlement" };
    provinces.push(meta);
    provinceById.set(r, meta);
  }
  return { idGrid, idRgba: new Uint8Array(0), coastDist: new Uint8Array(0), provinces, provinceById, borderLines: [] };
}

describe("Wave 15 7A mandatory P1 regressions", () => {
  it("RC15-7A-P1-01a: deferred context-restore microtask bails on scene swap or stopLoop", async () => {
    const origRaf = globalThis.requestAnimationFrame;
    const origCaf = globalThis.cancelAnimationFrame;
    let rafSeq = 0;
    globalThis.requestAnimationFrame = () => { rafSeq += 1; return rafSeq; };
    globalThis.cancelAnimationFrame = () => {};
    try {
      const target = makeEventTarget();
      const host = new WebGLHost(1280, 720, { canvas: makeMockCanvas(target), renderer: makeFakeRenderer() });
      const sceneA = { mount() {}, update() {}, frame() {}, dispose() {} };
      let staticFrames = 0;
      const staticScene = { mount() {}, update() {}, frame() { staticFrames += 1; }, dispose() {} };

      host.mountScene(sceneA);
      host.startLoop();
      assert.equal(host.isLoopRunning(), true);
      target.emit("webglcontextlost", { preventDefault() {} });
      assert.equal(host.isLoopRunning(), false);
      target.emit("webglcontextrestored", {});

      // Swap to staticScene BEFORE the restore microtask flushes.
      host.mountScene(staticScene);
      const framesAfterMount = staticFrames;
      await Promise.resolve();
      await Promise.resolve();
      assert.equal(host.isLoopRunning(), false, "stale restore microtask must not startLoop on new scene");
      assert.equal(staticFrames, framesAfterMount, "stale restore microtask must not render new scene");

      // Also verify stopLoop() before microtask flushes prevents loop restart on same scene.
      host.mountScene(sceneA);
      host.startLoop();
      target.emit("webglcontextlost", { preventDefault() {} });
      target.emit("webglcontextrestored", {});
      host.stopLoop();
      await Promise.resolve();
      await Promise.resolve();
      assert.equal(host.isLoopRunning(), false, "explicit stopLoop before microtask must not be overridden");
      host.dispose();
    } finally {
      globalThis.requestAnimationFrame = origRaf;
      globalThis.cancelAnimationFrame = origCaf;
    }
  });

  it("RC15-7A-P1-01b: reducedMotion MapScene with held ArrowRight does not leak RAF after context restore", async () => {
    const origRaf = globalThis.requestAnimationFrame;
    const origCaf = globalThis.cancelAnimationFrame;
    const origWindow = globalThis.window;
    const origDoc = globalThis.document;
    const origFetch = globalThis.fetch;
    const origImage = globalThis.Image;
    const winMock = makeEventTarget();
    let rafSeq = 0;
    globalThis.requestAnimationFrame = () => { rafSeq += 1; return rafSeq; };
    globalThis.cancelAnimationFrame = () => {};
    Object.defineProperty(globalThis, "window", { value: winMock, configurable: true, writable: true });
    Object.defineProperty(globalThis, "document", {
      value: {
        createElement: () => ({ width: 0, height: 0, getContext: () => null }),
        querySelector: () => null,
        querySelectorAll: () => [],
        documentElement: { lang: "en" },
      },
      configurable: true,
      writable: true,
    });
    class MockImage {
      onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => { this.onerror?.(); }); }
    }
    Object.defineProperty(globalThis, "Image", { value: MockImage, configurable: true, writable: true });
    globalThis.fetch = (() => Promise.resolve(new Response(null, { status: 404 }))) as typeof fetch;

    try {
      const target = makeEventTarget();
      const canvas = makeMockCanvas(target);
      const renderer = makeFakeRenderer();
      const host = new WebGLHost(1280, 720, { canvas, renderer });
      let coordRef: ReturnType<typeof createMapLoopCoordinator> | null = null;
      const mapScene = new MapScene({ onLoopDemandChanged: () => coordRef?.syncLoopState(false) });
      coordRef = createMapLoopCoordinator(host, () => mapScene, false);
      mapScene.setRenderer(renderer);
      mapScene.setCanvas(canvas);
      host.mountScene(mapScene);
      coordRef.setReducedMotion(true);
      assert.equal(host.isLoopRunning(), false);

      winMock.emit("keydown", {
        key: "ArrowRight", code: "ArrowRight", shiftKey: false, ctrlKey: false, metaKey: false, altKey: false,
        defaultPrevented: false, target: null, preventDefault() {},
      });
      assert.equal(mapScene.needsContinuousLoop(), true);
      assert.equal(host.isLoopRunning(), true);

      target.emit("webglcontextlost", { preventDefault() {} });
      assert.equal(host.isLoopRunning(), false);
      target.emit("webglcontextrestored", {});

      assert.equal(mapScene.needsContinuousLoop(), false, "dispose() clears held Arrow keys");
      assert.equal(host.isLoopRunning(), false, "context restore must not resume RAF under reducedMotion");
      host.dispose();
      await flushMicrotasks(2);
    } finally {
      globalThis.requestAnimationFrame = origRaf;
      globalThis.cancelAnimationFrame = origCaf;
      Object.defineProperty(globalThis, "window", { value: origWindow, configurable: true, writable: true });
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
      Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
      globalThis.fetch = origFetch;
    }
  });

  it("RC15-7A-P1-01c: forceSpikeScene loop coordinator checks SpikeScene ownership and ignores foreign scene", () => {
    const spikeScene = { mount() {}, update() {}, frame() {}, dispose() {} };
    const foreignScene = { mount() {}, update() {}, frame() {}, dispose() {} };
    let active: unknown = spikeScene;
    let running = true;
    const coord = createMapLoopCoordinator(
      {
        isActiveScene: (s) => active === s,
        startLoop: () => { running = true; },
        stopLoop: () => { running = false; },
        isLoopRunning: () => running,
        requestRender: () => {},
        mountScene: (s) => { active = s; },
      },
      () => null,
      true,
      () => spikeScene,
    );

    active = foreignScene;
    running = true;
    coord.setLoopPaused(true);
    assert.equal(running, true, "foreign scene loop must not be stopped by forceSpikeScene coordinator");

    active = spikeScene;
    coord.setLoopPaused(true);
    assert.equal(running, false);
    coord.setLoopPaused(false);
    assert.equal(running, true);
  });

  it("RC15-7A-P1-02a: zoom-in -> releaseAll -> immediate zoom-in wakes onChunkReady and loads new chunks under reducedMotion", async () => {
    const origFetch = globalThis.fetch;
    const origBitmap = globalThis.createImageBitmap;
    resetPaperHiManifestCacheForTest();
    let fetchBatch = 0;

    try {
      globalThis.fetch = ((input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
        if (String(input).includes("manifest.json")) {
          return Promise.resolve(new Response(JSON.stringify(TEST_MANIFEST), { status: 200 }));
        }
        if (fetchBatch === 0) {
          return new Promise<Response>((_resolve, reject) => {
            init?.signal?.addEventListener("abort", () => {
              const err = new Error("Aborted");
              err.name = "AbortError";
              reject(err);
            });
          });
        }
        return Promise.resolve(new Response(new Uint8Array([1, 2, 3]), { status: 200 }));
      }) as typeof fetch;
      Object.defineProperty(globalThis, "createImageBitmap", { value: async () => makeFakeBitmap(), configurable: true, writable: true });

      const scope = new ResourceScope();
      let wakes = 0;
      const nearView = { centerTileX: 80, centerTileY: 80, pxPerTile: 32, viewportW: 1280, viewportH: 720 };
      const farView = { centerTileX: 270, centerTileY: 180, pxPerTile: 1.5, viewportW: 1280, viewportH: 720 };
      let currentView = nearView;
      const cache = new MapProgressiveCache(scope, new THREE.Scene(), makeFakeTerrain(scope), null, () => {
        wakes += 1;
        cache.updateCamera(currentView);
      });
      cache.setReducedMotion(true);

      cache.updateCamera(nearView);
      await flushMicrotasks();
      assert.equal(cache.stats().loading, 4);

      fetchBatch = 1;
      currentView = farView;
      cache.updateCamera(farView);
      currentView = nearView;
      cache.updateCamera(nearView);
      await flushMicrotasks();

      assert.ok(wakes >= 2, `expected onChunkReady wakeups after abort settle, got ${wakes}`);
      assert.ok(cache.stats().paperActive >= 4, `expected new visible chunks ready, got ${cache.stats().paperActive}`);
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origBitmap;
      resetPaperHiManifestCacheForTest();
    }
  });

  it("RC15-7A-P1-02b: failing 4 of 8 chunks wakes immediately for 5-8, retries 1-4 after RETRY_MS, and clears timer on dispose", async () => {
    const origFetch = globalThis.fetch;
    const origBitmap = globalThis.createImageBitmap;
    const origSetTimeout = globalThis.setTimeout;
    const origClearTimeout = globalThis.clearTimeout;
    const origPerfNow = performance.now.bind(performance);
    resetPaperHiManifestCacheForTest();
    let fakeNow = 20_000;
    const retryCallbacks: Array<{ readonly id: ReturnType<typeof setTimeout>; readonly fn: () => void }> = [];
    const clearedIds = new Set<ReturnType<typeof setTimeout>>();
    const failedKeys = new Set<string>();
    let failMode = true;

    try {
      performance.now = () => fakeNow;
      globalThis.setTimeout = ((fn: TimerHandler, delay?: number) => {
        const id = origSetTimeout(() => {}, 0);
        clearTimeout(id);
        if (typeof fn === "function" && delay !== undefined && delay >= PAPER_HI_RETRY_MS && delay < 15_000) {
          retryCallbacks.push({ id, fn: fn as () => void });
          return id;
        }
        return origSetTimeout(fn, delay);
      }) as typeof setTimeout;
      globalThis.clearTimeout = ((id: ReturnType<typeof setTimeout>) => { clearedIds.add(id); origClearTimeout(id); }) as typeof clearTimeout;

      globalThis.fetch = ((input: RequestInfo | URL): Promise<Response> => {
        const url = String(input);
        if (url.includes("manifest.json")) return Promise.resolve(new Response(JSON.stringify(TEST_MANIFEST), { status: 200 }));
        const tag = /near_(\d+_\d+)\.jpg/.exec(url)?.[1] ?? url;
        if (failMode && failedKeys.size < 4) {
          failedKeys.add(tag);
          return Promise.resolve(new Response(null, { status: 500 }));
        }
        return Promise.resolve(new Response(new Uint8Array([9, 8, 7]), { status: 200 }));
      }) as typeof fetch;
      Object.defineProperty(globalThis, "createImageBitmap", { value: async () => makeFakeBitmap(), configurable: true, writable: true });

      const scope = new ResourceScope();
      const view = { centerTileX: 120, centerTileY: 120, pxPerTile: 16, viewportW: 1920, viewportH: 1080 };
      const cache = new MapProgressiveCache(scope, new THREE.Scene(), makeFakeTerrain(scope), null, () => { cache.updateCamera(view); });
      cache.setReducedMotion(true);

      cache.updateCamera(view);
      await flushMicrotasks();
      assert.equal(failedKeys.size, 4, "first 4 chunks should fail with HTTP 500");
      assert.ok(cache.stats().paperActive >= 4, "chunks 5-8 must wake immediately and load under reducedMotion");
      assert.ok(retryCallbacks.length >= 1, "RETRY_MS timer must be armed for failed chunks");

      failMode = false;
      fakeNow += PAPER_HI_RETRY_MS + 50;
      const beforeRetry = cache.stats().paperActive;
      retryCallbacks[retryCallbacks.length - 1]?.fn();
      await flushMicrotasks();
      assert.ok(cache.stats().paperActive > beforeRetry, "failed chunks 1-4 must reload when RETRY_MS fires");

      failMode = true;
      failedKeys.clear();
      cache.updateCamera({ centerTileX: 380, centerTileY: 220, pxPerTile: 16, viewportW: 1920, viewportH: 1080 });
      await flushMicrotasks();
      const lastTimer = retryCallbacks[retryCallbacks.length - 1];
      assert.ok(lastTimer !== undefined);
      cache.dispose();
      assert.equal(clearedIds.has(lastTimer.id), true, "dispose() must clear armed retry timer");
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origBitmap;
      globalThis.setTimeout = origSetTimeout;
      globalThis.clearTimeout = origClearTimeout;
      performance.now = origPerfNow;
      resetPaperHiManifestCacheForTest();
    }
  });

  it("RC15-7A-P1-02c: panning viewport aborts hanging off-screen fetches and loads visible chunks immediately", async () => {
    const origFetch = globalThis.fetch;
    const origBitmap = globalThis.createImageBitmap;
    resetPaperHiManifestCacheForTest();
    const offscreenSignals: AbortSignal[] = [];
    const visibleUrls: string[] = [];
    let phase = 0;

    try {
      globalThis.fetch = ((input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
        const url = String(input);
        if (url.includes("manifest.json")) return Promise.resolve(new Response(JSON.stringify(TEST_MANIFEST), { status: 200 }));
        if (phase === 0) {
          if (init?.signal != null) offscreenSignals.push(init.signal);
          return new Promise<Response>((_resolve, reject) => {
            init?.signal?.addEventListener("abort", () => {
              const err = new Error("Aborted");
              err.name = "AbortError";
              reject(err);
            });
          });
        }
        visibleUrls.push(url);
        return Promise.resolve(new Response(new Uint8Array([4, 5, 6]), { status: 200 }));
      }) as typeof fetch;
      Object.defineProperty(globalThis, "createImageBitmap", { value: async () => makeFakeBitmap(), configurable: true, writable: true });

      const scope = new ResourceScope();
      const cache = new MapProgressiveCache(scope, new THREE.Scene(), makeFakeTerrain(scope), null);
      const viewA = { centerTileX: 80, centerTileY: 80, pxPerTile: 32, viewportW: 1280, viewportH: 720 };
      const viewB = { centerTileX: 400, centerTileY: 240, pxPerTile: 32, viewportW: 1280, viewportH: 720 };

      cache.updateCamera(viewA);
      await flushMicrotasks();
      cache.updateCamera(viewA);
      assert.equal(offscreenSignals.length, 4, "4 off-screen fetches should be hanging at viewA");

      phase = 1;
      cache.updateCamera(viewB);
      assert.equal(offscreenSignals.every((s) => s.aborted), true, "all 4 off-screen AbortControllers must abort");
      assert.ok(visibleUrls.length >= 1, "visible chunks at viewB must start immediately without waiting 15 s");
      await flushMicrotasks();
      assert.ok(cache.stats().paperActive >= 1, "visible chunks at viewB must finish loading");
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origBitmap;
      resetPaperHiManifestCacheForTest();
    }
  });
});

describe("Wave 15 7A P2 & P3 regressions", () => {
  it("RC15-7A-P2-01: dual-button release ends drag, modal blocks wheel/pointerdown, HUD-to-canvas RMB drag suppresses menu", () => {
    const winMock = makeEventTarget();
    const origWindow = globalThis.window;
    const origDoc = globalThis.document;
    let modalOpen = false;
    Object.defineProperty(globalThis, "window", { value: winMock, configurable: true, writable: true });
    Object.defineProperty(globalThis, "document", {
      value: { querySelector: () => (modalOpen ? {} : null), querySelectorAll: () => (modalOpen ? [{ matches: () => false }] : []) },
      configurable: true, writable: true,
    });
    try {
      const canvasTarget = makeEventTarget();
      const scope = new ResourceScope();
      const cam = new MapCameraController();
      cam.setViewport(1280, 720, true);
      let syncs = 0;
      let contextOpens = 0;
      bindMapCanvasEvents(makeMockCanvas(canvasTarget), scope, {
        cameraCtrl: cam, pressedKeys: new Set<string>(),
        onUserMove: () => {}, onSyncCamera: () => { syncs += 1; }, onHoverAt: () => {}, onClickAt: () => {},
        onContextMenu: () => { contextOpens += 1; }, onLeave: () => {}, onResetView: () => {}, onZoomStep: () => {},
      });

      canvasTarget.emit("pointerdown", { button: 0, buttons: 1, clientX: 100, clientY: 100, pointerId: 1 });
      canvasTarget.emit("pointermove", { button: -1, buttons: 3, clientX: 140, clientY: 100, pointerId: 1 });
      const syncsAfterDrag = syncs;
      assert.ok(syncsAfterDrag >= 1);
      canvasTarget.emit("pointermove", { button: -1, buttons: 2, clientX: 160, clientY: 100, pointerId: 1 });
      canvasTarget.emit("pointermove", { button: -1, buttons: 2, clientX: 220, clientY: 100, pointerId: 1 });
      assert.equal(syncs, syncsAfterDrag, "releasing LMB while RMB stays held must terminate drag");

      modalOpen = true;
      const beforeZoom = cam.snapshot().pxPerTile;
      canvasTarget.emit("wheel", { deltaY: -120, clientX: 400, clientY: 300, preventDefault() {} });
      assert.equal(cam.snapshot().pxPerTile, beforeZoom, "wheel must be blocked behind modal");
      modalOpen = false;

      winMock.emit("pointerdown", { button: 2, clientX: 50, clientY: 50, target: {} });
      winMock.emit("pointermove", { button: 2, clientX: 150, clientY: 50 });
      winMock.emit("pointerup", { button: 2, clientX: 150, clientY: 50 });
      canvasTarget.emit("contextmenu", { clientX: 150, clientY: 50, preventDefault() {} });
      assert.equal(contextOpens, 0, "HUD-to-canvas RMB drag must suppress context menu");
      scope.dispose();
    } finally {
      Object.defineProperty(globalThis, "window", { value: origWindow, configurable: true, writable: true });
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
    }
  });

  it("RC15-7A-P2-02: MapLensPopover uses shared LIFO focus trap & CSS vars; MapBottomBar exempts lens popover", () => {
    const origDoc = globalThis.document;
    try {
      const lensEl = { matches: (sel: string) => sel === '[data-testid="map-lens-popover"]' };
      let openNodes: Array<{ matches: (sel: string) => boolean }> = [lensEl];
      Object.defineProperty(globalThis, "document", {
        value: { querySelector: () => openNodes[0] ?? null, querySelectorAll: () => openNodes },
        configurable: true, writable: true,
      });
      assert.equal(isMapInputBlocked(), true);
      assert.equal(isMapInputBlocked('[data-testid="map-lens-popover"]'), false);
      openNodes = [lensEl, { matches: () => false }];
      assert.equal(isMapInputBlocked('[data-testid="map-lens-popover"]'), true);
    } finally {
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
    }

    const popoverSrc = fs.readFileSync(path.join(WEB_SRC, "ui/hud/MapLensPopover.tsx"), "utf8");
    assert.ok(popoverSrc.includes("useModalFocusTrap(popoverRef, open)"));
    assert.ok(popoverSrc.includes("var(--ttd-z-map-lens, 44)"));
    assert.ok(popoverSrc.includes("--ttd-map-bottom-safe"));
    assert.equal(popoverSrc.includes('document.addEventListener("keydown"'), false);

    const barSrc = fs.readFileSync(path.join(WEB_SRC, "ui/hud/MapBottomBar.tsx"), "utf8");
    assert.ok(barSrc.includes(`isMapInputBlocked('[data-testid="map-lens-popover"]')`));
    assert.ok(barSrc.includes("Math.ceil(h) + 8"));
    assert.equal(barSrc.includes("fontSize: 11"), false);
  });

  it("RC15-7A-P2-03: switching zh_CN -> en/vi rejects stale Hanzi default labels while preserving custom names", () => {
    const staticData = makeSyntheticStaticData();
    const staleZhSnap = {
      year: 200, season: 0, lens: "sect_realms",
      provinces: staticData.provinces.map((p) => ({
        id: p.id, region_id: p.region, owner_sect_id: null, color_slot: defaultRegionSlot(p.region), metric_norm: 0.5, name: p.name,
      })),
      places: [], travelers: [], player_tile: null, abode_tile: null, outliner_items: [],
      sect_labels: { thien_xu: "天樞宗", tung_dao: "Tân Tùng Cung" },
      region_labels: { "1": "冷月林", r2: "Custom Valley" },
    };
    for (const loc of ["en", "vi"] as const) {
      const anchors = buildMapLabelAnchors(staticData, staleZhSnap, 1.55, loc);
      assert.equal(anchors.find((a) => a.id === "sect:thien_xu")?.text, "THIÊN XU TÔNG");
      assert.equal(anchors.find((a) => a.id === "sect:tung_dao")?.text, "TÂN TÙNG CUNG");
      assert.equal(anchors.find((a) => a.id === "region:r1")?.text, "Lãnh Nguyệt Lâm");
      assert.equal(anchors.find((a) => a.id === "region:r2")?.text, "Custom Valley");
    }
  });

  it("RC15-7A-P3-01: danger_beasts & trade_routes use full v1 analytical tint alphas (0.41..0.68), great_projects matches gold swatch, population uses legend_sparse_pop", () => {
    const mk = (metric_norm: number) => ({ id: 1, region_id: 1, owner_sect_id: null, color_slot: 0, metric_norm, name: "P1" });
    const tradeLow = resolveProvinceColor(mk(0.0), "trade_routes", false);
    const tradeHigh = resolveProvinceColor(mk(1.0), "trade_routes", false);
    assert.ok(Math.abs(tradeLow.alpha - 0.46 * 0.92) < 1e-6);
    assert.ok(Math.abs(tradeHigh.alpha - 0.74 * 0.92) < 1e-6);
    assert.notDeepEqual(tradeLow.rgb, tradeHigh.rgb);

    const dangerLow = resolveProvinceColor(mk(0.0), "danger_beasts", false);
    const dangerHigh = resolveProvinceColor(mk(1.0), "danger_beasts", false);
    assert.ok(Math.abs(dangerLow.alpha - 0.45 * 0.92) < 1e-6);
    assert.ok(Math.abs(dangerHigh.alpha - 0.72 * 0.92) < 1e-6);
    assert.notDeepEqual(dangerLow.rgb, dangerHigh.rgb);

    const gp = resolveProvinceColor(mk(0.95), "great_projects", false, new Set([1]));
    assert.ok(gp.rgb[0] > 0.75 && gp.rgb[1] > 0.55 && gp.rgb[2] < 0.40, "active GP tint should be warm gold");
    assert.equal(getActiveLensLegendSwatches("population")[0]?.key, "ui.map.lens.legend_sparse_pop");
  });

  it("RC15-7A-P3-02 & P3-03: stale hover reset, resetWorldEffects handle, MapContextMenu async guards, and clamped GLSL pow() bases", () => {
    const hoverEvents: unknown[] = [];
    const mapScene = new MapScene({ onProvinceHover: (ev) => hoverEvents.push(ev) });
    mapScene.dispose();
    assert.equal(mapScene.info().hoverProvinceId, 0);
    assert.equal(hoverEvents[hoverEvents.length - 1], null);

    const mapHostSrc = fs.readFileSync(path.join(WEB_SRC, "render/map/map_host.ts"), "utf8");
    assert.ok(mapHostSrc.includes("resetWorldEffects(): void;"));

    const menuSrc = fs.readFileSync(path.join(WEB_SRC, "ui/overlays/MapContextMenu.tsx"), "utf8");
    assert.ok(menuSrc.includes('window.addEventListener("pointercancel"'));
    assert.ok(menuSrc.includes('window.addEventListener("blur"'));
    assert.ok(menuSrc.includes("openSeqRef"));
    assert.ok(menuSrc.includes("mountedRef"));

    for (const src of [TERRAIN_FRAG, ESSENCE_WEAVE_VERT, ESSENCE_WEAVE_FRAG, MIST_FRAG, SPARKLE_FRAG, ELEM_ATLAS_FRAG, RING_FRAG]) {
      const re = /\bpow\s*\(([^;]+)\)/g;
      for (let m = re.exec(src); m !== null; m = re.exec(src)) {
        const arg = m[1] ?? "";
        const safe = arg.includes("max(") || arg.includes("0.055") || arg.includes("r1Safe") || arg.includes("r2Safe") || arg.includes("envSafe");
        assert.ok(safe, `unclamped pow() base in map shader: pow(${arg})`);
      }
    }
  });
});
