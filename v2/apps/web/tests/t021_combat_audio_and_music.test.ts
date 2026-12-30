/**
 * W4-CL-02 / T-021: combat sounds on the visible impact, revived cues, the music popover hover corridor,
 * and the Settings ducking preference.
 *
 * The playback hook is driven by hand (captured interval + fake `performance.now`), so no test waits.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import ts from "typescript";
import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import type { AudioContextLike, AudioParamLike } from "../src/audio/audio_engine.js";
import type { StreamDeckLike } from "../src/audio/stream_deck.js";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";
import type { UseFightPlaybackParams } from "../src/ui/windows/fight/use_fight_playback.js";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const file of [`${base}.ts`, `${base}.tsx`]) {
        if (fs.existsSync(file)) return nextResolve(pathToFileURL(file).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (!url.startsWith("file:") || !url.endsWith(".tsx")) return nextLoad(url, context);
    const { outputText } = ts.transpileModule(fs.readFileSync(fileURLToPath(url), "utf8"), {
      compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", source: outputText, shortCircuit: true };
  },
});

const { installFakeDom, mountTree, settle, until } = await import("./helpers/fake_dom.js");
installFakeDom();
const g: Record<string, unknown> = globalThis;
const store = new Map<string, string>();
Object.defineProperty(globalThis, "localStorage", {
  configurable: true,
  writable: true,
  value: {
    getItem: (k: string) => store.get(k) ?? null,
    setItem: (k: string, v: string) => { store.set(k, v); },
    removeItem: (k: string) => { store.delete(k); },
  },
});

const DATA = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../../assets/data");
const readData = (file: string): unknown => JSON.parse(fs.readFileSync(path.join(DATA, file), "utf8"));
const vfxRecipes = readData("vfx_recipes.json") as VfxRecipesBundle;
g.fetch = async () => ({ ok: true, json: async () => vfxRecipes, text: async () => "" });

const { parseAudioConfig, parseSfxRecipes, dbToGain } = await import("../src/audio/audio_types.js");
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { AudioRuntime } = await import("../src/audio/audio_runtime.js");
const { CombatSfxMixer } = await import("../src/audio/sfx_mixer.js");
const {
  collectFightPreloadStems, crossesTribulationPhase2, dispatchCombatRowAudio, resetCombatAudioState, resolveMechanicCueSpec,
  syncCombatAudioStateToTime,
} = await import("../src/audio/combat_cues.js");
const { DelayedCueQueue } = await import("../src/audio/delayed_cues.js");
const { AUDIO_DUCKING_STORAGE_KEY, applyAudioDucking, readAudioDuckingPrefs, saveAudioDuckingPrefs } =
  await import("../src/audio/audio_ducking.js");
const { bindMusicVolumePopoverDismiss } = await import("../src/audio/music_popover_dismiss.js");
const { isCoveredByHigherSurface } = await import("../src/ui/input/input_guards.js");
const { playFightAudioWindow, useFightPlayback } = await import("../src/ui/windows/fight/use_fight_playback.js");
const { SettingsAudioDuckingRows } = await import("../src/ui/settings/SettingsAudioDuckingRows.js");
const { SettingsModal } = await import("../src/ui/settings/SettingsModal.js");
const { DEFAULT_SETTINGS } = await import("../src/ui/shell/shared_session.js");
const { L10nStore } = await import("../src/l10n/index.js");
const sfxRecipes = parseSfxRecipes(readData("sfx_recipes.json"));
const audioConfig = parseAudioConfig(readData("audio_config.json"));

const SLOW_ART = "aftershock-slam";
const IMPACT_MS = Math.min(
  ...(vfxRecipes.arts[SLOW_ART]?.beats ?? []).filter((b) => b.kind === "impact").map((b) => b.delay_ms),
);
const HIT_AT = 200;
const DUE = HIT_AT + IMPACT_MS;
const TICK_MS = 50;

function row(index: number, t_ms: number, over: Partial<LogRowDto> = {}): LogRowDto {
  return {
    index, t_ms, kind: "effect", side: "A", other: "B", hit_kind: "", name: "", values: [],
    vfx_recipe_key: null, sfx_cue_key: null, ...over,
  };
}
/** `soaked` > 0 also spends the target's ward. Damage stays light so only the hit cue plays. */
function hit(index: number, t_ms: number, over: Partial<LogRowDto> = {}, targetHp = 190, crit = 0, soaked = 0): LogRowDto {
  return row(index, t_ms, {
    kind: "hit", hit_kind: "phys", name: SLOW_ART, vfx_recipe_key: SLOW_ART,
    values: [10, 10, targetHp, 100, 200, 100, crit, soaked, 0, 0], ...over,
  });
}
const wardRaise = (index: number, left: number): LogRowDto =>
  row(index, 50, { side: "B", other: null, name: "ward_raise:standing:0", values: [left, -1, 0, left, 1] });

function fight(rows: LogRowDto[], bossId = "p2", duration_ms = 4000): FightPlaybackView {
  const side = (id: "A" | "B", person_id: string) => ({
    side: id, person_id, name: person_id, realm_index: 2, portrait_path: null, element: "wood",
    hp_max: 200, qi_max: 150, hp_end: 100, qi_end: 80, dealt: 0, healed: 0, ward_paid: 0, down: false, fled: false,
  });
  return {
    fight_id: "t021", seed: "1", win_code: "A", ending: 0, duration_ms,
    side_a: side("A", "p1"), side_b: side("B", bossId), log_rows: rows,
    autopsy: [], missed_casts: [], vfx_recipe_keys: [], sfx_cue_keys: [],
  };
}

type Mixer = InstanceType<typeof CombatSfxMixer>;

/** A real mixer plus a log of the cues it is told to play, stamped with fight time. */
function makeMixer(clock: () => number) {
  const heard: Array<{ cue: string; at: number }> = [];
  let sharedStops = 0;
  const log = (cue: string): void => { heard.push({ cue, at: Math.round(clock()) }); };
  const mixer: Mixer = new CombatSfxMixer({
    recipes: sfxRecipes, rng: () => 0.5, onStopAllCues: () => { sharedStops += 1; },
  });
  const ward = mixer.playWardEvent.bind(mixer);
  mixer.playWardEvent = (id, ev) => { log(`ward:${ev}`); return ward(id, ev); };
  const mechanic = mixer.playMechanicCue.bind(mixer);
  mixer.playMechanicCue = (kind) => { log(kind); return mechanic(kind); };
  const transition = mixer.playTribulationTransition.bind(mixer);
  mixer.playTribulationTransition = (cue) => { log(cue); return transition(cue); };
  return { mixer, heard, log, sharedStops: () => sharedStops };
}

/** Plays `[0, toMs]` in fight-time steps, stamping each cue with the end of the step it fired in. */
function playThrough(pb: FightPlaybackView, toMs: number, stepMs = TICK_MS, recipes: VfxRecipesBundle | null = vfxRecipes) {
  let now = 0;
  let last = -1;
  const rig = makeMixer(() => now);
  const run = (until_: number): void => {
    while (now < until_) {
      const fromMs = now;
      now = Math.min(until_, now + stepMs);
      last = playFightAudioWindow({
        mixer: rig.mixer, playback: pb, recipes, fromMs, toMs: now, lastRowIndex: last, onGameSfx: rig.log,
      });
    }
  };
  run(toMs);
  return {
    ...rig, run,
    seek(t: number): void {
      rig.mixer.setScrubbing(true);
      rig.mixer.setScrubbing(false);
      resetCombatAudioState(rig.mixer, pb);
      last = syncCombatAudioStateToTime(rig.mixer, pb, t);
      now = t;
    },
  };
}
/** Unmounts whatever a failed test left mounted, so one failure cannot leak into the next test. */
const mounted: Array<{ readonly unmount: () => void }> = [];
afterEach(() => { for (const tree of mounted.splice(0)) tree.unmount(); });
const cues = (heard: ReadonlyArray<{ cue: string }>): string[] => heard.map((h) => h.cue);
const count = (heard: ReadonlyArray<{ cue: string }>, cue: string): number => heard.filter((h) => h.cue === cue).length;

describe("T-021 impact-synced combat cues", () => {
  it("uses an art whose impact is well after its row", () => {
    assert.ok(Number.isFinite(IMPACT_MS) && IMPACT_MS > 4 * TICK_MS, `impact delay ${IMPACT_MS}`);
  });

  for (const [cue, crit] of [["combat_hit", 0], ["combat_crit", 1]] as const) {
    it(`holds ${cue} for impactDelayMs`, () => {
      const p = playThrough(fight([hit(0, HIT_AT, {}, 190, crit)]), DUE - 1);
      assert.equal(p.mixer.pendingCueCount(), 1);
      assert.equal(count(p.heard, cue), 0);
      p.run(DUE);
      assert.deepEqual(p.heard, [{ cue, at: DUE }]);
      assert.equal(p.mixer.pendingCueCount(), 0);
    });
  }

  it("plays on the row while the VFX recipes are still loading", () => {
    const p = playThrough(fight([hit(0, HIT_AT)]), HIT_AT, TICK_MS, null);
    assert.deepEqual(p.heard, [{ cue: "combat_hit", at: HIT_AT }]);
  });

  it("delays a ward shatter, and an absorb only when the row has its own recipe", () => {
    const shatter = playThrough(fight([wardRaise(0, 10), hit(1, HIT_AT, {}, 190, 0, 10)]), DUE);
    assert.deepEqual(shatter.heard.filter((h) => h.cue === "ward:shatter"), [{ cue: "ward:shatter", at: DUE }]);

    const absorb = playThrough(fight([wardRaise(0, 90), hit(1, HIT_AT, {}, 190, 0, 10)]), DUE);
    assert.deepEqual(absorb.heard.filter((h) => h.cue === "ward:absorb"), [{ cue: "ward:absorb", at: DUE }]);

    const plain = playThrough(fight([wardRaise(0, 90), hit(1, HIT_AT, { vfx_recipe_key: null }, 190, 0, 10)]), DUE);
    assert.deepEqual(plain.heard.filter((h) => h.cue === "ward:absorb"), [{ cue: "ward:absorb", at: HIT_AT }]);
  });

  it("plays the last blow at the end of the fight when its impact would land after it", () => {
    const end = HIT_AT + 100;
    const p = playThrough(fight([hit(0, HIT_AT)], "p2", end), end);
    assert.deepEqual(p.heard, [{ cue: "combat_hit", at: end }]);
  });

  it("keeps fight-time order inside one long tick", () => {
    const quick = row(1, DUE + 50, { kind: "effect", side: "A", name: "ward_raise:standing:0", values: [5, -1, 0, 5, 1] });
    const p = playThrough(fight([hit(0, HIT_AT), quick]), 4000, 4000);
    assert.deepEqual(cues(p.heard), ["combat_hit", "ward:raise"]);
  });

  it("never fires from the mixer's wall-clock step", () => {
    const p = playThrough(fight([hit(0, HIT_AT)]), HIT_AT);
    for (let i = 0; i < 100; i += 1) p.mixer.step(0.1);
    assert.deepEqual(p.heard, []);
    assert.equal(p.mixer.pendingCueCount(), 1);
  });

  it("drops pending cues on stopAllCues() and on scrub, and stops cues already ringing", () => {
    for (const stop of [(m: Mixer) => m.stopAllCues(), (m: Mixer) => m.setScrubbing(true)]) {
      const p = playThrough(fight([hit(0, HIT_AT)]), HIT_AT);
      assert.equal(p.mixer.pendingCueCount(), 1);
      stop(p.mixer);
      assert.equal(p.mixer.pendingCueCount(), 0);
      assert.equal(p.sharedStops(), 1);
      p.run(2000);
      assert.deepEqual(p.heard, []);
    }
  });

  it("replays the cue after seeking back before the hit", () => {
    const p = playThrough(fight([hit(0, HIT_AT)]), HIT_AT);
    p.seek(0);
    p.run(DUE);
    assert.deepEqual(p.heard, [{ cue: "combat_hit", at: DUE }]);
  });

  it("plays a cue with a broken due time on the next advance instead of never", () => {
    for (const bad of [Number.NaN, Infinity, -Infinity]) {
      const queue = new DelayedCueQueue();
      let fired = 0;
      queue.schedule(bad, () => { fired += 1; });
      queue.advanceTo(Number.NaN);
      assert.equal(fired, 0, `${bad}: a broken clock fires nothing`);
      assert.equal(queue.count(), 1, `${bad}: and drops nothing`);
      queue.advanceTo(0);
      assert.equal(fired, 1, `${bad}`);
      assert.equal(queue.count(), 0, `${bad}`);
    }
  });

  it("plays a hit at once when its impact delay or row time is broken", () => {
    for (const [t, delay] of [[HIT_AT, Infinity], [HIT_AT, Number.NaN], [Number.NaN, 100]] as const) {
      const { mixer, heard, log } = makeMixer(() => 0);
      const blow = hit(0, t);
      dispatchCombatRowAudio(mixer, blow, fight([blow]), log, delay);
      assert.deepEqual(cues(heard), ["combat_hit"], `t ${t}, delay ${delay}`);
      assert.equal(mixer.pendingCueCount(), 0);
    }
  });
});

describe("T-021 playback hook", () => {
  const realSetInterval = globalThis.setInterval;
  const realNow = performance.now.bind(performance);
  let wall = 0;
  let tick: (() => void) | null = null;

  beforeEach(() => {
    wall = realNow();
    performance.now = () => wall;
    g.setInterval = (cb: () => void, ms: number) => {
      if (ms !== 33) return realSetInterval(cb, ms);
      tick = cb;
      return 0;
    };
  });
  afterEach(() => {
    performance.now = realNow;
    g.setInterval = realSetInterval;
    tick = null;
  });

  async function mountFight(speed: 1 | 2, over: Partial<UseFightPlaybackParams> = {}) {
    const tMsRef = { current: 0 };
    const rig = makeMixer(() => tMsRef.current);
    const sfxRef: { current: Mixer | null } = { current: rig.mixer };
    const playingRef = { current: true };
    const noop = (): void => undefined;
    const params: UseFightPlaybackParams = {
      tab: "fight", playing: true, isEnded: false, showVerdict: false, logOpen: false, autopsyOpen: false,
      isPlayerA: true, speed, autoPace: false,
      playbackRef: { current: fight([hit(0, HIT_AT)]) }, playingRef, speedRef: { current: speed },
      autoPaceRef: { current: false }, tMsRef, lastAudioRowRef: { current: -1 }, endSfxPlayedRef: { current: false },
      sfxRef, fightSceneRef: { current: null },
      setTMs: noop, setPlaying: noop, setPaceMult: noop, setLogOpen: noop, setAutopsyOpen: noop,
      setAutopsyDismissedAtEnd: noop, setTab: noop, playSfxIfUnmuted: rig.log,
      handleTogglePlay: noop, handleRestart: noop, handleSelectSpeed: noop, handleBackToMap: noop,
      handleSkipToEnd: noop, handleStepBeat: noop, handleToggleAutoPace: noop, handleToggleMute: noop,
      ...over,
    };
    const Harness = (): null => { useFightPlayback(params); return null; };
    const tree = await mountTree(createElement(Harness));
    mounted.push(tree);
    await until(() => tick !== null, "the playback interval");
    await settle(5); // recipe promise
    const run = (ticks: number): void => {
      for (let i = 0; i < ticks; i += 1) { wall += TICK_MS; tick?.(); }
    };
    return { ...rig, tree, tMsRef, sfxRef, playingRef, run };
  }

  for (const speed of [1, 2] as const) {
    it(`lands the hit on the impact at ${speed}x`, async () => {
      const f = await mountFight(speed);
      const stepMs = TICK_MS * speed;
      const ticksToImpact = Math.ceil(DUE / stepMs);
      f.run(ticksToImpact - 1);
      assert.equal(count(f.heard, "combat_hit"), 0);
      f.run(2);
      assert.deepEqual(cues(f.heard), ["combat_hit"]);
      const [at = -1] = f.heard.map((h) => h.at);
      // The hook updates `tMsRef` after the audio window, so the stamp is the start of the firing tick.
      assert.ok(at <= DUE && at >= DUE - stepMs - 1, `${speed}x fired in the tick from ${at}, due ${DUE}`);
      f.tree.unmount();
    });
  }

  it("holds the hit through a pause and plays it once on resume", async () => {
    const f = await mountFight(1);
    f.run(HIT_AT / TICK_MS + 1);
    assert.equal(f.mixer.pendingCueCount(), 1);
    // What `FightScreen` does on pause.
    f.playingRef.current = false;
    f.mixer.setScrubbing(false);
    f.mixer.stopAll();
    const pausedAt = f.tMsRef.current;
    f.run(100);
    assert.equal(f.tMsRef.current, pausedAt);
    assert.deepEqual(f.heard, []);
    f.playingRef.current = true;
    f.run(Math.ceil(IMPACT_MS / TICK_MS) + 1);
    assert.deepEqual(cues(f.heard), ["combat_hit"]);
    f.tree.unmount();
  });

  it("drops the pending hit on exit even after the session cleared its mixer ref", async () => {
    const f = await mountFight(1);
    f.run(HIT_AT / TICK_MS + 1);
    assert.equal(f.mixer.pendingCueCount(), 1);
    f.sfxRef.current = null;
    f.tree.unmount();
    await until(() => f.mixer.pendingCueCount() === 0, "stopAllCues on unmount");
    assert.deepEqual(f.heard, []);
  });

  it("times the hit from the recipes the stage draws with, not only the shared bundle", async () => {
    const delay_ms = 450;
    assert.ok(delay_ms < IMPACT_MS - TICK_MS, "the override must be told apart from the shared recipe");
    const art = vfxRecipes.arts[SLOW_ART];
    assert.ok(art !== undefined);
    const extended: VfxRecipesBundle = {
      ...vfxRecipes,
      arts: { ...vfxRecipes.arts, [SLOW_ART]: { ...art, beats: art.beats.map((b) => (b.kind === "impact" ? { ...b, delay_ms } : b)) } },
    };
    for (const [recipes, due] of [[extended, HIT_AT + delay_ms], [null, DUE]] as const) {
      const f = await mountFight(1, { getVfxRecipes: () => recipes });
      f.run(Math.ceil(due / TICK_MS) - 1);
      assert.equal(count(f.heard, "combat_hit"), 0, `before ${due}`);
      f.run(2);
      assert.equal(count(f.heard, "combat_hit"), 1, `by ${due}`);
      f.tree.unmount();
    }
  });

  it("stops shared hit cues too when the fight is swapped or closed", () => {
    const src = (file: string): string =>
      fs.readFileSync(path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../src/ui/windows/fight", file), "utf8");
    assert.match(src("FightScreen.tsx"), /const ensureMixerForPlayback = [^\n]*\n\s*sfxRef\.current\?\.stopAllCues\(\);/);
    assert.match(src("use_fight_session.ts"), /sfxRef\.current\?\.stopAllCues\(\);\n\s*sfxRef\.current = null;/);
  });
});

describe("T-021 revived cues", () => {
  const BOSS = "tk_na_canh_loi_chuy";
  const PHASE2 = "trib_phase2_manifest";
  const bossHits = [hit(0, 200, {}, 150), hit(1, 1200, {}, 100), hit(2, 2200, {}, 60)];

  it("manifests phase 2 once, right after the hit cue of the blow that takes the boss to half health", () => {
    const p = playThrough(fight(bossHits, BOSS), 4000, 1);
    const at = 1200 + IMPACT_MS;
    assert.deepEqual(p.heard.filter((h) => h.cue === PHASE2), [{ cue: PHASE2, at }]);
    assert.deepEqual(cues(p.heard.filter((h) => h.at === at)), ["combat_hit", PHASE2]);
  });

  it("manifests at once when the boss loses the health on the row itself", () => {
    const burn = row(1, 1200, { kind: "tick", name: SLOW_ART, vfx_recipe_key: SLOW_ART, values: [10, 10, 100, 100] });
    // The boss pays 50 of its own health to cast; this art's impact is on the player.
    const selfPay = row(1, 1200, { kind: "art", side: "B", other: "A", name: SLOW_ART, vfx_recipe_key: SLOW_ART, values: [10, 100, 100] });
    for (const cross of [burn, selfPay]) {
      const p = playThrough(fight([hit(0, 200, {}, 150), cross], BOSS), 4000);
      assert.deepEqual(p.heard.filter((h) => h.cue === PHASE2), [{ cue: PHASE2, at: 1200 }], cross.kind);
    }
  });

  it("knows a boss by its look flags when it has no tk_ id or strike rows", () => {
    const plain = fight(bossHits);
    const looks = [{ is_tribulation: true }, { boss_id: "tk_huyen_bang_loi" }];
    for (const look of looks) {
      const pb: FightPlaybackView = { ...plain, side_b: { ...plain.side_b, person_id: null, name: "Huyền Băng Lôi Kiếp", ...look } };
      const what = JSON.stringify(look);
      assert.equal(count(playThrough(pb, 4000).heard, PHASE2), 1, what);
      assert.equal(collectFightPreloadStems(pb, sfxRecipes).some((s) => s.includes(PHASE2)), true, what);
    }
    const bossOnA: FightPlaybackView = {
      ...plain, side_a: { ...plain.side_a, is_tribulation: true },
      log_rows: bossHits.map((r) => ({ ...r, side: "B", other: "A" })),
    };
    assert.equal(count(playThrough(bossOnA, 4000).heard, PHASE2), 1, "boss on side A");
  });

  it("does not report a phase 2 crossing for an ordinary duel", () => {
    const blow = hit(0, 200, {}, 90);
    for (const [pb, expected] of [[fight([blow]), false], [fight([blow], BOSS), true]] as const) {
      const { mixer, log } = makeMixer(() => 0);
      dispatchCombatRowAudio(mixer, blow, pb, log);
      assert.equal(crossesTribulationPhase2(mixer, pb), expected);
    }
  });

  it("re-arms phase 2 only when scrubbed back above half health", () => {
    const p = playThrough(fight(bossHits, BOSS), 4000);
    p.seek(1500);
    p.run(4000);
    assert.equal(count(p.heard, PHASE2), 1);
    p.seek(500);
    p.run(4000);
    assert.equal(count(p.heard, PHASE2), 2);
  });

  it("stays silent in an ordinary duel and when the boss dies from above half", () => {
    assert.equal(count(playThrough(fight(bossHits), 4000).heard, PHASE2), 0);
    assert.equal(count(playThrough(fight([hit(0, 200, {}, 0)], BOSS), 4000).heard, PHASE2), 0);
  });

  const star = (i: number): LogRowDto => row(i, 100 * (i + 1), { name: "handle-star", other: null });
  const stars = (from: number, n: number): LogRowDto[] => Array.from({ length: n }, (_, k) => star(from + k));
  const handle = (i: number, name: string, kind = "effect"): LogRowDto => row(i, 100 * (i + 1), { name, kind, other: null });

  it("plays dipper_7 on the seventh star and not on later ones", () => {
    const p = playThrough(fight(stars(0, 9)), 4000);
    assert.deepEqual(p.heard.filter((h) => h.cue === "dipper_7"), [{ cue: "dipper_7", at: 700 }]);
  });

  it("follows lost, broken and spent stars", () => {
    const sevenths = (rows: LogRowDto[]): number[] =>
      playThrough(fight(rows), 4000).heard.filter((h) => h.cue === "dipper_7").map((h) => h.at);
    assert.deepEqual(sevenths([...stars(0, 6), handle(6, "handle-lose-order"), ...stars(7, 6)]), []);
    assert.deepEqual(sevenths([...stars(0, 6), handle(6, "handle-east-broken"), ...stars(7, 4)]), [1100]);
    assert.deepEqual(sevenths([...stars(0, 7), handle(7, "the-handle-points-east", "empower"), ...stars(8, 7)]), [700, 1500]);
  });

  it("preloads each stem only for a fight that will play it", () => {
    const dipper = resolveMechanicCueSpec("dipper_7")?.stem ?? "missing";
    const has = (pb: FightPlaybackView, isTribulation: boolean, part: string): boolean =>
      collectFightPreloadStems(pb, sfxRecipes, { isTribulation }).some((s) => s.includes(part));
    assert.equal(has(fight(stars(0, 7)), false, dipper), true);
    assert.equal(has(fight(stars(0, 6)), false, dipper), false);
    assert.equal(has(fight(bossHits, BOSS), true, PHASE2), true);
    assert.equal(has(fight(bossHits.slice(0, 1), BOSS), true, PHASE2), false);
  });
});

describe("T-021 music popover hover corridor", () => {
  /** Binds the popover over a DOM where only `open` test ids exist; `mount()` reports a DOM change. */
  function withPopover(run: (h: { open: Set<string>; mount: () => void; press: (target: unknown) => void; closed: () => number }) => void): void {
    const doc = g.document as Record<string, unknown>;
    const saved = { query: doc.querySelector, add: doc.addEventListener, mo: g.MutationObserver };
    const open = new Set<string>();
    let mutated: (() => void) | null = null;
    let onPress: ((ev: { target: unknown }) => void) | null = null;
    let closed = 0;
    doc.querySelector = (selector: string) =>
      [...open].some((id) => selector.includes(`[data-testid="${id}"]`)) ? {} : null;
    doc.addEventListener = (type: string, cb: (ev: { target: unknown }) => void) => { if (type === "pointerdown") onPress = cb; };
    g.MutationObserver = class { constructor(cb: () => void) { mutated = cb; } observe(): void {} disconnect(): void {} };
    try {
      const cleanup = bindMusicVolumePopoverDismiss({ onClose: () => { closed += 1; }, isInsidePopover: () => false });
      run({ open, mount: () => mutated?.(), press: (target) => onPress?.({ target }), closed: () => closed });
      cleanup();
    } finally {
      doc.querySelector = saved.query;
      doc.addEventListener = saved.add;
      g.MutationObserver = saved.mo;
    }
  }

  it("stays open when its own 300 ms hover tooltip mounts", () => {
    withPopover(({ open, mount, closed }) => {
      open.add("tooltip-layer");
      mount();
      assert.equal(closed(), 0);
      assert.equal(isCoveredByHigherSurface(), true, "Escape still belongs to the tooltip");
      assert.equal(isCoveredByHigherSurface({ ignoreTooltips: true }), false);
    });
  });

  it("still closes under a real covering surface", () => {
    for (const cover of ["settings-modal", "full-screen-host"]) {
      withPopover(({ open, mount, closed }) => {
        open.add("tooltip-layer").add(cover);
        mount();
        assert.equal(closed(), 1, cover);
      });
    }
  });

  it("closes on an outside press but not on a press inside the tooltip card", () => {
    withPopover(({ press, closed }) => {
      press({ closest: (s: string) => (s.includes("tooltip-layer") ? {} : null) });
      assert.equal(closed(), 0);
      press({ closest: () => null });
      assert.equal(closed(), 1);
    });
  });

  it("reads a pressed text node through its parent element", () => {
    withPopover(({ press, closed }) => {
      press({ nodeType: 3, parentElement: { closest: (s: string) => (s.includes("tooltip-layer") ? {} : null) } });
      assert.equal(closed(), 0, "text inside the tooltip card");
      press({ nodeType: 3, parentElement: { closest: () => null } });
      assert.equal(closed(), 1, "text elsewhere");
      press({ nodeType: 3, parentElement: null });
      assert.equal(closed(), 2, "detached text");
    });
  });
});

describe("T-021 Settings audio ducking", () => {
  const near = (a: number, b: number, what: string): void => assert.ok(Math.abs(a - b) < 1e-6, `${what}: ${a} vs ${b}`);

  function audioContext(): AudioContextLike {
    const param = (value: number): AudioParamLike => ({
      value,
      setValueAtTime(v: number) { this.value = v; },
      linearRampToValueAtTime(v: number) { this.value = v; },
      setTargetAtTime(v: number) { this.value = v; },
      cancelScheduledValues() {},
      cancelAndHoldAtTime() {},
    });
    const node = { connect() {}, disconnect() {} };
    return {
      currentTime: 0, state: "running", destination: node,
      createGain: () => ({ gain: param(1), ...node }),
      createDynamicsCompressor: () => ({
        threshold: param(-24), knee: param(30), ratio: param(12), attack: param(0.003), release: param(0.25), ...node,
      }),
      async resume() {}, async suspend() {}, async close() {},
    };
  }
  const silentDeck = (): StreamDeckLike => ({
    src: "", loop: false, paused: true, currentTime: 0, duration: 180, volume: 1, onEnded: null,
    async play() { this.paused = false; },
    pause() { this.paused = true; },
    stop() { this.paused = true; },
    setGain(gain: number) { this.volume = gain; },
    dispose() {},
  });
  /** The gain the browser applies to music on top of its volume slider. */
  const musicDuckGain = (engine: InstanceType<typeof AudioBusEngine>): number =>
    (Reflect.get(engine, "duckGains") as { Music: { gain: { value: number } } }).Music.gain.value;
  const makeEngine = () => new AudioBusEngine({ context: audioContext(), autoAttachBrowserListeners: false });

  beforeEach(() => store.clear());

  it("scales the live music duck gain, also mid-duck", () => {
    const engine = makeEngine();
    engine.duckMusic(-6, 2);
    near(musicDuckGain(engine), dbToGain(-6), "full strength");
    applyAudioDucking(engine, { enabled: true, strengthPct: 50 });
    near(musicDuckGain(engine), dbToGain(-3), "half strength");
    near(engine.currentMusicDuckDb(), -3, "reported duck");
    applyAudioDucking(engine, { enabled: false, strengthPct: 50 });
    near(musicDuckGain(engine), 1, "off");
    engine.duckMusic(-8, 2);
    near(musicDuckGain(engine), 1, "off holds for a new duck");
  });

  it("ducks music from a real combat art, and not at all when turned off", () => {
    for (const enabled of [true, false]) {
      const engine = makeEngine();
      applyAudioDucking(engine, { enabled, strengthPct: 100 });
      const mixer = new CombatSfxMixer({ recipes: sfxRecipes, engine, rng: () => 0.5 });
      mixer.playArt(SLOW_ART, { tier: 3, element: "earth" });
      if (enabled) assert.ok(musicDuckGain(engine) < 0.95, `gain ${musicDuckGain(engine)}`);
      else near(musicDuckGain(engine), 1, "off");
    }
  });

  it("ducks music under event cues, using the preference saved before launch", () => {
    const launch = () => {
      const rt = new AudioRuntime({
        context: audioContext(), useTimers: false, attachBrowserEvents: false, deckFactory: silentDeck,
        fetchFn: async () => ({ ok: false, arrayBuffer: async () => new ArrayBuffer(0) }),
      });
      rt.configure(audioConfig);
      return rt;
    };
    const loud = launch();
    assert.equal(loud.playSfx("event_open"), true);
    near(musicDuckGain(loud.engine), dbToGain(-4), "default");
    saveAudioDuckingPrefs(loud.engine, { enabled: false, strengthPct: 60 });
    near(musicDuckGain(loud.engine), 1, "turned off live");
    const next = launch();
    next.playSfx("event_open");
    near(musicDuckGain(next.engine), 1, "off after relaunch");
  });

  it("falls back to full ducking on missing, broken or out-of-range storage", () => {
    assert.deepEqual(readAudioDuckingPrefs(), { enabled: true, strengthPct: 100 });
    store.set(AUDIO_DUCKING_STORAGE_KEY, "{oops");
    assert.deepEqual(readAudioDuckingPrefs(), { enabled: true, strengthPct: 100 });
    store.set(AUDIO_DUCKING_STORAGE_KEY, '{"enabled":false,"strengthPct":900}');
    assert.deepEqual(readAudioDuckingPrefs(), { enabled: false, strengthPct: 100 });
  });

  it("lets the Settings switch turn the duck off, save it, and hide the slider", async () => {
    const engine = makeEngine();
    engine.duckMusic(-6, 2);
    const tree = await mountTree(createElement(SettingsAudioDuckingRows, {
      engine, tx: (en: string) => en, onOff: (v: boolean) => (v ? "On" : "Off"),
    }));
    await until(() => tree.find("slider-audio-ducking") !== null, "the ducking rows");
    tree.click("btn-settings-ducking");
    await until(() => tree.find("slider-audio-ducking") === null, "the slider to hide");
    near(musicDuckGain(engine), 1, "switch off");
    assert.equal(readAudioDuckingPrefs().enabled, false);
    tree.unmount();
  });

  // `SettingsModal` portals to `document.body`, outside the container `tree.find()` searches.
  interface BodyNode {
    findByAttribute(name: string, value?: string): BodyNode | null;
    getAttribute(name: string): string | null;
    hasAttribute(name: string): boolean;
    readonly parentNode: BodyNode | null;
    readonly textContent: string;
    value?: string;
  }
  const isBodyNode = (v: unknown): v is BodyNode =>
    typeof v === "object" && v !== null && typeof Reflect.get(v, "findByAttribute") === "function";
  const inBody = (testId: string, attr = "data-testid"): BodyNode | null => {
    const body: unknown = document.body;
    assert.ok(isBodyNode(body), "installFakeDom() supplies document.body");
    return body.findByAttribute(attr, testId);
  };
  /** Calls a React handler of a mounted element, as the browser event would. */
  const fireInBody = (testId: string, handler: string, ev: unknown = {}, attr?: string): void => {
    const el = inBody(testId, attr);
    assert.ok(el !== null, `missing ${testId}`);
    const key = Object.keys(el).find((k) => k.startsWith("__reactProps$"));
    assert.ok(key !== undefined, `no React props on ${testId}`);
    const fn = (Reflect.get(el, key) as Record<string, unknown>)[handler];
    assert.ok(typeof fn === "function", `no ${handler} on ${testId}`);
    fn(ev);
  };
  const SWITCH = "btn-settings-ducking";
  const SLIDER = "slider-audio-ducking";
  const RESET = "btn-settings-reset-defaults";
  const DEFAULTS = { enabled: true, strengthPct: 100 };
  const sliderReads = (pct: number): boolean => inBody(SLIDER)?.parentNode?.textContent.endsWith(`${pct}%`) === true;
  const drag = (pct: number): void => fireInBody(SLIDER, "onChange", { target: { value: String(pct) } });

  type DuckEngine = ReturnType<typeof makeEngine>;
  async function mountSettings(engine: DuckEngine, busy = false) {
    const tree = await mountTree(createElement(SettingsModal, {
      open: true, settings: DEFAULT_SETTINGS, summary: null, worldSeed: "7", audioEngine: engine,
      l10n: new L10nStore(), busy, onPatchSettings: () => undefined, onClose: () => undefined,
    }));
    mounted.push(tree);
    await until(() => inBody(RESET) !== null && inBody(SWITCH) !== null, "the Settings portal");
    return tree;
  }
  const typeFilter = (text: string): void => {
    const input = inBody("settings-filter-input", "id");
    assert.ok(input !== null, "missing the filter box");
    input.value = text;
    fireInBody("settings-filter-input", "onInput", {}, "id");
  };
  async function confirmReset(): Promise<void> {
    fireInBody(RESET, "onClick");
    await until(() => inBody(RESET)?.textContent === "Confirm Reset?", "the armed reset");
    fireInBody(RESET, "onClick");
  }
  const assertDefaults = (engine: DuckEngine, what: string): void => {
    assert.deepEqual(readAudioDuckingPrefs(), DEFAULTS, `${what}: saved`);
    near(musicDuckGain(engine), dbToGain(-6), `${what}: live gain`);
    near(engine.currentMusicDuckDb(), -6, `${what}: reported duck`);
  };

  it("resets ducking with the rest of Settings: mid-drag, turned off, and after closing", async () => {
    const engine = makeEngine();
    engine.duckMusic(-6, 2);
    saveAudioDuckingPrefs(engine, { enabled: true, strengthPct: 25 });
    near(musicDuckGain(engine), dbToGain(-1.5), "25% before");
    const tree = await mountSettings(engine);
    assert.ok(sliderReads(25), "slider starts at the saved level");

    drag(40);
    await until(() => sliderReads(40), "the dragged level");
    near(musicDuckGain(engine), dbToGain(-2.4), "40% while dragging");
    await confirmReset();
    await until(() => sliderReads(100), "the slider back at 100%");
    assertDefaults(engine, "reset mid-drag");

    fireInBody(SWITCH, "onClick");
    await until(() => inBody(SLIDER) === null, "the slider to hide");
    near(musicDuckGain(engine), 1, "ducking off");
    assert.equal(readAudioDuckingPrefs().enabled, false);
    await confirmReset();
    await until(() => inBody(SWITCH)?.getAttribute("data-checked") === "true" && sliderReads(100), "the switch back on");
    assertDefaults(engine, "reset while off");

    tree.unmount();
    await settle(20);
    assertDefaults(engine, "after closing");
  });

  it("does not bring a dragged level back when Settings closes in the same tick as the reset", async () => {
    const engine = makeEngine();
    engine.duckMusic(-6, 2);
    const tree = await mountSettings(engine);
    drag(40);
    await until(() => sliderReads(40), "the dragged level");
    await confirmReset();
    tree.unmount();
    await settle(20);
    assert.equal(inBody(SWITCH), null);
    assertDefaults(engine, "same-tick close");
  });

  it("resets ducking while a search hides the audio rows", async () => {
    const engine = makeEngine();
    engine.duckMusic(-6, 2);
    saveAudioDuckingPrefs(engine, { enabled: false, strengthPct: 30 });
    const tree = await mountSettings(engine);
    typeFilter("tooltip");
    await until(() => inBody(SWITCH) === null, "the audio rows to hide");
    await confirmReset();
    assertDefaults(engine, "reset while hidden");
    tree.unmount();
  });

  it("finds the ducking rows by what they are called, in each language", async () => {
    const tree = await mountSettings(makeEngine());
    for (const term of ["duck", "lower", "strength", "giảm nhạc", "mức giảm", "压低", "强度", "压低强度"]) {
      typeFilter("zzz");
      await until(() => inBody(SWITCH) === null, "everything to hide");
      typeFilter(term);
      await until(() => inBody(SWITCH) !== null, `the ducking rows for "${term}"`);
    }
    tree.unmount();
  });

  it("saves the level being heard when Settings closes or filters it away mid-drag", async () => {
    for (const leave of ["close", "filter"] as const) {
      store.clear();
      const engine = makeEngine();
      engine.duckMusic(-6, 2);
      const tree = await mountSettings(engine);
      drag(35);
      await until(() => sliderReads(35), "the dragged level");
      assert.deepEqual(readAudioDuckingPrefs(), DEFAULTS, "a drag alone saves nothing");
      if (leave === "close") tree.unmount();
      else typeFilter("tooltip");
      await until(() => inBody(SWITCH) === null, "the rows to unmount");
      await settle(20);
      assert.deepEqual(readAudioDuckingPrefs(), { enabled: true, strengthPct: 35 }, leave);
      near(musicDuckGain(engine), dbToGain(-2.1), leave);
      if (leave === "filter") tree.unmount();
    }
  });

  it("never turns ducking back on from a drag that was switched off", async () => {
    const engine = makeEngine();
    const tree = await mountSettings(engine);
    drag(35);
    await until(() => sliderReads(35), "the dragged level");
    fireInBody(SWITCH, "onClick");
    tree.unmount();
    await settle(20);
    assert.equal(readAudioDuckingPrefs().enabled, false);
  });

  it("writes nothing when the slider only loses focus", async () => {
    const tree = await mountSettings(makeEngine());
    fireInBody(SLIDER, "onBlur", { currentTarget: { value: "100" } });
    assert.equal(store.has(AUDIO_DUCKING_STORAGE_KEY), false);
    tree.unmount();
  });

  it("disables both ducking rows while Settings is busy", async () => {
    for (const busy of [true, false]) {
      const tree = await mountSettings(makeEngine(), busy);
      assert.equal(inBody(SWITCH)?.hasAttribute("disabled"), busy, "switch");
      assert.equal(inBody(SLIDER)?.hasAttribute("disabled"), busy, "slider");
      tree.unmount();
      await until(() => inBody(SWITCH) === null, "Settings to close");
    }
  });
});
