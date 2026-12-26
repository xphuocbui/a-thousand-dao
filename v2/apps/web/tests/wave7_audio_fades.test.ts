/**
 * Wave 9A audio tests: fades that start silent, war/calamity music routing, Dao Do cues,
 * late-loading combat sounds and live level listeners.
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
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const sibling = specifier.slice(0, -3) + ".ts";
      if (fs.existsSync(path.resolve(path.dirname(fileURLToPath(context.parentURL)), sibling))) {
        return nextResolve(sibling, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

import type { AudioContextLike, AudioParamLike } from "../src/audio/audio_engine.js";
import type { StreamDeckLike } from "../src/audio/stream_deck.js";

const { parseAudioConfig, parseSfxRecipes } = await import("../src/audio/audio_types.js");
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { createHtmlAudioStreamDeck } = await import("../src/audio/stream_deck.js");
const { AudioRuntime } = await import("../src/audio/audio_runtime.js");
const { CombatSfxMixer } = await import("../src/audio/sfx_mixer.js");
const { resolveDaoAllocateCue } = await import("../src/audio/dao_do_cues.js");
const { GAME_SFX_PATHS, resolveGameSfxUrl } = await import("../src/audio/ui_cues.js");

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../..");
const readJson = (rel: string): unknown => JSON.parse(fs.readFileSync(path.join(repoRoot, rel), "utf8")) as unknown;
const audioCfg = parseAudioConfig(readJson("assets/data/audio_config.json"));
const sfxRecipes = parseSfxRecipes(readJson("assets/data/sfx_recipes.json"));

interface LoggedParam extends AudioParamLike { readonly log: Array<[kind: string, value: number, time: number]> }

/** Like a real browser before the first rendered block: `.value` stays at its default. */
function makeStaleParam(): LoggedParam {
  const log: LoggedParam["log"] = [];
  return {
    value: 1,
    log,
    setValueAtTime(v: number, t: number) { log.push(["set", v, t]); },
    linearRampToValueAtTime(v: number, t: number) { log.push(["ramp", v, t]); },
    setTargetAtTime(v: number, t: number) { log.push(["target", v, t]); },
    cancelScheduledValues() {},
  };
}

function makeContext(): { ctx: AudioContextLike; gains: LoggedParam[] } {
  const gains: LoggedParam[] = [];
  const node = { connect() {}, disconnect() {} };
  const ctx: AudioContextLike = {
    currentTime: 5,
    state: "running",
    destination: node,
    createGain() { const gain = makeStaleParam(); gains.push(gain); return { ...node, gain }; },
    createDynamicsCompressor() {
      return {
        ...node, threshold: makeStaleParam(), knee: makeStaleParam(), ratio: makeStaleParam(),
        attack: makeStaleParam(), release: makeStaleParam(),
      };
    },
    createMediaElementSource() { return node; },
    async resume() {}, async suspend() {}, async close() {},
  };
  return { ctx, gains };
}

function makePlaybackContext(): { ctx: AudioContextLike; gains: LoggedParam[] } {
  const { ctx, gains } = makeContext();
  const node = { connect() {}, disconnect() {} };
  const playbackCtx = {
    ...ctx,
    async decodeAudioData() {
      return { length: 1024, numberOfChannels: 2, duration: 0.05 };
    },
    createBufferSource() {
      return { ...node, buffer: null, playbackRate: { value: 1 }, onended: null, start() {}, stop() {} };
    },
  };
  return { ctx: playbackCtx, gains };
}

type GainCall = readonly [gain: number, fadeSec: number];

function makeRecordingDeck(calls: GainCall[]): StreamDeckLike {
  return {
    src: "", loop: false, paused: true, currentTime: 0, duration: 180, volume: 1, onEnded: null,
    async play() { this.paused = false; },
    pause() { this.paused = true; },
    stop() { this.paused = true; this.src = ""; },
    setGain(gain: number, fadeSec: number) { this.volume = gain; calls.push([gain, fadeSec]); },
    dispose() {},
  };
}

function makeRuntime(musicCalls: GainCall[] = [], usePlaybackCtx = false) {
  const ctx = usePlaybackCtx ? makePlaybackContext().ctx : makeContext().ctx;
  const rt = new AudioRuntime({
    context: ctx, useTimers: false, attachBrowserEvents: false,
    deckFactory: (bus) => makeRecordingDeck(bus === "Music" ? musicCalls : []),
  });
  rt.configure(audioCfg);
  const music = rt.getMusicDirector();
  assert.ok(music !== null);
  return { rt, music };
}

describe("Wave 9A audio fades and routing", () => {
  it("starts the first deck fade at zero although `gain.value` still reads 1", async () => {
    const scope = globalThis as { document?: unknown };
    const original = scope.document;
    scope.document = {
      createElement: () => ({
        volume: 1, currentTime: 0, src: "", paused: true, duration: 60,
        addEventListener() {}, removeEventListener() {}, removeAttribute() {}, load() {}, pause() {}, async play() {},
      }),
    };
    try {
      const { ctx, gains } = makeContext();
      const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
      engine.ensureContext();
      const deck = createHtmlAudioStreamDeck(engine, "Music");
      deck.setGain(0, 0);
      await deck.play();
      deck.setGain(1, 2);
      const log = gains[gains.length - 1]?.log ?? [];
      assert.deepEqual(log.slice(-2), [["set", 0, 5], ["ramp", 1, 7]], "fade must run 0 to 1, not 1 to 1");
    } finally {
      if (original === undefined) delete scope.document;
      else scope.document = original;
    }
  });

  it("fades in the first music track of a session", () => {
    const calls: GainCall[] = [];
    const { rt } = makeRuntime(calls);
    // Fresh boot starts on the title screen (`menu` pool); the first track fades in from silence.
    const [start, fade] = calls.slice(-2);
    assert.deepEqual(start, [0, 0], "the deck must be silent when it starts");
    assert.equal(fade?.[0], 1);
    assert.equal(fade?.[1], audioCfg.music.fadeSec, "then ramp up over the configured fade");
    // Leaving the title screen crossfades the incoming music deck from silence over fadeSec.
    calls.length = 0;
    rt.updateWorldContext({ onTitleScreen: false, season: 0 });
    const fadeIdx = calls.findIndex(([, sec]) => sec > 0);
    assert.ok(fadeIdx >= 1, "expected fade-in ramp after zeroing the incoming deck");
    assert.deepEqual(calls[fadeIdx - 1], [0, 0], "incoming deck must start at silence");
    assert.deepEqual(calls[fadeIdx], [1, audioCfg.music.fadeSec], "then ramp up over the configured fade");
    rt.dispose();
  });

  it("routes war and calamity from world context, calamity first, and returns to peace", () => {
    const { rt, music } = makeRuntime();
    const wanted = (): string => music.state().pendingPool || music.state().activePool;
    rt.updateWorldContext({ onTitleScreen: false, season: 0 });
    const peace = wanted();
    assert.match(peace, /^map_peace(?:_|$)/);
    rt.updateWorldContext({ atWar: true });
    const war = wanted();
    assert.notEqual(war, peace);
    rt.updateWorldContext({ inCalamity: true });
    const calamity = wanted();
    assert.notEqual(calamity, war, "calamity outranks war");
    rt.updateWorldContext({ inCalamity: false });
    assert.equal(wanted(), war);
    rt.updateWorldContext({ atWar: false });
    assert.match(wanted(), /^map_peace(?:_|$)/, "peace has several pools; any of them will do");
    rt.dispose();
  });

  it("resolves Dao Do allocate and respec cues to files on disk", () => {
    assert.equal(resolveDaoAllocateCue(["mark"]), "sfx_daodo_mark_allocate");
    assert.equal(resolveDaoAllocateCue(["mark", "notable"]), "sfx_daodo_notable_unlock");
    assert.equal(resolveDaoAllocateCue(["notable", "keystone", "mark"]), "sfx_daodo_keystone_awaken");
    for (const cue of [
      "sfx_dao_allocate", "sfx_dao_respec", "sfx_daodo_mark_allocate",
      "sfx_daodo_notable_unlock", "sfx_daodo_keystone_awaken", "sfx_respec_meridian_clear",
    ]) {
      const url = resolveGameSfxUrl(cue);
      assert.ok(url !== null && url.endsWith(".ogg"), `${cue} must resolve`);
      assert.ok(fs.existsSync(path.join(repoRoot, url)), `${cue}: missing ${url}`);
    }
    assert.ok("sfx_respec_meridian_clear" in GAME_SFX_PATHS);
  });

  it("plays a combat sound whose first load finishes in time, but not after stopAll", () => {
    const art = Object.keys(sfxRecipes.arts)[0] ?? "";
    const ready: Array<() => void> = [];
    let played = 0;
    const mixer = new CombatSfxMixer({
      recipes: sfxRecipes,
      loader: (_stem, onReady) => { if (onReady !== undefined) ready.push(onReady); return null; },
      onVoicePlay: () => { played += 1; },
    });
    mixer.playArt(art);
    assert.ok(ready.length > 0);
    assert.equal(played, 0);
    ready[0]?.();
    assert.equal(played, 1, "the first cast must not stay silent");
    mixer.stopAll();
    ready[0]?.();
    assert.equal(played, 1, "a sound from before a scrub must not play");
  });

  it("preloads bounded cinema, death-refusal, and opening tribulation cues within the 6 MiB budget", () => {
    const fetchedNormal: string[] = [];
    const rtNormal = new AudioRuntime({
      context: makePlaybackContext().ctx, useTimers: false, attachBrowserEvents: false,
      deckFactory: () => makeRecordingDeck([]),
      fetchFn: async (url) => { fetchedNormal.push(url); return { ok: false, arrayBuffer: async () => new ArrayBuffer(0) }; },
    });
    rtNormal.configure(audioCfg);
    rtNormal.createCombatSfxMixer(sfxRecipes);
    for (const stem of [
      "cinema_t3_clash_boom", "cinema_ko_finisher_gong", "cinema_climax_tension_pulse",
      "ward_shatter_bell",
    ]) {
      assert.ok(fetchedNormal.some((u) => u.includes(stem)), `normal fight one-shot stem not preloaded: ${stem}`);
    }
    assert.equal(fetchedNormal.some((u) => u.includes("trib_wave_reveal")), false, "normal fights must skip tribulation stems");
    rtNormal.dispose();

    const fetchedTrib: string[] = [];
    const rtTrib = new AudioRuntime({
      context: makePlaybackContext().ctx, useTimers: false, attachBrowserEvents: false,
      deckFactory: () => makeRecordingDeck([]),
      fetchFn: async (url) => { fetchedTrib.push(url); return { ok: false, arrayBuffer: async () => new ArrayBuffer(0) }; },
    });
    rtTrib.configure(audioCfg);
    rtTrib.createCombatSfxMixer(sfxRecipes, { isTribulation: true });
    for (const stem of [
      "cinema_ko_finisher_gong", "cinema_climax_tension_pulse",
      "ward_shatter_bell", "trib_wave_reveal", "trib_cloud_strike_impact",
    ]) {
      assert.ok(fetchedTrib.some((u) => u.includes(stem)), `tribulation opening stem not preloaded: ${stem}`);
    }
    // Keep cinema_t3_clash_boom and late-phase tribulation stems lazy so tribulation preload stays < 6 MiB (R5_H16).
    for (const stem of [
      "cinema_t3_clash_boom", "trib_phase2_manifest", "trib_survived_ascend", "trib_death_fall",
    ]) {
      assert.equal(fetchedTrib.some((u) => u.includes(stem)), false, `tribulation lazy stem must not bloat preload: ${stem}`);
    }
    rtTrib.dispose();
  });

  it("notifies level listeners until they unsubscribe", () => {
    const engine = new AudioBusEngine({ autoAttachBrowserListeners: false });
    let hits = 0;
    const off = engine.subscribeLevels(() => { hits += 1; });
    engine.setBusVolumePct("Music", 40);
    assert.equal(hits, 1);
    off();
    engine.setBusVolumePct("Music", 60);
    assert.equal(hits, 1);
  });
});
