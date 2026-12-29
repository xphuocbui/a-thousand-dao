/**
 * Fight visual craft regressions: boss fit, premultiplied caps, 3 ward shells, status auras, whole-duel
 * style, qi projection, and the strobe / subdued flash split
 * (`RC24-032`, `RC24-033`, `RC-098`, `RC24-091`, `RC-099`, `RC-100`).
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if ((specifier.startsWith("./") || specifier.startsWith("../")) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const candidate = path.resolve(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(candidate)) return nextResolve(specifier.slice(0, -3) + ".ts", context);
    }
    return nextResolve(specifier, context);
  },
});

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import { DataTexture, Mesh, PerspectiveCamera, Scene, ShaderMaterial, Vector4 } from "three";
import type { WebGLHost } from "../src/render/webgl_host.js";
import type { StatusAuraState } from "../src/render/fight/persistent_layer.js";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../..");
const readJson = (rel: string): unknown => JSON.parse(fs.readFileSync(path.join(repoRoot, rel), "utf8"));
const manifest = readJson("assets/fighters/fighters.json");
const recipes = readJson("assets/data/vfx_recipes.json") as VfxRecipesBundle;

const { ResourceScope } = await import("../src/render/resource_scope.js");
const { FighterRegistry } = await import("../src/render/fight/living/fighter_registry.js");
const { BossFighterVisual } = await import("../src/render/fight/living/boss_fighter_visual.js");
const { LivingStageController } = await import("../src/render/fight/living/living_stage_controller.js");
const { LivingFighterVisual } = await import("../src/render/fight/living/living_fighter_visual.js");
const { computeStageWorldMetrics, extractBodyStatusStrengths } = await import("../src/render/fight/living/living_stage_helpers.js");
const { WardShellFx, WARD_LOW_HP_THRESHOLD, WARD_SHATTER_LIFETIME } = await import("../src/render/fight/living/ward_shell_fx.js");
const { buildWardShellConfigs, scanWardShellsForSide, wardRippleGain } = await import("../src/render/fight/living/ward_shell_sync.js");
const { LIVING_WARD_SHELL_FRAG, LIVING_SHARDS_FRAG, LIVING_REALM_PRESENCE_FRAG, LIVING_PIECE_FRAG } = await import("../src/render/fight/living/shaders/living_fx_shaders.js");
const { VFX_WARD_MANDALA_FRAG } = await import("../src/render/fight/shaders/backdrop_and_ui.js");
const { CombatRowTracker } = await import("../src/audio/combat_row_state.js");
const { PortraitCardVisual } = await import("../src/render/fight/fighter_visual.js");
const { SUBDUED_WARD_RIPPLE_MAX, WARD_CRACK_HP_RATIO, wardCrackStrength } = await import("../src/render/fight/fight_constants.js");
const { classifyBodyStatus } = await import("../src/render/fight/persistent_layer.js");
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { applyStatusAurasAndCompanion } = await import("../src/render/fight/fight_scene_layers.js");
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { scanFightTimeline } = await import("../src/render/fight/vfx_timeline_scan.js");
const { SUBDUED_INK_IMPACT_MAX_OPACITY, subdueDeniedFlipbook } = await import("../src/render/fight/vfx_flipbook_eval.js");
const { NON_COMBAT_FX_SPECS } = await import("../src/render/fx/non_combat_catalog.js");

const registry = new FighterRegistry();
registry.loadFromObject(manifest);

const viewport = (stageW: number, stageH: number) => {
  const visibleHalfY = 3.7;
  return { stageW, stageH, visibleHalfY, visibleHalfX: (visibleHalfY * stageW) / stageH, cameraDist: 9, flankOffsetX: 4.65, sideBaseY: 0.02, cardScale: 1 };
};

const row = (index: number, t_ms: number, kind: string, side: "A" | "B", other: "A" | "B" | null, name: string, values: number[]): LogRowDto =>
  ({ index, t_ms, kind, side, other, name, hit_kind: "elem", values, vfx_recipe_key: null, sfx_cue_key: null });
/** B hits A for `soaked` shield HP. */
const wardHit = (index: number, t: number, soaked: number, drained = 0) =>
  row(index, t, "hit", "B", "A", "strike", [soaked, 0, 200, 100, 200, 100, 0, soaked, 0, drained]);

function playback(rows: LogRowDto[], a: Record<string, unknown> = {}, b: Record<string, unknown> = {}): FightPlaybackView {
  const side = (s: "A" | "B", id: string) => ({
    side: s, person_id: id, name: id, realm_index: 3, portrait_path: null, element: "fire", hp_max: 200, qi_max: 100,
    hp_end: 100, qi_end: 50, dealt: 0, healed: 0, ward_paid: 0, down: false, fled: false,
  });
  return {
    fight_id: "craft", seed: "1", win_code: "A", ending: 0, duration_ms: 8000,
    side_a: { ...side("A", "lang_hong_tieu"), ...a }, side_b: { ...side("B", "so_ngoc_ho"), ...b },
    log_rows: rows, autopsy: [], missed_casts: [], vfx_recipe_keys: [], sfx_cue_keys: [],
  } as FightPlaybackView;
}

function mountDuel(pb: FightPlaybackView, style = "style_c", tMs = 0) {
  const ctrl = new LivingStageController();
  ctrl.setRegistry(registry);
  ctrl.setStyle(style);
  ctrl.mount(new Scene());
  ctrl.updateViewport(viewport(1920, 443));
  ctrl.setPlayback(pb, recipes);
  ctrl.syncFrame(evalFightFrame(pb, recipes, tMs, { reducedMotion: false }));
  return ctrl;
}

/** Runs `body` with a stub `Image` that fails every URL containing `failing` and loads the rest. */
async function withStubImages(failing: string, body: () => Promise<void>): Promise<void> {
  const g = globalThis as { Image?: unknown; document?: unknown };
  const orig = { Image: g.Image, document: g.document };
  g.document = { createElement: () => ({ width: 1, height: 1, getContext: () => null }) };
  g.Image = class {
    naturalWidth = 8; naturalHeight = 8; onload: (() => void) | null = null; onerror: (() => void) | null = null;
    set src(v: string) { queueMicrotask(() => (v.includes(failing) ? this.onerror?.() : this.onload?.())); }
  };
  try {
    await body();
  } finally {
    if (orig.Image === undefined) delete g.Image; else g.Image = orig.Image;
    if (orig.document === undefined) delete g.document; else g.document = orig.document;
  }
}

const srgbToLinear = (c: number) => (c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4);

describe("Boss fit (RC24-032)", () => {
  it("fits every boss under the stage top, feet on the ground line, still taller than a cultivator", () => {
    for (const [w, h] of [[1920, 443], [1280, 300], [1920, 250]] as const) {
      const m = computeStageWorldMetrics(viewport(w, h));
      for (const key of [...registry.listBossKeys("tribulation"), ...registry.listBossKeys("beast")]) {
        const entry = registry.getBossEntry(key)!;
        const boss = new BossFighterVisual({ entry, side: "B" });
        boss.setStageMetrics({ footX: m.footXB, groundY: m.groundY, topY: m.topY, stageScale: m.stageScale, worldPerPx: m.worldPerPx });
        const rect = boss.bodyWorldRect();
        assert.ok(rect.top <= m.topY, `${key} overflows the ${w}x${h} stage by ${((rect.top - m.topY) / m.worldPerPx).toFixed(0)} px`);
        assert.ok(Math.abs(rect.width / rect.height - entry.w / entry.h) < 1e-6, "aspect ratio kept");
        const groundRow = (rect.top - m.groundY) / rect.height;
        assert.ok(Math.abs(groundRow - 0.72) < 1e-6, "the row where the shader fades the feet out stands on the ground");
        assert.ok(boss.getTallPx() >= registry.getDesignHeight("painted") * m.stageScale * 1.2, `${key} must tower over a cultivator`);
        boss.dispose();
      }
    }
  });
});

describe("Shader caps & crack flicker (RC24-033)", () => {
  it("caps premultiplied rgb to alpha in every non-additive living FX shader", () => {
    for (const [name, src] of [["ward", LIVING_WARD_SHELL_FRAG], ["shards", LIVING_SHARDS_FRAG], ["realm", LIVING_REALM_PRESENCE_FRAG]] as const) {
      const outputs = [...src.matchAll(/fragColor\s*=\s*(.+);/g)].map((m) => m[1]!);
      assert.ok(outputs.length > 0 && outputs.every((o) => /^vec4\(0\.0\)$/.test(o) || /^vec4\(capPremul\(.+, a\), a\)$/.test(o)), `${name}: ${outputs.join(" | ")}`);
    }
  });

  it("shimmers ward cracks below 3 Hz and masks them off the face", () => {
    const crackLine = LIVING_WARD_SHELL_FRAG.split("\n").find((l) => l.includes("* cr *"))!;
    const omega = Number(/uTime \* ([0-9.]+)/.exec(crackLine)![1]);
    assert.ok(omega / (2 * Math.PI) < 3, `${(omega / (2 * Math.PI)).toFixed(2)} Hz`);
    assert.match(LIVING_WARD_SHELL_FRAG, /cr \*= [^;]*faceMask/);
  });

  it("centres the crack mask on the live head socket at every shell size", () => {
    const ctrl = mountDuel(playback([
      row(0, 100, "effect", "A", null, "ward_raise:standing:0", [50, -1, 0, 50, 1]),
      row(1, 200, "tal_ward", "A", null, "tal_kim_quang_phu", [50, -1]),
    ]), "style_c", 1000);
    const wpp = computeStageWorldMetrics(viewport(1920, 443)).worldPerPx;
    const headY = (ctrl.getSocketWorld("A", "ground").y - ctrl.getSocketWorld("A", "head").y) / wpp;
    for (const shell of [0, 1]) {
      const mesh = ctrl.getWardFx("A")!.group.children[shell * 3 + 1];
      assert.ok(mesh instanceof Mesh && mesh.material instanceof ShaderMaterial);
      const face = mesh.material.uniforms["uFace"]!.value as Vector4;
      const px = mesh.material.uniforms["uPx"]!.value as { y: number };
      // Shell space runs from the shell top (0) to its foot (1); the foot sits 0.045 body heights below ground.
      const faceYPx = (face.y - 1) * px.y + 0.045 * 290;
      assert.ok(Math.abs(faceYPx - headY) < 0.5, `shell ${shell}: ${faceYPx.toFixed(1)} vs ${headY.toFixed(1)}`);
      assert.ok(face.z > 0.05 && face.w > 0.03);
    }
    ctrl.dispose();
  });

  it("cracks the mandala and the living shell at the same 0.35 threshold and strength", () => {
    assert.equal(WARD_CRACK_HP_RATIO, 0.35);
    assert.equal(WARD_LOW_HP_THRESHOLD, WARD_CRACK_HP_RATIO);
    const scope = new ResourceScope();
    const fx = new WardShellFx(scope);
    for (const [left, cracked] of [[40, false], [35, true], [10, true]] as const) {
      const pb = playback([row(0, 0, "effect", "A", null, "ward_raise:standing:0", [100, -1, 0, 100, 1]), wardHit(1, 500, 100 - left)]);
      const mandala = evalFightFrame(pb, recipes, 3000, { reducedMotion: false }).sideAWard.crackLevel;
      fx.setSingleWard("porcelain", left / 100);
      fx.setTime(3, 3);
      const low = fx.getShellState(0)!.low;
      assert.equal(mandala > 0, cracked, `mandala at ${left}%`);
      assert.ok(Math.abs(mandala - low) < 1e-9 && Math.abs(low - wardCrackStrength(left / 100)) < 1e-9);
    }
    scope.dispose();
  });
});

describe("Three ward shells (RC-099)", () => {
  const rows = [
    row(0, 100, "effect", "A", null, "ward_raise:standing:0", [50, -1, 0, 50, 1]),
    row(1, 200, "effect", "A", null, "ward_raise:sh:1", [40, -1, 1, 40, 1]),
    row(2, 300, "tal_ward", "A", null, "tal_kim_quang_phu", [30, 5000]),
    wardHit(3, 1000, 20),
    wardHit(4, 2000, 40), // breaks standing (30 left), takes 10 from sh:1
    wardHit(5, 2500, 0, 15), // Drain ward: qi only
  ];

  it("tracks each bar on its own slot with its own raise, hit, break and expiry", () => {
    const at = (t: number) => scanWardShellsForSide(playback(rows), "A", t);
    assert.deepEqual(at(400).map((s) => s?.raisedAt), [0.1, 0.2, 0.3]);
    assert.deepEqual(at(1100).map((s) => s?.struckAt), [1, -1, -1]);
    assert.ok(Math.abs(at(1100)[0]!.hpRatio - 0.6) < 1e-9);
    assert.equal(at(2100)[0]!.brokenAt, 2);
    assert.ok(Math.abs(at(2100)[1]!.hpRatio - 0.75) < 1e-9);
    assert.deepEqual(at(2600).slice(1).map((s) => s!.struckAt), [2, 2.5], "a qi-only absorb ripples the outermost shell");
    assert.deepEqual(at(5200).map((s) => s === null), [true, false, true], "shards end; the timed talisman expires without breaking");
    assert.deepEqual(scanWardShellsForSide(playback(rows), "B", 2600), [null, null, null]);
    const afterExpiry = scanWardShellsForSide(playback([...rows, wardHit(6, 5500, 5)]), "A", 5600);
    assert.equal(afterExpiry[2], null, "a hit after expiry must not shatter the expired talisman");
    assert.equal(afterExpiry[1]!.struckAt, 5.5);
  });

  it("caps at 3 shells, reuses the inner slot, and holds a break until the visible impact beat", () => {
    const four = [0, 1, 2, 3].map((i) => row(i, 100 * (i + 1), "effect", "A", null, `ward_raise:sh:${i}`, [50, -1, i, 50, 1]));
    assert.equal(scanWardShellsForSide(playback(four), "A", 900).filter((s) => s !== null).length, 3);
    const reraise = [rows[0]!, wardHit(1, 1000, 50), row(2, 1500, "effect", "A", null, "ward_raise:standing:0", [50, -1, 0, 50, 1])];
    assert.equal(scanWardShellsForSide(playback(reraise), "A", 1600)[0]!.brokenAt, -1);
    const delayed = scanWardShellsForSide(playback(reraise), "A", 1100, () => 300)[0]!;
    assert.equal(delayed.brokenAt, 1.3);
    assert.equal(delayed.hpRatio, 1, "still whole while the blow travels");
  });

  it("lets a shatter play out before a waiting 4th ward takes the slot, even with no later row", () => {
    const four = [0, 1, 2, 3].map((i) => row(i, 100 * (i + 1), "effect", "A", null, `ward_raise:sh:${i}`, [50, -1, i, 50, 1]));
    const pb = playback([...four, wardHit(4, 1000, 50), wardHit(5, 1200, 5)]);
    const freeMs = 1000 + WARD_SHATTER_LIFETIME * 1000;
    for (const t of [1000, 1200, freeMs - 20]) assert.equal(scanWardShellsForSide(pb, "A", t)[0]!.brokenAt, 1, `shards still fly at ${t} ms`);
    const next = scanWardShellsForSide(pb, "A", freeMs + 100)[0]!;
    assert.equal(next.brokenAt, -1);
    assert.ok(Math.abs(next.raisedAt - freeMs / 1000) < 1e-9, "the 4th ward rises when the shards are gone");
    assert.equal(scanWardShellsForSide(pb, "A", freeMs + 100).filter((s) => s !== null).length, 3);
  });

  it("shows a talisman re-cast for the same amount after an explicit break, and breaks on the impact beat", () => {
    const tal = (i: number, t: number) => row(i, t, "tal_ward", "A", null, "tal_kim_quang_phu", [50, -1]);
    const rows2 = [tal(0, 100), row(1, 1000, "ward_break", "B", "A", "ward_break", []), tal(2, 1500)];
    const broken = scanWardShellsForSide(playback(rows2), "A", 1400, () => 200)[0]!;
    assert.equal(broken.brokenAt, 1.2);
    const recast = scanWardShellsForSide(playback(rows2), "A", 1600)[0];
    assert.ok(recast !== null && recast !== undefined, "the re-cast ward is on screen");
    assert.deepEqual([recast.brokenAt, recast.raisedAt, recast.hpRatio], [-1, 1.5, 1]);
  });

  it("reads unsorted log rows the same as sorted ones", () => {
    const shuffled = [rows[4]!, rows[0]!, rows[5]!, rows[2]!, rows[1]!, rows[3]!];
    for (const t of [400, 1100, 2100, 2600]) {
      assert.deepEqual(scanWardShellsForSide(playback(shuffled), "A", t), scanWardShellsForSide(playback(rows), "A", t), `${t} ms`);
    }
  });

  it("strikes the shell at the same time as the card mandala, with and without a recipe key", () => {
    const keyed = Object.entries(recipes.arts).find(([, r]) => r.beats.some((b) => b.kind === "impact" && b.delay_ms > 0))![0];
    for (const key of [null, keyed]) {
      for (const soaked of [20, 50]) {
        const pb = playback([rows[0]!, { ...wardHit(1, 1000, soaked), name: keyed, vfx_recipe_key: key }]);
        const scanned = scanFightTimeline(pb, recipes, 5000, { x: 0, y: 0 }, { x: 0, y: 0 }, 6.6, 3.7, false);
        const times = scanned.candidateFlashMs;
        const shell = buildWardShellConfigs({
          playback: pb, recipes, side: "A", combatT: 1.5, ward: evalFightFrame(pb, recipes, 1500, { reducedMotion: false }).sideAWard,
          isTribulation: false, element: "fire", styleHint: null,
        })[0]!;
        const at = Math.round((soaked === 50 ? shell.brokenAt! : shell.struckAt!) * 1000);
        assert.ok(times.includes(at), `${key} soaked ${soaked}: shell at ${at}, flash candidates ${times.join()}`);
        if (key === null && soaked === 20) assert.equal(at, 1000);
      }
    }
  });

  it("holds the mandala cracks fully open while it shatters", () => {
    const pb = playback([rows[0]!, wardHit(1, 1000, 50)]);
    const scan = (t: number) => scanFightTimeline(pb, null, t, { x: 0, y: 0 }, { x: 0, y: 0 }, 6.6, 3.7, false).wardA;
    assert.ok(scan(1100).shatterProgress > 0);
    assert.equal(scan(1100).crackLevel, 1);
    assert.equal(scan(1700).crackLevel, 0, "nothing left once the shards are gone");
  });

  it("does not rescan the log while the clock stands still", () => {
    const pb = playback(rows);
    const ctrl = mountDuel(pb, "style_c", 1500);
    const frame = evalFightFrame(pb, recipes, 1500, { reducedMotion: false });
    let scans = 0;
    const orig = CombatRowTracker.prototype.reset;
    CombatRowTracker.prototype.reset = function (p) { scans += 1; orig.call(this, p); };
    try {
      for (let i = 0; i < 5; i += 1) ctrl.syncFrame(frame);
      assert.equal(scans, 0, "paused ticks reuse the last scan");
      ctrl.syncFrame({ ...frame, tMs: 1520 });
      assert.ok(scans > 0, "a new time scans again");
    } finally {
      CombatRowTracker.prototype.reset = orig;
    }
    assert.equal(ctrl.getWardFx("A")!.getActiveShellCount(), 3);
    ctrl.setStyle("chibi");
    assert.equal(ctrl.getWardFx("A")!.getActiveShellCount(), 3, "a rebuilt fighter gets its wards again at the same time");
    ctrl.dispose();
  });

  it("keeps the crown of every nested shell inside the stage, on fighters and bosses", () => {
    const boss = { boss_id: registry.listBossKeys("tribulation")[0]!, is_tribulation: true };
    const bossRows = rows.map((r) => ({ ...r, side: r.side === "A" ? "B" : "A", other: r.other === null ? null : "B" }) as LogRowDto);
    for (const [pb, side] of [[playback(rows), "A"], [playback(bossRows, {}, boss), "B"]] as const) {
      const ctrl = mountDuel(pb, "style_c", 900);
      const m = computeStageWorldMetrics(viewport(1920, 443));
      const hPx = (ctrl.getWardFx(side)!.getActiveShellCount() === 3) ? (m.topY - m.groundY) / m.worldPerPx : 0;
      assert.ok(hPx > 0, "3 shells up");
      let prev = 0;
      for (const shell of [0, 1, 2]) {
        const mesh = ctrl.getWardFx(side)!.group.children[shell * 3 + 1] as Mesh<never, ShaderMaterial>;
        const domePx = (mesh.material.uniforms["uPx"]!.value as { y: number }).y;
        assert.ok(domePx * 1.09 - 0.045 * 290 * (side === "A" ? 1 : 1.5) <= hPx, `${side} shell ${shell}: ${domePx.toFixed(0)} px in ${hPx.toFixed(0)}`);
        assert.ok(domePx > prev, "outer shells stay outside inner ones");
        prev = domePx;
      }
      ctrl.dispose();
    }
  });

  it("draws all 3 shells on the living fighter", () => {
    const ctrl = mountDuel(playback(rows), "style_c", 1500);
    const fx = ctrl.getWardFx("A")!;
    assert.equal(fx.getActiveShellCount(), 3);
    assert.ok([0, 1, 2].every((i) => fx.getShellState(i)!.shellVisible));
    assert.equal(ctrl.getWardFx("B")!.getActiveShellCount(), 0);
    ctrl.dispose();
  });
});

describe("Status auras & boss layering (RC-099)", () => {
  const status = (key: string, tex: string): StatusAuraState => ({ side: "A", key, textureUrl: `/assets/vfx/status_auras/${tex}.webp`, intensity: 0.8 });
  const all = [
    status("burning", "aura_burn"), status("frost", "aura_frost"), status("poison", "aura_poison"),
    status("sealed", "aura_sealed_bound"), status("curse", "aura_shadow_curse"),
    status("bleed", "aura_bleed"), status("empowered", "aura_empowered"), status("regen", "aura_regen_vitality"),
  ];

  it("splits statuses between body shader and aura sprite with no overlap and no gap", () => {
    assert.deepEqual(all.map(classifyBodyStatus), ["burn", "frost", "poison", "bound", "soul_slip", null, null, null]);
    assert.deepEqual(extractBodyStatusStrengths(all, "A"), { burn: 0.8, frost: 0.8, poison: 0.8, bound: 0.8, soul_slip: 0.8 });
    assert.deepEqual(extractBodyStatusStrengths(all.slice(5), "A"), { burn: 0, frost: 0, poison: 0, bound: 0, soul_slip: 0 });
  });

  it("keeps bleed / empowered / regen sprites on a living side even behind 5 shader statuses", () => {
    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const frame = { ...evalFightFrame(playback([]), recipes, 500, { reducedMotion: false }), statuses: all };
    const seen: string[] = [];
    const ensure = (url: string | null) => { if (url !== null) seen.push(path.basename(url, ".webp")); return new DataTexture(); };
    applyStatusAurasAndCompanion(bank, frame, ensure, { x: 0, y: 0 }, { x: 0, y: 0 }, 1, 0, false, false, { A: true, B: true });
    assert.ok(seen.length > 0 && seen.every((s) => ["aura_bleed", "aura_empowered", "aura_regen_vitality"].includes(s)), seen.join());
    assert.ok(seen.includes("aura_bleed"));
    seen.length = 0;
    applyStatusAurasAndCompanion(bank, frame, ensure, { x: 0, y: 0 }, { x: 0, y: 0 }, 1, 0, false, false, { A: false, B: false });
    assert.ok(seen.includes("aura_burn"), "portrait cards still get every sprite");
    scope.dispose();
  });

  it("mounts a boss ring only once a diagram exists, and hides the card aura behind bosses", () => {
    const pb = playback([], {}, { boss_id: registry.listBossKeys("tribulation")[0]!, is_tribulation: true });
    const ctrl = mountDuel(pb);
    assert.deepEqual(ctrl.getSideModes(), { A: "living", B: "boss" });
    assert.ok(ctrl.getRingFx("B") === null, "no diagram, no ring");
    assert.ok(ctrl.getRingFx("A") !== null);
    ctrl.setFormationDiagram("B", { nodes: [{ n: 1, pos: [0, 0] }] });
    assert.ok(ctrl.getRingFx("B") !== null);
    ctrl.dispose();
    const scene = fs.readFileSync(path.join(repoRoot, "v2/apps/web/src/render/fight/fight_scene.ts"), "utf8");
    assert.match(scene, /suppressAuraA: modes\.A !== "fallback",\s+suppressAuraB: modes\.B !== "fallback"/);
  });
});

describe("Whole-duel style & qi projection (RC-098, RC24-091)", () => {
  const duelOf = (style: string, a: Record<string, unknown> = {}, b: Record<string, unknown> = {}) => {
    const ctrl = mountDuel(playback([], a, b), style);
    const out = { style: ctrl.getDuelStyle(), ...ctrl.getSideModes() };
    ctrl.dispose();
    return out;
  };

  it("never mixes styles: both sides share the requested style, else painted, else portrait cards", () => {
    assert.deepEqual(duelOf("style_c"), { style: "painted", A: "living", B: "living" });
    assert.deepEqual(duelOf("chibi"), { style: "chibi", A: "living", B: "living" });
    assert.deepEqual(duelOf("chibi", {}, { person_id: "mac_tam_phong", name: "x" }), { style: "painted", A: "living", B: "living" });
    for (const style of ["style_c", "chibi"]) {
      assert.deepEqual(duelOf(style, {}, { person_id: "npc_1", name: "Unknown" }), { style: "portrait", A: "fallback", B: "fallback" });
    }
    const boss = { boss_id: registry.listBossKeys("tribulation")[0]!, is_tribulation: true };
    assert.deepEqual(duelOf("chibi", {}, boss), { style: "painted", A: "living", B: "boss" });
  });

  it("moves both sides to portrait cards when only one picture fails to load", async () => {
    await withStubImages("so_ngoc_ho", async () => {
      const ctrl = mountDuel(playback([]));
      const seen: string[] = [];
      ctrl.setSideModeChangeListener((m) => seen.push(`${m.A}/${m.B}`));
      const body = (ctrl.getVisual("A") as InstanceType<typeof LivingFighterVisual>).group.children.find((c) => c instanceof Mesh) as Mesh<never, ShaderMaterial>;
      const ward = ctrl.getWardFx("A")!.group.children[0] as Mesh<never, ShaderMaterial>;
      const freed: string[] = [];
      body.material.addEventListener("dispose", () => freed.push("body"));
      ward.material.addEventListener("dispose", () => freed.push("ward"));
      const posed: number[] = [];
      const origPose = PortraitCardVisual.prototype.pose;
      PortraitCardVisual.prototype.pose = function (p, t01) { posed.push(t01); origPose.call(this, p, t01); };
      try {
        await new Promise((r) => setTimeout(r, 60));
      } finally {
        PortraitCardVisual.prototype.pose = origPose;
      }
      assert.deepEqual(ctrl.getSideModes(), { A: "fallback", B: "fallback" });
      assert.equal(ctrl.getDuelStyle(), "portrait");
      assert.deepEqual(seen, ["fallback/fallback"], "one demotion, never a mixed state");
      assert.deepEqual(freed.sort(), ["body", "ward"], "the living side's GPU resources are released at once, not at unmount");
      assert.equal(posed.length, 2, "both cards take the current frame without waiting for the next tick");
      ctrl.dispose();
    });
  });

  it("gives a paused fight its card ward back when the duel demotes to portraits", async () => {
    await withStubImages("so_ngoc_ho", async () => {
      const scope = new ResourceScope();
      const scene = new FightScene();
      let renders = 0;
      scene.attachHost({ requestRender: () => { renders += 1; } } as Partial<WebGLHost> as WebGLHost);
      const root = new Scene();
      scene.mount(scope, root, new PerspectiveCamera());
      scene.setFighterRegistry(registry);
      scene.setPlayback(playback([row(0, 100, "effect", "A", null, "ward_raise:standing:0", [50, -1, 0, 50, 1])]), recipes);
      scene.setTimeMs(1000);
      const wardA = root.children.find((c) =>
        c instanceof Mesh && c.material instanceof ShaderMaterial && c.material.fragmentShader.includes(VFX_WARD_MANDALA_FRAG))!;
      assert.equal(scene.getSideModes().A, "living");
      assert.equal(wardA.visible, false, "the living shell replaces the card ward");
      renders = 0;
      await new Promise((r) => setTimeout(r, 60)); // no update() tick: the fight is paused
      assert.equal(scene.getSideModes().A, "fallback");
      assert.equal(wardA.visible, true);
      assert.ok(renders > 0);
      scene.dispose();
      scope.dispose();
    });
  });

  it("reports chibi as a partial preview roster", () => {
    assert.deepEqual(registry.getStyleCoverage("chibi"), { covered: 2, total: 51, isPreview: true });
    assert.equal(registry.getStyleCoverage("painted").isPreview, false);
  });

  it("draws the projected blade as pure additive light", () => {
    const branch = LIVING_PIECE_FRAG.slice(LIVING_PIECE_FRAG.indexOf("uProceduralBlade > 0.5"), LIVING_PIECE_FRAG.indexOf("} else {"));
    assert.match(branch, /fragColor = vec4\(min\(col, vec3\(0\.\d+\)\), 0\.0\);/);
  });
});

describe("Strobe / subdued flash split (RC-100)", () => {
  // Six fully soaked hits in 600 ms: the 4th onwards exceeds 3 flashes per second.
  const burst = playback([
    row(0, 0, "effect", "A", null, "ward_raise:standing:0", [500, -1, 0, 500, 1]),
    ...[100, 200, 300, 400, 500, 600].map((t, i) => wardHit(i + 1, t, 20)),
  ]);

  it("keeps a capped ward ripple on denied hits at 4x, full pulse on admitted ones, nothing in Calm", () => {
    const denied = evalFightFrame(burst, recipes, 620, { reducedMotion: false, playbackSpeed: 4 });
    assert.equal(denied.flashAdmitted, false);
    assert.equal(denied.sideAWard.absorbPulse, 0);
    assert.ok(denied.sideAWard.rippleStrength > 0 && denied.sideAWard.rippleStrength <= 0.3);
    const admitted = evalFightFrame(burst, recipes, 120, { reducedMotion: false, playbackSpeed: 4 });
    assert.ok(admitted.sideAWard.absorbPulse > 0.9 && admitted.sideAWard.rippleStrength > 0.9);
    const calm = evalFightFrame(burst, recipes, 620, { reducedMotion: true });
    assert.equal(calm.sideAWard.rippleStrength, 0);
  });

  it("carries the split to the living shell with no brightness jump as the pulse fades", () => {
    const ctrl = mountDuel(burst, "style_c", 620);
    const st = ctrl.getWardFx("A")!.getShellState(0)!;
    assert.ok(st.rippleGain <= 0.3 && st.rippleGain > 0 && Math.abs(st.since - 0.02) < 1e-6);
    ctrl.setReducedMotion(true);
    assert.equal(ctrl.getWardFx("A")!.getShellState(0)!.rippleGain, 0);
    ctrl.dispose();
    assert.equal(wardRippleGain(true, 1), 1);
    for (let p = 0; p < 1; p += 0.01) assert.ok(Math.abs(wardRippleGain(true, p + 0.01) - wardRippleGain(true, p)) < 0.05);
  });

  it("keeps denied ink impacts under the 0.1 luminance step on any background, and other strobes off", () => {
    const flip = { active: true, additive: false, x: 0, y: 0, scale: 1, progress: 0.5, opacity: 0.9, url: "/assets/vfx/flipbooks/imp_ink_dragon.webp", palette: evalFightFrame(null, null, 0, { reducedMotion: false }).flipbook.palette };
    const dim = subdueDeniedFlipbook(flip, false);
    assert.ok(dim.active && dim.opacity === SUBDUED_INK_IMPACT_MAX_OPACITY);
    // The sheet covers bright robes, portraits and ward shells as well as the dimmed arena.
    for (let i = 0; i <= 100; i += 1) {
      const bg = i / 100;
      for (const ink of [0, 1]) {
        const step = Math.abs(srgbToLinear(bg + (ink - bg) * dim.opacity) - srgbToLinear(bg));
        assert.ok(step < 0.1, `ink ${ink} on ${bg.toFixed(2)} steps ${step.toFixed(3)}`);
      }
    }
    assert.equal(subdueDeniedFlipbook(flip, true).active, false, "KO sheet");
    assert.equal(subdueDeniedFlipbook({ ...flip, additive: true }, false).active, false, "additive sheet");
    assert.equal(subdueDeniedFlipbook({ ...flip, url: "/x/t3_sword.webp" }, false).active, false, "Tier-3 sheet");
    for (const red of ["imp_cinnabar_seal", "imp_blood_moon"]) {
      assert.equal(subdueDeniedFlipbook({ ...flip, url: `/assets/vfx/flipbooks/${red}.webp` }, false).active, false, `${red}: saturated red flash`);
    }
  });

  it("keeps a denied mandala hit under the 0.1 luminance step on any background", () => {
    const src = VFX_WARD_MANDALA_FRAG;
    assert.match(src, /float hitBloom = [^;]*\* flashGate;/, "no hot-spot on a denied hit");
    const denied = Number(/float ringGain = mix\(([0-9.]+), 1\.0, flashGate\);/.exec(src)?.[1]);
    const sum = /\(ring1 \* ([0-9.]+) \+ ring2 \* ([0-9.]+)\) \* ringGain \+ hitBloom\) \* ripEnv \* \(([0-9.]+) \+ ([0-9.]+) \* luma\)/.exec(src)!.slice(1).map(Number);
    const ring2Peak = Number(/float ring2 = .*\* ([0-9.]+) \* smoothstep/.exec(src)![1]);
    // Both rings at their peak on the brightest texel, white tint, full opacity.
    const add = (sum[0]! + sum[1]! * ring2Peak) * denied * SUBDUED_WARD_RIPPLE_MAX * (sum[2]! + sum[3]!);
    assert.ok(add > 0.01, "a faint travelling ring remains");
    for (let i = 0; i <= 100; i += 1) {
      const bg = i / 100;
      const step = srgbToLinear(Math.min(1, bg + add)) - srgbToLinear(bg);
      assert.ok(step < 0.1, `ring on ${bg} steps ${step.toFixed(3)}`);
    }
  });

  it("applies the same split when the live wall-clock gate denies the frame", () => {
    const scope = new ResourceScope();
    const scene = new FightScene();
    scene.mount(scope, new Scene(), new PerspectiveCamera());
    scene.setPlayback(burst, recipes);
    scene.setPlaybackSpeed(4);
    scene.setTimeMs(620);
    const f = scene.latestFrame()!;
    assert.equal(f.flashAdmitted, false);
    assert.ok(f.sideAWard.absorbPulse === 0 && f.sideAWard.rippleStrength > 0 && f.sideAWard.rippleStrength <= 0.3);
    scene.dispose();
    scope.dispose();
  });

  it("composites non-combat sheets normally unless a cue opts in", () => {
    const additive = Object.values(NON_COMBAT_FX_SPECS).filter((s) => s.additive).map((s) => s.kind).sort();
    assert.deepEqual(additive, ["alchemy", "refining"]);
  });
});
