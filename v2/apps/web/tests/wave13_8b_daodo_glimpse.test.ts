/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-19`):
 * Story-event pending Way glimpses resolve cleanly even when `glimpse_offers` is empty,
 * prevent duplicate glimpses while pending, and sync `pendingGlimpseLocal` on non-glimpse reload.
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
const DAO_DIR = path.resolve(HERE, "../src/ui/windows/dao_do");

const { resolvePendingGlimpseOffers } = await import("../src/ui/windows/dao_do/dao_logic.js");

describe("Wave 13 8B RC608-P1-19 Dao Do story-event pending Way glimpse", () => {
  it("synthesizes a pending unlock offer from pending_glimpse_way_id when glimpse_offers is empty", () => {
    const offers = resolvePendingGlimpseOffers(
      {
        glimpse_offers: [],
        has_pending_glimpse: true,
        pending_glimpse_way_id: "kiem_dao",
      },
      [
        {
          id: "kiem_dao",
          name: "Sword Dao",
          category: "arms",
          summary: "Edge of the sword.",
        },
      ],
    );
    assert.equal(offers.length, 1);
    assert.equal(offers[0]?.way_id, "kiem_dao");
    assert.equal(offers[0]?.name, "Sword Dao");
    assert.equal(offers[0]?.source, "story_event");
  });

  it("preserves explicit glimpse_offers verbatim when populated", () => {
    const raw = [
      {
        slot_index: 1,
        way_id: "hoa_dao",
        name: "Flame Dao",
        category: "arts",
        source: "sect_signature",
        summary: "Fire",
      },
    ];
    const offers = resolvePendingGlimpseOffers(
      {
        glimpse_offers: raw,
        has_pending_glimpse: true,
        pending_glimpse_way_id: "kiem_dao",
      },
      [],
    );
    assert.deepEqual(offers, raw);
  });

  it("wires WayPanel pending lock, unowned node apply guard, and DaoDoScreen local sync", () => {
    const wayPanelSrc = fs.readFileSync(path.join(DAO_DIR, "WayPanel.tsx"), "utf8");
    const screenSrc = fs.readFileSync(path.join(DAO_DIR, "DaoDoScreen.tsx"), "utf8");
    assert.ok(wayPanelSrc.includes("resolvePendingGlimpseOffers"));
    assert.ok(wayPanelSrc.includes("hasPendingGlimpse"));
    assert.ok(wayPanelSrc.includes("unlockedSet.has(activeWay.way_id)"));
    assert.ok(screenSrc.includes("setPendingGlimpseLocal(nextPending)"));
  });
});
