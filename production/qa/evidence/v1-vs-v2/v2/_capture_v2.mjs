
import fs from "node:fs";
import path from "node:path";
import { chromium } from "file:///C:/Users/xphuo/IdeaProjects/my-game/v2/apps/web/node_modules/%40playwright/test/index.mjs";

const baseUrl = "http://127.0.0.1:4175";
const outDir = "C:\\Users\\xphuo\\IdeaProjects\\my-game\\production\\qa\\evidence\\v1-vs-v2\\v2";
const summaryPath = path.join(outDir, "capture_v2.json");

const WEBGL_ERR = /webgl|three\.webgl|shader error|gl_invalid|context lost|could not compile shader/i;
const BENIGN_PERF = /GPU stall due to ReadPixels/i;

const browser = await chromium.launch({
  headless: true,
  args: [
    "--headless=new",
    "--enable-unsafe-swiftshader",
    "--use-gl=angle",
    "--use-angle=swiftshader-webgl",
    "--js-flags=--expose-gc",
  ],
});
const context = await browser.newContext({ viewport: { width: 1920, height: 1080 } });
const page = await context.newPage();

const consoleErrors = [];
const webglWarnings = [];
const pageErrors = [];
const shots = {};

try {
  page.setDefaultTimeout(45000);
  page.on("console", (msg) => {
    const text = msg.text();
    if (msg.type() === "error") consoleErrors.push(text);
    else if (msg.type() === "warning" && WEBGL_ERR.test(text) && !BENIGN_PERF.test(text)) webglWarnings.push(text);
  });
  page.on("pageerror", (err) => pageErrors.push(err.message));

  const tBoot = Date.now();
  await page.goto(baseUrl, { waitUntil: "domcontentloaded" });
  await page.getByTestId("stat-transport").waitFor({ state: "visible" });
  await page.waitForFunction(() => {
    const el = document.querySelector('[data-testid="stat-transport"]');
    return el && el.textContent && el.textContent.trim() === "wasm-worker";
  }, { timeout: 30000 });

  await page.getByTestId("btn-import-y200").click();
  await page.waitForFunction(() => {
    const el = document.querySelector('[data-testid="stat-living"]');
    const n = Number((el?.textContent ?? "").replace(/,/g, "").trim());
    return Number.isFinite(n) && n > 0;
  }, { timeout: 45000 });
  await page.waitForTimeout(700);
  const bootMs = Date.now() - tBoot;

  const snap = async (id, extraMeta = {}) => {
    const t0 = Date.now();
    const file = path.join(outDir, `${id}.png`);
    const buf = await page.screenshot({ path: file, fullPage: false, timeout: 25000 });
    const metrics = await page.evaluate(async (b64) => {
      const bin = atob(b64);
      const bytes = new Uint8Array(bin.length);
      for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
      const bmp = await createImageBitmap(new Blob([bytes], { type: "image/png" }));
      const c = document.createElement("canvas");
      c.width = bmp.width; c.height = bmp.height;
      const ctx = c.getContext("2d");
      ctx.drawImage(bmp, 0, 0);
      bmp.close();
      const { data, width, height } = ctx.getImageData(0, 0, c.width, c.height);
      let sum = 0, sumSq = 0, n = 0;
      for (let i = 0; i < data.length; i += 64) {
        const lum = 0.2126 * data[i] + 0.7152 * data[i+1] + 0.0722 * data[i+2];
        sum += lum; sumSq += lum * lum; n++;
      }
      const mean = sum / Math.max(n, 1);
      const stdDev = Math.sqrt(Math.max(0, sumSq / Math.max(n, 1) - mean * mean));
      return { width, height, meanLum: Number(mean.toFixed(2)), stdDevLum: Number(stdDev.toFixed(2)) };
    }, buf.toString("base64"));
    const overflow = await page.evaluate(() => ({
      scrollWidth: document.documentElement.scrollWidth,
      clientWidth: document.documentElement.clientWidth,
    }));
    shots[id] = {
      path: file,
      bytes: buf.byteLength,
      captureMs: Date.now() - t0,
      ...metrics,
      overflowX: overflow.scrollWidth > overflow.clientWidth + 1,
      ...extraMeta,
    };
    console.log(`V2_SHOT ${id} -> ${file} (${metrics.width}x${metrics.height}, ${buf.byteLength} B, std=${metrics.stdDevLum})`);
  };

  const openRail = async (id) => {
    const btn = page.getByTestId(`btn-open-window-${id}`);
    if (await btn.isVisible().catch(() => false)) {
      await btn.click();
      return;
    }
    await page.getByTestId("btn-rail-more").click();
    const drawerBtn = page.locator(`[data-testid="rail-more-drawer"] [data-testid="btn-open-window-${id}"]`);
    await drawerBtn.waitFor({ state: "visible", timeout: 5000 });
    await drawerBtn.click();
  };

  await snap("map", { bootMs });
  await openRail("character");
  await page.getByTestId("character-name").waitFor({ state: "visible", timeout: 45000 });
  await page.waitForTimeout(400);
  await snap("character");

  await openRail("sect");
  await page.getByTestId("sect-name").waitFor({ state: "visible", timeout: 25000 });
  await page.waitForTimeout(400);
  const sectRows = (await page.getByTestId("sect-roster-virtual").isVisible().catch(() => false))
    ? Number((await page.getByTestId("sect-roster-virtual").getAttribute("data-total-rows")) ?? "0")
    : 0;
  await snap("sect", { rosterRows: sectRows });

  await openRail("market");
  await page.getByTestId("market-name").waitFor({ state: "visible", timeout: 25000 });
  await page.waitForTimeout(400);
  await snap("market");

  await page.keyboard.press("F1");
  await page.waitForFunction(() => {
    const el = document.querySelector('[data-testid="wiki-total"]');
    return el && Number((el.textContent ?? "0").replace(/,/g, "").trim()) > 0;
  }, { timeout: 25000 });
  await page.waitForTimeout(400);
  const wikiTotal = Number(((await page.getByTestId("wiki-total").textContent()) ?? "0").replace(/,/g, "").trim());
  await snap("wiki", { wikiTotal });
  await page.keyboard.press("Escape");
  await page.waitForTimeout(250);

  await openRail("dao_do");
  await page.getByTestId("dao-do-screen").waitFor({ state: "visible", timeout: 20000 });
  await page.waitForFunction(() => {
    const fn = window.__ttdDaoDoStats;
    if (typeof fn !== "function") return false;
    const s = fn();
    return s.mode === "main" && s.nodeCount === 8066 && s.render.mounted;
  }, { timeout: 60000 });
  let daoAtlasReady = false;
  try {
    await page.waitForFunction(() => {
      const s = window.__ttdDaoDoStats?.();
      return Boolean(s && s.atlasReady === true);
    }, { timeout: 12000 });
    daoAtlasReady = true;
  } catch {
    daoAtlasReady = false;
  }
  if (daoAtlasReady) {
    try {
      await page.getByTestId("dao-loading").waitFor({ state: "detached", timeout: 3000 });
    } catch {
      // Proceed even if non-blocking corner badge remains visible.
    }
  }
  await page.waitForTimeout(300);
  const daoStats = await page.evaluate(() => window.__ttdDaoDoStats?.() ?? null);
  await snap("dao_do", { nodeCount: daoStats?.nodeCount, edgeCount: daoStats?.edgeCount, clusterCount: daoStats?.clusterCount, atlasReady: daoStats?.atlasReady ?? daoAtlasReady });
  await page.keyboard.press("Escape");
  await page.waitForTimeout(250);
  const daoEscClosed = (await page.getByTestId("full-screen-host").count()) === 0;
  if (!daoEscClosed && (await page.getByTestId("btn-fullscreen-back").count()) > 0) {
    await page.getByTestId("btn-fullscreen-back").click();
    await page.getByTestId("full-screen-host").waitFor({ state: "detached", timeout: 10000 });
  }
  shots["dao_do"].escClosed = daoEscClosed;

  await openRail("fight");
  await page.getByTestId("fight-screen").waitFor({ state: "visible", timeout: 20000 });
  await page.getByTestId("fight-loading").waitFor({ state: "detached", timeout: 60000 });
  const fightStats = await page.waitForFunction(() => {
    const fn = window.__ttdFightStats;
    if (typeof fn !== "function") return null;
    const s = fn();
    return s.render.mounted && s.info.durationMs > 0 ? s : null;
  }, { timeout: 25000 }).then((h) => h.jsonValue());
  const playBtn = page.getByTestId("btn-fight-play-pause");
  if (((await playBtn.textContent()) ?? "").trim() === "Pause") {
    await playBtn.click();
  }
  const captureMs = Math.min(fightStats.info.durationMs, Math.max(200, Math.round(fightStats.info.durationMs * 0.55)));
  await page.evaluate((ms) => window.__ttdFightControls?.setTimeMs(ms), captureMs);
  await page.getByTestId("input-fight-scrub").fill(String(captureMs));
  await page.waitForTimeout(500);
  const hasLegacyFightBackOverlap = (await page.getByTestId("btn-fight-back").count()) > 0;
  await snap("combat", {
    shaderCount: fightStats.info.shaderCount,
    durationMs: fightStats.info.durationMs,
    captureAtMs: captureMs,
    hasLegacyFightBackOverlap,
  });
  await page.keyboard.press("Escape");
  await page.waitForTimeout(300);
  shots["combat"].escClosed = (await page.getByTestId("full-screen-host").count()) === 0;

  const payload = {
    ok: true,
    baseUrl,
    bootMs,
    shots,
    consoleErrors,
    webglWarnings,
    pageErrors,
  };
  fs.writeFileSync(summaryPath, JSON.stringify(payload, null, 2) + "\n", "utf-8");
} finally {
  await browser.close();
}
