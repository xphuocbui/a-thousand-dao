import { contextBridge, ipcRenderer } from "electron";
import type { AppInfo, SteamStatus } from "@ttd/bridge-types";

const SIM_PORT_CHANNEL = "ttd:sim-port";

/** Typed desktop bridge exposed onto `window.ttdDesktop` under `contextIsolation: true`. */
export interface DesktopBridge {
  requestSimPort(): Promise<boolean>;
  getSteamStatus(): Promise<SteamStatus>;
  getAppInfo(): Promise<AppInfo>;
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
  getSteamStatus(): Promise<SteamStatus> {
    return ipcRenderer.invoke("ttd:steam-status");
  },
  getAppInfo(): Promise<AppInfo> {
    return ipcRenderer.invoke("ttd:app-info");
  },
  reportSpikeResult(result: unknown): void {
    ipcRenderer.send("ttd:spike-result", result);
  },
};

contextBridge.exposeInMainWorld("ttdDesktop", desktopBridge);
