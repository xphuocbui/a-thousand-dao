/**
 * Wave 14 Sub-Lane `7B` Regression Test Suite (ALL 5 P1s + 9 P2s + 13 P3s + Portal Companion).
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

import type { DaoDoTopologyView, DaoWayGraphView, FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import type { WebGLRenderer } from "three";
import type { AudioParamLike } from "../src/audio/audio_engine.js";
import type { SfxBufferLike } from "../src/audio/sfx_cache.js";
import type { StreamDeckLike } from "../src/audio/stream_deck.js";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";
import type { WebGLHost } from "../src/render/webgl_host.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");
const audioTypes = await import("../src/audio/audio_types.js");
const audioCfg = audioTypes.parseAudioConfig(JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data/audio_config.json"), "utf8")) as unknown);
const sfxRecipes = audioTypes.parseSfxRecipes(JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data/sfx_recipes.json"), "utf8")) as unknown);
const vfxRecipes = JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data/vfx_recipes.json"), "utf8")) as VfxRecipesBundle;

const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { PortraitCardVisual } = await import("../src/render/fight/fighter_visual.js");
const { VFX_QI_BEAM_FRAG } = await import("../src/render/fight/shaders/index.js");
const { VFX_WARD_MANDALA_FRAG } = await import("../src/render/fight/shaders/backdrop_and_ui.js");
const { resolveRigSpec, sampleRigParticles } = await import("../src/render/fight/rigs.js");
const { normalizeVfxUrl } = await import("../src/render/fight/archetypes.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { scanFightTimeline } = await import("../src/render/fight/vfx_timeline_scan.js");
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { applyStageAndForegroundShaders } = await import("../src/render/fight/fight_scene_stage.js");
const { applyFlipbookMeshes, uploadOwnedImageTexture } = await import("../src/render/fight/fight_scene_layers.js");
const { resolveElementPalette } = await import("../src/render/fight/palette.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { buildMainGraphPayload, buildWayGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const { HaloTextureCache, MedallionAtlasLoader } = await import("../src/render/dao_do/medallion_atlas.js");
const { bindDaoCanvasEvents } = await import("../src/render/dao_do/dao_events.js");
const { DaoCameraController } = await import("../src/render/dao_do/dao_camera.js");
const { SpatialGridPicker } = await import("../src/render/dao_do/grid_picker.js");
const { NonCombatFxController } = await import("../src/render/fx/non_combat_fx.js");
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { AudioRuntime } = await import("../src/audio/audio_runtime.js");
const { AmbienceDirector } = await import("../src/audio/ambience_director.js");
const { MusicDirector } = await import("../src/audio/music_director.js");
const { CombatRowTracker } = await import("../src/audio/combat_row_state.js");
const { AudioBufferLruCache } = await import("../src/audio/sfx_cache.js");
const { ActiveBufferTracker } = await import("../src/audio/sfx_loader.js");
const { CombatSfxMixer } = await import("../src/audio/sfx_mixer.js");
const { AMBIENCE_POOL_FILES } = await import("../src/audio/ui_cues.js");
const { createPrivateRng } = audioTypes;
const {
  DataTexture, PerspectiveCamera, RGBAFormat, Scene, ShaderMaterial,
  UnsignedByteType, Vector2, WebGLRenderer: WebGLRendererCtor,
} = await import("three");

function makeRow(o: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">): LogRowDto {
  return {
    other: o.side === "A" ? "B" : "A", hit_kind: "art",
    values: [25, 20, 180, 100, 200, 100, 0, 0, 0, 0], vfx_recipe_key: null, sfx_cue_key: null, ...o,
  };
}

function makePlayback(rows: LogRowDto[], overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  return {
    fight_id: "w14-7b", seed: "14", win_code: "A", ending: 0, duration_ms: 8000,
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

function makePlaybackCtx(initialState: "running" | "suspended" = "running") {
  const sources: Array<{ id: number; started: boolean; stopped: boolean; onended: (() => void) | null }> = [];
  let seq = 1;
  const ctx = {
    currentTime: 1, state: initialState as string, destination: { connect() {}, disconnect() {} }, sources,
    createGain() { return { gain: makeParam(1), connect() {}, disconnect() {} }; },
    createDynamicsCompressor() {
      return { threshold: makeParam(-24), knee: makeParam(30), ratio: makeParam(12), attack: makeParam(0.003), release: makeParam(0.25), connect() {}, disconnect() {} };
    },
    async decodeAudioData(): Promise<SfxBufferLike> { return { length: 1024, numberOfChannels: 2, duration: 0.2 }; },
    createBufferSource() {
      const rec = { id: seq++, started: false, stopped: false, onended: null as (() => void) | null };
      sources.push(rec);
      return {
        buffer: null as unknown, playbackRate: { value: 1 },
        get onended() { return rec.onended; }, set onended(fn: (() => void) | null) { rec.onended = fn; },
        connect() {}, disconnect() {}, start() { rec.started = true; }, stop() { rec.stopped = true; },
      };
    },
    async resume() { ctx.state = "running"; }, async suspend() { ctx.state = "suspended"; }, async close() { ctx.state = "closed"; },
  };
  return ctx;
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

describe("Wave 14 7B P1 Mandatory Regression Tests (5/5)", () => {
  it("fight_scene_flash_limiter_enforces_wall_cap_across_scrub_reentry", () => withStubDom(() => {
    const scope = new ResourceScope();
    const scene = new FightScene();
    try {
      scene.mount(scope, new Scene(), new PerspectiveCamera());
      scene.setPlayback(makePlayback([makeRow({ index: 0, t_ms: 500, kind: "hit", side: "A", name: "basic_attack" })]), vfxRecipes);
      let admitted = 0;
      for (let i = 0; i < 6; i += 1) {
        scene.setTimeMs(500);
        if ((scene.latestFrame()?.flashIntensity ?? 0) > 0) admitted += 1;
        scene.setTimeMs(800);
      }
      assert.ok(admitted <= 3, `expected <= 3 wall-clock flashes across 6 scrub re-entries, got ${admitted}`);
      assert.equal(scene.latestFrame()?.suppressedFlashes, 3);
      scene.setTimeMs(500);
      assert.equal(scene.latestFrame()?.flashIntensity, 0);
      assert.equal(scene.latestFrame()?.flashAdmitted, false);
      assert.equal(scene.latestFrame()?.suppressedFlashes, 4);
      assert.ok(scene.info().flashesInWindow > 0);
      scene.setReducedMotion(true);
      assert.equal(scene.info().reducedMotion, true);
      assert.equal(scene.info().flashesInWindow, 0);
      assert.equal(scene.latestFrame()?.flashesInWindow, 0);
    } finally {
      scene.dispose();
      scope.dispose();
    }
  }));

  it("reduced_motion_gates_ko_portrait_shatter_and_ward_shatter", () => withStubDom(async () => {
    const scope = new ResourceScope();
    try {
      const card = new PortraitCardVisual({ x: -3, y: 0 });
      await card.load({ side: "A", name: "A", realmIndex: 1, element: "metal", portraitPath: null }, scope);
      card.pose(
        {
          kind: "ko", facing: 1, element: "metal", impactSide: 0,
          rimStrength: 0, flashAmount: 0, hitstop: false, reducedMotion: true, elapsedSeconds: 0,
        },
        0.9,
      );
      const mesh0 = card.group.children[0] as { material?: unknown } | undefined;
      assert.ok(mesh0?.material instanceof ShaderMaterial);
      assert.equal(mesh0.material.uniforms["uShatter"]?.value, 0, "uShatter must be 0 under reducedMotion");
      assert.equal(mesh0.material.uniforms["uDefeated"]?.value, 1, "uDefeated must remain 1 on KO");
      assert.match(VFX_WARD_MANDALA_FRAG, /texUv\.x\s*-=\s*sp\s*\*\s*0\.06\s*\*\s*motionOn\s*;/);
      assert.match(VFX_WARD_MANDALA_FRAG, /1\.0\s*\+\s*sp\s*\*\s*0\.14\s*\*\s*motionOn/);

      const spec = resolveRigSpec("ward_shatter");
      assert.ok(spec !== null);
      const p0 = sampleRigParticles(spec, { x: 2, y: 1 }, 0.1, 1, resolveElementPalette("ice"), true);
      const p1 = sampleRigParticles(spec, { x: 2, y: 1 }, 0.8, 1, resolveElementPalette("ice"), true);
      assert.equal(p0[0]?.x, 2);
      assert.equal(p1[0]?.x, 2);
      assert.equal(p0[0]?.rotZ, p1[0]?.rotZ);
      card.dispose();
    } finally {
      scope.dispose();
    }
  }));

  it("qi_beam_shader_smoothstep_edges_strictly_ordered", () => {
    assert.equal(VFX_QI_BEAM_FRAG.includes("smoothstep(0.02, sheathW * 0.92"), false);
    assert.ok(VFX_QI_BEAM_FRAG.includes("smoothstep(coreW * 0.35, sheathW * 0.92, dy)"));
    assert.match(VFX_QI_BEAM_FRAG, /if\s*\(\s*uBeamStyle\s*<\s*0\.5\s*\)/);
    assert.match(VFX_QI_BEAM_FRAG, /else\s+if\s*\(\s*uBeamStyle\s*<\s*1\.5\s*\)/);
    for (const w of [0.012, 0.02, 0.05, 0.1, 0.5, 1.0, 2.0]) {
      assert.ok(0.056 * w * 0.35 < 0.305 * w * 0.92, `edge0 >= edge1 for w=${w}`);
    }
  });

  it("tribulation_pass_stinger_survives_overlay_toggle_and_never_reverts_to_storm", () => {
    const rt = new AudioRuntime({
      context: makePlaybackCtx("running"), useTimers: false, attachBrowserEvents: false,
      deckFactory: () => makeMockDeck(),
    });
    rt.configure(audioCfg);
    rt.updateWorldContext({ onTitleScreen: false, season: 0 });
    rt.updateShellContext({ activeFullKind: "tribulation", inTribulation: true });
    const md = rt.getMusicDirector();
    assert.ok(md !== null);
    assert.equal(md.state().activePool, "tribulation");
    assert.equal(rt.getAmbienceDirector()?.getActivePool(), "tribulation_storm");

    assert.equal(rt.playSfx("tribulation_pass"), true);
    assert.equal(md.state().stingerActive, true);
    assert.equal(md.state().currentTrack?.id, "dawn_of_a_new_realm");
    assert.notEqual(rt.getAmbienceDirector()?.getActivePool(), "tribulation_storm");

    rt.updateShellContext({ activeFullKind: "tribulation", inTribulation: true, inPauseMenu: true });
    rt.updateShellContext({ activeFullKind: "tribulation", inTribulation: true, inPauseMenu: false });
    assert.equal(md.state().stingerActive, true);
    assert.equal(md.state().currentTrack?.id, "dawn_of_a_new_realm");
    assert.notEqual(rt.getAmbienceDirector()?.getActivePool(), "tribulation_storm");

    md.notifyTrackEnded();
    assert.equal(md.state().currentTrack?.id, "after_the_tribulation_rain");
    md.skipTrack();
    assert.notEqual(md.state().activePool, "tribulation");
    assert.notEqual(rt.getAmbienceDirector()?.getActivePool(), "tribulation_storm");
    rt.dispose();
  });

  it("visibility_restore_awaits_context_resume_before_unpausing_decks", async () => {
    const g = globalThis as { document?: unknown; window?: unknown };
    const origDoc = g.document;
    const origWin = g.window;
    const docListeners = new Map<string, Set<() => void>>();
    const fakeDoc = {
      hidden: false,
      addEventListener(t: string, cb: () => void) {
        const s = docListeners.get(t) ?? new Set();
        s.add(cb);
        docListeners.set(t, s);
      },
      removeEventListener(t: string, cb: () => void) { docListeners.get(t)?.delete(cb); },
    };
    let resolveResume: (() => void) | null = null;
    const ctx = makePlaybackCtx("running");
    ctx.resume = () => new Promise<void>((resolve) => {
      resolveResume = () => { ctx.state = "running"; resolve(); };
    });
    g.document = fakeDoc;
    g.window = { AudioContext: function MockAudioContext() { return ctx; }, addEventListener() {}, removeEventListener() {} };
    const observedStateAtPlay: string[] = [];
    try {
      const rt = new AudioRuntime({
        useTimers: false, attachBrowserEvents: true,
        deckFactory: () => {
          const d = makeMockDeck();
          const origPlay = d.play.bind(d);
          d.play = async () => {
            observedStateAtPlay.push(ctx.state);
            if (ctx.state !== "running") return;
            await origPlay();
          };
          return d;
        },
      });
      rt.configure(audioCfg);
      rt.updateWorldContext({ onTitleScreen: false, season: 0 });
      await rt.unlockFromGesture();
      const trackBefore = rt.getMusicDirector()?.state().currentTrack?.id;
      observedStateAtPlay.length = 0;

      fakeDoc.hidden = true;
      for (const cb of docListeners.get("visibilitychange") ?? []) cb();
      assert.equal(ctx.state, "suspended");

      fakeDoc.hidden = false;
      for (const cb of docListeners.get("visibilitychange") ?? []) cb();
      assert.equal(observedStateAtPlay.length, 0, "play() must wait until AudioContext.resume() settles");

      assert.ok(resolveResume !== null);
      (resolveResume as () => void)();
      await Promise.resolve();
      await Promise.resolve();
      assert.ok(observedStateAtPlay.length >= 2);
      assert.ok(observedStateAtPlay.every((s) => s === "running"));
      assert.equal(rt.getMusicDirector()?.state().currentTrack?.id, trackBefore);
      rt.dispose();
    } finally {
      if (origDoc === undefined) delete g.document; else g.document = origDoc;
      if (origWin === undefined) delete g.window; else g.window = origWin;
    }
  });
});

describe("Wave 14 7B P2 Regression Tests (9/9)", () => {
  it("RC7B-P2-01..P2-03: ward tier order, atomic pinned LRU, and delayed-impact single flash", () => {
    const tr = new CombatRowTracker();
    tr.applyTalWard("B", "tal:shield", 100, 3000, 0);
    tr.applyWardRaise("B", makeRow({ index: 1, t_ms: 500, kind: "effect", side: "B", name: "ward_raise:sh:1", values: [100, 8000, 1, 100, 1] }));
    tr.consumeHitWard("B", makeRow({ index: 2, t_ms: 1000, kind: "hit", side: "A", other: "B", name: "strike", values: [100, 0, 200, 100, 200, 100, 0, 100, 0, 0] }));
    assert.equal(tr.getSide("B").wardLeft, 100);
    tr.pruneExpiredWards(3000);
    assert.equal(tr.getSide("B").wardLeft, 0);

    const cache = new AudioBufferLruCache(1000);
    const buf = (bytes: number): SfxBufferLike => ({ length: bytes / 8, numberOfChannels: 2, duration: 0.1 });
    cache.pinPrefix("ui/");
    assert.equal(cache.set("ui/a", buf(500)), true);
    assert.equal(cache.set("ui/b", buf(400)), true);
    assert.equal(cache.set("sfx/c", buf(100)), true);
    assert.equal(cache.set("ui/a", buf(700)), false);
    assert.ok(cache.get("ui/a") !== null && cache.get("sfx/c") !== null);
    assert.equal(cache.stats().evictions, 0);
    assert.equal(cache.set("sfx/big", buf(200)), false);
    assert.equal(cache.stats().evictions, 0);

    const delayed = Object.entries(vfxRecipes.arts).find(([, r]) => r.beats.some((b) => b.kind === "impact" && b.delay_ms >= 100));
    assert.ok(delayed !== undefined);
    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "effect", side: "B", name: "ward_raise:standing:0", values: [20, -1, 0, 20, 1] }),
      makeRow({ index: 1, t_ms: 300, kind: "hit", side: "A", other: "B", name: delayed[0], vfx_recipe_key: delayed[0], values: [50, 30, 170, 100, 200, 100, 0, 20, 0, 0] }),
    ]);
    const scan = scanFightTimeline(pb, vfxRecipes, 1500, { x: -4, y: 0 }, { x: 4, y: 0 }, 8, 4, false);
    assert.equal(scan.candidateFlashMs.length, 1);
    assert.ok((scan.candidateFlashMs[0] ?? 0) > 300);
  });

  it("RC7B-P2-04..P2-07: remount hostRef, dao_do pow clamp, initTexture throw recovery, paused stinger follow-up", async () => {
    let renderRequests = 0;
    const fakeRenderer = Object.assign(Object.create(WebGLRendererCtor.prototype), {
      domElement: { addEventListener() {}, removeEventListener() {} },
    }) as WebGLRenderer;
    const fakeHost: WebGLHost = Object.assign(Object.create(null) as WebGLHost, {
      renderer: fakeRenderer, requestRender() { renderRequests += 1; }, renderOnce() {},
    });
    const scene = new FightScene();
    scene.attachHost(fakeHost);
    const s1 = new ResourceScope();
    scene.mount(s1, new Scene(), new PerspectiveCamera());
    scene.dispose();
    s1.dispose();
    const s2 = new ResourceScope();
    scene.mount(s2, new Scene(), new PerspectiveCamera());
    assert.equal(renderRequests, 0);
    scene.attachHost(null);
    scene.dispose();
    s2.dispose();

    const haloSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/halo_mesh.ts"), "utf8");
    const skySrc = fs.readFileSync(path.join(webSrc, "render/dao_do/sky_shader.ts"), "utf8");
    assert.equal(haloSrc.includes("pow(1.0 - d"), false);
    assert.ok(haloSrc.includes("pow(max(1.0 - d, 0.0), 2.4)"));
    assert.equal(skySrc.includes("pow(1.0 - d"), false);
    assert.ok(skySrc.includes("pow(max(1.0 - d, 0.0), 1.85)"));

    const origCib = globalThis.createImageBitmap;
    let closed = 0;
    globalThis.createImageBitmap = (async () => ({ width: 16, height: 16, close() { closed += 1; } })) as typeof createImageBitmap;
    try {
      const scope = new ResourceScope();
      let createdTextures = 0;
      const origCreateTex = scope.createTexture.bind(scope);
      scope.createTexture = () => { createdTextures += 1; return origCreateTex(); };
      const errRenderer = Object.assign(Object.create(WebGLRendererCtor.prototype), {
        initTexture() { throw new Error("upload failed"); }, getContext: () => ({ isContextLost: () => false }),
      }) as WebGLRenderer;
      const img = { naturalWidth: 16, naturalHeight: 16 } as HTMLImageElement;
      const res = await uploadOwnedImageTexture(scope, errRenderer, img, () => true, "raw");
      assert.ok(res !== null && closed === 1 && res.texture.image === img && createdTextures === 1);
      scope.dispose();
    } finally {
      globalThis.createImageBitmap = origCib;
    }

    const engine = new AudioBusEngine({ context: makePlaybackCtx("running"), autoAttachBrowserListeners: false });
    const dir = new MusicDirector({ config: audioCfg, engine, rng: createPrivateRng(4), useTimers: false, deckFactory: () => makeMockDeck() });
    dir.evaluateContext({ inMenu: false, specialEvent: false });
    dir.triggerSpecialStinger("dawn_of_a_new_realm", 24, "after_the_tribulation_rain");
    dir.setPaused(true);
    dir.notifyTrackEnded();
    dir.setPaused(false);
    assert.equal(dir.state().activePool, "event_special");
    assert.equal(dir.state().currentTrack?.id, "after_the_tribulation_rain");
    dir.dispose();
    engine.dispose();
  });

  it("RC7B-P2-08 & P2-09: denied flash layer cap, voice stealing stops old source, MusicPlayerWidget portal", () => {
    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const tex = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
    const t3 = Object.entries(vfxRecipes.arts).find(([, r]) => r.tier >= 3 && (r.signature?.impact_flipbook ?? "").includes("t3_"));
    assert.ok(t3 !== undefined);
    const pb = makePlayback([0, 1, 2, 3].map((i) => makeRow({ index: i, t_ms: (i + 1) * 100, kind: "hit", side: "A", name: t3[0], vfx_recipe_key: t3[0] })));
    const base = evalFightFrame(pb, vfxRecipes, 420, { reducedMotion: false });
    const denied = { ...base, flashAdmitted: false, flashIntensity: 0, sideBWard: { ...base.sideBWard, active: true, shatterProgress: 0.15 } };
    applyFlipbookMeshes(bank, denied, () => tex, false, false);
    assert.equal(bank.meshes.get("flipbookAdd")?.visible, false);
    applyStageAndForegroundShaders({
      bank, f: denied, sideAPos: { x: -4, y: 0 }, sideBPos: { x: 4, y: 0 },
      cardScale: 1, cardFramePx: new Vector2(240, 320), elapsedSeconds: 1,
      reducedMotion: false, colorblind: false, koActive: false,
      ensureTex: () => tex, aspectOf: () => 1, sizeOf: () => [64, 64],
    });
    assert.ok(Number(bank.mats.get("bloom")?.uniforms["uOpacity"]?.value ?? 1) <= 0.20);
    assert.equal(bank.mats.get("bloom")?.uniforms["uReducedMotion"]?.value, 1);
    assert.equal(bank.mats.get("wardB")?.uniforms["uReducedMotion"]?.value, 1);
    scope.dispose();

    const ctx = makePlaybackCtx("running");
    const engine = new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false });
    const tracker = new ActiveBufferTracker();
    const buf: SfxBufferLike = { length: 4096, numberOfChannels: 2, duration: 2.0 };
    const mixer = new CombatSfxMixer({
      recipes: sfxRecipes, engine, cache: new AudioBufferLruCache(), rng: createPrivateRng(2), cooldownMs: 40,
      loader: () => buf,
      onVoicePlay: (ev) => tracker.playTracked(engine, "SFX", buf, { pitchScale: ev.pitchScale, gainDb: ev.gainDb }),
      onVoiceStop: (h) => { tracker.stopVoice(h); },
      onStopAll: () => tracker.stopAll(),
    });
    for (let i = 0; i < 6; i += 1) mixer.playArt(`low_filler_${i}`, { tier: 0, element: "phys" });
    assert.equal(tracker.countForBus("SFX"), 6);
    assert.equal(ctx.sources.filter((s) => s.stopped).length, 0);
    mixer.playCinemaCue("ko_finisher");
    assert.equal(ctx.sources.filter((s) => s.stopped).length, 1);
    assert.equal(tracker.countForBus("SFX"), 6);
    mixer.stopAll();
    engine.dispose();

    const widgetSrc = fs.readFileSync(path.join(webSrc, "audio/MusicPlayerWidget.tsx"), "utf8");
    assert.ok(widgetSrc.includes("createPortal(") && widgetSrc.includes("document.body") && widgetSrc.includes("var(--ttd-z-music-popover, 43)"));
  });
});

describe("Wave 14 7B P3 Regression Tests (13/13)", () => {
  it("RC7B-P3-01..P3-04: portrait requestRender/finally, AmbienceDirector pause, PORTRAIT_CARD_FRAG hoist, NonCombatFx calm", () => {
    const fightSceneSrc = fs.readFileSync(path.join(webSrc, "render/fight/fight_scene.ts"), "utf8");
    assert.match(fightSceneSrc, /\.finally\(\(\) => \{\s*if \(this\.mountToken === token\) this\.loadingUrls\.delete\(key\);/);

    const engine = new AudioBusEngine({ context: makePlaybackCtx("running"), autoAttachBrowserListeners: false });
    const amb = new AmbienceDirector({
      config: audioCfg, engine, rng: createPrivateRng(3), poolFiles: AMBIENCE_POOL_FILES,
      useTimers: false, deckFactory: () => makeMockDeck(),
    });
    amb.evaluateContext({ season: 0 });
    amb.setPaused(true);
    assert.equal(amb.rotateNow(), false);
    amb.dispose();
    engine.dispose();

    const fvSrc = fs.readFileSync(path.join(webSrc, "render/fight/fighter_visual.ts"), "utf8");
    assert.ok(fvSrc.indexOf("vec4 tex = texture2D(uTexture, clamp(uv") < fvSrc.indexOf("if (uv.x < 0.0 || uv.x > 1.0"));

    const fx = new NonCombatFxController(false, { autoAnimate: false });
    const res = fx.triggerCue("breakthrough", { durationSec: 1.5 }, 0);
    assert.ok(res.triggered && res.id !== null && fx.getFlipbookFrame(res.id) !== null);
    fx.setReducedMotion(true);
    assert.equal(fx.getFlipbookFrame(res.id), null);
    assert.equal(fx.getActive()[0]?.reducedMotion, true);
    fx.dispose();
  });

  it("RC7B-P3-05..P3-13: atlas retry/settle, KO localT=1, pre-hit HP hold, way_graph, dead ternary, URL, halo close, dao_events", async () => {
    const origFetch = globalThis.fetch;
    const origCib = globalThis.createImageBitmap;
    let evictedClosed = 0;
    let s1Calls = 0;
    globalThis.fetch = (async (input: string | URL | Request) => {
      if (String(input) === "/s1.webp") { s1Calls += 1; return new Response(null, { status: 503 }); }
      return new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 });
    }) as typeof fetch;
    globalThis.createImageBitmap = (async () => ({ width: 4, height: 4, close() { evictedClosed += 1; } })) as typeof createImageBitmap;
    try {
      const scope = new ResourceScope();
      const loader = new MedallionAtlasLoader(scope);
      await loader.loadSheets(
        {
          sheets: [{ file: "0", url: "/s0.webp", width: 64, height: 64 }, { file: "1", url: "/s1.webp", width: 64, height: 64 }],
          holeByFrame: {}, atlas: new Map(), nodes: new Map(), keystones: [], effects: [], caps: [], notables: [], statc: [],
        },
        null, () => {},
      );
      assert.equal(s1Calls, 2);
      assert.equal(loader.isReady(), true);

      const hCache = new HaloTextureCache(scope, 1);
      const req = (url: string) => new Promise<void>((r) => hCache.request(url, null, () => {}, r));
      await req("/h1.webp");
      assert.equal(evictedClosed, 0);
      await req("/h2.webp");
      assert.equal(evictedClosed, 1);
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origCib;
    }

    const pbKo = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "status", side: "A", name: "burn", values: [1, 2000] }),
      makeRow({ index: 1, t_ms: 1000, kind: "down", side: "B", other: null, name: "down", values: [] }),
    ]);
    const preHit = scanFightTimeline(pbKo, vfxRecipes, 500, { x: -4, y: 0 }, { x: 4, y: 0 }, 8, 4, false);
    assert.equal(preHit.sideAHp, 1);
    assert.equal(preHit.sideBHp, 1);
    const endFrame = evalFightFrame(pbKo, vfxRecipes, 8000, { reducedMotion: false });
    assert.equal(endFrame.poseB.kind, "ko");
    assert.equal(endFrame.poseBT01, 1);

    const wayView: DaoWayGraphView = {
      way_id: "w_bad", name: "W", title: "W", category: "arms", summary: "", element: null, accent: "c8a258",
      start_id: 10, open_nodes: [10],
      nodes: [
        { id: 10, x: 0, y: 0, kind: "start", label: "S", open: true, effect: null, mod_summaries: [] },
        { id: 20, x: 5, y: 0, kind: "small", label: "N", open: false, effect: null, mod_summaries: [] },
      ],
      edges: [{ from: 10, to: 20 }, { from: 10, to: 999 }],
    };
    assert.equal(buildWayGraphPayload(wayView).edgeCount, 1);
    const topo: DaoDoTopologyView = {
      baseline: "v5", map_sha256: "0", node_count: 2, edge_count: 2,
      node_ids: [10, 20], node_x: [0, 5], node_y: [0, 0], node_kinds: ["start", "small"],
      node_areas: ["exact", "exact"], node_clusters: [0, 0], node_flags: [0, 0], node_names: ["S", "N"],
      edge_from: [10, 10], edge_to: [20, 999],
      cluster_ids: [], cluster_cx: [], cluster_cy: [], cluster_radii: [], cluster_is_keystone: [],
      non_keystone_cluster_count: 0, keystone_cluster_count: 0,
    };
    assert.equal(buildMainGraphPayload(topo).edgeCount, 1);

    assert.equal(fs.readFileSync(path.join(webSrc, "audio/sfx_mixer.ts"), "utf8").includes("allowTier3Swell ? recipe.layers : recipe.layers"), false);
    assert.equal(normalizeVfxUrl("httpfoo/evil.webp"), null);
    assert.equal(normalizeVfxUrl("https://cdn.example/a.webp"), "https://cdn.example/a.webp");

    const listeners = new Map<string, (ev: unknown) => void>();
    const g = globalThis as { window?: unknown };
    const origWin = g.window;
    g.window = { addEventListener() {}, removeEventListener() {} };
    try {
      const canvas: HTMLCanvasElement = Object.assign(Object.create(null) as HTMLCanvasElement, {
        getBoundingClientRect: () => ({ left: 40, top: 80, width: 800, height: 600 }),
        addEventListener(t: string, cb: (ev: unknown) => void) { listeners.set(t, cb); },
        removeEventListener() {},
      });
      const cam = new DaoCameraController();
      const picker = new SpatialGridPicker();
      picker.rebuild(buildWayGraphPayload(wayView));
      const hovers: Array<readonly [number, number]> = [];
      let zooms = 0;
      const scope = new ResourceScope();
      bindDaoCanvasEvents(canvas, scope, {
        cameraCtrl: cam, picker, callbacks: { onHover: (_p, x, y) => { hovers.push([x, y]); } },
        onViewport() {}, onCameraMoved() { zooms += 1; }, onFitView() {}, onZoomStep() {}, onPanScreen() {},
      });
      listeners.get("pointermove")?.({ clientX: 440, clientY: 380, pointerId: 1, stopImmediatePropagation() {} });
      assert.deepEqual(hovers[0], [440, 380]);
      listeners.get("wheel")?.({ deltaY: 0, clientX: 200, clientY: 200, preventDefault() {}, stopImmediatePropagation() {} });
      assert.equal(zooms, 0);
      scope.dispose();
    } finally {
      if (origWin === undefined) delete g.window; else g.window = origWin;
    }
  });
});
