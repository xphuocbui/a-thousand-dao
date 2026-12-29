/**
 * Wave 16 Stage S2b Sub-Lane `7B` Regression Test Suite
 * (2 P0s + 3 P1s + 3 P2s + 2 P3s + `IC-W16-M1-12` + `IC-W16-M4-INT-03`).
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

import type { AudioCue, FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import type { AudioParamLike } from "../src/audio/audio_engine.js";
import type { SfxBufferLike } from "../src/audio/sfx_cache.js";
import type { StreamDeckLike } from "../src/audio/stream_deck.js";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");

const audioTypes = await import("../src/audio/audio_types.js");
const audioCfgRaw = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "assets/data/audio_config.json"), "utf8"),
) as { readonly ui: { readonly cues: Record<string, unknown> }; readonly sfx: { readonly cues: Record<string, unknown> } };
const audioCfg = audioTypes.parseAudioConfig(audioCfgRaw);
const vfxRecipes = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "assets/data/vfx_recipes.json"), "utf8"),
) as VfxRecipesBundle;

const { isAdditiveFlipbookUrl, isStrobeFlipbookUrl, normalizeVfxUrl } = await import(
  "../src/render/fight/archetypes.js"
);
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const {
  applyFlipbookMeshes,
  applyStatusAurasAndCompanion,
  applyXianxiaAndTribulation,
} = await import("../src/render/fight/fight_scene_layers.js");
const { applyStageAndForegroundShaders } = await import("../src/render/fight/fight_scene_stage.js");
const { resetGlobalFlashLimiterForTest } = await import("../src/render/fight/flash_safety.js");
const { STATUS_AURA_CB_TINTS } = await import("../src/render/fight/palette.js");
const { VFX_WARD_MANDALA_FRAG } = await import("../src/render/fight/shaders/backdrop_and_ui.js");
const { VFX_EARTH_FISSURE_FRAG } = await import("../src/render/fight/shaders/fields.js");
const { FIGHT_SHADERS } = await import("../src/render/fight/shaders/index.js");
const { resolveTribulationVfxState } = await import("../src/render/fight/vfx_beats.js");
const {
  clearVfxImageCache,
  getVfxImageCacheRefCount,
  isImageInRetryDelay,
  loadImageCached,
} = await import("../src/render/fight/vfx_recipes_loader.js");
const { SUBDUED_INK_IMPACT_MAX_OPACITY } = await import("../src/render/fight/vfx_flipbook_eval.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { computeRowFlashOnsets, resolveRowVfxRecipeKey } = await import(
  "../src/render/fight/vfx_timeline_scan.js"
);
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { DaoCameraController } = await import("../src/render/dao_do/dao_camera.js");
const { bindDaoCanvasEvents } = await import("../src/render/dao_do/dao_events.js");
const { createEdgeMesh } = await import("../src/render/dao_do/edge_mesh.js");
const { SpatialGridPicker } = await import("../src/render/dao_do/grid_picker.js");
const { resolveMainNodeSprite, resolveWayNodeSprite } = await import(
  "../src/render/dao_do/medallion_atlas.js"
);
const { buildWayGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const { EDGE_FLAG_ROUTE, NODE_KIND_SMALL } = await import("../src/render/dao_do/types.js");
const { NonCombatFxController, sampleFxEnvelope } = await import("../src/render/fx/non_combat_fx.js");
const { syncFxDomNode } = await import("../src/render/fx/non_combat_fx_dom.js");
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { AudioRuntime } = await import("../src/audio/audio_runtime.js");
const { MusicDirector } = await import("../src/audio/music_director.js");
const { bindMusicVolumePopoverDismiss } = await import("../src/audio/music_popover_dismiss.js");
const { AudioBufferLruCache } = await import("../src/audio/sfx_cache.js");
const { AsyncSfxLoader } = await import("../src/audio/sfx_loader.js");
const {
  dispatchReplyAudioCues,
  playGameSfx,
  playUiCue,
  registerCueRuntimeHandler,
} = await import("../src/audio/ui_cues.js");
const { registerHudPopoverEsc } = await import("../src/ui/input/input_guards.js");
const {
  AdditiveBlending,
  DataTexture,
  NormalBlending,
  PerspectiveCamera,
  RGBAFormat,
  SRGBColorSpace,
  Scene,
  UnsignedByteType,
  Vector2,
} = await import("three");

function makeRow(
  o: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">,
): LogRowDto {
  return {
    other: o.side === "A" ? "B" : "A",
    hit_kind: "art",
    values: [25, 20, 180, 100, 200, 100, 0, 0, 0, 0],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...o,
  };
}

function makePlayback(rows: LogRowDto[], overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  return {
    fight_id: "w16-7b",
    seed: "16",
    win_code: "A",
    ending: 0,
    duration_ms: 8000,
    side_a: {
      side: "A", person_id: "p_a", name: "A", realm_index: 2, portrait_path: null, element: "metal",
      hp_max: 200, qi_max: 120, hp_end: 140, qi_end: 80, dealt: 120, healed: 0, ward_paid: 0, down: false, fled: false,
    },
    side_b: {
      side: "B", person_id: "p_b", name: "B", realm_index: 2, portrait_path: null, element: "fire",
      hp_max: 200, qi_max: 120, hp_end: 0, qi_end: 20, dealt: 40, healed: 0, ward_paid: 0, down: true, fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
    ...overrides,
  };
}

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

function makeMockDeck(deferPlay = false): StreamDeckLike & { playCalls: number; srcWrites: number } {
  let innerSrc = "";
  return {
    get src() { return innerSrc; },
    set src(v: string) { innerSrc = v; this.srcWrites += 1; },
    loop: false,
    paused: true,
    currentTime: 0,
    duration: 180,
    volume: 1,
    playCalls: 0,
    srcWrites: 0,
    onEnded: null,
    async play() {
      this.playCalls += 1;
      if (!deferPlay) this.paused = false;
    },
    pause() { this.paused = true; },
    stop() { this.paused = true; this.currentTime = 0; innerSrc = ""; },
    setGain(g: number) { this.volume = g; },
    dispose() { this.onEnded = null; this.stop(); },
  };
}

function makePlaybackCtx(initialState: "running" | "suspended" = "running") {
  const sources: Array<{ started: boolean; stopped: boolean }> = [];
  return {
    currentTime: 1,
    state: initialState as string,
    destination: { connect() {}, disconnect() {} },
    sources,
    createGain() { return { gain: makeParam(1), connect() {}, disconnect() {} }; },
    createDynamicsCompressor() {
      return {
        threshold: makeParam(-8), knee: makeParam(8), ratio: makeParam(3),
        attack: makeParam(0.01), release: makeParam(0.15), connect() {}, disconnect() {},
      };
    },
    createBufferSource() {
      const rec = { started: false, stopped: false };
      sources.push(rec);
      return {
        buffer: null as unknown,
        playbackRate: makeParam(1),
        onended: null as (() => void) | null,
        connect() {},
        disconnect() {},
        start() { rec.started = true; },
        stop() { rec.stopped = true; },
      };
    },
    async resume() { this.state = "running"; },
    async suspend() { this.state = "suspended"; },
    async close() { this.state = "closed"; },
    async decodeAudioData(): Promise<SfxBufferLike> {
      return { length: 24000, numberOfChannels: 1, duration: 0.5 };
    },
  };
}

function withStubDom<T>(fn: () => T): T {
  const g = globalThis as { document?: unknown; Image?: unknown };
  const origDoc = g.document;
  const origImg = g.Image;
  g.document = { createElement: () => ({ width: 256, height: 340, getContext: () => null }) };
  g.Image = class {
    onerror: (() => void) | null = null;
    set src(_v: string) { queueMicrotask(() => this.onerror?.()); }
  };
  const restore = () => {
    if (origDoc === undefined) delete g.document; else g.document = origDoc;
    if (origImg === undefined) delete g.Image; else g.Image = origImg;
  };
  try {
    const out = fn();
    if (out instanceof Promise) return out.finally(restore) as T;
    restore();
    return out;
  } catch (err) {
    restore();
    throw err;
  }
}

describe("Wave 16 7B P0-01: Fight VFX Photosensitive Safety Hardening", () => {
  it("gates ALL 50 non-additive imp_* recipes including 4-hit 4x crucible-guard in evalFightFrame, FightScene, and applyFlipbookMeshes", () => withStubDom(() => {
    resetGlobalFlashLimiterForTest();
    let nonAdditiveStrobeCount = 0;
    for (const bucket of [vfxRecipes.arts, vfxRecipes.special, vfxRecipes.talismans]) {
      for (const [id, rec] of Object.entries(bucket)) {
        const url = normalizeVfxUrl(rec.signature?.impact_flipbook);
        if (url !== null && !isAdditiveFlipbookUrl(url, false) && isStrobeFlipbookUrl(url)) {
          nonAdditiveStrobeCount += 1;
          const row = makeRow({ index: 0, t_ms: 100, kind: "art", side: "A", name: id, vfx_recipe_key: id, values: [0, 0, 200, 100, 200, 100] });
          const onsets = computeRowFlashOnsets(vfxRecipes, row, false);
          assert.ok(onsets.flipbookT !== null, `${id} (${url}) must record flipbookT`);
        }
      }
    }
    assert.equal(nonAdditiveStrobeCount, 50, "expected all 50 non-additive imp_* recipes covered");

    for (const [art, dims] of [["crucible-guard", false], ["brush-the-sleeve", true]] as const) {
      const rows = [0, 200, 400, 600].map((t, i) =>
        makeRow({ index: i, t_ms: t, kind: "art", side: "A", name: art, vfx_recipe_key: art, values: [0, 0, 200, 100, 200, 100] }),
      );
      const pb = makePlayback(rows);
      const onsets3 = computeRowFlashOnsets(vfxRecipes, rows[3]!, false);
      assert.ok(onsets3.flipbookT !== null);
      const evalT = onsets3.flipbookT + 40;
      const f4 = evalFightFrame(pb, vfxRecipes, evalT, { reducedMotion: false, playbackSpeed: 4 });
      assert.equal(f4.flipbook.additive, false);
      assert.equal(f4.flashAdmitted, false);
      // RC-100: a denied ink impact dims below the WCAG general-flash step; a saturated red sheet switches off.
      assert.equal(f4.flipbook.active, dims);
      assert.ok(f4.flipbook.opacity <= SUBDUED_INK_IMPACT_MAX_OPACITY && f4.flipbook.opacity > 0 === dims);

      // FightScene wall-clock gate also subdues non-additive imp_* on Hit 4.
      const scope = new ResourceScope();
      const scene = new FightScene();
      try {
        scene.mount(scope, new Scene(), new PerspectiveCamera());
        scene.setPlayback(pb, vfxRecipes);
        scene.setPlaybackSpeed(4);
        scene.setTimeMs(evalT);
        assert.equal(scene.latestFrame()?.flashAdmitted, false);
        assert.ok((scene.latestFrame()?.flipbook.opacity ?? 1) <= SUBDUED_INK_IMPACT_MAX_OPACITY);

        // Defensive applyFlipbookMeshes guard caps fbNormMesh for strobe non-additive flipbooks when flashAdmitted === false.
        const bank = createFightMeshBank(scope, new Scene());
        const px = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
        const f1 = evalFightFrame(makePlayback([rows[0]!]), vfxRecipes, (computeRowFlashOnsets(vfxRecipes, rows[0]!, false).flipbookT ?? 390) + 40, { reducedMotion: false, playbackSpeed: 1 });
        assert.equal(f1.flipbook.active, true);
        applyFlipbookMeshes(bank, { ...f1, flashAdmitted: false }, () => px, false, false);
        assert.equal(bank.meshes.get("flipbook")?.visible, dims);
        if (dims) assert.ok(Number(bank.mats.get("flipbook")?.uniforms["uOpacity"]?.value) <= SUBDUED_INK_IMPACT_MAX_OPACITY);
        applyFlipbookMeshes(bank, { ...f1, flashAdmitted: false }, () => px, false, true);
        assert.equal(bank.meshes.get("flipbook")?.visible, false);
      } finally {
        scene.dispose();
        scope.dispose();
      }
    }
  }));

  it("gates tribSealMesh burst on WallBeatFlashGate denial (0 in P1 / <= 0.12 ambient in P2) and freezes sealScale under reducedMotion", () => withStubDom(() => {
    resetGlobalFlashLimiterForTest();
    // Phase 2 reducedMotion holds sealScale strictly constant across localT.
    const pal = { ink: [0.1, 0.1, 0.2] as const, mid: [0.5, 0.4, 0.9] as const, core: [1, 1, 1] as const };
    const p2CalmA = resolveTribulationVfxState(true, vfxRecipes, "tk_kim_loi_ton", 0.3, { x: 4, y: 0 }, { x: -4, y: 0 }, 0.1, 1.0, pal, true, true, true);
    const p2CalmB = resolveTribulationVfxState(true, vfxRecipes, "tk_kim_loi_ton", 0.3, { x: 4, y: 0 }, { x: -4, y: 0 }, 0.9, 2.0, pal, true, true, true);
    assert.equal(p2CalmA.sealScale, 3.9);
    assert.equal(p2CalmB.sealScale, 3.9);
    assert.ok(p2CalmA.sealOpacity <= 0.12);

    // 4 tribulation strikes within < 1000 ms wall clock on Phase 1 and Phase 2 bosses.
    const makeTribPb = (hpB: number) => makePlayback(
      [0, 100, 200, 300].map((t, i) =>
        makeRow({ index: i, t_ms: t, kind: "hit", side: "B", other: "A", name: "tribulation_strike", vfx_recipe_key: "tribulation_strike", values: [25, 20, 180, 100, hpB, 100, 0, 0, 0, 0] }),
      ),
      {
        side_b: {
          side: "B", person_id: "tk_kim_loi_ton", name: "tk_kim_loi_ton", realm_index: 4, portrait_path: null,
          element: "thunder", hp_max: 200, qi_max: 120, hp_end: hpB, qi_end: 80, dealt: 80, healed: 0, ward_paid: 0, down: false, fled: false,
        },
      },
    );

    const scope = new ResourceScope();
    const sceneP1 = new FightScene();
    const sceneP2 = new FightScene();
    try {
      sceneP1.mount(scope, new Scene(), new PerspectiveCamera());
      sceneP1.setPlayback(makeTribPb(180), vfxRecipes);
      sceneP1.setTimeMs(350);
      sceneP1.setTimeMs(450);
      sceneP1.setTimeMs(550);
      sceneP1.setTimeMs(660);
      const fP1 = sceneP1.latestFrame();
      assert.ok(fP1 !== null);
      assert.equal(fP1.flashAdmitted, false);
      assert.equal(fP1.tribulation.pillarOpacity, 0);
      assert.equal(fP1.tribulation.sealOpacity, 0);

      resetGlobalFlashLimiterForTest();
      sceneP2.mount(scope, new Scene(), new PerspectiveCamera());
      sceneP2.setPlayback(makeTribPb(60), vfxRecipes);
      sceneP2.setTimeMs(350);
      sceneP2.setTimeMs(450);
      sceneP2.setTimeMs(550);
      sceneP2.setTimeMs(660);
      const fP2 = sceneP2.latestFrame();
      assert.ok(fP2 !== null);
      assert.equal(fP2.flashAdmitted, false);
      assert.equal(fP2.tribulation.pillarOpacity, 0);
      assert.ok(fP2.tribulation.sealOpacity <= 0.12);

      const bank = createFightMeshBank(scope, new Scene());
      const px = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
      applyXianxiaAndTribulation(bank, fP2, () => px);
      assert.equal(bank.tribPillarMesh.visible, false);
      assert.equal(bank.tribSealMesh.visible, false);
      assert.equal(bank.tribSealMat.opacity, 0);
    } finally {
      sceneP1.dispose();
      sceneP2.dispose();
      scope.dispose();
    }
  }));

  it("registers KO beat key past t > koRowMs + 1250 ms and progress01 >= 0.985 fallback so 4 rapid scrubs deny imp_ko_heaven_shatter", () => withStubDom(() => {
    resetGlobalFlashLimiterForTest();
    const pbWithDown = makePlayback([
      makeRow({ index: 0, t_ms: 1000, kind: "down", side: "B", other: null, name: "down", values: [] }),
    ]);
    const lateKo = evalFightFrame(pbWithDown, vfxRecipes, 4000, { reducedMotion: false });
    assert.ok(lateKo.activeFlashBeatKeys?.includes("ko:1000"), "KO key must remain registered past +1250 ms");

    const pbFallback = makePlayback([]);
    const endKo = evalFightFrame(pbFallback, vfxRecipes, 7950, { reducedMotion: false });
    assert.ok(endKo.activeFlashBeatKeys?.includes("ko:end"), "progress01 >= 0.985 KO fallback must register ko:end");

    const scope = new ResourceScope();
    const scene = new FightScene();
    try {
      scene.mount(scope, new Scene(), new PerspectiveCamera());
      scene.setPlayback(pbWithDown, vfxRecipes);
      for (let i = 0; i < 3; i += 1) {
        scene.setTimeMs(500);
        scene.setTimeMs(4000);
        assert.equal(scene.latestFrame()?.flipbook.active, true);
      }
      scene.setTimeMs(500);
      scene.setTimeMs(4000);
      assert.equal(scene.latestFrame()?.flashAdmitted, false);
      assert.equal(scene.latestFrame()?.flipbook.active, false);
    } finally {
      scene.dispose();
      scope.dispose();
    }
  }));

  it("switches prop_phubao_channel_seal off AdditiveBlending under Calm/denied, zeroes bloom, meters reflect/return, and clamps fissure impactBloom", () => {
    const reflectRow = makeRow({ index: 0, t_ms: 200, kind: "reflect", side: "B", other: "A", name: "thorns", values: [18, 18, 182, 100, 200, 100] });
    assert.equal(computeRowFlashOnsets(vfxRecipes, reflectRow, false).damageOrKoT, 200);
    const returnRow = makeRow({ index: 1, t_ms: 300, kind: "return", side: "B", other: "A", name: "mirror", values: [12, 12, 170, 100, 200, 100] });
    assert.equal(computeRowFlashOnsets(vfxRecipes, returnRow, false).damageOrKoT, 300);

    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "pb_start", side: "A", name: "item_pb_jade_seal", values: [0, 0, 200, 100, 200, 100] }),
    ]);
    const live = evalFightFrame(pb, vfxRecipes, 220, { reducedMotion: false });
    assert.match(live.propBurn.url ?? "", /prop_phubao_channel_seal\.webp$/);

    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const px = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
    const apply = (frame: typeof live, rm: boolean) => applyStageAndForegroundShaders({
      bank, f: frame, sideAPos: { x: -3.55, y: 0 }, sideBPos: { x: 3.55, y: 0 },
      cardScale: 1, cardFramePx: new Vector2(220, 300), elapsedSeconds: 1,
      reducedMotion: rm, colorblind: false, koActive: false,
      ensureTex: () => px, aspectOf: () => 2 / 3, sizeOf: () => [128, 192],
    });

    apply(live, false);
    assert.equal(bank.mats.get("propBurn")?.blending, AdditiveBlending);
    assert.equal(bank.mats.get("propBurn")?.uniforms["uOpacity"]?.value, 0.9);

    apply({ ...live, flashAdmitted: false, flashIntensity: 0 }, false);
    assert.equal(bank.mats.get("propBurn")?.blending, NormalBlending);
    assert.ok(Number(bank.mats.get("propBurn")?.uniforms["uOpacity"]?.value ?? 1) <= 0.35);
    assert.equal(bank.mats.get("bloom")?.uniforms["uOpacity"]?.value, 0);
    assert.equal(bank.meshes.get("bloom")?.visible, false);

    apply(live, true);
    assert.equal(bank.mats.get("propBurn")?.blending, NormalBlending);
    assert.ok(Number(bank.mats.get("propBurn")?.uniforms["uOpacity"]?.value ?? 1) <= 0.35);

    const fissureMatch = VFX_EARTH_FISSURE_FRAG.match(/impactBloom\s*=[\s\S]*?mix\(\s*1\.0\s*,\s*([0-9.]+)\s*,\s*reduced\s*\)/);
    assert.ok(fissureMatch !== null && Number(fissureMatch[1]) <= 0.15);
    scope.dispose();
  });
});

describe("Wave 16 7B P0-02: Ward Mandala Ripple/Absorb Flash Ledger & Initial Uniform Schema", () => {
  it("caps 6 rapid 0-damage ward-soaked hits to <= 3 capping uRippleStrength <= 0.30 & zeroing uAbsorbPulse on denial, both 0 in Calm", () => {
    const rows: LogRowDto[] = [
      makeRow({ index: 0, t_ms: 0, kind: "effect", side: "B", other: null, name: "ward_raise:standing:0", values: [200, -1, 0, 200, 1] }),
      ...[100, 200, 300, 400, 500, 600].map((t, i) =>
        makeRow({ index: i + 1, t_ms: t, kind: "hit", side: "A", other: "B", name: "basic_attack", values: [20, 0, 200, 100, 200, 100, 0, 20, 0, 0] }),
      ),
    ];
    const pb = makePlayback(rows);
    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const px = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
    for (const hitT of [420, 520, 620]) {
      const f = evalFightFrame(pb, vfxRecipes, hitT, { reducedMotion: false });
      assert.equal(f.flashAdmitted, false, `hit at ${hitT} must be flash-denied`);
      assert.ok(f.sideBWard.rippleStrength > 0 && f.sideBWard.rippleStrength <= 0.30);
      assert.equal(f.sideBWard.absorbPulse, 0);
      applyStageAndForegroundShaders({
        bank, f, sideAPos: { x: -3.55, y: 0 }, sideBPos: { x: 3.55, y: 0 },
        cardScale: 1, cardFramePx: new Vector2(220, 300), elapsedSeconds: 1,
        reducedMotion: false, colorblind: false, koActive: false,
        ensureTex: () => px, aspectOf: () => 1, sizeOf: () => [64, 64],
      });
      assert.ok(Number(bank.mats.get("wardB")?.uniforms["uRippleStrength"]?.value) <= 0.30);
      assert.equal(bank.mats.get("wardB")?.uniforms["uAbsorbPulse"]?.value, 0);
      assert.equal(bank.mats.get("wardB")?.uniforms["uFlashAllowed"]?.value, 0);
    }

    // Calm / reducedMotion zeroes uRippleStrength and uAbsorbPulse on ALL hits including Hit 1.
    for (const hitT of [120, 220, 320]) {
      const fCalm = evalFightFrame(pb, vfxRecipes, hitT, { reducedMotion: true });
      assert.equal(fCalm.sideBWard.rippleStrength, 0);
      assert.equal(fCalm.sideBWard.absorbPulse, 0);
      applyStageAndForegroundShaders({
        bank, f: fCalm, sideAPos: { x: -3.55, y: 0 }, sideBPos: { x: 3.55, y: 0 },
        cardScale: 1, cardFramePx: new Vector2(220, 300), elapsedSeconds: 1,
        reducedMotion: true, colorblind: false, koActive: false,
        ensureTex: () => px, aspectOf: () => 1, sizeOf: () => [64, 64],
      });
      assert.equal(bank.mats.get("wardB")?.uniforms["uCalmMode"]?.value, 1);
      assert.equal(bank.mats.get("wardB")?.uniforms["uRippleStrength"]?.value, 0);
      assert.equal(bank.mats.get("wardB")?.uniforms["uAbsorbPulse"]?.value, 0);
    }
    assert.match(VFX_WARD_MANDALA_FRAG, /uniform\s+float\s+uCalmMode\s*;/);
    assert.match(VFX_WARD_MANDALA_FRAG, /float\s+flashGate\s*=\s*clamp\(uFlashAllowed,\s*0\.0,\s*1\.0\)\s*\*\s*motionOn\s*;/);
    scope.dispose();
  });

  it("declares EVERY GLSL uniform on initial createFightMeshBank material.uniforms before compilation", () => {
    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const parseUniforms = (glsl: string): string[] =>
      Array.from(glsl.matchAll(/uniform\s+\w+\s+(\w+)(?:\[\d+\])?\s*;/g), (m) => m[1]!);

    const pairs: Array<readonly [string, string, Record<string, unknown>]> = [
      ["wardA", "vfx_ward_mandala", bank.mats.get("wardA")!.uniforms],
      ["wardB", "vfx_ward_mandala", bank.mats.get("wardB")!.uniforms],
      ["qiBeam", "vfx_qi_beam", bank.mats.get("qiBeam")!.uniforms],
      ...bank.projSpriteMats.map((m, i) => [`projSpriteMats[${i}]`, "vfx_projectile_sprite", m.uniforms] as const),
    ];
    for (const [label, shaderName, uniforms] of pairs) {
      const def = FIGHT_SHADERS[shaderName];
      assert.ok(def !== undefined);
      for (const u of parseUniforms(def.fragmentShader)) {
        assert.ok(u in uniforms, `${label} (${shaderName}) missing initial uniform "${u}"`);
      }
    }
    scope.dispose();
  });
});

describe("Wave 16 7B P1-01: Global Non-Combat FX Photosensitive Limiter & Calm Ring", () => {
  it("caps auction_win, craft_masterwork, and alchemy to <= 3 in 1000 ms", () => {
    for (const cue of ["auction_win", "craft_masterwork", "alchemy"] as const) {
      resetGlobalFlashLimiterForTest();
      const ctrl = new NonCombatFxController(false, { autoAnimate: false });
      let admitted = 0;
      let rateLimited = 0;
      for (let i = 0; i < 10; i += 1) {
        const res = ctrl.triggerCue(cue, {}, i * 50);
        if (res.triggered) admitted += 1;
        else if (res.reason === "flash_rate_limit") rateLimited += 1;
      }
      assert.ok(admitted <= 3, `${cue} admitted ${admitted} > 3`);
      assert.equal(admitted, 3);
      assert.equal(rateLimited, 7);
      ctrl.dispose();
    }
  });

  it("enforces divine_ripple (<=2/s, 500 ms gap, replace existing) and tribulation_flash (<=3/s, 340 ms gap) in Calm mode with static ring", () => {
    resetGlobalFlashLimiterForTest();
    const ctrl = new NonCombatFxController(true, { autoAnimate: false });
    const rippleResults = [0, 20, 40, 60, 80].map((t) => ctrl.playDivineRipple({ reducedMotion: true }, t));
    assert.equal(rippleResults.filter((r) => r.triggered).length, 1);
    assert.equal(ctrl.playDivineRipple({ reducedMotion: true }, 520).triggered, true);
    assert.equal(ctrl.getActive().filter((a) => a.kind === "divine_ripple").length, 1, "must replace active divine_ripple");
    assert.equal(ctrl.playDivineRipple({ reducedMotion: true }, 950).triggered, false, "divine_ripple <= 2/s");
    ctrl.dispose();

    resetGlobalFlashLimiterForTest();
    const ctrlFlash = new NonCombatFxController(true, { autoAnimate: false });
    const flashBurst = [0, 20, 40, 60, 80].map((t) => ctrlFlash.trigger("tribulation_flash", { reducedMotion: true }, t));
    assert.equal(flashBurst.filter((r) => r.triggered).length, 1);
    assert.equal(ctrlFlash.trigger("tribulation_flash", { reducedMotion: true }, 350).triggered, true);
    assert.equal(ctrlFlash.trigger("tribulation_flash", { reducedMotion: true }, 700).triggered, true);
    assert.equal(ctrlFlash.trigger("tribulation_flash", { reducedMotion: true }, 950).triggered, false);

    // syncFxDomNode holds dom.ring.style.transform static at scale(1.000) when reducedMotion === true.
    const active = ctrlFlash.getActive()[0]!;
    const makeEl = (): HTMLElement =>
      Object.assign(Object.create(null) as HTMLElement, { style: { opacity: "", transform: "", width: "", height: "" } });
    const dom = { root: makeEl(), bloom: makeEl(), ring: makeEl(), aura: null, flipbook: null, sparks: [] };
    syncFxDomNode(dom, { ...active, elapsedSec: 0.05 }, sampleFxEnvelope({ ...active, elapsedSec: 0.05 }));
    assert.equal(dom.ring.style.transform, "scale(1.000)");
    syncFxDomNode(dom, { ...active, elapsedSec: 0.35 }, sampleFxEnvelope({ ...active, elapsedSec: 0.35 }));
    assert.equal(dom.ring.style.transform, "scale(1.000)");
    ctrlFlash.dispose();
  });

  it("shares one global flash ledger across Controller A -> Controller B and FightScene -> NonCombatFxController", () => withStubDom(() => {
    resetGlobalFlashLimiterForTest();
    const ctrlA = new NonCombatFxController(false, { autoAnimate: false });
    assert.equal(ctrlA.trigger("tribulation_flash", {}, 0).triggered, true);
    assert.equal(ctrlA.trigger("tribulation_flash", {}, 350).triggered, true);
    assert.equal(ctrlA.trigger("tribulation_flash", {}, 700).triggered, true);
    ctrlA.dispose();

    const ctrlB = new NonCombatFxController(false, { autoAnimate: false });
    const fourth = ctrlB.trigger("tribulation_flash", {}, 750);
    assert.equal(fourth.triggered, false);
    assert.equal(fourth.reason, "flash_rate_limit");
    ctrlB.dispose();

    resetGlobalFlashLimiterForTest();
    const ctrlReset = new NonCombatFxController(false, { autoAnimate: false });
    assert.equal(ctrlReset.trigger("tribulation_flash", {}, 750).triggered, true);
    ctrlReset.dispose();

    // Cross-route FightScene -> NonCombatFxController sharing real wall clock.
    resetGlobalFlashLimiterForTest();
    const scope = new ResourceScope();
    const fsScene = new FightScene();
    try {
      fsScene.mount(scope, new Scene(), new PerspectiveCamera());
      const rows = [0, 100, 200].map((t, i) => makeRow({ index: i, t_ms: t, kind: "hit", side: "A", name: "basic_attack", vfx_recipe_key: "basic_attack" }));
      fsScene.setPlayback(makePlayback(rows), vfxRecipes);
      fsScene.setTimeMs(10);
      fsScene.setTimeMs(110);
      fsScene.setTimeMs(210);
      const ncAfterFight = new NonCombatFxController(false, { autoAnimate: false });
      const crossRoute = ncAfterFight.trigger("breakthrough");
      assert.equal(crossRoute.triggered, false);
      assert.equal(crossRoute.reason, "flash_rate_limit");
      ncAfterFight.dispose();
    } finally {
      fsScene.dispose();
      scope.dispose();
      resetGlobalFlashLimiterForTest();
    }
  }));
});

describe("Wave 16 7B P1-02: Dao Do Canvas Arrow/Home/Shift+Arrow/Enter/P Bindings", () => {
  it("pans on Arrows, steps on Shift+Arrows, centers on Home, activates on Enter/P, and never hijacks W/A/S/D", () => {
    const listeners = new Map<string, Set<(ev: Event) => void>>();
    const g = globalThis as { window?: unknown; document?: unknown };
    const origWin = g.window;
    const origDoc = g.document;
    g.window = {
      addEventListener(type: string, cb: (ev: Event) => void) {
        const s = listeners.get(type) ?? new Set();
        s.add(cb);
        listeners.set(type, s);
      },
      removeEventListener(type: string, cb: (ev: Event) => void) { listeners.get(type)?.delete(cb); },
    };
    g.document = { activeElement: null };

    try {
      const canvas = Object.assign(Object.create(null) as HTMLCanvasElement, {
        addEventListener() {},
        removeEventListener() {},
      });
      const scope = new ResourceScope();
      const pans: Array<readonly [number, number]> = [];
      const steps: Array<readonly [number, number]> = [];
      let centered = 0;
      let activated = 0;
      bindDaoCanvasEvents(canvas, scope, {
        cameraCtrl: new DaoCameraController(),
        picker: new SpatialGridPicker(),
        callbacks: {},
        onViewport() {},
        onCameraMoved() {},
        onFitView() {},
        onZoomStep() {},
        onPanScreen(dx, dy) { pans.push([dx, dy]); },
        onStepSelection(dx, dy) { steps.push([dx, dy]); },
        onCenterOpen() { centered += 1; },
        onActivateSelected() { activated += 1; },
      });

      const handler = [...(listeners.get("keydown") ?? [])][0]!;
      const dispatch = (key: string, shiftKey = false) => {
        let stopped = false;
        handler(Object.assign(Object.create(null) as Event, {
          key, shiftKey, defaultPrevented: false, ctrlKey: false, metaKey: false, altKey: false,
          stopImmediatePropagation() { stopped = true; },
        }));
        return stopped;
      };

      for (const ch of ["w", "a", "s", "d", "W", "A", "S", "D"]) {
        assert.equal(dispatch(ch), false, `key "${ch}" must NOT be captured`);
      }
      assert.equal(pans.length, 0);

      assert.equal(dispatch("ArrowLeft"), true);
      assert.equal(dispatch("ArrowRight"), true);
      assert.equal(dispatch("ArrowUp"), true);
      assert.equal(dispatch("ArrowDown"), true);
      assert.deepEqual(pans, [[90, 0], [-90, 0], [0, 90], [0, -90]]);

      assert.equal(dispatch("ArrowLeft", true), true);
      assert.equal(dispatch("ArrowDown", true), true);
      assert.deepEqual(steps, [[-1, 0], [0, 1]]);

      assert.equal(dispatch("Home"), true);
      assert.equal(centered, 1);
      assert.equal(dispatch("Enter"), true);
      assert.equal(dispatch("p"), true);
      assert.equal(activated, 2);
      scope.dispose();
    } finally {
      if (origWin === undefined) delete g.window; else g.window = origWin;
      if (origDoc === undefined) delete g.document; else g.document = origDoc;
    }
  });
});

describe("Wave 16 7B P1-03 & P2-03 & IC-W16-M4-INT-03: MusicPlayerWidget Capture-Phase Escape, Z-Order & Auto-Close", () => {
  it("unwinds in capture phase before pre-registered bubble shell listener, guards text/IME/higher-popover, and auto-closes on full-screen", () => {
    const captureListeners: Array<(ev: KeyboardEvent) => void> = [];
    const bubbleListeners: Array<(ev: KeyboardEvent) => void> = [];
    const g = globalThis as { window?: unknown; document?: unknown; MutationObserver?: unknown };
    const origWin = g.window;
    const origDoc = g.document;
    const origMo = g.MutationObserver;

    let covered = false;
    let activeEl: { tagName: string; type?: string } | null = null;
    let moCallback: (() => void) | null = null;
    g.window = {
      addEventListener(type: string, cb: (ev: KeyboardEvent) => void, capture?: boolean) {
        if (type !== "keydown") return;
        if (capture === true) captureListeners.push(cb);
        else bubbleListeners.push(cb);
      },
      removeEventListener(type: string, cb: (ev: KeyboardEvent) => void, capture?: boolean) {
        if (type !== "keydown") return;
        const arr = capture === true ? captureListeners : bubbleListeners;
        const idx = arr.indexOf(cb);
        if (idx >= 0) arr.splice(idx, 1);
      },
    };
    g.document = {
      body: {},
      get activeElement() { return activeEl; },
      querySelector: () => (covered ? {} : null),
      addEventListener() {},
      removeEventListener() {},
    };
    g.MutationObserver = class {
      constructor(cb: () => void) { moCallback = cb; }
      observe() {}
      disconnect() { moCallback = null; }
    };

    try {
      let shellEscCount = 0;
      const shellBubble = (ev: KeyboardEvent) => {
        if (!ev.defaultPrevented && ev.key === "Escape") shellEscCount += 1;
      };
      (g.window as Window).addEventListener("keydown", shellBubble);

      let closedCount = 0;
      const cleanup = bindMusicVolumePopoverDismiss({ onClose: () => { closedCount += 1; } });

      const dispatchEsc = (extra?: { isComposing?: boolean; defaultPrevented?: boolean }) => {
        let stopped = false;
        let prevented = extra?.defaultPrevented === true;
        const ev = Object.assign(Object.create(null) as KeyboardEvent, {
          key: "Escape",
          isComposing: extra?.isComposing === true,
          get defaultPrevented() { return prevented; },
          preventDefault() { prevented = true; },
          stopPropagation() { stopped = true; },
        });
        for (const fn of [...captureListeners]) fn(ev);
        if (!stopped) for (const fn of [...bubbleListeners]) fn(ev);
        return { stopped, prevented };
      };

      // Focused text input must NOT close the volume popover.
      activeEl = { tagName: "INPUT", type: "text" };
      dispatchEsc();
      assert.equal(closedCount, 0);

      // Active IME composition must NOT close the volume popover.
      activeEl = null;
      dispatchEsc({ isComposing: true });
      assert.equal(closedCount, 0);

      // Higher zRank HUD popover suppresses music popover Escape.
      const unregHigher = registerHudPopoverEsc("higher-popover", 40);
      dispatchEsc();
      assert.equal(closedCount, 0);
      unregHigher();

      // Normal Escape closes popover in capture phase AND prevents bubble-phase shell listener double-firing.
      shellEscCount = 0;
      const res = dispatchEsc();
      assert.equal(closedCount, 1);
      assert.equal(res.stopped, true);
      assert.equal(res.prevented, true);
      assert.equal(shellEscCount, 0);

      // Higher surface mounting auto-closes via MutationObserver.
      covered = true;
      (moCallback as (() => void) | null)?.();
      assert.equal(closedCount, 2);
      cleanup();

      // Static tokens & style checks (`IC-W16-M4-INT-03`).
      const widgetSrc = fs.readFileSync(path.join(webSrc, "audio/MusicPlayerWidget.tsx"), "utf8");
      assert.match(widgetSrc, /var\(--ttd-z-music-popover,\s*43\)/);
      assert.match(widgetSrc, /fontSize:\s*"var\(--ttd-text-xs\)"/);
      assert.doesNotMatch(widgetSrc, /fontSize:\s*"11px"/);
      assert.match(widgetSrc, /bindMusicVolumePopoverDismiss/);
    } finally {
      if (origWin === undefined) delete g.window; else g.window = origWin;
      if (origDoc === undefined) delete g.document; else g.document = origDoc;
      if (origMo === undefined) delete g.MutationObserver; else g.MutationObserver = origMo;
    }
  });
});

describe("Wave 16 7B P2-01 & P2-02: Phù Bảo Recipes, KO/CB Status Auras, Dao Do Edge Mask & maxTextureSize", () => {
  it("RC16-7B-P2-01: resolves pb_start/pb_interrupt via row.kind, hides KO status auras, and tints CB auras with Okabe-Ito", () => {
    const pbStartRow = makeRow({ index: 0, t_ms: 100, kind: "pb_start", side: "A", name: "item_pb_99", vfx_recipe_key: null });
    const pbIntRow = makeRow({ index: 1, t_ms: 400, kind: "pb_interrupt", side: "A", name: "item_pb_99", vfx_recipe_key: null });
    assert.equal(resolveRowVfxRecipeKey(vfxRecipes, pbStartRow, false), "pb_start");
    assert.equal(resolveRowVfxRecipeKey(vfxRecipes, pbIntRow, false), "pb_interrupt");

    const fStart = evalFightFrame(makePlayback([pbStartRow]), vfxRecipes, 220, { reducedMotion: false });
    assert.equal(fStart.activeArtName, "pb_start");
    assert.equal(fStart.activeArchetype, "calligraphy_talisman_stamp");

    const fInt = evalFightFrame(makePlayback([pbIntRow]), vfxRecipes, 500, { reducedMotion: false });
    assert.equal(fInt.activeArtName, "pb_interrupt");
    assert.equal(fInt.activeArchetype, "mirror_reflect_prism");

    // Status auras hidden on KO'd side & tinted via Okabe-Ito when colorblind === true.
    const pbStatus = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "status", side: "B", other: "A", name: "burn", values: [1, 3000] }),
      makeRow({ index: 1, t_ms: 100, kind: "status", side: "A", other: "B", name: "poison", values: [1, 3000] }),
      makeRow({ index: 2, t_ms: 200, kind: "down", side: "B", other: null, name: "down", values: [] }),
    ]);
    const fKo = evalFightFrame(pbStatus, vfxRecipes, 350, { reducedMotion: false });
    assert.equal(fKo.poseA.kind !== "ko", true);
    assert.equal(fKo.poseB.kind, "ko");
    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const px = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
    applyStatusAurasAndCompanion(bank, fKo, () => px, { x: -4, y: 0 }, { x: 4, y: 0 }, 1, 0.5, false, true);
    assert.equal(bank.statusAuraMeshes.A[0]?.visible, true);
    assert.equal(bank.statusAuraMeshes.B[0]?.visible, false, "KO'd fighter must hide all status auras");
    const outRgb = bank.statusAuraMats.A[0]!.color.getRGB({ r: 0, g: 0, b: 0 }, SRGBColorSpace);
    const burnCb = STATUS_AURA_CB_TINTS["burn"]!;
    assert.ok(Math.abs(outRgb.r - burnCb[0]) < 0.01 && Math.abs(outRgb.g - burnCb[1]) < 0.01 && Math.abs(outRgb.b - burnCb[2]) < 0.01);
    scope.dispose();
  });

  it("RC16-7B-P2-02: removes EDGE_VERT (cA>=1.5&&cB>=1.5) chord override and scales medallion UV inset by maxTextureSize", () => {
    const edgeSrc = fs.readFileSync(path.join(webSrc, "render/dao_do/edge_mesh.ts"), "utf8");
    assert.doesNotMatch(edgeSrc, /cA\s*>=\s*1\.5\s*&&\s*cB\s*>=\s*1\.5/);
    assert.match(edgeSrc, /else\s+if\s*\(\s*isRouteEdge\s*>\s*0\.5\s*\)/);

    // Triangle (10-20-30): route [20, 30] from open {10} must NOT light chord edge (10-30).
    const triPayload = buildWayGraphPayload({
      way_id: "w_tri", name: "Tri", title: "Tri", category: "arms", summary: "", element: null, accent: "c8a258",
      start_id: 10, open_nodes: [10],
      nodes: [
        { id: 10, x: 0, y: 0, kind: "start", label: "S", open: true, effect: null, mod_summaries: [] },
        { id: 20, x: 2, y: 0, kind: "small", label: "A", open: false, effect: null, mod_summaries: [] },
        { id: 30, x: 1, y: 2, kind: "small", label: "B", open: false, effect: null, mod_summaries: [] },
      ],
      edges: [{ from: 10, to: 20 }, { from: 20, to: 30 }, { from: 10, to: 30 }],
    });
    const scope = new ResourceScope();
    const dummyState = scope.createDataTexture(new Uint8Array(16), 2, 2, RGBAFormat, UnsignedByteType);
    const edgeMesh = createEdgeMesh(scope, triPayload, dummyState, 2, 2);
    edgeMesh.uploadRouteEdges(triPayload, [20, 30], new Set([10]));
    const eFlags = [edgeMesh.edgeBytes[3]!, edgeMesh.edgeBytes[7]!, edgeMesh.edgeBytes[11]!];
    assert.equal((eFlags[0]! & EDGE_FLAG_ROUTE) !== 0, true, "10-20 root step lit");
    assert.equal((eFlags[1]! & EDGE_FLAG_ROUTE) !== 0, true, "20-30 walked step lit");
    assert.equal((eFlags[2]! & EDGE_FLAG_ROUTE) !== 0, false, "10-30 triangle chord must stay unlit");
    scope.dispose();

    // Medallion half-texel inset adapts to maxTextureSize < 2048.
    const catalog = {
      sheets: [{ file: "s0.webp", url: "/s0.webp", width: 2048, height: 2048 }],
      holeByFrame: { small: 0.3 },
      atlas: new Map([["statc_hp_small", { sheetIndex: 0, x: 0, y: 0, size: 128 }]]),
      nodes: new Map([[1, { iconKey: "statc_hp_small", frameKind: "small", tintSrgb: [1, 1, 1] as const }]]),
      keystones: [], effects: [], caps: [], notables: [], statc: ["statc_hp_small"],
    };
    const hi = resolveMainNodeSprite(catalog, 1, NODE_KIND_SMALL, 2048);
    const lo = resolveMainNodeSprite(catalog, 1, NODE_KIND_SMALL, 1024);
    assert.ok(hi !== null && lo !== null);
    assert.ok(Math.abs(hi.u0 - 0.5 / 2048) < 1e-9);
    assert.ok(Math.abs(lo.u0 - 1.0 / 2048) < 1e-9, "1024 maxTextureSize doubles half-texel inset");
    const wayLo = resolveWayNodeSprite(catalog, { wayId: "w", category: "arms", element: null }, 1, NODE_KIND_SMALL, "n", "hp", [1, 1, 1], 1024);
    assert.ok(wayLo !== null && Math.abs(wayLo.u0 - 1.0 / 2048) < 1e-9);
  });
});

describe("Wave 16 7B P3-01, P3-02 & IC-W16-M1-12: Audio Hardening, Refcounted ImageCache & AudioCue Dispatch", () => {
  it("RC16-7B-P3-01: avoids double startNextTrack on unpause, discards late combat decodes after clearCombatSfxCache, and skips muted cueRouter", async () => {
    // 1. Suspended deck unpause never double-starts track.
    const engine = new AudioBusEngine({ autoAttachBrowserListeners: false });
    const decks = [makeMockDeck(true), makeMockDeck(true)];
    let idx = 0;
    const dir = new MusicDirector({ config: audioCfg, engine, useTimers: false, deckFactory: () => decks[idx++]! });
    dir.evaluateContext({ inMenu: false });
    const writesAfterInit = decks[0]!.srcWrites + decks[1]!.srcWrites;
    assert.equal(writesAfterInit, 1);
    dir.setPaused(true);
    dir.setPaused(false);
    assert.equal(decks[0]!.srcWrites + decks[1]!.srcWrites, 1, "unpause must not call startNextTrack a second time");
    dir.dispose();
    engine.dispose();

    // 2. AsyncSfxLoader combatLoadEpoch discards late non-ui decodes while keeping ui/* loads alive.
    let resolveCombat: ((b: ArrayBuffer) => void) | null = null;
    let resolveUi: ((b: ArrayBuffer) => void) | null = null;
    const ctx = makePlaybackCtx("running");
    const cache = new AudioBufferLruCache(1024 * 1024);
    const loader = new AsyncSfxLoader({
      engine: new AudioBusEngine({ context: ctx, autoAttachBrowserListeners: false }),
      cache,
      fetchFn: async (url) => ({
        ok: true,
        arrayBuffer: () => new Promise<ArrayBuffer>((res) => {
          if (url.includes("/ui/")) resolveUi = res;
          else resolveCombat = res;
        }),
      }),
    });
    let combatReadyCalled = 0;
    let uiReadyCalled = 0;
    loader.getSync("combat/slash_01", () => { combatReadyCalled += 1; });
    loader.getSync("ui/button_click", () => { uiReadyCalled += 1; });
    await Promise.resolve();
    loader.invalidateCombatLoads();
    (resolveCombat as ((b: ArrayBuffer) => void) | null)?.(new ArrayBuffer(64));
    (resolveUi as ((b: ArrayBuffer) => void) | null)?.(new ArrayBuffer(64));
    await new Promise((r) => setTimeout(r, 15));
    assert.equal(cache.get("combat/slash_01"), null, "invalidated combat stem must not repopulate cache");
    assert.equal(combatReadyCalled, 0, "invalidated combat stem must not fire readyCallback");
    assert.ok(cache.get("ui/button_click") !== null, "ui/* decode must survive combat cache invalidation");
    assert.equal(uiReadyCalled, 1);

    // 3. Muted playUi / playSfx do NOT consume cueRouter voice/cooldown or fetch, while tribulation_pass still exits storm.
    let fetchCount = 0;
    const rt = new AudioRuntime({
      context: makePlaybackCtx("running"),
      useTimers: false,
      attachBrowserEvents: false,
      deckFactory: () => makeMockDeck(),
      fetchFn: async () => { fetchCount += 1; return { ok: true, arrayBuffer: async () => new ArrayBuffer(64) }; },
    });
    rt.configure(audioCfg);
    rt.updateWorldContext({ onTitleScreen: false, season: 0 });
    rt.updateShellContext({ activeFullKind: "tribulation", inTribulation: true });
    rt.engine.setMasterMute(true);
    assert.equal(rt.playUi("button_click"), false);
    assert.equal(rt.playSfx("turn_settle"), false);
    assert.equal(fetchCount, 0, "muted playUi/playSfx must not fetch");
    assert.equal(rt.getCueRouter()?.uiVoices.activeCount(), 0);
    assert.equal(rt.getCueRouter()?.sfxVoices.activeCount(), 0);
    // Tribulation pass state transition still runs while muted.
    rt.playSfx("tribulation_pass");
    assert.notEqual(rt.getMusicDirector()?.state().activePool, "tribulation");
    // Unmute immediately: button_click must NOT be blocked by a muted cooldown!
    rt.engine.setMasterMute(false);
    assert.equal(rt.playUi("button_click"), true);
    rt.dispose();
  });

  it("RC16-7B-P3-02: refcounts FightScene imageCache across overlapping StrictMode mounts", async () => withStubDom(async () => {
    clearVfxImageCache();
    const scopeA = new ResourceScope();
    const scopeB = new ResourceScope();
    const sceneA = new FightScene();
    const sceneB = new FightScene();
    try {
      sceneA.mount(scopeA, new Scene(), new PerspectiveCamera());
      assert.equal(getVfxImageCacheRefCount(), 1);
      await loadImageCached("/assets/vfx/missing_probe.webp");
      assert.equal(isImageInRetryDelay("/assets/vfx/missing_probe.webp"), true);

      // Second overlapping mount MUST NOT clear retry delay or active cache.
      sceneB.mount(scopeB, new Scene(), new PerspectiveCamera());
      assert.equal(getVfxImageCacheRefCount(), 2);
      assert.equal(isImageInRetryDelay("/assets/vfx/missing_probe.webp"), true);

      // Disposing A drops refcount to 1, keeping cache alive for B.
      sceneA.dispose();
      assert.equal(getVfxImageCacheRefCount(), 1);
      assert.equal(isImageInRetryDelay("/assets/vfx/missing_probe.webp"), true);

      // Disposing B drops refcount to 0 and clears cache + retry backoff.
      sceneB.dispose();
      assert.equal(getVfxImageCacheRefCount(), 0);
      assert.equal(isImageInRetryDelay("/assets/vfx/missing_probe.webp"), false);
    } finally {
      sceneA.dispose();
      sceneB.dispose();
      scopeA.dispose();
      scopeB.dispose();
      clearVfxImageCache();
    }
  }));

  it("IC-W16-M1-12: playUiCue, playGameSfx, and dispatchReplyAudioCues handle all canonical audio_config keys", () => {
    const playedUi: string[] = [];
    const playedSfx: string[] = [];
    registerCueRuntimeHandler({
      playUi: (cue) => { playedUi.push(String(cue)); return true; },
      playSfx: (cue) => { playedSfx.push(String(cue)); return true; },
    });
    try {
      for (const uiKey of Object.keys(audioCfgRaw.ui.cues)) {
        assert.equal(playUiCue(uiKey), true, `playUiCue must accept "${uiKey}"`);
      }
      for (const sfxKey of Object.keys(audioCfgRaw.sfx.cues)) {
        assert.equal(playGameSfx(sfxKey), true, `playGameSfx must accept "${sfxKey}"`);
      }
      playedUi.length = 0;
      playedSfx.length = 0;
      const replyCues: AudioCue[] = [
        { kind: "ui_click", cue_id: "button_click" },
        { kind: "ui_click", cue_id: "alert_warn" },
        { kind: "ui_click", cue_id: "toast_notify" },
        { kind: "sfx", cue_id: "turn_settle" },
        { kind: "season_advance", season: 1 },
      ];
      assert.equal(dispatchReplyAudioCues(replyCues), 4);
      assert.deepEqual(playedUi, ["button_click", "alert_warn", "toast_notify"]);
      assert.deepEqual(playedSfx, ["turn_settle"]);
    } finally {
      registerCueRuntimeHandler(null);
    }
  });
});
