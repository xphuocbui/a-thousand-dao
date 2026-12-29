import { contextBridge, ipcRenderer } from "electron";
import type { AppInfo, SteamStatus } from "@ttd/bridge-types";

const SIM_PORT_CHANNEL = "ttd:sim-port";
const SIM_CRASHED_CHANNEL = "ttd:sim-crashed";
const LOOPBACK_ORIGIN_RE = /^https?:\/\/(localhost|127\.0\.0\.1|\[::1\])(:\d+)?$/;

function resolveTrustedOrigin(): string | null {
  const origin = window.location.origin;
  if (!origin || origin === "null") {
    return null;
  }
  if (origin === "app://local" || LOOPBACK_ORIGIN_RE.test(origin)) {
    return origin;
  }
  return null;
}

export interface DesktopCloudSyncReport {
  ok: boolean;
  offline: boolean;
  cloudEnabled: boolean;
  savesDir: string;
  verifiedCount: number;
  rejectedCount: number;
  manifestSha256: string;
  entries: Array<{
    fileName: string;
    sizeBytes: string;
    sha256Hex: string;
    validHeader: boolean;
    rejectedBlank: boolean;
    ioError?: boolean;
  }>;
  reason?: string | null;
}

export interface DesktopSteamInputSnapshot {
  active: boolean;
  offline: boolean;
  controllerCount: number;
  digital: Array<{ name: string; pressed: boolean; active: boolean }>;
  analog: Array<{ name: string; x: number; y: number; active: boolean }>;
}

export interface DesktopSaveSlotMeta {
  slot_id: string;
  label: string;
  year: number;
  season: number;
  seed: string;
  byte_len: number;
  schema_version: number;
  is_autosave: boolean;
  updated_at_ms?: number;
  character_name?: string | null;
  playthrough_mode?: string | null;
  sandbox_mode?: boolean | null;
  realm_index?: number | null;
  stage?: number | null;
}

export type DesktopDisplayWindowMode = "windowed" | "borderless" | "fullscreen";

export interface DesktopSaveSlotWriteResult {
  ok: boolean;
  error: string | null;
}

export interface DesktopSimCrashInfo {
  readonly code: number | null;
  readonly error: string;
}

function normalizeSimCrashInfo(meta: unknown): DesktopSimCrashInfo {
  const info = typeof meta === "object" && meta !== null ? (meta as Record<string, unknown>) : {};
  return {
    code: typeof info["code"] === "number" ? info["code"] : null,
    error:
      typeof info["error"] === "string"
        ? info["error"]
        : "simulation utility process crashed unexpectedly",
  };
}

/** Typed desktop bridge exposed onto `window.ttdDesktop` under `contextIsolation: true`. */
export interface DesktopBridge {
  requestSimPort(nonce?: string): Promise<boolean>;
  onSimCrashed(cb: (info: DesktopSimCrashInfo) => void): () => void;
  importY200Fixture(): Promise<{ ok: boolean; error?: string }>;
  listSaveSlots(): Promise<DesktopSaveSlotMeta[]>;
  readSaveSlot(slotId: string): Promise<string | null>;
  writeSaveSlot(
    slotId: string,
    payload: string | Uint8Array,
    meta: DesktopSaveSlotMeta,
  ): Promise<DesktopSaveSlotWriteResult>;
  deleteSaveSlot(slotId: string): Promise<boolean>;
  readSettings(): Promise<Record<string, unknown> | null>;
  writeSettings(settings: Record<string, unknown>): Promise<boolean>;
  setWindowMode(mode: DesktopDisplayWindowMode): Promise<boolean>;
  getSteamStatus(): Promise<SteamStatus>;
  getAppInfo(): Promise<AppInfo>;
  verifyCloudSaves(): Promise<DesktopCloudSyncReport>;
  pollSteamInput(): Promise<DesktopSteamInputSnapshot>;
  unlockAchievement(id: string): Promise<boolean>;
  isOverlayActive(): Promise<boolean>;
  quit(): Promise<void>;
  reportSpikeResult(result: unknown): void;
}

// Forward transferred MessagePort into the isolated renderer world via window.postMessage
// (Electron contextBridge cannot pass live MessagePort instances directly across callbacks).
ipcRenderer.on(SIM_PORT_CHANNEL, (event: Electron.IpcRendererEvent, meta: unknown): void => {
  const port = event.ports[0];
  if (port !== undefined) {
    const origin = resolveTrustedOrigin();
    if (origin === null) {
      port.close();
      return;
    }
    const info =
      typeof meta === "object" && meta !== null ? (meta as Record<string, unknown>) : {};
    window.postMessage(
      {
        type: SIM_PORT_CHANNEL,
        nonce: typeof info["nonce"] === "string" ? info["nonce"] : null,
        restarted: info["restarted"] === true,
        worldRestored: info["worldRestored"] === true,
        restoreError: typeof info["restoreError"] === "string" ? info["restoreError"] : null,
      },
      origin,
      [port],
    );
  }
});

const desktopBridge: DesktopBridge = {
  requestSimPort(nonce?: string): Promise<boolean> {
    return ipcRenderer.invoke("ttd:request-sim-port", nonce);
  },
  onSimCrashed(cb: (info: DesktopSimCrashInfo) => void): () => void {
    const listener = (_event: Electron.IpcRendererEvent, info: unknown): void => {
      cb(normalizeSimCrashInfo(info));
    };
    ipcRenderer.on(SIM_CRASHED_CHANNEL, listener);
    return (): void => {
      ipcRenderer.removeListener(SIM_CRASHED_CHANNEL, listener);
    };
  },
  importY200Fixture(): Promise<{ ok: boolean; error?: string }> {
    return ipcRenderer.invoke("ttd:import-y200-fixture");
  },
  listSaveSlots(): Promise<DesktopSaveSlotMeta[]> {
    return ipcRenderer.invoke("ttd:save-slots-list");
  },
  readSaveSlot(slotId: string): Promise<string | null> {
    return ipcRenderer.invoke("ttd:save-slot-read", slotId);
  },
  writeSaveSlot(
    slotId: string,
    payload: string | Uint8Array,
    meta: DesktopSaveSlotMeta,
  ): Promise<DesktopSaveSlotWriteResult> {
    return ipcRenderer.invoke("ttd:save-slot-write", slotId, payload, meta);
  },
  deleteSaveSlot(slotId: string): Promise<boolean> {
    return ipcRenderer.invoke("ttd:save-slot-delete", slotId);
  },
  readSettings(): Promise<Record<string, unknown> | null> {
    return ipcRenderer.invoke("ttd:settings-read");
  },
  writeSettings(settings: Record<string, unknown>): Promise<boolean> {
    return ipcRenderer.invoke("ttd:settings-write", settings);
  },
  setWindowMode(mode: DesktopDisplayWindowMode): Promise<boolean> {
    return ipcRenderer.invoke("ttd:window-mode-set", mode);
  },
  getSteamStatus(): Promise<SteamStatus> {
    return ipcRenderer.invoke("ttd:steam-status");
  },
  getAppInfo(): Promise<AppInfo> {
    return ipcRenderer.invoke("ttd:app-info");
  },
  verifyCloudSaves(): Promise<DesktopCloudSyncReport> {
    return ipcRenderer.invoke("ttd:steam-cloud-verify");
  },
  pollSteamInput(): Promise<DesktopSteamInputSnapshot> {
    return ipcRenderer.invoke("ttd:steam-input-poll");
  },
  unlockAchievement(id: string): Promise<boolean> {
    return ipcRenderer.invoke("ttd:steam-unlock-achievement", id);
  },
  isOverlayActive(): Promise<boolean> {
    return ipcRenderer.invoke("ttd:steam-overlay-active");
  },
  quit(): Promise<void> {
    return ipcRenderer.invoke("ttd:quit");
  },
  reportSpikeResult(result: unknown): void {
    ipcRenderer.send("ttd:spike-result", result);
  },
};

contextBridge.exposeInMainWorld("ttdDesktop", desktopBridge);
