import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import { waitForLocaleApplied, waitForRenderSettle } from "./helpers/wait_helpers.js";
import { installWave4DTestHost } from "./wave4_windows_2b_harness.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2",
);
const Y200_FIXTURE_PATH = path.resolve(
  __dirname,
  "../../../tests/sim-oracle-tests/fixtures/y200_prestate.json",
);

function readY200LivingCountFormatted(): string {
  const parsed = JSON.parse(fs.readFileSync(Y200_FIXTURE_PATH, "utf8")) as {
    db?: { tables?: { people?: unknown } };
    people?: unknown;
  };
  const rawPeople = parsed.db?.tables?.people ?? parsed.people;
  const peopleArr = Array.isArray(rawPeople)
    ? rawPeople
    : rawPeople !== null && typeof rawPeople === "object"
      ? Object.values(rawPeople)
      : [];
  const living = peopleArr.filter(
    (p): p is { alive?: boolean } => p !== null && typeof p === "object" && (p as { alive?: boolean }).alive !== false,
  ).length;
  return living.toLocaleString("en-US");
}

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

async function assertCleanText(page: Page, testId: string, label: string): Promise<void> {
  const txt = await page.getByTestId(testId).innerText();
  expect(txt, `${label}: contains [MISSING:`).not.toContain("[MISSING:");
  expect(txt, `${label}: contains raw {token}`).not.toMatch(RAW_TOKEN_RE);
}

test("Wave 4 Lane 4D: 6 windows + 5 overlays + 5 shared components + non_combat_fx on single shared PortGameClient", async ({
  page,
}) => {
  test.setTimeout(180_000);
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

  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", {
    timeout: 20_000,
  });

  const fixtureLiving = readY200LivingCountFormatted();
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText(fixtureLiving, {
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
      // Wave 20 `TribulationConfirmGrid` dropped `data-testid="tribulation-preflight"` on the
      // Pre-Flight Loadout Check quadrant (reported to coordinator); assert the live grid + section.
      await expect(page.getByTestId("tribulation-confirm-grid")).toBeVisible();
      await expect(page.getByText(/PRE-FLIGHT LOADOUT CHECK/i)).toBeVisible();
      await page.getByTestId("btn-tribulation-preview-aura").click();
    } else if (win.kind === "succession") {
      await expect(page.getByTestId("btn-succession-succeed")).toBeVisible({ timeout: 15_000 });
    } else if (win.kind === "character_finder") {
      await expect(page.getByTestId("character-finder-virtual-list")).toBeVisible({ timeout: 20_000 });
      const totalRows = Number(
        (await page.getByTestId("character-finder-virtual-list").getAttribute("data-total-rows")) ?? "0",
      );
      expect(totalRows).toBeGreaterThanOrEqual(5_000);
      await waitForRenderSettle(page);
      await page.screenshot({ path: PNG_FINDER, fullPage: false, timeout: 20_000 });

      // Test Vietnamese-safe UncontrolledTextInput filter + deterministic loading/query attrs (`W13-E2E-03`).
      const input = page.locator("#character-finder-search");
      const totalEl = page.getByTestId("character-finder-total");
      await input.fill("Trần");
      await expect(input).toHaveValue("Trần");
      await expect(totalEl).toHaveAttribute("data-query", "tran", { timeout: 15_000 });
      await expect(totalEl).toHaveAttribute("data-loading", "false", { timeout: 15_000 });
      await expect
        .poll(
          async () => {
            const raw = ((await totalEl.textContent()) ?? "").replace(/,/g, "").trim();
            const n = Number(raw);
            return Number.isFinite(n) ? n : -1;
          },
          { timeout: 15_000 },
        )
        .toBeGreaterThan(0);
      const filteredTotal = Number(
        ((await totalEl.textContent()) ?? "0").replace(/,/g, "").trim(),
      );
      expect(filteredTotal).toBeGreaterThan(0);
      expect(filteredTotal).toBeLessThan(totalRows);

      // First Escape blurs input without closing panel.
      await page.keyboard.press("Escape");
      expect(await page.evaluate(() => window.__ttdTestHost4D?.getWindowKind())).toBe("character_finder");

      await input.fill("");
      await expect(totalEl).toHaveAttribute("data-query", "", { timeout: 15_000 });
      await expect(totalEl).toHaveAttribute("data-loading", "false", { timeout: 15_000 });
      await expect
        .poll(
          async () => Number(((await totalEl.textContent()) ?? "0").replace(/,/g, "").trim()),
          { timeout: 15_000 },
        )
        .toBe(totalRows);
    } else if (win.kind === "codex") {
      await expect(page.getByTestId("codex-progress")).toBeVisible({ timeout: 15_000 });
      await expect(page.getByTestId("codex-virtual-list")).toBeVisible();
      await page.getByTestId("codex-tab-origins").click();
      await expect(page.getByTestId("codex-achievements-count")).toBeVisible();
      await page.getByTestId("codex-tab-lives").click();
      await page.getByTestId("codex-tab-entries").click();
    } else if (win.kind === "economy") {
      // Wave 20 opens Economy on `goods` tab by default; verify KPI strip, then switch to `overview` for Conservation SVG.
      await expect(page.getByTestId("economy-ledger-status")).toBeVisible({ timeout: 15_000 });
      await page.getByTestId("economy-tab-overview").click();
      await expect(page.getByTestId("economy-conservation-svg")).toBeVisible({ timeout: 15_000 });
      await page.getByTestId("economy-tab-markets").click();
      await page.getByTestId("economy-tab-arbitrage").click();
      await expect(page.getByTestId("economy-arbitrage-tab")).toBeVisible();
      await page.getByTestId("economy-tab-overview").click();
    } else if (win.kind === "world_legends") {
      // Wave 20 replaced `legends-eras-svg`/`legends-powers-svg` with `legends-century-sparkline`
      // and moved Immortals under `legends-tab-dynasties`.
      await expect(page.getByTestId("legends-century-sparkline")).toBeVisible({ timeout: 15_000 });
      await waitForRenderSettle(page);
      await page.screenshot({ path: PNG_LEGENDS, fullPage: false, timeout: 20_000 });
      await page.getByTestId("legends-tab-wars").click();
      await page.getByTestId("legends-tab-dynasties").click();
      await page.getByTestId("legends-tab-ledger").click();
      await page.getByTestId("legends-tab-eras").click();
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
      await waitForRenderSettle(page);
      await page.screenshot({ path: PNG_GOD_MODE, fullPage: false, timeout: 20_000 });
      // Verify live command dispatch reaches SimHost (honest ack or pending_lane_4b seam message).
      // Enable Sandbox Mode before dispatching divine ops (`god-op-*` stays disabled otherwise).
      await page.getByTestId("btn-god-sandbox-toggle").click();
      await page.getByTestId("btn-god-sandbox-confirm").click();
      await expect(page.getByTestId("god-op-grant_stones")).toBeEnabled({ timeout: 10_000 });
      await page.getByTestId("god-op-grant_stones").click();
      await expect(page.getByTestId("god-command-status")).toBeVisible({ timeout: 10_000 });
    } else if (id === "observer_journal") {
      await expect(page.getByTestId("observer-mode-status")).toBeVisible({ timeout: 15_000 });
      await page.getByTestId("observer-preset-standard").click();
      await expect(page.getByTestId("observer-command-status")).toBeVisible({ timeout: 10_000 });
      await waitForRenderSettle(page);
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
  await waitForLocaleApplied(page, "vi");
  await page.getByTestId("btn-close-settings").click();
  await expect(page.getByTestId("settings-modal")).toHaveCount(0);

  for (const win of WAVE4B_WINDOWS) {
    await page.evaluate(
      (args) => window.__ttdTestHost4D?.openWindow(args.kind, args.surface, args.title),
      win,
    );
    await expect(page.getByTestId(`window-${win.kind}`)).toBeVisible({ timeout: 15_000 });
    await waitForRenderSettle(page);
    await assertCleanText(page, `window-${win.kind}`, `vi/${win.kind}`);
  }
  await page.evaluate(() => window.__ttdTestHost4D?.closeWindow());

  for (const id of WAVE4B_OVERLAYS) {
    await page.evaluate((overlayId) => window.__ttdTestHost4D?.openOverlay(overlayId), id);
    await expect(page.getByTestId(`overlay-${id}`)).toBeVisible({ timeout: 15_000 });
    await waitForRenderSettle(page);
    await assertCleanText(page, `overlay-${id}`, `vi/overlay/${id}`);
    await page.evaluate((overlayId) => window.__ttdTestHost4D?.closeOverlay(overlayId), id);
  }

  // 4) Switch locale to Simplified Chinese (`zh_CN`) and verify zero [MISSING: / raw {token} (`RC15-8C-P3-01`).
  await page.getByTestId("btn-open-settings").click();
  await expect(page.getByTestId("settings-modal")).toBeVisible();
  await page.getByTestId("btn-locale-zh_CN").click();
  await waitForLocaleApplied(page, "zh_CN");
  await page.getByTestId("btn-close-settings").click();
  await expect(page.getByTestId("settings-modal")).toHaveCount(0);

  for (const win of WAVE4B_WINDOWS) {
    await page.evaluate(
      (args) => window.__ttdTestHost4D?.openWindow(args.kind, args.surface, args.title),
      win,
    );
    await expect(page.getByTestId(`window-${win.kind}`)).toBeVisible({ timeout: 15_000 });
    await waitForRenderSettle(page);
    await assertCleanText(page, `window-${win.kind}`, `zh_CN/${win.kind}`);
  }
  await page.evaluate(() => window.__ttdTestHost4D?.closeWindow());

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
