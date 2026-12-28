/**
 * Wave 21 Stage S3 (`w21-11-econ-auction-wiki`) regression suite covering all 11 P0/P1/P2 fixes:
 * - W21-11-01: Economy multi-market quote aggregation, icon warm/fallback, active quick filters, zero dev-leak copy
 * - W21-11-02: Auction opening bid reserve floor (never 30 LT all-in below 1,847 LT reserve) & active-leader all-in
 * - W21-11-03: Wiki static count cache key omits turn `revision`, loading skeletons, `data-wiki-ready`
 * - W21-11-04: AuctionLiveBanner inline `Enter Session`, non-button Open pill, zero dev-leaks, `Fmt: 1,000`
 * - W21-11-05: Wiki `stripMarkup` unwraps `[[key|shown]]`, `partitionWikiBody` deduplicates facts, safe tooltip truncation
 * - W21-11-06: Wiki exposes all 13 categories via `More ▾` & `Artifacts`/`Traits` sub-category filter chips
 * - W21-11-07: Wiki pushes card/tab/index navigation onto `WindowHost` Back/Forward history
 * - W21-11-08: Economy non-letterboxed SVGs (`viewBox="0 0 780 ..."`), multi-bucket Conservation bar, `Crafts` filter
 * - W21-11-09: Zero raw `☆` / `✓` / `✦` in `auction/`, `<InlineSymbol>`, duplicate lot disambiguation & tooltips
 * - W21-11-10: Wiki CJK wrap rules (`word-break: keep-all`), unified 60px card height & parenthetical nowrap
 * - W21-11-11: Economy KPI `"Markets · Sects"`, `"Sealed"` moved off `"Your Market"`, per-good regional table
 * - Strict hygiene: `<= 600` LOC, strict LF (`0` CR), zero raw `#hex`, zero `as any`, zero `rgb()`/`hsl()`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const TSX_STUBS: Readonly<Record<string, string>> = {
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function hoverWindowTooltip() {} export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {} export function useActiveWindowTooltipRootKey() { return null; }",
  "EntityLink.tsx":
    "export function EntityLink() { return null; } export function RichMarkupText() { return null; }",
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
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith(".tsx")) {
      const base = path.basename(fileURLToPath(url));
      const stub = TSX_STUBS[base];
      if (stub !== undefined) {
        return { format: "module", source: stub, shortCircuit: true };
      }
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");

const { computeEffectiveAuctionMinBid, sanitizeAuctionBidAmount } = await import(
  "../src/ui/windows/auction/auction_logic.js"
);
const { computeConservationBuckets, isCraftTradeGood } = await import(
  "../src/ui/windows/economy/economy_helpers.js"
);
const { WIKI_CHAPTER_TABS, WIKI_MORE_CHAPTER_TABS } = await import(
  "../src/ui/windows/wiki/wiki_art_maps.js"
);
const {
  ARTIFACT_SUB_FILTERS,
  TRAIT_SUB_FILTERS,
  WIKI_TABS,
  classifyArtifactSubFilter,
  classifyTraitSubFilter,
} = await import("../src/ui/windows/wiki/wiki_helpers.js");
const { stripMarkup } = await import("../src/l10n/markup.js");

const LANE_FILES: readonly string[] = [
  "economy/economy_helpers.ts",
  "economy/EconomyKpiStrip.tsx",
  "economy/EconomyGoodDossier.tsx",
  "economy/EconomyGoodsLedger.tsx",
  "economy/EconomySubTabs.tsx",
  "economy/route.tsx",
  "auction/auction_helpers.ts",
  "auction/auction_logic.ts",
  "auction/AuctionMetaBar.tsx",
  "auction/AuctionLiveBanner.tsx",
  "auction/AuctionLiveFloor.tsx",
  "auction/AuctionBidConsole.tsx",
  "auction/AuctionLotsManifest.tsx",
  "auction/AuctionLiveStage.tsx",
  "auction/AuctionConsignBar.tsx",
  "auction/route.tsx",
  "wiki/wiki.css",
  "wiki/wiki_art_maps.ts",
  "wiki/use_wiki_counts.ts",
  "wiki/WikiChapterTabs.tsx",
  "wiki/WikiSidebar.tsx",
  "wiki/WikiEntryDetail.tsx",
  "wiki/wiki_helpers.ts",
  "wiki/route.tsx",
];

function readWin(rel: string): string {
  return fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
}

describe("Wave 21 w21-11 — Economy, Auction & Wiki P0/P1/P2 Polish", () => {
  it("W21-11-02: enforces reserve floor on opening bids and allows active-leader all-in bids", () => {
    assert.equal(computeEffectiveAuctionMinBid(1847, 0, 30, 1847, false), 1847);
    assert.equal(sanitizeAuctionBidAmount("30", 1847, 0, 30, 1847, false), 1847);
    assert.equal(computeEffectiveAuctionMinBid(105, 90, 95, 50, true), 95);
    assert.equal(sanitizeAuctionBidAmount("95", 105, 90, 95, 50, true), 95);
    assert.equal(computeEffectiveAuctionMinBid(105, 90, 200, 50, true), 105);
    assert.equal(computeEffectiveAuctionMinBid(105, 0, 95, 50, true), 105);

    const consoleSrc = readWin("auction/AuctionBidConsole.tsx");
    assert.ok(consoleSrc.includes("Opening Reserve:"), "current_bid_lt === 0 must be labeled Opening Reserve");
    assert.ok(consoleSrc.includes("reserve"), "unaffordable opening bids must surface reserve message");
  });

  it("W21-11-04 & W21-11-09: Auction banner CTA, zero dev-leaks, zero raw unicode glyphs & lot disambiguation", () => {
    const bannerSrc = readWin("auction/AuctionLiveBanner.tsx");
    const metaSrc = readWin("auction/AuctionMetaBar.tsx");
    const floorSrc = readWin("auction/AuctionLiveFloor.tsx");
    const manifestSrc = readWin("auction/AuctionLotsManifest.tsx");

    assert.ok(bannerSrc.includes("Enter Session"), "AuctionLiveBanner must expose inline Enter Session CTA");
    assert.ok(bannerSrc.includes('data-testid="btn-auction-banner-enter"'));
    assert.ok(bannerSrc.includes('pointerEvents: "none"'), "Open status must be a non-button pill badge");
    assert.ok(bannerSrc.includes("createTooltipTriggerProps"), "AuctionLiveBanner must use Rosewood tooltip trigger");
    assert.equal(/\btitle=/.test(bannerSrc), false, "AuctionLiveBanner must have zero native HTML title= attributes");
    assert.ok(bannerSrc.includes("Travel to ${activeSession.place_name} to enter this auction session."));
    assert.ok(bannerSrc.includes("AUCTION_DISABLED_CONTROL_STYLE"));
    const stageSrc = readWin("auction/AuctionLiveStage.tsx");
    const helpersSrc = readWin("auction/auction_helpers.ts");
    assert.ok(helpersSrc.includes("opacity: 0.52"), "Disabled auction floor controls must dim to opacity 0.52");
    assert.ok(stageSrc.includes("AUCTION_DISABLED_CONTROL_STYLE"));
    assert.ok(metaSrc.includes("Fmt: 1,000") && metaSrc.includes("Fmt: Graded"), "Stone toggle must be explicitly labeled");
    assert.ok(manifestSrc.includes("isDupName"), "Duplicate lot names must be disambiguated");
    assert.ok(manifestSrc.includes("createItemCardTooltipTriggerProps"), "Lot rows must wire rich tooltip triggers");
    assert.ok(manifestSrc.includes("InlineSymbol"), "Manifest star toggle must use <InlineSymbol>");
    assert.ok(!floorSrc.includes("not yet emitted"), "Rival bidders pane must not leak DTO message");

    for (const rel of LANE_FILES.filter((f) => f.startsWith("auction/"))) {
      const src = readWin(rel);
      assert.equal(/[☆✓✦]/.test(src), false, `${rel} must contain zero raw ☆ / ✓ / ✦ glyphs`);
      assert.equal(/not yet emitted|not yet stored/i.test(src), false, `${rel} must contain zero dev-leak copy`);
    }
  });

  it("W21-11-01, W21-11-08 & W21-11-11: Economy multi-market aggregation, wide SVGs, buckets, KPI polish & zero dev-leaks", () => {
    const ecoRoute = readWin("economy/route.tsx");
    const ecoKpi = readWin("economy/EconomyKpiStrip.tsx");
    const ecoLedger = readWin("economy/EconomyGoodsLedger.tsx");
    const ecoDossier = readWin("economy/EconomyGoodDossier.tsx");
    const ecoTabs = readWin("economy/EconomySubTabs.tsx");

    assert.ok(ecoRoute.includes("warmImageUrls("), "Economy must warm trade-good PNG cutouts");
    assert.ok(ecoRoute.includes("aggregateMarketQuotes("), "Economy must aggregate quotes across all markets");
    assert.ok(ecoRoute.includes('viewBox="0 0 780 80"'), "Conservation SVG must match 880px container width");
    assert.ok(ecoRoute.includes("viewBox={`0 0 780 ${spreadsSvgH}`}"), "Spreads SVG must match container width");
    assert.ok(ecoTabs.includes("viewBox={`0 0 780 ${svgH}`}"), "Trends SVG must match container width");

    assert.ok(ecoKpi.includes("Markets · ${data.sect_treasury_count} Sects"), "KPI tile must format 'N Markets · M Sects'");
    assert.ok(!ecoKpi.includes("{data.market_count} / {data.sect_treasury_count}"), "Must remove '7 / 50' formatting");
    const supplyIdx = ecoKpi.indexOf('data-testid="economy-total-m"');
    const ledgerNodeIdx = ecoKpi.indexOf("{ledgerStatusNode}");
    const yourMarketIdx = ecoKpi.indexOf('"Your Market"');
    assert.ok(supplyIdx > 0 && ledgerNodeIdx > supplyIdx && ledgerNodeIdx < yourMarketIdx, "Sealed status must live on World Output tile, not Your Market");

    assert.ok(ecoLedger.includes('data-testid="economy-filter-instock"'), "Must expose working In Stock Only filter");
    assert.ok(ecoLedger.includes('data-testid="economy-filter-scarcity"'), "Must expose working High Scarcity filter");
    assert.ok(ecoLedger.includes('data-testid="economy-filter-crafts"'), "Must expose working Crafts filter");
    assert.ok(ecoLedger.includes('data-testid="economy-filter-specialties"'), "Must expose working Specialties Only filter");
    assert.ok(ecoLedger.includes('decoding="sync"') && ecoLedger.includes("onError="), "Trade-good icons must sync-decode with fallback");
    assert.ok(ecoDossier.includes('data-testid="economy-good-regional-table"'), "Dossier must render per-good regional table");
    assert.ok(ecoDossier.includes('decoding="sync"') && ecoDossier.includes("onError="));
    assert.ok(ecoTabs.includes("Live Pool Liquidity Across Active Markets"));
    const ledgerHdrIdx = ecoRoute.indexOf("MoneyLedger Conservation");
    const ledgerHdrEnd = ecoRoute.indexOf("</h3>", ledgerHdrIdx);
    assert.equal(ecoRoute.slice(ledgerHdrIdx, ledgerHdrEnd).includes("Enter Great Sect Tournament"), false, "Tournament button must not sit inside MoneyLedger Conservation header");
    assert.ok(ecoRoute.includes('data-testid="economy-tournament-strip"'));
    assert.ok(ecoRoute.includes('data-testid="economy-tournament-status"'));

    const buckets = computeConservationBuckets(
      1000,
      50,
      [{ treasury_lt: 200 }, { treasury_lt: 100 }],
      [{ pool_balance_lt: 150 }],
    );
    assert.equal(buckets.sectTreasuryLt, 300);
    assert.equal(buckets.marketPoolLt, 150);
    assert.equal(buckets.privateNpcLt, 550);
    assert.equal(buckets.playerLt, 50);
    assert.equal(Math.round(buckets.sectSharePct + buckets.marketSharePct + buckets.privateSharePct + buckets.playerSharePct), 100);
    assert.equal(isCraftTradeGood("herb"), true);
    assert.equal(isCraftTradeGood("ore"), true);
    assert.equal(isCraftTradeGood("beast"), true);
    assert.equal(isCraftTradeGood("special"), false);

    for (const rel of LANE_FILES.filter((f) => f.startsWith("economy/"))) {
      const src = readWin(rel);
      assert.equal(/not yet emitted|not yet stored/i.test(src), false, `${rel} must contain zero dev-leak copy`);
    }
  });

  it("W21-11-03, W21-11-05, W21-11-06, W21-11-07 & W21-11-10: Wiki cache key, markup stripping, 13 chapters, subfilters, history & CJK wrap", () => {
    const wikiRoute = readWin("wiki/route.tsx");
    const wikiDetail = readWin("wiki/WikiEntryDetail.tsx");
    const wikiChapters = readWin("wiki/WikiChapterTabs.tsx");
    const wikiSidebar = readWin("wiki/WikiSidebar.tsx");
    const wikiCss = readWin("wiki/wiki.css");

    // Static cache key omits revision; loading skeletons & readiness flag emitted.
    assert.ok(
      wikiRoute.includes("export function buildWikiGrandTotalCacheKey(worldResetEpoch: number, lang: string): string"),
      "useWikiCounts cache key must omit turn revision",
    );
    assert.ok(wikiRoute.includes('data-wiki-ready={wikiReady ? "true" : "false"}'), "Must emit data-wiki-ready marker");
    assert.ok(wikiRoute.includes('data-testid="wiki-loading-skeletons"'), "Must render loading skeletons");
    assert.ok(wikiSidebar.includes("(…)"), "Sidebar must show ellipsis placeholder while counts load");

    // Markup stripping & safe tooltip truncation (zero raw [[...]] leaks or mid-tag slices).
    assert.equal(stripMarkup("See [[elem_hoa|Fire]] now"), "See Fire now");
    assert.equal(stripMarkup("Link [[dao_do]] end"), "Link dao_do end");
    assert.ok(wikiDetail.includes('from "../../../l10n/markup.js"'), "WikiEntryDetail must reuse fixed stripMarkup()");
    assert.ok(wikiDetail.includes("export function partitionWikiBody("), "Must partition facts out of prose to prevent duplication");
    assert.ok(wikiRoute.includes("buildSafeTooltipPreview(entry.body_markup, 180)"), "Tooltips must truncate after stripping markup");
    assert.ok(!wikiRoute.includes("entry.body_markup.slice("), "Must never slice raw body_markup directly");

    // All 13 categories reachable from chapter strip (8 primary + 5 in More menu).
    assert.equal(WIKI_CHAPTER_TABS.length, 8);
    assert.equal(WIKI_MORE_CHAPTER_TABS.length, 5);
    const allChapterIds = new Set([...WIKI_CHAPTER_TABS, ...WIKI_MORE_CHAPTER_TABS].map((t) => t.id));
    assert.deepEqual(allChapterIds, new Set(WIKI_TABS.map((t) => t.id)));
    assert.ok(wikiChapters.includes('data-testid="wiki-chapter-more"'), "Chapter strip must expose More menu");

    // Sub-category filters for Artifacts & Traits.
    assert.equal(ARTIFACT_SUB_FILTERS.length, 8);
    assert.equal(TRAIT_SUB_FILTERS.length, 7);
    assert.equal(classifyArtifactSubFilter({ slug: "herb/ngung_khi_thao", title: "Grass" }), "herbs");
    assert.equal(classifyArtifactSubFilter({ slug: "item/truc_co_dan", title: "Pill" }), "pills");
    assert.equal(classifyArtifactSubFilter({ slug: "talisman/pha_canh_phu", title: "Talisman" }), "talismans");
    assert.equal(classifyTraitSubFilter({ slug: "trait/alchemist", title: "Alchemist", body_markup: "" }), "craft");
    assert.equal(classifyTraitSubFilter({ slug: "trait/brave", title: "Brave", body_markup: "" }), "combat");
    assert.ok(wikiRoute.includes('data-testid="wiki-subfilter-chips"'));

    // WindowHost Back/Forward history integration.
    assert.ok(wikiRoute.includes('navigateToWindow("wiki", entry.slug, activeTab)'), "Card click must push to WindowHost history");
    assert.ok(wikiRoute.includes('navigateToWindow("wiki", "", tabId)'), "Tab/index click must push to WindowHost history");
    assert.ok(wikiRoute.includes('useResolvedSection("wiki", section)'), "Must sync activeTab from WindowHost section");

    // CJK wrap hygiene & uniform card height + refined TERMS 3-col padding/font-size.
    assert.ok(wikiCss.includes("word-break: keep-all;"));
    assert.ok(wikiCss.includes(".ttd-wiki-paren"));
    assert.ok(wikiCss.includes("height: 60px;"));
    assert.ok(wikiCss.includes("font-size: 13px;"));
    assert.ok(wikiRoute.includes("renderWikiCardTitle(entry.title)"));
    assert.ok(wikiRoute.includes("{1,12}"), "Long bilingual parentheticals must wrap cleanly in <= 2 lines");
    assert.ok(wikiRoute.includes("createTooltipTriggerProps"));
  });

  it("satisfies <= 600 LOC, strict LF (0 CR), zero raw #hex/rgb/hsl, and zero 'as any'", () => {
    const rawColorRe = /#[0-9a-fA-F]{3,8}\b|\brgba?\(|\bhsla?\(/;
    for (const rel of LANE_FILES) {
      const raw = readWin(rel);
      const crCount = (raw.match(/\r/g) ?? []).length;
      const lineCount = raw.split("\n").length - (raw.endsWith("\n") ? 1 : 0);
      assert.equal(crCount, 0, `${rel} must use strict LF (found ${crCount} CR)`);
      assert.ok(lineCount <= 600, `${rel} exceeds 600 LOC ceiling (${lineCount} lines)`);
      if (rel.endsWith(".ts") || rel.endsWith(".tsx")) {
        assert.equal(rawColorRe.test(raw), false, `${rel} must contain zero raw hex/rgb/hsl color literals`);
        assert.equal(/\bas any\b/.test(raw), false, `${rel} must contain zero 'as any'`);
      }
    }
  });
});
