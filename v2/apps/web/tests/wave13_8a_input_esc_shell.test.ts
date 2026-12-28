/**
 * Wave 13 Sub-Lane `8A` P1 regression tests:
 * - `RC608-P1-03`: `isTextInputElement` & `shouldSuppressHotkey` exclude non-text `<input>` types
 * - `RC608-P1-04`: `Escape` in `UncontrolledTextInput` skips `onCommit` on blur; IME `isComposing` cancels without `blur()`
 * - `RC608-P1-05`: Zero capture-phase Escape hijacks on popovers/`TitleNewGameModal`; `lensMenuOpen` routed via `EscRouter`
 * - `RC608-P1-06`: Full-screen open closes drawer/places/tooltips & hides drawer; `suspend_for_wiki` clears `confirmArmed`
 * - `RC608-P1-17`: `App.tsx` applies `setReducedMotion`, `setColorblind`, `setLocale`, `setSnapshot` immediately after `mountMapHost`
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
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");

const {
  handleEscapeBlurFirst,
  isTextInputElement,
  shouldSuppressHotkey,
} = await import("../src/ui/input/input_guards.js");
const {
  createFullScreenHostState,
  fullScreenHostReducer,
} = await import("../src/ui/shell/full_screen_host.js");

describe("Wave 13 8A RC608-P1-03: non-text <input> hotkey suppression", () => {
  it("returns false for range, checkbox, radio, button, and true for text/textarea/contentEditable", () => {
    for (const inputType of ["range", "checkbox", "radio", "button", "submit", "reset", "file", "color", "hidden"]) {
      const el = { tagName: "INPUT", type: inputType };
      assert.equal(isTextInputElement(el), false, `type=${inputType} must not be text input`);
      assert.equal(shouldSuppressHotkey({ key: "c" }, el), false, `hotkey c must work on type=${inputType}`);
    }
    const textEl = { tagName: "INPUT", type: "text" };
    assert.equal(isTextInputElement(textEl), true);
    assert.equal(shouldSuppressHotkey({ key: "c" }, textEl), true);
    assert.equal(isTextInputElement({ tagName: "TEXTAREA" }), true);
    assert.equal(isTextInputElement({ tagName: "DIV", isContentEditable: true }), true);
  });
});

describe("Wave 13 8A RC608-P1-04: Escape blur-without-commit & IME composition preservation", () => {
  it("cancels composition without calling blur() or preventDefault() when isComposing is true", () => {
    let blurred = 0;
    let prevented = 0;
    let cancelled = 0;
    const textEl = {
      tagName: "INPUT",
      type: "text",
      blur() {
        blurred += 1;
      },
    };
    const consumed = handleEscapeBlurFirst(
      {
        key: "Escape",
        isComposing: true,
        preventDefault() {
          prevented += 1;
        },
      },
      textEl,
      () => {
        cancelled += 1;
      },
    );
    assert.equal(consumed, true);
    assert.equal(cancelled, 1);
    assert.equal(blurred, 0, "must NOT rip focus mid-IME composition");
    assert.equal(prevented, 0, "must NOT preventDefault mid-IME so OS IME cancels preedit");

    // Non-composing Escape blurs and prevents default.
    const consumedNormal = handleEscapeBlurFirst(
      {
        key: "Escape",
        isComposing: false,
        preventDefault() {
          prevented += 1;
        },
      },
      textEl,
      () => {
        cancelled += 1;
      },
    );
    assert.equal(consumedNormal, true);
    assert.equal(blurred, 1);
    assert.equal(prevented, 1);
  });

  it("guards UncontrolledTextInput against blur-commit on Escape and OutlinerPanel against blur pin-add", () => {
    const inputSrc = fs.readFileSync(path.join(SRC, "ui/input/UncontrolledTextInput.tsx"), "utf8");
    assert.ok(inputSrc.includes("skipNextBlurCommitRef"), "UncontrolledTextInput must skip blur commit on Escape");
    const outlinerSrc = fs.readFileSync(path.join(SRC, "ui/outliner/OutlinerPanel.tsx"), "utf8");
    assert.ok(outlinerSrc.includes("btn-pin-selected") && !outlinerSrc.includes("onBlur"), "OutlinerPanel must pin via explicit button only (raw dev input removed in v1 parity)");
  });
});

describe("Wave 13 8A RC608-P1-05 / Wave 14 RC8A-P1-02: Escape precedence & guarded popover capture", () => {
  it("guards capture-phase Escape on the 4 popovers with isCoveredByHigherSurface and keeps TitleNewGameModal bubble-phase", () => {
    for (const rel of [
      "ui/shell/WindowIconRail.tsx",
      "ui/hud/AlertRow.tsx",
      "ui/hud/ObserverWatchlistPopover.tsx",
    ]) {
      const src = fs.readFileSync(path.join(SRC, rel), "utf8");
      assert.ok(
        /addEventListener\(\s*["']keydown["'][^)]*capture\s*:\s*true/.test(src),
        `${rel} must handle Escape in capture phase before useShellHotkeys (RC8A-P1-02)`,
      );
      assert.ok(
        src.includes("isCoveredByHigherSurface()"),
        `${rel} must yield to higher overlays/modals via isCoveredByHigherSurface()`,
      );
      assert.equal(
        src.includes("stopImmediatePropagation"),
        false,
        `${rel} must not call stopImmediatePropagation()`,
      );
    }
    const titleSrc = fs.readFileSync(path.join(SRC, "ui/overlays/TitleNewGameModal.tsx"), "utf8");
    assert.equal(
      /addEventListener\(\s*["']keydown["'][^)]*capture\s*:\s*true/.test(titleSrc),
      false,
      "TitleNewGameModal must not register capture-phase keydown Escape hijack",
    );
    assert.equal(titleSrc.includes("stopImmediatePropagation"), false);

    const hotkeysSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_shell_hotkeys.ts"), "utf8");
    assert.equal(
      /if\s*\(\s*s\.lensMenuOpen\s*\)\s*\{\s*ev\.preventDefault/.test(hotkeysSrc),
      false,
      "use_shell_hotkeys.ts must route lensMenuOpen through EscRouter rather than early return",
    );
    const alertSrc = fs.readFileSync(path.join(SRC, "ui/hud/AlertRow.tsx"), "utf8");
    assert.ok(
      alertSrc.includes("popoverAlerts.length === 0"),
      "AlertRow must reset overflowMode when popoverAlerts becomes empty",
    );
  });
});

describe("Wave 13 8A RC608-P1-06: full-screen drawer close & F1 Wiki confirmArmed clear", () => {
  it("clears confirmArmed on suspend_for_wiki so Escape never deadlocks while Wiki is open", () => {
    let state = createFullScreenHostState();
    state = fullScreenHostReducer(state, { type: "open", kind: "refining", subject: "" });
    state = fullScreenHostReducer(state, { type: "set_confirm_armed", armed: true });
    assert.equal(state.confirmArmed, true);

    state = fullScreenHostReducer(state, { type: "suspend_for_wiki", wikiOpened: true });
    assert.equal(state.visible, false);
    assert.equal(state.wikiSuspendedFull, true);
    assert.equal(state.confirmArmed, false, "suspend_for_wiki must clear confirmArmed");
  });

  it("closes drawer/places/tooltips on full-screen open and hides drawer when full screen active", () => {
    const hostsSrc = fs.readFileSync(path.join(SRC, "ui/shell/ShellWindowHosts.tsx"), "utf8");
    const navSrc = fs.readFileSync(path.join(SRC, "ui/shell/shell_nav_effects.ts"), "utf8");
    const hotkeysSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_shell_hotkeys.ts"), "utf8");
    assert.ok(hostsSrc.includes("activeFull === null") || hostsSrc.includes("!fullScreenState.visible"));
    assert.ok(navSrc.includes('dispatchWindow({ type: "close" })') && navSrc.includes('closeOverlay("places_panel")') && navSrc.includes("closeAllWindowTooltips()"));
    assert.ok(hotkeysSrc.includes("fullScreenState.visible && s.fullScreenState.confirmArmed"));
  });
});

describe("Wave 13 8A RC608-P1-17: App.tsx mountMapHost immediate sync & IC-M4-01 wiring", () => {
  it("applies reducedMotion, colorblind, locale, and snapshot immediately after mountMapHost", () => {
    const appSrc = fs.readFileSync(path.join(SRC, "App.tsx"), "utf8");
    const mountIdx = appSrc.indexOf("mapHostRef.current = handle;");
    assert.ok(mountIdx > 0);
    const afterMount = appSrc.slice(mountIdx, mountIdx + 500);
    assert.ok(afterMount.includes("handle.setReducedMotion("));
    assert.ok(afterMount.includes("handle.setColorblind("));
    assert.ok(afterMount.includes("handle.setLocale("));
    assert.ok(afterMount.includes("handle.setSnapshot("));
    assert.ok(appSrc.includes("setLoopPaused(fullScreenState.visible)"));
    assert.ok(appSrc.includes("locale={activeLocale}"));
  });
});
