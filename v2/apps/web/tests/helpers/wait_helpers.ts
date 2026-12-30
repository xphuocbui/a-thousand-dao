import { expect, type Page } from "@playwright/test";

/**
 * Waits for web fonts and a deterministic number of browser animation frames so layout,
 * canvas compositing, and React commits settle without arbitrary wall-clock sleeps.
 */
export async function waitForRenderSettle(page: Page, frames = 2): Promise<void> {
  await page.evaluate(async (count) => {
    await document.fonts.ready;
    if (document.visibilityState === "hidden") return;
    for (let i = 0; i < count; i += 1) {
      await new Promise<void>((resolve) => requestAnimationFrame(() => resolve()));
    }
  }, frames);
}

/**
 * Waits until the shell root reflects the requested locale and finishes painting.
 */
export async function waitForLocaleApplied(page: Page, locale: string): Promise<void> {
  await expect(page.locator("main.ttd-shell")).toHaveAttribute("data-locale", locale, {
    timeout: 15_000,
  });
  await waitForRenderSettle(page);
}
