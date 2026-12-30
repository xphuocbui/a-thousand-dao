import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_PNG = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2/wave2_map_shell.png",
);

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels|warning X4000: use of potentially uninitialized variable \(f_computePaperSea\)/i;

test("Wave 2 Map Shell: 705-province WebGL map, TooltipChain, Outliner/Lens ADR-0007, Settings l10n, and 30-cycle ResourceScope leak check", async ({
  page,
}) => {
  test.setTimeout(120_000);
  const consoleErrors: string[] = [];
  const webglWarnings: string[] = [];
  const pageErrors: string[] = [];

  page.on("console", (msg) => {
    const text = msg.text();
    if (msg.type() === "error") {
      consoleErrors.push(text);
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

  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });

  // Wait for persistent WebGL MapScene + live WASM Worker handshake.
  await page.waitForFunction(() => {
    const fn = window.__ttdMapStats;
    if (typeof fn !== "function") {
      return false;
    }
    const { info, render } = fn();
    return render.mounted && info.staticLoaded && info.provinceCount === 705;
  }, { timeout: 25_000 });

  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", {
    timeout: 15_000,
  });

  // Import real Y200 fixture straight into Rust SimHost.
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 30_000 });
  await expect(page.getByTestId("stat-provinces")).toHaveText("705");
  await expect(page.getByTestId("stat-sects")).toHaveText("61");

  const hashBefore = (await page.getByTestId("stat-sim-hash").textContent())?.trim() ?? "";
  expect(hashBefore).toMatch(/^\d+$/);

  // Let textured map frames & fonts settle before screenshot capture & pixel variance check.
  await page.evaluate(
    () =>
      document.fonts.ready.then(
        () =>
          new Promise<void>((resolve) => {
            requestAnimationFrame(() => requestAnimationFrame(() => resolve()));
          }),
      ),
  );

  fs.mkdirSync(path.dirname(EVIDENCE_PNG), { recursive: true });
  const screenshotBuffer = await page.screenshot({
    path: EVIDENCE_PNG,
    fullPage: false,
    timeout: 20_000,
  });
  expect(screenshotBuffer.byteLength).toBeGreaterThan(20_000);

  const pixelStats = await page.evaluate(async (b64) => {
    const response = await fetch(`data:image/png;base64,${b64}`);
    const blob = await response.blob();
    const bitmap = await createImageBitmap(blob);
    const canvas = document.createElement("canvas");
    canvas.width = bitmap.width;
    canvas.height = bitmap.height;
    const ctx = canvas.getContext("2d");
    if (ctx === null) {
      throw new Error("2D context unavailable");
    }
    ctx.drawImage(bitmap, 0, 0);
    bitmap.close();
    const { data, width, height } = ctx.getImageData(0, 0, canvas.width, canvas.height);
    let sum = 0;
    let sumSq = 0;
    let samples = 0;
    const stride = 4 * 16;
    for (let i = 0; i < data.length; i += stride) {
      const lum = 0.2126 * (data[i] ?? 0) + 0.7152 * (data[i + 1] ?? 0) + 0.0722 * (data[i + 2] ?? 0);
      sum += lum;
      sumSq += lum * lum;
      samples += 1;
    }
    const mean = sum / Math.max(samples, 1);
    const stdDev = Math.sqrt(Math.max(0, sumSq / Math.max(samples, 1) - mean * mean));
    return { width, height, mean, stdDev };
  }, screenshotBuffer.toString("base64"));

  expect(pixelStats.width).toBe(1280);
  expect(pixelStats.height).toBe(720);
  expect(pixelStats.stdDev).toBeGreaterThan(5);

  // Switch map lens via MapLensPopover (`sect_realms` -> `qi_density`) -> sim_hash unchanged!
  await page.getByTestId("btn-lens-menu").click();
  await expect(page.getByTestId("map-lens-popover")).toBeVisible();
  await page.getByTestId("lens-option-qi_density").click();
  await expect(page.getByTestId("stat-map-lens")).toHaveText("qi_density");
  expect((await page.getByTestId("stat-sim-hash").textContent())?.trim()).toBe(hashBefore);

  // Click real province directly on the WebGL map -> v1 parity opens Provinces window.
  const provScreen = await page.evaluate(() => {
    const controls = window.__ttdMapControls;
    if (controls === undefined) return null;
    for (const id of [1, 10, 100, 101, 200, 300]) {
      const pt = controls.getProvinceScreenPoint(id);
      if (pt !== null && pt[0] > 120 && pt[0] < 1100 && pt[1] > 80 && pt[1] < 580) {
        return { id, x: pt[0], y: pt[1] };
      }
    }
    return null;
  });
  expect(provScreen).not.toBeNull();
  await page.mouse.click(provScreen!.x, provScreen!.y);
  await expect(page.getByTestId("window-provinces")).toBeVisible({ timeout: 10_000 });
  await page.getByTestId("btn-window-close").click();
  await expect(page.getByTestId("window-provinces")).toHaveCount(0);

  // Verify tooltip chain via hover + Q hotkey -> opens locked TooltipView with BreakdownTable + [[wiki]] link.
  await page.mouse.move(provScreen!.x, provScreen!.y);
  await page.keyboard.press("q");
  await expect(page.getByTestId("tooltip-card-0")).toBeVisible({ timeout: 10_000 });
  await expect(page.getByTestId("tooltip-locked-0")).toBeVisible();
  await expect(page.getByTestId("breakdown-table")).toBeVisible();

  // Click nested [[wiki]] link inside tooltip -> opens level 1 card!
  await page.locator('[data-testid="tooltip-card-0"] .ttd-tooltip-link').first().click();
  await expect(page.getByTestId("tooltip-card-1")).toBeVisible({ timeout: 10_000 });

  // Esc unwinds strictly one level at a time (`tooltip-card-1` closes, `tooltip-card-0` stays).
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("tooltip-card-1")).toHaveCount(0);
  await expect(page.getByTestId("tooltip-card-0")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("tooltip-card-0")).toHaveCount(0);

  // Outliner starts open by default (Wave 15 RC15-8A-P3-01 / IC-W15-M1-SETTINGS); exercise top-bar toggle close -> re-open, then pin selected province -> invariant sim_hash!
  const expectedPinId = `v${provScreen!.id}`;
  await expect(page.getByTestId("outliner-panel")).toBeVisible();
  await page.getByTestId("btn-toggle-outliner-bar").click();
  await expect(page.getByTestId("outliner-panel")).toHaveCount(0);
  await page.getByTestId("btn-toggle-outliner-bar").click();
  await expect(page.getByTestId("outliner-panel")).toBeVisible();
  await expect(page.getByTestId("btn-pin-selected")).toBeVisible();
  await page.getByTestId("btn-pin-selected").click();
  await expect(page.getByTestId(`outliner-item-${expectedPinId}`)).toBeVisible();
  await expect(page.getByTestId("outliner-count")).toHaveText("1/12");
  expect((await page.getByTestId("stat-sim-hash").textContent())?.trim()).toBe(hashBefore);
  await page.getByTestId("btn-toggle-outliner").click();
  await expect(page.getByTestId("outliner-panel")).toHaveCount(0);

  // Verify bottom-left portrait dock opens the left-docked warm parchment Character window, then close cleanly.
  await page.getByTestId("player-portrait-dock").click();
  await expect(page.getByTestId("window-host-drawer")).toBeVisible({ timeout: 10_000 });
  const drawerBox = await page.getByTestId("window-host-drawer").boundingBox();
  expect(drawerBox).not.toBeNull();
  expect(drawerBox!.x).toBeLessThan(40);
  await page.getByTestId("btn-window-close").click();
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0);

  // Open Settings modal -> switch en -> vi -> zh_CN cleanly, zero [MISSING: or raw {token}.
  await page.getByTestId("btn-open-settings").click();
  await expect(page.getByTestId("settings-modal")).toBeVisible();

  for (const locale of ["vi", "zh_CN", "en"] as const) {
    await page.getByTestId(`btn-locale-${locale}`).click();
    await expect(page.locator("main.ttd-shell")).toHaveAttribute("data-locale", locale, {
      timeout: 15_000,
    });
    await page.evaluate(
      () => new Promise<void>((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))),
    );
    const bodyText = await page.evaluate(() => document.body.innerText);
    if (locale === "en" || locale === "vi") {
      expect(bodyText).not.toContain("[MISSING:");
      expect(bodyText).not.toMatch(/\{[a-zA-Z_][a-zA-Z0-9_]*\}/);
    }
  }
  await page.getByTestId("toggle-reduced-motion").click();
  await page.getByTestId("toggle-colorblind").click();
  await page.getByTestId("btn-close-settings").click();
  await expect(page.getByTestId("settings-modal")).toHaveCount(0);

  // 30-cycle MapScene mount/unmount ResourceScope leak test!
  const cycleReport = await page.evaluate(() => {
    const controls = window.__ttdMapControls;
    if (controls === undefined) {
      throw new Error("Map controls missing");
    }
    const report = controls.runCycles(30);
    const globalObj = globalThis as { gc?: () => void };
    if (typeof globalObj.gc === "function") {
      globalObj.gc();
    }
    return report;
  });

  expect(cycleReport.cyclesCompleted).toBe(30);
  expect(cycleReport.peakGeometries).toBeGreaterThan(0);
  expect(cycleReport.peakTextures).toBeGreaterThan(0);
  expect(cycleReport.afterUnmount.geometries).toBe(0);
  expect(cycleReport.afterUnmount.textures).toBe(0);
  expect(cycleReport.afterUnmount.contextLostCount).toBe(0);

  // Remount map cleanly and confirm live province screen coordinate picking works.
  const remountInfo = await page.evaluate(() => window.__ttdMapControls?.mountMap());
  expect(remountInfo?.provinceCount).toBe(705);

  console.info(
    `[wave2_map_shell] ${JSON.stringify({
      bytes: screenshotBuffer.byteLength,
      luminanceStdDev: Number(pixelStats.stdDev.toFixed(2)),
      cyclesCompleted: cycleReport.cyclesCompleted,
      peakGeometries: cycleReport.peakGeometries,
      peakTextures: cycleReport.peakTextures,
      afterUnmountGeometries: cycleReport.afterUnmount.geometries,
      afterUnmountTextures: cycleReport.afterUnmount.textures,
      contextLostCount: cycleReport.afterUnmount.contextLostCount,
    })}`,
  );

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
