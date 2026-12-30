import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import { attachErrorCollectors } from "./helpers/l6_matrix_helpers.js";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const EVIDENCE = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../../production/qa/evidence/v2");
const SIZES = [
  { tag: "720p", width: 1280, height: 720 },
  { tag: "1080p", width: 1920, height: 1080 },
] as const;

test.use({ actionTimeout: 15_000 });

interface Box { readonly id: string; readonly l: number; readonly t: number; readonly r: number; readonly b: number }

async function shot(page: Page, name: string): Promise<void> {
  await waitForRenderSettle(page);
  await page.screenshot({ path: path.join(EVIDENCE, name), fullPage: false, timeout: 20_000 });
}

/** Boots the year-200 world and ascends to Observer mode through the game menu. */
async function bootObserver(page: Page, width: number, height: number): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });
  await page.keyboard.press("Escape");
  const menu = page.getByTestId("overlay-game_menu");
  const detach = page.getByTestId("btn-game-menu-detach-observer");
  await expect(detach).toBeVisible({ timeout: 10_000 });
  await detach.click();
  await detach.click();
  await expect(menu).toHaveCount(0, { timeout: 10_000 });
  await expect(page.getByTestId("observer-clock-bar")).toBeVisible({ timeout: 15_000 });
}

async function boxes(page: Page, ids: readonly string[]): Promise<readonly Box[]> {
  return page.evaluate((list) => list.flatMap((id) => {
    const el = document.querySelector(`[data-testid="${id}"]`);
    if (!(el instanceof HTMLElement) || getComputedStyle(el).visibility === "hidden") return [];
    const r = el.getBoundingClientRect();
    return r.width > 1 && r.height > 1 ? [{ id, l: r.left, t: r.top, r: r.right, b: r.bottom }] : [];
  }), [...ids]);
}

/** Fails when any of the present panels leaves the screen or covers another one. */
async function expectClear(page: Page, ids: readonly string[], label: string): Promise<void> {
  const list = await boxes(page, ids);
  const view = page.viewportSize() ?? { width: 0, height: 0 };
  const faults: string[] = [];
  const show = (x: Box): string => `${x.id}[${[x.l, x.t, x.r, x.b].map(Math.round).join(",")}]`;
  list.forEach((a, i) => {
    if (a.l < -1 || a.t < -1 || a.r > view.width + 1 || a.b > view.height + 1) faults.push(`${show(a)} off screen`);
    for (const b of list.slice(i + 1)) {
      if (Math.min(a.r, b.r) - Math.max(a.l, b.l) > 1 && Math.min(a.b, b.b) - Math.max(a.t, b.t) > 1) faults.push(`${show(a)} covers ${show(b)}`);
    }
  });
  expect(faults, label).toEqual([]);
}

const CHROME = ["top-hud-bar", "observer-spotlight-strip", "observer-world-pulse-dock", "map-bottom-bar", "season-pause-banner"] as const;

async function mapCentre(page: Page): Promise<string> {
  return page.evaluate(() => {
    const info = window.__ttdMapStats?.().info;
    return info === undefined ? "" : `${info.centerTileX.toFixed(1)},${info.centerTileY.toFixed(1)}`;
  });
}

/** Tooltips open under a resting pointer; park it on the bare middle of the top bar before a capture. */
async function parkPointer(page: Page): Promise<void> {
  const size = page.viewportSize() ?? { width: 1280, height: 720 };
  await page.mouse.move(size.width * 0.56, 44);
}

/** WCAG contrast of the first drama's place link against what is really painted behind it. */
async function dramaLinkContrast(page: Page): Promise<number> {
  return page.evaluate(() => {
    const link = document.querySelector('[data-testid^="drama-card-"] button.ttd-tooltip-link')!;
    const card = link.closest('[data-testid^="drama-card-"]')!;
    const rgba = (css: string): number[] => {
      const n = (css.match(/[\d.]+/g) ?? []).map(Number);
      return [n[0]!, n[1]!, n[2]!, n[3] ?? 1];
    };
    const lum = (c: readonly number[]): number => {
      const [r, g, b] = c.slice(0, 3).map((v) => (v / 255 <= 0.04045 ? v / 255 / 12.92 : ((v / 255 + 0.055) / 1.055) ** 2.4));
      return 0.2126 * r! + 0.7152 * g! + 0.0722 * b!;
    };
    const base = rgba(getComputedStyle(card).backgroundColor);
    const tint = rgba(getComputedStyle(link).backgroundColor);
    const back = base.map((v, i) => v * (1 - tint[3]!) + tint[i]! * tint[3]!);
    const [hi, lo] = [lum(rgba(getComputedStyle(link).color)), lum(back)].sort((x, y) => y - x);
    return (hi! + 0.05) / (lo! + 0.05);
  });
}

for (const { tag, width, height } of SIZES) {
  test(`T-078/T-079 ${tag}: docked top bar, opening flashpoints, watchlist cap and journal`, async ({ page }) => {
    test.setTimeout(180_000);
    const { consoleErrors, pageErrors } = attachErrorCollectors(page);
    await bootObserver(page, width, height);

    // T-079: the clock sits inside the top bar, next to a visible calendar, and nothing in it is cut off.
    const top = await page.evaluate(() => {
      const rect = (sel: string): DOMRect => document.querySelector(sel)!.getBoundingClientRect();
      const bar = rect('[data-testid="top-hud-bar"]');
      const clock = rect('[data-testid="observer-clock-bar"]');
      const slot = document.querySelector('[data-testid="topbar-observer-slot"]')!;
      const cartouche = rect(".ttd-topbar-cartouche");
      return {
        inside: clock.top >= bar.top - 1 && clock.bottom <= bar.bottom + 1 && clock.right <= slot.getBoundingClientRect().right + 1,
        slotOverflow: slot.scrollWidth - slot.clientWidth,
        calendarClear: cartouche.width > 40 && (cartouche.right <= clock.left + 1 || cartouche.left >= clock.right - 1),
        windowTops: [document.documentElement, document.querySelector(".ttd-shell")!].map((el) => getComputedStyle(el).getPropertyValue("--ttd-window-top").trim()),
      };
    });
    expect(top).toEqual({ inside: true, slotOverflow: 0, calendarClear: true, windowTops: ["84px", "84px"] });

    // Left windows really open in the row the docked clock gave back.
    await page.keyboard.press("l");
    const legends = page.getByTestId("window-host-drawer");
    await expect(legends).toBeVisible({ timeout: 15_000 });
    expect(await legends.evaluate((el) => getComputedStyle(el).getPropertyValue("--ttd-window-top").trim())).toBe("84px");
    await expect.poll(() => legends.evaluate((el) => Math.round(el.getBoundingClientRect().top))).toBeLessThanOrEqual(86);
    await page.keyboard.press("Escape");
    await expect(legends).toHaveCount(0);

    // T-078: 3-4 curated flashpoints with working buttons.
    const section = page.getByTestId("observer-opening-flashpoints");
    await expect(section).toBeVisible({ timeout: 15_000 });
    const cards = section.locator('article[data-testid^="flashpoint-"]');
    const count = await cards.count();
    expect(count).toBeGreaterThanOrEqual(3);
    expect(count).toBeLessThanOrEqual(4);
    await parkPointer(page);
    await expectClear(page, CHROME, "observer chrome");
    await shot(page, `t078_opening_flashpoints_${tag}.png`);

    const first = cards.first();
    const before = await mapCentre(page);
    await first.getByRole("button", { name: /^Jump to/ }).click();
    await expect.poll(() => mapCentre(page), { message: "Jump must move the map", timeout: 10_000 }).not.toBe(before);
    await first.getByRole("button", { name: /^Watch / }).click();
    await expect(first.getByRole("button", { name: /^Watch / })).toHaveAttribute("aria-pressed", "true", { timeout: 15_000 });
    const follow = section.locator('[data-testid^="btn-flashpoint-follow-"]:not([disabled])').first();
    await follow.click();
    await expect(follow).toHaveAttribute("aria-pressed", "true", { timeout: 15_000 });
    await parkPointer(page);
    await expectClear(page, CHROME, "observer chrome while watching");
    await shot(page, `t078_flashpoint_watch_follow_${tag}.png`);
    await follow.click();
    await expect(follow).toHaveAttribute("aria-pressed", "false", { timeout: 15_000 });

    // T-079: the Dramas tab counts watched dramas against the server's cap.
    await page.getByTestId("btn-observer-watchlist").click();
    const popover = page.getByTestId("observer-watchlist-popover");
    await expect(popover).toBeVisible();
    const dramas = page.getByTestId("watchlist-tab-arcs");
    await dramas.click();
    const label = (await dramas.textContent()) ?? "";
    const [, used, cap] = /\((\d+)\/(\d+)\)/.exec(label) ?? [];
    expect(Number(cap), label).toBe(16);
    expect(Number(used), label).toBeLessThanOrEqual(16);
    await expect(page.getByTestId("observer-spotlight-strip")).toBeVisible();
    await expect(page.getByTestId("map-bottom-bar")).toBeVisible();
    await expectClear(
      page,
      ["top-hud-bar", "observer-watchlist-popover", "observer-spotlight-strip", "map-bottom-bar", "observer-world-pulse-dock"],
      `watchlist (${tag})`,
    );
    const link = popover.locator('[data-testid^="drama-card-"] button.ttd-tooltip-link').first();
    await link.scrollIntoViewIfNeeded();
    await parkPointer(page);
    expect(await dramaLinkContrast(page), "resting link").toBeGreaterThanOrEqual(4.5);
    await link.hover();
    await expect.poll(() => link.evaluate((el) => el.matches(":hover"))).toBe(true);
    await waitForRenderSettle(page);
    expect(await dramaLinkContrast(page), "hovered link").toBeGreaterThanOrEqual(4.5);
    await parkPointer(page);

    // The Run Until menu opens over the watchlist, not under it.
    await page.getByTestId("btn-observer-run-until").click();
    const nextEra = page.getByTestId("btn-run-until-next_era");
    await expect(nextEra).toBeVisible();
    expect(await nextEra.evaluate((el) => {
      const r = el.getBoundingClientRect();
      return el.contains(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2));
    }), "Run Until item is reachable").toBe(true);
    await page.getByTestId("btn-observer-run-until").click();
    await expect(nextEra).toHaveCount(0);
    await parkPointer(page);
    await shot(page, `t079_watchlist_dramas_${tag}.png`);
    await page.getByTestId("btn-observer-watchlist").click();
    await expect(popover).toHaveCount(0);

    // The window ends once time moves on.
    await page.getByTestId("btn-observer-pause").click();
    await expect(section).toHaveCount(0, { timeout: 60_000 });
    await page.getByTestId("btn-observer-pause").click();
    await parkPointer(page);
    await expectClear(page, CHROME, "observer chrome after a season");
    await shot(page, `t079_observer_hud_${tag}.png`);

    expect(consoleErrors).toEqual([]);
    expect(pageErrors).toEqual([]);
  });

  test(`T-075/T-079 ${tag}: God Mode guard, branch saves, banners, docking and stamped journal`, async ({ page }) => {
    test.setTimeout(180_000);
    const { consoleErrors, pageErrors } = attachErrorCollectors(page);
    await bootObserver(page, width, height);
    const lead = ((await page.locator('[data-testid^="spotlight-card-p"]').first().getAttribute("data-testid")) ?? "").replace("spotlight-card-", "");
    await page.keyboard.press("g");
    const drawer = page.getByTestId("overlay-god_mode");
    await expect(drawer).toBeVisible({ timeout: 15_000 });
    await parkPointer(page);
    await expectClear(page, [...CHROME, "overlay-god_mode"], "drawer beside the pulse dock");

    // Cancel-first Sandbox confirm.
    await page.getByTestId("btn-god-sandbox-toggle").click();
    await expect(page.getByTestId("god-sandbox-confirm")).toBeVisible();
    await expect(page.getByTestId("btn-god-sandbox-cancel")).toBeFocused();
    await shot(page, `t075_sandbox_confirm_${tag}.png`);
    await page.keyboard.press("Enter");
    await expect(page.getByTestId("god-sandbox-confirm")).toHaveCount(0);
    await expect(page.getByTestId("god-sandbox-required-notice")).toBeVisible();
    await page.getByTestId("btn-god-sandbox-toggle").click();
    await page.keyboard.press("Escape");
    await expect(page.getByTestId("god-sandbox-confirm")).toHaveCount(0);
    await expect(drawer).toBeVisible();
    // Escape still cancels only the card after focus has left it.
    await page.getByTestId("btn-god-sandbox-toggle").click();
    await parkPointer(page);
    await expect(page.getByTestId("tooltip-layer")).toHaveCount(0);
    await page.evaluate(() => { (document.activeElement as HTMLElement | null)?.blur(); });
    await page.keyboard.press("Escape");
    await expect(page.getByTestId("god-sandbox-confirm")).toHaveCount(0);
    await expect(drawer).toBeVisible();

    // Two saves in one season make two branches; a double click makes only one.
    const status = page.getByTestId("god-command-status");
    await page.getByTestId("btn-god-branch-save").dblclick();
    await expect(status).toContainText("branch_y1202_s1_1", { timeout: 30_000 });
    await expect(page.getByTestId("btn-god-branch-save")).toBeEnabled({ timeout: 15_000 });
    await waitForRenderSettle(page);
    await page.getByTestId("btn-god-branch-save").click();
    await expect(status).toContainText("branch_y1202_s1_2", { timeout: 30_000 });

    await page.getByTestId("btn-god-sandbox-toggle").click();
    await page.getByTestId("btn-god-sandbox-confirm").click();
    await expect(page.getByTestId("god-sandbox-required-notice")).toHaveCount(0, { timeout: 15_000 });
    await page.getByTestId("god-op-grant_stones").click();
    await drawer.locator("#god-target-input").fill(lead);
    await expect(drawer.locator("#god-target-input")).toHaveValue(lead);
    await waitForRenderSettle(page);
    const seal = page.getByTestId("btn-observer-sandbox-seal");
    const invoke = async (nth: number): Promise<void> => {
      await page.getByTestId("btn-god-invoke-decree").click();
      await expect(status).toHaveAttribute("role", "status", { timeout: 15_000 });
      await expect(page.getByTestId("god-busy-spinner")).toHaveCount(0, { timeout: 15_000 });
      await expect(seal).toHaveText(String(nth), { timeout: 15_000 });
    };
    await invoke(1);
    // The same decree again in the same season, then two whose host event names no target.
    await invoke(2);
    await page.getByTestId("god-tab-world").click();
    await page.getByTestId("god-op-shift_land_qi").click();
    await drawer.locator("#god-target-input").fill("l1");
    await drawer.locator("#god-amount-input").fill("1.5");
    await expect(drawer.locator("#god-amount-input")).toHaveValue("1.5");
    await waitForRenderSettle(page);
    await invoke(3);
    await page.getByTestId("god-op-trigger_world_cycle").click();
    await drawer.locator("#god-target-input").fill("");
    await drawer.locator("#god-text-input").fill("secret_realm");
    await expect(drawer.locator("#god-text-input")).toHaveValue("secret_realm");
    await waitForRenderSettle(page);
    await invoke(4);

    for (const tab of ["incarnate", "ripples"]) {
      await page.getByTestId(`god-tab-${tab}`).click();
      const banner = page.getByTestId(`god-banner-${tab}`);
      await expect(banner).toBeVisible();
      expect(await banner.locator("img").evaluate((img: HTMLImageElement) => img.complete && img.naturalWidth > 0)).toBe(true);
      await parkPointer(page);
      await shot(page, `t075_${tab}_banner_${tag}.png`);
    }

    await expect(drawer).toContainText("Decrees: 4");
    await expect(drawer.locator('[data-testid^="god-ripple-card-"]')).toHaveCount(4);
    await expect(seal).toContainText("4");
    await expect(page.getByTestId("god-banner-ripples")).toContainText("4 recorded");

    // The decree above unlocked a milestone; the journal shows the season it happened in.
    await drawer.getByRole("button", { name: "Journal" }).click();
    const journal = page.getByTestId("overlay-observer_journal");
    await expect(journal).toBeVisible({ timeout: 15_000 });
    await expect(page.locator('[data-testid^="journal-stamp-"]').filter({ hasText: "Year 1202, Spring" }).first()).toBeVisible({ timeout: 15_000 });
    await shot(page, `t079_journal_stamped_${tag}.png`);
    await page.getByTestId("journal-tab-quick-controls").click();
    await expect(page.getByTestId("journal-quick-controls")).toBeVisible();
    await expect(page.getByTestId("btn-observer-toggle")).toBeVisible();
    await shot(page, `t079_journal_quick_controls_${tag}.png`);
    await page.getByTestId("btn-close-observer_journal").click();
    await expect(journal).toHaveCount(0);

    expect(consoleErrors).toEqual([]);
    expect(pageErrors).toEqual([]);
  });

  test(`T-079 ${tag}: God Mode drawer clears Fighter B in a spectator fight`, async ({ page }) => {
    test.setTimeout(120_000);
    const { consoleErrors, pageErrors } = attachErrorCollectors(page);
    await bootObserver(page, width, height);
    await page.keyboard.press("g");
    const drawer = page.getByTestId("overlay-god_mode");
    await expect(drawer).toBeVisible({ timeout: 15_000 });
    await page.keyboard.press("Backquote");
    await page.getByTestId("debug-console-input").fill("fight tier3");
    await page.keyboard.press("Enter");
    await expect(page.getByTestId("fight-screen")).toBeVisible({ timeout: 20_000 });
    await expect(page.getByTestId("fight-loading")).toHaveCount(0, { timeout: 60_000 });
    await page.keyboard.press("Backquote");
    await expect(page.getByTestId("debug-console-drawer")).toHaveCount(0);
    await expect(drawer).toHaveAttribute("data-dock-side", "left", { timeout: 15_000 });
    await expectClear(page, ["overlay-god_mode", "fight-bay-b", "fight-playback-bar"], "drawer beside Fighter B");
    await shot(page, `t079_fight_drawer_left_${tag}.png`);
    expect(consoleErrors).toEqual([]);
    expect(pageErrors).toEqual([]);
  });
}
