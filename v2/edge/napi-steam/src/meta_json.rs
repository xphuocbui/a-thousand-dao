//! Zero-dependency structural RFC 8259 validator for uncompressed `TTD2` save metadata JSON.

use std::collections::BTreeSet;

const MAX_META_JSON_DEPTH: usize = 32;
const EXPECTED_SCHEMA_VERSION: u64 = 1;

struct JsonParser<'a> {
    bytes: &'a [u8],
    pos: usize,
}

impl<'a> JsonParser<'a> {
    fn new(bytes: &'a [u8]) -> Self {
        Self { bytes, pos: 0 }
    }

    fn peek(&self) -> Option<u8> {
        self.bytes.get(self.pos).copied()
    }

    fn skip_ws(&mut self) {
        while let Some(b) = self.peek() {
            if matches!(b, b' ' | b'\t' | b'\r' | b'\n') {
                self.pos += 1;
            } else {
                break;
            }
        }
    }

    fn consume(&mut self, expected: u8) -> bool {
        if self.peek() == Some(expected) {
            self.pos += 1;
            true
        } else {
            false
        }
    }

    fn parse_literal(&mut self, lit: &[u8]) -> bool {
        let end = self.pos.saturating_add(lit.len());
        if self.bytes.get(self.pos..end) == Some(lit) {
            self.pos = end;
            true
        } else {
            false
        }
    }

    fn parse_hex4_value(&mut self) -> Option<u16> {
        let mut val = 0u16;
        for _ in 0..4 {
            let digit = match self.peek()? {
                b @ b'0'..=b'9' => u16::from(b - b'0'),
                b @ b'a'..=b'f' => u16::from(b - b'a' + 10),
                b @ b'A'..=b'F' => u16::from(b - b'A' + 10),
                _ => return None,
            };
            val = (val << 4) | digit;
            self.pos += 1;
        }
        Some(val)
    }

    fn unescape_json_string(raw: &[u8]) -> Option<String> {
        let mut out = String::with_capacity(raw.len());
        let mut i = 0usize;
        while i < raw.len() {
            let b = raw[i];
            if b != b'\\' {
                let start = i;
                while i < raw.len() && raw[i] != b'\\' {
                    i += 1;
                }
                out.push_str(std::str::from_utf8(raw.get(start..i)?).ok()?);
                continue;
            }
            i += 1;
            let esc = *raw.get(i)?;
            i += 1;
            match esc {
                b'"' => out.push('"'),
                b'\\' => out.push('\\'),
                b'/' => out.push('/'),
                b'b' => out.push('\u{0008}'),
                b'f' => out.push('\u{000C}'),
                b'n' => out.push('\n'),
                b'r' => out.push('\r'),
                b't' => out.push('\t'),
                b'u' => {
                    let mut p = JsonParser { bytes: raw, pos: i };
                    let u1 = p.parse_hex4_value()?;
                    i = p.pos;
                    if (0xD800..=0xDBFF).contains(&u1) {
                        if raw.get(i..i + 2) != Some(b"\\u") {
                            return None;
                        }
                        let mut p2 = JsonParser {
                            bytes: raw,
                            pos: i + 2,
                        };
                        let u2 = p2.parse_hex4_value()?;
                        i = p2.pos;
                        if !(0xDC00..=0xDFFF).contains(&u2) {
                            return None;
                        }
                        let cp =
                            0x10000 + ((u32::from(u1) - 0xD800) << 10) + (u32::from(u2) - 0xDC00);
                        out.push(char::from_u32(cp)?);
                    } else if (0xDC00..=0xDFFF).contains(&u1) {
                        return None;
                    } else {
                        out.push(char::from_u32(u32::from(u1))?);
                    }
                }
                _ => return None,
            }
        }
        Some(out)
    }

    fn parse_string_range(&mut self) -> Option<(usize, usize)> {
        if !self.consume(b'"') {
            return None;
        }
        let start = self.pos;
        while let Some(b) = self.peek() {
            if b == b'"' {
                let end = self.pos;
                self.pos += 1;
                return Some((start, end));
            }
            if b == b'\\' {
                self.pos += 1;
                match self.peek()? {
                    b'"' | b'\\' | b'/' | b'b' | b'f' | b'n' | b'r' | b't' => self.pos += 1,
                    b'u' => {
                        self.pos += 1;
                        let u1 = self.parse_hex4_value()?;
                        if (0xD800..=0xDBFF).contains(&u1) {
                            if self.bytes.get(self.pos..self.pos + 2) != Some(b"\\u") {
                                return None;
                            }
                            self.pos += 2;
                            let u2 = self.parse_hex4_value()?;
                            if !(0xDC00..=0xDFFF).contains(&u2) {
                                return None;
                            }
                        } else if (0xDC00..=0xDFFF).contains(&u1) {
                            return None;
                        }
                    }
                    _ => return None,
                }
            } else if b < 0x20 {
                return None;
            } else {
                self.pos += 1;
            }
        }
        None
    }

    fn parse_number(&mut self) -> Option<ValKind> {
        let neg = self.consume(b'-');
        let start = self.pos;
        match self.peek()? {
            b'0' => {
                self.pos += 1;
            }
            b'1'..=b'9' => {
                self.pos += 1;
                while let Some(b'0'..=b'9') = self.peek() {
                    self.pos += 1;
                }
            }
            _ => return None,
        }
        let int_end = self.pos;
        let mut is_int = true;
        if self.consume(b'.') {
            is_int = false;
            if !matches!(self.peek(), Some(b'0'..=b'9')) {
                return None;
            }
            while let Some(b'0'..=b'9') = self.peek() {
                self.pos += 1;
            }
        }
        if matches!(self.peek(), Some(b'e' | b'E')) {
            is_int = false;
            self.pos += 1;
            if matches!(self.peek(), Some(b'+' | b'-')) {
                self.pos += 1;
            }
            if !matches!(self.peek(), Some(b'0'..=b'9')) {
                return None;
            }
            while let Some(b'0'..=b'9') = self.peek() {
                self.pos += 1;
            }
        }
        if !is_int {
            return Some(ValKind::Other);
        }
        let digits = std::str::from_utf8(self.bytes.get(start..int_end)?).ok()?;
        if neg {
            let signed = format!("-{digits}").parse::<i64>().ok();
            Some(ValKind::IntNeg(signed))
        } else {
            Some(ValKind::UInt(digits.parse::<u64>().ok()))
        }
    }

    fn parse_value(&mut self, depth: usize) -> Option<ValKind> {
        if depth > MAX_META_JSON_DEPTH {
            return None;
        }
        self.skip_ws();
        match self.peek()? {
            b'"' => {
                self.parse_string_range()?;
                Some(ValKind::Str)
            }
            b'{' => {
                self.parse_object(depth + 1, false)?;
                Some(ValKind::Other)
            }
            b'[' => {
                self.parse_array(depth + 1)?;
                Some(ValKind::Other)
            }
            b't' => self.parse_literal(b"true").then_some(ValKind::Other),
            b'f' => self.parse_literal(b"false").then_some(ValKind::Other),
            b'n' => self.parse_literal(b"null").then_some(ValKind::Other),
            b'-' | b'0'..=b'9' => self.parse_number(),
            _ => None,
        }
    }

    fn parse_array(&mut self, depth: usize) -> Option<()> {
        if depth > MAX_META_JSON_DEPTH || !self.consume(b'[') {
            return None;
        }
        self.skip_ws();
        if self.consume(b']') {
            return Some(());
        }
        loop {
            self.parse_value(depth)?;
            self.skip_ws();
            if self.consume(b']') {
                return Some(());
            }
            if !self.consume(b',') {
                return None;
            }
        }
    }

    fn parse_object(&mut self, depth: usize, check_required: bool) -> Option<bool> {
        if depth > MAX_META_JSON_DEPTH || !self.consume(b'{') {
            return None;
        }
        self.skip_ws();
        if self.consume(b'}') {
            return Some(!check_required);
        }
        let mut seen_keys: BTreeSet<String> = BTreeSet::new();
        let mut has_schema_version = false;
        let mut has_season = false;
        let mut has_seed = false;
        let mut has_label = false;
        let mut year_valid = true;
        loop {
            self.skip_ws();
            let (k_start, k_end) = self.parse_string_range()?;
            self.skip_ws();
            if !self.consume(b':') {
                return None;
            }
            let kind = self.parse_value(depth)?;
            if check_required && let Some(raw_key) = self.bytes.get(k_start..k_end) {
                let key = Self::unescape_json_string(raw_key)?;
                if !seen_keys.insert(key.clone()) {
                    return Some(false);
                }
                match key.as_str() {
                    "schema_version" => {
                        has_schema_version =
                            matches!(kind, ValKind::UInt(Some(v)) if v == EXPECTED_SCHEMA_VERSION);
                    }
                    "season" => {
                        has_season =
                            matches!(kind, ValKind::UInt(Some(v)) if u32::try_from(v).is_ok());
                    }
                    "seed" => has_seed = kind == ValKind::Str,
                    "label" => has_label = kind == ValKind::Str,
                    "year" => {
                        year_valid = match kind {
                            ValKind::UInt(Some(v)) => i32::try_from(v).is_ok(),
                            ValKind::IntNeg(Some(v)) => i32::try_from(v).is_ok(),
                            _ => false,
                        };
                    }
                    _ => {}
                }
            }
            self.skip_ws();
            if self.consume(b'}') {
                return Some(
                    !check_required
                        || (has_schema_version
                            && has_season
                            && has_seed
                            && has_label
                            && year_valid),
                );
            }
            if !self.consume(b',') {
                return None;
            }
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum ValKind {
    UInt(Option<u64>),
    IntNeg(Option<i64>),
    Str,
    Other,
}

/// Validates that `meta_bytes` is syntactically valid UTF-8 JSON representing an object
/// with `schema_version == 1`, `u32` `season`, string `seed`, string `label`,
/// optional signed `i32` `year`, and no duplicate top-level keys.
pub fn is_valid_save_meta_json(meta_bytes: &[u8]) -> bool {
    if std::str::from_utf8(meta_bytes).is_err() {
        return false;
    }
    let mut parser = JsonParser::new(meta_bytes);
    parser.skip_ws();
    let Some(required_ok) = parser.parse_object(0, true) else {
        return false;
    };
    parser.skip_ws();
    required_ok && parser.pos == meta_bytes.len()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn accepts_valid_meta_json_with_optional_fields() {
        let sample = br#"{"schema_version":1,"season":12,"seed":"11","year":1203,"label":"Year 1203 \"Spring\"","extra":[true,null,{"a":-1.5e2}]}"#;
        assert!(is_valid_save_meta_json(sample));
        let neg_year = br#"{"schema_version":1,"season":0,"seed":"11","year":-5,"label":"slot_1"}"#;
        assert!(is_valid_save_meta_json(neg_year));
        let no_year = br#"{"schema_version":1,"season":1,"seed":"11","label":"legacy"}"#;
        assert!(is_valid_save_meta_json(no_year));
    }

    #[test]
    fn rejects_malformed_json_even_with_required_substrings() {
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":bad,"season":,"seed":,"label":""}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"x",}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"x"} trailing"#
        ));
    }

    #[test]
    fn rejects_wrong_required_field_types_duplicates_and_bounds() {
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":"1","season":2,"seed":"11","label":"x"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":2,"season":2,"seed":"11","label":"x"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2.5,"seed":"11","label":"x"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":4294967296,"seed":"11","label":"x"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":11,"label":"x"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":42}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"x","seed":"11"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"x","year":"1200"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"x","year":2147483648}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"\u0073eed":"11","seed":"22","label":"x"}"#
        ));
        assert!(is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"\u0073eed":"11","label":"x"}"#
        ));
    }

    #[test]
    fn rejects_lone_utf16_surrogates_and_accepts_valid_pair() {
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"\uD800"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"\uDC00"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"\uD83D\u0041"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"\uD83D"}"#
        ));
        assert!(!is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"\uD83D\uD83D"}"#
        ));
        assert!(is_valid_save_meta_json(
            br#"{"schema_version":1,"season":2,"seed":"11","label":"\uD83D\uDE00"}"#
        ));
    }
}
