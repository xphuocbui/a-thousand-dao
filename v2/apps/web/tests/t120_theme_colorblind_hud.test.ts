/**
 * T-120 Regression Suite:
 * 1. Rosewood HiDPI `.ttd-btn-active` fix (zero 2x plaque clobber, crisp borders, >= 4.5:1 contrast)
 * 2. 12 HUD class deduplication (`hud_chrome.css` canonical SSOT, preserving CL-04 & T-114)
 * 3. Okabe-Ito colorblind CSS tokens (complete semantic coverage + WCAG AA >= 4.5:1)
 * 4. O(1) reactive `useDocumentColorblind()` singleton MutationObserver store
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
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) return nextResolve(pathToFileURL(candidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const out = ts.transpileModule(fs.readFileSync(filePath, "utf8"), {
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

const { installFakeDom, mountTree, settle, until } = await import("./helpers/fake_dom.js");
const { isDocumentColorblind, useDocumentColorblind } = await import(
  "../src/ui/components/asset_resolvers.js"
);
const { subscribeDocumentColorblind } = await import("../src/ui/components/colorblind_store.js");

function contrastRatio(hexA: string, hexB: string): number {
  const lum = (hex: string): number => {
    const clean = hex.replace(/^#/, "");
    const channels = [0, 2, 4].map((offset) => {
      const v = Number.parseInt(clean.slice(offset, offset + 2), 16) / 255;
      return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
    });
    return 0.2126 * channels[0]! + 0.7152 * channels[1]! + 0.0722 * channels[2]!;
  };
  const [hi, lo] = [lum(hexA), lum(hexB)].sort((a, b) => b - a);
  return (hi! + 0.05) / (lo! + 0.05);
}

function stripCssComments(css: string): string {
  return css.replace(/\/\*[\s\S]*?\*\//g, "");
}

function extractCssClassNames(css: string): Set<string> {
  const out = new Set<string>();
  const clean = stripCssComments(css);
  for (const match of clean.matchAll(/([^{}@]+)\{/g)) {
    const selector = match[1] ?? "";
    for (const cls of selector.matchAll(/\.ttd-[a-z0-9_-]+/g)) {
      out.add(cls[0]!);
    }
  }
  return out;
}

function extractTokenMap(block: string): Map<string, string> {
  const map = new Map<string, string>();
  for (const m of block.matchAll(/(--ttd-[a-z0-9-]+)\s*:\s*([^;]+);/g)) {
    map.set(m[1]!, m[2]!.trim());
  }
  return map;
}

function extractColorblindBlock(css: string): string {
  const m =
    /html\[data-colorblind="true"\][^{]*\{([\s\S]*?)\}/.exec(stripCssComments(css));
  assert.ok(m !== null, "expected html[data-colorblind=\"true\"] rule block");
  return m[1] ?? "";
}

describe("T-120 (1) — Rosewood HiDPI .ttd-btn-active hardening", () => {
  it("excludes active and disabled buttons from HiDPI 2x plaque border-image overrides", () => {
    const kit = stripCssComments(readSrc("theme/kit_ornaments.css"));
    const rosewood = stripCssComments(readSrc("theme/rosewood.css"));
    const hud = stripCssComments(readSrc("ui/hud/hud_chrome.css"));

    // No duplicate `.ttd-parchment-window .ttd-btn-active` rule left in rosewood.css
    assert.equal(
      rosewood.includes(".ttd-parchment-window .ttd-btn-active"),
      false,
      "rosewood.css must not duplicate .ttd-btn-active",
    );

    // Canonical .ttd-btn-active covers both dark lacquer and parchment scopes with border-image reset & padding-box clip
    const activeMatch =
      /\.ttd-btn-active:not\(:disabled\)[\s\S]*?\{([^}]*)\}/.exec(kit);
    assert.ok(activeMatch !== null, "expected canonical .ttd-btn-active rule in kit_ornaments.css");
    const activeBody = activeMatch[1] ?? "";
    assert.match(activeBody, /border-image:\s*none;/);
    assert.match(activeBody, /border-image-source:\s*none;/);
    assert.match(activeBody, /background-clip:\s*padding-box;/);
    assert.match(activeBody, /background-color:\s*var\(--ttd-tab-active-bg\);/);
    assert.match(activeBody, /color:\s*var\(--ttd-tab-active-fg\);/);
    assert.ok(
      kit.includes(".ttd-parchment-window .ttd-btn.ttd-btn-active:not(:disabled)"),
      "kit_ornaments.css must canonically cover parchment active buttons",
    );

    // @media (min-resolution: 1.5dppx) must NOT clobber active or disabled buttons
    const hiDpiIdx = kit.indexOf("@media (min-resolution: 1.5dppx)");
    assert.ok(hiDpiIdx > 0, "expected HiDPI @media block in kit_ornaments.css");
    const hiDpiBlock = kit.slice(hiDpiIdx);
    assert.ok(
      hiDpiBlock.includes(".ttd-btn:not(.ttd-btn-active):not(:disabled)"),
      "HiDPI .ttd-btn rule must exclude .ttd-btn-active and :disabled",
    );
    assert.ok(
      hiDpiBlock.includes(".ttd-parchment-window .ttd-btn:not(.ttd-btn-active):not(:disabled)"),
      "HiDPI parchment .ttd-btn rule must exclude .ttd-btn-active and :disabled",
    );
    assert.ok(
      hiDpiBlock.includes(".ttd-btn-commit:not(.ttd-btn-active):not(:disabled)"),
      "HiDPI .ttd-btn-commit rule must exclude .ttd-btn-active and :disabled",
    );

    // Topbar icon active state keeps integer 1px border & zero plaque border-image
    assert.match(
      hud,
      /\.ttd-topbar-icon-btn\.ttd-btn-active:not\(:disabled\)\s*\{[^}]*border:\s*1px solid var\(--ttd-gold-underline\);[^}]*\}/s,
    );
    assert.ok(kit.includes(".ttd-btn.ttd-btn-active:focus-visible"));
    assert.ok(hud.includes(".ttd-topbar-icon-btn.ttd-btn-active:focus-visible"));

    // Contrast of active tab/button text on dark gold-lacquer active background >= 4.5:1
    const themeTokens = extractTokenMap(rosewood);
    const activeBg = themeTokens.get("--ttd-tab-active-bg") ?? "";
    const activeFg = themeTokens.get("--ttd-tab-active-fg") ?? "";
    assert.ok(
      contrastRatio(activeFg, activeBg) >= 4.5,
      `active button contrast ${activeFg} on ${activeBg} must be >= 4.5:1`,
    );
  });
});

describe("T-120 (2) — 12 HUD class deduplication with CL-04 & T-114 preservation", () => {
  const HUD_12_CLASSES = [
    ".ttd-topbar",
    ".ttd-topbar-vital",
    ".ttd-topbar-divider",
    ".ttd-topbar-cartouche",
    ".ttd-topbar-icon-btn",
    ".ttd-dev-strip",
    ".ttd-portrait-dock",
    ".ttd-portrait-frame-box",
    ".ttd-portrait-plaque",
    ".ttd-map-pill",
    ".ttd-map-pill-active",
    ".ttd-turn-dock",
    ".ttd-end-turn-btn",
  ] as const;

  it("owns all 12 HUD chrome classes exclusively in hud_chrome.css with zero duplicates in src/theme/*.css", () => {
    const hudClasses = extractCssClassNames(readSrc("ui/hud/hud_chrome.css"));
    const themeFiles = [
      "theme/rosewood.css",
      "theme/rosewood_kit.css",
      "theme/kit_ornaments.css",
      "theme/panel_v1_clone.css",
    ];
    for (const cls of HUD_12_CLASSES) {
      assert.equal(hudClasses.has(cls), true, `hud_chrome.css must define ${cls}`);
      for (const themeRel of themeFiles) {
        const themeClasses = extractCssClassNames(readSrc(themeRel));
        assert.equal(
          themeClasses.has(cls),
          false,
          `${themeRel} must NOT duplicate HUD class ${cls}`,
        );
      }
    }

    // Dead HiDPI plaque override hack removed from both rosewood_kit.css and hud_chrome.css
    assert.equal(readSrc("theme/rosewood_kit.css").includes("@media (min-resolution: 1.5dppx)"), false);
    assert.equal(readSrc("ui/hud/hud_chrome.css").includes("@media (min-resolution: 1.5dppx)"), false);
  });

  it("preserves CL-04 observer dock (0,3,0) specificity, T-114 scale tokens & prefers-reduced-motion", () => {
    const hud = readSrc("ui/hud/hud_chrome.css");
    const rosewood = readSrc("theme/rosewood.css");
    assert.ok(hud.includes(':root[data-observer-clock-docked="true"]'));
    assert.ok(hud.includes(':root[data-observer-mode="true"][data-observer-clock-docked="true"]'));
    assert.ok(hud.includes(':root[data-observer-clock-docked="true"] [data-observer-mode="true"]'));
    assert.ok(rosewood.includes("--ttd-ui-scale: 1;"));
    assert.ok(rosewood.includes("--ttd-control-h: max(26px, calc(26px * var(--ttd-ui-scale, 1)));"));
    assert.ok(rosewood.includes("@media (prefers-reduced-motion: reduce)"));
  });
});

describe("T-120 (3) — Okabe-Ito colorblind CSS tokens & WCAG AA contrast", () => {
  it("overrides all semantic polarity, rarity, element, lens, odds, danger & meter tokens with >= 4.5:1 contrast", () => {
    const rosewood = readSrc("theme/rosewood.css");
    const clone = readSrc("theme/panel_v1_clone.css");

    // Both files must include descendant selector so <main data-theme="rosewood"> never shadows html[data-colorblind="true"]
    assert.ok(rosewood.includes('html[data-colorblind="true"] [data-theme="rosewood"]'));
    assert.ok(clone.includes('html[data-colorblind="true"] [data-theme="rosewood"]'));

    const baseTokens = extractTokenMap(stripCssComments(rosewood));
    const cbTokens = new Map<string, string>([
      ...extractTokenMap(extractColorblindBlock(rosewood)),
      ...extractTokenMap(extractColorblindBlock(clone)),
    ]);

    const requiredCbTokens = [
      "--ttd-delta-pos", "--ttd-delta-pos-bg", "--ttd-delta-neg", "--ttd-delta-warn",
      "--ttd-delta-pos-wood", "--ttd-delta-neg-wood", "--ttd-amber-wood", "--ttd-amber-paper",
      "--ttd-jade", "--ttd-jade-dim", "--ttd-cinnabar-light",
      "--ttd-cult-bar-fill", "--ttd-cult-gold", "--ttd-bad-bar",
      "--ttd-el-metal", "--ttd-el-wood", "--ttd-el-water", "--ttd-el-fire", "--ttd-el-earth",
      "--ttd-el-ice", "--ttd-el-lightning", "--ttd-el-wind", "--ttd-el-light", "--ttd-el-dark", "--ttd-el-chaos",
      "--ttd-rarity-0", "--ttd-rarity-1", "--ttd-rarity-2", "--ttd-rarity-3", "--ttd-rarity-4", "--ttd-rarity-5",
      "--ttd-rarity-bar-0", "--ttd-rarity-bar-1", "--ttd-rarity-bar-2", "--ttd-rarity-bar-3", "--ttd-rarity-bar-4", "--ttd-rarity-bar-5",
      "--ttd-lens-rich-qi", "--ttd-lens-ally", "--ttd-lens-war", "--ttd-lens-feud", "--ttd-lens-pop-high", "--ttd-lens-trade-hub",
      "--ttd-odds-high-bg", "--ttd-odds-high-fg", "--ttd-odds-mid-bg", "--ttd-odds-mid-fg", "--ttd-odds-low-bg", "--ttd-odds-low-fg",
      "--ttd-danger-low-bg", "--ttd-danger-low-fg", "--ttd-danger-mid-bg", "--ttd-danger-mid-fg", "--ttd-danger-high-bg", "--ttd-danger-high-fg",
      "--ttd-delta-good-bg", "--ttd-delta-bad-bg",
      "--ttd-meter-good", "--ttd-meter-warn", "--ttd-meter-bad",
      "--ttd-el-kim-gauge", "--ttd-el-moc-gauge", "--ttd-el-hoa-gauge", "--ttd-el-tho-gauge", "--ttd-el-thuy-gauge",
      "--ttd-rarity-wood-0", "--ttd-rarity-wood-1", "--ttd-rarity-wood-2", "--ttd-rarity-wood-3", "--ttd-rarity-wood-4", "--ttd-rarity-wood-5",
      "--ttd-realm-ring-0", "--ttd-realm-ring-1", "--ttd-realm-ring-2", "--ttd-realm-ring-3", "--ttd-realm-ring-4",
      "--ttd-mercy-spare-bg", "--ttd-mercy-kill-bg", "--ttd-codex-known-bg", "--ttd-codex-seen-bg",
      "--ttd-outliner-here-bg", "--ttd-qi-pill-bg", "--ttd-qi-pill-fg",
      "--ttd-fight-side-a", "--ttd-fight-side-b",
    ];
    for (const tok of requiredCbTokens) {
      assert.ok(cbTokens.has(tok), `missing Okabe-Ito colorblind override for ${tok}`);
    }

    const parchmentBase = baseTokens.get("--ttd-parchment-base")!;
    const parchmentRecess = baseTokens.get("--ttd-parchment-recess")!;
    const lacquerElev = baseTokens.get("--ttd-lacquer-elevated")!;
    const chipBg = baseTokens.get("--ttd-el-chip-bg")!;
    const goldText = baseTokens.get("--ttd-gold-text")!;

    for (const tok of [
      "--ttd-delta-pos", "--ttd-delta-neg", "--ttd-delta-warn", "--ttd-amber-paper",
      "--ttd-rarity-0", "--ttd-rarity-1", "--ttd-rarity-2", "--ttd-rarity-3", "--ttd-rarity-4", "--ttd-rarity-5",
    ]) {
      const hex = cbTokens.get(tok)!;
      assert.ok(contrastRatio(hex, parchmentBase) >= 4.5, `${tok} (${hex}) vs parchment-base < 4.5:1`);
      assert.ok(contrastRatio(hex, parchmentRecess) >= 4.5, `${tok} (${hex}) vs parchment-recess < 4.5:1`);
    }

    for (const tok of [
      "--ttd-delta-pos-wood", "--ttd-delta-neg-wood", "--ttd-amber-wood",
      "--ttd-jade", "--ttd-cinnabar-light",
      "--ttd-rarity-wood-0", "--ttd-rarity-wood-1", "--ttd-rarity-wood-2",
      "--ttd-rarity-wood-3", "--ttd-rarity-wood-4", "--ttd-rarity-wood-5",
    ]) {
      const hex = cbTokens.get(tok)!;
      assert.ok(contrastRatio(hex, lacquerElev) >= 4.5, `${tok} (${hex}) vs lacquer-elevated < 4.5:1`);
    }

    for (const tok of [
      "--ttd-el-metal", "--ttd-el-wood", "--ttd-el-water", "--ttd-el-fire", "--ttd-el-earth",
      "--ttd-el-ice", "--ttd-el-lightning", "--ttd-el-wind", "--ttd-el-light", "--ttd-el-dark", "--ttd-el-chaos",
    ]) {
      const hex = cbTokens.get(tok)!;
      assert.ok(contrastRatio(hex, chipBg) >= 4.5, `${tok} (${hex}) vs element chip bg < 4.5:1`);
    }

    for (const [fgTok, bgTok] of [
      ["--ttd-odds-high-fg", "--ttd-odds-high-bg"],
      ["--ttd-odds-mid-fg", "--ttd-odds-mid-bg"],
      ["--ttd-odds-low-fg", "--ttd-odds-low-bg"],
      ["--ttd-danger-low-fg", "--ttd-danger-low-bg"],
      ["--ttd-danger-mid-fg", "--ttd-danger-mid-bg"],
      ["--ttd-danger-high-fg", "--ttd-danger-high-bg"],
      ["--ttd-qi-pill-fg", "--ttd-qi-pill-bg"],
    ] as const) {
      const fg = cbTokens.get(fgTok)!;
      const bg = cbTokens.get(bgTok)!;
      assert.ok(contrastRatio(fg, bg) >= 4.5, `${fgTok} (${fg}) on ${bgTok} (${bg}) < 4.5:1`);
    }

    for (const bgTok of ["--ttd-mercy-spare-bg", "--ttd-mercy-kill-bg", "--ttd-codex-known-bg", "--ttd-codex-seen-bg"] as const) {
      const bg = cbTokens.get(bgTok)!;
      assert.ok(contrastRatio(goldText, bg) >= 4.5, `gold-text on ${bgTok} (${bg}) < 4.5:1`);
    }
  });
});

describe("T-120 (4) — O(1) reactive useDocumentColorblind() store", () => {
  it("uses exactly 1 MutationObserver for 24 subscribers, ignores unrelated attrs, avoids child latching, and disconnects to 0", async () => {
    installFakeDom();
    document.documentElement.removeAttribute("data-colorblind");

    interface ActiveSpy {
      readonly observer: MutationObserver;
      readonly callback: MutationCallback;
      target: Node | null;
      options: MutationObserverInit | null;
      connected: boolean;
    }

    const activeSpies = new Set<ActiveSpy>();
    let totalCreated = 0;

    class SpyMutationObserver implements MutationObserver {
      private readonly entry: ActiveSpy;
      constructor(callback: MutationCallback) {
        totalCreated += 1;
        this.entry = { observer: this, callback, target: null, options: null, connected: false };
      }
      observe(target: Node, options?: MutationObserverInit): void {
        this.entry.target = target;
        this.entry.options = options ?? null;
        this.entry.connected = true;
        activeSpies.add(this.entry);
      }
      disconnect(): void {
        this.entry.connected = false;
        activeSpies.delete(this.entry);
      }
      takeRecords(): MutationRecord[] {
        return [];
      }
    }

    const EMPTY_NODE_LIST: NodeList = {
      length: 0,
      item: () => null,
      forEach: () => undefined,
      entries: () => [][Symbol.iterator](),
      keys: () => [][Symbol.iterator](),
      values: () => [][Symbol.iterator](),
      [Symbol.iterator]: () => [][Symbol.iterator](),
    };

    function makeAttrRecord(target: Node, attributeName: string): MutationRecord {
      return {
        type: "attributes",
        target,
        addedNodes: EMPTY_NODE_LIST,
        removedNodes: EMPTY_NODE_LIST,
        previousSibling: null,
        nextSibling: null,
        attributeName,
        attributeNamespace: null,
        oldValue: null,
      };
    }

    function dispatchAttr(target: Element, attrName: string, value: string | null): void {
      if (value === null) target.removeAttribute(attrName);
      else target.setAttribute(attrName, value);
      for (const spy of [...activeSpies]) {
        if (!spy.connected || spy.target !== target) continue;
        const filter = spy.options?.attributeFilter;
        if (filter !== undefined && !filter.includes(attrName)) continue;
        spy.callback([makeAttrRecord(target, attrName)], spy.observer);
      }
    }

    Object.defineProperty(globalThis, "MutationObserver", {
      value: SpyMutationObserver,
      configurable: true,
      writable: true,
    });

    let childRenderCount = 0;
    function SubscriberChip({ index }: { readonly index: number }) {
      const cb = useDocumentColorblind();
      childRenderCount += 1;
      return createElement("span", { "data-testid": `cb-sub-${index}`, "data-colorblind": cb ? "true" : "false" }, cb ? "ON" : "OFF");
    }

    function Harness({ count }: { readonly count: number }) {
      return createElement(
        "div",
        { "data-testid": "cb-harness" },
        Array.from({ length: count }, (_, i) => createElement(SubscriberChip, { key: i, index: i })),
      );
    }

    const tree = await mountTree(createElement(Harness, { count: 24 }));
    try {
      await until(() => tree.find("cb-sub-23") !== null, "24 subscribers mounted");
      await until(() => activeSpies.size > 0, "singleton observer subscribed");
      await settle(20);
      assert.equal(totalCreated, 1, "must create exactly 1 MutationObserver for 24 subscribers");
      assert.equal(activeSpies.size, 1, "must keep exactly 1 active MutationObserver");

      const [spy] = [...activeSpies];
      assert.equal(spy!.target, document.documentElement, "must observe document.documentElement only");
      assert.equal(spy!.options?.subtree, undefined, "must NOT observe subtree: true");
      assert.deepEqual(spy!.options?.attributeFilter, ["data-colorblind"]);

      for (let i = 0; i < 24; i += 1) {
        assert.equal(tree.find(`cb-sub-${i}`)?.textContent, "OFF");
      }

      // Unrelated html attribute mutations must NOT trigger any subscriber re-renders
      const rendersBeforeUnrelated = childRenderCount;
      dispatchAttr(document.documentElement, "data-observer-clock-docked", "true");
      dispatchAttr(document.documentElement, "data-ui-scale", "1.25");
      dispatchAttr(document.documentElement, "data-locale", "vi");
      dispatchAttr(document.documentElement, "data-reduced-motion", "true");
      // Even a direct spoofed callback for an unrelated attribute must be ignored
      spy!.callback([makeAttrRecord(document.documentElement, "data-locale")], spy!.observer);
      await settle(20);
      assert.equal(childRenderCount, rendersBeforeUnrelated, "unrelated attribute mutations must cause 0 re-renders");

      // Toggle colorblind ON -> all 24 subscribers update immediately
      dispatchAttr(document.documentElement, "data-colorblind", "true");
      await until(() => tree.find("cb-sub-23")?.textContent === "ON", "all 24 subscribers flip ON");
      for (let i = 0; i < 24; i += 1) {
        assert.equal(tree.find(`cb-sub-${i}`)?.textContent, "ON");
      }
      assert.equal(isDocumentColorblind(), true);

      // Even with a lingering child node carrying data-colorblind="true" (e.g. BuildPreflightStrip),
      // toggling root OFF must update all 24 subscribers back to OFF with zero sticky-true latching!
      const childWithAttr = document.createElement("div");
      childWithAttr.setAttribute("data-colorblind", "true");
      document.body.appendChild(childWithAttr);
      try {
        dispatchAttr(document.documentElement, "data-colorblind", "false");
        await until(() => tree.find("cb-sub-23")?.textContent === "OFF", "all 24 subscribers flip OFF");
        for (let i = 0; i < 24; i += 1) {
          assert.equal(tree.find(`cb-sub-${i}`)?.textContent, "OFF");
        }
        assert.equal(isDocumentColorblind(), false);
      } finally {
        childWithAttr.remove();
      }
    } finally {
      tree.unmount();
      await settle(20);
    }

    // Disconnected cleanly to 0 active observers when all subscribers unmount
    assert.equal(activeSpies.size, 0, "must disconnect observer to 0 when all subscribers unmount");

    // Re-subscribing after full teardown spins up a fresh singleton observer and tears down again
    const unsub1 = subscribeDocumentColorblind(() => undefined);
    const unsub2 = subscribeDocumentColorblind(() => undefined);
    assert.equal(activeSpies.size, 1);
    assert.equal(totalCreated, 2);
    unsub1();
    assert.equal(activeSpies.size, 1, "must stay active while 1 subscriber remains");
    unsub2();
    assert.equal(activeSpies.size, 0, "must disconnect once final subscriber unsubscribes");
  });

  it("is SSR/Node safe when document is undefined", () => {
    const prevDoc = (globalThis as { document?: unknown }).document;
    Object.defineProperty(globalThis, "document", { value: undefined, configurable: true, writable: true });
    try {
      assert.equal(isDocumentColorblind(), false);
      const html = renderToStaticMarkup(
        createElement(function SsrProbe() {
          return createElement("span", null, useDocumentColorblind() ? "ON" : "OFF");
        }),
      );
      assert.equal(html, "<span>OFF</span>");
    } finally {
      Object.defineProperty(globalThis, "document", { value: prevDoc, configurable: true, writable: true });
    }
  });
});
