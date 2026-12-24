//! Low-level safe binary writer/reader primitives with an insert-once key dictionary for tag-3 `TTD2`.

use std::sync::Arc;

use serde_json::{Map, Number, Value};
use sim_core::{OrdMap, SimError, SimResult};
use sim_data::records_entities::{
    ItemAbilityEntry, ItemBonusEntry, PersonTechDefRecord, PersonTechRecord,
};

use crate::save::MAX_MSGPACK_DEPTH;

const V_NULL: u8 = 0xc0;
const V_FALSE: u8 = 0xc1;
const V_TRUE: u8 = 0xc2;
const V_I64: u8 = 0xc3;
const V_U64: u8 = 0xc4;
const V_F64: u8 = 0xc5;
const V_STR: u8 = 0xc6;
const V_ARR: u8 = 0xc7;
const V_MAP: u8 = 0xc8;
const V_STR_REF: u8 = 0xc9;
const V_STR_ADD: u8 = 0xca;

const DICT_MAX_ENTRIES: usize = 2048;
const DICT_HASH_LEN: usize = 4096;
const DICT_HASH_MASK: usize = DICT_HASH_LEN - 1;
const DICT_MAX_KEY_BYTES: usize = 32;

#[derive(Clone)]
struct DictEntry {
    len: u8,
    bytes: [u8; DICT_MAX_KEY_BYTES],
}

impl DictEntry {
    const EMPTY: Self = Self {
        len: 0,
        bytes: [0; DICT_MAX_KEY_BYTES],
    };
}

#[inline]
fn fnv1a_dict(bytes: &[u8]) -> usize {
    let mut h = 2_166_136_261_u32;
    for &b in bytes {
        h ^= u32::from(b);
        h = h.wrapping_mul(16_777_619);
    }
    (h as usize) & DICT_HASH_MASK
}

#[inline]
pub(crate) fn corrupt(reason: &str) -> SimError {
    SimError::SaveCorrupt {
        reason: reason.to_owned(),
    }
}

/// Safe binary writer with a zero-eviction insert-once 512-entry key/token dictionary.
pub(crate) struct Writer<'a> {
    pub(crate) out: &'a mut Vec<u8>,
    dict_hash: Vec<u16>,
    dict_entries: Vec<DictEntry>,
    dict_len: usize,
}

impl<'a> Writer<'a> {
    pub(crate) fn new(out: &'a mut Vec<u8>) -> Self {
        Self {
            out,
            dict_hash: vec![u16::MAX; DICT_HASH_LEN],
            dict_entries: vec![DictEntry::EMPTY; DICT_MAX_ENTRIES],
            dict_len: 0,
        }
    }

    #[inline]
    fn dict_lookup(&self, bytes: &[u8]) -> Option<usize> {
        let len = bytes.len();
        if len == 0 || len > DICT_MAX_KEY_BYTES {
            return None;
        }
        let slot = fnv1a_dict(bytes);
        let idx = *self.dict_hash.get(slot)?;
        if idx == u16::MAX {
            return None;
        }
        let entry = self.dict_entries.get(idx as usize)?;
        if usize::from(entry.len) == len && &entry.bytes[..len] == bytes {
            Some(idx as usize)
        } else {
            None
        }
    }

    #[inline]
    fn dict_try_add(&mut self, bytes: &[u8]) -> bool {
        let len = bytes.len();
        if len == 0 || len > DICT_MAX_KEY_BYTES || self.dict_len >= DICT_MAX_ENTRIES {
            return false;
        }
        let slot = fnv1a_dict(bytes);
        let Some(hslot) = self.dict_hash.get_mut(slot) else {
            return false;
        };
        if *hslot != u16::MAX {
            return false;
        }
        let idx = self.dict_len;
        if let Some(entry) = self.dict_entries.get_mut(idx) {
            entry.len = len as u8;
            entry.bytes[..len].copy_from_slice(bytes);
            *hslot = idx as u16;
            self.dict_len += 1;
            return true;
        }
        false
    }

    #[inline]
    pub(crate) fn push(&mut self, b: u8) {
        self.out.push(b);
    }

    #[inline]
    pub(crate) fn extend(&mut self, s: &[u8]) {
        self.out.extend_from_slice(s);
    }

    #[inline]
    pub(crate) fn put_varint(&mut self, mut v: u64) {
        while v >= 0x80 {
            self.out.push(((v as u8) & 0x7f) | 0x80);
            v >>= 7;
        }
        self.out.push(v as u8);
    }

    #[inline]
    pub(crate) fn put_zigzag(&mut self, v: i64) {
        self.put_varint(((v << 1) ^ (v >> 63)) as u64);
    }

    #[inline]
    pub(crate) fn put_u32(&mut self, v: u32) {
        self.put_varint(u64::from(v));
    }

    #[inline]
    pub(crate) fn put_usize(&mut self, v: usize) {
        self.put_varint(v as u64);
    }

    #[inline]
    pub(crate) fn put_f64(&mut self, v: f64) {
        self.out.extend_from_slice(&v.to_le_bytes());
    }

    #[inline]
    pub(crate) fn put_bool(&mut self, v: bool) {
        self.out.push(u8::from(v));
    }

    /// Plain uncached string write for high-cardinality fields (`id`, `name`, `text`, etc.).
    #[inline]
    pub(crate) fn put_str(&mut self, s: &str) {
        let bytes = s.as_bytes();
        self.put_usize(bytes.len());
        self.out.extend_from_slice(bytes);
    }

    /// Insert-once dictionary string write for repeated map keys and enum/stat tokens.
    #[inline]
    pub(crate) fn put_key(&mut self, s: &str) {
        let bytes = s.as_bytes();
        if bytes.is_empty() {
            self.out.push(0);
            return;
        }
        if let Some(idx) = self.dict_lookup(bytes) {
            self.put_varint(((idx as u64) << 2) | 1);
            return;
        }
        if self.dict_try_add(bytes) {
            self.put_varint(((bytes.len() as u64) << 2) | 2);
            self.out.extend_from_slice(bytes);
            return;
        }
        self.put_varint((bytes.len() as u64) << 2);
        self.out.extend_from_slice(bytes);
    }

    #[inline]
    pub(crate) fn put_val(&mut self, v: &Value) {
        match v {
            Value::Null => self.out.push(V_NULL),
            Value::Bool(false) => self.out.push(V_FALSE),
            Value::Bool(true) => self.out.push(V_TRUE),
            Value::Number(n) => {
                if let Some(u) = n.as_u64() {
                    if u <= 0x7f {
                        self.out.push(u as u8);
                    } else {
                        self.out.push(V_U64);
                        self.put_varint(u);
                    }
                } else if let Some(i) = n.as_i64() {
                    self.out.push(V_I64);
                    self.put_zigzag(i);
                } else if let Some(f) = n.as_f64() {
                    self.out.push(V_F64);
                    self.put_f64(f);
                } else {
                    self.out.push(V_NULL);
                }
            }
            Value::String(s) => {
                let bytes = s.as_bytes();
                let n = bytes.len();
                if n == 0 {
                    self.out.push(0x80);
                    return;
                }
                if let Some(idx) = self.dict_lookup(bytes) {
                    self.out.push(V_STR_REF);
                    self.put_u32(idx as u32);
                    return;
                }
                if self.dict_try_add(bytes) {
                    self.out.push(V_STR_ADD);
                    self.put_usize(n);
                    self.out.extend_from_slice(bytes);
                    return;
                }
                if n <= 31 {
                    self.out.push(0x80 | (n as u8));
                } else {
                    self.out.push(V_STR);
                    self.put_usize(n);
                }
                self.out.extend_from_slice(bytes);
            }
            Value::Array(arr) => {
                let n = arr.len();
                if n <= 15 {
                    self.out.push(0xa0 | (n as u8));
                } else {
                    self.out.push(V_ARR);
                    self.put_usize(n);
                }
                for item in arr {
                    self.put_val(item);
                }
            }
            Value::Object(map) => {
                let n = map.len();
                if n <= 15 {
                    self.out.push(0xb0 | (n as u8));
                } else {
                    self.out.push(V_MAP);
                    self.put_usize(n);
                }
                for (k, val) in map {
                    self.put_key(k);
                    self.put_val(val);
                }
            }
        }
    }

    pub(crate) fn put_vec_str(&mut self, v: &[String]) {
        self.put_usize(v.len());
        for s in v {
            self.put_str(s);
        }
    }

    pub(crate) fn put_vec_val(&mut self, v: &[Value]) {
        self.put_usize(v.len());
        for item in v {
            self.put_val(item);
        }
    }

    pub(crate) fn put_ordmap_val(&mut self, m: &OrdMap<String, Value>) {
        self.put_usize(m.len());
        for (k, v) in m.iter() {
            self.put_key(k);
            self.put_val(v);
        }
    }

    pub(crate) fn put_ordmap_str(&mut self, m: &OrdMap<String, String>) {
        self.put_usize(m.len());
        for (k, v) in m.iter() {
            self.put_key(k);
            self.put_str(v);
        }
    }

    pub(crate) fn put_abilities(&mut self, v: &[ItemAbilityEntry]) {
        self.put_usize(v.len());
        for a in v {
            self.put_key(&a.ability_id);
            self.put_f64(a.unlock_layer);
        }
    }

    pub(crate) fn put_bonuses(&mut self, v: &[ItemBonusEntry]) {
        self.put_usize(v.len());
        for b in v {
            self.put_key(&b.stat);
            self.put_f64(b.value);
        }
    }

    pub(crate) fn put_tech_def(&mut self, d: &PersonTechDefRecord) {
        self.put_str(&d.tech_id);
        self.put_str(&d.name);
        self.put_zigzag(d.tier);
        self.put_key(&d.tier_name);
        self.put_key(&d.tech_kind);
        self.put_zigzag(d.layers);
        self.put_vec_str(&d.names);
        self.put_key(&d.origin);
        self.put_bool(d.adapted_copy);
        self.put_abilities(&d.abilities);
        self.put_bonuses(&d.bonuses);
        self.put_vec_val(&d.effects);
        match &d.passives {
            None => self.put_bool(false),
            Some(p) => {
                self.put_bool(true);
                self.put_vec_val(p);
            }
        }
        self.put_vec_val(&d.seal_clusters);
    }

    pub(crate) fn put_techniques(
        &mut self,
        techs: &OrdMap<String, PersonTechRecord>,
        refs: &[(String, Option<u32>)],
    ) {
        self.put_usize(techs.len());
        for ((k, tv), (_, def_idx)) in techs.iter().zip(refs.iter()) {
            self.put_key(k);
            let mut mask = 0_u8;
            if tv.id.is_some() {
                mask |= 1;
            }
            if tv.level.is_some() {
                mask |= 2;
            }
            if tv.source.is_some() {
                mask |= 4;
            }
            if def_idx.is_some() {
                mask |= 8;
            }
            if tv.layer.is_some() {
                mask |= 16;
            }
            if tv.mastery.is_some() {
                mask |= 32;
            }
            if tv.seal_seasons.is_some() {
                mask |= 64;
            }
            if tv.adapted_copy.is_some() {
                mask |= 128;
            }
            self.out.push(mask);
            if let Some(s) = &tv.id {
                self.put_str(s);
            }
            if let Some(v) = tv.level {
                self.put_zigzag(v);
            }
            if let Some(s) = &tv.source {
                self.put_key(s);
            }
            if let Some(i) = *def_idx {
                self.put_u32(i);
            }
            if let Some(v) = tv.layer {
                self.put_zigzag(v);
            }
            if let Some(v) = tv.mastery {
                self.put_f64(v);
            }
            if let Some(v) = tv.seal_seasons {
                self.put_zigzag(v);
            }
            if let Some(v) = tv.adapted_copy {
                self.put_bool(v);
            }
        }
    }
}

/// Safe binary reader paired with [`Writer`]'s insert-once 512-entry key dictionary.
pub(crate) struct Reader<'a> {
    input: &'a [u8],
    pub(crate) pos: usize,
    dict: Vec<String>,
}

impl<'a> Reader<'a> {
    pub(crate) fn new(input: &'a [u8]) -> Self {
        Self {
            input,
            pos: 0,
            dict: Vec::with_capacity(DICT_MAX_ENTRIES),
        }
    }
    #[inline]
    pub(crate) fn input_len(&self) -> usize {
        self.input.len()
    }
    #[inline]
    pub(crate) fn remaining(&self) -> usize {
        self.input.len().saturating_sub(self.pos)
    }
    #[inline]
    fn dict_get(&self, idx: usize) -> SimResult<String> {
        self.dict
            .get(idx)
            .cloned()
            .ok_or_else(|| corrupt("invalid dictionary key reference"))
    }
    #[inline]
    pub(crate) fn u8(&mut self) -> SimResult<u8> {
        let Some(&b) = self.input.get(self.pos) else {
            return Err(corrupt("unexpected EOF"));
        };
        self.pos += 1;
        Ok(b)
    }
    #[inline]
    pub(crate) fn slice(&mut self, len: usize) -> SimResult<&'a [u8]> {
        let end = self
            .pos
            .checked_add(len)
            .ok_or_else(|| corrupt("slice overflow"))?;
        let Some(s) = self.input.get(self.pos..end) else {
            return Err(corrupt("unexpected EOF in slice"));
        };
        self.pos = end;
        Ok(s)
    }
    #[inline]
    pub(crate) fn varint(&mut self) -> SimResult<u64> {
        let Some(&b0) = self.input.get(self.pos) else {
            return Err(corrupt("unexpected EOF"));
        };
        self.pos += 1;
        if b0 < 0x80 {
            return Ok(u64::from(b0));
        }
        self.varint_slow(b0)
    }
    #[cold]
    fn varint_slow(&mut self, b0: u8) -> SimResult<u64> {
        let mut out = u64::from(b0 & 0x7f);
        let mut shift = 7_u32;
        loop {
            let b = self.u8()?;
            if shift == 63 && b > 1 {
                return Err(corrupt("varint overflow"));
            }
            out |= u64::from(b & 0x7f) << shift;
            if (b & 0x80) == 0 {
                return Ok(out);
            }
            shift += 7;
            if shift >= 70 {
                return Err(corrupt("varint overflow"));
            }
        }
    }
    #[inline]
    pub(crate) fn len(&mut self) -> SimResult<usize> {
        let n = self.varint()?;
        let l = usize::try_from(n).map_err(|_| corrupt("length overflow"))?;
        if l > self.remaining() {
            return Err(corrupt("length exceeds remaining payload bytes"));
        }
        Ok(l)
    }
    #[inline]
    pub(crate) fn u32(&mut self) -> SimResult<u32> {
        u32::try_from(self.varint()?).map_err(|_| corrupt("u32 range"))
    }
    #[inline]
    pub(crate) fn i64(&mut self) -> SimResult<i64> {
        let u = self.varint()?;
        Ok(((u >> 1) as i64) ^ (-((u & 1) as i64)))
    }
    #[inline]
    pub(crate) fn f64(&mut self) -> SimResult<f64> {
        if self.remaining() < 8 {
            return Err(corrupt("short f64"));
        }
        let b = &self.input[self.pos..self.pos + 8];
        self.pos += 8;
        Ok(f64::from_le_bytes([
            b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
        ]))
    }
    #[inline]
    pub(crate) fn bool(&mut self) -> SimResult<bool> {
        match self.u8()? {
            0 => Ok(false),
            1 => Ok(true),
            _ => Err(corrupt("invalid bool byte")),
        }
    }
    /// Plain uncached string read (zero dictionary overhead or eviction).
    #[inline]
    pub(crate) fn str(&mut self) -> SimResult<String> {
        let l = self.len()?;
        let bytes = self.slice(l)?;
        Ok(std::str::from_utf8(bytes)
            .map_err(|_| corrupt("invalid utf-8"))?
            .to_owned())
    }
    /// Insert-once dictionary string read paired with [`Writer::put_key`].
    #[inline]
    pub(crate) fn key(&mut self) -> SimResult<String> {
        let code = self.varint()?;
        if code == 0 {
            return Ok(String::new());
        }
        let kind = code & 3;
        if kind == 1 {
            return self.dict_get((code >> 2) as usize);
        }
        let l = usize::try_from(code >> 2).map_err(|_| corrupt("key length overflow"))?;
        if l > self.remaining() {
            return Err(corrupt("key length exceeds remaining payload bytes"));
        }
        let bytes = self.slice(l)?;
        let s = std::str::from_utf8(bytes)
            .map_err(|_| corrupt("invalid utf-8"))?
            .to_owned();
        if kind == 2 {
            if self.dict.len() >= DICT_MAX_ENTRIES {
                return Err(corrupt("key dictionary overflow"));
            }
            self.dict.push(s.clone());
        } else if kind != 0 {
            return Err(corrupt("invalid key code tag"));
        }
        Ok(s)
    }
    #[inline]
    pub(crate) fn bytes(&mut self) -> SimResult<&'a [u8]> {
        let l = self.len()?;
        self.slice(l)
    }
    #[inline]
    pub(crate) fn val(&mut self, depth: usize) -> SimResult<Value> {
        if depth == 0 {
            return Err(corrupt("value nesting exceeded max depth"));
        }
        let tag = self.u8()?;
        match tag {
            0x00..=0x7f => Ok(Value::Number(Number::from(u64::from(tag)))),
            0x80 => Ok(Value::String(String::new())),
            0x81..=0x9f => {
                let l = usize::from(tag & 0x1f);
                let s = std::str::from_utf8(self.slice(l)?)
                    .map_err(|_| corrupt("invalid utf-8"))?
                    .to_owned();
                Ok(Value::String(s))
            }
            0xa0..=0xaf => {
                let n = usize::from(tag & 0x0f);
                let mut arr = Vec::with_capacity(n);
                for _ in 0..n {
                    arr.push(self.val(depth - 1)?);
                }
                Ok(Value::Array(arr))
            }
            0xb0..=0xbf => {
                let n = usize::from(tag & 0x0f);
                let mut map = Map::new();
                for _ in 0..n {
                    let k = self.key()?;
                    let v = self.val(depth - 1)?;
                    map.insert(k, v);
                }
                Ok(Value::Object(map))
            }
            V_NULL => Ok(Value::Null),
            V_FALSE => Ok(Value::Bool(false)),
            V_TRUE => Ok(Value::Bool(true)),
            V_I64 => Ok(Value::Number(Number::from(self.i64()?))),
            V_U64 => Ok(Value::Number(Number::from(self.varint()?))),
            V_F64 => {
                let f = self.f64()?;
                Ok(Number::from_f64(f).map_or(Value::Null, Value::Number))
            }
            V_STR => Ok(Value::String(self.str()?)),
            V_STR_REF => {
                let idx = self.u32()? as usize;
                Ok(Value::String(self.dict_get(idx)?))
            }
            V_STR_ADD => {
                let s = self.str()?;
                if self.dict.len() >= DICT_MAX_ENTRIES {
                    return Err(corrupt("value dictionary overflow"));
                }
                self.dict.push(s.clone());
                Ok(Value::String(s))
            }
            V_ARR => {
                let n = self.len()?;
                let mut arr = Vec::with_capacity(n);
                for _ in 0..n {
                    arr.push(self.val(depth - 1)?);
                }
                Ok(Value::Array(arr))
            }
            V_MAP => {
                let n = self.len()?;
                let mut map = Map::new();
                for _ in 0..n {
                    let k = self.key()?;
                    let v = self.val(depth - 1)?;
                    map.insert(k, v);
                }
                Ok(Value::Object(map))
            }
            other => Err(corrupt(&format!("unknown value tag 0x{other:02x}"))),
        }
    }
    pub(crate) fn vec_str(&mut self) -> SimResult<Vec<String>> {
        let n = self.len()?;
        let mut out = Vec::with_capacity(n);
        for _ in 0..n {
            out.push(self.str()?);
        }
        Ok(out)
    }
    pub(crate) fn vec_val(&mut self) -> SimResult<Vec<Value>> {
        let n = self.len()?;
        let mut out = Vec::with_capacity(n);
        for _ in 0..n {
            out.push(self.val(MAX_MSGPACK_DEPTH)?);
        }
        Ok(out)
    }
    pub(crate) fn ordmap_val(&mut self) -> SimResult<OrdMap<String, Value>> {
        let n = self.len()?;
        let mut out = OrdMap::new();
        for _ in 0..n {
            let k = self.key()?;
            let v = self.val(MAX_MSGPACK_DEPTH)?;
            out.insert(k, v);
        }
        Ok(out)
    }
    pub(crate) fn ordmap_str(&mut self) -> SimResult<OrdMap<String, String>> {
        let n = self.len()?;
        let mut out = OrdMap::new();
        for _ in 0..n {
            let k = self.key()?;
            let v = self.str()?;
            out.insert(k, v);
        }
        Ok(out)
    }
    pub(crate) fn abilities(&mut self) -> SimResult<Vec<ItemAbilityEntry>> {
        let n = self.len()?;
        let mut out = Vec::with_capacity(n);
        for _ in 0..n {
            out.push(ItemAbilityEntry {
                ability_id: self.key()?,
                unlock_layer: self.f64()?,
            });
        }
        Ok(out)
    }
    pub(crate) fn bonuses(&mut self) -> SimResult<Vec<ItemBonusEntry>> {
        let n = self.len()?;
        let mut out = Vec::with_capacity(n);
        for _ in 0..n {
            out.push(ItemBonusEntry {
                stat: self.key()?,
                value: self.f64()?,
            });
        }
        Ok(out)
    }
    pub(crate) fn tech_def(&mut self) -> SimResult<PersonTechDefRecord> {
        Ok(PersonTechDefRecord {
            tech_id: self.str()?,
            name: self.str()?,
            tier: self.i64()?,
            tier_name: self.key()?,
            tech_kind: self.key()?,
            layers: self.i64()?,
            names: self.vec_str()?,
            origin: self.key()?,
            adapted_copy: self.bool()?,
            abilities: self.abilities()?,
            bonuses: self.bonuses()?,
            effects: self.vec_val()?,
            passives: if self.bool()? {
                Some(self.vec_val()?)
            } else {
                None
            },
            seal_clusters: self.vec_val()?,
        })
    }
}

pub(crate) fn read_techniques(
    r: &mut Reader<'_>,
    pool: &[Arc<PersonTechDefRecord>],
) -> SimResult<OrdMap<String, PersonTechRecord>> {
    let n = r.len()?;
    let mut out = OrdMap::new();
    for _ in 0..n {
        let k = r.key()?;
        let mask = r.u8()?;
        let id = if (mask & 1) != 0 {
            Some(r.str()?)
        } else {
            None
        };
        let level = if (mask & 2) != 0 {
            Some(r.i64()?)
        } else {
            None
        };
        let source = if (mask & 4) != 0 {
            Some(r.key()?)
        } else {
            None
        };
        let def = if (mask & 8) != 0 {
            let idx = r.u32()? as usize;
            let arc = pool
                .get(idx)
                .ok_or_else(|| corrupt("tech_def_pool index out of bounds"))?;
            Some(Arc::clone(arc))
        } else {
            None
        };
        let layer = if (mask & 16) != 0 {
            Some(r.i64()?)
        } else {
            None
        };
        let mastery = if (mask & 32) != 0 {
            Some(r.f64()?)
        } else {
            None
        };
        let seal_seasons = if (mask & 64) != 0 {
            Some(r.i64()?)
        } else {
            None
        };
        let adapted_copy = if (mask & 128) != 0 {
            Some(r.bool()?)
        } else {
            None
        };
        out.insert(
            k,
            PersonTechRecord {
                id,
                level,
                source,
                def,
                layer,
                mastery,
                seal_seasons,
                adapted_copy,
            },
        );
    }
    Ok(out)
}
