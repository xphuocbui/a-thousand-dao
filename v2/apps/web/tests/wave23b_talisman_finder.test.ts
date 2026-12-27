/**
 * Wave 23b Regression Suite covering:
 * - `R23-WEB-P1-02`: Talismans Tab 1 `sumQualifyingTalismanMaterialsLt` treats `rarity <= 0`
 *   (`ItemRecord.rarity == None`) via `items_materials.json` template rarity or fallback `1`,
 *   matching Rust `smart_pick_talisman_inputs` (`talisman_inputs.rs:248-256`).
 * - `R23-LP03-P1-01`: Character Finder row portraits omit `loading="lazy"`, use eager
 *   `decoding="sync"`, and `character_finder/route.tsx` pre-warms visible row URLs via
 *   `warmImageUrls` (matching the Wave 22 `Rankings` fix).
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");

const { sumQualifyingTalismanMaterialsLt } = await import(
  "../src/ui/windows/talismans/talisman_logic.js"
);
const { parseMaterialRarityMap } = await import(
  "../src/ui/windows/talismans/talisman_helpers.js"
);

const TOUCHED_SRC_FILES: readonly string[] = [
  "talismans/talisman_logic.ts",
  "talismans/talisman_helpers.ts",
  "talismans/route.tsx",
  "talismans/TalismanDrawCanvas.tsx",
  "character_finder/FinderRow.tsx",
  "character_finder/route.tsx",
];

function mkMat(overrides: {
  template_id: string;
  rarity: number;
  value_lt: number;
  qty?: number;
  kind?: string;
  bound?: boolean;
  reserved?: boolean;
  consigned?: boolean;
  lost?: boolean;
}) {
  return {
    kind: overrides.kind ?? "material",
    template_id: overrides.template_id,
    rarity: overrides.rarity,
    qty: overrides.qty ?? 1,
    value_lt: overrides.value_lt,
    bound: overrides.bound ?? false,
    reserved: overrides.reserved ?? false,
    consigned: overrides.consigned ?? false,
    lost: overrides.lost ?? false,
  };
}

describe("Wave 23b — R23-WEB-P1-02 & R23-LP03-P1-01 regressions", () => {
  it("R23-WEB-P1-02: resolves rarity===0 materials via items_materials.json rarity or fallback 1", () => {
    const rawCatalog = JSON.parse(
      fs.readFileSync(path.join(REPO_ROOT, "assets/data/items_materials.json"), "utf8"),
    ) as unknown;
    const matRarities = parseMaterialRarityMap(rawCatalog);

    assert.equal(matRarities.get("tinh_thiet"), 1);
    assert.equal(matRarities.get("han_ngoc"), 2);
    assert.equal(matRarities.get("loi_kich_moc"), 4);

    // Unset-rarity (rarity: 0) materials from y200_prestate.json qualify for T1 even without lookup map.
    const y200Mats = [
      mkMat({ template_id: "han_ngoc", rarity: 0, value_lt: 35 }),
      mkMat({ template_id: "tinh_thiet", rarity: 0, value_lt: 15 }),
    ];
    assert.equal(sumQualifyingTalismanMaterialsLt(y200Mats, 1), 50);
    assert.equal(sumQualifyingTalismanMaterialsLt([y200Mats[0]!], 1), 35);
    assert.equal(sumQualifyingTalismanMaterialsLt([y200Mats[1]!], 1), 15);
    assert.equal(sumQualifyingTalismanMaterialsLt([mkMat({ template_id: "unknown_ore", rarity: 0, value_lt: 12 })], 1), 12);

    // With matDef lookup map, higher tiers respect items_materials.json rarity (matching Rust talisman_inputs.rs).
    const multiTierMats = [
      ...y200Mats,
      mkMat({ template_id: "loi_kich_moc", rarity: 0, value_lt: 120 }),
      // Explicit instance rarity overrides template rarity (han_ngoc=2 overridden to 3).
      mkMat({ template_id: "han_ngoc", rarity: 3, value_lt: 40 }),
      // Exclusions must remain enforced.
      mkMat({ template_id: "linh_thach_khoang", rarity: 0, value_lt: 100 }),
      mkMat({ template_id: "han_ngoc", rarity: 0, value_lt: 35, bound: true }),
      mkMat({ template_id: "han_ngoc", rarity: 0, value_lt: 35, reserved: true }),
      mkMat({ template_id: "han_ngoc", rarity: 0, value_lt: 35, consigned: true }),
      mkMat({ template_id: "han_ngoc", rarity: 0, value_lt: 35, lost: true }),
      mkMat({ template_id: "han_ngoc", rarity: 0, value_lt: 35, kind: "herb" }),
      mkMat({ template_id: "han_ngoc", rarity: 0, value_lt: 35, qty: 0 }),
    ];
    assert.equal(sumQualifyingTalismanMaterialsLt(multiTierMats, 1, matRarities), 210);
    assert.equal(sumQualifyingTalismanMaterialsLt(multiTierMats, 2, matRarities), 195);
    assert.equal(sumQualifyingTalismanMaterialsLt(multiTierMats, 3, matRarities), 160);
    assert.equal(sumQualifyingTalismanMaterialsLt(multiTierMats, 4, matRarities), 120);

    // Invalid entries in parseMaterialRarityMap are safely ignored.
    const parsedBad = parseMaterialRarityMap({
      materials: [
        { id: "", rarity: 2 },
        { id: "zero_r", rarity: 0 },
        { id: "neg_r", rarity: -1 },
        { id: "nan_r", rarity: Number.NaN },
        { id: "ok_mat", rarity: 3 },
      ],
    });
    assert.equal(parsedBad.size, 1);
    assert.equal(parsedBad.get("ok_mat"), 3);

    // Callers wire material rarity map from loaded catalog.
    const routeSrc = readWin("talismans", "route.tsx");
    assert.match(routeSrc, /loadTalismanMaterialRarities/);
    assert.match(routeSrc, /sumQualifyingTalismanMaterialsLt\(paginatedInv\.items,\s*1,\s*materialRarities\)/);
    assert.match(routeSrc, /materialRarityById=\{materialRarities\}/);

    const drawSrc = readWin("talismans", "TalismanDrawCanvas.tsx");
    assert.match(drawSrc, /materialRarityById\?:\s*ReadonlyMap<string,\s*number>/);
    assert.match(drawSrc, /sumQualifyingTalismanMaterialsLt\(inventoryItems,\s*drawPreview\.minMatRarity,\s*materialRarityById\)/);
  });

  it("R23-LP03-P1-01: FinderRow uses eager decoding='sync' and character_finder/route.tsx warms visible portraits", () => {
    const rowSrc = readWin("character_finder", "FinderRow.tsx");
    assert.equal(rowSrc.includes('loading="lazy"'), false, "FinderRow must not lazy-load row portraits");
    assert.equal(rowSrc.includes('decoding="async"'), false, "FinderRow must not async-decode row portraits");
    assert.match(rowSrc, /src=\{portrait\}[\s\S]*?decoding="sync"/);

    const routeSrc = readWin("character_finder", "route.tsx");
    assert.match(routeSrc, /resolvePortraitUrl/);
    assert.match(routeSrc, /const \[manifestReady,\s*setManifestReady\] = useState\(0\)/);
    assert.match(routeSrc, /const startIdx = \(clampedPage - 1\) \* FINDER_DISPLAY_PAGE_SIZE/);
    assert.match(routeSrc, /startIdx \+ 20/);
    assert.match(routeSrc, /if \(topUrls\.length > 0\) void warmImageUrls\(topUrls\)/);
  });

  it("enforces static hygiene (strict LF, <= 600 LOC, zero as any, zero raw colors, zero three imports)", () => {
    const colorPattern = /#[0-9a-fA-F]{3,8}\b|\brgba?\s*\(|\bhsla?\s*\(/;
    const unsafeCastPattern = /\bas\s+any\b/;
    const threeImportPattern = /from\s+["']three["']/;
    for (const rel of TOUCHED_SRC_FILES) {
      const full = path.join(WIN, rel);
      const raw = fs.readFileSync(full, "utf8");
      const lines = raw.split("\n").length;
      assert.ok(lines <= 600, `${rel} exceeds 600 LOC: ${lines}`);
      assert.equal(raw.includes("\r"), false, `${rel} contains CR`);
      assert.equal(unsafeCastPattern.test(raw), false, `${rel} contains unsafe cast`);
      assert.equal(threeImportPattern.test(raw), false, `${rel} imports 'three'`);
      assert.equal(colorPattern.test(raw), false, `${rel} contains raw color literal`);
    }
    const selfRaw = fs.readFileSync(fileURLToPath(import.meta.url), "utf8");
    assert.ok(selfRaw.split("\n").length <= 600, "test file exceeds 600 LOC");
    assert.equal(selfRaw.includes("\r"), false, "test file contains CR");
  });
});
