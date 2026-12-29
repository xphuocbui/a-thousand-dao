import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_PNG = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2/spike_s3.png",
);

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE = /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

test("Spike S3: WebGLRenderer renders non-blank scene and leaks 0 geometries/textures across 30 mount/unmount cycles", async ({
  page,
}) => {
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

  // Wait until the persistent WebGL canvas mounts and renders frames.
  await page.waitForFunction(() => {
    const fn = window.__ttdRenderStats;
    if (typeof fn !== "function") {
      return false;
    }
    const stats = fn();
    return stats.mounted && stats.geometries > 0 && stats.textures > 0 && stats.calls > 0;
  });

  // Let two animation frames paint cleanly before screenshot capture.
  await page.evaluate(
    () =>
      new Promise<void>((resolve) => {
        requestAnimationFrame(() => requestAnimationFrame(() => resolve()));
      }),
  );

  fs.mkdirSync(path.dirname(EVIDENCE_PNG), { recursive: true });
  const screenshotBuffer = await page.screenshot({
    path: EVIDENCE_PNG,
    fullPage: false,
    timeout: 15_000,
  });
  expect(screenshotBuffer.byteLength).toBeGreaterThan(10_000);

  // Decode the actual saved PNG inside Chromium and verify non-blank RGB pixel variance.
  const base64Png = screenshotBuffer.toString("base64");
  const pixelStats = await page.evaluate(async (b64) => {
    const response = await fetch(`data:image/png;base64,${b64}`);
    const blob = await response.blob();
    const bitmap = await createImageBitmap(blob);
    const canvas = document.createElement("canvas");
    canvas.width = bitmap.width;
    canvas.height = bitmap.height;
    const ctx = canvas.getContext("2d");
    if (ctx === null) {
      throw new Error("2D context unavailable for pixel variance check");
    }
    ctx.drawImage(bitmap, 0, 0);
    bitmap.close();
    const { data, width, height } = ctx.getImageData(0, 0, canvas.width, canvas.height);

    let sum = 0;
    let sumSq = 0;
    let samples = 0;
    const buckets = new Set<number>();
    const stride = 4 * 16;
    for (let i = 0; i < data.length; i += stride) {
      const r = data[i] ?? 0;
      const g = data[i + 1] ?? 0;
      const b = data[i + 2] ?? 0;
      const lum = 0.2126 * r + 0.7152 * g + 0.0722 * b;
      sum += lum;
      sumSq += lum * lum;
      samples += 1;
      buckets.add(((r >> 4) << 8) | ((g >> 4) << 4) | (b >> 4));
    }
    const mean = sum / Math.max(samples, 1);
    const variance = Math.max(0, sumSq / Math.max(samples, 1) - mean * mean);
    return {
      width,
      height,
      meanLuminance: mean,
      luminanceStdDev: Math.sqrt(variance),
      uniqueColorBuckets: buckets.size,
    };
  }, base64Png);

  expect(pixelStats.width).toBe(1280);
  expect(pixelStats.height).toBe(720);
  expect(pixelStats.luminanceStdDev).toBeGreaterThan(8);
  expect(pixelStats.uniqueColorBuckets).toBeGreaterThan(12);

  // Verify live stats prior to stress cycles.
  const initialStats = await page.evaluate(() => window.__ttdRenderStats?.());
  expect(initialStats).toBeDefined();
  expect(initialStats?.contextLostCount).toBe(0);
  expect(initialStats?.geometries).toBeGreaterThan(0);
  expect(initialStats?.textures).toBeGreaterThan(0);
  expect(initialStats?.instanceCount).toBe(8066);

  // Run 30 consecutive mount/unmount cycles through ResourceScope and verify exact 0 leak.
  const cycleReport = await page.evaluate(() => {
    const controls = window.__ttdSpikeControls;
    if (controls === undefined) {
      throw new Error("Spike controls missing");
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
  expect(cycleReport.afterMount.geometries).toBeGreaterThan(0);
  expect(cycleReport.afterMount.textures).toBeGreaterThan(0);
  expect(cycleReport.afterUnmount.geometries).toBe(0);
  expect(cycleReport.afterUnmount.textures).toBe(0);
  expect(cycleReport.afterUnmount.contextLostCount).toBe(0);

  // Confirm remounting after 30 unmounts works cleanly with zero context loss.
  const remountStats = await page.evaluate(() => {
    const controls = window.__ttdSpikeControls;
    if (controls === undefined) {
      throw new Error("Spike controls missing");
    }
    return controls.mount();
  });
  expect(remountStats.mounted).toBe(true);
  expect(remountStats.geometries).toBeGreaterThan(0);
  expect(remountStats.textures).toBeGreaterThan(0);
  expect(remountStats.contextLostCount).toBe(0);

  console.info(
    `[spike_s3] ${JSON.stringify({
      bytes: screenshotBuffer.byteLength,
      width: pixelStats.width,
      height: pixelStats.height,
      luminanceStdDev: Number(pixelStats.luminanceStdDev.toFixed(2)),
      uniqueColorBuckets: pixelStats.uniqueColorBuckets,
      cyclesCompleted: cycleReport.cyclesCompleted,
      peakGeometries: cycleReport.peakGeometries,
      peakTextures: cycleReport.peakTextures,
      afterUnmountGeometries: cycleReport.afterUnmount.geometries,
      afterUnmountTextures: cycleReport.afterUnmount.textures,
      contextLostCount: cycleReport.afterUnmount.contextLostCount,
    })}`,
  );

  // Enforce zero console errors, zero page errors, zero WebGL warnings/errors.
  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
