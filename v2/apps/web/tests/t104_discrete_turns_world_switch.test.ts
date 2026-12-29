/**
 * T-104 (`RC24-005`, `RC-069`): mortal turns are discrete seasons with no auto-turn controls,
 * a world/save switch leaks no state of the previous world, and F9 is refused in One Life.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { afterEach, beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import type { ItemCardDto, PendingModalView, Reply, TooltipView } from "@ttd/bridge-types";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) {
          return nextResolve(pathToFileURL(candidate).href, context);
        }
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const filePath = fileURLToPath(url);
      let raw = fs.readFileSync(filePath, "utf8");
      if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
        raw = raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");
const noop = (): void => undefined;

const { TurnControls } = await import("../src/ui/turn/TurnControls.js");
const { ObserverClockBar } = await import("../src/ui/hud/ObserverClockBar.js");
const { runExclusive, runQuickLoadFlow } = await import("../src/ui/shell/app_shell_helpers.js");
const { WORLD_REPLACE_COMMANDS, isWorldReplaceCommand } = await import("../src/client/port_protocol_helpers.js");
const { fetchActiveWorldSeed, resetWorldModuleCaches, worldResetScopeFor } = await import("../src/ui/hud/world_reset_helpers.js");
const { decidePendingAutoOpen, selectPendingModal } = await import("../src/ui/overlays/observer_hud_effects.js");
const { getWindowRuntimeEpoch } = await import("../src/ui/components/window_runtime.js");
const { registerTooltipItemCard, resolveTooltipItemCard } = await import("../src/ui/tooltip/tooltip_item_card.js");

const seedReply = (payload: unknown): Reply => ({
  ok: true, revision: 1, simHash: "0", rngState: "0", payloadJson: JSON.stringify(payload),
});
const itemTip = (key: string): TooltipView => ({
  key, title: "", subtitle: "", body_markup: "", breakdown: null, wiki_slug: null,
});

const pending = (payload: { readonly kind: "event"; readonly event_id: string } | { readonly kind: "life_over"; readonly person_name: string }): PendingModalView =>
  ({ payload }) as PendingModalView;

function sliceBetween(src: string, start: string, end: string): string {
  const from = src.indexOf(start);
  const to = src.indexOf(end, from);
  assert.ok(from >= 0 && to > from, `missing source block: ${start}`);
  return src.slice(from, to);
}

describe("T-104 — discrete mortal turns", () => {
  it("renders focus + End Turn and no play/pause, speed or divider chrome in every locale", () => {
    for (const locale of ["en", "vi", "zh_CN"]) {
      const html = renderToStaticMarkup(
        createElement(TurnControls, {
          focus: "cultivate", busy: false, hoverLabel: "", locale, reminderCount: 2,
          onChangeFocus: noop, onNextSeason: noop, onOpenFocusComparison: noop,
        }),
      );
      assert.ok(html.includes('data-testid="select-turn-focus"'));
      assert.ok(html.includes('data-testid="btn-open-focus-comparison"'));
      assert.ok(html.includes('data-testid="btn-next-season"'));
      assert.equal(/btn-observer-play|btn-speed-|turn-controls-divider|aria-pressed/.test(html), false);
      assert.equal(/(?:1|4|10)×/.test(html), false);
    }
  });

  it("keeps the speed controls in the Observer clock bar", () => {
    const clockSrc = readSrc("ui/hud/ObserverClockBar.tsx");
    assert.equal(typeof ObserverClockBar, "function");
    assert.ok(clockSrc.includes('"1x"') && clockSrc.includes('"4x"') && clockSrc.includes('"10x"'));
  });

  it("derives observerRunning from observerModeActive so no path can auto-advance a mortal", () => {
    const appSrc = readSrc("App.tsx");
    assert.ok(appSrc.includes("const observerRunning = observerModeActive && observerRunRequested;"));
    assert.ok(appSrc.includes("useObserverAutoAdvance({ observerRunning,"));
    assert.equal(appSrc.split("observerRunRequested").length - 1, 2, "the ungated request flag must only feed the gate");
  });
});

describe("T-104 — world/save switch cleanup", () => {
  it("treats only New Game / Load / Import as a switch, keeping same-world overlays open", () => {
    const switches = [...WORLD_REPLACE_COMMANDS].filter((k) => worldResetScopeFor(k) === "switch").sort();
    assert.deepEqual(switches, ["import_godot_json", "load_ttd2", "new_game"]);
    assert.equal(worldResetScopeFor("set_observer_mode"), "lifecycle");
    assert.equal(worldResetScopeFor("possess_npc"), "lifecycle");
  });

  it("treats a slot checkpoint rollback as a world replacement that keeps the God Mode drawer open", () => {
    assert.equal(WORLD_REPLACE_COMMANDS.has("rollback_divine_checkpoint_slot"), true);
    assert.equal(isWorldReplaceCommand({ kind: "rollback_divine_checkpoint_slot", slot: 2 }), true);
    assert.equal(worldResetScopeFor("rollback_divine_checkpoint_slot"), "lifecycle");
  });

  it("reopens a reloaded save's identical event even when the reset and the reply land in one commit", () => {
    const event = pending({ kind: "event", event_id: "e1" });
    const first = decidePendingAutoOpen(event, 0, false, "");
    assert.equal(first.open, event.payload);
    assert.equal(decidePendingAutoOpen(event, 0, false, first.key).open, null, "same world: opens once");
    // The reset commit: the previous world's reply is already ignored, so nothing stale can open.
    assert.equal(selectPendingModal({ nonce: 0, view: event }, 1), null);
    // Batched commit: no render ever saw `null`, yet the reloaded event still opens.
    const reloaded = selectPendingModal({ nonce: 1, view: event }, 1);
    const second = decidePendingAutoOpen(reloaded, 1, false, first.key);
    assert.equal(second.open, event.payload);
    assert.equal(decidePendingAutoOpen(reloaded, 1, false, second.key).open, null);
    assert.deepEqual(decidePendingAutoOpen(null, 1, false, second.key), { key: "", open: null });
  });

  it("holds an Observer's life-over modal back without forgetting what was already opened", () => {
    const over = pending({ kind: "life_over", person_name: "Han" });
    assert.deepEqual(decidePendingAutoOpen(over, 3, true, "3::x"), { key: "3::x", open: null });
    assert.equal(decidePendingAutoOpen(over, 3, false, "").open, over.payload);
  });

  it("drops item hover cards of the previous world and advances the window epoch", () => {
    const item = { id: "i12", name: "Old World Sword", kind: "artifact", template_id: "old_sword" } as ItemCardDto;
    registerTooltipItemCard({ item });
    assert.equal(resolveTooltipItemCard(itemTip("item:i12"))?.item.name, "Old World Sword");
    const before = getWindowRuntimeEpoch().worldResetEpoch;
    resetWorldModuleCaches();
    assert.equal(resolveTooltipItemCard(itemTip("item:i12")), null, "item ids are reused across worlds");
    assert.equal(getWindowRuntimeEpoch().worldResetEpoch, before + 1);
  });

  it("reads the active seed from the host and returns null instead of a stale or guessed seed on failure", async () => {
    const seedFrom = (post: () => Promise<Reply>): Promise<string | null> => fetchActiveWorldSeed({ post });
    assert.equal(await seedFrom(async () => seedReply({ kind: "save_slots", active_seed: "987654321" })), "987654321");
    assert.equal(await seedFrom(async () => seedReply({ kind: "error", error: { code: "x", message: "x" } })), null);
    assert.equal(await seedFrom(async () => ({ ok: false, error: { code: "busy", message: "busy" } })), null);
    assert.equal(await seedFrom(() => Promise.reject(new Error("disposed"))), null);
  });

  it("wires overlays, observer mode, seed and pagination into resetWorldCaches", () => {
    const src = readSrc("ui/hud/use_world_session.ts");
    const body = sliceBetween(src, "const resetWorldCaches = useCallback(", "}, []);");
    const switchOnly = sliceBetween(body, 'if (scope === "switch") {', "\n    }");
    for (const line of ["setActiveOverlays([]);", "observerModeRef.current = false;", "setObserverModeState(false);", 'activeSeedRef.current = "0";']) {
      assert.ok(switchOnly.includes(line), `switch reset must include ${line}`);
    }
    assert.ok(body.includes("resetWorldModuleCaches();") && body.includes("setProvinceOffset(0);"));
    assert.ok(body.includes('scope: WorldResetScope = "switch"'), "import and crash restart reset as a full switch");
    assert.ok(src.includes("resetWorldCaches(worldResetScopeFor(command.kind));"));

    const hudSrc = readSrc("ui/overlays/HudOverlaysMount.tsx");
    const hudReset = sliceBetween(hudSrc, "if (worldResetNonce <= 0) return;", "}, [worldResetNonce]);");
    assert.ok(hudReset.includes("setObserverData(null); setAdvisorSignals({});"));
    assert.equal(hudReset.includes("lastAutoOpenedSigRef.current ="), false, "blanking the signature reopens the previous world's event modal");
    assert.ok(hudSrc.includes("setPendingModalState({ nonce: worldResetNonce, view: res })"), "replies carry the world they were read from");
    assert.ok(hudSrc.includes("}, [revision, hasWorld, obsRefreshNonce, worldResetNonce, windowLocale]);"));
  });

  it("never reports Mortal mode while a same-world reset refetches, and drops Observer data on leaving it", () => {
    const hudSrc = readSrc("ui/overlays/HudOverlaysMount.tsx");
    const report = sliceBetween(hudSrc, "if (!hasWorld) onObserverModeChange?.(false);", "}, [hasWorld, observerData, onObserverModeChange]);");
    assert.ok(report.includes("else if (observerData !== null) onObserverModeChange?.(observerData.observer_mode);"));
    assert.ok(hudSrc.includes("const isObserverActive = hasWorld && (observerData?.observer_mode ?? observerModeActive);"));
    const aux = sliceBetween(readSrc("ui/overlays/observer_hud_effects.ts"), "if (!hasWorld || !isObserverActive) {", "\n    }");
    assert.ok(aux.includes("setLegendsData(null);") && aux.includes("setFinderRows([]);"));
  });
});

describe("T-104 — F9 One Life block", () => {
  const globalWithWindow = globalThis as { window?: unknown };
  let previousWindow: unknown;
  let toasts: Array<{ kind: string; title: string }>;
  let calls: string[];

  beforeEach(() => {
    previousWindow = globalWithWindow.window;
    toasts = [];
    calls = [];
    globalWithWindow.window = {
      dispatchEvent: (ev: CustomEvent<{ kind: string; title: string }>) => { toasts.push(ev.detail); return true; },
    };
  });
  afterEach(() => { globalWithWindow.window = previousWindow; });

  const press = async (readPlaythroughMode: () => Promise<string>, saved: string | null = "QUJD"): Promise<void> => {
    await runQuickLoadFlow({
      readPlaythroughMode,
      readSlot: () => { calls.push("read"); return Promise.resolve(saved); },
      loadBytes: () => { calls.push("load"); return Promise.resolve(true); },
      okLabel: "ok", oneLifeLabel: "one-life", emptyLabel: "empty", failLabel: "fail",
    });
  };

  it("ignores F9 while an earlier press is still reading or loading, then accepts it again", async () => {
    const inFlight = { current: false };
    let answer: (mode: string) => void = noop;
    const mode = new Promise<string>((resolve) => { answer = resolve; });
    const runs: Promise<void>[] = [];
    const pressKey = (): void => runExclusive(inFlight, () => { const run = press(() => mode); runs.push(run); return run; });
    pressKey();
    pressKey();
    assert.equal(runs.length, 1);
    answer("continue");
    await runs[0];
    await Promise.resolve();
    assert.deepEqual(calls, ["read", "load"]);
    assert.deepEqual(toasts, [{ kind: "notice", title: "ok" }]);
    assert.equal(inFlight.current, false);
    pressKey();
    assert.equal(runs.length, 2);
    await runs[1];
  });

  it("refuses with a warning toast and never touches the save in One Life", async () => {
    await press(() => Promise.resolve("one_life"));
    assert.deepEqual(toasts, [{ kind: "warning", title: "one-life" }]);
    assert.deepEqual(calls, []);
  });

  it("refuses when the mode cannot be read", async () => {
    await press(() => Promise.reject(new Error("host down")));
    assert.deepEqual(toasts, [{ kind: "warning", title: "fail" }]);
    assert.deepEqual(calls, []);
  });

  it("still loads in other modes and with no world, and reports an empty slot", async () => {
    for (const mode of ["continue", "sandbox", "observer", "none"]) {
      toasts = [];
      calls = [];
      await press(() => Promise.resolve(mode));
      assert.deepEqual(toasts, [{ kind: "notice", title: "ok" }], mode);
      assert.deepEqual(calls, ["read", "load"], mode);
    }
    toasts = [];
    await press(() => Promise.resolve("continue"), null);
    assert.deepEqual(toasts, [{ kind: "warning", title: "empty" }]);
  });

  it("reads the live mode from the host title_state and localizes the refusal", () => {
    const handler = sliceBetween(readSrc("App.tsx"), "const handleQuickLoad = useCallback(", "}, [l10n, session, uiLocale]);");
    assert.ok(handler.includes('{ kind: "title_state" }') && handler.includes(".playthrough_mode"));
    assert.ok(handler.includes("Nhất Sinh: F9 tải nhanh bị khóa."));
    assert.ok(handler.includes("runExclusive(quickLoadInFlightRef, () => runQuickLoadFlow("));
  });
});
