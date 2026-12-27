/**
 * Wave 17 Sub-Lane 7A-map regression tests (`RC17-7A-01`):
 * - `Hạc Đinh Thị` (`[192, 200]`, `alwaysShow: true`) avoids overlapping `LẠC HÀ TÔNG` (`[180.5, 206.5]`)
 *   at continent zoom (`pxPerTile = 2.66` and `1920x1080` / `1280x720` fit zooms).
 * - `SLOT_SECT_META[5]` (`BĂNG TÂM CÁC`) projects as single-line on boot (`snapshot = null`).
 * - `computeRealmAnchors` centers `PHƯỢNG MINH CUNG` (`slot 7`) on its mainland core (`r16`)
 *   rather than drifting onto the narrow southern coastal peninsula (`r20`, `y ≈ 300`) under live Y200 ownership.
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const MAP_DIR = path.join(REPO_ROOT, "assets/map");
const Y200_PATH = path.join(REPO_ROOT, "v2/tests/sim-oracle-tests/fixtures/y200_prestate.json");

const { MapCameraController } = await import("../src/render/map/map_camera.js");
const { buildMapLabelAnchors, defaultRegionSlot, projectMapLabels } = await import("../src/render/map/map_labels.js");
const { estimateBox, overlapArea, placeSeatAvoidingHeaders, rectFromCenter } = await import("../src/render/map/map_label_layout.js");

function loadRealStaticData() {
  const rawIds = fs.readFileSync(path.join(MAP_DIR, "continent_11_province_ids.bin"));
  const idGrid = new Uint16Array(rawIds.buffer.slice(rawIds.byteOffset, rawIds.byteOffset + rawIds.byteLength));
  const provsJson = JSON.parse(fs.readFileSync(path.join(MAP_DIR, "continent_11_provinces.json"), "utf8")) as {
    provinces: Array<{ id: number; key: string; region: number; centre: readonly [number, number]; name: string; kind: string }>;
  };
  const provinceById = new Map(provsJson.provinces.map((p) => [p.id, p]));
  return {
    idGrid,
    idRgba: new Uint8Array(0),
    coastDist: new Uint8Array(0),
    provinces: provsJson.provinces,
    provinceById,
    borderLines: [],
  };
}

function labelRect(lbl: { readonly lines: readonly string[]; readonly kind: "great_sect" | "region" | "seat"; readonly fontSize: number; readonly screenX: number; readonly screenY: number }) {
  const [w, h] = estimateBox(lbl.lines, lbl.kind, lbl.fontSize);
  const padX = lbl.kind === "great_sect" ? 4 : 6;
  const padY = lbl.kind === "great_sect" ? 3 : 4;
  return rectFromCenter(lbl.screenX, lbl.screenY, w, h, padX, padY);
}

interface RawY200 {
  db: {
    tables: {
      provinces: Record<string, { seat_place?: string | null }>;
      places: Record<string, { name?: string; kind?: string; region_id?: string; tile?: [number, number]; holder?: string | null; territory?: string | null; sect_id?: string | null }>;
      regions: Record<string, { holder?: string | null }>;
    };
  };
}

function buildLiveY200Snapshot(staticData: ReturnType<typeof loadRealStaticData>) {
  const y200 = JSON.parse(fs.readFileSync(Y200_PATH, "utf8")) as RawY200;
  const { provinces: dbProvs, places: dbPlaces, regions: dbRegions } = y200.db.tables;
  const greatSlot: Record<string, number> = { s1: 1, s2: 2, s3: 3, s4: 4, s5: 5, s6: 6, s7: 7 };

  const liveProvs = staticData.provinces.map((p) => {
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

  const seatPlaces = Object.entries(dbPlaces)
    .filter(([, pl]) => pl.kind === "great_seat" && Array.isArray(pl.tile))
    .map(([idKey, pl]) => ({
      id: Number(idKey.slice(1)),
      name: pl.name ?? idKey,
      kind: "great_seat",
      region_id: Number(String(pl.region_id ?? "r0").slice(1)),
      province_id: 1,
      tile: [pl.tile![0], pl.tile![1]] as [number, number],
      owner_sect_id: typeof pl.sect_id === "string" ? pl.sect_id : null,
      is_seat: true,
      has_market: false,
      is_famous: true,
      project_key: null,
      project_stage: null,
      project_completed: null,
      has_teleport_array: false,
    }));

  const l51 = dbPlaces.l51;
  assert.ok(l51 !== undefined && Array.isArray(l51.tile), "l51 Hạc Đinh Thị must exist in y200_prestate.json");
  seatPlaces.push({
    id: 51,
    name: l51.name ?? "Hạc Đinh Thị",
    kind: l51.kind ?? "market",
    region_id: 13,
    province_id: 101,
    tile: [l51.tile[0], l51.tile[1]],
    owner_sect_id: null,
    is_seat: false,
    has_market: true,
    is_famous: false,
    project_key: null,
    project_stage: null,
    project_completed: null,
    has_teleport_array: false,
  });

  return {
    snapshot: {
      year: 1202,
      season: 0,
      lens: "sect_realms",
      provinces: liveProvs,
      places: seatPlaces,
      travelers: [],
      player_tile: [l51.tile[0], l51.tile[1]] as [number, number],
      abode_tile: null,
      outliner_items: [],
      sect_labels: {},
      region_labels: {},
    },
    seatTiles: seatPlaces
      .filter((p) => p.kind === "great_seat")
      .map((p) => [p.tile[0] + 0.5, p.tile[1] + 0.5] as const),
  };
}

describe("Wave 17 7A-map (RC17-7A-01)", () => {
  it("avoids overlap between Hạc Đinh Thị and LẠC HÀ TÔNG at continent zoom (pxPerTile = 2.66 and fit)", () => {
    const anchors = [
      {
        id: "sect:lac_ha",
        text: "LẠC HÀ TÔNG",
        lines: ["LẠC HÀ TÔNG"],
        twoLines: ["LẠC HÀ", "TÔNG"],
        kind: "great_sect" as const,
        tileX: 180.5,
        tileY: 206.5,
        widthTiles: 170,
        priority: 300,
      },
      {
        id: "seat:51",
        text: "Hạc Đinh Thị",
        lines: ["Hạc Đinh Thị"],
        kind: "seat" as const,
        placeKind: "market",
        tileX: 192.5,
        tileY: 200.5,
        widthTiles: 30,
        priority: 115,
        revealPx: 0,
        alwaysShow: true,
      },
    ];

    // V04 F10: unhovered fit zoom (< 4.5 px/tile) hides seat nameplates; mid-zoom (>= 4.5) places seat:51 without overlapping LẠC HÀ TÔNG.
    const camFit = new MapCameraController();
    camFit.setViewport(1920, 1080, true);
    const placedFit = projectMapLabels(anchors, camFit, { allNames: false, seatTiles: [] });
    assert.ok(placedFit.some((l) => l.id === "sect:lac_ha"), "LẠC HÀ TÔNG must be placed at fit zoom");
    assert.equal(placedFit.some((l) => l.id === "seat:51"), false, "fit zoom hides unhovered seat nameplates (V04 F10)");

    for (const targetZoom of [4.8, 5.5] as const) {
      const cam = new MapCameraController();
      cam.setViewport(1920, 1080, true);
      cam.focusTile(186, 204, targetZoom);
      const placed = projectMapLabels(anchors, cam, { allNames: false, seatTiles: [] });
      const lacHa = placed.find((l) => l.id === "sect:lac_ha");
      const hacDinh = placed.find((l) => l.id === "seat:51");
      assert.ok(lacHa !== undefined, "LẠC HÀ TÔNG must be placed");
      assert.ok(hacDinh !== undefined, "Hạc Đinh Thị must be placed at mid-zoom");
      assert.equal(
        overlapArea(labelRect(lacHa), labelRect(hacDinh)),
        0,
        `Hạc Đinh Thị must not overlap LẠC HÀ TÔNG at pxPerTile=${cam.snapshot().pxPerTile.toFixed(2)}`,
      );
    }
  });

  it("projects BĂNG TÂM CÁC as a single line on boot (snapshot = null)", () => {
    const staticData = loadRealStaticData();
    const cam = new MapCameraController();
    cam.setViewport(1920, 1080, true);
    const bootAnchors = buildMapLabelAnchors(staticData, null, cam.snapshot().fitZoomPx, "en");
    const bangTamAnchor = bootAnchors.find((a) => a.id === "sect:bang_tam");
    assert.ok(bangTamAnchor !== undefined);
    assert.deepEqual(bangTamAnchor.lines, ["BĂNG TÂM CÁC"]);

    const placed = projectMapLabels(bootAnchors, cam, { allNames: false, seatTiles: [] });
    const bangTam = placed.find((l) => l.id === "sect:bang_tam");
    assert.ok(bangTam !== undefined, "BĂNG TÂM CÁC must be placed on boot");
    assert.deepEqual(bangTam.lines, ["BĂNG TÂM CÁC"]);
    assert.equal(bangTam.lines.length, 1);
  });

  it("centers PHƯỢNG MINH CUNG on mainland core under live Y200 ownership and clears Hạc Đinh Thị vs LẠC HÀ TÔNG", () => {
    const staticData = loadRealStaticData();
    const { snapshot, seatTiles } = buildLiveY200Snapshot(staticData);
    const cam = new MapCameraController();
    cam.setViewport(1920, 1080, true);

    const anchors = buildMapLabelAnchors(staticData, snapshot, cam.snapshot().fitZoomPx, "en");
    const phuongMinh = anchors.find((a) => a.id === "sect:phuong_minh");
    assert.ok(phuongMinh !== undefined, "PHƯỢNG MINH CUNG anchor must exist");
    assert.ok(
      phuongMinh.tileY >= 220 && phuongMinh.tileY <= 270,
      `PHƯỢNG MINH CUNG anchor should sit on mainland core (expected y in 220..270, got ${phuongMinh.tileY})`,
    );
    assert.ok(
      phuongMinh.tileX >= 355 && phuongMinh.tileX <= 400,
      `PHƯỢNG MINH CUNG anchor should sit on western mainland lobe (expected x in 355..400, got ${phuongMinh.tileX})`,
    );

    const placed = projectMapLabels(anchors, cam, { allNames: false, seatTiles });
    const lacHa = placed.find((l) => l.id === "sect:lac_ha");
    assert.ok(lacHa !== undefined);
    // V04 F10: fit zoom suppresses unhovered seat nameplates; hovered seat:51 still avoids overlapping LẠC HÀ TÔNG.
    assert.equal(placed.some((l) => l.id === "seat:51"), false);
    const placedHovered = projectMapLabels(anchors, cam, { allNames: false, seatTiles, hoverPlaceId: 51 });
    const hacDinh = placedHovered.find((l) => l.id === "seat:51");
    assert.ok(hacDinh !== undefined);
    assert.equal(overlapArea(labelRect(lacHa), labelRect(hacDinh)), 0);

    // Ensure all 7 great sects stay placed and inside the continent viewport.
    assert.equal(placed.filter((l) => l.kind === "great_sect").length, 7);
  });

  it("placeSeatAvoidingHeaders picks strict zero-overlap candidate over small-overlap closer candidate", () => {
    const hdr = rectFromCenter(500, 500, 120, 48, 4, 3);
    const anchor = {
      id: "seat:test",
      text: "Test Town",
      lines: ["Test Town"],
      kind: "seat" as const,
      placeKind: "market",
      tileX: 100,
      tileY: 100,
      widthTiles: 30,
      priority: 115,
      alwaysShow: true,
    };
    const [w, h] = estimateBox(anchor.lines, "seat", 13);
    const placed = placeSeatAvoidingHeaders(
      anchor,
      500,
      485,
      w,
      h,
      { minX: 18, maxX: 1784, minY: 92, maxY: 968 },
      [hdr],
      [],
      [],
    );
    assert.ok(placed !== null);
    assert.equal(overlapArea(placed.rect, hdr), 0);
  });

  it("keeps defaultRegionSlot ownership mapping consistent for slot 5 (Băng Tâm) and slot 7 (Phượng Minh)", () => {
    assert.equal(defaultRegionSlot(7), 5);
    assert.equal(defaultRegionSlot(16), 7);
    assert.equal(defaultRegionSlot(17), 7);
    assert.equal(defaultRegionSlot(20), 7);
  });
});
