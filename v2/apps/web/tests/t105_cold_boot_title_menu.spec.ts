/** T-105 in a real browser: a player's boot, a dev / e2e boot, and a boot whose simulation cannot load. */
import { expect, test } from "@playwright/test";

test.setTimeout(150_000);

test("a player's cold boot shows the Title Screen and nothing of the empty world", async ({ page }) => {
  await page.goto("/", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("overlay-title_new_game")).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId("title-curtain")).toBeVisible();
  await expect(page.getByTestId("title-footer-seed")).toContainText("No world loaded", { timeout: 60_000 });
  await expect(page.getByTestId("btn-import-y200")).toHaveCount(0);
  await expect(page.getByTestId("turn-controls")).toHaveCount(0);
  await expect(page.getByTestId("title-boot-notice")).toHaveCount(0);
});

for (const flag of ["dev", "e2e"]) {
  test(`?${flag}=1 boots to a usable empty shell; turn controls arrive with the world`, async ({ page }) => {
    await page.goto(`/?${flag}=1`, { waitUntil: "domcontentloaded" });
    const importButton = page.getByTestId("btn-import-y200");
    await expect(importButton).toBeEnabled({ timeout: 90_000 });
    await expect(page.getByTestId("title-curtain")).toHaveCount(0);
    await expect(page.getByTestId("turn-controls")).toHaveCount(0);

    await page.getByTestId("btn-open-game-menu").click();
    await page.getByTestId("btn-game-menu-resume").click();
    await expect(page.getByTestId("overlay-game_menu")).toHaveCount(0);
    await expect(page.getByTestId("overlay-title_new_game")).toHaveCount(0);

    await importButton.click();
    await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });
    await expect(page.getByTestId("turn-controls")).toBeVisible();
  });
}

test("a simulation that cannot load is reported on the title, and Retry recovers", async ({ page }) => {
  await page.route("**/*.wasm*", (route) => route.abort());
  await page.goto("/", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("title-boot-notice")).toBeVisible({ timeout: 60_000 });
  await page.unroute("**/*.wasm*");
  await page.getByTestId("btn-title-boot-retry").click();
  await expect(page.getByTestId("title-boot-notice")).toHaveCount(0, { timeout: 60_000 });
  await expect(page.getByTestId("title-footer-seed")).toContainText("No world loaded");
  await expect(page.getByTestId("btn-title-open-new-game")).toBeEnabled();
});
