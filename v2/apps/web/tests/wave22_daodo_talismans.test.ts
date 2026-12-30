/**
 * Wave 22 Lane `w22-w4-daodo-talismans` — Regression Suite covering:
 * - `W22-WEB-P1-10`: Talismans header chip contrast (`--ttd-lacquer-header` vs `--ttd-recess`)
 * - `W22-WEB-P1-11`: Đạo Đồ distinct regen stat labels, localized breakdown `areaLabel`, `MasteryPopover` formatted IDs
 * - `W22-WEB-P1-12`: Talismans Draw material floor preview, qualifying material sum, shortfall disable, tab-switch `cmdStatus` clear
 * - `W22-WEB-P1-06`: Disabled `<button>` tooltip wrapping across all 4 Talismans TSX files (10 buttons)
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

const { buildDaoNodeTooltip, formatDaoStatKey } = await import(
  "../src/ui/windows/dao_do/dao_filters.js"
);
const { sumQualifyingTalismanMaterialsLt } = await import("../src/ui/windows/talismans/talisman_logic.js");
const { resolveTalismanDrawQuote } = await import("../src/ui/windows/talismans/talisman_preview_logic.js");
const {
  DEFAULT_TALISMAN_CONFIG,
  TALISMAN_CHIP_STYLE,
} = await import("../src/ui/windows/talismans/talisman_helpers.js");

const OWNED_SRC_FILES: readonly string[] = [
  "dao_do/dao_filters.ts",
  "dao_do/MasteryPopover.tsx",
  "talismans/route.tsx",
  "talismans/TalismanDrawCanvas.tsx",
  "talismans/TalismanArsenalTab.tsx",
  "talismans/TalismanSealControlBar.tsx",
  "talismans/talisman_logic.ts",
  "talismans/talisman_helpers.ts",
];

describe("Wave 22 w22-w4-daodo-talismans Regression Contracts", () => {
  it("W22-WEB-P1-10: Talismans header chips use --ttd-lacquer-header instead of remapped --ttd-recess", () => {
    assert.equal(TALISMAN_CHIP_STYLE.backgroundColor, "var(--ttd-lacquer-header)");
    assert.equal(TALISMAN_CHIP_STYLE.color, "var(--ttd-gold-text)");

    const routeSrc = readWin("talismans", "route.tsx");
    assert.match(routeSrc, /TALISMAN_CHIP_STYLE/);
    assert.doesNotMatch(routeSrc, /backgroundColor:\s*"var\(--ttd-recess\)"/);
  });

  it("W22-WEB-P1-11: Đạo Đồ distinguishes regen stat labels and localizes breakdown area source_key", () => {
    for (const locale of ["en", "vi", "zh_CN"] as const) {
      assert.notEqual(
        formatDaoStatKey("health_regen_pct", locale),
        formatDaoStatKey("health_regen_inc_pct", locale),
        `health_regen_pct and health_regen_inc_pct must differ in ${locale}`,
      );
      assert.notEqual(
        formatDaoStatKey("linh_luc_regen_pct", locale),
        formatDaoStatKey("linh_luc_regen_inc_pct", locale),
        `linh_luc_regen_pct and linh_luc_regen_inc_pct must differ in ${locale}`,
      );
    }

    assert.equal(formatDaoStatKey("health_regen_pct", "en"), "Health Regen /s %");
    assert.equal(formatDaoStatKey("health_regen_inc_pct", "en"), "Increased Health Regen %");
    assert.equal(formatDaoStatKey("linh_luc_regen_pct", "en"), "Qi Regen /s %");
    assert.equal(formatDaoStatKey("linh_luc_regen_inc_pct", "en"), "Increased Qi Regen %");

    for (const [rawArea, expectedEn, expectedVi, expectedZh] of [
      ["el:tho", "Earth", "Thổ", "土"],
      ["el:thuy", "Water", "Thủy", "水"],
    ] as const) {
      const payload = {
        denseByRaw: new Map([[101, 0]]),
        kindCodes: new Uint8Array([1]),
        names: ["Test Node"],
        areas: [rawArea],
        clusterIds: new Int32Array([7]),
        flags: new Uint8Array([0]),
      } as never;
      const catalogs = {
        nodeMetaById: new Map(),
        capabilitiesById: new Map(),
      } as never;

      const tipEn = buildDaoNodeTooltip(payload, catalogs, 101, false, false, 1, "en");
      const tipVi = buildDaoNodeTooltip(payload, catalogs, 101, false, false, 1, "vi");
      const tipZh = buildDaoNodeTooltip(payload, catalogs, 101, false, false, 1, "zh_CN");

      assert.ok(tipEn?.subtitle?.includes(expectedEn));
      assert.ok(tipVi?.subtitle?.includes(expectedVi));
      assert.ok(tipZh?.subtitle?.includes(expectedZh));
      assert.equal(tipEn?.breakdown, null);
      assert.equal(tipVi?.breakdown, null);
      assert.equal(tipZh?.breakdown, null);

      for (const tip of [tipEn, tipVi, tipZh]) {
        const sub = tip?.subtitle ?? "";
        assert.doesNotMatch(sub, /\bel:/i);
        assert.doesNotMatch(sub, /El Tho|El Thuy/i);
      }
    }
  });

  it("W22-WEB-P1-11: MasteryPopover formats group and active mastery IDs without raw snake_case", () => {
    const src = readWin("dao_do", "MasteryPopover.tsx");
    assert.doesNotMatch(src, /g\.id\.replace\(\/_\/g,\s*" "\)/);
    assert.match(src, /humanizeSlug\(g\.id\)/);
    assert.match(src, /function formatMasteryOptionLabel\(/);
    assert.match(src, /humanizeSlug\(slot\.group_id \?\? ""\)/);
    assert.doesNotMatch(src, /Active:\s*\$\{slot\.active_mastery_id/);
    assert.doesNotMatch(src, /Clear active mastery \(\$\{slot\.active_mastery_id\}\)/);
  });

  it("W22-WEB-P1-12: exposes V_mat_talisman + min_rarity floors, filters qualifying materials, disables Inscribe & clears cmdStatus on tab switch", () => {
    assert.deepEqual(DEFAULT_TALISMAN_CONFIG.minRarityTable, [1, 2, 3, 4, 4]);

    const expectedVMat = [10, 55, 300, 1600, 9000];
    const expectedMinRarity = [1, 2, 3, 4, 4];
    for (let tier = 0; tier < 5; tier += 1) {
      const quote = resolveTalismanDrawQuote({
        pattern: {
          pattern_id: "hoa_cau", name: "Hỏa Cầu Phù", element: "hoa", tier: 0, known: true, is_phu_bao: false,
          is_scaled: true, min_level: 0, max_tier: 4, is_combat_slottable: true,
        },
        tier,
        realmIndex: 4,
        config: DEFAULT_TALISMAN_CONFIG,
      });
      assert.equal(quote.vMatReq, expectedVMat[tier]);
      assert.equal(quote.minRarity, expectedMinRarity[tier]);
      assert.equal(quote.inkLt, null, "ink is never invented when the server sent none");
    }

    const matTotal = sumQualifyingTalismanMaterialsLt(
      [
        { kind: "material", template_id: "iron_ore", rarity: 1, qty: 2, value_lt: 4, bound: false, reserved: false, consigned: false, lost: false },
        { kind: "material", template_id: "linh_thach_khoang", rarity: 3, qty: 5, value_lt: 100, bound: false, reserved: false, consigned: false, lost: false },
        { kind: "material", template_id: "bound_jade", rarity: 2, qty: 1, value_lt: 50, bound: true, reserved: false, consigned: false, lost: false },
        { kind: "material", template_id: "reserved_ore", rarity: 2, qty: 1, value_lt: 50, bound: false, reserved: true, consigned: false, lost: false },
        { kind: "material", template_id: "consigned_ore", rarity: 2, qty: 1, value_lt: 50, bound: false, reserved: false, consigned: true, lost: false },
        { kind: "material", template_id: "lost_ore", rarity: 2, qty: 1, value_lt: 50, bound: false, reserved: false, consigned: false, lost: true },
        { kind: "herb", template_id: "spirit_grass", rarity: 2, qty: 1, value_lt: 50, bound: false, reserved: false, consigned: false, lost: false },
        { kind: "material", template_id: "junk_pebble", rarity: 0, qty: 10, value_lt: 5, bound: false, reserved: false, consigned: false, lost: false },
        { kind: "material", template_id: "fire_shard", rarity: 2, qty: 1, value_lt: 7.9, bound: false, reserved: false, consigned: false, lost: false },
      ],
      1,
    );
    assert.equal(matTotal, 65);
    assert.equal(
      sumQualifyingTalismanMaterialsLt(
        [
          { kind: "material", template_id: "iron_ore", rarity: 1, qty: 2, value_lt: 4, bound: false, reserved: false, consigned: false, lost: false },
          { kind: "material", template_id: "junk_pebble", rarity: 0, qty: 10, value_lt: 5, bound: false, reserved: false, consigned: false, lost: false },
          { kind: "material", template_id: "fire_shard", rarity: 2, qty: 1, value_lt: 7.9, bound: false, reserved: false, consigned: false, lost: false },
        ],
        2,
      ),
      7,
    );
    assert.equal(
      sumQualifyingTalismanMaterialsLt(
        [
          { kind: "material", template_id: "iron_ore", rarity: 1, qty: 2, value_lt: 4, bound: false, reserved: false, consigned: false, lost: false },
          { kind: "material", template_id: "junk_pebble", rarity: 0, qty: 10, value_lt: 5, bound: false, reserved: false, consigned: false, lost: false },
          { kind: "material", template_id: "fire_shard", rarity: 2, qty: 1, value_lt: 7.9, bound: false, reserved: false, consigned: false, lost: false },
        ],
        2,
        new Map([["junk_pebble", 2]]),
      ),
      57,
    );

    const routeSrc = readWin("talismans", "route.tsx");
    assert.match(routeSrc, /ownedQualifyingMatLt=\{ownedQualifyingMatLt\}/);
    assert.match(routeSrc, /inventoryItems=\{paginatedInv\.items\}/);
    assert.match(routeSrc, /playUiCue\("tab_switch"\);\s*clearStatus\(\);\s*setTab\(t\.id\);/);

    const drawSrc = readWin("talismans", "TalismanDrawCanvas.tsx");
    assert.match(drawSrc, /talisman-preview-mat-floor/);
    assert.match(drawSrc, /Materials Required/);
    assert.match(drawSrc, /disabled=\{busyCmd \|\| drawBlock !== null\}/);
    assert.match(readWin("talismans", "talisman_preview_logic.ts"), /Requires \$\{quote\.vMatReq\} LT in rarity >= \$\{quote\.minRarity\} materials/);

    const helperSrc = readWin("talismans", "talisman_helpers.ts");
    assert.match(helperSrc, /raw\.min_rarity/);
  });

  it("W22-WEB-P1-06: keeps all button tooltips off <button> onto non-disabled <span>/<article> wrappers", () => {
    const talFiles: ReadonlyArray<readonly [string, number]> = [
      ["talismans/route.tsx", 2],
      ["talismans/TalismanDrawCanvas.tsx", 3],
      ["talismans/TalismanArsenalTab.tsx", 2],
      ["talismans/TalismanSealControlBar.tsx", 1],
    ];
    let totalTips = 0;
    for (const [rel, expectedCount] of talFiles) {
      const src = readWin(...rel.split("/"));
      const buttonTags = src.match(/<button\b[\s\S]*?>/g) ?? [];
      for (const tag of buttonTags) {
        assert.equal(
          /createTooltipTriggerProps/.test(tag),
          false,
          `${rel} still spreads createTooltipTriggerProps directly on a <button>: ${tag.slice(0, 120)}`,
        );
      }
      const tipSpreads = src.match(/\{\.\.\.createTooltipTriggerProps\(/g) ?? [];
      assert.equal(tipSpreads.length, expectedCount, `${rel} expected ${expectedCount} wrapped tooltip spreads`);
      totalTips += tipSpreads.length;
    }
    assert.equal(totalTips, 8);
  });

  it("enforces static hygiene (strict LF, <= 600 LOC, zero unsafe casts, zero raw colors, zero three imports)", () => {
    const colorPattern = /#[0-9a-fA-F]{3,8}\b|\brgba?\s*\(|\bhsla?\s*\(/;
    const unsafeCastPattern = /\bas\s+any\b/;
    const threeImportPattern = /from\s+["']three["']/;
    for (const rel of OWNED_SRC_FILES) {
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
