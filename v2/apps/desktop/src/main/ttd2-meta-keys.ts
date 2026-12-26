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
