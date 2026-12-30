import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";

async function waitForFrames(page: Page, frames = 2): Promise<void> {
  await page.evaluate(
    (count) =>
      new Promise<void>((resolve) => {
        let left = count;
        const step = () => {
          left -= 1;
          if (left <= 0) {
            resolve();
            return;
          }
          requestAnimationFrame(step);
        };
        requestAnimationFrame(step);
      }),
    frames,
  );
}

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(__dirname, "../../../../production/qa/evidence/v2");
const MAP_720P_PNG = path.join(EVIDENCE_DIR, "t152_map_720p.png");
const MAP_1080P_PNG = path.join(EVIDENCE_DIR, "t152_map_1080p.png");

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost|compile|link/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;
// Pre-existing D3D11 FXC X4000 advisory in untouched node_mesh.ts (owned by parallel T-155).
const UNOWNED_NODE_MESH_X4000_RE = /warning X4000:.*f_sampleAtlas/;

async function measurePngStats(
  page: import("@playwright/test").Page,
  buffer: Buffer,
): Promise<{ readonly width: number; readonly height: number; readonly stdDev: number }> {
  return page.evaluate(async (b64) => {
    const response = await fetch(`data:image/png;base64,${b64}`);
    const blob = await response.blob();
    const bitmap = await createImageBitmap(blob);
    const canvas = document.createElement("canvas");
    canvas.width = bitmap.width;
    canvas.height = bitmap.height;
    const ctx = canvas.getContext("2d");
    if (ctx === null) throw new Error("2D context unavailable");
    ctx.drawImage(bitmap, 0, 0);
    bitmap.close();
    const { data, width, height } = ctx.getImageData(0, 0, canvas.width, canvas.height);
    let sum = 0;
    let sumSq = 0;
    let samples = 0;
    const stride = 4 * 16;
    for (let i = 0; i < data.length; i += stride) {
      const lum =
        0.2126 * (data[i] ?? 0) + 0.7152 * (data[i + 1] ?? 0) + 0.0722 * (data[i + 2] ?? 0);
      sum += lum;
      sumSq += lum * lum;
      samples += 1;
    }
    const mean = sum / Math.max(samples, 1);
    const stdDev = Math.sqrt(Math.max(0, sumSq / Math.max(samples, 1) - mean * mean));
    return { width, height, stdDev };
  }, buffer.toString("base64"));
}

test("T-152 visual smoke: live 705-province World Map (720p & 1080p) and 8,066-node Dao Do with zero WebGL/console errors", async ({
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
      !BENIGN_SWIFTSHADER_PERF_RE.test(text) &&
      !UNOWNED_NODE_MESH_X4000_RE.test(text)
    ) {
      webglWarnings.push(text);
    }
  });
  page.on("pageerror", (err) => {
    pageErrors.push(err.message);
  });

  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });

  await page.waitForFunction(() => {
    const fn = window.__ttdMapStats;
    if (typeof fn !== "function") return false;
    const { info, render } = fn();
    return render.mounted && info.staticLoaded && info.provinceCount === 705;
  }, { timeout: 30_000 });

  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 15_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 30_000 });

  await waitForFrames(page, 4);

  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });
  const shot720 = await page.screenshot({ path: MAP_720P_PNG, fullPage: false, timeout: 25_000 });
  expect(shot720.byteLength).toBeGreaterThan(20_000);
  const stats720 = await measurePngStats(page, shot720);
  expect(stats720.width).toBe(1280);
  expect(stats720.height).toBe(720);
  expect(stats720.stdDev).toBeGreaterThan(5);

  // Switch to 1080p, exercise near zoom (paper_hi Early-Z chunks + GPU instanced mist/cranes/sparkles + 1-tap symbols), then capture 1080p view.
  await page.setViewportSize({ width: 1920, height: 1080 });
  await page.mouse.move(960, 540);
  await page.evaluate(() => {
    window.__ttdMapControls?.focusTile([270, 180], 14);
  });
  await page.waitForFunction(
    () => (window.__ttdMapControls?.getAliveStats()?.mistCount ?? 0) === 8,
    { timeout: 10_000 },
  );
  await waitForFrames(page, 3);

  // Verify live GPU instanced alive layer stats while zoomed in.
  const aliveStats = await page.evaluate(() => window.__ttdMapControls?.getAliveStats() ?? null);
  expect(aliveStats).not.toBeNull();
  expect(aliveStats!.mistCount).toBe(8);

  const shot1080 = await page.screenshot({ path: MAP_1080P_PNG, fullPage: false, timeout: 25_000 });
  expect(shot1080.byteLength).toBeGreaterThan(30_000);
  const stats1080 = await measurePngStats(page, shot1080);
  expect(stats1080.width).toBe(1920);
  expect(stats1080.height).toBe(1080);
  expect(stats1080.stdDev).toBeGreaterThan(5);

  // Open Dao Do at 720p & 1080p and verify live 8,066-node WebGL render with zero errors.
  await page.getByTestId("btn-open-window-dao_do").click();
  await expect(page.getByTestId("dao-do-screen")).toBeVisible({ timeout: 15_000 });
  await page.waitForFunction(
    () => {
      const fn = window.__ttdDaoDoStats;
      if (typeof fn !== "function") return false;
      const s = fn();
      return s.mode === "main" && s.nodeCount === 8066 && s.edgeCount === 8933 && s.render.mounted;
    },
    { timeout: 60_000 },
  );
  await expect(page.getByTestId("dao-loading")).toHaveCount(0, { timeout: 10_000 });
  const beforeFrames = await page.evaluate(() => window.__ttdDaoDoStats!().renderCount);
  await page.waitForFunction(
    (prev) => (window.__ttdDaoDoStats?.()?.renderCount ?? 0) > prev,
    beforeFrames,
    { timeout: 10_000 },
  );
  const afterFrames = await page.evaluate(() => window.__ttdDaoDoStats!().renderCount);
  expect(afterFrames).toBeGreaterThan(beforeFrames);

  await page.setViewportSize({ width: 1280, height: 720 });
  await waitForFrames(page, 3);

  expect(consoleErrors, `console errors: ${consoleErrors.join(" | ")}`).toEqual([]);
  expect(webglWarnings, `webgl warnings: ${webglWarnings.join(" | ")}`).toEqual([]);
  expect(pageErrors, `page errors: ${pageErrors.join(" | ")}`).toEqual([]);
});
