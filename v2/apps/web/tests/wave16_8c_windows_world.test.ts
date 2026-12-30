/**
 * Wave 16 Sub-Lane `8C` regression suite covering ALL 15 canonical RCs:
 *   - 1 P0: `RC16-8C-P0-01`
 *   - 7 P1: `RC16-8C-P1-01` .. `RC16-8C-P1-07`
 *   - 6 P2: `RC16-8C-P2-01` .. `RC16-8C-P2-06`
 *   - 1 P3: `RC16-8C-P3-01`
 * Plus locked contracts `IC-W16-M1-02/04/09/10`, `IC-W16-M4-01/03`, and `IC-W16-M4-INT-04`.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";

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
const REPO_ROOT = path.resolve(WEB_ROOT, "../../..");
const SRC_DIR = path.join(WEB_ROOT, "src");
const WIN_DIR = path.join(SRC_DIR, "ui/windows");
const ASSETS_DIR = path.join(REPO_ROOT, "assets");

const {
  DISCIPLE_ERRAND_KINDS,
  canAdoptDiscipleAsChild,
  canAdoptTieDisciple,
  canInteractWithTieTarget,
} = await import("../src/ui/windows/relationships/tie_logic.js");

const {
  computeConsignBounds,
  computeEffectiveAuctionMinBid,
  resolveConsignAppraisedValue,
  sanitizeAuctionBidAmount,
} = await import("../src/ui/windows/auction/auction_logic.js");

const {
  computeFencePayoutLt,
  isItemMarketLocked,
} = await import("../src/ui/windows/market/market_logic.js");

const {
  buildMarketListings,
  matchesMarketSellCategory,
  sortMarketAuctions,
} = await import("../src/ui/windows/market/market_helpers.js");

const { computeBarterBootCalc } = await import(
  "../src/ui/windows/barter/barter_helpers.js"
);

const {
  SECT_HEAD_CLAIM_MIN_CONTRIB,
  SECT_HEAD_CLAIM_MIN_STANDING,
  canAdjustSectLevers,
  evaluateSectHeadClaimGate,
  evaluateTreasuryBuyGate,
  resolveInitialSovereignPriority,
} = await import("../src/ui/windows/sect/sect_gates.js");

const { isSectLeadRank } = await import("../src/ui/windows/sect/sect_helpers.js");

const { resolveRetireNavigationFlags } = await import(
  "../src/ui/windows/succession/succession_logic.js"
);

const { buildSuccessionLineageGraph } = await import(
  "../src/ui/windows/succession/succession_helpers.js"
);

const { parseAchievements } = await import("../src/ui/windows/codex/CodexTabs.js");
const { resolveCodexBookIcon } = await import("../src/ui/windows/codex/codex_helpers.js");
const { WIKI_TABS, resolveWikiEntryIcon } = await import(
  "../src/ui/windows/wiki/wiki_helpers.js"
);

const { canRenameGreatProject } = await import(
  "../src/ui/windows/provinces/province_works_logic.js"
);

function makeTie(overrides: Record<string, unknown> = {}) {
  return {
    tie_id: "t1",
    target_id: "p2",
    target_name: "Li Wei",
    target_realm_index: 1,
    category: "soft",
    pinned: false,
    label: "friend",
    affinity: 45,
    feud_score: 0,
    debt_lt: 0,
    alive: true,
    co_residing: false,
    colocated: true,
    target_age: 18,
    is_disciple: false,
    debt_strength: 0,
    target_sect_id: null,
    has_conflicting_pin: false,
    sex: "female",
    portrait_path: null,
    ...overrides,
  };
}

function makeItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "i1",
    name: "Test Item",
    kind: "artifact",
    template_id: null,
    element: null,
    grade: 2,
    rarity: 2,
    qty: 1,
    value_lt: 200,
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
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: null,
    lost: false,
    planted: false,
    is_bt: false,
    is_combat_pill: false,
    tier: null,
    ...overrides,
  };
}

function walkSourceFiles(dir: string, out: string[] = []): string[] {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walkSourceFiles(full, out);
    } else if (entry.isFile() && /\.(ts|tsx|css|js|mjs)$/.test(entry.name)) {
      out.push(full);
    }
  }
  return out;
}

function isPackDirExcluded(assetUrl: string): boolean {
  const rel = assetUrl.replace(/^\/assets\//, "");
  if (rel.endsWith(".import")) return true;
  if (rel === "icons/dao_do/_src" || rel.startsWith("icons/dao_do/_src/")) return true;
  if (rel === "map/map_paper_16px.jpg" || rel === "map/map_near_relief.jpg") return true;
  if (/^portraits\/cast\/[^/]+__p1\.webp$/i.test(rel)) return true;
  return false;
}

describe("Wave 16 Sub-Lane 8C — World, Economy, Social & Reference Windows", () => {
  it("RC16-8C-P0-01: gates Adopt Disciple & Talk/Gift/Spar on tie.colocated (NOT co_residing) and wires Adopt as Child", () => {
    // 1. Colocated non-Dao-Lu NPC (`co_residing: false, colocated: true`) is eligible for Adopt Disciple & Talk/Gift/Spar.
    const colocatedNonSpouse = makeTie({
      colocated: true,
      co_residing: false,
      target_age: 18,
    });
    assert.equal(canAdoptTieDisciple(colocatedNonSpouse, true, 2, 35, "s1"), true);
    assert.equal(canInteractWithTieTarget(colocatedNonSpouse, true, "p1"), true);

    // 2. Distant NPC (`colocated: false`) is blocked from BOTH Adopt Disciple and Talk/Gift/Spar even if co_residing is true.
    const distantNpc = makeTie({
      colocated: false,
      co_residing: true,
      target_age: 18,
    });
    assert.equal(canAdoptTieDisciple(distantNpc, true, 2, 35, "s1"), false);
    assert.equal(canInteractWithTieTarget(distantNpc, true, "p1"), false);

    // 3. Living colocated disciple without feud is eligible for Adopt Disciple as Child (`Command::AdoptDiscipleAsChild`).
    const livingDisciple = makeTie({
      is_disciple: true,
      colocated: true,
      alive: true,
      feud_score: 0,
      category: "master",
      label: "disciple",
    });
    assert.equal(canAdoptDiscipleAsChild(livingDisciple, true), true);
    assert.equal(canAdoptDiscipleAsChild(livingDisciple, false), false);
    assert.equal(canAdoptDiscipleAsChild(makeTie({ ...livingDisciple, colocated: false }), true), false);
    assert.equal(canAdoptDiscipleAsChild(makeTie({ ...livingDisciple, alive: false }), true), false);
    assert.equal(canAdoptDiscipleAsChild(makeTie({ ...livingDisciple, feud_score: 5 }), true), false);
    assert.equal(canAdoptDiscipleAsChild(makeTie({ ...livingDisciple, is_disciple: false }), true), false);

    // 4. TieCard wires btn-tie-adopt-child-* dispatching adopt_disciple_as_child.
    const tieCardSrc = fs.readFileSync(path.join(WIN_DIR, "relationships/TieCard.tsx"), "utf8");
    assert.ok(tieCardSrc.includes('btn-tie-adopt-child-${tie.target_id}'));
    assert.ok(tieCardSrc.includes('kind: "adopt_disciple_as_child"'));
    assert.ok(tieCardSrc.includes("canAdoptDiscipleAsChild"));
  });

  it("RC16-8C-P1-01: auction uses useEffectiveReducedMotion, appraised_lt consign bounds, all-in bids, session_watched & claim_box_place_names", () => {
    // 1. auction/route.tsx uses useEffectiveReducedMotion (no `??` override of OS reduced motion).
    const routeSrc = fs.readFileSync(path.join(WIN_DIR, "auction/route.tsx"), "utf8");
    assert.ok(routeSrc.includes("useEffectiveReducedMotion(settingsQuery.data?.reduced_motion)"));
    assert.ok(!routeSrc.includes("settingsQuery.data?.reduced_motion ??"));
    assert.ok(routeSrc.includes("data.claim_box_place_names"));
    assert.ok(routeSrc.includes("sessionWatched={data.session_watched}"));
    assert.ok(routeSrc.includes("playerBalance={data.player_balance}"));

    // 2. Item with value_lt=0, appraised_lt=500 -> escrow preview = 10 LT, max reserve = 5000 LT.
    const appraisedItem = makeItem({ value_lt: 0, appraised_lt: 500 });
    assert.equal(resolveConsignAppraisedValue(appraisedItem), 500);
    const bounds = computeConsignBounds(appraisedItem, "500");
    assert.equal(bounds.appraisedBase, 500);
    assert.equal(bounds.escrowPreviewLt, 10);
    assert.equal(bounds.maxReserveLt, 5000);
    assert.equal(bounds.clampedReserve, 500);
    assert.equal(computeConsignBounds(appraisedItem, "99999").clampedReserve, 5000);
    assert.equal(computeConsignBounds(appraisedItem, "2").clampedReserve, 10);

    // 3. Legal all-in bid: currentBid=100, defaultBid=120, playerBalance=112 -> accepts 112 (not clamped to 120).
    assert.equal(computeEffectiveAuctionMinBid(120, 100, 112), 112);
    assert.equal(sanitizeAuctionBidAmount("112", 120, 100, 112), 112);
    assert.equal(sanitizeAuctionBidAmount("105", 120, 100, 112), 112);
    // Normal funded player: still clamps up to defaultBid=120.
    assert.equal(sanitizeAuctionBidAmount("112", 120, 100, 500), 120);
    // Balance <= currentBid cannot all-in below defaultBid.
    assert.equal(computeEffectiveAuctionMinBid(120, 100, 95), 120);

    // 4. AuctionMetaBar consumes sessionWatched prop directly from route (works even with lots=[]).
    const metaBarSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionMetaBar.tsx"), "utf8");
    assert.ok(metaBarSrc.includes("readonly sessionWatched: boolean"));
    assert.ok(metaBarSrc.includes("aria-pressed={sessionWatched}"));
  });

  it("RC16-8C-P1-02: market gates Shadow Desk & Claim Box on is_exact_place, locks lost/planted, classifies Beast/Special materials, uses appraised_lt fence, sorts open auctions & T1 subtitles", () => {
    // 1. exact-place gating wired across route, ShadowDesk, Pavilion, and Auctions tabs.
    const routeSrc = fs.readFileSync(path.join(WIN_DIR, "market/route.tsx"), "utf8");
    assert.ok(routeSrc.includes("data.is_exact_place"));
    assert.ok(routeSrc.includes("isExactPlace={isExactPlace}"));
    const shadowSrc = fs.readFileSync(path.join(WIN_DIR, "market/MarketShadowDeskTab.tsx"), "utf8");
    assert.ok(shadowSrc.includes("isExactPlace ?? isAtMarketHere"));
    const netSrc = fs.readFileSync(path.join(WIN_DIR, "market/MarketNetworkTabs.tsx"), "utf8");
    assert.ok(netSrc.includes("const canClaimHere = isExactPlace ?? isAtMarketHere"));

    // 2. isItemMarketLocked returns true for lost: true and planted: true.
    assert.equal(isItemMarketLocked(makeItem({ lost: true })), true);
    assert.equal(isItemMarketLocked(makeItem({ planted: true })), true);
    assert.equal(isItemMarketLocked(makeItem({ lost: false, planted: false })), false);

    // 3. Sell Beast/Special/Ore filters route material items via inferGoodCategory.
    const yeuCot = makeItem({ kind: "material", template_id: "yeu_cot", name: "Yêu Cốt" });
    const diaHoa = makeItem({ kind: "material", template_id: "dia_hoa_tinh", name: "Địa Hỏa Tinh" });
    const tinhThiet = makeItem({ kind: "material", template_id: "tinh_thiet", name: "Tinh Thiết" });
    assert.equal(matchesMarketSellCategory(yeuCot, "beast"), true);
    assert.equal(matchesMarketSellCategory(yeuCot, "ore"), false);
    assert.equal(matchesMarketSellCategory(diaHoa, "special"), true);
    assert.equal(matchesMarketSellCategory(diaHoa, "ore"), false);
    assert.equal(matchesMarketSellCategory(tinhThiet, "ore"), true);

    // 4. Fence payout uses max(appraised_lt, value_lt).
    assert.equal(computeFencePayoutLt(makeItem({ value_lt: 100, appraised_lt: 500 }), 0.72), 360);
    assert.equal(computeFencePayoutLt(makeItem({ value_lt: 400, appraised_lt: 100 }), 0.72), 288);

    // 5. MarketNetworkTabs sorts open -> announced -> settled before .slice(0, 18).
    const auctions = [
      ...Array.from({ length: 20 }, (_, i) => ({
        auction_id: `settled_${i}`,
        status: "settled",
        fire_season: i,
      })),
      { auction_id: "ann_1", status: "announced", fire_season: 50 },
      { auction_id: "open_1", status: "open", fire_season: 40 },
    ];
    const sorted = sortMarketAuctions(auctions);
    assert.equal(sorted[0]?.auction_id, "open_1");
    assert.equal(sorted[1]?.auction_id, "ann_1");
    assert.ok(netSrc.includes("sortMarketAuctions(data.auctions)"));

    // 6. Bulk goods render 1-based T1 subtitles consistently (never T0).
    const listings = buildMarketListings(
      [
        { good_id: "ngung_khi_thao", name: "Ngưng Khí Thảo", price_lt: 12, price_index: 1, stock: 100, max_buy_qty: 10, base_value_lt: 12 },
        { good_id: "yeu_cot", name: "Yêu Cốt", price_lt: 25, price_index: 1, stock: 50, max_buy_qty: 5, base_value_lt: 25 },
        { good_id: "herb1", name: "Herb Pool", price_lt: 10, price_index: 1, stock: 80, max_buy_qty: 8, base_value_lt: 10 },
      ],
      [],
      "en",
    );
    for (const l of listings) {
      assert.ok(l.subtitle.includes("· T1"), `expected 1-based T1 subtitle, got ${l.subtitle}`);
      assert.ok(!l.subtitle.includes("· T0"), `unexpected T0 subtitle: ${l.subtitle}`);
    }
  });

  it("RC16-8C-P1-03: barter enforces partner_cash_max, treats one-sided gifts as acceptable, and retains synthetic partner option", () => {
    // 1. partner_cash_max caps maxNpcBoot to 80 (not 300 from 30% of 1000).
    const capped = computeBarterBootCalc({
      giveSum: 1000,
      takeSum: 0,
      giveCount: 1,
      takeCount: 0,
      playerBalance: 500,
      npcBalance: 80,
      bootDirection: "npc",
      rawPlayerBoot: 0,
      rawNpcBoot: 250,
    });
    assert.equal(capped.maxNpcBoot, 80);
    assert.equal(capped.npcBootLt, 80);
    const barterRouteSrc = fs.readFileSync(path.join(WIN_DIR, "barter/route.tsx"), "utf8");
    assert.ok(barterRouteSrc.includes("data?.partner_cash_max"));

    // 2. One-sided gift (`giveCount=1, takeCount=0, npcBoot=0`) is acceptable gift, NOT red under-offer.
    const gift = computeBarterBootCalc({
      giveSum: 50,
      takeSum: 0,
      giveCount: 1,
      takeCount: 0,
      playerBalance: 100,
      npcBalance: 50,
      bootDirection: "player",
      rawPlayerBoot: 0,
      rawNpcBoot: 0,
    });
    assert.equal(gift.isGift, true);
    assert.equal(gift.isAcceptable, true);

    // 3. BarterPartnerPanel renders gift copy and synthetic <option> fallback for partner_id.
    const panelSrc = fs.readFileSync(path.join(WIN_DIR, "barter/barter_partner_panel.tsx"), "utf8");
    assert.ok(panelSrc.includes("Gift") || panelSrc.includes("one-sided") || panelSrc.includes("Spirit-Stone Top-Up"));
    assert.ok(panelSrc.includes("buildOptionPartnerIds"));
  });

  it("RC16-8C-P1-04: sect treasury checks cost_lt & min_skill, khach_khanh enables policy levers only, Challenge/Claim guard standing/contrib/HQ", () => {
    // 1. Treasury Shop disables Buy when playerFormationSkill < min_skill or playerBalanceLt < cost_lt.
    const lowSkill = evaluateTreasuryBuyGate({
      isMember: true,
      atSectHq: true,
      playerRank: "noi_mon",
      playerContrib: 500,
      playerStanding: 50,
      playerRealmIndex: 2,
      playerFormationSkill: 1,
      playerBalanceLt: 1000,
      minRank: "noi_mon",
      costContrib: 100,
      costLt: 200,
      minRealm: 1,
      minSkill: 3,
    });
    assert.equal(lowSkill.allowed, false);
    assert.equal(lowSkill.reason, "skill_too_low");

    const lowStones = evaluateTreasuryBuyGate({
      isMember: true,
      atSectHq: true,
      playerRank: "noi_mon",
      playerContrib: 500,
      playerStanding: 50,
      playerRealmIndex: 2,
      playerFormationSkill: 4,
      playerBalanceLt: 50,
      minRank: "noi_mon",
      costContrib: 100,
      costLt: 200,
      minRealm: 1,
      minSkill: 3,
    });
    assert.equal(lowStones.allowed, false);
    assert.equal(lowStones.reason, "insufficient_stones");

    const allowedShop = evaluateTreasuryBuyGate({
      isMember: true,
      atSectHq: true,
      playerRank: "noi_mon",
      playerContrib: 500,
      playerStanding: 50,
      playerRealmIndex: 2,
      playerFormationSkill: 4,
      playerBalanceLt: 250,
      minRank: "noi_mon",
      costContrib: 100,
      costLt: 200,
      minRealm: 1,
      minSkill: 3,
    });
    assert.equal(allowedShop.allowed, true);

    // 2. khach_khanh Guest Elder enables SectWorksSection levers while petition_thien_xu remains gated to isSectLeadRank.
    assert.equal(canAdjustSectLevers(true, "khach_khanh"), true);
    assert.equal(isSectLeadRank("khach_khanh"), false);
    const sectRouteSrc = fs.readFileSync(path.join(WIN_DIR, "sect/route.tsx"), "utf8");
    assert.ok(sectRouteSrc.includes("canAdjustLevers={canDiplomacy}"));

    // 3. Challenge Head / Claim Succession guard standing >= 60, contrib >= 1500, and HQ/head colocation.
    const baseClaim = {
      mode: "challenge" as const,
      isMember: true,
      isLeader: false,
      seatVacant: false,
      isStrictElder: true,
      meetsSuccessionRealm: true,
      playerStanding: SECT_HEAD_CLAIM_MIN_STANDING,
      playerContrib: SECT_HEAD_CLAIM_MIN_CONTRIB,
      atHeadOrHq: true,
    };
    assert.equal(evaluateSectHeadClaimGate(baseClaim).allowed, true);
    assert.equal(evaluateSectHeadClaimGate({ ...baseClaim, playerStanding: 59 }).reason, "insufficient_standing");
    assert.equal(evaluateSectHeadClaimGate({ ...baseClaim, playerContrib: 1499 }).reason, "insufficient_contrib");
    assert.equal(evaluateSectHeadClaimGate({ ...baseClaim, atHeadOrHq: false }).reason, "not_at_hq_or_head");
    assert.equal(
      evaluateSectHeadClaimGate({ ...baseClaim, mode: "claim", seatVacant: true, playerStanding: 40 }).reason,
      "insufficient_standing",
    );
  });

  it("RC16-8C-P1-05: Continue-mode peaceful retirement stays on Succession and lineage roles localize to VI", () => {
    // 1. Continue-mode retire stays on Succession; one_life exits & opens title.
    assert.deepEqual(resolveRetireNavigationFlags("continue"), {
      exitOnSuccess: false,
      openTitleOnSuccess: false,
    });
    assert.deepEqual(resolveRetireNavigationFlags("one_life"), {
      exitOnSuccess: true,
      openTitleOnSuccess: true,
    });
    assert.deepEqual(resolveRetireNavigationFlags("mortal"), {
      exitOnSuccess: true,
      openTitleOnSuccess: true,
    });

    // 2. buildSuccessionLineageGraph emits Vietnamese Tổ Tiên / Đương Nhiệm when lang === "vi".
    const baseView = {
      post_death: true,
      sandbox_active: false,
      person_id: "p1",
      person_name: "Trần Thanh",
      age: 180,
      peak_realm_index: 4,
      death_cause: null,
      past_lives_count: 1,
      estate_lt: 5000,
      heirs: [],
      can_detach_observer: true,
      karma_total: 100,
      can_retire_peacefully: true,
      playthrough_mode: "continue",
    };
    const deadVi = buildSuccessionLineageGraph(baseView, null, "vi");
    assert.equal(deadVi.nodes[0]?.roleLabel, "Tổ Tiên");
    const aliveVi = buildSuccessionLineageGraph({ ...baseView, post_death: false }, null, "vi");
    assert.equal(aliveVi.nodes[0]?.roleLabel, "Đương Nhiệm");
  });

  it("RC16-8C-P1-06: CodexTabs consumes structured CodexStateView.achievement_rows fixing 0/50 achievements", () => {
    const rows = Array.from({ length: 50 }, (_, idx) => ({
      id: `ach_${idx + 1}`,
      name: idx === 0 ? "Trúc Cơ Thành Công" : `Achievement ${idx + 1}`,
      unlocked: idx < 3,
    }));
    const parsed = parseAchievements(["Trúc Cơ Thành Công", "Achievement 2", "Achievement 3"], 50, rows);
    assert.equal(parsed.unlockedCount, 3);
    assert.equal(parsed.totalCount, 50);
    assert.equal(parsed.items.length, 50);
    assert.equal(parsed.items.filter((i) => i.unlocked).length, 3);
    assert.equal(parsed.items.filter((i) => !i.unlocked).length, 47);

    // Backwards-compatible explicit suffix parsing still works when achievement_rows is omitted.
    const legacy = parseAchievements(["First [unlocked]", "Second [locked]"], 50);
    assert.equal(legacy.unlockedCount, 1);
    assert.equal(legacy.totalCount, 50);

    const tabsSrc = fs.readFileSync(path.join(WIN_DIR, "codex/CodexTabs.tsx"), "utf8");
    assert.ok(tabsSrc.includes("data.achievement_rows"));
    assert.ok(tabsSrc.includes('data-testid="codex-achievements-count"'));
    assert.ok(tabsSrc.includes('data-unlocked={ach.unlocked ? "true" : "false"}'));
  });

  it("RC16-8C-P1-07: zero /assets/icons/dao_do/_src/ URLs across web src and all Codex/Wiki icons exist & ship in pack-dir", () => {
    const urlsToVerify: string[] = [
      resolveCodexBookIcon("variants"),
      resolveCodexBookIcon("root"),
      ...WIKI_TABS.map((t) => t.icon),
      resolveWikiEntryIcon({ slug: "term/dao_do", category: "glossary", title: "Dao Do", body_markup: "" }, "terms"),
      resolveWikiEntryIcon({ slug: "term/the_way", category: "glossary", title: "The Way", body_markup: "" }, "terms"),
      resolveWikiEntryIcon({ slug: "term/dao_van", category: "glossary", title: "Dao Van", body_markup: "" }, "terms"),
      resolveWikiEntryIcon({ slug: "term/dao_nguyen", category: "glossary", title: "Dao Nguyen", body_markup: "" }, "terms"),
      ...Array.from({ length: 12 }, (_, i) =>
        resolveWikiEntryIcon({ slug: `dao_node/${i}`, category: "dao_node", title: `Node ${i}`, body_markup: "" }, "dao_nodes"),
      ),
      ...Array.from({ length: 12 }, (_, i) =>
        resolveWikiEntryIcon({ slug: `dao_way/way_${i}`, category: "dao_way", title: `Way ${i}`, body_markup: "" }, "dao_ways"),
      ),
    ];

    for (const url of urlsToVerify) {
      assert.ok(!url.includes("/assets/icons/dao_do/_src/"), `Excluded _src URL returned: ${url}`);
      assert.equal(isPackDirExcluded(url), false, `pack-dir.mjs excludes ${url}`);
      const rel = url.replace(/^\/assets\//, "");
      const diskPath = path.join(ASSETS_DIR, rel);
      assert.ok(fs.existsSync(diskPath), `Shipped icon missing on disk: ${diskPath}`);
    }

    // Full-tree scan of v2/apps/web/src/** for zero occurrences of /assets/icons/dao_do/_src/
    const offenders: string[] = [];
    for (const file of walkSourceFiles(SRC_DIR)) {
      const text = fs.readFileSync(file, "utf8");
      if (text.includes("icons/dao_do/_src")) {
        offenders.push(path.relative(WEB_ROOT, file));
      }
    }
    assert.deepEqual(offenders, [], `Found excluded icons/dao_do/_src references: ${offenders.join(", ")}`);
  });

  it("RC16-8C-P2-01..06 & P3-01: rankings/economy copy & tournament gate, GP needs_repair/rename, 7 SFX cues, portraits, lv0->1 buildings, sovereign priority, member promote & 10 errands", () => {
    // RC16-8C-P2-01: rankings & economy
    const rankingsSrc = fs.readFileSync(path.join(WIN_DIR, "rankings/route.tsx"), "utf8");
    const rankingsBody = rankingsSrc.replace(/^import\s+type\s+[^\n]+$/gm, "").replace(/<\s*RankingsView\b/g, "");
    assert.ok(!rankingsBody.includes("RankingsView"), "Internal struct name RankingsView must not leak into UI copy");
    assert.ok(!rankingsSrc.includes('data-testid="rankings-unbacked-notice"'));
    assert.ok(!rankingsSrc.includes('id: "wealth"'));
    assert.ok(!rankingsSrc.includes('id: "renown"'));
    assert.ok(!rankingsSrc.includes('id: "beasts"'));

    const economySrc = fs.readFileSync(path.join(WIN_DIR, "economy/route.tsx"), "utf8");
    assert.ok(economySrc.includes("Enter Great Sect Tournament"));
    assert.ok(economySrc.includes("Dự Đại Hội Tông Môn"));
    assert.ok(!economySrc.includes("Enter Evergreen Tournament"));
    assert.ok(economySrc.includes("open_tournament_id"));

    // RC16-8C-P2-02: GP needs_repair + rename
    const worksTabSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/ProvinceWorksTab.tsx"), "utf8");
    const provRouteSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/route.tsx"), "utf8");
    const gpTabSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/ProvinceGreatProjectsSection.tsx"), "utf8");
    assert.ok(worksTabSrc.includes("gp.needs_repair") || gpTabSrc.includes("gp.needs_repair"));
    assert.ok(gpTabSrc.includes("province-gp-rename-input-"));
    assert.ok(provRouteSrc.includes("action: `name:${nextName}`"));
    assert.equal(
      canRenameGreatProject(
        { place_id: "l1", owner_player_id: null, founder_sect_id: "s1" },
        { playerId: "p1", playerHomeId: "l2", playerSectId: "s1", playerRank: "truong_lao" },
      ),
      true,
    );
    assert.equal(
      canRenameGreatProject(
        { place_id: "l1", owner_player_id: null, founder_sect_id: "s1" },
        { playerId: "p1", playerHomeId: "l2", playerSectId: "s1", playerRank: "ngoai_mon" },
      ),
      false,
    );

    // RC16-8C-P2-03: all 7 8C gameplay SFX cues wired in production files
    assert.ok(fs.readFileSync(path.join(WIN_DIR, "relationships/TieCard.tsx"), "utf8").includes("sfx_dao_companion_guzheng"));
    assert.ok(fs.readFileSync(path.join(WIN_DIR, "sect/SectActionDialogs.tsx"), "utf8").includes("sfx_sect_rank_bell"));
    assert.ok(fs.readFileSync(path.join(WIN_DIR, "market/route.tsx"), "utf8").includes("sfx_trade_spirit_stones"));
    assert.ok(fs.readFileSync(path.join(WIN_DIR, "barter/route.tsx"), "utf8").includes("sfx_trade_spirit_stones"));
    assert.ok(gpTabSrc.includes("sfx_gp_pledge"));
    assert.ok(gpTabSrc.includes("sfx_gp_stage_complete"));
    assert.ok(gpTabSrc.includes("sfx_gp_setback"));
    assert.ok(fs.readFileSync(path.join(WIN_DIR, "codex/route.tsx"), "utf8").includes("achievement_unlock"));

    // RC16-8C-P2-04: portrait_path + sex forwarded in FinderRow, TieCard, Rankings, SuccessionHeirGrid
    for (const relPath of [
      "character_finder/FinderRow.tsx",
      "relationships/TieCard.tsx",
      "rankings/route.tsx",
      "succession/SuccessionHeirGrid.tsx",
    ]) {
      const src = fs.readFileSync(path.join(WIN_DIR, relPath), "utf8");
      assert.ok(src.includes("portrait_path:"), `${relPath} must forward portrait_path`);
      assert.ok(src.includes("sex:"), `${relPath} must forward sex`);
    }

    // RC16-8C-P2-05: Province lv 0 -> 1 build picker
    assert.ok(worksTabSrc.includes("province.buildable_kinds"));
    assert.ok(worksTabSrc.includes("province-buildable-section"));
    assert.ok(worksTabSrc.includes("btn-province-construct-"));
    assert.ok(worksTabSrc.includes("entry.can_build"));

    // RC16-8C-P2-06: Sect Sovereign Priority hydration + optgroups + member sect_promote
    assert.equal(resolveInitialSovereignPriority("gp_1", "v1:hall"), "gp_1");
    assert.equal(resolveInitialSovereignPriority(null, "v1:hall"), "v1:hall");
    assert.equal(resolveInitialSovereignPriority(null, null), "balanced");
    const sectWorksSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectWorksSection.tsx"), "utf8");
    assert.ok(sectWorksSrc.includes("<optgroup"));
    assert.ok(sectWorksSrc.includes("pinnableWonders"));
    const sectRosterSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectRosterSection.tsx"), "utf8");
    const sectRouteSrc = fs.readFileSync(path.join(WIN_DIR, "sect/route.tsx"), "utf8");
    assert.ok(sectRosterSrc.includes("btn-sect-promote-${m.person_id}"));
    assert.ok(sectRouteSrc.includes('kind: "sect_promote", target_id: personId'));

    // RC16-8C-P3-01: all 10 valid disciple errand kinds exposed
    const errandIds = new Set(DISCIPLE_ERRAND_KINDS.map((k) => k.id));
    for (const expected of [
      "patrol",
      "gather",
      "herb",
      "alchemy",
      "mine",
      "hunt",
      "escort",
      "diplomacy",
      "trade",
      "train",
    ]) {
      assert.ok(errandIds.has(expected as (typeof DISCIPLE_ERRAND_KINDS)[number]["id"]), `Missing errand kind: ${expected}`);
    }
    assert.equal(DISCIPLE_ERRAND_KINDS.length, 10);
    assert.ok(fs.readFileSync(path.join(WIN_DIR, "relationships/TieCard.tsx"), "utf8").includes("tie-errand-kind-"));
  });
});
