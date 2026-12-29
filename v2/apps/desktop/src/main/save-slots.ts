/**
 * Desktop manual save-slot persistence under `userData/saves/` so Steam Auto-Cloud
 * verifies and synchronizes manual `.ttd2` slots alongside `autosave.ttd2`.
 */

import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";

import { validateTtd2HeaderAndMeta } from "./ttd2-meta-keys.js";

const SLOT_ID_RE = /^[A-Za-z0-9_-]{1,64}$/;
const DOS_RESERVED_STEMS = new Set([
  "CON", "PRN", "AUX", "NUL",
  "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
  "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
]);
const STRICT_BASE64_RE = /^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/;
const LZ4_FRAME_MAGIC = Buffer.from([0x04, 0x22, 0x4d, 0x18]);
const TTD2_HEADER_LEN = 46;
const MAX_TTD2_META_BYTES = 4 * 1024 * 1024;
const MAX_TTD2_FILE_BYTES = 64 * 1024 * 1024;
const MAX_TTD2_BASE64_CHARS = Math.ceil(MAX_TTD2_FILE_BYTES / 3) * 4 + 4;
const I32_MIN = -2_147_483_648;
const I32_MAX = 2_147_483_647;
const RETRY_DELAYS_MS = [15, 45, 100];
const YEAR_LABEL_RE = /\b(?:Year\s+|Y)(-?\d+)\b/i;
let tmpSeq = 0;
const slotOpQueues = new Map<string, Promise<void>>();
const slotWriteGen = new Map<string, number>();

function normalizeSlotTargetKey(targetPath: string): string {
  const resolved = path.resolve(targetPath);
  return process.platform === "win32" ? resolved.toLowerCase() : resolved;
}
function enqueueSlotOp<T>(targetPath: string, task: () => Promise<T>): Promise<T> {
  const key = normalizeSlotTargetKey(targetPath);
  const run = (slotOpQueues.get(key) ?? Promise.resolve()).catch(() => undefined).then(task);
  const tail = run.then(() => undefined, () => undefined);
  slotOpQueues.set(key, tail);
  void tail.finally(() => {
    if (slotOpQueues.get(key) === tail) {
      slotOpQueues.delete(key);
      slotWriteGen.delete(key);
    }
  });
  return run;
}

/** Dedicated Save & Quit autosave slot ID so Save & Quit never clobbers `quicksave` (`T-134`). */
export const EXIT_AUTOSAVE_SLOT_ID = "autosave_exit";

/** Returns `true` for the dedicated Save & Quit exit autosave slot (`autosave_exit`). */
export function isExitAutosaveSlotId(slotId: string): boolean {
  return slotId === EXIT_AUTOSAVE_SLOT_ID;
}

/** Returns `true` for reserved rotating/legacy autosave slot IDs (`autosave`, `autosave_*`). */
export function isReservedAutosaveSlotId(slotId: string): boolean {
  const lower = slotId.toLowerCase();
  return lower === "autosave" || lower.startsWith("autosave_");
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

export interface DesktopSaveSlotWriteResult {
  ok: boolean;
  error: string | null;
}

function isValidSlotId(slotId: unknown): slotId is string {
  return (
    typeof slotId === "string" &&
    SLOT_ID_RE.test(slotId) &&
    !DOS_RESERVED_STEMS.has(slotId.toUpperCase())
  );
}

function isValidOptionalNumber(v: unknown): boolean {
  return v === undefined || v === null || (typeof v === "number" && Number.isFinite(v));
}

function isValidOptionalString(v: unknown): boolean {
  return v === undefined || v === null || typeof v === "string";
}

function isValidSlotMeta(value: unknown): value is DesktopSaveSlotMeta {
  if (typeof value !== "object" || value === null) {
    return false;
  }
  const obj = value as Record<string, unknown>;
  return (
    isValidSlotId(obj["slot_id"]) &&
    typeof obj["label"] === "string" &&
    typeof obj["year"] === "number" &&
    Number.isFinite(obj["year"]) &&
    typeof obj["season"] === "number" &&
    Number.isFinite(obj["season"]) &&
    obj["season"] >= 0 &&
    typeof obj["seed"] === "string" &&
    typeof obj["byte_len"] === "number" &&
    Number.isFinite(obj["byte_len"]) &&
    obj["byte_len"] >= 0 &&
    typeof obj["schema_version"] === "number" &&
    Number.isFinite(obj["schema_version"]) &&
    obj["schema_version"] >= 1 &&
    typeof obj["is_autosave"] === "boolean" &&
    isValidOptionalNumber(obj["updated_at_ms"]) &&
    isValidOptionalString(obj["character_name"]) &&
    isValidOptionalString(obj["playthrough_mode"]) &&
    (obj["sandbox_mode"] === undefined || obj["sandbox_mode"] === null || typeof obj["sandbox_mode"] === "boolean") &&
    isValidOptionalNumber(obj["realm_index"]) &&
    isValidOptionalNumber(obj["stage"])
  );
}

/** Validates TTD2 binary magic, header bounds, embedded meta JSON, LZ4 magic, and body SHA-256. */
export function validateTtd2ArchiveBuffer(
  raw: Buffer,
): { ok: true; meta: Record<string, unknown> } | { ok: false; error: string } {
  if (raw.length <= TTD2_HEADER_LEN || raw.length > MAX_TTD2_FILE_BYTES) {
    return { ok: false, error: "invalid TTD2 archive header or size" };
  }
  const header = raw.subarray(0, TTD2_HEADER_LEN);
  const metaLen = header.readUInt32LE(6);
  const bodyStart = TTD2_HEADER_LEN + metaLen;
  if (metaLen < 2 || metaLen > MAX_TTD2_META_BYTES || bodyStart + LZ4_FRAME_MAGIC.length > raw.length) {
    return { ok: false, error: "invalid TTD2 archive header bounds" };
  }
  const metaBytes = raw.subarray(TTD2_HEADER_LEN, bodyStart);
  const bodyMagic = raw.subarray(bodyStart, bodyStart + LZ4_FRAME_MAGIC.length);
  const checked = validateTtd2HeaderAndMeta(header, metaBytes, bodyMagic, raw.length);
  if (!checked.ok) {
    return checked;
  }
  const digest = createHash("sha256").update(raw.subarray(bodyStart)).digest();
  if (!digest.equals(header.subarray(14, 46))) {
    return { ok: false, error: "TTD2 body SHA-256 mismatch" };
  }
  return { ok: true, meta: checked.meta };
}

function delayAsync(ms: number): Promise<void> {
  return new Promise((resolve) => {
    setTimeout(resolve, ms);
  });
}

function errCode(err: unknown): string {
  return typeof err === "object" && err !== null && "code" in err
    ? String((err as { code?: unknown }).code ?? "")
    : "";
}

/** Resolves once every slot write/delete queued so far has settled, bounded by `timeoutMs` (`before-quit` drain). */
export async function drainAllSaveSlotOps(timeoutMs = 2000): Promise<void> {
  const pending = Array.from(slotOpQueues.values());
  if (pending.length === 0) {
    return;
  }
  const timeout = new Promise<void>((resolve) => {
    const timer = setTimeout(resolve, timeoutMs);
    timer.unref();
  });
  await Promise.race([Promise.allSettled(pending).then(() => undefined), timeout]);
}

function matchSlotEntries(entries: readonly fs.Dirent[], savesDir: string, slotId: string): string[] {
  const exact = `${slotId}.ttd2`;
  const extLen = ".ttd2".length;
  const exactFound: string[] = [];
  const ciFound: string[] = [];
  const lowerSlotId = slotId.toLowerCase();
  for (const entry of entries) {
    if (entry.isFile() && entry.name.length > extLen && entry.name.slice(-extLen).toLowerCase() === ".ttd2") {
      const stem = entry.name.slice(0, -extLen);
      if (stem === slotId) exactFound.push(entry.name);
      else if (process.platform === "win32" && stem.toLowerCase() === lowerSlotId) ciFound.push(entry.name);
    }
  }
  const found = exactFound.length > 0 ? exactFound : ciFound;
  found.sort((a, b) => Number(b === exact) - Number(a === exact) || a.localeCompare(b));
  return found.map((name) => path.join(savesDir, name));
}

/**
 * All on-disk twins matching exact case-sensitive `slotId` stem and case-insensitive `.ttd2`
 * extension (`RC16-6-04`), with a case-insensitive stem fallback on Windows NTFS (`T-134`)
 * only when no exact-case stem exists.
 */
export function findSlotFiles(savesDir: string, slotId: string): string[] {
  try {
    return matchSlotEntries(fs.readdirSync(savesDir, { withFileTypes: true }), savesDir, slotId);
  } catch {
    return [];
  }
}

/** Non-blocking async variant of `findSlotFiles` backed by `fs.promises.readdir` (`RC-W1A-04`). */
export async function findSlotFilesAsync(savesDir: string, slotId: string): Promise<string[]> {
  try {
    return matchSlotEntries(await fs.promises.readdir(savesDir, { withFileTypes: true }), savesDir, slotId);
  } catch {
    return [];
  }
}

/** Resolves the existing case-variant file for a slot (or the canonical lowercase `.ttd2` path). */
export function resolveSlotFilePath(savesDir: string, slotId: string): string {
  return findSlotFiles(savesDir, slotId)[0] ?? path.join(savesDir, `${slotId}.ttd2`);
}

async function readValidExistingTargetForBackup(targetPath: string): Promise<Buffer | null> {
  try {
    const stat = await fs.promises.lstat(targetPath);
    if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) {
      return null;
    }
    const existing = await fs.promises.readFile(targetPath);
    return validateTtd2ArchiveBuffer(existing).ok ? existing : null;
  } catch (err: unknown) {
    if (errCode(err) === "ENOENT") {
      return null;
    }
    throw err;
  }
}

async function writeSyncedFile(filePath: string, data: Buffer | string): Promise<void> {
  const fh = await fs.promises.open(filePath, "w");
  try {
    await fh.writeFile(data);
    await fh.sync();
  } finally {
    await fh.close();
  }
}

async function writeAtomicBytes(targetPath: string, data: Buffer | string, gen: number): Promise<void> {
  const key = normalizeSlotTargetKey(targetPath);
  await fs.promises.mkdir(path.dirname(targetPath), { recursive: true });
  tmpSeq += 1;
  const tmpPath = `${targetPath}.${process.pid}.${Date.now()}.${tmpSeq}.tmp`;
  const bakPath = `${targetPath}.bak`;
  try {
    await writeSyncedFile(tmpPath, data);
    let lastErr: unknown = null;
    for (let attempt = 0; attempt <= RETRY_DELAYS_MS.length; attempt += 1) {
      if (slotWriteGen.get(key) !== gen) throw new Error("save write superseded by newer write");
      try {
        const existing = await readValidExistingTargetForBackup(targetPath);
        if (existing !== null) {
          tmpSeq += 1;
          // RC-W1A-04: write already-validated `existing` buffer to a fresh independent inode
          // (no hard-link aliasing, no extra fsync) and atomically rename to `.bak`.
          const bakTmp = `${bakPath}.${process.pid}.${tmpSeq}.tmp`;
          try {
            await fs.promises.writeFile(bakTmp, existing);
            await fs.promises.rename(bakTmp, bakPath);
          } catch (bakErr: unknown) {
            await fs.promises.rm(bakTmp, { force: true }).catch(() => undefined);
            if (errCode(bakErr) !== "ENOENT") throw bakErr;
          }
        }
        await fs.promises.rename(tmpPath, targetPath);
        return;
      } catch (err: unknown) {
        lastErr = err;
        const code = errCode(err);
        if (attempt < RETRY_DELAYS_MS.length && (code === "EPERM" || code === "EBUSY" || code === "EACCES")) {
          await delayAsync(RETRY_DELAYS_MS[attempt] ?? 15);
          continue;
        }
        throw err;
      }
    }
    throw lastErr;
  } catch (err: unknown) {
    await fs.promises.rm(tmpPath, { force: true }).catch(() => undefined);
    throw err;
  }
}

function buildDesktopSlotMetaFromRecord(
  rec: Record<string, unknown>,
  slotId: string,
  size: number,
  mtimeMs: number,
): DesktopSaveSlotMeta {
  const label = rec["label"] as string;
  let year = 0;
  if (typeof rec["year"] === "number") {
    year = rec["year"];
  } else {
    const m = YEAR_LABEL_RE.exec(label);
    if (m !== null && m[1] !== undefined) {
      const parsedYear = Number.parseInt(m[1], 10);
      if (Number.isInteger(parsedYear) && parsedYear >= I32_MIN && parsedYear <= I32_MAX) year = parsedYear;
    }
  }
  return {
    slot_id: slotId, label, year, season: rec["season"] as number, seed: rec["seed"] as string,
    byte_len: size, schema_version: rec["schema_version"] as number, is_autosave: isReservedAutosaveSlotId(slotId),
    updated_at_ms:
      typeof rec["updated_at_ms"] === "number" && Number.isFinite(rec["updated_at_ms"]) && rec["updated_at_ms"] > 0
        ? Math.trunc(rec["updated_at_ms"])
        : Math.trunc(mtimeMs),
    ...(typeof rec["character_name"] === "string" && rec["character_name"].trim().length > 0 ? { character_name: rec["character_name"].trim() } : {}),
    ...(typeof rec["playthrough_mode"] === "string" && rec["playthrough_mode"].trim().length > 0 ? { playthrough_mode: rec["playthrough_mode"].trim() } : {}),
    ...(typeof rec["sandbox_mode"] === "boolean" ? { sandbox_mode: rec["sandbox_mode"] } : {}),
    ...(typeof rec["realm_index"] === "number" && Number.isInteger(rec["realm_index"]) ? { realm_index: rec["realm_index"] } : {}),
    ...(typeof rec["stage"] === "number" && Number.isInteger(rec["stage"]) ? { stage: rec["stage"] } : {}),
  };
}

function readTtd2EmbeddedMeta(ttd2Path: string, slotId: string): DesktopSaveSlotMeta | null {
  let fd: number | null = null;
  try {
    const stat = fs.lstatSync(ttd2Path);
    if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) return null;
    fd = fs.openSync(ttd2Path, "r");
    const header = Buffer.alloc(TTD2_HEADER_LEN);
    if (fs.readSync(fd, header, 0, TTD2_HEADER_LEN, 0) !== TTD2_HEADER_LEN) return null;
    const metaLen = header.readUInt32LE(6);
    if (metaLen < 2 || metaLen > MAX_TTD2_META_BYTES || TTD2_HEADER_LEN + metaLen + LZ4_FRAME_MAGIC.length > stat.size) return null;
    const metaBuf = Buffer.alloc(metaLen);
    if (fs.readSync(fd, metaBuf, 0, metaLen, TTD2_HEADER_LEN) !== metaLen) return null;
    const bodyMagic = Buffer.alloc(LZ4_FRAME_MAGIC.length);
    if (fs.readSync(fd, bodyMagic, 0, LZ4_FRAME_MAGIC.length, TTD2_HEADER_LEN + metaLen) !== LZ4_FRAME_MAGIC.length) return null;
    const checked = validateTtd2HeaderAndMeta(header, metaBuf, bodyMagic, stat.size);
    return checked.ok ? buildDesktopSlotMetaFromRecord(checked.meta, slotId, stat.size, stat.mtimeMs) : null;
  } catch {
    return null;
  } finally {
    if (fd !== null) { try { fs.closeSync(fd); } catch { /* ignore */ } }
  }
}

async function readTtd2EmbeddedMetaAsync(ttd2Path: string, slotId: string): Promise<DesktopSaveSlotMeta | null> {
  let fh: fs.promises.FileHandle | null = null;
  try {
    const stat = await fs.promises.lstat(ttd2Path);
    if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) return null;
    fh = await fs.promises.open(ttd2Path, "r");
    const header = Buffer.alloc(TTD2_HEADER_LEN);
    if ((await fh.read(header, 0, TTD2_HEADER_LEN, 0)).bytesRead !== TTD2_HEADER_LEN) return null;
    const metaLen = header.readUInt32LE(6);
    if (metaLen < 2 || metaLen > MAX_TTD2_META_BYTES || TTD2_HEADER_LEN + metaLen + LZ4_FRAME_MAGIC.length > stat.size) return null;
    const metaBuf = Buffer.alloc(metaLen);
    if ((await fh.read(metaBuf, 0, metaLen, TTD2_HEADER_LEN)).bytesRead !== metaLen) return null;
    const bodyMagic = Buffer.alloc(LZ4_FRAME_MAGIC.length);
    if ((await fh.read(bodyMagic, 0, LZ4_FRAME_MAGIC.length, TTD2_HEADER_LEN + metaLen)).bytesRead !== LZ4_FRAME_MAGIC.length) return null;
    const checked = validateTtd2HeaderAndMeta(header, metaBuf, bodyMagic, stat.size);
    return checked.ok ? buildDesktopSlotMetaFromRecord(checked.meta, slotId, stat.size, stat.mtimeMs) : null;
  } catch {
    return null;
  } finally {
    if (fh !== null) { await fh.close().catch(() => undefined); }
  }
}

/** Lists valid `.ttd2` saves (including `autosave*.ttd2`) from embedded headers only (no sidecar). */
export function listSaveSlots(savesDir: string): DesktopSaveSlotMeta[] {
  let entries: fs.Dirent[];
  try {
    if (!fs.existsSync(savesDir)) return [];
    entries = fs.readdirSync(savesDir, { withFileTypes: true });
  } catch { return []; }
  const best = new Map<string, { meta: DesktopSaveSlotMeta; rank: number; mtimeMs: number }>();
  for (const entry of entries) {
    const lower = entry.name.toLowerCase();
    const isBak = lower.endsWith(".ttd2.bak");
    const isPrimary = !isBak && lower.endsWith(".ttd2");
    if (!entry.isFile() || (!isPrimary && !isBak)) continue;
    const ext = isBak ? ".ttd2.bak" : ".ttd2";
    const slotId = entry.name.slice(0, -ext.length);
    if (!isValidSlotId(slotId)) continue;
    const fullPath = path.join(savesDir, entry.name);
    let meta = readTtd2EmbeddedMeta(fullPath, slotId);
    let usedBak = isBak;
    if (meta === null && isPrimary) { meta = readTtd2EmbeddedMeta(`${fullPath}.bak`, slotId); usedBak = true; }
    if (meta === null) continue;
    const metaPath = usedBak && isPrimary ? `${fullPath}.bak` : fullPath;
    let mtimeMs = 0;
    try { mtimeMs = fs.statSync(metaPath).mtimeMs; } catch { /* raced */ }
    if (mtimeMs > 0 && (meta.updated_at_ms === undefined || meta.updated_at_ms <= 0)) meta.updated_at_ms = Math.trunc(mtimeMs);
    const rank = (usedBak ? 0 : 2) + (entry.name === `${slotId}${ext}` ? 1 : 0);
    const dedupeKey = process.platform === "win32" ? slotId.toLowerCase() : slotId;
    const prev = best.get(dedupeKey);
    if (prev === undefined || rank > prev.rank || (rank === prev.rank && mtimeMs > prev.mtimeMs)) best.set(dedupeKey, { meta, rank, mtimeMs });
  }
  const out = Array.from(best.values(), (b) => b.meta);
  out.sort((a, b) => a.slot_id.localeCompare(b.slot_id, undefined, { numeric: true }));
  return out;
}

/** True non-blocking async slot listing backed by `fs.promises` for Electron main-process IPC (`RC-W1A-04`). */
export async function listSaveSlotsAsync(savesDir: string): Promise<DesktopSaveSlotMeta[]> {
  let entries: fs.Dirent[];
  try {
    entries = await fs.promises.readdir(savesDir, { withFileTypes: true });
  } catch { return []; }
  const best = new Map<string, { meta: DesktopSaveSlotMeta; rank: number; mtimeMs: number }>();
  for (const entry of entries) {
    const lower = entry.name.toLowerCase();
    const isBak = lower.endsWith(".ttd2.bak");
    const isPrimary = !isBak && lower.endsWith(".ttd2");
    if (!entry.isFile() || (!isPrimary && !isBak)) continue;
    const ext = isBak ? ".ttd2.bak" : ".ttd2";
    const slotId = entry.name.slice(0, -ext.length);
    if (!isValidSlotId(slotId)) continue;
    const fullPath = path.join(savesDir, entry.name);
    let meta = await readTtd2EmbeddedMetaAsync(fullPath, slotId);
    let usedBak = isBak;
    if (meta === null && isPrimary) { meta = await readTtd2EmbeddedMetaAsync(`${fullPath}.bak`, slotId); usedBak = true; }
    if (meta === null) continue;
    const metaPath = usedBak && isPrimary ? `${fullPath}.bak` : fullPath;
    let mtimeMs = 0;
    try { mtimeMs = (await fs.promises.stat(metaPath)).mtimeMs; } catch { /* raced */ }
    if (mtimeMs > 0 && (meta.updated_at_ms === undefined || meta.updated_at_ms <= 0)) meta.updated_at_ms = Math.trunc(mtimeMs);
    const rank = (usedBak ? 0 : 2) + (entry.name === `${slotId}${ext}` ? 1 : 0);
    const dedupeKey = process.platform === "win32" ? slotId.toLowerCase() : slotId;
    const prev = best.get(dedupeKey);
    if (prev === undefined || rank > prev.rank || (rank === prev.rank && mtimeMs > prev.mtimeMs)) best.set(dedupeKey, { meta, rank, mtimeMs });
  }
  const out = Array.from(best.values(), (b) => b.meta);
  out.sort((a, b) => a.slot_id.localeCompare(b.slot_id, undefined, { numeric: true }));
  return out;
}

/** Reads a validated save slot's raw `.ttd2` archive as standard base64, or `null` if absent/invalid. */
export function readSaveSlot(savesDir: string, slotId: unknown): string | null {
  if (!isValidSlotId(slotId)) return null;
  const primaries = findSlotFiles(savesDir, slotId);
  const candidates = primaries.length > 0 ? [...primaries, ...primaries.map((p) => `${p}.bak`)] : [path.join(savesDir, `${slotId}.ttd2.bak`)];
  for (const candidate of candidates) {
    try {
      const stat = fs.lstatSync(candidate);
      if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) continue;
      const raw = fs.readFileSync(candidate);
      if (validateTtd2ArchiveBuffer(raw).ok) return raw.toString("base64");
    } catch { /* try next */ }
  }
  return null;
}

/** True non-blocking async variant of `readSaveSlot` using `fs.promises` end-to-end (`RC-W1A-04`). */
export async function readSaveSlotAsync(savesDir: string, slotId: unknown): Promise<string | null> {
  if (!isValidSlotId(slotId)) return null;
  const primaries = await findSlotFilesAsync(savesDir, slotId);
  const candidates = primaries.length > 0 ? [...primaries, ...primaries.map((p) => `${p}.bak`)] : [path.join(savesDir, `${slotId}.ttd2.bak`)];
  for (const candidate of candidates) {
    try {
      const stat = await fs.promises.lstat(candidate);
      if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) continue;
      const raw = await fs.promises.readFile(candidate);
      if (validateTtd2ArchiveBuffer(raw).ok) return raw.toString("base64");
    } catch { /* try next */ }
  }
  return null;
}

function decodeSavePayload(payload: unknown): { ok: true; raw: Buffer } | { ok: false; error: string } {
  if (payload instanceof Uint8Array) {
    if (payload.byteLength === 0) {
      return { ok: false, error: "empty save payload" };
    }
    if (payload.byteLength > MAX_TTD2_FILE_BYTES) {
      return { ok: false, error: "save payload exceeds 64 MiB limit" };
    }
    // RC15-6-14: copy so the validated bytes cannot be mutated by the caller across the async queue.
    return { ok: true, raw: Buffer.from(payload) };
  }
  if (typeof payload !== "string" || payload.length === 0) {
    return { ok: false, error: "empty save payload" };
  }
  if (payload.length > MAX_TTD2_BASE64_CHARS) {
    return { ok: false, error: "save payload exceeds 64 MiB limit" };
  }
  if (!STRICT_BASE64_RE.test(payload)) {
    return { ok: false, error: "invalid base64 save payload" };
  }
  return { ok: true, raw: Buffer.from(payload, "base64") };
}

/**
 * Atomically writes `${slotId}.ttd2` (`tmp -> fsync -> .bak -> rename`, serialized per slot).
 * Accepts `Uint8Array | Buffer` or strict standard base64 `string`.
 * Rejects reserved `autosave` / `autosave_*` slots (`IC-W14-M3-02`).
 */
export async function writeSaveSlot(
  savesDir: string,
  slotId: unknown,
  payload: unknown,
  meta: unknown,
): Promise<DesktopSaveSlotWriteResult> {
  if (!isValidSlotId(slotId)) {
    return { ok: false, error: "invalid slot_id" };
  }
  if (isReservedAutosaveSlotId(slotId) && !isExitAutosaveSlotId(slotId)) {
    return { ok: false, error: "cannot manually overwrite reserved autosave slot" };
  }
  if (!isValidSlotMeta(meta) || meta.slot_id !== slotId) {
    return { ok: false, error: "invalid save slot metadata" };
  }
  const decoded = decodeSavePayload(payload);
  if (!decoded.ok) {
    return decoded;
  }
  const check = validateTtd2ArchiveBuffer(decoded.raw);
  if (!check.ok) {
    return check;
  }
  const targetPath = path.join(savesDir, `${slotId}.ttd2`);
  return enqueueSlotOp(targetPath, async () => {
    const key = normalizeSlotTargetKey(targetPath);
    const gen = (slotWriteGen.get(key) ?? 0) + 1;
    slotWriteGen.set(key, gen);
    try {
      await writeAtomicBytes(targetPath, decoded.raw, gen);
      for (const twin of await findSlotFilesAsync(savesDir, slotId)) {
        // T-134: on Windows NTFS, `slot_1.TTD2` and `slot_1.ttd2` are the SAME inode;
        // comparing normalized keys prevents deleting the save we just wrote.
        if (normalizeSlotTargetKey(twin) !== key) {
          await fs.promises.rm(twin, { force: true }).catch(() => undefined);
        }
      }
      return { ok: true, error: null };
    } catch (err: unknown) {
      return { ok: false, error: err instanceof Error ? err.message : String(err) };
    }
  });
}

/**
 * Deletes `${slotId}.ttd2` (and case-variant twins), `.bak`, and any legacy `${slotId}.meta.json`
 * (serialized per slot). Reserved `autosave*` slots are rotated by `sim-process` and refused here.
 */
export async function deleteSaveSlot(savesDir: string, slotId: unknown): Promise<boolean> {
  if (!isValidSlotId(slotId) || isReservedAutosaveSlotId(slotId)) {
    return false;
  }
  const targetPath = path.join(savesDir, `${slotId}.ttd2`);
  return enqueueSlotOp(targetPath, async () => {
    try {
      for (const file of new Set([targetPath, ...(await findSlotFilesAsync(savesDir, slotId))])) {
        await fs.promises.rm(file, { force: true });
        await fs.promises.rm(`${file}.bak`, { force: true });
      }
      await fs.promises.rm(path.join(savesDir, `${slotId}.meta.json`), { force: true });
      return true;
    } catch {
      return false;
    }
  });
}
