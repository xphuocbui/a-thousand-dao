/**
 * Wave 13 Sub-Lane `8C` P1 regression test (`RC608-P1-34`):
 * `MarketDetailPane` consumes `maxBuyQty` / `baseValueLt`, avoids `"Need 0 more"`,
 * and removes the inaccurate Formula G buy-curve note.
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

const { evaluateMarketDetailBuy, evaluateMarketSellLiquidity } = await import("../src/ui/windows/market/market_logic.js");

describe("Wave 13 8C RC608-P1-34 market detail buy evaluation", () => {
  it("enables Buy when maxBuyQty === 1 even if raw stock is low or fractional", () => {
    const res = evaluateMarketDetailBuy(
      { source: "bulk", stock: 1, priceLt: 12, maxBuyQty: 1 },
      100,
      1,
    );
    assert.equal(res.outOfStock, false);
    assert.equal(res.canAfford, true);
    assert.equal(res.maxStock, 1);
  });

  it("reports outOfStock when maxBuyQty === 0 with ample balance (never 'Need 0 more')", () => {
    const res = evaluateMarketDetailBuy(
      { source: "bulk", stock: 500, priceLt: 10, maxBuyQty: 0 },
      5000,
      1,
    );
    assert.equal(res.outOfStock, true);
    assert.equal(res.canAfford, false);
    assert.equal(res.deficit, 0);
    assert.equal(res.refusalReason, "out_of_stock");

    // W5B-T042-01: player Buys PAY LT INTO the merchant pool so low pool balance NEVER blocks a Buy.
    const buyWithLowPool = evaluateMarketDetailBuy(
      { source: "bulk", stock: 500, priceLt: 100, maxBuyQty: 5 },
      5000,
      1,
      50,
    );
    assert.equal(buyWithLowPool.refusalReason, null);
    assert.equal(buyWithLowPool.canAfford, true);

    // Merchant pool liquidity guard applies strictly to Sells/Pawns/Collector payouts.
    const sellPoolShort = evaluateMarketSellLiquidity(100, 50);
    assert.equal(sellPoolShort.blocked, true);
    assert.equal(sellPoolShort.shortfallLt, 50);

    const stonesShort = evaluateMarketDetailBuy(
      { source: "bulk", stock: 500, priceLt: 100, maxBuyQty: 5 },
      30,
      1,
      5000,
    );
    assert.equal(stonesShort.refusalReason, "insufficient_stones");
    assert.equal(stonesShort.deficit, 70);

    const detailSrc = fs.readFileSync(path.join(MARKET_DIR, "MarketDetailPane.tsx"), "utf8");
    const sellDetailSrc = fs.readFileSync(path.join(MARKET_DIR, "MarketSellDetailPane.tsx"), "utf8");
    assert.equal(detailSrc.includes("Out of stock / insufficient pool"), false, "must never blend refusal reasons");
    assert.ok(detailSrc.includes('"Out of stock"'));
    assert.ok(detailSrc.includes("more LT"));
    assert.ok(sellDetailSrc.includes("market-sell-pool-shortfall"), "sell detail pane enforces merchant liquidity guard");
    assert.ok(!detailSrc.includes("market-bulk-curve-note"), "inaccurate buy curve note must be removed");
  });
});
