//! Safe binary reader paired with [`Writer`]'s insert-once 2048-entry key dictionary.

use std::sync::Arc;

use serde_json::{Map, Number, Value};
use sim_core::{OrdMap, SimResult};
use sim_data::records_entities::{
    ItemAbilityEntry, ItemBonusEntry, PersonTechDefRecord, PersonTechRecord,
};

use crate::save::MAX_MSGPACK_DEPTH;

use super::{
    DICT_MAX_ENTRIES, DICT_MAX_KEY_BYTES, V_ARR, V_F64, V_FALSE, V_I64, V_MAP, V_NULL, V_STR,
    V_STR_ADD, V_STR_REF, V_TRUE, V_U64, corrupt,
};

const MAX_PREALLOC_CAP: usize = 4_096;

/// Caps speculative container preallocation using both remaining wire bytes and a hard ceiling.
#[inline]
pub(crate) fn safe_cap(
    count: usize,
    min_entry_bytes: usize,
    remaining: usize,
    hard_cap: usize,
) -> usize {
    let by_bytes = remaining.checked_div(min_entry_bytes).unwrap_or(remaining);
    count.min(by_bytes).min(hard_cap)
}

/// Safe binary reader paired with [`super::Writer`]'s insert-once 2048-entry key dictionary.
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
            dict: Vec::with_capacity(DICT_MAX_ENTRIES.min(MAX_PREALLOC_CAP)),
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
        let rest = self.input.get(self.pos..).unwrap_or(&[]);
        let Some(s) = rest.get(..len) else {
            return Err(corrupt("unexpected EOF in slice"));
        };
        self.pos += len;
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
        let b = self.slice(8)?;
        let val = f64::from_le_bytes([b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7]]);
        if !val.is_finite() {
            return Err(corrupt("non-finite f64 in sparse payload"));
        }
        Ok(val)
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
        let n = self.varint()?;
        let l = usize::try_from(n).map_err(|_| corrupt("length overflow"))?;
        if l == 0 {
            return Ok(String::new());
        }
        let bytes = self.slice(l)?;
        Ok(std::str::from_utf8(bytes)
            .map_err(|_| corrupt("invalid utf-8"))?
            .to_owned())
    }
    /// Insert-once dictionary string read paired with [`super::Writer::put_key`].
    #[inline]
    pub(crate) fn key(&mut self) -> SimResult<String> {
        let code = self.varint()?;
        if code == 0 {
            return Ok(String::new());
        }
        let kind = code & 3;
        if kind == 1 {
            let idx =
                usize::try_from(code >> 2).map_err(|_| corrupt("dictionary index overflow"))?;
            return self.dict_get(idx);
        }
        if kind != 0 && kind != 2 {
            return Err(corrupt("invalid key code tag"));
        }
        let l = usize::try_from(code >> 2).map_err(|_| corrupt("key length overflow"))?;
        if kind == 2 {
            if l == 0 || l > DICT_MAX_KEY_BYTES {
                return Err(corrupt("dictionary key length out of bounds"));
            }
            if self.dict.len() >= DICT_MAX_ENTRIES {
                return Err(corrupt("key dictionary overflow"));
            }
        }
        if l == 0 {
            return Ok(String::new());
        }
        let bytes = self.slice(l)?;
        let s = std::str::from_utf8(bytes)
            .map_err(|_| corrupt("invalid utf-8"))?
            .to_owned();
        if kind == 2 {
            self.dict.push(s.clone());
        }
        Ok(s)
    }
    #[inline]
    pub(crate) fn bytes(&mut self) -> SimResult<&'a [u8]> {
        let n = self.varint()?;
        let l = usize::try_from(n).map_err(|_| corrupt("length overflow"))?;
        self.slice(l)
    }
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
                    if map.insert(k, v).is_some() {
                        return Err(corrupt("duplicate map key"));
                    }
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
                let num =
                    Number::from_f64(f).ok_or_else(|| corrupt("non-finite f64 value in sparse"))?;
                Ok(Value::Number(num))
            }
            V_STR => Ok(Value::String(self.str()?)),
            V_STR_REF => {
                let idx = self.u32()? as usize;
                Ok(Value::String(self.dict_get(idx)?))
            }
            V_STR_ADD => {
                let l = self.len()?;
                if l == 0 || l > DICT_MAX_KEY_BYTES {
                    return Err(corrupt("dictionary value length out of bounds"));
                }
                if self.dict.len() >= DICT_MAX_ENTRIES {
                    return Err(corrupt("value dictionary overflow"));
                }
                let bytes = self.slice(l)?;
                let s = std::str::from_utf8(bytes)
                    .map_err(|_| corrupt("invalid utf-8"))?
                    .to_owned();
                self.dict.push(s.clone());
                Ok(Value::String(s))
            }
            V_ARR => {
                let n = self.len()?;
                let mut arr =
                    Vec::with_capacity(safe_cap(n, 1, self.remaining(), MAX_PREALLOC_CAP));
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
                    if map.insert(k, v).is_some() {
                        return Err(corrupt("duplicate map key"));
                    }
                }
                Ok(Value::Object(map))
            }
            other => Err(corrupt(&format!("unknown value tag 0x{other:02x}"))),
        }
    }
    pub(crate) fn vec_str(&mut self) -> SimResult<Vec<String>> {
        let n = self.len()?;
        let mut out = Vec::with_capacity(safe_cap(n, 1, self.remaining(), MAX_PREALLOC_CAP));
        for _ in 0..n {
            out.push(self.str()?);
        }
        Ok(out)
    }
    pub(crate) fn vec_val(&mut self) -> SimResult<Vec<Value>> {
        let n = self.len()?;
        let mut out = Vec::with_capacity(safe_cap(n, 1, self.remaining(), MAX_PREALLOC_CAP));
        for _ in 0..n {
            out.push(self.val(MAX_MSGPACK_DEPTH)?);
        }
        Ok(out)
    }
    pub(crate) fn ordmap_val(&mut self) -> SimResult<OrdMap<String, Value>> {
        let n = self.len()?;
        let mut out = OrdMap::with_capacity(safe_cap(n, 2, self.remaining(), MAX_PREALLOC_CAP));
        for _ in 0..n {
            let k = self.key()?;
            let v = self.val(MAX_MSGPACK_DEPTH)?;
            if out.insert(k, v).is_some() {
                return Err(corrupt("duplicate map key"));
            }
        }
        Ok(out)
    }
    pub(crate) fn ordmap_str(&mut self) -> SimResult<OrdMap<String, String>> {
        let n = self.len()?;
        let mut out = OrdMap::with_capacity(safe_cap(n, 2, self.remaining(), MAX_PREALLOC_CAP));
        for _ in 0..n {
            let k = self.key()?;
            let v = self.str()?;
            if out.insert(k, v).is_some() {
                return Err(corrupt("duplicate map key"));
            }
        }
        Ok(out)
    }
    pub(crate) fn abilities(&mut self) -> SimResult<Vec<ItemAbilityEntry>> {
        let n = self.len()?;
        let mut out = Vec::with_capacity(safe_cap(n, 9, self.remaining(), MAX_PREALLOC_CAP));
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
        let mut out = Vec::with_capacity(safe_cap(n, 9, self.remaining(), MAX_PREALLOC_CAP));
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
    let mut out = OrdMap::with_capacity(safe_cap(n, 2, r.remaining(), MAX_PREALLOC_CAP));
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
        if out
            .insert(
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
            )
            .is_some()
        {
            return Err(corrupt("duplicate map key"));
        }
    }
    Ok(out)
}
