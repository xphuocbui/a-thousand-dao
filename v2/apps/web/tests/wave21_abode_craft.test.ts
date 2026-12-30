/**
 * Wave 21 Stage S3 (`w21-09-abode-craft`) — Regression Suite for Cave Abode,
 * Refining / Alchemy, and Talismans P0/P1/P2 Polish (`W21-09-01` .. `W21-09-12`).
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
      if (specifier.endsWith("/components/index.js")) {
        const resolverPath = path.resolve(parentDir, specifier.slice(0, -8) + "asset_resolvers.ts");
        if (fs.existsSync(resolverPath)) return nextResolve(pathToFileURL(resolverPath).href, context);
      }
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");

const { resolveForgeQuote } = await import("../src/ui/windows/refining/refining_preview_logic.js");
const { formatAlchemyEffectSummary } = await import("../src/ui/windows/refining/refining_helpers.js");
const { formatTalismanRangeLabel } = await import("../src/ui/windows/talismans/talisman_logic.js");
const { resolveTalismanDrawQuote } = await import("../src/ui/windows/talismans/talisman_preview_logic.js");
const { DEFAULT_TALISMAN_CONFIG } = await import("../src/ui/windows/talismans/talisman_helpers.js");
const { ABODE_JUMP_TABS } = await import("../src/ui/windows/abode/abode_helpers.js");

describe("Wave 21 w21-09-abode-craft Regression Contracts", () => {
  it("W21-09-01: locks Ignite Furnace on 0 materials or unaffordable fee and exposes Auto-Fill", () => {
    const src = readWin("refining", "RefiningRecipesTab.tsx");
    // T-048: one shared gate decides the button and its reason (behaviour covered in t048_t066).
    assert.match(src, /const canForge = blockReason === null;/);
    assert.match(src, /disabled=\{busyCmd \|\| !canForge\}/);
    assert.match(src, /btn-refining-auto-fill/);
    assert.match(readWin("refining", "refining_preview_logic.ts"), /Slot at least 1 structural material/);
    assert.doesNotMatch(src, /data-testid="refining-base-select"/);
    assert.doesNotMatch(src, /maxHeight:\s*350/);
  });

  it("W21-09-03/04: scales T2-T5 Forge fees/odds live and upgrades Alchemy table", () => {
    // T-048: fees and odds come from the server's tier quotes; nothing is extrapolated client-side.
    const base = { recipe_id: "phi_kiem", name: "Phi Kiếm", category: "forge", tier: 1, kiln_fee_lt: 17, success_rate: 0.8, known: true };
    const quoteRow = (tier: number, fuel: number, odds: number) => ({
      tier, v_mat_req: 20 * (tier + 1), min_rarity: Math.min(4, tier + 1), min_skill_level: tier,
      unbound_fuel_lt: fuel, personal_fuel_lt: fuel - 4, personal_savings_lt: 4, base_odds_pct: odds,
      grade_cap: 1, grade_probs: [0.7, 0.3], xp_success: 40, xp_fail: 20, realm_ok: true, skill_ok: true,
    });
    const tierQuotes = [quoteRow(0, 17, 80), quoteRow(1, 96, 71.5), quoteRow(4, 9000, 22)];
    const t1 = resolveForgeQuote({ recipe: base, selectedTier: 1, tierQuotes });
    const t2 = resolveForgeQuote({ recipe: base, selectedTier: 2, tierQuotes });
    const t5 = resolveForgeQuote({ recipe: base, selectedTier: 5, tierQuotes });
    assert.deepEqual([t1.displayTier, t1.unboundLt, t1.oddsPct], [1, 17, 80]);
    assert.deepEqual([t2.displayTier, t2.unboundLt, t2.personalLt, t2.oddsPct], [2, 96, 92, 71.5]);
    assert.deepEqual([t5.displayTier, t5.unboundLt, t5.oddsPct], [5, 9000, 22]);
    const unquoted = resolveForgeQuote({ recipe: base, selectedTier: 3, tierQuotes });
    assert.deepEqual([unquoted.unboundLt, unquoted.oddsPct], [null, null]);

    const named = { ...base, category: "named_forge", tier: 2, kiln_fee_lt: 120, success_rate: 0.65 };
    const namedQuote = resolveForgeQuote({ recipe: named, selectedTier: 5, tierQuotes });
    assert.deepEqual([namedQuote.displayTier, namedQuote.personalLt, namedQuote.unboundLt], [2, 120, null]);

    const alchSrc = readWin("refining", "RefiningAlchemyTab.tsx");
    assert.match(alchSrc, /Ingredients & Owned/);
    assert.match(alchSrc, /Effect & Yield/);
    assert.match(alchSrc, /SpiritStoneAmount/);
    assert.match(alchSrc, /whiteSpace:\s*"nowrap"/);
    assert.match(alchSrc, /rec\.kiln_fee_lt <= 0/);

    // W21b: Locked breakthrough pill with effectValue=0 never prints "+0% Breakthrough".
    const btMeta = {
      id: "truc_co_dan",
      name: "Trúc Cơ Đan",
      ingredients: [],
      yieldQty: 1,
      toxicity: 5,
      effectType: "breakthrough",
      effectValue: 0,
      minLevel: 2,
      desc: "Essential breakthrough pill.",
    };
    assert.equal(formatAlchemyEffectSummary(btMeta, "en", false), "Locked recipe");
    assert.equal(formatAlchemyEffectSummary(btMeta, "en", true), "Realm Breakthrough");
    assert.equal(formatAlchemyEffectSummary(btMeta, "en", false).includes("+0%"), false);

    // W21b: Named Forge Tab 4 prevents Talisman/Sealed Art select collision, Forge gates Auto-Fill copy.
    const kilnSrc = readWin("refining", "RefiningKilnAndNamedTab.tsx");
    assert.match(kilnSrc, /gap:\s*10/);
    assert.match(kilnSrc, /refining-multi-talisman-select/);
    assert.match(kilnSrc, /width:\s*"auto",\s*minWidth:\s*0,\s*maxWidth:\s*190/);
    assert.match(kilnSrc, /width:\s*"auto",\s*minWidth:\s*0,\s*maxWidth:\s*185/);
    const forgeSrc = readWin("refining", "RefiningRecipesTab.tsx");
    assert.match(forgeSrc, /const autoFillEnabled = autoFill\.meetsRequirement;/);
    assert.match(forgeSrc, /Acquire structural materials from Market or Exploration to forge\./);
  });

  it("W21-09-02/07/10: fixes Abode tile regex, hero framing, Monument demotion, Title Case & ABODE_MONUMENT_URL", () => {
    const hdr = readWin("abode", "AbodeHeaderActions.tsx");
    assert.match(hdr, /const validTile = \/\^-\?\\d\+,-\?\\d\+\$\/\.test\(openCaveTile\);/);
    assert.equal(/^-?\d+,-?\d+$/.test("0,12"), true);
    assert.equal(/^-?\d+,-?\d+$/.test("-3,4"), true);

    const css = readWin("abode", "abode.css");
    assert.match(css, /\.ttd-abode-hero-band/);
    assert.match(css, /object-position:\s*50%\s+36%/);

    const helpers = readWin("abode", "abode_helpers.ts");
    assert.doesNotMatch(helpers, /ABODE_MONUMENT_URL/);
    const buildTab = ABODE_JUMP_TABS.find((t) => t.id === "build");
    assert.equal(buildTab?.en, "Build a Work");

    const routeSrc = readWin("abode", "route.tsx");
    assert.match(routeSrc, /IntersectionObserver/);
    assert.match(routeSrc, /warmImageUrls/);
    assert.match(routeSrc, /pinnedJumpTabRef/);
    assert.match(routeSrc, /jumpLockUntilRef/);

    const worksSrc = readWin("abode", "AbodeWorksSection.tsx");
    assert.match(worksSrc, /data\.array_level > 0 && monumentSection/);
    assert.match(worksSrc, /data\.array_level <= 0 && monumentSection/);
    assert.match(worksSrc, /describeAbodeWorkEffect/);
  });

  it("W21-09-05/06/08/09/10: Talismans brush persistence, Draw Preview stats, seal labels, latch gating, (1 season) & T1 collapse", () => {
    const brushSrc = readWin("talismans", "TalismanBrushDesk.tsx");
    assert.match(brushSrc, /strokesRef/);
    assert.match(brushSrc, /ResizeObserver/);
    assert.match(brushSrc, /opacity:\s*0\.28/);
    assert.match(brushSrc, /talisman-seal-stamp/);

    const quote = resolveTalismanDrawQuote({
      pattern: {
        pattern_id: "hoa_cau", name: "Hỏa Cầu Phù", element: "hoa", tier: 0, known: true, is_phu_bao: false, is_scaled: true,
        min_level: 0, max_tier: 4, is_combat_slottable: true, draw_odds_pct: 63.5, ink_cost_lt: 5, expected_yield: 1.3, xp_success: 40, xp_fail: 20,
      },
      tier: 0,
      realmIndex: 0,
      config: DEFAULT_TALISMAN_CONFIG,
    });
    assert.deepEqual(
      [quote.exact, quote.inkLt, quote.oddsPct, quote.expectedYield, quote.xpSuccess, quote.xpFail],
      [true, 5, 63.5, 1.3, 40, 20],
    );

    assert.equal(formatTalismanRangeLabel(true, 0, 4, 0), "T1");
    assert.equal(formatTalismanRangeLabel(true, 0, 4, 2), "T1..T3");
    assert.equal(formatTalismanRangeLabel(false, 2, 4, 0), "T3");

    const sealSrc = readWin("talismans", "TalismanSealControlBar.tsx");
    assert.match(sealSrc, /talisman-seal-realm-badge/);
    assert.match(sealSrc, /Seal Tier/);
    assert.match(sealSrc, /Source Talisman/);
    assert.match(sealSrc, /Sealed Art/);

    const routeSrc = readWin("talismans", "route.tsx");
    assert.match(routeSrc, /hasSlottedPhuBao && data\.phu_bao_blind_auto_arm/);
    assert.match(routeSrc, /hasSlottedPhuBao && data\.phu_bao_safety_latch/);
    assert.match(routeSrc, /talismans-pattern-search/);
    assert.match(routeSrc, /warmImageUrls/);

    const drawSrc = readWin("talismans", "TalismanDrawCanvas.tsx");
    assert.doesNotMatch(drawSrc, /talisman-draw-select/);
    assert.doesNotMatch(drawSrc, /\(1s\)/);
    assert.match(drawSrc, /talisman-preview-ink-cost/);
    assert.match(drawSrc, /talisman-preview-xp/);

    const arsenalSrc = readWin("talismans", "TalismanArsenalTab.tsx");
    assert.doesNotMatch(arsenalSrc, /\(1s\)/);
    assert.doesNotMatch(arsenalSrc, /tal\.use_kind === "combat"/);

    const listSrc = readWin("talismans", "TalismanPatternListPane.tsx");
    assert.match(listSrc, /formatTalismanRangeLabel/);
    assert.match(listSrc, /formatTalismanElementLabel/);
  });

  it("W21-09-11/12: enforces strict LF, <= 600 LOC, 0 raw #hex, 0 as any, 0 raw dingbats & 0 native title= across all 3 folders", () => {
    const dingbats = /[\u2713\u2726\u2715\u2212\u25cb\u25b2\u2606]/;
    for (const folder of ["abode", "refining", "talismans"]) {
      const dir = path.join(WIN, folder);
      for (const file of fs.readdirSync(dir)) {
        const full = path.join(dir, file);
        if (!fs.statSync(full).isFile()) continue;
        const raw = fs.readFileSync(full, "utf8");
        const lines = raw.split("\n").length;
        assert.ok(lines <= 600, `${folder}/${file} exceeds 600 LOC: ${lines}`);
        assert.equal(raw.includes("\r"), false, `${folder}/${file} contains CR`);
        if (file.endsWith(".ts") || file.endsWith(".tsx")) {
          assert.equal(/\bas\s+any\b/.test(raw), false, `${folder}/${file} contains 'as any'`);
          assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(raw), false, `${folder}/${file} contains raw #hex`);
          assert.equal(dingbats.test(raw), false, `${folder}/${file} contains raw dingbat`);
          // `<RosewoodModalFrame title=...>` is the visible dialog heading, not a native tooltip.
          const nativeOnly = raw.replace(/<RosewoodModalFrame\b[^>]*?\btitle=/gs, "<RosewoodModalFrame ");
          assert.equal(/\btitle\s*=/.test(nativeOnly), false, `${folder}/${file} contains native title=`);
        }
      }
    }
  });
});
