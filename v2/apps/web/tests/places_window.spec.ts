/**
 * T-117 browser proof on the live y200 world: Places opens in WindowHost from the rail, `P`, the legacy
 * overlay hand-off and a place link; it toggles closed whatever its subject; the ledger keeps its scroll
 * across Details at 720p; and the open detail pane shows the whole land plate at 1080p.
 */
import { expect, test, type Page } from "@playwright/test";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

test.setTimeout(150_000);

const drawer = (page: Page) => page.locator('[data-testid="window-host-drawer"][data-window-kind="places"]');
const rail = (page: Page) => page.getByTestId("btn-open-window-places");
const rows = (page: Page) => drawer(page).locator('[data-testid^="places-row-"]');

async function boot(page: Page, width: number, height: number): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });
  for (const id of ["btn-title-close", "onboarding-hint-dismiss"]) {
    const btn = page.getByTestId(id);
    if (await btn.isVisible().catch(() => false)) await btn.click();
  }
}

const navigate = (page: Page, kind: string, subject: string): Promise<void> =>
  page.evaluate(([k, s]) => { window.dispatchEvent(new CustomEvent("ttd:navigate-window", { detail: { kind: k, subject: s }, cancelable: true })); }, [kind, subject]);

/** The scrolling ledger well: the closest scroll container around the first row. */
const wellTop = (page: Page, set?: number): Promise<number> =>
  rows(page).first().evaluate((row, top) => {
    let el = row.parentElement;
    while (el !== null && getComputedStyle(el).overflowY !== "auto") el = el.parentElement;
    if (el === null) throw new Error("no ledger well");
    if (top !== undefined) el.scrollTop = top;
    return el.scrollTop;
  }, set);

test("rail, P, place links and the legacy overlay all host Places in WindowHost and toggle it closed", async ({ page }, info) => {
  await boot(page, 1920, 1080);

  await rail(page).click();
  await expect(drawer(page)).toBeVisible();
  await expect(rail(page)).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByTestId("overlay-places_panel")).toHaveCount(0);
  await expect(drawer(page)).toHaveAttribute("aria-label", /\(\d+\)$/);
  await expect(rows(page).first()).toBeVisible();
  // One scroller only: the ledger, never the host body around it.
  expect(await drawer(page).locator(".ttd-places-body").evaluate((el) => {
    const host = el.parentElement!;
    return { overflow: getComputedStyle(host).overflowY, fits: host.scrollHeight <= host.clientHeight + 1, tall: el.clientHeight > 500 };
  })).toEqual({ overflow: "hidden", fits: true, tall: true });
  await rail(page).click();
  await expect(drawer(page)).toHaveCount(0);
  await expect(rail(page)).toHaveAttribute("aria-pressed", "false");

  // Viewing one place, P and the rail still close the window.
  for (const toggle of [() => page.keyboard.press("p"), () => rail(page).click()]) {
    await navigate(page, "places_panel", "l12");
    await expect(drawer(page).getByTestId("places-detail-pane")).toBeVisible();
    await toggle();
    await expect(drawer(page)).toHaveCount(0);
    await expect(page.getByTestId("overlay-places_panel")).toHaveCount(0);
  }
  await page.keyboard.press("p");
  await expect(drawer(page)).toBeVisible();
  await expect(rail(page)).toHaveAttribute("aria-pressed", "true");

  // The map menu still goes through the legacy overlay: it opens the clicked spot, never toggles closed.
  await navigate(page, "places_panel", "l12");
  await expect(drawer(page).locator("[data-place-id=l12]")).toBeVisible();
  await page.mouse.click(960, 480, { button: "right" });
  await page.getByTestId("map-ctx-places").click();
  await expect(page.getByTestId("map-ctx-places")).toHaveCount(0);
  await expect(drawer(page)).toBeVisible();
  await expect(drawer(page).getByTestId("btn-window-back")).toBeEnabled();
  await expect(page.getByTestId("overlay-places_panel")).toHaveCount(0);

  // The open detail pane of a place away from the player shows the whole land plate, unscrolled,
  // even when a long name wraps the route card onto a second line.
  await navigate(page, "place:l12", "");
  const pane = drawer(page).getByTestId("places-detail-pane");
  await expect(pane.locator("[data-place-id=l12]")).toBeVisible();
  await expect(pane.getByTestId("btn-route-fastest")).toBeVisible();
  const card = pane.getByTestId("places-route-card");
  const oneLine = (await card.boundingBox())!.height;
  await card.locator("span").first().evaluate((el) => { el.textContent = "Route to Cửu Khúc Hoàng Tuyền Động Thiên · ~12 seasons · Danger 5"; });
  expect((await card.boundingBox())!.height).toBeGreaterThan(oneLine + 15);
  await waitForRenderSettle(page);
  await page.screenshot({ path: info.outputPath("places_1080_details.png") });
  expect(await pane.evaluate((el) => {
    const plate = el.querySelector("[data-place-id]")!.getBoundingClientRect();
    return plate.bottom - el.getBoundingClientRect().bottom;
  })).toBeLessThanOrEqual(0);

  // Settings on top refuse a new Places window and never show the dock.
  await page.keyboard.press("Escape");
  await expect(drawer(page)).toHaveCount(0);
  await page.evaluate(() => window.dispatchEvent(new CustomEvent("ttd:open-settings")));
  await expect(page.getByTestId("settings-modal")).toBeVisible();
  await navigate(page, "places_panel", "l12");
  await page.keyboard.press("p");
  await waitForRenderSettle(page);
  await expect(drawer(page)).toHaveCount(0);
  await expect(page.locator(".ttd-places-dock")).toHaveCount(0);
});

test("the ledger keeps its scroll when Details hides and re-shows it at 720p", async ({ page }, info) => {
  await boot(page, 1280, 720);
  await page.keyboard.press("p");
  await expect(rows(page).nth(20)).toBeAttached();
  expect(await wellTop(page, 300)).toBe(300);
  await waitForRenderSettle(page);

  const details = drawer(page).getByRole("button", { name: /details/i }).first();
  await details.click();
  await expect(rows(page).first()).toBeHidden();
  await waitForRenderSettle(page);
  await page.screenshot({ path: info.outputPath("places_720_details.png") });
  await details.click();
  await expect(rows(page).first()).toBeAttached();
  await expect.poll(() => wellTop(page)).toBe(300);

  // Leave with Details open, come Back, close Details: still where the player left off.
  await details.click();
  await navigate(page, "news", "");
  await expect(drawer(page)).toHaveCount(0);
  await page.keyboard.press("Alt+ArrowLeft");
  await expect(drawer(page)).toBeVisible();
  await expect(rows(page).first()).toBeHidden();
  await details.click();
  await expect.poll(() => wellTop(page)).toBe(300);
  await page.screenshot({ path: info.outputPath("places_720_scrolled.png") });
});
