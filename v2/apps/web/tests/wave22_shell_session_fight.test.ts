/**
 * Wave 22 Lane `w22-w1-shell-session-fight` Regression Test Suite.
 *
 * Covers:
 * - W22-WEB-P1-01: Non-modal `god_mode` & `places_panel` (map input, Observer auto-advance, overlays, hotkeys)
 * - W22-WEB-P1-02: `stat-year-season` stale HUD / 60s advanceSeason timeout & modal blocker revision resync + `useView` timeout non-caching
 * - W22-WEB-P1-03: Post-fight `Wiki (F1)` via `isFullScreenF1Locked`, `suspend_for_wiki`, and `"combat"` routing
 * - W22-WEB-P1-04: Fight single-`Esc` ref-backed `onFightEsc`, synchronous `playingRef` sync, and `hasBlockingFightOverlay()` tick pause
 * - W22-WEB-P1-05 (shell hook): `ttd:shell-nav` emission on drawer/full-screen/overlay transitions
 * - Static hygiene: 0 CR bytes, <= 600 LOC, 0 `as any`, 0 raw hex/rgb/hsl, 0 `three` imports in `ui/**`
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
const SRC = path.resolve(HERE, "../src");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

const { MODAL_BLOCKER_SELECTOR } = await import("../src/render/map/map_input.js");
const {
  NON_BLOCKING_OVERLAY_IDS,
  filterBlockingOverlayIds,
  hasBlockingOverlay,
  isBlockingOverlayId,
} = await import("../src/ui/shell/overlay_registry.js");
const {
  FULL_SCREEN_F1_LOCKED_KINDS,
  canPushWikiForState,
  createFullScreenHostState,
  fullScreenHostReducer,
  hasSuspendedFullScreen,
  isFullScreenF1Locked,
} = await import("../src/ui/shell/full_screen_host.js");
const {
  SHELL_NAV_EVENT,
  emitShellNavDismiss,
} = await import("../src/ui/shell/shell_nav_effects.js");
const {
  MODAL_BLOCKER_DOMAIN_CODES,
  formatPendingRewardBlockerMessage,
} = await import("../src/ui/hud/session_mutation_queue.js");
const {
  ADVANCE_SEASON_TIMEOUT_MS,
  executeAdvanceSeasonRpc,
} = await import("../src/ui/hud/web_autosave_helpers.js");
const {
  isTransientViewError,
  shouldCacheViewError,
} = await import("../src/client/use_view.js");
const { resolveFightEscAction } = await import(
  "../src/ui/windows/fight/use_fight_playback.js"
);

const LANE_FILES = [
  "render/map/map_input.ts",
  "App.tsx",
  "ui/shell/overlay_registry.ts",
  "ui/shell/full_screen_host.ts",
  "ui/shell/shell_nav_effects.ts",
  "ui/shell/ShellWindowHosts.tsx",
  "ui/hud/use_shell_hotkeys.ts",
  "ui/hud/web_autosave_helpers.ts",
  "ui/hud/session_mutation_queue.ts",
  "client/use_view.ts",
  "ui/overlays/GodModeDrawer.tsx",
  "ui/overlays/PlacesPanelOverlay.tsx",
  "ui/windows/fight/FightScreen.tsx",
  "ui/windows/fight/use_fight_playback.ts",
] as const;

describe("W22-WEB-P1-01: Non-modal god_mode & places_panel do not block map, Observer, or shell hotkeys", () => {
  it("excludes [aria-modal=\"false\"] dialogs in MODAL_BLOCKER_SELECTOR while retaining full-screen-host", () => {
    assert.ok(MODAL_BLOCKER_SELECTOR.includes('[role="dialog"]:not([aria-modal="false"])'));
    assert.ok(MODAL_BLOCKER_SELECTOR.includes('[data-testid="full-screen-host"]'));

    const placesSrc = readSrc("ui/overlays/PlacesPanelOverlay.tsx");
    const godSrc = readSrc("ui/overlays/GodModeDrawer.tsx");
    assert.ok(placesSrc.includes('aria-modal="false"'), "PlacesPanelOverlay must declare aria-modal=\"false\"");
    assert.ok(godSrc.includes('aria-modal="false"'), "GodModeDrawer must declare aria-modal=\"false\"");
    assert.ok(godSrc.includes('zLayer: "panel"'), "GodModeDrawer registers as non-blocking panel zLayer");
  });

  it("classifies god_mode, places_panel, and map_context as non-blocking in overlay_registry", () => {
    for (const id of ["god_mode", "places_panel", "map_context"]) {
      assert.equal(NON_BLOCKING_OVERLAY_IDS.has(id), true);
      assert.equal(isBlockingOverlayId(id), false);
    }
    for (const id of ["game_menu", "title_new_game", "event_modal", "perk_picker", "observer_journal", "material_picker"]) {
      assert.equal(isBlockingOverlayId(id), true);
    }
    assert.equal(hasBlockingOverlay([]), false);
    assert.equal(hasBlockingOverlay(["god_mode"]), false);
    assert.equal(hasBlockingOverlay(["places_panel"]), false);
    assert.equal(hasBlockingOverlay(["god_mode", "places_panel", "map_context"]), false);
    assert.equal(hasBlockingOverlay(["god_mode", "event_modal"]), true);
    assert.equal(hasBlockingOverlay(["places_panel", "game_menu"]), true);
    assert.deepEqual(filterBlockingOverlayIds(["god_mode", "places_panel", "game_menu"]), ["game_menu"]);
  });

  it("wires shared non-blocking overlay helpers in App.tsx, ShellWindowHosts.tsx, and shell_nav_effects.ts", () => {
    const appSrc = readSrc("App.tsx");
    assert.ok(appSrc.includes("hasBlockingOverlayIds(activeOverlayIds)"));
    assert.ok(appSrc.includes("!hasBlockingOverlayIds(activeOverlayIds)"));
    assert.ok(appSrc.includes("hideOnboardingHint={hasBlockingOverlay || lensMenuOpen || placesPanelOpen}"));

    const hostSrc = readSrc("ui/shell/ShellWindowHosts.tsx");
    assert.ok(hostSrc.includes('import { NON_BLOCKING_OVERLAY_IDS, overlayRegistry } from "./overlay_registry.js"'));
    assert.equal(hostSrc.includes("const NON_BLOCKING_OVERLAY_IDS"), false, "no duplicate local NON_BLOCKING_OVERLAY_IDS");

    const navSrc = readSrc("ui/shell/shell_nav_effects.ts");
    assert.ok(navSrc.split("filterBlockingOverlayIds(").length >= 5, "all 4 nav guards filter non-blocking overlays");
  });
});

describe("W22-WEB-P1-02: advanceSeason 60s timeout, modal blocker resync & useView timeout non-caching", () => {
  it("formats localized guidance for all 6 modal/reward blocker domain codes across en/vi/zh_CN", () => {
    const expectedCodes = [
      "event_waiting",
      "mercy_waiting",
      "perk_waiting",
      "life_over",
      "glimpse_waiting",
      "tribulation_reward_waiting",
    ];
    for (const code of expectedCodes) {
      assert.equal(MODAL_BLOCKER_DOMAIN_CODES.has(code), true);
      for (const locale of ["en", "vi", "zh_CN"]) {
        const msg = formatPendingRewardBlockerMessage(code, locale);
        assert.ok(msg !== null && msg.length > 8, `${code} (${locale}) must return readable guidance`);
        assert.notEqual(msg, code, `${code} (${locale}) must never return raw code`);
      }
    }
    assert.equal(formatPendingRewardBlockerMessage("unknown_err", "en"), null);
    assert.equal(formatPendingRewardBlockerMessage(undefined, "en"), null);
  });

  it("passes 60s timeout and calls onBumpRevision() on timeout and event_waiting/modal blockers", async () => {
    assert.equal(ADVANCE_SEASON_TIMEOUT_MS, 60_000);

    // 1. Timeout transport failure bumps revision before rejecting and uses 60s timeout.
    let seenTimeoutMs: number | undefined;
    let bumpedOnTimeout = 0;
    const timeoutClient = {
      transport: "wasm" as const,
      isDisposed: false,
      async post(_cmd: unknown, opts?: { readonly timeoutMs?: number }) {
        seenTimeoutMs = opts?.timeoutMs;
        return {
          ok: false as const,
          error: {
            code: "aborted" as const,
            message: "post request timed out after 60000ms",
            domainCode: "timeout",
          },
        };
      },
    };
    await assert.rejects(
      () =>
        executeAdvanceSeasonRpc({
          client: timeoutClient as never,
          command: { kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 1, target_id: null },
          wireLocale: "en",
          activeLocale: "en",
          spoilerSafeDefault: true,
          isReconnecting: () => false,
          formatBlocker: formatPendingRewardBlockerMessage,
          txPaused: () => "Paused",
          onMeta: () => undefined,
          onDirtyTick: () => undefined,
          onBumpRevision: () => { bumpedOnTimeout += 1; },
          onError: () => undefined,
          onStatus: () => undefined,
        }),
      /timed out/,
    );
    assert.equal(seenTimeoutMs, 60_000);
    assert.equal(bumpedOnTimeout, 1, "timeout MUST call onBumpRevision() so stat-year-season & pending_modal resync");

    // 2. Wire reply error with event_waiting calls onBumpRevision(), sets clean message, returns "stopped".
    let bumpedOnEvent = 0;
    let errText = "";
    let statusText = "";
    const eventWaitingClient = {
      transport: "wasm" as const,
      isDisposed: false,
      async post() {
        return {
          ok: true as const,
          revision: 5,
          simHash: "abc",
          rngState: "1",
          payloadJson: JSON.stringify({
            kind: "error",
            error: { code: "event_waiting", message: "event_waiting" },
          }),
        };
      },
    };
    const res = await executeAdvanceSeasonRpc({
      client: eventWaitingClient as never,
      command: { kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 1, target_id: null },
      wireLocale: "en",
      activeLocale: "en",
      spoilerSafeDefault: true,
      isReconnecting: () => false,
      formatBlocker: formatPendingRewardBlockerMessage,
      txPaused: () => "Paused",
      onMeta: () => undefined,
      onDirtyTick: () => undefined,
      onBumpRevision: () => { bumpedOnEvent += 1; },
      onError: (m) => { errText = m; },
      onStatus: (m) => { statusText = m; },
    });
    assert.equal(res, "stopped");
    assert.equal(bumpedOnEvent, 1, "event_waiting MUST bump revision");
    assert.notEqual(errText, "event_waiting");
    assert.equal(errText, statusText);

    // 3. Even if a custom formatBlocker returns null for event_waiting, executeAdvanceSeasonRpc still bumps revision.
    let bumpedFallback = 0;
    await assert.rejects(() =>
      executeAdvanceSeasonRpc({
        client: eventWaitingClient as never,
        command: { kind: "run_turn_verb", verb: { kind: "cultivate" }, count: 1, target_id: null },
        wireLocale: "en",
        activeLocale: "en",
        spoilerSafeDefault: true,
        isReconnecting: () => false,
        formatBlocker: () => null,
        txPaused: () => "Paused",
        onMeta: () => undefined,
        onDirtyTick: () => undefined,
        onBumpRevision: () => { bumpedFallback += 1; },
        onError: () => undefined,
        onStatus: () => undefined,
      }),
    );
    assert.equal(bumpedFallback, 1);
  });

  it("treats domainCode: timeout in useView as retryable and never caches it in errorByKey", () => {
    const timeoutErr = {
      code: "aborted" as const,
      message: "post request timed out after 30000ms",
      domainCode: "timeout",
    };
    const busyErr = { code: "busy" as const, message: "busy" };
    const faultErr = { code: "sim_fault" as const, message: "fault" };

    assert.equal(isTransientViewError(timeoutErr), true);
    assert.equal(isTransientViewError(busyErr), true);
    assert.equal(isTransientViewError(faultErr), false);

    assert.equal(shouldCacheViewError(timeoutErr, 0), false);
    assert.equal(shouldCacheViewError(timeoutErr, 3), false, "timeout must NEVER poison errorByKey");
    assert.equal(shouldCacheViewError(timeoutErr, 10), false);
    assert.equal(shouldCacheViewError(busyErr, 0), false);
    assert.equal(shouldCacheViewError(busyErr, 3), true);
    assert.equal(shouldCacheViewError(faultErr, 0), true);
  });
});

describe("W22-WEB-P1-03: Post-fight Wiki (F1) unlocks when fight ends while staying locked during live combat", () => {
  it("gates isFullScreenF1Locked, canPushWikiForState, and suspend_for_wiki cleanly on fight backVisible", () => {
    assert.equal(FULL_SCREEN_F1_LOCKED_KINDS.has("fight"), true, "FULL_SCREEN_F1_LOCKED_KINDS export preserved");

    // Live combat (`backVisible: false`): F1 locked, Wiki blocked, suspend_for_wiki refused.
    let fightState = fullScreenHostReducer(createFullScreenHostState(), { type: "open", kind: "fight" });
    fightState = fullScreenHostReducer(fightState, { type: "set_back_visible", visible: false, kind: "fight" });
    assert.equal(isFullScreenF1Locked(fightState), true);
    assert.equal(canPushWikiForState(fightState, false, false, false), false);
    const liveSuspend = fullScreenHostReducer(fightState, { type: "suspend_for_wiki", wikiOpened: true });
    assert.equal(liveSuspend.visible, true);
    assert.equal(hasSuspendedFullScreen(liveSuspend), false);

    // Ended / paused fight (`backVisible: true`): F1 unlocked, Wiki allowed, suspend/resume preserves Fight.
    const endedFight = fullScreenHostReducer(fightState, { type: "set_back_visible", visible: true, kind: "fight" });
    assert.equal(isFullScreenF1Locked(endedFight), false);
    assert.equal(canPushWikiForState(endedFight, false, false, false), true);
    const suspended = fullScreenHostReducer(endedFight, { type: "suspend_for_wiki", wikiOpened: true });
    assert.equal(suspended.visible, false);
    assert.equal(hasSuspendedFullScreen(suspended), true);
    assert.equal(suspended.active?.kind, "fight");
    const resumed = fullScreenHostReducer(suspended, { type: "resume_from_wiki" });
    assert.equal(resumed.visible, true);
    assert.equal(hasSuspendedFullScreen(resumed), false);
    assert.equal(resumed.active?.kind, "fight");

    // Auction & Tribulation remain F1-locked even when backVisible is true.
    for (const lockedKind of ["auction", "tribulation"] as const) {
      const s = fullScreenHostReducer(createFullScreenHostState(), { type: "open", kind: lockedKind });
      assert.equal(isFullScreenF1Locked(s), true, `${lockedKind} must remain F1-locked`);
      assert.equal(canPushWikiForState(s, false, false, false), false);
    }

    // FightScreen & use_shell_hotkeys wire combat wiki target via isFullScreenF1Locked.
    const fightSrc = readSrc("ui/windows/fight/FightScreen.tsx");
    assert.ok(fightSrc.includes('navigateToWindow("wiki", "combat")'));
    const hotkeysSrc = readSrc("ui/hud/use_shell_hotkeys.ts");
    assert.ok(hotkeysSrc.includes("const fsF1Blocked = isFullScreenF1Locked(s.fullScreenState);"));
    assert.ok(hotkeysSrc.includes('s.fullScreenState.active?.kind === "fight"'));
  });
});

describe("W22-WEB-P1-04: Fight single-Esc ref-backed handler, playingRef sync & blocking overlay pause", () => {
  it("resolves ttd:fight-esc synchronously from live refs without React commit lag", () => {
    assert.equal(
      resolveFightEscAction({ logOpen: true, tab: "fight", autopsyOpen: true, tMs: 8000, durationMs: 8000 }),
      "close_log",
    );
    assert.equal(
      resolveFightEscAction({ logOpen: false, tab: "formation", autopsyOpen: false, tMs: 8000, durationMs: 8000 }),
      "return_to_fight_tab",
    );
    // Immediately after Skip (tMsRef jumped to durationMs before React re-rendered isEnded): exits to map.
    assert.equal(
      resolveFightEscAction({ logOpen: false, tab: "fight", autopsyOpen: false, tMs: 8000, durationMs: 8000 }),
      "exit_to_map",
    );
    assert.equal(
      resolveFightEscAction({ logOpen: false, tab: "fight", autopsyOpen: true, tMs: 7985, durationMs: 8000 }),
      "exit_to_map",
    );
    // Mid-fight with autopsy open closes autopsy; mid-fight without autopsy passes through to Settings.
    assert.equal(
      resolveFightEscAction({ logOpen: false, tab: "fight", autopsyOpen: true, tMs: 2500, durationMs: 8000 }),
      "close_autopsy",
    );
    assert.equal(
      resolveFightEscAction({ logOpen: false, tab: "fight", autopsyOpen: false, tMs: 2500, durationMs: 8000 }),
      "pass",
    );
  });

  it("syncs playingRef.current = false synchronously and pauses 33ms tick behind blocking modals", () => {
    const fightSrc = readSrc("ui/windows/fight/FightScreen.tsx");
    const skipIdx = fightSrc.indexOf("const handleSkipToEnd");
    assert.ok(skipIdx > 0);
    const skipBlock = fightSrc.slice(skipIdx, skipIdx + 260);
    assert.ok(skipBlock.includes("playingRef.current = false;"), "handleSkipToEnd must sync playingRef immediately");

    const hookSrc = readSrc("ui/windows/fight/use_fight_playback.ts");
    assert.ok(hookSrc.includes("if (hasBlockingFightOverlay()) return;"), "33ms tick must freeze while Settings/modal is open");
    assert.ok(hookSrc.includes("if (nextMs >= pb.duration_ms) {\n          playingRef.current = false;"));
    assert.ok(hookSrc.includes("resolveFightEscAction({") && hookSrc.includes("tMs: tMsRef.current"));
  });
});

describe("W22-WEB-P1-05 (shell hook): ttd:shell-nav event emission on window/full-screen/overlay navigation", () => {
  it("emits ttd:shell-nav via emitShellNavDismiss and wires it across shell_nav_effects, use_shell_hotkeys, and ShellWindowHosts", () => {
    assert.equal(SHELL_NAV_EVENT, "ttd:shell-nav");
    const prevWin = (globalThis as { window?: unknown }).window;
    const events: string[] = [];
    (globalThis as { window?: unknown }).window = {
      dispatchEvent(ev: CustomEvent) {
        events.push(ev.type);
        return true;
      },
    };
    try {
      emitShellNavDismiss();
    } finally {
      if (prevWin === undefined) delete (globalThis as { window?: unknown }).window;
      else (globalThis as { window?: unknown }).window = prevWin;
    }
    assert.deepEqual(events, ["ttd:shell-nav"]);

    assert.ok(readSrc("ui/shell/shell_nav_effects.ts").split("emitShellNavDismiss()").length >= 7);
    assert.ok(readSrc("ui/hud/use_shell_hotkeys.ts").split("emitShellNavDismiss()").length >= 8);
    assert.ok(readSrc("ui/shell/ShellWindowHosts.tsx").split("emitShellNavDismiss()").length >= 8);
  });
});

describe("Wave 22 Lane w22-w1 Hygiene: 0 CR bytes, <= 600 LOC, 0 as any, 0 raw hex/rgb/hsl, 0 three in ui/**", () => {
  it("passes all static hygiene guardrails across all 14 lane files", () => {
    for (const rel of LANE_FILES) {
      const full = path.join(SRC, rel);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} contains CR bytes`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC (${loc})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} contains 'as any'`);
      if (rel.startsWith("ui/")) {
        assert.equal(/from\s+["']three["']/.test(text), false, `${rel} imports three in ui/**`);
      }
      const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} contains raw #hex`);
      assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(codeOnly), false, `${rel} contains raw rgb()/hsl()`);
    }
  });
});
