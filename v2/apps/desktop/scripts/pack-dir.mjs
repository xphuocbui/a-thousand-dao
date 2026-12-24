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

const PRODUCT_NAME = "Ten Thousand Daos";
const APP_ID = "com.tenthousanddaos.game";
const SUPERSEDED_CAST_P1_RE = /^portraits\/cast\/[^/]+__p1\.webp$/i;
const REQUIRED_NATIVE_FILES =
  process.platform === "win32"
    ? ["napi-sim.node", "napi-steam.node", "steam_api64.dll"]
    : process.platform === "darwin"
      ? ["napi-sim.node", "napi-steam.node", "libsteam_api.dylib"]
      : ["napi-sim.node", "napi-steam.node", "libsteam_api.so"];

function loadAsarModule() {
  const req = createRequire(import.meta.url);
  try {
    return req("@electron/asar");
  } catch {
    const builderEntry = req.resolve("electron-builder");
    const builderReq = createRequire(builderEntry);
    const appBuilderLib = builderReq.resolve("app-builder-lib");
    const nestedReq = createRequire(appBuilderLib);
    return nestedReq("@electron/asar");
  }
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

function copyDirClean(src, dest) {
  fs.mkdirSync(dest, { recursive: true });
  for (const entry of fs.readdirSync(src, { withFileTypes: true })) {
    const s = path.join(src, entry.name);
    const d = path.join(dest, entry.name);
    if (entry.isDirectory()) {
      copyDirClean(s, d);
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

  // 1. Copy Electron runtime dist (excluding default_app.asar).
  for (const entry of fs.readdirSync(electronDist, { withFileTypes: true })) {
    const src = path.join(electronDist, entry.name);
    const dest = path.join(outDir, entry.name);
    if (entry.name === "resources") {
      fs.mkdirSync(dest, { recursive: true });
      for (const rEntry of fs.readdirSync(src, { withFileTypes: true })) {
        if (rEntry.name === "default_app.asar") {
          continue;
        }
        const rs = path.join(src, rEntry.name);
        const rd = path.join(dest, rEntry.name);
        if (rEntry.isDirectory()) {
          copyDirClean(rs, rd);
        } else if (rEntry.isFile()) {
          fs.copyFileSync(rs, rd);
        }
      }
      continue;
    }
    if (entry.isDirectory()) {
      copyDirClean(src, dest);
    } else if (entry.isFile()) {
      fs.copyFileSync(src, dest);
    }
  }

  const srcExeName = process.platform === "win32" ? "electron.exe" : "electron";
  const destExeName = process.platform === "win32" ? `${PRODUCT_NAME}.exe` : PRODUCT_NAME;
  const srcExePath = path.join(outDir, srcExeName);
  const exePath = path.join(outDir, destExeName);
  if (fs.existsSync(srcExePath)) {
    fs.renameSync(srcExePath, exePath);
  }
  if (!fs.existsSync(exePath)) {
    throw new Error(`Expected packaged executable at ${exePath}`);
  }

  // 2. Build JS-only app.asar (`dist/main`, `dist/preload`, `web-dist`, minimal `package.json`).
  copyDirClean(path.join(desktopRoot, "dist", "main"), path.join(stageAsarDir, "dist", "main"));
  copyDirClean(path.join(desktopRoot, "dist", "preload"), path.join(stageAsarDir, "dist", "preload"));
  copyDirClean(webDistDir, path.join(stageAsarDir, "web-dist"));
  const runtimePkg = {
    name: "ten-thousand-daos",
    productName: PRODUCT_NAME,
    appId: APP_ID,
    version: desktopPkg.version ?? "0.1.0",
    main: "dist/main/index.js",
  };
  fs.writeFileSync(
    path.join(stageAsarDir, "package.json"),
    JSON.stringify(runtimePkg, null, 2) + "\n",
    "utf8",
  );

  const resourcesDir = path.join(outDir, "resources");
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

  // 4b. Stage resources/fixtures/y200_prestate.json + pre-encoded y200_prestate.ttd2 (skips 180 MiB JSON DOM at runtime).
  const fixturesDestDir = path.join(resourcesDir, "fixtures");
  let fixtureInfo = { staged: false, file: "fixtures/y200_prestate.json", bytes: 0 };
  if (fs.existsSync(y200FixtureSrc)) {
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
        }
      }
    } catch (err) {
      console.warn(`[pack-dir] WARN: skipped y200_prestate.ttd2.b64 pre-encoding: ${err instanceof Error ? err.message : String(err)}`);
    }
  } else {
    console.warn(`[pack-dir] WARN: Y200 fixture not found at ${y200FixtureSrc}; skipping resources/fixtures/ staging`);
  }

  // 5. Apply production Electron fuses.
  await applyProductionFuses(exePath);

  // 6. Verify forbidden files are absent.
  const steamAppIdHits = findSteamAppIdTxt(outDir);
  if (steamAppIdHits.length > 0) {
    throw new Error(`Forbidden steam_appid.txt found in package: ${steamAppIdHits.join(", ")}`);
  }
  if (fs.existsSync(path.join(resourcesDir, "default_app.asar"))) {
    throw new Error("default_app.asar must not remain in packaged resources/");
  }

  const manifest = {
    appId: APP_ID,
    productName: PRODUCT_NAME,
    version: runtimePkg.version,
    executable: destExeName,
    asarBytes: fs.statSync(appAsarPath).size,
    nativeFiles: REQUIRED_NATIVE_FILES.map((f) => ({
      name: f,
      bytes: fs.statSync(path.join(nativeDestDir, f)).size,
    })),
    assets: assetStats,
    fixture: fixtureInfo,
    fuses: {
      runAsNode: false,
      enableNodeCliInspectArguments: false,
      onlyLoadAppFromAsar: true,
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
