/**
 * Wave 23b Regression Test Suite — `R23-WEB-P1-01` & `R23-LP04-P1-01`.
 *
 * Covers:
 * - `R23-WEB-P1-01`: Non-modal `[role="dialog"][aria-modal="false"]` (`GodModeDrawer`, `PlacesPanelOverlay`)
 *   must NOT trigger `hasBlockingFightOverlay()`, `hasBlockingDaoOverlay()`, or `hasBlockingWikiOverlay()`,
 *   while true modals (`[role="dialog"][aria-modal="true"]`, bare `[role="dialog"]`, `[role="alertdialog"]`,
 *   `settings-modal`, `overlay-game_menu`, `overlay-event_modal`) still block cleanly.
 * - `R23-LP04-P1-01`: Observer Mode sets `data-observer-mode="true"` on `:root` (`<html>`), `.ttd-shell`,
 *   `window-host-drawer`, and `overlay-places_panel`, raising `--ttd-window-top` to `>= 120px` (`122px`)
 *   so both `Places (P)` and `WindowHost` drawers (e.g. `Wiki (F1)`) clear `ObserverClockBar` (`y: 78..116px`)
 *   while retaining clean bottom clearance above `MapBottomBar` at both `1920x1080` and `1280x720`.
 * - Static hygiene: 0 CR bytes, `<= 600` LOC, 0 `as any`, 0 raw hex/rgb/hsl outside `theme/**`.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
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
    if (url.startsWith("file:") && url.endsWith(".css")) {
      return { format: "module", source: "export {};", shortCircuit: true };
    }
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const filePath = fileURLToPath(url);
      let raw = fs.readFileSync(filePath, "utf8");
      if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
        raw = raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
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
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

const {
  FIGHT_MODAL_BLOCKER_SELECTOR,
  hasBlockingFightOverlay,
} = await import("../src/ui/windows/fight/fight_screen_helpers.js");
const {
  DAO_MODAL_BLOCKER_SELECTOR,
  hasBlockingDaoOverlay,
} = await import("../src/ui/windows/dao_do/dao_screen_helpers.js");
const {
  WIKI_MODAL_BLOCKER_SELECTOR,
  hasBlockingWikiOverlay,
} = await import("../src/ui/windows/wiki/route.js");
const { MODAL_BLOCKER_SELECTOR } = await import("../src/render/map/map_input.js");

type FakeAttrs = Readonly<Record<string, string>>;

/** Evaluates a single attribute-only compound selector with `:not([attr="val"])` clauses against a simulated element. */
function matchesCompoundSelector(attrs: FakeAttrs, compound: string): boolean {
  const tokenRe = /:not\(\[([^=\]]+)="([^"]*)"\]\)|\[([^=\]]+)="([^"]*)"\]/g;
  let matchedAny = false;
  let consumed = "";
  let m: RegExpExecArray | null;
  while ((m = tokenRe.exec(compound)) !== null) {
    matchedAny = true;
    consumed += m[0];
    if (m[1] !== undefined) {
      if (attrs[m[1]] === m[2]) return false;
    } else if (m[3] !== undefined) {
      if (attrs[m[3]] !== m[4]) return false;
    }
  }
  assert.equal(consumed, compound.trim(), `Unsupported selector token in test matcher: "${compound}"`);
  return matchedAny;
}

/** Evaluates a comma-separated CSS selector list against simulated DOM elements. */
function withFakeDom<T>(elements: readonly FakeAttrs[], fn: () => T): T {
  const prevDoc = (globalThis as { document?: unknown }).document;
  (globalThis as { document?: unknown }).document = {
    querySelector(selector: string): FakeAttrs | null {
      const branches = selector.split(",").map((s) => s.trim()).filter((s) => s.length > 0);
      for (const el of elements) {
        if (branches.some((branch) => matchesCompoundSelector(el, branch))) {
          return el;
        }
      }
      return null;
    },
  };
  try {
    return fn();
  } finally {
    if (prevDoc === undefined) delete (globalThis as { document?: unknown }).document;
    else (globalThis as { document?: unknown }).document = prevDoc;
  }
}

function walkFiles(dir: string, out: string[] = []): string[] {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walkFiles(full, out);
    else if (entry.isFile() && /\.(?:ts|tsx)$/.test(entry.name)) out.push(full);
  }
  return out;
}

const MODIFIED_PROD_FILES = [
  "ui/windows/fight/fight_screen_helpers.ts",
  "ui/windows/dao_do/dao_screen_helpers.ts",
  "ui/windows/wiki/route.tsx",
  "theme/rosewood.css",
  "App.tsx",
  "ui/shell/ShellWindowHosts.tsx",
  "ui/overlays/PlacesPanelOverlay.tsx",
  "ui/overlays/PlacesLedgerList.tsx",
] as const;

describe("R23-WEB-P1-01: Non-modal aria-modal=\"false\" drawers do not freeze Fight, lock Dao Do, or block Wiki F1", () => {
  const godModeEl: FakeAttrs = {
    role: "dialog",
    "aria-modal": "false",
    "data-testid": "overlay-god_mode",
  };
  const placesEl: FakeAttrs = {
    role: "dialog",
    "aria-modal": "false",
    "data-testid": "overlay-places_panel",
  };
  const trueModalEl: FakeAttrs = {
    role: "dialog",
    "aria-modal": "true",
    "data-testid": "overlay-event_modal",
  };
  const bareDialogEl: FakeAttrs = {
    role: "dialog",
    "data-testid": "observer-watchlist-popover",
  };
  const alertDialogEl: FakeAttrs = {
    role: "alertdialog",
  };
  const settingsModalEl: FakeAttrs = {
    "data-testid": "settings-modal",
  };
  const daoMasteryPopoverEl: FakeAttrs = {
    role: "dialog",
    "data-testid": "dao-mastery-popover",
  };
  const daoWayGlimpseEl: FakeAttrs = {
    role: "dialog",
    "data-testid": "way-glimpse-modal",
  };

  it("excludes [aria-modal=\"false\"] across Fight, Dao Do, Wiki, and Map modal blocker selectors", () => {
    for (const [label, sel] of [
      ["FIGHT_MODAL_BLOCKER_SELECTOR", FIGHT_MODAL_BLOCKER_SELECTOR],
      ["DAO_MODAL_BLOCKER_SELECTOR", DAO_MODAL_BLOCKER_SELECTOR],
      ["WIKI_MODAL_BLOCKER_SELECTOR", WIKI_MODAL_BLOCKER_SELECTOR],
      ["MODAL_BLOCKER_SELECTOR", MODAL_BLOCKER_SELECTOR],
    ] as const) {
      assert.ok(
        sel.includes('[role="dialog"]:not([aria-modal="false"])'),
        `${label} must exclude [aria-modal="false"] dialogs`,
      );
    }
  });

  it("hasBlockingFightOverlay ignores non-modal GodModeDrawer/Places while blocking on true modals", () => {
    assert.equal(withFakeDom([], () => hasBlockingFightOverlay()), false);
    assert.equal(withFakeDom([godModeEl], () => hasBlockingFightOverlay()), false);
    assert.equal(withFakeDom([placesEl], () => hasBlockingFightOverlay()), false);
    assert.equal(withFakeDom([godModeEl, placesEl], () => hasBlockingFightOverlay()), false);

    assert.equal(withFakeDom([trueModalEl], () => hasBlockingFightOverlay()), true);
    assert.equal(withFakeDom([godModeEl, trueModalEl], () => hasBlockingFightOverlay()), true);
    assert.equal(withFakeDom([bareDialogEl], () => hasBlockingFightOverlay()), true);
    assert.equal(withFakeDom([alertDialogEl], () => hasBlockingFightOverlay()), true);
    assert.equal(withFakeDom([settingsModalEl], () => hasBlockingFightOverlay()), true);
  });

  it("hasBlockingDaoOverlay ignores non-modal GodModeDrawer/Places & Dao popovers while blocking on true modals", () => {
    assert.equal(withFakeDom([], () => hasBlockingDaoOverlay()), false);
    assert.equal(withFakeDom([godModeEl], () => hasBlockingDaoOverlay()), false);
    assert.equal(withFakeDom([placesEl], () => hasBlockingDaoOverlay()), false);
    assert.equal(withFakeDom([daoMasteryPopoverEl], () => hasBlockingDaoOverlay()), false);
    assert.equal(withFakeDom([daoWayGlimpseEl], () => hasBlockingDaoOverlay()), false);
    assert.equal(withFakeDom([godModeEl, daoMasteryPopoverEl], () => hasBlockingDaoOverlay()), false);

    assert.equal(withFakeDom([trueModalEl], () => hasBlockingDaoOverlay()), true);
    assert.equal(withFakeDom([godModeEl, trueModalEl], () => hasBlockingDaoOverlay()), true);
    assert.equal(withFakeDom([bareDialogEl], () => hasBlockingDaoOverlay()), true);
    assert.equal(withFakeDom([alertDialogEl], () => hasBlockingDaoOverlay()), true);
    assert.equal(withFakeDom([settingsModalEl], () => hasBlockingDaoOverlay()), true);
  });

  it("hasBlockingWikiOverlay ignores non-modal GodModeDrawer/Places while blocking F1 on true modals", () => {
    assert.equal(withFakeDom([], () => hasBlockingWikiOverlay()), false);
    assert.equal(withFakeDom([godModeEl], () => hasBlockingWikiOverlay()), false);
    assert.equal(withFakeDom([placesEl], () => hasBlockingWikiOverlay()), false);
    assert.equal(withFakeDom([godModeEl, placesEl], () => hasBlockingWikiOverlay()), false);

    assert.equal(withFakeDom([trueModalEl], () => hasBlockingWikiOverlay()), true);
    assert.equal(withFakeDom([godModeEl, trueModalEl], () => hasBlockingWikiOverlay()), true);
    assert.equal(withFakeDom([bareDialogEl], () => hasBlockingWikiOverlay()), true);
    assert.equal(withFakeDom([alertDialogEl], () => hasBlockingWikiOverlay()), true);
    assert.equal(withFakeDom([settingsModalEl], () => hasBlockingWikiOverlay()), true);
    assert.equal(withFakeDom([{ "data-testid": "overlay-perk_picker" }], () => hasBlockingWikiOverlay()), true);
    assert.equal(withFakeDom([{ "data-testid": "overlay-game_menu" }], () => hasBlockingWikiOverlay()), true);
    assert.equal(withFakeDom([{ "data-testid": "overlay-title_new_game" }], () => hasBlockingWikiOverlay()), true);
  });

  it("has zero remaining bare [role=\"dialog\"] modal-blocker queries across all of v2/apps/web/src", () => {
    const bareDialogBlockerRe = /\[role="dialog"\](?!:not\(\[aria-modal="false"\]\))/;
    const offenders: string[] = [];
    for (const file of walkFiles(SRC)) {
      const rel = path.relative(SRC, file).replace(/\\/g, "/");
      // tooltip_layout.ts uses .closest(..., [role="dialog"], ...) to find the enclosing container, not a modal blocker.
      if (rel === "ui/tooltip/tooltip_layout.ts") continue;
      const content = fs.readFileSync(file, "utf8");
      if (bareDialogBlockerRe.test(content)) {
        offenders.push(rel);
      }
    }
    assert.deepEqual(offenders, [], `Found bare [role="dialog"] selector(s): ${offenders.join(", ")}`);
  });
});

describe("R23-LP04-P1-01: Observer Mode offsets --ttd-window-top cleanly below ObserverClockBar (y=78..116)", () => {
  it("overrides --ttd-window-top >= 120px when [data-observer-mode=\"true\"] and clears ObserverClockBar + MapBottomBar", () => {
    const rosewood = readSrc("theme/rosewood.css");
    const cloneCss = readSrc("theme/panel_v1_clone.css");

    const baseTopMatch = /--ttd-window-top:\s*(\d+)px;/.exec(rosewood);
    assert.ok(baseTopMatch !== null, "rosewood.css must define default --ttd-window-top");
    const defaultTopPx = Number(baseTopMatch[1]);
    assert.equal(defaultTopPx, 84, "default mortal --ttd-window-top must remain 84px");

    const obsRuleMatch =
      /:root\[data-observer-mode="true"\],\s*\[data-observer-mode="true"\]\s*\{([^}]*)\}/.exec(rosewood);
    assert.ok(obsRuleMatch !== null, "rosewood.css must declare :root[data-observer-mode=\"true\"], [data-observer-mode=\"true\"] rule");
    const obsTopMatch = /--ttd-window-top:\s*(\d+)px;/.exec(obsRuleMatch[1] ?? "");
    assert.ok(obsTopMatch !== null, "Observer Mode rule must override --ttd-window-top");
    const observerTopPx = Number(obsTopMatch[1]);

    // ObserverClockBar occupies y: 78..116px (dev: 108..146px).
    const OBSERVER_CLOCK_BOTTOM_PX = 116;
    const DEV_STRIP_OFFSET_PX = 32;
    const DRAWER_BOTTOM_CLEARANCE_PX = 134;
    assert.ok(observerTopPx >= 120, `Observer --ttd-window-top (${observerTopPx}px) must be >= 120px`);
    assert.ok(
      observerTopPx - OBSERVER_CLOCK_BOTTOM_PX >= 6,
      `Observer --ttd-window-top (${observerTopPx}px) must leave >= 6px clearance below ObserverClockBar (${OBSERVER_CLOCK_BOTTOM_PX}px)`,
    );
    assert.ok(
      observerTopPx + DEV_STRIP_OFFSET_PX > 146,
      "Observer + dev strip top must clear dev-mode ObserverClockBar (108..146px)",
    );

    // Places dock & WindowHost drawers both consume var(--ttd-window-top, 84px) and bottom: 134px.
    const placesDockMatch = /\.ttd-places-dock\s*\{([^}]*)\}/.exec(cloneCss);
    assert.ok(placesDockMatch !== null);
    assert.ok(
      (placesDockMatch[1] ?? "").includes("calc(var(--ttd-window-top, 84px) + var(--ttd-dev-strip-offset, 0px))"),
      ".ttd-places-dock must consume --ttd-window-top",
    );
    assert.ok((placesDockMatch[1] ?? "").includes(`bottom: ${DRAWER_BOTTOM_CLEARANCE_PX}px;`), ".ttd-places-dock must keep 134px bottom clearance");

    // Verify unobstructed geometry at both 1920x1080 and 1280x720 (MapBottomBar ~68px@1080p + 16px bottom = 84px; ~98px@720p + 8px bottom = 106px).
    for (const [vh, minHeight, bottomBarTopOffset] of [
      [1080, 800, 96],
      [720, 440, 114],
    ] as const) {
      const panelHeight = vh - observerTopPx - DRAWER_BOTTOM_CLEARANCE_PX;
      const panelBottomY = vh - DRAWER_BOTTOM_CLEARANCE_PX;
      const mapBottomBarTopY = vh - bottomBarTopOffset;
      assert.ok(panelHeight >= minHeight, `Expected drawer height >= ${minHeight}px at ${vh}p, got ${panelHeight}px`);
      assert.ok(
        panelBottomY < mapBottomBarTopY,
        `Drawer bottom (${panelBottomY}px) must stay strictly above MapBottomBar (${mapBottomBarTopY}px) at ${vh}p`,
      );
    }

    // Rule must appear after :root declaration so source order and specificity both win.
    assert.ok(
      rosewood.indexOf(':root[data-observer-mode="true"]') > rosewood.indexOf("--ttd-window-top: 84px;"),
      "Observer Mode rule must come after :root default in rosewood.css",
    );
  });

  it("wires data-observer-mode across App.tsx, ShellWindowHosts.tsx, and PlacesPanelOverlay.tsx with 720p overflow safety", () => {
    const appSrc = readSrc("App.tsx");
    assert.ok(
      appSrc.includes('document.documentElement.dataset.observerMode = observerModeActive ? "true" : "false"'),
      "App.tsx must mirror observerModeActive to html[data-observer-mode] so WindowHost & Places siblings inherit --ttd-window-top",
    );
    assert.ok(
      appSrc.includes('data-observer-mode={observerModeActive ? "true" : "false"}'),
      "App.tsx must set data-observer-mode on .ttd-shell",
    );

    const hostsSrc = readSrc("ui/shell/ShellWindowHosts.tsx");
    assert.ok(
      hostsSrc.includes('data-observer-mode={observerMode ? "true" : "false"}'),
      "ShellWindowHosts.tsx must set data-observer-mode on window-host-drawer",
    );
    assert.ok(
      hostsSrc.includes("var(--ttd-window-top, 84px)"),
      "ShellWindowHosts.tsx must anchor drawers via --ttd-window-top",
    );

    const placesSrc = readSrc("ui/overlays/PlacesPanelOverlay.tsx");
    assert.ok(
      placesSrc.includes('data-observer-mode={observerModeActive ? "true" : "false"}'),
      "PlacesPanelOverlay.tsx must set data-observer-mode on overlay-places_panel",
    );
    const placesCss = readSrc("ui/overlays/places_panel.css");
    assert.ok(
      placesCss.includes("@container (max-height: 640px)") && /\.ttd-places-detail > \* \{\s*flex-shrink: 0;/.test(placesCss),
      "Short Places panels must hand the ledger's space to the detail pane so neither plate nor footer clips",
    );

    const ledgerSrc = readSrc("ui/overlays/PlacesLedgerList.tsx");
    assert.ok(
      ledgerSrc.includes("minHeight: 96,"),
      "PlacesLedgerList well minHeight must allow clean 720p fit in Observer Mode",
    );
  });
});

describe("Wave 23b Hygiene: 0 CR bytes, <= 600 LOC, 0 as any, 0 raw colors outside theme/**", () => {
  it("enforces all static guardrails across every modified file", () => {
    for (const rel of MODIFIED_PROD_FILES) {
      const full = path.join(SRC, rel);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} must have 0 CR bytes`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeded 600 LOC (${loc})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must have 0 'as any'`);
      if (rel.startsWith("ui/")) {
        assert.equal(/from\s+["']three["']/.test(text), false, `${rel} must not import three`);
      }
      if (!rel.startsWith("theme/")) {
        const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must have 0 raw #hex`);
        assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(codeOnly), false, `${rel} must have 0 raw rgb/hsl`);
      }
    }
  });
});
