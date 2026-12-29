/**
 * Lane W1 Living Fighters WebGL2 Renderer, 8 GLSL3 Shaders & D1 Body-Attached Living FX Test Suite.
 *
 * Executed via Node 22 native type-stripping:
 *   `node --test v2/apps/web/tests/living_fighters_render.test.ts`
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
      if (fs.existsSync(candidate)) {
        return nextResolve(specifier.slice(0, -3) + ".ts", context);
      }
    }
    return nextResolve(specifier, context);
  },
});

import type { FightPlaybackView, FormationBoardView, LogRowDto } from "@ttd/bridge-types";
import { MathUtils, Mesh, NoColorSpace, PerspectiveCamera, Scene, ShaderMaterial, Texture, Vector2, Vector3 } from "three";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const livingDir = path.join(repoRoot, "v2/apps/web/src/render/fight/living");
const manifestPath = path.join(repoRoot, "assets/fighters/fighters.json");
const manifestJson: unknown = JSON.parse(fs.readFileSync(manifestPath, "utf8"));

const { FighterRegistry, clearSharedFighterRegistryCache, normalizeFighterAssetUrl, normalizeFighterStyleName, normalizeFighterStyleSetting } = await import("../src/render/fight/living/fighter_registry.js");
const { ALL_CANONICAL_ELEMENTS, WARD_CANONICAL_LOOKS, getLivingElementRamp, getLivingStatusColors, getWardProfile, normalizeLivingElement, normalizeWardLook, parseRootElements, resolveRealmTier } = await import("../src/render/fight/living/living_palette.js");
const { ALL_LIVING_SOCKETS, FighterSocketProvider, SCALE_BOSS, SCALE_CHIBI, SCALE_PAINTED, bendBossUv, bendLivingFighterUv, resolveSocketFallbackKey, solveBossPictureUv, solveLivingFighterPictureUv } = await import("../src/render/fight/living/socket_provider.js");
const { LIVING_BOSS_FRAG, LIVING_FIGHTER_FRAG, LIVING_MOTES_FRAG, LIVING_MOTES_VERT, LIVING_QUAD_VERT } = await import("../src/render/fight/living/shaders/living_fighter_shaders.js");
const { LIVING_BAGUA_FRAG, LIVING_PIECE_FRAG, LIVING_REALM_PRESENCE_FRAG, LIVING_SHARDS_FRAG, LIVING_SHARDS_VERT, LIVING_WARD_SHELL_FRAG } = await import("../src/render/fight/living/shaders/living_fx_shaders.js");
const { FORMATION_OVERLAY_FRAG } = await import("../src/render/fight/living/shaders/formation_ring_shaders.js");
const { LivingFighterVisual } = await import("../src/render/fight/living/living_fighter_visual.js");
const { BossFighterVisual } = await import("../src/render/fight/living/boss_fighter_visual.js");
const { MAX_CONCENTRIC_SHELLS, WARD_RAISE_DURATION, WardShellFx, resolveWardStyle } = await import("../src/render/fight/living/ward_shell_fx.js");
const { FormationRingFx, computeFormationPulseStrength } = await import("../src/render/fight/living/formation_ring_fx.js");
const { FORMATION_ELLIPSE_CY_RATIO } = await import("../src/render/fight/living/formation_ring_draw.js");
const { FlyingWeaponFx } = await import("../src/render/fight/living/flying_weapon_fx.js");
const { RealmPresenceFx, computeRealmBrightness } = await import("../src/render/fight/living/realm_presence_fx.js");
const { DEFEAT_SETTLE_SEC, LivingStageController, extractBodyStatusStrengths, isBladeArchetype, stepDefeatSettle } = await import("../src/render/fight/living/living_stage_controller.js");
const { collectRingFireEvents, computeStageWorldMetrics, perspectiveScale, resolveBossKeyForLook } = await import("../src/render/fight/living/living_stage_helpers.js");
const { scanWardShellsForSide } = await import("../src/render/fight/living/ward_shell_sync.js");
const { buildFormationDiagramData } = await import("../src/ui/windows/fight/fight_screen_helpers.js");
const { DUEL_HALF_X, DUEL_HALF_Y, evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { evaluateFightFlipbook } = await import("../src/render/fight/vfx_flipbook_eval.js");
const { createFightMeshBank } = await import("../src/render/fight/fight_mesh_bank.js");
const { applyFlipbookMeshes } = await import("../src/render/fight/fight_scene_layers.js");
const { projectWorldToScreen01 } = await import("../src/render/fight/persistent_layer.js");
const { withCustomFlipbookRecipe } = await import("../src/ui/debug/debug_fight_store.js");
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { PortraitCardVisual } = await import("../src/render/fight/fighter_visual.js");
const { clearVfxImageCache } = await import("../src/render/fight/vfx_recipes_loader.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");

function listTsFilesRecursive(dir: string): string[] {
  const out: string[] = [];
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, ent.name);
    if (ent.isDirectory()) out.push(...listTsFilesRecursive(full));
    else if (ent.name.endsWith(".ts")) out.push(full);
  }
  return out.sort();
}

function makeTestPlayback(overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  const rows: LogRowDto[] = [{ index: 0, t_ms: 100, kind: "art", side: "A", other: "B", name: "basic_attack", hit_kind: "elem", values: [30], vfx_recipe_key: "basic_attack", sfx_cue_key: null }];
  return {
    fight_id: "living-test", seed: "77", win_code: "A", ending: 0, duration_ms: 3000,
    side_a: { side: "A", person_id: "lang_hong_tieu", name: "Lăng Hồng Tiêu", realm_index: 3, portrait_path: "/assets/portraits/cast/lang_hong_tieu.webp", element: "fire", hp_max: 200, qi_max: 120, hp_end: 180, qi_end: 80, dealt: 200, healed: 0, ward_paid: 0, down: false, fled: false },
    side_b: { side: "B", person_id: "so_ngoc_ho", name: "Sở Ngọc Hồ", realm_index: 2, portrait_path: "/assets/portraits/cast/so_ngoc_ho.webp", element: "ice", hp_max: 200, qi_max: 120, hp_end: 0, qi_end: 10, dealt: 20, healed: 0, ward_paid: 0, down: true, fled: false },
    log_rows: rows, autopsy: [], missed_casts: [], vfx_recipe_keys: ["basic_attack"], sfx_cue_keys: [],
    ...overrides,
  };
}

describe("Lane W1: FighterRegistry & Real assets/fighters/fighters.json", () => {
  it("loads real fighters.json and verifies counts, res:// normalization, and style-strictness", () => {
    const reg = new FighterRegistry();
    assert.equal(reg.loadFromObject(manifestJson), true);
    assert.equal(reg.isLoaded(), true);

    const paintedKeys = reg.listFighterKeys("painted");
    const chibiKeys = reg.listFighterKeys("chibi");
    const tribKeys = reg.listBossKeys("tribulation");
    const beastKeys = reg.listBossKeys("beast");
    assert.equal(paintedKeys.length, 51, "expected 51 Style C painted fighters");
    assert.equal(chibiKeys.length, 2, "expected 2 Style A chibi fighters");
    assert.equal(tribKeys.length, 15, "expected 15 two-phase tribulation bosses");
    assert.equal(beastKeys.length, 16, "expected 16 single-phase spirit beasts");
    assert.equal(Object.keys(reg.getPlayerPresets()).length, 6, "expected 6 D7 player presets");
    assert.equal(reg.getDesignHeight("painted"), 290); assert.equal(reg.getDesignHeight("chibi"), 235);
    assert.equal(normalizeFighterStyleName("style_c"), "painted"); assert.equal(normalizeFighterStyleName("chibi"), "chibi");
    assert.equal(normalizeFighterStyleSetting("painted"), "style_c");

    // Style-strictness: never mix painted into chibi!
    assert.equal(reg.hasFighter("lang_hong_tieu", "painted"), true); assert.equal(reg.hasFighter("lang_hong_tieu", "chibi"), true);
    assert.equal(reg.hasFighter("mac_tam_phong", "painted"), true); assert.equal(reg.hasFighter("mac_tam_phong", "chibi"), false);
    assert.equal(reg.getFighterEntry("mac_tam_phong", "chibi"), null);

    // Every normalized path uses /assets/... (zero res://) and exists on disk.
    assert.equal(normalizeFighterAssetUrl("res://assets/fighters/painted/lang_hong_tieu.webp"), "/assets/fighters/painted/lang_hong_tieu.webp");
    for (const k of paintedKeys) {
      const entry = reg.getFighterEntry(k, "painted"); assert.ok(entry !== null);
      for (const u of [entry.tex, entry.sway_map, entry.outline_map, entry.open_tex, entry.weapon_tex]) {
        if (u.length === 0) continue;
        assert.ok(!u.includes("res://") && u.startsWith("/assets/"), `bad path in ${k}: ${u}`);
        assert.ok(fs.existsSync(path.join(repoRoot, u.slice(1))), `missing file on disk: ${u}`);
      }
    }
    for (const bk of tribKeys) {
      const b = reg.getBossEntry(bk);
      assert.ok(b !== null && b.storm_tex !== null, `tribulation boss ${bk} must have storm_tex`);
      assert.ok(fs.existsSync(path.join(repoRoot, b.lord_tex.slice(1))) && fs.existsSync(path.join(repoRoot, b.storm_tex.slice(1))));
    }
    for (const bk of beastKeys) {
      const b = reg.getBossEntry(bk);
      assert.ok(b !== null && b.storm_tex === null && fs.existsSync(path.join(repoRoot, b.lord_tex.slice(1))));
    }
    for (const preset of ["tan_tu_m", "tan_tu_f", "tong_mon_m", "tong_mon_f", "gia_toc_m", "gia_toc_f"]) {
      assert.ok(reg.resolvePlayerPreset(preset, "painted") !== null, `D7 preset ${preset} must resolve`);
    }
    // P2-10: word-boundary beast family matching ("thu" != "thuy", "ho" != "hoa")
    assert.equal(reg.resolveBossKey(["thuy_giao"]), "family_seal_aquatic"); assert.equal(reg.resolveBossKey(["hoa_dieu"]), "family_spirit_bird");
    assert.equal(reg.resolveBossKey(["bach_ho"]), "family_lynx_tiger"); assert.equal(reg.resolveBossKey(["linh_thu"]), "family_sable_marten");
    // P2-11: valid explicit preset lacking chibi returns null (never male default)
    assert.equal(reg.resolvePlayerPreset("tan_tu_f", "chibi"), null); assert.equal(reg.resolvePlayerPreset("mac_tam_phong", "chibi"), null);
  });
});

describe("Lane W1: Zero Eye-Overlay Static Guard & GLSL3 Validation", () => {
  it("contains zero eye-blink tokens across every file in living/**", () => {
    const files = listTsFilesRecursive(livingDir);
    assert.ok(files.length >= 11, `expected >= 11 files in living/, got ${files.length}`);
    const forbidden = new RegExp("bl" + "ink", "i");
    for (const file of files) {
      const text = fs.readFileSync(file, "utf8");
      assert.equal(forbidden.test(text), false, `forbidden token found in ${path.relative(repoRoot, file)}`);
    }
  });

  it("validates every WebGL2 GLSL3 shader (braces, GLSL3 syntax, out fragColor, realm alpha cap)", () => {
    const vertShaders = [["LIVING_QUAD_VERT", LIVING_QUAD_VERT], ["LIVING_MOTES_VERT", LIVING_MOTES_VERT], ["LIVING_SHARDS_VERT", LIVING_SHARDS_VERT]] as const;
    const fragShaders = [
      ["LIVING_FIGHTER_FRAG", LIVING_FIGHTER_FRAG], ["LIVING_BOSS_FRAG", LIVING_BOSS_FRAG], ["LIVING_MOTES_FRAG", LIVING_MOTES_FRAG],
      ["LIVING_WARD_SHELL_FRAG", LIVING_WARD_SHELL_FRAG], ["LIVING_SHARDS_FRAG", LIVING_SHARDS_FRAG], ["LIVING_BAGUA_FRAG", LIVING_BAGUA_FRAG],
      ["LIVING_PIECE_FRAG", LIVING_PIECE_FRAG], ["LIVING_REALM_PRESENCE_FRAG", LIVING_REALM_PRESENCE_FRAG], ["FORMATION_OVERLAY_FRAG", FORMATION_OVERLAY_FRAG],
    ] as const;
    const checkBalanced = (name: string, src: string): void => {
      let braces = 0; let parens = 0;
      for (const ch of src) {
        if (ch === "{") braces += 1; else if (ch === "}") braces -= 1; else if (ch === "(") parens += 1; else if (ch === ")") parens -= 1;
        assert.ok(braces >= 0 && parens >= 0, `${name}: unbalanced delimiter`);
      }
      assert.equal(braces, 0, `${name}: unclosed brace`);
      assert.equal(parens, 0, `${name}: unclosed paren`);
      for (const tok of [/\btexture2D\b/, /\bgl_FragColor\b/, /\bvarying\b/, /\battribute\b/]) assert.equal(tok.test(src), false, `${name}: GLSL1 forbidden`);
    };
    for (const [name, src] of vertShaders) checkBalanced(name, src);
    for (const [name, src] of fragShaders) {
      checkBalanced(name, src);
      assert.match(src, /out\s+vec4\s+fragColor\s*;/, `${name}: missing out vec4 fragColor`);
      assert.match(src, /fragColor\s*=/, `${name}: missing fragColor assignment`);
    }
    assert.match(LIVING_REALM_PRESENCE_FRAG, /clamp\(alpha \* vis,\s*0\.0,\s*0\.52\)/, "living_realm_presence must cap alpha <= 0.52");
    assert.match(FORMATION_OVERLAY_FRAG, /-q\.y \/ max\(0\.95 \* lit \* near, 1e-4\)/, "formation pillars never divide by zero");
  });
});

describe("Lane W1: LivingPalette", () => {
  it("resolves all 12 elements + phys, Okabe-Ito CB remaps, 10 ward styles, 5 realm tiers, and 1-3 roots", () => {
    assert.equal(ALL_CANONICAL_ELEMENTS.length, 13);
    assert.equal(normalizeLivingElement("Hỏa"), "hoa"); assert.equal(normalizeLivingElement("lightning"), "loi");
    assert.equal(normalizeLivingElement("soul"), "am"); assert.equal(normalizeLivingElement("Hỗn Độn"), "hon_don");
    assert.equal(normalizeLivingElement("blood"), "huyet");
    for (const el of ALL_CANONICAL_ELEMENTS) {
      const norm = getLivingElementRamp(el, false); const cb = getLivingElementRamp(el, true);
      assert.equal(norm.mid.length, 3); assert.equal(cb.mid.length, 3);
      assert.notDeepEqual(norm.mid, cb.mid, `expected distinct Okabe-Ito CB remap for ${el}`);
    }
    assert.notDeepEqual(getLivingStatusColors(false).poison, getLivingStatusColors(true).poison);
    assert.equal(WARD_CANONICAL_LOOKS.length, 10);
    assert.equal(new Set<number>(WARD_CANONICAL_LOOKS.map((l) => getWardProfile(l, false).styleId)).size, 10);
    assert.equal(normalizeWardLook("bell"), "brass_bell"); assert.equal(normalizeWardLook("frost"), "frost_aegis");
    assert.equal(resolveRealmTier("Luyện Khí"), 0); assert.equal(resolveRealmTier("truc_co"), 1);
    assert.equal(resolveRealmTier("Kim Đan"), 2); assert.equal(resolveRealmTier("Nguyên Anh"), 3);
    assert.equal(resolveRealmTier("Hóa Thần"), 4); assert.equal(resolveRealmTier(99), 4);
    assert.deepEqual(parseRootElements("Hỏa · Lôi / Băng / Kim"), ["hoa", "loi", "bang"]);
    assert.deepEqual(parseRootElements(["fire", "hoa", "ice"]), ["hoa", "bang"]); assert.deepEqual(parseRootElements([]), ["phys"]);
  });
});

describe("Lane W1: FighterSocketProvider, 4-Iteration Inverse-Bend & Side-B Mirroring", () => {
  it("verifies 11 sockets, fallback chain, inverse-bend accuracy, Side-B flip_x symmetry, and D6 scale order", async () => {
    assert.equal(ALL_LIVING_SOCKETS.length, 11);
    assert.ok(SCALE_CHIBI < SCALE_PAINTED && SCALE_PAINTED < SCALE_BOSS);
    assert.equal(SCALE_CHIBI, 0.82); assert.equal(SCALE_PAINTED, 1.0); assert.equal(SCALE_BOSS, 1.35);
    const hasOnlyChest = (k: string) => k === "chest";
    for (const k of ["weapon_tip", "weapon_base", "core", "above", "back"]) assert.equal(resolveSocketFallbackKey(k, hasOnlyChest), "chest");
    assert.equal(resolveSocketFallbackKey("ground", hasOnlyChest), "ground");

    const bendParams = { w: 1216, h: 1520, m: 272, toward: 1 as const, flipX: false, lean: 0.72, hurt: 0.15, hpShare: 0.4, defeated: false, reducedMotion: false, realTime: 1.7 };
    const picPt = { x: 490, y: 218 };
    const forward = bendLivingFighterUv(solveLivingFighterPictureUv(picPt, bendParams), bendParams);
    assert.ok(Math.abs(forward.x - (picPt.x + bendParams.m) / bendParams.w) < 1e-4);
    assert.ok(Math.abs(forward.y - (picPt.y + bendParams.m) / bendParams.h) < 1e-4);
    const solvedA = solveLivingFighterPictureUv(picPt, { ...bendParams, toward: 1, flipX: false });
    const solvedB = solveLivingFighterPictureUv(picPt, { ...bendParams, toward: -1, flipX: true });
    assert.ok(Math.abs(solvedA.x - (1 - solvedB.x)) < 1e-4 && Math.abs(solvedA.y - solvedB.y) < 1e-4);

    const bossParams = { w: 1024, h: 1536, toward: -1 as const, lean: 0.55, hurt: 0.20, reducedMotion: false, realTime: 2.3 };
    const bossPt = { x: 460, y: 790 };
    const bFwd = bendBossUv(solveBossPictureUv(bossPt, bossParams), bossParams);
    assert.ok(Math.abs(bFwd.x - bossPt.x / bossParams.w) < 1e-4 && Math.abs(bFwd.y - bossPt.y / bossParams.h) < 1e-4);

    const reg = new FighterRegistry(); reg.loadFromObject(manifestJson);
    const scope = new ResourceScope();
    try {
      const chibiVis = new LivingFighterVisual({ entry: reg.getFighterEntry("lang_hong_tieu", "chibi")!, side: "A", style: "chibi" });
      const paintedVis = new LivingFighterVisual({ entry: reg.getFighterEntry("lang_hong_tieu", "painted")!, side: "B", style: "painted" });
      const bossVis = new BossFighterVisual({ entry: reg.getBossEntry("tk_huyen_bang_loi")!, side: "B" });
      await chibiVis.load({ side: "A", name: "A", realmIndex: 1, element: "hoa", portraitPath: null }, scope);
      await paintedVis.load({ side: "B", name: "B", realmIndex: 2, element: "hoa", portraitPath: null }, scope);
      await bossVis.load({ side: "B", name: "Boss", realmIndex: 4, element: "bang", portraitPath: null }, scope);
      const prov = new FighterSocketProvider();
      prov.bindLiving(chibiVis); assert.equal(prov.effectScale(), SCALE_CHIBI);
      prov.bindLiving(paintedVis); assert.equal(prov.effectScale(), SCALE_PAINTED); assert.equal(paintedVis.isFlippedX(), true);
      prov.bindBoss(bossVis); assert.equal(prov.effectScale(), SCALE_BOSS); assert.equal(bossVis.isTwoPhase(), true);
      for (const s of ALL_LIVING_SOCKETS) { const pt = prov.at(s); assert.ok(Number.isFinite(pt.x) && Number.isFinite(pt.y)); }
      chibiVis.dispose(); paintedVis.dispose(); bossVis.dispose();
    } finally { scope.dispose(); }
  });
});

describe("Lane W1: D1 Living FX State Machines & FightScene Wiring", () => {
  it("tests WardShellFx raise/low/shatter/3-shell cap, FormationRingFx pulse, FlyingWeaponFx 6 phases, and RealmPresenceFx", async () => {
    const reg = new FighterRegistry(); reg.loadFromObject(manifestJson);
    const scope = new ResourceScope();
    try {
      const visA = new LivingFighterVisual({ entry: reg.getFighterEntry("lang_hong_tieu", "painted")!, side: "A", style: "painted" });
      const visB = new LivingFighterVisual({ entry: reg.getFighterEntry("so_ngoc_ho", "painted")!, side: "B", style: "painted" });
      await visA.load({ side: "A", name: "A", realmIndex: 3, element: "hoa", portraitPath: null }, scope);
      await visB.load({ side: "B", name: "B", realmIndex: 2, element: "bang", portraitPath: null }, scope);
      visA.setStageMetrics({ footX: -4.2, groundY: -2.8, stageScale: 1, worldPerPx: 1 / 60 });
      visB.setStageMetrics({ footX: 4.2, groundY: -2.8, stageScale: 1, worldPerPx: 1 / 60 });
      const provA = new FighterSocketProvider(); const provB = new FighterSocketProvider();
      provA.bindLiving(visA); provB.bindLiving(visB);

      const ward = new WardShellFx(scope, provA, false);
      ward.setWards([
        { look: "brass_bell", hpRatio: 1.0, raisedAt: 0 }, { look: "jade_lotus", hpRatio: 0.20, raisedAt: 0 },
        { look: "frost_aegis", hpRatio: 0.90, raisedAt: 0 }, { look: "flame", hpRatio: 1.0, raisedAt: 0 },
      ]);
      assert.equal(ward.getActiveShellCount(), MAX_CONCENTRIC_SHELLS);
      ward.setTime(WARD_RAISE_DURATION * 0.5, 0.3);
      assert.ok(ward.getShellState(0)!.raise > 0.2 && ward.getShellState(0)!.raise < 0.8);
      assert.ok(ward.getShellState(1)!.low > 0.45);
      ward.triggerShatter(1.0, 0); ward.setTime(1.3, 1.3);
      assert.equal(ward.getShellState(0)!.shellVisible, false); assert.equal(ward.getShellState(0)!.shardsVisible, true);
      ward.setTime(3.0, 3.0); assert.equal(ward.getShellState(0)!.shardsVisible, false);

      assert.equal(computeFormationPulseStrength(-0.1), 0);
      assert.ok(computeFormationPulseStrength(0.10) > 0.95 && computeFormationPulseStrength(1.2) < computeFormationPulseStrength(0.2));
      const ring = new FormationRingFx(scope, { nodes: [{ n: 1, pos: [0, 0], polarity: "+" }, { n: 2, pos: [1, 0], polarity: "-" }], links: [{ a: 1, b: 2 }] });
      ring.bindSocket(provA); ring.pulseNode(1, 0.5); ring.setTime(0.6, 0.5, 2.0);
      assert.ok(ring.getNodeLitStrength(1) > 0.9 && ring.getSpinAngle() > 0);
      ring.setReducedMotion(true); assert.equal(ring.getSpinAngle(), 0);

      const fwx = new FlyingWeaponFx(scope);
      fwx.setup(provA, provB, { element: "hoa" });
      assert.equal(fwx.isProceduralBlade(), true);
      fwx.setTime(-1.0); assert.equal(fwx.getPhase(), "idle"); assert.equal(visA.isWeaponDetached(), false);
      fwx.setTime(-0.07); assert.equal(fwx.getPhase(), "poise"); assert.equal(visA.isWeaponDetached(), true);
      fwx.setTime(0.20); assert.equal(fwx.getPhase(), "outbound"); assert.ok(fwx.getTrailPointCount() >= 2);
      fwx.setTime(0.45); assert.equal(fwx.getPhase(), "impact");
      fwx.setTime(0.75); assert.equal(fwx.getPhase(), "returning");
      fwx.setTime(2.0); assert.equal(fwx.getPhase(), "done"); assert.equal(visA.isWeaponDetached(), false);
      fwx.setup(provB, provA, { element: "bang" }); fwx.setTime(0.20); assert.equal(fwx.isFlippedY(), true);

      const rfx = new RealmPresenceFx(scope, provA, 4, ["hoa", "loi", "bang"]);
      assert.equal(rfx.getRealmTier(), 4); assert.deepEqual(rfx.getRootElements(), ["hoa", "loi", "bang"]);
      rfx.setQiShare(1.0); assert.equal(rfx.getEffectiveBrightness(), 1.0);
      const bLowA = computeRealmBrightness(0.10, 0.2, false); const bLowB = computeRealmBrightness(0.10, 0.45, false);
      assert.ok(bLowA < 0.30 && Math.abs(bLowA - bLowB) > 0.005);
      assert.equal(computeRealmBrightness(0.10, 0.2, true), computeRealmBrightness(0.10, 0.45, true));

      assert.equal(stepDefeatSettle(0, false, 0.2, false), 0);
      assert.ok(Math.abs(stepDefeatSettle(0, true, DEFEAT_SETTLE_SEC * 0.5, false) - 0.5) < 1e-4);
      assert.equal(stepDefeatSettle(0, true, 0.01, true), 1);
      assert.equal(isBladeArchetype("single_slash"), true); assert.equal(isBladeArchetype("palm_strike"), false);
      const bodySt = extractBodyStatusStrengths([{ side: "A", key: "burn", textureUrl: "/assets/vfx/status_auras/aura_burn.webp", intensity: 0.8 }], "A");
      assert.equal(bodySt.burn, 0.8); assert.equal(bodySt.frost, 0);

      const fightScene = new FightScene(); const threeScene = new Scene(); const camera = new PerspectiveCamera(42, 16 / 9, 0.1, 100);
      const seenModes: Array<{ readonly A: string; readonly B: string }> = [];
      fightScene.onSideModesChanged((m) => seenModes.push(m));
      fightScene.mount(scope, threeScene, camera); fightScene.setFighterRegistry(reg);
      fightScene.setPlayback(makeTestPlayback(), null); fightScene.setTimeMs(1250);
      assert.deepEqual(fightScene.getSideModes(), { A: "living", B: "living" });
      fightScene.setFighterStyle("chibi");
      assert.equal(fightScene.getFighterStyle(), "chibi"); assert.equal(fightScene.info().tMs, 1250);
      assert.deepEqual(fightScene.getSideModes(), { A: "living", B: "living" }); assert.ok(seenModes.length >= 1);

      const ctrl = new LivingStageController(); ctrl.setRegistry(reg); ctrl.dispose();
      fightScene.dispose(); visA.dispose(); visB.dispose(); ward.dispose(); ring.dispose(); fwx.dispose(); rfx.dispose();
    } finally { scope.dispose(); }
  });
});

describe("Audit P1/P2 Regressions: layout, status auras, open maps, ring SRGB/idle, ward timing, D4 fallback, settle, flash guard", () => {
  it("verifies P1-1 layout chest coords, P1-2 boss status auras, P2-4 ward timing/style, P2-9 flash guard, and NIT fallback worldPerPx", async () => {
    const reg = new FighterRegistry(); reg.loadFromObject(manifestJson);
    const scope = new ResourceScope();
    try {
      const fightScene = new FightScene(); const threeScene = new Scene(); const camera = new PerspectiveCamera(42, 16 / 9, 0.1, 100);
      fightScene.mount(scope, threeScene, camera); fightScene.setFighterRegistry(reg);
      const asym = makeTestPlayback({ side_b: { ...makeTestPlayback().side_b, person_id: "unknown_npc_999", name: "Unknown NPC", portrait_path: null } });
      fightScene.setPlayback(makeTestPlayback(), null);
      assert.ok(Math.abs(fightScene.getLayoutParams().sideAX - (-4.65)) > 0.05, "P1-1: living Side A must use chest socket X, not fallback flankOffsetX");
      fightScene.setPlayback(asym, null);
      assert.deepEqual(fightScene.getSideModes(), { A: "fallback", B: "fallback" }, "RC-098: one side without art keeps BOTH sides on portrait cards");
      const lp = fightScene.getLayoutParams();
      assert.equal(lp.sideAX, -4.65); assert.equal(lp.sideBX, 4.65, "P1-1: fallback sides keep flankOffsetX");
      const sceneSrc = fs.readFileSync(path.join(repoRoot, "v2/apps/web/src/render/fight/fight_scene.ts"), "utf8");
      assert.match(sceneSrc, /A:\s*modes\.A\s*===\s*"living",\s*\n\s*B:\s*modes\.B\s*===\s*"living"/);
      assert.equal(resolveWardStyle("frost_aegis", "hoa"), "frost_aegis");
      assert.equal(resolveWardStyle(null, "hoa"), "flame"); assert.equal(resolveWardStyle(undefined, "bang"), "frost_aegis");
      const wardPb = makeTestPlayback({
        duration_ms: 6000,
        log_rows: [
          { index: 0, t_ms: 1500, kind: "tal_ward", side: "A", other: null, name: "brass_bell", hit_kind: "", values: [50, 9000], vfx_recipe_key: null, sfx_cue_key: null },
          { index: 1, t_ms: 2800, kind: "hit", side: "B", other: "A", name: "strike", hit_kind: "elem", values: [60, 0, 0, 0, 0, 0, 0, 50], vfx_recipe_key: null, sfx_cue_key: null },
        ],
      });
      const tlMid = scanWardShellsForSide(wardPb, "A", 1800)[0]!;
      assert.equal(tlMid.raisedAt, 1.5); assert.equal(tlMid.brokenAt, -1);
      assert.equal(scanWardShellsForSide(wardPb, "A", 3800)[0]!.brokenAt, 2.8);
      const visA = new LivingFighterVisual({ entry: reg.getFighterEntry("lang_hong_tieu", "painted")!, side: "A", style: "painted" });
      const visB = new LivingFighterVisual({ entry: reg.getFighterEntry("so_ngoc_ho", "painted")!, side: "B", style: "painted" });
      await visA.load({ side: "A", name: "A", realmIndex: 3, element: "hoa", portraitPath: null }, scope);
      await visB.load({ side: "B", name: "B", realmIndex: 2, element: "bang", portraitPath: null }, scope);
      const pA = new FighterSocketProvider(); const pB = new FighterSocketProvider();
      pA.bindLiving(visA); pB.bindLiving(visB);
      const fwx = new FlyingWeaponFx(scope); fwx.setup(pA, pB, { element: "hoa", playbackSpeed: 1, flashAllowed: true }); fwx.setTime(0.42);
      assert.ok(fwx.getEffectiveFlash() > 0.1, "normal speed impact should emit flash");
      fwx.setPlaybackSpeed(4); assert.equal(fwx.getEffectiveFlash(), 0, "P2-9: playbackSpeed >= 4 must suppress weapon flash");
      fwx.setPlaybackSpeed(1); fwx.setFlashAllowed(false); assert.equal(fwx.getEffectiveFlash(), 0, "P2-9: flashAllowed=false must suppress weapon flash");
      const card = new PortraitCardVisual({ x: -4.65, y: 0.02 }, 0.25);
      const fp = new FighterSocketProvider(); fp.bindFallback(card, 0, false, 1 / 60); fp.setFallbackWorldPerPx(1 / 90);
      assert.equal(fp.worldPerPx(), 1 / 90);
      fightScene.dispose(); visA.dispose(); visB.dispose(); fwx.dispose(); card.dispose();
    } finally { scope.dispose(); }
  });

  it("verifies P2-1 open maps, P2-2/P2-3 SRGB & zero-idle ring redraws, P2-5 D4 fallback & load gate, P2-7 smooth uDefeated, P2-8 remount", async () => {
    const reg = new FighterRegistry(); reg.loadFromObject(manifestJson);
    const scope = new ResourceScope();
    const g = globalThis as { Image?: unknown; document?: unknown; fetch?: unknown };
    const origImage = g.Image; const origDoc = g.document; const origFetch = g.fetch;
    const pending: Array<{ src: string; onload: (() => void) | null; onerror: (() => void) | null }> = [];
    class MockImg {
      decoding = "async"; crossOrigin = ""; naturalWidth = 128; naturalHeight = 128;
      onload: (() => void) | null = null; onerror: (() => void) | null = null;
      private _s = "";
      get src(): string { return this._s; }
      set src(v: string) { this._s = v; pending.push(this); }
    }
    const fakeCtx = { clearRect() {}, beginPath() {}, moveTo() {}, lineTo() {}, stroke() {}, fill() {}, arc() {}, closePath() {}, save() {}, restore() {}, translate() {}, scale() {}, fillRect() {}, strokeRect() {}, fillText() {}, drawImage() {}, createLinearGradient: () => ({ addColorStop() {} }), createRadialGradient: () => ({ addColorStop() {} }), strokeStyle: "", fillStyle: "", lineWidth: 1, font: "", textAlign: "center", textBaseline: "middle" };
    g.Image = MockImg; g.document = { createElement: () => ({ width: 512, height: 384, getContext: () => fakeCtx }) };
    try {
      clearVfxImageCache();
      const ring = new FormationRingFx(scope, { nodes: [{ n: 1, pos: [0, 0], polarity: "+" }], links: [] });
      assert.equal(ring.getOverlayTextureColorSpace(), NoColorSpace, "the baked diagram is a coverage mask, tinted in the shader");
      ring.setReducedMotion(true); ring.setFireEvents([{ time: 0.5, node: 1 }]); ring.setTime(10, 0.35, 0);
      const afterIdle = ring.getOverlayDrawCount();
      for (let i = 0; i < 5; i += 1) { ring.setFireEvents([{ time: 0.5, node: 1 }]); ring.setTime(10 + i * 0.2, 0.35, 0); }
      assert.equal(ring.getOverlayDrawCount(), afterIdle, "P2-3: idle frames must do ZERO canvas redraws");

      const lv = new LivingFighterVisual({ entry: reg.getFighterEntry("lang_hong_tieu", "painted")!, side: "A", style: "painted" });
      const loadP = lv.load({ side: "A", name: "A", realmIndex: 3, element: "hoa", portraitPath: null }, scope);
      const bodyMesh = lv.group.children[0];
      assert.ok(bodyMesh instanceof Mesh && bodyMesh.material instanceof ShaderMaterial);
      const mat = bodyMesh.material;
      assert.equal(lv.isBodyLoaded(), false); assert.equal(bodyMesh.visible, false, "P2-5: body mesh hidden until body texture loads");
      assert.equal(mat.uniforms["uPower"]?.value, 0); assert.equal(mat.uniforms["uOrbit"]?.value, 0);
      for (const im of pending.splice(0)) im.onload?.();
      await loadP;
      assert.equal(lv.isBodyLoaded(), true); assert.equal(bodyMesh.visible, true);
      const mainTex = mat.uniforms["uTexture"]?.value; const mainLoose = mat.uniforms["uLoose"]?.value; const mainOut = mat.uniforms["uOutside"]?.value;
      assert.ok(mainLoose instanceof Texture && mainLoose.premultiplyAlpha === false && mainLoose.colorSpace === NoColorSpace);
      lv.setWeaponDetached(true);
      assert.notEqual(mat.uniforms["uTexture"]?.value, mainTex); assert.notEqual(mat.uniforms["uLoose"]?.value, mainLoose); assert.notEqual(mat.uniforms["uOutside"]?.value, mainOut);
      lv.setDefeatSettle(0.5); lv.setVitals(0, 0, true); assert.equal(mat.uniforms["uDefeated"]?.value, 0.5);
      lv.setVitals(0.8, 0.8, false); assert.equal(mat.uniforms["uDefeated"]?.value, 0);

      clearVfxImageCache();
      const ctrl = new LivingStageController(); const modesLog: Array<{ readonly A: string; readonly B: string }> = [];
      ctrl.setSideModeChangeListener((m) => modesLog.push(m)); ctrl.setRegistry(reg); ctrl.mount(new Scene()); ctrl.setPlayback(makeTestPlayback(), null);
      for (const im of pending.splice(0)) im.onerror?.();
      await new Promise((r) => setTimeout(r, 10));
      assert.equal(ctrl.getSideModes().A, "fallback"); assert.ok(modesLog.some((m) => m.A === "fallback"));
      ctrl.dispose();

      clearVfxImageCache(); clearSharedFighterRegistryCache();
      let resolveFetch!: (v: unknown) => void;
      g.fetch = () => new Promise((r) => { resolveFetch = r; });
      const c2 = new LivingStageController(); c2.mount(new Scene()); c2.dispose();
      resolveFetch({ ok: true, json: async () => manifestJson });
      await new Promise((r) => setTimeout(r, 10));
      c2.mount(new Scene()); c2.setPlayback(makeTestPlayback(), null);
      await new Promise((r) => setTimeout(r, 10));
      for (const im of pending.splice(0)) im.onload?.();
      await new Promise((r) => setTimeout(r, 10));
      assert.equal(c2.getSideModes().A, "living", "P2-8: remount must attach shared registry cleanly");
      c2.dispose(); lv.dispose(); ring.dispose();
    } finally {
      clearVfxImageCache(); clearSharedFighterRegistryCache();
      if (origImage === undefined) delete g.Image; else g.Image = origImage;
      if (origDoc === undefined) delete g.document; else g.document = origDoc;
      if (origFetch === undefined) delete g.fetch; else g.fetch = origFetch;
      scope.dispose();
    }
  });

  it("verifies Round 1 Seat 1 P1-4 ward flash/reducedMotion, P1-6 art-slot ring, P1-7 weapon scrub, and P2 ward/tribulation polish", () => {
    const reg = new FighterRegistry();
    reg.loadFromObject(manifestJson);
    const scope = new ResourceScope();
    const row = (index: number, t_ms: number, kind: string, side: "A" | "B", other: "A" | "B" | null, name: string, values: number[], vfx_recipe_key: string | null = null): LogRowDto => ({ index, t_ms, kind, side, other, name, hit_kind: "elem", values, vfx_recipe_key, sfx_cue_key: null });
    try {
      // P1-4: shader gates ring by uMotionScale; reducedMotion parks uSince >= 9.0, flash denial caps the ripple gain (RC-100)
      assert.match(LIVING_WARD_SHELL_FRAG, /ring\s*\*=\s*uMotionScale\s*;/);
      const wfx = new WardShellFx(scope, null, false);
      wfx.setWards([{ look: "brass_bell", hpRatio: 0.2, raisedAt: 0, struckAt: 1.0, brokenAt: -1 }]); wfx.setTime(1.05, 1.05);
      assert.ok(Math.abs(wfx.getShellState(0)!.since - 0.05) < 1e-4);
      wfx.setFlashAllowed(false);
      assert.ok(wfx.getShellState(0)!.rippleGain > 0 && wfx.getShellState(0)!.rippleGain <= 0.30 && wfx.getShellState(0)!.low > 0.45 && wfx.getShellState(0)!.shellVisible);
      const frontMesh = wfx.group.children[1];
      assert.ok(frontMesh instanceof Mesh && frontMesh.material instanceof ShaderMaterial && (frontMesh.material.uniforms["uRippleGain"]?.value as number) <= 0.30);
      wfx.setFlashAllowed(true); wfx.setReducedMotion(true); wfx.triggerShatter(1.05, 0); wfx.setTime(1.08, 1.08);
      assert.ok(wfx.getShellState(0)!.since >= 9.0 && wfx.getShellState(0)!.raise === 1 && frontMesh.material.uniforms["uMotionScale"]?.value === 0);

      // P1-4 + P2 raised talisman token priority via LivingStageController
      const wardPb = makeTestPlayback({ duration_ms: 4000, side_a: { ...makeTestPlayback().side_a, ward_style_hint: "brass_bell" } as FightPlaybackView["side_a"], log_rows: [row(0, 500, "tal_ward", "A", null, "talisman", [80, 3500]), row(1, 1200, "hit", "B", "A", "strike", [25, 0, 0, 0, 0, 0, 0, 25])] });
      const ctrlW = new LivingStageController(); ctrlW.setRegistry(reg); ctrlW.mount(new Scene()); ctrlW.setPlayback(wardPb, null);
      ctrlW.syncFrame({ ...evalFightFrame(wardPb, null, 1250, { reducedMotion: false }), flashAdmitted: false });
      const stW = ctrlW.getWardFx("A")!.getShellState(0)!;
      assert.equal(stW.look, "talisman"); assert.ok(stW.rippleGain <= 0.30 && stW.since < 0.1);

      // P1-6: 5-node diagram lights ONLY assigned art slot (never 1, 2, 3) and skips unslotted arts
      const mkSlot = (slot_index: number, art_id: string | null) => ({ slot_index, art_id, art_name: art_id ?? "", polarity: "plus", condition: "", feeds_to: [] });
      const board: FormationBoardView = { person_id: "p1", preset_slot: "default", active_diagram_id: "d5", lay_mode: "auto", stone_fuel_cost: 0, qi_reserve_share: 0, diagrams: [], art_pool: [], armed_belt_pills: [], si_available_tags: [], prep_choices: [], slots: [mkSlot(0, "metal_slash"), mkSlot(1, null), mkSlot(2, "fire_palm"), mkSlot(3, null), mkSlot(4, "ice_lance")] };
      const diag5 = buildFormationDiagramData(board);
      assert.equal(diag5.nodes?.[2]?.artId, "fire_palm"); assert.equal(diag5.nodes?.[2]?.slotIndex, 2);
      const ringPb = makeTestPlayback({ duration_ms: 3000, log_rows: [row(0, 500, "art", "A", "B", "fire_palm", [20]), row(1, 1000, "art", "A", "B", "  FIRE_PALM ", [20]), row(2, 1500, "art", "A", "B", "fire_palm", [20]), row(3, 2000, "art", "A", "B", "unslotted_art", [20])] });
      const ringEvs = collectRingFireEvents(ringPb, "A", 2500, diag5.nodes);
      assert.deepEqual(ringEvs, [{ time: 0.5, node: 3 }, { time: 1.0, node: 3 }, { time: 1.5, node: 3 }]);
      const r5 = new FormationRingFx(scope, diag5); r5.setFireEvents(ringEvs); r5.setTime(1.6, 0.5, 1.6);
      assert.ok(r5.getNodeLitStrength(3) > 0.9 && r5.getNodeLitStrength(1) === 0 && r5.getNodeLitStrength(2) === 0 && r5.getNodeLitStrength(4) === 0 && r5.getNodeLitStrength(5) === 0);

      // P1-7: FlyingWeaponFx scrub determinism across metal (1000ms) -> fire (1900ms) at 2100ms
      const mkBlade = (element: string) => ({ tier: 1, group: "arms", element, archetype: "single_slash", duration_ms: 600, accent_hue_shift: 0, scale: 1, ribbon: false, domain_mask: "", hit_stop_ms: 0, shake_px: 0, beats: [] });
      const bladeRecipes = { schema_version: 1, archetypes: [], special: {}, talismans: {}, wards: {}, tribulation_bosses: {}, arts: { metal_blade: mkBlade("kim"), fire_blade: mkBlade("hoa") } };
      const bladePb = makeTestPlayback({ duration_ms: 3500, log_rows: [row(0, 1000, "art", "A", "B", "metal_blade", [30], "metal_blade"), row(1, 1900, "art", "A", "B", "fire_blade", [30], "fire_blade")] });
      const ctrlFwd = new LivingStageController(); const ctrlJump = new LivingStageController();
      ctrlFwd.setRegistry(reg); ctrlJump.setRegistry(reg); ctrlFwd.mount(new Scene()); ctrlJump.mount(new Scene());
      ctrlFwd.setPlayback(bladePb, bladeRecipes); ctrlJump.setPlayback(bladePb, bladeRecipes);
      ctrlFwd.syncFrame(evalFightFrame(bladePb, bladeRecipes, 1000, { reducedMotion: false })); assert.equal(ctrlFwd.getWeaponFx("A")!.getElement(), "kim");
      ctrlFwd.syncFrame(evalFightFrame(bladePb, bladeRecipes, 2100, { reducedMotion: false })); ctrlJump.syncFrame(evalFightFrame(bladePb, bladeRecipes, 2100, { reducedMotion: false }));
      const fwxFwd = ctrlFwd.getWeaponFx("A")!; const fwxJump = ctrlJump.getWeaponFx("A")!;
      assert.equal(fwxFwd.getElement(), "hoa"); assert.equal(fwxJump.getElement(), "hoa");
      const mFwd = fwxFwd.group.children[1]; const mJump = fwxJump.group.children[1];
      assert.ok(mFwd instanceof Mesh && mFwd.material instanceof ShaderMaterial && mJump instanceof Mesh && mJump.material instanceof ShaderMaterial);
      const tFwd = mFwd.material.uniforms["uTint"]?.value as Vector3; const tJump = mJump.material.uniforms["uTint"]?.value as Vector3;
      assert.deepEqual([tFwd.x, tFwd.y, tFwd.z], [tJump.x, tJump.y, tJump.z]);

      // P2: tribulation names with "ma" never resolve to family_spirit_steed
      assert.equal(reg.resolveBossKey(["Tâm Ma Kiếp"], { isTribulation: true }), null); assert.equal(reg.resolveBossKey(["tk_unmapped_tam_ma"]), null);
      assert.equal(resolveBossKeyForLook(reg, { side: "B", name: "Tâm Ma Kiếp", realmIndex: 4, element: "loi", portraitPath: null, isTribulation: true, bossId: "tk_unknown_ma" }), null);
      assert.equal(reg.resolveBossKey(["tk_asc_van_dao_tam_ma"], { isTribulation: true }), "tk_tam_ma_loi_anh"); assert.equal(reg.resolveBossKey(["linh_ma"]), "family_spirit_steed");
      ctrlW.dispose(); ctrlFwd.dispose(); ctrlJump.dispose(); wfx.dispose(); r5.dispose();
    } finally { scope.dispose(); }
  });

  it("verifies R3 P1-1 perspective parallax (< 0.5 px at 1920x443) and R3 P1-4 flipbook cols/rows uniforms", async () => {
    const W = 1920; const H = 443;
    const camera = new PerspectiveCamera(45, W / H, 0.1, 100);
    const tanHalf = Math.tan(MathUtils.degToRad(45 * 0.5));
    const dist = Math.max(DUEL_HALF_Y / tanHalf, DUEL_HALF_X / (W / H) / tanHalf);
    camera.position.set(0, 0, dist); camera.lookAt(0, 0, 0); camera.updateMatrixWorld(); camera.updateProjectionMatrix();
    const visibleHalfY = dist * tanHalf; const visibleHalfX = visibleHalfY * (W / H);
    const toPx = (x: number, y: number, z: number) => {
      const p = new Vector3(x, y, z).project(camera);
      return { x: (p.x * 0.5 + 0.5) * W, y: (0.5 - p.y * 0.5) * H };
    };
    const pxErr = (a: { x: number; y: number }, b: { x: number; y: number }) => Math.hypot(a.x - b.x, a.y - b.y);
    const reg = new FighterRegistry(); reg.loadFromObject(manifestJson);
    const scope = new ResourceScope();
    try {
      const m = computeStageWorldMetrics({ stageW: W, stageH: H, visibleHalfX, visibleHalfY, cameraDist: dist, flankOffsetX: 4.65, sideBaseY: 0.02, cardScale: 1 });
      const visA = new LivingFighterVisual({ entry: reg.getFighterEntry("lang_hong_tieu", "painted")!, side: "A", style: "painted" });
      const visB = new LivingFighterVisual({ entry: reg.getFighterEntry("so_ngoc_ho", "painted")!, side: "B", style: "painted" });
      await visA.load({ side: "A", name: "A", realmIndex: 3, element: "hoa", portraitPath: null }, scope);
      await visB.load({ side: "B", name: "B", realmIndex: 2, element: "bang", portraitPath: null }, scope);
      visA.setStageMetrics({ footX: m.footXA, groundY: m.groundY, stageScale: m.stageScale, worldPerPx: m.worldPerPx, cameraDist: dist });
      visB.setStageMetrics({ footX: m.footXB, groundY: m.groundY, stageScale: m.stageScale, worldPerPx: m.worldPerPx, cameraDist: dist });
      const pA = new FighterSocketProvider(); const pB = new FighterSocketProvider();
      pA.bindLiving(visA); pB.bindLiving(visB);
      const gA = pA.at("ground"); const gAPx = toPx(gA.x, gA.y, 0.25);

      // FormationRingFx (z = -0.30 & -0.26)
      const ring = new FormationRingFx(scope, { nodes: [{ n: 1, pos: [0, 0] }] });
      ring.bindSocket(pA);
      const baguaMesh = ring.group.children[0] as Mesh; const ovMesh = ring.group.children[1] as Mesh;
      assert.ok(pxErr(toPx(baguaMesh.position.x, baguaMesh.position.y, -0.30), gAPx) < 0.5, "bagua z=-0.30 parallax < 0.5px");
      const ovEllY = ovMesh.position.y - (FORMATION_ELLIPSE_CY_RATIO - 0.5) * ovMesh.scale.y;
      assert.ok(pxErr(toPx(ovMesh.position.x, ovEllY, -0.26), gAPx) < 0.5, "overlay z=-0.26 parallax < 0.5px");

      // RealmPresenceFx (z = -0.38)
      const rfx = new RealmPresenceFx(scope, pA, 2, ["hoa"]);
      const rfxMesh = rfx.group.children[0] as Mesh;
      const coreUv = (rfxMesh.material as ShaderMaterial).uniforms["uCoreUv"]!.value as Vector2;
      const coreA = pA.at("core");
      const rfxCoreX = rfxMesh.position.x + (coreUv.x - 0.5) * rfxMesh.scale.x;
      const rfxCoreY = rfxMesh.position.y + (0.5 - coreUv.y) * rfxMesh.scale.y;
      assert.ok(pxErr(toPx(rfxCoreX, rfxCoreY, -0.38), toPx(coreA.x, coreA.y, 0.25)) < 0.5, "realm z=-0.38 parallax < 0.5px");

      // FlyingWeaponFx (z = 1.35 & z = 1.33)
      const fwx = new FlyingWeaponFx(scope); fwx.setup(pA, pB, { element: "hoa" }); fwx.setTime(0.20);
      const trailMesh = fwx.group.children[0] as Mesh; const pieceMesh = fwx.group.children[1] as Mesh;
      pieceMesh.updateMatrixWorld(true);
      const tipWorld = new Vector3(53 / 118, 0, 0).applyMatrix4(pieceMesh.matrixWorld);
      const tip25 = fwx.getTipPosition(); const tipPx = toPx(tip25.x, tip25.y, 0.25);
      assert.ok(pxErr(toPx(tipWorld.x, tipWorld.y, tipWorld.z), tipPx) < 0.5, "weapon piece z=1.35 parallax < 0.5px");
      const tPos = trailMesh.geometry.getAttribute("position");
      const lastIdx = (fwx.getTrailPointCount() - 1) * 2;
      const tMidX = (tPos.getX(lastIdx) + tPos.getX(lastIdx + 1)) * 0.5;
      const tMidY = (tPos.getY(lastIdx) + tPos.getY(lastIdx + 1)) * 0.5;
      assert.ok(pxErr(toPx(tMidX, tMidY, 1.33), tipPx) < 0.5, "weapon trail z=1.33 parallax < 0.5px");

      // WardShellFx (z = 0.10, z = 0.34, z = 0.42)
      const wfx = new WardShellFx(scope, pA, false); wfx.setSingleWard("brass_bell", 1.0, "kim"); wfx.setTime(1.0, 1.0);
      const backM = wfx.group.children[0] as Mesh; const frontM = wfx.group.children[1] as Mesh; const shardM = wfx.group.children[2] as Mesh;
      const hPx = pA.tallPx(); const pxH = 1.16 * hPx;
      const expCx = gA.x - 0.02 * hPx * m.worldPerPx;
      const expCy = gA.y - (0.045 * hPx - pxH * 1.14 + pxH * 0.61) * m.worldPerPx;
      const expWardPx = toPx(expCx, expCy, 0.25);
      assert.ok(pxErr(toPx(backM.position.x, backM.position.y, 0.10), expWardPx) < 0.5, "ward back z=0.10 parallax < 0.5px");
      assert.ok(pxErr(toPx(frontM.position.x, frontM.position.y, 0.34), expWardPx) < 0.5, "ward front z=0.34 parallax < 0.5px");
      assert.ok(pxErr(toPx(shardM.position.x, shardM.position.y, 0.42), gAPx) < 0.5, "ward shards z=0.42 parallax < 0.5px");
      assert.ok(Math.abs(((shardM.material as ShaderMaterial).uniforms["uWorldPerPx"]!.value as number) - m.worldPerPx * perspectiveScale(dist, 0.42)) < 1e-6);

      // FightScene.getLayoutParams() chest projection matches PerspectiveCamera < 0.5px
      const fsScene = new FightScene(); const threeScene = new Scene();
      const camFS = new PerspectiveCamera(45, W / H, 0.1, 100);
      fsScene.mount(scope, threeScene, camFS); fsScene.setFighterRegistry(reg); fsScene.setPlayback(makeTestPlayback(), null);
      const mockRenderer = { getSize: (v: Vector2) => v.set(W, H), render() {}, domElement: { addEventListener() {}, removeEventListener() {} } };
      Reflect.apply(fsScene.frame, fsScene, [mockRenderer, threeScene, camFS]);
      const lp = fsScene.getLayoutParams();
      const [vA, vB] = fsScene.getFighterVisuals();
      const cA = vA!.anchor("chest"); const cB = vB!.anchor("chest");
      const domA = projectWorldToScreen01({ x: lp.sideAX, y: lp.sideAY }, lp.visibleHalfX, lp.visibleHalfY);
      const domB = projectWorldToScreen01({ x: lp.sideBX, y: lp.sideBY }, lp.visibleHalfX, lp.visibleHalfY);
      assert.ok(pxErr({ x: domA.x01 * W, y: domA.y01 * H }, toPx(cA.x, cA.y, 0.25)) < 0.5, "getLayoutParams Side A chest < 0.5px");
      assert.ok(pxErr({ x: domB.x01 * W, y: domB.y01 * H }, toPx(cB.x, cB.y, 0.25)) < 0.5, "getLayoutParams Side B chest < 0.5px");

      // R3 Seat 2 P1-4: custom flipbook_cols / flipbook_rows propagation & 4x4 default + uniform binding
      const baseBundle = { schema_version: 1, archetypes: [], arts: {}, wards: {}, special: {}, talismans: {}, tribulation_bosses: {} };
      const customBundle = withCustomFlipbookRecipe(baseBundle, { key: "dbg_6x3", flipbookPath: "/assets/vfx/flipbooks/imp_fire_burst.webp", cols: 6, rows: 3, durationMs: 800, side: "A" });
      const customRec = customBundle.arts["dbg_6x3"]!;
      const pal = { ink: [0, 0, 0] as const, mid: [1, 0.5, 0] as const, core: [1, 1, 0.8] as const };
      const bm = { activeBeats: [], primaryKind: "impact", hasCastSigil: false, castProgress: 0, castScale: 1, hasTravelOrStrike: false, strikeProgress: 0, strikeStyle: "", strikeScale: 1, strikeRotationRad: 0, hasImpact: true, impactProgress: 0.4, impactElapsedMs: 120, impactDurationMs: 400, impactIntensity: 1, hasAfterglow: false, afterglowProgress: 0, hasDomainWash: false, domainProgress: 0, domainMaskUrl: null, hasQiSpark: false, sparkProgress: 0, hasCutin: false };
      const noTrib = { active: false, bossId: "", phase: 1 as const, primary: pal.mid, core: pal.core, shadow: pal.ink, backdropPrimary: pal.mid, backdropShadow: pal.ink, vortexUrl: null, vortexX: 0, vortexY: 0, vortexAngle: 0, vortexScale: 1, vortexOpacity: 0, pillarUrl: null, pillarX: 0, pillarY: 0, pillarScaleX: 1, pillarScaleY: 1, pillarOpacity: 0, sealUrl: null, sealX: 0, sealY: 0, sealScale: 1, sealOpacity: 0, flipbookUrl: null, secondaryProjectileUrl: null };
      const fbCustom = evaluateFightFlipbook({ recipe: customRec, beatMix: bm, tribulation: noTrib, isTribBossTurn: false, isActing: true, koActive: false, localT: 0.4, fromPos: { x: -3, y: 0 }, toPos: { x: 3, y: 0 }, palette: pal, reducedMotion: false });
      assert.equal(fbCustom.cols, 6); assert.equal(fbCustom.rows, 3);
      const fbDefault = evaluateFightFlipbook({ recipe: { ...customRec, signature: { impact_flipbook: "/assets/vfx/flipbooks/imp_fire_burst.webp" } }, beatMix: bm, tribulation: noTrib, isTribBossTurn: false, isActing: true, koActive: false, localT: 0.4, fromPos: { x: -3, y: 0 }, toPos: { x: 3, y: 0 }, palette: pal, reducedMotion: false });
      assert.equal(fbDefault.cols, 4); assert.equal(fbDefault.rows, 4);
      const bank = createFightMeshBank(scope, new Scene());
      const frameStub = { ...evalFightFrame(makeTestPlayback(), customBundle, 200, { reducedMotion: false }), flipbook: fbCustom, flashAdmitted: true };
      applyFlipbookMeshes(bank, frameStub, () => bank.blankTex, false, false);
      assert.equal(bank.mats.get("flipbookAdd")!.uniforms["uCols"]!.value, 6);
      assert.equal(bank.mats.get("flipbookAdd")!.uniforms["uRows"]!.value, 3);
      applyFlipbookMeshes(bank, { ...frameStub, flipbook: { ...fbDefault, additive: false, cols: undefined, rows: undefined } }, () => bank.blankTex, false, false);
      assert.equal(bank.mats.get("flipbook")!.uniforms["uCols"]!.value, 4);
      assert.equal(bank.mats.get("flipbook")!.uniforms["uRows"]!.value, 4);
      fsScene.dispose(); visA.dispose(); visB.dispose(); ring.dispose(); rfx.dispose(); fwx.dispose(); wfx.dispose();
    } finally { scope.dispose(); }
  });
});
