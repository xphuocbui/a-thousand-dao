#!/usr/bin/env node
/* global process, console */
/**
 * Web release bundle budget gate for `v2/apps/web/dist/`.
 *
 * Measures raw and gzipped sizes of `dist/assets/*.{js,css,wasm}` (core bundle),
 * reports static font files under `dist/fonts/` separately, and asserts that the
 * core JS + CSS + WASM gzipped total is <= 20.0 MiB.
 *
 * Usage: node v2/apps/web/scripts/check_bundle_budget.mjs
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import zlib from "node:zlib";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const webRoot = path.resolve(__dirname, "..");
const distDir = path.join(webRoot, "dist");
const assetsDir = path.join(distDir, "assets");
const fontsDir = path.join(distDir, "fonts");

const MAX_CORE_GZIP_BYTES = 20 * 1024 * 1024; // 20.0 MiB
const CORE_EXTS = new Set([".js", ".css", ".wasm"]);
const FONT_EXTS = new Set([".woff2", ".ttf", ".otf"]);

function formatMiB(bytes) {
  return `${(bytes / (1024 * 1024)).toFixed(3)} MiB`;
}

function measureDir(dir, extFilter) {
  if (!fs.existsSync(dir)) {
    return [];
  }
  const rows = [];
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (!entry.isFile()) {
      continue;
    }
    const ext = path.extname(entry.name).toLowerCase();
    if (!extFilter.has(ext)) {
      continue;
    }
    const full = path.join(dir, entry.name);
    const data = fs.readFileSync(full);
    const gzip = zlib.gzipSync(data, { level: 9 }).byteLength;
    rows.push({
      file: entry.name,
      ext,
      rawBytes: data.byteLength,
      gzipBytes: gzip,
    });
  }
  rows.sort((a, b) => b.gzipBytes - a.gzipBytes);
  return rows;
}

if (!fs.existsSync(assetsDir)) {
  console.error(`[bundle-budget] FAIL: missing build output directory ${assetsDir}`);
  process.exit(1);
}

const coreFiles = measureDir(assetsDir, CORE_EXTS);
const fontFiles = measureDir(fontsDir, FONT_EXTS);

const byExt = { ".js": 0, ".css": 0, ".wasm": 0 };
const rawByExt = { ".js": 0, ".css": 0, ".wasm": 0 };
let coreRawTotal = 0;
let coreGzipTotal = 0;
for (const row of coreFiles) {
  coreRawTotal += row.rawBytes;
  coreGzipTotal += row.gzipBytes;
  if (row.ext in byExt) {
    byExt[row.ext] += row.gzipBytes;
    rawByExt[row.ext] += row.rawBytes;
  }
}

const fontRawTotal = fontFiles.reduce((acc, r) => acc + r.rawBytes, 0);
const fontGzipTotal = fontFiles.reduce((acc, r) => acc + r.gzipBytes, 0);

console.log("=== Web Release Core Bundle (dist/assets/*.{js,css,wasm}) ===");
for (const row of coreFiles) {
  console.log(
    `  ${row.file.padEnd(44)} raw=${formatMiB(row.rawBytes).padStart(10)}  gzip=${formatMiB(row.gzipBytes).padStart(10)}`,
  );
}
console.log(
  `  Totals by ext: JS=${formatMiB(byExt[".js"])} (raw ${formatMiB(rawByExt[".js"])}), ` +
    `CSS=${formatMiB(byExt[".css"])} (raw ${formatMiB(rawByExt[".css"])}), ` +
    `WASM=${formatMiB(byExt[".wasm"])} (raw ${formatMiB(rawByExt[".wasm"])})`,
);
console.log(
  `  Core Total: raw=${formatMiB(coreRawTotal)}  gzip=${formatMiB(coreGzipTotal)}  budget=${formatMiB(MAX_CORE_GZIP_BYTES)}`,
);

console.log("\n=== Static Local Fonts (dist/fonts/, reported separately) ===");
for (const row of fontFiles) {
  console.log(
    `  ${row.file.padEnd(44)} raw=${formatMiB(row.rawBytes).padStart(10)}  gzip=${formatMiB(row.gzipBytes).padStart(10)}`,
  );
}
console.log(`  Fonts Total: raw=${formatMiB(fontRawTotal)}  gzip=${formatMiB(fontGzipTotal)}`);

const hasWasm = coreFiles.some((r) => r.ext === ".wasm");
if (!hasWasm) {
  console.error("[bundle-budget] FAIL: no .wasm asset found in dist/assets/");
  process.exit(1);
}
if (coreGzipTotal > MAX_CORE_GZIP_BYTES) {
  console.error(
    `[bundle-budget] FAIL: core gzip ${formatMiB(coreGzipTotal)} exceeds budget ${formatMiB(MAX_CORE_GZIP_BYTES)}`,
  );
  process.exit(1);
}
console.log(
  `\n[bundle-budget] PASS: core gzip ${formatMiB(coreGzipTotal)} <= ${formatMiB(MAX_CORE_GZIP_BYTES)}`,
);
