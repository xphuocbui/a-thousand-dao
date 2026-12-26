/**
 * Wave 7B-1 AmbienceDirector, MusicDirector & AudioRuntime Singleton Tests
 * (split from `wave7_audio.test.ts` for `<= 500` LOC hygiene).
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

import type { AudioContextLike, AudioParamLike } from "../src/audio/audio_engine.js";
import type { StreamDeckLike } from "../src/audio/stream_deck.js";
import type { SfxBufferLike } from "../src/audio/sfx_cache.js";

const { createPrivateRng, parseAudioConfig } = await import("../src/audio/audio_types.js");
const { AudioBusEngine, scheduleGainTarget } = await import("../src/audio/audio_engine.js");
const { AmbienceDirector, resolveAmbiencePool } = await import("../src/audio/ambience_director.js");
const { MusicDirector } = await import("../src/audio/music_director.js");
const { AudioBufferLruCache } = await import("../src/audio/sfx_cache.js");
const { AudioCueRouter } = await import("../src/audio/sfx_mixer.js");
const {
  ALL_UI_CUE_IDS,
  AMBIENCE_POOL_FILES,
  playGameSfx,
  playUiCue,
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

    let fakeNow = 10.0;
    const clockedRouter = new AudioCueRouter(audioCfg, { rng: createPrivateRng(2), now: () => fakeNow });
    assert.equal(clockedRouter.playUi("button_click").played, true);
    assert.equal(clockedRouter.playUi("button_click").reason, "cooldown", "immediate repeat hits cooldown");
    fakeNow += 0.06;
    assert.equal(clockedRouter.playUi("button_click").played, true, "repeat after cooldown must play without step()");

    const fadeParam = makeFakeParam(1.0);
    scheduleGainTarget(fadeParam, 10, 0, 2, "linear");
    assert.deepEqual(fadeParam.log, ["hold:10", "set:1@10", "lin:0@12"]);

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
