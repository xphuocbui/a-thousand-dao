/**
 * Wave 14 Sub-Lane 7A regression suite covering ALL 9 mandatory P1 root causes plus P2/P3
 * invariants (`RC7A-P1-01..09`, `RC7A-P2-01..09`, `RC7A-P3-01..08`, `IC-W14-M4-INT-01/02/04`).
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
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) {
          return nextResolve(pathToFileURL(candidate).href, context);
        }
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_SRC = path.resolve(HERE, "../src");
const EN_PO_PATH = path.resolve(HERE, "../../../../assets/l10n/ui/en.po");
const VI_PO_PATH = path.resolve(HERE, "../../../../assets/l10n/ui/vi.po");
const MANIFEST_PATH = path.resolve(HERE, "../../../../assets/map/paper_hi/manifest.json");

const { GROUND_MARK_FRAG } = await import("../src/render/map/map_shaders.js");
const {
  MAX_HALF_RES_CHUNKS,
  PAPER_HI_BUDGET_BYTES,
  paperChunkFadeFrom,
  selectPaperChunks,
} = await import("../src/render/map/map_paper_chunks.js");
const {
  MapProgressiveCache,
  PAPER_HI_FETCH_TIMEOUT_MS,
  PAPER_HI_RETRY_MS,
  resetPaperHiManifestCacheForTest,
} = await import("../src/render/map/map_progressive_cache.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const {
  MAP_LENSES,
  getActiveLensLegendSwatches,
  resolveProvinceColor,
} = await import("../src/render/map/map_palettes.js");
const { buildMapContextMenuEvent } = await import("../src/render/map/map_scene_helpers.js");
const {
  computeMapContextActions,
  hasBlinkMarkCapability,
} = await import("../src/ui/overlays/map_context_actions.js");
const { createMapLoopCoordinator } = await import("../src/render/map/map_host.js");
const { MapScene } = await import("../src/render/map/map_scene.js");
const { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MapCameraController } = await import("../src/render/map/map_camera.js");
const { bindMapCanvasEvents } = await import("../src/render/map/map_input.js");
const { buildMapLabelAnchors, defaultRegionSlot } = await import("../src/render/map/map_labels.js");
const { borderKind } = await import("../src/render/map/map_border_lines.js");
const { MapAliveAccents } = await import("../src/render/map/map_alive_accents.js");

const TEST_MANIFEST = { chunk_tiles: 40, px_per_tile: 48, pad: 24, cols: 14, rows: 9 };

function parsePoMap(filePath: string): Map<string, string> {
  const txt = fs.readFileSync(filePath, "utf8");
  const map = new Map<string, string>();
  const re = /msgid "([^"]+)"\nmsgstr "([^"]*)"/g;
  for (let m = re.exec(txt); m !== null; m = re.exec(txt)) {
    if (m[1] !== undefined && m[2] !== undefined) map.set(m[1], m[2]);
  }
  return map;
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
    emit(type: string, ev: Record<string, unknown>) {
      for (const fn of listeners.get(type) ?? []) fn(ev);
    },
  };
}

function makeMockCanvas(target = makeEventTarget()): HTMLCanvasElement {
  return Object.create({
    tagName: "CANVAS",
    addEventListener: target.addEventListener,
    removeEventListener: target.removeEventListener,
    getBoundingClientRect: () => ({ left: 0, top: 0, right: 1280, bottom: 720, width: 1280, height: 720 }),
  }) as HTMLCanvasElement;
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

describe("Wave 14 7A mandatory P1 regressions", () => {
  it("RC7A-P1-01: ground_mark_frag_hoists_fwidth_above_discard_and_branches", () => {
    const stripped = GROUND_MARK_FRAG.replace(/\/\/[^\n]*/g, "");
    const mainIdx = stripped.indexOf("void main()");
    assert.ok(mainIdx >= 0);
    assert.equal(/\b(fwidth|dFdx|dFdy)\s*\(/.test(stripped.slice(0, mainIdx)), false);
    const body = stripped.slice(mainIdx);
    const firstDiscard = body.indexOf("discard;");
    assert.ok(firstDiscard > 0);
    const fwidthRe = /\bfwidth\s*\(/g;
    let found = 0;
    for (let m = fwidthRe.exec(body); m !== null; m = fwidthRe.exec(body)) {
      found += 1;
      assert.ok(m.index < firstDiscard, "every fwidth() call must precede first discard");
      let depth = 0;
      for (let i = 0; i < m.index; i += 1) {
        if (body[i] === "{") depth += 1;
        else if (body[i] === "}") depth -= 1;
      }
      assert.equal(depth, 1, "every fwidth() call must be at top-level brace depth 1 in main()");
    }
    assert.ok(found >= 1);
  });

  it("RC7A-P1-02: paper_hi_timeout_releases_slot_and_schedules_retry", async () => {
    const origFetch = globalThis.fetch;
    const origSetTimeout = globalThis.setTimeout;
    const origPerfNow = performance.now.bind(performance);
    resetPaperHiManifestCacheForTest();
    let fakeNow = 10_000;
    const scheduled: Array<() => void> = [];
    let chunkFetches = 0;

    try {
      performance.now = () => fakeNow;
      globalThis.setTimeout = ((fn: TimerHandler, delay?: number) => {
        if (typeof fn === "function" && delay === PAPER_HI_FETCH_TIMEOUT_MS) {
          scheduled.push(fn as () => void);
          const dummy = origSetTimeout(() => {}, 0);
          clearTimeout(dummy);
          return dummy;
        }
        return origSetTimeout(fn, delay);
      }) as typeof setTimeout;

      globalThis.fetch = ((input: RequestInfo | URL, init?: RequestInit): Promise<Response> => {
        if (String(input).includes("manifest.json")) {
          return Promise.resolve(new Response(JSON.stringify(TEST_MANIFEST), { status: 200 }));
        }
        chunkFetches += 1;
        return new Promise<Response>((_resolve, reject) => {
          init?.signal?.addEventListener("abort", () => {
            const err = new Error("Timeout");
            err.name = "AbortError";
            reject(err);
          });
        });
      }) as typeof fetch;

      const scope = new ResourceScope();
      const cache = new MapProgressiveCache(scope, new THREE.Scene(), makeFakeTerrain(scope), null);
      const view = { centerTileX: 20, centerTileY: 20, pxPerTile: 40, viewportW: 320, viewportH: 240 };
      cache.updateCamera(view);
      await flushMicrotasks();
      cache.updateCamera(view);
      assert.equal(chunkFetches, 1);
      assert.equal(cache.stats().loading, 1);
      assert.equal(cache.getSlotState("0_0@1"), "loading");
      assert.ok(scheduled.length >= 1);

      scheduled[scheduled.length - 1]?.();
      await flushMicrotasks();
      assert.equal(cache.stats().loading, 0);
      assert.equal(cache.stats().paperBytes, 0);
      assert.equal(cache.getSlotState("0_0@1"), "empty");
      assert.ok(cache.getRetryAtMs("0_0@1") >= fakeNow + PAPER_HI_RETRY_MS);

      cache.updateCamera(view);
      assert.equal(chunkFetches, 1);
      fakeNow += PAPER_HI_RETRY_MS + 10;
      cache.updateCamera(view);
      assert.equal(chunkFetches, 2);
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.setTimeout = origSetTimeout;
      performance.now = origPerfNow;
      resetPaperHiManifestCacheForTest();
    }
  });

  it("RC7A-P1-03: paper_hi_stale_opposite_scale_does_not_evict_ready_target", async () => {
    const origFetch = globalThis.fetch;
    const origBitmap = globalThis.createImageBitmap;
    resetPaperHiManifestCacheForTest();
    const halfHolder: { fn: ((r: Response) => void) | null } = { fn: null };
    const fullHolder: { fn: ((r: Response) => void) | null } = { fn: null };
    let closedBitmaps = 0;
    let calls = 0;

    try {
      globalThis.fetch = ((input: RequestInfo | URL): Promise<Response> => {
        if (String(input).includes("manifest.json")) {
          return Promise.resolve(new Response(JSON.stringify(TEST_MANIFEST), { status: 200 }));
        }
        calls += 1;
        return new Promise<Response>((resolve) => {
          if (calls === 1) halfHolder.fn = resolve;
          else fullHolder.fn = resolve;
        });
      }) as typeof fetch;
      Object.defineProperty(globalThis, "createImageBitmap", {
        value: async () => makeFakeBitmap(() => { closedBitmaps += 1; }),
        configurable: true,
        writable: true,
      });

      const scope = new ResourceScope();
      const cache = new MapProgressiveCache(scope, new THREE.Scene(), makeFakeTerrain(scope), null);
      const halfView = { centerTileX: 20, centerTileY: 20, pxPerTile: 16, viewportW: 320, viewportH: 240 };
      const fullView = { centerTileX: 20, centerTileY: 20, pxPerTile: 40, viewportW: 320, viewportH: 240 };
      cache.updateCamera(halfView);
      await flushMicrotasks();
      cache.updateCamera(halfView);
      cache.updateCamera(fullView);

      fullHolder.fn?.(new Response(new Uint8Array([1, 2]), { status: 200 }));
      await flushMicrotasks();
      assert.equal(cache.getSlotState("0_0@1"), "ready");

      halfHolder.fn?.(new Response(new Uint8Array([3, 4]), { status: 200 }));
      await flushMicrotasks();
      assert.equal(cache.getSlotState("0_0@1"), "ready");
      assert.equal(cache.getSlotState("0_0@0.5"), "empty");
      assert.ok(closedBitmaps >= 1);
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origBitmap;
      resetPaperHiManifestCacheForTest();
    }
  });

  it("RC7A-P1-04: lens_legend_swatches_match_en_po_semantics", () => {
    const enPo = parsePoMap(EN_PO_PATH);
    const viPo = parsePoMap(VI_PO_PATH);
    for (const lens of MAP_LENSES) {
      for (const sw of getActiveLensLegendSwatches(lens)) {
        assert.ok((enPo.get(sw.key) ?? "").length > 0, `en.po missing ${sw.key}`);
        assert.ok((viPo.get(sw.key) ?? "").length > 0, `vi.po missing ${sw.key}`);
      }
    }
    assert.deepEqual(getActiveLensLegendSwatches("geography").map((s) => enPo.get(s.key)), ["Lowlands", "Highlands", "Rivers & Coast"]);
    assert.deepEqual(getActiveLensLegendSwatches("calamity").map((s) => enPo.get(s.key)), ["Calm Era", "Calamity Scarred", "Active Calamity"]);
    assert.deepEqual(getActiveLensLegendSwatches("diplomatic").map((s) => enPo.get(s.key)), ["At War", "Feud", "Pact / Ally", "Neutral"]);
  });

  it("RC7A-P1-05: traveler_right_click_pins_person_and_never_hijacks_remote_place_or_claim_abode", () => {
    const ev = buildMapContextMenuEvent(
      {
        provinceId: 5, tileX: 100.4, tileY: 80.2, place: null,
        traveler: {
          tile: [100, 80], count: 1, has_watched: false,
          sample_person_id: "p777", sample_name: "Wanderer Han",
          lead_realm_tier: 2, place_id: 42, route_tiles: [],
        },
      },
      200, 200, 200, 200, "Province 5", undefined,
    );
    assert.equal(ev.placeId, "");
    const actions = computeMapContextActions({
      subject: ev.provinceId, ctx: ev, provinceSeatId: "", observerModeActive: false,
      playerLocationId: "l10", playerAbodePlaceId: null, playerHasBlinkMark: true,
    });
    assert.equal(actions.clickedPlaceId, "");
    assert.equal(actions.pinId, "p777");
    assert.equal(actions.canTravel, false);

    const unknownKind = computeMapContextActions({
      subject: "l42", ctx: { provinceId: "v5", placeId: "l42", placeKind: "", tile: [100, 80] },
      provinceSeatId: "", observerModeActive: false, playerLocationId: "l10",
      playerAbodePlaceId: null, playerHasBlinkMark: false,
    });
    assert.equal(unknownKind.canClaimAbode, false);
  });

  it("RC7A-P1-06: map_host_loop_controls_do_not_hijack_non_map_scene", () => {
    const mapScene = new MapScene();
    let active: unknown = {};
    let running = true;
    let renders = 0;
    const coord = createMapLoopCoordinator(
      {
        isActiveScene: (s) => active === s,
        startLoop: () => { running = true; },
        stopLoop: () => { running = false; },
        isLoopRunning: () => running,
        requestRender: () => { renders += 1; },
        mountScene: (s) => { active = s; },
      },
      () => mapScene,
      false,
    );
    coord.setReducedMotion(true);
    coord.setLoopPaused(false);
    coord.requestDirtyRender();
    assert.equal(running, true);
    assert.equal(renders, 0);

    coord.mountMap();
    assert.equal(active, mapScene);
    assert.equal(running, false);
    assert.equal(renders, 1);

    coord.setReducedMotion(false);
    assert.equal(running, true);
    coord.setLoopPaused(true);
    coord.mountMap();
    assert.equal(running, false);
  });

  it("RC7A-P1-07: reduced_motion_arrow_keys_start_and_stop_raf_cleanly", () => {
    const winMock = makeEventTarget();
    const origWindow = globalThis.window;
    Object.defineProperty(globalThis, "window", { value: winMock, configurable: true, writable: true });
    try {
      const scope = new ResourceScope();
      let loopRunning = false;
      let coordRef: ReturnType<typeof createMapLoopCoordinator> | null = null;
      const mapScene = new MapScene({ onLoopDemandChanged: () => coordRef?.syncLoopState(false) });
      coordRef = createMapLoopCoordinator(
        {
          isActiveScene: (s) => s === mapScene,
          startLoop: () => { loopRunning = true; },
          stopLoop: () => { loopRunning = false; },
          isLoopRunning: () => loopRunning,
          requestRender: () => {},
          mountScene: () => {},
        },
        () => mapScene,
        false,
      );
      mapScene.bindCanvasEvents(makeMockCanvas(), scope);
      coordRef.setReducedMotion(true);
      assert.equal(loopRunning, false);

      const mkKey = (key: string) => ({
        key, code: key, shiftKey: false, ctrlKey: false, metaKey: false, altKey: false,
        defaultPrevented: false, target: null, preventDefault() {},
      });
      winMock.emit("keydown", mkKey("ArrowRight"));
      assert.equal(loopRunning, true);
      winMock.emit("keyup", mkKey("ArrowRight"));
      assert.equal(loopRunning, false);
      winMock.emit("keydown", mkKey("ArrowUp"));
      assert.equal(loopRunning, true);
      winMock.emit("blur", {});
      assert.equal(loopRunning, false);
      scope.dispose();
    } finally {
      Object.defineProperty(globalThis, "window", { value: origWindow, configurable: true, writable: true });
    }
  });

  it("RC7A-P1-08: paper_hi_chunk_snaps_full_opacity_under_reduced_motion", async () => {
    const origFetch = globalThis.fetch;
    const origBitmap = globalThis.createImageBitmap;
    resetPaperHiManifestCacheForTest();
    try {
      globalThis.fetch = (async (input: RequestInfo | URL): Promise<Response> =>
        String(input).includes("manifest.json")
          ? new Response(JSON.stringify(TEST_MANIFEST), { status: 200 })
          : new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 })) as typeof fetch;
      Object.defineProperty(globalThis, "createImageBitmap", {
        value: async () => makeFakeBitmap(),
        configurable: true,
        writable: true,
      });

      const scope = new ResourceScope();
      const cache = new MapProgressiveCache(scope, new THREE.Scene(), makeFakeTerrain(scope), null);
      cache.setReducedMotion(true);
      const view = { centerTileX: 20, centerTileY: 20, pxPerTile: 40, viewportW: 320, viewportH: 240 };
      cache.updateCamera(view);
      await flushMicrotasks();
      cache.updateCamera(view);
      await flushMicrotasks();
      cache.updateCamera(view);

      const snap = cache.getSlotSnapshot("0_0@1");
      assert.ok(snap !== null && snap.state === "ready");
      assert.equal(snap.readyAtMs, 0);
      assert.ok(snap.landAlpha > 0.5);
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origBitmap;
      resetPaperHiManifestCacheForTest();
    }
  });

  it("RC7A-P1-09: map_labels_render_hanzi_in_zh_cn_even_with_han_viet_snapshot_labels", () => {
    const staticData = makeSyntheticStaticData();
    const baseSnap = {
      year: 200, season: 0, lens: "sect_realms",
      provinces: staticData.provinces.map((p) => ({
        id: p.id, region_id: p.region, owner_sect_id: null, color_slot: defaultRegionSlot(p.region), metric_norm: 0.5, name: p.name,
      })),
      places: [], travelers: [], player_tile: null, abode_tile: null, outliner_items: [],
      sect_labels: { thien_xu: "Thiên Xu Tông", tung_dao: "太初仙宮" },
      region_labels: { "1": "Lãnh Nguyệt Lâm", r2: "玄霜雪角" },
    };
    const anchors = buildMapLabelAnchors(staticData, baseSnap, 1.55, "zh_CN");
    assert.equal(anchors.find((a) => a.id === "sect:thien_xu")?.text, "天樞宗");
    assert.equal(anchors.find((a) => a.id === "sect:tung_dao")?.text, "太初仙宮");
    assert.equal(anchors.find((a) => a.id === "region:r1")?.text, "冷月林");
    assert.equal(anchors.find((a) => a.id === "region:r2")?.text, "玄霜雪角");
  });
});

describe("Wave 14 7A P2/P3 & hygiene invariants", () => {
  it("RC7A-P2-03, P2-04 & P3-08: RMB drag crosses pointerleave, Shift+0 never resets camera, deltaY=0 wheel ignored", () => {
    const winMock = makeEventTarget();
    const origWindow = globalThis.window;
    Object.defineProperty(globalThis, "window", { value: winMock, configurable: true, writable: true });
    try {
      const canvasTarget = makeEventTarget();
      const scope = new ResourceScope();
      const cam = new MapCameraController();
      cam.setViewport(1280, 720, true);
      cam.focusTile(200, 150, 12);
      let resets = 0;
      let contextOpens = 0;
      let syncs = 0;
      bindMapCanvasEvents(makeMockCanvas(canvasTarget), scope, {
        cameraCtrl: cam, pressedKeys: new Set<string>(),
        onUserMove: () => {}, onSyncCamera: () => { syncs += 1; }, onHoverAt: () => {}, onClickAt: () => {},
        onContextMenu: () => { contextOpens += 1; }, onLeave: () => {},
        onResetView: () => { resets += 1; }, onZoomStep: () => {},
      });

      canvasTarget.emit("pointerdown", { button: 2, clientX: 100, clientY: 100, pointerId: 1 });
      canvasTarget.emit("pointerleave", {});
      winMock.emit("pointermove", { button: 2, clientX: 160, clientY: 100, pointerId: 1 });
      winMock.emit("pointerup", { button: 2, clientX: 160, clientY: 100, pointerId: 1 });
      canvasTarget.emit("contextmenu", { clientX: 160, clientY: 100, preventDefault() {} });
      assert.equal(contextOpens, 0);

      winMock.emit("keydown", {
        key: "0", code: "Digit0", shiftKey: true, ctrlKey: false, metaKey: false, altKey: false,
        defaultPrevented: false, target: null, preventDefault() {},
      });
      assert.equal(resets, 0);

      const zoomBefore = cam.snapshot().pxPerTile;
      canvasTarget.emit("wheel", { deltaY: 0, clientX: 400, clientY: 300, preventDefault() {} });
      assert.equal(cam.snapshot().pxPerTile, zoomBefore);
      assert.equal(syncs, 0);
      scope.dispose();
    } finally {
      Object.defineProperty(globalThis, "window", { value: origWindow, configurable: true, writable: true });
    }
  });

  it("RC7A-P2-07, P2-09, P3-01, P3-05, P3-06, P3-07 & P3-08: calamity hues, intra-region borders, ultrawide cap, Cap 21, fallbacks & ripple reset", () => {
    const mkProv = (metric_norm: number) => ({ id: 1, region_id: 1, owner_sect_id: null, color_slot: 0, metric_norm, name: "P1" });
    const scarred = resolveProvinceColor(mkProv(0.45), "calamity", false).rgb;
    const active = resolveProvinceColor(mkProv(0.55), "calamity", false).rgb;
    assert.ok(scarred[2] > scarred[0] * 0.9 && active[0] > active[2] * 2.0);

    assert.equal(borderKind({ a: 1, b: 2, points: [0, 0, 10, 0] }, new Map([[1, 5], [2, 5]]), new Map([[1, 1], [2, 1]]), new Map([[1, "s1"], [2, "s2"]])), 2);

    const manifest = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8")) as {
      chunk_tiles: number; px_per_tile: number; pad: number; cols: number; rows: number;
    };
    const halfChunkBytes = 984 * 984 * 4;
    for (const [w, h] of [[3440, 1440], [5120, 1440], [3840, 2160]] as const) {
      const probe = { centerTileX: 270, centerTileY: 180, pxPerTile: 1, viewportW: w, viewportH: h };
      const fadeFrom = paperChunkFadeFrom(probe);
      const chunks = selectPaperChunks(manifest, { ...probe, pxPerTile: fadeFrom }, 30);
      assert.ok(chunks.length <= MAX_HALF_RES_CHUNKS);
      assert.ok(chunks.length * halfChunkBytes <= PAPER_HI_BUDGET_BYTES);
    }

    assert.equal(hasBlinkMarkCapability({ capabilities: [21], open_nodes: [] }), true);
    assert.equal(hasBlinkMarkCapability({ capabilities: [1, 2], open_nodes: [5365] }), false);
    assert.equal(hasBlinkMarkCapability({ capabilities: [], open_nodes: [5365] }), true);

    const ocean = computeMapContextActions({
      subject: "", ctx: { provinceId: "", placeId: "", tile: [5, 5] }, provinceSeatId: "",
      observerModeActive: false, playerLocationId: null, playerAbodePlaceId: null, playerHasBlinkMark: false,
    });
    assert.equal(ocean.showTileDetails, false);
    const fbProv = computeMapContextActions({
      subject: "v42", ctx: { provinceId: "", placeId: "", sectId: "" }, provinceSeatId: "",
      observerModeActive: false, playerLocationId: null, playerAbodePlaceId: null, playerHasBlinkMark: false,
    });
    assert.equal(fbProv.provinceId, "v42");

    assert.ok(resolveProvinceColor(mkProv(0.8), "great_projects", false, new Set<number>()).alpha < 0.15);
    assert.ok(resolveProvinceColor(mkProv(0.1), "great_projects", false, new Set([1])).alpha > 0.5);

    const scope = new ResourceScope();
    const accents = new MapAliveAccents(scope, new THREE.Scene());
    accents.syncWorldState([], [50, 50], 2);
    accents.resetWorldEffects();
    accents.syncWorldState([], [120, 90], 0);
    assert.equal(accents.getActiveRippleCount(), 0);
    scope.dispose();
  });

  it("RC7A-P2-02, P2-05, P2-06, P2-08, P3-02, P3-04 & IC-W14-M4-INT-02: static hygiene, .po sync & contract surfaces", () => {
    const enPo = parsePoMap(EN_PO_PATH);
    const viPo = parsePoMap(VI_PO_PATH);
    const pendingWave25PoKeys = new Set([
      "ui.map.lens.group_grand_sim", "ui.map.lens.group_regional", "ui.map.lens.active_legend",
      "ui.map.context.travel_tip", "ui.map.context.blink_tip", "ui.map.context.teleport_tip",
      "ui.map.context.tile_tip", "ui.map.context.inspect_tip", "ui.map.context.tag_market",
      "ui.map.context.market_tip", "ui.map.context.tag_person", "ui.map.context.traveler_tip",
      "ui.map.context.watch_traveler_tip", "ui.map.context.tag_sect", "ui.map.context.sect_tip",
      "ui.map.context.places_tip", "ui.map.context.abode_tip", "ui.map.context.watch_tip",
      "ui.map.context.pin_tip",
    ]);
    for (const rel of ["render/map/map_palettes.ts", "ui/hud/MapBottomBar.tsx", "ui/hud/MapLensPopover.tsx", "ui/overlays/MapContextMenu.tsx"]) {
      const txt = fs.readFileSync(path.join(WEB_SRC, rel), "utf8");
      const re = /"(ui\.map\.[a-z0-9_.]+)"/g;
      for (let m = re.exec(txt); m !== null; m = re.exec(txt)) {
        if (m[1] === undefined) continue;
        if (pendingWave25PoKeys.has(m[1])) {
          assert.ok(txt.includes(`"${m[1]}", "`), `${rel} inline-fallback key '${m[1]}' must carry non-empty fallback text`);
          continue;
        }
        assert.ok(enPo.has(m[1]), `${rel} key '${m[1]}' missing from en.po`);
        assert.ok(viPo.has(m[1]), `${rel} key '${m[1]}' missing from vi.po`);
      }
    }

    const popoverSrc = fs.readFileSync(path.join(WEB_SRC, "ui/hud/MapLensPopover.tsx"), "utf8");
    assert.ok(popoverSrc.includes('aria-modal="true"'));
    assert.ok(popoverSrc.includes("MAP_BOTTOM_SAFE_MARGIN_PX"));

    const menuSrc = fs.readFileSync(path.join(WEB_SRC, "ui/overlays/MapContextMenu.tsx"), "utf8");
    assert.ok(menuSrc.includes("formatUserCommandError("));
    assert.ok(menuSrc.includes("new ResizeObserver("));

    const hostSrc = fs.readFileSync(path.join(WEB_SRC, "render/webgl_host.ts"), "utf8");
    assert.ok(hostSrc.includes("isActiveScene(scene: ManagedScene): boolean"));
    assert.ok(hostSrc.includes("private loopRunning = false;"));

    const rawColorFnRe = new RegExp("\\b(?:rgba?|hsla?)\\s*\\(", "i");
    for (const rel of [
      "render/webgl_host.ts", "render/map/map_palettes.ts", "render/map/map_marker_art.ts",
      "render/map/map_assets.ts", "render/map/map_markers.ts", "ui/hud/MapLensPopover.tsx",
    ]) {
      const txt = fs.readFileSync(path.join(WEB_SRC, rel), "utf8");
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(txt), false, `${rel} contains raw hex`);
      assert.equal(rawColorFnRe.test(txt), false, `${rel} contains raw CSS color fn`);
      assert.equal(/0x[0-9a-fA-F]{6}\b/.test(txt), false, `${rel} contains 0x color literal`);
      assert.equal(/\]!/.test(txt), false, `${rel} contains non-null assertion`);
    }
  });
});
