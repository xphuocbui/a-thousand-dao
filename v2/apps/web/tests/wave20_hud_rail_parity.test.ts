/**
 * Wave 20 Stage S1 (`vc-04-hud-rail`) Regression & Visual-Clone Parity Test Suite.
 * Covers `V02` (TopHudBar + IC-W20-06 Observer Portal, Portrait Card, 2-Row Legend/Toolbar,
 * End Turn Deck, MusicPlayerWidget, OnboardingHintBanner, MapHoverTooltipCard),
 * `V03` (1-Column 220px Labeled Right Rail, FirstStepsCard, Docked Outliner, RightRailStack),
 * `hud_layout_math`, and hard LOC / LF / zero-hex / zero-three / zero-any guardrails.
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
import type { CharacterView, OutlinerEntry, WorldSummaryView } from "@ttd/bridge-types";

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
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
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
const SRC = path.resolve(HERE, "../src");

const { TopHudBar } = await import("../src/ui/hud/TopHudBar.js");
const { PlayerPortraitDock } = await import("../src/ui/hud/PlayerPortraitDock.js");
const { MapBottomBar } = await import("../src/ui/hud/MapBottomBar.js");
const { OnboardingHintBanner } = await import("../src/ui/hud/OnboardingHintBanner.js");
const { MapHoverTooltipCard, parseHoverLabel } = await import("../src/ui/hud/MapHoverTooltipCard.js");
const {
  computeAlertTopAnchorPx,
  computeHintBottomPx,
  computeOpenLaneBounds,
  computeRightRailClearancePx,
} = await import("../src/ui/hud/hud_layout_math.js");
const { TurnControls } = await import("../src/ui/turn/TurnControls.js");
const {
  FIRST_STEPS_IDS,
  FirstStepsCard,
  shouldShowFirstStepsCard,
} = await import("../src/ui/outliner/FirstStepsCard.js");
const { OutlinerPanel } = await import("../src/ui/outliner/OutlinerPanel.js");
const { RightRailStack } = await import("../src/ui/hud/RightRailStack.js");
const {
  MORE_RAIL_ITEMS,
  OBSERVER_Z2_SHOWN_ORDER,
  PRIMARY_RAIL_ITEMS,
  resolveVisiblePrimaryRailItems,
} = await import("../src/ui/shell/WindowIconRail.js");

const noop = () => undefined;

function makeSummary(overrides: Partial<WorldSummaryView> = {}): WorldSummaryView {
  return {
    year: 1200,
    season: 0,
    living_count: 1400,
    dead_count: 42,
    total_people: 1442,
    item_count: 500,
    sect_count: 18,
    province_count: 705,
    place_count: 300,
    tie_count: 900,
    event_count: 12,
    player_id: "p1",
    player_balance: 250,
    money_ledger_gap: 0,
    sim_hash: "0xabc",
    frontend: {
      outliner_pins: [],
      focus_baselines: {},
      once_per_bottleneck: false,
      once_per_lifespan: false,
      observer_last_run_speed: "1x",
      observer_auto_pause: {
        preset: "story",
        spoiler_safe_duels: true,
        watched_npc_duel: true,
        watched_npc_breakthrough: true,
        watched_npc_death: true,
        watched_npc_arc_climax: true,
        watched_sect_war: true,
        watched_sect_schism: true,
        world_era_change: true,
        world_calamity_start: true,
        world_legend_born: false,
        watched_place_fall: true,
        watched_artifact_forged: false,
        watched_auction_major: false,
      },
      observer_drawer_open: false,
      map_traveler_filter: { mortal: "off", observer: "watched" },
      observer_map_lens: "sect_realms",
      outliner_pins_structured: [],
      focus_baselines_structured: {},
      first_steps_dismissed: false,
      first_steps_done: [],
    },
    data_loaded: true,
    active_json_count: 88,
    player_at_war: false,
    in_calamity: false,
    observer_mode: false,
    playthrough_status: "active",
    retreat_wake_on_event: true,
    retreat_wake_on_season_cap: true,
    retreat_max_seasons: 20,
    ...overrides,
  } as WorldSummaryView;
}

function makePlayer(overrides: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p1",
    name: "Vô Danh",
    nickname: null,
    is_player: true,
    alive: true,
    age: 20,
    lifespan_max: 124,
    realm_index: 0,
    realm_name: "Qi Refining",
    stage: 0,
    level: 1,
    tu_vi: 40,
    dan_doc: 0,
    tam_ma: 0,
    sect_id: null,
    sect_name: null,
    sect_rank: null,
    location_id: "l1",
    location_name: "Tùng Hạ Thị",
    balance_lt: 250,
    combat_rating: 12,
    stats: [
      { key: "tu_vi_req", label: "Req", total: 100, base: 100, breakdown: null },
      { key: "tu_vi_rate_season", label: "Rate", total: 17.7, base: 17.7, breakdown: null },
    ],
    cong_phap: [],
    gear: [],
    traits: [],
    ties: [],
    formation: { active: false, name: null, slot_count: 0, filled_slots: 0 },
    co_residing: false,
    known_manuals: [],
    plain_arts: [],
    qualified_variant_elems: [],
    ...overrides,
  } as CharacterView;
}

describe("Wave 20 VC-04 — TopHudBar, IC-W20-06 Portal, Portrait Card, BottomBar & TurnControls", () => {
  it("renders socketed mortal vitals, stacked gold cultivation bar, cartouche, [Wiki]+[Menu] & IC-W20-06 observer portal", () => {
    const mortalHtml = renderToStaticMarkup(
      createElement(TopHudBar, {
        transport: "wasm-worker",
        summary: makeSummary(),
        player: makePlayer(),
        realmSpecs: [],
        activeLens: "sect_realms",
        locale: "en",
        statusMessage: "Ready",
        busy: false,
        canImport: true,
        devMode: false,
        outlinerOpen: true,
        ledgerOpen: false,
        onToggleOutliner: noop,
        onToggleLedger: noop,
        onCycleLens: noop,
        onImportY200: noop,
        onOpenSettings: noop,
        onOpenGameMenu: noop,
      }),
    );
    assert.ok(mortalHtml.includes("ttd-topbar-socket"));
    assert.ok(mortalHtml.includes("ttd-topbar-divider"));
    assert.ok(mortalHtml.includes("ttd-topbar-cult-fill"));
    assert.ok(mortalHtml.includes("ttd-topbar-cartouche"));
    assert.ok(mortalHtml.includes('data-testid="btn-open-wiki"'));
    assert.ok(mortalHtml.includes('data-testid="btn-open-game-menu"'));
    assert.ok(mortalHtml.includes('data-testid="btn-open-settings"'));
    assert.ok(mortalHtml.includes('data-testid="btn-toggle-outliner-bar"'));
    assert.equal(mortalHtml.includes('id="ttd-topbar-observer-slot"'), false);

    // Observer Mode (IC-W20-06): hides mortal vitals & duplicate date cartouche, renders #ttd-topbar-observer-slot
    const obsHtml = renderToStaticMarkup(
      createElement(TopHudBar, {
        transport: "wasm-worker",
        summary: makeSummary({ observer_mode: true }),
        player: null,
        realmSpecs: [],
        activeLens: "sect_realms",
        locale: "en",
        statusMessage: "Observer",
        busy: false,
        canImport: true,
        devMode: false,
        outlinerOpen: false,
        ledgerOpen: false,
        observerMode: true,
        onToggleOutliner: noop,
        onToggleLedger: noop,
        onCycleLens: noop,
        onImportY200: noop,
        onOpenSettings: noop,
        onOpenGameMenu: noop,
      }),
    );
    assert.ok(obsHtml.includes('id="ttd-topbar-observer-slot"'));
    assert.equal(obsHtml.includes('data-testid="hud-stones"'), false);
    assert.equal(obsHtml.includes("ttd-topbar-cartouche"), false);
    assert.equal(obsHtml.includes('data-testid="btn-toggle-outliner-bar"'), false);
  });

  it("renders 84x122 Portrait Card, 2-row desktop MapBottomBar with Dev ramp & icons, and 320x108 TurnControls with season blossom", () => {
    const portraitHtml = renderToStaticMarkup(
      createElement(PlayerPortraitDock, {
        player: makePlayer(),
        locale: "en",
        onOpenCharacter: noop,
      }),
    );
    assert.ok(portraitHtml.includes("ttd-portrait-dock"));
    assert.ok(portraitHtml.includes("ttd-portrait-crest"));
    assert.ok(portraitHtml.includes("ttd-portrait-plaque"));
    assert.equal(portraitHtml.includes("width:90px"), false, "oversized 90px inline override must be removed");

    const desktopBarHtml = renderToStaticMarkup(
      createElement(MapBottomBar, {
        activeLens: "tax_base",
        travelerScope: "off",
        showBorders: true,
        showNames: false,
        lensMenuOpen: false,
        disabled: false,
        locale: "en",
        viewportWidth: 1920,
        onSelectLens: noop,
        onToggleLensMenu: noop,
        onCycleTravelers: noop,
        onToggleBorders: noop,
        onToggleNames: noop,
        onRegionView: noop,
        onZoomIn: noop,
        onZoomOut: noop,
        onResetView: noop,
      }),
    );
    assert.ok(desktopBarHtml.includes('data-layout-rows="2"'));
    assert.ok(desktopBarHtml.includes('data-testid="map-toolbar-combined-row"'));
    assert.ok(desktopBarHtml.includes('data-testid="map-legend-header"'));
    assert.ok(desktopBarHtml.includes('data-testid="legend-dev-ramp"'));
    assert.ok(desktopBarHtml.includes("badge_observer_eye.png"));
    assert.ok(desktopBarHtml.includes("bubble_market.png"));
    assert.ok(desktopBarHtml.includes("sym_travel.png"));
    assert.ok(desktopBarHtml.includes("sym_scroll.png"));

    const turnHtml = renderToStaticMarkup(
      createElement(TurnControls, {
        running: false,
        speed: "1x",
        focus: "cultivate",
        season: 2,
        reminderCount: 4,
        busy: false,
        hoverLabel: "Hạc Đinh Thị (Linh Thủy Châu)",
        locale: "en",
        onChangeFocus: noop,
        onNextSeason: noop,
        onToggleRunning: noop,
        onSelectSpeed: noop,
      }),
    );
    assert.ok(turnHtml.includes("season_autumn.png"), "End turn must render active season blossom icon");
    assert.equal(turnHtml.includes("res_cultivation.png"), false, "End turn must not use res_cultivation orb");
    assert.ok(turnHtml.includes("End turn: Cultivate"));
    assert.ok(turnHtml.includes('data-testid="turn-reminder-pip"'));
    assert.ok(turnHtml.includes("ttd-turn-corner-tl") && turnHtml.includes("ttd-turn-corner-br"));
    assert.ok(turnHtml.includes('data-testid="map-hover-label"'));

    assert.deepEqual(parseHoverLabel("Hạc Đinh Thị (Linh Thủy Châu)"), {
      primary: "Hạc Đinh Thị",
      secondary: "Linh Thủy Châu",
    });
    const hoverHtml = renderToStaticMarkup(
      createElement(MapHoverTooltipCard, { hoverLabel: "Plain Province", locale: "en" }),
    );
    assert.ok(hoverHtml.includes("Plain Province"));

    const hintHtml = renderToStaticMarkup(
      createElement(OnboardingHintBanner, {
        hint: { id: "map-intro-v1", text: "Try Dao Do", wikiTarget: "dao_do" },
        locale: "en",
        onOpenWiki: noop,
        onDismiss: noop,
      }),
    );
    assert.ok(hintHtml.includes("win_dao_do.png"));
    assert.ok(hintHtml.includes("var(--ttd-hint-got-it)"));
  });
});

describe("Wave 20 VC-04 — 1-Column Right Rail, FirstStepsCard, Docked Outliner & Layout Math", () => {
  it("resolves exact 14 mortal desktop items, 9 observer items starting with Character Finder, and 15 compact items", () => {
    assert.equal(PRIMARY_RAIL_ITEMS.length, 15);
    assert.equal(MORE_RAIL_ITEMS.length, 11);
    const mortalDesktop = resolveVisiblePrimaryRailItems(false, true);
    assert.equal(mortalDesktop.length, 14);
    assert.equal(mortalDesktop.some((i) => i.kind === "outliner"), false);
    assert.equal(mortalDesktop.find((i) => i.kind === "economy")?.icon, "/assets/icons/trade_goods/class_ore1.png");
    assert.equal(mortalDesktop.find((i) => i.kind === "provinces")?.label, "Province");

    const mortalCompact = resolveVisiblePrimaryRailItems(false, false);
    assert.equal(mortalCompact.length, 15);
    assert.equal(mortalCompact.find((i) => i.kind === "outliner")?.icon, "/assets/ui/ornaments/tooltip_pin_brass.png");

    const observerItems = resolveVisiblePrimaryRailItems(true, true);
    assert.equal(observerItems.length, 9);
    assert.deepEqual(
      observerItems.map((i) => i.kind),
      [...OBSERVER_Z2_SHOWN_ORDER],
    );
    assert.equal(observerItems[0]?.kind, "character_finder");
  });

  it("gates FirstStepsCard cleanly (Turn 1-12, mortal, <4 done) and renders docked RightRailStack + Outliner strips", () => {
    assert.equal(FIRST_STEPS_IDS.length, 4);
    assert.equal(
      shouldShowFirstStepsCard({
        worldLoaded: true,
        observerMode: false,
        dismissed: false,
        newPlayerHints: true,
        doneIds: ["market"],
        elapsedSeasons: 2,
      }),
      true,
    );
    assert.equal(
      shouldShowFirstStepsCard({
        worldLoaded: true,
        observerMode: false,
        dismissed: false,
        newPlayerHints: true,
        doneIds: [...FIRST_STEPS_IDS],
        elapsedSeasons: 1,
      }),
      false,
    );
    assert.equal(
      shouldShowFirstStepsCard({
        worldLoaded: true,
        observerMode: false,
        dismissed: false,
        newPlayerHints: true,
        doneIds: [],
        elapsedSeasons: 12,
      }),
      false,
    );

    const cardHtml = renderToStaticMarkup(
      createElement(FirstStepsCard, {
        visible: true,
        doneIds: ["market"],
        locale: "en",
        onActivateStep: noop,
        onDismiss: noop,
      }),
    );
    assert.ok(cardHtml.includes('data-testid="first-steps-card"'));
    assert.ok(cardHtml.includes('data-testid="first-steps-item-market" data-step-done="true"'));
    assert.ok(cardHtml.includes("check_done") && cardHtml.includes("Visit the Market"));

    const sampleItems: OutlinerEntry[] = [
      { pin_id: "p9", kind: "person", title: "Lâm Phong", subtitle: "Qi Refining", tile: [10, 20] },
    ];
    const stackHtml = renderToStaticMarkup(
      createElement(RightRailStack, {
        open: true,
        worldLoaded: true,
        observerMode: false,
        locale: "en",
        newPlayerHints: true,
        firstStepsDismissed: false,
        firstStepsDone: ["market"],
        elapsedSeasons: 0,
        items: sampleItems,
        pinnedIds: ["p9"],
        abodeTile: [12, 14],
        playerTile: [12, 14],
        homePlaceName: "Tùng Hạ Thị",
        selectedProvinceId: 0,
        selectedProvinceName: "",
        busy: false,
        onActivateFirstStep: noop,
        onDismissFirstSteps: noop,
        onAddPin: noop,
        onRemovePin: noop,
        onJumpTile: noop,
        onHoverPin: noop,
        onLeavePin: noop,
        onCloseOutliner: noop,
      }),
    );
    assert.ok(stackHtml.includes('data-testid="right-rail-plate"'));
    assert.ok(stackHtml.includes('data-testid="first-steps-card"'));
    assert.ok(stackHtml.includes('data-testid="outliner-panel"'));
    assert.ok(stackHtml.includes('data-testid="outliner-section-people"'));
    assert.ok(stackHtml.includes('data-testid="outliner-section-places"'));
    assert.ok(stackHtml.includes('data-testid="outliner-home-here"'));
    assert.ok(stackHtml.includes('data-testid="btn-toggle-outliner"'));
    assert.ok(!stackHtml.includes('data-testid="btn-add-pin"'), "v1 parity: no raw dev Pin input box in Outliner");
    assert.ok(stackHtml.includes('data-testid="outliner-count"'));

    const emptyOutlinerHtml = renderToStaticMarkup(
      createElement(OutlinerPanel, {
        open: true,
        docked: true,
        items: [],
        pinnedIds: [],
        selectedProvinceId: 0,
        selectedProvinceName: "",
        busy: false,
        onAddPin: noop,
        onRemovePin: noop,
        onJumpTile: noop,
        onHoverPin: noop,
        onLeavePin: noop,
        onClose: noop,
      }),
    );
    assert.ok(emptyOutlinerHtml.includes("Nothing pinned yet"));
  });

  it("computes exact v1 alert anchor, open-lane bounds, hint bottom & right rail clearance", () => {
    assert.equal(computeAlertTopAnchorPx(false), 78);
    assert.equal(computeAlertTopAnchorPx(true), 108);
    assert.equal(computeRightRailClearancePx(1920), 244);
    assert.equal(computeRightRailClearancePx(1280), 131);
    assert.deepEqual(computeOpenLaneBounds(1920, 0), { leftPx: 12, rightPx: 244, laneWidthPx: 1664 });
    assert.deepEqual(computeOpenLaneBounds(1920, 1190), { leftPx: 1220, rightPx: 244, laneWidthPx: 456 });
    assert.equal(computeHintBottomPx(84, false), 128);
    assert.equal(computeHintBottomPx(0, true), 128);
  });

  it("enforces <= 600 LOC, strict LF, zero raw #hex/rgb()/hsl(), zero as any, zero three in all 16 VC-04 prod files", () => {
    const vc04ProdFiles = [
      "App.tsx",
      "audio/MusicPlayerWidget.tsx",
      "ui/hud/AlertRow.tsx",
      "ui/hud/MapBottomBar.tsx",
      "ui/hud/MapHoverTooltipCard.tsx",
      "ui/hud/OnboardingHintBanner.tsx",
      "ui/hud/PlayerPortraitDock.tsx",
      "ui/hud/RightRailStack.tsx",
      "ui/hud/TopHudBar.tsx",
      "ui/hud/hud_chrome.css",
      "ui/hud/hud_layout_math.ts",
      "ui/outliner/FirstStepsCard.tsx",
      "ui/outliner/OutlinerPanel.tsx",
      "ui/overlays/HudOverlaysMount.tsx",
      "ui/shell/WindowIconRail.tsx",
      "ui/turn/TurnControls.tsx",
    ];
    for (const rel of vc04ProdFiles) {
      const full = path.join(SRC, rel);
      const buf = fs.readFileSync(full);
      assert.equal(buf.includes(13), false, `${rel} must use strict LF (0 CR bytes)`);
      const text = buf.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC ceiling (${loc} LOC)`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      if (rel.startsWith("ui/")) {
        assert.equal(/from\s+["']three["']/.test(text), false, `${rel} must not import 'three'`);
      }
      const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must not contain raw #hex`);
      assert.equal(/\brgba?\s*\(/.test(codeOnly), false, `${rel} must not contain raw rgb()/rgba()`);
      assert.equal(/\bhsla?\s*\(/.test(codeOnly), false, `${rel} must not contain raw hsl()/hsla()`);
    }
  });
});
