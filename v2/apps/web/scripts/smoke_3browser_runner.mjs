/* global document, window, MutationObserver, HTMLButtonElement */
/**
 * Playwright page-event, modal-blocker resolution, HUD stabilization, and browser-run
 * assertions extracted from `smoke_3browser_wasm.mjs` (keeping every `.mjs` <= 600 LOC).
 */
import { URL } from "node:url";
import {
  MAX_EVENT_BLOCKERS_PER_SEASON,
  PREVIEW_URL,
  SEASONS_TO_STEP,
  resolveBlockingModalInDoc,
  sleep,
} from "./smoke_3browser_helpers.mjs";

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

/**
 * Returns true ONLY for benign Chromium `<audio>` track-switch aborts (`W13-SMOKE-01` / `RC8C-P1-10`).
 * All other `requestfailed` events and all HTTP `>= 400` responses remain fatal.
 */
export function isBenignMediaAbort(resourceType, errorText) {
  return resourceType === "media" && errorText === "net::ERR_ABORTED";
}

export async function readHud(page) {
  return page.evaluate(() => ({
    transport: document.querySelector('[data-testid="stat-transport"]')?.textContent?.trim() ?? "",
    yearSeason: document.querySelector('[data-testid="stat-year-season"]')?.textContent?.trim() ?? "",
    living: document.querySelector('[data-testid="stat-living"]')?.textContent?.trim() ?? "",
    provinces: document.querySelector('[data-testid="stat-provinces"]')?.textContent?.trim() ?? "",
    sects: document.querySelector('[data-testid="stat-sects"]')?.textContent?.trim() ?? "",
    simHash: document.querySelector('[data-testid="stat-sim-hash"]')?.textContent?.trim() ?? "",
    ledgerGap: document.querySelector('[data-testid="stat-ledger-gap"]')?.textContent?.trim() ?? "",
  }));
}

export async function tryResolveBlockingEventModal(page) {
  const blockerSelectors = {
    event: '[data-testid="overlay-event_modal"], [data-testid="overlay-event_modal-backdrop"]',
    life_over: '[data-testid="overlay-event_modal"], [data-testid="overlay-event_modal-backdrop"]',
    perk: '[data-testid="overlay-perk_picker"]',
    way_glimpse: '[data-testid="way-glimpse-modal"]',
    dao_do: '[data-testid="full-screen-host"][data-fullscreen-kind="dao_do"]',
    tribulation:
      '[data-testid="full-screen-host"][data-fullscreen-kind="tribulation"], [data-testid="window-tribulation"]',
  };

  const readModalSig = () =>
    page.evaluate(() => {
      const m = document.querySelector('[data-testid="overlay-event_modal"]');
      if (m) {
        const title = m.querySelector("h2")?.textContent?.trim() ?? "";
        const body = m.querySelector('[data-testid="event-body-markup"]')?.textContent?.trim() ?? "";
        return `event:${title}|${body}`;
      }
      const g = document.querySelector('[data-testid="way-glimpse-modal"]');
      if (g) {
        const btnTxt = g.querySelector('button[data-testid^="btn-modal-glimpse-"], button[data-testid^="btn-glimpse-"]')?.textContent?.trim() ?? "";
        return `glimpse:${btnTxt}`;
      }
      return "";
    });
  const inspectAndClick = async () => page.evaluate(resolveBlockingModalInDoc);

  const beforeSig = await readModalSig();
  const first = await inspectAndClick();
  if (!first.present) return false;

  let clickedKind = first.clicked ? first.kind : null;
  if (!clickedKind) {
    const deadline = Date.now() + 10_000;
    while (Date.now() < deadline) {
      await sleep(100);
      const next = await inspectAndClick();
      if (!next.present) return true;
      if (next.clicked) {
        clickedKind = next.kind;
        break;
      }
    }
  }

  if (!clickedKind) return false;

  try {
    await page.waitForFunction(
      ({ sel, kind, prevSig }) => {
        if (!document.querySelector(sel)) return true;
        if (kind === "event" && prevSig.length > 0) {
          const m = document.querySelector('[data-testid="overlay-event_modal"]');
          const title = m?.querySelector("h2")?.textContent?.trim() ?? "";
          const body = m?.querySelector('[data-testid="event-body-markup"]')?.textContent?.trim() ?? "";
          const curSig = `event:${title}|${body}`;
          if (curSig.length > 7 && curSig !== prevSig) return true;
        }
        if (kind === "way_glimpse" && prevSig.length > 0) {
          const g = document.querySelector('[data-testid="way-glimpse-modal"]');
          const btnTxt = g?.querySelector('button[data-testid^="btn-modal-glimpse-"], button[data-testid^="btn-glimpse-"]')?.textContent?.trim() ?? "";
          if (`glimpse:${btnTxt}` !== prevSig) return true;
        }
        return false;
      },
      { sel: blockerSelectors[clickedKind], kind: clickedKind, prevSig: beforeSig },
      { timeout: 10_000 },
    );
    return true;
  } catch {
    return false;
  }
}

export async function stabilizeHud(page, prevYearSeason, prevSimHash) {
  const deadline = Date.now() + 5_000;
  let last = await readHud(page);
  while (Date.now() < deadline) {
    await sleep(50);
    const next = await readHud(page);
    if (
      next.yearSeason !== prevYearSeason &&
      next.simHash === last.simHash &&
      next.yearSeason === last.yearSeason &&
      (next.simHash !== prevSimHash || Date.now() > deadline - 3_000)
    ) {
      return next;
    }
    last = next;
  }
  return last;
}

export async function waitForStableHudAfterAdvance(page, prevYearSeason, prevSimHash) {
  await page.waitForFunction(
    (prevYs) => {
      if (
        document.querySelector('[data-testid="overlay-event_modal"]') ||
        document.querySelector('[data-testid="overlay-event_modal-backdrop"]') ||
        document.querySelector('[data-testid="overlay-perk_picker"]') ||
        document.querySelector('[data-testid="way-glimpse-modal"]') ||
        document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="dao_do"]') ||
        document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="tribulation"]') ||
        document.querySelector('[data-testid="window-tribulation"]') ||
        document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="succession"]')
      ) {
        return true;
      }
      const ys = document.querySelector('[data-testid="stat-year-season"]')?.textContent?.trim();
      const btn = document.querySelector('[data-testid="btn-next-season"]');
      return Boolean(ys && ys !== prevYs && btn instanceof HTMLButtonElement && !btn.disabled);
    },
    prevYearSeason,
    { timeout: 30_000 },
  );
  const blockerKind = await page.evaluate(() => {
    if (document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="succession"]')) return "life_over";
    if (
      document.querySelector('[data-testid="overlay-event_modal"]') ||
      document.querySelector('[data-testid="overlay-event_modal-backdrop"]') ||
      document.querySelector('[data-testid="overlay-perk_picker"]') ||
      document.querySelector('[data-testid="way-glimpse-modal"]') ||
      document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="dao_do"]') ||
      document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="tribulation"]') ||
      document.querySelector('[data-testid="window-tribulation"]')
    ) {
      return "modal";
    }
    return null;
  });
  if (blockerKind === "life_over") return { modalBlocked: true, lifeOver: true, hud: null };
  if (blockerKind === "modal") return { modalBlocked: true, lifeOver: false, hud: null };
  return { modalBlocked: false, lifeOver: false, hud: await stabilizeHud(page, prevYearSeason, prevSimHash) };
}

export function attachPageDiagnostics(page, coreFileNames) {
  const consoleErrors = [];
  const pageErrors = [];
  const webglWarnings = [];
  const httpErrors = [];
  const requestFailures = [];
  const coreDataFiles = new Set();

  page.on("console", (msg) => {
    const text = msg.text();
    if (msg.type() === "error") {
      consoleErrors.push(text);
    } else if (
      msg.type() === "warning" &&
      WEBGL_ERROR_RE.test(text) &&
      !BENIGN_SWIFTSHADER_PERF_RE.test(text)
    ) {
      webglWarnings.push(text);
    }
  });
  page.on("pageerror", (err) => pageErrors.push(err.message));
  page.on("requestfailed", (req) => {
    const resourceType = req.resourceType();
    const errorText = req.failure()?.errorText ?? "unknown";
    if (isBenignMediaAbort(resourceType, errorText)) return;
    requestFailures.push({
      url: req.url(),
      resourceType,
      errorText,
    });
  });
  page.on("response", (res) => {
    const url = res.url();
    const status = res.status();
    if (status >= 400) httpErrors.push({ url, status });
    try {
      const pathname = new URL(url).pathname;
      if (pathname.startsWith("/assets/data/") && pathname.endsWith(".json") && res.ok()) {
        coreDataFiles.add(pathname.slice("/assets/data/".length));
      }
    } catch {
      // Ignore non-URL response identifiers.
    }
  });

  return {
    consoleErrors,
    pageErrors,
    webglWarnings,
    httpErrors,
    requestFailures,
    coreDataFiles,
    missingCoreFiles: () => coreFileNames.filter((f) => !coreDataFiles.has(f)),
    errorsClean: () =>
      consoleErrors.length === 0 &&
      pageErrors.length === 0 &&
      webglWarnings.length === 0 &&
      httpErrors.length === 0 &&
      requestFailures.length === 0,
  };
}

export async function runBrowserSmoke(browserInfo, nativeRef, coreFileNames) {
  const coreFileCount = coreFileNames.length;
  if (!browserInfo.installed) {
    return {
      browser: browserInfo.name,
      status: "skipped_not_installed",
      executablePath: browserInfo.executablePath || null,
      reason: `Playwright ${browserInfo.name} binary not installed locally`,
    };
  }

  const startedAt = Date.now();
  const expectedLiving = nativeRef.initial.livingText;
  let eventBlockersResolved = 0;
  let browser = null;
  let diag = null;

  try {
    browser = await browserInfo.type.launch(browserInfo.launchOptions);
    const context = await browser.newContext({ viewport: { width: 1280, height: 720 } });
    const page = await context.newPage();
    diag = attachPageDiagnostics(page, coreFileNames);

    await page.goto(`${PREVIEW_URL}/?e2e=1`, { waitUntil: "domcontentloaded", timeout: 30_000 });

    await page.waitForFunction(
      (targetLiving) => {
        const tr = document.querySelector('[data-testid="stat-transport"]')?.textContent?.trim();
        const hash = document.querySelector('[data-testid="stat-sim-hash"]')?.textContent?.trim();
        const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
        const btn = document.querySelector('[data-testid="btn-import-y200"]');
        const readyToImport = btn instanceof HTMLButtonElement && !btn.disabled;
        return (
          tr === "wasm-worker" &&
          typeof hash === "string" &&
          hash.length > 0 &&
          hash !== "—" &&
          (readyToImport || living === targetLiving)
        );
      },
      expectedLiving,
      { timeout: 45_000 },
    );

    const dataDeadline = Date.now() + 45_000;
    while (diag.coreDataFiles.size < coreFileCount && Date.now() < dataDeadline) {
      await sleep(100);
    }

    await page.evaluate((targetLiving) => {
      const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
      const btn = document.querySelector('[data-testid="btn-import-y200"]');
      if (living !== targetLiving && btn instanceof HTMLButtonElement && !btn.disabled) btn.click();
    }, expectedLiving);

    await page.waitForFunction(
      (targetLiving) => {
        const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
        const btn = document.querySelector('[data-testid="btn-next-season"]');
        return living === targetLiving && btn instanceof HTMLButtonElement && !btn.disabled;
      },
      expectedLiving,
      { timeout: 45_000 },
    );

    const initialHud = await readHud(page);
    const parsedLedgerGap = Number(initialHud.ledgerGap);
    const ledgerGapOk =
      initialHud.ledgerGap === nativeRef.initial.ledgerGapText ||
      (Number.isFinite(parsedLedgerGap) && Math.abs(parsedLedgerGap) <= 1e-4);
    const initialMatch =
      initialHud.living === expectedLiving &&
      initialHud.provinces === nativeRef.initial.provincesText &&
      initialHud.sects === nativeRef.initial.sectsText &&
      ledgerGapOk &&
      initialHud.yearSeason === nativeRef.initial.yearSeason &&
      initialHud.simHash === nativeRef.initial.simHash;

    await page.evaluate(() => {
      const target = document.querySelector('[data-testid="stat-year-season"]');
      const win = window;
      win.__ttdYearSeasonFlashes = [];
      if (target) {
        const obs = new MutationObserver(() => {
          const text = (target.textContent ?? "").trim();
          if (text === "" || text === "—" || text === "-") win.__ttdYearSeasonFlashes.push(text);
        });
        obs.observe(target, { childList: true, characterData: true, subtree: true });
        win.__ttdYearSeasonObs = obs;
      }
    });

    const seasonChecks = [];
    let prevYearSeason = initialHud.yearSeason;
    let prevSimHash = initialHud.simHash;
    for (let i = 0; i < SEASONS_TO_STEP; i += 1) {
      const expected = nativeRef.seasons[i];
      let hud = null;
      for (let attempt = 0; attempt <= MAX_EVENT_BLOCKERS_PER_SEASON; attempt += 1) {
        await page.waitForFunction(
          () => {
            if (
              document.querySelector('[data-testid="overlay-event_modal"]') ||
              document.querySelector('[data-testid="overlay-event_modal-backdrop"]') ||
              document.querySelector('[data-testid="overlay-perk_picker"]') ||
              document.querySelector('[data-testid="way-glimpse-modal"]') ||
              document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="dao_do"]') ||
              document.querySelector('[data-testid="full-screen-host"][data-fullscreen-kind="tribulation"]') ||
              document.querySelector('[data-testid="window-tribulation"]')
            ) {
              return true;
            }
            const btn = document.querySelector('[data-testid="btn-next-season"]');
            return btn instanceof HTMLButtonElement && !btn.disabled;
          },
          undefined,
          { timeout: 15_000 },
        );
        if (await tryResolveBlockingEventModal(page)) {
          eventBlockersResolved += 1;
          await sleep(200);
          continue;
        }
        try {
          await page.locator('[data-testid="btn-next-season"]').click({ timeout: 3_000 });
        } catch (clickErr) {
          if (await tryResolveBlockingEventModal(page)) {
            eventBlockersResolved += 1;
            await sleep(200);
            continue;
          }
          throw clickErr;
        }
        const res = await waitForStableHudAfterAdvance(page, prevYearSeason, prevSimHash);
        if (res.lifeOver) {
          throw new Error(`Season ${i + 1} reached life_over (post-death succession screen opened)`);
        }
        if (res.modalBlocked) {
          const midHud = await readHud(page);
          if (midHud.yearSeason !== prevYearSeason) {
            hud = await stabilizeHud(page, prevYearSeason, prevSimHash);
            break;
          }
          const resolved = await tryResolveBlockingEventModal(page);
          if (!resolved) {
            throw new Error(`Season ${i + 1} blocked by unresolvable blocking modal`);
          }
          eventBlockersResolved += 1;
          await sleep(200);
          continue;
        }
        hud = res.hud;
        break;
      }
      if (!hud) {
        throw new Error(`Season ${i + 1} exceeded ${MAX_EVENT_BLOCKERS_PER_SEASON} blocking event modals`);
      }
      prevYearSeason = hud.yearSeason;
      prevSimHash = hud.simHash;
      seasonChecks.push({
        step: i + 1,
        expectedYearSeason: expected.yearSeason,
        actualYearSeason: hud.yearSeason,
        expectedLiving: expected.livingText,
        actualLiving: hud.living,
        expectedSimHash: expected.simHash,
        actualSimHash: hud.simHash,
        hashMatch: hud.simHash === expected.simHash,
        yearSeasonMatch: hud.yearSeason === expected.yearSeason,
        livingMatch: hud.living === expected.livingText,
      });
    }

    const yearSeasonFlashes = await page.evaluate(() => {
      const win = window;
      win.__ttdYearSeasonObs?.disconnect();
      return Array.isArray(win.__ttdYearSeasonFlashes) ? win.__ttdYearSeasonFlashes : [];
    });
    const yearSeasonStable = yearSeasonFlashes.length === 0;
    const allSeasonsMatch = seasonChecks.every((c) => c.hashMatch && c.yearSeasonMatch && c.livingMatch);
    const missingDataFiles = diag.missingCoreFiles();
    const dataComplete = missingDataFiles.length === 0;
    const errorsClean = diag.errorsClean();
    const passed = initialMatch && allSeasonsMatch && yearSeasonStable && dataComplete && errorsClean;

    return {
      browser: browserInfo.name,
      status: passed ? "pass" : "fail",
      executablePath: browserInfo.executablePath,
      elapsedMs: Date.now() - startedAt,
      coreDataResponses: diag.coreDataFiles.size,
      coreDataExpected: coreFileCount,
      missingDataFiles,
      dataComplete,
      eventBlockersResolved,
      initial: { expected: nativeRef.initial, actual: initialHud, match: initialMatch },
      yearSeasonStable,
      yearSeasonFlashes,
      seasons: seasonChecks,
      httpErrors: diag.httpErrors,
      requestFailures: diag.requestFailures,
      consoleErrors: diag.consoleErrors,
      pageErrors: diag.pageErrors,
      webglWarnings: diag.webglWarnings,
    };
  } catch (err) {
    return {
      browser: browserInfo.name,
      status: "fail",
      executablePath: browserInfo.executablePath,
      elapsedMs: Date.now() - startedAt,
      coreDataResponses: diag?.coreDataFiles.size ?? 0,
      eventBlockersResolved,
      error: err instanceof Error ? err.stack ?? err.message : String(err),
      httpErrors: diag?.httpErrors ?? [],
      requestFailures: diag?.requestFailures ?? [],
      consoleErrors: diag?.consoleErrors ?? [],
      pageErrors: diag?.pageErrors ?? [],
      webglWarnings: diag?.webglWarnings ?? [],
    };
  } finally {
    if (browser !== null) await browser.close();
  }
}
