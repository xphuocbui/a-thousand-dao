/**
 * Wave 13 Stage S2 Sub-Lane 7A regression tests for strategic lenses, bottom safe margins,
 * localized floating labels & halo stroke, sovereign borders, travelers, and map loop lifecycle
 * (`RC607-P1-08`, `RC607-P1-09`, `RC607-P1-10`, `RC607-P2-02`, `RC607-P2-03`, `RC607-P2-05`,
 * `RC607-P2-09`, `RC607-P2-10`, `RC607-P3-01`, `RC607-P3-05`, `RC607-P3-07`).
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

const {
  MAP_LENSES,
  getActiveLensLegendSwatches,
  getLensShaderParams,
  normalizeLensId,
  resolveProvinceColor,
} = await import("../src/render/map/map_palettes.js");
const { resolveShiftDigitLens } = await import("../src/render/map/map_input.js");
const {
  MAP_BOTTOM_SAFE_MARGIN_PX,
  MAP_GRID_HEIGHT,
  MAP_GRID_WIDTH,
  MapCameraController,
} = await import("../src/render/map/map_camera.js");
const {
  buildMapLabelAnchors,
  defaultRegionSlot,
  projectMapLabels,
} = await import("../src/render/map/map_labels.js");
const { computeSectHaloStrokePx, estimateBox } = await import("../src/render/map/map_label_layout.js");
const { borderKind } = await import("../src/render/map/map_border_lines.js");
const { buildBorderLookupMaps } = await import("../src/render/map/map_scene_helpers.js");
const { syncCameraViewport } = await import("../src/render/map/map_scene_interact.js");
const {
  formatTravelerCountBadge,
  resolveTravelerRealmRgb,
  sampleTravelerRouteArc,
} = await import("../src/render/map/map_markers.js");

function makeSyntheticStaticData() {
  const idGrid = new Uint16Array(MAP_GRID_WIDTH * MAP_GRID_HEIGHT);
  const provinces = [];
  const provinceById = new Map();
  for (let r = 1; r <= 20; r += 1) {
    const col = (r - 1) % 5;
    const row = Math.floor((r - 1) / 5);
    const x0 = col * 108;
    const y0 = row * 90;
    for (let y = y0; y < y0 + 90; y += 1) {
      for (let x = x0; x < x0 + 108; x += 1) {
        idGrid[y * MAP_GRID_WIDTH + x] = r;
      }
    }
    const meta = { id: r, key: `v${r}`, region: r, centre: [x0 + 54, y0 + 45] as const, name: `Region ${r}`, kind: "settlement" };
    provinces.push(meta);
    provinceById.set(r, meta);
  }
  return { idGrid, idRgba: new Uint8Array(0), coastDist: new Uint8Array(0), provinces, provinceById, borderLines: [] };
}

describe("Wave 13 7A lenses, safe margins, l10n labels, borders & travelers", () => {
  it("RC607-P1-08: supports all 10 canonical lenses + IC-X01 aliases, shades diplomatic from metric_norm, exposes Row 1 swatches & Shift+1..0", () => {
    assert.equal(MAP_LENSES.length, 10);
    assert.ok(MAP_LENSES.includes("calamity"));
    const popoverSrc = fs.readFileSync(path.resolve(HERE, "../src/ui/hud/MapLensPopover.tsx"), "utf8");
    for (const id of MAP_LENSES) {
      assert.ok(popoverSrc.includes(`id: "${id}"`), `MapLensPopover must expose lens '${id}'`);
    }
    assert.ok(popoverSrc.includes("readonly locale?: string;"), "MapLensPopover must accept optional locale prop");
    assert.ok(popoverSrc.includes('document.addEventListener("pointerdown"'), "MapLensPopover must dismiss on outside click");
    // Focus trap lives in the shared LIFO hook so a higher modal keeps `Tab` (`RC15-7A-P2-02`).
    assert.ok(popoverSrc.includes("useModalFocusTrap(popoverRef, open)"), "MapLensPopover must trap focus");
    const trapSrc = fs.readFileSync(path.resolve(HERE, "../src/ui/overlays/modal_focus.ts"), "utf8");
    assert.ok(
      trapSrc.includes('ev.key !== "Tab" || trapStack[trapStack.length - 1] !== token'),
      "only the top-most focus trap may own Tab",
    );

    const aliasExpectations: ReadonlyArray<readonly [string, string]> = [
      ["sect_realms", "sect_realms"], ["sects", "sect_realms"], ["political", "sect_realms"],
      ["geography", "geography"], ["terrain", "geography"], ["biomes", "geography"], ["biome", "geography"],
      ["qi_density", "qi_density"], ["qi", "qi_density"],
      ["population", "population"], ["development", "tax_base"], ["dev", "tax_base"],
      ["tax_base", "tax_base"], ["production", "tax_base"],
      ["great_projects", "great_projects"], ["works", "great_projects"], ["projects", "great_projects"],
      ["danger_beasts", "danger_beasts"], ["danger", "danger_beasts"], ["beasts", "danger_beasts"], ["qi_danger", "danger_beasts"],
      ["trade_routes", "trade_routes"], ["trade", "trade_routes"], ["goods", "trade_routes"], ["economy", "trade_routes"],
      ["diplomatic", "diplomatic"], ["diplomatic_war", "diplomatic"], ["wars", "diplomatic"], ["diplomacy", "diplomatic"],
      ["calamity", "calamity"], ["calamities", "calamity"], ["era", "calamity"],
    ];
    for (const [alias, expected] of aliasExpectations) {
      assert.equal(normalizeLensId(alias), expected, `alias '${alias}' must map to '${expected}'`);
    }

    // Diplomatic palette yields 4 distinct RGBs for war/feud/ally/neutral on identical color_slot = 1.
    const makeCell = (metric_norm: number) => ({
      id: 1, region_id: 1, owner_sect_id: "s1", color_slot: 1, metric_norm, name: "P1",
    });
    const war = resolveProvinceColor(makeCell(0.95), "diplomatic", false).rgb.join(",");
    const feud = resolveProvinceColor(makeCell(0.65), "diplomatic", false).rgb.join(",");
    const ally = resolveProvinceColor(makeCell(0.35), "diplomatic", false).rgb.join(",");
    const neutral = resolveProvinceColor(makeCell(0.05), "diplomatic", false).rgb.join(",");
    assert.equal(new Set([war, feud, ally, neutral]).size, 4, "diplomatic must distinguish war/feud/ally/neutral");

    // Calamity lens has distinct shader params and active-lens legend swatches.
    assert.ok(getLensShaderParams("calamity").dangerOverlay > 0);
    for (const lens of MAP_LENSES) {
      assert.ok(getActiveLensLegendSwatches(lens).length >= 2, `lens '${lens}' must expose Row 1 legend swatches`);
    }

    // Shift+1..0 maps cleanly onto all 10 lenses in canonical v1 popover order.
    const expectedShiftOrder = [
      "sect_realms", "calamity", "great_projects", "geography", "population",
      "tax_base", "trade_routes", "diplomatic", "qi_density", "danger_beasts",
    ] as const;
    for (let i = 0; i < 10; i += 1) {
      const code = i === 9 ? "Digit0" : `Digit${i + 1}`;
      const resolved = resolveShiftDigitLens({
        shiftKey: true, ctrlKey: false, metaKey: false, altKey: false, code, key: "",
      });
      assert.equal(resolved, expectedShiftOrder[i], `Shift+${code} must select ${expectedShiftOrder[i]}`);
    }
    assert.equal(
      resolveShiftDigitLens({ shiftKey: false, ctrlKey: false, metaKey: false, altKey: false, code: "Digit1", key: "1" }),
      null,
    );

    // Verify MapBottomBar Row 1 renders dynamic active-lens swatches (not Row 2 buttons) + RC607-P2-02/P2-09.
    const bottomSrc = fs.readFileSync(path.resolve(HERE, "../src/ui/hud/MapBottomBar.tsx"), "utf8");
    assert.ok(bottomSrc.includes("getActiveLensLegendSwatches"));
    assert.ok(bottomSrc.includes("aria-expanded={lensMenuOpen}"));
    assert.ok(bottomSrc.includes('aria-haspopup="dialog"'));
    assert.ok(bottomSrc.includes("ui.map.bottom_bar.label"));
    assert.ok(bottomSrc.includes("ui.map.lens.traveler.elites_short"));
  });

  it("RC607-P1-09: bottom safe margin (112 px) clears 3-row MapBottomBar at 720p & 1080p for camera fit and all labels", () => {
    assert.equal(MAP_BOTTOM_SAFE_MARGIN_PX, 112);
    const staticData = makeSyntheticStaticData();
    const snapshot = {
      year: 200, season: 0, lens: "sect_realms",
      provinces: staticData.provinces.map((p) => ({
        id: p.id, region_id: p.region, owner_sect_id: null, color_slot: defaultRegionSlot(p.region), metric_norm: 0.5, name: p.name,
      })),
      places: [
        { id: 1, name: "Đan Huyệt", kind: "great_seat", region_id: 20, province_id: 20, tile: [500, 355] as [number, number], owner_sect_id: "phuong_minh", is_seat: true, has_market: false, is_famous: true, project_key: null, project_stage: null, project_completed: null, has_teleport_array: false },
      ],
      travelers: [], player_tile: null, abode_tile: null, outliner_items: [], sect_labels: {}, region_labels: {},
    };
    const anchors = buildMapLabelAnchors(staticData, snapshot, 1.55);

    for (const [vw, vh] of [[1280, 720], [1920, 1080]] as const) {
      const cam = new MapCameraController();
      cam.setViewport(vw, vh, true);
      const [, southY] = cam.tileToScreen(MAP_GRID_WIDTH * 0.5, MAP_GRID_HEIGHT);
      assert.ok(
        southY <= vh - MAP_BOTTOM_SAFE_MARGIN_PX + 0.5,
        `${vw}x${vh} fit southern continent edge (${southY}) must clear bottom margin ${vh - MAP_BOTTOM_SAFE_MARGIN_PX}`,
      );

      const placed = projectMapLabels(anchors, cam, { allNames: true, bottomSafePx: 112 });
      for (const lbl of placed) {
        const [, h] = estimateBox(lbl.lines, lbl.kind, lbl.fontSize);
        assert.ok(
          lbl.screenY + h * 0.5 <= vh - 112 + 2,
          `${vw}x${vh} label '${lbl.id}' bottom (${lbl.screenY + h * 0.5}) exceeded ${vh - 112}`,
        );
      }
    }
  });

  it("RC607-P1-10: zh_CN renders Hanzi with 0 Vietnamese fallbacks, snapshot overrides win, and halo stroke matches oracle", () => {
    const staticData = makeSyntheticStaticData();
    const baseSnap = {
      year: 200, season: 0, lens: "sect_realms",
      provinces: staticData.provinces.map((p) => ({
        id: p.id, region_id: p.region, owner_sect_id: null, color_slot: defaultRegionSlot(p.region), metric_norm: 0.5, name: p.name,
      })),
      places: [], travelers: [], player_tile: null, abode_tile: null, outliner_items: [],
      sect_labels: {}, region_labels: {},
    };

    const zhAnchors = buildMapLabelAnchors(staticData, baseSnap, 1.55, "zh_CN");
    const zhSects = zhAnchors.filter((a) => a.kind === "great_sect");
    const zhRegions = zhAnchors.filter((a) => a.kind === "region");
    assert.equal(zhSects.length, 7);
    assert.equal(zhRegions.length, 20);
    assert.ok(zhSects.some((a) => a.text === "天樞宗"));
    assert.ok(zhRegions.some((a) => a.text === "冷月林"));
    for (const a of [...zhSects, ...zhRegions]) {
      assert.equal(/THIÊN XU|Lãnh Nguyệt|Phượng Minh/i.test(a.text), false, `zh_CN leaked Vietnamese: ${a.text}`);
    }

    // Live snapshot override supersedes defaults (checking both `"1"` and `"r2"` region_labels key forms).
    const overrideSnap = {
      ...baseSnap,
      sect_labels: { thien_xu: "Custom Celestial Sect" },
      region_labels: { "1": "Custom North Woods", r2: "Custom Frost Cape" },
    };
    const overAnchors = buildMapLabelAnchors(staticData, overrideSnap, 1.55, "zh_CN");
    assert.equal(overAnchors.find((a) => a.id === "sect:thien_xu")?.text, "CUSTOM CELESTIAL SECT");
    assert.equal(overAnchors.find((a) => a.id === "region:r1")?.text, "Custom North Woods");
    assert.equal(overAnchors.find((a) => a.id === "region:r2")?.text, "Custom Frost Cape");

    // Oracle halo stroke formula at fontSize = 24 -> 8.0px (terrain) / 9.0px (analytical).
    assert.equal(computeSectHaloStrokePx(24, false), 8);
    assert.equal(computeSectHaloStrokePx(24, true), 9);
    assert.equal(computeSectHaloStrokePx(12, false), 5);
    assert.equal(computeSectHaloStrokePx(12, true), 6);
  });

  it("RC607-P2-03, RC607-P2-05, RC607-P2-10, RC607-P3-01, RC607-P3-05 & RC607-P3-07: sovereign borders, traveler arcs/jewels, loop pause & viewport guard", () => {
    // RC607-P2-03: two adjacent minor sects colliding on color_slot=10 still get double border (2) via region_holder_id.
    const staticProvs = [
      { id: 1, key: "v1", region: 1, centre: [10, 10] as const, name: "P1", kind: "settlement" },
      { id: 2, key: "v2", region: 2, centre: [20, 10] as const, name: "P2", kind: "settlement" },
    ];
    const liveProvs = [
      { id: 1, region_id: 1, owner_sect_id: "s10", region_holder_id: "s10", color_slot: 10, metric_norm: 0, name: "P1" },
      { id: 2, region_id: 2, owner_sect_id: "s14", region_holder_id: "s14", color_slot: 10, metric_norm: 0, name: "P2" },
    ];
    const { regionByProv, slotByProv, holderByProv } = buildBorderLookupMaps(staticProvs, liveProvs);
    assert.equal(borderKind({ a: 1, b: 2, points: [10, 10, 20, 10] }, regionByProv, slotByProv, holderByProv), 2);

    // RC607-P2-05: realm jewel tiers, count badge formatting, and smooth Bezier travel arcs.
    const tierColors = [0, 1, 2, 3, 4].map((t) => resolveTravelerRealmRgb(t).join(","));
    assert.equal(new Set(tierColors).size, 5, "all 5 realm tiers must map to distinct jewel RGBs");
    assert.equal(formatTravelerCountBadge(1), "");
    assert.equal(formatTravelerCountBadge(4), "4");
    assert.equal(formatTravelerCountBadge(15), "9+");
    const arcVerts = sampleTravelerRouteArc([[10, 10], [40, 25], [80, 30]], 8);
    assert.equal(arcVerts.length, 2 * 8 * 6, "2 legs * 8 segments * 6 floats");

    // RC607-P3-01: syncCameraViewport guards against 0 / NaN dimensions.
    const cam = new MapCameraController();
    cam.setViewport(1280, 720, true);
    assert.equal(syncCameraViewport(cam, 0, 720, false), false);
    assert.equal(syncCameraViewport(cam, 1280, -10, false), false);
    assert.equal(syncCameraViewport(cam, Number.NaN, 720, false), false);

    // RC607-P2-10, RC607-P3-05 & RC607-P3-07: verify contract surfaces.
    const hostSrc = fs.readFileSync(path.resolve(HERE, "../src/render/map/map_host.ts"), "utf8");
    assert.ok(hostSrc.includes("setLoopPaused(paused: boolean): void;"));
    assert.ok(hostSrc.includes("needsContinuousLoop()"));

    const sceneSrc = fs.readFileSync(path.resolve(HERE, "../src/render/map/map_scene.ts"), "utf8");
    const updateBody = sceneSrc.slice(sceneSrc.indexOf("update(dtSeconds:"));
    assert.ok(
      updateBody.indexOf("this.applyViewportSize(") < updateBody.indexOf("this.alive?.update("),
      "RC607-P3-05: viewport sync must run before alive.update()",
    );

    const markersSrc = fs.readFileSync(path.resolve(HERE, "../src/render/map/map_markers.ts"), "utf8");
    assert.ok(markersSrc.includes("const rawUrl = url !== null && url.length > 0 ? url : null;"));
    assert.ok(markersSrc.includes("normalizeCastPortraitUrl(rawUrl)"));
  });
});
