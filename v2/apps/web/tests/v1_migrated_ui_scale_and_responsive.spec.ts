import { expect, test, type Page } from "@playwright/test";
import { attachErrorCollectors, auditLayout } from "./helpers/l6_matrix_helpers.js";

const SCALE_STOPS = [75, 100, 125, 150] as const;

const VIEWPORTS = [
  { tag: "720p", width: 1280, height: 720, scales: [75, 100, 125] as const },
  { tag: "1080p", width: 1920, height: 1080, scales: [75, 100, 125, 150] as const },
  { tag: "1440p", width: 2560, height: 1440, scales: [100, 125, 150] as const },
] as const;

const EXPECTED_OVERRIDE_KINDS = [
  "character",
  "sect",
  "relationships",
  "rankings",
  "inventory",
  "wiki",
  "codex",
  "quests",
  "news",
  "beasts",
  "market",
  "barter",
  "economy",
  "world_legends",
  "character_finder",
] as const;

const SETTINGS_STORAGE_KEY = "ttd:settings:v1";

async function bootY200World(page: Page, width: number, height: number): Promise<void> {
  await page.setViewportSize({ width, height });
  await page.goto("/", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 45_000 });
}

async function openSettings(page: Page): Promise<void> {
  if ((await page.getByTestId("settings-modal").count()) === 0) {
    await page.getByTestId("btn-open-settings").click();
    await expect(page.getByTestId("settings-modal")).toBeVisible({ timeout: 10_000 });
  }
}

async function closeSettings(page: Page): Promise<void> {
  if ((await page.getByTestId("settings-modal").count()) > 0) {
    await page.getByTestId("btn-close-settings").click();
    await expect(page.getByTestId("settings-modal")).toHaveCount(0, { timeout: 10_000 });
  }
}

async function setUiScaleSlider(page: Page, pct: number): Promise<void> {
  const slider = page.getByTestId("slider-ui-scale");
  await expect(slider).toBeVisible({ timeout: 10_000 });
  await slider.fill(String(pct));
  await slider.dispatchEvent("pointerup");
  await slider.dispatchEvent("blur");
  const expected = String(pct / 100);
  await page.waitForFunction(
    (exp) => document.documentElement.style.getPropertyValue("--ttd-ui-scale").trim() === exp,
    expected,
    { timeout: 10_000 },
  );
}

async function openDrawer(page: Page, kind: string): Promise<void> {
  const drawer = page.getByTestId("window-host-drawer");
  if ((await drawer.count()) > 0 && (await drawer.getAttribute("data-window-kind")) === kind) {
    return;
  }
  const btn = page.getByTestId(`btn-open-window-${kind}`);
  if ((await btn.count()) === 0 || !(await btn.isVisible())) {
    const moreBtn = page.getByTestId("btn-rail-more");
    if ((await moreBtn.count()) > 0 && (await moreBtn.isVisible())) {
      await moreBtn.click();
    }
  }
  if ((await btn.count()) > 0 && (await btn.isVisible())) {
    await btn.click();
  } else {
    const keyMap: Readonly<Record<string, string>> = { character: "c", economy: "e", inventory: "i" };
    await page.keyboard.press(keyMap[kind] ?? "c");
  }
  await expect(drawer).toBeVisible({ timeout: 15_000 });
  await expect(drawer).toHaveAttribute("data-window-kind", kind, { timeout: 15_000 });
}

async function readScaleProbe(page: Page, selector: string): Promise<{
  present: boolean;
  scaleVar: string;
  bodyVarPx: number;
  computedFontPx: number;
}> {
  return page.evaluate((sel) => {
    const el = document.querySelector(sel);
    if (!(el instanceof HTMLElement)) {
      return { present: false, scaleVar: "", bodyVarPx: 0, computedFontPx: 0 };
    }
    const cs = getComputedStyle(el);
    const scaleVar = cs.getPropertyValue("--ttd-ui-scale").trim();
    const probe = document.createElement("span");
    probe.style.fontSize = "var(--ttd-text-body)";
    probe.style.position = "fixed";
    probe.style.visibility = "hidden";
    el.appendChild(probe);
    const bodyVarPx = Number.parseFloat(getComputedStyle(probe).fontSize);
    probe.remove();
    const computedFontPx = Number.parseFloat(cs.fontSize);
    return {
      present: true,
      scaleVar,
      bodyVarPx: Number.isFinite(bodyVarPx) ? bodyVarPx : 0,
      computedFontPx: Number.isFinite(computedFontPx) ? computedFontPx : 0,
    };
  }, selector);
}

test("U20 (1/3): ui_windows_config drawer math & clampUiScale contract in live browser runtime", async ({
  page,
}) => {
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await page.goto("/", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });

  const result = await page.evaluate(async (expectedKinds) => {
    type ConfigMod = {
      UI_COMPACT_WIDTH: number;
      UI_PANEL_SHARE: number;
      UI_WIDTH_OVERRIDE_KINDS: Readonly<Record<string, number>>;
      computePanelDrawerWidthPx: (vw: number, kind: string) => number;
    };
    type SettingsMod = {
      clampUiScale: (raw: unknown) => number;
      normalizeWindowMode: (raw: unknown) => string;
    };

    const resUrls = performance.getEntriesByType("resource").map((r) => r.name);
    const findUrl = (re: RegExp, fallback: string): string => {
      const hit = resUrls.find((u) => re.test(u));
      if (hit === undefined) return fallback;
      const u = new URL(hit);
      return `${u.pathname}${u.search}`;
    };

    const cfg = (await import(
      /* @vite-ignore */ findUrl(/\/src\/ui\/shell\/ui_windows_config\.ts(\?|$)/, "/src/ui/shell/ui_windows_config.ts")
    )) as ConfigMod;
    const settings = (await import(
      /* @vite-ignore */ findUrl(/\/src\/ui\/settings\/settings_helpers\.ts(\?|$)/, "/src/ui/settings/settings_helpers.ts")
    )) as SettingsMod;

    const widths: Array<{ vw: number; kind: string; px: number }> = [];
    for (const vw of [720, 1280, 1366, 1499, 1500, 1920, 2560]) {
      for (const kind of ["default_panel", ...expectedKinds]) {
        widths.push({ vw, kind, px: cfg.computePanelDrawerWidthPx(vw, kind) });
      }
    }

    return {
      compactWidth: cfg.UI_COMPACT_WIDTH,
      panelShare: cfg.UI_PANEL_SHARE,
      overrideKeys: Object.keys(cfg.UI_WIDTH_OVERRIDE_KINDS),
      overrideMap: cfg.UI_WIDTH_OVERRIDE_KINDS,
      widths,
      clamps: {
        low: settings.clampUiScale(50),
        floor: settings.clampUiScale(75),
        mid: settings.clampUiScale(112.4),
        high: settings.clampUiScale(190),
        nan: settings.clampUiScale(Number.NaN),
        inf: settings.clampUiScale(Number.POSITIVE_INFINITY),
        str: settings.clampUiScale("125"),
      },
      windowModes: {
        valid: settings.normalizeWindowMode("windowed"),
        invalid: settings.normalizeWindowMode("invalid_mode"),
      },
      badViewportFallback: cfg.computePanelDrawerWidthPx(0, "character"),
      nanViewportFallback: cfg.computePanelDrawerWidthPx(Number.NaN, "character"),
    };
  }, EXPECTED_OVERRIDE_KINDS);

  expect(result.compactWidth).toBe(1500);
  expect(result.panelShare).toBe(0.33);
  expect(result.overrideKeys).toHaveLength(15);
  for (const kind of EXPECTED_OVERRIDE_KINDS) {
    expect(result.overrideKeys, `Missing width override kind ${kind}`).toContain(kind);
    const ratio = result.overrideMap[kind] ?? 0;
    expect(ratio).toBeGreaterThanOrEqual(0.45);
    expect(ratio).toBeLessThanOrEqual(0.70);
  }

  expect(result.clamps.low).toBe(75);
  expect(result.clamps.floor).toBe(75);
  expect(result.clamps.mid).toBe(112);
  expect(result.clamps.high).toBe(150);
  expect(result.clamps.nan).toBe(100);
  expect(result.clamps.inf).toBe(100);
  expect(result.clamps.str).toBe(100);
  expect(result.windowModes.valid).toBe("windowed");
  expect(result.windowModes.invalid).toBe("fullscreen");

  for (const row of result.widths) {
    const minFloor = row.vw < 1500 ? 420 : 440;
    const clearance = row.vw >= 1500 ? 260 : 132;
    const maxAllowed = Math.max(420, row.vw - clearance);
    expect(row.px, `${row.vw}px/${row.kind} below floor`).toBeGreaterThanOrEqual(minFloor);
    expect(row.px, `${row.vw}px/${row.kind} exceeds maxAllowed`).toBeLessThanOrEqual(maxAllowed);
    if (row.kind === "default_panel" && row.vw >= 1500) {
      expect(row.px).toBe(Math.round(Math.min(maxAllowed, Math.max(440, row.vw * 0.33))));
    }
    if (row.kind === "economy" && row.vw >= 1500) {
      expect(row.px).toBe(880);
    }
    if (row.kind === "inventory" && row.vw >= 1500) {
      expect(row.px).toBeLessThanOrEqual(980);
    }
  }
  expect(result.badViewportFallback).toBe(Math.round(1280 * 0.62));
  expect(result.nanViewportFallback).toBe(Math.round(1280 * 0.62));

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});

test("U20 (2/3): --ttd-ui-scale cascades across rosewood shell, drawer, settings modal & persists across reload", async ({
  page,
}) => {
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await bootY200World(page, 1280, 720);

  // Guard RC15-8A-P1-01: `[data-theme="rosewood"]` must NOT reset `--ttd-ui-scale` to 1.
  await openDrawer(page, "character");
  await openSettings(page);

  const bodySizes: number[] = [];
  for (const pct of SCALE_STOPS) {
    await setUiScaleSlider(page, pct);
    const expectedVar = String(pct / 100);
    const expectedBodyPx = 16 * (pct / 100);

    const rootVar = await page.evaluate(() =>
      getComputedStyle(document.documentElement).getPropertyValue("--ttd-ui-scale").trim(),
    );
    expect(rootVar, `root --ttd-ui-scale at ${pct}%`).toBe(expectedVar);

    for (const sel of [
      'main[data-theme="rosewood"]',
      '[data-testid="window-host-drawer"]',
      '[data-testid="settings-modal"]',
    ]) {
      const probe = await readScaleProbe(page, sel);
      expect(probe.present, `${sel} must be mounted at ${pct}%`).toBe(true);
      expect(probe.scaleVar, `${sel} must inherit --ttd-ui-scale=${expectedVar}`).toBe(expectedVar);
      expect(
        Math.abs(probe.bodyVarPx - expectedBodyPx),
        `${sel} --ttd-text-body expected ${expectedBodyPx}px got ${probe.bodyVarPx}px`,
      ).toBeLessThanOrEqual(0.25);
    }

    const modalProbe = await readScaleProbe(page, '[data-testid="settings-modal"]');
    bodySizes.push(modalProbe.bodyVarPx);

    if (pct === 100) {
      const minReadable = await page.evaluate(() => {
        const modal = document.querySelector('[data-testid="settings-modal"]');
        if (!(modal instanceof HTMLElement)) return 0;
        let minPx = 999;
        for (const btn of modal.querySelectorAll("button")) {
          if (!(btn instanceof HTMLElement)) continue;
          const r = btn.getBoundingClientRect();
          if (r.width <= 0 || r.height <= 0) continue;
          const fs = Number.parseFloat(getComputedStyle(btn).fontSize);
          if (Number.isFinite(fs) && fs > 0) minPx = Math.min(minPx, fs);
        }
        return minPx;
      });
      expect(minReadable, "100% scale button font must be >= 11px").toBeGreaterThanOrEqual(10.95);
    }
  }

  for (let i = 1; i < bodySizes.length; i += 1) {
    expect(bodySizes[i], "body font size must grow strictly monotonically with scale").toBeGreaterThan(
      bodySizes[i - 1] ?? 0,
    );
  }

  // Verify persistence in localStorage and rehydration on reload.
  await setUiScaleSlider(page, 125);
  await page.waitForTimeout(150);
  const storedRaw = await page.evaluate((key) => localStorage.getItem(key), SETTINGS_STORAGE_KEY);
  expect(storedRaw, "localStorage must persist settings").not.toBeNull();
  const storedParsed = JSON.parse(storedRaw ?? "{}") as { ui_scale?: number };
  expect(storedParsed.ui_scale).toBe(125);

  await closeSettings(page);
  await page.reload({ waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  await page.waitForFunction(
    () => getComputedStyle(document.documentElement).getPropertyValue("--ttd-ui-scale").trim() === "1.25",
    undefined,
    { timeout: 10_000 },
  );
  const rehydratedMain = await readScaleProbe(page, 'main[data-theme="rosewood"]');
  expect(rehydratedMain.scaleVar).toBe("1.25");
  expect(Math.abs(rehydratedMain.bodyVarPx - 20)).toBeLessThanOrEqual(0.25);

  // Trigger a tooltip card if available and verify scale inheritance reaches body portals too.
  await page.keyboard.press("q");
  const tipCard = page.getByTestId("tooltip-card-0");
  if ((await tipCard.count()) > 0 && (await tipCard.isVisible())) {
    const tipProbe = await readScaleProbe(page, '[data-testid="tooltip-card-0"]');
    expect(tipProbe.scaleVar).toBe("1.25");
  }

  // Reset stored scale to 100% to leave clean state.
  await openSettings(page);
  await setUiScaleSlider(page, 100);
  await closeSettings(page);

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});

test("U20 (3/3): 720p, 1080p & 1440p responsive viewport containment across HUD chrome and drawers", async ({
  page,
}) => {
  // Cumulative SwiftShader runtime across 3 viewports x 10 scale stops x 2 drawers + cleanup exceeds 180s.
  test.setTimeout(300_000);
  const { consoleErrors, webglWarnings, pageErrors } = attachErrorCollectors(page);
  await bootY200World(page, 1280, 720);

  for (const vp of VIEWPORTS) {
    await page.setViewportSize({ width: vp.width, height: vp.height });
    await page.waitForTimeout(150);

    for (const scalePct of vp.scales) {
      await openSettings(page);
      await setUiScaleSlider(page, scalePct);
      await closeSettings(page);
      await page.waitForTimeout(120);

      // Zero horizontal document overflow + HUD chrome fully contained inside viewport.
      const chromeBoxAudit = await page.evaluate(() => {
        const vw = window.innerWidth;
        const vh = window.innerHeight;
        const docOverflow = document.documentElement.scrollWidth - document.documentElement.clientWidth;
        const hudIds = ["top-hud-bar", "map-bottom-bar", "turn-controls"];
        const issues: string[] = [];
        if (docOverflow > 2) {
          issues.push(`doc scrollWidth overflow=${docOverflow}px`);
        }
        for (const id of hudIds) {
          const el = document.querySelector(`[data-testid="${id}"]`);
          if (!(el instanceof HTMLElement)) {
            issues.push(`missing ${id}`);
            continue;
          }
          const r = el.getBoundingClientRect();
          if (r.width <= 0 || r.height <= 0) {
            issues.push(`${id} collapsed (${Math.round(r.width)}x${Math.round(r.height)})`);
          }
          if (r.left < -2 || r.right > vw + 2 || r.top < -2 || r.bottom > vh + 2) {
            issues.push(
              `${id} out-of-bounds rect=[${Math.round(r.left)},${Math.round(r.top)},${Math.round(r.right)},${Math.round(r.bottom)}] vs ${vw}x${vh}`,
            );
          }
        }
        return issues;
      });
      expect(
        chromeBoxAudit,
        `${vp.tag}@${scalePct}% HUD containment failed: ${chromeBoxAudit.join("; ")}`,
      ).toEqual([]);

      // Verify Character (0.62) & Economy (v1 880px desktop / 72% compact) drawer widths match computePanelDrawerWidthPx bounds.
      for (const kind of ["character", "economy"] as const) {
        await openDrawer(page, kind);
        await page.waitForTimeout(120);
        const drawerMetrics = await page.evaluate((k) => {
          const el = document.querySelector('[data-testid="window-host-drawer"]');
          if (!(el instanceof HTMLElement)) return null;
          const r = el.getBoundingClientRect();
          const vw = window.innerWidth;
          const clearance = vw >= 1500 ? 260 : 132;
          const maxAllowed = Math.max(420, vw - clearance);
          let expected: number;
          if (k === "economy") {
            const desired = vw >= 1500 ? 880 : vw >= 1100 ? Math.min(820, Math.max(660, vw * 0.72)) : Math.min(740, Math.max(340, vw - 32));
            expected = Math.round(Math.min(maxAllowed, desired));
          } else {
            const minFloor = vw < 1500 ? 420 : 440;
            expected = Math.round(Math.min(maxAllowed, Math.max(minFloor, vw * 0.62)));
          }
          return {
            width: r.width,
            left: r.left,
            right: r.right,
            bottom: r.bottom,
            vw,
            vh: window.innerHeight,
            expected,
            scrollOverflowX: el.scrollWidth - el.clientWidth,
          };
        }, kind);
        expect(drawerMetrics, `${vp.tag}@${scalePct}%/${kind} drawer missing`).not.toBeNull();
        expect(
          Math.abs((drawerMetrics?.width ?? 0) - (drawerMetrics?.expected ?? 0)),
          `${vp.tag}@${scalePct}%/${kind} drawer width=${drawerMetrics?.width} expected=${drawerMetrics?.expected}`,
        ).toBeLessThanOrEqual(4);
        expect(drawerMetrics?.left ?? -99).toBeGreaterThanOrEqual(-2);
        expect(drawerMetrics?.right ?? 99999).toBeLessThanOrEqual(vp.width + 2);
        expect(drawerMetrics?.bottom ?? 99999).toBeLessThanOrEqual(vp.height + 2);
        expect(drawerMetrics?.scrollOverflowX ?? 99).toBeLessThanOrEqual(2);

        const layoutIssues = await auditLayout(page, ['[data-testid="window-host-drawer"]']);
        const severe = layoutIssues.filter((i) => i.kind === "overflow" || i.kind === "clipped");
        expect(
          severe,
          `${vp.tag}@${scalePct}%/${kind} layout issues: ${severe.map((s) => s.detail).join("; ")}`,
        ).toEqual([]);
      }
    }
  }

  // Close drawer cleanly and restore 100% scale.
  if ((await page.getByTestId("btn-window-close").count()) > 0) {
    await page.getByTestId("btn-window-close").click();
  }
  await openSettings(page);
  await setUiScaleSlider(page, 100);
  await closeSettings(page);

  expect(consoleErrors).toEqual([]);
  expect(pageErrors).toEqual([]);
  expect(webglWarnings).toEqual([]);
});
