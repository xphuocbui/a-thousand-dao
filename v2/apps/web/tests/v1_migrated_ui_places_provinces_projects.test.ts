/**
 * Wave 15 Stage S2c (`U19`) — v1->v2 Frontend UI Contract Test Migration:
 * Places Panel, Province Window, Great Projects Authority & Art, TextPanel & Map Context Actions.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `unit/ui/ui_places_panel_test.gd`
 * - `unit/ui/ui_province_panel_test.gd`
 * - `integration/ui/ui_great_projects_windows_test.gd`
 * - `unit/ui/ui_text_panel_test.gd`
 * - `unit/ui/ui_map_context_menu_test.gd`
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
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const REPO_ROOT = path.resolve(HERE, "../../../..");
const SRC_UI = path.join(WEB_ROOT, "src/ui");

const {
  BLINK_MARK_CAPABILITY_ID,
  BLINK_MARK_NODE_ID,
  MAP_CONTEXT_CURSOR_OFFSET_X,
  MAP_CONTEXT_CURSOR_OFFSET_Y,
  MAP_CONTEXT_RIGHT_DRAG_PX,
  SETTLEMENT_PLACE_KINDS,
  TELEPORT_ARRAY_PLACE_IDS,
  buildUpdatedOutlinerPins,
  computeMapContextActions,
  computeMapContextPosition,
  hasBlinkMarkCapability,
  inferOutlinerPinKind,
  parseMapContextPayload,
  shouldAllowOutsideRepick,
} = await import("../src/ui/overlays/map_context_actions.js");

const { buildDiscoveryCommand } = await import("../src/ui/overlays/hud_overlays_helpers.js");

const {
  PLACE_ART_COUNT,
  resolveBuildingIcon,
  resolveGreatProjectArt,
  resolvePlaceArt,
} = await import("../src/ui/components/asset_resolvers.js");

const { parseMarkup } = await import("../src/l10n/markup.js");
const { fold } = await import("../src/l10n/text_norm.js");

function assetDiskPath(url: string): string {
  return path.join(REPO_ROOT, url.replace(/^\//, ""));
}

describe("U19 — Map Context Actions: subject integrity, Mortal/Observer gating, pins & clamping", () => {
  it("parses context payloads, resolves Blink Mark capability (21 with 5365 fallback), and enforces Teleport Array IDs", () => {
    assert.deepEqual(parseMapContextPayload(null), {});
    assert.deepEqual(parseMapContextPayload("invalid"), {});
    assert.deepEqual(parseMapContextPayload({ placeId: "l30", x: 100 }), { placeId: "l30", x: 100 });

    assert.equal(BLINK_MARK_CAPABILITY_ID, 21);
    assert.equal(BLINK_MARK_NODE_ID, 5365);
    assert.equal(hasBlinkMarkCapability({ capabilities: [21], open_nodes: [] }), true);
    assert.equal(hasBlinkMarkCapability({ capabilities: [1, 2], open_nodes: [5365] }), false);
    assert.equal(hasBlinkMarkCapability({ capabilities: [], open_nodes: [5365] }), true);
    assert.equal(hasBlinkMarkCapability({ open_nodes: [100] }), false);

    assert.deepEqual(
      [...TELEPORT_ARRAY_PLACE_IDS].sort(),
      ["l30", "l32", "l35", "l39", "l40", "l41", "l42"],
    );
    for (const k of ["great_seat", "minor_seat", "sect_hall", "city", "town", "market", "village"]) {
      assert.equal(SETTLEMENT_PLACE_KINDS.has(k), true);
    }
  });

  it("builds schema-strict Outliner pins (p*->person, l*->place, s*->sect, v*->province) with cap & toggle dedup", () => {
    assert.equal(inferOutlinerPinKind("p42"), "person");
    assert.equal(inferOutlinerPinKind("l12"), "place");
    assert.equal(inferOutlinerPinKind("s3"), "sect");
    assert.equal(inferOutlinerPinKind("v9"), "province");

    const addRes = buildUpdatedOutlinerPins(
      { outliner_pins: ["l1"], outliner_pins_structured: [{ id: "l1", kind: "place" }] },
      "p7",
      12,
    );
    assert.equal(addRes.capped, false);
    assert.equal(addRes.removing, false);
    assert.deepEqual(addRes.nextPins, ["l1", "p7"]);
    assert.deepEqual(addRes.nextStructured, [
      { id: "l1", kind: "place" },
      { id: "p7", kind: "person" },
    ]);

    // Removing existing pin strips both flat and structured arrays.
    const remRes = buildUpdatedOutlinerPins(
      { outliner_pins: addRes.nextPins, outliner_pins_structured: addRes.nextStructured },
      "p7",
      12,
    );
    assert.equal(remRes.removing, true);
    assert.deepEqual(remRes.nextPins, ["l1"]);
    assert.deepEqual(remRes.nextStructured, [{ id: "l1", kind: "place" }]);

    // Reaching maxPins returns capped: true with zero mutation.
    const capRes = buildUpdatedOutlinerPins(
      { outliner_pins: ["l1", "l2"], outliner_pins_structured: [{ id: "l1", kind: "place" }, { id: "l2", kind: "place" }] },
      "l3",
      2,
    );
    assert.equal(capRes.capped, true);
    assert.deepEqual(capRes.nextPins, ["l1", "l2"]);
  });

  it("computes context actions strictly anchored to clicked subject with Observer/Mortal, self-tile, Teleport & Abode guards", () => {
    // 1. Clicking remote Teleport Array settlement as Mortal with Blink Mark from another array.
    const remoteArray = computeMapContextActions({
      subject: "l35",
      ctx: { placeId: "l35", placeKind: "city", provinceId: "v5", tile: [40, 50] },
      provinceSeatId: "l99",
      observerModeActive: false,
      playerLocationId: "l30",
      playerAbodePlaceId: "l1",
      playerHasBlinkMark: true,
    });
    assert.equal(remoteArray.clickedPlaceId, "l35");
    assert.equal(remoteArray.pinId, "l35");
    assert.equal(remoteArray.canTravel, true);
    assert.equal(remoteArray.canBlink, true);
    assert.equal(remoteArray.showTeleportRow, true);
    assert.equal(remoteArray.canTeleport, true);
    assert.equal(remoteArray.canClaimAbode, false, "occupied settlement blocks Claim Abode");
    assert.equal(remoteArray.showTileDetails, false);

    // 2. Observer Mode disables ALL mortal actions (travel, blink, teleport, abode) while preserving watch/pin.
    const obsView = computeMapContextActions({
      subject: "l35",
      ctx: { placeId: "l35", placeKind: "city", provinceId: "v5", tile: [40, 50] },
      provinceSeatId: "l99",
      observerModeActive: true,
      playerLocationId: "l30",
      playerAbodePlaceId: "l1",
      playerHasBlinkMark: true,
    });
    assert.equal(obsView.canTravel, false);
    assert.equal(obsView.canBlink, false);
    assert.equal(obsView.canTeleport, false);
    assert.equal(obsView.canActAbode, false);
    assert.equal(obsView.canWatchTarget, true);
    assert.equal(obsView.watchTargetKind, "place");

    // 3. Self-tile disables travel/blink/teleport; player abode enables Open Abode.
    const atAbode = computeMapContextActions({
      subject: "l1",
      ctx: { placeId: "l1", placeKind: "abode", provinceId: "v1", tile: [10, 10] },
      provinceSeatId: "l2",
      observerModeActive: false,
      playerLocationId: "l1",
      playerAbodePlaceId: "l1",
      playerHasBlinkMark: true,
    });
    assert.equal(atAbode.isSelfTile, true);
    assert.equal(atAbode.isPlayerAbode, true);
    assert.equal(atAbode.canTravel, false);
    assert.equal(atAbode.canBlink, false);
    assert.equal(atAbode.canOpenAbode, true);
    assert.equal(atAbode.canClaimAbode, false);

    // 4. Clicked place omitting placeKind fails closed on Claim Abode; wild land tile allows Claim Abode & Tile Details.
    const unknownPlace = computeMapContextActions({
      subject: "l77",
      ctx: { placeId: "l77", provinceId: "v4", tile: [20, 30] },
      provinceSeatId: "l77",
      observerModeActive: false,
      playerLocationId: "l1",
      playerAbodePlaceId: null,
      playerHasBlinkMark: false,
    });
    assert.equal(unknownPlace.canClaimAbode, false, "empty placeKind fails closed on Claim Abode");

    const wildLand = computeMapContextActions({
      subject: "v4",
      ctx: { provinceId: "v4", tile: [22, 33] },
      provinceSeatId: "l77",
      observerModeActive: false,
      playerLocationId: "l1",
      playerAbodePlaceId: null,
      playerHasBlinkMark: false,
    });
    assert.equal(wildLand.clickedPlaceId, "", "provinceSeatId never hijacks clickedPlaceId");
    assert.equal(wildLand.pinId, "v4");
    assert.equal(wildLand.showTileDetails, true);
    assert.equal(wildLand.canClaimAbode, true);

    // 5. Open ocean (no provinceId, no placeId) hides Tile Details & blocks Claim Abode.
    const ocean = computeMapContextActions({
      subject: "",
      ctx: { tile: [0, 0] },
      provinceSeatId: "",
      observerModeActive: false,
      playerLocationId: "l1",
      playerAbodePlaceId: null,
      playerHasBlinkMark: false,
    });
    assert.equal(ocean.showTileDetails, false);
    assert.equal(ocean.canClaimAbode, false);
  });

  it("enforces RMB drag guard (>10 px), canvas-only repick, and (12, 8) viewport-clamped menu positioning", () => {
    assert.equal(MAP_CONTEXT_CURSOR_OFFSET_X, 12);
    assert.equal(MAP_CONTEXT_CURSOR_OFFSET_Y, 8);
    assert.equal(MAP_CONTEXT_RIGHT_DRAG_PX, 10);

    const canvasHit = { tagName: "canvas" } as Element;
    const divHit = { tagName: "DIV" } as Element;
    assert.equal(
      shouldAllowOutsideRepick({ rightDragged: false, downPos: { x: 100, y: 100 }, clientX: 105, clientY: 104, hitElement: canvasHit }),
      true,
    );
    assert.equal(
      shouldAllowOutsideRepick({ rightDragged: true, downPos: { x: 100, y: 100 }, clientX: 100, clientY: 100, hitElement: canvasHit }),
      false,
    );
    assert.equal(
      shouldAllowOutsideRepick({ rightDragged: false, downPos: { x: 100, y: 100 }, clientX: 120, clientY: 100, hitElement: canvasHit }),
      false,
    );
    assert.equal(
      shouldAllowOutsideRepick({ rightDragged: false, downPos: { x: 100, y: 100 }, clientX: 100, clientY: 100, hitElement: divHit }),
      false,
    );
    assert.equal(
      shouldAllowOutsideRepick({ rightDragged: false, downPos: null, clientX: 100, clientY: 100, hitElement: null }),
      false,
    );

    // Interior position applies (12, 8) offset; bottom-right corner flips cleanly inside 1280x720 bounds.
    const normalPos = computeMapContextPosition(200, 150, 220, 260, 1280, 720);
    assert.deepEqual(normalPos, { left: 212, top: 158 });

    const cornerPos = computeMapContextPosition(1265, 705, 220, 260, 1280, 720);
    assert.ok(cornerPos.left >= 12 && cornerPos.left + 220 <= 1280 - 12);
    assert.ok(cornerPos.top >= 12 && cornerPos.top + 260 <= 720 - 12);
  });
});

describe("U19 — Place art, 21 Province buildings, 10 Great Projects & Discovery commands", () => {
  it("resolves deterministic 1..1494 place paintings across all 19 biomes and verifies disk presence", () => {
    assert.equal(PLACE_ART_COUNT, 1494);
    assert.equal(resolvePlaceArt("l11"), "/assets/art/places/11.webp");
    assert.equal(resolvePlaceArt("l1494"), "/assets/art/places/1494.webp");
    assert.equal(resolvePlaceArt("l1495"), "/assets/art/places/1.webp");
    assert.ok(fs.existsSync(assetDiskPath("/assets/art/places/1.webp")));
    assert.ok(fs.existsSync(assetDiskPath("/assets/art/places/11.webp")));
    assert.ok(fs.existsSync(assetDiskPath("/assets/art/places/1494.webp")));

    const allBiomes = [
      "temperate_forest", "bamboo_forest", "jungle", "grassland", "steppe",
      "desert", "salt_flats", "badlands", "swamp", "mangrove", "highland",
      "high_mountain", "karst", "volcano", "tundra", "glacier", "miasma", "lake", "sea",
    ];
    for (const biome of allBiomes) {
      const a = resolvePlaceArt("wild_tile", "peak", biome);
      const b = resolvePlaceArt("wild_tile", "peak", biome);
      assert.equal(a, b, `resolvePlaceArt deterministic for biome '${biome}'`);
      assert.match(a, /^\/assets\/art\/places\/\d+\.webp$/);
      assert.ok(fs.existsSync(assetDiskPath(a)), `place art exists on disk for biome '${biome}': ${a}`);
    }
  });

  it("verifies all 21 building icons (with #idx stripping) and all 10 Great Project illustrations on disk", () => {
    const all21Buildings = [
      "alchemy_hall", "artifact_forge", "caravan_post", "formation_hall", "gathering_array",
      "granary", "hunting_lodge", "landing", "market_hall", "meditation_chamber",
      "mine_works", "qi_channel", "recruitment_hall", "road", "scripture_pavilion",
      "spirit_fields", "spirit_grove", "storehouse", "talisman_hall", "vein_dressing", "warding_wall",
    ];
    for (const b of all21Buildings) {
      const exact = resolveBuildingIcon(b);
      const suffixed = resolveBuildingIcon(`${b}#3`);
      assert.equal(exact, `/assets/icons/buildings/${b}.png`);
      assert.equal(suffixed, exact, `strips #idx suffix on ${b}#3`);
      assert.ok(fs.existsSync(assetDiskPath(exact)), `building icon exists on disk: ${exact}`);
    }

    const gpMaxStages: ReadonlyArray<readonly [string, number]> = [
      ["dan_lo", 3], ["hai_de", 4], ["ho_thanh_dai_tran", 4], ["linh_dien", 3], ["linh_mach_cu", 3],
      ["tang_kinh_cac", 3], ["thien_the", 4], ["thuong_hoi_quan", 4], ["tinh_that", 2], ["tu_linh_dai_tran", 5],
    ];
    for (const [gpKind, maxStage] of gpMaxStages) {
      const baseArt = resolveGreatProjectArt(gpKind);
      assert.ok(fs.existsSync(assetDiskPath(baseArt)), `GP base art exists: ${baseArt}`);
      const clampedHigh = resolveGreatProjectArt(`gp_${gpKind}`, 99);
      assert.equal(clampedHigh, `/assets/illustrations/great_projects/${gpKind}_s${maxStage}.png`);
      assert.ok(fs.existsSync(assetDiskPath(clampedHigh)), `GP max-stage art exists: ${clampedHigh}`);
      const stage0 = resolveGreatProjectArt(gpKind, -3);
      assert.equal(stage0, `/assets/illustrations/great_projects/${gpKind}_s0.png`);
      assert.ok(fs.existsSync(assetDiskPath(stage0)), `GP stage-0 art exists: ${stage0}`);
    }
  });

  it("builds canonical Places Discovery commands and parses TextPanel rich markup safely", () => {
    assert.deepEqual(buildDiscoveryCommand("search", "l12", null), {
      kind: "world_misc_op",
      op: "search",
      target_id: "l12",
      aux_id: null,
      flag: null,
    });
    assert.deepEqual(buildDiscoveryCommand("corroborate_discovery_clue", "slot_a|r1", "p_witness"), {
      kind: "world_misc_op",
      op: "corroborate_discovery_clue",
      target_id: "slot_a|r1",
      aux_id: "p_witness",
      flag: null,
    });
    assert.deepEqual(buildDiscoveryCommand("track_set_rumor", "set_azure_sword", null), {
      kind: "world_misc_op",
      op: "track_set_rumor",
      target_id: "set_azure_sword",
      aux_id: null,
      flag: null,
    });

    // Markup parser safely tokenizes links & italics with zero HTML execution.
    const segs = parseMarkup("Visit [[l11|Vạn Hác Viện]] and [i]quiet mist[/i] <script>x</script>");
    assert.ok(segs.some((s) => s.kind === "link" && s.key === "l11" && s.shown === "Vạn Hác Viện"));
    assert.ok(
      segs.some(
        (s) =>
          s.kind === "italic" &&
          s.children.some((c) => c.kind === "text" && c.text === "quiet mist"),
      ),
    );
    assert.ok(segs.some((s) => s.kind === "text" && s.text.includes("<script>x</script>")));

    // Diacritic folding for Places Atlas filtering.
    assert.equal(fold("Bình Thủy Môn").includes(fold("binh thuy")), true);
    assert.equal(fold("Đan Huyệt Châu").includes(fold("dan huyet")), true);
  });

  it("verifies PlacesPanelOverlay, PlaceLandPlate, TextPanel, and Provinces structural contracts (zero raw #hex, zero dangerouslySetInnerHTML, zero banned emoji)", () => {
    const placesSrc = fs.readFileSync(path.join(SRC_UI, "overlays/PlacesPanelOverlay.tsx"), "utf8");
    const discoverySrc = fs.readFileSync(path.join(SRC_UI, "overlays/places_discovery_section.tsx"), "utf8");
    const plateSrc = fs.readFileSync(path.join(SRC_UI, "components/PlaceLandPlate.tsx"), "utf8");
    const textSrc = fs.readFileSync(path.join(SRC_UI, "components/TextPanel.tsx"), "utf8");
    const provRoute = fs.readFileSync(path.join(SRC_UI, "windows/provinces/route.tsx"), "utf8");
    const provWorks = fs.readFileSync(path.join(SRC_UI, "windows/provinces/ProvinceWorksTab.tsx"), "utf8");
    const provPlaces = fs.readFileSync(path.join(SRC_UI, "windows/provinces/ProvincePlacesTab.tsx"), "utf8");

    // PlacesPanelOverlay: place: prefix normalization, province pagination, jump/travel/explore/abode, discovery section.
    assert.ok(fs.readFileSync(path.join(SRC_UI, "overlays/places_view_state.ts"), "utf8").includes("function normalizePlaceSubject("));
    assert.ok(placesSrc.includes('data-testid="places-province-list-error"'));
    assert.ok(placesSrc.includes('data-testid="places-detail-error"'));
    assert.ok(placesSrc.includes("formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)"));
    assert.equal(placesSrc.includes(">{query.error}<"), false, "PlacesPanelOverlay must never render raw {query.error}");
    assert.ok(discoverySrc.includes('data-testid="btn-great-project-pledge"'));
    assert.ok(discoverySrc.includes('data-testid="btn-great-project-fund"'));
    assert.ok(discoverySrc.includes('data-testid="btn-great-project-repair"'));
    assert.ok(placesSrc.includes("<PlacesGreatProjectSection"));
    assert.ok(placesSrc.includes("<PlacesDiscoverySection"));

    // PlaceLandPlate: exact v1 continent scale thresholds (2.2 divisor, 1.65 / 1.2 / 0.8) & danger >= 3.0.
    assert.ok(plateSrc.includes("(density / 2.2) * 100"));
    assert.ok(plateSrc.includes("density >= 1.65"));
    assert.ok(plateSrc.includes("density >= 1.2"));
    assert.ok(plateSrc.includes("density >= 0.8"));
    assert.ok(plateSrc.includes("place.danger >= 3.0"));

    // TextPanel: strictly uses RichMarkupText, zero dangerouslySetInnerHTML in code, scrollable container.
    const textCodeOnly = textSrc.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
    assert.ok(textSrc.includes("<RichMarkupText"));
    assert.equal(textCodeOnly.includes("dangerouslySetInnerHTML"), false);
    assert.ok(textSrc.includes('overflowY: "auto"'));

    // Provinces: 5 tabs, 2-step season confirm, #idx normalization, intact Repair disable, exact GP authority, alreadyHere Travel disable.
    assert.ok(provRoute.includes('data-testid="province-season-confirm"'));
    assert.ok(provRoute.includes("resolveProvinceTargetId("));
    const provWorksLogic = fs.readFileSync(path.join(SRC_UI, "windows/provinces/province_works_logic.ts"), "utf8");
    const provGp = fs.readFileSync(path.join(SRC_UI, "windows/provinces/ProvinceGreatProjectsSection.tsx"), "utf8");
    assert.ok(provWorks.includes("normalizeProvinceBuildingWorkId") && provWorksLogic.includes("export function normalizeProvinceBuildingWorkId("));
    assert.ok(provWorks.includes("evaluateGreatProjectAuth") && provWorksLogic.includes("export function evaluateGreatProjectAuth("));
    assert.ok(provGp.includes("gp.needs_repair") && provGp.includes('standing_state'));
    assert.ok(provGp.includes("disabled={busy || !canContribute || !needsRepair || cantAffordRepair}"));
    assert.ok(provPlaces.includes("disabled={busy || alreadyHere}"));
    assert.ok(provPlaces.includes("disabled={busy || !playerInProvince}"));

    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    const bannedEmojiRe = /[\u{1F300}-\u{1FAFF}\u2694\u26A0]/u;
    for (const [label, src] of [
      ["overlays/map_context_actions.ts", fs.readFileSync(path.join(SRC_UI, "overlays/map_context_actions.ts"), "utf8")],
      ["overlays/PlacesPanelOverlay.tsx", placesSrc],
      ["overlays/places_discovery_section.tsx", discoverySrc],
      ["components/PlaceLandPlate.tsx", plateSrc],
      ["components/TextPanel.tsx", textSrc],
      ["windows/provinces/route.tsx", provRoute],
      ["windows/provinces/ProvinceWorksTab.tsx", provWorks],
      ["windows/provinces/ProvincePlacesTab.tsx", provPlaces],
    ] as const) {
      assert.equal(rawHexRe.test(src), false, `${label} must contain zero raw #hex literals`);
      assert.equal(bannedEmojiRe.test(src), false, `${label} must contain zero banned OS emojis`);
    }
  });
});
