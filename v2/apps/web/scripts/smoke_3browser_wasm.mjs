#!/usr/bin/env node
/* global process, console, fetch, setTimeout, document, HTMLButtonElement */
/**
 * Wave 5 Lane 5C — 3-Browser WASM Smoke & Bundle Budget Verifier.
 *
 * 1. Runs `check_bundle_budget.mjs` and asserts gzip core bundle (JS+CSS+WASM) `<= 5.0 MiB`.
 * 2. Computes the authoritative native `sim-cli post` reference over ALL 85 active gameplay
 *    `SHARED_CORE_DATA_FILES` + `y200_prestate.json` + 4x `pass_season { observer_only: true }`,
 *    and verifies `new_game` spawns a full world (>= 5,000 living, >= 50 sects, >= 705 provinces).
 * 3. Serves built `v2/apps/web/dist/` on `http://127.0.0.1:4176` via `vite preview --port 4176 --strictPort`
 *    (zero conflict with Lane 5A/5B ports; torn down cleanly in `finally:`).
 * 4. Checks which Playwright browser binaries (Chromium, Firefox, WebKit) are installed locally.
 *    Executes every installed browser and honestly reports `skipped_not_installed` for any
 *    missing browser binary without faking a pass.
 * 5. For each tested browser: verifies live Y200 import (`5,112` living), 4-season `pass_season`
 *    step, native==WASM `sim_hash` equality at Y200 and after every season, and `0` console,
 *    page, or WebGL errors.
 *
 * Usage: node v2/apps/web/scripts/smoke_3browser_wasm.mjs
 */
import { spawn, spawnSync } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { chromium, firefox, webkit } from "@playwright/test";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const webRoot = path.resolve(__dirname, "..");
const v2Root = path.resolve(webRoot, "../..");
const repoRoot = path.resolve(v2Root, "..");
const distDir = path.join(webRoot, "dist");
const bundleBudgetScript = path.join(__dirname, "check_bundle_budget.mjs");
const sharedSessionPath = path.join(webRoot, "src", "ui", "shell", "shared_session.ts");
const dataDir = path.join(repoRoot, "assets", "data");
const y200Path = path.join(v2Root, "tests", "sim-oracle-tests", "fixtures", "y200_prestate.json");

const PREVIEW_PORT = 4176;
const PREVIEW_URL = `http://127.0.0.1:${PREVIEW_PORT}`;
const SEASON_NAMES = ["Spring", "Summer", "Autumn", "Winter"];
const SEASONS_TO_STEP = 4;

const WEBGL_ERROR_RE = /webgl|three\.webgl|shader error|gl_invalid|context lost/i;
const BENIGN_SWIFTSHADER_PERF_RE =
  /GL Driver Message \(OpenGL, Performance, .*GPU stall due to ReadPixels/i;

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function formatYearSeason(year, season) {
  const name = SEASON_NAMES[((Math.trunc(season) % 4) + 4) % 4] ?? "Spring";
  return `${name}, year ${year}`;
}

function runBundleBudget() {
  const res = spawnSync(process.execPath, [bundleBudgetScript], {
    cwd: webRoot,
    encoding: "utf8",
    timeout: 60_000,
  });
  const stdout = res.stdout ?? "";
  const match = /Core Total:\s+raw=([\d.]+) MiB\s+gzip=([\d.]+) MiB\s+budget=([\d.]+) MiB/.exec(stdout);
  const coreRawMiB = match ? Number.parseFloat(match[1]) : null;
  const coreGzipMiB = match ? Number.parseFloat(match[2]) : null;
  const budgetMiB = match ? Number.parseFloat(match[3]) : 5.0;
  return {
    ok: res.status === 0 && coreGzipMiB !== null && coreGzipMiB <= budgetMiB,
    exitCode: res.status,
    coreRawMiB,
    coreGzipMiB,
    budgetMiB,
    stderr: res.status === 0 ? "" : (res.stderr ?? "").trim(),
  };
}

function findSimCliPath() {
  const exe = process.platform === "win32" ? "sim-cli.exe" : "sim-cli";
  const candidates = [];
  if (process.env["CARGO_TARGET_DIR"]) {
    const raw = process.env["CARGO_TARGET_DIR"];
    const base = path.isAbsolute(raw) ? raw : path.resolve(repoRoot, raw);
    candidates.push(path.join(base, "release", exe));
    candidates.push(path.join(base, "debug", exe));
  }
  candidates.push(path.join(v2Root, "target", "release", exe));
  candidates.push(path.join(v2Root, "target", "debug", exe));
  for (const slot of ["slot-0", "slot-1", "slot-2"]) {
    candidates.push(path.join(v2Root, ".targets", slot, "release", exe));
    candidates.push(path.join(v2Root, ".targets", slot, "debug", exe));
  }
  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) {
      return candidate;
    }
  }
  throw new Error(
    `Could not locate built sim-cli binary in CARGO_TARGET_DIR, v2/target, or v2/.targets/slot-{0,1,2}`,
  );
}

const EXPECTED_ACTIVE_DATA_FILES = 85;
const EXCLUDED_NON_GAMEPLAY_FILES = new Set([
  "services_llm.json",
  "events_prompts.json",
  "combat_rating_workers.json",
]);

function loadCoreDataFiles() {
  const src = fs.readFileSync(sharedSessionPath, "utf8");
  const blockMatch = /export const SHARED_CORE_DATA_FILES\s*=\s*\[([\s\S]*?)\]\s*as const/.exec(src);
  if (!blockMatch) {
    throw new Error(`Could not parse SHARED_CORE_DATA_FILES from ${sharedSessionPath}`);
  }
  const names = [...blockMatch[1].matchAll(/"([^"]+\.json)"/g)].map((m) => m[1]);
  if (names.length !== EXPECTED_ACTIVE_DATA_FILES) {
    throw new Error(
      `Expected ${EXPECTED_ACTIVE_DATA_FILES} active gameplay files in SHARED_CORE_DATA_FILES, got ${names.length}`,
    );
  }
  for (const excluded of EXCLUDED_NON_GAMEPLAY_FILES) {
    if (names.includes(excluded)) {
      throw new Error(`Excluded non-gameplay file ${excluded} must not appear in SHARED_CORE_DATA_FILES`);
    }
  }
  const files = {};
  for (const name of names) {
    const fp = path.join(dataDir, name);
    if (!fs.existsSync(fp)) {
      throw new Error(`Missing active gameplay data file: ${fp}`);
    }
    files[name] = fs.readFileSync(fp, "utf8");
  }
  return { names, files };
}

function computeNewGameReference(simCliPath, coreFiles) {
  const reqs = [
    JSON.stringify({
      kind: "command",
      command: { kind: "load_game_data_files", files: coreFiles },
      locale: "en",
    }),
    JSON.stringify({
      kind: "command",
      command: {
        kind: "new_game",
        seed: "11",
        name: "Smoke Test",
        origin_id: "",
        root_id: "",
        observer_start: false,
        storyteller_preset: "",
      },
      locale: "en",
    }),
    JSON.stringify({
      kind: "view",
      view: { kind: "world_summary" },
      locale: "en",
    }),
  ];
  const res = spawnSync(simCliPath, ["post"], {
    cwd: v2Root,
    input: `${reqs.join("\n")}\n`,
    encoding: "utf8",
    maxBuffer: 256 * 1024 * 1024,
    timeout: 180_000,
  });
  if (res.error || res.status !== 0) {
    throw new Error(
      `sim-cli new_game post failed (status=${res.status}): ${res.error?.message ?? res.stderr ?? ""}`,
    );
  }
  const lines = (res.stdout ?? "")
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0);
  if (lines.length !== reqs.length) {
    throw new Error(`sim-cli new_game returned ${lines.length} replies, expected ${reqs.length}`);
  }
  const loadReply = JSON.parse(lines[0]);
  const ngReply = JSON.parse(lines[1]);
  const sum = JSON.parse(lines[2]);
  if (loadReply.kind === "error" || loadReply.kind === "sim_fault") {
    throw new Error(`sim-cli load_game_data_files failed: ${lines[0]}`);
  }
  if (ngReply.kind === "error" || ngReply.kind === "sim_fault") {
    throw new Error(`sim-cli new_game failed: ${lines[1]}`);
  }
  if (sum.kind !== "world_summary") {
    throw new Error(`Unexpected new_game world_summary reply: ${lines[2]}`);
  }
  if (sum.active_json_count < EXPECTED_ACTIVE_DATA_FILES) {
    throw new Error(
      `new_game active_json_count expected >= ${EXPECTED_ACTIVE_DATA_FILES}, got ${sum.active_json_count}`,
    );
  }
  if (sum.living_count < 5000 || sum.sect_count < 50 || sum.province_count < 705) {
    throw new Error(
      `new_game stub world detected: living=${sum.living_count} sects=${sum.sect_count} provinces=${sum.province_count}`,
    );
  }
  return {
    activeJsonCount: sum.active_json_count,
    livingCount: sum.living_count,
    sectCount: sum.sect_count,
    provinceCount: sum.province_count,
    placeCount: sum.place_count,
  };
}

function computeNativeReference(simCliPath, coreFiles, y200Text) {
  const reqs = [
    JSON.stringify({
      kind: "command",
      command: { kind: "load_game_data_files", files: coreFiles },
      locale: "en",
    }),
    JSON.stringify({
      kind: "command",
      command: { kind: "import_godot_json", json: y200Text },
      locale: "en",
    }),
    JSON.stringify({
      kind: "view",
      view: { kind: "world_summary" },
      locale: "en",
    }),
  ];
  for (let i = 0; i < SEASONS_TO_STEP; i += 1) {
    reqs.push(
      JSON.stringify({
        kind: "command",
        command: { kind: "pass_season", observer_only: true },
        locale: "en",
      }),
    );
    reqs.push(
      JSON.stringify({
        kind: "view",
        view: { kind: "world_summary" },
        locale: "en",
      }),
    );
  }

  const res = spawnSync(simCliPath, ["post"], {
    cwd: v2Root,
    input: `${reqs.join("\n")}\n`,
    encoding: "utf8",
    maxBuffer: 256 * 1024 * 1024,
    timeout: 180_000,
  });
  if (res.error || res.status !== 0) {
    throw new Error(
      `sim-cli post failed (status=${res.status}): ${res.error?.message ?? res.stderr ?? ""}`,
    );
  }
  const lines = (res.stdout ?? "")
    .split(/\r?\n/)
    .map((l) => l.trim())
    .filter((l) => l.length > 0);
  if (lines.length !== reqs.length) {
    throw new Error(`sim-cli post returned ${lines.length} replies, expected ${reqs.length}`);
  }

  const summaries = [];
  for (let i = 0; i < lines.length; i += 1) {
    const reqObj = JSON.parse(reqs[i]);
    const parsed = JSON.parse(lines[i]);
    if (parsed.kind === "error" || parsed.kind === "sim_fault") {
      throw new Error(`sim-cli error at command #${i}: ${lines[i]}`);
    }
    if (reqObj.kind === "view" && parsed.kind === "world_summary") {
      summaries.push({
        year: parsed.year,
        season: parsed.season,
        yearSeason: formatYearSeason(parsed.year, parsed.season),
        livingCount: parsed.living_count,
        livingText: Number(parsed.living_count).toLocaleString("en-US"),
        provinceCount: parsed.province_count,
        sectCount: parsed.sect_count,
        simHash: String(parsed.sim_hash),
        dataLoaded: parsed.data_loaded,
        activeJsonCount: parsed.active_json_count,
      });
    }
  }
  if (summaries.length !== SEASONS_TO_STEP + 1) {
    throw new Error(`Expected ${SEASONS_TO_STEP + 1} world_summary replies, got ${summaries.length}`);
  }
  if (summaries[0].activeJsonCount < EXPECTED_ACTIVE_DATA_FILES) {
    throw new Error(
      `Native Y200 active_json_count expected >= ${EXPECTED_ACTIVE_DATA_FILES}, got ${summaries[0].activeJsonCount}`,
    );
  }
  if (summaries[0].livingCount !== 5112) {
    throw new Error(`Native Y200 living_count expected 5112, got ${summaries[0].livingCount}`);
  }
  return {
    simCliPath,
    initial: summaries[0],
    seasons: summaries.slice(1),
  };
}

function startVitePreview() {
  const viteBin = path.join(webRoot, "node_modules", "vite", "bin", "vite.js");
  if (!fs.existsSync(viteBin)) {
    throw new Error(`Missing vite CLI entry at ${viteBin}`);
  }
  const child = spawn(
    process.execPath,
    [viteBin, "preview", "--host", "127.0.0.1", "--port", String(PREVIEW_PORT), "--strictPort"],
    {
      cwd: webRoot,
      stdio: ["ignore", "pipe", "pipe"],
    },
  );
  let output = "";
  child.stdout.on("data", (c) => {
    output += String(c);
  });
  child.stderr.on("data", (c) => {
    output += String(c);
  });
  return { child, getOutput: () => output };
}

async function waitForServer(url, timeoutMs) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      const res = await fetch(url);
      if (res.ok) {
        return;
      }
    } catch {
      // Wait for vite preview socket.
    }
    await sleep(150);
  }
  throw new Error(`Timed out waiting for vite preview at ${url}`);
}

async function stopProcessTree(child) {
  if (!child || child.exitCode !== null) {
    return;
  }
  try {
    child.kill("SIGTERM");
  } catch {
    // Already exited.
  }
  const deadline = Date.now() + 2000;
  while (child.exitCode === null && Date.now() < deadline) {
    await sleep(100);
  }
  if (child.exitCode === null && process.platform === "win32" && child.pid) {
    spawnSync("taskkill", ["/PID", String(child.pid), "/T", "/F"], { stdio: "ignore" });
  }
}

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

async function runBrowserSmoke(browserInfo, nativeRef, coreFileCount) {
  if (!browserInfo.installed) {
    return {
      browser: browserInfo.name,
      status: "skipped_not_installed",
      executablePath: browserInfo.executablePath || null,
      reason: `Playwright ${browserInfo.name} binary not installed locally`,
    };
  }

  const startedAt = Date.now();
  const consoleErrors = [];
  const pageErrors = [];
  const webglWarnings = [];
  let browser = null;
  let coreDataResponses = 0;

  try {
    browser = await browserInfo.type.launch(browserInfo.launchOptions);
    const context = await browser.newContext({ viewport: { width: 1280, height: 720 } });
    const page = await context.newPage();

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
    page.on("pageerror", (err) => {
      pageErrors.push(err.message);
    });
    page.on("response", (res) => {
      const url = res.url();
      if (url.includes("/assets/data/") && url.endsWith(".json") && res.ok()) {
        coreDataResponses += 1;
      }
    });

    await page.goto(PREVIEW_URL, { waitUntil: "domcontentloaded", timeout: 30_000 });

    // Wait for WASM Worker handshake and all 85 active gameplay JSON fetches.
    // HudOverlaysMount no longer auto-imports Y200 during `boot_empty`.
    await page.waitForFunction(
      () => {
        const tr = document.querySelector('[data-testid="stat-transport"]')?.textContent?.trim();
        const hash = document.querySelector('[data-testid="stat-sim-hash"]')?.textContent?.trim();
        const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
        const btn = document.querySelector('[data-testid="btn-import-y200"]');
        const readyToImport = btn instanceof HTMLButtonElement && !btn.disabled;
        const alreadyLoaded = living === "5,112";
        return (
          tr === "wasm-worker" &&
          typeof hash === "string" &&
          hash.length > 0 &&
          hash !== "—" &&
          (readyToImport || alreadyLoaded)
        );
      },
      { timeout: 45_000 },
    );

    // Wait for the batched 85-file data fetches triggered by useWorldSession to settle.
    const dataDeadline = Date.now() + 45_000;
    while (coreDataResponses < coreFileCount && Date.now() < dataDeadline) {
      await sleep(100);
    }
    await sleep(300);

    // Trigger Y200 import only if background auto-import hasn't already finished.
    // Atomic evaluate avoids racing TopHudBar unmounting btn-import-y200 mid-click.
    await page.evaluate(() => {
      const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
      const btn = document.querySelector('[data-testid="btn-import-y200"]');
      if (living !== "5,112" && btn instanceof HTMLButtonElement && !btn.disabled) {
        btn.click();
      }
    });
    await page.waitForFunction(
      () => {
        const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
        const btn = document.querySelector('[data-testid="btn-next-season"]');
        return living === "5,112" && btn instanceof HTMLButtonElement && !btn.disabled;
      },
      { timeout: 45_000 },
    );

    const readHud = async () =>
      page.evaluate(() => ({
        transport: document.querySelector('[data-testid="stat-transport"]')?.textContent?.trim() ?? "",
        yearSeason:
          document.querySelector('[data-testid="stat-year-season"]')?.textContent?.trim() ?? "",
        living: document.querySelector('[data-testid="stat-living"]')?.textContent?.trim() ?? "",
        provinces:
          document.querySelector('[data-testid="stat-provinces"]')?.textContent?.trim() ?? "",
        sects: document.querySelector('[data-testid="stat-sects"]')?.textContent?.trim() ?? "",
        simHash: document.querySelector('[data-testid="stat-sim-hash"]')?.textContent?.trim() ?? "",
        ledgerGap:
          document.querySelector('[data-testid="stat-ledger-gap"]')?.textContent?.trim() ?? "",
      }));

    const initialHud = await readHud();
    const initialMatch =
      initialHud.living === "5,112" &&
      initialHud.yearSeason === nativeRef.initial.yearSeason &&
      initialHud.simHash === nativeRef.initial.simHash;

    // Step 4 seasons via live UI TurnControls (`pass_season { observer_only: true }`).
    const seasonChecks = [];
    let prevYearSeason = initialHud.yearSeason;
    for (let i = 0; i < SEASONS_TO_STEP; i += 1) {
      const expected = nativeRef.seasons[i];
      await page.locator('[data-testid="btn-next-season"]').click();
      await page.waitForFunction(
        (prev) => {
          const ys = document.querySelector('[data-testid="stat-year-season"]')?.textContent?.trim();
          const btn = document.querySelector('[data-testid="btn-next-season"]');
          return ys && ys !== prev && btn instanceof HTMLButtonElement && !btn.disabled;
        },
        prevYearSeason,
        { timeout: 30_000 },
      );
      // Let React commit updated summary hash on the same tick.
      await sleep(100);
      const hud = await readHud();
      prevYearSeason = hud.yearSeason;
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

    const allSeasonsMatch = seasonChecks.every(
      (c) => c.hashMatch && c.yearSeasonMatch && c.livingMatch,
    );
    const errorsClean =
      consoleErrors.length === 0 && pageErrors.length === 0 && webglWarnings.length === 0;
    const passed = initialMatch && allSeasonsMatch && errorsClean;

    return {
      browser: browserInfo.name,
      status: passed ? "pass" : "fail",
      executablePath: browserInfo.executablePath,
      elapsedMs: Date.now() - startedAt,
      coreDataResponses,
      initial: {
        expected: nativeRef.initial,
        actual: initialHud,
        match: initialMatch,
      },
      seasons: seasonChecks,
      consoleErrors,
      pageErrors,
      webglWarnings,
    };
  } catch (err) {
    return {
      browser: browserInfo.name,
      status: "fail",
      executablePath: browserInfo.executablePath,
      elapsedMs: Date.now() - startedAt,
      error: err instanceof Error ? err.stack ?? err.message : String(err),
      consoleErrors,
      pageErrors,
      webglWarnings,
    };
  } finally {
    if (browser !== null) {
      await browser.close();
    }
  }
}

const ASSET_MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".mjs": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".svg": "image/svg+xml",
  ".ogg": "audio/ogg",
  ".mp3": "audio/mpeg",
  ".wav": "audio/wav",
  ".ttf": "font/ttf",
  ".otf": "font/otf",
  ".woff2": "font/woff2",
};

async function probeVitePreviewBundleAssets() {
  const indexRes = await fetch(PREVIEW_URL);
  if (!indexRes.ok) {
    return {
      ok: false,
      indexStatus: indexRes.status,
      failedAsset: "/",
      assetStatus: indexRes.status,
      rootCause: `vite preview returned HTTP ${indexRes.status} for /`,
    };
  }
  const html = await indexRes.text();
  const assetRefs = [...html.matchAll(/(?:src|href)="(\/assets\/[^"]+)"/g)].map((m) => m[1]);
  const checked = [];
  for (const ref of assetRefs) {
    const r = await fetch(`${PREVIEW_URL}${ref}`);
    checked.push({ asset: ref, status: r.status });
    if (!r.ok) {
      return {
        ok: false,
        indexStatus: indexRes.status,
        failedAsset: ref,
        assetStatus: r.status,
        checked,
        rootCause:
          "v2/apps/web/vite.config.ts serveRepoAssetsPlugin intercepts /assets/* without checking dist/assets/ first (unlike Electron main/index.ts)",
      };
    }
  }
  return { ok: true, indexStatus: indexRes.status, checked };
}

function startDistFallbackServer() {
  const server = http.createServer((req, res) => {
    const rawUrl = req.url ?? "/";
    let pathname;
    try {
      pathname = decodeURIComponent(rawUrl.split("?")[0] ?? "/");
    } catch {
      res.writeHead(400);
      res.end("Bad Request");
      return;
    }
    let filePath = null;
    if (pathname === "/fixtures/y200_prestate.json") {
      filePath = y200Path;
    } else {
      const distCandidate = path.resolve(distDir, (pathname === "/" ? "index.html" : pathname).replace(/^\/+/, ""));
      if (
        (distCandidate === distDir || distCandidate.startsWith(distDir + path.sep)) &&
        fs.existsSync(distCandidate) &&
        fs.statSync(distCandidate).isFile()
      ) {
        filePath = distCandidate;
      } else if (pathname.startsWith("/assets/")) {
        const assetCandidate = path.resolve(
          path.join(repoRoot, "assets"),
          pathname.slice("/assets/".length).replace(/^\/+/, ""),
        );
        const assetsRoot = path.join(repoRoot, "assets");
        if (
          (assetCandidate === assetsRoot || assetCandidate.startsWith(assetsRoot + path.sep)) &&
          fs.existsSync(assetCandidate) &&
          fs.statSync(assetCandidate).isFile()
        ) {
          filePath = assetCandidate;
        }
      }
    }
    if (!filePath) {
      res.writeHead(404);
      res.end("Not Found");
      return;
    }
    const ext = path.extname(filePath).toLowerCase();
    const stat = fs.statSync(filePath);
    res.writeHead(200, {
      "Content-Type": ASSET_MIME_TYPES[ext] ?? "application/octet-stream",
      "Content-Length": stat.size,
    });
    fs.createReadStream(filePath).pipe(res);
  });
  return new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(PREVIEW_PORT, "127.0.0.1", () => resolve(server));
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
  const nativeRef = computeNativeReference(simCliPath, coreFiles, y200Text);
  const installedBrowsers = checkInstalledBrowsers();

  const { child: previewProc, getOutput: getPreviewOutput } = startVitePreview();
  let vitePreviewCheck;
  let fallbackServer = null;
  const browserResults = [];
  try {
    await waitForServer(PREVIEW_URL, 20_000);
    vitePreviewCheck = await probeVitePreviewBundleAssets();
    if (!vitePreviewCheck.ok) {
      // Tear down broken vite preview and still execute real built dist/ WASM parity on port 4176
      // (mirroring Electron main/index.ts dist/ -> assets/ lookup) while keeping overall ok=false.
      await stopProcessTree(previewProc);
      fallbackServer = await startDistFallbackServer();
    }
    for (const browserInfo of installedBrowsers) {
      browserResults.push(await runBrowserSmoke(browserInfo, nativeRef, Object.keys(coreFiles).length));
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

  const browsersOk = tested.length > 0 && failed.length === 0;
  const ok = bundleBudget.ok && vitePreviewCheck?.ok === true && browsersOk;
  const summary = {
    ok,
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
  if (!ok) {
    process.exit(1);
  }
}

main().catch((err) => {
  console.log(
    JSON.stringify(
      {
        ok: false,
        error: err instanceof Error ? err.stack ?? err.message : String(err),
      },
      null,
      2,
    ),
  );
  process.exit(1);
});
