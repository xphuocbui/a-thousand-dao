/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-23`, `RC608-P2-30`, `RC608-P3-11`):
 * Abode header exposes separate Claim vs Rent when unowned, disables Raise Grade on rented
 * residences, wires `leave_abode` when `can_leave_abode`, and drops `AbodeDetailViewExt`.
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
const ABODE_DIR = path.resolve(HERE, "../src/ui/windows/abode");

const { evaluateAbodeActionFlags } = await import("../src/ui/windows/abode/abode_logic.js");

describe("Wave 13 8B RC608-P1-23 Abode rental vs cave abode & Leave Abode", () => {
  it("shows both Claim and Rent when player has no abode", () => {
    const flags = evaluateAbodeActionFlags({
      has_abode: false,
      is_rented: false,
      can_leave_abode: false,
    });
    assert.equal(flags.showClaimAndRent, true);
    assert.equal(flags.canRaiseGrade, false);
    assert.equal(flags.showLeaveAbode, false);
  });

  it("disables Raise Grade and Leave Abode when rented and enables Leave Abode for owned cave abode", () => {
    const rented = evaluateAbodeActionFlags({
      has_abode: true,
      is_rented: true,
      can_leave_abode: false,
    });
    assert.equal(rented.isRented, true);
    assert.equal(rented.hasCaveAbode, false);
    assert.equal(rented.canRaiseGrade, false);
    assert.equal(rented.showLeaveAbode, false);
    assert.equal(rented.showClaimAbode, true);

    const cave = evaluateAbodeActionFlags({
      has_abode: true,
      is_rented: false,
      can_leave_abode: true,
    });
    assert.equal(cave.hasCaveAbode, true);
    assert.equal(cave.canRaiseGrade, true);
    assert.equal(cave.showLeaveAbode, true);
  });

  it("removes AbodeDetailViewExt and wires btn-abode-rent, leave_abode, and recipe retry", () => {
    const headerSrc = fs.readFileSync(path.join(ABODE_DIR, "AbodeHeaderActions.tsx"), "utf8");
    const worksSrc = fs.readFileSync(path.join(ABODE_DIR, "AbodeWorksSection.tsx"), "utf8");
    const routeSrc = fs.readFileSync(path.join(ABODE_DIR, "route.tsx"), "utf8");
    const plotsSrc = fs.readFileSync(path.join(ABODE_DIR, "AbodePlotsSection.tsx"), "utf8");
    assert.ok(headerSrc.includes("btn-abode-rent"));
    assert.ok(headerSrc.includes('"leave_abode"'));
    assert.ok(!headerSrc.includes("AbodeDetailViewExt"));
    assert.ok(!worksSrc.includes("AbodeDetailViewExt"));
    assert.ok(!worksSrc.includes("AbodeWorkExt"));
    assert.ok(routeSrc.includes("recipeLoadError"));
    assert.ok(!plotsSrc.includes("Plant Plan Herb"));
  });
});
