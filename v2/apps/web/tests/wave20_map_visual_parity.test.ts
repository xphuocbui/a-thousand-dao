/**
 * Wave 20 Stage S0 (`vc-02-map-render`) Campaign Map 1:1 v1 Visual Parity Suite (`V04 F01..F14`).
 *
 * Verifies:
 * - Native `6480x4320` overview decoding (`OVERVIEW_MAX_WIDTH = 6480`), mipmaps + anisotropy, and early `paper_hi` fade
 * - Extracted `1024x1024` v1 slice-18 ocean ripple asset (`assets/map/terrain/sea_ripple_18.webp`) + shader wiring
 * - Analytical lens sepia-slate land veil (`ANALYTICAL_LAND_DESAT_ALPHA = 140/255`), full v1 ramps & alphas (`0.41..0.68`),
 *   per-province border accents (`map_border_accent.ts`), and `qiEssenceStrength = 1.0` on `danger_beasts`
 * - Enclave sibling fill (`computeRegionMajoritySlots`) & intra-region enclave border downgrade + v1 thin border widths
 * - Regional trade hub cap (`<= 12`), screen-space Bezier ribbon quads, and `"xx.xk LT"` pill projection
 * - Rounded SVG calligraphy labels (`MapFloatingLabels.tsx`, zero `-webkit-text-stroke`) & fit-zoom seat suppression
 * - Upgraded `MapContextMenu.tsx` (`minWidth: 296`, subject-type pill, brass emblem frame, `1px` title outline)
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WEB_SRC = path.resolve(HERE, "../src");

const { ResourceScope } = await import("../src/render/resource_scope.js");
const { OVERVIEW_MAX_WIDTH, SEA_RIPPLE_TEX_URL, overviewDecodeSize } = await import("../src/render/map/map_assets.js");
const { configureArtTexture, configureSeaRippleTexture } = await import("../src/render/map/map_texture_upload.js");
const { paperChunkFadeFrom } = await import("../src/render/map/map_paper_chunks.js");
const { TERRAIN_FRAG } = await import("../src/render/map/map_terrain_shader.js");
const { BORDER_FRAG, BORDER_VERT } = await import("../src/render/map/map_shaders.js");
const {
  ANALYTICAL_LAND_DESAT_ALPHA,
  PALETTE_TEX_WIDTH,
  SECT_POLITICAL_PALETTE_CB,
  computeRegionMajoritySlots,
  fillProvincePaletteBuffer,
  getLensShaderParams,
  resolveProvinceColor,
} = await import("../src/render/map/map_palettes.js");
const { fillBorderAccentBuffer, resolveProvinceBorderAccent } = await import("../src/render/map/map_border_accent.js");
const { borderKind } = await import("../src/render/map/map_border_lines.js");
const {
  buildBorderLookupMaps,
  classifyBorderKinds,
  computeMapAuditStats,
  resolvePoliticalHolderId,
} = await import("../src/render/map/map_scene_helpers.js");
const { MapScene } = await import("../src/render/map/map_scene.js");
const {
  MAX_REGIONAL_HUBS,
  TRADE_RIBBON_FRAG,
  TRADE_RIBBON_VERT,
  allocateTradeRibbonBuffers,
  formatTradeHubLtPill,
  projectTradeHubBadges,
  selectRegionalMajorHubs,
  writeTradeRibbonBuffers,
} = await import("../src/render/map/map_trade_ribbon_mesh.js");
const { buildTradeRouteCorridors } = await import("../src/render/map/map_trade_routes.js");
const { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MapCameraController } = await import("../src/render/map/map_camera.js");
const { computeEngravedStrokePx } = await import("../src/render/map/map_label_layout.js");
const { FIT_ZOOM_SEAT_LABEL_MIN_PX, buildMapLabelAnchors, projectMapLabels } = await import("../src/render/map/map_labels.js");

describe("Wave 20 vc-02 Campaign Map 1:1 v1 Visual Parity", () => {
  it("F05/F09/F14: decodes full 6480x4320 overview, enables anisotropic mipmaps, bundles sea_ripple_18.webp & sharp coast/rivers", () => {
    assert.equal(OVERVIEW_MAX_WIDTH, 6480);
    assert.deepEqual(overviewDecodeSize(6480, 4320, 8192), [6480, 4320]);
    assert.deepEqual(overviewDecodeSize(6480, 4320, 4096), [4096, 2731]);

    const seaAssetPath = path.join(REPO_ROOT, SEA_RIPPLE_TEX_URL.replace(/^\//, ""));
    assert.equal(fs.existsSync(seaAssetPath), true, "sea_ripple_18.webp must exist on disk");
    assert.ok(fs.statSync(seaAssetPath).size > 50_000, "sea_ripple_18.webp must be non-trivial 1024x1024 texture");

    const fakeRenderer = Object.create({
      capabilities: { getMaxAnisotropy: () => 16 },
    }) as THREE.WebGLRenderer;
    const scope = new ResourceScope();
    const artTex = scope.createTexture();
    configureArtTexture(artTex, fakeRenderer);
    assert.equal(artTex.generateMipmaps, true);
    assert.equal(artTex.minFilter, THREE.LinearMipmapLinearFilter);
    assert.equal(artTex.anisotropy, 8);

    const seaTex = scope.createTexture();
    configureSeaRippleTexture(seaTex, fakeRenderer);
    assert.equal(seaTex.wrapS, THREE.RepeatWrapping);
    assert.equal(seaTex.wrapT, THREE.RepeatWrapping);
    assert.equal(seaTex.generateMipmaps, true);
    assert.equal(seaTex.anisotropy, 8);
    scope.dispose();

    assert.ok(TERRAIN_FRAG.includes("uSeaRippleTex"));
    assert.ok(TERRAIN_FRAG.includes("uLandDesatAlpha"));
    assert.ok(TERRAIN_FRAG.includes("uBorderAccentTex"));
    assert.ok(TERRAIN_FRAG.includes("smoothstep(0.38, 0.56, rv)"));
    assert.ok(TERRAIN_FRAG.includes("0.38 / max(uPxPerTile, 0.25)"));
    assert.ok(paperChunkFadeFrom({ centerTileX: 270, centerTileY: 180, pxPerTile: 1, viewportW: 1280, viewportH: 720 }) <= 7.1);
  });

  it("F01/F02/F03/F07: applies 54.9% sepia land veil, v1 analytical tints, danger Qi flow, and per-province accent borders", () => {
    assert.equal(getLensShaderParams("sect_realms").landDesatAlpha, 0);
    assert.equal(getLensShaderParams("geography").landDesatAlpha, 0);
    for (const lens of ["tax_base", "trade_routes", "danger_beasts", "population", "diplomatic", "calamity"] as const) {
      assert.ok(Math.abs(getLensShaderParams(lens).landDesatAlpha - ANALYTICAL_LAND_DESAT_ALPHA) < 1e-6);
    }
    const dangerParams = getLensShaderParams("danger_beasts");
    assert.equal(dangerParams.qiEssenceStrength, 1.0);
    assert.equal(dangerParams.weaveIntensity, 1.0);
    assert.equal(dangerParams.dangerOverlay, 0.0);

    const provs = [
      { id: 10, region_id: 1, owner_sect_id: "s1", color_slot: 1, metric_norm: 0.08, name: "Shortage" },
      { id: 11, region_id: 1, owner_sect_id: "s1", color_slot: 1, metric_norm: 0.88, name: "Peak Hub" },
      { id: 12, region_id: 2, owner_sect_id: "s2", color_slot: 2, metric_norm: 0.32, name: "Warn Danger" },
    ];
    const tradeBuf = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    assert.equal(fillBorderAccentBuffer(tradeBuf, provs, "trade_routes", false), true);
    assert.ok((tradeBuf[10 * 4] ?? 0) > 180 && (tradeBuf[10 * 4 + 3] ?? 0) > 220, "shortage province gets crimson outline");
    assert.ok((tradeBuf[11 * 4] ?? 0) > 210 && (tradeBuf[11 * 4 + 1] ?? 0) > 170, "peak hub gets gold outline");
    assert.equal(resolveProvinceBorderAccent(provs[2]!, "trade_routes", false), null);

    const dangerBuf = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    assert.equal(fillBorderAccentBuffer(dangerBuf, provs, "danger_beasts", false), true);
    assert.ok((dangerBuf[11 * 4] ?? 0) > 150 && (dangerBuf[11 * 4 + 1] ?? 0) < 60, "high danger gets crimson outline");
    assert.ok((dangerBuf[12 * 4] ?? 0) > 200 && (dangerBuf[12 * 4 + 1] ?? 0) > 100, "tier-3 danger gets orange outline");
  });

  it("F04/F08/F11: fills sibling color_slot=0 enclaves, downgrades enclave borders, slims border ribbons, aligns political CB palette", () => {
    const provs = [
      { id: 1, region_id: 16, owner_sect_id: "s7", region_holder_id: "s7", color_slot: 7, metric_norm: 0.5, name: "Core A" },
      { id: 2, region_id: 16, owner_sect_id: "s7", region_holder_id: "s7", color_slot: 7, metric_norm: 0.5, name: "Core B" },
      { id: 3, region_id: 16, owner_sect_id: null, region_holder_id: null, color_slot: 0, metric_norm: 0.5, name: "Wild Enclave" },
    ];
    assert.equal(computeRegionMajoritySlots(provs).get(16), 7);
    const palBuf = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    fillProvincePaletteBuffer(palBuf, provs, "sect_realms", false);
    assert.equal(palBuf[3 * 4], palBuf[1 * 4], "sibling enclave inherits region Great Sect pigment");
    assert.ok((palBuf[3 * 4 + 3] ?? 0) > 0, "sibling enclave is no longer untinted transparent green");

    const staticProvs = provs.map((p) => ({ id: p.id, key: `v${p.id}`, region: p.region_id, centre: [10, 10] as const, name: p.name, kind: "settlement" }));
    const { regionByProv, slotByProv, holderByProv } = buildBorderLookupMaps(staticProvs, provs);
    assert.equal(borderKind({ a: 1, b: 3, points: [0, 0, 10, 0] }, regionByProv, slotByProv, holderByProv), 1);

    assert.ok(BORDER_VERT.includes("aKind > 1.5 ? 3.0 : 1.3"));
    assert.ok(BORDER_FRAG.includes("smoothstep(0.45, 1.15, abs(d - 1.5))"));
    assert.ok(BORDER_FRAG.includes("clamp(0.7 + 0.5 - d, 0.0, 1.0)"));

    const cbSlot1 = resolveProvinceColor(provs[0]!, "sect_realms", true);
    assert.deepEqual(cbSlot1.rgb, SECT_POLITICAL_PALETTE_CB[6]);
  });

  it("F02: builds glowing Bezier trade ribbon geometry, caps regional medallions <= 12, and projects xx.xk LT pills", () => {
    const manyPlaces = Array.from({ length: 30 }, (_, idx) => ({
      id: idx + 1,
      name: `Hub ${idx + 1}`,
      kind: idx < 7 ? "great_seat" : "market",
      region_id: (idx % 16) + 1,
      province_id: idx + 100,
      tile: [40 + (idx % 6) * 80, 40 + Math.floor(idx / 6) * 65] as [number, number],
      has_market: true,
      has_teleport_array: idx % 4 === 0,
    }));
    const graph = buildTradeRouteCorridors(manyPlaces);
    const regional = selectRegionalMajorHubs(graph.hubs);
    assert.ok(regional.length > 0 && regional.length <= MAX_REGIONAL_HUBS);

    const bufs = allocateTradeRibbonBuffers(28, 16);
    const idxCount = writeTradeRibbonBuffers(bufs, graph.corridors, false, 28, 16);
    assert.ok(idxCount > 0 && idxCount % 6 === 0);
    assert.ok(TRADE_RIBBON_VERT.includes("uViewport") && TRADE_RIBBON_FRAG.includes("vCoreHalfPx"));

    assert.ok(/^\d+\.\dk LT$/.test(formatTradeHubLtPill(0.65)));
    const cam = new MapCameraController();
    cam.setViewport(1920, 1080, true);
    const badges = projectTradeHubBadges(
      regional,
      manyPlaces.map((p) => ({ id: p.province_id, region_id: p.region_id, owner_sect_id: null, color_slot: 0, metric_norm: 0.7, name: p.name })),
      cam,
    );
    assert.ok(badges.length > 0 && badges.every((b) => b.pillBadge === true && b.text.endsWith(" LT")));
  });

  it("F06/F10/F12: renders rounded SVG calligraphy without -webkit-text-stroke, hides fit-zoom seats, upgrades MapContextMenu", () => {
    assert.equal(FIT_ZOOM_SEAT_LABEL_MIN_PX, 4.5);
    assert.ok(computeEngravedStrokePx(24, false) >= 2.2 && computeEngravedStrokePx(24, false) <= 3.4);

    const cam = new MapCameraController();
    cam.setViewport(1920, 1080, true);
    const seatAnchors = [
      {
        id: "seat:99", text: "Thiên Xu", lines: ["Thiên Xu"], kind: "seat" as const,
        placeKind: "great_seat", tileX: 270, tileY: 180, widthTiles: 30, priority: 115, revealPx: 0, alwaysShow: true,
      },
    ];
    assert.equal(projectMapLabels(seatAnchors, cam).length, 0);
    assert.equal(projectMapLabels(seatAnchors, cam, { hoverPlaceId: 99 }).length, 1);

    const labelsSrc = fs.readFileSync(path.join(WEB_SRC, "ui/hud/MapFloatingLabels.tsx"), "utf8");
    assert.equal(labelsSrc.includes("WebkitTextStroke"), false, "must not use spiky CSS -webkit-text-stroke");
    assert.ok(labelsSrc.includes('strokeLinejoin="round"'));
    assert.ok(labelsSrc.includes('paintOrder="stroke fill"'));
    assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(labelsSrc), false, "zero raw hex in MapFloatingLabels.tsx");

    const menuSrc = fs.readFileSync(path.join(WEB_SRC, "ui/overlays/MapContextMenu.tsx"), "utf8");
    assert.ok(menuSrc.includes("minWidth: 296"));
    assert.ok(menuSrc.includes("map-ctx-subject-pill"));
    assert.ok(menuSrc.includes("ui.map.context.tag_place"));
    assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(menuSrc), false, "zero raw hex in MapContextMenu.tsx");
  });

  it("W20 Exclave Fix: minor sect seats in Great Sect regions inherit realm tint, thin borders & contiguous label masks without breaking contested Great Sects or unheld minor borders", () => {
    const provs = [
      // Region 10 held by Great Sect s3 (slot 3), with a minor-sect hall s16 (color_slot 11).
      { id: 101, region_id: 10, owner_sect_id: "s3", region_holder_id: "s3", color_slot: 3, metric_norm: 0.5, name: "Lạc Hà Core" },
      { id: 102, region_id: 10, owner_sect_id: "s16", region_holder_id: "s3", color_slot: 11, metric_norm: 0.5, name: "Minor Hall" },
      // Region 14 held by Great Sect s1 (slot 1), with a contested province conquered by Great Sect s2 (slot 2).
      { id: 201, region_id: 14, owner_sect_id: "s1", region_holder_id: "s1", color_slot: 1, metric_norm: 0.5, name: "Thiên Xu Core" },
      { id: 202, region_id: 14, owner_sect_id: "s2", region_holder_id: "s1", color_slot: 2, metric_norm: 0.5, name: "Contested Great" },
      // Region 19 unheld (region_holder_id: null), with two adjacent minor sects s10 vs s14 colliding on color_slot 10.
      { id: 301, region_id: 19, owner_sect_id: "s10", region_holder_id: null, color_slot: 10, metric_norm: 0.5, name: "Unheld Minor A" },
      { id: 302, region_id: 19, owner_sect_id: "s14", region_holder_id: null, color_slot: 10, metric_norm: 0.5, name: "Unheld Minor B" },
    ];

    const palBuf = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    fillProvincePaletteBuffer(palBuf, provs, "sect_realms", false);

    // Minor sect inside Great Sect s3 region gets slot 3 RGB + non-zero alpha (never untinted alpha=0).
    assert.equal(palBuf[102 * 4], palBuf[101 * 4]);
    assert.equal(palBuf[102 * 4 + 1], palBuf[101 * 4 + 1]);
    assert.equal(palBuf[102 * 4 + 2], palBuf[101 * 4 + 2]);
    assert.ok((palBuf[102 * 4 + 3] ?? 0) > 0, "minor sect in Great Sect region must be tinted");

    // Contested Great Sect province keeps its own slot 2 RGB (different from s1 slot 1).
    assert.ok((palBuf[202 * 4 + 3] ?? 0) > 0);
    assert.notEqual(palBuf[202 * 4], palBuf[201 * 4]);

    // Unheld-region minor sects stay untinted in default sect_realms political terrain look.
    assert.equal(palBuf[301 * 4 + 3], 0);
    assert.equal(palBuf[302 * 4 + 3], 0);

    // Border classification: minor-in-Great-region -> 1 (thin province); contested Great -> 2; unheld minors -> 2.
    assert.equal(resolvePoliticalHolderId(provs[1]!), "s3");
    assert.equal(resolvePoliticalHolderId(provs[3]!), "s2");
    assert.equal(resolvePoliticalHolderId(provs[4]!), "s10");
    assert.equal(resolvePoliticalHolderId(provs[5]!), "s14");

    const staticProvs = provs.map((p, i) => ({
      id: p.id, key: `v${p.id}`, region: p.region_id, centre: [20 + i * 20, 20] as const, name: p.name, kind: "settlement",
    }));
    const { regionByProv, slotByProv, holderByProv } = buildBorderLookupMaps(staticProvs, provs);
    assert.equal(slotByProv.get(102), 3);
    assert.equal(holderByProv.get(102), "s3");
    assert.equal(borderKind({ a: 101, b: 102, points: [0, 0, 10, 0] }, regionByProv, slotByProv, holderByProv), 1);
    assert.equal(borderKind({ a: 201, b: 202, points: [0, 0, 10, 0] }, regionByProv, slotByProv, holderByProv), 2);
    assert.equal(borderKind({ a: 301, b: 302, points: [0, 0, 10, 0] }, regionByProv, slotByProv, holderByProv), 2);

    // Label placement mask: fill a 60x60 tile block of slot 3 where the center 20x20 is minor sect prov 102;
    // with prov 102 merged into slot 3, the realm anchor centers cleanly inside [120..140, 120..140] instead of pushed to edge.
    const idGrid = new Uint16Array(MAP_GRID_WIDTH * MAP_GRID_HEIGHT);
    for (let y = 100; y < 160; y += 1) {
      for (let x = 100; x < 160; x += 1) {
        const inCenter = x >= 120 && x < 140 && y >= 120 && y < 140;
        idGrid[y * MAP_GRID_WIDTH + x] = inCenter ? 102 : 101;
      }
    }
    const labelStatic = {
      idGrid,
      idRgba: new Uint8Array(0),
      coastDist: new Uint8Array(0),
      provinces: staticProvs.slice(0, 2),
      provinceById: new Map(staticProvs.slice(0, 2).map((p) => [p.id, p])),
      borderLines: [],
    };
    const anchors = buildMapLabelAnchors(
      labelStatic,
      {
        year: 200, season: 0, lens: "sect_realms",
        provinces: provs.slice(0, 2), places: [], travelers: [], player_tile: null, abode_tile: null, outliner_items: [],
      },
      1.55,
      "en",
    );
    const lacHa = anchors.find((a) => a.id === "sect:lac_ha");
    assert.ok(lacHa !== undefined, "LẠC HÀ TÔNG anchor must be generated");
    assert.ok(lacHa.tileX >= 120 && lacHa.tileX <= 140, `expected centered X in 120..140 (no hole), got ${lacHa.tileX}`);
    assert.ok(lacHa.tileY >= 120 && lacHa.tileY <= 140, `expected centered Y in 120..140 (no hole), got ${lacHa.tileY}`);
  });

  it("W20 Exclave Fix: live Y200 705-province dataset yields 0 untinted held provinces, 0 intra-region double borders & clean __ttdMapAuditStats lifecycle", async () => {
    const provsJson = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/map/continent_11_provinces.json"), "utf8"),
    ) as {
      provinces: Array<{ id: number; key: string; region: number; centre: readonly [number, number]; name: string; kind: string }>;
      lines: Array<{ a: number; b: number; points: number[] }>;
    };
    const y200 = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "v2/tests/sim-oracle-tests/fixtures/y200_prestate.json"), "utf8"),
    ) as {
      db: {
        tables: {
          provinces: Record<string, { seat_place?: string | null }>;
          places: Record<string, { holder?: string | null; territory?: string | null; sect_id?: string | null }>;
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
      return {
        id: p.id,
        region_id: p.region,
        owner_sect_id: owner,
        region_holder_id: typeof regHolder === "string" ? regHolder : null,
        color_slot: colorSlot,
        metric_norm: 0.5,
        name: p.name,
      };
    });

    const palBuf = new Uint8Array(PALETTE_TEX_WIDTH * 4);
    fillProvincePaletteBuffer(palBuf, liveProvs, "sect_realms", false);
    const { regionByProv, slotByProv, holderByProv } = buildBorderLookupMaps(provsJson.provinces, liveProvs);
    const borderKinds = classifyBorderKinds(provsJson.lines, regionByProv, slotByProv, holderByProv);
    const stats = computeMapAuditStats("sect_realms", liveProvs, palBuf, provsJson.lines, borderKinds, regionByProv);

    assert.equal(stats.totalProvinces, 705);
    assert.equal(stats.minorInHeldRegionCount, 54);
    assert.equal(stats.untintedInHeldRegionCount, 0);
    assert.equal(stats.intraRegionDoubleBorderCount, 0);
    assert.ok(stats.doubleBorderSegmentCount > 0, "inter-sect sovereign borders must remain present");
    assert.ok(stats.regionBorderSegmentCount > 0, "same-sect inter-region borders must remain present");
    assert.ok(stats.provinceBorderSegmentCount > 0, "intra-region province borders must remain present");

    // Verify MapScene registers window.__ttdMapAuditStats on mount() and deletes it cleanly on dispose().
    const origWindow = globalThis.window;
    const origDoc = globalThis.document;
    const origFetch = globalThis.fetch;
    const origImage = globalThis.Image;
    const winMock: Record<string, unknown> = {};
    Object.defineProperty(globalThis, "window", { value: winMock, configurable: true, writable: true });
    Object.defineProperty(globalThis, "document", {
      value: { createElement: () => ({ width: 0, height: 0, getContext: () => null }), documentElement: { lang: "en" } },
      configurable: true, writable: true,
    });
    class MockImage {
      onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => { this.onerror?.(); }); }
    }
    Object.defineProperty(globalThis, "Image", { value: MockImage, configurable: true, writable: true });
    globalThis.fetch = (() => Promise.resolve(new Response(null, { status: 404 }))) as typeof fetch;
    try {
      const scope = new ResourceScope();
      const mapScene = new MapScene();
      mapScene.mount(scope, new THREE.Scene(), new THREE.PerspectiveCamera());
      assert.equal(typeof winMock.__ttdMapAuditStats, "function", "mount() must register window.__ttdMapAuditStats");
      const liveStats = (winMock.__ttdMapAuditStats as () => ReturnType<typeof computeMapAuditStats>)();
      assert.equal(liveStats.lens, "sect_realms");
      assert.equal(liveStats.untintedInHeldRegionCount, 0);
      assert.equal(liveStats.intraRegionDoubleBorderCount, 0);
      mapScene.dispose();
      assert.equal("__ttdMapAuditStats" in winMock, false, "dispose() must delete window.__ttdMapAuditStats");
      scope.dispose();
      await new Promise((r) => setTimeout(r, 0));
      await new Promise((r) => setTimeout(r, 0));
    } finally {
      Object.defineProperty(globalThis, "window", { value: origWindow, configurable: true, writable: true });
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
      Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
      globalThis.fetch = origFetch;
    }
  });
});
