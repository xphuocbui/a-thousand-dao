import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(__dirname, "../../../../production/qa/evidence/v2");

const RAW_TOKEN_RE = /\{[a-zA-Z_][a-zA-Z0-9_]*\}/;
const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels|warning X4000: use of potentially uninitialized variable/i;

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

async function openRailWindow(page: Page, kind: string): Promise<void> {
  const btn = page.getByTestId(`btn-open-window-${kind}`);
  if ((await btn.count()) === 0 || !(await btn.isVisible())) {
    const more = page.getByTestId("btn-rail-more");
    if ((await more.count()) > 0 && (await more.isVisible())) {
      await more.click();
    }
    await expect(btn).toBeVisible({ timeout: 10_000 });
  }
  await btn.click();
  await expect(page.getByTestId("window-host-drawer")).toHaveAttribute("data-window-kind", kind, {
    timeout: 15_000,
  });
  await expect(page.getByTestId(`window-${kind}`)).toBeVisible({ timeout: 20_000 });
}

async function assertCleanDrawerText(page: Page, label: string): Promise<void> {
  const txt = await page.getByTestId("window-host-drawer").innerText();
  expect(txt, `${label}: contains [MISSING:`).not.toContain("[MISSING:");
  expect(txt, `${label}: contains raw {token}`).not.toMatch(RAW_TOKEN_RE);
  expect(txt, `${label}: contains raw STAGE_ACTIVE`).not.toContain("STAGE_ACTIVE");
  expect(txt, `${label}: contains #99 sentinel`).not.toContain("#99");
}

test("Wave 4B CL-05 E2E: T-082 Finder & Rankings, T-083 Challenge CTA, T-084 News/Legends/ShellEventBus, T-108 Outliner (720p & 1080p)", async ({
  page,
}) => {
  test.setTimeout(150_000);
  const consoleErrors: string[] = [];
  const webglWarnings: string[] = [];
  const pageErrors: string[] = [];

  page.on("console", (msg) => {
    const text = msg.text();
    if (msg.type() === "error") consoleErrors.push(text);
    else if (
      msg.type() === "warning" &&
      WEBGL_ERROR_RE.test(text) &&
      !BENIGN_SWIFTSHADER_PERF_RE.test(text)
    ) {
      webglWarnings.push(text);
    }
  });
  page.on("pageerror", (err) => pageErrors.push(err.message));

  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });
  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 25_000 });

  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 40_000 });
  await waitForFrames(page, 3);

  // T-108 + RC-W4BCL05-01: Outliner visible on live map at 720p with reactive server route-graph ETA on first paint
  await expect(page.getByTestId("outliner-panel")).toBeVisible({ timeout: 15_000 });
  const homeEtaPill = page.locator('[data-testid="outliner-home-here"], [data-testid="outliner-home-travel"]');
  await expect(homeEtaPill.first()).toHaveAttribute("data-eta-source", "server", { timeout: 10_000 });
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t108_outliner_720p.png"), fullPage: false });

  // T-082: Character Finder — server-side sort_by/sort_dir, Known Only, Clear Filters
  await openRailWindow(page, "character_finder");
  await expect(page.getByTestId("character-finder-total")).not.toHaveText("…", { timeout: 25_000 });
  await page.getByTestId("finder-sort-select").selectOption("realm");
  await page.getByTestId("finder-sort-dir-toggle").click();
  await expect(page.getByTestId("finder-sort-dir-toggle")).toHaveAttribute("data-sort-dir", "asc");
  const knownBtn = page.getByTestId("finder-known-only-toggle");
  await expect(knownBtn).toBeVisible();
  await knownBtn.click();
  await expect(knownBtn).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByTestId("btn-finder-clear-filters")).toBeEnabled();
  await assertCleanDrawerText(page, "character_finder_720p");
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t082_finder_720p.png"), fullPage: false });
  await page.getByTestId("btn-finder-clear-filters").click();
  await expect(page.getByTestId("finder-sort-dir-toggle")).toHaveAttribute("data-sort-dir", "desc");

  // T-082 & T-083: Rankings — 2-1-3 podium, no #1 double-crown, Power Δ, Challenge CTA, Sect Hegemony
  await openRailWindow(page, "rankings");
  await expect(page.getByTestId("rankings-virtual-list")).toBeVisible({ timeout: 25_000 });
  await expect(page.getByTestId("rankings-podium-strip")).toHaveAttribute("data-podium-order", "2-1-3");
  await expect(page.getByTestId("rankings-col-change-head")).toHaveText("Power Δ");
  await expect(page.getByTestId("rankings-col-action-head")).toBeVisible();
  const challengeBtns = page.locator('[data-testid^="btn-ranking-challenge-"]');
  await expect(challengeBtns.first()).toBeVisible({ timeout: 10_000 });
  await assertCleanDrawerText(page, "rankings_podium_720p");
  await waitForFrames(page, 2);
  await page.screenshot({
    path: path.join(EVIDENCE_DIR, "t082_t083_rankings_podium_cta_720p.png"),
    fullPage: false,
  });

  // Live Jump-to-Me during active search excluding player (#4998) — RC-W4BCL05-02 regression check!
  const rankingsSearch = page.locator("#rankings-search-input");
  await rankingsSearch.fill("Hàn");
  await expect(rankingsSearch).toHaveValue("Hàn");
  await waitForFrames(page, 3);
  const jumpBtn = page.getByTestId("btn-rankings-jump-to-me");
  await expect(jumpBtn).toBeEnabled({ timeout: 10_000 });
  await jumpBtn.click();
  await expect(rankingsSearch).toHaveValue("", { timeout: 10_000 });
  await expect(page.locator('[data-testid^="ranking-row-"][data-highlighted="true"]')).toBeVisible({
    timeout: 15_000,
  });

  // Rankings Sect Hegemony tab (real server SectHegemonyDto, zero sample caveat, zero cultivator pager — RC-W4BCL05-03)
  await page.getByTestId("rankings-tab-sects").click();
  await expect(page.getByTestId("rankings-sect-hegemony-table")).toBeVisible({ timeout: 15_000 });
  await expect(page.getByTestId("rankings-sample-caveat")).toHaveCount(0);
  await expect(page.getByTestId("btn-rankings-prev-page")).toHaveCount(0);
  await expect(page.getByTestId("btn-rankings-next-page")).toHaveCount(0);
  await assertCleanDrawerText(page, "rankings_sect_hegemony_720p");
  await waitForFrames(page, 2);
  await page.screenshot({
    path: path.join(EVIDENCE_DIR, "t082_rankings_sect_hegemony_720p.png"),
    fullPage: false,
  });

  // T-084 + RC-W4BCL05-04: News — single-RPC category_counts, real world/major/watched filters, zero false NEW badges
  await openRailWindow(page, "news");
  await expect(page.getByTestId("news-total")).toBeVisible({ timeout: 20_000 });
  await expect(page.getByTestId("news-filter-major")).toBeVisible();
  await expect(page.getByTestId("news-filter-watched")).toBeVisible();
  await page.getByTestId("news-cat-world").click();
  await page.getByTestId("news-filter-major").click();
  await expect(page.getByTestId("news-filter-major")).toHaveAttribute("aria-pressed", "true");
  await waitForFrames(page, 3);
  await expect(page.locator('[data-testid^="news-unread-"]')).toHaveCount(0);
  await assertCleanDrawerText(page, "news_720p");
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t084_news_720p.png"), fullPage: false });

  // T-084: World Legends — Ledger single banner (no duplicate 76px banner), no #99, no STAGE_ACTIVE
  await openRailWindow(page, "world_legends");
  await page.getByTestId("legends-tab-ledger").click();
  await expect(page.getByTestId("legends-ledger-tab")).toBeVisible({ timeout: 15_000 });
  const bannerImagesInLedger = await page.locator('[data-testid="legends-active-era-banner"] img[alt]').count();
  // Only the small medallion icon (`alt=""`) should exist inside legends-active-era-banner; zero duplicate painted banner image!
  expect(bannerImagesInLedger).toBe(1);
  await assertCleanDrawerText(page, "world_legends_ledger_720p");
  await waitForFrames(page, 2);
  await page.screenshot({
    path: path.join(EVIDENCE_DIR, "t084_world_legends_720p.png"),
    fullPage: false,
  });

  // Also test Live Dramas tab and Wars border scrubber event via ShellEventBus
  await page.getByTestId("legends-tab-arcs").click();
  await expect(page.getByTestId("legends-arcs-tab")).toBeVisible({ timeout: 10_000 });
  await assertCleanDrawerText(page, "world_legends_arcs_720p");

  await page.getByTestId("legends-tab-wars").click();
  await expect(page.getByTestId("legends-border-scrubber")).toBeVisible({ timeout: 10_000 });
  const scrubReceived = await page.evaluate(() => {
    return new Promise<boolean>((resolve) => {
      const handler = () => {
        window.removeEventListener("ttd:border-scrubber-changed", handler);
        resolve(true);
      };
      window.addEventListener("ttd:border-scrubber-changed", handler);
      const btn = document.querySelector<HTMLButtonElement>('[data-testid="btn-legends-scrub-prev"]');
      btn?.click();
      setTimeout(() => resolve(false), 1500);
    });
  });
  expect(scrubReceived, "Border scrubber must emit ttd:border-scrubber-changed via ShellEventBus").toBe(true);

  // Switch to 1080p (`1920x1080`) for high-res visual evidence of Rankings, Finder, Legends & Outliner
  await page.setViewportSize({ width: 1920, height: 1080 });
  await waitForFrames(page, 2);

  await openRailWindow(page, "rankings");
  await page.getByTestId("rankings-tab-power").click();
  await expect(page.getByTestId("rankings-podium-strip")).toBeVisible({ timeout: 15_000 });
  await waitForFrames(page, 2);
  await page.screenshot({
    path: path.join(EVIDENCE_DIR, "t082_t083_rankings_podium_cta_1080p.png"),
    fullPage: false,
  });

  await openRailWindow(page, "character_finder");
  await expect(page.getByTestId("character-finder-virtual-list")).toBeVisible({ timeout: 15_000 });
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t082_finder_1080p.png"), fullPage: false });

  await openRailWindow(page, "world_legends");
  await page.getByTestId("legends-tab-ledger").click();
  await expect(page.getByTestId("legends-ledger-tab")).toBeVisible({ timeout: 15_000 });
  await waitForFrames(page, 2);
  await page.screenshot({
    path: path.join(EVIDENCE_DIR, "t084_world_legends_1080p.png"),
    fullPage: false,
  });

  // Close drawer cleanly to capture unobstructed 1080p map + Outliner
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0, { timeout: 10_000 });
  await expect(page.getByTestId("outliner-panel")).toBeVisible({ timeout: 10_000 });
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t108_outliner_1080p.png"), fullPage: false });

  expect(consoleErrors, `Console errors: ${consoleErrors.join("; ")}`).toEqual([]);
  expect(pageErrors, `Page errors: ${pageErrors.join("; ")}`).toEqual([]);
  expect(webglWarnings, `WebGL warnings: ${webglWarnings.join("; ")}`).toEqual([]);
});
