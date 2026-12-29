/**
 * Strict duplicate-key detection for TTD2 embedded metadata JSON (split out of save-slots.ts).
 */

/** Rejects duplicate top-level keys (including `\uXXXX`-escaped keys) in metadata JSON. */
export function hasDuplicateTopLevelKeys(jsonText: string): boolean {
  let i = 0;
  const n = jsonText.length;
  const skipWs = (): void => {
    while (i < n && /\s/.test(jsonText[i] ?? "")) i += 1;
  };
  const readString = (): string | null => {
    if (jsonText[i] !== '"') return null;
    const start = i;
    i += 1;
    while (i < n) {
      const ch = jsonText[i];
      if (ch === "\\") { i += 2; continue; }
      if (ch === '"') {
        i += 1;
        try { return JSON.parse(jsonText.slice(start, i)) as string; } catch { return null; }
      }
      i += 1;
    }
    return null;
  };
  const skipValue = (): boolean => {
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
        if (c === '"') { if (readString() === null) return false; continue; }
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
  if (jsonText[i] !== "{") return true;
  i += 1;
  skipWs();
  if (jsonText[i] === "}") return false;
  const seen = new Set<string>();
  while (i < n) {
    skipWs();
    const key = readString();
    if (key === null) return true;
    if (seen.has(key)) return true;
    seen.add(key);
    skipWs();
    if (jsonText[i] !== ":") return true;
    i += 1;
    if (!skipValue()) return true;
    skipWs();
    if (jsonText[i] === "}") return false;
    if (jsonText[i] !== ",") return true;
    i += 1;
  }
  return true;
}

const STRICT_INT_TOKEN_RE = /^-?(?:0|[1-9]\d*)$/;
const STRICT_UINT_TOKEN_RE = /^(?:0|[1-9]\d*)$/;
const LZ4_FRAME_MAGIC = Buffer.from([0x04, 0x22, 0x4d, 0x18]);
const TTD2_HEADER_LEN = 46;
const MAX_TTD2_META_BYTES = 4 * 1024 * 1024;
const MAX_TTD2_RAW_BYTES = 256 * 1024 * 1024;
const MAX_TTD2_FILE_BYTES = 64 * 1024 * 1024;
const I32_MIN = -2_147_483_648;
const I32_MAX = 2_147_483_647;

/** Extracts raw numeric tokens for top-level keys only (depth 1) to reject `1.0`/`1e2` (`RC16-6-14`). */
export function readTopLevelNumericTokens(s: string): Map<string, string> {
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
export function validateTtd2HeaderAndMeta(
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
  const isStrictUint = (k: string): boolean => STRICT_UINT_TOKEN_RE.test(numTokens.get(k) ?? "");
  if (
    typeof meta["schema_version"] !== "number" || !Number.isInteger(meta["schema_version"]) ||
    meta["schema_version"] !== 1 || !isStrictUint("schema_version") ||
    typeof meta["season"] !== "number" || !Number.isInteger(meta["season"]) ||
    meta["season"] < 0 || meta["season"] > 0xffff_ffff || !isStrictUint("season") ||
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
