/**
 * Lane W2 Living Fighters UI, Settings, D7 New Game Presets & Live Style Wiring Test Suite.
 *
 * Executed via Node 22 native type-stripping:
 *   `node --test v2/apps/web/tests/living_fighters_ui.test.ts`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const source = fs.readFileSync(filePath, "utf8");
      const { outputText } = ts.transpileModule(source, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

import type { FightPlaybackView, FighterLookDto, FormationBoardView } from "@ttd/bridge-types";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";
import { PerspectiveCamera, Scene } from "three";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../../../..");
const webSrc = path.join(repoRoot, "v2/apps/web/src");
const manifestPath = path.join(repoRoot, "assets/fighters/fighters.json");
const manifestJson: unknown = JSON.parse(fs.readFileSync(manifestPath, "utf8"));

const {
  D7_FIGHTER_PRESETS,
  DEFAULT_FIGHTER_PRESET,
  autoMatchFighterPreset,
  portraitKeyForPreset,
  portraitUrlForPreset,
} = await import("../src/ui/overlays/FighterPresetPicker.js");
const {
  SETTINGS_UPDATED_EVENT,
  emitSettingsUpdated,
  normalizeFighterStyleValue,
  patchPersistedSettings,
  resetPersistedSettingsCacheForTest,
  sanitizePersistedSettings,
  savePersistedSettings,
} = await import("../src/ui/settings/settings_helpers.js");
const { chibiOptionLabel } = await import("../src/ui/settings/SettingsRetreatSection.js");
const {
  normalizeDesktopFighterStyle,
  sanitizeDesktopSettings,
} = await import("../../desktop/src/main/settings-store.js");
const {
  buildFormationDiagramData,
  enrichFighterLookFromDto,
  normalizeFightStyleSetting,
  shouldShowSmallPortrait,
} = await import("../src/ui/windows/fight/fight_screen_helpers.js");
const { FightVitalsRow } = await import("../src/ui/windows/fight/FightVitalsHeader.js");
const { computeFighterTraySummary } = await import("../src/ui/windows/fight/fight_dashboard_data.js");
const { FighterRegistry } = await import("../src/render/fight/living/fighter_registry.js");
const { FightScene } = await import("../src/render/fight/fight_scene.js");
const { LivingFighterVisual } = await import("../src/render/fight/living/living_fighter_visual.js");
const { LivingStageController } = await import("../src/render/fight/living/living_stage_controller.js");
const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { ResourceScope } = await import("../src/render/resource_scope.js");

function makeSampleDto(overrides?: Partial<FighterLookDto>): FighterLookDto {
  return {
    side: "A",
    person_id: "p1",
    name: "Lăng Hồng Tiêu",
    realm_index: 3,
    portrait_path: "/assets/portraits/cast/lang_hong_tieu.webp",
    element: "fire",
    hp_max: 240,
    qi_max: 160,
    hp_end: 200,
    qi_end: 90,
    dealt: 180,
    healed: 10,
    ward_paid: 20,
    down: false,
    fled: false,
    cast_key: "lang_hong_tieu",
    gender: "female",
    is_beast: false,
    species: null,
    boss_id: null,
    is_tribulation: false,
    is_player: true,
    fighter_preset: "tong_mon_f",
    weapon_type: "sword",
    root_elements: ["hoa", "loi"],
    ward_style_hint: "jade_lotus",
    ...overrides,
  };
}

function makeTestPlayback(): FightPlaybackView {
  return {
    fight_id: "w2-ui-live-style",
    seed: "42",
    win_code: "A",
    ending: 0,
    duration_ms: 4000,
    side_a: makeSampleDto(),
    side_b: makeSampleDto({
      side: "B",
      person_id: "so_ngoc_ho",
      name: "Sở Ngọc Hồ",
      cast_key: "so_ngoc_ho",
      element: "ice",
      is_player: false,
      fighter_preset: null,
      portrait_path: "/assets/portraits/cast/so_ngoc_ho.webp",
      down: true,
      hp_end: 0,
    }),
    log_rows: [],
    autopsy: [],
    missed_casts: [],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
  };
}

describe("Lane W2: D7 FighterPresetPicker & TitleNewGameModal", () => {
  it("validates all 6 D7 presets, disk portraits, autoMatch matrix, and fallback key", () => {
    assert.equal(D7_FIGHTER_PRESETS.length, 6);
    assert.equal(DEFAULT_FIGHTER_PRESET, "tong_mon_m");

    const seenIds = new Set<string>();
    for (const preset of D7_FIGHTER_PRESETS) {
      assert.equal(seenIds.has(preset.id), false, `duplicate preset id: ${preset.id}`);
      seenIds.add(preset.id);
      assert.equal(preset.portraitUrl, `/assets/portraits/type/${preset.portraitKey}.webp`);
      const diskPath = path.join(repoRoot, "assets/portraits/type", `${preset.portraitKey}.webp`);
      assert.ok(fs.existsSync(diskPath), `missing D7 portrait file on disk: ${diskPath}`);
      assert.ok(preset.enShort.length > 0 && preset.viShort.length > 0 && preset.zhShort.length > 0);
      assert.ok(preset.enFull.length > 0 && preset.viFull.length > 0 && preset.zhFull.length > 0);
    }

    // All origin x gender combos + unknown fallback
    assert.equal(autoMatchFighterPreset("tan_tu", "male"), "tan_tu_m");
    assert.equal(autoMatchFighterPreset("tan_tu", "female"), "tan_tu_f");
    assert.equal(autoMatchFighterPreset("tong_mon", "male"), "tong_mon_m");
    assert.equal(autoMatchFighterPreset("tong_mon", "female"), "tong_mon_f");
    assert.equal(autoMatchFighterPreset("gia_toc", "male"), "gia_toc_m");
    assert.equal(autoMatchFighterPreset("gia_toc", "female"), "gia_toc_f");
    assert.equal(autoMatchFighterPreset("unknown_origin", "male"), "tong_mon_m");
    assert.equal(autoMatchFighterPreset("unknown_origin", "female"), "tong_mon_f");
    assert.equal(autoMatchFighterPreset(null, null), "tong_mon_m");

    // portraitKeyForPreset & fallback
    assert.equal(portraitKeyForPreset("tan_tu_f"), "f_youth_loose_low_0");
    assert.equal(portraitKeyForPreset("gia_toc_m"), "m_youth_minor_trung_low_0");
    assert.equal(portraitKeyForPreset("nonexistent_preset"), "m_youth_minor_chinh_low_0");
    assert.equal(portraitKeyForPreset(undefined), "m_youth_minor_chinh_low_0");
    assert.equal(portraitUrlForPreset("nonexistent"), "/assets/portraits/type/m_youth_minor_chinh_low_0.webp");
  });

  it("verifies FighterPresetPicker & TitleNewGameModal manual-override, observer hiding, and command emission", () => {
    const pickerSrc = fs.readFileSync(path.join(webSrc, "ui/overlays/FighterPresetPicker.tsx"), "utf8");
    assert.ok(pickerSrc.includes('data-testid="fighter-preset-picker"'));
    assert.ok(pickerSrc.includes("btn-fighter-preset-${preset.id}"));
    assert.ok(pickerSrc.includes("aria-pressed={selected}"));
    assert.ok(pickerSrc.includes('objectFit: "cover"') && pickerSrc.includes('objectPosition: "50% 18%"'));
    assert.ok(pickerSrc.includes("repeat(6, minmax(0, 1fr))"));
    assert.ok(pickerSrc.includes("createTooltipTriggerProps") && pickerSrc.includes("buildInlineTooltip"));

    const modalSrc = fs.readFileSync(path.join(webSrc, "ui/overlays/TitleNewGameModal.tsx"), "utf8");
    assert.match(modalSrc, /presetManual\s*\?\s*fighterPreset\s*:\s*autoMatchFighterPreset\(activeOrigin,\s*gender\)/);
    assert.ok(modalSrc.includes('if (view === "new_game") setPresetManual(false);'));
    assert.ok(modalSrc.includes("setPresetManual(true);"));
    assert.ok(modalSrc.includes("fighter_preset: observerStart ? null : activeFighterPreset"));
    assert.ok(modalSrc.includes("portrait_key: observerStart ? null : portraitKeyForPreset(activeFighterPreset)"));

    const notObsStart = modalSrc.indexOf("{!observerStart && (");
    const obsStart = modalSrc.indexOf("{observerStart && (");
    const pickerIdx = modalSrc.indexOf("<FighterPresetPicker");
    assert.ok(notObsStart > 0 && pickerIdx > notObsStart && pickerIdx < obsStart, "FighterPresetPicker must be hidden in observer mode");
  });
});

describe("Lane W2: Settings Normalization, Live Event & Tooltip Wiring", () => {
  it("normalizes 'painted' -> 'style_c' and rejects invalid values in both web & desktop stores", () => {
    for (const [input, expected] of [
      ["style_c", "style_c"],
      ["painted", "style_c"],
      ["  PAINTED  ", "style_c"],
      ["chibi", "chibi"],
      [" CHIBI ", "chibi"],
      ["pixel", null],
      ["3d", null],
      ["", null],
      [null, null],
      [42, null],
    ] as const) {
      assert.equal(normalizeFighterStyleValue(input), expected, `web normalize(${String(input)})`);
      assert.equal(normalizeDesktopFighterStyle(input), expected, `desktop normalize(${String(input)})`);
      assert.equal(normalizeFightStyleSetting(input), expected, `fight normalize(${String(input)})`);
    }

    assert.equal(sanitizePersistedSettings({ fighter_style: "painted" }).fighter_style, "style_c");
    assert.equal(sanitizePersistedSettings({ fighter_style: "chibi" }).fighter_style, "chibi");
    assert.equal("fighter_style" in sanitizePersistedSettings({ fighter_style: "voxel" }), false);

    assert.equal(sanitizeDesktopSettings({ fighter_style: "painted" })["fighter_style"], "style_c");
    assert.equal(sanitizeDesktopSettings({ fighter_style: "chibi" })["fighter_style"], "chibi");
    assert.equal("fighter_style" in sanitizeDesktopSettings({ fighter_style: "voxel" }), false);
  });

  it("broadcasts ttd:settings-updated and wires localized Painted/Chibi tooltip in SettingsRetreatSection", () => {
    const prevWin = (globalThis as { window?: unknown }).window;
    let receivedType = "";
    let receivedDetail: Record<string, unknown> | null = null;
    (globalThis as { window?: unknown }).window = {
      dispatchEvent(ev: CustomEvent<Record<string, unknown>>) {
        receivedType = ev.type;
        receivedDetail = ev.detail;
        return true;
      },
    };
    try {
      emitSettingsUpdated({ fighter_style: "chibi", fight_formation_diagram: false });
      assert.equal(receivedType, SETTINGS_UPDATED_EVENT);
      assert.equal(receivedType, "ttd:settings-updated");
      assert.deepEqual(receivedDetail, { fighter_style: "chibi", fight_formation_diagram: false });
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }

    const retreatSrc = fs.readFileSync(path.join(webSrc, "ui/settings/SettingsRetreatSection.tsx"), "utf8");
    assert.ok(retreatSrc.includes('testId="select-fighter-style"'));
    assert.ok(retreatSrc.includes('testId: "btn-fighter-style_c"'));
    assert.ok(retreatSrc.includes('testId: "btn-fighter-chibi"'));
    assert.ok(retreatSrc.includes('tx("Painted", "Hội họa", "写实绘像")'));
    assert.ok(retreatSrc.includes('tx("Chibi", "Chibi", "Q版")'));
    assert.ok(retreatSrc.includes("createTooltipTriggerProps") && retreatSrc.includes("buildInlineTooltip"));
    assert.ok(retreatSrc.includes("ui:settings:fighter_style_tip"));

    const modalSrc = fs.readFileSync(path.join(webSrc, "ui/settings/SettingsModal.tsx"), "utf8");
    assert.ok(modalSrc.includes("emitSettingsUpdated(patch)"));
  });

  it("badges Chibi as a preview with its roster count, and explains the whole-duel fallback", () => {
    const en = (s: string): string => s;
    const vi = (_e: string, s: string): string => s;
    const reg = new FighterRegistry();
    reg.loadFromObject(manifestJson);
    const cov = reg.getStyleCoverage("chibi");
    assert.equal(chibiOptionLabel(en, cov), `Chibi (Preview · ${cov.covered}/${cov.total})`);
    assert.equal(chibiOptionLabel(vi, cov), `Chibi (Thử nghiệm · ${cov.covered}/${cov.total})`);
    assert.equal(chibiOptionLabel(en, null), "Chibi (Preview)", "still badged before the manifest loads");
    assert.equal(chibiOptionLabel(en, { covered: 51, total: 51, isPreview: false }), "Chibi");

    const src = fs.readFileSync(path.join(webSrc, "ui/settings/SettingsRetreatSection.tsx"), "utf8");
    assert.match(src, /label: chibiOptionLabel\(tx, chibiCoverage\), testId: "btn-fighter-chibi"/);
    assert.match(src, /reg\.isLoaded\(\)\) setCoverage\(reg\.getStyleCoverage\("chibi"\)\)/);
    assert.match(src, /if either fighter has no Chibi art, both are Painted; if either has no fighter art at all, both use portrait cards/);
  });

  it("emits only the changed delta from patchPersistedSettings (never full stale snapshot)", async () => {
    const prevWin = (globalThis as { window?: unknown }).window;
    const events: Array<Record<string, unknown>> = [];
    (globalThis as { window?: unknown }).window = {
      dispatchEvent(ev: CustomEvent<Record<string, unknown>>) {
        events.push(ev.detail);
        return true;
      },
    };
    try {
      resetPersistedSettingsCacheForTest();
      await savePersistedSettings({ fighter_style: "chibi", fight_formation_diagram: false, fight_speed: 1 });
      assert.equal(events.length, 0, "savePersistedSettings must not broadcast full snapshot");

      await patchPersistedSettings({ fight_speed: 2 });
      assert.deepEqual(events, [{ fight_speed: 2 }]);
    } finally {
      resetPersistedSettingsCacheForTest();
      (globalThis as { window?: unknown }).window = prevWin;
    }
  });
});

describe("Lane W2: FightVitalsHeader Small Portraits, Enriched FighterLook & Live Style Swap", () => {
  it("renders small square portraits ONLY when sideAIsLiving/sideBIsLiving is true and omits on D4 fallback", () => {
    assert.equal(shouldShowSmallPortrait(true, "/assets/portraits/cast/lang_hong_tieu.webp"), true);
    assert.equal(shouldShowSmallPortrait(false, "/assets/portraits/cast/lang_hong_tieu.webp"), false);
    assert.equal(shouldShowSmallPortrait(true, null), false);
    assert.equal(shouldShowSmallPortrait(true, "   "), false);

    const trayA = computeFighterTraySummary(null, "A", 0, 1, 1, "en");
    const trayB = computeFighterTraySummary(null, "B", 0, 0, 0.2, "en");

    const livingHtml = renderToStaticMarkup(
      React.createElement(FightVitalsRow, {
        sideAName: "Lăng Hồng Tiêu",
        sideARealm: 3,
        sideAElement: "fire",
        sideAStance: "Balanced",
        trayA,
        sideAPortraitUrl: "/assets/portraits/cast/lang_hong_tieu.webp",
        sideAIsLiving: true,
        sideADefeated: false,
        sideBName: "Sở Ngọc Hồ",
        sideBRealm: 2,
        sideBElement: "ice",
        sideBStance: "Guarded",
        trayB,
        sideBPortraitUrl: "/assets/portraits/cast/so_ngoc_ho.webp",
        sideBIsLiving: true,
        sideBDefeated: true,
      }),
    );
    assert.ok(livingHtml.includes('data-testid="fight-small-portrait-a"'));
    assert.ok(livingHtml.includes('data-testid="fight-small-portrait-b"'));
    assert.ok(livingHtml.includes("ttd-fight-small-portrait--defeated"));
    // Outer-edge mirroring: Side A portrait precedes fight-hud-a; Side B portrait follows fight-hud-b.
    assert.ok(livingHtml.indexOf("fight-small-portrait-a") < livingHtml.indexOf("fight-hud-a"));
    assert.ok(livingHtml.indexOf("fight-small-portrait-b") > livingHtml.indexOf("fight-hud-b"));

    const fallbackHtml = renderToStaticMarkup(
      React.createElement(FightVitalsRow, {
        sideAName: "Fallback A",
        sideARealm: 1,
        sideAElement: "earth",
        sideAStance: "Balanced",
        trayA,
        sideAPortraitUrl: "/assets/portraits/cast/lang_hong_tieu.webp",
        sideAIsLiving: false,
        sideBName: "Fallback B",
        sideBRealm: 1,
        sideBElement: "metal",
        sideBStance: "Balanced",
        trayB,
        sideBPortraitUrl: "/assets/portraits/cast/so_ngoc_ho.webp",
        sideBIsLiving: false,
      }),
    );
    assert.equal(fallbackHtml.includes("fight-small-portrait-a"), false);
    assert.equal(fallbackHtml.includes("fight-small-portrait-b"), false);
  });

  it("forwards all 11 additive FighterLookDto fields and converts FormationBoardView diagrams", () => {
    const dto = makeSampleDto({
      cast_key: "lang_hong_tieu",
      gender: "female",
      is_beast: false,
      species: "bach_ho_vuong",
      boss_id: "tk_huyen_bang_loi",
      is_tribulation: true,
      is_player: true,
      fighter_preset: "gia_toc_f",
      weapon_type: "sword",
      root_elements: ["hoa", "loi", "kim"],
      ward_style_hint: "brass_bell",
    });
    const look = enrichFighterLookFromDto(dto, "B", true, 2);
    assert.equal(look.castKey, "lang_hong_tieu");
    assert.equal(look.gender, "female");
    assert.equal(look.isBeast, false);
    assert.equal(look.species, "bach_ho_vuong");
    assert.equal(look.bossId, "tk_huyen_bang_loi");
    assert.equal(look.isTribulation, true);
    assert.equal(look.isPlayer, true);
    assert.equal(look.fighterPreset, "gia_toc_f");
    assert.equal(look.weaponType, "sword");
    assert.deepEqual(look.rootElements, ["hoa", "loi", "kim"]);
    assert.equal(look.wardStyleHint, "brass_bell");
    assert.equal(look.kind, "tribulation");
    assert.equal(look.phase, 2);

    const board: FormationBoardView = {
      person_id: "p1",
      preset_slot: "default",
      active_diagram_id: "d1",
      lay_mode: "auto",
      stone_fuel_cost: 5,
      qi_reserve_share: 0.2,
      diagrams: [],
      slots: [
        { slot_index: 0, art_id: "fire_palm", art_name: "Fire Palm", polarity: "plus", condition: "", feeds_to: [1] },
        { slot_index: 1, art_id: null, art_name: "", polarity: "minus", condition: "", feeds_to: [2] },
        { slot_index: 2, art_id: "ice_lotus", art_name: "Ice Lotus", polarity: "cond", condition: "hp<50", feeds_to: [] },
        { slot_index: 3, art_id: "wind_step", art_name: "Wind Step", polarity: "?", condition: "qi>30", feeds_to: [] },
      ],
      art_pool: [],
      armed_belt_pills: [],
      si_available_tags: [],
      prep_choices: [],
    };
    const diag = buildFormationDiagramData(board);
    assert.equal(diag.nodes?.length, 4);
    assert.equal(diag.nodes?.[0]?.polarity, "+");
    assert.equal(diag.nodes?.[0]?.open, true, "R2 P1-1: slotted node must remain open: true");
    assert.equal(diag.nodes?.[1]?.polarity, "-");
    assert.equal(diag.nodes?.[1]?.open, true);
    assert.equal(diag.nodes?.[2]?.polarity, "?", "R2 P1-2: 'cond' polarity must map to '?'");
    assert.equal(diag.nodes?.[2]?.open, true);
    assert.equal(diag.nodes?.[3]?.polarity, "?");
    assert.equal(diag.nodes?.[3]?.open, true);
    assert.deepEqual(diag.links, [{ a: 1, b: 2 }, { a: 2, b: 3 }]);
  });

  it("R2 P2: upgrades airborne procedural blade via refreshWeaponTexture once async weapon texture loads", () => {
    const reg = new FighterRegistry();
    reg.loadFromObject(manifestJson);
    const ctrl = new LivingStageController();
    const bladeRecipes = {
      schema_version: 1, archetypes: [], special: {}, talismans: {}, wards: {}, tribulation_bosses: {},
      arts: { slash_art: { tier: 1, group: "arms", element: "hoa", archetype: "single_slash", duration_ms: 600, accent_hue_shift: 0, scale: 1, ribbon: false, domain_mask: "", hit_stop_ms: 0, shake_px: 0, beats: [] } },
    };
    const pb: FightPlaybackView = {
      ...makeTestPlayback(),
      log_rows: [{ index: 0, t_ms: 1000, kind: "art", side: "A", other: "B", name: "slash_art", hit_kind: "elem", values: [30], vfx_recipe_key: "slash_art", sfx_cue_key: null }],
    };
    ctrl.setRegistry(reg);
    ctrl.mount(new Scene());
    ctrl.setPlayback(pb, bladeRecipes);
    ctrl.syncFrame(evalFightFrame(pb, bladeRecipes, 1050, { reducedMotion: false }));
    const fwx = ctrl.getWeaponFx("A")!;
    assert.equal(fwx.isWeaponAirborne(), true);
    assert.equal(fwx.isProceduralBlade(), true);
    // Simulate async weapon texture arriving mid-flight on Side A visual
    const scope = new ResourceScope();
    try {
      const visA = ctrl.getVisual("A");
      assert.ok(visA instanceof LivingFighterVisual);
      const loadedTex = scope.createTexture();
      visA.weaponTexture = () => loadedTex;
      ctrl.syncFrame(evalFightFrame(pb, bladeRecipes, 1100, { reducedMotion: false }));
      assert.equal(fwx.isProceduralBlade(), true, "RC24-091: without open_tex the painted weapon stays in hand, so only a qi projection flies");
      visA.hasOpenHandTexture = () => true;
      ctrl.syncFrame(evalFightFrame(pb, bladeRecipes, 1120, { reducedMotion: false }));
      assert.equal(fwx.isWeaponAirborne(), true);
      assert.equal(fwx.isProceduralBlade(), false, "R2 P2: airborne weapon must refresh to loaded texture mid-flight");
    } finally {
      scope.dispose();
      ctrl.dispose();
    }
  });

  it("keeps tMs unchanged across live fighter_style swap & checks fight_living.css and src/ui/ hygiene", async () => {
    const reg = new FighterRegistry();
    reg.loadFromObject(manifestJson);
    const scope = new ResourceScope();
    try {
      const fightScene = new FightScene();
      const threeScene = new Scene();
      const camera = new PerspectiveCamera(42, 16 / 9, 0.1, 100);
      fightScene.mount(scope, threeScene, camera);
      fightScene.setFighterRegistry(reg);
      fightScene.setPlayback(makeTestPlayback(), null);
      fightScene.setTimeMs(1875);
      fightScene.setFighterStyle("chibi");
      assert.equal(fightScene.getFighterStyle(), "chibi");
      assert.equal(fightScene.info().tMs, 1875);
      fightScene.setFighterStyle("style_c");
      assert.equal(fightScene.getFighterStyle(), "style_c");
      assert.equal(fightScene.info().tMs, 1875);
      fightScene.dispose();
    } finally {
      scope.dispose();
    }

    const livingCss = fs.readFileSync(path.join(webSrc, "ui/windows/fight/fight_living.css"), "utf8");
    assert.ok(livingCss.includes(".ttd-fight-small-portrait"));
    assert.ok(livingCss.includes("width: 64px;") && livingCss.includes("width: 48px;"));
    assert.ok(livingCss.includes("object-position: 50% 18%;"));
    assert.ok(livingCss.includes(".ttd-fight-small-portrait--defeated"));
    assert.ok(livingCss.includes(".ttd-fight-root--diagram-off"));

    const fightCssLines = fs.readFileSync(path.join(webSrc, "ui/windows/fight/fight.css"), "utf8").split(/\r?\n/).length;
    assert.ok(fightCssLines <= 600, `fight.css must stay <= 600 LOC (got ${fightCssLines})`);

    const fightScreenSrc = fs.readFileSync(path.join(webSrc, "ui/windows/fight/FightScreen.tsx"), "utf8");
    assert.ok(fightScreenSrc.includes("playback.side_a.is_player !== false"));
    assert.ok(fightScreenSrc.includes("showPlayerDiagram ? formationView : null"));

    const bottomTraysSrc = fs.readFileSync(path.join(webSrc, "ui/windows/fight/FightBottomTrays.tsx"), "utf8");
    assert.ok(bottomTraysSrc.includes('dataset["fallbackApplied"]'));

    // Ensure zero `three` imports inside touched src/ui/ files.
    for (const rel of [
      "ui/windows/fight/FightScreen.tsx",
      "ui/windows/fight/FightVitalsHeader.tsx",
      "ui/windows/fight/FightDuelHeader.tsx",
      "ui/windows/fight/FightBottomTrays.tsx",
      "ui/windows/fight/use_fight_session.ts",
      "ui/windows/fight/fight_screen_helpers.ts",
      "ui/overlays/FighterPresetPicker.tsx",
      "ui/overlays/TitleNewGameModal.tsx",
      "ui/settings/SettingsRetreatSection.tsx",
      "ui/settings/SettingsModal.tsx",
      "ui/settings/settings_helpers.ts",
    ]) {
      const txt = fs.readFileSync(path.join(webSrc, rel), "utf8");
      assert.equal(/from\s+["']three["']/.test(txt), false, `forbidden three import in ${rel}`);
    }
  });
});
