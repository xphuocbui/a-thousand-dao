/**
 * OPFS + `localStorage` metadata index + memory-fallback `.ttd2` save slot persistence
 * and file export helpers for `GameMenuOverlay.tsx`.
 *
 * Pure helper module (NO default export so `overlay_registry.ts` skips this file).
 */

import { warnBackgroundFailure } from "../components/mutation_feedback.js";
import type { SaveSlotDto } from "@ttd/bridge-types";

/** Enriched save-slot card metadata (additive optional fields over wire `SaveSlotDto`). */
export type SaveSlotCardMeta = SaveSlotDto & {
  readonly updated_at_ms?: number | null;
  readonly character_name?: string | null;
  readonly realm_name?: string | null;
};

export interface StoredSlotRecord {
  readonly slot: SaveSlotCardMeta;
  readonly base64: string;
}

export interface SlotWriteResult {
  readonly ok: boolean;
  readonly backend: "desktop" | "opfs" | "localStorage" | "none";
  readonly error: string | null;
}

export interface SlotDeleteResult {
  readonly ok: boolean;
  readonly error: string | null;
}

/** Computes exact decoded byte length of a base64-encoded `.ttd2` archive (`RC608-P3-08`). */
export function base64ByteLength(base64: string): number {
  const clean = base64.trim();
  if (clean.length === 0) return 0;
  let padding = 0;
  if (clean.endsWith("==")) padding = 2;
  else if (clean.endsWith("=")) padding = 1;
  return Math.max(0, Math.floor((clean.length * 3) / 4) - padding);
}

/** Decodes a base64 string into binary `Uint8Array` for additive binary IPC (`RC608-P2-21`). */
export function base64ToUint8Array(base64: string): Uint8Array {
  const bin = atob(base64);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i += 1) {
    bytes[i] = bin.charCodeAt(i);
  }
  return bytes;
}

/** Encodes a `Uint8Array` into standard base64 string. */
export function uint8ArrayToBase64(bytes: Uint8Array): string {
  let binary = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunk));
  }
  return btoa(binary);
}

export const MEMORY_SLOT_STORE = new Map<string, StoredSlotRecord>();
const OPFS_DIR_NAME = "ttd2_saves";
const SLOT_INDEX_STORAGE_KEY = "ttd2_save_slot_index_v1";
const SLOT_PAYLOAD_PREFIX = "ttd2_save_payload_v1:";

/** Returns true when Electron Desktop save-slot IPC is available (`IC-W14-M3-02`, `RC8A-P1-09`). */
export function isDesktopIpcAvailable(): boolean {
  if (typeof window === "undefined") return false;
  const desktop = window.ttdDesktop;
  return desktop !== undefined && typeof desktop.listSaveSlots === "function";
}

/** Returns true when a slot identifier targets a reserved autosave slot (`autosave` / `autosave_*`). */
export function isAutosaveSlotId(slotId: string): boolean {
  return /^autosave(?:_[a-z0-9_-]+)?$/i.test(slotId.trim());
}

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

function readLocalIndex(): Record<string, SaveSlotCardMeta> {
  const store = getLocalStorage();
  if (store === null) return {};
  try {
    const raw = store.getItem(SLOT_INDEX_STORAGE_KEY);
    if (raw === null || raw.length === 0) return {};
    const parsed: unknown = JSON.parse(raw);
    if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) return {};
    const out: Record<string, SaveSlotCardMeta> = {};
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

function writeLocalIndex(index: Record<string, SaveSlotCardMeta>): boolean {
  const store = getLocalStorage();
  if (store === null) return false;
  try {
    store.setItem(SLOT_INDEX_STORAGE_KEY, JSON.stringify(index));
    return true;
  } catch {
    return false;
  }
}

function isOptStr(v: unknown): boolean {
  return v === undefined || v === null || typeof v === "string";
}
function isOptNum(v: unknown): boolean {
  return v === undefined || v === null || (typeof v === "number" && Number.isFinite(v));
}

function isValidSaveSlotDto(value: unknown): value is SaveSlotCardMeta {
  if (typeof value !== "object" || value === null) return false;
  const obj = value as Record<string, unknown>;
  return (
    typeof obj["slot_id"] === "string" &&
    typeof obj["label"] === "string" &&
    typeof obj["year"] === "number" &&
    typeof obj["season"] === "number" &&
    typeof obj["seed"] === "string" &&
    typeof obj["byte_len"] === "number" &&
    isOptNum(obj["updated_at_ms"]) &&
    isOptStr(obj["character_name"]) &&
    isOptStr(obj["realm_name"]) &&
    isOptStr(obj["playthrough_mode"]) &&
    (obj["sandbox_mode"] === undefined || obj["sandbox_mode"] === null || typeof obj["sandbox_mode"] === "boolean") &&
    isOptNum(obj["realm_index"]) &&
    isOptNum(obj["stage"])
  );
}

/** Computes the lowest unused manual `slot_N` identifier so saves never overwrite silently. */
export function nextFreeSlotId(existingIds: Iterable<string>): string {
  const used = new Set<number>();
  for (const id of existingIds) {
    const match = /^slot_(\d+)$/i.exec(id.trim());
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

/** Lists persisted save slots via Electron native IPC (strictly authoritative on Desktop, `RC8A-P1-09`), else OPFS/`localStorage`/memory cache. */
export async function listPersistedSlots(): Promise<readonly SaveSlotCardMeta[]> {
  const merged = new Map<string, SaveSlotCardMeta>();
  const desktop = typeof window !== "undefined" ? window.ttdDesktop : undefined;
  if (desktop !== undefined && typeof desktop.listSaveSlots === "function") {
    try {
      const nativeSlots = await desktop.listSaveSlots();
      for (const slot of nativeSlots) {
        if (isValidSaveSlotDto(slot)) {
          merged.set(slot.slot_id, slot);
        }
      }
    } catch {
      // Strictly authoritative on Desktop: NEVER fall back to OPFS/localStorage or `MEMORY_SLOT_STORE` (`RC8A-P1-09`).
    }
    return Array.from(merged.values()).sort((a, b) =>
      a.slot_id.localeCompare(b.slot_id, undefined, { numeric: true }),
    );
  }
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
            is_autosave: slotId === "autosave" || slotId.startsWith("autosave_"),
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

/** Writes `.ttd2` save slot via Electron native IPC when available, else OPFS (with `localStorage` fallback). */
export async function writeOpfsSlot(
  slotId: string,
  base64: string,
  meta: SaveSlotCardMeta,
): Promise<SlotWriteResult> {
  const desktop = typeof window !== "undefined" ? window.ttdDesktop : undefined;
  if (desktop !== undefined && typeof desktop.writeSaveSlot === "function") {
    try {
      const bytes = base64ToUint8Array(base64);
      const desktopMeta = {
        slot_id: meta.slot_id,
        label: meta.label,
        year: meta.year,
        season: meta.season,
        seed: meta.seed,
        byte_len: meta.byte_len,
        schema_version: meta.schema_version,
        is_autosave: meta.is_autosave,
        ...(typeof meta.updated_at_ms === "number" ? { updated_at_ms: meta.updated_at_ms } : {}),
        ...(meta.character_name !== undefined ? { character_name: meta.character_name } : {}),
        ...(meta.playthrough_mode !== undefined ? { playthrough_mode: meta.playthrough_mode } : {}),
        ...(meta.sandbox_mode !== undefined ? { sandbox_mode: meta.sandbox_mode } : {}),
        ...(meta.realm_index !== undefined ? { realm_index: meta.realm_index } : {}),
        ...(meta.stage !== undefined ? { stage: meta.stage } : {}),
      };
      const res = await desktop.writeSaveSlot(slotId, bytes, desktopMeta);
      return {
        ok: res.ok,
        backend: res.ok ? "desktop" : "none",
        error: res.error,
      };
    } catch (err: unknown) {
      return {
        ok: false,
        backend: "none",
        error: err instanceof Error ? err.message : String(err),
      };
    }
  }
  let opfsError: string;
  if (typeof navigator !== "undefined" && typeof navigator.storage?.getDirectory === "function") {
    try {
      const root = await navigator.storage.getDirectory();
      const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: true });
      // Snapshot prior payload so a failed metadata write restores instead of destroying an existing save (`RC15-8A-P2-01`).
      let prevData: string | null = null;
      try {
        const oldFh = await dir.getFileHandle(`${slotId}.ttd2.b64`, { create: false });
        prevData = await (await oldFh.getFile()).text();
      } catch {
        prevData = null;
      }
      const dataFh = await dir.getFileHandle(`${slotId}.ttd2.b64`, { create: true });
      const dataWritable = await dataFh.createWritable();
      await dataWritable.write(base64);
      await dataWritable.close();

      try {
        const metaFh = await dir.getFileHandle(`${slotId}.meta.json`, { create: true });
        const metaWritable = await metaFh.createWritable();
        await metaWritable.write(JSON.stringify(meta));
        await metaWritable.close();
      } catch (metaErr) {
        if (prevData !== null) {
          try {
            const restoreW = await dataFh.createWritable();
            await restoreW.write(prevData);
            await restoreW.close();
          } catch {
            // Best-effort restore of previous payload.
          }
        } else {
          await dir.removeEntry(`${slotId}.ttd2.b64`).catch(() => undefined);
        }
        throw metaErr;
      }

      const store = getLocalStorage();
      if (store !== null) {
        try {
          store.removeItem(`${SLOT_PAYLOAD_PREFIX}${slotId}`);
        } catch {
          // Ignore storage cleanup error.
        }
      }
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
      // Remove any older OPFS copy for this slot so future reads never return stale data (`R2-09 P2-15`).
      if (typeof navigator !== "undefined" && typeof navigator.storage?.getDirectory === "function") {
        try {
          const root = await navigator.storage.getDirectory();
          const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
          await dir.removeEntry(`${slotId}.ttd2.b64`).catch(() => undefined);
          await dir.removeEntry(`${slotId}.meta.json`).catch(() => undefined);
        } catch {
          // Ignore missing OPFS directory during fallback cleanup.
        }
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
  const desktop = typeof window !== "undefined" ? window.ttdDesktop : undefined;
  if (desktop !== undefined && typeof desktop.readSaveSlot === "function") {
    // Strictly authoritative on Desktop: NEVER fall back to OPFS/localStorage (`RC608-P1-15`, `IC-X04`).
    try {
      const data = await desktop.readSaveSlot(slotId);
      if (data instanceof Uint8Array) {
        return data.byteLength > 0 ? uint8ArrayToBase64(data) : null;
      }
      if (typeof data === "string" && data.length > 0) return data;
      return null;
    } catch {
      return null;
    }
  }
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

export async function deleteOpfsSlot(slotId: string): Promise<SlotDeleteResult> {
  const desktop = typeof window !== "undefined" ? window.ttdDesktop : undefined;
  if (desktop !== undefined && typeof desktop.deleteSaveSlot === "function") {
    // Strictly authoritative on Desktop: surface IPC delete failures explicitly (`RC608-P1-15`, `IC-X04`).
    try {
      const ok = await desktop.deleteSaveSlot(slotId);
      return ok
        ? { ok: true, error: null }
        : { ok: false, error: `Failed to delete save slot "${slotId}" on Desktop.` };
    } catch (err: unknown) {
      return {
        ok: false,
        error: err instanceof Error ? err.message : String(err),
      };
    }
  }
  let opfsError: string | null = null;
  if (typeof navigator !== "undefined" && typeof navigator.storage?.getDirectory === "function") {
    try {
      const root = await navigator.storage.getDirectory();
      const dir = await root.getDirectoryHandle(OPFS_DIR_NAME, { create: false });
      try {
        await dir.removeEntry(`${slotId}.ttd2.b64`);
      } catch (err: unknown) {
        if (!(err instanceof DOMException && err.name === "NotFoundError")) {
          opfsError = err instanceof Error ? err.message : String(err);
        }
      }
      try {
        await dir.removeEntry(`${slotId}.meta.json`);
      } catch (err: unknown) {
        if (!(err instanceof DOMException && err.name === "NotFoundError")) {
          opfsError = opfsError ?? (err instanceof Error ? err.message : String(err));
        }
      }
    } catch (err: unknown) {
      if (!(err instanceof DOMException && err.name === "NotFoundError")) {
        opfsError = err instanceof Error ? err.message : String(err);
      }
    }
  }
  const store = getLocalStorage();
  if (store !== null) {
    try {
      store.removeItem(`${SLOT_PAYLOAD_PREFIX}${slotId}`);
    } catch (err: unknown) {
      return { ok: false, error: err instanceof Error ? err.message : String(err) };
    }
    const nextIndex = readLocalIndex();
    if (Object.prototype.hasOwnProperty.call(nextIndex, slotId)) {
      delete nextIndex[slotId];
      writeLocalIndex(nextIndex);
    }
  }
  return opfsError !== null ? { ok: false, error: opfsError } : { ok: true, error: null };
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
    // Defer revoking Blob URL so browsers finish initiating the download (`S20-P1-07`).
    if (typeof window !== "undefined" && typeof window.setTimeout === "function") {
      window.setTimeout(() => URL.revokeObjectURL(url), 1000);
    } else {
      URL.revokeObjectURL(url);
    }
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
  if (window.ttdDesktop !== undefined && typeof window.ttdDesktop.quit === "function") {
    return () => {
      void window.ttdDesktop?.quit();
    };
  }
  const legacy: unknown = Reflect.get(window, "electronAPI");
  if (typeof legacy === "object" && legacy !== null) {
    const quit: unknown = Reflect.get(legacy, "quit");
    if (typeof quit === "function") {
      return () => {
        Reflect.apply(quit, legacy, []);
      };
    }
  }
  return null;
}

/** Writes a rolling Web OPFS autosave (`autosave_1..3`) when running outside Electron Desktop (`RC15-8A-P2-01`). */
export async function persistWebAutosaveRing(
  slotNum: number,
  base64: string,
  year: number,
  season: number,
  seed: string,
): Promise<SlotWriteResult> {
  const idx = ((Math.max(1, Math.trunc(slotNum)) - 1) % 3) + 1;
  const slotId = `autosave_${idx}`;
  return writeOpfsSlot(slotId, base64, {
    slot_id: slotId, label: `Autosave Y${year}`, year, season, seed,
    byte_len: base64ByteLength(base64), schema_version: 1, is_autosave: true, updated_at_ms: Date.now(),
  });
}

/** Captures a live `save_to_slot` snapshot and writes it to storage (used by Web autosave ring & F5 quicksave). */
export async function saveNamedSlotFromHost(
  postFn: (slotId: string, label: string) => Promise<{ readonly kind: string; readonly ttd2_base64?: string }>,
  slotId: string,
  label: string,
  year: number,
  season: number,
  seed = "0",
  rollbackFn?: (slotId: string) => Promise<unknown>,
): Promise<boolean> {
  const reply = await postFn(slotId, label);
  if (reply.kind !== "save_snapshot" || typeof reply.ttd2_base64 !== "string") return false;
  const meta: SaveSlotCardMeta = {
    slot_id: slotId, label, year, season, seed: seed.length > 0 ? seed : "0",
    byte_len: base64ByteLength(reply.ttd2_base64), schema_version: 1, is_autosave: isAutosaveSlotId(slotId),
    updated_at_ms: Date.now(),
  };
  const wr = await writeOpfsSlot(slotId, reply.ttd2_base64, meta);
  if (!wr.ok) {
    if (rollbackFn !== undefined) {
      await rollbackFn(slotId).catch((err: unknown) => warnBackgroundFailure("rollback_save_slot", err));
    }
    return false;
  }
  if (!isDesktopIpcAvailable()) MEMORY_SLOT_STORE.set(slotId, { base64: reply.ttd2_base64, slot: meta });
  return true;
}

/** Hotkey reference rows displayed in `GameMenuOverlay` Help tab. */
export const GAME_MENU_HOTKEY_ROWS: ReadonlyArray<readonly [string, string, string, string]> = [
  ["C / I / S", "Character / Items / Sect", "Nhân vật / Hành trang / Tông môn", "人物 / 行囊 / 宗门"],
  ["P / V / M", "Places / Provinces / Market", "Địa điểm / Châu quận / Phường thị", "地点 / 州郡 / 坊市"],
  ["R / J / N", "Relationships / Quests / News", "Nhân duyên / Nhiệm vụ / Tin tức", "关系 / 任务 / 消息"],
  ["K / L / X", "Rankings / World Legends / Codex", "Xếp hạng / Truyền kỳ / Điển tịch", "排行 / 世间传说 / 图鉴"],
  ["D", "Dao Do Constellation & 301-Way", "Đạo Đồ & Tam Bách Nhất Đạo", "道图与三百一道"],
  ["A / U / F / T", "Abode / Auction / Refining / Talismans", "Động phủ / Đấu giá / Luyện bảo / Phù lục", "洞府 / 拍卖 / 炼宝 / 符箓"],
  ["B / E / O", "Beasts / Economy / Outliner", "Linh thú / Kinh tế / Sổ ghi nhớ", "灵兽 / 经济 / 速览"],
  ["G", "God Mode (Observer Mode)", "Thiên Đạo (Quan Sát)", "天道权能（观想模式）"],
  ["Q / F2", "Inspect tooltip on selected focus", "Xem chú giải mục đang chọn", "查看当前焦点提示"],
  ["F1 / Esc", "Wiki / Unwind or Game Menu", "Bách khoa / Đóng tầng hoặc Thực đơn", "百科 / 返回或菜单"],
];
