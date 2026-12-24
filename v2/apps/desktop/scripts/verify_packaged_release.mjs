#!/usr/bin/env node
/* global process, console */
/**
 * Wave 5 Lane 5C — Packaged Desktop / Steam Release Verifier.
 *
 * Verifies the unpacked Electron build under `v2/apps/desktop/dist/packed/win-unpacked/`:
 *   1. `@electron/fuses` wire inspection directly on the executable binary
 *      (`RunAsNode=false`, `EnableNodeCliInspectArguments=false`, `OnlyLoadAppFromAsar=true`).
 *   2. Zero `steam_appid.txt` anywhere in the unpacked tree; zero `electron-updater`
 *      in `desktop/package.json`, `app.asar/package.json`, `app.asar` listing, or `resources/`.
 *   3. Runs packaged `Ten Thousand Daos.exe --smoke-exit` and asserts:
 *      `isPackaged=true`, `app://` 200, HTTP `206` Range audio streaming, local font `200`,
 *      `utilityProcess` `SimHost` roundtrip, `NullSteam` fallback, and pre-exit Steam Cloud
 *      SHA-256 verification (`cloudBeforeExit.ok === true`).
 *   4. Runs `measure_desktop_rss.mjs` (or reads existing report with `--reuse-rss-report`)
 *      and asserts real-GPU process-tree WorkingSet peak `<= 1,400 MiB`.
 *
 * Emits a JSON summary to stdout and exits `0` on PASS.
 *
 * Usage: node v2/apps/desktop/scripts/verify_packaged_release.mjs [--reuse-rss-report]
 */
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");
const packedBase = path.join(desktopRoot, "dist", "packed");
const unpackedName = process.platform === "win32" ? "win-unpacked" : `${process.platform}-unpacked`;
const unpackedDir = path.join(packedBase, unpackedName);
const exeName = process.platform === "win32" ? "Ten Thousand Daos.exe" : "Ten Thousand Daos";
const exePath = path.join(unpackedDir, exeName);
const resourcesDir = path.join(unpackedDir, "resources");
const appAsarPath = path.join(resourcesDir, "app.asar");
const manifestPath = path.join(packedBase, "build-manifest.json");
const rssReportPath = path.join(packedBase, "rss-report.json");
const measureRssScript = path.join(__dirname, "measure_desktop_rss.mjs");
const desktopPkgPath = path.join(desktopRoot, "package.json");

const RSS_BUDGET_MIB = 1400.0;
const FUSE_DISABLE_BYTE = 48; // ASCII '0'
const FUSE_ENABLE_BYTE = 49; // ASCII '1'
const REQUIRED_NATIVE_FILES =
  process.platform === "win32"
    ? ["napi-sim.node", "napi-steam.node", "steam_api64.dll"]
    : process.platform === "darwin"
      ? ["napi-sim.node", "napi-steam.node", "libsteam_api.dylib"]
      : ["napi-sim.node", "napi-steam.node", "libsteam_api.so"];

const SOFTWARE_GPU_RE = /swiftshader|basic render driver|llvmpipe|software/i;

function resolveElectronTool(pkgName) {
  const req = createRequire(import.meta.url);
  try {
    return req(pkgName);
  } catch {
    const builderEntry = req.resolve("electron-builder");
    const builderReq = createRequire(builderEntry);
    const appBuilderLib = builderReq.resolve("app-builder-lib");
    const nestedReq = createRequire(appBuilderLib);
    return nestedReq(pkgName);
  }
}

function walkFiles(rootDir, matchFn) {
  const hits = [];
  if (!fs.existsSync(rootDir)) {
    return hits;
  }
  const stack = [rootDir];
  while (stack.length > 0) {
    const cur = stack.pop();
    for (const entry of fs.readdirSync(cur, { withFileTypes: true })) {
      const full = path.join(cur, entry.name);
      if (matchFn(full, entry)) {
        hits.push(path.relative(rootDir, full).split(path.sep).join("/"));
      }
      if (entry.isDirectory()) {
        stack.push(full);
      }
    }
  }
  hits.sort();
  return hits;
}

function pkgHasElectronUpdater(pkgObj) {
  const hits = [];
  if (typeof pkgObj !== "object" || pkgObj === null) {
    return hits;
  }
  for (const field of ["dependencies", "devDependencies", "optionalDependencies", "peerDependencies"]) {
    const map = pkgObj[field];
    if (typeof map === "object" && map !== null && Object.hasOwn(map, "electron-updater")) {
      hits.push(`${field}.electron-updater`);
    }
  }
  if (typeof pkgObj.scripts === "object" && pkgObj.scripts !== null) {
    for (const [k, v] of Object.entries(pkgObj.scripts)) {
      if (typeof v === "string" && v.includes("electron-updater")) {
        hits.push(`scripts.${k}`);
      }
    }
  }
  return hits;
}

function decodeFuseByte(wire, index) {
  const raw = wire[index];
  if (raw === FUSE_DISABLE_BYTE) {
    return { value: false, raw };
  }
  if (raw === FUSE_ENABLE_BYTE) {
    return { value: true, raw };
  }
  return { value: null, raw: raw ?? null };
}

async function inspectFuses(failures) {
  const { getCurrentFuseWire, FuseV1Options } = resolveElectronTool("@electron/fuses");
  const wire = await getCurrentFuseWire(exePath);
  const runAsNode = decodeFuseByte(wire, FuseV1Options.RunAsNode);
  const inspectArgs = decodeFuseByte(wire, FuseV1Options.EnableNodeCliInspectArguments);
  const onlyAsar = decodeFuseByte(wire, FuseV1Options.OnlyLoadAppFromAsar);

  const ok =
    runAsNode.value === false &&
    inspectArgs.value === false &&
    onlyAsar.value === true;
  if (!ok) {
    failures.push(
      `Electron fuses mismatch: RunAsNode=${runAsNode.value} (raw ${runAsNode.raw}), ` +
        `EnableNodeCliInspectArguments=${inspectArgs.value} (raw ${inspectArgs.raw}), ` +
        `OnlyLoadAppFromAsar=${onlyAsar.value} (raw ${onlyAsar.raw})`,
    );
  }
  return {
    ok,
    version: wire.version ?? null,
    RunAsNode: runAsNode.value,
    EnableNodeCliInspectArguments: inspectArgs.value,
    OnlyLoadAppFromAsar: onlyAsar.value,
  };
}

function inspectPackageHygiene(failures) {
  const asar = resolveElectronTool("@electron/asar");
  const desktopPkg = JSON.parse(fs.readFileSync(desktopPkgPath, "utf8"));
  const desktopUpdaterHits = pkgHasElectronUpdater(desktopPkg);

  const defaultAsarExists = fs.existsSync(path.join(resourcesDir, "default_app.asar"));
  if (defaultAsarExists) {
    failures.push("resources/default_app.asar must not remain in packaged build");
  }
  const appAsarExists = fs.existsSync(appAsarPath);
  if (!appAsarExists) {
    failures.push(`missing ${appAsarPath}`);
  }

  let asarPkgUpdaterHits = [];
  let asarUpdaterPaths = [];
  let asarEntryCount = 0;
  if (appAsarExists) {
    const entries = asar.listPackage(appAsarPath);
    asarEntryCount = entries.length;
    asarUpdaterPaths = entries.filter((p) => p.toLowerCase().includes("electron-updater"));
    const asarPkgBuf = asar.extractFile(appAsarPath, "package.json");
    const asarPkg = JSON.parse(asarPkgBuf.toString("utf8"));
    asarPkgUpdaterHits = pkgHasElectronUpdater(asarPkg);
  }

  const resourceUpdaterHits = walkFiles(resourcesDir, (_full, entry) =>
    entry.name.toLowerCase().includes("electron-updater"),
  );
  const steamAppIdHits = walkFiles(
    unpackedDir,
    (_full, entry) => entry.isFile() && entry.name.toLowerCase() === "steam_appid.txt",
  );
  const missingNative = REQUIRED_NATIVE_FILES.filter(
    (name) => !fs.existsSync(path.join(resourcesDir, "native", name)),
  );

  if (steamAppIdHits.length > 0) {
    failures.push(`forbidden steam_appid.txt found: ${steamAppIdHits.join(", ")}`);
  }
  if (
    desktopUpdaterHits.length > 0 ||
    asarPkgUpdaterHits.length > 0 ||
    asarUpdaterPaths.length > 0 ||
    resourceUpdaterHits.length > 0
  ) {
    failures.push(
      `forbidden electron-updater references found: desktopPkg=${JSON.stringify(desktopUpdaterHits)} ` +
        `asarPkg=${JSON.stringify(asarPkgUpdaterHits)} asarPaths=${JSON.stringify(asarUpdaterPaths)} ` +
        `resources=${JSON.stringify(resourceUpdaterHits)}`,
    );
  }
  if (missingNative.length > 0) {
    failures.push(`missing native binaries in resources/native/: ${missingNative.join(", ")}`);
  }

  const manifest = fs.existsSync(manifestPath)
    ? JSON.parse(fs.readFileSync(manifestPath, "utf8"))
    : null;
  if (manifest !== null) {
    if (manifest.steamAppIdTxtPresent !== false || manifest.electronUpdaterPresent !== false) {
      failures.push("build-manifest.json reports forbidden steam_appid.txt or electron-updater");
    }
  }

  return {
    appAsarExists,
    appAsarBytes: appAsarExists ? fs.statSync(appAsarPath).size : 0,
    asarEntryCount,
    defaultAsarExists,
    steamAppIdHits,
    electronUpdater: {
      desktopPkg: desktopUpdaterHits,
      asarPkg: asarPkgUpdaterHits,
      asarPaths: asarUpdaterPaths,
      resources: resourceUpdaterHits,
    },
    missingNative,
    nativeFiles: REQUIRED_NATIVE_FILES.filter((n) => !missingNative.includes(n)).map((name) => ({
      name,
      bytes: fs.statSync(path.join(resourcesDir, "native", name)).size,
    })),
    manifest,
  };
}

function runPackagedSmoke(failures) {
  const env = { ...process.env };
  delete env["ELECTRON_RUN_AS_NODE"];
  env["ELECTRON_ENABLE_LOGGING"] = "1";

  const res = spawnSync(exePath, ["--smoke-exit"], {
    cwd: unpackedDir,
    env,
    encoding: "utf8",
    timeout: 60_000,
  });

  if (res.error) {
    failures.push(`packaged --smoke-exit spawn error: ${res.error.message}`);
    return { ok: false, error: res.error.message };
  }

  const combined = `${res.stdout ?? ""}\n${res.stderr ?? ""}`;
  let smoke = null;
  for (const line of combined.split(/\r?\n/)) {
    if (line.startsWith("TTD_SMOKE_REPORT:")) {
      smoke = JSON.parse(line.slice("TTD_SMOKE_REPORT:".length));
    }
  }
  if (!smoke) {
    failures.push(`missing TTD_SMOKE_REPORT from --smoke-exit (exit=${res.status})`);
    return { ok: false, exitCode: res.status, stderr: (res.stderr ?? "").slice(-2000) };
  }

  const probe = smoke.probe ?? {};
  const cloud = smoke.cloudBeforeExit ?? {};
  const steamDiag = smoke.steam ?? {};
  const checks = {
    exitZero: res.status === 0,
    smokeOk: smoke.ok === true,
    isPackaged: smoke.isPackaged === true,
    index200: probe.indexStatus === 200 && probe.hasRoot === true,
    audioRange206:
      probe.audioRangeStatus === 206 &&
      probe.audioBytes === 1024 &&
      typeof probe.audioContentRange === "string" &&
      probe.audioContentRange.startsWith("bytes 0-1023/"),
    font200: probe.fontStatus === 200,
    utilityRoundtrip:
      smoke.simProcess?.addonLoaded === true &&
      probe.transportText === "electron" &&
      typeof probe.simHashText === "string" &&
      probe.simHashText.trim().length > 0,
    nullSteamFallback:
      steamDiag.initReturnedCleanly === true &&
      steamDiag.initResult?.offline === true &&
      probe.overlayActive === false &&
      probe.unlockOffline === false,
    steamCloudVerified:
      steamDiag.extendedExportsPresent?.cloudVerify === true &&
      cloud.ok === true &&
      Number(cloud.rejectedCount ?? 0) === 0,
    zeroConsoleErrors:
      Array.isArray(smoke.consoleErrors) && smoke.consoleErrors.length === 0,
  };

  for (const [key, passed] of Object.entries(checks)) {
    if (!passed) {
      failures.push(`packaged --smoke-exit check '${key}' failed`);
    }
  }

  return {
    ok: Object.values(checks).every(Boolean),
    exitCode: res.status,
    checks,
    indexStatus: probe.indexStatus,
    audioUrl: probe.audioUrl,
    audioRangeStatus: probe.audioRangeStatus,
    audioBytes: probe.audioBytes,
    audioContentRange: probe.audioContentRange,
    fontStatus: probe.fontStatus,
    fontUrlChecked: probe.fontUrlChecked,
    transport: probe.transportText,
    simHash: probe.simHashText,
    steamMode: probe.steamStatus?.mode ?? null,
    steamOffline: steamDiag.initResult?.offline ?? null,
    cloudBeforeExit: {
      ok: cloud.ok ?? null,
      offline: cloud.offline ?? null,
      verifiedCount: cloud.verifiedCount ?? null,
      rejectedCount: cloud.rejectedCount ?? null,
      manifestSha256: cloud.manifestSha256 ?? null,
      reason: cloud.reason ?? null,
    },
    consoleErrorCount: Array.isArray(smoke.consoleErrors) ? smoke.consoleErrors.length : -1,
    smokeFailures: smoke.failures ?? [],
  };
}

function runOrReadRss(reuseReport, failures) {
  let freshlyMeasured = false;
  let attempts = 0;
  if (!reuseReport) {
    freshlyMeasured = true;
    const prevMtimeMs = fs.existsSync(rssReportPath)
      ? fs.statSync(rssReportPath).mtimeMs
      : 0;
    let prevRunId = null;
    if (fs.existsSync(rssReportPath)) {
      try {
        const prevReport = JSON.parse(fs.readFileSync(rssReportPath, "utf8"));
        prevRunId = typeof prevReport.runId === "string" ? prevReport.runId : null;
      } catch {
        prevRunId = null;
      }
    }
    const isFreshReport = () => {
      if (!fs.existsSync(rssReportPath)) {
        return false;
      }
      try {
        const nextReport = JSON.parse(fs.readFileSync(rssReportPath, "utf8"));
        if (typeof nextReport.runId === "string" && nextReport.runId.length > 0) {
          return nextReport.runId !== prevRunId;
        }
      } catch {
        return false;
      }
      return fs.statSync(rssReportPath).mtimeMs > prevMtimeMs;
    };

    let res = null;
    while (attempts < 2) {
      attempts += 1;
      res = spawnSync(process.execPath, [measureRssScript, "--out", rssReportPath], {
        cwd: path.resolve(desktopRoot, "../.."),
        encoding: "utf8",
        timeout: 180_000,
      });
      if (res.error) {
        break;
      }
      const errOut = `${res.stdout ?? ""}\n${res.stderr ?? ""}`;
      if (res.status === 0 && isFreshReport()) {
        break;
      }
      const retryable =
        errOut.includes("Execution context was destroyed") ||
        (res.status === 0 && !isFreshReport());
      if (!retryable || attempts >= 2) {
        break;
      }
    }
    if (res.error) {
      failures.push(`measure_desktop_rss.mjs spawn error: ${res.error.message}`);
      return { ok: false, freshlyMeasured, attempts, error: res.error.message };
    }
    const stdoutTail = (res.stdout ?? "").slice(-2000);
    const stderrTail = (res.stderr ?? "").slice(-2000);
    if (res.status !== 0) {
      failures.push(
        `measure_desktop_rss.mjs exited ${res.status}` +
          (stderrTail.trim().length > 0 ? `: ${stderrTail.trim().slice(-400)}` : ""),
      );
      return {
        ok: false,
        freshlyMeasured,
        attempts,
        exitCode: res.status,
        stderr: stderrTail,
        stdout: stdoutTail,
      };
    }
    if (!isFreshReport()) {
      failures.push(
        `measure_desktop_rss.mjs exited 0 without updating rss-report.json` +
          ` (stdout=${JSON.stringify(stdoutTail.slice(-300))}, stderr=${JSON.stringify(stderrTail.slice(-300))})`,
      );
      return {
        ok: false,
        freshlyMeasured,
        attempts,
        exitCode: res.status,
        error: "stale rss-report.json",
        stdout: stdoutTail,
        stderr: stderrTail,
      };
    }
  }

  if (!fs.existsSync(rssReportPath)) {
    failures.push(`missing RSS report at ${rssReportPath}`);
    return { ok: false, freshlyMeasured, error: "missing rss-report.json" };
  }

  const report = JSON.parse(fs.readFileSync(rssReportPath, "utf8"));
  if (typeof report.error === "string" && report.error.length > 0) {
    failures.push(`measure_desktop_rss.mjs failed: ${report.error}`);
    return {
      ok: false,
      freshlyMeasured,
      attempts,
      reportPath: rssReportPath,
      error: report.error,
      stderr: report.stderrTail ?? "",
      stdout: report.stdoutTail ?? "",
      phaseTotalsMiB: Array.isArray(report.samples)
        ? report.samples.map((s) => ({ phase: s.phase, totalMiB: s.totalMiB }))
        : [],
    };
  }
  const renderer = String(report.gpuInfo?.renderer ?? "");
  const isRealGpu = renderer.length > 0 && !SOFTWARE_GPU_RE.test(renderer);
  const peakMiB = Number(report.peakTotalMiB);
  const withinBudget = Number.isFinite(peakMiB) && peakMiB <= RSS_BUDGET_MIB && report.ok === true;

  if (!withinBudget) {
    failures.push(`real-GPU process-tree RSS ${peakMiB} MiB exceeds budget ${RSS_BUDGET_MIB} MiB`);
  }
  if (!isRealGpu) {
    failures.push(`RSS harness did not report a real hardware GPU renderer: "${renderer}"`);
  }

  return {
    ok: withinBudget && isRealGpu,
    freshlyMeasured,
    attempts,
    reportPath: rssReportPath,
    runId: report.runId ?? null,
    budgetMiB: RSS_BUDGET_MIB,
    peakPhase: report.peakPhase ?? null,
    peakTotalMiB: peakMiB,
    isRealGpu,
    gpuInfo: report.gpuInfo ?? null,
    phaseTotalsMiB: Array.isArray(report.samples)
      ? report.samples.map((s) => ({ phase: s.phase, totalMiB: s.totalMiB }))
      : [],
  };
}

async function main() {
  const reuseRssReport = process.argv.includes("--reuse-rss-report");
  const failures = [];

  if (!fs.existsSync(exePath)) {
    const out = {
      ok: false,
      exePath,
      failures: [`Missing unpacked packaged executable: ${exePath}`],
    };
    console.log(JSON.stringify(out, null, 2));
    process.exit(1);
  }

  const fuses = await inspectFuses(failures);
  const hygiene = inspectPackageHygiene(failures);
  const smoke = runPackagedSmoke(failures);
  const rss = runOrReadRss(reuseRssReport, failures);

  const summary = {
    ok: failures.length === 0,
    unpackedDir,
    exePath,
    fuses,
    hygiene,
    smoke,
    rss,
    failures,
  };

  console.log(JSON.stringify(summary, null, 2));
  if (!summary.ok) {
    process.exit(1);
  }
}

main().catch((err) => {
  console.log(
    JSON.stringify(
      {
        ok: false,
        failures: [err instanceof Error ? err.stack ?? err.message : String(err)],
      },
      null,
      2,
    ),
  );
  process.exit(1);
});
