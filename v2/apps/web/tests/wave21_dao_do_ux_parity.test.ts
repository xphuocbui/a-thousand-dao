/**
 * Wave 21 Stage S2 (`w21-05-dao-do`) Đạo Đồ Sharpness, Load Order, Pathway Gamma,
 * Tooltip Chain, Docked Inspector, Minimap, Camera Glide, Toolbar & WayGlimpse Tests.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";

const STUB_EXPORTS: Readonly<Record<string, string>> = {
  "/WindowTooltipPortal.js": "export const closeAllWindowTooltips = () => {};",
  "/window_runtime.js":
    "export const fetchWindowTooltip = async () => null; export const getCachedWindowTooltip = () => null; export const getWindowL10n = () => undefined; export const useWindowLocale = () => 'en'; export const closeActiveFullScreen = () => {};",
  "/escape_guard.js": "export const useFullScreenEscUnwind = () => {};",
  "/UncontrolledTextInput.js": "export const UncontrolledTextInput = () => null;",
  "/DaoDoToolbarGroups.js":
    "export const DaoBtnIcon = () => null; export const DaoPointsAndMasteryGroups = () => null; export const DaoRichTooltip = () => null; export const DaoStartRow = () => null; export const DaoTabsGroup = () => null; export const DaoToolbarGroup = () => null;",
};

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    for (const suffix of Object.keys(STUB_EXPORTS)) {
      if (specifier.endsWith(suffix)) {
        return { url: `ttd-stub:${suffix}`, shortCircuit: true };
      }
    }
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.resolve(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.resolve(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("ttd-stub:")) {
      const key = url.slice("ttd-stub:".length);
      return { format: "module", shortCircuit: true, source: STUB_EXPORTS[key] ?? "" };
    }
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const raw = fs.readFileSync(fileURLToPath(url), "utf8");
      const out = ts.transpileModule(raw, {
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", shortCircuit: true, source: out.outputText };
    }
    return nextLoad(url, context);
  },
});

import type { DaoDoTopologyView, SettingsView, TooltipView } from "@ttd/bridge-types";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");
const readWeb = (rel: string): string => fs.readFileSync(path.join(webSrc, rel), "utf8");

const { DaoCameraController } = await import("../src/render/dao_do/dao_camera.js");
const {
  AMBIENT_LANDMARK_MIN_SCALE,
  MAX_AMBIENT_LANDMARK_LABELS,
  projectVisibleLabels,
} = await import("../src/render/dao_do/dao_labels.js");
const { EDGE_SEGMENTS, calibrateMotifPigment } = await import("../src/render/dao_do/edge_mesh.js");
const { MedallionAtlasLoader, SHEET_LOAD_ORDER } = await import("../src/render/dao_do/medallion_atlas.js");
const { buildMainGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { TooltipChain } = await import("../src/ui/tooltip/tooltip_chain.js");
const {
  createEmptyDaoPointerHit,
  openDaoHoverTooltipRoot,
  settingsToTooltipConfig,
  stepDaoTooltipTick,
} = await import("../src/ui/windows/dao_do/dao_tooltip_helper.js");
const { filterVisibleStartOptions, resolveStartOptions } = await import(
  "../src/ui/windows/dao_do/DaoDoToolbar.js"
);
const { formatDaoAreaSlug } = await import("../src/ui/windows/dao_do/dao_filters.js");
const { MINIMAP_DOT_ALPHA } = await import("../src/ui/windows/dao_do/DaoDoMinimap.js");

describe("W21-05-01: Sheet 0 hero priority, bounded 2-way decode & X/4 progress", () => {
  it("prioritizes sheet 0 first in SHEET_LOAD_ORDER and reports 1..4 progress with 2-way concurrency", async () => {
    assert.deepEqual([...SHEET_LOAD_ORDER], [0, 3, 1, 2]);
    const origFetch = globalThis.fetch;
    const origCib = globalThis.createImageBitmap;
    const startedDecodeOrder: number[] = [];
    let inFlightDecodes = 0;
    let peakInFlight = 0;

    globalThis.fetch = (async (input: RequestInfo | URL) => {
      const url = typeof input === "string" ? input : input instanceof URL ? input.href : input.url;
      const m = /di-sheet-(\d)/.exec(url);
      const idx = m !== null ? Number(m[1]) : 0;
      return new Response(new Uint8Array([idx]), { status: 200 });
    }) as typeof fetch;

    globalThis.createImageBitmap = (async (src: ImageBitmapSource) => {
      const buf = new Uint8Array(await (src as Blob).arrayBuffer());
      const idx = buf[0] ?? 0;
      startedDecodeOrder.push(idx);
      inFlightDecodes += 1;
      peakInFlight = Math.max(peakInFlight, inFlightDecodes);
      await new Promise((r) => setTimeout(r, 8));
      inFlightDecodes -= 1;
      return { width: 512, height: 512, close() {} } satisfies ImageBitmap;
    }) as typeof createImageBitmap;

    const scope = new ResourceScope();
    try {
      const loader = new MedallionAtlasLoader(scope);
      const progressCalls: Array<readonly [number, number]> = [];
      const readyIndices: number[] = [];
      await loader.loadSheets(
        {
          sheets: [0, 1, 2, 3].map((i) => ({
            file: `di-sheet-${i}.webp`,
            url: `/assets/icons/dao_do/game/di-sheet-${i}.webp`,
            width: 512,
            height: 512,
          })),
          holeByFrame: {},
          atlas: new Map(),
          nodes: new Map(),
          keystones: [],
          effects: [],
          caps: [],
          notables: [],
          statc: [],
        },
        null,
        (idx) => readyIndices.push(idx),
        (loaded, total) => progressCalls.push([loaded, total]),
      );

      assert.equal(startedDecodeOrder[0], 0, "di-sheet-0 must start decoding first");
      assert.equal(startedDecodeOrder[1], 3, "di-sheet-3 must decode concurrently alongside sheet 0");
      assert.equal(peakInFlight, 2, "decode concurrency must be bounded to 2");
      assert.equal(readyIndices.length, 4);
      assert.deepEqual(progressCalls, [[1, 4], [2, 4], [3, 4], [4, 4]]);
    } finally {
      scope.dispose();
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origCib;
    }

    const useSceneSrc = readWeb("ui/windows/dao_do/use_dao_scene.ts");
    assert.match(useSceneSrc, /Loading medallions \$\{loaded\}\/\$\{total\}\.\.\./);
  });
});

describe("W21-05-02: Pathway shader gamma, calibrated pigments & EDGE_SEGMENTS >= 16", () => {
  it("raises EDGE_SEGMENTS to 18, unifies colorspace_fragment, and calibrates neon Earth/Chaos pigments", () => {
    assert.ok(EDGE_SEGMENTS >= 16, `EDGE_SEGMENTS=${EDGE_SEGMENTS} must be >= 16`);
    const edgeSrc = readWeb("render/dao_do/edge_mesh.ts");
    const glowSrc = readWeb("render/dao_do/edge_glow_mesh.ts");
    assert.match(edgeSrc, /#include <colorspace_fragment>/);
    assert.match(glowSrc, /#include <colorspace_fragment>/);
    assert.match(edgeSrc, /vec3 toLin\(vec3 srgb\)/);
    assert.match(glowSrc, /vec3 toLin\(vec3 srgb\)/);

    // Raw Earth #eedd44 ([238, 221, 68]) is tamed away from neon yellow toward warm ivory-brass.
    const [er, eg, eb] = calibrateMotifPigment(238, 221, 68, true);
    assert.ok(eb >= 140, `calibrated Earth blue=${eb} must be lifted out of garish yellow`);
    const earthLum = 0.2126 * er + 0.7152 * eg + 0.0722 * eb;
    assert.ok(earthLum >= 220, `calibrated Earth trunk lum=${earthLum.toFixed(1)} must preserve luma > 200 parity`);

    // Raw Chaos #ff44ee ([255, 68, 238]) is tamed toward refined plum-amethyst.
    const [, cg] = calibrateMotifPigment(255, 68, 238, false);
    assert.ok(cg >= 115, `calibrated Chaos green=${cg} must tame raw neon magenta`);

    // Pure white trunk stays bright luminous ivory-white.
    const [wr, wg, wb] = calibrateMotifPigment(255, 255, 255, true);
    assert.ok(wr >= 250 && wg >= 248 && wb >= 240);
  });
});

describe("W21-05-03: TooltipChain configure, RAF advance(dt), hover-into-tooltip & docked inspector", () => {
  it("configures TooltipChain from SettingsView and keeps hover tooltip alive across grace & tooltip entry", () => {
    const chain = new TooltipChain<TooltipView>();
    const cfg = settingsToTooltipConfig({
      tooltip_delay: 0.15,
      tooltip_lock_delay: 0.8,
      tooltip_close_grace: 0.35,
      tooltip_warm_window: 0.5,
      tooltip_depth_max: 5,
      tooltip_lock: ["timer", "middle", "click"],
    } as SettingsView);
    chain.configure(cfg);
    assert.equal(chain.delay, 0.15);
    assert.equal(chain.lockDelay, 0.8);
    assert.equal(chain.grace, 0.35);

    const hit = createEmptyDaoPointerHit();
    const tip: TooltipView = {
      key: "dao_node:69",
      title: "Earth Start",
      subtitle: "Dao Source · #69 · el:tho",
      body_markup: "Effect: [[earth_anchor|Earth Anchor]]",
      breakdown: null,
      wiki_slug: "dao_do/node_69",
    };
    assert.equal(openDaoHoverTooltipRoot(chain, hit, tip, false), true);
    assert.equal(chain.isOpen(), true);
    assert.equal(chain.isLocked(), false);

    // Pointer leaves canvas node (source cleared), moves toward tooltip for 0.15s (< 0.35s grace).
    hit.source = "";
    hit.content = null;
    for (let i = 0; i < 3; i += 1) stepDaoTooltipTick(chain, hit, 0.05);
    assert.equal(chain.isOpen(), true, "tooltip must stay open during grace window so cursor can enter card");

    // Pointer enters level-0 tooltip card: off timer resets, stays open and timer-locks after lockDelay.
    hit.level = 0;
    for (let i = 0; i < 18; i += 1) stepDaoTooltipTick(chain, hit, 0.05);
    assert.equal(chain.isOpen(), true);
    assert.equal(chain.isLocked(), true, "resting on tooltip card for lockDelay must lock level 0");

    // Unlocked tooltip closes cleanly once cursor leaves both node and tooltip past grace.
    chain.closeAll();
    openDaoHoverTooltipRoot(chain, hit, tip, false);
    hit.level = -1;
    hit.source = "";
    hit.content = null;
    for (let i = 0; i < 10; i += 1) stepDaoTooltipTick(chain, hit, 0.05);
    assert.equal(chain.isOpen(), false, "unlocked tooltip must close after grace when pointer leaves");

    const screenSrc = readWeb("ui/windows/dao_do/DaoDoScreen.tsx");
    assert.match(screenSrc, /useDaoHoverCard\(/);
    assert.match(screenSrc, /<DaoNodeHoverCard\b/);
    assert.doesNotMatch(screenSrc, /<TooltipLayer\b/);
    assert.doesNotMatch(screenSrc, /<DaoNodeInspector\b/);
    const cardSrc = readWeb("ui/windows/dao_do/DaoNodeHoverCard.tsx");
    assert.match(cardSrc, /data-testid="dao-node-hover-card"/);
    assert.match(cardSrc, /data-testid="btn-inspector-allocate"/);
    assert.match(cardSrc, /data-testid="btn-inspector-respec"/);
    assert.match(cardSrc, /formatDaoAreaSlug\(/);

    // W21b: Humanized localized Dao Do area slugs (zero raw el:tho leaks).
    assert.equal(formatDaoAreaSlug("el:tho", "en"), "Earth");
    assert.equal(formatDaoAreaSlug("el:kim", "en"), "Metal");
    assert.equal(formatDaoAreaSlug("el:thuy", "en"), "Water");
    assert.equal(formatDaoAreaSlug("el:moc", "en"), "Wood");
    assert.equal(formatDaoAreaSlug("el:hoa", "en"), "Fire");
    assert.equal(formatDaoAreaSlug("chaos", "en"), "Chaos");
    assert.equal(formatDaoAreaSlug("el:tho", "vi"), "Thổ");
    assert.equal(formatDaoAreaSlug("el:hoa", "zh_CN"), "火");
    assert.equal(formatDaoAreaSlug("border:kim:thuy", "en"), "Metal / Water");
  });
});

describe("W21-05-04..08 & Part 2 WayGlimpse: Minimap, Toolbar, Camera Glide, Toast Stack, Landmarks & Focus Trap", () => {
  it("fixes minimap content-box 220x220 + dim dot backdrop, toast stack separation, and reduced-motion CSS", () => {
    assert.equal(MINIMAP_DOT_ALPHA, 0.22); // T-154: backdrop only, marks and matches are drawn over it.
    const cssSrc = readWeb("ui/windows/dao_do/dao_do.css");
    assert.match(cssSrc, /\.dao-minimap\s*\{[\s\S]*?box-sizing:\s*content-box;[\s\S]*?width:\s*220px;\s*height:\s*220px;/);
    assert.match(cssSrc, /\.dao-minimap-canvas\s*\{[\s\S]*?image-rendering:\s*pixelated;/);
    assert.match(cssSrc, /\.dao-toast-stack\s*\{[\s\S]*?left:\s*16px;\s*bottom:\s*58px;/);
    // W21b/W24: .dao-chrome & .dao-tools-popover strictly stack above .dao-hover-card (z-index: 16).
    const chromeZ = Number(/\.dao-chrome\s*\{[\s\S]*?z-index:\s*(\d+)/.exec(cssSrc)?.[1] ?? "0");
    const toolsZ = Number(/\.dao-tools-popover\s*\{[\s\S]*?z-index:\s*(\d+)/.exec(cssSrc)?.[1] ?? "0");
    const cardZ = Number(/\.dao-hover-card\s*\{[\s\S]*?z-index:\s*(\d+)/.exec(cssSrc)?.[1] ?? "99");
    assert.ok(chromeZ > cardZ, `dao-chrome z-index (${chromeZ}) must exceed dao-hover-card (${cardZ})`);
    assert.ok(toolsZ > cardZ, `dao-tools-popover z-index (${toolsZ}) must exceed dao-hover-card (${cardZ})`);
    assert.match(cssSrc, /@media\s*\(prefers-reduced-motion:\s*reduce\)/);
    assert.match(cssSrc, /\[data-reduced-motion="true"\]\s*\.dao-pill-toggle input\[type="checkbox"\]::before/);
    assert.doesNotMatch(cssSrc, /rgba\(|rgb\(|hsl\(|#[0-9a-fA-F]{3,8}\b/);
  });

  it("exposes Earth/Metal/Water primary starts, keeps Respec mounted, adds Back to map & replaces raw checkmarks", () => {
    const topo: DaoDoTopologyView = {
      baseline: "v5_test",
      map_sha256: "sha",
      node_count: 5,
      edge_count: 0,
      node_ids: [0, 36, 69, 104, 133],
      node_x: [0, 1, 2, 3, 4],
      node_y: [0, 0, 0, 0, 0],
      node_kinds: ["start", "start", "start", "start", "start"],
      node_areas: ["chaos", "el:hoa", "el:tho", "el:kim", "el:thuy"],
      node_clusters: [0, 0, 0, 0, 0],
      node_flags: [0, 0, 0, 0, 0],
      node_names: ["Chaos start", "Fire start", "Earth start", "Metal start", "Water start"],
      edge_from: [],
      edge_to: [],
      cluster_ids: [],
      cluster_cx: [],
      cluster_cy: [],
      cluster_radii: [],
      cluster_is_keystone: [],
      non_keystone_cluster_count: 0,
      keystone_cluster_count: 0,
    };
    const starts = resolveStartOptions(topo);
    const filtered = filterVisibleStartOptions(starts, ["tho", "kim"], false, false);
    const keys = filtered.visible.map((s) => s.key);
    assert.ok(keys.includes("tho") && keys.includes("kim") && keys.includes("thuy"), "Earth/Metal/Water must all show on Row 3");
    assert.equal(keys.includes("hon_don"), false, "sealed Chaos start stays hidden");

    const tbSrc = readWeb("ui/windows/dao_do/DaoDoToolbar.tsx");
    const grpSrc = readWeb("ui/windows/dao_do/DaoDoToolbarGroups.tsx");
    assert.match(tbSrc, /data-testid="btn-dao-tools-menu"/);
    assert.match(tbSrc, /disabled=\{busy \|\| readOnly \|\| !canRespecSelected\}/);
    assert.match(grpSrc, /data-testid="btn-dao-back-map"/);
    assert.match(grpSrc, /<InlineSymbol id="check_done"/);
    assert.equal(grpSrc.includes("✓"), false, "zero raw Unicode checkmarks in DaoDoToolbarGroups");

    const modalSrc = readWeb("ui/windows/dao_do/WayGlimpseModal.tsx");
    const cardSrc = readWeb("ui/windows/dao_do/WayGlimpseCard.tsx");
    assert.match(modalSrc, /<RosewoodModalFrame[^>]*?\n\s+trapFocus\n/);
    assert.equal(modalSrc.includes('display: "contents"'), false, "the trap must sit on the real dialog box");
    assert.match(cardSrc, /<InlineSymbol id="check_done"/);
    assert.equal(cardSrc.includes("✓"), false, "zero raw Unicode checkmarks in WayGlimpseCard");
  });

  it("glides & applies pan inertia smoothly, snapping instantaneously under reducedMotion", () => {
    const cam = new DaoCameraController();
    cam.setViewport(1920, 1080);
    cam.setBounds({ minX: -200, maxX: 200, minY: -200, maxY: 200 });
    cam.focusWorld(0, 0, 20);

    // Smooth glide when reducedMotion === false.
    cam.startGlideTo(50, -30, 40, 0.2);
    assert.equal(cam.isAnimating(), true);
    assert.equal(cam.stepAnimation(0.05), true);
    const mid = cam.snapshot();
    assert.ok(mid.centerX > 1 && mid.centerX < 50, `mid.centerX=${mid.centerX} must ease smoothly`);
    for (let i = 0; i < 6; i += 1) cam.stepAnimation(0.05);
    assert.equal(cam.isAnimating(), false);
    assert.ok(Math.abs(cam.snapshot().centerX - 50) < 1e-3);

    // Damped pan inertia decays cleanly to rest.
    cam.applyPanImpulse(600, 0);
    assert.equal(cam.isAnimating(), true);
    const beforeX = cam.snapshot().centerX;
    assert.equal(cam.stepAnimation(0.04), true);
    assert.ok(cam.snapshot().centerX < beforeX, "positive screen drag velocity moves world center left");

    // Under reducedMotion, glide snaps in 1 frame and inertia is ignored.
    cam.setReducedMotion(true);
    assert.equal(cam.isAnimating(), false);
    cam.startGlideTo(-40, 25, 30, 0.25);
    assert.equal(cam.isAnimating(), false);
    assert.equal(cam.snapshot().centerX, -40);
    assert.equal(cam.snapshot().scale, 30);
    cam.applyPanImpulse(900, -400);
    assert.equal(cam.isAnimating(), false);
  });

  it("projects <= 12 ambient Keystone/Start landmarks at scale >= 22 and yields to interactive labels", () => {
    const count = 20;
    const topo: DaoDoTopologyView = {
      baseline: "v5_landmarks",
      map_sha256: "lm",
      node_count: count,
      edge_count: 0,
      node_ids: Array.from({ length: count }, (_, i) => i + 1),
      node_x: Array.from({ length: count }, (_, i) => (i % 5) * 4 - 8),
      node_y: Array.from({ length: count }, (_, i) => Math.floor(i / 5) * 4 - 6),
      node_kinds: Array.from({ length: count }, (_, i) => (i === 0 ? "start" : i <= 15 ? "keystone" : "small")),
      node_areas: Array.from({ length: count }, () => "el:tho"),
      node_clusters: Array.from({ length: count }, () => 0),
      node_flags: Array.from({ length: count }, () => 0),
      node_names: Array.from({ length: count }, (_, i) => `Landmark ${i + 1}`),
      edge_from: [],
      edge_to: [],
      cluster_ids: [],
      cluster_cx: [],
      cluster_cy: [],
      cluster_radii: [],
      cluster_is_keystone: [],
      non_keystone_cluster_count: 0,
      keystone_cluster_count: 0,
    };
    const payload = buildMainGraphPayload(topo, null);
    const cam = new DaoCameraController();
    cam.setViewport(1920, 1080);
    cam.setBounds({ minX: -200, maxX: 200, minY: -200, maxY: 200 });

    const idleOverlay = {
      openIds: new Set<number>([1]),
      startId: 1,
      plannedIds: new Set<number>(),
      routeIds: [],
      matchIds: null,
      filterActive: false,
      hoverRawId: null,
      selectedRawId: null,
      chaosGateOpen: false,
      activeMasteryClusters: new Set<number>(),
      unlockedMasteryClusters: new Set<number>(),
      hoveredClusterId: null,
      reducedMotion: false,
      colorblind: false,
      masteryMode: false,
    };

    // Zoomed out (< 22): returns [] (land watermarks own overview orientation).
    cam.focusWorld(0, 0, AMBIENT_LANDMARK_MIN_SCALE - 4);
    assert.deepEqual(projectVisibleLabels(payload, idleOverlay, cam), []);

    // Zoomed in (>= 22): returns <= 12 ambient Start/Keystone labels.
    cam.focusWorld(0, 0, 32);
    const ambient = projectVisibleLabels(payload, idleOverlay, cam);
    assert.ok(ambient.length > 0 && ambient.length <= MAX_AMBIENT_LANDMARK_LABELS);
    assert.ok(ambient.every((l) => l.isAmbient === true));

    // When a node is selected, yields cleanly to interactive mode.
    const interactive = projectVisibleLabels(payload, { ...idleOverlay, selectedRawId: 17 }, cam);
    assert.equal(interactive.length, 1);
    assert.equal(interactive[0]?.rawId, 17);
    assert.equal(interactive[0]?.isAmbient, undefined);
  });

  it("enforces strict LF (0 CR), <= 600 LOC, zero as any, and zero raw hex/rgb/hsl across modified Dao Do files", () => {
    const owned = [
      "render/dao_do/medallion_atlas.ts",
      "render/dao_do/edge_mesh.ts",
      "render/dao_do/edge_glow_mesh.ts",
      "render/dao_do/dao_camera.ts",
      "render/dao_do/dao_events.ts",
      "render/dao_do/dao_scene.ts",
      "render/dao_do/dao_labels.ts",
      "render/dao_do/types.ts",
      "ui/windows/dao_do/DaoDoScreen.tsx",
      "ui/windows/dao_do/DaoNodeHoverCard.tsx",
      "ui/windows/dao_do/dao_card_format.ts",
      "ui/windows/dao_do/use_dao_hover_card.ts",
      "ui/windows/dao_do/dao_tooltip_helper.ts",
      "ui/windows/dao_do/DaoNodeInspector.tsx",
      "ui/windows/dao_do/DaoDoToolbar.tsx",
      "ui/windows/dao_do/DaoDoToolbarGroups.tsx",
      "ui/windows/dao_do/DaoDoMinimap.tsx",
      "ui/windows/dao_do/DaoDoOverlays.tsx",
      "ui/windows/dao_do/use_dao_scene.ts",
      "ui/windows/dao_do/use_dao_test_controls.ts",
      "ui/windows/dao_do/dao_screen_helpers.ts",
      "ui/windows/dao_do/dao_do.css",
      "ui/windows/dao_do/WayGlimpseModal.tsx",
      "ui/windows/dao_do/WayGlimpseCard.tsx",
    ];
    for (const rel of owned) {
      const raw = readWeb(rel);
      assert.equal(raw.includes("\r"), false, `${rel} contains CR byte`);
      const loc = raw.split("\n").length;
      assert.ok(loc <= 600, `${rel} LOC=${loc} exceeds 600`);
      assert.doesNotMatch(raw, /\bas any\b/, `${rel} contains 'as any'`);
      assert.doesNotMatch(raw, /\b(?:rgb|rgba|hsl|hsla)\s*\(/, `${rel} contains raw rgb/hsl literal`);
      assert.doesNotMatch(raw, /#[0-9a-fA-F]{6}\b/, `${rel} contains raw 6-digit hex literal`);
    }
  });
});
