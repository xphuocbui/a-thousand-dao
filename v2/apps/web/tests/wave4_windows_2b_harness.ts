import type { Page } from "@playwright/test";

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

/**
 * Mounts the shared Wave 4D Playwright test host backed by the auto-discovered
 * window/overlay registries and the single shared `PortGameClient` (`RC8C-P3-09`).
 */
export async function installWave4DTestHost(page: Page): Promise<void> {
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
      if (textInputActive) return;
      const ids = activeOverlays.map((o) => o.id);
      const focusEl =
        activeEl instanceof Element && activeEl.closest('[data-testid="overlay-places_panel"]') !== null
          ? "places"
          : "";
      const outcome = routeEsc({
        modal_open: overlayRegistry.hasOpenLayer(ids, "modal"),
        text_input_active: false,
        tooltip_open: false,
        running: false,
        panel_open: activeWin?.surface === "panel",
        z7_open: activeWin?.surface === "full_screen" || overlayRegistry.hasOpenLayer(ids, "z7"),
        places_open: overlayRegistry.hasOpenLayer(ids, "places"),
        focus: focusEl,
      });
      if (outcome === "modal") {
        const top = [...activeOverlays]
          .reverse()
          .find((o) => overlayRegistry.get(o.id)?.zLayer === "modal");
        if (top !== undefined) {
          activeOverlays = activeOverlays.filter((item) => item.id !== top.id);
          ev.preventDefault();
          ev.stopPropagation();
          render();
        }
      } else if (outcome === "places") {
        const topPlaces = [...activeOverlays]
          .reverse()
          .find((o) => overlayRegistry.get(o.id)?.zLayer === "places");
        if (topPlaces !== undefined) {
          activeOverlays = activeOverlays.filter((item) => item.id !== topPlaces.id);
          ev.preventDefault();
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
        ev.preventDefault();
        ev.stopPropagation();
        render();
      } else if (outcome === "panel" && activeWin !== null) {
        activeWin = null;
        ev.preventDefault();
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
          places_open: overlayRegistry.hasOpenLayer(ids, "places"),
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
