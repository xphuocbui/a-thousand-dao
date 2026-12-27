"use strict";

/**
 * Atomic file writes (`tmp -> fsync -> .bak -> rename` with per-target monotonic
 * generation guards, non-blocking `setTimeout` Windows `EPERM`/`EBUSY`/`EACCES` retries,
 * shutdown drain, and temp cleanup), `TTD2` validation, and crash-recovery helpers.
 */

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");
const { encoder, safeParseJson } = require("./sim-protocol.js");

const RETRY_DELAYS_MS = [15, 45, 100];
const AUTOSAVE_RING_SLOTS = 3;
const AUTOSAVE_RING_FILE = ".autosave-ring";
const TTD2_HEADER_LEN = 46;
const MAX_TTD2_META_BYTES = 4 * 1024 * 1024;
const MAX_TTD2_RAW_BYTES = 256 * 1024 * 1024;
const MAX_TTD2_FILE_BYTES = 64 * 1024 * 1024;
const LZ4_FRAME_MAGIC = Buffer.from([0x04, 0x22, 0x4d, 0x18]);
let tmpSeq = 0;

/** @type {Map<string, number>} */
const latestGenByTarget = new Map();
/** @type {Map<string, { gen: number, tmp: string, timer: ReturnType<typeof setTimeout> | null, promise: Promise<{ ok: boolean, superseded?: boolean, timedOut?: boolean, error?: unknown }>, resolve: (res: { ok: boolean, superseded?: boolean, timedOut?: boolean, error?: unknown }) => void }>} */
const pendingByTarget = new Map();
/** @type {Map<string, number>} */
const autosaveRingIndexByDir = new Map();

function writeTempFileSynced(tmp, raw) {
  const buf = Buffer.isBuffer(raw) ? raw : Buffer.from(raw);
  const fd = fs.openSync(tmp, "w");
  try {
    let offset = 0;
    while (offset < buf.length) {
      offset += fs.writeSync(fd, buf, offset, buf.length - offset);
    }
    fs.fsyncSync(fd);
  } finally {
    fs.closeSync(fd);
  }
}

function isRetryableRenameError(err) {
  const code = err && typeof err === "object" && "code" in err ? String(err.code || "") : "";
  return code === "EPERM" || code === "EBUSY" || code === "EACCES";
}

function isExistingTargetValidForBackup(targetPath) {
  try {
    const stat = fs.lstatSync(targetPath);
    if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) {
      return false;
    }
    return isValidTtd2Buffer(fs.readFileSync(targetPath));
  } catch (err) {
    const code = err && typeof err === "object" && "code" in err ? String(err.code || "") : "";
    if (code === "ENOENT") {
      return false;
    }
    throw err;
  }
}

function backupAndRename(tmp, targetPath) {
  if (isExistingTargetValidForBackup(targetPath)) {
    // RC15-6-25: refresh `.bak` atomically (temp + fsync + rename) so power loss never leaves a torn backup.
    tmpSeq += 1;
    const bakPath = `${targetPath}.bak`;
    const bakTmp = `${bakPath}.${process.pid}.${tmpSeq}.tmp`;
    try {
      writeTempFileSynced(bakTmp, fs.readFileSync(targetPath));
      fs.renameSync(bakTmp, bakPath);
    } catch (bakErr) {
      cleanupTempQuietly(bakTmp);
      const code =
        bakErr && typeof bakErr === "object" && "code" in bakErr ? String(bakErr.code || "") : "";
      if (code !== "ENOENT") {
        throw bakErr;
      }
    }
  }
  fs.renameSync(tmp, targetPath);
}

function cleanupTempQuietly(tmp) {
  try {
    fs.rmSync(tmp, { force: true });
  } catch {
    // Best-effort cleanup of failed temporary file.
  }
}

function normalizeCallbacks(callbacksOrOnSaved) {
  if (typeof callbacksOrOnSaved === "function") {
    return { onSaved: callbacksOrOnSaved, onFailed: null };
  }
  if (callbacksOrOnSaved && typeof callbacksOrOnSaved === "object") {
    return {
      onSaved:
        typeof callbacksOrOnSaved.onSaved === "function" ? callbacksOrOnSaved.onSaved : null,
      onFailed:
        typeof callbacksOrOnSaved.onFailed === "function" ? callbacksOrOnSaved.onFailed : null,
    };
  }
  return { onSaved: null, onFailed: null };
}

function supersedePendingTarget(targetPath) {
  const prev = pendingByTarget.get(targetPath);
  if (prev === undefined) {
    return;
  }
  pendingByTarget.delete(targetPath);
  if (prev.timer !== null) {
    clearTimeout(prev.timer);
    prev.timer = null;
  }
  cleanupTempQuietly(prev.tmp);
  prev.resolve({ ok: false, superseded: true });
}

function scheduleRenameRetry(entry, targetPath, attempt, callbacks) {
  entry.timer = setTimeout(() => {
    entry.timer = null;
    if (latestGenByTarget.get(targetPath) !== entry.gen) {
      if (pendingByTarget.get(targetPath) === entry) {
        pendingByTarget.delete(targetPath);
      }
      cleanupTempQuietly(entry.tmp);
      entry.resolve({ ok: false, superseded: true });
      return;
    }
    try {
      backupAndRename(entry.tmp, targetPath);
      if (pendingByTarget.get(targetPath) === entry) {
        pendingByTarget.delete(targetPath);
      }
      if (callbacks.onSaved !== null) {
        callbacks.onSaved(targetPath);
      }
      entry.resolve({ ok: true });
    } catch (err) {
      if (attempt + 1 < RETRY_DELAYS_MS.length && isRetryableRenameError(err)) {
        scheduleRenameRetry(entry, targetPath, attempt + 1, callbacks);
        return;
      }
      if (pendingByTarget.get(targetPath) === entry) {
        pendingByTarget.delete(targetPath);
      }
      cleanupTempQuietly(entry.tmp);
      if (callbacks.onFailed !== null) {
        callbacks.onFailed(targetPath, err);
      }
      entry.resolve({ ok: false, error: err });
      console.warn(
        "[sim-process] deferred atomic rename failed:",
        err instanceof Error ? err.message : String(err),
      );
    }
  }, RETRY_DELAYS_MS[attempt]);
}

function writeAtomicFile(targetPath, raw, callbacksOrOnSaved) {
  const callbacks = normalizeCallbacks(callbacksOrOnSaved);
  fs.mkdirSync(path.dirname(targetPath), { recursive: true });
  const gen = (latestGenByTarget.get(targetPath) ?? 0) + 1;
  latestGenByTarget.set(targetPath, gen);
  supersedePendingTarget(targetPath);
  tmpSeq += 1;
  const tmp = `${targetPath}.${process.pid}.${Date.now()}.${tmpSeq}.tmp`;
  try {
    writeTempFileSynced(tmp, raw);
  } catch (err) {
    cleanupTempQuietly(tmp);
    if (callbacks.onFailed !== null) {
      callbacks.onFailed(targetPath, err);
    }
    throw err;
  }
  try {
    backupAndRename(tmp, targetPath);
    if (callbacks.onSaved !== null) {
      callbacks.onSaved(targetPath);
    }
  } catch (err) {
    if (isRetryableRenameError(err)) {
      let resolveEntry = () => {};
      const promise = new Promise((resolve) => {
        resolveEntry = resolve;
      });
      const entry = { gen, tmp, timer: null, promise, resolve: resolveEntry };
      pendingByTarget.set(targetPath, entry);
      scheduleRenameRetry(entry, targetPath, 0, callbacks);
      return;
    }
    cleanupTempQuietly(tmp);
    if (callbacks.onFailed !== null) {
      callbacks.onFailed(targetPath, err);
    }
    throw err;
  }
}

async function flushPendingAtomicWrites(maxWaitMs = 1000) {
  const deadline = Date.now() + Math.max(0, maxWaitMs);
  while (pendingByTarget.size > 0) {
    const remaining = deadline - Date.now();
    if (remaining <= 0) {
      break;
    }
    const batch = Array.from(pendingByTarget.values()).map((entry) => entry.promise);
    let timeoutId = null;
    const timeoutPromise = new Promise((resolve) => {
      timeoutId = setTimeout(resolve, remaining);
    });
    await Promise.race([Promise.all(batch), timeoutPromise]);
    if (timeoutId !== null) {
      clearTimeout(timeoutId);
    }
  }
  if (pendingByTarget.size > 0) {
    for (const [targetPath, entry] of Array.from(pendingByTarget.entries())) {
      pendingByTarget.delete(targetPath);
      if (entry.timer !== null) {
        clearTimeout(entry.timer);
        entry.timer = null;
      }
      cleanupTempQuietly(entry.tmp);
      entry.resolve({ ok: false, timedOut: true });
    }
    return false;
  }
  return true;
}

/** Removes any orphan `.tmp` files left behind in `dir` after an unclean exit or drain timeout. */
function cleanupStaleTempFiles(dir) {
  try {
    if (!dir || !fs.existsSync(dir)) return;
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (entry.isFile() && entry.name.toLowerCase().endsWith(".tmp")) {
        cleanupTempQuietly(path.join(dir, entry.name));
      }
    }
  } catch {
    // Best-effort startup sweep.
  }
}

function readAutosaveRingLastSlot(savesDir) {
  const key = path.resolve(savesDir);
  if (autosaveRingIndexByDir.has(key)) {
    return autosaveRingIndexByDir.get(key);
  }
  try {
    const raw = fs.readFileSync(path.join(savesDir, AUTOSAVE_RING_FILE), "utf8").trim();
    const n = Number.parseInt(raw, 10);
    if (Number.isInteger(n) && n >= 1 && n <= AUTOSAVE_RING_SLOTS) {
      autosaveRingIndexByDir.set(key, n);
      return n;
    }
  } catch {
    // Ring file absent or unreadable; infer from existing autosave_1..3 mtimes below.
  }
  let newestSlot = 0;
  let newestMtime = -1;
  for (let i = 1; i <= AUTOSAVE_RING_SLOTS; i += 1) {
    const p = path.join(savesDir, `autosave_${i}.ttd2`);
    try {
      const st = fs.lstatSync(p);
      if (st.isFile() && st.mtimeMs > newestMtime) {
        newestMtime = st.mtimeMs;
        newestSlot = i;
      }
    } catch {
      // Slot absent.
    }
  }
  autosaveRingIndexByDir.set(key, newestSlot);
  return newestSlot;
}

/** Advances and returns the next rotating autosave path (`autosave_1.ttd2`..`autosave_3.ttd2`). */
function pickNextAutosavePath(savesDir) {
  const key = path.resolve(savesDir);
  const last = readAutosaveRingLastSlot(savesDir);
  const next = (last % AUTOSAVE_RING_SLOTS) + 1;
  autosaveRingIndexByDir.set(key, next);
  try {
    fs.mkdirSync(savesDir, { recursive: true });
    // RC15-6-25: atomic ring-pointer update (temp + fsync + rename).
    const ringPath = path.join(savesDir, AUTOSAVE_RING_FILE);
    tmpSeq += 1;
    const ringTmp = `${ringPath}.${process.pid}.${tmpSeq}.tmp`;
    try {
      writeTempFileSynced(ringTmp, `${next}\n`);
      fs.renameSync(ringTmp, ringPath);
    } catch (ringErr) {
      cleanupTempQuietly(ringTmp);
      throw ringErr;
    }
  } catch {
    // Best-effort persistence of ring pointer; in-memory pointer remains valid.
  }
  return path.join(savesDir, `autosave_${next}.ttd2`);
}

function isPoisonedFault(value) {
  return (
    value !== null &&
    typeof value === "object" &&
    value.kind === "sim_fault" &&
    (value.poisoned === true ||
      (typeof value.reason === "string" && value.reason.includes("poisoned")))
  );
}

function isValidTtd2Buffer(raw) {
  if (
    !Buffer.isBuffer(raw) ||
    raw.length <= TTD2_HEADER_LEN ||
    raw.length > MAX_TTD2_FILE_BYTES ||
    raw.subarray(0, 4).toString("ascii") !== "TTD2"
  ) {
    return false;
  }
  const format = raw.readUInt16LE(4);
  const metaLen = raw.readUInt32LE(6);
  const rawLen = raw.readUInt32LE(10);
  if (
    format !== 1 ||
    metaLen < 2 ||
    metaLen > MAX_TTD2_META_BYTES ||
    rawLen === 0 ||
    rawLen > MAX_TTD2_RAW_BYTES ||
    TTD2_HEADER_LEN + metaLen + LZ4_FRAME_MAGIC.length > raw.length
  ) {
    return false;
  }
  const bodyStart = TTD2_HEADER_LEN + metaLen;
  if (!raw.subarray(bodyStart, bodyStart + LZ4_FRAME_MAGIC.length).equals(LZ4_FRAME_MAGIC)) {
    return false;
  }
  const digest = crypto.createHash("sha256").update(raw.subarray(bodyStart)).digest();
  return digest.equals(raw.subarray(14, 46));
}

function saveRecoverySnapshot({
  sim,
  recoveryTtd2Path,
  savesDir,
  alsoWriteAutosave,
  skipRecovery = false,
  onPoisoned,
  onSaved,
  onFailed,
  onAutosaveSaved,
  onAutosaveFailed,
}) {
  const wantRecovery = !skipRecovery && Boolean(recoveryTtd2Path);
  const wantAutosave = Boolean(alsoWriteAutosave && savesDir);
  if (sim === null || (!wantRecovery && !wantAutosave)) {
    return false;
  }
  let raw;
  try {
    const req = encoder.encode(
      JSON.stringify({ kind: "command", command: { kind: "save_snapshot" }, locale: "en" }),
    );
    const { value } = safeParseJson(sim.post(req));
    if (isPoisonedFault(value)) {
      onPoisoned(value);
      return false;
    }
    if (!value || value.kind !== "save_snapshot" || typeof value.ttd2_base64 !== "string") {
      return false;
    }
    raw = Buffer.from(value.ttd2_base64, "base64");
    if (!isValidTtd2Buffer(raw)) {
      return false;
    }
  } catch (err) {
    console.warn(
      "[sim-process] crash-recovery snapshot serialization failed:",
      err instanceof Error ? err.message : String(err),
    );
    return false;
  }
  let wroteAny = false;
  if (wantRecovery) {
    try {
      writeAtomicFile(recoveryTtd2Path, raw, { onSaved, onFailed });
      wroteAny = true;
    } catch (err) {
      console.warn(
        "[sim-process] crash-recovery write failed:",
        err instanceof Error ? err.message : String(err),
      );
    }
  }
  if (wantAutosave) {
    try {
      const targetAutosave = pickNextAutosavePath(savesDir);
      writeAtomicFile(targetAutosave, raw, {
        onSaved: onAutosaveSaved,
        onFailed: onAutosaveFailed,
      });
      wroteAny = true;
    } catch (err) {
      console.warn(
        "[sim-process] rotating autosave write failed:",
        err instanceof Error ? err.message : String(err),
      );
      if (typeof onAutosaveFailed === "function") {
        onAutosaveFailed(savesDir, err);
      }
    }
  }
  return wroteAny;
}

/**
 * Inspects `crash-recovery.ttd2` (and `.bak`) on cold launch (`RC16-6-02`).
 * When a valid snapshot exists, promotes it atomically into the next rotating
 * `autosave_N.ttd2` (unless byte-identical to the newest valid autosave) and
 * preserves the recovery file so the initial `SimHost` can also restore it.
 */
function inspectAndPromoteCrashRecovery(recoveryPath, savesDir) {
  let sawAnyFile = false;
  let validRaw = null;
  let sourcePath = null;
  for (const candidate of [recoveryPath, `${recoveryPath}.bak`]) {
    if (!candidate) continue;
    try {
      const st = fs.lstatSync(candidate);
      if (!st.isFile()) continue;
      sawAnyFile = true;
      if (st.size <= TTD2_HEADER_LEN || st.size > MAX_TTD2_FILE_BYTES) continue;
      const raw = fs.readFileSync(candidate);
      if (isValidTtd2Buffer(raw)) {
        validRaw = raw;
        sourcePath = candidate;
        break;
      }
    } catch {
      // Missing or unreadable candidate.
    }
  }
  if (validRaw === null || sourcePath === null) {
    return { hasRecovery: false, sawCorruptFiles: sawAnyFile, sourcePath: null, promotedPath: null };
  }
  let promotedPath = null;
  if (savesDir) {
    try {
      const lastSlot = readAutosaveRingLastSlot(savesDir);
      let identical = false;
      if (lastSlot >= 1 && lastSlot <= AUTOSAVE_RING_SLOTS) {
        const latestAuto = path.join(savesDir, `autosave_${lastSlot}.ttd2`);
        try {
          const existing = fs.readFileSync(latestAuto);
          identical = existing.equals(validRaw);
        } catch {
          identical = false;
        }
      }
      if (!identical) {
        const target = pickNextAutosavePath(savesDir);
        writeAtomicFile(target, validRaw);
        promotedPath = target;
      }
    } catch (err) {
      console.warn(
        "[sim-process] failed to promote crash-recovery snapshot:",
        err instanceof Error ? err.message : String(err),
      );
    }
  }
  return { hasRecovery: true, sawCorruptFiles: false, sourcePath, promotedPath };
}

module.exports = {
  AUTOSAVE_RING_SLOTS,
  writeAtomicFile,
  flushPendingAtomicWrites,
  cleanupStaleTempFiles,
  pickNextAutosavePath,
  isPoisonedFault,
  isValidTtd2Buffer,
  saveRecoverySnapshot,
  inspectAndPromoteCrashRecovery,
};
