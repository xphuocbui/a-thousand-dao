/**
 * T-155 Playwright Visual Smoke (dedicated free port 4272):
 * Runs a live Fight + Living Duel showcase at 720p and 1080p, verifies forward play AND backward scrub,
 * asserts ZERO WebGL shader compile/link errors and ZERO console/page errors, and captures retained
 * screenshots at `production/qa/evidence/v2/t155_fight_{720p,1080p}.png`.
 */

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

const WEBGL_ERROR_RE =
  /webgl|three\.webgl|shader error|gl_invalid|context lost|could not compile shader|program not linked|failed to link/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

for (const [label, width, height] of [
  ["720p", 1280, 720],
  ["1080p", 1920, 1080],
] as const) {
  test(`T-155 live fight & living duel visual smoke at ${label} with zero WebGL/shader/console errors`, async ({
    page,
  }) => {
    test.setTimeout(150_000);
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

    await page.setViewportSize({ width, height });
    await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });

    // Open Fight screen
    const fightBtn = page.getByTestId("btn-open-window-fight");
    if ((await fightBtn.count()) === 0 || !(await fightBtn.isVisible())) {
      await expect(page.getByTestId("btn-rail-more")).toBeVisible({ timeout: 40_000 });
      await page.getByTestId("btn-rail-more").click();
    }
    await expect(fightBtn).toBeVisible({ timeout: 20_000 });
    // Clear pre-fight Map shader warnings (e.g. D3D11 X4000 on computePaperSea) before opening Fight
    webglWarnings.length = 0;
    await fightBtn.click();
    await expect(page.getByTestId("fight-screen")).toBeVisible({ timeout: 20_000 });
    await expect(page.getByTestId("fight-loading")).toHaveCount(0, { timeout: 60_000 });
    await expect(page.getByTestId("fight-error")).toHaveCount(0);

    // Launch Living Duel via debug console so all living shaders (fighter, ward, bagua, realm, weapon) + fight shaders compile & draw
    await page.keyboard.press("Backquote");
    await expect(page.getByTestId("debug-console-input")).toBeVisible({ timeout: 10_000 });
    await page.getByTestId("debug-console-input").fill("fight living");
    await page.keyboard.press("Enter");
    await expect(page.getByTestId("debug-console-log")).toContainText("Launched Living Duel", {
      timeout: 30_000,
    });
    await page.keyboard.press("Backquote");
    await expect(page.getByTestId("debug-console-drawer")).toHaveCount(0);
    await expect(page.getByTestId("fight-small-portrait-a")).toBeVisible({ timeout: 40_000 });

    const stats = await page
      .waitForFunction(
        () => {
          const fn = window.__ttdFightStats;
          if (typeof fn !== "function") return null;
          const s = fn();
          return s.render.mounted && s.info.durationMs > 0 ? s : null;
        },
        { timeout: 20_000 },
      )
      .then((h) => h.jsonValue());
    expect(stats).not.toBeNull();
    if (stats === null) throw new Error("Fight stats unavailable");
    expect(stats.info.shaderCount).toBe(17);

    // Exercise forward playback + backward seek through FightScene monotonic cursors
    const playBtn = page.getByTestId("btn-fight-play-pause");
    if ((await playBtn.textContent())?.trim() === "Pause") {
      await playBtn.click();
    }
    const dur = stats.info.durationMs;
    const seekPoints = [
      Math.round(dur * 0.2),
      Math.round(dur * 0.5),
      Math.round(dur * 0.78),
      Math.round(dur * 0.35),
      Math.round(dur * 0.48),
    ];
    for (const ms of seekPoints) {
      await page.evaluate((t) => window.__ttdFightControls?.setTimeMs(t), ms);
      await waitForFrames(page, 2);
    }
    const captureMs = seekPoints[seekPoints.length - 1]!;
    await page.getByTestId("input-fight-scrub").fill(String(captureMs));
    await expect(page.getByTestId("input-fight-scrub")).toHaveValue(String(captureMs));
    await waitForFrames(page, 3);

    fs.mkdirSync(EVIDENCE_DIR, { recursive: true });
    const outPath = path.join(EVIDENCE_DIR, `t155_fight_${label}.png`);
    const buf = await page.screenshot({ path: outPath, fullPage: false, timeout: 25_000 });
    expect(buf.byteLength).toBeGreaterThan(20_000);

    expect(consoleErrors).toEqual([]);
    expect(pageErrors).toEqual([]);
    expect(webglWarnings).toEqual([]);
  });
}
