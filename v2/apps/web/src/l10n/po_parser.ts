/**
 * Pure streaming Gettext `.po` catalog parser.
 *
 * Supports `msgctxt`, `msgid`, `msgid_plural`, `msgstr`, `msgstr[n]`,
 * multiline string continuation, standard C escapes, header metadata
 * (`Language`, `Plural-Forms`), and rejects duplicate `(msgctxt, msgid)` keys
 * or malformed quoted directives. Zero DOM or Node dependencies.
 */

/** Parsed Gettext `Plural-Forms` header metadata. */
export interface PoPluralForms {
  readonly nplurals: number;
  readonly pluralExpr: string;
}

/** Single parsed `.po` translation entry. */
export interface PoEntry {
  readonly ctx: string;
  readonly msgid: string;
  readonly msgidPlural: string | null;
  readonly msgstr: string;
  readonly msgstrPlural: readonly string[];
}

/** Parsed Gettext `.po` catalog indexed by `(msgctxt, msgid)`. */
export interface PoCatalog {
  readonly headers: Readonly<Record<string, string>>;
  readonly language: string;
  readonly pluralForms: PoPluralForms;
  readonly entries: ReadonlyMap<string, PoEntry>;
  readonly count: number;
  readonly uniqueMsgidCount: number;
  readonly msgctxtCount: number;
  readonly pluralCount: number;
  readonly missingCount: number;
  readonly incompleteCount: number;
  readonly emptyKeys: readonly string[];
}

/** Coverage comparison summary between a target catalog and a base catalog. */
export interface PoCoverageDiff {
  readonly missingVsBase: readonly string[];
  readonly extraVsBase: readonly string[];
  readonly emptyInTarget: readonly string[];
}

interface MutablePoEntry {
  ctx: string;
  hasCtx: boolean;
  msgid: string;
  hasMsgid: boolean;
  msgidPlural: string;
  hasMsgidPlural: boolean;
  msgstr: string;
  hasMsgstr: boolean;
  msgstrPlural: string[];
  seenPluralIndices: Set<number>;
  hasMsgstrPlural: boolean;
  activeField:
    | "none"
    | "msgctxt"
    | "msgid"
    | "msgid_plural"
    | "msgstr"
    | "msgstr_plural";
  activePluralIndex: number;
  lineNumber: number;
}

const CONTEXT_SEP = "\u0004";

/** Computes the canonical lookup key for a `(msgctxt, msgid)` pair. */
export function poEntryKey(ctx: string, msgid: string): string {
  return ctx.length === 0 ? msgid : `${ctx}${CONTEXT_SEP}${msgid}`;
}

/** Returns true when a `.po` entry lacks a non-empty translation. */
export function isPoEntryMissing(entry: PoEntry): boolean {
  if (entry.msgidPlural !== null) {
    if (entry.msgstrPlural.length === 0) {
      return true;
    }
    return entry.msgstrPlural.some((form) => form.length === 0);
  }
  return entry.msgstr.length === 0;
}

function createEmptyMutableEntry(lineNumber: number): MutablePoEntry {
  return {
    ctx: "",
    hasCtx: false,
    msgid: "",
    hasMsgid: false,
    msgidPlural: "",
    hasMsgidPlural: false,
    msgstr: "",
    hasMsgstr: false,
    msgstrPlural: [],
    seenPluralIndices: new Set<number>(),
    hasMsgstrPlural: false,
    activeField: "none",
    activePluralIndex: 0,
    lineNumber,
  };
}

function unescapePoString(raw: string, lineNumber: number): string {
  let out = "";
  let i = 0;
  while (i < raw.length) {
    const ch = raw[i];
    if (ch !== "\\") {
      out += ch;
      i += 1;
      continue;
    }
    i += 1;
    if (i >= raw.length) {
      throw new Error(`PO parse error at line ${lineNumber}: trailing backslash`);
    }
    const esc = raw[i];
    switch (esc) {
      case "n":
        out += "\n";
        i += 1;
        break;
      case "r":
        out += "\r";
        i += 1;
        break;
      case "t":
        out += "\t";
        i += 1;
        break;
      case '"':
        out += '"';
        i += 1;
        break;
      case "\\":
        out += "\\";
        i += 1;
        break;
      case "'":
        out += "'";
        i += 1;
        break;
      case "a":
        out += "\u0007";
        i += 1;
        break;
      case "b":
        out += "\b";
        i += 1;
        break;
      case "f":
        out += "\f";
        i += 1;
        break;
      case "v":
        out += "\v";
        i += 1;
        break;
      case "0":
        out += "\0";
        i += 1;
        break;
      case "x": {
        const hex = raw.slice(i + 1, i + 3);
        if (!/^[0-9a-fA-F]{2}$/.test(hex)) {
          throw new Error(
            `PO parse error at line ${lineNumber}: invalid \\x escape`,
          );
        }
        out += String.fromCharCode(Number.parseInt(hex, 16));
        i += 3;
        break;
      }
      case "u": {
        const hex = raw.slice(i + 1, i + 5);
        if (!/^[0-9a-fA-F]{4}$/.test(hex)) {
          throw new Error(
            `PO parse error at line ${lineNumber}: invalid \\u escape`,
          );
        }
        out += String.fromCharCode(Number.parseInt(hex, 16));
        i += 5;
        break;
      }
      default:
        out += esc;
        i += 1;
        break;
    }
  }
  return out;
}

function parseQuotedLiteral(raw: string, lineNumber: number): string {
  const trimmed = raw.trim();
  if (trimmed.length < 2 || !trimmed.startsWith('"') || !trimmed.endsWith('"')) {
    throw new Error(
      `PO parse error at line ${lineNumber}: expected quoted string literal`,
    );
  }
  // Ensure quotes are balanced and no unescaped quote terminates early.
  let i = 1;
  while (i < trimmed.length - 1) {
    const ch = trimmed[i];
    if (ch === "\\") {
      i += 2;
      continue;
    }
    if (ch === '"') {
      throw new Error(
        `PO parse error at line ${lineNumber}: unexpected quote inside string literal`,
      );
    }
    i += 1;
  }
  if (i !== trimmed.length - 1) {
    throw new Error(
      `PO parse error at line ${lineNumber}: unterminated escape sequence`,
    );
  }
  return unescapePoString(trimmed.slice(1, -1), lineNumber);
}

function appendToActiveField(
  entry: MutablePoEntry,
  fragment: string,
  lineNumber: number,
): void {
  switch (entry.activeField) {
    case "msgctxt":
      entry.ctx += fragment;
      break;
    case "msgid":
      entry.msgid += fragment;
      break;
    case "msgid_plural":
      entry.msgidPlural += fragment;
      break;
    case "msgstr":
      entry.msgstr += fragment;
      break;
    case "msgstr_plural": {
      const idx = entry.activePluralIndex;
      entry.msgstrPlural[idx] = (entry.msgstrPlural[idx] ?? "") + fragment;
      break;
    }
    default:
      throw new Error(
        `PO parse error at line ${lineNumber}: orphan quoted continuation line`,
      );
  }
}

function parseHeaders(rawHeader: string): {
  headers: Record<string, string>;
  language: string;
  pluralForms: PoPluralForms;
} {
  const headers: Record<string, string> = {};
  for (const line of rawHeader.split(/\r?\n/)) {
    const colon = line.indexOf(":");
    if (colon <= 0) {
      continue;
    }
    const key = line.slice(0, colon).trim();
    const value = line.slice(colon + 1).trim();
    if (key.length > 0) {
      headers[key] = value;
    }
  }
  const language = headers["Language"] ?? "";
  const pfRaw = headers["Plural-Forms"] ?? "";
  let nplurals = 2;
  let pluralExpr = "(n != 1)";
  const npluralsMatch = /nplurals\s*=\s*(\d+)/.exec(pfRaw);
  if (npluralsMatch !== null && npluralsMatch[1] !== undefined) {
    const parsed = Number.parseInt(npluralsMatch[1], 10);
    if (Number.isFinite(parsed) && parsed >= 1) {
      nplurals = parsed;
    }
  }
  const pluralMatch = /plural\s*=\s*([^;]+)/.exec(pfRaw);
  if (pluralMatch !== null && pluralMatch[1] !== undefined) {
    pluralExpr = pluralMatch[1].trim();
  }
  return { headers, language, pluralForms: { nplurals, pluralExpr } };
}

/**
 * Parses a Gettext `.po` UTF-8 string into an indexed `PoCatalog`.
 * Throws on malformed directives, unclosed quotes, or duplicate `(msgctxt, msgid)` keys.
 */
export function parsePo(source: string): PoCatalog {
  const normalized = source.startsWith("\uFEFF") ? source.slice(1) : source;
  const lines = normalized.split(/\r?\n/);

  const entries = new Map<string, PoEntry>();
  const uniqueMsgids = new Set<string>();
  const emptyKeys: string[] = [];
  let msgctxtCount = 0;
  let pluralCount = 0;
  let incompleteCount = 0;
  let headerRaw = "";
  let hasHeader = false;
  let current: MutablePoEntry | null = null;

  const commit = (): void => {
    if (current === null) {
      return;
    }
    if (!current.hasMsgid) {
      throw new Error(
        `PO parse error at line ${current.lineNumber}: entry missing msgid`,
      );
    }
    if (!current.hasMsgstr && !current.hasMsgstrPlural) {
      // Skip incomplete entries that lack any msgstr / msgstr[n] directive (RC8A-P3-06, RC15-8A-P3-01).
      incompleteCount += 1;
      current = null;
      return;
    }
    if (!current.hasCtx && current.msgid.length === 0) {
      if (hasHeader) {
        throw new Error(
          `PO parse error at line ${current.lineNumber}: duplicate header entry`,
        );
      }
      hasHeader = true;
      headerRaw = current.msgstr;
      current = null;
      return;
    }
    const key = poEntryKey(current.ctx, current.msgid);
    if (entries.has(key)) {
      const label =
        current.ctx.length > 0 ? `${current.ctx}|${current.msgid}` : current.msgid;
      throw new Error(
        `PO parse error at line ${current.lineNumber}: duplicate entry "${label}"`,
      );
    }
    const frozenPlural = current.hasMsgstrPlural
      ? Object.freeze(current.msgstrPlural.map((s) => s ?? ""))
      : Object.freeze([] as string[]);
    const entry: PoEntry = {
      ctx: current.ctx,
      msgid: current.msgid,
      msgidPlural: current.hasMsgidPlural ? current.msgidPlural : null,
      msgstr: current.msgstr,
      msgstrPlural: frozenPlural,
    };
    entries.set(key, entry);
    uniqueMsgids.add(entry.msgid);
    if (entry.ctx.length > 0) {
      msgctxtCount += 1;
    }
    if (entry.msgidPlural !== null) {
      pluralCount += 1;
    }
    if (isPoEntryMissing(entry)) {
      emptyKeys.push(key);
    }
    current = null;
  };

  for (let i = 0; i < lines.length; i += 1) {
    const lineNumber = i + 1;
    const rawLine = lines[i] ?? "";
    const trimmed = rawLine.trim();

    if (trimmed.length === 0) {
      commit();
      continue;
    }
    if (trimmed.startsWith("#")) {
      // Skip comments (note: obsolete `#~` entries are ignored intentionally).
      continue;
    }
    if (trimmed.startsWith('"')) {
      if (current === null) {
        throw new Error(
          `PO parse error at line ${lineNumber}: orphan quoted line`,
        );
      }
      appendToActiveField(current, parseQuotedLiteral(trimmed, lineNumber), lineNumber);
      continue;
    }

    if (/^msgctxt(?:[ \t]+|(?="))/.test(trimmed)) {
      if (current !== null && (current.hasMsgid || current.hasMsgstr || current.hasMsgstrPlural)) {
        commit();
      } else if (current !== null && current.hasCtx) {
        throw new Error(
          `PO parse error at line ${lineNumber}: duplicate msgctxt directive in entry`,
        );
      }
      current ??= createEmptyMutableEntry(lineNumber);
      current.hasCtx = true;
      current.ctx = parseQuotedLiteral(trimmed.slice("msgctxt".length), lineNumber);
      current.activeField = "msgctxt";
      continue;
    }

    if (/^msgid_plural(?:[ \t]+|(?="))/.test(trimmed)) {
      if (current === null || !current.hasMsgid) {
        throw new Error(
          `PO parse error at line ${lineNumber}: msgid_plural without preceding msgid`,
        );
      }
      if (current.hasMsgidPlural) {
        throw new Error(
          `PO parse error at line ${lineNumber}: duplicate msgid_plural in entry`,
        );
      }
      current.hasMsgidPlural = true;
      current.msgidPlural = parseQuotedLiteral(
        trimmed.slice("msgid_plural".length),
        lineNumber,
      );
      current.activeField = "msgid_plural";
      continue;
    }

    if (/^msgid(?:[ \t]+|(?="))/.test(trimmed)) {
      if (current !== null && (current.hasMsgid || current.hasMsgstr || current.hasMsgstrPlural)) {
        commit();
      }
      current ??= createEmptyMutableEntry(lineNumber);
      current.hasMsgid = true;
      current.msgid = parseQuotedLiteral(trimmed.slice("msgid".length), lineNumber);
      current.activeField = "msgid";
      continue;
    }

    const pluralMatch = /^msgstr\[(\d+)\]\s*(.*)$/.exec(trimmed);
    if (pluralMatch !== null && pluralMatch[1] !== undefined && pluralMatch[2] !== undefined) {
      if (current === null || !current.hasMsgid) {
        throw new Error(
          `PO parse error at line ${lineNumber}: msgstr[n] without preceding msgid`,
        );
      }
      if (!current.hasMsgidPlural) {
        throw new Error(
          `PO parse error at line ${lineNumber}: msgstr[n] without preceding msgid_plural`,
        );
      }
      if (current.hasMsgstr) {
        throw new Error(
          `PO parse error at line ${lineNumber}: cannot mix msgstr and msgstr[n] in entry`,
        );
      }
      const idx = Number.parseInt(pluralMatch[1], 10);
      if (!Number.isInteger(idx) || idx < 0 || idx > 16) {
        throw new Error(
          `PO parse error at line ${lineNumber}: plural index ${pluralMatch[1]} out of range (0..16)`,
        );
      }
      if (current.seenPluralIndices.has(idx)) {
        throw new Error(
          `PO parse error at line ${lineNumber}: duplicate msgstr[${idx}] directive in entry`,
        );
      }
      current.seenPluralIndices.add(idx);
      current.hasMsgstrPlural = true;
      while (current.msgstrPlural.length <= idx) {
        current.msgstrPlural.push("");
      }
      current.msgstrPlural[idx] = parseQuotedLiteral(pluralMatch[2], lineNumber);
      current.activeField = "msgstr_plural";
      current.activePluralIndex = idx;
      continue;
    }

    if (/^msgstr(?:[ \t]+|(?="))/.test(trimmed)) {
      if (current === null || !current.hasMsgid) {
        throw new Error(
          `PO parse error at line ${lineNumber}: msgstr without preceding msgid`,
        );
      }
      if (current.hasMsgidPlural) {
        throw new Error(
          `PO parse error at line ${lineNumber}: singular msgstr cannot follow msgid_plural`,
        );
      }
      if (current.hasMsgstr || current.hasMsgstrPlural) {
        throw new Error(
          `PO parse error at line ${lineNumber}: duplicate msgstr directive in entry`,
        );
      }
      current.hasMsgstr = true;
      current.msgstr = parseQuotedLiteral(trimmed.slice("msgstr".length), lineNumber);
      current.activeField = "msgstr";
      continue;
    }

    throw new Error(
      `PO parse error at line ${lineNumber}: unrecognized directive "${trimmed.slice(0, 48)}"`,
    );
  }

  commit();
  const { headers, language, pluralForms } = parseHeaders(headerRaw);
  return {
    headers,
    language,
    pluralForms,
    entries,
    count: entries.size,
    uniqueMsgidCount: uniqueMsgids.size,
    msgctxtCount,
    pluralCount,
    missingCount: emptyKeys.length,
    incompleteCount,
    emptyKeys,
  };
}

/** Compares a target catalog's keys against a base catalog (typically `en`). */
export function validateCatalogAgainstBase(
  target: PoCatalog,
  base: PoCatalog,
): PoCoverageDiff {
  const missingVsBase: string[] = [];
  const extraVsBase: string[] = [];
  for (const key of base.entries.keys()) {
    if (!target.entries.has(key)) {
      missingVsBase.push(key);
    }
  }
  for (const key of target.entries.keys()) {
    if (!base.entries.has(key)) {
      extraVsBase.push(key);
    }
  }
  return {
    missingVsBase,
    extraVsBase,
    emptyInTarget: [...target.emptyKeys],
  };
}
