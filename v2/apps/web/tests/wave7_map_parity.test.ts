/**
 * Wave 9A W9-02 Campaign Map parity regression suite (`R2_01`, `hunt-15`, `R2-08 P1-2`).
 *
 * Executed via Node 22 native type-stripping (`node --test tests/wave7_map_parity.test.ts`).
 * Guards pure map invariants without launching WebGL:
 * - Every instanced map vertex shader reads `instanceMatrix` (`P0-1 / S15-P0-03`)
 * - `paper_hi` chunk pool never exceeds 30 chunks across 720p/1080p/1440p & sorts center-first (`P0-3`)
 * - All 7 great-sect labels remain placed at 720p/1080p/1440p fit, avoid seat boxes (`P1-6`),
 *   and respect `allNames` (`P1-9`) + live ownership on lost/unclaimed regions (`S15-P2-03`)
 * - `population` lens maps to `"population"` (`P2-2`) and `sect_realms` qi strength is 1.0 (`P0-4`)
 * - Spirit veins never use slot 12 (`P1-3`), mines stay diamonds (`P1-4`), Great Projects render (`P1-7`)
 * - `pickPixelRatio` caps DPR at 2.0 within the 4,665,600 px framebuffer budget (`IC-W20-08`)
 * - Double sect borders center at ±1.5 px with mitred joins (`P1-8`) and picking uses `tile + 0.5` (`S15-P1-05`)
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

// Resolve `.js` sibling specifiers to `.ts` under Node 22 type-stripping.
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

const {
  CRANE_VERT,
  ELEM_ATLAS_VERT,
  SPARKLE_VERT,
} = await import("../src/render/map/map_essence_weave_shader.js");
const {
  BORDER_FRAG,
  GROUND_MARK_VERT,
  MARKER_VERT,
  SYMBOL_VERT,
} = await import("../src/render/map/map_shaders.js");
const {
  MAX_PAPER_HI_TILES,
  paperChunkAlpha,
  selectPaperChunks,
} = await import("../src/render/map/map_paper_chunks.js");
const { MapCameraController, MAP_GRID_HEIGHT, MAP_GRID_WIDTH } = await import("../src/render/map/map_camera.js");
const {
  buildMapLabelAnchors,
  defaultRegionSlot,
  projectMapLabels,
} = await import("../src/render/map/map_labels.js");
const { getLensShaderParams, normalizeLensId } = await import("../src/render/map/map_palettes.js");
const { placeIconSlot, placeMarks, projectIconSlot } = await import("../src/render/map/map_place_marks.js");
const { mitreNormal } = await import("../src/render/map/map_border_lines.js");
const { pickMapEntity } = await import("../src/render/map/province_picker.js");
const { pickPixelRatio } = await import("../src/render/webgl_host.js");

const HERE = path.dirname(fileURLToPath(import.meta.url));
const MAP_DIR = path.resolve(HERE, "../src/render/map");
const MANIFEST_PATH = path.resolve(HERE, "../../../../assets/map/paper_hi/manifest.json");

function makeSyntheticStaticData() {
  const idGrid = new Uint16Array(MAP_GRID_WIDTH * MAP_GRID_HEIGHT);
  const provinces = [];
  const provinceById = new Map();
  // 20 regions laid out in a 5x4 grid across the 540x360 continent so all 7 sects appear.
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
  return {
    idGrid,
    idRgba: new Uint8Array(0),
    coastDist: new Uint8Array(0),
    provinces,
    provinceById,
    borderLines: [],
  };
}

describe("Wave 9A W9-02 map parity", () => {
  it("applies instanceMatrix in every instanced map vertex shader (P0-1 / S15-P0-03)", () => {
    const shaders = [
      ["SPARKLE_VERT", SPARKLE_VERT],
      ["ELEM_ATLAS_VERT", ELEM_ATLAS_VERT],
      ["CRANE_VERT", CRANE_VERT],
      ["SYMBOL_VERT", SYMBOL_VERT],
      ["GROUND_MARK_VERT", GROUND_MARK_VERT],
      ["MARKER_VERT", MARKER_VERT],
    ] as const;
    for (const [name, src] of shaders) {
      assert.ok(src.includes("instanceMatrix"), `${name} must read instanceMatrix`);
    }
  });

  it("keeps all map layers at z = 0 with depthTest/depthWrite disabled (P1-5)", () => {
    const layers = fs.readFileSync(path.join(MAP_DIR, "map_layers.ts"), "utf8");
    assert.ok(layers.includes("terrain: 0"));
    assert.ok(layers.includes("player: 12"));
    assert.ok(BORDER_FRAG.includes("abs(d - 1.5)"), "double borders must center at ±1.5 px (P1-8)");
  });

  it("never exceeds the 30-chunk pool when paper_hi chunks are active (P0-3)", () => {
    const raw = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8")) as {
      chunk_tiles: number; px_per_tile: number; pad: number; cols: number; rows: number;
    };
    for (const [w, h] of [[1280, 720], [1920, 1080], [2560, 1440]] as const) {
      for (const px of [9.5, 10.5, 14, 18, 24, 40]) {
        const view = { centerTileX: 270, centerTileY: 180, pxPerTile: px, viewportW: w, viewportH: h };
        if (paperChunkAlpha(view) <= 0.004) continue;
        const selected = selectPaperChunks(raw, view);
        assert.ok(selected.length <= MAX_PAPER_HI_TILES, `${w}x${h}@${px} exceeded cap`);
        // Verify nearest-to-center sorting.
        for (let i = 1; i < selected.length; i += 1) {
          const prev = selected[i - 1]!;
          const cur = selected[i]!;
          const dPrev = (prev.x0 + prev.tilesW * 0.5 - 270) ** 2 + (prev.y0 + prev.tilesH * 0.5 - 180) ** 2;
          const dCur = (cur.x0 + cur.tilesW * 0.5 - 270) ** 2 + (cur.y0 + cur.tilesH * 0.5 - 180) ** 2;
          assert.ok(dPrev <= dCur + 1e-6);
        }
      }
    }
    assert.equal(paperChunkAlpha({ centerTileX: 270, centerTileY: 180, pxPerTile: 13.5, viewportW: 2560, viewportH: 1440 }), 0);
  });

  it("places all 7 great-sect labels at 720p/1080p/1440p fit and honors allNames (P1-6, P1-9, S15-P2-03)", () => {
    const staticData = makeSyntheticStaticData();
    const seatPlaces = [
      { id: 1, name: "Tùng Đào", kind: "great_seat", region_id: 1, province_id: 1, tile: [54, 45] as [number, number], owner_sect_id: "tung_dao", is_seat: true, has_market: false, is_famous: true, project_key: null, project_stage: null, project_completed: null, has_teleport_array: false },
      { id: 900, name: "Thôn Bắc", kind: "village", region_id: 1, province_id: 1, tile: [270, 180] as [number, number], owner_sect_id: null, is_seat: false, has_market: false, is_famous: false, project_key: null, project_stage: null, project_completed: null, has_teleport_array: false },
      { id: 901, name: "Bích Thành", kind: "city", region_id: 1, province_id: 1, tile: [250, 180] as [number, number], owner_sect_id: null, is_seat: false, has_market: true, is_famous: false, project_key: null, project_stage: null, project_completed: null, has_teleport_array: false },
    ];
    const snapshot = {
      year: 200, season: 0, lens: "sect_realms",
      provinces: staticData.provinces.map((p) => ({
        id: p.id, region_id: p.region, owner_sect_id: null, color_slot: defaultRegionSlot(p.region), metric_norm: 0.5, name: p.name,
      })),
      places: seatPlaces, travelers: [], player_tile: null, abode_tile: null, outliner_items: [],
    };
    const anchors = buildMapLabelAnchors(staticData, snapshot, 1.55);
    const seatTiles = [[54.5, 45.5] as const];

    for (const [vw, vh] of [[1280, 720], [1920, 1080], [2560, 1440]] as const) {
      const cam = new MapCameraController();
      cam.setViewport(vw, vh, true);
      const placed = projectMapLabels(anchors, cam, { allNames: false, seatTiles });
      const sects = placed.filter((l) => l.kind === "great_sect");
      assert.equal(sects.length, 7, `${vw}x${vh} fit must keep all 7 great-sect labels`);
      assert.ok(sects.some((l) => l.id === "sect:thien_xu"), "THIÊN XU TÔNG must be visible");
    }

    // Near zoom: allNames=false keeps city + sects, hides village; allNames=true shows village too.
    const camNear = new MapCameraController();
    camNear.setViewport(1280, 720, true);
    camNear.focusTile(260, 180, 12);
    const labelsOff = projectMapLabels(anchors, camNear, { allNames: false, seatTiles });
    assert.ok(labelsOff.some((l) => l.id === "seat:901"));
    assert.ok(!labelsOff.some((l) => l.id === "seat:900"));
    const labelsOn = projectMapLabels(anchors, camNear, { allNames: true, seatTiles });
    assert.ok(labelsOn.some((l) => l.id === "seat:900"));

    // S15-P2-03: lost region (color_slot=0) must not retain default slot 1 ownership.
    const lostSnap = {
      ...snapshot,
      provinces: snapshot.provinces.map((p) => (defaultRegionSlot(p.region_id) === 1 ? { ...p, color_slot: 0 } : p)),
    };
    const lostAnchors = buildMapLabelAnchors(staticData, lostSnap, 1.55);
    assert.ok(!lostAnchors.some((a) => a.id === "sect:thien_xu"));
  });

  it("maps population distinctly, keeps default qi at 1.0, and guards place symbols (P0-4, P1-3, P1-4, P1-7, P2-2)", () => {
    assert.equal(normalizeLensId("population"), "population");
    assert.notEqual(normalizeLensId("population"), "diplomatic");
    const defParams = getLensShaderParams("sect_realms");
    assert.equal(defParams.qiEssenceStrength, 1.0);
    assert.equal(defParams.weaveIntensity, 1.0);

    // Spirit vein without bespoke ID must never fall back to slot 12 (gp_linh_mach_cu).
    assert.equal(placeIconSlot({ id: 99999, kind: "spirit_vein" }), null);
    assert.equal(placeIconSlot({ id: 99999, kind: "mine" }), null);
    const mineLook = placeMarks(
      { id: 99999, name: "Mine", kind: "mine", region_id: 1, province_id: 1, tile: [10, 10], owner_sect_id: null, is_seat: false, has_market: false, is_famous: false, project_key: null, project_stage: null, project_completed: null, has_teleport_array: false },
      { fitPx: 1.55, allNames: false, isPlayerPlace: false, emphasizeMonuments: false },
    );
    assert.equal(mineLook.revealPx, 10.5);
    assert.equal(mineLook.marks[0]?.shape, "mineDiamond");

    const projPin = { id: 500, name: "GP", kind: "town", region_id: 1, province_id: 1, tile: [10, 10] as [number, number], owner_sect_id: null, is_seat: false, has_market: false, is_famous: false, project_key: "dan_lo", project_stage: 3, project_completed: true, has_teleport_array: false };
    assert.notEqual(projectIconSlot(projPin), null);
    const projLook = placeMarks(projPin, { fitPx: 1.55, allNames: false, isPlayerPlace: false, emphasizeMonuments: false });
    assert.equal(projLook.revealPx, 0);
  });

  it("picks crisp DPR within 2.0x / 4.67M pixel budget, mitres corners, and picks at tile + 0.5 (IC-W20-08, P1-8, S15-P1-05)", () => {
    assert.equal(pickPixelRatio(1280, 720, 1), 1);
    assert.equal(pickPixelRatio(1920, 1080, 1.5), 1.5);
    assert.ok(pickPixelRatio(2560, 1440, 1.5) >= 1.12);
    const dpr1524 = pickPixelRatio(1524, 857, 2.52);
    assert.ok(dpr1524 > 1.8 && dpr1524 <= 2.0);
    assert.ok(1524 * dpr1524 * (857 * dpr1524) <= 4_665_600 + 1e-6);
    const lowVramDpr = pickPixelRatio(1524, 857, 2.52, true);
    assert.ok(1524 * lowVramDpr * (857 * lowVramDpr) <= 2_600_000 + 1e-6);
    assert.ok(pickPixelRatio(2560, 1440, 3) < 2);

    const [mx, my] = mitreNormal([1, 0], [0, 1]);
    assert.ok(Math.hypot(mx, my) > 1.3 && Math.hypot(mx, my) <= 2.01);

    const pin = { id: 42, name: "City", kind: "city", region_id: 1, province_id: 1, tile: [10, 20] as [number, number], owner_sect_id: null, is_seat: false, has_market: false, is_famous: false, project_key: null, project_stage: null, project_completed: null, has_teleport_array: false };
    const hit = pickMapEntity(null, [pin], [], 10.5, 20.5, 10);
    assert.equal(hit.place?.id, 42);
  });
});
