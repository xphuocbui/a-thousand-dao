import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { registerAppProtocol } from "./app-protocol.js";
import { registerIpcHandlers } from "./ipc-handlers.js";
import {
  installCspHeaders,
  isAllowedNavigationUrl,
  isAllowedPermission,
  isPackagedSmokeAllowed,
  parseValidSteamAppId,
  quarantineRejectedSaves,
  resolveDevOrigin,
  resolveDevServerUrl,
  resolveSteamAppIdFromConfig,
} from "./security.js";
import { drainAllSaveSlotOps } from "./save-slots.js";
import {
  buildSimSettingsPatch,
  drainAllSettingsWrites,
  normalizeWindowMode,
  readInitialVsyncPreference,
  readSettingsFile,
  type DesktopDisplayWindowMode,
} from "./settings-store.js";
import { createSimBroker } from "./sim-broker.js";
import { inspectAndPromoteCrashRecovery } from "./sim-persistence.js";
import { runSmokeExitCheck } from "./smoke-runner.js";
import {
  app,
  BrowserWindow,
  dialog,
  Menu,
  protocol,
  session,
} from "electron";
import { initSteamBeforeReady, type CloudSyncReport } from "./steam-controller.js";

const ALLOW_IN_PROCESS_GPU = process.argv.includes("--in-process-gpu");
const IS_SPIKE_MODE = !app.isPackaged && process.argv.includes("--spike");

/** Reads the packaged `package.json` build metadata (`ttdSteamAppId`, `ttdSmokeBuild`); `{}` when absent. */
function readPackagedMeta(): Record<string, unknown> {
  try {
    const pkgPath = path.resolve(__dirname, "../../package.json");
    if (!fs.existsSync(pkgPath)) {
      return {};
    }
    const parsed: unknown = JSON.parse(fs.readFileSync(pkgPath, "utf8"));
    if (typeof parsed === "object" && parsed !== null) {
      return parsed as Record<string, unknown>;
    }
  } catch {
    // Missing or unreadable build metadata falls back to empty.
  }
  return {};
}

// RC15-6-13: a retail packaged binary ignores ambient `TTD_ALLOW_PACKAGED_SMOKE=1` unless it was
// built with `pack-dir.mjs --with-smoke-fixtures` (which stamps `ttdSmokeBuild: true`).
const PACKAGED_SMOKE_ALLOWED = isPackagedSmokeAllowed({
  isPackaged: app.isPackaged,
  envAllow: process.env["TTD_ALLOW_PACKAGED_SMOKE"],
  ttdSmokeBuild: readPackagedMeta()["ttdSmokeBuild"],
});
const IS_SMOKE_EXIT_MODE = PACKAGED_SMOKE_ALLOWED && process.argv.includes("--smoke-exit");
let tempUserDataDir: string | null = null;

function readPackagedSteamAppId(): number {
  return parseValidSteamAppId(readPackagedMeta()["ttdSteamAppId"]);
}

function resolveSteamAppId(): number {
  return resolveSteamAppIdFromConfig({
    isPackaged: app.isPackaged,
    isSmokeExit: IS_SMOKE_EXIT_MODE,
    packagedAppId: readPackagedSteamAppId(),
    envAppId: process.env["TTD_STEAM_APP_ID"],
  });
}

const STEAM_APP_ID = resolveSteamAppId();

/** Register `app://` before `app.whenReady()` so `<audio>` streaming and fetch work with Range requests. */
protocol.registerSchemesAsPrivileged([
  {
    scheme: "app",
    privileges: {
      standard: true,
      secure: true,
      supportFetchAPI: true,
      stream: true,
      corsEnabled: true,
    },
  },
]);

// Blueprint §3.3 startup order: Steam before whenReady(), then Chromium switches, then single-instance lock.
const steam = initSteamBeforeReady(STEAM_APP_ID, IS_SPIKE_MODE);
app.commandLine.appendSwitch("disable-renderer-backgrounding");
// Run audio in-process so a single-window desktop game doesn't pay ~88 MiB for a duplicate AudioService process.
app.commandLine.appendSwitch("disable-features", "AudioServiceOutOfProcess");
// No `--smoke-exit` requirement here: the RSS and screenshot tools drive a smoke build interactively
// and rely on this override to stay out of the real user data. Retail builds lack the marker.
const canOverrideUserData = PACKAGED_SMOKE_ALLOWED;
const explicitUserData = canOverrideUserData ? process.env["TTD_USER_DATA_DIR"] : undefined;
if (typeof explicitUserData === "string" && explicitUserData.length > 0) {
  app.setPath("userData", path.resolve(explicitUserData));
} else if (IS_SPIKE_MODE || IS_SMOKE_EXIT_MODE) {
  tempUserDataDir = path.join(os.tmpdir(), `ttd-v2-check-${process.pid}`);
  app.setPath("userData", tempUserDataDir);
}
// `--in-process-gpu` is strictly opt-in and never enabled by default.
if (ALLOW_IN_PROCESS_GPU) {
  app.commandLine.appendSwitch("in-process-gpu");
}
// IC-W16-M4-02 / RC16-6-05: honor persisted `settings.vsync` before `app.whenReady()`.
if (!readInitialVsyncPreference(app.getPath("userData"))) {
  app.commandLine.appendSwitch("disable-gpu-vsync");
}

function resolveSavesDir(): string {
  return path.join(app.getPath("userData"), "saves");
}

function resolveCrashRecoveryPath(): string {
  return path.join(app.getPath("userData"), "crash-recovery.ttd2");
}

function resolveSettingsPath(): string {
  return path.join(app.getPath("userData"), "settings.json");
}

function sweepStaleTempFiles(dir: string): void {
  try {
    if (!fs.existsSync(dir)) return;
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (entry.isFile() && entry.name.toLowerCase().endsWith(".tmp")) {
        try {
          fs.rmSync(path.join(dir, entry.name), { force: true });
        } catch {
          // Best-effort cleanup of orphan temp files.
        }
      }
    }
  } catch {
    // Best-effort sweep.
  }
}

function applyWindowMode(win: BrowserWindow, mode: DesktopDisplayWindowMode): boolean {
  if (win.isDestroyed()) {
    return false;
  }
  if (IS_SPIKE_MODE || IS_SMOKE_EXIT_MODE) {
    return true;
  }
  try {
    if (mode === "fullscreen") {
      win.setFullScreen(true);
    } else if (mode === "borderless") {
      if (win.isFullScreen()) {
        win.setFullScreen(false);
      }
      win.setAutoHideMenuBar(true);
      win.setMenuBarVisibility(false);
      win.maximize();
    } else {
      if (win.isFullScreen()) {
        win.setFullScreen(false);
      }
      if (win.isMaximized()) {
        win.unmaximize();
      }
    }
    return true;
  } catch {
    return false;
  }
}

function cleanupCrashRecoveryFiles(): void {
  const recoveryPath = resolveCrashRecoveryPath();
  for (const candidate of [recoveryPath, `${recoveryPath}.bak`]) {
    try {
      fs.rmSync(candidate, { force: true });
    } catch {
      // Best-effort cleanup of stale crash-recovery files.
    }
  }
}

let mainWindow: BrowserWindow | null = null;
let isQuitting = false;
let shutdownStarted = false;
let shutdownComplete = false;
let lastCloudReport: CloudSyncReport | null = null;
const smokeConsoleErrors: string[] = [];

let rendererCrashCount = 0;

const simBroker = createSimBroker({
  isSpikeMode: IS_SPIKE_MODE,
  getMainWindow: () => mainWindow,
  isQuitting: () => isQuitting,
  resolveSavesDir,
  resolveCrashRecoveryPath,
  getInitialSettingsPatch: () => {
    const loaded = readSettingsFile(resolveSettingsPath(), app.getLocale());
    return buildSimSettingsPatch(loaded.settings, app.getLocale());
  },
});

function cleanupTempUserData(): void {
  if (tempUserDataDir === null) return;
  const dir = tempUserDataDir;
  tempUserDataDir = null;
  try {
    fs.rmSync(dir, { recursive: true, force: true });
  } catch {
    // Best-effort temp cleanup.
  }
}

function createMainWindow(): BrowserWindow {
  const preloadPath = path.resolve(__dirname, "../preload/index.js");
  const initialSettings = readSettingsFile(resolveSettingsPath(), app.getLocale()).settings;
  const initialWindowMode = normalizeWindowMode(initialSettings["window_mode"]);
  const win = new BrowserWindow({
    width: 1280,
    height: 720,
    minWidth: 1024,
    minHeight: 600,
    useContentSize: true,
    backgroundColor: "#2A1A12",
    show: false,
    webPreferences: {
      preload: preloadPath,
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
      backgroundThrottling: false,
      ...(app.isPackaged ? { devTools: false } : {}),
      ...(IS_SPIKE_MODE || IS_SMOKE_EXIT_MODE ? { offscreen: true } : {}),
    },
  });

  if (IS_SMOKE_EXIT_MODE) {
    win.webContents.on("console-message", (details) => {
      if (details.level === "error") {
        smokeConsoleErrors.push(details.message);
      }
    });
  }

  win.webContents.on("render-process-gone", (_event, details) => {
    const detailText = `render-process-gone: ${details.reason} (exit=${details.exitCode})`;
    if (IS_SMOKE_EXIT_MODE) {
      smokeConsoleErrors.push(detailText);
      return;
    }
    if (isQuitting || win.isDestroyed()) {
      return;
    }
    console.error(`[renderer] ${detailText}`);
    if (rendererCrashCount < 1) {
      rendererCrashCount += 1;
      simBroker.markPortUnbrokered();
      win.webContents.reload();
      return;
    }
    void dialog
      .showMessageBox(win, {
        type: "error",
        title: "Ten Thousand Daos",
        message: "The renderer process terminated unexpectedly.",
        detail: `${details.reason} (exit code ${details.exitCode})`,
        buttons: ["Restart", "Quit"],
        defaultId: 0,
        cancelId: 1,
      })
      .then((res) => {
        if (win.isDestroyed() || isQuitting) return;
        if (res.response === 0) {
          rendererCrashCount = 0;
          simBroker.markPortUnbrokered();
          win.webContents.reload();
        } else {
          app.quit();
        }
      });
  });

  win.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
  win.webContents.on("will-navigate", (event, targetUrl) => {
    if (!isAllowedNavigationUrl(targetUrl)) {
      event.preventDefault();
    }
  });
  win.webContents.on("will-redirect", (details) => {
    if (!isAllowedNavigationUrl(details.url)) {
      details.preventDefault();
    }
  });
  win.webContents.on("will-frame-navigate", (details) => {
    if (!isAllowedNavigationUrl(details.url)) {
      details.preventDefault();
    }
  });
  win.webContents.on("will-attach-webview", (event) => {
    event.preventDefault();
  });

  if (!IS_SPIKE_MODE && !IS_SMOKE_EXIT_MODE) {
    win.once("ready-to-show", () => {
      applyWindowMode(win, initialWindowMode);
      win.show();
    });
  }

  win.webContents.once("did-finish-load", () => {
    // Only broker eagerly for spike-runner (which listens before any await and never
    // passes a nonce). The React app requests its port with a nonce after mount.
    if (IS_SPIKE_MODE) {
      simBroker.brokerSimPort(win, false, false, null);
    }
    if (IS_SMOKE_EXIT_MODE) {
      void runSmokeExitCheck({
        win,
        steam,
        savesDir: resolveSavesDir(),
        userDataDir: app.getPath("userData"),
        smokeConsoleErrors,
        getSimStatus: simBroker.getSimStatus,
        setLastCloudReport: (report) => {
          lastCloudReport = report;
        },
        shutdownForExit: () => {
          isQuitting = true;
          simBroker.killImmediately();
          steam.dispose();
          cleanupTempUserData();
        },
      });
    }
  });

  win.on("closed", () => {
    if (mainWindow === win) {
      simBroker.clearPendingRestartDelivery();
      mainWindow = null;
      simBroker.markPortUnbrokered();
    }
  });

  if (IS_SPIKE_MODE) {
    void win.loadURL("app://local/__spike__.html");
    return win;
  }

  const devUrl = resolveDevServerUrl();
  void win.loadURL(devUrl !== null ? devUrl.href : "app://local/");
  return win;
}

const gotSingleInstanceLock = app.requestSingleInstanceLock();
if (!gotSingleInstanceLock) {
  steam.dispose();
  app.quit();
} else {
  app.on("second-instance", () => {
    if (mainWindow !== null && !mainWindow.isDestroyed()) {
      if (mainWindow.isMinimized()) {
        mainWindow.restore();
      }
      mainWindow.focus();
    }
  });

  app.on("activate", () => {
    if (mainWindow === null && !isQuitting) {
      simBroker.ensureSpawned();
      mainWindow = createMainWindow();
    }
  });

  app.on("before-quit", (event) => {
    if (shutdownComplete) {
      return;
    }
    if (shutdownStarted) {
      event.preventDefault();
      return;
    }
    shutdownStarted = true;
    isQuitting = true;
    simBroker.clearPendingRestartDelivery();

    const finishQuit = async (cleanSimExit: boolean): Promise<void> => {
      if (shutdownComplete) {
        return;
      }
      // RC15-6-03: drain in-flight atomic save-slot / settings writes before verifying Steam Cloud
      // saves and quitting, so no manual save is mid-rename/backoff when the process exits.
      await Promise.allSettled([drainAllSaveSlotOps(), drainAllSettingsWrites()]);
      if (shutdownComplete) {
        return;
      }
      shutdownComplete = true;
      simBroker.clearSimProcess();
      // RC15-6-12: keep the last crash-recovery snapshot when sim-process had to be force-killed.
      if (cleanSimExit) {
        cleanupCrashRecoveryFiles();
      }
      // Pre-exit Steam Cloud SHA-256 verification + quarantine prevents blank/corrupt Auto-Cloud uploads.
      const savesDir = resolveSavesDir();
      if (lastCloudReport === null) {
        lastCloudReport = steam.verifyCloudSaves(savesDir);
      }
      if (!lastCloudReport.ok) {
        if (lastCloudReport.rejectedCount > 0) {
          const quarantined = quarantineRejectedSaves(
            savesDir,
            app.getPath("userData"),
            lastCloudReport,
          );
          console.error(
            `[steam-cloud] pre-exit verification rejected ${lastCloudReport.rejectedCount} file(s) ` +
              `(quarantined=${quarantined.length}): ${lastCloudReport.reason ?? "unknown"}`,
          );
        } else {
          console.error(
            `[steam-cloud] pre-exit verification failed without file rejections ` +
              `(offline=${lastCloudReport.offline}, cloudEnabled=${lastCloudReport.cloudEnabled}): ` +
              `${lastCloudReport.reason ?? "unknown"}`,
          );
        }
      }
      steam.dispose();
      if (IS_SPIKE_MODE) {
        process.stdout.write(
          `TTD_SPIKE_SHUTDOWN:${JSON.stringify({
            steamShutdownCalled: steam.wasShutdownCalled(),
            addonPath: steam.getDiagnostics().addonPath,
            cloudVerifiedOk: lastCloudReport.ok,
          })}\n`,
        );
      }
      cleanupTempUserData();
    };

    const proc = simBroker.getSimProcess();
    event.preventDefault();
    if (proc !== null) {
      let postKillTimer: ReturnType<typeof setTimeout> | null = null;
      let forceKilled = false;
      let doneStarted = false;
      const doneAndQuit = (cleanSimExit: boolean): void => {
        if (doneStarted) {
          return;
        }
        doneStarted = true;
        clearTimeout(killTimer);
        if (postKillTimer !== null) {
          clearTimeout(postKillTimer);
          postKillTimer = null;
        }
        void finishQuit(cleanSimExit && !forceKilled).then(() => {
          app.quit();
        });
      };
      // Give sim-process headroom above its 1000 ms atomic-write drain timeout.
      const killTimer = setTimeout(() => {
        forceKilled = true;
        try {
          proc.kill();
        } catch {
          // Process already exited.
        }
        // Wait briefly for OS process termination before running verifyCloudSaves.
        postKillTimer = setTimeout(() => doneAndQuit(false), 400);
      }, 2500);
      proc.once("exit", (code) => doneAndQuit(code === 0));
      try {
        proc.postMessage({ type: "shutdown" });
      } catch {
        doneAndQuit(false);
      }
      return;
    }

    void finishQuit(!simBroker.hasPendingCrashRecovery()).then(() => {
      app.quit();
    });
  });

  app.on("window-all-closed", () => {
    if (process.platform !== "darwin") {
      app.quit();
    }
  });

  void app.whenReady().then(() => {
    if (app.isPackaged) {
      Menu.setApplicationMenu(null);
    }
    // RC16-6-02: inspect & promote any valid crash-recovery snapshot instead of deleting it blindly.
    const recovery = inspectAndPromoteCrashRecovery(resolveCrashRecoveryPath(), resolveSavesDir());
    if (recovery.hasRecovery) {
      simBroker.markPendingCrashRecovery();
    } else if (recovery.sawCorruptFiles) {
      cleanupCrashRecoveryFiles();
    }
    sweepStaleTempFiles(app.getPath("userData"));
    sweepStaleTempFiles(resolveSavesDir());
    const devOrigin = resolveDevOrigin();
    session.defaultSession.setPermissionCheckHandler(
      (_wc, permission, requestingOrigin, details) =>
        isAllowedPermission(
          permission,
          requestingOrigin || details?.requestingUrl || "",
          devOrigin,
        ),
    );
    session.defaultSession.setPermissionRequestHandler(
      (_wc, permission, callback, details) => {
        callback(isAllowedPermission(permission, details.requestingUrl || "", devOrigin));
      },
    );
    registerAppProtocol(IS_SPIKE_MODE);
    installCspHeaders();
    registerIpcHandlers({
      steam,
      allowInProcessGpu: ALLOW_IN_PROCESS_GPU,
      isSpikeMode: IS_SPIKE_MODE,
      getMainWindow: () => mainWindow,
      getSimProcess: simBroker.getSimProcess,
      resolveSavesDir,
      resolveSettingsPath,
      getOsLocale: () => app.getLocale(),
      applyWindowMode,
      hasPendingRestartDelivery: simBroker.hasPendingRestartDelivery,
      setPendingRestartNonce: simBroker.setPendingRestartNonce,
      brokerSimPort: simBroker.brokerSimPort,
      nextControlReqId: simBroker.nextControlReqId,
      registerPendingImportY200: simBroker.registerPendingImportY200,
      deletePendingImportY200: simBroker.deletePendingImportY200,
      getSimExitCodes: simBroker.getSimExitCodes,
      getSimRestartCount: simBroker.getSimRestartCount,
      getSimStatus: simBroker.getSimStatus,
      getLastReadySimStatus: simBroker.getLastReadySimStatus,
    });
    steam.startPump();
    simBroker.spawnInitial();
    mainWindow = createMainWindow();
  });
}
