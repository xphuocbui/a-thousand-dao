/**
 * Wave 15 Stage S2c (`U07`) — v1->v2 Migrated UI Contract Suite:
 * Observer Shortcuts, NPC Agency Traveler Filters, Pause Banner & Cycle 15 Observer Polish.
 *
 * Source v1 suites:
 * - `unit/ui/observer_shortcuts_and_layout_test.gd`
 * - `unit/ui/npc_agency_ui_contract_test.gd`
 * - `unit/ui/test_cycle15_ui_polish.gd`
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
import type { FrontendBlock, WorldSummaryView } from "@ttd/bridge-types";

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
    if (url.startsWith("file:") && (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))) {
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const SRC = path.resolve(HERE, "../src");
const assetPath = (url: string): string => path.join(REPO_ROOT, url.replace(/^\/+/, ""));
const readSrc = (...segs: string[]): string => fs.readFileSync(path.join(SRC, ...segs), "utf8");

const {
  selectActiveTravelerScope,
  usesObserverTravelerSlot,
  withUpdatedTravelerScope,
} = await import("../src/ui/hud/world_session_types.js");
const {
  CANONICAL_HOTKEY_BY_KIND,
  FULL_SCREEN_TITLES,
  SHELL_WINDOW_HOTKEYS,
  SPEED_INTERVAL_MS,
  TRAVELER_ORDER,
  getCanonicalWindowHotkey,
  resolveFullScreenTitle,
} = await import("../src/ui/shell/shell_host_helpers.js");
const {
  MORE_RAIL_ITEMS,
  OBSERVER_Z2_HIDDEN_KINDS,
  PRIMARY_RAIL_ITEMS,
  resolveWindowIconUrl,
} = await import("../src/ui/shell/WindowIconRail.js");
const { routeEsc } = await import("../src/ui/shell/esc_router.js");
const { SeasonPauseBanner } = await import("../src/ui/hud/SeasonPauseBanner.js");
const {
  ObserverClockBar,
  ObserverSpotlightStrip,
  ObserverWatchlistPopover,
  ObserverWorldPulseDock,
} = await import("../src/ui/hud/ObserverHudSuite.js");
const { routeWatchEntityToShell } = await import("../src/ui/overlays/hud_overlays_observer.js");
const { resolveProvinceTargetId } = await import("../src/ui/windows/provinces/route.js");
const { formatCombatRating } = await import("../src/ui/windows/character/character_helpers.js");
const { LEGENDS_TABS } = await import("../src/ui/windows/world_legends/world_legends_helpers.js");
const { PSEUDO_LOCALE } = await import("../src/l10n/index.js");

function makeFrontend(overrides: Partial<FrontendBlock> = {}): FrontendBlock {
  return {
    outliner_pins: [],
    focus_baselines: {},
    once_per_bottleneck: false,
    once_per_lifespan: false,
    observer_last_run_speed: "1x",
    observer_auto_pause: {
      watched_npc_death: true,
      watched_npc_duel: false,
      world_realm_ascension_hoa_than_plus: true,
      watched_sect_war_or_treaty: true,
      watched_sect_succession_or_rebellion: false,
      world_catastrophe_or_cycle: true,
      watched_betrayal: false,
      watched_npc_arc_climax: true,
      watched_milestone: false,
      watched_npc_realm_breakthrough: false,
      watched_npc_major_bond: false,
      watched_arc_stage_advance: false,
      world_artifact_forged_or_claimed: false,
      world_era_change: true,
      run_until_target_reached: true,
      era_shift: true,
      great_power_shift: false,
      preset: "story",
      spoiler_safe_duels: true,
    },
    observer_drawer_open: false,
    map_traveler_filter: { mortal: "off", observer: "watched" },
    observer_map_lens: "sect_realms",
    outliner_pins_structured: [],
    focus_baselines_structured: {},
    first_steps_dismissed: false,
    first_steps_done: [],
    ...overrides,
  };
}

function makeSummary(overrides: Partial<WorldSummaryView> = {}): WorldSummaryView {
  return {
    world_seed: 1,
    year: 200,
    season: 0,
    player_id: "p1",
    player_name: "Lâm Phàm",
    observer_mode: false,
    sandbox_enabled: false,
    living_count: 150,
    active_sect_count: 10,
    unread_news: 0,
    pending_modal_kind: "none",
    frontend: makeFrontend(),
    ...overrides,
  } as WorldSummaryView;
}

describe("U07.1: NPC Agency Per-Mode Traveler Filter Persistence & Scope Cycle", () => {
  it("isolates mortal vs observer FrontendBlock.map_traveler_filter slots strictly", () => {
    const mortalSummary = makeSummary({
      player_id: "p1",
      observer_mode: false,
      frontend: makeFrontend({ map_traveler_filter: { mortal: "off", observer: "watched" } }),
    });
    assert.equal(usesObserverTravelerSlot(mortalSummary, false), false);
    assert.equal(usesObserverTravelerSlot(mortalSummary, true), true);
    assert.equal(selectActiveTravelerScope(mortalSummary, false), "off");
    assert.equal(selectActiveTravelerScope(mortalSummary, true), "watched");
    assert.equal(selectActiveTravelerScope(null, false), "off");
    assert.equal(selectActiveTravelerScope(undefined, true), "off");

    // Detached observer (player_id null/empty) always routes to observer slot
    const detachedSummary = makeSummary({ player_id: null, observer_mode: false });
    assert.equal(usesObserverTravelerSlot(detachedSummary, false), true);
    assert.equal(selectActiveTravelerScope(detachedSummary, false), "watched");

    // Updating mortal slot leaves observer slot intact, and vice versa
    const nextMortal = withUpdatedTravelerScope(mortalSummary, false, "elites");
    assert.deepEqual(nextMortal.map_traveler_filter, { mortal: "elites", observer: "watched" });

    const nextObserver = withUpdatedTravelerScope(mortalSummary, true, "arc_leads");
    assert.deepEqual(nextObserver.map_traveler_filter, { mortal: "off", observer: "arc_leads" });
  });

  it("cycles TRAVELER_ORDER canonically and preserves Observer speed intervals", () => {
    assert.deepEqual(TRAVELER_ORDER, ["off", "watched", "arc_leads", "elites", "all"]);
    assert.deepEqual(SPEED_INTERVAL_MS, { "1x": 1200, "4x": 300, "10x": 16 });
  });
});

describe("U07.2: Observer Keyboard Arbitration, Detached Chrome & Canonical Escape Ladder", () => {
  it("protects Ctrl+L/Ctrl+S/Ctrl+F from bare window hotkeys and gates Observer-hidden windows", () => {
    const hotkeysSrc = readSrc("ui/hud/use_shell_hotkeys.ts");
    const ctrlIdx = hotkeysSrc.indexOf('if ((lk === "s" || lk === "l")');
    const ctrlFIdx = hotkeysSrc.indexOf('lk === "f" &&');
    const bareIdx = hotkeysSrc.indexOf("const matchedWindow = SHELL_WINDOW_HOTKEYS[lowerKey];");
    assert.ok(ctrlIdx > 0 && ctrlFIdx > ctrlIdx && bareIdx > ctrlFIdx, "Ctrl+S/L/F must run before bare letter hotkeys");
    assert.ok(hotkeysSrc.includes('if (matchedOverlay.id === "god_mode" && !s.observerMode)'));
    assert.ok(hotkeysSrc.includes("if (s.observerMode && OBSERVER_Z2_HIDDEN_KINDS.has(matchedWindow.kind))"));
    assert.ok(hotkeysSrc.includes('if (ev.key === " " && mapInteractiveFree && (s.observerMode || s.observerRunning) && !isInteractiveActionTarget(activeTarget))'));

    // Detached Observer Z2 button classification: hides mortal-only windows, keeps read-only observer tools
    assert.equal(PRIMARY_RAIL_ITEMS.length, 15);
    assert.equal(MORE_RAIL_ITEMS.length, 11);
    for (const mortalOnly of ["character", "inventory", "dao_do", "abode", "relationships", "quests", "refining", "talismans", "beasts", "tribulation", "succession", "barter"]) {
      assert.ok(OBSERVER_Z2_HIDDEN_KINDS.has(mortalOnly), `${mortalOnly} must be hidden in Observer Z2 rail`);
    }
    // Wave 17 RC17-8A-03: outliner is intentionally hidden in Observer Mode (oracle map_screen.gd:11009,16959) so it does not collide with ObserverWorldPulseDock.
    assert.ok(OBSERVER_Z2_HIDDEN_KINDS.has("outliner"), "outliner must be hidden in Observer Mode (RC17-8A-03)");
    for (const obsTool of ["places", "provinces", "economy", "sect", "news", "rankings", "world_legends", "codex", "character_finder", "market", "wiki", "auction"]) {
      assert.equal(OBSERVER_Z2_HIDDEN_KINDS.has(obsTool), false, `${obsTool} must remain visible in Observer mode`);
    }
    // Every rail icon resolves to an existing asset on disk
    for (const item of [...PRIMARY_RAIL_ITEMS, ...MORE_RAIL_ITEMS]) {
      assert.ok(fs.existsSync(assetPath(item.icon)), `Missing rail icon for ${item.kind}: ${item.icon}`);
      assert.equal(resolveWindowIconUrl(item.kind), item.icon);
    }
    // Canonical hotkey mapping
    assert.equal(getCanonicalWindowHotkey("world_legends"), "L");
    assert.equal(getCanonicalWindowHotkey("refining"), "F");
    assert.equal(getCanonicalWindowHotkey("outliner"), "O");
    assert.equal(getCanonicalWindowHotkey("places"), "P");
    assert.equal(SHELL_WINDOW_HOTKEYS["l"]?.kind, "world_legends");
    assert.equal(CANONICAL_HOTKEY_BY_KIND["wiki"], "F1");
  });

  it("enforces the canonical Observer Escape priority ladder via routeEsc", () => {
    assert.equal(routeEsc({ in_fight: true, modal_open: true, banner: true, running: true }), "settings");
    assert.equal(routeEsc({ modal_open: true, banner: true, running: true, panel_open: true }), "modal");
    assert.equal(routeEsc({ focus: "tooltip", banner: true, running: true }), "tooltip");
    assert.equal(routeEsc({ text_input_active: true, banner: true, running: true }), "text_blur");
    assert.equal(routeEsc({ banner: true, confirm_armed: true, tooltip_open: true, running: true }), "banner");
    assert.equal(routeEsc({ confirm_armed: true, tooltip_open: true, running: true }), "confirm");
    assert.equal(routeEsc({ tooltip_open: true, running: true, panel_open: true }), "tooltip");
    assert.equal(routeEsc({ running: true, z7_open: true, panel_open: true }), "stop");
    assert.equal(routeEsc({ z7_open: true, card_blocking: true, panel_open: true }), "card");
    assert.equal(routeEsc({ z7_open: true, card_blocking: false, panel_open: true }), "z7");
    assert.equal(routeEsc({ panel_open: true, places_open: true }), "panel");
    assert.equal(routeEsc({ places_open: true }), "places");
    assert.equal(routeEsc({}), "menu");
  });

  it("routes watched Observer entities and falls back cleanly for Observer Province target resolution", () => {
    const calls: string[] = [];
    const onOverlay = (id: string, subj?: string) => calls.push(`overlay:${id}:${subj ?? ""}`);
    const onWindow = (kind: string, subj?: string) => calls.push(`window:${kind}:${subj ?? ""}`);

    routeWatchEntityToShell("arcs", "arc_vendetta_1", onOverlay, onWindow);
    routeWatchEntityToShell("places", "l14", onOverlay, onWindow);
    routeWatchEntityToShell("sects", "s3", onOverlay, onWindow);
    routeWatchEntityToShell("npcs", "p99", onOverlay, onWindow);
    routeWatchEntityToShell("other", "v12", onOverlay, onWindow);
    assert.deepEqual(calls, [
      "overlay:observer_journal:arc_vendetta_1",
      "overlay:places_panel:l14",
      "window:sect:s3",
      "window:character:p99",
      "window:provinces:v12",
    ]);

    // Observer mode / unembodied province fallback resolves to "v1" once settled
    assert.equal(
      resolveProvinceTargetId({
        manualProvinceId: "",
        explicitSubject: "",
        homeProvinceId: "",
        playerLoading: false,
        playerPlaceLoading: false,
      }),
      "v1",
    );
    assert.equal(
      resolveProvinceTargetId({
        manualProvinceId: "",
        explicitSubject: "v24",
        homeProvinceId: "v5",
        playerLoading: true,
        playerPlaceLoading: true,
      }),
      "v24",
    );
  });
});

describe("U07.3: SeasonPauseBanner, ObserverHudSuite & ObserverJournalOverlay Live Contracts", () => {
  it("renders SeasonPauseBanner normal, docked pill, overflow (+N more), recap tab, and spoiler-safe duels", () => {
    const noop = () => undefined;
    assert.equal(
      renderToStaticMarkup(createElement(SeasonPauseBanner, { payload: null, onResume: noop, onStep: noop, onDismiss: noop })),
      "",
    );

    const events = Array.from({ length: 10 }, (_, idx) => ({
      id: `ev-${idx}`,
      triggerKey: idx === 0 ? "watched_npc_duel" : "watched_npc_arc_climax",
      headline: idx === 0 ? "Lin defeated Zhao in 4 rounds" : `Climax Event ${idx}`,
      detail: `Detail ${idx}`,
      isDuel: idx === 0,
      ...(idx === 0 ? { spoilerText: "Lin vs Zhao at Jade Gorge", replayId: "rep_1" } : {}),
      entityKind: "npc" as const,
      entityId: `p${idx + 1}`,
    }));

    const fullHtml = renderToStaticMarkup(
      createElement(SeasonPauseBanner, {
        payload: {
          seasonLabel: "Y212 · Spring",
          events,
          recap: [{ id: "rec-1", triggerKey: "world_era_change", headline: "New Era", detail: "Calm ended" }],
          spoilerSafeDefault: true,
        },
        locale: "en",
        onResume: noop,
        onStep: noop,
        onSpectate: noop,
        onInspectEntity: noop,
        onDismiss: noop,
      }),
    );
    assert.ok(fullHtml.includes("season-pause-banner"));
    assert.ok(fullHtml.includes("+2 more"), "10 events capped at 8 shows +2 more overflow button");
    assert.ok(fullHtml.includes("While You Watched"), "recap tab button rendered when recap present");
    assert.ok(fullHtml.includes("A duel unfolded (outcome hidden)"), "spoiler-safe hides duel winner");
    assert.equal(fullHtml.includes("Lin defeated Zhao in 4 rounds"), false, "spoiler headline must be redacted");
    assert.ok(fullHtml.includes("Lin vs Zhao at Jade Gorge"), "spoilerText teaser rendered");
    assert.ok(fullHtml.includes("Reveal") && fullHtml.includes("Spectate") && fullHtml.includes("Inspect"));

    const compactHtml = renderToStaticMarkup(
      createElement(SeasonPauseBanner, {
        payload: { seasonLabel: "Y212 · Spring", events: events.slice(0, 2) },
        compact: true,
        locale: "vi",
        onResume: noop,
        onStep: noop,
        onDismiss: noop,
      }),
    );
    assert.ok(compactHtml.includes("season-pause-banner-pill"));
    assert.ok(compactHtml.includes("Tiếp tục"));

    // Verify all CATEGORY_ICON_BY_TRIGGER icons referenced in SeasonPauseBanner.tsx exist on disk
    const bannerSrc = readSrc("ui/hud/SeasonPauseBanner.tsx");
    for (const m of bannerSrc.matchAll(/\/assets\/icons\/[a-zA-Z0-9_/-]+\.png/g)) {
      assert.ok(fs.existsSync(assetPath(m[0])), `Missing SeasonPauseBanner icon: ${m[0]}`);
    }
  });

  it("renders ObserverClockBar, ObserverSpotlightStrip, ObserverWatchlistPopover, and ObserverWorldPulseDock", () => {
    const noop = () => undefined;
    const clockHtml = renderToStaticMarkup(
      createElement(ObserverClockBar, {
        speed: "4x",
        dateLabel: "Y220 · Summer",
        eraLabel: "Age of Blades",
        watchCount: 5,
        watchCap: 32,
        sandboxMode: true,
        locale: "vi",
        onSelectSpeed: noop,
        onStep: noop,
        onRunUntil: noop,
        onToggleWatchlist: noop,
        onOpenLegends: noop,
        onToggleGodDrawer: noop,
        onOpenFinder: noop,
      }),
    );
    assert.ok(clockHtml.includes("observer-clock-bar"));
    assert.ok(clockHtml.includes("5/32") && clockHtml.includes("seal_sandbox.png") && clockHtml.includes("Tới khi..."));

    const spotHtml = renderToStaticMarkup(
      createElement(ObserverSpotlightStrip, {
        entries: [
          { pid: "p1", name: "Lâm Thanh", realmLabel: "Golden Core · 142y", alive: true },
          { pid: "p2", name: "Tô Bạch", realmLabel: "Fallen Y219", alive: false, placeId: "l4" },
          { pid: "p3", name: "Trần Vũ", realmLabel: "Nascent Soul", alive: true },
          { pid: "p4", name: "Lý Nguyệt", realmLabel: "Foundation", alive: true },
          { pid: "p5", name: "Hidden Fifth", realmLabel: "Qi Refining", alive: true },
        ],
        followedPid: "p1",
        locale: "en",
        onFollow: noop,
        onInspect: noop,
        onLocate: noop,
      }),
    );
    assert.ok(spotHtml.includes("Spotlights (4/4)"));
    assert.equal(spotHtml.includes("Hidden Fifth"), false, "Spotlight strip must cap at 4 entries");
    assert.ok(spotHtml.includes("badge_memorial_tablet.png"), "fallen entry renders memorial tablet");
    assert.ok(spotHtml.includes("Site"), "fallen entry with placeId renders Site locate button");

    const watchClosed = renderToStaticMarkup(
      createElement(ObserverWatchlistPopover, {
        open: false,
        npcs: [],
        sects: [],
        arcs: [],
        memorials: [],
        autoPausePreset: "story",
        spoilerSafeDuels: true,
        onChangePreset: noop,
        onToggleSpoilerSafe: noop,
        onClose: noop,
      }),
    );
    assert.equal(watchClosed, "");

    const watchOpen = renderToStaticMarkup(
      createElement(ObserverWatchlistPopover, {
        open: true,
        npcs: [{ id: "p1", name: "Lâm Thanh", subtitle: "Golden Core", starLevel: 2 }],
        sects: [],
        arcs: [],
        memorials: [],
        autoPausePreset: "story",
        spoilerSafeDuels: true,
        locale: "zh_CN",
        onChangePreset: noop,
        onToggleSpoilerSafe: noop,
        onCycleStar: noop,
        onRemove: noop,
        onClose: noop,
      }),
    );
    assert.ok(watchOpen.includes("observer-watchlist-popover"));
    assert.ok(watchOpen.includes("badge_watch_star_double.png"));
    assert.ok(watchOpen.includes("自动暂停"));

    const pulseHtml = renderToStaticMarkup(
      createElement(ObserverWorldPulseDock, {
        dateLabel: "Y220 · Summer",
        livingCount: 312,
        warCount: 2,
        dramaCount: 5,
        marketCount: 8,
        feed: [{ id: "f1", category: "wars", headline: "Northern War Begins", dateLabel: "Y220" }],
        locale: "en",
        onOpenLegends: noop,
      }),
    );
    assert.ok(pulseHtml.includes("observer-world-pulse-dock") && pulseHtml.includes("Northern War Begins"));

    const journalSrc = readSrc("ui/overlays/ObserverJournalOverlay.tsx");
    assert.ok(journalSrc.includes("btn-observer-toggle"));
    assert.ok(journalSrc.includes("btn-observer-add-watch"));
    assert.ok(journalSrc.includes("btn-observer-pin-replay"));
    assert.ok(journalSrc.includes("STORYTELLER_PRESETS.map"));
  });
});

describe("U07.4: Cycle 15 UI Polish — Locale Switch Symmetry & Unrated Combat Rating", () => {
  it("formats unrated and negative combat ratings without showing raw 0 for unrated cultivators", () => {
    assert.deepEqual(formatCombatRating(null, "en"), { text: "Unrated", clamped: false });
    assert.deepEqual(formatCombatRating(null, "vi"), { text: "Chưa xếp hạng", clamped: false });
    assert.deepEqual(formatCombatRating(null, "zh_CN"), { text: "未评级", clamped: false });
    assert.deepEqual(formatCombatRating(Number.NaN, "en"), { text: "Unrated", clamped: false });
    assert.deepEqual(formatCombatRating(-42, "en"), { text: "0", clamped: true });
    assert.deepEqual(formatCombatRating(1520, "en"), { text: "1,520", clamped: false });
  });

  it("ensures all full-screen titles and WorldLegends tabs translate cleanly across EN/VI/ZH/PSEUDO", () => {
    for (const kind of Object.keys(FULL_SCREEN_TITLES)) {
      const en = resolveFullScreenTitle(kind, "en");
      const vi = resolveFullScreenTitle(kind, "vi");
      const zh = resolveFullScreenTitle(kind, "zh_CN");
      const pseudo = resolveFullScreenTitle(kind, PSEUDO_LOCALE);
      assert.ok(en.length > 0 && !en.includes("_"), `EN title for ${kind} leaked slug: ${en}`);
      assert.ok(vi.length > 0 && !vi.includes("_"), `VI title for ${kind} leaked slug: ${vi}`);
      assert.ok(/[\u4e00-\u9fff]/.test(zh), `ZH title for ${kind} must contain Hanzi: ${zh}`);
      assert.ok(pseudo.length >= en.length);
    }
    for (const tab of LEGENDS_TABS) {
      assert.notEqual(tab.vi.toLowerCase(), tab.en.toLowerCase(), `WorldLegends tab ${tab.id} VI must not leak bare EN`);
      assert.ok(/[\u4e00-\u9fff]/.test(tab.zh));
    }
  });
});
