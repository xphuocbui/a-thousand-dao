/**
 * Wave 20 Stage S1 (`vc-11-econ-auction-wiki`) parity contract test (`V13` + `V14`):
 * - Economy defaults to `Trade Goods`, zero stretched banner, 1×4 KPI strip, backgroundless cutouts
 * - Auction wraps in `<FullScreenParchmentShell columnWidth={1200}>`, zero `event_market` banner,
 *   `<= 1` `.ttd-btn-gold` Commit CTA, zero `.ttd-btn-commit` red buttons, split Live Floor
 * - Wiki restores `270px` dark-chocolate sidebar with `(N)` counts, 8-tab chapter strip,
 *   full-width search input, `44px` sockets (`38×38` art), v1 art maps & priority sort, rich detail plaque
 * - Strict hygiene: `<= 600` LOC, strict LF (`0` CR), zero raw `#hex` in `.ts`/`.tsx`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const TSX_STUBS: Readonly<Record<string, string>> = {
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function hoverWindowTooltip() {} export function leaveWindowTooltip() {}",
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");

const {
  ECONOMY_ACCESS_ICON,
  ECONOMY_CLASS_ICON_BY_CAT,
  ECONOMY_MARKET_ICON,
  ECONOMY_SPECIALTY_ICON,
  ECONOMY_TABS,
  formatEconomyDynamicTitle,
} = await import("../src/ui/windows/economy/economy_helpers.js");

const {
  V1_GUIDE_ART_PATHS,
  V1_TERM_ART_PATHS,
  WIKI_CHAPTER_TABS,
  WIKI_TERMS_PRIORITY_ORDER,
} = await import("../src/ui/windows/wiki/wiki_art_maps.js");

const {
  WIKI_TABS,
  resolveWikiEntryIcon,
  sortTermsByV1Priority,
} = await import("../src/ui/windows/wiki/wiki_helpers.js");

function assetDiskPath(url: string): string {
  return path.join(REPO_ROOT, url.replace(/^\//, ""));
}

const LANE_FILES: readonly string[] = [
  "economy/economy_helpers.ts",
  "economy/EconomyKpiStrip.tsx",
  "economy/EconomyGoodDossier.tsx",
  "economy/EconomyGoodsLedger.tsx",
  "economy/EconomySubTabs.tsx",
  "economy/route.tsx",
  "auction/auction_helpers.ts",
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

describe("Wave 20 VC-11 — Economy, Auction House & Wiki visual clone parity", () => {
  it("enforces Economy v1 Trade Goods default, zero banner render, 1×4 bronze KPI strip & backgroundless cutouts", () => {
    const ecoRoute = fs.readFileSync(path.join(WIN_DIR, "economy/route.tsx"), "utf8");
    const ecoKpi = fs.readFileSync(path.join(WIN_DIR, "economy/EconomyKpiStrip.tsx"), "utf8");
    const ecoLedger = fs.readFileSync(path.join(WIN_DIR, "economy/EconomyGoodsLedger.tsx"), "utf8");
    const ecoDossier = fs.readFileSync(path.join(WIN_DIR, "economy/EconomyGoodDossier.tsx"), "utf8");

    assert.ok(ecoRoute.includes('useState<EconomyTabId>("goods")'), "Economy must default to Trade Goods tab");
    assert.ok(!ecoRoute.includes("ECONOMY_BANNER_URL"), "Economy must NOT render stretched observer_economy_header banner");
    assert.ok(ecoRoute.includes("useWindowDynamicTitle("), "Economy must push dynamic header title");
    assert.ok(ecoRoute.includes("ttd-v1-tab"), "Economy must use dark rosewood .ttd-v1-tab strip");
    assert.ok(ecoKpi.includes("repeat(4, minmax(0, 1fr))"), "Economy KPI strip must be 1×4 row");
    assert.ok(ecoLedger.includes('background: "transparent"'), "Trade goods 32px cutouts must be backgroundless");
    assert.ok(ecoDossier.includes("width={64}") && ecoDossier.includes('background: "transparent"'), "Dossier 64px cutout must be backgroundless");
    assert.equal(ECONOMY_TABS.length, 8);
    assert.equal(formatEconomyDynamicTitle("goods", "en", 1200), "World Economy · Trade Goods · Year 1200");

    for (const url of [
      ECONOMY_MARKET_ICON,
      ECONOMY_SPECIALTY_ICON,
      ECONOMY_ACCESS_ICON,
      ...Object.values(ECONOMY_CLASS_ICON_BY_CAT),
    ]) {
      assert.ok(fs.existsSync(assetDiskPath(url)), `Economy icon missing on disk: ${url}`);
    }
  });

  it("enforces Auction FullScreenParchmentShell(1200), zero event_market banner, <= 1 gold CTA & zero cinnabar buttons", () => {
    const aucRoute = fs.readFileSync(path.join(WIN_DIR, "auction/route.tsx"), "utf8");
    const aucFloor = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLiveFloor.tsx"), "utf8");
    const aucStage = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLiveStage.tsx"), "utf8");
    const aucManifest = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLotsManifest.tsx"), "utf8");

    assert.ok(aucRoute.includes("FullScreenParchmentShell") && aucRoute.includes("columnWidth={1200}"));
    assert.ok(!aucRoute.includes("bannerId="), "Auction must NOT pass stretched event_market bannerId");
    assert.ok(aucFloor.includes("width: 96, height: 96"), "Current Lot socket must be 96×96");
    assert.ok(aucFloor.includes("Rival Bidders"), "Auction floor must include Rival Bidders pane");
    assert.ok(!aucManifest.includes("auction_jump_bid") && !aucManifest.includes("auction_proxy_bid"), "Manifest must not repeat per-row bid buttons");

    let goldCount = 0;
    let commitRedCount = 0;
    for (const rel of [
      "auction/route.tsx",
      "auction/AuctionMetaBar.tsx",
      "auction/AuctionLiveBanner.tsx",
      "auction/AuctionLiveFloor.tsx",
      "auction/AuctionBidConsole.tsx",
      "auction/AuctionLotsManifest.tsx",
      "auction/AuctionLiveStage.tsx",
      "auction/AuctionConsignBar.tsx",
    ]) {
      const src = fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
      goldCount += (src.match(/className="ttd-btn-gold"/g) ?? []).length;
      commitRedCount += (src.match(/ttd-btn-commit/g) ?? []).length;
    }
    assert.equal(goldCount, 1, "Auction must have exactly 1 antique-gold .ttd-btn-gold primary CTA");
    assert.equal(commitRedCount, 0, "Auction must have 0 cinnabar .ttd-btn-commit red buttons");
    assert.ok(aucStage.includes('className="ttd-btn-gold"'));
  });

  it("enforces Wiki 270px dark sidebar, 8 chapter tabs, full-width search, 44px sockets, v1 art maps & priority sort", () => {
    const wikiCss = fs.readFileSync(path.join(WIN_DIR, "wiki/wiki.css"), "utf8");
    const wikiRoute = fs.readFileSync(path.join(WIN_DIR, "wiki/route.tsx"), "utf8");
    const wikiSidebar = fs.readFileSync(path.join(WIN_DIR, "wiki/WikiSidebar.tsx"), "utf8");
    const wikiDetail = fs.readFileSync(path.join(WIN_DIR, "wiki/WikiEntryDetail.tsx"), "utf8");

    assert.equal(WIKI_TABS.length, 13);
    assert.equal(WIKI_CHAPTER_TABS.length, 8);
    assert.equal(WIKI_TERMS_PRIORITY_ORDER.length, 11);

    assert.ok(wikiCss.includes("grid-template-columns: 270px minmax(0, 1fr)"));
    assert.ok(wikiCss.includes("flex: 1 1 auto;") && wikiCss.includes(".ttd-wiki-search-input"));
    assert.ok(wikiCss.includes("#24160f") && wikiCss.includes("#4d301c") && wikiCss.includes("#e8c166"));
    assert.ok(wikiCss.includes("#24150e") && wikiCss.includes("#1b4332"));
    assert.ok(wikiCss.includes("opacity: 0.05;"));
    assert.ok(wikiRoute.includes("wikiIconSocketStyle(44)") && wikiRoute.includes("width={38}"));
    assert.ok(wikiRoute.includes("<WikiChapterTabs") && wikiRoute.includes("<WikiSidebar") && wikiRoute.includes("<WindowHostFooter>"));
    assert.ok(
      wikiRoute.includes('new Set(["getting_started", "index"])') &&
        wikiRoute.includes("export function isWikiIndexSubject(") &&
        wikiRoute.includes("!isWikiIndexSubject(rawSubject)"),
      "Wiki F1 landing subjects 'getting_started' and 'index' must open the TERMS index grid",
    );
    assert.ok(wikiSidebar.includes("formatNum(count, 0)"));
    assert.ok(wikiDetail.includes("width={96}") && wikiDetail.includes("ttd-wiki-hero-corner") && wikiDetail.includes("ttd-wiki-cat-seal"));

    for (const url of [
      ...Object.values(V1_TERM_ART_PATHS),
      ...Object.values(V1_GUIDE_ART_PATHS),
      ...WIKI_CHAPTER_TABS.map((t) => t.icon),
    ]) {
      assert.ok(fs.existsSync(assetDiskPath(url)), `Wiki art map icon missing on disk: ${url}`);
    }

    assert.equal(
      resolveWikiEntryIcon({ slug: "glossary/dao_do", category: "glossary", title: "Dao Do", body_markup: "" }, "terms"),
      "/assets/icons/ui/win_dao_do.png",
    );
    assert.equal(
      resolveWikiEntryIcon({ slug: "guide/artifact_refining", category: "guide", title: "Refining", body_markup: "" }, "guides"),
      "/assets/icons/buildings/artifact_forge.png",
    );

    const sorted = sortTermsByV1Priority([
      { slug: "glossary/zzz_other", category: "glossary", title: "Other", body_markup: "" },
      { slug: "glossary/linh_khi", category: "glossary", title: "Qi", body_markup: "" },
      { slug: "glossary/linh_thach", category: "glossary", title: "Stones", body_markup: "" },
    ]);
    assert.deepEqual(
      sorted.map((e) => e.slug),
      ["glossary/linh_thach", "glossary/linh_khi", "glossary/zzz_other"],
    );
  });

  it("satisfies <= 600 LOC, strict LF (0 CR), and zero raw #hex across all VC-11 TS/TSX files", () => {
    const rawHexRe = /#[0-9a-fA-F]{3,8}\b/;
    for (const rel of LANE_FILES) {
      const fullPath = path.join(WIN_DIR, rel);
      const raw = fs.readFileSync(fullPath, "utf8");
      const crCount = (raw.match(/\r/g) ?? []).length;
      const lineCount = raw.split("\n").length - (raw.endsWith("\n") ? 1 : 0);
      assert.equal(crCount, 0, `${rel} must use strict LF (found ${crCount} CR)`);
      assert.ok(lineCount <= 600, `${rel} exceeds 600 LOC ceiling (${lineCount} lines)`);
      if (rel.endsWith(".ts") || rel.endsWith(".tsx")) {
        assert.equal(rawHexRe.test(raw), false, `${rel} must contain zero raw #hex literals`);
        assert.equal(/\bas any\b/.test(raw), false, `${rel} must contain zero 'as any'`);
        assert.equal(/from\s+["']three["']/.test(raw), false, `${rel} must not import 'three'`);
      }
    }
  });
});
