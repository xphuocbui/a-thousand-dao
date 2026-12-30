import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import {
  L6_ALL_OVERLAYS,
  L6_ALL_ROUTES,
  L6_LOCALES,
  L6_VIEWPORTS,
  assertCjkFontLoaded,
  attachErrorCollectors,
  auditLayout,
  auditLocaleText,
  closeAllShellSurfaces,
  installL6Host,
  installWorkerCounter,
  switchLocale,
  type LayoutIssue,
  type L6Locale,
  type L6RouteSpec,
} from "./helpers/l6_matrix_helpers.js";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2/wave5",
);

const RAW_SNAKE_KINDS = [
  "abode",
  "auction",
  "dao_do",
  "refining",
  "talismans",
  "tribulation",
  "succession",
  "fight",
] as const;

async function waitForDaoDoReady(page: Page): Promise<void> {
  await expect(page.getByTestId("dao-loading")).toHaveCount(0, { timeout: 60_000 });
  await page.waitForFunction(
    () => {
      const fn = window.__ttdDaoDoStats;
      if (typeof fn !== "function") return false;
      try {
        const stats = fn();
        return stats.mode === "main" && stats.nodeCount === 8066 && stats.edgeCount === 8933;
      } catch {
        return false;
      }
    },
    { timeout: 60_000 },
  );
}

async function waitForFightReady(page: Page): Promise<number> {
  await expect(page.getByTestId("fight-screen")).toBeVisible({ timeout: 20_000 });
  await expect(page.getByTestId("fight-loading")).toHaveCount(0, { timeout: 60_000 });
  await expect(page.getByTestId("fight-error")).toHaveCount(0);
  const stats = await page.waitForFunction(
    () => {
      const fn = window.__ttdFightStats;
      if (typeof fn !== "function") return null;
      const s = fn();
      return s.render.mounted && s.info.durationMs > 0 ? s : null;
    },
    { timeout: 25_000 },
  ).then((h) => h.jsonValue());
  expect(stats).not.toBeNull();
  return stats!.info.durationMs;
}

// Wave 20 moved `economy-conservation-svg` off the default `goods` tab onto `overview`,
// and replaced `legends-eras-svg` with `legends-century-sparkline`.
const WAVE20_READY_TEST_ID_OVERRIDES: Readonly<Record<string, string>> = {
  economy: "economy-ledger-status",
  world_legends: "legends-century-sparkline",
};

function resolveReadyTestId(spec: L6RouteSpec): string {
  return WAVE20_READY_TEST_ID_OVERRIDES[spec.kind] ?? spec.readyTestId;
}

async function openRoute(page: Page, spec: L6RouteSpec): Promise<string> {
  const readyTestId = resolveReadyTestId(spec);
  if (spec.openMethod === "launcher") {
    const btn = page.getByTestId(`btn-open-window-${spec.kind}`);
    if ((await btn.count()) === 0 || !(await btn.isVisible())) {
      await page.getByTestId("btn-rail-more").click();
      await expect(btn).toBeVisible({ timeout: 10_000 });
    }
    await btn.click();
    await expect(page.getByTestId(readyTestId)).toBeVisible({ timeout: 45_000 });
    return spec.surface === "full_screen"
      ? '[data-testid="full-screen-host"]'
      : '[data-testid="window-host-drawer"]';
  }
  if (spec.openMethod === "hotkey") {
    await page.keyboard.press(spec.hotkey!);
    await expect(page.getByTestId(readyTestId)).toBeVisible({ timeout: 45_000 });
    return spec.surface === "full_screen"
      ? '[data-testid="full-screen-host"]'
      : '[data-testid="window-host-drawer"]';
  }
  await page.evaluate(
    ({ kind, surface, title }) => window.__ttdL6Host!.openWindow(kind, surface, title),
    { kind: spec.kind, surface: spec.surface, title: spec.title },
  );
  await expect(page.getByTestId(readyTestId)).toBeVisible({ timeout: 45_000 });
  return '[data-testid="l6-fullscreen-host"]';
}

// Sharded L6 Matrix: 6 independent (viewport x locale) cells so Playwright `--shard=k/N` and
// parallel CI workers distribute the 24 routes + fight + 8 overlays cleanly without an 18m monolith.
for (const vp of L6_VIEWPORTS) {
  for (const loc of L6_LOCALES) {
    test(`Wave 5 Lane 5A L6 Matrix [${vp.tag}/${loc}]: 24 routes + fight + 8 overlays`, async ({
      page,
    }) => {
      test.setTimeout(300_000);
      const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
      await installWorkerCounter(page);
      fs.mkdirSync(EVIDENCE_DIR, { recursive: true });

      await page.setViewportSize({ width: vp.width, height: vp.height });
      await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
      await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
      await page.getByTestId("btn-import-y200").click();
      await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });

      await installL6Host(page);

      // Verify Wave 4 P2 #4 fix: every full-screen title is cleanly formatted/localized in this locale.
      for (const kind of RAW_SNAKE_KINDS) {
        const title = await page.evaluate(
          ({ k, l }) => window.__ttdL6Host!.getLocalizedFullScreenTitle(k, l),
          { k: kind, l: loc },
        );
        expect(title.trim().length, `${loc}/${kind} empty title`).toBeGreaterThan(0);
        expect(title, `${loc}/${kind} raw snake_case title "${title}"`).not.toBe(kind);
        expect(title, `${loc}/${kind} contains underscore "${title}"`).not.toContain("_");
        if (loc === "en" || loc === "vi") {
          expect(title, `${loc}/${kind} lowercase raw title "${title}"`).not.toBe(kind.replace(/_/g, " "));
        }
      }

      const layoutDefects: Array<{ ctx: string; issue: LayoutIssue }> = [];
      const localeDefects: string[] = [];
      const zhMissingSummary: Record<string, number> = {};

      const recordAudit = async (ctx: string, auditLoc: L6Locale, selectors: readonly string[]) => {
        const issues = await auditLayout(page, selectors);
        for (const issue of issues) {
          layoutDefects.push({ ctx, issue });
        }
        for (const sel of selectors) {
          if ((await page.locator(sel).count()) === 0) continue;
          const summary = await auditLocaleText(page, sel);
          if (summary.rawTokens.length > 0) {
            localeDefects.push(`${ctx} ${sel} rawTokens=${summary.rawTokens.join(",")}`);
          }
          if (auditLoc === "en" || auditLoc === "vi") {
            if (summary.missingCount > 0) {
              localeDefects.push(`${ctx} ${sel} missing=${summary.sampleMissing.join(",")}`);
            }
          } else if (summary.missingCount > 0) {
            zhMissingSummary[`${ctx} ${sel}`] = summary.missingCount;
          }
        }
      };

      await waitForRenderSettle(page);
      console.info(`[l6-phase] ${vp.tag}/${loc} start`);
      await switchLocale(page, loc);

      if (loc === "zh_CN" && vp.tag === "1080p") {
        const cjk = await assertCjkFontLoaded(page);
        expect(cjk.declared, "Noto Serif CJK SC @font-face must be declared").toBe(true);
        expect(cjk.loaded, `Noto Serif CJK SC must load: ${cjk.statusList.join(", ")}`).toBe(true);
      }

      // Audit base map shell.
      await recordAudit(`${vp.tag}/${loc}/map`, loc, [
        '[data-testid="top-hud-bar"]',
        '[data-testid="shell-window-launchers"]',
        '[data-testid="province-ledger-panel"]',
        '[data-testid="outliner-panel"]',
        '[data-testid="turn-controls"]',
      ]);

      if (vp.tag === "1080p" && loc === "en") {
        await waitForRenderSettle(page);
        await page.screenshot({
          path: path.join(EVIDENCE_DIR, "l6_map_1080p_en.png"),
          fullPage: false,
          timeout: 25_000,
        });
      }
      if (vp.tag === "720p" && loc === "vi") {
        await waitForRenderSettle(page);
        await page.screenshot({
          path: path.join(EVIDENCE_DIR, "l6_map_720p_vi.png"),
          fullPage: false,
          timeout: 25_000,
        });
      }

      // Audit all 24 routed kinds + fight.
      for (const spec of L6_ALL_ROUTES) {
        console.info(`[l6-route] ${vp.tag}/${loc}/${spec.kind}`);
        await closeAllShellSurfaces(page);
        const hostSel = await openRoute(page, spec);

        if (spec.kind === "dao_do") {
          await waitForDaoDoReady(page);
          if (vp.tag === "1080p" && loc === "en") {
            await page.evaluate(() => window.__ttdDaoDoControls?.fitView());
            await waitForRenderSettle(page);
            await page.screenshot({
              path: path.join(EVIDENCE_DIR, "l6_dao_do_1080p.png"),
              fullPage: false,
              timeout: 25_000,
            });
          }
        } else if (spec.kind === "fight") {
          const durationMs = await waitForFightReady(page);
          if (vp.tag === "1080p" && loc === "en") {
            const playBtn = page.getByTestId("btn-fight-play-pause");
            if ((await playBtn.textContent())?.trim() === "Pause") await playBtn.click();
            const midMs = Math.min(durationMs, Math.max(200, Math.round((durationMs * 0.5) / 10) * 10));
            await page.evaluate((ms) => window.__ttdFightControls?.setTimeMs(ms), midMs);
            await waitForRenderSettle(page);
            await page.screenshot({
              path: path.join(EVIDENCE_DIR, "l6_fight_1080p.png"),
              fullPage: false,
              timeout: 25_000,
            });
          }
        } else {
          await waitForRenderSettle(page);
        }

        if (spec.surface === "full_screen") {
          const headerSel =
            spec.openMethod === "host"
              ? '[data-testid="l6-fullscreen-title"]'
              : '[data-testid="fullscreen-host-title"]';
          const hdrText = (await page.locator(headerSel).innerText()).trim();
          expect(hdrText, `${vp.tag}/${loc}/${spec.kind} header raw`).not.toBe(spec.kind);
          expect(hdrText, `${vp.tag}/${loc}/${spec.kind} header underscore`).not.toContain("_");
        }

        if (vp.tag === "1080p" && loc === "zh_CN" && spec.kind === "character") {
          await waitForRenderSettle(page);
          await page.screenshot({
            path: path.join(EVIDENCE_DIR, "l6_character_1080p_zh.png"),
            fullPage: false,
            timeout: 25_000,
          });
        }
        if (vp.tag === "1080p" && loc === "en" && spec.kind === "abode") {
          await waitForRenderSettle(page);
          await page.screenshot({
            path: path.join(EVIDENCE_DIR, "l6_abode_1080p_en.png"),
            fullPage: false,
            timeout: 25_000,
          });
        }

        await recordAudit(`${vp.tag}/${loc}/${spec.kind}`, loc, [hostSel]);
        await closeAllShellSurfaces(page);
      }

      // Audit all 8 self-rendering overlays.
      for (const ov of L6_ALL_OVERLAYS) {
        await page.evaluate(
          ({ id, payload }) => window.__ttdL6Host!.openOverlay(id, payload),
          { id: ov.id, payload: ov.payload ?? null },
        );
        const ovSel = `[data-testid="overlay-${ov.id}"]`;
        await expect(page.locator(ovSel)).toBeVisible({ timeout: 20_000 });
        await waitForRenderSettle(page);
        await recordAudit(`${vp.tag}/${loc}/overlay/${ov.id}`, loc, [ovSel]);
        await page.evaluate((id) => window.__ttdL6Host!.closeOverlay(id), ov.id);
        await expect(page.locator(ovSel)).toHaveCount(0, { timeout: 10_000 });
      }

      const workerStats = await page.evaluate(() => ({
        active: window.__ttdL6ActiveWorkers ?? 0,
        spawns: window.__ttdL6Spawns ?? 0,
      }));
      await page.evaluate(() => window.__ttdL6Host?.dispose());

      console.info(
        `[wave5_l6_matrix:${vp.tag}/${loc}] ${JSON.stringify({
          routes: L6_ALL_ROUTES.length,
          overlays: L6_ALL_OVERLAYS.length,
          viewport: vp.tag,
          locale: loc,
          activeWorkers: workerStats.active,
          workerSpawns: workerStats.spawns,
          layoutDefectCount: layoutDefects.length,
          localeDefectCount: localeDefects.length,
          zhMissingBuckets: Object.keys(zhMissingSummary).length,
        })}`,
      );
      if (layoutDefects.length > 0) {
        console.error("[L6 layout defects sample]", layoutDefects.slice(0, 40));
      }
      if (localeDefects.length > 0) {
        console.error("[L6 locale defects sample]", localeDefects.slice(0, 40));
      }
      if (Object.keys(zhMissingSummary).length > 0) {
        console.info("[L6 zh_CN Beta missing summary]", zhMissingSummary);
      }

      expect(workerStats.active, "Single shared PortGameClient worker only").toBeLessThanOrEqual(1);
      expect(workerStats.spawns, "No duplicate worker spawns beyond StrictMode").toBeLessThanOrEqual(2);
      expect(localeDefects, `Locale defects:\n${localeDefects.slice(0, 25).join("\n")}`).toEqual([]);
      expect(
        layoutDefects,
        `Layout defects:\n${layoutDefects.slice(0, 25).map((d) => `${d.ctx} [${d.issue.kind}] ${d.issue.detail}`).join("\n")}`,
      ).toEqual([]);
      expect(consoleErrors).toEqual([]);
      expect(pageErrors).toEqual([]);
      expect(webglWarnings).toEqual([]);
    });
  }
}

test("Wave 5 Lane 5A (2/2): Photosensitivity (<=3 flash/s + reduced_motion), F1 Wiki suspend/resume, EscRouter unwind, and 30-cycle ResourceScope leak gate", async ({
  page,
}) => {
  test.setTimeout(240_000);
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await installWorkerCounter(page);

  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });

  await installL6Host(page);

  // 1) Non-combat FX photosensitivity <= 3 flash/s + reduced_motion.
  const ncFx = await page.evaluate(() => window.__ttdL6Host!.runNonCombatFxCheck());
  expect(ncFx.triggered).toEqual([true, false, true, true, false]);
  expect(ncFx.recent).toBeLessThanOrEqual(3);
  expect(ncFx.strobeAmplitude).toBe(0);

  // 2) Map 30-cycle ResourceScope leak gate (Δgeometries = Δtextures = 0).
  const mapCycles = await page.evaluate(() => {
    const report = window.__ttdMapControls!.runCycles(30);
    window.__ttdMapControls!.mountMap();
    return report;
  });
  expect(mapCycles.cyclesCompleted).toBe(30);
  expect(mapCycles.peakGeometries).toBeGreaterThan(0);
  expect(mapCycles.peakTextures).toBeGreaterThan(0);
  expect(mapCycles.afterUnmount.geometries).toBe(0);
  expect(mapCycles.afterUnmount.textures).toBe(0);
  expect(mapCycles.afterUnmount.contextLostCount).toBe(0);

  // 3) Fight P4a photosensitivity <= 3 flash/s + reduced_motion + 30-cycle ResourceScope leak gate.
  const fightBtn = page.getByTestId("btn-open-window-fight");
  if ((await fightBtn.count()) === 0 || !(await fightBtn.isVisible())) {
    await page.getByTestId("btn-rail-more").click();
    await expect(fightBtn).toBeVisible({ timeout: 10_000 });
  }
  await fightBtn.click();
  const fightDur = await waitForFightReady(page);
  const fightMaxFlashes = await page.evaluate((dur) => {
    const ctrl = window.__ttdFightControls!;
    let maxF = 0;
    for (let t = 0; t <= dur; t += 100) {
      ctrl.setTimeMs(t);
      maxF = Math.max(maxF, ctrl.getStats().info.flashesInWindow);
    }
    ctrl.setTimeMs(dur);
    return Math.max(maxF, ctrl.getStats().info.flashesInWindow);
  }, fightDur);
  expect(fightMaxFlashes).toBeLessThanOrEqual(3);

  await page.getByTestId("btn-fight-reduced-motion").click();
  await expect(page.getByTestId("btn-fight-reduced-motion")).toHaveClass(/ttd-btn-active/);
  await page.waitForFunction(
    () => window.__ttdFightControls?.getStats().info.reducedMotion === true,
    { timeout: 10_000 },
  );
  const fightCalm = await page.evaluate(() => {
    window.__ttdFightControls!.setTimeMs(1250);
    return window.__ttdFightControls!.getStats().info;
  });
  expect(fightCalm.reducedMotion).toBe(true);
  expect(fightCalm.flashesInWindow).toBe(0);

  const fightCycles = await page.evaluate(() => window.__ttdFightControls!.runCycles(30));
  expect(fightCycles.cyclesCompleted).toBe(30);
  expect(fightCycles.peakGeometries).toBeGreaterThan(0);
  expect(fightCycles.peakTextures).toBeGreaterThan(0);
  expect(fightCycles.afterUnmount.geometries).toBe(0);
  expect(fightCycles.afterUnmount.textures).toBe(0);
  expect(fightCycles.afterUnmount.contextLostCount).toBe(0);
  await closeAllShellSurfaces(page);

  // 4) Dao Do 8,066n + 301-Way 30-cycle each (60 alternating cycles) ResourceScope leak gate.
  await page.getByTestId("btn-open-window-dao_do").click();
  await waitForDaoDoReady(page);
  await page.getByTestId("tab-the-way").click();
  await page.waitForFunction(
    () => {
      try {
        const s = window.__ttdDaoDoStats?.();
        return s !== undefined && s.mode === "way" && s.nodeCount > 5;
      } catch {
        return false;
      }
    },
    { timeout: 20_000 },
  );
  const daoCycles = await page.evaluate(() => window.__ttdDaoDoControls!.runCycles(60));
  expect(daoCycles.cyclesCompleted).toBe(60);
  expect(daoCycles.peakGeometries).toBeGreaterThan(0);
  expect(daoCycles.peakTextures).toBeGreaterThan(0);
  expect(daoCycles.afterUnmountGeometries).toBe(0);
  expect(daoCycles.afterUnmountTextures).toBe(0);
  expect(daoCycles.contextLostCount).toBe(0);
  await page.evaluate(() => window.__ttdDaoDoControls?.remount());

  // 5) F1 Wiki suspend/resume on real ShellWindowHosts (Dao Do -> F1 Wiki -> Esc -> Dao Do restored).
  await page.keyboard.press("F1");
  await expect(page.getByTestId("window-host-drawer")).toHaveAttribute("data-window-kind", "wiki", {
    timeout: 15_000,
  });
  await expect(page.getByTestId("full-screen-host")).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0);
  await expect(page.getByTestId("full-screen-host")).toHaveAttribute("data-fullscreen-kind", "dao_do");

  // 6) EscRouter unwind through real App shell: modal (game_menu) -> z7 (full_screen dao_do) -> menu (game_menu).
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("full-screen-host")).toHaveCount(0);
  await page.getByTestId("btn-open-window-character").click();
  await expect(page.getByTestId("window-host-drawer")).toHaveAttribute("data-window-kind", "character");
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("overlay-game_menu")).toBeVisible({ timeout: 10_000 });
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("overlay-game_menu")).toHaveCount(0);

  await page.evaluate(() => window.__ttdL6Host?.dispose());
  const workerStats = await page.evaluate(() => ({
    active: window.__ttdL6ActiveWorkers ?? 0,
    spawns: window.__ttdL6Spawns ?? 0,
  }));
  expect(workerStats.active).toBeLessThanOrEqual(1);
  expect(workerStats.spawns).toBeLessThanOrEqual(2);
  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
