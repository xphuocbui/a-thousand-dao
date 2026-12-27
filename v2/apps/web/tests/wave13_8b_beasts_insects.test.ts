/**
 * Wave 13 Sub-Lane `8B` P1 regression tests (`RC608-P1-21`, `RC608-P1-22`, `RC608-P1-31`, `RC608-P2-24`):
 * - Dormant colony "Wake & Deploy" routes to `set_colony_mode("combat")`.
 * - Null `realm_index` omits realm label instead of displaying `"Qi Refining"`.
 * - Hatchable egg/brood picker excludes bound/reserved/consigned items.
 * - Beast feed picker admits only Rust-feedable kinds (`material`, `beast_material`, `herb`).
 * - `COLONY_MODES` includes `"maintain"` and `BeastsTab` enforces exact natal penalties.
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
const BEASTS_DIR = path.resolve(HERE, "../src/ui/windows/beasts");

const {
  COLONY_MODES,
  buildColonyDeployAction,
  filterBeastFeedCoreIds,
  filterHatchableItems,
  formatColonyRealmSuffix,
} = await import("../src/ui/windows/beasts/beasts_logic.js");

describe("Wave 13 8B Beasts & Insect Colonies P1 invariants", () => {
  it("routes dormant colony Wake & Deploy to set_colony_mode('combat') (RC608-P1-21)", () => {
    const wake = buildColonyDeployAction({
      colony_id: "col_1",
      mode: "dormant",
      deployed: false,
      population: 120,
    });
    assert.equal(wake.op, "set_colony_mode");
    assert.equal(wake.targetId, "combat");

    const deploy = buildColonyDeployAction({
      colony_id: "col_1",
      mode: "combat",
      deployed: false,
      population: 120,
    });
    assert.equal(deploy.op, "set_colony_deploy");
    assert.equal(deploy.valueBool, true);
    assert.equal(deploy.valueI32, 120);
  });

  it("omits realm suffix when realm_index is null (RC608-P1-22)", () => {
    assert.equal(formatColonyRealmSuffix(null, () => "Qi Refining"), "");
    assert.equal(formatColonyRealmSuffix(2, (i) => `Realm-${i}`), " · Realm-2");
  });

  it("excludes bound/reserved/consigned eggs and unknown/non-feedable feed IDs (RC608-P1-31)", () => {
    const items = [
      { id: "e1", kind: "beast_egg", qty: 1, bound: false, reserved: false, consigned: false },
      { id: "e2", kind: "beast_egg", qty: 1, bound: true, reserved: false, consigned: false },
      { id: "e3", kind: "beast_egg", qty: 1, bound: false, reserved: true, consigned: false },
      { id: "e4", kind: "beast_egg", qty: 1, bound: false, reserved: false, consigned: true },
      { id: "e5", kind: "herb", qty: 1, bound: false, reserved: false, consigned: false },
    ];
    const hatchable = filterHatchableItems(items as never, "egg");
    assert.deepEqual(
      hatchable.map((x) => x.id),
      ["e1"],
    );

    // Mirrors Rust `op_feed_beast_core`: other kinds return `invalid_item` (`IC-W15-M4-06`).
    const kindMap = new Map<string, string>([
      ["c1", "material"],
      ["c2", "beast_material"],
      ["c3", "herb"],
      ["x1", "beast_core"],
      ["x2", "core"],
      ["x3", "pill"],
    ]);
    assert.deepEqual(
      filterBeastFeedCoreIds(["c1", "c2", "c3", "x1", "x2", "x3", "unknown_id"], kindMap),
      ["c1", "c2", "c3"],
    );
  });

  it("includes 'maintain' in COLONY_MODES and enforces exact natal penalties (RC608-P2-24)", () => {
    assert.ok(COLONY_MODES.includes("maintain"));
    const beastsTabSrc = fs.readFileSync(path.join(BEASTS_DIR, "BeastsTab.tsx"), "utf8");
    const insectsTabSrc = fs.readFileSync(path.join(BEASTS_DIR, "InsectsTab.tsx"), "utf8");
    assert.ok(beastsTabSrc.includes("!beast.hatched"));
    assert.ok(beastsTabSrc.includes("+5 Tâm Ma"));
    assert.ok(beastsTabSrc.includes("+15 Tâm Ma"));
    assert.ok(beastsTabSrc.includes("-10% Tu Vi"));
    assert.ok(!insectsTabSrc.includes("InsectColonyExt"));
  });
});
