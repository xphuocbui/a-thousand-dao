/**
 * T-155 (Wave 6B Perf Lane):
 * 1. Uniform branch dispatch in multi-mode fight shaders (`fields.ts`, `strokes_and_proj.ts`, `shaders/index.ts`)
 * 2. Living Voronoi/FBM guards & halved smear taps (`living_fx_shaders.ts`, `living_fighter_shaders.ts`, preserving T-016 caps)
 * 3. Zero mid-fight `material.needsUpdate` (`fight_scene_stage.ts`, `fight_scene_layers.ts`, `fight_mesh_bank.ts`)
 * 4. Đạo Đồ `node_mesh` sorted by `(drawRank, sheetIndex, denseIndex)` preserving T-153/T-154 hierarchy
 * 5. Monotonic per-side timeline cursors & dirty-frame single evaluation in `FightScene` (forward play + backward seek parity)
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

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
        return nextResolve(pathToFileURL(candidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import {
  AdditiveBlending,
  DataTexture,
  Mesh,
  NormalBlending,
  PerspectiveCamera,
  RGBAFormat,
  Scene,
  ShaderMaterial,
  UnsignedByteType,
  Vector2,
  Vector4,
  type WebGLRenderer,
} from "three";
import type { DaoIconsCatalog } from "../src/render/dao_do/medallion_atlas.js";
import type { GraphScenePayload } from "../src/render/dao_do/types.js";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";
import type { WebGLHost } from "../src/render/webgl_host.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");
const readWeb = (rel: string): string => fs.readFileSync(path.join(webSrc, rel), "utf8");
const readData = <T>(rel: string): T => JSON.parse(fs.readFileSync(path.join(repoRoot, rel), "utf8")) as T;

const vfxRecipes = readData<VfxRecipesBundle>("assets/data/vfx_recipes.json");
const fightersManifest = readData<unknown>("assets/fighters/fighters.json");

const { ResourceScope } = await import("../src/render/resource_scope.js");
const { FighterRegistry } = await import("../src/render/fight/living/fighter_registry.js");
const { FORMATION_OVERLAY_FRAG } = await import("../src/render/fight/living/shaders/formation_ring_shaders.js");
const { VFX_WARD_MANDALA_FRAG } = await import("../src/render/fight/shaders/backdrop_and_ui.js");
const { VFX_AURA_COLUMN_FRAG, VFX_IMPACT_BLOOM_FRAG } = await import("../src/render/fight/shaders/fields.js");
const { VFX_ENERGY_BOLT_FRAG } = await import("../src/render/fight/shaders/strokes_and_proj.js");
const { VFX_DAO_ARRAY_FRAG } = await import("../src/render/fight/shaders/index.js");
const {
  LIVING_BAGUA_FRAG,
  LIVING_PIECE_FRAG,
  LIVING_REALM_PRESENCE_FRAG,
  LIVING_SHARDS_FRAG,
  LIVING_WARD_SHELL_FRAG,
} = await import("../src/render/fight/living/shaders/living_fx_shaders.js");
const { LIVING_BOSS_FRAG, LIVING_FIGHTER_FRAG } = await import(
  "../src/render/fight/living/shaders/living_fighter_shaders.js"
);
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { applyStageAndForegroundShaders } = await import("../src/render/fight/fight_scene_stage.js");
const { applyStatusAurasAndCompanion, applyXianxiaAndTribulation } = await import(
  "../src/render/fight/fight_scene_layers.js"
);
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { FightTimelineCursor } = await import("../src/render/fight/fight_timeline_cursor.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { scanFightTimeline } = await import("../src/render/fight/vfx_timeline_scan.js");
const { LivingTimelineCursors } = await import("../src/render/fight/living/living_timeline_cursors.js");
const { collectRingFireEvents } = await import("../src/render/fight/living/living_stage_helpers.js");
const { createNodeMesh } = await import("../src/render/dao_do/node_mesh.js");
const { parseIconsCatalog } = await import("../src/render/dao_do/medallion_atlas.js");
const { buildMainGraphPayload } = await import("../src/render/dao_do/way_graph.js");
const {
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_ROAD,
  NODE_KIND_SMALL,
  NODE_KIND_START,
} = await import("../src/render/dao_do/types.js");

function assertBalancedGlsl(name: string, src: string): void {
  let braces = 0;
  let parens = 0;
  for (const ch of src) {
    if (ch === "{") braces += 1;
    else if (ch === "}") braces -= 1;
    else if (ch === "(") parens += 1;
    else if (ch === ")") parens -= 1;
    assert.ok(braces >= 0 && parens >= 0, `${name}: unbalanced delimiters`);
  }
  assert.equal(braces, 0, `${name}: unclosed brace`);
  assert.equal(parens, 0, `${name}: unclosed paren`);
}

function makeRow(
  index: number,
  t_ms: number,
  kind: string,
  side: "A" | "B",
  other: "A" | "B" | null,
  name: string,
  values: number[],
  opts?: { hit_kind?: string; vfx_recipe_key?: string | null },
): LogRowDto {
  return {
    index,
    t_ms,
    kind,
    side,
    other,
    name,
    hit_kind: opts?.hit_kind ?? "elem",
    values,
    vfx_recipe_key: opts?.vfx_recipe_key ?? null,
    sfx_cue_key: null,
  };
}

function buildRichPlayback(): FightPlaybackView {
  const rows: LogRowDto[] = [
    makeRow(0, 50, "effect", "A", null, "ward_raise:standing:0", [120, -1, 0, 120, 1]),
    makeRow(1, 80, "tal_ward", "B", null, "tal_kim_quang_phu", [80, 2400]),
    makeRow(2, 150, "art", "A", "B", "basic_attack", [0, 300, 140], { vfx_recipe_key: "basic_attack" }),
    makeRow(3, 220, "hit", "A", "B", "basic_attack", [35, 35, 265, 140, 300, 140, 0, 35, 0, 0], { vfx_recipe_key: "basic_attack" }),
    makeRow(4, 340, "status", "A", "B", "burn", [1, 2500]),
    makeRow(5, 420, "status", "B", "A", "porcelain", [1, 1800]),
    makeRow(6, 510, "art", "B", "A", "fire_palm", [0, 265, 120], { vfx_recipe_key: "fire_palm" }),
    makeRow(7, 600, "hit", "B", "A", "fire_palm", [50, 50, 250, 130, 265, 120, 1, 50, 0, 0], { vfx_recipe_key: "fire_palm" }),
    makeRow(8, 720, "reflect", "A", "B", "thorns", [14, 14, 251, 120]),
    makeRow(9, 860, "hit", "A", "B", "spirit_fox_wisp", [22, 22, 229, 120, 250, 130, 0, 22], { hit_kind: "companion" }),
    makeRow(10, 1020, "pb_start", "A", "B", "item_pb_jade_seal", [0, 0, 250, 125]),
    makeRow(11, 1180, "hit", "A", "B", "basic_attack", [45, 45, 184, 115, 250, 125, 0, 45], { vfx_recipe_key: "basic_attack" }),
    makeRow(12, 1340, "evade", "B", "A", "evade", []),
    makeRow(13, 1520, "status", "B", "A", "poison", [1, 4200]),
    makeRow(14, 1680, "tick", "B", "A", "poison", [12, 12, 238, 125]),
    makeRow(15, 1850, "cleanse", "A", "A", "poison", []),
    makeRow(16, 2050, "soul", "A", "B", "soul_rend", [30, 0, 154, 100]),
    makeRow(17, 2300, "return", "B", "A", "mirror", [18, 18, 220, 120]),
    makeRow(18, 2550, "hit", "B", "A", "fire_palm", [80, 80, 140, 110, 154, 95, 1, 70], { vfx_recipe_key: "fire_palm" }),
    makeRow(19, 2800, "down", "B", "A", "refused", [0]),
    makeRow(20, 3100, "art", "A", "B", "basic_attack", [0, 140, 90], { vfx_recipe_key: "basic_attack" }),
    makeRow(21, 3250, "hit", "A", "B", "basic_attack", [160, 160, 0, 60, 140, 90, 1, 0], { vfx_recipe_key: "basic_attack" }),
    makeRow(22, 3280, "down", "B", "A", "down", [0]),
  ];
  return {
    fight_id: "t155-rich",
    seed: "155",
    win_code: "A",
    ending: 0,
    duration_ms: 4000,
    side_a: {
      side: "A", person_id: "lang_hong_tieu", name: "Side A", realm_index: 3, portrait_path: null,
      element: "metal", hp_max: 300, qi_max: 150, hp_end: 140, qi_end: 90, dealt: 380, healed: 0, ward_paid: 120, down: false, fled: false,
    },
    side_b: {
      side: "B", person_id: "so_ngoc_ho", name: "Side B", realm_index: 3, portrait_path: null,
      element: "fire", hp_max: 300, qi_max: 150, hp_end: 0, qi_end: 60, dealt: 160, healed: 0, ward_paid: 80, down: true, fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: ["basic_attack", "fire_palm"],
    sfx_cue_keys: [],
  };
}

describe("T-155 Part 1: Uniform multi-mode fight shader branches", () => {
  it("replaces multi-mode mask sums with uniform if/else-if branches in fields.ts, strokes_and_proj.ts & shaders/index.ts", () => {
    for (const [name, src] of [
      ["VFX_AURA_COLUMN_FRAG", VFX_AURA_COLUMN_FRAG],
      ["VFX_IMPACT_BLOOM_FRAG", VFX_IMPACT_BLOOM_FRAG],
      ["VFX_ENERGY_BOLT_FRAG", VFX_ENERGY_BOLT_FRAG],
      ["VFX_DAO_ARRAY_FRAG", VFX_DAO_ARRAY_FRAG],
    ] as const) {
      assertBalancedGlsl(name, src);
      assert.equal(/1\.0\s*-\s*step\(\s*0\.5\s*,\s*abs\(\s*uMode/.test(src), false, `${name} must not sum masked uMode calls`);
    }

    assert.match(VFX_AURA_COLUMN_FRAG, /int mode = int\(floor\(uMode \+ 0\.5\)\);/);
    for (let m = 0; m <= 5; m += 1) {
      assert.match(VFX_AURA_COLUMN_FRAG, new RegExp(`mode == ${m}\\b`), `aura column missing branch for mode ${m}`);
    }
    assert.match(VFX_IMPACT_BLOOM_FRAG, /if \(reduced > 0\.5\)/);
    for (let m = 0; m <= 2; m += 1) {
      assert.match(VFX_IMPACT_BLOOM_FRAG, new RegExp(`mode == ${m}\\b`), `impact bloom missing branch for mode ${m}`);
    }
    for (let m = 0; m <= 3; m += 1) {
      assert.match(VFX_ENERGY_BOLT_FRAG, new RegExp(`mode == ${m}\\b`), `energy bolt missing branch for mode ${m}`);
    }
    assert.equal(/\bow0\b|\bmw0\b/.test(VFX_DAO_ARRAY_FRAG), false, "dao array must branch instead of Gaussian-summing all motifs");
    assert.match(VFX_DAO_ARRAY_FRAG, /if \(outerMode == 0\)/);
    assert.match(VFX_DAO_ARRAY_FRAG, /if \(motifMode == 0\)/);
  });
});

describe("T-155 Part 2: Living Voronoi/FBM guards & halved smear taps (preserving T-016 caps)", () => {
  it("guards Voronoi/FBM evaluations in living_fx_shaders.ts while keeping T-016 capPremul & zero flicker", () => {
    for (const [name, src] of [
      ["LIVING_WARD_SHELL_FRAG", LIVING_WARD_SHELL_FRAG],
      ["LIVING_SHARDS_FRAG", LIVING_SHARDS_FRAG],
      ["LIVING_BAGUA_FRAG", LIVING_BAGUA_FRAG],
      ["LIVING_PIECE_FRAG", LIVING_PIECE_FRAG],
      ["LIVING_REALM_PRESENCE_FRAG", LIVING_REALM_PRESENCE_FRAG],
      ["LIVING_FIGHTER_FRAG", LIVING_FIGHTER_FRAG],
      ["LIVING_BOSS_FRAG", LIVING_BOSS_FRAG],
    ] as const) {
      assertBalancedGlsl(name, src);
    }

    // Ward shell: uniform early-out + uniform uLow > 0.01 Voronoi crack guard + inside > 0.001 fbm guard
    assert.match(LIVING_WARD_SHELL_FRAG, /if \(uRaise <= 0\.001 \|\| uShatter >= 0\.07\)/);
    assert.match(LIVING_WARD_SHELL_FRAG, /if \(uLow > 0\.01\)[\s\S]*?cell\(hd \* 5\.0/);
    assert.match(LIVING_WARD_SHELL_FRAG, /inside > 0\.001 \? fbm\(/);
    assert.match(LIVING_WARD_SHELL_FRAG, /uRaise < 0\.999 \? \(vnoise\(/);

    // Bagua, Piece, Realm Presence guards
    assert.match(LIVING_BAGUA_FRAG, /if \(uOpacity <= 0\.001\)/);
    assert.match(LIVING_BAGUA_FRAG, /fogW > 0\.001 \? fogW \* \(0\.35 \+ 0\.65 \* fbm\(/);
    assert.match(LIVING_PIECE_FRAG, /\(solid \+ halo\) > 0\.001 \? fbm\(/);
    assert.match(LIVING_PIECE_FRAG, /farA > 0\.001 \? fbm\(/);
    assert.match(LIVING_REALM_PRESENCE_FRAG, /if \(uOpacity <= 0\.001 \|\| uBrightness <= 0\.001\)/);
    assert.match(LIVING_REALM_PRESENCE_FRAG, /if \(edgeGuard <= 0\.001\)/);
    assert.match(LIVING_REALM_PRESENCE_FRAG, /if \(env \* riseFade > 0\.001\)/);
    assert.match(LIVING_REALM_PRESENCE_FRAG, /if \(cloudEnv > 0\.001 \|\| heartEnv > 0\.001\)/);
    assert.match(LIVING_REALM_PRESENCE_FRAG, /if \(rayEnv > 0\.001\)/);

    // T-016 premult RGB cap & <3Hz crack shimmer preserved
    for (const [name, src] of [
      ["ward", LIVING_WARD_SHELL_FRAG],
      ["shards", LIVING_SHARDS_FRAG],
      ["realm", LIVING_REALM_PRESENCE_FRAG],
    ] as const) {
      const outputs = [...src.matchAll(/fragColor\s*=\s*(.+);/g)].map((m) => m[1]!);
      assert.ok(
        outputs.length > 0 && outputs.every((o) => /^vec4\(0\.0\)$/.test(o) || /^vec4\(capPremul\(.+, a\), a\)$/.test(o)),
        `${name}: premult cap broken: ${outputs.join(" | ")}`,
      );
    }
    assert.match(LIVING_REALM_PRESENCE_FRAG, /clamp\(alpha \* vis,\s*0\.0,\s*0\.52\)/);

    // Living fighter: halved smear taps (5 instead of 10) + FBM/Voronoi guards
    assert.match(LIVING_FIGHTER_FRAG, /for \(int i = 1; i <= 5; i\+\+\)/);
    assert.equal(/for \(int i = 1; i <= 10; i\+\+\)/.test(LIVING_FIGHTER_FRAG), false);
    assert.match(LIVING_FIGHTER_FRAG, /max\(uFrostStrength, max\(uBurnStrength, uPoisonStrength\)\) > 0\.001/);
    assert.match(LIVING_FIGHTER_FRAG, /if \(c\.a > 0\.001 && rimBase > 0\.001\)/);
    assert.match(LIVING_FIGHTER_FRAG, /if \(c\.a > 0\.001 && veinMask > 0\.001\)/);
    assert.match(LIVING_FIGHTER_FRAG, /if \(uHasOutside > 0\.5 && frame > 0\.001 && c\.a < 0\.999 && d0 < rng\)/);

    // Living boss: Voronoi/FBM guards
    assert.match(LIVING_BOSS_FRAG, /if \(reach \* onBody > 0\.001\)[\s\S]*?splitVoronoi\(/);
    assert.match(LIVING_BOSS_FRAG, /uHasStorm > 0\.5 \|\| uGone > 0\.001/);
  });

  it("RC-W6BT155-02: non-uniform aura branch in LIVING_FIGHTER_FRAG uses explicit-LOD sampleTopDownLod(uOutside, ..., 0.0)", () => {
    const auraBranchStart = LIVING_FIGHTER_FRAG.indexOf("if (uHasOutside > 0.5 && frame > 0.001 && c.a < 0.999 && d0 < rng)");
    const auraBranchEnd = LIVING_FIGHTER_FRAG.indexOf("for (int i = 0; i < 3; i++)", auraBranchStart);
    assert.ok(auraBranchStart > 0 && auraBranchEnd > auraBranchStart, "aura branch bounds must be found");
    const auraBranch = LIVING_FIGHTER_FRAG.slice(auraBranchStart, auraBranchEnd);
    assert.equal(/sampleTopDown\(\s*uOutside\b/.test(auraBranch), false, "non-uniform aura branch must not call implicit-LOD sampleTopDown(uOutside, ...)");
    assert.equal((auraBranch.match(/sampleTopDownLod\(\s*uOutside\b/g) ?? []).length, 2, "non-uniform aura branch must use sampleTopDownLod(uOutside, ..., 0.0) in both uQiRise arms");
  });

  it("RC-W6BT155-04: Tier 1 alpha in LIVING_REALM_PRESENCE_FRAG matches env * riseFade guard exactly", () => {
    assert.match(LIVING_REALM_PRESENCE_FRAG, /alpha\s*=\s*env\s*\*\s*ribbons\s*\*\s*riseFade\s*\*\s*0\.15;/);
  });
});

describe("T-155 Part 3: Zero mid-fight material.needsUpdate", () => {
  it("contains zero material.needsUpdate assignments in fight_scene_stage.ts and fight_scene_layers.ts", () => {
    const stageSrc = readWeb("render/fight/fight_scene_stage.ts");
    const layersSrc = readWeb("render/fight/fight_scene_layers.ts");
    assert.equal(/\.needsUpdate\s*=\s*true/.test(stageSrc), false, "fight_scene_stage.ts must have zero needsUpdate");
    const layerNeeds = [...layersSrc.matchAll(/(\w+)\.needsUpdate\s*=\s*true/g)].map((m) => m[1]!);
    assert.ok(
      layerNeeds.every((id) => id === "tex" || id === "instanceMatrix" || id === "colorAttr" || id === "phaseAttr" || id === "useTexAttr"),
      `unexpected material needsUpdate in fight_scene_layers.ts: ${layerNeeds.join(", ")}`,
    );
  });

  it("keeps material.version strictly constant across mid-fight blend & texture swaps", () => {
    const scope = new ResourceScope();
    try {
      const bank = createFightMeshBank(scope, new Scene());
      const allMats = [
        ...bank.mats.values(),
        ...bank.boltMats,
        ...bank.projSpriteMats,
        ...bank.statusAuraMats.A,
        ...bank.statusAuraMats.B,
        bank.companionMat,
        bank.xianxiaRigMat,
        bank.tribVortexMat,
        bank.tribPillarMat,
        bank.tribSealMat,
        bank.particleMat,
      ];
      const versionsBefore = new Map(allMats.map((m) => [m, m.version]));

      const tex1 = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
      const tex2 = scope.own(new DataTexture(new Uint8Array([200, 180, 120, 255]), 1, 1, RGBAFormat, UnsignedByteType));
      const pb = buildRichPlayback();
      const pbStartFrame = evalFightFrame(pb, vfxRecipes, 1050, { reducedMotion: false });
      const statusCompFrame = evalFightFrame(pb, vfxRecipes, 900, { reducedMotion: false });

      const runStage = (f: typeof pbStartFrame, rm: boolean, tex: DataTexture) =>
        applyStageAndForegroundShaders({
          bank, f, sideAPos: { x: -3.55, y: 0 }, sideBPos: { x: 3.55, y: 0 },
          cardScale: 1, cardFramePx: new Vector2(220, 300), elapsedSeconds: 1.2,
          reducedMotion: rm, colorblind: false, koActive: false,
          ensureTex: () => tex, aspectOf: () => 2 / 3, sizeOf: () => [128, 192],
        });

      // Toggle propBurn AdditiveBlending <-> NormalBlending repeatedly
      const livePbFrame = { ...pbStartFrame, flashAdmitted: true };
      runStage(livePbFrame, false, tex1);
      assert.equal(bank.mats.get("propBurn")?.blending, AdditiveBlending);
      runStage({ ...pbStartFrame, flashAdmitted: false, flashIntensity: 0 }, false, tex2);
      assert.equal(bank.mats.get("propBurn")?.blending, NormalBlending);
      runStage(livePbFrame, true, tex1);
      assert.equal(bank.mats.get("propBurn")?.blending, NormalBlending);
      runStage(livePbFrame, false, tex2);
      assert.equal(bank.mats.get("propBurn")?.blending, AdditiveBlending);

      // Swap textures on pre-seeded MeshBasicMaterials (status auras, companion, tribulation sprites)
      applyStatusAurasAndCompanion(bank, statusCompFrame, () => tex1, { x: -3.55, y: 0 }, { x: 3.55, y: 0 }, 1, 1.0, false);
      applyStatusAurasAndCompanion(bank, statusCompFrame, () => tex2, { x: -3.55, y: 0 }, { x: 3.55, y: 0 }, 1, 1.1, false);
      assert.equal(bank.companionMat.map, tex2);

      const tribFrame = {
        ...livePbFrame,
        tribulation: {
          ...livePbFrame.tribulation,
          active: true,
          vortexUrl: "/v.webp",
          vortexOpacity: 0.8,
          pillarUrl: "/p.webp",
          pillarOpacity: 0.8,
          sealUrl: "/s.webp",
          sealOpacity: 0.8,
        },
      };
      applyXianxiaAndTribulation(bank, tribFrame, () => tex1, () => tex1, () => 1);
      applyXianxiaAndTribulation(bank, tribFrame, () => tex2, () => tex2, () => 1);
      assert.equal(bank.tribVortexMat.map, tex2);
      assert.equal(bank.tribPillarMat.map, tex2);
      assert.equal(bank.tribSealMat.map, tex2);

      for (const m of allMats) {
        assert.equal(m.version, versionsBefore.get(m), "mid-fight material.version must never increment");
      }
    } finally {
      scope.dispose();
    }
  });
});

describe("T-155 Part 4: Đạo Đồ node_mesh sorted by (drawRank, sheetIndex, denseIndex)", () => {
  it("groups instances contiguously by sheetIndex within each drawRank tier on synthetic and shipped 8,066-node graphs", () => {
    const scope = new ResourceScope();
    try {
      const fbTex = scope.createDataTexture(new Uint8Array(4), 1, 1, RGBAFormat, UnsignedByteType);
      // 12 synthetic nodes spanning multiple ranks & interleaved sheets (3, 0, 2, 1, 3, 0...)
      const n = 12;
      const kinds = new Uint8Array([
        NODE_KIND_SMALL, NODE_KIND_SMALL, NODE_KIND_SMALL, NODE_KIND_SMALL,
        NODE_KIND_NOTABLE, NODE_KIND_NOTABLE, NODE_KIND_NOTABLE, NODE_KIND_NOTABLE,
        NODE_KIND_ROAD, NODE_KIND_ROAD, NODE_KIND_KEYSTONE, NODE_KIND_START,
      ]);
      const rawIds = new Int32Array(Array.from({ length: n }, (_, i) => 1000 + i));
      const payload: GraphScenePayload = {
        mode: "main", id: "t155_sort", nodeCount: n, edgeCount: 0,
        rawIds, denseByRaw: new Map(Array.from({ length: n }, (_, i) => [1000 + i, i])),
        posX: new Float32Array(n), posY: new Float32Array(n),
        kindCodes: kinds, areaCodes: new Uint8Array(n), glyphCodes: new Uint8Array(n),
        clusterIds: new Int32Array(n), flags: new Uint8Array(n),
        names: Array.from({ length: n }, (_, i) => `N${i}`), areas: Array.from({ length: n }, () => "el:hoa"),
        edgeFromDense: new Int32Array(0), edgeToDense: new Int32Array(0),
        edgeMotifRgb: null, edgeArcCenters: null, edgeFlags: new Uint8Array(0),
        adjOff: new Int32Array(n + 1), adjDst: new Int32Array(0),
        clusters: [], clusterIndexById: new Map(), nonKeystoneClusterCount: 0, keystoneClusterCount: 0,
        bounds: { minX: 0, maxX: 1, minY: 0, maxY: 1 }, startDenseIndex: 11,
      };
      const sheetByRaw = [3, 0, 2, 1, 2, 0, 3, 1, 3, 1, 2, 0];
      const atlas = new Map(sheetByRaw.map((sh, i) => [`k_${i}`, { sheetIndex: sh, x: 0, y: 0, size: 128 }]));
      const nodesMap = new Map(
        sheetByRaw.map((_, i) => [
          1000 + i,
          { iconKey: `k_${i}`, frameKind: "small", tintSrgb: [1, 1, 1] as const },
        ]),
      );
      const icons: DaoIconsCatalog = {
        sheets: [0, 1, 2, 3].map((i) => ({ file: `s${i}.webp`, url: `/s${i}.webp`, width: 2048, height: 2048 })),
        holeByFrame: { small: 0.307, notable: 0.307, keystone: 0.307, start: 0.307, road: 0.307 },
        atlas,
        nodes: nodesMap,
        keystones: [],
        effects: [],
        caps: [],
        notables: [],
        statc: [],
      };

      const nm = createNodeMesh(scope, payload, icons, fbTex);
      const kindAttr = nm.mesh.geometry.getAttribute("aNodeKind");
      const metaAttr = nm.mesh.geometry.getAttribute("aIconMeta");
      const rankOf = (kc: number, cap: number): number =>
        kc === NODE_KIND_START ? 5 : kc === NODE_KIND_KEYSTONE ? 4 : cap > 0.5 ? 3 : kc === NODE_KIND_NOTABLE ? 2 : kc === NODE_KIND_ROAD ? 0 : 1;

      let prevRank = -1;
      let prevSheet = -2;
      for (let i = 0; i < n; i += 1) {
        const r = rankOf(kindAttr.getX(i), metaAttr.getZ(i));
        const sh = metaAttr.getX(i);
        assert.ok(r >= prevRank, `rank regression at ${i}: ${r} < ${prevRank}`);
        if (r === prevRank) {
          assert.ok(sh >= prevSheet, `sheetIndex regression within rank ${r} at ${i}: ${sh} < ${prevSheet}`);
        }
        prevRank = r;
        prevSheet = sh;
      }

      // Shipped 8,066-node graph + real icons.json: verify sheet transitions drop dramatically and order is exact
      const mapJson = readData<{
        nodes: Array<{ id: number; x: number; y: number; kind?: string; area?: string; cluster?: number; name?: string }>;
        edges: Array<[number, number]>;
      }>("assets/data/dao_do_map.json");
      const iconsRaw = readData<unknown>("assets/icons/dao_do/game/icons.json");
      const realIcons = parseIconsCatalog(iconsRaw);
      assert.ok(realIcons.sheets.length > 0);
      const realPayload = buildMainGraphPayload({
        baseline: "v5", map_sha256: "t155", node_count: mapJson.nodes.length, edge_count: mapJson.edges.length,
        node_ids: mapJson.nodes.map((nd) => nd.id), node_x: mapJson.nodes.map((nd) => nd.x), node_y: mapJson.nodes.map((nd) => nd.y),
        node_kinds: mapJson.nodes.map((nd) => nd.kind ?? "small"), node_areas: mapJson.nodes.map((nd) => nd.area ?? "el:hoa"),
        node_clusters: mapJson.nodes.map((nd) => nd.cluster ?? 0), node_flags: mapJson.nodes.map(() => 0),
        node_names: mapJson.nodes.map((nd) => nd.name ?? ""),
        edge_from: mapJson.edges.map((e) => e[0]), edge_to: mapJson.edges.map((e) => e[1]),
        cluster_ids: [], cluster_cx: [], cluster_cy: [], cluster_radii: [], cluster_is_keystone: [],
        non_keystone_cluster_count: 0, keystone_cluster_count: 0,
      });
      const realNm = createNodeMesh(scope, realPayload, realIcons, fbTex);
      const rk = realNm.mesh.geometry.getAttribute("aNodeKind");
      const rm = realNm.mesh.geometry.getAttribute("aIconMeta");
      let sheetTransitions = 0;
      prevRank = -1;
      prevSheet = -2;
      for (let i = 0; i < realPayload.nodeCount; i += 1) {
        const r = rankOf(rk.getX(i), rm.getZ(i));
        const sh = rm.getX(i);
        assert.ok(r >= prevRank);
        if (r === prevRank) assert.ok(sh >= prevSheet);
        if (i > 0 && sh !== prevSheet) sheetTransitions += 1;
        prevRank = r;
        prevSheet = sh;
      }
      // At most 6 rank tiers * 5 distinct sheet codes (-1..3) = 30 sheet transitions across 8,066 nodes!
      assert.ok(sheetTransitions <= 30, `expected <= 30 sheet transitions across 8,066 nodes, got ${sheetTransitions}`);
    } finally {
      scope.dispose();
    }
  });
});

describe("T-155 Part 5: Monotonic per-side timeline cursors & FightScene dirty-frame guard", () => {
  it("matches stateless evalFightFrame bit-for-bit across forward play, backward scrub & random seeks in O(N) rows", () => {
    const pb = buildRichPlayback();
    const cursor = new FightTimelineCursor();
    const baseOpts = {
      reducedMotion: false,
      playbackSpeed: 1,
      sideAX: -3.55,
      sideBX: 3.55,
      sideAY: 0.02,
      sideBY: 0.02,
      visibleHalfX: 6.6,
      visibleHalfY: 3.7,
    };

    // 1. Strict forward play (81 ticks: 0..4000ms step 50ms) -> every row processed ONCE (O(N) total!)
    for (let t = 0; t <= 4000; t += 50) {
      const opts = { ...baseOpts, elapsedSeconds: t / 1000 };
      const expected = evalFightFrame(pb, vfxRecipes, t, opts);
      const actual = evalFightFrame(pb, vfxRecipes, t, { ...opts, cursor });
      assert.deepEqual(actual, expected, `forward mismatch at t=${t}ms`);
    }
    const afterFwd = cursor.getStats();
    assert.equal(afterFwd.rowsProcessedTotal, pb.log_rows.length, "each row must be processed exactly once on forward play");
    assert.equal(afterFwd.resetCount, 0);

    // 2. Same-tMs query with changed viewport/reducedMotion -> zero extra row processing & exact parity
    const sameOpts = { ...baseOpts, sideAX: -4.2, reducedMotion: true, elapsedSeconds: 4.0 };
    assert.deepEqual(
      evalFightFrame(pb, vfxRecipes, 4000, { ...sameOpts, cursor }),
      evalFightFrame(pb, vfxRecipes, 4000, sameOpts),
    );
    assert.equal(cursor.getStats().rowsProcessedTotal, pb.log_rows.length);

    // 3. Backward scrub & random seek -> clean resets & 100% bit-exact parity
    const seeks = [2600, 1200, 250, 3260, 0, 1750, 620, 3900, 450, 2100];
    let expectedResets = 0;
    let prevT = 4000;
    for (const t of seeks) {
      if (t < prevT) expectedResets += 1;
      prevT = t;
      const opts = { ...baseOpts, elapsedSeconds: t / 1000 };
      const expected = evalFightFrame(pb, vfxRecipes, t, opts);
      const actual = evalFightFrame(pb, vfxRecipes, t, { ...opts, cursor });
      assert.deepEqual(actual, expected, `seek mismatch at t=${t}ms`);
    }
    assert.equal(cursor.getStats().resetCount, expectedResets);

    // 4. Unsorted log_rows fallback parity
    const shuffledPb: FightPlaybackView = { ...pb, log_rows: [...pb.log_rows].reverse() };
    const unsortedCursor = new FightTimelineCursor();
    for (const t of [500, 1500, 3300, 700]) {
      assert.deepEqual(
        unsortedCursor.scan(shuffledPb, vfxRecipes, t, { x: -3.55, y: 0 }, { x: 3.55, y: 0 }, 6.6, 3.7, false, false),
        scanFightTimeline(shuffledPb, vfxRecipes, t, { x: -3.55, y: 0 }, { x: 3.55, y: 0 }, 6.6, 3.7, false, false),
      );
    }
  });

  it("maintains exact per-side LivingTimelineCursors parity for flying blades and formation rings", () => {
    const pb = buildRichPlayback();
    const cursors = new LivingTimelineCursors();
    cursors.bind(pb, vfxRecipes);
    const nodesA = [{ n: 1, pos: [0, 0] as const, artId: "basic_attack" }];
    const nodesB = [{ n: 2, pos: [1, 0] as const, artId: "fire_palm" }];

    for (const t of [0, 200, 600, 1200, 3200, 4000, 900, 100, 3500]) {
      assert.deepEqual(cursors.queryRingFireEvents("A", t, nodesA), collectRingFireEvents(pb, "A", t, nodesA));
      assert.deepEqual(cursors.queryRingFireEvents("B", t, nodesB), collectRingFireEvents(pb, "B", t, nodesB));
    }

    // Blade launch cursor forward & backward seek
    const mkBlade = (element: string) => ({
      tier: 1, group: "arms", element, archetype: "single_slash", duration_ms: 600,
      accent_hue_shift: 0, scale: 1, ribbon: false, domain_mask: "", hit_stop_ms: 0, shake_px: 0, beats: [],
    });
    const bladeBundle: VfxRecipesBundle = {
      schema_version: 1, archetypes: [], special: {}, talismans: {}, wards: {}, tribulation_bosses: {},
      arts: { slash_kim: mkBlade("kim"), slash_hoa: mkBlade("hoa") },
    };
    const bladePb: FightPlaybackView = {
      ...pb,
      log_rows: [
        makeRow(0, 500, "art", "A", "B", "slash_kim", [0], { vfx_recipe_key: "slash_kim" }),
        makeRow(1, 1400, "art", "A", "B", "slash_hoa", [0], { vfx_recipe_key: "slash_hoa" }),
        makeRow(2, 900, "art", "B", "A", "slash_hoa", [0], { vfx_recipe_key: "slash_hoa" }),
      ],
    };
    cursors.bind(bladePb, bladeBundle);
    assert.equal(cursors.queryBladeLaunch("A", 400), null);
    assert.equal(cursors.queryBladeLaunch("A", 600)?.elem, "kim");
    assert.equal(cursors.queryBladeLaunch("A", 1500)?.elem, "hoa");
    assert.equal(cursors.queryBladeLaunch("A", 600)?.elem, "kim");
    assert.equal(cursors.queryBladeLaunch("B", 800), null);
    assert.equal(cursors.queryBladeLaunch("B", 1000)?.elem, "hoa");
    assert.equal(cursors.queryBladeLaunch("B", 200), null);
  });

  it("evaluates FightScene.applyFrameState once per dirty frame and resets cursor cleanly on backward seek", () => {
    const scope = new ResourceScope();
    try {
      const pb = buildRichPlayback();
      const fightScene = new FightScene();
      const threeScene = new Scene();
      const cam = new PerspectiveCamera(42, 16 / 9, 0.1, 100);
      fightScene.mount(scope, threeScene, cam);
      fightScene.setPlayback(pb, vfxRecipes);

      // Forward tick: setTimeMs evaluates once, subsequent update(0, 0) (renderOnce(0)) skips duplicate eval!
      const c0 = fightScene.getApplyFrameStateCount();
      fightScene.setTimeMs(500);
      assert.equal(fightScene.getApplyFrameStateCount(), c0 + 1);
      fightScene.update(0, 0);
      assert.equal(fightScene.getApplyFrameStateCount(), c0 + 1, "update(0) right after setTimeMs must not re-evaluate");
      fightScene.setTimeMs(500);
      assert.equal(fightScene.getApplyFrameStateCount(), c0 + 1, "duplicate setTimeMs must not re-evaluate");

      // Reduced motion paused ticks: zero wasted evaluations!
      fightScene.setReducedMotion(true);
      const cCalm = fightScene.getApplyFrameStateCount();
      for (let i = 0; i < 10; i += 1) {
        fightScene.update(1 / 60, i / 60);
      }
      assert.equal(fightScene.getApplyFrameStateCount(), cCalm, "calm paused update() ticks must skip redundant applyFrameState");

      // Forward play through the fight advances cursor monotonically with zero resets
      fightScene.setReducedMotion(false);
      for (let t = 600; t <= 3500; t += 200) {
        fightScene.setTimeMs(t);
      }
      assert.equal(fightScene.getTimelineCursorStats().resetCount, 0);
      assert.equal(fightScene.getTimelineCursorStats().rowsProcessedTotal, pb.log_rows.length);

      // Backward seek resets cursor cleanly and matches stateless evalFightFrame
      fightScene.setTimeMs(400);
      assert.equal(fightScene.getTimelineCursorStats().resetCount, 1);
      assert.equal(fightScene.latestFrame()?.tMs, 400);
      assert.equal(fightScene.latestFrame()?.sideAHp, evalFightFrame(pb, vfxRecipes, 400, { reducedMotion: false }).sideAHp);

      fightScene.dispose();
    } finally {
      scope.dispose();
    }
  });

  it("RC-W6BT155-01A: setFormationDiagram refreshes pulses, feed orbs & requests render under Calm Mode and dt=0", () => {
    const scope = new ResourceScope();
    try {
      const reg = new FighterRegistry();
      reg.loadFromObject(fightersManifest);
      const pb: FightPlaybackView = {
        ...buildRichPlayback(),
        log_rows: [
          makeRow(0, 100, "art", "A", "B", "basic_attack", [0, 300, 140], { vfx_recipe_key: "basic_attack" }),
        ],
      };
      const fightScene = new FightScene();
      let requestRenders = 0;
      fightScene.attachHost({
        requestRender: () => {
          requestRenders += 1;
          fightScene.update(0, 0);
        },
      } as Partial<WebGLHost> as WebGLHost);
      const root = new Scene();
      const cam = new PerspectiveCamera(42, 16 / 9, 0.1, 100);
      fightScene.mount(scope, root, cam);
      fightScene.setFighterRegistry(reg);
      fightScene.setPlayback(pb, vfxRecipes);
      assert.deepEqual(fightScene.getSideModes(), { A: "living", B: "living" });
      fightScene.setReducedMotion(true);
      fightScene.setTimeMs(160);

      const overlays: Array<{ mesh: Mesh; mat: ShaderMaterial }> = [];
      root.traverse((obj) => {
        if (obj instanceof Mesh && obj.material instanceof ShaderMaterial && obj.material.fragmentShader === FORMATION_OVERLAY_FRAG) {
          overlays.push({ mesh: obj, mat: obj.material });
        }
      });
      overlays.sort((a, b) => a.mesh.position.x - b.mesh.position.x);
      assert.equal(overlays.length, 2);
      const overlayA = overlays[0]!;
      assert.ok(overlayA.mesh.position.x < 0, "Side A formation overlay must be on the left");

      const diagram = {
        nodes: [
          { n: 1, pos: [-0.5, 0] as const, artId: "basic_attack" },
          { n: 2, pos: [0.5, 0] as const, artId: "fire_palm" },
        ],
        links: [{ kind: "feed" as const, a: 1, b: 2, seconds: 0.6 }],
      };

      const countBefore = fightScene.getApplyFrameStateCount();
      requestRenders = 0;
      fightScene.setFormationDiagram("A", diagram);
      fightScene.update(1 / 60, 1 / 60);

      assert.equal(fightScene.getApplyFrameStateCount(), countBefore + 1, "Calm Mode setFormationDiagram must evaluate exactly once");
      assert.equal(requestRenders, 1, "setFormationDiagram must schedule a host redraw");
      assert.equal(overlayA.mat.uniforms["uPulseCount"]?.value, 1, "Side A pulse count must update immediately");
      assert.equal(overlayA.mat.uniforms["uOrbCount"]?.value, 1, "Side A feed orb count must update immediately");
      const pulsesCalm = overlayA.mat.uniforms["uPulses"]?.value as Vector4[];
      assert.ok((pulsesCalm[0]?.z ?? 0) > 0.5, `expected lit node pulse > 0.5, got ${pulsesCalm[0]?.z}`);

      // Repeat with reducedMotion = false & paused update(0, 0)
      fightScene.setReducedMotion(false);
      fightScene.setFormationDiagram("A", {});
      assert.equal(overlayA.mat.uniforms["uPulseCount"]?.value, 0);
      assert.equal(overlayA.mat.uniforms["uOrbCount"]?.value, 0);

      const countBeforeZero = fightScene.getApplyFrameStateCount();
      requestRenders = 0;
      fightScene.setFormationDiagram("A", diagram);
      fightScene.update(0, 0);
      assert.equal(fightScene.getApplyFrameStateCount(), countBeforeZero + 1, "dt=0 setFormationDiagram must evaluate exactly once");
      assert.equal(requestRenders, 1);
      assert.equal(overlayA.mat.uniforms["uPulseCount"]?.value, 1);
      assert.equal(overlayA.mat.uniforms["uOrbCount"]?.value, 1);
      const pulsesZero = overlayA.mat.uniforms["uPulses"]?.value as Vector4[];
      assert.ok((pulsesZero[0]?.z ?? 0) > 0.5);

      fightScene.dispose();
    } finally {
      scope.dispose();
    }
  });

  it("RC-W6BT155-01B: async open_tex + weapon_tex arrival upgrades airborne blade under Calm Mode", async () => {
    const g = globalThis as { Image?: unknown; document?: unknown };
    const orig = { Image: g.Image, document: g.document };
    const pendingLoads: Array<() => void> = [];
    g.document = { createElement: () => ({ width: 1, height: 1, getContext: () => null }) };
    g.Image = class {
      naturalWidth = 16;
      naturalHeight = 16;
      onload: (() => void) | null = null;
      onerror: (() => void) | null = null;
      set src(_v: string) {
        pendingLoads.push(() => this.onload?.());
      }
    };
    const scope = new ResourceScope();
    try {
      const reg = new FighterRegistry();
      reg.loadFromObject(fightersManifest);
      const pb: FightPlaybackView = {
        ...buildRichPlayback(),
        log_rows: [
          makeRow(0, 500, "art", "A", "B", "basic_attack", [0, 300, 140], { vfx_recipe_key: "basic_attack" }),
        ],
      };
      const fightScene = new FightScene();
      let requestRenders = 0;
      fightScene.attachHost({
        requestRender: () => {
          requestRenders += 1;
          fightScene.update(0, 0);
        },
      } as Partial<WebGLHost> as WebGLHost);
      const root = new Scene();
      const cam = new PerspectiveCamera(42, 16 / 9, 0.1, 100);
      fightScene.mount(scope, root, cam);
      fightScene.setFighterRegistry(reg);
      fightScene.setPlayback(pb, vfxRecipes);
      assert.deepEqual(fightScene.getSideModes(), { A: "living", B: "living" });
      fightScene.setReducedMotion(true);
      fightScene.setTimeMs(700);

      const pieceMeshes: Array<{ mesh: Mesh; mat: ShaderMaterial }> = [];
      root.traverse((obj) => {
        if (obj instanceof Mesh && obj.material instanceof ShaderMaterial && obj.material.fragmentShader === LIVING_PIECE_FRAG) {
          pieceMeshes.push({ mesh: obj, mat: obj.material });
        }
      });
      const airborne = pieceMeshes.filter((p) => p.mesh.visible);
      assert.equal(airborne.length, 1, "Side A flying blade must be airborne at tMs=700");
      const pieceA = airborne[0]!;
      assert.equal(pieceA.mat.uniforms["uProceduralBlade"]?.value, 1, "before open_tex loads, blade must render as procedural projection");
      assert.ok(pendingLoads.length > 0, "expected deferred async living fighter texture loads");

      requestRenders = 0;
      while (pendingLoads.length > 0) {
        const fn = pendingLoads.shift()!;
        fn();
      }
      await new Promise((r) => setTimeout(r, 20));
      fightScene.update(1 / 60, 1 / 60);

      assert.equal(pieceA.mat.uniforms["uProceduralBlade"]?.value, 0, "Calm Mode renderCallback must refresh airborne blade to loaded weapon_tex");
      assert.ok(requestRenders > 0, "async texture load must request a redraw");
      fightScene.dispose();
    } finally {
      scope.dispose();
      if (orig.Image === undefined) delete g.Image; else g.Image = orig.Image;
      if (orig.document === undefined) delete g.document; else g.document = orig.document;
    }
  });

  it("RC-W6BT155-03: FightScene.frame tracks scalar viewport changes across clamped same-aspect resizes & resets on remount", () => {
    const scope = new ResourceScope();
    try {
      const pb = buildRichPlayback();
      const fightScene = new FightScene();
      const root = new Scene();
      const cam = new PerspectiveCamera(42, 320 / 700, 0.1, 100);
      let curW = 320;
      let curH = 700;
      const fakeCanvas = {
        addEventListener: () => {},
        removeEventListener: () => {},
      } as Partial<HTMLCanvasElement> as HTMLCanvasElement;
      const fakeRenderer = {
        domElement: fakeCanvas,
        getSize: (target: Vector2) => target.set(curW, curH),
        render: () => {},
      } as Partial<WebGLRenderer> as WebGLRenderer;

      fightScene.mount(scope, root, cam);
      fightScene.setPlayback(pb, vfxRecipes);
      fightScene.setReducedMotion(true);
      fightScene.setTimeMs(500);

      const wards: Array<{ mesh: Mesh; mat: ShaderMaterial }> = [];
      root.traverse((obj) => {
        if (obj instanceof Mesh && obj.material instanceof ShaderMaterial && obj.material.fragmentShader === VFX_WARD_MANDALA_FRAG) {
          wards.push({ mesh: obj, mat: obj.material });
        }
      });
      wards.sort((a, b) => a.mesh.position.x - b.mesh.position.x);
      assert.equal(wards.length, 2);
      const wardA = wards[0]!;
      const readFramePx = () => {
        const v = wardA.mat.uniforms["uFrameSize"]?.value as Vector2;
        return [Math.round(v.x), Math.round(v.y)] as const;
      };

      fightScene.frame(fakeRenderer, root, cam);
      assert.deepEqual(readFramePx(), [79, 105]);

      const cSteady = fightScene.getApplyFrameStateCount();
      fightScene.frame(fakeRenderer, root, cam);
      assert.equal(fightScene.getApplyFrameStateCount(), cSteady, "steady viewport frame() must skip redundant applyFrameState");

      // Clamped same-aspect resize: 320x700 -> 352x770 (exact same aspect ratio, cardFramePx changes!)
      curW = 352;
      curH = 770;
      const cResize = fightScene.getApplyFrameStateCount();
      fightScene.frame(fakeRenderer, root, cam);
      assert.equal(fightScene.getApplyFrameStateCount(), cResize + 1, "clamped same-aspect resize must re-apply frame state");
      assert.deepEqual(readFramePx(), [87, 116]);

      // Remount at the SAME 352x770 viewport must still trigger initial layout applyFrameState (scalars reset on dispose/mount)
      fightScene.dispose();
      const scope2 = new ResourceScope();
      try {
        const root2 = new Scene();
        fightScene.mount(scope2, root2, cam);
        fightScene.setReducedMotion(true);
        fightScene.setTimeMs(500);
        const cRemount = fightScene.getApplyFrameStateCount();
        fightScene.frame(fakeRenderer, root2, cam);
        assert.equal(fightScene.getApplyFrameStateCount(), cRemount + 1, "remounted FightScene must reset cached viewport scalars");
        fightScene.dispose();
      } finally {
        scope2.dispose();
      }
    } finally {
      scope.dispose();
    }
  });
});
