/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-24`, `RC608-P2-26`):
 * Phù Bảo sealing filters eligible combat talismans, passes `item_id` on `multi_begin`,
 * routes active seal cancel to `talisman_op: "cancel_sealing_job"`, and locks
 * 1-based `RefiningRecipeDto.tier` (`1..=5` -> `T1..T5`).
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
const REF_DIR = path.resolve(HERE, "../src/ui/windows/refining");

const {
  buildRefiningMultiCommand,
  filterSealableCombatTalismans,
  formatRefiningRecipeTier,
} = await import("../src/ui/windows/refining/refining_logic.js");

describe("Wave 13 8B RC608-P1-24 Refining Phù Bảo sealing & tier lock", () => {
  it("filters only non-Phù-Bảo, unreserved, unconsigned, combat talismans with charges > 0", () => {
    const list = [
      { item_id: "t1", is_phu_bao: false, reserved: false, consigned: false, charges: 3, qty: 1, use_kind: "combat_art" },
      { item_id: "t2", is_phu_bao: true, reserved: false, consigned: false, charges: 3, qty: 1, use_kind: "combat_art" },
      { item_id: "t3", is_phu_bao: false, reserved: true, consigned: false, charges: 3, qty: 1, use_kind: "combat_art" },
      { item_id: "t4", is_phu_bao: false, reserved: false, consigned: true, charges: 3, qty: 1, use_kind: "combat_art" },
      { item_id: "t5", is_phu_bao: false, reserved: false, consigned: false, charges: 0, qty: 1, use_kind: "combat_art" },
      { item_id: "t6", is_phu_bao: false, reserved: false, consigned: false, charges: 2, qty: 1, use_kind: "utility" },
    ];
    const sealable = filterSealableCombatTalismans(list as never);
    assert.deepEqual(
      sealable.map((x) => x.item_id),
      ["t1"],
    );
  });

  it("passes item_id on multi_begin and routes multi_end on active seal job to cancel_sealing_job", () => {
    const begin = buildRefiningMultiCommand({
      op: "multi_begin",
      activeJob: null,
      jobKind: "seal_phu_bao",
      selectedTalismanId: "tal_99",
      selectedTier: 3,
      selectedMaterials: ["mat_1"],
    });
    assert.equal(begin.kind, "refining_op");
    if (begin.kind === "refining_op") {
      assert.equal(begin.item_id, "tal_99");
      assert.equal(begin.tier, 3);
    }

    const cancel = buildRefiningMultiCommand({
      op: "multi_end",
      activeJob: "seal_phu_bao",
      jobKind: "seal_phu_bao",
      selectedTalismanId: "tal_99",
      selectedTier: 3,
      selectedMaterials: [],
    });
    assert.equal(cancel.kind, "talisman_op");
    if (cancel.kind === "talisman_op") {
      assert.equal(cancel.op, "cancel_sealing_job");
    }
  });

  it("locks 1-based RefiningRecipeDto.tier (1..=5 -> T1..T5) without +1 offset (RC608-P2-26)", () => {
    assert.equal(formatRefiningRecipeTier(1), "T1");
    assert.equal(formatRefiningRecipeTier(5), "T5");
    const recTabSrc = fs.readFileSync(path.join(REF_DIR, "RefiningRecipesTab.tsx"), "utf8");
    const itemsTabSrc = fs.readFileSync(path.join(REF_DIR, "RefiningItemsTab.tsx"), "utf8");
    assert.ok(!recTabSrc.includes("rec.tier + 1"));
    assert.ok(!itemsTabSrc.includes("RefiningItemExt"));
  });
});
