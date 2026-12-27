/**
 * Desktop manual save-slot persistence under `userData/saves/` so Steam Auto-Cloud
 * verifies and synchronizes manual `.ttd2` slots alongside `autosave.ttd2`.
 */

import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";

import { hasDuplicateTopLevelKeys } from "./ttd2-meta-keys.js";

const SLOT_ID_RE = /^[A-Za-z0-9_-]{1,64}$/;
const DOS_RESERVED_STEMS = new Set([
  "CON", "PRN", "AUX", "NUL",
  "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
  "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
]);
const STRICT_BASE64_RE = /^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/;
const STRICT_INT_TOKEN_RE = /^-?(?:0|[1-9]\d*)$/;
const LZ4_FRAME_MAGIC = Buffer.from([0x04, 0x22, 0x4d, 0x18]);
const TTD2_HEADER_LEN = 46;
const MAX_TTD2_META_BYTES = 4 * 1024 * 1024;
const MAX_TTD2_RAW_BYTES = 256 * 1024 * 1024;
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
  void tail.finally(() => { if (slotOpQueues.get(key) === tail) slotOpQueues.delete(key); });
  return run;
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
    typeof obj["is_autosave"] === "boolean"
  );
}

/** Extracts raw numeric tokens for top-level keys only (depth 1) to reject `1.0`/`1e2` (`RC16-6-14`). */
function readTopLevelNumericTokens(s: string): Map<string, string> {
  const out = new Map<string, string>();
  let i = 0;
  const n = s.length;
  const ws = (): void => { while (i < n && /\s/.test(s[i] ?? "")) i += 1; };
  const str = (): string | null => {
    if (s[i] !== '"') return null;
    const st = i++;
    while (i < n) {
      if (s[i] === "\\") { i += 2; continue; }
      if (s[i] === '"') { i += 1; try { return JSON.parse(s.slice(st, i)) as string; } catch { return null; } }
      i += 1;
    }
    return null;
  };
  const skip = (): void => {
    ws();
    if (s[i] === '"') { str(); return; }
    if (s[i] === "{" || s[i] === "[") {
      const open = s[i]; const close = open === "{" ? "}" : "]"; let d = 1; i += 1;
      while (i < n && d > 0) { if (s[i] === '"') { str(); continue; } if (s[i] === open) d += 1; else if (s[i] === close) d -= 1; i += 1; }
      return;
    }
    while (i < n && !",}]".includes(s[i] ?? "")) i += 1;
  };
  ws(); if (s[i++] !== "{") return out;
  while (i < n) {
    ws(); if (s[i] === "}") break;
    const k = str(); if (k === null) break;
    ws(); if (s[i++] !== ":") break;
    ws(); const vs = i; skip();
    const raw = s.slice(vs, i).trim();
    if (/^-?\d/.test(raw)) out.set(k, raw);
    ws(); if (s[i] === ",") { i += 1; continue; }
    break;
  }
  return out;
}

/** Shared TTD2 header + embedded metadata + LZ4 frame-magic validator matching `napi-steam`. */
function validateTtd2HeaderAndMeta(
  header: Buffer,
  metaBytes: Buffer,
  bodyMagic: Buffer,
  fileSize: number,
): { ok: true; meta: Record<string, unknown>; metaLen: number } | { ok: false; error: string } {
  if (
    header.length !== TTD2_HEADER_LEN ||
    fileSize <= TTD2_HEADER_LEN ||
    fileSize > MAX_TTD2_FILE_BYTES ||
    header.subarray(0, 4).toString("ascii") !== "TTD2"
  ) {
    return { ok: false, error: "invalid TTD2 archive header or size" };
  }
  const format = header.readUInt16LE(4);
  const metaLen = header.readUInt32LE(6);
  const rawLen = header.readUInt32LE(10);
  if (
    format !== 1 || metaLen < 2 || metaLen > MAX_TTD2_META_BYTES ||
    metaBytes.length !== metaLen || rawLen === 0 || rawLen > MAX_TTD2_RAW_BYTES ||
    TTD2_HEADER_LEN + metaLen + LZ4_FRAME_MAGIC.length > fileSize
  ) {
    return { ok: false, error: "invalid TTD2 archive header bounds" };
  }
  if (!bodyMagic.equals(LZ4_FRAME_MAGIC)) {
    return { ok: false, error: "TTD2 compressed body missing LZ4 frame magic" };
  }
  let metaText: string;
  let parsed: unknown;
  try {
    metaText = new TextDecoder("utf-8", { fatal: true }).decode(metaBytes);
    parsed = JSON.parse(metaText);
  } catch {
    return { ok: false, error: "invalid TTD2 embedded metadata JSON" };
  }
  if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
    return { ok: false, error: "TTD2 metadata must be a JSON object" };
  }
  if (hasDuplicateTopLevelKeys(metaText)) {
    return { ok: false, error: "TTD2 metadata contains duplicate top-level keys" };
  }
  const meta = parsed as Record<string, unknown>;
  const numTokens = readTopLevelNumericTokens(metaText);
  const isStrictInt = (k: string): boolean => STRICT_INT_TOKEN_RE.test(numTokens.get(k) ?? "");
  if (
    typeof meta["schema_version"] !== "number" || !Number.isInteger(meta["schema_version"]) ||
    meta["schema_version"] !== 1 || !isStrictInt("schema_version") ||
    typeof meta["season"] !== "number" || !Number.isInteger(meta["season"]) ||
    meta["season"] < 0 || meta["season"] > 0xffff_ffff || !isStrictInt("season") ||
    typeof meta["seed"] !== "string" || typeof meta["label"] !== "string"
  ) {
    return { ok: false, error: "TTD2 metadata missing or invalid required fields" };
  }
  if (
    meta["year"] !== undefined &&
    (typeof meta["year"] !== "number" || !Number.isInteger(meta["year"]) ||
      meta["year"] < I32_MIN || meta["year"] > I32_MAX || !isStrictInt("year"))
  ) {
    return { ok: false, error: "TTD2 metadata year must be a signed 32-bit integer" };
  }
  return { ok: true, meta, metaLen };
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

/** All on-disk twins matching exact case-sensitive `slotId` stem and case-insensitive `.ttd2` extension (`RC16-6-04`). */
export function findSlotFiles(savesDir: string, slotId: string): string[] {
  const exact = `${slotId}.ttd2`;
  const extLen = ".ttd2".length;
  const found: string[] = [];
  try {
    for (const entry of fs.readdirSync(savesDir, { withFileTypes: true })) {
      if (
        entry.isFile() &&
        entry.name.length > extLen &&
        entry.name.slice(-extLen).toLowerCase() === ".ttd2" &&
        entry.name.slice(0, -extLen) === slotId
      ) {
        found.push(entry.name);
      }
    }
  } catch {
    // Missing/unreadable saves dir: no twins.
  }
  found.sort((a, b) => Number(b === exact) - Number(a === exact) || a.localeCompare(b));
  return found.map((name) => path.join(savesDir, name));
}

/** Resolves the existing case-variant file for a slot (or the canonical lowercase `.ttd2` path). */
export function resolveSlotFilePath(savesDir: string, slotId: string): string {
  return findSlotFiles(savesDir, slotId)[0] ?? path.join(savesDir, `${slotId}.ttd2`);
}

async function isExistingTargetValidForBackup(targetPath: string): Promise<boolean> {
  try {
    const stat = await fs.promises.lstat(targetPath);
    if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) {
      return false;
    }
    const existing = await fs.promises.readFile(targetPath);
    return validateTtd2ArchiveBuffer(existing).ok;
  } catch (err: unknown) {
    if (errCode(err) === "ENOENT") {
      return false;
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
        if (await isExistingTargetValidForBackup(targetPath)) {
          tmpSeq += 1;
          const bakTmp = `${bakPath}.tmp.${process.pid}.${tmpSeq}`;
          try {
            await writeSyncedFile(bakTmp, await fs.promises.readFile(targetPath));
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

function readTtd2EmbeddedMeta(
  ttd2Path: string,
  slotId: string,
): DesktopSaveSlotMeta | null {
  let fd: number | null = null;
  try {
    const stat = fs.lstatSync(ttd2Path);
    if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) {
      return null;
    }
    fd = fs.openSync(ttd2Path, "r");
    const header = Buffer.alloc(TTD2_HEADER_LEN);
    if (fs.readSync(fd, header, 0, TTD2_HEADER_LEN, 0) !== TTD2_HEADER_LEN) {
      return null;
    }
    const metaLen = header.readUInt32LE(6);
    if (
      metaLen < 2 ||
      metaLen > MAX_TTD2_META_BYTES ||
      TTD2_HEADER_LEN + metaLen + LZ4_FRAME_MAGIC.length > stat.size
    ) {
      return null;
    }
    const metaBuf = Buffer.alloc(metaLen);
    if (fs.readSync(fd, metaBuf, 0, metaLen, TTD2_HEADER_LEN) !== metaLen) {
      return null;
    }
    const bodyMagic = Buffer.alloc(LZ4_FRAME_MAGIC.length);
    if (
      fs.readSync(fd, bodyMagic, 0, LZ4_FRAME_MAGIC.length, TTD2_HEADER_LEN + metaLen) !==
      LZ4_FRAME_MAGIC.length
    ) {
      return null;
    }
    const checked = validateTtd2HeaderAndMeta(header, metaBuf, bodyMagic, stat.size);
    if (!checked.ok) {
      return null;
    }
    const rec = checked.meta;
    const label = rec["label"] as string;
    let year = 0;
    if (typeof rec["year"] === "number") {
      year = rec["year"];
    } else {
      const m = YEAR_LABEL_RE.exec(label);
      if (m !== null && m[1] !== undefined) {
        const parsedYear = Number.parseInt(m[1], 10);
        if (Number.isInteger(parsedYear) && parsedYear >= I32_MIN && parsedYear <= I32_MAX) {
          year = parsedYear;
        }
      }
    }
    return {
      slot_id: slotId,
      label,
      year,
      season: rec["season"] as number,
      seed: rec["seed"] as string,
      byte_len: stat.size,
      schema_version: rec["schema_version"] as number,
      is_autosave: isReservedAutosaveSlotId(slotId),
    };
  } catch {
    return null;
  } finally {
    if (fd !== null) {
      try {
        fs.closeSync(fd);
      } catch {
        // Best-effort close.
      }
    }
  }
}

/** Lists valid `.ttd2` saves (including `autosave*.ttd2`) from embedded headers only (no sidecar). */
export function listSaveSlots(savesDir: string): DesktopSaveSlotMeta[] {
  let entries: fs.Dirent[];
  try {
    if (!fs.existsSync(savesDir)) {
      return [];
    }
    entries = fs.readdirSync(savesDir, { withFileTypes: true });
  } catch {
    return [];
  }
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
    if (meta === null && isPrimary) {
      // RC16-6-07: fall back to `.ttd2.bak` when primary archive header/metadata is corrupt.
      meta = readTtd2EmbeddedMeta(`${fullPath}.bak`, slotId);
      usedBak = true;
    }
    if (meta === null) continue;
    const metaPath = usedBak && isPrimary ? `${fullPath}.bak` : fullPath;
    let mtimeMs = 0;
    try {
      mtimeMs = fs.statSync(metaPath).mtimeMs;
    } catch {
      // Raced with a delete: treat as oldest.
    }
    // RC15-6-10/RC17-6-02: exact .ttd2 (3) > variant .ttd2 (2) > exact .ttd2.bak (1) > variant .ttd2.bak (0).
    const rank = (usedBak ? 0 : 2) + (entry.name === `${slotId}${ext}` ? 1 : 0);
    const prev = best.get(slotId);
    if (prev === undefined || rank > prev.rank || (rank === prev.rank && mtimeMs > prev.mtimeMs)) {
      best.set(slotId, { meta, rank, mtimeMs });
    }
  }
  const out = Array.from(best.values(), (b) => b.meta);
  out.sort((a, b) => a.slot_id.localeCompare(b.slot_id, undefined, { numeric: true }));
  return out;
}

/** Reads a validated save slot's raw `.ttd2` archive as standard base64, or `null` if absent/invalid. */
export function readSaveSlot(savesDir: string, slotId: unknown): string | null {
  if (!isValidSlotId(slotId)) {
    return null;
  }
  const primaries = findSlotFiles(savesDir, slotId);
  const candidates = primaries.length > 0
    ? [...primaries, ...primaries.map((p) => `${p}.bak`)]
    : [path.join(savesDir, `${slotId}.ttd2.bak`)];
  for (const candidate of candidates) {
    try {
      const stat = fs.lstatSync(candidate);
      if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) continue;
      const raw = fs.readFileSync(candidate);
      if (validateTtd2ArchiveBuffer(raw).ok) return raw.toString("base64");
    } catch {
      // Try next candidate / `.bak` fallback.
    }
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
  if (isReservedAutosaveSlotId(slotId)) {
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
      for (const twin of findSlotFiles(savesDir, slotId)) {
        if (twin !== targetPath) {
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
      for (const file of new Set([targetPath, ...findSlotFiles(savesDir, slotId)])) {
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
