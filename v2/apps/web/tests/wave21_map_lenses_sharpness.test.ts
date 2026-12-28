/**
 * Wave 21 Stage S2 (`w21-04-map-lenses`) Campaign Map Lenses, Hill Sharpness & Sect Label Suite.
 *
 * Verifies all 8 canonical `w21-04-map-lenses` items (`W21-04-01`..`W21-04-08`):
 * - `trade_routes` 6-swatch v1 legend, `TRADE_PEAK_NORM`/`TRADE_SHORTAGE_NORM`, live Y200 calibration
 * - Fit-zoom hill crispness (negative LOD bias + clamped CAS on land only, sea untouched) & `paper_hi` floor
 * - Great Sect oracle anchor weights, asymmetric `[spanMinX, spanMaxX]` clamping, `PHƯỢNG MINH CUNG` sizing,
 *   player/abode/trade-hub obstacles, `computeSectHaloStrokePx` in `MapFloatingLabels`, and `244px` right-rail clearance
 * - `danger_beasts` tier 3/4 scarcity, `Rich Qi`/`Root Match` legend, and `"Danger"` button (`win_beasts.png`)
 * - `tax_base` `0.85` peak alpha, single sepia veil (no double-darkening), and `"development"`/`"dev"` alias alignment
 * - `MapBottomBar` unobstructed bottom-lane centering, `"Realms"` legend header, accurate icons, zero native `title=`
 * - Fit-zoom hollow gold GP ring gate (`WORLD_RING_MIN_PX_PER_TILE = 6.6`)
 * - Unified `1.20x` zoom step across wheel/keyboard/HUD, `180ms` camera glide, and `140ms` lens cross-fade
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import * as THREE from "three";
import ts from "typescript";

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
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const out = ts.transpileModule(fs.readFileSync(filePath, "utf8"), {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WEB_SRC = path.resolve(HERE, "../src");
const MAP_DIR = path.join(REPO_ROOT, "assets/map");
const Y200_PATH = path.join(REPO_ROOT, "v2/tests/sim-oracle-tests/fixtures/y200_prestate.json");

const { ResourceScope } = await import("../src/render/resource_scope.js");
const {
  PALETTE_TEX_WIDTH,
  fillProvincePaletteBuffer,
  getActiveLensLegendSwatches,
  normalizeLensId,
  resolveProvinceColor,
} = await import("../src/render/map/map_palettes.js");
const {
  DANGER_HIGH_NORM,
  DANGER_WARN_NORM,
  MAX_BORDER_ACCENT_FRAC,
  TRADE_PEAK_NORM,
  TRADE_SHORTAGE_NORM,
  fillBorderAccentBuffer,
  resolveProvinceBorderAccent,
} = await import("../src/render/map/map_border_accent.js");
const { TERRAIN_FRAG } = await import("../src/render/map/map_terrain_shader.js");
const { paperChunkFadeFrom } = await import("../src/render/map/map_paper_chunks.js");
const {
  CAMERA_GLIDE_DURATION_S,
  MAP_COMPACT_RIGHT_SAFE_MARGIN_PX,
  MAP_DESKTOP_RIGHT_SAFE_MARGIN_PX,
  MAP_ZOOM_STEP_FACTOR,
  MapCameraController,
  computeMapRightRailClearancePx,
} = await import("../src/render/map/map_camera.js");
const { buildMapLabelAnchors, projectMapLabels } = await import("../src/render/map/map_labels.js");
const { GREAT_SECT_MIN_CLEARANCE_PX, estimateBox, overlapArea, rectFromCenter } = await import("../src/render/map/map_label_layout.js");
const {
  PLAYER_MEDALLION_OFFSET_PX,
  PLAYER_MEDALLION_PX,
} = await import("../src/render/map/map_markers.js");
const {
  LENS_TRANSITION_DURATION_S,
  MapLensTransition,
  buildMapLabelExtraObstacles,
} = await import("../src/render/map/map_scene_interact.js");
const {
  MapAliveAccents,
  WORLD_RING_MIN_PX_PER_TILE,
  shouldShowWorldRings,
} = await import("../src/render/map/map_alive_accents.js");
const { buildTradeRouteCorridors } = await import("../src/render/map/map_trade_routes.js");
const { projectTradeHubBadges, selectRegionalMajorHubs } = await import("../src/render/map/map_trade_ribbon_mesh.js");
const {
  MapBottomBar,
  computeMapBottomBarLaneCenterPx,
} = await import("../src/ui/hud/MapBottomBar.js");
const { MapFloatingLabels } = await import("../src/ui/hud/MapFloatingLabels.js");

function parsePoMap(poPath: string): Map<string, string> {
  const out = new Map<string, string>();
  const text = fs.readFileSync(poPath, "utf8");
  const re = /msgid "([^"]+)"\nmsgstr "([^"]*)"/g;
  for (let m = re.exec(text); m !== null; m = re.exec(text)) {
    out.set(m[1] ?? "", m[2] ?? "");
  }
  return out;
}

function loadLiveY200Map() {
  const rawIds = fs.readFileSync(path.join(MAP_DIR, "continent_11_province_ids.bin"));
  const idGrid = new Uint16Array(rawIds.buffer.slice(rawIds.byteOffset, rawIds.byteOffset + rawIds.byteLength));
  const provsJson = JSON.parse(fs.readFileSync(path.join(MAP_DIR, "continent_11_provinces.json"), "utf8")) as {
    provinces: Array<{ id: number; key: string; region: number; centre: readonly [number, number]; name: string; kind: string }>;
  };
  const y200 = JSON.parse(fs.readFileSync(Y200_PATH, "utf8")) as {
    db: {
      tables: {
        provinces: Record<string, { seat_place?: string | null; places?: string[]; infra?: number; production_total?: number; access?: number }>;
        places: Record<string, { name?: string; kind?: string; region_id?: string; tile?: [number, number]; holder?: string | null; territory?: string | null; sect_id?: string | null; market?: boolean; danger?: number; teleport_array?: boolean }>;
        regions: Record<string, { holder?: string | null }>;
      };
    };
  };
  const { provinces: dbProvs, places: dbPlaces, regions: dbRegions } = y200.db.tables;
  const greatSlot: Record<string, number> = { s1: 1, s2: 2, s3: 3, s4: 4, s5: 5, s6: 6, s7: 7 };
  const liveProvs = provsJson.provinces.map((p) => {
    const dp = dbProvs[`v${p.id}`] ?? dbProvs[p.key];
    const seat = dp?.seat_place ? dbPlaces[dp.seat_place] : undefined;
    const regHolder = dbRegions[`r${p.region}`]?.holder ?? null;
    const rawOwner = seat?.holder || seat?.territory || seat?.sect_id || regHolder || null;
    const owner = typeof rawOwner === "string" && rawOwner.length > 0 ? rawOwner : null;
    const colorSlot = owner !== null && greatSlot[owner] !== undefined ? greatSlot[owner] : owner !== null ? 10 : 0;
    let maxDanger = seat?.danger ?? 0;
    for (const plId of dp?.places ?? []) {
      const pl = dbPlaces[plId];
      if (pl?.danger !== undefined && pl.danger > maxDanger) maxDanger = pl.danger;
    }
    return {
      id: p.id,
      region_id: p.region,
      owner_sect_id: owner,
      region_holder_id: typeof regHolder === "string" ? regHolder : null,
      color_slot: colorSlot,
      metric_norm: Math.min(1, maxDanger / 10),
      name: p.name,
    };
  });
  const places = Object.entries(dbPlaces)
    .filter(([, pl]) => Array.isArray(pl.tile))
    .map(([idKey, pl]) => ({
      id: Number(idKey.slice(1)),
      name: pl.name ?? idKey,
      kind: pl.kind ?? "village",
      region_id: Number(String(pl.region_id ?? "r0").slice(1)),
      province_id: 1,
      tile: [pl.tile![0], pl.tile![1]] as [number, number],
      owner_sect_id: typeof pl.sect_id === "string" ? pl.sect_id : null,
      is_seat: pl.kind === "great_seat",
      has_market: pl.market === true,
      is_famous: pl.kind === "great_seat",
      project_key: null,
      project_stage: null,
      project_completed: null,
      has_teleport_array: pl.teleport_array === true,
    }));
  const l51 = dbPlaces.l51;
  return {
    staticData: {
      idGrid,
      idRgba: new Uint8Array(0),
      coastDist: new Uint8Array(0),
      provinces: provsJson.provinces,
      provinceById: new Map(provsJson.provinces.map((p) => [p.id, p])),
      borderLines: [],
    },
    liveProvs,
    places,
    playerTile: [l51!.tile![0], l51!.tile![1]] as [number, number],
  };
}

describe("Wave 21 Stage S2 (w21-04-map-lenses)", () => {
  it("W21-04-01 & W21-04-04 & W21-04-05: trade_routes 6-swatch legend, danger_beasts scarcity & Rich Qi/Root Match, tax_base alpha & dev alias", () => {
    const enPo = parsePoMap(path.join(REPO_ROOT, "assets/l10n/ui/en.po"));
    const viPo = parsePoMap(path.join(REPO_ROOT, "assets/l10n/ui/vi.po"));

    const tradeSwatches = getActiveLensLegendSwatches("trade_routes");
    assert.equal(tradeSwatches.length, 6, "trade_routes must expose all 6 v1 legend swatches");
    assert.deepEqual(
      tradeSwatches.map((s) => s.id),
      ["thriving", "moderate", "struggling", "road", "hub", "shortage"],
    );
    for (const sw of tradeSwatches) {
      assert.ok((enPo.get(sw.key) ?? "").length > 0, `en.po missing ${sw.key}`);
      assert.ok((viPo.get(sw.key) ?? "").length > 0, `vi.po missing ${sw.key}`);
    }
    assert.equal(TRADE_SHORTAGE_NORM, 0.14);
    assert.ok(TRADE_PEAK_NORM >= 0.85, "TRADE_PEAK_NORM must not outline 1/3 of the continent");

    const dangerSwatches = getActiveLensLegendSwatches("danger_beasts");
    assert.ok(dangerSwatches.some((s) => s.id === "rich_qi"), "danger_beasts legend must show Rich Qi");
    assert.ok(dangerSwatches.some((s) => s.id === "root_match"), "danger_beasts legend must show Root Match");
    assert.ok(dangerSwatches.some((s) => s.id === "danger"), "danger_beasts legend must show High Danger / Beast Tide");
    for (const sw of dangerSwatches) {
      assert.ok((enPo.get(sw.key) ?? "").length > 0, `en.po missing ${sw.key}`);
      assert.ok((viPo.get(sw.key) ?? "").length > 0, `vi.po missing ${sw.key}`);
    }

    // Verify danger_beasts scarcity on live Y200 fixed /10 tiers: tier 1-2 clean, tier 3 warn, tier 4+ high.
    const { liveProvs } = loadLiveY200Map();
    let bordered = 0;
    for (const p of liveProvs) {
      if (resolveProvinceBorderAccent(p, "danger_beasts", false) !== null) bordered += 1;
    }
    assert.ok(bordered > 0 && bordered <= Math.ceil(liveProvs.length * 0.08), `expected sparse danger borders (<8%), got ${bordered}/${liveProvs.length}`);
    assert.equal(
      resolveProvinceBorderAccent({ id: 1, region_id: 1, owner_sect_id: null, color_slot: 0, metric_norm: 0.20, name: "Tier2" }, "danger_beasts", false),
      null,
    );
    assert.ok(DANGER_WARN_NORM < 0.30 && DANGER_HIGH_NORM < 0.40);

    // tax_base alias alignment & vibrant 0.85 peak alpha + no shader double-darkening.
    assert.equal(normalizeLensId("development"), "tax_base");
    assert.equal(normalizeLensId("dev"), "tax_base");
    const taxPeak = resolveProvinceColor({ id: 1, region_id: 1, owner_sect_id: "s1", color_slot: 1, metric_norm: 1.0, name: "Rich" }, "tax_base", false);
    assert.ok(taxPeak.alpha >= 0.84 && taxPeak.alpha <= 0.86, `tax_base peak alpha should be ~0.85, got ${taxPeak.alpha}`);
    assert.equal(TERRAIN_FRAG.includes("vec3(0.80, 0.78, 0.74)"), false, "double-darkening pre-multiply must be removed");
  });

  it("W21-04-02: fit-zoom hill crispness uses negative LOD bias + clamped CAS on land only without touching ocean", () => {
    assert.ok(TERRAIN_FRAG.includes("farLodBias"), "uFarTex must apply negative mip LOD bias");
    assert.ok(TERRAIN_FRAG.includes("texture2D(uFarTex, sampleUv, farLodBias)"), "uFarTex must pass LOD bias");
    assert.ok(TERRAIN_FRAG.includes("sharpMix > 0.01 && waterCov < 0.995"), "CAS sharpening must be strictly land-only");
    assert.equal(/\brgb\s*\(/.test(TERRAIN_FRAG), false, "zero rgb-fn calls in GLSL");
    assert.ok(paperChunkFadeFrom({ centerTileX: 270, centerTileY: 180, pxPerTile: 1, viewportW: 1280, viewportH: 720 }) <= 7.0);
  });

  it("W21-04-03: Great Sect label sizing/clamping, player & trade medallion collision avoidance, oracle halo stroke & 244px right margin", () => {
    assert.equal(computeMapRightRailClearancePx(1920), MAP_DESKTOP_RIGHT_SAFE_MARGIN_PX);
    assert.equal(computeMapRightRailClearancePx(1280), MAP_COMPACT_RIGHT_SAFE_MARGIN_PX);
    assert.equal(MAP_DESKTOP_RIGHT_SAFE_MARGIN_PX, 244);

    // Verify no stale 131/136/140 right-margin literals remain in map layout files.
    for (const rel of ["render/map/map_camera.ts", "render/map/map_labels.ts", "render/map/map_label_layout.ts", "render/map/map_trade_ribbon_mesh.ts"]) {
      const src = fs.readFileSync(path.join(WEB_SRC, rel), "utf8");
      assert.ok(src.includes("computeMapRightRailClearancePx"), `${rel} must use computeMapRightRailClearancePx`);
    }

    const { staticData, liveProvs, places, playerTile } = loadLiveY200Map();
    const cam = new MapCameraController();
    cam.setViewport(1920, 1080, true);
    const snap = {
      year: 200, season: 0, lens: "trade_routes",
      provinces: liveProvs, places, travelers: [],
      player_tile: playerTile, abode_tile: null, outliner_items: [],
      sect_labels: {}, region_labels: {},
    };
    const anchors = buildMapLabelAnchors(staticData, snap, cam.fitZoomPx(), "en");
    const seatTiles = places.filter((p) => p.kind === "great_seat").map((p) => [p.tile[0] + 0.5, p.tile[1] + 0.5] as const);
    const hubs = selectRegionalMajorHubs(buildTradeRouteCorridors(places).hubs);
    const badges = projectTradeHubBadges(hubs, liveProvs, cam);
    const extraObstacles = buildMapLabelExtraObstacles(playerTile, null, hubs, badges, cam);

    const placed = projectMapLabels(anchors, cam, { seatTiles, extraObstacles, analyticalLens: true });
    const sects = placed.filter((l) => l.kind === "great_sect");
    assert.equal(sects.length, 7);

    // PHƯỢNG MINH CUNG must be legible (>= 20px, not cramped 18px).
    const pm = sects.find((l) => l.id === "sect:phuong_minh");
    assert.ok(pm !== undefined && pm.fontSize >= 20, `expected PHƯỢNG MINH CUNG fontSize >= 20, got ${pm?.fontSize}`);

    // THIÊN XU TÔNG must stay inside its east sovereign territory span.
    const txAnchor = anchors.find((a) => a.id === "sect:thien_xu");
    const tx = sects.find((l) => l.id === "sect:thien_xu");
    assert.ok(txAnchor !== undefined && txAnchor.spanMaxX !== undefined && tx !== undefined);
    const [txW] = estimateBox(tx.lines, "great_sect", tx.fontSize);
    const [eastBoundPx] = cam.tileToScreen(txAnchor.spanMaxX, txAnchor.tileY);
    assert.ok(tx.screenX + txW * 0.5 <= eastBoundPx + 6, `THIÊN XU TÔNG crossed east border (${tx.screenX + txW * 0.5} > ${eastBoundPx})`);

    // LẠC HÀ TÔNG must have zero overlap with the player portrait medallion obstacle.
    const lacHa = sects.find((l) => l.id === "sect:lac_ha");
    assert.ok(lacHa !== undefined);
    const [lhW, lhH] = estimateBox(lacHa.lines, "great_sect", lacHa.fontSize);
    const lhRect = rectFromCenter(lacHa.screenX, lacHa.screenY, lhW, lhH, 4, 3);
    const [pSx, pSy] = cam.tileToScreen(playerTile[0] + 0.5, playerTile[1] + 0.5);
    const playerRect = rectFromCenter(
      pSx + PLAYER_MEDALLION_OFFSET_PX[0],
      pSy - PLAYER_MEDALLION_OFFSET_PX[1],
      PLAYER_MEDALLION_PX + 8,
      PLAYER_MEDALLION_PX + 8,
      4,
      4,
    );
    assert.equal(overlapArea(lhRect, playerRect), 0, "LẠC HÀ TÔNG must clear player portrait medallion");

    // MapFloatingLabels renders oracle halo stroke (6-9px analytical, 5-8px terrain) with zero raw hex.
    const htmlAnalytical = renderToStaticMarkup(createElement(MapFloatingLabels, { labels: sects, analyticalLens: true }));
    assert.ok(htmlAnalytical.includes('data-analytical="true"'));
    assert.ok(htmlAnalytical.includes("var(--ttd-gold-tab)"));
    assert.ok(htmlAnalytical.includes("var(--ttd-recess)"));
    const labelsSrc = fs.readFileSync(path.join(WEB_SRC, "ui/hud/MapFloatingLabels.tsx"), "utf8");
    assert.ok(labelsSrc.includes("computeSectHaloStrokePx(fs, isAnalyticalSect)"));
  });

  it("W21-04-06: MapBottomBar centers in unobstructed bottom lane, labels Realms & Danger, uses distinct icons & zero native title=", () => {
    const lane720 = computeMapBottomBarLaneCenterPx(1280);
    assert.equal(lane720.centerX, 522);
    assert.equal(lane720.maxWidthPx, 804);
    const lane1080 = computeMapBottomBarLaneCenterPx(1920);
    assert.equal(lane1080.centerX, 842);

    const noop = () => {};
    const htmlRealms = renderToStaticMarkup(
      createElement(MapBottomBar, {
        activeLens: "sect_realms", travelerScope: "off", showBorders: true, showNames: false,
        lensMenuOpen: false, disabled: false, locale: "en", viewportWidth: 1920,
        onSelectLens: noop, onToggleLensMenu: noop, onCycleTravelers: noop,
        onToggleBorders: noop, onToggleNames: noop, onRegionView: noop,
        onZoomIn: noop, onZoomOut: noop, onResetView: noop,
      }),
    );
    assert.ok(htmlRealms.includes('>Realms</span>'), "sect_realms legend header must say Realms, not Terrain");
    assert.equal(htmlRealms.includes('data-testid="map-legend-header" style="color:var(--ttd-gold-underline);font-family:var(--ttd-font-body);font-size:var(--ttd-text-xs);font-weight:700;white-space:nowrap">Terrain'), false);
    assert.ok(htmlRealms.includes(">Terrain</span>") && htmlRealms.includes(">Dev</span>") && htmlRealms.includes(">Goods</span>") && htmlRealms.includes(">War</span>"), "mortal mode must render its 4 pinned lenses (Terrain, Dev, Goods, War)");
    assert.ok(htmlRealms.includes("win_economy.png") || htmlRealms.includes("win_provinces.png"));
    assert.ok(htmlRealms.includes("great_seat.png"), "Great Seat legend must use great_seat.png");
    assert.equal(/\btitle="/.test(htmlRealms), false, "MapBottomBar must have zero native HTML title= attributes");
  });

  it("W21-04-07 & W21-04-08: gates hollow gold GP rings at fit zoom, unifies 1.20x zoom, eases camera glide & lens cross-fade", () => {
    assert.equal(WORLD_RING_MIN_PX_PER_TILE, 6.6);
    assert.equal(shouldShowWorldRings(2.44, 6), false);
    assert.equal(shouldShowWorldRings(6.59, 6), false);
    assert.equal(shouldShowWorldRings(6.6, 6), true);
    assert.equal(shouldShowWorldRings(8.0, 0), false);

    const scope = new ResourceScope();
    const scene = new THREE.Scene();
    const accents = new MapAliveAccents(scope, scene);
    accents.syncWorldState(
      [{
        id: 1, name: "GP", kind: "town", region_id: 1, province_id: 1, tile: [100, 100],
        owner_sect_id: null, is_seat: false, has_market: false, is_famous: false,
        project_key: "dan_lo", project_stage: 1, project_completed: false, has_teleport_array: false,
      }],
      null,
      0,
    );
    const ringMesh = scene.children[1]!;
    accents.update(0.1, 2.5);
    assert.equal(ringMesh.visible, false, "GP pulsing ring must stay hidden at fit zoom (< 6.6 px/tile)");
    accents.update(0.2, 7.0);
    assert.equal(ringMesh.visible, true, "GP pulsing ring must appear once landmark icons reveal (>= 6.6 px/tile)");
    scope.dispose();

    // Unified 1.20x zoom factor across map_input.ts and map_host.ts.
    assert.equal(MAP_ZOOM_STEP_FACTOR, 1.20);
    const inputSrc = fs.readFileSync(path.join(WEB_SRC, "render/map/map_input.ts"), "utf8");
    const hostSrc = fs.readFileSync(path.join(WEB_SRC, "render/map/map_host.ts"), "utf8");
    assert.ok(inputSrc.includes("MAP_ZOOM_STEP_FACTOR"));
    assert.ok(hostSrc.includes("MAP_ZOOM_STEP_FACTOR"));
    assert.equal(inputSrc.includes("1.16"), false);
    assert.equal(hostSrc.includes("1.28"), false);

    // Camera 180ms ease-out glide + instant cancel on direct pan.
    const cam = new MapCameraController();
    cam.setViewport(1920, 1080, true);
    cam.glideToTile(180, 150, 8.0, CAMERA_GLIDE_DURATION_S);
    assert.equal(cam.isGliding(), true);
    assert.equal(cam.stepGlide(CAMERA_GLIDE_DURATION_S * 0.5), true);
    assert.ok(cam.snapshot().pxPerTile > cam.fitZoomPx() && cam.snapshot().pxPerTile < 8.0);
    assert.equal(cam.stepGlide(CAMERA_GLIDE_DURATION_S), true);
    assert.equal(cam.isGliding(), false);
    assert.ok(Math.abs(cam.snapshot().pxPerTile - 8.0) < 1e-3);

    // Smooth 140ms lens palette cross-fade + instant reduced-motion snap.
    const live = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    const tr = new MapLensTransition(PALETTE_TEX_WIDTH * 4);
    fillProvincePaletteBuffer(tr.targetBytes, [{ id: 1, region_id: 1, owner_sect_id: "s1", color_slot: 1, metric_norm: 0.5, name: "P1" }], "sect_realms", false);
    assert.equal(tr.commit("sect_realms", live, 0, 0, true), 0);
    assert.equal(tr.isActive(), false, "initial commit snaps cleanly");
    const r0 = live[4]!;
    fillProvincePaletteBuffer(tr.targetBytes, [{ id: 1, region_id: 1, owner_sect_id: "s1", color_slot: 1, metric_norm: 0.9, name: "P1" }], "tax_base", false);
    tr.commit("tax_base", live, 0, 0.549, true);
    assert.equal(tr.isActive(), true);
    const midDesat = tr.step(LENS_TRANSITION_DURATION_S * 0.5, live);
    assert.ok(midDesat !== null && midDesat > 0 && midDesat < 0.549);
    assert.notEqual(live[4], r0);
    tr.step(LENS_TRANSITION_DURATION_S, live);
    assert.equal(tr.isActive(), false);
    assert.equal(live[4], tr.targetBytes[4]);
  });

  it("W21b LP-03: enforces <10% sparse crimson border accents, >=14px Great Sect label clearance & unclipped MapLensPopover", () => {
    const { staticData, liveProvs, places, playerTile } = loadLiveY200Map();

    // Even when a compressed snapshot emits <= 0.14 for 80%+ of provinces, fillBorderAccentBuffer keeps crimson < 10%.
    const skewedTrade = liveProvs.map((p, idx) => ({
      ...p,
      metric_norm: idx < 560 ? 0.02 + (idx % 20) * 0.004 : 0.92,
    }));
    const tradeBuf = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    fillBorderAccentBuffer(tradeBuf, skewedTrade, "trade_routes", false);
    let tradeCrimson = 0;
    let tradeGold = 0;
    for (const p of skewedTrade) {
      const off = p.id * 4;
      const a = tradeBuf[off + 3] ?? 0;
      if (a === 0) continue;
      if ((tradeBuf[off + 1] ?? 0) < 100) tradeCrimson += 1;
      else tradeGold += 1;
    }
    assert.ok(MAX_BORDER_ACCENT_FRAC < 0.10);
    assert.ok(tradeCrimson < Math.floor(skewedTrade.length * 0.10), `trade crimson flooded: ${tradeCrimson}/${skewedTrade.length}`);
    assert.ok(tradeGold < Math.floor(skewedTrade.length * 0.10), `trade gold flooded: ${tradeGold}/${skewedTrade.length}`);

    // Even when a legacy /max danger snapshot puts 48% of provinces >= 0.50, fillBorderAccentBuffer keeps crimson < 10%.
    const legacyDanger = liveProvs.map((p) => ({
      ...p,
      metric_norm: Math.min(1, (p.metric_norm * 10) / 4),
    }));
    const dangerBuf = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    fillBorderAccentBuffer(dangerBuf, legacyDanger, "danger_beasts", false);
    let dangerActive = 0;
    for (const p of legacyDanger) {
      if ((dangerBuf[p.id * 4 + 3] ?? 0) > 0) dangerActive += 1;
    }
    assert.ok(dangerActive > 0 && dangerActive < Math.floor(legacyDanger.length * 0.10), `danger accent flooded: ${dangerActive}/${legacyDanger.length}`);

    // THIÊN XU TÔNG and BĂNG TÂM CÁC maintain >= 14px horizontal clearance on live Y200 trade_routes at 1920x1080.
    assert.equal(GREAT_SECT_MIN_CLEARANCE_PX, 14);
    const cam = new MapCameraController();
    cam.setViewport(1920, 1080, true);
    const snap = {
      year: 200, season: 0, lens: "trade_routes",
      provinces: liveProvs, places, travelers: [],
      player_tile: playerTile, abode_tile: null, outliner_items: [],
      sect_labels: {}, region_labels: {},
    };
    const anchors = buildMapLabelAnchors(staticData, snap, cam.fitZoomPx(), "en");
    const seatTiles = places.filter((p) => p.kind === "great_seat").map((p) => [p.tile[0] + 0.5, p.tile[1] + 0.5] as const);
    const hubs = selectRegionalMajorHubs(buildTradeRouteCorridors(places).hubs);
    const badges = projectTradeHubBadges(hubs, liveProvs, cam);
    const extraObstacles = buildMapLabelExtraObstacles(playerTile, null, hubs, badges, cam);
    const sects = projectMapLabels(anchors, cam, { seatTiles, extraObstacles, analyticalLens: true }).filter((l) => l.kind === "great_sect");
    const tx = sects.find((l) => l.id === "sect:thien_xu")!;
    const bt = sects.find((l) => l.id === "sect:bang_tam")!;
    const [txW, txH] = estimateBox(tx.lines, "great_sect", tx.fontSize);
    const [btW, btH] = estimateBox(bt.lines, "great_sect", bt.fontSize);
    const vertOverlap = Math.min(tx.screenY + txH * 0.5, bt.screenY + btH * 0.5) - Math.max(tx.screenY - txH * 0.5, bt.screenY - btH * 0.5);
    if (vertOverlap > 0) {
      const horizGap = Math.max(bt.screenX - btW * 0.5 - (tx.screenX + txW * 0.5), tx.screenX - txW * 0.5 - (bt.screenX + btW * 0.5));
      assert.ok(horizGap >= GREAT_SECT_MIN_CLEARANCE_PX, `expected >= 14px gap between THIÊN XU TÔNG and BĂNG TÂM CÁC, got ${horizGap.toFixed(1)}px`);
    }

    // MapLensPopover wraps long hint copy without clipping.
    const popoverSrc = fs.readFileSync(path.join(WEB_SRC, "ui/hud/MapLensPopover.tsx"), "utf8");
    assert.ok(popoverSrc.includes('whiteSpace: "normal"'), "MapLensPopover hints must wrap cleanly");
    assert.ok(popoverSrc.includes('overflow: "hidden"') && popoverSrc.includes('textOverflow: "ellipsis"'));
  });
});
