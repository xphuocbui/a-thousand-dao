/**
 * T-114 browser proof: the applied UI scale follows the viewport (1280x720 ceiling, growth above 1080p), saved
 * preferences survive the ceiling, and the HUD, Settings and Self-Made builder show no clipped or micro-font control.
 */
import { expect, test, type Page } from "@playwright/test";
import { auditLayout } from "./helpers/l6_matrix_helpers.js";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const STORAGE_KEY = "ttd:settings:v1";
const CASES = [
  { tag: "720p min", width: 1280, height: 720, saved: 75, applied: "0.75" },
  { tag: "720p", width: 1280, height: 720, saved: 150, applied: "1" },
  { tag: "1080p", width: 1920, height: 1080, saved: 100, applied: "1" },
  { tag: "1080p max", width: 1920, height: 1080, saved: 150, applied: "1.5" },
  { tag: "1440p", width: 2560, height: 1440, saved: 100, applied: "1.3333" },
  { tag: "1440p max", width: 2560, height: 1440, saved: 150, applied: "2" },
] as const;

const harnessHtml = (mount: string): string => `<!doctype html><html lang="en" data-theme="rosewood"><body><div id="root"></div>
<script type="module">
import RefreshRuntime from "/@react-refresh";
RefreshRuntime.injectIntoGlobalHook(window);
window.$RefreshReg$ = () => {}; window.$RefreshSig$ = () => (t) => t; window.__vite_plugin_react_preamble_installed__ = true;
await import("/src/ui/settings/settings_helpers.ts");
${mount}
</script></body></html>`;
const SETTINGS_HTML = harnessHtml(`(await import("/tests/helpers/ui_scale_harness.tsx")).mountHarness();`);
const HUD_HTML = harnessHtml(`(await import("/tests/helpers/hud_harness.tsx")).mountHudHarness();`);

const errors: string[] = [];
test.beforeEach(({ page }) => {
  errors.length = 0;
  page.setDefaultTimeout(10_000);
  page.on("pageerror", (e) => errors.push(e.message));
});
test.afterEach(() => { expect(errors).toEqual([]); });

const appliedScale = (page: Page): Promise<string> =>
  page.evaluate(() => getComputedStyle(document.documentElement).getPropertyValue("--ttd-ui-scale").trim());

const savedScale = (page: Page): Promise<unknown> =>
  page.evaluate((k) => (JSON.parse(localStorage.getItem(k) ?? "{}") as Record<string, unknown>)["ui_scale"], STORAGE_KEY);

async function open(page: Page, html: string, size: { width: number; height: number }, uiScale: number, query = ""): Promise<void> {
  await page.setViewportSize({ width: size.width, height: size.height });
  await page.addInitScript(([k, s]) => {
    if (localStorage.getItem(k as string) === null) localStorage.setItem(k as string, JSON.stringify({ ui_scale: s }));
  }, [STORAGE_KEY, uiScale]);
  await page.route("**/__t114*", (route) => route.fulfill({ contentType: "text/html", body: html }));
  await page.goto(`/__t114${query}`);
  await expect(page.getByTestId(html === HUD_HTML ? "turn-controls" : "settings-modal")).toBeVisible({ timeout: 45_000 });
  await waitForRenderSettle(page);
}

/** Text under 11px (10px, the token floor, below 100 %), and any control whose box is shorter or narrower than the text inside it. */
function readabilityIssues(page: Page, scopeTestId: string, uiScale = 100): Promise<string[]> {
  return page.getByTestId(scopeTestId).evaluate((scope, minFontPx) => {
    const issues: string[] = [];
    const label = (el: Element): string => `${el.tagName} ${(el as HTMLElement).dataset["testid"] ?? ""} "${(el.textContent ?? "").trim().slice(0, 24)}"`;
    for (const el of scope.querySelectorAll<HTMLElement>("*")) {
      if (el.getClientRects().length === 0) continue;
      const cs = getComputedStyle(el);
      const ownText = [...el.childNodes].some((n) => n.nodeType === Node.TEXT_NODE && (n.textContent ?? "").trim().length > 0);
      const px = Number.parseFloat(cs.fontSize);
      if (ownText && el.tagName !== "OPTION" && px < minFontPx) issues.push(`micro-font ${px}px: ${label(el)}`);
      if (el.matches("select, input:not([type=range]):not([type=search])") && el.clientHeight < px * 1.4) {
        issues.push(`clipped height ${el.clientHeight}px for ${px}px text: ${label(el)}`);
      }
      if (el.matches("button") && (el.scrollHeight > el.clientHeight + 1 || el.scrollWidth > el.clientWidth + 1)) {
        issues.push(`clipped button: ${label(el)}`);
      }
    }
    return issues;
  }, uiScale < 100 ? 9.95 : 10.95);
}

async function expectClean(page: Page, scopeTestId: string, uiScale = 100): Promise<void> {
  expect(await readabilityIssues(page, scopeTestId, uiScale)).toEqual([]);
  const layout = await auditLayout(page, [`[data-testid="${scopeTestId}"]`]);
  expect(layout.filter((i) => i.kind !== "tiny_font").map((i) => i.detail)).toEqual([]);
  const box = await page.getByTestId(scopeTestId).evaluate((el) => {
    const r = el.getBoundingClientRect();
    return { inside: r.left >= 0 && r.top >= 0 && r.right <= innerWidth && r.bottom <= innerHeight, r };
  });
  expect(box.inside, JSON.stringify(box.r)).toBe(true);
}

for (const c of CASES) {
  test(`${c.tag} @ ${c.saved}%: Settings and the Self-Made builder scale to ${c.applied} without clipping`, async ({ page }) => {
    await open(page, SETTINGS_HTML, c, c.saved);
    expect(await appliedScale(page)).toBe(c.applied);
    await expect(page.getByTestId("settings-ui-scale-cap")).toHaveCount(c.tag === "720p" ? 1 : 0);
    if (c.tag === "720p") {
      const cap = await page.getByTestId("settings-ui-scale-cap").boundingBox();
      const slider = await page.getByTestId("slider-ui-scale").boundingBox();
      const gap = (slider?.y ?? 0) - ((cap?.y ?? 0) + (cap?.height ?? 0));
      expect(gap >= 0 && gap < 40, `the cap note must sit directly above the UI scale row, gap=${gap}px`).toBe(true);
    }
    await expectClean(page, "settings-modal", c.saved);
    await page.getByTestId("btn-close-settings").click();
    await expect(page.getByTestId("settings-modal")).toHaveCount(0);
    expect(await savedScale(page), "the ceiling must never rewrite the saved preference").toBe(c.saved);
    expect(await readabilityIssues(page, "custom-birth-builder", c.saved)).toEqual([]);
  });

  test(`${c.tag} @ ${c.saved}%: HUD chrome stays inside the viewport`, async ({ page }) => {
    await open(page, HUD_HTML, c, c.saved);
    expect(await appliedScale(page)).toBe(c.applied);
    for (const id of ["top-hud-bar", "map-bottom-bar", "turn-controls"]) {
      const r = await page.getByTestId(id).evaluate((el) => el.getBoundingClientRect().toJSON() as DOMRect);
      expect(r.left >= -1 && r.top >= -1 && r.right <= c.width + 1 && r.bottom <= c.height + 1, `${id} ${JSON.stringify(r)}`).toBe(true);
    }
  });
}

test("a live resize rescales at once and the saved preference returns with the room", async ({ page }) => {
  await open(page, SETTINGS_HTML, { width: 1920, height: 1080 }, 125);
  expect(await appliedScale(page)).toBe("1.25");
  await page.setViewportSize({ width: 1280, height: 720 });
  await expect.poll(() => appliedScale(page)).toBe("1");
  await expect(page.getByTestId("settings-ui-scale-cap")).toContainText("100%");
  await page.setViewportSize({ width: 2560, height: 1440 });
  await expect.poll(() => appliedScale(page)).toBe("1.6667");
  await expect(page.getByTestId("settings-ui-scale-cap")).toHaveCount(0);
  expect(await savedScale(page)).toBe(125);
});

test("Vietnamese Settings and the alert filter stay clean at 720p", async ({ page }) => {
  await open(page, SETTINGS_HTML, { width: 1280, height: 720 }, 100, "?locale=vi");
  await expect(page.getByTestId("btn-settings-back")).toHaveText("Quay lại");
  await expectClean(page, "settings-modal");
  await page.locator("#settings-filter-input").fill("cảnh báo");
  await expect(page.getByTestId("settings-section-gameplay")).toHaveCount(0);
  await expect(page.getByTestId("settings-alert-mutes")).toBeVisible();
  await expectClean(page, "settings-modal");
});
