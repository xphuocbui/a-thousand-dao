/**
 * Wave 17 Sub-Lane `8A-shell-chrome` Regression Test Suite (`RC17-8A-01..06`).
 * Covers mandatory P0 (`RC17-8A-01`), all 3 mandatory P1s (`RC17-8A-02..04`),
 * P2 UX/Visual parity (`RC17-8A-05..06`), `IC-W17-M1-02`, and `IC-W17-M3-06`.
 * Pure Node test runner (`node --test`), strict typing, strict LF.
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
import type { CharacterView, ItemCardDto, PlaceDetailView } from "@ttd/bridge-types";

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
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const DATA_DIR = path.join(REPO_ROOT, "assets/data");

const { IllustratedFrame } = await import("../src/ui/components/IllustratedFrame.js");
const { ItemCardView } = await import("../src/ui/components/ItemCardView.js");
const { PlaceLandPlate } = await import("../src/ui/components/PlaceLandPlate.js");
const { PlayerPortraitDock } = await import("../src/ui/hud/PlayerPortraitDock.js");
const { isOnlyObserverWatchlistOpen } = await import("../src/ui/hud/shell_hotkeys_helpers.js");
const {
  SHARED_TIER2_L10N_FILES,
  fetchTier2L10nOverlaysIntoMap,
} = await import("../src/ui/shell/shared_l10n_overlays.js");

function makeSampleItem(overrides: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id: "item_1",
    name: "Thanh Mộc Tâm Kinh",
    kind: "cong_phap",
    template_id: "thanh_moc_tam_kinh",
    element: "moc",
    grade: 2,
    rarity: 2,
    qty: 1,
    value_lt: 320,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: ["+10% Wood Affinity"],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: null,
    lost: false,
    planted: false,
    is_bt: false,
    tier: null,
    attuned_way_id: null,
    ...overrides,
  } as ItemCardDto;
}

function makeSamplePlace(overrides: Partial<PlaceDetailView> = {}): PlaceDetailView {
  return {
    place_id: "l51",
    name: "Hạc Đinh Thị",
    place_kind: "market",
    province_id: "v1",
    qi_density: 1.35,
    danger: 1.0,
    has_market: true,
    is_famous: false,
    owner_sect_id: null,
    owner_sect_name: null,
    resident_count: 14,
    residents: [],
    residents_sample: [],
    great_project_id: null,
    tile: [192, 200],
    clues: [],
    ...overrides,
  } as PlaceDetailView;
}

describe("Wave 17 8A Mandatory P0 + P1 Regression Tests (RC17-8A-01..04)", () => {
  it("RC17-8A-01 (P0): IllustratedFrame sets flexShrink: 0 on outerStyle and wellStyle so hero headers never crush to 18px", () => {
    const html = renderToStaticMarkup(
      createElement(IllustratedFrame, {
        title: "Refining",
        subtitle: "Workshop furnace",
        children: createElement("div", null, "Tabs"),
      }),
    );
    assert.ok(html.includes('data-testid="illustrated-frame"'));
    assert.match(html, /<section[^>]*style="[^"]*flex-shrink:0/);

    const src = fs.readFileSync(path.join(SRC, "ui/components/IllustratedFrame.tsx"), "utf8");
    const outerBlock = src.slice(src.indexOf("const outerStyle"), src.indexOf("const wellStyle"));
    const wellBlock = src.slice(src.indexOf("const wellStyle"), src.indexOf("return ("));
    assert.ok(outerBlock.includes("flexShrink: 0"), "outerStyle must set flexShrink: 0");
    assert.ok(wellBlock.includes("flexShrink: 0"), "wellStyle must set flexShrink: 0");
  });

  it("RC17-8A-02 (P1, IC-W17-M1-02): exact 35 existing Tier-2 l10n overlays exist on disk (0 404s) and load cleanly into Command::LoadGameDataFiles", async () => {
    assert.equal(SHARED_TIER2_L10N_FILES.length, 35);
    assert.equal(new Set(SHARED_TIER2_L10N_FILES).size, 35, "must contain 35 unique Tier-2 l10n paths");
    for (const relPath of SHARED_TIER2_L10N_FILES) {
      const fullPath = path.join(DATA_DIR, relPath);
      assert.ok(fs.existsSync(fullPath), `Tier-2 overlay missing on disk (would 404): ${relPath}`);
    }

    const prevFetch = globalThis.fetch;
    const requestedUrls: string[] = [];
    globalThis.fetch = (async (input: RequestInfo | URL) => {
      const url = String(input);
      requestedUrls.push(url);
      const rel = url.replace(/^\/assets\/data\//, "");
      return new Response(JSON.stringify({ overlay: rel }), { status: 200 });
    }) as typeof fetch;

    try {
      const files: Record<string, string> = {};
      const loadedCount = await fetchTier2L10nOverlaysIntoMap(files, 8);
      assert.equal(loadedCount, 35);
      assert.equal(requestedUrls.length, 35);
      assert.equal(files["l10n/en/crafting_diagrams.json"], JSON.stringify({ overlay: "l10n/en/crafting_diagrams.json" }));
      assert.equal(files["l10n/en/events_stories.json"], JSON.stringify({ overlay: "l10n/en/events_stories.json" }));
      assert.equal(files["l10n/en/meta_achievements.json"], JSON.stringify({ overlay: "l10n/en/meta_achievements.json" }));
      assert.equal(files["l10n/zh_CN/quest_templates.json"], JSON.stringify({ overlay: "l10n/zh_CN/quest_templates.json" }));
      assert.equal(files["l10n/vi/meta_codex.json"], JSON.stringify({ overlay: "l10n/vi/meta_codex.json" }));

      // Defensive 404 skip on partial dev servers must never throw.
      globalThis.fetch = (async () => new Response("not found", { status: 404 })) as typeof fetch;
      const emptyFiles: Record<string, string> = {};
      assert.equal(await fetchTier2L10nOverlaysIntoMap(emptyFiles, 8), 0);
      assert.equal(Object.keys(emptyFiles).length, 0);
    } finally {
      globalThis.fetch = prevFetch;
    }

    const sharedSessionSrc = fs.readFileSync(path.join(SRC, "ui/shell/shared_session.ts"), "utf8");
    // T-132 fetches into `fetched`, then hands that same map to LoadGameDataFiles as `files`.
    assert.ok(sharedSessionSrc.includes("await fetchTier2L10nOverlaysIntoMap(fetched, FETCH_BATCH_SIZE);"));
    assert.ok(sharedSessionSrc.includes("files = fetched;"));
  });

  it("RC17-8A-03 (P1, REGRESSION, IC-W17-M3-06): Outliner Observer/Y0 gating, clean pin placeholder, Observer O watchlist toggle & blank pulse filter", () => {
    const appSrc = fs.readFileSync(path.join(SRC, "App.tsx"), "utf8");
    assert.ok(appSrc.includes("const outlinerVisible = outlinerOpen && worldLoaded && !observerModeActive;"));
    assert.ok(appSrc.includes("open={outlinerVisible}"));

    const railSrc = fs.readFileSync(path.join(SRC, "ui/shell/WindowIconRail.tsx"), "utf8");
    const obsSetMatch = /OBSERVER_Z2_HIDDEN_KINDS[^=]*=\s*new Set\(\[([\s\S]*?)\]\)/.exec(railSrc);
    assert.ok(obsSetMatch !== null, "WindowIconRail must declare OBSERVER_Z2_HIDDEN_KINDS");
    const hiddenKinds = new Set(Array.from(obsSetMatch[1]!.matchAll(/"([a-z0-9_]+)"/g), (m) => m[1]!));
    assert.equal(hiddenKinds.has("outliner"), true, "outliner must be hidden in Observer rail");

    const topBarSrc = fs.readFileSync(path.join(SRC, "ui/hud/TopHudBar.tsx"), "utf8");
    const outlinerBtnIdx = topBarSrc.indexOf('data-testid="btn-toggle-outliner-bar"');
    assert.ok(outlinerBtnIdx > 0);
    assert.ok(
      topBarSrc.slice(Math.max(0, outlinerBtnIdx - 420), outlinerBtnIdx).includes("!observerMode"),
      "TopHudBar must hide btn-toggle-outliner-bar in observerMode",
    );

    const outlinerSrc = fs.readFileSync(path.join(SRC, "ui/outliner/OutlinerPanel.tsx"), "utf8");
    assert.ok(outlinerSrc.includes('data-testid="btn-pin-selected"'), "Outliner must preserve explicit pin button (raw dev input removed)");
    assert.equal(outlinerSrc.includes("p5267"), false, "Outliner placeholder must not leak raw 'p5267' dev ID");

    const navEffectsSrc = fs.readFileSync(path.join(SRC, "ui/shell/shell_nav_effects.ts"), "utf8");
    assert.ok(navEffectsSrc.includes('if (observerMode && lower === "o") return;'));
    const hostsSrc = fs.readFileSync(path.join(SRC, "ui/shell/ShellWindowHosts.tsx"), "utf8");
    const effectsCall = hostsSrc.slice(hostsSrc.indexOf("useShellWindowEffects({"), hostsSrc.indexOf("useShellWindowEffects({") + 420);
    assert.ok(effectsCall.includes("observerMode,"), "ShellWindowHosts must pass observerMode into useShellWindowEffects");

    // Live behavior of isOnlyObserverWatchlistOpen() for O toggle close.
    const prevDoc = (globalThis as { document?: unknown }).document;
    try {
      (globalThis as { document?: unknown }).document = {
        querySelector: (sel: string) => (sel.includes("observer-watchlist-popover") ? {} : null),
      };
      assert.equal(isOnlyObserverWatchlistOpen(), true);

      (globalThis as { document?: unknown }).document = {
        querySelector: (sel: string) =>
          sel.includes("season-pause-banner") || sel.includes("observer-watchlist-popover") ? {} : null,
      };
      assert.equal(isOnlyObserverWatchlistOpen(), false);

      (globalThis as { document?: unknown }).document = { querySelector: () => null };
      assert.equal(isOnlyObserverWatchlistOpen(), false);
    } finally {
      (globalThis as { document?: unknown }).document = prevDoc;
    }

    const hotkeysSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_shell_hotkeys.ts"), "utf8");
    assert.ok(hotkeysSrc.includes("isOnlyObserverWatchlistOpen()"));
    assert.ok(hotkeysSrc.includes("(mapInteractiveFree || canToggleWatchlist)"));

    const overlaysHelpersSrc = fs.readFileSync(path.join(SRC, "ui/overlays/hud_overlays_helpers.ts"), "utf8");
    assert.ok(
      overlaysHelpersSrc.includes("mapObserverDashboardToPulseRows("),
      "hud_overlays_helpers must delegate pulse row mapping to world_feed_coalescer",
    );
    const coalescerSrc = fs.readFileSync(path.join(SRC, "ui/hud/world_feed_coalescer.ts"), "utf8");
    assert.ok(
      coalescerSrc.includes("if (headline.length === 0) continue;"),
      "world_feed_coalescer must skip blank structured pulse entry headlines",
    );
    assert.ok(
      coalescerSrc.includes(".filter((h) => h.trim().length > 0)"),
      "world_feed_coalescer must filter blank fallback pulse headlines",
    );
  });

  it("RC17-8A-04 (P1, VISUAL): .ttd-input removes flex: 1, .ttd-rarity-ribbon & .ttd-kit-header-ribbon contrast, ItemCardView & PlaceLandPlate polish", () => {
    const kitCss = fs.readFileSync(path.join(SRC, "theme/kit_ornaments.css"), "utf8");

    const inputRuleMatch = /\.ttd-input,\s*\.ttd-outliner-input\s*\{([^}]*)\}/.exec(kitCss);
    assert.ok(inputRuleMatch !== null, "expected shared .ttd-input/.ttd-outliner-input rule");
    assert.equal(/\bflex\s*:\s*1\b/.test(inputRuleMatch[1] ?? ""), false, ".ttd-input must NOT set flex: 1");
    assert.match(kitCss, /\.ttd-outliner-input\s*\{[^}]*\bflex\s*:\s*1\b/, ".ttd-outliner-input keeps flex: 1");

    const ribbonMatch = /\.ttd-rarity-ribbon\s*\{([^}]*)\}/.exec(kitCss);
    assert.ok(ribbonMatch !== null);
    assert.equal(/border-image-slice[\s\S]*fill/.test(ribbonMatch[1] ?? ""), false, ".ttd-rarity-ribbon must not paint opaque fill border-image");
    assert.equal((ribbonMatch[1] ?? "").includes("rarity_ribbon_mask.png"), false);

    const headerRibbonMatch = /\.ttd-kit-header-ribbon\s*\{([^}]*)\}/.exec(kitCss);
    assert.ok(headerRibbonMatch !== null);
    assert.ok((headerRibbonMatch[1] ?? "").includes("--ttd-bone-muted: var(--ttd-gold-tab)"));
    assert.ok((headerRibbonMatch[1] ?? "").includes("--ttd-bone: var(--ttd-gold-text)"));

    // ItemCardView renders accented Vietnamese loanwords ("Công Pháp", "Mộc") without opaque rarity_ribbon_mask.png.
    const itemHtml = renderToStaticMarkup(createElement(ItemCardView, { item: makeSampleItem(), lang: "en" }));
    assert.ok(itemHtml.includes("Manual"), "cong_phap in EN must render as 'Manual'");
    const itemViHtml = renderToStaticMarkup(createElement(ItemCardView, { item: makeSampleItem(), lang: "vi" }));
    assert.ok(itemViHtml.includes("Công pháp"), "cong_phap in VI must render as accented 'Công pháp'");
    assert.ok(itemHtml.includes("Mộc"), "moc must render as accented 'Mộc'");
    assert.equal(itemHtml.includes("Cong Phap"), false);
    assert.equal(itemHtml.includes("· Moc"), false);
    assert.equal(itemHtml.includes("rarity_ribbon_mask.png"), false);

    // PlaceLandPlate omits duplicate "Market" badge when place_kind === "market".
    const marketHtml = renderToStaticMarkup(createElement(PlaceLandPlate, { place: makeSamplePlace(), lang: "en" }));
    const marketCount = (marketHtml.match(/>Market</g) ?? []).length;
    assert.equal(marketCount, 1, `expected single 'Market' badge for place_kind='market', got ${marketCount}`);

    // PlacesPanelOverlay & places_discovery_section polish (Wave 20 left-docked zero-backdrop ledger).
    const placesSrc = fs.readFileSync(path.join(SRC, "ui/overlays/PlacesPanelOverlay.tsx"), "utf8");
    assert.ok(placesSrc.includes("ttd-places-dock"));
    const discSrc = fs.readFileSync(path.join(SRC, "ui/overlays/places_discovery_section.tsx"), "utf8");
    assert.equal(discSrc.includes("Set ID (rumor)..."), false);
    assert.equal(discSrc.includes('"Clue ID..."'), false);
    assert.ok(discSrc.includes("No active clues recorded here yet"));
    assert.ok(discSrc.includes('data-testid="btn-places-corroborate-clue"'));
    assert.ok(discSrc.includes('data-testid="btn-places-discard-clue"'));
  });
});

describe("Wave 17 8A P2 UX/Visual Parity & Hard Guardrail Checks (RC17-8A-05..06)", () => {
  it("RC17-8A-05 (P2, UX): More drawer clears Outliner, OnboardingHintBanner & ToastStack avoid collisions, MusicPlayerWidget responsive >= 1600px", () => {
    const railSrc = fs.readFileSync(path.join(SRC, "ui/shell/WindowIconRail.tsx"), "utf8");
    assert.ok(railSrc.includes("isDesktop ? 232 : 118") && railSrc.includes('top: "calc(100% + 6px)"'));

    const appSrc = fs.readFileSync(path.join(SRC, "App.tsx"), "utf8");
    assert.ok(appSrc.includes("hideOnboardingHint={hasBlockingOverlay || lensMenuOpen || placesPanelOpen}"));
    assert.ok(appSrc.includes("compact={viewportWidth < 1600}"));

    const mountSrc = fs.readFileSync(path.join(SRC, "ui/overlays/HudOverlaysMount.tsx"), "utf8");
    assert.ok(mountSrc.includes("hideOnboardingHint = false") && mountSrc.includes("|| hideOnboardingHint"));

    const toastSrc = fs.readFileSync(path.join(SRC, "ui/hud/ToastStack.tsx"), "utf8");
    assert.ok(toastSrc.includes("computeToastPlacement({") && toastSrc.includes("hintTopPx"), "ToastStack must sit cleanly above OnboardingHintBanner");
  });

  it("RC17-8A-06 (P2, VISUAL/UX): warm mottled parchment, Song-Ming brass sliders, Settings 1080p fit, Dao Do TopHudBar offset & Portrait name fit", () => {
    const rosewoodCss = fs.readFileSync(path.join(SRC, "theme/rosewood.css"), "utf8");
    assert.equal(rosewoodCss.includes("rgba(245, 236, 215, 0.34)"), false);
    assert.ok(
      rosewoodCss.includes("background-color: var(--ttd-parchment-card);") &&
        rosewoodCss.includes("background-size: 512px 512px;"),
    );

    const rosewoodKitCss = fs.readFileSync(path.join(SRC, "theme/rosewood_kit.css"), "utf8");
    assert.ok(rosewoodKitCss.includes('input[type="range"]'));
    assert.ok(rosewoodKitCss.includes("accent-color: var(--ttd-brass-bright)"));
    assert.ok(rosewoodKitCss.includes("::-webkit-slider-thumb"));
    assert.ok(rosewoodKitCss.includes("::-moz-range-thumb"));

    const settingsSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsModal.tsx"), "utf8");
    assert.ok(settingsSrc.includes("RosewoodModalFrame"));
    assert.ok(settingsSrc.includes('maxHeight="min(920px, calc(100vh - 44px))"'));

    const hostsSrc = fs.readFileSync(path.join(SRC, "ui/shell/ShellWindowHosts.tsx"), "utf8");
    assert.ok(hostsSrc.includes("var(--ttd-topbar-bottom, 72px)"));
    assert.ok(hostsSrc.includes("top: topbarBottomExpr"));
    assert.ok(
      hostsSrc.includes("el.inert = activeFull !== null || hasBlockingModal;"),
      "inert contract must cover full screens and blocking modals",
    );

    const portraitHtml = renderToStaticMarkup(
      createElement(PlayerPortraitDock, {
        player: {
          person_id: "p1",
          name: "CensusMortal1",
          age: 20,
          lifespan_max: 100,
          alive: true,
          realm_index: 0,
          realm_name: "Qi Refining",
          stage: 0,
          level: 1,
          tu_vi: 0,
          stats: [],
        } as never as CharacterView,
        locale: "en",
        onOpenCharacter: () => undefined,
      }),
    );
    assert.ok(portraitHtml.includes('data-testid="player-portrait-name"'));
    assert.equal(portraitHtml.includes('title="'), false, "PlayerPortraitDock uses Rosewood tooltip trigger instead of native title=");
    assert.ok(portraitHtml.includes('aria-label="CensusMortal1 — Open Character (C)"'));
    assert.ok(portraitHtml.includes("font-size:var(--ttd-text-caption)"));
  });

  it("enforces LOC <= 600, strict LF, zero raw #hex/rgb()/hsl() outside theme/**, zero as any & zero three imports in all 22 8A prod files", () => {
    const prodFiles = [
      "App.tsx",
      "theme/kit_ornaments.css",
      "theme/rosewood.css",
      "theme/rosewood_kit.css",
      "ui/components/IllustratedFrame.tsx",
      "ui/components/ItemCardView.tsx",
      "ui/components/PlaceLandPlate.tsx",
      "ui/hud/PlayerPortraitDock.tsx",
      "ui/hud/ToastStack.tsx",
      "ui/hud/TopHudBar.tsx",
      "ui/hud/shell_hotkeys_helpers.ts",
      "ui/hud/use_shell_hotkeys.ts",
      "ui/outliner/OutlinerPanel.tsx",
      "ui/overlays/HudOverlaysMount.tsx",
      "ui/overlays/PlacesPanelOverlay.tsx",
      "ui/overlays/places_discovery_section.tsx",
      "ui/settings/SettingsModal.tsx",
      "ui/shell/ShellWindowHosts.tsx",
      "ui/shell/WindowIconRail.tsx",
      "ui/shell/shared_l10n_overlays.ts",
      "ui/shell/shared_session.ts",
      "ui/shell/shell_nav_effects.ts",
    ];
    for (const rel of prodFiles) {
      const full = path.join(SRC, rel);
      const buf = fs.readFileSync(full);
      assert.equal(buf.includes(13), false, `${rel} must be strict LF (0 CR bytes)`);
      const text = buf.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC cap (${loc} LOC)`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      if (rel.startsWith("ui/")) {
        assert.equal(/from\s+["']three["']/.test(text), false, `${rel} must not import 'three'`);
      }
      if (!rel.startsWith("theme/")) {
        const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must not contain raw #hex`);
        assert.equal(/\brgba?\s*\(/.test(codeOnly), false, `${rel} must not contain raw rgb()/rgba()`);
        assert.equal(/\bhsla?\s*\(/.test(codeOnly), false, `${rel} must not contain raw hsl()/hsla()`);
      }
    }
  });
});
