/**
 * T-112 (`RC-067`, `RC-070`): LIFO Escape stack, ranked focus traps, sub-modal frame markup, and the
 * z-index ladder. Real key/focus behaviour is covered in Chromium by `wave29_modal_focus.spec.ts`.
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
    if (/^\.\.?\//.test(specifier) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) return nextResolve(pathToFileURL(candidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (!url.startsWith("file:") || !url.endsWith(".tsx")) return nextLoad(url, context);
    const fileName = fileURLToPath(url);
    const { outputText } = ts.transpileModule(fs.readFileSync(fileName, "utf8"), {
      fileName,
      compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
    });
    return { format: "module", source: outputText, shortCircuit: true };
  },
});

const SRC = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../src");
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");
const {
  MAP_CONTEXT_TRAP_RANK,
  SHELL_OVERLAY_TRAP_RANK,
  WINDOW_MODAL_TRAP_RANK,
  hasOpenModalEscLayer,
  insertTrapByRank,
  pushModalEscLayer,
  unwindTopModalEscLayer,
} = await import("../src/ui/overlays/modal_focus.js");
const { CompanionAdvanceModal, NatalDecisionModal } = await import("../src/ui/windows/beasts/BeastsModals.js");
const { RosewoodModalFrame } = await import("../src/ui/components/RosewoodModalFrame.js");

describe("Wave 29 T-112: Escape stack and ranked focus traps", () => {
  it("dismisses exactly one layer per Escape, newest first", () => {
    const closed: string[] = [];
    assert.equal(unwindTopModalEscLayer(), false);
    const offA = pushModalEscLayer(() => { closed.push("a"); offA(); });
    const offB = pushModalEscLayer(() => { closed.push("b"); offB(); });
    assert.equal(unwindTopModalEscLayer(), true);
    assert.deepEqual(closed, ["b"]);
    assert.equal(unwindTopModalEscLayer(), true);
    assert.deepEqual(closed, ["b", "a"]);
    assert.equal(hasOpenModalEscLayer(), false);
  });

  it("consumes Escape without skipping a layer that refuses to close, and unregisters out of order", () => {
    const closed: string[] = [];
    const offLower = pushModalEscLayer(() => closed.push("lower"));
    const offBusy = pushModalEscLayer(() => undefined);
    assert.equal(unwindTopModalEscLayer(), true);
    assert.deepEqual(closed, [], "a busy sub-modal must not leak Escape to the layer below");
    offLower();
    offLower();
    assert.equal(hasOpenModalEscLayer(), true);
    offBusy();
    assert.equal(hasOpenModalEscLayer(), false);
  });

  it("keeps higher-ranked traps on top while staying LIFO within a rank", () => {
    const stack: { rank: number; id: string }[] = [];
    for (const entry of [{ rank: 0, id: "sub1" }, { rank: 1, id: "event" }, { rank: 0, id: "sub2" }, { rank: 1, id: "settings" }]) {
      insertTrapByRank(stack, entry);
    }
    assert.deepEqual(stack.map((e) => e.id), ["sub1", "sub2", "event", "settings"]);
  });

  it("keeps the map context menu under any sub-modal, whichever opened last", () => {
    const stack: { rank: number; id: string }[] = [];
    for (const [id, rank] of [["event", SHELL_OVERLAY_TRAP_RANK], ["sub", WINDOW_MODAL_TRAP_RANK], ["map", MAP_CONTEXT_TRAP_RANK]] as const) {
      insertTrapByRank(stack, { id, rank });
    }
    assert.deepEqual(stack.map((e) => e.id), ["map", "sub", "event"]);
    assert.ok(readSrc("ui/overlays/MapContextMenu.tsx").includes("rank: MAP_CONTEXT_TRAP_RANK"));
  });

  it("routes Wiki, Inventory, and traveler popups through the shared Escape stacks", () => {
    const wiki = readSrc("ui/windows/wiki/WikiChapterTabs.tsx");
    const inventory = readSrc("ui/windows/inventory/InventoryDetailVerbs.tsx");
    for (const src of [wiki, inventory]) {
      assert.ok(src.includes("useModalEscLayer(() => {"));
      assert.equal(src.includes('addEventListener("keydown"'), false);
      assert.equal(src.includes("isCoveredByHigherSurface"), false, "both live inside the drawer that guard reports as covering");
    }
    assert.ok(inventory.includes('armed !== null || chooser !== "none");'), "only armed while a confirm or chooser is open");
    const traveler = readSrc("ui/hud/TravelerClusterPopover.tsx");
    assert.ok(traveler.includes("registerHudPopoverEsc(ESC_ID, 71, onClose)"));
    assert.ok(traveler.includes("if (isCoveredByHigherSurface() || hasOpenModalEscLayer() || !isTopHudPopoverEsc(ESC_ID)) return;"));
  });

  it("stands the O / P hotkeys and mouse Back / Forward down under a sub-modal", () => {
    const src = readSrc("ui/shell/shell_nav_effects.ts");
    assert.match(src, /const blockedByModal =[^;]*\bhasOpenModalEscLayer\(\)/);
    assert.match(src, /if \(!winRef\.current\.visible[^)]*hasOpenModalEscLayer\(\)\) return;/);
  });
});

describe("Wave 29 T-112: shell Escape order, frame markup, and z-index ladder", () => {
  it("checks defaultPrevented before any routing and unwinds sub-modals before the fight/window router", () => {
    const src = readSrc("ui/hud/use_shell_hotkeys.ts");
    const order = [
      "if (ev.defaultPrevented) return;",
      "resolveWindowNavShortcut(ev)",
      "if (handleEscapeBlurFirst(ev))",
      "if (!unwindTopModalEscLayer())",
      '"ttd:fight-esc"',
      "const outcome = routeEsc(",
    ].map((token) => src.indexOf(token));
    assert.ok(order.every((at, i) => at > (order[i - 1] ?? 0)), `wrong order: ${order.join(",")}`);
    assert.equal(src.includes("refining-result-card"), false, "dead result-card probe must stay removed");
  });

  it("names every frame by its visible title and honours the alertdialog role", () => {
    const html = renderToStaticMarkup(
      createElement(RosewoodModalFrame, { width: 440, title: "Leave Sect", testId: "t", role: "alertdialog", portal: true, onClose: () => undefined, children: null }),
    );
    const labelId = /role="alertdialog" aria-labelledby="([^"]+)"/.exec(html)?.[1];
    assert.ok(labelId !== undefined);
    assert.ok(html.includes(`<strong id="${labelId}"`));
    assert.ok(html.includes("var(--ttd-z-window-modal, 80)"));
    assert.ok(html.includes("max-height:calc(100vh - 48px)"));
  });

  it("routes every window sub-modal through the portaled frame with no private Escape listener", () => {
    for (const [rel, frames] of [
      ["ui/windows/beasts/BeastsModals.tsx", 2],
      ["ui/windows/refining/RefiningOutcomeModal.tsx", 1],
      ["ui/windows/talismans/TalismanConfirmSealModal.tsx", 1],
      ["ui/windows/succession/KeepWatchingModal.tsx", 1],
      ["ui/windows/sect/SectActionDialogs.tsx", 1],
    ] as const) {
      const src = readSrc(rel);
      assert.equal(src.match(/<RosewoodModalFrame\s+width=\{440\}[^>]*?\bportal\b|<RosewoodModalFrame\s+portal\b/gs)?.length, frames, rel);
      assert.equal(src.includes('addEventListener("keydown"'), false, `${rel} must leave Escape to the shell`);
      assert.equal(src.includes('position: "fixed"'), false, `${rel} must not paint its own backdrop`);
    }
  });

  it("locks × and Cancel of a paying sub-modal while its command is in flight", () => {
    const noop = (): void => undefined;
    const disabledButtons = (busy: boolean, html: (busy: boolean) => string): number => html(busy).match(/<button[^>]*\bdisabled=""/g)?.length ?? 0;
    const natal = (busy: boolean): string => renderToStaticMarkup(createElement(NatalDecisionModal, {
      spec: { kind: "natal_unbind_release", beastId: "b1", beastName: "Huyền Quy" }, lang: "en", busy,
      onCancel: noop, onBind: noop, onPeacefulUnbind: noop, onSeverRelease: noop,
    }));
    const advance = (busy: boolean): string => renderToStaticMarkup(createElement(CompanionAdvanceModal, {
      kind: "beast", targetName: "Huyền Quy", selectedCounts: {}, materials: [], lang: "en", busy, onAdjust: noop, onClose: noop, onConfirm: noop,
    }));
    for (const html of [natal, advance]) {
      assert.match(html(true), /<button[^>]*disabled=""[^>]*aria-label="Close"/);
      assert.match(html(true), /<button[^>]*(?:disabled=""[^>]*modal-cancel|modal-cancel[^>]*disabled="")/);
      assert.doesNotMatch(html(false), /<button[^>]*disabled=""[^>]*aria-label="Close"/);
      assert.equal(disabledButtons(true, html), html(true).match(/<button/g)?.length, "nothing stays clickable");
    }
    assert.ok(readSrc("ui/windows/talismans/TalismanConfirmSealModal.tsx").includes("closeDisabled={busy}"));
    assert.equal(readSrc("ui/windows/sect/SectActionDialogs.tsx").includes("closeDisabled"), false, "leaving a sect can always be backed out of");
  });

  it("pins the corner ornaments beside the scrolling body, not inside it", () => {
    const html = renderToStaticMarkup(
      createElement(RosewoodModalFrame, { width: 440, title: "T", testId: "t", portal: true, showCorners: true, onClose: () => undefined, children: "BODY" }),
    );
    assert.match(html, /<div class="ttd-parchment-window"[^>]*overflow-y:auto[^>]*>BODY<\/div><img [^>]*ttd-kit-corner-tl/);
  });

  it("stacks window modals and focus comparison between the map menu and event overlays", () => {
    const css = readSrc("theme/rosewood.css");
    const z = (name: string): number => Number(new RegExp(`--ttd-z-${name}:\\s*(\\d+)`).exec(css)?.[1]);
    assert.equal(z("focus-comparison"), 73);
    const ladder = ["fullscreen", "map-context", "window-modal", "focus-comparison", "perk-picker", "event-modal"].map(z);
    assert.ok(ladder.every((v, i) => i === 0 || v > ladder[i - 1]!), ladder.join(" < "));
  });
});
