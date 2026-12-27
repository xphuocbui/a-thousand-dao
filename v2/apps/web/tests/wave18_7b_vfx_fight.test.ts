/**
 * Wave 18 Sub-Lane `7B-vfx-fight` Mandatory P1 Regression Test Suite
 *
 * Covers BOTH P1 `[VISUAL]` RCs from `production/qa/swarm-audit-r11/consolidated/M4_RENDER_UI.md`:
 * - `RC18-7B-01` (`[REGRESSION][VISUAL]`): Eliminate behind-portrait `daoArray` / `auraA` / `auraB`
 *   glow seams (even at `Ward 0`), widen `quadGuard` horizontal feather in `shaders/fields.ts`,
 *   and align `wardA`/`wardB` to v1's `±0.64 * PORTRAIT_CARD_W` tracked to live `anchor("chest")`.
 * - `RC18-7B-02` (`[VISUAL]`, `IC-W18-M4-INT-01`): Anchor Fight Arena floating damage & `KO!`
 *   spawn coordinates cleanly above portrait tops (`vfx_timeline_scan.ts`) so `-701`/`KO!`
 *   never clip onto Portrait A's right border.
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
import type { Vector2 as ThreeVector2, WebGLRenderer } from "three";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");
const vfxRecipes = JSON.parse(
  fs.readFileSync(path.join(repoRoot, "assets/data/vfx_recipes.json"), "utf8"),
) as VfxRecipesBundle;

const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { applyStageAndForegroundShaders } = await import("../src/render/fight/fight_scene_stage.js");
const { PORTRAIT_CARD_W } = await import("../src/render/fight/fighter_visual.js");
const { VFX_AURA_COLUMN_FRAG } = await import("../src/render/fight/shaders/fields.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const {
  PerspectiveCamera,
  RGBAFormat,
  Scene,
  UnsignedByteType,
  Vector2,
  WebGLRenderer: WebGLRendererCtor,
} = await import("three");

function makeFightRow(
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

function makeFightPlayback(rows: LogRowDto[], overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  return {
    fight_id: "w18-7b-fight",
    seed: "18",
    win_code: "B",
    ending: 0,
    duration_ms: 4000,
    side_a: {
      side: "A", person_id: "p_a", name: "Cultivator A", realm_index: 2, portrait_path: null,
      element: "metal", hp_max: 1000, qi_max: 120, hp_end: 0, qi_end: 40,
      dealt: 120, healed: 0, ward_paid: 0, down: true, fled: false,
    },
    side_b: {
      side: "B", person_id: "p_b", name: "Cultivator B", realm_index: 2, portrait_path: null,
      element: "fire", hp_max: 1000, qi_max: 120, hp_end: 820, qi_end: 60,
      dealt: 701, healed: 0, ward_paid: 0, down: false, fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
    ...overrides,
  };
}

describe("RC18-7B-01: Behind-portrait daoArray/aura seams & ±0.64 chest-anchored wards", () => {
  it("tracks live displaced sideAPos/sideBPos at ±0.64 * PORTRAIT_CARD_W, shifts daoArray clear of Portrait B, and constrains auraA/auraB width", () => {
    const pb = makeFightPlayback([
      makeFightRow({ index: 0, t_ms: 0, kind: "effect", side: "A", other: null, name: "ward_raise:standing:0", values: [120, -1, 0, 120, 1] }),
      makeFightRow({ index: 1, t_ms: 0, kind: "effect", side: "B", other: null, name: "ward_raise:standing:0", values: [120, -1, 0, 120, 1] }),
      makeFightRow({ index: 2, t_ms: 100, kind: "art", side: "B", other: "A", name: "flame_slash", vfx_recipe_key: "single_slash" }),
    ]);
    const frame = evalFightFrame(pb, vfxRecipes, 220, { reducedMotion: false });
    assert.equal(frame.daoArray.active, true);
    assert.equal(frame.activeSide, "B");
    assert.equal(frame.sideAWard.active, true);
    assert.equal(frame.sideBWard.active, true);

    const scope = new ResourceScope();
    try {
      const bank = createFightMeshBank(scope, new Scene());
      const px = scope.createDataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType);
      const sideAPos = { x: -5.3, y: 0.02 };
      const sideBPos = { x: 4.8, y: 0.02 };
      applyStageAndForegroundShaders({
        bank,
        f: frame,
        sideAPos,
        sideBPos,
        cardScale: 1.0,
        cardFramePx: new Vector2(240, 320),
        elapsedSeconds: 0.5,
        reducedMotion: false,
        colorblind: false,
        koActive: false,
        ensureTex: () => px,
        aspectOf: () => 1,
        sizeOf: () => [64, 64],
      });

      const wardA = bank.meshes.get("wardA");
      const wardB = bank.meshes.get("wardB");
      const daoMesh = bank.meshes.get("dao");
      const auraA = bank.meshes.get("auraA");
      const auraB = bank.meshes.get("auraB");
      const auraAMat = bank.mats.get("auraA");
      assert.ok(wardA !== undefined && wardB !== undefined && daoMesh !== undefined && auraA !== undefined && auraB !== undefined);

      // Wards offset to v1's ±0.64 * PORTRAIT_CARD_W tracking live displaced anchors.
      assert.ok(Math.abs(wardA.position.x - (sideAPos.x + PORTRAIT_CARD_W * 0.64)) < 1e-6);
      assert.ok(Math.abs(wardB.position.x - (sideBPos.x - PORTRAIT_CARD_W * 0.64)) < 1e-6);
      assert.ok(Math.abs(wardA.position.y - sideAPos.y) < 1e-6);
      assert.ok(Math.abs(wardB.position.y - sideBPos.y) < 1e-6);
      assert.equal(wardA.renderOrder, 9);
      assert.equal(wardB.renderOrder, 9);
      assert.ok(Math.abs(wardA.scale.y - 4.55) < 1e-6);
      assert.ok(Math.abs(wardB.scale.y - 4.55) < 1e-6);

      // Active Side B daoArray shifts inward clear of Portrait B's left border and caps scale <= 3.4.
      assert.equal(daoMesh.visible, true);
      assert.ok(
        daoMesh.position.x <= sideBPos.x - PORTRAIT_CARD_W * 0.5,
        `daoMesh.x=${daoMesh.position.x} must sit inward of Portrait B border (${sideBPos.x - PORTRAIT_CARD_W * 0.5})`,
      );
      assert.ok(daoMesh.position.x >= -3.2 && daoMesh.position.x <= 3.2, `daoMesh.x=${daoMesh.position.x} must stay clamped in [-3.2, 3.2]`);
      assert.ok(daoMesh.scale.x <= 3.4 + 1e-6, `daoMesh.scale.x=${daoMesh.scale.x} exceeds 3.4`);

      // Aura meshes constrained inside portrait width (<= 2.95) and idle mode-4 opacity attenuated.
      assert.ok(auraA.scale.x <= 2.95, `auraA.scale.x=${auraA.scale.x} exceeds 2.95`);
      assert.ok(auraB.scale.x <= 2.95, `auraB.scale.x=${auraB.scale.x} exceeds 2.95`);
      assert.ok(Math.abs(auraA.scale.y - 4.35) < 1e-6);
      assert.ok(Math.abs(auraB.scale.y - 4.35) < 1e-6);
      assert.ok(Number(auraAMat?.uniforms["uOpacity"]?.value) <= 0.30, "idle mode-4 aura opacity must be attenuated");

      // Side A cast shifts daoArray inward clear of Portrait A's right border.
      const pbA = makeFightPlayback([
        makeFightRow({ index: 0, t_ms: 100, kind: "art", side: "A", other: "B", name: "metal_cut", vfx_recipe_key: "single_slash" }),
      ]);
      const frameA = evalFightFrame(pbA, vfxRecipes, 220, { reducedMotion: false, sideAX: -6.2, sideBX: 6.2 });
      applyStageAndForegroundShaders({
        bank,
        f: frameA,
        sideAPos,
        sideBPos,
        cardScale: 1.0,
        cardFramePx: new Vector2(240, 320),
        elapsedSeconds: 0.5,
        reducedMotion: false,
        colorblind: false,
        koActive: false,
        ensureTex: () => px,
        aspectOf: () => 1,
        sizeOf: () => [64, 64],
      });
      assert.ok(
        daoMesh.position.x >= sideAPos.x + PORTRAIT_CARD_W * 0.5,
        `Side A daoMesh.x=${daoMesh.position.x} must sit inward of Portrait A border (${sideAPos.x + PORTRAIT_CARD_W * 0.5})`,
      );
      assert.ok(daoMesh.position.x >= -3.2 && daoMesh.position.x <= 3.2);
    } finally {
      scope.dispose();
    }
  });

  it("disables idle auraA/auraB at Ward 0 and enables aura strictly while acting or carrying a live status", () => {
    // Pure idle frame (Ward 0, no actions, no statuses): both auras inactive.
    const idlePb = makeFightPlayback([], {
      side_a: {
        side: "A", person_id: "p_a", name: "A", realm_index: 1, portrait_path: null,
        element: "metal", hp_max: 200, qi_max: 100, hp_end: 200, qi_end: 100,
        dealt: 0, healed: 0, ward_paid: 0, down: false, fled: false,
      },
      side_b: {
        side: "B", person_id: "p_b", name: "B", realm_index: 1, portrait_path: null,
        element: "fire", hp_max: 200, qi_max: 100, hp_end: 200, qi_end: 100,
        dealt: 0, healed: 0, ward_paid: 0, down: false, fled: false,
      },
    });
    const idleFrame = evalFightFrame(idlePb, vfxRecipes, 0, { reducedMotion: false });
    assert.equal(idleFrame.sideAWard.active, false);
    assert.equal(idleFrame.sideBWard.active, false);
    assert.equal(idleFrame.auraA.active, false);
    assert.equal(idleFrame.auraB.active, false);

    // Side A acting with Ward 0 and no statuses on Side B -> only auraA active.
    const actPb = makeFightPlayback([
      makeFightRow({ index: 0, t_ms: 100, kind: "art", side: "A", other: "B", name: "sword_art", vfx_recipe_key: "single_slash" }),
    ]);
    const actFrame = evalFightFrame(actPb, vfxRecipes, 200, { reducedMotion: false });
    assert.equal(actFrame.auraA.active, true);
    assert.equal(actFrame.auraB.active, false);

    // Active status on Side B while Side A casts -> auraB activates in subtle mode 4.
    const statusPb = makeFightPlayback([
      makeFightRow({ index: 0, t_ms: 50, kind: "status", side: "A", other: "B", name: "burn", values: [1, 3000] }),
      makeFightRow({ index: 1, t_ms: 100, kind: "art", side: "A", other: "B", name: "sword_art", vfx_recipe_key: "single_slash" }),
    ]);
    const statusFrame = evalFightFrame(statusPb, vfxRecipes, 200, { reducedMotion: false });
    assert.equal(statusFrame.auraA.active, true);
    assert.equal(statusFrame.auraB.active, true);
    assert.equal(statusFrame.auraB.mode, 4);
  });

  it("wires live anchor('chest') in fight_scene.ts (<= 600 LOC) and softens quadGuard horizontal feather in shaders/fields.ts", () => {
    const fightSceneSrc = fs.readFileSync(path.join(webSrc, "render/fight/fight_scene.ts"), "utf8");
    const loc = fightSceneSrc.split("\n").length;
    assert.ok(loc <= 600, `fight_scene.ts LOC=${loc} exceeded 600 hard cap`);
    assert.match(fightSceneSrc, /sideAPos:\s*this\.sideA\?\.anchor\("chest"\)\s*\?\?\s*sideAPos/);
    assert.match(fightSceneSrc, /sideBPos:\s*this\.sideB\?\.anchor\("chest"\)\s*\?\?\s*sideBPos/);

    const qgMatch = VFX_AURA_COLUMN_FRAG.match(
      /quadGuard\s*=\s*smoothstep\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*vUv\.x\s*\)\s*\*\s*\(\s*1\.0\s*-\s*smoothstep\(\s*([0-9.]+)\s*,\s*([0-9.]+)\s*,\s*vUv\.x\s*\)\s*\)/,
    );
    assert.ok(qgMatch !== null, "expected horizontal quadGuard smoothstep in VFX_AURA_COLUMN_FRAG");
    const loInner = Number(qgMatch[2]);
    const hiInner = Number(qgMatch[3]);
    assert.ok(loInner >= 0.24, `quadGuard inner lower smoothstep ${loInner} must be >= 0.24`);
    assert.ok(hiInner <= 0.76, `quadGuard inner upper smoothstep ${hiInner} must be <= 0.76`);

    // Live FightScene mount + lunge/recoil verification: anchor("chest") shifts from static flankOffsetX.
    const g = globalThis as { document?: unknown; Image?: unknown };
    const origDoc = g.document;
    const origImg = g.Image;
    g.document = { createElement: () => ({ width: 256, height: 340, getContext: () => null }) };
    g.Image = class {
      onerror: (() => void) | null = null;
      set src(_v: string) { queueMicrotask(() => this.onerror?.()); }
    };

    const scope = new ResourceScope();
    const scene = new FightScene();
    try {
      const threeScene = new Scene();
      const camera = new PerspectiveCamera(42, 16 / 9, 0.1, 100);
      scene.mount(scope, threeScene, camera);
      const fakeRenderer: WebGLRenderer = Object.assign(
        Object.create(WebGLRendererCtor.prototype) as WebGLRenderer,
        {
          domElement: { addEventListener() {}, removeEventListener() {} },
          getSize(target: ThreeVector2) {
            target.set(1920, 1080);
            return target;
          },
          render() {},
        },
      );
      scene.frame(fakeRenderer, threeScene, camera);
      const pb = makeFightPlayback([
        makeFightRow({ index: 0, t_ms: 0, kind: "effect", side: "A", other: null, name: "ward_raise:standing:0", values: [120, -1, 0, 120, 1] }),
        makeFightRow({ index: 1, t_ms: 100, kind: "hit", side: "A", other: "B", name: "strike", values: [50, 50, 1000, 100, 950, 100] }),
      ]);
      scene.setPlayback(pb, vfxRecipes);
      scene.setTimeMs(220);
      const [visA] = scene.getFighterVisuals();
      assert.ok(visA !== null);
      const chestA = visA.anchor("chest");
      const layout = scene.getLayoutParams();
      assert.ok(Math.abs(chestA.x - layout.sideAX) > 0.1, "lunging Side A chest anchor must displace from static sideAX");
    } finally {
      scene.dispose();
      scope.dispose();
      if (origDoc === undefined) delete g.document; else g.document = origDoc;
      if (origImg === undefined) delete g.Image; else g.Image = origImg;
    }
  });
});

describe("RC18-7B-02 (IC-W18-M4-INT-01): Fight Arena floating damage & KO! anchored above portrait tops", () => {
  it("projects 701 hit and KO! on Side A at 1920x1080 cleanly above portrait mid-height (screenY01 < 0.34) and inward of Portrait A border (screenX01 > 0.17)", () => {
    const pb = makeFightPlayback([
      makeFightRow({
        index: 5,
        t_ms: 800,
        kind: "hit",
        side: "B",
        other: "A",
        name: "crimson_strike",
        values: [701, 701, 1000, 80, 0, 40, 0, 0, 0, 0],
      }),
      makeFightRow({
        index: 6,
        t_ms: 820,
        kind: "down",
        side: "A",
        other: "B",
        name: "down",
        values: [0, 0, 0, 40, 1000, 80, 0, 0, 0, 0],
      }),
    ]);

    const frame = evalFightFrame(pb, vfxRecipes, 900, {
      reducedMotion: false,
      sideAX: -6.2,
      sideBX: 6.2,
      sideAY: 0.02,
      sideBY: 0.02,
      visibleHalfX: 8.4,
      visibleHalfY: 4.725,
    });

    const dmg = frame.floatingNumbers.find((n) => n.text === "701");
    const ko = frame.floatingNumbers.find((n) => n.text === "KO!");
    assert.ok(dmg !== undefined, "expected 701 damage floating popup");
    assert.ok(ko !== undefined, "expected KO! floating popup");

    assert.ok(dmg.screenY01 < 0.34, `701 screenY01=${dmg.screenY01} must sit cleanly above portrait mid-height (< 0.34)`);
    assert.ok(ko.screenY01 < 0.34, `KO! screenY01=${ko.screenY01} must sit cleanly above portrait mid-height (< 0.34)`);
    assert.ok(ko.screenY01 < dmg.screenY01, `KO! (${ko.screenY01}) should float above regular hit (${dmg.screenY01})`);
    assert.ok(dmg.screenX01 > 0.17, `701 screenX01=${dmg.screenX01} must clear Portrait A outer border (> 0.17)`);
    assert.ok(ko.screenX01 > 0.17, `KO! screenX01=${ko.screenX01} must clear Portrait A outer border (> 0.17)`);
  });

  it("keeps all 5 jitterX slots on both Side A and Side B clear of portrait borders across 1080p and default baseY", () => {
    const rows: LogRowDto[] = [];
    for (let i = 0; i < 5; i += 1) {
      rows.push(
        makeFightRow({
          index: i,
          t_ms: 100 + i * 20,
          kind: "hit",
          side: "B",
          other: "A",
          name: `hit_a_${i}`,
          values: [100 + i, 100 + i, 900, 80, 900, 80],
        }),
      );
      rows.push(
        makeFightRow({
          index: i + 5,
          t_ms: 100 + i * 20,
          kind: "hit",
          side: "A",
          other: "B",
          name: `hit_b_${i}`,
          values: [200 + i, 200 + i, 900, 80, 900, 80],
        }),
      );
    }
    const pb = makeFightPlayback(rows);
    for (const sideY of [0.02, -0.15] as const) {
      const frame = evalFightFrame(pb, vfxRecipes, 200, {
        reducedMotion: false,
        sideAX: -6.2,
        sideBX: 6.2,
        sideAY: sideY,
        sideBY: sideY,
        visibleHalfX: 8.4,
        visibleHalfY: 4.725,
      });
      const sideANums = frame.floatingNumbers.filter((n) => n.side === "A");
      const sideBNums = frame.floatingNumbers.filter((n) => n.side === "B");
      assert.equal(sideANums.length, 5);
      assert.equal(sideBNums.length, 5);
      for (const n of sideANums) {
        assert.ok(n.screenY01 < 0.34, `Side A id=${n.id} sideY=${sideY}: screenY01=${n.screenY01} >= 0.34`);
        assert.ok(n.screenX01 > 0.17, `Side A id=${n.id} sideY=${sideY}: screenX01=${n.screenX01} <= 0.17`);
      }
      for (const n of sideBNums) {
        assert.ok(n.screenY01 < 0.34, `Side B id=${n.id} sideY=${sideY}: screenY01=${n.screenY01} >= 0.34`);
        assert.ok(n.screenX01 < 0.83, `Side B id=${n.id} sideY=${sideY}: screenX01=${n.screenX01} >= 0.83`);
      }
    }
  });
});
