class_name TextNorm
extends RefCounted
## Pure Foundation Unicode text normalization, Vietnamese diacritic folding, and safe save slot
## stem utilities (ADR-0010 Decision 4, ADR-0011 Decision 1, localization.md Rule 13 & Formula F5).
##
## Stateless and thread-safe with zero dependencies on gameplay, UI, WorldDB, GameData, Node, or
## Autoloads. Shared across Foundation, Gameplay, and Presentation without violating ADR-0006.
##
## Usage:
## [codeblock]
## var nfc: String = TextNorm.to_nfc("L\u0061\u0302m")          # "Lâm"
## var key: String = TextNorm.fold("Trúc Cơ")                   # "truc co"
## var stem: String = TextNorm.safe_slot_stem("  Lâm — Trúc Cơ #2!  ") # "lam_truc_co_2"
## [/codeblock]

## Default maximum UTF-8 byte length for a normalized save slot filename stem (AC-SL-22).
const DEFAULT_SLOT_MAX_BYTES: int = 64
## Lower clamp for [method safe_slot_stem] byte cap so [code]"slot_" + reserved[/code] always fits.
const MIN_SLOT_MAX_BYTES: int = 16
## Fallback stem returned when sanitization leaves an empty or dot-only string.
const DEFAULT_SLOT_STEM: String = "save"
## Prefix prepended to Windows DOS reserved device stems after folding and truncation.
const RESERVED_SLOT_PREFIX: String = "slot_"

const _COMB_START: int = 0x0300
const _COMB_END: int = 0x036F
const _COMBINING_GRAPHEME_JOINER: int = 0x034F

# Canonical Combining Classes (Unicode UAX #15) for non-230 combining marks in U+0300..U+036F.
# Marks in U+0300..U+036F absent from this table (excluding U+034F CGJ) have CCC = 230 (Above).
const _CCC_NON_230: Dictionary = {
	0x0315: 232, 0x0316: 220, 0x0317: 220, 0x0318: 220, 0x0319: 220, 0x031A: 232,
	0x031B: 216, 0x031C: 220, 0x031D: 220, 0x031E: 220, 0x031F: 220, 0x0320: 220,
	0x0321: 202, 0x0322: 202, 0x0323: 220, 0x0324: 220, 0x0325: 220, 0x0326: 220,
	0x0327: 202, 0x0328: 202, 0x0329: 220, 0x032A: 220, 0x032B: 220, 0x032C: 220,
	0x032D: 220, 0x032E: 220, 0x032F: 220, 0x0330: 220, 0x0331: 220, 0x0332: 220,
	0x0333: 220, 0x0334: 1, 0x0335: 1, 0x0336: 1, 0x0337: 1, 0x0338: 1,
	0x0339: 220, 0x033A: 220, 0x033B: 220, 0x033C: 220, 0x0345: 240, 0x0347: 220,
	0x0348: 220, 0x0349: 220, 0x034D: 220, 0x034E: 220, 0x0353: 220, 0x0354: 220,
	0x0355: 220, 0x0356: 220, 0x0358: 232, 0x0359: 220, 0x035A: 220, 0x035C: 233,
	0x035D: 234, 0x035E: 234, 0x035F: 233, 0x0360: 234, 0x0361: 234, 0x0362: 233,
}

# Canonical composition pairs ((starter_cp << 16) | mark_cp -> composed_cp).
# Covers all 132 precomposed Vietnamese accented vowels (66 lower + 66 upper) in canonical NFD,
# reversed combining order, and partially precomposed forms, plus common Latin combining pairs.
const _COMPOSE: Dictionary = {
	0x00410300: 0x00C0, 0x00410301: 0x00C1, 0x00410302: 0x00C2, 0x00410303: 0x00C3, 0x00410304: 0x0100, 0x00410306: 0x0102,
	0x00410308: 0x00C4, 0x00410309: 0x1EA2, 0x0041030A: 0x00C5, 0x0041030C: 0x01CD, 0x00410323: 0x1EA0, 0x00430327: 0x00C7,
	0x00450300: 0x00C8, 0x00450301: 0x00C9, 0x00450302: 0x00CA, 0x00450303: 0x1EBC, 0x00450304: 0x0112, 0x00450306: 0x0114,
	0x00450308: 0x00CB, 0x00450309: 0x1EBA, 0x0045030C: 0x011A, 0x00450323: 0x1EB8, 0x00490300: 0x00CC, 0x00490301: 0x00CD,
	0x00490302: 0x00CE, 0x00490303: 0x0128, 0x00490304: 0x012A, 0x00490306: 0x012C, 0x00490308: 0x00CF, 0x00490309: 0x1EC8,
	0x0049030C: 0x01CF, 0x00490323: 0x1ECA, 0x004E0303: 0x00D1, 0x004F0300: 0x00D2, 0x004F0301: 0x00D3, 0x004F0302: 0x00D4,
	0x004F0303: 0x00D5, 0x004F0304: 0x014C, 0x004F0306: 0x014E, 0x004F0308: 0x00D6, 0x004F0309: 0x1ECE, 0x004F030C: 0x01D1,
	0x004F031B: 0x01A0, 0x004F0323: 0x1ECC, 0x00550300: 0x00D9, 0x00550301: 0x00DA, 0x00550302: 0x00DB, 0x00550303: 0x0168,
	0x00550304: 0x016A, 0x00550306: 0x016C, 0x00550308: 0x00DC, 0x00550309: 0x1EE6, 0x0055030C: 0x01D3, 0x0055031B: 0x01AF,
	0x00550323: 0x1EE4, 0x00590300: 0x1EF2, 0x00590301: 0x00DD, 0x00590302: 0x0176, 0x00590303: 0x1EF8, 0x00590308: 0x0178,
	0x00590309: 0x1EF6, 0x00590323: 0x1EF4, 0x00610300: 0x00E0, 0x00610301: 0x00E1, 0x00610302: 0x00E2, 0x00610303: 0x00E3,
	0x00610304: 0x0101, 0x00610306: 0x0103, 0x00610308: 0x00E4, 0x00610309: 0x1EA3, 0x0061030A: 0x00E5, 0x0061030C: 0x01CE,
	0x00610323: 0x1EA1, 0x00630327: 0x00E7, 0x00650300: 0x00E8, 0x00650301: 0x00E9, 0x00650302: 0x00EA, 0x00650303: 0x1EBD,
	0x00650304: 0x0113, 0x00650306: 0x0115, 0x00650308: 0x00EB, 0x00650309: 0x1EBB, 0x0065030C: 0x011B, 0x00650323: 0x1EB9,
	0x00690300: 0x00EC, 0x00690301: 0x00ED, 0x00690302: 0x00EE, 0x00690303: 0x0129, 0x00690304: 0x012B, 0x00690306: 0x012D,
	0x00690308: 0x00EF, 0x00690309: 0x1EC9, 0x0069030C: 0x01D0, 0x00690323: 0x1ECB, 0x006E0303: 0x00F1, 0x006F0300: 0x00F2,
	0x006F0301: 0x00F3, 0x006F0302: 0x00F4, 0x006F0303: 0x00F5, 0x006F0304: 0x014D, 0x006F0306: 0x014F, 0x006F0308: 0x00F6,
	0x006F0309: 0x1ECF, 0x006F030C: 0x01D2, 0x006F031B: 0x01A1, 0x006F0323: 0x1ECD, 0x00750300: 0x00F9, 0x00750301: 0x00FA,
	0x00750302: 0x00FB, 0x00750303: 0x0169, 0x00750304: 0x016B, 0x00750306: 0x016D, 0x00750308: 0x00FC, 0x00750309: 0x1EE7,
	0x0075030C: 0x01D4, 0x0075031B: 0x01B0, 0x00750323: 0x1EE5, 0x00790300: 0x1EF3, 0x00790301: 0x00FD, 0x00790302: 0x0177,
	0x00790303: 0x1EF9, 0x00790308: 0x00FF, 0x00790309: 0x1EF7, 0x00790323: 0x1EF5, 0x00C00302: 0x1EA6, 0x00C00306: 0x1EB0,
	0x00C10302: 0x1EA4, 0x00C10306: 0x1EAE, 0x00C20300: 0x1EA6, 0x00C20301: 0x1EA4, 0x00C20303: 0x1EAA, 0x00C20309: 0x1EA8,
	0x00C20323: 0x1EAC, 0x00C30302: 0x1EAA, 0x00C30306: 0x1EB4, 0x00C80302: 0x1EC0, 0x00C90302: 0x1EBE, 0x00CA0300: 0x1EC0,
	0x00CA0301: 0x1EBE, 0x00CA0303: 0x1EC4, 0x00CA0309: 0x1EC2, 0x00CA0323: 0x1EC6, 0x00D20302: 0x1ED2, 0x00D2031B: 0x1EDC,
	0x00D30302: 0x1ED0, 0x00D3031B: 0x1EDA, 0x00D40300: 0x1ED2, 0x00D40301: 0x1ED0, 0x00D40303: 0x1ED6, 0x00D40309: 0x1ED4,
	0x00D40323: 0x1ED8, 0x00D50302: 0x1ED6, 0x00D5031B: 0x1EE0, 0x00D9031B: 0x1EEA, 0x00DA031B: 0x1EE8, 0x00E00302: 0x1EA7,
	0x00E00306: 0x1EB1, 0x00E10302: 0x1EA5, 0x00E10306: 0x1EAF, 0x00E20300: 0x1EA7, 0x00E20301: 0x1EA5, 0x00E20303: 0x1EAB,
	0x00E20309: 0x1EA9, 0x00E20323: 0x1EAD, 0x00E30302: 0x1EAB, 0x00E30306: 0x1EB5, 0x00E80302: 0x1EC1, 0x00E90302: 0x1EBF,
	0x00EA0300: 0x1EC1, 0x00EA0301: 0x1EBF, 0x00EA0303: 0x1EC5, 0x00EA0309: 0x1EC3, 0x00EA0323: 0x1EC7, 0x00F20302: 0x1ED3,
	0x00F2031B: 0x1EDD, 0x00F30302: 0x1ED1, 0x00F3031B: 0x1EDB, 0x00F40300: 0x1ED3, 0x00F40301: 0x1ED1, 0x00F40303: 0x1ED7,
	0x00F40309: 0x1ED5, 0x00F40323: 0x1ED9, 0x00F50302: 0x1ED7, 0x00F5031B: 0x1EE1, 0x00F9031B: 0x1EEB, 0x00FA031B: 0x1EE9,
	0x01020300: 0x1EB0, 0x01020301: 0x1EAE, 0x01020303: 0x1EB4, 0x01020309: 0x1EB2, 0x01020323: 0x1EB6, 0x01030300: 0x1EB1,
	0x01030301: 0x1EAF, 0x01030303: 0x1EB5, 0x01030309: 0x1EB3, 0x01030323: 0x1EB7, 0x0168031B: 0x1EEE, 0x0169031B: 0x1EEF,
	0x01A00300: 0x1EDC, 0x01A00301: 0x1EDA, 0x01A00303: 0x1EE0, 0x01A00309: 0x1EDE, 0x01A00323: 0x1EE2, 0x01A10300: 0x1EDD,
	0x01A10301: 0x1EDB, 0x01A10303: 0x1EE1, 0x01A10309: 0x1EDF, 0x01A10323: 0x1EE3, 0x01AF0300: 0x1EEA, 0x01AF0301: 0x1EE8,
	0x01AF0303: 0x1EEE, 0x01AF0309: 0x1EEC, 0x01AF0323: 0x1EF0, 0x01B00300: 0x1EEB, 0x01B00301: 0x1EE9, 0x01B00303: 0x1EEF,
	0x01B00309: 0x1EED, 0x01B00323: 0x1EF1, 0x1EA00302: 0x1EAC, 0x1EA00306: 0x1EB6, 0x1EA10302: 0x1EAD, 0x1EA10306: 0x1EB7,
	0x1EA20302: 0x1EA8, 0x1EA20306: 0x1EB2, 0x1EA30302: 0x1EA9, 0x1EA30306: 0x1EB3, 0x1EB80302: 0x1EC6, 0x1EB90302: 0x1EC7,
	0x1EBA0302: 0x1EC2, 0x1EBB0302: 0x1EC3, 0x1EBC0302: 0x1EC4, 0x1EBD0302: 0x1EC5, 0x1ECC0302: 0x1ED8, 0x1ECC031B: 0x1EE2,
	0x1ECD0302: 0x1ED9, 0x1ECD031B: 0x1EE3, 0x1ECE0302: 0x1ED4, 0x1ECE031B: 0x1EDE, 0x1ECF0302: 0x1ED5, 0x1ECF031B: 0x1EDF,
	0x1EE4031B: 0x1EF0, 0x1EE5031B: 0x1EF1, 0x1EE6031B: 0x1EEC, 0x1EE7031B: 0x1EED,
}

# All 67 lowercase non-ASCII Vietnamese letters (66 accented vowels + đ) folded to ASCII base.
const _VI_FOLD_MAP: Dictionary = {
	"à": "a", "á": "a", "ạ": "a", "ả": "a", "ã": "a",
	"â": "a", "ầ": "a", "ấ": "a", "ậ": "a", "ẩ": "a", "ẫ": "a",
	"ă": "a", "ằ": "a", "ắ": "a", "ặ": "a", "ẳ": "a", "ẵ": "a",
	"è": "e", "é": "e", "ẹ": "e", "ẻ": "e", "ẽ": "e",
	"ê": "e", "ề": "e", "ế": "e", "ệ": "e", "ể": "e", "ễ": "e",
	"ì": "i", "í": "i", "ị": "i", "ỉ": "i", "ĩ": "i",
	"ò": "o", "ó": "o", "ọ": "o", "ỏ": "o", "õ": "o",
	"ô": "o", "ồ": "o", "ố": "o", "ộ": "o", "ổ": "o", "ỗ": "o",
	"ơ": "o", "ờ": "o", "ớ": "o", "ợ": "o", "ở": "o", "ỡ": "o",
	"ù": "u", "ú": "u", "ụ": "u", "ủ": "u", "ũ": "u",
	"ư": "u", "ừ": "u", "ứ": "u", "ự": "u", "ử": "u", "ữ": "u",
	"ỳ": "y", "ý": "y", "ỵ": "y", "ỷ": "y", "ỹ": "y",
	"đ": "d",
}

# 22 Windows DOS reserved device stems (case-insensitive before any ".").
const _WINDOWS_RESERVED: Dictionary = {
	"con": true, "prn": true, "aux": true, "nul": true,
	"com1": true, "com2": true, "com3": true, "com4": true, "com5": true,
	"com6": true, "com7": true, "com8": true, "com9": true,
	"lpt1": true, "lpt2": true, "lpt3": true, "lpt4": true, "lpt5": true,
	"lpt6": true, "lpt7": true, "lpt8": true, "lpt9": true,
}


## Canonicalizes decomposed UTF-8 NFD Vietnamese (and common Latin) combining sequences in
## [param s] into Unicode NFC. Handles single-mark and two-mark combinations (circumflex, breve,
## horn + grave, acute, tilde, hook above, dot below) in canonical or reversed combining order.
## Idempotent; returns ASCII, already-NFC, and CJK strings unchanged via an O(n) fast path.
static func to_nfc(s: String) -> String:
	var n: int = s.length()
	if n == 0:
		return s
	var has_combining: bool = false
	for i in n:
		if _is_combining(s.unicode_at(i)):
			has_combining = true
			break
	if not has_combining:
		return s
	var parts := PackedStringArray()
	var i: int = 0
	while i < n:
		var ch: int = s.unicode_at(i)
		if _is_combining(ch):
			var orphan: Array[int] = []
			while i < n and _is_combining(s.unicode_at(i)):
				orphan.append(_normalize_mark(s.unicode_at(i)))
				i += 1
			_sort_marks_by_ccc(orphan)
			for m in orphan:
				parts.append(String.chr(m))
			continue
		var start_idx: int = i
		i += 1
		if i >= n or not _is_combining(s.unicode_at(i)):
			parts.append(s[start_idx])
			continue
		var marks: Array[int] = []
		while i < n and _is_combining(s.unicode_at(i)):
			marks.append(_normalize_mark(s.unicode_at(i)))
			i += 1
		_sort_marks_by_ccc(marks)
		var starter: int = ch
		var uncomposed: Array[int] = []
		var last_ccc: int = 0
		for m in marks:
			var c: int = _ccc(m)
			var key: int = (starter << 16) | m
			if (last_ccc == 0 or last_ccc < c) and _COMPOSE.has(key):
				starter = int(_COMPOSE[key])
			else:
				uncomposed.append(m)
				last_ccc = c
		parts.append(String.chr(starter))
		for m in uncomposed:
			parts.append(String.chr(m))
	return "".join(parts)


## Returns [param s] canonicalized to NFC, lowercased, with all 67 Vietnamese non-ASCII letters
## folded to their ASCII base and any residual combining marks stripped. Uses an O(n) ASCII fast
## path and matches [code]WorldDB.fold()[/code] on precomposed inputs.
static func fold(s: String) -> String:
	var n: int = s.length()
	if n == 0:
		return ""
	var ascii_only: bool = true
	for i in n:
		if s.unicode_at(i) >= 0x80:
			ascii_only = false
			break
	if ascii_only:
		return s.to_lower()
	var lower: String = to_nfc(s).to_lower()
	var ln: int = lower.length()
	var parts := PackedStringArray()
	parts.resize(ln)
	var out_len: int = 0
	for i in ln:
		var cp: int = lower.unicode_at(i)
		if cp < 0x80:
			parts[out_len] = lower[i]
			out_len += 1
		elif _is_combining(cp):
			continue
		else:
			var ch: String = lower[i]
			parts[out_len] = str(_VI_FOLD_MAP.get(ch, ch))
			out_len += 1
	if out_len != ln:
		parts.resize(out_len)
	return "".join(parts)


## Returns true if [param stem] (inspecting the portion before any [code]"."[/code],
## case-insensitively) matches one of the 22 Windows DOS reserved device names
## ([code]CON[/code], [code]PRN[/code], [code]AUX[/code], [code]NUL[/code],
## [code]COM1[/code]–[code]COM9[/code], [code]LPT1[/code]–[code]LPT9[/code]).
static func is_windows_reserved(stem: String) -> bool:
	if stem.is_empty():
		return false
	var head: String = stem.get_slice(".", 0).to_lower()
	return _WINDOWS_RESERVED.has(head)


## Normalizes [param raw] into a safe, cross-platform ASCII save slot filename stem of at most
## [code]maxi(16, max_bytes)[/code] UTF-8 bytes. Folds Vietnamese diacritics, strips ASCII control
## characters, collapses non-[code][a-z0-9][/code] runs to a single [code]"_"[/code], disambiguates
## non-ASCII inputs whose folded ASCII alnum is empty (e.g., CJK names) into deterministic
## [code]"save_<8hex>"[/code] using 32-bit FNV-1a over [code]to_nfc(raw)[/code] (Owned Warning W9),
## falls back empty/ASCII-punctuation/dot-only stems to [code]"save"[/code], truncates and trims
## trailing [code]"_"[/code], and prefixes [code]"slot_"[/code] if the resulting stem is a Windows
## reserved device name.
static func safe_slot_stem(raw: String, max_bytes: int = DEFAULT_SLOT_MAX_BYTES) -> String:
	return _safe_slot_stem_with_cap(raw, maxi(MIN_SLOT_MAX_BYTES, max_bytes))


static func _safe_slot_stem_with_cap(raw: String, cap: int) -> String:
	var folded: String = fold(raw)
	var parts := PackedStringArray()
	var prev_sep: bool = false
	var has_non_ascii: bool = false
	for i in folded.length():
		var cp: int = folded.unicode_at(i)
		if cp <= 0x1F or cp == 0x7F:
			continue
		if cp >= 0x80:
			has_non_ascii = true
		var is_alnum: bool = (cp >= 0x61 and cp <= 0x7A) or (cp >= 0x30 and cp <= 0x39)
		if is_alnum:
			parts.append(folded[i])
			prev_sep = false
		elif not prev_sep and not parts.is_empty():
			parts.append("_")
			prev_sep = true
	var stem: String = "".join(parts)
	while stem.ends_with("_"):
		stem = stem.substr(0, stem.length() - 1)
	if stem.is_empty() or stem == "." or stem == "..":
		if has_non_ascii:
			stem = "%s_%08x" % [DEFAULT_SLOT_STEM, _fnv1a_32_utf8(to_nfc(raw))]
		else:
			stem = DEFAULT_SLOT_STEM
	if cap > 0 and stem.to_utf8_buffer().size() > cap:
		stem = stem.substr(0, cap)
	while stem.ends_with("_"):
		stem = stem.substr(0, stem.length() - 1)
	if stem.is_empty() or stem == "." or stem == "..":
		stem = DEFAULT_SLOT_STEM
	if is_windows_reserved(stem):
		stem = RESERVED_SLOT_PREFIX + stem
	return stem


# Pure-GDScript 32-bit FNV-1a over UTF-8 bytes (matches RngUtils.stable_hash() with zero external imports).
static func _fnv1a_32_utf8(s: String) -> int:
	var h: int = 2166136261
	for b in s.to_utf8_buffer():
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	return h


static func _is_combining(cp: int) -> bool:
	return cp >= _COMB_START and cp <= _COMB_END and cp != _COMBINING_GRAPHEME_JOINER


static func _normalize_mark(cp: int) -> int:
	if cp == 0x0340:
		return 0x0300
	if cp == 0x0341:
		return 0x0301
	return cp


static func _ccc(cp: int) -> int:
	return int(_CCC_NON_230.get(cp, 230))


# Stable in-place insertion sort of combining marks by Unicode Canonical Combining Class.
static func _sort_marks_by_ccc(marks: Array[int]) -> void:
	for j in range(1, marks.size()):
		var key: int = marks[j]
		var key_ccc: int = _ccc(key)
		var k: int = j - 1
		while k >= 0 and _ccc(marks[k]) > key_ccc:
			marks[k + 1] = marks[k]
			k -= 1
		marks[k + 1] = key
