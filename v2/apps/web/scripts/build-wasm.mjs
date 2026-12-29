#!/usr/bin/env node
/* global process, console */
/**
 * Canonical `edge/sim-wasm` build script for Web release and parity tests.
 *
 * Compiles `sim-wasm` with Cargo's `[profile.release-wasm]` (`opt-level = "z"`,
 * `lto = "fat"`, `codegen-units = 1`, `panic = "abort"`, `strip = "symbols"`)
 * via `wasm-pack build --target web --profile release-wasm --no-opt`, then runs
 * Binaryen `wasm-opt` with the exact flag list parsed from
 * `[package.metadata.wasm-pack.profile.release]` in `v2/edge/sim-wasm/Cargo.toml`
 * (single source of truth).
 *
 * Fail-closed in release mode: exits non-zero if `WASM_OPT` points to an invalid
 * executable or if `wasm-opt` cannot be located (unless `--no-opt`, `--dev`, or
 * `--allow-missing-wasm-opt` is explicitly passed).
 *
 * Usage:
 *   node v2/apps/web/scripts/build-wasm.mjs [--dev] [--no-opt] [--allow-missing-wasm-opt]
 */
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import zlib from "node:zlib";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const webRoot = path.resolve(__dirname, "..");
const v2Root = path.resolve(webRoot, "../..");
const repoRoot = path.resolve(v2Root, "..");
const simWasmDir = path.join(v2Root, "edge", "sim-wasm");
const simWasmCargoTomlPath = path.join(simWasmDir, "Cargo.toml");
const wasmPkgDir = path.join(simWasmDir, "pkg");
const wasmBinPath = path.join(wasmPkgDir, "sim_wasm_bg.wasm");

const RELEASE_META_HEADER = "[package.metadata.wasm-pack.profile.release]";

function formatMiB(bytes) {
  return `${(bytes / (1024 * 1024)).toFixed(3)} MiB`;
}

function measureWasm(filePath) {
  const data = fs.readFileSync(filePath);
  const gzipBytes = zlib.gzipSync(data, { level: 9 }).byteLength;
  return { rawBytes: data.byteLength, gzipBytes };
}

/**
 * Strips `# ...` comments outside quoted TOML strings on a single line.
 */
function stripTomlLineComment(line) {
  let inDouble = false;
  let inSingle = false;
  let escaped = false;
  for (let i = 0; i < line.length; i++) {
    const ch = line[i];
    if (inDouble) {
      if (escaped) {
        escaped = false;
      } else if (ch === "\\") {
        escaped = true;
      } else if (ch === '"') {
        inDouble = false;
      }
      continue;
    }
    if (inSingle) {
      if (ch === "'") {
        inSingle = false;
      }
      continue;
    }
    if (ch === '"') {
      inDouble = true;
    } else if (ch === "'") {
      inSingle = true;
    } else if (ch === "#") {
      return line.slice(0, i);
    }
  }
  return line;
}

/**
 * Parses the `wasm-opt = [ ... ]` string array under
 * `[package.metadata.wasm-pack.profile.release]` from `sim-wasm/Cargo.toml`.
 */
export function parseWasmOptFlagsFromCargoToml(tomlText) {
  const lines = tomlText.split(/\r?\n/);
  let inReleaseMeta = false;
  let collecting = false;
  let rawArray = "";

  for (const rawLine of lines) {
    const line = stripTomlLineComment(rawLine).trim();
    if (line.length === 0) {
      continue;
    }
    if (!collecting && line.startsWith("[") && line.endsWith("]")) {
      inReleaseMeta = line === RELEASE_META_HEADER;
      continue;
    }
    if (!inReleaseMeta) {
      continue;
    }
    if (!collecting) {
      const match = /^wasm-opt\s*=\s*(.*)$/.exec(line);
      if (!match) {
        continue;
      }
      const rhs = match[1].trim();
      if (!rhs.startsWith("[")) {
        throw new Error(
          `Expected array for wasm-opt under ${RELEASE_META_HEADER}, got: ${rhs}`,
        );
      }
      collecting = true;
      rawArray = rhs;
      if (rhs.includes("]")) {
        break;
      }
    } else {
      rawArray += `\n${line}`;
      if (line.includes("]")) {
        break;
      }
    }
  }

  if (!collecting) {
    throw new Error(
      `Missing \`wasm-opt = [...]\` under ${RELEASE_META_HEADER} in sim-wasm/Cargo.toml`,
    );
  }
  const closeIdx = rawArray.indexOf("]");
  if (closeIdx === -1) {
    throw new Error(
      `Unterminated \`wasm-opt\` array under ${RELEASE_META_HEADER} in sim-wasm/Cargo.toml`,
    );
  }
  const inner = rawArray.slice(1, closeIdx);
  const flags = [];
  let idx = 0;
  while (idx < inner.length) {
    while (idx < inner.length && /[\s,]/.test(inner[idx])) {
      idx++;
    }
    if (idx >= inner.length) {
      break;
    }
    const quote = inner[idx];
    if (quote !== '"' && quote !== "'") {
      throw new Error(
        `Unexpected token in \`wasm-opt\` array near: ${inner.slice(idx, idx + 24)}`,
      );
    }
    idx++;
    let value = "";
    let closed = false;
    while (idx < inner.length) {
      const ch = inner[idx++];
      if (quote === '"' && ch === "\\") {
        if (idx >= inner.length) {
          throw new Error("Unterminated escape sequence in `wasm-opt` array");
        }
        value += inner[idx++];
        continue;
      }
      if (ch === quote) {
        closed = true;
        break;
      }
      value += ch;
    }
    if (!closed || value.length === 0) {
      throw new Error("Invalid or empty string entry in `wasm-opt` array");
    }
    flags.push(value);
  }

  if (flags.length === 0) {
    throw new Error(
      `Empty \`wasm-opt\` array under ${RELEASE_META_HEADER} in sim-wasm/Cargo.toml`,
    );
  }
  return flags;
}

export function isBatchScriptPath(candidate, platform = process.platform) {
  return platform === "win32" && /\.(cmd|bat)$/i.test(candidate);
}

function quoteCmdArg(arg) {
  if (/[\s"&|<>^()%]/.test(arg)) {
    return `"${arg.replace(/"/g, '""')}"`;
  }
  return arg;
}

export function spawnWasmOpt(
  candidate,
  cliArgs,
  options = {},
  platform = process.platform,
) {
  if (isBatchScriptPath(candidate, platform)) {
    const comspec = process.env["ComSpec"] || "cmd.exe";
    const commandLine = [candidate, ...cliArgs].map(quoteCmdArg).join(" ");
    return spawnSync(comspec, ["/d", "/s", "/c", `"${commandLine}"`], {
      ...options,
      windowsVerbatimArguments: true,
    });
  }
  return spawnSync(candidate, cliArgs, options);
}

function defaultIsRunnableWasmOpt(candidate, platform = process.platform) {
  const probe = spawnWasmOpt(candidate, ["--version"], { stdio: "ignore" }, platform);
  return !probe.error && probe.status === 0;
}

/**
 * Returns candidate `wasm-pack` cache root directories in priority order for
 * Windows, macOS (`~/Library/Caches/.wasm-pack`), and Linux (`$XDG_CACHE_HOME`
 * + `~/.cache/.wasm-pack`).
 */
export function getWasmPackCacheRoots(
  platform = process.platform,
  env = process.env,
  homedir = os.homedir(),
) {
  const roots = [];
  const pushUnique = (dirPath) => {
    if (dirPath && !roots.includes(dirPath)) {
      roots.push(dirPath);
    }
  };
  if (platform === "win32" && env["LOCALAPPDATA"]) {
    pushUnique(path.join(env["LOCALAPPDATA"], ".wasm-pack"));
  }
  if (platform === "darwin" && homedir) {
    pushUnique(path.join(homedir, "Library", "Caches", ".wasm-pack"));
  }
  if (env["XDG_CACHE_HOME"]) {
    pushUnique(path.join(env["XDG_CACHE_HOME"], ".wasm-pack"));
  }
  if (homedir) {
    pushUnique(path.join(homedir, ".cache", ".wasm-pack"));
  }
  return roots;
}

function getWasmOptExecutableNames(platform = process.platform) {
  return platform === "win32" ? ["wasm-opt.exe", "wasm-opt.cmd"] : ["wasm-opt"];
}

/**
 * Resolves the `wasm-opt` binary.
 *
 * - If `WASM_OPT` is set and not runnable, throws an error (fail-closed; never
 *   silently falls back to PATH or cache).
 * - Otherwise probes PATH (`wasm-opt.exe` + `wasm-opt.cmd` on Windows,
 *   `wasm-opt` on Unix) and platform `wasm-pack` caches sorted by `mtimeMs`
 *   descending.
 */
export function resolveWasmOptBinary({
  platform = process.platform,
  env = process.env,
  homedir = os.homedir(),
  isRunnable = (candidate) => defaultIsRunnableWasmOpt(candidate, platform),
  fsApi = fs,
} = {}) {
  const envOverride = env["WASM_OPT"]?.trim();
  if (envOverride) {
    if (!isRunnable(envOverride)) {
      throw new Error(
        `WASM_OPT="${envOverride}" is not runnable (failed \`--version\` probe). ` +
          `Fix or unset WASM_OPT before running build-wasm.mjs.`,
      );
    }
    return envOverride;
  }

  const exeNames = getWasmOptExecutableNames(platform);
  for (const exeName of exeNames) {
    if (isRunnable(exeName)) {
      return exeName;
    }
  }

  const cacheRoots = getWasmPackCacheRoots(platform, env, homedir);
  for (const root of cacheRoots) {
    if (!fsApi.existsSync(root)) {
      continue;
    }
    const entries = fsApi
      .readdirSync(root, { withFileTypes: true })
      .filter((e) => e.isDirectory() && e.name.startsWith("wasm-opt-"))
      .map((e) => {
        const dirPath = path.join(root, e.name);
        let mtimeMs = 0;
        try {
          mtimeMs = fsApi.statSync(dirPath).mtimeMs;
        } catch {
          // Leave mtimeMs at 0 if stat fails.
        }
        return { name: e.name, dirPath, mtimeMs };
      })
      .sort((a, b) => b.mtimeMs - a.mtimeMs || b.name.localeCompare(a.name));

    for (const entry of entries) {
      for (const exeName of exeNames) {
        const candidate = path.join(entry.dirPath, "bin", exeName);
        if (fsApi.existsSync(candidate) && isRunnable(candidate)) {
          return candidate;
        }
      }
    }
  }
  return null;
}

function main() {
  const args = new Set(process.argv.slice(2));
  const isDev = args.has("--dev");
  const skipOpt = args.has("--no-opt") || isDev;
  const allowMissingWasmOpt = args.has("--allow-missing-wasm-opt");

  let wasmOptFlags = [];
  let wasmOptBin = null;
  if (!skipOpt) {
    try {
      const cargoTomlText = fs.readFileSync(simWasmCargoTomlPath, "utf8");
      wasmOptFlags = parseWasmOptFlagsFromCargoToml(cargoTomlText);
    } catch (err) {
      console.error(
        `[build-wasm] FAIL: unable to read wasm-opt flags from ${simWasmCargoTomlPath}: ${err.message}`,
      );
      process.exit(1);
    }

    try {
      wasmOptBin = resolveWasmOptBinary();
    } catch (err) {
      console.error(`[build-wasm] FAIL: ${err.message}`);
      process.exit(1);
    }

    if (!wasmOptBin) {
      if (allowMissingWasmOpt) {
        console.warn(
          "[build-wasm] WARN: wasm-opt not found; continuing because --allow-missing-wasm-opt was passed.",
        );
      } else {
        console.error(
          "[build-wasm] FAIL: wasm-opt not found on PATH, WASM_OPT, or wasm-pack caches.\n" +
            "  Install Binaryen (`wasm-opt`), set WASM_OPT=/path/to/wasm-opt, or seed wasm-pack's cache\n" +
            "  (pass --allow-missing-wasm-opt only for local unoptimized fallback builds).",
        );
        process.exit(1);
      }
    }
  }

  const rawTargetDir = process.env["CARGO_TARGET_DIR"];
  const targetDir = rawTargetDir
    ? path.isAbsolute(rawTargetDir)
      ? rawTargetDir
      : path.resolve(repoRoot, rawTargetDir)
    : path.join(v2Root, ".targets", "slot-0");

  const wasmPackArgs = isDev
    ? ["build", "--target", "web", "--dev", "--no-opt"]
    : ["build", "--target", "web", "--profile", "release-wasm", "--no-opt"];

  console.log(
    `[build-wasm] running wasm-pack ${wasmPackArgs.join(" ")} (CARGO_TARGET_DIR=${targetDir})`,
  );

  const packRes = spawnSync("wasm-pack", wasmPackArgs, {
    cwd: simWasmDir,
    env: { ...process.env, CARGO_TARGET_DIR: targetDir },
    stdio: "inherit",
  });
  if (packRes.error || packRes.status !== 0) {
    console.error(
      `[build-wasm] FAIL: wasm-pack exited with ${packRes.error?.message ?? packRes.status}`,
    );
    process.exit(1);
  }

  if (!fs.existsSync(wasmBinPath)) {
    console.error(`[build-wasm] FAIL: expected WASM output missing at ${wasmBinPath}`);
    process.exit(1);
  }

  const before = measureWasm(wasmBinPath);
  console.log(
    `[build-wasm] cargo output: raw=${formatMiB(before.rawBytes)}  gzip=${formatMiB(before.gzipBytes)}`,
  );

  if (skipOpt || !wasmOptBin) {
    console.log("[build-wasm] skipping wasm-opt pass.");
    process.exit(0);
  }

  const tempOptPath = path.join(wasmPkgDir, `sim_wasm_bg.opt.${process.pid}.wasm`);
  console.log(
    `[build-wasm] running wasm-opt (${wasmOptBin}) with ${wasmOptFlags.length} flags from sim-wasm/Cargo.toml...`,
  );

  try {
    const optRes = spawnWasmOpt(
      wasmOptBin,
      [...wasmOptFlags, wasmBinPath, "-o", tempOptPath],
      { cwd: simWasmDir, stdio: "inherit" },
    );
    if (optRes.error || optRes.status !== 0) {
      console.error(
        `[build-wasm] FAIL: wasm-opt exited with ${optRes.error?.message ?? optRes.status}`,
      );
      process.exit(1);
    }
    fs.renameSync(tempOptPath, wasmBinPath);
  } finally {
    if (fs.existsSync(tempOptPath)) {
      fs.rmSync(tempOptPath, { force: true });
    }
  }

  const after = measureWasm(wasmBinPath);
  console.log(
    `[build-wasm] PASS: wasm-opt output: raw=${formatMiB(after.rawBytes)}  gzip=${formatMiB(after.gzipBytes)}`,
  );
}

if (process.argv[1] && path.resolve(process.argv[1]) === __filename) {
  main();
}
