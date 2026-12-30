/**
 * Wave 13 Sub-Lane `8C` P1 regression test (`RC608-P1-35`):
 * Tier-2 Pavilion Pawn (`0.55x` `pawn_item`) and Phù Bảo Private Collector (`0.60x` `Math.floor`)
 * exposed directly in `MarketSellTab` at all standard markets.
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
  PAWN_APPRAISAL_RATE,
  PHU_BAO_COLLECTOR_RATE,
  computeMarketFloorQuote,
  isItemMarketLocked,
  isPhuBaoItem,
  isTier2PawnableItem,
} = await import("../src/ui/windows/market/market_logic.js");

function makeItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "i1",
    name: "Azure Sword",
    kind: "artifact",
    template_id: null,
    element: null,
    grade: 2,
    rarity: 2,
    qty: 1,
    value_lt: 201,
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

describe("Wave 13 8C RC608-P1-35 pawn & Phù Bảo collector", () => {
  it("detects Tier-2 pawnable items via authoritative is_non_fungible and quotes 0.55x floored", () => {
    assert.equal(isTier2PawnableItem(makeItem({ kind: "artifact", grade: 2, is_non_fungible: true })), true);
    assert.equal(isTier2PawnableItem(makeItem({ kind: "cong_phap", grade: 1, is_non_fungible: true })), true);
    assert.equal(isTier2PawnableItem(makeItem({ kind: "diagram", grade: 1, is_non_fungible: true })), true);
    assert.equal(isTier2PawnableItem(makeItem({ kind: "herb", grade: 1, qty: 5, is_non_fungible: false })), false);
    // Locked Tier-2 items stay in the Pawn view with the button disabled (`RC15-8C-P1-01`).
    const reserved = makeItem({ kind: "artifact", grade: 2, is_non_fungible: true, reserved: true });
    assert.equal(isTier2PawnableItem(reserved), true);
    assert.equal(isItemMarketLocked(reserved), true);
    const sellSrc =
      fs.readFileSync(path.join(MARKET_DIR, "MarketSellTab.tsx"), "utf8") +
      "\n" +
      fs.readFileSync(path.join(MARKET_DIR, "MarketSellDetailPane.tsx"), "utf8");
    assert.match(sellSrc, /disabled=\{busy \|\| activeLocked \|\| sellLiquidityBlocked\}\s+data-testid="btn-market-pawn-selected"/);
    // 201 * 0.55 = 110.55 -> 110.
    assert.equal(computeMarketFloorQuote(201, PAWN_APPRAISAL_RATE), 110);
  });

  it("exposes Phù Bảo Private Collector (0.60x floor) directly in MarketSellTab", () => {
    assert.equal(isPhuBaoItem(makeItem({ kind: "talisman", is_phu_bao: true })), true);
    assert.equal(isPhuBaoItem(makeItem({ kind: "talisman_pattern", name: "Hỏa Phù Bảo", is_phu_bao: false })), false);
    assert.equal(isPhuBaoItem(makeItem({ kind: "talisman", name: "Normal Shield", is_phu_bao: false })), false);
    // 101 * 0.60 = 60.6 -> 60.
    assert.equal(computeMarketFloorQuote(101, PHU_BAO_COLLECTOR_RATE), 60);

    const sellSrc =
      fs.readFileSync(path.join(MARKET_DIR, "MarketSellTab.tsx"), "utf8") +
      "\n" +
      fs.readFileSync(path.join(MARKET_DIR, "MarketSellDetailPane.tsx"), "utf8");
    const routeSrc = fs.readFileSync(path.join(MARKET_DIR, "route.tsx"), "utf8");
    assert.ok(sellSrc.includes("btn-market-pawn-selected"));
    assert.ok(sellSrc.includes("market-sell-collector-section"));
    assert.ok(sellSrc.includes("market-sell-curve-note"));
    assert.ok(routeSrc.includes('kind: "pawn_item"'));
    assert.ok(routeSrc.includes('op: "sell_phu_bao_collector"'));
  });
});
