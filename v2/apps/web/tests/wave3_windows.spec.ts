import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import { waitForLocaleApplied, waitForRenderSettle } from "./helpers/wait_helpers.js";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE_DIR = path.resolve(
  __dirname,
  "../../../../production/qa/evidence/v2",
);

const PNG_CHARACTER = path.join(EVIDENCE_DIR, "wave3_window_character.png");
const PNG_SECT = path.join(EVIDENCE_DIR, "wave3_window_sect.png");
const PNG_MARKET = path.join(EVIDENCE_DIR, "wave3_window_market.png");
const PNG_WIKI_F1 = path.join(EVIDENCE_DIR, "wave3_window_wiki_f1.png");

const RAW_TOKEN_RE = /\{[a-zA-Z_][a-zA-Z0-9_]*\}/;
const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

const PANEL_KINDS = [
  "character",
  "inventory",
  "sect",
  "provinces",
  "rankings",
  "market",
  "quests",
  "news",
  "relationships",
  "wiki",
] as const;

async function assertNoMissingOrRawTokens(page: Page, label: string): Promise<void> {
  const drawerText = await page.getByTestId("window-host-drawer").innerText();
  expect(drawerText, `${label}: contains [MISSING:`).not.toContain("[MISSING:");
  expect(drawerText, `${label}: contains raw {token}`).not.toMatch(RAW_TOKEN_RE);
}

async function openRailWindow(page: Page, kind: string): Promise<void> {
  const btn = page.getByTestId(`btn-open-window-${kind}`);
  if ((await btn.count()) === 0 || !(await btn.isVisible())) {
    await page.getByTestId("btn-rail-more").click();
    await expect(btn).toBeVisible({ timeout: 10_000 });
  }
  await btn.click();
}

async function waitForWindowSettled(page: Page, kind: string): Promise<void> {
  await expect(page.getByTestId("window-host-drawer")).toHaveAttribute(
    "data-window-kind",
    kind,
    { timeout: 15_000 },
  );
  await expect(page.getByTestId(`window-${kind}`)).toBeVisible({ timeout: 20_000 });
}

test("Wave 3a Lane 3F: 10 auto-registered WindowHost panels, live Y200 data, history, Vietnamese input, F1 Wiki suspend/resume", async ({
  page,
}) => {
  test.setTimeout(120_000);
  const consoleErrors: string[] = [];
  const webglWarnings: string[] = [];
  const pageErrors: string[] = [];

  page.on("console", (msg) => {
    const text = msg.text();
    if (msg.type() === "error") {
      consoleErrors.push(text);
      console.error("[page console error]", text);
    } else if (
      msg.type() === "warning" &&
      WEBGL_ERROR_RE.test(text) &&
      !BENIGN_SWIFTSHADER_PERF_RE.test(text)
    ) {
      webglWarnings.push(text);
    }
  });
  page.on("pageerror", (err) => {
    pageErrors.push(err.message);
    console.error("[pageerror]", err.stack ?? err.message);
  });

  fs.mkdirSync(EVIDENCE_DIR, { recursive: true });

  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", {
    timeout: 20_000,
  });

  // Import live Y200 world into the shell map host so background map renders rich live data.
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", {
    timeout: 35_000,
  });

  // Open all 10 panels against live Y200 + GameData SimHost worker in English.
  for (const kind of PANEL_KINDS) {
    await openRailWindow(page, kind);
    await waitForWindowSettled(page, kind);

    // Wait for initial live SimHost bootstrap on first window open.
    if (kind === "character") {
      await expect(page.getByTestId("character-name")).toBeVisible({
        timeout: 45_000,
      });
      await waitForRenderSettle(page);
      await page.screenshot({ path: PNG_CHARACTER, fullPage: false, timeout: 20_000 });
    } else if (kind === "sect") {
      // Rogue start opens loose-cultivator view (`SectRogueView`); wait for either the rogue view
      // or a joined sect's treasury to load before inspecting a Great Sect detail view.
      const rogueView = page.getByTestId("sect-rogue-view");
      const sectTreasury = page.getByTestId("sect-treasury");
      await expect(rogueView.or(sectTreasury)).toBeVisible({ timeout: 20_000 });
      if (await rogueView.isVisible()) {
        const inspectS1 = page.getByTestId("btn-sect-inspect-s1");
        const firstInspect = page.locator('[data-testid^="btn-sect-inspect-"]').first();
        const targetBtn = (await inspectS1.count()) > 0 ? inspectS1 : firstInspect;
        await expect(targetBtn).toBeVisible({ timeout: 15_000 });
        await targetBtn.click();
      }
      await expect(page.getByTestId("sect-name")).toBeVisible({ timeout: 20_000 });
      await expect(sectTreasury).toBeVisible({ timeout: 20_000 });
      const sectRows = Number(
        (await page.getByTestId("sect-roster-virtual").getAttribute("data-total-rows")) ?? "0",
      );
      expect(sectRows).toBeGreaterThan(100);
      await waitForRenderSettle(page);
      await page.screenshot({ path: PNG_SECT, fullPage: false, timeout: 20_000 });
    } else if (kind === "market") {
      await expect(page.getByTestId("market-name")).toBeVisible({ timeout: 20_000 });
      await expect(page.getByTestId("market-player-balance")).toBeVisible();
      await waitForRenderSettle(page);
      await page.screenshot({ path: PNG_MARKET, fullPage: false, timeout: 20_000 });
    } else if (kind === "inventory") {
      await expect(page.getByTestId("inventory-total")).toBeVisible({ timeout: 20_000 });
    } else if (kind === "provinces") {
      await expect(page.getByTestId("province-name")).toBeVisible({ timeout: 20_000 });
    } else if (kind === "rankings") {
      await expect(page.getByTestId("rankings-virtual-list")).toBeVisible({
        timeout: 20_000,
      });
    } else if (kind === "quests") {
      await expect(page.getByTestId("quests-active-count")).toBeVisible({ timeout: 20_000 });
    } else if (kind === "news") {
      await expect(page.getByTestId("news-total")).toBeVisible({ timeout: 20_000 });
    } else if (kind === "relationships") {
      await expect(page.getByTestId("ties-pinned-cap")).toBeVisible({ timeout: 20_000 });
    } else if (kind === "wiki") {
      await expect(page.getByTestId("wiki-total")).toBeVisible({ timeout: 20_000 });
      await expect
        .poll(
          async () =>
            Number(
              ((await page.getByTestId("wiki-total").textContent()) ?? "0").replace(/[^\d]/g, ""),
            ),
          { timeout: 20_000 },
        )
        .toBeGreaterThan(50);
    }

    await assertNoMissingOrRawTokens(page, `en/${kind}`);
  }

  // Test WindowHost back/forward history: rankings -> click row -> character -> Back -> Forward.
  await page.getByTestId("btn-open-window-rankings").click();
  await waitForWindowSettled(page, "rankings");
  const firstRankingRow = page.locator('[data-testid^="ranking-row-"]').first();
  await expect(firstRankingRow).toBeVisible({ timeout: 20_000 });
  const rankingTestId = (await firstRankingRow.getAttribute("data-testid")) ?? "";
  const rankedPersonId = rankingTestId.replace("ranking-row-", "");
  expect(rankedPersonId.length).toBeGreaterThan(0);

  await firstRankingRow.click();
  await waitForWindowSettled(page, "character");
  await expect(page.getByTestId("window-character")).toHaveAttribute("data-person-id", rankedPersonId, {
    timeout: 15_000,
  });

  await page.getByTestId("btn-window-back").click();
  await waitForWindowSettled(page, "rankings");
  await page.getByTestId("btn-window-forward").click();
  await waitForWindowSettled(page, "character");
  await expect(page.getByTestId("window-character")).toHaveAttribute("data-person-id", rankedPersonId, {
    timeout: 15_000,
  });

  // Switch locale to Vietnamese and check all 10 panels render zero [MISSING: or raw {token}.
  await page.getByTestId("btn-window-close").click();
  await page.getByTestId("btn-open-settings").click();
  await expect(page.getByTestId("settings-modal")).toBeVisible();
  await page.getByTestId("btn-locale-vi").click();
  await waitForLocaleApplied(page, "vi");
  await page.getByTestId("btn-close-settings").click();
  await expect(page.getByTestId("settings-modal")).toHaveCount(0);

  for (const kind of PANEL_KINDS) {
    await openRailWindow(page, kind);
    await waitForWindowSettled(page, kind);
    await waitForRenderSettle(page);
    await assertNoMissingOrRawTokens(page, `vi/${kind}`);
  }

  // Test UncontrolledTextInput Vietnamese filtering in Inventory.
  await page.getByTestId("btn-open-window-inventory").click();
  await waitForWindowSettled(page, "inventory");
  const invInput = page.locator("#inventory-search-input");
  await expect(invInput).toBeVisible();
  await invInput.fill("Kiếm");
  await expect(invInput).toHaveValue("Kiếm");
  await waitForRenderSettle(page);
  await invInput.fill("");
  await expect(invInput).toHaveValue("");
  await waitForRenderSettle(page);

  // Test UncontrolledTextInput Vietnamese filtering in Wiki + F1 suspend/resume.
  await openRailWindow(page, "wiki");
  await waitForWindowSettled(page, "wiki");
  const readWikiTotal = async () =>
    Number(((await page.getByTestId("wiki-total").textContent()) ?? "0").replace(/[^\d]/g, ""));
  await expect.poll(readWikiTotal, { timeout: 20_000 }).toBeGreaterThan(50);
  const wikiCountBefore = await readWikiTotal();
  const wikiInput = page.locator("#wiki-search-input");
  await wikiInput.fill("đạo");
  await expect(wikiInput).toHaveValue("đạo");
  await expect
    .poll(
      async () => {
        const n = await readWikiTotal();
        return n > 0 && n < wikiCountBefore;
      },
      { timeout: 15_000 },
    )
    .toBe(true);
  const wikiCountFiltered = await readWikiTotal();
  expect(wikiCountFiltered).toBeGreaterThan(0);
  expect(wikiCountFiltered).toBeLessThan(wikiCountBefore);
  await wikiInput.fill("");
  await expect.poll(readWikiTotal, { timeout: 15_000 }).toBe(wikiCountBefore);
  const wikiCountAfter = await readWikiTotal();
  expect(wikiCountAfter).toBe(wikiCountBefore);

  // Capture retained Vietnamese Wiki screenshot showing Literata font rendering.
  await page.screenshot({ path: PNG_WIKI_F1, fullPage: false, timeout: 20_000 });

  // Verify F1 closes Wiki cleanly; then verify F1 opens Wiki and Esc closes cleanly.
  await page.keyboard.press("F1");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0, {
    timeout: 10_000,
  });

  await page.keyboard.press("F1");
  await waitForWindowSettled(page, "wiki");
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("window-host-drawer")).toHaveCount(0, {
    timeout: 10_000,
  });

  // Verify all 4 retained PNGs exist and are non-trivial screenshots.
  for (const pngPath of [PNG_CHARACTER, PNG_SECT, PNG_MARKET, PNG_WIKI_F1]) {
    const stat = fs.statSync(pngPath);
    expect(stat.size, `${path.basename(pngPath)} too small`).toBeGreaterThan(25_000);
  }

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
