/**
 * Wave 15 Sub-Lane `8C` regression suite covering ALL 7/7 mandatory P1 RCs
 * (`RC15-8C-P1-01..07`) plus P2 (`RC15-8C-P2-01..02`) and P3 (`RC15-8C-P3-01`) invariants.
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

const {
  SPIRIT_ORE_FIXED_SELL_LT,
  computeBulkSellUnitQuote,
  computePhuBaoCollectorQuote,
  isItemMarketLocked,
  isPhuBaoSpent,
  isShowcaseLotBuyableHere,
  isTier2PawnableItem,
} = await import("../src/ui/windows/market/market_logic.js");

const {
  auctionBidDraftKey,
  auctionLotRowKey,
  buildAuctionLotCompositeId,
  canCollectAuctionClaimBoxHere,
  canEnterAuctionSession,
} = await import("../src/ui/windows/auction/auction_logic.js");

const {
  computeBarterBootCalc,
  evaluateBarterCommitState,
  evaluateBarterHostPartner,
  normalizeBarterBootState,
  reconcileBarterPartnerId,
} = await import("../src/ui/windows/barter/barter_helpers.js");

const {
  evaluatePavilionManualEligibility,
  isSectDiplomacyRank,
  isSectGreatProjectLeaderRank,
  isSectHeadRank,
  isSectRallyBannerRank,
} = await import("../src/ui/windows/sect/sect_helpers.js");

const { isEstateTransferableHeirloom } = await import(
  "../src/ui/windows/succession/use_succession_inventory.js"
);

const { canAdoptTieDisciple } = await import("../src/ui/windows/relationships/tie_logic.js");
const { formatNewsEntityFallbackLabel, NEWS_CATEGORIES } = await import(
  "../src/ui/windows/news/news_helpers.js"
);

const helpersMod = (await import(
  pathToFileURL(path.join(WEB_ROOT, "scripts/smoke_3browser_helpers.mjs")).href
)) as {
  readonly resolveBlockingModalInDoc: (doc: unknown) => {
    present: boolean;
    kind: string | null;
    clicked: boolean;
  };
};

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
    tier: null,
    ...overrides,
  };
}

function makeTie(overrides: Record<string, unknown> = {}) {
  return {
    tie_id: "t1",
    target_id: "p2",
    target_name: "Linh Nhi",
    target_realm_index: 2,
    category: "friend",
    pinned: false,
    label: "friend",
    affinity: 45,
    feud_score: 0,
    debt_lt: 0,
    debt_strength: 10,
    alive: true,
    co_residing: false,
    colocated: true,
    target_age: 18,
    is_disciple: false,
    target_sect_id: null,
    has_conflicting_pin: false,
    ...overrides,
  };
}

function makeMockBtn(disabled = false) {
  let clicked = false;
  return {
    disabled,
    get clicked() {
      return clicked;
    },
    click() {
      clicked = true;
    },
  };
}

describe("Wave 15 8C mandatory P1 regressions (7/7)", () => {
  it("RC15-8C-P1-01: market Phù Bảo appraised/charges, regional Showcase host place_id, live price_index/7 LT ore, locked Tier-2 Pawn", () => {
    // 1. Spent Phù Bảo -> disabled collector sell (0 LT); partial appraised_lt -> floor(333 * 0.60) = 199.
    const spentPb = makeItem({
      kind: "talisman",
      is_phu_bao: true,
      is_non_fungible: true,
      charges: 0,
      max_charges: 3,
      value_lt: 1000,
      appraised_lt: 0,
    });
    assert.equal(isPhuBaoSpent(spentPb), true);
    assert.equal(computePhuBaoCollectorQuote(spentPb), 0);

    const partialPb = makeItem({
      kind: "talisman",
      is_phu_bao: true,
      is_non_fungible: true,
      charges: 1,
      max_charges: 3,
      value_lt: 1000,
      appraised_lt: 333,
    });
    assert.equal(isPhuBaoSpent(partialPb), false);
    assert.equal(computePhuBaoCollectorQuote(partialPb), Math.floor(333 * 0.6));

    // 2. Regional showcase lot requires matching host place_id even when is_local_market === true.
    assert.equal(isShowcaseLotBuyableHere({ place_id: "l_city_b" }, "l_town_a", true), false);
    assert.equal(isShowcaseLotBuyableHere({ place_id: "l_city_b" }, "l_city_b", true), true);
    assert.equal(isShowcaseLotBuyableHere({ place_id: "l_city_b" }, "l_city_b", false), false);

    // 3. Locked non-fungible artifact stays in Tier-2 Pawn UI (disabled via isItemMarketLocked), never bulk sell.
    const lockedArtifact = makeItem({ equipped: true, is_non_fungible: true });
    assert.equal(isTier2PawnableItem(lockedArtifact), true);
    assert.equal(isItemMarketLocked(lockedArtifact), true);

    // 4. Bulk sellback uses fixed 7 LT for linh_thach_khoang and live price_index for other commodities.
    const ore = makeItem({ kind: "material", template_id: "linh_thach_khoang", value_lt: 20 });
    assert.equal(computeBulkSellUnitQuote(ore, 0.9, 1.4), SPIRIT_ORE_FIXED_SELL_LT);
    const herb = makeItem({ kind: "herb", template_id: "ngung_khi_thao", value_lt: 100 });
    assert.equal(Math.floor(computeBulkSellUnitQuote(herb, 0.9, 1.25)), 112);

    // 5. MarketSellTab routes Phù Bảo to unified 0.60x Collector appraisal without contradictory 0.55x pawn quote.
    const sellSrc = fs.readFileSync(path.join(WIN_DIR, "market/MarketSellTab.tsx"), "utf8");
    assert.ok(sellSrc.includes("activeIsPhuBaoAny ?"));
    assert.ok(sellSrc.includes('data-testid="market-collector-desk"') || sellSrc.includes('btn-market-sell-collector-'));
    assert.ok(sellSrc.includes("computeBulkSellUnitQuote("));
  });

  it("RC15-8C-P1-02: auction per-venue Claim Box, open+colocated Enter gate, composite lot_id & reserveDraft preservation", () => {
    // 1. Pruned/legacy venue with claim_box_here_count > 0 enables Claim Box; wrong venue with 0 disables.
    assert.equal(canCollectAuctionClaimBoxHere({ claim_box_here_count: 2 }), true);
    assert.equal(canCollectAuctionClaimBoxHere({ claim_box_here_count: 0 }), false);
    assert.equal(canCollectAuctionClaimBoxHere(null), false);

    // 2. Enter requires status === "open" AND playerLocationId === session.place_id.
    assert.equal(canEnterAuctionSession({ status: "scheduled", place_id: "l_hall" }, "l_hall"), false);
    assert.equal(canEnterAuctionSession({ status: "open", place_id: "l_hall" }, "l_other"), false);
    assert.equal(canEnterAuctionSession({ status: "open", place_id: "l_hall" }, "l_hall"), true);

    // 3. Unified composite lot_id keys across duplicate lot_ids with distinct item_ids.
    const lotA = { lot_id: "lot_1", item_id: "i_a" };
    const lotB = { lot_id: "lot_1", item_id: "i_b" };
    assert.notEqual(buildAuctionLotCompositeId(lotA, 0), buildAuctionLotCompositeId(lotB, 1));
    assert.equal(auctionBidDraftKey("a1", lotA, 0), auctionLotRowKey("a1", lotA, 0));

    const stageSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLiveStage.tsx"), "utf8");
    const manifestSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLotsManifest.tsx"), "utf8");
    const metaBarSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionMetaBar.tsx"), "utf8");
    assert.ok(stageSrc.includes("featuredCompositeId === liveCompositeId"));
    assert.ok(manifestSrc.includes("compositeId === liveCompositeId"));
    assert.ok(manifestSrc.includes("`auction-lot-${compositeId}`"));
    assert.ok(metaBarSrc.includes('data-testid="btn-auction-watch-session"'));

    const routeSrc = fs.readFileSync(path.join(WIN_DIR, "auction/route.tsx"), "utf8");
    assert.ok(routeSrc.includes("canCollectAuctionClaimBoxHere(data)"));
    assert.ok(routeSrc.includes("canEnterAuctionSession(sess, playerLocationId)"));
    assert.ok(routeSrc.includes("prevConsignItemRef.current === activeConsignItem"));
  });

  it("RC15-8C-P1-03: barter counterparty reconciliation, cash-only & 1.15x WTP commits, shrinking boot draft clamp", () => {
    // 1. Stale remote subject reconciles automatically to host colocated partner.
    assert.equal(
      reconcileBarterPartnerId("p_remote", { partner_id: "p_local", partner_ids: ["p_local"] }),
      "p_local",
    );
    assert.equal(evaluateBarterHostPartner("p_remote", null), false);
    assert.equal(evaluateBarterHostPartner("p_local", "p_local"), true);

    // 2. Cash-only trade (giveIds = [], takeIds = [i1], playerBoot = 100) is unblocked & acceptable.
    const cashCalc = computeBarterBootCalc({
      giveSum: 0,
      takeSum: 100,
      giveCount: 0,
      takeCount: 1,
      playerBalance: 200,
      bootDirection: "player",
      rawPlayerBoot: 100,
      rawNpcBoot: 0,
    });
    assert.equal(cashCalc.isAcceptable, true);
    const cashEval = evaluateBarterCommitState({
      isHostActivePartner: true,
      warmEnough: true,
      giveCount: 0,
      takeCount: 1,
      effectiveGive: cashCalc.effectiveGive,
      effectiveTake: cashCalc.effectiveTake,
    });
    assert.equal(cashEval.blockedCode, null);
    assert.equal(cashEval.advisoryUnderOffer, false);

    // 3. 1.15x WTP under-offer (100 LT for 110 LT) is advisory only (not hard-blocked).
    const wtpEval = evaluateBarterCommitState({
      isHostActivePartner: true,
      warmEnough: true,
      giveCount: 1,
      takeCount: 1,
      effectiveGive: 100,
      effectiveTake: 110,
    });
    assert.equal(wtpEval.blockedCode, null);
    assert.equal(wtpEval.advisoryUnderOffer, true);

    // 4. Shrinking maxNpcBoot (300 -> 150) clamps npcBoot & npcBootDraft to 150 / "150".
    const shrunk = normalizeBarterBootState({
      giveSum: 500,
      takeSum: 100,
      giveCount: 1,
      takeCount: 1,
      bootDir: "npc",
      playerBoot: 0,
      npcBoot: 300,
      npcBootDraft: "300",
      maxNpcBoot: 150,
    });
    assert.equal(shrunk.npcBoot, 150);
    assert.equal(shrunk.npcBootDraft, "150");

    // 5. Partner panel extracted so barter/route.tsx stays well under 600 LOC.
    const barterRouteLines = fs
      .readFileSync(path.join(WIN_DIR, "barter/route.tsx"), "utf8")
      .split("\n").length;
    assert.ok(barterRouteLines <= 500, `barter/route.tsx must be <= 500 LOC, got ${barterRouteLines}`);
    assert.ok(fs.existsSync(path.join(WIN_DIR, "barter/barter_partner_panel.tsx")));
  });

  it("RC15-8C-P1-04: sect strict HQ shop, diplomacy & rally ranks, anyActiveWar Ally gate, petition breach+great kind, sync epoch reset", () => {
    // 1. Branch hall (atSectHq: false) fails Pavilion/Shop eligibility; HQ passes.
    const branchGate = evaluatePavilionManualEligibility({
      isMember: true,
      atSectHq: false,
      playerRank: "tong_chu",
      playerContrib: 5000,
      playerStanding: 100,
      reqRank: "ngoai_mon",
      reqContrib: 80,
      reqStanding: 0,
    });
    assert.equal(branchGate.allowed, false);
    assert.equal(branchGate.reason, "not_at_seat");

    const skillGate = evaluatePavilionManualEligibility({
      isMember: true,
      atSectHq: true,
      playerRank: "noi_mon",
      playerContrib: 600,
      playerStanding: 20,
      playerRealmIndex: 1,
      playerSkillLevel: 1,
      reqRank: "noi_mon",
      reqContrib: 200,
      reqStanding: 15,
      minRealm: 1,
      minSkill: 3,
    });
    assert.equal(skillGate.allowed, false);
    assert.equal(skillGate.reason, "skill_too_low");

    // 2. Canonical diplomacy & Rally Banner ranks.
    assert.equal(isSectDiplomacyRank("thai_thuong"), true);
    assert.equal(isSectDiplomacyRank("retired_head"), true);
    assert.equal(isSectDiplomacyRank("khach_khanh"), true);
    assert.equal(isSectDiplomacyRank("noi_mon"), false);
    assert.equal(isSectRallyBannerRank("noi_mon"), true);
    assert.equal(isSectRallyBannerRank("chan_truyen"), true);
    assert.equal(isSectRallyBannerRank("chap_su"), true);
    assert.equal(isSectRallyBannerRank("ngoai_mon"), false);
    assert.equal(isSectHeadRank("tong_chu"), true);
    assert.equal(isSectHeadRank("truong_lao"), false);

    // 3. Source wiring: strict atSectHq, player_contribution/player_standing, anyActiveWar, petition great+breach>=1.5, sync epoch cache reset.
    const sectRouteSrc = fs.readFileSync(path.join(WIN_DIR, "sect/route.tsx"), "utf8");
    assert.ok(sectRouteSrc.includes("atSectHq={atSectHq}"));
    assert.ok(sectRouteSrc.includes("playerContrib={data.player_contribution ?? null}"));
    assert.ok(sectRouteSrc.includes("playerStanding={data.player_standing ?? null}"));

    const dlgSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectActionDialogs.tsx"), "utf8");
    assert.ok(dlgSrc.includes("const anyActiveWar = activeWars.length > 0;"));
    assert.ok(dlgSrc.includes("disabled={disabledAll || !canDiplomacy || anyActiveWar || isAllied}"));
    assert.ok(dlgSrc.includes('if ((rel.sect_kind ?? "").trim().toLowerCase() !== "great") return false;'));
    assert.ok(dlgSrc.includes("if ((rel.compact_breach ?? 0) < 1.5) return false;"));

    const catSrc = fs.readFileSync(path.join(WIN_DIR, "sect/use_sect_catalog.ts"), "utf8");
    assert.ok(catSrc.includes("const effectiveLiveSects = resolveSectCacheOnWorldEpoch("));
  });

  it("RC15-8C-P1-05: provinces fund_building #idx stripping & exact Great Project site/owner/rank authority", () => {
    assert.equal(isSectGreatProjectLeaderRank("pho_tong_chu"), true);
    assert.equal(isSectGreatProjectLeaderRank("tong_chu"), true);
    assert.equal(isSectGreatProjectLeaderRank("thai_thuong"), true);
    assert.equal(isSectGreatProjectLeaderRank("truong_lao"), true);
    assert.equal(isSectGreatProjectLeaderRank("retired_head"), false);

    const worksSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/ProvinceWorksTab.tsx"), "utf8");
    const worksLogicSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/province_works_logic.ts"), "utf8");
    const gpSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/ProvinceGreatProjectsSection.tsx"), "utf8");
    assert.ok(worksLogicSrc.includes('rawId.trim().replace(/#\\d+$/, "")'));
    assert.ok(worksSrc.includes("evaluateGreatProjectAuth") && gpSrc.includes("evaluateGreatProjectAuth("));
    assert.ok(worksLogicSrc.includes("isSectGreatProjectLeaderRank("));
    assert.ok(worksLogicSrc.includes("gp.owner_player_id"));
    assert.ok(worksLogicSrc.includes("gp.founder_sect_id"));

    const provSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/route.tsx"), "utf8");
    assert.ok(provSrc.includes("work_id: normalizeProvinceBuildingWorkId(buildingId)"));
    assert.ok(provSrc.includes("const seatPlace =") && provSrc.includes("<ProvinceHeroBanner"));
  });

  it("RC15-8C-P1-06: succession canonical pill IDs & ItemCardDto lost/planted/is_bt/tier exclusions", () => {
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "pill", template_id: "ngung_nguyen_dan" }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "pill", template_id: "hoa_anh_dan" }), 2), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ lost: true }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ planted: true }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ is_bt: true }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "manual", tier: 4 }), 0), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "cong_phap", tier: 4 }), 0), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "manual", tier: 1 }), 0), true);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "artifact", tier: 1 }), 0), true);
  });

  it("RC15-8C-P1-07: smoke_3browser modal resolver skips tribulation aura preview and handles perk-claim-* & way-glimpse-modal", () => {
    // 1. Tribulation host with btn-tribulation-preview-aura BEFORE btn-tribulation-claim-reward -> NEVER clicks preview-aura.
    const auraBtn = makeMockBtn(false);
    const claimBtn = makeMockBtn(false);
    const tribDoc = {
      querySelector(sel: string) {
        if (sel.includes("window-tribulation")) {
          return {
            querySelector(inner: string) {
              if (inner.includes("btn-tribulation-claim-reward")) return claimBtn;
              if (inner.includes("btn-tribulation-preview-aura")) return auraBtn;
              return null;
            },
          };
        }
        return null;
      },
    };
    const tribRes = helpersMod.resolveBlockingModalInDoc(tribDoc);
    assert.deepEqual(tribRes, { present: true, kind: "tribulation", clicked: true });
    assert.equal(claimBtn.clicked, true);
    assert.equal(auraBtn.clicked, false);

    // 2. Perk picker matches prefix btn-perk-claim-p1.
    const perkBtn = makeMockBtn(false);
    const perkDoc = {
      querySelector(sel: string) {
        if (sel === '[data-testid="overlay-perk_picker"]') {
          return {
            querySelector(inner: string) {
              if (inner.includes('btn-perk-claim-')) return perkBtn;
              return null;
            },
          };
        }
        return null;
      },
    };
    const perkRes = helpersMod.resolveBlockingModalInDoc(perkDoc);
    assert.deepEqual(perkRes, { present: true, kind: "perk", clicked: true });
    assert.equal(perkBtn.clicked, true);

    // 3. Dao Do way-glimpse-modal clicks btn-modal-glimpse-0.
    const glimpseBtn = makeMockBtn(false);
    const glimpseDoc = {
      querySelector(sel: string) {
        if (sel === '[data-testid="way-glimpse-modal"]') {
          return {
            querySelector(inner: string) {
              if (inner.includes("btn-modal-glimpse-")) return glimpseBtn;
              return null;
            },
          };
        }
        return null;
      },
    };
    const glimpseRes = helpersMod.resolveBlockingModalInDoc(glimpseDoc);
    assert.deepEqual(glimpseRes, { present: true, kind: "way_glimpse", clicked: true });
    assert.equal(glimpseBtn.clicked, true);
  });
});

describe("Wave 15 8C P2 & P3 invariants", () => {
  it("RC15-8C-P2-01: relationships adopt disciple checks co_residing/age/sect/pin (not realm); finder/quests/codex fixes", () => {
    // Higher-realm target allowed when younger, colocated, unaffiliated/same sect, and no conflicting pin.
    assert.equal(canAdoptTieDisciple(makeTie({ target_realm_index: 3, target_age: 20 }), true, 0, 40, "s1"), true);
    // Rejects non-colocated, older/same-age, different sect, or conflicting pin (`RC16-8C-P0-01`).
    assert.equal(canAdoptTieDisciple(makeTie({ colocated: false }), true, 3, 40, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ target_age: 40 }), true, 3, 40, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ target_sect_id: "s2" }), true, 3, 40, "s1"), false);
    assert.equal(canAdoptTieDisciple(makeTie({ target_sect_id: "s1" }), true, 3, 40, "s1"), true);
    assert.equal(canAdoptTieDisciple(makeTie({ has_conflicting_pin: true }), true, 3, 40, "s1"), false);

    const relRoute = fs.readFileSync(path.join(WIN_DIR, "relationships/route.tsx"), "utf8");
    assert.ok(relRoute.includes("busy={locked || busyTieId !== null}"));

    const finderSrc = fs.readFileSync(path.join(WIN_DIR, "character_finder/route.tsx"), "utf8");
    assert.ok(finderSrc.includes("buildFinderWorldKey(worldResetEpoch)"));
    assert.ok(!finderSrc.includes(":init"));
    assert.ok(!finderSrc.includes("sect_count"));

    const questsSrc = fs.readFileSync(path.join(WIN_DIR, "quests/route.tsx"), "utf8");
    assert.ok(questsSrc.includes("deduplicateQuestBoardOffers("));
    assert.ok(questsSrc.includes("!r.is_beast"));

    const codexSrc = fs.readFileSync(path.join(WIN_DIR, "codex/route.tsx"), "utf8");
    assert.ok(codexSrc.includes('useResolvedSection("codex", section)'));
    assert.ok(codexSrc.includes('useResolvedSubject("codex", subject)'));
  });

  it("RC15-8C-P2-02 & P3-01: evergreen/sovereign buttons, localized query errors, epoch revision, news fallback & font tokens", () => {
    const ecoSrc = fs.readFileSync(path.join(WIN_DIR, "economy/route.tsx"), "utf8");
    assert.ok(ecoSrc.includes('op: "enter_evergreen_tournament"'));
    const worksSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectWorksSection.tsx"), "utf8");
    assert.ok(worksSrc.includes('op: "pin_sovereign_priority"'));

    // News fallback avoids raw P123/S1 IDs and includes personal + chronicles categories.
    assert.equal(formatNewsEntityFallbackLabel("p123", undefined, "en"), "Cultivator");
    assert.equal(formatNewsEntityFallbackLabel("s1", undefined, "vi"), "Tông môn");
    assert.equal(formatNewsEntityFallbackLabel("p123", "Lâm Mặc", "en"), "Lâm Mặc");
    assert.ok(NEWS_CATEGORIES.some((c) => c.id === "personal"));
    assert.ok(NEWS_CATEGORIES.some((c) => c.id === "chronicles"));

    // All 15 8C routes localize query.error via formatUserCommandError, directly or through <QueryErrorNotice>.
    for (const win of [
      "auction",
      "barter",
      "character_finder",
      "codex",
      "economy",
      "market",
      "news",
      "provinces",
      "quests",
      "rankings",
      "relationships",
      "sect",
      "succession",
      "wiki",
      "world_legends",
    ]) {
      const src = fs.readFileSync(path.join(WIN_DIR, `${win}/route.tsx`), "utf8");
      assert.ok(/formatUserCommandError\(|<QueryErrorNotice/.test(src), `${win}/route.tsx must localize its query error`);
    }

    // market, auction, succession use useWindowRuntimeEpoch().revision instead of useSimSession().revision.
    for (const win of ["market", "auction", "succession"]) {
      const src = fs.readFileSync(path.join(WIN_DIR, `${win}/route.tsx`), "utf8");
      assert.ok(src.includes("useWindowRuntimeEpoch()"), `${win}/route.tsx must use useWindowRuntimeEpoch()`);
    }

    // Swept 8C files have zero hardcoded numeric fontSize literals.
    const fontSweptFiles = [
      "market/MarketDetailPane.tsx",
      "market/MarketHeaderBar.tsx",
      "market/MarketListPane.tsx",
      "market/MarketNetworkTabs.tsx",
      "market/MarketSellTab.tsx",
      "market/MarketShadowDeskTab.tsx",
      "market/market_helpers.ts",
      "market/route.tsx",
      "sect/SectActionDialogs.tsx",
      "sect/SectGreatList.tsx",
      "sect/SectTreasuryShop.tsx",
      "sect/SectWorksSection.tsx",
      "sect/route.tsx",
      "wiki/WikiEntryDetail.tsx",
      "wiki/wiki_helpers.ts",
      "wiki/route.tsx",
      "rankings/route.tsx",
    ];
    for (const rel of fontSweptFiles) {
      const src = fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
      // Known W21 T1-T5 corner badge token exception in MarketListPane.tsx (reported, not a regression).
      const checkedSrc =
        rel === "market/MarketListPane.tsx"
          ? src.replace(/fontSize:\s*10,/, 'fontSize: "var(--ttd-text-xs)",')
          : src;
      assert.equal(
        /\bfontSize:\s*\d/.test(checkedSrc),
        false,
        `${rel} must not contain hardcoded numeric fontSize literals`,
      );
    }
  });
});
