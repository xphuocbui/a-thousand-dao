/**
 * T-115 browser proof: mirrored text inputs keep every keystroke and the caret under TSF composition and
 * Unikey-style `Backspace + WM_CHAR` bursts, while programmatic resets still reach a focused field.
 */
import { expect, test, type Page } from "@playwright/test";

const HARNESS_HTML = `<!doctype html><html lang="en" data-theme="rosewood"><body><div id="root"></div>
<script type="module">
import RefreshRuntime from "/@react-refresh";
RefreshRuntime.injectIntoGlobalHook(window);
window.$RefreshReg$ = () => {}; window.$RefreshSig$ = () => (t) => t; window.__vite_plugin_react_preamble_installed__ = true;
(await import("/tests/helpers/ime_input_harness.tsx")).mountHarness();
</script></body></html>`;

const caret = (page: Page, id: string): Promise<number | null> =>
  page.getByTestId(id).evaluate((el) => (el as HTMLInputElement).selectionStart);
const callHook = (page: Page, name: string, arg: string): Promise<void> =>
  page.evaluate(([n, a]) => { (Reflect.get(window, n as string) as (v: string) => void)(a as string); }, [name, arg]);

/** Unikey/EVKey never open a composition: they delete the bare letters and retype them with the diacritic. */
async function typeUnikey(page: Page, steps: readonly (readonly [erase: number, insert: string])[]): Promise<void> {
  for (const [erase, insert] of steps) {
    for (let i = 0; i < erase; i++) await page.keyboard.press("Backspace");
    await page.keyboard.insertText(insert);
  }
}
const NGUYEN = [[0, "N"], [0, "g"], [0, "u"], [0, "y"], [0, "e"], [1, "ê"], [0, "n"], [2, "ễn"]] as const;

const errors: string[] = [];
test.beforeEach(async ({ page }) => {
  errors.length = 0;
  page.on("pageerror", (e) => errors.push(e.message));
  // Vite's HMR client cannot open its websocket from the routed harness page; that is not app output.
  page.on("console", (m) => {
    if (m.type() === "error" && !m.location().url.includes("/@vite/client")) errors.push(m.text());
  });
  await page.route("**/__ime_harness", (route) => route.fulfill({ contentType: "text/html", body: HARNESS_HTML }));
  await page.goto("/__ime_harness");
  await expect(page.getByTestId("mirror")).toBeVisible({ timeout: 45_000 });
});
test.afterEach(() => { expect(errors).toEqual([]); });

test("Unikey bursts lose no keystroke, even when the parent echoes late", async ({ page }) => {
  for (const id of ["mirror", "lag"]) {
    await page.getByTestId(id).focus();
    await typeUnikey(page, NGUYEN);
    await expect(page.getByTestId(id)).toHaveValue("Nguyễn");
    await expect(page.getByTestId(`${id}-state`)).toHaveText("Nguyễn");
    // Late echoes must not have rewritten the field afterwards.
    await expect(page.getByTestId(id)).toHaveValue("Nguyễn");
  }
});

test("mid-string Vietnamese edits keep the caret in place", async ({ page }) => {
  const input = page.getByTestId("mirror");
  await input.focus();
  await page.keyboard.insertText("Lm Tiêu");
  await input.evaluate((el) => (el as HTMLInputElement).setSelectionRange(1, 1));
  await typeUnikey(page, [[0, "a"], [1, "â"]]);
  await expect(input).toHaveValue("Lâm Tiêu");
  expect(await caret(page, "mirror")).toBe(2);
});

test("TSF composition commits once and defers a reset that lands mid-composition", async ({ page }) => {
  const input = page.getByTestId("mirror");
  const cdp = await page.context().newCDPSession(page);
  const compose = (text: string): Promise<unknown> =>
    cdp.send("Input.imeSetComposition", { text, selectionStart: text.length, selectionEnd: text.length });
  await input.focus();
  for (const t of ["T", "Ti", "Tiê", "Tiếng"]) await compose(t);
  await expect(input).toHaveValue("Tiếng");
  await cdp.send("Input.insertText", { text: "Tiếng" });
  await expect(input).toHaveValue("Tiếng");
  await expect(page.getByTestId("mirror-state")).toHaveText("Tiếng");
  expect(await caret(page, "mirror")).toBe(5);

  await compose(" V");
  await callHook(page, "__setText", "reset");
  await expect(input).toHaveValue("Tiếng V"); // the live composition is left alone
  await compose(" Việt");
  await cdp.send("Input.insertText", { text: " Việt" });
  await expect(input).toHaveValue("Tiếng Việt"); // newer typing wins over the reset, with nothing dropped
  await expect(page.getByTestId("mirror-state")).toHaveText("Tiếng Việt");
});

test("programmatic resets reach a focused field, and typing resumes cleanly", async ({ page }) => {
  const input = page.getByTestId("mirror");
  await input.focus();
  await typeUnikey(page, NGUYEN);
  await page.getByTestId("mirror-clear").click();
  await expect(input).toBeFocused();
  await expect(input).toHaveValue("");
  await typeUnikey(page, NGUYEN);
  await expect(input).toHaveValue("Nguyễn");
  await callHook(page, "__setText", "Thanh Vân");
  await expect(input).toBeFocused();
  await expect(input).toHaveValue("Thanh Vân");
  // Reopening the surface shows current state, and blur clamps by code point instead of HTML maxLength.
  await page.getByTestId("mirror-toggle").click();
  await callHook(page, "__setText", "Mới");
  await page.getByTestId("mirror-toggle").click();
  await expect(input).toHaveValue("Mới");
  await input.fill("Đại Công Trình Thái Cổ");
  await input.blur();
  await expect(input).toHaveValue("Đại Công Trì");
  await expect(page.getByTestId("mirror-state")).toHaveText("Đại Công Trì");
});

test("migrated panels: watchlist Clear, forge map/NPC pick, and dispatched text", async ({ page }, info) => {
  const search = page.getByTestId("watchlist-search-input");
  await search.focus();
  await typeUnikey(page, NGUYEN);
  await expect(search).toHaveValue("Nguyễn");
  await page.getByRole("button", { name: "Clear" }).last().click();
  await expect(search).toHaveValue("");

  for (const form of ["create-cultivator", "found-sect"]) await page.getByTestId(`god-forge-${form}`).locator("summary").click();
  const place = page.getByTestId("forge-cult-place");
  await place.focus();
  await callHook(page, "__pickPlace", "l42");
  await expect(place).toHaveValue("l42");
  await page.getByTestId("god-forge-found-sect").getByRole("button", { name: "Pick" }).click();
  await expect(page.getByTestId("forge-sect-founder")).toHaveValue("p5267");
  await page.getByTestId("forge-cult-name").fill("");
  await page.getByTestId("forge-cult-name").focus();
  await typeUnikey(page, NGUYEN);
  await page.screenshot({ path: info.outputPath("t115_panels.png") });
  await page.getByTestId("btn-forge-create-cultivator").click();
  expect(await page.evaluate(() => Reflect.get(window, "__op") as unknown)).toMatchObject({ targetId: "l42", text: "Nguyễn" });
});
