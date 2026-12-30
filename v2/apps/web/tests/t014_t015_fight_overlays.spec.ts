/** T-014 / T-015: live Fight Arena overlays and fighter dossier at 720p and 1080p, with retained screenshots. */
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Locator, type Page } from "@playwright/test";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const EVIDENCE = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../../production/qa/evidence/v2");

async function openFight(page: Page): Promise<void> {
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  const fightBtn = page.getByTestId("btn-open-window-fight");
  if ((await fightBtn.count()) === 0 || !(await fightBtn.isVisible())) {
    await expect(page.getByTestId("btn-rail-more")).toBeVisible({ timeout: 40_000 });
    await page.getByTestId("btn-rail-more").click();
  }
  await fightBtn.click();
  await expect(page.getByTestId("fight-hud-a")).toBeVisible({ timeout: 60_000 });
  await expect(page.getByTestId("fight-loading")).toHaveCount(0, { timeout: 60_000 });
}

/** Fails unless the whole box is on screen and nothing paints over (or clips) its corners and centre. */
async function expectUnclipped(box: Locator): Promise<void> {
  const report = await box.evaluate((el) => {
    const r = el.getBoundingClientRect();
    const inView = r.left >= 0 && r.top >= 0 && r.right <= window.innerWidth + 0.5 && r.bottom <= window.innerHeight + 0.5;
    const clippers: string[] = [];
    for (let p = el.parentElement; p !== null; p = p.parentElement) {
      const cs = getComputedStyle(p);
      if (cs.overflowX === "visible" && cs.overflowY === "visible") continue;
      const pr = p.getBoundingClientRect();
      if (r.left < pr.left - 0.5 || r.top < pr.top - 0.5 || r.right > pr.right + 0.5 || r.bottom > pr.bottom + 0.5) clippers.push(p.className);
    }
    const pts = [[0.5, 0.5], [0.02, 0.02], [0.98, 0.02], [0.02, 0.98], [0.98, 0.98]] as const;
    const covered = getComputedStyle(el).pointerEvents === "none"
      ? []
      : pts.filter(([fx, fy]) => !el.contains(document.elementFromPoint(r.left + r.width * fx, r.top + r.height * fy)));
    return { inView, clippers, covered, height: r.height };
  });
  expect(report).toMatchObject({ inView: true, clippers: [], covered: [] });
  expect(report.height).toBeGreaterThan(240);
}

for (const [name, width, height] of [["720p", 1280, 720], ["1080p", 1920, 1080]] as const) {
  test(`T-014/T-015 fight overlays and dossier are whole and wired at ${name}`, async ({ page }) => {
    test.setTimeout(150_000);
    const errors: string[] = [];
    page.on("console", (msg) => { if (msg.type() === "error") errors.push(msg.text()); });
    page.on("pageerror", (err) => errors.push(err.message));
    const shot = (file: string): Promise<Buffer> => page.screenshot({ path: path.join(EVIDENCE, `${file}_${name}.png`) });
    await page.setViewportSize({ width, height });
    await openFight(page);
    const screen = page.getByTestId("fight-screen");

    // Dossier: on <body>, inside the viewport on both sides, with live server stats.
    const expectDossier = async (side: "a" | "b", trigger: string, file: string | null): Promise<void> => {
      await page.getByTestId(`${trigger}-${side}`).hover();
      const card = page.getByTestId(`fighter-dossier-card-${side}`);
      await expect(card).toBeVisible();
      await expectUnclipped(card);
      await expect(page.getByTestId("dossier-atk")).toHaveText(file === null ? /^(×\d+\.\d\d|—)$/ : /^×\d+\.\d\d$/);
      await expect(page.getByTestId("dossier-resistances")).not.toContainText("%");
      if (file !== null) await shot(`${file}_${side}`);
      await page.mouse.move(width / 2, height - 4);
      await expect(card).toHaveCount(0);
    };
    for (const side of ["a", "b"] as const) await expectDossier(side, "fight-dossier-trigger", "t015_fighter_dossier");

    // Prep: Esc cancels only the overlay; Enter launches with the picked rules.
    await page.getByTestId("btn-fight-prep").click();
    const prep = page.getByTestId("fight-prep-overlay");
    await expect(page.getByTestId("btn-prep-begin-fight")).toBeEnabled({ timeout: 20_000 });
    await expectUnclipped(page.getByTestId("fight-prep-window"));
    await shot("t014_fight_prep");
    await page.keyboard.press("Escape");
    await expect(prep).toHaveCount(0);
    await expect(screen).toBeVisible();

    await page.getByTestId("btn-fight-prep").click();
    await expect(page.getByTestId("btn-prep-begin-fight")).toBeEnabled({ timeout: 20_000 });
    await expect(prep).toBeFocused();
    const foeName = (await page.getByTestId("prep-enemy-intel").locator("strong").nth(1).textContent()) ?? "";
    await page.keyboard.press("Enter");
    await expect(prep).toHaveCount(0);
    await expect(page.getByTestId("fight-loading")).toHaveCount(0, { timeout: 60_000 });
    await expect(page.getByTestId("fight-dossier-trigger-b")).toContainText(foeName);

    // Fight Log: Arts and Status list their rows in the default Summary mode.
    await page.keyboard.press("s");
    const verdict = page.getByTestId("fight-autopsy-panel");
    await expect(verdict).toBeVisible();
    await expectUnclipped(verdict);
    await shot("t014_verdict");
    await page.keyboard.press("l");
    const log = page.getByTestId("fight-log-drawer");
    await expect(log).toBeVisible();
    await expect(page.getByTestId("btn-fight-log-mode")).toHaveText("Summary");
    const rows = page.locator('[data-testid^="fight-log-row-"]');
    for (const tab of ["arts", "status"] as const) {
      await page.getByTestId(`btn-fight-log-filter-${tab}`).click();
      expect(await rows.count(), `${tab} rows`).toBeGreaterThan(0);
      // Log and verdict side by side: neither paints over the other.
      await expectUnclipped(log);
      await expectUnclipped(verdict);
      await shot(`t014_fight_log_${tab}`);
    }

    // Autopsy Tab 2 over the log scrim, then alone.
    await page.getByTestId("btn-autopsy-tab-details").click();
    await page.keyboard.press("l");
    await expect(log).toHaveCount(0);
    for (const id of ["dealt", "incoming", "qi_spent", "sustain"]) {
      expect(await page.getByTestId(`autopsy-table-${id}-row`).count(), id).toBeGreaterThan(0);
    }
    await expectUnclipped(verdict);
    await shot("t014_autopsy_tab2");

    // Clicking a hit while the fight plays pauses on that moment and opens its breakdown; Esc unwinds one layer at a time.
    await page.keyboard.press("r");
    await expect(verdict).toHaveCount(0);
    await page.keyboard.press("l");
    await page.getByTestId("btn-fight-log-filter-hits").click();
    await rows.nth(3).click();
    await expect(page.getByTestId("hit-breakdown-panel")).toBeVisible();
    const clock = page.getByTestId("fight-time-readout");
    const before = await clock.textContent();
    await waitForRenderSettle(page, 12);
    expect(await clock.textContent()).toBe(before);
    await shot("t014_hit_breakdown");
    await page.keyboard.press("Escape");
    await expect(page.getByTestId("hit-breakdown-panel")).toHaveCount(0);
    await expect(log).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(log).toHaveCount(0);
    await expect(screen).toBeVisible();

    // Painted fighters get a small header portrait; hovering it opens the same card.
    await page.keyboard.press("Backquote");
    await page.getByTestId("debug-console-input").fill("fight living");
    await page.keyboard.press("Enter");
    await expect(page.getByTestId("debug-console-log")).toContainText("Launched Living Duel", { timeout: 30_000 });
    await page.keyboard.press("Backquote");
    await expect(page.getByTestId("debug-console-drawer")).toHaveCount(0);
    await expect(page.getByTestId("fight-small-portrait-a")).toBeVisible({ timeout: 40_000 });
    for (const side of ["a", "b"] as const) await expectDossier(side, "fight-small-portrait", null);
    expect(errors).toEqual([]);
  });
}
