/**
 * Wave 13 Stage S2 Sub-Lane 7B Audio P1/P2/P3 Regression Tests.
 *
 * Covers:
 * - RC607-P1-11: `playSfx("tribulation_pass")` starts `"dawn_of_a_new_realm"`, survives closing Tribulation screen, transitions to `"after_the_tribulation_rain"` on ended
 * - RC607-P1-12 (`IC-M4-02`): exhaustive 3x3 `(shell.onTitleScreen, world.onTitleScreen)` truth table
 * - RC607-P1-16: `consumeHitWard` deducts ONLY `values[7]` (soaked), never `values[9]` (Qi drained)
 * - RC607-P1-17: multi-bar `wardBars` keyed by `standing:`/`sh:`/`tal:`, pruning expired `until_w`, FIFO soak
 * - RC607-P1-18 (`IC-M4-05`): single-budget `preloadStems` + `ui/*` LRU eviction immunity <= `SFX_CACHE_MAX_BYTES`
 * - RC607-P2-11: `AmbienceDirector` paused guard on `stepRotation`, `unlockPlayback`, `crossfadeTo`
 * - RC607-P2-12: `triggerSpecialStinger` never mutates `lastCtx.specialEvent`, `skipTrack()` exits cleanly
 * - RC607-P2-13: `playTribulationStrike(bossId)` pairs `trib_cloud_strike_impact` + boss cue (`<= 2` layers, `-5 dB`)
 * - RC607-P2-15: `cueEpoch` invalidates stale late loads + `ActiveBufferTracker` enforces 8 SFX / 4 UI caps
 * - RC607-P2-16: `collectFightPreloadStems` normalizes `ward_raise:*` via `parseWardRaiseTag`
 * - RC607-P2-17 & P3-22: `stream_deck` defers `AudioContext`/play until gesture unlock + `el.load()` + tracked disconnect
 * - RC607-P3-09: Pause menu ducks `Ambience` bus by `-4 dB` (`~0.631` gain)
 * - RC607-P3-14 & P3-15: `MusicPlayerWidget` uses Rosewood CSS token & side-effect-free `peekAudioRuntime()`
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
import type { AudioContextLike, AudioParamLike } from "../src/audio/audio_engine.js";
import type { StreamDeckLike } from "../src/audio/stream_deck.js";
import type { SfxBufferLike } from "../src/audio/sfx_cache.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const assetsRoot = path.join(repoRoot, "assets");
const audioCfg = (await import("../src/audio/audio_types.js")).parseAudioConfig(
  JSON.parse(fs.readFileSync(path.join(assetsRoot, "data/audio_config.json"), "utf8")) as unknown,
);
const sfxRecipes = (await import("../src/audio/audio_types.js")).parseSfxRecipes(
  JSON.parse(fs.readFileSync(path.join(assetsRoot, "data/sfx_recipes.json"), "utf8")) as unknown,
);

const { SFX_CACHE_MAX_BYTES, SFX_VOICE_CAP, UI_VOICE_CAP, createPrivateRng } = await import(
  "../src/audio/audio_types.js"
);
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { AmbienceDirector } = await import("../src/audio/ambience_director.js");
const { MusicDirector } = await import("../src/audio/music_director.js");
const { AudioBufferLruCache } = await import("../src/audio/sfx_cache.js");
const { ActiveBufferTracker } = await import("../src/audio/sfx_loader.js");
const { CombatSfxMixer } = await import("../src/audio/sfx_mixer.js");
const { CombatRowTracker } = await import("../src/audio/combat_row_state.js");
const { collectFightPreloadStems } = await import("../src/audio/combat_cues.js");
const { createHtmlAudioStreamDeck } = await import("../src/audio/stream_deck.js");
const { ALL_UI_CUE_IDS, AMBIENCE_POOL_FILES } = await import("../src/audio/ui_cues.js");
const {
  AudioRuntime,
  deriveAudioContexts,
  peekAudioRuntime,
  resetAudioRuntime,
} = await import("../src/audio/audio_runtime.js");

function makeParam(initial = 1): AudioParamLike {
  return {
    value: initial,
    setValueAtTime(v) { this.value = v; },
    linearRampToValueAtTime(v) { this.value = v; },
    setTargetAtTime(v) { this.value = v; },
    cancelScheduledValues() {},
    cancelAndHoldAtTime() {},
  };
}

function makeMockPlaybackCtx(initialState: "running" | "suspended" = "running") {
  let disconnectedMedia = 0;
  let started = 0;
  const ctx: {
    currentTime: number;
    state: string;
    readonly destination: { connect(): void; disconnect(): void };
    readonly disconnectedMedia: number;
    readonly started: number;
    createGain: AudioContextLike["createGain"];
    createDynamicsCompressor: AudioContextLike["createDynamicsCompressor"];
    createMediaElementSource: NonNullable<AudioContextLike["createMediaElementSource"]>;
    decodeAudioData(buf: ArrayBuffer): Promise<SfxBufferLike>;
    createBufferSource(): {
      buffer: unknown;
      readonly playbackRate: { value: number };
      onended: (() => void) | null;
      connect(): void;
      disconnect(): void;
      start(): void;
      stop(): void;
    };
    resume(): Promise<void>;
    suspend(): Promise<void>;
    close(): Promise<void>;
  } = {
    currentTime: 1,
    state: initialState,
    destination: { connect() {}, disconnect() {} },
    get disconnectedMedia(): number { return disconnectedMedia; },
    get started(): number { return started; },
    createGain() { return { gain: makeParam(1), connect() {}, disconnect() {} }; },
    createDynamicsCompressor() {
      return {
        threshold: makeParam(-24), knee: makeParam(30), ratio: makeParam(12),
        attack: makeParam(0.003), release: makeParam(0.25),
        connect() {}, disconnect() {},
      };
    },
    createMediaElementSource() {
      return { connect() {}, disconnect() { disconnectedMedia += 1; } };
    },
    async decodeAudioData(buf: ArrayBuffer): Promise<SfxBufferLike> {
      const samples = Math.max(1024, Math.floor(buf.byteLength / 8));
      return { length: samples, numberOfChannels: 2, duration: samples / 48000 };
    },
    createBufferSource() {
      return {
        buffer: null,
        playbackRate: { value: 1 },
        onended: null as (() => void) | null,
        connect() {},
        disconnect() {},
        start() { started += 1; },
        stop() {},
      };
    },
    async resume() { ctx.state = "running"; },
    async suspend() { ctx.state = "suspended"; },
    async close() { ctx.state = "closed"; },
  };
  return ctx;
}

function makeMockDeck(): StreamDeckLike & { playCalls: number } {
  return {
    src: "", loop: false, paused: true, currentTime: 0, duration: 180, volume: 1,
    playCalls: 0, onEnded: null,
    async play() { this.paused = false; this.playCalls += 1; },
    pause() { this.paused = true; },
    stop() { this.paused = true; this.currentTime = 0; this.src = ""; },
    setGain(g: number) { this.volume = g; },
    dispose() { this.onEnded = null; this.stop(); },
  };
}

function makeRow(
  overrides: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">,
): LogRowDto {
  return {
    other: overrides.side === "A" ? "B" : "A",
    hit_kind: "art",
    values: [],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...overrides,
  };
}

function makePlayback(rows: LogRowDto[]): FightPlaybackView {
  return {
    fight_id: "w13-audio-test",
    seed: "1",
    win_code: "A",
    ending: 0,
    duration_ms: 6000,
    side_a: {
      side: "A", person_id: "p1", name: "A", realm_index: 2, portrait_path: null,
      element: "metal", hp_max: 200, qi_max: 120, hp_end: 180, qi_end: 90,
      dealt: 100, healed: 0, ward_paid: 0, down: false, fled: false,
    },
    side_b: {
      side: "B", person_id: "p2", name: "B", realm_index: 2, portrait_path: null,
      element: "fire", hp_max: 200, qi_max: 120, hp_end: 0, qi_end: 10,
      dealt: 20, healed: 0, ward_paid: 0, down: true, fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
  };
}

describe("RC607-P1-11: tribulation_pass stinger and rain follow-up", () => {
  it("starts dawn_of_a_new_realm immediately, survives closing Tribulation screen, then transitions to after_the_tribulation_rain", () => {
    const rt = new AudioRuntime({
      context: makeMockPlaybackCtx("running"),
      useTimers: false,
      attachBrowserEvents: false,
      deckFactory: () => makeMockDeck(),
    });
    rt.configure(audioCfg);
    rt.updateWorldContext({ onTitleScreen: false, season: 0 });
    rt.updateShellContext({ activeFullKind: "tribulation", inTribulation: true });
    const md = rt.getMusicDirector();
    assert.ok(md !== null);
    assert.equal(md.state().activePool, "tribulation");

    assert.equal(rt.playSfx("tribulation_pass"), true);
    assert.equal(md.state().stingerActive, true);
    assert.equal(md.state().currentTrack?.id, "dawn_of_a_new_realm");
    assert.notEqual(rt.getAmbienceDirector()?.getActivePool(), "tribulation_storm");

    // Closing Tribulation screen while stinger plays must NOT cancel stinger or drop follow-up.
    rt.updateShellContext({ activeFullKind: null, inTribulation: false });
    assert.equal(md.state().stingerActive, true);
    assert.equal(md.state().currentTrack?.id, "dawn_of_a_new_realm");

    // Firing stinger ended event transitions smoothly to after_the_tribulation_rain.
    md.notifyTrackEnded();
    assert.equal(md.state().stingerActive, false);
    assert.equal(md.state().currentTrack?.id, "after_the_tribulation_rain");
    rt.dispose();
  });
});

describe("RC607-P1-12 (IC-M4-02): exhaustive 3x3 onTitleScreen truth table", () => {
  it("activates in-world music and ambience ONLY on (false, false) and (undefined, false)", () => {
    const vals: ReadonlyArray<boolean | undefined> = [undefined, false, true];
    for (const sVal of vals) {
      for (const wVal of vals) {
        const shell = sVal === undefined ? {} : { onTitleScreen: sVal };
        const world = wVal === undefined ? {} : { onTitleScreen: wVal };
        const derived = deriveAudioContexts(shell, world);
        const expectInWorld = (sVal === false || sVal === undefined) && wVal === false;
        assert.equal(
          derived.music.inMenu,
          !expectInWorld,
          `music.inMenu mismatch for shell=${String(sVal)}, world=${String(wVal)}`,
        );
        assert.equal(
          derived.ambience.onTitleScreen,
          !expectInWorld,
          `ambience.onTitleScreen mismatch for shell=${String(sVal)}, world=${String(wVal)}`,
        );
      }
    }
  });
});

describe("RC607-P1-16 & RC607-P1-17: CombatRowTracker multi-bar shields & Qi drain isolation", () => {
  it("RC607-P1-16: deducts only soaked (values[7]), never Qi drained (values[9])", () => {
    const tracker = new CombatRowTracker();
    tracker.applyWardRaise("B", makeRow({
      index: 1, t_ms: 100, kind: "effect", side: "B", name: "ward_raise:standing:0",
      values: [100, -1, 0, 100, 1],
    }));
    const hitMixed = tracker.consumeHitWard("B", makeRow({
      index: 2, t_ms: 200, kind: "hit", side: "A", other: "B", name: "strike",
      values: [110, 0, 200, 30, 200, 100, 0, 20, 0, 90],
    }));
    assert.equal(hitMixed.event, "absorb");
    assert.equal(tracker.getSide("B").wardLeft, 80);

    const hitDrainOnly = tracker.consumeHitWard("B", makeRow({
      index: 3, t_ms: 300, kind: "hit", side: "A", other: "B", name: "strike",
      values: [40, 0, 200, 0, 200, 100, 0, 0, 0, 40],
    }));
    assert.equal(hitDrainOnly.event, "absorb");
    assert.equal(tracker.getSide("B").wardLeft, 80);
  });

  it("RC607-P1-17: stacks tal_ward + standing bars by key and prunes expired until_w", () => {
    const tracker = new CombatRowTracker();
    tracker.applyTalWard("A", "tal:golden_seal", 150, 5000, 500);
    tracker.applyWardRaise("A", makeRow({
      index: 1, t_ms: 1000, kind: "effect", side: "A", name: "ward_raise:standing:0",
      values: [40, -1, 0, 40, 1],
    }));
    assert.equal(tracker.getSide("A").wardLeft, 190);
    // Advance past tal_ward until_w = 5000 -> pruned back to standing bar (40).
    tracker.pruneExpiredWards(5100);
    assert.equal(tracker.getSide("A").wardLeft, 40);
  });
});

describe("RC607-P1-18 (IC-M4-05): single-budget combat SFX preload & pinned ui/* immunity", () => {
  it("invokes preloadMany once with explicit preloadStems, stays <= 6 MiB, and evicts 0 ui/* cues", async () => {
    const ctx = makeMockPlaybackCtx("running");
    const rt = new AudioRuntime({
      context: ctx,
      useTimers: false,
      attachBrowserEvents: false,
      deckFactory: () => makeMockDeck(),
      fetchFn: async () => ({ ok: true, arrayBuffer: async () => new ArrayBuffer(256 * 1024) }),
    });
    rt.configure(audioCfg);

    // Preload all 9 UI cues (~256 KiB decoded each = ~2.25 MiB).
    for (const id of ALL_UI_CUE_IDS) {
      await rt.loader.loadAsync(`ui/${id}`);
    }
    let preloadCalls = 0;
    const origPreload = rt.loader.preloadMany.bind(rt.loader);
    rt.loader.preloadMany = (stems: readonly string[]) => {
      preloadCalls += 1;
      origPreload(stems);
    };

    const heavyStems = Array.from({ length: 24 }, (_, i) => `combat/elem/test_heavy_${i}`);
    rt.createCombatSfxMixer(sfxRecipes, { isTribulation: true, preloadStems: heavyStems });
    assert.equal(preloadCalls, 1, "preloadMany must be called exactly once");
    for (const stem of heavyStems) {
      await rt.loader.loadAsync(stem);
    }
    assert.ok(rt.cache.getBytesUsed() <= SFX_CACHE_MAX_BYTES, "cache must stay <= SFX_CACHE_MAX_BYTES");
    for (const id of ALL_UI_CUE_IDS) {
      assert.ok(rt.cache.get(`ui/${id}`) !== null, `pinned ui/${id} must never be evicted`);
    }
    rt.dispose();
  });
});

describe("Wave 13 7B Audio P2/P3 hardening (P2-11..P2-17, P3-09, P3-14, P3-15, P3-22)", () => {
  it("RC607-P2-11: AmbienceDirector honors paused across stepRotation, unlockPlayback, and crossfadeTo", () => {
    const engine = new AudioBusEngine({ context: makeMockPlaybackCtx("running"), autoAttachBrowserListeners: false });
    const decks: Array<ReturnType<typeof makeMockDeck>> = [];
    const amb = new AmbienceDirector({
      config: audioCfg,
      engine,
      rng: createPrivateRng(7),
      poolFiles: AMBIENCE_POOL_FILES,
      useTimers: false,
      deckFactory: () => { const d = makeMockDeck(); decks.push(d); return d; },
    });
    amb.setPaused(true);
    amb.evaluateContext({ season: 0 });
    assert.equal(decks.every((d) => d.playCalls === 0), true, "crossfadeTo must defer play while paused");
    assert.equal(amb.stepRotation(150), false, "stepRotation must no-op while paused");
    amb.unlockPlayback();
    assert.equal(decks.every((d) => d.playCalls === 0), true, "unlockPlayback must no-op while paused");

    amb.setPaused(false);
    assert.ok(decks.some((d) => d.playCalls >= 1), "deferred crossfade plays upon setPaused(false)");
    amb.dispose();
    engine.dispose();
  });

  it("RC607-P2-12: triggerSpecialStinger never mutates lastCtx and skipTrack exits event_special cleanly", () => {
    const engine = new AudioBusEngine({ context: makeMockPlaybackCtx("running"), autoAttachBrowserListeners: false });
    const director = new MusicDirector({
      config: audioCfg, engine, rng: createPrivateRng(9), useTimers: false,
      deckFactory: () => makeMockDeck(),
    });
    director.evaluateContext({ inMenu: false, specialEvent: false });
    assert.match(director.state().activePool, /^map_peace/);

    director.triggerSpecialStinger("dawn_of_a_new_realm", 24, "after_the_tribulation_rain");
    assert.equal(director.state().activePool, "event_special");
    director.skipTrack();
    assert.equal(director.state().stingerActive, false);
    assert.match(director.state().activePool, /^map_peace/, "skipTrack must exit event_special to underlying pool");
    director.dispose();
    engine.dispose();
  });

  it("RC607-P2-13: playTribulationStrike(bossId) plays trib_cloud_strike_impact + boss cue within 2 layers and -5 dB duck", () => {
    const played: string[] = [];
    const stubBuf: SfxBufferLike = { length: 2048, numberOfChannels: 2, duration: 0.1 };
    const mixer = new CombatSfxMixer({
      recipes: sfxRecipes,
      cache: new AudioBufferLruCache(),
      rng: createPrivateRng(3),
      loader: () => stubBuf,
      onVoicePlay: (ev) => { played.push(ev.stem); },
    });
    const res = mixer.playTribulationStrike("tk_na_canh_loi_chuy");
    assert.equal(res.played, true);
    assert.equal(res.layersScheduled, 2);
    assert.equal(res.duckDb, -5);
    assert.ok(played.includes("combat/tribulation/trib_cloud_strike_impact"));
    mixer.step(0.1);
    assert.ok(played.includes("combat/tribulation/boss_tk_na_canh_loi_chuy"));
  });

  it("RC607-P2-15: ActiveBufferTracker enforces 8 SFX / 4 UI caps and cueEpoch cancels stale late loads", async () => {
    const ctx = makeMockPlaybackCtx("running");
    const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
    const tracker = new ActiveBufferTracker();
    const buf: SfxBufferLike = { length: 2048, numberOfChannels: 2, duration: 0.2 };
    for (let i = 0; i < UI_VOICE_CAP + 3; i += 1) {
      tracker.play(engine, "UI", buf);
    }
    assert.equal(tracker.countForBus("UI"), UI_VOICE_CAP);
    for (let i = 0; i < SFX_VOICE_CAP + 4; i += 1) {
      tracker.play(engine, "SFX", buf);
    }
    assert.equal(tracker.countForBus("SFX"), SFX_VOICE_CAP);
    tracker.stopAll();
    engine.dispose();

    // cueEpoch rejects late-load callback if stopAllCues() ran before fetch resolved.
    const resolvers: Array<() => void> = [];
    const ctx2 = makeMockPlaybackCtx("running");
    const rt = new AudioRuntime({
      context: ctx2,
      useTimers: false,
      attachBrowserEvents: false,
      deckFactory: () => makeMockDeck(),
      fetchFn: () => new Promise((resolve) => {
        resolvers.push(() => resolve({ ok: true, arrayBuffer: async () => new ArrayBuffer(2048) }));
      }),
    });
    rt.configure(audioCfg);
    assert.equal(rt.playUi("window_open"), true);
    rt.stopAllCues();
    for (const r of resolvers) r();
    await new Promise((r) => setTimeout(r, 10));
    assert.equal(ctx2.started, 0, "stale late-load callback must be dropped after stopAllCues()");
    rt.dispose();
  });

  it("RC607-P2-16: collectFightPreloadStems normalizes ward_raise:* via parseWardRaiseTag", () => {
    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "effect", side: "A", name: "ward_raise:Golden Bell (Kim Chung Tráo)" }),
      makeRow({ index: 1, t_ms: 150, kind: "effect", side: "B", name: "ward_raise:standing:0" }),
    ]);
    const stems = collectFightPreloadStems(pb, sfxRecipes);
    assert.ok(stems.includes("combat/cinema/ward_raise_bell"));
    assert.ok(stems.includes("combat/cinema/ward_shatter_bell"));
  });

  it("RC607-P2-17 & P3-22: stream_deck defers context/play pre-gesture, calls el.load() and disconnects tracked source", async () => {
    const scope = globalThis as { document?: unknown };
    const origDoc = scope.document;
    let loadCalls = 0;
    let playCalls = 0;
    let ctxCreations = 0;
    const fakeEl = {
      preload: "", crossOrigin: "", loop: false, volume: 1, currentTime: 0, src: "", paused: true, duration: 60,
      addEventListener() {}, removeEventListener() {}, removeAttribute() {},
      load() { loadCalls += 1; },
      pause() { this.paused = true; },
      async play() { playCalls += 1; this.paused = false; },
    };
    scope.document = { createElement: () => fakeEl };
    try {
      const mockCtx = makeMockPlaybackCtx("suspended");
      const engine = new AudioBusEngine({
        contextFactory: () => { ctxCreations += 1; return mockCtx as AudioContextLike; },
        autoAttachBrowserListeners: false,
      });
      const deck = createHtmlAudioStreamDeck(engine, "Music");
      await deck.play();
      assert.equal(ctxCreations, 0, "deck.play() must not create AudioContext before user gesture");
      assert.equal(playCalls, 0, "deck.play() must not call el.play() before AudioContext is running");

      await engine.unlock();
      assert.equal(ctxCreations, 1);
      await deck.play();
      assert.equal(playCalls, 1);
      assert.equal(engine.trackedMediaElementCount(), 1);

      deck.dispose();
      assert.ok(loadCalls >= 1, "dispose() must call el.load()");
      assert.equal(engine.trackedMediaElementCount(), 0);
      assert.equal(mockCtx.disconnectedMedia, 1);
      engine.dispose();
    } finally {
      if (origDoc === undefined) delete scope.document;
      else scope.document = origDoc;
    }
  });

  it("RC607-P3-09, P3-14, P3-15: pause menu ducks Ambience -4 dB, MusicPlayerWidget has 0 raw rgba, peekAudioRuntime is side-effect-free", () => {
    resetAudioRuntime();
    assert.equal(peekAudioRuntime(), null, "peekAudioRuntime must return null without instantiating singleton");

    const rt = new AudioRuntime({
      context: makeMockPlaybackCtx("running"),
      useTimers: false,
      attachBrowserEvents: false,
      deckFactory: () => makeMockDeck(),
    });
    rt.configure(audioCfg);
    rt.updateWorldContext({ onTitleScreen: false, season: 0 });
    rt.updateShellContext({ inPauseMenu: true });
    assert.equal(rt.engine.currentAmbienceDuckDb(), -4);
    assert.ok(Math.abs(rt.engine.snapshot().Ambience.gain / rt.engine.snapshot().Music.gain - 1) < 0.25);
    rt.updateShellContext({ inPauseMenu: false });
    assert.equal(rt.engine.currentAmbienceDuckDb(), 0);
    rt.dispose();

    const widgetSrc = fs.readFileSync(
      path.join(repoRoot, "v2/apps/web/src/audio/MusicPlayerWidget.tsx"),
      "utf8",
    );
    const widgetCode = widgetSrc.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/[^\n]*/g, "");
    assert.equal(widgetCode.includes("rgba("), false);
    assert.equal(widgetCode.includes("var(--ttd-shadow)"), true);
  });
});
