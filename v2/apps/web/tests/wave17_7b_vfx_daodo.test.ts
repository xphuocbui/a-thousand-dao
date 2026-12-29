/**
 * Wave 17 Sub-Lane `7B-vfx-daodo` Mandatory P1 Regression Test Suite
 *
 * Covers ALL 3 P1 RCs from `production/qa/swarm-audit-r10/consolidated/M4_RENDER_UI.md`:
 * - `RC17-7B-01` (`IC-W17-M4-INT-01`): `dao_events.ts` interactive-focus guard + unwired-callback
 *   non-swallow + `DaoDoScene.bindCanvasEvents` forwarding `{ onCenterOpen, onActivateSelected, onStepSelection }`.
 * - `RC17-7B-02`: Đạo Đồ Celestial Astrolabe v1 visual parity (`sky_shader.ts`, `way_graph.ts`,
 *   `edge_mesh.ts`, `halo_mesh.ts`, `vortex_mesh.ts`).
 * - `RC17-7B-03`: Fight Arena forward-offset ward domes (`fight_scene_stage.ts`) eliminating opponent
 *   frame glow seam + balanced medium portrait card proportions (`fight_scene.ts`).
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

import type { DaoDoTopologyView, FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import type { Vector2 as ThreeVector2, WebGLRenderer } from "three";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");
const vfxRecipes = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "assets/data/vfx_recipes.json"), "utf8"),
) as VfxRecipesBundle;

const { isInteractiveActionTarget } = await import("../src/render/dao_do/dao_events.js");
const { DaoDoScene } = await import("../src/render/dao_do/dao_scene.js");
const { createEdgeMesh } = await import("../src/render/dao_do/edge_mesh.js");
const { createHaloMesh } = await import("../src/render/dao_do/halo_mesh.js");
const {
  EDGE_FLAG_CURVED,
  EDGE_FLAG_MOTIF,
  EDGE_FLAG_TRUNK,
  VISUAL_SPREAD,
} = await import("../src/render/dao_do/types.js");
const { createVortexMesh } = await import("../src/render/dao_do/vortex_mesh.js");
const { buildMainGraphPayload, parseEdgeStyles } = await import("../src/render/dao_do/way_graph.js");
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { applyStageAndForegroundShaders } = await import("../src/render/fight/fight_scene_stage.js");
const { PORTRAIT_CARD_H, PORTRAIT_CARD_W } = await import("../src/render/fight/fighter_visual.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const {
  PerspectiveCamera,
  RGBAFormat,
  Scene,
  UnsignedByteType,
  Vector2,
  WebGLRenderer: WebGLRendererCtor,
} = await import("three");

function makeSampleMainTopology(): DaoDoTopologyView {
  return {
    baseline: "v5_w17",
    map_sha256: "w17_test",
    node_count: 8,
    edge_count: 7,
    node_ids: [10, 20, 30, 40, 50, 60, 70, 80],
    node_x: [0, 5, 10, 15, 20, 0, 10, 20],
    node_y: [0, 0, 0, 0, 0, 10, 10, 10],
    node_kinds: ["start", "road", "road", "notable", "keystone", "small", "small", "small"],
    node_areas: ["exact", "el:tho", "el:tho", "el:tho", "el:tho", "el:tho", "el:tho", "el:tho"],
    node_clusters: [0, 0, 2, 2, 0, 0, 0, 0],
    node_flags: [0, 0, 0, 0, 0, 0, 0, 0],
    node_names: ["Start", "R1", "R2", "Notable", "Keystone", "S1", "S2", "S3"],
    edge_from: [10, 20, 30, 40, 50, 60, 70],
    edge_to: [20, 30, 40, 50, 60, 70, 80],
    cluster_ids: [2, 5],
    cluster_cx: [10, 20],
    cluster_cy: [0, 10],
    cluster_radii: [12, 12],
    cluster_is_keystone: [false, false],
    non_keystone_cluster_count: 2,
    keystone_cluster_count: 0,
  };
}

function makeFightRow(
  overrides: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">,
): LogRowDto {
  return {
    other: overrides.side === "A" ? "B" : "A",
    hit_kind: "art",
    values: [25, 20, 180, 100, 200, 100, 0, 0, 0, 0],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...overrides,
  };
}

function makeFightPlayback(rows: LogRowDto[]): FightPlaybackView {
  return {
    fight_id: "w17-7b-fight",
    seed: "17",
    win_code: "A",
    ending: 0,
    duration_ms: 4000,
    side_a: {
      side: "A", person_id: "p_a", name: "Cultivator A", realm_index: 2, portrait_path: null,
      element: "metal", hp_max: 200, qi_max: 120, hp_end: 160, qi_end: 80,
      dealt: 120, healed: 0, ward_paid: 10, down: false, fled: false,
    },
    side_b: {
      side: "B", person_id: "p_b", name: "Cultivator B", realm_index: 2, portrait_path: null,
      element: "fire", hp_max: 200, qi_max: 120, hp_end: 120, qi_end: 60,
      dealt: 60, healed: 0, ward_paid: 20, down: false, fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
  };
}

describe("RC17-7B-01 (IC-W17-M4-INT-01): DaoDoScene keyboard forwarding & interactive focus guard", () => {
  function withMockWindowAndDoc(
    run: (env: {
      setActiveElement: (el: Record<string, unknown> | null) => void;
      dispatchKey: (
        key: string,
        opts?: { shiftKey?: boolean; target?: Record<string, unknown> | null },
        onBubble?: (ev: KeyboardEvent) => void,
      ) => { stopped: boolean; bubbleReached: boolean };
    }) => void,
  ): void {
    const captureListeners: Array<(ev: KeyboardEvent) => void> = [];
    const g = globalThis as { window?: unknown; document?: unknown };
    const origWin = g.window;
    const origDoc = g.document;
    let activeEl: Record<string, unknown> | null = { tagName: "BODY", tabIndex: -1 };

    g.window = {
      addEventListener(type: string, cb: (ev: KeyboardEvent) => void, capture?: boolean) {
        if (type === "keydown" && capture === true) captureListeners.push(cb);
      },
      removeEventListener(type: string, cb: (ev: KeyboardEvent) => void, capture?: boolean) {
        if (type === "keydown" && capture === true) {
          const idx = captureListeners.indexOf(cb);
          if (idx >= 0) captureListeners.splice(idx, 1);
        }
      },
    };
    g.document = {
      get activeElement() {
        return activeEl;
      },
    };

    try {
      run({
        setActiveElement(el) {
          activeEl = el;
        },
        dispatchKey(key, opts, onBubble) {
          let stopped = false;
          let bubbleReached = false;
          const ev = Object.assign(Object.create(null) as KeyboardEvent, {
            key,
            shiftKey: opts?.shiftKey === true,
            ctrlKey: false,
            metaKey: false,
            altKey: false,
            defaultPrevented: false,
            target: opts?.target ?? activeEl,
            stopImmediatePropagation() {
              stopped = true;
            },
          });
          for (const fn of [...captureListeners]) {
            fn(ev);
            if (stopped) break;
          }
          if (!stopped) {
            bubbleReached = true;
            onBubble?.(ev);
          }
          return { stopped, bubbleReached };
        },
      });
    } finally {
      if (origWin === undefined) delete g.window; else g.window = origWin;
      if (origDoc === undefined) delete g.document; else g.document = origDoc;
    }
  }

  it("forwards Home, Enter, P, and Shift+Arrow* via DaoDoScene.bindCanvasEvents when body/canvas has focus", () => {
    withMockWindowAndDoc(({ setActiveElement, dispatchKey }) => {
      const canvas = Object.assign(Object.create(null) as HTMLCanvasElement, {
        addEventListener() {},
        removeEventListener() {},
      });
      const scene = new DaoDoScene();
      const scope = new ResourceScope();
      let centered = 0;
      let activated = 0;
      const steps: Array<readonly [number, number]> = [];

      scene.bindCanvasEvents(canvas, scope, {
        isInteractive: () => true,
        onCenterOpen: () => { centered += 1; },
        onActivateSelected: () => { activated += 1; },
        onStepSelection: (dx, dy) => { steps.push([dx, dy]); },
      });

      setActiveElement({ tagName: "BODY", tabIndex: -1 });
      assert.equal(dispatchKey("Home").stopped, true);
      assert.equal(dispatchKey("Enter").stopped, true);
      assert.equal(dispatchKey("p").stopped, true);
      assert.equal(dispatchKey("ArrowRight", { shiftKey: true }).stopped, true);
      assert.equal(dispatchKey("ArrowLeft", { shiftKey: true }).stopped, true);
      assert.equal(dispatchKey("ArrowUp", { shiftKey: true }).stopped, true);
      assert.equal(dispatchKey("ArrowDown", { shiftKey: true }).stopped, true);

      assert.equal(centered, 1);
      assert.equal(activated, 2);
      assert.deepEqual(steps, [[1, 0], [-1, 0], [0, -1], [0, 1]]);

      // Canvas element focus still permits canvas keyboard shortcuts.
      setActiveElement({ tagName: "CANVAS", tabIndex: 0 });
      assert.equal(dispatchKey("Enter").stopped, true);
      assert.equal(activated, 3);

      scope.dispose();
    });
  });

  it("never swallows Enter/P/Home on focused DaoDoMinimap [role='button'] or interactive toolbar controls", () => {
    withMockWindowAndDoc(({ setActiveElement, dispatchKey }) => {
      const canvas = Object.assign(Object.create(null) as HTMLCanvasElement, {
        addEventListener() {},
        removeEventListener() {},
      });
      const scene = new DaoDoScene();
      const scope = new ResourceScope();
      let centered = 0;
      let activated = 0;

      scene.bindCanvasEvents(canvas, scope, {
        onCenterOpen: () => { centered += 1; },
        onActivateSelected: () => { activated += 1; },
      });

      // Simulated DaoDoMinimap: <div role="button" tabIndex={0}>
      const minimapBtn = {
        tagName: "DIV",
        tabIndex: 0,
        getAttribute(attr: string) {
          if (attr === "role") return "button";
          if (attr === "tabindex") return "0";
          return null;
        },
      };
      setActiveElement(minimapBtn);
      let minimapEnterCount = 0;
      const enterRes = dispatchKey("Enter", { target: minimapBtn }, (ev) => {
        if (ev.key === "Enter") minimapEnterCount += 1;
      });
      assert.equal(enterRes.stopped, false, "Enter on focused DaoDoMinimap must not be swallowed");
      assert.equal(enterRes.bubbleReached, true);
      assert.equal(minimapEnterCount, 1, "minimap bubble-phase keydown listener must receive Enter");
      assert.equal(activated, 0);

      assert.equal(dispatchKey("Home", { target: minimapBtn }).stopped, false);
      assert.equal(dispatchKey("p", { target: minimapBtn }).stopped, false);
      assert.equal(centered, 0);
      assert.equal(activated, 0);

      // Native <button>, nested <span> inside <button>, <a href>, and [role="tab"] are all guarded.
      const nativeBtn = { tagName: "BUTTON", tabIndex: 0 };
      const nestedSpan = { tagName: "SPAN", tabIndex: -1, parentElement: nativeBtn };
      const linkEl = { tagName: "A", href: "#wiki", getAttribute: (a: string) => (a === "href" ? "#wiki" : null) };
      const tabEl = { tagName: "DIV", getAttribute: (a: string) => (a === "role" ? "tab" : null) };

      for (const el of [nativeBtn, nestedSpan, linkEl, tabEl]) {
        assert.equal(isInteractiveActionTarget(el), true);
        setActiveElement(el);
        const res = dispatchKey("Enter", { target: el });
        assert.equal(res.stopped, false);
        assert.equal(res.bubbleReached, true);
      }
      assert.equal(activated, 0);

      scope.dispose();
    });
  });

  it("stays backwards-compatible with bare isInteractive function and does not swallow unwired callbacks", () => {
    withMockWindowAndDoc(({ setActiveElement, dispatchKey }) => {
      const canvas = Object.assign(Object.create(null) as HTMLCanvasElement, {
        addEventListener() {},
        removeEventListener() {},
      });
      const scene = new DaoDoScene();
      const scope = new ResourceScope();

      // Backwards-compatible legacy 3rd-arg signature: `() => boolean` (no callbacks wired).
      scene.bindCanvasEvents(canvas, scope, () => true);

      setActiveElement({ tagName: "BODY", tabIndex: -1 });
      assert.equal(dispatchKey("Home").stopped, false, "unwired Home must not call stopImmediatePropagation");
      assert.equal(dispatchKey("Enter").stopped, false, "unwired Enter must not call stopImmediatePropagation");
      assert.equal(dispatchKey("p").stopped, false, "unwired P must not call stopImmediatePropagation");
      assert.equal(
        dispatchKey("ArrowRight", { shiftKey: true }).stopped,
        false,
        "unwired Shift+Arrow must not call stopImmediatePropagation",
      );
      // Built-in non-shifted Arrow pan still handles and stops propagation.
      assert.equal(dispatchKey("ArrowRight").stopped, true);

      scope.dispose();
    });
  });
});

describe("RC17-7B-02: Đạo Đồ v1 Celestial Astrolabe visual parity", () => {
  it("sky_shader.ts restores midnight-indigo sky, warm nebulae, delicate brass hairlines, and excludes Wu Xing starts from Chaos voidMask", () => {
    const skySrc = fs.readFileSync(path.join(webSrc, "render/dao_do/sky_shader.ts"), "utf8");

    // 1. Midnight-indigo sky center gradient (`>= 0.05` red, `>= 0.08` green, `>= 0.14` blue-slate).
    const gradMatch = skySrc.match(
      /vec3\s+col\s*=\s*mix\(\s*vec3\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*([0-9.]+)\s*\)/,
    );
    assert.ok(gradMatch !== null, "expected sky center gradient mix()");
    assert.ok(Number(gradMatch[1]) >= 0.05, `center red ${gradMatch[1]} too dark`);
    assert.ok(Number(gradMatch[2]) >= 0.08, `center green ${gradMatch[2]} too dark`);
    assert.ok(Number(gradMatch[3]) >= 0.14, `center blue ${gradMatch[3]} too dark`);

    // 2. Chaos voidMask outer radius strictly excludes Wu Xing start radius (27.0 * spread = 35.1) and < 30.0 * spread.
    const voidMatch = skySrc.match(
      /voidMask\s*=\s*1\.0\s*-\s*smoothstep\(\s*([0-9.]+)\s*\*\s*spread\s*,\s*([0-9.]+)\s*\*\s*spread\s*,\s*rWorld\s*\)/,
    );
    assert.ok(voidMatch !== null, "expected spread-scaled voidMask smoothstep");
    const voidInner = Number(voidMatch[1]);
    const voidOuter = Number(voidMatch[2]);
    assert.ok(voidInner < voidOuter, "smoothstep edges must be strictly ascending");
    assert.ok(voidOuter < 30.0, `voidMask outer ${voidOuter} * spread must be < 30.0 * spread`);
    assert.ok(
      voidOuter * VISUAL_SPREAD < 27.0 * VISUAL_SPREAD,
      `voidMask outer (${(voidOuter * VISUAL_SPREAD).toFixed(2)}) must exclude Wu Xing start orbit (35.1)`,
    );

    // 3. Oracle-aligned elemental nebulae (0.11..0.12), astrolabe rings (0.115 / sealOuter 0.145), and stars (0.42 / 0.68).
    assert.match(skySrc, /sealOuter\s*=[\s\S]*?\*\s*0\.145/);
    assert.match(skySrc, /abs\(rWorld\s*-\s*68\.0\s*\*\s*spread\)[\s\S]*?\*\s*0\.115/);
    assert.match(skySrc, /nebulaContrib\([\s\S]*?fireTint\s*,\s*0\.1[12]/);
    assert.match(skySrc, /starLayer\([\s\S]*?0\.42\s*,\s*motion/);
    assert.match(skySrc, /starLayer\([\s\S]*?0\.68\s*,\s*motion/);
  });

  it("way_graph.ts removes synthetic isSpineTrunk white spokes and sets EDGE_FLAG_TRUNK only on explicit luminous motif edges", () => {
    const topo = makeSampleMainTopology();
    // Edge 0: 10(start)->20(road) uncolored
    // Edge 1: 20(road)->30(road) uncolored
    // Edge 2: 30(road)->40(notable) uncolored
    // Edge 3: 40(notable)->50(keystone) uncolored
    // Edge 4: 50(keystone)->60(small) uncolored curved arc only
    // Edge 5: 60(small)->70(small) colored dark crimson motif (lum < 195)
    // Edge 6: 70(small)->80(small) luminous ivory curved motif (lum >= 195)
    const styles = parseEdgeStyles({
      colors: {
        "60:70": "b43c28",
        "70:80": "faf6e8",
      },
      arcs: {
        "50:60": [10, 5],
        "70:80": [15, 0],
      },
    });

    const withStyles = buildMainGraphPayload(topo, styles);
    for (let i = 0; i <= 4; i += 1) {
      const fl = withStyles.edgeFlags[i] ?? 0;
      assert.equal((fl & EDGE_FLAG_TRUNK) !== 0, false, `uncolored edge ${i} must NOT set EDGE_FLAG_TRUNK`);
      assert.equal((fl & EDGE_FLAG_MOTIF) !== 0, false, `uncolored edge ${i} must NOT set EDGE_FLAG_MOTIF`);
    }

    const darkMotifFlags = withStyles.edgeFlags[5] ?? 0;
    assert.equal((darkMotifFlags & EDGE_FLAG_MOTIF) !== 0, true, "colored motif edge sets EDGE_FLAG_MOTIF");
    assert.equal((darkMotifFlags & EDGE_FLAG_TRUNK) !== 0, false, "dark motif (lum < 195) does NOT set EDGE_FLAG_TRUNK");

    const lumMotifFlags = withStyles.edgeFlags[6] ?? 0;
    assert.equal((lumMotifFlags & EDGE_FLAG_MOTIF) !== 0, true, "luminous motif edge sets EDGE_FLAG_MOTIF");
    assert.equal((lumMotifFlags & EDGE_FLAG_TRUNK) !== 0, true, "luminous motif (lum >= 195) sets EDGE_FLAG_TRUNK");
    assert.equal((lumMotifFlags & EDGE_FLAG_CURVED) !== 0, true, "curved luminous motif sets EDGE_FLAG_CURVED");

    // Without edgeStyles, zero synthetic trunks are created.
    const noStyles = buildMainGraphPayload(topo, null);
    for (let i = 0; i < noStyles.edgeCount; i += 1) {
      assert.equal((noStyles.edgeFlags[i] ?? 0) & EDGE_FLAG_TRUNK, 0);
    }

    const wayGraphSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/way_graph.ts"), "utf8");
    assert.equal(wayGraphSrc.includes("isSpineTrunk"), false, "synthetic isSpineTrunk must be deleted");
  });

  it("edge_mesh.ts restores v1 calligraphic pure-white/gold pathways + additive beam glow, and vortex_mesh disables synthetic uOuterRim", () => {
    const edgeSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/edge_mesh.ts"), "utf8");
    assert.match(edgeSrc, /clamp\(uScale\s*\*\s*0\.085,\s*1\.15,\s*4\.6\)/, "v1 base spoke width formula");
    assert.match(edgeSrc, /clamp\(uScale\s*\*\s*0\.105,\s*1\.35,\s*4\.6\)/, "v1 motif/trunk width formula");
    assert.match(edgeSrc, /clamp\(uScale\s*\*\s*0\.16,\s*2\.0,\s*6\.2\)/, "v1 molten-gold open width formula");
    assert.match(edgeSrc, /vec3\(0\.278,\s*0\.235,\s*0\.176\)/, "v1 #473C2D antique bronze base spoke tint");
    assert.match(edgeSrc, /vec3\(1\.0,\s*1\.0,\s*1\.0\)/, "pure white unwashed luminous trunk");

    // Verify CPU fallback colors and additive glow mesh on createEdgeMesh.
    const scope = new ResourceScope();
    try {
      const payload = buildMainGraphPayload(makeSampleMainTopology(), null);
      const stateTex = scope.createDataTexture(new Uint8Array(64), 4, 4, RGBAFormat, UnsignedByteType);
      const em = createEdgeMesh(scope, payload, stateTex, 4, 4);
      assert.deepEqual([em.edgeBytes[0], em.edgeBytes[1], em.edgeBytes[2]], [71, 60, 45]);
      assert.equal(em.glowMesh.renderOrder, 1.5);

      // halo_mesh.ts suppresses locked clusters outside Mastery Mode (T-154 keeps unlocked ones softly visible) and warms toward antique gold.
      const haloSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/halo_mesh.ts"), "utf8");
      assert.match(haloSrc, /if\s*\(\s*uMasteryMode\s*<\s*0\.5\s*&&\s*stateCode\s*<\s*1\.5\s*\)\s*discard\s*;/);
      assert.match(haloSrc, /vec3\(0\.94,\s*0\.82,\s*0\.48\)/);

      const fbTex = scope.createDataTexture(new Uint8Array([0, 0, 0, 0]), 1, 1, RGBAFormat, UnsignedByteType);
      const hm = createHaloMesh(scope, payload, fbTex);
      hm.uploadClusters(payload, {
        openIds: new Set([10]), startId: 10, plannedIds: new Set(), routeIds: [],
        matchIds: null, filterActive: false, hoverRawId: null, selectedRawId: null,
        chaosGateOpen: false,
        activeMasteryClusters: new Set([5]),
        unlockedMasteryClusters: new Set([2]),
        hoveredClusterId: null, reducedMotion: false, colorblind: false, masteryMode: false,
      });
      hm.syncCamera(0, 0, 41.54, 1280, 720, false);
      assert.equal(hm.material?.uniforms["uMasteryMode"]?.value, 0);
      const clusterData = hm.clusterTex?.image.data as Uint8Array;
      assert.equal(clusterData[0], 2, "Cluster 2 unlocked-uncommitted encodes stateCode 2 (> 1.5 -> soft halo outside Mastery Mode)");
      assert.equal(clusterData[4], 3, "Cluster 5 committed encodes stateCode 3 (> 2.5 -> visible)");

      // vortex_mesh.ts sets uAlpha=0.86, uGain=1.05, and removes blurry synthetic uOuterRim (0.0).
      const vm = createVortexMesh(scope, fbTex);
      assert.equal(vm.material.uniforms["uAlpha"]?.value, 0.86);
      assert.equal(vm.material.uniforms["uGain"]?.value, 1.05);
      assert.equal(vm.material.uniforms["uOuterRim"]?.value, 0.0);
      assert.equal(vm.pulseMaterial.uniforms["uOuterRim"]?.value, 0.0);
    } finally {
      scope.dispose();
    }
  });
});

describe("RC17-7B-03: Fight Arena ward dome forward offset & balanced portrait card proportions", () => {
  it("offsets wardA/wardB inward toward center stage (±0.64 * PORTRAIT_CARD_W) and extends vertical span to 4.55 * cardScale", () => {
    const pb = makeFightPlayback([
      makeFightRow({ index: 0, t_ms: 0, kind: "effect", side: "A", other: null, name: "ward_raise:standing:0", values: [120, -1, 0, 120, 1] }),
      makeFightRow({ index: 1, t_ms: 0, kind: "effect", side: "B", other: null, name: "ward_raise:standing:0", values: [120, -1, 0, 120, 1] }),
    ]);
    const frame = evalFightFrame(pb, vfxRecipes, 100, { reducedMotion: false });
    assert.equal(frame.sideAWard.active, true);
    assert.equal(frame.sideBWard.active, true);

    const scope = new ResourceScope();
    try {
      const bank = createFightMeshBank(scope, new Scene());
      const px = scope.createDataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType);
      applyStageAndForegroundShaders({
        bank,
        f: frame,
        sideAPos: { x: -5, y: 0 },
        sideBPos: { x: 5, y: 0 },
        cardScale: 1.0,
        cardFramePx: new Vector2(240, 320),
        elapsedSeconds: 0.5,
        reducedMotion: false,
        colorblind: false,
        koActive: false,
        ensureTex: () => px,
        aspectOf: () => 1,
        sizeOf: () => [64, 64],
      });

      const wardA = bank.meshes.get("wardA");
      const wardB = bank.meshes.get("wardB");
      assert.ok(wardA !== undefined && wardB !== undefined);
      assert.equal(wardA.visible, true);
      assert.equal(wardB.visible, true);

      const expectedOffset = PORTRAIT_CARD_W * 0.64;
      assert.ok(wardA.position.x > -5 + 1.4, `wardA.x=${wardA.position.x} must offset right toward center`);
      assert.ok(Math.abs(wardA.position.x - (-5 + expectedOffset)) < 1e-6);
      assert.ok(wardB.position.x < 5 - 1.4, `wardB.x=${wardB.position.x} must offset left toward center`);
      assert.ok(Math.abs(wardB.position.x - (5 - expectedOffset)) < 1e-6);
      assert.ok(wardA.scale.y > 4.4 && wardB.scale.y > 4.4, "ward vertical span must exceed frameMesh height (4.12)");
      assert.ok(Math.abs(wardB.scale.y - 4.55) < 1e-6);
      assert.ok(Math.abs(wardB.scale.x - 3.4) < 1e-6);

      // Verify proportional scaling at smaller cardScale = 0.85.
      applyStageAndForegroundShaders({
        bank,
        f: frame,
        sideAPos: { x: -5, y: 0 },
        sideBPos: { x: 5, y: 0 },
        cardScale: 0.85,
        cardFramePx: new Vector2(204, 272),
        elapsedSeconds: 0.5,
        reducedMotion: false,
        colorblind: false,
        koActive: false,
        ensureTex: () => px,
        aspectOf: () => 1,
        sizeOf: () => [64, 64],
      });
      assert.ok(Math.abs(wardB.position.x - (5 - expectedOffset * 0.85)) < 1e-6);
      assert.ok(Math.abs(wardB.scale.y - 4.55 * 0.85) < 1e-6);
    } finally {
      scope.dispose();
    }
  });

  it("tightens FightScene portrait cardScale <= 1.08 (targetCardH = 0.50) across 1080p and 720p while keeping fight_scene.ts <= 600 LOC", () => {
    const fightScenePath = path.join(webSrc, "render/fight/fight_scene.ts");
    const fightSceneSrc = fs.readFileSync(fightScenePath, "utf8");
    const loc = fightSceneSrc.split("\n").length;
    assert.ok(loc <= 600, `fight_scene.ts LOC=${loc} exceeded 600 hard cap`);
    assert.match(fightSceneSrc, /const\s+targetCardH\s*=\s*visibleHalfY\s*\*\s*2\s*\*\s*0\.50\s*;/);
    assert.match(fightSceneSrc, /Math\.min\(\s*1\.08\s*,\s*Math\.max\(\s*0\.76\s*,\s*targetCardH\s*\/\s*PORTRAIT_CARD_H\s*\)\s*\)/);

    const g = globalThis as { document?: unknown; Image?: unknown };
    const origDoc = g.document;
    const origImg = g.Image;
    g.document = { createElement: () => ({ width: 256, height: 340, getContext: () => null }) };
    g.Image = class {
      onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => this.onerror?.()); }
    };

    const scope = new ResourceScope();
    const scene = new FightScene();
    try {
      const threeScene = new Scene();
      const camera = new PerspectiveCamera(42, 16 / 9, 0.1, 100);
      scene.mount(scope, threeScene, camera);

      for (const [w, h] of [[1920, 680], [1920, 1080], [1280, 720]] as const) {
        const fakeRenderer: WebGLRenderer = Object.assign(
          Object.create(WebGLRendererCtor.prototype) as WebGLRenderer,
          {
            domElement: { addEventListener() {}, removeEventListener() {} },
            getSize(target: ThreeVector2) {
              target.set(w, h);
              return target;
            },
            render() {},
          },
        );
        scene.frame(fakeRenderer, threeScene, camera);
        const [visA, visB] = scene.getFighterVisuals();
        assert.ok(visA !== null && visB !== null);
        // Estimate portrait card height via anchor span (head to feet = 0.76 * PORTRAIT_CARD_H * cardScale).
        const headA = visA.anchor("head");
        const feetA = visA.anchor("feet");
        const inferredScale = (headA.y - feetA.y) / (PORTRAIT_CARD_H * 0.76);
        assert.ok(inferredScale >= 0.75 && inferredScale <= 1.0801, `${w}x${h}: cardScale=${inferredScale} out of [0.76, 1.08]`);
      }
    } finally {
      scene.dispose();
      scope.dispose();
      if (origDoc === undefined) delete g.document; else g.document = origDoc;
      if (origImg === undefined) delete g.Image; else g.Image = origImg;
    }
  });
});
