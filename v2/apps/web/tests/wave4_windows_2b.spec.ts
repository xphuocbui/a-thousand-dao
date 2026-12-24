import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2",
);

const PNG_FINDER = path.join(EVIDENCE_DIR, "wave4_character_finder.png");
const PNG_LEGENDS = path.join(EVIDENCE_DIR, "wave4_world_legends.png");
const PNG_GOD_MODE = path.join(EVIDENCE_DIR, "wave4_god_mode.png");
const PNG_OBSERVER = path.join(EVIDENCE_DIR, "wave4_observer.png");

const RAW_TOKEN_RE = /\{[a-zA-Z_][a-zA-Z0-9_]*\}/;
const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

const WAVE4B_WINDOWS = [
  { kind: "tribulation", surface: "full_screen", title: "Heavenly Tribulation" },
  { kind: "succession", surface: "full_screen", title: "Succession" },
  { kind: "character_finder", surface: "panel", title: "Character Finder" },
  { kind: "codex", surface: "panel", title: "Codex" },
  { kind: "economy", surface: "panel", title: "Economy" },
  { kind: "world_legends", surface: "panel", title: "World Legends" },
] as const;

const WAVE4B_OVERLAYS = [
  "god_mode",
  "observer_journal",
  "perk_picker",
  "places_panel",
  "map_context",
] as const;

declare global {
  interface Window {
    __ttdWorkerSpawnCount?: number;
    __ttdActiveWorkers?: number;
    __ttdTestHost4D?: {
      openWindow: (kind: string, surface: "panel" | "full_screen", title: string, subject?: string) => Promise<void>;
      closeWindow: () => void;
      openOverlay: (id: string, subject?: string, payload?: unknown) => void;
      closeOverlay: (id?: string) => void;
      testEscOutcome: (focus?: string) => string;
      getActiveOverlayIds: () => string[];
      getWindowKind: () => string | null;
      mountFocusComparisonSample: () => Promise<void>;
      unmountFocusComparisonSample: () => void;
      dispose: () => void;
    };
  }
}

async function installWave4DTestHost(page: Page): Promise<void> {
  await page.evaluate(async () => {
    type ReactMod = typeof import("react");
    type ReactDomMod = typeof import("react-dom/client");
    type WindowRegMod = typeof import("../src/ui/shell/window_registry.js");
    type OverlayRegMod = typeof import("../src/ui/shell/overlay_registry.js");
    type EscRouterMod = typeof import("../src/ui/shell/esc_router.js");
    type RuntimeMod = typeof import("../src/ui/components/window_runtime.js");
    type FocusMod = typeof import("../src/ui/components/FocusComparison.js");

    const resUrls = performance.getEntriesByType("resource").map((r) => r.name);
    const findUrl = (re: RegExp, fallback: string): string => {
      const hit = resUrls.find((u) => re.test(u));
      if (hit === undefined) return fallback;
      const p = new URL(hit);
      return `${p.pathname}${p.search}`;
    };

    const dynImport = (url: string): Promise<unknown> => import(/* @vite-ignore */ url);
    const reactMod = (await dynImport(
      findUrl(/\/node_modules\/\.vite\/deps\/react\.js(\?|$)/, "/node_modules/.vite/deps/react.js"),
    )) as { default?: ReactMod } & ReactMod;
    const React = reactMod.default ?? reactMod;
    const reactDomMod = (await dynImport(
      findUrl(
        /\/node_modules\/\.vite\/deps\/react-dom_client\.js(\?|$)/,
        "/node_modules/.vite/deps/react-dom_client.js",
      ),
    )) as { default?: ReactDomMod } & ReactDomMod;
    const ReactDOM = reactDomMod.default ?? reactDomMod;

    const { windowRegistry } = (await dynImport(
      findUrl(/\/src\/ui\/shell\/window_registry\.ts(\?|$)/, "/src/ui/shell/window_registry.ts"),
    )) as WindowRegMod;
    const { overlayRegistry } = (await dynImport(
      findUrl(/\/src\/ui\/shell\/overlay_registry\.ts(\?|$)/, "/src/ui/shell/overlay_registry.ts"),
    )) as OverlayRegMod;
    const { routeEsc } = (await dynImport(
      findUrl(/\/src\/ui\/shell\/esc_router\.ts(\?|$)/, "/src/ui/shell/esc_router.ts"),
    )) as EscRouterMod;
    const { ensureWindowClient } = (await dynImport(
      findUrl(
        /\/src\/ui\/components\/window_runtime\.ts(\?|$)/,
        "/src/ui/components/window_runtime.ts",
      ),
    )) as RuntimeMod;
    const { FocusComparison } = (await dynImport(
      findUrl(
        /\/src\/ui\/components\/FocusComparison\.tsx(\?|$)/,
        "/src/ui/components/FocusComparison.tsx",
      ),
    )) as FocusMod;

    await ensureWindowClient();

    const mountNode = document.createElement("div");
    mountNode.id = "ttd-4d-test-host";
    mountNode.setAttribute("data-theme", "rosewood");
    const shell = document.querySelector(".ttd-shell") ?? document.body;
    shell.appendChild(mountNode);
    const root = ReactDOM.createRoot(mountNode);

    let activeWin: {
      kind: string;
      surface: "panel" | "full_screen";
      title: string;
      subject: string;
      Comp: React.ComponentType<{ subject: string; section: string; locked: boolean }>;
    } | null = null;
    let activeOverlays: Array<{ id: string; subject: string; payload: unknown }> = [];
    let showFocusSample = false;

    const render = (): void => {
      const children: React.ReactNode[] = [];

      if (activeWin !== null) {
        if (activeWin.surface === "panel") {
          children.push(
            React.createElement(
              "aside",
              {
                key: `win-${activeWin.kind}`,
                className: "ttd-panel",
                "data-testid": "window-host-drawer",
                "data-window-kind": activeWin.kind,
                style: {
                  position: "fixed",
                  top: 96,
                  right: 10,
                  bottom: 62,
                  width: 470,
                  maxWidth: "calc(100vw - 24px)",
                  display: "flex",
                  flexDirection: "column",
                  zIndex: 42,
                  overflow: "hidden",
                },
              },
              React.createElement(
                "div",
                {
                  style: {
                    display: "flex",
                    alignItems: "center",
                    gap: 8,
                    padding: "6px 10px",
                    borderBottom: "1px solid var(--ttd-gilt)",
                    backgroundColor: "var(--ttd-rosewood-elevated)",
                  },
                },
                React.createElement(
                  "strong",
                  {
                    style: {
                      flex: 1,
                      fontFamily: "var(--ttd-font-heading)",
                      color: "var(--ttd-brass)",
                      fontSize: "var(--ttd-text-large)",
                    },
                  },
                  activeWin.title,
                ),
                React.createElement(
                  "button",
                  {
                    type: "button",
                    className: "ttd-btn ttd-btn-compact",
                    "data-testid": "btn-4d-close-window",
                    onClick: () => {
                      activeWin = null;
                      render();
                    },
                  },
                  "✕",
                ),
              ),
              React.createElement(
                "div",
                { style: { flex: 1, overflowY: "auto", padding: 10 } },
                React.createElement(activeWin.Comp, {
                  subject: activeWin.subject,
                  section: "",
                  locked: false,
                }),
              ),
            ),
          );
        } else {
          children.push(
            React.createElement(
              "section",
              {
                key: `full-${activeWin.kind}`,
                "data-testid": "full-screen-host",
                "data-fullscreen-kind": activeWin.kind,
                style: {
                  position: "fixed",
                  inset: 0,
                  zIndex: 48,
                  display: "flex",
                  flexDirection: "column",
                  backgroundColor: "var(--ttd-rosewood)",
                  pointerEvents: "auto",
                },
              },
              React.createElement(
                "div",
                {
                  style: {
                    display: "flex",
                    alignItems: "center",
                    gap: 8,
                    padding: "6px 12px",
                    borderBottom: "1px solid var(--ttd-brass)",
                    backgroundColor: "var(--ttd-recess)",
                  },
                },
                React.createElement(
                  "button",
                  {
                    type: "button",
                    className: "ttd-btn ttd-btn-compact",
                    "data-testid": "btn-4d-close-full",
                    onClick: () => {
                      activeWin = null;
                      render();
                    },
                  },
                  "← Back to map",
                ),
                React.createElement(
                  "strong",
                  {
                    style: {
                      fontFamily: "var(--ttd-font-heading)",
                      color: "var(--ttd-brass)",
                      fontSize: "var(--ttd-text-heading)",
                    },
                  },
                  activeWin.title,
                ),
              ),
              React.createElement(
                "div",
                { style: { flex: 1, position: "relative", overflow: "hidden" } },
                React.createElement(activeWin.Comp, {
                  subject: activeWin.subject,
                  section: "",
                  locked: false,
                }),
              ),
            ),
          );
        }
      }

      if (showFocusSample) {
        children.push(
          React.createElement(
            "div",
            {
              key: "focus-sample",
              style: {
                position: "fixed",
                left: 20,
                bottom: 60,
                width: 440,
                zIndex: 80,
                pointerEvents: "auto",
              },
            },
            React.createElement(FocusComparison, {
              title: "Season Focus Comparison",
              left: { id: "cultivate", title: "Cultivate", badge: "Current", showPlaceholderArt: true },
              right: { id: "explore", title: "Explore", badge: "Alt", showPlaceholderArt: true },
              metrics: [
                { key: "qi", label: "Qi Gain", leftValue: 12, rightValue: 4, unit: "" },
                { key: "risk", label: "Risk", leftValue: 5, rightValue: 18, unit: "%", higherIsBetter: false },
              ],
            }),
          ),
        );
      }

      for (const entry of activeOverlays) {
        const reg = overlayRegistry.get(entry.id);
        if (reg === null) {
          throw new Error(`Overlay not auto-registered: ${entry.id}`);
        }
        children.push(
          React.createElement(reg.component, {
            key: `ov-${entry.id}`,
            subject: entry.subject,
            payload: entry.payload,
            onClose: () => {
              activeOverlays = activeOverlays.filter((item) => item.id !== entry.id);
              render();
            },
          }),
        );
      }

      root.render(React.createElement(React.Fragment, null, ...children));
    };

    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape") return;
      const activeEl = document.activeElement;
      const textInputActive =
        activeEl instanceof HTMLInputElement || activeEl instanceof HTMLTextAreaElement;
      if (textInputActive) return; // UncontrolledTextInput handles blur-first!
      const ids = activeOverlays.map((o) => o.id);
      const outcome = routeEsc({
        modal_open: overlayRegistry.hasOpenLayer(ids, "modal"),
        text_input_active: false,
        tooltip_open: false,
        running: false,
        panel_open: activeWin?.surface === "panel",
        z7_open: activeWin?.surface === "full_screen" || overlayRegistry.hasOpenLayer(ids, "z7"),
        focus: "",
      });
      if (outcome === "modal") {
        const top = [...activeOverlays]
          .reverse()
          .find((o) => overlayRegistry.get(o.id)?.zLayer === "modal");
        if (top !== undefined) {
          activeOverlays = activeOverlays.filter((item) => item.id !== top.id);
          ev.stopPropagation();
          render();
        }
      } else if (outcome === "z7") {
        const topZ7 = [...activeOverlays]
          .reverse()
          .find((o) => overlayRegistry.get(o.id)?.zLayer === "z7");
        if (topZ7 !== undefined) {
          activeOverlays = activeOverlays.filter((item) => item.id !== topZ7.id);
        } else if (activeWin?.surface === "full_screen") {
          activeWin = null;
        }
        ev.stopPropagation();
        render();
      } else if (outcome === "panel" && activeWin !== null) {
        activeWin = null;
        ev.stopPropagation();
        render();
      }
    };
    window.addEventListener("keydown", onKeyDown, { capture: true });

    window.__ttdTestHost4D = {
      async openWindow(kind, surface, title, subject = "") {
        const loaded = await windowRegistry.loadByKind(kind);
        if (loaded === null) {
          throw new Error(`Window route not auto-registered: ${kind}`);
        }
        if (loaded.surface !== surface) {
          throw new Error(`Window "${kind}" expected surface "${surface}", got "${loaded.surface}"`);
        }
        activeWin = { kind, surface, title, subject, Comp: loaded.component };
        render();
      },
      closeWindow() {
        activeWin = null;
        render();
      },
      openOverlay(id, subject = "", payload = null) {
        activeOverlays = [...activeOverlays.filter((o) => o.id !== id), { id, subject, payload }];
        render();
      },
      closeOverlay(id) {
        activeOverlays = id === undefined ? [] : activeOverlays.filter((o) => o.id !== id);
        render();
      },
      testEscOutcome(focus = "") {
        const ids = activeOverlays.map((o) => o.id);
        return routeEsc({
          modal_open: overlayRegistry.hasOpenLayer(ids, "modal"),
          panel_open: activeWin?.surface === "panel",
          z7_open: activeWin?.surface === "full_screen" || overlayRegistry.hasOpenLayer(ids, "z7"),
          focus,
        });
      },
      getActiveOverlayIds: () => activeOverlays.map((o) => o.id),
      getWindowKind: () => activeWin?.kind ?? null,
      async mountFocusComparisonSample() {
        showFocusSample = true;
        render();
      },
      unmountFocusComparisonSample() {
        showFocusSample = false;
        render();
      },
      dispose() {
        window.removeEventListener("keydown", onKeyDown, { capture: true });
        root.unmount();
        mountNode.remove();
      },
    };
  });
}

async function assertCleanText(page: Page, testId: string, label: string): Promise<void> {
  const txt = await page.getByTestId(testId).innerText();
  expect(txt, `${label}: contains [MISSING:`).not.toContain("[MISSING:");
  expect(txt, `${label}: contains raw {token}`).not.toMatch(RAW_TOKEN_RE);
}

test("Wave 4 Lane 4D: 6 windows + 5 overlays + 5 shared components + non_combat_fx on single shared PortGameClient", async ({
  page,
}) => {
  const consoleErrors: string[] = [];
  const webglWarnings: string[] = [];
  const pageErrors: string[] = [];

  await page.addInitScript(() => {
    window.__ttdWorkerSpawnCount = 0;
    window.__ttdActiveWorkers = 0;
    const OrigWorker = window.Worker;
    class CountingWorker extends OrigWorker {
      private terminated = false;
      constructor(scriptURL: string | URL, options?: WorkerOptions) {
        super(scriptURL, options);
        window.__ttdWorkerSpawnCount = (window.__ttdWorkerSpawnCount ?? 0) + 1;
        window.__ttdActiveWorkers = (window.__ttdActiveWorkers ?? 0) + 1;
      }
      override terminate(): void {
        if (!this.terminated) {
          this.terminated = true;
          window.__ttdActiveWorkers = Math.max(0, (window.__ttdActiveWorkers ?? 1) - 1);
        }
        super.terminate();
      }
    }
    window.Worker = CountingWorker;
  });

  page.on("console", (msg) => {
    const text = msg.text();
    if (msg.type() === "error") {
      consoleErrors.push(text);
      console.error("[page console error]", text);
    } else if (
      msg.type() === "warning" &&
      WEBGL_ERROR_RE.test(text) &&
      !BENIGN_SWIFTSHADER_PERF_RE.test(text)
    ) {
      webglWarnings.push(text);
    }
  });
  page.on("pageerror", (err) => {
    pageErrors.push(err.message);
    console.error("[pageerror]", err.stack ?? err.message);
  });

  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });

  await page.goto("/", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", {
    timeout: 20_000,
  });

  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", {
    timeout: 35_000,
  });

  // Mount test host backed by the exact auto-discovered registries & shared client.
  await installWave4DTestHost(page);

  // Verify non_combat_fx photosensitive safety (<= 3 flash/s) and reduced_motion.
  const fxCheck = await page.evaluate(async () => {
    type FxMod = typeof import("../src/render/fx/non_combat_fx.js");
    const dynImport = (url: string): Promise<unknown> => import(/* @vite-ignore */ url);
    const { NonCombatFxController, sampleFxEnvelope } = (await dynImport(
      "/src/render/fx/non_combat_fx.ts"
    )) as FxMod;
    const ctrl = new NonCombatFxController(false);
    const r1 = ctrl.trigger("tribulation_flash", {}, 0);
    const r2 = ctrl.trigger("tribulation_flash", {}, 100);
    const r3 = ctrl.trigger("tribulation_flash", {}, 350);
    const r4 = ctrl.trigger("tribulation_flash", {}, 700);
    const r5 = ctrl.trigger("tribulation_flash", {}, 850);
    const recent = ctrl.getRecentFlashCount(900);
    ctrl.trigger("breakthrough_aura", { reducedMotion: true }, 1200);
    const last = ctrl.getActive()[ctrl.getActive().length - 1];
    const reducedSample = last !== undefined ? sampleFxEnvelope(last) : null;
    ctrl.dispose();
    return {
      triggered: [r1.triggered, r2.triggered, r3.triggered, r4.triggered, r5.triggered],
      recent,
      strobeAmplitude: reducedSample?.strobeAmplitude ?? -1,
    };
  });
  expect(fxCheck.triggered).toEqual([true, false, true, true, false]);
  expect(fxCheck.recent).toBeLessThanOrEqual(3);
  expect(fxCheck.strobeAmplitude).toBe(0);

  // Verify FocusComparison shared component renders cleanly.
  await page.evaluate(() => window.__ttdTestHost4D?.mountFocusComparisonSample());
  await expect(page.getByTestId("focus-comparison")).toBeVisible();
  await assertCleanText(page, "focus-comparison", "en/focus-comparison");
  await page.evaluate(() => window.__ttdTestHost4D?.unmountFocusComparisonSample());

  // 1) Open ALL 6 new auto-registered windows in English.
  for (const win of WAVE4B_WINDOWS) {
    await page.evaluate(
      (args) => window.__ttdTestHost4D?.openWindow(args.kind, args.surface, args.title),
      win,
    );
    await expect(page.getByTestId(`window-${win.kind}`)).toBeVisible({ timeout: 20_000 });

    if (win.kind === "tribulation") {
      await expect(page.getByTestId("tribulation-boss-name")).toBeVisible({ timeout: 15_000 });
      await expect(page.getByTestId("tribulation-preflight")).toBeVisible();
      await page.getByTestId("btn-tribulation-preview-aura").click();
    } else if (win.kind === "succession") {
      await expect(page.getByTestId("btn-succession-succeed")).toBeVisible({ timeout: 15_000 });
    } else if (win.kind === "character_finder") {
      await expect(page.getByTestId("character-finder-virtual-list")).toBeVisible({ timeout: 20_000 });
      const totalRows = Number(
        (await page.getByTestId("character-finder-virtual-list").getAttribute("data-total-rows")) ?? "0",
      );
      expect(totalRows).toBeGreaterThanOrEqual(5_000);
      await page.waitForTimeout(250);
      await page.screenshot({ path: PNG_FINDER, fullPage: false, timeout: 20_000 });

      // Test Vietnamese-safe UncontrolledTextInput filter + blur-first Escape.
      const input = page.locator("#character-finder-search");
      await input.fill("Trần");
      await expect(input).toHaveValue("Trần");
      await page.waitForTimeout(350);
      const filteredTotal = Number(
        ((await page.getByTestId("character-finder-total").textContent()) ?? "0").replace(/,/g, ""),
      );
      expect(filteredTotal).toBeGreaterThanOrEqual(0);
      expect(filteredTotal).toBeLessThan(totalRows);

      // First Escape blurs input without closing panel.
      await page.keyboard.press("Escape");
      expect(await page.evaluate(() => window.__ttdTestHost4D?.getWindowKind())).toBe("character_finder");

      await input.fill("");
      await page.waitForTimeout(300);
    } else if (win.kind === "codex") {
      await expect(page.getByTestId("codex-progress")).toBeVisible({ timeout: 15_000 });
      await expect(page.getByTestId("codex-virtual-list")).toBeVisible();
    } else if (win.kind === "economy") {
      await expect(page.getByTestId("economy-conservation-svg")).toBeVisible({ timeout: 15_000 });
      await expect(page.getByTestId("economy-ledger-status")).toBeVisible();
    } else if (win.kind === "world_legends") {
      await expect(page.getByTestId("legends-eras-svg")).toBeVisible({ timeout: 15_000 });
      await expect(page.getByTestId("legends-powers-svg")).toBeVisible();
      await page.waitForTimeout(250);
      await page.screenshot({ path: PNG_LEGENDS, fullPage: false, timeout: 20_000 });
    }

    await assertCleanText(page, `window-${win.kind}`, `en/${win.kind}`);
  }
  await page.evaluate(() => window.__ttdTestHost4D?.closeWindow());

  // 2) Open ALL 5 auto-registered overlays in English & verify live interactions + EscRouter.
  for (const id of WAVE4B_OVERLAYS) {
    await page.evaluate((overlayId) => window.__ttdTestHost4D?.openOverlay(overlayId), id);
    await expect(page.getByTestId(`overlay-${id}`)).toBeVisible({ timeout: 15_000 });

    if (id === "god_mode") {
      for (const tab of ["sculpt", "fate", "world", "forge"]) {
        await page.getByTestId(`god-tab-${tab}`).click();
      }
      await page.getByTestId("god-tab-sculpt").click();
      await page.waitForTimeout(200);
      await page.screenshot({ path: PNG_GOD_MODE, fullPage: false, timeout: 20_000 });
      // Verify live command dispatch reaches SimHost (honest ack or pending_lane_4b seam message).
      await page.getByTestId("god-op-grant_stones").click();
      await expect(page.getByTestId("god-command-status")).toBeVisible({ timeout: 10_000 });
    } else if (id === "observer_journal") {
      await expect(page.getByTestId("observer-mode-status")).toBeVisible({ timeout: 15_000 });
      await page.getByTestId("observer-preset-classic").click();
      await expect(page.getByTestId("observer-command-status")).toBeVisible({ timeout: 10_000 });
      await page.waitForTimeout(250);
      await page.screenshot({ path: PNG_OBSERVER, fullPage: false, timeout: 20_000 });
    } else if (id === "perk_picker") {
      await expect(page.getByTestId("perk-empty-state")).toBeVisible({ timeout: 10_000 });
      expect(await page.evaluate(() => window.__ttdTestHost4D?.testEscOutcome())).toBe("z7");
    } else if (id === "places_panel") {
      await expect(page.getByTestId("place-land-plate")).toBeVisible({ timeout: 15_000 });
    } else if (id === "map_context") {
      await expect(page.getByTestId("map-ctx-inspect")).toBeVisible();
    }

    await assertCleanText(page, `overlay-${id}`, `en/overlay/${id}`);

    // Unwind via Escape key using real EscRouter + overlayRegistry.
    await page.keyboard.press("Escape");
    await expect(page.getByTestId(`overlay-${id}`)).toHaveCount(0, { timeout: 10_000 });
  }

  // 3) Switch locale to Vietnamese and verify zero [MISSING: / raw {token} across all 6 windows & 5 overlays.
  await page.getByTestId("btn-open-settings").click();
  await expect(page.getByTestId("settings-modal")).toBeVisible();
  await page.getByTestId("btn-locale-vi").click();
  await page.waitForTimeout(250);
  await page.getByTestId("btn-close-settings").click();
  await expect(page.getByTestId("settings-modal")).toHaveCount(0);

  for (const win of WAVE4B_WINDOWS) {
    await page.evaluate(
      (args) => window.__ttdTestHost4D?.openWindow(args.kind, args.surface, args.title),
      win,
    );
    await expect(page.getByTestId(`window-${win.kind}`)).toBeVisible({ timeout: 15_000 });
    await page.waitForTimeout(150);
    await assertCleanText(page, `window-${win.kind}`, `vi/${win.kind}`);
  }
  await page.evaluate(() => window.__ttdTestHost4D?.closeWindow());

  for (const id of WAVE4B_OVERLAYS) {
    await page.evaluate((overlayId) => window.__ttdTestHost4D?.openOverlay(overlayId), id);
    await expect(page.getByTestId(`overlay-${id}`)).toBeVisible({ timeout: 15_000 });
    await page.waitForTimeout(120);
    await assertCleanText(page, `overlay-${id}`, `vi/overlay/${id}`);
    await page.evaluate((overlayId) => window.__ttdTestHost4D?.closeOverlay(overlayId), id);
  }

  await page.evaluate(() => window.__ttdTestHost4D?.dispose());

  // Confirm single shared active PortGameClient worker (React 19 dev StrictMode may double-mount once and terminate the first).
  const workerStats = await page.evaluate(() => ({
    active: window.__ttdActiveWorkers ?? 0,
    spawned: window.__ttdWorkerSpawnCount ?? 0,
  }));
  expect(workerStats.active, "Must keep at most 1 active shared WASM Worker").toBeLessThanOrEqual(1);
  expect(workerStats.spawned, "No duplicate client worker spawns beyond StrictMode mount").toBeLessThanOrEqual(2);

  for (const pngPath of [PNG_FINDER, PNG_LEGENDS, PNG_GOD_MODE, PNG_OBSERVER]) {
    const stat = fs.statSync(pngPath);
    expect(stat.size, `${path.basename(pngPath)} too small`).toBeGreaterThan(25_000);
  }

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
