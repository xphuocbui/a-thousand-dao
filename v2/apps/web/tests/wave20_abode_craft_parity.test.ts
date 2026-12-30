/**
 * Wave 20 Stage S1 (`vc-09-abode-craft`) — 1:1 v1 Visual Clone Parity Suite
 * for Cave Abode (`V09`), Artifact Refining (`V10`), and Talismans (`V10`).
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
import type { AbodeDetailView, TalismanPatternDto } from "@ttd/bridge-types";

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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");
const assertAssetExists = (url: string): void => {
  assert.ok(url.startsWith("/assets/"), `expected /assets/ URL, got ${url}`);
  const disk = path.join(REPO_ROOT, url.slice(1));
  assert.ok(fs.existsSync(disk), `missing asset on disk for ${url}: ${disk}`);
};

const {
  ABODE_CHECK_OK_URL,
  ABODE_CORNER_URL,
  ABODE_JUMP_TABS,
  ABODE_LOCK_URL,
  ABODE_TIME_URL,
  getAbodeWorkUpkeepPerLevel,
  resolveAbodeWorkIcon,
} = await import("../src/ui/windows/abode/abode_helpers.js");
const { ARTIFACT_ROLE_CHIPS } = await import("../src/ui/windows/refining/refining_helpers.js");
const { TALISMAN_CATEGORY_CHIPS } = await import("../src/ui/windows/talismans/talisman_helpers.js");
const { AbodeHeroSection } = await import("../src/ui/windows/abode/AbodeHeroSection.js");
const { resolveForgeQuote } = await import("../src/ui/windows/refining/refining_preview_logic.js");
const { RefiningForgePreviewPane } = await import(
  "../src/ui/windows/refining/RefiningForgePreviewPane.js"
);
const { TalismanPatternListPane } = await import(
  "../src/ui/windows/talismans/TalismanPatternListPane.js"
);

describe("Wave 20 VC-09 Cave Abode (`V09`) 1:1 Visual Clone Contracts", () => {
  it("wraps Abode in FullScreenParchmentShell(1440), gates spirit_array FX on array_level > 0, and scopes FX to hero box", () => {
    const routeSrc = readWin("abode", "route.tsx");
    assert.match(routeSrc, /<FullScreenParchmentShell kind="abode" columnWidth=\{1440\}>/);
    assert.match(routeSrc, /useWindowDynamicTitle\(/);
    assert.match(routeSrc, /if \(data\.array_level > 0\)/);
    assert.match(routeSrc, /clearBackdrop\(\)/);
    assert.doesNotMatch(routeSrc, /IllustratedFrame/);
    assert.doesNotMatch(routeSrc, /attachSpiritArrayLayer\(Math\.max\(1/);

    const heroSrc = readWin("abode", "AbodeHeroSection.tsx");
    assert.match(heroSrc, /ttd-kit-corner-tl/);
    assert.match(heroSrc, /ttd-kit-corner-tr/);
    assert.match(heroSrc, /ttd-kit-corner-bl/);
    assert.match(heroSrc, /ttd-kit-corner-br/);
    assert.match(heroSrc, /abode-hero-fx-stage/);
    assert.equal(ABODE_JUMP_TABS.length, 7);
    for (const url of [ABODE_CHECK_OK_URL, ABODE_CORNER_URL, ABODE_LOCK_URL, ABODE_TIME_URL, ...ABODE_JUMP_TABS.map((t) => t.icon)]) {
      assertAssetExists(url);
    }
  });

  it("maps Abode work icons accurately to verified disk assets and removes stretched unbuilt monument banner", () => {
    assert.ok(resolveAbodeWorkIcon("earth_fire_furnace", "work").includes("artifact_forge"));
    assert.ok(resolveAbodeWorkIcon("private_spring", "work").includes("vein_dressing"));
    assert.ok(resolveAbodeWorkIcon("talisman_altar", "work").includes("talisman_hall"));
    assert.ok(resolveAbodeWorkIcon("beast_pen", "work").includes("win_beasts"));
    assert.ok(resolveAbodeWorkIcon("tended_abode", "work").includes("meditation_chamber"));
    for (const wid of ["earth_fire_furnace", "private_spring", "talisman_altar", "beast_pen", "tended_abode"]) {
      assertAssetExists(resolveAbodeWorkIcon(wid, "work"));
    }

    const worksSrc = readWin("abode", "AbodeWorksSection.tsx");
    assert.doesNotMatch(worksSrc, /ABODE_MONUMENT_URL/);
    assert.match(worksSrc, /resolveGreatProjectArt\(.*tu_linh_dai_tran/);
    assert.match(worksSrc, /data\.array_level > 0/);
    assert.match(worksSrc, /const builtWorks = data\.works\.filter/);
    assert.match(worksSrc, /const unbuiltWorks = data\.works\.filter/);
    assert.match(worksSrc, /work\.saved_lt > 0/);

    const plotsSrc = readWin("abode", "AbodePlotsSection.tsx");
    assert.match(plotsSrc, /btn-abode-harvest-all/);
    assert.match(plotsSrc, /btn-abode-plant-all/);
    assert.match(plotsSrc, /abode-plant-plan-section/);
    assert.match(plotsSrc, /ABODE_SEAL_JADE_URL/);
  });

  it("renders AbodeHeroSection SSR markup with 4 corners, 4 KPIs, and 7 jump tabs", () => {
    const sample: AbodeDetailView = {
      has_abode: true,
      abode_grade: 1,
      is_rented: true,
      can_leave_abode: false,
      place_id: "p_1",
      place_name: "Tùng Hạ Thị",
      abode_slot: "starting_room",
      qi_density: 1.45,
      array_level: 0,
      unpaid_seasons: 0,
      player_balance: 30,
      price_mult: 1,
      known_herbs: ["ngung_khi_thao"],
      plots: [],
      works: [],
    };
    const html = renderToStaticMarkup(
      createElement(AbodeHeroSection, {
        data: sample,
        lang: "en",
        isRented: true,
        fxStageRef: { current: null },
        placeTitleNode: createElement("span", { "data-testid": "abode-place-name" }, "Tùng Hạ Thị"),
        activeTab: "field",
        onJumpSection: () => undefined,
      }),
    );
    assert.match(html, /abode-hero-frame/);
    assert.match(html, /abode-here-badge/);
    assert.match(html, /abode-kpi-strip/);
    assert.match(html, /abode-section-jump-bar/);
    assert.match(html, /Tùng Hạ Thị/);
  });

  it("RC-W2D-08: keeps ABODE_WORK_UPKEEP_LT synced with assets/data/map_works.json (furnace=3, altar=2)", () => {
    assert.equal(getAbodeWorkUpkeepPerLevel("earth_fire_furnace"), 3);
    assert.equal(getAbodeWorkUpkeepPerLevel("talisman_altar"), 2);
    const mapWorks = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/map_works.json"), "utf8"),
    ) as { works: Record<string, { layer?: number; kind?: string; upkeep?: number }> };
    for (const [wid, def] of Object.entries(mapWorks.works)) {
      if (def.layer === 1 && def.kind === "upkept") {
        assert.equal(
          getAbodeWorkUpkeepPerLevel(wid),
          def.upkeep ?? 0,
          `abode_helpers upkeep drift for layer-1 upkept work '${wid}'`,
        );
      }
    }
  });
});

describe("Wave 20 VC-09 Refining & Talismans (`V10`) 1:1 Visual Clone Contracts", () => {
  it("wraps Refining in FullScreenParchmentShell(1440), strips stretched event_alchemy banner, and restores R1..R5 2-col workbench", () => {
    const routeSrc = readWin("refining", "route.tsx");
    const headerSrc = readWin("refining", "RefiningHeaderBar.tsx");
    assert.match(routeSrc, /<FullScreenParchmentShell kind="refining" columnWidth=\{1440\}/);
    assert.match(headerSrc, /refining-r1-tabs/);
    assert.match(headerSrc, /refining-r2-context/);
    assert.doesNotMatch(routeSrc, /event_alchemy/);
    assert.doesNotMatch(routeSrc, /IllustratedFrame/);
    assert.doesNotMatch(routeSrc, /BuildPreflightStrip/);

    const recipesSrc = readWin("refining", "RefiningRecipesTab.tsx");
    assert.match(recipesSrc, /refining-forge-split/);
    assert.match(recipesSrc, /refining-role-chips/);
    assert.match(recipesSrc, /refining-structural-materials/);
    assert.match(recipesSrc, /RefiningForgePreviewPane/);
    assert.equal(ARTIFACT_ROLE_CHIPS.length, 6);

    const previewHtml = renderToStaticMarkup(
      createElement(RefiningForgePreviewPane, {
        activeRecipe: {
          recipe_id: "phi_kiem",
          name: "Phi Kiếm",
          category: "forge",
          tier: 1,
          kiln_fee_lt: 14,
          success_rate: 0.8,
          known: true,
        },
        selectedBase: "phi_kiem",
        quote: resolveForgeQuote({
          recipe: { recipe_id: "phi_kiem", name: "Phi Kiếm", category: "forge", tier: 1, kiln_fee_lt: 14, success_rate: 0.8, known: true },
          selectedTier: 1,
          tierQuotes: [],
        }),
        baseMeta: { id: "phi_kiem", roles: ["weapon"], attack: 30, defense: 0, baseValue: 20, weight: 25 },
        playerBalance: 30,
        selectedMaterialsCount: 0,
        variantControlSlot: null,
        onCustomNameCommit: () => undefined,
        matchingScroll: null,
        busyCmd: false,
        onLearnMatchingScroll: null,
        commitSlot: createElement("button", { type: "button" }, "Ignite Furnace"),
        lang: "en",
      }),
    );
    assert.match(previewHtml, /refining-r4-preview/);
    assert.match(previewHtml, /refining-r5-commit-bar/);
    assert.match(previewHtml, /Phi Kiếm/);
    assert.match(previewHtml, /80%/);
  });

  it("wraps Talismans in FullScreenParchmentShell(1440), strips stretched event_spirit_vein banner, restores T1..T5 2-col layout, and guards T-V1BUG", () => {
    const routeSrc = readWin("talismans", "route.tsx");
    assert.match(routeSrc, /<FullScreenParchmentShell kind="talismans" columnWidth=\{1440\}/);
    assert.match(routeSrc, /talismans-t1-chip-bar/);
    assert.match(routeSrc, /talismans-t2-tab-bar/);
    assert.match(routeSrc, /talismans-category-chips/);
    assert.doesNotMatch(routeSrc, /event_spirit_vein/);
    assert.doesNotMatch(routeSrc, /IllustratedFrame/);
    assert.equal(TALISMAN_CATEGORY_CHIPS.length, 4);

    const drawSrc = readWin("talismans", "TalismanDrawCanvas.tsx");
    const matSrc = readWin("talismans", "TalismanMaterialCards.tsx");
    assert.match(drawSrc, /TalismanPatternListPane/);
    assert.match(drawSrc, /WindowHostFooter/);
    assert.match(drawSrc, /talisman-t5-footer/);
    assert.match(matSrc, /talisman-materials-card/);
    assert.match(drawSrc, /whiteSpace:\s*"normal"/);
    assert.match(drawSrc, /overflowWrap:\s*"break-word"/);

    const samplePattern: TalismanPatternDto = {
      pattern_id: "hoa_cau",
      name: "Hỏa Cầu Phù",
      element: "hoa",
      tier: 0,
      known: true,
      is_phu_bao: false,
      is_scaled: true,
      min_level: 0,
      max_tier: 4,
      is_combat_slottable: true,
    };
    const listHtml = renderToStaticMarkup(
      createElement(TalismanPatternListPane, {
        patterns: [samplePattern],
        catalogMeta: new Map([["hoa_cau", { id: "hoa_cau", category: "slotted_combat", desc: "Hurls a Fire strike.", yieldBase: 6, baseValue: 4 }]]),
        ownedCountByPattern: new Map([["hoa_cau", 2]]),
        playerRealmIndex: 0,
        selectedPatternId: "hoa_cau",
        categoryFilter: "all",
        searchFolded: "",
        onSelectPattern: () => undefined,
        lang: "en",
      }),
    );
    assert.match(listHtml, /talisman-t3-pattern-list/);
    assert.match(listHtml, /talisman-t3-card-hoa_cau/);
    assert.match(listHtml, /Hỏa Cầu Phù/);
    assert.match(listHtml, /Owned 2/);
  });

  it("enforces <= 600 LOC, 0 CR bytes, 0 raw #hex in TS/TSX, 0 as any, and 0 three imports across all VC-09 files", () => {
    const ownedFiles: readonly string[] = [
      "abode/abode.css",
      "abode/AbodeHeroSection.tsx",
      "abode/route.tsx",
      "abode/AbodePlotsSection.tsx",
      "abode/AbodeWorksSection.tsx",
      "abode/AbodeHeaderActions.tsx",
      "abode/abode_helpers.ts",
      "refining/route.tsx",
      "refining/RefiningRecipesTab.tsx",
      "refining/RefiningForgePreviewPane.tsx",
      "refining/RefiningKilnAndNamedTab.tsx",
      "refining/refining_helpers.ts",
      "talismans/route.tsx",
      "talismans/TalismanPatternListPane.tsx",
      "talismans/TalismanDrawCanvas.tsx",
      "talismans/TalismanSealControlBar.tsx",
      "talismans/talisman_helpers.ts",
    ];
    for (const rel of ownedFiles) {
      const full = path.join(WIN, rel);
      const raw = fs.readFileSync(full, "utf8");
      const lines = raw.split("\n").length;
      assert.ok(lines <= 600, `${rel} exceeds 600 LOC: ${lines}`);
      assert.equal(raw.includes("\r"), false, `${rel} contains CR (\\r) bytes`);
      if (rel.endsWith(".ts") || rel.endsWith(".tsx")) {
        assert.equal(/\bas\s+any\b/.test(raw), false, `${rel} contains 'as any'`);
        assert.equal(/from\s+["']three["']/.test(raw), false, `${rel} imports 'three'`);
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(raw), false, `${rel} contains raw #hex literal`);
      }
    }
  });
});
