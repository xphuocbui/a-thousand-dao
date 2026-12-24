/// <reference types="vite/client" />

import type { AppInfo, SteamStatus } from "@ttd/bridge-types";

/** Typed desktop preload bridge exposed on `window.ttdDesktop` under `contextIsolation: true`. */
export interface DesktopBridge {
  requestSimPort(): Promise<boolean>;
  importY200Fixture?(): Promise<{ ok: boolean; error?: string }>;
  getSteamStatus(): Promise<SteamStatus>;
  getAppInfo(): Promise<AppInfo>;
  reportSpikeResult(result: unknown): void;
}

declare global {
  interface Window {
    readonly ttdDesktop?: DesktopBridge;
  }
}
