import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test } from "@playwright/test";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_PNG = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2/wave1_spine.png",
);

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE = /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

test("Wave 1 Spine: WASM Worker imports real Y200 world, renders 5,112 living / 705 provinces / 61 sects, and preserves sim_hash on UpdateFrontend", async ({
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

  await page.goto("/?dev=1", { waitUntil: "domcontentloaded" });

  // Wait for WebGL canvas AND real WASM Web Worker handshake.
  await page.waitForFunction(() => {
    const fn = window.__ttdRenderStats;
    return typeof fn === "function" && fn().mounted;
  });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", {
    timeout: 15_000,
  });
  await expect(page.getByTestId("stat-sim-hash")).not.toHaveText("—", {
    timeout: 15_000,
  });

  // Trigger real ImportGodotJson on /fixtures/y200_prestate.json via the UI button.
  await page.getByTestId("btn-import-y200").click();

  await expect(page.getByTestId("stat-living")).toHaveText("5,112", {
    timeout: 30_000,
  });
  await expect(page.getByTestId("stat-provinces")).toHaveText("705");
  await expect(page.getByTestId("stat-sects")).toHaveText("61");
  await expect(page.getByTestId("province-page-info")).toHaveText("1–8 of 705");

  const hashBefore = (await page.getByTestId("stat-sim-hash").textContent())?.trim() ?? "";
  const lensBefore = (await page.getByTestId("stat-map-lens").textContent())?.trim() ?? "";
  expect(hashBefore).toMatch(/^\d+$/);

  // Verify real Province rows from WorldDb rendered into the DOM.
  const firstRowText = await page.locator('[data-testid="province-table"] tbody tr').first().textContent();
  expect(firstRowText).toContain("v1");

  // Trigger pagination Next -> confirms live ViewReq::ProvinceList offset advances.
  await page.getByTestId("btn-next-provinces").click();
  await expect(page.getByTestId("province-page-info")).toHaveText("9–16 of 705");
  await page.getByTestId("btn-prev-provinces").click();
  await expect(page.getByTestId("province-page-info")).toHaveText("1–8 of 705");

  // ADR-0007 check: UpdateFrontend via Cycle Lens mutates lens without changing sim_hash.
  await page.getByTestId("btn-cycle-lens").click();
  await expect(page.getByTestId("stat-map-lens")).not.toHaveText(lensBefore);
  const hashAfter = (await page.getByTestId("stat-sim-hash").textContent())?.trim() ?? "";
  expect(hashAfter).toBe(hashBefore);

  // Let two animation frames paint cleanly before capturing evidence PNG.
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
  expect(screenshotBuffer.byteLength).toBeGreaterThan(20_000);

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
