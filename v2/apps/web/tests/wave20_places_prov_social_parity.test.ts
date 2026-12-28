/**
 * Wave 20 Stage S1 (`vc-12-places-prov-social`) 1:1 v1 Visual Clone Parity Suite:
 * - V15: Places Atlas (zero backdrop, left-docked ledger, static atlas) & Provinces (frame-0 load, 210px hero, WorksWing)
 * - V16: Quests (256px dark-wood sidebar, pinned footer) & News (no 1.87:1 inner banner, 6 R-3 tabs, bordered cards)
 * - V17: Relationships (1-line meta/search/sort, 5 R-3 tabs, 4 filigree insets, 68x7 center-0 gauge) & Character Finder (8-col zebra table, 1344px)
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
const SRC_UI = path.join(WEB_ROOT, "src/ui");

const {
  STATIC_REGION_NAMES,
  formatBiomeLabel,
  parseNumericEntityId,
} = await import("../src/ui/overlays/world_static_atlas.js");

const {
  NEWS_CATEGORIES,
  PRIMARY_NEWS_TABS,
  formatNewsCategoryLabel,
  isNewsworthyCategory,
} = await import("../src/ui/windows/news/news_helpers.js");

const {
  attitudeWord,
  classifyTieGroup,
  isHeroPortraitTie,
  sortTieRows,
  tieStrengthBand,
} = await import("../src/ui/windows/relationships/tie_logic.js");

const {
  FINDER_COL_WIDTHS,
  FINDER_DISPLAY_PAGE_SIZE,
  finderRealmRingVar,
  formatAgeRounded,
  formatRealmStage,
  resolveFinderRealmCrest,
} = await import("../src/ui/windows/character_finder/finder_helpers.js");

const LANE_FILES = [
  "overlays/world_static_atlas.ts",
  "overlays/PlacesPanelOverlay.tsx",
  "overlays/PlacesLedgerList.tsx",
  "overlays/places_discovery_section.tsx",
  "windows/provinces/route.tsx",
  "windows/provinces/ProvinceOverviewTab.tsx",
  "windows/provinces/ProvinceEconomyTab.tsx",
  "windows/provinces/ProvinceWorksTab.tsx",
  "windows/provinces/ProvincePlacesTab.tsx",
  "windows/quests/quests.css",
  "windows/quests/QuestSidebar.tsx",
  "windows/quests/QuestCards.tsx",
  "windows/quests/route.tsx",
  "windows/news/news.css",
  "windows/news/NewsRowCard.tsx",
  "windows/news/news_helpers.ts",
  "windows/news/route.tsx",
  "windows/relationships/RelationshipsHeader.tsx",
  "windows/relationships/tie_logic.ts",
  "windows/relationships/TieCard.tsx",
  "windows/relationships/route.tsx",
  "windows/character_finder/FinderHeader.tsx",
  "windows/character_finder/FinderTableHeader.tsx",
  "windows/character_finder/FinderPaginationBar.tsx",
  "windows/character_finder/FinderRow.tsx",
  "windows/character_finder/route.tsx",
  "windows/character_finder/finder_helpers.ts",
] as const;

describe("Wave 20 VC-12 — V15 Places & Provinces Visual Clone Parity", () => {
  it("docks Places left with zero modal backdrop, 38px ribbon, HereCard, 5 tabs & static atlas", () => {
    const placesSrc = fs.readFileSync(path.join(SRC_UI, "overlays/PlacesPanelOverlay.tsx"), "utf8");
    assert.ok(placesSrc.includes("ttd-places-dock"), "PlacesPanelOverlay must dock left via .ttd-places-dock");
    assert.equal(placesSrc.includes("var(--ttd-backdrop)"), false, "PlacesPanelOverlay must have zero dark full-screen backdrop");
    assert.equal(placesSrc.includes("height: 108"), false, "PlacesPanelOverlay must remove legacy 108px photo hero banner");
    assert.ok(placesSrc.includes("PlacesHereCard"));
    assert.ok(placesSrc.includes("PlacesLedgerList"));
    assert.ok(placesSrc.includes("PlacesFooterBar"));
    assert.equal(STATIC_REGION_NAMES[8], "Cô Yên Mạc");
    assert.equal(parseNumericEntityId("v42"), 42);
    assert.equal(parseNumericEntityId("l3"), 3);
    assert.equal(formatBiomeLabel("badlands", "en"), "Badlands");
  });

  it("loads Provinces on frame 0 with 210px hero painting, exterior WorksWing tab, dynamic title & unobstructed GP art", () => {
    const provRoute = fs.readFileSync(path.join(SRC_UI, "windows/provinces/route.tsx"), "utf8");
    const provOverview = fs.readFileSync(path.join(SRC_UI, "windows/provinces/ProvinceOverviewTab.tsx"), "utf8");
    const provWorks = fs.readFileSync(path.join(SRC_UI, "windows/provinces/ProvinceWorksTab.tsx"), "utf8");
    const provGp = fs.readFileSync(path.join(SRC_UI, "windows/provinces/ProvinceGreatProjectsSection.tsx"), "utf8");
    assert.ok(provRoute.includes("useWindowDynamicTitle"));
    assert.ok(provRoute.includes("useProvinceWorksWing"));
    assert.ok(provRoute.includes("WindowHostExterior"));
    assert.ok(provRoute.includes("ttd-works-wing-tab"));
    assert.ok(provRoute.includes('province-tab-${t.id}'));
    assert.ok(provOverview.includes("height: 210"));
    assert.ok(provOverview.includes('data-testid="province-kpi-grid"'));
    assert.ok((provWorks + provGp).includes("height: 144"));
    assert.ok(provWorks.includes('data-testid="province-works-wing"'));
  });
});

describe("Wave 20 VC-12 — V16 Quests & News Visual Clone Parity", () => {
  it("builds 256px dark-wood Quests sidebar, removes inner hero banner, and pins WindowHostFooter", () => {
    const questsRoute = fs.readFileSync(path.join(SRC_UI, "windows/quests/route.tsx"), "utf8");
    const questsSidebar = fs.readFileSync(path.join(SRC_UI, "windows/quests/QuestSidebar.tsx"), "utf8");
    assert.equal(questsRoute.includes("ttd-kit-header-ribbon"), false, "Quests must drop redundant inner dark ribbon");
    assert.ok(questsRoute.includes("QuestSidebar"));
    assert.ok(questsRoute.includes("WindowHostFooter"));
    assert.ok(questsRoute.includes("useWindowDynamicTitle"));
    assert.ok(questsSidebar.includes("PERMANENT") || questsSidebar.includes("Permanent"));
  });

  it("removes unreadable 1.87:1 News inner banner, restores 6 R-3 tabs, chronicles query & WindowHostFooter pager", () => {
    const newsRoute = fs.readFileSync(path.join(SRC_UI, "windows/news/route.tsx"), "utf8");
    assert.equal(newsRoute.includes("observer_chronicle_header"), false, "News must remove unreadable inner banner");
    assert.equal(newsRoute.includes("var(--ttd-backdrop)"), false, "News must remove broken --ttd-backdrop scrim");
    assert.ok(newsRoute.includes("WindowHostFooter"));
    assert.ok(newsRoute.includes("NewsRowCard"));
    assert.equal(PRIMARY_NEWS_TABS.length, 7);
    assert.equal(PRIMARY_NEWS_TABS.filter((t) => !t.sandboxOnly).length, 6);
    assert.ok(NEWS_CATEGORIES.length >= 7);
    assert.equal(isNewsworthyCategory("war"), true);
    assert.equal(formatNewsCategoryLabel("ev_sample", "en"), "Personal");
  });
});

describe("Wave 20 VC-12 — V17 Relationships & Character Finder Visual Clone Parity", () => {
  it("classifies ties, computes strength strokes, sorts modes, and removes duplicate Relationships ribbon", () => {
    const relRoute = fs.readFileSync(path.join(SRC_UI, "windows/relationships/route.tsx"), "utf8");
    const tieCard = fs.readFileSync(path.join(SRC_UI, "windows/relationships/TieCard.tsx"), "utf8");
    assert.equal(relRoute.includes("ttd-kit-header-ribbon"), false, "Relationships must remove duplicate inner ribbon");
    assert.ok(relRoute.includes("RelationshipsHeader"));
    assert.ok(relRoute.includes("WindowHostFooter"));
    assert.ok(tieCard.includes("realmFrameOrnamentUrl"));

    const feudTie = {
      tie_id: "t1", target_id: "p2", target_name: "B", target_realm_index: 3, category: "enmity",
      pinned: false, label: "feud", affinity: -75, feud_score: 80, debt_lt: 0, alive: true,
      co_residing: false, target_age: 40, is_disciple: false, debt_strength: 0,
      target_sect_id: null, has_conflicting_pin: false, colocated: true,
    };
    const softTie = { ...feudTie, tie_id: "t2", target_id: "p3", target_name: "A", category: "soft", label: "friend", affinity: 40, feud_score: 0 };
    assert.equal(classifyTieGroup(feudTie), "feud");
    assert.equal(classifyTieGroup(softTie), "soft");
    assert.equal(isHeroPortraitTie(feudTie), true);
    assert.equal(isHeroPortraitTie(softTie), false);
    assert.equal(tieStrengthBand(feudTie).strokes, 3);
    assert.equal(attitudeWord(40, "en"), "Warm");
    assert.equal(attitudeWord(-70, "en"), "Hostile");
    assert.equal(sortTieRows([feudTie, softTie], "name")[0]?.target_name, "A");
  });

  it("formats 8-column Character Finder cells, rounded ages, realm rings & removes duplicate ribbon", () => {
    const finderRoute = fs.readFileSync(path.join(SRC_UI, "windows/character_finder/route.tsx"), "utf8");
    assert.equal(finderRoute.includes("ttd-kit-header-ribbon"), false, "Finder must remove duplicate inner ribbon");
    assert.ok(finderRoute.includes("FinderHeader"));
    assert.ok(finderRoute.includes("FinderTableHeader"));
    assert.ok(finderRoute.includes("FinderPaginationBar"));
    assert.equal(FINDER_DISPLAY_PAGE_SIZE, 50);
    assert.equal(FINDER_COL_WIDTHS.realm, 210);
    assert.equal(formatRealmStage(3, "en"), "Peak");
    assert.equal(formatAgeRounded(575.9373779296875), "576y");
    assert.equal(finderRealmRingVar(4), "var(--ttd-realm-ring-4)");
    assert.ok(resolveFinderRealmCrest(2).endsWith("realm_ket_dan.png"));
  });

  it("enforces <= 600 LOC, 0 CR, 0 raw #hex in TS/TSX, 0 as any, and 0 three imports across all 27 VC-12 prod files", () => {
    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    const asAnyRe = /\bas\s+any\b/;
    const threeRe = /from\s+["']three["']/;
    for (const rel of LANE_FILES) {
      const full = path.join(SRC_UI, rel);
      assert.ok(fs.existsSync(full), `Missing lane file: ${rel}`);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} must use strict LF (0 CR)`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC ceiling (${loc} LOC)`);
      if (!rel.endsWith(".css")) {
        assert.equal(rawHexRe.test(text), false, `${rel} must have zero raw #hex literals`);
        assert.equal(asAnyRe.test(text), false, `${rel} must have zero 'as any'`);
        assert.equal(threeRe.test(text), false, `${rel} must have zero 'three' imports`);
      }
    }
  });
});
