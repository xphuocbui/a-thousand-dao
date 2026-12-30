/**
 * T-048 + T-066 web UI: Refining, Alchemy and Talismans show only the server's quotes and `CraftOutcomeDto`,
 * and the Sect window shows only the server's join verdict, stipend, co-pay, ratings and access status.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type {
  Command,
  CraftOutcomeDto,
  ItemCardDto,
  PhuBaoTierQuoteDto,
  RefiningTierQuoteDto,
  SectJoinEligibilityDto,
  SectView,
  SectWarDto,
  TalismanDetailView,
  TalismanPatternDto,
  WireReply,
} from "@ttd/bridge-types";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if ((specifier.startsWith("./") || specifier.startsWith("../")) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) return nextResolve(pathToFileURL(candidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && url.endsWith(".css")) return { format: "module", source: "export default {};", shortCircuit: true };
    if (url.startsWith("file:") && (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))) {
      const fileName = fileURLToPath(url);
      const raw = fs.readFileSync(fileName, "utf8").replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      const out = ts.transpileModule(raw, {
        fileName,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");

const { buildRefiningOutcomePayload, craftAgainBlockReason, craftOutcomeFromReply, runCraftCommands } = await import("../src/ui/windows/refining/craft_outcome.js");
const { evaluateForgeConfirmReasons, forgeBlockReason, forgeCostIsMinimum, forgeCostLt, planAutoFillMaterials, resolveForgeQuote, summarizeSlottedMaterials } = await import("../src/ui/windows/refining/refining_preview_logic.js");
const { RefiningOutcomeModal } = await import("../src/ui/windows/refining/RefiningOutcomeModal.js");
const { buildSealConfirmPreview, catalystWarning, deriveTalismanCrafterStats, drawBlockReason, findPhuBaoQuote, resolveTalismanDrawQuote, sealBlockReason } = await import("../src/ui/windows/talismans/talisman_preview_logic.js");
const talismanHelpers = await import("../src/ui/windows/talismans/talisman_helpers.js");
const { DEFAULT_TALISMAN_CONFIG } = talismanHelpers;
const { TalismanConfirmSealModal } = await import("../src/ui/windows/talismans/TalismanConfirmSealModal.js");
const { TalismanSealControlBar } = await import("../src/ui/windows/talismans/TalismanSealControlBar.js");
const { buildSectBannerPills, isCopayActive, resolveJoinGate, resolveServerStipend, summarizeOutsiderDiplomacy } = await import("../src/ui/windows/sect/sect_contracts.js");
const { SectDiplomacyTab } = await import("../src/ui/windows/sect/SectActionDialogs.js");
const { SectHeroBanner } = await import("../src/ui/windows/sect/SectHeroBanner.js");
const { SectSeatJoinCard } = await import("../src/ui/windows/sect/SectJoinPanel.js");
const { SectRogueView } = await import("../src/ui/windows/sect/SectRogueView.js");
const { SectWorksSection } = await import("../src/ui/windows/sect/SectWorksSection.js");
const { SectYourPlaceSection } = await import("../src/ui/windows/sect/SectYourPlaceSection.js");

const LANGS = ["en", "vi", "zh_CN"] as const;
const noop = (): void => undefined;
const noopAsync = async (): Promise<void> => undefined;

function outcome(over: Partial<CraftOutcomeDto> = {}): CraftOutcomeDto {
  return {
    outcome: "success", succeeded: true, crit: false, safe_fail: false, op: "custom_forge", item_id: "i9", item_name: "Phi Kiếm",
    tier: 1, grade: 2, qty: 1, odds_pct: 71.5, fuel_lt: 96, fee_lt: 0, refund_lt: 0, xp_gained: 40,
    old_skill_level: 3, new_skill_level: 3, leveled_up: false, rolled_stats: [], exhaustion_seasons: 0, ...over,
  };
}
const ack = (message: string, craft: CraftOutcomeDto | null): WireReply =>
  ({ kind: "action_ack", action: "refining_op", message, state_hash: "1", audio_cues: [], craft_outcome: craft });
const refusal = (message: string): WireReply =>
  ({ kind: "error", error: { code: "invalid_input", message } }) as WireReply;

function material(id: string, over: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id, name: id, kind: "material", template_id: id, element: null, grade: 0, rarity: 1, qty: 1, value_lt: 10, equipped: false,
    equipped_slot: null, bound: false, controlled: false, overflow: false, set_id: null, stat_labels: [], reserved: false,
    consigned: false, is_natal: false, is_phu_bao: false, is_non_fungible: false, fence_eligible: false, consign_eligible: false,
    lost: false, planted: false, is_bt: false, is_combat_pill: false, ...over,
  };
}

const RECIPE = { recipe_id: "phi_kiem", name: "Phi Kiếm", category: "forge", tier: 1, kiln_fee_lt: 17, success_rate: 0.8, known: true };
const TIER_QUOTES: readonly RefiningTierQuoteDto[] = [0, 1].map((tier) => ({
  tier, v_mat_req: [20, 110][tier]!, min_rarity: tier + 1, min_skill_level: tier, unbound_fuel_lt: [17, 96][tier]!,
  personal_fuel_lt: [11, 62][tier]!, personal_savings_lt: [6, 34][tier]!, base_odds_pct: [80, 71.5][tier]!,
  grade_cap: tier + 1, grade_probs: [0.6, 0.4], xp_success: 40, xp_fail: 20, realm_ok: true, skill_ok: true,
}));

const SEAL_QUOTE: PhuBaoTierQuoteDto = {
  tier: 2, seasons: 2, max_charges: 3, uses_per_fight: 1, v_mat_req: 1200, min_rarity: 3, appraised_value_lt: 6300, ink_escrow_lt: 528,
  ink_fail_refund_lt: 0, base_odds_pct: 61, base_m_pb: 45, sealed_l4_pts: 4, c_pb_min: 3, c_pb_max: 4.5, min_skill_level: 3,
  xp_success: 300, xp_fail: 150, exhaustion_success_seasons: 4, exhaustion_fail_seasons: 2, exhaustion_cult_penalty_pct: -30,
  realm_ok: true, pattern_known: true, skill_ok: true, stones_ok: true, can_seal: true,
};
const PATTERN: TalismanPatternDto = {
  pattern_id: "hoa_cau", name: "Hỏa Cầu Phù", element: "hoa", tier: 0, known: true, is_phu_bao: false, is_scaled: true, min_level: 1,
  max_tier: 4, is_combat_slottable: true, draw_odds_pct: 58.5, ink_cost_lt: 24, ink_fail_refund_lt: 12, v_mat_req: 55, min_rarity: 2,
  yield_base: 1, expected_yield: 1.2, xp_success: 80, xp_fail: 40,
};
const CRAFTER = { ...deriveTalismanCrafterStats(null), skillLevel: 5, stonesLt: 900 };

describe("T-048 structured craft outcomes", () => {
  it("reads craft_outcome from acks and season reports, and never from message text", () => {
    const dto = outcome();
    assert.equal(craftOutcomeFromReply(ack("ok", dto)), dto);
    assert.equal(craftOutcomeFromReply(ack("Forge failed! cracked billet", null)), null);
    const misleading = buildRefiningOutcomePayload({ outcome: dto, lang: "en", message: "failed cracked crit masterwork" });
    assert.equal(misleading.outcome, "success");
    for (const file of ["refining/route.tsx", "refining/craft_outcome.ts", "refining/use_craft_runner.ts", "refining/RefiningAlchemyTab.tsx", "talismans/route.tsx"]) {
      assert.doesNotMatch(readWin(...file.split("/")), /message[^\n]*\.(?:toLowerCase\(\)|includes\(|match\()/, `${file} must not parse message text`);
    }
  });

  it("treats a failed roll as an accepted command and a wire error as a refusal with no result card", async () => {
    const failed = outcome({ outcome: "cracked_billet", succeeded: false, qty: 0 });
    const cmd: Command = { kind: "craft_action", action: "alchemy", recipe_id: "x", qty: 1, target_item_id: null };
    const rolled = await runCraftCommands(async () => ack("done", failed), [cmd]);
    assert.equal(rolled.status.ok, true);
    assert.equal(rolled.outcomes[0]?.outcome.succeeded, false);

    const posted: Command[] = [];
    const refused = await runCraftCommands(async (c) => {
      posted.push(c);
      return posted.length === 1 ? ack("done", outcome()) : refusal("no focus");
    }, [cmd, cmd, cmd]);
    assert.equal(refused.status.ok, false);
    assert.equal(posted.length, 2, "stops at the first refusal");
    assert.equal(refused.outcomes.length, 1, "keeps what already happened");
  });

  it("shows the recipe name for an unnamed forge, and keeps a name the player chose", () => {
    const named = (item_name: string): string => buildRefiningOutcomePayload({ outcome: outcome({ item_name }), lang: "en", targetName: "Phi Kiếm" }).itemName;
    assert.equal(named("Forged phi_kiem T3"), "Phi Kiếm");
    assert.equal(named("Bạch Vân Kiếm"), "Bạch Vân Kiếm");
  });

  it("warns about a missing base-element catalyst and stays silent when it cannot know", () => {
    assert.match(catalystWarning("hoa", [material("a", { element: "kim" })], "en") ?? "", /Fire/);
    assert.equal(catalystWarning("hoa", [material("a", { element: "hoa" })], "en"), null);
    assert.match(catalystWarning("hoa", [material("a", { kind: "herb", element: "hoa", planted: true })], "vi") ?? "", /làm dẫn/);
    assert.equal(catalystWarning("hoa", [material("a")], "en"), null, "unknown element");
    assert.equal(catalystWarning("loi", [], "en"), null, "variant element");
    assert.equal(catalystWarning("", [], "en"), null, "neutral pattern");
  });

  it("calls the quoted fuel a minimum once better materials than required are slotted", () => {
    const quote = resolveForgeQuote({ recipe: RECIPE, selectedTier: 2, tierQuotes: TIER_QUOTES });
    assert.equal(quote.vMatReq, 110);
    assert.equal(forgeCostIsMinimum(quote, [material("a", { value_lt: 110, rarity: 2 })]), false);
    assert.equal(forgeCostIsMinimum(quote, [material("a", { value_lt: 160, rarity: 2 })]), true, "more value");
    assert.equal(forgeCostIsMinimum(quote, [material("a", { value_lt: 110, rarity: 3 })]), true, "higher rarity");
    assert.equal(forgeCostIsMinimum({ ...quote, isNamed: true }, [material("a", { value_lt: 900 })]), false, "named forge");
  });

  it("maps every DTO field onto the result card", () => {
    const p = buildRefiningOutcomePayload({ outcome: outcome({ outcome: "crit", crit: true, leveled_up: true, new_skill_level: 4, fee_lt: 7, refund_lt: 3 }), lang: "en" });
    assert.deepEqual(
      [p.outcome, p.itemName, p.tierLabel, p.oddsPct, p.fuelBurnedLt, p.commissionFeeLt, p.refundLt, p.xpGained, p.leveledUp, p.oldLevel, p.newLevel],
      ["crit", "Phi Kiếm", "T1", 71.5, 96, 7, 3, 40, true, 3, 4],
    );
    assert.equal(buildRefiningOutcomePayload({ outcome: outcome({ op: "seal_phu_bao", tier: 2, exhaustion_seasons: 4 }), lang: "en" }).tierLabel, "T3");
    assert.equal(buildRefiningOutcomePayload({ outcome: outcome({ op: "alchemy_craft" }), lang: "en" }).discipline, "alchemy");
    assert.equal(buildRefiningOutcomePayload({ outcome: outcome({ op: "draw_talisman" }), lang: "en" }).discipline, "talisman");
  });

  it("keeps Forge Again apart from Close, and names why it is blocked", () => {
    const payload = buildRefiningOutcomePayload({ outcome: outcome(), lang: "en" });
    const render = (over: object): string => renderToStaticMarkup(createElement(RefiningOutcomeModal, { payload, lang: "en", onClose: noop, ...over }));
    assert.doesNotMatch(render({}), /btn-refining-r6-again/);
    const ready = render({ onForgeAgain: noop });
    assert.match(ready, /btn-refining-r6-again/);
    assert.doesNotMatch(ready, /disabled=""[^>]*btn-refining-r6-again/);
    const blocked = render({ onForgeAgain: noop, forgeAgainBlockReason: "Those materials are used up." });
    assert.match(blocked, /disabled=""[^>]*btn-refining-r6-again/);
    assert.match(blocked, /Those materials are used up\./);
    assert.doesNotMatch(ready, /refining-r6-refusal/);
    assert.match(render({ onForgeAgain: noop, refusalMessage: "Your cargo capacity is full." }), /role="alert"[^>]*refining-r6-refusal[^>]*>Your cargo capacity is full\./);
    for (const route of ["refining", "talismans"]) assert.match(readWin(route, "route.tsx"), /refusalMessage=\{cmdStatus/, `${route} shows a refused repeat on the card`);
    assert.match(readWin("refining", "RefiningOutcomeModal.tsx"), /data-testid="btn-refining-r6-again"\s*onClick=\{onForgeAgain\}/);

    const again = (qty: number, balanceLt: number, focus: number): string | null => craftAgainBlockReason({
      commands: [{ kind: "refining_op", op: "custom_forge", item_id: null, recipe_id: "phi_kiem", material_ids: ["m1", "m1"], extra_key: null, flag: false, tier: 1 } as Command],
      ownedQty: () => qty, balanceLt, lastCostLt: 17, focusRemainingPct: focus, focusNeededPct: 100, lang: "en",
    });
    assert.equal(again(2, 17, 100), null);
    assert.equal(again(1, 17, 100), "Those materials are used up.");
    assert.equal(again(2, 17, 40), "No season time left.");
    assert.equal(again(2, 16, 100), "Not enough Spirit Stones.");
  });
});

describe("T-048 refining quotes", () => {
  const quote = resolveForgeQuote({ recipe: RECIPE, selectedTier: 2, tierQuotes: TIER_QUOTES });

  it("shows the server's odds, fuel, savings, requirement and grade cap without recomputing them", () => {
    assert.deepEqual([quote.oddsPct, quote.unboundLt, quote.personalLt, quote.savingsLt, quote.vMatReq, quote.minRarity, quote.gradeCap], [71.5, 96, 62, 34, 110, 2, 2]);
    assert.equal(forgeCostLt(quote, true), 62);
    assert.equal(forgeCostLt(quote, false), 96);
    const missing = resolveForgeQuote({ recipe: RECIPE, selectedTier: 4, tierQuotes: TIER_QUOTES });
    assert.deepEqual([missing.oddsPct, missing.unboundLt], [null, null], "an unquoted tier stays unknown");
  });

  it("enables the commit button for valid materials and gives one reason otherwise", () => {
    const gate = (units: readonly ItemCardDto[], over: Partial<Parameters<typeof forgeBlockReason>[0]> = {}): string | null => forgeBlockReason({
      recipe: RECIPE, quote, slotted: summarizeSlottedMaterials(units, 2), slottedCount: units.length, costLt: 96, balanceLt: 96, canAutoFill: true, lang: "en", ...over,
    });
    const good = [material("a", { rarity: 2, value_lt: 60 }), material("b", { rarity: 3, value_lt: 50 })];
    assert.equal(gate(good), null);
    assert.match(gate([]) ?? "", /Auto-Fill/);
    assert.match(gate([], { canAutoFill: false }) ?? "", /Acquire structural materials/);
    assert.match(gate([...good, material("c", { rarity: 1 })]) ?? "", /below rarity 2/);
    assert.match(gate(good.slice(0, 1)) ?? "", /60 of the 110 LT/);
    assert.match(gate(good, { balanceLt: 95 }) ?? "", /need 96 LT, have 95 LT/);
    assert.match(gate(good, { quote: { ...quote, realmOk: false } }) ?? "", /realm is too low/);
    assert.match(gate(good, { quote: { ...quote, skillOk: false } }) ?? "", /Khí Đạo/);
    assert.match(gate(good, { recipe: { ...RECIPE, known: false } }) ?? "", /Blueprint locked/);
  });

  it("auto-fills the cheapest materials that satisfy the quote", () => {
    const plan = planAutoFillMaterials({
      invItems: [material("low", { rarity: 1, value_lt: 500 }), material("cheap", { rarity: 2, value_lt: 40, qty: 5 }), material("bound", { rarity: 2, value_lt: 900, bound: true })],
      minRarity: 2, vMatReq: 110,
    });
    assert.deepEqual([plan.meetsRequirement, plan.counts], [true, { cheap: 3 }]);
  });

  it("asks for confirmation on low quoted odds only", () => {
    const check = (successRate: number): boolean => evaluateForgeConfirmReasons({
      selectedMaterials: [material("a", { rarity: 2, value_lt: 110 })], minRarity: 2, successRate, rho: 1, isBoundMode: false, isNamedBlueprint: false, totalCostLt: 17, lang: "en",
    }).required;
    assert.equal(check(0.3), true);
    assert.equal(check(0.9), false);
  });
});

describe("T-048 talisman draw and Phù Bảo seal quotes", () => {
  it("uses the server draw quote at its tier and marks lower tiers as inexact", () => {
    const at = (tier: number) => resolveTalismanDrawQuote({ pattern: PATTERN, tier, realmIndex: 1, config: DEFAULT_TALISMAN_CONFIG });
    const exact = at(1);
    assert.deepEqual([exact.exact, exact.oddsPct, exact.inkLt, exact.inkFailRefundLt, exact.vMatReq, exact.xpSuccess, exact.xpFail], [true, 58.5, 24, 12, 55, 80, 40]);
    assert.equal(at(0).exact, false);
    assert.equal(at(2).tierOk, false);
    const block = (materialValueLt: number, tooCommon = 0): string | null => drawBlockReason({ pattern: PATTERN, quote: exact, crafter: CRAFTER, materialValueLt, tooCommon, lang: "en" });
    assert.equal(block(55), null, "valid ink and materials never block the button");
    assert.match(block(54) ?? "", /Requires 55 LT in rarity >= 2/);
    assert.match(block(55, 1) ?? "", /rarity 2 or higher/);
    assert.match(drawBlockReason({ pattern: PATTERN, quote: exact, crafter: { ...CRAFTER, stonesLt: 23 }, materialValueLt: 55, lang: "en" }) ?? "", /need 24 LT/);
  });

  it("does not block sealing on optional slots, and explains real blocks", () => {
    const block = (over: Partial<Parameters<typeof sealBlockReason>[0]> = {}): string | null => sealBlockReason({
      quote: SEAL_QUOTE, exhaustionSeasons: 0, sealableArtCount: 1, slotted: { totalValueLt: 0, tooCommon: 0 }, slottedCount: 0, ownedMaterialValueLt: 1200, lang: "en", ...over,
    });
    assert.equal(block(), null, "nothing hand-picked is fine: the server picks");
    assert.equal(block({ slottedCount: 4, slotted: { totalValueLt: 1200, tooCommon: 1 } }), null, "one catalyst is allowed");
    for (const over of [
      { exhaustionSeasons: 2 }, { quote: null }, { sealableArtCount: 0 }, { ownedMaterialValueLt: 1199 },
      { slottedCount: 3, slotted: { totalValueLt: 1199, tooCommon: 0 } }, { slottedCount: 5, slotted: { totalValueLt: 1200, tooCommon: 2 } },
      { quote: { ...SEAL_QUOTE, realm_ok: false } }, { quote: { ...SEAL_QUOTE, pattern_known: false } },
      { quote: { ...SEAL_QUOTE, skill_ok: false } }, { quote: { ...SEAL_QUOTE, stones_ok: false } },
    ]) assert.notEqual(block(over), null, JSON.stringify(over));
    assert.equal(findPhuBaoQuote([SEAL_QUOTE], 3), SEAL_QUOTE);
    assert.equal(findPhuBaoQuote([SEAL_QUOTE], 2), null);
  });

  it("labels C_pb as the art factor and charges as charges", () => {
    const preview = buildSealConfirmPreview({ quote: SEAL_QUOTE, artName: "Hỏa Cầu", elementName: "Fire", slotted: { totalValueLt: 0, tooCommon: 0 }, slottedStacks: 0, crafter: CRAFTER, lang: "en" });
    assert.deepEqual([preview.cPb, preview.cPbMax, preview.maxCharges, preview.inkLt, preview.successPct, preview.stonesAfter], [3, 4.5, 3, 528, 61, 372]);
    const cell = (html: string, id: string): string => new RegExp(`data-testid="${id}".*?</div>`, "s").exec(html)?.[0].replace(/<[^>]+>/g, " ") ?? "";
    for (const lang of LANGS) {
      const html = renderToStaticMarkup(createElement(TalismanConfirmSealModal, { preview, busy: false, lang, onCancel: noop, onConfirm: noop }));
      assert.match(cell(html, "talisman-seal-outcome-cpb"), /3.*4\.5/s);
      assert.doesNotMatch(cell(html, "talisman-seal-outcome-cpb"), /charge|lần dùng|次数/i);
      assert.doesNotMatch(cell(html, "talisman-seal-outcome-charges"), /4\.5/);
    }
  });

  it("enables the seal button from the live quote with nothing hand-picked", () => {
    const data: TalismanDetailView = {
      player_id: "p1", sealing_exhaustion_seasons: 0, active_sealing_job: null, phu_bao_blind_auto_arm: false, phu_bao_safety_latch: false,
      patterns: [], talismans: [], active_sealing_job_paused: false, sealable_arts: [{ id: "a1", name: "Hỏa Cầu" }] as TalismanDetailView["sealable_arts"],
      player_realm_index: 2, phu_bao_quotes: [SEAL_QUOTE],
    };
    const render = (over: Partial<TalismanDetailView>, owned = 5000): string => renderToStaticMarkup(createElement(TalismanSealControlBar, {
      data: { ...data, ...over }, lang: "en", busyOrLocked: false, isSealingPaused: false, sealableTalismans: [], activeSealTalismanId: "", onSelectSealTalisman: noop,
      selectedSealTier: 3, onSelectSealTier: noop, sealableArts: [{ id: "a1", name: "Hỏa Cầu" }], activeSealArtId: "a1", onSelectSealArt: noop, selectedSealMaterials: [],
      crafter: CRAFTER, onPickSealMaterial: noop, ownedSealMaterialLt: () => owned, onRunAction: noopAsync,
    }));
    const open = render({});
    assert.doesNotMatch(open, /disabled=""[^>]*btn-talisman-seal-phu-bao/);
    assert.doesNotMatch(open, /talisman-seal-block-reason/);
    assert.match(open, /talisman-seal-quote-cpb/);
    const poor = render({}, 10);
    assert.match(poor, /disabled=""[^>]*btn-talisman-seal-phu-bao/);
    assert.match(poor, /Needs 1,200 LT of rarity 3\+/);
  });
});

const REASON_CODES = ["invalid_member", "sect_inactive", "already_in_sect", "realm", "expelled", "hostile", "standing", "wrong_location", "admission_root"] as const;

function eligibility(over: Partial<SectJoinEligibilityDto> = {}): SectJoinEligibilityDto {
  return { can_join: true, at_seat_or_hall: true, sect_active: true, realm_ok: true, standing_ok: true, root_ok: true, recruit_line: -10, reasons: [], ...over };
}
const relation = (n: number, over: Partial<SectWarDto> = {}): SectWarDto =>
  ({ sect_id: `s${n}`, sect_name: `Sect ${n}`, status: "neutral", relation_score: 0, is_vassal: false, sect_key: `k${n}`, sect_kind: "minor", ...over });

function sect(over: Partial<SectView> = {}): SectView {
  return {
    sect_id: "s1", key: "thien_xu", name: "Thiên Xu Tông", sect_kind: "great", status: "active", alignment: "chinh_dao", leader_id: "p10",
    leader_name: "Chân Quân", hq_place_id: "l12", treasury_lt: 85_000, gross_income_lt: 4200, member_count: 640, capacity: 1000, hegemony_rank: 2,
    diplomacy: [], members: [], works: [{ id: "w1", label: "Great Forge", saved_lt: 400, due_lt: 1000 }, { id: "w2", label: "Hall", saved_lt: 50, due_lt: 50 }],
    levers: [{ id: "tax", label: "Tax", value: 1, min: 0, max: 4 }], player_is_member: false, treasury_shop: [], player_expelled: false,
    player_standing: 12, pinnable_wonders: [], join_eligibility: eligibility(), access_status: "open", openness_dial: 3,
    leader_raw_elo: 2411.6, leader_rating: 102_300, leader_realm_index: 3, ...over,
  };
}

describe("T-066 sect join", () => {
  it("localizes every server reason code in EN, VI and ZH", () => {
    for (const lang of LANGS) {
      const { reasons, canJoin } = resolveJoinGate(sect({ join_eligibility: eligibility({ can_join: false, reasons: [...REASON_CODES], recruit_line: 20 }) }), "Huyết Sát Môn", lang);
      assert.equal(canJoin, false);
      assert.equal(new Set(reasons.map((r) => r.text)).size, REASON_CODES.length, `distinct text per code in ${lang}`);
      for (const r of reasons) assert.doesNotMatch(r.text, /_/, "no raw code reaches the player");
      const text = (code: string): string => reasons.find((r) => r.code === code)?.text ?? "";
      assert.match(text("standing"), /12.*20/);
      assert.match(text("already_in_sect"), /Huyết Sát Môn/);
    }
    const [en, vi, zh] = LANGS.map((lang) => resolveJoinGate(sect({ join_eligibility: eligibility({ can_join: false, reasons: ["realm"] }) }), null, lang).reasons[0]?.text);
    assert.equal(new Set([en, vi, zh]).size, 3);
  });

  it("never enables joining without a server verdict, and survives unknown codes", () => {
    assert.equal(resolveJoinGate(sect({ join_eligibility: null }), null, "en").canJoin, false);
    assert.match(resolveJoinGate(sect({ join_eligibility: eligibility({ can_join: false, reasons: ["new_code"] }) }), null, "en").reasons[0]?.text ?? "", /will not take you/);
    const route = readWin("sect", "route.tsx");
    assert.match(route, /resolveJoinGate\(data, playerSectName, lang\)/);
    assert.doesNotMatch(route, /place_detail|atBranchHall/, "the client no longer guesses the seat check");
  });

  it("offers a rogue one button at the seat, or the exact refusal", () => {
    const render = (seated: SectView | null): string => renderToStaticMarkup(createElement(SectRogueView, {
      activeSectId: "s1", activeMemberCount: 640, liveSects: {}, catalog: [], playerLocationId: "l12", localSectName: seated?.name ?? null, busy: false, lang: "en",
      onInspectSect: noop, onTravelToSeat: noop, seatedSect: seated, onJoinSeatedSect: noop,
    }));
    const open = render(sect());
    assert.match(open, /data-can-join="true"/);
    assert.match(open, /It would take you as an Outer Disciple\. Standing 12\./);
    assert.doesNotMatch(open, /disabled=""[^>]*btn-sect-seat-join/);
    const shut = render(sect({ join_eligibility: eligibility({ can_join: false, reasons: ["standing", "admission_root"], recruit_line: 20 }) }));
    assert.match(shut, /disabled=""[^>]*btn-sect-seat-join/);
    assert.match(shut, /data-reason="standing"/);
    assert.match(shut, /data-reason="admission_root"/);
    assert.doesNotMatch(render(null), /sect-seat-join-card/);
  });
});

describe("T-066 authoritative sect fields", () => {
  it("shows the server stipend, including zero, and never a client estimate", () => {
    assert.equal(resolveServerStipend({ yearly_stipend_lt: 108, yearly_stipend_cp: 22 }), null);
    const render = (stipend: { yearlyLt: number; yearlyCp: number; rankMult: number } | null): string => renderToStaticMarkup(createElement(SectYourPlaceSection, {
      isMember: true, playerRank: null, playerRankId: "ngoai_mon", playerRealmIndex: 2, playerContribution: 0, playerStanding: 0, playerExpelled: false, atSectSeat: true,
      stipend, disabledAll: false, lang: "en", onPromoteSelf: noop, onAtoneExpulsion: noop,
    }));
    assert.match(render({ yearlyLt: 137, yearlyCp: 19, rankMult: 1.35 }), /137.*\+19.*×1\.35/s);
    assert.match(render({ yearlyLt: 0, yearlyCp: 0, rankMult: 0 }), /\+0 .*×0\.00/s);
    assert.doesNotMatch(render(null), /sect-yearly-stipend-row/);
    assert.doesNotMatch(readWin("sect", "SectYourPlaceSection.tsx"), /STIPEND_|computeYearlyStipend/);
  });

  it("builds W4 pills from live fields and drops pills the server gave no data for", () => {
    const member = sect({ player_is_member: true, yearly_stipend_lt: 108, yearly_stipend_cp: 22, stipend_rank_mult: 1.5, war_weariness: 40, diplomacy: [relation(2, { status: "war" })] });
    const byId = new Map(buildSectBannerPills(member, "en").map((p) => [p.id, p]));
    assert.deepEqual([...byId.keys()], ["hegemony", "access", "leader", "works", "stipend", "wars"]);
    assert.equal(byId.get("hegemony")?.label, "Hegemony #2");
    assert.equal(byId.get("leader")?.label, "Head Elo 2,412");
    assert.match(byId.get("leader")?.body ?? "", /102,300/);
    assert.equal(byId.get("works")?.label, "Works 1/2 funded");
    const built = buildSectBannerPills(sect({ works: [{ id: "b", label: "Finished hall", saved_lt: 0, due_lt: 0 }] }), "en");
    assert.equal(built.some((p) => p.id === "works"), false, "finished buildings owe nothing");
    assert.match(byId.get("wars")?.body ?? "", /Sect 2\. War weariness 40%/);
    const bare = buildSectBannerPills(sect({ hegemony_rank: 0, works: [], leader_raw_elo: null, access_status: null }), "en");
    assert.deepEqual(bare.map((p) => p.label), ["Unranked"]);

    const tones = (["open", "closed", "hostile", "expelled", "fallen"] as const).map((s) => buildSectBannerPills(sect({ access_status: s }), "en").find((p) => p.id === "access")?.tone);
    assert.deepEqual(tones, ["good", "warn", "bad", "bad", "bad"]);
    const [en, vi, zh] = LANGS.map((lang) => buildSectBannerPills(member, lang).map((p) => p.label));
    for (let i = 0; i < en!.length; i += 1) assert.equal(new Set([en![i], vi![i], zh![i]]).size, 3, `pill ${i} is translated`);
  });

  it("renders the pills and the server's leader realm on the hero banner", () => {
    const html = renderToStaticMarkup(createElement(SectHeroBanner, {
      data: sect(), visualMeta: { hanzi: "", sealGlyph: "枢", accentVar: "--ttd-ink-gilt", bannerUrl: "/b.png", alignmentLabel: "Orthodox", specialtyEn: "Sword", specialtyVi: "Kiếm" },
      heroArtUrl: "/a.webp", isRoguePlayer: true, playerSectId: null, playerSectName: null, playerRank: null, playerRankId: null, lang: "en", onBackToRogue: noop, onOpenWorksTab: noop,
    }));
    assert.match(html, /sect-w4-pill-hegemony/);
    assert.match(html, /sect-w4-pill-access"[^>]*data-tone="good"/);
    assert.match(html, /frame_portrait_realm_3\.png/);
  });

  it("offers and sends treasury co-pay only when the server says it is eligible", () => {
    assert.equal(isCopayActive(true, { treasury_copay_eligible: true }), true);
    assert.equal(isCopayActive(true, { treasury_copay_eligible: false }), false);
    assert.equal(isCopayActive(true, {}), false);
    const render = (eligible: boolean): string => renderToStaticMarkup(createElement(SectWorksSection, {
      works: [], levers: sect().levers, canLeadSect: true, isSectHead: true, treasuryLt: 85_000, treasuryCoPay: true, treasuryCopayEligible: eligible, treasuryCopayFloorLt: 21_250,
      treasuryCopayShare: 0.5, treasuryCopayMaxLt: 63_750, leverStoneCost: 188, leverContribCost: 75, disabledAll: false, lang: "en", onRunAction: noopAsync,
    }));
    assert.match(render(true), /21\.3K LT.*63\.8K LT/s);
    assert.match(render(true), /pay 50% of your next/);
    assert.match(render(false), /disabled=""[^>]*sect-treasury-copay-toggle|sect-treasury-copay-toggle[^>]*disabled=""/);
    assert.match(render(false), /Needs Elder rank/);
  });
});

describe("T-066 outsider diplomacy", () => {
  const many = [relation(2, { status: "war", relation_score: -80 }), relation(3, { status: "ally", relation_score: 70 }), relation(4, { is_vassal: true, relation_score: 30 }), ...Array.from({ length: 50 }, (_, i) => relation(i + 5))];
  const render = (over: Partial<SectView>, elder = false): string => renderToStaticMarkup(createElement(SectDiplomacyTab, {
    data: sect({ diplomacy: many, ...over }), playerRankId: elder ? "truong_lao" : null, playerRealmIndex: 3, playerCombatRating: 51_150,
    canDiplomacy: elder, canRallyBanner: elder, canLeadSect: elder, busy: false, locked: false, lang: "en", onRunAction: noopAsync,
  }));
  const buttons = (html: string): number => html.match(/<button/g)?.length ?? 0;

  it("replaces the wall of disabled buttons with counts and the relations that matter", () => {
    const { counts, notable } = summarizeOutsiderDiplomacy(many);
    assert.deepEqual([counts.war, counts.ally, counts.vassal, counts.neutral], [1, 1, 1, 50]);
    assert.deepEqual(notable.map((r) => r.sect_id), ["s2", "s3", "s4"]);
    const html = render({});
    assert.match(html, /Only members of Thiên Xu Tông can act on its diplomacy\./);
    assert.doesNotMatch(html, /btn-sect-dip-|sect-authority-actions/);
    assert.doesNotMatch(html, /disabled=""/);
    assert.match(html, /Show 50 neutral sects/);
    assert.ok(buttons(html) <= 12, `expected a crisp summary, got ${buttons(html)} buttons`);
  });

  it("keeps atonement for the expelled and full controls for an Elder", () => {
    assert.match(render({ player_expelled: true }), /btn-sect-atone-expulsion/);
    assert.doesNotMatch(render({ player_expelled: true }), /btn-sect-challenge-head/);
    const elder = render({ player_is_member: true }, true);
    assert.equal(elder.match(/btn-sect-dip-ally-/g)?.length, many.length);
    assert.match(elder, /102,300/);
    assert.match(elder, /0\.50×/);
    assert.match(render({ player_is_member: true, leader_rating: null }, true), /unrated/);
    assert.match(render({ player_is_member: true }), /Inner Disciples may rally/);
  });
});

/** One test per `RC-W4BCL03` contract that needs no mounted screen; the rest are in the two `*_regressions` suites. */
describe("RC-W4BCL03 fix contracts", () => {
  it("02: keeps the seat join button at its content width inside a parchment window", () => {
    for (const can_join of [true, false]) {
      const html = renderToStaticMarkup(createElement(SectSeatJoinCard, {
        sect: sect({ join_eligibility: eligibility({ can_join, reasons: can_join ? [] : ["standing"] }) }), disabled: false, lang: "en", onJoin: noop,
      }));
      const button = /<button[^>]*btn-sect-seat-join[^>]*>/.exec(html)?.[0] ?? "";
      assert.match(button, /class="[^"]*\bttd-btn-compact\b/);
      assert.match(button, /style="[^"]*flex:\s*none/, "the class alone loses to `.ttd-parchment-window .ttd-btn`");
      assert.match(button, /white-space:\s*nowrap/);
    }
  });

  it("03: neither craft route hands the raw wire message to the result card", () => {
    for (const route of ["refining", "talismans"]) {
      const prop = /refusalMessage=\{[^}]*\}/.exec(readWin(route, "route.tsx"))?.[0] ?? "";
      assert.match(prop, /formatUserCommandError\(cmdStatus, lang\)/, route);
      assert.doesNotMatch(prop, /cmdStatus\.message/, route);
    }
  });

  it("04: scales fuel by the base's value but never the flat Great Kiln fee", () => {
    const [t0, t1] = TIER_QUOTES;
    const at = (over: Partial<Parameters<typeof resolveForgeQuote>[0]>): (number | null)[] => {
      const q = resolveForgeQuote({
        recipe: { ...RECIPE, recipe_id: "an" }, selectedTier: 2, tierQuotes: [{ ...t1!, unbound_fuel_lt: 120, personal_fuel_lt: 80 }],
        baseValueRatio: 1.25, kilnFeeLt: 20, balanceLt: 500, ...over,
      });
      return [q.unboundLt, q.personalLt, q.savingsLt];
    };
    assert.deepEqual(at({}), [145, 95, 50]);
    assert.deepEqual(at({ baseValueRatio: 1 }), [120, 80, 40], "the reference base is quoted exactly");
    assert.deepEqual(at({ kilnFeeLt: 0 }), [150, 100, 50], "no kiln, no fee");
    assert.deepEqual(at({ balanceLt: 50 }), [150, 100, 50], "a purse the kiln refuses was quoted without its fee");
    assert.deepEqual(at({ kilnFeeLt: 130 }), [150, 100, 50], "a fee above the total cannot be inside it");
    const own = { recipe: { ...RECIPE, recipe_id: "an", kiln_fee_lt: 40 }, selectedTier: 1, tierQuotes: [{ ...t0!, personal_fuel_lt: 30 }] };
    assert.deepEqual(at(own), [40, 33, 7], "the recipe row's own T0 fee stays untouched");
  });

  it("05: neutral beast and special materials do not silence the missing-catalyst warning", () => {
    const raw = JSON.parse(fs.readFileSync(path.resolve(HERE, "../../../../assets/data/items_materials.json"), "utf8")) as { materials: { id: string; element?: string }[] };
    const neutral = raw.materials.filter((m) => (m.element ?? "") === "").map((m) => m.id);
    assert.equal(neutral.length, 9);
    const elements = talismanHelpers.parseMaterialElementMap?.(raw);
    for (const id of neutral) {
      const bag = [material("i1", { template_id: id, element: null })];
      assert.match(catalystWarning("hoa", bag, "en") ?? "", /Fire/, `${id} before the table loads`);
      assert.match(catalystWarning("hoa", bag, "en", elements) ?? "", /Fire/, `${id} with the table`);
    }
    assert.deepEqual([...talismanHelpers.NEUTRAL_MATERIAL_TEMPLATES].sort(), [...neutral].sort(), "the fallback list matches the shipped data");
    const oldSaveOre = [material("i2", { template_id: "xich_dong", element: null })];
    assert.equal(catalystWarning("hoa", oldSaveOre, "en", elements), null, "an old save's Fire ore takes its template's element");
    assert.match(catalystWarning("thuy", oldSaveOre, "en", elements) ?? "", /Water/);
    assert.equal(catalystWarning("hoa", [material("a")], "en", elements), null, "an unknown template stays silent");
  });

  it("07: judges better materials by template rarity when the item carries none", () => {
    const quote = resolveForgeQuote({ recipe: RECIPE, selectedTier: 2, tierQuotes: TIER_QUOTES });
    const unit = material("a", { value_lt: 110, rarity: 0, template_id: "rare" });
    assert.equal(forgeCostIsMinimum(quote, [unit], new Map([["rare", 3]])), true);
    assert.equal(forgeCostIsMinimum(quote, [unit], new Map([["rare", 2]])), false);
  });

  it("08: Draw Again counts the hand-picked catalyst together with the materials", () => {
    const again = (owned: number, manual: readonly string[]): string | null => craftAgainBlockReason({
      commands: [{ kind: "run_turn_verb", verb: { kind: "draw_talisman" }, count: 1, target_id: "hoa_cau", manual_material_ids: [...manual], catalyst_id: "cat" }],
      ownedQty: (id) => (id === "cat" ? owned : 9), balanceLt: 100, lastCostLt: 1, focusRemainingPct: null, focusNeededPct: 100, lang: "en",
    });
    assert.equal(again(0, ["m1"]), "Those materials are used up.");
    assert.equal(again(1, ["m1"]), null);
    assert.equal(again(1, ["cat"]), "Those materials are used up.", "one unit cannot be both");
  });

  it("11: the seal stop list names no internal layout zone", () => {
    for (const lang of LANGS) {
      const preview = buildSealConfirmPreview({ quote: SEAL_QUOTE, artName: "A", elementName: "Fire", slotted: { totalValueLt: 0, tooCommon: 0 }, slottedStacks: 0, crafter: CRAFTER, lang });
      assert.equal(preview.stopTriggers.length, 7);
      for (const line of preview.stopTriggers) assert.doesNotMatch(line, /\bZ\d\b/);
    }
  });

  it("12: an unknown treasury co-pay limit is a dash, not zero", () => {
    const render = (max: { treasuryCopayMaxLt?: number }): string => renderToStaticMarkup(createElement(SectWorksSection, {
      works: [], levers: sect().levers, canLeadSect: true, isSectHead: true, treasuryLt: 85_000, disabledAll: false, lang: "en", onRunAction: noopAsync, ...max,
    }));
    assert.match(render({}), /Can add up to —\./);
    assert.match(render({ treasuryCopayMaxLt: 0 }), /Can add up to 0 LT\./);
  });
});

describe("T-048 / T-066 file hygiene", () => {
  it("keeps the touched folders within size, LF and typing rules", () => {
    for (const [dir, cap] of [["refining", 550], ["talismans", 550], ["sect", 600]] as const) {
      for (const file of fs.readdirSync(path.join(WIN, dir)).filter((f) => /\.tsx?$/.test(f))) {
        const src = readWin(dir, file);
        assert.equal(src.includes("\r"), false, `${dir}/${file} has CR`);
        assert.ok(src.split("\n").length <= cap, `${dir}/${file} exceeds ${cap} lines`);
        assert.doesNotMatch(src, /\bas any\b|as unknown as|@ts-(?:ignore|expect-error)/, `${dir}/${file}`);
      }
    }
  });
});
