/**
 * Wave 25c — Parity verification suite for Cave Abode, Artifact Refining & Alchemy,
 * and Talisman Desk (Lane 4 items #6, #7, #22–#32, #35–#37).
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
import type { CraftOutcomeDto } from "@ttd/bridge-types";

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
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const filePath = fileURLToPath(url);
      const raw = fs
        .readFileSync(filePath, "utf8")
        .replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");

const {
  computeAffixBiasWeights,
  deriveCrafterSnapshot,
  evaluateForgeConfirmReasons,
  resolveForgeQuote,
} = await import("../src/ui/windows/refining/refining_preview_logic.js");
const { buildRefiningOutcomePayload } = await import("../src/ui/windows/refining/craft_outcome.js");
const { classifyAlchemyCategory } = await import("../src/ui/windows/refining/RefiningAlchemyTab.js");
const { RefiningOutcomeModal } = await import("../src/ui/windows/refining/RefiningOutcomeModal.js");
const { RefiningForgePreviewPane } = await import("../src/ui/windows/refining/RefiningForgePreviewPane.js");
const {
  buildDrawInkNotes,
  buildDrawOddsNotes,
  buildSealConfirmPreview,
  deriveTalismanCrafterStats,
  resolveTalismanDrawQuote,
} = await import("../src/ui/windows/talismans/talisman_preview_logic.js");
const { DEFAULT_TALISMAN_CONFIG } = await import("../src/ui/windows/talismans/talisman_helpers.js");
const { TalismanConfirmSealModal } = await import("../src/ui/windows/talismans/TalismanConfirmSealModal.js");
const { selectNearbyRuins } = await import("../src/ui/windows/abode/AbodeTinhTamAndRuins.js");
const { AbodeMonumentCard } = await import("../src/ui/windows/abode/AbodeMonumentCard.js");

const FORGE_RECIPE = { recipe_id: "phi_kiem", name: "Phi Kiếm", category: "forge", tier: 1, kiln_fee_lt: 14, success_rate: 0.8, known: true };
const FORGE_QUOTE = resolveForgeQuote({
  recipe: FORGE_RECIPE,
  selectedTier: 1,
  tierQuotes: [
    {
      tier: 0, v_mat_req: 20, min_rarity: 1, min_skill_level: 0, unbound_fuel_lt: 14, personal_fuel_lt: 9,
      personal_savings_lt: 5, base_odds_pct: 81.4, grade_cap: 2, grade_probs: [0.55, 0.3, 0.15],
      xp_success: 40, xp_fail: 20, realm_ok: true, skill_ok: true,
    },
  ],
});

function outcomeDto(overrides: Partial<CraftOutcomeDto>): CraftOutcomeDto {
  return {
    outcome: "success", succeeded: true, crit: false, safe_fail: false, op: "custom_forge", item_id: "i1", item_name: "Phi Kiếm",
    tier: 0, grade: 1, qty: 1, odds_pct: 72.5, fuel_lt: 40, fee_lt: 0, refund_lt: 0, xp_gained: 80,
    old_skill_level: 1, new_skill_level: 1, leveled_up: false, rolled_stats: [], exhaustion_seasons: 0,
    ...overrides,
  };
}

describe("Wave 25c Refining & Alchemy parity (#6, #26–#29, #37)", () => {
  it("keeps the server's grade odds, cap and fuel exactly as quoted", () => {
    assert.deepEqual(FORGE_QUOTE.gradeProbs, [0.55, 0.3, 0.15]);
    assert.equal(FORGE_QUOTE.gradeCap, 2);
    assert.equal(FORGE_QUOTE.oddsPct, 81.4);
    assert.deepEqual([FORGE_QUOTE.unboundLt, FORGE_QUOTE.personalLt, FORGE_QUOTE.savingsLt], [14, 9, 5]);
  });

  it("computes affix weight bias multipliers", () => {
    const biases = computeAffixBiasWeights({
      selectedMaterials: [
        {
          id: "m1",
          name: "Fire Core",
          kind: "beast_material",
          template_id: "fire_core",
          element: "hoa",
          grade: 1,
          rarity: 3,
          qty: 2,
          value_lt: 100,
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
          lost: false,
          planted: false,
          is_bt: false,
          is_combat_pill: false,
        },
      ],
      variantElem: "",
      lang: "en",
    });
    assert.ok(biases.length > 0);
    assert.ok(biases.every((b) => b.multiplier > 1.0));
  });

  it("renders R6 Outcome Modal (crit, safe_fail, cracked_billet, natal_attuned) and confirms forge risk", () => {
    const confirm = evaluateForgeConfirmReasons({
      selectedMaterials: [],
      minRarity: 2,
      successRate: 0.45,
      rho: 2.2,
      isBoundMode: true,
      isNamedBlueprint: false,
      totalCostLt: 80,
      lang: "en",
    });
    assert.equal(confirm.required, true);
    assert.equal(confirm.focusCancel, true);
    assert.ok(confirm.reasons.length >= 2);

    const critPayload = buildRefiningOutcomePayload({
      outcome: outcomeDto({ outcome: "crit", crit: true, new_skill_level: 2, leveled_up: true }),
      lang: "en",
    });
    const critHtml = renderToStaticMarkup(
      createElement(RefiningOutcomeModal, {
        payload: critPayload,
        lang: "en",
        onClose: () => undefined,
        onForgeAgain: () => undefined,
      }),
    );
    assert.match(critHtml, /refining-khi-van-crit-seal/);
    assert.match(critHtml, /refining-r6-level-up/);
    assert.match(critHtml, /btn-refining-r6-again/);

    const natalPayload = buildRefiningOutcomePayload({
      outcome: outcomeDto({ outcome: "natal_attuned", op: "attune_natal", odds_pct: 100, fuel_lt: 0, xp_gained: 0 }),
      lang: "en",
    });
    const natalHtml = renderToStaticMarkup(
      createElement(RefiningOutcomeModal, { payload: natalPayload, lang: "en", onClose: () => undefined }),
    );
    assert.doesNotMatch(natalHtml, /btn-refining-r6-again/);
  });

  it("renders Grade Odds Bar, GradeCapMarker, Affix Bias & Itemized Fuel in RefiningForgePreviewPane", () => {
    const html = renderToStaticMarkup(
      createElement(RefiningForgePreviewPane, {
        activeRecipe: FORGE_RECIPE,
        selectedBase: "phi_kiem",
        quote: FORGE_QUOTE,
        crafter: { ...deriveCrafterSnapshot(null), critPct: 4.5 },
        baseMeta: { id: "phi_kiem", roles: ["weapon"], attack: 30, defense: 0, baseValue: 20, weight: 25 },
        playerBalance: 100,
        selectedMaterialsCount: 1,
        variantControlSlot: null,
        onCustomNameCommit: () => undefined,
        matchingScroll: null,
        busyCmd: false,
        onLearnMatchingScroll: null,
        commitSlot: createElement("button", { type: "button" }, "Ignite"),
        lang: "en",
      }),
    );
    assert.match(html, /refining-grade-odds-bar/);
    assert.match(html, /refining-grade-cap-marker/);
    assert.match(html, /refining-khi-van-crit/);
    assert.match(html, /refining-affix-bias-section/);
    assert.match(html, /refining-itemized-fuel-section/);
    assert.match(html, /refining-post-balance/);
  });

  it("classifies alchemy categories and wires dual-furnace + batch stepper + upgrade diff", () => {
    assert.equal(classifyAlchemyCategory({ id: "a", name: "A", ingredients: [], yieldQty: 1, toxicity: 1, effectType: "breakthrough", effectValue: 10, minLevel: 1, desc: "" }), "breakthrough");
    assert.equal(classifyAlchemyCategory({ id: "b", name: "B", ingredients: [], yieldQty: 1, toxicity: 1, effectType: "heal_pct", effectValue: 25, minLevel: 1, desc: "" }), "recovery");
    assert.equal(classifyAlchemyCategory({ id: "c", name: "C", ingredients: [], yieldQty: 1, toxicity: 1, effectType: "tu_vi", effectValue: 50, minLevel: 1, desc: "" }), "cultivation");

    assert.match(readWin("refining", "RefiningAlchemyTab.tsx"), /alchemy-dual-furnace-select/);
    assert.match(readWin("refining", "RefiningAlchemyTab.tsx"), /alchemy-batch-stepper/);
    assert.match(readWin("refining", "RefiningItemsTab.tsx"), /refining-upgrade-diff-card/);
    assert.match(readWin("refining", "RefiningItemsTab.tsx"), /refining-masterwork-art-preview/);
    assert.match(readWin("refining", "RefiningHeaderBar.tsx"), /refining-facility-badge/);
    assert.match(readWin("refining", "RefiningHeaderBar.tsx"), /refining-skill-chip/);
    assert.match(readWin("refining", "RefiningHeaderBar.tsx"), /refining-roots-chip/);
    assert.match(readWin("refining", "RefiningHeaderBar.tsx"), /refining-focus-chip/);
  });
});

describe("Wave 25c Talisman Desk parity (#7, #30–#32, #36)", () => {
  it("computes detailed breakdown steps, fail refund, fail XP, expected yield, and ConfirmSealModal", () => {
    const crafter = { ...deriveTalismanCrafterStats(null), hasCalligrapher: true, skillLevel: 5 };
    const drawQuote = resolveTalismanDrawQuote({
      pattern: {
        pattern_id: "hoa_cau", name: "Hỏa Cầu Phù", element: "hoa", tier: 1, known: true, is_phu_bao: false, is_scaled: false,
        min_level: 2, max_tier: 1, is_combat_slottable: true, draw_odds_pct: 58, ink_cost_lt: 40, ink_fail_refund_lt: 20,
        v_mat_req: 55, min_rarity: 2, yield_base: 2, expected_yield: 2.2, xp_success: 100, xp_fail: 50,
      },
      tier: 1,
      realmIndex: 1,
      config: DEFAULT_TALISMAN_CONFIG,
    });
    assert.ok(buildDrawOddsNotes(drawQuote, crafter, "en").length >= 3);
    assert.ok(buildDrawInkNotes(drawQuote, crafter, "en").length >= 1);
    assert.deepEqual([drawQuote.inkFailRefundLt, drawQuote.xpFail, drawQuote.expectedYield], [20, 50, 2.2]);

    const preview = buildSealConfirmPreview({
      quote: {
        tier: 2, seasons: 2, max_charges: 3, uses_per_fight: 1, v_mat_req: 1200, min_rarity: 3, appraised_value_lt: 6300,
        ink_escrow_lt: 500, ink_fail_refund_lt: 250, base_odds_pct: 61, base_m_pb: 45, sealed_l4_pts: 4, c_pb_min: 3, c_pb_max: 4.5,
        min_skill_level: 3, xp_success: 300, xp_fail: 150, exhaustion_success_seasons: 4, exhaustion_fail_seasons: 2,
        exhaustion_cult_penalty_pct: -30, realm_ok: true, pattern_known: true, skill_ok: true, stones_ok: true, can_seal: true,
      },
      artName: "Hỏa Cầu Thuật",
      elementName: "Fire",
      slotted: { totalValueLt: 0, tooCommon: 0 },
      slottedStacks: 0,
      crafter,
      lang: "en",
    });
    assert.equal(preview.stopTriggers.length, 7);
    const modalHtml = renderToStaticMarkup(
      createElement(TalismanConfirmSealModal, {
        preview,
        busy: false,
        lang: "en",
        onCancel: () => undefined,
        onConfirm: () => undefined,
      }),
    );
    assert.match(modalHtml, /talisman-confirm-seal-modal/);
    assert.match(modalHtml, /talisman-seal-before-after/);
    assert.match(modalHtml, /talisman-seal-expected-outcome/);
    assert.match(modalHtml, /btn-talisman-confirm-seal-cancel/);
  });

  it("wires T0–T4 draw picker, Manual Material Picker, Pouch Snapshot, Sourcing Hints & card-level tooltips", () => {
    const sealBarSrc = readWin("talismans", "TalismanSealControlBar.tsx");
    assert.match(sealBarSrc, /setConfirmOpen\(true\)/);
    assert.match(sealBarSrc, /TalismanConfirmSealModal/);

    const drawSrc = readWin("talismans", "TalismanDrawCanvas.tsx");
    assert.match(drawSrc, /talisman-tier-pill-/);
    assert.match(drawSrc, /TalismanMaterialCards/);
    assert.match(drawSrc, /talisman-preview-ink-refund/);

    const matSrc = readWin("talismans", "TalismanMaterialCards.tsx");
    assert.match(matSrc, /btn-talisman-manual-picker-toggle/);
    assert.match(matSrc, /talisman-pouch-snapshot-card/);
    assert.match(matSrc, /talisman-sourcing-hints-card/);

    const arsenalSrc = readWin("talismans", "TalismanArsenalTab.tsx");
    assert.match(arsenalSrc, /ui:talisman:arsenal:card:/);
    assert.match(arsenalSrc, /ui:talisman:guards:card:/);
  });
});

describe("Wave 25c Cave Abode parity (#22–#25, #35)", () => {
  it("sorts nearby ancient ruins with Here first and renders AbodeMonumentCard active controls", () => {
    const ruins = selectNearbyRuins(
      [
        { id: 10, name: "Far Ruin", kind: "ruin", region_id: 1, province_id: 1, tile: [30, 30], owner_sect_id: null, is_seat: false, has_market: false, is_famous: true, has_teleport_array: false },
        { id: 5, name: "Local Ruin", kind: "ruin", region_id: 1, province_id: 1, tile: [10, 10], owner_sect_id: null, is_seat: false, has_market: false, is_famous: false, has_teleport_array: false },
      ],
      [10, 10],
      "l5",
    );
    assert.equal(ruins.length, 2);
    assert.equal(ruins[0]?.id, "l5");
    assert.equal(ruins[0]?.isHere, true);
    assert.equal(ruins[1]?.isHere, false);
    assert.ok((ruins[1]?.routeSeasons ?? 0) > 0);

    const monumentHtml = renderToStaticMarkup(
      createElement(AbodeMonumentCard, {
        placeId: "l1",
        arrayLevel: 2,
        playerBalance: 500,
        artUrl: "/assets/art/projects/tu_linh_dai_tran_s2.png",
        busyCmd: false,
        lang: "en",
        onRunAction: async () => undefined,
      }),
    );
    assert.match(monumentHtml, /abode-monument-stage-medallions/);
    assert.match(monumentHtml, /abode-monument-pool-bar/);
    assert.match(monumentHtml, /abode-monument-pledge-input/);
    assert.match(monumentHtml, /btn-abode-monument-pledge/);
    assert.match(monumentHtml, /btn-abode-monument-fund/);
  });

  it("embeds Alchemy Cauldron, Tĩnh Tâm card, Ruins list, and inline Work Build/Upgrade confirm", () => {
    const routeSrc = readWin("abode", "route.tsx");
    assert.match(routeSrc, /AbodeTinhTamAndRuins/);
    assert.match(routeSrc, /AbodeAlchemySection/);

    const worksSrc = readWin("abode", "AbodeWorksSection.tsx");
    assert.match(worksSrc, /abode-work-confirm-/);
    assert.match(worksSrc, /btn-abode-work-cancel-/);
    assert.match(worksSrc, /btn-abode-work-confirm-/);
    assert.match(worksSrc, /AbodeMonumentCard/);
  });
});

describe("Wave 25c hygiene checks across abode/, refining/, talismans/", () => {
  it("keeps every TS/TSX file <= 550 LOC, LF only, 0 as any, 0 raw #hex/rgb/hsl", () => {
    const colorLiteral = /(#[0-9a-fA-F]{3,8}\b|\brgba?\s*\(|\bhsla?\s*\()/;
    for (const folder of ["abode", "refining", "talismans"]) {
      const dir = path.join(WIN, folder);
      for (const file of fs.readdirSync(dir)) {
        if (!file.endsWith(".ts") && !file.endsWith(".tsx")) continue;
        const full = path.join(dir, file);
        const raw = fs.readFileSync(full, "utf8");
        const lines = raw.split("\n").length;
        assert.ok(lines <= 550, `${folder}/${file} exceeds 550 LOC: ${lines}`);
        assert.equal(raw.includes("\r"), false, `${folder}/${file} contains CR`);
        assert.equal(/\bas\s+any\b/.test(raw), false, `${folder}/${file} contains 'as any'`);
        assert.equal(colorLiteral.test(raw), false, `${folder}/${file} contains raw color literal`);
      }
    }
  });
});
