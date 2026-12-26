/**
 * Wave 13 Stage S2 Sub-Lane 7B Fight Safety & ResourceScope Regression Tests.
 *
 * Covers:
 * - RC607-P0-01 (`IC-M4-04`): wall-clock `<= 3 flash/s` at 4x & 5.8x + `FlashSafetyLimiter` + `FightScene.setPlaybackSpeed`
 * - RC607-P0-02 (`IC-M4-04`): `reducedMotion` flipbook suppression/heal clamp + `shatterFlash * motionOn` + ward shatter flash cap
 * - RC607-P2-14: tribulation `backdrop_primary` / `backdrop_shadow` forwarding
 * - RC607-P2-18: `cleanse` prunes debuff status auras while preserving buffs
 * - RC607-P3-12: exception-safe LIFO `ResourceScope.dispose()`
 * - RC607-P3-13: `FightScene.ensureTexture()` triggers `hostRef?.requestRender()`
 * - RC607-P3-20: single `candidateFlashMs.sort` in `vfx_timeline_scan.ts`
 * - RC607-P3-24: `clampFlashEvents` sorts shallow copy without mutating caller input
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const candidate = path.resolve(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(candidate)) {
        return nextResolve(specifier.slice(0, -3) + ".ts", context);
      }
    }
    return nextResolve(specifier, context);
  },
});

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const vfxRecipes = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "assets/data/vfx_recipes.json"), "utf8"),
) as VfxRecipesBundle;

const { FlashSafetyLimiter, clampFlashEvents } = await import("../src/render/fight/palette.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { scanFightTimeline } = await import("../src/render/fight/vfx_timeline_scan.js");
const { resolveTribulationVfxState } = await import("../src/render/fight/vfx_beats.js");
const { applyFlipbookMeshes } = await import("../src/render/fight/fight_scene_layers.js");
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { VFX_WARD_MANDALA_FRAG } = await import("../src/render/fight/shaders/backdrop_and_ui.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { DataTexture, RGBAFormat, Scene, UnsignedByteType } = await import("three");

function makeRow(
  overrides: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">,
): LogRowDto {
  return {
    other: overrides.side === "A" ? "B" : "A",
    hit_kind: "art",
    values: [25, 20, 180, 100, 200, 100, 0, 0, 0, 0],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...overrides,
  };
}

function makePlayback(rows: LogRowDto[], overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  return {
    fight_id: "w13-7b-fight",
    seed: "77",
    win_code: "A",
    ending: 0,
    duration_ms: 8000,
    side_a: {
      side: "A", person_id: "p_a", name: "Cultivator A", realm_index: 3, portrait_path: null,
      element: "metal", hp_max: 200, qi_max: 120, hp_end: 150, qi_end: 80,
      dealt: 200, healed: 0, ward_paid: 0, down: false, fled: false,
    },
    side_b: {
      side: "B", person_id: "p_b", name: "Cultivator B", realm_index: 3, portrait_path: null,
      element: "fire", hp_max: 200, qi_max: 120, hp_end: 0, qi_end: 20,
      dealt: 50, healed: 0, ward_paid: 0, down: true, fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
    ...overrides,
  };
}

describe("RC607-P0-01 + RC607-P3-24: Wall-clock <= 3 flash/s safety at accelerated playback speeds", () => {
  it("clamps sim timestamps by effective playbackSpeed across every sliding 1000 ms real-time window", () => {
    const candidates = Array.from({ length: 12 }, (_, i) => i * 350);
    // Speed 1x preserves the first 3 flashes in [0, 1000).
    const res1x = clampFlashEvents(candidates, 999, false, { playbackSpeed: 1 });
    assert.equal(res1x.allowedFlashesInWindow, 3);
    assert.deepEqual(res1x.acceptedTimestampsMs, [0, 350, 700]);

    for (const speed of [4, 5.8]) {
      const res = clampFlashEvents(candidates, 10000, false, { playbackSpeed: speed });
      const accepted = res.acceptedTimestampsMs;
      assert.ok(accepted.length > 0);
      // Convert admitted sim timestamps to real wall-clock ms and verify EVERY 1000 ms window has <= 3.
      const wallMs = accepted.map((t) => t / speed);
      for (const start of wallMs) {
        const count = wallMs.filter((w) => w >= start && w < start + 1000).length;
        assert.ok(count <= 3, `speed=${speed}x admitted ${count} flashes in 1000 ms wall window starting at ${start}`);
      }
      assert.ok(res.allowedFlashesInWindow <= 3);
    }

    // RC607-P3-24: unsorted input gives identical deterministic output without mutating input array.
    const unsorted = [700, 0, 1050, 350];
    const snapshot = [...unsorted];
    const sortedRes = clampFlashEvents([0, 350, 700, 1050], 1100, false, { playbackSpeed: 1 });
    const unsortedRes = clampFlashEvents(unsorted, 1100, false, { playbackSpeed: 1 });
    assert.deepEqual(unsorted, snapshot, "caller array must not be mutated");
    assert.deepEqual(unsortedRes.acceptedTimestampsMs, sortedRes.acceptedTimestampsMs);
  });

  it("enforces wall-clock <= 3 in 1000 ms inside FlashSafetyLimiter", () => {
    const limiter = new FlashSafetyLimiter();
    assert.equal(limiter.tryAdmit(0), true);
    assert.equal(limiter.tryAdmit(100), true);
    assert.equal(limiter.tryAdmit(200), true);
    assert.equal(limiter.tryAdmit(300), false);
    assert.equal(limiter.tryAdmit(400), false);
    assert.equal(limiter.tryAdmit(999), false);
    assert.equal(limiter.tryAdmit(1001), true);
    assert.equal(limiter.suppressedCount, 3);
    assert.ok(limiter.flashesInWindow(1001) <= 3);
  });

  it("evalFightFrame honors playbackSpeed option on accelerated combat rows", () => {
    const rows = Array.from({ length: 10 }, (_, i) =>
      makeRow({ index: i, t_ms: i * 350, kind: "hit", side: "A", name: "basic_attack" }),
    );
    const pb = makePlayback(rows);
    const frame4x = evalFightFrame(pb, vfxRecipes, 3500, { reducedMotion: false, playbackSpeed: 4 });
    assert.ok(frame4x.flashesInWindow <= 3);
    assert.ok(frame4x.suppressedFlashes >= 4, "4x speed must suppress excess sim flashes inside 4000 sim-ms window");
  });
});

describe("RC607-P0-02: reduced_motion (Calm) flipbook suppression and ward shatterFlash gating", () => {
  it("drops additive/KO/T3/tribulation flipbooks and clamps non-additive heal under reducedMotion", () => {
    // 1. KO flipbook (imp_ko_heaven_shatter) suppressed under reducedMotion.
    const koPb = makePlayback([
      makeRow({ index: 0, t_ms: 400, kind: "down", side: "B", other: null, name: "down", values: [] }),
    ]);
    const koCalm = evalFightFrame(koPb, vfxRecipes, 450, { reducedMotion: true });
    assert.equal(koCalm.flipbook.active, false, "KO flipbook must be suppressed under reducedMotion");

    // 2. Tribulation boss flipbook (trib_tk_*) suppressed under reducedMotion.
    const tribPb = makePlayback(
      [makeRow({ index: 0, t_ms: 300, kind: "art", side: "B", name: "tribulation_strike", vfx_recipe_key: "tribulation_strike" })],
      {
        side_b: {
          side: "B", person_id: "tk_kim_loi_ton", name: "tk_kim_loi_ton", realm_index: 4,
          portrait_path: null, element: "thunder", hp_max: 400, qi_max: 200,
          hp_end: 300, qi_end: 100, dealt: 80, healed: 0, ward_paid: 0, down: false, fled: false,
        },
      },
    );
    const tribCalm = evalFightFrame(tribPb, vfxRecipes, 620, { reducedMotion: true });
    assert.equal(tribCalm.flipbook.active, false, "trib_tk_* flipbook must be suppressed under reducedMotion");

    // 3. Tier-3 / additive flipbook suppressed under reducedMotion.
    const t3Entry = Object.entries(vfxRecipes.arts).find(
      ([, r]) => r.tier >= 3 && (r.signature?.impact_flipbook ?? "").includes("t3_"),
    );
    assert.ok(t3Entry !== undefined, "expected a Tier-3 recipe with t3_* impact_flipbook");
    const t3Pb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "art", side: "A", name: t3Entry[0], vfx_recipe_key: t3Entry[0] }),
    ]);
    const t3Calm = evalFightFrame(t3Pb, vfxRecipes, 480, { reducedMotion: true });
    assert.equal(t3Calm.flipbook.active, false, "t3_* additive flipbook must be suppressed under reducedMotion");

    // 4. Non-additive heal flipbook frozen at progress = 0.48, opacity <= 0.35.
    const healEntry = Object.entries(vfxRecipes.arts).find(
      ([, r]) => (r.signature?.heal_flipbook ?? "").length > 0,
    );
    assert.ok(healEntry !== undefined, "expected a heal recipe with heal_flipbook");
    const healPb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "art", side: "A", name: healEntry[0], vfx_recipe_key: healEntry[0] }),
    ]);
    const healCalm = evalFightFrame(healPb, vfxRecipes, 480, { reducedMotion: true });
    assert.equal(healCalm.flipbook.active, true, "calm non-additive heal flipbook remains softly visible");
    assert.equal(healCalm.flipbook.additive, false);
    assert.equal(healCalm.flipbook.progress, 0.48);
    assert.ok(healCalm.flipbook.opacity <= 0.35);

    // 5. Defensive guard in applyFlipbookMeshes hides flipbookAdd even if passed an active additive state.
    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const tex = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
    const liveFrame = evalFightFrame(t3Pb, vfxRecipes, 480, { reducedMotion: false });
    applyFlipbookMeshes(bank, liveFrame, () => tex, false, true);
    assert.equal(bank.meshes.get("flipbookAdd")?.visible, false);
    scope.dispose();
  });

  it("gates ward shatterFlash by motionOn and counts rapid ward shatters in candidateFlashMs", () => {
    assert.match(
      VFX_WARD_MANDALA_FRAG,
      /shatterFlash\s*=\s*[\s\S]*\*\s*motionOn\s*;/,
      "WARD_MANDALA_FRAG must multiply shatterFlash by motionOn",
    );

    // 5 rapid full-soak (dmg=0) ward raises + shatters within 900 ms.
    const rows: LogRowDto[] = [];
    let idx = 0;
    for (let i = 0; i < 5; i += 1) {
      const baseT = i * 180;
      rows.push(
        makeRow({
          index: idx++, t_ms: baseT, kind: "effect", side: "B", other: null,
          name: "ward_raise:standing:0", values: [20, -1, 0, 20, 1],
        }),
      );
      rows.push(
        makeRow({
          index: idx++, t_ms: baseT + 50, kind: "hit", side: "A", other: "B",
          name: "strike", values: [20, 0, 200, 120, 200, 120, 0, 20, 0, 0],
        }),
      );
    }
    const pb = makePlayback(rows);
    const scan = scanFightTimeline(pb, vfxRecipes, 900, { x: -4, y: 0 }, { x: 4, y: 0 }, 8, 4, false);
    assert.equal(scan.candidateFlashMs.length, 5, "all 5 ward shatters must be recorded in candidateFlashMs");
    const clamped = clampFlashEvents(scan.candidateFlashMs, 900, false);
    assert.ok(clamped.allowedFlashesInWindow <= 3, "rapid ward shatters must be capped to <= 3 flash/s");
    assert.equal(clamped.suppressedCount, 2);
  });
});

describe("Wave 13 7B Fight P2/P3 hardening (P2-14, P2-18, P3-12, P3-13, P3-20)", () => {
  it("RC607-P2-14: resolveTribulationVfxState reads backdrop_primary and backdrop_shadow", () => {
    const bossId = Object.keys(vfxRecipes.tribulation_bosses)[0] ?? "tk_kim_loi_ton";
    const boss = vfxRecipes.tribulation_bosses[bossId];
    assert.ok(boss?.backdrop_primary !== undefined && boss.backdrop_shadow !== undefined);
    const state = resolveTribulationVfxState(
      true, vfxRecipes, bossId, 0.8, { x: 4, y: 0 }, { x: -4, y: 0 }, 0.5, 1.0,
      { ink: [0, 0, 0], mid: [0.5, 0.5, 0.5], core: [1, 1, 1] }, false, true,
    );
    assert.notDeepEqual(state.backdropPrimary, state.primary, "backdropPrimary should read authored backdrop_primary");
    assert.equal(state.backdropShadow.length, 3);
  });

  it("RC607-P2-18: cleanse prunes debuff auras while preserving buff auras", () => {
    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "status", side: "B", other: "A", name: "burn", values: [2, 3000] }),
      makeRow({ index: 1, t_ms: 120, kind: "status", side: "A", other: "A", name: "regen", values: [1, 3000] }),
      makeRow({ index: 2, t_ms: 500, kind: "cleanse", side: "A", other: null, name: "", values: [2] }),
    ]);
    const before = scanFightTimeline(pb, vfxRecipes, 300, { x: -4, y: 0 }, { x: 4, y: 0 }, 8, 4, false);
    assert.ok(before.statuses.some((s) => s.key === "burn"));
    assert.ok(before.statuses.some((s) => s.key === "regen"));
    const after = scanFightTimeline(pb, vfxRecipes, 600, { x: -4, y: 0 }, { x: 4, y: 0 }, 8, 4, false);
    assert.equal(after.statuses.some((s) => s.key === "burn"), false, "cleanse must prune debuff burn");
    assert.equal(after.statuses.some((s) => s.key === "regen"), true, "cleanse must preserve buff regen");
  });

  it("RC607-P3-12: ResourceScope.dispose runs every LIFO disposer even when one throws", () => {
    const scope = new ResourceScope();
    const order: string[] = [];
    scope.onDispose(() => { order.push("first-registered"); });
    scope.onDispose(() => { order.push("throwing"); throw new Error("boom"); });
    scope.onDispose(() => { order.push("last-registered"); });
    assert.throws(() => scope.dispose(), /boom/);
    assert.deepEqual(order, ["last-registered", "throwing", "first-registered"]);
  });

  it("RC607-P3-13 & P3-20: fight_scene calls requestRender on upload and scan sorts flashes once", () => {
    const fightSceneSrc = fs.readFileSync(
      path.join(repoRoot, "v2/apps/web/src/render/fight/fight_scene.ts"),
      "utf8",
    );
    assert.match(fightSceneSrc, /this\.hostRef\?\.requestRender\(\)/);
    const scanSrc = fs.readFileSync(
      path.join(repoRoot, "v2/apps/web/src/render/fight/vfx_timeline_scan.ts"),
      "utf8",
    );
    const sortMatches = scanSrc.match(/candidateFlashMs\.sort\(/g) ?? [];
    assert.equal(sortMatches.length, 1, "candidateFlashMs.sort should run exactly once per scan");
  });
});
