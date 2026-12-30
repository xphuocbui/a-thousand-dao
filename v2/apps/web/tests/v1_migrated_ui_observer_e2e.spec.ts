import { expect, test, type Page } from "@playwright/test";
import { attachErrorCollectors } from "./helpers/l6_matrix_helpers.js";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

interface RectBox {
  readonly id: string;
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;
  readonly width: number;
  readonly height: number;
}

async function bootY200World(page: Page, width: number, height: number): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });
}

async function toggleObserverModeViaGameMenu(page: Page, targetOn: boolean): Promise<void> {
  await page.keyboard.press("Escape");
  const menu = page.getByTestId("overlay-game_menu");
  await expect(menu).toBeVisible({ timeout: 10_000 });

  const obsBtn = menu.locator("button").filter({ hasText: /Observer:\s*(ON|OFF)/i }).first();
  await expect(obsBtn).toBeVisible({ timeout: 10_000 });
  const label = ((await obsBtn.textContent()) ?? "").trim();
  const isCurrentlyOn = /ON/i.test(label);
  if (isCurrentlyOn !== targetOn) {
    await obsBtn.click();
    await expect(obsBtn).toHaveText(targetOn ? /Observer:\s*ON/i : /Observer:\s*OFF/i, {
      timeout: 15_000,
    });
  }

  await page.keyboard.press("Escape");
  await expect(menu).toHaveCount(0, { timeout: 10_000 });
}

async function measureObserverChromeRects(page: Page): Promise<{
  vw: number;
  vh: number;
  boxes: RectBox[];
  overlaps: string[];
  outOfBounds: string[];
}> {
  return page.evaluate(() => {
    const ids = [
      "top-hud-bar",
      "observer-clock-bar",
      "observer-spotlight-strip",
      "observer-world-pulse-dock",
      "map-bottom-bar",
      "season-pause-banner",
    ];
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const boxes: RectBox[] = [];
    const outOfBounds: string[] = [];

    for (const id of ids) {
      const el = document.querySelector(`[data-testid="${id}"]`);
      if (!(el instanceof HTMLElement)) continue;
      const st = getComputedStyle(el);
      if (st.display === "none" || st.visibility === "hidden") continue;
      const r = el.getBoundingClientRect();
      if (r.width <= 1 || r.height <= 1) continue;
      const box: RectBox = {
        id,
        left: r.left,
        top: r.top,
        right: r.right,
        bottom: r.bottom,
        width: r.width,
        height: r.height,
      };
      boxes.push(box);
      if (box.left < -2 || box.top < -2 || box.right > vw + 2 || box.bottom > vh + 2) {
        outOfBounds.push(
          `${id} [${Math.round(box.left)},${Math.round(box.top)},${Math.round(box.right)},${Math.round(box.bottom)}] outside ${vw}x${vh}`,
        );
      }
    }

    const overlaps: string[] = [];
    const TOL = 2;
    for (let i = 0; i < boxes.length; i += 1) {
      for (let j = i + 1; j < boxes.length; j += 1) {
        const a = boxes[i];
        const b = boxes[j];
        if (!a || !b) continue;
        // The Observer clock docks inside the top bar.
        if (a.id === "top-hud-bar" && b.id === "observer-clock-bar") continue;
        const ox = Math.min(a.right, b.right) - Math.max(a.left, b.left);
        const oy = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
        if (ox > TOL && oy > TOL) {
          overlaps.push(
            `${a.id} overlaps ${b.id} by ${Math.round(ox)}x${Math.round(oy)}px`,
          );
        }
      }
    }

    return { vw, vh, boxes, overlaps, outOfBounds };
  });
}

test("U22 (1/3): Mortal hotkey arbitration (Ctrl+F vs bare F), 10-lens popover & Shift+digit bypass", async ({
  page,
}) => {
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await bootY200World(page, 1280, 720);

  // Ctrl+F opens Character Finder drawer in Mortal Mode.
  await page.keyboard.press("Control+f");
  const drawer = page.getByTestId("window-host-drawer");
  await expect(drawer).toBeVisible({ timeout: 15_000 });
  await expect(drawer).toHaveAttribute("data-window-kind", "character_finder", { timeout: 15_000 });
  await page.keyboard.press("Escape");
  await expect(drawer).toHaveCount(0, { timeout: 10_000 });

  // Bare F preserves Artifact Refining full-screen workshop in Mortal Mode.
  await page.keyboard.press("f");
  const fullHost = page.getByTestId("full-screen-host");
  await expect(fullHost).toBeVisible({ timeout: 15_000 });
  await expect(fullHost).toHaveAttribute("data-fullscreen-kind", "refining", { timeout: 15_000 });
  await page.keyboard.press("Escape");
  await expect(fullHost).toHaveCount(0, { timeout: 10_000 });

  // Open MapLensPopover, verify all 10 lenses, and assert Escape closes popover without opening Game Menu (RC15-8A-P1-08).
  await page.getByTestId("btn-lens-menu").click();
  const popover = page.getByTestId("map-lens-popover");
  await expect(popover).toBeVisible({ timeout: 10_000 });
  await expect(popover.locator('[data-testid^="lens-option-"]')).toHaveCount(10);

  await page.keyboard.press("Escape");
  await expect(popover).toHaveCount(0, { timeout: 10_000 });
  await expect(page.getByTestId("overlay-game_menu")).toHaveCount(0);

  // Re-open MapLensPopover and verify Shift+2 works while popover is open (RC15-7A-P2-02), selecting & closing it.
  await page.getByTestId("btn-lens-menu").click();
  await expect(popover).toBeVisible({ timeout: 10_000 });
  await page.keyboard.press("Shift+2");
  await expect(page.getByTestId("map-legend-row")).toHaveAttribute("data-legend-lens", "geography", {
    timeout: 10_000,
  });
  await expect(popover).toHaveCount(0, { timeout: 10_000 });

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});

test("U22 (2/3): Observer Mode launch, 720p/1080p zero-overlap HUD, shortcuts, lenses & sim_hash invariance", async ({
  page,
}) => {
  test.setTimeout(120_000);
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await bootY200World(page, 1920, 1080);

  // Enter real Observer Mode through Game Menu.
  await toggleObserverModeViaGameMenu(page, true);

  await expect(page.getByTestId("observer-clock-bar")).toBeVisible({ timeout: 15_000 });
  await expect(page.getByTestId("observer-spotlight-strip")).toBeVisible({ timeout: 15_000 });

  // Expand World Pulse dock if collapsed to its vertical tab.
  const pulseTab = page.getByTestId("observer-world-pulse-tab");
  if ((await pulseTab.count()) > 0 && (await pulseTab.isVisible())) {
    await pulseTab.click();
  }
  await expect(page.getByTestId("observer-world-pulse-dock")).toBeVisible({ timeout: 10_000 });

  // Verify Watchlist popover opens from ObserverClockBar and closes cleanly on Escape.
  await page.getByTestId("btn-observer-watchlist").click();
  const watchlist = page.getByTestId("observer-watchlist-popover");
  await expect(watchlist).toBeVisible({ timeout: 10_000 });
  await page.keyboard.press("Escape");
  await expect(watchlist).toHaveCount(0, { timeout: 10_000 });

  // Record zero-overlap HUD layout at 1080p AND 720p.
  const layout1080 = await measureObserverChromeRects(page);
  expect(layout1080.outOfBounds, `1080p out-of-bounds: ${layout1080.outOfBounds.join("; ")}`).toEqual([]);
  expect(layout1080.overlaps, `1080p overlaps: ${layout1080.overlaps.join("; ")}`).toEqual([]);

  await page.setViewportSize({ width: 1280, height: 720 });
  await waitForRenderSettle(page);
  const layout720 = await measureObserverChromeRects(page);
  expect(layout720.outOfBounds, `720p out-of-bounds: ${layout720.outOfBounds.join("; ")}`).toEqual([]);
  expect(layout720.overlaps, `720p overlaps: ${layout720.overlaps.join("; ")}`).toEqual([]);

  // Capture baseline sim_hash across all read-only Observer actions (ADR-0002 / ADR-0017).
  const hashBefore = ((await page.getByTestId("stat-sim-hash").textContent()) ?? "").trim();
  expect(hashBefore).toMatch(/^\d+$/);

  // Ctrl+L must open Game Menu (never bare L World Legends).
  await page.keyboard.press("Control+l");
  await expect(page.getByTestId("overlay-game_menu")).toBeVisible({ timeout: 10_000 });
  await expect(page.getByTestId("window-world_legends")).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("overlay-game_menu")).toHaveCount(0, { timeout: 10_000 });

  // Bare L opens World Legends; switch to Ledger tab.
  await page.keyboard.press("l");
  const legendsWin = page.getByTestId("window-world_legends");
  await expect(legendsWin).toBeVisible({ timeout: 15_000 });
  await page.getByTestId("legends-tab-ledger").click();
  await waitForRenderSettle(page);
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0, { timeout: 10_000 });

  // Ctrl+F opens Character Finder with live cultivators; bare F must NOT open Mortal-only Refining.
  await page.keyboard.press("Control+f");
  const drawer = page.getByTestId("window-host-drawer");
  await expect(drawer).toBeVisible({ timeout: 15_000 });
  await expect(drawer).toHaveAttribute("data-window-kind", "character_finder", { timeout: 15_000 });
  await page.keyboard.press("Escape");
  await expect(drawer).toHaveCount(0, { timeout: 10_000 });

  await page.keyboard.press("f");
  await waitForRenderSettle(page);
  await expect(page.getByTestId("full-screen-host")).toHaveCount(0);

  // Cycle Grand-Sim v2 canonical lenses with Shift+1..0 chords matching MAP_LENS_OPTIONS.
  const lensChecks: ReadonlyArray<readonly [string, string]> = [
    ["Shift+1", "sect_realms"],
    ["Shift+2", "geography"],
    ["Shift+3", "qi_density"],
    ["Shift+9", "diplomatic"],
    ["Shift+0", "calamity"],
  ];
  for (const [chord, expectedLens] of lensChecks) {
    await page.keyboard.press(chord);
    await expect(page.getByTestId("map-legend-row")).toHaveAttribute("data-legend-lens", expectedLens, {
      timeout: 10_000,
    });
  }

  const hashAfter = ((await page.getByTestId("stat-sim-hash").textContent()) ?? "").trim();
  expect(hashAfter, "read-only Observer actions must never mutate sim_hash").toBe(hashBefore);

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});

test("U22 (3/3): God Mode drawer sandbox gate, tab input clearing (RC15-8A-P2-05), Story Seed & Rollback contract", async ({
  page,
}) => {
  test.setTimeout(120_000);
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await bootY200World(page, 1280, 720);

  // God Mode requires Observer Mode (hotkey G is guarded when mortal).
  await page.keyboard.press("g");
  await waitForRenderSettle(page);
  await expect(page.getByTestId("overlay-god_mode")).toHaveCount(0);

  await toggleObserverModeViaGameMenu(page, true);
  await expect(page.getByTestId("observer-clock-bar")).toBeVisible({ timeout: 15_000 });

  // Open God Mode via hotkey G.
  await page.keyboard.press("g");
  const godDrawer = page.getByTestId("overlay-god_mode");
  await expect(godDrawer).toBeVisible({ timeout: 15_000 });

  // Sandbox opt-in gate blocks Invoke Decree & Rollback initially.
  await expect(page.getByTestId("god-sandbox-required-notice")).toBeVisible({ timeout: 10_000 });
  await expect(page.getByTestId("btn-god-invoke-decree")).toBeDisabled();
  await expect(page.getByTestId("btn-god-rollback")).toBeDisabled();

  // Enable Sandbox.
  await page.getByTestId("btn-god-sandbox-toggle").click();
  await page.getByTestId("btn-god-sandbox-confirm").click();
  await expect(page.getByTestId("god-sandbox-required-notice")).toHaveCount(0, { timeout: 15_000 });
  await expect(page.getByTestId("btn-god-invoke-decree")).toBeEnabled({ timeout: 10_000 });

  // Regression guard RC15-8A-P2-05: switching tabs clears DOM input .value cleanly.
  const amountInput = godDrawer.locator("#god-amount-input");
  const textInput = godDrawer.locator("#god-text-input");
  await amountInput.fill("42");
  await textInput.fill("stale_token");
  await expect(amountInput).toHaveValue("42");
  await expect(textInput).toHaveValue("stale_token");

  await page.getByTestId("god-tab-world").click();
  await expect(amountInput).toHaveValue("");
  await expect(textInput).toHaveValue("");

  // Wave 20 houses Story Seeds under the Rules & Forge (`god-tab-forge`) tab.
  await page.getByTestId("god-tab-forge").click();

  // Trigger the first non-target Story Seed to create a live Divine Checkpoint.
  const enabledSeedBtn = godDrawer.locator('[data-testid^="story-seed-"]:not([disabled])').first();
  await expect(enabledSeedBtn).toBeVisible({ timeout: 10_000 });
  await enabledSeedBtn.click();

  const statusBanner = page.getByTestId("god-command-status");
  await expect(statusBanner).toBeVisible({ timeout: 20_000 });
  await expect(statusBanner).toHaveAttribute("role", "status");

  // Divine Rollback button unlocks; verify cancel-first confirm banner then execute rollback.
  const rollbackBtn = page.getByTestId("btn-god-rollback");
  await expect(rollbackBtn).toBeEnabled({ timeout: 15_000 });
  await rollbackBtn.click();
  const confirmBanner = page.getByTestId("god-rollback-confirm");
  await expect(confirmBanner).toBeVisible({ timeout: 10_000 });

  await page.getByTestId("btn-god-rollback-cancel").click();
  await expect(confirmBanner).toHaveCount(0, { timeout: 10_000 });
  await expect(rollbackBtn).toBeEnabled();

  await rollbackBtn.click();
  await expect(confirmBanner).toBeVisible({ timeout: 10_000 });
  await page.getByTestId("btn-god-rollback-confirm").click();
  await expect(statusBanner).toHaveAttribute("role", "status", { timeout: 20_000 });
  await expect(rollbackBtn).toBeDisabled({ timeout: 15_000 });

  // Close drawer with Escape cleanly.
  await page.keyboard.press("Escape");
  await expect(godDrawer).toHaveCount(0, { timeout: 10_000 });

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
