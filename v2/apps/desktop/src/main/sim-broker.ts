/**
 * Simulation utilityProcess spawning, crash-restart orchestration, and MessagePort
 * brokering extracted from `index.ts` to keep `index.ts <= 600` LOC.
 */

import path from "node:path";
import {
  app,
  MessageChannelMain,
  utilityProcess,
  type BrowserWindow,
  type UtilityProcess,
} from "electron";
import { resolveAssetsRoot, resolveY200FixturePath } from "./app-protocol.js";
import type { SimProcessStatus } from "./smoke-runner.js";

const MAX_SIM_RESTARTS_PER_WINDOW = 3;
const RESTART_WINDOW_MS = 60_000;

export interface SimBrokerContext {
  isSpikeMode: boolean;
  getMainWindow: () => BrowserWindow | null;
  isQuitting: () => boolean;
  resolveSavesDir: () => string;
  resolveCrashRecoveryPath: () => string;
  getInitialSettingsPatch?: () => Record<string, unknown> | null;
}

export interface SimBroker {
  spawnInitial: () => void;
  ensureSpawned: () => void;
  brokerSimPort: (
    win: BrowserWindow,
    force?: boolean,
    isRestart?: boolean,
    handshakeNonce?: string | null,
  ) => boolean;
  clearPendingRestartDelivery: () => void;
  hasPendingRestartDelivery: () => boolean;
  hasPendingCrashRecovery: () => boolean;
  hasLastRestoreFailed: () => boolean;
  markPendingCrashRecovery: () => void;
  setPendingRestartNonce: (nonce: string) => void;
  getSimProcess: () => UtilityProcess | null;
  clearSimProcess: () => void;
  killImmediately: () => void;
  markPortUnbrokered: () => void;
  nextControlReqId: () => number;
  registerPendingImportY200: (
    reqId: number,
    resolve: (result: { ok: boolean; error?: string }) => void,
  ) => void;
  deletePendingImportY200: (reqId: number) => void;
  getSimExitCodes: () => number[];
  getSimRestartCount: () => number;
  getSimStatus: () => SimProcessStatus;
  getLastReadySimStatus: () => SimProcessStatus;
}

/** Creates the stateful broker managing the singleton `ttd-sim` utilityProcess. */
export function createSimBroker(ctx: SimBrokerContext): SimBroker {
  let simProcess: UtilityProcess | null = null;
  let simRestartCount = 0;
  const restartTimestamps: number[] = [];
  let pendingEarlyCrash: { code: number | null; error: string } | null = null;
  // RC15-6-30: set on every unexpected sim exit (independent of restart-cap throttling) so a later
  // respawn still asks sim-process to restore `crash-recovery.ttd2` that remains on disk.
  let pendingCrashRecovery = false;
  // T-134 / RC-083: preserve `crash-recovery.ttd2` across clean quit if the last restore attempt failed.
  let lastRestoreFailed = false;
  let nextSimControlReqId = 1;
  const maxRestartsInWindow = ctx.isSpikeMode ? 1 : MAX_SIM_RESTARTS_PER_WINDOW;

  const canRestartNow = (): boolean => {
    const cutoff = Date.now() - RESTART_WINDOW_MS;
    while (restartTimestamps.length > 0 && (restartTimestamps[0] ?? 0) < cutoff) {
      restartTimestamps.shift();
    }
    return restartTimestamps.length < maxRestartsInWindow;
  };

  const recordRestart = (): void => {
    restartTimestamps.push(Date.now());
    simRestartCount += 1;
  };
  const pendingImportY200 = new Map<
    number,
    (result: { ok: boolean; error?: string }) => void
  >();
  const simExitCodes: number[] = [];
  let simPortBrokered = false;
  let nextBrokerSeq = 1;
  let activeBrokerSeq = 0;
  let simProcessStatus: SimProcessStatus = {
    addonLoaded: false,
    dataLoaded: false,
    addonPath: null,
    error: null,
  };
  let lastReadySimStatus: SimProcessStatus = {
    addonLoaded: false,
    dataLoaded: false,
    addonPath: null,
    error: null,
  };
  let pendingRestartDelivery: {
    seq: number;
    win: BrowserWindow;
    port: Electron.MessagePortMain;
    timer: ReturnType<typeof setTimeout>;
    handshakeNonce: string | null;
  } | null = null;

  const clearPendingRestartDelivery = (): void => {
    if (pendingRestartDelivery === null) return;
    const pending = pendingRestartDelivery;
    pendingRestartDelivery = null;
    clearTimeout(pending.timer);
    try {
      pending.port.close();
    } catch {
      // Port may already be closed.
    }
  };

  const flushPendingRestartPort = (
    worldRestored: boolean,
    restoreError: string | null,
    brokerSeq: number | null = null,
  ): void => {
    if (pendingRestartDelivery === null) return;
    if (brokerSeq !== null && pendingRestartDelivery.seq !== brokerSeq) return;
    const pending = pendingRestartDelivery;
    pendingRestartDelivery = null;
    clearTimeout(pending.timer);
    if (!pending.win.isDestroyed()) {
      try {
        pending.win.webContents.postMessage(
          "ttd:sim-port",
          {
            restarted: true,
            worldRestored,
            restoreError,
            nonce: pending.handshakeNonce,
          },
          [pending.port],
        );
      } catch {
        try {
          pending.port.close();
        } catch {
          // Port may already be closed.
        }
      }
    } else {
      try {
        pending.port.close();
      } catch {
        // Port may already be closed.
      }
    }
  };

  const brokerSimPort = (
    win: BrowserWindow,
    force = false,
    isRestart = false,
    handshakeNonce: string | null = null,
  ): boolean => {
    if (win.isDestroyed()) {
      return false;
    }
    let effectiveRestart = isRestart;
    if (simProcess === null) {
      if (ctx.isQuitting()) {
        return false;
      }
      if (canRestartNow()) {
        if (pendingEarlyCrash !== null || pendingCrashRecovery) {
          recordRestart();
          effectiveRestart = true;
          pendingEarlyCrash = null;
        }
        simProcess = spawnSimProcess();
      } else {
        const crash = pendingEarlyCrash ?? {
          code: null,
          error: "simulation process unavailable after repeated crashes",
        };
        pendingEarlyCrash = null;
        try {
          win.webContents.send("ttd:sim-crashed", crash);
        } catch {
          // Window may have closed.
        }
        return false;
      }
    }
    if (!force && simPortBrokered) {
      return true;
    }
    // RC15-6-30: still set here means `ensureSpawned()` respawned after a crash, so restore on this init.
    effectiveRestart = effectiveRestart || pendingCrashRecovery;
    clearPendingRestartDelivery();
    const brokerSeq = nextBrokerSeq++;
    activeBrokerSeq = brokerSeq;
    const { port1, port2 } = new MessageChannelMain();
    const dataDir = path.join(resolveAssetsRoot(), "data");
    const y200Path = resolveY200FixturePath();
    const recoveryTtd2Path = ctx.resolveCrashRecoveryPath();
    const savesDir = ctx.resolveSavesDir();
    const initialSettingsPatch = ctx.getInitialSettingsPatch ? ctx.getInitialSettingsPatch() : null;
    try {
      simProcess.postMessage(
        {
          type: "init-port",
          brokerSeq,
          isPackaged: app.isPackaged,
          dataDir,
          y200Path,
          recoveryTtd2Path,
          savesDir,
          restoreRecovery: effectiveRestart,
          initialSettingsPatch,
        },
        [port1],
      );
    } catch (err: unknown) {
      for (const p of [port1, port2]) {
        try {
          p.close();
        } catch {
          // Port may already be closed.
        }
      }
      simPortBrokered = false;
      console.error(
        "[sim] failed to post init-port to utilityProcess:",
        err instanceof Error ? err.message : String(err),
      );
      return false;
    }
    if (effectiveRestart) {
      pendingCrashRecovery = false;
      const timer = setTimeout(() => {
        if (pendingRestartDelivery === null || pendingRestartDelivery.seq !== brokerSeq) return;
        const targetWin = pendingRestartDelivery.win;
        clearPendingRestartDelivery();
        // RC15-6-04: a restart that never reports `sim-ready` leaves a wedged utilityProcess; kill it,
        // un-broker the port, and keep recovery pending so the next attempt can respawn + restore.
        const wedged = simProcess;
        simProcess = null;
        simPortBrokered = false;
        pendingCrashRecovery = true;
        if (wedged !== null) {
          try {
            wedged.kill();
          } catch {
            // Already exited.
          }
        }
        if (!targetWin.isDestroyed()) {
          targetWin.webContents.send("ttd:sim-crashed", {
            code: null,
            error: "timed out waiting for restarted sim-process",
          });
        }
      }, 15_000);
      pendingRestartDelivery = { seq: brokerSeq, win, port: port2, timer, handshakeNonce };
    } else {
      try {
        win.webContents.postMessage(
          "ttd:sim-port",
          { restarted: false, worldRestored: false, restoreError: null, nonce: handshakeNonce },
          [port2],
        );
      } catch {
        try {
          port2.close();
        } catch {
          // Port may already be closed.
        }
        simPortBrokered = false;
        return false;
      }
    }
    simPortBrokered = true;
    return true;
  };

  const spawnSimProcess = (): UtilityProcess => {
    const scriptPath = path.join(__dirname, "sim-process.js");
    const child = utilityProcess.fork(scriptPath, ctx.isSpikeMode ? ["--allow-test-crash"] : [], {
      serviceName: "ttd-sim",
    });

    child.on("message", (msg: unknown) => {
      if (typeof msg !== "object" || msg === null) {
        return;
      }
      const record = msg as Record<string, unknown>;
      if (record["type"] === "sim-ready") {
        const brokerSeq = typeof record["brokerSeq"] === "number" ? record["brokerSeq"] : null;
        if (brokerSeq !== null && brokerSeq !== activeBrokerSeq) {
          return;
        }
        simProcessStatus = {
          addonLoaded: record["addonLoaded"] === true,
          dataLoaded: record["dataLoaded"] === true,
          addonPath: typeof record["addonPath"] === "string" ? record["addonPath"] : null,
          error: typeof record["error"] === "string" ? record["error"] : null,
        };
        if (simProcessStatus.addonLoaded) {
          lastReadySimStatus = { ...simProcessStatus };
        }
        const worldRestored = record["worldRestored"] === true;
        const restoreError = typeof record["restoreError"] === "string" ? record["restoreError"] : null;
        const recoveryQuarantined = record["recoveryQuarantined"] === true;
        if (worldRestored || recoveryQuarantined) {
          lastRestoreFailed = false;
        } else if (restoreError !== null && restoreError.length > 0) {
          lastRestoreFailed = true;
        }
        flushPendingRestartPort(worldRestored, restoreError, brokerSeq);
      } else if (record["type"] === "world-healthy") {
        lastRestoreFailed = false;
      } else if (record["type"] === "import-y200-reply") {
        const reqId = typeof record["reqId"] === "number" ? record["reqId"] : 0;
        const resolve = pendingImportY200.get(reqId);
        if (resolve !== undefined) {
          pendingImportY200.delete(reqId);
          const res = record["result"] as { ok?: unknown; error?: unknown } | undefined;
          resolve(
            res?.ok === true
              ? { ok: true }
              : { ok: false, error: typeof res?.error === "string" ? res.error : "import failed" },
          );
        }
      }
    });

    child.on("exit", (code) => {
      const isCurrent = simProcess === child;
      simExitCodes.push(code);
      if (!isCurrent) {
        return;
      }
      for (const [reqId, resolve] of Array.from(pendingImportY200.entries())) {
        pendingImportY200.delete(reqId);
        resolve({ ok: false, error: `sim process exited (code ${code})` });
      }
      simProcess = null;
      simPortBrokered = false;
      if (!ctx.isQuitting()) {
        pendingCrashRecovery = true;
      }
      simProcessStatus = {
        addonLoaded: false,
        dataLoaded: false,
        addonPath: null,
        error: `sim process exited (code ${code})`,
      };
      const mainWindow = ctx.getMainWindow();
      if (!ctx.isQuitting() && (mainWindow === null || mainWindow.isDestroyed())) {
        clearPendingRestartDelivery();
        pendingEarlyCrash = {
          code,
          error: `sim process exited unexpectedly before window mount (code ${code})`,
        };
      } else if (
        !ctx.isQuitting() &&
        canRestartNow() &&
        mainWindow !== null &&
        !mainWindow.isDestroyed()
      ) {
        const priorNonce = pendingRestartDelivery?.handshakeNonce ?? null;
        recordRestart();
        console.error(`[sim] utilityProcess exited unexpectedly with code ${code}; restarting`);
        simProcess = spawnSimProcess();
        brokerSimPort(mainWindow, true, true, priorNonce);
      } else if (!ctx.isQuitting() && (!ctx.isSpikeMode || pendingRestartDelivery !== null)) {
        const targetWin = pendingRestartDelivery?.win ?? mainWindow;
        clearPendingRestartDelivery();
        if (targetWin !== null && !targetWin.isDestroyed()) {
          targetWin.webContents.send("ttd:sim-crashed", {
            code,
            error: `sim process exited unexpectedly (code ${code})`,
          });
        }
      } else if (pendingRestartDelivery !== null) {
        clearPendingRestartDelivery();
      }
    });

    return child;
  };

  const triggerBootPreload = (child: UtilityProcess): void => {
    try {
      const dataDir = path.join(resolveAssetsRoot(), "data");
      child.postMessage({
        type: "preload",
        isPackaged: app.isPackaged,
        dataDir,
      });
    } catch {
      // Mock or immediately exited child falls back to loading on `init-port`.
    }
  };

  return {
    spawnInitial: () => {
      simProcess = spawnSimProcess();
      triggerBootPreload(simProcess);
    },
    ensureSpawned: () => {
      // RC16-6-14: macOS Dock `activate` must respect the restart-rate cap when crashed.
      if (simProcess === null && !ctx.isQuitting() && canRestartNow()) {
        if (pendingEarlyCrash !== null || pendingCrashRecovery) {
          recordRestart();
        }
        simProcess = spawnSimProcess();
        triggerBootPreload(simProcess);
      }
    },
    brokerSimPort,
    clearPendingRestartDelivery,
    hasPendingRestartDelivery: () => pendingRestartDelivery !== null,
    hasPendingCrashRecovery: () => pendingCrashRecovery,
    hasLastRestoreFailed: () => lastRestoreFailed,
    markPendingCrashRecovery: () => {
      pendingCrashRecovery = true;
    },
    setPendingRestartNonce: (nonce) => {
      if (pendingRestartDelivery !== null) {
        pendingRestartDelivery.handshakeNonce = nonce;
      }
    },
    getSimProcess: () => simProcess,
    clearSimProcess: () => {
      simProcess = null;
    },
    killImmediately: () => {
      clearPendingRestartDelivery();
      if (simProcess !== null) {
        try {
          simProcess.kill();
        } catch {
          // Already exited.
        }
        simProcess = null;
      }
    },
    markPortUnbrokered: () => {
      simPortBrokered = false;
    },
    nextControlReqId: () => nextSimControlReqId++,
    registerPendingImportY200: (reqId, resolve) => {
      pendingImportY200.set(reqId, resolve);
    },
    deletePendingImportY200: (reqId) => {
      pendingImportY200.delete(reqId);
    },
    getSimExitCodes: () => simExitCodes,
    getSimRestartCount: () => simRestartCount,
    getSimStatus: () => simProcessStatus,
    getLastReadySimStatus: () => lastReadySimStatus,
  };
}
