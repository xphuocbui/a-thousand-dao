/**
 * T-114 (`RC24-053`): v1 `UiScale` parity (`src/ui/hud/ui_scale.gd`), live resize, and scalable overlay controls.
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

const STORAGE_KEY = "ttd:settings:v1";

/** A fake browser window installed BEFORE the module loads, so its first-paint hook runs as in the app. */
const props = new Map<string, string>();
const store = new Map<string, string>([[STORAGE_KEY, JSON.stringify({ ui_scale: 125 })]]);
const win = Object.assign(new EventTarget(), { innerWidth: 2560, innerHeight: 1440 });
Object.assign(globalThis, {
  window: win,
  document: { documentElement: { style: { setProperty: (k: string, v: string) => { props.set(k, v); } } } },
  localStorage: { getItem: (k: string) => store.get(k) ?? null, setItem: (k: string, v: string) => { store.set(k, v); } },
});

const {
  applyDisplayPrefsToDocument, autoUiScaleFactor, getCachedPersistedSettings, maxUiScalePct, resolveUiScaleFactor,
} = await import("../src/ui/settings/settings_helpers.js");
const scaleAtFirstPaint = props.get("--ttd-ui-scale");

const applied = (): string | undefined => props.get("--ttd-ui-scale");
const resize = (w: number, h: number): void => {
  win.innerWidth = w;
  win.innerHeight = h;
  win.dispatchEvent(new Event("resize"));
};
const read = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

describe("T-114 UiScale matches v1 ui_scale.gd", () => {
  it("grows only above 1080p, by the tighter axis", () => {
    assert.equal(autoUiScaleFactor(1280, 720), 1);
    assert.equal(autoUiScaleFactor(1920, 1080), 1);
    assert.equal(autoUiScaleFactor(3840, 2160), 2);
    assert.equal(autoUiScaleFactor(3440, 1440), 1440 / 1080, "ultrawide must not inflate text");
    assert.equal(autoUiScaleFactor(1080, 1920), 1, "a tall window must not inflate text");
  });

  it("caps the setting so the layout area never drops below 1280x720", () => {
    assert.equal(maxUiScalePct(1280, 720), 100);
    assert.equal(maxUiScalePct(1600, 900), 125);
    assert.equal(maxUiScalePct(1920, 1080), 150);
    assert.equal(maxUiScalePct(2560, 1440), 150, "an exact cap must not round to 149");
    assert.equal(maxUiScalePct(800, 450), 75);
    for (let w = 1280; w <= 4000; w += 37) {
      for (let h = 720; h <= 2300; h += 41) {
        const f = resolveUiScaleFactor(150, w, h);
        assert.ok(w / f >= 1280 - 0.5 && h / f >= 720 - 0.5, `${w}x${h} @ ${f} leaves ${w / f}x${h / f}`);
        assert.ok(resolveUiScaleFactor(100, w, h) >= 1, `${w}x${h} must never shrink text at 100%`);
      }
    }
  });

  it("combines the setting, the cap and the automatic factor", () => {
    assert.equal(resolveUiScaleFactor(150, 1280, 720), 1);
    assert.equal(resolveUiScaleFactor(75, 1280, 720), 0.75);
    assert.equal(resolveUiScaleFactor(125, 1920, 1080), 1.25);
    assert.equal(resolveUiScaleFactor(100, 2560, 1440), 1.3333);
    assert.equal(resolveUiScaleFactor(150, 3840, 2160), 3);
  });
});

describe("T-114 unusable viewports", () => {
  it("falls back to the 1080p base instead of writing NaN, zero or Infinity", () => {
    for (const [w, h] of [[Number.NaN, 1080], [1920, Number.NaN], [Number.POSITIVE_INFINITY, 1440], [0, 0], [-1280, 720], [2560, 0]] as const) {
      assert.equal(autoUiScaleFactor(w, h), 1, `auto ${w}x${h}`);
      assert.equal(maxUiScalePct(w, h), 150, `cap ${w}x${h}`);
      assert.equal(resolveUiScaleFactor(125, w, h), 1.25, `applied ${w}x${h}`);
    }
    assert.equal(resolveUiScaleFactor(Number.NaN, 1920, 1080), 1);
  });
});

describe("T-114 live application", () => {
  it("scales at first paint, follows resizes, and never rewrites the saved preference", () => {
    assert.equal(scaleAtFirstPaint, "1.6667", "saved 125% must apply at 1440p before any session connects");
    resize(1280, 720);
    assert.equal(applied(), "1");
    applyDisplayPrefsToDocument({ window_mode: "borderless" });
    assert.equal(applied(), "1", "a display-mode change must not touch the scale");
    resize(1920, 1080);
    assert.equal(applied(), "1.25", "the saved 125% returns once the window has room");
    applyDisplayPrefsToDocument({ ui_scale: 90 });
    assert.equal(applied(), "0.9");
    assert.equal(getCachedPersistedSettings().ui_scale, 125);
  });
});

describe("T-114 scalable controls", () => {
  it("keeps micro-font and clipped-height literals out of the overlays this task owns", () => {
    for (const rel of [
      "ui/overlays/CustomBirthBuilder.tsx", "ui/overlays/MapContextMenu.tsx", "ui/overlays/EventModalSections.tsx",
      "ui/overlays/god_mode_rules_panel.tsx", "ui/overlays/god_mode_sculpt_tab.tsx", "ui/overlays/god_mode_world_forge_tab.tsx",
      "ui/settings/SettingsModal.tsx", "ui/settings/SettingsDisplaySection.tsx",
    ]) {
      const src = read(rel);
      assert.doesNotMatch(src, /fontSize:\s*(?:\d|["']\d)/, `${rel} must size text with --ttd-text-*`);
      assert.doesNotMatch(src, /\bheight:\s*2[0-5]\b/, `${rel} must not fix a text control's height in px`);
    }
  });

  it("sizes the HUD badges, chips and drama filter with the scale", () => {
    const hud = (file: string): string => read(`ui/hud/${file}`);
    assert.match(hud("observer_watchlist_tabs.tsx"), /data-testid="select-dramas-family"\s+style=\{\{ minHeight: "var\(--ttd-control-h-compact\)"/);
    for (const file of ["SeasonPauseBanner.tsx", "MapLensPopover.tsx", "MapActionBubbles.tsx"]) {
      assert.doesNotMatch(hud(file), /fontSize:\s*(?:\d|["']\d)/, `${file} must size text with --ttd-text-*`);
    }
    assert.match(hud("MapActionBubbles.tsx"), /COUNT_BADGE_STYLE: CSSProperties = \{[^}]*minHeight: 16/);
    assert.match(hud("AlertRow.tsx"), /OVERFLOW_CHIP_STYLE: CSSProperties = \{[^}]*minHeight: 32/);
  });

  it("puts the cap note above the UI scale row and drops the resize listener on hot reload", () => {
    const modal = read("ui/settings/SettingsModal.tsx");
    assert.ok(modal.indexOf("<SettingsUiScaleCapNote") < modal.indexOf("<SettingsAccessDisplaySection"));
    assert.match(read("ui/settings/settings_helpers.ts"), /import\.meta\.hot\?\.dispose\(\(\) => window\.removeEventListener\("resize", syncUiScaleToViewport\)\)/);
  });

  it("loads the overlay scale rules with the theme", () => {
    const theme = read("theme/rosewood.css");
    assert.ok(theme.includes('@import "../ui/overlays/overlay_scale.css";'));
    assert.ok(theme.includes("--ttd-control-h: max(26px, calc(26px * var(--ttd-ui-scale, 1)));"));
    const css = read("ui/overlays/overlay_scale.css");
    assert.match(css, /\[data-testid="settings-modal"\] select \{[^}]*height: auto !important;[^}]*min-height: var\(--ttd-control-h\)/);
    assert.match(css, /\.ttd-wood-btn > span \{\s*font-size: var\(--ttd-text-xs\) !important/);
  });
});
