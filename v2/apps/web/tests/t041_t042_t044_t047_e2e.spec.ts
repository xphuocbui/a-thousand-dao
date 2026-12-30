import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2",
);

const RAW_TOKEN_RE = /\{[a-zA-Z_][a-zA-Z0-9_]*\}/;
const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_WEBGL_WARN_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels|warning X4000:/i;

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

async function openWindowByKind(page: Page, kind: string): Promise<void> {
  const btn = page.getByTestId(`btn-open-window-${kind}`);
  if ((await btn.count()) === 0 || !(await btn.isVisible())) {
    const more = page.getByTestId("btn-rail-more");
    if ((await more.count()) > 0 && (await more.isVisible())) {
      await more.click();
    }
  }
  if ((await btn.count()) > 0 && (await btn.isVisible())) {
    await btn.click();
    return;
  }
  // Fallback: dispatch via canonical shell window hotkey.
  const hotkeyMap: Readonly<Record<string, string>> = {
    market: "m",
    economy: "e",
    provinces: "v",
    abode: "a",
    auction: "u",
  };
  const key = hotkeyMap[kind];
  if (key !== undefined) {
    await page.keyboard.press(key);
  }
}

async function assertCleanContainer(page: Page, testId: string, label: string): Promise<void> {
  const loc = page.getByTestId(testId);
  await expect(loc).toBeVisible({ timeout: 25_000 });
  const text = await loc.innerText();
  expect(text, `${label}: contains [MISSING:`).not.toContain("[MISSING:");
  expect(text, `${label}: contains raw {token}`).not.toMatch(RAW_TOKEN_RE);
}

test("Wave 5B Lane 4a E2E (T-041, T-042, T-044, T-047) — live WASM roundtrips + 720p & 1080p visual evidence", async ({
  page,
}) => {
  test.setTimeout(180_000);
  const consoleErrors: string[] = [];
  const pageErrors: string[] = [];

  page.on("console", (msg) => {
    const text = msg.text();
    if (msg.type() === "error" && !BENIGN_WEBGL_WARN_RE.test(text)) {
      consoleErrors.push(text);
    } else if (
      msg.type() === "warning" &&
      WEBGL_ERROR_RE.test(text) &&
      !BENIGN_WEBGL_WARN_RE.test(text)
    ) {
      consoleErrors.push(text);
    }
  });
  page.on("pageerror", (err) => {
    pageErrors.push(err.message);
  });

  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });

  await page.setViewportSize({ width: 1280, height: 720 });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", {
    timeout: 25_000,
  });

  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).not.toHaveText("0", {
    timeout: 40_000,
  });
  await waitForFrames(page, 3);

  // -------------------------------------------------------------------------
  // 1. T-042: Market (Can Afford filter, Max Affordable CTA, local stock first, 720p layout)
  // -------------------------------------------------------------------------
  await openWindowByKind(page, "market");
  await assertCleanContainer(page, "window-market", "Market");
  const canAffordBtn = page.getByTestId("market-filter-can-afford");
  await expect(canAffordBtn).toBeVisible({ timeout: 20_000 });
  await expect(page.getByTestId("btn-market-max-affordable")).toBeVisible({ timeout: 15_000 });
  // RC-W5B4A-09: Row-1 Can Afford pill, un-truncated Arbitrage strip, Buy CTA inside 720p drawer fold
  const mktDrawerBox = await page.getByTestId("window-host-drawer").boundingBox();
  const allPillBox = await page.getByTestId("market-cat-pill-all").boundingBox();
  const canAffordBox = await canAffordBtn.boundingBox();
  expect(mktDrawerBox).not.toBeNull();
  expect(allPillBox).not.toBeNull();
  expect(canAffordBox).not.toBeNull();
  expect(Math.abs(canAffordBox!.y - allPillBox!.y)).toBeLessThanOrEqual(6);
  const arbStripText = await page.getByTestId("market-arbitrage-strip").innerText();
  expect(arbStripText).toContain("ready route(s)");
  const buyBtnBox = await page.getByTestId("btn-market-buy-selected").boundingBox();
  expect(buyBtnBox).not.toBeNull();
  expect(buyBtnBox!.y + buyBtnBox!.height).toBeLessThanOrEqual(Math.min(720, mktDrawerBox!.y + mktDrawerBox!.height));
  await canAffordBtn.click();
  await expect(canAffordBtn).toHaveAttribute("aria-pressed", "true");
  await waitForFrames(page, 2);
  const buyBtnBoxAfford = await page.getByTestId("btn-market-buy-selected").boundingBox();
  expect(buyBtnBoxAfford).not.toBeNull();
  expect(buyBtnBoxAfford!.y + buyBtnBoxAfford!.height).toBeLessThanOrEqual(Math.min(720, mktDrawerBox!.y + mktDrawerBox!.height));
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t042_market_720p.png"), fullPage: false });
  await page.setViewportSize({ width: 1920, height: 1080 });
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t042_market_1080p.png"), fullPage: false });
  await canAffordBtn.click();
  await page.setViewportSize({ width: 1280, height: 720 });

  // -------------------------------------------------------------------------
  // 2. T-042: Economy (authoritative market_summaries & arbitrage_routes, zero N+1)
  // -------------------------------------------------------------------------
  await openWindowByKind(page, "economy");
  await assertCleanContainer(page, "window-economy", "Economy");
  const marketsTabBtn = page.getByTestId("economy-tab-markets");
  await expect(marketsTabBtn).toBeVisible({ timeout: 15_000 });
  await marketsTabBtn.click();
  await waitForFrames(page, 3);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t042_economy_720p.png"), fullPage: false });
  await page.setViewportSize({ width: 1920, height: 1080 });
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t042_economy_1080p.png"), fullPage: false });
  await page.setViewportSize({ width: 1280, height: 720 });

  // -------------------------------------------------------------------------
  // 3. T-044: Provinces (PlaceLandPlate, WorksWing 832px scoped to Works + Esc unwind)
  // -------------------------------------------------------------------------
  await openWindowByKind(page, "provinces");
  await assertCleanContainer(page, "window-provinces", "Provinces");
  const drawer = page.getByTestId("window-host-drawer");
  const overviewBox = await drawer.boundingBox();
  expect(overviewBox).not.toBeNull();
  expect(overviewBox!.width).toBeLessThanOrEqual(520);

  await page.getByTestId("province-tab-places").click();
  await expect(page.getByTestId("province-seat-land-plate")).toBeVisible({ timeout: 15_000 });
  await expect(page.getByTestId("province-incoming-travelers")).toBeVisible({ timeout: 15_000 });
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t044_provinces_places_720p.png"), fullPage: false });

  await page.getByTestId("province-tab-works").click();
  await expect(page.getByTestId("province-works-wing")).toBeVisible({ timeout: 15_000 });
  await expect
    .poll(async () => (await drawer.boundingBox())?.width ?? 0, { timeout: 5_000 })
    .toBeGreaterThanOrEqual(700);
  await waitForFrames(page, 2);
  const worksBox = await drawer.boundingBox();
  expect(worksBox).not.toBeNull();
  expect(worksBox!.width).toBeGreaterThanOrEqual(700);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t044_provinces_works_720p.png"), fullPage: false });

  await page.setViewportSize({ width: 1920, height: 1080 });
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t044_provinces_works_1080p.png"), fullPage: false });
  await page.setViewportSize({ width: 1280, height: 720 });
  await waitForFrames(page, 2);

  // RC-W5B4A-05: Shell hotkeys (F1 -> Wiki panel, Alt+Left -> back) remain live on non-modal Works tab!
  await page.keyboard.press("F1");
  await expect(page.getByTestId("window-wiki")).toBeVisible({ timeout: 10_000 });
  await page.keyboard.press("Alt+ArrowLeft");
  await expect(page.getByTestId("window-provinces")).toBeVisible({ timeout: 10_000 });
  await page.getByTestId("province-tab-works").click();
  await expect(page.getByTestId("province-works-wing")).toBeVisible({ timeout: 10_000 });
  await waitForFrames(page, 2);

  // Escape unwinds WorksWing back to Overview (~462px) without closing Provinces.
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("province-overview-tab")).toBeVisible({ timeout: 10_000 });
  const unwoundBox = await drawer.boundingBox();
  expect(unwoundBox).not.toBeNull();
  expect(unwoundBox!.width).toBeLessThanOrEqual(520);

  // Close drawer cleanly before opening full-screen windows.
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-provinces")).toHaveCount(0, { timeout: 10_000 });
  await waitForFrames(page, 2);

  // -------------------------------------------------------------------------
  // 4. T-047: Cave Abode Spirit Field (Plant Plan & Auto-Harvest Batching toggle)
  // -------------------------------------------------------------------------
  await openWindowByKind(page, "abode");
  await assertCleanContainer(page, "window-abode", "Abode");
  const autoBatchCard = page.getByTestId("abode-auto-batch-card");
  await autoBatchCard.scrollIntoViewIfNeeded();
  await expect(autoBatchCard).toBeVisible({ timeout: 15_000 });
  const autoToggle = page.getByTestId("btn-abode-auto-harvest-toggle");
  await expect(autoToggle).toBeVisible({ timeout: 10_000 });
  const initialChecked = await autoToggle.getAttribute("aria-checked");
  await autoToggle.click();
  await expect(autoToggle).toHaveAttribute(
    "aria-checked",
    initialChecked === "true" ? "false" : "true",
    { timeout: 10_000 },
  );
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t047_abode_plots_720p.png"), fullPage: false });

  await page.setViewportSize({ width: 1920, height: 1080 });
  await autoBatchCard.scrollIntoViewIfNeeded();
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t047_abode_plots_1080p.png"), fullPage: false });
  await page.setViewportSize({ width: 1280, height: 720 });

  // Restore toggle state and close Abode.
  await autoToggle.click();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-abode")).toHaveCount(0, { timeout: 10_000 });
  await waitForFrames(page, 2);

  // -------------------------------------------------------------------------
  // 5. T-041: Auction House (live banner, Silk Screen / ETA pills, clean layout)
  // -------------------------------------------------------------------------
  await openWindowByKind(page, "auction");
  await assertCleanContainer(page, "window-auction", "Auction");
  await waitForFrames(page, 3);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t041_auction_720p.png"), fullPage: false });
  await page.setViewportSize({ width: 1920, height: 1080 });
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE_DIR, "t041_auction_1080p.png"), fullPage: false });

  expect(consoleErrors, `console errors: ${consoleErrors.join("\n")}`).toEqual([]);
  expect(pageErrors, `page errors: ${pageErrors.join("\n")}`).toEqual([]);
});
