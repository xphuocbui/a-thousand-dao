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

const { computeTierScaledForgePreview } = await import("../src/ui/windows/refining/refining_logic.js");
const { formatAlchemyEffectSummary } = await import("../src/ui/windows/refining/refining_helpers.js");
const { estimateTalismanDrawPreview, formatTalismanRangeLabel } = await import(
  "../src/ui/windows/talismans/talisman_logic.js"
);
const { ABODE_JUMP_TABS } = await import("../src/ui/windows/abode/abode_helpers.js");

describe("Wave 21 w21-09-abode-craft Regression Contracts", () => {
  it("W21-09-01: locks Ignite Furnace on 0 materials or unaffordable fee and exposes Auto-Fill", () => {
    const src = readWin("refining", "RefiningRecipesTab.tsx");
    assert.match(src, /const hasMaterials = selectedMaterials\.length > 0;/);
    assert.match(src, /const affordable = playerBalance >= requiredFeeLt;/);
    assert.match(src, /const canForge = rec !== null && rec\.known && hasMaterials && affordable;/);
    assert.match(src, /disabled=\{busyCmd \|\| !canForge\}/);
    assert.match(src, /btn-refining-auto-fill/);
    assert.match(src, /Slot at least 1 structural material/);
    assert.doesNotMatch(src, /data-testid="refining-base-select"/);
    assert.doesNotMatch(src, /maxHeight:\s*350/);
  });

  it("W21-09-03/04: scales T2-T5 Forge fees/odds live and upgrades Alchemy table", () => {
    const base = { category: "forge", tier: 1, kiln_fee_lt: 17, success_rate: 0.8 };
    const t1 = computeTierScaledForgePreview(base, 1);
    const t2 = computeTierScaledForgePreview(base, 2);
    const t5 = computeTierScaledForgePreview(base, 5);
    assert.equal(t1.displayTier, 1);
    assert.equal(t1.kilnFeeLt, 17);
    assert.equal(t1.isScaledEstimate, false);
    assert.equal(t2.displayTier, 2);
    assert.ok(t2.kilnFeeLt > t1.kilnFeeLt);
    assert.ok(t2.successRate < t1.successRate);
    assert.equal(t2.isScaledEstimate, true);
    assert.equal(t5.displayTier, 5);
    assert.ok(t5.kilnFeeLt > t2.kilnFeeLt);

    const named = { category: "named_forge", tier: 2, kiln_fee_lt: 120, success_rate: 0.65 };
    const namedScaled = computeTierScaledForgePreview(named, 5);
    assert.equal(namedScaled.displayTier, 2);
    assert.equal(namedScaled.kilnFeeLt, 120);
    assert.equal(namedScaled.isScaledEstimate, false);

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
    assert.match(forgeSrc, /const autoFillEnabled = autoFillIds\.length > 0;/);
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

    const stats = estimateTalismanDrawPreview({
      isPhuBao: false,
      minLevel: 0,
      zeroBasedTier: 0,
      yieldBase: 2,
    });
    assert.ok(stats.inkCostLt > 0);
    assert.equal(stats.yieldMin, 2);
    assert.ok(stats.yieldMax >= stats.yieldMin);
    assert.ok(stats.xpGain > 0);
    assert.ok(stats.estSuccessPct >= 5 && stats.estSuccessPct <= 95);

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
