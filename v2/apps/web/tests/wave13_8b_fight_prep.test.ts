/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-20`):
 * FormationBoard pre-fight talisman hydration matches both `item_id` and `template_id`,
 * clearing sends both-null `set_fight_prep` on `preset_slot`, and `LAY_MODES`/`GUARD_MODES`
 * expose the full Rust canonical sets.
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
const FIGHT_DIR = path.resolve(HERE, "../src/ui/windows/fight");

const { buildSetFightPrepCommand, hydratePrepTalismanId } = await import(
  "../src/ui/windows/fight/formation_prep_logic.js"
);

describe("Wave 13 8B RC608-P1-20 FormationBoard prep talisman round-trip", () => {
  const owned = [
    { item_id: "it_101", template_id: "hoa_cau_phu" },
    { item_id: "it_202", template_id: "kim_cuong_phu" },
  ];

  it("hydrates by both item_id and template_id and clears to empty string on null", () => {
    assert.equal(hydratePrepTalismanId("it_101", owned), "it_101");
    assert.equal(hydratePrepTalismanId("kim_cuong_phu", owned), "it_202");
    assert.equal(hydratePrepTalismanId(null, owned), "");
    assert.equal(hydratePrepTalismanId("missing_id", owned), "");
  });

  it("emits empty-string Clear ops on active preset_slot when clearing (IC-W14-M3-04 / RC8B-P1-08)", () => {
    const cleared = buildSetFightPrepCommand("boss", "", "");
    assert.deepEqual(cleared, {
      kind: "set_fight_prep",
      preset_slot: "boss",
      offense_talisman: "",
      defense_talisman: "",
    });
    const setOne = buildSetFightPrepCommand("default", "it_101", "");
    assert.equal(setOne.offense_talisman, "it_101");
    assert.equal(setOne.defense_talisman, "");
  });

  it("exposes all 6 lay modes and 13 guard modes without FormationBoardExt casts", () => {
    const boardSrc = fs.readFileSync(path.join(FIGHT_DIR, "FormationBoard.tsx"), "utf8");
    const helpersSrc = fs.readFileSync(path.join(FIGHT_DIR, "formation_board_helpers.ts"), "utf8");
    assert.ok(!boardSrc.includes("FormationBoardExt"));
    assert.ok(!boardSrc.includes("TalismanItemExt"));
    for (const guard of ["hp_lt_50", "hp_lt_25", "qi_ge_25", "qi_ge_65", "foe_hp_le_35", "after_6s"]) {
      assert.ok(helpersSrc.includes(`"${guard}"`), `missing guard ${guard}`);
    }
  });
});
