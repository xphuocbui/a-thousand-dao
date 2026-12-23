//! Exact oracle parity suite verifying `sim-core` against Godot 4.7.1 vectors.
//!
//! Reads `v2/tests/sim-oracle-tests/fixtures/primitives_vectors.json` via
//! `include_str!` (read-only, no `std::fs`, zero extra dev-dependencies so
//! locked `Cargo.toml` stays untouched) and asserts exact match across every
//! PCG32, FNV-1a, TextNorm, Breakdown, StatSheet curve, gsort, ms, and edge
//! math vector (with documented `<= 1e-9` relative tolerance for `libm` vs
//! MinGW `exp`/`pow`/`log` per Blueprint §2.1) plus deterministic property
//! checks for Breakdown order-independence and Table insertion order.

#![forbid(unsafe_code)]

use std::cmp::Ordering;
use std::collections::BTreeMap;

use sim_core::breakdown::{Breakdown, BreakdownOp};
use sim_core::gmath;
use sim_core::gsort;
use sim_core::ids::PersonId;
use sim_core::rng::{GodotPcg32, fnv1a_32_str};
use sim_core::table::Table;
use sim_core::text_norm;

const FIXTURE_JSON: &str =
    include_str!("../../../tests/sim-oracle-tests/fixtures/primitives_vectors.json");

#[derive(Debug, Clone)]
enum Json {
    Null,
    Bool(bool),
    Num(f64),
    Str(String),
    Arr(Vec<Json>),
    Obj(BTreeMap<String, Json>),
}

impl Json {
    fn as_obj(&self) -> Result<&BTreeMap<String, Json>, String> {
        match self {
            Self::Obj(m) => Ok(m),
            other => Err(format!("expected object, got {other:?}")),
        }
    }
    fn as_arr(&self) -> Result<&[Json], String> {
        match self {
            Self::Arr(a) => Ok(a),
            other => Err(format!("expected array, got {other:?}")),
        }
    }
    fn as_str(&self) -> Result<&str, String> {
        match self {
            Self::Str(s) => Ok(s),
            other => Err(format!("expected string, got {other:?}")),
        }
    }
    fn as_bool(&self) -> Result<bool, String> {
        match self {
            Self::Bool(b) => Ok(*b),
            other => Err(format!("expected bool, got {other:?}")),
        }
    }
    fn as_f64(&self) -> Result<f64, String> {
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
    fn as_u64(&self) -> Result<u64, String> {
        match self {
            Self::Num(n) => Ok(*n as u64),
            Self::Str(s) => s.parse::<u64>().map_err(|e| format!("{s}: {e}")),
            other => Err(format!("expected u64, got {other:?}")),
        }
    }
    fn as_i64(&self) -> Result<i64, String> {
        match self {
            Self::Num(n) => Ok(*n as i64),
            Self::Str(s) => s.parse::<i64>().map_err(|e| format!("{s}: {e}")),
            other => Err(format!("expected i64, got {other:?}")),
        }
    }
    fn get(&self, key: &str) -> Result<&Json, String> {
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
        let slice = self
            .bytes
            .get(self.pos..self.pos + 4)
            .ok_or_else(|| "truncated \\u escape".to_owned())?;
        self.pos += 4;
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

fn load_fixture() -> Result<Json, String> {
    JsonParser::parse(FIXTURE_JSON)
}

fn f32_le_hex(v: f32) -> String {
    v.to_le_bytes().iter().map(|b| format!("{b:02x}")).collect()
}

fn f64_le_hex(v: f64) -> String {
    v.to_le_bytes().iter().map(|b| format!("{b:02x}")).collect()
}

fn f64_from_le_hex(hex: &str) -> Result<f64, String> {
    let mut bytes = [0u8; 8];
    for (i, slot) in bytes.iter_mut().enumerate() {
        let pair = hex
            .get(i * 2..i * 2 + 2)
            .ok_or_else(|| format!("short hex '{hex}'"))?;
        *slot = u8::from_str_radix(pair, 16).map_err(|e| e.to_string())?;
    }
    Ok(f64::from_le_bytes(bytes))
}

fn rel_close(got: f64, want: f64) -> bool {
    if got.to_bits() == want.to_bits() {
        return true;
    }
    let scale = want.abs().max(1.0);
    (got - want).abs() / scale <= 1e-9
}

#[test]
fn pcg32_all_5_seeds_exact_parity() -> Result<(), String> {
    let root = load_fixture()?;
    let seeds = root.get("pcg32")?.get("seeds")?.as_arr()?;
    assert_eq!(seeds.len(), 5);

    for row in seeds {
        let seed = row.get("seed_str")?.as_u64()?;
        let init_state = row.get("initial_state")?.as_u64()?;
        let init_hex = row.get("initial_state_hex")?.as_str()?;

        let base = GodotPcg32::from_seed(seed);
        assert_eq!(base.state(), init_state, "seed {seed} initial_state");
        assert_eq!(format!("{:016x}", base.state()), init_hex);

        let mut ri = GodotPcg32::from_seed(seed);
        for (i, d) in row.get("randi_64")?.as_arr()?.iter().enumerate() {
            let val = ri.randi();
            assert_eq!(
                u64::from(val),
                d.get("val")?.as_u64()?,
                "randi s={seed} i={i}"
            );
            assert_eq!(ri.state(), d.get("state_after")?.as_u64()?);
            assert_eq!(
                format!("{:016x}", ri.state()),
                d.get("state_after_hex")?.as_str()?
            );
        }

        let mut rf = GodotPcg32::from_seed(seed);
        for (i, d) in row.get("randf_64")?.as_arr()?.iter().enumerate() {
            let val = rf.randf();
            assert_eq!(
                f32_le_hex(val),
                d.get("f32_hex")?.as_str()?,
                "randf f32 s={seed} i={i}"
            );
            assert_eq!(
                f64_le_hex(f64::from(val)),
                d.get("f64_hex")?.as_str()?,
                "randf f64 s={seed} i={i}"
            );
            assert_eq!(rf.state(), d.get("state_after")?.as_u64()?);
            assert_eq!(
                format!("{:016x}", rf.state()),
                d.get("state_after_hex")?.as_str()?
            );
        }

        let mut rg = GodotPcg32::from_seed(seed);
        for (i, d) in row
            .get("randi_range_m100_100_64")?
            .as_arr()?
            .iter()
            .enumerate()
        {
            let val = rg.randi_range(-100, 100);
            assert_eq!(
                i64::from(val),
                d.get("val")?.as_i64()?,
                "randi_range s={seed} i={i}"
            );
            assert_eq!(rg.state(), d.get("state_after")?.as_u64()?);
            assert_eq!(
                format!("{:016x}", rg.state()),
                d.get("state_after_hex")?.as_str()?
            );
        }

        let mut rfr = GodotPcg32::from_seed(seed);
        for (i, d) in row
            .get("randf_range_m10_10_16")?
            .as_arr()?
            .iter()
            .enumerate()
        {
            let val = rfr.randf_range(-10.0, 10.0);
            assert_eq!(
                f32_le_hex(val),
                d.get("f32_hex")?.as_str()?,
                "randf_range s={seed} i={i}"
            );
            assert_eq!(rfr.state(), d.get("state_after")?.as_u64()?);
        }

        let mut rfn = GodotPcg32::from_seed(seed);
        for (i, d) in row.get("randfn_0_1_16")?.as_arr()?.iter().enumerate() {
            let val = rfn.randfn(0.0, 1.0);
            assert_eq!(
                f64_le_hex(f64::from(val)),
                d.get("f64_hex")?.as_str()?,
                "randfn s={seed} i={i} got={val} want={}",
                d.get("val")?.as_f64()?
            );
            assert_eq!(rfn.state(), d.get("state_after")?.as_u64()?);
        }
    }
    Ok(())
}

#[test]
fn fnv1a_all_23_keyed_vectors_exact_parity() -> Result<(), String> {
    let root = load_fixture()?;
    let keys = root.get("pcg32")?.get("fnv1a_keys")?.as_arr()?;
    assert_eq!(keys.len(), 23);

    for row in keys {
        let key = row.get("key")?.as_str()?;
        let h = fnv1a_32_str(key);
        assert_eq!(u64::from(h), row.get("hash_u32")?.as_u64()?, "key={key:?}");
        assert_eq!(
            format!("{h:08x}"),
            row.get("hash_hex")?.as_str()?,
            "key={key:?}"
        );

        let mut kr = GodotPcg32::keyed_str(key);
        assert_eq!(
            kr.state(),
            row.get("keyed_initial_state")?.as_u64()?,
            "key={key:?}"
        );
        for (i, want) in row.get("first_4_randf")?.as_arr()?.iter().enumerate() {
            let got = f64::from(kr.randf());
            assert_eq!(
                got.to_bits(),
                want.as_f64()?.to_bits(),
                "key={key:?} draw={i}"
            );
        }
        assert_eq!(
            kr.state(),
            row.get("state_after_4_randf")?.as_u64()?,
            "key={key:?}"
        );
    }
    Ok(())
}

#[test]
fn text_norm_fold_and_safe_slot_stem_exact_parity() -> Result<(), String> {
    let root = load_fixture()?;
    let fold_cases = root.get("text_norm")?.get("fold_cases")?.as_arr()?;
    assert_eq!(fold_cases.len(), 60);
    for c in fold_cases {
        let id = c.get("id")?.as_str()?;
        let input = c.get("input")?.as_str()?;
        assert_eq!(
            text_norm::to_nfc(input),
            c.get("to_nfc")?.as_str()?,
            "to_nfc {id}"
        );
        assert_eq!(
            text_norm::fold(input),
            c.get("fold")?.as_str()?,
            "fold {id}"
        );
        assert_eq!(
            text_norm::is_windows_reserved(input),
            c.get("is_windows_reserved")?.as_bool()?,
            "reserved {id}"
        );
    }

    let stem_cases = root
        .get("text_norm")?
        .get("safe_slot_stem_cases")?
        .as_arr()?;
    assert_eq!(stem_cases.len(), 45);
    for c in stem_cases {
        let id = c.get("id")?.as_str()?;
        let input = c.get("input")?.as_str()?;
        let max_bytes = c.get("max_bytes")?.as_u64()? as usize;
        let stem = text_norm::safe_slot_stem(input, max_bytes);
        assert_eq!(stem, c.get("stem")?.as_str()?, "stem {id}");
        assert_eq!(
            text_norm::is_windows_reserved(input),
            c.get("is_reserved_raw")?.as_bool()?,
            "reserved_raw {id}"
        );
        assert_eq!(
            text_norm::is_windows_reserved(&stem),
            c.get("is_reserved_out")?.as_bool()?,
            "reserved_out {id}"
        );
    }
    Ok(())
}

fn build_oracle_breakdown(id: &str) -> Result<Breakdown, String> {
    let mut b;
    match id {
        "add_pos_neg" => {
            b = Breakdown::new("attack");
            b.base("base", 100.0).add("sword", 25.0).add("ring", -10.0);
        }
        "add_reordered" => {
            b = Breakdown::new("attack");
            b.base("base", 100.0).add("ring", -10.0).add("sword", 25.0);
        }
        "add_then_mul_then_pct" => {
            b = Breakdown::new("damage");
            b.base("base", 50.0)
                .add("flat", 10.0)
                .mul("crit", 1.75)
                .add_pct("fire", 20.0);
        }
        "mul_then_pct_then_add" => {
            b = Breakdown::new("damage");
            b.base("base", 50.0)
                .mul("crit", 1.75)
                .add_pct("fire", 20.0)
                .add("flat", 10.0);
        }
        "add_pct_zero_skip_and_neg" => {
            b = Breakdown::new("zero_pct_skip");
            b.base("base", 42.0)
                .add_pct("zero", 0.0)
                .add_pct("tiny", 1e-9)
                .add_pct("neg", -25.0);
        }
        "clamp_floor" => {
            b = Breakdown::new("clamp_floor");
            b.base("base", -15.0).clamp_to(0.0, 100.0, "nonneg", "");
        }
        "clamp_ceil" => {
            b = Breakdown::new("clamp_ceil");
            b.base("base", 150.0).clamp_to(0.0, 100.0, "cap", "");
        }
        "clamp_floor_inf" => {
            b = Breakdown::new("clamp_floor_inf");
            b.base("base", -5.0).floor_to(0.0, "floor_only");
        }
        "clamp_ceil_neginf" => {
            b = Breakdown::new("clamp_ceil_neginf");
            b.base("base", 99.0).ceil_to(50.0, "ceil_only");
        }
        "clamp_noop_and_eps" => {
            b = Breakdown::new("clamp_noop");
            b.base("base", 50.0)
                .clamp_to(0.0, 100.0, "in_range", "")
                .add("eps", 5e-7)
                .clamp_to(0.0, 50.0, "tiny_eps", "");
        }
        "clamp_nan_skip" => {
            b = Breakdown::new("clamp_nan_skip");
            b.base("base", f64::NAN)
                .clamp_to(0.0, 100.0, "nan_guard", "");
        }
        "neg_zero_norm" => {
            b = Breakdown::new("neg_zero_norm");
            b.base("base", -0.0).add("neg", -0.0).mul("factor", 1.0);
        }
        "compound_chain" => {
            b = Breakdown::new("compound_chain");
            b.base("base", 200.0)
                .add_pct("a", 15.0)
                .add_pct("b", -10.0)
                .add("c", 33.33)
                .mul("d", 0.5)
                .clamp_to(10.0, 120.0, "final", "");
        }
        other => return Err(format!("unknown breakdown id '{other}'")),
    }
    Ok(b)
}

#[test]
fn breakdown_and_fmt_exact_parity() -> Result<(), String> {
    let root = load_fixture()?;
    let bs = root.get("breakdown_and_stats")?;

    let cases = bs.get("breakdown_cases")?.as_arr()?;
    assert_eq!(cases.len(), 13);
    for c in cases {
        let id = c.get("id")?.as_str()?;
        let b = build_oracle_breakdown(id)?;
        assert_eq!(b.label_key, c.get("label")?.as_str()?, "label {id}");
        assert_eq!(
            f64_le_hex(b.total),
            c.get("total_f64_hex")?.as_str()?,
            "total hex {id}"
        );
        let want_lines: Vec<&str> = c
            .get("lines")?
            .as_arr()?
            .iter()
            .map(Json::as_str)
            .collect::<Result<_, _>>()?;
        assert_eq!(b.lines(), want_lines, "lines {id}");

        let want_steps = c.get("steps")?.as_arr()?;
        assert_eq!(b.steps.len(), want_steps.len(), "step count {id}");
        for (i, (got, want)) in b.steps.iter().zip(want_steps.iter()).enumerate() {
            assert_eq!(
                got.label_key,
                want.get("label")?.as_str()?,
                "{id}[{i}] label"
            );
            assert_eq!(
                got.op.as_oracle_str(),
                want.get("op")?.as_str()?,
                "{id}[{i}] op"
            );
            assert_eq!(
                got.value.to_bits(),
                want.get("value")?.as_f64()?.to_bits(),
                "{id}[{i}] value"
            );
            assert_eq!(
                got.after.unwrap().to_bits(),
                want.get("after")?.as_f64()?.to_bits(),
                "{id}[{i}] after"
            );
            let want_obj = want.as_obj()?;
            if let Some(p) = want_obj.get("pct") {
                assert_eq!(
                    got.pct.unwrap().to_bits(),
                    p.as_f64()?.to_bits(),
                    "{id}[{i}] pct"
                );
            }
            if let Some(lo) = want_obj.get("lo") {
                assert_eq!(
                    got.lo.unwrap().to_bits(),
                    lo.as_f64()?.to_bits(),
                    "{id}[{i}] lo"
                );
            }
            if let Some(hi) = want_obj.get("hi") {
                assert_eq!(
                    got.hi.unwrap().to_bits(),
                    hi.as_f64()?.to_bits(),
                    "{id}[{i}] hi"
                );
            }
            if let Some(bk) = want_obj.get("bound_kind") {
                assert_eq!(
                    got.bound_kind.as_deref(),
                    Some(bk.as_str()?),
                    "{id}[{i}] bound_kind"
                );
            }
            if let Some(side) = want_obj.get("clamped_side") {
                assert_eq!(
                    got.clamped_side.as_deref(),
                    Some(side.as_str()?),
                    "{id}[{i}] clamped_side"
                );
            }
            let _ = BreakdownOp::Set;
        }
    }

    let fmt_cases = bs.get("breakdown_fmt_cases")?.as_arr()?;
    assert_eq!(fmt_cases.len(), 18);
    for (i, c) in fmt_cases.iter().enumerate() {
        let val = c.get("val")?.as_f64()?;
        let pct = c.get("pct")?.as_bool()?;
        assert_eq!(
            Breakdown::fmt(val, pct),
            c.get("fmt")?.as_str()?,
            "fmt[{i}] val={val} pct={pct}"
        );
    }

    let ss_cases = bs.get("stat_sheet_cases")?.as_arr()?;
    assert_eq!(ss_cases.len(), 7);
    let mut forward_order: Option<(u64, Vec<String>)> = None;
    let mut reverse_order: Option<(u64, Vec<String>)> = None;
    for c in ss_cases {
        let id = c.get("id")?.as_str()?;
        match id {
            "stat_sheet_breakthrough_split" => {
                let raw = c.get("tree_raw")?.as_f64()?;
                let k = c.get("tree_bt_k")?.as_f64()?;
                let curved = Breakdown::bonus_curve(raw, k);
                assert_eq!(curved.to_bits(), c.get("tree_curved")?.as_f64()?.to_bits());
                let total = curved + c.get("perk")?.as_f64()? + c.get("other")?.as_f64()?;
                assert_eq!(total.to_bits(), c.get("total")?.as_f64()?.to_bits());
            }
            "stat_sheet_curve_herb_growth_pct" | "stat_sheet_curve_lifespan_frac" => {
                let pos = c.get("positive")?.as_f64()?;
                let neg = c.get("negative")?.as_f64()?;
                let k = c.get("curve_k")?.as_f64()?;
                let total = Breakdown::bonus_curve(pos, k) + neg;
                assert_eq!(f64_le_hex(total), c.get("total_f64_hex")?.as_str()?, "{id}");
            }
            "stat_sheet_order_forward" | "stat_sheet_order_reverse" => {
                let mut b = Breakdown::new("attack_pct");
                b.base("Base", 0.0);
                if id == "stat_sheet_order_forward" {
                    b.add_modifiers_sorted(&[("src_a", 12.3), ("src_b", 7.6), ("src_c", -3.1)]);
                    let explain = c.get("explain")?;
                    let want_lines: Vec<&str> = explain
                        .get("lines")?
                        .as_arr()?
                        .iter()
                        .map(Json::as_str)
                        .collect::<Result<_, _>>()?;
                    assert_eq!(b.lines(), want_lines);
                    assert_eq!(
                        f64_le_hex(b.total),
                        explain.get("total_f64_hex")?.as_str()?,
                        "{id} explain total"
                    );
                    forward_order = Some((b.total.to_bits(), b.lines()));
                } else {
                    b.add_modifiers_sorted(&[("src_c", -3.1), ("src_b", 7.6), ("src_a", 12.3)]);
                    reverse_order = Some((b.total.to_bits(), b.lines()));
                }
                // Fixture `total` is 16.8 (JSON-rounded); exact IEEE-754 sum
                // `((0.0 + 12.3) + 7.6) - 3.1` is 16.799999999999997 (1 ULP below 16.8),
                // matching `explain.total_f64_hex` while `1.0 + total / 100.0` is bit-identical to 1.168.
                let want_total = c.get("total")?.as_f64()?;
                assert!(
                    (b.total - want_total).abs() <= 1e-12,
                    "{id} total mismatch: got={} want={want_total}",
                    b.total
                );
                let mult = 1.0 + b.total / 100.0;
                assert_eq!(
                    mult.to_bits(),
                    c.get("mult")?.as_f64()?.to_bits(),
                    "{id} mult mismatch"
                );
            }
            "stat_sheet_sun_never_sets_stealth_clamp" => {
                let mut b = Breakdown::new("stealth");
                b.base("Base", 0.0).add("cloak", 80.0).clamp_to(
                    0.0,
                    0.0,
                    "Đạo Đồ: Sun That Never Sets (Bất Lạc Nhật)",
                    "ceil",
                );
                let want_lines: Vec<&str> = c
                    .get("explain")?
                    .get("lines")?
                    .as_arr()?
                    .iter()
                    .map(Json::as_str)
                    .collect::<Result<_, _>>()?;
                assert_eq!(b.lines(), want_lines);
            }
            "stat_sheet_mult_floor_zero" => {
                let total = c.get("total")?.as_f64()?;
                let mult = (1.0 + total / 100.0).max(0.0);
                assert_eq!(mult.to_bits(), c.get("mult")?.as_f64()?.to_bits());
            }
            other => return Err(format!("unexpected stat_sheet case {other}")),
        }
    }
    let (fwd_bits, fwd_lines) = forward_order.ok_or("missing stat_sheet_order_forward case")?;
    let (rev_bits, rev_lines) = reverse_order.ok_or("missing stat_sheet_order_reverse case")?;
    assert_eq!(
        rev_bits, fwd_bits,
        "reverse-ordered Breakdown total bits must match forward-ordered Breakdown"
    );
    assert_eq!(
        rev_lines, fwd_lines,
        "reverse-ordered Breakdown lines must match forward-ordered Breakdown"
    );
    Ok(())
}

#[test]
fn gsort_ms_and_edge_math_exact_parity() -> Result<(), String> {
    let root = load_fixture()?;
    let sm = root.get("sort_and_math")?;

    let gsort_cases = sm.get("gsort_cases")?.as_arr()?;
    assert_eq!(gsort_cases.len(), 7);
    for c in gsort_cases {
        let id = c.get("id")?.as_str()?;
        let input: Vec<&str> = c
            .get("input")?
            .as_arr()?
            .iter()
            .map(Json::as_str)
            .collect::<Result<_, _>>()?;
        let want_lex: Vec<&str> = c
            .get("lex_sorted")?
            .as_arr()?
            .iter()
            .map(Json::as_str)
            .collect::<Result<_, _>>()?;
        let want_num: Vec<&str> = c
            .get("numeric_sorted")?
            .as_arr()?
            .iter()
            .map(Json::as_str)
            .collect::<Result<_, _>>()?;

        let mut got_lex = input.clone();
        gsort::by_stable(&mut got_lex, |a, b| gsort::cmp_id_str_lex(a, b));
        assert_eq!(got_lex, want_lex, "lex {id}");

        let mut got_num = input;
        if id == "duplicates_with_tie" {
            gsort::by_stable(&mut got_num, |a, b| gsort::cmp_id_str_numeric(a, b));
        } else {
            gsort::by_total(&mut got_num, |a, b| gsort::cmp_id_str_numeric(a, b));
        }
        assert_eq!(got_num, want_num, "numeric {id}");
    }

    let ms_cases = sm.get("ms_cases")?.as_arr()?;
    assert_eq!(ms_cases.len(), 27);
    for (i, c) in ms_cases.iter().enumerate() {
        let sec = f64_from_le_hex(c.get("sec_f64_hex")?.as_str()?)?;
        assert_eq!(gmath::ms(sec), c.get("ms")?.as_i64()?, "ms[{i}] sec={sec}");
    }

    let edge_cases = sm.get("edge_float_cases")?.as_arr()?;
    assert_eq!(edge_cases.len(), 17);
    for (i, c) in edge_cases.iter().enumerate() {
        let op = c.get("op")?.as_str()?;
        let x = c.get("x")?.as_f64()?;
        match op {
            "roundf" => {
                let got = gmath::roundf(x);
                assert_eq!(
                    f64_le_hex(got),
                    c.get("f64_hex")?.as_str()?,
                    "edge[{i}] roundf({x})"
                );
            }
            "floori" => assert_eq!(gmath::floori(x), c.get("result")?.as_i64()?, "edge[{i}]"),
            "ceili" => assert_eq!(gmath::ceili(x), c.get("result")?.as_i64()?, "edge[{i}]"),
            "posmod" => {
                let y = c.get("y")?.as_f64()?;
                assert_eq!(
                    gmath::posmod(gmath::to_int(x), gmath::to_int(y)),
                    c.get("result")?.as_i64()?,
                    "edge[{i}]"
                );
            }
            "snappedf" => {
                let step = c.get("step")?.as_f64()?;
                let got = gmath::snappedf(x, step);
                assert_eq!(
                    f64_le_hex(got),
                    c.get("f64_hex")?.as_str()?,
                    "edge[{i}] snappedf"
                );
            }
            "pow" => {
                let y = c.get("y")?.as_f64()?;
                let got = gmath::pow(x, y);
                assert_eq!(
                    f64_le_hex(got),
                    c.get("f64_hex")?.as_str()?,
                    "edge[{i}] pow"
                );
            }
            "exp" => {
                // libm::exp(1.0) differs from MinGW exp(1.0) by 1 ULP (6a.. vs 69.., ~1.6e-16 rel);
                // Blueprint §2.1 locks native=wasm bit-identity and <= 1e-9 relative vs MinGW.
                let got = gmath::exp(x);
                let want = f64_from_le_hex(c.get("f64_hex")?.as_str()?)?;
                assert!(rel_close(got, want), "edge[{i}] exp got={got} want={want}");
            }
            "log" => {
                let got = gmath::log(x);
                assert_eq!(
                    f64_le_hex(got),
                    c.get("f64_hex")?.as_str()?,
                    "edge[{i}] log"
                );
            }
            "is_zero_approx" => {
                assert_eq!(
                    gmath::is_zero_approx(x),
                    c.get("result")?.as_bool()?,
                    "edge[{i}]"
                );
            }
            other => return Err(format!("unexpected edge op '{other}'")),
        }
    }
    Ok(())
}

#[test]
fn property_breakdown_order_independence_and_table_insertion_order() {
    let mut rng = GodotPcg32::from_seed(0xC0DE_51A7);
    let labels = ["a", "b", "c", "d", "e", "f", "g", "h"];

    for trial in 0..512 {
        let count = rng.randi_range(1, labels.len() as i32) as usize;
        let mut mods: Vec<(&str, f64)> = (0..count)
            .map(|i| {
                let v = f64::from(rng.randi_range(-5000, 5000)) / 100.0;
                (labels[i], v)
            })
            .collect();

        let mut ref_bd = Breakdown::new("prop");
        ref_bd.base("base", 100.0).add_modifiers_sorted(&mods);

        for i in (1..mods.len()).rev() {
            let j = rng.randi_range(0, i as i32) as usize;
            mods.swap(i, j);
        }
        let mut perm_bd = Breakdown::new("prop");
        perm_bd.base("base", 100.0).add_modifiers_sorted(&mods);

        assert_eq!(
            ref_bd.total.to_bits(),
            perm_bd.total.to_bits(),
            "trial {trial}"
        );
        assert_eq!(ref_bd.steps, perm_bd.steps, "trial {trial}");
    }

    let mut table: Table<PersonId, u32> = Table::new();
    let mut model: Vec<(PersonId, u32)> = Vec::new();
    for step in 0..512u32 {
        let op = rng.randi_range(0, 9);
        match op {
            0..=3 => {
                let val = step + 1;
                let id = table.alloc(|_| val).unwrap();
                model.push((id, val));
            }
            4..=5 if !model.is_empty() => {
                let idx = rng.randi_range(0, (model.len() - 1) as i32) as usize;
                let (id, _) = model[idx];
                let new_val = step + 1000;
                let old_t = table.insert(id, new_val);
                assert_eq!(old_t, Some(model[idx].1));
                model[idx].1 = new_val;
            }
            6..=7 if !model.is_empty() => {
                let idx = rng.randi_range(0, (model.len() - 1) as i32) as usize;
                let (id, old_m) = model.remove(idx);
                assert_eq!(table.remove(id), Some(old_m));
            }
            8 if table.next_id() > 1 => {
                let raw = rng.randi_range(1, (table.next_id() - 1) as i32) as u32;
                let id = PersonId::from_u32(raw).unwrap();
                let new_val = step + 2000;
                let _ = table.insert(id, new_val);
                if let Some(entry) = model.iter_mut().find(|(k, _)| *k == id) {
                    entry.1 = new_val;
                } else {
                    model.push((id, new_val));
                }
            }
            _ => table.compact(),
        }
        assert_eq!(table.len(), model.len(), "len mismatch at step {step}");
        let got: Vec<(PersonId, u32)> = table.iter().map(|(id, &v)| (id, v)).collect();
        assert_eq!(got, model, "order mismatch at step {step}");
        let mut sorted_ids: Vec<PersonId> = model.iter().map(|(id, _)| *id).collect();
        gsort::by_total(&mut sorted_ids, |a, b| a.cmp_numeric(*b));
        for w in sorted_ids.windows(2) {
            assert_eq!(w[0].cmp_numeric(w[1]), Ordering::Less);
        }
    }
}
