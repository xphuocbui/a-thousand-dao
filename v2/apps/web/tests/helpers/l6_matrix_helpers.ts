import { expect, type Page } from "@playwright/test";
import { waitForRenderSettle } from "./wait_helpers.js";
import type {
  LayoutIssue,
  L6HostHandle,
  L6Locale,
  LocaleAuditSummary,
} from "./l6_matrix_specs.js";

export * from "./l6_matrix_specs.js";

export const RAW_TOKEN_RE = /\{[a-zA-Z_][a-zA-Z0-9_]*\}/;
export const WEBGL_ERROR_RE =
  /webgl|three\.webgl|shader error|gl_invalid|context lost|could not compile shader/i;
export const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels|warning X4000: use of potentially uninitialized variable \(f_computePaperSea\)/i;

declare global {
  interface Window {
    __ttdL6Spawns?: number;
    __ttdL6ActiveWorkers?: number;
    __ttdL6Host?: L6HostHandle;
  }
}

export async function installWorkerCounter(page: Page): Promise<void> {
  await page.addInitScript(() => {
    window.__ttdL6Spawns = 0;
    window.__ttdL6ActiveWorkers = 0;
    const NativeWorker = window.Worker;
    class CountingWorker extends NativeWorker {
      private terminated = false;
      constructor(scriptURL: string | URL, options?: WorkerOptions) {
        super(scriptURL, options);
        window.__ttdL6Spawns = (window.__ttdL6Spawns ?? 0) + 1;
        window.__ttdL6ActiveWorkers = (window.__ttdL6ActiveWorkers ?? 0) + 1;
      }
      override terminate(): void {
        if (!this.terminated) {
          this.terminated = true;
          window.__ttdL6ActiveWorkers = Math.max(0, (window.__ttdL6ActiveWorkers ?? 1) - 1);
        }
        super.terminate();
      }
    }
    window.Worker = CountingWorker;
  });
}

export function attachErrorCollectors(page: Page): {
  consoleErrors: string[];
  webglWarnings: string[];
  pageErrors: string[];
} {
  const consoleErrors: string[] = [];
  const webglWarnings: string[] = [];
  const pageErrors: string[] = [];

  page.on("console", (msg) => {
    const text = msg.text();
    if (msg.type() === "error") {
      consoleErrors.push(`${text} @ ${msg.location().url}`);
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
  });

  return { consoleErrors, webglWarnings, pageErrors };
}

export async function installL6Host(page: Page): Promise<void> {
  await page.evaluate(async () => {
    type ReactElFn = (t: unknown, p: Record<string, unknown> | null, ...c: unknown[]) => unknown;
    type ReactMod = {
      createElement: ReactElFn;
      Fragment: unknown;
      useSyncExternalStore: <T>(sub: (cb: () => void) => () => void, snap: () => T) => T;
    };
    type ReactDomMod = {
      createRoot: (el: HTMLElement) => { render: (n: unknown) => void; unmount: () => void };
    };
    type LoadedWin = { kind: string; surface: string; component: unknown };
    type WinRegMod = {
      windowRegistry: { loadByKind: (kind: string) => Promise<LoadedWin | null> };
    };
    type OvRegMod = {
      overlayRegistry: {
        get: (id: string) => { id: string; zLayer: string; component: unknown } | null;
      };
    };
    type SharedClient = {
      post: (
        env: { kind: string; locale: string; payloadJson: string },
        opts?: { timeoutMs?: number },
      ) => Promise<{ ok: boolean; payloadJson: string; error?: { message: string } }>;
    };
    type SharedMod = {
      waitForSharedClient: () => Promise<SharedClient>;
      ensureSharedGameDataLoaded: () => Promise<unknown>;
      ensureSharedWorldLoaded: () => Promise<void>;
      borrowSharedClient: (c: unknown) => unknown;
      notifySharedRevision: () => void;
    };
    type ShellHostMod = {
      resolveFullScreenTitle: (kind: string, locale: string, l10n?: unknown) => string;
    };
    type RuntimeMod = {
      getWindowL10n: () => {
        loadLocale: (loc: string) => Promise<unknown>;
      };
    };
    type FxMod = {
      NonCombatFxController: new (rm?: boolean) => {
        trigger: (k: string, o?: Record<string, unknown>, t?: number) => { triggered: boolean };
        getRecentFlashCount: (t?: number) => number;
        getActive: () => Array<Record<string, unknown>>;
        dispose: () => void;
      };
      sampleFxEnvelope: (fx: Record<string, unknown>) => { strobeAmplitude: number };
    };

    const resUrls = performance.getEntriesByType("resource").map((r) => r.name);
    const findUrl = (re: RegExp, fallback: string): string => {
      const hit = resUrls.find((u) => re.test(u));
      if (hit === undefined) return fallback;
      const p = new URL(hit);
      return `${p.pathname}${p.search}`;
    };

    const [
      rawReact,
      rawReactDom,
      winRegMod,
      ovRegMod,
      sharedMod,
      worldMod,
      shellHostMod,
      runtimeMod,
      fxMod,
    ] = await Promise.all([
      import(/* @vite-ignore */ findUrl(/\/node_modules\/\.vite\/deps\/react\.js(\?|$)/, "/node_modules/.vite/deps/react.js")) as Promise<ReactMod & { default?: ReactMod }>,
      import(/* @vite-ignore */ findUrl(/\/node_modules\/\.vite\/deps\/react-dom_client\.js(\?|$)/, "/node_modules/.vite/deps/react-dom_client.js")) as Promise<ReactDomMod & { default?: ReactDomMod }>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/window_registry\.ts(\?|$)/, "/src/ui/shell/window_registry.ts")) as Promise<WinRegMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/overlay_registry\.ts(\?|$)/, "/src/ui/shell/overlay_registry.ts")) as Promise<OvRegMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/shared_session\.ts(\?|$)/, "/src/ui/shell/shared_session.ts")) as Promise<SharedMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/hud\/use_world_session\.ts(\?|$)/, "/src/ui/hud/use_world_session.ts")) as Promise<{ SimSessionContext: { Provider: unknown } }>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/ShellWindowHosts\.tsx(\?|$)/, "/src/ui/shell/ShellWindowHosts.tsx")) as Promise<ShellHostMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/components\/window_runtime\.ts(\?|$)/, "/src/ui/components/window_runtime.ts")) as Promise<RuntimeMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/render\/fx\/non_combat_fx\.ts(\?|$)/, "/src/render/fx/non_combat_fx.ts")) as Promise<FxMod>,
    ]);
    const reactMod: ReactMod = typeof rawReact.createElement === "function" ? rawReact : (rawReact.default ?? rawReact);
    const reactDomMod: ReactDomMod = typeof rawReactDom.createRoot === "function" ? rawReactDom : (rawReactDom.default ?? rawReactDom);

    await sharedMod.ensureSharedGameDataLoaded();
    await sharedMod.ensureSharedWorldLoaded();
    const rawClient = await sharedMod.waitForSharedClient();
    const borrowedClient = sharedMod.borrowSharedClient(rawClient);

    const mountEl = document.createElement("div");
    mountEl.id = "ttd-l6-host-root";
    mountEl.setAttribute("data-theme", "rosewood");
    document.body.appendChild(mountEl);

    const listeners = new Set<() => void>();
    let version = 0;
    let revision = 0;
    let activeWin: { kind: string; surface: "panel" | "full_screen"; title: string; comp: unknown } | null = null;
    let activeOverlays: Array<{ readonly id: string; readonly payload: unknown }> = [];

    const emit = (): void => {
      version += 1;
      for (const fn of listeners) fn();
    };
    const bump = (): void => {
      revision += 1;
      sharedMod.notifySharedRevision();
      emit();
    };
    const openOverlay = (id: string, _subject = "", payload: unknown = null): void => {
      activeOverlays = [...activeOverlays.filter((o) => o.id !== id), { id, payload }];
      emit();
    };
    const closeOverlay = (id?: string): void => {
      activeOverlays = id === undefined ? activeOverlays.slice(0, -1) : activeOverlays.filter((o) => o.id !== id);
      emit();
    };
    const postCommand = async (command: Record<string, unknown>, locale = "en"): Promise<unknown> => {
      const env = { kind: "command", locale, payloadJson: JSON.stringify({ kind: "command", command, locale }) };
      const res = await rawClient.post(env, { timeoutMs: 30_000 });
      if (!res.ok) throw new Error(res.error?.message ?? "command failed");
      const parsed = JSON.parse(res.payloadJson) as unknown;
      bump();
      return parsed;
    };

    const h = reactMod.createElement;
    function L6HostShell() {
      reactMod.useSyncExternalStore(
        (cb) => {
          listeners.add(cb);
          return () => listeners.delete(cb);
        },
        () => version,
      );
      const localeAttr = document.querySelector("[data-locale]")?.getAttribute("data-locale") ?? "en";
      const ctxVal = {
        client: borrowedClient,
        revision,
        bumpRevision: bump,
        postCommand,
        openOverlay,
        closeOverlay,
        activeOverlays: activeOverlays.map((o) => ({ id: o.id, subject: "", payload: o.payload })),
      };
      const nodes: unknown[] = [];
      if (activeWin !== null && activeWin.surface === "full_screen") {
        const displayTitle = shellHostMod.resolveFullScreenTitle(
          activeWin.kind,
          localeAttr,
          runtimeMod.getWindowL10n(),
        );
        nodes.push(
          h(
            "section",
            {
              key: `l6-full-${activeWin.kind}`,
              "data-testid": "l6-fullscreen-host",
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
            h(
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
              h(
                "button",
                {
                  type: "button",
                  className: "ttd-btn ttd-btn-compact",
                  "data-testid": "btn-l6-close-full",
                  onClick: () => {
                    activeWin = null;
                    emit();
                  },
                },
                "← Back to map",
              ),
              h(
                "strong",
                {
                  "data-testid": "l6-fullscreen-title",
                  style: {
                    fontFamily: "var(--ttd-font-heading)",
                    color: "var(--ttd-brass)",
                    fontSize: "var(--ttd-text-heading)",
                  },
                },
                displayTitle,
              ),
            ),
            h(
              "div",
              { style: { flex: 1, position: "relative", overflow: "hidden" } },
              h(activeWin.comp, { subject: "", section: "", locked: false }),
            ),
          ),
        );
      }
      for (const slot of activeOverlays) {
        const reg = ovRegMod.overlayRegistry.get(slot.id);
        if (reg !== null) {
          nodes.push(
            h(reg.component, {
              key: `l6-ov-${slot.id}`,
              subject: "",
              payload: slot.payload,
              onClose: () => closeOverlay(slot.id),
            }),
          );
        }
      }
      return h(
        worldMod.SimSessionContext.Provider,
        { value: ctxVal },
        h("div", { "data-theme": "rosewood", "data-locale": localeAttr }, ...nodes),
      );
    }

    const root = reactDomMod.createRoot(mountEl);
    root.render(h(L6HostShell, null));

    window.__ttdL6Host = {
      async openWindow(kind, surface, title = kind) {
        const loaded = await winRegMod.windowRegistry.loadByKind(kind);
        if (loaded === null) throw new Error(`Route not registered: ${kind}`);
        activeWin = { kind, surface, title, comp: loaded.component };
        emit();
      },
      closeWindow() {
        activeWin = null;
        emit();
      },
      openOverlay(id, payload = null) {
        openOverlay(id, "", payload);
      },
      closeOverlay,
      getState() {
        return {
          windowKind: activeWin?.surface === "panel" ? activeWin.kind : null,
          fullScreenKind: activeWin?.surface === "full_screen" ? activeWin.kind : null,
          activeOverlayIds: activeOverlays.map((o) => o.id),
        };
      },
      async getLocalizedFullScreenTitle(kind, locale) {
        const store = runtimeMod.getWindowL10n();
        await store.loadLocale(locale).catch(() => undefined);
        return shellHostMod.resolveFullScreenTitle(kind, locale, store);
      },
      runNonCombatFxCheck() {
        const ctrl = new fxMod.NonCombatFxController(false);
        const r1 = ctrl.trigger("tribulation_flash", {}, 0);
        const r2 = ctrl.trigger("tribulation_flash", {}, 100);
        const r3 = ctrl.trigger("tribulation_flash", {}, 350);
        const r4 = ctrl.trigger("tribulation_flash", {}, 700);
        const r5 = ctrl.trigger("tribulation_flash", {}, 850);
        const recent = ctrl.getRecentFlashCount(900);
        ctrl.trigger("breakthrough_aura", { reducedMotion: true }, 1200);
        const active = ctrl.getActive();
        const last = active[active.length - 1];
        const env = last !== undefined ? fxMod.sampleFxEnvelope(last) : { strobeAmplitude: -1 };
        ctrl.dispose();
        return {
          triggered: [r1.triggered, r2.triggered, r3.triggered, r4.triggered, r5.triggered],
          recent,
          strobeAmplitude: env.strobeAmplitude,
        };
      },
      dispose() {
        root.unmount();
        mountEl.remove();
      },
    };
  });
}

export async function switchLocale(page: Page, locale: L6Locale): Promise<void> {
  await page.getByTestId("btn-open-settings").click();
  await expect(page.getByTestId("settings-modal")).toBeVisible({ timeout: 10_000 });
  await page.getByTestId(`btn-locale-${locale}`).click();
  await expect(page.locator("main.ttd-shell")).toHaveAttribute("data-locale", locale, {
    timeout: 15_000,
  });
  await waitForRenderSettle(page);
  await page.getByTestId("btn-close-settings").click();
  await expect(page.getByTestId("settings-modal")).toHaveCount(0, { timeout: 10_000 });
}

export async function auditLayout(
  page: Page,
  scopeSelectors: readonly string[],
): Promise<LayoutIssue[]> {
  return page.evaluate((selectors) => {
    const issues: Array<{ kind: "overflow" | "clipped" | "tiny_font"; detail: string }> = [];
    const doc = document.documentElement;
    if (doc.scrollWidth > doc.clientWidth + 2) {
      issues.push({
        kind: "overflow",
        detail: `document scrollWidth=${doc.scrollWidth} > clientWidth=${doc.clientWidth}`,
      });
    }

    const isVisible = (el: Element): el is HTMLElement => {
      if (!(el instanceof HTMLElement)) return false;
      const st = getComputedStyle(el);
      if (st.display === "none" || st.visibility === "hidden" || Number.parseFloat(st.opacity) <= 0.01) {
        return false;
      }
      const r = el.getBoundingClientRect();
      return r.width > 0 && r.height > 0;
    };

    const isPureIcon = (txt: string): boolean => {
      const trimmed = txt.trim();
      return trimmed.length === 0 || /^[✕×▾▸←→◆◇✦◈★☆−+0…·—\-▸•]+$/u.test(trimmed);
    };

    for (const sel of selectors) {
      const scope = document.querySelector(sel);
      if (!(scope instanceof HTMLElement)) continue;
      const scopeRect = scope.getBoundingClientRect();
      if (scope.scrollWidth > scope.clientWidth + 2) {
        issues.push({
          kind: "overflow",
          detail: `${sel} scrollWidth=${scope.scrollWidth} > clientWidth=${scope.clientWidth}`,
        });
      }
      // Also audit drawer scrollable body container for horizontal overflow.
      const scrollBody = scope.querySelector(":scope > div:nth-child(2)");
      if (scrollBody instanceof HTMLElement && scrollBody.scrollWidth > scrollBody.clientWidth + 2) {
        const bodyOverflowX = getComputedStyle(scrollBody).overflowX;
        if (bodyOverflowX !== "auto" && bodyOverflowX !== "scroll") {
          issues.push({
            kind: "overflow",
            detail: `${sel} body scrollWidth=${scrollBody.scrollWidth} > clientWidth=${scrollBody.clientWidth}`,
          });
        }
      }

      const controls = scope.querySelectorAll(
        "button, h1, h2, h3, [data-testid='window-host-title'], [data-testid='fullscreen-host-title'], [data-testid='l6-fullscreen-title']",
      );
      for (const el of controls) {
        if (!(el instanceof HTMLElement)) continue;
        const st = getComputedStyle(el);
        if (st.display === "none" || st.visibility === "hidden" || el.getAttribute("aria-hidden") === "true") {
          continue;
        }
        const r = el.getBoundingClientRect();
        if (r.width < 2 || r.height < 2) {
          issues.push({
            kind: "clipped",
            detail: `${sel} zero-size ${el.tagName} "${(el.innerText || el.getAttribute("aria-label") || "").trim().slice(0, 32)}"`,
          });
          continue;
        }
        if (r.left < -2 || r.right > window.innerWidth + 2) {
          issues.push({
            kind: "clipped",
            detail: `${sel} viewport-clipped ${el.tagName} "${el.innerText.trim().slice(0, 32)}" right=${Math.round(r.right)}/${window.innerWidth}`,
          });
        }
        // Check direct clip against scope if scope clips horizontally (ignoring scrollable children).
        const inScrollX = (() => {
          let cur: HTMLElement | null = el.parentElement;
          while (cur && cur !== scope) {
            const ox = getComputedStyle(cur).overflowX;
            if (ox === "auto" || ox === "scroll") return true;
            cur = cur.parentElement;
          }
          return false;
        })();
        if (!inScrollX && r.right > scopeRect.right + 4 && scopeRect.width > 0) {
          issues.push({
            kind: "clipped",
            detail: `${sel} edge-clipped ${el.tagName} "${el.innerText.trim().slice(0, 32)}" right=${Math.round(r.right)}>${Math.round(scopeRect.right)}`,
          });
        }
      }

      const textEls = scope.querySelectorAll("span, div, p, label, button, th, td, strong, a");
      for (const el of textEls) {
        if (!isVisible(el)) continue;
        if (el.getAttribute("aria-hidden") === "true") continue;
        let hasDirectText = false;
        for (const node of el.childNodes) {
          if (node.nodeType === Node.TEXT_NODE && !isPureIcon(node.textContent ?? "")) {
            hasDirectText = true;
            break;
          }
        }
        if (!hasDirectText) continue;
        const fontSize = Number.parseFloat(getComputedStyle(el).fontSize);
        if (Number.isFinite(fontSize) && fontSize < 9.95) {
          issues.push({
            kind: "tiny_font",
            detail: `${sel} fontSize=${fontSize}px on "${(el.textContent ?? "").trim().slice(0, 28)}"`,
          });
        }
      }
    }

    return issues;
  }, scopeSelectors);
}

export async function auditLocaleText(
  page: Page,
  selector: string,
): Promise<LocaleAuditSummary> {
  const text = await page.locator(selector).innerText();
  const missingMatches = text.match(/\[MISSING:[^\]]*\]/g) ?? [];
  const rawTokens = text.match(/\{[a-zA-Z_][a-zA-Z0-9_]*\}/g) ?? [];
  return {
    missingCount: missingMatches.length,
    rawTokens: Array.from(new Set(rawTokens)).slice(0, 5),
    sampleMissing: Array.from(new Set(missingMatches)).slice(0, 5),
  };
}

export async function assertCjkFontLoaded(page: Page): Promise<{
  declared: boolean;
  loaded: boolean;
  statusList: string[];
}> {
  return page.evaluate(async () => {
    const probe = document.createElement("span");
    probe.textContent = "道图洞府战斗天劫";
    probe.style.fontFamily = '"Noto Serif CJK SC"';
    probe.style.position = "fixed";
    probe.style.left = "-9999px";
    document.body.appendChild(probe);
    try {
      await document.fonts.ready;
      await document.fonts.load('400 16px "Noto Serif CJK SC"', "道图洞府战斗天劫");
      const matches = Array.from(document.fonts).filter((f) =>
        f.family.replace(/['"]/g, "").includes("Noto Serif CJK SC"),
      );
      return {
        declared: matches.length > 0,
        loaded: matches.some((f) => f.status === "loaded"),
        statusList: matches.map((f) => `${f.family}:${f.weight}:${f.status}`),
      };
    } finally {
      probe.remove();
    }
  });
}

export async function closeAllShellSurfaces(page: Page): Promise<void> {
  const closeOv = page.evaluate(() => window.__ttdL6Host?.closeOverlay());
  await closeOv;
  const closeL6 = page.evaluate(() => window.__ttdL6Host?.closeWindow());
  await closeL6;

  if ((await page.getByTestId("btn-window-close").count()) > 0) {
    await page.getByTestId("btn-window-close").click({ timeout: 10_000 });
    await expect(page.getByTestId("window-host-drawer")).toHaveCount(0, { timeout: 10_000 });
  }

  const fullHost = page.getByTestId("full-screen-host");
  for (let attempt = 0; attempt < 10 && (await fullHost.count()) > 0; attempt += 1) {
    const leaveBtn = page.getByTestId("btn-fullscreen-leave");
    const backBtn = page.getByTestId("btn-fullscreen-back");
    const fightBackBtn = page.getByTestId("btn-fight-back-map");
    const verdictBackBtn = page.getByTestId("btn-verdict-back-map");

    if ((await leaveBtn.count()) > 0 && (await leaveBtn.isVisible())) {
      await leaveBtn.click({ timeout: 10_000 });
    } else if ((await backBtn.count()) > 0 && (await backBtn.isVisible())) {
      await backBtn.click({ timeout: 10_000 });
    } else if ((await fightBackBtn.count()) > 0 && (await fightBackBtn.isVisible())) {
      await fightBackBtn.click({ timeout: 10_000 });
    } else if ((await verdictBackBtn.count()) > 0 && (await verdictBackBtn.isVisible())) {
      await verdictBackBtn.click({ timeout: 10_000 });
    } else {
      // Never press Escape blindly on a live FightScreen (`use_shell_hotkeys` routes it to Settings).
      const kind = await fullHost.getAttribute("data-fullscreen-kind");
      if (kind !== "fight") {
        await page.keyboard.press("Escape");
      }
    }

    if ((await fullHost.count()) === 0) break;
    await waitForRenderSettle(page);
  }
  await expect(fullHost).toHaveCount(0, { timeout: 10_000 });
}
