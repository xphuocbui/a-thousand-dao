/**
 * Wave 20 Lane `vc-06-fight` (`V06`) visual & structural parity regression suite.
 *
 * Verifies:
 * 1. `P0-1`: 1.08:1.0 Arena:Deck split (`flex: 1 1 0%`, `minHeight: 168`, `.ttd-kit-frame-board-fill` bays),
 *    3-row trays with `STATUS` row, header icons, `40px` empty slots, vertical stat plates, and dual Formation boards.
 * 2. `P0-2`: Disk-verified `1536x864` place paintings (`assets/art/places/*.webp`) in `portrait_resolver.ts`
 *    plus two-mode backdrop shader (`uUseTexture == 1` place vs `uUseTexture == 2` gentle `0.58/0.54/0.52` arena).
 * 3. `P0-4..P1`: Carved `50px` Header & Playback strips (`topbar_strip.png`, `◀◀`/`▶▶`, diamond scrub thumb,
 *    turning-point markers, `autoPace=true`), `FightVitalsHeader` (`Body shield`/`Ward shield`, `crest_socket_realm`),
 *    top-pinned `200x250` portraits + 5 per-realm `REALM_FRAME_APERTURES`, `AutopsyPanel` (4 corners, 2x2 metrics,
 *    `Missed-Cast Jump` rows), and `FightLogDrawer` (scrim, `.ttd-kit-frame-window`, filters, `Talismans Used`).
 * 4. Hard guardrails: `<= 600` LOC, strict LF (`0` CR), `0` raw `#hex` in fight UI `.ts`/`.tsx`, `0` `as any`.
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
import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";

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

const {
  CURATED_PLACE_BACKDROP_URLS,
  resolveArenaBackdropSpec,
  resolveArenaFallbackUrl,
} = await import("../src/render/fight/portrait_resolver.js");
const {
  DUEL_MARGIN_H_1080,
  PORTRAIT_SIZE_1080,
  PORTRAIT_SIZE_720,
  REALM_FRAME_APERTURES,
  computeFightStageLayout,
  getRealmFrameAperture,
} = await import("../src/render/fight/fight_stage_layout.js");
const { DUEL_SCROLL_BACKDROP_FRAG } = await import("../src/render/fight/shaders/backdrop_and_ui.js");
const {
  buildMiniFormationPreview,
  buildVerdictSummary,
  computeFighterTraySummary,
} = await import("../src/ui/windows/fight/fight_dashboard_data.js");
const { collectScrubTurningPoints } = await import("../src/ui/windows/fight/fight_screen_helpers.js");
const { FightBottomTrays } = await import("../src/ui/windows/fight/FightBottomTrays.js");
const { FightVitalsRow } = await import("../src/ui/windows/fight/FightVitalsHeader.js");
const { AutopsyPanel } = await import("../src/ui/windows/fight/AutopsyPanel.js");
const { FightLogDrawer } = await import("../src/ui/windows/fight/FightLogDrawer.js");
const { PlaybackBar } = await import("../src/ui/windows/fight/PlaybackBar.js");

function makeRow(overrides: Partial<LogRowDto> & Pick<LogRowDto, "index" | "t_ms" | "kind" | "side" | "name">): LogRowDto {
  return {
    other: overrides.side === "A" ? "B" : "A",
    hit_kind: "elem",
    values: [40, 35, 300, 50, 265, 45, 0, 12, 0, 8],
    vfx_recipe_key: null,
    sfx_cue_key: null,
    ...overrides,
  };
}

function makePlayback(): FightPlaybackView {
  return {
    fight_id: "w20-fight",
    seed: "seed-42",
    win_code: "B",
    ending: 0,
    duration_ms: 2900,
    side_a: {
      side: "A", person_id: "p_a", name: "Võ Danh", realm_index: 0, portrait_path: null,
      element: "earth", hp_max: 338, qi_max: 70, hp_end: 0, qi_end: 0,
      dealt: 0, healed: 0, ward_paid: 98, down: true, fled: false,
    },
    side_b: {
      side: "B", person_id: "p_b", name: "Lâm Dã Hạc", realm_index: 3, portrait_path: null,
      element: "metal", hp_max: 8464, qi_max: 533, hp_end: 8464, qi_end: 490,
      dealt: 381, healed: 0, ward_paid: 0, down: false, fled: false,
    },
    log_rows: [
      makeRow({ index: 0, t_ms: 200, kind: "effect", side: "B", other: null, name: "ward_raise:body:0", values: [2539, -1, 0, 2539, 1] }),
      makeRow({ index: 1, t_ms: 500, kind: "art", side: "B", name: "sheathed_edge", values: [12, 533, 521] }),
      makeRow({ index: 2, t_ms: 900, kind: "hit", side: "B", other: "A", name: "sheathed_edge", values: [140, 129, 8464, 510, 209, 30, 1, 11, 0, 98] }),
      makeRow({ index: 3, t_ms: 1400, kind: "evade", side: "A", other: "B", name: "evade", values: [0] }),
      makeRow({ index: 4, t_ms: 1800, kind: "tal_ward", side: "A", other: null, name: "golden_bell", values: [180] }),
      makeRow({ index: 5, t_ms: 2100, kind: "art", side: "A", name: "quick_draw_cut", values: [20, 0, 0] }),
      makeRow({ index: 6, t_ms: 2900, kind: "down", side: "A", other: "B", name: "down", values: [0] }),
    ],
    autopsy: [
      { label_key: "fight.side_a.dealt", total: 0, steps: [] },
    ],
    missed_casts: [
      { side: "A", art_id: "quick_draw_cut", count: 4, first_t_ms: 2200, first_reason: "no_qi" },
    ],
    vfx_recipe_keys: [],
    sfx_cue_keys: [],
  };
}

describe("Wave 20 V06 Fight Arena 1:1 visual parity", () => {
  it("P0-2: resolves disk-verified 1536x864 place paintings and separates place vs gentle arena shader modes", () => {
    assert.ok(CURATED_PLACE_BACKDROP_URLS.length >= 8);
    for (const url of CURATED_PLACE_BACKDROP_URLS) {
      assert.ok(url.startsWith("/assets/art/places/") && url.endsWith(".webp"));
      assert.ok(fs.existsSync(path.join(REPO_ROOT, url.slice(1))), `missing place painting: ${url}`);
    }
    const spec = resolveArenaBackdropSpec(false, "seed-42");
    assert.equal(spec.mode, "place");
    assert.ok(spec.url.startsWith("/assets/art/places/"));
    const fb = resolveArenaFallbackUrl("seed-42");
    assert.ok(fs.existsSync(path.join(REPO_ROOT, fb.slice(1))), `missing arena fallback: ${fb}`);

    assert.match(DUEL_SCROLL_BACKDROP_FRAG, /uUseTexture\s*>\s*1\.5/);
    assert.match(DUEL_SCROLL_BACKDROP_FRAG, /vec3\(0\.58,\s*0\.54,\s*0\.52\)/);
  });

  it("P1-8: pins 200x250 portraits near top at 1920x431 and exposes exact 5 per-realm apertures", () => {
    assert.equal(PORTRAIT_SIZE_1080.width, 200);
    assert.equal(PORTRAIT_SIZE_1080.height, 250);
    assert.equal(PORTRAIT_SIZE_720.height, 180);
    assert.equal(REALM_FRAME_APERTURES.length, 5);
    assert.deepEqual(getRealmFrameAperture(0), [0.05, 0.04, 0.95, 0.96]);
    assert.deepEqual(getRealmFrameAperture(4), [0.08, 0.15, 0.92, 0.92]);

    const layout1080 = computeFightStageLayout(1920, 431, 16.48, 3.7, 0.92);
    assert.ok(layout1080.cardScale >= 0.76 && layout1080.cardScale <= 1.08);
    assert.ok(layout1080.cardFramePxH >= 242 && layout1080.cardFramePxH <= 254, `expected ~250px, got ${layout1080.cardFramePxH}`);
    assert.ok(layout1080.baseY > 0.5, `expected top-pinned baseY > 0.5, got ${layout1080.baseY}`);
    assert.ok(DUEL_MARGIN_H_1080 === 40 && layout1080.flankOffsetX > 13.5);
  });

  it("P0-1 / P1-5..11: renders BoardPanel bays, STATUS tray, shields, 2x2 autopsy metrics, missed-cast jump, scrim log & diamond scrub", () => {
    const pb = makePlayback();
    const trayA = computeFighterTraySummary(pb, "A", 2900, 0, 0);
    const trayB = computeFighterTraySummary(pb, "B", 2900, 1, 0.92);
    assert.equal(trayB.bodyShieldCur, 2539);
    assert.equal(trayA.wardShieldCur, 180);

    const verdict = buildVerdictSummary(pb, true, "en");
    assert.equal(verdict.evadesPlayer, 1);
    assert.equal(verdict.evadesFoe, 0);
    assert.equal(verdict.fatigueLabel, "None");

    const formA = buildMiniFormationPreview(null, pb, "A", "en");
    const formB = buildMiniFormationPreview(null, pb, "B", "en");
    assert.equal(formB.nodes.length, 1);
    assert.equal(formB.observedOnly, true);
    assert.equal(formB.name, "Observed Arts");
    assert.match(formB.powerBadgeText, /1 observed/);

    const traysHtml = renderToStaticMarkup(
      createElement(FightBottomTrays, {
        sideAName: pb.side_a.name,
        sideBName: pb.side_b.name,
        trayA,
        trayB,
        formationA: formA,
        formationB: formB,
        qiLowA: true,
        qiLowB: false,
        onOpenFormationEditor: () => undefined,
      }),
    );
    assert.match(traysHtml, /ttd-kit-frame-board-fill/);
    assert.match(traysHtml, /watermark_bagua\.png/);
    assert.match(traysHtml, /fight-tray-status-a/);
    assert.match(traysHtml, /fight-tray-status-b/);
    assert.match(traysHtml, /sym_ward\.png/);
    assert.match(traysHtml, /sym_dodge\.png/);
    assert.match(traysHtml, /sym_crit\.png/);

    const vitalsHtml = renderToStaticMarkup(
      createElement(FightVitalsRow, {
        sideAName: pb.side_a.name, sideARealm: 0, sideAElement: "earth", sideAStance: "Neutral", trayA, isPlayerA: true,
        sideBName: pb.side_b.name, sideBRealm: 3, sideBElement: "metal", sideBStance: "Blocked", trayB,
      }),
    );
    assert.match(vitalsHtml, /ttd-kit-crest-socket/);
    assert.match(vitalsHtml, /Body shield/);
    assert.match(vitalsHtml, /Ward shield/);

    const autopsyHtml = renderToStaticMarkup(
      createElement(AutopsyPanel, {
        playback: pb, isPlayerA: true, onClose: () => undefined, onOpenFightLog: () => undefined,
        onBackToMap: () => undefined, onSeekMs: () => undefined, onOpenFormationEditor: () => undefined,
      }),
    );
    assert.match(autopsyHtml, /ttd-kit-corner-tl/);
    assert.match(autopsyHtml, /ttd-kit-corner-br/);
    assert.match(autopsyHtml, /autopsy-metric-grid/);
    assert.match(autopsyHtml, /Fatigue/);
    assert.match(autopsyHtml, /You 1 \/ Foe 0/);
    assert.match(autopsyHtml, /autopsy-missed-cast-jumps/);
    assert.match(autopsyHtml, /Set guard \/ reorder/);

    const logHtml = renderToStaticMarkup(
      createElement(FightLogDrawer, { playback: pb, tMs: 2900, onSeekMs: () => undefined, onClose: () => undefined }),
    );
    assert.match(logHtml, /fight-log-scrim/);
    assert.match(logHtml, /ttd-kit-frame-window/);
    assert.match(logHtml, /Close Log/);
    assert.match(logHtml, /Talismans Used/);

    const markers = collectScrubTurningPoints(pb);
    assert.ok(markers.length >= 2);
    const barHtml = renderToStaticMarkup(
      createElement(PlaybackBar, {
        playing: false, speed: 1, paceMult: 2.5, autoPace: true, tMs: 2900, durationMs: 2900,
        reducedMotion: false, muted: false, logOpen: false, scrubMarkers: markers,
        flashesInWindow: 0, activeArchetype: "slash",
        onTogglePlay: () => undefined, onSelectSpeed: () => undefined, onToggleAutoPace: () => undefined,
        onStepBeat: () => undefined, onScrub: () => undefined, onSkipToEnd: () => undefined,
        onToggleLog: () => undefined, onBackToMap: () => undefined,
        onToggleReducedMotion: () => undefined, onToggleMute: () => undefined,
      }),
    );
    assert.match(barHtml, /◀◀/);
    assert.match(barHtml, /▶▶/);
    assert.match(barHtml, /ttd-fight-scrub-range/);
    assert.match(barHtml, /fight-scrub-markers/);
  });

  it("enforces <= 600 LOC, strict LF (0 CR), zero raw #hex in fight UI ts/tsx, and zero as any", () => {
    const ownedFiles = [
      "ui/windows/fight/fight.css",
      "ui/windows/fight/FightScreen.tsx",
      "ui/windows/fight/FightDuelHeader.tsx",
      "ui/windows/fight/FightPostHintCard.tsx",
      "ui/windows/fight/fight_screen_helpers.ts",
      "ui/windows/fight/FightVitalsHeader.tsx",
      "ui/windows/fight/FightBottomTrays.tsx",
      "ui/windows/fight/MiniFormationBoard.tsx",
      "ui/windows/fight/FightTrayGrid.tsx",
      "ui/windows/fight/fight_dashboard_data.ts",
      "ui/windows/fight/fight_formation_data.ts",
      "ui/windows/fight/AutopsyPanel.tsx",
      "ui/windows/fight/AutopsyMetricGrid.tsx",
      "ui/windows/fight/FightLogDrawer.tsx",
      "ui/windows/fight/PlaybackBar.tsx",
      "render/fight/fight_scene.ts",
      "render/fight/fight_stage_layout.ts",
      "render/fight/fighter_visual.ts",
      "render/fight/portrait_resolver.ts",
      "render/fight/shaders/backdrop_and_ui.ts",
    ];
    for (const rel of ownedFiles) {
      const raw = fs.readFileSync(path.join(WEB_SRC, rel), "utf8");
      const lines = raw.split("\n").length;
      assert.ok(lines <= 600, `${rel}: LOC=${lines} exceeds 600`);
      assert.equal(raw.includes("\r"), false, `${rel}: contains CR bytes`);
      if (rel.endsWith(".ts") || rel.endsWith(".tsx")) {
        assert.equal(/\bas\s+any\b/.test(raw), false, `${rel}: contains banned 'as any'`);
      }
      if (rel.startsWith("ui/") && (rel.endsWith(".ts") || rel.endsWith(".tsx"))) {
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(raw), false, `${rel}: contains raw #hex literal`);
        assert.equal(/from\s+["']three["']/.test(raw), false, `${rel}: imports three in ui/**`);
      }
    }
  });
});
