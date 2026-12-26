//! Unicode text normalization, Vietnamese diacritic folding, and safe save slot stems.
//!
//! Matches Godot's `src/core/text_norm.gd` (`TextNorm`) exactly, including
//! canonical combining order for U+0300..U+036F (excluding U+034F CGJ),
//! U+0340/U+0341 normalization, the 67 lowercase Vietnamese fold entries,
//! the 22 Windows DOS reserved device stems, and 32-bit FNV-1a fallback stems.

use unicode_normalization::UnicodeNormalization;

use crate::rng::fnv1a_32_str;

/// Default maximum UTF-8 byte length for a normalized save slot filename stem.
pub const DEFAULT_SLOT_MAX_BYTES: usize = 64;
/// Lower clamp for [`safe_slot_stem`] byte cap so `"slot_" + reserved` always fits.
pub const MIN_SLOT_MAX_BYTES: usize = 16;
/// Fallback stem returned when sanitization leaves an empty or dot-only string.
pub const DEFAULT_SLOT_STEM: &str = "save";
/// Prefix prepended to Windows DOS reserved device stems after folding and truncation.
pub const RESERVED_SLOT_PREFIX: &str = "slot_";

const COMB_START: u32 = 0x0300;
const COMB_END: u32 = 0x036F;
const COMBINING_GRAPHEME_JOINER: u32 = 0x034F;

/// Canonical Combining Classes (UAX #15) for non-230 combining marks in `U+0300..=U+036F`.
const CCC_NON_230: &[(u32, u8)] = &[
    (0x0315, 232),
    (0x0316, 220),
    (0x0317, 220),
    (0x0318, 220),
    (0x0319, 220),
    (0x031A, 232),
    (0x031B, 216),
    (0x031C, 220),
    (0x031D, 220),
    (0x031E, 220),
    (0x031F, 220),
    (0x0320, 220),
    (0x0321, 202),
    (0x0322, 202),
    (0x0323, 220),
    (0x0324, 220),
    (0x0325, 220),
    (0x0326, 220),
    (0x0327, 202),
    (0x0328, 202),
    (0x0329, 220),
    (0x032A, 220),
    (0x032B, 220),
    (0x032C, 220),
    (0x032D, 220),
    (0x032E, 220),
    (0x032F, 220),
    (0x0330, 220),
    (0x0331, 220),
    (0x0332, 220),
    (0x0333, 220),
    (0x0334, 1),
    (0x0335, 1),
    (0x0336, 1),
    (0x0337, 1),
    (0x0338, 1),
    (0x0339, 220),
    (0x033A, 220),
    (0x033B, 220),
    (0x033C, 220),
    (0x0345, 240),
    (0x0347, 220),
    (0x0348, 220),
    (0x0349, 220),
    (0x034D, 220),
    (0x034E, 220),
    (0x0353, 220),
    (0x0354, 220),
    (0x0355, 220),
    (0x0356, 220),
    (0x0358, 232),
    (0x0359, 220),
    (0x035A, 220),
    (0x035C, 233),
    (0x035D, 234),
    (0x035E, 234),
    (0x035F, 233),
    (0x0360, 234),
    (0x0361, 234),
    (0x0362, 233),
];

/// Sorted composition pairs `((starter_cp << 16) | mark_cp, composed_cp)` matching `text_norm.gd`.
const COMPOSE: &[(u32, u32)] = &[
    (0x0041_0300, 0x00C0),
    (0x0041_0301, 0x00C1),
    (0x0041_0302, 0x00C2),
    (0x0041_0303, 0x00C3),
    (0x0041_0304, 0x0100),
    (0x0041_0306, 0x0102),
    (0x0041_0308, 0x00C4),
    (0x0041_0309, 0x1EA2),
    (0x0041_030A, 0x00C5),
    (0x0041_030C, 0x01CD),
    (0x0041_0323, 0x1EA0),
    (0x0043_0327, 0x00C7),
    (0x0045_0300, 0x00C8),
    (0x0045_0301, 0x00C9),
    (0x0045_0302, 0x00CA),
    (0x0045_0303, 0x1EBC),
    (0x0045_0304, 0x0112),
    (0x0045_0306, 0x0114),
    (0x0045_0308, 0x00CB),
    (0x0045_0309, 0x1EBA),
    (0x0045_030C, 0x011A),
    (0x0045_0323, 0x1EB8),
    (0x0049_0300, 0x00CC),
    (0x0049_0301, 0x00CD),
    (0x0049_0302, 0x00CE),
    (0x0049_0303, 0x0128),
    (0x0049_0304, 0x012A),
    (0x0049_0306, 0x012C),
    (0x0049_0308, 0x00CF),
    (0x0049_0309, 0x1EC8),
    (0x0049_030C, 0x01CF),
    (0x0049_0323, 0x1ECA),
    (0x004E_0303, 0x00D1),
    (0x004F_0300, 0x00D2),
    (0x004F_0301, 0x00D3),
    (0x004F_0302, 0x00D4),
    (0x004F_0303, 0x00D5),
    (0x004F_0304, 0x014C),
    (0x004F_0306, 0x014E),
    (0x004F_0308, 0x00D6),
    (0x004F_0309, 0x1ECE),
    (0x004F_030C, 0x01D1),
    (0x004F_031B, 0x01A0),
    (0x004F_0323, 0x1ECC),
    (0x0055_0300, 0x00D9),
    (0x0055_0301, 0x00DA),
    (0x0055_0302, 0x00DB),
    (0x0055_0303, 0x0168),
    (0x0055_0304, 0x016A),
    (0x0055_0306, 0x016C),
    (0x0055_0308, 0x00DC),
    (0x0055_0309, 0x1EE6),
    (0x0055_030C, 0x01D3),
    (0x0055_031B, 0x01AF),
    (0x0055_0323, 0x1EE4),
    (0x0059_0300, 0x1EF2),
    (0x0059_0301, 0x00DD),
    (0x0059_0302, 0x0176),
    (0x0059_0303, 0x1EF8),
    (0x0059_0308, 0x0178),
    (0x0059_0309, 0x1EF6),
    (0x0059_0323, 0x1EF4),
    (0x0061_0300, 0x00E0),
    (0x0061_0301, 0x00E1),
    (0x0061_0302, 0x00E2),
    (0x0061_0303, 0x00E3),
    (0x0061_0304, 0x0101),
    (0x0061_0306, 0x0103),
    (0x0061_0308, 0x00E4),
    (0x0061_0309, 0x1EA3),
    (0x0061_030A, 0x00E5),
    (0x0061_030C, 0x01CE),
    (0x0061_0323, 0x1EA1),
    (0x0063_0327, 0x00E7),
    (0x0065_0300, 0x00E8),
    (0x0065_0301, 0x00E9),
    (0x0065_0302, 0x00EA),
    (0x0065_0303, 0x1EBD),
    (0x0065_0304, 0x0113),
    (0x0065_0306, 0x0115),
    (0x0065_0308, 0x00EB),
    (0x0065_0309, 0x1EBB),
    (0x0065_030C, 0x011B),
    (0x0065_0323, 0x1EB9),
    (0x0069_0300, 0x00EC),
    (0x0069_0301, 0x00ED),
    (0x0069_0302, 0x00EE),
    (0x0069_0303, 0x0129),
    (0x0069_0304, 0x012B),
    (0x0069_0306, 0x012D),
    (0x0069_0308, 0x00EF),
    (0x0069_0309, 0x1EC9),
    (0x0069_030C, 0x01D0),
    (0x0069_0323, 0x1ECB),
    (0x006E_0303, 0x00F1),
    (0x006F_0300, 0x00F2),
    (0x006F_0301, 0x00F3),
    (0x006F_0302, 0x00F4),
    (0x006F_0303, 0x00F5),
    (0x006F_0304, 0x014D),
    (0x006F_0306, 0x014F),
    (0x006F_0308, 0x00F6),
    (0x006F_0309, 0x1ECF),
    (0x006F_030C, 0x01D2),
    (0x006F_031B, 0x01A1),
    (0x006F_0323, 0x1ECD),
    (0x0075_0300, 0x00F9),
    (0x0075_0301, 0x00FA),
    (0x0075_0302, 0x00FB),
    (0x0075_0303, 0x0169),
    (0x0075_0304, 0x016B),
    (0x0075_0306, 0x016D),
    (0x0075_0308, 0x00FC),
    (0x0075_0309, 0x1EE7),
    (0x0075_030C, 0x01D4),
    (0x0075_031B, 0x01B0),
    (0x0075_0323, 0x1EE5),
    (0x0079_0300, 0x1EF3),
    (0x0079_0301, 0x00FD),
    (0x0079_0302, 0x0177),
    (0x0079_0303, 0x1EF9),
    (0x0079_0308, 0x00FF),
    (0x0079_0309, 0x1EF7),
    (0x0079_0323, 0x1EF5),
    (0x00C0_0302, 0x1EA6),
    (0x00C0_0306, 0x1EB0),
    (0x00C1_0302, 0x1EA4),
    (0x00C1_0306, 0x1EAE),
    (0x00C2_0300, 0x1EA6),
    (0x00C2_0301, 0x1EA4),
    (0x00C2_0303, 0x1EAA),
    (0x00C2_0309, 0x1EA8),
    (0x00C2_0323, 0x1EAC),
    (0x00C3_0302, 0x1EAA),
    (0x00C3_0306, 0x1EB4),
    (0x00C8_0302, 0x1EC0),
    (0x00C9_0302, 0x1EBE),
    (0x00CA_0300, 0x1EC0),
    (0x00CA_0301, 0x1EBE),
    (0x00CA_0303, 0x1EC4),
    (0x00CA_0309, 0x1EC2),
    (0x00CA_0323, 0x1EC6),
    (0x00D2_0302, 0x1ED2),
    (0x00D2_031B, 0x1EDC),
    (0x00D3_0302, 0x1ED0),
    (0x00D3_031B, 0x1EDA),
    (0x00D4_0300, 0x1ED2),
    (0x00D4_0301, 0x1ED0),
    (0x00D4_0303, 0x1ED6),
    (0x00D4_0309, 0x1ED4),
    (0x00D4_0323, 0x1ED8),
    (0x00D5_0302, 0x1ED6),
    (0x00D5_031B, 0x1EE0),
    (0x00D9_031B, 0x1EEA),
    (0x00DA_031B, 0x1EE8),
    (0x00E0_0302, 0x1EA7),
    (0x00E0_0306, 0x1EB1),
    (0x00E1_0302, 0x1EA5),
    (0x00E1_0306, 0x1EAF),
    (0x00E2_0300, 0x1EA7),
    (0x00E2_0301, 0x1EA5),
    (0x00E2_0303, 0x1EAB),
    (0x00E2_0309, 0x1EA9),
    (0x00E2_0323, 0x1EAD),
    (0x00E3_0302, 0x1EAB),
    (0x00E3_0306, 0x1EB5),
    (0x00E8_0302, 0x1EC1),
    (0x00E9_0302, 0x1EBF),
    (0x00EA_0300, 0x1EC1),
    (0x00EA_0301, 0x1EBF),
    (0x00EA_0303, 0x1EC5),
    (0x00EA_0309, 0x1EC3),
    (0x00EA_0323, 0x1EC7),
    (0x00F2_0302, 0x1ED3),
    (0x00F2_031B, 0x1EDD),
    (0x00F3_0302, 0x1ED1),
    (0x00F3_031B, 0x1EDB),
    (0x00F4_0300, 0x1ED3),
    (0x00F4_0301, 0x1ED1),
    (0x00F4_0303, 0x1ED7),
    (0x00F4_0309, 0x1ED5),
    (0x00F4_0323, 0x1ED9),
    (0x00F5_0302, 0x1ED7),
    (0x00F5_031B, 0x1EE1),
    (0x00F9_031B, 0x1EEB),
    (0x00FA_031B, 0x1EE9),
    (0x0102_0300, 0x1EB0),
    (0x0102_0301, 0x1EAE),
    (0x0102_0303, 0x1EB4),
    (0x0102_0309, 0x1EB2),
    (0x0102_0323, 0x1EB6),
    (0x0103_0300, 0x1EB1),
    (0x0103_0301, 0x1EAF),
    (0x0103_0303, 0x1EB5),
    (0x0103_0309, 0x1EB3),
    (0x0103_0323, 0x1EB7),
    (0x0168_031B, 0x1EEE),
    (0x0169_031B, 0x1EEF),
    (0x01A0_0300, 0x1EDC),
    (0x01A0_0301, 0x1EDA),
    (0x01A0_0303, 0x1EE0),
    (0x01A0_0309, 0x1EDE),
    (0x01A0_0323, 0x1EE2),
    (0x01A1_0300, 0x1EDD),
    (0x01A1_0301, 0x1EDB),
    (0x01A1_0303, 0x1EE1),
    (0x01A1_0309, 0x1EDF),
    (0x01A1_0323, 0x1EE3),
    (0x01AF_0300, 0x1EEA),
    (0x01AF_0301, 0x1EE8),
    (0x01AF_0303, 0x1EEE),
    (0x01AF_0309, 0x1EEC),
    (0x01AF_0323, 0x1EF0),
    (0x01B0_0300, 0x1EEB),
    (0x01B0_0301, 0x1EE9),
    (0x01B0_0303, 0x1EEF),
    (0x01B0_0309, 0x1EED),
    (0x01B0_0323, 0x1EF1),
    (0x1EA0_0302, 0x1EAC),
    (0x1EA0_0306, 0x1EB6),
    (0x1EA1_0302, 0x1EAD),
    (0x1EA1_0306, 0x1EB7),
    (0x1EA2_0302, 0x1EA8),
    (0x1EA2_0306, 0x1EB2),
    (0x1EA3_0302, 0x1EA9),
    (0x1EA3_0306, 0x1EB3),
    (0x1EB8_0302, 0x1EC6),
    (0x1EB9_0302, 0x1EC7),
    (0x1EBA_0302, 0x1EC2),
    (0x1EBB_0302, 0x1EC3),
    (0x1EBC_0302, 0x1EC4),
    (0x1EBD_0302, 0x1EC5),
    (0x1ECC_0302, 0x1ED8),
    (0x1ECC_031B, 0x1EE2),
    (0x1ECD_0302, 0x1ED9),
    (0x1ECD_031B, 0x1EE3),
    (0x1ECE_0302, 0x1ED4),
    (0x1ECE_031B, 0x1EDE),
    (0x1ECF_0302, 0x1ED5),
    (0x1ECF_031B, 0x1EDF),
    (0x1EE4_031B, 0x1EF0),
    (0x1EE5_031B, 0x1EF1),
    (0x1EE6_031B, 0x1EEC),
    (0x1EE7_031B, 0x1EED),
];

/// All 67 lowercase non-ASCII Vietnamese letters folded to ASCII base.
const VI_FOLD_MAP: &[(char, char)] = &[
    ('à', 'a'),
    ('á', 'a'),
    ('â', 'a'),
    ('ã', 'a'),
    ('è', 'e'),
    ('é', 'e'),
    ('ê', 'e'),
    ('ì', 'i'),
    ('í', 'i'),
    ('ò', 'o'),
    ('ó', 'o'),
    ('ô', 'o'),
    ('õ', 'o'),
    ('ù', 'u'),
    ('ú', 'u'),
    ('ý', 'y'),
    ('ă', 'a'),
    ('đ', 'd'),
    ('ĩ', 'i'),
    ('ũ', 'u'),
    ('ơ', 'o'),
    ('ư', 'u'),
    ('ạ', 'a'),
    ('ả', 'a'),
    ('ấ', 'a'),
    ('ầ', 'a'),
    ('ẩ', 'a'),
    ('ẫ', 'a'),
    ('ậ', 'a'),
    ('ắ', 'a'),
    ('ằ', 'a'),
    ('ẳ', 'a'),
    ('ẵ', 'a'),
    ('ặ', 'a'),
    ('ẹ', 'e'),
    ('ẻ', 'e'),
    ('ẽ', 'e'),
    ('ế', 'e'),
    ('ề', 'e'),
    ('ể', 'e'),
    ('ễ', 'e'),
    ('ệ', 'e'),
    ('ỉ', 'i'),
    ('ị', 'i'),
    ('ọ', 'o'),
    ('ỏ', 'o'),
    ('ố', 'o'),
    ('ồ', 'o'),
    ('ổ', 'o'),
    ('ỗ', 'o'),
    ('ộ', 'o'),
    ('ớ', 'o'),
    ('ờ', 'o'),
    ('ở', 'o'),
    ('ỡ', 'o'),
    ('ợ', 'o'),
    ('ụ', 'u'),
    ('ủ', 'u'),
    ('ứ', 'u'),
    ('ừ', 'u'),
    ('ử', 'u'),
    ('ữ', 'u'),
    ('ự', 'u'),
    ('ỳ', 'y'),
    ('ỵ', 'y'),
    ('ỷ', 'y'),
    ('ỹ', 'y'),
];

/// The 22 Windows DOS reserved device stems (lowercase).
const WINDOWS_RESERVED: &[&str] = &[
    "con", "prn", "aux", "nul", "com1", "com2", "com3", "com4", "com5", "com6", "com7", "com8",
    "com9", "lpt1", "lpt2", "lpt3", "lpt4", "lpt5", "lpt6", "lpt7", "lpt8", "lpt9",
];

fn is_combining(cp: u32) -> bool {
    (COMB_START..=COMB_END).contains(&cp) && cp != COMBINING_GRAPHEME_JOINER
}

fn normalize_mark(cp: u32) -> u32 {
    match cp {
        0x0340 => 0x0300,
        0x0341 => 0x0301,
        _ => cp,
    }
}

fn ccc(cp: u32) -> u8 {
    CCC_NON_230
        .binary_search_by_key(&cp, |&(k, _)| k)
        .map_or(230, |idx| CCC_NON_230[idx].1)
}

fn compose_pair(starter: u32, mark: u32) -> Option<u32> {
    if starter > 0xFFFF || mark > 0xFFFF {
        return None;
    }
    let key = (starter << 16) | mark;
    COMPOSE
        .binary_search_by_key(&key, |&(k, _)| k)
        .ok()
        .map(|idx| COMPOSE[idx].1)
}

fn fold_vi_char(ch: char) -> char {
    VI_FOLD_MAP
        .binary_search_by_key(&ch, |&(k, _)| k)
        .map_or(ch, |idx| VI_FOLD_MAP[idx].1)
}

fn push_cp(out: &mut String, cp: u32) {
    if let Some(ch) = char::from_u32(cp) {
        out.push(ch);
    }
}

/// Returns `input` normalized with full Unicode NFC via `unicode-normalization`.
#[must_use]
pub fn nfc(input: &str) -> String {
    input.nfc().collect()
}

/// Canonicalizes decomposed Vietnamese (and common Latin) combining sequences,
/// matching Godot's `TextNorm.to_nfc` exactly (including `U+0340`/`U+0341` and
/// leaving `U+034F` CGJ outside the combining window).
#[must_use]
pub fn to_nfc(input: &str) -> String {
    if input.is_empty() {
        return String::new();
    }
    let chars: Vec<char> = input.chars().collect();
    if !chars.iter().any(|&c| is_combining(c as u32)) {
        return input.to_owned();
    }

    let mut out = String::with_capacity(input.len());
    let mut i = 0;
    let mut marks = Vec::new();

    while i < chars.len() {
        let ch = chars[i] as u32;
        if is_combining(ch) {
            marks.clear();
            while i < chars.len() && is_combining(chars[i] as u32) {
                marks.push(normalize_mark(chars[i] as u32));
                i += 1;
            }
            marks.sort_by_key(|&m| ccc(m));
            for &m in &marks {
                push_cp(&mut out, m);
            }
            continue;
        }

        i += 1;
        if i >= chars.len() || !is_combining(chars[i] as u32) {
            push_cp(&mut out, ch);
            continue;
        }

        marks.clear();
        while i < chars.len() && is_combining(chars[i] as u32) {
            marks.push(normalize_mark(chars[i] as u32));
            i += 1;
        }
        marks.sort_by_key(|&m| ccc(m));

        let mut starter = ch;
        let mut uncomposed = Vec::new();
        let mut last_ccc = 0u8;
        for &m in &marks {
            let mark_ccc = ccc(m);
            if (last_ccc == 0 || last_ccc < mark_ccc)
                && let Some(composed) = compose_pair(starter, m)
            {
                starter = composed;
            } else {
                uncomposed.push(m);
                last_ccc = mark_ccc;
            }
        }
        push_cp(&mut out, starter);
        for m in uncomposed {
            push_cp(&mut out, m);
        }
    }

    out
}

/// Canonicalizes `input` with [`to_nfc`], lowercases it, strips combining marks
/// in `U+0300..=U+036F` (excluding `U+034F`), and folds all 67 Vietnamese letters
/// (including `đ`/`Đ` -> `d`) to ASCII base characters.
#[must_use]
pub fn fold(input: &str) -> String {
    if input.is_empty() {
        return String::new();
    }
    if input.is_ascii() {
        return input.to_ascii_lowercase();
    }

    let lower = to_nfc(input).to_lowercase();
    let mut out = String::with_capacity(lower.len());
    for ch in lower.chars() {
        let cp = ch as u32;
        if cp < 0x80 {
            out.push(ch);
        } else if is_combining(cp) {
            continue;
        } else {
            out.push(fold_vi_char(ch));
        }
    }
    out
}

/// Returns `true` if `stem` (portion before the first `'.'`, case-insensitive)
/// matches one of the 22 Windows DOS reserved device names.
#[must_use]
pub fn is_windows_reserved(stem: &str) -> bool {
    if stem.is_empty() {
        return false;
    }
    let head = stem.split('.').next().unwrap_or("").to_lowercase();
    WINDOWS_RESERVED.contains(&head.as_str())
}

/// Normalizes `raw` into a safe ASCII save slot stem using [`DEFAULT_SLOT_MAX_BYTES`].
#[must_use]
pub fn safe_slot_stem_default(raw: &str) -> String {
    safe_slot_stem(raw, DEFAULT_SLOT_MAX_BYTES)
}

/// Normalizes `raw` into a safe, cross-platform ASCII save slot filename stem of
/// at most `max_bytes.max(MIN_SLOT_MAX_BYTES)` bytes, matching `TextNorm.safe_slot_stem`.
#[must_use]
pub fn safe_slot_stem(raw: &str, max_bytes: usize) -> String {
    let cap = max_bytes.max(MIN_SLOT_MAX_BYTES);
    let folded = fold(raw);
    let mut stem = String::new();
    let mut prev_sep = false;
    let mut has_non_ascii = false;

    for ch in folded.chars() {
        let cp = ch as u32;
        if cp <= 0x1F || cp == 0x7F {
            continue;
        }
        if cp >= 0x80 {
            has_non_ascii = true;
        }
        let is_alnum = ch.is_ascii_lowercase() || ch.is_ascii_digit();
        if is_alnum {
            stem.push(ch);
            prev_sep = false;
        } else if !prev_sep && !stem.is_empty() {
            stem.push('_');
            prev_sep = true;
        }
    }

    while stem.ends_with('_') {
        stem.pop();
    }
    if stem.is_empty() || stem == "." || stem == ".." {
        if has_non_ascii {
            stem = format!("{DEFAULT_SLOT_STEM}_{:08x}", fnv1a_32_str(&to_nfc(raw)));
        } else {
            stem = DEFAULT_SLOT_STEM.to_owned();
        }
    }
    if cap > 0 && stem.len() > cap {
        stem.truncate(cap);
    }
    while stem.ends_with('_') {
        stem.pop();
    }
    if stem.is_empty() || stem == "." || stem == ".." {
        stem = DEFAULT_SLOT_STEM.to_owned();
    }
    if is_windows_reserved(&stem) {
        stem = format!("{RESERVED_SLOT_PREFIX}{stem}");
    }
    stem
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn basic_vietnamese_and_reserved_names() {
        assert_eq!(fold("Đạo Đồ"), "dao do");
        assert_eq!(safe_slot_stem("Còn", 64), "slot_con");
        assert_eq!(safe_slot_stem("万道长生", 64), "save_bbc3e254");
    }

    #[test]
    fn non_bmp_starters_do_not_collide_in_compose_pair() {
        assert_eq!(to_nfc("\u{20041}\u{0300}"), "\u{20041}\u{0300}");
        assert_eq!(to_nfc("\u{10041}\u{0300}"), "\u{10041}\u{0300}");
        assert_eq!(fold("\u{20041}\u{0300}"), "\u{20041}");
    }
}
