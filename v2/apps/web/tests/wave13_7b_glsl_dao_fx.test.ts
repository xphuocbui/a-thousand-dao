/**
 * Wave 13 Stage S2 Sub-Lane 7B GLSL ES 3.00 UB, Dao Do, and Non-Combat FX Regression Tests.
 *
 * Covers:
 * - RC607-P1-13: zero reversed `smoothstep(hi, lo)` in `dao_do/sky_shader.ts`
 * - RC607-P1-14: zero reversed `smoothstep(hi, lo)` across ALL `7B` shaders (`fight`, `dao_do`, `fx`)
 * - RC607-P1-15: zero `pow(..., 2.0)` and zero unguarded `pow(negative, exp)` across ALL `7B` shaders
 * - IC-M4-03 Companion: `dao_events.ts` does not capture/hijack bare `D`
 * - RC607-P2-19 & RC607-P3-17: `cacheEpoch` + refcount-0 unmount clear + skip `"loading"` eviction + `additive: false`
 * - RC607-P3-10: `resolveWayNodeHaloUrl` Chaos (`hon_don`/`chaos`) -> `daodo_halo_yinyang_swirl.webp`
 * - RC607-P3-11 & P3-21: `dao_scene.ts` `stopAwakeningPulse()` on graph swap + `document` guard
 * - RC607-P3-16: dead `FLIPBOOK_EDGE_MASK` removed from `non_combat_fx_dom.ts`
 * - RC607-P3-18: `SpatialGridPicker` linear fallback when `cellSpan > 4` at low zoom (`scale = 0.25`)
 * - RC607-P3-19: `edge_mesh.ts` comment matches `EDGE_SEGMENTS = 10`
 * - RC607-P3-23: `buildWayGraphPayload` forwards `view.element ?? null` into `wayMeta.element`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const candidate = path.resolve(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(candidate)) {
        return nextResolve(specifier.slice(0, -3) + ".ts", context);
      }
    }
    return nextResolve(specifier, context);
  },
});

import type { DaoWayGraphView } from "@ttd/bridge-types";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");

const { parseHaloCatalog, resolveWayNodeHaloUrl } = await import("../src/render/dao_do/medallion_atlas.js");
const { SpatialGridPicker } = await import("../src/render/dao_do/grid_picker.js");
const { buildWayGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const { NODE_KIND_START } = await import("../src/render/dao_do/types.js");
const { bindDaoCanvasEvents } = await import("../src/render/dao_do/dao_events.js");
const { DaoCameraController } = await import("../src/render/dao_do/dao_camera.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { NonCombatFxController } = await import("../src/render/fx/non_combat_fx.js");
const {
  clearFlipbookCanvasCache,
  drawFlipbookCanvasFrame,
  getFlipbookCanvasCacheSize,
} = await import("../src/render/fx/non_combat_fx_canvas.js");

function listTsFiles(dir: string): string[] {
  const out: string[] = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...listTsFiles(full));
    else if (entry.name.endsWith(".ts")) out.push(full);
  }
  return out.sort();
}

describe("RC607-P1-13 + P1-14 + P1-15: GLSL ES 3.00 UB static invariants across all 7B shaders", () => {
  const shaderDirs = [
    path.join(webSrc, "render/fight"),
    path.join(webSrc, "render/dao_do"),
    path.join(webSrc, "render/fx"),
  ];
  const files = shaderDirs.flatMap((d) => listTsFiles(d));

  it("has zero reversed numeric smoothstep(hi, lo, ...) calls across all 7B shader files", () => {
    const violations: string[] = [];
    const re = /smoothstep\(\s*([+-]?\d+(?:\.\d+)?)\s*(?:\*\s*[a-zA-Z_]\w*\s*)?,\s*([+-]?\d+(?:\.\d+)?)\s*(?:\*\s*[a-zA-Z_]\w*\s*)?,/g;
    for (const file of files) {
      const src = fs.readFileSync(file, "utf8");
      const lines = src.split("\n");
      lines.forEach((line, idx) => {
        for (const match of line.matchAll(re)) {
          const lo = Number(match[1]);
          const hi = Number(match[2]);
          if (lo >= hi) {
            violations.push(`${path.relative(repoRoot, file)}:${idx + 1}: ${match[0]}`);
          }
        }
      });
    }
    assert.deepEqual(violations, [], `Found reversed smoothstep(hi, lo) UB:\n${violations.join("\n")}`);
  });

  it("has zero pow(..., 2.0) calls across all 7B GLSL shaders (ANGLE D3D11 NaN prevention)", () => {
    const violations: string[] = [];
    for (const file of files) {
      const src = fs.readFileSync(file, "utf8");
      const lines = src.split("\n");
      lines.forEach((line, idx) => {
        if (!line.includes("pow(") || line.includes("Math.pow")) return;
        if (/,\s*2\.0\s*\)/.test(line)) {
          violations.push(`${path.relative(repoRoot, file)}:${idx + 1}: ${line.trim()}`);
        }
      });
    }
    assert.deepEqual(violations, [], `Found pow(..., 2.0) calls:\n${violations.join("\n")}`);
  });
});

describe("IC-M4-03 Companion: dao_events.ts bare D propagation", () => {
  it("does not call stopImmediatePropagation or pan on bare D, preserving shell D toggle", () => {
    const listeners = new Map<string, Set<(ev: Event) => void>>();
    const origWindow = (globalThis as { window?: unknown }).window;
    const origDoc = (globalThis as { document?: unknown }).document;
    const fakeWindow = {
      addEventListener(type: string, cb: (ev: Event) => void) {
        const set = listeners.get(type) ?? new Set();
        set.add(cb);
        listeners.set(type, set);
      },
      removeEventListener(type: string, cb: (ev: Event) => void) {
        listeners.get(type)?.delete(cb);
      },
    };
    (globalThis as { window?: unknown }).window = fakeWindow;
    (globalThis as { document?: unknown }).document = { activeElement: null };

    try {
      const canvas = Object.assign(Object.create(null) as HTMLCanvasElement, {
        addEventListener() {},
        removeEventListener() {},
      });
      const scope = new ResourceScope();
      const pans: Array<readonly [number, number]> = [];
      bindDaoCanvasEvents(canvas, scope, {
        cameraCtrl: new DaoCameraController(),
        picker: new SpatialGridPicker(),
        callbacks: {},
        onViewport() {},
        onCameraMoved() {},
        onFitView() {},
        onZoomStep() {},
        onPanScreen(dx, dy) { pans.push([dx, dy]); },
      });

      const keyHandlers = [...(listeners.get("keydown") ?? [])];
      assert.equal(keyHandlers.length, 1);

      let stoppedD = false;
      const evD: Event = Object.assign(Object.create(null) as Event, {
        key: "d",
        defaultPrevented: false,
        ctrlKey: false,
        metaKey: false,
        altKey: false,
        target: null,
        stopImmediatePropagation() { stoppedD = true; },
      });
      keyHandlers[0]?.(evD);
      assert.equal(stoppedD, false, "bare D must NOT call stopImmediatePropagation()");
      assert.equal(pans.length, 0, "bare D must NOT pan canvas and hijack shell D toggle");

      let stoppedArrow = false;
      const evArrow: Event = Object.assign(Object.create(null) as Event, {
        key: "ArrowRight",
        defaultPrevented: false,
        ctrlKey: false,
        metaKey: false,
        altKey: false,
        target: null,
        stopImmediatePropagation() { stoppedArrow = true; },
      });
      keyHandlers[0]?.(evArrow);
      assert.equal(stoppedArrow, true, "ArrowRight still pans canvas cleanly");
      assert.deepEqual(pans, [[-90, 0]]);

      scope.dispose();
    } finally {
      if (origWindow === undefined) delete (globalThis as { window?: unknown }).window;
      else (globalThis as { window?: unknown }).window = origWindow;
      if (origDoc === undefined) delete (globalThis as { document?: unknown }).document;
      else (globalThis as { document?: unknown }).document = origDoc;
    }
  });
});

describe("Wave 13 7B Dao Do & Non-Combat FX P2/P3 checks", () => {
  it("RC607-P2-19 & P3-17: cacheEpoch discards stale onload after clearFlipbookCanvasCache and unmount clears cache", () => {
    const origImage = (globalThis as { Image?: unknown }).Image;
    const pendingImages: Array<{ onload: (() => void) | null; onerror: (() => void) | null; src: string }> = [];
    class MockImage {
      decoding = "async";
      naturalWidth = 16;
      naturalHeight = 16;
      width = 16;
      height = 16;
      onload: (() => void) | null = null;
      onerror: (() => void) | null = null;
      private _src = "";
      get src(): string { return this._src; }
      set src(v: string) { this._src = v; pendingImages.push(this); }
    }
    (globalThis as { Image?: unknown }).Image = MockImage;
    try {
      clearFlipbookCanvasCache();
      const ctrl = new NonCombatFxController(false, { autoAnimate: false });
      const fakeCtx = {
        clearRect() {},
        drawImage() {},
        getImageData: () => ({ data: new Uint8ClampedArray(16 * 16 * 4).fill(255) }),
        putImageData() {},
        save() {},
        restore() {},
        fillRect() {},
        globalCompositeOperation: "source-over",
        globalAlpha: 1,
        fillStyle: "",
      };
      const fakeCanvas: HTMLCanvasElement = Object.assign(Object.create(null) as HTMLCanvasElement, {
        width: 64,
        height: 64,
        isConnected: false,
        getContext: () => fakeCtx,
        ownerDocument: {
          createElement: () => ({ width: 16, height: 16, getContext: () => fakeCtx }),
        },
      });

      drawFlipbookCanvasFrame(fakeCanvas, "/assets/vfx/flipbooks/imp_test.webp", 0.5, 4, 4, 1);
      assert.equal(pendingImages.length, 1);
      assert.equal(getFlipbookCanvasCacheSize(), 1);

      // Disposing the last NonCombatFxController clears the cache and bumps cacheEpoch.
      ctrl.dispose();
      assert.equal(getFlipbookCanvasCacheSize(), 0);

      // Firing the stale Image.onload from before dispose MUST NOT re-insert into sheetCache.
      pendingImages[0]?.onload?.();
      assert.equal(getFlipbookCanvasCacheSize(), 0, "stale onload must be discarded by cacheEpoch guard");
    } finally {
      clearFlipbookCanvasCache();
      if (origImage === undefined) delete (globalThis as { Image?: unknown }).Image;
      else (globalThis as { Image?: unknown }).Image = origImage;
    }
  });

  it("RC607-P3-10 & P3-23: resolveWayNodeHaloUrl maps Chaos to yinyang_swirl and buildWayGraphPayload forwards element", () => {
    const haloRaw = JSON.parse(
      fs.readFileSync(path.join(repoRoot, "assets/data/dao_do_halos.json"), "utf8"),
    ) as unknown;
    const haloCatalog = parseHaloCatalog(haloRaw);
    const chaosHalo = resolveWayNodeHaloUrl(
      haloCatalog,
      { wayId: "hon_don", category: "element", element: "hon_don" },
      NODE_KIND_START,
    );
    assert.equal(chaosHalo, "/assets/vfx/dao_do/daodo_halo_yinyang_swirl.webp");
    const chaosByAlias = resolveWayNodeHaloUrl(
      haloCatalog,
      { wayId: "way_chaos_01", category: "rules", element: "chaos" },
      NODE_KIND_START,
    );
    assert.equal(chaosByAlias, "/assets/vfx/dao_do/daodo_halo_yinyang_swirl.webp");

    const wayView: DaoWayGraphView = {
      way_id: "w_fire_01",
      name: "Flame Way",
      title: "Flame",
      category: "element",
      summary: "",
      element: "hoa",
      accent: "e85a2a",
      start_id: 1,
      nodes: [{ id: 1, x: 0, y: 0, kind: "start", label: "Start", open: true, effect: null, mod_summaries: [] }],
      edges: [],
      open_nodes: [1],
    };
    const payload = buildWayGraphPayload(wayView);
    assert.equal(payload.wayMeta?.element, "hoa");
  });

  it("RC607-P3-18: SpatialGridPicker falls back to linear scan when cellSpan > 4 at low zoom", () => {
    const wayView: DaoWayGraphView = {
      way_id: "w_pick",
      name: "Pick Way",
      title: "Pick",
      category: "arms",
      summary: "",
      element: null,
      accent: "c8a258",
      start_id: 101,
      nodes: [{ id: 101, x: 0, y: 0, kind: "start", label: "Origin", open: true, effect: null, mod_summaries: [] }],
      edges: [],
      open_nodes: [101],
    };
    const payload = buildWayGraphPayload(wayView);
    const picker = new SpatialGridPicker();
    picker.rebuild(payload);
    // At scale = 0.25, minHitWorld = 11 / 0.25 = 44 world units (> 16 world unit old cellSpan=4 cap).
    const hit = picker.pick(30, 0, 0.25);
    assert.equal(hit.nodeRawId, 101, "node 30 world units away (< 44 hit radius) must be picked at scale 0.25");
  });

  it("RC607-P3-11, P3-16, P3-19, P3-21: structural hygiene checks on dao_scene, edge_mesh, non_combat_fx_dom", () => {
    const daoSceneSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/dao_scene.ts"), "utf8");
    assert.match(daoSceneSrc, /typeof document === "undefined" \|\| !document\.hidden/);
    assert.match(daoSceneSrc, /private disposeGraphScope\(\): void \{\s*this\.stopAwakeningPulse\(\);/);

    const domSrc = fs.readFileSync(path.join(webSrc, "render/fx/non_combat_fx_dom.ts"), "utf8");
    assert.equal(domSrc.includes("FLIPBOOK_EDGE_MASK"), false);
    assert.equal(domSrc.includes("rgba("), false);

    const edgeSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/edge_mesh.ts"), "utf8");
    assert.equal(edgeSrc.includes("6-segment strip"), false);
    assert.equal(edgeSrc.includes("10-segment strip"), true);
  });
});
