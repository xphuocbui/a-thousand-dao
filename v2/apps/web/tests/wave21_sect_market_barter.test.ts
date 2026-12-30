/**
 * Wave 21 Stage S3 (`w21-10-sect-market-barter`) regression test suite.
 *
 * Covers all 12 items `W21-10-01` .. `W21-10-12` across Sect, Market, and Barter.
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
  "EntityLink.tsx":
    "export function EntityLink({ label }) { return label ?? null; } export function RichMarkupText({ markup }) { return markup ?? null; }",
  "ItemCardView.tsx":
    "export function ItemCardView({ item }) { return item ? 'ITEM_CARD_VIEW:' + item.name : null; }",
  "UncontrolledTextInput.tsx":
    "export function UncontrolledTextInput({ id, placeholder }) { return id + ':' + (placeholder ?? ''); }",
  "VirtualList.tsx": "export function VirtualList() { return null; }",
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
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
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
  classifyBarterTier1Error,
  computeBarterBootCalc,
  formatBarterAccessBadge,
  resolveBarterPartnerTier1Status,
  selectPreferredTier1PartnerId,
} = await import("../src/ui/windows/barter/barter_helpers.js");
const { BarterHeaderBar } = await import("../src/ui/windows/barter/BarterHeaderBar.js");
const { BarterTier1Pane } = await import("../src/ui/windows/barter/BarterFooterBar.js");
const { BarterPartnerPanel } = await import("../src/ui/windows/barter/barter_partner_panel.js");
const {
  buildListingItemCard,
  buildMarketListings,
  computeRetailMarkupBreakdown,
  evaluateMarketDetailBuy,
  evaluateMarketSellLiquidity,
  executeSurplusBatchSell,
  formatPriceDelta,
  isCommonT1SurplusItem,
  orderListingsByCategory,
  sortDefaultMarketListings,
} = await import("../src/ui/windows/market/market_helpers.js");
const { MarketHeaderBar } = await import("../src/ui/windows/market/MarketHeaderBar.js");
const { MARKET_CATEGORY_PILLS, MarketCategoryPills, MarketListPane } = await import(
  "../src/ui/windows/market/MarketListPane.js"
);
const { MarketDetailPane } = await import("../src/ui/windows/market/MarketDetailPane.js");
const { SectRogueView } = await import("../src/ui/windows/sect/SectRogueView.js");
const { GREAT_SECTS_CATALOG } = await import("../src/ui/windows/sect/sect_helpers.js");

function readWin(rel: string): string {
  return fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
}

describe("Wave 21 w21-10 — Barter UX, Tier-1 gating & fairness meter", () => {
  it("mounts BarterPartnerPanel strictly when activeTab === 'tier2' and sets balancePct === 0 when empty", () => {
    const barterRouteSrc = readWin("barter/route.tsx");
    const tier1Idx = barterRouteSrc.indexOf('activeTab === "tier1" ?');
    const elseIdx = barterRouteSrc.indexOf(") : (", tier1Idx);
    const partnerIdx = barterRouteSrc.indexOf("<BarterPartnerPanel", tier1Idx);
    assert.ok(tier1Idx > 0 && elseIdx > tier1Idx && partnerIdx > elseIdx, "BarterPartnerPanel must live inside tier2 branch");
    assert.ok(barterRouteSrc.includes("foldedSearch={foldedSearch}"), "Tier-1 pane receives foldedSearch");

    const emptyCalc = computeBarterBootCalc({
      giveSum: 0,
      takeSum: 0,
      giveCount: 0,
      takeCount: 0,
      playerBalance: 50,
      npcBalance: 20,
      bootDirection: "player",
      rawPlayerBoot: 0,
      rawNpcBoot: 0,
    });
    assert.equal(emptyCalc.totalVolume, 0);
    assert.equal(emptyCalc.balancePct, 0);
  });

  it("renders labeled Fmt toggle, static single-partner plate, and segmented boot direction toggle", () => {
    const sampleData = {
      partner_id: "p2",
      partner_name: "Sài Thanh Phong",
      partner_attitude: 15,
      partner_realm_index: 1,
      partner_age: 34,
      partner_cash_max: 25,
      partner_ids: ["p2"],
      peers: [{ person_id: "p2", name: "Sài Thanh Phong", realm_index: 1, age: 34 }],
      player_balance: 30,
      player_items: [],
      partner_items: [],
    };
    const headerHtml = renderToStaticMarkup(
      React.createElement(BarterHeaderBar, {
        data: sampleData,
        peerMeta: new Map(),
        activePartnerId: "p2",
        activePartnerLabel: "Sài Thanh Phong",
        activeRealmIndex: 1,
        partnerPortrait: "/assets/icons/ui/win_character.png",
        isHostActivePartner: true,
        activeTab: "tier2",
        carryWeight: 3,
        cargoCap: 30,
        stoneFormat: "plain",
        lang: "en",
        onSelectPartner: () => {},
        onSwitchToHostPartner: () => {},
        onSelectTab: () => {},
        onToggleStoneFormat: () => {},
      }),
    );
    assert.ok(headerHtml.includes("Fmt: 1,000"));
    assert.ok(headerHtml.includes('data-testid="barter-partner-static-plate"'));
    assert.equal(headerHtml.includes('data-testid="barter-partner-select"'), false);
    assert.ok(headerHtml.includes("background-color:var(--ttd-parchment-well)"));

    const footerHtml = renderToStaticMarkup(
      React.createElement(BarterPartnerPanel, {
        data: sampleData,
        activePartnerId: "p2",
        activePartnerLabel: "Sài Thanh Phong",
        isHostActivePartner: true,
        loading: false,
        giveSum: 0,
        takeSum: 0,
        giveCount: 0,
        takeCount: 0,
        effectiveBootDir: "player",
        activeBootDraft: "",
        maxBootForDir: 30,
        maxPlayerBoot: 30,
        maxNpcBoot: 0,
        clampedPlayerBoot: 0,
        clampedNpcBoot: 0,
        playerBoot: 0,
        npcBoot: 0,
        effectiveGive: 0,
        effectiveTake: 0,
        totalVolume: 0,
        balancePct: 0,
        isAcceptable: false,
        commitBlockedReason: "Select at least one item to barter.",
        advisoryUnderOffer: false,
        disabledAll: false,
        lang: "en",
        onSelectBootDir: () => {},
        onChangeBootDraft: () => {},
        onBlurBootDraft: () => {},
        onMatchBalance: () => {},
        onCommitBarter: () => {},
        onAutoBalance: () => {},
        onResetOffer: () => {},
      }),
    );
    assert.ok(footerHtml.includes('data-testid="barter-boot-segmented"'));
    assert.equal(footerHtml.includes("ttd-v1-tab-active"), false, "You Add/They Add must not use tab active class");
    assert.ok(footerHtml.includes("cursor:not-allowed"));
  });

  it("W21b LP-03: shows Tier-2 Specialist badge, disables Tier-1 Offer with tooltip, and auto-selects Tier-1-capable partner", () => {
    assert.equal(classifyBarterTier1Error("not_tier1", "Sài Thanh Phong only carries Tier-2/unique treasures"), "tier2_only");
    assert.equal(formatBarterAccessBadge(0, "tier2_only", "en"), "Tier-2 Specialist · Needs Warm (+10)");
    assert.equal(formatBarterAccessBadge(0, "tier2_only", "en").includes("Tier-1 only"), false);

    const viewWithSpecialist = {
      partner_id: "p581",
      partner_name: "Sài Thanh Phong",
      partner_attitude: 0,
      partner_realm_index: 1,
      partner_age: 34,
      partner_cash_max: 157,
      partner_ids: ["p581", "p909"],
      peers: [
        { person_id: "p581", name: "Sài Thanh Phong", realm_index: 1, age: 34, tier2_only: true },
        { person_id: "p909", name: "Mạc Tiểu Triện", realm_index: 0, age: 22, tier1_capable: true },
      ],
      player_balance: 30,
      player_items: [],
      partner_items: [],
    };
    assert.equal(resolveBarterPartnerTier1Status(viewWithSpecialist, "p581"), "tier2_only");
    assert.equal(resolveBarterPartnerTier1Status(viewWithSpecialist, "p909"), "capable");
    assert.equal(selectPreferredTier1PartnerId(viewWithSpecialist, "p581"), "p909");

    const specialistHeader = renderToStaticMarkup(
      React.createElement(BarterHeaderBar, {
        data: viewWithSpecialist,
        peerMeta: new Map(),
        activePartnerId: "p581",
        activePartnerLabel: "Sài Thanh Phong",
        activeRealmIndex: 1,
        partnerPortrait: "/assets/icons/ui/win_character.png",
        isHostActivePartner: true,
        activeTab: "tier1",
        tier1Status: "tier2_only",
        carryWeight: 3,
        cargoCap: 30,
        stoneFormat: "plain",
        lang: "en",
        onSelectPartner: () => {},
        onSwitchToHostPartner: () => {},
        onSelectTab: () => {},
        onToggleStoneFormat: () => {},
      }),
    );
    assert.ok(specialistHeader.includes("Tier-2 Specialist · Needs Warm (+10)"));
    assert.equal(specialistHeader.includes("Tier-1 only"), false);

    const tier1PaneHtml = renderToStaticMarkup(
      React.createElement(BarterTier1Pane, {
        partnerLabel: "Sài Thanh Phong",
        isHostActivePartner: true,
        activePartnerId: "p581",
        tier1Status: "tier2_only",
        alternativeTier1Peer: { id: "p909", name: "Mạc Tiểu Triện" },
        tier1Qty: 1,
        disabledAll: false,
        lang: "en",
        onChangeTier1Qty: () => {},
        onCommitTier1: () => {},
        onSwitchPartner: () => {},
      }),
    );
    assert.ok(tier1PaneHtml.includes('data-testid="barter-tier1-specialist-notice"'));
    assert.ok(tier1PaneHtml.includes('disabled=""'));
    assert.ok(tier1PaneHtml.includes("opacity:0.52"));
    assert.ok(tier1PaneHtml.includes("Switch to Mạc Tiểu Triện"));
  });
});

describe("Wave 21 w21-10 — Market ordering, breakdown, batch sell & delta badges", () => {
  it("orders listings strictly in MARKET_CATEGORY_ORDER, passes itemCard, and renders full multiplicative breakdown", () => {
    const listings = buildMarketListings(
      [
        { good_id: "talisman1", name: "Talisman T1", price_lt: 31, price_index: 2.44, stock: 500, max_buy_qty: 10, base_value_lt: 8 },
        { good_id: "pill1", name: "Pill T1", price_lt: 20, price_index: 1.0, stock: 200, max_buy_qty: 5, base_value_lt: 12 },
      ],
      [{ item_id: "i1", name: "Kiếm Phàm", kind: "artifact", grade: 1, price_lt: 90, place_id: "l1", place_name: "Trấn" }],
      "en",
    );
    const ordered = orderListingsByCategory(listings);
    assert.equal(ordered[0]?.v1Group, "artifact");
    assert.equal(ordered[1]?.v1Group, "pill");
    assert.equal(ordered[2]?.v1Group, "talisman");

    const breakdown = computeRetailMarkupBreakdown(ordered[2]!, "town");
    assert.equal(breakdown.retailSpread, 1.5);
    assert.equal(breakdown.settlementMargin, 1.05);
    assert.equal(breakdown.marketIndex, 2.44);

    const card = buildListingItemCard(ordered[2]!);
    assert.equal(card.name, "Talisman T1");
    assert.ok(card.stat_labels.length >= 1);

    const marketRouteSrc = readWin("market/route.tsx");
    const marketHooksSrc = readWin("market/market_hooks.ts");
    assert.ok(marketRouteSrc.includes("filterAndOrderMarketListings(") && marketHooksSrc.includes("orderListingsByCategory("));
    assert.ok(marketRouteSrc.includes("itemCard={activeItemCard}"));

    const detailHtml = renderToStaticMarkup(
      React.createElement(MarketDetailPane, {
        listing: ordered[2]!,
        itemCard: card,
        placeKind: "town",
        playerBalanceLt: 100,
        busy: false,
        marketLabel: "Trấn",
        lang: "en",
        onBuy: () => {},
      }),
    );
    assert.ok(detailHtml.includes("ITEM_CARD_VIEW:Talisman T1"));
    assert.ok(detailHtml.includes('data-testid="btn-market-breakdown"'));

    const detailSrc = readWin("market/MarketDetailPane.tsx");
    const paritySrc = readWin("market/market_parity_helpers.ts");
    assert.ok(paritySrc.includes("Retail spread"));
    assert.ok(paritySrc.includes("Settlement margin"));
    assert.ok(detailSrc.includes("computeRetailMarkupBreakdown"));
  });

  it("retains delta badges above +150%, renders labeled Fmt toggle, live pill counts, and batch-sells surplus", async () => {
    const huge = formatPriceDelta(3.2);
    assert.equal(huge.showBadge, true);
    assert.equal(huge.pctLabel, "+220%");
    assert.equal(huge.trendKind, "up");

    const headerHtml = renderToStaticMarkup(
      React.createElement(MarketHeaderBar, {
        marketTitle: "Regional Market",
        tierRangeLabel: " (T1–T3)",
        isMarketOpen: true,
        isRemoteMarket: false,
        locationPending: false,
        poolBalanceLt: 5000,
        playerBalanceLt: 30,
        carryWeight: 4,
        cargoCap: 30,
        cargoVerified: true,
        stoneFormat: "plain",
        onToggleStoneFormat: () => {},
        lang: "en",
      }),
    );
    assert.ok(headerHtml.includes("Fmt: 1,000"));
    assert.ok(headerHtml.includes("btn-market-stone-format"));

    assert.ok(MARKET_CATEGORY_PILLS.length >= 11, "All 10 MARKET_CATEGORY_ORDER groups + All must be defined");
    const counts = new Map([["all" as const, 5], ["herb" as const, 3], ["diagram" as const, 2]]);
    const pillsHtml = renderToStaticMarkup(
      React.createElement(MarketCategoryPills, {
        catFilter: "all",
        onChange: () => {},
        categoryCounts: counts,
        lang: "en",
      }),
    );
    assert.ok(pillsHtml.includes("All (5)"));
    assert.ok(pillsHtml.includes("Herbs (3)"));
    assert.ok(pillsHtml.includes("Diagrams (2)"));

    const listings = buildMarketListings(
      [{ good_id: "ngung_khi_thao", name: "Ngưng Khí Thảo", price_lt: 12, price_index: 2.8, stock: 50, max_buy_qty: 20, base_value_lt: 4 }],
      [],
      "en",
    );
    const listHtml = renderToStaticMarkup(
      React.createElement(MarketListPane, {
        listings,
        selectedId: listings[0]!.id,
        onSelect: () => {},
        spreadsCount: 7,
        readyRoutes: 1,
        blockedRoutes: 0,
        lang: "en",
      }),
    );
    assert.ok(listHtml.includes("+180%"));
    assert.ok(listHtml.includes("market-row-stock-bulk:ngung_khi_thao"));
    assert.ok(listHtml.includes("×20"));
    assert.equal(listHtml.includes("▲"), false, "MarketListPane must use painted InlineSymbol instead of raw ▲");

    const soldIds: string[] = [];
    const res = await executeSurplusBatchSell(
      [
        { itemId: "a", qty: 2, itemLabel: "A" },
        { itemId: "b", qty: 3, itemLabel: "B" },
        { itemId: "c", qty: 1, itemLabel: "C" },
      ],
      async (itemId) => {
        soldIds.push(itemId);
        return { ok: true, errorCode: null };
      },
    );
    assert.equal(res.sold, 3);
    assert.equal(res.total, 3);
    assert.deepEqual(soldIds, ["a", "b", "c"]);

    const partial = await executeSurplusBatchSell(
      [
        { itemId: "a", qty: 1, itemLabel: "A" },
        { itemId: "b", qty: 1, itemLabel: "B" },
      ],
      async (itemId) => ({ ok: itemId !== "b", errorCode: itemId === "b" ? "pool_empty" : null }),
    );
    assert.equal(partial.sold, 1);
    assert.equal(partial.total, 2);
    assert.equal(partial.lastErr?.errorCode, "pool_empty");
  });

  it("W21b LP-03: sorts tiers ascending (1,2,3,4), separates Market refusal copy, gates T1 Surplus strictly to tier===1, and removes fontSize:10", () => {
    // Tier-ascending sort within each category (even when T2 has higher priceIndex or T1/T3/T4 differ in stock).
    const pills = buildMarketListings(
      [
        { good_id: "pill2", name: "Pills (Tier 2)", price_lt: 216, price_index: 1.0, stock: 500, max_buy_qty: 2, base_value_lt: 140 },
        { good_id: "pill1", name: "Pills (Tier 1)", price_lt: 25, price_index: 0.86, stock: 500, max_buy_qty: 17, base_value_lt: 18 },
        { good_id: "pill4", name: "Pills (Tier 4)", price_lt: 5591, price_index: 1.0, stock: 0, max_buy_qty: 0, base_value_lt: 3600 },
        { good_id: "pill3", name: "Pills (Tier 3)", price_lt: 1056, price_index: 1.0, stock: 0, max_buy_qty: 0, base_value_lt: 680 },
      ],
      [],
      "en",
    );
    const sorted = orderListingsByCategory([...pills].sort(sortDefaultMarketListings));
    assert.deepEqual(
      sorted.map((l) => l.goodId),
      ["pill1", "pill2", "pill3", "pill4"],
    );

    // W5B-T042-01: Stock === 0 -> "out_of_stock", balance < cost -> "insufficient_stones";
    // low merchant pool NEVER blocks a player Buy, and strictly guards Sells/Pawns via `evaluateMarketSellLiquidity`.
    assert.equal(evaluateMarketDetailBuy({ source: "bulk", stock: 0, priceLt: 25, maxBuyQty: 0 }, 100, 1, 5000).refusalReason, "out_of_stock");
    assert.equal(evaluateMarketDetailBuy({ source: "bulk", stock: 500, priceLt: 25, maxBuyQty: 5 }, 100, 1, 10).refusalReason, null);
    assert.equal(evaluateMarketSellLiquidity(25, 10).blocked, true);
    assert.equal(evaluateMarketDetailBuy({ source: "bulk", stock: 500, priceLt: 25, maxBuyQty: 5 }, 10, 1, 5000).refusalReason, "insufficient_stones");

    // Common T1 Surplus excludes T0 talismans (like Phá Cảnh Phù) and breakthrough items, keeping only tier === 1 common stacks.
    const baseItem = {
      id: "i1", name: "Phá Cảnh Phù", kind: "talisman", template_id: "pha_canh", element: null,
      grade: 0, tier: 0, rarity: 0, qty: 2, value_lt: 300, equipped: false, equipped_slot: null,
      bound: false, controlled: false, overflow: false, set_id: null, stat_labels: [],
      reserved: false, consigned: false, is_natal: false, is_phu_bao: false, is_non_fungible: false,
      fence_eligible: false, consign_eligible: false, lost: false, planted: false, is_bt: false, is_combat_pill: false,
    };
    assert.equal(isCommonT1SurplusItem(baseItem), false, "T0 talisman Phá Cảnh Phù must never enter Common T1 Surplus");
    assert.equal(isCommonT1SurplusItem({ ...baseItem, id: "i2", name: "Ngưng Khí Thảo", kind: "herb", grade: 1, tier: 1 }), true);
    assert.equal(isCommonT1SurplusItem({ ...baseItem, id: "i3", name: "Breakthrough Herb", kind: "herb", grade: 1, tier: 1, is_bt: true }), false);

    // MarketListPane must use var(--ttd-text-xs) instead of hardcoded fontSize: 10.
    const listPaneSrc = readWin("market/MarketListPane.tsx");
    assert.equal(listPaneSrc.includes("fontSize: 10"), false);
    assert.ok(listPaneSrc.includes('fontSize: "var(--ttd-text-xs)"'));

    // Sect overview detail view hides duplicate SectGreatList while preserving back button & Great Sects tab.
    const sectRouteSrc = readWin("sect/route.tsx");
    const sectHeroSrc = readWin("sect/SectHeroBanner.tsx");
    const ovIdx = sectRouteSrc.indexOf('activeTab === "overview"');
    const greatIdx = sectRouteSrc.indexOf('activeTab === "great"');
    assert.equal(sectRouteSrc.slice(ovIdx, greatIdx).includes("<SectGreatList"), false, "Sect overview must not duplicate Great Sects panoramic grid");
    assert.ok((sectRouteSrc + sectHeroSrc).includes('data-testid="btn-sect-back-rogue"'));
  });
});

describe("Wave 21 w21-10 — Sect detail hero, roster, politics confirms & hygiene", () => {
  it("uses Income/season, member hero/status strip, roster search/sort, live other sects, 2-step politics & resolveItemIcon", () => {
    const sectRouteSrc = readWin("sect/route.tsx");
    const sectHeroSrc = readWin("sect/SectHeroBanner.tsx");
    assert.ok(sectRouteSrc.includes("Income/season"));
    assert.equal(sectRouteSrc.includes('"Income/s"'), false);
    assert.ok(sectRouteSrc.includes('data-testid="sect-detail-hero"'));
    assert.ok((sectRouteSrc + sectHeroSrc).includes('data-testid="sect-member-status-strip"'));
    assert.ok(sectRouteSrc.includes("SectRosterSection"));

    const rosterSrc = readWin("sect/SectRosterSection.tsx");
    assert.ok(rosterSrc.includes("sect-roster-search"));
    assert.ok(rosterSrc.includes("sect-roster-sort"));
    assert.ok(rosterSrc.includes("sect-roster-headers"));
    assert.ok(rosterSrc.includes("sect-roster-virtual"));

    const dialogsSrc = readWin("sect/SectActionDialogs.tsx");
    assert.ok(dialogsSrc.includes("RosewoodModalFrame"));
    assert.match(dialogsSrc, /<RosewoodModalFrame[^>]*\bportal\b/s, "leave dialog must use the frame's built-in focus trap");
    assert.ok(dialogsSrc.includes("sect-politic-confirm-bar"));
    assert.ok(dialogsSrc.includes('setArmedPolitic({ kind: "challenge" })'));
    assert.ok(dialogsSrc.includes('setArmedPolitic({ kind: "claim" })'));
    assert.ok(dialogsSrc.includes('kind: "rally"'));
    assert.ok(dialogsSrc.includes('kind: "petition"'));

    const shopSrc = readWin("sect/SectTreasuryShop.tsx");
    assert.ok(shopSrc.includes("resolveItemIcon("));
    assert.ok(shopSrc.includes("sect-works-member-strip"));

    const greatSrc = readWin("sect/SectGreatList.tsx");
    assert.ok(greatSrc.includes("warmImageUrls("));
    assert.ok(greatSrc.includes('objectPosition: "50% 38%"'));

    const rogueHtml = renderToStaticMarkup(
      React.createElement(SectRogueView, {
        activeSectId: "s1",
        activeMemberCount: 500,
        liveSects: {},
        catalog: GREAT_SECTS_CATALOG,
        playerLocationId: "l5",
        localSectName: "Thiên Xu Tông",
        otherLocalSectNames: ["Lạc Hà Tông"],
        busy: false,
        lang: "en",
        onInspectSect: () => {},
        onTravelToSeat: () => {},
      }),
    );
    assert.ok(rogueHtml.includes("Sect here: Thiên Xu Tông · Other sects here: Lạc Hà Tông"));
  });

  it("enforces <= 600 LOC (<= 500 barter/route.tsx), 0 CR, 0 raw #hex, and 0 as any across all sect/market/barter files", () => {
    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    const asAnyRe = /\bas\s+any\b/;
    for (const dir of ["sect", "market", "barter"]) {
      const fullDir = path.join(WIN_DIR, dir);
      for (const name of fs.readdirSync(fullDir)) {
        if (!name.endsWith(".ts") && !name.endsWith(".tsx")) continue;
        const full = path.join(fullDir, name);
        const raw = fs.readFileSync(full, "utf8");
        const lines = raw.split("\n").length;
        const cap = dir === "barter" && name === "route.tsx" ? 500 : 600;
        assert.ok(lines <= cap, `${dir}/${name} LOC ${lines} exceeds ${cap}`);
        assert.equal(raw.includes("\r"), false, `${dir}/${name} must use strict LF (0 CR)`);
        assert.equal(rawHexRe.test(raw), false, `${dir}/${name} must contain zero raw #hex`);
        assert.equal(asAnyRe.test(raw), false, `${dir}/${name} must contain zero as any`);
      }
    }
  });
});
