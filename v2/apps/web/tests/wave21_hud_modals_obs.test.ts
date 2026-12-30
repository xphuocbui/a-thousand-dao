/**
 * Wave 21 Stage S3 (`w21-07-hud-modals-obs`) Regression & Contract Test Suite.
 * Covers all 15 canonical items (`W21-07-01`..`W21-07-15`):
 * - Responsive right rail (`>= 980px` desktop threshold), `RightRailStack` collapse/scroll cue,
 *   `WindowIconRail` non-duplicate `Ctrl+F` / `F` hotkey, outside-click dismiss, lifecycle divider.
 * - `computeBottomLaneBounds(1280)` & `computeHintBottomPx` (`>= 128px`) zero `TurnControls` overlap.
 * - `TitleNewGameModal` Origin difficulty/stones/stipend cards, live `seedDraft` `Copy Seed`,
 *   deduplicated toggles/close chrome, initial focus, and English glosses.
 * - Observer Mode callback wiring (`Rankings`, `Watchlist`, `Follow`, `Finder`), `<CapsuleSwitch>`
 *   Auto-Pause, `GodModeDrawer` `bottom: 132` clearance + `onPickSecondary`, `ObserverJournalOverlay`
 *   `<RosewoodModalFrame>`, `ObserverWorldPulseDock` story dedupe + `Map` + entity routing,
 *   and explicit `objectPosition` on all 5 overlay banner plates.
 * - `SettingsModal` `headerRight` filter, footer seed + `Copy Seed`, `--range-pct` slider fill,
 *   Retreat `stateLabel`, `Reset Seen Hints` row, and zero `(0 muted)` stub.
 * - `GameMenu` localized Observer toggle, `mode="save"|"load"` save list, deleted `GameMenuAudioStrip.tsx`.
 * - Zero raw `"✓"`/`"○"`/`"▲"` dingbats and zero native `title=` attributes across HUD & rail controls.
 * - Strict LF (`0` CR), `<= 600` LOC, `0` raw `#hex`/`rgb`/`hsl`, `0` `as any`, `0` `three`.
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
import type { CharacterView, WorldSummaryView } from "@ttd/bridge-types";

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
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

const {
  computeBottomLaneBounds,
  computeHintBottomPx,
} = await import("../src/ui/hud/hud_layout_math.js");
const {
  DESKTOP_RAIL_MIN_HEIGHT,
  MORE_RAIL_ITEMS,
  WindowIconRail,
  resolveRailHotkey,
  shouldUseDesktopLabeledRail,
} = await import("../src/ui/shell/WindowIconRail.js");
const { FirstStepsCard } = await import("../src/ui/outliner/FirstStepsCard.js");
const { TopHudBar } = await import("../src/ui/hud/TopHudBar.js");
const { ObserverWatchlistPopover } = await import("../src/ui/hud/ObserverWatchlistPopover.js");
const { ObserverWorldPulseDock } = await import("../src/ui/hud/ObserverWorldPulseDock.js");
const { routePulseFeedRow } = await import("../src/ui/overlays/hud_overlays_observer.js");
const { buildPulseFeedRows } = await import("../src/ui/overlays/hud_overlays_helpers.js");
const { TitleOriginCards } = await import("../src/ui/overlays/TitleLandingPage.js");
const { GameMenuSaveList } = await import("../src/ui/overlays/GameMenuSaveList.js");

const noop = () => undefined;

const W21_07_TOUCHED_FILES = [
  "audio/MusicPlayerWidget.tsx",
  "ui/hud/AlertRow.tsx",
  "ui/hud/ObserverClockBar.tsx",
  "ui/hud/ObserverSpotlightStrip.tsx",
  "ui/hud/ObserverWatchlistPopover.tsx",
  "ui/hud/ObserverWorldPulseDock.tsx",
  "ui/hud/OnboardingHintBanner.tsx",
  "ui/hud/PlayerPortraitDock.tsx",
  "ui/hud/RightRailStack.tsx",
  "ui/hud/TopHudBar.tsx",
  "ui/hud/hud_layout_math.ts",
  "ui/outliner/FirstStepsCard.tsx",
  "ui/outliner/OutlinerPanel.tsx",
  "ui/overlays/GameMenuMainPage.tsx",
  "ui/overlays/GameMenuOverlay.tsx",
  "ui/overlays/GameMenuSaveList.tsx",
  "ui/overlays/GodModeDrawer.tsx",
  "ui/overlays/HudOverlaysMount.tsx",
  "ui/overlays/ObserverJournalOverlay.tsx",
  "ui/overlays/PerkPickerOverlay.tsx",
  "ui/overlays/TitleLandingPage.tsx",
  "ui/overlays/TitleNewGameModal.tsx",
  "ui/overlays/god_mode_sculpt_tab.tsx",
  "ui/overlays/hud_overlays_helpers.ts",
  "ui/overlays/hud_overlays_observer.tsx",
  "ui/settings/SettingsControls.tsx",
  "ui/settings/SettingsGameplaySection.tsx",
  "ui/settings/SettingsModal.tsx",
  "ui/settings/SettingsRetreatSection.tsx",
  "ui/shell/WindowIconRail.tsx",
] as const;

describe("W21-07-01..03 — Bottom Lane Geometry, Viewport-Height Rail & Hotkeys", () => {
  it("keeps OnboardingHintBanner strictly left of TurnControls at 1280x720 and clears 124px vertically", () => {
    const lane = computeBottomLaneBounds(1280);
    assert.equal(lane.leftPx, 112);
    assert.ok(lane.xEnd <= 932, `Expected xEnd <= 932, got ${lane.xEnd}`);
    assert.ok(
      lane.laneCenterPx + lane.maxWidthPx / 2 <= lane.xEnd,
      "Centered banner right edge must stay strictly left of TurnControls",
    );
    assert.ok(
      lane.laneCenterPx - lane.maxWidthPx / 2 >= lane.leftPx,
      "Centered banner left edge must stay strictly right of PlayerPortraitDock",
    );
    assert.ok(computeHintBottomPx(84, false) >= 128, "Hint bottom must clear 124px TurnControls");
    assert.ok(computeHintBottomPx(0, true) >= 128, "Compact hint bottom must clear 124px TurnControls");
    assert.ok(computeHintBottomPx(140, false) >= 148, "Tall bottom bar adds 8px margin");
  });

  it("switches WindowIconRail to compact 2-col at 1600x900, deduplicates F hotkey & groups lifecycle routes", () => {
    assert.equal(DESKTOP_RAIL_MIN_HEIGHT, 980);
    assert.equal(shouldUseDesktopLabeledRail(1600, 900), false);
    assert.equal(shouldUseDesktopLabeledRail(1280, 720), false);
    assert.equal(shouldUseDesktopLabeledRail(1920, 1080), true);

    const rail900Html = renderToStaticMarkup(
      createElement(WindowIconRail, {
        activePanelKind: null,
        activeFullKind: null,
        viewportWidth: 1600,
        viewportHeight: 900,
        onOpen: noop,
      }),
    );
    assert.ok(rail900Html.includes('data-rail-mode="compact-grid"'));

    const finderItem = MORE_RAIL_ITEMS.find((i) => i.kind === "character_finder");
    const refiningItem = MORE_RAIL_ITEMS.find((i) => i.kind === "refining");
    assert.ok(finderItem !== undefined && refiningItem !== undefined);
    assert.equal(resolveRailHotkey(finderItem, false), "Ctrl+F");
    assert.equal(resolveRailHotkey(refiningItem, false), "F");
    assert.equal(resolveRailHotkey(finderItem, true), "F");

    const mortalHotkeys = MORE_RAIL_ITEMS.map((i) => resolveRailHotkey(i, false)).filter(
      (k): k is string => k !== undefined,
    );
    assert.equal(new Set(mortalHotkeys).size, mortalHotkeys.length, "Zero duplicate hotkeys in More drawer");

    const railSrc = readSrc("ui/shell/WindowIconRail.tsx");
    assert.ok(railSrc.includes('document.addEventListener("pointerdown", onOutsidePointerDown, { capture: true })'));
    assert.ok(railSrc.includes('data-testid="rail-more-lifecycle-divider"'));

    const stackSrc = readSrc("ui/hud/RightRailStack.tsx");
    assert.ok(!stackSrc.includes('data-testid="btn-right-rail-stack-toggle"'), "v1 parity: no extra wrapper toggle header");
    assert.ok(stackSrc.includes('data-testid="right-rail-scroll-cue"'));
  });
});

describe("W21-07-04, 08, 10, 11 — Title/New Game, Dingbat Removal & English Glosses", () => {
  it("renders Origin difficulty badges and starting Spirit Stones/stipend/herb details", () => {
    const html = renderToStaticMarkup(
      createElement(TitleOriginCards, {
        origins: [
          { origin_id: "tan_tu", name: "Rogue Cultivator", summary: "Free and poor.", unlocked: true, root_hint: null },
          { origin_id: "tong_mon", name: "Sect Disciple", summary: "Outer sect disciple.", unlocked: true, root_hint: null },
          { origin_id: "gia_toc", name: "Clan Scion", summary: "Minor clan heir.", unlocked: true, root_hint: null },
        ],
        activeOrigin: "tong_mon",
        busy: false,
        lang: "en",
        onSelectOrigin: noop,
      }),
    );
    assert.ok(html.includes("Hardest · Rogue underdog"));
    assert.ok(html.includes("Guided · Sect stipend &amp; missions"));
    assert.ok(html.includes("Prosperous · Clan wealth &amp; herbs"));
    assert.ok(html.includes("/yr stipend"));
    assert.ok(html.includes("res_linh_thach.png"));
    assert.ok(html.includes("sym_check_ok.png"));
    assert.equal(html.includes("✓"), false);
  });

  it("syncs live Copy Seed, removes duplicate toggles/Continue, focuses name input & removes raw dingbats", () => {
    const titleSrc = readSrc("ui/overlays/TitleNewGameModal.tsx");
    assert.ok(titleSrc.includes("const activeSeed = seedDraft.trim().length > 0 ? seedDraft.trim() : displaySeed;"));
    assert.ok(titleSrc.includes("writeText(activeSeed)"));
    assert.ok(titleSrc.includes("nameRef.current?.focus({ preventScroll: true })"));
    assert.equal(titleSrc.includes("<CapsuleSwitch"), false, "Duplicate CapsuleSwitch controls must be removed");
    assert.equal(titleSrc.includes("btn-title-continue"), false, "Duplicate in-game Continue header button must be removed");
    assert.equal(titleSrc.includes("(NA & HT)"), false, "Undefined acronym (NA & HT) must be expanded");
    assert.ok(titleSrc.includes("Nascent Soul & Deity Transformation"));

    for (const rel of [
      "ui/outliner/FirstStepsCard.tsx",
      "ui/hud/TopHudBar.tsx",
      "ui/overlays/TitleNewGameModal.tsx",
      "ui/overlays/TitleLandingPage.tsx",
      "ui/overlays/PerkPickerOverlay.tsx",
    ]) {
      const code = readSrc(rel).replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(/[✓○▲]/.test(code), false, `${rel} must not contain raw ✓/○/▲ dingbats`);
    }

    const firstStepsHtml = renderToStaticMarkup(
      createElement(FirstStepsCard, {
        visible: true,
        doneIds: ["market"],
        locale: "en",
        onActivateStep: noop,
        onDismiss: noop,
      }),
    );
    assert.ok(firstStepsHtml.includes("sym_check_ok.png"));
    assert.equal(firstStepsHtml.includes("✓"), false);
    assert.equal(firstStepsHtml.includes("○"), false);

    const topHtml = renderToStaticMarkup(
      createElement(TopHudBar, {
        transport: "wasm-worker",
        summary: {
          year: 1200,
          season: 0,
          living_count: 100,
          dead_count: 0,
          total_people: 100,
          item_count: 10,
          sect_count: 4,
          province_count: 10,
          place_count: 10,
          tie_count: 10,
          event_count: 1,
          player_id: "p1",
          player_balance: 50,
          money_ledger_gap: 0,
          sim_hash: "0x1",
          frontend: {} as WorldSummaryView["frontend"],
          data_loaded: true,
          active_json_count: 1,
          player_at_war: false,
          in_calamity: false,
          observer_mode: false,
          playthrough_status: "active",
          retreat_wake_on_event: true,
          retreat_wake_on_season_cap: true,
          retreat_max_seasons: 20,
        } as WorldSummaryView,
        player: {
          person_id: "p1",
          name: "Test",
          nickname: null,
          is_player: true,
          alive: true,
          age: 20,
          lifespan_max: 120,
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
          location_name: "Village",
          balance_lt: 50,
          combat_rating: 10,
          stats: [
            { key: "tu_vi_req", label: "Req", total: 100, unit: "", breakdown: { label_key: "req", total: 100, steps: [] } },
            { key: "tu_vi_rate_season", label: "Rate", total: 12, unit: "", breakdown: { label_key: "rate", total: 12, steps: [] } },
          ],
          cong_phap: [],
          gear: [],
          traits: [],
          ties: [],
          formation: { preset_slot: "0", diagram_id: null, diagram_name: "", slotted_arts: 0 },
          co_residing: false,
          known_manuals: [],
          plain_arts: [],
          qualified_variant_elems: [],
        } as CharacterView,
        realmSpecs: [],
        activeLens: "sect_realms",
        locale: "en",
        statusMessage: "Ready",
        busy: false,
        canImport: false,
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
    assert.ok(topHtml.includes("sym_positive_up.png"));
    assert.equal(topHtml.includes("▲"), false);
  });
});

describe("W21-07-05, 06, 07, 13, 14 — Observer Callbacks, CapsuleSwitch, GodMode, Journal & Pulse", () => {
  it("wires all 4 dropped Observer callbacks and fixes GodMode docking, header & Secondary picker", () => {
    const mountSrc = readSrc("ui/overlays/HudOverlaysMount.tsx");
    assert.ok(mountSrc.includes('onOpenRankings={() => onOpenWindow("rankings", "", "")}'));
    assert.ok(mountSrc.includes("onFollowEntity={handleFollowSpotlight}"));
    assert.ok(mountSrc.includes('onOpenFinder={() => { setWatchlistOpen(false); onOpenWindow("character_finder", "", ""); }}'));
    assert.ok(mountSrc.includes("onOpenWatchlist={() => setWatchlistOpen(true)}"));

    const obsChromeSrc = readSrc("ui/overlays/hud_overlays_observer.tsx");
    assert.ok(obsChromeSrc.includes("onOpenWatchlist"));

    const godSrc = readSrc("ui/overlays/GodModeDrawer.tsx");
    assert.ok(godSrc.includes("bottom: isObserverMode ? 16 : 132"));
    assert.ok(godSrc.includes('whiteSpace: "nowrap"'));
    assert.equal(godSrc.includes('"Branch"'), false, "Permanently disabled Branch button must be removed");
    assert.ok(godSrc.includes("btn-god-pick-secondary") && godSrc.includes("onPickSecondary"));
  });

  it("replaces native checkboxes in ObserverWatchlistPopover with CapsuleSwitch & unifies ObserverJournal", () => {
    const watchSrc = readSrc("ui/hud/ObserverWatchlistPopover.tsx");
    assert.equal(/type\s*=\s*["']checkbox["']/.test(watchSrc), false, "Zero native checkboxes allowed");
    assert.ok(watchSrc.includes("<CapsuleSwitch"));
    const watchHtml = renderToStaticMarkup(
      createElement(ObserverWatchlistPopover, {
        open: true,
        npcs: [],
        sects: [],
        arcs: [],
        memorials: [],
        autoPausePreset: "story",
        spoilerSafeDuels: true,
        locale: "en",
        onChangePreset: noop,
        onToggleSpoilerSafe: noop,
        onClose: noop,
      }),
    );
    assert.ok(watchHtml.includes("observer-watchlist-popover"));
    assert.equal(watchHtml.includes('type="checkbox"'), false);

    const journalSrc = readSrc("ui/overlays/ObserverJournalOverlay.tsx");
    assert.ok(journalSrc.includes("<RosewoodModalFrame"));
    assert.ok(journalSrc.includes('variant="parchment"'));
    assert.ok(journalSrc.includes("useModalFocusTrap"));
    assert.ok(journalSrc.includes("btn-observer-pick-watch"));
    assert.equal(/<select\b/.test(journalSrc), false, "ObserverJournal must not render raw <select>");

    for (const rel of [
      "ui/overlays/TitleNewGameModal.tsx",
      "ui/overlays/GameMenuOverlay.tsx",
      "ui/hud/ObserverWorldPulseDock.tsx",
      "ui/overlays/god_mode_guard.tsx",
      "ui/overlays/ObserverJournalOverlay.tsx",
    ]) {
      assert.ok(readSrc(rel).includes('objectPosition: "50% 35%"'), `${rel} must set explicit objectPosition`);
    }
  });

  it("deduplicates ObserverWorldPulseDock stories, adds Map locate & routes Open to entity targets", () => {
    const rows = buildPulseFeedRows(
      {
        observer_mode: true,
        sandbox_enabled: false,
        year: 1200,
        season: 0,
        living_count: 100,
        active_war_count: 1,
        active_drama_count: 1,
        active_market_count: 1,
        storyteller_preset: "standard",
        watched: [],
        arcs: [],
        memorials: [],
        pinned_replays: [],
        milestones: [],
        total_events_count: 3,
        recent_headlines: [
          "Duel erupted involving p42 at l9",
          "War declared by s3",
          "Trade surge at market l5",
        ],
      } as Parameters<typeof buildPulseFeedRows>[0],
      "Y1200 · Spring",
    );
    assert.equal(rows[0]?.targetKind, "character");
    assert.equal(rows[0]?.targetId, "p42");
    assert.equal(rows[0]?.placeId, "l9");
    assert.equal(rows[1]?.targetKind, "sect");
    assert.equal(rows[1]?.targetId, "s3");

    const html = renderToStaticMarkup(
      createElement(ObserverWorldPulseDock, {
        dateLabel: "Y1200 · Spring",
        livingCount: 100,
        warCount: 1,
        dramaCount: 1,
        marketCount: 1,
        feed: rows,
        locale: "en",
        onLocatePlace: noop,
        onOpenFeedRow: noop,
        onOpenLegends: noop,
      }),
    );
    assert.equal(html.split("Duel erupted involving p42 at l9").length - 1, 1, "Featured story must not duplicate in lower feed");
    assert.ok(html.includes('data-testid="btn-pulse-map-pulse-0"'));

    const calls: string[] = [];
    routePulseFeedRow(
      rows[0]!,
      (k, s) => calls.push(`win:${k}:${s}`),
      (id, s) => calls.push(`ov:${id}:${s}`),
    );
    routePulseFeedRow(
      rows[1]!,
      (k, s) => calls.push(`win:${k}:${s}`),
      (id, s) => calls.push(`ov:${id}:${s}`),
    );
    assert.deepEqual(calls, ["win:character:p42", "win:sect:s3"]);
  });
});

describe("W21-07-09, 12, 15 & Hygiene — Settings, GameMenu, Tooltips & Global Guardrails", () => {
  it("polishes SettingsModal headerRight, footer seed, --range-pct sliders, Retreat labels & removes (0 muted) stub", () => {
    const settingsSrc = readSrc("ui/settings/SettingsModal.tsx");
    assert.ok(settingsSrc.includes("headerRight={headerFilter}"));
    assert.ok(settingsSrc.includes("btn-settings-copy-seed") && settingsSrc.includes("settings-footer-seed"));
    assert.ok(settingsSrc.includes("filterInputRef.current?.focus({ preventScroll: true })"));
    assert.equal(settingsSrc.includes("(0 muted)"), false, "Fake (0 muted) stub must be removed");

    assert.ok(readSrc("ui/settings/SettingsControls.tsx").includes('"--range-pct"'));
    assert.ok(readSrc("ui/settings/SettingsRetreatSection.tsx").includes('"--range-pct"'));
    assert.ok(readSrc("ui/settings/SettingsRetreatSection.tsx").includes("stateLabel={onOff(wakeOnEvent)}"));
    assert.ok(readSrc("ui/settings/SettingsRetreatSection.tsx").includes("stateLabel={onOff(wakeOnSeasonCap)}"));
    assert.equal(readSrc("ui/settings/SettingsGameplaySection.tsx").includes("prefix={"), false);
  });

  it("localizes GameMenu Observer toggle, differentiates Save vs Load mode & deletes GameMenuAudioStrip.tsx", () => {
    const mainSrc = readSrc("ui/overlays/GameMenuMainPage.tsx");
    assert.ok(mainSrc.includes('uiText(lang, "Observer: ON",'));
    assert.ok(mainSrc.includes('uiText(lang, "Observer: OFF",'));
    assert.equal(fs.existsSync(path.join(SRC, "ui/overlays/GameMenuAudioStrip.tsx")), false);

    const sampleSlot = {
      slot_id: "slot_1",
      label: "Run 1",
      year: 1200,
      season: 0,
      seed: "7",
      byte_len: 4096,
      schema_version: 1,
      is_autosave: false,
    };
    const saveHtml = renderToStaticMarkup(
      createElement(GameMenuSaveList, {
        mode: "save",
        slotList: [sampleSlot],
        localIdSet: new Set(["slot_1"]),
        memoryKeys: new Set<string>(),
        busy: false,
        canSave: true,
        lang: "en",
        confirmSlotAction: null,
        onSetConfirm: noop,
        onSave: noop,
        onLoad: noop,
        onExport: noop,
        onDelete: noop,
      }),
    );
    const loadHtml = renderToStaticMarkup(
      createElement(GameMenuSaveList, {
        mode: "load",
        slotList: [sampleSlot],
        localIdSet: new Set(["slot_1"]),
        memoryKeys: new Set<string>(),
        busy: false,
        canSave: true,
        lang: "en",
        confirmSlotAction: null,
        onSetConfirm: noop,
        onSave: noop,
        onLoad: noop,
        onExport: noop,
        onDelete: noop,
      }),
    );
    assert.ok(saveHtml.includes('data-save-list-mode="save"') && saveHtml.includes("btn-save-overwrite-slot_1"));
    assert.ok(loadHtml.includes('data-save-list-mode="load"') && !loadHtml.includes("btn-save-overwrite-slot_1"));
  });

  it("replaces native HTML title= attributes with useTooltipTrigger across HUD & rail controls", () => {
    const hudTooltipFiles = [
      "ui/hud/TopHudBar.tsx",
      "ui/shell/WindowIconRail.tsx",
      "ui/hud/ObserverClockBar.tsx",
      "ui/hud/AlertRow.tsx",
      "ui/hud/PlayerPortraitDock.tsx",
      "audio/MusicPlayerWidget.tsx",
      "ui/outliner/OutlinerPanel.tsx",
      "ui/outliner/FirstStepsCard.tsx",
      "ui/hud/ObserverSpotlightStrip.tsx",
    ];
    for (const rel of hudTooltipFiles) {
      const src = readSrc(rel);
      assert.ok(
        src.includes("useTooltipTrigger") || src.includes("createTooltipTriggerProps"),
        `${rel} must wire useTooltipTrigger / createTooltipTriggerProps`,
      );
      const stripped = src.replace(/<PlaceholderArt[\s\S]*?\/>/g, "");
      assert.equal(/\s+title\s*=\s*["'{]/.test(stripped), false, `${rel} must not contain native HTML title= attributes`);
    }
  });

  it("enforces <= 600 LOC, strict LF (0 CR), zero raw #hex/rgb/hsl, zero as any & zero three across all touched files", () => {
    for (const rel of W21_07_TOUCHED_FILES) {
      const full = path.join(SRC, rel);
      assert.ok(fs.existsSync(full), `Missing file: ${rel}`);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} must use strict LF (0 CR bytes)`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC (${loc})`);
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
