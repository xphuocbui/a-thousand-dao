import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(__dirname, "../../../../production/qa/evidence/v2");
const SHOT_720P_PNG = path.join(EVIDENCE_DIR, "t150_fonts_map_720p.png");
const SHOT_1080P_PNG = path.join(EVIDENCE_DIR, "t150_fonts_map_1080p.png");

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost|compile|link/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;
const UNOWNED_NODE_MESH_X4000_RE = /warning X4000:.*f_sampleAtlas/;

async function waitForFrames(page: Page, frames = 3): Promise<void> {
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

async function measurePngStats(
  page: Page,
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

test("T-150 cold load visual: split chunks, .woff2 EN/VI/ZH/Symbols2 fonts, pre-baked terrain .bin, lazy windows & 720p/1080p map screenshots", async ({
  page,
}) => {
  test.setTimeout(120_000);
  const consoleErrors: string[] = [];
  const webglWarnings: string[] = [];
  const pageErrors: string[] = [];
  const failedRequests: string[] = [];
  const seenUrls: string[] = [];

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
  page.on("response", (res) => {
    const url = res.url();
    seenUrls.push(url);
    if (res.status() >= 400 && !url.includes("favicon")) {
      failedRequests.push(`${res.status()} ${url}`);
    }
  });

  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });

  await page.waitForFunction(
    () => {
      const fn = window.__ttdMapStats;
      if (typeof fn !== "function") return false;
      const { info, render } = fn();
      return render.mounted && info.staticLoaded && info.provinceCount === 705;
    },
    { timeout: 30_000 },
  );

  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 15_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 30_000 });

  // Wait until pre-baked terrain_target_v1.bin & terrain_noise_256.bin have been fetched.
  await expect
    .poll(() => seenUrls.some((u) => u.includes("/map/terrain_target_v1.bin")), { timeout: 15_000 })
    .toBe(true);
  await expect
    .poll(() => seenUrls.some((u) => u.includes("/map/terrain_noise_256.bin")), { timeout: 15_000 })
    .toBe(true);

  // Legacy heavy source terrain bins & lazy chunks must NOT be fetched during cold boot.
  expect(seenUrls.some((u) => u.includes("/assets/map/terrain/river.bin"))).toBe(false);
  expect(seenUrls.some((u) => u.includes("/assets/map/terrain/relief.bin"))).toBe(false);
  expect(seenUrls.some((u) => u.includes("/assets/map/terrain/coast.bin"))).toBe(false);
  expect(seenUrls.some((u) => u.includes("render-fight-"))).toBe(false);
  expect(seenUrls.some((u) => u.includes("render-daodo-"))).toBe(false);
  expect(seenUrls.some((u) => u.includes("map_noise_baked-"))).toBe(false);

  // Explicitly trigger & verify all 5 .woff2 font faces across EN, VI diacritics, ZH CJK, and Noto Symbols 2.
  const fontAudit = await page.evaluate(async () => {
    const probes = [
      { desc: '400 16px "Literata"', sample: "Ten Thousand Daos — Vạn Đạo Trường Sinh (Luyện Khí · Hóa Thần)" },
      { desc: 'italic 400 16px "Literata"', sample: "Động Phủ · Tông Môn · Luân Hồi" },
      { desc: '600 22px "Cormorant Garamond"', sample: "Vạn Đạo Trường Sinh" },
      { desc: '400 16px "Noto Serif CJK SC"', sample: "万道长生 炼气 筑基 结丹 元婴 化神 灵石" },
      { desc: '400 16px "Noto Symbols 2"', sample: "→ ← ↑ ↓ ◆ ◇ ▲ ▼" },
    ];
    const results: Array<{ desc: string; loadedCount: number; families: string[] }> = [];
    for (const p of probes) {
      const faces = await document.fonts.load(p.desc, p.sample);
      results.push({
        desc: p.desc,
        loadedCount: faces.filter((f) => f.status === "loaded").length,
        families: faces.map((f) => f.family),
      });
    }
    await document.fonts.ready;
    const loadedFaces = Array.from(document.fonts)
      .filter((f) => f.status === "loaded")
      .map((f) => ({ family: f.family, style: f.style, weight: f.weight }));
    return { results, loadedFaces };
  });

  for (const r of fontAudit.results) {
    expect(r.loadedCount, `Expected loaded font face for ${r.desc}`).toBeGreaterThan(0);
  }
  expect(seenUrls.some((u) => u.includes("/fonts/literata_vf.woff2"))).toBe(true);
  expect(seenUrls.some((u) => u.includes("/fonts/literata_italic_vf.woff2"))).toBe(true);
  expect(seenUrls.some((u) => u.includes("/fonts/cormorant_garamond_vf.woff2"))).toBe(true);
  expect(seenUrls.some((u) => u.includes("/fonts/noto_serif_cjk_subset.woff2"))).toBe(true);
  expect(seenUrls.some((u) => u.includes("/fonts/noto_symbols2_subset.woff2"))).toBe(true);
  expect(seenUrls.some((u) => u.includes("/fonts/") && (u.endsWith(".ttf") || u.endsWith(".otf")))).toBe(false);

  await waitForFrames(page, 4);

  // Capture 720p World Map + HUD screenshot.
  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });
  const shot720 = await page.screenshot({ path: SHOT_720P_PNG, fullPage: false, timeout: 25_000 });
  expect(shot720.byteLength).toBeGreaterThan(20_000);
  const stats720 = await measurePngStats(page, shot720);
  expect(stats720.width).toBe(1280);
  expect(stats720.height).toBe(720);
  expect(stats720.stdDev).toBeGreaterThan(5);

  // Verify lazy secondary windows open cleanly on demand (Character drawer + Dao Do full screen).
  await page.getByTestId("btn-open-window-character").click();
  await expect(page.getByTestId("window-host-drawer")).toBeVisible({ timeout: 15_000 });
  await expect(page.getByTestId("window-host-drawer")).toHaveAttribute("data-window-kind", "character");
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0, { timeout: 10_000 });

  await page.getByTestId("btn-open-window-dao_do").click();
  await expect(page.getByTestId("dao-do-screen")).toBeVisible({ timeout: 15_000 });
  await page.waitForFunction(
    () => {
      const fn = window.__ttdDaoDoStats;
      if (typeof fn !== "function") return false;
      const s = fn();
      return s.mode === "main" && s.nodeCount === 8066 && s.render.mounted;
    },
    { timeout: 60_000 },
  );
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("dao-do-screen")).toHaveCount(0, { timeout: 10_000 });

  // Switch to 1080p, zoom into continent heartland, and capture sharp 1080p map screenshot.
  await page.setViewportSize({ width: 1920, height: 1080 });
  await page.evaluate(() => {
    window.__ttdMapControls?.focusTile([270, 180], 10);
  });
  await waitForFrames(page, 4);

  const shot1080 = await page.screenshot({ path: SHOT_1080P_PNG, fullPage: false, timeout: 25_000 });
  expect(shot1080.byteLength).toBeGreaterThan(30_000);
  const stats1080 = await measurePngStats(page, shot1080);
  expect(stats1080.width).toBe(1920);
  expect(stats1080.height).toBe(1080);
  expect(stats1080.stdDev).toBeGreaterThan(5);

  expect(failedRequests, `HTTP >=400 responses: ${failedRequests.join(" | ")}`).toEqual([]);
  expect(consoleErrors, `console errors: ${consoleErrors.join(" | ")}`).toEqual([]);
  expect(webglWarnings, `webgl warnings: ${webglWarnings.join(" | ")}`).toEqual([]);
  expect(pageErrors, `page errors: ${pageErrors.join(" | ")}`).toEqual([]);
});
