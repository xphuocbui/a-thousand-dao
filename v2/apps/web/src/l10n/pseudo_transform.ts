/**
 * Token substitution and Formula F3 `en_PSEUDO` transform extracted from `l10n.ts`
 * so `l10n.ts` stays well under the 600 LOC cap.
 */

/** Built-in deterministic QA pseudo-localization code (Formula F3). */
export const PSEUDO_LOCALE = "en_PSEUDO";

const PSEUDO_OPEN = "««";
const PSEUDO_CLOSE = "»»";
const PSEUDO_PAD_CYCLE = "ậệộựđ ";
const PSEUDO_CHAR_MAP: Readonly<Record<string, string>> = {
  a: "ậ",
  A: "Ậ",
  e: "ệ",
  E: "Ệ",
  i: "ỉ",
  I: "Ỉ",
  o: "ộ",
  O: "Ộ",
  u: "ự",
  U: "Ự",
  d: "đ",
  D: "Đ",
};

const TOKEN_RE = /\{([A-Za-z0-9_]+)\}/g;
const PSEUDO_PROTECTED_RE =
  /(\{[A-Za-z0-9_]+\}|\[\[[^[\]|\n]+\]\]|\[\[[^[\]|\n]+\||\]\]|\[\/?[A-Za-z][^[\]\n]*\])/g;

export type TranslationParams = Readonly<Record<string, string | number | boolean>>;

function stressAscii(text: string): string {
  let out = "";
  for (let i = 0; i < text.length; i += 1) {
    const ch = text[i] ?? "";
    out += PSEUDO_CHAR_MAP[ch] ?? ch;
  }
  return out;
}

function pseudoPad(length: number): string {
  if (length <= 0) {
    return "";
  }
  let out = "";
  for (let i = 0; i < length; i += 1) {
    out += PSEUDO_PAD_CYCLE[i % PSEUDO_PAD_CYCLE.length] ?? "";
  }
  return out;
}

/**
 * Single-pass non-recursive `{token}` substitution.
 * Values containing `{other}` are emitted verbatim and never re-expanded.
 */
export function substituteTokens(
  template: string,
  params?: TranslationParams,
): string {
  if (
    params === undefined ||
    template.length === 0 ||
    !template.includes("{")
  ) {
    return template;
  }
  TOKEN_RE.lastIndex = 0;
  return template.replace(TOKEN_RE, (full, name: string) => {
    if (Object.prototype.hasOwnProperty.call(params, name)) {
      return String(params[name]);
    }
    return full;
  });
}

/**
 * Deterministic Formula F3 `en_PSEUDO` transform matching `loc.gd:344-386`.
 * Preserves `{token}`, `[[key]]`, `[[key|`, `]]`, and `[bbcode]` spans verbatim.
 */
export function pseudoTransform(
  input: string,
  expansionPct: number = 0.4,
): string {
  if (input.length === 0 || input.startsWith("[MISSING:")) {
    return input;
  }
  interface Segment {
    readonly isProtected: boolean;
    readonly text: string;
  }
  const segments: Segment[] = [];
  PSEUDO_PROTECTED_RE.lastIndex = 0;
  let cursor = 0;
  let lMut = 0;
  let lastMutIdx = -1;

  for (
    let m = PSEUDO_PROTECTED_RE.exec(input);
    m !== null;
    m = PSEUDO_PROTECTED_RE.exec(input)
  ) {
    const startIdx = m.index;
    const endIdx = startIdx + m[0].length;
    if (startIdx > cursor) {
      const mutSlice = input.slice(cursor, startIdx);
      lastMutIdx = segments.length;
      lMut += mutSlice.length;
      segments.push({ isProtected: false, text: mutSlice });
    }
    segments.push({ isProtected: true, text: m[0] });
    cursor = endIdx;
  }

  if (cursor < input.length) {
    const tailSlice = input.slice(cursor);
    lastMutIdx = segments.length;
    lMut += tailSlice.length;
    segments.push({ isProtected: false, text: tailSlice });
  }

  const clampedPct = Math.max(0, expansionPct);
  const padChars =
    lMut > 0 ? Math.max(1, Math.ceil(lMut * clampedPct - 1e-9)) : 0;

  let out = PSEUDO_OPEN;
  for (let i = 0; i < segments.length; i += 1) {
    const seg = segments[i];
    if (seg === undefined) {
      continue;
    }
    if (seg.isProtected) {
      out += seg.text;
    } else {
      out += stressAscii(seg.text);
      if (i === lastMutIdx && padChars > 0) {
        out += pseudoPad(padChars);
      }
    }
  }
  out += PSEUDO_CLOSE;
  return out;
}
