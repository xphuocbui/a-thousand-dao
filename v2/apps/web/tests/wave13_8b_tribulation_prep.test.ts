/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-32`, `RC608-P2-22`, `RC608-P2-31`):
 * - `resolvePhaCanhCount` prefers authoritative `pha_canh_count`, fallback sums stack `qty`
 *   excluding Phù Bảo / reserved / consigned / non-`pha_canh`.
 * - `canUseTribulationTalisman` returns `false` on bare attempts (0 breakthrough pills).
 * - `combineReducedMotion` ORs OS `prefers-reduced-motion` with `settings.reduced_motion`.
 * - Tribulation banner claim button renders `activeRewardObj.title`.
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
const TRIB_DIR = path.resolve(HERE, "../src/ui/windows/tribulation");

const { canUseTribulationTalisman, resolvePhaCanhCount } = await import(
  "../src/ui/windows/tribulation/tribulation_logic.js"
);
const { combineReducedMotion } = await import("../src/ui/windows/fight/reduced_motion.js");

describe("Wave 13 8B RC608-P1-32 Tribulation prep & OS reduced-motion OR", () => {
  it("uses authoritative pha_canh_count and fallback sums eligible stack qty", () => {
    assert.equal(resolvePhaCanhCount({ pha_canh_count: 5 }, []), 5);

    const fallback = resolvePhaCanhCount(null, [
      { template_id: "pha_canh", is_phu_bao: false, reserved: false, consigned: false, charges: 1, qty: 3 },
      { template_id: "pha_canh", is_phu_bao: true, reserved: false, consigned: false, charges: 1, qty: 2 },
      { template_id: "pha_canh", is_phu_bao: false, reserved: true, consigned: false, charges: 1, qty: 4 },
      { template_id: "pha_canh", is_phu_bao: false, reserved: false, consigned: true, charges: 1, qty: 1 },
      { template_id: "other_tal", is_phu_bao: false, reserved: false, consigned: false, charges: 1, qty: 9 },
    ] as never);
    assert.equal(fallback, 3);
  });

  it("disables Phá Cảnh Phù on bare attempts with zero breakthrough pills", () => {
    assert.equal(canUseTribulationTalisman(3, 0), false);
    assert.equal(canUseTribulationTalisman(0, 2), false);
    assert.equal(canUseTribulationTalisman(3, 1), true);
  });

  it("ORs OS prefers-reduced-motion with settings.reduced_motion and displays reward title", () => {
    assert.equal(combineReducedMotion(false, true), true);
    assert.equal(combineReducedMotion(true, false), true);
    assert.equal(combineReducedMotion(false, false), false);

    const routeSrc = fs.readFileSync(path.join(TRIB_DIR, "route.tsx"), "utf8");
    assert.ok(routeSrc.includes("activeRewardObj.title"));
    assert.ok(routeSrc.includes("useEffectiveReducedMotion"));
  });
});
