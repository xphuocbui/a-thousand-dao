/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-27`, `RC608-P2-28`):
 * - Bound `dao_slip` with `attuned_way_id` dispatches `target_id: null` (no 301-Way picker).
 * - Retired `dao_an` classifies as `"retired_relic"` with `useDisabled: true`.
 * - Element-target treasures filter strictly to owned spiritual root elements.
 * - `canDiscardBoundArtifact` is artifact-only and `canPawnInventoryItem` blocks reserved/consigned.
 * - `computeInventoryExtraOffsets` paginates inventories past 200 items.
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
const INV_DIR = path.resolve(HERE, "../src/ui/windows/inventory");

const {
  canDiscardBoundArtifact,
  canPawnInventoryItem,
  computeInventoryExtraOffsets,
  resolveTreasureUseSpec,
} = await import("../src/ui/windows/inventory/inventory_logic.js");

describe("Wave 13 8B RC608-P1-27 Inventory treasures, guards & pagination", () => {
  it("handles attuned dao_slip with target_id: null and retired dao_an as disabled", () => {
    const attuned = resolveTreasureUseSpec(
      { id: "it_1", template_id: "dao_slip", attuned_way_id: "kiem_dao" },
      "",
    );
    assert.equal(attuned.useTargetKind, "way");
    assert.equal(attuned.attunedWayId, "kiem_dao");
    assert.equal(attuned.effectiveTarget, null);
    assert.equal(attuned.useDisabled, false);

    const unattuned = resolveTreasureUseSpec(
      { id: "it_2", template_id: "dao_glimpse_slip", attuned_way_id: null },
      "",
    );
    // Unattuned slips need no picker: Rust draws the Way itself (`RC15-8B-P1-06`).
    assert.equal(unattuned.attunedWayId, null);
    assert.equal(unattuned.useTargetKind, null);
    assert.equal(unattuned.effectiveTarget, null);
    assert.equal(unattuned.useDisabled, false);

    const retired = resolveTreasureUseSpec(
      { id: "it_3", template_id: "dao_an", attuned_way_id: null },
      "kiem_dao",
    );
    assert.equal(retired.useTargetKind, "retired_relic");
    assert.equal(retired.useDisabled, true);
  });

  it("filters linh_can_qua to missing roots, ngu_sac_linh_lo to owned roots, and enforces discard/pawn guards", () => {
    const missingSpec = resolveTreasureUseSpec(
      { id: "it_4", template_id: "linh_can_qua", attuned_way_id: null },
      "thuy",
      ["kim", "hoa"],
    );
    assert.deepEqual(
      missingSpec.allowedElements.map((e) => e.id),
      ["moc", "thuy", "tho"],
    );
    assert.equal(missingSpec.effectiveTarget, "thuy");

    const ownedSpec = resolveTreasureUseSpec(
      { id: "it_5", template_id: "ngu_sac_linh_lo", attuned_way_id: null },
      "thuy",
      ["kim", "hoa"],
    );
    assert.deepEqual(
      ownedSpec.allowedElements.map((e) => e.id),
      ["kim", "hoa"],
    );
    assert.equal(ownedSpec.effectiveTarget, "kim");

    assert.equal(canDiscardBoundArtifact({ bound: true, kind: "artifact" }), true);
    assert.equal(canDiscardBoundArtifact({ bound: true, kind: "pill" }), false);
    assert.equal(canDiscardBoundArtifact({ bound: false, kind: "artifact" }), false);

    assert.equal(canPawnInventoryItem({ equipped: false, bound: false, reserved: false, consigned: false }), true);
    assert.equal(canPawnInventoryItem({ equipped: false, bound: false, reserved: true, consigned: false }), false);
    assert.equal(canPawnInventoryItem({ equipped: false, bound: false, reserved: false, consigned: true }), false);
  });

  it("paginates inventory offsets past 200 items and deletes dead ItemCardExt", () => {
    assert.deepEqual(computeInventoryExtraOffsets(150, 200), []);
    assert.deepEqual(computeInventoryExtraOffsets(520, 200), [200, 400]);
    const helpersSrc = fs.readFileSync(path.join(INV_DIR, "inventory_helpers.ts"), "utf8");
    const detailSrc =
      fs.readFileSync(path.join(INV_DIR, "InventoryDetailPane.tsx"), "utf8") +
      fs.readFileSync(path.join(INV_DIR, "InventoryDetailVerbs.tsx"), "utf8");
    assert.ok(!helpersSrc.includes("ItemCardExt"));
    assert.ok(detailSrc.includes("notice-retired-relic"));
  });
});
