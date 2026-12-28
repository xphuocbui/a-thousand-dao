/**
 * Unit tests for `#5` Map Pin & Cluster Label Collision Avoidance
 * (`map_label_avoidance.ts`, `map_scene_interact.ts`, `province_picker.ts`, `map_markers.ts`).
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

const {
  OFFSCREEN_MARGIN_PX,
  VIEWPORT_MARGIN_PX,
  deflectRoutePtsClearOfLabels,
  growRect,
  nudgePointClear,
  nudgeRectClearOfSegments,
  rectContainsPoint,
  rectsIntersect,
  repulseTravelerClusters,
  segmentIntersectsRect,
} = await import("../src/render/map/map_label_avoidance.js");
const { MAP_GRID_HEIGHT, MAP_GRID_WIDTH, MapCameraController } = await import("../src/render/map/map_camera.js");
const {
  ABODE_MEDALLION_PX,
  ABODE_MEDALLION_SAME_TILE_OFFSET_PX,
  ABODE_MEDALLION_SOLO_OFFSET_PX,
  PLAYER_MEDALLION_OFFSET_PX,
  PLAYER_MEDALLION_PX,
} = await import("../src/render/map/map_markers.js");
const {
  buildMapLabelExtraObstacles,
  collectGreatProjectObstacleRects,
  computeRepulsedTravelerPositions,
  computeSceneLabelsWithObstacles,
} = await import("../src/render/map/map_scene_interact.js");
const { WATCHED_TRAVELER_HIT_RADIUS_PX, pickMapEntity, pickTravelerCluster } = await import("../src/render/map/province_picker.js");

const BOUNDS = { x: 1280, y: 720 };

describe("Item #5: Map Pin & Cluster Label Collision Avoidance", () => {
  it("nudgePointClear: no-op when clear, orthogonal min-exit from single rect, radial ring fallback, 18px viewport clamp", () => {
    const clear = nudgePointClear({ x: 500, y: 300 }, [{ x0: 100, y0: 100, x1: 200, y1: 150 }], 12, BOUNDS);
    assert.deepEqual(clear, { x: 500, y: 300 });

    // Single rect: point sits closest to the top edge -> exits orthogonally upward.
    const box = { x0: 300, y0: 200, x1: 420, y1: 300 };
    const exited = nudgePointClear({ x: 360, y: 215 }, [box], 10, BOUNDS);
    assert.equal(exited.x, 360);
    assert.ok(exited.y < box.y0 - 10, `expected exit above ${box.y0 - 10}, got ${exited.y}`);
    assert.equal(rectContainsPoint(growRect(box, 10), exited), false);

    // Dense occluder cross where direct orthogonal exits hit neighbor rects -> radial ring finds clear pocket.
    const dense = [
      { x0: 480, y0: 280, x1: 520, y1: 320 },
      { x0: 480, y0: 235, x1: 520, y1: 278 },
      { x0: 480, y0: 322, x1: 520, y1: 365 },
      { x0: 435, y0: 280, x1: 478, y1: 320 },
      { x0: 522, y0: 280, x1: 565, y1: 320 },
    ];
    const radial = nudgePointClear({ x: 500, y: 300 }, dense, 6, BOUNDS);
    assert.ok(Math.hypot(radial.x - 500, radial.y - 300) >= 20, "expected radial displacement");
    for (const r of dense) {
      assert.equal(rectContainsPoint(growRect(r, 6), radial), false);
    }

    // Near viewport corner -> clamped strictly to 18px margin.
    const clamped = nudgePointClear({ x: 5, y: 5 }, [{ x0: 0, y0: 0, x1: 30, y1: 30 }], 8, { x: 400, y: 300 });
    assert.ok(clamped.x >= VIEWPORT_MARGIN_PX - 1e-6 || clamped.x === 5);
    if (clamped.x !== 5 || clamped.y !== 5) {
      assert.ok(clamped.x >= VIEWPORT_MARGIN_PX && clamped.x <= 400 - VIEWPORT_MARGIN_PX);
      assert.ok(clamped.y >= VIEWPORT_MARGIN_PX && clamped.y <= 300 - VIEWPORT_MARGIN_PX);
    }
    const edgeExit = nudgePointClear({ x: 20, y: 200 }, [{ x0: 0, y0: 150, x1: 28, y1: 250 }], 12, { x: 400, y: 300 });
    assert.ok(edgeExit.x >= VIEWPORT_MARGIN_PX && edgeExit.x <= 400 - VIEWPORT_MARGIN_PX);
    assert.ok(edgeExit.y >= VIEWPORT_MARGIN_PX && edgeExit.y <= 300 - VIEWPORT_MARGIN_PX);
    assert.equal(rectContainsPoint(growRect({ x0: 0, y0: 150, x1: 28, y1: 250 }, 12), edgeExit), false);
  });

  it("repulseTravelerClusters: separates colliding clusters, sect label, and Great Project icon with watched +2 radius", () => {
    const sectLabel = { x0: 340, y0: 270, x1: 480, y1: 310 };
    const gpIcon = { x0: 380, y0: 215, x1: 440, y1: 275 };
    const res = repulseTravelerClusters(
      [
        { id: "c1", basePos: { x: 410, y: 290 }, count: 1, hasWatched: false },
        { id: "c2", basePos: { x: 410, y: 290 }, count: 4, hasWatched: true },
        { id: "c3", basePos: { x: 412, y: 292 }, count: 2, hasWatched: false },
      ],
      [sectLabel, gpIcon],
      BOUNDS,
      { pxPerTile: 4 },
    );
    assert.equal(res.clusters.length, 3);
    assert.equal(res.placedRects.length, 3);
    assert.equal(res.clusters[0]?.discRadius, 13);
    assert.equal(res.clusters[1]?.discRadius, 16); // 14 cluster + 2 watched
    assert.equal(res.clusters[2]?.discRadius, 14);

    // Zero overlap with sect label, GP icon, or pairwise between placed discs.
    for (let i = 0; i < res.clusters.length; i += 1) {
      const ci = res.clusters[i]!;
      assert.equal(rectsIntersect(ci.pinRect, sectLabel), false, `cluster ${i} overlaps sect label`);
      assert.equal(rectsIntersect(ci.pinRect, gpIcon), false, `cluster ${i} overlaps GP icon`);
      assert.equal(ci.tileOffsetX, ci.offsetX / 4);
      assert.equal(ci.tileOffsetY, ci.offsetY / 4);
      for (let j = i + 1; j < res.clusters.length; j += 1) {
        const cj = res.clusters[j]!;
        assert.equal(rectsIntersect(ci.pinRect, cj.pinRect), false, `cluster ${i} overlaps cluster ${j}`);
      }
    }
  });

  it("segmentIntersectsRect: exact Liang-Barsky hits, misses, interior, tangent/edge, and corner graze", () => {
    const r = { x0: 100, y0: 100, x1: 200, y1: 160 };
    assert.equal(segmentIntersectsRect({ x: 50, y: 130 }, { x: 250, y: 130 }, r), true); // horizontal through
    assert.equal(segmentIntersectsRect({ x: 150, y: 40 }, { x: 150, y: 220 }, r), true); // vertical through
    assert.equal(segmentIntersectsRect({ x: 80, y: 80 }, { x: 220, y: 180 }, r), true); // diagonal through
    assert.equal(segmentIntersectsRect({ x: 120, y: 120 }, { x: 180, y: 140 }, r), true); // fully interior
    assert.equal(segmentIntersectsRect({ x: 120, y: 120 }, { x: 300, y: 120 }, r), true); // endpoint inside
    assert.equal(segmentIntersectsRect({ x: 50, y: 100 }, { x: 250, y: 100 }, r), true); // tangent top edge
    assert.equal(segmentIntersectsRect({ x: 80, y: 120 }, { x: 120, y: 80 }, r), true); // corner graze at (100,100)
    assert.equal(segmentIntersectsRect({ x: 50, y: 99 }, { x: 250, y: 99 }, r), false); // parallel miss
    assert.equal(segmentIntersectsRect({ x: 210, y: 100 }, { x: 300, y: 150 }, r), false); // right miss
    assert.equal(segmentIntersectsRect({ x: 80, y: 119 }, { x: 119, y: 80 }, r), false); // diagonal near miss
    assert.equal(segmentIntersectsRect({ x: 10, y: 10 }, { x: 10, y: 10 }, r), false); // zero-length miss
    assert.equal(segmentIntersectsRect({ x: 150, y: 130 }, { x: 150, y: 130 }, r), true); // zero-length hit
  });

  it("deflectRoutePtsClearOfLabels: deflected polyline clears label rects while preserving endpoints", () => {
    const start = { x: 100, y: 300 };
    const end = { x: 600, y: 300 };
    const labels = [
      { x0: 250, y0: 270, x1: 350, y1: 330 },
      { x0: 410, y0: 260, x1: 500, y1: 340 },
    ];
    assert.equal(segmentIntersectsRect(start, end, growRect(labels[0]!, 8)), true);
    const deflected = deflectRoutePtsClearOfLabels([start, end], labels, 8);
    assert.ok(deflected.length >= 3, "expected at least 1 detour waypoint");
    assert.deepEqual(deflected[0], start);
    assert.deepEqual(deflected[deflected.length - 1], end);
    for (let i = 0; i < deflected.length - 1; i += 1) {
      const a = deflected[i]!;
      const b = deflected[i + 1]!;
      for (const lr of labels) {
        assert.equal(
          segmentIntersectsRect(a, b, growRect(lr, 8)),
          false,
          `segment ${i} (${a.x},${a.y})->(${b.x},${b.y}) still intersects label`,
        );
      }
    }
  });

  it("nudgeRectClearOfSegments: shifts label rect clear of route segments and avoidRects without hitting taken rects", () => {
    const rect = { x0: 200, y0: 200, x1: 320, y1: 230 };
    const segs = [[{ x: 100, y: 215 }, { x: 420, y: 215 }] as const];
    const taken = [{ x0: 200, y0: 165, x1: 320, y1: 195 }]; // blocks moving straight up
    const avoid = [{ x0: 240, y0: 228, x1: 280, y1: 258 }]; // forces extra vertical clearance downward
    const nudged = nudgeRectClearOfSegments(rect, segs, 6, 80, 620, taken, avoid, 6);
    assert.equal(segmentIntersectsRect(segs[0]![0], segs[0]![1], growRect(nudged, 6)), false);
    assert.equal(rectsIntersect(growRect(nudged, 6), avoid[0]!), false);
    assert.equal(rectsIntersect(growRect(nudged, -3), growRect(taken[0]!, -3)), false);
    assert.ok(nudged.y0 >= 80 && nudged.y1 <= 620);
  });

  it("wire-up: Great Projects & travelers feed buildMapLabelExtraObstacles, and pickTravelerCluster hits repulsed positions", () => {
    const cam = new MapCameraController();
    cam.setViewport(1280, 720, true);
    const gpPlace = {
      id: 42,
      name: "Great Furnace",
      kind: "city",
      region_id: 1,
      province_id: 1,
      tile: [270, 180] as [number, number],
      owner_sect_id: null,
      is_seat: true,
      has_market: true,
      is_famous: true,
      project_key: "dan_lo",
      project_stage: 3,
      project_completed: true,
      has_teleport_array: false,
    };
    const gpRects = collectGreatProjectObstacleRects([gpPlace], cam);
    assert.equal(gpRects.length, 1);

    const travelers = [
      { tile: [270, 180] as [number, number], place_id: 42, count: 3, sample_person_id: "p1", sample_name: "A", has_watched: true, route_tiles: [] },
      { tile: [270, 180] as [number, number], place_id: 42, count: 1, sample_person_id: "p2", sample_name: "B", has_watched: false, route_tiles: [] },
    ];
    const extra = buildMapLabelExtraObstacles([270, 180], null, [], [], cam, [gpPlace], [{ x0: 500, y0: 300, x1: 530, y1: 330 }]);
    assert.ok(extra.length >= 3, "expected player + GP + traveler obstacle rects");

    const [sx, sy] = cam.tileToScreen(270.5, 180.5);
    const fakeLabel = { id: "sect:lac_ha", text: "LẠC HÀ TÔNG", lines: ["LẠC HÀ TÔNG"], kind: "great_sect" as const, screenX: Math.round(sx), screenY: Math.round(sy), fontSize: 28 };
    const layout = computeRepulsedTravelerPositions(travelers, [fakeLabel], cam, { places: [gpPlace], playerTile: [270, 180] });
    assert.equal(layout.tiles.length, 2);

    const rep0 = layout.tiles[0]!;
    const rep1 = layout.tiles[1]!;
    const px = cam.snapshot().pxPerTile;
    // Raw coordinate must NOT hit when repulsed far away; exact repulsed coordinate MUST hit each cluster!
    assert.equal(pickTravelerCluster(travelers, rep0[0], rep0[1], px, 14, layout.tiles)?.sample_person_id, "p1");
    assert.equal(pickTravelerCluster(travelers, rep1[0], rep1[1], px, 14, layout.tiles)?.sample_person_id, "p2");
    assert.equal(pickTravelerCluster(travelers, 270.5, 180.5, px, 14, layout.tiles), null);

    // pickMapEntity also honors repulsed coordinates cleanly.
    const entity = pickMapEntity(null, [gpPlace], travelers, rep1[0], rep1[1], px, undefined, layout.tiles);
    assert.equal(entity.traveler?.sample_person_id, "p2");
  });

  it("P1-1: off-screen traveler pins stay at basePos (-639) with zero offset and do not occlude on-screen pins", () => {
    const offscreenOcc = { x0: -700, y0: 100, x1: -580, y1: 300 };
    const untouched = nudgePointClear({ x: -639, y: 200 }, [offscreenOcc], 15, BOUNDS);
    assert.deepEqual(untouched, { x: -639, y: 200 });

    const res = repulseTravelerClusters(
      [
        { id: "off1", basePos: { x: -639, y: 200 }, count: 1, hasWatched: false },
        { id: "off2", basePos: { x: -639, y: 200 }, count: 3, hasWatched: true },
        { id: "on1", basePos: { x: 400, y: 300 }, count: 1, hasWatched: false },
      ],
      [offscreenOcc],
      BOUNDS,
      { pxPerTile: 4 },
    );
    assert.equal(res.clusters.length, 3);
    assert.equal(res.placedRects.length, 1, "only the on-screen pin should register as an occluder");
    for (const idx of [0, 1] as const) {
      const c = res.clusters[idx]!;
      assert.deepEqual(c.pos, { x: -639, y: 200 });
      assert.equal(c.offsetX, 0);
      assert.equal(c.offsetY, 0);
      assert.equal(c.tileOffsetX, 0);
      assert.equal(c.tileOffsetY, 0);
    }
    assert.deepEqual(res.clusters[2]!.pos, { x: 400, y: 300 });
    assert.ok(OFFSCREEN_MARGIN_PX > 0);
  });

  it("P1-2: clicking a displaced traveler pin resolves provinceId from traveler.tile (fallback to cursor when 0)", () => {
    const idGrid = new Uint16Array(MAP_GRID_WIDTH * MAP_GRID_HEIGHT);
    // Province 11 covers tile (100, 100); neighboring Province 22 covers tile (110, 100); tile (120, 100) is sea (0).
    idGrid[100 * MAP_GRID_WIDTH + 100] = 11;
    idGrid[100 * MAP_GRID_WIDTH + 110] = 22;

    const landTraveler = {
      tile: [100, 100] as [number, number],
      place_id: null,
      count: 1,
      sample_person_id: "p_land",
      sample_name: "Wanderer",
      has_watched: false,
      route_tiles: [],
    };
    const seaTraveler = {
      tile: [120, 100] as [number, number],
      place_id: null,
      count: 1,
      sample_person_id: "p_sea",
      sample_name: "Voyager",
      has_watched: false,
      route_tiles: [],
    };

    // Displaced over neighbor province 22 -> must still select traveler's own province 11.
    const landPick = pickMapEntity(idGrid, [], [landTraveler], 110.5, 100.5, 4, undefined, [[110.5, 100.5]]);
    assert.equal(landPick.traveler?.sample_person_id, "p_land");
    assert.equal(landPick.provinceId, 11);

    // Coastal/sea traveler (provinceId 0 at traveler.tile) -> falls back to cursor tile's province 22.
    const seaPick = pickMapEntity(idGrid, [], [seaTraveler], 110.5, 100.5, 4, undefined, [[110.5, 100.5]]);
    assert.equal(seaPick.traveler?.sample_person_id, "p_sea");
    assert.equal(seaPick.provinceId, 22);
  });

  it("P1-3: pin on abode tile is repulsed clear of the offset abode medallion (solo and shared-tile)", () => {
    const cam = new MapCameraController();
    cam.setViewport(1280, 720, true);
    const abodeTile: [number, number] = [270, 180];
    const [ax, ay] = cam.tileToScreen(abodeTile[0] + 0.5, abodeTile[1] + 0.5);
    const soloCenter = {
      x: ax + ABODE_MEDALLION_SOLO_OFFSET_PX[0],
      y: ay - ABODE_MEDALLION_SOLO_OFFSET_PX[1],
    };
    const abodeRadius = ABODE_MEDALLION_PX * 0.5;

    const pinOnAbode = {
      tile: abodeTile,
      place_id: null,
      count: 1,
      sample_person_id: "p_abode",
      sample_name: "Guest",
      has_watched: false,
      route_tiles: [],
    };
    const soloLayout = computeRepulsedTravelerPositions([pinOnAbode], [], cam, { abodeTile });
    const soloCl = soloLayout.result.clusters[0]!;
    const soloDist = Math.hypot(soloCl.pos.x - soloCenter.x, soloCl.pos.y - soloCenter.y);
    assert.ok(
      soloDist >= abodeRadius + soloCl.discRadius,
      `solo pin center (${soloCl.pos.x},${soloCl.pos.y}) too close to abode medallion (${soloCenter.x},${soloCenter.y}): dist=${soloDist.toFixed(1)} < ${abodeRadius + soloCl.discRadius}`,
    );

    // Same tile as player: abode uses [22, 18] and player uses [-22, 22] in world-up pixel offsets.
    const sharedLayout = computeRepulsedTravelerPositions([pinOnAbode], [], cam, {
      playerTile: abodeTile,
      abodeTile,
    });
    const sharedCl = sharedLayout.result.clusters[0]!;
    const sharedAbodeCenter = {
      x: ax + ABODE_MEDALLION_SAME_TILE_OFFSET_PX[0],
      y: ay - ABODE_MEDALLION_SAME_TILE_OFFSET_PX[1],
    };
    const playerCenter = {
      x: ax + PLAYER_MEDALLION_OFFSET_PX[0],
      y: ay - PLAYER_MEDALLION_OFFSET_PX[1],
    };
    assert.ok(
      Math.hypot(sharedCl.pos.x - sharedAbodeCenter.x, sharedCl.pos.y - sharedAbodeCenter.y) >= abodeRadius + sharedCl.discRadius,
      "pin must clear shared-tile abode medallion",
    );
    assert.ok(
      Math.hypot(sharedCl.pos.x - playerCenter.x, sharedCl.pos.y - playerCenter.y) >= PLAYER_MEDALLION_PX * 0.5 + sharedCl.discRadius,
      "pin must clear shared-tile player medallion",
    );
  });

  it("P2: watched traveler pick radius matches 16px visual radius and Great Project stage invalidates obstacleSig", () => {
    assert.equal(WATCHED_TRAVELER_HIT_RADIUS_PX, 16);
    const watched = {
      tile: [100, 100] as [number, number],
      place_id: null,
      count: 2,
      sample_person_id: "p_watched",
      sample_name: "Rival",
      has_watched: true,
      route_tiles: [],
    };
    const unwatched = { ...watched, sample_person_id: "p_unwatched", has_watched: false };
    // At pxPerTile = 1, 15.5 tile units == 15.5 px (hits watched 16px, misses unwatched 14px).
    assert.equal(pickTravelerCluster([watched], 116.0, 100.5, 1, 14)?.sample_person_id, "p_watched");
    assert.equal(pickTravelerCluster([unwatched], 116.0, 100.5, 1, 14), null);

    const cam = new MapCameraController();
    cam.setViewport(1280, 720, true);
    const anchors = [
      { id: "sect:t", text: "TEST", lines: ["TEST"], kind: "great_sect" as const, tileX: 270, tileY: 180, widthTiles: 40, priority: 100, revealPx: 0, alwaysShow: true },
    ];
    const basePlace = {
      id: 77,
      name: "Stage Test",
      kind: "city",
      region_id: 1,
      province_id: 1,
      tile: [270, 180] as [number, number],
      owner_sect_id: null,
      is_seat: false,
      has_market: false,
      is_famous: false,
      project_key: "dan_lo",
      project_stage: 1,
      project_completed: false,
      has_teleport_array: false,
    };
    const makeSnap = (stage: number, completed: boolean) => ({
      year: 200,
      season: 0,
      lens: "sect_realms",
      provinces: [],
      places: [{ ...basePlace, project_stage: stage, project_completed: completed }],
      travelers: [],
      player_tile: null,
      abode_tile: null,
      outliner_items: [],
      sect_labels: {},
      region_labels: {},
    });
    const first = computeSceneLabelsWithObstacles({
      anchors, cameraCtrl: cam, seatTiles: [], snapshot: makeSnap(1, false), tradeHubs: [], allNames: false, locale: "en", prevKey: "",
    });
    assert.notEqual(first, null);
    const same = computeSceneLabelsWithObstacles({
      anchors, cameraCtrl: cam, seatTiles: [], snapshot: makeSnap(1, false), tradeHubs: [], allNames: false, locale: "en", prevKey: first!.key,
    });
    assert.equal(same, null);
    const stageUp = computeSceneLabelsWithObstacles({
      anchors, cameraCtrl: cam, seatTiles: [], snapshot: makeSnap(2, false), tradeHubs: [], allNames: false, locale: "en", prevKey: first!.key,
    });
    assert.notEqual(stageUp, null, "Great Project stage change must invalidate obstacleSig");
    const completed = computeSceneLabelsWithObstacles({
      anchors, cameraCtrl: cam, seatTiles: [], snapshot: makeSnap(2, true), tradeHubs: [], allNames: false, locale: "en", prevKey: stageUp!.key,
    });
    assert.notEqual(completed, null, "Great Project completion change must invalidate obstacleSig");
  });

  it("R2-S2 P1-3 & P2: setTravelersVisible emits labels and Great Projects lens boosts obstacle rects by 1.28x", () => {
    const mapSceneSrc = fs.readFileSync(
      path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../src/render/map/map_scene.ts"),
      "utf8",
    );
    const tvLine = mapSceneSrc.split(/\r?\n/).find((l) => l.includes("setTravelersVisible(visible: boolean)"));
    assert.ok(tvLine !== undefined, "expected MapScene.setTravelersVisible method");
    assert.ok(tvLine.includes("this.travelersVisible === visible"), "should early-return when unchanged");
    assert.ok(tvLine.includes("this.emitLabelsIfChanged()"), "should re-emit labels when travelers toggle");
    assert.ok(tvLine.includes("this.callbacks.onRenderNeeded?.()"), "should trigger re-render");

    const cam = new MapCameraController();
    cam.setViewport(1280, 720, true);
    const gpPlace = {
      id: 88,
      name: "Monumental Spire",
      kind: "city",
      region_id: 1,
      province_id: 1,
      tile: [270, 180] as [number, number],
      owner_sect_id: null,
      is_seat: false,
      has_market: false,
      is_famous: true,
      project_key: "dan_lo",
      project_stage: 3,
      project_completed: true,
      has_teleport_array: false,
    };
    const baseRect = collectGreatProjectObstacleRects([gpPlace], cam, false)[0]!;
    const boostedRect = collectGreatProjectObstacleRects([gpPlace], cam, true)[0]!;
    // Remove fixed padding (x: +4 left / +4 right = 8; y: +4 top / +6 bottom = 10) to recover raw `side`.
    const baseSide = baseRect.x1 - baseRect.x0 - 8;
    const boostedSide = boostedRect.x1 - boostedRect.x0 - 8;
    assert.ok(Math.abs(boostedSide / baseSide - 1.28) < 1e-6, `expected 1.28x width boost, got ${boostedSide / baseSide}`);
    assert.ok(
      Math.abs((boostedRect.y1 - boostedRect.y0 - 10) / (baseRect.y1 - baseRect.y0 - 10) - 1.28) < 1e-6,
      "expected 1.28x height boost",
    );

    // Also verify computeSceneLabelsWithObstacles wires `great_projects` lens into traveler repulsion.
    const travelerOnMonument = {
      tile: [270, 180] as [number, number],
      place_id: 88,
      count: 1,
      sample_person_id: "p_gp",
      sample_name: "Pilgrim",
      has_watched: false,
      route_tiles: [],
    };
    const [gx, gy] = cam.tileToScreen(270.5, 180.5);
    const makeLensSnap = (lens: string) => ({
      year: 200,
      season: 0,
      lens,
      provinces: [],
      places: [gpPlace],
      travelers: [travelerOnMonument],
      player_tile: null,
      abode_tile: null,
      outliner_items: [],
      sect_labels: {},
      region_labels: {},
    });
    const gpAnchors = [
      { id: "sect:gp", text: "FAR", lines: ["FAR"], kind: "great_sect" as const, tileX: 50, tileY: 50, widthTiles: 20, priority: 100, revealPx: 0, alwaysShow: true },
    ];
    const normalRes = computeSceneLabelsWithObstacles({
      anchors: gpAnchors, cameraCtrl: cam, seatTiles: [], snapshot: makeLensSnap("sect_realms"), tradeHubs: [], allNames: false, locale: "en", prevKey: "",
    });
    const gpRes = computeSceneLabelsWithObstacles({
      anchors: gpAnchors, cameraCtrl: cam, seatTiles: [], snapshot: makeLensSnap("great_projects"), tradeHubs: [], allNames: false, locale: "en", prevKey: "",
    });
    assert.ok(normalRes !== null && gpRes !== null);
    const [nx, ny] = cam.tileToScreen(normalRes.repulsedTravelerTiles[0]![0], normalRes.repulsedTravelerTiles[0]![1]);
    const [bx, by] = cam.tileToScreen(gpRes.repulsedTravelerTiles[0]![0], gpRes.repulsedTravelerTiles[0]![1]);
    const normalDist = Math.hypot(nx - gx, ny - gy);
    const gpDist = Math.hypot(bx - gx, by - gy);
    assert.ok(
      gpDist > normalDist + 1,
      `expected great_projects lens to repulse traveler further (${gpDist.toFixed(1)}px vs ${normalDist.toFixed(1)}px)`,
    );
  });
});
