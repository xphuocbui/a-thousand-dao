/**
 * Wave 13 Sub-Lane `8C` P1 regression test (`RC608-P1-39`):
 * Simultaneous `revision`+`filterKey` reload, ghost-row pruning, diacritic-folded
 * watched search, first-unloaded-page `"Load more"`, and `subject` prop wiring.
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
const FINDER_DIR = path.resolve(HERE, "../src/ui/windows/character_finder");

const {
  findFirstUnloadedPage,
  matchesFinderQuery,
  pruneFinderRows,
} = await import("../src/ui/windows/character_finder/finder_helpers.js");

describe("Wave 13 8C RC608-P1-39 character_finder helpers & guards", () => {
  it("scans for the first unloaded page when pages {0, 2} are cached", () => {
    assert.equal(findFirstUnloadedPage(new Set([0, 2]), 2000, 500), 1);
    assert.equal(findFirstUnloadedPage(new Set([0, 1, 2]), 1500, 500), null);
    assert.equal(findFirstUnloadedPage(new Set([0]), 1200, 500), 1);
  });

  it("prunes ghost rows past shrunk total and empty page tails", () => {
    const rows = new Map<number, string>([
      [0, "p0"],
      [499, "p499"],
      [500, "p500"],
      [520, "tail_ghost"],
      [999, "old_page1_tail"],
      [1000, "beyond_total"],
    ]);
    pruneFinderRows(rows, 800, 501, 1000);
    assert.equal(rows.has(0), true);
    assert.equal(rows.has(499), true);
    assert.equal(rows.has(500), true);
    assert.equal(rows.has(520), false);
    assert.equal(rows.has(999), false);
    assert.equal(rows.has(1000), false);
  });

  it("matches diacritic-folded watched names and wires soft-refresh & subject guards", () => {
    assert.equal(matchesFinderQuery("Thiên Huyền", "p42", "thien"), true);
    assert.equal(matchesFinderQuery("Nguyễn Minh", "p7", "nguyen"), true);
    assert.equal(matchesFinderQuery("Trần Hải", "p8", "le"), false);

    const routeSrc = fs.readFileSync(path.join(FINDER_DIR, "route.tsx"), "utf8");
    assert.ok(routeSrc.includes("revChanged && activeFilterRef.current === filterKey && loadedPagesRef.current.size > 0"));
    assert.ok(routeSrc.includes('useResolvedSubject("character_finder", subject)'));
    assert.ok(routeSrc.includes("defaultValue={rawInitialSearch}"));
    assert.ok(routeSrc.includes("is_beast: false"));
  });
});
