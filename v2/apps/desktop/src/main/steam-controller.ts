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
  status: SteamStatus;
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

function makeOfflineCloudReport(savesDir: string, reason: string): CloudSyncReport {
  return {
    ok: true,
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
  const candidates = [
    path.join(process.resourcesPath ?? "", "native", "napi-steam.node"),
    path.resolve(__dirname, "../../native/napi-steam.node"),
    path.resolve(__dirname, "../../../edge/napi-steam/napi-steam.node"),
  ];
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
  let panicCount = 0;
  let disposed = false;
  let callbacksRanCount = 0;
  let lastCallbackResult: SteamCallbackResult | null = null;
  let callbacksRanCleanly = false;

  const isLive = initResult.initialized && !initResult.offline;
  const status: SteamStatus = isLive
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

  const runCallbacksOnce = (): void => {
    const res = loaded.steamRunCallbacks();
    lastCallbackResult = res;
    callbacksRanCount += 1;
    callbacksRanCleanly = !res.disabled && res.panicCount === 0;
    panicCount = res.panicCount;
  };

  return {
    status,
    startPump: () => {
      if (timer !== null || disposed) {
        return;
      }
      try {
        runCallbacksOnce();
      } catch (err: unknown) {
        panicCount += 1;
        callbacksRanCleanly = false;
        console.error("[steam] initial callback error:", err);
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
          if (lastCallbackResult?.disabled && timer !== null) {
            clearInterval(timer);
            timer = null;
            console.error("[steam] disabled for session after repeated callback errors");
          }
        } catch (err: unknown) {
          panicCount += 1;
          callbacksRanCleanly = false;
          console.error("[steam] callback error:", err);
          if (panicCount >= STEAM_MAX_CALLBACK_PANICS && timer !== null) {
            clearInterval(timer);
            timer = null;
            console.error("[steam] disabled for session after repeated callback errors");
          }
        }
      }, STEAM_CALLBACK_INTERVAL_MS);
    },
    verifyCloudSaves: (savesDir: string): CloudSyncReport => {
      if (typeof loaded.steamCloudVerifyAndSync !== "function") {
        return makeOfflineCloudReport(savesDir, "steamCloudVerifyAndSync export unavailable");
      }
      try {
        return loaded.steamCloudVerifyAndSync(savesDir);
      } catch (err: unknown) {
        const message = err instanceof Error ? err.message : String(err);
        return makeOfflineCloudReport(savesDir, `cloud verify threw: ${message}`);
      }
    },
    pollInput: (): SteamInputSnapshot => {
      if (typeof loaded.steamInputPoll !== "function") {
        return EMPTY_INPUT_SNAPSHOT;
      }
      try {
        return loaded.steamInputPoll();
      } catch {
        return EMPTY_INPUT_SNAPSHOT;
      }
    },
    unlockAchievement: (id: string): boolean => {
      if (typeof loaded.steamUnlockAchievement !== "function") {
        return false;
      }
      try {
        return loaded.steamUnlockAchievement(id);
      } catch {
        return false;
      }
    },
    isOverlayActive: (): boolean => {
      if (typeof loaded.steamIsOverlayActive !== "function") {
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
