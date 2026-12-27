/* global process */
/**
 * RSS measurement execution and freshness/schema validation extracted from
 * `verify_packaged_release.mjs` so both files stay <= 520 LOC.
 */
import fs from "node:fs";
import path from "node:path";
import { spawnWithTreeKill } from "./spawn-with-tree-kill.mjs";

export const RSS_BUDGET_MIB = 1400.0;
const SOFTWARE_GPU_RE = /swiftshader|basic render driver|llvmpipe|software|^none$|^unknown$/i;
const REQUIRED_RSS_PHASES = [
  "boot_empty",
  "game_menu_from_empty",
  "map_y200",
  "dao_do",
  "fight",
  "character",
  "sect",
  "sect_step1",
  "sect_step8",
  "fight_after8",
];
const MIN_SEASONS_TICKED = 8;

const SKIP_SOURCE_DIRS = new Set([
  ".targets",
  "target",
  "node_modules",
  "dist",
  "build",
  ".turbo",
  ".vite",
  "__pycache__",
  "pkg",
  "native",
]);

export function computeMaxSourceMtimeMs(v2Root) {
  let latest = 0;
  const dirRoots = [
    "apps/desktop/src",
    "apps/desktop/scripts",
    "apps/web/src",
    "apps/web/public",
    "packages/bridge-types/src",
    "crates",
    "edge",
    "tests",
  ].map((rel) => path.join(v2Root, rel));
  // RC15-6-29: pack-dir.mjs stages every `assets/*` subdir (data, l10n, audio, fonts, icons, portraits,
  // map, ...), so all of them count toward source staleness (minus never-staged `.import` / `_src`).
  const assetsRoot = path.resolve(v2Root, "../assets");
  dirRoots.push(assetsRoot);
  const fileRoots = [
    "package.json",
    "pnpm-lock.yaml",
    "Cargo.toml",
    "Cargo.lock",
    "apps/desktop/package.json",
    "apps/desktop/tsconfig.json",
    "apps/desktop/electron-builder.yml",
    "apps/web/package.json",
    "apps/web/index.html",
    "apps/web/vite.config.ts",
    "apps/web/vite.config.mts",
    "apps/web/tsconfig.json",
  ].map((rel) => path.join(v2Root, rel));
  for (const fp of fileRoots) {
    if (fs.existsSync(fp)) {
      latest = Math.max(latest, fs.statSync(fp).mtimeMs);
    }
  }
  for (const root of dirRoots) {
    if (!fs.existsSync(root)) continue;
    const isAssets = root === assetsRoot;
    const stack = [root];
    while (stack.length > 0) {
      const cur = stack.pop();
      for (const entry of fs.readdirSync(cur, { withFileTypes: true })) {
        if (entry.isDirectory()) {
          if (!SKIP_SOURCE_DIRS.has(entry.name) && !(isAssets && entry.name === "_src")) {
            stack.push(path.join(cur, entry.name));
          }
        } else if (entry.isFile()) {
          if (isAssets && entry.name.endsWith(".import")) continue;
          latest = Math.max(latest, fs.statSync(path.join(cur, entry.name)).mtimeMs);
        }
      }
    }
  }
  return latest;
}

export async function runOrReadRss({
  paths,
  measureRssScript,
  reuseReport,
  failures,
}) {
  const { desktopRoot, v2Root, exeName, exePath, resourcesDir, appAsarPath, rssReportPath } = paths;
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
      res = await spawnWithTreeKill(process.execPath, [measureRssScript, "--out", rssReportPath], {
        cwd: path.resolve(desktopRoot, "../.."),
        timeoutMs: 240_000,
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
  let isFresh = true;
  if (reuseReport && fs.existsSync(exePath)) {
    const exeMtimeMs = fs.statSync(exePath).mtimeMs;
    let latestArtifactMs = exeMtimeMs;
    if (fs.existsSync(appAsarPath)) {
      latestArtifactMs = Math.max(latestArtifactMs, fs.statSync(appAsarPath).mtimeMs);
    }
    for (const subDirName of ["native", "fixtures"]) {
      const subDir = path.join(resourcesDir, subDirName);
      if (fs.existsSync(subDir)) {
        for (const entry of fs.readdirSync(subDir, { withFileTypes: true })) {
          if (entry.isFile()) {
            latestArtifactMs = Math.max(
              latestArtifactMs,
              fs.statSync(path.join(subDir, entry.name)).mtimeMs,
            );
          }
        }
      }
    }
    const writtenAtMs =
      typeof report.writtenAt === "string" ? Date.parse(report.writtenAt) : Number.NaN;
    if (!Number.isFinite(writtenAtMs) || writtenAtMs + 1000 < latestArtifactMs) {
      isFresh = false;
      failures.push(
        `stale rss-report.json (writtenAt=${String(report.writtenAt ?? "missing")}) predates packed artifacts (${new Date(latestArtifactMs).toISOString()})`,
      );
    }
    const reportExeMs =
      typeof report.exeBuildTime === "string" ? Date.parse(report.exeBuildTime) : Number.NaN;
    if (!Number.isFinite(reportExeMs) || Math.abs(reportExeMs - exeMtimeMs) > 1000) {
      isFresh = false;
      failures.push(
        `stale rss-report.json exeBuildTime (${String(report.exeBuildTime ?? "missing")}) does not match ${exeName} (${new Date(exeMtimeMs).toISOString()})`,
      );
    }
    const maxSrcMs = computeMaxSourceMtimeMs(v2Root);
    if (maxSrcMs > 0 && exeMtimeMs + 1000 < maxSrcMs) {
      isFresh = false;
      failures.push(
        `packaged ${exeName} (${new Date(exeMtimeMs).toISOString()}) predates v2 source files (${new Date(maxSrcMs).toISOString()})`,
      );
    } else if (maxSrcMs > 0 && Number.isFinite(writtenAtMs) && writtenAtMs + 1000 < maxSrcMs) {
      isFresh = false;
      failures.push(
        `stale rss-report.json (writtenAt=${String(report.writtenAt ?? "missing")}) predates v2 source files (${new Date(maxSrcMs).toISOString()})`,
      );
    }
  }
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
  const isPositiveFinite = (v) => typeof v === "number" && Number.isFinite(v) && v > 0;
  const renderer = String(report.gpuInfo?.renderer ?? "").trim();
  const isRealGpu = renderer.length > 0 && !SOFTWARE_GPU_RE.test(renderer);
  const peakMiB = report.peakTotalMiB;
  const reportBudgetMiB = report.budgetMiB;
  // RC15-6-24: measure_desktop_rss.mjs always emits it; absent/null fails closed.
  const maxTreePeakMiB = report.maxProcessTreePeakMiB ?? null;
  const withinBudget =
    isPositiveFinite(peakMiB) &&
    peakMiB <= RSS_BUDGET_MIB &&
    isPositiveFinite(reportBudgetMiB) &&
    reportBudgetMiB <= RSS_BUDGET_MIB &&
    isPositiveFinite(maxTreePeakMiB) &&
    maxTreePeakMiB <= RSS_BUDGET_MIB;
  const seasonsTicked = report.seasonsTicked;
  const seasonsOk =
    typeof seasonsTicked === "number" &&
    Number.isFinite(seasonsTicked) &&
    seasonsTicked >= MIN_SEASONS_TICKED;
  const samplePhases = new Set(
    Array.isArray(report.samples) ? report.samples.map((s) => s.phase) : [],
  );
  const missingPhases = REQUIRED_RSS_PHASES.filter((p) => !samplePhases.has(p));
  const phasesOk = missingPhases.length === 0;
  const emptyMenuVal = report.livingAfterMenuFromEmpty;
  const emptyMenuOk = emptyMenuVal === "—" || emptyMenuVal === "0";
  const disp = report.displayInfo;
  const displayOk = Boolean(
    disp &&
      isPositiveFinite(disp.innerWidth) &&
      isPositiveFinite(disp.innerHeight) &&
      isPositiveFinite(disp.canvasWidth) &&
      isPositiveFinite(disp.canvasHeight),
  );
  const rc = report.renderChecks;
  const renderChecksOk = Boolean(
    rc && rc.daoDo === true && rc.fight === true && rc.fightAfter8 === true && rc.sect === true,
  );
  const consoleErrorsOk =
    Array.isArray(report.consoleErrors) && report.consoleErrors.length === 0;
  const pageErrorsOk = Array.isArray(report.pageErrors) && report.pageErrors.length === 0;
  const reportOkFlag = report.ok === true;

  if (!withinBudget) {
    failures.push(
      `real-GPU process-tree RSS check failed (peakTotalMiB=${String(peakMiB)}, maxProcessTreePeakMiB=${String(maxTreePeakMiB)}, budgetMiB=${String(reportBudgetMiB)}, limit=${RSS_BUDGET_MIB})`,
    );
  }
  if (!seasonsOk) {
    failures.push(`RSS report seasonsTicked=${String(seasonsTicked)} < ${MIN_SEASONS_TICKED}`);
  }
  if (!phasesOk) {
    failures.push(`RSS report missing required phases: ${missingPhases.join(", ")}`);
  }
  if (!emptyMenuOk) {
    failures.push(
      `RSS report game_menu_from_empty imported world (livingAfterMenuFromEmpty=${String(emptyMenuVal)})`,
    );
  }
  if (!displayOk) {
    failures.push(`RSS report missing or zero displayInfo dimensions`);
  }
  if (!renderChecksOk) {
    failures.push(`RSS report missing/failed renderChecks (${JSON.stringify(rc ?? null)})`);
  }
  if (!consoleErrorsOk) {
    failures.push(
      `RSS report consoleErrors must be empty array (${JSON.stringify(report.consoleErrors ?? null)})`,
    );
  }
  if (!pageErrorsOk) {
    failures.push(
      `RSS report pageErrors must be empty array (${JSON.stringify(report.pageErrors ?? null)})`,
    );
  }
  if (!reportOkFlag) {
    failures.push(`RSS report ok !== true (${JSON.stringify(report.failReasons ?? null)})`);
  }
  if (!isRealGpu) {
    failures.push(`RSS harness did not report a real hardware GPU renderer: "${renderer}"`);
  }

  return {
    ok:
      isFresh &&
      withinBudget &&
      seasonsOk &&
      phasesOk &&
      emptyMenuOk &&
      displayOk &&
      renderChecksOk &&
      consoleErrorsOk &&
      pageErrorsOk &&
      reportOkFlag &&
      isRealGpu,
    freshlyMeasured,
    attempts,
    reportPath: rssReportPath,
    runId: report.runId ?? null,
    isFresh,
    seasonsTicked,
    missingPhases,
    livingAfterMenuFromEmpty: emptyMenuVal ?? null,
    displayOk,
    renderChecksOk,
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
