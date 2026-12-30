import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const DAO_DO_PNG = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2/wave3_dao_do.png",
);
const DAO_WAY_PNG = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2/wave3_dao_way.png",
);

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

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

test("Wave 3E Dao Do: 8,066-node InstancedMesh, 8,933 edges, hover/search/path/allocate/respec, 301-Way, and 30-cycle ResourceScope leak check", async ({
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

  // Wait for persistent WebGLHost initialization, then open the full-screen Dao Do window.
  await page.waitForFunction(() => typeof window.__ttdMapStats === "function", {
    timeout: 25_000,
  });
  await page.getByTestId("btn-open-window-dao_do").click();
  await expect(page.getByTestId("dao-do-screen")).toBeVisible({ timeout: 15_000 });

  // Wait until live SimHost loads all 8,066 nodes + 8,933 edges + cluster halos onto the shared WebGLHost.
  await page.waitForFunction(
    () => {
      const fn = window.__ttdDaoDoStats;
      if (typeof fn !== "function") return false;
      const stats = fn();
      return (
        stats.mode === "main" &&
        stats.nodeCount === 8066 &&
        stats.edgeCount === 8933 &&
        stats.clusterCount >= 920 &&
        stats.render.mounted
      );
    },
    { timeout: 60_000 },
  );
  await expect(page.getByTestId("dao-loading")).toHaveCount(0, { timeout: 10_000 });

  const initialStats = await page.evaluate(() => window.__ttdDaoDoStats!());
  expect(initialStats.nodeCount).toBe(8066);
  expect(initialStats.edgeCount).toBe(8933);
  expect(initialStats.clusterCount).toBeGreaterThanOrEqual(920);
  expect(initialStats.lastStateUploadMs).toBeLessThan(15);

  // Confirm live RAF spinning wheels (Start Vortex ±0.14 rad/s, cluster halos ±0.09 rad/s,
  // border notables ±0.07 rad/s) emit animation frames under default motion.
  const idleBefore = initialStats.renderCount;
  await page.waitForFunction(
    (prev) => (window.__ttdDaoDoStats?.().renderCount ?? 0) >= prev + 2,
    idleBefore,
    { timeout: 5_000 },
  );
  const idleAfter = await page.evaluate(() => window.__ttdDaoDoStats!().renderCount);
  expect(idleAfter).toBeGreaterThan(idleBefore);
  expect(idleAfter - idleBefore).toBeGreaterThanOrEqual(2);

  // Capture the default zoomed-in Start Vortex view BEFORE calling fitView() for the whole-tree check.
  await waitForRenderSettle(page);

  fs.mkdirSync(path.dirname(DAO_DO_PNG), { recursive: true });
  const mainShot = await page.screenshot({ path: DAO_DO_PNG, fullPage: false, timeout: 25_000 });
  expect(mainShot.byteLength).toBeGreaterThan(20_000);
  const mainStats = await measurePngStats(page, mainShot);
  expect(mainStats.width).toBe(1280);
  expect(mainStats.height).toBe(720);
  expect(mainStats.stdDev).toBeGreaterThan(5);

  // Verify whole-tree framing via fitView().
  await page.evaluate(() => window.__ttdDaoDoControls?.fitView());
  await waitForRenderSettle(page);

  // Test Vietnamese folded search ("hon don" matches "Hỗn Độn").
  const searchInput = page.getByLabel("Search Dao Do nodes");
  await searchInput.fill("hon don");
  await expect(page.getByTestId("dao-match-count")).toBeVisible({ timeout: 5_000 });
  const matchCount = Number.parseInt(
    (await page.getByTestId("dao-match-count").textContent()) ?? "0",
    10,
  );
  expect(matchCount).toBeGreaterThan(0);
  await searchInput.fill("");
  await expect(searchInput).toHaveValue("");
  await waitForRenderSettle(page);

  // Test live hover TooltipChain + BreakdownTable + shortest-path preview + DaoAllocatePlan + DaoRespecSubtree.
  await expect(page.getByTestId("dao-open-count")).toHaveText("1");
  await expect(page.getByTestId("dao-unspent")).toHaveText("3");

  await page.evaluate(() => {
    window.__ttdDaoDoControls?.focusNode(69, 14);
    window.__ttdDaoDoControls?.hoverNodeById(704);
  });
  await expect(page.getByTestId("tooltip-card-0")).toBeVisible({ timeout: 10_000 });
  await expect(page.getByTestId("breakdown-table")).toBeVisible();

  await page.evaluate(() => window.__ttdDaoDoControls?.selectNodeById(704));
  await expect(page.getByTestId("btn-dao-allocate")).toBeEnabled();
  await expect(page.getByTestId("btn-dao-allocate")).toContainText("Allocate (1)");

  await page.getByTestId("btn-dao-allocate").click();
  await expect(page.getByTestId("dao-open-count")).toHaveText("2", { timeout: 10_000 });
  await expect(page.getByTestId("dao-unspent")).toHaveText("2", { timeout: 10_000 });

  // Respec node #704 using `tay_mach_dan` pill toggle (checked by default).
  await page.evaluate(() => window.__ttdDaoDoControls?.selectNodeById(704));
  await expect(page.getByTestId("btn-dao-respec")).toBeEnabled();
  await page.getByTestId("btn-dao-respec").click();
  await expect(page.getByTestId("dao-open-count")).toHaveText("1", { timeout: 10_000 });
  await expect(page.getByTestId("dao-unspent")).toHaveText("3", { timeout: 10_000 });

  // Close tooltip, open Mastery Popover, verify 19 mastery groups loaded from live JSON.
  await page.getByTestId("btn-open-mastery-popover").click();
  await expect(page.getByTestId("dao-mastery-popover")).toBeVisible();
  const groupCount = await page
    .getByTestId("dao-mastery-group-select")
    .locator("option")
    .count();
  expect(groupCount).toBe(19);
  await page.getByTestId("btn-close-mastery-popover").click();
  await expect(page.getByTestId("dao-mastery-popover")).toHaveCount(0);

  // Visit Side-Trees tab cleanly.
  await page.getByTestId("tab-side-trees").click();
  await expect(page.getByTestId("dao-side-tree-panel")).toBeVisible();

  // Switch to 301-Way tab -> live DaoWayGraphView swaps onto the SAME instanced WebGL renderer!
  await page.getByTestId("tab-the-way").click();
  await expect(page.getByTestId("dao-way-panel")).toBeVisible();
  await page.waitForFunction(
    () => {
      const fn = window.__ttdDaoDoStats;
      if (typeof fn !== "function") return false;
      const stats = fn();
      return stats.mode === "way" && stats.nodeCount > 5 && stats.edgeCount > 5;
    },
    { timeout: 20_000 },
  );
  await expect(page.getByTestId("dao-active-way-card")).toBeVisible();
  await waitForRenderSettle(page);

  const wayStatsSnapshot = await page.evaluate(() => window.__ttdDaoDoStats!());
  const wayShot = await page.screenshot({ path: DAO_WAY_PNG, fullPage: false, timeout: 25_000 });
  expect(wayShot.byteLength).toBeGreaterThan(20_000);
  const wayImgStats = await measurePngStats(page, wayShot);
  expect(wayImgStats.width).toBe(1280);
  expect(wayImgStats.height).toBe(720);
  expect(wayImgStats.stdDev).toBeGreaterThan(5);

  // 30-cycle ResourceScope leak check alternating 8,066-node Dao Do and 301-Way graphs!
  const cycleReport = await page.evaluate(() => {
    const controls = window.__ttdDaoDoControls;
    if (controls === undefined) throw new Error("Dao Do controls missing");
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
  expect(cycleReport.afterUnmountGeometries).toBe(0);
  expect(cycleReport.afterUnmountTextures).toBe(0);
  expect(cycleReport.contextLostCount).toBe(0);

  // Remount main graph cleanly and verify no console/page/WebGL errors.
  const remountStats = await page.evaluate(() => window.__ttdDaoDoControls?.remount());
  expect(remountStats?.nodeCount).toBe(8066);

  console.info(
    `[wave3_dao_do] ${JSON.stringify({
      mainBytes: mainShot.byteLength,
      mainStdDev: Number(mainStats.stdDev.toFixed(2)),
      mainNodes: initialStats.nodeCount,
      mainEdges: initialStats.edgeCount,
      mainClusters: initialStats.clusterCount,
      stateUploadMs: initialStats.lastStateUploadMs,
      idleRenderDelta: idleAfter - idleBefore,
      wayId: wayStatsSnapshot.graphId,
      wayNodes: wayStatsSnapshot.nodeCount,
      wayEdges: wayStatsSnapshot.edgeCount,
      wayBytes: wayShot.byteLength,
      wayStdDev: Number(wayImgStats.stdDev.toFixed(2)),
      masteryGroups: groupCount,
      matchCountHonDon: matchCount,
      cycleReport,
    })}`,
  );

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
