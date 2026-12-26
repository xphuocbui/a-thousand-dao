/**
 * Wave 7B-1 Audio Asset Parity & CombatSfxMixer Tests.
 *
 * Directors & AudioRuntime singleton tests live in `wave7_audio_directors.test.ts`
 * so both suites stay well under the 500 LOC hygiene budget.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

// Resolve sibling `.js` imports to `.ts` under Node 22 native type-stripping.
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
import type { AudioContextLike, AudioParamLike } from "../src/audio/audio_engine.js";
import type { SfxBufferLike } from "../src/audio/sfx_cache.js";

const { createPrivateRng, parseAudioConfig, parseSfxRecipes } = await import(
  "../src/audio/audio_types.js"
);
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { AudioBufferLruCache } = await import("../src/audio/sfx_cache.js");
const { CombatSfxMixer } = await import("../src/audio/sfx_mixer.js");
const {
  CINEMA_CUE_SPECS,
  MECHANIC_CUE_SPECS,
  TRIBULATION_TRANSITION_STEMS,
  collectFightPreloadStems,
  dispatchCombatRowAudio,
  resolveWardEventSpec,
} = await import("../src/audio/combat_cues.js");
const {
  ALL_GAME_SFX_IDS,
  ALL_UI_CUE_IDS,
  AMBIENCE_POOL_FILES,
  GAME_SFX_ALIASES,
  GAME_SFX_PATHS,
  UI_CUE_PATHS,
  resolveGameSfxUrl,
  resolveSfxStemUrl,
  resolveUiCueUrl,
} = await import("../src/audio/ui_cues.js");

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const assetsRoot = path.join(repoRoot, "assets");
const audioCfg = parseAudioConfig(
  JSON.parse(fs.readFileSync(path.join(assetsRoot, "data/audio_config.json"), "utf8")) as unknown,
);
const sfxRecipes = parseSfxRecipes(
  JSON.parse(fs.readFileSync(path.join(assetsRoot, "data/sfx_recipes.json"), "utf8")) as unknown,
);

function urlToDiskPath(url: string): string {
  assert.ok(url.startsWith("/assets/"), `Expected /assets/ URL, got: ${url}`);
  return path.join(assetsRoot, url.slice("/assets/".length));
}

function makeFakeParam(initial = 1): AudioParamLike {
  return {
    value: initial,
    setValueAtTime(v: number) { this.value = v; },
    linearRampToValueAtTime(v: number) { this.value = v; },
    setTargetAtTime(v: number) { this.value = v; },
    cancelScheduledValues() {},
    cancelAndHoldAtTime() {},
  };
}

function createMockAudioContext(initialState: "suspended" | "running" = "running"): AudioContextLike {
  let state: string = initialState;
  const ctx: AudioContextLike = {
    currentTime: 0,
    get state() { return state; },
    destination: { connect() {}, disconnect() {} },
    createGain() {
      return { gain: makeFakeParam(1), connect() {}, disconnect() {} };
    },
    createDynamicsCompressor() {
      return {
        threshold: makeFakeParam(-24),
        knee: makeFakeParam(30),
        ratio: makeFakeParam(12),
        attack: makeFakeParam(0.003),
        release: makeFakeParam(0.25),
        connect() {},
        disconnect() {},
      };
    },
    async resume() { state = "running"; },
    async suspend() { state = "suspended"; },
    async close() { state = "closed"; },
  };
  return ctx;
}

function makeTestPlayback(rows: LogRowDto[], winCode = "A"): FightPlaybackView {
  return {
    fight_id: "test-wave7",
    seed: "20261224",
    win_code: winCode,
    ending: 0,
    duration_ms: 4000,
    side_a: {
      side: "A", person_id: "p1", name: "Lin", realm_index: 2,
      portrait_path: null, element: "wood",
      hp_max: 200, qi_max: 150, hp_end: winCode === "A" ? 120 : 0, qi_end: 80,
      dealt: 200, healed: 0, ward_paid: 30, down: winCode !== "A", fled: false,
    },
    side_b: {
      side: "B", person_id: "p2", name: "Mo", realm_index: 2,
      portrait_path: null, element: "fire",
      hp_max: 200, qi_max: 150, hp_end: winCode === "A" ? 0 : 90, qi_end: 40,
      dealt: 80, healed: 0, ward_paid: 20, down: winCode === "A", fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: ["a-branch-in-spring"],
    sfx_cue_keys: [],
  };
}

describe("Wave 7B-1 Audio Asset Parity (Disk Verification)", () => {
  it("verifies all 9 UI cues resolve to real .ogg files on disk", () => {
    assert.equal(ALL_UI_CUE_IDS.length, 9);
    for (const id of ALL_UI_CUE_IDS) {
      const url = resolveUiCueUrl(id);
      assert.ok(fs.existsSync(urlToDiskPath(url)), `Missing UI cue on disk: ${id} -> ${url}`);
      assert.ok(fs.existsSync(path.join(assetsRoot, UI_CUE_PATHS[id])));
    }
  });

  it("verifies all 37 non-combat SFX cues and aliases resolve to real .ogg files", () => {
    assert.equal(ALL_GAME_SFX_IDS.length, 37);
    for (const id of ALL_GAME_SFX_IDS) {
      const url = resolveGameSfxUrl(id);
      assert.ok(fs.existsSync(urlToDiskPath(url)), `Missing SFX cue on disk: ${id} -> ${url}`);
      assert.ok(fs.existsSync(path.join(assetsRoot, GAME_SFX_PATHS[id])));
    }
    for (const alias of Object.keys(GAME_SFX_ALIASES)) {
      const url = resolveGameSfxUrl(alias);
      assert.ok(fs.existsSync(urlToDiskPath(url)), `Missing alias SFX on disk: ${alias} -> ${url}`);
    }
  });

  it("verifies all 5 ambience pools (12 .ogg files) exist on disk", () => {
    const pools = Object.keys(AMBIENCE_POOL_FILES).sort();
    assert.deepEqual(pools, [
      "abode_sanctum", "map_default", "market_auction", "tribulation_storm", "winter_peaks",
    ]);
    let count = 0;
    for (const [pool, files] of Object.entries(AMBIENCE_POOL_FILES)) {
      assert.ok(files.length >= 1, `Empty ambience pool: ${pool}`);
      for (const f of files) {
        const fp = path.join(assetsRoot, f);
        assert.ok(fs.existsSync(fp), `Missing ambience file: ${pool} -> ${f}`);
        count += 1;
      }
    }
    assert.equal(count, 12);
  });

  it("verifies all 67 music tracks across 9 pools exist on disk", () => {
    assert.equal(Object.keys(audioCfg.music.pools).length, 9);
    assert.equal(audioCfg.music.tracks.length, 67);
    for (const t of audioCfg.music.tracks) {
      const rel = t.file.replace(/^res:\/\/assets\//, "");
      assert.ok(fs.existsSync(path.join(assetsRoot, rel)), `Missing music track: ${t.id} -> ${rel}`);
    }
  });

  it("verifies all combat recipe, cinema, mechanic, and tribulation stems exist on disk", () => {
    const stems = new Set<string>([
      ...Object.values(CINEMA_CUE_SPECS).map((s) => s.stem),
      ...Object.values(MECHANIC_CUE_SPECS).map((s) => s.stem),
      ...TRIBULATION_TRANSITION_STEMS,
    ]);
    for (const group of [sfxRecipes.arts, sfxRecipes.special, sfxRecipes.talismans, sfxRecipes.tribulationBosses]) {
      for (const rec of Object.values(group)) {
        if (rec.heroClip) stems.add(rec.heroClip);
        for (const l of rec.layers) if (l.stem) stems.add(l.stem);
      }
    }
    for (const w of Object.values(sfxRecipes.wards)) {
      if (w.raiseStem) stems.add(w.raiseStem);
      if (w.absorbStem) stems.add(w.absorbStem);
      if (w.shatterStem) stems.add(w.shatterStem);
    }
    for (const c of Object.values(sfxRecipes.companions)) {
      if (c.stem) stems.add(c.stem);
    }
    for (const stem of stems) {
      const url = resolveSfxStemUrl(stem);
      assert.ok(fs.existsSync(urlToDiskPath(url)), `Missing combat stem on disk: ${stem} -> ${url}`);
    }
    assert.ok(stems.size >= 400, `Expected >= 400 verified combat stems, got ${stems.size}`);
    const boss = sfxRecipes.tribulationBosses["tk_na_canh_loi_chuy"];
    assert.ok(boss !== undefined && boss.heroClip === "combat/tribulation/boss_tk_na_canh_loi_chuy");
  });
});

describe("Wave 7B-1 CombatSfxMixer Live Engine + Loader Dispatch", () => {
  it("fires real engine + loader + onVoicePlay across art, hit/crit, ward, evade, status, companion, KO, and tribulation", () => {
    const ctx = createMockAudioContext("running");
    const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
    const cache = new AudioBufferLruCache();
    const loadedStems: string[] = [];
    const playedVoices: string[] = [];
    const gameSfxCalls: string[] = [];

    const stubBuf: SfxBufferLike = { length: 4096, numberOfChannels: 2, duration: 0.25 };
    const mixer = new CombatSfxMixer({
      recipes: sfxRecipes,
      engine,
      cache,
      rng: createPrivateRng(33),
      cooldownMs: 40,
      loader: (stem) => { loadedStems.push(stem); return stubBuf; },
      onVoicePlay: (ev) => { playedVoices.push(ev.stem); },
    });

    const tier2Art = Object.entries(sfxRecipes.arts).find(([, r]) => r.tier === 2 && r.heroClip.length > 0);
    assert.ok(tier2Art !== undefined);
    const [t2Id, t2Rec] = tier2Art;
    cache.set(t2Rec.heroClip, stubBuf);

    const rows: LogRowDto[] = [
      { index: 1, t_ms: 100, kind: "art", side: "A", other: "B", hit_kind: "", name: t2Id, values: [12, 200, 138], vfx_recipe_key: t2Id, sfx_cue_key: null },
      { index: 2, t_ms: 150, kind: "effect", side: "B", other: null, hit_kind: "", name: "ward_raise:Golden Bell (Kim Chung Tráo)", values: [50, -1, 1, 50, 1], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 3, t_ms: 200, kind: "hit", side: "A", other: "B", hit_kind: "art", name: "strike", values: [72, 42, 158, 120, 200, 138, 1, 30, 0, 0], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 4, t_ms: 300, kind: "hit", side: "A", other: "B", hit_kind: "art", name: "strike", values: [40, 20, 138, 110, 200, 130, 0, 20, 0, 0], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 5, t_ms: 360, kind: "evade", side: "B", other: null, hit_kind: "evade", name: "strike", values: [], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 6, t_ms: 420, kind: "step", side: "A", other: null, hit_kind: "", name: t2Id, values: [2], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 7, t_ms: 480, kind: "empower", side: "A", other: null, hit_kind: "", name: t2Id, values: [], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 8, t_ms: 540, kind: "return", side: "B", other: "A", hit_kind: "", name: "", values: [18, 12, 188, 130], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 9, t_ms: 600, kind: "pulse", side: "B", other: null, hit_kind: "", name: "", values: [160, 115], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 10, t_ms: 660, kind: "status", side: "A", other: "B", hit_kind: "", name: "qi_heal", values: [1, 3000], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 11, t_ms: 720, kind: "hit", side: "A", other: "B", hit_kind: "companion", name: "frost_wolf", values: [15, 12, 148, 115, 188, 130, 0, 0, 0, 0], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 12, t_ms: 780, kind: "hit", side: "A", other: "B", hit_kind: "phu_bao", name: "phu_bao", values: [30, 24, 124, 115, 188, 130, 0, 0, 0, 0], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 13, t_ms: 840, kind: "escape", side: "B", other: null, hit_kind: "", name: "failed", values: [], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 14, t_ms: 900, kind: "down", side: "B", other: null, hit_kind: "", name: "refused", values: [], vfx_recipe_key: null, sfx_cue_key: null },
      { index: 15, t_ms: 980, kind: "down", side: "B", other: null, hit_kind: "", name: "down", values: [], vfx_recipe_key: null, sfx_cue_key: null },
    ];
    const pb = makeTestPlayback(rows, "A");

    for (const row of rows) {
      dispatchCombatRowAudio(mixer, row, pb, (cue) => { gameSfxCalls.push(cue); });
      mixer.step(0.15);
    }

    assert.ok(loadedStems.length >= 4, `Expected real loader calls, got ${loadedStems.length}`);
    assert.ok(playedVoices.includes(t2Rec.heroClip), "Expected cached Tier-2 hero clip to play");
    assert.ok(playedVoices.includes(resolveWardEventSpec("Golden Bell (Kim Chung Tráo)", "raise", sfxRecipes).stem), "Expected ward_raise");
    assert.ok(playedVoices.includes(resolveWardEventSpec("Golden Bell (Kim Chung Tráo)", "absorb", sfxRecipes).stem), "Expected ward absorb from values[7]");
    assert.ok(playedVoices.includes(resolveWardEventSpec("Golden Bell (Kim Chung Tráo)", "shatter", sfxRecipes).stem), "Expected ward shatter when left hits 0");
    assert.ok(playedVoices.includes("combat/elem/wind_gust"), "Expected evade wind cue");
    assert.ok(playedVoices.includes("combat/elem/metal_shing"), "Expected step combo_step cue");
    assert.ok(playedVoices.includes("combat/cast/qi_channel"), "Expected empower cue");
    assert.ok(playedVoices.includes("combat/cinema/ward_raise_sword_ring"), "Expected return/escape failed reflect cue");
    assert.ok(playedVoices.includes("combat/elem/water_surge"), "Expected pulse >= 6% heal cue");
    assert.ok(playedVoices.some((v) => v.includes("wolf") || v.includes("companion")), "Expected companion strike cue");
    assert.ok(playedVoices.includes("combat/cinema/ward_shatter_bell"), "Expected death_refusal_trigger for down:refused");
    assert.ok(playedVoices.includes("combat/cinema/cinema_ko_finisher_gong"), "Expected KO finisher gong for down:down");
    assert.ok(gameSfxCalls.includes("combat_crit"), "Expected combat_crit cue from values[6]");

    const isolatedVoices: string[] = [];
    const isolated = new CombatSfxMixer({
      recipes: sfxRecipes,
      engine,
      cache,
      rng: createPrivateRng(3),
      loader: () => stubBuf,
      onVoicePlay: (ev) => { isolatedVoices.push(ev.stem); },
    });
    dispatchCombatRowAudio(isolated, { index: 0, t_ms: 0, kind: "status", side: "A", other: "B", hit_kind: "", name: "empower_test", values: [2, 1000], vfx_recipe_key: null, sfx_cue_key: null }, pb);
    assert.equal(isolatedVoices.length, 0, "status row must be strictly silent");
    dispatchCombatRowAudio(isolated, { index: 1, t_ms: 100, kind: "down", side: "A", other: null, hit_kind: "", name: "window", values: [], vfx_recipe_key: null, sfx_cue_key: null }, pb);
    assert.equal(isolatedVoices.includes("combat/cinema/cinema_ko_finisher_gong"), false, "down:window must not trigger KO gong");
    assert.equal(isolatedVoices.includes("combat/cinema/ward_shatter_bell"), true, "down:window must trigger death_refusal_trigger");

    const preload = collectFightPreloadStems(pb, sfxRecipes);
    assert.ok(preload.includes("sfx/combat_win") && preload.includes("sfx/combat_loss"));
    assert.ok(preload.includes("sfx/combat_hit") && preload.includes("sfx/combat_crit"));
    assert.equal(preload.includes("combat_hit"), false);
    assert.ok(preload.includes("combat/cinema/cinema_ko_finisher_gong"));

    mixer.stopAll();
    assert.equal(engine.currentMusicDuckDb(), 0);
    engine.dispose();
  });

  it("handles all 28 canonical Rust LogKind values without dead branches or crashes", () => {
    const ALL_SIM_LOG_KINDS = [
      "pulse", "art", "hit", "tick", "qi_tick", "stacks", "status", "soul",
      "cleanse", "effect", "bank", "cull", "down", "escape", "step", "movement",
      "meter", "empower", "reflect", "return", "feed", "tal_ward", "pb_start",
      "pb_interrupt", "fatigue", "evade", "rhythm", "miss",
    ] as const;
    assert.equal(ALL_SIM_LOG_KINDS.length, 28);
    const mixer = new CombatSfxMixer({ recipes: sfxRecipes, rng: createPrivateRng(5) });
    const pb = makeTestPlayback([], "A");
    ALL_SIM_LOG_KINDS.forEach((kind, idx) => {
      dispatchCombatRowAudio(mixer, {
        index: idx, t_ms: idx * 50, kind, side: "A", other: "B",
        hit_kind: kind === "hit" ? "art" : "", name: kind === "down" ? "down" : "",
        values: [20, 15, 180, 100, 190, 110, 0, 0, 0, 0],
        vfx_recipe_key: null, sfx_cue_key: null,
      }, pb);
    });
    mixer.stopAll();
  });
});
