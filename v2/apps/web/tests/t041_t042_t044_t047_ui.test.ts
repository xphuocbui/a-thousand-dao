/**
 * Wave 5B Lane 4a (`T-041`, `T-042`, `T-044`, `T-047`) comprehensive unit & SSR suite.
 *
 * Covers:
 * - T-041: live `sealed_screen` & `route_eta_seasons`, multi-lot `skip_to_next_starred`,
 *          leader self-bidding block, Cancel-first jump bid confirmation, EN/VI/ZH bid-log LT parsing
 * - T-042: W5B-T042-01 backwards `poolBalanceLt` block removed on Buys (kept strictly on Sells/Pawns),
 *          authoritative `EconomyDetailView` DTO consumption with zero N+1 `market_detail` RPCs,
 *          local buyable T0/T1 stock sorted before remote showcase lots, Can Afford filter & Max Affordable CTA
 * - T-044: authoritative `PlaceDetailView.resonance_pct` & coastal indicator in `PlaceLandPlate`,
 *          server `infra_usage` & `1.25x` overload surcharge, Great Project `public_access` / visitor pass toggle
 *          (zero dead `pay_project_upkeep`), WorksWing `832px` scoped to Works tab + Escape unwind,
 *          distant-target confirmation, collapsed empty Incoming Travelers
 * - T-047: Replant uses plot's own `herb_id` (not stale dropdown), Plant Plan re-sows fallow plots
 *          after Harvest All, opt-in Auto-Harvest & Replant Batching toggle wired to Wave 5A command/state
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
import type {
  AbodeDetailView,
  AuctionLotDto,
  EconomyDetailView,
  PlaceDetailView,
  ProvinceDetailView,
} from "@ttd/bridge-types";

const TSX_STUBS: Readonly<Record<string, string>> = {
  "EntityLink.tsx":
    "export function EntityLink({ label }) { return label ?? null; } export function RichMarkupText({ markup }) { return markup ?? null; }",
  "ItemCardView.tsx":
    "export function ItemCardView({ item }) { return item ? 'ITEM_CARD:' + item.name : null; }",
  "UncontrolledTextInput.tsx":
    "export function UncontrolledTextInput({ placeholder }) { return placeholder ?? null; }",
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
      const stub = TSX_STUBS[path.basename(filePath)];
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
const SRC_UI = path.resolve(HERE, "../src/ui");
const WIN_DIR = path.join(SRC_UI, "windows");
const readUi = (...segs: string[]): string => fs.readFileSync(path.join(SRC_UI, ...segs), "utf8");

// T-041 imports
const {
  buildAuctionLotCompositeId,
  buildSkipToNextStarredCommand,
  buildWatchLotCommand,
  canBidOnAuctionLot,
  collectUpcomingStarredLotIds,
  computeAuctionJumpBidAmount,
  findNextStarredLotIndex,
  isAuctionLotStarred,
  isPlayerAuctionLeader,
  parseAuctionBidLogAmountLt,
  parseAuctionBidLogLine,
} = await import("../src/ui/windows/auction/auction_logic.js");
const { AuctionBidConsole } = await import("../src/ui/windows/auction/AuctionBidConsole.js");
const { AuctionLiveBanner } = await import("../src/ui/windows/auction/AuctionLiveBanner.js");
const { AuctionBidLogSection } = await import("../src/ui/windows/auction/AuctionBidLogSection.js");
const { AuctionLotsManifest } = await import("../src/ui/windows/auction/AuctionLotsManifest.js");

// T-042 imports
const {
  buildMarketListings,
  computeMaxAffordableMarketQty,
  evaluateMarketDetailBuy,
  evaluateMarketSellLiquidity,
  isRemoteShowcaseListing,
} = await import("../src/ui/windows/market/market_helpers.js");
const { filterAndOrderMarketListings } = await import("../src/ui/windows/market/market_hooks.js");
const { MarketDetailPane } = await import("../src/ui/windows/market/MarketDetailPane.js");
const { MarketFilterChrome } = await import("../src/ui/windows/market/MarketFilterChrome.js");
const { MarketSellTab } = await import("../src/ui/windows/market/MarketSellTab.js");
const {
  buildEconomyAggregatedMapsFromDetail,
  evaluateAuctionFeasibility,
  splitServerArbitrageRoutes,
} = await import("../src/ui/windows/economy/economy_catalog_meta.js");
const { EconomyMarketsTab } = await import("../src/ui/windows/economy/EconomySubTabs.js");

// T-044 imports
const { PlaceLandPlate } = await import("../src/ui/components/PlaceLandPlate.js");
const { computeProvinceValues } = await import("../src/ui/windows/provinces/province_works_logic.js");
const {
  ABOVE_PROVINCES_DRAWER_SELECTOR,
  DISTANT_TRAVEL_THRESHOLD_SEASONS,
  isDistantProvinceTravelTarget,
  shouldUnwindProvinceWorksOnEscape,
} = await import("../src/ui/windows/provinces/province_route_helpers.js");
const { ProvinceEconomyTab } = await import("../src/ui/windows/provinces/ProvinceEconomyTab.js");
const { ProvinceOverviewTab } = await import("../src/ui/windows/provinces/ProvinceOverviewTab.js");
const { ProvincePlacesTab } = await import("../src/ui/windows/provinces/ProvincePlacesTab.js");
const { ProvinceProjectsTab } = await import("../src/ui/windows/provinces/ProvinceGreatProjectsSection.js");

// T-047 imports
const {
  buildAbodePlanSelectOptions,
  buildApplyPlantPlanCommand,
  buildPlotReplantCommand,
  buildToggleAutoHarvestReplantCommand,
  resolveEffectivePlantPlanId,
  resolvePlotReplantHerbId,
  resolveReSowPlantPlanId,
  resolveRetreatUntilRipeTargetId,
} = await import("../src/ui/windows/abode/abode_plots_logic.js");
const { AbodePlotsSection } = await import("../src/ui/windows/abode/AbodePlotsSection.js");

function makeLot(overrides: Partial<AuctionLotDto> & { lot_id: string; status: string }): AuctionLotDto {
  return {
    lot_id: overrides.lot_id,
    item_id: overrides.item_id ?? `item_${overrides.lot_id}`,
    name: overrides.name ?? `Lot ${overrides.lot_id}`,
    category: overrides.category ?? "artifact",
    grade: overrides.grade ?? 2,
    reserve_lt: overrides.reserve_lt ?? 100,
    current_bid_lt: overrides.current_bid_lt ?? 0,
    leader_id: overrides.leader_id ?? null,
    leader_name: overrides.leader_name ?? null,
    status: overrides.status,
    watched: overrides.watched ?? false,
    is_player_consigned: overrides.is_player_consigned ?? false,
  };
}

describe("T-041 — Auctions UI (sealed_screen, route ETA, skip_to_next_starred, self-bid block, jump confirm, i18n LT parse)", () => {
  it("reads live sealed_screen & server route_eta_seasons instead of guessing from is_great_seat", () => {
    const sealedTrue = evaluateAuctionFeasibility(
      {
        auction_id: "auc_1",
        place_id: "pl_1",
        place_name: "Jade Pavilion",
        status: "announced",
        year: 205,
        season: 2,
        is_great_seat: false,
        sealed_screen: true,
        route_eta_seasons: 0.4,
        open_lots: 5,
      },
      "pl_other",
      1,
      204,
    );
    assert.equal(sealedTrue.isSilkScreen, true);
    assert.equal(sealedTrue.travelSeasons, 0.4);
    assert.equal(sealedTrue.windowOk, true);

    const sealedFalseOnGreatSeat = evaluateAuctionFeasibility(
      {
        auction_id: "auc_2",
        place_id: "pl_2",
        place_name: "Imperial Hall",
        status: "announced",
        year: 205,
        season: 1,
        is_great_seat: true,
        sealed_screen: false,
        route_eta_seasons: 2.5,
        open_lots: 3,
      },
      "pl_other",
      2,
      204,
    );
    assert.equal(sealedFalseOnGreatSeat.isSilkScreen, false, "explicit sealed_screen=false overrides is_great_seat");
    assert.equal(sealedFalseOnGreatSeat.travelSeasons, 2.5);

    const bannerHtml = renderToStaticMarkup(
      React.createElement(AuctionLiveBanner, {
        activeSession: {
          place_name: "Jade Pavilion",
          status: "open",
          year: 205,
          season: 2,
          is_great_seat: true,
          sealed_screen: true,
          route_eta_seasons: 0.4,
        },
        entryBlocked: false,
        entryUnverified: false,
        lotCount: 4,
        dataSealedScreen: true,
        routeEtaSeasons: 0.4,
        lang: "en",
      }),
    );
    assert.ok(bannerHtml.includes("auction-sealed-screen-pill"), "banner renders live sealed_screen pill");
    assert.ok(bannerHtml.includes("auction-route-eta-pill"), "banner renders server route ETA pill");
    assert.ok(bannerHtml.includes("0.4s"), "banner shows fractional server ETA");
  });

  it("blocks leader self-bidding with clear reason and computes Rust-parity jump bids", () => {
    assert.equal(isPlayerAuctionLeader({ leader_id: "p_self" }, "p_self"), true);
    assert.equal(isPlayerAuctionLeader({ leader_id: "npc_1" }, "p_self"), false);
    assert.equal(isPlayerAuctionLeader({ leader_id: null }, "p_self"), false);

    assert.equal(canBidOnAuctionLot(true, false, false), true);
    assert.equal(canBidOnAuctionLot(true, false, true), false, "leader must not self-bid");
    assert.equal(canBidOnAuctionLot(true, true, false), false, "consignor must not self-bid");

    assert.equal(computeAuctionJumpBidAmount({ reserve_lt: 100, current_bid_lt: 1000, leader_id: "npc_1" }, 0.15), 1150);
    assert.equal(computeAuctionJumpBidAmount({ reserve_lt: 100, current_bid_lt: 1000, leader_id: "npc_1" }, 0.3), 1300);
    assert.equal(computeAuctionJumpBidAmount({ reserve_lt: 200, current_bid_lt: 0, leader_id: null }, 0.15), 230);

    const lot = makeLot({ lot_id: "lot_1", status: "live", current_bid_lt: 500, leader_id: "p_self", leader_name: "Player" });
    const consoleHtml = renderToStaticMarkup(
      React.createElement(AuctionBidConsole, {
        lot,
        minBidVal: 525,
        playerBalance: 2000,
        reservedFeeLt: 50,
        isPlayerLeading: true,
        playerId: "p_self",
        stoneMode: "plain",
        actionsSlot: React.createElement("div", null),
        lang: "en",
      }),
    );
    assert.ok(consoleHtml.includes("auction-already-leader-notice"), "renders clear self-bid block notice");
  });

  it("wires multi-lot skip_to_next_starred & watch_auction commands cleanly", () => {
    const lots: AuctionLotDto[] = [
      makeLot({ lot_id: "lot_0", status: "sold" }),
      makeLot({ lot_id: "lot_1", status: "live" }),
      makeLot({ lot_id: "lot_2", status: "pending" }),
      makeLot({ lot_id: "lot_3", status: "pending", watched: true }),
    ];
    const starred = new Set<string>([
      buildAuctionLotCompositeId(lots[0]!, 0),
      buildAuctionLotCompositeId(lots[1]!, 1),
      buildAuctionLotCompositeId(lots[2]!, 2),
    ]);
    const upcoming = collectUpcomingStarredLotIds(lots, 1, starred);
    assert.deepEqual(upcoming, ["lot_2", "lot_3"]);
    assert.deepEqual(buildSkipToNextStarredCommand("auc_9", upcoming), {
      kind: "auction_extra_op",
      op: "skip_to_next_starred",
      auction_id: "auc_9",
      lot_id: "lot_2,lot_3",
      bid_lt: null,
    });
    assert.deepEqual(buildWatchLotCommand("auc_9", "lot_3", true), {
      kind: "auction_extra_op",
      op: "watch_auction",
      auction_id: "auc_9",
      lot_id: "lot_3",
      bid_lt: null,
      watch: true,
    });

    const stageSrc = readUi("windows/auction/AuctionLiveStage.tsx");
    assert.ok(stageSrc.includes("auction-jump-confirm"), "jump bids use Cancel-first confirmation");
    assert.ok(stageSrc.includes("btn-auction-jump-cancel"));
    assert.ok(stageSrc.includes("btn-auction-jump-confirm"));
    assert.ok(stageSrc.includes("buildSkipToNextStarredCommand"));
  });

  it("parses EN, VI, and ZH localized bid-log LT amounts accurately", () => {
    assert.equal(parseAuctionBidLogAmountLt("Elder Chen bids 1,250 LT on Jade Sword"), 1250);
    assert.equal(parseAuctionBidLogAmountLt("Trưởng Lão Trần ra giá 1.250 linh thạch"), 1250);
    assert.equal(parseAuctionBidLogAmountLt("Hội viên trả 12.500 LT cho đan dược"), 12500);
    assert.equal(parseAuctionBidLogAmountLt("陈长老出价 1,250 灵石"), 1250);
    assert.equal(parseAuctionBidLogAmountLt("神秘贵宾加价 1.5万 灵石"), 15000);
    assert.equal(parseAuctionBidLogAmountLt("No currency mentioned here"), 0);

    const parsedVi = parseAuctionBidLogLine("Tiên tử ra giá 3.400 linh thạch", 0);
    assert.equal(parsedVi.amount, 3400);

    const logHtml = renderToStaticMarkup(
      React.createElement(AuctionBidLogSection, {
        entries: [
          parseAuctionBidLogLine("Trưởng Lão Trần ra giá 1.250 linh thạch", 0),
          parseAuctionBidLogLine("陈长老出价 1.5万 灵石", 1),
        ],
        playerId: "p_self",
        sealedScreen: false,
        stoneMode: "plain",
        lang: "vi",
        defaultExpanded: true,
      }),
    );
    assert.ok(logHtml.includes('data-parsed-amount="1250"'));
    assert.ok(logHtml.includes('data-parsed-amount="15000"'));
  });
});

describe("T-042 — Market & Economy UI (W5B-T042-01, zero N+1 RPCs, local stock first, Can Afford & Max Affordable)", () => {
  it("W5B-T042-01: player Buys never block on low poolBalanceLt, while Sells/Pawns enforce merchant liquidity", () => {
    const buyWithZeroPool = evaluateMarketDetailBuy(
      { source: "bulk", stock: 120, priceLt: 40, maxBuyQty: 10 },
      500,
      3,
      0,
    );
    assert.equal(buyWithZeroPool.refusalReason, null);
    assert.equal(buyWithZeroPool.canAfford, true);
    assert.equal(buyWithZeroPool.roundedTotal, 120);

    const sellBlocked = evaluateMarketSellLiquidity(250, 100);
    assert.equal(sellBlocked.blocked, true);
    assert.equal(sellBlocked.shortfallLt, 150);

    const sellOk = evaluateMarketSellLiquidity(80, 100);
    assert.equal(sellOk.blocked, false);
    assert.equal(sellOk.shortfallLt, 0);

    const listingSpec = { source: "bulk" as const, stock: 10, priceLt: 40, maxBuyQty: 10 };
    assert.equal(computeMaxAffordableMarketQty(listingSpec, 130), 3);
    assert.equal(computeMaxAffordableMarketQty(listingSpec, 500), 10);
    assert.equal(computeMaxAffordableMarketQty(listingSpec, 15), 0);
  });

  it("sorts local buyable T0/T1 stock strictly before remote showcase lots and supports Can Afford filter & Max Affordable CTA", () => {
    const listings = buildMarketListings(
      [
        { good_id: "herb_t1", name: "Spirit Grass", price_lt: 20, price_index: 1.0, stock: 50, max_buy_qty: 10, base_value_lt: 20 },
        { good_id: "elixir_t3", name: "Soul Elixir", price_lt: 900, price_index: 1.0, stock: 5, max_buy_qty: 5, base_value_lt: 900 },
      ],
      [
        {
          item_id: "lot_remote_1",
          name: "Remote Treasure Sword",
          kind: "artifact",
          grade: 4,
          price_lt: 4000,
          place_id: "pl_far",
          place_name: "Distant Seat",
          rarity: 3,
          element: "metal",
        },
      ],
      "en",
    );

    const ctx = { playerLocationId: "pl_here", isLocalMarket: true };
    const remoteLot = listings.find((l) => l.id === "show:lot_remote_1");
    const localBulk = listings.find((l) => l.goodId === "herb_t1");
    assert.ok(remoteLot !== undefined && localBulk !== undefined);
    assert.equal(isRemoteShowcaseListing(remoteLot, ctx), true);
    assert.equal(isRemoteShowcaseListing(localBulk, ctx), false);

    const orderedAfford = filterAndOrderMarketListings(
      listings,
      "all",
      "",
      "default",
      { canAffordOnly: true, playerBalanceLt: 100, ...ctx },
    );
    assert.deepEqual(
      orderedAfford.map((l) => l.id),
      ["bulk:herb_t1"],
      "Can Afford filter excludes 900 LT bulk and 4000 LT remote showcase",
    );

    const orderedAll = filterAndOrderMarketListings(
      listings,
      "all",
      "",
      "price_desc",
      ctx,
    );
    assert.equal(
      orderedAll[orderedAll.length - 1]?.id,
      "show:lot_remote_1",
      "remote showcase lot always sorts after local buyable stock",
    );

    const detailHtml = renderToStaticMarkup(
      React.createElement(MarketDetailPane, {
        listing: localBulk,
        playerBalanceLt: 130,
        poolBalanceLt: 0,
        busy: false,
        marketLabel: "Cloud Market",
        lang: "en",
        onBuy: () => {},
      }),
    );
    assert.ok(detailHtml.includes("btn-market-max-affordable"), "Max Affordable CTA rendered");
    assert.ok(detailHtml.includes("Max Affordable (×6)"), "Max Affordable shows exact computable cap (floor(130/20)=6)");

    const filterHtml = renderToStaticMarkup(
      React.createElement(MarketFilterChrome, {
        tabs: [{ id: "buy", label: "Buy (2)", icon: "/assets/icons/ui/win_market.png" }],
        activeTab: "buy",
        onSelectTab: () => {},
        showFilters: true,
        rawSearch: "",
        onSearchChange: () => {},
        sortMode: "default",
        onSortChange: () => {},
        catFilter: "all",
        onCatChange: () => {},
        canAffordOnly: true,
        canAffordCount: 1,
        onToggleCanAfford: () => {},
        lang: "en",
      }),
    );
    assert.ok(filterHtml.includes("market-filter-can-afford"), "Can Afford filter button rendered");
  });

  it("consumes authoritative EconomyDetailView DTOs directly with ZERO N+1 market_detail RPCs", () => {
    const econRouteSrc = readUi("windows/economy/route.tsx");
    assert.equal(
      /fetchWindowView\s*\([^)]*market_detail/s.test(econRouteSrc),
      false,
      "economy/route.tsx must NOT issue N+1 market_detail RPCs",
    );
    assert.equal(econRouteSrc.includes("multiMarketCache"), false, "stale multiMarketCache removed");

    const maps = buildEconomyAggregatedMapsFromDetail([
      {
        good_id: "herb_t1",
        name: "Spirit Grass",
        base_value_lt: 20,
        avg_price_lt: 24,
        min_price_lt: 18,
        max_price_lt: 32,
        avg_price_index: 1.2,
        min_price_index: 0.9,
        max_price_index: 1.6,
        total_stock: 150,
        max_buy_qty: 20,
        market_count: 2,
        regional_quotes: [
          { market_id: "pl_a", market_label: "Alpha", price_lt: 18, price_index: 0.9, stock: 80, max_buy_qty: 20, base_value_lt: 20 },
          { market_id: "pl_b", market_label: "Beta", price_lt: 32, price_index: 1.6, stock: 70, max_buy_qty: 10, base_value_lt: 20 },
        ],
      },
    ]);
    assert.equal(maps.aggregatedByGoodId.get("herb_t1")?.regionalQuotes.length, 2);
    assert.equal(maps.priceByGoodId.get("herb_t1")?.price_lt, 24);

    const routes = splitServerArbitrageRoutes([
      {
        id: "r_1",
        good_id: "herb_t1",
        good_name: "Spirit Grass",
        origin_market_id: "pl_a",
        origin_label: "Alpha",
        dest_market_id: "pl_b",
        dest_label: "Beta",
        buy_unit_lt: 18,
        sell_unit_lt: 32,
        tariff_pct: 7.5,
        travel_seasons: 1.5,
        unit_net_profit_lt: 11.2,
        max_qty: 10,
        wallet_capped: false,
        total_net_profit_lt: 112,
        net_profit_per_season_lt: 74.6,
        blocker: null,
        executable: true,
      },
      {
        id: "r_2",
        good_id: "ore_t2",
        good_name: "Mystic Iron",
        origin_market_id: "pl_a",
        origin_label: "Alpha",
        dest_market_id: "pl_c",
        dest_label: "Gamma",
        buy_unit_lt: 120,
        sell_unit_lt: 200,
        tariff_pct: 7.5,
        travel_seasons: 2.0,
        unit_net_profit_lt: 65,
        max_qty: 0,
        wallet_capped: true,
        total_net_profit_lt: 0,
        net_profit_per_season_lt: 0,
        blocker: "wallet_blocked",
        executable: false,
      },
    ]);
    assert.equal(routes.executable.length, 1);
    assert.equal(routes.hypothetical.length, 1);
    assert.equal(routes.executable[0]?.netProfitPerSeasonLt, 74.6);

    const econData: EconomyDetailView = {
      total_money_m: 150000,
      player_balance: 500,
      ledger_gap: 0,
      market_count: 1,
      sect_treasury_count: 1,
      spreads: [],
      conservation: { label_key: "money_m", total: 150000, steps: [] },
      sect_treasuries: [],
      player_market_id: "pl_a",
      player_market_name: "Alpha Market",
      player_cargo_free_wt: 50,
      market_summaries: [
        {
          market_id: "pl_a",
          name: "Alpha Market",
          region_id: "r_1",
          hub_place_id: "pl_a",
          price_index: 1.04,
          pool_balance_lt: 15000,
          pool_spendable_lt: 12000,
          listed_goods_count: 9,
          showcase_count: 2,
          chronic_shortages: ["herb_t1"],
          war_severed_links: 0,
          route_eta_seasons: 0.5,
        },
      ],
      aggregated_goods: [],
      arbitrage_routes: [],
    };

    const marketsHtml = renderToStaticMarkup(
      React.createElement(EconomyMarketsTab, {
        lang: "en",
        data: econData,
      }),
    );
    assert.ok(marketsHtml.includes("Alpha Market"));
    assert.ok(marketsHtml.includes("12.0K LT"), "renders server pool_spendable_lt");
    assert.ok(marketsHtml.includes("0.5s"), "renders server route_eta_seasons");
  });
});

describe("T-044 — Provinces & PlaceLandPlate (resonance_pct, coastal, infra overload 1.25x, GP pass, WorksWing & Escape, distant travel, collapsed travelers)", () => {
  const samplePlace: PlaceDetailView = {
    place_id: "pl_seat",
    name: "Azure Bay",
    place_kind: "harbor_city",
    biome: "coastal",
    province_id: "v1",
    region_id: "r1",
    owner_sect_id: "sect_1",
    owner_sect_name: "Tide Sect",
    tile: [10, 12],
    qi_density: 1.5,
    danger: 2.0,
    is_famous: true,
    has_market: true,
    resident_count: 14,
    residents_sample: [],
    great_project_id: null,
    residents: [],
    clues: [],
    element_shares: { moc: 15, hoa: 10, tho: 15, kim: 20, thuy: 40 },
    resonance_pct: 82,
  };

  const sampleProvince: ProvinceDetailView = {
    province_id: "v1",
    name: "East Bay",
    region_id: "r1",
    region_name: "Sea Region",
    owner_sect_id: "sect_1",
    owner_sect_name: "Tide Sect",
    population: 12000,
    tax_base: 45,
    infra: 8,
    infra_usage: 12,
    infra_overloaded: true,
    infra_surcharge_mult: 1.25,
    is_coastal: true,
    seat_place_id: "pl_seat",
    seat_tile: [10, 12],
    places: [
      { id: "pl_seat", name: "Azure Bay", kind: "harbor_city", density: 1.5, danger: 2, tile: [10, 12], has_market: true, is_famous: true, resident_count: 14 },
    ],
    buildings: [],
    great_projects: [
      {
        id: "gp_1",
        name: "Grand Beacon",
        kind: "hai_de",
        place_id: "pl_seat",
        stage: 2,
        standing_state: "intact",
        pool_lt: 600,
        target_cost_lt: 1000,
        needs_repair: false,
        founder_sect_id: "sect_other",
        public_access: true,
        access_fee_lt: 50,
        player_pass_active: false,
      },
    ],
    breakdowns: [],
    buildable_kinds: [],
    slots_used: 1,
    slots_cap: 4,
    incoming_travelers: [],
  };

  it("consumes authoritative PlaceDetailView.resonance_pct (mortal & Observer null) and coastal badge in PlaceLandPlate", () => {
    const mortalHtml = renderToStaticMarkup(
      React.createElement(PlaceLandPlate, { place: samplePlace, isCoastal: true, lang: "en" }),
    );
    assert.ok(mortalHtml.includes("land-plate-resonance-value"));
    assert.ok(mortalHtml.includes("82%"));
    assert.ok(mortalHtml.includes("land-plate-coastal-badge"));

    const observerHtml = renderToStaticMarkup(
      React.createElement(PlaceLandPlate, {
        place: { ...samplePlace, resonance_pct: null },
        isCoastal: false,
        lang: "en",
      }),
    );
    assert.ok(observerHtml.includes("land-plate-resonance-observer"), "null resonance_pct renders Observer neutral indicator");
    assert.equal(observerHtml.includes("land-plate-coastal-badge"), false);
  });

  it("surfaces server infra_usage & 1.25x overload surcharge, Great Project visitor pass toll, and zero pay_project_upkeep", () => {
    const vals = computeProvinceValues(sampleProvince);
    assert.equal(vals.infraUsage, 12);
    assert.equal(vals.infraOverloaded, true);
    assert.equal(vals.infraSurchargeMult, 1.25);
    assert.equal(vals.isCoastal, true);

    const econHtml = renderToStaticMarkup(
      React.createElement(ProvinceEconomyTab, { province: sampleProvince, lang: "en" }),
    );
    assert.ok(econHtml.includes("province-infra-overload-badge"));
    assert.ok(econHtml.includes("1.25"));
    assert.ok(econHtml.includes("province-economy-coastal-badge"));

    const gpHtml = renderToStaticMarkup(
      React.createElement(ProvinceProjectsTab, {
        province: sampleProvince,
        playerId: "p_visitor",
        playerSectId: "sect_visitor",
        playerBalanceLt: 500,
        ownsProvince: false,
        lang: "en",
        busy: false,
        onProjectAction: () => {},
        onToggleAccess: () => {},
        onToggleVisitorPass: () => {},
      }),
    );
    assert.ok(gpHtml.includes("gp-access-fee-gp_1"), "visitor pass fee rendered");
    assert.ok(gpHtml.includes("btn-gp-pass-gp_1"), "visitor pass toggle button rendered");

    for (const fname of fs.readdirSync(path.join(WIN_DIR, "provinces"))) {
      if (!fname.endsWith(".ts") && !fname.endsWith(".tsx")) continue;
      const src = readUi("windows/provinces", fname);
      assert.equal(src.includes("pay_project_upkeep"), false, `${fname} must not call dead pay_project_upkeep`);
    }
  });

  it("scopes WorksWing widening to Works tab with Escape unwind, confirms distant travel, and collapses empty Incoming Travelers", () => {
    assert.equal(DISTANT_TRAVEL_THRESHOLD_SEASONS, 2);
    assert.equal(isDistantProvinceTravelTarget(3, true), true);
    assert.equal(isDistantProvinceTravelTarget(1, true), false);
    assert.equal(isDistantProvinceTravelTarget(null, false), true);
    assert.equal(isDistantProvinceTravelTarget(null, true), false);

    const routeSrc = readUi("windows/provinces/route.tsx");
    assert.ok(routeSrc.includes('setWingOpen(activeTab === "works")'), "WorksWing 832px widening scoped strictly to Works tab");
    assert.ok(routeSrc.includes("useModalEscLayer"), "Escape unwinds WorksWing and distant-travel confirmation");
    assert.ok(routeSrc.includes("province-distant-travel-confirm"));

    const emptyTravelersHtml = renderToStaticMarkup(
      React.createElement(ProvincePlacesTab, {
        province: sampleProvince,
        seatPlaceDetail: samplePlace,
        playerLocationId: "pl_seat",
        playerInProvince: true,
        lang: "en",
        busy: false,
        onJumpTile: () => {},
        travelEtaSeasons: () => 0,
        onTravelPlace: () => {},
        onExploreProvince: () => {},
      }),
    );
    assert.ok(emptyTravelersHtml.includes('aria-expanded="false"'), "empty Incoming Travelers starts collapsed");
    assert.equal(emptyTravelersHtml.includes("province-travelers-list"), false);
  });
});

describe("T-047 — Spirit Field Replant, Plant Plan re-sow & Auto-Harvest Batching (`AbodePlotsSection` ONLY)", () => {
  it("re-sows the plot's own herb_id on Replant (ignoring dropdown activeHerb) and builds Plant Plan / Auto-Batch commands", () => {
    assert.equal(resolvePlotReplantHerbId({ herb_id: "ngung_khi_thao" }), "ngung_khi_thao");
    assert.equal(resolvePlotReplantHerbId({ herb_id: null }), null);

    const replantCmd = buildPlotReplantCommand("pl_home", { plot_index: 2, herb_id: "hoa_linh_chi" });
    assert.deepEqual(replantCmd, {
      kind: "abode_op",
      op: "harvest_and_replant",
      place_id: "pl_home",
      work_id: null,
      herb_id: "hoa_linh_chi",
      plot_index: 2,
      seasons: null,
    });

    assert.equal(resolveEffectivePlantPlanId("", "tu_khi_dan", "ngung_khi_thao"), "tu_khi_dan");
    assert.equal(resolveEffectivePlantPlanId("truc_co_dan", "tu_khi_dan", "ngung_khi_thao"), "tu_khi_dan");
    assert.equal(resolveEffectivePlantPlanId("truc_co_dan", "tu_khi_dan", "ngung_khi_thao", true), "truc_co_dan");
    assert.equal(resolveEffectivePlantPlanId("", null, "ngung_khi_thao"), "ngung_khi_thao");
    assert.equal(resolveReSowPlantPlanId("hoa_linh_chi", "truc_co_dan", "ngung_khi_thao"), "hoa_linh_chi");
    assert.deepEqual(buildAbodePlanSelectOptions(["truc_co_dan", "ngung_nguyen_dan"], "hoa_linh_chi"), [
      "hoa_linh_chi",
      "truc_co_dan",
      "ngung_nguyen_dan",
    ]);

    assert.deepEqual(buildApplyPlantPlanCommand("pl_home", "tu_khi_dan"), {
      kind: "abode_op",
      op: "apply_plant_plan",
      place_id: "pl_home",
      work_id: "tu_khi_dan",
      herb_id: null,
      plot_index: null,
      seasons: null,
    });

    assert.deepEqual(buildToggleAutoHarvestReplantCommand("pl_home", true), {
      kind: "abode_op",
      op: "set_auto_harvest_replant",
      place_id: "pl_home",
      work_id: "true",
      herb_id: null,
      plot_index: null,
      seasons: null,
    });

    assert.equal(
      resolveRetreatUntilRipeTargetId({
        nearestUnripeHerbId: "herb_a",
        effectivePlanId: "tu_khi_dan",
        autoHarvestReplant: true,
        activeHerb: "herb_b",
      }),
      "tu_khi_dan",
    );
  });

  it("renders Replant per-plot button, fallow Re-sow Plan button, and Auto-Harvest & Replant Batching switch + receipt", () => {
    const abodeData: AbodeDetailView = {
      has_abode: true,
      abode_grade: 2,
      abode_slot: "abode_1",
      place_id: "pl_home",
      place_name: "Jade Grotto",
      qi_density: 1.4,
      array_level: 1,
      unpaid_seasons: 0,
      player_balance: 500,
      price_mult: 1.0,
      is_rented: false,
      can_leave_abode: true,
      works: [],
      plots: [
        { plot_index: 0, herb_id: "hoa_linh_chi", herb_name: "Fire Ganoderma", progress: 1, ripe: true, seasons_left: 0 },
        { plot_index: 1, herb_id: null, herb_name: "", progress: 0, ripe: false, seasons_left: 0 },
      ],
      known_herbs: ["ngung_khi_thao", "hoa_linh_chi"],
      active_plant_plan: "tu_khi_dan",
      auto_harvest_replant: true,
      last_auto_harvested: 2,
      last_auto_replanted: 2,
    };

    const html = renderToStaticMarkup(
      React.createElement(AbodePlotsSection, {
        data: abodeData,
        lang: "en",
        activeHerb: "ngung_khi_thao",
        onSelectHerb: () => {},
        recipeIds: ["tu_khi_dan"],
        activeRecipe: "tu_khi_dan",
        onSelectRecipe: () => {},
        busyCmd: false,
        onRunAction: async () => {},
      }),
    );

    assert.ok(html.includes("btn-abode-replant-0"));
    assert.ok(html.includes("btn-abode-resow-plan"), "Re-sow Plan CTA shown when fallow plots exist");
    assert.ok(html.includes("abode-active-plant-plan-badge"));
    assert.ok(html.includes("abode-auto-batch-card"));
    assert.ok(html.includes('data-testid="btn-abode-auto-harvest-toggle"'));
    assert.ok(html.includes('aria-checked="true"'));
    assert.ok(html.includes("abode-auto-batch-receipt"));

    const plotsSrc = readUi("windows/abode/AbodePlotsSection.tsx");
    assert.ok(plotsSrc.includes("herb_id: resolvePlotReplantHerbId(plot)"), "Replant binds plot.herb_id, never activeHerb");
  });
});

describe("Wave 5B Lane 4a hygiene gate (LOC <= 550, pure LF, zero banned patterns)", () => {
  const TOUCHED_PROD_FILES = [
    "windows/auction/auction_bid_helpers.ts",
    "windows/auction/auction_logic.ts",
    "windows/auction/AuctionLiveBanner.tsx",
    "windows/auction/AuctionBidConsole.tsx",
    "windows/auction/AuctionBidLogSection.tsx",
    "windows/auction/AuctionLiveStage.tsx",
    "windows/auction/AuctionLotsManifest.tsx",
    "windows/auction/route.tsx",
    "windows/market/market_logic.ts",
    "windows/market/market_helpers.ts",
    "windows/market/market_hooks.ts",
    "windows/market/MarketHeaderBar.tsx",
    "windows/market/MarketDetailPane.tsx",
    "windows/market/MarketFilterChrome.tsx",
    "windows/market/MarketListPane.tsx",
    "windows/market/MarketSellTab.tsx",
    "windows/market/MarketSellDetailPane.tsx",
    "windows/market/MarketNetworkTabs.tsx",
    "windows/market/route.tsx",
    "windows/economy/economy_catalog_meta.ts",
    "windows/economy/EconomyArbitrageAuctionsTabs.tsx",
    "windows/economy/EconomySubTabs.tsx",
    "windows/economy/route.tsx",
    "windows/provinces/province_works_logic.ts",
    "windows/provinces/province_route_helpers.ts",
    "windows/provinces/ProvinceOverviewTab.tsx",
    "windows/provinces/ProvinceEconomyTab.tsx",
    "windows/provinces/ProvincePlacesTab.tsx",
    "windows/provinces/ProvinceWorksTab.tsx",
    "windows/provinces/ProvinceGreatProjectsSection.tsx",
    "windows/provinces/route.tsx",
    "windows/abode/abode_plots_logic.ts",
    "windows/abode/AbodePlotsSection.tsx",
    "components/PlaceLandPlate.tsx",
  ];

  it("keeps every touched prod TS/TSX file <= 550 LOC, pure LF (CR=0), and zero as-any / ts-ignore / raw hex / native HTML title=", () => {
    const NATIVE_HTML_TITLE_RE =
      /<(?:button|div|span|a|img|section|article|input|select|label|td|th|p|li|ul|nav|aside|header|footer|h[1-6])\b[^>]*\btitle=/;
    for (const rel of TOUCHED_PROD_FILES) {
      const raw = readUi(rel);
      const lines = raw.split("\n").length;
      assert.equal(raw.includes("\r"), false, `${rel} contains CR characters`);
      assert.ok(lines <= 550, `${rel} has ${lines} lines (limit <= 550)`);
      assert.equal(/\bas\s+any\b/.test(raw), false, `${rel} uses 'as any'`);
      assert.equal(/\bas\s+unknown\s+as\b/.test(raw), false, `${rel} uses 'as unknown as'`);
      assert.equal(/@ts-(ignore|expect-error|nocheck)/.test(raw), false, `${rel} uses @ts-* suppression`);
      assert.equal(NATIVE_HTML_TITLE_RE.test(raw), false, `${rel} contains native HTML title= attribute (RC-W5B4A-04)`);
    }
  });
});

describe("Wave 5B Step 3 Remediation Contracts (TEST-W5B4A-01..10)", () => {
  it("TEST-W5B4A-01: persisted active_plant_plan is never shadowed by abode/route.tsx recipeIds[0] fallback", () => {
    assert.equal(
      resolveEffectivePlantPlanId("truc_co_dan", "ngung_nguyen_dan", "ngung_khi_thao"),
      "ngung_nguyen_dan",
    );
    assert.equal(
      resolveEffectivePlantPlanId("truc_co_dan", "ngung_nguyen_dan", "ngung_khi_thao", true),
      "truc_co_dan",
    );
    assert.equal(
      resolveReSowPlantPlanId("hoa_linh_chi", "truc_co_dan", "ngung_khi_thao"),
      "hoa_linh_chi",
    );

    const recipeMetaMap = new Map([
      ["truc_co_dan", { id: "truc_co_dan", name: "Trúc Cơ Đan", desc: "", mainHerb: "thanh_tam_lien", mainQty: 2, minAge: 50, yieldQty: 1 }],
      ["ngung_nguyen_dan", { id: "ngung_nguyen_dan", name: "Ngưng Nguyên Đan", desc: "", mainHerb: "hoa_linh_chi", mainQty: 3, minAge: 100, yieldQty: 2 }],
    ]);
    const baseAbode: AbodeDetailView = {
      has_abode: true,
      abode_grade: 2,
      abode_slot: "abode_1",
      place_id: "pl_home",
      place_name: "Jade Grotto",
      qi_density: 1.5,
      array_level: 1,
      unpaid_seasons: 0,
      player_balance: 500,
      price_mult: 1.0,
      is_rented: false,
      can_leave_abode: true,
      works: [],
      plots: [{ plot_index: 0, herb_id: null, herb_name: "", progress: 0, ripe: false, seasons_left: 0 }],
      known_herbs: ["ngung_khi_thao", "hoa_linh_chi"],
      active_plant_plan: "ngung_nguyen_dan",
      auto_harvest_replant: false,
      last_auto_harvested: 0,
      last_auto_replanted: 0,
    };
    const htmlSavedInList = renderToStaticMarkup(
      React.createElement(AbodePlotsSection, {
        data: baseAbode,
        lang: "en",
        activeHerb: "ngung_khi_thao",
        onSelectHerb: () => {},
        recipeIds: ["truc_co_dan", "ngung_nguyen_dan"],
        activeRecipe: "truc_co_dan",
        onSelectRecipe: () => {},
        recipeMetaMap,
        busyCmd: false,
        onRunAction: async () => {},
      }),
    );
    assert.ok(htmlSavedInList.includes('<option value="ngung_nguyen_dan" selected="">'), "persisted plan selected over recipeIds[0]");
    assert.equal(htmlSavedInList.includes('<option value="truc_co_dan" selected="">'), false);
    assert.ok(htmlSavedInList.includes("Hỏa Linh Chi"), "Main Herb projection reflects persisted ngung_nguyen_dan");

    const htmlSavedNotInList = renderToStaticMarkup(
      React.createElement(AbodePlotsSection, {
        data: { ...baseAbode, active_plant_plan: "hoa_linh_chi" },
        lang: "en",
        activeHerb: "ngung_khi_thao",
        onSelectHerb: () => {},
        recipeIds: ["truc_co_dan", "ngung_nguyen_dan"],
        activeRecipe: "truc_co_dan",
        onSelectRecipe: () => {},
        recipeMetaMap,
        busyCmd: false,
        onRunAction: async () => {},
      }),
    );
    assert.ok(htmlSavedNotInList.includes('<option value="hoa_linh_chi" selected="">'), "out-of-list persisted plan synthesized & selected");
  });

  it("TEST-W5B4A-02: AuctionLiveStage has strictly 1 ttd-btn-gold CTA and 0 ttd-btn-commit tokens", () => {
    const stageSrc = readUi("windows/auction/AuctionLiveStage.tsx");
    const goldMatches = stageSrc.match(/ttd-btn-gold/g) ?? [];
    const commitMatches = stageSrc.match(/ttd-btn-commit/g) ?? [];
    assert.equal(goldMatches.length, 1, `Expected strictly 1 ttd-btn-gold in AuctionLiveStage.tsx, got ${goldMatches.length}`);
    assert.equal(commitMatches.length, 0, "AuctionLiveStage.tsx must never use ttd-btn-commit");
  });

  it("TEST-W5B4A-04: SSR of MarketSellTab, ProvinceOverviewTab, ProvincePlacesTab emits zero native title= attrs and NIT-02 wraps GP pass button", () => {
    const sellHtml = renderToStaticMarkup(
      React.createElement(MarketSellTab, {
        items: [
          {
            id: "pb_spent",
            name: "Spent Talisman",
            kind: "talisman",
            template_id: null,
            element: "hoa",
            grade: 3,
            rarity: 3,
            qty: 1,
            value_lt: 400,
            equipped: false,
            equipped_slot: null,
            bound: false,
            controlled: true,
            overflow: false,
            set_id: null,
            stat_labels: [],
            reserved: false,
            consigned: false,
            is_natal: false,
            is_phu_bao: true,
            is_non_fungible: true,
            fence_eligible: false,
            consign_eligible: false,
            charges: 0,
            max_charges: 3,
            appraised_lt: 0,
          },
        ],
        poolSpendableLt: 50,
        foldedSearch: "",
        catFilter: "all",
        sortMode: "default",
        busy: false,
        lang: "en",
        onSell: () => {},
        onSellCollector: () => {},
      }),
    );
    assert.equal(sellHtml.includes(" title="), false, "MarketSellTab must not render native HTML title=");

    const provFixture: ProvinceDetailView = {
      province_id: "v1",
      name: "East Bay",
      region_id: "r1",
      region_name: "Sea Region",
      owner_sect_id: "sect_1",
      owner_sect_name: "Tide Sect",
      population: 1000,
      tax_base: 20,
      infra: 5,
      seat_place_id: "pl_seat",
      seat_tile: [1, 2],
      places: [{ id: "pl_seat", name: "Azure Bay", kind: "town", density: 1.2, danger: 1, tile: [1, 2], has_market: true, is_famous: false, resident_count: 10 }],
      buildings: [],
      great_projects: [],
      breakdowns: [],
      buildable_kinds: [],
      slots_used: 0,
      slots_cap: 3,
    };
    const overviewHtml = renderToStaticMarkup(
      React.createElement(ProvinceOverviewTab, {
        province: provFixture,
        staticMeta: null,
        seatPlace: provFixture.places[0]!,
        atSeatPlace: true,
        playerInProvince: false,
        busy: false,
        lang: "en",
        onTravelSeat: () => {},
        onExploreProvince: () => {},
      }),
    );
    assert.equal(overviewHtml.includes(" title="), false, "ProvinceOverviewTab must not render native HTML title=");

    const placesHtml = renderToStaticMarkup(
      React.createElement(ProvincePlacesTab, {
        province: provFixture,
        playerLocationId: "pl_seat",
        playerInProvince: false,
        lang: "en",
        busy: false,
        onJumpTile: () => {},
        onTravelPlace: () => {},
        onExploreProvince: () => {},
      }),
    );
    assert.equal(placesHtml.includes(" title="), false, "ProvincePlacesTab must not render native HTML title=");

    const gpSrc = readUi("windows/provinces/ProvinceGreatProjectsSection.tsx");
    assert.ok(gpSrc.includes("ui:prov:gp-pass:${gp.id}"), "NIT-02 wraps disabled GP visitor pass button in reasonTipSpan");
  });

  it("TEST-W5B4A-05: Works tab unwinds on document Escape without pushing non-modal Works onto modal escLayers, and inner confirms register useModalEscLayer", () => {
    const cleanEsc = {
      key: "Escape",
      defaultPrevented: false,
      worksOpen: true,
      imeComposing: false,
      textInputActive: false,
      modalEscLayerOpen: false,
      windowTooltipOpen: false,
      higherSurfaceVisible: false,
      placesPanelFocused: false,
    };
    assert.equal(shouldUnwindProvinceWorksOnEscape(cleanEsc), true);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, key: "F1" }), false);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, defaultPrevented: true }), false);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, worksOpen: false }), false);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, imeComposing: true }), false);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, textInputActive: true }), false);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, modalEscLayerOpen: true }), false);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, windowTooltipOpen: true }), false);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, higherSurfaceVisible: true }), false);
    assert.equal(shouldUnwindProvinceWorksOnEscape({ ...cleanEsc, placesPanelFocused: true }), false);
    assert.equal(ABOVE_PROVINCES_DRAWER_SELECTOR.includes("window-host-drawer"), false, "must never self-match window-host-drawer");

    const provRouteSrc = readUi("windows/provinces/route.tsx");
    assert.equal(/useModalEscLayer\([^\n]*(?:activeTab\s*===\s*"works"|worksWing\.open)/.test(provRouteSrc), false, "Works tab must NOT register useModalEscLayer");
    assert.ok(provRouteSrc.includes('document.addEventListener("keydown", onWorksEsc)'), "Works Escape binds bubble listener on document");
    assert.ok(provRouteSrc.includes("shouldUnwindProvinceWorksOnEscape"));
    assert.ok(provRouteSrc.includes("hasOpenModalEscLayer()"));
    assert.ok(provRouteSrc.includes("armedExplore !== null"), "preserves useModalEscLayer on armedExplore");
    assert.ok(provRouteSrc.includes("armedDistantTravel !== null"), "preserves useModalEscLayer on armedDistantTravel");

    const gpSrc = readUi("windows/provinces/ProvinceGreatProjectsSection.tsx");
    assert.ok(/useModalEscLayer\([^\n]*armed\s*!==\s*null\)/.test(gpSrc), "ProvinceGreatProjectsSection registers useModalEscLayer on armed");
    const worksSrc = readUi("windows/provinces/ProvinceWorksTab.tsx");
    assert.ok(/useModalEscLayer\([^\n]*armedWork\s*!==\s*null\)/.test(worksSrc), "ProvinceWorksTab registers useModalEscLayer on armedWork");
  });

  it("TEST-W5B4A-06: parseAuctionBidLogAmountLt rejects currency-less pass/unsold lot numbers (#2, #3)", () => {
    assert.equal(parseAuctionBidLogAmountLt("Silk Screen #2 passed"), 0);
    assert.equal(parseAuctionBidLogAmountLt("Lot #3 unsold"), 0);
    assert.equal(parseAuctionBidLogAmountLt("Màn Lụa #4 bỏ qua"), 0);
    assert.equal(parseAuctionBidLogAmountLt("Elder bids 1,250 LT"), 1250);
    assert.equal(parseAuctionBidLogAmountLt("Trưởng lão ra giá 1.250 linh thạch"), 1250);
    assert.equal(parseAuctionBidLogAmountLt("贵宾出价 1.5万 灵石"), 15000);
  });

  it("TEST-W5B4A-07: per-lot stars isolate sessionWatched=true and route watch toggles through onRunAction", () => {
    assert.equal(isAuctionLotStarred({ watched: true }, "lot_1:i1", new Set(), false), true);
    assert.equal(isAuctionLotStarred({ watched: true }, "lot_1:i1", new Set(), true), false);
    assert.equal(isAuctionLotStarred({ watched: true }, "lot_1:i1", new Set(["lot_1:i1"]), true), true);

    const lots: AuctionLotDto[] = [
      makeLot({ lot_id: "lot_1", status: "live", watched: true }),
      makeLot({ lot_id: "lot_2", status: "pending", watched: true }),
      makeLot({ lot_id: "lot_3", status: "pending", watched: true }),
    ];
    const onlyLot3Starred = new Set([buildAuctionLotCompositeId(lots[2]!, 2)]);
    assert.deepEqual(collectUpcomingStarredLotIds(lots, 0, onlyLot3Starred, true), ["lot_3"]);
    assert.equal(findNextStarredLotIndex(lots, 0, onlyLot3Starred, true), 2);

    const manifestHtml = renderToStaticMarkup(
      React.createElement(AuctionLotsManifest, {
        lots,
        activeAuctionId: "auc_1",
        liveCompositeId: buildAuctionLotCompositeId(lots[0]!, 0),
        featuredCompositeId: buildAuctionLotCompositeId(lots[0]!, 0),
        entryBlocked: false,
        stoneMode: "plain",
        sessionWatched: true,
        starredIds: onlyLot3Starred,
        onSelectSpotlight: () => {},
        lang: "en",
      }),
    );
    assert.ok(manifestHtml.includes("Starred (1)"), "sessionWatched=true does not mark every lot starred");

    const stageSrc = readUi("windows/auction/AuctionLiveStage.tsx");
    assert.ok(stageSrc.includes("sessionWatched = false"));
    assert.ok(/onRunAction\(\(\)\s*=>\s*dispatchWindowCommand\(buildWatchLotCommand\(/.test(stageSrc), "watch toggle routes through onRunAction");
  });

  it("TEST-W5B4A-08: Auto-Harvest & Replant Batching copy accurately reflects Closed-Door / Retreat Until Ripe mechanics", () => {
    const abodeData: AbodeDetailView = {
      has_abode: true,
      abode_grade: 2,
      abode_slot: "abode_1",
      place_id: "pl_home",
      place_name: "Jade Grotto",
      qi_density: 1.4,
      array_level: 1,
      unpaid_seasons: 0,
      player_balance: 500,
      price_mult: 1.0,
      is_rented: false,
      can_leave_abode: true,
      works: [],
      plots: [],
      known_herbs: ["ngung_khi_thao"],
      active_plant_plan: null,
      auto_harvest_replant: false,
      last_auto_harvested: 0,
      last_auto_replanted: 0,
    };
    const html = renderToStaticMarkup(
      React.createElement(AbodePlotsSection, {
        data: abodeData,
        lang: "en",
        activeHerb: "ngung_khi_thao",
        onSelectHerb: () => {},
        recipeIds: [],
        activeRecipe: "",
        onSelectRecipe: () => {},
        busyCmd: false,
        onRunAction: async () => {},
      }),
    );
    assert.ok(html.includes("Closed-Door") && html.includes("Retreat Until Ripe"));
    assert.equal(html.includes("on fallow soil"), false);
    assert.equal(html.includes("at each season turn"), false);
  });

  it("TEST-W5B4A-10: Sell Common T1 Surplus enforces poolSpendableLt pre-check (hard block + partial warning)", () => {
    const mkT1Herb = (id: string, valueLt: number) => ({
      id,
      name: `Herb ${id}`,
      kind: "herb",
      template_id: null,
      element: "moc",
      grade: 1,
      tier: 1,
      rarity: 0,
      qty: 1,
      value_lt: valueLt,
      equipped: false,
      equipped_slot: null,
      bound: false,
      controlled: false,
      overflow: false,
      set_id: null,
      stat_labels: [],
      reserved: false,
      consigned: false,
      is_natal: false,
      is_phu_bao: false,
      is_non_fungible: false,
      fence_eligible: false,
      consign_eligible: false,
      charges: null,
      max_charges: null,
      appraised_lt: valueLt,
      lost: false,
      planted: false,
      is_bt: false,
      is_combat_pill: false,
    });

    // 1 stack worth 60 LT (100 * 0.60), pool spendable 10 LT -> full block
    const blockedHtml = renderToStaticMarkup(
      React.createElement(MarketSellTab, {
        items: [mkT1Herb("h1", 100)],
        poolSpendableLt: 10,
        foldedSearch: "",
        catFilter: "all",
        sortMode: "default",
        busy: false,
        lang: "en",
        onSell: () => {},
      }),
    );
    assert.ok(blockedHtml.includes("market-sell-surplus-pool-warning"), "renders surplus liquidity warning when pool < total");
    assert.ok(/disabled=""[^>]*data-testid="btn-market-sell-surplus"/.test(blockedHtml), "disables surplus button when pool < min stack");

    // 2 stacks worth ~40 LT (67 * 0.6 = 40) + ~80 LT (134 * 0.6 = 80) = 120 LT, pool spendable 60 LT -> partial warning, button enabled
    const partialHtml = renderToStaticMarkup(
      React.createElement(MarketSellTab, {
        items: [mkT1Herb("h1", 67), mkT1Herb("h2", 134)],
        poolSpendableLt: 60,
        foldedSearch: "",
        catFilter: "all",
        sortMode: "default",
        busy: false,
        lang: "en",
        onSell: () => {},
      }),
    );
    assert.ok(partialHtml.includes("market-sell-surplus-pool-warning"), "renders partial surplus liquidity warning");
    assert.equal(/disabled=""[^>]*data-testid="btn-market-sell-surplus"/.test(partialHtml), false, "keeps button enabled for partial surplus sell");
  });
});
