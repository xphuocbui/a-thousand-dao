/**
 * Wave 13 Sub-Lane `8C` P1 regression test (`RC608-P1-33`):
 * Cargo weight matches Rust `item_weight_unit` (`0` storage/planted, `1` all others)
 * and guards `cargoVerified` against `cargo_capacity === 0`.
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
const MARKET_DIR = path.resolve(HERE, "../src/ui/windows/market");

const {
  computeCargoCapacity,
  computeCarryWeight,
} = await import("../src/ui/windows/market/market_logic.js");

function makeItem(kind: string, qty: number, overrides: Record<string, unknown> = {}) {
  return {
    id: `i_${kind}`,
    name: kind,
    kind,
    template_id: null,
    element: null,
    grade: 1,
    rarity: 1,
    qty,
    value_lt: 10,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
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
    ...overrides,
  };
}

describe("Wave 13 8C RC608-P1-33 market cargo weight", () => {
  it("assigns 0 wt to storage/planted items and 1 wt per unit to herbs/pills/materials/artifacts", () => {
    const items = [
      makeItem("storage", 1, { rarity: 2 }),
      makeItem("herb", 4, { planted: true }),
      makeItem("herb", 3),
      makeItem("pill", 2),
      makeItem("material", 5),
      makeItem("artifact", 1),
    ];
    assert.equal(computeCarryWeight(items), 11);
    assert.equal(computeCargoCapacity(items), 400);
  });

  it("sets bulk unitWeight to 1 (0 for storage) and guards cargoVerified on cargo_capacity > 0", () => {
    const helpersSrc = fs.readFileSync(path.join(MARKET_DIR, "market_helpers.ts"), "utf8");
    const routeSrc = fs.readFileSync(path.join(MARKET_DIR, "route.tsx"), "utf8");
    assert.ok(helpersSrc.includes("? 0 : 1,"));
    assert.ok(!helpersSrc.includes("unitWeight: 0.5"));
    assert.ok(routeSrc.includes("data.cargo_capacity > 0"));
  });
});
