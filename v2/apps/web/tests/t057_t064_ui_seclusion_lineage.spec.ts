/**
 * T-057 / T-064 browser proof at 720p and 1080p: Season Focus travel staging and clearing, the six wake
 * keys in the modal and Settings, Provinces travel, relationship cards, and lineage pan/zoom/navigation.
 */
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Locator, type Page } from "@playwright/test";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

test.setTimeout(240_000);
test.use({ actionTimeout: 30_000 });

const EVIDENCE = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../../production/qa/evidence/v2");
const SIZES = [{ width: 1280, height: 720 }, { width: 1920, height: 1080 }] as const;
const HARNESS_HTML = `<!doctype html><html lang="en" data-theme="rosewood"><body><div id="root"></div>
<script type="module">
import RefreshRuntime from "/@react-refresh";
RefreshRuntime.injectIntoGlobalHook(window);
window.$RefreshReg$ = () => {}; window.$RefreshSig$ = () => (t) => t; window.__vite_plugin_react_preamble_installed__ = true;
(await import("/tests/helpers/ties_lineage_harness.tsx")).mountHarness();
</script></body></html>`;

/** Vite's hot-reload socket is refused on route-fulfilled harness pages; no shipped page opens it. */
const DEV_SERVER_NOISE = /^WebSocket connection to 'ws:\/\/127\.0\.0\.1:\d+\/\?token=|^\[vite\] failed to connect|^Failed to send error to Vite server/;
let problems: string[] = [];
test.beforeEach(({ page }) => {
  problems = [];
  page.on("console", (msg) => { if (msg.type() === "error" && !DEV_SERVER_NOISE.test(msg.text())) problems.push(msg.text()); });
  page.on("pageerror", (err) => problems.push(String(err)));
  page.on("response", (res) => { if (res.status() === 404) problems.push(`404 ${res.url()}`); });
});
test.afterEach(() => expect(problems, "console errors").toEqual([]));

async function shoot(page: Page, name: string, ready: Locator): Promise<void> {
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await expect(ready).toBeVisible();
    await waitForRenderSettle(page);
    await ready.scrollIntoViewIfNeeded();
    await page.screenshot({ path: path.join(EVIDENCE, `${name}_${size.height}p.png`) });
  }
}
async function expectInside(page: Page, inner: Locator, outer: Locator | null = null): Promise<void> {
  const box = (await inner.boundingBox())!;
  const frame = outer === null ? { x: 0, y: 0, ...page.viewportSize()! } : (await outer.boundingBox())!;
  expect(box.x).toBeGreaterThanOrEqual(frame.x - 1);
  expect(box.y).toBeGreaterThanOrEqual(frame.y - 1);
  expect(box.x + box.width).toBeLessThanOrEqual(frame.x + frame.width + 1);
  expect(box.y + box.height).toBeLessThanOrEqual(frame.y + frame.height + 1);
}

/** Every card of the tree lies wholly inside the clipped lineage viewport. */
async function expectNoClippedCards(page: Page): Promise<void> {
  const clipped = await page.getByTestId("lineage-viewport").evaluate((vp) => {
    const f = vp.getBoundingClientRect();
    return [...vp.querySelectorAll('[data-testid^="lineage-node-"], [data-testid^="lineage-overflow-"]')].filter((el) => {
      const r = el.getBoundingClientRect();
      return r.left < f.left - 1 || r.top < f.top - 1 || r.right > f.right + 1 || r.bottom > f.bottom + 1;
    }).map((el) => el.getAttribute("data-testid"));
  });
  expect(clipped).toEqual([]);
}

async function boot(page: Page): Promise<void> {
  await page.setViewportSize(SIZES[0]);
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  await expect(page.getByTestId("btn-import-y200")).toBeEnabled({ timeout: 90_000 }); // indexing the game data outlasts a click's patience on a busy machine
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 120_000 });
  for (const id of ["btn-title-close", "onboarding-hint-dismiss"]) {
    const btn = page.getByTestId(id);
    if (await btn.isVisible().catch(() => false)) await btn.click();
  }
}
const navigate = (page: Page, kind: string, subject = ""): Promise<void> =>
  page.evaluate(([k, s]) => { window.dispatchEvent(new CustomEvent("ttd:navigate-window", { detail: { kind: k, subject: s }, cancelable: true })); }, [kind, subject]);

test("live: travel is staged from Provinces, cleared without leftovers, and the wake keys agree everywhere", async ({ page }) => {
  await boot(page);
  const modal = page.getByTestId("overlay-focus_comparison");
  const endTurn = page.getByTestId("btn-next-season");
  const travelCard = modal.getByTestId("focus-card-travel");

  // Travel from the Provinces window opens the planner; nothing is spent.
  await navigate(page, "provinces");
  await page.getByTestId("province-tab-places").click();
  const travelButtons = page.locator('[data-testid^="btn-province-travel-"]:not([disabled])');
  await expect(travelButtons.first()).toBeVisible();
  await expect(page.locator('[data-testid^="province-place-eta-"]').first()).toHaveText(/~\d+/);
  await shoot(page, "t057_province_places", travelButtons.first());
  await travelButtons.first().click();
  await expect(travelCard).toHaveAttribute("data-selected", "true");
  await modal.getByTestId("btn-focus-route-safest").click();
  await expect(modal.getByTestId("toggle-talisman-suc_dia")).toBeDisabled(); // the y200 player carries none
  await expect(modal.getByTestId("focus-chip-risk-travel")).toHaveText(/%/);
  await expectInside(page, modal.getByTestId("focus-travel-controls"), modal.getByRole("radiogroup"));
  await shoot(page, "t057_focus_travel", modal.getByTestId("focus-travel-talismans"));
  await modal.getByTestId("btn-focus-confirm").click();
  await expect(modal).toHaveCount(0);
  await expect(endTurn).toContainText("Travel →");

  // Reopening keeps the staged posture; clearing drops destination and posture from the turn bar too.
  await page.getByTestId("btn-open-focus-comparison").click();
  await expect(modal.getByTestId("btn-focus-route-safest")).toHaveAttribute("aria-pressed", "true");
  await modal.getByTestId("btn-focus-clear-destination").click();
  await expect(endTurn).toContainText("Cultivate");
  await expect(modal.getByTestId("btn-focus-select-travel")).toBeDisabled();
  await expect(modal.getByTestId("focus-travel-controls")).toHaveCount(0);
  await modal.getByTestId("btn-focus-cancel").click();
  await page.getByTestId("btn-open-focus-comparison").click();
  await expect(modal.getByTestId("btn-focus-select-travel")).toBeDisabled();
  await modal.getByTestId("btn-focus-cancel").click();
  await travelButtons.first().click();
  await expect(modal.getByTestId("btn-focus-route-fastest")).toHaveAttribute("aria-pressed", "true");

  // Closed door: projection follows the season stepper; the save's keys are shown and staged.
  await modal.getByTestId("btn-focus-select-closed_door").click();
  await expect(modal.getByTestId("focus-seclusion-projection")).toBeVisible();
  const before = await modal.getByTestId("focus-projection-closed").innerText();
  await modal.getByTestId("btn-retreat-plus").click();
  expect(await modal.getByTestId("focus-projection-closed").innerText()).not.toBe(before);
  const herb = modal.getByTestId("focus-wake-pref-ripe_herb");
  const herbOn = (await herb.getAttribute("aria-pressed")) === "true";
  const storedWake = (): Promise<string | null> => page.evaluate(() => window.localStorage.getItem("ttd2_retreat_wake_prefs_6k_v1"));
  const storedBefore = await storedWake();
  await herb.click();
  await expect(herb).toHaveAttribute("aria-pressed", String(!herbOn));
  expect(await storedWake()).toBe(storedBefore); // nothing is kept until the focus is confirmed
  await modal.getByTestId("focus-retreat-controls").scrollIntoViewIfNeeded();
  await shoot(page, "t057_focus_retreat", modal.getByTestId("focus-retreat-controls"));
  await expectInside(page, modal.getByTestId("btn-focus-confirm"));
  await modal.getByTestId("btn-focus-confirm").click();
  await expect(endTurn).toContainText(/closed|retreat|seclu/i);

  await page.evaluate(() => window.dispatchEvent(new CustomEvent("ttd:open-settings")));
  const herbSwitch = page.getByTestId("toggle-wake-pref-ripe_herb");
  await expect(herbSwitch).toHaveAttribute("aria-checked", String(!herbOn));
  await herbSwitch.scrollIntoViewIfNeeded();
  const master = page.getByTestId("toggle-retreat-wake-event");
  await master.click();
  await expect(page.locator('[data-testid^="toggle-wake-pref-"][aria-checked="true"]')).toHaveCount(0);
  await page.getByTestId("toggle-wake-pref-heart_demon").click();
  await expect(master).toHaveAttribute("aria-checked", "true");
  await shoot(page, "t057_settings_retreat", herbSwitch);

  // Filtering the section away and back keeps unapplied edits; reopening Settings drops them.
  const switches = (): Promise<string[]> => page.locator('[data-testid^="toggle-wake-pref-"], [data-testid="toggle-retreat-wake-event"]')
    .evaluateAll((els) => els.map((el) => `${el.getAttribute("data-testid")}=${el.getAttribute("aria-checked")}`));
  const settings = page.getByTestId("settings-modal");
  const filter = settings.locator('input[type="text"], input[type="search"], input:not([type])').first();
  for (const edit of ["toggle-wake-pref-heart_demon", "toggle-wake-pref-watched_auction"]) {
    await page.getByTestId(edit).click();
    const edited = await switches();
    await filter.fill("audio");
    await expect(master).toHaveCount(0);
    await filter.fill("");
    await expect(master).toBeVisible();
    await waitForRenderSettle(page);
    expect(await switches()).toEqual(edited);
  }
  await page.evaluate(() => window.dispatchEvent(new CustomEvent("ttd:close-settings")));
  await expect(settings).toHaveCount(0);
  await page.evaluate(() => window.dispatchEvent(new CustomEvent("ttd:open-settings")));
  await expect(herbSwitch).toHaveAttribute("aria-checked", String(!herbOn));
  await expect(master).toHaveAttribute("aria-checked", "true");
  await expect(page.getByTestId("toggle-wake-pref-quest_deadline")).toHaveAttribute("aria-checked", "true");
});

test("live: relationships and lineage of a real master show the dead, the ties and the whole tree", async ({ page }) => {
  await boot(page);
  await navigate(page, "relationships", "p71");
  const dead = page.locator('[data-testid^="tie-card-"][data-alive="false"]').first();
  await expect(dead).toBeVisible();
  await expect(dead.locator('[data-testid^="tie-deceased-"]')).toBeVisible();
  await expect(page.locator('[data-testid^="tie-card-"][data-tie-kind="disciple"]').first()).toBeVisible();
  await dead.scrollIntoViewIfNeeded();
  await shoot(page, "t064_relationships", dead);

  await navigate(page, "character", "p71");
  await page.getByTestId("character-tab-biography").click();
  const viewport = page.getByTestId("lineage-viewport");
  await viewport.scrollIntoViewIfNeeded();
  await expect(page.getByTestId("lineage-node-p71")).toBeVisible();
  await page.getByTestId("lineage-fit").click();
  await waitForRenderSettle(page);
  await expectNoClippedCards(page);
  await shoot(page, "t064_lineage_live", viewport);
});

test("harness: every tie kind, inline confirms, and lineage wheel, drag, keyboard and refresh behaviour", async ({ page }) => {
  await page.setViewportSize(SIZES[0]);
  await page.route("**/__ties_harness", (route) => route.fulfill({ contentType: "text/html", body: HARNESS_HTML }));
  await page.goto("/__ties_harness");
  const viewport = page.getByTestId("lineage-viewport");
  await expect(viewport).toBeVisible({ timeout: 45_000 });
  const log = (): Promise<string[]> => page.evaluate(() => [...(Reflect.get(window, "__log") as string[])]);
  const zoom = async (): Promise<number> => Number.parseInt(await page.getByTestId("lineage-zoom-value").innerText(), 10);
  const stage = (): Promise<string> => page.getByTestId("lineage-stage").evaluate((el) => (el as HTMLElement).style.transform);
  const centre = async (id: string): Promise<{ x: number; y: number }> => {
    const b = (await page.getByTestId(`lineage-node-${id}`).boundingBox())!;
    return { x: b.x + b.width / 2, y: b.y + b.height / 2 };
  };
  const settle = (): Promise<void> => waitForRenderSettle(page);
  const closeTips = (): Promise<void> => page.evaluate(() => (Reflect.get(window, "__closeTips") as () => void)());

  // The opening view never cuts a card off: people who do not fit wait behind "+N more".
  await settle();
  await expectNoClippedCards(page);
  await shoot(page, "t064_lineage_tree", viewport);
  await page.setViewportSize(SIZES[0]);
  await page.getByTestId("lineage-fit").click();
  await settle();
  await expectNoClippedCards(page);

  // Ctrl+wheel zooms about the cursor; a plain wheel scrolls the page past the tree.
  const at = await centre("me");
  const z0 = await zoom();
  await page.mouse.move(at.x, at.y);
  await page.keyboard.down("Control");
  for (let i = 0; i < 4; i += 1) await page.mouse.wheel(0, -120);
  await page.keyboard.up("Control");
  await expect.poll(zoom).toBeGreaterThan(z0);
  const after = await centre("me");
  expect(Math.hypot(after.x - at.x, after.y - at.y)).toBeLessThan(6);
  const zoomed = await zoom();
  await page.mouse.wheel(0, 200);
  await expect.poll(() => page.getByTestId("page-scroll").evaluate((el) => el.scrollTop)).toBeGreaterThan(50);
  expect(await zoom()).toBe(zoomed);
  await page.getByTestId("page-scroll").evaluate((el) => { el.scrollTop = 0; });

  // Dragging from a card pans and does not open it; a plain click does. A data refresh keeps the view.
  await page.getByTestId("lineage-center").click();
  await settle();
  const from = await centre("me");
  await page.mouse.move(from.x, from.y);
  await page.mouse.down();
  await page.mouse.move(from.x - 70, from.y + 12, { steps: 6 });
  await page.mouse.up();
  const moved = await centre("me");
  expect(Math.abs(moved.x - from.x)).toBeGreaterThan(30);
  expect(await log()).toEqual([]);
  const panned = await stage();
  await page.evaluate(() => (Reflect.get(window, "__refresh") as () => void)());
  await settle();
  expect(await stage()).toBe(panned);
  await page.getByTestId("lineage-node-me").click();
  expect(await log()).toEqual(["open:me"]);

  // Losing pointer capture ends the drag, and a drag that never clicks leaves the next key press working.
  await page.getByTestId("lineage-center").click();
  await settle();
  const grab = await centre("me");
  await page.mouse.move(grab.x, grab.y);
  await page.mouse.down();
  await page.mouse.move(grab.x - 40, grab.y, { steps: 4 });
  await viewport.evaluate((el) => el.releasePointerCapture(1));
  await page.mouse.move(grab.x - 44, grab.y);
  const lost = await stage();
  await page.mouse.move(grab.x - 120, grab.y + 20, { steps: 4 });
  expect(await stage()).toBe(lost);
  await page.mouse.up();
  await viewport.evaluate((el) => {
    const fire = (type: string, x: number): boolean => el.dispatchEvent(new PointerEvent(type, { bubbles: true, pointerId: 1, button: 0, clientX: x, clientY: 200 }));
    fire("pointerdown", 400);
    fire("pointermove", 370);
    fire("pointercancel", 370);
  });
  await settle();
  const beforeKey = await log();
  await page.getByTestId("lineage-node-me").focus();
  await page.keyboard.press("Enter");
  expect(await log()).toEqual([...beforeKey, "open:me"]);
  await closeTips();

  // Tab brings an off-screen card fully into view; 0 fits the tree again; the overflow card expands its row.
  await page.getByTestId("lineage-node-gp").focus();
  await page.keyboard.press("Tab");
  await settle();
  await expectInside(page, page.locator('[data-testid^="lineage-node-"]:focus'), viewport);
  await viewport.focus();
  await page.keyboard.press("0");
  await settle();
  await page.getByTestId("lineage-overflow-child").click();
  await expect(page.getByTestId("lineage-node-dt9")).toBeAttached();
  await expect(page.getByTestId("lineage-overflow-child")).toHaveCount(0);

  // Cards: kinds and the dead are marked; Gift and Spar ask first and Escape backs out.
  for (const [id, kind] of [["t1", "dao_lu"], ["t2", "master"], ["t3", "disciple"], ["t4", "sworn"], ["t5", "kin"], ["t6", "feud"]] as const) {
    await expect(page.getByTestId(`tie-card-${id}`)).toHaveAttribute("data-tie-kind", kind);
  }
  await expect(page.getByTestId("tie-deceased-t2")).toBeVisible();
  await expect(page.getByTestId("btn-tie-gift-n2")).toBeDisabled();
  const beforeCards = await log();
  await page.getByTestId("btn-tie-spar-n4").click();
  await page.getByTestId("btn-tie-confirm-ok-n4").click();
  expect(await log()).toEqual([...beforeCards, "verb:spar:n4"]);
  await page.getByTestId("btn-tie-gift-n1").click();
  await page.getByTestId("tie-grid").evaluate((el) => el.scrollIntoView({ block: "start" }));
  await page.mouse.move(2, 2);
  await closeTips();
  await shoot(page, "t064_tie_cards", page.getByTestId("tie-confirm-n1"));
});

test("harness: Escape backs out of Gift and Spar through the shared stack, tooltip first, and restores focus", async ({ page }) => {
  await page.setViewportSize(SIZES[1]);
  await page.route("**/__ties_harness", (route) => route.fulfill({ contentType: "text/html", body: HARNESS_HTML }));
  await page.goto("/__ties_harness");
  const gift = page.getByTestId("btn-tie-gift-n1");
  const confirm = page.getByTestId("tie-confirm-n1");
  const tooltip = page.getByTestId("tooltip-card-0");
  const closeTips = (): Promise<void> => page.evaluate(() => (Reflect.get(window, "__closeTips") as () => void)());
  const hasEscLayer = (): Promise<boolean> => page.evaluate(() => (Reflect.get(window, "__hasEscLayer") as () => boolean)());
  await expect(gift).toBeVisible({ timeout: 45_000 });

  // Focus outside the bar: Escape still cancels the prompt instead of closing the window behind it.
  await gift.click();
  await expect(page.getByTestId("btn-tie-confirm-cancel-n1")).toBeFocused();
  expect(await hasEscLayer()).toBe(true);
  await page.mouse.move(2, 2);
  await page.getByTestId("tie-card-t1").focus();
  await closeTips();
  await page.keyboard.press("Escape");
  await expect(confirm).toHaveCount(0);
  expect(await hasEscLayer()).toBe(false);
  await expect(gift).toBeFocused();

  // An open tooltip takes the first Escape, the prompt the second.
  await gift.click();
  await expect(confirm).toBeVisible();
  await page.getByTestId("tie-card-t1").hover({ position: { x: 200, y: 8 } });
  await expect(tooltip).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(tooltip).toHaveCount(0);
  await expect(confirm).toHaveCount(1);
  await page.keyboard.press("Escape");
  await expect(confirm).toHaveCount(0);
  await expect(gift).toBeFocused();

  // Spar returns to Spar; another verb closes the prompt without pulling focus back to its opener.
  await page.getByTestId("btn-tie-spar-n1").click();
  await page.getByTestId("btn-tie-confirm-cancel-n1").click();
  await expect(page.getByTestId("btn-tie-spar-n1")).toBeFocused();
  await gift.click();
  await page.getByTestId("btn-tie-talk-n1").click();
  await expect(confirm).toHaveCount(0);
  await expect(gift).not.toBeFocused();
  expect(await page.evaluate(() => Reflect.get(window, "__log") as string[])).toEqual(["verb:talk:n1"]);
});
