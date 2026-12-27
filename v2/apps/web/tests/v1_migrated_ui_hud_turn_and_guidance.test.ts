/**
 * Wave 15 Stage S2c (`U03`) — Migrated v1 UI Contract Tests:
 * HUD Readouts, Turn Controller, Alerts, Toasts, Outliner, Onboarding & Focus Comparison.
 *
 * Migrated from v1 oracle suites:
 * - `integration/ui/guidance_ui_and_determinism_test.gd`
 * - `unit/ui/audio_toast_and_turn_feel_test.gd`
 * - `unit/ui/ui_turn_controller_test.gd`
 * - `unit/ui/ui_outliner_test.gd`
 * - `unit/ui/ui_focus_comparison_test.gd`
 * - `unit/ui/ui_hud_readouts_test.gd`
 *
 * Pure Node test runner (`node --test`), strict typing, pure LF, `<= 600` LOC.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { CharacterView, FrontendBlock, PendingModalView } from "@ttd/bridge-types";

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
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const DATA_DIR = path.resolve(HERE, "../../../../assets/data");

const {
  TURN_FOCUS_OPTIONS,
  formatCultivationHud,
  formatDateLong,
  formatLifespanLeft,
  formatStoneCount,
  parseRealmCurves,
  seasonIconUrl,
  turnFocusLabel,
} = await import("../src/ui/hud/hud_format.js");
const {
  buildHudAlerts,
  computePendingSig,
  readDismissedHint,
  saveDismissedHint,
} = await import("../src/ui/overlays/hud_overlays_helpers.js");
const {
  OUTLINER_PINS_MAX,
  buildStructuredPin,
  resolveRegionFocusTile,
  toggleFrontendPin,
} = await import("../src/ui/shell/app_shell_helpers.js");
const {
  UI_COMPACT_WIDTH,
  UI_HISTORY_MAX,
  UI_OUTLINER_PINS_MAX,
  UI_PANEL_SHARE,
  UI_WIDTH_OVERRIDE_KINDS,
  computePanelDrawerWidthPx,
} = await import("../src/ui/shell/ui_windows_config.js");
const { buildAdvanceSeasonCommand } = await import("../src/ui/shell/session_ops.js");
const { focusVerbToTurnVerb } = await import("../src/ui/shell/shared_session.js");

function makeStatRow(key: string, label: string, total: number): CharacterView["stats"][number] {
  return { key, label, unit: "flat", total, breakdown: { label_key: key, total, steps: [] } };
}

function makePlayer(overrides: Partial<CharacterView> = {}): CharacterView {
  return {
    person_id: "p1",
    name: "Lâm Phong",
    age: 30,
    lifespan_max: 120,
    alive: true,
    realm_index: 0,
    realm_name: "Qi Refining",
    stage: 1,
    level: 5,
    tu_vi: 62.9,
    stats: [
      makeStatRow("tu_vi_req", "Req", 100),
      makeStatRow("tu_vi_rate_season", "Rate", 12.5),
    ],
    ...overrides,
  } as CharacterView;
}

function makeFrontend(overrides: Partial<FrontendBlock> = {}): FrontendBlock {
  return {
    outliner_pins: [],
    focus_baselines: {},
    once_per_bottleneck: false,
    once_per_lifespan: false,
    observer_last_run_speed: "1x",
    observer_auto_pause: {
      watched_npc_death: true,
      watched_npc_duel: false,
      world_realm_ascension_hoa_than_plus: true,
      watched_sect_war_or_treaty: true,
      watched_sect_succession_or_rebellion: false,
      world_catastrophe_or_cycle: true,
      watched_betrayal: false,
      watched_npc_arc_climax: true,
      watched_milestone: false,
      watched_npc_realm_breakthrough: false,
      watched_npc_major_bond: false,
      watched_arc_stage_advance: false,
      world_artifact_forged_or_claimed: false,
      world_era_change: true,
      run_until_target_reached: true,
      era_shift: true,
      great_power_shift: false,
      preset: "story",
      spoiler_safe_duels: true,
    },
    observer_drawer_open: false,
    map_traveler_filter: { mortal: "all", observer: "watched" },
    observer_map_lens: "sect_realms",
    outliner_pins_structured: [],
    focus_baselines_structured: {},
    first_steps_dismissed: false,
    first_steps_done: [],
    ...overrides,
  };
}

function makeMemoryStorage(): Storage {
  const map = new Map<string, string>();
  return {
    get length() { return map.size; },
    clear() { map.clear(); },
    getItem(k: string) { return map.get(k) ?? null; },
    key(i: number) { return Array.from(map.keys())[i] ?? null; },
    removeItem(k: string) { map.delete(k); },
    setItem(k: string, v: string) { map.set(k, v); },
  };
}

describe("U03 — HUD Readouts (hud_format.ts)", () => {
  it("clamps cultivation share to [0, 100], treats req <= 0 as 100%, and floors fractional percentages", () => {
    const p62 = formatCultivationHud(makePlayer({ tu_vi: 62.9 }), [], "en");
    assert.equal(p62.pct, 62, "62.9 / 100 floors to 62%");
    assert.equal(p62.deltaText, "+12.5%");
    assert.ok(p62.label.includes("Qi Refining") && p62.label.includes("62%"));

    const pOver = formatCultivationHud(makePlayer({ tu_vi: 150 }), [], "en");
    assert.equal(pOver.pct, 100, "over requirement clamps to 100%");
    assert.equal(pOver.deltaText, "", "at 100% hides +delta");

    const pNeg = formatCultivationHud(makePlayer({ tu_vi: -5 }), [], "en");
    assert.equal(pNeg.pct, 0, "below zero clamps to 0%");

    const pZeroReq = formatCultivationHud(
      makePlayer({
        tu_vi: 10,
        stats: [makeStatRow("tu_vi_req", "Req", 0)],
      }),
      [],
      "vi",
    );
    assert.equal(pZeroReq.pct, 100, "req <= 0 reads 100%");
    assert.ok(pZeroReq.label.includes("Luyện Khí"));

    const pNull = formatCultivationHud(null, [], "en_PSEUDO");
    assert.equal(pNull.pct, 0);
    assert.ok(pNull.label.startsWith("««"));

    // Parses real cultivation_realms.json curves and computes fallback progress when stats omit tu_vi_req.
    const realmsRaw: unknown = JSON.parse(fs.readFileSync(path.join(DATA_DIR, "cultivation_realms.json"), "utf8"));
    const curves = parseRealmCurves(realmsRaw);
    assert.ok(curves.length >= 5, "cultivation_realms.json parses all 5 realms");
    const fallbackHud = formatCultivationHud(
      makePlayer({ realm_index: 1, level: 12, tu_vi: 10, stats: [] }),
      curves,
      "zh_CN",
    );
    assert.ok(fallbackHud.label.includes("筑基"));
    assert.equal(Number.isFinite(fallbackHud.pct), true);
  });

  it("enforces exact lifespan warn (<= 10%) and urgent (<= 3% or <= 5y) boundaries without negatives", () => {
    const ok11 = formatLifespanLeft(89, 100, "en");
    assert.equal(ok11.severity, "normal");
    assert.equal(ok11.warning, false);
    assert.equal(ok11.text, "11y left");

    const warn10 = formatLifespanLeft(90, 100, "en");
    assert.equal(warn10.severity, "warn");
    assert.equal(warn10.warning, true);
    assert.equal(warn10.text, "10y left");

    const urgent5 = formatLifespanLeft(195, 200, "vi");
    assert.equal(urgent5.severity, "urgent", "<= 5y triggers urgent even if frac is 2.5%");
    assert.equal(urgent5.text, "Còn 5n");

    const urgent3pct = formatLifespanLeft(970, 1000, "zh_CN");
    assert.equal(urgent3pct.severity, "urgent", "exact 3% triggers urgent even with 30y left");
    assert.equal(urgent3pct.text, "剩余 30 年");

    const pastMax = formatLifespanLeft(230, 220, "en");
    assert.equal(pastMax.severity, "urgent");
    assert.equal(pastMax.text, "0y left", "never negative");

    const zeroMax = formatLifespanLeft(10, 0, "en_PSEUDO");
    assert.equal(zeroMax.severity, "urgent");
    assert.ok(zeroMax.text.startsWith("««"));
  });

  it("formats Spirit Stones, long calendar dates, season icons, and focus labels across all 4 locales", () => {
    assert.equal(formatStoneCount(0, "en"), "0");
    assert.equal(formatStoneCount(999, "en"), "999");
    assert.equal(formatStoneCount(1240, "en"), "1,240");
    assert.equal(formatStoneCount(1234567, "en"), "1,234,567");
    assert.equal(formatStoneCount(-1500, "en"), "-1,500");
    assert.equal(formatStoneCount(1240, "vi"), "1.240");
    assert.equal(formatStoneCount(Number.NaN, "en"), "0");

    assert.equal(formatDateLong(1200, 0, "en"), "Spring, year 1200");
    assert.equal(formatDateLong(1200, 1, "vi"), "Hạ, năm 1200");
    assert.equal(formatDateLong(1200, 2, "zh_CN"), "1200年 · 秋");
    assert.equal(formatDateLong(1200, -1, "en"), "Winter, year 1200");
    assert.equal(formatDateLong(1200, 4, "en"), "Spring, year 1200");
    assert.ok(formatDateLong(1200, 0, "en_PSEUDO").startsWith("««"));

    assert.equal(seasonIconUrl(0), "/assets/icons/hud/season_spring.png");
    assert.equal(seasonIconUrl(1), "/assets/icons/hud/season_summer.png");
    assert.equal(seasonIconUrl(2), "/assets/icons/hud/season_autumn.png");
    assert.equal(seasonIconUrl(3), "/assets/icons/hud/season_winter.png");
    assert.equal(seasonIconUrl(-1), "/assets/icons/hud/season_winter.png");

    assert.equal(TURN_FOCUS_OPTIONS.length, 4);
    assert.equal(turnFocusLabel("cultivate", "en"), "Cultivate");
    assert.equal(turnFocusLabel("closed_door", "vi"), "Bế quan");
    assert.equal(turnFocusLabel("explore", "zh_CN"), "探索");
    assert.ok(turnFocusLabel("mission", "en_PSEUDO").startsWith("««"));
    assert.equal(turnFocusLabel("unknown", "en"), "Cultivate", "unknown focus falls back to Cultivate");
  });
});

describe("U03 — AlertRow Precedence, Snooze Rules & Overflow Accounting", () => {
  it("builds blocking alerts for all 6 modal kinds, warns at <= 10% lifespan, and honors snooze", () => {
    const cases: ReadonlyArray<readonly [PendingModalView["payload"], string, string]> = [
      [{ kind: "event", event_id: "ev1", title: "Mountain Stele", body_markup: "", choices: [] }, "pending-event-ev1", "overlay:event_modal"],
      [{ kind: "mercy", fight_id: "f1", opponent_name: "Hắc Sát", opponent_id: "p9", options: ["spare", "rob"] }, "pending-mercy-f1", "overlay:event_modal"],
      [{ kind: "perk_picker", prompt: "Choose", offers: [{ perk_id: "pk1", title: "P1", rarity: "spirit", summary: "" }] }, "pending-perk", "overlay:perk_picker"],
      [{ kind: "life_over", person_name: "Lâm Phong", death_cause: "Old age", sandbox_active: false }, "pending-life-over", "overlay:event_modal"],
      [{ kind: "way_glimpse", way_id: null, offers: [{ slot_index: 0, way_id: "kiem", name: "Kiếm", category: "arms", source: "build_affinity", summary: "" }] }, "pending-way-glimpse", "dao_do"],
      [{ kind: "tribulation_reward", target_realm_index: 2, rewards: [{ reward_id: "r1", title: "R1", summary: "" }] }, "pending-tribulation-reward", "tribulation"],
    ];

    for (const [payload, expectedId, expectedTarget] of cases) {
      const modal: PendingModalView = { has_pending: true, payload };
      const alerts = buildHudAlerts("en", modal, makePlayer({ age: 30, lifespan_max: 120 }), null, new Set());
      const blk = alerts.find((a) => a.id === expectedId);
      assert.ok(blk !== undefined, `blocking alert created for ${payload.kind}`);
      assert.equal(blk.severity, "blocking");
      assert.equal(blk.snoozable, false, `blocking ${payload.kind} must not be snoozable`);
      assert.equal(blk.targetWindow, expectedTarget);
      assert.ok(computePendingSig(modal).length > 0, `pending signature non-empty for ${payload.kind}`);
    }

    assert.equal(computePendingSig({ payload: { kind: "none" } } as PendingModalView), "");

    // Low-lifespan warning triggers at <= 10% remaining and IS snoozable.
    const lowLifePlayer = makePlayer({ age: 108, lifespan_max: 120 });
    const withWarn = buildHudAlerts("vi", null, lowLifePlayer, null, new Set());
    const lifeAlert = withWarn.find((a) => a.id === "low-lifespan");
    assert.ok(lifeAlert !== undefined && lifeAlert.severity === "warning" && lifeAlert.summary === "12n");

    const snoozed = buildHudAlerts("vi", null, lowLifePlayer, null, new Set(["low-lifespan"]));
    assert.equal(snoozed.some((a) => a.id === "low-lifespan"), false, "snoozed warning filtered out");

    // Error-code fallback alerts for glimpse_waiting & tribulation_reward_waiting stay blocking.
    const errGlimpse = buildHudAlerts("en", null, null, "glimpse_waiting: choose first", new Set());
    assert.equal(errGlimpse[0]?.id, "blocker-glimpse-waiting");
    assert.equal(errGlimpse[0]?.severity, "blocking");
    const errTrib = buildHudAlerts("en", null, null, "tribulation_reward_waiting: claim reward", new Set());
    assert.equal(errTrib[0]?.id, "blocker-tribulation-reward-waiting");
    assert.equal(errTrib[0]?.severity, "blocking");

    // AlertRow.tsx enforces blocking -> warning -> opportunity sort, compact 4 / wide 8 caps, +N! / +N overflow, and non-snoozable blocking alerts.
    const alertSrc = fs.readFileSync(path.join(SRC, "ui/hud/AlertRow.tsx"), "utf8");
    assert.ok(alertSrc.includes("const maxShown = compact ? 4 : 8"));
    assert.ok(alertSrc.includes("SEVERITY_ORDER[a.severity] - SEVERITY_ORDER[b.severity]"));
    assert.ok(alertSrc.includes('alert.severity !== "blocking"'), "blocking alerts cannot be snoozed");
    assert.ok(alertSrc.includes("+{hiddenBlocking}!") && alertSrc.includes("+{hiddenOther}"));
  });
});

describe("U03 — Outliner Pins, TurnControls, ToastStack, Onboarding & FocusComparison", () => {
  it("enforces Outliner pin cap 12, dedup, structured kind tagging, and ADR-0007 FrontendBlock round-trip", () => {
    assert.equal(OUTLINER_PINS_MAX, 12);
    assert.equal(UI_OUTLINER_PINS_MAX, 12);
    assert.equal(UI_COMPACT_WIDTH, 1500);
    assert.equal(UI_HISTORY_MAX, 20);
    assert.equal(UI_PANEL_SHARE, 0.33);
    assert.equal(UI_WIDTH_OVERRIDE_KINDS["economy"], 0.46);
    assert.equal(UI_WIDTH_OVERRIDE_KINDS["world_legends"], 0.62);
    assert.equal(UI_WIDTH_OVERRIDE_KINDS["character_finder"], 0.70);
    assert.equal(computePanelDrawerWidthPx(1920, "economy"), 880);
    assert.equal(computePanelDrawerWidthPx(1920, "inventory"), 980);
    assert.equal(computePanelDrawerWidthPx(1920, "world_legends"), 1190);
    assert.equal(computePanelDrawerWidthPx(1920, "character_finder"), 1344);
    assert.equal(computePanelDrawerWidthPx(1920, "provinces"), 462);
    assert.equal(computePanelDrawerWidthPx(1920, "provinces", { provinceWorksWingOpen: true }), 832);
    assert.ok(computePanelDrawerWidthPx(1280, "character") <= 1280 - 132);
    assert.ok(computePanelDrawerWidthPx(1920, "wiki") >= 440);

    let fb = makeFrontend();
    for (let i = 1; i <= 12; i += 1) {
      const r = toggleFrontendPin(fb, `p${i}`);
      assert.equal(r.added, true);
      assert.equal(r.capped, false);
      fb = r.next;
    }
    assert.equal(fb.outliner_pins.length, 12);
    assert.equal(fb.outliner_pins_structured.length, 12);

    // 13th pin rejected cleanly with capped=true and zero mutation.
    const over = toggleFrontendPin(fb, "p13");
    assert.equal(over.added, false);
    assert.equal(over.capped, true);
    assert.equal(over.next.outliner_pins.length, 12);

    // Removing an existing pin frees a slot cleanly in both flat & structured arrays.
    const removed = toggleFrontendPin(fb, "p1");
    assert.equal(removed.added, false);
    assert.equal(removed.capped, false);
    assert.equal(removed.next.outliner_pins.length, 11);
    assert.equal(removed.next.outliner_pins_structured.some((p) => p.id === "p1"), false);

    // Structured kind inference & Observer fallback focus tile.
    assert.equal(buildStructuredPin("s1").kind, "sect");
    assert.equal(buildStructuredPin("l12").kind, "place");
    assert.equal(buildStructuredPin("p99").kind, "person");
    assert.equal(buildStructuredPin("v7").kind, "province");
    assert.deepEqual(
      resolveRegionFocusTile(
        null,
        [{ pin_id: "v7", kind: "province", title: "North", subtitle: null, tile: [14, 22] }],
        7,
        (raw) => Number.parseInt(raw.replace(/^v/, ""), 10),
      ),
      [14, 22],
    );

    // JSON round-trip preserves ADR-0007 FrontendBlock identically.
    const roundTripped = JSON.parse(JSON.stringify(removed.next)) as FrontendBlock;
    assert.deepEqual(roundTripped.outliner_pins, removed.next.outliner_pins);
    assert.deepEqual(roundTripped.outliner_pins_structured, removed.next.outliner_pins_structured);
  });

  it("verifies OnboardingHintBanner persistence & TurnControls / ToastStack / FocusComparison contracts", () => {
    const prevWin = (globalThis as { window?: unknown }).window;
    const storage = makeMemoryStorage();
    (globalThis as { window?: unknown }).window = { localStorage: storage };
    try {
      assert.equal(readDismissedHint(), false);
      saveDismissedHint();
      assert.equal(readDismissedHint(), true);
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }

    // TurnControls & advance season wire commands.
    assert.deepEqual(focusVerbToTurnVerb("cultivate"), { kind: "cultivate" });
    assert.deepEqual(focusVerbToTurnVerb("explore"), { kind: "explore" });
    assert.deepEqual(focusVerbToTurnVerb("mission"), { kind: "mission" });
    assert.deepEqual(focusVerbToTurnVerb("travel"), { kind: "travel" });
    assert.deepEqual(buildAdvanceSeasonCommand(false, "cultivate", null), {
      kind: "run_turn_verb",
      verb: { kind: "cultivate" },
      count: 1,
      target_id: null,
    });
    const turnSrc = fs.readFileSync(path.join(SRC, "ui/turn/TurnControls.tsx"), "utf8");
    assert.ok(turnSrc.includes('data-testid="select-turn-focus"'));
    assert.ok(turnSrc.includes('data-testid="btn-next-season"'));
    assert.ok(turnSrc.includes("disabled={busy}"));

    // ToastStack cap = 3, default 3000ms, warning 4500ms, deferred trickle 250ms, consecutive dedup.
    const toastSrc = fs.readFileSync(path.join(SRC, "ui/hud/ToastStack.tsx"), "utf8");
    assert.ok(toastSrc.includes("export const MAX_VISIBLE_TOASTS = 3"));
    assert.ok(toastSrc.includes("export const DEFAULT_TOAST_MS = 3000"));
    assert.ok(toastSrc.includes("export const WARNING_TOAST_MS = 4500"));
    assert.ok(toastSrc.includes("const TRICKLE_STAGGER_MS = 250"));
    assert.ok(toastSrc.includes('aria-live="polite"'));

    // OnboardingHintBanner & OutlinerPanel & FocusComparison contracts.
    const hintSrc = fs.readFileSync(path.join(SRC, "ui/hud/OnboardingHintBanner.tsx"), "utf8");
    assert.ok(hintSrc.includes('data-testid="onboarding-hint-banner"'));
    assert.ok(hintSrc.includes('data-testid="onboarding-hint-dismiss"'));
    assert.ok(hintSrc.includes('data-testid="onboarding-hint-wiki"'));

    const outlinerSrc = fs.readFileSync(path.join(SRC, "ui/outliner/OutlinerPanel.tsx"), "utf8");
    assert.ok(outlinerSrc.includes("ui.outliner.nothing_pinned_yet"));
    assert.ok(outlinerSrc.includes("items.slice(0, OUTLINER_PINS_MAX)"));

    const fcSrc = fs.readFileSync(path.join(SRC, "ui/components/FocusComparison.tsx"), "utf8");
    assert.ok(fcSrc.includes("var(--ttd-amber-wood)"), "active selection uses antique-brass/amber border token");
    assert.ok(fcSrc.includes("var(--ttd-jade)") && fcSrc.includes("var(--ttd-cinnabar-light)"), "delta uses semantic jade/cinnabar tokens");
    assert.ok(fcSrc.includes("disabled={chosenId === null}"), "Confirm disabled until a side is selected");
  });
});
