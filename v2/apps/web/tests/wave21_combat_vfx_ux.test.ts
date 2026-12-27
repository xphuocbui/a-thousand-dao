/**
 * Wave 21 Lane `w21-06-combat` comprehensive regression suite (`W21-06-01` .. `W21-06-12`):
 * - W21-06-01: Eliminates frozen mid-stage `inkRibbon` stub past `beatDur` & fixes additive
 *   shader double-attenuation (`finalA^2`) while keeping `flash_safety.ts` `<= 3 flash/s` intact.
 * - W21-06-02: Stops fabricating Side B `"Three Flowers at the Crown"` / fake crown hubs and
 *   stops truncating or padding fake locked slots on Side A.
 * - W21-06-03: Expires statuses past `untilMs`, removes cleansed debuffs without adding `"cleanse"`
 *   as a buff, expires wards, and deduplicates `statusStrip` from `wards`/`buffs`/`debuffs`.
 * - W21-06-04: Wires distinct `sym_ward`, `sym_dodge`, `sym_crit` `<InlineSymbol>` icons and
 *   adds Rosewood running-telemetry tooltips on vitals & tray stat plates.
 * - W21-06-05: Omits `(Esc)` from `PlaybackBar` mid-fight (`!isEnded`), preserves `esc_router`
 *   mid-fight Settings invariant, and unifies post-fight single-Esc exit.
 * - W21-06-06: Adds inline icons to `FightLogDrawer`, art thumbnails to `AutopsyPanel` Bullet 2
 *   and `Missed-Cast Jump`, and fixes Bullet 1 canonical channel icon lookup.
 * - W21-06-07: Lifts backdrop `uExposure`, passes `placeContinentId`, and compensates `z = 0.25`
 *   portrait parallax in `computeFightStageLayout`.
 * - W21-06-08..12: Widens floating-number stagger + localizes 5 callouts, replaces native `title`
 *   with Rosewood tooltips + clickable scrub ticks, renames `"Diagram: On"` -> `"Edit Formation"`
 *   + localizes `FormationBoard` slugs, renders concurrent Ward + Body shield + reserved-Qi hatch
 *   + HP scrim, adds `↺` Restart button, moves `BreakdownTable` exclusively to Tab 2, and adds
 *   `data-testid="btn-autopsy-close"`.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { FightPlaybackView, FormationBoardView, LogRowDto } from "@ttd/bridge-types";
import type { VfxRecipesBundle } from "../src/render/fight/vfx_recipes_loader.js";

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
    if (url.startsWith("file:") && url.endsWith(".css")) {
      return { format: "module", source: "export default {};", shortCircuit: true };
    }
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WEB_SRC = path.resolve(HERE, "../src");
const vfxRecipes = JSON.parse(
  fs.readFileSync(path.join(REPO_ROOT, "assets/data/vfx_recipes.json"), "utf8"),
) as VfxRecipesBundle;

const { evalFightFrame } = await import("../src/render/fight/vfx_timeline.js");
const { PortraitCardVisual } = await import("../src/render/fight/fighter_visual.js");
const { computeFightStageLayout, PORTRAIT_CARD_W, PORTRAIT_CARD_Z } = await import("../src/render/fight/fight_stage_layout.js");
const { VFX_DAO_ARRAY_FRAG, VFX_QI_BEAM_FRAG } = await import("../src/render/fight/shaders/index.js");
const { VFX_AURA_COLUMN_FRAG, VFX_IMPACT_BLOOM_FRAG } = await import("../src/render/fight/shaders/fields.js");
const { buildFormationDisplayNodes, buildMiniFormationPreview } = await import(
  "../src/ui/windows/fight/fight_formation_data.js"
);
const { buildVerdictSummary, computeFighterTraySummary } = await import(
  "../src/ui/windows/fight/fight_dashboard_data.js"
);
const { localizeFloatingNumberText } = await import("../src/ui/windows/fight/fight_l10n.js");
const {
  formatConditionLabel,
  formatGuardModeLabel,
  formatLayModeLabel,
  formatPresetLabel,
} = await import("../src/ui/windows/fight/formation_board_helpers.js");
const { collectScrubTurningPoints, parsePlaceLocationId } = await import(
  "../src/ui/windows/fight/fight_screen_helpers.js"
);
const { FightDuelHeader } = await import("../src/ui/windows/fight/FightDuelHeader.js");
const { FightVitalsRow } = await import("../src/ui/windows/fight/FightVitalsHeader.js");
const { FightTrayGrid } = await import("../src/ui/windows/fight/FightTrayGrid.js");
const { MiniFormationBoard } = await import("../src/ui/windows/fight/MiniFormationBoard.js");
const { FightLogDrawer } = await import("../src/ui/windows/fight/FightLogDrawer.js");
const { AutopsyPanel } = await import("../src/ui/windows/fight/AutopsyPanel.js");
const { PlaybackBar } = await import("../src/ui/windows/fight/PlaybackBar.js");

function makeRow(overrides: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">): LogRowDto {
  return {
    other: overrides.side === "A" ? "B" : "A",
    hit_kind: "normal",
    values: [40, 30, 500, 80, 500, 80, 0, 0, 0, 0],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...overrides,
  };
}

function makePlayback(rows: LogRowDto[], overrides?: Partial<FightPlaybackView>): FightPlaybackView {
  return {
    fight_id: "w21-combat",
    seed: "21",
    win_code: "B",
    ending: 0,
    duration_ms: 8000,
    side_a: {
      side: "A", person_id: "p_a", name: "CensusMortal_11", realm_index: 1, portrait_path: null,
      element: "earth", hp_max: 600, qi_max: 100, hp_end: 0, qi_end: 0,
      dealt: 120, healed: 0, ward_paid: 42, down: true, fled: false,
    },
    side_b: {
      side: "B", person_id: "p_b", name: "Tăng Phản Ly", realm_index: 2, portrait_path: null,
      element: "metal", hp_max: 600, qi_max: 160, hp_end: 480, qi_end: 120,
      dealt: 600, healed: 0, ward_paid: 0, down: false, fled: false,
    },
    log_rows: rows,
    autopsy: [{ label_key: "fight.side_a.dealt", total: 120, steps: [] }],
    missed_casts: [{ side: "A", art_id: "quick_draw_cut", count: 2, first_t_ms: 2100, first_reason: "no_qi" }],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
    ...overrides,
  };
}

describe("Wave 21 w21-06-combat VFX, telemetry, icons & playback fixes", () => {
  it("W21-06-01: retires frozen mid-stage inkRibbon past beatDur and removes double finalA premultiply in additive shaders", () => {
    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 100, kind: "hit", side: "B", other: "A", name: "basic_attack", vfx_recipe_key: "basic_attack" }),
    ]);
    // Mid-strike (120ms elapsed <= 260ms beatDur): inkRibbon active & sweeping.
    const during = evalFightFrame(pb, vfxRecipes, 220, { reducedMotion: false });
    assert.equal(during.inkRibbon.active, true);
    // Past beatDur (800ms elapsed > 260ms, still inside 1250ms scan window): inkRibbon MUST be inactive (zero frozen stub).
    const after = evalFightFrame(pb, vfxRecipes, 900, { reducedMotion: false });
    assert.equal(after.inkRibbon.active, false);
    assert.equal(after.bladeArc.active, false);

    // None of the 4 additive shaders premultiply rgb by finalA before outputting finalA * uModAlpha.
    assert.equal(/\* finalA,\s*finalA \* uModAlpha/.test(VFX_QI_BEAM_FRAG), false);
    assert.equal(/\* finalA,\s*finalA \* uModAlpha/.test(VFX_DAO_ARRAY_FRAG), false);
    assert.equal(/\* finalA,\s*finalA \* uModAlpha/.test(VFX_AURA_COLUMN_FRAG), false);
    assert.equal(/\* finalA,\s*finalA \* uModAlpha/.test(VFX_IMPACT_BLOOM_FRAG), false);

    // W21b: Soft-clamped additive qiBeam luminance/alpha, inner-edge span, subtle <=0.04 rad recoil tilt, KO! separation & Ward Qi room.
    assert.match(VFX_QI_BEAM_FRAG, /clampedRgb = activeRgb \/ \(vec3\(1\.0\) \+ activeRgb \* 0\.72\)/);
    assert.match(VFX_QI_BEAM_FRAG, /clamp\(uOpacity \* 0\.74/);
    const beamFrame = evalFightFrame(pb, vfxRecipes, 220, { reducedMotion: false, sideAX: -6.2, sideBX: 6.2, sideAY: 0.02, sideBY: 0.02 });
    assert.ok(beamFrame.qiBeam.width <= (6.2 - (-6.2)) - PORTRAIT_CARD_W * 1.0, "horizontal qiBeam stays cleanly between inner portrait edges");
    assert.ok(beamFrame.qiBeam.height <= 1.5, "horizontal qiBeam vertical thickness stays sleek");

    const card = new PortraitCardVisual({ x: -6.2, y: 0.02 });
    card.pose({ kind: "recoil", facing: 1, element: "metal", impactSide: -1, rimStrength: 0.4, flashAmount: 0, hitstop: false, reducedMotion: false, elapsedSeconds: 0.4 }, 0.5);
    assert.ok(Math.abs(card.group.rotation.z) <= 0.04, `recoil rotation.z=${card.group.rotation.z} must be <= 0.04 rad`);
    card.dispose();

    const koPb = makePlayback([
      makeRow({ index: 10, t_ms: 900, kind: "hit", side: "B", other: "A", name: "final_blow", values: [66, 66, 0, 0, 500, 80, 1, 0, 0, 0] }),
      makeRow({ index: 11, t_ms: 900, kind: "down", side: "A", other: "B", name: "down", values: [0, 0, 0, 0, 500, 80, 0, 0, 0, 0] }),
    ]);
    const koFrame = evalFightFrame(koPb, vfxRecipes, 1000, { reducedMotion: false, sideAX: -6.2, sideBX: 6.2, sideAY: 0.6, sideBY: 0.6, visibleHalfX: 8.4, visibleHalfY: 3.7 });
    const koPop = koFrame.floatingNumbers.find((n) => n.kind === "ko");
    const dmgPop = koFrame.floatingNumbers.find((n) => n.kind === "crit");
    assert.ok(koPop !== undefined && dmgPop !== undefined);
    assert.ok(dmgPop.screenY01 - koPop.screenY01 >= 0.14, `KO! (${koPop.screenY01}) and final crit (${dmgPop.screenY01}) must separate vertically`);
  });

  it("W21-06-02: never fabricates Side B Three Flowers at the Crown or pads/truncates Side A slots", () => {
    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 200, kind: "art", side: "B", name: "sheathed_edge" }),
      makeRow({ index: 1, t_ms: 600, kind: "art", side: "B", name: "flame_slash" }),
    ]);
    const formB = buildMiniFormationPreview(null, pb, "B", "en");
    assert.equal(formB.observedOnly, true);
    assert.equal(formB.name, "Observed Arts");
    assert.equal(formB.name.includes("Three Flowers"), false);
    assert.equal(formB.fillPct, 0);
    const nodesB = buildFormationDisplayNodes(formB, "B");
    assert.equal(nodesB.length, 2);
    assert.equal(nodesB.some((n) => n.isHub === true || n.locked === true || n.feedsTo.length > 0), false);

    const board5: FormationBoardView = {
      person_id: "p_a",
      preset_slot: "default",
      active_diagram_id: "five_elements",
      lay_mode: "auto",
      stone_fuel_cost: 60,
      qi_reserve_share: 0.2,
      offense_talisman: null,
      defense_talisman: null,
      diagrams: [{ id: "five_elements", name: "Five Elements Array", grade: 3, realm_min: 1, skill_min: 1, unlocked: true, slot_count: 5 }],
      slots: [
        { slot_index: 0, polarity: "plus", art_id: "quick_draw_cut", art_name: "Quick Draw Cut", condition: "hp_le_50", feeds_to: [1] },
        { slot_index: 1, polarity: "minus", art_id: null, art_name: null, condition: "", feeds_to: [] },
        { slot_index: 2, polarity: "plus", art_id: null, art_name: null, condition: "", feeds_to: [] },
        { slot_index: 3, polarity: "minus", art_id: null, art_name: null, condition: "", feeds_to: [] },
        { slot_index: 4, polarity: "plus", art_id: null, art_name: null, condition: "", feeds_to: [] },
      ],
      art_pool: [],
      armed_belt_pills: [],
      si_available_tags: [],
      prep_choices: [],
    };
    const formA = buildMiniFormationPreview(board5, pb, "A", "en");
    assert.equal(formA.fillPct, 20);
    assert.equal(formA.nodes.length, 5, "never truncates past 4 slots");
    const nodesA = buildFormationDisplayNodes(formA, "A");
    assert.equal(nodesA.length, 5);
    assert.equal(nodesA[1]!.locked, false, "unlocked empty slot stays distinct from locked");

    const boardHtml = renderToStaticMarkup(
      createElement(MiniFormationBoard, {
        preview: formB, ownerName: "Tăng Phản Ly", side: "B", qiLow: false, lang: "en",
      }),
    );
    assert.equal(boardHtml.includes("Three Flowers"), false);
    assert.equal(boardHtml.includes("laid 100 %"), false);
    assert.equal(boardHtml.includes('aria-hidden="true"'), true); // bagua watermark only, SVG has role="img"
    assert.match(boardHtml, /role="img"/);
    assert.equal(/\btitle="/.test(boardHtml), false, "zero native title attributes on MiniFormationBoard");
  });

  it("W21-06-03: expires statuses past untilMs, prunes cleansed debuffs without adding cleanse buff, and deduplicates statusStrip", () => {
    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 500, kind: "status", side: "B", other: "A", name: "burn", values: [2, 2000] }),
      makeRow({ index: 1, t_ms: 600, kind: "status", side: "B", other: "A", name: "bleed", values: [1, 6000] }),
      makeRow({ index: 2, t_ms: 700, kind: "tal_ward", side: "A", other: null, name: "golden_bell", values: [100, 3000] }),
      makeRow({ index: 3, t_ms: 1500, kind: "cleanse", side: "A", other: "A", name: "bleed", values: [0] }),
      makeRow({ index: 4, t_ms: 2200, kind: "fatigue", side: "A", other: null, name: "fatigue", values: [15, 400, 0] }),
    ]);

    const at1000 = computeFighterTraySummary(pb, "A", 1000, 0.9, 0.8, "en");
    assert.equal(at1000.debuffs.length, 2);
    assert.equal(at1000.wards.length, 1);
    assert.equal(at1000.statusStrip.some((c) => c.id === "burn" || c.id === "golden_bell"), false);

    // At 1600ms: bleed cleansed (must NOT appear in debuffs or buffs, and "cleanse" must NOT appear as buff).
    const at1600 = computeFighterTraySummary(pb, "A", 1600, 0.9, 0.8, "en");
    assert.equal(at1600.debuffs.some((c) => c.id === "bleed"), false);
    assert.equal(at1600.debuffs.some((c) => c.id === "burn"), true);
    assert.equal(at1600.buffs.some((c) => c.id === "cleanse"), false);

    // At 3500ms: burn (until 2000ms) and golden_bell (until 3000ms) expired; fatigue & Qi dry show in statusStrip.
    const at3500 = computeFighterTraySummary(pb, "A", 3500, 0.6, 0, "en");
    assert.equal(at3500.debuffs.length, 0);
    assert.equal(at3500.wards.length, 0);
    assert.equal(at3500.statusStrip.some((c) => c.id === "state:fatigue"), true);
    assert.equal(at3500.statusStrip.some((c) => c.id === "state:qi_dry"), true);
  });

  it("W21-06-04 / W21-06-05 / W21-06-11 / W21-06-12: renders distinct icons, concurrent shields, Qi hatch, honest Esc label, Restart & clean Tab 1", () => {
    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 200, kind: "effect", side: "A", other: null, name: "ward_raise:body:0", values: [250, -1, 0, 250, 1] }),
      makeRow({ index: 1, t_ms: 300, kind: "tal_ward", side: "A", other: null, name: "golden_bell", values: [180, 6000] }),
      makeRow({ index: 2, t_ms: 500, kind: "hit", side: "B", other: "A", hit_kind: "normal", name: "palm_strike", values: [90, 70, 530, 80, 600, 140, 1, 20, 0, 15] }),
    ]);
    const trayA = computeFighterTraySummary(pb, "A", 1000, 0.88, 0.8, "en");
    const trayB = computeFighterTraySummary(pb, "B", 1000, 1.0, 0.88, "en");

    // Concurrent Ward + Body shield + reserved-Qi hatch + HP scrim
    const vitalsHtml = renderToStaticMarkup(
      createElement(FightVitalsRow, {
        sideAName: "A", sideARealm: 1, sideAElement: "earth", sideAStance: "neutral",
        trayA, qiReserveShareA: 0.25, isPlayerA: true,
        sideBName: "B", sideBRealm: 2, sideBElement: "metal", sideBStance: "pressing", trayB,
      }),
    );
    assert.match(vitalsHtml, /fight-ward-shield-bar-a/);
    assert.match(vitalsHtml, /fight-body-shield-bar-a/);
    assert.match(vitalsHtml, /fight-qi-reserved-hatch/);
    assert.match(vitalsHtml, /ttd-fight-hp-text-scrim/);
    assert.equal(/\btitle="/.test(vitalsHtml), false);

    // Tray grid uses sym_ward / sym_dodge / sym_crit with zero native title= and clean Ward Qi stat plate spacing
    const traysHtml = renderToStaticMarkup(createElement(FightTrayGrid, { side: "A", tray: trayA, lang: "en" }));
    assert.match(traysHtml, /sym_ward\.png/);
    assert.match(traysHtml, /sym_dodge\.png/);
    assert.match(traysHtml, /sym_crit\.png/);
    assert.match(traysHtml, /ttd-fight-tray-row-stats-right/);
    assert.match(traysHtml, /ttd-fight-stat-head/);
    assert.equal(/\btitle="/.test(traysHtml), false);

    // PlaybackBar omits (Esc) mid-fight, shows (Esc) post-fight, includes Restart & clickable ticks & zero raw ●/✓
    const markers = collectScrubTurningPoints(pb);
    assert.ok(markers.length >= 2 && markers[0]!.summary.length > 0);
    const liveBar = renderToStaticMarkup(
      createElement(PlaybackBar, {
        playing: true, speed: 1, paceMult: 1, autoPace: true, tMs: 1000, durationMs: 8000,
        reducedMotion: true, muted: false, logOpen: false, isEnded: false, escExitsToMap: false,
        scrubMarkers: markers, flashesInWindow: 0, activeArchetype: "single_slash",
        onTogglePlay: () => undefined, onRestart: () => undefined, onSelectSpeed: () => undefined,
        onToggleAutoPace: () => undefined, onStepBeat: () => undefined, onScrub: () => undefined,
        onSkipToEnd: () => undefined, onToggleLog: () => undefined, onBackToMap: () => undefined,
        onToggleReducedMotion: () => undefined, onToggleMute: () => undefined,
      }),
    );
    assert.equal(liveBar.includes("Back to Map (Esc)"), false, "mid-fight must omit (Esc)");
    assert.match(liveBar, /btn-fight-restart/);
    assert.match(liveBar, /fight-scrub-tick-0/);
    assert.equal(liveBar.includes("●"), false);
    assert.equal(liveBar.includes("✓"), false);
    assert.equal(/\btitle="/.test(liveBar), false);

    const endBar = renderToStaticMarkup(
      createElement(PlaybackBar, {
        playing: false, speed: 1, paceMult: 1, autoPace: true, tMs: 8000, durationMs: 8000,
        reducedMotion: false, muted: false, logOpen: false, isEnded: true, escExitsToMap: true,
        scrubMarkers: markers, flashesInWindow: 0, activeArchetype: "single_slash",
        onTogglePlay: () => undefined, onRestart: () => undefined, onSelectSpeed: () => undefined,
        onToggleAutoPace: () => undefined, onStepBeat: () => undefined, onScrub: () => undefined,
        onSkipToEnd: () => undefined, onToggleLog: () => undefined, onBackToMap: () => undefined,
        onToggleReducedMotion: () => undefined, onToggleMute: () => undefined,
      }),
    );
    assert.match(endBar, /Back to Map \(Esc\)/);

    // AutopsyPanel Tab 1 omits embedded BreakdownTable, exposes btn-autopsy-close, Bullet 1 accurate icon, Bullet 2 & missed-cast icons
    const verdict = buildVerdictSummary(pb, true, "vi");
    assert.equal(verdict.bulletOneIconId, "dmg_physical", "untyped/localized damage never falls back to foeLook.element (metal)");
    const autopsyHtml = renderToStaticMarkup(
      createElement(AutopsyPanel, {
        playback: pb, isPlayerA: true, escExitsToMap: true,
        onClose: () => undefined, onOpenFightLog: () => undefined, onBackToMap: () => undefined,
      }),
    );
    assert.match(autopsyHtml, /btn-autopsy-close/);
    assert.match(autopsyHtml, /autopsy-bullet1-icon/);
    assert.match(autopsyHtml, /autopsy-bullet2-icon/);
    assert.match(autopsyHtml, /autopsy-missed-icon-0/);
    assert.equal(autopsyHtml.includes("Damage Dealt"), false, "Tab 1 must not embed BreakdownTable");
  });

  it("W21-06-06 / W21-06-07 / W21-06-08 / W21-06-10: FightLog icons, z=0.25 parallax, localized callouts & FormationBoard labels", () => {
    const pb = makePlayback([
      makeRow({ index: 0, t_ms: 400, kind: "hit", side: "B", other: "A", name: "sheathed_edge", values: [80, 65, 535, 90, 600, 150, 1] }),
      makeRow({ index: 1, t_ms: 800, kind: "soul", side: "A", other: "B", name: "soul_spike", values: [50, 0, 550, 140] }),
    ]);
    const logHtml = renderToStaticMarkup(
      createElement(FightLogDrawer, { playback: pb, tMs: 900, onSeekMs: () => undefined, onClose: () => undefined }),
    );
    assert.match(logHtml, /fight-log-icon-0/);
    assert.match(logHtml, /fight-log-icon-1/);
    assert.match(logHtml, /dmg_soul\.png/);

    // z=0.25 perspective compensation pulls flankOffsetX inward cleanly vs uncompensated z=0
    assert.equal(PORTRAIT_CARD_Z, 0.25);
    const uncomp = computeFightStageLayout(1920, 431, 16.48, 3.7, 0.92);
    const comp = computeFightStageLayout(1920, 431, 16.48, 3.7, 0.92, 8.95);
    assert.ok(comp.flankOffsetX < uncomp.flankOffsetX - 0.3, "cameraDist compensates z=0.25 perspective outward push");
    assert.equal(parsePlaceLocationId("l1008"), 1008);
    assert.equal(parsePlaceLocationId(null), null);

    // Localized 5 floating callouts
    assert.equal(localizeFloatingNumberText("KO!", "ko", "vi"), "HẠ GỤC!");
    assert.equal(localizeFloatingNumberText("LAST STAND!", "status", "zh_CN"), "绝境回光！");
    assert.equal(localizeFloatingNumberText("REFUSED!", "status", "vi"), "KHÁNG TỬ!");
    assert.equal(localizeFloatingNumberText("EVADE", "evade", "zh_CN"), "闪避");
    assert.equal(localizeFloatingNumberText("WARD", "ward", "vi"), "HỘ THUẪN");

    // FightDuelHeader uses "Edit Formation" (not "Diagram: On") and FormationBoard helpers format slugs cleanly
    const headerHtml = renderToStaticMarkup(
      createElement(FightDuelHeader, {
        lang: "en", isReplayView: false, durationSec: 8, isEnded: false, playing: true, tab: "fight",
        centerHeadline: "A vs B", canRunNewDuel: true, showDevControls: false,
        onToggleTab: () => undefined, onBackToFightTab: () => undefined, onRunNewDuel: () => undefined,
      }),
    );
    assert.match(headerHtml, /Edit Formation/);
    assert.equal(headerHtml.includes("Diagram: On"), false);
    assert.equal(formatConditionLabel("hp_le_50", "en"), "HP ≤ 50%");
    assert.equal(formatConditionLabel("foe_hp_le_35", "vi"), "Địch ≤ 35% huyết");
    assert.equal(formatGuardModeLabel("qi_ge_65", "zh_CN"), "灵力 ≥ 65%");
    assert.equal(formatPresetLabel("foreseen", "en"), "Foreseen");
    assert.equal(formatLayModeLabel("ambush", "vi"), "Khi phục kích");
  });

  it("enforces <= 600 LOC, 0 CR, 0 as any, and 0 raw #hex in edited fight TS/TSX files", () => {
    const files = [
      "render/fight/fight_scene.ts",
      "render/fight/fight_scene_stage.ts",
      "render/fight/fight_stage_layout.ts",
      "render/fight/vfx_timeline.ts",
      "render/fight/vfx_timeline_scan.ts",
      "render/fight/shaders/backdrop_and_ui.ts",
      "render/fight/shaders/index.ts",
      "render/fight/shaders/fields.ts",
      "ui/windows/fight/FightScreen.tsx",
      "ui/windows/fight/FightDuelHeader.tsx",
      "ui/windows/fight/FightVitalsHeader.tsx",
      "ui/windows/fight/FightTrayGrid.tsx",
      "ui/windows/fight/FightLogDrawer.tsx",
      "ui/windows/fight/AutopsyPanel.tsx",
      "ui/windows/fight/AutopsyMetricGrid.tsx",
      "ui/windows/fight/MiniFormationBoard.tsx",
      "ui/windows/fight/FormationBoard.tsx",
      "ui/windows/fight/formation_board_helpers.ts",
      "ui/windows/fight/PlaybackBar.tsx",
      "ui/windows/fight/use_fight_playback.ts",
      "ui/windows/fight/use_fight_session.ts",
      "ui/windows/fight/fight_dashboard_data.ts",
      "ui/windows/fight/fight_verdict_data.ts",
      "ui/windows/fight/fight_formation_data.ts",
      "ui/windows/fight/fight_screen_helpers.ts",
      "ui/windows/fight/fight_l10n.ts",
      "ui/windows/fight/fight.css",
    ];
    for (const rel of files) {
      const raw = fs.readFileSync(path.join(WEB_SRC, rel), "utf8");
      const lines = raw.split("\n").length;
      assert.ok(lines <= 600, `${rel}: LOC=${lines} exceeds 600`);
      assert.equal(raw.includes("\r"), false, `${rel}: contains CR bytes`);
      if (rel.endsWith(".ts") || rel.endsWith(".tsx")) {
        assert.equal(/\bas\s+any\b/.test(raw), false, `${rel}: contains as any`);
      }
      if (rel.startsWith("ui/") && (rel.endsWith(".ts") || rel.endsWith(".tsx"))) {
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(raw), false, `${rel}: contains raw #hex`);
        assert.equal(/from\s+["']three["']/.test(raw), false, `${rel}: imports three`);
      }
    }
  });
});
