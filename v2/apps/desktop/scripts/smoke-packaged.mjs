#!/usr/bin/env node
/* global process, console */
/**
 * Runs the unpacked packaged Electron executable (`Ten Thousand Daos.exe --smoke-exit`)
 * and verifies `app://` index load, HTTP `206` Range audio streaming, local font serving,
 * `utilityProcess` `SimHost` roundtrip, and `NullSteam` fallback with zero fatal errors.
 *
 * Usage: node v2/apps/desktop/scripts/smoke-packaged.mjs
 */
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");
const packedBase = path.join(desktopRoot, "dist", "packed");
const exeName = process.platform === "win32" ? "Ten Thousand Daos.exe" : "Ten Thousand Daos";
const unpackedName = process.platform === "win32" ? "win-unpacked" : `${process.platform}-unpacked`;
const exePath = path.join(packedBase, unpackedName, exeName);
const manifestPath = path.join(packedBase, "build-manifest.json");

if (!fs.existsSync(exePath)) {
  console.error(`[smoke-packaged] FAIL: missing ${exePath}`);
  process.exit(1);
}

const env = { ...process.env };
delete env["ELECTRON_RUN_AS_NODE"];
env["ELECTRON_ENABLE_LOGGING"] = "1";

console.log(`[smoke-packaged] launching ${exePath} --smoke-exit`);
const res = spawnSync(exePath, ["--smoke-exit"], {
  cwd: path.dirname(exePath),
  env,
  encoding: "utf8",
  timeout: 60000,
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

if (res.status !== 0 || report.ok !== true || report.isPackaged !== true) {
  console.error(`[smoke-packaged] FAIL: exit=${res.status} ok=${report.ok} isPackaged=${report.isPackaged}`);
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
