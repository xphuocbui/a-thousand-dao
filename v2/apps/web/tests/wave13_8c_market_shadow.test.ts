/**
 * Wave 13 Sub-Lane `8C` P0 regression test (`RC608-P0-05`):
 * Black Market Shadow Desk gating, fungible fence exclusion, and `Math.floor` quotes.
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
  computeMarketFloorQuote,
  isEligibleFenceItem,
  isMarketShadowDeskActive,
} = await import("../src/ui/windows/market/market_logic.js");

function makeItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "i1",
    name: "Test Item",
    kind: "artifact",
    template_id: null,
    element: null,
    grade: 2,
    rarity: 2,
    qty: 1,
    value_lt: 101,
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

describe("Wave 13 8C RC608-P0-05 market shadow desk", () => {
  it("gates Shadow Desk strictly on viewed market DTO and positive fence mult", () => {
    assert.equal(isMarketShadowDeskActive({ has_shadow_desk: true, shadow_fence_mult: 0.72 }), true);
    assert.equal(isMarketShadowDeskActive({ has_shadow_desk: false, shadow_fence_mult: 0.75 }), false);
    assert.equal(isMarketShadowDeskActive({ has_shadow_desk: true, shadow_fence_mult: 0 }), false);
    assert.equal(isMarketShadowDeskActive(null), false);

    // Ensure `market/route.tsx` no longer falls back to `playerLocationId` or `BLACK_MARKET_HUBS`.
    const routeSrc = fs.readFileSync(path.join(MARKET_DIR, "route.tsx"), "utf8");
    assert.ok(!routeSrc.includes("BLACK_MARKET_HUBS"), "must not fall back to playerLocationId hub table");
    assert.ok(routeSrc.includes("isMarketShadowDeskActive(data)"));
  });

  it("excludes fungible/ineligible items while admitting Rust-flagged fence_eligible items", () => {
    assert.equal(isEligibleFenceItem(makeItem({ kind: "herb", grade: 3, rarity: 3, fence_eligible: false })), false);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "ore", grade: 2, rarity: 2, fence_eligible: false })), false);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "material", grade: 2, rarity: 2, fence_eligible: false })), false);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "pill", grade: 3, rarity: 3, fence_eligible: false })), false);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "talisman", is_phu_bao: false, fence_eligible: false })), false);

    assert.equal(isEligibleFenceItem(makeItem({ kind: "artifact", grade: 2, fence_eligible: true })), true);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "talisman", is_phu_bao: true, fence_eligible: true })), true);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "herb", fence_eligible: true })), true);
    assert.equal(isEligibleFenceItem(makeItem({ kind: "artifact", grade: 3, fence_eligible: true, bound: true })), false);
  });

  it("uses Math.max(1, Math.floor(...)) for fence and collector quotes", () => {
    // 101 * 0.72 = 72.72 -> 72 (not 73 from Math.round).
    assert.equal(computeMarketFloorQuote(101, 0.72), 72);
    // 99 * 0.60 = 59.4 -> 59; 101 * 0.60 = 60.6 -> 60 (not 61).
    assert.equal(computeMarketFloorQuote(99, 0.6), 59);
    assert.equal(computeMarketFloorQuote(101, 0.6), 60);
    assert.equal(computeMarketFloorQuote(1, 0.6), 1);

    const tabSrc = fs.readFileSync(path.join(MARKET_DIR, "MarketShadowDeskTab.tsx"), "utf8");
    assert.ok(!tabSrc.includes("Math.round("), "Shadow Desk must never use Math.round for quotes");
  });
});
