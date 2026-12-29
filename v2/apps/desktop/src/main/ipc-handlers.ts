/**
 * Main-process IPC handler registration extracted from `index.ts` to keep `index.ts <= 600` LOC.
 */

import { app, ipcMain, type BrowserWindow, type UtilityProcess } from "electron";
import type { AppInfo, SteamStatus } from "@ttd/bridge-types";
import { resolveY200FixturePath } from "./app-protocol.js";
import {
  EXIT_AUTOSAVE_SLOT_ID,
  deleteSaveSlot,
  listSaveSlotsAsync,
  readSaveSlotAsync,
  writeSaveSlot,
  type DesktopSaveSlotMeta,
  type DesktopSaveSlotWriteResult,
} from "./save-slots.js";
import { isTrustedMainFrame, parseHandshakeNonce } from "./security.js";
import {
  normalizeWindowMode,
  readSettingsFile,
  sanitizeDesktopSettings,
  writeSettingsFile,
  type DesktopDisplayWindowMode,
} from "./settings-store.js";
import { finalizeSpikeReport, type SimProcessStatus } from "./smoke-runner.js";
import type {
  CloudSyncReport,
  SteamController,
  SteamInputSnapshot,
} from "./steam-controller.js";

const ACHIEVEMENT_ID_RE = /^[A-Za-z0-9_.-]{1,64}$/;

export interface IpcHandlersContext {
  steam: SteamController;
  allowInProcessGpu: boolean;
  isSpikeMode: boolean;
  getMainWindow: () => BrowserWindow | null;
  getSimProcess: () => UtilityProcess | null;
  resolveSavesDir: () => string;
  resolveSettingsPath: () => string;
  getOsLocale: () => string;
  applyWindowMode: (win: BrowserWindow, mode: DesktopDisplayWindowMode) => boolean;
  hasPendingRestartDelivery: () => boolean;
  setPendingRestartNonce: (nonce: string) => void;
  brokerSimPort: (
    win: BrowserWindow,
    force: boolean,
    isRestart: boolean,
    handshakeNonce: string | null,
  ) => boolean;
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

/** Registers all `ttd:*` IPC handlers behind strict main-frame origin checks. */
export function registerIpcHandlers(ctx: IpcHandlersContext): void {
  const assertTrustedInvoke = (event: Electron.IpcMainInvokeEvent): void => {
    if (!isTrustedMainFrame(event, ctx.getMainWindow())) {
      throw new Error("unauthorized IPC caller");
    }
  };

  ipcMain.handle("ttd:steam-status", (event): SteamStatus => {
    assertTrustedInvoke(event);
    return ctx.steam.status;
  });
  ipcMain.handle("ttd:app-info", (event): AppInfo => {
    assertTrustedInvoke(event);
    return {
      name: app.getName(),
      version: app.getVersion(),
      platform: process.platform,
      isPackaged: app.isPackaged,
      inProcessGpu: ctx.allowInProcessGpu,
    };
  });
  ipcMain.handle("ttd:steam-cloud-verify", (event): CloudSyncReport => {
    assertTrustedInvoke(event);
    return ctx.steam.verifyCloudSaves(ctx.resolveSavesDir());
  });
  ipcMain.handle("ttd:steam-input-poll", (event): SteamInputSnapshot => {
    assertTrustedInvoke(event);
    return ctx.steam.pollInput();
  });
  ipcMain.handle("ttd:steam-unlock-achievement", (event, id: unknown): boolean => {
    if (!isTrustedMainFrame(event, ctx.getMainWindow())) {
      return false;
    }
    if (typeof id !== "string" || !ACHIEVEMENT_ID_RE.test(id)) {
      return false;
    }
    return ctx.steam.unlockAchievement(id);
  });
  ipcMain.handle("ttd:steam-overlay-active", (event): boolean => {
    assertTrustedInvoke(event);
    return ctx.steam.isOverlayActive();
  });
  ipcMain.handle("ttd:save-slots-list", async (event): Promise<DesktopSaveSlotMeta[]> => {
    assertTrustedInvoke(event);
    return await listSaveSlotsAsync(ctx.resolveSavesDir());
  });
  ipcMain.handle("ttd:save-slot-read", async (event, slotId: unknown): Promise<string | null> => {
    assertTrustedInvoke(event);
    return await readSaveSlotAsync(ctx.resolveSavesDir(), slotId);
  });
  ipcMain.handle(
    "ttd:save-slot-write",
    async (
      event,
      slotId: unknown,
      base64: unknown,
      meta: unknown,
    ): Promise<DesktopSaveSlotWriteResult> => {
      assertTrustedInvoke(event);
      const res = await writeSaveSlot(ctx.resolveSavesDir(), slotId, base64, meta);
      if (res.ok && slotId === EXIT_AUTOSAVE_SLOT_ID) {
        try {
          ctx.getSimProcess()?.postMessage({ type: "exit-autosave-committed" });
        } catch {
          // Utility process may already be exiting.
        }
      }
      return res;
    },
  );
  ipcMain.handle("ttd:save-slot-delete", async (event, slotId: unknown): Promise<boolean> => {
    assertTrustedInvoke(event);
    return await deleteSaveSlot(ctx.resolveSavesDir(), slotId);
  });
  ipcMain.handle("ttd:settings-read", (event): Record<string, unknown> => {
    assertTrustedInvoke(event);
    return readSettingsFile(ctx.resolveSettingsPath(), ctx.getOsLocale()).settings;
  });
  ipcMain.handle("ttd:settings-write", async (event, rawSettings: unknown): Promise<boolean> => {
    assertTrustedInvoke(event);
    // RC15-6-07: apply only the sanitized `window_mode` that was actually persisted.
    const clean = sanitizeDesktopSettings(rawSettings);
    const ok = await writeSettingsFile(ctx.resolveSettingsPath(), rawSettings, ctx.getOsLocale());
    if (ok && "window_mode" in clean) {
      const win = ctx.getMainWindow();
      if (win !== null && !win.isDestroyed()) {
        ctx.applyWindowMode(win, normalizeWindowMode(clean["window_mode"]));
      }
    }
    return ok;
  });
  ipcMain.handle("ttd:window-mode-set", async (event, rawMode: unknown): Promise<boolean> => {
    assertTrustedInvoke(event);
    if (rawMode !== "windowed" && rawMode !== "borderless" && rawMode !== "fullscreen") {
      return false;
    }
    const mode = normalizeWindowMode(rawMode);
    const persisted = await writeSettingsFile(
      ctx.resolveSettingsPath(),
      { window_mode: mode },
      ctx.getOsLocale(),
    );
    if (!persisted) {
      return false;
    }
    const win = ctx.getMainWindow();
    if (win === null || win.isDestroyed()) {
      return false;
    }
    return ctx.applyWindowMode(win, mode);
  });
  ipcMain.handle("ttd:quit", (event): void => {
    if (!isTrustedMainFrame(event, ctx.getMainWindow())) {
      return;
    }
    app.quit();
  });
  ipcMain.handle("ttd:request-sim-port", (event, rawNonce?: unknown): boolean => {
    const win = ctx.getMainWindow();
    if (!isTrustedMainFrame(event, win) || win === null || win.isDestroyed()) {
      return false;
    }
    const parsedNonce = parseHandshakeNonce(rawNonce);
    if (!parsedNonce.ok) {
      return false;
    }
    // Coalesce requests arriving mid-crash-recovery while retaining the caller's handshake nonce.
    if (ctx.hasPendingRestartDelivery()) {
      if (parsedNonce.nonce !== null) {
        ctx.setPendingRestartNonce(parsedNonce.nonce);
      }
      return true;
    }
    return ctx.brokerSimPort(win, !ctx.isSpikeMode, false, parsedNonce.nonce);
  });
  ipcMain.handle(
    "ttd:import-y200-fixture",
    (event): Promise<{ ok: boolean; error?: string }> => {
      if (!isTrustedMainFrame(event, ctx.getMainWindow())) {
        return Promise.resolve({ ok: false, error: "unauthorized caller" });
      }
      const proc = ctx.getSimProcess();
      const y200Path = resolveY200FixturePath();
      if (proc === null || y200Path === null) {
        return Promise.resolve({
          ok: false,
          error: "sim process or y200 fixture unavailable (omitted in retail builds)",
        });
      }
      const reqId = ctx.nextControlReqId();
      return new Promise((resolve) => {
        const timer = setTimeout(() => {
          ctx.deletePendingImportY200(reqId);
          resolve({ ok: false, error: "import-y200 timed out" });
        }, 60_000);
        ctx.registerPendingImportY200(reqId, (res) => {
          clearTimeout(timer);
          resolve(res);
        });
        try {
          proc.postMessage({ type: "import-y200", reqId, filePath: y200Path });
        } catch (err: unknown) {
          clearTimeout(timer);
          ctx.deletePendingImportY200(reqId);
          resolve({ ok: false, error: err instanceof Error ? err.message : String(err) });
        }
      });
    },
  );
  ipcMain.on("ttd:spike-result", (event, payload: unknown): void => {
    if (!ctx.isSpikeMode || !isTrustedMainFrame(event, ctx.getMainWindow())) {
      return;
    }
    void finalizeSpikeReport({
      payload,
      steam: ctx.steam,
      getSimExitCodes: ctx.getSimExitCodes,
      getSimRestartCount: ctx.getSimRestartCount,
      isSimAlive: () => ctx.getSimProcess() !== null,
      getSimStatus: ctx.getSimStatus,
      getLastReadySimStatus: ctx.getLastReadySimStatus,
    });
  });
}
