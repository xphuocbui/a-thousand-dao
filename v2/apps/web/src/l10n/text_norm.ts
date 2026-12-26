/**
 * Unicode text normalization, Vietnamese diacritic folding, and safe save slot stems.
 *
 * Exact TypeScript mirror of `v2/crates/sim-core/src/text_norm.rs` (and Godot
 * `src/core/text_norm.gd`): canonical combining order for `U+0300..U+036F`
 * (excluding `U+034F` CGJ), `U+0340`/`U+0341` normalization, all 67 lowercase
 * Vietnamese fold mappings (including `đ`/`Đ` -> `d`), 22 Windows DOS reserved
 * device stems, and 32-bit FNV-1a fallback stems.
 */

export const DEFAULT_SLOT_MAX_BYTES = 64;
export const MIN_SLOT_MAX_BYTES = 16;
export const DEFAULT_SLOT_STEM = "save";
export const RESERVED_SLOT_PREFIX = "slot_";

const COMB_START = 0x0300;
const COMB_END = 0x036f;
const COMBINING_GRAPHEME_JOINER = 0x034f;

const FNV1A_32_OFFSET_BASIS = 0x811c9dc5;
const FNV1A_32_PRIME = 0x01000193;

const UTF8_ENCODER = new TextEncoder();

/** Canonical Combining Classes (UAX #15) for non-230 marks in `U+0300..=U+036F`. */
const CCC_NON_230: ReadonlyMap<number, number> = new Map<number, number>([
  [0x0315, 232], [0x0316, 220], [0x0317, 220], [0x0318, 220], [0x0319, 220],
  [0x031a, 232], [0x031b, 216], [0x031c, 220], [0x031d, 220], [0x031e, 220],
  [0x031f, 220], [0x0320, 220], [0x0321, 202], [0x0322, 202], [0x0323, 220],
  [0x0324, 220], [0x0325, 220], [0x0326, 220], [0x0327, 202], [0x0328, 202],
  [0x0329, 220], [0x032a, 220], [0x032b, 220], [0x032c, 220], [0x032d, 220],
  [0x032e, 220], [0x032f, 220], [0x0330, 220], [0x0331, 220], [0x0332, 220],
  [0x0333, 220], [0x0334, 1], [0x0335, 1], [0x0336, 1], [0x0337, 1],
  [0x0338, 1], [0x0339, 220], [0x033a, 220], [0x033b, 220], [0x033c, 220],
  [0x0345, 240], [0x0347, 220], [0x0348, 220], [0x0349, 220], [0x034d, 220],
  [0x034e, 220], [0x0353, 220], [0x0354, 220], [0x0355, 220], [0x0356, 220],
  [0x0358, 232], [0x0359, 220], [0x035a, 220], [0x035c, 233], [0x035d, 234],
  [0x035e, 234], [0x035f, 233], [0x0360, 234], [0x0361, 234], [0x0362, 233],
]);

/** Composition pairs `((starter << 16) | mark) -> composed` matching `text_norm.rs`. */
const COMPOSE: ReadonlyMap<number, number> = new Map<number, number>([
  [0x00410300, 0x00c0], [0x00410301, 0x00c1], [0x00410302, 0x00c2], [0x00410303, 0x00c3],
  [0x00410304, 0x0100], [0x00410306, 0x0102], [0x00410308, 0x00c4], [0x00410309, 0x1ea2],
  [0x0041030a, 0x00c5], [0x0041030c, 0x01cd], [0x00410323, 0x1ea0], [0x00430327, 0x00c7],
  [0x00450300, 0x00c8], [0x00450301, 0x00c9], [0x00450302, 0x00ca], [0x00450303, 0x1ebc],
  [0x00450304, 0x0112], [0x00450306, 0x0114], [0x00450308, 0x00cb], [0x00450309, 0x1eba],
  [0x0045030c, 0x011a], [0x00450323, 0x1eb8], [0x00490300, 0x00cc], [0x00490301, 0x00cd],
  [0x00490302, 0x00ce], [0x00490303, 0x0128], [0x00490304, 0x012a], [0x00490306, 0x012c],
  [0x00490308, 0x00cf], [0x00490309, 0x1ec8], [0x0049030c, 0x01cf], [0x00490323, 0x1eca],
  [0x004e0303, 0x00d1], [0x004f0300, 0x00d2], [0x004f0301, 0x00d3], [0x004f0302, 0x00d4],
  [0x004f0303, 0x00d5], [0x004f0304, 0x014c], [0x004f0306, 0x014e], [0x004f0308, 0x00d6],
  [0x004f0309, 0x1ece], [0x004f030c, 0x01d1], [0x004f031b, 0x01a0], [0x004f0323, 0x1ecc],
  [0x00550300, 0x00d9], [0x00550301, 0x00da], [0x00550302, 0x00db], [0x00550303, 0x0168],
  [0x00550304, 0x016a], [0x00550306, 0x016c], [0x00550308, 0x00dc], [0x00550309, 0x1ee6],
  [0x0055030c, 0x01d3], [0x0055031b, 0x01af], [0x00550323, 0x1ee4], [0x00590300, 0x1ef2],
  [0x00590301, 0x00dd], [0x00590302, 0x0176], [0x00590303, 0x1ef8], [0x00590308, 0x0178],
  [0x00590309, 0x1ef6], [0x00590323, 0x1ef4], [0x00610300, 0x00e0], [0x00610301, 0x00e1],
  [0x00610302, 0x00e2], [0x00610303, 0x00e3], [0x00610304, 0x0101], [0x00610306, 0x0103],
  [0x00610308, 0x00e4], [0x00610309, 0x1ea3], [0x0061030a, 0x00e5], [0x0061030c, 0x01ce],
  [0x00610323, 0x1ea1], [0x00630327, 0x00e7], [0x00650300, 0x00e8], [0x00650301, 0x00e9],
  [0x00650302, 0x00ea], [0x00650303, 0x1ebd], [0x00650304, 0x0113], [0x00650306, 0x0115],
  [0x00650308, 0x00eb], [0x00650309, 0x1ebb], [0x0065030c, 0x011b], [0x00650323, 0x1eb9],
  [0x00690300, 0x00ec], [0x00690301, 0x00ed], [0x00690302, 0x00ee], [0x00690303, 0x0129],
  [0x00690304, 0x012b], [0x00690306, 0x012d], [0x00690308, 0x00ef], [0x00690309, 0x1ec9],
  [0x0069030c, 0x01d0], [0x00690323, 0x1ecb], [0x006e0303, 0x00f1], [0x006f0300, 0x00f2],
  [0x006f0301, 0x00f3], [0x006f0302, 0x00f4], [0x006f0303, 0x00f5], [0x006f0304, 0x014d],
  [0x006f0306, 0x014f], [0x006f0308, 0x00f6], [0x006f0309, 0x1ecf], [0x006f030c, 0x01d2],
  [0x006f031b, 0x01a1], [0x006f0323, 0x1ecd], [0x00750300, 0x00f9], [0x00750301, 0x00fa],
  [0x00750302, 0x00fb], [0x00750303, 0x0169], [0x00750304, 0x016b], [0x00750306, 0x016d],
  [0x00750308, 0x00fc], [0x00750309, 0x1ee7], [0x0075030c, 0x01d4], [0x0075031b, 0x01b0],
  [0x00750323, 0x1ee5], [0x00790300, 0x1ef3], [0x00790301, 0x00fd], [0x00790302, 0x0177],
  [0x00790303, 0x1ef9], [0x00790308, 0x00ff], [0x00790309, 0x1ef7], [0x00790323, 0x1ef5],
  [0x00c00302, 0x1ea6], [0x00c00306, 0x1eb0], [0x00c10302, 0x1ea4], [0x00c10306, 0x1eae],
  [0x00c20300, 0x1ea6], [0x00c20301, 0x1ea4], [0x00c20303, 0x1eaa], [0x00c20309, 0x1ea8],
  [0x00c20323, 0x1eac], [0x00c30302, 0x1eaa], [0x00c30306, 0x1eb4], [0x00c80302, 0x1ec0],
  [0x00c90302, 0x1ebe], [0x00ca0300, 0x1ec0], [0x00ca0301, 0x1ebe], [0x00ca0303, 0x1ec4],
  [0x00ca0309, 0x1ec2], [0x00ca0323, 0x1ec6], [0x00d20302, 0x1ed2], [0x00d2031b, 0x1edc],
  [0x00d30302, 0x1ed0], [0x00d3031b, 0x1eda], [0x00d40300, 0x1ed2], [0x00d40301, 0x1ed0],
  [0x00d40303, 0x1ed6], [0x00d40309, 0x1ed4], [0x00d40323, 0x1ed8], [0x00d50302, 0x1ed6],
  [0x00d5031b, 0x1ee0], [0x00d9031b, 0x1eea], [0x00da031b, 0x1ee8], [0x00e00302, 0x1ea7],
  [0x00e00306, 0x1eb1], [0x00e10302, 0x1ea5], [0x00e10306, 0x1eaf], [0x00e20300, 0x1ea7],
  [0x00e20301, 0x1ea5], [0x00e20303, 0x1eab], [0x00e20309, 0x1ea9], [0x00e20323, 0x1ead],
  [0x00e30302, 0x1eab], [0x00e30306, 0x1eb5], [0x00e80302, 0x1ec1], [0x00e90302, 0x1ebf],
  [0x00ea0300, 0x1ec1], [0x00ea0301, 0x1ebf], [0x00ea0303, 0x1ec5], [0x00ea0309, 0x1ec3],
  [0x00ea0323, 0x1ec7], [0x00f20302, 0x1ed3], [0x00f2031b, 0x1edd], [0x00f30302, 0x1ed1],
  [0x00f3031b, 0x1edb], [0x00f40300, 0x1ed3], [0x00f40301, 0x1ed1], [0x00f40303, 0x1ed7],
  [0x00f40309, 0x1ed5], [0x00f40323, 0x1ed9], [0x00f50302, 0x1ed7], [0x00f5031b, 0x1ee1],
  [0x00f9031b, 0x1eeb], [0x00fa031b, 0x1ee9], [0x01020300, 0x1eb0], [0x01020301, 0x1eae],
  [0x01020303, 0x1eb4], [0x01020309, 0x1eb2], [0x01020323, 0x1eb6], [0x01030300, 0x1eb1],
  [0x01030301, 0x1eaf], [0x01030303, 0x1eb5], [0x01030309, 0x1eb3], [0x01030323, 0x1eb7],
  [0x0168031b, 0x1eee], [0x0169031b, 0x1EEF], [0x01a00300, 0x1edc], [0x01a00301, 0x1eda],
  [0x01a00303, 0x1ee0], [0x01a00309, 0x1ede], [0x01a00323, 0x1ee2], [0x01a10300, 0x1edd],
  [0x01a10301, 0x1edb], [0x01a10303, 0x1ee1], [0x01a10309, 0x1edf], [0x01a10323, 0x1ee3],
  [0x01af0300, 0x1eea], [0x01af0301, 0x1ee8], [0x01af0303, 0x1eee], [0x01af0309, 0x1eec],
  [0x01af0323, 0x1ef0], [0x01b00300, 0x1eeb], [0x01b00301, 0x1ee9], [0x01b00303, 0x1eef],
  [0x01b00309, 0x1eed], [0x01b00323, 0x1ef1], [0x1ea00302, 0x1eac], [0x1ea00306, 0x1eb6],
  [0x1ea10302, 0x1ead], [0x1ea10306, 0x1eb7], [0x1ea20302, 0x1ea8], [0x1ea20306, 0x1eb2],
  [0x1ea30302, 0x1ea9], [0x1ea30306, 0x1eb3], [0x1eb80302, 0x1ec6], [0x1eb90302, 0x1ec7],
  [0x1eba0302, 0x1ec2], [0x1ebb0302, 0x1ec3], [0x1ebc0302, 0x1ec4], [0x1ebd0302, 0x1ec5],
  [0x1ecc0302, 0x1ed8], [0x1ecc031b, 0x1ee2], [0x1ecd0302, 0x1ed9], [0x1ecd031b, 0x1ee3],
  [0x1ece0302, 0x1ed4], [0x1ece031b, 0x1ede], [0x1ecf0302, 0x1ed5], [0x1ecf031b, 0x1edf],
  [0x1ee4031b, 0x1ef0], [0x1ee5031b, 0x1ef1], [0x1ee6031b, 0x1eec], [0x1ee7031b, 0x1eed],
]);

/** All 67 lowercase non-ASCII Vietnamese letters folded to ASCII base. */
const VI_FOLD_MAP: ReadonlyMap<string, string> = new Map<string, string>([
  ["à", "a"], ["á", "a"], ["â", "a"], ["ã", "a"], ["è", "e"], ["é", "e"], ["ê", "e"],
  ["ì", "i"], ["í", "i"], ["ò", "o"], ["ó", "o"], ["ô", "o"], ["õ", "o"], ["ù", "u"],
  ["ú", "u"], ["ý", "y"], ["ă", "a"], ["đ", "d"], ["ĩ", "i"], ["ũ", "u"], ["ơ", "o"],
  ["ư", "u"], ["ạ", "a"], ["ả", "a"], ["ấ", "a"], ["ầ", "a"], ["ẩ", "a"], ["ẫ", "a"],
  ["ậ", "a"], ["ắ", "a"], ["ằ", "a"], ["ẳ", "a"], ["ẵ", "a"], ["ặ", "a"], ["ẹ", "e"],
  ["ẻ", "e"], ["ẽ", "e"], ["ế", "e"], ["ề", "e"], ["ể", "e"], ["ễ", "e"], ["ệ", "e"],
  ["ỉ", "i"], ["ị", "i"], ["ọ", "o"], ["ỏ", "o"], ["ố", "o"], ["ồ", "o"], ["ổ", "o"],
  ["ỗ", "o"], ["ộ", "o"], ["ớ", "o"], ["ờ", "o"], ["ở", "o"], ["ỡ", "o"], ["ợ", "o"],
  ["ụ", "u"], ["ủ", "u"], ["ứ", "u"], ["ừ", "u"], ["ử", "u"], ["ữ", "u"], ["ự", "u"],
  ["ỳ", "y"], ["ỵ", "y"], ["ỷ", "y"], ["ỹ", "y"],
]);

/** The 22 Windows DOS reserved device stems (lowercase). */
const WINDOWS_RESERVED: ReadonlySet<string> = new Set([
  "con", "prn", "aux", "nul",
  "com1", "com2", "com3", "com4", "com5", "com6", "com7", "com8", "com9",
  "lpt1", "lpt2", "lpt3", "lpt4", "lpt5", "lpt6", "lpt7", "lpt8", "lpt9",
]);

function isCombining(cp: number): boolean {
  return cp >= COMB_START && cp <= COMB_END && cp !== COMBINING_GRAPHEME_JOINER;
}

function normalizeMark(cp: number): number {
  if (cp === 0x0340) {
    return 0x0300;
  }
  if (cp === 0x0341) {
    return 0x0301;
  }
  return cp;
}

function ccc(cp: number): number {
  return CCC_NON_230.get(cp) ?? 230;
}

function isAscii(input: string): boolean {
  for (let i = 0; i < input.length; i += 1) {
    if (input.charCodeAt(i) >= 0x80) {
      return false;
    }
  }
  return true;
}

/** Computes the 32-bit FNV-1a hash of a UTF-8 string matching `sim_core::rng::fnv1a_32_str`. */
export function fnv1a32(input: string): number {
  const bytes = UTF8_ENCODER.encode(input);
  let hash = FNV1A_32_OFFSET_BASIS;
  for (let i = 0; i < bytes.length; i += 1) {
    const b = bytes[i] ?? 0;
    hash = Math.imul((hash ^ b) >>> 0, FNV1A_32_PRIME) >>> 0;
  }
  return hash >>> 0;
}

/** Full Unicode NFC normalization matching `sim_core::text_norm::nfc`. */
export function nfc(input: string): string {
  return input.normalize("NFC");
}

/**
 * Canonicalizes decomposed Vietnamese (and common Latin) combining sequences,
 * matching Rust `sim_core::text_norm::to_nfc` and Godot `TextNorm.to_nfc` exactly.
 */
export function toNfc(input: string): string {
  if (input.length === 0) {
    return "";
  }
  const cps: number[] = [];
  let hasCombining = false;
  for (const ch of input) {
    const cp = ch.codePointAt(0);
    if (cp === undefined) {
      continue;
    }
    cps.push(cp);
    if (isCombining(cp)) {
      hasCombining = true;
    }
  }
  if (!hasCombining) {
    return input;
  }

  let out = "";
  let i = 0;
  const marks: number[] = [];

  while (i < cps.length) {
    const ch = cps[i] ?? 0;
    if (isCombining(ch)) {
      marks.length = 0;
      while (i < cps.length) {
        const nextCp = cps[i] ?? 0;
        if (!isCombining(nextCp)) {
          break;
        }
        marks.push(normalizeMark(nextCp));
        i += 1;
      }
      marks.sort((a, b) => ccc(a) - ccc(b));
      for (const m of marks) {
        out += String.fromCodePoint(m);
      }
      continue;
    }

    i += 1;
    const peek = i < cps.length ? (cps[i] ?? 0) : -1;
    if (peek < 0 || !isCombining(peek)) {
      out += String.fromCodePoint(ch);
      continue;
    }

    marks.length = 0;
    while (i < cps.length) {
      const nextCp = cps[i] ?? 0;
      if (!isCombining(nextCp)) {
        break;
      }
      marks.push(normalizeMark(nextCp));
      i += 1;
    }
    marks.sort((a, b) => ccc(a) - ccc(b));

    let starter = ch;
    const uncomposed: number[] = [];
    let lastCcc = 0;
    for (const m of marks) {
      const markCcc = ccc(m);
      const composed =
        (lastCcc === 0 || lastCcc < markCcc) && starter <= 0xffff && m <= 0xffff
          ? COMPOSE.get(((starter << 16) | m) >>> 0)
          : undefined;
      if (composed !== undefined) {
        starter = composed;
      } else {
        uncomposed.push(m);
        lastCcc = markCcc;
      }
    }
    out += String.fromCodePoint(starter);
    for (const m of uncomposed) {
      out += String.fromCodePoint(m);
    }
  }

  return out;
}

/**
 * Canonicalizes `input` with `toNfc`, lowercases it, strips combining marks in
 * `U+0300..=U+036F` (excluding `U+034F`), and folds all 67 Vietnamese letters
 * (including `đ`/`Đ` -> `d`) to ASCII base characters.
 */
export function fold(input: string): string {
  if (input.length === 0) {
    return "";
  }
  if (isAscii(input)) {
    return input.toLowerCase();
  }
  const lower = toNfc(input).toLowerCase();
  let out = "";
  for (const ch of lower) {
    const cp = ch.codePointAt(0);
    if (cp === undefined) {
      continue;
    }
    if (cp < 0x80) {
      out += ch;
    } else if (isCombining(cp)) {
      continue;
    } else {
      out += VI_FOLD_MAP.get(ch) ?? ch;
    }
  }
  return out;
}

/** Returns true if the portion before the first `.` matches a Windows DOS reserved name. */
export function isWindowsReserved(stem: string): boolean {
  if (stem.length === 0) {
    return false;
  }
  const dotIdx = stem.indexOf(".");
  const head = (dotIdx >= 0 ? stem.slice(0, dotIdx) : stem).toLowerCase();
  return WINDOWS_RESERVED.has(head);
}

/**
 * Normalizes `raw` into a safe ASCII save slot stem of at most
 * `Math.max(maxBytes, MIN_SLOT_MAX_BYTES)` UTF-8 bytes, matching
 * `sim_core::text_norm::safe_slot_stem`.
 */
export function safeSlotStem(
  raw: string,
  maxBytes: number = DEFAULT_SLOT_MAX_BYTES,
): string {
  const cap = Math.max(maxBytes, MIN_SLOT_MAX_BYTES);
  const folded = fold(raw);
  let stem = "";
  let prevSep = false;
  let hasNonAscii = false;

  for (const ch of folded) {
    const cp = ch.codePointAt(0);
    if (cp === undefined || cp <= 0x1f || cp === 0x7f) {
      continue;
    }
    if (cp >= 0x80) {
      hasNonAscii = true;
    }
    const isAlnum =
      (cp >= 0x61 && cp <= 0x7a) || (cp >= 0x30 && cp <= 0x39);
    if (isAlnum) {
      stem += ch;
      prevSep = false;
    } else if (!prevSep && stem.length > 0) {
      stem += "_";
      prevSep = true;
    }
  }

  while (stem.endsWith("_")) {
    stem = stem.slice(0, -1);
  }
  if (stem.length === 0 || stem === "." || stem === "..") {
    if (hasNonAscii) {
      const hex = fnv1a32(toNfc(raw)).toString(16).padStart(8, "0");
      stem = `${DEFAULT_SLOT_STEM}_${hex}`;
    } else {
      stem = DEFAULT_SLOT_STEM;
    }
  }
  if (cap > 0 && stem.length > cap) {
    // Stem is strictly ASCII here, so character index equals UTF-8 byte index.
    stem = stem.slice(0, cap);
  }
  while (stem.endsWith("_")) {
    stem = stem.slice(0, -1);
  }
  if (stem.length === 0 || stem === "." || stem === "..") {
    stem = DEFAULT_SLOT_STEM;
  }
  if (isWindowsReserved(stem)) {
    stem = `${RESERVED_SLOT_PREFIX}${stem}`;
  }
  return stem;
}
