#!/usr/bin/env node
/* global process, console */
/**
 * Wave 5 Lane 5C — 3-Browser WASM Smoke & Bundle Budget Verifier.
 *
 * 1. Runs `check_bundle_budget.mjs` and asserts gzip core bundle (JS+CSS+WASM) `<= 20.0 MiB`.
 * 2. Computes the authoritative native `sim-cli post` reference over ALL 85 active gameplay
 *    `SHARED_CORE_DATA_FILES` + `y200_prestate.json` + 4x mortal `run_turn_verb { cultivate }`
 *    (resolving `event_waiting` blockers cleanly via `pending_modal`).
 * 3. Serves built `v2/apps/web/dist/` on `http://127.0.0.1:4176` via `vite preview --port 4176 --strictPort`.
 * 4. Executes every installed Playwright browser (Chromium, Firefox, WebKit) and reports
 *    `skipped_not_installed` honestly unless `--require-all-browsers` is passed.
 * 5. Verifies live Y200 import (`nativeRef.initial.livingText`), deduplicated 85-file data load,
 *    zero HTTP `>= 400`, zero failed requests, zero console/page/WebGL errors, 4-season step
 *    with `event_waiting` modal handling, and native==WASM `sim_hash` equality after every season.
 *
 * Usage: node v2/apps/web/scripts/smoke_3browser_wasm.mjs [--require-all-browsers]
 */
import fs from "node:fs";
import path from "node:path";
import { chromium, firefox, webkit } from "@playwright/test";
import {
  PREVIEW_URL,
  computeNativeReference,
  computeNewGameReference,
  distDir,
  findSimCliPath,
  loadCoreDataFiles,
  probeVitePreviewBundleAssets,
  runBundleBudget,
  startDistFallbackServer,
  startVitePreview,
  stopProcessTree,
  waitForServer,
  y200Path,
} from "./smoke_3browser_helpers.mjs";
import { runBrowserSmoke } from "./smoke_3browser_runner.mjs";

const REQUIRE_ALL_BROWSERS = process.argv.includes("--require-all-browsers");

function checkInstalledBrowsers() {
  const defs = [
    {
      name: "chromium",
      type: chromium,
      launchOptions: {
        headless: true,
        args: [
          "--headless=new",
          "--enable-unsafe-swiftshader",
          "--use-gl=angle",
          "--use-angle=swiftshader-webgl",
        ],
      },
    },
    {
      name: "firefox",
      type: firefox,
      launchOptions: {
        headless: true,
        firefoxUserPrefs: {
          "webgl.force-enabled": true,
          "webgl.disabled": false,
        },
      },
    },
    {
      name: "webkit",
      type: webkit,
      launchOptions: {
        headless: true,
      },
    },
  ];
  return defs.map((def) => {
    let executablePath = "";
    let installed;
    try {
      executablePath = def.type.executablePath();
      installed = executablePath.length > 0 && fs.existsSync(executablePath);
    } catch {
      installed = false;
    }
    return { ...def, executablePath, installed };
  });
}

async function main() {
  if (!fs.existsSync(path.join(distDir, "index.html"))) {
    throw new Error(`Missing built web dist at ${distDir}; run \`pnpm --dir v2 --filter web build\` first.`);
  }
  if (!fs.existsSync(y200Path)) {
    throw new Error(`Missing Y200 fixture at ${y200Path}`);
  }

  const bundleBudget = runBundleBudget();
  const simCliPath = findSimCliPath();
  const { names: coreFileNames, files: coreFiles } = loadCoreDataFiles();
  const y200Text = fs.readFileSync(y200Path, "utf8");
  const newGameRef = computeNewGameReference(simCliPath, coreFiles);
  const nativeRef = await computeNativeReference(simCliPath, coreFiles, y200Text);
  const installedBrowsers = checkInstalledBrowsers();

  const { child: previewProc, getOutput: getPreviewOutput } = startVitePreview();
  let vitePreviewCheck;
  let fallbackServer = null;
  const browserResults = [];
  try {
    await waitForServer(PREVIEW_URL, 20_000);
    vitePreviewCheck = await probeVitePreviewBundleAssets();
    if (!vitePreviewCheck.ok) {
      await stopProcessTree(previewProc);
      fallbackServer = await startDistFallbackServer();
    }
    for (const browserInfo of installedBrowsers) {
      browserResults.push(await runBrowserSmoke(browserInfo, nativeRef, coreFileNames));
    }
  } catch (err) {
    throw new Error(
      `${err instanceof Error ? err.message : String(err)}\nvite preview output:\n${getPreviewOutput()}`,
      { cause: err },
    );
  } finally {
    await stopProcessTree(previewProc);
    if (fallbackServer !== null) {
      await new Promise((resolve) => fallbackServer.close(() => resolve()));
    }
  }

  const tested = browserResults.filter((r) => r.status !== "skipped_not_installed");
  const passed = browserResults.filter((r) => r.status === "pass");
  const failed = browserResults.filter((r) => r.status === "fail");
  const skipped = browserResults.filter((r) => r.status === "skipped_not_installed");

  const browsersOk =
    tested.length > 0 && failed.length === 0 && (!REQUIRE_ALL_BROWSERS || skipped.length === 0);
  const ok = bundleBudget.ok && vitePreviewCheck?.ok === true && browsersOk;
  const summary = {
    ok,
    requireAllBrowsers: REQUIRE_ALL_BROWSERS,
    previewUrl: PREVIEW_URL,
    serverMode: vitePreviewCheck?.ok ? "vite-preview" : "diagnostic-dist-fallback",
    vitePreviewCheck,
    bundleBudget,
    coreDataFilesLoaded: Object.keys(coreFiles).length,
    coreDataFilesExpected: coreFileNames.length,
    newGameReference: newGameRef,
    nativeReference: nativeRef,
    browsersSummary: {
      tested: tested.map((r) => r.browser),
      passed: passed.map((r) => r.browser),
      failed: failed.map((r) => r.browser),
      skippedNotInstalled: skipped.map((r) => r.browser),
    },
    browsersOk,
    browsers: browserResults,
  };

  console.log(JSON.stringify(summary, null, 2));
  if (!ok) process.exit(1);
}

main().catch((err) => {
  console.log(
    JSON.stringify(
      { ok: false, error: err instanceof Error ? err.stack ?? err.message : String(err) },
      null,
      2,
    ),
  );
  process.exit(1);
});
