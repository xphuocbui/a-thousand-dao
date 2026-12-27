/**
 * Wave 21 Stage S1 (`w21-01-theme-motion`) Global Theme, Motion, Tactile States,
 * Focus Rings, Scrollbars, Sliders, HUD Chrome & Shell Modal Inert Regression Suite.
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

const { RosewoodModalFrame } = await import("../src/ui/components/RosewoodModalFrame.js");

function readSrc(rel: string): string {
  return fs.readFileSync(path.join(SRC, rel), "utf8");
}

describe("Wave 21 w21-01-theme-motion contracts", () => {
  it("W21-01-01: defines v1 ui_motion.gd tokens, @keyframes, host hooks & reduced-motion collapse", () => {
    const rosewood = readSrc("theme/rosewood.css");
    const kit = readSrc("theme/kit_ornaments.css");
    const clone = readSrc("theme/panel_v1_clone.css");
    const hosts = readSrc("ui/shell/ShellWindowHosts.tsx");

    for (const token of [
      "--ttd-ease-out: cubic-bezier(0.23, 1, 0.32, 1);",
      "--ttd-dur-enter: 140ms;",
      "--ttd-dur-exit: 100ms;",
      "--ttd-dur-press: 100ms;",
      "--ttd-dur-popover: 150ms;",
      "--ttd-press-scale: 0.97;",
      "--ttd-settle-px: 8px;",
    ]) {
      assert.ok(rosewood.includes(token), `rosewood.css missing motion token ${token}`);
    }

    for (const kf of [
      "@keyframes ttd-drawer-enter",
      "@keyframes ttd-fullscreen-enter",
      "@keyframes ttd-modal-enter",
      "@keyframes ttd-scrim-fade",
      "@keyframes ttd-popover-enter",
    ]) {
      assert.ok(rosewood.includes(kf), `rosewood.css missing ${kf}`);
    }

    assert.ok(rosewood.includes("@media (prefers-reduced-motion: reduce)"));
    assert.ok(rosewood.includes('[data-reduced-motion="true"]'));
    assert.ok(rosewood.includes("animation-name: none !important;"));
    assert.ok(rosewood.includes("--ttd-dur-enter: 0ms;"));
    assert.ok(rosewood.includes("--ttd-press-scale: 1;"));

    assert.ok(hosts.includes("ttd-drawer-enter"), "ShellWindowHosts drawer must animate enter");
    assert.ok(hosts.includes("ttd-fullscreen-enter"), "ShellWindowHosts fullscreen must animate enter");
    assert.ok(clone.includes("animation: ttd-scrim-fade"), ".ttd-modal-backdrop must animate scrim fade");
    assert.ok(clone.includes("animation: ttd-drawer-enter"), ".ttd-places-dock must animate enter");
    assert.ok(kit.includes("animation: ttd-popover-enter"), ".ttd-kit-tooltip-card must animate enter");
  });

  it("W21-01-02/03/04: covers transition, :active, :focus-visible & :disabled across all shared chrome classes", () => {
    const allCss = [
      readSrc("theme/kit_ornaments.css"),
      readSrc("theme/rosewood_kit.css"),
      readSrc("theme/panel_v1_clone.css"),
      readSrc("ui/hud/hud_chrome.css"),
    ].join("\n");

    const interactiveClasses = [
      ".ttd-btn",
      ".ttd-btn-commit",
      ".ttd-v1-tab",
      ".ttd-tab",
      ".ttd-wood-btn",
      ".ttd-v1-footer-btn",
      ".ttd-btn-gold",
      ".ttd-v1-tile",
      ".ttd-works-wing-tab",
      ".ttd-chrome-btn",
      ".ttd-topbar-vital",
      ".ttd-topbar-icon-btn",
      ".ttd-rail-btn-full",
      ".ttd-rail-more-micro",
      ".ttd-end-turn-btn",
      ".ttd-map-pill",
      ".ttd-first-steps-item",
    ];

    for (const cls of interactiveClasses) {
      const esc = cls.replace(".", "\\.");
      assert.match(allCss, new RegExp(`${esc}:active`), `missing :active rule for ${cls}`);
      assert.match(allCss, new RegExp(`${esc}:focus-visible`), `missing :focus-visible rule for ${cls}`);
    }
    assert.match(allCss, /select:focus-visible/, "missing select:focus-visible dual focus ring");
    assert.match(allCss, /\.ttd-portrait-dock:focus-visible/, "missing .ttd-portrait-dock:focus-visible");

    const disabledRequired = [
      ".ttd-btn",
      ".ttd-v1-footer-btn",
      ".ttd-v1-tab",
      ".ttd-tab",
      ".ttd-v1-tile",
      ".ttd-topbar-icon-btn",
      ".ttd-rail-btn-full",
      ".ttd-rail-more-micro",
      ".ttd-map-pill",
    ];
    for (const cls of disabledRequired) {
      const esc = cls.replace(".", "\\.");
      assert.match(allCss, new RegExp(`${esc}:disabled`), `missing :disabled rule for ${cls}`);
    }

    // Default .ttd-btn:disabled is dark lacquer; parchment cream is strictly scoped.
    const kit = readSrc("theme/kit_ornaments.css");
    const defaultDisabled = /\.ttd-btn:disabled\s*\{([^}]*)\}/.exec(kit);
    assert.ok(defaultDisabled !== null, "expected standalone .ttd-btn:disabled rule");
    assert.ok((defaultDisabled[1] ?? "").includes("var(--ttd-lacquer-deep)"));
    assert.ok((defaultDisabled[1] ?? "").includes("opacity: 0.62"));
    assert.equal((defaultDisabled[1] ?? "").includes("#d6c59e"), false, "dark default must not use cream #d6c59e");

    const parchmentDisabled =
      /\.ttd-parchment-window\s+\.ttd-btn:disabled,\s*\.ttd-parchment-disabled\s*\{([^}]*)\}/.exec(kit);
    assert.ok(parchmentDisabled !== null, "expected scoped parchment disabled rule");
    assert.ok((parchmentDisabled[1] ?? "").includes("#d6c59e"));
  });

  it("W21-01-05/06/07: fixes header ribbon bevel, range --range-pct, scrollbars, tooltip-link padding & .ttd-input width", () => {
    const rosewood = readSrc("theme/rosewood.css");
    const kit = readSrc("theme/kit_ornaments.css");
    const chrome = readSrc("theme/rosewood_kit.css");

    // Header ribbon cascade fix
    assert.ok(chrome.includes(".ttd-window-header:not(.ttd-kit-header-ribbon)"));
    assert.match(
      chrome,
      /\.ttd-window-header\.ttd-kit-header-ribbon\s*\{[^}]*border-width:\s*6px 22px;[^}]*background-color:\s*transparent;[^}]*background-image:\s*none;/s,
    );

    // Localized RosewoodModalFrame Close aria-label + enter class
    const enModal = renderToStaticMarkup(
      createElement(RosewoodModalFrame, {
        width: 500,
        title: "Menu",
        locale: "en",
        testId: "m-en",
        onClose: () => undefined,
        children: "ok",
      }),
    );
    const viModal = renderToStaticMarkup(
      createElement(RosewoodModalFrame, {
        width: 500,
        title: "Thực đơn",
        locale: "vi",
        testId: "m-vi",
        onClose: () => undefined,
        children: "ok",
      }),
    );
    const zhModal = renderToStaticMarkup(
      createElement(RosewoodModalFrame, {
        width: 500,
        title: "菜单",
        locale: "zh_CN",
        testId: "m-zh",
        onClose: () => undefined,
        children: "ok",
      }),
    );
    assert.ok(enModal.includes('aria-label="Close"') && enModal.includes("ttd-modal-enter"));
    assert.ok(viModal.includes('aria-label="Đóng"'));
    assert.ok(zhModal.includes('aria-label="关闭"'));

    // Dynamic range slider progress fill & cross-browser scrollbars
    assert.ok(chrome.includes("var(--range-pct, 0%)"));
    assert.ok(chrome.includes("::-moz-range-progress"));
    assert.ok(rosewood.includes("scrollbar-width: thin;"));
    assert.ok(rosewood.includes(".ttd-parchment-window *::-webkit-scrollbar-thumb"));
    assert.ok(rosewood.includes('[data-variant="dark"] *::-webkit-scrollbar-thumb'));

    // Tooltip link padding: 0
    const tipLinkMatch = /\.ttd-tooltip-link\s*\{([^}]*)\}/.exec(kit);
    assert.ok(tipLinkMatch !== null);
    assert.match(tipLinkMatch[1] ?? "", /\bpadding:\s*0;/);

    // Part 2 addition: .ttd-input width: 100%; box-sizing: border-box;
    const inputWidthMatch = /\.ttd-input\s*\{([^}]*)\}/.exec(kit);
    assert.ok(inputWidthMatch !== null, "expected standalone .ttd-input width rule");
    assert.ok((inputWidthMatch[1] ?? "").includes("width: 100%;"));
    assert.ok((inputWidthMatch[1] ?? "").includes("box-sizing: border-box;"));
  });

  it("W21-01-08/09 & Part 2 inert: fixes HUD chrome rough edges, dev-strip offset, newsUnreadCount & modal inert", () => {
    const rosewood = readSrc("theme/rosewood.css");
    const hud = readSrc("ui/hud/hud_chrome.css");
    const hosts = readSrc("ui/shell/ShellWindowHosts.tsx");

    // Cartouche vertical centering, 32x32 micro buttons, wider portrait plaque, min-height at 150% scale
    assert.match(hud, /\.ttd-topbar-cartouche\s*\{[^}]*padding:\s*0 22px;/);
    assert.match(hud, /\.ttd-topbar-micro-btn\s*\{[^}]*width:\s*32px;\s*height:\s*32px;/);
    assert.match(hud, /\.ttd-portrait-plaque\s*\{[^}]*min-width:\s*76px;[^}]*max-width:\s*144px;/);
    assert.match(hud, /\.ttd-rail-more-micro\s*\{[^}]*min-height:\s*18px;/);
    assert.match(hud, /\.ttd-outliner-pin-input\s*\{[^}]*min-height:\s*20px;/);

    // Dev strip offset unified (no duplicate --ttd-window-top: 116px)
    assert.ok(rosewood.includes("--ttd-dev-strip-offset: 0px;"));
    assert.ok(rosewood.includes("--ttd-dev-strip-offset: 32px;"));
    assert.equal(rosewood.includes("--ttd-window-top: 116px;"), false, "dormant double-offset must be removed");
    assert.ok(hosts.includes("var(--ttd-dev-strip-offset, 0px)"));

    // newsUnreadCount forwarding & modal inert support
    assert.ok(hosts.includes("readonly newsUnreadCount?: number;"));
    assert.ok(hosts.includes("newsUnreadCount={newsUnreadCount}"));
    assert.ok(hosts.includes("el.inert = activeFull !== null || hasBlockingModal;"));
    assert.ok(hosts.includes("drawerHostRef.current.inert = hasBlockingModal;"));
    assert.ok(hosts.includes('"god_mode"') && hosts.includes('"map_context"'));
  });

  it("enforces <= 600 LOC, strict LF, 0 as any, and 0 raw hex/rgb/hsl outside src/theme/**", () => {
    const files = [
      "theme/rosewood.css",
      "theme/kit_ornaments.css",
      "theme/rosewood_kit.css",
      "theme/panel_v1_clone.css",
      "ui/hud/hud_chrome.css",
      "ui/shell/ShellWindowHosts.tsx",
      "ui/shell/WindowHostFooterContext.tsx",
      "ui/components/RosewoodModalFrame.tsx",
      "ui/components/CapsuleSwitch.tsx",
    ];
    for (const rel of files) {
      const buf = fs.readFileSync(path.join(SRC, rel));
      assert.equal(buf.includes(13), false, `${rel} must be strict LF (0 CR bytes)`);
      const text = buf.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeds 600 LOC (${loc})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain 'as any'`);
      if (!rel.startsWith("theme/")) {
        const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must not contain raw #hex`);
        assert.equal(/\b(?:rgba?|hsla?)\s*\(/.test(codeOnly), false, `${rel} must not contain raw rgb/hsl`);
      }
    }
  });
});
