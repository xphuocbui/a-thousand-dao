/**
 * Wave 20 Stage S0 (`vc-01-theme-shell`) Shared Contract Regression Suite.
 *
 * Verifies all locked Stage S0->S1 interface contracts (`IC-W20-01`..`IC-W20-05`, `IC-W20-08`):
 * - Matte parchment calibration, v1 palette tokens, 9-slice margins, and cross-lane tokens
 * - `<RosewoodModalFrame>`, `<CapsuleSwitch>`, `<FullScreenParchmentShell>`, `<IllustratedFrame>`, `<ItemCardView>`
 * - `WindowHostFooterContext` portals, dynamic titles, Province WorksWing store
 * - `ShellWindowHosts` custom/flex/no-header sets & `ui_windows_config` exact v1 widths
 * - `webgl_host` `MAX_PIXEL_RATIO = 2.0` and `MAX_FRAMEBUFFER_PIXELS = 4_665_600`
 * - Strict `<= 600` LOC, LF (`0` CR), `0` `as any`, `0` raw `#hex` outside `theme/**`, `0` `three` in `ui/**`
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
    if (url.endsWith("/ui/shell/window_registry.ts")) {
      return {
        format: "module",
        source: "export const windowRegistry = { getLoaded: () => null, loadByKind: async () => null };",
        shortCircuit: true,
      };
    }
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

const { CapsuleSwitch } = await import("../src/ui/components/CapsuleSwitch.js");
const { RosewoodModalFrame } = await import("../src/ui/components/RosewoodModalFrame.js");
const {
  FULL_SCREEN_COLUMN_WIDTHS,
  FullScreenParchmentShell,
  resolveFullScreenColumnWidth,
} = await import("../src/ui/components/FullScreenParchmentShell.js");
const { IllustratedFrame } = await import("../src/ui/components/IllustratedFrame.js");
const {
  CUSTOM_FRAME_KINDS,
  FLEX_FILL_KINDS,
  NO_FULLSCREEN_HEADER_KINDS,
  resolveFullScreenTitle,
} = await import("../src/ui/shell/shell_host_helpers.js");
const {
  getProvinceWorksWingOpen,
  getWindowDynamicTitle,
  setProvinceWorksWingOpen,
  setWindowDynamicTitle,
} = await import("../src/ui/shell/WindowHostFooterContext.js");
const {
  computePanelDrawerWidthPx,
  computeRightClearancePx,
} = await import("../src/ui/shell/ui_windows_config.js");
const {
  LOW_VRAM_FRAMEBUFFER_PIXELS,
  MAX_FRAMEBUFFER_PIXELS,
  MAX_PIXEL_RATIO,
  pickPixelRatio,
} = await import("../src/render/webgl_host.js");

describe("Wave 20 vc-01-theme-shell contracts (IC-W20-01..05, IC-W20-08)", () => {
  it("IC-W20-01: restores matte parchment palette, exact 9-slice margins, and all cross-lane tokens", () => {
    const rosewood = fs.readFileSync(path.join(SRC, "theme/rosewood.css"), "utf8");
    const kit = fs.readFileSync(path.join(SRC, "theme/kit_ornaments.css"), "utf8");
    const clone = fs.readFileSync(path.join(SRC, "theme/panel_v1_clone.css"), "utf8");
    const chrome = fs.readFileSync(path.join(SRC, "theme/rosewood_kit.css"), "utf8");

    assert.ok(rosewood.includes('@import "./panel_v1_clone.css";'));
    assert.equal(rosewood.includes("rgba(245, 236, 215, 0.34)"), false, "cream whitewash veil must be removed");
    assert.ok(rosewood.includes("--ttd-parchment-base: #d9c9a3;"));
    assert.ok(rosewood.includes("--ttd-parchment-card: #e3d4ae;"));
    assert.ok(rosewood.includes("--ttd-row-paper: #e5d7b4;"));
    assert.ok(rosewood.includes("--ttd-row-paper-sel: #efe2be;"));
    assert.ok(rosewood.includes("--ttd-backdrop: rgba(10, 5, 3, 0.60);"));
    assert.ok(rosewood.includes("--ttd-topbar-bottom: 72px;"));
    assert.ok(rosewood.includes("--ttd-window-top: 84px;"));
    assert.ok(rosewood.includes("--ttd-rail-width: 222px;"));
    assert.ok(rosewood.includes("background-size: 512px 512px;"));
    assert.ok(rosewood.includes("font-variant-numeric: tabular-nums;"));

    assert.ok(kit.includes("border-image-slice: 28 95 7 94 fill;"));
    assert.ok(kit.includes("border-image-width: 28px 95px 7px 94px;"));
    assert.ok(kit.includes("border-image-slice: 55 189 14 188 fill;"));
    assert.ok(kit.includes(".ttd-kit-frame-board-fill"));
    assert.ok(kit.includes("border-image-slice: 6 22 6 22 fill;"));
    assert.ok(kit.includes("plaque_wood_1x.png") && kit.includes("plaque_cinnabar_1x.png"));
    assert.ok(kit.includes(".ttd-parchment-disabled") && kit.includes("#d6c59e"));
    assert.ok(kit.includes(".ttd-switch-capsule") && kit.includes(".ttd-filigree-rule"));
    assert.equal(chrome.includes("background-size: 100% 100%"), false, "no stretched 100% 100% plaques");

    for (const token of [
      "--ttd-cult-gold:",
      "--ttd-dao-minimap-bg:",
      "--ttd-fight-bay-bg:",
      "--ttd-odds-high-bg:",
      "--ttd-el-kim-gauge: #4e5a68;",
      "--ttd-rarity-wood-5:",
      "--ttd-realm-ring-4:",
      "--ttd-codex-known-bg: #1b4332;",
      "--ttd-rank-1-border: #c89b3c;",
      ".ttd-v1-tab-active",
      ".ttd-btn-gold",
      ".ttd-v1-tile",
      ".ttd-places-dock",
      ".ttd-works-wing-tab",
    ]) {
      assert.ok(clone.includes(token), `panel_v1_clone.css missing ${token}`);
    }
  });

  it("IC-W20-02/03: renders RosewoodModalFrame, CapsuleSwitch, FullScreenParchmentShell & 4-corner IllustratedFrame", () => {
    const swHtml = renderToStaticMarkup(
      createElement(CapsuleSwitch, { checked: true, onChange: () => undefined, label: "Audio", testId: "sw-audio" }),
    );
    assert.ok(swHtml.includes('role="switch"') && swHtml.includes('aria-checked="true"') && !swHtml.includes("<input"));

    const modalHtml = renderToStaticMarkup(
      createElement(RosewoodModalFrame, {
        width: 520,
        title: "Game Menu",
        testId: "test-modal",
        sceneSlot: createElement("div", null, "Banner"),
        footer: createElement("span", null, "Seed"),
        onClose: () => undefined,
        children: createElement("p", null, "Body"),
      }),
    );
    assert.ok(modalHtml.includes("ttd-kit-frame-window"));
    assert.ok(modalHtml.includes("ttd-kit-corner-tl") && modalHtml.includes("ttd-kit-corner-br"));
    assert.ok(modalHtml.includes("ttd-filigree-rule"));

    assert.equal(FULL_SCREEN_COLUMN_WIDTHS["abode"], 1440);
    assert.equal(FULL_SCREEN_COLUMN_WIDTHS["tribulation"], 1360);
    assert.equal(FULL_SCREEN_COLUMN_WIDTHS["auction"], 1200);
    assert.equal(resolveFullScreenColumnWidth("unknown"), 900);
    const fsHtml = renderToStaticMarkup(
      createElement(FullScreenParchmentShell, { kind: "auction", children: createElement("div", null, "Hall") }),
    );
    assert.ok(fsHtml.includes("ttd-fullscreen-parchment-backdrop"));
    assert.ok(fsHtml.includes('data-column-width="1200"'));

    const frameHtml = renderToStaticMarkup(
      createElement(IllustratedFrame, { title: "Alchemy", bannerId: "event_alchemy", children: "Ok" }),
    );
    assert.ok(frameHtml.includes("ttd-kit-corner-bl") && frameHtml.includes("ttd-kit-corner-br"));
    assert.ok(frameHtml.includes("aspect-ratio:960 / 260"));
  });

  it("IC-W20-04/05/08: verifies host sets, dynamic titles, WorksWing, v1 widths, and WebGL DPR budget", () => {
    assert.equal(CUSTOM_FRAME_KINDS.has("world_legends"), true);
    assert.equal(FLEX_FILL_KINDS.has("inventory") && FLEX_FILL_KINDS.has("wiki"), true);
    assert.equal(NO_FULLSCREEN_HEADER_KINDS.has("fight") && NO_FULLSCREEN_HEADER_KINDS.has("dao_do"), true);
    assert.equal(resolveFullScreenTitle("beasts", "en"), "Companions — Spirit Beasts & Spirit Insects");
    assert.equal(resolveFullScreenTitle("economy", "en"), "World Economy · Trade Goods");

    setWindowDynamicTitle("market", "Market — Jade Spire");
    assert.equal(getWindowDynamicTitle("market"), "Market — Jade Spire");
    setWindowDynamicTitle("market", null);
    assert.equal(getWindowDynamicTitle("market"), null);

    setProvinceWorksWingOpen(true);
    assert.equal(getProvinceWorksWingOpen(), true);
    setProvinceWorksWingOpen(false);
    assert.equal(getProvinceWorksWingOpen(), false);

    assert.equal(computeRightClearancePx(1920), 260);
    assert.equal(computeRightClearancePx(1280), 132);
    assert.equal(computePanelDrawerWidthPx(1920, "inventory"), 980);
    assert.equal(computePanelDrawerWidthPx(1920, "economy"), 880);
    assert.equal(computePanelDrawerWidthPx(1920, "world_legends"), 1190);
    assert.equal(computePanelDrawerWidthPx(1920, "character_finder"), 1344);
    assert.equal(computePanelDrawerWidthPx(1400, "character_finder", { godModeOpen: true }), 540);
    assert.equal(computePanelDrawerWidthPx(1920, "provinces"), 462);
    assert.equal(computePanelDrawerWidthPx(1920, "provinces", { provinceWorksWingOpen: true }), 832);
    assert.equal(computePanelDrawerWidthPx(1920, "places"), 616);

    assert.equal(MAX_PIXEL_RATIO, 2.0);
    assert.equal(MAX_FRAMEBUFFER_PIXELS, 4_665_600);
    assert.equal(LOW_VRAM_FRAMEBUFFER_PIXELS, 2_600_000);
    assert.equal(pickPixelRatio(1920, 1080, 1.5), 1.5);
    assert.ok(pickPixelRatio(2560, 1440, 1.5) >= 1.12);
  });

  it("enforces <= 600 LOC, strict LF, 0 as any, 0 raw #hex outside theme/**, 0 three in ui/**", () => {
    const prodFiles = [
      "theme/rosewood.css",
      "theme/kit_ornaments.css",
      "theme/rosewood_kit.css",
      "theme/panel_v1_clone.css",
      "ui/components/RosewoodModalFrame.tsx",
      "ui/components/FullScreenParchmentShell.tsx",
      "ui/components/CapsuleSwitch.tsx",
      "ui/components/IllustratedFrame.tsx",
      "ui/components/ItemCardView.tsx",
      "ui/components/panel_styles.ts",
      "ui/shell/ShellWindowHosts.tsx",
      "ui/shell/shell_host_helpers.ts",
      "ui/shell/WindowHostFooterContext.tsx",
      "ui/shell/ui_windows_config.ts",
      "render/webgl_host.ts",
    ];
    for (const rel of prodFiles) {
      const buf = fs.readFileSync(path.join(SRC, rel));
      assert.equal(buf.includes(13), false, `${rel} must be strict LF`);
      const text = buf.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC (${loc})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      if (rel.startsWith("ui/")) {
        assert.equal(/from\s+["']three["']/.test(text), false, `${rel} must not import 'three'`);
        const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must not contain raw #hex`);
      }
    }
  });
});
