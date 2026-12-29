"use strict";

/**
 * Strict embedded TTD2 metadata JSON validator shared by `sim-persistence.js` (`T-134` / `RC-083`).
 * Rejects invalid UTF-8, non-object JSON, duplicate top-level keys (including `\uXXXX` escapes),
 * float/scientific integer tokens (`1.0`, `1e2`), and out-of-range header fields.
 */

const crypto = require("node:crypto");
const fs = require("node:fs");
const path = require("node:path");

const TTD2_HEADER_LEN = 46;
const MAX_TTD2_META_BYTES = 4 * 1024 * 1024;
const MAX_TTD2_RAW_BYTES = 256 * 1024 * 1024;
const MAX_TTD2_FILE_BYTES = 64 * 1024 * 1024;
const LZ4_FRAME_MAGIC = Buffer.from([0x04, 0x22, 0x4d, 0x18]);
const I32_MIN = -2_147_483_648;
const I32_MAX = 2_147_483_647;
const STRICT_INT_TOKEN_RE = /^-?(?:0|[1-9]\d*)$/;
const STRICT_UINT_TOKEN_RE = /^(?:0|[1-9]\d*)$/;
const utf8FatalDecoder = new TextDecoder("utf-8", { fatal: true });

function scanTopLevelMetaKeysAndNumbers(jsonText) {
  let i = 0;
  const n = jsonText.length;
  const seenKeys = new Set();
  const numTokens = new Map();
  const skipWs = () => {
    while (i < n && /\s/.test(jsonText[i] || "")) i += 1;
  };
  const readString = () => {
    if (jsonText[i] !== '"') return null;
    const start = i;
    i += 1;
    while (i < n) {
      const ch = jsonText[i];
      if (ch === "\\") {
        i += 2;
        continue;
      }
      if (ch === '"') {
        i += 1;
        try {
          return JSON.parse(jsonText.slice(start, i));
        } catch {
          return null;
        }
      }
      i += 1;
    }
    return null;
  };
  const skipValue = () => {
    skipWs();
    if (i >= n) return false;
    const ch = jsonText[i];
    if (ch === '"') return readString() !== null;
    if (ch === "{" || ch === "[") {
      const close = ch === "{" ? "}" : "]";
      let depth = 1;
      i += 1;
      while (i < n && depth > 0) {
        const c = jsonText[i];
        if (c === '"') {
          if (readString() === null) return false;
          continue;
        }
        if (c === ch) depth += 1;
        else if (c === close) depth -= 1;
        i += 1;
      }
      return depth === 0;
    }
    while (i < n && jsonText[i] !== "," && jsonText[i] !== "}" && jsonText[i] !== "]") i += 1;
    return true;
  };

  skipWs();
  if (jsonText[i] !== "{") return { ok: false, numTokens };
  i += 1;
  skipWs();
  if (jsonText[i] === "}") return { ok: true, numTokens };
  while (i < n) {
    skipWs();
    const key = readString();
    if (key === null || seenKeys.has(key)) return { ok: false, numTokens };
    seenKeys.add(key);
    skipWs();
    if (jsonText[i] !== ":") return { ok: false, numTokens };
    i += 1;
    skipWs();
    const vs = i;
    if (!skipValue()) return { ok: false, numTokens };
    const raw = jsonText.slice(vs, i).trim();
    if (/^-?\d/.test(raw)) numTokens.set(key, raw);
    skipWs();
    if (jsonText[i] === "}") return { ok: true, numTokens };
    if (jsonText[i] !== ",") return { ok: false, numTokens };
    i += 1;
  }
  return { ok: false, numTokens };
}

/** Validates embedded TTD2 meta JSON bytes (`schema_version === 1`, strict ints, no dup keys). */
function validateTtd2MetaJson(metaBytes) {
  let metaText;
  let parsed;
  try {
    metaText = utf8FatalDecoder.decode(metaBytes);
    parsed = JSON.parse(metaText);
  } catch {
    return { ok: false, meta: null };
  }
  if (typeof parsed !== "object" || parsed === null || Array.isArray(parsed)) {
    return { ok: false, meta: null };
  }
  const scanned = scanTopLevelMetaKeysAndNumbers(metaText);
  if (!scanned.ok) {
    return { ok: false, meta: null };
  }
  const isStrictInt = (k) => STRICT_INT_TOKEN_RE.test(scanned.numTokens.get(k) || "");
  const isStrictUint = (k) => STRICT_UINT_TOKEN_RE.test(scanned.numTokens.get(k) || "");
  if (
    typeof parsed.schema_version !== "number" ||
    !Number.isInteger(parsed.schema_version) ||
    parsed.schema_version !== 1 ||
    !isStrictUint("schema_version") ||
    typeof parsed.season !== "number" ||
    !Number.isInteger(parsed.season) ||
    parsed.season < 0 ||
    parsed.season > 0xffff_ffff ||
    !isStrictUint("season") ||
    typeof parsed.seed !== "string" ||
    typeof parsed.label !== "string"
  ) {
    return { ok: false, meta: null };
  }
  if (
    parsed.year !== undefined &&
    (typeof parsed.year !== "number" ||
      !Number.isInteger(parsed.year) ||
      parsed.year < I32_MIN ||
      parsed.year > I32_MAX ||
      !isStrictInt("year"))
  ) {
    return { ok: false, meta: null };
  }
  return { ok: true, meta: parsed };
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

/** Validates TTD2 magic, header bounds, embedded meta JSON, LZ4 frame magic, and body SHA-256. */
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
  // T-134 / RC-083: validate embedded meta JSON before accepting a slot or promoting crash-recovery.
  if (!validateTtd2MetaJson(raw.subarray(TTD2_HEADER_LEN, bodyStart)).ok) {
    return false;
  }
  const digest = crypto.createHash("sha256").update(raw.subarray(bodyStart)).digest();
  return digest.equals(raw.subarray(14, 46));
}

function normalizeTargetKey(targetPath) {
  const resolved = path.resolve(targetPath);
  return process.platform === "win32" ? resolved.toLowerCase() : resolved;
}

function createCancelableSleep(ms) {
  let timer = null;
  let done = null;
  const promise = new Promise((resolve) => {
    done = resolve;
    timer = setTimeout(() => { timer = null; const r = done; done = null; if (r !== null) r(false); }, ms);
  });
  return {
    promise,
    cancel: () => {
      if (timer !== null) { clearTimeout(timer); timer = null; }
      if (done !== null) { const r = done; done = null; r(true); }
    },
  };
}

function writeTempFile(tmp, raw, sync = true) {
  const buf = Buffer.isBuffer(raw) ? raw : Buffer.from(raw);
  const fd = fs.openSync(tmp, "w");
  try {
    let offset = 0;
    while (offset < buf.length) offset += fs.writeSync(fd, buf, offset, buf.length - offset);
    if (sync) fs.fsyncSync(fd);
  } finally {
    fs.closeSync(fd);
  }
}

async function writeTempFileAsync(tmp, raw, sync = true) {
  const buf = Buffer.isBuffer(raw) ? raw : Buffer.from(raw);
  const fh = await fs.promises.open(tmp, "w");
  try {
    await fh.writeFile(buf);
    if (sync) await fh.sync();
  } finally {
    await fh.close();
  }
}

function readValidExistingTargetForBackup(targetPath) {
  try {
    const stat = fs.lstatSync(targetPath);
    if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) return null;
    const buf = fs.readFileSync(targetPath);
    return isValidTtd2Buffer(buf) ? buf : null;
  } catch (err) {
    const code = err && typeof err === "object" && "code" in err ? String(err.code || "") : "";
    if (code === "ENOENT") return null;
    throw err;
  }
}

async function readValidExistingTargetForBackupAsync(targetPath) {
  try {
    const stat = await fs.promises.lstat(targetPath);
    if (!stat.isFile() || stat.size <= TTD2_HEADER_LEN || stat.size > MAX_TTD2_FILE_BYTES) return null;
    const buf = await fs.promises.readFile(targetPath);
    return isValidTtd2Buffer(buf) ? buf : null;
  } catch (err) {
    const code = err && typeof err === "object" && "code" in err ? String(err.code || "") : "";
    if (code === "ENOENT") return null;
    throw err;
  }
}

module.exports = {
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
};
