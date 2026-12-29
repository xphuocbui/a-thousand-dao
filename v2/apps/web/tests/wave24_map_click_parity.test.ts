/**
 * Wave 24 Regression & Contract Test Suite: v1 campaign map click & hover-tooltip parity.
 *
 * Covers:
 * 1. All 5 map click targets + priority ordering + observer-mode rules (`map_click_router.ts`).
 * 2. Fallback screen-space medallion detection when `medallionKind` is omitted by `map_scene.ts`.
 * 3. Hover tooltip key & label priority (`l<id>` > `traveler.sample_person_id` > `v<id>` > `null`).
 * 4. Player/Abode medallion screen-space hit-testing (`province_picker.ts`).
 * 5. Shell wiring contracts (`provinces/route.tsx`, `shell_nav_effects.ts`, `App.tsx`).
 * 6. Hygiene guardrails (`App.tsx <= 595` LOC, `<= 600` LOC, 0 CR, 0 `as any`, 0 raw `#hex`/`rgb`/`hsl`).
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
const SRC = path.resolve(HERE, "../src");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

const { MAP_GRID_HEIGHT, MAP_GRID_WIDTH } = await import("../src/render/map/map_camera.js");
const {
  PICK_ABODE_MEDALLION_PX,
  PICK_ABODE_MEDALLION_SAME_TILE_OFFSET_PX,
  PICK_ABODE_MEDALLION_SOLO_OFFSET_PX,
  PICK_PLAYER_MEDALLION_OFFSET_PX,
  PICK_PLAYER_MEDALLION_PX,
  pickMapEntity,
  pickMedallionKind,
} = await import("../src/render/map/province_picker.js");
const {
  resolveMapClickAction,
  resolveMapHoverLabel,
  resolveMapHoverTooltipKey,
} = await import("../src/ui/shell/map_click_router.js");

const SAMPLE_PLACE = {
  id: 42,
  name: "Jade Market",
  kind: "market",
  region_id: 1,
  province_id: 7,
  tile: [120, 90] as [number, number],
  owner_sect_id: "s1",
  is_seat: false,
  has_market: true,
  is_famous: false,
  has_teleport_array: false,
};

const SAMPLE_GP_PLACE = {
  ...SAMPLE_PLACE,
  id: 99,
  name: "Grand Furnace",
  project_key: "dan_lo",
  project_stage: 2,
  project_completed: false,
};

const SAMPLE_GP_DONE_PLACE = {
  ...SAMPLE_PLACE,
  id: 100,
  name: "Completed Furnace",
  project_key: "dan_lo",
  project_stage: 0,
  project_completed: true,
};

const SAMPLE_TRAVELER = {
  tile: [120, 90] as [number, number],
  place_id: 42,
  count: 2,
  sample_person_id: "p_wanderer_1",
  sample_name: "Tran Van A",
  has_watched: false,
  route_tiles: [],
};

const BASE_CLICK = {
  provinceId: 7,
  name: "Thanh Chau",
  screenX: 400,
  screenY: 300,
  tileX: 120.5,
  tileY: 90.5,
  place: null,
  traveler: null,
};

describe("Wave 24: v1 campaign map click & hover-tooltip parity", () => {
  it("routes all 5 click targets with strict v1 priority and observer rules", () => {
    // 1. Player medallion (highest priority)
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, medallionKind: "player", place: SAMPLE_PLACE, traveler: SAMPLE_TRAVELER },
        { observerMode: false },
      ),
      { kind: "window", windowKind: "character", subject: "", section: "" },
    );
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, medallionKind: "player", place: SAMPLE_PLACE, traveler: SAMPLE_TRAVELER },
        { observerMode: true },
      ),
      { kind: "places", subject: "l42" },
    );
    assert.equal(
      resolveMapClickAction(
        { ...BASE_CLICK, medallionKind: "player", place: null, traveler: SAMPLE_TRAVELER },
        { observerMode: true },
      ),
      null,
    );

    // 2. Abode medallion
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, medallionKind: "abode", place: SAMPLE_PLACE, traveler: SAMPLE_TRAVELER },
        { observerMode: false },
      ),
      { kind: "window", windowKind: "abode", subject: "", section: "" },
    );
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, medallionKind: "abode", place: SAMPLE_PLACE },
        { observerMode: true },
      ),
      { kind: "places", subject: "l42" },
    );
    assert.equal(
      resolveMapClickAction(
        { ...BASE_CLICK, medallionKind: "abode", place: null },
        { observerMode: true },
      ),
      null,
    );

    // 3. Traveler beats place and province: single traveler -> character; multi-traveler -> cluster picker
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, traveler: { ...SAMPLE_TRAVELER, count: 1 }, place: SAMPLE_PLACE },
        { observerMode: false },
      ),
      { kind: "window", windowKind: "character", subject: "p_wanderer_1", section: "" },
    );
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, traveler: SAMPLE_TRAVELER, place: SAMPLE_PLACE },
        { observerMode: false },
      ),
      { kind: "traveler_cluster", traveler: SAMPLE_TRAVELER, screenX: BASE_CLICK.screenX, screenY: BASE_CLICK.screenY },
    );

    // 4. Plain Place opens places_panel; active/completed Great Project opens provinces/works
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, place: SAMPLE_PLACE },
        { observerMode: false },
      ),
      { kind: "places", subject: "l42" },
    );
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, place: SAMPLE_GP_PLACE },
        { observerMode: false },
      ),
      { kind: "window", windowKind: "provinces", subject: "v7", section: "works" },
    );
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, place: SAMPLE_GP_DONE_PLACE },
        { observerMode: false },
      ),
      { kind: "window", windowKind: "provinces", subject: "v7", section: "works" },
    );
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, provinceId: 0, place: SAMPLE_GP_PLACE },
        { observerMode: false },
      ),
      { kind: "places", subject: "l99" },
    );

    // 5. Open province land opens provinces window (not tooltip lock)
    assert.deepEqual(
      resolveMapClickAction(BASE_CLICK, { observerMode: false }),
      { kind: "window", windowKind: "provinces", subject: "v7", section: "" },
    );

    // 6. Open ocean returns null
    assert.equal(
      resolveMapClickAction({ ...BASE_CLICK, provinceId: 0, name: "" }, { observerMode: false }),
      null,
    );
  });

  it("falls back to screen-space medallion hit-testing when event omits medallionKind", () => {
    const playerTile: readonly [number, number] = [100, 80];
    const px = 4;
    const playerHitX = playerTile[0] + 0.5 + PICK_PLAYER_MEDALLION_OFFSET_PX[0] / px;
    const playerHitY = playerTile[1] + 0.5 - PICK_PLAYER_MEDALLION_OFFSET_PX[1] / px;

    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, tileX: playerHitX, tileY: playerHitY, provinceId: 0 },
        { observerMode: false, playerTile, abodeTile: playerTile, pxPerTile: px },
      ),
      { kind: "window", windowKind: "character", subject: "", section: "" },
    );

    const abodeHitX = playerTile[0] + 0.5 + PICK_ABODE_MEDALLION_SAME_TILE_OFFSET_PX[0] / px;
    const abodeHitY = playerTile[1] + 0.5 - PICK_ABODE_MEDALLION_SAME_TILE_OFFSET_PX[1] / px;
    assert.deepEqual(
      resolveMapClickAction(
        { ...BASE_CLICK, tileX: abodeHitX, tileY: abodeHitY, provinceId: 0 },
        { observerMode: false, playerTile, abodeTile: playerTile, pxPerTile: px },
      ),
      { kind: "window", windowKind: "abode", subject: "", section: "" },
    );
  });

  it("resolves hover tooltip keys and labels with priority place > traveler > province", () => {
    assert.equal(
      resolveMapHoverTooltipKey({
        provinceId: 7,
        name: "Thanh Chau",
        screenX: 100,
        screenY: 100,
        place: SAMPLE_PLACE,
        traveler: SAMPLE_TRAVELER,
      }),
      "l42",
    );
    assert.equal(
      resolveMapHoverTooltipKey({
        provinceId: 7,
        name: "Thanh Chau",
        screenX: 100,
        screenY: 100,
        place: null,
        traveler: SAMPLE_TRAVELER,
      }),
      "p_wanderer_1",
    );
    assert.equal(
      resolveMapHoverTooltipKey({
        provinceId: 7,
        name: "Thanh Chau",
        screenX: 100,
        screenY: 100,
        place: null,
        traveler: null,
      }),
      "v7",
    );
    assert.equal(
      resolveMapHoverTooltipKey({
        provinceId: 0,
        name: "",
        screenX: 100,
        screenY: 100,
        place: null,
        traveler: null,
      }),
      null,
    );

    assert.equal(
      resolveMapHoverLabel({
        provinceId: 7,
        name: "Thanh Chau",
        screenX: 100,
        screenY: 100,
        place: SAMPLE_PLACE,
        traveler: null,
      }),
      "Jade Market (Thanh Chau)",
    );
    assert.equal(
      resolveMapHoverLabel({
        provinceId: 7,
        name: "Thanh Chau",
        screenX: 100,
        screenY: 100,
        place: null,
        traveler: SAMPLE_TRAVELER,
      }),
      "Tran Van A",
    );
  });

  it("hit-tests Player (38px) and Abode (32px solo & shared-tile) medallions accurately", () => {
    const px = 2;
    const pTile: readonly [number, number] = [200, 150];
    const soloAbodeTile: readonly [number, number] = [260, 150];

    // Player center & edge
    const pxC = pTile[0] + 0.5 + PICK_PLAYER_MEDALLION_OFFSET_PX[0] / px;
    const pyC = pTile[1] + 0.5 - PICK_PLAYER_MEDALLION_OFFSET_PX[1] / px;
    const pRadiusTiles = (PICK_PLAYER_MEDALLION_PX * 0.5) / px;
    assert.equal(pickMedallionKind(pxC, pyC, px, pTile, soloAbodeTile), "player");
    assert.equal(pickMedallionKind(pxC + pRadiusTiles - 0.1, pyC, px, pTile, soloAbodeTile), "player");
    assert.equal(pickMedallionKind(pxC + pRadiusTiles + 0.2, pyC, px, pTile, soloAbodeTile), null);

    // Solo abode center & edge
    const sxC = soloAbodeTile[0] + 0.5 + PICK_ABODE_MEDALLION_SOLO_OFFSET_PX[0] / px;
    const syC = soloAbodeTile[1] + 0.5 - PICK_ABODE_MEDALLION_SOLO_OFFSET_PX[1] / px;
    const aRadiusTiles = (PICK_ABODE_MEDALLION_PX * 0.5) / px;
    assert.equal(pickMedallionKind(sxC, syC, px, pTile, soloAbodeTile), "abode");
    assert.equal(pickMedallionKind(sxC, syC - aRadiusTiles + 0.1, px, pTile, soloAbodeTile), "abode");
    assert.equal(pickMedallionKind(sxC, syC - aRadiusTiles - 0.2, px, pTile, soloAbodeTile), null);

    // Shared-tile abode uses [+22, +18] offset
    const sharedX = pTile[0] + 0.5 + PICK_ABODE_MEDALLION_SAME_TILE_OFFSET_PX[0] / px;
    const sharedY = pTile[1] + 0.5 - PICK_ABODE_MEDALLION_SAME_TILE_OFFSET_PX[1] / px;
    assert.equal(pickMedallionKind(sharedX, sharedY, px, pTile, pTile), "abode");

    // pickMapEntity exposes medallionKind and stays backwards-compatible without abodeTile
    const idGrid = new Uint16Array(MAP_GRID_WIDTH * MAP_GRID_HEIGHT);
    idGrid[150 * MAP_GRID_WIDTH + 200] = 12;
    const picked = pickMapEntity(idGrid, [SAMPLE_PLACE], [SAMPLE_TRAVELER], pxC, pyC, px, {
      playerTile: pTile,
      abodeTile: pTile,
    });
    assert.equal(picked.medallionKind, "player");
    const legacyPicked = pickMapEntity(idGrid, [], [], 200.5, 150.5, px);
    assert.equal(legacyPicked.provinceId, 12);
    assert.equal(legacyPicked.medallionKind, null);
  });

  it("satisfies shell wiring contracts and hygiene guardrails (App.tsx <= 595 LOC)", () => {
    const appSrc = readSrc("App.tsx");
    const appLines = appSrc.split("\n").length;
    assert.ok(appLines <= 595, `App.tsx has ${appLines} LOC (limit 595)`);
    assert.ok(appSrc.includes("resolveMapClickAction("));
    assert.ok(appSrc.includes("resolveShellMapHover(") || appSrc.includes("resolveMapHoverTooltipKey("));
    assert.ok(readSrc("ui/shell/app_hud_wiring.ts").includes("resolveMapHoverTooltipKey("));
    assert.ok(appSrc.includes('activePanelEntry?.kind !== "provinces"'));
    assert.ok(appSrc.includes("mapHostRef.current?.setSelectedProvince(0)"));
    assert.ok(appSrc.includes('useTooltipChainBridge("map"'));
    assert.ok(appSrc.includes('notifyTooltipChainActivated("map")'));
    assert.ok(appSrc.includes('hoverLabel={mapTooltipOpen ? "" : hoverLabel}'));

    const provRouteSrc = readSrc("ui/windows/provinces/route.tsx");
    assert.ok(provRouteSrc.includes("function ProvincesPanel({ subject, section, locked }: WindowRouteProps)"));
    assert.ok(provRouteSrc.includes('if (section === "works") setWingOpen(true);'));

    const navSrc = readSrc("ui/shell/shell_nav_effects.ts");
    const aliasIdx = navSrc.indexOf("resolvePlacesRoute(kind.trim(), plainSubject)");
    assert.ok(aliasIdx > 0, "map place clicks (`places_panel`) must resolve to the `places` window");
    assert.ok(navSrc.indexOf("canRouteNavWindow(cleanKind, fs, gDrawer", aliasIdx) > aliasIdx, "and pass the shared blocking-surface gate");
    assert.equal(navSrc.includes("openOverlay("), false);

    const interactSrc = readSrc("render/map/map_scene_interact.ts");
    assert.ok(interactSrc.includes("abodeTile: state.snapshot?.abode_tile ?? null"));

    const touchedFiles = [
      "render/map/province_picker.ts",
      "render/map/map_scene_interact.ts",
      "ui/shell/map_click_router.ts",
      "App.tsx",
      "ui/windows/provinces/route.tsx",
      "ui/shell/shell_nav_effects.ts",
    ];
    for (const rel of touchedFiles) {
      const bytes = fs.readFileSync(path.join(SRC, rel));
      assert.equal(bytes.includes(13), false, `${rel} must contain 0 CR bytes`);
      const text = bytes.toString("utf8");
      assert.ok(text.split("\n").length <= 600, `${rel} must stay <= 600 LOC`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must contain 0 'as any'`);
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(text), false, `${rel} must contain 0 raw hex`);
      assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(text), false, `${rel} must contain 0 raw rgb/hsl`);
    }
  });
});
