/**
 * Wave 25b Lane 3 Parity Suite — Market, Auction House, and Barter.
 *
 * Verifies every CRITICAL, MAJOR, and MINOR v1-vs-v2 parity requirement:
 * - Market: carry-capacity buy gate (`cargo_full` + Open Inventory link), ClaimBoxInset inspection,
 *   in-place Consign Lot pane (`OverCapReserveWarning`, 2% escrow, natal/forbidden `-40`, Cancel-first confirm),
 *   Named Stock & `Arts` filter, rich `ItemCardView` + equipped comparison, `ChronicShortageBanner`,
 *   `WarSeveredLinksBanner`, per-item chronic badge, server breakdown steps & `Ctrl+C` copy.
 * - Auction House: early-leave Cancel-first `LeaveConfirmPanel`, Lot Settled interstitial & Final
 *   Settlement Summary (10% fee breakdown, seller net, escrow, delivery, aggregate totals, Finish Auction),
 *   Current Lot `ItemCardView` + equipped diff + Power/Set/Fit pills, exact `Next Min (+{step})` label,
 *   newest-first Bidding Log, `All-In Bid`, `Skip to Next Starred`, Rival Spite Bid alert banner,
 *   Proxy Active/Outbid badges, Sealed Silk Screen anonymity & Venue Specialty pills, persistent lot stars,
 *   and `OverCapReserveWarning` + Cancel-first confirm on `AuctionConsignBar`.
 * - Barter: `Propose & Appraise Barter` workflow (`idle`/`appraising`/`fresh`/`stale`, `v_npc_received`
 *   vs `v_npc_ask_total`, `short_by`, `will_accept`, `cargo_ok`), Cancel-first confirm on `Commit Barter`
 *   (manual `0.55x`, natal bond, forbidden leak), Dual-Column Tier-1 Buy/Sell with exact item IDs
 *   (never `lot_id: null`), rich `ItemCardView` inspector + Power/Set/Fit/WTP pills, `Ctrl+C` & `Ctrl+Tab`.
 * - Hygiene: every touched/created `.ts`/`.tsx` file <= 550 LOC (`barter/route.tsx` <= 500 LOC),
 *   strict LF (`0` CR), `0` `as any`, `0` raw `#hex`/`rgb`/`hsl` literals.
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
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function closeAllWindowTooltips() {} export function closeWindowTooltipTop() { return false; } export function hoverWindowTooltip() {} export function isWindowTooltipLocked() { return false; } export function isWindowTooltipOpen() { return false; } export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {} export function useActiveWindowTooltipRootKey() { return null; }",
  "EntityLink.tsx":
    "export function EntityLink({ label }) { return label ?? null; } export function RichMarkupText({ markup }) { return markup ?? null; }",
  "ItemCardView.tsx":
    "export function ItemCardView({ item }) { return item ? 'ITEM_CARD_VIEW:' + item.name : null; }",
  "UncontrolledTextInput.tsx":
    "export function UncontrolledTextInput({ id }) { return id ?? null; }",
  "VirtualList.tsx":
    "export function VirtualList() { return null; }",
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

const { evaluateMarketDetailBuy, buildListingItemCard } = await import("../src/ui/windows/market/market_logic.js");
const { buildMarketListings, matchesMarketBuyCategory } = await import("../src/ui/windows/market/market_helpers.js");
const {
  computeClaimBoxFitting,
  computeConsignNpcCap,
  computeEquippedComparison,
  formatMarketBreakdownCopyText,
  isConsignForbiddenLegacy,
  resolveMarketDisruptions,
} = await import("../src/ui/windows/market/market_parity_helpers.js");
const { MarketDetailPane } = await import("../src/ui/windows/market/MarketDetailPane.js");
const { MarketClaimBoxInset } = await import("../src/ui/windows/market/MarketClaimBoxInset.js");
const { MarketConsignPane } = await import("../src/ui/windows/market/MarketConsignPane.js");
const { MarketListPane } = await import("../src/ui/windows/market/MarketListPane.js");

const {
  computeAuctionBidStep,
  computeAuctionSettlementSummary,
  computeConsignBounds,
  findNextStarredLotIndex,
  isAuctionAllInEligible,
  resolveAuctionBidderDisplay,
} = await import("../src/ui/windows/auction/auction_logic.js");
const { AuctionLeaveConfirmPanel } = await import("../src/ui/windows/auction/AuctionLeaveConfirmPanel.js");
const { AuctionFinalSummaryCard, AuctionLotSettledCard } = await import("../src/ui/windows/auction/AuctionSettlementViews.js");
const { AuctionLiveFloor } = await import("../src/ui/windows/auction/AuctionLiveFloor.js");
const { AuctionBidConsole } = await import("../src/ui/windows/auction/AuctionBidConsole.js");
const { AuctionLiveBanner } = await import("../src/ui/windows/auction/AuctionLiveBanner.js");
const { AuctionBidLogSection } = await import("../src/ui/windows/auction/AuctionBidLogSection.js");
const { AuctionConsignBar } = await import("../src/ui/windows/auction/AuctionConsignBar.js");

const {
  buildBarterTier1Command,
  computeBarterProposalAppraisal,
  computeBarterTier1Quote,
  evaluateAppraisedBarterFairness,
  normalizeBarterTier1BuyItem,
  resolveBarterCommitGuard,
} = await import("../src/ui/windows/barter/barter_appraisal.js");
const { BarterPartnerPanel } = await import("../src/ui/windows/barter/barter_partner_panel.js");
const { BarterConfirmPanel } = await import("../src/ui/windows/barter/BarterConfirmPanel.js");
const { BarterTier1Pane } = await import("../src/ui/windows/barter/BarterTier1Pane.js");
const { BarterSelectedInspector } = await import("../src/ui/windows/barter/BarterFooterBar.js");
const { BarterSideColumn } = await import("../src/ui/windows/barter/BarterSideColumn.js");

function makeInvItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "i1",
    name: "Azure Spirit Sword",
    kind: "artifact",
    template_id: "phi_kiem",
    element: "kim",
    grade: 3,
    rarity: 3,
    qty: 1,
    value_lt: 800,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: "sword_set",
    stat_labels: ["ATK +45"],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    is_non_fungible: true,
    fence_eligible: true,
    consign_eligible: true,
    charges: null,
    max_charges: null,
    appraised_lt: 900,
    lost: false,
    planted: false,
    is_bt: false,
    is_combat_pill: false,
    tier: 3,
    ...overrides,
  };
}

describe("Wave 25b — Market Window Parity", () => {
  it("blocks Market Buy when carry capacity would be exceeded with cargo_full notice & Open Inventory link", () => {
    const res = evaluateMarketDetailBuy(
      { source: "bulk", stock: 500, priceLt: 10, maxBuyQty: 10, unitWeight: 2 },
      1000,
      3,
      5000,
      { carryWeight: 28, cargoCap: 30, unitWeight: 2 },
    );
    assert.equal(res.cargoFull, true);
    assert.equal(res.cargoShortfall, 4);
    assert.equal(res.afterCarry, 34);
    assert.equal(res.refusalReason, "cargo_full");
    assert.equal(res.canAfford, false);

    const listing = buildMarketListings(
      [{ good_id: "ngung_khi_thao", name: "Ngưng Khí Thảo", price_lt: 10, price_index: 1.0, stock: 500, max_buy_qty: 10, base_value_lt: 8 }],
      [],
      "en",
    )[0]!;
    const html = renderToStaticMarkup(
      React.createElement(MarketDetailPane, {
        listing,
        itemCard: buildListingItemCard(listing),
        playerBalanceLt: 1000,
        poolBalanceLt: 5000,
        carryWeight: 30,
        cargoCap: 30,
        busy: false,
        marketLabel: "Jade Pavilion",
        lang: "en",
        onBuy: () => {},
      }),
    );
    assert.match(html, /<button[^>]*disabled=""[^>]*data-testid="btn-market-buy-selected"/);
    assert.ok(html.includes("Cargo full"));
    assert.ok(html.includes('data-testid="btn-market-buy-open-inventory"'));
    assert.ok(html.includes("Open Inventory"));
  });

  it("renders ClaimBoxInset with headroom, per-item Collect, Collect All Fitting, and Inventory link when full", () => {
    const items = [
      { id: "cb1", name: "Spirit Cauldron", kind: "artifact", rarity: 3, qty: 1, weight_unit: 2 },
      { id: "cb2", name: "Heavy Meteorite", kind: "material", rarity: 4, qty: 1, weight_unit: 8 },
    ];
    const fit = computeClaimBoxFitting(items, 26, 30);
    assert.equal(fit.freeWt, 4);
    assert.deepEqual(fit.fittingIds, ["cb1"]);

    const html = renderToStaticMarkup(
      React.createElement(MarketClaimBoxInset, {
        placeName: "Lạc Hà Trấn",
        claimBoxCount: 2,
        claimBoxItems: items,
        carryWeight: 26,
        cargoCap: 30,
        canClaimHere: true,
        busy: false,
        lang: "en",
        onCollectAllFitting: () => {},
      }),
    );
    assert.ok(html.includes('data-testid="market-claim-box-inset"'));
    assert.ok(html.includes("4 wt free (26/30 wt)"));
    assert.ok(html.includes('data-testid="btn-market-collect-all-fitting"'));
    assert.ok(html.includes('data-testid="btn-market-collect-item-cb1"'));
    assert.match(html, /<button[^>]*disabled=""[^>]*data-testid="btn-market-collect-item-cb2"/);
    assert.ok(html.includes('data-testid="btn-market-claim-inv-cb2"'));
  });

  it("renders MarketConsignPane with candidate list, OverCapReserveWarning, 2% escrow & forbidden/natal warnings", () => {
    const item = makeInvItem({ id: "c1", name: "Forbidden Sword", appraised_lt: 1000, sect_owner_id: "s1" });
    const cap = computeConsignNpcCap(item);
    assert.equal(cap.depositLt, 20);
    assert.equal(cap.npcCapLt, 1350); // standard 1.35x cap (matches v1 & Rust)
    assert.equal(isConsignForbiddenLegacy(item), true);

    const html = renderToStaticMarkup(
      React.createElement(MarketConsignPane, {
        auctions: [{ auction_id: "c1", place_id: "l1", place_name: "Grand Hall", status: "announced", fire_season: 12, lot_count: 5, is_great_seat: true }],
        inventoryItems: [item],
        playerBalanceLt: 500,
        playerLocationId: "l1",
        isAtMarketHere: true,
        busy: false,
        lang: "en",
        onRunAction: async () => true,
      }),
    );
    assert.ok(html.includes('data-testid="market-consign-candidates"'));
    assert.ok(html.includes('data-testid="market-consign-deposit-terms"'));
    assert.ok(html.includes('data-testid="market-consign-forbidden-warning"'));
    assert.ok(html.includes("−40 standing"));
    assert.ok(html.includes('data-testid="btn-market-consign-arm"'));
  });

  it("surfaces Arts showcase lots, ChronicShortageBanner, WarSeveredLinksBanner, equipped comparison & Ctrl+C copy", () => {
    const listings = buildMarketListings(
      [{ good_id: "ngung_khi_thao", name: "Ngưng Khí Thảo", price_lt: 20, price_index: 1.5, stock: 50, max_buy_qty: 5, base_value_lt: 10, chronic_shortage: true }],
      [{
        item_id: "art_1",
        name: "Thanh Liên Kiếm Quyết",
        kind: "cong_phap",
        grade: 3,
        price_lt: 1200,
        element: "moc",
        root_match: true,
        affixes: ["+15% Sword Qi"],
        granted_arts: ["Azure Lotus Slash"],
        lore: "Ancient sword scripture.",
        breakdown_steps: [{ label: "Base", op: "=", value: 800 }, { label: "Spread", op: "×", value: 1.5, after: 1200 }],
      }],
      "en",
    );
    assert.equal(matchesMarketBuyCategory(listings[0]!, "art"), true);

    const disruptions = resolveMarketDisruptions({
      market_id: "mk:s1",
      name: "Great Market",
      pool_balance_lt: 5000,
      stash_balance_lt: 1000,
      prices: [],
      showcase_lots: [],
      auctions: [],
      player_balance_lt: 2000,
      is_local_market: true,
      cargo_weight: 5,
      cargo_capacity: 30,
      claim_box_count: 0,
      has_shadow_desk: false,
      shadow_fence_mult: 0,
      shadow_lots: [],
      is_exact_place: true,
      chronic_shortages: ["herb1"],
      war_severed_links: [{ other_region_name: "Vân Lam" }],
    });
    assert.equal(disruptions.hasChronic, true);
    assert.equal(disruptions.warSeveredCount, 1);

    const listHtml = renderToStaticMarkup(
      React.createElement(MarketListPane, {
        listings,
        selectedId: listings[0]!.id,
        onSelect: () => {},
        disruptions,
        spreadsCount: 4,
        readyRoutes: 1,
        blockedRoutes: 0,
        lang: "en",
      }),
    );
    assert.ok(listHtml.includes('data-testid="market-chronic-shortage-banner"'));
    assert.ok(listHtml.includes('data-testid="market-war-severed-banner"'));
    assert.ok(listHtml.includes("Vân Lam"));
    assert.ok(listHtml.includes('data-testid="market-chronic-badge-bulk:ngung_khi_thao"'));

    const eq = makeInvItem({ id: "eq_1", name: "Old Iron Blade", equipped: true, equipped_slot: "weapon", grade: 1, value_lt: 200, appraised_lt: 200 });
    const cmp = computeEquippedComparison(makeInvItem({ id: "new_1", value_lt: 400, appraised_lt: 400 }), [eq]);
    assert.ok(cmp !== null && cmp.valueDeltaLt === 200 && cmp.deltaPowerPct === 100);

    const copyTxt = formatMarketBreakdownCopyText("Thanh Liên Kiếm Quyết", [{ label: "Base", op: "=", value: 800 }], "1,200 LT", "Great Market");
    assert.ok(copyTxt.includes("Thanh Liên Kiếm Quyết") && copyTxt.includes("Base: = 800"));
  });
});

describe("Wave 25b — Auction House Parity", () => {
  it("renders Cancel-first early-leave confirmation, Lot Settled interstitial & Final Settlement Summary", () => {
    const leaveHtml = renderToStaticMarkup(
      React.createElement(AuctionLeaveConfirmPanel, {
        placeName: "Thiên Xu Đại Điện",
        busy: false,
        lang: "en",
        onCancel: () => {},
        onConfirmLeave: () => {},
      }),
    );
    assert.ok(leaveHtml.includes('data-testid="auction-leave-confirm-panel"'));
    const cancelPos = leaveHtml.indexOf('data-testid="btn-auction-leave-cancel"');
    const confirmPos = leaveHtml.indexOf('data-testid="btn-auction-leave-confirm"');
    assert.ok(cancelPos > 0 && confirmPos > cancelPos, "Cancel must precede Confirm in DOM/Tab order");

    const summary = computeAuctionSettlementSummary(
      [
        { lot_id: "l1", item_id: "i1", name: "Jade Bell", category: "artifact", reserve_lt: 500, current_bid_lt: 1000, leader_id: "p_me", watched: false, is_player_consigned: false, status: "sold", delivery: "claim_box" },
        { lot_id: "l2", item_id: "i2", name: "Spirit Robe", category: "armor", reserve_lt: 400, current_bid_lt: 800, leader_id: "npc_1", watched: false, is_player_consigned: true, status: "sold", delivery: "purse" },
      ],
      "p_me",
    );
    assert.equal(summary.totalSpentLt, 1000);
    assert.equal(summary.totalFeesLt, 80);
    assert.equal(summary.totalNetLt, 720);
    assert.equal(summary.claimBoxCount, 1);

    const settledHtml = renderToStaticMarkup(
      React.createElement(AuctionLotSettledCard, {
        row: summary.rows[0]!,
        totalLots: 2,
        hasMorePending: true,
        placeName: "Thiên Xu Đại Điện",
        playerId: "p_me",
        sealedScreen: false,
        stoneMode: "plain",
        lang: "en",
        onAdvance: () => {},
      }),
    );
    assert.ok(settledHtml.includes('data-testid="auction-lot-settled-card"'));
    assert.ok(settledHtml.includes('data-testid="auction-settled-fee-breakdown"'));
    assert.ok(settledHtml.includes("Claim Box"));

    const finalHtml = renderToStaticMarkup(
      React.createElement(AuctionFinalSummaryCard, {
        summary,
        placeName: "Thiên Xu Đại Điện",
        playerId: "p_me",
        sealedScreen: false,
        stoneMode: "plain",
        lang: "en",
        onFinish: () => {},
      }),
    );
    assert.ok(finalHtml.includes('data-testid="auction-final-summary-card"'));
    assert.ok(finalHtml.includes('data-testid="auction-final-summary-totals"'));
    assert.ok(finalHtml.includes('data-testid="btn-auction-finish"'));
  });

  it("computes exact Next Min (+step), All-In eligibility, Skip-to-Starred, Spite Bid, Proxy badges, Silk Screen & Bid Log", () => {
    assert.equal(computeAuctionBidStep(100), 10);
    assert.equal(computeAuctionBidStep(500), 25);
    assert.equal(
      isAuctionAllInEligible({ isLive: true, isConsignor: false, leaderId: "npc_1", playerId: "p_me", currentBidLt: 100, playerBalance: 106 }),
      true,
    );
    assert.equal(
      isAuctionAllInEligible({ isLive: true, isConsignor: false, leaderId: "npc_1", playerId: "p_me", currentBidLt: 100, playerBalance: 120 }),
      false,
    );
    assert.equal(
      resolveAuctionBidderDisplay({ bidderId: "npc_9", bidderName: "Lão Ma", playerId: "p_me", sealedScreen: true, slotIndex: 1, lang: "en" }),
      "Silk Screen #2",
    );

    const lot = {
      lot_id: "l1",
      item_id: "i1",
      name: "Phoenix Hairpin",
      category: "artifact",
      reserve_lt: 100,
      current_bid_lt: 100,
      leader_id: "npc_1",
      leader_name: "Elder Zhao",
      watched: false,
      is_player_consigned: false,
      status: "live",
      delta_power_pct: 12.5,
      set_progress: "2/4",
      stage1_fit: "usable_fit",
    };
    const consoleHtml = renderToStaticMarkup(
      React.createElement(AuctionBidConsole, {
        lot,
        minBidVal: 110,
        playerBalance: 500,
        reservedFeeLt: 0,
        playerId: "p_me",
        sealedScreen: true,
        spiteBidActive: true,
        spiteBidCount: 2,
        proxyMaxBid: 300,
        proxyActive: true,
        stoneMode: "plain",
        actionsSlot: null,
        lang: "en",
      }),
    );
    assert.ok(consoleHtml.includes("Next Min (+10 LT):"), "must show exact computed step (+10 LT), not hardcoded (+5%)");
    assert.equal(consoleHtml.includes("Next Min (+5%)"), false);
    assert.ok(consoleHtml.includes('data-testid="auction-spite-bid-banner"'));
    assert.ok(consoleHtml.includes('data-testid="auction-proxy-active-badge"'));
    assert.ok(consoleHtml.includes("Silk Screen #1"));

    const floorHtml = renderToStaticMarkup(
      React.createElement(AuctionLiveFloor, {
        featuredLot: lot,
        featuredIndex: 0,
        totalLots: 3,
        equippedItems: [makeInvItem({ id: "eq1", equipped: true, equipped_slot: "weapon", value_lt: 50, appraised_lt: 50 })],
        playerId: "p_me",
        sealedScreen: true,
        stoneMode: "plain",
        lang: "en",
      }),
    );
    assert.ok(floorHtml.includes("ITEM_CARD_VIEW:Phoenix Hairpin"));
    assert.ok(floorHtml.includes('data-testid="auction-lot-power-pill"'));
    assert.ok(floorHtml.includes('data-testid="auction-lot-fit-pill"'));
    assert.ok(floorHtml.includes('data-testid="auction-lot-equipped-compare"'));

    const bannerHtml = renderToStaticMarkup(
      React.createElement(AuctionLiveBanner, {
        activeSession: { place_name: "Jade Hall", year: 1200, season: 0, status: "open", sealed_screen: true, specialty_categories: ["artifact"] },
        entryBlocked: false,
        entryUnverified: false,
        lotCount: 3,
        onRequestLeave: () => {},
        lang: "en",
      }),
    );
    assert.ok(bannerHtml.includes('data-testid="auction-sealed-screen-pill"'));
    assert.ok(bannerHtml.includes('data-testid="auction-venue-specialty-pill"'));
    assert.ok(bannerHtml.includes('data-testid="btn-auction-banner-leave"'));

    const logHtml = renderToStaticMarkup(
      React.createElement(AuctionBidLogSection, {
        entries: [
          { bidder_id: "npc_1", amount: 100, opening: true },
          { bidder_id: "npc_2", amount: 150, spite_bid: true },
        ],
        playerId: "p_me",
        sealedScreen: false,
        stoneMode: "plain",
        lang: "en",
        defaultExpanded: true,
      }),
    );
    const idx150 = logHtml.indexOf("150");
    const idx100 = logHtml.indexOf("100");
    assert.ok(idx150 > 0 && idx100 > idx150, "Bidding log must render newest-first");
    assert.ok(logHtml.includes("Rival Spite Bid!"));

    assert.equal(findNextStarredLotIndex([lot, { ...lot, lot_id: "l2", item_id: "i2", watched: true }], 0, new Set()), 1);

    const bounds = computeConsignBounds(makeInvItem({ appraised_lt: 1000, set_id: null, rarity: 2 }), "2000");
    assert.equal(bounds.overNpcCap, true);
    const consignHtml = renderToStaticMarkup(
      React.createElement(AuctionConsignBar, {
        consignableItems: [makeInvItem({ id: "i9", appraised_lt: 1000, set_id: null, rarity: 2 })],
        activeConsignItem: "i9",
        onChangeConsignItem: () => {},
        reserveDraft: "2000",
        onChangeReserveDraft: () => {},
        activeAuctionId: "c1",
        activeSessionStatus: "announced",
        isAtAuctionHouse: true,
        busyCmd: false,
        lang: "en",
        onRunAction: async () => {},
      }),
    );
    assert.ok(consignHtml.includes('data-testid="auction-consign-over-cap-warning"'));
  });
});

describe("Wave 25b — Barter Window Parity", () => {
  it("gates Commit Barter on Propose & Appraise Barter (idle/stale/short_by/cargo_ok) and renders Cancel-first confirm", () => {
    const appraisal = computeBarterProposalAppraisal({
      giveItems: [{ item_id: "g1", name: "Natal Blade", category: "artifact", value_lt: 200, wtp_mult: 1.0, is_natal: true }],
      takeItems: [{ item_id: "t1", name: "Lotus Manual", category: "cong_phap", value_lt: 300, ask_mult: 1.0, weight_unit: 5 }],
      carryWeight: 28,
      cargoCap: 30,
    });
    assert.equal(appraisal.v_npc_received, 200);
    assert.equal(appraisal.v_npc_ask_total, 300);
    assert.equal(appraisal.cargo_ok, false);
    assert.ok(appraisal.warnings.includes("natal_treasure"));

    const fairnessShort = evaluateAppraisedBarterFairness(appraisal, "fresh", 0, 0);
    assert.equal(fairnessShort.shortBy, 100);
    assert.equal(fairnessShort.willAccept, false);
    assert.equal(fairnessShort.cargoOk, false);

    const idleGuard = resolveBarterCommitGuard({
      baseBlockedReason: null,
      phase: "idle",
      appraisal: null,
      fairness: evaluateAppraisedBarterFairness(null, "idle", 0, 0),
      lang: "en",
    });
    assert.ok(idleGuard !== null && idleGuard.includes("Propose & Appraise Barter"));

    const staleGuard = resolveBarterCommitGuard({
      baseBlockedReason: null,
      phase: "stale",
      appraisal,
      fairness: fairnessShort,
      lang: "en",
    });
    assert.ok(staleGuard !== null && staleGuard.includes("stale"));

    const confirmHtml = renderToStaticMarkup(
      React.createElement(BarterConfirmPanel, {
        giveNames: ["Natal Blade"],
        takeNames: ["Lotus Manual"],
        receivingManual: true,
        bootDirection: "player",
        bootAmountLt: 100,
        offerTotalLt: 300,
        askTotalLt: 300,
        warnings: ["natal_treasure", "forbidden_leak"],
        busy: false,
        lang: "en",
        onCancel: () => {},
        onConfirm: () => {},
      }),
    );
    assert.ok(confirmHtml.includes('data-testid="barter-commit-confirm"'));
    assert.ok(confirmHtml.includes('data-testid="barter-confirm-manual-warning"'));
    assert.ok(confirmHtml.includes("0.55×"));
    assert.ok(confirmHtml.includes('data-testid="barter-confirm-natal-warning"'));
    assert.ok(confirmHtml.includes('data-testid="barter-confirm-forbidden-warning"'));
    assert.ok(confirmHtml.indexOf('data-testid="btn-barter-commit-cancel"') < confirmHtml.indexOf('data-testid="btn-barter-commit-confirm"'));

    const partnerPanelHtml = renderToStaticMarkup(
      React.createElement(BarterPartnerPanel, {
        data: {
          partner_id: "p2",
          partner_name: "Elder Li",
          partner_attitude: 15,
          partner_realm_index: 2,
          partner_age: 60,
          partner_cash_max: 200,
          partner_ids: ["p2"],
          peers: [{ person_id: "p2", name: "Elder Li", realm_index: 2, age: 60 }],
          player_balance: 500,
          player_items: [],
          partner_items: [],
        },
        activePartnerId: "p2",
        activePartnerLabel: "Elder Li",
        isHostActivePartner: true,
        loading: false,
        giveSum: 200,
        takeSum: 300,
        giveCount: 1,
        takeCount: 1,
        effectiveBootDir: "player",
        activeBootDraft: "",
        maxBootForDir: 500,
        maxPlayerBoot: 500,
        maxNpcBoot: 0,
        clampedPlayerBoot: 0,
        clampedNpcBoot: 0,
        playerBoot: 0,
        npcBoot: 0,
        effectiveGive: 200,
        effectiveTake: 300,
        totalVolume: 500,
        balancePct: 40,
        isAcceptable: false,
        commitBlockedReason: null,
        advisoryUnderOffer: true,
        appraisalPhase: "stale",
        appraisalResult: appraisal,
        disabledAll: false,
        lang: "en",
        onSelectBootDir: () => {},
        onChangeBootDraft: () => {},
        onBlurBootDraft: () => {},
        onMatchBalance: () => {},
        onProposeAppraise: () => {},
        onCommitBarter: () => {},
        onAutoBalance: () => {},
        onResetOffer: () => {},
      }),
    );
    assert.ok(partnerPanelHtml.includes('data-testid="btn-barter-propose-appraise"'));
    assert.ok(partnerPanelHtml.includes('data-phase="stale"'));
    assert.match(partnerPanelHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-barter-commit"/);
  });

  it("renders Dual-Column Tier-1 Buy/Sell with exact item IDs (never lot_id: null), cargo check & ItemCardView inspector", () => {
    const buyCmd = buildBarterTier1Command({ partnerId: "p9", side: "buy", itemId: "npc_herb_1", qty: 3 });
    assert.equal(buyCmd.op, "barter_tier1");
    assert.equal(buyCmd.auction_id, "p9");
    assert.equal(buyCmd.lot_id, "npc_herb_1");
    assert.equal(buyCmd.bid_lt, 3);

    const sellCmd = buildBarterTier1Command({ partnerId: "p9", side: "sell", itemId: "my_pill_2", qty: 2 });
    assert.equal(sellCmd.op, "barter_tier1_sell");
    assert.equal(sellCmd.lot_id, "my_pill_2");

    const cargoRefusal = computeBarterTier1Quote({
      item: { id: "npc_h1", name: "Ngưng Khí Thảo", kind: "herb", grade: 1, rarity: 0, qty: 5, value_lt: 10, weight_unit: 2 },
      side: "buy",
      qty: 3,
      attitude: 10,
      haggled: false,
      playerBalance: 500,
      npcBalance: 200,
      carryWeight: 28,
      cargoCap: 30,
      lang: "en",
    });
    assert.equal(cargoRefusal.cargoFull, true);
    assert.equal(cargoRefusal.cargoShortfall, 4);

    const t1Html = renderToStaticMarkup(
      React.createElement(BarterTier1Pane, {
        partnerLabel: "Sư Huynh",
        isHostActivePartner: true,
        activePartnerId: "p9",
        partnerAttitude: 10,
        playerBalance: 500,
        npcBalance: 200,
        carryWeight: 29,
        cargoCap: 30,
        npcTier1Goods: [{ id: "npc_h1", name: "Ngưng Khí Thảo", kind: "herb", grade: 1, rarity: 0, qty: 5, value_lt: 10, weight_unit: 2 }],
        playerTier1Goods: [{ id: "my_p1", name: "Hồi Xuân Đan", kind: "pill", grade: 1, rarity: 1, qty: 2, value_lt: 25, weight_unit: 1 }],
        tier1Qty: 1,
        disabledAll: false,
        lang: "en",
        onChangeTier1Qty: () => {},
        onCommitTier1: () => {},
      }),
    );
    assert.ok(t1Html.includes('data-testid="barter-tier1-buy-col"'));
    assert.ok(t1Html.includes('data-testid="barter-tier1-sell-col"'));
    assert.ok(t1Html.includes('data-testid="barter-t1-buy-item-npc_h1"'));
    assert.ok(t1Html.includes('data-testid="barter-t1-sell-item-my_p1"'));
    assert.ok(t1Html.includes('data-testid="btn-barter-t1-open-inventory"'));

    const sideHtml = renderToStaticMarkup(
      React.createElement(BarterSideColumn, {
        title: "THEIR UNEQUIPPED SURPLUS",
        items: [{ item_id: "it_7", name: "Thunder Spear", category: "artifact", value_lt: 900, delta_power_pct: 14.2, set_progress: "2/3", stage1_fit: "usable_fit", wtp_mult: 1.15 }],
        selectedIds: [],
        emptyText: "Empty",
        lang: "en",
        sideTestId: "barter-col-partner",
        onToggle: () => {},
      }),
    );
    assert.ok(sideHtml.includes('data-testid="barter-power-pill-it_7"'));
    assert.ok(sideHtml.includes('data-testid="barter-fit-pill-it_7"'));
    assert.ok(sideHtml.includes("1.15×"));

    const inspHtml = renderToStaticMarkup(
      React.createElement(BarterSelectedInspector, {
        item: { item_id: "it_7", name: "Thunder Spear", category: "artifact", value_lt: 900, delta_power_pct: 14.2, set_progress: "2/3", stage1_fit: "usable_fit", wtp_mult: 1.15 },
        sideLabel: "Sư Huynh",
        equippedItems: [makeInvItem({ id: "eq1", equipped: true, value_lt: 400, appraised_lt: 400 })],
        lang: "en",
      }),
    );
    assert.ok(inspHtml.includes("ITEM_CARD_VIEW:Thunder Spear"));
    assert.ok(inspHtml.includes('data-testid="barter-inspector-equipped-compare"'));
    assert.ok(inspHtml.includes('data-testid="btn-barter-inspector-copy"'));

    const barterRouteSrc = fs.readFileSync(path.join(WIN_DIR, "barter/route.tsx"), "utf8");
    assert.ok(barterRouteSrc.includes('ev.ctrlKey && ev.key === "Tab"'), "barter/route.tsx must support Ctrl+Tab cycling");
    assert.equal(barterRouteSrc.includes("lot_id: null"), false, "barter/route.tsx must never dispatch lot_id: null");
    assert.ok(barterRouteSrc.includes("normalizeBarterTier1BuyItem"), "barter/route.tsx must normalize Rust BarterItemDto for Tier-1");

    // Wave 27W-3 regression: real Rust BarterItemDto shape never crashes and never double-applies markup
    const rustT1Item = normalizeBarterTier1BuyItem({
      item_id: "i_ore_7",
      name: "Linh Thạch Khoáng",
      category: "ore",
      value_lt: 9,
      qty: 4,
      grade: 0,
      rarity: 0,
    });
    assert.equal(rustT1Item.id, "i_ore_7");
    assert.equal(rustT1Item.kind, "ore");
    assert.equal(rustT1Item.price, 9);
    const rustT1Quote = computeBarterTier1Quote({
      item: rustT1Item, side: "buy", qty: 1, attitude: -10, haggled: false,
      playerBalance: 100, npcBalance: 100, carryWeight: 0, cargoCap: 30, lang: "en",
    });
    assert.equal(rustT1Quote.unitPrice, 9, "must not double-apply markup on server-quoted value_lt");

    const oreSellQuote = computeBarterTier1Quote({
      item: { id: "linh_thach_khoang", template_id: "linh_thach_khoang", name: "Linh Thạch Khoáng", kind: "ore", grade: 0, rarity: 0, qty: 2, value_lt: 10 },
      side: "sell", qty: 1, attitude: 0, haggled: false,
      playerBalance: 100, npcBalance: 100, carryWeight: 0, cargoCap: 30, lang: "en",
    });
    assert.equal(oreSellQuote.unitPrice, 7, "linh_thach_khoang sell must use fixed 7 LT rate");

    const rawBuyQuote = computeBarterTier1Quote({
      item: { id: "h1", name: "Raw Herb", kind: "herb", grade: 1, rarity: 1, qty: 3, value_lt: 20 },
      side: "buy", qty: 1, attitude: -15, haggled: false,
      playerBalance: 100, npcBalance: 100, carryWeight: 0, cargoCap: 30, lang: "en",
    });
    assert.equal(rawBuyQuote.unitPrice, 22, "raw herb buy must use exempt 1.10x rate");

    const auctionRouteSrc = fs.readFileSync(path.join(WIN_DIR, "auction/route.tsx"), "utf8");
    assert.ok(auctionRouteSrc.includes("buildWatchAuctionCommand(activeAuctionId, null)"), "Watch Auction must pass lot_id: null");
    assert.equal(auctionRouteSrc.includes("buildWatchAuctionCommand(activeAuctionId, data.lots[0]?.lot_id ?? null)"), false);
  });
});

describe("Wave 25b — Strict File Size & Hygiene Gates", () => {
  it("enforces <= 550 LOC (barter/route.tsx <= 500), 0 CR, 0 as any, 0 raw #hex/rgb/hsl across market/auction/barter", () => {
    const rawColorRe = /#[0-9a-fA-F]{3,8}\b|\brgba?\(|\bhsla?\(/;
    const asAnyRe = /\bas\s+any\b/;
    for (const dir of ["market", "auction", "barter"]) {
      const fullDir = path.join(WIN_DIR, dir);
      for (const name of fs.readdirSync(fullDir)) {
        if (!name.endsWith(".ts") && !name.endsWith(".tsx")) continue;
        const full = path.join(fullDir, name);
        const raw = fs.readFileSync(full, "utf8");
        const loc = raw.split("\n").length - (raw.endsWith("\n") ? 1 : 0);
        const cap = dir === "barter" && name === "route.tsx" ? 500 : 550;
        assert.ok(loc <= cap, `${dir}/${name}: ${loc} LOC exceeds ${cap}`);
        assert.equal(raw.includes("\r"), false, `${dir}/${name} must use strict LF`);
        assert.equal(asAnyRe.test(raw), false, `${dir}/${name} must have zero as-any casts`);
        assert.equal(rawColorRe.test(raw), false, `${dir}/${name} must have zero raw color literals`);
      }
    }
  });
});
