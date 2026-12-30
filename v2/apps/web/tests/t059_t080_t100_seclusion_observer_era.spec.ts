import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import { attachErrorCollectors } from "./helpers/l6_matrix_helpers.js";

const EVIDENCE = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../../production/qa/evidence/v2");
const SIZES = [
  { tag: "720p", width: 1280, height: 720 },
  { tag: "1080p", width: 1920, height: 1080 },
] as const;

test.use({ actionTimeout: 15_000 });

interface Box { readonly id: string; readonly l: number; readonly t: number; readonly r: number; readonly b: number }

async function waitPainted(page: Page, frames = 2): Promise<void> {
  await page.evaluate(async (count) => {
    if (document.fonts !== undefined) await document.fonts.ready;
    for (let i = 0; i < count; i += 1) {
      await new Promise<void>((resolve) => requestAnimationFrame(() => resolve()));
    }
  }, frames);
}

async function shot(page: Page, name: string): Promise<void> {
  await waitPainted(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE, name), fullPage: false, timeout: 20_000 });
}

async function parkPointer(page: Page): Promise<void> {
  await page.mouse.move(4, 4);
}

async function boxes(page: Page, ids: readonly string[]): Promise<readonly Box[]> {
  return page.evaluate((list) => list.flatMap((id) => {
    const el = document.querySelector(`[data-testid="${id}"]`);
    if (!(el instanceof HTMLElement) || getComputedStyle(el).visibility === "hidden") return [];
    const r = el.getBoundingClientRect();
    return r.width > 1 && r.height > 1 ? [{ id, l: r.left, t: r.top, r: r.right, b: r.bottom }] : [];
  }), [...ids]);
}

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

/** Starts a pure read-only Observer world via the Title -> New Game modal (`can_birth_into_era === true`). */
async function bootCleanObserver(page: Page, width: number, height: number): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.goto("/", { waitUntil: "domcontentloaded" });
  const newLife = page.getByTestId("btn-title-open-new-game");
  await expect(newLife).toBeVisible({ timeout: 60_000 });
  await newLife.click();
  const obsPlaque = page.getByTestId("title-playstyle-observer");
  await expect(obsPlaque).toBeVisible({ timeout: 15_000 });
  await obsPlaque.click();
  await page.getByTestId("btn-title-new-game").click();
  await expect(page.getByTestId("observer-clock-bar")).toBeVisible({ timeout: 60_000 });
}

for (const { tag, width, height } of SIZES) {
  test(`T-080/T-100/T-059 ${tag}: Run-Until 40/120/400s + Watchlist/CL-04 + Birth Into Era + Seclusion Digest/Toast`, async ({ page }) => {
    test.setTimeout(180_000);
    const { consoleErrors, pageErrors } = attachErrorCollectors(page);
    await bootCleanObserver(page, width, height);

    // CL-04 docking preserved with new T-100 CTA in ObserverClockBar.
    const topCheck = await page.evaluate(() => {
      const slot = document.querySelector('[data-testid="topbar-observer-slot"]')!;
      const bar = document.querySelector('[data-testid="top-hud-bar"]')!.getBoundingClientRect();
      const clock = document.querySelector('[data-testid="observer-clock-bar"]')!.getBoundingClientRect();
      return {
        dockedAttr: document.documentElement.dataset["observerClockDocked"],
        slotOverflow: slot.scrollWidth - slot.clientWidth,
        insideTopbar: clock.top >= bar.top - 1 && clock.bottom <= bar.bottom + 1,
      };
    });
    expect(topCheck).toEqual({ dockedAttr: "true", slotOverflow: 0, insideTopbar: true });

    // T-100: clean read-only Observer world enables 'Birth Into This Evolved Era' CTA.
    const birthBtn = page.getByTestId("btn-observer-birth-into-era");
    await expect(birthBtn).toBeVisible({ timeout: 15_000 });
    await expect(birthBtn).toBeEnabled({ timeout: 15_000 });
    await expect(birthBtn).toHaveAttribute("data-birth-eligible", "true");

    // T-080: Watchlist Popover opens cleanly with CL-04 clearance, Auto-Pause pacing metadata,
    // and Run-Until 40/120/400s + scope menu portaled ABOVE the Watchlist.
    await page.getByTestId("btn-observer-watchlist").click();
    const popover = page.getByTestId("observer-watchlist-popover");
    await expect(popover).toBeVisible({ timeout: 15_000 });
    await page.getByTestId("watchlist-tab-auto_pause").click();
    const pacingMeta = page.getByTestId("observer-pacing-meta");
    await expect(pacingMeta).toBeVisible({ timeout: 15_000 });
    await expect(pacingMeta).toContainText("1x: 6s");
    await expect(pacingMeta).toContainText("4x: 8s");
    await expect(pacingMeta).toContainText("10x: 10s");

    await page.getByTestId("watchlist-tab-arcs").click();
    await expectClear(
      page,
      ["top-hud-bar", "observer-watchlist-popover", "observer-spotlight-strip", "map-bottom-bar", "observer-world-pulse-dock"],
      `watchlist clearance (${tag})`,
    );

    // Open Run-Until menu over the open Watchlist (CL-04 z=44/46 portaling) & select 120s + watched_only.
    await page.getByTestId("btn-observer-run-until").click();
    const menu = page.getByTestId("observer-run-until-menu");
    await expect(menu).toBeVisible({ timeout: 10_000 });
    await expect(page.getByTestId("btn-run-until-cap-40")).toBeVisible();
    await expect(page.getByTestId("btn-run-until-cap-120")).toBeVisible();
    await expect(page.getByTestId("btn-run-until-cap-400")).toBeVisible();
    await page.getByTestId("btn-run-until-cap-120").click();
    await expect(page.getByTestId("btn-run-until-cap-120")).toHaveAttribute("aria-pressed", "true");
    await page.getByTestId("btn-run-until-scope-watched_only").click();
    await expect(page.getByTestId("btn-run-until-scope-watched_only")).toHaveAttribute("aria-pressed", "true");
    await expect(page.getByTestId("run-until-cap-summary")).toContainText("120");
    const menuTopReachable = await page.getByTestId("btn-run-until-cap-400").evaluate((el) => {
      const r = el.getBoundingClientRect();
      return el.contains(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2));
    });
    expect(menuTopReachable, "portaled Run-Until cap button must sit above watchlist").toBe(true);
    await parkPointer(page);
    await shot(page, `t080_run_until_watchlist_${tag}.png`);
    await page.getByTestId("btn-observer-run-until").click();
    await page.getByTestId("btn-observer-watchlist").click();

    // T-100: Open 'Birth Into This Evolved Era' modal, verify preservation notice, screenshot & confirm!
    await birthBtn.click();
    const modal = page.getByTestId("birth-into-era-modal");
    await expect(modal).toBeVisible({ timeout: 10_000 });
    await expect(page.getByTestId("birth-era-preservation-notice")).toContainText("Achievements");
    await expect(page.getByTestId("birth-era-preservation-notice")).toContainText("Codex");
    await expect(page.getByTestId("birth-era-preservation-notice")).toContainText("Karma");
    await page.getByTestId("input-birth-era-name").fill("Lin Xuan");
    await page.getByTestId("birth-era-origin-tong_mon").click();
    await parkPointer(page);
    await shot(page, `t100_birth_into_era_modal_${tag}.png`);

    await page.getByTestId("btn-birth-era-confirm").click();
    await expect(modal).toHaveCount(0, { timeout: 30_000 });
    await expect(page.getByTestId("observer-clock-bar")).toHaveCount(0, { timeout: 20_000 });
    await expect(page.getByTestId("player-portrait-dock")).toBeVisible({ timeout: 20_000 });

    // Complete the newly-birthed Fated QR1 Destiny Perk Ceremony so the map HUD & ToastStack are unobstructed.
    const perkDialog = page.getByTestId("overlay-perk_picker");
    if (await perkDialog.isVisible({ timeout: 5_000 }).catch(() => false)) {
      const offer = perkDialog.locator('[data-testid^="perk-offer-"]').first();
      if (await offer.isVisible().catch(() => false)) await offer.click();
      const claimBtn = perkDialog.locator('[data-testid^="btn-perk-claim-"]').first();
      await expect(claimBtn).toBeEnabled({ timeout: 5_000 });
      await claimBtn.click();
      await expect(perkDialog).toHaveCount(0, { timeout: 15_000 });
    }

    // T-059: Execute a REAL multi-season Closed-Door Seclusion via FocusComparisonModal -> End Turn
    // (zero synthetic page.evaluate() CustomEvent faking!) and verify live SeclusionDigestDto + receipt toasts.
    await page.getByTestId("btn-open-focus-comparison").click();
    const focusModal = page.getByTestId("overlay-focus_comparison");
    await expect(focusModal).toBeVisible({ timeout: 15_000 });
    await focusModal.getByTestId("btn-focus-select-closed_door").click();
    await focusModal.getByTestId("btn-focus-confirm").click();
    await expect(focusModal).toHaveCount(0, { timeout: 10_000 });
    await page.getByTestId("btn-next-season").click();

    // If a random/blocking modal woke up during seclusion, resolve it cleanly if present so the digest is unobstructed.
    const eventModal = page.getByTestId("overlay-event_modal");
    if (await eventModal.isVisible({ timeout: 2_000 }).catch(() => false)) {
      const choiceBtn = eventModal.locator("button").last();
      if (await choiceBtn.isVisible().catch(() => false)) await choiceBtn.click();
    }

    const digestCard = page.getByTestId("seclusion-digest-card");
    await expect(digestCard).toBeVisible({ timeout: 45_000 });
    await expect(digestCard).toHaveAttribute("data-seclusion-verb", "closed_door");
    await expect(page.getByTestId("season-pause-continue")).toBeVisible();
    await expect(page.getByTestId("season-pause-step")).toHaveCount(0);
    await expect(page.getByTestId("seclusion-digest-line-0")).toBeVisible();
    await expect(page.getByTestId("seclusion-digest-line-2")).toBeVisible();
    const digestLineCount = await page.locator('[data-testid^="seclusion-digest-line-"]').count();
    expect(digestLineCount).toBeGreaterThanOrEqual(3);
    expect(digestLineCount).toBeLessThanOrEqual(5);

    await expect(page.getByTestId("toast-stack")).toBeVisible({ timeout: 10_000 });
    await expect(page.locator('[data-seclusion-receipt="true"]').first()).toBeVisible({ timeout: 10_000 });
    const receiptToastCount = await page.locator('[data-seclusion-receipt="true"]').count();
    expect(receiptToastCount).toBeGreaterThanOrEqual(1);
    expect(receiptToastCount).toBeLessThanOrEqual(tag === "720p" ? 2 : 3);

    // Zero clipping check: every rendered digest line must fit inside SeasonPauseBanner without vertical clipping.
    const clipCheck = await page.evaluate(() => {
      const banner = document.querySelector('[data-testid="season-pause-banner"]');
      if (!(banner instanceof HTMLElement)) return { ok: false, reason: "missing banner" };
      const bRect = banner.getBoundingClientRect();
      const lines = Array.from(document.querySelectorAll('[data-testid^="seclusion-digest-line-"]'));
      const clipped = lines
        .map((el) => {
          const r = el.getBoundingClientRect();
          return { id: el.getAttribute("data-testid"), bottom: Math.round(r.bottom), bannerBottom: Math.round(bRect.bottom) };
        })
        .filter((item) => item.bottom > item.bannerBottom + 1);
      return { ok: clipped.length === 0, clipped, bannerHeight: Math.round(bRect.height) };
    });
    expect(clipCheck.ok, `Digest lines clipped (${tag}): ${JSON.stringify(clipCheck)}`).toBe(true);

    await expectClear(page, ["season-pause-banner", "toast-stack", "onboarding-hint-banner", "map-bottom-bar"], `seclusion digest + toast clearance (${tag})`);
    await parkPointer(page);
    await shot(page, `t059_seclusion_digest_toast_${tag}.png`);

    expect(consoleErrors).toEqual([]);
    expect(pageErrors).toEqual([]);
  });

  test(`T-080/T-100 ${tag}: Live Watchlist Auto-Refill & Ineligible Birth-Into-Era on Y200 Detached Observer`, async ({ page }) => {
    test.setTimeout(180_000);
    const { consoleErrors, pageErrors } = attachErrorCollectors(page);
    await page.setViewportSize({ width, height });
    await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
    await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
    await page.getByTestId("btn-import-y200").click();
    await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });

    // Detach to Observer (prior mortal life -> T-100 Birth Into Era must be disabled with prior_mortal_life).
    await page.keyboard.press("Escape");
    const detach = page.getByTestId("btn-game-menu-detach-observer");
    await expect(detach).toBeVisible({ timeout: 10_000 });
    await detach.click();
    await detach.click();
    await expect(page.getByTestId("observer-clock-bar")).toBeVisible({ timeout: 15_000 });

    const birthBtn = page.getByTestId("btn-observer-birth-into-era");
    await expect(birthBtn).toBeVisible();
    await expect(birthBtn).toBeDisabled();
    await expect(birthBtn).toHaveAttribute("data-birth-eligible", "false");

    // Pick an UNWATCHED Deity Transformation killer (`strongPid`, NOT watched before duel) and
    // watch a lower-realm sect cultivator (`victimPid`) from Ones to Watch so the lethal duel
    // deterministically produces a fallen watched sect member -> live killer + sect-peer Refill rows!
    await page.getByTestId("btn-observer-watchlist").click();
    const popover = page.getByTestId("observer-watchlist-popover");
    await expect(popover).toBeVisible();
    await page.getByTestId("watchlist-tab-ones_to_watch").click();
    const onesCards = popover.locator('[data-testid^="ones-card-p"]');
    await expect(onesCards.first()).toBeVisible({ timeout: 15_000 });
    const onesData = await onesCards.evaluateAll((els) =>
      els.map((el) => {
        const pid = (el.getAttribute("data-testid") ?? "").replace("ones-card-", "");
        const text = el.textContent ?? "";
        const btn = el.querySelector('[data-testid^="btn-ones-watch-p"]');
        const watched = (btn?.textContent ?? "").trim() !== "Watch";
        return { pid, text, watched };
      }),
    );
    const killerPick = onesData.find((c) => !c.watched) ?? onesData[0]!;
    const victimPick =
      [...onesData].reverse().find(
        (c) =>
          c.pid !== killerPick.pid &&
          !c.watched &&
          !c.text.includes("Deity Transformation") &&
          !c.text.includes("Wandering"),
      ) ??
      [...onesData].reverse().find((c) => c.pid !== killerPick.pid && !c.watched)!;
    const strongPid = killerPick.pid;
    const weakPid = victimPick.pid;
    expect(strongPid).not.toEqual(weakPid);
    await popover.getByTestId(`btn-ones-watch-${weakPid}`).click();
    await expect(popover.getByTestId(`btn-ones-watch-${weakPid}`)).not.toHaveText("Watch", { timeout: 10_000 });

    await page.getByTestId("watchlist-tab-arcs").click();
    await expect(page.getByTestId("observer-headline-dramas")).toBeVisible({ timeout: 15_000 });
    const headlineCount = await page.locator('[data-testid^="headline-drama-row-"]').count();
    expect(headlineCount).toBeGreaterThanOrEqual(3);
    expect(headlineCount).toBeLessThanOrEqual(5);
    await expectClear(
      page,
      ["top-hud-bar", "observer-watchlist-popover", "observer-spotlight-strip", "map-bottom-bar", "observer-world-pulse-dock"],
      `Y200 headline dramas clearance (${tag})`,
    );
    await parkPointer(page);
    await shot(page, `t080_headline_dramas_${tag}.png`);
    await page.getByTestId("btn-observer-watchlist").click();

    // Trigger a real lethal duel via God Mode between the watched Qi-Refining cultivator and the watched prodigy,
    // then step +1 season so Rust `auto_refill_fallen_watched_tick` emits a live `ObserverWatchlistRefillDto` card.
    expect(weakPid.length).toBeGreaterThan(1);
    expect(strongPid.length).toBeGreaterThan(1);
    await page.keyboard.press("g");
    const drawer = page.getByTestId("overlay-god_mode");
    await expect(drawer).toBeVisible({ timeout: 15_000 });
    await page.getByTestId("btn-god-sandbox-toggle").click();
    await page.getByTestId("btn-god-sandbox-confirm").click();
    await expect(page.getByTestId("god-sandbox-required-notice")).toHaveCount(0, { timeout: 15_000 });
    await page.getByTestId("god-tab-fate").click();
    await page.getByTestId("god-op-force_duel").click();
    await drawer.locator("#god-target-input").fill(weakPid);
    await drawer.locator("#god-secondary-input").fill(strongPid);
    const flagToggle = page.getByTestId("god-op-flag-row-force_duel").locator("button, input").first();
    await flagToggle.click();
    await expect(page.getByTestId("btn-god-invoke-decree")).toBeEnabled({ timeout: 5_000 });
    await page.getByTestId("btn-god-invoke-decree").click();
    const confirmCommit = page.getByTestId("btn-god-confirm-commit");
    if (await confirmCommit.isVisible().catch(() => false)) {
      await confirmCommit.click();
    }
    await expect(page.getByTestId("god-busy-spinner")).toHaveCount(0, { timeout: 20_000 });
    await page.keyboard.press("g");
    await expect(drawer).toHaveCount(0, { timeout: 10_000 });

    // Step +1 observer season to run `auto_refill_fallen_watched_tick`.
    const beforeStepText = await page.getByTestId("top-hud-bar").textContent();
    await page.getByRole("button", { name: "Step +1 Season" }).click();
    await expect
      .poll(
        async () =>
          (await page.getByTestId("top-hud-bar").textContent()) !== beforeStepText ||
          (await page.getByTestId("season-pause-dismiss").isVisible().catch(() => false)),
        { timeout: 20_000 },
      )
      .toBe(true);
    const pauseDismiss = page.getByTestId("season-pause-dismiss");
    if (await pauseDismiss.isVisible().catch(() => false)) {
      await pauseDismiss.click();
    }

    await page.getByTestId("btn-observer-watchlist").click();
    await expect(popover).toBeVisible();
    const refillPanel = page.getByTestId("observer-watchlist-refill-panel");
    await expect(refillPanel).toBeVisible({ timeout: 20_000 });
    const refillCandidates = page.locator('[data-testid^="watchlist-refill-candidate-"]');
    await expect(refillCandidates.first()).toBeVisible({ timeout: 15_000 });
    expect(await refillCandidates.count()).toBeGreaterThanOrEqual(1);
    await expect(page.locator('[data-testid^="btn-refill-watch-"]').first()).toBeVisible();
    await expectClear(
      page,
      ["top-hud-bar", "observer-watchlist-popover", "observer-spotlight-strip", "map-bottom-bar", "observer-world-pulse-dock"],
      `Y200 watchlist refill clearance (${tag})`,
    );
    await parkPointer(page);
    await waitPainted(page, 2);
    // Ensure parked pointer does not trigger any hover tooltip card over World Pulse.
    await expect
      .poll(
        async () =>
          page.evaluate(() => {
            const dock = document.querySelector('[data-testid="observer-world-pulse-dock"]')?.getBoundingClientRect();
            if (!dock) return false;
            const tips = Array.from(document.querySelectorAll('[role="tooltip"], [data-testid^="tooltip-card"]'));
            return tips.some((el) => {
              const r = el.getBoundingClientRect();
              return r.width > 1 && r.height > 1 && Math.min(r.right, dock.right) - Math.max(r.left, dock.left) > 1 && Math.min(r.bottom, dock.bottom) - Math.max(r.top, dock.top) > 1;
            });
          }),
        { message: `Tooltip must not overlap World Pulse (${tag})`, timeout: 5_000 },
      )
      .toBe(false);
    await shot(page, `t080_watchlist_refill_${tag}.png`);

    expect(consoleErrors).toEqual([]);
    expect(pageErrors).toEqual([]);
  });
}
