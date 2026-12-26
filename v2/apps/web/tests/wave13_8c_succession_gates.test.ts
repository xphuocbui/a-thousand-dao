/**
 * Wave 13 Sub-Lane `8C` P1 regression test (`RC608-P1-40`):
 * `doesModeBlockContinue` blocks `"one_life"` AND `"sandbox"` (allowing only `"continue"`),
 * and `succession/route.tsx` trusts authoritative `data.can_retire_peacefully` and `playthrough_mode`.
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
const SUCC_DIR = path.resolve(HERE, "../src/ui/windows/succession");

const { doesModeBlockContinue } = await import("../src/ui/windows/succession/succession_logic.js");

describe("Wave 13 8C RC608-P1-40 succession mode gates", () => {
  it("blocks succeed_life on one_life and sandbox, allowing only continue", () => {
    assert.equal(doesModeBlockContinue("one_life"), true);
    assert.equal(doesModeBlockContinue("sandbox"), true);
    assert.equal(doesModeBlockContinue("continue"), false);
    assert.equal(doesModeBlockContinue(""), false);
    assert.equal(doesModeBlockContinue(null), false);
  });

  it("guides sandbox players to Finalize Sandbox Death / Detach to Observer and trusts server gates", () => {
    const barSrc = fs.readFileSync(path.join(SUCC_DIR, "SuccessionActionBar.tsx"), "utf8");
    const routeSrc = fs.readFileSync(path.join(SUCC_DIR, "route.tsx"), "utf8");
    assert.ok(barSrc.includes("Finalize Sandbox Death"));
    assert.ok(barSrc.includes("Detach to Observer"));
    assert.ok(!routeSrc.includes("playthrough_mode?:"));
    assert.ok(routeSrc.includes("data.can_retire_peacefully"));
    assert.ok(routeSrc.includes("playthroughMode={data.playthrough_mode}"));
  });
});
