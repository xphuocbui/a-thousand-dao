/**
 * T-017 (`RC24-093`, `RC-076`): the formation ring bakes once per diagram and never uploads during playback,
 * never stands under a boss, exists on Side B, sits on the floor in perspective, and frees its GPU resources.
 *
 * Uploads are counted on a fake WebGL2 context driven by the real `THREE.WebGLRenderer`.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if ((specifier.startsWith("./") || specifier.startsWith("../")) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.resolve(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      const found = [".ts", ".tsx"].find((ext) => fs.existsSync(base + ext));
      if (found !== undefined) return nextResolve(pathToFileURL(base + found).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith(".css")) return { format: "module", source: "export default {};", shortCircuit: true };
    const registry = /\/(window|overlay)_registry\.ts$/.test(url);
    if (!url.startsWith("file:") || !(url.endsWith(".tsx") || registry)) return nextLoad(url, context);
    const fileName = fileURLToPath(url);
    const raw = fs.readFileSync(fileName, "utf8");
    const { outputText } = ts.transpileModule(registry ? raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}") : raw, {
      fileName, compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", source: outputText, shortCircuit: true };
  },
});

import type { DiagramSlotDto, FightPlaybackView, FormationBoardView, LogRowDto } from "@ttd/bridge-types";
import { Mesh, PerspectiveCamera, Scene, ShaderMaterial, WebGLRenderer, type Vector4 } from "three";
import type { FormationDiagramData } from "../src/render/fight/living/formation_ring_fx.js";
import type { DiagramVisualCatalogEntry } from "../src/ui/windows/fight/formation_figures.js";

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../..");
const { FORMATION_RING_SQUASH, FormationRingFx } = await import("../src/render/fight/living/formation_ring_fx.js");
const { FORMATION_MASK_PX, bakeFormationMask, computeRingPerspective, normalizeDiagram, projectRingPoint, ringQuadHalfExtents } = await import("../src/render/fight/living/formation_ring_fx_bake.js");
const { FORMATION_MAX_ORBS, FORMATION_MAX_PULSES } = await import("../src/render/fight/living/shaders/formation_ring_shaders.js");
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { collectRingFireEvents } = await import("../src/render/fight/living/living_stage_helpers.js");
const { generateFigureWorldPolylines } = await import("../src/ui/windows/fight/formation_figure_shapes.js");
const { buildDiagramGeometry } = await import("../src/ui/windows/fight/formation_figures.js");
const { buildFormationDiagramData, buildObservedFormationDiagramData, isBossOrTribulationSide } = await import("../src/ui/windows/fight/fight_screen_helpers.js");
const { laySideFormationRing, resolveSideFormationDiagram } = await import("../src/ui/windows/fight/use_fight_formation_rings.js");
const { FighterRegistry } = await import("../src/render/fight/living/fighter_registry.js");
const { LivingStageController } = await import("../src/render/fight/living/living_stage_controller.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");

const registry = new FighterRegistry();
registry.loadFromObject(JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/fighters/fighters.json"), "utf8")));

const CATALOG = new Map((JSON.parse(fs.readFileSync(path.join(repoRoot, "assets/data/crafting_diagrams.json"), "utf8")) as { diagrams: DiagramVisualCatalogEntry[] })
  .diagrams.map((d) => [d.id, d]));

/** The board the host sends for shipped diagram `id` at `level`: slots and open feeds, as `build_diagram_slots` does. */
function boardFor(id: string, level: number, over: Partial<FormationBoardView> = {}, arts: readonly string[] = []): FormationBoardView {
  const def = CATALOG.get(id)!;
  const slots = def.nodes.map((nd, i): DiagramSlotDto => ({
    slot_index: i, polarity: nd.polarity === "+" ? "plus" : nd.polarity === "-" ? "minus" : "cond", condition: null,
    art_id: arts[i] ?? null, art_name: arts[i] ?? null, open: nd.unlock! <= level, unlock_level: nd.unlock!,
    feeds_to: def.links.filter((l) => l.kind === "feed" && l.from === i + 1 && l.unlock! <= level).map((l) => l.to! - 1),
  }));
  return {
    person_id: "so_ngoc_ho", preset_slot: "default", active_diagram_id: id, lay_mode: "auto", stone_fuel_cost: 0, qi_reserve_share: 0,
    diagrams: [], art_pool: [], armed_belt_pills: [], si_available_tags: [], prep_choices: [], slots, is_plain_row: false, ...over,
  };
}

const DIAGRAM: FormationDiagramData = {
  nodes: [
    { n: 1, pos: [0, -1], polarity: "+", artId: "fire_palm" },
    { n: 2, pos: [1, 0], polarity: "-" },
    { n: 3, pos: [0, 1], polarity: "?" },
  ],
  links: [{ a: 1, b: 2, seconds: 1 }, { a: 2, b: 3 }],
  figure: [{ shape: "circle", c: [0, 0], r: 1 }],
};
const STAGE = { stageW: 1920, stageH: 443, visibleHalfX: 16, visibleHalfY: 3.7, cameraDist: 9, flankOffsetX: 4.65, sideBaseY: 0.02, cardScale: 1 };

const GL = { VERSION: 0x1f02, SCISSOR_BOX: 0x0c10, VIEWPORT: 0x0ba2, ACTIVE_UNIFORMS: 0x8b86, ACTIVE_ATTRIBUTES: 0x8b89 };
const GL_TYPES: Record<string, number> = { float: 0x1406, vec2: 0x8b50, vec3: 0x8b51, vec4: 0x8b52, mat3: 0x8b5b, mat4: 0x8b5c, int: 0x1404, sampler2D: 0x8b5e };
const UPLOADS = new Set(["texImage2D", "texSubImage2D", "texStorage2D", "texImage3D", "texSubImage3D", "compressedTexImage2D", "copyTexImage2D", "generateMipmap"]);

/** A WebGL2 stand-in reporting each program's declared uniforms, so three.js binds and uploads its textures. */
function createFakeGl() {
  const calls: { name: string; arg: unknown }[] = [];
  const uniformsOf = new Map<object, { name: string; type: number; size: number }[]>();
  const sourceOf = new Map<object, string>();
  const special: Record<string, (...a: never[]) => unknown> = {
    getContextAttributes: () => ({ alpha: true, antialias: false }),
    getExtension: () => null,
    getSupportedExtensions: () => [],
    getParameter: (p: number) =>
      p === GL.VERSION ? "WebGL 2.0" : p === GL.SCISSOR_BOX || p === GL.VIEWPORT ? new Int32Array(4) : 16,
    getShaderPrecisionFormat: () => ({ precision: 23, rangeMin: 127, rangeMax: 127 }),
    checkFramebufferStatus: () => 0x8cd5,
    shaderSource: (sh: object, src: string) => { sourceOf.set(sh, src); },
    attachShader: (prog: object, sh: object) => {
      const list = uniformsOf.get(prog) ?? [];
      const src = sourceOf.get(sh) ?? "";
      for (const m of src.matchAll(/^\s*uniform\s+(?:highp\s+)?(\w+)\s+(\w+)(?:\[\s*(\d+)\s*\])?;/gm)) {
        const type = GL_TYPES[m[1]!];
        if (type === undefined || list.some((u) => u.name.replace("[0]", "") === m[2])) continue;
        list.push({ name: m[3] === undefined ? m[2]! : `${m[2]}[0]`, type, size: Number(m[3] ?? 1) });
      }
      uniformsOf.set(prog, list);
    },
    getProgramParameter: (prog: object, p: number) =>
      p === GL.ACTIVE_UNIFORMS ? (uniformsOf.get(prog)?.length ?? 0) : p === GL.ACTIVE_ATTRIBUTES ? 0 : true,
    getActiveUniform: (prog: object, i: number) => uniformsOf.get(prog)![i],
    getUniformLocation: (_prog: object, name: string) => ({ name }),
    getProgramInfoLog: () => "",
    getShaderInfoLog: () => "",
    getError: () => 0,
  };
  const context = new Proxy({} as Record<string, unknown>, {
    get(_t, prop) {
      const name = String(prop);
      if (/^[A-Z0-9_]+$/.test(name)) return (GL as Record<string, number>)[name] ?? name;
      return (...args: unknown[]) => {
        calls.push({ name, arg: args.at(-1) });
        const fn = special[name] as ((...a: unknown[]) => unknown) | undefined;
        return fn !== undefined ? fn(...args) : name.startsWith("create") ? {} : undefined;
      };
    },
  });
  return { context, calls, uploads: () => calls.filter((c) => UPLOADS.has(c.name)) };
}

function createRenderer() {
  const gl = createFakeGl();
  const canvas: HTMLCanvasElement = Object.assign(Object.create(null), { width: 1920, height: 443, style: {}, addEventListener() {}, removeEventListener() {} });
  const renderer = new WebGLRenderer({ canvas, context: gl.context as Partial<WebGL2RenderingContext> as WebGL2RenderingContext });
  const scene = new Scene();
  const camera = new PerspectiveCamera(45, 1920 / 443, 0.1, 100);
  camera.position.z = 9;
  return { gl, scene, render: () => renderer.render(scene, camera) };
}

/** Canvas stub: every 2D call is a no-op, every canvas is recognisable in an upload call. */
class FakeCanvas {
  width = 0;
  height = 0;
  getContext(): unknown {
    return new Proxy({}, {
      get: (_t, p) => (String(p).startsWith("create") ? () => ({ addColorStop() {} }) : () => undefined),
      set: () => true,
    });
  }
}

const row = (index: number, t_ms: number, side: "A" | "B", name: string): LogRowDto =>
  ({ index, t_ms, kind: "art", side, other: side === "A" ? "B" : "A", name, hit_kind: "elem", values: [10], vfx_recipe_key: null, sfx_cue_key: null });

function playback(b: Record<string, unknown> = {}): FightPlaybackView {
  const side = (s: "A" | "B", id: string) => ({
    side: s, person_id: id, name: id, realm_index: 3, portrait_path: null, element: "fire", hp_max: 200, qi_max: 100,
    hp_end: 100, qi_end: 50, dealt: 0, healed: 0, ward_paid: 0, down: false, fled: false,
  });
  return {
    fight_id: "t017", seed: "1", win_code: "A", ending: 0, duration_ms: 8000,
    side_a: side("A", "lang_hong_tieu"), side_b: { ...side("B", "so_ngoc_ho"), ...b },
    log_rows: [row(0, 500, "B", "fire_palm")], autopsy: [], missed_casts: [], vfx_recipe_keys: [], sfx_cue_keys: [],
  } as FightPlaybackView;
}

function mountDuel(scene: Scene, b: Record<string, unknown> = {}) {
  const pb = playback(b);
  const ctrl = new LivingStageController();
  ctrl.setRegistry(registry);
  ctrl.mount(scene);
  ctrl.updateViewport(STAGE);
  ctrl.setPlayback(pb, null);
  const sync = (tMs: number) => { ctrl.advanceWallClock(1 / 60); ctrl.syncFrame(evalFightFrame(pb, null, tMs, { reducedMotion: false })); };
  sync(0);
  return { ctrl, sync };
}

const overlayUniforms = (ring: InstanceType<typeof FormationRingFx>) => {
  const mat = (ring.group.children[1] as Mesh).material;
  assert.ok(mat instanceof ShaderMaterial);
  return mat.uniforms;
};

const g = globalThis as { document?: unknown };
let origDocument: unknown;
beforeEach(() => { origDocument = g.document; g.document = { createElement: () => new FakeCanvas() }; });
afterEach(() => { if (origDocument === undefined) delete g.document; else g.document = origDocument; });

describe("Formation ring uploads (RC-076)", () => {
  it("uploads the diagram once, then nothing across 60 frames of spin, pulses and orbs", () => {
    const { gl, scene, render } = createRenderer();
    const scope = new ResourceScope();
    const ring = new FormationRingFx(scope, DIAGRAM);
    scene.add(ring.group);
    const fromCanvas = () => gl.uploads().filter((c) => c.arg instanceof FakeCanvas).length;

    ring.setTime(0, 0.5, 0);
    render();
    assert.equal(fromCanvas(), 1, "the first render uploads the baked mask");
    assert.ok(gl.calls.some((c) => c.name === "drawElements"), "the ring is really drawn");

    const before = gl.uploads().length;
    ring.setFireEvents([{ time: 0.1, node: 1 }, { time: 0.4, node: 2 }]);
    const spins = new Set<number>();
    let sawPulse = false;
    let sawOrb = false;
    for (let i = 1; i <= 60; i += 1) {
      ring.setTime(i / 60, 0.3 + i / 100, i / 60);
      ring.setOpacity(1 - i / 200);
      render();
      const u = overlayUniforms(ring);
      spins.add(u["uSpin"]!.value as number);
      sawPulse ||= (u["uPulseCount"]!.value as number) > 0;
      sawOrb ||= (u["uOrbCount"]!.value as number) > 0;
    }
    assert.equal(gl.uploads().length, before, "no texture upload of any kind while playing");
    assert.equal(ring.getOverlayDrawCount(), 1);
    assert.equal(spins.size, 60, "the ring still turns every frame");
    assert.ok(sawPulse && sawOrb, "pulses and orbs are driven by uniforms");

    ring.setDiagram({ ...DIAGRAM, nodes: DIAGRAM.nodes!.slice(0, 2) });
    render(); render();
    assert.equal(fromCanvas(), 2, "a new diagram costs exactly one more upload");
    scope.dispose();
  });

  it("re-bakes only for what the mask shows: not for colour, motion or an identical diagram", () => {
    const scope = new ResourceScope();
    const ring = new FormationRingFx(scope, DIAGRAM);
    const tint = () => overlayUniforms(ring)["uTint"]!.value.toArray().join();
    const fire = tint();
    ring.setElement("bang");
    assert.notEqual(tint(), fire);
    ring.setColorblind(true);
    ring.setReducedMotion(true);
    ring.setDiagram(structuredClone(DIAGRAM));
    ring.setDiagram({ ...DIAGRAM, nodes: DIAGRAM.nodes!.map((n) => ({ ...n, artId: "other" })) });
    assert.equal(ring.getDiagramNodes()[1]!.artId, "other", "art slots still follow the new diagram");
    assert.equal(ring.getOverlayDrawCount(), 1);
    ring.setDiagram({ ...DIAGRAM, nodes: DIAGRAM.nodes!.map((n) => ({ ...n, open: false })) });
    assert.equal(ring.getOverlayDrawCount(), 2, "a level that opens or closes nodes is drawn");
    scope.dispose();
  });

  it("puts pulses on the fired node, orbs on its links, and stays inside the uniform budget", () => {
    const scope = new ResourceScope();
    const ring = new FormationRingFx(scope, DIAGRAM);
    ring.setFireEvents([{ time: 1, node: 1 }]);
    ring.setTime(1.5, 0.5, 1.5);
    const u = overlayUniforms(ring);
    const pulse = (u["uPulses"]!.value as Vector4[])[0]!;
    assert.equal(u["uPulseCount"]!.value, 1);
    assert.deepEqual([pulse.x, pulse.y], [0, -1]);
    assert.equal(pulse.z, ring.getNodeLitStrength(1));
    const orb = (u["uOrbs"]!.value as Vector4[])[0]!;
    assert.equal(u["uOrbCount"]!.value, 1);
    assert.ok(Math.abs(orb.x - 0.5) < 1e-9 && Math.abs(orb.y + 0.5) < 1e-9, "half way along link 1 -> 2 after half its time");

    const nodes = Array.from({ length: 40 }, (_, i) => ({ n: i + 1, pos: [Math.cos(i), Math.sin(i)] as const }));
    ring.setDiagram({ nodes, links: nodes.slice(1).map((n) => ({ a: 1, b: n.n })) });
    ring.setFireEvents(nodes.map((n) => ({ time: 1, node: n.n })));
    ring.setTime(1.2, 0.5, 1.2);
    assert.equal(u["uPulseCount"]!.value, FORMATION_MAX_PULSES);
    assert.equal(u["uOrbCount"]!.value, FORMATION_MAX_ORBS);
    ring.setTime(0.5, 0.5, 0.5);
    assert.equal(u["uPulseCount"]!.value, 0, "scrubbing back clears them");
    assert.equal(u["uOrbCount"]!.value, 0);
    scope.dispose();
  });
});

describe("Formation ring perspective (RC24-093)", () => {
  it("enlarges the near half, keeps the front nodes on stage, and covers the ring with its quad", () => {
    const p = computeRingPerspective(2.2, 8.75, FORMATION_RING_SQUASH);
    const near = projectRingPoint(0, 1, p).y;
    const far = -projectRingPoint(0, -1, p).y;
    assert.ok(p.persp > 0.1 && near > far * 1.25, `near ${near} vs far ${far}`);
    assert.ok(Math.abs(near - FORMATION_RING_SQUASH) < 1e-9, "front nodes stay as low as the flat ellipse had them, not lower");
    const half = ringQuadHalfExtents(1, p);
    for (let i = 0; i < 360; i += 1) {
      const q = projectRingPoint(Math.cos(i), Math.sin(i), p);
      assert.ok(Math.abs(q.x) <= half.x + 1e-9 && Math.abs(q.y) <= half.y + 1e-9);
    }
    assert.deepEqual(computeRingPerspective(2.2, undefined, 0.25), { squash: 0.25, persp: 0 });
  });
});

describe("Formation ring mounting (RC24-093)", () => {
  it("never mounts under a tribulation storm or a beast, even with a diagram", () => {
    for (const b of [
      { boss_id: registry.listBossKeys("tribulation")[0]!, is_tribulation: true },
      { boss_id: registry.listBossKeys("beast")[0]!, is_beast: true },
    ]) {
      const { ctrl, sync } = mountDuel(new Scene(), b);
      assert.deepEqual(ctrl.getSideModes(), { A: "living", B: "boss" });
      ctrl.setFormationDiagram("B", DIAGRAM);
      sync(600);
      assert.equal(ctrl.getRingFx("B"), null);
      assert.ok(ctrl.getRingFx("A") !== null, "the cultivator keeps theirs");
      ctrl.dispose();
    }
  });

  it("drops Side B's ring when a boss takes the side over", () => {
    const { ctrl } = mountDuel(new Scene());
    ctrl.setFormationDiagram("B", DIAGRAM);
    assert.ok(ctrl.getRingFx("B") !== null);
    ctrl.setPlayback(playback({ boss_id: registry.listBossKeys("tribulation")[0]!, is_tribulation: true }), null);
    assert.equal(ctrl.getRingFx("B"), null);
    ctrl.dispose();
  });

  it("gives Side B its own ring that lights on Side B's arts and uploads nothing while playing", () => {
    const { gl, scene, render } = createRenderer();
    const { ctrl, sync } = mountDuel(scene);
    ctrl.setFormationDiagram("B", DIAGRAM);
    const a = ctrl.getRingFx("A")!;
    const b = ctrl.getRingFx("B")!;
    assert.ok(a !== b && b.getNodeCount() === 3 && a.getNodeCount() === 0);
    assert.ok(b.group.children[1]!.position.x > 1 && a.group.children[1]!.position.x < -1, "each under its own fighter");
    render();
    const before = gl.uploads().length;
    for (let i = 1; i <= 60; i += 1) { sync(500 + i * 10); render(); }
    assert.equal(gl.uploads().length, before);
    assert.ok(b.getNodeLitStrength(1) > 0 && a.getNodeLitStrength(1) === 0);
    ctrl.dispose();
  });
});

describe("Formation ring disposal", () => {
  const trackDisposals = (ring: InstanceType<typeof FormationRingFx>) => {
    const freed: string[] = [];
    const [plate, overlay] = ring.group.children as Mesh[];
    plate!.geometry.addEventListener("dispose", () => freed.push("geometry"));
    for (const [name, mesh] of [["plate", plate!], ["overlay", overlay!]] as const) {
      (mesh.material as ShaderMaterial).addEventListener("dispose", () => freed.push(name));
    }
    overlayUniforms(ring)["uMask"]!.value.addEventListener("dispose", () => freed.push("mask"));
    return freed;
  };
  const ALL = ["geometry", "mask", "overlay", "plate"];

  it("frees geometry, materials and mask once, and ignores later diagrams", () => {
    const scope = new ResourceScope();
    const ring = new FormationRingFx(scope, DIAGRAM);
    const freed = trackDisposals(ring);
    ring.dispose();
    assert.deepEqual([...freed].sort(), ALL);
    ring.setDiagram({});
    assert.equal(ring.getOverlayDrawCount(), 1);
    scope.dispose();
    assert.equal(freed.length, ALL.length, "the parent scope does not free them twice");
  });

  it("frees both sides' rings when the duel demotes to portrait cards and when the stage is destroyed", async () => {
    const orig = (globalThis as { Image?: unknown }).Image;
    (globalThis as { Image?: unknown }).Image = class {
      naturalWidth = 8; naturalHeight = 8; onload: (() => void) | null = null; onerror: (() => void) | null = null;
      set src(v: string) { queueMicrotask(() => (v.includes("so_ngoc_ho") ? this.onerror?.() : this.onload?.())); }
    };
    try {
      const { ctrl } = mountDuel(new Scene());
      const freed = [trackDisposals(ctrl.getRingFx("A")!), trackDisposals(ctrl.getRingFx("B")!)];
      await new Promise((r) => setTimeout(r, 60));
      assert.deepEqual(ctrl.getSideModes(), { A: "fallback", B: "fallback" });
      assert.deepEqual([ctrl.getRingFx("A"), ctrl.getRingFx("B")], [null, null]);
      for (const f of freed) assert.deepEqual([...f].sort(), ALL);
      ctrl.dispose();
    } finally {
      if (orig === undefined) delete (globalThis as { Image?: unknown }).Image; else (globalThis as { Image?: unknown }).Image = orig;
    }
    const { ctrl } = mountDuel(new Scene());
    const freed = trackDisposals(ctrl.getRingFx("B")!);
    ctrl.dispose();
    assert.deepEqual([...freed].sort(), ALL);
  });
});

describe("Side B's live formation (RC-W2E-01)", () => {
  const LUC_HOP = boardFor("luc_hop", 5, {}, ["fire_palm"]);
  const TRIB = { boss_id: registry.listBossKeys("tribulation")[0]!, is_tribulation: true };
  const settle = () => new Promise((r) => setTimeout(r, 5));
  /** Lays `side`'s ring from fakes; records every diagram handed to the stage and every board requested. */
  const lay = (pb: FightPlaybackView | null, fetchBoard: (id: string) => Promise<FormationBoardView>, own: FormationBoardView | null = null, side: "A" | "B" = "B") => {
    const got: FormationDiagramData[] = [];
    const asked: string[] = [];
    const cancel = laySideFormationRing(side, pb, own, {
      fetchBoard: (id) => { asked.push(id); return fetchBoard(id); }, loadCatalog: () => Promise.resolve(CATALOG),
    }, (d) => got.push(d));
    return { got, asked, cancel };
  };

  it("T1: lays the opponent's real diagram, lights it on their casts, and uploads nothing while playing", async () => {
    const pb = playback();
    const { got, asked } = lay(pb, () => Promise.resolve(LUC_HOP));
    assert.deepEqual(got, [{}], "the last duel's ring is cleared at once");
    await settle();
    assert.deepEqual(asked, ["so_ngoc_ho"]);
    const diag = got.at(-1)!;
    assert.deepEqual(diag, resolveSideFormationDiagram("B", pb, LUC_HOP, CATALOG));
    assert.deepEqual(diag.nodes!.map((n) => n.pos), CATALOG.get("luc_hop")!.nodes.map((n) => n.pos));
    assert.equal(diag.links!.length, 6);
    assert.equal(diag.figure!.length, 3);

    const { gl, scene, render } = createRenderer();
    const { ctrl, sync } = mountDuel(scene);
    ctrl.setFormationDiagram("B", diag);
    const ring = ctrl.getRingFx("B")!;
    assert.equal(ring.getNodeCount(), 6);
    render();
    const before = gl.uploads().length;
    let lit = 0;
    for (let i = 1; i <= 60; i += 1) { sync(500 + i * 10); render(); lit = Math.max(lit, ring.getNodeLitStrength(1)); }
    assert.ok(lit > 0.9);
    assert.equal(gl.uploads().length, before);
    ctrl.dispose();
  });

  it("T1: lays nothing for a Plain Row, and never asks for a board under a storm or beast", async () => {
    const plain = lay(playback(), () => Promise.resolve({ ...LUC_HOP, is_plain_row: true }));
    await settle();
    assert.deepEqual(plain.got, [{}, {}]);
    for (const b of [TRIB, { is_tribulation: true }, { is_beast: true }, { boss_id: "family_lynx_tiger" }]) {
      const pb = playback(b);
      assert.equal(isBossOrTribulationSide(pb, "B"), true);
      assert.equal(isBossOrTribulationSide(pb, "A"), false);
      const boss = lay(pb, () => Promise.resolve(LUC_HOP));
      await settle();
      assert.deepEqual([boss.asked, boss.got], [[], [{}]]);
      assert.deepEqual(resolveSideFormationDiagram("B", pb, LUC_HOP, CATALOG), {});
    }
  });

  it("T2: falls back to the arts seen in the fight when the board is missing or is somebody else's", async () => {
    const pb = { ...playback(), log_rows: [row(0, 500, "B", "fire_palm"), row(1, 900, "A", "ice_lance"), row(2, 1200, "B", " Fire_Palm "), row(3, 1500, "B", "sword_rain")] };
    const observed = buildObservedFormationDiagramData(pb, "B");
    assert.deepEqual(observed.nodes!.map((n) => [n.artId, n.polarity, n.open]), [["fire_palm", "?", true], ["sword_rain", "?", true]]);
    assert.deepEqual(collectRingFireEvents(pb, "B", 2000, observed.nodes), [{ time: 0.5, node: 1 }, { time: 1.2, node: 1 }, { time: 1.5, node: 2 }]);

    const failed = lay(pb, () => Promise.reject(new Error("no world")));
    // `resolve_person_id` answers an unknown id with the player's board.
    const wrongPerson = lay(pb, () => Promise.resolve({ ...LUC_HOP, person_id: "p1" }));
    const anonymous = lay({ ...pb, side_b: { ...pb.side_b, person_id: null } }, () => Promise.resolve(LUC_HOP));
    await settle();
    for (const r of [failed, wrongPerson, anonymous]) assert.deepEqual(r.got, [{}, observed]);
    assert.deepEqual(anonymous.asked, [], "no id would fetch the player's board");
  });

  it("T2: uses the player's own board without a request, and drops a reply that arrives after the next duel began", async () => {
    const own = lay(playback(), () => Promise.reject(new Error("unused")), boardFor("tam_tai", 5), "A");
    let reply: (b: FormationBoardView) => void = () => {};
    const slow = lay(playback(), () => new Promise((r) => { reply = r; }));
    await settle();
    assert.deepEqual([own.asked, own.got.at(-1)!.nodes!.length], [[], 4]);
    slow.cancel();
    reply(LUC_HOP);
    await settle();
    assert.deepEqual(slow.got, [{}]);
  });

  it("T2: is wired into the live screen for both sides", () => {
    const read = (f: string) => fs.readFileSync(path.join(repoRoot, "v2/apps/web/src/ui/windows/fight", f), "utf8");
    const screen = read("FightScreen.tsx");
    assert.match(screen, /useFightFormationRings\(fightSceneRef, .*showPlayerDiagram \? formationView : null\);/);
    assert.ok(screen.split("\n").length <= 550);
    const hook = read("use_fight_formation_rings.ts");
    for (const side of ["A", "B"]) assert.match(hook, new RegExp(`laySideFormationRing\\("${side}".*setFormationDiagram\\("${side}", d\\)`));
  });

  it("T3: never shows one duel's diagram in the next, but keeps it when the same fight is applied again", () => {
    const { ctrl } = mountDuel(new Scene());
    const first = playback();
    ctrl.setPlayback(first, null);
    ctrl.setFormationDiagram("A", DIAGRAM);
    ctrl.setFormationDiagram("B", DIAGRAM);
    ctrl.setPlayback(first, null);
    assert.equal(ctrl.getRingFx("B")!.getNodeCount(), 3);
    ctrl.setPlayback(playback(TRIB), null);
    assert.equal(ctrl.getRingFx("B"), null);
    ctrl.setPlayback(playback(), null);
    assert.equal(ctrl.getRingFx("B")!.getNodeCount(), 0);
    assert.equal(ctrl.getRingFx("A")!.getNodeCount(), 0);
    ctrl.dispose();
  });
});

describe("Shipped diagram geometry (RC-W2E-02)", () => {
  it("T1: draws truong_xa as its own serpent, with locked nodes shut and real link timing", () => {
    const diag = buildFormationDiagramData(boardFor("truong_xa", 1, {}, ["a", "b", "c", "d"]), CATALOG.get("truong_xa"));
    assert.deepEqual(diag.nodes!.map((n) => n.pos), [[0, 0], [1, 0.35], [2, -0.1], [3, 0.3]]);
    assert.deepEqual(diag.nodes!.map((n) => n.open), [true, true, false, false]);
    assert.deepEqual(diag.links, [{ kind: "feed", a: 2, b: 1, bend: 0.35, seconds: 0.8 }]);
    assert.equal(diag.figure!.length, 2, "wave and circle");
    for (const f of diag.figure!) assert.ok(f.points!.length > 8 && f.points!.flat().every(Number.isFinite));

    const scope = new ResourceScope();
    const ring = new FormationRingFx(scope, diag);
    ring.setFireEvents([{ time: 1, node: 3 }, { time: 1, node: 4 }]);
    ring.setTime(1.1, 0.5, 1.1);
    assert.equal(overlayUniforms(ring)["uPulseCount"]!.value, 0, "a locked node never lights");
    scope.dispose();
  });

  it("T1: lays nothing in Plain Row mode and keeps the plain circle without a catalog entry", () => {
    for (const over of [{ is_plain_row: true }, { lay_mode: "plain" }, { lay_mode: "off" }]) {
      assert.deepEqual(buildFormationDiagramData(boardFor("truong_xa", 3, over), CATALOG.get("truong_xa")), {});
    }
    const board = boardFor("truong_xa", 3);
    const bare = buildFormationDiagramData({ ...board, slots: board.slots.map(({ open: _open, ...s }) => s) });
    assert.ok(bare.nodes!.every((n) => n.open === true && Math.abs(Math.hypot(...n.pos) - 0.72) < 1e-3));
    assert.deepEqual(bare.links, [{ a: 2, b: 1 }, { a: 3, b: 2 }, { a: 4, b: 3 }]);
    assert.equal(bare.figure, undefined);
  });

  it("T2: expands every figure of all 50 diagrams, in all 33 shapes, inside the ring", () => {
    assert.equal(CATALOG.size, 50);
    const shapes = new Set<string>();
    for (const [id, def] of CATALOG) {
      for (const f of def.figure) {
        shapes.add(f.shape);
        const lines = generateFigureWorldPolylines(f);
        assert.ok(lines.length >= 1, `${id}: ${f.shape} draws nothing`);
        for (const pts of lines) assert.ok(pts.length >= 2 && pts.flat().every(Number.isFinite), `${id}: ${f.shape}`);
      }
      const diag = buildFormationDiagramData(boardFor(id, 5), def);
      assert.equal(diag.links!.length, def.links.length, id);
      const { center, scale } = normalizeDiagram(diag);
      const pts = [...diag.nodes!.map((n) => n.pos), ...diag.figure!.flatMap((f) => f.points!)];
      for (const [x, y] of pts) assert.ok(Math.hypot(x - center.x, y - center.y) * scale <= 1 + 1e-9, id);
    }
    assert.equal(shapes.size, 33);
    assert.equal(generateFigureWorldPolylines({ shape: "stars", c: [0, 0], r: 2, n: 34 }).length, 34);
  });

  it("T2: draws neighbour links but sends orbs along feed links only", () => {
    // The shipped tam_tai has feeds only (T-005 dropped its rule-less neighbour links), so the triangle is added here.
    const shipped = CATALOG.get("tam_tai")!;
    const adj = (a: number, b: number) => ({ kind: "adj", a, b, bend: 0.25, unlock: 1 }) as const;
    const def: DiagramVisualCatalogEntry = { ...shipped, links: [adj(1, 2), adj(2, 3), adj(3, 1), ...shipped.links] };
    const diag = buildFormationDiagramData(boardFor("tam_tai", 3), def);
    assert.deepEqual(diag.links!.map((l) => [l.kind, l.a, l.b, l.bend]), [
      ["feed", 1, 4, 0], ["feed", 2, 4, 0], ["feed", 3, 4, 0], ["adj", 1, 2, 0.25], ["adj", 2, 3, 0.25], ["adj", 3, 1, 0.25],
    ]);
    const scope = new ResourceScope();
    const ring = new FormationRingFx(scope, diag);
    ring.setFireEvents([{ time: 1, node: 1 }]);
    ring.setTime(1.4, 0.5, 1.4);
    const u = overlayUniforms(ring);
    assert.equal(u["uOrbCount"]!.value, 1);
    const orb = (u["uOrbs"]!.value as Vector4[])[0]!;
    assert.ok(Math.abs(orb.x) < 0.01 && Math.abs(orb.y + 0.5) < 0.01, "half way straight down to the centre node");
    scope.dispose();
    assert.deepEqual(buildDiagramGeometry(def, boardFor("tam_tai", 3).slots).adjLinks, [{ from: 0, to: 1 }, { from: 1, to: 2 }, { from: 2, to: 0 }]);
  });
});

describe("Formation mask bake, backdrop and hygiene (RC-W2E-03..08)", () => {
  /** A canvas that logs each fill and stroke with the state it was made in. */
  function recordingCanvas() {
    const ops: { op: string; args: number[]; style: string; width: number; blend: string; zoom: number }[] = [];
    const st = { fillStyle: "", strokeStyle: "", lineWidth: 1, globalCompositeOperation: "source-over", zoom: 1 };
    const stack: (typeof st)[] = [];
    const log = (op: string, args: number[]) => ops.push({
      op, args, style: op === "stroke" ? st.strokeStyle : st.fillStyle, width: st.lineWidth, blend: st.globalCompositeOperation, zoom: st.zoom,
    });
    const fns: Record<string, (...a: number[]) => void> = {
      save: () => { stack.push({ ...st }); }, restore: () => { Object.assign(st, stack.pop()); }, scale: (k) => { st.zoom *= k!; },
    };
    const ctx = new Proxy(st, {
      get: (t, p) => p in t ? t[p as keyof typeof t] : (...a: number[]) => {
        const name = String(p);
        if (fns[name] !== undefined) fns[name](...a);
        else if (["fillRect", "clearRect", "stroke", "fill", "drawImage"].includes(name)) log(name, a);
      },
    });
    const canvas: HTMLCanvasElement = Object.assign(Object.create(null), { getContext: () => ctx });
    return { ops, canvas };
  }

  it("clears the whole reused canvas and strokes each line once, keeping the outer ring fainter than the figure", () => {
    const { ops, canvas } = recordingCanvas();
    g.document = { createElement: () => assert.fail("the bake needs no second canvas") };
    const norm = normalizeDiagram(DIAGRAM);
    assert.ok(bakeFormationMask(canvas, DIAGRAM, norm));
    const first = ops.splice(0);
    assert.ok(bakeFormationMask(canvas, DIAGRAM, norm));
    assert.deepEqual(ops, first, "no state leaks into the next bake");
    assert.deepEqual(first[0], { op: "fillRect", args: [0, 0, FORMATION_MASK_PX, FORMATION_MASK_PX], style: "black", width: 1, blend: "source-over", zoom: 1 });
    assert.ok(!first.some((o) => o.op === "drawImage" || o.op === "clearRect"));

    const red = first.filter((o) => o.op === "stroke" && o.style.startsWith("rgba(255,0,0,"));
    assert.ok(red.every((o) => o.blend === "source-over"));
    // Glow and core for the figure, the outer ring and two links, plus 48 ticks.
    assert.equal(red.length, 2 * 4 + 48);
    const alpha = (i: number) => Number(red[i]!.style.split(",")[3]!.slice(0, -1));
    assert.deepEqual([alpha(1), alpha(3), alpha(4)], [1, 0.58, 0.65], "figure, outer ring, ticks");
    const glyphs = first.filter((o) => o.style === "lime");
    assert.ok(glyphs.length >= 5 && glyphs.every((o) => o.blend === "lighter"));
  });

  it("dims a place painting behind the duel, and less so the arena fallback", async () => {
    const orig = (globalThis as { Image?: unknown }).Image;
    let failPlaces = false;
    (globalThis as { Image?: unknown }).Image = class {
      naturalWidth = 8; naturalHeight = 8; onload: (() => void) | null = null; onerror: (() => void) | null = null;
      set src(v: string) { queueMicrotask(() => (failPlaces && v.includes("/places/") ? this.onerror?.() : this.onload?.())); }
    };
    const grade = async (placeId: number) => {
      const scope = new ResourceScope();
      const scene = new FightScene();
      const root = new Scene();
      scene.mount(scope, root, new PerspectiveCamera());
      scene.setFighterRegistry(registry);
      scene.setPlaceContinentId(placeId);
      scene.setPlayback(playback(), null);
      await new Promise((r) => setTimeout(r, 60));
      scene.setTimeMs(100);
      const mat = root.children.flatMap((c) => (c instanceof Mesh && c.material instanceof ShaderMaterial ? [c.material] : []))
        .find((m) => m.uniforms["uExposure"] !== undefined)!;
      const out = ["uExposure", "uDesaturate", "uVignetteStrength"].map((k) => mat.uniforms[k]!.value as number);
      scene.dispose();
      scope.dispose();
      return out;
    };
    try {
      assert.deepEqual(await grade(991), [0.46, 0.26, 0.84]);
      failPlaces = true;
      assert.equal((await grade(992))[2], 0.92);
    } finally {
      if (orig === undefined) delete (globalThis as { Image?: unknown }).Image; else (globalThis as { Image?: unknown }).Image = orig;
    }
  });

  it("shuts down with its parent scope and frees the canvas", () => {
    const made: FakeCanvas[] = [];
    g.document = { createElement: () => { const c = new FakeCanvas(); made.push(c); return c; } };
    const scope = new ResourceScope();
    const ring = new FormationRingFx(scope, DIAGRAM);
    assert.deepEqual(made.map((c) => c.width), [FORMATION_MASK_PX], "one canvas per ring");
    scope.dispose();
    assert.deepEqual([made[0]!.width, made[0]!.height], [0, 0]);
    ring.setDiagram({});
    assert.equal(ring.getOverlayDrawCount(), 1);
  });

  it("stays finite on out-of-range squash and power", () => {
    for (const squash of [1.5, -1, Number.NaN]) {
      for (const dist of [8.75, undefined]) {
        const p = computeRingPerspective(2.2, dist, squash);
        assert.ok(Number.isFinite(p.squash) && p.squash > 0 && p.squash < 1 && Number.isFinite(p.persp), `${squash} at ${dist}`);
      }
    }
    const scope = new ResourceScope();
    const ring = new FormationRingFx(scope, DIAGRAM);
    ring.setTime(1, Number.NaN, 1);
    assert.ok(Number.isFinite(overlayUniforms(ring)["uPower"]!.value));
    scope.dispose();
  });
});
