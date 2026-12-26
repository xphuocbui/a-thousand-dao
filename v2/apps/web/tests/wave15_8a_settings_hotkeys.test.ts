/**
 * Wave 15 Sub-Lane `8A` Regression Test Suite (Part 2: Scale CSS, Settings, Audio Strip & Hotkeys/IME).
 * Covers mandatory P1s `RC15-8A-P1-01`, `P1-02`, `P1-03`, `P1-08` plus `RC15-8A-P2-02` and `IC-W15-M1-SETTINGS`.
 * Pure Node test runner (`node --test`), strict typing, pure LF, `<= 600` LOC.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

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

const {
  DEFAULT_DISPLAY_PREFS,
  LOCAL_SETTINGS_STORAGE_KEY,
  applyDisplayPrefsToDocument,
  buildSettingsReplayPatch,
  loadPersistedSettings,
  patchPersistedSettings,
  resetDefaultsPatch,
  resetPersistedSettingsCacheForTest,
  sanitizePersistedSettings,
} = await import("../src/ui/settings/settings_helpers.js");
const { DEFAULT_SETTINGS, mergeSettingsPatch } = await import("../src/ui/shell/shared_session.js");
const {
  bindSharedSession,
  dispatchWindowCommand,
} = await import("../src/ui/components/window_runtime.js");
const {
  buildHigherSurfaceSelector,
  dismissTopHudPopoverEsc,
  handleEscapeBlurFirst,
  isCoveredByHigherSurface,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} = await import("../src/ui/input/input_guards.js");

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

describe("Wave 15 8A Mandatory P1 Regression Tests (Theme Scale, Settings, Audio Strip & Keyboard/IME)", () => {
  it("RC15-8A-P1-01: rosewood.css declares --ttd-ui-scale only on :root and shell chrome has 0 hardcoded px font sizes", () => {
    const css = fs.readFileSync(path.join(SRC, "theme/rosewood.css"), "utf8");
    const rootBlock = /:root\s*\{([^}]*)\}/.exec(css);
    assert.ok(rootBlock !== null, ":root block must exist in rosewood.css");
    assert.ok(rootBlock[1]!.includes("--ttd-ui-scale: 1;"), ":root must declare --ttd-ui-scale: 1");
    assert.ok(rootBlock[1]!.includes("--ttd-text-body: calc(16px * var(--ttd-ui-scale, 1));"));

    const themeBlock = /\[data-theme="rosewood"\]\s*\{([^}]*)\}/.exec(css);
    assert.ok(themeBlock !== null, '[data-theme="rosewood"] block must exist');
    assert.equal(
      themeBlock[1]!.includes("--ttd-ui-scale:"),
      false,
      '[data-theme="rosewood"] must NOT re-declare --ttd-ui-scale (which froze HUD at 100%)',
    );

    const kitCss = fs.readFileSync(path.join(SRC, "theme/rosewood_kit.css"), "utf8");
    assert.equal(/font-size:\s*\d+px/.test(kitCss), false, "rosewood_kit.css must have 0 hardcoded px font-size");

    for (const rel of [
      "ui/shell/WindowIconRail.tsx",
      "ui/hud/ProvinceLedgerPanel.tsx",
      "ui/outliner/OutlinerPanel.tsx",
    ]) {
      const src = fs.readFileSync(path.join(SRC, rel), "utf8");
      assert.equal(/fontSize:\s*\d+/.test(src), false, `${rel} must have 0 hardcoded numeric fontSize`);
    }
  });

  it("RC15-8A-P1-02 / IC-W15-M4-07 / IC-W15-M1-SETTINGS: display scale preserved, Desktop IPC never clobbered, Web OS locale preserved & 7 v1 settings mirrored", async () => {
    assert.equal(DEFAULT_DISPLAY_PREFS.window_mode, "fullscreen", "IC-W15-M4-07 default must be fullscreen");

    // 1) applyDisplayPrefsToDocument({ window_mode }) MUST NOT reset --ttd-ui-scale!
    const styleProps = new Map<string, string>();
    const prevDoc = (globalThis as { document?: unknown }).document;
    const prevWin = (globalThis as { window?: unknown }).window;
    const prevStorage = (globalThis as { localStorage?: unknown }).localStorage;
    (globalThis as { document?: unknown }).document = {
      documentElement: {
        style: {
          setProperty(k: string, v: string) { styleProps.set(k, v); },
          getPropertyValue(k: string) { return styleProps.get(k) ?? ""; },
        },
      },
    };
    const storage = makeMemoryStorage();
    (globalThis as { localStorage?: unknown }).localStorage = storage;
    let desktopWritten: Record<string, unknown> | null = null;
    (globalThis as { window?: unknown }).window = {
      ttdDesktop: {
        async readSettings() {
          return { locale: "vi", ui_scale: 130, window_mode: "fullscreen", audio_master: 60 };
        },
        async writeSettings(payload: Record<string, unknown>) {
          desktopWritten = payload;
        },
        async setWindowMode() {},
      },
    };
    try {
      resetPersistedSettingsCacheForTest();
      applyDisplayPrefsToDocument({ ui_scale: 135 });
      assert.equal(styleProps.get("--ttd-ui-scale"), "1.35");
      applyDisplayPrefsToDocument({ window_mode: "borderless" });
      assert.equal(styleProps.get("--ttd-ui-scale"), "1.35", "window_mode click must NOT reset --ttd-ui-scale");

      // 2) Desktop IPC settings loaded & mirrored; patching ui_scale preserves locale/window_mode/audio_master!
      const loaded = await loadPersistedSettings();
      assert.equal(loaded.found, true);
      assert.equal(loaded.data.locale, "vi");
      await patchPersistedSettings({ ui_scale: 120 });
      assert.ok(desktopWritten !== null);
      assert.equal(desktopWritten["locale"], "vi");
      assert.equal(desktopWritten["window_mode"], "fullscreen");
      assert.equal(desktopWritten["audio_master"], 60);
      assert.equal(desktopWritten["ui_scale"], 120);

      // 3) Partial display-pref payload on Web preserves OS locale via detectOsLocale.
      const replay = buildSettingsReplayPatch({ found: true, data: { ui_scale: 125 } }, "vi-VN");
      assert.equal(replay.locale, "vi", "partial web display pref save must not forget OS locale");

      // 4) IC-W15-M1-SETTINGS: all 7 additive v1 settings fields default, sanitize, merge, and replay cleanly.
      assert.equal(DEFAULT_SETTINGS.letter_hotkeys, true);
      assert.equal(DEFAULT_SETTINGS.vsync, true);
      assert.equal(DEFAULT_SETTINGS.fight_speed, 1.0);
      assert.equal(DEFAULT_SETTINGS.fight_auto_pace, true);
      assert.equal(DEFAULT_SETTINGS.spirit_stone_format, "plain");
      assert.equal(DEFAULT_SETTINGS.new_player_hints, true);
      assert.equal(DEFAULT_SETTINGS.quiet_season_mode, "toast");

      const san = sanitizePersistedSettings({
        letter_hotkeys: false,
        vsync: false,
        fight_speed: 2.0,
        fight_auto_pace: false,
        spirit_stone_format: "graded",
        new_player_hints: false,
        quiet_season_mode: "modal",
      });
      assert.equal(san.letter_hotkeys, false);
      assert.equal(san.fight_speed, 2.0);
      assert.equal(san.spirit_stone_format, "graded");
      assert.equal(san.quiet_season_mode, "modal");

      const merged = mergeSettingsPatch({ letter_hotkeys: false }, { quiet_season_mode: "modal" });
      assert.equal(merged.letter_hotkeys, false);
      assert.equal(merged.quiet_season_mode, "modal");
      assert.equal(resetDefaultsPatch().letter_hotkeys, true);

      // Verify SettingsModal guards slider drafts on settings prop update (not busy: true -> false) and commits ui_scale on pointer/key/blur.
      const modalSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsModal.tsx"), "utf8");
      assert.ok(modalSrc.includes("const settingsUpdated = settings !== prevSettingsRef.current;"));
      assert.ok(modalSrc.includes("patchPersistedSettings({ ui_scale:"));
      assert.ok(modalSrc.includes("Retreat wake preferences saved."));
      assert.ok(modalSrc.includes("audioEngine.setBusVolumePct(bus, v)"));
    } finally {
      resetPersistedSettingsCacheForTest();
      (globalThis as { document?: unknown }).document = prevDoc;
      (globalThis as { window?: unknown }).window = prevWin;
      (globalThis as { localStorage?: unknown }).localStorage = prevStorage;
    }
  });

  it("RC15-8A-P1-03: dispatchWindowCommand(update_settings) persists audio changes & GameMenuAudioStrip guards in-flight drafts", async () => {
    const storage = makeMemoryStorage();
    const prevStorage = (globalThis as { localStorage?: unknown }).localStorage;
    const prevWin = (globalThis as { window?: unknown }).window;
    (globalThis as { localStorage?: unknown }).localStorage = storage;
    (globalThis as { window?: unknown }).window = {};
    resetPersistedSettingsCacheForTest();
    try {
      bindSharedSession({
        ensureClient: async () => { throw new Error("unused"); },
        bumpRevision: () => undefined,
        postCommand: async (cmd) => {
          assert.equal(cmd.kind, "update_settings");
          return { kind: "action_ack", action: "update_settings", message: "ok", state_hash: "0", audio_cues: [] };
        },
      });
      const res = await dispatchWindowCommand({
        kind: "update_settings",
        settings: { audio_mute: true, audio_master: 40 },
      });
      assert.equal(res.ok, true);
      await new Promise((r) => setTimeout(r, 15));
      const raw = storage.getItem(LOCAL_SETTINGS_STORAGE_KEY);
      assert.ok(raw !== null, "update_settings via dispatchWindowCommand must persist to storage");
      const parsed = JSON.parse(raw) as Record<string, unknown>;
      assert.equal(parsed["audio_mute"], true);
      assert.equal(parsed["audio_master"], 40);

      const stripSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GameMenuAudioStrip.tsx"), "utf8");
      assert.ok(stripSrc.includes("inFlightCountRef.current > 0"), "must guard in-flight drafts against stale settings props");
      assert.ok(stripSrc.includes("langRef.current"), "must read live langRef on unmount flush");
    } finally {
      resetPersistedSettingsCacheForTest();
      (globalThis as { localStorage?: unknown }).localStorage = prevStorage;
      (globalThis as { window?: unknown }).window = prevWin;
    }
  });

  it("RC15-8A-P1-08 & RC15-8A-P2-02: higher-surface drawer/banner guards, LIFO/z-order popover Escape, IME Escape & modal raw input blur-first + v1 hotkeys", () => {
    const sel = buildHigherSurfaceSelector();
    assert.ok(sel.includes('[data-testid="window-host-drawer"]'));
    assert.ok(sel.includes('[data-testid="season-pause-banner"]'));
    assert.ok(sel.includes('[data-testid="season-pause-banner-pill"]'));

    // LIFO / z-order popover Escape arbitration
    const closed: string[] = [];
    const uRail = registerHudPopoverEsc("rail-more", 28, () => closed.push("rail-more"));
    const uWatch = registerHudPopoverEsc("observer-watchlist", 34, () => closed.push("observer-watchlist"));
    try {
      assert.equal(isTopHudPopoverEsc("observer-watchlist"), true);
      assert.equal(isTopHudPopoverEsc("rail-more"), false);

      // Covered by window-host-drawer -> popover MUST stand down!
      const prevDoc = (globalThis as { document?: unknown }).document;
      try {
        (globalThis as { document?: unknown }).document = {
          querySelector(s: string) {
            return s.includes("window-host-drawer") ? {} : null;
          },
        };
        assert.equal(isCoveredByHigherSurface(), true);
        assert.equal(dismissTopHudPopoverEsc(), false);
        assert.deepEqual(closed, []);

        // Uncovered -> higher-z popover closes first, then lower-z popover.
        (globalThis as { document?: unknown }).document = { querySelector: () => null };
        assert.equal(dismissTopHudPopoverEsc(), true);
        assert.deepEqual(closed, ["observer-watchlist"]);
        assert.equal(dismissTopHudPopoverEsc(), true);
        assert.deepEqual(closed, ["observer-watchlist", "rail-more"]);
      } finally {
        (globalThis as { document?: unknown }).document = prevDoc;
      }
    } finally {
      uRail();
      uWatch();
    }

    // Raw <input type="number"> inside modal blurs on first Escape before modal closes.
    let blurred = false;
    let prevented = false;
    const rawNumInput = { tagName: "INPUT", type: "number", blur() { blurred = true; } };
    const consumed = handleEscapeBlurFirst(
      { key: "Escape", preventDefault() { prevented = true; } },
      rawNumInput,
    );
    assert.equal(consumed, true);
    assert.equal(blurred, true);
    assert.equal(prevented, true);

    // UncontrolledTextInput IME Escape cancels without blurring or committing preedit.
    const inputSrc = fs.readFileSync(path.join(SRC, "ui/input/UncontrolledTextInput.tsx"), "utf8");
    const imeBlock = inputSrc.slice(
      inputSrc.indexOf("if (composingRef.current || isImeComposingEvent(ev.nativeEvent))"),
      inputSrc.indexOf("skipNextBlurCommitRef.current = true"),
    );
    assert.equal(imeBlock.includes("handleEscapeBlurFirst"), false, "IME Escape must not call blur-first");
    assert.ok(inputSrc.includes("onFocus={handleFocus}"), "skipNextBlurCommitRef must clear on focus/input");

    // use_shell_hotkeys runs handleEscapeBlurFirst BEFORE routeEsc and wires F5/F9/Ctrl+S/L/F/Space/Enter + letterHotkeys.
    const hotkeysSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_shell_hotkeys.ts"), "utf8");
    const blurIdx = hotkeysSrc.indexOf("if (handleEscapeBlurFirst(ev))");
    const routeIdx = hotkeysSrc.indexOf("const outcome = routeEsc(");
    assert.ok(blurIdx > 0 && routeIdx > blurIdx, "handleEscapeBlurFirst must run BEFORE routeEsc");
    for (const token of ['ev.key === "F5"', 'ev.key === "F9"', 'lk === "s" || lk === "l"', 'lk === "f"', 'ev.key === " "', 'ev.key === "Enter"', "s.letterHotkeys !== false"]) {
      assert.ok(hotkeysSrc.includes(token), `use_shell_hotkeys missing ${token}`);
    }

    // App.tsx defaults outlinerOpen to true (IC-W15-M1-SETTINGS), reads OS reduced motion, and resets map effects on worldResetNonce.
    const appSrc = fs.readFileSync(path.join(SRC, "App.tsx"), "utf8");
    assert.ok(appSrc.includes("useState(true)"), "outlinerOpen defaults to true");
    assert.ok(appSrc.includes("useState(readOsReducedMotion)"));
    assert.ok(appSrc.includes("mapHostRef.current?.resetWorldEffects()"));
  });
});
