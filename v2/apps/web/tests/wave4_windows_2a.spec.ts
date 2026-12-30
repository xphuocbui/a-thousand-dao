import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import { waitForLocaleApplied, waitForRenderSettle } from "./helpers/wait_helpers.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(__dirname, "../../../../production/qa/evidence/v2");

const PNG_ABODE = path.join(EVIDENCE_DIR, "wave4_abode.png");
const PNG_AUCTION = path.join(EVIDENCE_DIR, "wave4_auction.png");
const PNG_REFINING = path.join(EVIDENCE_DIR, "wave4_refining.png");
const PNG_TITLE_MENU = path.join(EVIDENCE_DIR, "wave4_title_menu.png");

const RAW_TOKEN_RE = /\{[a-zA-Z_][a-zA-Z0-9_]*\}/;
const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE = /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

const EXPECTED_WINDOWS = [
  { kind: "abode", surface: "full_screen", hotkey: "a" },
  { kind: "auction", surface: "full_screen", hotkey: "u" },
  { kind: "refining", surface: "full_screen", hotkey: "f" },
  { kind: "talismans", surface: "full_screen", hotkey: "t" },
  { kind: "beasts", surface: "panel", hotkey: "b" },
  { kind: "barter", surface: "panel", hotkey: undefined },
] as const;

const EXPECTED_OVERLAYS = [
  { id: "game_menu", zLayer: "modal" },
  { id: "title_new_game", zLayer: "modal" },
  { id: "event_modal", zLayer: "z7" },
  { id: "material_picker", zLayer: "modal" },
] as const;

interface Wave4CHarness {
  checkRegistries: () => Promise<{
    windows: ReadonlyArray<{ kind: string; surface: string; hotkey?: string }>;
    overlays: ReadonlyArray<{ id: string; zLayer: string }>;
  }>;
  openWindow: (kind: string) => Promise<void>;
  closeWindow: () => Promise<void>;
  openOverlay: (id: string, payload?: unknown) => Promise<void>;
  closeOverlay: (id?: string) => void;
  getState: () => {
    windowKind: string | null;
    fullScreenKind: string | null;
    fullScreenVisible: boolean;
    wikiSuspended: boolean;
    activeOverlayIds: string[];
  };
  triggerF1Suspend: () => void;
  triggerResumeFromWiki: () => void;
  triggerEscape: () => string;
  dispose: () => void;
}

declare global {
  interface Window {
    __ttdWorkerSpawns?: number;
    __ttdActiveWorkers?: number;
    __wave4c?: Wave4CHarness;
  }
}

async function assertNoMissingOrRawTokens(page: Page, testId: string, label: string): Promise<void> {
  const text = await page.getByTestId(testId).innerText();
  expect(text, `${label}: contains [MISSING:`).not.toContain("[MISSING:");
  expect(text, `${label}: contains raw {token}`).not.toMatch(RAW_TOKEN_RE);
}

async function installWave4CHarness(page: Page): Promise<void> {
  await page.evaluate(async () => {
    type ReactElFn = (t: unknown, p: Record<string, unknown> | null, ...c: unknown[]) => unknown;
    type ReactMod = {
      createElement: ReactElFn;
      useSyncExternalStore: <T>(sub: (cb: () => void) => () => void, snap: () => T) => T;
    };
    type ReactDomMod = { createRoot: (el: HTMLElement) => { render: (n: unknown) => void; unmount: () => void } };
    type LoadedWin = { kind: string; surface: string; hotkey?: string; component: unknown };
    type WinRegMod = {
      windowRegistry: {
        loadByKind: (kind: string) => Promise<LoadedWin | null>;
        loadAll: () => Promise<Map<string, LoadedWin>>;
      };
    };
    type OvRegMod = {
      overlayRegistry: {
        get: (id: string) => { id: string; zLayer: string; component: unknown } | null;
        list: () => ReadonlyArray<{ id: string; zLayer: string }>;
        hasOpenLayer: (ids: readonly string[], layer: "modal" | "z7") => boolean;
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
    type FsMod = {
      createFullScreenHostState: () => Record<string, unknown>;
      fullScreenHostReducer: (s: Record<string, unknown>, a: Record<string, unknown>) => Record<string, unknown>;
    };

    const resUrls = performance.getEntriesByType("resource").map((r) => r.name);
    const findUrl = (re: RegExp, fallback: string): string => {
      const hit = resUrls.find((u) => re.test(u));
      if (hit === undefined) return fallback;
      const p = new URL(hit);
      return `${p.pathname}${p.search}`;
    };

    const [rawReact, rawReactDom, winRegMod, ovRegMod, sharedMod, worldMod, fsMod, escMod] = await Promise.all([
      import(/* @vite-ignore */ findUrl(/\/node_modules\/\.vite\/deps\/react\.js(\?|$)/, "/node_modules/.vite/deps/react.js")) as Promise<ReactMod & { default?: ReactMod }>,
      import(/* @vite-ignore */ findUrl(/\/node_modules\/\.vite\/deps\/react-dom_client\.js(\?|$)/, "/node_modules/.vite/deps/react-dom_client.js")) as Promise<ReactDomMod & { default?: ReactDomMod }>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/window_registry\.ts(\?|$)/, "/src/ui/shell/window_registry.ts")) as Promise<WinRegMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/overlay_registry\.ts(\?|$)/, "/src/ui/shell/overlay_registry.ts")) as Promise<OvRegMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/shared_session\.ts(\?|$)/, "/src/ui/shell/shared_session.ts")) as Promise<SharedMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/hud\/use_world_session\.ts(\?|$)/, "/src/ui/hud/use_world_session.ts")) as Promise<{ SimSessionContext: { Provider: unknown } }>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/full_screen_host\.ts(\?|$)/, "/src/ui/shell/full_screen_host.ts")) as Promise<FsMod>,
      import(/* @vite-ignore */ findUrl(/\/src\/ui\/shell\/esc_router\.ts(\?|$)/, "/src/ui/shell/esc_router.ts")) as Promise<{ routeEsc: (i: Record<string, unknown>) => string }>,
    ]);
    const reactMod: ReactMod = typeof rawReact.createElement === "function" ? rawReact : (rawReact.default ?? rawReact);
    const reactDomMod: ReactDomMod = typeof rawReactDom.createRoot === "function" ? rawReactDom : (rawReactDom.default ?? rawReactDom);

    await sharedMod.ensureSharedGameDataLoaded();
    await sharedMod.ensureSharedWorldLoaded();
    const rawClient = await sharedMod.waitForSharedClient();
    const borrowedClient = sharedMod.borrowSharedClient(rawClient);

    const mountEl = document.createElement("div");
    mountEl.id = "wave4c-root";
    mountEl.setAttribute("data-theme", "rosewood");
    document.body.appendChild(mountEl);

    const listeners = new Set<() => void>();
    let version = 0;
    let revision = 0;
    let activePanelKind: string | null = null;
    let activePanelComp: unknown = null;
    let activeFullComp: unknown = null;
    let fullState = fsMod.createFullScreenHostState();
    let overlays: Array<{ readonly id: string; readonly payload: unknown }> = [];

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
      overlays = [...overlays.filter((o) => o.id !== id), { id, payload }];
      emit();
    };
    const closeOverlay = (id?: string): void => {
      overlays = id === undefined ? overlays.slice(0, -1) : overlays.filter((o) => o.id !== id);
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
    function HarnessShell() {
      reactMod.useSyncExternalStore((cb) => {
        listeners.add(cb);
        return () => listeners.delete(cb);
      }, () => version);
      const localeAttr = document.querySelector("[data-locale]")?.getAttribute("data-locale") ?? "en";
      const activeFull = fullState["active"] as { kind: string } | null;
      const fullVisible = fullState["visible"] === true && activeFull !== null;
      const ctxVal = {
        client: borrowedClient,
        revision,
        bumpRevision: bump,
        postCommand,
        openOverlay,
        closeOverlay,
        activeOverlays: overlays.map((o) => ({ id: o.id, subject: "", payload: o.payload })),
      };
      const nodes: unknown[] = [];

      if (activePanelKind !== null && activePanelComp !== null) {
        nodes.push(
          h("aside", {
            key: `panel-${activePanelKind}`,
            className: "ttd-panel",
            "data-testid": "wave4c-panel-host",
            style: {
              position: "fixed", top: 92, right: 12, bottom: 58, width: 480,
              maxWidth: "calc(100vw - 24px)", display: "flex", flexDirection: "column", zIndex: 70, overflow: "hidden",
            },
          },
            h("div", {
              style: {
                display: "flex", alignItems: "center", padding: "6px 10px",
                borderBottom: "1px solid var(--ttd-gilt)", backgroundColor: "var(--ttd-rosewood-elevated)",
              },
            },
              h("strong", { style: { flex: 1, fontFamily: "var(--ttd-font-heading)", color: "var(--ttd-brass)", fontSize: "var(--ttd-text-large)" } }, activePanelKind),
              h("button", { type: "button", className: "ttd-btn ttd-btn-compact", onClick: () => { activePanelKind = null; activePanelComp = null; emit(); } }, "✕"),
            ),
            h("div", { style: { flex: 1, overflowY: "auto", padding: 10 } }, h(activePanelComp, { subject: "", section: "", locked: false })),
          ),
        );
      }

      if (fullVisible && activeFullComp !== null) {
        nodes.push(
          h("section", {
            key: `full-${activeFull.kind}`,
            "data-testid": "wave4c-fullscreen-host",
            style: { position: "fixed", inset: 0, zIndex: 68, display: "flex", flexDirection: "column", backgroundColor: "var(--ttd-rosewood)" },
          },
            h("div", {
              style: {
                display: "flex", alignItems: "center", gap: 8, padding: "6px 12px",
                borderBottom: "1px solid var(--ttd-brass)", backgroundColor: "var(--ttd-recess)",
              },
            },
              h("button", {
                type: "button", className: "ttd-btn ttd-btn-compact",
                onClick: () => { fullState = fsMod.fullScreenHostReducer(fullState, { type: "request_back" }); activeFullComp = null; emit(); },
              }, "← Back to map"),
              h("strong", { style: { fontFamily: "var(--ttd-font-heading)", color: "var(--ttd-brass)", fontSize: "var(--ttd-text-heading)" } }, activeFull.kind.replace(/_/g, " ")),
            ),
            h("div", { style: { flex: 1, overflow: "hidden" } }, h(activeFullComp, { subject: "", section: "", locked: false })),
          ),
        );
      }

      for (const slot of overlays) {
        const reg = ovRegMod.overlayRegistry.get(slot.id);
        if (reg !== null) nodes.push(h(reg.component, { key: `ov-${slot.id}`, subject: "", payload: slot.payload, onClose: () => closeOverlay(slot.id) }));
      }
      return h(worldMod.SimSessionContext.Provider, { value: ctxVal }, h("div", { "data-theme": "rosewood", "data-locale": localeAttr }, ...nodes));
    }

    const root = reactDomMod.createRoot(mountEl);
    root.render(h(HarnessShell, null));

    window.__wave4c = {
      checkRegistries: async () => {
        const loadedAll = await winRegMod.windowRegistry.loadAll();
        return {
          windows: Array.from(loadedAll.values()).map((w) => ({
            kind: w.kind, surface: w.surface, ...(w.hotkey !== undefined ? { hotkey: w.hotkey } : {}),
          })),
          overlays: ovRegMod.overlayRegistry.list().map((o) => ({ id: o.id, zLayer: o.zLayer })),
        };
      },
      openWindow: async (kind: string) => {
        const loaded = await winRegMod.windowRegistry.loadByKind(kind);
        if (loaded === null) throw new Error(`Window route not registered: ${kind}`);
        if (loaded.surface === "full_screen") {
          activePanelKind = null;
          activePanelComp = null;
          activeFullComp = loaded.component;
          fullState = fsMod.fullScreenHostReducer(fullState, { type: "open", kind });
        } else {
          activePanelKind = loaded.kind;
          activePanelComp = loaded.component;
        }
        emit();
      },
      closeWindow: async () => {
        activePanelKind = null;
        activePanelComp = null;
        activeFullComp = null;
        fullState = fsMod.fullScreenHostReducer(fullState, { type: "close" });
        emit();
      },
      openOverlay: async (id: string, payload?: unknown) => openOverlay(id, "", payload ?? null),
      closeOverlay,
      getState: () => {
        const activeFull = fullState["active"] as { kind: string } | null;
        return {
          windowKind: activePanelKind,
          fullScreenKind: activeFull?.kind ?? null,
          fullScreenVisible: fullState["visible"] === true,
          wikiSuspended: fullState["wikiSuspendedFull"] === true,
          activeOverlayIds: overlays.map((o) => o.id),
        };
      },
      triggerF1Suspend: () => {
        fullState = fsMod.fullScreenHostReducer(fullState, { type: "suspend_for_wiki", wikiOpened: true });
        emit();
      },
      triggerResumeFromWiki: () => {
        fullState = fsMod.fullScreenHostReducer(fullState, { type: "resume_from_wiki" });
        emit();
      },
      triggerEscape: () => {
        const ids = overlays.map((o) => o.id);
        const outcome = escMod.routeEsc({
          modal_open: ovRegMod.overlayRegistry.hasOpenLayer(ids, "modal"),
          panel_open: activePanelKind !== null,
          z7_open: ovRegMod.overlayRegistry.hasOpenLayer(ids, "z7") || fullState["visible"] === true,
        });
        if (outcome === "modal") {
          const top = [...overlays].reverse().find((o) => ovRegMod.overlayRegistry.get(o.id)?.zLayer === "modal");
          if (top !== undefined) closeOverlay(top.id);
        } else if (outcome === "z7") {
          const top = [...overlays].reverse().find((o) => ovRegMod.overlayRegistry.get(o.id)?.zLayer === "z7");
          if (top !== undefined) closeOverlay(top.id);
          else {
            fullState = fsMod.fullScreenHostReducer(fullState, { type: "escape" });
            activeFullComp = null;
            emit();
          }
        } else if (outcome === "panel") {
          activePanelKind = null;
          activePanelComp = null;
          emit();
        }
        return outcome;
      },
      dispose: () => {
        root.unmount();
        mountEl.remove();
      },
    };
  });
}

test("Wave 4 Lane 4C: 6 windows + 4 overlays on single shared PortGameClient, live commands, Vietnamese IME, F1 Wiki suspend/resume, EscRouter unwind", async ({
  page,
}) => {
  test.setTimeout(120_000);
  const consoleErrors: string[] = [];
  const webglWarnings: string[] = [];
  const pageErrors: string[] = [];

  await page.addInitScript(() => {
    window.__ttdWorkerSpawns = 0;
    window.__ttdActiveWorkers = 0;
    const NativeWorker = window.Worker;
    class CountingWorker extends NativeWorker {
      private terminated = false;
      constructor(scriptURL: string | URL, options?: WorkerOptions) {
        super(scriptURL, options);
        window.__ttdWorkerSpawns = (window.__ttdWorkerSpawns ?? 0) + 1;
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
    if (msg.type() === "error") consoleErrors.push(`${text} @ ${msg.location().url}`);
    else if (msg.type() === "warning" && WEBGL_ERROR_RE.test(text) && !BENIGN_SWIFTSHADER_PERF_RE.test(text)) {
      webglWarnings.push(text);
    }
  });
  page.on("requestfailed", (req) => console.error("[requestfailed]", req.url(), req.failure()?.errorText));
  page.on("pageerror", (err) => pageErrors.push(err.message));

  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 25_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });

  const spawnsBeforeHarness = await page.evaluate(() => window.__ttdWorkerSpawns ?? 0);
  await installWave4CHarness(page);

  const regs = await page.evaluate(() => window.__wave4c!.checkRegistries());
  for (const exp of EXPECTED_WINDOWS) {
    const found = regs.windows.find((w) => w.kind === exp.kind);
    expect(found, `Missing window route ${exp.kind}`).toBeDefined();
    expect(found?.surface).toBe(exp.surface);
    expect(found?.hotkey).toBe(exp.hotkey);
  }
  for (const exp of EXPECTED_OVERLAYS) {
    const found = regs.overlays.find((o) => o.id === exp.id);
    expect(found, `Missing overlay ${exp.id}`).toBeDefined();
    expect(found?.zLayer).toBe(exp.zLayer);
  }

  // 1) Abode full screen + live command roundtrip + F1 Wiki suspend/resume.
  await page.evaluate(() => window.__wave4c!.openWindow("abode"));
  await expect(page.getByTestId("abode-place-name")).toBeVisible({ timeout: 20_000 });
  await assertNoMissingOrRawTokens(page, "window-abode", "en/abode");
  await waitForRenderSettle(page);
  await page.screenshot({ path: PNG_ABODE, fullPage: false, timeout: 20_000 });
  const openCaveBtn = page.getByTestId("btn-abode-op-open");
  await expect(openCaveBtn).toBeDisabled();
  await page.locator("#abode-open-tile-input").fill("1,1");
  await expect(openCaveBtn).toBeEnabled({ timeout: 10_000 });
  await openCaveBtn.click();
  await expect(openCaveBtn).toContainText("Confirm Open?", { timeout: 5_000 });
  await expect(page.getByTestId("abode-command-status")).toContainText("1,1");
  await openCaveBtn.click();
  await expect(page.getByTestId("abode-command-status")).not.toContainText(
    "Click again to confirm",
    { timeout: 15_000 },
  );
  await expect(page.getByTestId("abode-command-status")).toBeVisible({ timeout: 15_000 });

  await page.evaluate(() => window.__wave4c!.triggerF1Suspend());
  expect(await page.evaluate(() => window.__wave4c!.getState().fullScreenVisible)).toBe(false);
  expect(await page.evaluate(() => window.__wave4c!.getState().wikiSuspended)).toBe(true);
  const wikiBtn = page.getByTestId("btn-open-window-wiki");
  if ((await wikiBtn.count()) === 0 || !(await wikiBtn.isVisible())) {
    await page.getByTestId("btn-rail-more").click();
    await expect(wikiBtn).toBeVisible({ timeout: 10_000 });
  }
  await wikiBtn.click();
  await expect(page.getByTestId("window-host-drawer")).toHaveAttribute("data-window-kind", "wiki", { timeout: 15_000 });
  await page.getByTestId("btn-window-close").click();
  await page.evaluate(() => window.__wave4c!.triggerResumeFromWiki());
  expect(await page.evaluate(() => window.__wave4c!.getState().fullScreenVisible)).toBe(true);
  await expect(page.getByTestId("window-abode")).toBeVisible();

  // 2) Auction full screen + 2% escrow preview + claim box roundtrip.
  await page.evaluate(() => window.__wave4c!.openWindow("auction"));
  await expect(page.getByTestId("auction-balance")).toBeVisible({ timeout: 20_000 });
  await expect(page.getByTestId("auction-escrow-held")).not.toContainText("-0 LT");
  // Expand Wave 20's collapsible Consign Item drawer when collapsed (non-announced active session).
  const consignReserve = page.getByTestId("auction-consign-reserve");
  if (!(await consignReserve.isVisible())) {
    await page.getByRole("button", { name: /Consign Item/i }).click();
  }
  await expect(consignReserve).toBeVisible({ timeout: 10_000 });
  await consignReserve.fill("500");
  await expect(page.getByTestId("auction-escrow-preview")).toContainText("10 LT");
  await assertNoMissingOrRawTokens(page, "window-auction", "en/auction");
  await waitForRenderSettle(page);
  await page.screenshot({ path: PNG_AUCTION, fullPage: false, timeout: 20_000 });
  const claimBoxBtn = page.getByTestId("btn-auction-claim-box");
  await expect(claimBoxBtn).toContainText("(0/0)");
  await expect(claimBoxBtn).toBeDisabled();
  const sessionsList = page.getByTestId("auction-sessions-list");
  if (!(await sessionsList.isVisible())) {
    await page.getByTestId("btn-auction-toggle-sessions").click();
  }
  await expect(sessionsList).toBeVisible({ timeout: 10_000 });
  const enterButtons = page.locator('[data-testid="auction-sessions-list"] button', { hasText: /^Enter$/ });
  expect(await enterButtons.count()).toBeGreaterThan(0);
  const enabledEnter = page.locator('[data-testid="auction-sessions-list"] button:not([disabled])', { hasText: /^Enter$/ });
  if ((await enabledEnter.count()) > 0) {
    await enabledEnter.first().click();
    await expect(page.getByTestId("auction-command-status")).toBeVisible({ timeout: 15_000 });
  } else {
    await expect(enterButtons.first()).toBeDisabled();
  }

  // 3) Refining full screen + tabs + material_picker integration.
  await page.evaluate(() => window.__wave4c!.openWindow("refining"));
  await expect(page.getByTestId("refining-balance")).toBeVisible({ timeout: 20_000 });
  await assertNoMissingOrRawTokens(page, "window-refining", "en/refining");
  await waitForRenderSettle(page);
  await page.screenshot({ path: PNG_REFINING, fullPage: false, timeout: 20_000 });
  await page.getByTestId("refining-tab-kiln").click();
  await expect(page.getByTestId("refining-kiln-panel")).toBeVisible();
  await page.getByTestId("refining-tab-items").click();
  await expect(page.getByTestId("refining-items-panel")).toBeVisible();
  await page.getByTestId("refining-tab-recipes").click();
  await page.getByTestId("btn-refining-pick-material").click();
  await expect(page.getByTestId("overlay-material_picker")).toBeVisible({ timeout: 15_000 });
  await page.getByTestId("picker-mode-companion").click();
  await expect(page.getByTestId("picker-companions-virtual")).toBeVisible({ timeout: 15_000 });
  await page.getByTestId("picker-mode-item").click();
  await page.locator("#material-picker-search").fill("Kiếm");
  await expect(page.locator("#material-picker-search")).toHaveValue("Kiếm");
  await page.getByTestId("btn-picker-close").click();

  // 4) Talismans full screen + disabled unslotted Phù Bảo latches + tab switching (`RC8B-P1-12` / `W13-E2E-02`).
  await page.evaluate(() => window.__wave4c!.openWindow("talismans"));
  await expect(page.getByTestId("talismans-pattern-count")).toBeVisible({ timeout: 20_000 });
  await assertNoMissingOrRawTokens(page, "window-talismans", "en/talismans");
  const safetyLatchBtn = page.getByTestId("btn-phu-bao-safety-latch");
  const autoArmBtn = page.getByTestId("btn-phu-bao-auto-arm");
  await expect(safetyLatchBtn).toBeVisible();
  await expect(safetyLatchBtn).toBeDisabled();
  await expect(safetyLatchBtn).toHaveAttribute("title", /Phù Bảo/);
  await expect(autoArmBtn).toBeVisible();
  await expect(autoArmBtn).toBeDisabled();
  await expect(autoArmBtn).toHaveAttribute("title", /Phù Bảo/);
  await page.getByTestId("talismans-tab-arsenal").click();
  await page.getByTestId("talismans-tab-guards").click();
  await page.evaluate(() => window.__wave4c!.closeWindow());

  // 5) Beasts & 6) Barter side panels.
  await page.evaluate(() => window.__wave4c!.openWindow("beasts"));
  await expect(page.getByTestId("beasts-count")).toBeVisible({ timeout: 20_000 });
  await assertNoMissingOrRawTokens(page, "window-beasts", "en/beasts");

  await page.evaluate(() => window.__wave4c!.openWindow("barter"));
  await expect(page.getByTestId("barter-partner-name")).toBeVisible({ timeout: 20_000 });
  await expect(page.getByTestId("barter-balance-meter")).toBeVisible();
  await assertNoMissingOrRawTokens(page, "window-barter", "en/barter");
  await page.evaluate(() => window.__wave4c!.closeWindow());

  // 7) GameMenu overlay: live TTD2 SaveToSlot -> LoadTtd2 -> Help/Credits -> DeleteSaveSlot.
  await page.evaluate(() => window.__wave4c!.openOverlay("game_menu"));
  await expect(page.getByTestId("overlay-game_menu")).toBeVisible({ timeout: 15_000 });
  await assertNoMissingOrRawTokens(page, "overlay-game_menu", "en/game_menu");
  // Wave 20 opens GameMenu on the main pause menu; navigate into the Save subpage.
  await page.getByTestId("game-menu-tab-saves").click();
  await page.locator("#game-menu-save-label").fill("Bản lưu Vân Hải");
  await expect(page.locator("#game-menu-save-label")).toHaveValue("Bản lưu Vân Hải");
  await page.getByTestId("btn-save-slot-new").click();
  await expect(page.getByTestId("game-menu-status")).toContainText("TTD2", { timeout: 25_000 });
  const savedStatusText = (await page.getByTestId("game-menu-status").innerText()).trim();
  const savedSlotMatch = /Saved (slot_\d+)/.exec(savedStatusText);
  expect(savedSlotMatch, `Unexpected save status: ${savedStatusText}`).not.toBeNull();
  const savedSlotId = savedSlotMatch![1]!;
  const loadSlotBtn = page.getByTestId(`btn-load-slot-${savedSlotId}`);
  await loadSlotBtn.click();
  await expect(loadSlotBtn).toContainText("Confirm Load?", { timeout: 5_000 });
  await loadSlotBtn.click();
  await expect(page.getByTestId("overlay-game_menu")).toHaveCount(0, { timeout: 25_000 });
  await page.evaluate(() => window.__wave4c!.openOverlay("game_menu"));
  await expect(page.getByTestId("overlay-game_menu")).toBeVisible({ timeout: 15_000 });
  await page.getByTestId("game-menu-tab-help").click();
  await page.getByTestId("btn-game-menu-back").click();
  await page.getByTestId("game-menu-tab-credits").click();
  await page.getByTestId("btn-game-menu-back").click();
  await page.getByTestId("game-menu-tab-saves").click();
  const deleteSlotBtn = page.getByTestId(`btn-delete-slot-${savedSlotId}`);
  await deleteSlotBtn.click();
  await expect(deleteSlotBtn).toContainText("Confirm Delete?", { timeout: 5_000 });
  await deleteSlotBtn.click();
  await expect(page.getByTestId("game-menu-status")).toContainText(`Deleted ${savedSlotId}`, { timeout: 10_000 });
  await page.getByTestId("btn-game-menu-back").click();
  await page.getByTestId("btn-game-menu-return-title").click();

  // 8) TitleNewGameModal overlay: Vietnamese UncontrolledTextInput + screenshot.
  await expect(page.getByTestId("overlay-title_new_game")).toBeVisible({ timeout: 15_000 });
  await assertNoMissingOrRawTokens(page, "overlay-title_new_game", "en/title_new_game");
  await page.locator("#title-name-input").fill("Nguyễn Thanh Vân");
  await expect(page.locator("#title-name-input")).toHaveValue("Nguyễn Thanh Vân");
  await page.locator("#title-seed-input").fill("42");
  await expect(page.locator("#title-seed-input")).toHaveValue("42");
  await waitForRenderSettle(page);
  await page.screenshot({ path: PNG_TITLE_MENU, fullPage: false, timeout: 20_000 });
  await page.getByTestId("btn-title-continue").click();

  // 9) EventDialogueModal overlay + safe parseMarkup links.
  await page.evaluate(() =>
    window.__wave4c!.openOverlay("event_modal", {
      kind: "event",
      event_id: "ev_test_1",
      title: "Cloud Gate Omen",
      body_markup: "An elder from [[v1|Thanh Vân]] whispers [i]three paths remain[/i].",
      choices: [{ choice_id: "c1", label: "Listen quietly", hint: "No cost", disabled: false }],
    }),
  );
  await expect(page.getByTestId("event-body-markup").locator("button.ttd-tooltip-link")).toHaveText("Thanh Vân");
  await assertNoMissingOrRawTokens(page, "overlay-event_modal", "en/event_modal");

  // 10) EscRouter layered unwind: modal (`game_menu`) -> z7 (`event_modal`) -> full_screen (`abode`).
  await page.evaluate(() => window.__wave4c!.openWindow("abode"));
  await page.evaluate(() => window.__wave4c!.openOverlay("game_menu"));
  expect(await page.evaluate(() => window.__wave4c!.triggerEscape())).toBe("modal");
  expect(await page.evaluate(() => window.__wave4c!.getState().activeOverlayIds)).toEqual(["event_modal"]);
  expect(await page.evaluate(() => window.__wave4c!.triggerEscape())).toBe("z7");
  expect(await page.evaluate(() => window.__wave4c!.getState().activeOverlayIds)).toEqual([]);
  expect(await page.evaluate(() => window.__wave4c!.triggerEscape())).toBe("z7");
  expect(await page.evaluate(() => window.__wave4c!.getState().fullScreenVisible)).toBe(false);

  // Switch locale to Vietnamese and assert zero [MISSING: / {token} across all 6 windows & overlays.
  await page.getByTestId("btn-open-settings").click();
  await page.getByTestId("btn-locale-vi").click();
  await waitForLocaleApplied(page, "vi");
  await page.getByTestId("btn-close-settings").click();

  for (const w of EXPECTED_WINDOWS) {
    await page.evaluate((kind) => window.__wave4c!.openWindow(kind), w.kind);
    await expect(page.getByTestId(`window-${w.kind}`)).toBeVisible({ timeout: 20_000 });
    await waitForRenderSettle(page);
    await assertNoMissingOrRawTokens(page, `window-${w.kind}`, `vi/${w.kind}`);
  }
  await page.evaluate(() => window.__wave4c!.closeWindow());

  // Assert SINGLE active shared PortGameClient worker and ZERO extra spawns from any window/overlay.
  const workerStats = await page.evaluate(() => ({
    spawns: window.__ttdWorkerSpawns ?? 0,
    active: window.__ttdActiveWorkers ?? 0,
  }));
  expect(workerStats.active).toBe(1);
  expect(workerStats.spawns).toBe(spawnsBeforeHarness);

  for (const pngPath of [PNG_ABODE, PNG_AUCTION, PNG_REFINING, PNG_TITLE_MENU]) {
    expect(fs.statSync(pngPath).size, `${path.basename(pngPath)} too small`).toBeGreaterThan(25_000);
  }
  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
