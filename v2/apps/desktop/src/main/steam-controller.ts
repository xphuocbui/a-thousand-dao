import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { app } from "electron";
import type { SteamStatus } from "@ttd/bridge-types";

export const STEAM_CALLBACK_INTERVAL_MS = 33;
const STEAM_MAX_CALLBACK_PANICS = 3;

export interface SteamInitResult {
  initialized: boolean;
  offline: boolean;
  reason?: string | null;
}

export interface SteamCallbackResult {
  active: boolean;
  disabled: boolean;
  panicCount: number;
}

export interface CloudSaveDigest {
  fileName: string;
  sizeBytes: string;
  sha256Hex: string;
  validHeader: boolean;
  rejectedBlank: boolean;
  /** Set by `cloud_sync.rs` when the file could not be read; such entries are never quarantined. */
  ioError?: boolean;
}

export interface CloudSyncReport {
  ok: boolean;
  offline: boolean;
  cloudEnabled: boolean;
  savesDir: string;
  verifiedCount: number;
  rejectedCount: number;
  manifestSha256: string;
  entries: CloudSaveDigest[];
  reason?: string | null;
}

export interface SteamDigitalAction {
  name: string;
  pressed: boolean;
  active: boolean;
}

export interface SteamAnalogAction {
  name: string;
  x: number;
  y: number;
  active: boolean;
}

export interface SteamInputSnapshot {
  active: boolean;
  offline: boolean;
  controllerCount: number;
  digital: SteamDigitalAction[];
  analog: SteamAnalogAction[];
}

/** Full typed surface matching `v2/edge/napi-steam` exports. */
interface NativeSteamAddon {
  steamRestartAppIfNecessary: (appId: number) => boolean;
  steamInit: (appId?: number | null) => SteamInitResult;
  steamRunCallbacks: () => SteamCallbackResult;
  steamShutdown: () => void;
  steamCloudVerifyAndSync?: (savesDir: string) => CloudSyncReport;
  steamInputPoll?: () => SteamInputSnapshot;
  steamUnlockAchievement?: (id: string) => boolean;
  steamIsOverlayActive?: () => boolean;
}

export interface SteamDiagnostics {
  addonPath: string | null;
  loadedBeforeReady: boolean;
  restartExportPresent: boolean;
  restartCheckInvoked: boolean;
  extendedExportsPresent: {
    cloudVerify: boolean;
    inputPoll: boolean;
    unlockAchievement: boolean;
    overlayActive: boolean;
  };
  initReturnedCleanly: boolean;
  initResult: SteamInitResult | null;
  callbacksRanCleanly: boolean;
  callbacksRanCount: number;
  lastCallbackResult: SteamCallbackResult | null;
}

export interface SteamController {
  readonly status: SteamStatus;
  startPump: () => void;
  dispose: () => void;
  verifyCloudSaves: (savesDir: string) => CloudSyncReport;
  pollInput: () => SteamInputSnapshot;
  unlockAchievement: (id: string) => boolean;
  isOverlayActive: () => boolean;
  wasShutdownCalled: () => boolean;
  getDiagnostics: () => SteamDiagnostics;
}

const EMPTY_INPUT_SNAPSHOT: SteamInputSnapshot = {
  active: false,
  offline: true,
  controllerCount: 0,
  digital: [],
  analog: [],
};

function makeOfflineCloudReport(savesDir: string, reason: string, ok = false): CloudSyncReport {
  return {
    ok,
    offline: true,
    cloudEnabled: false,
    savesDir,
    verifiedCount: 0,
    rejectedCount: 0,
    manifestSha256: "",
    entries: [],
    reason,
  };
}

function isNativeSteamAddon(candidate: unknown): candidate is NativeSteamAddon {
  if (typeof candidate !== "object" || candidate === null) {
    return false;
  }
  const hasRestart =
    "steamRestartAppIfNecessary" in candidate &&
    typeof candidate.steamRestartAppIfNecessary === "function";
  const hasInit = "steamInit" in candidate && typeof candidate.steamInit === "function";
  const hasRun =
    "steamRunCallbacks" in candidate && typeof candidate.steamRunCallbacks === "function";
  const hasShutdown =
    "steamShutdown" in candidate && typeof candidate.steamShutdown === "function";
  return hasRestart && hasInit && hasRun && hasShutdown;
}

function resolveSteamAddonPath(): string | null {
  if (app.isPackaged) {
    if (typeof process.resourcesPath !== "string" || process.resourcesPath.length === 0) {
      return null;
    }
    const packagedCandidate = path.join(process.resourcesPath, "native", "napi-steam.node");
    return fs.existsSync(packagedCandidate) ? packagedCandidate : null;
  }
  const candidates: string[] = [];
  if (typeof process.resourcesPath === "string" && process.resourcesPath.length > 0) {
    candidates.push(path.join(process.resourcesPath, "native", "napi-steam.node"));
  }
  candidates.push(
    path.resolve(__dirname, "../../native/napi-steam.node"),
    path.resolve(__dirname, "../../../../edge/napi-steam/napi-steam.node"),
  );
  for (const candidate of candidates) {
    if (candidate.length > 0 && fs.existsSync(candidate)) {
      return candidate;
    }
  }
  return null;
}

/** Loads and initializes `napi-steam.node` strictly before `app.whenReady()`. */
export function initSteamBeforeReady(appId: number, forceTimerInOffline: boolean): SteamController {
  const loadedBeforeReady = !app.isReady();
  const addonPath = resolveSteamAddonPath();
  let shutdownCalled = false;

  const emptyDiag = (reason: string): SteamController => ({
    status: {
      available: false,
      mode: "offline_fallback",
      appId,
      reason,
    },
    startPump: () => {},
    dispose: () => {
      shutdownCalled = true;
    },
    verifyCloudSaves: (savesDir) => makeOfflineCloudReport(savesDir, reason),
    pollInput: () => EMPTY_INPUT_SNAPSHOT,
    unlockAchievement: () => false,
    isOverlayActive: () => false,
    wasShutdownCalled: () => shutdownCalled,
    getDiagnostics: () => ({
      addonPath,
      loadedBeforeReady,
      restartExportPresent: false,
      restartCheckInvoked: false,
      extendedExportsPresent: {
        cloudVerify: false,
        inputPoll: false,
        unlockAchievement: false,
        overlayActive: false,
      },
      initReturnedCleanly: false,
      initResult: null,
      callbacksRanCleanly: false,
      callbacksRanCount: 0,
      lastCallbackResult: null,
    }),
  });

  if (addonPath === null) {
    return emptyDiag("napi-steam addon not present");
  }

  let loaded: unknown;
  try {
    const nodeRequire = createRequire(__filename);
    loaded = nodeRequire(addonPath);
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    return emptyDiag(`addon load failed: ${message}`);
  }

  if (!isNativeSteamAddon(loaded)) {
    return emptyDiag(
      "addon missing steamRestartAppIfNecessary/steamInit/steamRunCallbacks/steamShutdown exports",
    );
  }

  const extendedExportsPresent = {
    cloudVerify: typeof loaded.steamCloudVerifyAndSync === "function",
    inputPoll: typeof loaded.steamInputPoll === "function",
    unlockAchievement: typeof loaded.steamUnlockAchievement === "function",
    overlayActive: typeof loaded.steamIsOverlayActive === "function",
  };

  let restartCheckInvoked = false;
  if (appId > 0) {
    restartCheckInvoked = true;
    try {
      if (loaded.steamRestartAppIfNecessary(appId)) {
        app.exit(0);
        return emptyDiag("restarting via Steam");
      }
    } catch {
      // Continue into steamInit below when Steam client is absent.
    }
  }

  let initResult: SteamInitResult;
  try {
    initResult = loaded.steamInit(appId > 0 ? appId : undefined);
  } catch (err: unknown) {
    const message = err instanceof Error ? err.message : String(err);
    return emptyDiag(`steamInit threw: ${message}`);
  }

  let timer: ReturnType<typeof setInterval> | null = null;
  let jsPanicCount = 0;
  let panicCount = 0;
  let disposed = false;
  let callbacksRanCount = 0;
  let lastCallbackResult: SteamCallbackResult | null = null;
  let callbacksRanCleanly = false;

  const isLive = initResult.initialized && !initResult.offline;
  const mutableStatus: {
    available: boolean;
    mode: SteamStatus["mode"];
    appId: number;
    reason: string | null;
  } = isLive
    ? {
        available: true,
        mode: "steam",
        appId,
        reason: null,
      }
    : {
        available: false,
        mode: "offline_fallback",
        appId,
        reason: initResult.reason ?? "Steam client unavailable",
      };

  const disableStatus = (reason: string): void => {
    mutableStatus.available = false;
    mutableStatus.mode = "offline_fallback";
    mutableStatus.reason = reason;
  };

  const runCallbacksOnce = (): void => {
    const res = loaded.steamRunCallbacks();
    lastCallbackResult = res;
    callbacksRanCount += 1;
    panicCount = jsPanicCount + res.panicCount;
    callbacksRanCleanly = !res.disabled && panicCount === 0;
  };

  return {
    get status(): SteamStatus {
      return { ...mutableStatus };
    },
    startPump: () => {
      if (timer !== null || disposed) {
        return;
      }
      try {
        runCallbacksOnce();
      } catch (err: unknown) {
        jsPanicCount += 1;
        panicCount = jsPanicCount + (lastCallbackResult?.panicCount ?? 0);
        callbacksRanCleanly = false;
        console.error("[steam] initial callback error:", err);
      }
      if (lastCallbackResult?.disabled || panicCount >= STEAM_MAX_CALLBACK_PANICS) {
        disableStatus("Steam disabled after repeated callback errors");
        return;
      }
      if (!isLive && !forceTimerInOffline) {
        return;
      }
      timer = setInterval(() => {
        if (disposed) {
          return;
        }
        try {
          runCallbacksOnce();
          if ((lastCallbackResult?.disabled || panicCount >= STEAM_MAX_CALLBACK_PANICS) && timer !== null) {
            clearInterval(timer);
            timer = null;
            disableStatus("Steam disabled after repeated callback errors");
            console.error("[steam] disabled for session after repeated callback errors");
          }
        } catch (err: unknown) {
          jsPanicCount += 1;
          panicCount = jsPanicCount + (lastCallbackResult?.panicCount ?? 0);
          callbacksRanCleanly = false;
          console.error("[steam] callback error:", err);
          if (panicCount >= STEAM_MAX_CALLBACK_PANICS && timer !== null) {
            clearInterval(timer);
            timer = null;
            disableStatus("Steam disabled after repeated callback errors");
            console.error("[steam] disabled for session after repeated callback errors");
          }
        }
      }, STEAM_CALLBACK_INTERVAL_MS);
    },
    verifyCloudSaves: (savesDir: string): CloudSyncReport => {
      if (disposed) {
        return makeOfflineCloudReport(savesDir, "Steam shut down");
      }
      if (typeof loaded.steamCloudVerifyAndSync !== "function") {
        return makeOfflineCloudReport(savesDir, "steamCloudVerifyAndSync export unavailable");
      }
      try {
        return loaded.steamCloudVerifyAndSync(savesDir);
      } catch (err: unknown) {
        const message = err instanceof Error ? err.message : String(err);
        return makeOfflineCloudReport(savesDir, `cloud verify threw: ${message}`, false);
      }
    },
    pollInput: (): SteamInputSnapshot => {
      if (disposed || !mutableStatus.available || typeof loaded.steamInputPoll !== "function") {
        return EMPTY_INPUT_SNAPSHOT;
      }
      try {
        return loaded.steamInputPoll();
      } catch {
        return EMPTY_INPUT_SNAPSHOT;
      }
    },
    unlockAchievement: (id: string): boolean => {
      if (
        disposed ||
        !mutableStatus.available ||
        typeof loaded.steamUnlockAchievement !== "function"
      ) {
        return false;
      }
      try {
        return loaded.steamUnlockAchievement(id);
      } catch {
        return false;
      }
    },
    isOverlayActive: (): boolean => {
      if (
        disposed ||
        !mutableStatus.available ||
        typeof loaded.steamIsOverlayActive !== "function"
      ) {
        return false;
      }
      try {
        return loaded.steamIsOverlayActive();
      } catch {
        return false;
      }
    },
    dispose: () => {
      if (disposed) {
        return;
      }
      disposed = true;
      disableStatus("Steam shut down");
      if (timer !== null) {
        clearInterval(timer);
        timer = null;
      }
      try {
        loaded.steamShutdown();
        shutdownCalled = true;
      } catch (err: unknown) {
        console.error("[steam] shutdown error:", err);
      }
    },
    wasShutdownCalled: () => shutdownCalled,
    getDiagnostics: () => ({
      addonPath,
      loadedBeforeReady,
      restartExportPresent: true,
      restartCheckInvoked,
      extendedExportsPresent,
      initReturnedCleanly: true,
      initResult,
      callbacksRanCleanly,
      callbacksRanCount,
      lastCallbackResult,
    }),
  };
}
