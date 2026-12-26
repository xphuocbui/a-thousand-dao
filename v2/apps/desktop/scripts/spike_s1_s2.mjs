#!/usr/bin/env node
/* global process, console */
/**
 * Runs live headless Electron verification for Wave 0a Spikes S1 & S2:
 *   - S1: `napi-steam.node` loaded pre-`whenReady()`, exports `steamRestartAppIfNecessary`,
 *         33 ms callback timer ticks cleanly (>= 3 ticks even offline in `--spike`),
 *         and `steamShutdown` runs on `before-quit` with zero crashes.
 *   - S2: `utilityProcess` loaded `napi-sim.node`, brokered `MessageChannelMain` to
 *         hidden offscreen Renderer, ran 10,000 x 64 KB roundtrips + >= 256 KB columnar
 *         JSON parse benchmark (p99 <= 4 ms), cancel <= 20 ms, utilityProcess crash
 *         restarts exactly once (2nd crash does not loop), app:// malformed % -> 400,
 *         and 0 V8 External Memory Cage errors.
 */
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { spawnWithTreeKill } from "./spawn-with-tree-kill.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");

const require = createRequire(import.meta.url);
const electronBin = require("electron");
if (typeof electronBin !== "string") {
  console.error("[spike] failed to resolve electron executable path");
  process.exit(1);
}

const REPORT_PREFIX = "TTD_SPIKE_REPORT:";
const SHUTDOWN_PREFIX = "TTD_SPIKE_SHUTDOWN:";
const CAGE_ERROR_RE = /External Memory Cage|external memory|FATAL ERROR|Check failed|SIGSEGV|SIGABRT/i;

const entry = path.join(desktopRoot, "dist", "main", "index.js");
console.log(`[spike] launching headless Electron: ${electronBin} ${entry} --spike`);

const spawnEnv = { ...process.env };
delete spawnEnv["ELECTRON_RUN_AS_NODE"];
spawnEnv["ELECTRON_ENABLE_LOGGING"] = "1";

async function main() {
  const res = await spawnWithTreeKill(electronBin, [entry, "--spike"], {
    cwd: desktopRoot,
    env: spawnEnv,
    timeoutMs: 180_000,
  });

const combined = `${res.stdout ?? ""}\n${res.stderr ?? ""}`;

if (res.error) {
  console.error("[spike] failed to run Electron:", res.error.message);
  process.exit(1);
}

let report = null;
let shutdownInfo = null;
for (const line of combined.split(/\r?\n/)) {
  if (line.startsWith(REPORT_PREFIX)) {
    report = JSON.parse(line.slice(REPORT_PREFIX.length));
  } else if (line.startsWith(SHUTDOWN_PREFIX)) {
    shutdownInfo = JSON.parse(line.slice(SHUTDOWN_PREFIX.length));
  }
}

const cageMatch = CAGE_ERROR_RE.exec(combined);
const v8CageErrors = cageMatch !== null ? 1 : 0;

if (res.status !== 0) {
  console.error(`[spike] FAIL: Electron exited with status ${res.status}`);
  console.error(combined);
  process.exit(1);
}

if (v8CageErrors > 0) {
  console.error(`[spike] FAIL: fatal/V8 cage error matched: ${cageMatch[0]}`);
  console.error(combined);
  process.exit(1);
}

if (!report || report.ok !== true) {
  console.error("[spike] FAIL: missing or failed spike report");
  console.error(combined);
  process.exit(1);
}

const s1 = report.s1;
const s2 = report.s2;
const failures = [];

if (!s1 || s1.loadedBeforeReady !== true) {
  failures.push("S1: napi-steam.node was not loaded before app.whenReady()");
}
if (!s1 || s1.restartExportPresent !== true) {
  failures.push("S1: napi-steam.node missing steamRestartAppIfNecessary export");
}
if (!s1 || s1.initReturnedCleanly !== true) {
  failures.push("S1: steamInit did not return cleanly");
}
if (!s1 || s1.callbacksRanCleanly !== true) {
  failures.push("S1: steamRunCallbacks did not run cleanly");
}
if (!s1 || typeof s1.callbacksRanCount !== "number" || s1.callbacksRanCount < 3) {
  failures.push(`S1: expected >= 3 callback timer ticks, got ${s1?.callbacksRanCount}`);
}
if (!shutdownInfo || shutdownInfo.steamShutdownCalled !== true) {
  failures.push("S1: steamShutdown was not called on before-quit");
}
if (!report.simProcess || report.simProcess.addonLoaded !== true) {
  failures.push("S2: utilityProcess did not load napi-sim.node");
}
if (!s2 || s2.malformedUrlStatus !== 400) {
  failures.push(`S2: malformed app:// % URL expected 400, got ${s2?.malformedUrlStatus}`);
}
if (!s2 || s2.roundtrips !== 10000) {
  failures.push(`S2: expected 10000 roundtrips, got ${s2?.roundtrips}`);
}
if (!s2 || typeof s2.roundtripPayloadBytes !== "number" || s2.roundtripPayloadBytes < 64 * 1024) {
  failures.push(`S2: roundtrip payload < 64 KB (${s2?.roundtripPayloadBytes})`);
}
if (!s2 || typeof s2.p99Ms !== "number" || s2.p99Ms > 4.0) {
  failures.push(`S2: 64 KB roundtrip p99 (${s2?.p99Ms} ms) exceeded 4.0 ms budget`);
}
if (!s2 || s2.columnarJsonBytes < 256 * 1024) {
  failures.push(`S2: columnar JSON < 256 KB (${s2?.columnarJsonBytes})`);
}
if (!s2 || typeof s2.largeParseP99Ms !== "number" || s2.largeParseP99Ms >= 4.0) {
  failures.push(`S2: columnar JSON parse p99 (${s2?.largeParseP99Ms} ms) exceeded 4.0 ms budget`);
}
if (!s2 || s2.under4msBudget !== true) {
  failures.push(`S2: under4msBudget is not true (${s2?.under4msBudget})`);
}
if (v8CageErrors > 0) {
  failures.push(`S2: v8CageErrors=${v8CageErrors} > 0`);
}
if (
  !s2 ||
  !s2.cancel ||
  s2.cancel.ok !== true ||
  s2.cancel.completedSteps < 1 ||
  s2.cancel.elapsedMs > 20.0
) {
  failures.push(`S2: cancel test failed (${JSON.stringify(s2?.cancel)})`);
}
const crash = s2?.crashRecovery;
if (
  !crash ||
  crash.postCrashPingOk !== true ||
  crash.restartCount !== 1 ||
  crash.processAliveAfterSecondCrash !== false ||
  !Array.isArray(crash.exitCodes) ||
  crash.exitCodes.length !== 2 ||
  crash.exitCodes[0] !== 137 ||
  crash.exitCodes[1] !== 137
) {
  failures.push(`S2: crash recovery test failed (${JSON.stringify(crash)})`);
}

console.log("\n=== Spike S1 (Electron Main + napi-steam.node) ===");
console.log(JSON.stringify({ ...s1, shutdown: shutdownInfo }, null, 2));

console.log("\n=== Spike S2 (Renderer <-> MessagePort <-> utilityProcess <-> napi-sim.node) ===");
console.log(JSON.stringify({ simProcess: report.simProcess, ...s2, v8CageErrors }, null, 2));

if (failures.length > 0) {
  console.error("\n[spike] FAIL:");
  for (const f of failures) {
    console.error(`  - ${f}`);
  }
  process.exit(1);
}

  console.log(
    `\n[spike] PASS: S1 clean (mode=${report.steamStatus.mode}, ticks=${s1.callbacksRanCount}, restartExport=${s1.restartExportPresent}), ` +
      `S2 ${s2.roundtrips}x${(s2.roundtripPayloadBytes / 1024).toFixed(0)}KB in ${s2.wallMs} ms ` +
      `(p50=${s2.p50Ms} ms, p99=${s2.p99Ms} ms), ` +
      `columnar ${(s2.columnarJsonBytes / 1024).toFixed(1)} KB parse p50=${s2.largeParseP50Ms} ms ` +
      `p99=${s2.largeParseP99Ms} ms (<4ms budget: ${s2.under4msBudget}), ` +
      `cancel=${s2.cancel.elapsedMs} ms, crashRestartCount=${crash.restartCount}, ` +
      `malformedUrlStatus=${s2.malformedUrlStatus}, 0 V8 External Memory Cage errors.`,
  );
}

main().catch((err) => {
  console.error("[spike] FAIL:", err instanceof Error ? (err.stack ?? err.message) : String(err));
  process.exit(1);
});
