/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-25`, `RC608-P2-25`, `RC608-P2-26`):
 * Slotted talisman guard & unslot commands preserve real `slot_index`, tier formatting
 * uses 0-based `0..=4 -> T1..T5`, `GUARD_OPTIONS` covers all 13 canonical Rust rules,
 * and `VALID_UTILITY_CONTEXTS` includes `"evade"` & `"conceal"`.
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
const TAL_DIR = path.resolve(HERE, "../src/ui/windows/talismans");

const {
  GUARD_OPTIONS,
  VALID_UTILITY_CONTEXTS,
  buildTalismanGuardCommand,
  buildUnslotTalismanCommand,
  formatTalismanTierLabel,
} = await import("../src/ui/windows/talismans/talisman_logic.js");

describe("Wave 13 8B RC608-P1-25 Talismans unslot, slot_index, guards & tier", () => {
  it("preserves real slot_index on set_talisman_guard and unslot_talisman", () => {
    const tal = { item_id: "tal_slot2", slot_index: 2 };
    const guardCmd = buildTalismanGuardCommand(tal, "foe_hp_le_35");
    assert.deepEqual(guardCmd, {
      kind: "talisman_op",
      op: "set_talisman_guard",
      pattern_id: "foe_hp_le_35",
      item_id: "tal_slot2",
      slot_index: 2,
      flag: null,
    });

    const unslotCmd = buildUnslotTalismanCommand(tal);
    assert.deepEqual(unslotCmd, {
      kind: "talisman_op",
      op: "unslot_talisman",
      pattern_id: null,
      item_id: "tal_slot2",
      slot_index: 2,
      flag: null,
    });
  });

  it("formats 0-based Talisman tier 0..=4 as T1..T5", () => {
    assert.equal(formatTalismanTierLabel(0), "T1");
    assert.equal(formatTalismanTierLabel(4), "T5");
  });

  it("exposes all 13 canonical Rust guard options and 5 utility contexts including evade/conceal", () => {
    assert.equal(GUARD_OPTIONS.length, 13);
    for (const g of [
      "auto", "always", "hp_le_50", "hp_le_30", "hp_lt_50", "hp_lt_25",
      "qi_ge_25", "qi_ge_40", "qi_ge_65", "foe_hp_le_35", "cleanse_any", "after_6s", "manual",
    ]) {
      assert.ok((GUARD_OPTIONS as readonly string[]).includes(g), `missing guard ${g}`);
    }
    assert.ok((VALID_UTILITY_CONTEXTS as readonly string[]).includes("evade"));
    assert.ok((VALID_UTILITY_CONTEXTS as readonly string[]).includes("conceal"));
    const arsenalSrc = fs.readFileSync(path.join(TAL_DIR, "TalismanArsenalTab.tsx"), "utf8");
    const sealBarSrc = fs.readFileSync(path.join(TAL_DIR, "TalismanSealControlBar.tsx"), "utf8");
    const routeSrc = fs.readFileSync(path.join(TAL_DIR, "route.tsx"), "utf8");
    assert.ok(!arsenalSrc.includes("TalismanItemExt"));
    assert.ok(routeSrc.includes("talismans-seal-source-select") || arsenalSrc.includes("talismans-seal-source-select") || sealBarSrc.includes("talismans-seal-source-select"));
  });
});
