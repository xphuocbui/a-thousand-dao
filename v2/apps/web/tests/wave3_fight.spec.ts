import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const FIGHT_PNG = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2/wave3_fight_p4a.png",
);
const BOARD_PNG = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2/wave3_formation_board.png",
);

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost|could not compile shader/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels|warning X4000: use of potentially uninitialized variable \(f_computePaperSea\)/i;

async function measureLuminanceStdDev(
  page: import("@playwright/test").Page,
  buf: Buffer,
): Promise<{ width: number; height: number; mean: number; stdDev: number }> {
  return page.evaluate(async (b64) => {
    const res = await fetch(`data:image/png;base64,${b64}`);
    const blob = await res.blob();
    const bitmap = await createImageBitmap(blob);
    const canvas = document.createElement("canvas");
    canvas.width = bitmap.width;
    canvas.height = bitmap.height;
    const ctx = canvas.getContext("2d");
    if (ctx === null) throw new Error("2D context unavailable");
    ctx.drawImage(bitmap, 0, 0);
    bitmap.close();
    const { data, width, height } = ctx.getImageData(0, 0, width0(canvas), height0(canvas));
    function width0(c: HTMLCanvasElement) { return c.width; }
    function height0(c: HTMLCanvasElement) { return c.height; }
    let sum = 0;
    let sumSq = 0;
    let samples = 0;
    for (let i = 0; i < data.length; i += 64) {
      const lum = 0.2126 * (data[i] ?? 0) + 0.7152 * (data[i + 1] ?? 0) + 0.0722 * (data[i + 2] ?? 0);
      sum += lum;
      sumSq += lum * lum;
      samples += 1;
    }
    const mean = sum / Math.max(samples, 1);
    const stdDev = Math.sqrt(Math.max(0, sumSq / Math.max(samples, 1) - mean * mean));
    return { width, height, mean, stdDev };
  }, buf.toString("base64"));
}

test("Wave 3a Lane 3D: Fight P4a 17 GLSL shaders, live Y200 RunPracticeFight, <=3 flash/s, Formation Board roundtrip, and 30-cycle ResourceScope leak check", async ({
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
  const fightBtn = page.getByTestId("btn-open-window-fight");
  if ((await fightBtn.count()) === 0 || !(await fightBtn.isVisible())) {
    await expect(page.getByTestId("btn-rail-more")).toBeVisible({ timeout: 20_000 });
    await page.getByTestId("btn-rail-more").click();
  }
  await expect(fightBtn).toBeVisible({ timeout: 20_000 });

  // Open Fight P4a screen and wait for live Y200 SimHost + LoadGameDataFiles + RunPracticeFight.
  await fightBtn.click();
  await expect(page.getByTestId("fight-screen")).toBeVisible({ timeout: 10_000 });
  await expect(page.getByTestId("fight-loading")).toHaveCount(0, { timeout: 60_000 });
  await expect(page.getByTestId("fight-error")).toHaveCount(0);

  // Confirm all 17 ported shaders are active on the mounted FightScene.
  const initStats = await page.waitForFunction(() => {
    const fn = window.__ttdFightStats;
    if (typeof fn !== "function") return null;
    const s = fn();
    return s.render.mounted && s.info.durationMs > 0 ? s : null;
  }, { timeout: 20_000 }).then((h) => h.jsonValue());
  expect(initStats).not.toBeNull();
  if (initStats === null) throw new Error("Fight stats unavailable");
  expect(initStats.info.shaderCount).toBe(17);
  expect(initStats.info.durationMs).toBeGreaterThan(0);

  // Pause deterministically on an active mid-fight beat for a crisp screenshot.
  const playBtn = page.getByTestId("btn-fight-play-pause");
  if ((await playBtn.textContent())?.trim() === "Pause") {
    await playBtn.click();
  }
  const rawCaptureMs = Math.min(initStats.info.durationMs, Math.max(200, Math.round(initStats.info.durationMs * 0.55)));
  const captureMs = Math.min(initStats.info.durationMs, Math.round(rawCaptureMs / 10) * 10);
  await page.evaluate((ms) => {
    window.__ttdFightControls?.setTimeMs(ms);
  }, captureMs);
  await page.getByTestId("input-fight-scrub").fill(String(captureMs));
  await expect(page.getByTestId("input-fight-scrub")).toHaveValue(String(captureMs));
  await page.evaluate(
    () => new Promise<void>((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))),
  );

  fs.mkdirSync(path.dirname(FIGHT_PNG), { recursive: true });
  const fightBuf = await page.screenshot({ path: FIGHT_PNG, fullPage: false, timeout: 20_000 });
  const fightLum = await measureLuminanceStdDev(page, fightBuf);
  expect(fightLum.width).toBe(1280);
  expect(fightLum.height).toBe(720);
  expect(fightLum.stdDev).toBeGreaterThan(8);

  // Verify playback speed controls 0.5x / 1x / 2x / 4x + scoped hotkeys.
  for (const [key, testId] of [
    ["1", "btn-fight-speed-0_5"],
    ["2", "btn-fight-speed-1"],
    ["3", "btn-fight-speed-2"],
    ["4", "btn-fight-speed-4"],
  ] as const) {
    await page.keyboard.press(key);
    await expect(page.getByTestId(testId)).toHaveClass(/ttd-btn-active/);
  }
  await page.getByTestId("btn-fight-speed-1").click();
  await expect(page.getByTestId("btn-fight-speed-1")).toHaveClass(/ttd-btn-active/);

  // Step-beat forward/backward and Skip-to-Result opening Autopsy BreakdownTable.
  if ((await page.getByTestId("btn-fight-play-pause").textContent())?.trim() === "Pause") {
    await page.getByTestId("btn-fight-play-pause").click();
  }
  await page.evaluate(() => window.__ttdFightControls?.setTimeMs(0));
  await page.getByTestId("input-fight-scrub").fill("0");
  await expect(page.getByTestId("fight-time-readout")).toContainText("0.0 /");
  const tBefore = await page.getByTestId("fight-time-readout").textContent();
  await page.getByTestId("btn-fight-step-next").click();
  await expect
    .poll(async () => page.getByTestId("fight-time-readout").textContent())
    .not.toBe(tBefore);

  await page.getByTestId("btn-fight-step-prev").click();
  await page.getByTestId("btn-fight-skip-result").click();
  await expect(page.getByTestId("fight-autopsy-panel")).toBeVisible();
  await page.getByTestId("btn-autopsy-tab-details").click();
  await expect(page.getByTestId("breakdown-table").first()).toBeVisible();

  // Sample <= 3 flash/s cap across the full fight timeline.
  const maxFlashesObserved = await page.evaluate(() => {
    const ctrl = window.__ttdFightControls;
    if (!ctrl) throw new Error("Fight controls missing");
    const dur = ctrl.getStats().info.durationMs;
    let maxF = 0;
    for (let t = 0; t <= dur; t += 100) {
      ctrl.setTimeMs(t);
      maxF = Math.max(maxF, ctrl.getStats().info.flashesInWindow);
    }
    ctrl.setTimeMs(dur);
    maxF = Math.max(maxF, ctrl.getStats().info.flashesInWindow);
    return maxF;
  });
  expect(maxFlashesObserved).toBeLessThanOrEqual(3);

  // Verify reduced_motion disables flashes completely.
  await page.getByTestId("btn-fight-reduced-motion").click();
  await expect(page.getByTestId("btn-fight-reduced-motion")).toHaveClass(/ttd-btn-active/);
  await page.waitForFunction(
    () => window.__ttdFightControls?.getStats().info.reducedMotion === true,
    { timeout: 10_000 },
  );
  const calmCheck = await page.evaluate(() => {
    window.__ttdFightControls?.setTimeMs(1250);
    return window.__ttdFightControls?.getStats().info ?? null;
  });
  expect(calmCheck?.reducedMotion).toBe(true);
  expect(calmCheck?.flashesInWindow).toBe(0);

  // Switch to Formation Board tab and verify live 50 diagrams + slot edit roundtrip.
  await page.getByTestId("btn-tab-formation").click();
  await expect(page.getByTestId("formation-board")).toBeVisible();
  await expect(page.locator('[data-testid="formation-diagram-list"] button')).toHaveCount(50, {
    timeout: 15_000,
  });

  await page.getByTestId("btn-preset-foreseen").click();
  await expect(page.getByTestId("formation-status")).toContainText("(foreseen)", {
    timeout: 15_000,
  });
  const diagramButtons = page.locator('[data-testid="formation-diagram-list"] button');
  await expect(diagramButtons.nth(0)).toBeEnabled({ timeout: 10_000 });
  await expect(diagramButtons.nth(1)).toBeDisabled();
  const enabledDiagram = page
    .locator('[data-testid="formation-diagram-list"] button:not([disabled])')
    .first();
  await enabledDiagram.click();
  await expect(page.getByTestId("formation-node-0")).toBeVisible({ timeout: 10_000 });
  await expect(page.getByTestId("btn-formation-place-art")).toBeEnabled({ timeout: 10_000 });

  // Place real combat art with condition into slot 0 and verify live SimHost roundtrip.
  await page.getByTestId("formation-node-0").click();
  await page.getByTestId("select-formation-cond").selectOption("qi_ge_25");
  await page.getByTestId("btn-formation-place-art").click();
  await expect(page.getByTestId("formation-slot-assignment")).toContainText("Qi ≥ 25%", {
    timeout: 10_000,
  });

  await page.evaluate(
    () => new Promise<void>((resolve) => requestAnimationFrame(() => requestAnimationFrame(() => resolve()))),
  );
  const boardBuf = await page.screenshot({ path: BOARD_PNG, fullPage: false, timeout: 20_000 });
  const boardLum = await measureLuminanceStdDev(page, boardBuf);
  expect(boardLum.stdDev).toBeGreaterThan(8);

  // 30-cycle FightScene mount/unmount ResourceScope leak check!
  const cycleReport = await page.evaluate(() => {
    const ctrl = window.__ttdFightControls;
    if (!ctrl) throw new Error("Fight controls missing");
    const report = ctrl.runCycles(30);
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

  console.info(
    `[wave3_fight] ${JSON.stringify({
      shaders: initStats.info.shaderCount,
      durationMs: initStats.info.durationMs,
      maxFlashesObserved,
      fightLumStdDev: Number(fightLum.stdDev.toFixed(2)),
      boardLumStdDev: Number(boardLum.stdDev.toFixed(2)),
      cyclesCompleted: cycleReport.cyclesCompleted,
      peakGeometries: cycleReport.peakGeometries,
      peakTextures: cycleReport.peakTextures,
      afterUnmountGeometries: cycleReport.afterUnmount.geometries,
      afterUnmountTextures: cycleReport.afterUnmount.textures,
    })}`,
  );

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
