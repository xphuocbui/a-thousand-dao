/**
 * Wave 18 Sub-Lane `8A-shell-chrome` Regression Test Suite (`RC18-8A-01..08`).
 * Covers all 5 mandatory P1s (`RC18-8A-01..05`), all 3 P2s (`RC18-8A-06..08`),
 * `IC-W18-M3-01`, `IC-W18-M3-02`, `IC-W18-M4-INT-02`, and hard guardrails.
 * Pure Node test runner (`node --test`), strict typing, strict LF.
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
import type {
  Breakdown,
  CharacterView,
  ItemCardDto,
  PendingModalPayload,
  SettingsView,
  WorldSummaryView,
} from "@ttd/bridge-types";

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
const SRC = path.resolve(HERE, "../src");
const REPO_ROOT = path.resolve(HERE, "../../../..");
const assetDiskPath = (url: string): string => path.join(REPO_ROOT, url.replace(/^\/+/, ""));

const {
  isObserverPeekSession,
  notifyObserverPeekReadOnly,
} = await import("../src/ui/overlays/hud_overlays_observer.js");
const { ObserverClockBar } = await import("../src/ui/hud/ObserverHudSuite.js");
const { SettingsModal } = await import("../src/ui/settings/SettingsModal.js");
const { computeMapContextPosition } = await import("../src/ui/overlays/map_context_actions.js");
const { resolveObserverMapHotkey } = await import("../src/ui/hud/shell_hotkeys_helpers.js");
const { EventChoicesList } = await import("../src/ui/overlays/EventModalSections.js");
const { BreakdownTable } = await import("../src/ui/tooltip/BreakdownTable.js");
const { resolveItemIcon } = await import("../src/ui/components/asset_resolvers.js");
const { ItemCardView } = await import("../src/ui/components/ItemCardView.js");
const { formatRealm } = await import("../src/ui/components/panel_styles.js");
const { formatCultivationHud } = await import("../src/ui/hud/hud_format.js");
const { TopHudBar } = await import("../src/ui/hud/TopHudBar.js");
const { AudioBusEngine } = await import("../src/audio/audio_engine.js");
const { L10nStore } = await import("../src/l10n/l10n.js");

function makeSampleSettings(overrides: Partial<SettingsView> = {}): SettingsView {
  return {
    locale: "en",
    audio_master: 80,
    audio_music: 70,
    audio_ambience: 60,
    audio_sfx: 80,
    audio_ui: 75,
    audio_mute: false,
    tooltip_delay: 0.3,
    tooltip_lock_delay: 1.0,
    tooltip_warm_window: 0.5,
    tooltip_close_grace: 0.4,
    tooltip_depth_max: 3,
    tooltip_lock: ["timer"],
    reduced_motion: false,
    colorblind: false,
    letter_hotkeys: true,
    borders: true,
    outliner_open: true,
    new_player_hints: true,
    quiet_season_mode: "off",
    spirit_stone_format: "plain",
    fight_speed: 1,
    fight_auto_pace: false,
    fighter_style: "portrait",
    vsync: true,
    ...overrides,
  } as SettingsView;
}

function makeSampleItem(overrides: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id: "herb_1",
    name: "Ngưng Khí Thảo",
    kind: "herb",
    template_id: "ngung_khi_thao",
    element: "moc",
    grade: 1,
    rarity: 1,
    qty: 1,
    value_lt: 0,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: [],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: 245,
    lost: false,
    planted: true,
    is_bt: false,
    tier: null,
    attuned_way_id: null,
    ...overrides,
  } as ItemCardDto;
}

describe("Wave 18 8A Mandatory P1 Regression Tests (RC18-8A-01..05)", () => {
  it("RC18-8A-01 (P1, IC-W18-M3-01): Observer Peek read-only clock guard, compact Peek · Return button & notice toast", () => {
    assert.equal(isObserverPeekSession(true, { player_id: "p5267" }), true);
    assert.equal(isObserverPeekSession(true, { player_id: "" }), false);
    assert.equal(isObserverPeekSession(true, { player_id: "   " }), false);
    assert.equal(isObserverPeekSession(true, { player_id: null }), false);
    assert.equal(isObserverPeekSession(false, { player_id: "p5267" }), false);
    assert.equal(isObserverPeekSession(undefined, { player_id: "p5267" }), false);

    const noop = () => undefined;
    const peekHtml = renderToStaticMarkup(
      createElement(ObserverClockBar, {
        speed: "pause",
        dateLabel: "Y200 · Spring",
        eraLabel: "Standard",
        watchCount: 2,
        peekOnly: true,
        locale: "en",
        onSelectSpeed: noop,
        onStep: noop,
        onRunUntil: noop,
        onExitPeek: noop,
        onToggleWatchlist: noop,
        onOpenLegends: noop,
        onToggleGodDrawer: noop,
        onOpenFinder: noop,
      }),
    );
    assert.ok(peekHtml.includes('data-peek-only="true"'));
    assert.match(peekHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-observer-pause"/);
    assert.match(peekHtml, /<button[^>]*disabled=""[^>]*aria-label="Step \+1 Season"/);
    assert.match(peekHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-observer-speed-1x"/);
    assert.match(peekHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-observer-speed-4x"/);
    assert.match(peekHtml, /<button[^>]*disabled=""[^>]*data-testid="btn-observer-speed-10x"/);
    assert.match(peekHtml, /<button[^>]*disabled=""[^>]*>[^<]*<img[^>]*badge_clock_run_until\.png[^>]*><span>Run Until<\/span>/);
    assert.ok(peekHtml.includes('data-testid="btn-observer-exit-peek"'), "Peek · Return button must render in peekOnly mode");
    assert.ok(peekHtml.includes("Peek · Return"));
    const watchMatch = /<button[^>]*data-testid="btn-observer-watchlist"[^>]*>/.exec(peekHtml);
    assert.ok(watchMatch !== null && !watchMatch[0].includes("disabled"), "Watchlist button must stay enabled in peek mode");

    const detachedHtml = renderToStaticMarkup(
      createElement(ObserverClockBar, {
        speed: "1x",
        dateLabel: "Y200 · Spring",
        watchCount: 0,
        peekOnly: false,
        locale: "en",
        onSelectSpeed: noop,
        onStep: noop,
        onRunUntil: noop,
        onToggleWatchlist: noop,
      }),
    );
    assert.equal(detachedHtml.includes("btn-observer-exit-peek"), false);
    const speed1xMatch = /<button[^>]*data-testid="btn-observer-speed-1x"[^>]*>/.exec(detachedHtml);
    assert.ok(speed1xMatch !== null && !speed1xMatch[0].includes("disabled"));

    // Verify peek toast dispatch on time-advance hotkey attempt.
    const dispatched: Array<{ type: string; detail?: unknown }> = [];
    const prevWin = (globalThis as { window?: unknown }).window;
    try {
      (globalThis as { window?: unknown }).window = {
        dispatchEvent: (ev: { type: string; detail?: unknown }) => {
          dispatched.push(ev);
          return true;
        },
      };
      notifyObserverPeekReadOnly("en");
      assert.equal(dispatched.length, 1);
      assert.equal(dispatched[0]?.type, "ttd:toast");
      const detail = dispatched[0]?.detail as { kind?: string; title?: string } | undefined;
      assert.equal(detail?.kind, "notice");
      assert.ok((detail?.title ?? "").includes("Observer Peek is read-only"));
    } finally {
      (globalThis as { window?: unknown }).window = prevWin;
    }

    // Preserve U22 E2E regex `/Observer:\s*(ON|OFF)/i` and peek labels in overlays.
    const mainPageSrc = fs.readFileSync(path.join(SRC, "ui/overlays/GameMenuMainPage.tsx"), "utf8");
    assert.match(mainPageSrc, /Observer:\s*ON/);
    assert.match(mainPageSrc, /Observer:\s*OFF/);
    const journalSrc = fs.readFileSync(path.join(SRC, "ui/overlays/ObserverJournalOverlay.tsx"), "utf8");
    assert.ok(journalSrc.includes("Observer Peek"));
  });

  it("RC18-8A-02 (P1): SettingsModal mounts search input in headerRight for initial focus + expands 1080p fit", () => {
    const html = renderToStaticMarkup(
      createElement(SettingsModal, {
        open: true,
        settings: makeSampleSettings(),
        summary: null,
        audioEngine: new AudioBusEngine(),
        l10n: new L10nStore(),
        busy: false,
        onPatchSettings: () => undefined,
        onClose: () => undefined,
      }),
    );
    const closeIdx = html.indexOf('data-testid="btn-close-settings"');
    const searchIdx = html.indexOf('type="search"');
    assert.ok(closeIdx > 0 && searchIdx > 0, "SettingsModal must render both close button and search filter");
    assert.ok(
      searchIdx < closeIdx,
      "W21-07 places <input type='search'> inside headerRight ahead of btn-close-settings",
    );

    const settingsSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsModal.tsx"), "utf8");
    assert.ok(settingsSrc.includes("filterInputRef.current?.focus({ preventScroll: true })"));
    assert.ok(settingsSrc.includes('maxHeight="min(920px, calc(100vh - 44px))"'));
  });

  it("RC-W3CL05-07: the Settings footer offers a world seed to copy only while a world is loaded", () => {
    const render = (living_count: number): string => {
      const summary: Partial<WorldSummaryView> = { living_count, year: 200, season: 0 };
      return renderToStaticMarkup(
        createElement(SettingsModal, {
          open: true,
          settings: makeSampleSettings(),
          summary: summary as WorldSummaryView,
          worldSeed: "42",
          audioEngine: new AudioBusEngine(),
          l10n: new L10nStore(),
          busy: false,
          onPatchSettings: () => undefined,
          onClose: () => undefined,
        }),
      );
    };
    const empty = render(0);
    assert.ok(empty.includes("No world loaded") && !empty.includes("World seed"));
    assert.ok(!empty.includes("btn-settings-copy-seed"));
    const loaded = render(5112);
    assert.ok(loaded.includes("World seed 42") && loaded.includes("btn-settings-copy-seed"));
  });

  it("RC18-8A-03 (P1): MapContextMenu clears/pauses hover tooltips, hides OnboardingHintBanner, and clamps above bottom HUD", () => {
    const midPos = computeMapContextPosition(690, 515, 220, 440, 1920, 1080);
    assert.ok(
      midPos.top + 440 <= 1080 - 64,
      `expected MapContextMenu bottom (${midPos.top + 440}) <= ${1080 - 64}`,
    );
    const lowPos = computeMapContextPosition(690, 950, 220, 440, 1920, 1080);
    assert.ok(lowPos.top >= 12 && lowPos.top + 440 <= 1080 - 64);

    const appSrc = fs.readFileSync(path.join(SRC, "App.tsx"), "utf8");
    assert.ok(appSrc.includes('const mapContextOpen = session.activeOverlays.some((o) => o.id === "map_context");'));
    assert.ok(appSrc.includes("if (mapContextOpenRef.current) return;"));
    assert.ok(appSrc.includes("mapContextOpen={mapContextOpen}"));
    const mapCtxEffectStart = appSrc.indexOf("if (!mapContextOpen) return;");
    assert.ok(mapCtxEffectStart > 0);
    const mapCtxEffectBlock = appSrc.slice(mapCtxEffectStart, mapCtxEffectStart + 240);
    assert.ok(mapCtxEffectBlock.includes("pointerHitRef.current = { level: -1"));
    assert.ok(mapCtxEffectBlock.includes("tooltipChainRef.current.closeAll()"));

    const mountSrc = fs.readFileSync(path.join(SRC, "ui/overlays/HudOverlaysMount.tsx"), "utf8");
    assert.ok(mountSrc.includes('mapContextOpen || activeOverlays.some((o) => o.id === "map_context")'));
    assert.ok(mountSrc.includes("|| isMapContextOpen ||"));
  });

  it("RC18-8A-04 (P1, REGRESSION): Observer map hotkeys work when a <button> holds focus while Space/Enter remain guarded", () => {
    const hotkeysSrc = fs.readFileSync(path.join(SRC, "ui/hud/use_shell_hotkeys.ts"), "utf8");
    const obsBlockStart = hotkeysSrc.indexOf("const canToggleWatchlist =");
    const obsBlockEnd = hotkeysSrc.indexOf("resolveObserverMapHotkey(", obsBlockStart);
    assert.ok(obsBlockStart > 0 && obsBlockEnd > obsBlockStart);
    const obsGuard = hotkeysSrc.slice(obsBlockStart, obsBlockEnd);
    assert.equal(
      obsGuard.includes("isInteractiveActionTarget"),
      false,
      "Observer map hotkey guard must NOT block when a HUD/clock/menu <button> holds focus",
    );

    // Space and Enter must still respect !isInteractiveActionTarget(activeTarget) for native button activation.
    assert.ok(hotkeysSrc.includes('if (ev.key === " " && mapInteractiveFree && (s.observerMode || s.observerRunning) && !isInteractiveActionTarget(activeTarget))'));
    assert.ok(hotkeysSrc.includes('ev.key === "Enter" &&'));
    assert.ok(hotkeysSrc.includes("shouldSuppressHotkey(ev)"));

    // All 7 Observer map hotkeys map canonically.
    assert.deepEqual(resolveObserverMapHotkey("o", true), { type: "toggle_watchlist" });
    assert.deepEqual(resolveObserverMapHotkey("f", true), { type: "open_finder" });
    assert.deepEqual(resolveObserverMapHotkey("1", true), { type: "speed", speed: "1x" });
    assert.deepEqual(resolveObserverMapHotkey("2", true), { type: "speed", speed: "4x" });
    assert.deepEqual(resolveObserverMapHotkey("3", true), { type: "speed", speed: "10x" });
    assert.deepEqual(resolveObserverMapHotkey(".", true), { type: "step" });
    assert.deepEqual(resolveObserverMapHotkey("]", true), { type: "cycle_spotlight", reverse: false });
  });

  it("RC18-8A-05 (P1, VISUAL): .ttd-kit-bar-trough uses 2px total vertical chrome & min-height: 8px (>= 6px inner fill)", () => {
    const kitCss = fs.readFileSync(path.join(SRC, "theme/kit_ornaments.css"), "utf8");
    const troughMatch = /\.ttd-kit-bar-trough\s*\{([^}]*)\}/.exec(kitCss);
    assert.ok(troughMatch !== null, "expected .ttd-kit-bar-trough rule in kit_ornaments.css");
    const body = troughMatch[1] ?? "";
    assert.match(body, /border-width\s*:\s*1px\s*;/);
    assert.match(body, /border-image-width\s*:\s*2px\s*;/);
    assert.match(body, /padding\s*:\s*0\s*;/);
    assert.match(body, /min-height\s*:\s*8px\s*;/);
  });
});

describe("Wave 18 8A P2 UX/Visual Parity & Hard Guardrail Checks (RC18-8A-06..08)", () => {
  it("RC18-8A-06 (P2, UX): forwards pendingModal.payload to Event/Perk modals and restores [2] keycap on disabled choices", () => {
    const mountSrc = fs.readFileSync(path.join(SRC, "ui/overlays/HudOverlaysMount.tsx"), "utf8");
    const helpersSrc = fs.readFileSync(path.join(SRC, "ui/overlays/hud_overlays_helpers.ts"), "utf8");
    assert.ok(mountSrc.includes("pendingModal") || helpersSrc.includes('payload.kind === "perk_picker"'));
    assert.ok(mountSrc.includes('onOpenOverlay("event_modal", "", p)') || helpersSrc.includes("event_modal"));

    const perkSrc = fs.readFileSync(path.join(SRC, "ui/overlays/PerkPickerOverlay.tsx"), "utf8");
    assert.ok(perkSrc.includes("fallbackPayload === null"));

    const eventPayload: Extract<PendingModalPayload, { readonly kind: "event" }> = {
      kind: "event",
      event_id: "ev_test_1",
      title: "Mountain Crossing",
      body_markup: "A spirit vein hums ahead.",
      choices: [
        { choice_id: "c0", label: "Observe quietly", hint: "", disabled: false },
        { choice_id: "c1", label: "Force the seal", hint: "Requires 50 LT", disabled: true },
        { choice_id: "c2", label: "Withdraw", hint: "", disabled: false },
      ],
    };
    const html = renderToStaticMarkup(
      createElement(EventChoicesList, {
        payload: eventPayload,
        lang: "en",
        busy: false,
        onPickChoice: () => undefined,
        onClose: () => undefined,
      }),
    );
    assert.match(html, /data-testid="event-choice-keycap-1"[^>]*>1<\/span>/);
    assert.match(html, /data-testid="event-choice-keycap-2"[^>]*>2<\/span>/);
    assert.match(html, /data-testid="event-choice-keycap-3"[^>]*>3<\/span>/);
    assert.ok(html.includes("status_lock.png"), "disabled choice must still render lock icon beside label");
  });

  it("RC18-8A-07 (P2, VISUAL, IC-W18-M4-INT-02): Unicode-safe BreakdownTable, zero -0, full artifact icons, ItemCardView appraised_lt/Planted & Golden Core", () => {
    const bd: Breakdown = {
      label_key: "thiên mệnh",
      total: -3.21e-8,
      steps: [
        { label_key: "đạo_tâm", source_key: "tiền tệ", op: { kind: "add" }, value: -0.0001, pct: null, after: -0, clamped_side: null, bound_kind: null },
      ],
    };
    const bdHtml = renderToStaticMarkup(createElement(BreakdownTable, { breakdown: bd }));
    assert.ok(bdHtml.includes("Thiên Mệnh"), `expected proper Vietnamese title case, got: ${bdHtml}`);
    assert.equal(bdHtml.includes("ThiêN"), false, "ASCII \\b\\w must not uppercase letters after diacritics");
    assert.ok(bdHtml.includes("Đạo Tâm"));
    assert.equal(bdHtml.includes("-0"), false, `BreakdownTable must never render '-0': ${bdHtml}`);

    const iconChecks: ReadonlyArray<readonly [string, string, string]> = [
      ["Linh Không Giới", "storage", "/assets/icons/items/artifact_nhan.png"],
      ["Thanh Đồng Hương Lô", "artifact", "/assets/icons/items/artifact_huong_lo.png"],
      ["Alchemy Furnace", "artifact", "/assets/icons/items/artifact_huong_lo.png"],
      ["Tử Kim Hồ Lô", "artifact", "/assets/icons/items/artifact_ho_lo.png"],
      ["Huyền Thiết Thuẫn", "artifact", "/assets/icons/items/artifact_thuan.png"],
      ["Chiếu Yêu Kính", "artifact", "/assets/icons/items/artifact_kinh.png"],
      ["Cổ Cầm", "artifact", "/assets/icons/items/artifact_cam.png"],
      ["Rèn Búa", "artifact", "/assets/icons/items/artifact_bua_ren.png"],
      ["Lôi Trượng", "artifact", "/assets/icons/items/artifact_loi_truong.png"],
      ["Khai Sơn Phủ", "artifact", "/assets/icons/items/artifact_phu.png"],
      ["Battle Axe", "weapon", "/assets/icons/items/artifact_phu.png"],
      ["Huyền Thiết Giáp", "artifact", "/assets/icons/items/artifact_giap.png"],
      ["Huyền Thủy Đạo Bào", "artifact", "/assets/icons/items/artifact_dao_bao.png"],
    ];
    for (const [idOrName, kind, expected] of iconChecks) {
      const actual = resolveItemIcon(idOrName, kind);
      assert.equal(actual, expected, `resolveItemIcon(${idOrName}, ${kind}) -> ${actual}`);
      assert.ok(fs.existsSync(assetDiskPath(actual)), `Resolved icon missing on disk: ${actual}`);
    }

    const plantedHtml = renderToStaticMarkup(createElement(ItemCardView, { item: makeSampleItem(), lang: "en" }));
    assert.ok(plantedHtml.includes("245") && plantedHtml.includes("res_linh_thach.png"), "ItemCardView must fall back to appraised_lt when value_lt === 0");
    assert.ok(plantedHtml.includes('data-testid="item-badge-planted-herb_1"'));
    assert.ok(plantedHtml.includes("Planted"));

    const plantedVi = renderToStaticMarkup(createElement(ItemCardView, { item: makeSampleItem(), lang: "vi" }));
    assert.ok(plantedVi.includes("Đang trồng"));

    assert.equal(formatRealm(2, "en"), "Golden Core");
    const hudCult = formatCultivationHud(
      {
        person_id: "p1",
        name: "Test",
        age: 60,
        lifespan_max: 240,
        alive: true,
        realm_index: 2,
        realm_name: "Golden Core",
        stage: 0,
        level: 1,
        tu_vi: 10,
        stats: [{ key: "tu_vi_req", total: 100 }],
      } as never as CharacterView,
      [],
      "en",
    );
    assert.ok(hudCult.label.startsWith("Golden Core"), `expected Golden Core HUD label, got ${hudCult.label}`);
  });

  it("RC18-8A-08 (P2, UX): MusicPlayerWidget 240px title, TopHudBar Importing… stability & TitleNewGameModal card alignment", () => {
    const musicSrc = fs.readFileSync(path.join(SRC, "audio/MusicPlayerWidget.tsx"), "utf8");
    assert.ok(musicSrc.includes('maxWidth: "400px"'));
    assert.ok(musicSrc.includes('maxWidth: "240px"'));

    const topHudHtml = renderToStaticMarkup(
      createElement(TopHudBar, {
        transport: "wasm-worker",
        summary: null,
        player: null,
        realmSpecs: [],
        activeLens: "sect_realms",
        locale: "en",
        statusMessage: "",
        busy: true,
        canImport: true,
        devMode: false,
        outlinerOpen: false,
        ledgerOpen: false,
        onToggleOutliner: () => undefined,
        onToggleLedger: () => undefined,
        onCycleLens: () => undefined,
        onImportY200: () => undefined,
        onOpenSettings: () => undefined,
        onOpenGameMenu: () => undefined,
      }),
    );
    assert.ok(topHudHtml.includes("Importing…"), "busy import CTA must show Importing… instead of '...'");
    assert.equal(topHudHtml.includes(">...<"), false);
    assert.ok(topHudHtml.includes("min-width:140px"));

    const titleSrc = fs.readFileSync(path.join(SRC, "ui/overlays/TitleNewGameModal.tsx"), "utf8");
    const titleLandingSrc = fs.readFileSync(path.join(SRC, "ui/overlays/TitleLandingPage.tsx"), "utf8");
    assert.ok(titleLandingSrc.includes('gridTemplateColumns: "repeat(auto-fit, minmax(160px, 1fr))"'));
    assert.ok(titleLandingSrc.includes('gridTemplateColumns: "repeat(2, minmax(0, 1fr))"'));
    assert.ok(titleSrc.includes('justifyContent: "space-between"'));
  });

  it("enforces LOC <= 600, strict LF, zero raw colors outside theme/**, zero as any & zero three imports in all 21 8A prod files", () => {
    const prodFiles = [
      "App.tsx",
      "audio/MusicPlayerWidget.tsx",
      "theme/kit_ornaments.css",
      "ui/hud/use_shell_hotkeys.ts",
      "ui/hud/TopHudBar.tsx",
      "ui/hud/ObserverHudSuite.tsx",
      "ui/hud/hud_format.ts",
      "ui/overlays/GameMenuOverlay.tsx",
      "ui/overlays/ObserverJournalOverlay.tsx",
      "ui/overlays/HudOverlaysMount.tsx",
      "ui/overlays/hud_overlays_observer.tsx",
      "ui/overlays/EventDialogueModal.tsx",
      "ui/overlays/EventModalSections.tsx",
      "ui/overlays/PerkPickerOverlay.tsx",
      "ui/overlays/TitleNewGameModal.tsx",
      "ui/overlays/map_context_actions.ts",
      "ui/settings/SettingsModal.tsx",
      "ui/tooltip/BreakdownTable.tsx",
      "ui/components/asset_resolvers.ts",
      "ui/components/ItemCardView.tsx",
      "ui/components/panel_styles.ts",
    ];
    for (const rel of prodFiles) {
      const full = path.join(SRC, rel);
      const buf = fs.readFileSync(full);
      assert.equal(buf.includes(13), false, `${rel} must be strict LF (0 CR bytes)`);
      const text = buf.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC cap (${loc} LOC)`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      if (rel.startsWith("ui/")) {
        assert.equal(/from\s+["']three["']/.test(text), false, `${rel} must not import 'three'`);
      }
      if (!rel.startsWith("theme/")) {
        const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must not contain raw #hex`);
        assert.equal(/\brgba?\s*\(/.test(codeOnly), false, `${rel} must not contain raw rgb()/rgba()`);
        assert.equal(/\bhsla?\s*\(/.test(codeOnly), false, `${rel} must not contain raw hsl()/hsla()`);
      }
    }
  });
});
