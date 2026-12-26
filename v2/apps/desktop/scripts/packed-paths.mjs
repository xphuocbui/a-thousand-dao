/* global process */
/**
 * Shared platform-aware packaged output path and Electron helper resolver.
 * Keeps `pack-dir.mjs`, `verify_packaged_release.mjs`, `smoke-packaged.mjs`,
 * and `measure_desktop_rss.mjs` aligned on Windows, macOS (`.app`), and Linux.
 */
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";

export const PRODUCT_NAME = "Ten Thousand Daos";
export const APP_ID = "com.tenthousanddaos.game";

export function requiredNativeFilesForPlatform(platform = process.platform) {
  if (platform === "win32") {
    return ["napi-sim.node", "napi-steam.node", "steam_api64.dll"];
  }
  if (platform === "darwin") {
    return ["napi-sim.node", "napi-steam.node", "libsteam_api.dylib"];
  }
  return ["napi-sim.node", "napi-steam.node", "libsteam_api.so"];
}

/** Resolves platform-consistent paths under `<desktopRoot>/dist/packed/`. */
export function resolvePackedPaths(desktopRoot, platform = process.platform) {
  const v2Root = path.resolve(desktopRoot, "../..");
  const packedBaseDir = path.join(desktopRoot, "dist", "packed");
  const unpackedName = platform === "win32" ? "win-unpacked" : `${platform}-unpacked`;
  const unpackedDir = path.join(packedBaseDir, unpackedName);

  let appBundleDir = null;
  let exeName;
  let exePath;
  let resourcesDir;
  let manifestExecutable;

  if (platform === "win32") {
    exeName = `${PRODUCT_NAME}.exe`;
    exePath = path.join(unpackedDir, exeName);
    resourcesDir = path.join(unpackedDir, "resources");
    manifestExecutable = exeName;
  } else if (platform === "darwin") {
    appBundleDir = path.join(unpackedDir, `${PRODUCT_NAME}.app`);
    const macElectron = path.join(appBundleDir, "Contents", "MacOS", "Electron");
    const macNamed = path.join(appBundleDir, "Contents", "MacOS", PRODUCT_NAME);
    const hasNamed = fs.existsSync(macNamed);
    exeName = hasNamed && !fs.existsSync(macElectron) ? PRODUCT_NAME : "Electron";
    exePath = path.join(appBundleDir, "Contents", "MacOS", exeName);
    resourcesDir = path.join(appBundleDir, "Contents", "Resources");
    manifestExecutable = `${PRODUCT_NAME}.app/Contents/MacOS/${exeName}`;
  } else {
    exeName = PRODUCT_NAME;
    exePath = path.join(unpackedDir, exeName);
    resourcesDir = path.join(unpackedDir, "resources");
    manifestExecutable = exeName;
  }

  return {
    desktopRoot,
    v2Root,
    packedBaseDir,
    unpackedName,
    unpackedDir,
    appBundleDir,
    exeName,
    exePath,
    resourcesDir,
    appAsarPath: path.join(resourcesDir, "app.asar"),
    manifestPath: path.join(packedBaseDir, "build-manifest.json"),
    rssReportPath: path.join(packedBaseDir, "rss-report.json"),
    y200FixturePath: path.join(resourcesDir, "fixtures", "y200_prestate.json"),
    manifestExecutable,
    requiredNativeFiles: requiredNativeFilesForPlatform(platform),
  };
}

/** Resolves `@electron/asar` or `@electron/fuses` via `electron-builder`'s nested deps. */
export function resolveElectronTool(pkgName, importMetaUrl) {
  const req = createRequire(importMetaUrl);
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
