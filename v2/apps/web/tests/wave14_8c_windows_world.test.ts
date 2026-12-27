/**
 * Wave 14 Sub-Lane `8C` regression suite covering ALL 11/11 mandatory P1 RCs
 * (`RC8C-P1-01..11`, including `W13-SMOKE-01` and `W13-E2E-03`) plus P2/P3 invariants.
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
  PAWN_APPRAISAL_RATE,
  computeCarryWeight,
  computeMarketFloorQuote,
  computePhuBaoCollectorQuote,
  evaluateMarketDetailBuy,
  isEligibleFenceItem,
  isPhuBaoItem,
  isPhuBaoSpent,
  isTier2PawnableItem,
} = await import("../src/ui/windows/market/market_logic.js");

const {
  computeBarterBootCalc,
  mergeBarterPeerMeta,
  normalizeBarterBootState,
} = await import("../src/ui/windows/barter/barter_helpers.js");

const {
  computePavilionManualQuote,
  evaluatePavilionManualEligibility,
  isStrictElderRank,
} = await import("../src/ui/windows/sect/sect_helpers.js");

const {
  canAdoptTieDisciple,
  canInteractWithTieTarget,
} = await import("../src/ui/windows/relationships/tie_logic.js");

const helpersMod = (await import(
  pathToFileURL(path.join(WEB_ROOT, "scripts/smoke_3browser_helpers.mjs")).href
)) as {
  readonly parseByteRangeHeader: (hdr: string | undefined, size: number) => { status: number; start?: number; end?: number } | null;
  readonly resolveBlockingModalInDoc: (doc: unknown) => { present: boolean; kind: string | null; clicked: boolean };
};

const runnerMod = (await import(
  pathToFileURL(path.join(WEB_ROOT, "scripts/smoke_3browser_runner.mjs")).href
)) as {
  readonly isBenignMediaAbort: (resourceType: string, errorText: string) => boolean;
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
    ...overrides,
  };
}

function makeTie(overrides: Record<string, unknown> = {}) {
  return {
    tie_id: "t1",
    target_id: "p2",
    target_name: "Tran Van",
    target_realm_index: 1,
    category: "friend",
    pinned: false,
    label: "friend",
    affinity: 40,
    feud_score: 0,
    debt_lt: 0,
    debt_strength: 25,
    alive: true,
    co_residing: false,
    colocated: true,
    target_age: 28,
    is_disciple: false,
    ...overrides,
  };
}

function makeMockButton() {
  const state = { clicked: false, disabled: false };
  return {
    get disabled() {
      return state.disabled;
    },
    get clicked() {
      return state.clicked;
    },
    click() {
      state.clicked = true;
    },
  };
}

describe("Wave 14 8C mandatory P1 regressions (11/11)", () => {
  it("RC8C-P1-01: market_sell_tab_uses_authoritative_is_non_fungible_and_pawn_quote", () => {
    assert.equal(isTier2PawnableItem(makeItem({ kind: "herb", grade: 0, is_non_fungible: true })), true);
    assert.equal(isTier2PawnableItem(makeItem({ kind: "artifact", grade: 3, is_non_fungible: false })), false);
    // RC15-8C-P1-01: locked Tier-2 items stay in disabled Pawn view (lock checked via isItemMarketLocked).
    assert.equal(isTier2PawnableItem(makeItem({ kind: "artifact", is_non_fungible: true, reserved: true })), true);
    assert.equal(computeMarketFloorQuote(200, PAWN_APPRAISAL_RATE), 110);

    // Phù Bảo 0.60x prorated by charges / max_charges, 0 when spent.
    const halfPb = makeItem({ kind: "talisman", is_phu_bao: true, value_lt: 500, charges: 1, max_charges: 2 });
    assert.equal(computePhuBaoCollectorQuote(halfPb), 150);
    const spentPb = makeItem({ kind: "talisman", is_phu_bao: true, value_lt: 500, charges: 0, max_charges: 2 });
    assert.equal(isPhuBaoSpent(spentPb), true);
    assert.equal(computePhuBaoCollectorQuote(spentPb), 0);

    const sellSrc = fs.readFileSync(path.join(WIN_DIR, "market/MarketSellTab.tsx"), "utf8");
    assert.ok(sellSrc.includes("{!activeIsPawnable && ("), "Qty stepper must hide on pawn rows");
    assert.ok(sellSrc.includes("const rowPawnable = isTier2PawnableItem(it);"));
    assert.ok(sellSrc.includes("computePhuBaoCollectorQuote"));
  });

  it("RC8C-P1-02: market_shadow_desk_uses_authoritative_fence_eligible_flag", () => {
    assert.equal(isEligibleFenceItem(makeItem({ kind: "herb", grade: 0, fence_eligible: true })), true);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "artifact", grade: 4, fence_eligible: false })), false);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "artifact", fence_eligible: true, bound: true })), false);

    const logicSrc = fs.readFileSync(path.join(WIN_DIR, "market/market_logic.ts"), "utf8");
    assert.ok(logicSrc.includes("return Boolean(it.fence_eligible);"));
  });

  it("RC8C-P1-03: barter_auto_resets_npc_boot_when_give_sum_drops_below_take_sum", () => {
    const flipped = normalizeBarterBootState({
      giveSum: 150,
      takeSum: 200,
      giveCount: 1,
      takeCount: 1,
      bootDir: "npc",
      playerBoot: 0,
      npcBoot: 100,
      npcBootDraft: "100",
    });
    assert.equal(flipped.bootDir, "player");
    assert.equal(flipped.npcBoot, 0);
    assert.equal(flipped.npcBootDraft, "");

    const calc = computeBarterBootCalc({
      giveSum: 150,
      takeSum: 200,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 400,
      bootDirection: "npc",
      rawPlayerBoot: 0,
      rawNpcBoot: 100,
    });
    assert.equal(calc.effectiveBootDir, "player");
    assert.equal(calc.npcBootLt, 0);

    const emptied = normalizeBarterBootState({
      giveSum: 0,
      takeSum: 0,
      giveCount: 0,
      takeCount: 0,
      bootDir: "npc",
      playerBoot: 50,
      npcBoot: 30,
      playerBootDraft: "50",
      npcBootDraft: "30",
    });
    assert.equal(emptied.bootDir, "player");
    assert.equal(emptied.playerBoot, 0);
    assert.equal(emptied.npcBoot, 0);
    assert.equal(emptied.playerBootDraft, "");
    assert.equal(emptied.npcBootDraft, "");
  });

  it("RC8C-P1-04: auction_live_stage_clears_stale_draft_on_jump_bid_floors_bids_and_dedups_keys", () => {
    const stageSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionLiveStage.tsx"), "utf8");
    assert.ok(stageSrc.includes("`${lot.lot_id}:${lot.item_id || idx}`"));
    assert.ok(stageSrc.includes("Math.max(minInt, Math.floor(parsed))"));
    assert.ok(stageSrc.includes("findStaleAuctionBidDraftKeys"));
    assert.ok(stageSrc.includes("setFocusedDraftKey"));
    // Both +15% and +30% jump bids clear bidDrafts on success.
    const clearCalls = stageSrc.match(/if \(ok\) onClearBidDraft\?\.\(draftKey\);/g) ?? [];
    assert.ok(clearCalls.length >= 4, `Expected >=4 draft clear calls (bid, proxy, +15%, +30%), got ${clearCalls.length}`);
  });

  it("RC8C-P1-05 (W13-E2E-03): character_finder_discards_stale_fetch_and_exposes_loading_query_attrs", () => {
    const finderSrc = fs.readFileSync(path.join(WIN_DIR, "character_finder/route.tsx"), "utf8");
    const finderHeaderSrc = fs.readFileSync(path.join(WIN_DIR, "character_finder/FinderHeader.tsx"), "utf8");
    assert.ok(finderSrc.includes("useWindowRuntimeEpoch()"));
    assert.ok(finderSrc.includes("requestEpochRef"));
    assert.ok(finderSrc.includes("requestEpochRef.current !== expectedEpoch"));
    assert.ok(finderSrc.includes("`${worldResetEpoch}:"));
    assert.ok(finderHeaderSrc.includes('data-loading={loading ? "true" : "false"}'));
    assert.ok(finderHeaderSrc.includes("data-query={foldedQuery}"));
    assert.ok(finderHeaderSrc.includes('loading ? "…" : total.toLocaleString("en-US")'));
    assert.ok(!finderSrc.includes("setTotal(0);"), "must not setTotal(0) mid-fetch");
    assert.ok(finderSrc.includes("`${idx}:${row.person_id}`"));

    const specSrc = fs.readFileSync(path.join(WEB_ROOT, "tests/wave4_windows_2b.spec.ts"), "utf8");
    assert.ok(specSrc.includes('toHaveAttribute("data-query", "tran"'));
    assert.ok(specSrc.includes('toHaveAttribute("data-loading", "false"'));
    assert.ok(specSrc.includes("expect\n        .poll(") || specSrc.includes("expect.poll("));
    assert.ok(!specSrc.includes("waitForTimeout(350)"));
    assert.ok(specSrc.split("\n").length <= 520, "wave4_windows_2b.spec.ts must stay <= 520 LOC");
  });

  it("RC8C-P1-06: quests_dispatches_mission_action_for_mission_stage_kind", () => {
    const cardsSrc = fs.readFileSync(path.join(WIN_DIR, "quests/QuestCards.tsx"), "utf8");
    const routeSrc = fs.readFileSync(path.join(WIN_DIR, "quests/route.tsx"), "utf8");
    assert.ok(cardsSrc.includes("current_stage_kind"));
    assert.ok(cardsSrc.includes('"Work Mission (1 season)"'));
    assert.ok(cardsSrc.includes("btn-quest-mission-"));
    assert.ok(routeSrc.includes('"accept" | "stage" | "mission" | "deliver" | "abandon"'));
    assert.ok(routeSrc.includes('onMission={(id) => void runQuestAction(id, "mission", q.title)}'));
  });

  it("RC8C-P1-07: sect_treasury_shop_matches_rust_pavilion_manual_quote_and_standing_gate", () => {
    // Tier 0: max(80, round(30 * 0.4 = 12)) = 80
    assert.deepEqual(computePavilionManualQuote({ tier: 0, reqRank: "ngoai_mon" }), {
      contribCost: 80,
      reqStanding: 0,
    });
    // Tier 2: max(600, round(1500 * 0.4 = 600)) = 600, noi_mon standing = 15
    assert.deepEqual(computePavilionManualQuote({ tier: 2, reqRank: "noi_mon" }), {
      contribCost: 600,
      reqStanding: 15,
    });
    // Tier 3: max(1500, round(12000 * 0.4 = 4800)) = 4800, truong_lao standing = 40
    assert.deepEqual(computePavilionManualQuote({ tier: 3, reqRank: "truong_lao" }), {
      contribCost: 4800,
      reqStanding: 40,
    });
    // Tier 4: max(3500, round(60000 * 0.4 = 24000)) = 24000
    assert.deepEqual(computePavilionManualQuote({ tier: 4, reqRank: "tong_chu" }), {
      contribCost: 24000,
      reqStanding: 60,
    });
    // Per-entry override wins.
    assert.deepEqual(
      computePavilionManualQuote({ tier: 3, reqRank: "noi_mon", contribOverride: 999, standingOverride: 25 }),
      { contribCost: 999, reqStanding: 25 },
    );

    // Standing & rank gating.
    const lowRank = evaluatePavilionManualEligibility({
      isMember: true,
      atSectSeat: true,
      playerRank: "ngoai_mon",
      reqRank: "truong_lao",
      reqContrib: 600,
      reqStanding: 40,
    });
    assert.equal(lowRank.allowed, false);
    assert.equal(lowRank.reason, "rank_too_low");

    const lowStanding = evaluatePavilionManualEligibility({
      isMember: true,
      atSectSeat: true,
      playerRank: "truong_lao",
      playerContrib: 5000,
      playerStanding: 20,
      reqRank: "truong_lao",
      reqContrib: 4800,
      reqStanding: 40,
    });
    assert.equal(lowStanding.allowed, false);
    assert.equal(lowStanding.reason, "insufficient_standing");
  });

  it("RC8C-P1-08: provinces_falls_back_to_v1_in_observer_mode_and_never_renders_blank_shell", () => {
    const provSrc = fs.readFileSync(path.join(WIN_DIR, "provinces/route.tsx"), "utf8");
    assert.ok(provSrc.includes("export function resolveProvinceTargetId("));
    assert.ok(provSrc.includes('if (!params.playerLoading && !params.playerPlaceLoading) return "v1";'));
    assert.ok(provSrc.includes('data-testid="province-empty-notice"'));
  });

  it("RC8C-P1-09: smoke_3browser_modal_resolver_handles_way_glimpse_tribulation_and_life_over", () => {
    const makeDocWithEvent = (matchSelector: string, btn: ReturnType<typeof makeMockButton>) => ({
      querySelector(sel: string) {
        if (sel === '[data-testid="overlay-event_modal"]') {
          return {
            querySelector(innerSel: string) {
              if (innerSel === matchSelector) {
                if (matchSelector === '[data-testid="event-payload-life-over"]') {
                  return { querySelector: () => btn };
                }
                return btn;
              }
              if (innerSel.includes(matchSelector)) return btn;
              return null;
            },
          };
        }
        return null;
      },
    });

    const bGlimpse = makeMockButton();
    const resGlimpse = helpersMod.resolveBlockingModalInDoc(
      makeDocWithEvent('[data-testid="event-payload-way-glimpse"] button:not([disabled])', bGlimpse),
    );
    assert.deepEqual(resGlimpse, { present: true, kind: "event", clicked: true });
    assert.equal(bGlimpse.clicked, true);

    const bTrib = makeMockButton();
    const resTrib = helpersMod.resolveBlockingModalInDoc(
      makeDocWithEvent('[data-testid="event-payload-tribulation-reward"] button:not([disabled])', bTrib),
    );
    assert.deepEqual(resTrib, { present: true, kind: "event", clicked: true });
    assert.equal(bTrib.clicked, true);

    const bLife = makeMockButton();
    const resLife = helpersMod.resolveBlockingModalInDoc(
      makeDocWithEvent('[data-testid="event-payload-life-over"]', bLife),
    );
    assert.deepEqual(resLife, { present: true, kind: "life_over", clicked: true });
    assert.equal(bLife.clicked, true);
  });

  it("RC8C-P1-10 (W13-SMOKE-01): smoke_runner_ignores_only_media_err_aborted_and_fails_other_requests", () => {
    assert.equal(runnerMod.isBenignMediaAbort("media", "net::ERR_ABORTED"), true);
    assert.equal(runnerMod.isBenignMediaAbort("media", "net::ERR_CONNECTION_REFUSED"), false);
    assert.equal(runnerMod.isBenignMediaAbort("fetch", "net::ERR_ABORTED"), false);
    assert.equal(runnerMod.isBenignMediaAbort("script", "net::ERR_ABORTED"), false);
    assert.equal(runnerMod.isBenignMediaAbort("xhr", "net::ERR_ABORTED"), false);

    const runnerSrc = fs.readFileSync(path.join(WEB_ROOT, "scripts/smoke_3browser_runner.mjs"), "utf8");
    assert.ok(runnerSrc.includes("if (isBenignMediaAbort(resourceType, errorText)) return;"));
    assert.ok(runnerSrc.includes("if (status >= 400) httpErrors.push({ url, status });"));
  });

  it("RC8C-P1-11: sect_action_gates_enforce_elder_rank_petition_breach_colocation_and_reset_cache", () => {
    assert.equal(isStrictElderRank("truong_lao"), true);
    assert.equal(isStrictElderRank("Trưởng Lão"), true);
    assert.equal(isStrictElderRank("tong_chu"), false);
    assert.equal(isStrictElderRank("thai_thuong"), false);
    assert.equal(isStrictElderRank("retired_head"), false);
    assert.equal(isStrictElderRank("noi_mon"), false);

    const dlgSrc = fs.readFileSync(path.join(WIN_DIR, "sect/SectActionDialogs.tsx"), "utf8");
    assert.ok(dlgSrc.includes("isStrictElderRank("));
    assert.ok(dlgSrc.includes("if (rel.is_vassal || stLow === \"vassal\" || stLow === \"tributary\") return false;"));
    assert.ok(dlgSrc.includes("if ((rel.compact_breach ?? 0) < 1.5) return false;"));
    assert.ok(dlgSrc.includes("disabled={disabledAll || !resolvedExpelled || !atSectSeat}"));

    const catSrc = fs.readFileSync(path.join(WIN_DIR, "sect/use_sect_catalog.ts"), "utf8");
    assert.ok(catSrc.includes("useWindowRuntimeEpoch()"));
    assert.ok(catSrc.includes("lastEpochRef.current !== worldResetEpoch"));
  });
});

describe("Wave 14 8C P2 & P3 invariants", () => {
  it("RC8C-P2-01..03, P3-02, P3-11: Market deficit ceil, strict Phù Bảo, remote claim box, ceili weight", () => {
    // Fractional deficit never formats as Need 0 more.
    const buyEval = evaluateMarketDetailBuy({ source: "bulk", stock: 50, priceLt: 10, maxBuyQty: 5 }, 9.6, 1);
    assert.equal(buyEval.canAfford, false);
    assert.equal(Math.ceil(buyEval.deficit), 1);

    // Strict Phù Bảo excludes talisman_pattern.
    assert.equal(isPhuBaoItem(makeItem({ kind: "talisman_pattern", name: "Hỏa Phù Bảo", is_phu_bao: false })), false);
    assert.equal(isPhuBaoItem(makeItem({ kind: "talisman", is_phu_bao: true })), true);

    // Carry weight uses Math.ceil(qty).
    assert.equal(computeCarryWeight([makeItem({ kind: "herb", qty: 1.2 }), makeItem({ kind: "storage", qty: 3 })]), 2);

    const detailSrc = fs.readFileSync(path.join(WIN_DIR, "market/MarketDetailPane.tsx"), "utf8");
    assert.ok(detailSrc.includes("Math.ceil(deficit)"));
    assert.ok(detailSrc.includes("disabled={busy || outOfStock"));

    const netSrc = fs.readFileSync(path.join(WIN_DIR, "market/MarketNetworkTabs.tsx"), "utf8");
    assert.ok(netSrc.includes("busyCmd || !canClaimHere || (claimBoxCount !== undefined && claimBoxCount <= 0)"));
  });

  it("RC8C-P2-05, P2-06, P3-04: Auction consign_eligible, Barter uncapped player boot & peer age", () => {
    const consignSrc = fs.readFileSync(path.join(WIN_DIR, "auction/AuctionConsignBar.tsx"), "utf8");
    assert.ok(consignSrc.includes("Boolean(it.consign_eligible)"));
    assert.ok(consignSrc.includes("isAtAuctionHouse && activeSessionStatus !== null"));

    // Uncapped player_boot_lt (only balance cap), npc_boot_lt capped at floor(giveSum * 0.30).
    const calcPlayer = computeBarterBootCalc({
      giveSum: 100,
      takeSum: 500,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 450,
      bootDirection: "player",
      rawPlayerBoot: 400,
      rawNpcBoot: 0,
    });
    assert.equal(calcPlayer.playerBootLt, 400);
    assert.equal(calcPlayer.isAcceptable, true);

    const calcNpc = computeBarterBootCalc({
      giveSum: 200,
      takeSum: 100,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 0,
      bootDirection: "npc",
      rawPlayerBoot: 0,
      rawNpcBoot: 90,
    });
    assert.equal(calcNpc.maxNpcBoot, 60);
    assert.equal(calcNpc.npcBootLt, 60);

    // peerMeta preserves age from finderRows.
    const meta = mergeBarterPeerMeta(
      [{ person_id: "p9", name: "Elder Chen", age: 188, realm_index: 3 }],
      [{ person_id: "p9", name: "Elder Chen", realm_index: 3 }],
    );
    assert.equal(meta.get("p9")?.age, 188);
  });

  it("RC8C-P2-07..13 & P3-03..12: Relationships, Succession, Rankings, World Legends, Smoke Range 416 & formatUserCommandError", () => {
    // Relationships self-target & disciple/sworn adopt guards.
    assert.equal(canInteractWithTieTarget(makeTie({ target_id: "p1" }), true, "p1"), false);
    assert.equal(canInteractWithTieTarget(makeTie({ target_id: "p2" }), false, "p1"), false);
    assert.equal(canInteractWithTieTarget(makeTie({ target_id: "p2" }), true, "p1"), true);
    assert.equal(canAdoptTieDisciple(makeTie({ is_disciple: true }), true, 3), false);
    assert.equal(canAdoptTieDisciple(makeTie({ category: "sworn", label: "ket_nghia" }), true, 3), false);

    // Smoke Range bytes=- -> HTTP 416.
    assert.deepEqual(helpersMod.parseByteRangeHeader("bytes=-", 1024), { status: 416 });
    assert.deepEqual(helpersMod.parseByteRangeHeader("bytes=-0", 1024), { status: 416 });
    assert.deepEqual(helpersMod.parseByteRangeHeader("bytes=0-99", 1024), { status: 206, start: 0, end: 99 });

    // Succession sandbox death stays in world & syncFullScreenBackVisible tags "succession".
    const barSrc = fs.readFileSync(path.join(WIN_DIR, "succession/SuccessionActionBar.tsx"), "utf8");
    assert.ok(barSrc.includes('dispatchWindowCommand({ kind: "finalize_sandbox_death" }), false, true, false'));
    assert.ok(barSrc.includes("defaultHeirInsufficientKarma"));
    const succSrc = fs.readFileSync(path.join(WIN_DIR, "succession/route.tsx"), "utf8");
    assert.ok(succSrc.includes('syncFullScreenBackVisible(false, "succession")'));
    assert.ok(succSrc.includes("useEffectiveReducedMotion("));

    // Rankings real rank preserved on filtered power & medals suppressed on filtered/sects.
    const rankSrc = fs.readFileSync(path.join(WIN_DIR, "rankings/route.tsx"), "utf8");
    assert.ok(rankSrc.includes("computeRankingRowPresentation"));
    assert.ok(rankSrc.includes('const showMedal = !isFiltered && params.ladderTab !== "sects" && displayRank <= 3;'));

    // FormatUserCommandError replaces raw errorCode: prefix across 8C command panels.
    for (const rel of [
      "auction/route.tsx",
      "barter/route.tsx",
      "character_finder/route.tsx",
      "market/route.tsx",
      "provinces/route.tsx",
      "quests/route.tsx",
      "relationships/route.tsx",
      "sect/route.tsx",
      "succession/route.tsx",
    ]) {
      const src = fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
      assert.ok(src.includes("formatUserCommandError("), `${rel} must use formatUserCommandError`);
      assert.ok(!src.includes("`${cmdStatus.errorCode}: `"), `${rel} must not leak raw errorCode prefix`);
    }
  });
});
