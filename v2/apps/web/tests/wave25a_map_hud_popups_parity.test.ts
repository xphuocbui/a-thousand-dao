/**
 * Wave 25a Regression & Contract Test Suite: Lane 1 v1-vs-v2 Map HUD, Popups,
 * Focus Comparison, Companion Material Picker, Places, Events, Perks, Settings & Menus parity.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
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
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const filePath = fileURLToPath(url);
      let raw = fs.readFileSync(filePath, "utf8");
      if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
        raw = raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");
const noop = () => undefined;

const { computeDoubleClickZoomFactor, resolveShiftDigitLens, SHIFT_DIGIT_LENS_ORDER, MAP_DOUBLE_CLICK_REGION_PX, MAP_DOUBLE_CLICK_ZOOM_FACTOR } = await import("../src/render/map/map_input.js");
const { buildLocalActionBubbles } = await import("../src/render/map/map_markers.js");
const { resolveMapClickAction, resolveMapHoverTooltipKey, buildSyntheticMapHoverTooltip } = await import("../src/ui/shell/map_click_router.js");
const { buildFocusComparisonOptions, RETREAT_WAKE_PREF_SPECS } = await import("../src/ui/overlays/focus_comparison_helpers.js");
const { evaluateCompanionContribution } = await import("../src/ui/overlays/companion_material_helpers.js");
const { CUSTOM_TALENT_SPECS, CUSTOM_ELEMENT_SPECS, CUSTOM_VARIANT_SPECS, customVariantQualifies, CustomBirthBuilder, createDefaultCustomBirth } = await import("../src/ui/overlays/CustomBirthBuilder.js");
const { MUTABLE_ALERT_KINDS, SettingsAlertMuteGrid } = await import("../src/ui/settings/SettingsAlertMuteGrid.js");
const { buildGameplayAdvisorAlerts } = await import("../src/ui/overlays/hud_advisor_alerts.js");
const { AlertRow, ALERT_ICON_MAP, computeAlertSlotCap } = await import("../src/ui/hud/AlertRow.js");
const { MapLensPopover } = await import("../src/ui/hud/MapLensPopover.js");
const { MapBottomBar } = await import("../src/ui/hud/MapBottomBar.js");
const { getPinnedLensesForMode } = await import("../src/ui/hud/map_lens_specs.js");
const { resolveOutlinerWindowTarget, formatOutlinerTravelPill } = await import("../src/ui/outliner/OutlinerPanel.js");
const { RightRailStack } = await import("../src/ui/hud/RightRailStack.js");
const { PlaceLandPlate } = await import("../src/ui/components/PlaceLandPlate.js");
const { SeasonPauseBanner, filterSpoilerDeferredRows } = await import("../src/ui/hud/SeasonPauseBanner.js");
const { TurnControls } = await import("../src/ui/turn/TurnControls.js");
const { inferToastDomainIcon } = await import("../src/ui/hud/ToastStack.js");
const { formatMusicPoolDisplayName } = await import("../src/audio/MusicPlayerWidget.js");
const { resolveOnboardingContextIcon } = await import("../src/ui/hud/OnboardingHintBanner.js");
const { GameMenuMainPage } = await import("../src/ui/overlays/GameMenuMainPage.js");
const { computeTopHudDeltas, formatHudDeltaBadge, buildFullSpiritStoneTooltip } = await import("../src/ui/hud/top_hud_helpers.js");
const { EventMercySection } = await import("../src/ui/overlays/EventMercySection.js");
const { isSeasonSummaryPayload } = await import("../src/ui/overlays/event_modal_helpers.js");

const SAMPLE_PLAYER = {
  person_id: "p1", name: "Lý Vân", nickname: null, is_player: true, alive: true,
  age: 112, lifespan_max: 120, realm_index: 2, realm_name: "Golden Core", stage: 3, level: 9,
  tu_vi: 1200, dan_doc: 62, tam_ma: 55, sect_id: "s1", sect_name: "Thiên Xu Tông", sect_rank: "Elder",
  location_id: "l10", location_name: "Ngọc Lộ", balance_lt: 10, combat_rating: 840,
  stats: [{ key: "tu_vi_req", label: "Req", total: 1000, breakdown: { base: 1000, modifiers: [], total: 1000 } }],
  cong_phap: [], gear: [], traits: [], ties: [],
  formation: { diagram_id: null, diagram_name: null, slots: [], warnings: [] },
  co_residing: false, known_manuals: [], plain_arts: [], qualified_variant_elems: ["moc", "hoa"],
  preflight: { warnings: ["Missing defense slot"], items: [], scoped_matches: [] },
};

describe("Wave 25a-1: Focus Comparison, CompanionMaterialPicker, Cluster Popover, Action Bubbles & Double-Click", () => {
  it("builds Focus Comparison cards with 5-tier risk, Travel talisman flags, disabled reasons & 6 wake prefs", () => {
    assert.equal(RETREAT_WAKE_PREF_SPECS.length, 6);
    const noDest = buildFocusComparisonOptions({
      lang: "en", player: SAMPLE_PLAYER as never, targetPlaceId: null, targetPlaceName: null,
      travelSeasons: 2, retreatSeasons: 6, sucDia: false, anThan: false, hasAbode: false,
    });
    const travelDisabled = noDest.find((o) => o.id === "travel");
    assert.equal(travelDisabled?.enabled, false);
    assert.ok((travelDisabled?.disabledReason ?? "").length > 0);
    const ripeDisabled = noDest.find((o) => o.id === "retreat_until_ripe");
    assert.equal(ripeDisabled?.enabled, false);

    const withDest = buildFocusComparisonOptions({
      lang: "en", player: SAMPLE_PLAYER as never, targetPlaceId: "l42", targetPlaceName: "Jade Market",
      travelSeasons: 3, retreatSeasons: 6, sucDia: true, anThan: true, hasAbode: true,
    });
    const travelOn = withDest.find((o) => o.id === "travel");
    assert.equal(travelOn?.enabled, true);
    assert.equal(travelOn?.riskTier, "low");
    assert.ok(travelOn?.stoneText.includes("27"));
  });

  it("evaluates multi-item CompanionMaterialPicker credit bar, min rarity & catalyst requirements (Rust parity)", () => {
    const items = [
      { id: "i1", template_id: "spirit_ore", name: "Spirit Ore", kind: "material", rarity: 1, value_lt: 20, qty: 5, stat_labels: [], controlled: true, equipped: false, reserved: false, consigned: false, lost: false, planted: false, equipped_slot: null },
      { id: "i2", template_id: "yeu_dan_tiger", name: "Yao Beast Core", kind: "material", rarity: 3, value_lt: 80, qty: 2, stat_labels: [], controlled: true, equipped: false, reserved: false, consigned: false, lost: false, planted: false, equipped_slot: null },
      { id: "i3", template_id: "linh_thach_khoang", name: "Spirit Stone Ore", kind: "material", rarity: 3, value_lt: 200, qty: 2, stat_labels: [], controlled: true, equipped: false, reserved: false, consigned: false, lost: false, planted: false, equipped_slot: null },
    ];
    const notReady = evaluateCompanionContribution({
      items: items as never, selection: { i1: 1 }, requiredCredits: 150, minRarity: 2, requiresCatalyst: true,
    });
    assert.equal(notReady.ready, false);
    assert.equal(notReady.meetsMinRarity, false);
    assert.equal(notReady.meetsCatalyst, false);

    // Mixing a low-rarity item with a valid catalyst must STILL fail meetsMinRarity (Rust checks every item!)
    const mixedFail = evaluateCompanionContribution({
      items: items as never, selection: { i1: 1, i2: 2 }, requiredCredits: 150, minRarity: 2, requiresCatalyst: true,
    });
    assert.equal(mixedFail.meetsMinRarity, false);
    assert.equal(mixedFail.ready, false);

    // Forbidden linh_thach_khoang must be rejected even with high rarity/value
    const forbiddenFail = evaluateCompanionContribution({
      items: items as never, selection: { i3: 1 }, requiredCredits: 150, minRarity: 2, requiresCatalyst: true,
    });
    assert.equal(forbiddenFail.allSelectedEligible, false);
    assert.equal(forbiddenFail.meetsCatalyst, false);
    assert.equal(forbiddenFail.ready, false);

    const ready = evaluateCompanionContribution({
      items: items as never, selection: { i2: 2 }, requiredCredits: 150, minRarity: 2, requiresCatalyst: true,
    });
    assert.equal(ready.ready, true);
    assert.equal(ready.meetsCredits, true);
    assert.equal(ready.meetsMinRarity, true);
    assert.equal(ready.meetsCatalyst, true);
    assert.equal(ready.totalCredits, 160);
    assert.equal(ready.payload.length, 1);
  });

  it("maps Shift+1..0 strictly to canonical v1 lens order matching map_lens_specs.ts", () => {
    const expected = [
      "sect_realms", "calamity", "great_projects", "geography", "population",
      "tax_base", "trade_routes", "diplomatic", "qi_density", "danger_beasts",
    ];
    assert.deepEqual(SHIFT_DIGIT_LENS_ORDER, expected);
    for (let i = 0; i < 10; i += 1) {
      const code = i === 9 ? "Digit0" : `Digit${i + 1}`;
      const resolved = resolveShiftDigitLens({ shiftKey: true, ctrlKey: false, metaKey: false, altKey: false, code, key: "" });
      assert.equal(resolved, expected[i]);
    }
  });

  it("handles multi-traveler cluster routing, on-map local action bubbles, double-click zoom, GP & far-zoom hover", () => {
    assert.equal(computeDoubleClickZoomFactor(4), MAP_DOUBLE_CLICK_REGION_PX / 4);
    assert.equal(computeDoubleClickZoomFactor(14), MAP_DOUBLE_CLICK_ZOOM_FACTOR);

    const bubblesFar = buildLocalActionBubbles({ pxPerTile: 3, placeId: "l10", hasMarket: true, residentCount: 4, hasSect: true, hasAbodeHere: true, observerMode: false });
    assert.equal(bubblesFar.length, 0);
    const bubblesNear = buildLocalActionBubbles({ pxPerTile: 10, placeId: "l10", hasMarket: true, residentCount: 4, hasSect: true, hasAbodeHere: true, observerMode: false });
    assert.deepEqual(bubblesNear.map((b) => b.kind), ["market", "people", "sect", "work", "explore", "abode"]);

    const clusterAct = resolveMapClickAction(
      { provinceId: 7, name: "Thanh", screenX: 200, screenY: 180, tileX: 10, tileY: 10, place: null, traveler: { tile: [10, 10], place_id: 42, count: 3, sample_person_id: "p9", sample_name: "A", has_watched: false, route_tiles: [] } },
      { observerMode: false },
    );
    assert.equal(clusterAct?.kind, "traveler_cluster");

    const gpKey = resolveMapHoverTooltipKey({
      provinceId: 7, name: "Thanh", screenX: 10, screenY: 10, traveler: null,
      place: { id: 99, name: "Grand Furnace", kind: "ruin", region_id: 1, province_id: 7, tile: [10, 10], owner_sect_id: null, is_seat: false, has_market: false, is_famous: true, has_teleport_array: false, project_key: "dan_lo", project_stage: 2, project_completed: false },
    });
    assert.equal(gpKey, "gp:99");

    const farRegionTip = buildSyntheticMapHoverTooltip(
      { provinceId: 7, name: "Thanh Chau", screenX: 10, screenY: 10, place: null, traveler: null },
      {
        lens: "sect_realms", pxPerTile: 3.0,
        snapshot: { year: 200, season: 0, lens: "sect_realms", provinces: [{ id: 7, region_id: 2, owner_sect_id: "s1", region_holder_id: "s1", color_slot: 1, metric_norm: 0.5, name: "Thanh Chau" }], places: [], travelers: [], player_tile: null, abode_tile: null, outliner_items: [], sect_labels: { s1: "Thiên Xu Tông" }, region_labels: { r2: "Bắc Nguyên" } },
      },
      "en",
    );
    assert.equal(farRegionTip?.title, "Bắc Nguyên");
    assert.ok(farRegionTip?.subtitle?.includes("Thiên Xu Tông"));
  });
});

describe("Wave 25a-2: Custom Birth Builder, 18 Advisor Alerts, Pennant AlertRow, Lenses, Outliner & HUD Parity", () => {
  it("renders CustomBirthBuilder with 6 talents, 5 elements, and 8 variant roots + qualification rules", () => {
    assert.equal(CUSTOM_TALENT_SPECS.length, 6);
    assert.equal(CUSTOM_ELEMENT_SPECS.length, 5);
    assert.equal(CUSTOM_VARIANT_SPECS.length, 8);
    assert.equal(customVariantQualifies("loi", { hoa: 50, kim: 50 }), true);
    assert.equal(customVariantQualifies("loi", { moc: 50 }), false);
    assert.equal(customVariantQualifies("hu_khong", { moc: 50, hoa: 50, thuy: 50 }), false);
    assert.equal(customVariantQualifies("hon_don", { moc: 50, hoa: 50, tho: 50, kim: 50, thuy: 50 }), true);

    const html = renderToStaticMarkup(createElement(CustomBirthBuilder, { value: createDefaultCustomBirth(), busy: false, cbMode: false, lang: "en", onChange: noop }));
    assert.ok(html.includes('data-testid="custom-birth-builder"'));
    assert.ok(html.includes('data-testid="btn-talent-ngo_tinh-p5"'));
    assert.ok(html.includes('data-testid="btn-elem-moc-p10"'));
    assert.ok(html.includes('data-testid="btn-variant-hon_don"'));
  });

  it("generates all 18 advisor alerts, honors mutes, and renders hanging pennant AlertRow with divider & aria-live", () => {
    assert.equal(MUTABLE_ALERT_KINDS.length, 18);
    for (const k of ["harvest", "herbs", "alchemy", "injury", "dan_doc", "heart_demon", "formation", "money", "technique", "bottleneck", "claim_box"]) {
      assert.ok(ALERT_ICON_MAP[k] !== undefined, `ALERT_ICON_MAP missing '${k}'`);
    }
    const alerts = buildGameplayAdvisorAlerts("en", SAMPLE_PLAYER as never, {
      ripeHerbCount: 2, alchemyReady: true, unspentDaoPoints: 3, claimBoxCount: 1, activeAuctionCount: 1,
      sectDutyAvailable: true, urgentQuestCount: 1, injured: true, beastReadyCount: 1, formationIssue: true,
      abodeUpkeepShortfall: true, unequippedGearSlot: true, greatProjectPending: true, tribulationReady: true,
    }, new Set());
    assert.ok(alerts.length >= 15);
    const mutedAll = buildGameplayAdvisorAlerts("en", SAMPLE_PLAYER as never, { ripeHerbCount: 2 }, new Set(MUTABLE_ALERT_KINDS.map((k) => k.id)));
    assert.equal(mutedAll.length, 0);
    assert.equal(computeAlertSlotCap(false, 260), 3);

    const alertHtml = renderToStaticMarkup(createElement(AlertRow, {
      alerts: [
        { id: "blk", severity: "blocking", iconKey: "event", title: "Event", snoozable: false },
        { id: "adv", severity: "opportunity", iconKey: "harvest", title: "Ripe Herbs" },
      ],
      locale: "en", onActivate: noop,
    }));
    assert.ok(alertHtml.includes('data-pennant="true"'));
    assert.ok(alertHtml.includes('data-testid="alert-blocking-divider"'));
    assert.ok(alertHtml.includes('aria-live="assertive"'));
    assert.ok(alertHtml.includes('aria-live="polite"'));

    const muteHtml = renderToStaticMarkup(createElement(SettingsAlertMuteGrid, { busy: false, tx: (en) => en }));
    assert.ok(muteHtml.includes('data-testid="toggle-alert-mute-heart_demon"'));
  });

  it("renders grouped MapLensPopover, mode-aware MapBottomBar, clean RightRailStack/Outliner, PlaceLandPlate, PauseBanner, Toasts, Music, Onboarding & GameMenu Quit", () => {
    assert.equal(getPinnedLensesForMode(true).length, 4);
    assert.equal(getPinnedLensesForMode(false).length, 4);
    assert.notDeepEqual(getPinnedLensesForMode(true), getPinnedLensesForMode(false));

    const lensHtml = renderToStaticMarkup(createElement(MapLensPopover, {
      open: true, activeLens: "sect_realms", travelerScope: "all", disabled: false, locale: "en",
      onSelectLens: noop, onSelectTravelerScope: noop, onClose: noop,
    }));
    assert.ok(lensHtml.includes('data-testid="lens-group-grand_sim"'));
    assert.ok(lensHtml.includes('data-testid="lens-group-regional"'));
    assert.ok(lensHtml.includes('data-testid="lens-hotkey-sect_realms"'));
    assert.ok(lensHtml.includes('data-testid="lens-popover-legend"'));
    assert.equal(/\btitle="/.test(lensHtml), false);

    const barHtml = renderToStaticMarkup(createElement(MapBottomBar, {
      activeLens: "geography", travelerScope: "all", showBorders: true, showNames: false,
      lensMenuOpen: false, observerMode: false, isNearZoom: true, disabled: false, locale: "en",
      onSelectLens: noop, onToggleLensMenu: noop, onCycleTravelers: noop, onToggleBorders: noop,
      onToggleNames: noop, onRegionView: noop, onZoomIn: noop, onZoomOut: noop, onResetView: noop,
    }));
    assert.ok(barHtml.includes('data-zoom-mode="continent"'));
    assert.ok(barHtml.includes('data-pinned-mode="mortal"'));

    const railHtml = renderToStaticMarkup(createElement(RightRailStack, {
      open: true, worldLoaded: true, observerMode: false, locale: "en", newPlayerHints: true,
      firstStepsDismissed: false, firstStepsDone: [], items: [{ pin_id: "p2", kind: "person", title: "Trần Hạo", subtitle: "Hostile · Fallen", tile: [10, 10] }],
      pinnedIds: ["p2"], abodeTile: [10, 10], playerTile: [10, 10], homePlaceName: "Bích Hà",
      sectId: "s1", sectSeatName: "Thiên Xu Sơn", sectSeatTile: [50, 50],
      selectedProvinceId: 0, selectedProvinceName: "", busy: false,
      onActivateFirstStep: noop, onDismissFirstSteps: noop, onAddPin: noop, onRemovePin: noop,
      onJumpTile: noop, onOpenWindow: noop, onHoverPin: noop, onLeavePin: noop, onCloseOutliner: noop,
    }));
    assert.equal(railHtml.includes("btn-right-rail-stack-toggle"), false);
    assert.equal(railHtml.includes("btn-add-pin"), false);
    assert.ok(railHtml.includes('data-testid="outliner-sect-seat-row"'));
    assert.ok(railHtml.includes('data-testid="outliner-person-avatar-p2"'));
    assert.deepEqual(resolveOutlinerWindowTarget({ kind: "quest", pin_id: "q1" }), { kind: "quests", subject: "q1" });
    assert.equal(formatOutlinerTravelPill([0, 0], null, (e) => e).label, "no route");

    const plateHtml = renderToStaticMarkup(createElement(PlaceLandPlate, {
      place: { place_id: "l10", name: "Ngọc Lộ", place_kind: "town", province_id: "v1", region_id: "r1", owner_sect_id: "s1", owner_sect_name: "Thiên Xu", qi_density: 1.4, danger: 3, has_market: true, is_famous: true, tile: [10, 20], resident_count: 12, residents_sample: [], great_project_id: null, residents: [], clues: [] },
      lang: "en",
    }));
    assert.ok(plateHtml.includes('data-testid="land-plate-density-gauge"'));
    assert.ok(plateHtml.includes('data-testid="land-plate-resonance-gauge"'));
    assert.ok(plateHtml.includes('data-testid="land-plate-element-spectrum"'));
    assert.ok(plateHtml.includes('data-testid="danger-diamond-0"'));

    const pauseFiltered = filterSpoilerDeferredRows([
      { id: "d1", triggerKey: "watched_npc_duel", headline: "Duel", isDuel: true, entityId: "p2" },
      { id: "death1", triggerKey: "watched_npc_death", headline: "Died", linkedDuelId: "d1", entityId: "p2" },
    ], true, new Set());
    assert.equal(pauseFiltered.visible.length, 1);
    assert.equal(pauseFiltered.deferredCount, 1);

    const pauseHtml = renderToStaticMarkup(createElement(SeasonPauseBanner, {
      payload: {
        seasonLabel: "Y201 · Spring", runUntilReason: "Stopped on next arc climax", spoilerSafeDefault: true,
        events: [{ id: "e1", triggerKey: "watched_npc_duel", headline: "Duel", isDuel: true, actorPortraitUrl: "/assets/icons/ui/win_character.png", tile: [12, 14] }],
      },
      locale: "en", onResume: noop, onStep: noop, onLocateTile: noop, onDismiss: noop,
    }));
    assert.ok(pauseHtml.includes('data-testid="pause-medallion-e1"'));
    assert.ok(pauseHtml.includes('data-testid="pause-portrait-e1"'));
    assert.ok(pauseHtml.includes('data-testid="btn-pause-map-e1"'));
    assert.ok(pauseHtml.includes('data-testid="season-pause-run-until-reason"'));

    const turnHtml = renderToStaticMarkup(createElement(TurnControls, {
      focus: "cultivate", busy: false, hoverLabel: "", locale: "en",
      activeJob: { kind: "sealing", title: "Sealing Lightning Talisman", done: 1, total: 3, inspectWindow: "talismans" },
      oneLifeEnded: true, onChangeFocus: noop, onOpenFocusComparison: noop, onNextSeason: noop,
      onCancelActiveJob: noop, onInspectActiveJob: noop, onKeepWatchingWorld: noop,
    }));
    assert.ok(turnHtml.includes('data-testid="turn-active-job-strip"'));
    assert.ok(turnHtml.includes('data-testid="btn-keep-watching-world"'));

    assert.equal(inferToastDomainIcon({ kind: "notice", title: "Earned 50 Spirit Stones" }), "/assets/icons/hud/res_linh_thach.png");
    assert.equal(inferToastDomainIcon({ kind: "notice", title: "Quest delivered" }), "/assets/icons/ui/win_quests.png");
    assert.equal(formatMusicPoolDisplayName("map_peace_solo", "en"), "Peaceful Wilds");
    assert.equal(resolveOnboardingContextIcon({ id: "abode_intro", text: "Open your cave abode" }), "/assets/icons/ui/win_abode.png");
    assert.equal(isSeasonSummaryPayload({ kind: "season_summary", seasonLabel: "Y200", summaryLines: [] }), true);

    const deltas = computeTopHudDeltas({ stones: 100, lifespanLeft: 50, combatRating: 400, sectContribution: 20 }, { stones: 135, lifespanLeft: 49, combatRating: 420, sectContribution: 35 });
    assert.equal(formatHudDeltaBadge(deltas.stones), "▲ +35");
    assert.equal(formatHudDeltaBadge(deltas.lifespanLeft, "y"), "▼ −1y");
    assert.ok(buildFullSpiritStoneTooltip(1250, "en", 35).includes("Mid"));

    const mercyHtml = renderToStaticMarkup(createElement(EventMercySection, {
      payload: { kind: "mercy", fight_id: "f1", opponent_id: "p2", opponent_name: "Lý Hắc", options: ["spare", "execute"] },
      opponentPortraitUrl: "/assets/icons/ui/win_character.png", opponentSectName: "Hắc Phong Tông", opponentCloseTiesCount: 3,
      postFightEffects: ["CheckLine: Defeated Lý Hắc"], lang: "en", busy: false, onChoose: noop,
    }));
    assert.ok(mercyHtml.includes("Hắc Phong Tông"));
    assert.ok(mercyHtml.includes("3 close ties"));
    assert.ok(mercyHtml.includes('data-testid="mercy-effect-lines"'));

    const quitHtml = renderToStaticMarkup(createElement(GameMenuMainPage, {
      lang: "en", busy: false, hasWorld: true, hasEmbodiedPlayer: true, canMutateWorld: true,
      obsActive: false, confirmRetire: false, confirmDetach: false, confirmQuit: true, hasDesktopQuit: true,
      detachTestId: "btn-game-menu-detach-observer", onResume: noop, onOpenSave: noop, onOpenLoad: noop,
      onToggleObserver: noop, onDetachObserver: noop, onCancelDetach: noop, onOpenSettings: noop,
      onOpenWiki: noop, onOpenHelp: noop, onRetire: noop, onCancelRetire: noop, onNewGame: noop,
      onQuitDesktop: noop, onCancelQuit: noop,
    }));
    assert.ok(quitHtml.includes('data-testid="btn-game-menu-save-and-quit"'));
    assert.ok(quitHtml.includes('data-testid="btn-game-menu-quit-nosave"'));
  });

  it("verifies Wave 27W-1 Rescan 1 contract fixes across Title, Focus, Alerts, Bubbles, Events, Perks, Music, Saves & Places", () => {
    const titleSrc = readSrc("ui/overlays/TitleNewGameModal.tsx");
    assert.ok(titleSrc.includes("custom_talents:") && titleSrc.includes("custom_purities:") && titleSrc.includes("custom_variants:"));
    assert.equal(titleSrc.includes("thien_phu:"), false);

    const appSrc = readSrc("App.tsx");
    assert.ok(appSrc.includes("route_posture:") && appSrc.includes("travel_talismans:") && appSrc.includes("stagedFocus.seasons"));

    // The Season Focus modal saves its wake stops through `buildWakePrefsCommand`.
    assert.ok(readSrc("ui/overlays/FocusComparisonModal.tsx").includes("buildWakePrefsCommand(wakePrefs, summaryQuery.data)"));
    for (const rel of ["ui/turn/cultivate_until_wake.ts", "ui/settings/SettingsModal.tsx"]) {
      const s = readSrc(rel);
      for (const k of ["wake_quest_deadline", "wake_watched_auction", "wake_upkeep_shortfall", "wake_heart_demon", "wake_open_secret_realm", "wake_ripe_herb"]) {
        assert.ok(s.includes(k), `${rel} missing ${k}`);
      }
    }

    assert.ok(readSrc("ui/overlays/HudOverlaysMount.tsx").includes("deriveLiveAdvisorSignals"));
    assert.ok(readSrc("ui/overlays/hud_advisor_alerts.ts").includes('pushIfUnmuted("great_project"'));

    const wiringSrc = readSrc("ui/shell/app_hud_wiring.ts");
    assert.ok(wiringSrc.includes("tile[0] + 0.5, tile[1] + 0.5"));
    assert.equal(wiringSrc.includes("snapshot?.travelers.find"), false);

    assert.ok(readSrc("ui/hud/use_shell_hotkeys.ts").includes("filterBlockingOverlayIds("));

    const evSrc = readSrc("ui/overlays/EventDialogueModal.tsx");
    assert.ok(evSrc.includes("activePayload.chain_id") && evSrc.includes("activePayload.speaker_id") && evSrc.includes("activePayload.target_close_ties") && evSrc.includes("activePayload.effect_lines"));
    assert.equal(evSrc.includes("CheckLine:"), false);
    assert.equal(evSrc.includes("hasFightOrCheckChoice"), false);

    const perkSrc = readSrc("ui/overlays/PerkPickerOverlay.tsx");
    assert.ok(perkSrc.includes("livePerk?.resumed"));
    assert.equal(perkSrc.includes("player.age > 16"), false);
    assert.equal(perkSrc.includes("offers[0]?.perk_id"), false);

    for (const pool of ["menu", "event_special", "tribulation", "calamity", "war", "sect_theme", "map_peace", "map_peace_solo", "map_peace_medieval"]) {
      assert.ok(readSrc("audio/MusicPlayerWidget.tsx").includes(`${pool}:`), `MusicPlayerWidget missing pool ${pool}`);
    }

    const saveSrc = readSrc("ui/overlays/GameMenuSaveList.tsx");
    assert.ok(saveSrc.includes("slot.playthrough_mode") && saveSrc.includes("slot.sandbox_mode") && saveSrc.includes("slot.realm_index") && saveSrc.includes("realm_ket_dan.png"));

    const plateHtml = renderToStaticMarkup(createElement(PlaceLandPlate, {
      place: { place_id: "l10", name: "Ngọc Lộ", place_kind: "town", biome: "bamboo_forest", element_shares: { moc: 60, hoa: 10, tho: 10, kim: 10, thuy: 10 }, has_teleport_array: true, teleport_fee_lt: 75, province_id: "v1", region_id: "r1", owner_sect_id: "s1", owner_sect_name: "Thiên Xu", qi_density: 1.4, danger: 3, has_market: true, is_famous: true, tile: [10, 20], resident_count: 12, residents_sample: [], great_project_id: null, residents: [], clues: [] },
      lang: "en",
    }));
    assert.ok(plateHtml.includes('data-testid="land-plate-biome"') && plateHtml.includes("Wood 60%"));
    assert.equal(readSrc("ui/overlays/PlacesLedgerList.tsx").includes("teleportFeeLt = 50"), false);
  });
});

describe("Wave 25a Hygiene: <= 550 LOC (App.tsx <= 595), LF only, 0 as any, 0 raw hex/rgb/hsl", () => {
  it("enforces strict size and hygiene caps across all modified and new Lane 1 files", () => {
    const files = [
      "App.tsx",
      "render/map/map_input.ts",
      "render/map/map_markers.ts",
      "ui/shell/map_click_router.ts",
      "ui/shell/app_hud_wiring.ts",
      "ui/hud/map_lens_specs.ts",
      "ui/hud/MapLensPopover.tsx",
      "ui/hud/MapBottomBar.tsx",
      "ui/hud/MapHoverTooltipCard.tsx",
      "ui/hud/MapActionBubbles.tsx",
      "ui/hud/TravelerClusterPopover.tsx",
      "ui/hud/top_hud_helpers.ts",
      "ui/hud/TopHudBar.tsx",
      "ui/hud/AlertRow.tsx",
      "ui/hud/RightRailStack.tsx",
      "ui/hud/SeasonPauseBanner.tsx",
      "ui/hud/ToastStack.tsx",
      "ui/hud/OnboardingHintBanner.tsx",
      "ui/outliner/OutlinerPanel.tsx",
      "ui/turn/TurnControls.tsx",
      "ui/components/PlaceLandPlate.tsx",
      "ui/overlays/focus_comparison_helpers.ts",
      "ui/overlays/FocusComparisonModal.tsx",
      "ui/overlays/companion_material_helpers.ts",
      "ui/overlays/CompanionMaterialPicker.tsx",
      "ui/overlays/CustomBirthBuilder.tsx",
      "ui/overlays/TitleNewGameModal.tsx",
      "ui/overlays/EventDialogueModal.tsx",
      "ui/overlays/EventModalSections.tsx",
      "ui/overlays/EventMercySection.tsx",
      "ui/overlays/event_modal_helpers.ts",
      "ui/overlays/PerkPickerOverlay.tsx",
      "ui/overlays/PlacesPanelOverlay.tsx",
      "ui/overlays/PlacesLedgerList.tsx",
      "ui/overlays/places_discovery_section.tsx",
      "ui/overlays/MapContextMenu.tsx",
      "ui/overlays/HudOverlaysMount.tsx",
      "ui/overlays/hud_overlays_helpers.ts",
      "ui/overlays/hud_advisor_alerts.ts",
      "ui/overlays/GameMenuMainPage.tsx",
      "ui/overlays/GameMenuOverlay.tsx",
      "ui/settings/SettingsAlertMuteGrid.tsx",
      "ui/settings/SettingsModal.tsx",
      "ui/settings/SettingsRetreatSection.tsx",
      "audio/MusicPlayerWidget.tsx",
    ];
    for (const rel of files) {
      const text = readSrc(rel);
      const lines = text.split("\n").length;
      const cap = rel === "App.tsx" ? 595 : 550;
      assert.ok(lines <= cap, `${rel} is ${lines} LOC (cap ${cap})`);
      assert.equal(text.includes("\r"), false, `${rel} contains CR byte`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} contains 'as any'`);
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(text), false, `${rel} contains raw hex literal`);
      assert.equal(/\b(?:rgba?|hsla?)\s*\(/.test(text), false, `${rel} contains raw rgb/hsl literal`);
    }
  });
});
