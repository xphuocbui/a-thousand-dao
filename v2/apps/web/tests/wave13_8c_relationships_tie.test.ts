/**
 * Wave 13 Sub-Lane `8C` P1 regression test (`RC608-P1-38` + `RC608-P2-33` adopt guard):
 * Formats dimensionless `debt_strength` as `"Favour"` without LT currency suffix,
 * blocks player-mutating verbs on foreign NPCs, and removes `target_age?: number` cast.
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
const REL_DIR = path.resolve(HERE, "../src/ui/windows/relationships");

const {
  canAdoptTieDisciple,
  canMutateTieVerbs,
  clampTieFavour,
} = await import("../src/ui/windows/relationships/tie_logic.js");

function makeTie(overrides: Record<string, unknown> = {}) {
  return {
    tie_id: "t1",
    target_id: "p42",
    target_name: "Li Wei",
    target_realm_index: 1,
    category: "friend",
    pinned: false,
    label: "friend",
    affinity: 50,
    feud_score: 0,
    debt_lt: 0,
    debt_strength: 45,
    alive: true,
    co_residing: false,
    colocated: true,
    target_age: 20,
    target_sect_id: "s1",
    is_disciple: false,
    ...overrides,
  };
}

describe("Wave 13 8C RC608-P1-38 relationships tie card", () => {
  it("clamps dimensionless favour (0..=100) separately from LT currency debt", () => {
    assert.equal(clampTieFavour(45), 45);
    assert.equal(clampTieFavour(150), 100);
    assert.equal(clampTieFavour(-5), 0);
    assert.equal(clampTieFavour(Number.NaN), 0);

    const cardSrc = fs.readFileSync(path.join(REL_DIR, "TieCard.tsx"), "utf8");
    assert.ok(cardSrc.includes("tie-favour-"));
    assert.ok(cardSrc.includes("tie-debt-"));
    assert.ok(!cardSrc.includes("target_age?:"));
    assert.ok(!cardSrc.includes("debt_strength?:"));
  });

  it("blocks player-mutating verbs on foreign NPCs and guards canAdoptTieDisciple", () => {
    assert.equal(canMutateTieVerbs(false), false);
    assert.equal(canMutateTieVerbs(true), true);

    // Gates mirror Rust `adopt_disciple_cmd`: colocated, younger, same/no sect; no realm gate.
    // Each denial changes one field of the eligible baseline so it cannot pass vacuously.
    const canAdopt = (overrides: Record<string, unknown> = {}, isSelf = true): boolean =>
      canAdoptTieDisciple(makeTie(overrides), isSelf, 2, 40, "s1");
    assert.equal(canAdopt(), true);
    assert.equal(canAdopt({ target_realm_index: 3 }), true);
    assert.equal(canAdopt({ target_sect_id: null }), true);
    assert.equal(canAdopt({}, false), false);
    assert.equal(canAdopt({ colocated: false }), false);
    assert.equal(canAdopt({ target_age: 40 }), false);
    assert.equal(canAdopt({ target_sect_id: "s2" }), false);
    assert.equal(canAdopt({ category: "family", label: "kin" }), false);
    assert.equal(canAdopt({ feud_score: 20 }), false);
    assert.equal(canAdopt({ alive: false }), false);

    const routeSrc = fs.readFileSync(path.join(REL_DIR, "route.tsx"), "utf8");
    assert.ok(routeSrc.includes("isSelfSubject={isSelfSubject}"));
    assert.ok(routeSrc.includes("subjectAge={subjectCharQuery.data?.age ?? null}"));
    assert.ok(routeSrc.includes("subjectSectId={subjectCharQuery.data?.sect_id ?? null}"));
  });
});
