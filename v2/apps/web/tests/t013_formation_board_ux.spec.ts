/** T-013: live Formation Board (Y200 SimHost) at 720p and 1080p, with retained screenshots. */
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const EVIDENCE = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../../production/qa/evidence/v2");

async function openFormationBoard(page: Page): Promise<void> {
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  const fightBtn = page.getByTestId("btn-open-window-fight");
  if ((await fightBtn.count()) === 0 || !(await fightBtn.isVisible())) {
    await expect(page.getByTestId("btn-rail-more")).toBeVisible({ timeout: 40_000 });
    await page.getByTestId("btn-rail-more").click();
  }
  await fightBtn.click();
  await expect(page.getByTestId("fight-loading")).toHaveCount(0, { timeout: 60_000 });
  await page.getByTestId("btn-tab-formation").click();
  await expect(page.locator('[data-testid^="btn-diagram-"][data-testid]:not([data-testid="btn-diagram-known-only"])')).toHaveCount(50, { timeout: 20_000 });
  await expect(page.getByTestId("formation-raise-preview")).toBeVisible({ timeout: 20_000 });
}

for (const [name, width, height] of [["720p", 1280, 720], ["1080p", 1920, 1080]] as const) {
  test(`T-013 Formation Board locks, preview, filter and exits at ${name}`, async ({ page }) => {
    test.setTimeout(150_000);
    const errors: string[] = [];
    page.on("console", (msg) => { if (msg.type() === "error") errors.push(msg.text()); });
    page.on("pageerror", (err) => errors.push(err.message));
    await page.setViewportSize({ width, height });
    await openFormationBoard(page);

    // The live board: two open slots, two locked ones, strength in the badge, negative feed label, raise preview.
    await expect(page.getByTestId("formation-node-0")).toHaveAttribute("data-slot-locked", "false");
    await expect(page.getByTestId("formation-node-3")).toHaveAttribute("data-slot-locked", "true");
    await expect(page.getByTestId("formation-power-badge")).toContainText(/Formation Power [+-]\d+% · ×\d\.\d\d/);
    await expect(page.getByTestId("formation-feed-pill-1-0")).toHaveText(/^-\d\.\ds$/);
    await expect(page.getByTestId("btn-raise-diagram")).toContainText(/Raise to level \d · .+/);
    const options = await page.getByTestId("select-formation-art").locator("option").allTextContents();
    expect(options.filter((o) => o.includes("(,"))).toEqual([]);
    await page.getByTestId("formation-node-3").click();
    await expect(page.getByTestId("formation-slot-locked-note")).toBeVisible();
    await expect(page.getByTestId("btn-formation-place-art")).toBeDisabled();
    await page.mouse.move(2, 2);
    await waitForRenderSettle(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t013_formation_board_${name}.png`) });

    // An open slot tooltip is the top layer: Escape closes it and nothing else.
    await page.getByTestId("formation-node-0").hover();
    const tip = page.locator('[data-testid^="tooltip-card-"]').first();
    await expect(tip).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(tip).toHaveCount(0);
    await expect(page.getByTestId("formation-board")).toBeVisible();
    await page.mouse.move(2, 2);

    // Filter by unaccented Vietnamese, then unwind: Escape blurs the search, clears the filter, returns to the fight.
    const search = page.getByTestId("input-diagram-search");
    await search.click();
    await search.pressSequentially("ngu hanh");
    await expect(page.getByTestId("btn-diagram-ngu_hanh")).toBeVisible();
    await expect(page.getByTestId("formation-diagram-count")).toHaveText(/^\(\d\/50\)$/);
    await page.screenshot({ path: path.join(EVIDENCE, `t013_formation_filter_${name}.png`) });
    await page.keyboard.press("Escape");
    await expect(search).not.toBeFocused();
    await expect(search).toHaveValue("ngu hanh");
    await page.keyboard.press("Escape");
    await expect(search).toHaveValue("");
    await expect(page.getByTestId("formation-board")).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(page.getByTestId("formation-board")).toHaveCount(0);
    await expect(page.getByTestId("fight-screen")).toBeVisible();

    // Back to Map leaves the whole Fight screen in one click.
    await page.getByTestId("btn-tab-formation").click();
    await page.getByTestId("btn-formation-back-map").click();
    await expect(page.getByTestId("fight-screen")).toHaveCount(0);
    await expect(page.getByTestId("settings-modal")).toHaveCount(0);
    expect(errors).toEqual([]);
  });
}
