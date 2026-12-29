/** Regression suite for the nested tooltip system (`T-111`): locking, safe corridor, chrome, a11y. */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import type { TooltipView } from "@ttd/bridge-types";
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

const {
  MOUSE_BUTTON_LEFT, SIBLING_SWITCH_GRACE_S, TooltipChain,
  isPointInSafeTriangle, isTooltipFocusRestoring, runTooltipFocusRestore,
} = await import("../src/ui/tooltip/tooltip_chain.js");
const { hasTooltipInteractiveContent, measureCards, sameMeasurements, toWireEntityKey, wrapTooltipCardTabKey } = await import("../src/ui/tooltip/tooltip_layout.js");
const { resolveRootCorridorApex } = await import("../src/ui/tooltip/use_tooltip_chain_bridge.js");
const { resolveCrumbIndices } = await import("../src/ui/tooltip/TooltipChrome.js");
const { TooltipLayer } = await import("../src/ui/tooltip/TooltipLayer.js");
const { buildInlineTooltip, createTooltipTriggerProps } = await import("../src/ui/tooltip/use_tooltip_trigger.js");
const { renderTooltipMarkupNodes, tooltipShortcutHint } = await import("../src/ui/tooltip/TooltipLockRing.js");
const { mergePersistedSettings, savePersistedSettings, getCachedPersistedSettings } = await import("../src/ui/settings/settings_helpers.js");
const portal = await import("../src/ui/components/WindowTooltipPortal.js");
const { resolveEntityLinkTarget } = await import("../src/ui/components/EntityLink.js");

const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

const makeView = (key: string, over: Partial<TooltipView> = {}): TooltipView => ({
  key, title: `Title ${key}`, subtitle: null, body_markup: `About ${key}.`, breakdown: null, wiki_slug: null, ...over,
});

const makeChain = (): InstanceType<typeof TooltipChain<TooltipView>> => {
  const chain = new TooltipChain<TooltipView>();
  chain.resolve = (key) => makeView(key);
  return chain;
};

const render = (chain: InstanceType<typeof TooltipChain<TooltipView>>): string =>
  renderToStaticMarkup(
    createElement(TooltipLayer, {
      chain, version: chain.version, anchor: { x: 240, y: 180 }, portal: false,
      onPointerLevelChange: () => undefined, onPressWord: () => undefined, onLevelClick: () => undefined,
      onCloseTop: () => undefined, onCloseAll: () => undefined, onOpenWiki: () => undefined,
    }),
  );

const triggerStub = { isConnected: true, getBoundingClientRect: () => ({ left: 100, top: 100, right: 200, bottom: 130 }) };
const triggerFor = (key: string) =>
  createTooltipTriggerProps({ entityKey: key, inlineFallback: buildInlineTooltip(key, `Title ${key}`, "Body") });

describe("Tooltip lock — left-click", () => {
  it("left-click on a non-clickable root trigger locks the card and keeps it open", () => {
    const chain = makeChain();
    chain.advance(0.3, { level: -1, source: "kpi", content: makeView("kpi") });
    assert.equal(chain.click(MOUSE_BUTTON_LEFT, { level: -1, source: "kpi" }, false), false);
    assert.equal(chain.isLocked(), true);
    chain.advance(5, { level: -1, source: "" });
    assert.equal(chain.isOpen(), true);
  });

  it("the window portal leaves the lock decision to the chain instead of closing after it", () => {
    const src = readSrc("ui/components/WindowTooltipPortal.tsx");
    const handler = src.slice(src.indexOf("const onOutsideMouseDown"), src.indexOf("if (consumed)"));
    assert.ok(handler.includes("chain.click(btn, pointerHit, sourceClickable)"));
    assert.equal(handler.includes("closeAll"), false);
  });
});

describe("Tooltip pointer events", () => {
  it("breakdown and scrollable cards accept the pointer; plain cards do not", () => {
    const plain = makeView("plain");
    const breakdown: TooltipView["breakdown"] = { label_key: "x", steps: [], total: 1 };
    assert.equal(hasTooltipInteractiveContent(false, plain, []), false);
    assert.equal(hasTooltipInteractiveContent(false, { ...plain, breakdown }, []), true);
    assert.equal(hasTooltipInteractiveContent(false, plain, [], { scrollable: true }), true);
  });

  it("only cards that accept the pointer show the countdown ring, and × appears only once locked", () => {
    const chain = makeChain();
    chain.advance(0.3, { level: -1, source: "kpi", content: makeView("kpi") });
    const plain = render(chain);
    assert.ok(plain.includes("pointer-events:none"));
    assert.equal(plain.includes("tooltip-lock-ring-0") || plain.includes("tooltip-close-0"), false);

    const rich = makeChain();
    rich.advance(0.3, { level: -1, source: "sect", content: makeView("sect", { wiki_slug: "sect" }) });
    const unlocked = render(rich);
    assert.ok(unlocked.includes("pointer-events:auto") && unlocked.includes('data-testid="tooltip-lock-ring-0"'));
    assert.equal(unlocked.includes("tooltip-close-0"), false);
    rich.configure({ tooltip_lock: ["middle", "click"] });
    assert.equal(render(rich).includes("tooltip-lock-ring-0"), false, "no ring when the lock timer is off");
    rich.lock(0);
    assert.ok(render(rich).includes('data-testid="tooltip-close-0"'));
  });

  it("the unlocked × slot has the size of the button it becomes", () => {
    const chain = makeChain();
    chain.advance(0.3, { level: -1, source: "kpi", content: makeView("kpi") });
    const slot = "width:24px;height:24px;flex:none";
    assert.ok(render(chain).includes(`<span aria-hidden="true" style="${slot}"></span>`));
    chain.lock(0);
    assert.match(render(chain), new RegExp(`<button[^>]*style="${slot}"[^>]*tooltip-close-0`));
  });

  it("loading and unavailable cards offer no Wiki button", () => {
    const src = readSrc("ui/components/WindowTooltipPortal.tsx");
    assert.equal(src.includes("wiki_slug: key"), false);
    const chain = makeChain();
    const loading = { ...makeView("p1", { body_markup: "", wiki_slug: "p1" }), loading: true };
    chain.openKeyboard("p1", loading);
    assert.equal(render(chain).includes("tooltip-wiki-0"), false);
    chain.updateLevelContent("p1", makeView("p1", { wiki_slug: "p1" }));
    assert.ok(render(chain).includes("tooltip-wiki-0"));
  });
});

describe("Tooltip safe corridor and sibling grace", () => {
  it("corridor reaches every part of the card, not only its facing edge", () => {
    const card = { left: 122, top: 144, right: 434, bottom: 300 };
    assert.equal(isPointInSafeTriangle({ x: 180, y: 137 }, { x: 100, y: 130 }, card), true, "sweep over the top edge");
    assert.equal(isPointInSafeTriangle({ x: 60, y: 137 }, { x: 100, y: 130 }, card), false, "moving away");
  });

  it("apex is the reported exit point, none while on the trigger, last outside point when unknown", () => {
    const last = { x: 1, y: 2 };
    assert.deepEqual(resolveRootCorridorApex({ x: 9, y: 9 }, last), { x: 9, y: 9 });
    assert.equal(resolveRootCorridorApex(null, last), null);
    assert.equal(resolveRootCorridorApex(undefined, last), last);
  });

  it("switching an open card to a sibling takes at least 80 ms of real hover at the 60 ms host tick", () => {
    const chain = makeChain();
    chain.advance(0.3, { level: -1, source: "a", content: makeView("a") });
    const sibling = { level: -1, source: "b", content: makeView("b") };
    chain.advance(0.06, sibling);
    chain.advance(0.06, sibling);
    assert.equal(chain.levels[0]?.key, "a", "only 60 ms are certain after two ticks");
    chain.advance(0.06, sibling);
    assert.equal(chain.levels[0]?.key, "b");
    assert.ok(SIBLING_SWITCH_GRACE_S >= 0.08);
  });

  it("crossing a sibling inside the corridor keeps the card; resting there for the full delay switches", () => {
    const chain = makeChain();
    chain.advance(0.3, { level: -1, source: "a", content: makeView("a") });
    const crossing = { level: -1, source: "b", content: makeView("b"), inSafeTriangle: true };
    for (let t = 0; t < 5; t += 1) chain.advance(0.05, crossing);
    assert.equal(chain.levels[0]?.key, "a");
    for (let t = 0; t < 3; t += 1) chain.advance(0.05, crossing);
    assert.equal(chain.levels[0]?.key, "b");
  });

  it("the window portal records the exit point and keeps the corridor flag across leave and sibling hover", () => {
    portal.closeAllWindowTooltips();
    const a = triggerFor("ui:t111:a");
    const b = triggerFor("ui:t111:b");
    a.onMouseEnter({ currentTarget: triggerStub } as never);
    portal.advanceWindowTooltipForTest(0.35);
    assert.equal(portal.getWindowTooltipTriggerExit(), null, "still on the trigger");
    a.onMouseLeave({ clientX: 150, clientY: 131 } as never);
    assert.deepEqual(portal.getWindowTooltipTriggerExit(), { x: 150, y: 131 });
    portal.setWindowTooltipSafeCorridor(true);
    b.onMouseEnter({ currentTarget: triggerStub } as never);
    b.onMouseLeave({ clientX: 170, clientY: 140 } as never);
    assert.deepEqual(portal.getWindowTooltipTriggerExit(), { x: 150, y: 131 }, "sibling must not move the apex");
    portal.advanceWindowTooltipForTest(0.2);
    portal.advanceWindowTooltipForTest(0.2);
    assert.equal(portal.isWindowTooltipOpen(), true, "corridor outlives the 0.3 s close grace");
    portal.setWindowTooltipSafeCorridor(false);
    portal.advanceWindowTooltipForTest(0.35);
    assert.equal(portal.isWindowTooltipOpen(), false);
  });
});

describe("Tooltip chrome, layout and accessibility", () => {
  it("root cards show no depth badge; nested cards show depth and a path back", () => {
    const chain = makeChain();
    chain.openKeyboard("root", makeView("root"));
    const single = render(chain);
    assert.equal(single.includes("1/5") || single.includes("tooltip-breadcrumbs"), false);
    chain.pressWord(0, "child", true);
    const nested = render(chain);
    assert.equal(nested.includes("1/5"), false, "opening a child must not add a badge to the root");
    assert.ok(nested.includes("2/5") && nested.includes('data-testid="tooltip-crumb-1-0"') && nested.includes("Title root"));
    assert.deepEqual([0, 1, 2, 3, 4].map((i) => [...resolveCrumbIndices(i)]), [[], [0], [0, 1], [0, 2], [0, 3]]);
  });

  it("locked cards are named dialogs with an Escape-labelled close; unlocked cards are tooltips", () => {
    const chain = makeChain();
    chain.advance(0.3, { level: -1, source: "a", content: makeView("a") });
    assert.ok(render(chain).includes('role="tooltip"'));
    chain.lock(0);
    const html = render(chain);
    assert.ok(html.includes('role="dialog"') && html.includes('aria-label="Title a"') && html.includes('aria-keyshortcuts="Escape"'));
    assert.ok(html.includes('data-testid="tooltip-locked-0"'));
  });

  it("card heights come from layout size and are read before paint, after the popover is shown", () => {
    const card = { offsetHeight: 180, scrollHeight: 400, clientHeight: 162 } as HTMLElement;
    const m = measureCards(new Map([[0, card]]), 1);
    assert.deepEqual(m, { 0: { height: 180, overflows: true } });
    assert.equal(sameMeasurements(m, { 0: { height: 180, overflows: true } }), true);
    assert.equal(sameMeasurements(m, { 0: { height: 180, overflows: false } }), false);
    const src = readSrc("ui/tooltip/TooltipLayer.tsx");
    const show = src.indexOf("popEl.showPopover()");
    const measure = src.indexOf("measureCards(cardRefs.current");
    assert.ok(show > 0 && measure > show);
    assert.ok(src.lastIndexOf("useLayoutEffect(", show) > src.lastIndexOf("useEffect(() ", show));
    assert.ok(src.lastIndexOf("useLayoutEffect(", measure) > src.lastIndexOf("useEffect(() ", measure));
  });

  it("returning focus to a trigger after dismissal does not re-open its tooltip", () => {
    portal.closeAllWindowTooltips();
    const props = triggerFor("ui:t111:focus");
    runTooltipFocusRestore(() => props.onFocus({ currentTarget: triggerStub } as never));
    assert.equal(isTooltipFocusRestoring(), false);
    assert.equal(portal.getWindowTooltipPointerHit().source, "");
    props.onFocus({ currentTarget: triggerStub } as never);
    assert.equal(portal.getWindowTooltipPointerHit().source, "ui:t111:focus");
    portal.closeAllWindowTooltips();
  });

  it("province: links open the provinces window and resolve to the backend's prov: key", () => {
    for (const key of ["province:v12", "province:12", "prov:v12", "PROVINCE:v12"]) {
      assert.deepEqual(resolveEntityLinkTarget(key), { kind: "provinces", subject: "v12" }, key);
      assert.equal(toWireEntityKey(key), "prov:v12");
    }
    assert.deepEqual(resolveEntityLinkTarget("sect:s3"), { kind: "sect", subject: "s3" });
    assert.equal(toWireEntityKey("item:i1"), "item:i1");
  });
});

describe("TooltipLockRing", () => {
  it("runs on CSS keyframes with no timers and stops under prefers-reduced-motion", () => {
    const src = readSrc("ui/tooltip/TooltipLockRing.tsx");
    const css = readSrc("ui/tooltip/tooltip_chrome.css");
    assert.equal(/setInterval|requestAnimationFrame|useState|useEffect/.test(src), false);
    assert.match(css, /@keyframes ttd-tooltip-lock-fill/);
    assert.match(css, /prefers-reduced-motion: reduce\)[\s\S]*animation: none/);
    assert.match(css, /html\[data-reduced-motion="true"\][^{]*lock-ring-arc \{\s*animation: none/);
    assert.match(css, /^\.ttd-tooltip-lock-ring-arc \{\s*stroke-dashoffset: 37\.7;/m, "a still ring must read as empty, not as locked");
    assert.ok(readSrc("theme/rosewood.css").includes('@import "../ui/tooltip/tooltip_chrome.css";'), "loaded with the theme, never late");
    const chain = makeChain();
    chain.configure({ tooltip_lock_delay: 2.5 });
    chain.advance(0.3, { level: -1, source: "a", content: makeView("a", { wiki_slug: "a" }) });
    assert.ok(render(chain).includes("--ttd-tooltip-lock-duration:2.5s"));
  });
});

describe("Tooltip keyboard", () => {
  it("handles every Tab step itself, so no modal under the card can take focus", () => {
    const globals = globalThis as { document?: unknown };
    const previous = globals.document;
    const doc: { activeElement: unknown } = { activeElement: null };
    const el = (name: string) => ({ name, focus() { doc.activeElement = this; } });
    const controls = [el("link"), el("wiki"), el("close")];
    const card = { ...el("card"), querySelectorAll: () => controls };
    let consumed = 0;
    const tab = (shiftKey: boolean): string => {
      wrapTooltipCardTabKey(
        { key: "Tab", shiftKey, preventDefault: () => { consumed += 1; }, stopPropagation: () => { consumed += 1; } },
        card as never,
      );
      return (doc.activeElement as { name: string }).name;
    };
    globals.document = doc;
    try {
      card.focus();
      assert.deepEqual([tab(false), tab(false), tab(false), tab(false)], ["link", "wiki", "close", "link"]);
      card.focus();
      assert.deepEqual([tab(true), tab(true), tab(true), tab(true)], ["close", "wiki", "link", "close"]);
      controls.length = 0;
      assert.equal(tab(false), "card", "a card with no controls keeps focus on itself");
      assert.equal(consumed, 18);
    } finally {
      globals.document = previous;
    }
  });

  it("names and accepts Q only while letter hotkeys are on", async () => {
    const pressed: string[] = [];
    const nodes = renderTooltipMarkupNodes(
      [{ kind: "link", key: "sect:s1", shown: "Sect" }], 0, "root", false, false,
      () => undefined, (_level, key) => pressed.push(key), "t",
    );
    const link = nodes[0] as { props: { onKeyDown: (ev: unknown) => void } };
    const press = (key: string): void =>
      link.props.onKeyDown({ key, nativeEvent: {}, preventDefault: () => undefined, stopPropagation: () => undefined });
    press("q");
    assert.equal(pressed.length, 1);
    assert.match(tooltipShortcutHint(undefined), /Q/);
    const original = getCachedPersistedSettings();
    await savePersistedSettings(mergePersistedSettings(original, { letter_hotkeys: false }));
    try {
      press("Q");
      assert.equal(pressed.length, 1, "Q is a plain letter with letter hotkeys off");
      press("F2");
      assert.equal(pressed.length, 2);
      assert.match(tooltipShortcutHint(undefined), /F2/);
    } finally {
      await savePersistedSettings(mergePersistedSettings(original, { letter_hotkeys: original.letter_hotkeys ?? true }));
    }
  });

  it("entity links preview on focus and close on blur, but not while focus is being restored", () => {
    portal.closeAllWindowTooltips();
    const src = readSrc("ui/components/EntityLink.tsx");
    assert.match(src, /onFocus=\{\(ev\) => \{\s*if \(!isTooltipFocusRestoring\(\)\) previewTooltip\(ev\);/);
    assert.ok(src.includes("onBlur={() => leaveWindowTooltip()}"));
  });

  it("the map chain and the window chain agree on what a left-click acts on", () => {
    assert.ok(readSrc("ui/tooltip/use_tooltip_chain_bridge.ts").includes("${TOOLTIP_CLICKABLE_SELECTOR}, canvas"));
    assert.ok(readSrc("ui/components/WindowTooltipPortal.tsx").includes("target.closest(TOOLTIP_CLICKABLE_SELECTOR)"));
  });
});
