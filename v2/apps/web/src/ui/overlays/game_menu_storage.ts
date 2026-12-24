/**
 * OPFS + `localStorage` metadata index + memory-fallback `.ttd2` save slot persistence
 * and file export helpers for `GameMenuOverlay.tsx`.
 *
 * Pure helper module (NO default export so `overlay_registry.ts` skips this file).
 */

import type { SaveSlotDto } from "@ttd/bridge-types";

export interface StoredSlotRecord {
  readonly slot: SaveSlotDto;
  readonly base64: string;
}

export interface SlotWriteResult {
  readonly ok: boolean;
  readonly backend: "opfs" | "localStorage" | "none";
  readonly error: string | null;
}

export const MEMORY_SLOT_STORE = new Map<string, StoredSlotRecord>();
const OPFS_DIR_NAME = "ttd2_saves";
const SLOT_INDEX_STORAGE_KEY = "ttd2_save_slot_index_v1";
const SLOT_PAYLOAD_PREFIX = "ttd2_save_payload_v1:";

function getLocalStorage(): Storage | null {
  try {
    if (typeof window !== "undefined" && window.localStorage !== undefined) {
      return window.localStorage;
    }
  } catch {
    // Restricted context where accessing localStorage throws.
  }
  return null;
}

function readLocalIndex(): Record<string, SaveSlotDto> {
  const store = getLocalStorage();
  if (store === null) return {};
  try {
    const raw = store.getItem(SLOT_INDEX_STORAGE_KEY);
    if (raw === null || raw.length === 0) return {};
    const parsed: unknown = JSON.parse(raw);
    if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) return {};
    const out: Record<string, SaveSlotDto> = {};
    for (const [k, v] of Object.entries(parsed)) {
      if (isValidSaveSlotDto(v)) {
        out[k] = v;
      }
    }
    return out;
  } catch {
    return {};
  }
}

function writeLocalIndex(index: Record<string, SaveSlotDto>): boolean {
  const store = getLocalStorage();
  if (store === null) return false;
  try {
    store.setItem(SLOT_INDEX_STORAGE_KEY, JSON.stringify(index));
    return true;
  } catch {
    return false;
  }
}

function isValidSaveSlotDto(value: unknown): value is SaveSlotDto {
  if (typeof value !== "object" || value === null) return false;
  const obj = value as Record<string, unknown>;
  return (
    typeof obj["slot_id"] === "string" &&
    typeof obj["label"] === "string" &&
    typeof obj["year"] === "number" &&
    typeof obj["season"] === "number" &&
    typeof obj["seed"] === "string" &&
    typeof obj["byte_len"] === "number"
  );
}

/** Computes the lowest unused manual `slot_N` identifier so saves never overwrite silently. */
export function nextFreeSlotId(existingIds: Iterable<string>): string {
  const used = new Set<number>();
  for (const id of existingIds) {
    const match = /^slot_(\d+)$/.exec(id.trim());
    if (match !== null) {
      const n = Number.parseInt(match[1] ?? "", 10);
      if (Number.isFinite(n) && n > 0) used.add(n);
    }
  }
  let candidate = 1;
  while (used.has(candidate)) candidate += 1;
  return `slot_${candidate}`;
}

function getDirectoryEntries(
  dir: FileSystemDirectoryHandle,
): AsyncIterable<[string, FileSystemHandle]> | null {
  const candidate: unknown = Reflect.get(dir, "entries");
  if (typeof candidate !== "function") return null;
  return Reflect.apply(candidate, dir, []) as AsyncIterable<[string, FileSystemHandle]>;
}

/** Lists persisted save slots by enumerating OPFS sidecars, `localStorage` index, and memory cache. */
export async function listPersistedSlots(): Promise<readonly SaveSlotDto[]> {
  const merged = new Map<string, SaveSlotDto>();
  const index = readLocalIndex();
  for (const slot of Object.values(index)) {
    merged.set(slot.slot_id, slot);
  }

  if (typeof navigator !== "undefined" && typeof navigator.storage?.getDirectory === "function") {
    try {
      const root = await navigator.storage.getDirectory();
      const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
      const b64Slots = new Set<string>();
      const iter = getDirectoryEntries(dir);
      if (iter !== null) {
        for await (const [name, handle] of iter) {
          if (handle.kind !== "file") continue;
          const fileHandle = handle as FileSystemFileHandle;
          if (name.endsWith(".meta.json")) {
            try {
              const text = await (await fileHandle.getFile()).text();
              const parsed: unknown = JSON.parse(text);
              if (isValidSaveSlotDto(parsed)) {
                merged.set(parsed.slot_id, parsed);
              }
            } catch {
              // Skip malformed metadata sidecar cleanly.
            }
          } else if (name.endsWith(".ttd2.b64")) {
            b64Slots.add(name.slice(0, -".ttd2.b64".length));
          }
        }
      }
      for (const slotId of b64Slots) {
        if (!merged.has(slotId)) {
          merged.set(slotId, {
            slot_id: slotId,
            label: slotId,
            year: 0,
            season: 0,
            seed: "0",
            byte_len: 0,
            schema_version: 1,
            is_autosave: slotId.startsWith("autosave_"),
          });
        }
      }
    } catch {
      // Directory may not exist yet on first run.
    }
  }

  for (const record of MEMORY_SLOT_STORE.values()) {
    merged.set(record.slot.slot_id, record.slot);
  }

  return Array.from(merged.values()).sort((a, b) => a.slot_id.localeCompare(b.slot_id, undefined, { numeric: true }));
}

/** Writes `.ttd2.b64` + `.meta.json` to OPFS (with `localStorage` fallback) and reports true persistence status. */
export async function writeOpfsSlot(
  slotId: string,
  base64: string,
  meta: SaveSlotDto,
): Promise<SlotWriteResult> {
  let opfsError: string;
  if (typeof navigator !== "undefined" && typeof navigator.storage?.getDirectory === "function") {
    try {
      const root = await navigator.storage.getDirectory();
      const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: true });
      const dataFh = await dir.getFileHandle(`${slotId}.ttd2.b64`, { create: true });
      const dataWritable = await dataFh.createWritable();
      await dataWritable.write(base64);
      await dataWritable.close();

      const metaFh = await dir.getFileHandle(`${slotId}.meta.json`, { create: true });
      const metaWritable = await metaFh.createWritable();
      await metaWritable.write(JSON.stringify(meta));
      await metaWritable.close();

      const nextIndex = readLocalIndex();
      nextIndex[slotId] = meta;
      writeLocalIndex(nextIndex);
      return { ok: true, backend: "opfs", error: null };
    } catch (err: unknown) {
      opfsError = err instanceof Error ? err.message : String(err);
    }
  } else {
    opfsError = "OPFS unavailable";
  }

  const store = getLocalStorage();
  if (store !== null) {
    try {
      store.setItem(`${SLOT_PAYLOAD_PREFIX}${slotId}`, base64);
      const nextIndex = readLocalIndex();
      nextIndex[slotId] = meta;
      if (!writeLocalIndex(nextIndex)) {
        store.removeItem(`${SLOT_PAYLOAD_PREFIX}${slotId}`);
        return { ok: false, backend: "none", error: "Failed to persist save slot metadata index." };
      }
      return { ok: true, backend: "localStorage", error: opfsError };
    } catch (err: unknown) {
      const lsErr = err instanceof Error ? err.message : String(err);
      return { ok: false, backend: "none", error: `${opfsError}; localStorage failed: ${lsErr}` };
    }
  }

  return { ok: false, backend: "none", error: opfsError ?? "No persistent storage available." };
}

export async function readOpfsSlot(slotId: string): Promise<string | null> {
  if (typeof navigator !== "undefined" && typeof navigator.storage?.getDirectory === "function") {
    try {
      const root = await navigator.storage.getDirectory();
      const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
      const fh = await dir.getFileHandle(`${slotId}.ttd2.b64`, { create: false });
      const file = await fh.getFile();
      const text = await file.text();
      if (text.length > 0) return text;
    } catch {
      // Fall through to localStorage fallback.
    }
  }
  const store = getLocalStorage();
  if (store !== null) {
    try {
      const text = store.getItem(`${SLOT_PAYLOAD_PREFIX}${slotId}`);
      if (text !== null && text.length > 0) return text;
    } catch {
      // Ignore storage access errors.
    }
  }
  return null;
}

export async function deleteOpfsSlot(slotId: string): Promise<void> {
  if (typeof navigator !== "undefined" && typeof navigator.storage?.getDirectory === "function") {
    try {
      const root = await navigator.storage.getDirectory();
      const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
      try {
        await dir.removeEntry(`${slotId}.ttd2.b64`);
      } catch {
        // Ignore missing payload.
      }
      try {
        await dir.removeEntry(`${slotId}.meta.json`);
      } catch {
        // Ignore missing metadata sidecar.
      }
    } catch {
      // Ignore missing directory.
    }
  }
  const store = getLocalStorage();
  if (store !== null) {
    try {
      store.removeItem(`${SLOT_PAYLOAD_PREFIX}${slotId}`);
    } catch {
      // Ignore storage error.
    }
    const nextIndex = readLocalIndex();
    if (Object.prototype.hasOwnProperty.call(nextIndex, slotId)) {
      delete nextIndex[slotId];
      writeLocalIndex(nextIndex);
    }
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
