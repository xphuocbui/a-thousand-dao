/**
 * T-112 browser proof: LIFO Escape unwind, portal/focus-trap behaviour of every window sub-modal,
 * 720p clamping, stacking order, and focus restoration across `inert` teardown.
 */
import { expect, test, type Page } from "@playwright/test";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const HARNESS_HTML = `<!doctype html><html lang="en" data-theme="rosewood"><body><div id="root"></div>
<script type="module">
import RefreshRuntime from "/@react-refresh";
RefreshRuntime.injectIntoGlobalHook(window);
window.$RefreshReg$ = () => {}; window.$RefreshSig$ = () => (t) => t; window.__vite_plugin_react_preamble_installed__ = true;
(await import("/tests/helpers/modal_harness.tsx")).mountHarness();
</script></body></html>`;

const SUB_MODALS = [
  { id: "natal", testId: "natal-decision-modal", initial: "btn-natal-modal-cancel" },
  { id: "advance", testId: "companion-advance-modal", initial: "btn-advance-modal-cancel" },
  { id: "refining", testId: "refining-r6-overlay", initial: "btn-refining-r6-back" },
  { id: "talisman", testId: "talisman-confirm-seal-modal", initial: "btn-talisman-confirm-seal-cancel" },
  { id: "keep", testId: "keep-watching-modal", initial: "btn-keep-watching-cancel" },
  { id: "sect", testId: "sect-leave-confirm-dialog", initial: "btn-sect-leave-cancel" },
] as const;

const log = (page: Page): Promise<string[]> => page.evaluate(() => Reflect.get(window, "__log") as string[]);
const call = (page: Page, fn: string, arg: unknown): Promise<void> =>
  page.evaluate(([f, a]) => { (Reflect.get(window, "__h") as Record<string, (x: unknown) => void>)[f as string]!(a); }, [fn, arg]);

test.beforeEach(async ({ page }) => {
  await page.route("**/__modal_harness", (route) => route.fulfill({ contentType: "text/html", body: HARNESS_HTML }));
  await page.goto("/__modal_harness");
  await expect(page.getByTestId("open-natal")).toBeVisible({ timeout: 45_000 });
});

for (const m of SUB_MODALS) {
  test(`${m.id}: portals, labels, clamps to 720p, traps Tab both ways, and restores its opener on Escape`, async ({ page }, info) => {
    await call(page, "dispatchWindow", { type: "push", kind: "sect", subject: "", title: "Sect" });
    await page.getByTestId(`open-${m.id}`).focus();
    await page.keyboard.press("Enter");
    const dialog = page.getByTestId(m.testId);
    await expect(dialog).toBeVisible();
    await expect(page.getByTestId(m.initial)).toBeFocused();
    await waitForRenderSettle(page);
    await page.screenshot({ path: info.outputPath(`${m.id}.png`) });

    const facts = await dialog.evaluate((el) => {
      const r = el.getBoundingClientRect();
      const label = document.getElementById(el.getAttribute("aria-labelledby") ?? "");
      const hit = document.elementFromPoint(r.left + r.width / 2, r.top + 14);
      return {
        onBody: el.parentElement?.parentElement === document.body,
        label: label?.textContent ?? "",
        fits: r.top >= 0 && r.left >= 0 && r.bottom <= innerHeight && r.right <= innerWidth,
        topmost: hit !== null && el.contains(hit),
        z: getComputedStyle(el.parentElement!).zIndex,
      };
    });
    expect(facts).toMatchObject({ onBody: true, fits: true, topmost: true, z: "72" });
    expect(facts.label.length).toBeGreaterThan(3);
    if (m.id === "refining") {
      // The harness overfills this one: the body must scroll while the frame stays clamped.
      expect(await dialog.locator(".ttd-parchment-window").evaluate((el) => el.scrollHeight > el.clientHeight)).toBe(true);
    }
    await expect(page.getByTestId(m.initial)).toBeInViewport({ ratio: 1 });

    // Every enabled control is reachable, and Tab never leaves the dialog in either direction.
    const total = await dialog.evaluate((el) => el.querySelectorAll("button:not([disabled]), input:not([disabled])").length);
    for (const key of ["Tab", "Shift+Tab"]) {
      const seen = new Set<number>();
      for (let i = 0; i <= total; i += 1) {
        await page.keyboard.press(key);
        const { inside, at } = await dialog.evaluate((el) => ({
          inside: el.contains(document.activeElement),
          at: Array.from(el.querySelectorAll("button:not([disabled]), input:not([disabled])")).indexOf(document.activeElement as HTMLElement),
        }));
        expect(inside, `${key} left ${m.testId}`).toBe(true);
        if (at >= 0) seen.add(at); // Chromium also gives an overflowing dialog body its own Tab stop.
      }
      expect(seen.size).toBe(total);
    }

    await page.keyboard.press("Escape");
    await expect(dialog).toHaveCount(0);
    await expect(page.getByTestId("window-host-drawer")).toBeVisible();
    await expect(page.getByTestId(`open-${m.id}`)).toBeFocused();
    expect(await log(page)).toEqual([`close:${m.id}`]);
  });
}

test("Escape unwinds one layer per press: sub-modal, sub-modal, window, then game menu", async ({ page }) => {
  await call(page, "dispatchWindow", { type: "push", kind: "sect", subject: "", title: "Sect" });
  await call(page, "openModal", "keep");
  await expect(page.getByTestId("keep-watching-modal")).toBeVisible();
  await call(page, "openModal", "natal");
  await expect(page.getByTestId("btn-natal-modal-cancel")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("natal-decision-modal")).toHaveCount(0);
  await expect(page.getByTestId("btn-keep-watching-cancel")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("keep-watching-modal")).toHaveCount(0);
  await expect(page.getByTestId("window-host-drawer")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0);
  await page.keyboard.press("Escape");
  expect(await log(page)).toEqual(["close:natal", "close:keep", "open:game_menu"]);
});

test("a consumed Escape is ignored, and shell hotkeys stand down under a sub-modal", async ({ page }) => {
  await page.evaluate(() => {
    const swallow = (ev: KeyboardEvent): void => { if (ev.key === "Escape") { ev.preventDefault(); window.removeEventListener("keydown", swallow, true); } };
    window.addEventListener("keydown", swallow, true);
  });
  await call(page, "openModal", "natal");
  await expect(page.getByTestId("btn-natal-modal-cancel")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("natal-decision-modal")).toBeVisible();
  await page.getByTestId("natal-decision-modal").focus();
  for (const key of ["c", "F1", "F5", "F9", "Control+s"]) await page.keyboard.press(key);
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0);
  expect(await log(page)).toEqual([]);
  await page.keyboard.press("Escape");
  expect(await log(page)).toEqual(["close:natal"]);
});

test("a shell overlay outranks a sub-modal that opens later", async ({ page }) => {
  await call(page, "openOverlay", "focus_comparison");
  const overlay = page.getByTestId("overlay-focus_comparison");
  await expect(overlay).toBeVisible();
  expect(await page.getByTestId("overlay-focus_comparison-backdrop").evaluate((el) => getComputedStyle(el).zIndex)).toBe("73");
  await call(page, "openModal", "natal");
  await expect(page.getByTestId("natal-decision-modal")).toBeVisible();
  expect(await overlay.evaluate((el) => el.contains(document.activeElement))).toBe(true);
  await page.keyboard.press("Escape");
  await expect(overlay).toHaveCount(0);
  await expect(page.getByTestId("natal-decision-modal")).toBeVisible();
  expect(await page.getByTestId("natal-decision-modal").evaluate((el) => el.contains(document.activeElement))).toBe(true);
});

test("focus returns to the opener once inert lifts after an overlay or full screen closes", async ({ page }) => {
  await page.getByTestId("open-focus").focus();
  await page.keyboard.press("Enter");
  await expect(page.getByTestId("overlay-focus_comparison")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("overlay-focus_comparison")).toHaveCount(0);
  await expect(page.getByTestId("open-focus")).toBeFocused();

  await page.getByTestId("open-full").focus();
  await page.keyboard.press("Enter");
  await expect(page.getByTestId("full-screen-host")).toBeVisible();
  await expect(page.getByTestId("open-full")).not.toBeFocused();
  await call(page, "dispatchFullScreen", { type: "close" });
  await expect(page.getByTestId("full-screen-host")).toHaveCount(0);
  await expect(page.getByTestId("open-full")).toBeFocused();
});

test("Escape closes the map context menu instead of opening the game menu", async ({ page }) => {
  await call(page, "openOverlay", "map_context");
  await expect(page.getByTestId("overlay-map_context")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("overlay-map_context")).toHaveCount(0);
  expect(await log(page)).toEqual(["open:map_context"]);
});

test("Tab stays in a locked tooltip opened over a trapped sub-modal, then Escape hands focus back", async ({ page }) => {
  await call(page, "openModal", "natal");
  await expect(page.getByTestId("btn-natal-modal-cancel")).toBeFocused();
  await call(page, "openTip", "tip");
  const card = page.getByTestId("tooltip-card-0");
  await expect(card).toBeFocused();
  for (const key of ["Tab", "Shift+Tab"]) {
    const seen = new Set<string>();
    for (let i = 0; i < 5; i += 1) {
      await page.keyboard.press(key);
      const id = await card.evaluate((el) => (el.contains(document.activeElement) ? document.activeElement?.getAttribute("data-testid") ?? "" : "OUTSIDE"));
      expect(id, `${key} press ${i + 1}`).not.toBe("OUTSIDE");
      seen.add(id);
    }
    expect([...seen].sort()).toEqual(["tooltip-close-0", "tooltip-wiki-0"]);
  }
  await page.keyboard.press("Escape");
  await expect(card).toHaveCount(0);
  await expect(page.getByTestId("btn-natal-modal-cancel")).toBeFocused();
  expect(await log(page)).toEqual([]);
  await page.keyboard.press("Escape");
  expect(await log(page)).toEqual(["close:natal"]);
});

test("a plain hover card lets clicks through; inspecting it locks, focuses, and does not resize it", async ({ page }, info) => {
  await page.getByTestId("open-natal").focus();
  await call(page, "hoverTip", null);
  const card = page.getByTestId("tooltip-card-0");
  await expect(card).toBeVisible();
  await expect(page.getByTestId("tooltip-close-0")).toHaveCount(0);
  const hitInside = (): Promise<boolean> => card.evaluate((el) => {
    const r = el.getBoundingClientRect();
    return el.contains(document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2));
  });
  expect(await hitInside()).toBe(false);
  await expect(page.getByTestId("open-natal")).toBeFocused();
  await page.screenshot({ path: info.outputPath("tooltip_unlocked.png") });
  // Layout size, not `boundingBox()`: the card is still scaling in.
  const size = (): Promise<number[]> => card.evaluate((el) => [(el as HTMLElement).offsetWidth, (el as HTMLElement).offsetHeight]);
  const before = await size();

  // One open card before and after: the count never grows, yet the inspected card must take focus.
  await call(page, "openTip", null);
  await expect(page.getByTestId("tooltip-close-0")).toBeVisible();
  await expect(card).toHaveCount(1);
  await expect(card).toBeFocused();
  expect(await hitInside()).toBe(true);
  expect(await size()).toEqual(before);
  await page.screenshot({ path: info.outputPath("tooltip_locked.png") });
  await page.keyboard.press("Escape");
  await expect(card).toHaveCount(0);
  await expect(page.getByTestId("open-natal")).toBeFocused();
});

test("reduced motion shows an empty lock ring instead of a full one", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await call(page, "configureTips", { tooltip_lock_delay: 30 });
  await call(page, "hoverTip", "tip");
  await page.getByTestId("tooltip-card-0").hover();
  const arc = page.locator(".ttd-tooltip-lock-ring-arc");
  await expect(arc).toBeVisible();
  const read = (): Promise<string[]> => arc.evaluate((el) => { const c = getComputedStyle(el); return [c.animationName, c.strokeDashoffset]; });
  expect(await read()).toEqual(["none", "37.7px"]);
  await page.emulateMedia({ reducedMotion: "no-preference" });
  expect((await read())[0]).toBe("ttd-tooltip-lock-fill");
  await page.evaluate(() => document.documentElement.setAttribute("data-reduced-motion", "true"));
  expect(await read()).toEqual(["none", "37.7px"]);
});
