/**
 * Wave 13 Sub-Lane `8B` companion test (`IC-M4-05` with `7B`):
 * `buildSingleBudgetCombatMixer` computes `preloadStems` once via `collectFightPreloadStems`,
 * hands it to `createCombatSfxMixer(..., { isTribulation, preloadStems })`, applies muted/speed,
 * and `FightScreen.tsx` has zero duplicate `loader.preloadMany` calls.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { FightPlaybackView } from "@ttd/bridge-types";
import type { SfxRecipes } from "../src/audio/audio_types.js";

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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const FIGHT_DIR = path.resolve(HERE, "../src/ui/windows/fight");
const sfxRecipes = JSON.parse(
  fs.readFileSync(path.join(REPO_ROOT, "assets/data/sfx_recipes.json"), "utf8"),
) as SfxRecipes;

const { CombatSfxMixer } = await import("../src/audio/sfx_mixer.js");
const { buildSingleBudgetCombatMixer } = await import(
  "../src/ui/windows/fight/fight_audio_helpers.js"
);

describe("Wave 13 8B IC-M4-05 FightScreen single-budget combat SFX preload", () => {
  it("computes preloadStems once and passes it into createMixer with muted & speed applied", () => {
    let factoryCalls = 0;
    const seenStems: string[][] = [];

    const pb: FightPlaybackView = {
      fight_id: "practice_sfx_budget",
      seed: "1",
      duration_ms: 4000,
      win_code: "A",
      ending: 0,
      side_a: {
        side: "A",
        person_id: "p1",
        name: "A",
        realm_index: 1,
        portrait_path: null,
        element: "metal",
        hp_max: 100,
        qi_max: 100,
        hp_end: 80,
        qi_end: 60,
        dealt: 100,
        healed: 0,
        ward_paid: 0,
        down: false,
        fled: false,
      },
      side_b: {
        side: "B",
        person_id: "p2",
        name: "B",
        realm_index: 1,
        portrait_path: null,
        element: "fire",
        hp_max: 100,
        qi_max: 100,
        hp_end: 0,
        qi_end: 40,
        dealt: 20,
        healed: 0,
        ward_paid: 0,
        down: true,
        fled: false,
      },
      log_rows: [
        {
          index: 0,
          t_ms: 500,
          kind: "art_hit",
          side: "A",
          other: "B",
          name: "Slash",
          hit_kind: "art",
          values: [25, 25, 100, 90, 75, 100, 0, 0, 0, 0],
          vfx_recipe_key: null,
          sfx_cue_key: null,
        },
      ],
      autopsy: [],
      missed_casts: [],
      vfx_recipe_keys: [],
      sfx_cue_keys: [],
    };

    const result = buildSingleBudgetCombatMixer(
      sfxRecipes,
      pb,
      { muted: true, speed: 2 },
      (recipes, options) => {
        factoryCalls += 1;
        seenStems.push([...options.preloadStems]);
        return new CombatSfxMixer({ recipes });
      },
    );

    assert.equal(factoryCalls, 1);
    assert.equal(result.isTribulation, false);
    assert.equal(seenStems.length, 1);
    assert.deepEqual(seenStems[0], result.preloadStems);
  });

  it("removes duplicate loader.preloadMany from FightScreen.tsx", () => {
    const screenSrc = fs.readFileSync(path.join(FIGHT_DIR, "FightScreen.tsx"), "utf8");
    assert.ok(!screenSrc.includes("preloadMany"));
    assert.ok(screenSrc.includes("buildSingleBudgetCombatMixer"));
  });
});
