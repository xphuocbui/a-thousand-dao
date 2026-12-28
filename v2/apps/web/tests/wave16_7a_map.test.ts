/**
 * Wave 16 Sub-Lane 7A regression suite covering all 9 canonical 7A RCs
 * (`RC16-7A-P1-01..06`, `RC16-7A-P2-01..02`, `RC16-7A-P3-01`) and contracts
 * `IC-W16-M1-04`, `IC-W16-M4-03`, `IC-W16-M4-INT-02`.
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const EN_PO_PATH = path.join(REPO_ROOT, "assets/l10n/ui/en.po");
const VI_PO_PATH = path.join(REPO_ROOT, "assets/l10n/ui/vi.po");

const { WebGLHost } = await import("../src/render/webgl_host.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { borderKind } = await import("../src/render/map/map_border_lines.js");
const { buildBorderLookupMaps, resolveProvinceHolderId } = await import("../src/render/map/map_scene_helpers.js");
const { buildMapLabelAnchors } = await import("../src/render/map/map_labels.js");
const { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MapCameraController } = await import("../src/render/map/map_camera.js");
const { uploadPicture } = await import("../src/render/map/map_texture_upload.js");
const { MapProgressiveCache, resetPaperHiManifestCacheForTest } = await import("../src/render/map/map_progressive_cache.js");
const { SECT_EXT_PALETTE_CB, getActiveLensLegendSwatches, normalizeLensId } = await import("../src/render/map/map_palettes.js");
const { bindMapCanvasEvents } = await import("../src/render/map/map_input.js");
const { MapMarkerLayers } = await import("../src/render/map/map_markers.js");
const { MapScene } = await import("../src/render/map/map_scene.js");
const { fetchWithTimeout } = await import("../src/render/map/map_binary_data.js");
const { computeMapContextActions } = await import("../src/ui/overlays/map_context_actions.js");
const { TERRAIN_FRAG } = await import("../src/render/map/map_terrain_shader.js");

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

function makeFakeRenderer(opts: {
  onClearColor?: (color: THREE.Color) => void;
  onInitTexture?: (tex: THREE.Texture) => void;
  isContextLost?: () => boolean;
} = {}): THREE.WebGLRenderer {
  const size = new THREE.Vector2(1280, 720);
  let dpr = 1;
  return Object.create({
    info: { memory: { geometries: 0, textures: 0 }, render: { calls: 0, triangles: 0, points: 0, lines: 0 } },
    capabilities: { maxTextureSize: 4096 },
    renderLists: { dispose() {} },
    getContext() { return { isContextLost: () => opts.isContextLost?.() ?? false }; },
    initTexture(tex: THREE.Texture) { opts.onInitTexture?.(tex); },
    setPixelRatio(v: number) { dpr = v; },
    getPixelRatio() { return dpr; },
    setSize(w: number, h: number) { size.set(w, h); },
    getSize(out: THREE.Vector2) { return out.copy(size); },
    setClearColor(color: THREE.Color) { opts.onClearColor?.(color); },
    render() {},
    dispose() {},
  }) as THREE.WebGLRenderer;
}

function makeFakeTerrain(scope: InstanceType<typeof ResourceScope>): THREE.ShaderMaterial {
  return scope.createShaderMaterial({
    vertexShader: "void main() { gl_Position = vec4(0.0); }",
    fragmentShader: "void main() { gl_FragColor = vec4(1.0); }",
    uniforms: {},
  });
}

function parsePoMap(poPath: string): Map<string, string> {
  const out = new Map<string, string>();
  const text = fs.readFileSync(poPath, "utf8");
  const re = /msgid "([^"]+)"\nmsgstr "([^"]*)"/g;
  for (let m = re.exec(text); m !== null; m = re.exec(text)) {
    out.set(m[1] ?? "", m[2] ?? "");
  }
  return out;
}

async function flushMicrotasks(rounds = 8): Promise<void> {
  for (let i = 0; i < rounds; i += 1) await new Promise((r) => setTimeout(r, 0));
}

function makeContestedStaticData() {
  const idGrid = new Uint16Array(MAP_GRID_WIDTH * MAP_GRID_HEIGHT);
  const provinces = [
    { id: 10, key: "v10", region: 1, centre: [10, 10] as const, name: "P10", kind: "settlement" },
    { id: 11, key: "v11", region: 1, centre: [20, 10] as const, name: "P11", kind: "settlement" },
    { id: 20, key: "v20", region: 2, centre: [30, 10] as const, name: "P20", kind: "settlement" },
  ];
  const provinceById = new Map(provinces.map((p) => [p.id, p]));
  for (let y = 0; y < 20; y += 1) {
    for (let x = 0; x < 15; x += 1) idGrid[y * MAP_GRID_WIDTH + x] = 10;
    for (let x = 15; x < 25; x += 1) idGrid[y * MAP_GRID_WIDTH + x] = 11;
    for (let x = 25; x < 35; x += 1) idGrid[y * MAP_GRID_WIDTH + x] = 20;
  }
  return { idGrid, idRgba: new Uint8Array(0), coastDist: new Uint8Array(0), provinces, provinceById, borderLines: [] };
}

describe("Wave 16 7A mandatory P1 regressions", () => {
  it("RC16-7A-P1-01: owner_sect_id takes precedence over region_holder_id for borders and sect labels", () => {
    const staticData = makeContestedStaticData();
    const liveProvs = [
      { id: 10, region_id: 1, region_holder_id: "s1", owner_sect_id: "s1", color_slot: 1, metric_norm: 0.5, name: "P10" },
      { id: 11, region_id: 1, region_holder_id: "s1", owner_sect_id: "s2", color_slot: 2, metric_norm: 0.5, name: "P11" },
      { id: 20, region_id: 2, region_holder_id: "s2", owner_sect_id: "s2", color_slot: 2, metric_norm: 0.5, name: "P20" },
    ];
    assert.equal(resolveProvinceHolderId(liveProvs[1]!), "s2");
    assert.equal(resolveProvinceHolderId({ owner_sect_id: null, region_holder_id: "s1" }), "s1");

    const { regionByProv, slotByProv, holderByProv } = buildBorderLookupMaps(staticData.provinces, liveProvs);
    assert.equal(holderByProv.get(10), "s1");
    assert.equal(holderByProv.get(11), "s2");
    assert.equal(holderByProv.get(20), "s2");
    assert.equal(borderKind({ a: 10, b: 11, points: [0, 0, 1, 1] }, regionByProv, slotByProv, holderByProv), 2);
    assert.notEqual(borderKind({ a: 11, b: 20, points: [0, 0, 1, 1] }, regionByProv, slotByProv, holderByProv), 2);

    const anchors = buildMapLabelAnchors(
      staticData,
      {
        year: 200, season: 0, lens: "sect_realms",
        provinces: liveProvs, places: [], travelers: [], player_tile: null, abode_tile: null, outliner_items: [],
        sect_labels: { s1: "Alpha Sect", s2: "Beta Conquerors" },
      },
      1.55,
      "en",
    );
    assert.equal(anchors.find((a) => a.id === "sect:tung_dao")?.text, "BETA CONQUERORS");
  });

  it("RC16-7A-P1-02: double context loss resumes RAF, unmount/mount-throw clears loop & scene state, sRGB colors match", async () => {
    const origRaf = globalThis.requestAnimationFrame;
    const origCaf = globalThis.cancelAnimationFrame;
    let rafSeq = 0;
    globalThis.requestAnimationFrame = () => { rafSeq += 1; return rafSeq; };
    globalThis.cancelAnimationFrame = () => {};

    try {
      const target = makeEventTarget();
      const captured: { color: THREE.Color | null } = { color: null };
      const host = new WebGLHost(1280, 720, {
        canvas: makeMockCanvas(target),
        renderer: makeFakeRenderer({ onClearColor: (c) => { captured.color = c.clone(); } }),
      });

      const expectedClear = new THREE.Color().setRGB(42 / 255, 26 / 255, 18 / 255, THREE.SRGBColorSpace);
      assert.ok(captured.color !== null);
      assert.ok(Math.abs(captured.color.r - expectedClear.r) < 1e-4);
      assert.ok(Math.abs(captured.color.g - expectedClear.g) < 1e-4);
      assert.ok(Math.abs(captured.color.b - expectedClear.b) < 1e-4);
      assert.ok(Math.abs(captured.color.r - 42 / 255) > 0.05, "clear color must not pass sRGB tuple as linear");

      const sceneA = { mount() {}, update() {}, frame() {}, dispose() {} };
      const staticSceneB = { mount() {}, update() {}, frame() {}, dispose() {} };

      host.mountScene(sceneA);
      host.startLoop();
      target.emit("webglcontextlost", { preventDefault() {} });
      target.emit("webglcontextlost", { preventDefault() {} });
      assert.equal(host.isLoopRunning(), false);
      target.emit("webglcontextrestored", {});
      await flushMicrotasks(1);
      assert.equal(host.isLoopRunning(), true, "double context loss must preserve wasLoopRunning");

      host.unmountScene();
      assert.equal(host.isLoopRunning(), false, "unmountScene must stop RAF loop");

      host.mountScene(sceneA);
      host.startLoop();
      target.emit("webglcontextlost", { preventDefault() {} });
      host.mountScene(staticSceneB);
      target.emit("webglcontextrestored", {});
      await flushMicrotasks(1);
      assert.equal(host.isLoopRunning(), false, "static scene B must not inherit looping scene A state");

      const throwingScene = {
        mount() { throw new Error("boom"); },
        update() {}, frame() {}, dispose() {},
      };
      assert.throws(() => host.mountScene(throwingScene), /boom/);
      assert.equal(host.isActiveScene(throwingScene), false, "throwing mountScene must clear activeScene");
      assert.equal(host.stats().mounted, false);

      const markersSrc = fs.readFileSync(path.join(WEB_SRC, "render/map/map_markers.ts"), "utf8");
      assert.ok(markersSrc.includes("setRGB(200 / 255, 162 / 255, 88 / 255, THREE.SRGBColorSpace)"));
      host.dispose();
    } finally {
      globalThis.requestAnimationFrame = origRaf;
      globalThis.cancelAnimationFrame = origCaf;
    }
  });

  it("RC16-7A-P1-03: uploadPicture closes bitmap on initTexture throw; cache releases wedged slots & clears retryAtMs", async () => {
    const scope = new ResourceScope();
    const tex = scope.createTexture();
    let closed = 0;
    const origBmp = globalThis.ImageBitmap;
    class FakeBitmap {
      width = 16;
      height = 16;
      close() { closed += 1; }
    }
    Object.defineProperty(globalThis, "ImageBitmap", { value: FakeBitmap, configurable: true, writable: true });

    const origFetch = globalThis.fetch;
    const origCreateBmp = globalThis.createImageBitmap;
    resetPaperHiManifestCacheForTest();

    try {
      const bmp = new FakeBitmap() as ImageBitmap;
      const throwingRenderer = makeFakeRenderer({
        onInitTexture() { throw new Error("GL_OUT_OF_MEMORY"); },
      });
      const ok = uploadPicture(tex, bmp, throwingRenderer, scope);
      assert.equal(ok, false);
      assert.equal(closed, 1, "uploadPicture must close ImageBitmap when initTexture throws");
      assert.equal(tex.image, null);

      let cacheCloses = 0;
      globalThis.fetch = ((input: RequestInfo | URL) => {
        if (String(input).includes("manifest.json")) {
          return Promise.resolve(new Response(JSON.stringify(TEST_MANIFEST), { status: 200 }));
        }
        return Promise.resolve(new Response(new Uint8Array([1, 2, 3]), { status: 200 }));
      }) as typeof fetch;
      Object.defineProperty(globalThis, "createImageBitmap", {
        value: async () => new FakeBitmap() as ImageBitmap,
        configurable: true, writable: true,
      });

      const nearView = { centerTileX: 80, centerTileY: 80, pxPerTile: 32, viewportW: 1280, viewportH: 720 };
      const cacheThrowing = new MapProgressiveCache(scope, new THREE.Scene(), makeFakeTerrain(scope), throwingRenderer);
      cacheThrowing.setReducedMotion(true);
      cacheThrowing.updateCamera(nearView);
      await flushMicrotasks();
      cacheThrowing.updateCamera(nearView);
      await flushMicrotasks();
      assert.equal(cacheThrowing.stats().loading, 0, "failed initTexture must not wedge slot in loading");
      assert.equal(cacheThrowing.stats().paperActive, 0);
      assert.ok(closed >= 2, "failed cache upload must close its bitmap");

      const ctxLostRenderer = makeFakeRenderer({ isContextLost: () => true });
      const scope2 = new ResourceScope();
      const cacheLost = new MapProgressiveCache(scope2, new THREE.Scene(), makeFakeTerrain(scope2), ctxLostRenderer);
      cacheLost.setReducedMotion(true);
      cacheLost.updateCamera(nearView);
      await flushMicrotasks();
      cacheLost.updateCamera(nearView);
      await flushMicrotasks();
      assert.equal(cacheLost.stats().loading, 0, "context-lost upload must release slot immediately");
      const retryTs = ["1_1@1", "2_1@1", "1_2@1", "2_2@1"].map((k) => cacheLost.getRetryAtMs(k));
      assert.ok(retryTs.some((t) => t > 0), "context-lost upload must schedule retry backoff");
      cacheLost.clear();
      assert.ok(["1_1@1", "2_1@1", "1_2@1", "2_2@1"].every((k) => cacheLost.getRetryAtMs(k) === 0), "clear() must wipe retryAtMs");

      // Null-renderer path closes retained ImageBitmap on cache.clear() without waiting for scope.dispose().
      Object.defineProperty(globalThis, "createImageBitmap", {
        value: async () => {
          const b = new FakeBitmap();
          const origClose = b.close.bind(b);
          b.close = () => { cacheCloses += 1; origClose(); };
          return b as ImageBitmap;
        },
        configurable: true, writable: true,
      });
      const scope3 = new ResourceScope();
      const cacheNull = new MapProgressiveCache(scope3, new THREE.Scene(), makeFakeTerrain(scope3), null);
      cacheNull.setReducedMotion(true);
      cacheNull.updateCamera(nearView);
      await flushMicrotasks();
      cacheNull.updateCamera(nearView);
      await flushMicrotasks();
      assert.ok(cacheNull.stats().paperActive >= 1);
      cacheNull.clear();
      assert.ok(cacheCloses >= 1, "clear() must close retained bitmaps when renderer is null");

      scope.dispose();
      scope2.dispose();
      scope3.dispose();
    } finally {
      Object.defineProperty(globalThis, "ImageBitmap", { value: origBmp, configurable: true, writable: true });
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origCreateBmp;
      resetPaperHiManifestCacheForTest();
    }
  });

  it("RC16-7A-P1-04: normalizeLensId maps all v1 oracle lens aliases 1:1 with Rust host_views.rs", () => {
    assert.equal(normalizeLensId("titans_relics"), "great_projects");
    assert.equal(normalizeLensId("legacy_ruins"), "danger_beasts");
    assert.equal(normalizeLensId("market_auctions"), "trade_routes");
    assert.equal(normalizeLensId("live_dramas"), "calamity");
    assert.equal(normalizeLensId("density"), "qi_density");
    assert.equal(normalizeLensId("politics"), "sect_realms");
  });

  it("RC16-7A-P1-05: bindMapCanvasEvents blocks pointermove/contextmenu when blocked and suppresses RMB drag across popover dismiss", () => {
    const origWindow = globalThis.window;
    const origDoc = globalThis.document;
    const winMock = makeEventTarget();
    let dialogOpen = false;
    Object.defineProperty(globalThis, "window", { value: winMock, configurable: true, writable: true });
    Object.defineProperty(globalThis, "document", {
      value: {
        querySelector: () => (dialogOpen ? {} : null),
        querySelectorAll: () => (dialogOpen ? [{ matches: () => false }] : []),
      },
      configurable: true, writable: true,
    });
    try {
      const canvasTarget = makeEventTarget();
      const scope = new ResourceScope();
      const cam = new MapCameraController();
      cam.setViewport(1280, 720, true);
      let interactive = false;
      let hovers = 0;
      let menus = 0;
      let pans = 0;
      bindMapCanvasEvents(makeMockCanvas(canvasTarget), scope, {
        cameraCtrl: cam, pressedKeys: new Set<string>(),
        isInteractive: () => interactive,
        onUserMove: () => {}, onSyncCamera: () => { pans += 1; },
        onHoverAt: () => { hovers += 1; }, onClickAt: () => {},
        onContextMenu: () => { menus += 1; }, onLeave: () => {}, onResetView: () => {}, onZoomStep: () => {},
      });

      // Blocked by isInteractive=false
      canvasTarget.emit("pointermove", { clientX: 120, clientY: 120, pointerId: 1 });
      canvasTarget.emit("contextmenu", { clientX: 120, clientY: 120, preventDefault() {} });
      assert.equal(hovers, 0);
      assert.equal(menus, 0);

      // Blocked by [role="dialog"]
      interactive = true;
      dialogOpen = true;
      canvasTarget.emit("pointermove", { clientX: 120, clientY: 120, pointerId: 1 });
      canvasTarget.emit("contextmenu", { clientX: 120, clientY: 120, preventDefault() {} });
      assert.equal(hovers, 0);
      assert.equal(menus, 0);

      // Active drag aborts cleanly if isInteractive flips false mid-drag.
      dialogOpen = false;
      canvasTarget.emit("pointerdown", { button: 0, buttons: 1, clientX: 100, clientY: 100, pointerId: 2 });
      interactive = false;
      canvasTarget.emit("pointermove", { button: -1, buttons: 1, clientX: 200, clientY: 100, pointerId: 2 });
      assert.equal(pans, 0, "drag must abort when isInteractive becomes false");

      // Right-press while popover open -> drag 200px -> release -> contextmenu suppressed.
      interactive = true;
      dialogOpen = true;
      canvasTarget.emit("pointerdown", { button: 2, clientX: 100, clientY: 100, pointerId: 3 });
      dialogOpen = false;
      canvasTarget.emit("pointermove", { button: 2, clientX: 300, clientY: 100, pointerId: 3 });
      canvasTarget.emit("pointerup", { button: 2, clientX: 300, clientY: 100, pointerId: 3 });
      canvasTarget.emit("contextmenu", { clientX: 300, clientY: 100, preventDefault() {} });
      assert.equal(menus, 0, "RMB drag starting while popover open must still suppress contextmenu");

      scope.dispose();
    } finally {
      Object.defineProperty(globalThis, "window", { value: origWindow, configurable: true, writable: true });
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
    }
  });

  it("RC16-7A-P1-06 & P3-01: MapMarkerLayers normalizes/falls back __p1.webp portraits and guards A->B->A with portraitSeq", async () => {
    const origImage = globalThis.Image;
    const origDoc = globalThis.document;
    const requestedUrls: string[] = [];
    const deferred = new Map<string, Array<(ok: boolean) => void>>();

    class MockImage {
      onload: (() => void) | null = null;
      onerror: (() => void) | null = null;
      set src(url: string) {
        requestedUrls.push(url);
        let list = deferred.get(url);
        if (list === undefined) { list = []; deferred.set(url, list); }
        list.push((ok) => { if (ok) this.onload?.(); else this.onerror?.(); });
      }
    }
    Object.defineProperty(globalThis, "Image", { value: MockImage, configurable: true, writable: true });
    Object.defineProperty(globalThis, "document", {
      value: { createElement: () => ({ width: 0, height: 0, getContext: () => null }) },
      configurable: true, writable: true,
    });

    try {
      const scope = new ResourceScope();
      const markers = new MapMarkerLayers(scope, new THREE.Scene(), false);
      markers.setPlayerPortraitUrl("/assets/portraits/cast/doan_ngoc_hanh__p1.webp");
      assert.equal(requestedUrls.includes("/assets/portraits/cast/doan_ngoc_hanh.webp"), true);
      assert.equal(requestedUrls.includes("/assets/portraits/cast/doan_ngoc_hanh__p1.webp"), false);
      deferred.get("/assets/portraits/cast/doan_ngoc_hanh.webp")?.shift()?.(true);
      await flushMicrotasks(2);

      // Non-cast __p1.webp retry fallback
      markers.setPlayerPortraitUrl("/assets/custom/npc_x__p1.webp");
      deferred.get("/assets/custom/npc_x__p1.webp")?.shift()?.(false);
      await flushMicrotasks(2);
      assert.equal(requestedUrls.includes("/assets/custom/npc_x.webp"), true);
      deferred.get("/assets/custom/npc_x.webp")?.shift()?.(true);
      await flushMicrotasks(2);

      // Verify monotonic portraitSeq prevents stale A response overwriting B -> A2
      let readyCount = 0;
      const scope2 = new ResourceScope();
      const markers2 = new MapMarkerLayers(scope2, new THREE.Scene(), false, () => { readyCount += 1; });
      const before = readyCount;
      markers2.setPlayerPortraitUrl("/assets/portraits/cast/a.webp");
      markers2.setPlayerPortraitUrl("/assets/portraits/cast/b.webp");
      markers2.setPlayerPortraitUrl("/assets/portraits/cast/a.webp");
      // Resolve stale first A request; must be ignored!
      deferred.get("/assets/portraits/cast/a.webp")?.shift()?.(true);
      await flushMicrotasks(2);
      assert.equal(readyCount, before, "stale portrait load must be ignored by portraitSeq");
      // Resolve latest A request; must apply!
      deferred.get("/assets/portraits/cast/a.webp")?.shift()?.(true);
      await flushMicrotasks(2);
      assert.equal(readyCount, before + 1);

      scope.dispose();
      scope2.dispose();
    } finally {
      Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
    }
  });
});

describe("Wave 16 7A P2 & P3 regressions", () => {
  it("RC16-7A-P2-01: resetWorldEffects/setSnapshot(null) clear selection, lens tokens bound, fetchWithTimeout aborts", async () => {
    const mapScene = new MapScene();
    mapScene.setSelectedProvince(42);
    assert.equal(mapScene.info().selectedProvinceId, 42);
    mapScene.resetWorldEffects();
    assert.equal(mapScene.info().selectedProvinceId, 0);

    mapScene.setSelectedProvince(77);
    mapScene.setSnapshot(null);
    assert.equal(mapScene.info().selectedProvinceId, 0);

    // IC-W16-M4-INT-02 semantic lens tokens
    assert.equal(getActiveLensLegendSwatches("qi_density")[1]?.swatchVar, "var(--ttd-lens-rich-qi, var(--ttd-jade))");
    assert.equal(getActiveLensLegendSwatches("population")[1]?.swatchVar, "var(--ttd-lens-pop-high, var(--ttd-cinnabar-light))");
    assert.equal(getActiveLensLegendSwatches("trade_routes").find((s) => s.id === "hub")?.swatchVar, "var(--ttd-lens-trade-hub, var(--ttd-brass-bright))");
    assert.equal(getActiveLensLegendSwatches("diplomatic")[0]?.swatchVar, "var(--ttd-lens-war, var(--ttd-cinnabar))");
    assert.equal(getActiveLensLegendSwatches("diplomatic")[1]?.swatchVar, "var(--ttd-lens-feud, var(--ttd-amber-wood))");
    assert.equal(getActiveLensLegendSwatches("diplomatic")[2]?.swatchVar, "var(--ttd-lens-ally, var(--ttd-jade))");

    const origFetch = globalThis.fetch;
    try {
      let aborted = false;
      globalThis.fetch = ((_url: RequestInfo | URL, init?: RequestInit) =>
        new Promise<Response>((_resolve, reject) => {
          init?.signal?.addEventListener("abort", () => {
            aborted = true;
            const err = new Error("Timeout abort");
            err.name = "AbortError";
            reject(err);
          });
        })) as typeof fetch;
      await assert.rejects(() => fetchWithTimeout("/assets/map/test.bin", 15), /abort/i);
      assert.equal(aborted, true);
    } finally {
      globalThis.fetch = origFetch;
    }
  });

  it("RC16-7A-P2-02: dynamic has_teleport_array takes precedence and MapContextMenu guards repick/revision/ArrowUp", () => {
    const dynamicTrue = computeMapContextActions({
      subject: "l999",
      ctx: { placeId: "l999", placeKind: "city", place: { id: 999, kind: "city", has_teleport_array: true } },
      provinceSeatId: "",
      observerModeActive: false,
      playerLocationId: "l30",
      playerAbodePlaceId: null,
      playerHasBlinkMark: false,
    });
    assert.equal(dynamicTrue.showTeleportRow, true);
    assert.equal(dynamicTrue.canTeleport, true);

    const dynamicFalse = computeMapContextActions({
      subject: "l32",
      ctx: { placeId: "l32", placeKind: "city", place: { id: 32, kind: "city", has_teleport_array: false } },
      provinceSeatId: "",
      observerModeActive: false,
      playerLocationId: "l30",
      playerAbodePlaceId: null,
      playerHasBlinkMark: false,
    });
    assert.equal(dynamicFalse.showTeleportRow, false);
    assert.equal(dynamicFalse.canTeleport, false);

    const menuSrc = fs.readFileSync(path.join(WEB_SRC, "ui/overlays/MapContextMenu.tsx"), "utf8");
    assert.ok(menuSrc.includes("sim.revision"));
    assert.ok(menuSrc.includes("prevOpenKeyRef.current !== openKey"));
    assert.ok(menuSrc.includes("curIdx < 0 ? buttons.length - 1"));
  });

  it("RC16-7A-P3-01: clean GLSL comments, SECT_EXT_PALETTE_CB[0] parity, dead export removed, PO fallbacks aligned", () => {
    assert.equal(/\brgb\s*\(/.test(TERRAIN_FRAG), false, "map_terrain_shader.ts must have 0 rgb(...) matches");
    assert.deepEqual(SECT_EXT_PALETTE_CB[0], [0.118, 0.118, 0.941]);

    const geomSrc = fs.readFileSync(path.join(WEB_SRC, "render/map/map_geometry.ts"), "utf8");
    assert.equal(geomSrc.includes("createMarkerQuadGeometry"), false);

    const enPo = parsePoMap(EN_PO_PATH);
    const viPo = parsePoMap(VI_PO_PATH);
    const barSrc = fs.readFileSync(path.join(WEB_SRC, "ui/hud/MapBottomBar.tsx"), "utf8");
    assert.ok(barSrc.includes(enPo.get("ui.map.zoom_out_or_the_wheel") ?? "__MISSING__"));
    assert.ok(barSrc.includes(viPo.get("ui.map.zoom_out_or_the_wheel") ?? "__MISSING__"));
    assert.ok(barSrc.includes(enPo.get("ui.map.continent_view") ?? "__MISSING__"));
    assert.ok(barSrc.includes(viPo.get("ui.map.continent_view") ?? "__MISSING__"));
    assert.ok(barSrc.includes(viPo.get("ui.map.region_view") ?? "__MISSING__"));

    const popoverSrc = fs.readFileSync(path.join(WEB_SRC, "ui/hud/MapLensPopover.tsx"), "utf8");
    assert.ok(popoverSrc.includes('localized(l10n, locale, `ui.map.lens.${opt.id}.hint`, opt.hint'), "MapLensPopover must bind localized lens hints");
    assert.ok(popoverSrc.includes(viPo.get("ui.map.lens.diplomatic.hint") ?? "__MISSING__"));

    const menuSrc = fs.readFileSync(path.join(WEB_SRC, "ui/overlays/MapContextMenu.tsx"), "utf8");
    assert.ok(menuSrc.includes(`"${enPo.get("ui.map.travel_here")}"`));
    assert.ok(menuSrc.includes(`"${viPo.get("ui.map.travel_here")}"`));
  });
});
