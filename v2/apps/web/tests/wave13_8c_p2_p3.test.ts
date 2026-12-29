/**
 * Wave 13 Sub-Lane `8C` P2 + P3 verification suite (`RC608-P2-33..41`, `RC608-P3-13..17`).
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
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");

const helpersUrl: string = pathToFileURL(path.join(WEB_ROOT, "scripts/smoke_3browser_helpers.mjs")).href;
const { buildBlockerResolution } = (await import(helpersUrl)) as {
  readonly buildBlockerResolution: (reply: {
    readonly payload: Readonly<Record<string, unknown>>;
  }) => unknown;
};

describe("Wave 13 8C P2/P3 regressions", () => {
  it("RC608-P2-38: resolves glimpse_waiting & tribulation_reward_waiting and logs requestfailed", () => {
    const glimpse = buildBlockerResolution({
      payload: { kind: "way_glimpse", way_id: "kiem", offers: [{ way_id: "kiem" }] },
    });
    assert.deepEqual(glimpse, {
      kind: "command",
      command: { kind: "way_glimpse", slot_index: 0 },
      locale: "en",
    });

    const trib = buildBlockerResolution({
      payload: { kind: "tribulation_reward_waiting", rewards: [{ reward_id: "rew_1" }] },
    });
    assert.deepEqual(trib, {
      kind: "command",
      command: { kind: "choose_tribulation_reward", reward_id: "rew_1" },
      locale: "en",
    });

    const runnerSrc = fs.readFileSync(path.join(WEB_ROOT, "scripts/smoke_3browser_runner.mjs"), "utf8");
    const helpersSrc = fs.readFileSync(path.join(WEB_ROOT, "scripts/smoke_3browser_helpers.mjs"), "utf8");
    assert.ok(runnerSrc.includes('page.on("requestfailed"'));
    assert.ok(helpersSrc.includes("parsed?.db?.tables?.people ?? parsed?.people"));
  });

  it("RC608-P2-33, P2-40: world_legends holder routing & sect Thiên Xu key filtering", () => {
    const legendsSrc = fs.readFileSync(path.join(WIN_DIR, "world_legends/WorldLegendsTabs.tsx"), "utf8");
    assert.ok(legendsSrc.includes("resolveLegendHolderTarget"));
    assert.ok(!legendsSrc.includes("rel.holder_id!"));
    assert.ok(!legendsSrc.includes("ExtendedLegendPersonDto"));
    assert.ok(legendsSrc.includes("legends-immortals-sample-note"));

    const sectDlgSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectActionDialogs.tsx"), "utf8");
    assert.ok(sectDlgSrc.includes('if (key === "thien_xu") return false;'));
    assert.ok(sectDlgSrc.includes('else if (rel.sect_id === "s1")'));
    assert.ok(sectDlgSrc.includes("!resolvedExpelled"));
  });

  it("RC608-P2-34, P2-35, P2-36, P2-37, P2-39, P2-41: targeted invariants", () => {
    const marketHelpers = fs.readFileSync(path.join(WIN_DIR, "market/market_helpers.ts"), "utf8");
    assert.ok(marketHelpers.includes("Math.trunc(a.grade)") && marketHelpers.includes("Math.trunc(lot.rarity ?? lot.grade)"));

    const wikiHelpers = fs.readFileSync(path.join(WIN_DIR, "wiki/wiki_helpers.ts"), "utf8");
    const wikiRoute = fs.readFileSync(path.join(WIN_DIR, "wiki/route.tsx"), "utf8");
    assert.ok(wikiHelpers.includes("normalizeWikiSubject"));
    assert.ok(wikiHelpers.includes('prefix === "artifact_base"'));
    assert.ok(wikiRoute.includes("buildWikiGrandTotalCacheKey(worldResetEpoch, lang)"));

    const provWorks = fs.readFileSync(path.join(WIN_DIR, "provinces/ProvinceWorksTab.tsx"), "utf8");
    const provRoute = fs.readFileSync(path.join(WIN_DIR, "provinces/route.tsx"), "utf8");
    assert.ok(!provWorks.includes("Math.min(effectiveAmt, 50)"));
    assert.ok(provRoute.includes("resolveProvinceTargetId") && provRoute.includes("resolvedProvinceId.length > 0"));

    const questCards = fs.readFileSync(path.join(WIN_DIR, "quests/QuestCards.tsx"), "utf8");
    const questRoute = fs.readFileSync(path.join(WIN_DIR, "quests/route.tsx"), "utf8");
    assert.ok(questCards.includes("<RichMarkupText markup={quest.objective} />"));
    assert.ok(questCards.includes("/^(?:s|l|v)\\d+$/i.test"));
    assert.ok(questRoute.includes("busyKey !== null"));

    const aucRoute = fs.readFileSync(path.join(WIN_DIR, "auction/route.tsx"), "utf8");
    const mktRoute = fs.readFileSync(path.join(WIN_DIR, "market/route.tsx"), "utf8");
    const succInv = fs.readFileSync(path.join(WIN_DIR, "succession/use_succession_inventory.ts"), "utf8");
    assert.ok(aucRoute.includes("invQuery.data?.items.length, lang, revision]"));
    assert.ok(mktRoute.includes("invQuery.data?.items.length ?? 0") && mktRoute.includes("revision,"));
    assert.ok(succInv.includes("[total, firstLen, lang, revision]"));

    const ecoTabs = fs.readFileSync(path.join(WIN_DIR, "economy/EconomyArbitrageAuctionsTabs.tsx"), "utf8");
    assert.ok(ecoTabs.includes("economy-auctions-loading"));
    assert.ok(ecoTabs.includes("economy-auctions-error"));
  });

  it("RC608-P3-13..17: economy, codex, rankings, market, news, auction cleanups", () => {
    const ecoRoute = fs.readFileSync(path.join(WIN_DIR, "economy/route.tsx"), "utf8");
    const ecoTabs = fs.readFileSync(path.join(WIN_DIR, "economy/EconomySubTabs.tsx"), "utf8");
    assert.ok(ecoRoute.includes("buckets.playerSharePct") && ecoRoute.includes("s.w > 0 ? ("));
    assert.ok(ecoTabs.includes('navigateToWindow("market", localMarketId ?? "", id)'));

    const codexTabs = fs.readFileSync(path.join(WIN_DIR, "codex/CodexTabs.tsx"), "utf8");
    assert.ok(codexTabs.includes("rawList.length > catalogTotal"));

    const rankRoute = fs.readFileSync(path.join(WIN_DIR, "rankings/route.tsx"), "utf8");
    assert.ok(rankRoute.includes("ExtendedRankingRowDto") && rankRoute.includes('from "./rankings_helpers.js"'));
    assert.ok(rankRoute.includes('delta === null ? uiText(lang, "new"') && rankRoute.includes(': "="'));

    const mktNet = fs.readFileSync(path.join(WIN_DIR, "market/MarketNetworkTabs.tsx"), "utf8");
    const mktRoute = fs.readFileSync(path.join(WIN_DIR, "market/route.tsx"), "utf8");
    assert.ok(mktNet.includes("formatSeason("));
    assert.ok(mktNet.includes("resolveItemIcon(/^(?:i\\d+|lot_)/i.test(lot.item_id.trim()) ? lot.name : lot.item_id, lot.kind)"));
    assert.ok(!mktRoute.includes("fold(folded)"));

    const newsHelpers = fs.readFileSync(path.join(WIN_DIR, "news/news_helpers.ts"), "utf8");
    const newsRoute = fs.readFileSync(path.join(WIN_DIR, "news/route.tsx"), "utf8");
    const aucRoute = fs.readFileSync(path.join(WIN_DIR, "auction/route.tsx"), "utf8");
    assert.ok(!newsHelpers.includes("matchesNewsSubCategory"));
    assert.ok(newsRoute.includes('fontSize: "var(--ttd-text-xs)"'));
    assert.ok(!aucRoute.includes("if (winBurst && sfxCue !== undefined)"));
  });
});
