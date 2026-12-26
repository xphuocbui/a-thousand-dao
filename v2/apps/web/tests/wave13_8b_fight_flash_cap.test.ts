/**
 * Wave 13 Sub-Lane `8B` companion test (`IC-M4-04` with `7B`):
 * `computeEffectivePlaybackSpeed` forwards `speed * paceMult` when playing (and `1` when paused)
 * so `evalFightFrame(..., { playbackSpeed })` enforces WCAG `<= 3` flashes per wall-clock second
 * at `4×` and `5.8×` speed, and `FightScreen` wires both `setPlaybackSpeed` and `evalFightFrame`.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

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
const vfxRecipes = JSON.parse(
  fs.readFileSync(path.join(REPO_ROOT, "assets/data/vfx_recipes.json"), "utf8"),
) as VfxRecipesBundle;

const { computeEffectivePlaybackSpeed } = await import(
  "../src/ui/windows/fight/use_fight_playback.js"
);
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");

function makeDenseCritPlayback(): FightPlaybackView {
  const rows: LogRowDto[] = [];
  for (let i = 0; i < 16; i += 1) {
    const side = i % 2 === 0 ? "A" : "B";
    rows.push({
      index: i,
      t_ms: 400 + i * 250,
      kind: "art_hit",
      side,
      other: side === "A" ? "B" : "A",
      name: "Heavenly Sword",
      hit_kind: "art",
      values: [120, 100, 1000 - i * 40, 500, 1000 - i * 45, 500, 1, 0, 0, 0],
      vfx_recipe_key: null,
      sfx_cue_key: null,
    });
  }
  return {
    fight_id: "practice_flash_test",
    seed: "1",
    duration_ms: 6000,
    win_code: "A",
    ending: 0,
    side_a: {
      side: "A",
      person_id: "p1",
      name: "Side A",
      realm_index: 2,
      portrait_path: null,
      element: "metal",
      hp_max: 1000,
      qi_max: 500,
      hp_end: 500,
      qi_end: 300,
      dealt: 1000,
      healed: 0,
      ward_paid: 0,
      down: false,
      fled: false,
    },
    side_b: {
      side: "B",
      person_id: "p2",
      name: "Side B",
      realm_index: 2,
      portrait_path: null,
      element: "fire",
      hp_max: 1000,
      qi_max: 500,
      hp_end: 0,
      qi_end: 100,
      dealt: 500,
      healed: 0,
      ward_paid: 0,
      down: true,
      fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
  };
}

describe("Wave 13 8B IC-M4-04 FightScreen effectiveSpeed flash safety companion", () => {
  it("computes effectivePlaybackSpeed as speed * paceMult when playing and 1 when paused", () => {
    assert.equal(computeEffectivePlaybackSpeed(true, 4, 1.45), 5.8);
    assert.equal(computeEffectivePlaybackSpeed(true, 4, 1), 4);
    assert.equal(computeEffectivePlaybackSpeed(false, 4, 1.45), 1);
  });

  it("caps flashesInWindow <= 3 per wall-clock second at 4x and 5.8x", () => {
    const pb = makeDenseCritPlayback();
    for (const playbackSpeed of [4, 5.8]) {
      for (let tMs = 0; tMs <= 5500; tMs += 100) {
        const frame = evalFightFrame(pb, vfxRecipes, tMs, {
          reducedMotion: false,
          playbackSpeed,
        });
        assert.ok(
          frame.flashesInWindow <= 3,
          `flashesInWindow=${frame.flashesInWindow} exceeded 3 at tMs=${tMs}, speed=${playbackSpeed}`,
        );
      }
    }
  });

  it("forwards effectiveSpeed to FightScene.setPlaybackSpeed and evalFightFrame in 8B", () => {
    const screenSrc = fs.readFileSync(path.join(FIGHT_DIR, "FightScreen.tsx"), "utf8");
    const hookSrc = fs.readFileSync(path.join(FIGHT_DIR, "use_fight_playback.ts"), "utf8");
    assert.ok(screenSrc.includes("playbackSpeed: effectiveSpeed"));
    assert.ok(hookSrc.includes("setPlaybackSpeed(effectiveSpeed)"));
  });
});
