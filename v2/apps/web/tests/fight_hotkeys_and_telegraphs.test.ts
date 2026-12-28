/**
 * Lane B Unit Test Suite:
 * - Item #1: Fight Screen Hotkeys (`S`, `M`, `,`/`.`, `Enter`, `A`, `prepOpen`, Debug Console & input guards)
 * - Item #3: Live Combat HUD Telegraphs E12, E14, E15, E16 (`computeSideTelegraphs`, `<FightTelegraphStrip />`, `<FightVitalsRow />`)
 *
 * Executed via Node 22 native type-stripping:
 *   `node --test v2/apps/web/tests/fight_hotkeys_and_telegraphs.test.ts`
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

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import React from "react";
import { renderToStaticMarkup } from "react-dom/server";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_SRC = path.resolve(HERE, "../src");

const {
  FIGHT_LOG_MODE_TOGGLE_EVENT,
  resolveFightHotkeyAction,
} = await import("../src/ui/windows/fight/use_fight_playback.js");
const {
  MAX_TELEGRAPH_SLOTS,
  classifyWardIntentName,
  computeSideTelegraphs,
} = await import("../src/ui/windows/fight/fight_hud_telegraphs.js");
import type { FighterLookWithTelegraphHints } from "../src/ui/windows/fight/fight_hud_telegraphs.js";
const { FightTelegraphStrip } = await import("../src/ui/windows/fight/FightTelegraphStrip.js");
const { FightVitalsRow } = await import("../src/ui/windows/fight/FightVitalsHeader.js");
const { computeFighterTraySummary } = await import("../src/ui/windows/fight/fight_dashboard_data.js");

function makeRow(partial: Partial<LogRowDto> & { readonly kind: string; readonly t_ms: number }): LogRowDto {
  return {
    index: partial.index ?? 0, t_ms: partial.t_ms, kind: partial.kind,
    side: partial.side ?? "A", other: partial.other ?? null,
    name: partial.name ?? "", hit_kind: partial.hit_kind ?? "",
    values: partial.values ?? [], vfx_recipe_key: partial.vfx_recipe_key ?? null,
    sfx_cue_key: partial.sfx_cue_key ?? null,
  };
}

function makeFighter(side: "A" | "B", overrides?: Partial<FighterLookWithTelegraphHints>): FighterLookWithTelegraphHints {
  return {
    side, person_id: side === "A" ? "p1" : "p2", name: side === "A" ? "Fighter Alpha" : "Fighter Beta",
    realm_index: 2, portrait_path: null, element: side === "A" ? "metal" : "water",
    hp_max: 200, qi_max: 120, hp_end: 100, qi_end: 60, dealt: 100, healed: 0, ward_paid: 0,
    down: false, fled: false, ...overrides,
  };
}

function makePlayback(
  rows: readonly LogRowDto[],
  sideAOverrides?: Partial<FighterLookWithTelegraphHints>,
  sideBOverrides?: Partial<FighterLookWithTelegraphHints>,
): FightPlaybackView {
  return {
    fight_id: "test-telegraphs", seed: "777", win_code: "A", ending: 0, duration_ms: 8000,
    side_a: makeFighter("A", sideAOverrides), side_b: makeFighter("B", sideBOverrides),
    log_rows: [...rows], autopsy: [], missed_casts: [], vfx_recipe_keys: [], sfx_cue_keys: [],
  };
}

const BASE_HOTKEY_CTX = {
  tab: "fight" as const,
  isEnded: false,
  showVerdict: false,
  logOpen: false,
  autopsyOpen: false,
  prepOpen: false,
  hasConfirmPrep: false,
  debugConsoleOpen: false,
  blockingOverlay: false,
  activeElement: null,
};

describe("Item #1: Fight Screen Hotkeys (`S`, `M`, `,`/`.`, `Enter`, `A`) & Input Guards", () => {
  it("resolves S, comma, period, A, and M (log closed vs log open) accurately", () => {
    assert.equal(FIGHT_LOG_MODE_TOGGLE_EVENT, "ttd:fight-log-mode-toggle");

    // Live fight with log closed
    assert.equal(resolveFightHotkeyAction({ key: "s" }, BASE_HOTKEY_CTX), "skip_to_end");
    assert.equal(resolveFightHotkeyAction({ key: "S" }, BASE_HOTKEY_CTX), "skip_to_end");
    assert.equal(resolveFightHotkeyAction({ key: "," }, BASE_HOTKEY_CTX), "step_prev");
    assert.equal(resolveFightHotkeyAction({ key: "." }, BASE_HOTKEY_CTX), "step_next");
    assert.equal(resolveFightHotkeyAction({ key: "a" }, BASE_HOTKEY_CTX), "toggle_auto_pace");
    assert.equal(resolveFightHotkeyAction({ key: "A" }, BASE_HOTKEY_CTX), "toggle_auto_pace");
    assert.equal(resolveFightHotkeyAction({ key: "m" }, BASE_HOTKEY_CTX), "toggle_mute");
    assert.equal(resolveFightHotkeyAction({ key: "M" }, BASE_HOTKEY_CTX), "toggle_mute");
    assert.equal(resolveFightHotkeyAction({ key: " " }, BASE_HOTKEY_CTX), "toggle_play");
    assert.equal(resolveFightHotkeyAction({ key: "r" }, BASE_HOTKEY_CTX), "restart");
    assert.equal(resolveFightHotkeyAction({ key: "1" }, BASE_HOTKEY_CTX), "speed_0_5");
    assert.equal(resolveFightHotkeyAction({ key: "4" }, BASE_HOTKEY_CTX), "speed_4");
    assert.equal(resolveFightHotkeyAction({ key: "l" }, BASE_HOTKEY_CTX), "toggle_log");

    // Log open: S, comma, period, A, R, Space, 1-4 suppressed; M toggles Fight Log Summary/Full mode; L still toggles log
    const logCtx = { ...BASE_HOTKEY_CTX, logOpen: true };
    assert.equal(resolveFightHotkeyAction({ key: "s" }, logCtx), "none");
    assert.equal(resolveFightHotkeyAction({ key: "," }, logCtx), "none");
    assert.equal(resolveFightHotkeyAction({ key: "." }, logCtx), "none");
    assert.equal(resolveFightHotkeyAction({ key: "a" }, logCtx), "none");
    assert.equal(resolveFightHotkeyAction({ key: "r" }, logCtx), "none");
    assert.equal(resolveFightHotkeyAction({ key: " " }, logCtx), "none");
    for (const k of ["1", "2", "3", "4"]) assert.equal(resolveFightHotkeyAction({ key: k }, logCtx), "none");
    assert.equal(resolveFightHotkeyAction({ key: "m" }, logCtx), "toggle_log_mode");
    assert.equal(resolveFightHotkeyAction({ key: "M" }, logCtx), "toggle_log_mode");
    assert.equal(resolveFightHotkeyAction({ key: "l" }, logCtx), "toggle_log");
    assert.equal(resolveFightHotkeyAction({ key: "Enter" }, logCtx), "none");

    // Autopsy open and Verdict showing both suppress A
    assert.equal(resolveFightHotkeyAction({ key: "a" }, { ...BASE_HOTKEY_CTX, autopsyOpen: true }), "none");
    assert.equal(resolveFightHotkeyAction({ key: "a" }, { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: true }), "none");
    // Space never restarts ended fight (FP-34) or hijacks focused button (P1-5)
    assert.equal(resolveFightHotkeyAction({ key: " " }, { ...BASE_HOTKEY_CTX, isEnded: true }), "none");
    assert.equal(resolveFightHotkeyAction({ key: " " }, { ...BASE_HOTKEY_CTX, activeElement: { tagName: "BUTTON", getAttribute: () => "btn-fight-log" } }), "none");
    // Repeat suppresses toggle/action hotkeys while allowing ,/. beat stepping
    for (const key of ["m", "M", "a", "A", "l", "L", " ", "r", "s", "1", "2", "3", "4", "Enter"]) {
      assert.equal(resolveFightHotkeyAction({ key, repeat: true }, BASE_HOTKEY_CTX), "none", `repeat must suppress ${key}`);
    }
    assert.equal(resolveFightHotkeyAction({ key: "m", repeat: true }, logCtx), "none");
    assert.equal(resolveFightHotkeyAction({ key: "Enter", repeat: true }, { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: true }), "none");
    assert.equal(resolveFightHotkeyAction({ key: ",", repeat: true }, BASE_HOTKEY_CTX), "step_prev");
    assert.equal(resolveFightHotkeyAction({ key: ".", repeat: true }, BASE_HOTKEY_CTX), "step_next");
    assert.equal(resolveFightHotkeyAction({ key: ",", repeat: true }, logCtx), "none");
    const playbackSrc = fs.readFileSync(path.join(WEB_SRC, "ui/windows/fight/use_fight_playback.ts"), "utf8");
    assert.ok(playbackSrc.includes("!isOtherInteractiveButton(activeEl, false)"));
  });

  it("handles Enter for ended verdict pending, ended back-to-map, autopsy close, prep confirm, and button focus", () => {
    const otherBtn = { tagName: "BUTTON", getAttribute: (name: string) => (name === "data-testid" ? "btn-fight-new" : null) };
    const backBtn = { tagName: "BUTTON", getAttribute: (name: string) => (name === "data-testid" ? "btn-verdict-back-map" : null) };
    const barBackBtn = { tagName: "BUTTON", getAttribute: (name: string) => (name === "data-testid" ? "btn-fight-back-map" : null) };

    // Verdict pending (ended & !showVerdict & !logOpen) -> reveal_verdict
    assert.equal(
      resolveFightHotkeyAction({ key: "Enter" }, { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: false }),
      "reveal_verdict",
    );
    assert.equal(
      resolveFightHotkeyAction(
        { key: "Enter" },
        { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: false, activeElement: otherBtn },
      ),
      "none",
    );

    // Ended with verdict showing -> back_to_map unless another non-back button is focused
    assert.equal(
      resolveFightHotkeyAction({ key: "Enter" }, { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: true }),
      "back_to_map",
    );
    assert.equal(
      resolveFightHotkeyAction(
        { key: "Enter" },
        { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: true, activeElement: backBtn },
      ),
      "back_to_map",
    );
    assert.equal(
      resolveFightHotkeyAction(
        { key: "Enter" },
        { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: true, activeElement: barBackBtn },
      ),
      "back_to_map",
    );
    assert.equal(
      resolveFightHotkeyAction(
        { key: "Enter" },
        { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: true, activeElement: otherBtn },
      ),
      "none",
    );

    // Mid-fight autopsy open -> close_autopsy unless another button is focused
    assert.equal(
      resolveFightHotkeyAction({ key: "Enter" }, { ...BASE_HOTKEY_CTX, autopsyOpen: true }),
      "close_autopsy",
    );
    assert.equal(
      resolveFightHotkeyAction(
        { key: "Enter" },
        { ...BASE_HOTKEY_CTX, autopsyOpen: true, activeElement: otherBtn },
      ),
      "none",
    );

    // Fight Prep modal open: swallows S, comma, period, 1-4, L, M, A, Space, R; Enter confirms if callback exists
    const prepCtx = { ...BASE_HOTKEY_CTX, prepOpen: true, hasConfirmPrep: true };
    for (const key of ["s", ",", ".", "1", "2", "3", "4", "l", "m", "a", " ", "r"]) {
      assert.equal(resolveFightHotkeyAction({ key }, prepCtx), "none", `prepOpen must swallow ${key}`);
    }
    assert.equal(resolveFightHotkeyAction({ key: "Enter" }, prepCtx), "confirm_prep");
    assert.equal(resolveFightHotkeyAction({ key: "Enter" }, { ...prepCtx, hasConfirmPrep: false }), "none");
    assert.equal(resolveFightHotkeyAction({ key: "Enter" }, { ...prepCtx, activeElement: otherBtn }), "none");
  });

  it("suppresses hotkeys on Debug Console, text inputs, select, IME, modifiers, and allows range sliders", () => {
    // Debug Console open
    assert.equal(resolveFightHotkeyAction({ key: "s" }, { ...BASE_HOTKEY_CTX, debugConsoleOpen: true }), "none");
    assert.equal(resolveFightHotkeyAction({ key: "m" }, { ...BASE_HOTKEY_CTX, debugConsoleOpen: true }), "none");

    // Blocking overlay or Formation tab
    assert.equal(resolveFightHotkeyAction({ key: "s" }, { ...BASE_HOTKEY_CTX, blockingOverlay: true }), "none");
    assert.equal(resolveFightHotkeyAction({ key: "s" }, { ...BASE_HOTKEY_CTX, tab: "formation" }), "none");

    // Input, textarea, select, contentEditable
    assert.equal(
      resolveFightHotkeyAction({ key: "s" }, { ...BASE_HOTKEY_CTX, activeElement: { tagName: "INPUT", type: "text" } }),
      "none",
    );
    assert.equal(
      resolveFightHotkeyAction({ key: "m" }, { ...BASE_HOTKEY_CTX, activeElement: { tagName: "TEXTAREA" } }),
      "none",
    );
    assert.equal(
      resolveFightHotkeyAction({ key: "a" }, { ...BASE_HOTKEY_CTX, activeElement: { tagName: "SELECT" } }),
      "none",
    );
    assert.equal(
      resolveFightHotkeyAction({ key: "." }, { ...BASE_HOTKEY_CTX, activeElement: { tagName: "DIV", isContentEditable: true } }),
      "none",
    );

    // IME composing & modifiers
    assert.equal(resolveFightHotkeyAction({ key: "s", isComposing: true }, BASE_HOTKEY_CTX), "none");
    assert.equal(resolveFightHotkeyAction({ key: "s", keyCode: 229 }, BASE_HOTKEY_CTX), "none");
    assert.equal(resolveFightHotkeyAction({ key: "s", ctrlKey: true }, BASE_HOTKEY_CTX), "none");
    assert.equal(resolveFightHotkeyAction({ key: "Enter", metaKey: true }, { ...BASE_HOTKEY_CTX, isEnded: true, showVerdict: true }), "none");

    // Scrubbing range slider does NOT suppress playback hotkeys
    assert.equal(
      resolveFightHotkeyAction({ key: "." }, { ...BASE_HOTKEY_CTX, activeElement: { tagName: "INPUT", type: "range" } }),
      "step_next",
    );

    // Verify FightLogDrawer listens to FIGHT_LOG_MODE_TOGGLE_EVENT
    const logDrawerSrc = fs.readFileSync(path.join(WEB_SRC, "ui/windows/fight/FightLogDrawer.tsx"), "utf8");
    assert.ok(logDrawerSrc.includes("FIGHT_LOG_MODE_TOGGLE_EVENT"));
    assert.ok(logDrawerSrc.includes("setSummaryMode((v) => !v)"));
  });
});

describe("Item #3: Live Combat HUD Telegraphs (E12, E14, E15, E16)", () => {
  it("E12: derives sorted threshold notches and armed -> spent 1-HP Death-Refusal pip", () => {
    const rows = [
      makeRow({ index: 0, t_ms: 400, kind: "art", side: "A", name: "hanging-bells-toll" }),
      makeRow({ index: 1, t_ms: 2400, kind: "down", side: "A", name: "refused" }),
    ];
    const pb = makePlayback(rows, {
      death_refusal_source: "Nine Wicks",
      threshold_notches: [0.6, 0.25, 1.0, 0.0],
    });

    const before = computeSideTelegraphs(pb, "A", 1200);
    assert.deepEqual(before.thresholdNotches, [0.25, 0.5, 0.6, 0.75]);
    assert.equal(before.deathRefusal, "armed");
    assert.equal(before.deathRefusalSource, "Nine Wicks");

    const after = computeSideTelegraphs(pb, "A", 2500);
    assert.equal(after.deathRefusal, "spent");

    // Side B with no refusal hints or rows stays "none"
    const sideB = computeSideTelegraphs(pb, "B", 2500);
    assert.equal(sideB.deathRefusal, "none");

    // Also arms from future `down:window` row even when hint is absent
    const pbWindow = makePlayback([makeRow({ index: 0, t_ms: 3000, kind: "down", side: "B", name: "window" })]);
    assert.equal(computeSideTelegraphs(pbWindow, "B", 1000).deathRefusal, "armed");
    assert.equal(computeSideTelegraphs(pbWindow, "B", 3100).deathRefusal, "spent");
  });

  it("E14: caps at 6 slots in priority order (Dipper -> Empower -> Counters) and tracks Dipper 0..7 & Empower consume", () => {
    const rows = [
      makeRow({ index: 0, t_ms: 200, kind: "step", side: "A", name: "the-handle-points-east", values: [6] }),
      makeRow({ index: 1, t_ms: 400, kind: "empower", side: "A", name: "third-price" }),
      makeRow({ index: 2, t_ms: 500, kind: "stacks", side: "A", other: "A", name: "ice", values: [3, 9000, 1] }),
      makeRow({ index: 3, t_ms: 510, kind: "stacks", side: "A", other: "A", name: "fold", values: [8, 9000, 1] }),
      makeRow({ index: 4, t_ms: 520, kind: "stacks", side: "A", other: "A", name: "tolls", values: [7, 9000, 1] }),
      makeRow({ index: 5, t_ms: 530, kind: "stacks", side: "A", other: "A", name: "tide", values: [2, 9000, 1] }),
      makeRow({ index: 6, t_ms: 540, kind: "stacks", side: "A", other: "A", name: "seal", values: [4, 9000, 1] }),
      makeRow({ index: 7, t_ms: 550, kind: "stacks", side: "A", other: "A", name: "plumage", values: [3, 9000, 1] }),
      makeRow({ index: 8, t_ms: 560, kind: "stacks", side: "A", other: "A", name: "cloud", values: [2, 9000, 1] }),
      makeRow({ index: 9, t_ms: 570, kind: "stacks", side: "A", other: "A", name: "stagnation", values: [5, 9000, 1] }),
      makeRow({ index: 10, t_ms: 580, kind: "stacks", side: "A", other: "A", name: "measure", values: [1, 9000, 1] }),
      // Next hit consumes empower and raises Dipper to 7/7
      makeRow({ index: 11, t_ms: 1200, kind: "hit", side: "A", other: "B", name: "sword-cut", values: [30, 25, 175, 120, 200, 110, 0] }),
      makeRow({ index: 12, t_ms: 1300, kind: "step", side: "A", name: "the-handle-points-east", values: [7] }),
    ];
    const pb = makePlayback(rows, { has_dipper: true });

    const mid = computeSideTelegraphs(pb, "A", 800);
    assert.equal(mid.slots.length, MAX_TELEGRAPH_SLOTS);
    assert.equal(mid.slots[0]?.kind, "dipper");
    if (mid.slots[0]?.kind === "dipper") {
      assert.equal(mid.slots[0].stars, 6);
      assert.equal(mid.slots[0].pulseGold, true);
      assert.equal(mid.slots[0].eastReady, false);
    }
    assert.equal(mid.slots[1]?.kind, "empower");
    // Remaining 4 slots are near-cashout counters (cur >= cap - 1) pulsing gold!
    const counters = mid.slots.slice(2);
    assert.equal(counters.length, 4);
    for (const c of counters) {
      assert.equal(c.kind, "counter");
      if (c.kind === "counter") assert.equal(c.pulseGold, true);
    }

    // After hit at 1200ms and 7th star at 1300ms: empower consumed, dipper eastReady
    const post = computeSideTelegraphs(pb, "A", 1400);
    assert.equal(post.slots.length, MAX_TELEGRAPH_SLOTS);
    assert.equal(post.slots.some((s) => s.kind === "empower"), false, "hit must consume queued empower");
    assert.equal(post.slots[0]?.kind, "dipper");
    if (post.slots[0]?.kind === "dipper") {
      assert.equal(post.slots[0].stars, 7);
      assert.equal(post.slots[0].eastReady, true);
      assert.equal(post.slots[0].pulseGold, true);
    }
  });

  it("E15: derives Jade Composed vs Amber Pressing rhythm, dual coexisting stances & Wall/Fuse/Held-Rest/Silence pills", () => {
    const rows = [
      makeRow({ index: 0, t_ms: 200, kind: "rhythm", side: "A", name: "pressing", values: [1, 0] }),
      makeRow({ index: 1, t_ms: 500, kind: "art", side: "A", name: "bark-closes" }),
      makeRow({ index: 2, t_ms: 700, kind: "art", side: "A", name: "rooted-form" }),
      makeRow({ index: 3, t_ms: 800, kind: "effect", side: "A", name: "bind-the-flame-wall" }),
      makeRow({ index: 4, t_ms: 900, kind: "status", side: "A", other: "A", name: "held_rest", values: [1, 2900] }),
      makeRow({ index: 5, t_ms: 1000, kind: "status", side: "B", other: "A", name: "silence", values: [1, 3500] }),
      makeRow({ index: 6, t_ms: 1800, kind: "rhythm", side: "A", name: "composed", values: [2, 1] }),
      makeRow({ index: 7, t_ms: 2000, kind: "effect", side: "A", name: "bind-the-flame-fuse" }),
    ];
    const pb = makePlayback(rows);

    const t1 = computeSideTelegraphs(pb, "A", 1200);
    assert.equal(t1.rhythm, "pressing");
    assert.deepEqual(t1.stances, ["Bark Closes", "Rooted Form"]);
    assert.deepEqual(
      t1.modePills.map((p) => p.id),
      ["wall", "held_rest", "silence"],
    );

    const t2 = computeSideTelegraphs(pb, "A", 2200);
    assert.equal(t2.rhythm, "composed");
    assert.deepEqual(
      t2.modePills.map((p) => p.id),
      ["fuse", "held_rest", "silence"],
    );

    // Never fabricate Composed on a fighter that has emitted no rhythm/movement rows
    const calmPb = makePlayback([]);
    assert.equal(computeSideTelegraphs(calmPb, "B", 1000).rhythm, "neutral");
    assert.equal(computeSideTelegraphs(calmPb, "B", 2200).rhythm, "neutral");

    // Non-movement explicit rhythm "pressing" stays pressing < 2000ms and settles to composed >= 2000ms
    const nativePressPb = makePlayback([makeRow({ index: 0, t_ms: 200, kind: "rhythm", side: "A", name: "pressing", values: [1, 0] })]);
    assert.equal(computeSideTelegraphs(nativePressPb, "A", 1200).rhythm, "pressing");
    assert.equal(computeSideTelegraphs(nativePressPb, "A", 2200).rhythm, "composed");

    // Real Rust movement row carrying an art slug & movement index does not fabricate rhythm
    const artMovePb = makePlayback([makeRow({ index: 0, t_ms: 300, kind: "movement", side: "A", name: "nine-shao-first-movement", values: [2] })]);
    assert.equal(computeSideTelegraphs(artMovePb, "A", 500).rhythm, "neutral");
  });

  it("regression: fight polish at t=3250ms never conflicts pressing vs Composed across header and strip", () => {
    const polishPb = makePlayback([
      makeRow({ index: 0, t_ms: 2300, kind: "hit", side: "A", other: "B", name: "water_dragon_seal", values: [900, 900, 9100, 6000, 10000, 6000, 0] }),
      makeRow({ index: 1, t_ms: 3100, kind: "movement", side: "A", name: "pressing", values: [1] }),
      makeRow({ index: 2, t_ms: 3250, kind: "art", side: "A", name: "answering-cut", values: [40, 10000, 5960] }),
      makeRow({ index: 3, t_ms: 3250, kind: "hit", side: "A", other: "B", name: "answering-cut", values: [1200, 1200, 7900, 6000, 10000, 5960, 0] }),
      makeRow({ index: 4, t_ms: 5800, kind: "movement", side: "A", name: "composed", values: [0] }),
    ], { hp_max: 10000, qi_max: 6000 }, { hp_max: 10000, qi_max: 6000 });
    assert.equal(computeSideTelegraphs(polishPb, "A", 3250).rhythm, "pressing");
    assert.equal(computeSideTelegraphs(polishPb, "A", 5500).rhythm, "pressing");
    assert.equal(computeSideTelegraphs(polishPb, "A", 5800).rhythm, "composed");
    assert.equal(computeSideTelegraphs(polishPb, "B", 3250).rhythm, "neutral");

    const vitalsHtml = renderToStaticMarkup(React.createElement(FightVitalsRow, {
      sideAName: "Alpha", sideARealm: 2, sideAElement: "ice", sideAStance: "pressing",
      trayA: computeFighterTraySummary(polishPb, "A", 3250, 1.0, 0.99, "en"),
      sideBName: "Beta", sideBRealm: 2, sideBElement: "wood", sideBStance: "neutral",
      trayB: computeFighterTraySummary(polishPb, "B", 3250, 0.79, 1.0, "en"),
      playback: polishPb, tMs: 3250, colorblind: false,
    }));
    assert.ok(vitalsHtml.includes("ttd-fight-unit-scrim--pressing"));
    assert.ok(vitalsHtml.includes('data-testid="fight-stance-a" data-rhythm="pressing">Pressing</span>'));
    assert.ok(vitalsHtml.includes('data-testid="fight-stance-b" data-rhythm="neutral">Neutral</span>'));
    assert.equal(vitalsHtml.includes("fight-rhythm-a"), false);
    assert.equal(vitalsHtml.includes("fight-rhythm-b"), false);
    assert.equal(vitalsHtml.includes("Composed"), false);
  });

  it("E16: derives Indigo Soul Integrity bar visibility, parityRatio = min(HP%, Soul%), and all 5 Ward-Intent glyphs", () => {
    assert.equal(classifyWardIntentName("s2a-a6-spirit-parasol-canopy"), "canopy");
    assert.equal(classifyWardIntentName("s2a-a3-counter-thorns-shell"), "reflect");
    assert.equal(classifyWardIntentName("s2a-a4-cornerstone-reserved-ward"), "reserved");
    assert.equal(classifyWardIntentName("s2a-a1-pear-blossom-ward"), "drain");
    assert.equal(classifyWardIntentName("s2a-a2-simmer-lid-cast-ward"), "cast");

    // No soul art / rows -> soul bar hidden
    const noSoulPb = makePlayback([]);
    assert.equal(computeSideTelegraphs(noSoulPb, "A", 500).soul.visible, false);

    // Soul damage on Side A (hp_max = 200): 40 HP hit -> 0.8 HP; 120 Soul dmg -> 0.4 Soul -> parity = 0.4
    const rows = [
      makeRow({ index: 0, t_ms: 300, kind: "tal_ward", side: "A", name: "s2a-a6-spirit-parasol-canopy", values: [50, 9000] }),
      makeRow({ index: 1, t_ms: 400, kind: "effect", side: "A", name: "ward_raise:s2a-a3-counter-thorns-shell", values: [40, 9000, 1, 40, 1] }),
      makeRow({ index: 2, t_ms: 500, kind: "effect", side: "A", name: "ward_raise:s2a-a4-cornerstone-reserved-ward", values: [30, 9000, 2, 30, 1] }),
      makeRow({ index: 3, t_ms: 600, kind: "effect", side: "A", name: "ward_raise:s2a-a1-pear-blossom-ward", values: [30, 9000, 3, 30, 1] }),
      makeRow({ index: 4, t_ms: 700, kind: "effect", side: "A", name: "ward_raise:s2a-a2-simmer-lid-cast-ward", values: [30, 9000, 4, 30, 1] }),
      makeRow({ index: 5, t_ms: 1000, kind: "hit", side: "B", other: "A", name: "slash", values: [40, 40, 160, 120, 200, 100, 0] }),
      makeRow({ index: 6, t_ms: 1500, kind: "soul", side: "B", other: "A", name: "soul-prick", values: [120, 0, 160, 120] }),
    ];
    const pb = makePlayback(rows, { has_soul_art: true, hp_max: 200 });

    const snap = computeSideTelegraphs(pb, "A", 1800);
    assert.equal(snap.soul.visible, true);
    assert.equal(snap.soul.cur, 80);
    assert.equal(snap.soul.max, 200);
    assert.ok(Math.abs(snap.soul.ratio - 0.4) < 1e-6);
    assert.ok(Math.abs(snap.soul.parityRatio - 0.4) < 1e-6);
    assert.deepEqual(snap.wardIntents, ["canopy", "reflect", "reserved", "drain", "cast"]);

    // When HP drops below Soul (override hpRatio = 0.25 < soul 0.40), parityRatio tracks min = 0.25
    const lowerHp = computeSideTelegraphs(pb, "A", 1800, 0.25);
    assert.ok(Math.abs(lowerHp.soul.parityRatio - 0.25) < 1e-6);

    // Forward/backward scrub determinism
    const at500First = computeSideTelegraphs(pb, "A", 500);
    const at1800 = computeSideTelegraphs(pb, "A", 1800);
    const at500Again = computeSideTelegraphs(pb, "A", 500);
    assert.notDeepEqual(at500First, at1800);
    assert.deepEqual(at500Again, at500First);
  });

  it("SSR renders <FightTelegraphStrip /> & <FightVitalsRow /> with crisp testids and Okabe-Ito colorblind mode", () => {
    const rows = [
      makeRow({ index: 0, t_ms: 200, kind: "rhythm", side: "A", name: "composed", values: [2, 0] }),
      makeRow({ index: 1, t_ms: 300, kind: "step", side: "A", name: "the-handle-points-east", values: [6] }),
      makeRow({ index: 2, t_ms: 400, kind: "empower", side: "A", name: "assay" }),
      makeRow({ index: 3, t_ms: 500, kind: "stacks", side: "A", other: "A", name: "ice", values: [3, 9000, 1] }),
      makeRow({ index: 4, t_ms: 600, kind: "soul", side: "B", other: "A", name: "soul-ledger", values: [50, 0, 180, 100] }),
      makeRow({ index: 5, t_ms: 700, kind: "tal_ward", side: "A", name: "s2a-a6-spirit-parasol-canopy", values: [60, 9000] }),
    ];
    const pb = makePlayback(
      rows,
      {
        death_refusal_source: "Nine Wicks",
        threshold_notches: [0.25, 0.5, 0.75],
        has_dipper: true,
        has_soul_art: true,
        ward_intents: ["canopy", "reflect"],
      },
      { ward_intents: ["reserved"] },
    );

    const teleA = computeSideTelegraphs(pb, "A", 800);
    const stripHtml = renderToStaticMarkup(
      React.createElement(FightTelegraphStrip, { side: "A", telegraphs: teleA, colorblind: true, lang: "en" }),
    );
    assert.ok(stripHtml.includes('data-testid="fight-telegraphs-a"'));
    assert.ok(stripHtml.includes('data-colorblind="true"'));
    assert.ok(stripHtml.includes("ttd-tele-strip--cb"));
    assert.ok(stripHtml.includes('data-testid="fight-soul-bar-a"'));
    assert.ok(stripHtml.includes('data-testid="fight-soul-parity-a"'));
    assert.ok(stripHtml.includes('data-testid="fight-death-refusal-a"'));
    assert.ok(stripHtml.includes('data-testid="fight-dipper-a"'));
    assert.ok(stripHtml.includes('data-testid="fight-empower-a"'));
    assert.ok(stripHtml.includes('data-testid="fight-counter-ice-a"'));
    assert.ok(stripHtml.includes('data-testid="fight-ward-intent-a"'));

    // Full FightVitalsRow integration renders E12 HP threshold notches and rhythm halo class
    const trayA = computeFighterTraySummary(pb, "A", 800, 0.9, 0.8, "en");
    const trayB = computeFighterTraySummary(pb, "B", 800, 1.0, 1.0, "en");
    const vitalsHtml = renderToStaticMarkup(React.createElement(FightVitalsRow, {
      sideAName: "Alpha", sideARealm: 2, sideAElement: "metal", sideAStance: "Balanced", trayA,
      sideBName: "Beta", sideBRealm: 2, sideBElement: "water", sideBStance: "Guarded", trayB,
      playback: pb, tMs: 800, colorblind: false,
    }));
    assert.ok(vitalsHtml.includes("ttd-fight-unit-scrim--composed"));
    assert.ok(vitalsHtml.includes('data-testid="fight-stance-a" data-rhythm="composed">Composed</span>'));
    assert.ok(vitalsHtml.includes('data-testid="fight-stance-b" data-rhythm="neutral">Neutral</span>'));
    assert.equal(vitalsHtml.includes("fight-rhythm-a"), false);
    assert.ok(vitalsHtml.includes('data-testid="fight-hp-notch-a-25"'));
    assert.ok(vitalsHtml.includes('data-testid="fight-hp-notch-a-50"'));
    assert.ok(vitalsHtml.includes('data-testid="fight-hp-notch-a-75"'));
    assert.ok(vitalsHtml.includes('data-testid="fight-telegraphs-a"'));
    assert.ok(vitalsHtml.includes('data-testid="fight-ward-intent-b"'));

    // Regression P1-6: telegraphs.rhythm === "neutral" is authoritative over heuristic stance prop
    const emptyPb = makePlayback([]);
    const neutralHtml = renderToStaticMarkup(React.createElement(FightVitalsRow, {
      sideAName: "Alpha", sideARealm: 2, sideAElement: "metal", sideAStance: "pressing", trayA,
      sideBName: "Beta", sideBRealm: 2, sideBElement: "water", sideBStance: "Guarded", trayB,
      playback: emptyPb, tMs: 800, colorblind: false,
    }));
    assert.ok(neutralHtml.includes('data-testid="fight-stance-a" data-rhythm="neutral">Neutral</span>'));
    assert.ok(neutralHtml.includes('data-testid="fight-stance-b" data-rhythm="neutral">Neutral</span>'));
    assert.equal(neutralHtml.includes("ttd-fight-unit-scrim--pressing"), false);
  });

  it("regression P1-7 & R2 Seat 1 P1-2/P1-4: modal guard, unnamed cleanse partial debuff decrement, and debug tab switch", () => {
    const src = fs.readFileSync(path.join(WEB_SRC, "ui/hud/use_shell_hotkeys.ts"), "utf8");
    assert.ok(src.includes('[data-testid="overlay-title_new_game"][data-dismissible="false"]') && src.includes('[data-dismissible="false"] [data-testid="overlay-title_new_game"]'));
    const cleansePb = makePlayback([
      makeRow({ index: 0, t_ms: 200, kind: "stacks", side: "B", other: "A", name: "ice", values: [3, 9000, 0] }),
      makeRow({ index: 1, t_ms: 250, kind: "stacks", side: "A", other: "A", name: "fold", values: [5, 5000, 1] }),
      makeRow({ index: 2, t_ms: 300, kind: "status", side: "B", other: "A", name: "silence", values: [1, 6000] }),
      makeRow({ index: 3, t_ms: 800, kind: "cleanse", side: "A", other: "A", name: "", values: [1] }),
      makeRow({ index: 4, t_ms: 1500, kind: "cleanse", side: "A", other: "A", name: "silence", values: [1] }),
    ]);
    const afterUnnamed = computeSideTelegraphs(cleansePb, "A", 1000);
    const ice = afterUnnamed.slots.find((s) => s.kind === "counter" && s.id === "ice");
    const fold = afterUnnamed.slots.find((s) => s.kind === "counter" && s.id === "fold");
    assert.ok(ice?.kind === "counter" && ice.cur === 2 && ice.cap === 4 && fold?.kind === "counter" && fold.cur === 5);
    assert.equal(afterUnnamed.modePills.some((p) => p.id === "silence"), true);
    assert.equal(computeSideTelegraphs(cleansePb, "A", 1600).modePills.some((p) => p.id === "silence"), false);
    const screenSrc = fs.readFileSync(path.join(WEB_SRC, "ui/windows/fight/FightScreen.tsx"), "utf8");
    const sessSrc = fs.readFileSync(path.join(WEB_SRC, "ui/windows/fight/use_fight_session.ts"), "utf8");
    assert.ok(screenSrc.includes('props.section === "debug"') && screenSrc.includes("setTab, setLogOpen"));
    assert.ok(sessSrc.includes('setTab?.("fight")') && sessSrc.includes("setLogOpen?.(false)"));
  });
});

describe("Lane B Hygiene: <= 600 LOC, LF-only, 0 as any / as unknown as, 0 three in ui/", () => {
  it("passes all size, encoding, and banned-syntax invariants across every modified/created file", () => {
    const files = [
      "ui/windows/fight/use_fight_playback.ts",
      "ui/windows/fight/FightScreen.tsx",
      "ui/windows/fight/FightVitalsHeader.tsx",
      "ui/windows/fight/FightLogDrawer.tsx",
      "ui/windows/fight/fight_hud_telegraphs.ts",
      "ui/windows/fight/FightTelegraphStrip.tsx",
      "ui/windows/fight/fight_living.css",
    ];
    for (const rel of files) {
      const full = path.join(WEB_SRC, rel);
      const buf = fs.readFileSync(full);
      assert.equal(buf.includes(13), false, `${rel} must be LF-only (0 CR bytes)`);
      const text = buf.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC (${loc})`);
      if (rel.endsWith(".ts") || rel.endsWith(".tsx")) {
        assert.equal(/\bas\s+any\b/.test(text), false, `${rel} contains 'as any'`);
        assert.equal(/\bas\s+unknown\s+as\b/.test(text), false, `${rel} contains 'as unknown as'`);
        assert.equal(/from\s+["']three["']/.test(text), false, `${rel} imports three in ui/`);
        const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} contains raw #hex`);
        assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(codeOnly), false, `${rel} contains raw rgb()/hsl()`);
      }
    }
  });
});
