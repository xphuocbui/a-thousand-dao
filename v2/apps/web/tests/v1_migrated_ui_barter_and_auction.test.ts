/**
 * Wave 15 Stage S2c (`U16`) — v1->v2 Frontend UI Contract Test Migration:
 * Barter Tier-1/Tier-2 Workflows, Spirit-Stone Boot, Auction House Live Stage,
 * Consignment Escrow, and Market Shadow Desk Contracts.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `integration/ui/ui_barter_and_auction_house_test.gd`
 * - `unit/ui/ui_auction_house_test.gd`
 * - `unit/ui/ui_economy_auctions_and_barter_test.gd`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const TSX_STUBS: Readonly<Record<string, string>> = {
  "EntityLink.tsx": "export function EntityLink() { return null; } export function RichMarkupText() { return null; }",
  "ItemCardView.tsx": "export function ItemCardView() { return null; }",
  "PlaceLandPlate.tsx": "export function PlaceLandPlate() { return null; }",
  "FocusComparison.tsx": "export function FocusComparison() { return null; }",
  "IllustratedFrame.tsx": "export function IllustratedFrame() { return null; }",
  "TextPanel.tsx": "export function TextPanel() { return null; }",
  "BuildPreflightStrip.tsx": "export function BuildPreflightStrip() { return null; }",
  "PlaceholderArt.tsx": "export function PlaceholderArt() { return null; }",
  "VirtualList.tsx": "export function VirtualList() { return null; }",
  "InlineSymbol.tsx": "export function InlineSymbol() { return null; } export function SpiritStoneAmount() { return null; } export function getAllRegisteredSymbolIds() { return []; } export function resolveEntityInlineIcon() { return null; } export function resolveSymbolIcon() { return null; }",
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
  BARTER_BOOT_CAP_FRAC,
  WARM_MIN_ATTITUDE,
  buildBarterCommitCommand,
  computeBarterBootCalc,
  evaluateBarterCommitState,
  evaluateBarterHostPartner,
  mergeBarterPeerMeta,
  normalizeBarterBootState,
  reconcileBarterPartnerId,
  selectBarterAutoBalanceIds,
} = await import("../src/ui/windows/barter/barter_helpers.js");

const {
  AUCTION_BELL_URL,
  AUCTION_LT_URL,
  AUCTION_SEAL_URL,
  AUCTION_WATCH_URL,
  ESCROW_FEE_RATE,
  auctionBidDraftKey,
  auctionLotRowKey,
  buildAuctionClaimBoxCommand,
  buildAuctionLotCompositeId,
  canBidOnAuctionLot,
  canCollectAuctionClaimBoxHere,
  canEnterAuctionSession,
  computeAuctionDefaultBid,
  resolveAuctionLotIcon,
} = await import("../src/ui/windows/auction/auction_helpers.js");

const {
  computeMarketFloorQuote,
  isEligibleFenceItem,
  isMarketShadowDeskActive,
} = await import("../src/ui/windows/market/market_logic.js");

function assetDiskPath(url: string): string {
  return path.join(REPO_ROOT, url.replace(/^\//, ""));
}

describe("U16 — Barter Tier-1/Tier-2, Warm Regard, Boot & Auto-Balance contracts", () => {
  it("enforces WARM_MIN_ATTITUDE=10, counterparty reconciliation, and host partner integrity", () => {
    assert.equal(WARM_MIN_ATTITUDE, 10);
    assert.equal(BARTER_BOOT_CAP_FRAC, 0.3);

    // Stale remote subject falls back to colocated host partner; valid colocated stays selected.
    assert.equal(
      reconcileBarterPartnerId("p_stale", { partner_id: "p_local", partner_ids: ["p_local", "p_alt"] }),
      "p_local",
    );
    assert.equal(
      reconcileBarterPartnerId("p_alt", { partner_id: "p_local", partner_ids: ["p_local", "p_alt"] }),
      "p_alt",
    );
    assert.equal(reconcileBarterPartnerId("p_keep", null), "p_keep");

    // Host partner evaluation rejects mismatch when hostPartnerId is null and partner requested.
    assert.equal(evaluateBarterHostPartner("p_remote", null), false);
    assert.equal(evaluateBarterHostPartner("", null), true);
    assert.equal(evaluateBarterHostPartner("p_a", "p_a"), true);
    assert.equal(evaluateBarterHostPartner("p_a", "p_b"), false);

    // Commit state blocks mismatch -> regard -> empty; permits cash-only & 1.15x WTP advisory under-offer.
    assert.deepEqual(
      evaluateBarterCommitState({
        isHostActivePartner: false,
        warmEnough: true,
        giveCount: 1,
        takeCount: 1,
        effectiveGive: 100,
        effectiveTake: 100,
      }),
      { blockedCode: "mismatch", advisoryUnderOffer: false },
    );
    assert.deepEqual(
      evaluateBarterCommitState({
        isHostActivePartner: true,
        warmEnough: false,
        giveCount: 1,
        takeCount: 1,
        effectiveGive: 100,
        effectiveTake: 100,
      }),
      { blockedCode: "regard", advisoryUnderOffer: false },
    );
    assert.deepEqual(
      evaluateBarterCommitState({
        isHostActivePartner: true,
        warmEnough: true,
        giveCount: 0,
        takeCount: 0,
        effectiveGive: 0,
        effectiveTake: 0,
      }),
      { blockedCode: "empty", advisoryUnderOffer: false },
    );
    assert.deepEqual(
      evaluateBarterCommitState({
        isHostActivePartner: true,
        warmEnough: true,
        giveCount: 0,
        takeCount: 1,
        effectiveGive: 120,
        effectiveTake: 120,
      }),
      { blockedCode: null, advisoryUnderOffer: false },
    );
    assert.deepEqual(
      evaluateBarterCommitState({
        isHostActivePartner: true,
        warmEnough: true,
        giveCount: 1,
        takeCount: 1,
        effectiveGive: 100,
        effectiveTake: 115,
      }),
      { blockedCode: null, advisoryUnderOffer: true },
    );
  });

  it("clamps bidirectional Spirit-Stone boot (zero-cash NPC cap, 30% cap, shrinking drafts, empty reset)", () => {
    // Zero-cash NPC forces maxNpcBoot = 0 even when giveSum > takeSum.
    const zeroCashNpc = computeBarterBootCalc({
      giveSum: 500,
      takeSum: 100,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 400,
      npcBalance: 0,
      bootDirection: "npc",
      rawPlayerBoot: 0,
      rawNpcBoot: 100,
    });
    assert.equal(zeroCashNpc.maxNpcBoot, 0);
    assert.equal(zeroCashNpc.npcBootLt, 0);
    assert.equal(zeroCashNpc.effectiveBootDir, "npc");

    // NPC with ample cash still capped at floor(giveSum * 0.30).
    const cappedNpc = computeBarterBootCalc({
      giveSum: 333,
      takeSum: 100,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 1000,
      npcBalance: 5000,
      bootDirection: "npc",
      rawPlayerBoot: 0,
      rawNpcBoot: 200,
    });
    assert.equal(cappedNpc.maxNpcBoot, Math.floor(333 * 0.3));
    assert.equal(cappedNpc.npcBootLt, 99);

    // When giveSum <= takeSum, direction snaps back to player and clears npcBoot.
    const forcedPlayer = normalizeBarterBootState({
      giveSum: 100,
      takeSum: 200,
      giveCount: 1,
      takeCount: 1,
      bootDir: "npc",
      playerBoot: 50,
      npcBoot: 30,
      playerBootDraft: "50",
      npcBootDraft: "30",
      maxPlayerBoot: 40,
      maxNpcBoot: 0,
    });
    assert.deepEqual(forcedPlayer, {
      bootDir: "player",
      playerBoot: 40,
      npcBoot: 0,
      playerBootDraft: "40",
      npcBootDraft: "",
    });

    // Empty baskets clear both boot amounts and drafts.
    const emptyState = normalizeBarterBootState({
      giveSum: 0,
      takeSum: 0,
      giveCount: 0,
      takeCount: 0,
      bootDir: "npc",
      playerBoot: 25,
      npcBoot: 15,
      playerBootDraft: "25",
      npcBootDraft: "15",
    });
    assert.deepEqual(emptyState, {
      bootDir: "player",
      playerBoot: 0,
      npcBoot: 0,
      playerBootDraft: "",
      npcBootDraft: "",
    });
  });

  it("greedily auto-balances lowest-value player items, reports shortfall, merges peer metadata, and builds wire commands", () => {
    const satchel = [
      { item_id: "i_high", value_lt: 400 },
      { item_id: "i_low", value_lt: 50 },
      { item_id: "i_mid", value_lt: 120 },
    ];
    // Need 160 total with 20 player boot -> need 140 from items -> picks 50 + 120 = 170, shortfall = 0.
    const balOk = selectBarterAutoBalanceIds(satchel, 160, 20);
    assert.deepEqual(balOk, { ids: ["i_low", "i_mid"], shortfall: 0 });

    // Need 700 total with 50 boot -> takes all 570, shortfall = 80.
    const balShort = selectBarterAutoBalanceIds(satchel, 700, 50);
    assert.deepEqual(balShort, { ids: ["i_low", "i_mid", "i_high"], shortfall: 80 });

    // Peer merge preserves known ages from finder while updating realm from live peer list.
    const merged = mergeBarterPeerMeta(
      [{ person_id: "p1", name: "Lý Thanh", age: 62, realm_index: 2 }],
      [
        { person_id: "p1", name: "Lý Thanh Phong", realm_index: 3 },
        { person_id: "p2", name: "Tô Uyển", realm_index: 1 },
      ],
    );
    assert.deepEqual(merged.get("p1"), { person_id: "p1", name: "Lý Thanh Phong", age: 62, realm_index: 3 });
    assert.deepEqual(merged.get("p2"), { person_id: "p2", name: "Tô Uyển", age: null, realm_index: 1 });

    // Wire command builder produces defensive copies.
    const give = ["i_low"];
    const take = ["n_1"];
    const cmd = buildBarterCommitCommand({
      partnerId: "p1",
      giveIds: give,
      takeIds: take,
      playerBootLt: 25,
      npcBootLt: 0,
    });
    give.push("mutated");
    assert.deepEqual(cmd, {
      kind: "barter_commit",
      partner_id: "p1",
      give_item_ids: ["i_low"],
      take_item_ids: ["n_1"],
      player_boot_lt: 25,
      npc_boot_lt: 0,
    });
  });
});

describe("U16 — Auction House escrow, bid step, entry/claim gates & live stage contracts", () => {
  it("enforces ESCROW_FEE_RATE = 0.02, canonical 5% min-10 bid step, composite lot keys, and disk assets", () => {
    assert.equal(ESCROW_FEE_RATE, 0.02);
    assert.equal(computeAuctionDefaultBid({ reserve_lt: 500, current_bid_lt: 0 }), 500);
    assert.equal(computeAuctionDefaultBid({ reserve_lt: 100, current_bid_lt: 100 }), 110);
    assert.equal(computeAuctionDefaultBid({ reserve_lt: 100, current_bid_lt: 6300 }), 6615);
    assert.equal(computeAuctionDefaultBid({ reserve_lt: 1000, current_bid_lt: 120 }), 1000);

    // Composite lot IDs disambiguate duplicate lot_ids with distinct item_ids or indices.
    const lot1 = { lot_id: "lot_1", item_id: "item_a" };
    const lot2 = { lot_id: "lot_1", item_id: "item_b" };
    const lotNoItem = { lot_id: "lot_1", item_id: "" };
    assert.equal(buildAuctionLotCompositeId(lot1, 0), "lot_1:item_a");
    assert.equal(buildAuctionLotCompositeId(lot2, 1), "lot_1:item_b");
    assert.equal(buildAuctionLotCompositeId(lotNoItem, 3), "lot_1:3");
    assert.equal(auctionBidDraftKey("auc_1", lot1, 0), auctionLotRowKey("auc_1", lot1, 0));
    assert.notEqual(auctionBidDraftKey("auc_1", lot1, 0), auctionBidDraftKey("auc_2", lot1, 0));

    // Verified painted auction assets exist on disk and lot icons resolve cleanly.
    for (const url of [AUCTION_BELL_URL, AUCTION_LT_URL, AUCTION_WATCH_URL, AUCTION_SEAL_URL]) {
      assert.ok(fs.existsSync(assetDiskPath(url)), `auction asset exists on disk: ${url}`);
    }
    const lotIcon = resolveAuctionLotIcon({ item_id: "pill_truc_co_dan", name: "Trúc Cơ Đan", category: "pill" });
    assert.ok(fs.existsSync(assetDiskPath(lotIcon)), `resolved auction lot icon exists on disk: ${lotIcon}`);
  });

  it("gates Claim Box strictly on claim_box_here_count > 0 and Enter on status==='open' + colocation", () => {
    assert.deepEqual(buildAuctionClaimBoxCommand(), { kind: "collect_claim_box", auction_id: null });
    assert.equal(canCollectAuctionClaimBoxHere(null), false);
    assert.equal(canCollectAuctionClaimBoxHere({ claim_box_here_count: 0 }), false);
    assert.equal(canCollectAuctionClaimBoxHere({ claim_box_here_count: 1 }), true);

    assert.equal(canEnterAuctionSession({ status: "open", place_id: "l12" }, "l12"), true);
    assert.equal(canEnterAuctionSession({ status: "OPEN", place_id: "l12" }, "l12"), true);
    assert.equal(canEnterAuctionSession({ status: "announced", place_id: "l12" }, "l12"), false);
    assert.equal(canEnterAuctionSession({ status: "settled", place_id: "l12" }, "l12"), false);
    assert.equal(canEnterAuctionSession({ status: "open", place_id: "l12" }, "l99"), false);
    assert.equal(canEnterAuctionSession({ status: "open", place_id: "l12" }, null), false);
    assert.equal(canEnterAuctionSession({ status: "open", place_id: "l12" }, "  "), false);

    // Consignor Spectator lock: player cannot bid on their own consigned live lot.
    assert.equal(canBidOnAuctionLot(true, false), true);
    assert.equal(canBidOnAuctionLot(true, true), false);
    assert.equal(canBidOnAuctionLot(false, false), false);
    assert.equal(canBidOnAuctionLot(false, true), false);
  });

  it("verifies live AuctionLiveStage jump bids (+15%/+30%), proxy, pass, watch, and consignment wiring", () => {
    const stageSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLiveStage.tsx"), "utf8");
    const consignSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionConsignBar.tsx"), "utf8");
    const aucLogicSrc = fs.readFileSync(path.join(WIN_DIR, "auction/auction_logic.ts"), "utf8");
    const routeSrc = fs.readFileSync(path.join(WIN_DIR, "auction/route.tsx"), "utf8");
    const barterRoute = fs.readFileSync(path.join(WIN_DIR, "barter/route.tsx"), "utf8");
    const barterAppraisalSrc = fs.readFileSync(path.join(WIN_DIR, "barter/barter_appraisal.ts"), "utf8");
    const barterPanel = fs.readFileSync(path.join(WIN_DIR, "barter/barter_partner_panel.tsx"), "utf8");

    // Auction live actions: bid, proxy, jump +15% / +30%, pass, watch, cancel_consign.
    assert.ok(stageSrc.includes('kind: "auction_bid"'));
    assert.ok(stageSrc.includes('op: "auction_proxy_bid"'));
    assert.ok(stageSrc.includes('op: "auction_jump_bid"'));
    assert.ok(stageSrc.includes("bid_lt: 0.15"));
    assert.ok(stageSrc.includes("bid_lt: 0.3"));
    assert.ok(stageSrc.includes('kind: "auction_pass"'));
    assert.ok(stageSrc.includes('op: "watch_auction"'));
    assert.ok(stageSrc.includes('kind: "auction_cancel_consign"'));
    assert.ok(stageSrc.includes("findStaleAuctionBidDraftKeys"));
    assert.ok(stageSrc.includes("sanitizeAuctionBidAmount"));
    assert.ok(stageSrc.includes("canBidOnAuctionLot(isLive, lot.is_player_consigned === true)"));
    assert.ok(stageSrc.includes('data-testid="auction-consignor-spectator-banner"'));
    assert.ok(stageSrc.includes("disabled={!canBid}"), "bid input locked in Consignor Spectator mode");
    assert.ok(
      stageSrc.includes("const bidCtrlDisabled = busyCmd || !canBid || activeAuctionId.length === 0;") &&
        (stageSrc.match(/disabled=\{bidCtrlDisabled\}/g) ?? []).length >= 4,
      "Bid/Proxy/+15%/+30% locked in Consignor Spectator mode",
    );
    // Zero real-time countdown timers in AuctionHouse (turn-paced, matching v1).
    assert.equal(/\bsetInterval\s*\(/.test(stageSrc), false);
    assert.equal(/\bsetInterval\s*\(/.test(routeSrc), false);

    // Consignment strictly gated to announced status + colocation + 2% escrow preview + [fee, 10*v] clamp.
    assert.ok(consignSrc.includes('activeSessionStatus.toLowerCase() === "announced"'));
    assert.ok(aucLogicSrc.includes("appraisedBase * ESCROW_FEE_RATE"));
    assert.ok(aucLogicSrc.includes("appraisedBase * 10"));
    assert.ok(consignSrc.includes("Boolean(it.consign_eligible)"));

    // Barter wires Tier-1 & Tier-2 commands cleanly and uses recessed kit trough + Propose/Appraise gate.
    assert.ok(barterAppraisalSrc.includes('"barter_tier1"'));
    assert.ok(barterRoute.includes("buildBarterTier1Command("));
    assert.ok(barterRoute.includes("buildBarterCommitCommand("));
    assert.ok(barterPanel.includes('data-testid="barter-balance-meter"'));
    assert.ok(barterPanel.includes('className="ttd-kit-bar-trough"'));
    assert.ok(barterPanel.includes('data-testid="btn-barter-propose-appraise"'));
  });

  it("verifies MarketShadowDeskTab fence rates, embargo-independent shadow ops, and zero raw #hex", () => {
    assert.equal(isMarketShadowDeskActive({ has_shadow_desk: true, shadow_fence_mult: 0.72 }), true);
    assert.equal(computeMarketFloorQuote(2000, 0.72), 1440);
    assert.equal(
      isEligibleFenceItem({
        id: "hot_1",
        name: "Stolen Seal",
        kind: "artifact",
        template_id: null,
        element: null,
        grade: 3,
        rarity: 3,
        qty: 1,
        value_lt: 2000,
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
        is_phu_bao: false,
        is_non_fungible: true,
        fence_eligible: true,
        consign_eligible: false,
        charges: null,
        max_charges: null,
        appraised_lt: null,
        tier: 3,
      }),
      true,
    );

    const shadowSrc = fs.readFileSync(path.join(WIN_DIR, "market/MarketShadowDeskTab.tsx"), "utf8");
    assert.ok(shadowSrc.includes('op: "buy_shadow_lot"'));
    assert.ok(shadowSrc.includes('op: "fence_shadow_item"'));
    assert.ok(shadowSrc.includes('op: "sell_phu_bao_collector"'));
    assert.ok(shadowSrc.includes('data-testid="market-shadow-desk-closed"'));
    assert.ok(shadowSrc.includes("shadow-lot-heat-"));

    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    for (const rel of [
      "barter/barter_helpers.ts",
      "barter/barter_partner_panel.tsx",
      "barter/route.tsx",
      "auction/auction_helpers.ts",
      "auction/auction_logic.ts",
      "auction/AuctionLiveStage.tsx",
      "auction/AuctionConsignBar.tsx",
      "market/MarketShadowDeskTab.tsx",
    ]) {
      const src = fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
      assert.equal(rawHexRe.test(src), false, `${rel} must contain zero raw #hex literals`);
    }
  });
});
