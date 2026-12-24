import { contextBridge, ipcRenderer } from "electron";
import type { AppInfo, SteamStatus } from "@ttd/bridge-types";

const SIM_PORT_CHANNEL = "ttd:sim-port";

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

/** Typed desktop bridge exposed onto `window.ttdDesktop` under `contextIsolation: true`. */
export interface DesktopBridge {
  requestSimPort(): Promise<boolean>;
  importY200Fixture(): Promise<{ ok: boolean; error?: string }>;
  getSteamStatus(): Promise<SteamStatus>;
  getAppInfo(): Promise<AppInfo>;
  verifyCloudSaves(): Promise<DesktopCloudSyncReport>;
  pollSteamInput(): Promise<DesktopSteamInputSnapshot>;
  unlockAchievement(id: string): Promise<boolean>;
  isOverlayActive(): Promise<boolean>;
  reportSpikeResult(result: unknown): void;
}

// Forward transferred MessagePort into the isolated renderer world via window.postMessage
// (Electron contextBridge cannot pass live MessagePort instances directly across callbacks).
ipcRenderer.on(SIM_PORT_CHANNEL, (event: Electron.IpcRendererEvent): void => {
  const port = event.ports[0];
  if (port !== undefined) {
    const targetOrigin =
      window.location.origin && window.location.origin !== "null" ? window.location.origin : "*";
    window.postMessage({ type: SIM_PORT_CHANNEL }, targetOrigin, [port]);
  }
});

const desktopBridge: DesktopBridge = {
  requestSimPort(): Promise<boolean> {
    return ipcRenderer.invoke("ttd:request-sim-port");
  },
  importY200Fixture(): Promise<{ ok: boolean; error?: string }> {
    return ipcRenderer.invoke("ttd:import-y200-fixture");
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
  reportSpikeResult(result: unknown): void {
    ipcRenderer.send("ttd:spike-result", result);
  },
};

contextBridge.exposeInMainWorld("ttdDesktop", desktopBridge);
