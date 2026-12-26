#!/usr/bin/env node
/* global process, console */
/**
 * Unit test suite for pure zero-DOM UI shell state machines:
 * - `EscRouter` exhaustive 40,960-row truth-table parity vs `esc_router_truth.json`
 * - `WindowHost` reducer (20-entry cap, back/forward + scroll restore, branch truncation, `isBusy` retention, `navigating_away` gen)
 * - `FullScreenHost` reducer (7 full screens, Succession hidden back button, `F1` Wiki suspend/resume preserving workshop state, armed confirms)
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  ESC_BOOL_KEYS,
  ESC_FOCUS_VALUES,
  ESC_OUTCOMES,
  routeEsc,
} from "../src/ui/shell/esc_router.ts";
import {
  WINDOW_HISTORY_MAX,
  canWindowGoBack,
  canWindowGoForward,
  createWindowHostState,
  currentWindowCachedView,
  currentWindowEntry,
  resolveWindowNavShortcut,
  windowHostReducer,
} from "../src/ui/shell/window_host.ts";
import {
  FULL_SCREEN_KINDS,
  createFullScreenHostState,
  fullScreenHostReducer,
  hasSuspendedFullScreen,
  isFullScreenBackVisible,
  isFullScreenKind,
} from "../src/ui/shell/full_screen_host.ts";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const webRoot = path.resolve(__dirname, "..");
const truthPath = path.resolve(
  webRoot,
  "../../tests/sim-oracle-tests/fixtures/esc_router_truth.json",
);

function testEscRouterTruthTable() {
  const raw = fs.readFileSync(truthPath, "utf8");
  const truth = JSON.parse(raw);

  assert.equal(truth.row_count, 40_960, "expected 40,960 truth table rows");
  assert.equal(truth.rows.length, 40_960, "rows array length must equal 40,960");
  assert.deepEqual([...ESC_BOOL_KEYS], truth.bool_keys, "ESC_BOOL_KEYS mismatch");
  assert.deepEqual([...ESC_FOCUS_VALUES], truth.focus_values, "ESC_FOCUS_VALUES mismatch");
  assert.deepEqual([...ESC_OUTCOMES], truth.outcomes, "ESC_OUTCOMES mismatch");

  const boolKeys = truth.bool_keys;
  const focusValues = truth.focus_values;
  const outcomes = truth.outcomes;
  const maskCount = 1 << boolKeys.length;
  const actualCounts = Object.fromEntries(outcomes.map((o) => [o, 0]));

  let matched = 0;
  let mismatches = 0;
  const sampleMismatches = [];

  for (let mask = 0; mask < maskCount; mask += 1) {
    const baseInput = {};
    for (let bit = 0; bit < boolKeys.length; bit += 1) {
      baseInput[boolKeys[bit]] = (mask & (1 << bit)) !== 0;
    }
    for (let fIdx = 0; fIdx < focusValues.length; fIdx += 1) {
      const rowIndex = mask * focusValues.length + fIdx;
      const expectedOutcome = outcomes[truth.rows[rowIndex]];
      const input = { ...baseInput, focus: focusValues[fIdx] };
      const actualOutcome = routeEsc(input);
      if (actualOutcome in actualCounts) {
        actualCounts[actualOutcome] += 1;
      }
      if (actualOutcome === expectedOutcome) {
        matched += 1;
      } else {
        mismatches += 1;
        if (sampleMismatches.length < 5) {
          sampleMismatches.push({
            rowIndex,
            mask,
            focus: focusValues[fIdx],
            expectedOutcome,
            actualOutcome,
          });
        }
      }
    }
  }

  assert.equal(
    mismatches,
    0,
    `EscRouter mismatch (${matched}/${truth.row_count} matched). Samples: ${JSON.stringify(sampleMismatches)}`,
  );
  assert.equal(matched, 40_960, "EscRouter must match all 40,960 rows");
  assert.deepEqual(actualCounts, truth.outcome_counts, "EscRouter outcome distribution mismatch");
  console.log(`[PASS] EscRouter truth table: ${matched} / ${truth.row_count} exact matches`);
}

function testWindowHostReducer() {
  let state = createWindowHostState();
  assert.equal(state.historyMax, WINDOW_HISTORY_MAX);
  assert.equal(WINDOW_HISTORY_MAX, 20);
  assert.equal(currentWindowEntry(state), null);
  assert.equal(canWindowGoBack(state), false);
  assert.equal(canWindowGoForward(state), false);

  // Push 25 distinct entries -> capped at 20, oldest 5 dropped.
  for (let i = 0; i < 25; i += 1) {
    state = windowHostReducer(state, {
      type: "push",
      kind: `win_${i}`,
      subject: `s_${i}`,
      title: `Window ${i}`,
      openerId: i === 0 ? "btn_open" : undefined,
      view: { id: i },
    });
  }
  assert.equal(state.visible, true);
  assert.equal(state.history.length, 20);
  assert.equal(state.at, 19);
  assert.equal(state.history[0].kind, "win_5");
  assert.equal(state.history[19].kind, "win_24");
  assert.equal(state.openerId, "btn_open");
  assert.equal(canWindowGoBack(state), true);
  assert.equal(canWindowGoForward(state), false);

  // Save scroll on win_24, step back to win_23, save scroll, step back to win_22.
  const genBeforeBack = state.navigationGen;
  state = windowHostReducer(state, { type: "back", fromScrollY: 420 });
  assert.equal(state.at, 18);
  assert.equal(currentWindowEntry(state).kind, "win_23");
  assert.equal(state.history[19].scrollY, 420);
  assert.equal(state.navigationGen, genBeforeBack + 1);
  assert.deepEqual(state.lastNavigatingAway, {
    fromKind: "win_24",
    fromSubject: "s_24",
    gen: genBeforeBack + 1,
  });

  state = windowHostReducer(state, { type: "set_scroll", scrollY: 185 });
  assert.equal(currentWindowEntry(state).scrollY, 185);
  state = windowHostReducer(state, { type: "back" });
  assert.equal(state.at, 17);
  assert.equal(currentWindowEntry(state).kind, "win_22");
  assert.equal(state.navigationGen, genBeforeBack + 2);
  assert.equal(canWindowGoForward(state), true);

  // Forward restores scroll positions accurately.
  state = windowHostReducer(state, { type: "forward", fromScrollY: 77 });
  assert.equal(state.at, 18);
  assert.equal(currentWindowEntry(state).scrollY, 185);
  assert.equal(state.history[17].scrollY, 77);
  assert.equal(state.navigationGen, genBeforeBack + 3);

  // Repeating the active (kind, subject) updates in place without dropping forward branch.
  state = windowHostReducer(state, {
    type: "push",
    kind: "win_23",
    subject: "s_23",
    section: "stats",
    title: "Window 23 Updated",
  });
  assert.equal(state.history.length, 20);
  assert.equal(state.at, 18);
  assert.equal(currentWindowEntry(state).section, "stats");
  assert.equal(currentWindowEntry(state).title, "Window 23 Updated");
  assert.equal(canWindowGoForward(state), true);

  // Pushing a different entry after going back drops forward entries (win_24).
  state = windowHostReducer(state, {
    type: "push",
    kind: "character",
    subject: "p_99",
    title: "Hero",
    view: { name: "Hero" },
  });
  assert.equal(state.history.length, 20);
  assert.equal(state.at, 19);
  assert.equal(currentWindowEntry(state).kind, "character");
  assert.equal(state.history[18].kind, "win_23");
  assert.equal(canWindowGoForward(state), false);

  // isBusy stale-cache retention prevents gone:true flash during season ticks.
  state = windowHostReducer(state, { type: "set_busy", isBusy: true });
  state = windowHostReducer(state, {
    type: "apply_view",
    kind: "character",
    subject: "p_99",
    view: null,
    gone: true,
  });
  assert.deepEqual(currentWindowCachedView(state), {
    subject: "p_99",
    view: { name: "Hero" },
    gone: false,
  });

  // Wrong subject is NOT masked by another subject's cached view.
  state = windowHostReducer(state, {
    type: "apply_view",
    kind: "character",
    subject: "p_100",
    view: null,
    gone: true,
  });
  assert.deepEqual(currentWindowCachedView(state), {
    subject: "p_100",
    view: null,
    gone: true,
  });

  // Restore valid view, then confirm gone:true takes effect when NOT busy.
  state = windowHostReducer(state, {
    type: "apply_view",
    kind: "character",
    subject: "p_99",
    view: { name: "Hero v2" },
  });
  state = windowHostReducer(state, { type: "set_busy", isBusy: false });
  state = windowHostReducer(state, {
    type: "apply_view",
    kind: "character",
    subject: "p_99",
    view: null,
    gone: true,
  });
  assert.deepEqual(currentWindowCachedView(state), {
    subject: "p_99",
    view: null,
    gone: true,
  });

  // Unknown kind guard records unknownRequest without mutating history/visibility.
  const known = new Set(["character", "inventory"]);
  state = windowHostReducer(state, {
    type: "push",
    kind: "abode",
    subject: "",
    section: "home",
    knownKinds: known,
  });
  assert.deepEqual(state.unknownRequest, { kind: "abode", subject: "", section: "home" });
  assert.equal(currentWindowEntry(state).kind, "character");

  // Boundary back/forward no-ops do not advance navigationGen.
  let edge = createWindowHostState();
  edge = windowHostReducer(edge, { type: "push", kind: "inventory", subject: "" });
  const edgeGen = edge.navigationGen;
  edge = windowHostReducer(edge, { type: "back" });
  edge = windowHostReducer(edge, { type: "forward" });
  assert.equal(edge.navigationGen, edgeGen);

  // Keyboard & mouse shortcut resolver.
  assert.equal(resolveWindowNavShortcut({ key: "ArrowLeft", altKey: true }), "back");
  assert.equal(resolveWindowNavShortcut({ key: "ArrowRight", altKey: true }), "forward");
  assert.equal(resolveWindowNavShortcut({ button: 3 }), "back");
  assert.equal(resolveWindowNavShortcut({ button: 4 }), "forward");
  assert.equal(resolveWindowNavShortcut({ key: "ArrowLeft", altKey: true, ctrlKey: true }), null);
  assert.equal(resolveWindowNavShortcut({ key: "ArrowLeft", altKey: false }), null);

  // Close & reset.
  state = windowHostReducer(state, { type: "close" });
  assert.equal(state.visible, false);
  assert.equal(state.openerId, null);
  state = windowHostReducer(state, { type: "reset" });
  assert.equal(state.history.length, 0);
  assert.equal(state.at, -1);
  assert.deepEqual(state.cache, {});

  console.log("[PASS] WindowHost reducer (cap=20, scroll restore, branch drop, isBusy retention, nav gen)");
}

function testFullScreenHostReducer() {
  assert.deepEqual(
    [...FULL_SCREEN_KINDS],
    ["abode", "dao_do", "tribulation", "succession", "refining", "talismans", "auction"],
  );
  for (const kind of FULL_SCREEN_KINDS) {
    assert.equal(isFullScreenKind(kind), true);
  }
  assert.equal(isFullScreenKind("character"), false);

  // Succession hides back button by default and blocks Escape / request_back.
  let state = createFullScreenHostState();
  state = fullScreenHostReducer(state, { type: "open", kind: "succession", subject: "heir_1" });
  assert.equal(state.visible, true);
  assert.equal(state.backVisible, false);
  assert.equal(isFullScreenBackVisible(state), false);
  state = fullScreenHostReducer(state, { type: "escape" });
  assert.equal(state.visible, true);
  assert.equal(state.active.kind, "succession");
  state = fullScreenHostReducer(state, { type: "request_back" });
  assert.equal(state.visible, true);

  // Re-opening succession with postDeathSuccession=false while post-death is active stays locked (fail-closed).
  state = fullScreenHostReducer(state, {
    type: "open",
    kind: "succession",
    postDeathSuccession: false,
  });
  assert.equal(isFullScreenBackVisible(state), false);
  assert.equal(state.active.postDeathSuccession, true);

  // Non-post-death Succession preview opened from a closed state shows Back button.
  state = fullScreenHostReducer(state, { type: "close" });
  state = fullScreenHostReducer(state, {
    type: "open",
    kind: "succession",
    postDeathSuccession: false,
  });
  assert.equal(isFullScreenBackVisible(state), true);

  // Open Refining workshop with state + scroll, test busy guard, test F1 Wiki suspend/resume.
  const workshopSnapshot = { recipeId: "pill_gold_core", selectedSlot: 2, draftQty: 3 };
  state = fullScreenHostReducer(state, {
    type: "open",
    kind: "refining",
    subject: "kiln_north",
    section: "craft",
    workshopState: workshopSnapshot,
  });
  state = fullScreenHostReducer(state, {
    type: "update_workshop_state",
    workshopState: { ...workshopSnapshot, draftQty: 5 },
    scrollY: 312,
    hasUncommittedEdits: true,
  });
  assert.equal(isFullScreenBackVisible(state), true);

  // Open while busy is a no-op.
  const busyAttempt = fullScreenHostReducer(state, {
    type: "open",
    kind: "abode",
    isBusy: true,
  });
  assert.equal(busyAttempt.active.kind, "refining");

  // Failed Wiki open must NOT suspend the active workshop (FP-18).
  const failedSuspend = fullScreenHostReducer(state, {
    type: "suspend_for_wiki",
    wikiOpened: false,
  });
  assert.equal(failedSuspend.visible, true);
  assert.equal(hasSuspendedFullScreen(failedSuspend), false);

  // Successful F1 Wiki open suspends Refining while preserving workshop state & scroll.
  state = fullScreenHostReducer(state, { type: "suspend_for_wiki", wikiOpened: true });
  assert.equal(state.visible, false);
  assert.equal(state.wikiSuspendedFull, true);
  assert.equal(hasSuspendedFullScreen(state), true);
  assert.deepEqual(state.active.workshopState, {
    recipeId: "pill_gold_core",
    selectedSlot: 2,
    draftQty: 5,
  });
  assert.equal(state.active.scrollY, 312);

  // Opening Wiki again keeps the suspended workshop intact.
  state = fullScreenHostReducer(state, {
    type: "dismiss_suspended_for_window",
    windowKind: "wiki",
  });
  assert.equal(hasSuspendedFullScreen(state), true);

  // Closing Wiki resumes the exact full screen & workshop state.
  state = fullScreenHostReducer(state, { type: "resume_from_wiki" });
  assert.equal(state.visible, true);
  assert.equal(state.wikiSuspendedFull, false);
  assert.equal(hasSuspendedFullScreen(state), false);
  assert.deepEqual(state.active.workshopState, {
    recipeId: "pill_gold_core",
    selectedSlot: 2,
    draftQty: 5,
  });
  assert.equal(state.active.scrollY, 312);

  // Opening a non-wiki window while suspended dismisses the suspended full screen.
  let suspended = fullScreenHostReducer(state, { type: "suspend_for_wiki", wikiOpened: true });
  suspended = fullScreenHostReducer(suspended, {
    type: "dismiss_suspended_for_window",
    windowKind: "market",
  });
  assert.equal(suspended.active, null);
  assert.equal(suspended.visible, false);
  assert.equal(suspended.wikiSuspendedFull, false);

  // Armed confirm consumed before uncommitted-edit leave prompt.
  state = fullScreenHostReducer(state, { type: "set_confirm_armed", armed: true });
  state = fullScreenHostReducer(state, { type: "escape" });
  assert.equal(state.confirmArmed, false);
  assert.equal(state.pendingLeaveDecision, false);
  assert.equal(state.visible, true);

  state = fullScreenHostReducer(state, { type: "escape" });
  assert.equal(state.pendingLeaveDecision, true);
  assert.equal(state.visible, true);

  state = fullScreenHostReducer(state, { type: "leave_decided", go: false });
  assert.equal(state.pendingLeaveDecision, false);
  assert.equal(state.visible, true);

  state = fullScreenHostReducer(state, { type: "request_back" });
  assert.equal(state.pendingLeaveDecision, true);
  state = fullScreenHostReducer(state, { type: "leave_decided", go: true });
  assert.equal(state.visible, false);
  assert.equal(state.active, null);
  assert.equal(state.backVisible, true);

  console.log("[PASS] FullScreenHost reducer (7 kinds, Succession back hidden, F1 Wiki suspend/resume, confirm unwind)");
}

try {
  testEscRouterTruthTable();
  testWindowHostReducer();
  testFullScreenHostReducer();
  console.log("[PASS] All Lane 1C shell unit tests passed.");
} catch (err) {
  console.error("[FAIL]", err);
  process.exit(1);
}
