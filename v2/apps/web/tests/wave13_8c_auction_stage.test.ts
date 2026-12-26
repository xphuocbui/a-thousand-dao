/**
 * Wave 13 Sub-Lane `8C` P1 regression test (`RC608-P1-36`):
 * Global Claim Box sends `auction_id: null`, per-auction `bidDrafts` isolation,
 * counter-bid default refresh, and stable row keys without `:${idx}`.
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
const AUCTION_DIR = path.resolve(HERE, "../src/ui/windows/auction");

const {
  auctionBidDraftKey,
  auctionLotRowKey,
  buildAuctionClaimBoxCommand,
  computeAuctionDefaultBid,
} = await import("../src/ui/windows/auction/auction_logic.js");

describe("Wave 13 8C RC608-P1-36 auction claim box & live stage", () => {
  it("builds global Claim Box command with auction_id: null", () => {
    assert.deepEqual(buildAuctionClaimBoxCommand(), {
      kind: "collect_claim_box",
      auction_id: null,
    });
  });

  it("isolates bidDrafts keys per auction session and keeps stable row keys without array index", () => {
    assert.notEqual(auctionBidDraftKey("auc_1", "lot_1"), auctionBidDraftKey("auc_2", "lot_1"));
    const lotA = { lot_id: "lot_1", item_id: "i10" };
    const lotB = { lot_id: "lot_2", item_id: "i20" };
    assert.equal(auctionLotRowKey("auc_1", lotB), "auc_1:lot_2:i20");
    assert.notEqual(auctionLotRowKey("auc_1", lotA), auctionLotRowKey("auc_1", lotB));
  });

  it("computes raised defaultBid on NPC counter-bids and wires draft clearing & spotlight reset", () => {
    assert.equal(computeAuctionDefaultBid({ reserve_lt: 100, current_bid_lt: 0 }), 100);
    assert.equal(computeAuctionDefaultBid({ reserve_lt: 100, current_bid_lt: 200 }), 210);
    assert.equal(computeAuctionDefaultBid({ reserve_lt: 100, current_bid_lt: 1000 }), 1050);

    const stageSrc = fs.readFileSync(path.join(AUCTION_DIR, "AuctionLiveStage.tsx"), "utf8");
    const routeSrc = fs.readFileSync(path.join(AUCTION_DIR, "route.tsx"), "utf8");
    assert.ok(stageSrc.includes("onClearBidDraft?.(draftKey)"));
    assert.ok(stageSrc.includes("buildAuctionLotCompositeId"));
    assert.ok(routeSrc.includes("buildAuctionClaimBoxCommand()"));
    assert.ok(routeSrc.includes('setSpotlightLotId("")'));
  });
});
