/**
 * OPFS + memory-fallback `.ttd2` save slot persistence & file export helpers for `GameMenuOverlay.tsx`.
 *
 * Pure helper module (NO default export so `overlay_registry.ts` skips this file).
 */

import type { SaveSlotDto } from "@ttd/bridge-types";

export interface StoredSlotRecord {
  readonly slot: SaveSlotDto;
  readonly base64: string;
}

export const MEMORY_SLOT_STORE = new Map<string, StoredSlotRecord>();
const OPFS_DIR_NAME = "ttd2_saves";

export async function writeOpfsSlot(slotId: string, base64: string): Promise<void> {
  if (typeof navigator === "undefined" || typeof navigator.storage?.getDirectory !== "function") {
    return;
  }
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: true });
    const fh = await dir.getFileHandle(`${slotId}.ttd2.b64`, { create: true });
    const writable = await fh.createWritable();
    await writable.write(base64);
    await writable.close();
  } catch {
    // Graceful fallback to MEMORY_SLOT_STORE in restricted headless/private contexts.
  }
}

export async function readOpfsSlot(slotId: string): Promise<string | null> {
  if (typeof navigator === "undefined" || typeof navigator.storage?.getDirectory !== "function") {
    return null;
  }
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
    const fh = await dir.getFileHandle(`${slotId}.ttd2.b64`, { create: false });
    const file = await fh.getFile();
    const text = await file.text();
    return text.length > 0 ? text : null;
  } catch {
    return null;
  }
}

export async function deleteOpfsSlot(slotId: string): Promise<void> {
  if (typeof navigator === "undefined" || typeof navigator.storage?.getDirectory !== "function") {
    return;
  }
  try {
    const root = await navigator.storage.getDirectory();
    const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
    await dir.removeEntry(`${slotId}.ttd2.b64`);
  } catch {
    // Ignore missing entries.
  }
}

/** Triggers a browser download of raw `.ttd2` save bytes encoded as base64. */
export function downloadTtd2File(slotId: string, base64: string): boolean {
  if (typeof document === "undefined" || typeof URL.createObjectURL !== "function") {
    return false;
  }
  try {
    const bin = atob(base64);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i += 1) {
      bytes[i] = bin.charCodeAt(i);
    }
    const blob = new Blob([bytes], { type: "application/octet-stream" });
    const url = URL.createObjectURL(blob);
    const a = document.createElement("a");
    a.href = url;
    a.download = `${slotId}.ttd2`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
    return true;
  } catch {
    return false;
  }
}

/** Encodes raw uploaded `.ttd2` binary bytes cleanly to base64. */
export async function fileToBase64(file: File): Promise<string> {
  const buf = await file.arrayBuffer();
  const bytes = new Uint8Array(buf);
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

/** Detects whether Electron desktop quit API is exposed by preload bridge. */
export function getDesktopQuitFn(): (() => void) | null {
  if (typeof window === "undefined") return null;
  for (const key of ["ttdDesktop", "electronAPI"] as const) {
    const bridge: unknown = Reflect.get(window, key);
    if (typeof bridge === "object" && bridge !== null) {
      const quit: unknown = Reflect.get(bridge, "quit");
      if (typeof quit === "function") {
        return () => {
          Reflect.apply(quit, bridge, []);
        };
      }
    }
  }
  return null;
}
