/**
 * Wave 7B-2 Fight VFX & Non-Combat 7-Flipbook parity test suite.
 *
 * Executed via Node 22 native type-stripping (`node --test tests/wave7_fight_vfx.test.ts`):
 * - verifies EVERY referenced texture / flipbook / ward / prop / xianxia / tribulation /
 *   status aura / companion / beast / insect / tribulation-portrait URL exists on disk (0 404s)
 * - verifies `evalFightFrame` reads `recipe.beats`, `statuses`, `companion`, `wards[].texture_path`,
 *   `tribulation_bosses`, `bolts[0..3]`, `xianxiaRig`, `propUrl`, and `flipbook.additive`
 * - verifies `applyFlipbookMeshes` activates `fbNormMesh` when `additive === false`
 * - verifies `applyParticleBuffer` binds `p.propUrl` and flips `uHasTexture = 1`
 * - verifies ALL 7 non-combat flipbooks & 11 screen cues in `non_combat_fx.ts`
 * - verifies photosensitive `<= 3 flash/s` cap and `reducedMotion` calm behavior
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

// Resolve `.js` sibling specifiers to `.ts` under Node 22 type-stripping.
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
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const vfxRecipesPath = path.join(repoRoot, "assets/data/vfx_recipes.json");
const vfxRecipes = JSON.parse(fs.readFileSync(vfxRecipesPath, "utf8")) as VfxRecipesBundle;

const {
  COMPANION_TEXTURE_PATHS,
  LAYER_FLIPBOOK_PATHS,
  PROP_TEXTURE_PATHS,
  STATUS_AURA_PATHS,
  TRIBULATION_FLIPBOOK_PATHS,
  TRIBULATION_TEXTURE_PATHS,
  WARD_SHELL_PATHS,
  XIANXIA_RIG_TEXTURE_PATHS,
  isAdditiveFlipbookUrl,
  normalizeVfxUrl,
  resolveXianxiaRigTextureUrl,
} = await import("../src/render/fight/archetypes.js");
const {
  BEAST_PORTRAIT_SLUGS,
  INSECT_ICON_SLUGS,
  TRIBULATION_BOSS_PORTRAIT_SLUGS,
  resolveBeastPortraitUrl,
  resolveFighterPortraitCandidates,
  resolveInsectIconUrl,
  resolveTribulationPortraitUrl,
} = await import("../src/render/fight/portrait_resolver.js");
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { applyBoltSprites, applyFlipbookMeshes, applyParticleBuffer, applyStatusAurasAndCompanion, applyXianxiaAndTribulation } =
  await import("../src/render/fight/fight_scene_layers.js");
const { lookupTribulationRecipe, lookupWardRecipe } = await import("../src/render/fight/vfx_recipes_loader.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const {
  NON_COMBAT_FLIPBOOKS,
  NON_COMBAT_FLIPBOOK_URLS,
  NON_COMBAT_FX_SPECS,
  NonCombatFxController,
  computeFlipbookFrame,
  sampleFxEnvelope,
} = await import("../src/render/fx/non_combat_fx.js");
const { DataTexture, Object3D, RGBAFormat, Scene, UnsignedByteType } = await import("three");

function assertUrlExistsOnDisk(url: string | null | undefined, label: string): void {
  assert.ok(typeof url === "string" && url.startsWith("/assets/"), `${label}: invalid URL ${String(url)}`);
  const rel = url.slice(1);
  const full = path.join(repoRoot, rel);
  assert.ok(fs.existsSync(full), `${label}: missing file on disk -> ${rel}`);
}

function makeRow(overrides: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">): LogRowDto {
  return {
    other: overrides.side === "A" ? "B" : "A",
    hit_kind: "elem",
    values: [25],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...overrides,
  };
}

function makePlayback(rows: LogRowDto[], overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  return {
    fight_id: "test-fight",
    seed: "42",
    win_code: "A",
    ending: 0,
    duration_ms: 4000,
    side_a: {
      side: "A", person_id: "p_a", name: "Lin Xuan", realm_index: 2, portrait_path: null,
      element: "metal", hp_max: 200, qi_max: 120, hp_end: 140, qi_end: 60,
      dealt: 180, healed: 20, ward_paid: 30, down: false, fled: false,
    },
    side_b: {
      side: "B", person_id: "p_b", name: "Foe", realm_index: 2, portrait_path: null,
      element: "thunder", hp_max: 200, qi_max: 120, hp_end: 0, qi_end: 10,
      dealt: 60, healed: 0, ward_paid: 20, down: true, fled: false,
    },
    log_rows: rows,
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
    ...overrides,
  };
}

describe("Wave 7B-2 disk asset verification (zero 404s)", () => {
  it("verifies all 27 props, 14 xianxia rigs, 8 status auras, 8 companions, 10 wards, 3 tribulation overlays, and 15 trib_* flipbooks", () => {
    assert.equal(Object.keys(PROP_TEXTURE_PATHS).length, 27);
    assert.equal(Object.keys(XIANXIA_RIG_TEXTURE_PATHS).length, 14);
    assert.equal(Object.keys(STATUS_AURA_PATHS).length, 8);
    assert.equal(Object.keys(COMPANION_TEXTURE_PATHS).length, 8);
    assert.equal(Object.keys(WARD_SHELL_PATHS).length, 10);
    assert.equal(Object.keys(TRIBULATION_TEXTURE_PATHS).length, 3);
    assert.equal(Object.keys(TRIBULATION_FLIPBOOK_PATHS).length, 15);

    for (const [group, dict] of [
      ["props", PROP_TEXTURE_PATHS],
      ["xianxia", XIANXIA_RIG_TEXTURE_PATHS],
      ["status_auras", STATUS_AURA_PATHS],
      ["companions", COMPANION_TEXTURE_PATHS],
      ["wards", WARD_SHELL_PATHS],
      ["tribulation", TRIBULATION_TEXTURE_PATHS],
      ["trib_flipbooks", TRIBULATION_FLIPBOOK_PATHS],
      ["layer_flipbooks", LAYER_FLIPBOOK_PATHS],
    ] as const) {
      for (const [k, url] of Object.entries(dict)) {
        assertUrlExistsOnDisk(url, `${group}.${k}`);
      }
    }
  });

  it("verifies every vfx_recipes.json ward texture_path, tribulation_bosses tex, and non-combat flipbook", () => {
    assert.equal(Object.keys(vfxRecipes.wards).length, 57);
    for (const [wardId, ward] of Object.entries(vfxRecipes.wards)) {
      assertUrlExistsOnDisk(normalizeVfxUrl(ward.texture_path), `ward[${wardId}]`);
    }
    assert.equal(Object.keys(vfxRecipes.tribulation_bosses).length, 23);
    for (const [bossId, boss] of Object.entries(vfxRecipes.tribulation_bosses)) {
      assertUrlExistsOnDisk(normalizeVfxUrl(boss.vortex_tex), `trib[${bossId}].vortex_tex`);
      assertUrlExistsOnDisk(normalizeVfxUrl(boss.seal_tex), `trib[${bossId}].seal_tex`);
      assertUrlExistsOnDisk(normalizeVfxUrl(boss.pillar_tex), `trib[${bossId}].pillar_tex`);
      assertUrlExistsOnDisk(normalizeVfxUrl(boss.flipbook), `trib[${bossId}].flipbook`);
      assertUrlExistsOnDisk(normalizeVfxUrl(boss.secondary_projectile), `trib[${bossId}].secondary_projectile`);
    }
    assert.equal(NON_COMBAT_FLIPBOOK_URLS.length, 7);
    for (const [key, url] of Object.entries(NON_COMBAT_FLIPBOOKS)) {
      assertUrlExistsOnDisk(url, `non_combat.${key}`);
    }
  });

  it("verifies all 16 beast portraits, 8 insect icons, and 30 tribulation boss portraits", async () => {
    assert.equal(BEAST_PORTRAIT_SLUGS.length, 16);
    assert.equal(INSECT_ICON_SLUGS.length, 8);
    assert.equal(TRIBULATION_BOSS_PORTRAIT_SLUGS.length, 30);

    for (const slug of BEAST_PORTRAIT_SLUGS) {
      assertUrlExistsOnDisk(resolveBeastPortraitUrl(slug), `beast.${slug}`);
    }
    for (const slug of INSECT_ICON_SLUGS) {
      assertUrlExistsOnDisk(resolveInsectIconUrl(slug), `insect.${slug}`);
    }
    for (const slug of TRIBULATION_BOSS_PORTRAIT_SLUGS) {
      const base = slug.replace(/__p2$/, "");
      const phase: 1 | 2 = slug.endsWith("__p2") ? 2 : 1;
      assertUrlExistsOnDisk(resolveTribulationPortraitUrl(base, phase), `trib_portrait.${slug}`);
    }
    const beastCand = await resolveFighterPortraitCandidates({
      side: "B", name: "Bạch Hổ Vương", realmIndex: 2, portraitPath: null, entityId: "beast:bach_ho_vuong",
    });
    assert.equal(beastCand[0], "/assets/portraits/beasts/bach_ho_vuong.webp");
    const insectCand = await resolveFighterPortraitCandidates({
      side: "B", name: "Thiết Khải Trùng", realmIndex: 1, portraitPath: null, entityId: "colony:thiet_khai",
    });
    assert.equal(insectCand[0], "/assets/icons/insects/thiet_khai.png");
    const tribCand = await resolveFighterPortraitCandidates({
      side: "B", name: "Kim Lôi Tôn", realmIndex: 4, portraitPath: null, entityId: "tk_kim_loi_ton", phase: 2,
    });
    assert.equal(tribCand[0], "/assets/portraits/tribulation/tk_kim_loi_ton__p2.webp");
  });
});

describe("Wave 7B-2 evalFightFrame multi-beat, wards, bolts, statuses, companion, xianxia, and tribulation", () => {
  it("reads recipe.beats, statuses, companion, data-driven wards, all 4 bolts, and xianxia rig", () => {
    const wardId = "blade-edge-hiding-veil";
    const wardRec = lookupWardRecipe(vfxRecipes, wardId);
    assert.ok(wardRec !== null && wardRec.texture_path !== undefined);

    const playback = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "tal_ward", side: "A", name: wardId, values: [40] }),
      makeRow({ index: 1, t_ms: 200, kind: "status", side: "A", name: "burn_ember", values: [] }),
      makeRow({ index: 2, t_ms: 250, kind: "status", side: "B", name: "frost_chill", values: [] }),
      makeRow({ index: 3, t_ms: 400, kind: "art", side: "A", name: "a-branch-in-spring", vfx_recipe_key: "a-branch-in-spring", values: [] }),
      makeRow({ index: 4, t_ms: 450, kind: "art", side: "A", name: "beast_crane_gale", values: [15] }),
    ]);

    const f = evalFightFrame(playback, vfxRecipes, 620, { reducedMotion: false });
    assert.ok(f.activeBeats.length >= 1, "expected recipe.beats to be active at 620 ms");
    assert.equal(f.statuses.length, 2);
    assertUrlExistsOnDisk(f.statuses[0]?.textureUrl, "status[0]");
    assert.ok(f.companion !== null, "expected companion strike active");
    assertUrlExistsOnDisk(f.companion?.textureUrl, "companion");
    assert.equal(f.sideAWard.textureUrl, normalizeVfxUrl(wardRec.texture_path));
    assert.equal(f.bolts.length, 4);
    assert.ok(f.bolts.filter((b) => b.spriteUrl !== null).length === 4, "all 4 bolts carry spriteUrl");
    assert.equal(f.xianxiaRig.active, true);
    assertUrlExistsOnDisk(f.xianxiaRig.textureUrl, "xianxiaRig");
    assert.ok(f.particles.some((p) => p.propUrl !== null), "expected propUrl particles");
    assert.equal(f.flipbook.additive, false, "imp_poison_blight_bloom uses normal-blend fbNormMesh");
  });

  it("wires tribulation_bosses vortex/seal/pillar/flipbook/secondary_projectile and all 14 xianxia keys", () => {
    const tribPlayback = makePlayback(
      [makeRow({ index: 0, t_ms: 300, kind: "art", side: "B", name: "tribulation_strike", vfx_recipe_key: "tribulation_strike", values: [50] })],
      {
        side_b: {
          side: "B", person_id: "tk_kim_loi_ton", name: "tk_kim_loi_ton", realm_index: 4,
          portrait_path: null, element: "thunder", hp_max: 400, qi_max: 200,
          hp_end: 150, qi_end: 100, dealt: 80, healed: 0, ward_paid: 0, down: false, fled: false,
        },
      },
    );
    const boss = lookupTribulationRecipe(vfxRecipes, "tk_kim_loi_ton");
    assert.ok(boss !== null);
    const f = evalFightFrame(tribPlayback, vfxRecipes, 620, { reducedMotion: false });
    assert.equal(f.isTribulation, true);
    assert.equal(f.tribulation.active, true);
    assert.equal(f.tribulation.bossId, "tk_kim_loi_ton");
    assert.equal(f.tribulation.vortexUrl, normalizeVfxUrl(boss.recipe.vortex_tex));
    assert.equal(f.tribulation.sealUrl, normalizeVfxUrl(boss.recipe.seal_tex));
    assert.equal(f.tribulation.pillarUrl, normalizeVfxUrl(boss.recipe.pillar_tex));
    assert.equal(f.tribulation.flipbookUrl, normalizeVfxUrl(boss.recipe.flipbook));
    assert.equal(f.tribulation.secondaryProjectileUrl, normalizeVfxUrl(boss.recipe.secondary_projectile));
    assert.equal(f.bolts[1]?.spriteUrl, normalizeVfxUrl(boss.recipe.secondary_projectile));

    const seenRigs = new Set(
      [
        "sword_fan", "furnace_crest", "jade_vine", "spirit_lantern", "talisman_fan",
        "frost_crown", "crane_gale", "phoenix_plume", "stone_stele", "thunder_drum",
        "guqin_chord", "temple_bell", "iron_chains", "hex_seal",
      ].map((k) => resolveXianxiaRigTextureUrl(k)),
    );
    assert.equal(seenRigs.size, 14, "expected all 14 distinct xianxia rig textures reachable");
  });

  it("activates fbNormMesh when additive === false and sets particleMat uHasTexture = 1 for propUrl", () => {
    const scope = new ResourceScope();
    const bank = createFightMeshBank(scope, new Scene());
    const fakeTex = scope.own(new DataTexture(new Uint8Array([255, 255, 255, 255]), 1, 1, RGBAFormat, UnsignedByteType));
    const ensureTex = (url: string | null) => (url !== null ? fakeTex : null);

    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "art", side: "A", name: "a-branch-in-spring", vfx_recipe_key: "a-branch-in-spring", values: [] }),
      makeRow({ index: 1, t_ms: 200, kind: "status", side: "A", name: "burn", values: [] }),
      makeRow({ index: 2, t_ms: 220, kind: "art", side: "A", name: "beast_dragon", values: [] }),
    ]);
    const f = evalFightFrame(pb, vfxRecipes, 480, { reducedMotion: false });
    assert.equal(f.flipbook.additive, false);
    assert.equal(isAdditiveFlipbookUrl(f.flipbook.url), false);

    applyFlipbookMeshes(bank, f, ensureTex, false);
    assert.equal(bank.meshes.get("flipbook")?.visible, true, "fbNormMesh must activate when additive === false");
    assert.equal(bank.meshes.get("flipbookAdd")?.visible, false);

    applyParticleBuffer(bank, f, ensureTex, new Object3D(), 0.5);
    assert.equal(bank.particleMat.uniforms["uHasTexture"]?.value, 1, "uHasTexture must flip to 1 when propUrl is present");
    assert.equal(bank.particleMat.uniforms["uTexture"]?.value, fakeTex);
    assert.ok(bank.particleUseTex.some((v) => v === 1), "textured prop instances must set aUseTex = 1");

    applyBoltSprites(bank, f, ensureTex, 0.5, 0);
    const activeSpriteCount = bank.projSpriteMeshes.filter((m) => m.visible).length;
    assert.ok(activeSpriteCount >= 1, "at least one projectile sprite mesh must be visible");

    applyStatusAurasAndCompanion(bank, f, ensureTex, { x: -4, y: 0 }, { x: 4, y: 0 }, 1, 0.5, false);
    assert.equal(bank.statusAuraMeshes.A[0]?.visible, true, "status aura mesh must be visible");
    assert.equal(bank.companionMesh.visible, true, "companion mesh must be visible");

    applyXianxiaAndTribulation(bank, f, ensureTex);
    assert.equal(bank.xianxiaRigMesh.visible, true, "xianxia rig sprite mesh must be visible");
    scope.dispose();
  });
});

describe("Wave 7B-2 non_combat_fx 7 flipbooks and screen cues", () => {
  it("covers all 11 required screen cues using all 7 real flipbooks with flash-rate cap and reducedMotion", () => {
    const requiredCues = [
      "breakthrough", "alchemy", "refining", "talisman", "tribulation",
      "abode_heal", "cultivation_surge", "heart_demon_clear", "harvest",
      "craft_masterwork", "succession",
    ] as const;
    const usedFlipbooks = new Set<string>();
    for (const cue of requiredCues) {
      const spec = NON_COMBAT_FX_SPECS[cue];
      assert.ok(spec !== undefined, `missing cue spec: ${cue}`);
      assertUrlExistsOnDisk(spec.flipbookUrl, `cue.${cue}`);
      if (spec.flipbookUrl !== null) usedFlipbooks.add(spec.flipbookUrl);
    }
    assert.equal(usedFlipbooks.size, 7, "all 7 real flipbooks must be wired across the 11 screen cues");

    const ctrl = new NonCombatFxController(false);
    const r1 = ctrl.triggerCue("tribulation", {}, 0);
    const r2 = ctrl.triggerCue("tribulation", {}, 100);
    const r3 = ctrl.triggerCue("talisman", {}, 350);
    const r4 = ctrl.triggerCue("breakthrough", {}, 700);
    const r5 = ctrl.triggerCue("tribulation", {}, 850);
    assert.deepEqual([r1.triggered, r2.triggered, r3.triggered, r4.triggered, r5.triggered], [true, false, true, true, false]);
    assert.ok(ctrl.getRecentFlashCount(900) <= 3);

    const frame0 = computeFlipbookFrame(0, 4, 4);
    const frameEnd = computeFlipbookFrame(1, 4, 4);
    assert.equal(frame0.frameIndex, 0);
    assert.equal(frameEnd.frameIndex, 15);

    const calm = ctrl.triggerCue("alchemy", { reducedMotion: true }, 1200);
    assert.equal(calm.triggered, true);
    const inst = ctrl.getActive().find((a) => a.id === calm.id);
    assert.ok(inst !== undefined);
    assert.equal(sampleFxEnvelope(inst).strobeAmplitude, 0);
    assert.equal(ctrl.getFlipbookFrame(calm.id ?? -1), null, "reducedMotion disables flipbook strobe");
    ctrl.dispose();
    assert.equal(ctrl.getActive().length, 0);
  });
});
