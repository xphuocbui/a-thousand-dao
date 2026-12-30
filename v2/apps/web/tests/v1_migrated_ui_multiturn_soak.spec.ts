import { expect, test, type Page } from "@playwright/test";
import {
  attachErrorCollectors,
  switchLocale,
  type L6Locale,
} from "./helpers/l6_matrix_helpers.js";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const SEASON_TURNS = 8;

const FORBIDDEN_LITERALS: ReadonlyArray<readonly [string, string]> = [
  ["raw warning emoji (U+26A0)", "\u26A0"],
  ["raw lock emoji (U+1F512)", "\u{1F512}"],
  ["raw swords emoji (U+2694)", "\u2694"],
  ["raw flame emoji (U+1F525)", "\u{1F525}"],
  ["raw skull emoji (U+1F480)", "\u{1F480}"],
  ["raw CLI hint ('tree start)", "'tree start"],
  ["raw ASCII route placeholder", " \u00B7 ... \u00B7 "],
  ["raw Unicode route placeholder", " \u00B7 \u2026 \u00B7 "],
];

const RAW_EL_RE = /(?<![A-Za-z0-9_])el:/;
const RAW_TOKEN_RE = /\{[a-zA-Z_][a-zA-Z0-9_]*\}/;
const MISSING_KEY_RE = /\[MISSING:[^\]]*\]/;
const BAD_VALUE_RE = /\b(?:NaN|undefined)\b/;

interface ScanHit {
  readonly rule: string;
  readonly sample: string;
}

function scanTextForForbidden(
  text: string,
  options: { readonly allowMissing?: boolean } = {},
): ScanHit[] {
  const hits: ScanHit[] = [];
  const sample = text.trim().slice(0, 140);
  for (const [rule, needle] of FORBIDDEN_LITERALS) {
    if (text.includes(needle)) {
      hits.push({ rule, sample });
    }
  }
  if (RAW_EL_RE.test(text)) {
    hits.push({ rule: "raw element key (el:)", sample });
  }
  if (RAW_TOKEN_RE.test(text)) {
    const match = text.match(RAW_TOKEN_RE)?.[0] ?? "";
    hits.push({ rule: `raw placeholder token ${match}`, sample });
  }
  if (!options.allowMissing && MISSING_KEY_RE.test(text)) {
    const match = text.match(MISSING_KEY_RE)?.[0] ?? "";
    hits.push({ rule: `missing l10n key ${match}`, sample });
  }
  if (BAD_VALUE_RE.test(text)) {
    const match = text.match(BAD_VALUE_RE)?.[0] ?? "";
    hits.push({ rule: `leaked JS sentinel ${match}`, sample });
  }
  return hits;
}

async function auditVisibleUiText(
  page: Page,
  context: string,
  options: { readonly allowMissing?: boolean } = {},
): Promise<string[]> {
  const texts = await page.evaluate(() => {
    const out: Array<{ where: string; text: string }> = [];
    const scopes = document.querySelectorAll(
      '[data-testid="top-hud-bar"], [data-testid="turn-controls"], [data-testid="map-bottom-bar"], [data-testid="window-host-drawer"], [data-testid="overlay-event_modal"], [data-testid="overlay-perk_picker"], [data-testid="way-glimpse-modal"]',
    );
    for (const scope of scopes) {
      if (!(scope instanceof HTMLElement)) continue;
      const where = scope.getAttribute("data-testid") ?? scope.tagName;
      const txt = scope.innerText.trim();
      if (txt.length > 0) {
        out.push({ where, text: txt });
      }
    }
    return out;
  });

  const defects: string[] = [];
  for (const entry of texts) {
    const hits = scanTextForForbidden(entry.text, options);
    for (const hit of hits) {
      defects.push(`${context} | ${entry.where} | ${hit.rule} | ${JSON.stringify(hit.sample)}`);
    }
  }
  return defects;
}

async function bootY200World(page: Page, width: number, height: number): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  const importBtn = page.getByTestId("btn-import-y200");
  await expect(importBtn).toBeEnabled({ timeout: 30_000 });
  await importBtn.click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 90_000 });
}

async function resolveAnyBlockingModal(page: Page): Promise<string | null> {
  const eventModal = page.getByTestId("overlay-event_modal");
  if ((await eventModal.count()) > 0 && (await eventModal.isVisible())) {
    const waitSettled = async (): Promise<void> => {
      await waitForRenderSettle(page);
      await page
        .waitForFunction(
          () => {
            const el = document.querySelector('[data-testid="overlay-event_modal"]');
            if (!(el instanceof HTMLElement)) return true;
            const status = el.querySelector('[data-testid="event-modal-status"]');
            if (status !== null && status.getAttribute("role") === "alert") return true;
            return false;
          },
          undefined,
          { timeout: 10_000 },
        )
        .catch(() => undefined);
    };
    const mercyBtn = eventModal.locator('[data-testid^="btn-mercy-"]').first();
    if ((await mercyBtn.count()) > 0 && (await mercyBtn.isEnabled())) {
      await mercyBtn.click();
      await waitSettled();
      return "mercy";
    }
    const choiceBtn = eventModal
      .locator('[data-testid^="btn-event-choice-"], button.ttd-btn-commit')
      .first();
    if ((await choiceBtn.count()) > 0 && (await choiceBtn.isEnabled())) {
      await choiceBtn.click();
      await waitSettled();
      return "event_choice";
    }
    const closeBtn = page.getByTestId("btn-event-close");
    if ((await closeBtn.count()) > 0 && (await closeBtn.isVisible())) {
      await closeBtn.click();
      await waitSettled();
      return "event_close";
    }
    const fallbackBtn = eventModal
      .locator("button:not([data-testid='btn-event-menu']):not([disabled])")
      .first();
    if ((await fallbackBtn.count()) > 0) {
      await fallbackBtn.click();
      await waitSettled();
      return "event_fallback";
    }
  }

  const perkOverlay = page.getByTestId("overlay-perk_picker");
  if ((await perkOverlay.count()) > 0 && (await perkOverlay.isVisible())) {
    const offerRadio = perkOverlay.locator('[role="radio"]').first();
    if ((await offerRadio.count()) > 0) {
      await offerRadio.click();
    }
    const claimBtn = perkOverlay
      .locator("button.ttd-btn-commit:not([disabled])")
      .first();
    if ((await claimBtn.count()) > 0) {
      await claimBtn.click();
      await expect(perkOverlay).toHaveCount(0, { timeout: 10_000 }).catch(() => undefined);
      await waitForRenderSettle(page);
      return "perk_claim";
    }
    const closePerk = page.getByTestId("btn-close-perk_picker");
    if ((await closePerk.count()) > 0 && (await closePerk.isVisible())) {
      await closePerk.click();
      await expect(perkOverlay).toHaveCount(0, { timeout: 10_000 }).catch(() => undefined);
      await waitForRenderSettle(page);
      return "perk_close";
    }
  }

  const wayModal = page.getByTestId("way-glimpse-modal");
  if ((await wayModal.count()) > 0 && (await wayModal.isVisible())) {
    const actBtn = wayModal.locator("button.ttd-btn-commit:not([disabled])").first();
    if ((await actBtn.count()) > 0) {
      await actBtn.click();
      await expect(wayModal).toHaveCount(0, { timeout: 10_000 }).catch(() => undefined);
      await waitForRenderSettle(page);
      return "way_glimpse";
    }
    await page.keyboard.press("Escape");
    await expect(wayModal).toHaveCount(0, { timeout: 10_000 }).catch(() => undefined);
    await waitForRenderSettle(page);
    return "way_glimpse_esc";
  }

  return null;
}

async function resolveModalsUntilClear(page: Page, maxSteps = 6): Promise<string[]> {
  const resolved: string[] = [];
  for (let i = 0; i < maxSteps; i += 1) {
    const kind = await resolveAnyBlockingModal(page);
    if (kind === null) break;
    resolved.push(kind);
  }
  return resolved;
}

async function isModalBackdropOpen(page: Page): Promise<boolean> {
  return page.evaluate(() => {
    const isShown = (sel: string): boolean => {
      const el = document.querySelector(sel);
      if (!(el instanceof HTMLElement)) return false;
      const cs = getComputedStyle(el);
      if (cs.display === "none" || cs.visibility === "hidden") return false;
      const r = el.getBoundingClientRect();
      return r.width > 0 && r.height > 0;
    };
    return (
      isShown('[data-testid="overlay-event_modal"]') ||
      isShown('[data-testid="overlay-perk_picker"]') ||
      isShown('[data-testid="way-glimpse-modal"]')
    );
  });
}

async function advanceOneSeason(page: Page, seasonStep: number): Promise<{
  dateBefore: string;
  dateAfter: string;
  hashBefore: string;
  hashAfter: string;
  modalsResolved: string[];
}> {
  const modalsResolved: string[] = [];
  const nextBtn = page.getByTestId("btn-next-season");

  // Clear any already-open or freshly-mounted blocking modal before clicking Next Season.
  let dateBefore = "";
  let hashBefore = "";
  for (let attempt = 0; attempt < 5; attempt += 1) {
    modalsResolved.push(...(await resolveModalsUntilClear(page)));
    await expect(nextBtn).toBeEnabled({ timeout: 25_000 });
    await waitForRenderSettle(page);
    if (await isModalBackdropOpen(page)) {
      continue;
    }
    dateBefore = ((await page.getByTestId("stat-year-season").textContent()) ?? "").trim();
    hashBefore = ((await page.getByTestId("stat-sim-hash").textContent()) ?? "").trim();
    try {
      await nextBtn.click({ timeout: 5_000 });
      break;
    } catch (err) {
      if (attempt < 4 && (await isModalBackdropOpen(page))) {
        continue;
      }
      throw err;
    }
  }

  // Wait until either the season date advances or a blocking modal opens (fixed-position aware).
  await page.waitForFunction(
    (prevDate) => {
      const isShown = (sel: string): boolean => {
        const el = document.querySelector(sel);
        if (!(el instanceof HTMLElement)) return false;
        const cs = getComputedStyle(el);
        if (cs.display === "none" || cs.visibility === "hidden") return false;
        const r = el.getBoundingClientRect();
        return r.width > 0 && r.height > 0;
      };
      const dateEl = document.querySelector('[data-testid="stat-year-season"]');
      const nextDate = (dateEl?.textContent ?? "").trim();
      if (nextDate.length > 0 && nextDate !== prevDate) return true;
      return (
        isShown('[data-testid="overlay-event_modal"]') ||
        isShown('[data-testid="overlay-perk_picker"]') ||
        isShown('[data-testid="way-glimpse-modal"]')
      );
    },
    dateBefore,
    { timeout: 30_000 },
  );

  // Allow modal hydration frames to commit, then resolve every queued blocking card.
  await waitForRenderSettle(page, 3);
  modalsResolved.push(...(await resolveModalsUntilClear(page)));
  await expect(nextBtn).toBeEnabled({ timeout: 25_000 });
  if (await isModalBackdropOpen(page)) {
    modalsResolved.push(...(await resolveModalsUntilClear(page)));
    await expect(nextBtn).toBeEnabled({ timeout: 25_000 });
  }

  const dateAfter = ((await page.getByTestId("stat-year-season").textContent()) ?? "").trim();
  const hashAfter = ((await page.getByTestId("stat-sim-hash").textContent()) ?? "").trim();

  expect(dateAfter.length, `season ${seasonStep}: date label must remain non-empty`).toBeGreaterThan(0);
  expect(hashAfter, `season ${seasonStep}: sim_hash must be numeric`).toMatch(/^\d+$/);

  return {
    dateBefore,
    dateAfter,
    hashBefore,
    hashAfter,
    modalsResolved,
  };
}

async function openAndAuditDrawer(page: Page, kind: string, key: string, ctx: string): Promise<string[]> {
  await resolveModalsUntilClear(page);
  await page.keyboard.press(key);
  const drawer = page.getByTestId("window-host-drawer");
  await expect(drawer).toBeVisible({ timeout: 15_000 });
  await expect(drawer).toHaveAttribute("data-window-kind", kind, { timeout: 15_000 });
  await waitForRenderSettle(page);
  const defects = await auditVisibleUiText(page, `${ctx}/${kind}`);
  await page.keyboard.press("Escape");
  await expect(drawer).toHaveCount(0, { timeout: 10_000 });
  return defects;
}

test("U21 (1/3): forbidden-string scanner detects all leak classes with zero false positives", () => {
  const positives: ReadonlyArray<[string, string]> = [
    ["warning emoji", "Status \u26A0 danger"],
    ["lock emoji", "Locked \u{1F512} slot"],
    ["swords emoji", "Battle \u2694 now"],
    ["flame emoji", "Fire \u{1F525} affinity"],
    ["skull emoji", "Slain \u{1F480} foe"],
    ["missing key", "Label [MISSING:ui.hud.foo]"],
    ["raw token", "Gain {amount} stones"],
    ["raw el key", "Affinity el:kim bonus"],
    ["raw NaN", "Qi output: NaN"],
    ["raw undefined", "Sect: undefined"],
    ["CLI hint", "Run 'tree start now"],
    ["ASCII route ellipsis", "Origin \u00B7 ... \u00B7 Peak"],
    ["Unicode route ellipsis", "Origin \u00B7 \u2026 \u00B7 Peak"],
  ];

  for (const [label, sample] of positives) {
    const hits = scanTextForForbidden(sample);
    expect(hits.length, `Scanner missed ${label}: ${sample}`).toBeGreaterThan(0);
  }

  const cleanSamples = [
    "Year 200 \u00B7 Spring",
    "level: 3 \u00B7 Qi Condensation",
    "Spirit Stones: 1,240",
    "Cultivate: one season here",
    "V\u1EA1n \u0110\u1EA1o Tr\u01B0\u1EDDng Sinh",
    "\u4E07\u9053\u957F\u751F \u00B7 \u6625",
  ];
  for (const sample of cleanSamples) {
    expect(scanTextForForbidden(sample), `False positive on clean text: ${sample}`).toEqual([]);
  }
});

test("U21 (2/3): 8-season (2 full years) live WASM multi-turn UI soak across 1080p full and 720p compact", async ({
  page,
}) => {
  test.setTimeout(240_000);
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await bootY200World(page, 1920, 1080);

  const focusSelect = page.getByTestId("select-turn-focus");
  await expect(focusSelect).toBeVisible();
  await expect(focusSelect).toHaveValue("cultivate");

  const startDate = ((await page.getByTestId("stat-year-season").textContent()) ?? "").trim();
  const startHash = ((await page.getByTestId("stat-sim-hash").textContent()) ?? "").trim();
  expect(startHash).toMatch(/^\d+$/);

  const defects: string[] = [];
  let advancedCount = 0;
  let lastDate = startDate;
  const drawerRotation: ReadonlyArray<readonly [string, string]> = [
    ["character", "c"],
    ["inventory", "i"],
    ["provinces", "v"],
    ["wiki", "F1"],
  ];

  for (let step = 1; step <= SEASON_TURNS; step += 1) {
    // Switch from 1080p full mode (seasons 1..4) to 720p compact mode (seasons 5..8).
    if (step === 5) {
      await page.setViewportSize({ width: 1280, height: 720 });
      await waitForRenderSettle(page);
    }
    const modeTag = step <= 4 ? "1080p" : "720p";
    const turn = await advanceOneSeason(page, step);
    if (turn.dateAfter !== turn.dateBefore) {
      advancedCount += 1;
      lastDate = turn.dateAfter;
    }

    // Periodically open and close real domain drawers mid-soak and scan rendered text.
    const pair = drawerRotation[(step - 1) % drawerRotation.length];
    if (pair !== undefined && step % 2 === 0) {
      defects.push(...(await openAndAuditDrawer(page, pair[0], pair[1], `s${step}/${modeTag}`)));
    }
    defects.push(...(await auditVisibleUiText(page, `s${step}/${modeTag}/hud`)));

    // Confirm no orphan modal overlays remain after each settled turn.
    await expect(page.getByTestId("overlay-event_modal")).toHaveCount(0);
    await expect(page.getByTestId("overlay-perk_picker")).toHaveCount(0);
    await expect(page.getByTestId("way-glimpse-modal")).toHaveCount(0);
  }

  expect(advancedCount, `Expected all ${SEASON_TURNS} seasons to advance`).toBe(SEASON_TURNS);
  expect(lastDate).not.toBe(startDate);
  // Check the year incremented by 2 across 8 seasons (e.g. Year 200 -> Year 202).
  const startYear = Number.parseInt(startDate.match(/\d+/)?.[0] ?? "0", 10);
  const endYear = Number.parseInt(lastDate.match(/\d+/)?.[0] ?? "0", 10);
  expect(endYear - startYear, `Expected +2 years from ${startDate} to ${lastDate}`).toBe(2);

  expect(defects, `Forbidden UI text defects during soak:\n${defects.join("\n")}`).toEqual([]);
  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});

test("U21 (3/3): mid-soak live locale switching (en -> vi -> zh_CN -> en) preserves sim_hash invariance", async ({
  page,
}) => {
  test.setTimeout(180_000);
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await bootY200World(page, 1280, 720);

  // Advance 2 live seasons first so hash reflects non-initial simulation state.
  await advanceOneSeason(page, 1);
  await advanceOneSeason(page, 2);

  const hashBaseline = ((await page.getByTestId("stat-sim-hash").textContent()) ?? "").trim();
  const livingBaseline = ((await page.getByTestId("stat-living").textContent()) ?? "").trim();
  const yearBefore = Number.parseInt(
    ((await page.getByTestId("stat-year-season").textContent()) ?? "").match(/\d+/)?.[0] ?? "0",
    10,
  );
  expect(hashBaseline).toMatch(/^\d+$/);

  const locales: readonly L6Locale[] = ["vi", "zh_CN", "en"];
  const defects: string[] = [];

  for (const loc of locales) {
    await switchLocale(page, loc);
    const hashAfter = ((await page.getByTestId("stat-sim-hash").textContent()) ?? "").trim();
    expect(hashAfter, `sim_hash mutated after switching locale to ${loc}`).toBe(hashBaseline);

    const dateAfter = ((await page.getByTestId("stat-year-season").textContent()) ?? "").trim();
    const yearAfter = Number.parseInt(dateAfter.match(/\d+/)?.[0] ?? "0", 10);
    expect(yearAfter, `year mutated after switching locale to ${loc}`).toBe(yearBefore);

    defects.push(
      ...(await auditVisibleUiText(page, `locale/${loc}`, {
        allowMissing: loc === "zh_CN",
      })),
    );
  }

  // After returning to en, living count string must match original baseline verbatim.
  const livingFinal = ((await page.getByTestId("stat-living").textContent()) ?? "").trim();
  expect(livingFinal).toBe(livingBaseline);

  expect(defects, `Locale-switch text defects:\n${defects.join("\n")}`).toEqual([]);
  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
