/**
 * Wave 22 Lane `w22-w2-tooltip-core-wrap` Regression Test Suite.
 *
 * Covers `W22-WEB-P1-05` & `W22-WEB-P1-06`:
 * - Cross-chain `closeAllRegisteredTooltipChains()` + `"ttd:shell-nav"` & drawer/fullscreen observer
 * - Click-through auto-dismiss on unlocked clickable triggers (`TooltipChain.click` + `WindowTooltipPortal`)
 * - Trigger-unmount watchdog (`activeTriggerEl.isConnected`) closing orphaned unlocked tooltips
 * - Smart `pointerEvents` gating preserving `Open in wiki` & `[[link]]` hover-retention while letting
 *   unlocked informational tooltips pass clicks through
 * - `avoidRects` trigger + `[role="tablist"]` clearance
 * - AST check verifying 0 disabled `<button>` elements with direct tooltip spreads or `title=` across all 24 owned TSX files
 * - Hygiene: strict LF (`0` CR), `<= 600` LOC, `0` `as any`, `0` raw hex/rgb/hsl, `0` `three` imports.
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

const {
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  TooltipChain,
  closeAllRegisteredTooltipChains,
  getMostRecentActiveChainId,
  notifyTooltipChainActivated,
  registerTooltipChain,
  resetTooltipChainCoordinatorForTest,
} = await import("../src/ui/tooltip/tooltip_chain.js");
const {
  collectTriggerAvoidRects,
  computeCardPosition,
  hasTooltipInteractiveContent,
} = await import("../src/ui/tooltip/tooltip_layout.js");
const { TooltipLayer } = await import("../src/ui/tooltip/TooltipLayer.js");
const {
  buildInlineTooltip,
  createTooltipTriggerProps,
} = await import("../src/ui/tooltip/use_tooltip_trigger.js");
const {
  advanceWindowTooltipForTest,
  checkWindowTooltipTriggerConnected,
  closeAllWindowTooltips,
  getWindowTooltipAvoidRects,
  getWindowTooltipPointerHit,
  isWindowTooltipLocked,
  isWindowTooltipOpen,
  openWindowTooltipImmediate,
} = await import("../src/ui/components/WindowTooltipPortal.js");
const { parseMarkup } = await import("../src/l10n/index.js");

const makeDomRect = (raw: {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;
}): DOMRect => {
  const width = raw.right - raw.left;
  const height = raw.bottom - raw.top;
  return {
    left: raw.left,
    top: raw.top,
    right: raw.right,
    bottom: raw.bottom,
    width,
    height,
    x: raw.left,
    y: raw.top,
    toJSON: () => ({ left: raw.left, top: raw.top, right: raw.right, bottom: raw.bottom, width, height, x: raw.left, y: raw.top }),
  };
};

interface FakeRectElementStub {
  isConnected: boolean;
  readonly getBoundingClientRect: () => DOMRect;
  readonly closest?: (selector: string) => Element | null;
}

const toElementStub = (stub: FakeRectElementStub): Element => {
  const partial: Partial<Element> = {
    get isConnected(): boolean {
      return stub.isConnected;
    },
    getBoundingClientRect: () => stub.getBoundingClientRect(),
    ...(stub.closest !== undefined ? { closest: stub.closest as Element["closest"] } : {}),
  };
  return partial as Element;
};

const toNodeListOf = (items: readonly Element[]): NodeListOf<Element> => {
  const list: NodeListOf<Element> = Object.assign(
    {} as Record<number, Element>,
    {
      length: items.length,
      item: (index: number): Element => {
        const el = items[index];
        if (el === undefined) {
          throw new RangeError(`NodeList stub index out of range: ${index}`);
        }
        return el;
      },
      forEach: (callbackfn: (value: Element, key: number, parent: NodeListOf<Element>) => void, thisArg?: unknown): void => {
        items.forEach((value, index) => callbackfn.call(thisArg, value, index, list));
      },
      entries: () => items.entries(),
      keys: () => items.keys(),
      values: () => items.values(),
      [Symbol.iterator]: () => items[Symbol.iterator](),
    },
  );
  for (let i = 0; i < items.length; i += 1) {
    const entry = items[i];
    if (entry !== undefined) list[i] = entry;
  }
  return list;
};

const toTablistContainerStub = (lists: readonly FakeRectElementStub[]): Element => {
  const elements = lists.map(toElementStub);
  const partial: Partial<Element> = {
    querySelectorAll: ((selector: string) =>
      toNodeListOf(selector === '[role="tablist"]' ? elements : [])) as Element["querySelectorAll"],
  };
  return partial as Element;
};

const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

const OWNED_CORE_FILES = [
  "ui/tooltip/tooltip_chain.ts",
  "ui/tooltip/TooltipLayer.tsx",
  "ui/tooltip/tooltip_layout.ts",
  "ui/tooltip/use_tooltip_trigger.ts",
  "ui/components/WindowTooltipPortal.tsx",
] as const;

const OWNED_WRAP_FILES = [
  "ui/hud/ObserverClockBar.tsx",
  "ui/overlays/GameMenuMainPage.tsx",
  "ui/shell/WindowHostFooterContext.tsx",
  "ui/shell/WindowIconRail.tsx",
  "ui/windows/abode/AbodeHeaderActions.tsx",
  "ui/windows/abode/AbodePlotsSection.tsx",
  "ui/windows/abode/AbodeWorksSection.tsx",
  "ui/windows/beasts/BeastRosterCard.tsx",
  "ui/windows/beasts/BeastsTab.tsx",
  "ui/windows/beasts/InsectsTab.tsx",
  "ui/windows/character_finder/FinderRow.tsx",
  "ui/windows/provinces/ProvinceWorksTab.tsx",
  "ui/windows/refining/RefiningAlchemyTab.tsx",
  "ui/windows/refining/RefiningItemsTab.tsx",
  "ui/windows/refining/RefiningKilnAndNamedTab.tsx",
  "ui/windows/refining/RefiningRecipesTab.tsx",
  "ui/windows/relationships/TieCard.tsx",
  "ui/windows/sect/SectActionDialogs.tsx",
  "ui/windows/sect/SectGreatList.tsx",
  "ui/windows/sect/SectTreasuryShop.tsx",
  "ui/windows/sect/route.tsx",
  "ui/windows/succession/SuccessionActionBar.tsx",
  "ui/windows/tribulation/TribulationFooterBar.tsx",
  "ui/windows/tribulation/TribulationRewardsSection.tsx",
] as const;

describe("W22-WEB-P1-05 — Cross-chain nav dismiss & DOM lifecycle wiring", () => {
  it("closeAllRegisteredTooltipChains dismisses map, window, and dao_do chains simultaneously", () => {
    resetTooltipChainCoordinatorForTest();
    let mapOpen = true;
    let winOpen = true;
    let daoOpen = true;

    const unregMap = registerTooltipChain("map", () => { mapOpen = false; }, () => mapOpen);
    const unregWin = registerTooltipChain("window", () => { winOpen = false; }, () => winOpen);
    const unregDao = registerTooltipChain("dao_do", () => { daoOpen = false; }, () => daoOpen);

    try {
      notifyTooltipChainActivated("dao_do");
      mapOpen = true;
      winOpen = true;
      daoOpen = true;
      assert.equal(getMostRecentActiveChainId(), "dao_do");

      closeAllRegisteredTooltipChains();
      assert.equal(mapOpen, false, "map chain must close");
      assert.equal(winOpen, false, "window chain must close");
      assert.equal(daoOpen, false, "dao_do chain must close");
      assert.equal(getMostRecentActiveChainId(), null, "activation order must clear");
    } finally {
      unregMap();
      unregWin();
      unregDao();
      resetTooltipChainCoordinatorForTest();
    }
  });

  it("wires ttd:shell-nav listeners and drawer/full-screen observers in TooltipLayer and WindowTooltipPortal", () => {
    const layerSrc = readSrc("ui/tooltip/TooltipLayer.tsx");
    const portalSrc = readSrc("ui/components/WindowTooltipPortal.tsx");

    assert.ok(layerSrc.includes('"ttd:shell-nav"'), "TooltipLayer must listen to ttd:shell-nav");
    assert.ok(layerSrc.includes("closeAllRegisteredTooltipChains()"));
    assert.ok(layerSrc.includes('[data-testid="full-screen-host"]'));
    assert.ok(layerSrc.includes("data-window-subject"));
    assert.ok(layerSrc.includes("data-fullscreen-kind"));
    assert.ok(portalSrc.includes('"ttd:shell-nav"'), "WindowTooltipPortal must listen to ttd:shell-nav");
    assert.ok(portalSrc.includes("closeAllRegisteredTooltipChains()"));
  });
});

describe("W22-WEB-P1-05 — Click-through auto-dismiss & trigger-unmount watchdog", () => {
  it("dismisses unlocked tooltip immediately on clickable left-click without consuming the click", () => {
    const chain = new TooltipChain<{ readonly key: string; readonly title: string }>();
    chain.advance(0.3, {
      level: -1,
      source: "btn_tab",
      content: { key: "btn_tab", title: "Great Sects" },
    });
    assert.equal(chain.isOpen(), true);
    assert.equal(chain.isLocked(), false);

    // Clicking the hovered clickable trigger closes immediately and returns false (never swallows).
    const consumed = chain.click(MOUSE_BUTTON_LEFT, { level: -1, source: "btn_tab" }, true);
    assert.equal(consumed, false, "clickable trigger left-click must NOT be swallowed");
    assert.equal(chain.isOpen(), false, "unlocked hover tooltip must close immediately");

    // Re-open unlocked tooltip and verify stale level >= 0 with sourceClickable=true still closes cleanly.
    chain.advance(0.3, {
      level: -1,
      source: "btn_row",
      content: { key: "btn_row", title: "Wiki Row" },
    });
    assert.equal(chain.click(MOUSE_BUTTON_LEFT, { level: 0, source: "btn_row" }, true), false);
    assert.equal(chain.isOpen(), false);

    // Middle-click on unlocked root source still locks level 0 and consumes auxclick.
    chain.advance(0.3, {
      level: -1,
      source: "kpi_card",
      content: { key: "kpi_card", title: "Treasury" },
    });
    assert.equal(chain.click(MOUSE_BUTTON_MIDDLE, { level: -1, source: "kpi_card" }, true), true);
    assert.equal(chain.isLocked(), true);

    // Left-click outside a locked tooltip still closes and consumes (ADR-0005).
    assert.equal(chain.click(MOUSE_BUTTON_LEFT, { level: -1, source: "" }, true), true);
    assert.equal(chain.isOpen(), false);
  });

  it("closes orphaned unlocked tooltips and clears pointerHit when activeTriggerEl disconnects", () => {
    closeAllWindowTooltips();
    const fakeEl = {
      isConnected: true,
      getBoundingClientRect: () => ({ left: 100, top: 120, right: 180, bottom: 148, width: 80, height: 28 }),
    };
    const triggerProps = createTooltipTriggerProps({
      entityKey: "ui:test:unmount_row",
      inlineFallback: buildInlineTooltip("ui:test:unmount_row", "Wiki Row", "Click to open entry."),
    });

    // 1. Hover trigger -> advance clock past 0.3s -> unlocked tooltip opens.
    triggerProps.onMouseEnter({ currentTarget: fakeEl } as never);
    assert.equal(getWindowTooltipPointerHit().source, "ui:test:unmount_row");
    advanceWindowTooltipForTest(0.35);
    assert.equal(isWindowTooltipOpen(), true);
    assert.equal(isWindowTooltipLocked(), false);

    // 2. Simulate trigger unmounting without onMouseLeave (e.g. clicking list row navigates).
    fakeEl.isConnected = false;
    const stillConnected = checkWindowTooltipTriggerConnected();
    assert.equal(stillConnected, false, "watchdog must detect disconnected trigger");
    assert.equal(getWindowTooltipPointerHit().source, "", "pointerHit.source must clear immediately");
    assert.equal(isWindowTooltipOpen(), false, "unlocked orphaned tooltip must close immediately");

    // 3. Pending hover whose trigger disconnects before 0.3s must never open on subsequent ticks.
    const fakeEl2 = {
      isConnected: true,
      getBoundingClientRect: () => ({ left: 100, top: 120, right: 180, bottom: 148, width: 80, height: 28 }),
    };
    triggerProps.onMouseEnter({ currentTarget: fakeEl2 } as never);
    fakeEl2.isConnected = false;
    advanceWindowTooltipForTest(0.4);
    assert.equal(isWindowTooltipOpen(), false, "disconnected pending hover must never spawn orphan tooltip");

    // 4. Intentionally locked tooltip stays open even if trigger disconnects.
    const fakeEl3: FakeRectElementStub = {
      isConnected: true,
      getBoundingClientRect: () => makeDomRect({ left: 100, top: 120, right: 180, bottom: 148 }),
    };
    openWindowTooltipImmediate(
      "ui:test:locked_row",
      100,
      148,
      buildInlineTooltip("ui:test:locked_row", "Pinned Card", "Locked content."),
      toElementStub(fakeEl3),
    );
    assert.equal(isWindowTooltipLocked(), true);
    fakeEl3.isConnected = false;
    checkWindowTooltipTriggerConnected();
    assert.equal(isWindowTooltipOpen(), true, "locked tooltip must remain open when trigger unmounts");
    closeAllWindowTooltips();
  });
});

describe("W22-WEB-P1-05 — Smart pointerEvents gating & avoidRects tablist clearance", () => {
  const renderCardHtml = (
    view: {
      readonly key: string;
      readonly title: string;
      readonly subtitle: string | null;
      readonly body_markup: string;
      readonly breakdown: null;
      readonly wiki_slug: string | null;
    },
    locked: boolean,
  ): string => {
    const chain = new TooltipChain<typeof view>();
    if (locked) {
      chain.openKeyboard(view.key, view);
    } else {
      chain.advance(0.3, { level: -1, source: view.key, content: view });
    }
    return renderToStaticMarkup(
      createElement(TooltipLayer, {
        chain,
        version: chain.version,
        anchor: { x: 240, y: 180 },
        portal: false,
        onPointerLevelChange: () => undefined,
        onPressWord: () => undefined,
        onLevelClick: () => undefined,
        onCloseTop: () => undefined,
        onCloseAll: () => undefined,
        onOpenWiki: () => undefined,
      }),
    );
  };

  it("sets pointerEvents: none on unlocked informational tooltips and preserves pointerEvents: auto on interactive or locked tooltips", () => {
    const infoView = {
      key: "ui:sect:kpi:treasury",
      title: "Treasury",
      subtitle: null,
      body_markup: "Liquid Spirit Stones held by this sect.",
      breakdown: null,
      wiki_slug: null,
    };
    assert.equal(hasTooltipInteractiveContent(false, infoView, parseMarkup(infoView.body_markup)), false);
    const unlockedInfoHtml = renderCardHtml(infoView, false);
    assert.ok(unlockedInfoHtml.includes("pointer-events:none"), "unlocked informational tooltip must pass clicks through");
    assert.ok(unlockedInfoHtml.includes('data-interactive="false"'));

    // Locking an informational tooltip flips pointerEvents back to auto so close button works.
    assert.equal(hasTooltipInteractiveContent(true, infoView, parseMarkup(infoView.body_markup)), true);
    const lockedInfoHtml = renderCardHtml(infoView, true);
    assert.ok(lockedInfoHtml.includes("pointer-events:auto"), "locked tooltip must accept pointer events");
    assert.ok(lockedInfoHtml.includes('data-interactive="true"'));

    // Unlocked tooltip with wiki_slug preserves pointerEvents: auto for Open in wiki hover-retention.
    const wikiView = { ...infoView, key: "dao:sword_1", wiki_slug: "dao:sword_1" };
    assert.equal(hasTooltipInteractiveContent(false, wikiView, parseMarkup(wikiView.body_markup)), true);
    const unlockedWikiHtml = renderCardHtml(wikiView, false);
    assert.ok(unlockedWikiHtml.includes("pointer-events:auto"), "unlocked tooltip with wiki_slug must retain pointerEvents: auto");
    assert.ok(unlockedWikiHtml.includes('data-testid="tooltip-wiki-0"'));

    // Unlocked tooltip with nested [[link]] preserves pointerEvents: auto for link hover-retention.
    const linkedView = {
      ...infoView,
      key: "p1",
      body_markup: "Disciple of [[sect:s1|Lạc Hà Tông]].",
      wiki_slug: null,
    };
    assert.equal(hasTooltipInteractiveContent(false, linkedView, parseMarkup(linkedView.body_markup)), true);
    const unlockedLinkedHtml = renderCardHtml(linkedView, false);
    assert.ok(unlockedLinkedHtml.includes("pointer-events:auto"), "unlocked tooltip with [[link]] must retain pointerEvents: auto");

    // Self-referential [[key|Self]] renders as plain span -> stays pointerEvents: none while unlocked.
    const selfLinkView = { ...infoView, key: "p1", body_markup: "Refers to [[p1|Self]].", wiki_slug: null };
    assert.equal(hasTooltipInteractiveContent(false, selfLinkView, parseMarkup(selfLinkView.body_markup)), false);
  });

  it("collects trigger and nearby [role=tablist] rects into avoidRects and positions cards clear of tab strips", () => {
    const tablistRect = { left: 100, top: 136, right: 560, bottom: 170 };
    const triggerRect = { left: 120, top: 96, right: 240, bottom: 130 };
    const fakeTablist: FakeRectElementStub = {
      isConnected: true,
      getBoundingClientRect: () => makeDomRect(tablistRect),
    };
    const fakeScope = toTablistContainerStub([fakeTablist]);
    const fakeTrigger: FakeRectElementStub = {
      isConnected: true,
      getBoundingClientRect: () => makeDomRect(triggerRect),
      closest: (sel: string) => (sel === '[role="tablist"]' ? null : fakeScope),
    };

    const rects = collectTriggerAvoidRects(toElementStub(fakeTrigger));
    assert.equal(rects.length, 2, "must collect both trigger rect and nearby tablist rect");
    assert.deepEqual(rects[0], triggerRect);
    assert.deepEqual(rects[1], tablistRect);

    // Hovering via createTooltipTriggerProps stores avoidRects inside WindowTooltipPortal.
    closeAllWindowTooltips();
    const triggerProps = createTooltipTriggerProps({
      entityKey: "ui:test:kpi_above_tabs",
      inlineFallback: buildInlineTooltip("ui:test:kpi_above_tabs", "KPI", "Above tabs"),
    });
    triggerProps.onMouseEnter({ currentTarget: fakeTrigger } as never);
    assert.equal(getWindowTooltipAvoidRects().length, 2);
    closeAllWindowTooltips();

    // computeCardPosition must place the card clear of BOTH triggerRect and tablistRect.
    const pos = computeCardPosition({ x: 120, y: 130 }, 0, 140, null, rects);
    const overlapsTablist =
      pos.left < tablistRect.right &&
      pos.left + 312 > tablistRect.left &&
      pos.top < tablistRect.bottom &&
      pos.top + 140 > tablistRect.top;
    const overlapsTrigger =
      pos.left < triggerRect.right &&
      pos.left + 312 > triggerRect.left &&
      pos.top < triggerRect.bottom &&
      pos.top + 140 > triggerRect.top;
    assert.equal(overlapsTablist, false, `card at (${pos.left},${pos.top}) must not overlap tablist`);
    assert.equal(overlapsTrigger, false, `card at (${pos.left},${pos.top}) must not overlap trigger`);
  });
});

describe("W22-WEB-P1-06 — Disabled <button> tooltip wrap AST audit & Lane hygiene", () => {
  it("has 0 disabled <button> elements with direct tooltip spreads or native title= across all 24 owned TSX files", () => {
    const violations: string[] = [];

    for (const rel of OWNED_WRAP_FILES) {
      const fullPath = path.join(SRC, rel);
      const sourceText = fs.readFileSync(fullPath, "utf8");
      const sf = ts.createSourceFile(fullPath, sourceText, ts.ScriptTarget.ES2022, true, ts.ScriptKind.TSX);
      let wrappedSpanTipCount = 0;

      const visit = (node: ts.Node): void => {
        if (ts.isJsxOpeningElement(node) || ts.isJsxSelfClosingElement(node)) {
          const tag = node.tagName.getText(sf);
          const attrs = node.attributes.properties;
          if (tag === "span") {
            for (const prop of attrs) {
              if (ts.isJsxSpreadAttribute(prop)) {
                const exprText = prop.expression.getText(sf);
                if (/(?:tip|Tip|createTooltipTriggerProps|useTooltipTrigger)/i.test(exprText)) {
                  wrappedSpanTipCount += 1;
                }
              }
            }
          }
          if (tag === "button") {
            let hasDisabled = false;
            let directTipExpr: string | null = null;
            let hasTitle = false;
            for (const prop of attrs) {
              if (ts.isJsxAttribute(prop)) {
                const name = prop.name.getText(sf);
                if (name === "disabled") hasDisabled = true;
                if (name === "title") hasTitle = true;
                if (name === "onMouseEnter" || name === "onMouseLeave") {
                  directTipExpr = name;
                }
              } else if (ts.isJsxSpreadAttribute(prop)) {
                const exprText = prop.expression.getText(sf);
                if (/(?:tip|Tip|createTooltipTriggerProps|useTooltipTrigger)/i.test(exprText)) {
                  directTipExpr = exprText;
                }
              }
            }
            if (hasDisabled && (directTipExpr !== null || hasTitle)) {
              const lc = sf.getLineAndCharacterOfPosition(node.getStart(sf));
              violations.push(
                `${rel}:${lc.line + 1} disabled <button> has ${hasTitle ? "title=" : directTipExpr}`,
              );
            }
          }
        }
        ts.forEachChild(node, visit);
      };
      visit(sf);
      assert.ok(wrappedSpanTipCount > 0, `${rel} must wrap disabled button tooltips in a non-disabled <span>`);
    }

    assert.deepEqual(violations, [], `Disabled <button> direct tooltip violations:\n${violations.join("\n")}`);
  });

  it("enforces strict Wave 22 hygiene (0 CR, <= 600 LOC, 0 as any, 0 raw colors, 0 three imports) on all 29 owned files", () => {
    const allOwned = [...OWNED_CORE_FILES, ...OWNED_WRAP_FILES];
    for (const rel of allOwned) {
      const full = path.join(SRC, rel);
      const rawBytes = fs.readFileSync(full);
      assert.equal(rawBytes.includes(13), false, `${rel} must contain 0 CR bytes`);
      const text = rawBytes.toString("utf8");
      const lines = text.split("\n").length;
      assert.ok(lines <= 600, `${rel} has ${lines} LOC (limit 600)`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must contain 0 'as any'`);
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(text), false, `${rel} must contain 0 raw hex colors`);
      assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(text), false, `${rel} must contain 0 raw rgb/hsl colors`);
      assert.equal(/from\s+["']three["']/.test(text), false, `${rel} must not import three`);
    }
  });
});
