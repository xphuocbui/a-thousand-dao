#!/usr/bin/env node
/* global process, console */
/**
 * Real-GPU Desktop Process-Tree RSS Measurement Harness.
 *
 * Launches the unpacked packaged Electron app with real GPU (NO SwiftShader / NO `--disable-gpu`),
 * loads the packaged `resources/fixtures/y200_prestate.*`, exercises
 * Map -> Dao Do -> Fight -> Character -> Sect (+ 8 live ticks -> Fight), captures per-process
 * WorkingSet / PeakWorkingSet64 / PrivateMemorySize64 via `win-process-rss.mjs`, and asserts
 * total tree RSS <= 1,400 MiB (vs v1 1,637.93 MiB).
 *
 * Usage: node v2/apps/desktop/scripts/measure_desktop_rss.mjs [--out <path>]
 */
import { spawn, spawnSync } from "node:child_process";
import crypto from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  CdpClient,
  clickTestId,
  openRailWindow,
  sleep,
  waitForAppReady,
  waitForCdpPortFromStderr,
  waitForCdpTarget,
  waitSelector,
} from "./cdp-client.mjs";
import { resolvePackedPaths } from "./packed-paths.mjs";
import {
  RSS_BUDGET_MIB,
  SEASONS_TO_TICK,
  SOFTWARE_GPU_RE,
  appendTail,
  readExplicitCdpPort,
  recordRssSample,
  stepOneSeasonWithModals,
  waitCanvasMounted,
  waitElectronReadyAndProbeGpu,
  writeReportAtomic,
} from "./rss-flow-helpers.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");
const packedPaths = resolvePackedPaths(desktopRoot);
const exePath = packedPaths.exePath;
const packagedY200Path = packedPaths.y200FixturePath;

function resolveReportPath() {
  const outIdx = process.argv.indexOf("--out");
  if (
    outIdx >= 0 &&
    typeof process.argv[outIdx + 1] === "string" &&
    process.argv[outIdx + 1].length > 0
  ) {
    return path.resolve(process.argv[outIdx + 1]);
  }
  return packedPaths.rssReportPath;
}

async function main() {
  // Default to non-zero exit until a PASS report is atomically persisted on disk.
  process.exitCode = 1;
  const reportPath = resolveReportPath();
  const runId = `${Date.now()}-${process.pid}-${crypto.randomUUID()}`;

  if (!fs.existsSync(exePath)) {
    const msg = `Packaged executable missing: ${exePath}. Run \`pnpm --dir v2 --filter desktop pack:dir\` first.`;
    writeReportAtomic(reportPath, {
      ok: false,
      runId,
      writtenAt: new Date().toISOString(),
      budgetMiB: RSS_BUDGET_MIB,
      error: msg,
      samples: [],
    });
    throw new Error(msg);
  }
  if (!fs.existsSync(packagedY200Path)) {
    const msg = `Packaged Y200 fixture missing: ${packagedY200Path}. Re-run \`node scripts/pack-dir.mjs --with-smoke-fixtures\`.`;
    writeReportAtomic(reportPath, {
      ok: false,
      runId,
      writtenAt: new Date().toISOString(),
      budgetMiB: RSS_BUDGET_MIB,
      error: msg,
      samples: [],
    });
    throw new Error(msg);
  }

  const explicitPort = readExplicitCdpPort();
  const launchPortArg =
    explicitPort !== null ? `--remote-debugging-port=${explicitPort}` : "--remote-debugging-port=0";
  const userDataDir = fs.mkdtempSync(path.join(os.tmpdir(), "ttd-v2-rss-"));

  // Do NOT set TTD_Y200_FIXTURE so packaged builds honestly load resources/fixtures/y200_prestate.ttd2.
  const env = { ...process.env };
  delete env["ELECTRON_RUN_AS_NODE"];
  delete env["TTD_Y200_FIXTURE"];
  env["TTD_USER_DATA_DIR"] = userDataDir;
  env["TTD_ALLOW_PACKAGED_SMOKE"] = "1";

  console.log(`[rss] launching packaged Electron (REAL GPU, ${launchPortArg}): ${exePath}`);
  const child = spawn(exePath, [launchPortArg], {
    cwd: path.dirname(exePath),
    env,
    stdio: ["ignore", "pipe", "pipe"],
  });

  let childStdout = "";
  let childStderr = "";
  child.stdout.on("data", (chunk) => {
    childStdout = appendTail(childStdout, chunk);
  });
  child.stderr.on("data", (chunk) => {
    childStderr = appendTail(childStderr, chunk);
  });

  const samples = [];
  const consoleErrors = [];
  const pageErrors = [];
  let gpuInfo = null;
  let cdp = null;
  let reportWritten = false;
  let runError = null;
  let cleanupDone = false;

  const childExitPromise = new Promise((_resolve, reject) => {
    child.once("error", (err) => {
      if (cleanupDone) return;
      cdp?.close("Electron child process error");
      reject(
        new Error(`Electron process error: ${err instanceof Error ? err.message : String(err)}`),
      );
    });
    child.once("exit", (code, signal) => {
      if (cleanupDone) return;
      cdp?.close(`Electron exited early (code=${code}, signal=${signal})`);
      reject(
        new Error(
          `Electron exited prematurely (code=${code}, signal=${signal ?? "none"})` +
            (childStderr.trim().length > 0 ? `\nstderr tail:\n${childStderr.slice(-2000)}` : ""),
        ),
      );
    });
  });

  const measureFlow = async () => {
    const debugPort =
      explicitPort !== null
        ? explicitPort
        : await waitForCdpPortFromStderr(() => childStderr, 30_000);
    const target = await waitForCdpTarget(debugPort, 30_000);
    cdp = new CdpClient(target.webSocketDebuggerUrl, (method, params) => {
      if (method === "Runtime.consoleAPICalled" && params?.type === "error") {
        const text = (params.args ?? []).map((a) => a.value ?? a.description ?? "").join(" ");
        consoleErrors.push(text || "console.error");
      } else if (method === "Runtime.exceptionThrown") {
        pageErrors.push(params?.exceptionDetails?.text || "uncaught exception");
      } else if (method === "Log.entryAdded" && params?.entry?.level === "error") {
        const src = params.entry.source ? `[${params.entry.source}] ` : "";
        consoleErrors.push(`${src}${params.entry.text || "browser log error"}`);
      }
    });
    await cdp.send("Runtime.enable").catch(() => undefined);
    await cdp.send("Log.enable").catch(() => undefined);
    await waitForAppReady(cdp, 30_000);
    const probe = await waitElectronReadyAndProbeGpu(cdp);
    gpuInfo = probe.gpuInfo;
    const displayInfo = probe.displayInfo;
    console.log(`[rss] WebGL GPU: vendor="${gpuInfo.vendor}" renderer="${gpuInfo.renderer}"`);
    const exeBuildTime = fs.statSync(exePath).mtime.toISOString();
    console.log(
      `[rss] display: ${displayInfo.innerWidth}x${displayInfo.innerHeight} dpr=${displayInfo.dpr} canvas=${displayInfo.canvasWidth}x${displayInfo.canvasHeight}`,
    );

    const record = (phase) => recordRssSample(cdp, child.pid, samples, phase);
    await record("boot_empty");

    // Verify opening Game Menu from empty boot does NOT auto-import Y200.
    await clickTestId(cdp, "btn-open-game-menu");
    await waitSelector(cdp, '[data-testid="overlay-game_menu"]', 10_000);
    await sleep(600);
    const livingAfterMenu = await cdp.eval(
      `document.querySelector('[data-testid="stat-living"]')?.textContent?.trim() ?? "—"`,
    );
    await record("game_menu_from_empty");
    const emptyMenuClean = livingAfterMenu === "—" || livingAfterMenu === "0";
    if (!emptyMenuClean) {
      console.error(
        `[rss] FAIL: opening Game Menu from empty boot imported world (living=${livingAfterMenu})`,
      );
    }
    await clickTestId(cdp, "btn-game-menu-resume");
    await cdp.eval(`
      (async () => {
        const end = Date.now() + 5000;
        while (Date.now() < end && document.querySelector('[data-testid="overlay-game_menu"]')) {
          await new Promise((r) => setTimeout(r, 80));
        }
        if (document.querySelector('[data-testid="overlay-game_menu"]')) {
          throw new Error("overlay-game_menu did not close after clicking btn-game-menu-resume");
        }
      })()
    `);
    await sleep(250);

    // Import Y200 world save on Map only if not already loaded.
    await cdp.eval(`
      (() => {
        const living = document.querySelector('[data-testid="stat-living"]')?.textContent?.trim();
        if (living && living !== "—" && living !== "0") return false;
        const el = document.querySelector('[data-testid="btn-import-y200"]');
        if (!el) throw new Error('Missing data-testid="btn-import-y200" while world empty');
        el.click();
        return true;
      })()
    `);
    await cdp.eval(`
      (async () => {
        const end = Date.now() + 60000;
        while (Date.now() < end) {
          const living = document.querySelector('[data-testid="stat-living"]');
          if (living && living.textContent && living.textContent.trim() !== "—" && living.textContent.trim() !== "0") {
            return living.textContent.trim();
          }
          await new Promise((r) => setTimeout(r, 150));
        }
        throw new Error("Timed out waiting for Y200 import living count");
      })()
    `);
    await sleep(1200);
    await record("map_y200");

    // Map -> Dao Do (8,066 nodes / 8,933 edges)
    await openRailWindow(cdp, "dao_do");
    await waitSelector(cdp, '[data-testid="dao-do-screen"]', 30_000);
    const daoDoRendered = await waitCanvasMounted(
      cdp,
      '[data-testid="dao-do-screen"]',
      `(() => { const s = window.__ttdDaoDoStats?.(); return s && s.render?.mounted && s.atlasReady === true; })()`,
      15_000,
    );
    await sleep(800);
    await record("dao_do");

    await clickTestId(cdp, "btn-fullscreen-back");
    await sleep(500);

    const waitFightReady = async () => {
      await waitSelector(cdp, '[data-testid="fight-screen"]', 30_000);
      await cdp.eval(`
        (async () => {
          const end = Date.now() + 60000;
          while (Date.now() < end && document.querySelector('[data-testid="fight-loading"]')) {
            await new Promise((r) => setTimeout(r, 120));
          }
        })()
      `);
      return waitCanvasMounted(
        cdp,
        '[data-testid="fight-screen"]',
        `(() => { const s = window.__ttdFightStats?.(); return s && s.render?.mounted && s.info?.durationMs > 0; })()`,
        25_000,
      );
    };
    await openRailWindow(cdp, "fight");
    const fightRendered = await waitFightReady();
    await sleep(800);
    await record("fight");

    await cdp.eval(`
      (() => {
        const btn = document.querySelector('[data-testid="btn-fullscreen-back"]')
          || document.querySelector('[data-testid="btn-fight-back-map"]')
          || document.querySelector('[data-testid="btn-window-close"]');
        if (!btn) throw new Error("Missing close button on fight screen");
        btn.click();
      })()
    `);
    await cdp.eval(`
      (async () => {
        const end = Date.now() + 5000;
        while (Date.now() < end && document.querySelector('[data-testid="fight-screen"]')) {
          await new Promise((r) => setTimeout(r, 80));
        }
        if (document.querySelector('[data-testid="fight-screen"]')) {
          throw new Error("fight-screen did not close");
        }
      })()
    `);
    await sleep(400);

    await openRailWindow(cdp, "character");
    await waitSelector(cdp, '[data-testid="character-name"]', 25_000);
    await sleep(800);
    await record("character");

    await openRailWindow(cdp, "sect");
    await waitSelector(cdp, '[data-testid="sect-name"]', 25_000);
    const sectRendered = await cdp.eval(
      `Boolean(document.querySelector('[data-testid="sect-name"]') && (document.querySelector('[data-testid="sect-name"]')?.textContent?.trim()?.length ?? 0) > 0)`,
    );
    await sleep(800);
    await record("sect");

    let seasonsTicked = 0;
    await stepOneSeasonWithModals(cdp);
    seasonsTicked += 1;
    await sleep(600);
    await record("sect_step1");

    for (let s = 1; s < SEASONS_TO_TICK; s += 1) {
      await stepOneSeasonWithModals(cdp);
      seasonsTicked += 1;
    }
    await sleep(800);
    await record("sect_step8");

    await openRailWindow(cdp, "fight");
    const fightAfter8Rendered = await waitFightReady();
    await sleep(800);
    await record("fight_after8");

    const peakSample = samples.reduce(
      (best, s) => (s.totalMiB > best.totalMiB ? s : best),
      samples[0],
    );
    const maxProcessTreePeakMiB = samples.reduce(
      (max, s) => Math.max(max, Number(s.peakWorkingSetTotalMiB ?? s.totalMiB)),
      0,
    );
    const renderer = String(gpuInfo?.renderer ?? "").trim();
    const isRealGpu = renderer.length > 0 && !SOFTWARE_GPU_RE.test(renderer);
    const renderChecks = {
      daoDo: daoDoRendered,
      fight: fightRendered,
      fightAfter8: fightAfter8Rendered,
      sect: sectRendered,
    };
    const allRendered = daoDoRendered && fightRendered && fightAfter8Rendered && sectRendered;
    const zeroErrors = consoleErrors.length === 0 && pageErrors.length === 0;
    const reportOk =
      peakSample.totalMiB <= RSS_BUDGET_MIB &&
      maxProcessTreePeakMiB <= RSS_BUDGET_MIB &&
      seasonsTicked >= SEASONS_TO_TICK &&
      isRealGpu &&
      emptyMenuClean &&
      allRendered &&
      zeroErrors;

    console.log("\n=== Peak Process-Tree Breakdown ===");
    console.log(
      `Phase: ${peakSample.phase} (seasonsTicked=${seasonsTicked}, maxPeakWS=${maxProcessTreePeakMiB.toFixed(2)} MiB, privateCommit=${peakSample.privateCommitTotalMiB.toFixed(2)} MiB)`,
    );
    for (const row of peakSample.rows) {
      console.log(
        `  PID ${String(row.pid).padStart(6)}  ${row.role.padEnd(12)}  ${row.name.padEnd(24)}  ${row.rssMiB.toFixed(2).padStart(8)} MiB  (peak ${row.peakWsMiB.toFixed(2)})`,
      );
    }
    console.log(
      `  TOTAL TREE RSS: ${peakSample.totalMiB.toFixed(2)} MiB  (budget <= ${RSS_BUDGET_MIB.toFixed(2)} MiB, v1 baseline 1,637.93 MiB)`,
    );

    const failReasons = [];
    if (peakSample.totalMiB > RSS_BUDGET_MIB) {
      failReasons.push(`peak RSS ${peakSample.totalMiB.toFixed(2)} > ${RSS_BUDGET_MIB.toFixed(2)} MiB`);
    }
    if (maxProcessTreePeakMiB > RSS_BUDGET_MIB) {
      failReasons.push(`maxProcessTreePeakMiB ${maxProcessTreePeakMiB.toFixed(2)} > ${RSS_BUDGET_MIB.toFixed(2)} MiB`);
    }
    if (seasonsTicked < SEASONS_TO_TICK) {
      failReasons.push(`seasonsTicked ${seasonsTicked} < ${SEASONS_TO_TICK}`);
    }
    if (!isRealGpu) failReasons.push(`non-hardware GPU renderer="${renderer}"`);
    if (!emptyMenuClean) {
      failReasons.push(`game_menu_from_empty imported world (living=${livingAfterMenu})`);
    }
    if (!allRendered) failReasons.push(`incomplete renderChecks=${JSON.stringify(renderChecks)}`);
    if (!zeroErrors) {
      failReasons.push(`consoleErrors=${consoleErrors.length}, pageErrors=${pageErrors.length}`);
    }

    const report = {
      ok: reportOk,
      runId,
      writtenAt: new Date().toISOString(),
      exeBuildTime,
      displayInfo,
      seasonsTicked,
      livingAfterMenuFromEmpty: livingAfterMenu,
      isRealGpu,
      renderChecks,
      consoleErrors,
      pageErrors,
      budgetMiB: RSS_BUDGET_MIB,
      peakPhase: peakSample.phase,
      peakTotalMiB: peakSample.totalMiB,
      peakPrivateCommitTotalMiB: peakSample.privateCommitTotalMiB,
      maxProcessTreePeakMiB: Number(maxProcessTreePeakMiB.toFixed(2)),
      gpuInfo,
      samples,
      failReasons,
    };
    writeReportAtomic(reportPath, report);
    reportWritten = true;

    if (!report.ok) {
      console.error(`[rss] FAIL: ${failReasons.join("; ")}`);
      process.exitCode = 1;
    } else {
      console.log(
        `[rss] PASS: peak real-GPU process-tree RSS ${peakSample.totalMiB.toFixed(2)} MiB <= ${RSS_BUDGET_MIB.toFixed(2)} MiB`,
      );
      process.exitCode = 0;
    }
  };

  try {
    // RC15-6-22: whichever promise loses the race may still reject later (e.g. the CDP socket
    // closes on early Electron exit). Observe both so no UnhandledPromiseRejection escapes;
    // the race below still surfaces the winner's rejection to the catch block.
    const flowPromise = measureFlow();
    flowPromise.catch(() => undefined);
    childExitPromise.catch(() => undefined);
    await Promise.race([flowPromise, childExitPromise]);
  } catch (err) {
    runError = err instanceof Error ? err : new Error(String(err));
    process.exitCode = 1;
    throw runError;
  } finally {
    cleanupDone = true;
    if (!reportWritten) {
      const peakSample =
        samples.length > 0
          ? samples.reduce((best, s) => (s.totalMiB > best.totalMiB ? s : best), samples[0])
          : null;
      try {
        writeReportAtomic(reportPath, {
          ok: false,
          runId,
          writtenAt: new Date().toISOString(),
          budgetMiB: RSS_BUDGET_MIB,
          peakPhase: peakSample?.phase ?? null,
          peakTotalMiB: peakSample?.totalMiB ?? null,
          gpuInfo,
          samples,
          error: runError ? runError.message : "Measurement terminated before completion",
          stdoutTail: childStdout.slice(-2000),
          stderrTail: childStderr.slice(-2000),
        });
        reportWritten = true;
      } catch (writeErr) {
        console.error("[rss] failed writing failure report:", writeErr);
      }
    }
    if (cdp !== null) {
      cdp.close("Harness teardown");
    }
    if (process.platform === "win32" && typeof child.pid === "number") {
      spawnSync("taskkill", ["/PID", String(child.pid), "/T", "/F"], { stdio: "ignore" });
    } else {
      try {
        child.kill("SIGTERM");
      } catch {
        // Already exited.
      }
      await sleep(500);
    }
    try {
      fs.rmSync(userDataDir, { recursive: true, force: true });
    } catch {
      // Best-effort temp cleanup.
    }
    if (!fs.existsSync(reportPath)) {
      console.error(`[rss] FAIL: report missing at ${reportPath}`);
      process.exitCode = 1;
    }
    if (childStderr.trim().length > 0 && process.exitCode) {
      console.error("[rss] Electron stderr:\n" + childStderr);
    }
  }
}

main().catch((err) => {
  console.error("[rss] FAIL:", err instanceof Error ? (err.stack ?? err.message) : String(err));
  process.exit(1);
});
