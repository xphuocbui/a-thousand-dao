/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-30`):
 * Arena benchmark classifies `win_code: "flight"` separately from losses
 * and triggers shared session revision notification on completion/error.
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

const { classifyBenchmarkWinCode, runLiveDaoBenchmark } = await import(
  "../src/ui/windows/dao_do/dao_logic.js"
);

describe("Wave 13 8B RC608-P1-30 Dao Do arena benchmark flight & revision sync", () => {
  it("classifies flight/flee/escape separately from losses", () => {
    assert.equal(classifyBenchmarkWinCode("A"), "win");
    assert.equal(classifyBenchmarkWinCode("flight"), "flight");
    assert.equal(classifyBenchmarkWinCode("flee"), "flight");
    assert.equal(classifyBenchmarkWinCode("escape"), "flight");
    assert.equal(classifyBenchmarkWinCode("draw"), "draw");
    assert.equal(classifyBenchmarkWinCode("B"), "loss");
  });

  it("tallies flights in flights bucket instead of losses and notifies shared revision", async () => {
    const codes = ["A", "flight", "draw", "B"];
    let idx = 0;
    let notified = 0;
    const fakeClient = {
      async post() {
        const win_code = codes[idx++] ?? "draw";
        return {
          ok: true as const,
          payloadJson: JSON.stringify({
            kind: "fight_playback",
            win_code,
            duration_ms: 8000,
            log_rows: [],
            missed_casts: [],
          }),
        };
      },
    };
    const res = await runLiveDaoBenchmark(
      fakeClient as never,
      4,
      () => undefined,
      () => false,
      ["p2"],
      "en",
      () => {
        notified += 1;
      },
    );
    assert.equal(res.ok, true);
    assert.equal(res.overall?.wins, 1);
    assert.equal(res.overall?.flights, 1);
    assert.equal(res.overall?.draws, 1);
    assert.equal(res.overall?.losses, 1);
    assert.equal(res.overall?.flightPct, 25);
    assert.equal(notified, 1);
  });

  it("wires notifySharedRevision in DaoDoSeedsBenchmarkPanel", () => {
    const panelSrc = fs.readFileSync(path.join(DAO_DIR, "DaoDoSeedsBenchmarkPanel.tsx"), "utf8");
    assert.ok(panelSrc.includes("notifySharedRevision"));
  });
});
