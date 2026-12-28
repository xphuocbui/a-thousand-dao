/**
 * Wave 16 Sub-Lane `8A` Regression Test Suite (Part 2: Settings, Hotkeys, Theme, Chrome & L10n PO Completeness).
 * Covers `RC16-8A-P1-02`, `P1-04`, `P2-01`, `P2-04`, `P3-01` + `IC-W16-M1-13`, `IC-W16-M4-02`, `IC-W16-M4-INT-01..04`.
 * Pure Node test runner (`node --test`), strict typing, strict LF.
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const PO_DIR = path.join(REPO_ROOT, "assets/l10n/ui");

const {
  resolveObserverMapHotkey,
  tryUnwindFullScreenSubModal,
} = await import("../src/ui/hud/shell_hotkeys_helpers.js");
const { formatStoneCount } = await import("../src/ui/hud/hud_format.js");
const { formatLt } = await import("../src/ui/components/panel_styles.js");
const {
  UI_SCALE_STEPS,
  applyDisplayPrefsToDocument,
  buildSettingsReplayPatch,
  partialSettingsPatch,
  resetDefaultsPatch,
  sanitizePersistedSettings,
} = await import("../src/ui/settings/settings_helpers.js");
const { DEFAULT_SETTINGS, mergeSettingsPatch } = await import("../src/ui/shell/shared_session.js");
const { formatTooltipTitle } = await import("../src/ui/tooltip/tooltip_layout.js");
const { L10nStore, parsePo } = await import("../src/l10n/index.js");

describe("Wave 16 8A Mandatory P1 Regression Tests (Hotkeys, Escape Unwind & Settings)", () => {
  it("RC16-8A-P1-02 / IC-W16-M4-INT-01: Ctrl+S/L modal/FS guards, Enter/Space safety, Observer hotkeys, Q/F2 gating, fullscreen unwind & IME Escape", () => {
    // 1. Cancelable ttd:fullscreen-esc-unwind event contract (`IC-W16-M4-INT-01`).
    const prevWin = (globalThis as { window?: unknown }).window;
    let receivedEventName = "";
    let shouldPrevent = false;
    (globalThis as { window?: unknown }).window = {
      dispatchEvent(ev: CustomEvent) {
        receivedEventName = ev.type;
        if (shouldPrevent) ev.preventDefault();
        return !ev.defaultPrevented;
      },
    };
    try {
      shouldPrevent = false;
      assert.equal(tryUnwindFullScreenSubModal(), false);
      assert.equal(receivedEventName, "ttd:fullscreen-esc-unwind");
      shouldPrevent = true;
      assert.equal(tryUnwindFullScreenSubModal(), true);
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }

    // 2. Observer campaign-map hotkeys (1/2/3/./]/O/F).
    assert.deepEqual(resolveObserverMapHotkey("1", true), { type: "speed", speed: "1x" });
    assert.deepEqual(resolveObserverMapHotkey("2", true), { type: "speed", speed: "4x" });
    assert.deepEqual(resolveObserverMapHotkey("3", true), { type: "speed", speed: "10x" });
    assert.deepEqual(resolveObserverMapHotkey(".", true), { type: "step" });
    assert.deepEqual(resolveObserverMapHotkey("]", true), { type: "cycle_spotlight", reverse: false });
    assert.deepEqual(resolveObserverMapHotkey("o", true), { type: "toggle_watchlist" });
    assert.deepEqual(resolveObserverMapHotkey("F", true), { type: "open_finder" });
    assert.equal(resolveObserverMapHotkey("o", false), null, "O must respect letter_hotkeys=false");
    assert.equal(resolveObserverMapHotkey("f", false), null, "F must respect letter_hotkeys=false");
    assert.deepEqual(resolveObserverMapHotkey("1", false), { type: "speed", speed: "1x" });

    // 3. Static verification of use_shell_hotkeys.ts, ProvinceLedgerPanel.tsx, UncontrolledTextInput.tsx.
    const hotkeysSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_shell_hotkeys.ts"), "utf8");
    assert.ok(hotkeysSrc.includes("if (tryUnwindFullScreenSubModal()) {\n              return;\n            }"));
    assert.ok(hotkeysSrc.includes('if (ev.key === "F1" && !ev.repeat'), "F1 must guard against key repeat");
    assert.ok(
      hotkeysSrc.includes('(lk === "s" || lk === "l") && !s.settingsOpen && !hasModalOverlay && !hasZ7Overlay && !s.fullScreenState.visible'),
      "Ctrl+S/L must block when modal overlay or fullScreenState is visible",
    );
    assert.ok(hotkeysSrc.includes("if (ev.defaultPrevented || shouldSuppressHotkey(ev)"), "must respect ev.defaultPrevented");
    assert.ok(hotkeysSrc.includes("isTransientHudSurfaceOpen()") && hotkeysSrc.includes("!placesOpen"));
    assert.ok(hotkeysSrc.includes("isInteractiveActionTarget(activeTarget)"));
    assert.ok(hotkeysSrc.includes("setObserverRunning(!s.observerRunning)"), "Space must toggle Observer pause/resume");
    assert.ok(hotkeysSrc.includes('ev.key === "F2" || ((ev.key === "q" || ev.key === "Q") && s.letterHotkeys !== false)'));
    assert.ok(hotkeysSrc.includes('(currentEntry.subject ?? "").length === 0'), "C/S must switch to self when inspecting foreign subject");
    assert.ok(
      hotkeysSrc.indexOf("windowRegistry.loadByKind(matchedWindow.kind)") < hotkeysSrc.indexOf("clearWindowSubject(loaded.kind)"),
      "clearWindowSubject must happen after loadByKind & post-await guards",
    );

    const ledgerSrc = fs.readFileSync(path.join(SRC, "ui/hud/ProvinceLedgerPanel.tsx"), "utf8");
    assert.ok(ledgerSrc.includes("ev.stopPropagation();"), "ProvinceLedgerPanel row Enter/Space must stopPropagation");

    const inputSrc = fs.readFileSync(path.join(SRC, "ui/input/UncontrolledTextInput.tsx"), "utf8");
    const imeBlock = inputSrc.slice(inputSrc.indexOf("if (composingRef.current || isImeComposingEvent"), inputSrc.indexOf("skipNextBlurCommitRef.current = true;"));
    assert.ok(imeBlock.includes("ev.stopPropagation();"), "mid-IME Escape must stopPropagation");
    assert.equal(imeBlock.includes("ev.preventDefault();"), false, "mid-IME Escape must NOT call preventDefault so OS IME cancels preedit");
  });

  it("RC16-8A-P1-04 / IC-W16-M4-02 / IC-W16-M4-INT-04 / IC-W16-M1-13: All 7+3 settings controls, Formula F5 graded stones, slider reconciliation & unmount flush", () => {
    // 1. Formula F5 graded spirit stones.
    assert.equal(formatStoneCount(125_400, "en", "graded"), "12 High 54 Mid");
    assert.equal(formatStoneCount(125_400, "vi", "graded"), "12 Thượng 54 Trung");
    assert.equal(formatStoneCount(1_020_304, "en", "graded"), "1 Supreme 2 High 3 Mid 4 Lower");
    assert.equal(formatStoneCount(125_400, "en", "plain"), "125,400");
    assert.equal(formatStoneCount(0, "en", "graded"), "0 Lower");
    assert.equal(formatLt(125_400, "en", "graded"), "12 High 54 Mid");
    assert.equal(formatLt(125_400, "en", "plain"), "125.4K LT");

    // 2. IC-W16-M1-13 persisted fields (`borders`, `fight_formation_diagram`, `outliner_open`).
    assert.equal(DEFAULT_SETTINGS.borders, true);
    assert.equal(DEFAULT_SETTINGS.fight_formation_diagram, true);
    assert.equal(DEFAULT_SETTINGS.outliner_open, true);
    const san = sanitizePersistedSettings({ borders: false, fight_formation_diagram: false, outliner_open: false });
    assert.equal(san.borders, false);
    assert.equal(san.fight_formation_diagram, false);
    assert.equal(san.outliner_open, false);
    const replay = buildSettingsReplayPatch({ found: true, data: san });
    assert.equal(replay.borders, false);
    assert.equal(replay.fight_formation_diagram, false);
    assert.equal(replay.outliner_open, false);
    const merged = mergeSettingsPatch(partialSettingsPatch({ borders: false }), partialSettingsPatch({ outliner_open: false }));
    assert.equal(merged.borders, false);
    assert.equal(merged.outliner_open, false);
    assert.equal(resetDefaultsPatch().borders, true);
    assert.equal(resetDefaultsPatch().fight_formation_diagram, true);
    assert.equal(resetDefaultsPatch().outliner_open, true);

    // 3. SettingsModal + SettingsGameplaySection expose every v1 setting + Reset Seen Hints + search filter "hotkey".
    const modalSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsModal.tsx"), "utf8");
    const gameplaySrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsGameplaySection.tsx"), "utf8");
    const accessSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsRetreatSection.tsx"), "utf8");
    assert.ok(modalSrc.includes("hotkey hotkeys letter phim tat"), "showAccess search filter must include hotkey keywords");
    assert.ok(modalSrc.includes("if (busy || settings === prevSettingsRef.current) return;"), "must not advance prevSettingsRef while busy");
    assert.ok(modalSrc.includes("flushUncommittedDrafts") && modalSrc.includes("flushDraftsRef.current()"), "must flush slider drafts on close/unmount");
    for (const testId of [
      "toggle-letter-hotkeys",
      "toggle-vsync",
      "btn-fight-speed-",
      "toggle-fight-auto-pace",
      "btn-stone-format-",
      "toggle-new-player-hints",
      "btn-reset-seen-hints",
      "btn-quiet-mode-",
      "toggle-map-borders",
      "toggle-fight-formation-diagram",
      "toggle-outliner-open",
    ]) {
      assert.ok(
        gameplaySrc.includes(testId) || accessSrc.includes(testId) || modalSrc.includes(testId),
        `missing settings control testid: ${testId}`,
      );
    }
  });
});

describe("Wave 16 8A P2/P3 Theme, Chrome, Display IPC & L10n Catalog Parity", () => {
  it("RC16-8A-P2-01 / IC-W16-M4-INT-02 / IC-W16-M4-INT-03: rosewood.css z-ladder, 10px scale floor, 6 CB lens tokens, HudErrorBanner portal & App/Outliner/TopHudBar hygiene", () => {
    const css = fs.readFileSync(path.join(SRC, "theme/rosewood.css"), "utf8");
    const readZ = (name: string): number => {
      const m = new RegExp(`--ttd-z-${name}:\\s*(\\d+)`).exec(css);
      assert.ok(m !== null, `missing --ttd-z-${name}`);
      return Number.parseInt(m[1]!, 10);
    };
    assert.equal(readZ("music-popover"), 43);
    assert.ok(readZ("music-popover") < readZ("map-lens") && readZ("map-lens") < readZ("fullscreen"));
    assert.ok(css.includes("--ttd-text-xs: max(10px, calc(11px * var(--ttd-ui-scale, 1)))"));
    assert.ok(css.includes("--ttd-text-caption: max(10px, calc(11px * var(--ttd-ui-scale, 1)))"));
    assert.ok(css.includes("--ttd-text-compact: max(10px, calc(12px * var(--ttd-ui-scale, 1)))"));

    const cbIdx = css.indexOf('[data-theme="rosewood"][data-colorblind="true"]');
    assert.ok(cbIdx > 0);
    const normalBlock = css.slice(0, cbIdx);
    const cbBlock = css.slice(cbIdx);
    for (const tok of [
      "--ttd-lens-rich-qi",
      "--ttd-lens-ally",
      "--ttd-lens-war",
      "--ttd-lens-feud",
      "--ttd-lens-pop-high",
      "--ttd-lens-trade-hub",
    ]) {
      assert.ok(normalBlock.includes(`${tok}:`), `Rosewood block missing ${tok}`);
      assert.ok(cbBlock.includes(`${tok}:`), `Colorblind block missing ${tok}`);
    }

    const kitCss = fs.readFileSync(path.join(SRC, "theme/rosewood_kit.css"), "utf8");
    assert.ok(kitCss.includes("min-height: calc(16px * var(--ttd-ui-scale, 1));"));
    assert.ok(kitCss.includes("line-height: 1.1;"));

    const obsChromeSrc = fs.readFileSync(path.join(SRC, "ui/overlays/hud_overlays_observer.tsx"), "utf8");
    assert.ok(obsChromeSrc.includes("createPortal(banner, document.body)"), "HudErrorBanner must portal to document.body");
    assert.ok(obsChromeSrc.includes('var(--ttd-z-toast, 62)'));

    const appSrc = fs.readFileSync(path.join(SRC, "App.tsx"), "utf8");
    assert.ok(appSrc.includes("const observerModeActive = session.observerModeActive;"), "App must not duplicate observerModeActive state");
    assert.ok(appSrc.includes("if (fullScreenState.visible) setLensMenuOpen(false);"));
    assert.ok(appSrc.includes('session.closeOverlay("map_context");'));
    assert.ok(appSrc.includes("devStripOpen={devMode}"));

    const topBarSrc = fs.readFileSync(path.join(SRC, "ui/hud/TopHudBar.tsx"), "utf8");
    assert.ok(topBarSrc.includes("summary.player_id !== null && summary.player_id.length > 0"));

    const outlinerSrc = fs.readFileSync(path.join(SRC, "ui/outliner/OutlinerPanel.tsx"), "utf8");
    assert.ok(outlinerSrc.includes("top: devStripOpen ? 90 : 62"));
  });

  it("RC16-8A-P2-04: applyDisplayPrefsToDocument avoids duplicate Desktop window_mode IPC, v1 scale steps & title-screen retreat guard", () => {
    const prevDoc = (globalThis as { document?: unknown }).document;
    const prevWin = (globalThis as { window?: unknown }).window;
    let ipcCalls = 0;
    const props = new Map<string, string>();
    (globalThis as { document?: unknown }).document = {
      documentElement: { style: { setProperty: (k: string, v: string) => props.set(k, v) } },
    };
    (globalThis as { window?: unknown }).window = {
      ttdDesktop: {
        setWindowMode: async () => { ipcCalls += 1; },
      },
    };
    try {
      applyDisplayPrefsToDocument({ ui_scale: 125, window_mode: "borderless" });
      assert.equal(props.get("--ttd-ui-scale"), "1.25");
      assert.equal(ipcCalls, 0, "applyDisplayPrefsToDocument must NOT invoke duplicate ttd:window-mode-set IPC");
    } finally {
      (globalThis as { document?: unknown }).document = prevDoc;
      (globalThis as { window?: unknown }).window = prevWin;
    }
    assert.deepEqual([...UI_SCALE_STEPS], [75, 90, 100, 115, 125, 150]);

    const modalSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsModal.tsx"), "utf8");
    assert.ok(modalSrc.includes("const hasActiveWorld = summary !== null && summary.living_count > 0;"));
    assert.ok(modalSrc.includes("if (hasActiveWorld) {"));
  });

  it("RC16-8A-P3-01: {en,vi}.po strict LF, 1:1 count, all 24 route.titleKey + 13 Breakdown + ui.audio.volume_toggle + tooltip/mercy polish", () => {
    const enBytes = fs.readFileSync(path.join(PO_DIR, "en.po"));
    const viBytes = fs.readFileSync(path.join(PO_DIR, "vi.po"));
    assert.equal(enBytes.includes(13), false, "en.po must have 0 CR bytes");
    assert.equal(viBytes.includes(13), false, "vi.po must have 0 CR bytes");
    const enCat = parsePo(enBytes.toString("utf8"));
    const viCat = parsePo(viBytes.toString("utf8"));
    assert.equal(enCat.count, viCat.count, "en.po and vi.po must stay 1:1 equal entry count");
    assert.equal(enCat.missingCount, 0);
    assert.equal(viCat.missingCount, 0);

    // Dynamically collect all 24 route.titleKey strings across ui/windows/**
    const titleKeys = new Set<string>();
    const walk = (dir: string): void => {
      for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
        const full = path.join(dir, entry.name);
        if (entry.isDirectory()) walk(full);
        else if (entry.name.endsWith(".ts") || entry.name.endsWith(".tsx")) {
          const txt = fs.readFileSync(full, "utf8");
          for (const m of txt.matchAll(/titleKey:\s*"([^"]+)"/g)) {
            titleKeys.add(m[1]!);
          }
        }
      }
    };
    walk(path.join(SRC, "ui/windows"));
    assert.equal(titleKeys.size, 24);

    const requiredKeys = [
      ...titleKeys,
      "ui.audio.volume_toggle",
      "ui.character.stats",
      "dao_do.allocation",
      "dao_do.side_trees",
      "dao_do.ways",
      "fight.side_a.dealt",
      "fight.side_b.dealt",
      "economy.ledger_conservation",
      "economy.non_player_m",
      "economy.player_purse",
      "economy.formula_h_gap",
      "province.population",
      "province.tax_base",
      "province.capacity",
      "province.infra",
    ];
    for (const k of requiredKeys) {
      assert.ok(enCat.entries.has(k), `en.po missing required key: ${k}`);
      assert.ok(viCat.entries.has(k), `vi.po missing required key: ${k}`);
    }

    // Localized tooltip_layout fallback in Vietnamese.
    const viStore = new L10nStore();
    viStore.registerCatalog("vi", parsePo('msgid "ui.test"\nmsgstr "Kiểm thử"\n'));
    viStore.setLocale("vi");
    const viTitle = formatTooltipTitle(
      { key: "p12", title: "p12", subtitle: "Đang tải...", body_markup: "", breakdown: null, wiki_slug: null },
      true,
      viStore,
    );
    assert.equal(viTitle, "Chi tiết nhân vật");

    // BreakdownTable localized bound badges & EventDialogueModal avoids fabricated age:40/realm_index:2.
    const bdSrc = fs.readFileSync(path.join(SRC, "ui/tooltip/BreakdownTable.tsx"), "utf8");
    assert.ok(bdSrc.includes("localizeBoundBadge("));
    const evModalSrc = fs.readFileSync(path.join(SRC, "ui/overlays/EventDialogueModal.tsx"), "utf8");
    assert.equal(evModalSrc.includes("age: 40"), false, "EventDialogueModal must not fabricate hardcoded age: 40");
    assert.equal(evModalSrc.includes("realm_index: 2"), false, "EventDialogueModal must not fabricate hardcoded realm_index: 2");
  });
});
