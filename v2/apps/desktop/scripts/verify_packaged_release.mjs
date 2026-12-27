#!/usr/bin/env node
/* global process, console */
/**
 * Wave 5 Lane 5C — Packaged Desktop / Steam Release Verifier.
 *
 * Verifies the unpacked Electron build under `v2/apps/desktop/dist/packed/`:
 *   1. `@electron/fuses` wire inspection directly on the executable binary.
 *   2. Zero `steam_appid.txt` anywhere in the unpacked tree or `app.asar`; zero
 *      `electron-updater` in `desktop/package.json`, `app.asar`, or `resources/`.
 *   3. Runs packaged executable `--smoke-exit` and verifies `app://`, HTTP `206` Range,
 *      `utilityProcess` `SimHost`, `NullSteam`, and pre-exit Steam Cloud SHA-256 verification.
 *   4. Runs `measure_desktop_rss.mjs` (or validates existing report with `--reuse-rss-report`)
 *      and asserts real-GPU process-tree WorkingSet peak `<= 1,400 MiB`.
 *
 * Usage:
 *   Retail: node v2/apps/desktop/scripts/verify_packaged_release.mjs
 *   Smoke:  node v2/apps/desktop/scripts/verify_packaged_release.mjs --allow-smoke-build [--reuse-rss-report]
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { resolveElectronTool, resolvePackedPaths } from "./packed-paths.mjs";
import { runOrReadRss } from "./release-rss-check.mjs";
import { validateBuildFlavorPreflight } from "./smoke-packaged.mjs";
import { spawnWithTreeKill } from "./spawn-with-tree-kill.mjs";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const desktopRoot = path.resolve(__dirname, "..");
const packedPaths = resolvePackedPaths(desktopRoot);
const {
  unpackedDir,
  exePath,
  resourcesDir,
  appAsarPath,
  manifestPath,
  requiredNativeFiles,
} = packedPaths;
const measureRssScript = path.join(__dirname, "measure_desktop_rss.mjs");
const desktopPkgPath = path.join(desktopRoot, "package.json");

const FUSE_DISABLE_BYTE = 48; // ASCII '0'
const FUSE_ENABLE_BYTE = 49; // ASCII '1'

function walkFiles(rootDir, matchFn) {
  const hits = [];
  if (!fs.existsSync(rootDir)) {
    return hits;
  }
  const stack = [rootDir];
  while (stack.length > 0) {
    const cur = stack.pop();
    for (const entry of fs.readdirSync(cur, { withFileTypes: true })) {
      const full = path.join(cur, entry.name);
      if (matchFn(full, entry)) {
        hits.push(path.relative(rootDir, full).split(path.sep).join("/"));
      }
      if (entry.isDirectory()) {
        stack.push(full);
      }
    }
  }
  hits.sort();
  return hits;
}

function pkgHasElectronUpdater(pkgObj) {
  const hits = [];
  if (typeof pkgObj !== "object" || pkgObj === null) {
    return hits;
  }
  for (const field of [
    "dependencies",
    "devDependencies",
    "optionalDependencies",
    "peerDependencies",
  ]) {
    const map = pkgObj[field];
    if (typeof map === "object" && map !== null && Object.hasOwn(map, "electron-updater")) {
      hits.push(`${field}.electron-updater`);
    }
  }
  if (typeof pkgObj.scripts === "object" && pkgObj.scripts !== null) {
    for (const [k, v] of Object.entries(pkgObj.scripts)) {
      if (typeof v === "string" && v.includes("electron-updater")) {
        hits.push(`scripts.${k}`);
      }
    }
  }
  return hits;
}

function decodeFuseByte(wire, index) {
  const raw = wire[index];
  if (raw === FUSE_DISABLE_BYTE) {
    return { value: false, raw };
  }
  if (raw === FUSE_ENABLE_BYTE) {
    return { value: true, raw };
  }
  return { value: null, raw: raw ?? null };
}

async function inspectFuses(failures) {
  const { getCurrentFuseWire, FuseV1Options } = resolveElectronTool(
    "@electron/fuses",
    import.meta.url,
  );
  const wire = await getCurrentFuseWire(exePath);
  const runAsNode = decodeFuseByte(wire, FuseV1Options.RunAsNode);
  const inspectArgs = decodeFuseByte(wire, FuseV1Options.EnableNodeCliInspectArguments);
  const nodeOptions = decodeFuseByte(wire, FuseV1Options.EnableNodeOptionsEnvironmentVariable);
  const onlyAsar = decodeFuseByte(wire, FuseV1Options.OnlyLoadAppFromAsar);
  const fileExtra = decodeFuseByte(wire, FuseV1Options.GrantFileProtocolExtraPrivileges);

  const ok =
    runAsNode.value === false &&
    inspectArgs.value === false &&
    nodeOptions.value === false &&
    onlyAsar.value === true &&
    fileExtra.value === false;
  if (!ok) {
    failures.push(
      `Electron fuses mismatch: RunAsNode=${runAsNode.value} (raw ${runAsNode.raw}), ` +
        `EnableNodeCliInspectArguments=${inspectArgs.value} (raw ${inspectArgs.raw}), ` +
        `EnableNodeOptionsEnvironmentVariable=${nodeOptions.value} (raw ${nodeOptions.raw}), ` +
        `OnlyLoadAppFromAsar=${onlyAsar.value} (raw ${onlyAsar.raw}), ` +
        `GrantFileProtocolExtraPrivileges=${fileExtra.value} (raw ${fileExtra.raw})`,
    );
  }
  return {
    ok,
    version: wire.version ?? null,
    RunAsNode: runAsNode.value,
    EnableNodeCliInspectArguments: inspectArgs.value,
    EnableNodeOptionsEnvironmentVariable: nodeOptions.value,
    OnlyLoadAppFromAsar: onlyAsar.value,
    GrantFileProtocolExtraPrivileges: fileExtra.value,
  };
}

function inspectPackageHygiene(failures) {
  const asar = resolveElectronTool("@electron/asar", import.meta.url);
  const desktopPkg = JSON.parse(fs.readFileSync(desktopPkgPath, "utf8"));
  const desktopUpdaterHits = pkgHasElectronUpdater(desktopPkg);

  const defaultAsarExists = fs.existsSync(path.join(resourcesDir, "default_app.asar"));
  if (defaultAsarExists) {
    failures.push("resources/default_app.asar must not remain in packaged build");
  }
  const appAsarExists = fs.existsSync(appAsarPath);
  if (!appAsarExists) {
    failures.push(`missing ${appAsarPath}`);
  }

  let asarPkgUpdaterHits = [];
  let asarUpdaterPaths = [];
  let asarSteamAppIdHits = [];
  let asarSmokeBuild = null;
  let asarEntryCount = 0;
  if (appAsarExists) {
    const entries = asar.listPackage(appAsarPath);
    asarEntryCount = entries.length;
    asarUpdaterPaths = entries.filter((p) => p.toLowerCase().includes("electron-updater"));
    asarSteamAppIdHits = entries.filter(
      (p) => path.posix.basename(p).toLowerCase() === "steam_appid.txt",
    );
    const asarPkgBuf = asar.extractFile(appAsarPath, "package.json");
    const asarPkg = JSON.parse(asarPkgBuf.toString("utf8"));
    asarPkgUpdaterHits = pkgHasElectronUpdater(asarPkg);
    asarSmokeBuild = typeof asarPkg.ttdSmokeBuild === "boolean" ? asarPkg.ttdSmokeBuild : null;
  }

  const resourceUpdaterHits = walkFiles(resourcesDir, (_full, entry) =>
    entry.name.toLowerCase().includes("electron-updater"),
  );
  const steamAppIdHits = walkFiles(
    unpackedDir,
    (_full, entry) => entry.isFile() && entry.name.toLowerCase() === "steam_appid.txt",
  );
  const stagedFixtures = walkFiles(
    path.join(resourcesDir, "fixtures"),
    (_full, entry) => entry.isFile(),
  );
  const missingNative = requiredNativeFiles.filter(
    (name) => !fs.existsSync(path.join(resourcesDir, "native", name)),
  );

  if (steamAppIdHits.length > 0 || asarSteamAppIdHits.length > 0) {
    failures.push(
      `forbidden steam_appid.txt found: fs=${JSON.stringify(steamAppIdHits)} asar=${JSON.stringify(asarSteamAppIdHits)}`,
    );
  }
  if (
    desktopUpdaterHits.length > 0 ||
    asarPkgUpdaterHits.length > 0 ||
    asarUpdaterPaths.length > 0 ||
    resourceUpdaterHits.length > 0
  ) {
    failures.push(
      `forbidden electron-updater references found: desktopPkg=${JSON.stringify(desktopUpdaterHits)} ` +
        `asarPkg=${JSON.stringify(asarPkgUpdaterHits)} asarPaths=${JSON.stringify(asarUpdaterPaths)} ` +
        `resources=${JSON.stringify(resourceUpdaterHits)}`,
    );
  }
  if (missingNative.length > 0) {
    failures.push(`missing native binaries in resources/native/: ${missingNative.join(", ")}`);
  }

  const manifest = fs.existsSync(manifestPath)
    ? JSON.parse(fs.readFileSync(manifestPath, "utf8"))
    : null;
  if (manifest === null) {
    failures.push(`missing build-manifest.json at ${manifestPath}`);
  } else {
    if (manifest.steamAppIdTxtPresent !== false || manifest.electronUpdaterPresent !== false) {
      failures.push("build-manifest.json reports forbidden steam_appid.txt or electron-updater");
    }
    if (manifest.version !== desktopPkg.version) {
      failures.push(
        `build-manifest.json version (${String(manifest.version)}) != desktop package.json (${String(desktopPkg.version)})`,
      );
    }
  }

  return {
    appAsarExists,
    appAsarBytes: appAsarExists ? fs.statSync(appAsarPath).size : 0,
    asarEntryCount,
    defaultAsarExists,
    steamAppIdHits,
    asarSteamAppIdHits,
    electronUpdater: {
      desktopPkg: desktopUpdaterHits,
      asarPkg: asarPkgUpdaterHits,
      asarPaths: asarUpdaterPaths,
      resources: resourceUpdaterHits,
    },
    missingNative,
    nativeFiles: requiredNativeFiles
      .filter((n) => !missingNative.includes(n))
      .map((name) => ({
        name,
        bytes: fs.statSync(path.join(resourcesDir, "native", name)).size,
      })),
    manifest,
    asarSmokeBuild,
    stagedFixtures,
  };
}

async function runPackagedSmoke(failures, hygiene) {
  // RC16-6-08: reject mis-flavored builds before spawning Electron `--smoke-exit`.
  const preflight = validateBuildFlavorPreflight(hygiene?.manifest ?? null, {
    requireSmokeBuild: true,
    asarSmokeBuild: hygiene?.asarSmokeBuild,
  });
  if (!preflight.ok) {
    failures.push(`packaged --smoke-exit pre-flight failed: ${preflight.error}`);
    return { ok: false, error: preflight.error };
  }
  const env = { ...process.env };
  delete env["ELECTRON_RUN_AS_NODE"];
  env["ELECTRON_ENABLE_LOGGING"] = "1";
  env["TTD_ALLOW_PACKAGED_SMOKE"] = "1";

  const res = await spawnWithTreeKill(exePath, ["--smoke-exit"], {
    cwd: unpackedDir,
    env,
    timeoutMs: 60_000,
  });

  if (res.error) {
    failures.push(`packaged --smoke-exit spawn error: ${res.error.message}`);
    return { ok: false, error: res.error.message };
  }

  const combined = `${res.stdout ?? ""}\n${res.stderr ?? ""}`;
  let smoke = null;
  for (const line of combined.split(/\r?\n/)) {
    if (line.startsWith("TTD_SMOKE_REPORT:")) {
      smoke = JSON.parse(line.slice("TTD_SMOKE_REPORT:".length));
    }
  }
  if (!smoke) {
    failures.push(`missing TTD_SMOKE_REPORT from --smoke-exit (exit=${res.status})`);
    return { ok: false, exitCode: res.status, stderr: (res.stderr ?? "").slice(-2000) };
  }

  const probe = smoke.probe ?? {};
  const cloud = smoke.cloudBeforeExit ?? {};
  const steamDiag = smoke.steam ?? {};
  const checks = {
    exitZero: res.status === 0,
    smokeOk: smoke.ok === true,
    isPackaged: smoke.isPackaged === true,
    index200: probe.indexStatus === 200 && probe.hasRoot === true,
    audioRange206:
      probe.audioRangeStatus === 206 &&
      probe.audioBytes === 1024 &&
      typeof probe.audioContentRange === "string" &&
      probe.audioContentRange.startsWith("bytes 0-1023/"),
    font200: probe.fontStatus === 200,
    utilityRoundtrip:
      smoke.simProcess?.addonLoaded === true &&
      smoke.simProcess?.dataLoaded === true &&
      (smoke.simProcess?.error ?? null) === null &&
      probe.transportText === "electron" &&
      typeof probe.simHashText === "string" &&
      probe.simHashText.trim().length > 0,
    nullSteamFallback:
      steamDiag.initReturnedCleanly === true &&
      steamDiag.initResult?.offline === true &&
      probe.overlayActive === false &&
      probe.unlockOffline === false,
    steamCloudVerified:
      steamDiag.extendedExportsPresent?.cloudVerify === true &&
      cloud.ok === true &&
      Number(cloud.rejectedCount ?? 0) === 0,
    zeroConsoleErrors: Array.isArray(smoke.consoleErrors) && smoke.consoleErrors.length === 0,
  };

  for (const [key, passed] of Object.entries(checks)) {
    if (!passed) {
      failures.push(`packaged --smoke-exit check '${key}' failed`);
    }
  }

  return {
    ok: Object.values(checks).every(Boolean),
    exitCode: res.status,
    checks,
    indexStatus: probe.indexStatus,
    audioUrl: probe.audioUrl,
    audioRangeStatus: probe.audioRangeStatus,
    audioBytes: probe.audioBytes,
    audioContentRange: probe.audioContentRange,
    fontStatus: probe.fontStatus,
    fontUrlChecked: probe.fontUrlChecked,
    transport: probe.transportText,
    simHash: probe.simHashText,
    steamMode: probe.steamStatus?.mode ?? null,
    steamOffline: steamDiag.initResult?.offline ?? null,
    cloudBeforeExit: {
      ok: cloud.ok ?? null,
      offline: cloud.offline ?? null,
      verifiedCount: cloud.verifiedCount ?? null,
      rejectedCount: cloud.rejectedCount ?? null,
      manifestSha256: cloud.manifestSha256 ?? null,
      reason: cloud.reason ?? null,
    },
    consoleErrorCount: Array.isArray(smoke.consoleErrors) ? smoke.consoleErrors.length : -1,
    smokeFailures: smoke.failures ?? [],
  };
}

/**
 * Resolves the verification plan for default retail release checks vs `--allow-smoke-build`
 * CI smoke/RSS runs (`RC17-6-01`).
 */
export function resolveVerificationPlan({ allowSmokeBuild = false } = {}) {
  const isSmokeMode = allowSmokeBuild === true;
  return {
    mode: isSmokeMode ? "smoke" : "retail",
    requireSmokeBuild: isSmokeMode,
    runSmoke: isSmokeMode,
    runRss: isSmokeMode,
    smokeSkipReason: isSmokeMode ? null : "retail_build_no_smoke_hook",
    rssSkipReason: isSmokeMode ? null : "retail_build_no_staged_fixtures",
  };
}

async function main() {
  const reuseRssReport = process.argv.includes("--reuse-rss-report");
  const allowSmokeBuild = process.argv.includes("--allow-smoke-build");
  const plan = resolveVerificationPlan({ allowSmokeBuild });
  const failures = [];

  if (!fs.existsSync(exePath)) {
    const out = {
      ok: false,
      mode: plan.mode,
      exePath,
      failures: [`Missing unpacked packaged executable: ${exePath}`],
    };
    console.log(JSON.stringify(out, null, 2));
    process.exit(1);
  }

  const fuses = await inspectFuses(failures);
  const hygiene = inspectPackageHygiene(failures);
  let smoke;
  let rss;
  if (plan.runSmoke) {
    smoke = await runPackagedSmoke(failures, hygiene);
    rss = await runOrReadRss({
      paths: packedPaths,
      measureRssScript,
      reuseReport: reuseRssReport,
      failures,
    });
  } else {
    const flavorCheck = validateBuildFlavorPreflight(hygiene.manifest, {
      requireSmokeBuild: plan.requireSmokeBuild,
      asarSmokeBuild: hygiene.asarSmokeBuild,
    });
    if (!flavorCheck.ok) {
      failures.push(`release build flavor pre-flight failed: ${flavorCheck.error}`);
    }
    if (hygiene.stagedFixtures.length > 0) {
      failures.push(
        `retail build must not contain staged test fixtures: ${JSON.stringify(hygiene.stagedFixtures)}`,
      );
    }
    smoke = { ok: true, skipped: true, reason: plan.smokeSkipReason };
    rss = { ok: true, skipped: true, reason: plan.rssSkipReason };
  }

  const summary = {
    ok: failures.length === 0,
    mode: plan.mode,
    unpackedDir,
    exePath,
    fuses,
    hygiene,
    smoke,
    rss,
    failures,
  };

  console.log(JSON.stringify(summary, null, 2));
  if (!summary.ok) {
    process.exit(1);
  }
}

// Only invoke CLI `main()` when executed directly (allows unit-testing `resolveVerificationPlan`).
if (process.argv[1] && path.resolve(process.argv[1]) === __filename) {
  main().catch((err) => {
    console.log(
      JSON.stringify(
        {
          ok: false,
          failures: [err instanceof Error ? (err.stack ?? err.message) : String(err)],
        },
        null,
        2,
      ),
    );
    process.exit(1);
  });
}
