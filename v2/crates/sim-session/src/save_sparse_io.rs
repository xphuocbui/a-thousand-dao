//! Low-level safe binary writer with an insert-once 2048-entry key dictionary for tag-3 `TTD2`.

use serde_json::Value;
use sim_core::{OrdMap, SimError};
use sim_data::records_entities::{
    ItemAbilityEntry, ItemBonusEntry, PersonTechDefRecord, PersonTechRecord,
};

use crate::save::MAX_MSGPACK_DEPTH;

#[path = "save_sparse_io_reader.rs"]
mod save_sparse_io_reader;
pub(crate) use save_sparse_io_reader::{Reader, read_techniques, safe_cap};

pub(super) const V_NULL: u8 = 0xc0;
pub(super) const V_FALSE: u8 = 0xc1;
pub(super) const V_TRUE: u8 = 0xc2;
pub(super) const V_I64: u8 = 0xc3;
pub(super) const V_U64: u8 = 0xc4;
pub(super) const V_F64: u8 = 0xc5;
pub(super) const V_STR: u8 = 0xc6;
pub(super) const V_ARR: u8 = 0xc7;
pub(super) const V_MAP: u8 = 0xc8;
pub(super) const V_STR_REF: u8 = 0xc9;
pub(super) const V_STR_ADD: u8 = 0xca;

pub(super) const DICT_MAX_ENTRIES: usize = 2048;
const DICT_HASH_LEN: usize = 4096;
const DICT_HASH_MASK: usize = DICT_HASH_LEN - 1;
pub(super) const DICT_MAX_KEY_BYTES: usize = 32;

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

/// Safe binary writer with a zero-eviction insert-once 2048-entry key/token dictionary.
pub(crate) struct Writer<'a> {
    pub(crate) out: &'a mut Vec<u8>,
    dict_hash: Vec<u16>,
    dict_entries: Vec<DictEntry>,
    dict_len: usize,
    error: Option<SimError>,
}

impl<'a> Writer<'a> {
    pub(crate) fn new(out: &'a mut Vec<u8>) -> Self {
        Self {
            out,
            dict_hash: vec![u16::MAX; DICT_HASH_LEN],
            dict_entries: vec![DictEntry::EMPTY; DICT_MAX_ENTRIES],
            dict_len: 0,
            error: None,
        }
    }

    /// Returns the first latched encode error (such as a non-finite `f64`), if any.
    pub(crate) fn check_ok(self) -> Result<(), SimError> {
        match self.error {
            Some(err) => Err(err),
            None => Ok(()),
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
        if !v.is_finite() && self.error.is_none() {
            self.error = Some(corrupt("non-finite f64 on sparse encode"));
        }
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
        self.put_val_depth(v, MAX_MSGPACK_DEPTH);
    }

    fn put_val_depth(&mut self, v: &Value, depth: usize) {
        if depth == 0 {
            if self.error.is_none() {
                self.error = Some(corrupt("value nesting exceeded max depth on sparse encode"));
            }
            return;
        }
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
                    self.put_val_depth(item, depth - 1);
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
                    self.put_val_depth(val, depth - 1);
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
        refs: &[Option<u32>],
    ) {
        self.put_usize(techs.len());
        for ((k, tv), &def_idx) in techs.iter().zip(refs.iter()) {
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
            if let Some(i) = def_idx {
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

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn writer_put_val_enforces_max_depth_and_reader_rejects_duplicate_map_keys() {
        let mut deep = Value::Null;
        for _ in 0..=MAX_MSGPACK_DEPTH {
            deep = Value::Array(vec![deep]);
        }
        let mut buf = Vec::new();
        let mut w = Writer::new(&mut buf);
        w.put_val(&deep);
        assert!(w.check_ok().is_err());

        let mut dup_buf = Vec::new();
        {
            let mut dw = Writer::new(&mut dup_buf);
            dw.push(0xb2);
            dw.put_key("a");
            dw.push(1);
            dw.put_key("a");
            dw.push(2);
        }
        assert!(Reader::new(&dup_buf).val(MAX_MSGPACK_DEPTH).is_err());
    }

    #[test]
    fn reader_rejects_out_of_bounds_dict_keys_values_and_non_finite_f64() {
        let mut buf = Vec::new();
        {
            let mut w = Writer::new(&mut buf);
            w.put_varint(2); // kind=2, len=0
        }
        assert!(Reader::new(&buf).key().is_err());

        buf.clear();
        {
            let mut w = Writer::new(&mut buf);
            w.put_varint(((DICT_MAX_KEY_BYTES as u64 + 1) << 2) | 2);
            w.extend(&[b'a'; DICT_MAX_KEY_BYTES + 1]);
        }
        assert!(Reader::new(&buf).key().is_err());

        buf.clear();
        {
            let mut w = Writer::new(&mut buf);
            w.push(V_STR_ADD);
            w.put_str("");
        }
        assert!(Reader::new(&buf).val(MAX_MSGPACK_DEPTH).is_err());

        buf.clear();
        {
            let mut w = Writer::new(&mut buf);
            w.push(V_STR_ADD);
            w.put_str(&"x".repeat(DICT_MAX_KEY_BYTES + 1));
        }
        assert!(Reader::new(&buf).val(MAX_MSGPACK_DEPTH).is_err());

        for bad in [f64::NAN, f64::INFINITY, f64::NEG_INFINITY] {
            buf.clear();
            let mut w = Writer::new(&mut buf);
            w.put_f64(bad);
            assert!(w.check_ok().is_err());
            assert!(Reader::new(&buf).f64().is_err());
        }
    }
}
