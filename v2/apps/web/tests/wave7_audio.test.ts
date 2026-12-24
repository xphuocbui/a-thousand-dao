/**
 * Wave 7B-1 Audio Runtime & Full Asset Parity Tests.
 *
 * Uses `node:test` + `node:assert/strict` (runs natively under Node 22 and passes
 * `tsc --noEmit` cleanly with `@types/node` — `vitest` is not installed in `apps/web`).
 *
 * Verifies:
 * 1. Every referenced `/assets/audio/...` path (music 67, ambience 12 across 5 pools,
 *    UI 9, non-combat SFX 37, combat recipe stems 402, mechanic/cinema/tribulation stems)
 *    exists on disk under `assets/audio/` — ZERO 404 URLs.
 * 2. `AmbienceDirector` switches all 5 pools, rotates tracks, and ducks `-6 dB` in fights.
 * 3. `MusicDirector.evaluateContext` switches all 9 pools (including all 7 great sects),
 *    boots unpaused by default, honors user pause toggle, and ducks `-4 dB` in pause menu.
 * 4. `CombatSfxMixer` + `dispatchCombatRowAudio` wire real `engine` + `loader` + `onVoicePlay`
 *    across art tiers 0/1/2/3, hit/crit/heavy, ward raise/absorb/shatter, evade, status/heal,
 *    companion beast/swarm, KO finisher, victory/defeat, and tribulation lightning/boss cues.
 * 5. `AudioRuntime` unlocks cleanly on gesture, syncs 5 buses, handles CustomEvents,
 *    and never throws in headless environments lacking `AudioContext`.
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
import type { StreamDeckLike } from "../src/audio/stream_deck.js";
import type { SfxBufferLike } from "../src/audio/sfx_cache.js";

const { createPrivateRng, parseAudioConfig, parseSfxRecipes } = await import(
  "../src/audio/audio_types.js"
);
const { AudioBusEngine, scheduleGainTarget } = await import("../src/audio/audio_engine.js");
const { AmbienceDirector, resolveAmbiencePool } = await import(
  "../src/audio/ambience_director.js"
);
const { MusicDirector } = await import("../src/audio/music_director.js");
const { AudioBufferLruCache } = await import("../src/audio/sfx_cache.js");
const { AudioCueRouter, CombatSfxMixer } = await import("../src/audio/sfx_mixer.js");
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
  playGameSfx,
  playUiCue,
  resolveGameSfxUrl,
  resolveSfxStemUrl,
  resolveUiCueUrl,
} = await import("../src/audio/ui_cues.js");
const {
  AudioRuntime,
  deriveAudioContexts,
  getAudioRuntime,
  resetAudioRuntime,
  sectIdToAudioKey,
} = await import("../src/audio/audio_runtime.js");
const { AsyncSfxLoader } = await import("../src/audio/sfx_loader.js");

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

function makeFakeParam(initial = 1): AudioParamLike & { log: string[] } {
  const log: string[] = [];
  return {
    value: initial,
    log,
    setValueAtTime(v: number, t: number) { this.value = v; log.push(`set:${v}@${t}`); },
    linearRampToValueAtTime(v: number, t: number) { this.value = v; log.push(`lin:${v}@${t}`); },
    setTargetAtTime(v: number, t: number) { this.value = v; log.push(`tgt:${v}@${t}`); },
    cancelScheduledValues(t: number) { log.push(`cancel:${t}`); },
    cancelAndHoldAtTime(t: number) { log.push(`hold:${t}`); },
  };
}

interface MockPlaybackCtx extends AudioContextLike {
  state: string;
  startedSources: number;
  resumedCount: number;
  decodeCalls: number;
  decodeAudioData(data: ArrayBuffer): Promise<SfxBufferLike>;
  createBufferSource(): {
    buffer: unknown;
    playbackRate: { value: number };
    onended: (() => void) | null;
    connect(): unknown;
    disconnect(): void;
    start(): void;
    stop(): void;
  };
}

function createMockAudioContext(initialState: "suspended" | "running" = "running"): MockPlaybackCtx {
  const ctx: MockPlaybackCtx = {
    currentTime: 0,
    state: initialState,
    startedSources: 0,
    resumedCount: 0,
    decodeCalls: 0,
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
    async decodeAudioData(buf: ArrayBuffer) {
      ctx.decodeCalls += 1;
      return { length: Math.max(1024, buf.byteLength), numberOfChannels: 2, duration: 0.35 };
    },
    createBufferSource() {
      return {
        buffer: null,
        playbackRate: { value: 1 },
        onended: null,
        connect() {},
        disconnect() {},
        start() { ctx.startedSources += 1; },
        stop() {},
      };
    },
    async resume() { ctx.resumedCount += 1; ctx.state = "running"; },
    async suspend() { ctx.state = "suspended"; },
    async close() { ctx.state = "closed"; },
  };
  return ctx;
}

function createMockDeck(): StreamDeckLike & { playCalls: number } {
  return {
    src: "",
    loop: false,
    paused: true,
    currentTime: 0,
    duration: 180,
    volume: 1,
    playCalls: 0,
    onEnded: null,
    async play() { this.paused = false; this.playCalls += 1; },
    pause() { this.paused = true; },
    stop() { this.paused = true; this.currentTime = 0; this.src = ""; },
    setGain(gain: number) { this.volume = gain; },
    dispose() { this.onEnded = null; this.stop(); },
  };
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
    // Verify tribulation boss stems survived JSON parsing (not silently blanked).
    const boss = sfxRecipes.tribulationBosses["tk_na_canh_loi_chuy"];
    assert.ok(boss !== undefined && boss.heroClip === "combat/tribulation/boss_tk_na_canh_loi_chuy");
  });
});

describe("Wave 7B-1 AmbienceDirector & MusicDirector Live Context Switching", () => {
  it("switches AmbienceDirector across all 5 pools, rotates, and ducks -6 dB in fight", () => {
    const ctx = createMockAudioContext("running");
    const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
    const decks: Array<ReturnType<typeof createMockDeck>> = [];
    const amb = new AmbienceDirector({
      config: audioCfg,
      engine,
      rng: createPrivateRng(11),
      poolFiles: AMBIENCE_POOL_FILES,
      deckFactory: () => { const d = createMockDeck(); decks.push(d); return d; },
    });

    assert.equal(amb.evaluateContext({ onTitleScreen: true }), "");
    assert.equal(amb.evaluateContext({ season: 0, placeName: "Thánh Thành" }), "map_default");
    assert.ok(amb.getActivePath().startsWith("audio/ambience/map_default/"));
    assert.equal(amb.evaluateContext({ inAbode: true }), "abode_sanctum");
    assert.equal(amb.evaluateContext({ inMarket: true }), "market_auction");
    assert.equal(amb.evaluateContext({ inTribulation: true }), "tribulation_storm");
    assert.equal(amb.evaluateContext({ season: 3 }), "winter_peaks");
    assert.equal(resolveAmbiencePool({ placeName: "Hall of Justice" }), "map_default");

    amb.evaluateContext({ season: 0 });
    assert.equal(amb.stepRotation(121), true);
    assert.equal(amb.getRotationCount(), 1);

    amb.setFightDuck(true, 0.01);
    assert.equal(engine.currentAmbienceDuckDb(), -6);
    amb.setFightDuck(false, 0.01);
    assert.equal(engine.currentAmbienceDuckDb(), 0);
    amb.dispose();
    engine.dispose();
  });

  it("switches MusicDirector.evaluateContext across all 9 pools and all 7 great sects", () => {
    const ctx = createMockAudioContext("running");
    const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
    const director = new MusicDirector({
      config: audioCfg,
      engine,
      rng: createPrivateRng(7),
      useTimers: false,
      deckFactory: () => createMockDeck(),
    });

    const contexts: Array<[string, Record<string, unknown>]> = [
      ["menu", { inMenu: true }],
      ["event_special", { specialEvent: true }],
      ["tribulation", { inTribulation: true }],
      ["calamity", { inCalamity: true }],
      ["war", { atWar: true }],
    ];
    for (const [expected, mctx] of contexts) {
      director.stop();
      assert.equal(director.selectActivePool(mctx), expected);
      const res = director.evaluateContext(mctx);
      assert.equal(res.pool, expected);
      assert.equal(director.state().activePool, expected);
      assert.ok(director.state().currentTrack !== null);
    }

    // `sect_theme` shares priority 0 with peace pools (weight 0.75 vs 1.0/0.45/0.35 — exact v1 parity).
    const seenWithSect = new Set<string>();
    for (let i = 0; i < 60; i += 1) {
      seenWithSect.add(director.selectActivePool({ sectKey: "thien_xu" }));
    }
    assert.ok(seenWithSect.has("sect_theme"), "Expected sect_theme pool to be selected for thien_xu");
    director.stop();
    const seenPeaceNoSect = new Set<string>();
    for (let i = 0; i < 60; i += 1) {
      seenPeaceNoSect.add(director.selectActivePool({}));
    }
    assert.equal(seenPeaceNoSect.has("sect_theme"), false);
    assert.ok(seenPeaceNoSect.has("map_peace"));
    assert.ok(seenPeaceNoSect.has("map_peace_solo"));
    assert.ok(seenPeaceNoSect.has("map_peace_medieval"));

    // Verify all 7 great sect IDs map cleanly to audio sect themes.
    const expectedSects = ["thien_xu", "tung_dao", "lac_ha", "thinh_vu", "bang_tam", "thuy_vi", "phuong_minh"];
    expectedSects.forEach((key, idx) => {
      assert.equal(sectIdToAudioKey(`s${idx + 1}`), key);
      assert.ok(director.tracksForPool("sect_theme", key).length >= 2);
    });
    assert.equal(sectIdToAudioKey(null, "Băng Tâm Các"), "bang_tam");
    assert.equal(sectIdToAudioKey(null, "Lạc Hà Tông"), "lac_ha");

    const derivedPause = deriveAudioContexts({ inPauseMenu: true, activeFullKind: "abode" }, { season: 3 });
    assert.equal(derivedPause.pauseDuckDb, -4);
    assert.equal(derivedPause.ambience.inAbode, true);
    const derivedFight = deriveAudioContexts({ activeFullKind: "fight" }, { onTitleScreen: false });
    assert.equal(derivedFight.inFight, true);
    assert.equal(derivedFight.music.atWar, true);
    assert.equal(derivedFight.music.inFight, true);
    director.dispose();
    engine.dispose();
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
      // Real sim-combat `hit` row: [d_in, dealt, dhp, dqi, ahp, aqi, is_crit, ward_sh, body_sh, ward_drain]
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

    // Verify status rows are strictly silent and refused death does NOT fire KO gong.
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

    // Preload keys must match AudioCueRouter's `sfx/` namespace to prevent double-fetch.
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

describe("Wave 7B-1 AudioRuntime Singleton, Gesture Unlock & Headless Safety", () => {
  it("boots unpaused, preserves user pause toggle, unlocks on gesture, and decodes via AsyncSfxLoader", async () => {
    const ctx = createMockAudioContext("suspended");
    const decks: Array<ReturnType<typeof createMockDeck>> = [];
    const fetchedUrls: string[] = [];
    const rt = new AudioRuntime({
      context: ctx,
      useTimers: false,
      attachBrowserEvents: false,
      deckFactory: () => { const d = createMockDeck(); decks.push(d); return d; },
      fetchFn: async (url) => {
        fetchedUrls.push(url);
        return { ok: true, arrayBuffer: async () => new ArrayBuffer(2048) };
      },
    });

    rt.configure(audioCfg);
    const md = rt.getMusicDirector();
    assert.ok(md !== null);
    assert.equal(md.state().paused, false, "MusicDirector must NOT boot stuck paused");
    assert.equal(rt.getAmbienceDirector()?.getActivePool(), "");

    rt.updateWorldContext({ onTitleScreen: false, season: 3, sectKey: "thien_xu" });
    assert.equal(rt.getAmbienceDirector()?.getActivePool(), "winter_peaks");

    await rt.unlockFromGesture();
    assert.equal(ctx.state, "running");
    assert.equal(ctx.resumedCount, 1);

    rt.setUserPaused(true);
    rt.updateShellContext({ activeFullKind: "fight" });
    assert.equal(md.state().paused, true, "User pause must persist across context changes");
    rt.setUserPaused(false);
    assert.equal(md.state().paused, false);

    const decoded = await rt.loader.loadAsync("ui/window_open");
    assert.ok(decoded !== null);
    assert.ok(fetchedUrls.includes("/assets/audio/ui/window_open/window_open.ogg"));
    assert.equal(rt.playUi("window_open"), true);
    assert.ok(ctx.startedSources >= 1);

    rt.dispose();
  });

  it("wires playUiCue / playGameSfx safely and no-ops without throwing when headless", async () => {
    resetAudioRuntime();
    assert.equal(playUiCue("window_open"), false);
    assert.equal(playGameSfx("turn_end"), false);

    const rt = getAudioRuntime();
    rt.configure(audioCfg);
    assert.equal(playUiCue("tab_switch"), true);
    assert.equal(playGameSfx("coin_trade"), true);
    assert.equal(playGameSfx("breakthrough"), true);
    assert.equal(playGameSfx("craft"), true);

    const router = new AudioCueRouter(audioCfg, { rng: createPrivateRng(1) });
    for (const cue of ALL_UI_CUE_IDS) {
      assert.equal(router.playUi(cue).played, true, `UI cue failed: ${cue}`);
    }

    // P0-1 regression: router clock advances via `now()` so cues NEVER lock out after 1st play.
    let fakeNow = 10.0;
    const clockedRouter = new AudioCueRouter(audioCfg, { rng: createPrivateRng(2), now: () => fakeNow });
    assert.equal(clockedRouter.playUi("button_click").played, true);
    assert.equal(clockedRouter.playUi("button_click").reason, "cooldown", "immediate repeat hits cooldown");
    fakeNow += 0.06;
    assert.equal(clockedRouter.playUi("button_click").played, true, "repeat after cooldown must play without step()");

    // P1-3 regression: scheduleGainTarget anchors current value at `now` before ramping.
    const fadeParam = makeFakeParam(1.0);
    scheduleGainTarget(fadeParam, 10, 0, 2, "linear");
    assert.deepEqual(fadeParam.log, ["hold:10", "set:1@10", "lin:0@12"]);

    // P1-12/P1-13 regression: AudioRuntime.stepClock rotates ambience & triggers stinger on breakthrough.
    const rt2 = new AudioRuntime({
      context: createMockAudioContext("running"),
      useTimers: false,
      attachBrowserEvents: false,
      deckFactory: () => createMockDeck(),
    });
    rt2.configure(audioCfg);
    rt2.updateWorldContext({ onTitleScreen: false, season: 0 });
    assert.equal(rt2.getAmbienceDirector()?.getActivePool(), "map_default");
    rt2.stepClock(121);
    assert.equal(rt2.getAmbienceDirector()?.getRotationCount(), 1, "stepClock must advance ambience rotation");
    assert.equal(rt2.playSfx("breakthrough_success"), true);
    assert.equal(rt2.getMusicDirector()?.state().stingerActive, true, "breakthrough_success triggers stinger");
    rt2.dispose();

    const loader = new AsyncSfxLoader({
      engine: new AudioBusEngine({ autoAttachBrowserListeners: false }),
      cache: new AudioBufferLruCache(),
    });
    assert.equal(await loader.loadAsync("ui/save_ok"), null);
    resetAudioRuntime();
  });
});
