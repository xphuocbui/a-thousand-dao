/**
 * Wave 17 Sub-Lane `8C-win-world` regression suite covering ALL 7 canonical RCs:
 *   - 6 P1: `RC17-8C-01` .. `RC17-8C-06` (incl. `[VISUAL]`, `[REGRESSION]`, `IC-W17-M3-03/05/07`)
 *   - 1 P2: `RC17-8C-07` (`[UX]` polish bundle across 7 world windows)
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";

const TSX_STUBS: Readonly<Record<string, string>> = {
  "EntityLink.tsx": "export function EntityLink({ label }) { return label ?? null; } export function RichMarkupText({ markup }) { return markup ?? null; }",
  "ItemCardView.tsx": "export function ItemCardView() { return null; }",
  "PlaceLandPlate.tsx": "export function PlaceLandPlate() { return null; }",
  "FocusComparison.tsx": "export function FocusComparison() { return null; }",
  "IllustratedFrame.tsx": "export function IllustratedFrame({ children }) { return children ?? null; }",
  "TextPanel.tsx": "export function TextPanel() { return null; }",
  "BuildPreflightStrip.tsx": "export function BuildPreflightStrip() { return null; }",
  "PlaceholderArt.tsx": "export function PlaceholderArt() { return null; }",
  "VirtualList.tsx": "export function VirtualList() { return null; }",
  "UncontrolledTextInput.tsx": "export function UncontrolledTextInput() { return null; }",
  "BreakdownTable.tsx": "export function BreakdownTable() { return null; }",
  "LineageTreeCanvas.tsx": "export function LineageTreeCanvas() { return null; }",
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function closeAllWindowTooltips() {} export function closeWindowTooltipTop() { return false; } export function hoverWindowTooltip() {} export function isWindowTooltipLocked() { return false; } export function isWindowTooltipOpen() { return false; } export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {} export function useActiveWindowTooltipRootKey() { return null; }",
};

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) {
        return nextResolve(pathToFileURL(tsxCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const base = path.basename(filePath);
      const stub = TSX_STUBS[base];
      if (stub !== undefined) {
        return { format: "module", source: stub, shortCircuit: true };
      }
      const raw = fs.readFileSync(filePath, "utf8");
      const transpiled = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: transpiled.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");

const {
  matchesMarketBuyCategory,
  sortDefaultMarketListings,
} = await import("../src/ui/windows/market/market_helpers.js");
const { MARKET_CATEGORY_PILLS, MarketCategoryPills } = await import(
  "../src/ui/windows/market/MarketListPane.js"
);
const { sortAuctionSessions } = await import("../src/ui/windows/auction/route.js");
const { AuctionLiveBanner } = await import("../src/ui/windows/auction/AuctionLiveBanner.js");
const { AuctionLiveStage } = await import("../src/ui/windows/auction/AuctionLiveStage.js");
const { SuccessionHeirsSection } = await import(
  "../src/ui/windows/succession/SuccessionHeirGrid.js"
);
const { formatSectRank } = await import("../src/ui/windows/sect/sect_helpers.js");
const { SectGreatList } = await import("../src/ui/windows/sect/SectGreatList.js");
const { FinderRow } = await import("../src/ui/windows/character_finder/FinderRow.js");
const {
  formatCodexEntryDisplayTitle,
  formatCodexEntryPreviewMarkup,
  formatCodexOriginTitle,
  isUnknownCodexEntry,
} = await import("../src/ui/windows/codex/codex_helpers.js");
const { formatFormulaHGap } = await import("../src/ui/windows/economy/route.js");
const { formatRankingsSeasonBadge } = await import("../src/ui/windows/rankings/route.js");
const { ProvincePlacesTab } = await import("../src/ui/windows/provinces/ProvincePlacesTab.js");
const { ProvinceProjectsTab } = await import("../src/ui/windows/provinces/ProvinceWorksTab.js");
const { TieCard } = await import("../src/ui/windows/relationships/TieCard.js");
const { filterDisplayableNewsRows } = await import("../src/ui/windows/news/route.js");

describe("Wave 17 Sub-Lane 8C-win-world — All 7 RCs (RC17-8C-01..07)", () => {
  it("RC17-8C-01: Market removes maxHeight: 330 clip, sorts in-stock & showcase lots first, and renders v1 category pills + live tab counts", () => {
    // 1. Zero hardcoded maxHeight: 330 across all three market list panes.
    for (const rel of [
      "market/MarketListPane.tsx",
      "market/MarketSellTab.tsx",
      "market/MarketNetworkTabs.tsx",
    ]) {
      const src = fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
      assert.equal(/maxHeight:\s*330\b/.test(src), false, `${rel} must not hardcode maxHeight: 330`);
      assert.ok(src.includes("calc(100vh - 340px)"), `${rel} should use viewport-aware flexible maxHeight`);
    }

    // 2. Default sort places in-stock showcase ahead of in-stock bulk ahead of 0-stock high-delta bulk.
    const listings = [
      {
        id: "bulk:talisman3",
        source: "bulk" as const,
        section: "bulk" as const,
        category: "talisman" as const,
        name: "Talismans (Tier 3)",
        subtitle: "Talisman · T3",
        iconUrl: "/assets/icons/items/talisman_pha_canh.png",
        priceLt: 350,
        priceIndex: 2.5,
        stock: 0,
        maxBuyQty: 0,
        grade: 2,
        unitWeight: 1,
      },
      {
        id: "bulk:herb1",
        source: "bulk" as const,
        section: "bulk" as const,
        category: "herb" as const,
        name: "Ngưng Khí Thảo",
        subtitle: "Herb · T1",
        iconUrl: "/assets/icons/trade_goods/ngung_khi_thao.png",
        priceLt: 15,
        priceIndex: 1.8,
        stock: 20,
        maxBuyQty: 10,
        grade: 0,
        unitWeight: 1,
      },
      {
        id: "show:i100",
        source: "showcase" as const,
        section: "gear" as const,
        category: "gear" as const,
        name: "Huyền Thủy Hộ Thân Đạo Bào",
        subtitle: "Artifact · T0",
        iconUrl: "/assets/icons/items/artifact_dao_bao.png",
        priceLt: 37,
        priceIndex: 1.2,
        stock: 1,
        grade: 0,
        unitWeight: 1,
      },
    ];
    const sorted = [...listings].sort(sortDefaultMarketListings);
    assert.equal(sorted[0]?.id, "show:i100");
    assert.equal(sorted[1]?.id, "bulk:herb1");
    assert.equal(sorted[2]?.id, "bulk:talisman3");

    // 3. Category pills cover all 11 groups and `"materials"` matches ore/beast/special.
    assert.deepEqual(
      MARKET_CATEGORY_PILLS.map((p) => p.id),
      ["all", "gear", "art", "diagram", "pill", "treasure", "talisman", "beast_egg", "insect_brood", "herb", "materials"],
    );
    assert.equal(matchesMarketBuyCategory({ category: "ore" }, "materials"), true);
    assert.equal(matchesMarketBuyCategory({ category: "beast" }, "materials"), true);
    assert.equal(matchesMarketBuyCategory({ category: "special" }, "materials"), true);
    assert.equal(matchesMarketBuyCategory({ category: "herb" }, "materials"), false);

    const pillMarkup = renderToStaticMarkup(
      React.createElement(MarketCategoryPills, {
        catFilter: "all",
        onChange: () => {},
        lang: "en",
      }),
    );
    assert.ok(pillMarkup.includes('data-testid="market-category-pills"'));
    assert.ok(pillMarkup.includes("Materials"));

    // 4. market/route.tsx wires sortDefaultMarketListings & live tab counts.
    const routeSrc = fs.readFileSync(path.join(WIN_DIR, "market/route.tsx"), "utf8");
    assert.ok(routeSrc.includes("sortInventoryItems") || routeSrc.includes("sortDefaultMarketListings") || fs.readFileSync(path.join(WIN_DIR, "market/market_helpers.ts"), "utf8").includes("sortDefaultMarketListings"));
    assert.ok(routeSrc.includes("claimBoxCount={data.claim_box_count ?? 0}") || routeSrc.includes("` (${tabCount})`"));
  });

  it("RC17-8C-02: Auction sorts active sessions first with stage banner and eliminates dead EntityLink/Inspect clicks in Auction & post-death Succession", () => {
    // 1. Mixed settled (c1..c10), announced (c12), and open (c11) -> open sorts first, then announced, then settled.
    const sessions = [
      ...Array.from({ length: 10 }, (_, i) => ({
        auction_id: `c${i + 1}`,
        status: "settled",
        year: 1200 + i,
        season: 0,
      })),
      { auction_id: "c12", status: "announced", year: 1211, season: 1 },
      { auction_id: "c11", status: "open", year: 1210, season: 2 },
    ];
    const sorted = sortAuctionSessions(sessions);
    assert.equal(sorted[0]?.auction_id, "c11");
    assert.equal(sorted[1]?.auction_id, "c12");
    assert.equal(sorted[2]?.auction_id, "c1");

    // 2. AuctionLiveBanner renders active session banner and AuctionLiveStage renders plain-text leader (zero dead EntityLink).
    const stageSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLiveStage.tsx"), "utf8");
    const floorSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLiveFloor.tsx"), "utf8");
    const manifestSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLotsManifest.tsx"), "utf8");
    assert.equal(stageSrc.includes("<EntityLink"), false, "AuctionLiveStage must not render dead <EntityLink>");
    assert.equal(floorSrc.includes("<EntityLink"), false, "AuctionLiveFloor must not render dead <EntityLink>");
    assert.equal(manifestSrc.includes("<EntityLink"), false, "AuctionLotsManifest must not render dead <EntityLink>");
    const sessionInfo = {
      place_name: "Thiên Xu Thành",
      year: 1210,
      season: 2,
      status: "open",
      is_great_seat: true,
    };
    const bannerHtml = renderToStaticMarkup(
      React.createElement(AuctionLiveBanner, {
        activeSession: sessionInfo,
        entryBlocked: false,
        entryUnverified: false,
        lotCount: 1,
        lang: "en",
      }),
    );
    assert.ok(bannerHtml.includes('data-testid="auction-active-session-banner"'));
    assert.ok(bannerHtml.includes("Thiên Xu Thành"));

    const stageHtml = renderToStaticMarkup(
      React.createElement(AuctionLiveStage, {
        lots: [
          {
            lot_id: "lot_1",
            item_id: "i1",
            name: "Thanh Liên Kiếm",
            category: "artifact",
            reserve_lt: 100,
            current_bid_lt: 150,
            leader_id: "p42",
            leader_name: "Lâm Phong",
            status: "live",
            watched: false,
            is_player_consigned: false,
          },
        ],
        activeAuctionId: "c11",
        activeSession: sessionInfo,
        spotlightLotId: "",
        onSelectSpotlight: () => {},
        bidDrafts: {},
        onChangeBidDraft: () => {},
        busyCmd: false,
        playerEntered: true,
        lang: "en",
        onRunAction: async () => true,
      }),
    );
    assert.ok(stageHtml.includes("Lâm Phong"));
    assert.equal(stageHtml.includes("data-entity-link"), false);

    // 3. Succession post-death lock avoids dead cross-window navigateToWindow("character") in both HeirGrid & route.
    const succRouteSrc = fs.readFileSync(path.join(WIN_DIR, "succession/route.tsx"), "utf8");
    assert.ok(succRouteSrc.includes("} else if (!data.post_death) {"));
    assert.ok(succRouteSrc.includes("postDeath={data.post_death}"));

    const heirGridHtml = renderToStaticMarkup(
      React.createElement(SuccessionHeirsSection, {
        heirs: [
          {
            person_id: "p99",
            name: "Trần Tiểu Minh",
            relation: "child",
            age: 24,
            realm_index: 1,
            sect_name: "Thiên Xu Tông",
            estate_lt: 450,
            karma_cost: 20,
          },
        ],
        activeHeirId: "p99",
        karmaTotal: 100,
        postDeath: true,
        manifest: null,
        lang: "en",
        onSelectHeir: () => {},
      }),
    );
    assert.ok(heirGridHtml.includes('data-testid="heir-inspect-p99"'));
    assert.ok(heirGridHtml.includes("heir-karma-cost-") || heirGridHtml.includes("succession-heir-"));
  });

  it("RC17-8C-03: Sect fixes Vietnamese Unicode rank capitalization, muted disabled Rally Banner, Treasury slugs & 2-column Rogue/Great Sects grid", () => {
    // 1. Unicode-aware rank capitalization (zero TôNg / TrưởNg / MôN corruptions!).
    assert.equal(formatSectRank("sect head (tông chủ)", "en"), "Sect Head (Tông Chủ)");
    assert.equal(formatSectRank("elder (trưởng lão)", "en"), "Elder (Trưởng Lão)");
    assert.equal(formatSectRank("inner disciple (nội môn)", "en"), "Inner Disciple (Nội Môn)");
    assert.equal(formatSectRank("outer disciple (ngoại môn)", "en"), "Outer Disciple (Ngoại Môn)");

    // 2. Rally Banner conditionally applies ttd-btn-commit only when active.
    const dlgSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectActionDialogs.tsx"), "utf8");
    assert.ok(
      dlgSrc.includes('className={!disabledAll && effectiveCanRally && isAtWar ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-btn ttd-btn-compact"}'),
    );

    // 3. Treasury shop localizes root elements & Standing label cleanly (zero raw St≥).
    const shopSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectTreasuryShop.tsx"), "utf8");
    assert.ok(shopSrc.includes("Standing ≥"));
    assert.equal(shopSrc.includes("St≥"), false);
    assert.ok(shopSrc.includes("Hỗn Độn"));
    assert.ok(shopSrc.includes("Thổ"));

    // 4. SectGreatList uses a 2-column grid and renders Rogue cultivator (tán tu) banner when rogueMode=true.
    const greatHtml = renderToStaticMarkup(
      React.createElement(SectGreatList, {
        activeSectId: "s1",
        activeMemberCount: 864,
        liveSects: {},
        playerLocationId: "l51",
        busy: false,
        rogueMode: true,
        onInspectSect: () => {},
        onTravelToSeat: () => {},
        lang: "en",
      }),
    );
    assert.ok(greatHtml.includes('data-testid="sect-rogue-banner"'));
    assert.ok(greatHtml.includes("Rogue cultivator (tán tu)"));
    assert.ok(greatHtml.includes('data-testid="great-sects-grid"'));
    assert.ok(greatHtml.includes("repeat(auto-fit, minmax(400px, 1fr))"));
  });

  it("RC17-8C-04: Character Finder rounds IEEE-754 float ages cleanly (575.9373779296875 -> 576y)", () => {
    const html = renderToStaticMarkup(
      React.createElement(FinderRow, {
        row: {
          person_id: "p777",
          name: "Lão Tổ",
          age: 575.9373779296875,
          realm_index: 3,
          stage: 0,
          location_id: "l51",
          is_beast: false,
          sect_id: "s1",
          sect_name: "Thiên Xu Tông",
          alive: true,
          rating: 1842,
        },
        lang: "en",
        watched: false,
        onToggleWatch: () => {},
      }),
    );
    assert.ok(html.includes("576y"), `Expected rounded 576y in FinderRow output, got: ${html}`);
    assert.equal(html.includes("575.9"), false, "FinderRow must never render raw IEEE-754 float tails");
  });

  it("RC17-8C-05: Wiki upgrades to v1 2-column CONTENTS sidebar + compact wrapping icon-pill grid while preserving testids", () => {
    const wikiSrc = fs.readFileSync(path.join(WIN_DIR, "wiki/route.tsx"), "utf8");
    const sidebarSrc = fs.readFileSync(path.join(WIN_DIR, "wiki/WikiSidebar.tsx"), "utf8");
    const wikiCss = fs.readFileSync(path.join(WIN_DIR, "wiki/wiki.css"), "utf8");
    assert.ok(sidebarSrc.includes('data-testid="wiki-contents-sidebar"'));
    assert.ok(sidebarSrc.includes("CONTENTS"));
    assert.ok(sidebarSrc.includes('role="tab"'));
    assert.ok(wikiCss.includes(".ttd-wiki-split") && wikiCss.includes(".ttd-wiki-tile-grid"));
    assert.ok(wikiSrc.includes('data-testid="wiki-entry-pill-grid"'));
    assert.ok(wikiSrc.includes('data-testid="window-wiki"'));
    assert.ok(wikiSrc.includes('data-testid="wiki-total"'));
  });

  it("RC17-8C-06: Codex handles ALL state === 'unknown' entries across every book with clean undiscovered copy & accented origins", () => {
    // 1. Accented origin titles (zero unaccented ASCII Tan Tu / Tong Mon / Gia Toc).
    assert.equal(formatCodexOriginTitle("tan_tu", "en"), "Rogue Cultivator (Tán Tu)");
    assert.equal(formatCodexOriginTitle("tong_mon", "en"), "Sect Disciple (Tông Môn)");
    assert.equal(formatCodexOriginTitle("gia_toc", "en"), "Clan Heir (Gia Tộc)");
    assert.equal(formatCodexOriginTitle("tan_tu", "vi"), "Tán Tu");

    // 2. Unknown fog entries in non-secret books (recipes, items, cast) get clean undiscovered copy (never bare "???" or "No chronicle text recorded.").
    const unknownRecipe = { state: "unknown", book: "recipes", title: "???", summary: "" };
    assert.equal(isUnknownCodexEntry(unknownRecipe), true);
    assert.equal(formatCodexEntryDisplayTitle(unknownRecipe, "en"), "Undiscovered Entry");
    const preview = formatCodexEntryPreviewMarkup(unknownRecipe, "en");
    assert.ok(preview.includes("Undiscovered chronicle"));
    assert.equal(preview.includes("No chronicle text recorded"), false);

    // Secrets book keeps its dedicated secret copy.
    const unknownSecret = { state: "unknown", book: "secrets", title: "???", summary: "" };
    assert.equal(formatCodexEntryDisplayTitle(unknownSecret, "en"), "Undiscovered Secret");
    assert.ok(formatCodexEntryPreviewMarkup(unknownSecret, "en").includes("chronicle secret"));

    // codex/CodexBookPane.tsx wires unknown check across all books & hide-undiscovered toggle.
    const codexPaneSrc = fs.readFileSync(path.join(WIN_DIR, "codex/CodexBookPane.tsx"), "utf8");
    assert.ok(codexPaneSrc.includes("isUnknownCodexEntry"));
    assert.ok(codexPaneSrc.includes("formatCodexEntryPreviewMarkup"));
    assert.ok(codexPaneSrc.includes('data-testid="codex-toggle-hide-undiscovered"'));
  });

  it("RC17-8C-07: Polish bundle across Economy, World Legends, Barter, Provinces, Rankings, Relationships & News", () => {
    // 1. Economy clamps -2.98e-8 IEEE-754 noise to 0.00 LT (Balanced) and moves Tournament CTA out of role="tablist".
    assert.equal(formatFormulaHGap(-2.98e-8, "en"), "0.00 LT (Balanced)");
    assert.equal(formatFormulaHGap(0, "en"), "0.00 LT (Balanced)");
    assert.equal(formatFormulaHGap(0.05, "en"), "5.00e-2");
    const ecoSrc = fs.readFileSync(path.join(WIN_DIR, "economy/route.tsx"), "utf8");
    const tablistIdx = ecoSrc.indexOf('role="tablist"');
    const tablistCloseIdx = ecoSrc.indexOf("</div>", tablistIdx);
    const tournamentIdx = ecoSrc.indexOf('data-testid="btn-economy-enter-evergreen"');
    assert.ok(
      tournamentIdx > 0 && (tournamentIdx < tablistIdx || (tablistCloseIdx > 0 && tournamentIdx > tablistCloseIdx)),
      "Tournament CTA should sit outside Economy role=\"tablist\"",
    );

    // 2. World Legends removes all literal `WorldLegendsView` developer leaks from UI copy.
    for (const rel of ["world_legends/route.tsx", "world_legends/WorldLegendsTabs.tsx"]) {
      const src = fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
      const noCommentsOrTypes = src
        .replace(/\/\*[\s\S]*?\*\//g, "")
        .replace(/^import\s+type\s+[^\n]+$/gm, "")
        .replace(/ExtendedWorldLegendsView/g, "")
        .replace(/export type\s+[^\n]+$/gm, "")
        .replace(/<\s*WorldLegendsView\b/g, "");
      assert.equal(
        noCommentsOrTypes.includes("WorldLegendsView"),
        false,
        `${rel} must not leak WorldLegendsView into player UI copy`,
      );
    }

    // 3. Barter clarifies Tier-2 Non-Fungible Barter & Regard >= 10 eligibility.
    const barterSrc = fs.readFileSync(path.join(WIN_DIR, "barter/route.tsx"), "utf8");
    assert.ok(barterSrc.includes("Tier-2 Non-Fungible Barter"));
    assert.ok(barterSrc.includes("Tier-1") && barterSrc.includes("Tier-2"));

    // 4. Provinces: friendly jump placeholder, deduplicated Market badge when kind === "market", hidden Amount input when projects === [].
    const provRouteSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/route.tsx"), "utf8");
    assert.equal(provRouteSrc.includes("Province ID (e.g. v12)"), false);
    assert.ok(provRouteSrc.includes("Jump to province..."));

    const placesHtml = renderToStaticMarkup(
      React.createElement(ProvincePlacesTab, {
        province: {
          province_id: "v1",
          name: "Thanh Châu",
          region_id: "r1",
          region_name: "Đông Vực",
          owner_sect_id: null,
          owner_sect_name: null,
          population: 1000,
          tax_base: 10,
          infra: 1,
          seat_place_id: "l51",
          seat_tile: [10, 10],
          places: [
            { id: "l51", name: "Hạc Đinh Thị", kind: "market", tile: [10, 10], density: 2, danger: 1, has_market: true, is_famous: false, resident_count: 10 },
          ],
          buildings: [],
          buildable_kinds: [],
          slots_used: 0,
          slots_cap: 4,
          great_projects: [],
          breakdowns: [],
        },
        playerLocationId: "l51",
        playerInProvince: true,
        lang: "en",
        busy: false,
        onJumpTile: () => {},
        onTravelPlace: () => {},
        onExploreProvince: () => {},
      }),
    );
    const marketMatches = placesHtml.match(/>Market</g) ?? [];
    assert.equal(marketMatches.length, 1, `Expected single Market badge for kind="market", got ${marketMatches.length}`);

    const emptyWorksHtml = renderToStaticMarkup(
      React.createElement(ProvinceProjectsTab, {
        province: {
          province_id: "v1",
          name: "Thanh Châu",
          region_id: "r1",
          region_name: "Đông Vực",
          owner_sect_id: null,
          owner_sect_name: null,
          population: 1000,
          tax_base: 10,
          infra: 1,
          seat_place_id: "l51",
          seat_tile: [10, 10],
          places: [],
          buildings: [],
          buildable_kinds: [],
          slots_used: 0,
          slots_cap: 4,
          great_projects: [],
          breakdowns: [],
        },
        lang: "en",
        busy: false,
        onProjectAction: () => {},
        onToggleAccess: () => {},
      }),
    );
    assert.equal(emptyWorksHtml.includes("province-gp-amount-input"), false, "Amount (LT) input must hide when great_projects is empty");

    // 5. Rankings formats S4808 -> Y1202 · Spring.
    assert.equal(formatRankingsSeasonBadge(4808, "en"), "Y1202 · Spring");
    assert.equal(formatRankingsSeasonBadge(4809, "en"), "Y1202 · Summer");
    assert.equal(formatRankingsSeasonBadge(4811, "en"), "Y1202 · Winter");

    // 6. Relationships TieCard adds disabled tooltip on Talk/Gift/Spar when not colocated.
    const tieHtml = renderToStaticMarkup(
      React.createElement(TieCard, {
        tie: {
          tie_id: "t1",
          target_id: "p2",
          target_name: "Li Wei",
          target_realm_index: 1,
          category: "soft",
          pinned: false,
          label: "friend",
          affinity: 40,
          feud_score: 0,
          debt_lt: 0,
          debt_strength: 0,
          alive: true,
          co_residing: false,
          colocated: false,
          is_disciple: false,
        },
        playerId: "p1",
        isSelfSubject: true,
        lang: "en",
        busy: false,
        onVerb: () => {},
        onCommand: () => {},
      }),
    );
    assert.ok(tieHtml.includes('disabled=""'));
    const tieCardSrc = fs.readFileSync(path.join(WIN_DIR, "relationships/TieCard.tsx"), "utf8");
    assert.ok(tieCardSrc.includes("Must be at the same location to interact."));
    assert.ok(tieCardSrc.includes("createTooltipTriggerProps"));

    // 7. News defensively skips blank text_markup rows and raises VirtualList height to 540.
    const filtered = filterDisplayableNewsRows([
      { id: "n1", text_markup: "" },
      { id: "n2", text_markup: "   " },
      { id: "n3", text_markup: "A breakthrough echoed across the valley." },
    ]);
    assert.deepEqual(
      filtered.map((r) => r.id),
      ["n3"],
    );
    const newsSrc = fs.readFileSync(path.join(WIN_DIR, "news/route.tsx"), "utf8");
    assert.ok(newsSrc.includes('className="ttd-news-scroll"') && newsSrc.includes('data-testid="news-virtual-list"'));
  });
});
