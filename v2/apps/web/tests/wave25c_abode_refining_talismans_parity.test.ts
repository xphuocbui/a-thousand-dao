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
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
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
  computeRefiningGradeOdds,
  computeAffixBiasWeights,
  computeItemizedFuelBreakdown,
  evaluateForgeConfirmReasons,
  buildRefiningOutcomePayload,
} = await import("../src/ui/windows/refining/refining_preview_logic.js");
const { classifyAlchemyCategory } = await import("../src/ui/windows/refining/RefiningAlchemyTab.js");
const { RefiningOutcomeModal } = await import("../src/ui/windows/refining/RefiningOutcomeModal.js");
const { RefiningForgePreviewPane } = await import("../src/ui/windows/refining/RefiningForgePreviewPane.js");
const {
  computeTalismanDetailedPreview,
  buildSealConfirmPreview,
  deriveTalismanCrafterStats,
} = await import("../src/ui/windows/talismans/talisman_preview_logic.js");
const { TalismanConfirmSealModal } = await import("../src/ui/windows/talismans/TalismanConfirmSealModal.js");
const { selectNearbyRuins } = await import("../src/ui/windows/abode/AbodeTinhTamAndRuins.js");
const { AbodeMonumentCard } = await import("../src/ui/windows/abode/AbodeMonumentCard.js");

describe("Wave 25c Refining & Alchemy parity (#6, #26–#29, #37)", () => {
  it("computes normalized 5-segment grade odds, cap marker, and Khí Vận crit", () => {
    const odds = computeRefiningGradeOdds({
      zeroBasedTier: 1,
      skillLevel: 4,
      hoaPurity: 30,
      furnaceLevel: 2,
      khiVan: 60,
      slottedMatValueLt: 180,
      avgMatRarity: 2,
      hasForgeScarred: false,
    });
    const total = odds.probs.reduce((a, b) => a + b, 0);
    assert.ok(Math.abs(total - 1.0) < 0.001, `probs must sum to 1.0, got ${total}`);
    assert.ok(odds.gradeCap >= 1 && odds.gradeCap <= 4);
    assert.ok(odds.pCritPct >= 1.5 && odds.pCritPct <= 50);
  });

  it("computes affix weight bias multipliers and itemized fuel breakdown with savings", () => {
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

    const fuel = computeItemizedFuelBreakdown({
      zeroBasedTier: 2,
      baseKilnFeeLt: 200,
      playerBalance: 150,
      hoaPurity: 35,
      furnaceLevel: 1,
      isBoundMode: true,
      isNamedBlueprint: false,
    });
    assert.ok(fuel.fireCutPct > 0);
    assert.ok(fuel.personalSavingsLt > 0);
    assert.ok(fuel.xpSuccess > fuel.xpFail);
    assert.equal(fuel.balanceAfterLt, 150 - fuel.totalFeeLt);
  });

  it("renders R6 Outcome Modal (crit, safe_fail, cracked_billet, natal_attuned) and confirms forge risk", () => {
    const confirm = evaluateForgeConfirmReasons({
      selectedMaterials: [],
      zeroBasedTier: 1,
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
      result: { ok: true, message: "Masterwork crit!", errorCode: null },
      itemName: "Phi Kiếm",
      tierLabel: "T1",
      oddsPct: 72.5,
      fuelBurnedLt: 40,
      xpSuccess: 80,
      xpFail: 40,
      oldLevel: 1,
      newLevel: 2,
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
      result: { ok: true, message: "Natal attuned", errorCode: null },
      itemName: "Phi Kiếm",
      tierLabel: "T1",
      oddsPct: 100,
      fuelBurnedLt: 0,
      xpSuccess: 0,
      xpFail: 0,
      isNatal: true,
      oldLevel: 2,
      newLevel: 2,
    });
    const natalHtml = renderToStaticMarkup(
      createElement(RefiningOutcomeModal, { payload: natalPayload, lang: "en", onClose: () => undefined }),
    );
    assert.doesNotMatch(natalHtml, /btn-refining-r6-again/);
  });

  it("renders Grade Odds Bar, GradeCapMarker, Affix Bias & Itemized Fuel in RefiningForgePreviewPane", () => {
    const html = renderToStaticMarkup(
      createElement(RefiningForgePreviewPane, {
        activeRecipe: { recipe_id: "phi_kiem", name: "Phi Kiếm", category: "forge", tier: 1, kiln_fee_lt: 14, success_rate: 0.8, known: true },
        selectedBase: "phi_kiem",
        selectedTier: 1,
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
    const detailed = computeTalismanDetailedPreview({
      baseInkCostLt: 40,
      baseXpSuccess: 100,
      yieldBase: 2,
      isPhuBao: false,
      minLevel: 2,
      zeroBasedTier: 1,
      crafter,
      lang: "en",
    });
    assert.ok(detailed.successBreakdown.length >= 4);
    assert.ok(detailed.inkBreakdown.length >= 2);
    assert.ok(detailed.inkFailRefundLt > 0);
    assert.equal(detailed.xpFail, 50);
    assert.ok(detailed.expectedYield >= 2.0);

    const preview = buildSealConfirmPreview({
      tier: 3,
      artName: "Hỏa Cầu Thuật",
      elementName: "Fire",
      selectedMaterials: [],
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
