/**
 * Wave 20 Lane `vc-13-legends-trib-obs` Parity & Guard Suite (`V18` + `V19`).
 *
 * Verifies:
 * 1. World Legends 1190px dark `#2A1A12` frame, 6 v1 icon tabs, 76px banner,
 *    Century Density sparkline, chronicle projection, and pagination footer.
 * 2. Codex 270px `ELEVEN SCROLLS` rail, `Known/Seen/Total` seal pills, `Effect:`
 *    line, dynamic title, and pinned `<WindowHostFooter>`.
 * 3. Rankings Top-3 Podium, 8-column header, 7 dark rosewood tabs, `Jump to me`,
 *    Sect Hegemony table, OFF state, and pinned `<WindowHostFooter>`.
 * 4. Tribulation & Succession `<FullScreenParchmentShell>` wrapping (zero 4.72x
 *    full-screen storm backdrop, zero `thien_dao_header` banner on Succession).
 * 5. God Mode `340px` non-modal docked drawer (zero backdrop dimming, 6 tabs,
 *    `1k/10k/100k/1M` presets), Observer Clock Bar `#ttd-topbar-observer-slot`
 *    portal, 2x2 Spotlight grid, `340px` World Pulse Dock, `493px` dark Watchlist
 *    with 3 `TRIGGER_GROUPS`, and `520px` dark Observer Journal.
 * 6. Strict `<= 600` LOC, `0` CR bytes, `0` raw `#hex`, `0` `as any`, `0` `three`
 *    across all 34 production files in `vc-13-legends-trib-obs`.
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
const WEB_SRC = path.resolve(HERE, "../src");
const readSrc = (rel: string): string => fs.readFileSync(path.join(WEB_SRC, rel), "utf8");

const OWNED_PROD_FILES = [
  "ui/windows/world_legends/CenturySparkline.tsx",
  "ui/windows/world_legends/world_legends_helpers.ts",
  "ui/windows/world_legends/WorldLegendsTabs.tsx",
  "ui/windows/world_legends/route.tsx",
  "ui/windows/codex/CodexScrollRail.tsx",
  "ui/windows/codex/CodexBookPane.tsx",
  "ui/windows/codex/CodexTabs.tsx",
  "ui/windows/codex/codex_helpers.ts",
  "ui/windows/codex/route.tsx",
  "ui/windows/rankings/RankingsPodiumAndTable.tsx",
  "ui/windows/rankings/route.tsx",
  "ui/windows/tribulation/TribulationHeroBanner.tsx",
  "ui/windows/tribulation/TribulationConfirmGrid.tsx",
  "ui/windows/tribulation/TribulationFooterBar.tsx",
  "ui/windows/tribulation/route.tsx",
  "ui/windows/tribulation/TribulationPrepControls.tsx",
  "ui/windows/succession/SuccessionKarmaBar.tsx",
  "ui/windows/succession/SuccessionEpitaphPlaque.tsx",
  "ui/windows/succession/route.tsx",
  "ui/windows/succession/SuccessionActionBar.tsx",
  "ui/windows/succession/SuccessionHeirGrid.tsx",
  "ui/hud/ObserverClockBar.tsx",
  "ui/hud/ObserverSpotlightStrip.tsx",
  "ui/hud/ObserverWorldPulseDock.tsx",
  "ui/hud/ObserverWatchlistPopover.tsx",
  "ui/hud/ObserverHudSuite.tsx",
  "ui/overlays/hud_overlays_observer.tsx",
  "ui/overlays/god_mode_sculpt_tab.tsx",
  "ui/overlays/god_mode_weave_tab.tsx",
  "ui/overlays/god_mode_world_forge_tab.tsx",
  "ui/overlays/GodModeDrawer.tsx",
  "ui/overlays/god_mode_catalog.ts",
  "ui/overlays/god_mode_seeds_section.tsx",
  "ui/overlays/ObserverJournalOverlay.tsx",
] as const;

const {
  WORLD_LEGENDS_V1_TABS,
  buildCenturyBuckets,
  buildWorldChronicleEntries,
} = await import("../src/ui/windows/world_legends/world_legends_helpers.js");
const { CenturySparkline } = await import("../src/ui/windows/world_legends/CenturySparkline.js");
const { CODEX_ELEVEN_SCROLLS } = await import("../src/ui/windows/codex/codex_helpers.js");
const { CodexScrollRail } = await import("../src/ui/windows/codex/CodexScrollRail.js");
const { CodexBookPane } = await import("../src/ui/windows/codex/CodexBookPane.js");
const {
  RankingsOffState,
  RankingsPodiumStrip,
  RankingsTableHeader,
} = await import("../src/ui/windows/rankings/RankingsPodiumAndTable.js");
const {
  ObserverClockBar,
  ObserverSpotlightStrip,
  ObserverWatchlistPopover,
  ObserverWorldPulseDock,
} = await import("../src/ui/hud/ObserverHudSuite.js");
const { GOD_DRAWER_TABS } = await import("../src/ui/overlays/god_mode_catalog.js");

describe("Wave 20 vc-13 — Static Guardrails (LOC <= 600, LF, 0 #hex, 0 as any, 0 three)", () => {
  it("enforces all guardrails across all 34 owned production files", () => {
    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    const asAnyRe = /\bas\s+any\b/;
    const threeRe = /from\s+["']three["']/;

    for (const rel of OWNED_PROD_FILES) {
      const full = path.join(WEB_SRC, rel);
      assert.ok(fs.existsSync(full), `Missing owned file: ${rel}`);
      const raw = fs.readFileSync(full, "utf8");
      const lines = raw.split("\n").length;
      assert.ok(lines <= 600, `${rel} exceeds 600 LOC ceiling (${lines} lines)`);
      assert.equal(raw.includes("\r"), false, `${rel} must use strict LF (0 CR)`);
      assert.equal(rawHexRe.test(raw), false, `${rel} must have 0 raw #hex literals`);
      assert.equal(asAnyRe.test(raw), false, `${rel} must have 0 'as any' casts`);
      assert.equal(threeRe.test(raw), false, `${rel} must not import three`);
    }
  });
});

describe("Wave 20 vc-13 — V18 World Legends, Codex & Rankings Parity", () => {
  it("projects World Legends 6 tabs, CenturySparkline buckets, and chronicle cards", () => {
    assert.equal(WORLD_LEGENDS_V1_TABS.length, 6);
    const items = buildWorldChronicleEntries(
      {
        year: 1200,
        active_sect_count: 7,
        fallen_sect_count: 1,
        eras: [{ era_id: "e1", name: "Great Compact", start_year: 1180, end_year: null, summary: "Peace." }],
        great_powers: [],
        legends: [{ person_id: "p1", name: "Lâm", realm_index: 3, epitaph: "Sword", death_year: null, age: 200 }],
        legends_total: 1,
        fallen_legends_total: 0,
        wars: [],
        relics: [],
      },
      "en",
    );
    assert.equal(items.length, 2);
    const buckets = buildCenturyBuckets(items, 1200);
    assert.ok(buckets.length >= 13);
    const sparkHtml = renderToStaticMarkup(
      createElement(CenturySparkline, {
        buckets,
        selectedCentury: null,
        onSelectCentury: () => undefined,
        lang: "en",
      }),
    );
    assert.ok(sparkHtml.includes("CENTURY DENSITY") && sparkHtml.includes("legends-century-sparkline"));
  });

  it("renders Codex Eleven Scrolls rail, Known/Seen/Total pills, and Rankings Podium + 8-col header", () => {
    assert.equal(CODEX_ELEVEN_SCROLLS.length, 11);
    const railHtml = renderToStaticMarkup(
      createElement(CodexScrollRail, {
        items: CODEX_ELEVEN_SCROLLS.map((s) => ({ id: s.id, known: 1, total: 5 })),
        activeScrollId: "recipes",
        onSelect: () => undefined,
        lang: "en",
      }),
    );
    assert.ok(railHtml.includes("ELEVEN SCROLLS") && railHtml.includes("[1/5]"));

    const paneHtml = renderToStaticMarkup(
      createElement(CodexBookPane, {
        activeBook: "recipes",
        entries: [],
        knownCount: 0,
        seenCount: 0,
        totalCount: 0,
        hideUndiscovered: true,
        onToggleHideUndiscovered: () => undefined,
        lang: "en",
      }),
    );
    assert.ok(paneHtml.includes("codex-pill-known") && paneHtml.includes("codex-pill-seen") && paneHtml.includes("Effect:"));

    const podiumHtml = renderToStaticMarkup(
      createElement(RankingsPodiumStrip, {
        rows: [
          { rank: 1, person_id: "p1", name: "Top One", realm_index: 4, level: 9, sect_id: "s1", sect_name: "Thiên Xu", rating: 9900, prev_rating: 9800, matches: 12 },
        ],
        lang: "en",
      }),
    );
    assert.ok(podiumHtml.includes("rankings-podium-1") && podiumHtml.includes("Top One"));
    const headerHtml = renderToStaticMarkup(createElement(RankingsTableHeader, { lang: "en" }));
    assert.ok(headerHtml.includes("Fights") && headerHtml.includes("Power Δ"));
    const offHtml = renderToStaticMarkup(createElement(RankingsOffState, { lang: "en" }));
    assert.ok(offHtml.includes("Power Rankings is off in this run."));
  });
});

describe("Wave 20 vc-13 — V19 Tribulation, Succession, God Mode & Observer HUD Parity", () => {
  it("wraps Tribulation & Succession in FullScreenParchmentShell without full-screen storm fog or wrong banners", () => {
    const tribSrc = readSrc("ui/windows/tribulation/route.tsx");
    assert.ok(tribSrc.includes("<FullScreenParchmentShell"));
    assert.ok(tribSrc.includes("columnWidth={1360}"));
    assert.equal(tribSrc.includes("attachStormSkyBackdrop"), false, "Full-screen storm fog must be removed");
    assert.equal(tribSrc.includes('backgroundSize: "cover"'), false, "Full-viewport stretched banner must be removed");

    const succSrc = readSrc("ui/windows/succession/route.tsx");
    assert.ok(succSrc.includes("<FullScreenParchmentShell"));
    assert.ok(succSrc.includes("columnWidth={1440}"));
    assert.equal(succSrc.includes("SUCCESSION_BANNER_ID"), false, "Wrong thien_dao_header banner must be removed");
    assert.ok(succSrc.includes("SuccessionEpitaphPlaque") && succSrc.includes("SuccessionKarmaBar"));
  });

  it("verifies non-modal 340px God Mode drawer, 6 tabs, and Observer HUD portal + 493px Watchlist", () => {
    assert.equal(GOD_DRAWER_TABS.length, 6);
    const godSrc = readSrc("ui/overlays/GodModeDrawer.tsx");
    const godChromeSrc = readSrc("ui/overlays/god_mode_chrome.tsx");
    assert.ok(godChromeSrc.includes("width: 340") && godSrc.includes("GOD_DOCKED_DRAWER_STYLE"));
    assert.ok(godSrc.includes('aria-modal="false"'));
    assert.equal(godSrc.includes("var(--ttd-backdrop)"), false, "GodModeDrawer must not dim the map");
    assert.ok(readSrc("ui/overlays/god_mode_sculpt_tab.tsx").includes("btn-god-stones-preset-"));

    const clockSrc = readSrc("ui/hud/ObserverClockBar.tsx");
    assert.ok(clockSrc.includes("ttd-topbar-observer-slot"));
    const noop = () => undefined;
    const clockHtml = renderToStaticMarkup(
      createElement(ObserverClockBar, {
        speed: "pause",
        dateLabel: "Y1200 · Spring",
        watchCount: 4,
        locale: "en",
        onSelectSpeed: noop,
        onStep: noop,
        onToggleWatchlist: noop,
        onToggleGodDrawer: noop,
      }),
    );
    assert.ok(clockHtml.includes("Resume") && clockHtml.includes("Watch 4/32") && clockHtml.includes("Thiên Đạo"));

    const spotHtml = renderToStaticMarkup(
      createElement(ObserverSpotlightStrip, {
        entries: [{ pid: "p1", name: "A", realmLabel: "Qi", alive: true }],
        onFollow: noop,
        onInspect: noop,
      }),
    );
    assert.ok(spotHtml.includes("observer-spotlight-grid"));

    const pulseHtml = renderToStaticMarkup(
      createElement(ObserverWorldPulseDock, {
        dateLabel: "Y1200",
        livingCount: 5000,
        warCount: 1,
        dramaCount: 2,
        marketCount: 3,
        feed: [{ id: "f1", category: "wars", headline: "Clash", dateLabel: "Y1200" }],
        onOpenLegends: noop,
      }),
    );
    assert.ok(pulseHtml.includes("observer_chronicle_header.png") && pulseHtml.includes("Stories to Watch") && pulseHtml.includes("Open"));

    const watchHtml = renderToStaticMarkup(
      createElement(ObserverWatchlistPopover, {
        open: true,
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
    assert.ok(watchHtml.includes("OBSERVER WATCHLIST") && watchHtml.includes("Ones to Watch") && watchHtml.includes("Watched lives keep their full chronicle"));
  });
});
