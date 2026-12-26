/**
 * Wave 13 Sub-Lane `8C` P1 regression test (`RC608-P1-37`):
 * Removes `BARTER_BOOT_WIRE_SUPPORTED = false`, enables bidirectional Spirit-Stone boot
 * (`player_boot_lt`, `npc_boot_lt`), and deletes stale nullable narrowing overrides.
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
const BARTER_DIR = path.resolve(HERE, "../src/ui/windows/barter");

const {
  buildBarterCommitCommand,
  computeBarterBootCalc,
} = await import("../src/ui/windows/barter/barter_helpers.js");

describe("Wave 13 8C RC608-P1-37 barter Spirit-Stone boot", () => {
  it("enables player_boot_lt capped only by floor(playerBalance) (no artificial 30% cap)", () => {
    const calc = computeBarterBootCalc({
      giveSum: 80,
      takeSum: 100,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 500,
      bootDirection: "player",
      rawPlayerBoot: 20,
      rawNpcBoot: 0,
    });
    assert.equal(calc.maxPlayerBoot, 500);
    assert.equal(calc.playerBootLt, 20);
    assert.equal(calc.npcBootLt, 0);
    assert.equal(calc.effectiveGive, 100);
    assert.equal(calc.isAcceptable, true);

    const cmd = buildBarterCommitCommand({
      partnerId: "p7",
      giveIds: ["i1"],
      takeIds: ["i2"],
      playerBootLt: calc.playerBootLt,
      npcBootLt: calc.npcBootLt,
    });
    assert.deepEqual(cmd, {
      kind: "barter_commit",
      partner_id: "p7",
      give_item_ids: ["i1"],
      take_item_ids: ["i2"],
      player_boot_lt: 20,
      npc_boot_lt: 0,
    });
  });

  it("clamps player_boot_lt by balance and supports bidirectional npc_boot_lt when giveSum > takeSum", () => {
    const balClamped = computeBarterBootCalc({
      giveSum: 80,
      takeSum: 100,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 12.9,
      bootDirection: "player",
      rawPlayerBoot: 25,
      rawNpcBoot: 0,
    });
    assert.equal(balClamped.playerBootLt, 12);

    const askNpc = computeBarterBootCalc({
      giveSum: 120,
      takeSum: 100,
      giveCount: 1,
      takeCount: 1,
      playerBalance: 0,
      bootDirection: "npc",
      rawPlayerBoot: 10,
      rawNpcBoot: 20,
    });
    assert.equal(askNpc.playerBootLt, 0);
    assert.equal(askNpc.npcBootLt, 20);
    assert.equal(askNpc.effectiveTake, 120);
    assert.equal(askNpc.isAcceptable, true);

    const routeSrc = fs.readFileSync(path.join(BARTER_DIR, "route.tsx"), "utf8");
    assert.ok(!routeSrc.includes("BARTER_BOOT_WIRE_SUPPORTED"));
    assert.ok(!routeSrc.includes("partner_age?:"));
    assert.ok(!routeSrc.includes("partner_realm_index?:"));
    // Boot direction controls live in the split-out partner panel, wired by the route.
    assert.ok(routeSrc.includes("<BarterPartnerPanel"));
    assert.ok(routeSrc.includes("onSelectBootDir={"));
    const panelSrc = fs.readFileSync(path.join(BARTER_DIR, "barter_partner_panel.tsx"), "utf8");
    assert.ok(panelSrc.includes('data-testid="btn-barter-boot-dir-npc"'));
    assert.ok(panelSrc.includes('onSelectBootDir("npc")'));
  });
});
