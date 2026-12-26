/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-26`, `RC608-P2-27`):
 * Character Cong Phap editor uses typed `known_manuals` (never unlearned inventory scrolls),
 * filters by slot kind and owned spiritual roots, renders only unlocked slots, and
 * `classifyLineageTie("su_do")` routes to `su_mon`.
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
const CHAR_DIR = path.resolve(HERE, "../src/ui/windows/character");

const { buildUnlockedCongPhapSlots, classifyLineageTie, collectEligibleManualOptions } =
  await import("../src/ui/windows/character/character_logic.js");

describe("Wave 13 8B RC608-P1-26 Character Cong Phap manuals & lineage", () => {
  it("filters learned known_manuals by slot kind and owned spiritual roots", () => {
    const view = {
      known_manuals: [
        { slot: "main", tech_id: "hoa_cong", name: "Blaze Art", layer: 3, elements: ["hoa"] },
        { slot: "main", tech_id: "thuy_cong", name: "Tide Art", layer: 2, elements: ["thuy"] },
        { slot: "aux:0", tech_id: "aux_buoc", name: "Cloud Step", layer: 1, elements: ["hoa"] },
      ],
      cong_phap: [
        { slot: "main", tech_id: "hoa_cong", name: "Blaze Art", layer: 3, elements: ["hoa"] },
      ],
      stats: [{ key: "linh_can_hoa", total: 80 }],
    };

    const mainOpts = collectEligibleManualOptions(view as never, "main", "hoa_cong");
    assert.deepEqual(
      mainOpts.map((o) => o.id),
      ["hoa_cong"],
    );

    const auxOpts = collectEligibleManualOptions(view as never, "aux:0", null);
    assert.deepEqual(
      auxOpts.map((o) => o.id),
      ["aux_buoc"],
    );
  });

  it("renders main + aux:0/aux:1 slots (no fabricated locked second slot; RC8B-P1-04)", () => {
    const slots = buildUnlockedCongPhapSlots([]);
    assert.deepEqual(
      slots.map((s) => s.slot),
      ["main", "aux:0", "aux:1"],
    );

    const unlocked = buildUnlockedCongPhapSlots([
      { slot: "main", tech_id: "hoa_cong", name: "Blaze", layer: 1, elements: [] },
      { slot: "aux:0", tech_id: null, name: "", layer: 0, elements: [] },
    ]);
    assert.deepEqual(
      unlocked.map((s) => s.slot),
      ["main", "aux:0", "aux:1"],
    );
  });

  it("maps su_do into su_mon lineage branch and drops CharacterViewKnownExt / CharacterViewExt", () => {
    const t1 = classifyLineageTie("su_do");
    const t2 = classifyLineageTie("sư đồ");
    assert.ok(t1 !== null && t1.branch === "su_mon");
    assert.ok(t2 !== null && t2.branch === "su_mon");
    const editorSrc = fs.readFileSync(path.join(CHAR_DIR, "CharacterCongPhapEditor.tsx"), "utf8");
    const interactSrc = fs.readFileSync(path.join(CHAR_DIR, "CharacterInteractTab.tsx"), "utf8");
    assert.ok(!editorSrc.includes("CharacterViewKnownExt"));
    assert.ok(!editorSrc.includes("invQuery"));
    assert.ok(!interactSrc.includes("CharacterViewExt"));
  });
});
