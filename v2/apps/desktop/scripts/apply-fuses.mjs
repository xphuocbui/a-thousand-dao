#!/usr/bin/env node
/* global console */
/**
 * Applies production `@electron/fuses` (`RunAsNode: false`, `OnlyLoadAppFromAsar: true`)
 * to an unpacked Electron application binary.
 *
 * Used both as `electron-builder` `afterPack` hook and by `scripts/pack-dir.mjs`.
 */
import { createRequire } from "node:module";
import path from "node:path";
import process from "node:process";

function loadFusesModule() {
  const req = createRequire(import.meta.url);
  try {
    return req("@electron/fuses");
  } catch {
    // Resolve `@electron/fuses` via `electron-builder`'s dependency tree (pnpm isolated store).
    const builderEntry = req.resolve("electron-builder");
    const appBuilderReq = createRequire(builderEntry);
    const appBuilderLib = appBuilderReq.resolve("app-builder-lib");
    const nestedReq = createRequire(appBuilderLib);
    return nestedReq("@electron/fuses");
  }
}

export async function applyProductionFuses(exePath) {
  const { flipFuses, FuseVersion, FuseV1Options } = loadFusesModule();
  await flipFuses(exePath, {
    version: FuseVersion.V1,
    resetAdHocDarwinSignature: process.platform === "darwin",
    [FuseV1Options.RunAsNode]: false,
    [FuseV1Options.EnableNodeCliInspectArguments]: false,
    [FuseV1Options.EnableNodeOptionsEnvironmentVariable]: false,
    [FuseV1Options.OnlyLoadAppFromAsar]: true,
    [FuseV1Options.GrantFileProtocolExtraPrivileges]: false,
  });
  console.log(
    `[fuses] applied RunAsNode=false, EnableNodeCliInspectArguments=false, EnableNodeOptionsEnvironmentVariable=false, OnlyLoadAppFromAsar=true, GrantFileProtocolExtraPrivileges=false -> ${path.basename(exePath)}`,
  );
}

export default async function afterPack(context) {
  const productFilename = context.packager.appInfo.productFilename;
  const appOutDir = context.appOutDir;
  let exePath;
  if (context.electronPlatformName === "darwin") {
    exePath = path.join(appOutDir, `${productFilename}.app`);
  } else if (context.electronPlatformName === "win32") {
    exePath = path.join(appOutDir, `${productFilename}.exe`);
  } else {
    exePath = path.join(appOutDir, productFilename);
  }
  await applyProductionFuses(exePath);
}
