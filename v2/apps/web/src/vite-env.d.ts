/// <reference types="vite/client" />

import type { AppInfo, SteamStatus } from "@ttd/bridge-types";

export interface DesktopSimCrashInfo {
  readonly code: number | null;
  readonly error: string;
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

/** Typed desktop preload bridge exposed on `window.ttdDesktop` under `contextIsolation: true`. */
export interface DesktopBridge {
  requestSimPort(nonce?: string): Promise<boolean>;
  onSimCrashed(cb: (info: DesktopSimCrashInfo) => void): () => void;
  importY200Fixture(): Promise<{ ok: boolean; error?: string }>;
  listSaveSlots(): Promise<DesktopSaveSlotMeta[]>;
  readSaveSlot(slotId: string): Promise<string | Uint8Array | null>;
  writeSaveSlot(
    slotId: string,
    payload: string | Uint8Array,
    meta: DesktopSaveSlotMeta,
  ): Promise<DesktopSaveSlotWriteResult>;
  deleteSaveSlot(slotId: string): Promise<boolean>;
  readSettings?(): Promise<Record<string, unknown> | null>;
  writeSettings?(settings: Record<string, unknown>): Promise<boolean>;
  setWindowMode?(mode: DesktopDisplayWindowMode): Promise<boolean>;
  getSteamStatus(): Promise<SteamStatus>;
  getAppInfo(): Promise<AppInfo>;
  verifyCloudSaves(): Promise<DesktopCloudSyncReport>;
  pollSteamInput(): Promise<DesktopSteamInputSnapshot>;
  unlockAchievement(id: string): Promise<boolean>;
  isOverlayActive(): Promise<boolean>;
  quit(): Promise<void>;
  reportSpikeResult(result: unknown): void;
}

declare global {
  interface Window {
    readonly ttdDesktop?: DesktopBridge;
  }
}
