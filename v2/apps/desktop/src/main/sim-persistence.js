"use strict";

/**
 * Atomic file writes (`tmp -> fsync -> .bak -> rename` with per-target monotonic
 * generation guards, non-blocking `setTimeout` Windows `EPERM`/`EBUSY`/`EACCES` retries,
 * shutdown drain, and temp cleanup), `TTD2` validation, and crash-recovery helpers.
 */

const fs = require("node:fs");
const path = require("node:path");
const { encoder, safeParseJson } = require("./sim-protocol.js");
const {
  TTD2_HEADER_LEN,
  MAX_TTD2_FILE_BYTES,
  isPoisonedFault,
  validateTtd2MetaJson,
  isValidTtd2Buffer,
  normalizeTargetKey,
  createCancelableSleep,
  writeTempFile,
  writeTempFileAsync,
  readValidExistingTargetForBackup,
  readValidExistingTargetForBackupAsync,
} = require("./sim-ttd2-meta.js");

const RETRY_DELAYS_MS = [15, 45, 100];
const AUTOSAVE_RING_SLOTS = 3;
const AUTOSAVE_RING_FILE = ".autosave-ring";
const LEGACY_BAK_TMP_RE = /\.tmp\.\d+\.\d+$/;
let tmpSeq = 0;

/** @type {Map<string, number>} */
const latestGenByTarget = new Map();
/** @type {Map<string, { gen: number, tmp: string, timer: ReturnType<typeof setTimeout> | null, promise: Promise<{ ok: boolean, superseded?: boolean, timedOut?: boolean, error?: unknown }>, resolve: (res: { ok: boolean, superseded?: boolean, timedOut?: boolean, error?: unknown }) => void }>} */
const pendingByTarget = new Map();
/** @type {Map<string, Promise<void>>} */
const asyncQueueByTarget = new Map();
/** @type {Map<string, { gen: number, cancelSleep: () => void }>} */
const activeAsyncByTarget = new Map();
/** @type {Set<Promise<unknown>>} */
const inFlightAsyncWrites = new Set();
/** @type {Map<string, number>} */
const autosaveRingIndexByDir = new Map();

function isRetryableRenameError(err) {
  const code = err && typeof err === "object" && "code" in err ? String(err.code || "") : "";
  return code === "EPERM" || code === "EBUSY" || code === "EACCES";
}

function backupAndRename(tmp, targetPath) {
  const existing = readValidExistingTargetForBackup(targetPath);
  if (existing !== null) {
    // RC15-6-25 + RC-W1A-04: write the already-validated `existing` buffer to a fresh independent inode
    // (`sync: false`) and atomically rename to `.bak` (zero extra fsyncSync, zero shared-inode aliasing).
    tmpSeq += 1;
    const bakPath = `${targetPath}.bak`;
    const bakTmp = `${bakPath}.${process.pid}.${tmpSeq}.tmp`;
    try {
      writeTempFile(bakTmp, existing, false);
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

async function backupAndRenameAsync(tmp, targetPath) {
  const existing = await readValidExistingTargetForBackupAsync(targetPath);
  if (existing !== null) {
    tmpSeq += 1;
    const bakPath = `${targetPath}.bak`;
    const bakTmp = `${bakPath}.${process.pid}.${tmpSeq}.tmp`;
    try {
      await writeTempFileAsync(bakTmp, existing, false);
      await fs.promises.rename(bakTmp, bakPath);
    } catch (bakErr) {
      await fs.promises.rm(bakTmp, { force: true }).catch(() => undefined);
      const code =
        bakErr && typeof bakErr === "object" && "code" in bakErr ? String(bakErr.code || "") : "";
      if (code !== "ENOENT") {
        throw bakErr;
      }
    }
  }
  await fs.promises.rename(tmp, targetPath);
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

function supersedePendingTarget(targetKey) {
  const activeAsync = activeAsyncByTarget.get(targetKey);
  if (activeAsync !== undefined) {
    activeAsync.cancelSleep();
  }
  const prev = pendingByTarget.get(targetKey);
  if (prev === undefined) {
    return;
  }
  pendingByTarget.delete(targetKey);
  if (prev.timer !== null) {
    clearTimeout(prev.timer);
    prev.timer = null;
  }
  cleanupTempQuietly(prev.tmp);
  prev.resolve({ ok: false, superseded: true });
}

function scheduleRenameRetry(entry, targetKey, targetPath, attempt, callbacks) {
  entry.timer = setTimeout(() => {
    entry.timer = null;
    if (latestGenByTarget.get(targetKey) !== entry.gen) {
      if (pendingByTarget.get(targetKey) === entry) {
        pendingByTarget.delete(targetKey);
      }
      cleanupTempQuietly(entry.tmp);
      entry.resolve({ ok: false, superseded: true });
      return;
    }
    try {
      backupAndRename(entry.tmp, targetPath);
      if (pendingByTarget.get(targetKey) === entry) {
        pendingByTarget.delete(targetKey);
      }
      if (callbacks.onSaved !== null) {
        callbacks.onSaved(targetPath);
      }
      entry.resolve({ ok: true });
    } catch (err) {
      if (attempt + 1 < RETRY_DELAYS_MS.length && isRetryableRenameError(err)) {
        scheduleRenameRetry(entry, targetKey, targetPath, attempt + 1, callbacks);
        return;
      }
      if (pendingByTarget.get(targetKey) === entry) {
        pendingByTarget.delete(targetKey);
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

function writeAtomicFile(targetPath, raw, callbacksOrOnSaved, options) {
  const callbacks = normalizeCallbacks(callbacksOrOnSaved);
  const sync = !(options && options.sync === false);
  const targetKey = normalizeTargetKey(targetPath);
  fs.mkdirSync(path.dirname(targetPath), { recursive: true });
  const gen = (latestGenByTarget.get(targetKey) ?? 0) + 1;
  latestGenByTarget.set(targetKey, gen);
  supersedePendingTarget(targetKey);
  tmpSeq += 1;
  const tmp = `${targetPath}.${process.pid}.${Date.now()}.${tmpSeq}.tmp`;
  try {
    writeTempFile(tmp, raw, sync);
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
      pendingByTarget.set(targetKey, entry);
      scheduleRenameRetry(entry, targetKey, targetPath, 0, callbacks);
      return;
    }
    cleanupTempQuietly(tmp);
    if (callbacks.onFailed !== null) {
      callbacks.onFailed(targetPath, err);
    }
    throw err;
  }
}

/**
 * Serialized, key-normalized non-blocking async atomic write (`fs.promises`) tracked in
 * `inFlightAsyncWrites` so `flushPendingAtomicWrites()` drains every writer cleanly (`RC-W1A-04`).
 */
function writeAtomicFileAsync(targetPath, raw, callbacksOrOnSaved, options) {
  const callbacks = normalizeCallbacks(callbacksOrOnSaved);
  const sync = !(options && options.sync === false);
  const buf = Buffer.from(raw);
  const targetKey = normalizeTargetKey(targetPath);
  const gen = (latestGenByTarget.get(targetKey) ?? 0) + 1;
  latestGenByTarget.set(targetKey, gen);
  supersedePendingTarget(targetKey);

  const prevChain = asyncQueueByTarget.get(targetKey) ?? Promise.resolve();
  const run = prevChain
    .catch(() => undefined)
    .then(async () => {
      if (latestGenByTarget.get(targetKey) !== gen) return { ok: false, superseded: true };
      tmpSeq += 1;
      const tmp = `${targetPath}.${process.pid}.${Date.now()}.${tmpSeq}.tmp`;
      let activeSleep = null;
      const tracker = { gen, cancelSleep: () => { if (activeSleep !== null) activeSleep.cancel(); } };
      activeAsyncByTarget.set(targetKey, tracker);
      try {
        await fs.promises.mkdir(path.dirname(targetPath), { recursive: true });
        if (latestGenByTarget.get(targetKey) !== gen) return { ok: false, superseded: true };
        await writeTempFileAsync(tmp, buf, sync);
        let lastErr = null;
        for (let attempt = 0; attempt <= RETRY_DELAYS_MS.length; attempt += 1) {
          if (latestGenByTarget.get(targetKey) !== gen) {
            await fs.promises.rm(tmp, { force: true }).catch(() => undefined);
            return { ok: false, superseded: true };
          }
          try {
            await backupAndRenameAsync(tmp, targetPath);
            if (callbacks.onSaved !== null) callbacks.onSaved(targetPath);
            return { ok: true };
          } catch (err) {
            lastErr = err;
            if (latestGenByTarget.get(targetKey) !== gen) {
              await fs.promises.rm(tmp, { force: true }).catch(() => undefined);
              return { ok: false, superseded: true };
            }
            if (attempt < RETRY_DELAYS_MS.length && isRetryableRenameError(err)) {
              activeSleep = createCancelableSleep(RETRY_DELAYS_MS[attempt]);
              await activeSleep.promise;
              activeSleep = null;
              continue;
            }
            throw err;
          }
        }
        throw lastErr;
      } catch (err) {
        await fs.promises.rm(tmp, { force: true }).catch(() => undefined);
        if (latestGenByTarget.get(targetKey) !== gen) return { ok: false, superseded: true };
        if (callbacks.onFailed !== null) callbacks.onFailed(targetPath, err);
        return { ok: false, error: err };
      } finally {
        if (activeSleep !== null) {
          activeSleep.cancel();
          activeSleep = null;
        }
        if (activeAsyncByTarget.get(targetKey) === tracker) {
          activeAsyncByTarget.delete(targetKey);
        }
      }
    });

  const tail = run.then(() => undefined, () => undefined);
  asyncQueueByTarget.set(targetKey, tail);
  inFlightAsyncWrites.add(tail);
  void tail.finally(() => {
    inFlightAsyncWrites.delete(tail);
    if (asyncQueueByTarget.get(targetKey) === tail) {
      asyncQueueByTarget.delete(targetKey);
    }
  });
  return run;
}

async function flushPendingAtomicWrites(maxWaitMs = 1000) {
  const deadline = Date.now() + Math.max(0, maxWaitMs);
  while (pendingByTarget.size > 0 || inFlightAsyncWrites.size > 0) {
    const remaining = deadline - Date.now();
    if (remaining <= 0) {
      break;
    }
    const batch = [
      ...Array.from(pendingByTarget.values(), (entry) => entry.promise),
      ...Array.from(inFlightAsyncWrites),
    ];
    let timeoutId = null;
    const timeoutPromise = new Promise((resolve) => {
      timeoutId = setTimeout(resolve, remaining);
    });
    await Promise.race([Promise.allSettled(batch), timeoutPromise]);
    if (timeoutId !== null) {
      clearTimeout(timeoutId);
    }
  }
  if (pendingByTarget.size > 0 || inFlightAsyncWrites.size > 0) {
    for (const [targetKey, entry] of Array.from(pendingByTarget.entries())) {
      pendingByTarget.delete(targetKey);
      if (entry.timer !== null) {
        clearTimeout(entry.timer);
        entry.timer = null;
      }
      cleanupTempQuietly(entry.tmp);
      entry.resolve({ ok: false, timedOut: true });
    }
    for (const tracker of Array.from(activeAsyncByTarget.values())) {
      tracker.cancelSleep();
    }
    return false;
  }
  return true;
}

/** Removes any orphan `.tmp` (and legacy `.tmp.<pid>.<seq>`) files left behind in `dir`. */
function cleanupStaleTempFiles(dir) {
  try {
    if (!dir || !fs.existsSync(dir)) return;
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const lower = entry.name.toLowerCase();
      if (entry.isFile() && (lower.endsWith(".tmp") || LEGACY_BAK_TMP_RE.test(lower))) {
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
    // T-134: `.autosave-ring` is an advisory hint (cold launch falls back to mtime inference);
    // atomic rename without fsyncSync avoids a blocking disk flush on every periodic autosave.
    const ringPath = path.join(savesDir, AUTOSAVE_RING_FILE);
    tmpSeq += 1;
    const ringTmp = `${ringPath}.${process.pid}.${tmpSeq}.tmp`;
    try {
      writeTempFile(ringTmp, `${next}\n`, false);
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
      // T-134: when a durable autosave is written in the same tick, skip redundant fsyncSync
      // on the ephemeral crash-recovery mirror (1x fsyncSync instead of 5x per 4 seasons).
      writeAtomicFile(recoveryTtd2Path, raw, { onSaved, onFailed }, { sync: !wantAutosave });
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
  writeAtomicFileAsync,
  flushPendingAtomicWrites,
  cleanupStaleTempFiles,
  pickNextAutosavePath,
  isPoisonedFault,
  validateTtd2MetaJson,
  isValidTtd2Buffer,
  saveRecoverySnapshot,
  inspectAndPromoteCrashRecovery,
};
