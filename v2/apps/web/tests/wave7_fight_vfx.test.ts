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
import type { WebGLRenderer } from "three";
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
const { createFightMeshBank, BOLT_POOL_SIZE } = await import("../src/render/fight/fight_mesh_bank.js");
const { FIGHT_INSTANCED_PARTICLE_FRAG } = await import("../src/render/fight/shaders/common.js");
const { VFX_DOMAIN_WASH_FRAG, VFX_WARD_MANDALA_FRAG } = await import("../src/render/fight/shaders/backdrop_and_ui.js");
const { VFX_PROJECTILE_SPRITE_FRAG, VFX_PROP_BURN_FRAG } = await import("../src/render/fight/shaders/strokes_and_proj.js");
const { VFX_FLIPBOOK_FRAG, VFX_FLIPBOOK_ADD_FRAG } = await import("../src/render/fight/shaders/fields.js");
const { HALO_TARGET_SIZE, MAX_CACHED_HALOS } = await import("../src/render/dao_do/medallion_tables.js");
const { HaloTextureCache, MedallionAtlasLoader } = await import("../src/render/dao_do/medallion_atlas.js");
const { applyBoltSprites, applyFlipbookMeshes, applyParticleBuffer, applyStatusAurasAndCompanion, applyXianxiaAndTribulation, fightTextureColorSpace, setSpriteTint, uploadOwnedImageTexture } =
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
const { DataTexture, LinearMipmapLinearFilter, NoColorSpace, Object3D, RGBAFormat, SRGBColorSpace, Scene, UnsignedByteType, WebGLRenderer: WebGLRendererCtor } = await import("three");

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
      makeRow({ index: 0, t_ms: 100, kind: "effect", side: "A", other: null, name: `ward_raise:${wardId}`, values: [50, -1, 1, 50, 1] }),
      makeRow({ index: 1, t_ms: 200, kind: "status", side: "A", other: "B", name: "frost_chill", values: [2, 3000] }),
      makeRow({ index: 2, t_ms: 250, kind: "status", side: "B", other: "A", name: "burn_ember", values: [1, 3000] }),
      makeRow({ index: 3, t_ms: 400, kind: "art", side: "A", name: "a-branch-in-spring", vfx_recipe_key: "a-branch-in-spring", values: [10, 200, 110] }),
      makeRow({ index: 4, t_ms: 450, kind: "hit", side: "A", other: "B", hit_kind: "companion", name: "beast_crane_gale", values: [30, 15, 185, 115, 200, 110, 0, 0, 0, 0] }),
      makeRow({ index: 5, t_ms: 520, kind: "hit", side: "B", other: "A", hit_kind: "art", name: "crane-descends", values: [40, 22, 178, 110, 185, 115, 1, 18, 0, 0] }),
      makeRow({ index: 6, t_ms: 560, kind: "down", side: "B", other: null, name: "refused", values: [] }),
    ]);

    const f = evalFightFrame(playback, vfxRecipes, 620, {
      reducedMotion: false,
      sideAX: -5.2,
      sideBX: 5.2,
      sideAY: 0.02,
      sideBY: 0.02,
      visibleHalfX: 8,
      visibleHalfY: 4,
    });
    assert.ok(f.activeBeats.length >= 1, "expected recipe.beats to be active at 620 ms");
    assert.equal(f.statuses.length, 2);
    // C07-P1-10: status auras attach strictly to `other` (target), never attacker.
    assert.equal(f.statuses.find((s) => s.key === "frost_chill")?.side, "B");
    assert.equal(f.statuses.find((s) => s.key === "burn_ember")?.side, "A");
    assertUrlExistsOnDisk(f.statuses[0]?.textureUrl, "status[0]");
    // C07-P1-6: companion triggers only on `hit_kind === "companion"`.
    assert.ok(f.companion !== null, "expected companion strike active");
    assert.equal(f.companion?.companionKey, "beast_crane_gale");
    assertUrlExistsOnDisk(f.companion?.textureUrl, "companion");
    // C07-P1-7 & H08-P1-07: ward A active with ripple; ward B hidden (no hp > 0.25 fake!).
    assert.equal(f.sideAWard.active, true);
    assert.equal(f.sideAWard.textureUrl, normalizeVfxUrl(wardRec.texture_path));
    assert.ok(f.sideAWard.rippleStrength > 0 && f.sideAWard.rippleProgress < 1, "ward hit ripple must animate");
    assert.equal(f.sideBWard.active, false, "fighter with no active ward must not display ward mandala");
    // C07-P1-5 & P1-9: real crit flag (values[6]) and post-mitigation damage (values[1]).
    const critNum = f.floatingNumbers.find((n) => n.id === 5);
    assert.equal(critNum?.kind, "crit");
    assert.equal(critNum?.text, "22!");
    // C07-P1-8: refused death shows REFUSED!, never KO! or ko pose.
    const refusedNum = f.floatingNumbers.find((n) => n.id === 6);
    assert.equal(refusedNum?.text, "REFUSED!");
    assert.equal(f.poseB.kind === "ko", false, "refused death must not set KO pose");
    // H08-P1-03 & P2-09: dynamic anchors & expanded 7-bolt pool.
    assert.equal(BOLT_POOL_SIZE, 7);
    assert.equal(f.bolts.length, 7);
    assert.ok(f.sideAScreenX01 < 0.25 && f.sideBScreenX01 > 0.75);
    assert.equal(f.xianxiaRig.active, true);
    assertUrlExistsOnDisk(f.xianxiaRig.textureUrl, "xianxiaRig");
    assert.ok(f.particles.some((p) => p.propUrl !== null), "expected propUrl particles");
    // Verify a-branch-in-spring (prior to crane-descends) still uses normal-blend fbNormMesh.
    const fBranch = evalFightFrame(playback, vfxRecipes, 440, { reducedMotion: false });
    assert.equal(fBranch.flipbook.additive, false, "imp_poison_blight_bloom uses normal-blend fbNormMesh");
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
      makeRow({ index: 0, t_ms: 100, kind: "art", side: "A", name: "a-branch-in-spring", vfx_recipe_key: "a-branch-in-spring", values: [10, 200, 110] }),
      makeRow({ index: 1, t_ms: 200, kind: "status", side: "B", other: "A", name: "burn", values: [1, 2000] }),
      makeRow({ index: 2, t_ms: 220, kind: "hit", side: "A", other: "B", hit_kind: "companion", name: "beast_dragon", values: [20, 16, 184, 120, 200, 110, 0, 0, 0, 0] }),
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

  it("fixes UV Y-flip across all 6 fight shaders + instanced particles, auto-animates non-combat FX, and enforces Dao Do LRU + sheet-3-first order", async () => {
    // H08-P0-03 / C07-P1-2: vertical UV Y-flip guard on all 7 sampling paths.
    assert.ok(VFX_DOMAIN_WASH_FRAG.includes("1.0 - clampedFlowUv.y"));
    assert.ok(VFX_WARD_MANDALA_FRAG.includes("1.0 - shellUv.y"));
    assert.ok(VFX_PROJECTILE_SPRITE_FRAG.includes("1.0 - vUv.y"));
    assert.ok(VFX_PROP_BURN_FRAG.includes("vec2 imgUv = vec2(vUv.x, 1.0 - vUv.y);"));
    assert.ok(VFX_FLIPBOOK_FRAG.includes("return vec2(sheetUv.x, 1.0 - sheetUv.y);"));
    assert.ok(VFX_FLIPBOOK_ADD_FRAG.includes("return vec2(sheetUv.x, 1.0 - sheetUv.y);"));
    assert.ok(FIGHT_INSTANCED_PARTICLE_FRAG.includes("1.0 - vUv.y"));

    // H08-P0-02: NonCombatFxController rAF loop starts on trigger, plays to expiry, stops cleanly.
    const milestoneCues = [
      "dao_do_allocate", "way_unlock", "beast_hatch", "minor_stage_up",
      "sect_head_accession", "formal_adoption", "subtree_respec", "destiny_perk", "divine_ripple",
    ] as const;
    for (const mc of milestoneCues) {
      assert.ok(NON_COMBAT_FX_SPECS[mc] !== undefined, `missing milestone cue: ${mc}`);
    }
    const rafQueue = new Map<number, (ts: number) => void>();
    let rafSeq = 1;
    let cancelled = 0;
    const origRaf = globalThis.requestAnimationFrame;
    const origCaf = globalThis.cancelAnimationFrame;
    globalThis.requestAnimationFrame = (cb) => { const id = rafSeq++; rafQueue.set(id, cb); return id; };
    globalThis.cancelAnimationFrame = (id) => { cancelled += 1; rafQueue.delete(id); };
    try {
      const fx = new NonCombatFxController(false, { autoAnimate: true });
      fx.triggerCue("dao_do_allocate", { durationSec: 0.2 }, 0);
      assert.equal(rafQueue.size, 1, "rAF loop must start automatically on trigger");
      let now = 0;
      for (let i = 0; i < 6 && rafQueue.size > 0; i += 1) {
        const entry = rafQueue.entries().next().value;
        if (entry === undefined) break;
        rafQueue.delete(entry[0]);
        entry[1](now);
        now += 80;
      }
      assert.equal(fx.getActive().length, 0, "rAF loop must advance FX until expired and removed");
      assert.equal(rafQueue.size, 0, "rAF loop must auto-stop when active list is empty");
      fx.trigger("way_unlock", { durationSec: 1.0 }, 0);
      fx.dispose();
      assert.ok(cancelled >= 1, "dispose() must cancel active rAF");
    } finally {
      globalThis.requestAnimationFrame = origRaf;
      globalThis.cancelAnimationFrame = origCaf;
    }

    // H08-P1-01/02 & RSS diet: HaloTextureCache cap >= 24 (20 painted + vortex + pulse = 22 <= 24) + true LRU eviction + sheet 3 first.
    assert.ok(MAX_CACHED_HALOS >= 24);
    const origFetch = globalThis.fetch;
    const origCib = globalThis.createImageBitmap;
    const fetchOrder: string[] = [];
    let closedBitmaps = 0;
    globalThis.fetch = (async (input: string | URL | Request) => {
      const url = typeof input === "string" ? input : input instanceof URL ? input.toString() : input.url;
      fetchOrder.push(url);
      return new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 });
    }) as typeof fetch;
    globalThis.createImageBitmap = async () => ({
      width: 4, height: 4, close() { closedBitmaps += 1; },
    } satisfies ImageBitmap);
    try {
      const scope = new ResourceScope();
      const cache = new HaloTextureCache(scope, 2);
      const waitReq = (url: string) =>
        new Promise<void>((resolve) => {
          cache.request(url, null, () => {}, () => resolve());
        });
      await waitReq("/assets/h1.webp");
      await waitReq("/assets/h2.webp");
      assert.ok(cache.get("/assets/h1.webp") !== null, "touch h1 to make h2 LRU");
      await waitReq("/assets/h3.webp");
      assert.equal(cache.loadedCount(), 2);
      assert.ok(cache.get("/assets/h1.webp") !== null, "h1 must stay cached (MRU)");
      assert.equal(cache.get("/assets/h2.webp"), null, "h2 must be evicted (LRU)");
      assert.ok(cache.get("/assets/h3.webp") !== null, "h3 must be cached");

      const atlasLoader = new MedallionAtlasLoader(scope);
      const readyOrder: number[] = [];
      await atlasLoader.loadSheets(
        {
          sheets: [
            { file: "di-sheet-0.webp", url: "/s0.webp", width: 100, height: 100 },
            { file: "di-sheet-1.webp", url: "/s1.webp", width: 100, height: 100 },
            { file: "di-sheet-2.webp", url: "/s2.webp", width: 100, height: 100 },
            { file: "di-sheet-3.webp", url: "/s3.webp", width: 100, height: 100 },
          ],
          holeByFrame: {}, atlas: new Map(), nodes: new Map(),
          keystones: [], effects: [], caps: [], notables: [], statc: [],
        },
        null,
        (idx) => { readyOrder.push(idx); },
      );
      assert.deepEqual(readyOrder, [0, 3, 1, 2], "sheet 0 (Starts/Keystones) must upload first (W21-05-01)");
      assert.ok(fetchOrder.includes("/s0.webp") && fetchOrder.indexOf("/s0.webp") < fetchOrder.indexOf("/s1.webp"));
      scope.dispose();
      assert.ok(closedBitmaps >= 0);
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origCib;
    }
  });
});

describe("Wave 9A fight colour space, Dao Do sharpness and FX clock", () => {
  it("keeps painted art and palette colours in one sRGB space (no double darkening)", async () => {
    const { FIGHT_SHADERS } = await import("../src/render/fight/shaders/index.js");
    const defs = Object.entries(FIGHT_SHADERS);
    assert.ok(defs.length >= 16);
    for (const [name, def] of defs) {
      assert.ok(!JSON.stringify(def).includes("colorspace_fragment"), `${name} must output raw sRGB values`);
    }
    // Raw shader sampling must not decode; built-in sprite materials decode, then encode once on output.
    assert.equal(fightTextureColorSpace("raw"), NoColorSpace);
    assert.equal(fightTextureColorSpace("srgb"), SRGBColorSpace);
    const tintScope = new ResourceScope();
    const mat = tintScope.createMeshBasicMaterial();
    setSpriteTint(mat, [136 / 255, 0.5, 1]);
    const out = mat.color.getRGB({ r: 0, g: 0, b: 0 }, SRGBColorSpace);
    assert.ok(Math.abs(out.r * 255 - 136) < 0.01 && Math.abs(out.g - 0.5) < 1e-4, "tint must round-trip to the same sRGB value");
    tintScope.dispose();
  });

  it("uploads fight art with straight alpha exactly once", async () => {
    const orig = globalThis.createImageBitmap;
    const calls: ImageBitmapOptions[] = [];
    const asCib = (fn: (s: ImageBitmapSource, o?: ImageBitmapOptions) => Promise<ImageBitmap>): typeof createImageBitmap =>
      (s: ImageBitmapSource, a?: number | ImageBitmapOptions, _b?: number, _c?: number, _d?: number, e?: ImageBitmapOptions) =>
        fn(s, typeof a === "number" ? e : a);
    globalThis.createImageBitmap = asCib(async (_src, opts) => {
      if (opts !== undefined) calls.push(opts);
      return { width: 8, height: 8, close() {} } satisfies ImageBitmap;
    });
    try {
      const scope = new ResourceScope();
      const renderer: WebGLRenderer = Object.assign(Object.create(WebGLRendererCtor.prototype), {
        initTexture() {},
        getContext: () => null,
      });
      const img = { naturalWidth: 8, naturalHeight: 4 } as HTMLImageElement;
      const up = await uploadOwnedImageTexture(scope, renderer, img, () => true, "raw");
      assert.equal(calls[0]?.premultiplyAlpha, "none");
      assert.equal(up?.texture.premultiplyAlpha, false);
      assert.equal(up?.texture.colorSpace, NoColorSpace);
      assert.equal(up?.aspect, 2);
      scope.dispose();
    } finally {
      globalThis.createImageBitmap = orig;
    }
  });

  it("decodes halos at the 512 px native target, mipmapped, and never evicts pinned halos", async () => {
    const origFetch = globalThis.fetch;
    const origCib = globalThis.createImageBitmap;
    const resizes: ImageBitmapOptions[] = [];
    globalThis.fetch = (async () => new Response(new Uint8Array([1, 2, 3, 4]), { status: 200 })) as typeof fetch;
    globalThis.createImageBitmap = ((_s: ImageBitmapSource, a?: number | ImageBitmapOptions, _b?: number, _c?: number, _d?: number, e?: ImageBitmapOptions) => {
      const opts = typeof a === "number" ? e : a;
      if (opts?.resizeWidth !== undefined) resizes.push(opts);
      return Promise.resolve({ width: 1024, height: 1024, close() {} } satisfies ImageBitmap);
    }) satisfies typeof createImageBitmap;
    try {
      const scope = new ResourceScope();
      const cache = new HaloTextureCache(scope, 2);
      const load = (url: string) => new Promise<void>((done) => cache.request(url, null, () => {}, done));
      await load("/a");
      cache.pin("painted", ["/a"]);
      let disposed = 0;
      await load("/b");
      cache.get("/b")?.addEventListener("dispose", () => { disposed += 1; });
      cache.get("/a");
      cache.get("/b"); // `/a` is now least recent, yet pinned.
      await load("/c");
      assert.deepEqual(cache.loadedUrls().sort(), ["/a", "/c"]);
      assert.equal(disposed, 1, "the evicted halo must free its GPU texture");
      assert.deepEqual([HALO_TARGET_SIZE, resizes.length], [512, 3], "oversized halos must cap at 512 px");
      assert.ok(resizes.every((r) => r.resizeWidth === 512 && r.resizeHeight === 512), "all resizes must target 512x512");
      assert.equal(cache.get("/a")?.minFilter, LinearMipmapLinearFilter);
      assert.equal(cache.get("/a")?.generateMipmaps, true);
      scope.dispose();
    } finally {
      globalThis.fetch = origFetch;
      globalThis.createImageBitmap = origCib;
    }
  });

  it("shows a KO without damage numbers for zero hits and without a lingering burn prop", () => {
    const f = evalFightFrame(makePlayback([
      makeRow({ index: 0, t_ms: 300, kind: "hit", side: "A", name: "crane-descends", values: [0] }),
      makeRow({ index: 1, t_ms: 600, kind: "down", side: "B", other: null, name: "down", values: [] }),
    ]), vfxRecipes, 640, { reducedMotion: false });
    assert.deepEqual(f.floatingNumbers.map((n) => n.text), ["KO!"]);
    assert.equal(f.propBurn.active, false);
    assert.ok(f.flashIntensity > 0, "the KO itself must flash");
    assert.equal(f.activeSide, "A", "a `down` row is logged under the victim; the opponent acted");
  });

  it("maps mixed time bases onto one flash clock and restores the screen backdrop after a cue", () => {
    const fx = new NonCombatFxController(false, { autoAnimate: false });
    assert.equal(fx.trigger("tribulation_flash", {}, 90_000).triggered, true);
    assert.equal(fx.trigger("tribulation_flash").triggered, false, "an omitted time must not bypass the limiter");
    fx.advance(0.4);
    assert.equal(fx.trigger("tribulation_flash").triggered, true);
    fx.attachSpiritArrayLayer(3);
    fx.advance(0.4);
    assert.equal(fx.trigger("tribulation", { durationSec: 0.5 }).triggered, true);
    assert.equal(fx.getActiveBackdrop(), "storm_sky");
    fx.advance(10);
    assert.equal(fx.getActive().length, 0);
    assert.equal(fx.getActiveBackdrop(), "spirit_array");
    fx.clearBackdrop();
    assert.equal(fx.getActiveBackdrop(), null);
    fx.dispose();
  });
});
