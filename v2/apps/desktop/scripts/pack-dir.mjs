#!/usr/bin/env node
/* global process, console, Buffer, TextDecoder, TextEncoder */
/**
 * Deterministic unpacked Electron production packager (`dir` target) with `@electron/fuses`.
 *
 * Uses the workspace-pinned `electron@45.8.2` runtime dist + `@electron/asar` + `@electron/fuses`
 * (resolved through `electron-builder` without modifying `node_modules` or needing network access):
 *   1. Stages JS-only `app.asar` (`dist/main`, `dist/preload`, `web-dist`, minimal `package.json`).
 *   2. Stages unpacked `resources/native/{napi-sim.node,napi-steam.node,steam_api64.dll}`.
 *   3. Stages `resources/assets/**` excluding `.import`, `icons/dao_do/_src`, legacy map JPGs,
 *      and superseded `portraits/cast/*__p1.webp` sets (zero `steam_appid.txt`, zero `electron-updater`).
 *   4. Applies `@electron/fuses` (`RunAsNode: false`, `EnableNodeCliInspectArguments: false`,
 *      `OnlyLoadAppFromAsar: true`).
 *   5. Verifies the staged directory layout and emits `build-manifest.json`.
 *
 * Output: `v2/apps/desktop/dist/packed/win-unpacked/` (already covered by `v2/.gitignore`).
 */
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { applyProductionFuses } from "./apply-fuses.mjs";
import {
  APP_ID,
  PRODUCT_NAME,
  requiredNativeFilesForPlatform,
  resolveElectronTool,
} from "./packed-paths.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");
const v2Root = path.resolve(desktopRoot, "../..");
const repoRoot = path.resolve(v2Root, "..");
const webDistDir = path.join(v2Root, "apps", "web", "dist");
const nativeSrcDir = path.join(desktopRoot, "native");
const repoAssetsDir = path.join(repoRoot, "assets");
const y200FixtureSrc = path.join(v2Root, "tests", "sim-oracle-tests", "fixtures", "y200_prestate.json");
const packedBaseDir = path.join(desktopRoot, "dist", "packed");
const outDir = path.join(
  packedBaseDir,
  process.platform === "win32" ? "win-unpacked" : `${process.platform}-unpacked`,
);
const stageAsarDir = path.join(packedBaseDir, "_asar_stage");

const SUPERSEDED_CAST_P1_RE = /^portraits\/cast\/[^/]+__p1\.webp$/i;
const REQUIRED_NATIVE_FILES = requiredNativeFilesForPlatform();

function loadAsarModule() {
  return resolveElectronTool("@electron/asar", import.meta.url);
}

function resolveElectronDistDir() {
  const req = createRequire(import.meta.url);
  const electronExe = req("electron");
  if (typeof electronExe !== "string" || !fs.existsSync(electronExe)) {
    throw new Error("Could not resolve installed Electron binary");
  }
  return path.dirname(electronExe);
}

function shouldExcludeAsset(relPosix) {
  if (relPosix.endsWith(".import")) {
    return true;
  }
  if (relPosix === "icons/dao_do/_src" || relPosix.startsWith("icons/dao_do/_src/")) {
    return true;
  }
  if (relPosix === "map/map_paper_16px.jpg" || relPosix === "map/map_near_relief.jpg") {
    return true;
  }
  if (SUPERSEDED_CAST_P1_RE.test(relPosix)) {
    return true;
  }
  return false;
}

function copyFilteredAssets(srcRoot, destRoot) {
  let copiedFiles = 0;
  let excludedFiles = 0;
  let copiedBytes = 0;

  function walk(curSrc, curDest, relPrefix) {
    fs.mkdirSync(curDest, { recursive: true });
    for (const entry of fs.readdirSync(curSrc, { withFileTypes: true })) {
      const rel = relPrefix ? `${relPrefix}/${entry.name}` : entry.name;
      if (shouldExcludeAsset(rel)) {
        excludedFiles += 1;
        continue;
      }
      const nextSrc = path.join(curSrc, entry.name);
      const nextDest = path.join(curDest, entry.name);
      if (entry.isDirectory()) {
        walk(nextSrc, nextDest, rel);
      } else if (entry.isFile()) {
        fs.copyFileSync(nextSrc, nextDest);
        copiedFiles += 1;
        copiedBytes += fs.statSync(nextSrc).size;
      }
    }
  }

  walk(srcRoot, destRoot, "");
  return { copiedFiles, excludedFiles, copiedBytes };
}

/**
 * Recreates the symlink at `s` as `d` (verbatim link target), replacing any existing entry at `d`.
 * Preserves macOS `Electron.app` framework links and Linux versioned `.so` links (RC15-6-08).
 */
function copySymlink(s, d) {
  fs.rmSync(d, { recursive: true, force: true });
  const target = fs.readlinkSync(s);
  let linkType;
  if (process.platform === "win32") {
    let isDir;
    try {
      isDir = fs.statSync(s).isDirectory();
    } catch {
      isDir = false;
    }
    linkType = isDir ? "junction" : "file";
  }
  fs.symlinkSync(target, d, linkType);
}

function copyDirClean(src, dest, skipDefaultAppAsar = false) {
  fs.mkdirSync(dest, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    if (
      skipDefaultAppAsar &&
      entry.name === "default_app.asar" &&
      path.basename(src).toLowerCase() === "resources"
    ) {
      continue;
    }
    const s = path.join(src, entry.name);
    const d = path.join(dest, entry.name);
    if (entry.isSymbolicLink()) {
      copySymlink(s, d);
    } else if (entry.isDirectory()) {
      copyDirClean(s, d, skipDefaultAppAsar);
    } else if (entry.isFile()) {
      fs.copyFileSync(s, d);
    }
  }
}

function resetDir(dir) {
  if (fs.existsSync(dir)) {
    fs.rmSync(dir, { recursive: true, force: true });
  }
  fs.mkdirSync(dir, { recursive: true });
}

function findSteamAppIdTxt(rootDir) {
  const hits = [];
  const stack = [rootDir];
  while (stack.length > 0) {
    const cur = stack.pop();
    for (const entry of fs.readdirSync(cur, { withFileTypes: true })) {
      const full = path.join(cur, entry.name);
      if (entry.isDirectory()) {
        stack.push(full);
      } else if (entry.name.toLowerCase() === "steam_appid.txt") {
        hits.push(full);
      }
    }
  }
  return hits;
}

async function main() {
  if (!fs.existsSync(path.join(desktopRoot, "dist", "main", "index.js"))) {
    throw new Error("Missing desktop dist/main/index.js; run `pnpm --dir v2 --filter desktop build` first.");
  }
  if (!fs.existsSync(path.join(webDistDir, "index.html"))) {
    throw new Error("Missing web dist/index.html; run `pnpm --dir v2 --filter web build` first.");
  }
  for (const file of REQUIRED_NATIVE_FILES) {
    if (!fs.existsSync(path.join(nativeSrcDir, file))) {
      throw new Error(`Missing staged native binary ${path.join(nativeSrcDir, file)}; run stage:native first.`);
    }
  }

  const electronDist = resolveElectronDistDir();
  const asar = loadAsarModule();
  const desktopPkg = JSON.parse(fs.readFileSync(path.join(desktopRoot, "package.json"), "utf8"));

  console.log(`[pack-dir] electron dist: ${electronDist}`);
  console.log(`[pack-dir] output dir:    ${outDir}`);

  resetDir(outDir);
  resetDir(stageAsarDir);

  // 1. Copy Electron runtime dist (excluding default_app.asar on all platforms incl. macOS .app).
  for (const entry of fs.readdirSync(electronDist, { withFileTypes: true })) {
    const src = path.join(electronDist, entry.name);
    const dest = path.join(outDir, entry.name);
    if (entry.isSymbolicLink()) {
      copySymlink(src, dest);
    } else if (entry.isDirectory()) {
      copyDirClean(src, dest, true);
    } else if (entry.isFile()) {
      fs.copyFileSync(src, dest);
    }
  }

  const isDarwin = process.platform === "darwin";
  const srcExeName = process.platform === "win32" ? "electron.exe" : "electron";
  const destExeName = process.platform === "win32" ? `${PRODUCT_NAME}.exe` : PRODUCT_NAME;
  let fuseTargetPath;
  let resourcesDir;
  let manifestExecutable;
  if (isDarwin) {
    const srcApp = path.join(outDir, "Electron.app");
    const destApp = path.join(outDir, `${PRODUCT_NAME}.app`);
    if (fs.existsSync(srcApp)) {
      fs.renameSync(srcApp, destApp);
    }
    const macExe = path.join(destApp, "Contents", "MacOS", "Electron");
    if (!fs.existsSync(macExe)) {
      throw new Error(`Expected macOS app bundle executable at ${macExe}`);
    }
    fuseTargetPath = destApp;
    resourcesDir = path.join(destApp, "Contents", "Resources");
    manifestExecutable = `${PRODUCT_NAME}.app/Contents/MacOS/Electron`;
  } else {
    const srcExePath = path.join(outDir, srcExeName);
    const exePath = path.join(outDir, destExeName);
    if (fs.existsSync(srcExePath)) {
      fs.renameSync(srcExePath, exePath);
    }
    if (!fs.existsSync(exePath)) {
      throw new Error(`Expected packaged executable at ${exePath}`);
    }
    fuseTargetPath = exePath;
    resourcesDir = path.join(outDir, "resources");
    manifestExecutable = destExeName;
  }

  // 2. Build JS-only app.asar (`dist/main`, `dist/preload`, `web-dist`, minimal `package.json`).
  copyDirClean(path.join(desktopRoot, "dist", "main"), path.join(stageAsarDir, "dist", "main"));
  copyDirClean(path.join(desktopRoot, "dist", "preload"), path.join(stageAsarDir, "dist", "preload"));
  copyDirClean(webDistDir, path.join(stageAsarDir, "web-dist"));
  // RC15-6-13: only `--with-smoke-fixtures` builds carry the packaged-smoke marker; retail asar never does.
  const withSmokeFixtures = process.argv.includes("--with-smoke-fixtures");
  const rawSteamAppId = desktopPkg.ttdSteamAppId;
  const parsedSteamAppId = typeof rawSteamAppId === "number" ? rawSteamAppId : Number(rawSteamAppId ?? "0");
  const runtimePkg = {
    name: "ten-thousand-daos",
    productName: PRODUCT_NAME,
    appId: APP_ID,
    version: desktopPkg.version ?? "0.1.0",
    main: "dist/main/index.js",
    ...(Number.isInteger(parsedSteamAppId) &&
    parsedSteamAppId > 0 &&
    parsedSteamAppId <= 0xffff_ffff
      ? { ttdSteamAppId: parsedSteamAppId }
      : {}),
    ...(withSmokeFixtures ? { ttdSmokeBuild: true } : {}),
  };
  fs.writeFileSync(
    path.join(stageAsarDir, "package.json"),
    JSON.stringify(runtimePkg, null, 2) + "\n",
    "utf8",
  );

  const appAsarPath = path.join(resourcesDir, "app.asar");
  await asar.createPackage(stageAsarDir, appAsarPath);
  fs.rmSync(stageAsarDir, { recursive: true, force: true });

  // 3. Stage unpacked native libraries under resources/native/.
  const nativeDestDir = path.join(resourcesDir, "native");
  fs.mkdirSync(nativeDestDir, { recursive: true });
  for (const file of REQUIRED_NATIVE_FILES) {
    fs.copyFileSync(path.join(nativeSrcDir, file), path.join(nativeDestDir, file));
  }

  // 4. Stage filtered assets/** under resources/assets/.
  const skipAssets = process.argv.includes("--skip-assets");
  let assetStats = { copiedFiles: 0, excludedFiles: 0, copiedBytes: 0 };
  if (!skipAssets) {
    console.log("[pack-dir] staging filtered assets/ (excluding .import, _src, superseded __p1.webp, legacy map JPGs)...");
    assetStats = copyFilteredAssets(repoAssetsDir, path.join(resourcesDir, "assets"));
  }

  // 4b. Stage resources/fixtures/y200_prestate.* ONLY when --with-smoke-fixtures is passed (omitted in retail builds).
  const fixturesDestDir = path.join(resourcesDir, "fixtures");
  let fixtureInfo = { staged: false, file: "fixtures/y200_prestate.json", bytes: 0 };
  if (withSmokeFixtures && fs.existsSync(y200FixtureSrc)) {
    fs.mkdirSync(fixturesDestDir, { recursive: true });
    const fixtureDest = path.join(fixturesDestDir, "y200_prestate.json");
    fs.copyFileSync(y200FixtureSrc, fixtureDest);
    fixtureInfo = {
      staged: true,
      file: "fixtures/y200_prestate.json",
      bytes: fs.statSync(fixtureDest).size,
    };
    try {
      const addon = createRequire(import.meta.url)(path.join(nativeDestDir, "napi-sim.node"));
      const sim = new addon.SimAddon("11");
      const stagedDataDir = path.join(resourcesDir, "assets", "data");
      const dataDir = fs.existsSync(stagedDataDir) ? stagedDataDir : path.join(repoAssetsDir, "data");
      if (typeof sim.loadGameDataDir === "function" && fs.existsSync(dataDir)) {
        const gdRes = JSON.parse(new TextDecoder().decode(sim.loadGameDataDir(dataDir)));
        if (!gdRes || gdRes.ok !== true) {
          throw new Error(
            `loadGameDataDir(${dataDir}) failed during y200 pre-encoding: ${String(gdRes?.error ?? "unknown")}`,
          );
        }
      }
      const rawJson = fs.readFileSync(y200FixtureSrc);
      const impRes = JSON.parse(new TextDecoder().decode(sim.importGodotJsonBytes(rawJson)));
      if (impRes && impRes.ok === true) {
        const enc = new TextEncoder();
        const snapRaw = sim.post(enc.encode(JSON.stringify({ kind: "command", command: { kind: "save_snapshot" }, locale: "en" })));
        const snap = JSON.parse(new TextDecoder().decode(snapRaw));
        if (snap && snap.kind === "save_snapshot" && typeof snap.ttd2_base64 === "string") {
          const rawTtd2 = Buffer.from(snap.ttd2_base64, "base64");
          const ttd2Dest = path.join(fixturesDestDir, "y200_prestate.ttd2");
          fs.writeFileSync(ttd2Dest, rawTtd2);
          fixtureInfo.ttd2File = "fixtures/y200_prestate.ttd2";
          fixtureInfo.ttd2Bytes = rawTtd2.length;
        } else {
          throw new Error(`save_snapshot failed during pre-encode: ${JSON.stringify(snap)}`);
        }
      } else {
        throw new Error("y200_prestate.json import did not succeed during pre-encoding");
      }
    } catch (err) {
      if (process.argv.includes("--allow-missing-ttd2")) {
        console.warn(
          `[pack-dir] WARN: skipped y200_prestate.ttd2 pre-encoding: ${err instanceof Error ? err.message : String(err)}`,
        );
      } else {
        throw new Error(
          `y200_prestate.ttd2 pre-encoding failed (pass --allow-missing-ttd2 to bypass): ${err instanceof Error ? err.message : String(err)}`,
          { cause: err },
        );
      }
    }
  } else if (withSmokeFixtures) {
    console.warn(`[pack-dir] WARN: Y200 fixture not found at ${y200FixtureSrc}; skipping resources/fixtures/ staging`);
  } else {
    console.log("[pack-dir] retail mode: omitting test fixtures (pass --with-smoke-fixtures for smoke/RSS builds)");
  }

  // 5. Apply production Electron fuses.
  await applyProductionFuses(fuseTargetPath);

  // 6. Verify forbidden files are absent (including inside app.asar).
  const asarEntries = asar.listPackage(appAsarPath);
  const asarSteamAppIdHits = asarEntries.filter((p) => path.posix.basename(p).toLowerCase() === "steam_appid.txt");
  if (asarSteamAppIdHits.length > 0) {
    throw new Error(`Forbidden steam_appid.txt found inside app.asar: ${asarSteamAppIdHits.join(", ")}`);
  }
  const asarUpdaterHits = asarEntries.filter((p) => p.toLowerCase().includes("electron-updater"));
  if (asarUpdaterHits.length > 0) {
    throw new Error(`Forbidden electron-updater entry found inside app.asar: ${asarUpdaterHits.join(", ")}`);
  }
  const steamAppIdHits = findSteamAppIdTxt(outDir);
  if (steamAppIdHits.length > 0) {
    throw new Error(`Forbidden steam_appid.txt found in package: ${steamAppIdHits.join(", ")}`);
  }
  if (fs.existsSync(path.join(resourcesDir, "default_app.asar"))) {
    throw new Error("default_app.asar must not remain in packaged resources/");
  }
  const updaterInPkg = ["dependencies", "devDependencies", "optionalDependencies", "peerDependencies"]
    .some((field) => desktopPkg[field] && Object.hasOwn(desktopPkg[field], "electron-updater"));
  if (updaterInPkg) {
    throw new Error("Forbidden electron-updater dependency present in desktop/package.json");
  }
  const updaterHits = [];
  const resStack = [resourcesDir];
  while (resStack.length > 0) {
    const cur = resStack.pop();
    for (const entry of fs.readdirSync(cur, { withFileTypes: true })) {
      if (entry.name.toLowerCase().includes("electron-updater")) {
        updaterHits.push(path.join(cur, entry.name));
      }
      if (entry.isDirectory()) {
        resStack.push(path.join(cur, entry.name));
      }
    }
  }
  if (updaterHits.length > 0) {
    throw new Error(`Forbidden electron-updater artifact(s) in resources/: ${updaterHits.join(", ")}`);
  }

  const manifest = {
    appId: APP_ID,
    productName: PRODUCT_NAME,
    version: runtimePkg.version,
    executable: manifestExecutable,
    asarBytes: fs.statSync(appAsarPath).size,
    nativeFiles: REQUIRED_NATIVE_FILES.map((f) => ({
      name: f,
      bytes: fs.statSync(path.join(nativeDestDir, f)).size,
    })),
    assets: assetStats,
    fixture: fixtureInfo,
    smokeBuild: withSmokeFixtures,
    fuses: {
      runAsNode: false,
      enableNodeCliInspectArguments: false,
      enableNodeOptionsEnvironmentVariable: false,
      onlyLoadAppFromAsar: true,
      grantFileProtocolExtraPrivileges: false,
    },
    steamAppIdTxtPresent: false,
    electronUpdaterPresent: false,
  };
  fs.writeFileSync(
    path.join(packedBaseDir, "build-manifest.json"),
    JSON.stringify(manifest, null, 2) + "\n",
    "utf8",
  );

  console.log(
    `[pack-dir] PASS: ${destExeName}, app.asar=${(manifest.asarBytes / (1024 * 1024)).toFixed(2)} MiB, ` +
      `native=${REQUIRED_NATIVE_FILES.length} files, ` +
      `assets=${assetStats.copiedFiles} files (${(assetStats.copiedBytes / (1024 * 1024)).toFixed(1)} MiB, excluded=${assetStats.excludedFiles} entries)`,
  );
}

main().catch((err) => {
  console.error("[pack-dir] FAIL:", err instanceof Error ? err.stack ?? err.message : String(err));
  process.exit(1);
});
