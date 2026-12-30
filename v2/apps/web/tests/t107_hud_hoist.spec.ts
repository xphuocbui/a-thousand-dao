/**
 * T-107 browser proof for the campaign HUD: the top bar and alerts stay live over full screens, the
 * right rail fits short viewports, and the portrait, toasts, and Vietnamese map bar never collide.
 */
import { expect, test, type Page } from "@playwright/test";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const HARNESS_HTML = `<!doctype html><html lang="en" data-theme="rosewood"><body><div id="root"></div>
<script type="module">
import RefreshRuntime from "/@react-refresh";
RefreshRuntime.injectIntoGlobalHook(window);
window.$RefreshReg$ = () => {}; window.$RefreshSig$ = () => (t) => t; window.__vite_plugin_react_preamble_installed__ = true;
(await import("/tests/helpers/hud_harness.tsx")).mountHudHarness();
</script></body></html>`;

interface Rect { readonly left: number; readonly top: number; readonly right: number; readonly bottom: number }

const log = (page: Page): Promise<string[]> => page.evaluate(() => Reflect.get(window, "__log") as string[]);
const call = (page: Page, fn: "patch" | "dispatchFullScreen", arg: unknown): Promise<void> =>
  page.evaluate(([f, a]) => { (Reflect.get(window, "__hud") as Record<string, (x: unknown) => void>)[f as string]!(a); }, [fn, arg]);
const rect = (page: Page, testId: string): Promise<Rect> =>
  page.getByTestId(testId).evaluate((el) => { const r = el.getBoundingClientRect(); return { left: r.left, top: r.top, right: r.right, bottom: r.bottom }; });
const overlaps = (a: Rect, b: Rect): boolean => a.left < b.right - 0.5 && b.left < a.right - 0.5 && a.top < b.bottom - 0.5 && b.top < a.bottom - 0.5;
const alert = (id: string, severity: "blocking" | "warning" | "opportunity") => ({ id, severity, iconKey: "dao_do", title: `Alert ${id}` });

async function open(page: Page, width: number, height: number): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.route("**/__hud_harness", (route) => route.fulfill({ contentType: "text/html", body: HARNESS_HTML }));
  const crashed = page.waitForEvent("pageerror", { timeout: 0 }).then((err) => { throw err; });
  crashed.catch(() => {});
  await page.goto("/__hud_harness");
  await Promise.race([expect(page.getByTestId("turn-controls")).toBeVisible({ timeout: 45_000 }), crashed]);
  await page.evaluate(() => document.fonts.ready);
}

test("top bar vitals and docked alerts stay clickable over a full screen while the map layer is inert", async ({ page }) => {
  await open(page, 1280, 720);
  await call(page, "patch", { alerts: [alert("a", "opportunity"), alert("b", "opportunity")] });
  await call(page, "dispatchFullScreen", { type: "open", kind: "abode" });
  await expect(page.getByTestId("full-screen-host")).toBeVisible();
  expect(await page.getByTestId("map-bottom-bar").evaluate((el) => el.closest("[inert]") !== null)).toBe(true);
  expect(await page.getByTestId("top-hud-bar").evaluate((el) => el.closest("[inert]") !== null)).toBe(false);

  await page.getByTestId("btn-hud-rating").click({ timeout: 3_000 });
  await page.getByTestId("btn-open-game-menu").click({ timeout: 3_000 });
  await page.getByTestId("alert-btn-b").click({ timeout: 3_000 });
  expect(await log(page)).toEqual(expect.arrayContaining(["window:rankings", "menu", "alert:b"]));
  await expect(page.getByTestId("btn-toggle-outliner-bar")).toBeDisabled();
});

test("top bar goes inert under a blocking modal and under the fight screen", async ({ page }) => {
  await open(page, 1280, 720);
  const inert = (): Promise<boolean> => page.getByTestId("top-hud-bar").evaluate((el) => el.closest("[inert]") !== null);
  expect(await inert()).toBe(false);
  await call(page, "patch", { settingsOpen: true });
  await expect.poll(inert).toBe(true);
  await call(page, "patch", { settingsOpen: false });
  await expect.poll(inert).toBe(false);
  await call(page, "dispatchFullScreen", { type: "open", kind: "fight" });
  await expect(page.getByTestId("full-screen-host")).toBeVisible();
  expect(await inert()).toBe(true);
});

test("Escape closes the docked alert overflow first, then the full screen, and focus returns to the opener", async ({ page }) => {
  await open(page, 1280, 720);
  const many = Array.from({ length: 9 }, (_, i) => alert(`n${i}`, i < 1 ? "blocking" : "opportunity"));
  await call(page, "patch", { alerts: many, player: { sect_id: "s1", sect_name: "Lạc Hà Tông" } });
  await page.getByTestId("open-abode").focus();
  await page.keyboard.press("Enter");
  await expect(page.getByTestId("hud-alert-row")).toHaveAttribute("data-docked", "true");
  await page.getByTestId("alert-overflow-other").click();
  await expect(page.getByTestId("alert-overflow-popover")).toBeInViewport({ ratio: 1 });
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("alert-overflow-popover")).toHaveCount(0);
  await expect(page.getByTestId("full-screen-host")).toBeVisible();
  await page.evaluate(() => (document.activeElement as HTMLElement | null)?.blur());
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("full-screen-host")).toHaveCount(0);
  await expect(page.getByTestId("open-abode")).toBeFocused();
});

test("an alert that opened a full screen gets keyboard focus back when the row returns to the map", async ({ page }) => {
  await open(page, 1280, 720);
  await call(page, "patch", { alerts: [alert("a", "opportunity"), alert("b", "warning")] });
  await page.getByTestId("alert-btn-a").focus();
  await call(page, "dispatchFullScreen", { type: "open", kind: "abode" });
  await expect(page.getByTestId("hud-alert-row")).toHaveAttribute("data-docked", "true");
  await call(page, "dispatchFullScreen", { type: "close" });
  await expect(page.getByTestId("hud-alert-row")).toHaveAttribute("data-docked", "false");
  await expect(page.getByTestId("alert-btn-a")).toBeFocused();
});

for (const locale of ["en", "vi"] as const) {
  test(`${locale}: every top bar box fits at 1280x720 with sect contribution and folded alerts`, async ({ page }) => {
    await open(page, 1280, 720);
    await call(page, "patch", {
      locale, alerts: Array.from({ length: 6 }, (_, i) => alert(`n${i}`, "opportunity")),
      player: { sect_id: "s1", sect_name: "Lạc Hà Tông", balance_lt: 1234, level: 10, stats: [{ key: "tu_vi_req", total: 100 }, { key: "tu_vi_rate_season", total: 13.5 }, { key: "contribution", total: 480 }] },
    });
    await call(page, "dispatchFullScreen", { type: "open", kind: "abode" });
    await expect(page.getByTestId("hud-alert-row")).toHaveAttribute("data-docked", "true");
    const boxes = await page.getByTestId("top-hud-bar").evaluate((bar) =>
      Array.from(bar.querySelectorAll<HTMLElement>(".ttd-topbar-vital, .ttd-topbar-alert-slot, .ttd-music-topbar, .ttd-topbar-cartouche, .ttd-topbar-icon-btn"))
        .map((el) => ({ name: el.className, left: el.getBoundingClientRect().left, right: el.getBoundingClientRect().right, over: el.scrollWidth - el.clientWidth })),
    );
    expect(boxes.length).toBeGreaterThanOrEqual(12);
    for (let i = 0; i < boxes.length; i += 1) {
      const box = boxes[i]!;
      expect(box.over, `${box.name} spills`).toBeLessThanOrEqual(1);
      if (i > 0) expect(box.left, `${box.name} overlaps ${boxes[i - 1]!.name}`).toBeGreaterThanOrEqual(boxes[i - 1]!.right - 0.5);
    }
    expect(boxes.at(-1)!.right).toBeLessThanOrEqual(1264);
    await expect(page.getByTestId("hud-cultivation")).toContainText(locale === "vi" ? "tầng 10" : "L10");
    await expect(page.getByTestId("hud-cultivation-rate")).toHaveText(locale === "vi" ? "+13.5%/mùa" : "+13.5%/season");
  });
}

test("season deltas wait for the settled player view and ignore natural ageing", async ({ page }) => {
  await open(page, 1280, 720);
  await call(page, "patch", { summary: { season: 1 }, playerSettled: false });
  await waitForRenderSettle(page);
  await expect(page.getByTestId("hud-stones-delta")).toHaveCount(0);
  await call(page, "patch", { player: { balance_lt: 75, age: 20.25 }, playerSettled: true });
  await expect(page.getByTestId("hud-stones-delta")).toHaveText("▲ +45");
  await expect(page.getByTestId("hud-lifespan-delta")).toHaveCount(0);
  // Next season: a burnt art costs 3 real years on top of the season itself.
  await call(page, "patch", { summary: { season: 2 }, player: { age: 23.5 } });
  await expect(page.getByTestId("hud-lifespan-delta")).toHaveText("▼ −3y");
  await expect(page.getByTestId("hud-stones-delta")).toHaveCount(0);
});

for (const [width, height, folded] of [[1280, 720, true], [1600, 900, false], [1920, 1080, false]] as const) {
  test(`right rail shows First Steps and the Outliner without clipping at ${width}x${height}`, async ({ page }) => {
    await open(page, width, height);
    const plate = page.getByTestId("right-rail-plate");
    const [plateBox, outliner, dock] = [await rect(page, "right-rail-plate"), await rect(page, "outliner-panel"), await rect(page, "turn-controls")];
    expect(plateBox.bottom).toBeLessThan(dock.top);
    expect(outliner.bottom).toBeLessThanOrEqual(plateBox.bottom);
    await expect(plate).toHaveAttribute("data-steps-folded", String(folded));
    await expect(page.getByTestId("right-rail-scroll-cue")).toHaveCount(0);
    if (!folded) return;
    await page.getByTestId("btn-first-steps-fold").click();
    await expect(page.getByTestId("first-steps-item-practice")).toBeVisible();
  });
}

test("right rail scrolls a full pin list and keeps its scroll cue off the content", async ({ page }) => {
  await open(page, 1280, 720);
  await call(page, "patch", { pins: 12 });
  await expect(page.getByTestId("right-rail-scroll-cue")).toBeVisible();
  expect(overlaps(await rect(page, "right-rail-scroll-cue"), await rect(page, "right-rail-scroll"))).toBe(false);
  await page.getByTestId("right-rail-scroll").evaluate((el) => { el.scrollTop = el.scrollHeight; });
  await expect(page.getByTestId("right-rail-scroll-cue")).toHaveCount(0);
});

test("portrait card shows vitals bars and clamps a long name inside the card", async ({ page }) => {
  await open(page, 1280, 720);
  await call(page, "patch", { player: { name: "Nam Cung Uyển Nhi Thượng Quan Phi Yến" } });
  const [card, name] = [await rect(page, "player-portrait-dock"), await rect(page, "player-portrait-name")];
  expect(name.left).toBeGreaterThanOrEqual(card.left);
  expect(name.right).toBeLessThanOrEqual(card.right);
  expect(name.bottom - name.top).toBeLessThanOrEqual(36);
  expect(720 - card.bottom).toBeGreaterThanOrEqual(12);
  expect(await page.locator("[data-vital]").evaluateAll((els) => els.map((el) => `${el.getAttribute("data-vital")}:${el.getAttribute("data-pct")}`))).toEqual(["hp:80", "dan_doc:35", "tam_ma:60"]);
});

for (const [width, height] of [[1280, 720], [1920, 1080]] as const) {
  test(`toasts clear the hint, rail, turn dock, and an open window at ${width}x${height}`, async ({ page }) => {
    await open(page, width, height);
    await call(page, "patch", { hint: true, toasts: ["x", "y"].map((id) => ({ id, kind: "notice", title: `Toast ${id}`, detail: "Detail", durationMs: 60_000 })) });
    await expect(page.getByTestId("toast-item-y")).toBeVisible();
    for (const leftWindowWidthPx of [0, 580]) {
      await call(page, "patch", { leftWindowWidthPx });
      await waitForRenderSettle(page);
      const stack = await rect(page, "toast-stack");
      for (const id of ["onboarding-hint-banner", "right-rail-plate", "turn-controls", "map-bottom-bar", "player-portrait-dock"]) {
        expect(overlaps(stack, await rect(page, id)), `toast over ${id}`).toBe(false);
      }
      if (leftWindowWidthPx > 0) expect(stack.left).toBeGreaterThanOrEqual(18 + leftWindowWidthPx);
    }
  });
}

test("toast timer pauses while hovered and resumes after the pointer leaves", async ({ page }) => {
  await page.clock.install();
  await open(page, 1280, 720);
  await call(page, "patch", { toasts: [{ id: "h", kind: "notice", title: "Hover me", durationMs: 1_500 }] });
  await page.getByTestId("toast-item-h").hover();
  await page.clock.fastForward(2_500);
  await expect(page.getByTestId("toast-item-h")).toBeVisible();
  await page.mouse.move(5, 300);
  await page.clock.fastForward(2_000);
  await expect(page.getByTestId("toast-item-h")).toHaveCount(0, { timeout: 2_500 });
});

for (const [width, height] of [[1280, 720], [1500, 860], [1920, 1080]] as const) {
  test(`Vietnamese map bar with its longest labels stays between the corner docks at ${width}x${height}`, async ({ page }) => {
    await open(page, width, height);
    for (const observerMode of [false, true]) {
      await call(page, "patch", { locale: "vi", bar: { isNearZoom: true, travelerScope: "arc_leads", observerMode } });
      await waitForRenderSettle(page);
      const bar = await rect(page, "map-bottom-bar");
      expect(overlaps(bar, await rect(page, "player-portrait-dock"))).toBe(false);
      expect(overlaps(bar, await rect(page, "turn-controls"))).toBe(false);
      const spills = await page.getByTestId("map-bottom-bar").evaluate((el) => {
        const box = el.getBoundingClientRect();
        return Array.from(el.querySelectorAll("button, [data-testid^='legend-swatch']")).filter((c) => {
          const r = c.getBoundingClientRect();
          return r.left < box.left - 0.5 || r.right > box.right + 0.5;
        }).length;
      });
      expect(spills).toBe(0);
    }
  });
}
