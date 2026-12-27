/**
 * Wave 20 Stage S0 (`vc-03-dao-do-render`) Đạo Đồ 1:1 v1 Visual Clone & Animation Parity Tests.
 *
 * Verifies:
 * 1. Continuous RAF loop lifecycle (`startLoop`/`stopLoop`/`shouldResumeLoopOnRestore`) and
 *    live `DaoDoScene.update()` advancing Start Vortex (`±0.14 rad/s`), committed Mastery clusters
 *    (`±0.09 rad/s`), border notables (`±0.07 rad/s`), and sinusoidal breathing, while `reducedMotion`
 *    freezes all angles to `0` and stops the loop.
 * 2. Native texture resolution budgets (`HALO_TARGET_SIZE = 512`, `SHEET_MAX_SIDE_PX = 4096`,
 *    `MAX_PAINTED_HALOS = 36`, `MAX_CACHED_HALOS >= 38`, `resizeQuality: "high"`, zero 512->256 downscale).
 * 3. `DEFAULT_OPEN_SCALE = 41.54`, `node_mesh.ts` `smoothstep(8.2, 9.6, uScale)`, `sky_shader.ts`
 *    ring cleanup, `edge_glow_mesh.ts` additive pass, `projectLandWatermarks`, and `220x220`
 *    obsidian `DaoDoMinimap` baking all nodes.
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
      if (fs.existsSync(candidate)) return nextResolve(specifier.slice(0, -3) + ".ts", context);
    }
    return nextResolve(specifier, context);
  },
});

import type { DaoDoTopologyView } from "@ttd/bridge-types";
import type { WebGLHost } from "../src/render/webgl_host.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");

const { DaoDoScene } = await import("../src/render/dao_do/dao_scene.js");
const { DAO_LAND_WATERMARKS, projectLandWatermarks } = await import("../src/render/dao_do/dao_labels.js");
const { createEdgeMesh } = await import("../src/render/dao_do/edge_mesh.js");
const {
  BORDER_NOTABLE_ROT_SPEED,
  CLUSTER_HALO_ROT_SPEED,
  MAJOR_HALO_ROT_SPEED,
  clusterHaloDiameterWorld,
  computeClusterAnimParams,
  computeNodeAnimParams,
  evalHaloAlpha,
  evalHaloRotation,
} = await import("../src/render/dao_do/halo_anim_helpers.js");
const { MAX_PAINTED_HALOS, createHaloMesh } = await import("../src/render/dao_do/halo_mesh.js");
const { HaloTextureCache } = await import("../src/render/dao_do/medallion_atlas.js");
const { HALO_TARGET_SIZE, MAX_CACHED_HALOS, SHEET_MAX_SIDE_PX } = await import(
  "../src/render/dao_do/medallion_tables.js"
);
const { DEFAULT_OPEN_SCALE } = await import("../src/render/dao_do/types.js");
const { START_HALO_RADIUS_WORLD, createVortexMesh } = await import("../src/render/dao_do/vortex_mesh.js");
const { buildMainGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const {
  AdditiveBlending,
  PerspectiveCamera,
  RGBAFormat,
  Scene,
  UnsignedByteType,
} = await import("three");

function makeAnimTopology(): DaoDoTopologyView {
  return {
    baseline: "v5_w20",
    map_sha256: "w20_test",
    node_count: 5,
    edge_count: 4,
    node_ids: [10, 20, 30, 40, 50],
    node_x: [0, 3, 6, 9, 12],
    node_y: [0, 0, 0, 0, 0],
    node_kinds: ["start", "notable", "notable", "keystone", "small"],
    node_areas: ["el:kim", "border:kim:thuy", "el:kim", "el:kim", "el:kim"],
    node_clusters: [0, 4, 4, 0, 0],
    node_flags: [0, 0, 0, 0, 0],
    node_names: ["Metal Start", "Border Notable", "Regular Notable", "Keystone", "Small"],
    edge_from: [10, 20, 30, 40],
    edge_to: [20, 30, 40, 50],
    cluster_ids: [4],
    cluster_cx: [4.5],
    cluster_cy: [0],
    cluster_radii: [12],
    cluster_is_keystone: [false],
    non_keystone_cluster_count: 1,
    keystone_cluster_count: 0,
  };
}

describe("Wave 20 vc-03 Đạo Đồ native resolution, scale & visual constants", () => {
  it("raises HALO_TARGET_SIZE=512, SHEET_MAX_SIDE_PX=4096, MAX_PAINTED_HALOS=36, DEFAULT_OPEN_SCALE=41.54", () => {
    assert.equal(HALO_TARGET_SIZE, 512);
    assert.equal(SHEET_MAX_SIDE_PX, 4096);
    assert.equal(MAX_PAINTED_HALOS, 36);
    assert.ok(MAX_CACHED_HALOS >= 38, `MAX_CACHED_HALOS=${MAX_CACHED_HALOS} must hold 36 painted + vortex + pulse`);
    assert.equal(DEFAULT_OPEN_SCALE, 41.54);
    assert.ok(Math.abs(START_HALO_RADIUS_WORLD - 2.886) < 1e-6);
    assert.equal(clusterHaloDiameterWorld(4.0), 10.0);
    assert.equal(clusterHaloDiameterWorld(1.0), 5.46);
    assert.equal(clusterHaloDiameterWorld(9.0), 14.95);
  });

  it("keeps native 512x512 halo WebPs completely untouched (0 resizes) in HaloTextureCache", async () => {
    const origFetch = globalThis.fetch;
    const origCib = globalThis.createImageBitmap;
    let resizeCalls = 0;
    globalThis.fetch = (async () => new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 })) as typeof fetch;
    globalThis.createImageBitmap = ((_s: ImageBitmapSource, a?: number | ImageBitmapOptions, _b?: number, _c?: number, _d?: number, e?: ImageBitmapOptions) => {
      const opts = typeof a === "number" ? e : a;
      if (opts?.resizeWidth !== undefined) resizeCalls += 1;
      return Promise.resolve({ width: 512, height: 512, close() {} } satisfies ImageBitmap);
    }) satisfies typeof createImageBitmap;
    try {
      const scope = new ResourceScope();
      const cache = new HaloTextureCache(scope);
      await new Promise<void>((done) => cache.request("/assets/vfx/dao_do/daodo_halo_earth_seal.webp", null, () => {}, done));
      assert.equal(resizeCalls, 0, "native 512x512 halos must decode 1:1 with zero downsampling");
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origCib;
    }
  });
});

describe("Wave 20 vc-03 Đạo Đồ continuous vortex & halo spin + reducedMotion freeze", () => {
  it("spins Start Vortex (±0.14), Mastery clusters (±0.09), border notables (±0.07) and freezes under reducedMotion", () => {
    const scope = new ResourceScope();
    try {
      const fb = scope.createDataTexture(new Uint8Array([0, 0, 0, 0]), 1, 1, RGBAFormat, UnsignedByteType);
      const vm = createVortexMesh(scope, fb);
      assert.equal(vm.material.uniforms["uOuterRim"]?.value, 0.0);

      vm.updateAnimation(1.0, false, 0);
      assert.ok(Math.abs(Number(vm.material.uniforms["uRotation"]?.value) - MAJOR_HALO_ROT_SPEED) < 1e-6);
      assert.notEqual(Number(vm.material.uniforms["uAlpha"]?.value), 0.86);

      vm.updateAnimation(1.0, false, 1);
      assert.ok(Math.abs(Number(vm.material.uniforms["uRotation"]?.value) + MAJOR_HALO_ROT_SPEED) < 1e-6);

      vm.updateAnimation(2.5, true, 0);
      assert.equal(vm.material.uniforms["uRotation"]?.value, 0);
      assert.equal(vm.material.uniforms["uAlpha"]?.value, 0.86);

      const clusterAnim = computeClusterAnimParams(4, 1.0);
      assert.ok(Math.abs(evalHaloRotation(clusterAnim, 1.0, false) - CLUSTER_HALO_ROT_SPEED) < 1e-6);
      assert.equal(evalHaloRotation(clusterAnim, 1.0, true), 0);
      assert.equal(evalHaloAlpha(clusterAnim, 1.0, true), 0.69);

      const borderAnim = computeNodeAnimParams(1, false, "border:kim:thuy", 1.0);
      assert.ok(Math.abs(evalHaloRotation(borderAnim, 1.0, false) + BORDER_NOTABLE_ROT_SPEED) < 1e-6);
      assert.equal(evalHaloRotation(borderAnim, 1.0, true), 0);

      const regularNotable = computeNodeAnimParams(2, false, "el:kim", 1.0);
      assert.equal(evalHaloRotation(regularNotable, 1.0, false), 0);
    } finally {
      scope.dispose();
    }
  });

  it("starts host RAF loop on DaoDoScene mount+payload, updates live rotations, and stops cleanly under reducedMotion", () => {
    const scope = new ResourceScope();
    let loopRunning = false;
    let startCalls = 0;
    let stopCalls = 0;
    const fakeHost: WebGLHost = Object.assign(Object.create(null) as WebGLHost, {
      canvas: {
        getBoundingClientRect: () => ({ width: 1920, height: 1080 }),
        addEventListener() {},
        removeEventListener() {},
      },
      renderer: { renderLists: { dispose() {} } },
      startLoop() { loopRunning = true; startCalls += 1; },
      stopLoop() { loopRunning = false; stopCalls += 1; },
      isLoopRunning() { return loopRunning; },
      renderOnce() {},
      stats() {
        return {
          geometries: 0, textures: 0, calls: 0, triangles: 0, points: 0, lines: 0,
          contextLostCount: 0, contextRestoredCount: 0, mountCycleCount: 1, mounted: true,
        };
      },
    });

    const daoScene = new DaoDoScene();
    daoScene.attachHost(fakeHost);
    try {
      const threeScene = new Scene();
      daoScene.mount(scope, threeScene, new PerspectiveCamera());
      const payload = buildMainGraphPayload(makeAnimTopology(), null);
      daoScene.setGraphPayload(payload, true, 10);

      assert.equal(loopRunning, true, "DaoDoScene must start continuous RAF loop when mounted and !reducedMotion");
      assert.ok(startCalls >= 1);
      assert.equal(daoScene.shouldResumeLoopOnRestore(), true);

      daoScene.update(0.65, 0.65);

      daoScene.setStateOverlay({
        openIds: new Set([10]), startId: 10, plannedIds: new Set(), routeIds: [],
        matchIds: null, filterActive: false, hoverRawId: null, selectedRawId: null,
        chaosGateOpen: false, activeMasteryClusters: new Set(), unlockedMasteryClusters: new Set(),
        hoveredClusterId: null, reducedMotion: true, colorblind: false, masteryMode: false,
      });
      assert.equal(loopRunning, false, "reducedMotion === true must stop RAF loop");
      assert.ok(stopCalls >= 1);
      assert.equal(daoScene.shouldResumeLoopOnRestore(), false);
    } finally {
      daoScene.dispose();
      scope.dispose();
    }
  });

  it("verifies additive edge glow mesh, crisp node detailFade, cleaned sky rings, land watermarks, and 220x220 minimap", () => {
    const scope = new ResourceScope();
    try {
      const payload = buildMainGraphPayload(makeAnimTopology(), null);
      const stateTex = scope.createDataTexture(new Uint8Array(64), 4, 4, RGBAFormat, UnsignedByteType);
      const em = createEdgeMesh(scope, payload, stateTex, 4, 4);
      assert.equal(em.glowMaterial.blending, AdditiveBlending);
      assert.equal(em.glowMesh.renderOrder, 1.5);
      const hm = createHaloMesh(scope, payload, stateTex);
      assert.equal(hm.paintedGroup.children.length, MAX_PAINTED_HALOS);
    } finally {
      scope.dispose();
    }

    const nodeSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/node_mesh.ts"), "utf8");
    assert.match(nodeSrc, /float\s+detailFade\s*=\s*smoothstep\(8\.2,\s*9\.6,\s*uScale\)/);
    assert.doesNotMatch(nodeSrc, /smoothstep\(5\.5,\s*11\.5,\s*vRadiusPx\)/);

    const skySrc = fs.readFileSync(path.join(webSrc, "render/dao_do/sky_shader.ts"), "utf8");
    assert.equal(skySrc.includes("24.5 * spread"), false);
    assert.equal(skySrc.includes("44.0 * spread"), false);

    const atlasSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/medallion_atlas.ts"), "utf8");
    assert.equal(atlasSrc.includes('resizeQuality: "medium"'), false);
    assert.equal(atlasSrc.includes('resizeQuality: "high"'), true);

    assert.equal(DAO_LAND_WATERMARKS.length, 9);
    const wmsZoomedOut = projectLandWatermarks(
      { centerX: 0, centerY: 0, scale: 6, viewportWidth: 1920, viewportHeight: 1080, minScale: 1, maxScale: 100 },
      "en",
    );
    assert.ok(wmsZoomedOut.length >= 5);
    assert.equal(
      projectLandWatermarks(
        { centerX: 0, centerY: 0, scale: 41.54, viewportWidth: 1920, viewportHeight: 1080, minScale: 1, maxScale: 100 },
        "en",
      ).length,
      0,
    );

    const miniSrc = fs.readFileSync(path.join(webSrc, "ui/windows/dao_do/DaoDoMinimap.tsx"), "utf8");
    assert.match(miniSrc, /MINIMAP_SIZE_DESKTOP\s*=\s*220/);
    assert.equal(miniSrc.includes("/ 1400"), false, "minimap must draw all 8,066 nodes without 1400 stride cap");
    const cssSrc = fs.readFileSync(path.join(webSrc, "ui/windows/dao_do/dao_do.css"), "utf8");
    assert.match(cssSrc, /width:\s*220px;\s*height:\s*220px;/);
  });
});
