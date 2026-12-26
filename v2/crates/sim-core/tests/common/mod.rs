//! Minimal zero-dependency JSON parser for `sim-core` oracle fixtures.

use std::collections::BTreeMap;

const FIXTURE_JSON: &str =
    include_str!("../../../../tests/sim-oracle-tests/fixtures/primitives_vectors.json");

#[derive(Debug, Clone)]
pub(crate) enum Json {
    Null,
    Bool(bool),
    Num(f64),
    Str(String),
    Arr(Vec<Json>),
    Obj(BTreeMap<String, Json>),
}

impl Json {
    pub(crate) fn as_obj(&self) -> Result<&BTreeMap<String, Json>, String> {
        match self {
            Self::Obj(m) => Ok(m),
            other => Err(format!("expected object, got {other:?}")),
        }
    }
    pub(crate) fn as_arr(&self) -> Result<&[Json], String> {
        match self {
            Self::Arr(a) => Ok(a),
            other => Err(format!("expected array, got {other:?}")),
        }
    }
    pub(crate) fn as_str(&self) -> Result<&str, String> {
        match self {
            Self::Str(s) => Ok(s),
            other => Err(format!("expected string, got {other:?}")),
        }
    }
    pub(crate) fn as_bool(&self) -> Result<bool, String> {
        match self {
            Self::Bool(b) => Ok(*b),
            other => Err(format!("expected bool, got {other:?}")),
        }
    }
    pub(crate) fn as_f64(&self) -> Result<f64, String> {
        match self {
            Self::Num(n) => Ok(*n),
            Self::Str(s) => match s.as_str() {
                "NaN" => Ok(f64::NAN),
                "Infinity" => Ok(f64::INFINITY),
                "-Infinity" => Ok(f64::NEG_INFINITY),
                other => other.parse::<f64>().map_err(|e| format!("{other}: {e}")),
            },
            other => Err(format!("expected number, got {other:?}")),
        }
    }
    pub(crate) fn as_u64(&self) -> Result<u64, String> {
        match self {
            Self::Num(n) => Ok(*n as u64),
            Self::Str(s) => s.parse::<u64>().map_err(|e| format!("{s}: {e}")),
            other => Err(format!("expected u64, got {other:?}")),
        }
    }
    pub(crate) fn as_i64(&self) -> Result<i64, String> {
        match self {
            Self::Num(n) => Ok(*n as i64),
            Self::Str(s) => s.parse::<i64>().map_err(|e| format!("{s}: {e}")),
            other => Err(format!("expected i64, got {other:?}")),
        }
    }
    pub(crate) fn get(&self, key: &str) -> Result<&Json, String> {
        self.as_obj()?
            .get(key)
            .ok_or_else(|| format!("missing key '{key}'"))
    }
}

struct JsonParser<'a> {
    bytes: &'a [u8],
    pos: usize,
}

impl<'a> JsonParser<'a> {
    fn parse(src: &'a str) -> Result<Json, String> {
        let mut p = Self {
            bytes: src.as_bytes(),
            pos: 0,
        };
        let val = p.parse_value()?;
        p.skip_ws();
        if p.pos != p.bytes.len() {
            return Err("trailing bytes after JSON root".to_owned());
        }
        Ok(val)
    }
    fn skip_ws(&mut self) {
        while self.pos < self.bytes.len()
            && matches!(self.bytes[self.pos], b' ' | b'\t' | b'\r' | b'\n')
        {
            self.pos += 1;
        }
    }
    fn peek(&self) -> Result<u8, String> {
        self.bytes
            .get(self.pos)
            .copied()
            .ok_or_else(|| "unexpected EOF".to_owned())
    }
    fn expect_bytes(&mut self, lit: &[u8]) -> Result<(), String> {
        if self
            .bytes
            .get(self.pos..)
            .is_some_and(|s| s.starts_with(lit))
        {
            self.pos += lit.len();
            Ok(())
        } else {
            Err(format!("expected literal at {}", self.pos))
        }
    }
    fn parse_value(&mut self) -> Result<Json, String> {
        self.skip_ws();
        match self.peek()? {
            b'{' => self.parse_obj(),
            b'[' => self.parse_arr(),
            b'"' => Ok(Json::Str(self.parse_string()?)),
            b't' => {
                self.expect_bytes(b"true")?;
                Ok(Json::Bool(true))
            }
            b'f' => {
                self.expect_bytes(b"false")?;
                Ok(Json::Bool(false))
            }
            b'n' => {
                self.expect_bytes(b"null")?;
                Ok(Json::Null)
            }
            b'-' | b'0'..=b'9' => self.parse_number(),
            other => Err(format!("unexpected byte {other} at {}", self.pos)),
        }
    }

    fn parse_obj(&mut self) -> Result<Json, String> {
        self.pos += 1;
        let mut map = BTreeMap::new();
        self.skip_ws();
        if self.peek()? == b'}' {
            self.pos += 1;
            return Ok(Json::Obj(map));
        }
        loop {
            self.skip_ws();
            let key = self.parse_string()?;
            self.skip_ws();
            if self.peek()? != b':' {
                return Err(format!("expected ':' at {}", self.pos));
            }
            self.pos += 1;
            let val = self.parse_value()?;
            map.insert(key, val);
            self.skip_ws();
            match self.peek()? {
                b',' => self.pos += 1,
                b'}' => {
                    self.pos += 1;
                    return Ok(Json::Obj(map));
                }
                other => return Err(format!("expected ',' or '}}', got {other}")),
            }
        }
    }

    fn parse_arr(&mut self) -> Result<Json, String> {
        self.pos += 1;
        let mut arr = Vec::new();
        self.skip_ws();
        if self.peek()? == b']' {
            self.pos += 1;
            return Ok(Json::Arr(arr));
        }
        loop {
            arr.push(self.parse_value()?);
            self.skip_ws();
            match self.peek()? {
                b',' => self.pos += 1,
                b']' => {
                    self.pos += 1;
                    return Ok(Json::Arr(arr));
                }
                other => return Err(format!("expected ',' or ']', got {other}")),
            }
        }
    }

    fn parse_hex4(&mut self) -> Result<u16, String> {
        let end = self
            .pos
            .checked_add(4)
            .ok_or_else(|| "truncated \\u escape".to_owned())?;
        let slice = self
            .bytes
            .get(self.pos..end)
            .ok_or_else(|| "truncated \\u escape".to_owned())?;
        self.pos = end;
        let s = std::str::from_utf8(slice).map_err(|e| e.to_string())?;
        u16::from_str_radix(s, 16).map_err(|e| e.to_string())
    }

    fn parse_string(&mut self) -> Result<String, String> {
        if self.peek()? != b'"' {
            return Err("expected '\"'".to_owned());
        }
        self.pos += 1;
        let mut out = String::new();
        while self.pos < self.bytes.len() {
            let b = self.bytes[self.pos];
            if b == b'"' {
                self.pos += 1;
                return Ok(out);
            }
            if b == b'\\' {
                self.pos += 1;
                let esc = self.peek()?;
                self.pos += 1;
                match esc {
                    b'"' => out.push('"'),
                    b'\\' => out.push('\\'),
                    b'/' => out.push('/'),
                    b'b' => out.push('\x08'),
                    b'f' => out.push('\x0c'),
                    b'n' => out.push('\n'),
                    b'r' => out.push('\r'),
                    b't' => out.push('\t'),
                    b'u' => {
                        let code = self.parse_hex4()?;
                        let ch = if (0xD800..=0xDBFF).contains(&code) {
                            self.expect_bytes(b"\\u")?;
                            let low = self.parse_hex4()?;
                            if !(0xDC00..=0xDFFF).contains(&low) {
                                return Err(format!("invalid low surrogate {low:#x}"));
                            }
                            let combined = 0x10000
                                + ((u32::from(code) - 0xD800) << 10)
                                + (u32::from(low) - 0xDC00);
                            char::from_u32(combined)
                        } else {
                            char::from_u32(u32::from(code))
                        };
                        out.push(ch.ok_or_else(|| format!("invalid codepoint {code:#x}"))?);
                    }
                    other => return Err(format!("invalid escape \\{other}")),
                }
            } else {
                let start = self.pos;
                while self.pos < self.bytes.len() {
                    let c = self.bytes[self.pos];
                    if c == b'"' || c == b'\\' {
                        break;
                    }
                    self.pos += 1;
                }
                let seg =
                    std::str::from_utf8(&self.bytes[start..self.pos]).map_err(|e| e.to_string())?;
                out.push_str(seg);
            }
        }
        Err("unterminated JSON string".to_owned())
    }

    fn parse_number(&mut self) -> Result<Json, String> {
        let start = self.pos;
        if self.peek()? == b'-' {
            self.pos += 1;
        }
        while self.pos < self.bytes.len() {
            match self.bytes[self.pos] {
                b'0'..=b'9' | b'.' | b'e' | b'E' | b'+' | b'-' => self.pos += 1,
                _ => break,
            }
        }
        let s = std::str::from_utf8(&self.bytes[start..self.pos]).map_err(|e| e.to_string())?;
        Ok(Json::Num(s.parse::<f64>().map_err(|e| e.to_string())?))
    }
}

pub(crate) fn load_fixture() -> Result<Json, String> {
    JsonParser::parse(FIXTURE_JSON)
}
