/**
 * Wave 15 Sub-Lane `7B` Regression Test Suite (1 P0 + 3 P1s + 5 P2s + 1 P3).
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
      if (fs.existsSync(candidate)) return nextResolve(specifier.slice(0, -3) + ".ts", context);
    }
    return nextResolve(specifier, context);
  },
});

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import type { WebGLRenderer } from "three";
import type { AudioParamLike } from "../src/audio/audio_engine.js";
import type { SfxBufferLike } from "../src/audio/sfx_cache.js";
import type { StreamDeckLike } from "../src/audio/stream_deck.js";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");
const audioTypes = await import("../src/audio/audio_types.js");
const audioCfg = audioTypes.parseAudioConfig(JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data/audio_config.json"), "utf8")) as unknown);
const sfxRecipes = audioTypes.parseSfxRecipes(JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data/sfx_recipes.json"), "utf8")) as unknown);
const vfxRecipes = JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data/vfx_recipes.json"), "utf8")) as VfxRecipesBundle;

const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { clampFlashEvents, FlashSafetyLimiter, WallBeatFlashGate } = await import("../src/render/fight/flash_safety.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { computeRowFlashOnsets, scanFightTimeline } = await import("../src/render/fight/vfx_timeline_scan.js");
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { applyStageAndForegroundShaders } = await import("../src/render/fight/fight_scene_stage.js");
const { applyXianxiaAndTribulation, uploadOwnedImageTexture } = await import("../src/render/fight/fight_scene_layers.js");
const { PortraitCardVisual } = await import("../src/render/fight/fighter_visual.js");
const { resolveStatusAuraUrl } = await import("../src/render/fight/persistent_layer.js");
const { resolveRigSpec, sampleRigParticles } = await import("../src/render/fight/rigs.js");
const { resolveElementPalette } = await import("../src/render/fight/palette.js");
const { VFX_PORTRAIT_JUICE_FRAG, VFX_WARD_MANDALA_FRAG } = await import("../src/render/fight/shaders/backdrop_and_ui.js");
const { VFX_QI_BEAM_FRAG } = await import("../src/render/fight/shaders/index.js");
const { VFX_PROJECTILE_SPRITE_FRAG } = await import("../src/render/fight/shaders/strokes_and_proj.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { DaoCameraController } = await import("../src/render/dao_do/dao_camera.js");
const { bindDaoCanvasEvents } = await import("../src/render/dao_do/dao_events.js");
const { isRespecShrink } = await import("../src/render/dao_do/dao_scene.js");
const { SpatialGridPicker } = await import("../src/render/dao_do/grid_picker.js");
const { HaloTextureCache, MedallionAtlasLoader } = await import("../src/render/dao_do/medallion_atlas.js");
const { NON_COMBAT_FX_SPECS } = await import("../src/render/fx/non_combat_catalog.js");
const { NonCombatFxController, resetGlobalFlashLimiterForTest } = await import("../src/render/fx/non_combat_fx.js");
const { clearFlipbookCanvasCache, drawFlipbookCanvasFrame } = await import("../src/render/fx/non_combat_fx_canvas.js");
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { AudioRuntime } = await import("../src/audio/audio_runtime.js");
const { MusicDirector } = await import("../src/audio/music_director.js");
const { CombatRowTracker } = await import("../src/audio/combat_row_state.js");
const { audioBufferBytes, AudioBufferLruCache } = await import("../src/audio/sfx_cache.js");
const { ActiveBufferTracker, AsyncSfxLoader } = await import("../src/audio/sfx_loader.js");
const { CombatSfxMixer } = await import("../src/audio/sfx_mixer.js");
const { DataTexture, PerspectiveCamera, RGBAFormat, Scene, ShaderMaterial, UnsignedByteType, Vector2, WebGLRenderer: WebGLRendererCtor } = await import("three");

function makeRow(o: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">): LogRowDto {
  return {
    other: o.side === "A" ? "B" : "A", hit_kind: "art",
    values: [25, 20, 180, 100, 200, 100, 0, 0, 0, 0], vfx_recipe_key: null, sfx_cue_key: null, ...o,
  };
}

function makePlayback(rows: LogRowDto[], overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  return {
    fight_id: "w15-7b", seed: "15", win_code: "A", ending: 0, duration_ms: 8000,
    side_a: {
      side: "A", person_id: "p_a", name: "A", realm_index: 2, portrait_path: null, element: "metal",
      hp_max: 200, qi_max: 120, hp_end: 140, qi_end: 80, dealt: 120, healed: 0, ward_paid: 0, down: false, fled: false,
    },
    side_b: {
      side: "B", person_id: "p_b", name: "B", realm_index: 2, portrait_path: null, element: "fire",
      hp_max: 200, qi_max: 120, hp_end: 0, qi_end: 20, dealt: 40, healed: 0, ward_paid: 0, down: true, fled: false,
    },
    log_rows: rows, autopsy: [], missed_casts: [], vfx_recipe_keys: [], sfx_cue_keys: [], ...overrides,
  };
}

function makeParam(initial = 1): AudioParamLike {
  return {
    value: initial,
    setValueAtTime(v) { this.value = v; }, linearRampToValueAtTime(v) { this.value = v; },
    setTargetAtTime(v) { this.value = v; }, cancelScheduledValues() {}, cancelAndHoldAtTime() {},
  };
}

function makeMockDeck(): StreamDeckLike & { playCalls: number } {
  return {
    src: "", loop: false, paused: true, currentTime: 0, duration: 180, volume: 1, playCalls: 0, onEnded: null,
    async play() { this.paused = false; this.playCalls += 1; }, pause() { this.paused = true; },
    stop() { this.paused = true; this.currentTime = 0; this.src = ""; },
    setGain(g: number) { this.volume = g; }, dispose() { this.onEnded = null; this.stop(); },
  };
}

function makePlaybackCtx() {
  const sources: Array<{ id: number; started: boolean; stopped: boolean; onended: (() => void) | null }> = [];
  let seq = 1;
  return {
    currentTime: 1, state: "running" as string, destination: { connect() {}, disconnect() {} }, sources,
    createGain() { return { gain: makeParam(1), connect() {}, disconnect() {} }; },
    createDynamicsCompressor() {
      return { threshold: makeParam(-8), knee: makeParam(8), ratio: makeParam(3), attack: makeParam(0.01), release: makeParam(0.15), connect() {}, disconnect() {} };
    },
    createBufferSource() {
      const rec = { id: seq++, started: false, stopped: false, onended: null as (() => void) | null };
      sources.push(rec);
      return {
        buffer: null as unknown, playbackRate: makeParam(1),
        get onended() { return rec.onended; }, set onended(fn: (() => void) | null) { rec.onended = fn; },
        connect() {}, disconnect() {}, start() { rec.started = true; }, stop() { rec.stopped = true; },
      };
    },
    async resume() { this.state = "running"; }, async suspend() { this.state = "suspended"; }, async close() { this.state = "closed"; },
    async decodeAudioData(): Promise<SfxBufferLike> { return { length: 24000, numberOfChannels: 1, duration: 0.5 }; },
  };
}

function withStubDom<T>(fn: () => T): T {
  const g = globalThis as { document?: unknown; Image?: unknown };
  const origDoc = g.document;
  const origImg = g.Image;
  g.document = { createElement: () => ({ width: 256, height: 340, getContext: () => null }) };
  g.Image = class { onerror: (() => void) | null = null; set src(_v: string) { queueMicrotask(() => this.onerror?.()); } };
  const restore = () => {
    if (origDoc === undefined) delete g.document; else g.document = origDoc;
    if (origImg === undefined) delete g.Image; else g.Image = origImg;
  };
  try {
    const out = fn();
    if (out instanceof Promise) return out.finally(restore) as T;
    restore();
    return out;
  } catch (err) { restore(); throw err; }
}

describe("Wave 15 7B P0 Photosensitive Flash Safety (RC15-7B-P0-01)", () => {
  it("suppresses Hit 4 in overlapping 1x and 4x bursts and gates ward shatter uFlashAllowed", () => {
    const rows1x = [0, 100, 200, 300].map((t, i) =>
      makeRow({ index: i, t_ms: t, kind: "hit", side: "A", name: "basic_attack", vfx_recipe_key: "basic_attack" }));
    const f4_1x = evalFightFrame(makePlayback(rows1x), vfxRecipes, 320, { reducedMotion: false, playbackSpeed: 1 });
    assert.equal(f4_1x.flashAdmitted, false);
    assert.equal(f4_1x.flashIntensity, 0);
    assert.equal(f4_1x.flipbook.active, false);

    const rows4x = [
      makeRow({ index: 0, t_ms: 0, kind: "effect", side: "B", other: null, name: "ward_raise:standing:0", values: [15, -1, 0, 15, 1] }),
      ...[0, 200, 400, 500].map((t, i) => makeRow({
        index: i + 1, t_ms: t, kind: "hit", side: "A", name: "basic_attack", vfx_recipe_key: "basic_attack",
        values: i === 3 ? [25, 20, 180, 100, 180, 100, 0, 15, 0, 0] : [25, 20, 180, 100, 180, 100, 0, 0, 0, 0],
      })),
    ];
    const f4_4x = evalFightFrame(makePlayback(rows4x), vfxRecipes, 520, { reducedMotion: false, playbackSpeed: 4 });
    assert.equal(f4_4x.flashAdmitted, false);
    assert.equal(f4_4x.flashIntensity, 0);
    assert.equal(f4_4x.flipbook.active, false);

    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const px = new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType);
    applyStageAndForegroundShaders({
      bank, f: f4_4x, sideAPos: { x: -3.55, y: -0.15 }, sideBPos: { x: 3.55, y: -0.15 },
      cardScale: 1, cardFramePx: new Vector2(220, 300), elapsedSeconds: 1.0,
      reducedMotion: false, colorblind: false, koActive: false,
      ensureTex: () => px, aspectOf: () => 1, sizeOf: () => [1, 1],
    });
    assert.equal(bank.mats.get("wardB")?.uniforms["uFlashAllowed"]?.value, 0);
    scope.dispose();
  });

  it("pins Hit 4 denial across full 640 ms flipbook + 560 ms shatter with zero pop-in and no age===240 dip on Hit 1", () => {
    const rows = [
      makeRow({ index: 0, t_ms: 0, kind: "effect", side: "B", other: null, name: "ward_raise:standing:0", values: [20, -1, 0, 20, 1] }),
      makeRow({ index: 1, t_ms: 0, kind: "hit", side: "A", name: "fire-crimson-lotus", vfx_recipe_key: "fire-crimson-lotus" }),
      makeRow({ index: 2, t_ms: 500, kind: "hit", side: "A", name: "fire-crimson-lotus", vfx_recipe_key: "fire-crimson-lotus" }),
      makeRow({ index: 3, t_ms: 1000, kind: "hit", side: "A", name: "fire-crimson-lotus", vfx_recipe_key: "fire-crimson-lotus" }),
      makeRow({ index: 4, t_ms: 1500, kind: "hit", side: "A", name: "fire-crimson-lotus", vfx_recipe_key: "fire-crimson-lotus", values: [25, 20, 180, 100, 180, 100, 0, 20, 0, 0] }),
    ];
    const pb = makePlayback(rows);
    const onsets0 = computeRowFlashOnsets(vfxRecipes, rows[1]!, false);
    const f1At240 = evalFightFrame(pb, vfxRecipes, (onsets0.damageOrKoT ?? 0) + 240, { reducedMotion: false, playbackSpeed: 4 });
    assert.equal(f1At240.flashAdmitted, true);
    for (let t = 1500; t <= 2200; t += 10) {
      const f = evalFightFrame(pb, vfxRecipes, t, { reducedMotion: false, playbackSpeed: 4 });
      assert.equal(f.flashAdmitted, false, `Hit 4 popped in at t=${t}`);
      if (f.flipbook.additive) assert.equal(f.flipbook.opacity, 0, `additive flipbook leaked at t=${t}`);
    }
  });

  it("retains WallBeatFlashGate & FightScene trailing history across Calm toggles and playback swaps while Calm reports 0 flashes", () => withStubDom(() => {
    const gate = new WallBeatFlashGate();
    for (let i = 0; i < 3; i += 1) {
      const out = gate.evaluate({ reducedMotion: false, tMs: i * 100, nowWallMs: i * 100, simFlashAdmitted: true, activeBeatKeys: [`hit:${i}`] });
      assert.equal(out.flashAdmitted, true);
    }
    const calm = gate.evaluate({ reducedMotion: true, tMs: 220, nowWallMs: 220, simFlashAdmitted: false, activeBeatKeys: ["hit:2"] });
    assert.equal(calm.wallFlashesInWindow, 0);
    assert.equal(calm.flashAdmitted, false);
    gate.beginNewPlayback();
    const fourth = gate.evaluate({ reducedMotion: false, tMs: 50, nowWallMs: 300, simFlashAdmitted: true, activeBeatKeys: ["hit:0"] });
    assert.equal(fourth.flashAdmitted, false);
    assert.ok(fourth.wallFlashesInWindow <= 3);
    const persisted = gate.evaluate({ reducedMotion: false, tMs: 400, nowWallMs: 1400, simFlashAdmitted: true, activeBeatKeys: ["hit:0"] });
    assert.equal(persisted.flashAdmitted, false);

    // End-to-end FightScene: 3 flashes -> Calm toggle (flashesInWindow === 0) -> un-Calm + setPlayback -> 4th flash denied.
    const scope = new ResourceScope();
    const fsScene = new FightScene();
    try {
      fsScene.mount(scope, new Scene(), new PerspectiveCamera());
      const rows = [0, 100, 200].map((t, i) => makeRow({ index: i, t_ms: t, kind: "hit", side: "A", name: "basic_attack", vfx_recipe_key: "basic_attack" }));
      fsScene.setPlayback(makePlayback(rows), vfxRecipes);
      fsScene.setTimeMs(10);
      fsScene.setTimeMs(110);
      fsScene.setTimeMs(210);
      fsScene.setReducedMotion(true);
      assert.equal(fsScene.info().flashesInWindow, 0);
      fsScene.setReducedMotion(false);
      fsScene.setPlayback(makePlayback([makeRow({ index: 0, t_ms: 50, kind: "hit", side: "A", name: "basic_attack", vfx_recipe_key: "basic_attack" })], { fight_id: "w15-next" }), vfxRecipes);
      fsScene.setTimeMs(60);
      assert.equal(fsScene.latestFrame()?.flashAdmitted, false);
      assert.equal(fsScene.latestFrame()?.flashIntensity, 0);
    } finally {
      fsScene.dispose();
      assert.equal(fsScene.latestFrame(), null);
      scope.dispose();
    }
  }));

  it("gates afterglow-only additive flipbooks, delayed ward shatters, tribulation bolt pillars, and unifies half-open windows", () => {
    const afterRow = makeRow({ index: 0, t_ms: 100, kind: "art", side: "A", name: "metal-hundred-edge-flight", vfx_recipe_key: "metal-hundred-edge-flight", values: [0, 0, 200, 100, 200, 100] });
    const afterOnsets = computeRowFlashOnsets(vfxRecipes, afterRow, false);
    assert.equal(afterOnsets.flipbookT, 430);

    const shatterRows = [
      makeRow({ index: 0, t_ms: 0, kind: "effect", side: "B", other: null, name: "ward_raise:standing:0", values: [20, -1, 0, 20, 1] }),
      makeRow({ index: 1, t_ms: 100, kind: "hit", side: "A", name: "crane-descends", vfx_recipe_key: "crane-descends", values: [25, 0, 200, 100, 200, 100, 0, 20, 0, 0] }),
    ];
    const preImpact = evalFightFrame(makePlayback(shatterRows), vfxRecipes, 150, { reducedMotion: false });
    assert.equal(preImpact.sideBWard.shatterProgress, 0);
    const atImpact = evalFightFrame(makePlayback(shatterRows), vfxRecipes, 390, { reducedMotion: false });
    assert.ok(atImpact.sideBWard.shatterProgress > 0);

    const tribRows = [0, 100, 200, 300].map((t, i) =>
      makeRow({ index: i, t_ms: t, kind: "hit", side: "B", other: "A", name: "tribulation_strike", vfx_recipe_key: "tribulation_strike" }));
    const tribDenied = evalFightFrame(makePlayback(tribRows), vfxRecipes, 660, { reducedMotion: false, isTribulation: true, playbackSpeed: 1 });
    assert.equal(tribDenied.tribulation.pillarOpacity, 0);
    const tribCalm = evalFightFrame(makePlayback([tribRows[0]!]), vfxRecipes, 420, { reducedMotion: true, isTribulation: true });
    assert.equal(tribCalm.tribulation.pillarOpacity, 0);

    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const px = new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType);
    applyXianxiaAndTribulation(bank, tribDenied, () => px);
    assert.equal(bank.tribPillarMesh.visible, false);
    assert.equal(bank.tribPillarMat.opacity, 0);
    scope.dispose();

    const pureWin = clampFlashEvents([0, 500], 1000, false);
    const limiter = new FlashSafetyLimiter();
    assert.equal(limiter.tryAdmit(0), true);
    assert.equal(limiter.tryAdmit(500), true);
    assert.equal(pureWin.allowedFlashesInWindow, 1);
    assert.equal(limiter.flashesInWindow(1000), 1);
  });
});

describe("Wave 15 7B P1 Regressions (RC15-7B-P1-01..03)", () => {
  it("RC15-7B-P1-01: suppresses Calm KO shard glare, clamps portrait rim flash, and keeps shader frequencies <= 2.5 Hz", () => withStubDom(async () => {
    const pal = resolveElementPalette("metal");
    const spec = resolveRigSpec("ward_shatter");
    assert.ok(spec !== null);
    const calmShards = sampleRigParticles(spec, { x: 2, y: 1 }, 0.5, 1, pal, true);
    assert.ok(calmShards.length > 0);
    for (const p of calmShards) {
      assert.equal(p.a, 0);
      assert.equal(p.scale, 0);
    }

    const scope = new ResourceScope();
    const visual = new PortraitCardVisual({ x: -3, y: 0 });
    await visual.load({ side: "A", name: "A", realmIndex: 2, element: "metal", portraitPath: null }, scope);
    visual.pose({
      kind: "ko", facing: 1, element: "metal", impactSide: 0,
      rimStrength: 0, flashAmount: 0.9, hitstop: false, reducedMotion: true, elapsedSeconds: 0.5,
    }, 0.5);
    const cardChild = visual.group.children[0] as { material?: unknown } | undefined;
    const rimChild = visual.group.children[2] as { material?: unknown; visible?: boolean } | undefined;
    assert.ok(cardChild?.material instanceof ShaderMaterial);
    assert.ok(rimChild?.material instanceof ShaderMaterial);
    assert.equal(cardChild.material.uniforms["uTintFlash"]?.value, 0);
    assert.equal(rimChild.material.uniforms["uFlashAmount"]?.value, 0);
    visual.pose({
      kind: "recoil", facing: 1, element: "metal", impactSide: -1,
      rimStrength: 0, flashAmount: 0.9, hitstop: false, reducedMotion: true, elapsedSeconds: 0.5,
    }, 0.5);
    assert.equal(cardChild.material.uniforms["uTintFlash"]?.value, 0);
    assert.equal(rimChild.material.uniforms["uFlashAmount"]?.value, 0);
    assert.equal(rimChild.visible, false);
    visual.dispose();
    scope.dispose();

    assert.match(VFX_PORTRAIT_JUICE_FRAG, /uFlashAmount\s*\*\s*\(1\.0\s*-\s*reduced\)/);
    assert.match(VFX_WARD_MANDALA_FRAG, /uniform\s+float\s+uFlashAllowed\s*;/);
    assert.match(VFX_QI_BEAM_FRAG, /uniform\s+float\s+uFlashAllowed\s*;/);
    assert.match(VFX_PROJECTILE_SPRITE_FRAG, /uniform\s+float\s+uFlashAllowed\s*;/);
    assert.doesNotMatch(VFX_QI_BEAM_FRAG, /uTime\s*\*\s*(?:2[0-9]|3[0-9]|4[0-9])/);
    assert.doesNotMatch(VFX_PROJECTILE_SPRITE_FRAG, /uTime\s*\*\s*(?:2[0-9]|3[0-9]|4[0-9])/);
  }));

  it("RC15-7B-P1-02: protects tribulation follow-up across pause/unpause, Master Mute, and silence-gap switches", async () => {
    const engine = new AudioBusEngine({ autoAttachBrowserListeners: false });
    const decks = [makeMockDeck(), makeMockDeck()];
    let deckIdx = 0;
    const dir = new MusicDirector({ config: audioCfg, engine, useTimers: false, deckFactory: () => decks[deckIdx++]! });
    dir.evaluateContext({ inTribulation: true });
    assert.equal(dir.state().activePool, "tribulation");
    dir.syncBaseContext({ inTribulation: false });
    dir.triggerSpecialStinger("dawn_of_a_new_realm", 24, "after_the_tribulation_rain");
    dir.notifyTrackEnded();
    assert.equal(dir.state().currentTrack?.id, "after_the_tribulation_rain");
    dir.setPaused(true);
    dir.setPaused(false);
    assert.equal(dir.state().currentTrack?.id, "after_the_tribulation_rain");
    assert.equal(dir.state().crossfading, false);

    // Silence gap + pause + context switch must clear gap and start new pool on unpause.
    dir.notifyTrackEnded();
    assert.equal(dir.state().inSilenceGap, true);
    dir.setPaused(true);
    dir.evaluateContext({ inFight: true });
    assert.equal(dir.state().inSilenceGap, false);
    assert.equal(dir.state().activePool, "war");
    dir.setPaused(false);
    assert.equal(dir.state().inSilenceGap, false);
    assert.notEqual(dir.state().currentTrack, null);
    dir.dispose();

    // Stinger timeout strips stale preferredTrackId from lastCtx.
    const tDir = new MusicDirector({ config: audioCfg, engine, useTimers: true, deckFactory: () => makeMockDeck() });
    tDir.evaluateContext({ inFight: false, preferredTrackId: "dawn_of_a_new_realm" });
    tDir.triggerSpecialStinger("dawn_of_a_new_realm", 0.015, "");
    await new Promise((r) => setTimeout(r, 40));
    assert.equal(tDir.state().stingerActive, false);
    assert.notEqual(tDir.state().activePool, "event_special");
    tDir.dispose();

    // Master Mute on tribulation_pass still exits tribulation pool.
    const rt = new AudioRuntime({
      context: makePlaybackCtx(), useTimers: false, attachBrowserEvents: false,
      deckFactory: () => makeMockDeck(),
    });
    rt.configure(audioCfg);
    rt.updateWorldContext({ onTitleScreen: false, season: 0 });
    rt.updateShellContext({ activeFullKind: "tribulation", inTribulation: true });
    assert.equal(rt.getMusicDirector()?.state().activePool, "tribulation");
    rt.engine.setMasterMute(true);
    rt.playSfx("tribulation_pass");
    assert.notEqual(rt.getMusicDirector()?.state().activePool, "tribulation");
    rt.dispose();
  });

  it("RC15-7B-P1-03: replaces duplicate talisman ward IDs on recast and drains standing:0 before sh:1 after recharge", () => {
    const tracker = new CombatRowTracker();
    tracker.applyTalWard("A", "tal_aegis", 100);
    assert.equal(tracker.getSide("A").wardLeft, 100);
    const h1 = tracker.consumeHitWard("A", makeRow({ index: 0, t_ms: 100, kind: "hit", side: "B", other: "A", name: "strike", values: [40, 0, 100, 100, 100, 100, 0, 40] }));
    assert.equal(h1.event, "absorb");
    assert.equal(tracker.getSide("A").wardLeft, 60);
    tracker.applyTalWard("A", "tal_aegis", 100);
    assert.equal(tracker.getSide("A").wardLeft, 100);
    const h2 = tracker.consumeHitWard("A", makeRow({ index: 1, t_ms: 200, kind: "hit", side: "B", other: "A", name: "strike", values: [100, 0, 100, 100, 100, 100, 0, 100] }));
    assert.equal(h2.event, "shatter");
    assert.equal(tracker.getSide("A").wardLeft, 0);

    tracker.reset();
    tracker.applyWardRaise("A", makeRow({ index: 0, t_ms: 0, kind: "effect", side: "A", other: null, name: "ward_raise:standing:0", values: [50, -1, 0, 50, 1] }));
    tracker.applyWardRaise("A", makeRow({ index: 1, t_ms: 10, kind: "effect", side: "A", other: null, name: "ward_raise:sh:1", values: [50, 5000, 1, 50, 1] }));
    tracker.consumeHitWard("A", makeRow({ index: 2, t_ms: 100, kind: "hit", side: "B", other: "A", name: "s1", values: [50, 0, 100, 100, 100, 100, 0, 50] }));
    assert.equal(tracker.getSide("A").wardLeft, 50);
    tracker.applyWardRaise("A", makeRow({ index: 3, t_ms: 200, kind: "effect", side: "A", other: null, name: "ward_raise:standing:0", values: [50, -1, 0, 50, 1] }));
    assert.equal(tracker.getSide("A").wardLeft, 100);
    tracker.consumeHitWard("A", makeRow({ index: 4, t_ms: 300, kind: "hit", side: "B", other: "A", name: "s2", values: [50, 0, 100, 100, 100, 100, 0, 50] }));
    assert.equal(tracker.getSide("A").wardLeft, 50);
    tracker.pruneExpiredWards(5000);
    assert.equal(tracker.getSide("A").wardLeft, 0);
  });
});

describe("Wave 15 7B P2 & P3 Regressions (RC15-7B-P2-01..05, RC15-7B-P3-01)", () => {
  it("RC15-7B-P2-01: fixes afterglow-only flipbook progress, exact v1 status auras, status expiry, and fresh ward ripple clear", () => {
    const afterPb = makePlayback([makeRow({ index: 0, t_ms: 0, kind: "art", side: "A", name: "metal-hundred-edge-flight", vfx_recipe_key: "metal-hundred-edge-flight", values: [0, 0, 200, 100, 200, 100] })]);
    const atStart = evalFightFrame(afterPb, vfxRecipes, 340, { reducedMotion: false });
    assert.equal(atStart.flipbook.active, true);
    assert.ok(atStart.flipbook.progress < 0.2, `expected afterglow start near 0, got ${atStart.flipbook.progress}`);

    assert.equal(resolveStatusAuraUrl("leaking_ward"), "");
    assert.match(resolveStatusAuraUrl("bound"), /aura_sealed_bound\.webp$/);
    assert.match(resolveStatusAuraUrl("stagnation"), /aura_sealed_bound\.webp$/);
    assert.match(resolveStatusAuraUrl("sundered"), /aura_sealed_bound\.webp$/);
    assert.match(resolveStatusAuraUrl("afraid"), /aura_shadow_curse\.webp$/);
    assert.match(resolveStatusAuraUrl("slackened_soul"), /aura_shadow_curse\.webp$/);
    assert.match(resolveStatusAuraUrl("corpse_rot"), /aura_poison\.webp$/);
    assert.match(resolveStatusAuraUrl("slowed_time"), /aura_frost\.webp$/);
    assert.match(resolveStatusAuraUrl("ghost_fire"), /aura_burn\.webp$/);

    const statusPb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "status", side: "A", other: "B", name: "burn", values: [1, 1500] }),
      makeRow({ index: 1, t_ms: 100, kind: "status", side: "A", other: "B", name: "corpse_rot", values: [1, -1] }),
    ]);
    const activeAt1000 = scanFightTimeline(statusPb, vfxRecipes, 1000, { x: -4, y: 0 }, { x: 4, y: 0 }, 8, 4, false);
    assert.equal(activeAt1000.statuses.length, 2);
    const expiredAt1800 = scanFightTimeline(statusPb, vfxRecipes, 1800, { x: -4, y: 0 }, { x: 4, y: 0 }, 8, 4, false);
    assert.equal(expiredAt1800.statuses.length, 1);
    assert.equal(expiredAt1800.statuses[0]?.key, "corpse_rot");

    const wardPb = makePlayback([
      makeRow({ index: 0, t_ms: 0, kind: "effect", side: "B", other: null, name: "ward_raise:standing:0", values: [20, -1, 0, 20, 1] }),
      makeRow({ index: 1, t_ms: 100, kind: "hit", side: "A", other: "B", name: "basic_attack", values: [20, 0, 200, 100, 200, 100, 0, 20] }),
      makeRow({ index: 2, t_ms: 200, kind: "effect", side: "B", other: null, name: "ward_raise:standing:0", values: [40, -1, 0, 40, 1] }),
    ]);
    const afterReRaise = scanFightTimeline(wardPb, vfxRecipes, 220, { x: -4, y: 0 }, { x: 4, y: 0 }, 8, 4, false);
    assert.equal(afterReRaise.wardB.rippleStrength, 0);
    assert.equal(afterReRaise.wardB.absorbPulse, 0);
  });

  it("RC15-7B-P2-02: fixes dao_events dual-button release, halo initTexture error cleanup, atlas sheet isolation, and dead node_mesh glyph", async () => {
    const listeners = new Map<string, (ev: unknown) => void>();
    const g = globalThis as { window?: unknown };
    const origWin = g.window;
    g.window = { addEventListener() {}, removeEventListener() {} };
    try {
      const canvas: HTMLCanvasElement = Object.assign(Object.create(null) as HTMLCanvasElement, {
        width: 400, height: 300,
        getBoundingClientRect: () => ({ left: 0, top: 0, width: 400, height: 300 }),
        addEventListener(t: string, cb: (ev: unknown) => void) { listeners.set(t, cb); },
        removeEventListener() {},
        setPointerCapture() {}, releasePointerCapture() {},
      });
      let pans = 0;
      const scope = new ResourceScope();
      bindDaoCanvasEvents(canvas, scope, {
        cameraCtrl: new DaoCameraController(), picker: new SpatialGridPicker(), callbacks: {},
        onViewport() {}, onCameraMoved() { pans += 1; }, onFitView() {}, onZoomStep() {}, onPanScreen() { pans += 1; },
      });
      listeners.get("pointerdown")?.({ button: 0, buttons: 1, pointerId: 1, clientX: 50, clientY: 50, stopImmediatePropagation() {} });
      listeners.get("pointermove")?.({ buttons: 2, pointerId: 1, clientX: 80, clientY: 80, stopImmediatePropagation() {} });
      listeners.get("pointermove")?.({ buttons: 0, pointerId: 1, clientX: 120, clientY: 120, stopImmediatePropagation() {} });
      assert.equal(pans, 0);
      scope.dispose();
    } finally {
      if (origWin === undefined) delete g.window; else g.window = origWin;
    }

    const origFetch = globalThis.fetch;
    const origCib = globalThis.createImageBitmap;
    let closedCount = 0;
    let decodeCall = 0;
    globalThis.fetch = (async () => new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 })) as typeof fetch;
    globalThis.createImageBitmap = (async () => {
      decodeCall += 1;
      if (decodeCall === 1) throw new Error("corrupt sheet");
      return { width: 4, height: 4, close() { closedCount += 1; } };
    }) as typeof createImageBitmap;
    try {
      const scope = new ResourceScope();
      const atlas = new MedallionAtlasLoader(scope);
      const ready: number[] = [];
      await atlas.loadSheets({
        sheets: [{ file: "0", url: "/s0.webp", width: 32, height: 32 }, { file: "1", url: "/s1.webp", width: 32, height: 32 }],
        holeByFrame: {}, atlas: new Map(), nodes: new Map(), keystones: [], effects: [], caps: [], notables: [], statc: [],
      }, null, (idx) => ready.push(idx));
      assert.deepEqual(ready, [1]);

      const hCache = new HaloTextureCache(scope, 2);
      const failingRenderer: WebGLRenderer = Object.assign(Object.create(WebGLRendererCtor.prototype) as WebGLRenderer, {
        getContext: () => ({ isContextLost: () => false }),
        initTexture() { throw new Error("gpu boom"); },
      });
      await new Promise<void>((r) => hCache.request("/h_fail.webp", failingRenderer, () => {}, r));
      assert.equal(closedCount, 1);
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origCib;
    }

    const daoSceneSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/dao_scene.ts"), "utf8");
    const nodeMeshSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/node_mesh.ts"), "utf8");
    assert.match(daoSceneSrc, /this\.haloCache\.request\(pulseUrl,\s*this\.host\?\.renderer\s*\?\?\s*null,\s*\(\)\s*=>\s*\{\},\s*this\.onHaloSettled\)/);
    const baseOv = {
      startId: 1, plannedIds: new Set<number>(), routeIds: [] as number[], matchIds: null, filterActive: false,
      hoverRawId: null, selectedRawId: null, chaosGateOpen: false,
      activeMasteryClusters: new Set<number>(), unlockedMasteryClusters: new Set<number>(),
      hoveredClusterId: null, reducedMotion: false, colorblind: false, masteryMode: false,
    };
    assert.equal(isRespecShrink({ ...baseOv, openIds: new Set([10]) }, { ...baseOv, openIds: new Set() }), true);
    assert.equal(isRespecShrink({ ...baseOv, openIds: new Set() }, { ...baseOv, openIds: new Set() }), false);
    assert.doesNotMatch(nodeMeshSrc, /aNodeGlyph|vGlyph/);
  });

  it("RC15-7B-P2-03 & P2-04: MusicPlayerWidget portal/z-index/Escape + shared SFX bus cap, sync loader, and NaN bytes guard", async () => {
    const widgetSrc = fs.readFileSync(path.join(webSrc, "audio/MusicPlayerWidget.tsx"), "utf8");
    assert.match(widgetSrc, /useLayoutEffect/);
    assert.match(widgetSrc, /\[compact,\s*volumeOpen,\s*expanded\]/);
    assert.match(widgetSrc, /var\(--ttd-z-music-popover,\s*43\)/);
    assert.match(widgetSrc, /isCoveredByHigherSurface/);
    assert.doesNotMatch(widgetSrc, /bottom:\s*44,\s*right:\s*12/);

    assert.equal(audioBufferBytes({ length: Number.NaN, numberOfChannels: 2, duration: 1 }), 0);
    const tracker = new ActiveBufferTracker();
    const ctx = makePlaybackCtx();
    const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
    const buf: SfxBufferLike = { length: 1000, numberOfChannels: 1, duration: 0.25 };
    for (let i = 0; i < 6; i += 1) tracker.play(engine, "SFX", buf, { origin: "cue" });
    for (let i = 0; i < 4; i += 1) tracker.play(engine, "SFX", buf, { origin: "combat" });
    assert.ok(tracker.countForBus("SFX") <= 8);
    tracker.stopByOrigin("combat");
    assert.equal(tracker.countForBus("SFX"), 6);

    // Sync loader invoking onReady synchronously inside CombatSfxMixer plays once (no double-play).
    let playCalls = 0;
    const syncBuf: SfxBufferLike = { length: 20160, numberOfChannels: 1, duration: 0.42 };
    const mixer = new CombatSfxMixer({
      recipes: sfxRecipes,
      onVoicePlay: () => { playCalls += 1; return playCalls; },
      loader: (_stem, onReady) => { onReady?.(syncBuf); return syncBuf; },
    });
    const res = mixer.playArt("basic_attack", { tier: 0 });
    assert.equal(res.reason, "ok");
    const immediate = res.scheduledDelaysMs.filter((d) => d === 0).length;
    assert.equal(playCalls, immediate);
    mixer.step(1.0);
    assert.equal(playCalls, res.layersScheduled);

    // AsyncSfxLoader clears readyCallbacks on early return when AudioContext is absent.
    const cache = new AudioBufferLruCache(1024);
    const loader = new AsyncSfxLoader({ engine: new AudioBusEngine({ autoAttachBrowserListeners: false }), cache });
    let lateCalled = 0;
    loader.getSync("ui/click", () => { lateCalled += 1; });
    assert.equal(await loader.loadAsync("ui/click"), null);
    assert.equal(lateCalled, 0);
  });

  it("RC15-7B-P2-05 & P3-01: succession flashClass, Calm non-combat FX, non-additive crossfade, and FightScene cleanup", async () => {
    assert.equal(NON_COMBAT_FX_SPECS.succession.flashClass, true);
    resetGlobalFlashLimiterForTest();
    const ctrl = new NonCombatFxController(false);
    ctrl.setReducedMotion(true);
    ctrl.trigger("tribulation");
    assert.equal(ctrl.getRecentFlashCount(), 1);
    const active = ctrl.getActive();
    assert.equal(active[0]?.flipbookUrl, null);
    assert.equal(active[0]?.reducedMotion, true);
    ctrl.dispose();

    clearFlipbookCanvasCache();
    const domSrc = fs.readFileSync(path.join(webSrc, "render/fx/non_combat_fx_dom.ts"), "utf8");
    const canvasSrc = fs.readFileSync(path.join(webSrc, "render/fx/non_combat_fx_canvas.ts"), "utf8");
    const fightSceneSrc = fs.readFileSync(path.join(webSrc, "render/fight/fight_scene.ts"), "utf8");
    assert.match(domSrc, /!fx\.reducedMotion\s*&&\s*fx\.flipbookUrl\s*!==\s*null/);
    assert.match(canvasSrc, /const\s+w0\s*=\s*blending\s*&&\s*!nonAdditive\s*\?\s*1\s*-\s*fracT\s*:\s*1/);
    assert.match(canvasSrc, /canvas\.width\s*=\s*0;\s*canvas\.height\s*=\s*0;/);
    assert.match(fightSceneSrc, /this\.lastFrame\s*=\s*null;/);
    assert.match(fightSceneSrc, /if\s*\(uploaded\.usedBitmapUpload\)\s*releaseVfxImage\(url\);/);
    assert.equal(typeof drawFlipbookCanvasFrame, "function");

    const scope = new ResourceScope();
    const fakeImg: HTMLImageElement = Object.assign(Object.create(null) as HTMLImageElement, { naturalWidth: 8, naturalHeight: 8 });
    const up = await uploadOwnedImageTexture(scope, null, fakeImg, () => true, "raw", false);
    assert.ok(up !== null);
    assert.equal(up.usedBitmapUpload, false);
    scope.dispose();
  });
});
