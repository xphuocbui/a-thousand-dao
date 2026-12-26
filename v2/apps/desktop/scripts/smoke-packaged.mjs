#!/usr/bin/env node
/* global process, console */
/**
 * Runs the unpacked packaged Electron executable (`Ten Thousand Daos.exe --smoke-exit`)
 * and verifies `app://` index load, HTTP `206` Range audio streaming, local font serving,
 * `utilityProcess` `SimHost` roundtrip, native data preload, and `NullSteam` fallback.
 *
 * Usage: node v2/apps/desktop/scripts/smoke-packaged.mjs
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { spawnWithTreeKill } from "./spawn-with-tree-kill.mjs";
import { resolvePackedPaths } from "./packed-paths.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");
const { exePath, manifestPath } = resolvePackedPaths(desktopRoot);

async function main() {
  if (!fs.existsSync(exePath)) {
    console.error(`[smoke-packaged] FAIL: missing ${exePath}`);
    process.exit(1);
  }

  const env = { ...process.env };
  delete env["ELECTRON_RUN_AS_NODE"];
  env["ELECTRON_ENABLE_LOGGING"] = "1";
  env["TTD_ALLOW_PACKAGED_SMOKE"] = "1";

  console.log(`[smoke-packaged] launching ${exePath} --smoke-exit`);
  const res = await spawnWithTreeKill(exePath, ["--smoke-exit"], {
    cwd: path.dirname(exePath),
    env,
    timeoutMs: 60_000,
  });

  const combined = `${res.stdout ?? ""}\n${res.stderr ?? ""}`;
  let report = null;
  for (const line of combined.split(/\r?\n/)) {
    if (line.startsWith("TTD_SMOKE_REPORT:")) {
      report = JSON.parse(line.slice("TTD_SMOKE_REPORT:".length));
    }
  }

  if (res.error) {
    console.error(`[smoke-packaged] FAIL: spawn error ${res.error.message}`);
    process.exit(1);
  }
  if (!report) {
    console.error(`[smoke-packaged] FAIL: missing TTD_SMOKE_REPORT (exit=${res.status})`);
    console.error(combined);
    process.exit(1);
  }

  const manifest = fs.existsSync(manifestPath)
    ? JSON.parse(fs.readFileSync(manifestPath, "utf8"))
    : null;

  console.log(JSON.stringify({ manifest, smoke: report }, null, 2));

  const consoleErrorCount = Array.isArray(report.consoleErrors) ? report.consoleErrors.length : -1;
  const cloudOk = report.cloudBeforeExit?.ok === true;
  const audioBytesOk = report.probe?.audioBytes === 1024;
  const simDataOk =
    report.simProcess?.addonLoaded === true &&
    report.simProcess?.dataLoaded === true &&
    (report.simProcess?.error ?? null) === null;
  if (
    res.status !== 0 ||
    report.ok !== true ||
    report.isPackaged !== true ||
    consoleErrorCount !== 0 ||
    !cloudOk ||
    !audioBytesOk ||
    !simDataOk
  ) {
    console.error(
      `[smoke-packaged] FAIL: exit=${res.status} ok=${report.ok} isPackaged=${report.isPackaged} ` +
        `consoleErrors=${consoleErrorCount} cloudOk=${cloudOk} audioBytes=${report.probe?.audioBytes} simDataOk=${simDataOk}`,
    );
    process.exit(1);
  }

  console.log(
    `[smoke-packaged] PASS: packaged=${report.isPackaged}, ` +
      `audioRange=${report.probe?.audioRangeStatus} (${report.probe?.audioBytes} B, ${report.probe?.audioContentRange}), ` +
      `font=${report.probe?.fontStatus} (${report.probe?.fontUrlChecked}), ` +
      `transport=${report.probe?.transportText}, simHash=${report.probe?.simHashText}, ` +
      `steamOffline=${report.steam?.initResult?.offline}, ` +
      `fuses=${JSON.stringify(manifest?.fuses)}`,
  );
}

main().catch((err) => {
  console.error("[smoke-packaged] FAIL:", err instanceof Error ? (err.stack ?? err.message) : String(err));
  process.exit(1);
});
