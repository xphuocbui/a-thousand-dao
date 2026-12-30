/**
 * Wave 6B Perf Lane (`T-152`) Unit Regression Suite:
 * 1. Map `TERRAIN_VERT`/`TERRAIN_FRAG` Early-Z `paper_hi` depth ordering & sea/neighbor/gamma guards
 * 2. `SYMBOL_FRAG` 1-tap `textureGrad` + anisotropic filtering (with clean WebGL fallback)
 * 3. Centralized `WebGLHost` visibility & idle throttling (0fps hidden, 10Hz idle, 60fps interactive)
 * 4. Dirty-gated camera/label/ribbon updates in `MapScene`, `MapStreamRibbons`, and `DaoDoScene`
 * 5. GPU-instanced drift in `MapAliveLayer` & GPU ripple progression in `MapAliveAccents`
 * 6. Pre-baked `256x256` terrain noise bit-exactness & decode speed (`map_noise.ts`)
 * 7. Pre-baked FX flipbooks (`non_combat_fx_canvas.ts`), GPU `transform: scale()` sparks (`non_combat_fx_dom.ts`), & T-019 flash safety
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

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

import * as THREE from "three";
import type { DaoDoTopologyView } from "@ttd/bridge-types";

const {
  DEFAULT_IDLE_FRAME_INTERVAL_MS,
  DEFAULT_IDLE_TIMEOUT_MS,
  WebGLHost,
} = await import("../src/render/webgl_host.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { MAP_RENDER_ORDER } = await import("../src/render/map/map_layers.js");
const { TERRAIN_FRAG, TERRAIN_VERT } = await import("../src/render/map/map_terrain_shader.js");
const { SYMBOL_FRAG } = await import("../src/render/map/map_shaders.js");
const {
  MapSymbolLayers,
  SYMBOL_GRAD_SCALE_ANISO,
  SYMBOL_GRAD_SCALE_FALLBACK,
} = await import("../src/render/map/map_symbols.js");
const { hasAnisotropySupport, resolveAnisotropy } = await import("../src/render/map/map_texture_upload.js");
const { enableChunkEarlyZ } = await import("../src/render/map/map_scene_helpers.js");
const { MapScene } = await import("../src/render/map/map_scene.js");
const { createMapLoopCoordinator } = await import("../src/render/map/map_host.js");
const {
  MapProgressiveCache,
  resetPaperHiManifestCacheForTest,
} = await import("../src/render/map/map_progressive_cache.js");
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { MapStreamRibbons } = await import("../src/render/map/map_stream_ribbons.js");
const { MapAliveLayer } = await import("../src/render/map/map_alive_layer.js");
const { MapAliveAccents, RING_FRAG } = await import("../src/render/map/map_alive_accents.js");
const { CRANE_VERT, MIST_VERT, SPARKLE_VERT } = await import("../src/render/map/map_essence_weave_shader.js");
const {
  NOISE_SEEDS,
  NOISE_TEX_SIZE,
  bakeSeamlessChannel,
  buildTerrainNoiseRgba,
  decodePrebakedNoiseRgba,
} = await import("../src/render/map/map_noise.js");
const { DaoDoScene } = await import("../src/render/dao_do/dao_scene.js");
const { buildMainGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const {
  bakeKeyedSheetFromRgba,
  clearFlipbookCanvasCache,
  computeFlipbookKeyAlpha,
  drawFlipbookCanvasFrame,
  getFlipbookCanvasCacheSize,
  prebakeFlipbookSheets,
} = await import("../src/render/fx/non_combat_fx_canvas.js");
const {
  SPARK_BASE_DIAMETER_PX,
  createFxDom,
  syncFxDomNode,
} = await import("../src/render/fx/non_combat_fx_dom.js");
const {
  NonCombatFxController,
  resetGlobalFlashLimiterForTest,
  sampleFxEnvelope,
} = await import("../src/render/fx/non_combat_fx.js");

const HERE = path.dirname(fileURLToPath(import.meta.url));
const RENDER_DIR = path.resolve(HERE, "../src/render");

interface SimpleEmitter {
  addEventListener(type: string, cb: (ev: unknown) => void): void;
  removeEventListener(type: string, cb: (ev: unknown) => void): void;
  emit(type: string, ev?: unknown): void;
}

function makeEmitter(): SimpleEmitter {
  const map = new Map<string, Set<(ev: unknown) => void>>();
  return {
    addEventListener(type, cb) {
      let set = map.get(type);
      if (set === undefined) {
        set = new Set();
        map.set(type, set);
      }
      set.add(cb);
    },
    removeEventListener(type, cb) {
      map.get(type)?.delete(cb);
    },
    emit(type, ev = {}) {
      for (const cb of [...(map.get(type) ?? [])]) cb(ev);
    },
  };
}

function makeFakeRenderer(maxAnisotropy = 8, domElement?: HTMLCanvasElement): THREE.WebGLRenderer {
  const fallbackCanvas = domElement ?? makeFakeCanvas(makeEmitter());
  return Object.assign(Object.create(null) as THREE.WebGLRenderer, {
    domElement: fallbackCanvas,
    capabilities: { getMaxAnisotropy: () => maxAnisotropy, maxTextureSize: 4096 },
    info: { memory: { geometries: 0, textures: 0 }, render: { calls: 0, triangles: 0, points: 0, lines: 0 } },
    renderLists: { dispose() {} },
    getContext: () => ({ getParameter: () => "MockGPU", getExtension: () => null, isContextLost: () => false }),
    setPixelRatio() {},
    setSize() {},
    getSize(out: THREE.Vector2) { out.set(1280, 720); return out; },
    getPixelRatio: () => 1,
    setClearColor() {},
    initTexture() {},
    render() {},
    dispose() {},
  });
}

function makeFakeCanvas(emitter: SimpleEmitter): HTMLCanvasElement {
  return Object.assign(Object.create(null) as HTMLCanvasElement, {
    dataset: {} as DOMStringMap,
    className: "",
    parentElement: null,
    getBoundingClientRect: () => ({ left: 0, top: 0, width: 1280, height: 720 }),
    addEventListener: emitter.addEventListener.bind(emitter),
    removeEventListener: emitter.removeEventListener.bind(emitter),
    remove() {},
  });
}

describe("T-152 Part 1: Map TERRAIN_FRAG Early-Z, shader guards & 1-tap SYMBOL_FRAG", () => {
  it("orders paper_hi chunks before base terrain with clip-space Early-Z depth & guards sea/neighbor/gamma paths", () => {
    assert.ok(MAP_RENDER_ORDER.terrainChunk < MAP_RENDER_ORDER.terrain, "terrainChunk must draw before base terrain");
    assert.equal(MAP_RENDER_ORDER.terrain, 0);
    assert.equal(MAP_RENDER_ORDER.player, 12);

    assert.ok(TERRAIN_VERT.includes("uniform float uIsChunk;"));
    assert.ok(TERRAIN_VERT.includes("clipPos.z = (uIsChunk > 0.5 ? 0.2 : 0.6) * clipPos.w;"));

    // Sea synthesis guarded off pure inland pixels.
    assert.ok(TERRAIN_FRAG.includes("bool needSea = !insideGrid || waterCov > 0.001 || uHasIdGrid <= 0.5;"));
    // Open ocean skips land paint fetches.
    assert.ok(TERRAIN_FRAG.includes("bool needLandPaint = waterCov < 0.995 || uHasIdGrid <= 0.5;"));
    // 4-neighbor decodeId is no longer unconditional before land/border branches.
    const mainBody = TERRAIN_FRAG.slice(TERRAIN_FRAG.indexOf("void main()"));
    const srgbToLinCalls = mainBody.match(/\bsrgbToLin\s*\(/g)?.length ?? 0;
    const linToSrgbCalls = mainBody.match(/\blinToSrgb\s*\(/g)?.length ?? 0;
    assert.ok(srgbToLinCalls <= 1, `Expected <= 1 srgbToLin() in main(), got ${srgbToLinCalls}`);
    assert.ok(linToSrgbCalls <= 2, `Expected <= 2 linToSrgb() in main(), got ${linToSrgbCalls}`);
    assert.ok(mainBody.includes("if (baseTc < 3.0)"), "snow noise fetches must be temperature-guarded");

    // Verify enableChunkEarlyZ promotes lazy paper_hi chunks cleanly.
    const scope = new ResourceScope();
    const scene = new THREE.Scene();
    const chunkMat = scope.createShaderMaterial({
      vertexShader: TERRAIN_VERT,
      fragmentShader: TERRAIN_FRAG,
      depthTest: false,
      depthWrite: false,
    });
    const chunkMesh = new THREE.Mesh(scope.createBufferGeometry(), chunkMat);
    chunkMesh.userData["chunk"] = true;
    scene.add(chunkMesh);

    enableChunkEarlyZ(scene);
    assert.equal(chunkMat.depthTest, true);
    assert.equal(chunkMat.depthWrite, true);
    assert.equal(chunkMat.depthFunc, THREE.LessEqualDepth);
    scope.dispose();
  });

  it("replaces 9-tap SYMBOL_FRAG loop with 1-tap textureGrad + anisotropy and clean fallback when ext absent", () => {
    assert.equal(SYMBOL_FRAG.includes("for ("), false, "9-tap nested loop must be removed from SYMBOL_FRAG");
    assert.equal(SYMBOL_FRAG.includes("/ 9.0"), false);
    assert.ok(SYMBOL_FRAG.includes("textureGrad(uAtlasTex, vAtlasUv, dx, dy)"));
    assert.ok(SYMBOL_FRAG.includes("#if __VERSION__ >= 300"));
    assert.ok(SYMBOL_FRAG.includes("texture2D(uAtlasTex, vAtlasUv)"));

    const dFdxIdx = SYMBOL_FRAG.indexOf("dFdx(");
    const discardIdx = SYMBOL_FRAG.indexOf("discard;");
    assert.ok(dFdxIdx > 0 && dFdxIdx < discardIdx, "derivatives must stay hoisted before conditional discard");

    const anisoRenderer = makeFakeRenderer(16);
    const fallbackRenderer = makeFakeRenderer(1);
    assert.equal(hasAnisotropySupport(anisoRenderer), true);
    assert.equal(resolveAnisotropy(anisoRenderer), 8);
    assert.equal(hasAnisotropySupport(fallbackRenderer), false);
    assert.equal(resolveAnisotropy(fallbackRenderer), 1);

    const scope = new ResourceScope();
    const scene = new THREE.Scene();
    const layers = new MapSymbolLayers(scope, scene, 4);
    const dummyCanvas = Object.assign(Object.create(null) as HTMLCanvasElement, { width: 64, height: 64 });

    layers.attachAtlasCanvas(scope, dummyCanvas, anisoRenderer);
    const iconMesh = scene.children[1] as THREE.InstancedMesh;
    const iconMat = iconMesh.material as THREE.ShaderMaterial;
    assert.equal(iconMat.uniforms["uGradScale"]?.value, SYMBOL_GRAD_SCALE_ANISO);
    assert.equal((iconMat.uniforms["uAtlasTex"]?.value as THREE.Texture).anisotropy, 8);

    layers.attachAtlasCanvas(scope, dummyCanvas, fallbackRenderer);
    assert.equal(iconMat.uniforms["uGradScale"]?.value, SYMBOL_GRAD_SCALE_FALLBACK);
    assert.equal((iconMat.uniforms["uAtlasTex"]?.value as THREE.Texture).anisotropy, 1);
    scope.dispose();
  });
});

describe("T-152 Part 2: Centralized WebGLHost visibility/idle throttling & dirty-gated updates", () => {
  it("pauses RAF at 0fps when hidden, throttles idle frames, and stays 60fps when interactive", () => {
    const origRaf = globalThis.requestAnimationFrame;
    const origCaf = globalThis.cancelAnimationFrame;
    const origNow = performance.now.bind(performance);
    let nowMs = 1000;
    let rafId = 0;
    const rafState: { cb: FrameRequestCallback | null } = { cb: null };
    globalThis.requestAnimationFrame = (cb) => {
      rafId += 1;
      rafState.cb = cb;
      return rafId;
    };
    globalThis.cancelAnimationFrame = () => {
      rafState.cb = null;
    };
    performance.now = () => nowMs;

    try {
      const canvasEm = makeEmitter();
      const docEm = makeEmitter();
      const fakeDoc = Object.assign(Object.create(null) as Document, {
        hidden: false,
        addEventListener: docEm.addEventListener.bind(docEm),
        removeEventListener: docEm.removeEventListener.bind(docEm),
      });

      assert.equal(DEFAULT_IDLE_TIMEOUT_MS, 3000);
      assert.equal(DEFAULT_IDLE_FRAME_INTERVAL_MS, 100);

      let frameCalls = 0;
      let sceneInteractive = false;
      const host = new WebGLHost(1280, 720, {
        canvas: makeFakeCanvas(canvasEm),
        renderer: makeFakeRenderer(),
        doc: fakeDoc,
        idleTimeoutMs: 500,
        idleFrameIntervalMs: 100,
      });
      host.mountScene({
        isInteractive: () => sceneInteractive,
        mount() {},
        update() {},
        frame() { frameCalls += 1; },
        dispose() {},
      });
      const afterMount = frameCalls;
      host.startLoop();

      // Interactive window (within 500 ms): every 16 ms tick renders at 60fps.
      for (let i = 0; i < 4; i += 1) {
        nowMs += 16;
        rafState.cb?.(nowMs);
      }
      assert.equal(frameCalls - afterMount, 4, "interactive frames must render every tick (60fps)");
      assert.equal(host.getThrottleState().skippedIdleFrames, 0);

      // Jump past idleTimeoutMs -> renders 1 frame, then skips intermediate 16 ms frames until 100 ms elapses.
      nowMs += 600;
      rafState.cb?.(nowMs);
      const beforeIdle = frameCalls;
      for (let i = 0; i < 5; i += 1) {
        nowMs += 16; // +80 ms total (< 100 ms interval)
        rafState.cb?.(nowMs);
      }
      assert.equal(frameCalls, beforeIdle, "idle frames inside interval must skip GPU draw");
      assert.equal(host.getThrottleState().idleThrottled, true);
      assert.equal(host.getThrottleState().skippedIdleFrames, 5);

      nowMs += 30; // +110 ms >= 100 ms interval -> renders 1 idle frame
      rafState.cb?.(nowMs);
      assert.equal(frameCalls, beforeIdle + 1);

      // Scene interactive hook or pointermove restores 60fps immediately.
      sceneInteractive = true;
      nowMs += 16;
      rafState.cb?.(nowMs);
      assert.equal(frameCalls, beforeIdle + 2);
      assert.equal(host.getThrottleState().idleThrottled, false);
      sceneInteractive = false;

      // Visibility hidden pauses loop completely (0 draws), visible resumes automatically.
      Object.defineProperty(fakeDoc, "hidden", { value: true, configurable: true, writable: true });
      docEm.emit("visibilitychange");
      assert.equal(host.isLoopRunning(), false);
      assert.equal(host.getThrottleState().hiddenPaused, true);
      assert.equal(rafState.cb, null);

      Object.defineProperty(fakeDoc, "hidden", { value: false, configurable: true, writable: true });
      docEm.emit("visibilitychange");
      assert.equal(host.isLoopRunning(), true);
      assert.equal(host.getThrottleState().hiddenPaused, false);
      assert.notEqual(rafState.cb, null);

      // Explicit stopLoop while hidden must not auto-resume when tab becomes visible.
      Object.defineProperty(fakeDoc, "hidden", { value: true, configurable: true, writable: true });
      docEm.emit("visibilitychange");
      host.stopLoop();
      Object.defineProperty(fakeDoc, "hidden", { value: false, configurable: true, writable: true });
      docEm.emit("visibilitychange");
      assert.equal(host.isLoopRunning(), false);

      host.dispose();
    } finally {
      globalThis.requestAnimationFrame = origRaf;
      globalThis.cancelAnimationFrame = origCaf;
      performance.now = origNow;
    }
  });

  it("dirty-gates MapScene camera/label syncs, MapStreamRibbons anchor scans, and DaoDoScene uniform/label updates", async () => {
    const origFetch = globalThis.fetch;
    const origImage = globalThis.Image;
    const origDoc = globalThis.document;
    globalThis.fetch = (() => Promise.resolve(new Response(null, { status: 404 }))) as typeof fetch;
    class MockImg {
      onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => { this.onerror?.(); }); }
    }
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
      // 1. MapScene dirty-gated camera syncs.
      const mapScope = new ResourceScope();
      const mapThreeScene = new THREE.Scene();
      const cam = new THREE.PerspectiveCamera(45, 16 / 9, 0.05, 200);
      const fakeRenderer = makeFakeRenderer();
      const mapScene = new MapScene();
      mapScene.setRenderer(fakeRenderer);
      mapScene.mount(mapScope, mapThreeScene, cam);

      // Verify Early-Z enabled on base terrain material.
      const terrainMesh = mapThreeScene.children[0] as THREE.Mesh;
      const terrainMat = terrainMesh.material as THREE.ShaderMaterial;
      assert.equal(terrainMat.depthTest, true);
      assert.equal(terrainMat.depthWrite, false);
      assert.equal(terrainMat.depthFunc, THREE.LessDepth);

      const syncAfterMount = mapScene.getCameraSyncCount();
      mapScene.frame(fakeRenderer, mapThreeScene, cam);
      mapScene.frame(fakeRenderer, mapThreeScene, cam);
      mapScene.frame(fakeRenderer, mapThreeScene, cam);
      assert.equal(mapScene.getCameraSyncCount(), syncAfterMount, "stationary frames must not re-run syncCameraToThree");

      mapScene.zoomStep(1.2);
      assert.equal(mapScene.getCameraSyncCount(), syncAfterMount + 1, "camera move must sync once");
      mapScene.frame(fakeRenderer, mapThreeScene, cam);
      assert.equal(mapScene.getCameraSyncCount(), syncAfterMount + 1);
      mapScene.dispose();
      mapScope.dispose();

      // 2. MapStreamRibbons dirty-gated visible-anchor scanning.
      const ribScope = new ResourceScope();
      const ribScene = new THREE.Scene();
      const ph = ribScope.createDataTexture(new Uint8Array(4), 1, 1, THREE.RGBAFormat, THREE.UnsignedByteType);
      const ribbons = new MapStreamRibbons(ribScope, ribScene, ph);
      const smoothDensity = new Float32Array(64 * 64).fill(1.0);
      const fakeExtra = {
        width: 64,
        height: 64,
        fineW: 64,
        fineH: 64,
        riverW: 64,
        riverH: 64,
        coastFineW: 0,
        coastFineH: 0,
        elevRoadTempRgba: new Uint8Array(0),
        riverR8: new Uint8Array(0),
        reliefRgba: new Uint8Array(0),
        elevSignedF16: new Uint16Array(0),
        coastFineF16: null,
        metaSlices: 1,
        qi: {
          colorRgba: new Uint8Array(0),
          flowRgba: new Uint8Array(0),
          density: new Float32Array(64 * 64).fill(1.0),
          smoothDensity,
          elementIdx: new Uint8Array(64 * 64),
          secondaryIdx: new Uint8Array(64 * 64).fill(255),
        },
      };
      ribbons.setTerrain(fakeExtra, [{ tileX: 20, tileY: 20, density: 1.2, tier: 3, richness: 0.8, elementIdx: 1, secondaryIdx: 1, seed: 7 }]);
      const rectA = { minX: 0, maxX: 40, minY: 0, maxY: 40 };
      for (let i = 0; i < 6; i += 1) ribbons.update(i * 0.1, 16, rectA);
      assert.equal(ribbons.getAnchorScanCount(), 1, "stationary view must scan visible anchors only once");
      ribbons.update(0.7, 16, { minX: 5, maxX: 45, minY: 0, maxY: 40 });
      assert.equal(ribbons.getAnchorScanCount(), 2, "panned view must trigger one fresh anchor scan");
      ribScope.dispose();

      // 3. DaoDoScene dirty-gated camera uniforms & cached projected labels (and centralized visibility).
      const daoSrc = fs.readFileSync(path.join(RENDER_DIR, "dao_do/dao_scene.ts"), "utf8");
      assert.equal(daoSrc.includes('addEventListener("visibilitychange"'), false, "visibilitychange must be centralized in WebGLHost");

      const daoScope = new ResourceScope();
      const daoThreeScene = new THREE.Scene();
      const daoScene = new DaoDoScene();
      daoScene.mount(daoScope, daoThreeScene, cam);
      const topo: DaoDoTopologyView = {
        baseline: "t152",
        map_sha256: "t152",
        node_count: 2,
        edge_count: 1,
        node_ids: [10, 20],
        node_x: [0, 2],
        node_y: [0, 0],
        node_kinds: ["start", "keystone"],
        node_areas: ["el:kim", "el:kim"],
        node_clusters: [0, 0],
        node_flags: [0, 0],
        node_names: ["Origin", "Peak"],
        edge_from: [10],
        edge_to: [20],
        cluster_ids: [],
        cluster_cx: [],
        cluster_cy: [],
        cluster_radii: [],
        cluster_is_keystone: [],
        non_keystone_cluster_count: 0,
        keystone_cluster_count: 0,
      };
      daoScene.setGraphPayload(buildMainGraphPayload(topo, null), true, 10);
      const daoSyncsBefore = daoScene.getCameraUniformSyncCount();
      daoScene.frame(fakeRenderer, daoThreeScene, cam);
      daoScene.frame(fakeRenderer, daoThreeScene, cam);
      assert.equal(daoScene.getCameraUniformSyncCount(), daoSyncsBefore, "stationary DaoDo frames must skip redundant uniform writes");

      const labelsA = daoScene.getProjectedLabels();
      const labelsB = daoScene.getProjectedLabels();
      assert.equal(labelsA, labelsB, "unchanged DaoDo view must reuse cached projected labels");
      daoScene.panByScreen(24, 0);
      const labelsC = daoScene.getProjectedLabels();
      assert.notEqual(labelsC, labelsA, "camera pan must invalidate cached DaoDo labels");
      daoScene.dispose();
      daoScope.dispose();
      await new Promise((resolve) => setTimeout(resolve, 20));
    } finally {
      globalThis.fetch = origFetch;
      Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
    }
  });
});

describe("T-152 Part 3: GPU-instanced MapAliveLayer, pre-baked 256x256 noise & pre-baked FX / GPU sparks", () => {
  it("instantiates mist, sparkles, and cranes on GPU with zero per-frame instanceMatrix re-uploads", async () => {
    for (const [name, src] of [["MIST_VERT", MIST_VERT], ["SPARKLE_VERT", SPARKLE_VERT], ["CRANE_VERT", CRANE_VERT]] as const) {
      assert.ok(src.includes("instanceMatrix"), `${name} must read instanceMatrix`);
      assert.ok(src.includes("attribute vec4 aDrift"), `${name} must drive drift from GPU aDrift attribute`);
    }
    assert.ok(RING_FRAG.includes("(uTime - vRing.x) / max(vRing.y, 0.05)"), "ripples must advance via GPU uTime");

    const origImage = globalThis.Image;
    class StubImg {
      onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => { this.onerror?.(); }); }
    }
    Object.defineProperty(globalThis, "Image", { value: StubImg, configurable: true, writable: true });
    try {
      const scope = new ResourceScope();
      const scene = new THREE.Scene();
      const alive = new MapAliveLayer(scope, scene, null);

      // Mist must be 1 InstancedMesh (not 8 separate Mesh draw calls!).
      const instancedMeshes = scene.children.filter((c): c is THREE.InstancedMesh => c instanceof THREE.InstancedMesh);
      const mistInstanced = instancedMeshes.find((m) => m.renderOrder === MAP_RENDER_ORDER.mist);
      assert.ok(mistInstanced !== undefined, "mist must be rendered via a single THREE.InstancedMesh");
      assert.equal(mistInstanced.count, 8);
      assert.equal(alive.stats().mistCount, 8);

      const craneInstanced = instancedMeshes.find((m) => m.renderOrder === MAP_RENDER_ORDER.cranes)!;
      const mistVerBefore = mistInstanced.instanceMatrix.version;
      const craneVerBefore = craneInstanced.instanceMatrix.version;

      const view = { minX: 100, maxX: 200, minY: 80, maxY: 160 };
      alive.update(1.0, 18.0, view);
      alive.update(2.0, 18.0, view);
      alive.update(3.0, 18.0, view);

      assert.equal(mistInstanced.instanceMatrix.version, mistVerBefore, "mist update must perform 0 CPU matrix uploads");
      assert.equal(craneInstanced.instanceMatrix.version, craneVerBefore, "crane update must perform 0 CPU matrix uploads");

      // GPU-driven ripple progression in MapAliveAccents: uploads once on trigger, not every active frame.
      const accScene = new THREE.Scene();
      const accents = new MapAliveAccents(scope, accScene);
      accents.triggerRipple(120, 120, false);
      accents.update(0.1, 12);
      const rippleMesh = accScene.children[2] as THREE.InstancedMesh;
      const rippleVerAfterSpawn = rippleMesh.instanceMatrix.version;
      accents.update(0.2, 12);
      accents.update(0.4, 12);
      assert.equal(rippleMesh.instanceMatrix.version, rippleVerAfterSpawn, "active ripples must not re-upload matrices every frame");
      assert.equal(accents.getActiveRippleCount(), 1);
      accents.update(1.5, 12);
      assert.equal(accents.getActiveRippleCount(), 0);
      scope.dispose();
      await Promise.resolve();
      await Promise.resolve();
    } finally {
      Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
    }
  });

  it("decodes pre-baked 256x256 terrain noise bit-exact with bakeSeamlessChannel(11/37/73)", () => {
    const t0 = performance.now();
    const decoded = decodePrebakedNoiseRgba();
    const elapsedMs = performance.now() - t0;

    assert.equal(decoded.length, NOISE_TEX_SIZE * NOISE_TEX_SIZE * 4);
    assert.ok(elapsedMs < 50, `Pre-baked noise decode took ${elapsedMs.toFixed(2)} ms (expected < 50 ms)`);
    assert.equal(buildTerrainNoiseRgba().length, decoded.length);

    // Verify 100% bit-exact match across all 3 channels and alpha=255.
    const channels = NOISE_SEEDS.map((seed) => bakeSeamlessChannel(seed));
    const n = NOISE_TEX_SIZE * NOISE_TEX_SIZE;
    for (let i = 0; i < n; i += 1) {
      assert.equal(decoded[i * 4], channels[0]![i], `R mismatch at pixel ${i}`);
      assert.equal(decoded[i * 4 + 1], channels[1]![i], `G mismatch at pixel ${i}`);
      assert.equal(decoded[i * 4 + 2], channels[2]![i], `B mismatch at pixel ${i}`);
      assert.equal(decoded[i * 4 + 3], 255, `A mismatch at pixel ${i}`);
    }
  });

  it("pre-bakes FX flipbooks with cached vignette LUT, animates DOM sparks via transform: scale(), and preserves T-019 flash safety", () => {
    // 1. Verify cached-LUT bakeKeyedSheetFromRgba matches per-pixel computeFlipbookKeyAlpha.
    const w = 16;
    const h = 16;
    const rgba = new Uint8ClampedArray(w * h * 4);
    for (let i = 0; i < w * h; i += 1) {
      rgba[i * 4] = (i * 37) % 256;
      rgba[i * 4 + 1] = (i * 73) % 256;
      rgba[i * 4 + 2] = (i * 19) % 256;
      rgba[i * 4 + 3] = 255;
    }
    const copy = new Uint8ClampedArray(rgba);
    bakeKeyedSheetFromRgba(rgba, w, h, 4, 4);
    for (let y = 0; y < h; y += 1) {
      const cellV = ((y % 4) + 0.5) / 4;
      for (let x = 0; x < w; x += 1) {
        const cellU = ((x % 4) + 0.5) / 4;
        const idx = (y * w + x) * 4;
        const expected = Math.round(computeFlipbookKeyAlpha(copy[idx]!, copy[idx + 1]!, copy[idx + 2]!, cellU, cellV) * 255);
        assert.ok(Math.abs((rgba[idx + 3] ?? 0) - expected) <= 1, `LUT alpha mismatch at (${x},${y})`);
      }
    }

    // 2. Verify prebakeFlipbookSheets pre-warms cache and skips redundant blits.
    const origImage = (globalThis as { Image?: unknown }).Image;
    const loadedImgs: Array<{ onload: (() => void) | null; src: string }> = [];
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
      set src(v: string) { this._src = v; loadedImgs.push(this); }
    }
    (globalThis as { Image?: unknown }).Image = MockImage;
    try {
      clearFlipbookCanvasCache();
      let drawImageCalls = 0;
      const fakeCtx = {
        clearRect() {},
        drawImage() { drawImageCalls += 1; },
        getImageData: () => ({ data: new Uint8ClampedArray(16 * 16 * 4).fill(220) }),
        putImageData() {},
        save() {},
        restore() {},
        fillRect() {},
        globalCompositeOperation: "source-over",
        globalAlpha: 1,
        fillStyle: "",
      };
      const fakeDoc = Object.assign(Object.create(null) as Document, {
        createElement: () => ({ width: 16, height: 16, getContext: () => fakeCtx }),
      });
      const initiated = prebakeFlipbookSheets(fakeDoc, ["/assets/vfx/flipbooks/heal_lotus_bloom.webp"]);
      assert.equal(initiated, 1);
      assert.equal(prebakeFlipbookSheets(fakeDoc, ["/assets/vfx/flipbooks/heal_lotus_bloom.webp"]), 0, "already-loading sheet skipped");
      loadedImgs[0]?.onload?.();
      assert.equal(getFlipbookCanvasCacheSize(), 1);

      const destCanvas = Object.assign(Object.create(null) as HTMLCanvasElement, {
        width: 128, height: 128, isConnected: true, ownerDocument: fakeDoc, getContext: () => fakeCtx,
      });
      drawImageCalls = 0;
      assert.equal(drawFlipbookCanvasFrame(destCanvas, "/assets/vfx/flipbooks/heal_lotus_bloom.webp", 0.5, 4, 4, 1), true);
      const callsAfterFirst = drawImageCalls;
      assert.ok(callsAfterFirst >= 1);
      assert.equal(drawFlipbookCanvasFrame(destCanvas, "/assets/vfx/flipbooks/heal_lotus_bloom.webp", 0.5, 4, 4, 1), true);
      assert.equal(drawImageCalls, callsAfterFirst, "identical ready frame must skip redundant drawImage blit");
    } finally {
      clearFlipbookCanvasCache();
      if (origImage === undefined) delete (globalThis as { Image?: unknown }).Image;
      else (globalThis as { Image?: unknown }).Image = origImage;
    }

    // 3. Verify GPU-composited transform: scale() sparks (zero per-frame width/height layout writes) & T-019 flash cap.
    const makeMockEl = (): HTMLElement => {
      const attrs = new Map<string, string>();
      const children: HTMLElement[] = [];
      const el = Object.assign(Object.create(null) as HTMLElement, {
        style: {} as CSSStyleDeclaration,
        width: 0,
        height: 0,
        isConnected: false,
        getContext: () => null,
        setAttribute(k: string, v: string) { attrs.set(k, v); },
        getAttribute(k: string) { return attrs.get(k) ?? null; },
        appendChild(child: HTMLElement) { children.push(child); return child; },
        remove() {},
      });
      return el;
    };
    const rootParent = Object.assign(makeMockEl(), {
      ownerDocument: { createElement: () => makeMockEl() },
    });

    resetGlobalFlashLimiterForTest();
    const ctrl = new NonCombatFxController(false, { autoAnimate: false });
    const trig = ctrl.trigger("breakthrough", {}, 0);
    assert.equal(trig.triggered, true);
    const fx = ctrl.getActive()[0]!;
    const dom = createFxDom(rootParent, fx);
    assert.ok(dom.sparks.length >= 10);
    const baseWidth = `${SPARK_BASE_DIAMETER_PX}px`;
    for (const dot of dom.sparks) {
      assert.equal(dot.style.width, baseWidth);
      assert.equal(dot.style.height, baseWidth);
      assert.equal(dot.style.willChange, "transform, opacity");
    }

    // Step across multiple frames and confirm width/height NEVER mutate while transform uses translate3d + scale().
    for (const sec of [0.1, 0.35, 0.7]) {
      const stepped = { ...fx, elapsedSec: sec };
      syncFxDomNode(dom, stepped, sampleFxEnvelope(stepped));
      for (const dot of dom.sparks) {
        assert.equal(dot.style.width, baseWidth, "spark width must stay fixed (no layout thrash)");
        assert.equal(dot.style.height, baseWidth, "spark height must stay fixed (no layout thrash)");
        assert.match(dot.style.transform, /^translate3d\([^)]+\) scale\([0-9.]+\)$/);
      }
    }

    // T-019 flash safety: <= 3 flash-class cues per 1000 ms window.
    assert.equal(ctrl.trigger("tribulation_flash", {}, 350).triggered, true);
    assert.equal(ctrl.trigger("tribulation_flash", {}, 700).triggered, true);
    assert.equal(ctrl.trigger("tribulation_flash", {}, 900).reason, "flash_rate_limit");
    ctrl.dispose();
  });
});

describe("T-152 Step-3 Remediation Contracts (RC-W6BT152-01..04 + NIT-4)", () => {
  it("RC-W6BT152-01: scenes omitting isInteractive() (anonymous & real FightScene) stay at 60 FPS hands-off for 5s", () => {
    const origRaf = globalThis.requestAnimationFrame;
    const origCaf = globalThis.cancelAnimationFrame;
    const origNow = performance.now.bind(performance);
    const origDoc = globalThis.document;
    const origImage = globalThis.Image;
    let nowMs = 1000;
    let rafId = 0;
    const rafState: { cb: FrameRequestCallback | null } = { cb: null };
    globalThis.requestAnimationFrame = (cb) => {
      rafId += 1;
      rafState.cb = cb;
      return rafId;
    };
    globalThis.cancelAnimationFrame = () => {
      rafState.cb = null;
    };
    performance.now = () => nowMs;
    class StubImg {
      onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => { this.onerror?.(); }); }
    }
    Object.defineProperty(globalThis, "Image", { value: StubImg, configurable: true, writable: true });

    try {
      const docEm = makeEmitter();
      const fakeDoc = Object.assign(Object.create(null) as Document, {
        hidden: false,
        createElement: () => ({ width: 0, height: 0, getContext: () => null }),
        addEventListener: docEm.addEventListener.bind(docEm),
        removeEventListener: docEm.removeEventListener.bind(docEm),
      });
      Object.defineProperty(globalThis, "document", { value: fakeDoc, configurable: true, writable: true });

      // (a) Anonymous ManagedScene omitting isInteractive()
      const canvasA = makeFakeCanvas(makeEmitter());
      const hostA = new WebGLHost(1280, 720, {
        canvas: canvasA,
        renderer: makeFakeRenderer(8, canvasA),
        doc: fakeDoc,
        idleTimeoutMs: 500,
        idleFrameIntervalMs: 100,
      });
      let anonSec4Draws = 0;
      const startA = nowMs;
      hostA.mountScene({
        mount() {},
        update() {},
        frame() {
          if (nowMs - startA >= 4000 && nowMs - startA < 5000) anonSec4Draws += 1;
        },
        dispose() {},
      });
      hostA.startLoop();
      for (let i = 0; i < 300; i += 1) {
        nowMs = startA + (i + 1) * (1000 / 60);
        rafState.cb?.(nowMs);
      }
      assert.equal(anonSec4Draws, 60, `Anonymous scene without isInteractive must stay 60 FPS in sec 4 (got ${anonSec4Draws})`);
      assert.equal(hostA.getThrottleState().idleThrottled, false);
      assert.equal(hostA.getThrottleState().skippedIdleFrames, 0);
      hostA.dispose();

      // (b) Real FightScene hands-off duel for 5,000 ms (setTimeMs every ~33 ms, zero pointer/key input)
      nowMs = 10_000;
      const startB = nowMs;
      const canvasB = makeFakeCanvas(makeEmitter());
      let fightSec4Draws = 0;
      const rendererB = makeFakeRenderer(8, canvasB);
      rendererB.render = () => {
        if (nowMs - startB >= 4000 && nowMs - startB < 5000) fightSec4Draws += 1;
      };
      const hostB = new WebGLHost(1280, 720, {
        canvas: canvasB,
        renderer: rendererB,
        doc: fakeDoc,
        idleTimeoutMs: 500,
        idleFrameIntervalMs: 100,
      });
      const fightScene = new FightScene();
      fightScene.attachHost(hostB);
      hostB.mountScene(fightScene);
      hostB.startLoop();
      for (let i = 0; i < 300; i += 1) {
        const elapsed = (i + 1) * (1000 / 60);
        nowMs = startB + elapsed;
        if (i % 2 === 0) fightScene.setTimeMs(elapsed);
        rafState.cb?.(nowMs);
      }
      assert.equal(fightSec4Draws, 60, `FightScene must stay 60 FPS hands-off in sec 4 (got ${fightSec4Draws})`);
      assert.equal(hostB.getThrottleState().idleThrottled, false);
      assert.equal(hostB.getThrottleState().skippedIdleFrames, 0);
      hostB.dispose();
    } finally {
      globalThis.requestAnimationFrame = origRaf;
      globalThis.cancelAnimationFrame = origCaf;
      performance.now = origNow;
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
      Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
    }
  });

  it("RC-W6BT152-02: state-driven MapProgressiveCache.hasPendingWork() handles >260ms chunk stall, 10Hz offset=30ms reveal, and >260ms manifest stall", async () => {
    const origFetch = globalThis.fetch;
    const origCreateBitmap = (globalThis as { createImageBitmap?: unknown }).createImageBitmap;
    const origImage = globalThis.Image;
    const origDoc = globalThis.document;
    const origNow = performance.now.bind(performance);
    let nowMs = 1000;
    performance.now = () => nowMs;

    class MockImg {
      onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => { this.onerror?.(); }); }
    }
    Object.defineProperty(globalThis, "Image", { value: MockImg, configurable: true, writable: true });
    Object.defineProperty(globalThis, "document", {
      value: {
        createElement: () => ({ width: 0, height: 0, getContext: () => null }),
        documentElement: { lang: "en" },
      },
      configurable: true,
      writable: true,
    });
    Object.defineProperty(globalThis, "createImageBitmap", {
      value: async () => ({ width: 64, height: 64, close() {} }),
      configurable: true,
      writable: true,
    });

    const manifestPayload = { chunk_tiles: 32, px_per_tile: 48, pad: 24, cols: 16, rows: 12 };
    const getChunkMeshes = (threeScene: THREE.Scene): THREE.Mesh[] =>
      threeScene.children.filter((c): c is THREE.Mesh => c instanceof THREE.Mesh && c.userData["chunk"] === true);

    try {
      // --- Case A: Chunk batch finishes while tab hidden / >260ms stall ---
      resetPaperHiManifestCacheForTest();
      let chunkFetchResolvers: Array<() => void> = [];
      globalThis.fetch = ((input: string | URL | Request) => {
        const url = String(input);
        if (url.includes("/paper_hi/manifest.json")) {
          return Promise.resolve(new Response(JSON.stringify(manifestPayload), { status: 200 }));
        }
        if (url.includes("/paper_hi/near_")) {
          return new Promise<Response>((resolve) => {
            chunkFetchResolvers.push(() => resolve(new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 })));
          });
        }
        return Promise.resolve(new Response(null, { status: 404 }));
      }) as typeof fetch;

      const scopeA = new ResourceScope();
      const sceneA = new THREE.Scene();
      const camA = new THREE.PerspectiveCamera(45, 16 / 9, 0.05, 200);
      const rendererA = makeFakeRenderer();
      const mapA = new MapScene();
      mapA.setRenderer(rendererA);
      mapA.mount(scopeA, sceneA, camA);
      // Snap immediately to near zoom (pxPerTile=16) so multiple chunks (>4) are in view with no active glide.
      mapA.setReducedMotion(true);
      mapA.focusTile([270, 180], 16);
      mapA.setReducedMotion(false);
      // Flush manifest promise, then frame so batch 1 (4 chunks) starts.
      await new Promise((r) => setTimeout(r, 10));
      mapA.frame(rendererA, sceneA, camA);
      assert.equal(chunkFetchResolvers.length, 4, "batch 1 must queue 4 parallel chunks");

      // Complete batch 1 at t = 1000.
      const batch1 = chunkFetchResolvers.splice(0);
      for (const resolve of batch1) resolve();
      await new Promise((r) => setTimeout(r, 20));
      assert.equal(mapA.getCacheStats()?.paperActive, 4);
      assert.equal(mapA.getCacheStats()?.loading, 0);

      // Simulate >260 ms frame stall / hidden tab (jump straight to t = 1400).
      nowMs = 1400;
      mapA.frame(rendererA, sceneA, camA);
      const visibleChunksA = getChunkMeshes(sceneA).filter((m) => m.visible);
      assert.equal(visibleChunksA.length, 4, "Case A: all 4 ready chunks must become visible after >260 ms stall");
      for (const m of visibleChunksA) {
        const mat = m.material as THREE.ShaderMaterial;
        assert.equal(mat.uniforms["uLandAlpha"]?.value, 1, "Case A: chunk alpha must reach 1.0");
      }
      assert.ok(chunkFetchResolvers.length > 0, "Case A: next batch of chunks in view must begin loading");

      // Drain remaining chunks and verify interactive drops back to false after final reveal.
      for (let round = 0; round < 10 && chunkFetchResolvers.length > 0; round += 1) {
        const pending = chunkFetchResolvers.splice(0);
        for (const resolve of pending) resolve();
        await new Promise((r) => setTimeout(r, 15));
        nowMs += 400;
        mapA.frame(rendererA, sceneA, camA);
      }
      nowMs += 400;
      mapA.frame(rendererA, sceneA, camA);
      assert.equal(mapA.isInteractive(), false, "Case A: calm idle must resume once all chunks finish revealing");
      mapA.dispose();
      scopeA.dispose();

      // --- Case B: 10 Hz idle throttle during REVEAL_MS with offset = 30 ms ---
      resetPaperHiManifestCacheForTest();
      nowMs = 1000;
      chunkFetchResolvers = [];
      globalThis.fetch = ((input: string | URL | Request) => {
        const url = String(input);
        if (url.includes("/paper_hi/manifest.json")) {
          return Promise.resolve(new Response(JSON.stringify(manifestPayload), { status: 200 }));
        }
        if (url.includes("/paper_hi/near_")) {
          return new Promise<Response>((resolve) => {
            chunkFetchResolvers.push(() => resolve(new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 })));
          });
        }
        return Promise.resolve(new Response(null, { status: 404 }));
      }) as typeof fetch;

      const scopeB = new ResourceScope();
      const sceneB = new THREE.Scene();
      const camB = new THREE.PerspectiveCamera(45, 16 / 9, 0.05, 200);
      const rendererB = makeFakeRenderer();
      const mapB = new MapScene();
      mapB.setRenderer(rendererB);
      mapB.mount(scopeB, sceneB, camB);
      // Tight zoom at tile (48, 48) -> fits inside 1 chunk (32x32 tiles) at 40 px/tile (32x18 tile viewport).
      mapB.setReducedMotion(true);
      mapB.focusTile([48, 48], 40);
      mapB.setReducedMotion(false);
      await new Promise((r) => setTimeout(r, 10));
      mapB.frame(rendererB, sceneB, camB);
      assert.ok(chunkFetchResolvers.length >= 1 && chunkFetchResolvers.length <= 4, "Case B: single-batch chunks queued");

      // Complete chunks at offset = 30 ms (t = 1030).
      nowMs = 1030;
      for (const resolve of chunkFetchResolvers.splice(0)) resolve();
      await new Promise((r) => setTimeout(r, 15));
      assert.equal(mapB.isInteractive(), true, "Case B: mapScene must report interactive while reveal pending");

      // Step on 100 ms ticks: 1100 (70/180), 1200 (170/180 = 0.9444), 1300 (270/180 -> 1.0).
      nowMs = 1100;
      mapB.frame(rendererB, sceneB, camB);
      assert.equal(mapB.isInteractive(), true, "Case B: still interactive at t=1100 (revealT < 1)");
      nowMs = 1200;
      mapB.frame(rendererB, sceneB, camB);
      assert.equal(mapB.isInteractive(), true, "Case B: still interactive at t=1200 (revealT = 0.9444 < 1)");
      nowMs = 1300;
      mapB.frame(rendererB, sceneB, camB);
      const chunksB = getChunkMeshes(sceneB).filter((m) => m.visible);
      assert.ok(chunksB.length >= 1);
      for (const m of chunksB) {
        const mat = m.material as THREE.ShaderMaterial;
        assert.equal(mat.uniforms["uLandAlpha"]?.value, 1, "Case B: alpha must converge to 1.0 instead of freezing at 0.9444");
      }
      assert.equal(mapB.isInteractive(), false, "Case B: isInteractive() must return false once reveal completes");
      mapB.dispose();
      scopeB.dispose();

      // --- Case C: manifest.json resolves while hidden / >260ms stall ---
      resetPaperHiManifestCacheForTest();
      nowMs = 1000;
      const manifestGate: { resolve: (() => void) | null } = { resolve: null };
      let chunkFetchesC = 0;
      globalThis.fetch = ((input: string | URL | Request) => {
        const url = String(input);
        if (url.includes("/paper_hi/manifest.json")) {
          return new Promise<Response>((resolve) => {
            manifestGate.resolve = () => resolve(new Response(JSON.stringify(manifestPayload), { status: 200 }));
          });
        }
        if (url.includes("/paper_hi/near_")) {
          chunkFetchesC += 1;
          return new Promise<Response>(() => {});
        }
        return Promise.resolve(new Response(null, { status: 404 }));
      }) as typeof fetch;

      const scopeC = new ResourceScope();
      const sceneC = new THREE.Scene();
      const camC = new THREE.PerspectiveCamera(45, 16 / 9, 0.05, 200);
      const rendererC = makeFakeRenderer();
      const mapC = new MapScene();
      mapC.setRenderer(rendererC);
      mapC.mount(scopeC, sceneC, camC);
      mapC.setReducedMotion(true);
      mapC.focusTile([270, 180], 16);
      mapC.setReducedMotion(false);
      assert.ok(manifestGate.resolve !== null, "Case C: manifest fetch must be in flight");
      manifestGate.resolve();
      await new Promise((r) => setTimeout(r, 15));
      // Stall >260 ms before next frame.
      nowMs = 1400;
      mapC.frame(rendererC, sceneC, camC);
      assert.ok(chunkFetchesC > 0 && (mapC.getCacheStats()?.loading ?? 0) > 0, "Case C: chunks must start loading after >260 ms manifest stall");
      mapC.dispose();
      scopeC.dispose();
    } finally {
      resetPaperHiManifestCacheForTest();
      globalThis.fetch = origFetch;
      Object.defineProperty(globalThis, "createImageBitmap", { value: origCreateBitmap, configurable: true, writable: true });
      Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
      performance.now = origNow;
    }
  });

  it("RC-W6BT152-03: wakes idle WebGLHost on document pointerdown & requestDirtyRender(), and resets ripple clock on reducedMotion toggle", async () => {
    const origRaf = globalThis.requestAnimationFrame;
    const origCaf = globalThis.cancelAnimationFrame;
    const origNow = performance.now.bind(performance);
    let nowMs = 1000;
    let rafId = 0;
    const rafState: { cb: FrameRequestCallback | null } = { cb: null };
    globalThis.requestAnimationFrame = (cb) => {
      rafId += 1;
      rafState.cb = cb;
      return rafId;
    };
    globalThis.cancelAnimationFrame = () => {
      rafState.cb = null;
    };
    performance.now = () => nowMs;

    try {
      const canvasEm = makeEmitter();
      const docEm = makeEmitter();
      const fakeDoc = Object.assign(Object.create(null) as Document, {
        hidden: false,
        addEventListener: docEm.addEventListener.bind(docEm),
        removeEventListener: docEm.removeEventListener.bind(docEm),
      });
      const fakeCanvas = makeFakeCanvas(canvasEm);
      const host = new WebGLHost(1280, 720, {
        canvas: fakeCanvas,
        renderer: makeFakeRenderer(8, fakeCanvas),
        doc: fakeDoc,
        idleTimeoutMs: 500,
        idleFrameIntervalMs: 100,
      });
      const realMapScene = new MapScene();
      const fakeRenderer = makeFakeRenderer(8, fakeCanvas);
      realMapScene.setRenderer(fakeRenderer);
      const origFetch = globalThis.fetch;
      const origImg = globalThis.Image;
      const origDocGlobal = globalThis.document;
      globalThis.fetch = (() => Promise.resolve(new Response(null, { status: 404 }))) as typeof fetch;
      class NoopImg {
        onerror: (() => void) | null = null;
        set src(_v: string) { queueMicrotask(() => { this.onerror?.(); }); }
      }
      Object.defineProperty(globalThis, "Image", { value: NoopImg, configurable: true, writable: true });
      Object.defineProperty(globalThis, "document", {
        value: { createElement: () => ({ width: 0, height: 0, getContext: () => null }), documentElement: { lang: "en" } },
        configurable: true,
        writable: true,
      });
      try {
        host.mountScene(realMapScene);
        const coord = createMapLoopCoordinator(host, () => realMapScene);
        host.startLoop();

        // Enter idle throttling past 500 ms.
        nowMs += 600;
        rafState.cb?.(nowMs);
        assert.equal(host.getThrottleState().idleThrottled, true);

        // 1. Document pointerdown (HUD button above canvas) must wake host immediately.
        docEm.emit("pointerdown");
        assert.equal(host.getThrottleState().idleThrottled, false, "document pointerdown must wake idle WebGLHost");

        // Re-enter idle after timeout.
        nowMs += 600;
        rafState.cb?.(nowMs);
        assert.equal(host.getThrottleState().idleThrottled, true);

        // 2. MapLoopCoordinator.requestDirtyRender() while loop running must wake idle WebGLHost.
        coord.requestDirtyRender();
        assert.equal(host.getThrottleState().idleThrottled, false, "requestDirtyRender() must wake idle WebGLHost");

        // 3. Calm idle resumes once idleTimeoutMs elapses with no events.
        nowMs += 600;
        rafState.cb?.(nowMs);
        assert.equal(host.getThrottleState().idleThrottled, true);

        // 4. Active travel ripple keeps MapScene.isInteractive() true and expires back to false.
        realMapScene.setSnapshot({
          year: 200,
          season: 0,
          lens: "sect_realms",
          player_tile: [100, 100],
          abode_tile: null,
          provinces: [],
          places: [],
          travelers: [],
          outliner_items: [],
          sect_labels: {},
          region_labels: {},
        });
        assert.equal(realMapScene.isInteractive(), false);
        realMapScene.setSnapshot({
          year: 200,
          season: 0,
          lens: "sect_realms",
          player_tile: [110, 100],
          abode_tile: null,
          provinces: [],
          places: [],
          travelers: [],
          outliner_items: [],
          sect_labels: {},
          region_labels: {},
        });
        assert.equal(realMapScene.isInteractive(), true, "active travel ripple must keep MapScene interactive");
        realMapScene.update(1.2, 1.2);
        assert.equal(realMapScene.isInteractive(), false, "expired travel ripple must return MapScene to calm idle");
        host.dispose();
        await new Promise((r) => setTimeout(r, 20));
      } finally {
        await new Promise((r) => setTimeout(r, 20));
        globalThis.fetch = origFetch;
        Object.defineProperty(globalThis, "Image", { value: origImg, configurable: true, writable: true });
        Object.defineProperty(globalThis, "document", { value: origDocGlobal, configurable: true, writable: true });
      }

      // 4. NIT-3 + hasActiveRipples(): setReducedMotion(true) resets lastTime=0 so post-toggle ripple plays & expires on schedule.
      const scope = new ResourceScope();
      const accScene = new THREE.Scene();
      const accents = new MapAliveAccents(scope, accScene);
      accents.update(50.0, 12);
      accents.setReducedMotion(true);
      accents.setReducedMotion(false);
      accents.triggerRipple(120, 120, false);
      accents.update(0.1, 12);
      const rippleMesh = accScene.children[2] as THREE.InstancedMesh;
      const rippleData = rippleMesh.geometry.getAttribute("aRing") as THREE.InstancedBufferAttribute;
      assert.equal(rippleData.getX(0), 0, "NIT-3: startTime after reducedMotion reset must be 0, not stale 50");
      assert.equal(accents.hasActiveRipples(), true);
      accents.update(1.0, 12);
      assert.equal(accents.hasActiveRipples(), false, "ripple must expire on schedule without locking 60 FPS");
      scope.dispose();
    } finally {
      globalThis.requestAnimationFrame = origRaf;
      globalThis.cancelAnimationFrame = origCaf;
      performance.now = origNow;
    }
  });

  it("RC-W6BT152-04 + NIT-4: TERRAIN_FRAG has 0 discard, createSlot() sets Early-Z/anisotropy & CPU alpha cull, and flipbook drawKey tracks size/grid", async () => {
    // 1. Zero discard in TERRAIN_FRAG unlocks hardware coarse Hi-Z on both chunk and base terrain passes.
    assert.equal(/\bdiscard\b/.test(TERRAIN_FRAG), false, "TERRAIN_FRAG must contain zero discard statements for coarse Hi-Z");

    // 2. MapProgressiveCache.createSlot() configures Early-Z + 8x anisotropy directly without enableChunkEarlyZ(), and CPU-culls alpha <= 0.004.
    const origFetch = globalThis.fetch;
    const origCreateBitmap = (globalThis as { createImageBitmap?: unknown }).createImageBitmap;
    const origNow = performance.now.bind(performance);
    let nowMs = 5000;
    performance.now = () => nowMs;
    resetPaperHiManifestCacheForTest();
    globalThis.fetch = ((input: string | URL | Request) => {
      const url = String(input);
      if (url.includes("/paper_hi/manifest.json")) {
        return Promise.resolve(new Response(JSON.stringify({ chunk_tiles: 32, px_per_tile: 48, pad: 24, cols: 16, rows: 12 }), { status: 200 }));
      }
      return Promise.resolve(new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 }));
    }) as typeof fetch;
    Object.defineProperty(globalThis, "createImageBitmap", {
      value: async () => ({ width: 64, height: 64, close() {} }),
      configurable: true,
      writable: true,
    });

    try {
      const scope = new ResourceScope();
      const scene = new THREE.Scene();
      const terrainMat = scope.createShaderMaterial({ vertexShader: TERRAIN_VERT, fragmentShader: TERRAIN_FRAG, uniforms: {} });
      const renderer = makeFakeRenderer(16);
      const cache = new MapProgressiveCache(scope, scene, terrainMat, renderer);
      const view = { centerTileX: 48, centerTileY: 48, pxPerTile: 40, viewportW: 640, viewportH: 360 };
      cache.updateCamera(view); // kicks manifest
      await new Promise((r) => setTimeout(r, 10));
      cache.updateCamera(view); // creates chunk slot(s) & loads
      await new Promise((r) => setTimeout(r, 20));

      const chunkMeshes = scene.children.filter((c): c is THREE.Mesh => c instanceof THREE.Mesh && c.userData["chunk"] === true);
      assert.ok(chunkMeshes.length >= 1);
      const chunkMesh = chunkMeshes[0]!;
      const mat = chunkMesh.material as THREE.ShaderMaterial;
      assert.equal(mat.depthTest, true, "createSlot() must enable depthTest directly");
      assert.equal(mat.depthWrite, true, "createSlot() must enable depthWrite directly");
      assert.equal(mat.depthFunc, THREE.LessEqualDepth, "createSlot() must set LessEqualDepth directly");
      assert.equal((mat.uniforms["uLandTex"]?.value as THREE.Texture).anisotropy, 8, "createSlot() must apply 8x anisotropy");

      // At exact ready timestamp (revealT === 0 -> nextAlpha === 0 <= 0.004), CPU visibility cull must hide mesh while hasPendingWork() stays true!
      cache.updateCamera(view);
      assert.equal(chunkMesh.visible, false, "zero-alpha chunk at revealT=0 must be CPU-culled");
      assert.equal(cache.hasPendingWork(), true, "hasPendingWork() must stay true while revealT=0");

      // After REVEAL_MS (180ms), chunk becomes visible at full alpha and hasPendingWork() clears.
      nowMs += 200;
      cache.updateCamera(view);
      assert.equal(chunkMesh.visible, true, "chunk must become visible once reveal completes");
      assert.equal(mat.uniforms["uLandAlpha"]?.value, 1);
      assert.equal(cache.hasPendingWork(), false);
      cache.dispose();
      scope.dispose();
    } finally {
      resetPaperHiManifestCacheForTest();
      globalThis.fetch = origFetch;
      Object.defineProperty(globalThis, "createImageBitmap", { value: origCreateBitmap, configurable: true, writable: true });
      performance.now = origNow;
    }

    // 3. MapAliveLayer.attach() forwards renderer so alive VFX textures receive anisotropy=8 (NIT-1).
    const origImageAlive = (globalThis as { Image?: unknown }).Image;
    const origDocAlive = globalThis.document;
    class LoadedAliveImg {
      onload: (() => void) | null = null;
      onerror: (() => void) | null = null;
      crossOrigin = "";
      decoding = "async";
      width = 32;
      height = 32;
      naturalWidth = 32;
      naturalHeight = 32;
      set src(_v: string) { queueMicrotask(() => { this.onload?.(); }); }
    }
    (globalThis as { Image?: unknown }).Image = LoadedAliveImg;
    Object.defineProperty(globalThis, "document", {
      value: {
        createElement: () => ({
          width: 32,
          height: 32,
          getContext: () => ({
            imageSmoothingQuality: "high",
            fillStyle: "",
            fillRect() {},
            drawImage() {},
          }),
        }),
      },
      configurable: true,
      writable: true,
    });
    try {
      const aliveScope = new ResourceScope();
      const aliveScene = new THREE.Scene();
      const aliveRenderer = makeFakeRenderer(16);
      const aliveLayer = new MapAliveLayer(aliveScope, aliveScene, aliveRenderer);
      await new Promise((r) => setTimeout(r, 20));
      const mistInstanced = aliveScene.children.find(
        (c): c is THREE.InstancedMesh => c instanceof THREE.InstancedMesh && c.renderOrder === MAP_RENDER_ORDER.mist,
      );
      assert.ok(mistInstanced !== undefined);
      const mistMat = mistInstanced.material as THREE.ShaderMaterial;
      assert.equal((mistMat.uniforms["uTex"]?.value as THREE.Texture).anisotropy, 8, "MapAliveLayer.attach() must pass renderer for anisotropy=8");
      assert.equal(aliveLayer.hasActiveRipples(), false);
      aliveScope.dispose();
    } finally {
      if (origImageAlive === undefined) delete (globalThis as { Image?: unknown }).Image;
      else (globalThis as { Image?: unknown }).Image = origImageAlive;
      Object.defineProperty(globalThis, "document", { value: origDocAlive, configurable: true, writable: true });
    }

    // 4. NIT-4: drawFlipbookCanvasFrame redraws when canvas dimensions change.
    const origImage = (globalThis as { Image?: unknown }).Image;
    const loadedImgs: Array<{ onload: (() => void) | null; src: string }> = [];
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
      set src(v: string) { this._src = v; loadedImgs.push(this); }
    }
    (globalThis as { Image?: unknown }).Image = MockImage;
    try {
      clearFlipbookCanvasCache();
      let drawImageCalls = 0;
      const fakeCtx = {
        clearRect() {},
        drawImage() { drawImageCalls += 1; },
        getImageData: () => ({ data: new Uint8ClampedArray(16 * 16 * 4).fill(220) }),
        putImageData() {},
        save() {},
        restore() {},
        fillRect() {},
        globalCompositeOperation: "source-over",
        globalAlpha: 1,
        fillStyle: "",
      };
      const fakeDoc = Object.assign(Object.create(null) as Document, {
        createElement: () => ({ width: 16, height: 16, getContext: () => fakeCtx }),
      });
      prebakeFlipbookSheets(fakeDoc, ["/assets/vfx/flipbooks/heal_lotus_bloom.webp"]);
      loadedImgs[0]?.onload?.();
      const destCanvas = Object.assign(Object.create(null) as HTMLCanvasElement, {
        width: 128, height: 128, isConnected: true, ownerDocument: fakeDoc, getContext: () => fakeCtx,
      });
      drawImageCalls = 0;
      drawFlipbookCanvasFrame(destCanvas, "/assets/vfx/flipbooks/heal_lotus_bloom.webp", 0.5, 4, 4, 1);
      const after128 = drawImageCalls;
      destCanvas.width = 256;
      destCanvas.height = 256;
      drawFlipbookCanvasFrame(destCanvas, "/assets/vfx/flipbooks/heal_lotus_bloom.webp", 0.5, 4, 4, 1);
      assert.ok(drawImageCalls > after128, "NIT-4: resized destination canvas must invalidate drawKey and redraw");
    } finally {
      clearFlipbookCanvasCache();
      if (origImage === undefined) delete (globalThis as { Image?: unknown }).Image;
      else (globalThis as { Image?: unknown }).Image = origImage;
    }
  });
});
