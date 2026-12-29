#!/usr/bin/env node
/* global process, console */
/**
 * Builds `napi-sim` and `napi-steam` cdylibs and stages them (plus any
 * Steamworks runtime shared library) into `v2/apps/desktop/native/`.
 *
 * Usage: node scripts/stage-native.mjs [--release]
 */
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");
const v2Root = path.resolve(desktopRoot, "../..");
const nativeDir = path.join(desktopRoot, "native");

const isRelease = process.argv.includes("--release");
const profile = isRelease ? "release-node" : "debug";
const targetDir = process.env["CARGO_TARGET_DIR"]
  ? path.resolve(process.env["CARGO_TARGET_DIR"])
  : path.join(v2Root, ".targets", "slot-0");

function platformLibName(crateName) {
  const snake = crateName.replaceAll("-", "_");
  if (process.platform === "win32") {
    return `${snake}.dll`;
  }
  if (process.platform === "darwin") {
    return `lib${snake}.dylib`;
  }
  return `lib${snake}.so`;
}

function steamRuntimeName() {
  if (process.platform === "win32") {
    return "steam_api64.dll";
  }
  if (process.platform === "darwin") {
    return "libsteam_api.dylib";
  }
  return "libsteam_api.so";
}

function findNewestSteamRuntime(profileDir, fileName) {
  const sysDir = path.join(profileDir, "build", "steamworks-sys");
  if (!fs.existsSync(sysDir)) {
    return null;
  }
  let best = null;
  let bestMtime = -1;
  for (const entry of fs.readdirSync(sysDir, { withFileTypes: true })) {
    if (!entry.isDirectory()) {
      continue;
    }
    const candidate = path.join(sysDir, entry.name, "out", fileName);
    if (!fs.existsSync(candidate)) {
      continue;
    }
    const mtime = fs.statSync(candidate).mtimeMs;
    if (mtime > bestMtime) {
      bestMtime = mtime;
      best = candidate;
    }
  }
  return best;
}

const cargoArgs = ["build", "-p", "napi-sim", "-p", "napi-steam"];
if (isRelease) {
  cargoArgs.push("--profile", "release-node");
}

console.log(`[stage-native] CARGO_TARGET_DIR=${targetDir}`);
console.log(`[stage-native] cargo ${cargoArgs.join(" ")}`);

const build = spawnSync("cargo", cargoArgs, {
  cwd: v2Root,
  env: {
    ...process.env,
    CARGO_TARGET_DIR: targetDir,
  },
  stdio: "inherit",
});

if (build.error) {
  console.error("[stage-native] failed to spawn cargo:", build.error.message);
  process.exit(1);
}
if (build.status !== 0) {
  process.exit(build.status ?? 1);
}

const profileDir = path.join(targetDir, profile);
fs.mkdirSync(nativeDir, { recursive: true });

const artifacts = [
  { crate: "napi-sim", destName: "napi-sim.node" },
  { crate: "napi-steam", destName: "napi-steam.node" },
];

for (const { crate, destName } of artifacts) {
  const src = path.join(profileDir, platformLibName(crate));
  const dest = path.join(nativeDir, destName);
  if (!fs.existsSync(src)) {
    console.error(`[stage-native] missing built library: ${src}`);
    process.exit(1);
  }
  fs.copyFileSync(src, dest);
  const size = fs.statSync(dest).size;
  console.log(`[stage-native] staged ${src} -> ${dest} (${size} bytes)`);
}

const stagedFiles = {
  "napi-sim.node": fs.statSync(path.join(nativeDir, "napi-sim.node")).size,
  "napi-steam.node": fs.statSync(path.join(nativeDir, "napi-steam.node")).size,
};

const steamLibName = steamRuntimeName();
const steamLibSrc = findNewestSteamRuntime(profileDir, steamLibName);
if (steamLibSrc !== null) {
  const steamLibDest = path.join(nativeDir, steamLibName);
  fs.copyFileSync(steamLibSrc, steamLibDest);
  const size = fs.statSync(steamLibDest).size;
  stagedFiles[steamLibName] = size;
  console.log(`[stage-native] staged ${steamLibSrc} -> ${steamLibDest} (${size} bytes)`);
} else if (process.argv.includes("--allow-missing-steam-dll")) {
  console.warn(`[stage-native] warning: ${steamLibName} not found under ${profileDir}/build/steamworks-sys (--allow-missing-steam-dll set)`);
} else {
  console.error(
    `[stage-native] error: ${steamLibName} not found under ${profileDir}/build/steamworks-sys (pass --allow-missing-steam-dll to bypass)`,
  );
  process.exit(1);
}

const stageMetaPath = path.join(nativeDir, "stage-meta.json");
const stageMeta = {
  profile,
  release: isRelease,
  platform: process.platform,
  arch: process.arch,
  stagedAt: new Date().toISOString(),
  files: stagedFiles,
};
fs.writeFileSync(stageMetaPath, JSON.stringify(stageMeta, null, 2) + "\n", "utf8");
console.log(`[stage-native] wrote ${stageMetaPath} (profile=${profile}, release=${isRelease})`);
