/**
 * Wave 21 Stage S3 (`w21-12-world-endgame`) Regression & Polish Suite (`W21-12-01`..`W21-12-17`).
 *
 * Verifies all 17 World & Endgame polish items across:
 * - Character Finder (`W21-12-01`, `W21-12-12`, `W21-12-13`, `W21-12-17`)
 * - News & Chronicles (`W21-12-02`)
 * - Places & PlaceLandPlate (`W21-12-03`, `W21-12-12`, `W21-12-13`)
 * - Provinces & ProvinceLedgerPanel (`W21-12-04`, `W21-12-05`, `W21-12-12`)
 * - Quests & Relationships (`W21-12-04`, `W21-12-06`, `W21-12-13`, `W21-12-16`)
 * - World Legends (`W21-12-04`, `W21-12-07`, `W21-12-11`, `W21-12-12`, `W21-12-13`)
 * - Codex & Rankings (`W21-12-04`, `W21-12-12`, `W21-12-13`, `W21-12-14`, `W21-12-15`)
 * - Tribulation & Succession (`W21-12-08`, `W21-12-09`, `W21-12-10`, `W21-12-13`)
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

const { buildPlacesLedgerRows } = await import("../src/ui/overlays/world_static_atlas.js");
const { PlaceLandPlate } = await import("../src/ui/components/PlaceLandPlate.js");
const { computeProvinceInfraPct } = await import("../src/ui/windows/provinces/ProvinceEconomyTab.js");
const { QuestSidebar } = await import("../src/ui/windows/quests/QuestSidebar.js");
const { NewsRowCard } = await import("../src/ui/windows/news/NewsRowCard.js");
const {
  buildWorldChronicleEntries,
  filterLegendDynasties,
  filterLegendRelics,
  filterLegendWars,
} = await import("../src/ui/windows/world_legends/world_legends_helpers.js");
const { RANKINGS_GRID_COLUMNS } = await import("../src/ui/windows/rankings/RankingsPodiumAndTable.js");
const { TribulationHeroBanner } = await import("../src/ui/windows/tribulation/TribulationHeroBanner.js");
const { TribulationFooterBar } = await import("../src/ui/windows/tribulation/TribulationFooterBar.js");
const { TribulationLowerSections } = await import("../src/ui/windows/tribulation/TribulationRewardsSection.js");
const { SuccessionActionBar } = await import("../src/ui/windows/succession/SuccessionActionBar.js");

const MODIFIED_TS_FILES = [
  "ui/overlays/PlacesPanelOverlay.tsx",
  "ui/overlays/PlacesLedgerList.tsx",
  "ui/overlays/world_static_atlas.ts",
  "ui/components/PlaceLandPlate.tsx",
  "ui/hud/ProvinceLedgerPanel.tsx",
  "ui/windows/provinces/route.tsx",
  "ui/windows/provinces/ProvinceOverviewTab.tsx",
  "ui/windows/provinces/ProvinceEconomyTab.tsx",
  "ui/windows/provinces/ProvinceWorksTab.tsx",
  "ui/windows/provinces/ProvincePlacesTab.tsx",
  "ui/windows/quests/route.tsx",
  "ui/windows/quests/QuestSidebar.tsx",
  "ui/windows/quests/QuestCards.tsx",
  "ui/windows/news/route.tsx",
  "ui/windows/news/NewsRowCard.tsx",
  "ui/windows/relationships/route.tsx",
  "ui/windows/relationships/RelationshipsHeader.tsx",
  "ui/windows/relationships/TieCard.tsx",
  "ui/windows/character_finder/route.tsx",
  "ui/windows/character_finder/FinderHeader.tsx",
  "ui/windows/character_finder/FinderTableHeader.tsx",
  "ui/windows/character_finder/FinderRow.tsx",
  "ui/windows/character_finder/finder_helpers.ts",
  "ui/windows/world_legends/route.tsx",
  "ui/windows/world_legends/CenturySparkline.tsx",
  "ui/windows/world_legends/WorldLegendsTabs.tsx",
  "ui/windows/world_legends/world_legends_helpers.ts",
  "ui/windows/codex/route.tsx",
  "ui/windows/codex/CodexBookPane.tsx",
  "ui/windows/codex/CodexScrollRail.tsx",
  "ui/windows/codex/CodexTabs.tsx",
  "ui/windows/rankings/route.tsx",
  "ui/windows/rankings/RankingsPodiumAndTable.tsx",
  "ui/windows/tribulation/route.tsx",
  "ui/windows/tribulation/TribulationHeroBanner.tsx",
  "ui/windows/tribulation/TribulationConfirmGrid.tsx",
  "ui/windows/tribulation/TribulationPrepControls.tsx",
  "ui/windows/tribulation/TribulationFooterBar.tsx",
  "ui/windows/tribulation/TribulationRewardsSection.tsx",
  "ui/windows/succession/route.tsx",
  "ui/windows/succession/SuccessionEpitaphPlaque.tsx",
  "ui/windows/succession/SuccessionActionBar.tsx",
  "ui/windows/succession/SuccessionHeirGrid.tsx",
] as const;

describe("Wave 21 w21-12 — Character Finder, News & Places Polish", () => {
  it("W21-12-01/17: repairs Character Finder dead filters, native checkbox, stub columns & async portraits", () => {
    const routeSrc = readSrc("ui/windows/character_finder/route.tsx");
    const hdrSrc = readSrc("ui/windows/character_finder/FinderHeader.tsx");
    const thSrc = readSrc("ui/windows/character_finder/FinderTableHeader.tsx");
    const rowSrc = readSrc("ui/windows/character_finder/FinderRow.tsx");

    assert.equal(routeSrc.includes('type="checkbox"'), false, "Character Finder must use CapsuleSwitch, not raw checkbox");
    assert.ok(routeSrc.includes("<CapsuleSwitch"));
    assert.equal(hdrSrc.includes("finder-drama-toggle"), true, "Backed Active Drama filter toggle is wired in Wave 25");
    assert.equal(hdrSrc.includes("finder-trait-select"), true, "Backed Trait filter dropdown is wired in Wave 25");
    assert.equal(hdrSrc.includes('value="memories"'), true, "Backed Sort: Memories option is wired in Wave 25");
    assert.equal(rowSrc.includes('"Quiet"'), false, "Hardcoded Quiet column must be removed");
    assert.equal(thSrc.includes("Age / Span"), false, "Colliding Age / Span header must be renamed to Age");
    assert.ok(thSrc.includes("gap: 8") && rowSrc.includes("gap: 8"), "8px column spacing must align header & rows");
    assert.ok(!rowSrc.includes('loading="lazy"') && rowSrc.includes('decoding="sync"'));
  });

  it("W21-12-02: caps All page-1 Chronicles preview, keeps per-category icons & >= 14px sizes", () => {
    const newsRoute = readSrc("ui/windows/news/route.tsx");
    assert.ok(newsRoute.includes("CHRONICLES_PREVIEW_LIMIT = 3"));
    assert.ok(newsRoute.includes("btn-news-view-all-chronicles"));
    assert.ok(newsRoute.includes("category_counts") && !newsRoute.includes("news_count:"));

    const chronHtml = renderToStaticMarkup(
      createElement(NewsRowCard, {
        row: {
          id: "n1", year: 1200, season: 1, category: "war",
          text_markup: "Great war erupted.", entity_ids: ["s1"], entity_labels: {},
        },
        lang: "en",
        isChronicle: true,
      }),
    );
    assert.ok(chronHtml.includes("medallion_battle_clash.png"), "Chronicle card must keep per-category emblem");
    assert.ok(chronHtml.includes("seal_jade.png"), "Chronicle card must render jade corner seal");
    assert.equal(chronHtml.includes('width="12"'), false, "NewsRowCard must not use sub-14px icons");
  });

  it("W21-12-03: omits Qi x0.00 on unmeasured static rows, hides raw L51 in PlaceLandPlate & unclips detail", () => {
    const rows = buildPlacesLedgerRows({
      staticAtlas: {
        byProvinceNum: new Map(),
        byPlaceNum: new Map(),
        allPlaces: [
          {
            id: 51, placeKey: "l51", provinceId: "v5", provinceNum: 5, provinceName: "Test Prov",
            regionId: 1, regionName: "Lãnh Nguyệt Lâm", name: "Misty Peak", nameHan: "",
            kind: "village", tile: [10, 12], gloss: "",
          },
        ],
      },
      allProvinces: [
        {
          id: "v5", name: "Test Prov", region_id: "r1", owner_sect_id: null, owner_sect_name: null,
          population: 1000, qi: 0.0, tax_base: 50, place_count: 1,
        },
      ],
      activeProv: null,
      activeProvId: "v1",
      detail: null,
      playerLocId: null,
    });
    assert.equal(rows[0]?.qiDensity, null, "Zero/unmeasured static province qi must become null (never Qi x0.00)");

    const plateHtml = renderToStaticMarkup(
      createElement(PlaceLandPlate, {
        place: {
          place_id: "l51", name: "Misty Peak", place_kind: "village", province_id: "v5", region_id: "r1",
          tile: [10, 12], qi_density: 1.4, danger: 1.5, has_market: false, is_famous: false,
          owner_sect_id: null, owner_sect_name: null, resident_count: 5, residents_sample: [],
          residents: [], great_project_id: null, hall_of: null, clues: [],
        },
        lang: "en",
      }),
    );
    assert.ok(plateHtml.includes('data-place-id="l51"'));
    assert.equal(plateHtml.includes(">l51<"), false, "PlaceLandPlate must not print raw l51 ID as visible text");

    const placesOverlaySrc = readSrc("ui/overlays/PlacesPanelOverlay.tsx");
    assert.equal(placesOverlaySrc.includes("detailsExpanded ? 290 : 152"), false);
    assert.ok(/data-details="true"\] > \.ttd-places-detail \{\s*max-height: min\(400px, 50%\);/.test(readSrc("ui/overlays/places_panel.css")), "Open detail pane must fit the whole land plate");
  });
});

describe("Wave 21 w21-12 — Provinces, Quests & Relationships Polish", () => {
  it("W21-12-05: fixes Provinces double-active tab, infraPct saturation, Tax Base icon & ledger glyphs", () => {
    const provRoute = readSrc("ui/windows/provinces/route.tsx");
    assert.equal(provRoute.includes('activeTab === t.id || (t.id === "works" && worksWing.open)'), false);
    assert.ok(computeProvinceInfraPct(10) < 50, "infraPct must not saturate to 100% at infra = 10");
    assert.ok(computeProvinceInfraPct(2500) === 100);

    const provOverview = readSrc("ui/windows/provinces/ProvinceOverviewTab.tsx");
    assert.equal(provOverview.includes('prov_access.png", label: uiText(lang, "Tax Base"'), false);
    assert.ok(provOverview.includes('prov_dev.png",') && provOverview.includes('Tax base'));

    const ledgerSrc = readSrc("ui/hud/ProvinceLedgerPanel.tsx");
    assert.equal(ledgerSrc.includes('"◆"') || ledgerSrc.includes('"◇"'), false);
    assert.ok(ledgerSrc.includes("<InlineSymbol"));
  });

  it("W21-12-06: fixes Quests Board ratio, Active gap split, progressbar aria-valuenow & empty CTA", () => {
    const questsRoute = readSrc("ui/windows/quests/route.tsx");
    assert.equal(questsRoute.includes("[{boardPostings.length}/{ACTIVE_CAP}]"), false);
    assert.ok(questsRoute.includes("[{boardPostings.length}]"));
    assert.ok(questsRoute.includes("btn-quests-empty-open-board"));

    const sidebarHtml = renderToStaticMarkup(
      createElement(QuestSidebar, {
        lang: "en",
        tabButtons: null,
        storyCount: 0,
        activeCount: 2,
        activeCap: 3,
      }),
    );
    assert.ok(sidebarHtml.includes('aria-valuenow="67"'));
    assert.ok(sidebarHtml.includes("67%"));
    assert.ok(sidebarHtml.includes("2/3"));
  });

  it("W21-12-04/16: fixes Relationships TieCard objectFit contain, single-tie grid & collapsible empty sections", () => {
    const tieSrc = readSrc("ui/windows/relationships/TieCard.tsx");
    assert.equal(tieSrc.includes('objectFit: "fill"'), false);
    assert.ok(tieSrc.includes('objectFit: "contain"'));
    assert.ok(tieSrc.includes("useTooltipTrigger"));

    const relRoute = readSrc("ui/windows/relationships/route.tsx");
    assert.ok(relRoute.includes("items.length === 1"));
    assert.ok(relRoute.includes("sectionOpenOverrides"));
  });
});

describe("Wave 21 w21-12 — World Legends, Codex, Rankings, Tribulation & Succession Polish", () => {
  it("W21-12-07/11: restores World Legends parchment contrast, reframes banner & wires tabs 2-4 filters", () => {
    const legRoute = readSrc("ui/windows/world_legends/route.tsx");
    assert.ok(legRoute.includes("ttd-parchment-window"));
    assert.ok(legRoute.includes("height: 76") && legRoute.includes("maxWidth: 1040"));
    assert.ok(legRoute.includes("searchFold={searchFold}") && legRoute.includes("pageStart={pageStart}"));

    const chronicles = buildWorldChronicleEntries(
      {
        year: 1200, active_sect_count: 5, fallen_sect_count: 1, eras: [], great_powers: [],
        legends: [{ person_id: "p1", name: "Lâm Thanh", realm_index: 3, epitaph: "Notable Cultivator", death_year: null, age: 180 }],
        legends_total: 1, fallen_legends_total: 0, wars: [], relics: [],
      },
      "en",
    );
    assert.notEqual(chronicles[0]?.body, "Notable Cultivator", "Should not pass stub verbatim");
    assert.equal(chronicles[0]?.headline.includes("Lâm Thanh"), false, "Headline must not duplicate entity link name");

    assert.equal(filterLegendWars([{ war_id: "w1", attacker_id: "s1", attacker_name: "Jade", defender_id: "s2", defender_name: "Iron", status: "active", start_year: 1190 }], [], 1200, "active", "jade", "all", "newest").length, 1);
    assert.equal(filterLegendDynasties([{ sect_id: "s1", name: "Jade Sect", hegemony_rank: 1, status: "active", alignment: "righteous", member_count: 50 }], "active", "jade", "newest").length, 1);
    assert.equal(filterLegendRelics([{ relic_id: "r1", name: "Sky Sword", grade: 5, holder_id: "p1", holder_name: "Lâm" }], "held", "sky", "newest").length, 1);
  });

  it("W21-12-14/15: virtualizes Codex & Rankings, fixes Past Lives [0/0], widens STAGE & localizes Apex Board", () => {
    const codexPaneSrc = readSrc("ui/windows/codex/CodexBookPane.tsx");
    const codexRouteSrc = readSrc("ui/windows/codex/route.tsx");
    const rankingsRouteSrc = readSrc("ui/windows/rankings/route.tsx");

    assert.ok(codexPaneSrc.includes("<CodexVirtualList"));
    assert.ok(codexRouteSrc.includes("countLabel: `[${n}]`"));
    assert.ok(rankingsRouteSrc.includes("<VirtualList"));
    assert.ok(rankingsRouteSrc.includes('"Apex Board"'));
    assert.equal(rankingsRouteSrc.includes("▲") || rankingsRouteSrc.includes("▼"), false, "Raw delta arrows must use InlineSymbol");
    assert.ok(RANKINGS_GRID_COLUMNS.includes("195px"));
  });

  it("W21-12-08/09: fixes Tribulation subtitle contrast, 2x2 grid, compact Confirm CTA & removes duplicate prep_notes", () => {
    const heroHtml = renderToStaticMarkup(
      createElement(TribulationHeroBanner, {
        data: {
          person_id: "p1", current_realm_index: 0, target_realm_index: 1, target_realm_name: "Foundation Establishment",
          strike_waves: 0, survival_estimate: 0.7, boss_id: "", boss_name: "", pending: false,
          burn_life_available: false, pha_canh_count: 0, replay_fight_id: null, prep_notes: ["Note A"], rewards: [],
        },
        isHeavenlyTribulation: false,
        fxStageRef: { current: null },
        onPreviewAura: () => undefined,
        lang: "en",
      }),
    );
    assert.equal(heroHtml.includes("--ttd-bone-muted"), false, "Dark storm banner must not use remapped --ttd-bone-muted");
    assert.ok(heroHtml.includes("--ttd-gold-text"));

    const confirmGridSrc = readSrc("ui/windows/tribulation/TribulationConfirmGrid.tsx");
    assert.ok(confirmGridSrc.includes("repeat(2, minmax(0, 1fr))"));

    const footerHtml = renderToStaticMarkup(
      createElement(TribulationFooterBar, {
        canAttempt: true, isPeakRealm: false, onArmAttempt: () => undefined, lang: "en",
      }),
    );
    assert.ok(footerHtml.includes("ttd-btn-compact"));

    const lowerHtml = renderToStaticMarkup(
      createElement(TribulationLowerSections, {
        data: {
          person_id: "p1", current_realm_index: 1, target_realm_index: 2, target_realm_name: "Golden Core",
          strike_waves: 0, survival_estimate: 0.8, boss_id: "", boss_name: "", pending: false,
          burn_life_available: false, pha_canh_count: 1, replay_fight_id: null, prep_notes: ["Unique Omen"], rewards: [],
        },
        lang: "en",
        activeReward: "",
        onSelectReward: () => undefined,
        prepCounts: { breakthroughPills: 2, phaCanhCount: 1, defenseTalismans: 3 },
        busyCmd: false,
        locked: false,
        onRunCommand: async () => undefined,
      }),
    );
    assert.equal(lowerHtml.includes("Unique Omen"), false, "prep_notes must not duplicate in TribulationRewardsSection");
    assert.ok(lowerHtml.includes("2 owned") && lowerHtml.includes("3 ready") && lowerHtml.includes("1 ready"));
  });

  it("W21-12-10: defaults Succession Lineage Tree open, uses realmApertureInsetStyle, fixes living copy & hides empty Default Heir", () => {
    const succRouteSrc = readSrc("ui/windows/succession/route.tsx");
    const succGridSrc = readSrc("ui/windows/succession/SuccessionHeirGrid.tsx");
    assert.ok(succRouteSrc.includes("useState(true)"), "Lineage Tree must default open");
    assert.ok(succRouteSrc.includes("succession-hall-bagua-watermark"));
    assert.ok(succGridSrc.includes("realmApertureInsetStyle"));

    const barHtml = renderToStaticMarkup(
      createElement(SuccessionActionBar, {
        postDeath: false, sandboxActive: false, canDetachObserver: true, canRetirePeacefully: false,
        playthroughMode: "continue", heirCount: 0, activeHeirId: null, activeHeirName: null,
        activeHeirKarmaCost: null, karmaTotal: 100, insufficientKarma: false, armedAction: null,
        onArm: () => undefined, busyCmd: false, actionDisabled: false, lang: "en",
        onLivingExit: () => undefined, onRunAction: async () => undefined,
      }),
    );
    assert.equal(barHtml.includes("btn-succession-default-heir"), false, "Default Heir must hide when heirCount === 0");
  });

  it("enforces <= 600 LOC, 0 CR bytes, 0 raw #hex, and 0 as any across all 43 modified TS/TSX files", () => {
    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    const asAnyRe = /\bas\s+any\b/;
    for (const rel of MODIFIED_TS_FILES) {
      const full = path.join(WEB_SRC, rel);
      assert.ok(fs.existsSync(full), `Missing file: ${rel}`);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} must have 0 CR bytes`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC (${loc} LOC)`);
      assert.equal(rawHexRe.test(text), false, `${rel} must contain 0 raw #hex`);
      assert.equal(asAnyRe.test(text), false, `${rel} must contain 0 'as any'`);
    }
  });
});
